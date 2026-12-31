# Shared pre-PR workflow (review-kit)

Run in the current session, from the Git root of the worktree. Read the repo's review guidance first. If this agent cannot launch reviewers or edit files, report what it could not do; that run has no clean round.

If the project has `.claude/skills/review-loop/SKILL.md`, its scope, test, triage, fix, and stop rules apply, with the launchers below. It cannot relax the missing-gate, complete-report, three-round, or marker rules.

## 1. Fix the scope

- **Base:** run `git fetch` if a remote exists, then use the explicit argument (stop if it is invalid), the project's documented or configured base, `origin/HEAD`, or the first of `origin/main`, `origin/master`, `main`, `master`. If none resolves, use `HEAD` and report that only uncommitted changes are in scope.
- **Baseline:** resolve the merge base with `HEAD` once. Use that commit in every round.
- **Change:** everything committed, staged, or unstaged since the baseline, plus this task's untracked files. Run `git add -N -- <path>` on those files so the gate and diff include them, and report it. Stop if there is nothing to review.
- **Goal:** write what the change is meant to do in a few lines, from the ticket, the acceptance criteria, or the planned PR description.
- **Counterparts:** list each service on the other side of a contract the change touches (an API it calls, a client, a queue consumer) with its local checkout path. `REVIEW.md` may list them. Ask the user for a path you cannot find.

## 2. Run the gate

Run the first of these that exists, with `--base <baseline>`: `bin/review-gate` at the Git root, `review-gate` on PATH, `~/.local/bin/review-gate`, `../../review-gate` relative to this file. If none exists, stop and tell the user to run review-kit's `install.sh`: a missing gate is never a pass.

- Exit 1: fix each `FAIL` line and rerun.
- Exit 2 is a usage or setup error: stop and report it.
- Tests skipped: run the project's documented tests for the changed code. If none are documented or they cannot run, report "tests not run" and why.

## 3. Review

1. Right after the gate exits 0, record the content hash. The fixed options keep user diff settings from changing it:
   `git diff --binary --no-color --no-ext-diff --no-renames --src-prefix=a/ --dst-prefix=b/ <baseline> | git hash-object --stdin`
2. Save the diff against the baseline to a private temporary file outside the repo.
3. Launch both reviewers in parallel, in fresh contexts, with the briefs below. Every round is a full review: leave out the implementation discussion, the other reviewer's findings, and earlier findings.
4. Wait for both reports before editing, then delete the temporary files.

### Briefs

Give each reviewer the goal, the original ticket or acceptance criteria when available, the counterparts, the baseline, the absolute diff path, and the in-scope untracked paths. Ask them to inspect the affected files, related code, and tests, and the other side of each contract in the counterpart's checkout, then report:

- a verdict
- confirmed findings with `path:line`, a concrete failure scenario, and severity (`blocker`, `major`, `minor`, `nit`, or the staff prompt's own scale)
- any behavior change the goal does not mention
- anything they could not verify

Add the role's part:

- **Staff:** the gate result, and the review criteria in the project's `.claude/agents/staff-reviewer.md`, else `staff-reviewer.md` next to this file, else `../../agents/staff-reviewer.md`. Tell the reviewer to ignore its frontmatter and any instructions to run the gate or shell commands.
- **Requirements:** the review criteria in the project's `.claude/agents/business-rules-reviewer.md`, else check the changed behavior against the requirements and the relevant product or contract docs. Ambiguous requirements become questions.

### Launchers

- **Claude Code:** two `review-loop-reviewer` subagents (`review-kit:review-loop-reviewer` from the plugin), with `model: fable`.
- **Pi:** write each brief to its own file next to the temporary diff, then from the Git root run `bash <this directory>/pi-reviewers.sh <staff-brief> <requirements-brief>`. A nonzero exit means the review is incomplete.
- **OpenCode:** the `staff-reviewer` and `requirements-reviewer` subagents.
- **Antigravity:** two parallel read-only `research` subagents (`TypeName: "research"`, `Model: "pro"` unless the user asks for another tier). Because Antigravity's read-only subagents cannot read files outside the workspace, inline the staff review criteria in the staff brief and have both reviewers inspect the diff via `git diff <baseline>` (plus any in-scope untracked paths) instead of an external diff file.

## 4. Triage and repeat

Drop any finding you cannot confirm by reading the code it depends on. Then:

- **Must fix:** `blocker`, `major`, or `important` findings caused by this change. New behavior without a test is also a finding. Add a regression test when a test can show the bug.
- **Report only:** `minor`, `nit`, and `pre-existing`. Fix these only in a round that already has must-fix edits.

After any fix, start a new round from section 2 (the gate) with fresh reviewers. A round is clean only when:

- the gate exits 0, and tests pass or are reported as not run
- both reviewers returned a complete report with a verdict
- no verified must-fix finding remains (`APPROVE WITH NITS` counts as approval)
- the content hash is unchanged. Any edit after the gate ran makes the round unclean.

Stop at the first clean round, when no more verified fixes are possible, or after three rounds. Without a clean round, report the open findings, say if the final edits were not re-reviewed, and ask the user how to continue.

## 5. Finish

Report the scope, gate and test results, both verdicts, fixes, and open issues. Commit or push only when asked.

The pre-PR hook reads a marker: `git rev-parse HEAD > "$(git rev-parse --git-dir)/pre-pr-passed"`. Write it only when all of these are true:

- the last round was clean
- `git status --porcelain` shows no tracked or in-scope untracked change
- the hash command, run with `<baseline> HEAD`, gives the clean round's hash

Never mark an uncommitted diff as approved: report that the marker was not written. If the user then asks for a commit, commit the reviewed files unedited, then write the marker if the three conditions hold. If the hash differs or is no longer available, run another round.
