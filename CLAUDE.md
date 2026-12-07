# CLAUDE.md

Shared skills, consumed by several projects. See README.md for the layout.

- Skills target Claude Code only, in Anthropic's plugin format. Claude-only
  features (`` !`cmd` `` injection, `$ARGUMENTS`, `${CLAUDE_SKILL_DIR}`,
  `argument-hint`, `disable-model-invocation`) are fine to use. Should
  another harness (Codex, …) ever be needed, generate copies for it from
  this source rather than restricting the source to a portable subset.

## What goes where

- No project facts in a skill: repo or package names, issue numbers,
  reviewers, project-only branches or tools. A skill detects what it can
  from the repo it runs in (e.g. `air.toml` vs `.lintr`) and reads the rest
  from the project's profile (below).
- **blockr's workflow is the reference.** A template's text is blockr's,
  with its project facts turned into profile values; where projects
  differ, blockr's way wins unless the difference is a value.
- Examples are fine and often the best part of a skill, but say what they
  show in general terms; a project's package names as the only
  illustration are not. Examples carry no links to the PRs or issues
  they came from, and rules no "Taught by" lines: the sentence holds the
  lesson.
- Project-only skills (one project's release target, its spec or rewrite
  process, its dev servers), its rules, guidance and settings live with the
  project, not here.
- **This repo is meant to be public.** Nothing goes in that a private repo
  holds, no link into one, and no detail of a client's data, deployment or
  infrastructure. Check against the `public-text` rule before committing.

## Project settings: profile first, blocks second

