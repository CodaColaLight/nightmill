# Iteration 133: one test file holds the Git Bash step times

Status: draft, awaiting approval (#651)

Story #651 of epic #645 (the findings of the retrospective started 2026-12-23T20:05:23Z) removes the second copy of the
Git Bash step times. `tests/test-gitbash-part-estimates.sh` keeps only its first half, the probe that a step with no
recorded time makes `tests/test-gitbash-part-times.sh` fail or warn. Its second half goes: the `weight()` table with
the fallback `*) echo 0`, the fixture builder and the loop that adds up each part against 72 minutes. That check
stays in `tests/test-gitbash-part-times.sh` alone, which already has the same times, the same limit and the strict
fallback of bug #641. The files that change are `tests/test-gitbash-part-estimates.sh` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none. The status flow and who sets a status stay the same, no config key is added, renamed or removed,
and the slot marker format stays the same. The manual check of `verification.manualCheckPaths` (`skills`, `agents`,
`hooks`) does not apply, because no file under those paths changes: the change is in `tests/` and the changelog.
The test stays bash. The steps that show the change are `test-gitbash-part-estimates.sh` and
`test-gitbash-part-times.sh` of the step list of `tests/check.sh`. They run in bash on Linux and macOS and in Git Bash
like every other step. Nothing in the change depends on the shell.

## Facts this rests on

Read and run on `main` at 61019d8.

- `grep -l 'smoke-drive.sh) echo' tests/*.sh` prints two files: `tests/test-gitbash-part-estimates.sh` and
  `tests/test-gitbash-part-times.sh`. `grep -l '\*) echo 0' tests/*.sh` prints only
  `tests/test-gitbash-part-estimates.sh` (line 43).
- The two `weight()` tables (estimates lines 29 to 45, times lines 46 to 62) have the same twelve entries with the
  same seconds, 8 minutes for `test-smoke-tester-files-spelling.sh` included. Both use the limit `72 * 60` and the
  same fixture builder and part loop. Only the fallback differs: the estimates copy counts an unknown step as 0,
  the times copy prints `-` for a step in neither `weight()` nor `untimed` and fails.
- So the second half of the estimates test (lines 28 to 72) checks nothing that `tests/test-gitbash-part-times.sh`
  does not check, and checks it more loosely.
- The first half (lines 15 to 26) copies `scripts/`, the times test and a `check.sh` with one more step
  `test-zzz-unrecorded-step.sh` into a temporary root and asserts that the times test fails or warns there. No other
  test asserts that.
- Both tests pass today: the estimates test in about 2 s, the times test in about 1 s.

## Decisions

1. The file `tests/test-gitbash-part-estimates.sh` stays, with its name and its step `add bash
   test-gitbash-part-estimates.sh` in `tests/check.sh`, and keeps only half 1. Reason: half 1 is the regression probe
   of bug #641 and has no step times, and keeping the file keeps the step list, the `untimed` list of the times test
   and the jq exception of `tests/lint.sh` as they are. Moving the probe into the times test would make that test
   copy and run itself.
2. The header comment of the estimates test describes only half 1, and its last line prints
   `OK: a step with no recorded time is flagged`. The comment names no run number and no minutes, since the file no
   longer holds any.
3. `tests/test-gitbash-part-times.sh` does not change. It already meets criterion 2 and is the one file of
   criterion 1.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `grep -l 'smoke-drive.sh) echo' tests/*.sh` prints exactly `tests/test-gitbash-part-times.sh` | Decision 1: half 2 of the estimates test, with its `weight()`, is removed; Decision 3 |
| 2 | `bash tests/check.sh --only test-gitbash-part-times.sh` passes, and no test file under `tests/` has a `weight()` with a `*) echo 0` fallback | Decision 3 (the times test is unchanged and passes); Decision 1 removes the only `*) echo 0` |

## Tests

Both criteria are shell commands on the tree; no new test file is needed, and these commands are the tests:

- Criterion 1: `grep -l 'smoke-drive.sh) echo' tests/*.sh` prints the one line `tests/test-gitbash-part-times.sh`
  (today it prints two).
- Criterion 2: `bash tests/check.sh --only test-gitbash-part-times.sh` exits 0, and
  `grep -l '\*) echo 0' tests/*.sh` prints nothing (today it prints `tests/test-gitbash-part-estimates.sh`).
- Kept behaviour: `bash tests/test-gitbash-part-estimates.sh` exits 0 and prints
  `OK: a step with no recorded time is flagged`. Its half 1 still fails when the times test lets the probe step
  count as 0: replacing the times test's `echo -` with `echo 0` in a scratch copy makes it print `FAIL: a step with no
  recorded time counts as 0 ...` and exit 1.
- `bash tests/check.sh` is green.

No manual check: no file under `skills`, `agents` or `hooks` changes.

## Files touched

- `tests/test-gitbash-part-estimates.sh`: the header names only the probe; lines 28 to 72 (the `weight()` table, the
  limit, the fixture builder and the part loop) are removed; the last line prints
  `OK: a step with no recorded time is flagged`.
- `CHANGELOG.md`, under `Unreleased`: "- Iteration 133 (#651): the Git Bash step times and the check that no Git Bash
  part adds up to more than 72 minutes live only in tests/test-gitbash-part-times.sh; tests/test-gitbash-part-estimates.sh
  keeps only its check that a step with no recorded time fails that test, and its copy of the times, which counted an
  unknown step as 0, is gone."

## Risks

- A later bug finds a new slow step and its time is added to one table only: after this change there is only one, so
  the risk goes away.
- The probe of half 1 depends on the step `test-smoke-tester-files-spelling.sh` being in `tests/check.sh` (it inserts
  its step after that line, and fails with `could not add the probe step` otherwise). That is unchanged by this story.

## Size estimate

S: about 50 lines removed and 6 changed in `tests/test-gitbash-part-estimates.sh`, and 1 line added to `CHANGELOG.md`.

## Not done

- The estimates test is not renamed, though it holds no estimates any more (Decision 1).
- The jq exception of `tests/lint.sh` for `tests/test-gitbash-part-estimates.sh` stays, though the file no longer
  names jq after the change; it is harmless, and the issue does not ask for it.
- The step times themselves and the 72-minute limit do not change, and the split of the Git Bash parts in
  `tests/check.sh` does not change.
- No test of the times test's own `untimed` list or of `weight()` entries for steps that no longer exist.
