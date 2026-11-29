# Iteration 84: the per-issue time limit counts working time, and can be set up to one week

Status: delivered in iteration 84 (PR #433)

Story #349, epic #47 (unattended runs). Iteration 53 (#165) made `limits.minutesPerIssue` count the wall-clock minutes
from the later of the slot's take and the driver's step start, with a range of 1 to 1440 (its decision 6.1 and its
key table). Bug #322 showed that rule breaching on time spent stopped. After this iteration the gate counts the
**working minutes**: the same span less every period that starts when the slot reports `stopped`, `handed-over` or
`done` and ends at the slot's next line in the slot ledger (decisions 1 and 2). The range becomes 1 to 10080
(decision 3), in the gate and in the two other scripts that read the key (decision 4). The breach text, the exit
codes, the default 180, the slot marker and the ledger format do not change. This replaces the counting rule of
iteration 53 decision 6.1 and the range 1 to 1440 that iteration 53 (key table), iteration 78 (decision 2, the cap)
and iteration 81 (rule 4) give the key; nothing else of those specs changes. Changes `scripts/gate.sh`,
`scripts/slot.sh`, `scripts/strays.sh`, `schema/nightmill.schema.json`, `README.md`, `skills/workflow/SKILL.md`,
`tests/smoke-gate.sh`, `tests/smoke-slot.sh`, `tests/smoke-strays.sh`, `tests/smoke-validate.sh`,
`tests/test-limits-docs.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- **Not a story trigger.** The three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no. No status is set, and none changes. A breach still sets
    no status (iteration 53 decision 9).
  - *A new, renamed or removed config key*: no. `limits.minutesPerIssue` keeps its name, its place, its type
    (integer), its minimum (1) and its default (180). Only its maximum goes up (1440 to 10080) and what it counts
    gets narrower. I count a wider range of an existing key as neither a new key nor a rename: every file valid today
    stays valid and means the same thing, and no project has to edit its config. The key table rule of
    `.claude/CLAUDE.md` still applies to the change: the schema entry, the example and the README row are updated
    (the example's value, 180, stays).
  - *A change to the slot marker format*: no. The marker is neither written nor read in a new way. The ledger
    `<worktrees.root>/.slots/ledger.tsv` gets no new line kind and no new field: the gate only reads the `take`,
    `step` and `free` lines that slot.sh writes today.
- **Compatible.** The marker and the ledger are unchanged, and every config value valid in the previous version
  (1 to 1440) is still valid. What a value above 1440 does to the previous version is under Risks.
- **The manual check applies.** `skills/workflow/SKILL.md` changes (`verification.manualCheckPaths`: `skills`). Its
  step: in a project on this checkout (`claude --plugin-dir <this checkout>`), set `"limits": { "minutesPerIssue": 10 }`
  on the base branch, start `/next <n>` on a large Approved story, and close the session after its first report.
  Note the claim stamp C (field 9) of the slot's take line. At once append a `stopped` line for that slot, stamped
  now (T1); W = T1 - C must be under 5 minutes, else start over. Wait 15 minutes, then run `/next <n>` again: it
  reports `resumed` at T2 (T2 - T1 ≥ 15 minutes), which ends the idle period. Its first gate call, within a minute
  of T2, prints `gate: go`: the working minutes are W + (now - T2) < 5 + 1 < 10, while the wall-clock minutes
  (now - C ≥ 15 + W) would have breached. Keep that session working: its first gate call after T2 + (10 - W)
  minutes has W + (now - T2) ≥ 10 working minutes and stops it with
  `gate: limit: #<n> has been worked on for <m> minutes in this run; the limit is 10 (limits.minutesPerIssue)`,
  where m ≥ 10 and m is below the wall-clock minutes now - C by at least the 15 idle ones. (A session that reports
  `stopped`, `handed-over` or `done` before that call: start over on a larger story.)
- **Shells and smoke steps.** Bash only (decision record 0004): no PowerShell file is added. The changed scripts
  `scripts/gate.sh`, `scripts/slot.sh` and `scripts/strays.sh` each get smoke steps (Tests), in `tests/smoke-gate.sh`,
  `tests/smoke-slot.sh` and `tests/smoke-strays.sh`. These run in bash on Linux and macOS and in Git Bash on Windows,
  in CI too.

## Facts this rests on

Read on `07f91c5` (branch `spec/84-time-limit-working-time`, equal to `main`) on 2026-11-29.

- **The gate today** (`scripts/gate.sh`, step 6): the start S is the later of the claim stamp (field 9) of the last
  `take` line of slot `--slot` and `NIGHTMILL_RUN_STARTED`. Elapsed minutes are `(now - S) / 60`, rounded down. When
  they reach `limits.minutesPerIssue` the gate exits 3 with
  `gate: limit: #<n> has been worked on for <m> minutes in this run; the limit is <l> (limits.minutesPerIssue)`.
  The key is read by `whole minutesPerIssue 1 1440 180`. A bad value gives exit 2 with
  `gate: cannot check: limits.minutesPerIssue must be a whole number from 1 to 1440, got <v>`. "Now" comes from
  `ledger_clock` (`NIGHTMILL_CLOCK_FILE` in the tests).
- **The ledger lines of a slot** (`scripts/slot.sh`, `record`): `take`, `step` and `free`. Each has the kind in
  field 1, the stamp `YYYY-MM-DDTHH:MM:SSZ` in field 2, the slot in field 3 and the branch in field 4. A `step` line has
  the reported step name in field 5. A `take` line has the claim's stamp in field 9. Every `--report <step>` appends a
  `step` line. The `run` lines of the driver have no slot in field 3.
- **The reports after which a run ends and the slot waits**: `stopped` (a gate stop, including a pause, exit 1 or 4;
  a breach; a round that does not finish; the stops of `/next` and `/fix`; workflow skill, "The pause and the
  limits"), `handed-over` (a hand-over to the maintainer, the label `blocked`) and `done` (the slot waits for its
  merge after its last step; workflow skill, the agent state). No skill reports a step named `paused`: a paused run
  reports `stopped`.
- **Other readers of the key**: `scripts/slot.sh --run-check`, which caps its refresher at
  `whole_key limits.minutesPerIssue 1 1440 180` minutes of wall clock (iteration 78), and `scripts/strays.sh`, whose
  rule 4 `too-long` takes 1 to 1440 and otherwise 180 (iteration 81). `scripts/drive.sh` does not read it.
- **The validator** (`scripts/validate-config.sh`, `lib/validate.awk`) checks `minimum` and ignores `maximum`
  (iteration 53; `tests/lint.sh`, "schema keywords are supported"). So it already accepts a value above 1440, and it
  needs no change.
- **The docs contracts**: `tests/test-limits-docs.sh` part K pins `limits.minutesPerIssue` as integer, minimum 1,
  maximum 1440, default 180, and the README row as `` `minutesPerIssue`, default 180 ``.

## Decisions

1. **What counts as stopped or paused.** A step line of the slot whose field 5 is exactly `stopped`, `handed-over`
   or `done` opens an **idle period**. Any other step name (for example `resumed`, `check-fix-1`, `slot-taken`) opens
   nothing. These three names are the reports after which the run ends and the slot waits for the maintainer or for
   its merge (Facts). A pause has no step name of its own, so it is covered as `stopped`.
2. **The working minutes.** After step 5 (the cost) of the gate, with `--issue` and a start S found as today:
   1. Read the slot ledger in file order. Use only the lines whose field 1 is `take`, `step` or `free`, whose
      field 3 is the `--slot` value and whose field 2 is a full stamp (the `isstamp` form of `lib/stages.awk`).
   2. An open idle period ends at the next such line of the slot. For a `take` line it ends at the take's claim
      (field 9, when it is a stamp, otherwise field 2). For a `step` or `free` line it ends at field 2. A step line of
      decision 1 then opens a new period at its own field 2.
   3. A period still open after the last line ends at now (the same `ledger_clock` reading as the elapsed time).
   4. Each period is clipped to [S, now]: its length is `max(0, min(end, now) - max(begin, S))`. A line stamped
      earlier than the one before it gives a length of 0, never a negative one.
   5. The working minutes are `(now - S - idle) / 60`, rounded down, and never below 0, where idle is the sum of the
      clipped lengths.
   6. Without `--slot`, or without a ledger, idle is 0. A driver step without a slot is therefore timed as today, from
      `NIGHTMILL_RUN_STARTED`.

   The gate compares the working minutes with the limit exactly as it compares the elapsed minutes today (≥ the
   limit: exit 3). The breach line, the line `gate: minutes per issue not measured (no slot and no driver run)` and
   the order of the checks stay word for word. The skills match the breach line by its key
   (`Stopped by a limit: ` and `limits.minutesPerIssue`), and its "worked on" now says what it counts. The computation
   is one `LC_ALL=C awk` program in `scripts/gate.sh`. It carries a copy of the `epoch` function of `lib/stages.awk`,
   so no new library file is added. The gate prints no new line.
3. **The new range is 1 to 10080** (one week of minutes). The default stays 180. "Above one day" needs some value
   past 1440. With stopped time no longer counted, a week of working minutes on one issue is far beyond any run seen.
   A bound is kept so that a typo (for example `180000`) is still refused instead of taken as no limit (iteration 53
   decision 2). In the gate: `whole minutesPerIssue 1 10080 180`, and the bad-value line becomes
   `gate: cannot check: limits.minutesPerIssue must be a whole number from 1 to 10080, got <v>`. In the schema:
   `"maximum": 10080`.
4. **The other readers take the same range and keep their counting.** `scripts/slot.sh --run-check` reads
   `whole_key limits.minutesPerIssue 1 10080 180`. `scripts/strays.sh` takes a number matching `^[1-9][0-9]{0,4}$`
   and ≤ 10080, and otherwise 180. Without this, a project that sets 2000 would have its refresher cut at 180
   minutes and its processes listed `too-long` after 180 minutes, while the gate allows 2000. Both still count wall
   clock (the age of one check, the age of one process), which is what they bound. Their texts and their default
   (180) stay.
5. **The validator does not change.** It ignores `maximum` (Facts), so it already accepts any whole number from 1.
   Criterion 2 is covered by a smoke step that pins this, and the gate keeps checking the upper end, as iteration 53
   and `tests/lint.sh` say.
6. **The text of what counts.** These texts replace the old ones:
   - Schema description of `limits.minutesPerIssue`: `The most working minutes one run spends on one issue, from the
     later of its slot's take and the start of the driver's step. The time from the slot's report of stopped,
     handed-over or done to its next line in the slot ledger (or to now) does not count, so a stopped or paused slot
     that waits for the maintainer or for its merge does not use the limit; the time of every other step, a check
     included, does. Checked at every gate call (a whole number from 1 to 10080, one week; another value stops the
     gate with exit 2). Read by scripts/gate.*; scripts/slot.sh --run-check and scripts/strays.sh use it as a bound of
     wall-clock minutes.`
   - README table row `limits`: `` minutes per issue (`minutesPerIssue`, default 180) `` becomes
     `` minutes per issue (`minutesPerIssue`, default 180, 1 to 10080: working minutes; the time after the slot reports `stopped`, `handed-over` or `done` until its next ledger line does not count) ``.
   - README "The limits" bullet: `(default 180: wall-clock minutes from the slot's take or the driver's step start)`
     becomes `(default 180, 1 to 10080: the working minutes from the slot's take or the driver's step start; the time
     after the slot reports stopped, handed-over or done until its next ledger line does not count)`.
   - Workflow skill, "What each limit counts": `` `limits.minutesPerIssue` the wall-clock minutes from the later of
     the slot's take and the driver's step start (`NIGHTMILL_RUN_STARTED`) `` becomes
     `` `limits.minutesPerIssue` the working minutes from the later of the slot's take and the driver's step start
     (`NIGHTMILL_RUN_STARTED`): the time after the slot reports `stopped`, `handed-over` or `done` until its next
     ledger line does not count, so a stopped or paused slot uses none of it ``.
   - `scripts/gate.sh` header: "its minutes in this run" becomes "its working minutes in this run (decision 2 of
     docs/specs/iteration-84-working-time-limit.md)".

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The time that counts against `limits.minutesPerIssue` leaves out the time a slot is stopped or paused | Decisions 1 and 2 |
| 2 | A project can set the limit above one day, and the validator and the gate accept it | Decisions 3, 4 and 5 |
| 3 | A value that is still invalid stops the gate with the reason, as today | Decision 3 (exit 2, the bad-value line with the new range) |
| 4 | The slot's marker format and every existing config value stay readable by the previous version | Story trigger and manual check ("Compatible"); Risks |
| 5 | The README table and the schema description say what counts and what does not | Decision 6 |

