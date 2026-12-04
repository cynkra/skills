# skills

Claude Code plugins for working on code with an agent: a git and GitHub workflow, R package work, and two catalogues of habits that agents fall into, one for code and one for prose.

| Plugin | Skills |
|---|---|
| `workflow` | `commit`, `pr`, `merge`, `fix`, `review`, `report`; `audit`, which audits a repo, an issue or a PR's change for habits that assistants bring to code; `writing`, which checks prose against habits that make it hard to read |
| `r-pkg` | `work`, a task env for one or more R packages with a library of its own; `check`, an R package's tests, formatter, linter and spell check; `release`, a release to CRAN |

## Install

```
/plugin marketplace add <url of this repo>
/plugin install workflow@nbenn-skills
/plugin install r-pkg@nbenn-skills
```

Skills then appear namespaced, as `workflow:commit`.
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

[`profile.schema.yml`](plugins/workflow/profile.schema.yml) lists every key with its type, default and meaning.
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

Data that a skill reads beyond that sits in `.claude/skill-config/<skill>/`: a project's own habits and examples for `/audit`, which `/review` and `/fix` audit against too.
Without settings, each skill uses defaults that detect what they can from the repo.

## Rules

The `workflow` plugin also carries rules: how to write for people and for GitHub, how to reason about premises and recommendations, how to watch CI, when to re-check for duplicate issues, what may go into public text, and how to stay inside one's own task env.
Its SessionStart hook loads them into every session, and again after `/clear` and compaction, so they hold outside the skills too.
They are templates in `plugins/<plugin>/rules/`, rendered with the project profile; a project turns one off with `rules: {off: [<name>]}`.

A rule with `paths:` in its frontmatter loads only when a tool first reads or edits a matching file, once per session.
The `r-pkg` plugin's rules work this way: R code style, documentation and tests, and roxygen, for `.R`, `.Rd`, `NAMESPACE` and `DESCRIPTION` files.

A project's own rules go in `.claude/skill-config/rules/`, as Markdown (`<name>.md`) or as templates that read the profile (`<name>.md.njk`), with `paths:` where they apply to some files only.
The `workflow` plugin loads them the same way, so they also hold in a session started in a repo below the project, where Claude Code would not read the project's `.claude/rules/`.

## Hooks

Besides the rules, the plugins' hooks:

- block commands that hit other sessions' processes (`pkill -f`, `killall`, killing by port) or rewrite pushed history (`git push --force`; `--force-with-lease` asks), and name the safer command;
- refuse edits to `.Rd` files and `NAMESPACE` that roxygen generated, pointing to the roxygen comment in `R/`;
- check text that `gh` is about to post (an issue, a PR, a comment) against the `writing` catalogue, with a second `claude` as the judge, and block it with the habits it breaks; `GH_PROSE_CLAUDE` names that command when `claude` alone is not logged in;
- tell compaction what to keep verbatim: the task env, branches, issues and PRs, background processes, open questions and the user's decisions.

## The habit catalogues

- `audit` ships a general catalogue in `plugins/workflow/skills/audit/references/`: each habit says what the assistant does, what to do instead, why it fails, examples, what is not the habit, and the concept that the literature knows it as, such as Fowler's Middle Man or Ousterhout's shallow modules.
- `writing` ships a catalogue of prose habits in `plugins/workflow/skills/writing/references/`, each grounded in work on clear writing (Williams, Gopen and Swan, Simplified Technical English, the plain language guidelines), with before and after pairs.

Both grow from corrections: when the user objects to code or to a sentence, the skill drafts an example or a new habit for the user to accept.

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

## Validate

```
claude plugin validate --strict .
claude plugin validate --strict plugins/workflow
claude plugin validate --strict plugins/r-pkg
```

## License

MIT, see [LICENSE](LICENSE).
