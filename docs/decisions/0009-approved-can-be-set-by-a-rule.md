# 0009: a project can let scripts/approval.sh set Approved by a rule it names; every other story waits for the maintainer

Date: 2026-12-24

Status: accepted by the maintainer's approval of the spec of iteration 129 (#653); amended by 0012 for a project with approval.required false

Amends: who sets Approved in 0006 and 0007, for a project with approval.byRule on

## Decision

- With `approval.byRule.enabled` true on the base branch's config, `scripts/approval.sh --issue <n> --by-rule` sets
  Approved itself, never the model: `/spec` runs it once at its stop, and `/next`'s board route only re-checks the
  rule. Absent, false or any other value is off, and only the maintainer sets Approved, as in 0006 and 0007.
- It passes a story only when all of these hold, checked in order: the key is on; the status is Spec review; the issue
  is an open story; its board priority and every priority label are on `priorities`; it has an area label and every
  area label and the board area are on `areas`; the last spec comment of the script's login is exactly
  `Spec: <path> (PR #<pr>). Waiting for approval.`; the body was not edited after it; it has not passed by rule since
  that comment; the spec pull request is merged into the base branch, opened and last edited by that login (an
  auto-merge that is on and green is waited for); its `## Review` section holds one specReviewer review with 0
  blocking findings; its checks are SUCCESS; and the spec on the base branch is the draft of the issue and says
  `Story trigger: none.`
- It sets Approved, reads it back and comments `Approved by rule: ...` on the issue, naming each condition that held,
  so a person can tell it from a person's approval. A comment that fails sets the status back to Spec review.
- What still stops a story: any condition that fails (the first is named and nothing changes), the key off, a story
  moved back after it passed (it stays with the maintainer), and the maintainer's own refusal by moving it.
- Ready is never set by it, nor any other status; the guard and `scripts/step.sh` still refuse every other way for an
  agent to set Ready or Approved. The eight statuses and their order do not change.

## Why

A low-risk story (for example Low priority, area docs) should not stop an otherwise unattended run while every other
story still waits for the maintainer.

The caveat of one login of 0007 holds: the actor of the status change proves nothing when the agent runs as the
maintainer's login, so `/next` re-reads the conditions instead of trusting who set Approved. Anyone who can edit an
issue's priority or area can, with the key on, put a story on the lists or take it off; the README's security model
says so.