## Tests

Each smoke step appends its lines to the fixture ledger copy `$L` inside its case and calls `reset_ledger` after it.
`tests/fixtures/gate/ledger.tsv` itself stays as it is. Times are given as minutes after `T0`, the claim of slot 1.

- Criterion 1: `tests/smoke-gate.sh`, `== working time: a stopped period`. Append
  `step  <T0+60m>  1  feat/work  stopped` and `step  <T0+1560m>  1  feat/work  resumed`. At clock T0+1659m the gate
  `--issue 21 --slot 1` exits 0: 1659 wall-clock minutes, 159 working. At T0+1680m it exits 3 with
  `gate: limit: #21 has been worked on for 180 minutes in this run; the limit is 180 (limits.minutesPerIssue)`.
- Criterion 1: `== working time: an open stopped period`. For each of `stopped`, `handed-over` and `done`, append one
  step line of that name at T0+100m and nothing after it. At T0+3000m the gate exits 0 (100 working minutes). The
  same with a step named `check-fix-1` exits 3 (3000 minutes): only the three names open a period.
- Criterion 1: `== working time: another slot's stop`. A `stopped` line of slot 2 at T0+10m leaves slot 1 at 180
  working minutes at T0+180m: exit 3.
- Criterion 1: `== working time: the driver's start inside a stop`. Append `stopped` at T0+60m and `resumed` at
  T0+1000m, and set `NIGHTMILL_RUN_STARTED` to T0+500m. At T0+1179m the gate exits 0 (179 working minutes, the period
  clipped at S). At T0+1180m it exits 3.
