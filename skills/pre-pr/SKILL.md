---
name: pre-pr
description: Review a finished change before opening or updating a pull request. Run the review gate and two independent reviewers, verify their findings, and fix confirmed blockers. Use when asked to run the pre-PR checks or review loop, or when a require-pre-pr hook blocks a PR.
argument-hint: "[base ref]"
model: opus
---

# Pre-PR review loop (review-kit)

Follow [the shared workflow](workflow.md), using the caller's base ref if one was given.
