# Iteration 83: the parallel check's start order, claude group and shared temp folder are tested

Status: delivered in iteration 83 (PR #434)

Story #209, epic #47 (unattended runs). Iteration 42 (#200, PR #208) made `tests/check.sh` run its steps in parallel,
start the steps marked `first` before the others (its decision 1, criterion 8 of #200) and run the `claude` steps as
one ordered group (its decision 4), but its last fix round ended with a disputed test, so neither behaviour has a
committed test, and its case `== two checks at once` gives each run its own `TMPDIR`, so a run folder at a fixed name
under the temp folder would still pass. This iteration adds two cases to `tests/smoke-check.sh`,
`== the start order: first` and `== the claude steps form one ordered group`, and changes `== two checks at once` to
run both checks with one shared `TMPDIR` that must be empty after both have exited. Only `tests/smoke-check.sh` and
`CHANGELOG.md` change; `tests/check.sh` does not (decision 7), and no PowerShell file is added (decision 1).

## Story trigger and manual check

- **Not a story trigger.** No config key is added, renamed or removed; no slot marker is read or written; no board
  status and no rule of who sets one changes. **Compatible** holds: nothing the previous version reads changes.
- **The manual check does not apply**: no file under `skills`, `agents` or `hooks` (`verification.manualCheckPaths`)
  changes.
- **Shells.** Bash only (decision record 0004, invariant **Bash only**): the cases are in `tests/smoke-check.sh`, which
  runs in bash on Linux and macOS and in Git Bash on Windows. CI runs it in the Ubuntu job (`@without-jq`) and in Git
  Bash part 1 (`@gitbash-1`; `smoke-check.sh` is the first step marked `alone`). The issue's "both shells",
  `-Jobs 1` and "CI's PowerShell job" are read that way (decision 1, Left 1).

## Facts this rests on

Read and run on `47af70c` (branch `spec/83-check-start-order`, equal to `main`) on 2026-11-29, on Linux, `nproc` 4.

- **`tests/smoke-check.ps1` does not exist.** Iteration 68 removed the PowerShell tests (decision record 0004, step 4).
- **What `tests/smoke-check.sh` has today** (1049 lines): `== order and verdict`, `== the limit of 1`, `== quick`,
  `== only and usage`, `== the limit from the config`, `== verification.platform is not read`, `== affected`,
  `== affected: a step no map line names`, `== groups`, `== two checks at once`, `== summary`,
  `== the slowest steps of the real list start first`, `== the time budget`, `== the lint: the check runs every smoke
  script`. So **missing**: a case named `== the start order: first` (none runs a fixture step marked `first`; the
  section on the real list only pins the `first` marks of the step list, never when a step starts) and a case named
  `== the claude steps form one ordered group` (the `claude` kind appears only in `== quick`, `== verification.platform
  is not read` and `== affected`, each with one `claude` step, never two). `== two checks at once` exists (lines
  679-702) and makes `$tmp/tmpA` and `$tmp/tmpB`, runs check A with `TMPDIR="$tmp/tmpA"` and check B with
  `TMPDIR="$tmp/tmpB"`, and asserts each folder empty after.
- **What `tests/check.sh` does.** Fixture lines are split on every tab, so `c<TAB>cmd<TAB>bash<TAB><TAB>first` has an
  empty reason and the fifth field `first`. The start order (lines 682-708): consecutive selected `claude` steps form
  one group run in the job of the first (`g_next`); with L = 1 `starts` is the list order (the marks are ignored),
  else first every job lead marked `first`, then the rest, each in list order. With L ≥ 2 the run folder is
  `mktemp -d "${TMPDIR:-/tmp}/nightmill-check.XXXXXX"`, removed by `stop_jobs` on `EXIT`; with L = 1 no folder is
  made. `--jobs N` is not capped at the processors, so the cases hold on a one-processor machine.
- **The stash entry** `Unmet tests for #200: ...` is no longer in `git stash list`; the issue body holds the tester's
  text in full, and this spec rests on the issue only.
- **Run in a scratch copy** (a copy of `tests/check.sh` and `scripts/lib/`, as `nrepo` in the smoke test, with the cases
  of Tests): against `tests/check.sh` as it is, all four parts pass (in 6 of 6 runs for the two-checks case). Against
  three mutated copies:
  - the `first` pass removed (every lead started in the rest pass): the `--jobs 2` half fails, log
    `start b,start c,start a`; the `--jobs 1` half passes;
  - the claude group removed (`if false` in place of joining a lead): the group case fails, log
    `start x,start y,start z,end y,end z,end x`;
  - the run folder fixed at `${TMPDIR:-/tmp}/nightmill-check` (`mkdir -p`): the shared-folder case fails in 5 of 5
    runs (one run lacks its own `run` line and holds the other's); the same copy with two separate `TMPDIR` folders
    passes in 3 of 3 runs, which is the review finding of #208.
- **The issue's tester text** (its Agent notes) also adds `-Jobs` cases to `tests/smoke-check.ps1`; that part has no
  file to go into.

## Decisions

1. **"Both shells" is bash only.** The issue ticks **Both shells** and names `tests/smoke-check.ps1`, `-Jobs 1` and
   "CI's PowerShell job" as written before decision record 0004; the invariant is now **Bash only** and the lint fails
   on a new PowerShell file. As iteration 81 did (its decision 12), every criterion is met by `tests/smoke-check.sh`
   alone, and "CI's PowerShell job" by the CI jobs that run it: the Ubuntu job and the Git Bash part 1. No `.ps1` file
   is added or changed.
2. **Where the two new cases go.** Both go right after `== the limit of 1` and before `== quick`, in this order, with
   exactly the names `== the start order: first` and `== the claude steps form one ordered group`. They use the file's
   existing `barrier`, `run_check` and `fail`, the fixtures in `$tmp`, and the logs `$tmp/start.log` and
   `$tmp/group.log`. The header comment of the file gains "the start order of the steps marked first, the group of the
   claude steps" in its list of cases.
3. **The start order, `--jobs 2` half**: the tester's fixture `$tmp/first.txt`, three `bash` steps that each append
   `start <name>` to the log and print `out of <name>`: `a` first waits by `barrier` for a line `start c` in the log,
   `b` does not wait, `c` does not wait and carries the mark (`c<TAB>...<TAB>bash<TAB><TAB>first`). Run with
   `--jobs 2`; it asserts exit 0, `start c` before `start b` in the log, and the result lines `-- a:`, `-- b:`, `-- c:`
   in that order (the mark changes when a step starts, never where it is printed). **Why it fails for a scheduler
   that ignores `first`**: in list order `a` and `b` take the two lanes, `a` cannot go on before `c` starts, and `c`
   starts only when a lane is free, so only after `b` has ended: the log then has `start b` before `start c` every
   time (Facts). A scheduler that keeps `a` waiting and never starts `c` makes the barrier exit 9 after 300 tries and
   the case fails on the exit code.
4. **The start order, `--jobs 1` half**: a second fixture `$tmp/first1.txt` with the same three steps and the same
   mark on `c`, and no barrier in `a` (the implementer's point in the issue: with one lane `c` can only start after
   `a` has ended, so the barrier could never be met). Run with `--jobs 1`; it asserts exit 0, the log exactly
   `start a,start b,start c,` (the mark is ignored at L = 1, iteration 42 decision 1) and the result lines in list
   order. The log is emptied (`: > "$slog"`) before each half.
5. **The claude group**: fixture `$tmp/group.txt`, steps `x` (`claude`), `y` (`claude`), `z` (`bash`), each appending
   `start <name>` and `end <name>` to the log around printing `out of <name>`; `x` waits by `barrier` for a line
   `end z` in the log before it prints and ends. Run with `--jobs 3`; it asserts exit 0, `end x` before `start y` (the
   second claude step started only after the first ended) and the result lines `x`, `y`, `z` in list order. The
   tester's text had `sleep 1` in `x` and the assertion "`end z` before `end x`"; the barrier replaces both, because
   it makes the green run independent of timing (on a loaded runner `z` could take longer than 1 s to end) and proves
   `z` ran beside the group: a check that ran `z` only after the group would make the barrier exit 9 and the case fail
   on the exit code. **How it fails when the two claude steps run side by side**: with three lanes `x`, `y` and `z` all
   start in one pass, `y` writes `start y` at once, and `x` cannot end before `z` has ended, so `start y` comes before
   `end x` (Facts: `start x,start y,start z,end y,end z,end x`).
6. **Two checks at once, one shared temp folder.** The case keeps its two steps files, its barrier between the runs,
   `--jobs 2`, and every assertion on the output, but makes one folder `$tmp/tmpshared` in place of `$tmp/tmpA` and
   `$tmp/tmpB` and starts both checks with `TMPDIR="$tmp/tmpshared"`. After `wait` and the per-run assertions it asserts
   once that `ls -A "$tmp/tmpshared"` prints nothing, else
   `fail "two checks: the shared TMPDIR is not empty after both runs: <what is in it>"`; the two per-run emptiness
   checks go. This holds both run folders and the temp folders of `smoke-render.sh` and `smoke-hook.sh` to the one
   rule "each removes what it made". A run folder at a fixed name in the temp folder is caught because both runs are
   alive at once (the barrier) and write the same `<i>.log` files there (Facts). This asks more than iteration 42's
   Tests line for this case ("its own `TMPDIR`") and replaces it; it does not change iteration 42's decision 9 (a run's
   own state is its `mktemp -d` folder), which it tests.
7. **`tests/check.sh` does not change.** Every new and changed case passes against it (Facts), so the Out of scope
   holds. If a case fails on a machine of CI, the cause is found first: a fault in the check is fixed in the check,
   within the rules of iteration 42, and named in the pull request; a fault of the test is fixed in the test.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `== the start order: first` is in the smoke test, its limit-1 half uses a fixture without the wait, it fails for a scheduler that ignores `first` | Decisions 1, 2, 3, 4 |
| 2 | `== the claude steps form one ordered group` is in the smoke test and fails when the two claude-kind steps run side by side | Decisions 1, 2, 5 |
| 3 | `== two checks at once` runs both checks with one shared temp folder and checks it is empty after both exited | Decisions 1, 6 |
| 4 | `bash tests/check.sh` is green, and CI runs the new cases | Decisions 1, 7; Story trigger and manual check (Shells); Tests |

## Tests

All in `tests/smoke-check.sh`, read by the implementer against the mutations of Facts in a scratch copy (not
committed).

- Criterion 1: `== the start order: first`: with `--jobs 2`, exit 0, `start c` before `start b`, the result lines
  `a b c` in order; with `--jobs 1` on the fixture without the barrier, exit 0, log exactly
  `start a,start b,start c,`, result lines in order. With the `first` pass removed from a scratch copy of the check,
  the `--jobs 2` half fails.
- Criterion 2: `== the claude steps form one ordered group`: with `--jobs 3`, exit 0, `end x` before `start y`, result
  lines `x y z` in order; `z` runs beside the group (else the barrier of `x` exits 9). With the group removed from a
  scratch copy, it fails.
- Criterion 3: `== two checks at once`: both runs exit 0 with `ALL CHECKS PASSED`, each holds its own `run` line and
  not the other's, sections in list order, and the one shared `TMPDIR` is empty after both have exited. With the run
  folder fixed under `TMPDIR` in a scratch copy, it fails.
- Criterion 4: `bash tests/check.sh` green on the implementer's machine; the pull request's CI run shows
  `smoke-check.sh` passing in the Ubuntu job and in Git Bash part 1 (on a pull request `--affected` selects
  `tests/smoke-check.sh` itself when it changes). Its output lines `== the start order: first` and
  `== the claude steps form one ordered group` appear in both job logs.
- No manual check (no skill, agent or hook changes).

## Files touched

- `tests/smoke-check.sh`: the two new cases after `== the limit of 1` (decisions 2 to 5), the shared temp folder of
  `== two checks at once` (decision 6), the header comment (decision 2).
- `CHANGELOG.md`: under `Unreleased`, the bullet
  `- Iteration 83 (#209): tests/smoke-check.sh tests the start order of the steps marked first (with --jobs 2, and ignored with --jobs 1), the claude steps as one ordered group beside the other steps, and two checks at once with one shared TMPDIR that is empty after both have exited.`

## Risks

- **A loaded runner.** The barriers wait at most 300 × 0.1 s; the cases need no fixed sleep, so a slow runner makes
  them slower, not red. The one ordering that rests on speed is the failing side of decision 5 (`y` must write its
  first line before `z` ends and `x` sees it, 0.1 s poll); a slow start of `y` could hide a broken group in one run,
  never redden a correct one.
- **The shared folder in Git Bash.** `smoke-render.sh` and `smoke-hook.sh` now share one `TMPDIR` with two check runs
  on Windows; each uses `mktemp -d` and removes its folder, as on Linux, so the folder should be empty. A file
  left by a Git Bash tool (not seen on Linux) would make the case red; the fix is then in that test's cleanup
  (iteration 42 decision 4: made independent, never dropped).
- **Cost.** The new cases add about 1 s of fixture steps to `smoke-check.sh`; the check's time budget is not near.

## Size estimate

S: about 40 changed lines of `tests/smoke-check.sh` (the tester's two cases are 35 lines; plus the second fixture, the
barrier in place of the sleep, and 5 lines changed in `== two checks at once`) and one `CHANGELOG.md` bullet.

## Not done

- No `tests/smoke-check.ps1` and no `-Jobs` case: the PowerShell tests are gone (decision 1).
- No change to `tests/check.sh`, its start order, its group rule or its run folder (Out of scope; decision 7).
- No test of the `first` marks on the real step list beyond the existing pins, and no new `first` mark.
- No test that the group of `claude plugin validate` and `claude plugin test` holds with the real `claude`; the
  fixtures use the `claude` kind with fixture commands.
- No change to the other cases of `tests/smoke-check.sh` or to the lint.

## Left

1. **Both shells.** The issue's criteria name `tests/smoke-check.ps1`, `-Jobs 1` and "CI's PowerShell job"; decision
   record 0004 and the invariant **Bash only** allow no PowerShell file, so the spec reads them as
   `tests/smoke-check.sh` run in the Ubuntu job and in Git Bash (decision 1). The maintainer confirms that reading.
2. **The group case differs from the tester's text** (a barrier on `end z` in place of `sleep 1`, decision 5). If the
   maintainer wants the tester's text as written, decision 5 goes back to it; the assertions on `end x` before
   `start y` and on the list order stay.
