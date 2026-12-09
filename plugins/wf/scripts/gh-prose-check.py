#!/usr/bin/env python3
"""PreToolUse hook: check every text that goes to GitHub against the
writing habits before it is posted, and refuse the call with the findings
when it breaks one, so that the agent rewrites the text and posts again.

It reads the hook's JSON on stdin. For a Bash call it acts only on writes
to GitHub (gh issue/pr create, edit, comment, review; gh release
create/edit; gh api with a field or input). It collects the title and the body:
--title/--body values, heredocs in the command, and the files that
--body-file, -F/--field @file and --input name.

Checks, in order:
1. Mechanical: a sentence or a title that opens on a lower-case word or
   inline code (case-audit.py), and a paragraph hard-wrapped over lines.
2. The writing habits: a model judges the text against the catalogue of
   the plugin's writing skill (skills/writing/references) and reports only
   clear violations, each with the sentence and a rewrite.

A text that passed is remembered by its hash, so that a retry for another
reason is not checked again. If a check cannot run (no catalogue, no
claude CLI, a timeout), the call goes through with a note to the agent:
the check must never be what keeps a post from GitHub.

GH_PROSE_CLAUDE names the claude command to judge with (default: claude),
GH_PROSE_MODEL the model (default: the standard tier of models.yml,
sonnet). The plugin's extension marks a pi session with
PI_CODING_AGENT=true. Under pi, the judge is `pi -p` instead, and
GH_PROSE_PI names the command. It uses the standard tier that the extension
resolved for the session's provider, or pi's default model if there is
none. GH_PROSE_JUDGE names a whole command to run instead, for tests; it
gets the prompt on stdin and prints the JSON verdict.

Run by hand as `gh-prose-check.py --diff <repo> <base> [<message file>]`,
it checks a change to a repo instead. It reads the lines that the working
tree adds since its merge base with <base>, committed or not, and the
commit message if one is given. The case check reads only the comments of
a code file, skips the frontmatter of a Markdown file, and reads no symlink.
The hard-wrap check does not run, since source files keep one sentence per
line. With findings it prints them and
exits 1; without, it prints "clean" and exits 0; if it cannot run, it says
why and exits 2."""

import glob
import hashlib
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile

PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOGUE = os.path.join(PLUGIN, "skills/writing/references")
CASE_AUDIT = os.path.join(PLUGIN, "scripts/case-audit.py")
PASSED = os.path.join(os.environ.get("TMPDIR", "/tmp"), "claude-gh-prose-passed")
PI = os.environ.get("PI_CODING_AGENT") == "true"


def standard_model():
    """The standard tier's model. Under Claude Code it is Claude Code's
    alias; under pi it is the model that the extension resolved (WF_MODELS),
    or "" if there is none."""
    if not PI:
        return "sonnet"
    try:
        return json.loads(os.environ.get("WF_MODELS") or "{}").get("standard") or ""
    except ValueError:
        return ""


MODEL = os.environ.get("GH_PROSE_MODEL") or standard_model()

GH_WRITE = re.compile(
    r"\bgh\s+(?:(?:issue|pr)\s+(?:create|edit|comment|review)|release\s+(?:create|edit)|api\b)"
)
HEREDOC = re.compile(r"<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n(.*?)\n\s*\1\b", re.S)
FILE_FLAGS = ("--body-file", "--input", "-F", "--field", "-f", "--raw-field", "--notes-file")
TEXT_FLAGS = ("--title", "-t", "--body", "-b", "--notes", "-n")
# How the claude CLI words a missing or expired sign-in.
SIGN_IN = re.compile(r"authenticat|not logged in|/login|invalid api key|401", re.I)


def out(decision=None, reason=None, context=None):
    spec = {"hookEventName": "PreToolUse"}
    if decision:
        spec["permissionDecision"] = decision
        spec["permissionDecisionReason"] = reason
    if context:
        spec["additionalContext"] = context
    print(json.dumps({"hookSpecificOutput": spec}))
    sys.exit(0)


def read_file(path):
    try:
        with open(os.path.expanduser(path)) as f:
            return f.read()
    except OSError:
        return ""


