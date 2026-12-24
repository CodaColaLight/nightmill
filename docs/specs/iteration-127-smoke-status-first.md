# Iteration 127: smoke-status.sh is marked first, and the lint pins it

Status: delivered in iteration 127 (PR #662)

Story #647 of epic #645 (the findings of the retrospective started 2026-12-23T20:05:23Z) puts the mark `first` on the
step `smoke-status.sh` in the step list of `tests/check.sh`, so that with a limit above 1 it starts with the other
steps marked first. The lint section `the check starts the longest steps first` of `tests/lint.sh` pins exactly the
steps marked first (iteration 42, decision 1, as widened by #279), so its expected list `want_firsts` gains
`smoke-status.sh`. Files that change: `tests/check.sh`, `tests/lint.sh`, `CHANGELOG.md`.

## Story trigger and manual check

None of the story triggers applies: the status flow and who sets a status do not change, no config key is added,
renamed or removed, and the slot marker format does not change. The manual check of `verification.manualCheckPaths`
(`skills`, `agents`, `hooks`) does not apply: no file under those paths changes; the change is in `tests/` and
`CHANGELOG.md` only. The issue's second verification line ("run the changed skill in a real project") has nothing to
run, because no skill changes. Shells: bash on Linux and macOS and Git Bash on Windows run the same step list; the mark
`first` changes only the start order with a limit above 1 (it is ignored with a limit of 1), and it does not change the
Git Bash parts (`alone` keeps `smoke-status.sh` in a part of its own). Smoke steps: `tests/lint.sh` (the step `lint`)
asserts the change; `tests/smoke-check.sh` already covers what the mark does and does not change.

## Facts this rests on

Read and run on commit 9f6267d (branch `spec/127-smoke-status-first`, up to date with `main`):

- `tests/check.sh` line 154 is `add bash smoke-slot.sh first alone`, line 156 is `add bash smoke-status.sh alone`, and
  line 232 is `add bash test-spec-template.sh first`; these are the only two lines marked `first`.
- `tests/lint.sh` line 1371 is `want_firsts="smoke-slot.sh|test-spec-template.sh|"`. The section builds `firsts` from
  the step list in list order, each name followed by `|`, and fails with `the steps marked first are not exactly the
  longest steps` when the two differ.
- The local record `.git/nightmill-check.tsv` (one line, the last full check) now reads
  `2026-12-24T09:20:37Z full passed 725 lint 464`: a full check of 725 s whose slowest step is `lint` (464 s). The
  figures the story names (940 of 1568 s for `smoke-status.sh`) were in the record when the retrospective ran and have
  since been overwritten.
- Iteration 124 (PR #657, merged 2026-12-24T09:04:28Z, before that record) made `smoke-status.sh` copy only the files
  its lint section reads instead of the whole repository.
- `bash tests/smoke-status.sh` alone, on an idle machine, took 41 s and passed (`STATUS OK`).

So the finding may no longer hold: after iteration 124 the record does not name `smoke-status.sh` as the slowest step.
The story is written as filed (see Left).

## Decisions

1. **The two existing marks stay.** The issue asks that the steps marked first *include* `smoke-status.sh`; it does
   not ask to remove `smoke-slot.sh` or `test-spec-template.sh`, and nothing read here shows they stopped being long.
   So exactly three lines carry `first`: `smoke-slot.sh`, `smoke-status.sh`, `test-spec-template.sh`.
2. **The line keeps its place and its other mark.** The step line becomes `add bash smoke-status.sh first alone`, in
   the same place (the bash lines stay in name order); `first` comes before `alone`, the order `add` requires.
3. **The expected list follows list order.** `want_firsts` becomes
   `smoke-slot.sh|smoke-status.sh|test-spec-template.sh|`, the order in which the section reads the marks (list
   order, which is name order).
4. **The lint comment names the story.** The comment above `want_firsts` that cites iteration 42, decision 1 and #279
   gains `#647` as a further source of the list, so a reader finds why `smoke-status.sh` is there. The failure text
   does not change.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `tests/check.sh` has the step line `add bash smoke-status.sh first alone` | Decisions 1 and 2 |
| 2 | `want_firsts` in `tests/lint.sh` names `smoke-status.sh`, and `bash tests/lint.sh` prints no `the steps marked first are not exactly the longest steps` line | Decisions 1, 3 and 4 |

## Tests

- Criterion 1: lint section `the check starts the longest steps first`: the names on lines marked `first` in the step
  list are exactly `smoke-slot.sh|smoke-status.sh|test-spec-template.sh|`; it fails if the mark is missing on
  `smoke-status.sh` or sits on any other step. Lint section `the check runs every smoke script`: the line
  `add bash smoke-status.sh first alone` is well formed (marks in order) and the bash lines are still in name order.
  `grep -qx 'add bash smoke-status.sh first alone' tests/check.sh` succeeds.
- Criterion 2: `bash tests/lint.sh` exits 0 and its output has no line containing `the steps marked first are not
  exactly the longest steps`; with the mark removed again from `tests/check.sh` (a local trial, not committed) that
  line appears.
- No new test file: the lint section already asserts the exact list, and `tests/smoke-check.sh` already tests the
  start order of steps marked first and that a limit of 1 ignores the mark.
- Manual check: none (no skill, agent or hook changes). `bash tests/check.sh` is green.

## Files touched

- `tests/check.sh`: the step line `add bash smoke-status.sh alone` becomes `add bash smoke-status.sh first alone`.
- `tests/lint.sh`: `want_firsts` becomes `"smoke-slot.sh|smoke-status.sh|test-spec-template.sh|"`; the comment above
  it names #647.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 127 (#647): \`smoke-status.sh\` carries the mark \`first\` in the step list of \`tests/check.sh\`, so with a limit above 1 it starts with \`smoke-slot.sh\` and \`test-spec-template.sh\` before the other steps; the lint pins the three.`

## Risks

- **The finding may be stale.** After iteration 124 `smoke-status.sh` took 41 s alone and the last full check names
  `lint` as its slowest step (Facts). Starting a short step first costs little: it takes one of the L lanes at the
  start, and the total is still bounded by the longest step. It cannot make the check fail.
- **Affected runs.** Adding a mark to an existing line is not a step-list addition (iteration 125, decision 1(c)), so
  `tests/check.sh --affected` on this pull request runs the full check. That is the intended rule, not a defect.
- **CI.** The mark does not change which job or Git Bash part runs the step; only its start order within a job.

## Size estimate

S: 2 changed lines in `tests/check.sh` and `tests/lint.sh`, about 2 comment lines in `tests/lint.sh`, 1 line in
`CHANGELOG.md`; about 5 changed lines.

## Not done

- No step loses its `first` mark, and `lint` (the slowest step in the last record) is not marked first.
- The start order rule itself (iteration 42, decision 1) does not change, nor does the record format of
  `.git/nightmill-check.tsv`.
- No re-measurement of every step's time and no rule that derives the marks from the record.
- `smoke-status.sh` is not made faster.

## Left

- The evidence no longer shows the finding: the record the story cites was overwritten by a full check after
  iteration 124 (725 s, slowest step `lint` at 464 s), and `smoke-status.sh` alone now takes 41 s. The spec follows the
  story as filed and as the maintainer took it; whether the mark is still wanted, or whether `lint` should be
  considered instead, is the maintainer's call.
