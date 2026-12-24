# Iteration 125: a change to tests/check.sh that only adds step lines selects the new steps in --affected

Status: delivered in iteration 125 (PR #655)

Story #646, epic #645 (findings of the retrospective of 2026-12-23, code review and CI time). Today a changed
`tests/check.sh` matches `shared tests/check.sh` in the map of `--affected` and makes the run the full check. A pull
request that adds a regression test must add its `add bash <file>` line to the step list (lint, "runs nowhere"), so
every such pull request runs the full check. After this iteration, when the only change to `tests/check.sh` against the
merge base is added `add bash` lines between `# steps: begin` and `# steps: end`, the path `tests/check.sh` is not
shared: it selects the steps those lines add (decision 1). Any other change to the file keeps it shared, exactly as
today. Changes `tests/check.sh`, `tests/smoke-check.sh`, `README.md` and `CHANGELOG.md`.

## Story trigger and manual check

**Not a story trigger.** No status changes and no rule on who sets one changes, so no decision record is needed. No
config key is added, renamed or removed: the rule is about this repository's own check file and lives in
`tests/check.sh`, as its map does (iteration 59, decision 3). No file under `scripts/` changes, so the slot marker
format stays the same. **Compatible** holds: a project reads nothing that changes.

**The manual check does not apply.** Nothing under `skills`, `agents` or `hooks` changes. **Shells**: bash only
(decision record 0004), in bash on Linux and macOS (bash 3.2 included) and in Git Bash on Windows; no `.ps1` file is
added or changed. The steps involved are the lint and `tests/smoke-check.sh`. This pull request changes the code of
`tests/check.sh`, not only its step list, so its own run is the full check.

## Facts this rests on

Read on `spec/125-affected-check-step-list-additions` at 3a8fddc (equal to `main`) on 2026-12-23.

- The step list (`tests/check.sh`, between `# steps: begin` and `# steps: end`) has `add lint lint` and 115 `add bash`
  lines; the two claude steps are added in code after `# steps: end`. The map has `shared tests/check.sh` (line 266),
  and `tests/lint.sh` rule 6 requires that line.
- In the path loop of `--affected` (line 551), a path that matches a `shared` line sets the reason
  `<path> is shared by many steps` and the run becomes the full check; with `--within` the fallback is `--only <list>`.
- `tests/lint.sh` (line 1434) fails on a `tests/test-*.sh` that is no step of the list and that the lint does not start,
  so a new regression test always changes `tests/check.sh`.
- PRs #637 and #639 changed `tests/check.sh` by one added `add bash` line each (plus the test and, in #637,
  `tests/lint.sh`); #644 changed no `tests/check.sh`. The finding holds on 3a8fddc.
- In the fixture mode of the smoke tests (`NIGHTMILL_CHECK_STEPS`) the step list is the fixture file, the map is
  `NIGHTMILL_CHECK_MAP`, and the `affected, git` case of `tests/smoke-check.sh` runs a copy of `tests/check.sh` in a git
  repository with an `origin/main`.

## Decisions

**1. When a changed `tests/check.sh` is not shared.** In the path loop, a path `tests/check.sh` that matches a `shared`
line is *a step-list addition* when all of these hold; otherwise it is shared, as today:

- (a) the changed paths came from git (not from `NIGHTMILL_CHECK_PATHS`, decision 4) and the merge base is known;
- (b) `git -c core.quotepath=off diff --no-color --no-ext-diff --no-renames --unified=0 <merge base> -- tests/check.sh`
  succeeds; its output is read with a trailing `\r` removed from each line;
- (c) in that output, after the first `@@` line, no line starts with `-` (no line removed or changed), and every line
  that starts with `+` is, after the `+`, `add bash <name>` followed by zero or more ` <mark>` words, where `<name>` is
  one or more of `A-Za-z0-9._-` and each mark is one of `first`, `slow`, `jq`, `nogitbash`, `alone` (the order and
  repetition of marks are checked by `add` itself when the list is read); lines starting with `\` are ignored;
- (d) there is at least one added line;
- (e) every added line lies strictly between the two markers in the working-tree `tests/check.sh`: its new-file line
  number (from the `+<start>[,<count>]` part of its hunk header; count 1 when omitted) is greater than the line number
  of `# steps: begin` and less than that of `# steps: end`, each marker found exactly once as a whole line (after
  removing a trailing `\r`); a marker missing or found twice makes the path shared;
