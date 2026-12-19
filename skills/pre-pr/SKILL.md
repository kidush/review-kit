---
name: pre-pr
description: Review a finished change before opening or updating a pull request. Run the review gate and two independent reviewers, verify their findings, and fix confirmed blockers. Use when asked to run the pre-PR checks or review loop, or when a require-pre-pr hook blocks a PR.
argument-hint: "[base ref]"
model: opus
---

# Pre-PR review loop (review-kit)

Follow [the shared workflow](workflow.md) from the current project session. Use the optional base ref supplied by the caller. The workflow selects the reviewer launcher for Claude Code, Pi, or OpenCode.
