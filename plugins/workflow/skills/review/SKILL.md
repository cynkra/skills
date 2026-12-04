---
name: review
description: Use when the user asks to review a pull request, as in "review #123", "review this PR", "take over PR 45" or `/review`, either with a verdict posted to GitHub or by fixing the PR on its own branch.
argument-hint: "[pr-number]"
disable-model-invocation: true
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/../../scripts/render-skill.sh" *)
---

# Review a pull request

Review pull request $ARGUMENTS end-to-end.

If `$ARGUMENTS` is empty, list the five most recently updated open PRs in the current repo and ask the user which one to review:

```sh
gh pr list -L 5 --json number,title,headRefName,updatedAt,author \
  --jq '.[] | "#\(.number) — \(.title)  (\(.headRefName), updated \(.updatedAt), @\(.author.login))"'
```

Present them as a numbered plain-text list to answer in-line, as `~/.claude/rules/chat-output.md` says for every question. Do not pick one yourself.

!`"${CLAUDE_SKILL_DIR}/../../scripts/render-skill.sh" "${CLAUDE_SKILL_DIR}"`
