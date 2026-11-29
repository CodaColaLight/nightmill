# 0005: a story in several pull requests stays In progress until its last one

Date: 2026-11-29

Status: accepted by the maintainer's approval of the spec of iteration 82 (#368)

## Question

A story too large for one pull request was closed by its first one: every pull request of /next said
Closes #<issue> and set Review. The status flow says Review is set "when the PR opens". Which pull request of a
story in several sets Review, and what status does the story hold between them?

## Decision

- Only the pull request that closes the issue, the last part, says Closes #<issue> and sets Review. Done comes
  from its Closes #N or from the maintainer, as before.
- Every earlier part says Part of #<issue>, carries no closing keyword next to the issue number, and leaves the
  story In progress. When board automation moves the story on, the agent sets In progress again and reads it
  back.
- The eight statuses, their order and who sets each do not change; no status or board column is added, and the
  board's own workflows are not changed.

## Why

A board that shows Review or Done while parts are still to come does not show the real state. A new status would
change the eight; keeping In progress until the last part opens says the truth with the statuses there are.
