# Iteration 128: retro.sh counts only the busy CI time and leaves out checks that did not run

Status: delivered in iteration 128 (PR #667)

Story #648 of epic #645 (the findings of the retrospective started 2026-12-23T20:05:23Z) changes how
`scripts/lib/retro.awk` measures the CI time of a code pull request: instead of the span from the earliest `startedAt`
to the latest `completedAt`, it is the time during which at least one check was running (the union of the checks'
intervals), so an idle gap between check runs no longer counts. A check that did not run (its `completedAt` is not
later than its `startedAt`, as GitHub records a skipped job) is left out of the CI time and out of the `ci:` line of
`retro.sh --ci`. This replaces the CI time rule of decision 4 of `docs/specs/iteration-100-retrospective.md` (the
rest of that decision, the window and the median, stays). Files that change: `scripts/lib/retro.awk`,
`tests/smoke-retro.sh`, the new fixture `tests/fixtures/retro/ci-idle-gap.json`, `CHANGELOG.md`.

## Story trigger and manual check

None of `escalation.storyTriggers` applies: the status flow and who sets a status do not change, no config key is
added, renamed or removed, and the slot marker format does not change. The manual check of
`verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: only `scripts/lib/retro.awk`, a test,
a fixture and the changelog change; `agents/retrospective.md` still describes the output correctly ("the CI time of
the latest merged code pull requests and of each check"). Shells: the awk runs in bash on Linux (gawk or mawk), on
macOS (the BWK awk) and in Git Bash (gawk), so it uses no gawk-only feature (no `asort`, no `length(array)`). Smoke
step: `tests/smoke-retro.sh`, section `== --ci`, already in the step list of `tests/check.sh`.

## Facts this rests on

Read on commit `64f21f5` (branch `spec/128-retro-ci-busy-time`, equal to `main`); the finding still holds.

- `scripts/lib/retro.awk` lines 291 to 299 take `lo` = the earliest `startedAt` and `hi` = the latest `completedAt`
  over the entries with both stamps valid (`cistamp`), and the CI time is `hi - lo`. Lines 312 to 319 list every such
  entry in the `ci:` line, longest first, with `dur` of `completedAt - startedAt`; `dur` prints a negative value as
  `0s`.
- `gh pr view 627 --json statusCheckRollup`: Lint 05:29:32Z to 05:31:52Z, plugin validate 05:29:35Z to 05:29:46Z,
  bash smoke tests 07:01:16Z to 07:14:10Z (12m54s), all on 2026-12-21. The four SKIPPED checks (`Git Bash smoke part
  ${{ matrix.part }} of 7`, macOS, plugin eval, Git Bash) have `startedAt` 07:00:58Z or 07:01:04Z and `completedAt`
  05:29:27Z: their `completedAt` is *before* their `startedAt`. The span is 1h44m38s; the busy time is 15m14s.
- `gh pr view 628`: Lint 06:47:06Z to 06:50:33Z, validate 06:47:21Z to 06:47:38Z, bash smoke tests 07:29:38Z to
  07:45:28Z (15m50s); the four SKIPPED checks have `startedAt` 07:29:32Z and `completedAt` 06:46:59Z. The span is
  58m22s; the busy time is 19m17s.
- The `--due` mode takes its median from the same `ci[i]` as `--ci` (line 352), so the new rule changes both.
- The existing fixture generator `gen_prs` of `tests/smoke-retro.sh` gives each pull request two overlapping checks
  (`tests` from S to S + ci - 90, `lint` from S + 100 to S + ci): their union is exactly ci, so every existing case
  keeps its expected output.

## Decisions

1. **A check that ran.** An entry of `statusCheckRollup` ran when both its stamps pass `cistamp` (as today) *and* its
   `completedAt` is later than its `startedAt` (`epoch(completedAt) > epoch(startedAt)`, at least one second). An
   entry with `completedAt` equal to or earlier than `startedAt` did not run. Reason: criterion 2 names the equal
   stamps, and the evidence (#627, #628) shows GitHub's skipped jobs with `completedAt` before `startedAt`; one rule
   covers both. The rule reads only the stamps, not `conclusion`, so a status context and a check run are treated
   alike.
2. **The CI time is the busy time.** The CI time of a code pull request is the total length of the union of the
   intervals `[startedAt, completedAt]` of its entries that ran (decision 1): sort the intervals by start, merge each
   one that starts at or before the end of the current run of intervals (extending its end to the larger end), and sum
   the lengths of the merged runs, in whole seconds. Overlapping checks count once; a gap during which no check ran
   counts zero. The sort is an insertion sort in plain awk.
3. **One CI time for both modes.** `--due` (its median and the trigger `retro.ciMinutes`) and `--ci` use the same CI
   time of decision 2, as in iteration 100 decision 4, where one CI time feeds both. Reason: two definitions of the CI
   time in one script would let the due line and the agent's data disagree.
4. **A pull request without a check that ran has no CI time.** It is not used, as iteration 100 decision 4 says of a
   pull request without a valid entry: it gets no `ci:` line and does not count in the median or the window.
5. **The `ci:` line.** Its format does not change (`ci: #<pr> <branch> merged <mergedAt>: <d> (<check> <d>, ...)`,
   longest first, stable on a tie). Its total `<d>` is the CI time of decision 2, and it names only the entries that
   ran (decision 1); each check's `<d>` is still its own `completedAt - startedAt`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `tests/smoke-retro.sh` has a case with a fixture under `tests/fixtures/retro/` whose two checks are separated by an idle gap, and `retro.sh --ci` prints the sum of the busy time, not the span from the first start to the last end | Decisions 2, 3, 5; Tests, criterion 1 |