- (f) every added `<name>` is the name of a bash step of the list in use (the real list, or the fixture list in the
  smoke tests).

A step-list addition is then treated as a path that matched no `shared` line: its names are the added names (as if a
`map` line named them), and rules 2 to 5 of iteration 59 decision 4 and iteration 75 decision 1 apply to it unchanged
(rule 2 adds `check.sh`, which is no step; rule 5 adds every bash step no map line names). So it prints
`affected: tests/check.sh -> <steps>` with the added steps among them, in list order, and `--within`, the `slow` mark
and the summary treat them as any selected step.

*Why*: a pure insertion of step lines changes no code of the check and no other step's command; the only new behaviour
is the new steps, which the new test file selects too. Anything else in the file (the code, the map, the header, a mark
on an existing line, a removed step) can change how every step runs, so it stays shared.
*Rejected*: splitting the shared line into a map of the file's parts (more rules for one file); treating removed step
lines as safe (a removed step may hide a lint rule's failure that only the full check shows).

**2. The git call.** The diff is taken only for `tests/check.sh` and only when that path is among the changed paths and
matches a `shared` line, so a run that does not change the file makes no extra git call. Any failure of the call (a
non-zero exit) makes the path shared.

**3. An untracked or new `tests/check.sh`.** Its diff adds the markers themselves, which are no `add bash` lines, so
by 1(c) it is shared. No separate rule.

**4. `NIGHTMILL_CHECK_PATHS` keeps today's behaviour.** With the paths from that file, git is not called (the header
says so), so a listed `tests/check.sh` stays shared. The existing `aff_run` cases are unchanged.

**5. The header and the map comment.** The `--affected` paragraph of the header comment of `tests/check.sh` and the
comment above `affects_map` each gain one sentence: a changed `tests/check.sh` whose only change against the merge base
is added `add bash` lines inside the step list selects the added steps instead of running the full check (iteration
125). The README sentence "or all of them when a path is shared or unknown" gains ", except that a change to
`tests/check.sh` that only adds lines to its step list selects the added steps".

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `tests/smoke-check.sh` has a case where the only change to `tests/check.sh` is one added `add bash test-new.sh` line, and `tests/check.sh --affected` prints `affected: tests/check.sh -> ` with `test-new.sh` and not `is shared by many steps` | Decisions 1 and 2; Tests, criterion 1 |
| 2 | A change to `tests/check.sh` outside the lines between `# steps: begin` and `# steps: end` still prints `check: AFFECTED: tests/check.sh is shared by many steps; running the full check` | Decision 1(e); Tests, criterion 2 |

## Tests

All in `tests/smoke-check.sh`, in a new section `== affected: step-list additions to tests/check.sh` after the
`affected, git` cases, in a git repository of its own (`$tmp/gitrepo-steps`), built as the `affected, git` one is:
`tests/check.sh` and `scripts/lib` copied from the checkout, `.claude/nightmill.json` with
`{ "verification": { "check": "true" } }`, a base commit pushed to a bare `origin` as `main`, then a branch `feature`.
The steps file is the six steps of `mk_aff "" "" ""` plus a seventh bash step `test-new.sh` that appends its name to
the log. The map file is the `== affected` fixture map plus `shared tests/check.sh` and `map other/* test-new.sh` (so
every fixture bash step is named and rule 5 selects none: only decision 1 can select `test-new.sh`). The changed path is
`tests/check.sh` alone (no `tests/test-new.sh` file).

