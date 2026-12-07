# skills

Claude Code plugins for working on code with an agent: a git and GitHub workflow, R package work, and two catalogues of habits that agents fall into, one for code and one for prose.

| Plugin | Skills |
|---|---|
| `wf` | `commit`, `pr`, `merge`, `fix`, `review`, `report`; `audit`, which audits a repo, an issue or a PR's change for habits that assistants bring to code; `writing`, which checks prose against habits that make it hard to read; `contribute`, which takes a change to these skills from any project to this repo as a PR |
| `r` | `work`, a task env for one or more R packages with a library of its own; `check`, an R package's tests, formatter, linter and spell check; `release`, a release to CRAN |

## Install

```
/plugin marketplace add <url of this repo>
/plugin install wf@nbenn-skills
/plugin install r@nbenn-skills
```

Skills then appear namespaced, as `wf:commit`.
They also work linked into a project's `.claude/skills/` by name, where they keep their bare names (`/commit`); the skills refer to each other by bare name for that reason.

## Configuring them for a project

A project describes itself in a profile, `.claude/skill-config/project.yml`, the nearest one at or above the working directory:

```yaml
repos:
  owners: [my-org]
  checkout: ~/projects/<repo>
language: r
formatting_gate: lintr
commit:
  subject: conventional
  scopes:
    - { name: api, covers: "`R/api-*.R`" }
    - { name: misc, covers: cross-cutting }
```

[`profile.schema.yml`](plugins/wf/profile.schema.yml) lists every key with its type, default and meaning.
When a skill loads, a small renderer (Node, nunjucks) fills the skill's template with these values, so the agent reads one skill written for the project.
A key that is unknown or of the wrong type takes its default, and the skill says so.

For prose that no value captures, every `##` section of a template is a named block, which a project extends or replaces in `.claude/skill-config/<skill>.njk`:

```
{% extends "template.md.njk" %}
{% block checks %}
{{ super() | trim }}
Lint needs no install first: the `.lintr.R` loads the worktree itself.
{% endblock %}
```

Data that a skill reads beyond that sits in `.claude/skill-config/<skill>/`: a project's own habits for `/audit`, and what it counts as not one of the general ones, which `/review` and `/fix` audit against too.
Without settings, each skill uses defaults that detect what they can from the repo.

## Rules

The `wf` plugin also carries rules: how to write for people and for GitHub, how to reason about premises and recommendations, how to watch CI, when to re-check for duplicate issues, what may go into public text, and how to stay inside one's own task env.
Its SessionStart hook loads them into every session, and again after `/clear` and compaction, so they hold outside the skills too.
They are templates in `plugins/<plugin>/rules/`, rendered with the project profile; a project turns one off with `rules: {off: [<name>]}`.

A rule with `paths:` in its frontmatter loads only when a tool first reads or edits a matching file, once per session.
The `r` plugin's rules work this way: R code style, documentation and tests, and roxygen, for `.R`, `.Rd`, `NAMESPACE` and `DESCRIPTION` files.

A project's own rules go in `.claude/skill-config/rules/`, as Markdown (`<name>.md`) or as templates that read the profile (`<name>.md.njk`), with `paths:` where they apply to some files only.
The `wf` plugin loads them the same way, so they also hold in a session started in a repo below the project, where Claude Code would not read the project's `.claude/rules/`.

## Hooks

Besides the rules, the plugins' hooks:

- block commands that hit other sessions' processes (`pkill -f`, `killall`, killing by port) or rewrite pushed history (`git push --force`; `--force-with-lease` asks), and name the safer command;
- refuse edits to `.Rd` files and `NAMESPACE` that roxygen generated, pointing to the roxygen comment in `R/`;
- check text that `gh` is about to post (an issue, a PR, a comment) against the `writing` catalogue, with a second `claude` as the judge, and block it with the habits it breaks (see [the judge's sign-in](#the-judges-sign-in));
- tell compaction what to keep verbatim: the task env, branches, issues and PRs, background processes, open questions and the user's decisions.

### The judge's sign-in

The judge is a `claude -p` that the hook starts, and it needs a sign-in of its own.
A session of the Claude desktop app does not pass its sign-in on, and a token that a terminal sets in `CLAUDE_CODE_OAUTH_TOKEN` does not reach the app either.
Sign the CLI in once with `claude auth login` in a terminal: it keeps that sign-in and renews it as the hook uses it.
Where that is not possible, `GH_PROSE_CLAUDE` names another command to judge with, one that is signed in.
Without a sign-in, the text goes through with only the case check, and the agent sees a note that names this fix.

## The habit catalogues

- `audit` ships a general catalogue in `plugins/wf/skills/audit/references/`: each habit says what the assistant does, what to do instead, why it fails, examples, what is not the habit, and the concept that the literature knows it as, such as Fowler's Middle Man or Ousterhout's shallow modules.
- `writing` ships a catalogue of prose habits in `plugins/wf/skills/writing/references/`, each grounded in work on clear writing (Williams, Gopen and Swan, Simplified Technical English, the plain language guidelines), with before and after pairs.

Both grow from corrections, which the skill drafts for the user to accept: a new habit, grounded in a known concept, when no habit covers the correction, and for code also a line on what is not a habit.
The `contribute` skill takes an accepted habit to this repo as a PR.

## Layout

```
.claude-plugin/marketplace.json   catalogue of the plugins below
plugins/<plugin>/
  .claude-plugin/plugin.json      name, version
  skills/<skill>/SKILL.md         one skill per directory
  skills/<skill>/references/      loaded on demand
  skills/<skill>/scripts/         deterministic helpers, called via ${CLAUDE_SKILL_DIR}
  rules/<name>.md.njk             rules, loaded by the plugin's hooks
  hooks/hooks.json                the hooks (rules, guards, compaction)
  scripts/                        the renderer, the guards and helpers the rules name
```

## Checks

CI runs these on every PR and every push to main; run them locally before pushing:

```
node tools/check-templates.mjs
tools/sync-renderer.sh --check
tools/validate.sh
tools/install-check.sh
```

The script `tools/validate.sh` runs `claude plugin validate` on the marketplace and each plugin and fails on any warning but the missing version, which the plugins leave out on purpose.
Each PR from this repo also gets a prose check of the lines it adds and of its commit messages (the `prose` job in `.github/workflows/check.yml`); a fork's PR is skipped, since GitHub gives it no token to sign in with.

## License

MIT, see [LICENSE](LICENSE).
