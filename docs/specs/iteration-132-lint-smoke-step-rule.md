# Iteration 132: the lint checks that a smoke script is a step only through the step-list rule

Status: draft, awaiting approval (#650)

Story #650 of epic #645 (the findings of the retrospective started 2026-12-23T20:05:23Z) removes from `tests/lint.sh`
the nine one-line greps that look for one smoke script's name anywhere in `tests/check.sh`. They pass on a name that is
only in a `map` line or a comment, and the rule of the section `== the check runs every smoke script` already fails on
every `tests/smoke-*.sh` that is not a step of the step list. That rule stays as it is and becomes the only check that
a smoke script is a step. The case `missing` of `tests/smoke-check.sh` changes to delete the step `smoke-load.sh`
instead of `smoke-hook.sh`. The files that change are `tests/lint.sh`, `tests/smoke-check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none. The status flow and who sets a status stay the same, no config key is added, renamed or removed,
and the slot marker format stays the same. The manual check of `verification.manualCheckPaths` (`skills`, `agents`,
`hooks`) does not apply, because no file under those paths changes: the change is in `tests/` and the changelog.
`tests/lint.sh` and `tests/smoke-check.sh` stay bash. The smoke step that shows the change is `smoke-check.sh` (its
lint copies of the section `== the check runs every smoke script`). That step runs in bash on Linux and macOS and in
Git Bash like every other step. Nothing in the change depends on the shell.

## Facts this rests on

Read on `main` at c22a87a. The issue's evidence line numbers (677, 1158, 2222) have moved since it was filed. The nine
checks are now at these lines of `tests/lint.sh`:

| # | Section | Line(s) | Check |
|---|---|---|---|
| 1 | `== models is wired` | 696 | `grep -qF 'smoke-models' tests/check.sh` |
| 2 | `== the stage record is wired` | 978, 979 | `w='smoke-stages.sh'` and `grep -qF -- "$w" tests/check.sh` |
| 3 | `== load is wired` | 1177 | `grep -qF 'smoke-load' tests/check.sh` |
| 4 | `== room is wired` | 1229 | `grep -qF 'smoke-room' tests/check.sh` |
| 5 | `== control is wired` | 1286 | `grep -qF 'smoke-control' tests/check.sh` |
| 6 | `== dashboard is wired` | 1327 | `grep -qF 'smoke-dashboard' tests/check.sh` |
| 7 | `== slots pane is wired` | 1369 | `grep -qF -- smoke-panel tests/check.sh` |
| 8 | `== a story in several pull requests (iteration 82)` | 2213 | `grep -qF 'smoke-parts' tests/check.sh` |
| 9 | `== strays is wired` | 2243 | `grep -qF 'smoke-strays' tests/check.sh` |

- The regex of criterion 1 matches eight of them today (1 and 3 to 9). Check 2 holds the name in the variable `w`, so
  the regex does not see it. It is the same kind of check, and with it the count is nine, as the issue says.
- All nine scripts are steps today: each has exactly one line `add bash smoke-<name>.sh` in the step list of
  `tests/check.sh`.
- `tests/check.sh` also names `smoke-load.sh` in two `map` lines (lines 302 and 307). With `add bash smoke-load.sh`
  removed, check 3 still passes on those lines, which is the defect the story names.
- The rule at lines 1442 to 1458 (`== the check runs every smoke script`, iteration 42 decision 11 and iteration 70)
  counts the `bash` lines of the step list and prints `FAIL: tests/check.sh does not run tests/<b>` for each
  `tests/smoke-*.sh` that is not a step. It reads only the step list, so a `map` line or a comment does not count.
- The lines next to the nine checks stay: the `grep -qE '^map scripts/...'` lines of sections 8 and 9, and the
  `claude plugin test` checks after line 1369. They check other things.
- Iteration 70 (`docs/specs/iteration-70-ci-step-lists-generated.md`, decision 5) kept the `tests/check.sh` half of
  seven of these checks (1 to 7) when it removed their `ci.yml` half, "because it is no comparison of two lists". This
  story removes that half as well, because the step-list rule covers it.

## Decisions

1. **The nine checks go, and only they go.** Each line of the table in Facts is deleted. For check 2 that means both
   lines 978 and 979: `w` is not used again before the `for w in` loop that follows, which sets it again. No other line
   of these sections changes, except for the two comments in decision 2.
2. **The comments stop claiming the check.** In the comment of `== models is wired`, the clause "and the check and CI
   run the smoke tests" goes. In the comment of `== the stage record is wired`, the clause "tests/check.sh and CI run
   its smoke test;" goes. The other headers of the nine sections do not say that `tests/check.sh` runs the script, so
   they stay.
3. **The step-list rule stays as it is.** Its FAIL text `FAIL: tests/check.sh does not run tests/<b>` is already the
   text criterion 2 asks for. No new rule and no new section is added.
4. **Criterion 2 is shown by the case that exists, pointed at `smoke-load.sh`.** The case `missing` of
   `tests/smoke-check.sh` (line 1183) changes from `'/^add bash smoke-hook\.sh/d'` and
   `'FAIL: tests/check.sh does not run tests/smoke-hook.sh'` to `'/^add bash smoke-load\.sh$/d'` and
   `'FAIL: tests/check.sh does not run tests/smoke-load.sh'`. The copy keeps both `map` lines that name `smoke-load.sh`,
   so the case also shows that a name outside the step list does not satisfy the rule. Because no case is added, the
   check does not get slower (it is over its budget). The rule is the same for every smoke script, so leaving
   `smoke-hook.sh` out of the case loses no coverage. The case `twice` keeps `smoke-hook.sh`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `grep -cE "grep -qF -?-? ?'?smoke-[a-z-]+'? tests/check.sh" tests/lint.sh` prints `0` | Decision 1 (with Facts, checks 1 and 3 to 9) |
| 2 | With the line `add bash smoke-load.sh` removed from a copy of `tests/check.sh`, `bash tests/lint.sh` prints `FAIL: tests/check.sh does not run tests/smoke-load.sh` | Decisions 3 and 4 |

## Tests

- Criterion 1: no test file. The code reviewer runs the criterion's command on the change and reads `0`. The reviewer
  also runs `grep -nF "smoke-stages.sh'" tests/lint.sh` and reads nothing, which shows that check 2 is gone too.
- Criterion 2: `tests/smoke-check.sh`, case `missing` (decision 4). It deletes `add bash smoke-load.sh` from the copy of
  `tests/check.sh`, runs the section `== the check runs every smoke script` and asserts that the run fails and prints
  `FAIL: tests/check.sh does not run tests/smoke-load.sh`. The case `lint-ok` that runs before it still asserts that
  the section passes on the repository as it is. That shows that removing the nine checks leaves no smoke script
  unchecked.
- `bash tests/check.sh` is green, and the full lint prints `LINT OK` on the checkout.
- Manual check: does not apply (Story trigger and manual check).

## Files touched

- `tests/lint.sh`: the nine checks of Facts are deleted (decision 1), and the two comment clauses go (decision 2).
- `tests/smoke-check.sh`: the case `missing` deletes `smoke-load.sh` and expects its FAIL line (decision 4).
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 132 (#650): tests/lint.sh no longer has nine one-line greps for a smoke script's name in tests/check.sh (smoke-models, smoke-stages, smoke-load, smoke-room, smoke-control, smoke-dashboard, smoke-panel, smoke-parts, smoke-strays), which passed on a name that was only in a map line or a comment; the step-list rule of "the check runs every smoke script" is the only check that each tests/smoke-*.sh is a step.`

## Risks

- A smoke script could stop being a step without the lint noticing. This cannot happen silently: the step-list rule
  goes through every `tests/smoke-*.sh` and fails on each one that has no `add bash` line. The case `lint-ok` and the
  case `missing` of `smoke-check.sh` show that the rule works.
- The case `missing` could pass for the wrong reason, through another FAIL line. It looks for the exact text that only
  the step-list rule prints.
- Deleting line 978 could break the next statement of the stage record section. The `for w in` loop that follows sets
  `w` itself, and the full lint on the checkout shows that the section still runs.

## Size estimate

S: about 12 changed lines. Ten lines are deleted in `tests/lint.sh`, two comment lines change there, one line changes
in `tests/smoke-check.sh`, and one bullet goes into `CHANGELOG.md`.

## Not done

- The step-list rule itself (its FAIL texts, its counting, the `runs nowhere` rule for `tests/test-*.sh`) stays as it is.
- The other lint checks that grep `tests/check.sh` for a fixed text stay: the `map` lines of the parts and strays
  sections, `claude plugin test`, `k_first[i]}" = first`, and `add bash smoke-status.sh first alone` (a check of the
  marks, not of being a step).
- `tests/check.sh` does not change.
- No case is added to `smoke-check.sh`, and none is added for the other eight scripts. The rule is the same for all of
  them.
- The `ci.yml` side does not change. Iteration 70 already took the step names out of the workflow.

## Left

- The removal of the `tests/check.sh` half of checks 1 to 7 reverses what iteration 70 decision 5 kept. The story asks
  for it, and the step-list rule covers it, so this spec follows the story. No decision record governs it.