- Criterion 1: `step-list addition`: the line `add bash test-new.sh` inserted directly after the line `add lint lint` of
  the copied `tests/check.sh` and committed on `feature`; `tests/check.sh --affected --jobs 1` exits 0, its first line
  is `check: AFFECTED, 1 at a time (--jobs 1): 2 of 7 steps, changed paths: 1 (against origin/main); the full check does
  not run`, it prints the line `affected: tests/check.sh -> test-new.sh`, the steps that ran are `l,test-new.sh,`, and
  no line contains `is shared by many steps`.
- Criterion 1: `step-list addition, uncommitted`: the same line inserted in the working tree only (not committed) gives
  the same result (the diff is against the working tree).
- Criterion 1: `step-list addition, within`: with `--within test-new.sh,b1` the steps that ran are `test-new.sh,` and
  the line is `affected: tests/check.sh -> test-new.sh`.
- Criterion 2: `change outside the step list`: on top of the committed addition, the line `# a comment` appended at the
  end of the working-tree `tests/check.sh`; the first line is
  `check: AFFECTED: tests/check.sh is shared by many steps; running the full check`, and all seven steps ran.
- Criterion 2 (decision 1(c)): `removed step line`: the line `add bash smoke-check.sh alone` deleted from the copied
  file (nothing else changed) gives the same first line.
- Criterion 2 (decision 1(c)): `other line inside the list`: the line `# x` inserted after `add lint lint` gives the same
  first line.
- Criterion 2 (decision 1(f)): `unknown step`: the line `add bash test-none.sh` (no step of the fixture list) inserted
  after `add lint lint` gives the same first line.
- Decision 4: `paths file`: `aff_run $'tests/check.sh\n'` with the same steps and map gives the same first line (no git
  call).

Each case restores the copied `tests/check.sh` to the base commit (`git checkout` of the file, `reset` of the
branch to `main` for the committed case) before the next. Nothing here needs the manual check.

## Files touched

- `tests/check.sh`: in the path loop of `--affected`, a shared `tests/check.sh` that is a step-list addition (decision
  1) takes the added names instead of setting the full-check reason; a function that runs the diff of decision 1(b) and
  prints the added names or fails; the two comments of decision 5. The map and the step list do not change.
- `tests/smoke-check.sh`: the section and cases of Tests.
- `README.md`: the clause of decision 5.
- `CHANGELOG.md`, under `Unreleased`: "- Iteration 125 (#646): tests/check.sh --affected no longer runs the full check
  when the only change to tests/check.sh is added `add bash` lines in its step list: the path then selects the added
  steps (as a map line naming them would); any other change to the file still runs the full check."

## Risks

- A wrong line count in the hunk parsing would treat a change outside the list as an addition and run too few steps.
  Limited by the criterion 2 cases and by the strict rules of decision 1 (any removed line or unrecognised added line is
  shared). CI on `main` runs every step on every push, so a missed step still runs after the merge.
- Git Bash with `core.autocrlf` gives `\r` in the file and possibly the diff; decision 1(b) and (e) strip it. The
  `Git Bash scripts smoke tests` job runs `tests/smoke-check.sh` (marked `alone`); since this change touches
  `tests/check.sh` code, its pull request runs the full check, and running the Windows and macOS jobs by hand before
  merging (`gh workflow run ci.yml --ref <branch>`) is advised.
- A new step marked `slow` is still left out of a selective run (iteration 62), as for any selected slow step.

## Size estimate

S: about 30 lines of code and 6 of comments in `tests/check.sh`, about 55 in `tests/smoke-check.sh`, 1 in `README.md`,
1 in `CHANGELOG.md`; about 93 changed lines.

## Not done

- No change to the map, its `shared` lines or `tests/lint.sh` rule 6; `shared tests/check.sh` stays.
- A removed or edited step line, a mark added to an existing line, or a change to the claude steps still runs the full
  check.
- No similar rule for `tests/lint.sh`, `tests/check.ps1`, `.github/workflows/*` or any other shared path.
- No new test hook: `NIGHTMILL_CHECK_PATHS` runs keep treating `tests/check.sh` as shared.
- No change to the CI workflow or the Git Bash parts.
