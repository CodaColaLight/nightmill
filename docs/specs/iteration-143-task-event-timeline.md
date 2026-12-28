# Iteration 143: Each task's steps, rounds and cost are recorded as events and shown as a timeline

Status: delivered in iteration 143 (PR #704)

The maintainer sees, per task, what happened when: every take of a slot, every reported step with its criterion and
round, every launch of a role with model, turns and time, and the cost of headless runs. The slots' record
(`<worktrees.root>/.slots/ledger.tsv`) already holds most of this. This iteration adds the criterion, the round and
the issue to a step's line, makes the skills report them, and adds a timeline per issue to the page of
`history.sh --html`.

## Story trigger and manual check

Story trigger: none. No status and no setter of a status changes, no config key is added, renamed or removed, and the
slot marker keeps its keys and its format: the new values go only into the record, which is not the marker.

**Ten earlier specs are each replaced in part**; the decision below named with each says what is replaced and what
stays:

- iteration 41 decision 2, the empty fields 8, 9 and 11 of a `step` line, and iteration 107 decision 11, that this
  story adds nothing to the formats of the record (decision 2);
- iteration 23 `--report` and "The skills", and iteration 79 decision 3 with its Not done, the flags of a report
  (decision 3);
- iteration 113 decisions 1 to 3 and 8, the flags of `step.sh`, its report call and its line of exit 0 (decision 4);
- iteration 80 decision 10, the report command of `/spec` (decision 5);
- iteration 99 decision 4, iteration 121 decisions 1, 3 and 5, and iteration 122 decision 3, the text and the list of the
  prompt tails (decision 6);
- iteration 54 decision 11, and iteration 107 decision 8 with its Not done, what the page of `--html` holds (decision 8).

Manual check: applies, because files under `skills/` change. In a real project, with
`claude --plugin-dir <this checkout>` and with slots, run `/next` on a small story with two criteria (steps 1 to 3),
`/spec` on a Ready story (step 4) and `/fix` on a bug that does not take the fast lane (step 5). Then:

1. `ledger.tsv` has `implement` and `tests` lines with the criterion in field 8, a `code-review` line with `0` in
   field 9 (when no fix round came before it), and the issue in field 11 of every new `step` line.
2. `bash scripts/history.sh --html <dir>` writes a page whose timeline shows that story's events in order.
3. `history.sh --from <t> --to <t>` and the same call with `--html <dir>`, around that story: the time per status, and
   the story's rounds and cost, are the same in the text and on the page.
4. `/spec`: every new `step` line of the run has the story's issue in field 11, the direct reports `slot-taken` and
   `done` included, and an empty field 8. The first `spec-review` line has `0` in field 9; `write-spec`, `slot-taken`,
   `pull-request` and `done` have it empty. If the run has a fix round, `fix-round-1` and the `spec-review` after it
   have `1`.
5. `/fix`, **with a fix round**: every new `step` line has the bug's issue in field 11 and an empty field 8. Before the
   round, `write-tests`, `fix` and the fixer's own lines (`test`, `code`, `check`, `commit`) have field 9 empty and
   a `code-review` has `0`. In round 1, `fix-round-1`, the fixer's own lines after it and the next `code-review` have `1`.
   A run in which no fixer was launched for a fix round does not pass this step: repeat it with another bug until one
   was.

## Facts this rests on

Measured or read on 2026-12-27 at `7cfa301`.

- A line of the record has 11 tab-separated fields. A `step` line uses 1 to 7 (kind, stamp, slot, branch, step,
  skill, role); 8 to 11 are written empty. In this project's record none of the 1207 `step` lines has a value there.
- No reader uses fields 8 to 11 of a `step` line: not `lib/history.awk`, `lib/stages.awk`, `lib/retro.awk`,
  `lib/strays.awk` or `gate.sh`. The companion stores the whole line as text (iteration 140).
- `gate.sh` already writes one `launch` line per launch of a role (iteration 107): stamp when it returned, driver
  step, slot, role, model, turns, tokens, duration, issue, and an empty cost. The harness gives no cost for a launch.
  Of the 368 `launch` lines here, 130 have turns and 129 have tokens and a duration.
- `drive.sh` writes one `run` line per headless run, with its cost, duration, turns and issues.
- `history.sh --html <dir>` already writes one static page for a window (`--from`, `--to` or `--run`): the time per
  status, and per issue the rounds and the cost, the same numbers as its text form.
- `slot.sh` accepts `--issue` and `--kind` only with `--take`, both together. `/next` and `/fix` pass them at the
  take, so their markers name the issue; `/spec` does not.
- The companion has no page. #525 ("A web page shows the dependencies, the queues and each task's state") is open and
  has no spec.

## Decisions

**1. The page is the page of `history.sh --html`.** It is the only page that shows the numbers criterion 4 names, it
has the window, and it needs neither the companion nor a server. The maintainer settled this on 2026-12-27 (comment on
#523): "the page" is the existing static history page, not the companion's web page of #525.

**2. Three fields of the `step` line get a value.** The line keeps 11 fields.

| field | value | form |
|---|---|---|
| 8 | the criterion or criteria in work | `^[1-9][0-9]{0,3}(,[1-9][0-9]{0,3})*$`, at most 40 characters, or empty |
| 9 | the round | `^(check-)?[0-9]{1,2}$`, or empty |
| 10 | not used | empty |
| 11 | the issue | `^[1-9][0-9]*$`, or empty |

A round `<k>` is fix round `k`, counted as the skills count against `review.maxFixRounds`: a relaunch after a dispute or
an undo is one too. `0` is before any fix round. `check-<k>` is round `k` of fixing a red check.

**This replaces** in iteration 41 decision 2 only the `step` column of fields 8 (`pr`), 9 (`from`) and 11 (`issues`),
which is "empty" there: in a `step` line they now hold the values above, or are empty. **Stays**: the 11 fields, fields 1
to 7 and 10 of a `step` line, every field of a `take` and a `free` line, and every other rule of that spec.

**This also replaces** in iteration 107 decision 11 only "#523 adds nothing to these formats to show them", and only for
the `step` line: its fields 8, 9 and 11 get the values above, because without them no line says which criterion or round
was in flight, which criterion 1 asks for. **Stays**: the `launch`, `run` and `tokens` lines, to which this story adds
nothing; and that a task's events are the record's lines of its issue in stamp order (decisions 8 and 9 say which lines).

**3. `slot.sh --report` takes `--issue <n>`, `--criterion <list>` and `--round <r>`**, each optional.

- The issue is that of `--issue`; without the flag the marker's, else empty.
- **Missing value:** a flag has no value when it is the last word, or when the next word starts with `--`. That next word
  is then read as a flag of its own: `--criterion --round 1` is a criterion without a value and the round `1`. Any other
  next word is the value, also an empty one or one that starts with a single `-`.
- **Not usable:** a value that is missing or not of the form above is recorded as empty, with one line on standard error:
  `report: <flag> is not usable; recorded without it`. An unusable `--issue` is empty too, not the marker's issue.
- **Given twice:** the first occurrence counts, with or without a value; later ones are read by the same rule and
  ignored, with one line per flag: `report: <flag> is given twice; the first one counts`.
- In all these cases the report is made and the exit code is 0. The lines are written only after a report that exits 0,
  in the order issue, criterion, round, for each flag "not usable" before "given twice". A refused report prints only
  its refusal, as today.
- Whether `--report` is there is decided after all words are read, so the order of the flags does not matter. Without
  `--report`, a missing, bad or repeated `--issue` stays the usage error it is today.
- `--kind` with `--report` stays refused. `--criterion` or `--round` without `--report` is a usage error.
- The marker and the lines printed on standard output do not change.

**This replaces** in iteration 79 decision 3 "`--report` gets no `--issue`" and, for `--issue` with `--report` only, the
refusals of `--issue` without `--kind`, with another mode, without a value, given twice, or not of its form; and in its
Not done "no `--issue` on `--report`". **Stays**: a report keeps the marker's pair as it is and never writes one from its own `--issue`, so a slot
whose marker has no pair still shows `unknown`; every rule of the take; and the refusal of `--kind` with `--report`.

**This also replaces** in iteration 23 only the forms of the report call (the table and the usage line of `--report`, and
the command of "The skills"), which get the three optional flags, and "prints nothing" on success, which now holds for
standard output only: the lines above may go to standard error. **Stays**: every refusal of that spec and its message,
and that a failed report never stops a run.

**4. `step.sh` passes them on.** It takes `--criterion` and `--round`, and hands them and its own `--issue` to
`slot.sh --report`.

- It reads the two flags by the rule "Missing value" of decision 3 and never checks their form.
- The call is `slot.sh --report <step> --slot <s> --skill <skill> --role <role> --issue <n>`, then every occurrence of
  the two flags in the order given: with its value as one word, or the bare flag when it has none. So `slot.sh` sees the
  same missing, bad or repeated flag and writes the notes; `step.sh` writes none of its own.
- When the report exits 0 and `slot.sh` wrote `report: ...` lines, each whole line is added, in their order, at the end
  of the one line `step.sh` prints, each after `; `.
- Its exit code stays what it is today. Without `--step` nothing is reported and the two flags are ignored.

**This replaces** in iteration 113 only:

- decision 1: the usage line, which gets `[--criterion <list>] [--round <r>]` after `--step <step>`, and "a flag without
  its value [...] is a usage error" and "Every flag at most once": one of these two without its value, or given twice,
  is no usage error, and the call runs;
- decision 2, part 3: the `slot.sh --report` call, which also gets `--issue <n>` and the two flags when given;
- decision 3: the line of exit 0, which gets one more part, last, after the status part: the text of the `report: ...`
  lines, only when there are any;
- decision 8: the form of the call in **The step call** of `skills/workflow/parallel.md`, which gets the two flags.

**Stays**: every other flag of `step.sh`, its own `--issue` included, without its value or given twice, and an
unknown word are usage errors (exit 2, nothing runs); the order and where it stops; exactly one line on standard output;
the part of a failed report; every other line and every exit code of that spec.

**5. What the skills report.** A step that belongs to no criterion or no round is reported without that flag.

| step | `--criterion` | `--round` |
|---|---|---|
| `implement` of a launch for one criterion or a group | the launch's criterion or list | none |
| `tests`, `code`, `check`, `commit` by the implementer in such a launch | the criterion in work; the group's list where the step covers the group | none |
| a relaunch of a criterion or a group after a dispute or an undo: the session's reports just before it (`fix-round-<k>`, `implement`) | the relaunch's criterion or list | `<k>`, the fix round the relaunch counts as |
| the implementer's own reports in such a relaunch | as in a first launch | the same `<k>` |
| `spec-review`, `code-review` | none | the number of fix rounds used before it, `0` when none |
| `fix-round-<k>` before any other launch; `dispute-<k>`, `test-finding-<k>` | none | `<k>` |
| `check-fix-<k>`, `check-review-<k>` | none | `check-<k>` |
| the implementer's or fixer's own reports in any other fix round | none | that round |
| the implementer's or fixer's own reports while fixing a red check | none | `check-<k>` |
| every other step | none | none |

`/fix` and `/spec` have no numbered criterion in work and never pass `--criterion`. Every direct
`slot.sh --report` call of `/spec` passes `--issue <n>`. Step names do not change, so the rounds that `history.sh`
counts from them do not change.

**This replaces** in iteration 80 decision 10 only the report command, which gets `--issue <n>` and, by the table,
`--round`. **Stays**: its table of steps, that the session makes every report, and that the writer's prompt gets no
report paragraph.

So a relaunch of a criterion passes both flags; the row of the relaunch wins over every other row that fits.

**6. The prompts carry it to the roles.** Each line below is the last line of its template, word for word. Without
a slot no prompt has it: the first three lines are dropped by their `{?slot}`, and `tail-round` is not added at all:

| template | its new last line |
|---|---|
| `tail-criterion` | ``{?slot}Add `--criterion {k}` to every report of this launch.`` |
| `tail-criteria` | ``{?slot}Add `--criterion <k>` to every report of this launch, `<k>` the number of the criterion you are working on; for a report that covers several of them, their numbers joined with `,`.`` |
| `tail-check-fix` | ``{?slot}Add `--round check-{k}` to every report of this launch.`` |
| `tail-round` (new, its only line) | ``Add `--round {round}` to every report of this launch.`` |

- **When:** only when there is a slot, the session adds `--tail tail-round` with the value `round` (`<k>`) to every
  implementer or fixer launch that is fix round `k`: of the code review, of the extra round, and every relaunch after a
  dispute or an undo. A check fix round takes `tail-check-fix` and never `tail-round`. The spec writer reports nothing itself and gets no such tail.
- **Without a slot** (`--slot none`) the session never adds `tail-round`: nothing is reported, so the role is not told its
  round. No tail renders empty, and the file still ends with one line feed (iteration 121 decision 6, which stays).
- **A relaunch of a criterion or a group** gets `tail-dispute-answered` or `tail-undone` as today, then `tail-criterion`
  or `tail-criteria`, then, with a slot, `tail-round`. Both added lines apply: each of its reports has both flags.
- **Order:** in `TAIL_ORDER` of `prompt.sh`, `tail-round` comes directly after `tail-criteria` and before
  `tail-lane-attempt`. The other tails keep their order (iteration 121 decision 1, iteration 122 decision 3).

**This replaces**, for the added lines and the new tail only:

- in iteration 122 decision 3, the text that `tail-criteria` "reads, word for word": it is that text followed by the
  line above. **Stays**: every other word of it, its values, facts and checks, its place right after `tail-criterion`,
  and that a call with both is a usage error;
- in iteration 99 decision 4, the paragraph of a criterion launch, which gets the line of `tail-criterion` at its end,
  and that fix rounds, check fix rounds and relaunches use the prompt "exactly as today": with a slot they get `tail-round`,
  or the line of `tail-check-fix`. **Stays**: every other word of the paragraph, and which launches get it;
- in iteration 121 decision 1, the list of templates, which gets `tail-round` at the place above; in decisions 1 and 3,
  that `tail-criterion` and `tail-check-fix` hold only the earlier text, which gets the lines above; in decision 5, the
  table of values, which gets `round` (`<k>`, the fix round) for `tail-round`. **Stays**: every other template, value and
  rule of that spec.

**7. Launches are not recorded a second time.** The `launch` line meets criterion 2 as it is. Its cost stays empty,
because the harness gives none; the cost shown is that of the headless runs. No `--cost` flag is added to `gate.sh`.

**8. The timeline.** The page gets `<h2>Timeline</h2>` after the slot table and before the notes. Below it is one
closed `<details>` per issue that has an event in the window, by issue number, with the summary
`#<n>: <k> events, <first stamp> to <last stamp> (<duration>)` and one table. Without any event there is
`<p>no event in the window</p>`.

| event | from | shown as |
|---|---|---|
| take | `take` | `slot <s> taken` |
| step | `step` | the step's name |
| launch | `launch` | `launch ended` (the stamp is when it returned) |
| headless run | `run` | `headless run <k>: <how it ended>` |
| freeing | `free` | `slot <s> released`, `reaped` or `abandoned`, with ` (PR #<p>)` when the line has one |

- **Columns**, in this order: at, after, event, skill, who, criterion, round, model, turns, took, tokens, cost. For every
  kind, "at" is field 2 as it stands in the line, and "after" is the time since the issue's previous event in the window,
  `-` for the first. The others come from these fields of the line (`f5` is field 5); `-` is always `-`:

  | column | `take` | `step` | `launch` | `run` | `free` |
  |---|---|---|---|---|---|
  | event | f3 | f5 | none | f4, f7 | f3, f5, f8 |
  | skill | - | f6 | - | - | - |
  | who | - | f7 | f5 | - | - |
  | criterion | - | f8 | - | - | - |
  | round | - | f9 | - | - | - |
  | model | - | - | f6 | - | - |
  | turns | - | - | f7 | f11 | - |
  | took | f10 minus f9 | - | f9, milliseconds | f9, milliseconds | - |
  | tokens | - | - | f8 | - | - |
  | cost | - | - | f11 | f10, shared (below) | - |

- **Formats:** "after", "took" and the duration of the summary (last stamp minus first) are printed by `dur` of
  `history.awk`, as in the slot table: `42s`, `1m05s`, `1h40m`, a negative time as `0s`. Milliseconds are first rounded
  to whole seconds, half up: `15342` is `15s`, `400` is `0s`. Turns and tokens are printed as they stand, without
  separators. A cost is `$` and two decimals, as in the issue table: `$1.25`.
- **No value:** an empty field is `-`. So is one that is not of its form: digits for slot, run number, PR, turns, tokens
  and milliseconds; a stamp for f9 and f10 of a `take` line (both are needed); a decimal number, with or without an
  exponent, for a cost. A bad PR number leaves ` (PR #<p>)` out. Fields 9 and 10 of a `free` line are the pull
  request's times, not those of the freeing, so its "took" is `-`.
- **Order:** by stamp; equal stamps in the order of the record.
- **Window:** an event is in it when its stamp is. With `--run <stamp>` the window is the run's, and only that run's
  `run` lines are shown.
- **Cost:** a run for several issues shows its cost divided equally among them, as the issue table does, so the
  `run` rows add up to the issue's cost there, but for the rounding of each row.
- Every text from the record passes through `clean` and `hesc`. The page keeps the rules of iteration 54: no script,
  no link, nothing loaded, one `<style>`.

**This replaces** in iteration 54 decision 11 only "the numbers of the text form and nothing else": the page also holds
the timeline and the note of decision 9; and in iteration 107 decision 8 and its Not done only that the `--html` page
does not change and shows no tokens: the timeline shows the tokens of a launch. **Stays**: every other rule of the
page, its tables and their numbers, and that no token table is added to it. The
text form, `--json`, `--compare` and the driver's summary do not change by a byte.

**9. Whose event it is.** A `launch` line names its issue in field 10, a `run` line in field 6, a `step` line in
field 11. A `step` line without an issue, and every `take` and `free` line, belongs to the issues of its take: all
issues in field 11 of the take's `step` and `free` lines and in field 10 of the `launch` lines with that slot while
the take is open. The whole record is read for this, not only the window. An event for which no issue is found is not
shown; one note counts them: `note: <k> events name no issue and are not in the timeline`, on the page only.
This is for the timeline only: the tables keep iteration 54 decision 3, by which a take belongs to the issues of its
`free` line.

## Criteria and rules

### 1. The skills report the criterion and the round in flight with each step they already report

Decisions 2 to 6. No step is added, removed or renamed.

### 2. Every launch of a role is recorded with its role, model, time, turns and cost where the harness gives them

Decision 7. The existing line and its tests stay. A value the harness did not give stays empty and is shown as `-`,
never as `0`.

### 3. The page shows a task's events in order, with the time between them

Decisions 1, 8 and 9.

### 4. The page shows, over a chosen window, the time per stage, the rounds per issue and the cost per issue that the history command prints

The page already has these tables, for the window of `--from`, `--to` or `--run`. They stay, above the timeline, with
the numbers of the text form for the same window. "Stage" is the board status, as in `history.sh`. The case
*page equals text* of `tests/smoke-history.sh` protects this, and step 3 of the manual check shows it on a real record.

### 5. A report of an older version, without the new fields, is still read

A `step` line with fields 8 to 11 empty is an ordinary event: criterion and round `-`, its issue from decision 9. A
value in field 8, 9 or 11 that is not of its form counts as empty. A malformed line is skipped and counted as today.
A report call without the new flags works as today. The previous version reads a record with the new values, because
it does not look at those fields.

### 6. Recording an event never makes a step fail

A bad, missing or repeated `--issue`, `--criterion` or `--round` in a report never changes an exit code; in `step.sh`
this holds for `--criterion` and `--round`, and its own `--issue` is checked as today (decisions 3 and 4). A
record that cannot be written gives the existing one line on standard error after the existing tries, and the report
still exits 0. The skills never stop on a `report:` note.

## Tests

Cases in existing tests only; no new test step, because the check is over its time budget.

- `tests/smoke-slot.sh`: a report with all three flags writes fields 8, 9 and 11; without `--issue` the marker's issue
  is written, and with no issue in the marker field 11 is empty; each bad value and each missing value gives the note,
  an empty field and exit 0, a missing one both as the last word and before another flag (`--criterion --round 1` writes
  field 8 empty and field 9 `1`); a flag given twice keeps the first, with its note; a refused report prints no
  note; `--kind` with a report, and `--criterion` without one, are refused; an unwritable record still exits 0; the marker's keys are the same seven as before. The pinned `step` lines get their issue.
- `tests/smoke-step.sh`: the flags and the issue reach the record; a bad value adds the note to the one line and keeps
  the exit code; `--criterion --round 1`, `--round` as the last word, and `--criterion` given twice are no usage errors
  and give the notes of `slot.sh`; two notes stand in order, each after `; `.
- `tests/smoke-gate.sh`: unchanged; its *launch* case covers criterion 2.
- `tests/smoke-history.sh`, with its fixtures: events of all five kinds in order with "after"; two events with one
  stamp; old lines without the new fields; a take whose issue is known only from its launch or its freeing; an event
  with no issue, counted; a run for two issues; `--run`; an empty window; a step name with `<` escaped; the page's
  forbidden words; one row of each kind with all twelve cells pinned, among them a `take` of 30 s (`30s`), a `launch` of
  `15342` ms (`15s`), a `launch` with empty fields 7 to 9 (`-`), a `run` of `4200000` ms (`1h10m`) and a `free` with a
  PR (took `-`). The text and JSON expectations stay as they are.
- `tests/smoke-history.sh`, case *page equals text* (criterion 4): for each of three windows, the default one, the
  `--from`/`--to` of the case `window` and the `--run` of the case `run`, it runs the text form and `--html` with the same
  options. It takes the cells from the page and asserts that they equal the text form's: `stays`, `median`, `max` and
  `total` of all seven statuses; the same issues in the same order, each with its six times, `rounds`, `checks`, `runs`
  and `cost`; the window line and the `cost:` line. It also asserts that these tables come before `<h2>Timeline</h2>`.
- `tests/smoke-prompt.sh`, `tests/test-prompts-today.sh` and `tests/fixtures/prompts/`: the three changed tails
  with and without a slot: each line of decision 6 word for word, and absent with `--slot none`; `tail-round` with a slot,
  its line word for word. Each of these files ends with exactly one line feed. A
  criterion's relaunch (`tail-round`, `tail-criterion` and `tail-dispute-answered` given in that order) is written as
  dispute, criterion, round, with both added lines; the same for a group with `tail-undone` and `tail-criteria`.
- `tests/test-step-calls.sh`, `tests/test-shared-steps.sh`: the new usage line and the shared text, with the relaunch's step
  calls passing both flags, and `tail-round` named as added only when there is a slot.
- `tests/test-step-calls.sh`, the calls of `/spec` (criterion 1), each pinned by fragment:
  - `skills/spec/SKILL.md`, the direct report:
    `scripts/slot.sh" --report <step> --slot <n> --skill spec --role <role> --issue <n>`;
  - `skills/spec/SKILL.md`, the step call:
    `scripts/step.sh" --issue <n> --slot <n> --skill spec --role <role> --step <step> [--round <r>]`;
  - the table of "Reporting the steps" there names the round of each step that has one: `--round <k>` for
    `fix-round-<k>`, `--round check-<k>` for `check-fix-<k>` and `check-review-<k>`, and for `spec-review` `--round` with
    the number of fix rounds used before it, `0` when none;
  - `skills/spec/extra-round.md` gives `--round <k>` for its `fix-round-<k>` and its `spec-review`;
  - no file of `skills/spec/` names `--criterion`.

  Three break cases must fail: the direct report without `--issue <n>`, the step call without `[--round <r>]`, and
  `--criterion` added to `skills/spec/SKILL.md`.
- `bash tests/check.sh` is green. `gh workflow run ci.yml --ref <branch>` is run once before merging, for bash 3.2 and
  Git Bash.

## Files touched

- `scripts/slot.sh`, `scripts/step.sh`, `scripts/history.sh` (usage text), `scripts/lib/history.awk`,
  `scripts/prompt.sh` (the tail's place in the order)
- `templates/prompts/`: `tail-criterion`, `tail-criteria`, `tail-check-fix`, and the new `tail-round`
- `skills/shared/reporting.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/spec/SKILL.md`,
  `skills/spec/extra-round.md`, `skills/workflow/parallel.md`; for the launches that take `tail-round`,
  `skills/shared/testers-files.md`, `skills/shared/code-review.md` and `skills/shared/extra-round.md`
- the tests and fixtures named above
- `README.md`: "How the work went", "What a slot's agent is doing", "The launches", the rows of `slot.sh` and
  `step.sh`
- `CHANGELOG.md`: a bullet under `Unreleased` naming iteration 143 and #523

## Risks

- **A skill leaves a flag out.** The event is still shown, with `-`. The skills are text, so only the manual check
  shows that a session really passes them.
- **`scripts/slot.sh` is changed by many stories.** Do not run this beside another story that changes it.
- **Iteration 142 (#522) is in work** and also changes `skills/spec/SKILL.md`, `skills/next/SKILL.md` and `README.md`.
  Whichever merges second rebases.
- **A mixed installation.** New skills with an older `slot.sh` would have their reports refused. Skills and scripts
  ship in one plugin version, so this happens only when two versions are mixed by hand.
- **Page size.** This project's record of 1758 lines gives a timeline of about as many rows when no window is given.
  The blocks are closed, and `--from` limits them.
- **Old takes.** Of the 92 takes in this project's record, 30 name no issue anywhere, so their events are only
  counted. New `step` lines carry the issue.

## Size estimate

L: about 500 to 650 changed lines, more than half of them tests and fixtures. One pull request.

## Not done

- No timeline in the companion, and no new table or column in its database.
- No change to the slot marker, `/status`, the dashboard or the slots pane.
- No result or duration of a check as its own event: its time is the time until the next event.
- No cost for a launch inside a session, and no estimate from its tokens.
- No events in `--json` or in the text form, and no `tokens` or `retro` lines in the timeline.
- No rewriting of old lines, no new config key, no new command.
- No alerts, and nothing sent to an outside service.

## Left

Nothing is open. "Which page?" is answered by the maintainer (2026-12-27, comment on #523): the existing page of
`history.sh --html`, not the companion's web page of #525 (decision 1).
