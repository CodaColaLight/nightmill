# Iteration 104: test-lintcopy-output.sh runs its four regression pins without the whole scripts it nests

Status: delivered in iteration 104 (PR #501)

Story #496, epic #337 (fast verification loop). `tests/test-lintcopy-output.sh` takes longer than
`verification.stepBudgetSeconds` (180 s) because it runs six whole bash scripts to reach four small regression pins.
Measured here (Facts), about two thirds of its time is three full runs of `tests/lint.sh`, and 40 s of each full lint is
shellcheck, which was installed on this machine after iteration 74 measured the step. This iteration keeps all four
pins (#217, #280, #293, #340) and stops paying for the parts around them. The #217 pin runs only the lint-on-a-copy
block of `smoke-status.sh` and `smoke-release.sh`, cut out of each file with awk (as `tests/smoke-check.sh` cuts
sections out of `tests/lint.sh`), against a stand-in lint (decision 2). The #293 and #340 pins run the copy code of
`tests/smoke-check.sh` once, on its unchanged lint copy, instead of the whole script with its 33 copies. Their control
is that same copy with the variable that guards the cases removed, so the pins are shown to fail when the regression
comes back (decision 4). The #280 pin keeps its whole run of `tests/test-spec-template.sh` (decision 3). Changes
`tests/test-lintcopy-output.sh` and `CHANGELOG.md`.

## Story trigger and manual check

**Not a story trigger.** No status, and no rule on who sets one, changes (no decision record is needed). No config key
is added, renamed or removed: the budget values in `.claude/nightmill.json` stay as they are (out of scope). No slot
marker is read or written. **Compatible** holds: nothing a project or the previous version reads changes.
**Config-driven** holds: the test reads no project value. **Generic** holds: no word of the private list is added.
**Fixed flow** holds: no status changes.

**The manual check does not apply.** Nothing under `skills`, `agents` or `hooks` (`verification.manualCheckPaths`)
changes, only a file in `tests/` and the changelog.

**Shells.** Bash only (decision record 0004). No script in `scripts/` changes, so no smoke step is added. The step is
marked `nogitbash`, so CI runs it in the Ubuntu job and in the macOS job (bash 3.2), not in Git Bash. The new code can
break bash 3.2, so the implementer runs the macOS and Windows checks by hand
(`gh workflow run ci.yml --ref <branch>`) before merging, as `.claude/CLAUDE.md` asks. No `.ps1` file is added.

## Facts this rests on

Read and run on `spec/104-lintcopy-budget` at 8c942f1 (equal to `main`) on 2026-12-03. Machine: Linux 7.0.0, x86_64,
4 processors (`nproc`), bash 5.3.9, GNU Awk 5.3.2, ShellCheck 0.11.0, otherwise idle. Every run was alone (not inside
the check, so no other step ran beside it), with `LC_ALL=C` (see the locale fact below). Parts were timed with
`PS4='+ ${EPOCHREALTIME} ' bash -x tests/test-lintcopy-output.sh` (top level only), and the nested scripts with `time`
on a run of each alone. The checkout was clean after every run.

- **The step today: 5m16s alone** (`real 5m16.030s`), green (`LINTCOPY OUTPUT OK`). The issue's 5m47s comes from a
  full check, where three other steps run beside it.
- **Where the time goes, per case:**

  | Part of the step | Pin | Time | Share |
  |---|---|---|---|
  | tar copy and whole run of `smoke-status.sh` up to its lint-on-a-copy case, which runs one full lint | #217 | 124.0 s | 39 % |
  | tar copy and whole run of `smoke-release.sh` up to its lint-on-a-copy case, which runs one full lint | #217 | 69.8 s | 22 % |
  | whole run of `test-spec-template.sh` under the bash shim (1 full lint, 9 calls of `tests/lint.sh --specs`) | #280 | 70.3 s | 22 % |
  | direct run of `test-lint-agreement-cases.sh` under the second bash shim (the control) | #340 | 0.4 s | 0 % |
  | direct run of `test-ci-parts.sh` under the cp shim (the control: 79 case copies) | #293 | 10.2 s | 3 % |
  | whole run of `smoke-check.sh` under both shims (33 lint copies; logged 0 case copies, 0 agreement calls) | #293, #340 | 41.2 s | 13 % |

- **What dominates: three full lints.** One `bash tests/lint.sh` alone takes 1m08.6s, of which the shellcheck run of
  its last section (`shellcheck -S warning scripts/*.sh scripts/lib/*.sh tests/*.sh`, timed alone) takes 40.5 s.
  The step runs three full lints (one in each of the first three parts), about 206 s of its 316 s; shellcheck alone
  accounts for about 121 s of it. Without the lints, `smoke-status.sh` up to its lint case costs about 55 s and
  `smoke-release.sh` about 1 s.
- **What changed since the 1m37s of iteration 74** (measured 2026-11-28 on the same kind of machine):
  1. *That figure was not a green run.* Iteration 74's Facts say seven steps failed "because of the local mawk 1.3.4
     (`lint` and those that copy it)". The package log (`/var/log/dpkg.log`) shows `install gawk 1:5.3.2-1ubuntu1.1`
     on 2026-11-29 19:37:20, the day after. With the lint red, the nested runs stop at their first failing lint copy
     (`smoke-check.sh` exits at its `lint-ok` copy), so the 1m37s is not a comparable baseline.
  2. *Shellcheck was installed* on 2026-12-02 15:09:21 (`install shellcheck:amd64 0.11.0-2` in the same log).
     `tests/lint.sh` runs it only "when installed" (its rule 4), so every full lint got 40 s longer from that day on,
     in this step three times.
  3. *The nested scripts grew.* Since iteration 74's commit 8dde608: `tests/smoke-status.sh` 435 to 764 lines (23 to
     30 sections, among them the time budget, the retrospective and the approval sections), `tests/smoke-check.sh` 825
     to 1096 lines (the lint copies from 29 to 33), `tests/lint.sh` 1965 to 2035 lines. `smoke-release.sh` (200 to 201)
     and `test-spec-template.sh` (134 to 147) barely changed.

  So the step did not get heavier by a change of its own (161 lines then and now). The machine changed (a green lint,
  shellcheck) and the scripts it nests grew.
- **The other slow steps, measured alone the same way** (not changed here, named for the pull request):
  `smoke-status.sh` 3m10.962s (over the 180 s step budget on its own), `smoke-release.sh` 2m17.039s,
  `test-spec-template.sh` 1m10.326s, `lint` 1m08.606s, `smoke-check.sh` 40.581s.
- **A locale fact.** Under this machine's `LANG=de_DE.UTF-8`, `tests/smoke-release.sh` fails on its own
  (`FAIL: unexpected files changed: CHANGELOG.md .claude-plugin/plugin.json README.md`, line 132: a `sort` without
  `LC_ALL=C`), and so the step's `smoke-release.sh` part fails with `did not reach the lint-on-a-copy case`. That is
  why every time above was taken with `LC_ALL=C`. It is a separate defect (Left).
- **The code the pins rest on.**
  - `tests/smoke-status.sh` line 750 and `tests/smoke-release.sh` line 189 each start a block
    `echo "== the lint notices ..."` that tars `$here` into `$tmp/repocopy`, runs `bash tests/lint.sh` there and, on a
    failure, calls `fail "the lint fails on an unchanged copy of the repository` followed by the lint's `FAIL:` lines
    (else its whole output), up to the first line `fi` after it. Each file defines `fail()` once, on one line at its
    top (`fail() { echo "FAIL: $*" >&2; exit 1; }`).
  - `tests/smoke-check.sh` line 948 starts `echo "== the lint: the check runs every smoke script"`. It defines
    `mkcopy` and `lint_in`, then runs the unchanged copy (`mkcopy "$tmp/lint-ok"`, `lint_in`, two checks,
    `rm -rf "$tmp/lint-ok"` at line 984). Every one of its 33 lint copies, `lint-ok` included, runs through `lint_in`,
    which writes `$tmp/run-section.sh` with the prelude `export NIGHTMILL_CI_PARTS_RULES_ONLY=1` and runs it. The line
    `set +e; out=$(bash "$tmp/run-section.sh" 2>&1); rc=$?; set -e` occurs once in the file.
  - In the range of `tests/lint.sh` that `lint_in` runs, `bash tests/test-ci-parts.sh "$PWD"` runs every time (its
    cases only without the variable), and `tests/test-lint-agreement-cases.sh` and `tests/test-lint-agreement-cost.sh`
    run only without it (iteration 62, decision 3).
- **Rules that stay.** The step stays marked `slow nogitbash` (iteration 62 decision 4, iteration 66 decision 3), and
  `tests/lint.sh` keeps asking for its `# Time: ` note (iteration 62 decision 1). `tests/check.sh`, its step list and
  its map do not change. No map line names the step, so `--affected` selects it for every path, and a selective run
  leaves it out as slow.

## Decisions

1. **The pins, not the whole scripts.** The step keeps the four pins and drops what it ran only to reach them. The
   whole runs of `smoke-status.sh`, `smoke-release.sh` and `smoke-check.sh` go, and so do the direct runs of
   `test-ci-parts.sh` and `test-lint-agreement-cases.sh`. The check runs the three smoke scripts as steps of their own,
   and the lint runs the two case files once. The whole run of `test-spec-template.sh` stays (decision 3). The tar
   copy of the whole repository goes (decision 2). Each cut-out block is taken from the file as it is in the checkout
   (`$here`), so a change to that block is what the test runs.
2. **#217 runs the lint-on-a-copy block of each smoke script against a stand-in lint.** For `s` in `smoke-status.sh`
   and `smoke-release.sh`:
   - *The fixture*, built once: `$tmp/standin/tests/lint.sh`, a bash script that prints
     `== a section that passes`, `ok: a line that is no FAIL line` and `FAIL: ./lintcopy-broken.json does not parse`
     (in that order, on standard output) and exits 1. Nothing else is in `$tmp/standin`. #217 is about what the smoke
     script prints when the lint fails on its copy, not about why the lint fails, so the real lint is not needed.
   - *The block*: with awk from `tests/$s`, the one line that starts `fail() ` and the lines from the first line that
     starts `echo "== the lint notices ` up to and including the first line after it that is exactly `fi`. The block
     is empty, has no line `fi`, or does not contain `the lint fails on an unchanged copy of the repository`:
     `FAIL: tests/$s has no lint-on-a-copy case (from 'echo "== the lint notices' to its 'fi'), so this test proves nothing`.
   - *The run*: a script made of `set -euo pipefail`, `here=<the fixture>`, `tmp=<a fresh empty folder>`, the block,
     and `exit 0`, run with bash, standard error with standard output. The existing three checks stay, with their
     texts: exit 0 gives `FAIL: $s passed although the lint fails on its copy`. No
     `the lint fails on an unchanged copy of the repository` gives `FAIL: $s did not reach the lint-on-a-copy case, so this test proves nothing: <output>`.
     No line `FAIL: ./lintcopy-broken.json does not parse` gives
     `FAIL: $s hides the lint's FAIL lines when the lint fails on its copy: <output>`.
   - The function `check_script` keeps its name and its one argument.
3. **#280 stays as it is.** `test-spec-template.sh` runs whole under the bash shim, with its three bounds and texts
   unchanged: at most 1 full lint, at least 1 call with an argument, which runs the spec section only, and an end of
   `SPEC TEMPLATE OK`. The bound counts every call the file makes, so only a whole run can show it. At 70 s it fits
   the budget with the other parts (decision 6). Its run is not made cheaper (for example by hiding shellcheck from
   its full lint) unless decision 6's fallback needs it.
4. **#293 and #340 run one lint copy of `tests/smoke-check.sh`, and its control is that copy without the guard.**
   - *The block*: with awk from `tests/smoke-check.sh`, the one line that starts `fail() ` and the lines from
     `echo "== the lint: the check runs every smoke script"` up to and including the first line after it that is
     exactly `rm -rf "$tmp/lint-ok"`. The block is empty, or does not contain `lint_in()`, `mkcopy()` and
     `export NIGHTMILL_CI_PARTS_RULES_ONLY=1`:
     `FAIL: tests/smoke-check.sh has no lint copy (from 'echo "== the lint: the check runs every smoke script"' to 'rm -rf "$tmp/lint-ok"'), so this test proves nothing`.
   - *One copy stands for all 33*: `tests/smoke-check.sh` must have exactly one line containing
     `bash "$tmp/run-section.sh"`; otherwise
     `FAIL: tests/smoke-check.sh runs the lint section in <n> places; 1 expected (lint_in), so one lint copy does not stand for all`.
     Each `lint_break` case only edits its copy before it calls `lint_in`, so the counts of the `lint-ok` copy are
     those of every copy.
   - *The run*: a script made of `set -euo pipefail`, `here=<the checkout>`, `tmp=<a fresh empty folder>`, the block
     and `exit 0`, run with bash under `PATH="$cpshim:$PATH"`, with the cp shim and the second bash shim as today
     (same log patterns). It must exit 0, else
     `FAIL: the lint copy of tests/smoke-check.sh failed (exit <rc>), so its counts prove nothing: <its last 5 lines>`.
   - *The control*: the same block with the text `export NIGHTMILL_CI_PARTS_RULES_ONLY=1\n` removed from its
     `lint_in` prelude, run the same way into emptied logs, whatever its exit code. If the removal changed nothing:
     `FAIL: the control could not remove NIGHTMILL_CI_PARTS_RULES_ONLY from lint_in, so the counts prove nothing`.
     The control must log at least 5 case copies and at least 1 agreement call. Otherwise:
     `FAIL: the lint copy without NIGHTMILL_CI_PARTS_RULES_ONLY logged <c> case copies and <a> agreement calls, so the counts prove nothing`.
     It replaces both of today's controls (the direct run of `test-ci-parts.sh` and of `test-lint-agreement-cases.sh`),
     and it is the regression itself: a lint copy that runs the cases.
   - *The bounds*, after the run (not the control): 0 case copies, else
     `FAIL: a lint copy of tests/smoke-check.sh runs the cases of tests/test-ci-parts.sh (<n> case copies); 0 expected (they run once, in the lint, #293)`.
     0 agreement calls, else
     `FAIL: a lint copy of tests/smoke-check.sh starts the agreement cases or cost test <n> times; 0 expected (the lint runs them once, #340)`.
   - *Why 0, not "one run"*: today's #293 bound allowed all of `smoke-check.sh` up to one run of the cases (79 copies
     today), and it logged 0. For one copy the right bound is 0: one copy that runs the cases is the bug.
