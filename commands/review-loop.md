---
description: Run the review-kit pre-PR skill for the current Git worktree
argument-hint: "[base ref]"
model: opus
---

Load the installed `pre-pr` skill (`review-kit:pre-pr` when using the plugin) and follow its shared workflow for Claude Code. If a project skill with the same name has no shared workflow, read `~/.claude/skills/pre-pr/workflow.md`. Use `$ARGUMENTS` as the optional base ref.
