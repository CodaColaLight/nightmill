# 0014: Spec review means the spec has landed: its pull request is merged and its checks passed

Date: 2026-12-31

Status: accepted by the maintainer's approval of the spec of iteration 155 (#275)

Amends: 0007, what /next reads before it accepts an approval

## Question

When does a story stand at Spec review, and what must hold of its spec before an approval of it counts?

## Decision

- **The meaning.** Spec review means: the spec pull request is merged into the base branch and its checks passed;
  waiting for the maintainer's approval (or for `approval.sh --by-rule`). "Its checks passed" is the
  `statusCheckRollup` state `SUCCESS` of the pull request's last commit.
- **Set only once it holds.** The agent sets Spec review only through `scripts/step.sh`, which requires `--pr <pr>`
  with that status and runs `scripts/approval.sh --issue <n> --landed --pr <pr>` before any board call. When the spec
  has not landed (open, red, merged into another branch, held back by a blocking finding) nothing is set, the step
  exits 7 and the story stays at Spec.
- **A story an earlier version left at Spec review.** When `/spec` resumes such a story (rows R1 and R2 of
  `skills/spec/resume.md`), it first makes the landed check; when the spec has not landed, it sets the status back to
  Spec and goes on as for a story at Spec.
- **The same state for every approval.** `/next`, after it finds an approval by any route (the board's status change
  of 0007, the label or review of 0006, by rule, with approval off) and before its claim, runs
  `approval.sh --issue <n> --landed` and stops, changing nothing, when the spec has not landed or the check cannot be
  made. The merged and checks conditions of `approval.sh --by-rule` (0009 and 0012) are the same check, shared in one
  function.

## The flow it keeps

The eight statuses, their order and who sets each stay: the agent sets Spec and Spec review, only the maintainer sets
Ready, and only the maintainer or `approval.sh --by-rule` sets Approved. The conditions of 0009 and 0012 stay, in their
order and with their texts; they share the landed state. What changes is the moment the agent sets Spec review and one
more condition `/next` reads before it accepts an approval.

## Why

Before, `/spec` set Spec review right after it opened the spec pull request and enabled auto-merge, so a spec in an
open, red pull request stood at Spec review, the board showed it as waiting for the maintainer, and a person could
approve a spec that never landed while `--by-rule` refused the same state. One meaning, read by one check, makes the
board, the documents and both routes to Approved agree. "The spec pull request is open" was the other choice; it would
have left a red spec shown as waiting for approval.