def texts_from_bash(cmd):
    """The title and body texts that a gh command posts."""
    if not GH_WRITE.search(cmd):
        return None
    if re.search(r"\bgh\s+api\b", cmd) and not re.search(r"\s(-f|-F|--field|--raw-field|--input)\b", cmd):
        return None  # a read
    title, parts = "", []
    parts += [m.group(2) for m in HEREDOC.finditer(cmd)]
    stripped = HEREDOC.sub("", cmd)
    try:
        tokens = shlex.split(stripped, posix=True)
    except ValueError:
        tokens = stripped.split()
    for i, tok in enumerate(tokens):
        nxt = tokens[i + 1] if i + 1 < len(tokens) else ""
        flag, _, val = tok.partition("=")
        if not val and tok in TEXT_FLAGS + FILE_FLAGS:
            val = nxt
        if not val:
            continue
        if flag in ("--title", "-t"):
            title = val
        elif flag in ("--body", "-b", "--notes", "-n") and not val.startswith("$("):
            parts.append(val)
        elif flag in ("--body-file", "--input", "--notes-file") and val != "-":
            parts.append(read_file(val))
        elif flag in ("-F", "--field", "-f", "--raw-field"):
            key, _, v = val.partition("=")
            if key in ("title", "name") and not v.startswith("@"):
                title = v
            elif key in ("body", "notes") or v.startswith("@"):
                parts.append(read_file(v[1:]) if v.startswith("@") else v)
    return title, "\n\n".join(p for p in parts if p.strip())


def mechanical(title, body):
    findings = []
    text = (f"# {title}\n\n" if title else "") + body
    try:
        r = subprocess.run(["python3", CASE_AUDIT, "/dev/stdin"], input=text,
                           capture_output=True, text=True, timeout=20)
        # It prints "clean", or one line per hit as "<file>:<line>: [<where>] <text>".
        for line in r.stdout.splitlines():
            m = re.match(r"[^:]+:\d+: \[([^\]]+)\] (.*)", line)
            if m:
                findings.append(f"Opens on a lower-case word or inline code ({m.group(1)}): \"{m.group(2)[:100]}\"")
    except Exception:
        pass
    in_code = False
    lines = body.splitlines()
    for i, line in enumerate(lines[:-1]):
        if line.lstrip().startswith("```"):
            in_code = not in_code
        nxt = lines[i + 1]
        prose = lambda l: l.strip() and not re.match(r"\s*([-*+>|#]|\d+[.)]|```|<)", l) and not l.startswith("    ")
        if not in_code and prose(line) and prose(nxt):
            findings.append(f"Hard-wrapped paragraph (GitHub turns each line break into a break): \"{line.strip()[:80]}\"")
            break
    return findings


GH_TEXT = "text that is about to be posted to GitHub"
DIFF_TEXT = ("a change to the source of Claude Code skills: the lines it adds to each file, and its commit message. "
             "Judge the prose only: Markdown text, comments, and messages that a person or a model reads. "
             "Leave code, template tags such as {% block %}, and frontmatter keys alone")


# Pi has no structured output, so the prompt asks for the JSON.
ANSWER = """
Answer with one JSON object and nothing else, of the form
{"findings": [{"habit": "<ID>", "sentence": "<the sentence>", "rewrite": "<the rewrite>"}]}."""


