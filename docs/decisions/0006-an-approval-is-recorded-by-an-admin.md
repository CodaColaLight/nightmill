# 0006: an approval is recorded by a label or a review of an admin, and /next checks it

Date: 2026-12-02

Status: accepted by the maintainer's approval of the spec of iteration 97 (#177); its route part (which records count) superseded by 0007; who sets Approved amended by 0009 for a project with approval.byRule on; amended by 0012 for a project with approval.required false

## Question

Only the maintainer sets Approved, but the board keeps no record that GitHub ties to the maintainer and that the
skills read. An agent, or an instruction injected into one, with access to the board could set Approved, and /next
would implement a spec nobody approved. What does /next accept as an approval?

## Decision

- The maintainer approves as before, by setting Approved on the board, and records the approval where GitHub keeps
  its author: the label `approved` on the issue, or an approving review of the spec pull request.
- The label counts when, of the issue's timeline events `labeled` and `unlabeled` for `approved`, the last one is
  `labeled`. A review counts when a login's last review of the spec pull request that is `APPROVED`,
  `CHANGES_REQUESTED` or `DISMISSED` is `APPROVED`.
- The actor of that record must be an admin of the repository, read from GitHub at run time
  (`/collaborators/<login>/permission` answers `admin`). No config key names the label or the login.
- /next checks the record for a story found at Approved, before its claim, and stops changing nothing when no
  admin made it. A story found at In progress, Review or Done is not checked again: its start was checked.
- The eight statuses, their order and who sets each do not change. Approved alone no longer starts /next.

## Why

A label event and a review carry their actor, and the board status the skills read does not. An admin is the role
the agent's own login never has in the setup of iteration 96 (a separate login with Write), so with that setup the
agent can make neither record count. While the agent runs as the maintainer's login it cannot be told apart, and
only the Hard rule that the agent never adds the label or approves a pull request stands in the way. A maintainer
who is not an admin of the repository cannot approve under this rule; widening the role is a later story.