| 2 | A check whose `startedAt` equals its `completedAt` is not named in the `ci:` line printed by `retro.sh --ci` | Decisions 1, 4, 5; Tests, criterion 2 |

## Tests

The fixture `tests/fixtures/retro/ci-idle-gap.json` is a `gh pr list` listing (a JSON array, the fields `number`,
`headRefName`, `mergedAt`, `closingIssuesReferences` (empty), `statusCheckRollup`), with two pull requests. All stamps
are on 2026-11-12. Pull request 110, head `feat/110-idle-gap`, `mergedAt` `2026-11-12T06:00:00Z`, its entries in this
order (all `"__typename":"CheckRun"`):

| name | startedAt | completedAt | ran |
|---|---|---|---|
| `lint` | 05:00:00Z | 05:02:00Z | yes, 2m00s |
| `build` | 05:01:00Z | 05:03:00Z | yes, 2m00s, overlaps `lint` |
| `validate` | 05:00:10Z | 05:00:30Z | yes, 20s, inside `lint` |
| `tests` | 05:30:00Z | 05:40:00Z | yes, 10m00s, after an idle gap of 27m00s |
| `part ${{ matrix.part }} of 7` | 05:29:50Z | 04:59:55Z | no: ends before it starts (as #627) |
| `macos` | 05:29:50Z | 05:29:50Z | no: equal stamps |

Pull request 111, head `feat/111-all-skipped`, `mergedAt` `2026-11-12T07:00:00Z`, one entry `skipped` with
`startedAt` and `completedAt` both `06:30:00Z`.

A new case in section `== --ci` of `tests/smoke-retro.sh`, named `--ci busy time`: copy the fixture to `$GH_PRS`
(`reset_ledger` first, a `ci` record after the merges as in the existing `--ci` case), run `retro.sh --ci`, and
compare the whole standard output, exit 0, with exactly:

```
ci: #110 feat/110-idle-gap merged 2026-11-12T06:00:00Z: 13m00s (tests 10m00s, lint 2m00s, build 2m00s, validate 20s)
ci: median 13m00s of 1 code pull requests
```

- Criterion 1: `--ci busy time`: the total is 13m00s (05:00:00Z to 05:03:00Z, 180 s, plus 05:30:00Z to 05:40:00Z,
  600 s), not the span 40m00s (05:00:00Z to 05:40:00Z) and not the sum of the checks 14m20s; it fails against today's
  `retro.awk`, which prints 40m00s.
- Criterion 2: `--ci busy time`: neither `macos` (equal stamps) nor `part ${{ matrix.part }} of 7` (end before start)
  appears in the line; pull request 111, whose only entry has equal stamps, has no line and does not count in the
  median (`of 1`). Today's `retro.awk` names both skipped checks with `0s` and prints a line for 111.
- The existing cases of `tests/smoke-retro.sh` (`--ci`, `due by CI time`, the `zero` entry, a pull request without a
  check run) keep their expected output unchanged; they pin that overlapping checks count once and that the
  `0001-01-01T00:00:00Z` entries stay ignored.

No manual check applies (Story trigger and manual check).

## Files touched

- `scripts/lib/retro.awk`: in `END`, the CI time loop collects the intervals of the entries that ran (decision 1),
  sorts them by start and sums their union (decision 2); the `ci:` line's check loop skips the entries that did not
  run (decision 5); a short comment names this iteration.
- `tests/smoke-retro.sh`: the case `--ci busy time` in section `== --ci`; the header's case list names it.
- `tests/fixtures/retro/ci-idle-gap.json`: new, the listing of Tests.
- `CHANGELOG.md`, under `Unreleased`: `- Iteration 128 (#648): the CI time of \`retro.sh\` counts only the time some
  check was running, so an idle gap between check runs no longer counts and overlapping checks count once, and a check
  whose \`completedAt\` is not later than its \`startedAt\` (a skipped job) is left out of the CI time and of the
  \`ci:\` line of \`retro.sh --ci\`; the due median uses the same CI time.`

## Risks

- The due median drops for every pull request with an idle gap, so a retrospective due by CI time today may no
  longer be due. That is the intent (the old median overstated the CI time), and only the measure changes, not
  `retro.ciMinutes`.
- A check that genuinely finished within the same second it started is now left out. It adds at most one second to a
  CI time, so the loss is negligible.
- Awk portability: the sort and the merge use only arrays indexed by number and plain loops, which the BWK awk of
  macOS runs; `tests/smoke-retro.sh` runs in all three CI shells.

## Size estimate

S: about 25 changed lines in `retro.awk`, about 20 in `tests/smoke-retro.sh`, about 15 in the fixture and 1 in the
changelog, some 60 in all.

## Not done

- Reading `conclusion` or `status` (SKIPPED, CANCELLED) to decide whether a check ran; only the stamps decide.
- A separate wall-clock or queue time beside the busy time in the `ci:` line.
- Expanding `${{ matrix.part }}` in a check's name; a check that ran keeps the name GitHub reports.
- Any change to the window, the median, `retro.ciMinutes`, the `--due` lines or the agent and skill texts.
- Editing `docs/specs/iteration-100-retrospective.md`; this spec states the rule that replaces its CI time rule.

## Left

- Criterion 2 names a check whose `startedAt` *equals* its `completedAt`, while the skipped jobs of #627 and #628 have
  a `completedAt` *before* their `startedAt`. Decision 1 leaves out both, so the criterion holds and the evidence is
  covered; the maintainer may want the issue's wording to match.
- The issue speaks of `retro.sh --ci`; decision 3 applies the same CI time to the `--due` median as well, since the
  script has one CI time. If the maintainer wants `--due` kept on the span, that is a second rule and a change to this
  spec.