def judge(sections, what=GH_TEXT):
    """The writing habits, judged by a model. The argument sections maps an
    opening tag, attributes included, to its text.
    Returns (findings, error)."""
    files = sorted(glob.glob(os.path.join(CATALOGUE, "habits", "*.md")))
    if not files:
        return [], "the writing skill's catalogue is not installed"
    catalogue = "\n\n".join(read_file(f) for f in files)
    texts = "\n\n".join(f"<{tag}>\n{text}\n</{tag.split()[0]}>" for tag, text in sections.items())
    prompt = f"""You check {what} against a catalogue of writing habits.
Report only clear violations: a sentence that a careful reader would have to read twice because of one of these habits.
Do not report matters of taste, code, commands, quotations, names, or anything the habit's "Not this habit" excludes.
For each violation give the habit's ID, the sentence as it stands, and a rewrite that keeps its meaning, facts and links.
If there are none, return an empty list.{ANSWER if PI else ""}

<catalogue>
{catalogue}
</catalogue>

{texts}"""
    schema = {"type": "object", "required": ["findings"], "properties": {"findings": {"type": "array", "items": {
        "type": "object", "required": ["habit", "sentence", "rewrite"],
        "properties": {"habit": {"type": "string"}, "sentence": {"type": "string"}, "rewrite": {"type": "string"}}}}}}
    judge_cmd = os.environ.get("GH_PROSE_JUDGE")
    if judge_cmd:
        cmd = shlex.split(judge_cmd)
    elif PI:
        # The judge gets nothing of the session: no tools, no extensions (this
        # hook's included), no skills, no context files, no saved session.
        cmd = [os.environ.get("GH_PROSE_PI", "pi"), "-p", "--no-tools", "--no-extensions", "--no-skills",
               "--no-prompt-templates", "--no-context-files", "--no-mcp", "--no-session",
               *(["--model", MODEL] if MODEL else []), "Judge the text above as it asks."]
    else:
        cmd = [os.environ.get("GH_PROSE_CLAUDE", "claude"), "-p", "--model", MODEL, "--tools", "", "--setting-sources", "",
               "--no-session-persistence", "--output-format", "json", "--json-schema", json.dumps(schema)]
    judge_name = "pi" if PI and not judge_cmd else "claude CLI"
    try:
        # From an empty directory, so that the model reads no CLAUDE.md that the
        # checked change may add: in CI that change is untrusted.
        with tempfile.TemporaryDirectory() as empty:
            r = subprocess.run(cmd, input=prompt, capture_output=True, text=True, timeout=150, cwd=empty)
        if PI and not judge_cmd:
            # Pi prints the model's answer as text, with the JSON object in it.
            if r.returncode != 0:
                return [], f"pi failed: {(r.stderr.strip() or 'no reason given')[:300]}"
            out = r.stdout
            return json.loads(out[out.index("{"):out.rindex("}") + 1])["findings"], None
        data = json.loads(r.stdout)
        if data.get("is_error"):
            reason = data.get("result") or "no reason given"
            if SIGN_IN.search(reason):
                return [], (f"the claude CLI that the check starts is not signed in ({reason}). "
                            "It has a sign-in of its own, which a session of the Claude desktop app does not pass on; "
                            "sign it in once with `claude auth login` in a terminal, or set GH_PROSE_CLAUDE "
                            "to a command that is signed in")
            return [], f"the claude CLI failed: {reason}"
        verdict = data.get("structured_output") or data
        if isinstance(verdict.get("result"), str) and "findings" not in verdict:
            verdict = json.loads(verdict["result"])
        return verdict["findings"], None
    except FileNotFoundError:
        return [], f"the {judge_name} is not on PATH"
    except subprocess.TimeoutExpired:
        return [], "the model took longer than 150 s"
    except Exception as e:
        return [], f"the model's answer could not be read ({type(e).__name__})"


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, check=True).stdout


def added_lines(repo, base):
    """The lines that the working tree adds since its merge base with base, by
    file, as (line number, text) pairs."""
    since = git(repo, "merge-base", base, "HEAD").strip()
    added, path, n = {}, None, 0
    for line in git(repo, "diff", "-U0", "--no-color", "--no-ext-diff", since).splitlines():
        if line.startswith("+++ "):
            path = line[6:] if line.startswith("+++ b/") else None
        elif line.startswith("@@ "):
            n = int(re.match(r"@@ -\S+ \+(\d+)", line).group(1))
        elif line.startswith("+") and path:
            added.setdefault(path, []).append((n, line[1:]))
            n += 1
    for path in git(repo, "ls-files", "--others", "--exclude-standard").splitlines():
        if os.path.islink(os.path.join(repo, path)):
            continue
        try:
            text = read_file(os.path.join(repo, path))
        except UnicodeDecodeError:
            continue
        if text and "\0" not in text:
            added[path] = list(enumerate(text.splitlines(), 1))
    return {p: l for p, l in added.items() if not p.endswith(("package-lock.json", ".lock"))}


