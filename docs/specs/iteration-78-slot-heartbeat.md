# Iteration 78: a slot whose check runs is refreshed and shows running, and a running slot is never flagged stale

Status: delivered in iteration 78 (PR #422)

Story #193, epic #47 (unattended runs). A new mode of the slot script, `slot.sh --run-check --slot N [--affected]`,
runs the project's `verification.check` in slot N's worktree in the foreground and, while that check runs, rewrites
the `reported` time of the slot's marker every `worktrees.reportRefreshMinutes` minutes (new key, default 5). The
refresh is a subshell of that one command: it stops when the check ends, when the command is killed, and when the
shell that started it is gone, and it never outlives the command by more than one second. `/next`, `/fix` and
`/nightmill:check` run the full and the affected check in a slot through it. The flag `stale: busy, no open PR` is no
longer raised for a slot whose agent is running. Changes `scripts/slot.sh`, `scripts/lib/status.awk`,
`scripts/lib/dashboard.awk`, `schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`,
`skills/check/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `tests/lint.sh`, `tests/smoke-slot.sh`,
`tests/smoke-status.sh`, `tests/smoke-validate.sh`, `tests/fixtures/status/` (one new scenario),
`tests/fixtures/dashboard/run-stall-old-free/expected.html` and `CHANGELOG.md`. Nothing else.

**Never auto-merged.** The new config key is a story trigger, so `/next` opens the pull request without `--auto` and
the maintainer merges it by hand with `gh pr merge <n> --auto --squash`.

**Not in parallel with iteration 77.** `scripts/slot.sh` and `schema/nightmill.schema.json` are in
`parallel.hotFiles`, and `parallel.doNotPair` names two tasks that both change the slot scripts or both change the
schema. Story #187 (iteration 77, `docs/specs/iteration-77-role-effort.md`) changes the schema and is in progress, so
this iteration is implemented only after #187 has merged, and rebases on it. It is not paired with any other story
that changes `scripts/slot.sh` either.

## Story trigger and manual check

- **A story trigger: "a new, renamed or removed config key".** `worktrees.reportRefreshMinutes` is new: schema, example
  config and README table (decision 6). A config without it behaves as with 5. The previous version reads a config
  with it and only warns `unknown key` (an error only with `--strict`), as iterations 42, 71 and 74 found.
- **Not "a change to the slot marker format".** The refresh writes the marker with the same writer as `--report`
  (`json_marker_report` in `scripts/lib/json.sh`): the same seven keys in the same order, the same stamp form
  `YYYY-MM-DDTHH:MM:SS`; only the value of `reported` is newer (decision 4). The ledger gets no new line kind and no
  extra line. **Compatible** holds: a marker written by the previous version, or never refreshed, is read exactly as
  today, and the previous version reads a refreshed marker as an ordinary report.
- **Replaces part of three earlier rules, named in decision 12.** Iteration 23 decision 8 ("A long step shows as
  stalled; there is no heartbeat ... No hook, timer or background process reports between steps") and its Not done
  ("No heartbeat between reports (no hook, no timer)"): this iteration replaces them for one step, the full and the
  affected check run in a slot through `slot.sh --run-check`, which gets a refresher bound to that command. Every
  other step still shows `stalled` when it runs longer than the threshold, and `stalled` keeps its meaning. Iteration
  44's risk "a step longer than `worktrees.stalledAfterMinutes` (a long check or review) shows `stalled`" and
  iteration 46's watch reports (decisions 4 and 9) rest on that rule; what stays of each is in decision 12. The story
  asks for the refresher, so the replacement is its subject; it is named here so that the reviewer and the maintainer
  approve it as such.
- **Not "a change to the status flow or who sets a status".** No board status is read or set.
- **The manual check applies**: `skills/check/SKILL.md`, `skills/next/SKILL.md` and `skills/fix/SKILL.md` change
  (`verification.manualCheckPaths` holds `skills`). No file under `agents/` or `hooks/` changes. Steps under Tests.
- **Shells.** Bash only (decision record 0004): the change is in `.sh` and `.awk` files, runs in bash on Linux and
  macOS and in Git Bash on Windows, and its smoke steps are in `tests/smoke-slot.sh`, `tests/smoke-status.sh` and
  `tests/smoke-validate.sh`. No PowerShell file is added. How the issue's "PowerShell and bash" criterion is read is
  decision 11 and is under Left.

## Facts this rests on

Read on `cbc05db` (branch `spec/78-slot-heartbeat`, equal to `main`).

- **The agent state is decided in one place today.** `slot.sh --status --porcelain` (lines 520 to 556) computes
  `agent`: `running` while `now - reported <= stalledAfterMinutes * 60`, `stalled` after that, `unknown` without a
  `reported` stamp or for a take's claim. `now` is `NIGHTMILL_NOW` when set, else the local clock read as UTC
  (`epoch_of "$(date +%Y-%m-%dT%H:%M:%S)"`). `status.sh` passes that field through (`lib/status.awk`, `sl_agent`),
  `panel.sh` (the slots pane of `hooks/panel.tsx`, the terminal view of #69) prints it, and `dashboard.sh` takes the
  cells of `status.sh --porcelain` (or of `slot.sh --status --porcelain` when `status.sh` fails). `hooks/panel.tsx`
  decides nothing itself (its header).
- **The stale flag is decided in one place today.** `lib/status.awk`, the Slots section: `grace = 7200`; merged PR,
  closed PR, `since unreadable`, then `stale: busy, no open PR` when `k < 0` (no pull request for the branch) and
  `sinceage > grace`. The agent state is not consulted.
- **A report writes the marker and a ledger line.** `--report` (lines 497 to 519) writes `json_marker_report` with
  `$(date +%Y-%m-%dT%H:%M:%S)` to `slot-N.report.tmp`, moves it over the marker with one `mv -f` only while the
  marker exists, and appends a `step` line to `ledger.tsv`, which `stages.sh` turns into step times.
- **The clock in tests.** `NIGHTMILL_NOW` fixes `now` for `slot.sh --status`, `status.sh`, `panel.sh` and
  `dashboard.sh`; it is one value per process. `NIGHTMILL_CLOCK_FILE` (`scripts/lib/ledger.sh`, `ledger_clock`) is a
  clock read again at every reading, for the tests only; `slot.sh` already sources `ledger.sh`.
- **Processes.** `pid_alive` in `slot.sh` checks the Windows id of a claim (`kill -0 -W` in Git Bash, `/proc` or
  `ps -p` elsewhere). Inside one bash process, `$$` and `$PPID` are POSIX ids on Linux and macOS and MSYS ids in Git
  Bash, and the builtin `kill -0 <id>` answers for them on all three. A bash process started by a native Windows
  process sees `$PPID` = 1. In a non-interactive bash, a command started with `&` ignores SIGINT, so a check started
  in the background would not see Ctrl+C; a command in the foreground does.
- **The skills write the check in a slot as** `cd <absolute slot path> && <verification.check>` (full),
  `... --quick` and `... --affected`: `skills/check/SKILL.md` lines 18 to 19, `skills/next/SKILL.md` lines 396, 481,
  649, 776, `skills/fix/SKILL.md` lines 293, 375, 461, 656, 789. `tests/lint.sh` (lines 489 to 494) requires the
  string `cd <absolute slot path> && <verification.check>` in `next` and `fix`. `/nightmill:init` writes the allow rule
  `Bash(bash "<P>/scripts/slot.sh" *)` and one for the quick check; none for the full check (README, "Five scripts").
- **The skills read the first and the last line of the check's output** (`check: QUICK`, `check: AFFECTED`,
  `AFFECTED CHECK PASSED`), so a wrapper must add no line.
- **Time.** The record `nightmill-check.tsv` of the main checkout: the last full check, 2026-11-28, passed in 229 s
  (budget 300), slowest step `test-lintcopy-output.sh` 121 s (budget 120). `smoke-slot.sh` is `first alone`. Run alone
  on this machine it took 42 s and stopped at an unrelated failure (git's fetch error text), so its green time is not
  measured here.

## Decisions

1. **Where the refresh lives: a foreground mode of `slot.sh`.** `slot.sh --run-check --slot N [--affected]` reads
   `verification.check` from the configuration the slot script already reads (the base branch, iteration 48) and runs
   `bash -c "<verification.check>"` (with ` --affected` appended when given) in the foreground, with the working
   directory `<root>/slot-N`, its standard input, output and error those of `slot.sh`. Its exit code is the check's.
   Rejected:
   - *A refresher started in the background by a skill or a hook* (`slot.sh --keepalive &`, a `SessionStart`
     process): it can outlive the step and the session, which the issue puts out of scope.
   - *The refresh inside `tests/check.sh`*: that file is this repository's check only; a project's
     `verification.check` is its own command, so the plugin would not fix the slots of any project.
   - *A general runner* (`slot.sh --run -- <any command>`): the allow rule for `slot.sh` would then run any command
     without a prompt. `--run-check` runs only the configured check of the base branch.
   - *The check in the background and the loop in the foreground*: a background command ignores SIGINT in a
     non-interactive bash (facts), so Ctrl+C would no longer stop the check.
   The quick check stays `cd <absolute slot path> && <verification.check> --quick`: it is short, has its own allow
   rule, and needs no refresh.

2. **The refresher and how it stops.** Before it starts the check, `--run-check` starts one subshell, the refresher,
   with `&`, and sets an `EXIT` trap. The refresher loops: `sleep 1`, then the stop tests, then a refresh when one is
   due. It stops (exits without writing) at the first tick on which any of these holds:
   1. the `slot.sh` process is gone: `kill -0 $$` fails (in the subshell `$$` is the parent's id);
   2. the process that started `slot.sh` is gone: `kill -0 $PPID` fails, tested only when `$PPID` was greater than 1
      at the start (in Git Bash a parent that is a native Windows process shows as 1, and that test is then off);
   3. the cap: `limits.minutesPerIssue` minutes (a whole number from 1 to 1440, else 180, the schema default; no note)
      have passed since `--run-check` started, that is the clock is at least `start + minutesPerIssue * 60`. No step
      of a run may last longer than the run's own limit, so a hung check in a session that crashed stops looking alive
      at the latest then. The cap is an addition of this spec, not asked for by the issue; it serves criterion 2
      ("nothing keeps a dead slot alive") in the one case the two process tests cannot see, and the maintainer may
      drop it (Left 3).
   The stop tests come before the refresh on each tick, so a refresh that falls due on the tick on which the cap is
   reached is not written. The cap and the due time of decision 3 read one clock, `ledger_clock` of
   `scripts/lib/ledger.sh` (seconds since the epoch; `NIGHTMILL_CLOCK_FILE` when it is set, read again at every
   tick, else `date +%s`), read once at the start and once per tick; its note on an unusable clock file is not
   printed in this mode (decision 5).
   When the check ends, the `EXIT` trap sends TERM to the refresher, waits for it and removes its temporary file if
   one is left, then `slot.sh` exits with the check's code. INT and TERM sent to `slot.sh` are trapped as the take
   traps them (iteration 36): the same cleanup, exit 130 or 143; a signal sent with `kill` to `slot.sh` alone waits
   for the running check, as the take's does. Killed with KILL, `slot.sh` runs no trap, and the refresher stops at its
   next tick by test 1. So nothing refreshes a slot more than 1 s after the command that runs its check is gone, and
   no process of this change survives it by more than that. The ids are the shell's own (`$$`, `$PPID`, `$!`), tested
   with the builtin `kill -0`, which works the same in bash on Linux and macOS (no `/proc` there) and in Git Bash (MSYS
   ids); `pid_alive`, which tests Windows ids of claims, is not used. Tick: 1 s, a number in the script, no key.

3. **When a refresh is due and what it may touch.** At the start, `--run-check` reads the marker once and keeps its
   `branch` and `since`. A refresh is due when the clock (`ledger_clock`, decision 2) has moved at least `reportRefreshMinutes * 60` seconds since
   the start or since the last refresh written. A due refresh re-reads the marker and writes only when all hold: the
   marker exists, is a JSON object, is not a take's claim (`state` absent), has the same `branch` and `since` as at the
   start, and its `reported` is a stamp `YYYY-MM-DDTHH:MM:SS`. Otherwise it writes nothing on that tick and tries at the
   next due time. So a refresh never brings back a released slot, never touches a slot taken again for another task,
   never creates a report where none was made (an `unknown` slot stays unknown), and never changes a claim.
   A missing marker, a claim or an unreadable marker at the start does not stop the check: it runs, unrefreshed.

4. **What a refresh writes.** `json_marker_report` with the marker's own `slot`, `branch`, `since`, `skill`, `role`
   and `step` and a new `reported`, to `slot-N.refresh.<refresher id>.tmp`, then one `mv -f` over the marker. A failed
   move (on Windows a reader holding the marker open, iteration 35) is not retried: the temporary file is removed, and
   the next tick on which a refresh is due tries again (the next tick, since the last written refresh is unchanged).
   The new `reported` is `date +%Y-%m-%dT%H:%M:%S`, the form `--report` writes; with `NIGHTMILL_CLOCK_FILE` set it is
   `ledger_stamp <clock>` without its `Z` (the test's clock, read as `NIGHTMILL_NOW` reads it). A refresh appends no
   line to `ledger.tsv`, so the stage times of `stages.sh` and the history do not change.

5. **Nothing of its own on the output.** `--run-check` prints nothing on standard output or error besides the
   check's: no line per refresh, no note on an unusable key (decision 6), and the note `base_cfg_note` of the
   configuration is not printed in this mode. The first and the last line stay the check's (facts). Errors before the
   check starts print one line on standard error and exit 1, and the check does not run: a slot number that is not 1
   or more (`usage`), `--run-check` with another mode (`usage`), `slot N has no worktree (<path>)` when
   `<root>/slot-N` is not a directory, and `verification.check is not set` when it is absent or empty.

6. **The key.** `worktrees.reportRefreshMinutes`: `{ "type": "integer", "minimum": 1, "default": 5, "description":
   "Minutes between the refreshes of a busy slot's report time while slot.sh --run-check runs the check in it, so the
   agent shows running for as long as the check runs. Keep it below stalledAfterMinutes." }`. The validator rejects
   a value that is not a whole number of at least 1 (0, 1.5, `"5"`, `-1`) from the schema alone; `validate-config.sh`
   and `lib/validate.awk` do not change. `slot.sh` reads it as `stalled_after` reads its key: absent or `null` gives 5,
   a whole number from 1 to 999999 is used, any other value gives 5 (silently in `--run-check`, decision 5). A value
   at or above `stalledAfterMinutes` is accepted; the slot then shows stalled between refreshes, which the README
   says. Default 5: six refreshes fit in the default threshold of 30, so one or two failed moves never show stalled.
   The example config gets `"reportRefreshMinutes": 5` after `"stalledAfterMinutes": 30`.

7. **One rule for the agent state: `slot.sh --status --porcelain`.** The running/stalled/unknown rule stays where it
   is and is not copied. `status.sh` (and so `/status`, its `--porcelain` and `--json`), the dashboard page (through
   `status.sh --porcelain`, or `slot.sh --status --porcelain` when that fails) and the slots pane (`panel.sh`) only
   pass its `agent` field on. A refreshed marker is an ordinary report to that rule, so the views agree because they
   read one computed field.

8. **One rule for the stale flags: `lib/status.awk`.** In the Slots section, `stale: busy, no open PR` is raised
   when `k < 0` (no pull request for the branch), `sinceage > grace` (7200 s, unchanged) and the slot's agent field is
   not `running` (so `stalled` or `unknown`). The merged, closed and `since unreadable` flags and their order do not
   change, and they are raised whatever the agent state. The dashboard shows this cell; the pane shows no flag.

9. **The skills.** In a slot the full check is written
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n>` and the affected check
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --affected`, with `<n>` the slot number of the
   take, at every place listed in the facts (`check`, `next`, `fix`, including the prompts of the implementer and the
   fixer). The quick check and every check outside a slot keep their form. The reporting table of `next` and `fix` is
   unchanged: the `check` report before each run of the check is still made, and the refresh keeps it fresh.
   `tests/lint.sh` requires the new full form in `next` and `fix` beside the quick form it already finds.

10. **The README.** "What a slot's agent is doing" says: **running** while the last report, or its refresh during
    the check, is at most `stalledAfterMinutes` old; **stalled** after that (the session ended, crashed or was
    abandoned, or a step other than the check runs long, such as a long code review or implementation between two
    reports); **unknown** without a report; the refresh of `--run-check` every `reportRefreshMinutes`, what stops it
    (decision 2) and that it leaves no process behind; and **stale: busy, no open PR** for a busy slot whose agent is
    stalled or unknown and that has no pull request 2 hours after its take. The sentence "a step longer than the
    threshold (a long code review or check) shows stalled while it runs" becomes "... (a long code review) ...". The
    `worktrees` row of the configuration table names `reportRefreshMinutes` (default 5); the `scripts/slot.sh` row
    names `--run-check`; the permissions part says that the full and the affected check in a slot are written through
    `slot.sh --run-check` and so fall under the slot script's rule (Left 2). The dashboard legend
    (`lib/dashboard.awk`) drops "or one step runs long" for "or a step other than the check runs long" and says the
    no-PR flag needs an agent that is not running.

11. **"Both shells" is read as bash only.** The issue asks for the same behaviour "in PowerShell and in bash, with a
    smoke step in both" and ticks the invariant **Both shells**. Since decision record 0004 (accepted, #361) and
    iteration 68 the project has no PowerShell script and adds none, and the invariant in `.claude/nightmill.json` is
    **Bash only**. This spec reads the criterion as: the behaviour in bash on Linux and macOS and in Git Bash on
    Windows, with the smoke steps in `tests/smoke-*.sh`, run in CI in the Ubuntu job and the Git Bash parts. Left 1.

12. **What this replaces of earlier rules, and what stays.** Every other rule of iterations 23, 44 and 46 stays as
    it is.
    - *Iteration 23, decision 8* (`docs/specs/iteration-23-slot-reports.md`, "A long step shows as stalled; there is
      no heartbeat"), and its Not done line "No heartbeat between reports (no hook, no timer)". **Replaced:** the
      sentence "No hook, timer or background process reports between steps" and the example "a slow check", for the
      full and the affected check in a slot run through `slot.sh --run-check`: its refresher (decisions 2 to 4) is a
      background process that rewrites `reported` between two reports while that command runs. **Stays:** no hook
      and no timer outside that command; every other step (the code review, whose agent cannot run a script, the
      implementation between two reports, the room wait, the quick check, a check outside a slot) shows `stalled`
      while it runs longer than the threshold, as accepted there; `stalled` still means "no report for a while, look
      at it", never stopped or freed; a project with long steps still raises `worktrees.stalledAfterMinutes`; the
      refresh is not a report (no ledger line, decision 4), so liveness is still the age of `reported`.
    - *Iteration 44, Risks*, "A run that is alive but shows `stalled`" (a long check or review shows `stalled`, so
      `/next N` could join a live run). **Replaced:** "a long check" no longer belongs to it when the check runs
      through `--run-check`; such a slot shows `running`, and `/next N` refuses it as a running slot. **Stays:** the
      risk for a long review and every other long step, its limits (only a run named by number, the resume line, the
      `resumed` report, the failed second take), and the resume rules of iteration 44 unchanged.
    - *Iteration 46, decisions 4 and 9* (a `watch-checks` report before each watch call, the call limit of
      `stalledAfterMinutes` minus 30 s, so a watching slot never shows `stalled`). **Replaced:** nothing. The watch
      calls `gh pr checks`, not the project's check, and does not run through `--run-check`; its reports and its call
      limit stay the way the watch keeps itself `running`. The rule they rest on (a step longer than the threshold
      without a report shows `stalled`) still holds for the watch.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | While a long step runs (at least the check), the report time is refreshed at a regular interval, so the slot reads as running | Decisions 1, 3, 4, 9, 12 |
| 2 | The refreshing stops when the step ends, the session ends and the process is killed; a slot whose agent is gone shows stalled after the threshold; nothing keeps a dead slot alive | Decisions 2, 3 |
| 3 | `stale: busy, no open PR` is not raised for a running agent; raised when stalled or unknown with no PR after the grace period | Decision 8 |
| 4 | The flags for a merged or a closed PR are unchanged | Decision 8 |
| 5 | `/status`, the dashboard, the terminal view and the slot status use the same rule | Decisions 7, 8 |
| 6 | The interval is a config key with a default; the validator rejects a value that is not a whole number of at least 1; unset gives the default | Decision 6 |
| 7 | A marker of the previous version, or one never refreshed, reads as before | Decisions 3, 4; Story trigger and manual check |
| 8 | Same behaviour in PowerShell and bash, a smoke step in both with markers and a clock from a fixture | Decision 11 (bash only); Tests |
| 9 | The README describes running, stalled and stale with the refresh, and the key | Decision 10 |

## Tests

Iteration 73, decision 1: the tests check behaviour (exit codes, marker contents, porcelain fields, flags) and the
config key and the command form (kinds (a) and (b)), never wording. Markers and the clock come from the tests:
`NIGHTMILL_CLOCK_FILE` moves the refresher's clock, `NIGHTMILL_NOW` fixes the clock of `--status` and `status.sh`, and
the fake check is a script of the test named by `verification.check` in its config. The scenarios run with `TZ=UTC`.
The only waits are the refresher's 1-s ticks and polls of at most 50 × 0.1 s for a marker to change; no step sleeps
longer than 1.5 s at once.

- Criterion 1: `smoke-slot.sh`, "run-check refreshes": config `reportRefreshMinutes: 1`, a reported marker at B, the
  clock file at B. The fake check sets the clock to B+60, polls until the marker's `reported` is the stamp of B+60,
  sets B+120, polls for B+120, then exits 3. Asserts: exit code 3; the fake check's output is the whole output (no
  extra line on either stream); `skill`, `role`, `step`, `branch`, `since` unchanged, the keys and their order equal to
  a `--report` marker; `ledger.tsv` has no new line; `--status --porcelain` with `NIGHTMILL_NOW=B+120+1800` shows
  `running`. `--affected` reaches the fake check as its argument.
- Criterion 2: `smoke-slot.sh`, "run-check stops": (a) after the run above, the clock set to B+600 and 1.5 s of wait:
  the marker is unchanged, and `--status --porcelain` with `NIGHTMILL_NOW=B+120+1801` shows `stalled`; no
  `slot-1.refresh.*.tmp` is left. (b) a fake check that waits on a gate file: after the first refresh, `kill -KILL` of
  `slot.sh`; the clock moved by 600 s, 1.5 s of wait: the marker is unchanged; then the gate is opened and the fake
  check ends. (c) the same with `kill -KILL` of the shell that started `slot.sh` (test 2 of decision 2). (d) the cap:
  `limits.minutesPerIssue: 1`, the clock moved past B+60: no refresh after it. (e) a released slot (marker removed), a
  re-taken slot (other `since`), a claim and a marker without `reported`: the check runs and its code is returned, the
  marker is not created or changed. (f) the refusals of decision 5 with exit 1 and the check not run.
- Criterion 3: `smoke-status.sh` with a new fixture scenario under `tests/fixtures/status/`: three busy slots, no pull
  request, since older than 2 h, agents running, stalled and unknown: no flag, `stale: busy, no open PR`, `stale:
  busy, no open PR`. In the text, `--porcelain` and `--json` forms.
- Criterion 4: the same scenario with a running slot whose PR is merged and one whose PR is closed: the merged and
  closed flags; the existing scenarios a to e keep their expected files unchanged.
- Criterion 5: the same agent field is asserted in `slot.sh --status --porcelain` and in the slot record of
  `status.sh --porcelain` for the new scenario. `smoke-dashboard.sh` and `smoke-panel.sh` already assert that the page
  and the pane carry the cells they read; only the legend changes in `expected.html`.
- Criterion 6: `smoke-validate.sh`: `worktrees.reportRefreshMinutes` 1 and 5 accepted; 0, -1, 1.5 and `"5"` an
  error naming the key; absent accepted. `smoke-slot.sh`: with the key absent and with `0`, a refresh is due after 300
  s of clock (no refresh at 299 s), with no line on standard error.
- Criterion 7: `smoke-slot.sh`: the existing `--report` and `--status` steps unchanged; a marker in the previous
  version's text (written by the test as a file) reads the same agent before and after this change. `smoke-status.sh`:
  scenarios a to e unchanged.
- Criterion 8: the steps above, in bash, in the existing check steps (decision 11).
- Criterion 9: `tests/lint.sh` finds the new command form in `next` and `fix` (decision 9). The README row names
  `reportRefreshMinutes` (kind (a)); the rest of the README text is read by the manual check and the review.
- **The manual check** (the issue's): in a project with slots and `stalledAfterMinutes: 1`, `reportRefreshMinutes: 1`
  (in a throwaway checkout, `claude --plugin-dir <this checkout>`), let `/nightmill:next` reach a check that runs
  longer than 3 minutes, watch `/nightmill:status` and the dashboard page show `running` with no stale flag, then kill
  the session (close the terminal) and confirm that within 1 minute and 1 s no refresh follows, the slot shows
  `stalled` after the threshold, and `ps` shows no `slot.sh` process.
- **Check steps and the budget.** No new check step: the scenarios go into existing smoke files, so no `New check
  steps:` line. Expected added time: about 10 s in `smoke-slot.sh` (ticks and polls), under 1 s each in
  `smoke-status.sh` and `smoke-validate.sh`. Against `checkBudgetSeconds` 300 (last full check 229 s) and
  `stepBudgetSeconds` 120: `smoke-slot.sh` runs first and alone in parallel with the others, and the pull request
  states its time before and after.

## Files touched

- `scripts/slot.sh`: `--run-check` with `--slot` and `--affected` (decisions 1 to 5), the usage line and the header.
- `scripts/lib/status.awk`: the agent condition of `stale: busy, no open PR` (decision 8).
- `scripts/lib/dashboard.awk`: two legend lines (decision 10).
- `schema/nightmill.schema.json`: `worktrees.reportRefreshMinutes` (decision 6).
- `templates/nightmill.example.json`: `"reportRefreshMinutes": 5`.
- `README.md`: decision 10.
- `skills/check/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`: the slot form of the full and affected
  check (decision 9).
- `tests/lint.sh`: the new form required in `next` and `fix`.
- `tests/smoke-slot.sh`, `tests/smoke-status.sh`, `tests/smoke-validate.sh`, a new `tests/fixtures/status/f/`,
  `tests/fixtures/dashboard/run-stall-old-free/expected.html` (the legend): Tests.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 78 (#193): a slot whose check runs stays running: slot.sh --run-check runs verification.check in the
  slot and refreshes the report time every worktrees.reportRefreshMinutes (new key, default 5) until the check ends,
  slot.sh is killed or its shell is gone; /next, /fix and /nightmill:check run the full and the affected check in a
  slot through it, and stale: busy, no open PR is no longer raised while the slot's agent is running.`

## Risks

- **A report lost to a refresh.** A `--report` that lands between a refresh's read and its move is overwritten by the
  older step. Only the slot's own agent reports, and it waits for the check while the refresh runs, so the window is
  a report from another process during a check; the next report repairs it.
- **A crashed session with a hung check** keeps its slot running until the check ends or the cap (`minutesPerIssue`,
  180 by default, 1440 here) passes. The refresh never outlives `slot.sh` by more than 1 s.
- **The full check no longer prompts in a slot.** The full and the affected check run in a slot through
  `slot.sh --run-check` fall under the existing allow rule `Bash(bash "<P>/scripts/slot.sh" *)` and no longer ask
  for permission, where today only the quick check has a rule. What runs is the project's `verification.check` read
  from the base branch, the same code the quick check already runs unprompted, so no new kind of command runs
  unprompted; a maintainer who wants the prompt back has no setting for it in this iteration (Left 2).
- **Prompts.** A skill that writes the new form in another spelling gets no rule match and prompts; the lint holds
  the form in `next` and `fix`. A project's existing rule for `cd <slot> && <check>` is no longer used for the full
  check; nothing breaks.
- **Git Bash.** Forks are slow there; the refresher forks one `sleep` a second and one `awk` per refresh. A parent
  that is a native process disables test 2 of decision 2; tests 1 and 3 still hold.

## Size estimate

M: about 300 changed lines: `slot.sh` about 80, `status.awk` and `dashboard.awk` 4, schema and example 2, README
about 25, the three skills about 14, lint 2, `smoke-slot.sh` about 120, `smoke-status.sh` and its fixture about 40,
`smoke-validate.sh` about 10, `expected.html` 2, CHANGELOG 4.

## Not done

- No refresh during other long steps (the code review, the implementation between two reports, the room wait): they
  show stalled after the threshold as today, and the README says so.
- No refresh for the quick check, a check outside a slot, or `/spec` (it takes no slot).
- No automatic stop, restart or freeing of a slot, and no judgment of progress; a flag only warns.
- The thresholds' defaults (30 minutes, 2 hours) and the merged, closed and `since unreadable` flags do not change.
- No PowerShell file, no change to `hooks/panel.tsx`, `scripts/panel.sh`, `scripts/dashboard.sh`, `scripts/status.sh`
  or `/nightmill:init`'s rules.
- No retries of the refresh's move (iteration 35's retries stay the take's).

## Left

1. **Both shells.** The issue's criterion 8 and its ticked invariant ask for PowerShell and bash. Decision 0004 and
   iteration 68 removed PowerShell; this spec reads the criterion as bash only, with the smoke steps in
   `tests/smoke-*.sh` (decision 11). The maintainer confirms that reading at approval.
2. **The full check without a prompt.** Through `slot.sh --run-check`, the full and the affected check in a slot fall
   under the existing allow rule for `slot.sh`, where today only the quick check has a rule. They run the same
   project code as the quick check, read from the base branch, so no new kind of command runs; the maintainer
   confirms or asks for `--run-check` to be kept out of the rule (then it prompts).
3. **The cap by `limits.minutesPerIssue`** (decision 2, test 3) is not asked for by the issue; it bounds the one case
   in which the two process tests cannot see a crashed session. The maintainer may drop it.
4. **The design of the refresher as a subshell** that exits within 1 s of its parent, instead of a loop with the
   check in the background, follows from SIGINT being ignored by background commands (decision 1). The issue rejects
   only a process that outlives its step; the maintainer confirms that one second is within that.
