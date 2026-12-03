# 0008: /nightmill:bug files a bug at Backlog, and sets no other status

Date: 2026-12-03

Status: accepted by the maintainer, who asked for it while reviewing the spec of iteration 103 (#272)

## Question

The spec of iteration 103 adds the skill `/nightmill:bug`, which files a bug on the board at Backlog as `/story` files a
story. The workflow skill's table of the statuses names who sets Backlog (`/story`, the maintainer). Is adding a skill
to that row a change to who sets a status, and so, under the Fixed flow invariant, a change that needs a decision
record?

## Decision

- Yes, it is recorded here, so no reader has to decide it again. The row for Backlog in the workflow skill names
  `/story`, `/nightmill:bug` and the maintainer as those who set it.
- `/nightmill:bug` sets Backlog and no other status: never Ready, never Approved, never Spec or any later one. It sets
  Backlog only for an issue it filed itself, after the maintainer accepted the draft.
- The eight statuses, their order and who sets every other status do not change. Only the maintainer sets Ready and
  Approved.
- Nothing else in the row changes. Other scripts and skills that file an issue at Backlog (the retrospective of
  iteration 100 files its findings there) are not added by this record; whether the row should name them is not
  decided here.

## Why

The skill is the maintainer's command: it files nothing without the maintainer's acceptance of the draft, as `/story`
does, so it is a second way to do what the maintainer does by hand in the browser. Putting it in the row keeps the table
true. Backlog is the status in which nothing is picked by an agent, so filing at Backlog gives an agent no work.