- Criterion 1: the existing `== minutes` (179 gives exit 0, 180 gives exit 3) and `== run started later` cases pass
  unchanged. With no idle step, the working minutes are the elapsed minutes.
- Criterion 2: `== a limit above one day`. With `"minutesPerIssue": 2000`, the gate `--issue 21 --slot 1` exits 0 at
  T0+1999m and exits 3 at T0+2000m with `... worked on for 2000 minutes in this run; the limit is 2000
  (limits.minutesPerIssue)` (a long working period breaches). `"minutesPerIssue": 1441` and `10080` give exit 0 at
  T0+1m.
- Criterion 2: `tests/smoke-validate.sh`, `== limits.minutesPerIssue above one day`. A config with
  `"limits": { "minutesPerIssue": 5000 }` gives exit 0 and no finding for `limits.minutesPerIssue`. With `0` it gives
  exit 1 and the line `error: limits.minutesPerIssue: must be at least 1, got 0`.
- Criterion 2: `tests/smoke-slot.sh`, `--run-check` cap. A new case after (d): with `limits.minutesPerIssue` 1441 and
  the clock moved past B+200 minutes, a refresh is still written (the previous code read 1441 as 180 and wrote none).
- Criterion 2: `tests/smoke-strays.sh`, rule 4. `"minutesPerIssue": 2000` with a process 1500 min old is not listed.
  The same process is listed at 2001 min with `running longer than limits.minutesPerIssue (2000 min)`.
  `"minutesPerIssue": 10081` falls back to 180.