A skill that varies by project is a Nunjucks template, `template.md.njk`
(Jinja's syntax). A project varies it in two ways, in this order:

1. **Values, from the project profile** `.claude/skill-config/project.yml`,
   which the template reads as `project.*`: strings, lists, enums and
   switches, such as the repos' owners, the formatting gate or whether
   issues build on design pages. `profile.schema.yml` (in `plugins/wf`,
   copied into every templated plugin) defines every key with its type,
   default and description; defaults describe a single-repo project. A
   difference between projects becomes a key when it is a value; a new key
   is cheaper than a project carrying a section of its own.
2. **Blocks, for prose no value captures.** Every `##` section is a named
   block, which a project extends (`{{ super() | trim }}` plus its text) or
   replaces; a few inner blocks sit where prose varies mid-section (release
   CI, build traps, audit's reading notes). This is the escape hatch, not
   the way to configure a skill: an override that only restates a value
   belongs in the profile.

- **`SKILL.md`** holds only the frontmatter, with an `allowed-tools` entry
  that approves the render script; the heading and every line that uses
  `$ARGUMENTS` or `$0` (injected output is not scanned again, so they stay
  here); and one injection that runs `../../scripts/render-skill.sh`.
  `commit` is the smallest example.
- **The template** holds the rest, each `##` section wrapped in
  `{% block <name> %}` with a short, stable name; renaming one breaks the
  overrides that use it. `{{ path | home }}` turns a leading `~` into
  `$HOME` for shell code. Use
  `{{ skill_dir }}` for the skill's own files, `skill_file("rel")` to read
  one, `{{ settings_dir }}` and `read("rel")` for data next to the
  project's settings, such as the audit's habits. Literal `{{` or
  `{%` in the text go inside `{% raw %}…{% endraw %}`.
- **A project's settings** are the nearest `.claude/skill-config` at or
  above the working directory: `project.yml`, overrides in `<skill>.njk`
  (starting with `{% extends "template.md.njk" %}`), and data in
  `<skill>/`, such as the project's audit habits.
- **The renderer** (`scripts/render.mjs`, Node and nunjucks) never fails:
  an unknown block or a broken override gives the defaults with a note to
  tell the user, a profile key that is unknown or of the wrong type takes
  its default with a note, a missing renderer gives the template unrendered, and a
  rendered skill above 25 KB starts with an error and is written to a file
  to read in full (Claude Code hands over only about 30 KB of injected
  output). nunjucks and yaml are in each plugin's `package.json` with a lockfile,
  which Claude Code installs with the plugin.
- **One renderer, copied.** The canonical copy is in `plugins/wf`;
  every other plugin with a templated skill carries an identical copy,
  since an installed plugin cannot reach another's files. After changing
  it or the schema, run `tools/sync-renderer.sh`; `tools/sync-renderer.sh --check` reports
  copies that differ.
- **Check before committing:** `node tools/check-templates.mjs
  [<skill-config dir>...]` renders every templated skill with the defaults
  and with each project's settings, and fails on a profile problem, an
  override that is not applied, an unknown block, a leftover tag, or a
  skill above the limit. It renders the rules as the hooks do, too, and
  fails on a part at the cap or a part without a hook entry.
- **CI** (`.github/workflows/check.yml`) runs these checks on every PR and
  push to main, with `tools/validate.sh` (`claude plugin validate`, failing
  on any warning but the missing version), and `tools/install-check.sh`:
  it installs each plugin from the checkout into a throwaway HOME and runs
  every skill's `!` injection and every SessionStart hook on the installed
  copy, failing on one that errs or reports a problem.
- **The prose check in CI** (`.github/workflows/prose.yml`) runs
  `gh-prose-check.py --diff` on each PR from this repo. It runs on
  `pull_request_target`, so the workflow and the script are main's and the
  PR is only read. It signs in to Claude by workload identity federation:
  the rule matches only runs on `refs/heads/main`, so code from a branch
  never gets a token. The repo variables `ANTHROPIC_FEDERATION_RULE_ID`,
  `ANTHROPIC_ORGANIZATION_ID`, `ANTHROPIC_SERVICE_ACCOUNT_ID` and
  `ANTHROPIC_WORKSPACE_ID` name the rule; no secret is stored. A change
  to the workflow or the script takes effect once it is on main.
- When most of a skill would be overrides, it is a project skill, not a
  shared one.

## Rules

- A Claude Code plugin cannot ship `.claude/rules/` files, so the
  `wf` plugin's rules load through its SessionStart hook
  (`hooks/hooks.json`, matcher `startup|clear|compact`: not `resume`, where
  the earlier copy is still in the conversation). The hook runs
  `render.mjs --rules <n>`, which renders `rules/*.md.njk` with the profile
  and packs them into parts under the hook's cap of 10,000 characters;
  hooks.json has one entry per part, and the check tool fails when the
  rules need more parts than it has entries.
- A rule with `paths:` (globs, as in `.claude/rules`) is left out of the
  SessionStart parts. A PostToolUse hook on `Read|Edit|Write|MultiEdit`
  runs `render.mjs --path-rules <n>`, which injects the rules matching the
  tool's file once per session (a marker per rule in
  `$TMPDIR/claude-path-rules/<session>/`); a SessionStart hook on
  `clear|compact` runs `--path-rules-reset`, so they load again after the
  context lost them. `r` carries its R rules this way.
- The same modes with `--project` take the project's own rules from
  `rules/` in its settings directory (`*.md` verbatim, `*.md.njk`
  rendered), labelled "Project rule"; the `wf` plugin's hooks run
  them, with markers of their own. Claude Code reads `.claude/rules` only
  where a session starts, and the settings directory is found from below.
- A rule belongs here when it must hold outside any skill (a skill counts
  only while it is loaded) and is about the workflow, not one person's
  editor or machine.

## Guards and other hooks

- A rule that names a command never to run is better as a PreToolUse
  hook that denies it: the model can overlook a rule, not a deny. The deny
  reason names what to do instead, since the model reads it and acts on
  it. `scripts/bash-guard.py` (wf) and `scripts/rd-guard.py`
  (r) are the examples; both strip quoted text and heredocs first, so
  a command that only mentions the pattern passes, and fail open.
- `scripts/gh-prose-check.py` judges text for `gh` against the `writing`
  skill's catalogue in the same plugin; the judge is `$GH_PROSE_CLAUDE`
  (default `claude`). With `--diff <repo> <base> [<message file>]` it
  judges the lines that a change adds and its commit message instead.
  Every change to this repo passes this check before the commit, as the
  `contribute` skill's review step says.
- `hooks/compact.md` is printed by the PreCompact hook and becomes part of
  the compaction instructions: what the summary must keep verbatim.
- Skills name a rule as "the `<name>` rule"; each part labels its rules so.

## Skills calling skills

- Refer to another skill by its bare name (`/work`, "the `check` skill"),
  never by `plugin:skill` and never by a path into another skill's
  directory: installs differ (symlinks into `.claude/skills/` keep bare names, a
  marketplace install namespaces them).
- A skill's own scripts are called as `${CLAUDE_SKILL_DIR}/scripts/...`.
  Another skill's scripts are reached by invoking that skill, or through a
  command that skill documents for callers.
- A companion skill that may be absent (project-only) is optional: "if the
  project has a `<name>` skill, …". Its absence never blocks.
- `disable-model-invocation: true` makes a skill user-only: its
  description stays out of context and only `/name` loads it. Use it for
  skills the user starts deliberately (releases, CI dispatches, phases),
  never for one that another skill invokes, or that the user asks for in
  prose: the model cannot invoke a user-only skill, not even from a skill.
  Reading another skill's file by path still works.

## Shape

- SKILL.md stays an index, under ~300 lines: procedures that only some runs
  need go to `references/`, deterministic steps to `scripts/`. Link
  references from the step that needs them.
- Keep a sentence only if deleting it would change what the agent does.
  Incident narratives shrink to the rule plus, at most, a one-line example.
- `description` says when to use the skill, with phrasings a user would type;
  it does not summarize the steps.

## Changes

- The plugins carry no `version`: Claude Code then takes the commit as the
  version, so every pushed commit is an update for every install. Do not
  add one; a fixed version holds installs back until it changes.
- Run `claude plugin validate` on the marketplace and the changed plugin
  before committing. Its only warning should be the missing version.
- Before the repo goes public, its history is squashed into one root
  commit, since earlier commits name private hosts and paths. The
  force-push is the user's; installs then need `/plugin marketplace update`.
