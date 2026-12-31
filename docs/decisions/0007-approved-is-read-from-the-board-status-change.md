# 0007: /next reads who set Approved from the board's status change, and the label or review of 0006 only when that cannot be read

Date: 2026-12-02

Status: accepted by the maintainer's approval of the spec of iteration 101 (#490); who sets Approved amended by 0009 for a project with approval.byRule on; amended by 0012 for a project with approval.required false; amended by 0014 (the spec must have landed)

Supersedes: the route part of 0006 (which records count); 0006's admin rule and its other rules stand

## Question

Setting Approved on the board was not enough: under 0006 the maintainer also had to add the label `approved` or
approve the spec pull request, though the board's status change carries its actor. Which record does /next read first?

## Decision

- /next reads the issue's board status changes on the configured project (`ProjectV2ItemStatusChangedEvent`, through
  `scripts/approval.sh`). The last one decides: when it is to Approved and its actor is an admin of the repository,
  the approval is found. A story moved away and back is judged by its newest move to Approved only.
- A Bot, a board automation, an unknown actor or a login outside GitHub's pattern is not an admin, with no call.
- Anyone else's last change to Approved stops /next, changing nothing, with who set it and when, even when an admin
  added the label `approved`: the status change is the stronger record. An admin sets Approved again.
- Only when that change cannot be used does /next say so and read the label or review of 0006 as before: the status
  field is not named `Status`, no status change on the project is on the issue's timeline, the last one is to another
  status, the changes cannot be read, or the script did not run. A stop there prints both lines. A role that cannot be
  read stops /next and does not fall back.
- The eight statuses, their order and who sets each do not change: only the maintainer sets Approved.

## Why

The event carries the actor, the new status and the project, and needs no second step from the maintainer.

The caveat of one login: while the agent runs as the maintainer's login, the actor of every status change is that
login whoever made it, so the event proves no more than the label. The protection is the guard, which refuses an
agent's status edit to Approved but not an added label; in that setup the event route is stronger than the label
only because of the guard, and only where the guard runs.
