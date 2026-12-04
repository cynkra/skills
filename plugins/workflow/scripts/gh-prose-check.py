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
GH_PROSE_MODEL the model (default: sonnet). GH_PROSE_JUDGE names a whole
command to run instead, for tests; it gets the prompt on stdin and prints
the JSON verdict."""

import glob
import hashlib
import json
import os
import re
import shlex
import subprocess
import sys

PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOGUE = os.path.join(PLUGIN, "skills/writing/references")
CASE_AUDIT = os.path.join(PLUGIN, "scripts/case-audit.py")
PASSED = os.path.join(os.environ.get("TMPDIR", "/tmp"), "claude-gh-prose-passed")
MODEL = os.environ.get("GH_PROSE_MODEL", "sonnet")

GH_WRITE = re.compile(
    r"\bgh\s+(?:(?:issue|pr)\s+(?:create|edit|comment|review)|release\s+(?:create|edit)|api\b)"
)
HEREDOC = re.compile(r"<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n(.*?)\n\s*\1\b", re.S)
FILE_FLAGS = ("--body-file", "--input", "-F", "--field", "-f", "--raw-field", "--notes-file")
TEXT_FLAGS = ("--title", "-t", "--body", "-b", "--notes", "-n")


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


def judge(title, body):
    """The writing habits, judged by a model. Returns (findings, error)."""
    files = sorted(glob.glob(os.path.join(CATALOGUE, "habits", "*.md")))
    if not files:
        return [], "the writing skill's catalogue is not installed"
    catalogue = "\n\n".join(read_file(f) for f in files)
    prompt = f"""You check text that is about to be posted to GitHub against a catalogue of writing habits.
Report only clear violations: a sentence that a careful reader would have to read twice because of one of these habits.
Do not report matters of taste, code, commands, quotations, names, or anything the habit's "Not this habit" excludes.
For each violation give the habit's ID, the sentence as it stands, and a rewrite that keeps its meaning, facts and links.
If there are none, return an empty list.

<catalogue>
{catalogue}
</catalogue>

<title>
{title}
</title>

<body>
{body}
</body>"""
    schema = {"type": "object", "required": ["findings"], "properties": {"findings": {"type": "array", "items": {
        "type": "object", "required": ["habit", "sentence", "rewrite"],
        "properties": {"habit": {"type": "string"}, "sentence": {"type": "string"}, "rewrite": {"type": "string"}}}}}}
    judge_cmd = os.environ.get("GH_PROSE_JUDGE")
    cmd = shlex.split(judge_cmd) if judge_cmd else [
        os.environ.get("GH_PROSE_CLAUDE", "claude"), "-p", "--model", MODEL, "--tools", "", "--setting-sources", "",
        "--no-session-persistence", "--output-format", "json", "--json-schema", json.dumps(schema)]
    try:
        r = subprocess.run(cmd, input=prompt, capture_output=True, text=True, timeout=150)
        data = json.loads(r.stdout)
        verdict = data.get("structured_output") or data
        if isinstance(verdict.get("result"), str) and "findings" not in verdict:
            verdict = json.loads(verdict["result"])
        return verdict["findings"], None
    except FileNotFoundError:
        return [], "the claude CLI is not on PATH"
    except subprocess.TimeoutExpired:
        return [], "the model took longer than 150 s"
    except Exception as e:
        return [], f"the model's answer could not be read ({type(e).__name__})"


def main():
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
    habits, error = judge(title, body)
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
