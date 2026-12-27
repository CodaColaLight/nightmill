# 0012: a project can turn the maintainer's approval of specs off; a script then sets Approved, and Ready stays the maintainer's

Date: 2026-12-27

Status: accepted by the maintainer's approval of the spec of iteration 142 (#522)

Amends: who sets Approved in 0006, 0007 and 0009, for a project with approval.required false

## Decision

- Approval is off only when `approval.required` is the boolean `false` in the base branch's config; absent or any other
  value is on. The eight statuses and their order stay. With it off, `scripts/approval.sh --issue <n> --by-rule`, which
  `/spec` runs at its stop, sets Approved, never the model; `approval.byRule` is then not read.
- Only the maintainer turns it off or on, by merging that change into the base branch. An agent writes the change only
  when the maintainer asks, and never enables auto-merge on it.
- A story passes, whatever its priority and areas, only when all of these conditions of 0009 hold, in order: the status
  is Spec review; the issue is an open story; the spec comment names no open blocking finding; the body was not edited
  after it; the story has not passed since it; the spec pull request is merged; its last specReviewer review has 0
  blocking findings; its checks are SUCCESS; and the merged spec says `Story trigger: none.`
- What still stops a story: a condition that fails (the first is named, nothing changes and the story waits for the
  maintainer); the maintainer moving it back, after which only an admin's approval starts it, unless a new spec comment
  follows; the pause and the limits; and approval turned on again before `/next` starts it.
- The mark on the board is the label `approval-off`, with a comment `Passed with approval off: ...`. A story at Approved
  or later without the label was approved by a person, or passed by `approval.byRule`, as its comment says. The label
  is never read as an approval. Whoever moves a passed story back removes it; else `/next` does, right after its claim,
  when the approval it found is not one with approval off.
- `/next` checks the conditions again, without the status and the earlier pass. The comment never covers a later change
  to Approved: that one needs an admin, as in 0007.
- That call is the only new way through the gate. The guard and `scripts/step.sh` refuse every status edit to Ready or
  Approved as before, and Ready is set only by the maintainer in both settings.

## Why

Some projects want a reviewed spec to go straight on to implementation. The price is that the maintainer's look at the
issue before Ready is the last one by a person before the code merges. Whoever can edit the issue can change its text
after Ready and before `/spec` reads it, and then only the data rule and the reviewers, both models, stand in between.
After the spec comment an edit only makes the story wait. An outsider cannot set Ready, turn approval off, or pass a
story with an open blocking finding, a red check or a named story trigger.
