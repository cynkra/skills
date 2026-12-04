---
name: report
description: Use when the user asks to write up or file an issue or bug report, often upstream or in another repo, as in "file an issue", "report this upstream", "draft a bug report for X" or `/report`.
argument-hint: "[what to report, and the target repo]"
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/../../scripts/render-skill.sh" *)
---

# Report

Write a bug report or issue about $ARGUMENTS, then file it: after the user has reviewed the draft for a repo someone else maintains, on the instruction alone for the user's own repos.

!`"${CLAUDE_SKILL_DIR}/../../scripts/render-skill.sh" "${CLAUDE_SKILL_DIR}"`