5. **The header.** The comment at the top of the file says what each pin runs now. Its `# Time: ` paragraph says, in
   words and counts (iteration 62 decision 1): no copy of the whole repository, one full lint (inside
   `test-spec-template.sh`), one whole nested script (`test-spec-template.sh`), two cut-out blocks run against a
   stand-in lint, and two runs of one lint copy of `tests/smoke-check.sh` (with and without the guard). It ends with
   `Made faster in iteration 104: the pins run cut-out blocks instead of whole scripts. Marked slow (iteration 62).`
   The step keeps its `slow` mark (the issue does not ask to unmark it; Not done).
6. **The budget, and a machine where it is not met.** The goal: the step's line in the `Times:` block of a full
   `bash tests/check.sh` on the maintainer's machine is at most 3m00s (`verification.stepBudgetSeconds` 180), and no
   `check: OVER BUDGET:` part names `test-lintcopy-output.sh`. By the Facts the parts that stay cost about 70 s
   (`test-spec-template.sh`) plus the control (about 10 to 15 s: one run of the CI-parts cases and the agreement
   cases) plus a few seconds. The implementer measures the step alone too.
   - If the full check still shows it over 180 s, the implementer makes the #280 run cheaper in the same pull request:
     a stand-in `shellcheck` that exits 0, first on the PATH of that run only. `tests/lint.sh` runs shellcheck only
     when `command -v shellcheck` finds one, and `test-spec-template.sh` reads no shellcheck output. This drops about
     40 s. The pull request says it was needed.
   - If it is still over after that, the pull request says so with the times, criterion 2 is not met, and the
     maintainer decides. The budget is not raised (out of scope), and no pin is dropped to meet it.
   - On a slower machine (a CI runner, another computer), the step may be over the budget. The check only prints the
     `OVER BUDGET` line and never fails for it (iteration 74 decision 2), so nothing breaks. Criterion 2 is judged on
     the maintainer's machine only.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A note in the pull request says where the step's time goes now, per case, and what changed since the 1m37s of iteration 74 | Facts (the table, the three causes); Tests (the pull request's `Where the time goes` note) |
| 2 | The step takes no more than the step budget on the maintainer's machine, measured by the `Times:` block before and after | Decisions 1 to 4 (what is cut), 6 (the bound, the fallback, a slower machine); Tests (the two `Times:` blocks) |
| 3 | Every regression it pins (#217, #280, #293, #340) is still tested; a case that is dropped or merged is named in the pull request with the reason | Decisions 2 (#217), 3 (#280), 4 (#293, #340); Tests (the pins made to fail, the `Cases dropped or merged:` lines) |

## Tests

The file under change is itself the test. Its pins are shown to work by making each regression come back and
watching the step fail, once in the automated control and the rest by hand in an uncommitted copy.

- Criterion 3, automated, in `tests/test-lintcopy-output.sh`:
  - `#217`: the two `check_script` runs of decision 2, each ending with all three checks passed.
  - `#280`: the unchanged run of decision 3.
  - `#293` and `#340`: the place count, the run, the control and the two bounds of decision 4. The control fails
    without the guard and the run passes with it, so each run of the step shows that the counts can see the bug.
  - The step ends `LINTCOPY OUTPUT OK` and exits 0 on the branch, and the lint stays green (its `# Time: ` rule).
- Criterion 3, by hand, the pins made to fail (the implementer, in a scratch copy of the branch, nothing committed).
  Each line runs `bash tests/test-lintcopy-output.sh` after one edit and records the `FAIL:` line it printed:
  1. In `tests/smoke-status.sh`, replace the `fail` call of the lint-on-a-copy block with
     `fail "the lint fails on an unchanged copy of the repository"` (no lint output): `... hides the lint's FAIL lines ...`
     for `smoke-status.sh`.
  2. The same in `tests/smoke-release.sh`: the same line for `smoke-release.sh`.
  3. Delete the lint-on-a-copy block of `tests/smoke-status.sh`: `... has no lint-on-a-copy case ...`.
  4. In `tests/test-spec-template.sh`, make `runlint` drop its second argument (every call a full lint):
     `... runs the whole lint <n> times; at most 1 ... (#280)`.
  5. In `tests/smoke-check.sh`, remove `export NIGHTMILL_CI_PARTS_RULES_ONLY=1\n` from `lint_in`: the `#293` and `#340`
     bound lines (and the control's removal line).
  6. In `tests/lint.sh`, remove the guard before `bash tests/test-lint-agreement-cases.sh`: the `#340` bound line.
  7. In `tests/smoke-check.sh`, add a second `out=$(bash "$tmp/run-section.sh" 2>&1)` line: the place count line.
- Criteria 1 and 2, the pull request:
  - **`Times:` blocks**: the block of a full `bash tests/check.sh` before (on `main`) and after (on the branch), on the
    maintainer's machine, both green, with the `check: OVER BUDGET:` line if any. After: `test-lintcopy-output.sh` at
    most 3m00s and not named on that line. If decision 6's fallback was used, it says so.
  - **`Where the time goes`**: the table of the Facts with a column after, one row per part, measured on the
    implementer's machine with the method of the Facts (date, machine, `LC_ALL`), and the three causes of the change
    since the 1m37s of iteration 74, as in the Facts.
  - **`Cases dropped or merged:`**, one line each:
    - the whole run of `smoke-status.sh` and of `smoke-release.sh`: replaced by their lint-on-a-copy blocks; the check
      runs each script as a step of its own, and #217 is that block's behaviour;
    - the whole run of `smoke-check.sh`: replaced by its `lint-ok` copy; every copy runs through `lint_in`, which the
      place count pins;
    - the direct runs of `test-ci-parts.sh` and `test-lint-agreement-cases.sh` (the two controls): merged into one
      control, the lint copy without the guard;
    - the #293 bound "at most one run of the cases" for all of `smoke-check.sh`: now 0 for one lint copy (decision 4);
    - no pin dropped.
  - **Other slow steps**: `smoke-status.sh` (over the step budget on its own by the Facts) and `smoke-release.sh`
    with their times in the after block; not changed here.
  - The macOS and Windows checks run by hand (`gh workflow run ci.yml --ref <branch>`), green.
- `bash tests/check.sh` green on the branch.

## Files touched

- `tests/test-lintcopy-output.sh`: decisions 1 to 5; the header comment and its `# Time: ` paragraph. Implementer.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 104 (#496): test-lintcopy-output.sh keeps its pins of #217, #280, #293 and #340 but no longer runs smoke-status.sh, smoke-release.sh and smoke-check.sh whole: it runs their lint-on-a-copy blocks and one lint copy, with a control that removes the guard, and fits the check's step budget again.
  ```

## Risks

- **A cut-out block drifts from its file.** The block is cut from the file in the checkout on every run, so the test
  runs what the file holds. A block renamed or moved makes the extraction fail loudly (decisions 2 and 4), never pass
  quietly.
- **One copy does not stand for all.** A future `lint_break` that runs the section another way would escape the
  bounds. The place count of decision 4 fails then.
- **The stand-in lint hides a change in the real lint's output.** #217 is about the smoke scripts printing the lint's
  `FAIL:` lines. The real lint's `FAIL:` format is checked by the lint's own cases and by `smoke-check.sh`.
- **Times vary.** The budget is judged on the maintainer's machine. The fallback of decision 6 gives about 40 s more
  margin. A slower runner only gets the `OVER BUDGET` line.
- **bash 3.2.** The macOS job runs the step. The by-hand run before merging covers it.

## Size estimate

M: about 70 changed lines in `tests/test-lintcopy-output.sh` (about 50 removed for the two direct runs, the cp
shim's direct run and the whole runs, about 70 added for the extraction, the stand-in, the place count, the control
and the bounds), about 15 in its header, 1 in `CHANGELOG.md`: about 100 to 140 lines, M.

## Not done

- No change to `tests/smoke-status.sh`, `tests/smoke-release.sh`, `tests/smoke-check.sh`, `tests/test-spec-template.sh`,
  `tests/lint.sh` or `tests/check.sh`. `smoke-status.sh` (3m11s alone) stays over the step budget on its own, and the
  check's total stays over its budget. Both are for other stories of the epic and are named in the pull request.
- Shellcheck stays in the lint and in the check. Only decision 6's fallback hides it, and only from the #280 run.
- The `slow` mark of the step stays, so a selective `--affected` run still leaves it out.
- No timing assertion: the test counts and checks output, as iterations 62 and 66 do; the time is in the pull request.
- No fix of the locale failure of `smoke-release.sh` (Left).
- No change to `.claude/nightmill.json`, to CI or to the other slow steps.

## Left

- **The locale failure.** Under `LANG=de_DE.UTF-8` (this machine's), `tests/smoke-release.sh` fails at line 132
  because its `sort` does not set `LC_ALL=C`. So the check is red there unless the shell's locale sorts `.` before
  capital letters. That is a bug outside this story. The maintainer may want it filed. The measurements of this spec
  and of the pull request use `LC_ALL=C`. After this iteration `test-lintcopy-output.sh` no longer runs that part of
  `smoke-release.sh`, so it passes under either locale.
- **The 1m37s.** The issue compares with iteration 74's 1m37s. By the Facts that run had a red lint under mawk, so it
  is not a baseline. The pull request's note says so rather than explaining a 3m39s growth that did not happen in the
  step itself.
