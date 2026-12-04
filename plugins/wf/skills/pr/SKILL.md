---
name: pr
description: Use when the user asks to push the current branch and open a pull request, as in "open a PR", "push this", "make a draft PR" or `/pr`, or to watch the PR's CI or answer its review comments.
argument-hint: "[optional context]"
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/../../scripts/render-skill.sh" *)
---

# Create Pull Request

Push the current branch and open a draft PR: $ARGUMENTS

!`"${CLAUDE_SKILL_DIR}/../../scripts/render-skill.sh" "${CLAUDE_SKILL_DIR}"`