def check_diff(repo, base, message_file=None):
    try:
        added = added_lines(repo, base)
    except (subprocess.CalledProcessError, FileNotFoundError) as e:
        print(f"The prose check could not read the change: {getattr(e, 'stderr', '') or e}".strip())
        return 2
    message = ""
    if message_file:
        try:
            with open(os.path.expanduser(message_file)) as f:
                message = f.read()
        except OSError as e:
            print(f"The prose check could not read the commit message at {message_file}: {e.strerror}.")
            return 2
    if not added and not message.strip():
        print("clean")
        return 0
    findings = []
    with tempfile.TemporaryDirectory() as tmp:
        # The case check reads each file where it is, so that it keeps its type and
        # the lines around the change, and reports only the lines the change adds.
        # It reads regular files only: a symlink in the change could point it at
        # any file on the machine, and it prints the lines it flags.
        targets = {}
        for p, lines in added.items():
            full = os.path.join(repo, p)
            if os.path.isfile(full) and not os.path.islink(full):
                targets[full] = (p, {n for n, _ in lines})
        if message.strip():
            copy = os.path.join(tmp, "commit-message")
            with open(copy, "w") as f:
                f.write(message)
            targets[copy] = ("commit message", None)
        # Nor does it get the credentials that the judge needs.
        env = {k: v for k, v in os.environ.items()
               if not k.startswith(("ANTHROPIC_", "CLAUDE_CODE_OAUTH", "ACTIONS_ID_TOKEN"))}
        r = subprocess.run(["python3", CASE_AUDIT, *targets], capture_output=True, text=True, timeout=60, env=env)
        last = r.stdout.strip().splitlines()[-1:] if r.stdout.strip() else []
        if r.returncode > 1 or not last or not re.fullmatch(r"clean|\d+ candidate\(s\)", last[0]):
            print(f"The case check failed: {r.stderr.strip() or 'exit ' + str(r.returncode)}")
            return 2
        for hit in r.stdout.splitlines():
            m = re.match(r"(.*):(\d+): \[([^\]]+)\] (.*)", hit)
            if not m or m.group(1) not in targets:
                continue
            name, keep = targets[m.group(1)]
            if keep is None or int(m.group(2)) in keep:
                findings.append(f"{name}: opens on a lower-case word or inline code ({m.group(3)}): \"{m.group(4)[:100]}\"")
    sections = {"file path=\"" + p + "\"": "\n".join(t for _, t in l) for p, l in added.items()}
    if message.strip():
        sections["commit-message"] = message
    habits, error = judge(sections, DIFF_TEXT)
    findings += [f"`{f['habit']}`: \"{f['sentence']}\" → \"{f['rewrite']}\"" for f in habits]
    for f in findings:
        print("- " + f)
    if error:
        print(f"The writing habits could not be judged: {error}.")
        return 2
    if not findings:
        print("clean")
    return 1 if findings else 0


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--diff":
        if len(sys.argv) not in (4, 5):
            print("usage: gh-prose-check.py --diff <repo> <base> [<message file>]")
            sys.exit(2)
        sys.exit(check_diff(*sys.argv[2:]))
    try:
        event = json.load(sys.stdin)
    except Exception:
        sys.exit(0)
    tool, ti = event.get("tool_name", ""), event.get("tool_input") or {}
    got = texts_from_bash(ti.get("command", "")) if tool == "Bash" else None
    if not got or not (got[0].strip() or got[1].strip()):
        sys.exit(0)
    title, body = got
    key = hashlib.sha256(f"{title}\0{body}".encode()).hexdigest()
    os.makedirs(PASSED, exist_ok=True)
    if os.path.exists(os.path.join(PASSED, key)):
        sys.exit(0)

    findings = mechanical(title, body)
    habits, error = judge({"title": title, "body": body})
    findings += [f"`{f['habit']}`: \"{f['sentence']}\" → \"{f['rewrite']}\"" for f in habits]
    if findings:
        out("deny", "The text for GitHub breaks the writing habits (the writing skill has each habit's entry). "
            "Rewrite these sentences, keeping their meaning, then post again:\n- " + "\n- ".join(findings))
    open(os.path.join(PASSED, key), "w").close()
    if error:
        out(context=f"The writing check for GitHub could not run: {error}. The text was posted unchecked; "
            "check it with /writing check and edit the post if needed.")
    sys.exit(0)


if __name__ == "__main__":
    main()