- Criterion 3: `tests/smoke-gate.sh`, `== bad value`. The lines for `0` and `2.5` now read
  `limits.minutesPerIssue must be a whole number from 1 to 10080, got 0` and `..., got 2.5`. The `1441` line becomes
  `10081` with `got 10081`, and `"60"` gives `got "60"`. Each exits 2 and calls no gh.
- Criterion 4: `tests/smoke-gate.sh` runs on the unchanged fixture ledger of the previous version. The existing
  `minutesPerIssue` cases 179 and 180 keep their results. The code review checks that the diff touches no marker
  writer (`json_marker_*`, `record`, the take's marker) and no ledger writer.
- Criterion 5: `tests/test-limits-docs.sh` part K. `check_key ... limits.minutesPerIssue integer 1 10080 180`. The
  schema description of `minutesPerIssue` contains each of these exact phrases of decision 6 (`grep -F` on the
  entry): `The most working minutes one run spends on one issue`, `The time from the slot's report of stopped,
  handed-over or done to its next line in the slot ledger (or to now) does not count`, `the time of every other
  step, a check included, does` and `a whole number from 1 to 10080`. The README row `| \`limits\` |` contains the
  exact text `` (`minutesPerIssue`, default 180, 1 to 10080: working minutes; the time after the slot reports
  `stopped`, `handed-over` or `done` until its next ledger line does not count) `` of decision 6. A text that drops
  or rewords one of these phrases fails the test. The README regex for `` `minutesPerIssue`, default 180 `` stays.
- Manual check: the steps under "Story trigger and manual check".

## Files touched

- `scripts/gate.sh`: decision 2 (the idle sum, an awk program over the ledger), decision 3 (the range 1 to 10080),
  the header.
- `scripts/slot.sh`: the `--run-check` cap reads 1 to 10080 (decision 4).
- `scripts/strays.sh`: rule 4 reads 1 to 10080 (decision 4).
- `schema/nightmill.schema.json`: `limits.minutesPerIssue` maximum 10080 and the description of decision 6.
- `README.md`: the `limits` row of the configuration table and the "The limits" bullet (decision 6).
- `skills/workflow/SKILL.md`: "What each limit counts" (decision 6).
- `tests/smoke-gate.sh`, `tests/smoke-slot.sh`, `tests/smoke-strays.sh`, `tests/smoke-validate.sh`,
  `tests/test-limits-docs.sh`: the steps under Tests.
- `templates/nightmill.example.json`: unchanged (180 stays).
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 84 (#349): limits.minutesPerIssue counts working time: the time after a slot reports stopped, handed-over or done until its next ledger line no longer counts, so a slot stopped or paused while it waits for the maintainer does not breach it; the key now takes 1 to 10080 minutes (one week; was 1440) in scripts/gate.sh, slot.sh --run-check and strays.sh. The default (180), the breach text, the slot marker and the ledger are unchanged.`

## Risks

- **A value above 1440 and the previous version.** A project that sets, say, 2000 and then runs a previous version
  of nightmill gets exit 2 from that gate (`must be a whole number from 1 to 1440, got 2000`) on every gated step.
  That gate fails closed: nothing runs unbounded, and the run stops with the reason. That version's slot.sh and
  strays.sh read the value as 180. Values from 1 to 1440 work in both versions, so the criterion ("every existing
  config value") holds. The CHANGELOG bullet names the new range so that a project pinning an older version knows.
- **A run that never reports a stop.** A session that crashes or is closed without reporting `stopped` leaves its
  time counted as working. That over-counts: a slot is stopped sooner, never later. It is the same failure as today.
- **A slot stuck at `done` that works again without a report.** Work after `done` that reports nothing until its
  next gate call is counted as idle up to that call. Every gated step reports first (`resumed` for row N1 of
  `/next`), so the gap is at most one step. The cost limit and the turn limits still bound it.
- **A ledger written by two processes at once.** Lines are read in file order, and clipping (decision 2.4) turns an
  out-of-order stamp into a zero length, never into a negative or extra idle time.
- **The gate's cost.** One more awk pass over the ledger per gate call, which is linear in its lines. The ledger is
  already read once for the cost and once for the claim.

## Size estimate

M. About 35 changed lines in `scripts/gate.sh`, 2 in `slot.sh`, 2 in `strays.sh`, 1 in the schema, 3 in the README,
2 in the workflow skill and 1 in the CHANGELOG. Tests: about 50 in `tests/smoke-gate.sh`, 10 in `smoke-slot.sh`, 8 in
`smoke-strays.sh`, 8 in `smoke-validate.sh` and 6 in `test-limits-docs.sh`. About 130 in all.

## Not done

- **Long checks still count.** The issue's context names long checks, but the criteria leave out only stopped or
  paused time. A check is a step of the run (decision 6 says so in the schema).
- **No new config key.** There is no switch back to wall clock and no list of idle step names in the config. The
  three names are the reports the skills already make.
- **No new report, marker key or ledger kind.** In particular there is no `paused` step name: a pause reports
  `stopped`, as today.
- **`slot.sh --run-check` and `strays.sh` keep wall clock.** Only their range changes.
- **The other limits** (`costPerIssueUsd`, `turnsPerRole`, `issuesPerRun`), `unattended.maxMinutes` (still 1 to
  1440) and the override of a breach are untouched (issue, Out of scope).
- **No change to the gate's output** on go, and no change to `/status`, the dashboard or `stages.sh`.
- **No PowerShell file** (decision record 0004).
