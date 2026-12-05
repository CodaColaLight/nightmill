# Iteration 107: every driver step and every launch of a role records its tokens, and the history shows them per issue and compares two periods

Status: delivered in iteration 107 (PR #566)

Story #534, the first story of epic #533 (reducing the tokens spent): it measures, so each later story of the epic can
be ranked and checked. Today the slots' record `<worktrees.root>/.slots/ledger.tsv` holds one `run` line per driver
step with its cost and turns (iteration 53, #165), and `scripts/history.sh` shows the cost per issue (iteration 54,
#166); no line says how many tokens the orchestrating session used, how many each role used, or how many were read
from the cache again. After this iteration the driver appends, after every `run` line, `tokens` lines with the input,
output, cache-read and cache-write tokens its headless run reports (decisions 2 and 3); every launch of a role appends
one `launch` line with its role, model, turns, tokens and time, written by the gate the skills already call right after
every launch (decisions 4 and 5); `history.sh` shows the tokens per issue split by the session, the step total and each
role, as text and as JSON (decisions 7 and 8), and `history.sh --compare <from>..<to> <from>..<to>` compares two periods
per issue (decision 9). Changes `scripts/drive.sh`, `scripts/gate.sh`, `scripts/history.sh`, `scripts/lib/history.awk`,
`skills/workflow/SKILL.md`, `skills/next/SKILL.md`, `skills/spec/SKILL.md`, `skills/fix/SKILL.md`,
`skills/retro/SKILL.md`, `README.md`, `tests/smoke-drive.sh`, `tests/smoke-gate.sh`, `tests/smoke-history.sh`,
`tests/smoke-strays.sh`, `tests/test-limits-docs.sh`, files under `tests/fixtures/history/` and `CHANGELOG.md`. No new script, no config key, no
PowerShell file.

## Story trigger and manual check

**No story trigger.** Taking `escalation.storyTriggers` one at a time:

- *A change to the status flow or who sets a status*: no. Nothing here reads or sets a board status beyond what
  `history.sh` already reads; the eight statuses and who sets them stay as `docs/decisions/` 0005 to 0008 leave them.
- *A new, renamed or removed config key*: no. The new values are command-line flags (`gate.sh --model --tokens --ms`,
  `history.sh --compare`) and two new kinds of line in the record; nothing project-specific is added (decision 12).
  The schema, `templates/nightmill.example.json` and the README's configuration table do not change.
- *A change to the slot marker format*: no. The marker is `<root>/.slots/slot-<N>.json` (`marker()` in
  `scripts/slot.sh` line 283), written only by `json_marker`, `json_marker_report` and `json_marker_taking` of
  `scripts/lib/json.sh` with the keys `slot`, `branch`, `since`, `issue`, `issueKind`, `skill`, `role`, `step`,
  `reported`, `state` and `pid`. This iteration changes neither file and no marker key; `slot.sh --status --porcelain`
  prints the same fields. `ledger.tsv` is the record beside the markers (slot.sh header, "Record (iteration 41)"), not a
  marker; it gains two kinds of line, as iteration 53 added `run` and iteration 100 added `retro` (decision 6).

**Compatible** (invariant ticked) holds both ways, decision 6: every reader of the previous version skips the two new
kinds, by their kind or (`strays.sh`) because their field 3 is never a whole number; this version reads a record
without them.

**The manual check applies**: `skills` is in `verification.manualCheckPaths`, and five files under `skills/` change
(the gate call after a launch). No path under `agents` or `hooks` changes. Its steps are under Tests; they include the
issue's Verification (run the driver on one story and compare the record with the step's result file).

**Shells.** Bash only (decision record 0004); no `.ps1` file is added or changed. The changed scripts run in bash 3.2
with the BSD tools on macOS, in bash on Linux and in Git Bash on Windows (decision 13). Smoke steps: `smoke-drive.sh`,
`smoke-gate.sh` and `smoke-history.sh` gain cases for every new flag and line, `smoke-strays.sh` one case for the new
lines (it is already a step of `tests/check.sh`, `add bash smoke-strays.sh`); `tests/check.sh` already maps
`scripts/drive.*`, `scripts/gate.*`, `scripts/history.*` and `tests/fixtures/history/*` to them, so its step list does
not change.

**Hot file**: `skills/workflow/SKILL.md` is in `parallel.hotFiles`. **Auto-merge** is not withheld by a path: no file
under `.claude/` or `.github/` changes.

## Facts this rests on

Read on `dadf591` (branch `spec/107-token-records`, equal to `main`) on 2026-12-05. Nothing was run against GitHub.

- **What the driver reads of the result today** (`scripts/drive.sh` `run_step`): it runs `claude -p "<prompt>"
  --permission-mode manual --output-format json --max-turns <T> --max-budget-usd <B>` with stdout to
  `<run>/step-<k>.json`, loads it with `json_load`, and only when `type` is `result` reads `result`, `total_cost_usd`,
  `num_turns`, `subtype` and `duration_ms` (`json_get`). Then `run_line` appends the `run` line (11 fields, iteration 53
  decision 7) with `ledger_append`, which tries 21 times and never fails (`scripts/lib/ledger.sh`). `drive.sh` runs
  with `set -uo pipefail`, without `-e`.
- **Verified against a fixture: nothing about tokens.** The fake `claude` of `tests/smoke-drive.sh` (line 112) prints
  `{"type":"result","subtype":...,"result":...,"duration_ms":...,"total_cost_usd":...,"num_turns":...}`: no `usage`,
  no `modelUsage`. No real result file exists in this checkout or in the slots' folder (its record holds 1 `take`,
  3 `step` and 1 `free` line, no `run` line).
- **Assumed, from Claude Code's documented `--output-format json` result**, to be confirmed by the manual check: the
  result object also holds `usage` with `input_tokens`, `output_tokens`, `cache_creation_input_tokens` and
  `cache_read_input_tokens` (whole numbers), the tokens of the session's own requests; and `modelUsage`, an object
  keyed by model name whose values hold `inputTokens`, `outputTokens`, `cacheReadInputTokens`,
  `cacheCreationInputTokens` and `costUSD`, over every request of the run, the launched roles' included. The rules
  below hold whichever fields are missing (decision 3: a missing field is an empty one).
- **What a launch's result gives.** The workflow skill (point 4 of **The pause and the limits**) already reads
  `tool_uses` "of the Agent result's usage" and passes it as `gate.sh --role <role> --turns <t>`; when the result names
  none, the gate is not run and the skill says `the turns of a launch are not reported; limits.turnsPerRole is not
  checked`. That the same usage block also names `total_tokens` and `duration_ms` is assumed (the harness prints them
  beside `tool_uses`); no fixture holds it. The result names no model and no cost: the model is the one the skill
  passed in the Agent call (**Which model** in the workflow skill).
- **The readers of the record** (the evidence for decision 6; `grep -rln ledger scripts tests hooks`, every hit
  read): `scripts/lib/history.awk` `readledger` skips a kind other than `take`, `step`, `free` and `run` silently and
  counts a `run` line with other than 11 fields as malformed; `scripts/lib/stages.awk` line 56 (through `stages.sh`)
  skips a kind other than `take`, `step` and `free`; `scripts/gate.sh` reads `$1 == "run"` (cost, line 176) and
  `take`/`step`/`free` (working minutes, lines 190 and 226); `scripts/lib/retro.awk` (through `retro.sh`) reads `retro`
  lines (line 228) and `free` lines (line 337). **One reader does not filter by kind**: `scripts/lib/strays.awk`
  lines 28 to 36 (through `strays.sh`) takes every line whose field 2 is a stamp and whose field 3 is a whole number as
  a line of slot `<field 3>`, whatever its kind, and line 147 calls a process of that slot `outlived-step` when such a
  line is newer than the process. Today only `take`, `step` and `free` lines pass that filter: field 3 of a `run` line
  is the driver's start stamp, of a `retro` line the run's start stamp. `slot.sh`, `drive.sh` and `retro.sh --record`
  only append; `scripts/status.sh` and `tests/ci-jobs-summary.sh` use only the clock and stamp helpers of
  `lib/ledger.sh`, not the file; the other hits are tests. No other script reads `ledger.tsv`.
- **The gate writes nothing today** (iteration 53 decision 3, the header of `scripts/gate.sh`, and the workflow skill:
  "it changes nothing"); `tests/smoke-gate.sh` checks after every call that the tree, the record and the refs are
  unchanged. `tests/lint.sh` ("the stage record is wired", iteration 41) fails when a file in `skills/` names
  `ledger.tsv`: "no skill writes or mentions the record (the scripts that already run write it)".
- **#523** (events per task for the web view, epic #518, after #520) could not be read beyond its summary: every launch
  of a role recorded with role, model, time, turns and cost where the harness gives them, and the skills report the
  criterion and the round in flight. The format question is taken from the code (decision 11).

## Decisions

**1. The record stays the one record.** `ledger.tsv` (iteration 41 decision 1, iteration 53 decision 1) gains two kinds:
`tokens` (written by the driver) and `launch` (written by the gate). Both have 11 tab-separated fields like every
other kind, an absent value empty, no field holding a tab or a line break, and neither ever has a whole number in
field 3 (the slot field of `take`, `step` and `free`, which `strays.awk` recognises by its form, not by the kind;
Facts): field 3 of a `tokens` line is a stamp, of a `launch` line a stamp or empty. The `run` line keeps its 11 fields
unchanged, because the previous version's `history.awk` counts a `run` line with more fields as malformed and would
lose its cost (decision 6).

**2. The `tokens` line.** After the `run` line of every step (also a step that failed, gave no result, or was ended by
a signal), the driver appends exactly one `tokens` line of source `usage`, then one of source `model` per model of
`modelUsage`, in the order the result lists them, at most 20 (past 20, one note on stderr
`drive: step <k> reported more than 20 models; the first 20 are recorded`):

| # | Field | Value |
|---|---|---|
| 1 | kind | `tokens` |
| 2 | stamp | the stamp of the step's `run` line (field 2 there) |
| 3 | driver | the driver run's start stamp (field 3 of the `run` line) |
| 4 | step | the step's number `k` (field 4 of the `run` line) |
| 5 | issues | field 6 of the `run` line |
| 6 | source | `usage` or `model` |
| 7 | model | for `model` the model's name, every C0 control character and DEL removed (empty for a name with a backslash, tab or line break, decision 3); empty for `usage` |
| 8 | input | `usage.input_tokens` / `inputTokens` |
| 9 | output | `usage.output_tokens` / `outputTokens` |
| 10 | cacheRead | `usage.cache_read_input_tokens` / `cacheReadInputTokens` |
| 11 | cacheWrite | `usage.cache_creation_input_tokens` / `cacheCreationInputTokens` |

A `(driver, step)` pair names its `run` line. The total of a line is the sum of fields 8 to 11.

**3. Reading the result.** In `run_step`, inside the branch where the result loaded and `type` is `result`, right after
the existing reads and before anything else loads JSON, the driver keeps: the four `usage` numbers (`json_get`, each
only when `json_kind` of its path is `number`: `json_get` also returns a string's value, so `"input_tokens":"12"` would
otherwise pass), and the model rows from `JSON_FLAT`: each record whose path starts `modelUsage.` and ends
`.inputTokens`, `.outputTokens`, `.cacheReadInputTokens` or `.cacheCreationInputTokens`, of kind `number`; the model
name is the path between the prefix and the suffix (a name may hold dots or brackets; a name empty after the removal of
decision 2 is skipped). The name is taken as it stands in `JSON_FLAT` and not decoded: `json_escape_flat`
(`scripts/lib/json.awk` line 278) writes a backslash, tab, LF or CR of a key as `\\`, `\t`, `\n` or `\r`, so a name
with a backslash there had one of these four; its row is written with field 7 empty and its numbers as for any other
model, and the step prints once on stderr `drive: step <k> reported a model name with a backslash, tab or line break;
it is recorded without its name`. A value is kept only when it is of kind `number` and matches `^[0-9]{1,15}$`; anything else
(absent, a fraction, a negative, a string, even one of digits) is an empty field.
The values are reset at the start of every step. A step whose result did not load, whose `type` is not `result`, or
that was ended by a signal gets its `usage` line with fields 8 to 11 empty and no `model` line: the record says that
the run reported nothing. A `model` row whose four numbers are all empty is not written.

**4. The `launch` line.** Written by `scripts/gate.sh` when it is called with `--model`:

| # | Field | Value |
|---|---|---|
| 1 | kind | `launch` |
| 2 | stamp | when the gate wrote it (right after the launch returned) |
| 3 | step | the driver step's start, `ledger_stamp` of `NIGHTMILL_RUN_STARTED` when it matches `^[0-9]{1,12}$`; else empty |
| 4 | slot | `--slot <s>`, or empty |
| 5 | role | `--role <role>` |
| 6 | model | `--model <model>`: the model passed in the Agent call |
| 7 | turns | `--turns <t>`: `tool_uses` of the Agent result's usage |
| 8 | tokens | `--tokens <n>`: `total_tokens` of that usage |
| 9 | duration | `--ms <d>`: `duration_ms` of that usage |
| 10 | issue | `--issue <n>`, or empty (`--started`, `/retro`) |
| 11 | cost | empty: the harness gives no cost for a launch; kept for one that does (decision 11) |

The step is field 3 and the issue field 10 so that field 3 is never a whole number (decision 1: the previous
`strays.sh` would read a `launch` line with the issue there as a line of slot `<issue>`). Fields 9 and 11 go beyond
criterion 2 (role, model, tokens) on purpose: the issue's Agent notes ask to share the format with #523, whose summary
records a launch's time and cost (Facts); recording the time now costs one flag, and an empty field 11 keeps the line
at 11 fields when a harness reports a cost.

**"Says so where it does not"**: a value the harness did not give is an empty field, never 0 (the rule of the `run`
line since iteration 53), and the history shows it as `?` and counts it (decision 7). The skill still says once per
run `the turns of a launch are not reported; limits.turnsPerRole is not checked` when `tool_uses` is missing.

**5. Who records a launch: the gate, called as today.** The skills already run the gate right after every launch of a
role (workflow point 4, and step 4 of `/retro`); the launch is recorded by that call, so no skill gets a new step, and
no skill writes or names the record (iteration 41's rule and its lint hold). One call is new: when the Agent result
names no `tool_uses`, the skill today skips the gate; it now runs it without `--turns`, so the launch is still
recorded (with `--issue`, that call makes the gate's one `gh api graphql` query; Risks). Every other launch gets no new
call. This amends iteration 53 decision 3 in one point: "Writes nothing" becomes "writes nothing but, with `--role`
and `--model`, the one `launch` line"; nothing else of the gate changes. The rules:

- Usage: `gate.sh [--issue <n> | --started <seconds>] [--slot <s>] [--role <role> [--turns <t>] [--model <model>
  [--tokens <n>] [--ms <d>]]]`. `--role` now needs `--turns` or `--model` (before: `--turns`); `--role` with neither
  stays a usage error (exit 2), and `--model` counts as given for this rule even when its value is not recorded (below).
  Every call valid before is valid and behaves exactly as before. The nesting of the usage line says what is recorded,
  not what is parsed: `--model`, `--tokens` and `--ms` (the recording flags) are read in any position.
- Without `--turns` the turns comparison of step 7 is not made, but step 7 still checks the role: a role that is not
  one of the nine of `limits.turnsPerRole` exits 2 `gate: cannot check: unknown role <role>` (gate.sh line 255) with or
  without `--turns`, as today. Such a launch writes no line (below), so every role of the record is a known one.
- The recording flags never cause an exit 2 and never change the exit code or the standard output; every case is a
  note on stderr:
  - a value of `--model` that is not 1 to 100 characters of letters, digits and `. _ : / @ - [ ]` starting with a
    letter or digit, or a value of `--tokens` or `--ms` that is not 1 to 15 digits, is recorded empty with the note
    `gate: the launch's <flag> is not recorded: <the value as JSON> is not <a model name | a whole number>`;
  - a recording flag that is the last argument, or whose next argument starts with `--`, has no value: its field is
    recorded empty with the note `gate: <flag> has no value`, and the next argument is read as the next flag (so
    `--model --tokens 5` records field 6 empty and field 8 `5`);
  - a recording flag given twice keeps its first value, with the note `gate: <flag> is given twice; its first value is
    recorded`;
  - a recording flag without `--role`, or `--tokens` or `--ms` without `--model`, writes no line, with the note
    `gate: the launch is recorded only with --role and --model`.
- When: right after the config is loaded (step 1) and before the values are checked (step 2), so a pause, a breach or
  a bad limits value (exits 1, 2, 3 and 4) still records the launch. A config that cannot be loaded (the exits 2 of
  step 1) records nothing, as the gate cannot find the record; a role not in the list of nine (the literal `roles` of
  gate.sh) records nothing, and step 7 exits 2 as above.
- Where: `<worktrees.root>/.slots/ledger.tsv` of the base configuration, the path the gate reads (default
  `../<main checkout's folder>-wt`). The gate creates no folder: when `<root>/.slots` is not a folder (a project whose
  slots were never used, or without a worktrees section and no `../<folder>-wt` yet), it writes no line, with the note
  `gate: the launch was not recorded (no folder <root>/.slots)`, so a launch never makes a folder beside the
  repository. The write is one `ledger_append` (at most 21 tries, about 5 s, on an unwritable record); its note becomes
  `gate: the launch was not recorded (<first line>)` on stderr, and the gate goes on.
- `/fix all` passes the bug of the launch as `--issue`, as today.

**6. Compatibility.** *The previous version reads this record*: `history.awk`, `stages.awk`, `gate.sh` and
`retro.awk` of the previous version skip `tokens` and `launch` lines by their kind, and its `strays.awk` skips them
because their field 3 is a stamp or empty, never a whole number (decision 1, Facts); the `run` line is unchanged. So
their output on a record with the new lines equals their output on the same record without them. `strays.awk` does not
change in this version either: the form of field 3 keeps it right without a kind filter, and a smoke case holds it.
*This version reads an older record*: a `run` line without a `tokens` line of its `(driver, step)` is a run without
tokens (decision 7), exactly like a run that reported none; every other number of the history is computed as before.
A `tokens` line with other than 11 fields, field 2 or 3 not a stamp, field 4 not a whole number, field 6 not `usage`
or `model`, or fields 8 to 11 not empty or digits, and a `launch` line with other than 11 fields, field 2 not a stamp,
field 3 not empty or a stamp, or fields 4, 7, 8, 9, 10 not empty or digits, is malformed: skipped and counted in the
existing note `history: skipped <k> malformed lines of <path>`. Both new kinds count for the earliest line of the
default `from` (iteration 54 decision 2).

**7. Tokens per issue: the rules.** In the window of the command (with `--run <stamp>`, see below):

- *Runs*: the `run` lines in the window (iteration 54 decision 5). A run *has session tokens* when its `usage` line
  exists with at least one of fields 8 to 11 given; it *has a step total* when it has at least one `model` line.
- *Session* of an issue: over its runs (field 6 lists it), the sum of each field 8 to 11 of the `usage` line divided by
  the number of issues in field 6 (the cost rule); `runs` its run lines; `withoutTokens` those without session tokens.
- *Step total* of an issue: the same over the `model` lines, summed over the models.
- *Roles*: a `launch` line counts when field 2 lies in the window and field 3 is a stamp (a launch inside a driver
  step; launches in sessions the driver did not start are out of scope and only counted in a note). Per issue of
  field 10 and per role of field 5: `launches`, `withoutTokens` (field 8 empty) and `tokens` (the sum of field 8).
  A launch with field 10 empty counts only in the totals.
- With `--run <stamp>`: `tokens` lines whose field 3 is the stamp, and `launch` lines whose field 3 equals field 8 of
  one of that run's `run` lines (the same seconds through the same `ledger_stamp`). A launch outside a driver step
  belongs to no driver run, so with `--run` the count `<v>` of decision 8 is 0 and its note is not printed.
- An issue with a counted `launch` line joins the issue list of iteration 54 decision 8, as one with a `run` line does.
- Sums stay unrounded until printed; a token count is printed whole, `int(x + 0.5)`.

**8. Tokens per issue: the output.** *Text*: after the `cost:` line and before the blank line of the slot block:

```
tokens: session <S> in <k> headless runs (<u> without tokens); step total <T>; <l> launches of roles in driver steps (<w> without tokens)
issue  who               runs      input     output  cacheRead cacheWrite      total
#21    session              1       1000        200      30000       4000      35200
#21    step total           1       1500        300      35000       4600      41400
#21    codeReviewer         1          -          -          -          -          ?
#21    implementer          1          -          -          -          -       3000
```

`<S>` and `<T>` are the sums over every run in the window (also those on no issue), `?` when no run in the window has
session tokens (or a step total); `<k>` is the number of runs, `<u>` those without session tokens; `<l>` the counted
launches, `<w>` those without tokens. With no run and no counted launch the block is the one line
`tokens: none recorded`; so it is with no record at all (the note `no record yet: <path>`, iteration 54 decision 3:
every ledger number is empty). The rows use `printf '%-6s %-16s %5s %10s %10s %10s %10s %10s\n'`, ordered by issue number,
then `session`, `step total`, then the roles by name (byte order); `session` and `step total` rows exist for an issue
with a run, their five numbers `?` when none of its runs has them; a role row's four split columns are `-` (the harness
gives one number), its total `?` when no launch of it has tokens. The notes, after the existing ones:
`<u> headless runs have no tokens recorded (an older record, or a run that reported none)`,
`<w> launches have no tokens reported; their rows count the others`,
`<v> launches outside a driver step are not counted`, each only when its count is above 0.

*JSON*: each issue object gains, after `"cost"`, `"tokens":{"session":S|null,"stepTotal":S|null,"roles":[R,...]}`
with `S` = `{"runs":k,"withoutTokens":u,"input":n|null,"output":n|null,"cacheRead":n|null,"cacheWrite":n|null,"total":n|null}`
(`null` when the issue has no run; the five numbers `null` when `u` equals `k`) and `R` =
`{"role":"<role>","launches":k,"withoutTokens":u,"tokens":n|null}`. The object gains, after `"cost"`,
`"tokens":{"session":S|null,"stepTotal":S|null,"launches":l,"launchesWithoutTokens":w,"launchesNotCounted":v}`
(`S` `null` with no run). With no record at all (iteration 54 decision 3) every one of these numbers is empty: each
issue's `"tokens"` is `{"session":null,"stepTotal":null,"roles":[]}` and the object's
`{"session":null,"stepTotal":null,"launches":null,"launchesWithoutTokens":null,"launchesNotCounted":null}`; a record
without a counted launch gives `0` for the three counts. Every number is the one the text prints (iteration 54 decision 10). The `--html` page does
not change (Not done). The driver's summary carries the text of `history --run` as it is printed (iteration 54
decision 9), so it shows the block with no change to `drive.sh`'s summary code.

**9. Two periods: `history.sh --compare <from>..<to> <from>..<to> [--json]`.**

- Each period is two `<t>` of iteration 54 decision 2 joined by `..`, both ends included, `from` not later than `to`;
  the first is `a`, the second `b`. Usage errors (exit 2, the usage on stderr): a malformed period, a missing second
  period, two periods that overlap (`a.from <= b.to` and `b.from <= a.to`), `--compare` with `--from`, `--to`, `--run`
  or `--html`, or given twice. The usage line becomes
  `usage: history.sh [--from <t>] [--to <t>] | [--run <stamp>] | [--compare <from>..<to> <from>..<to>]   [--json | --html <dir>]`.
- It reads only the record: no `gh` call, no board, no slots. Exit codes as iteration 54 (1 for a record that cannot be
  read; no record: the note `no record yet: <path>` and 0 issues).
- *The issues of a period*: those listed in field 5 of a `usage` line with session tokens whose field 2 lies in it.
  An issue in both periods counts in each with the lines of that period (note `<k> issues have tokens in both
  periods`); an issue in neither is not counted; lines of issues outside a period's set do not count there.
- *Per issue* of a period: each sum of decision 7 (session per field, session total, step total, each role's tokens)
  over the period's issues, divided by their number `n`. The *change* is `(b − a) / a × 100`, rounded half away from
  zero to a whole percent, printed `+40%`, `-25%` or `0%`; `-` when `n` is 0 in either period, the value of `a` is 0,
  or either value is `?`.
- *Text*:

```
tokens per issue compared
a: <from> to <to> (<duration>), <n> issues
b: <from> to <to> (<duration>), <n> issues

who                             a            b   change
session                     16200        12100     -25%
session input                1000          450     -55%
session output                200          100     -50%
session cacheRead           13333        10500     -21%
session cacheWrite           1667         1050     -37%
step total                  18267        13300     -27%
codeReviewer                    ?            0        -
implementer                  1000         1000       0%
note: <text>
```

  `printf '%-20s %12s %12s %8s\n'`; the role rows are every role counted in either period, by name: `0` where a period
  has no launch of the role (it spent none), `?` where it has launches of the role and none of them has tokens
  (decision 4: a value not given is never 0; in the table `codeReviewer` has one such launch in `a` and none in `b`),
  else the sum over the launches with tokens per issue; a value is `-` when its `n` is 0. Notes: `a: <u> headless runs have no tokens recorded` (and `b:`), the
  both-periods note, `<v> launches outside a driver step are not counted`, each only above 0.
- *JSON*: `{"compare":[P_a,P_b],"change":C,"notes":[...]}` with `P` =
  `{"name":"a","from":"<stamp>","to":"<stamp>","issues":n,"perIssue":{"session":{"input":x,"output":x,"cacheRead":x,"cacheWrite":x,"total":x}|null,"stepTotal":x|null,"roles":{"<role>":x,...}}}`
  (`x` whole, as printed, `null` where the text prints `?`; `session` and `stepTotal` `null` and `roles` `{}` when `n`
  is 0) and `C` =
  `{"session":{"input":p,...,"total":p},"stepTotal":p,"roles":{"<role>":p,...}}` (`p` a whole number or `null` where
  the text prints `-`).

**10. Recording never makes a step fail.** In the driver the token lines are written by one function that returns 0
whatever happens, after `run_line` and before the breach handling; it changes no variable `run_step` reads after it,
so the step's `ended` value, the breach, the summary and the exit code are the ones of today. It writes the step's
lines one `ledger_append` each, with its note captured as `run_line` does (a note means the write failed), and stops
at the first failed line: the lines after it are not tried, so an unwritable record costs a step at most one
`ledger_append` (21 tries, about 5 s), not one per model. A failed write prints
`drive: the token record was not written (<first line>)` on stderr once per step. In the gate, decision 5. In the
skills, the call is the gate call of today (its exit codes keep their meaning; the recording adds none). The history
only reads.

**11. What #523 can build on.** A `launch` line is the event of one launch of a role: when it returned (field 2), its
issue and slot, role, model, turns, tokens, duration and, empty today, cost; with the `step` lines of the slots'
reports (the criterion and the round in flight, iteration 41) and the `run` and `tokens` lines of the driver, a task's
events are the record's lines of its issue in stamp order. #523 adds nothing to these formats to show them; a later
harness that reports a launch's cost fills field 11.

**12. No config key.** Nothing here is a project value: the fields are what Claude Code reports, the periods and the
window are arguments, the 20 models per step and the field forms are fixed rules of the format. A token limit would be
a key, and is not asked for (Not done).

**13. Bash 3.2 and Git Bash.** No associative arrays, `mapfile`, `${var,,}` or `printf %(...)T`; regular expressions
in `[[ =~ ]]` are held in variables; the awk is POSIX (no `gensub`, no `length(array)`, no regex intervals, sorting by
insertion as `history.awk` does), run with `LC_ALL=C`; whole numbers up to 15 digits stay exact in awk's doubles. Line
ends: a `\r` at the end of a record line is removed as today.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The driver records for every step the input, output and cached tokens the headless run reports | Decisions 2 and 3 |
| 2 | A launch of a role records its role, model and tokens where the harness gives them, and says so where it does not | Decisions 4 and 5 |
| 3 | The history command shows tokens per issue, split by the session and each role, as text and as JSON | Decisions 7 and 8 |
| 4 | The history command compares two periods, so the effect of a change on tokens per issue can be read | Decision 9 |
| 5 | A record of an older version, without the new fields, is still read | Decision 6 (and 1) |
| 6 | Recording never makes a step fail | Decisions 10 and 5 |

## Tests

Bash only. Expected values below are from the fixture `tests/fixtures/history/ledger-tokens.tsv` (Criterion 3).

- **Criterion 1** — `tests/smoke-drive.sh`. The fake `claude` gains the actions `usage:I:O:R:W` (a `usage` object with
  those four numbers), `model:NAME:I:O:R:W` (one entry of `modelUsage`, repeatable, the names `m-a` and `m-b.1[x]`)
  and `badusage` (`"input_tokens":"12"`, `"output_tokens":1.5`). Cases: *tokens*: a `/next` step with `usage:100:20:3000:400
  model:m-a:100:20:3000:400 model:m-b.1[x]:50:5:0:60` → right after its `run` line one `usage` line and two `model`
  lines, 11 fields each, fields 2 to 5 equal to fields 2, 3, 4 and 6 of the `run` line, the numbers as given, field 7
  `m-a` and `m-b.1[x]`; *no usage*: the default result → one `usage` line with fields 8 to 11 empty, no `model` line;
  *bad values*: `badusage` → field 8 empty (a string of digits: the kind check of decision 3, not the digit check),
  field 9 empty (a fraction), 10 and 11 empty (absent); *no result*: stdout not JSON → one empty `usage`
  line after the `no-result` run line; *signal*: the existing signal case also has its empty `usage` line; *fix all*:
  field 5 equals field 6 of the `run` line; *21 models* → 20 `model` lines and the note; *escaped name*: the fake writes
  NAME into the JSON key as given, so `model:a\tb:1:2:3:4 model:c\\d:5:6:7:8` gives a name with a tab and one with a
  backslash → two `model` lines with field 7 empty and the numbers as given, and the note of decision 3 exactly once. The existing ledger case
  counts only `run` lines and stays as it is.
- **Criterion 2** — `tests/smoke-gate.sh`, with a helper that checks the tree and the refs are unchanged and the
  record changed only by the appended lines. Cases: *launch*: `--issue 21 --slot 1 --role implementer --turns 10
  --model claude-x --tokens 3000 --ms 600000` with `NIGHTMILL_RUN_STARTED` set → exit code and stdout equal to the same
  call without the four recording flags, one `launch` line with the 11 fields of decision 4, field 3 the stamp of the
  variable, field 10 `21`, field 11 empty; *no usage*: `--role implementer --model m` → exit 0, no turns line, fields 7
  to 9 empty; *outside the driver*: the variable unset or `abc` → field 3 empty; *bad values*: `--tokens 12x`,
  `--ms -1`, `--model 'a b'`, `--tokens` twice, `--model` last without a value, `--model --tokens 5` (field 6 empty,
  field 8 `5`) → never exit 2, stdout as without them, the notes of decision 5 word for word; *no line*: `--tokens 5`
  with `--role implementer --turns 3` and no `--model`, and `--model m` without `--role` → exit code and stdout as
  without the flags, no line, the note `gate: the launch is recorded only with --role and --model`; *unknown role*:
  `--role nobody --model m` → exit 2 `gate: cannot check: unknown role nobody` as with `--turns 1`, no line; *recorded
  first*: with `limits.paused` true → exit 1 and the line written; with a bad limits value → exit 2 and the line
  written; *retro*: `--started <s> --role retrospective --model m` → field 10 empty; *no folder*: `<root>/.slots`
  missing → not created (nor `<root>`), no line, the note `gate: the launch was not recorded (no folder `; *usage*:
  `--role implementer` alone → exit 2 as before. The usage assertion of the case "started with an issue"
  (`tests/smoke-gate.sh` line 339, which expects `... [--slot <s>] [--role <role> --turns <t>]`) changes to the usage
  line of decision 5. Every existing case (no `--model`) keeps its check that the record
  does not change.
- **Criterion 3** — `tests/smoke-history.sh` with the new fixture `ledger-tokens.tsv`: driver run
  `2026-11-20T01:00:00Z` with step 1 `/nightmill:next 21` (`usage` 1000/200/30000/4000, `model` lines `m-big`
  1000/200/30000/4000 and `m-small` 500/100/5000/600, launches for #21 `implementer` tokens 3000 and `codeReviewer`
  without tokens, both with field 3 the step's start), step 2 `/nightmill:fix all` for `22,23` (`usage` and one `model`
  line 2000/400/10000/1000), step 3 `/nightmill:next 24` without a `tokens` line; one `launch` of #21 with field 2
  `2026-11-20T09:00:00Z` and field 3 empty (inside the window below and inside period `a` of criterion 4); driver run `2026-11-21T01:00:00Z` with step 1 `/nightmill:next 25` (`usage` 500/100/20000/2000, `model` lines
  500/100/20000/2000 and 2000/400/0/0, a launch `implementer` tokens 2000) and step 2 `/nightmill:next 21` (`usage` and
  `model` 400/100/1000/100). `history.sh --from 2026-11-20 --to 2026-11-20T12:00:00Z` prints the line
  `tokens: session 48600 in 3 headless runs (1 without tokens); step total 54800; 2 launches of roles in driver steps (1 without tokens)`,
  the four `#21` rows of decision 8, `#22` and `#23` `session` and `step total` rows of 6700 (1000/200/5000/500), `#24`
  rows of `?`, and the three notes with 1; `--json` the same numbers (expected files `expected-tokens.txt` and
  `expected-tokens.json`); `--run 2026-11-20T01:00:00Z` the same `tokens:` line and rows and the first two notes,
  without the third (decision 7: `<v>` is 0 with `--run`), and `"launchesNotCounted":0` in its JSON. A malformed `tokens` and `launch` line in a
  copy are skipped and counted.
- **Criterion 4** — `tests/smoke-history.sh`: `--compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-21..2026-11-21T23:59:59Z`
  on `ledger-tokens.tsv` prints exactly the table of decision 9 (3 and 2 issues, `codeReviewer` `?` in `a` and `0` in
  `b` with change `-`, `a: 1 headless runs have no tokens
  recorded`, `1 issues have tokens in both periods`, `1 launches outside a driver step are not counted`;
  `expected-compare.txt`), and `--json` `expected-compare.json`; the fake `gh` sees no call. The usage cases of
  decision 9 join the existing usage loop (overlap, a missing period, `2026-11-21..2026-11-20`, with `--from`, with
  `--to`, with `--run`, with `--html`, twice).
- **Criterion 5** — `tests/smoke-history.sh`: the existing fixture `ledger.tsv` (no `tokens` line) gives every number of
  today's expected files unchanged plus the tokens block, which differs by window:
  - the default window (`expected-text.txt`, `expected.json` and the board-fails files): `tokens: session ? in 4
    headless runs (4 without tokens); step total ?; 0 launches of roles in driver steps (0 without tokens)`, `session`
    and `step total` rows of `?` for #12, #13 and #14, the note `4 headless runs have no tokens recorded (...)`;
  - `expected-run.txt` (`--run 2026-11-09T01:00:00Z`, steps 1 and 2 of that run): `tokens: session ? in 2 headless
    runs (2 without tokens); step total ?; 0 launches of roles in driver steps (0 without tokens)`, `?` rows for #12,
    #13 and #14, the note with 2;
  - `expected-window.txt` (`--from 2026-11-09T04:30:00Z --to 2026-11-09T05:15:00Z`, the one run at 05:10):
    `tokens: session ? in 1 headless runs (1 without tokens); step total ?; 0 launches of roles in driver steps (0
    without tokens)`, `?` rows for #13 only, the note with 1.

  These files gain these lines and keys only. The helper `cell()` of `tests/smoke-history.sh` (lines 101 to 103) prints
  every line whose first word is `#n`, so the new `#n session`, `#n step total` and role rows would give the
  assertions that use it (lines 111 to 113, 124, 217, 249 to 251 and 304 to 309) more than one value; it changes to
  print only the first such line and stop (`$1 == n { print $c; exit }`), the row of the issue table, which comes before
  the tokens block (decision 8). Those assertions stay as they are. The inline JSON assertions of the case "fix rounds are the highest step
  number" (`tests/smoke-history.sh` lines 314 to 319, each ending `"cost":null},{"number":` or `"cost":1.50}`) change:
  each issue object now has `"tokens":{...}` after `"cost"`, so each expected text gains that issue's `"tokens"` value
  between `"cost":...` and `}` (for #35, the one issue there with a `run` line, its `session` and `stepTotal` objects
  with `"runs":1,"withoutTokens":1` and the five numbers `null`; for the others `{"session":null,"stepTotal":null,
  "roles":[]}`). The case "no ledger" (line 282) also checks the block `tokens: none recorded` and, in its `--json`
  run, the empty numbers of decision 8 (`"launches":null`). *The previous readers*: in `tests/smoke-history.sh`, `stages.sh --last 9`
  run on `ledger-tokens.tsv` and on the same file with every `tokens` and `launch` line removed prints the same; in
  `tests/smoke-gate.sh`, the `gate: spent on #21:` line of `gate.sh --issue 21` is the same on its fixture ledger with
  and without appended `tokens` and `launch` lines; in `tests/smoke-strays.sh`, a new case appends to the ledger,
  newer than the start of a process of slot 1 plus the grace, a `launch` line with field 3 a stamp, field 4 `1` and
  field 10 `1`, and a `tokens` line → the process is not listed `outlived-step`, and `strays.sh --porcelain` prints
  the same as without the two lines (the awk is unchanged, so this holds the previous version too).
- **Criterion 6** — `tests/smoke-drive.sh`: *record not writable*: `.slots/ledger.tsv` is a folder → the run ends with
  the exit code, the summary rows and the step lines of the same run with a writable record; for a step with two
  `model` entries stderr holds `drive: the token record was not written (` exactly once for that step (the `model`
  lines are not tried after the failed `usage` line). `tests/smoke-gate.sh`: the same folder → exit code and stdout
  equal to the same call on a `.slots/` that holds no `ledger.tsv` (the gate reads a folder as no record, line 149:
  `spent` 0 in both), `gate: the launch was not recorded (` on stderr; and the never-exit-2 cases of criterion 2.
- **The skills' contract** — `tests/test-limits-docs.sh` part G gains: the workflow skill names `--model`,
  `total_tokens` and `duration_ms` beside `tool_uses`; `skills/retro/SKILL.md`'s gate call has `--model`, and its step 4
  runs the gate without `--turns` when the result names no `tool_uses`; no file under
  `skills/` names `ledger.tsv` (the existing lint). The wording is the manual check's (iteration 73).

**The manual check** (`claude --plugin-dir <this checkout>` in a throwaway project with a board, one Approved story,
`unattended.summaryIssue` set). It spans both pull requests: part 1 (the record) runs steps 1, 2 and 5, and of step 4
the recording (the `/spec` launches' lines with field 3 empty); part 2 (the history) runs steps 3 and 4 in full, on a
new driver run with both parts in place.

1. Run `bash <checkout>/scripts/drive.sh`. In the record, the step's `run` line is followed by one `usage` line whose
   four numbers equal `usage` of `<run files>/step-1.json`, and one `model` line per entry of its `modelUsage` with the
   same numbers. Note in the pull request whether the sum of the `model` lines is the `usage` numbers plus the roles'
   (the assumption of Facts) or not.
2. For every launch in the step's transcript there is one `launch` line with its role, the model passed, and
   `tool_uses`, `total_tokens` and `duration_ms` of its result; note whether `total_tokens` grows with the launch's
   work (a sum) or is its last context size.
3. The summary's history block shows the `tokens:` line and the rows of the story; `history.sh --compare` over the day
   before and the day of the run prints both periods.
4. Run `/spec` on a Ready story by hand: its launches are recorded with field 3 empty, and `history.sh` counts them
   only in the note.
5. The run's report says nothing about the record, and no step stopped because of it.

## Files touched

- `scripts/drive.sh`: decisions 2, 3 and 10 (the reads in `run_step`, one function after `run_line`, the signal path),
  the header names the `tokens` lines.
- `scripts/gate.sh`: decision 5 (the flags, the usage line, the write before step 2, the role check of step 7 without
  `--turns`, the header).
- `scripts/history.sh`: `--compare` (parsing, usage line, no board query in that mode), the header.
- `scripts/lib/history.awk`: decisions 6 to 9 (reading the two kinds, the sums, the text and JSON, the compare mode).
- `skills/workflow/SKILL.md`: **The pause and the limits**: the gate's usage line; point 4 with `--model` and the
  usage flags and the gate run also without `tool_uses`; "it changes nothing" becomes "it changes nothing on GitHub
  and writes only the launch's line in the slots' record".
- `skills/next/SKILL.md`, `skills/spec/SKILL.md`, `skills/fix/SKILL.md`: the one header sentence that names
  `--role <role> --turns <t>` names `--role <role> --model <model>` with the launch's usage (point 4). They have no
  skip of their own when `tool_uses` is missing (point 4 of the workflow skill holds it), so nothing else changes there.
- `skills/retro/SKILL.md`: step 4's gate call gains `--model <model>` and the usage flags; when the result names no
  `tool_uses` (lines 109 and 110, today "say ... and go on" without the gate) the skill still says the note and now runs
  the gate without `--turns` (decision 5). The other skills that run the gate (`check`, `control`, `story`, `bug`,
  `triage`) launch no role and do not change.
- `README.md`: **Limits and the kill switch** (the gate writes the launch line; the run ledger bullet names the
  `tokens` lines), **How the work went** (the tokens block, `--compare`, the usage line).
- `tests/smoke-drive.sh`, `tests/smoke-gate.sh`, `tests/smoke-history.sh`, `tests/smoke-strays.sh`,
  `tests/test-limits-docs.sh`: the cases under Tests, with the usage assertion of `tests/smoke-gate.sh` line 339 and
  the inline JSON assertions of `tests/smoke-history.sh` lines 314 to 319 and its helper `cell()` (lines 101 to 103)
  changed (Tests, criteria 2 and 5).
  `scripts/strays.sh` and `scripts/lib/strays.awk` do not change (decision 6).
- `tests/fixtures/history/`: `ledger-tokens.tsv`, `expected-tokens.txt`, `expected-tokens.json`,
  `expected-compare.txt`, `expected-compare.json` (new); `expected-text.txt`, `expected.json`, `expected-run.txt`,
  `expected-window.txt`, `expected-boardfails.txt`, `expected-boardfails.json` (the tokens lines and keys).
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 107 (#534): every driver step records the input, output, cache-read and cache-write tokens its headless run reports (its usage and each model of modelUsage) as tokens lines in the slots' record, and every launch of a role records its role, model, turns, tokens and time through the gate's new --model, --tokens and --ms flags as a launch line, a value the harness does not give left empty; history.sh shows the tokens per issue split by the session, the step total and each role, as text and JSON, and compares two periods per issue with --compare <from>..<to> <from>..<to>. An older record is read as before, the previous version skips the new lines, and recording never fails a step. No config key, no marker change.`

The two pull requests of the next section split these files so that each criterion's tests are in one part:

- *Part 1, the record* (criteria 1, 2, 6): `drive.sh`, `gate.sh`, the five skills, the README's run-ledger and gate
  text, `smoke-drive.sh`, the `smoke-gate.sh` cases of criteria 2 and 6 (with the line 339 assertion),
  `test-limits-docs.sh`, and the changelog bullet up to "a value the harness does not give left empty". `Part of
  #534`. Today's `history.awk`, `stages.awk` and `strays.awk` skip the new lines (decision 6), so this part changes no
  output of theirs.
- *Part 2, the history* (criteria 3, 4, 5): `history.sh`, `history.awk`, the README's history section,
  `smoke-history.sh` (with the lines 314 to 319 assertions, the `cell()` helper and the `stages.sh` case), the fixtures, criterion 5's
  previous-reader cases in `smoke-gate.sh` and `smoke-strays.sh` (they run on their own fixtures with lines the test
  appends, so they need nothing of part 2 and hold for part 1's writer too), and the rest of the bullet. Closes the
  issue (decision record 0005).

## Pull requests

1. the record: the driver writes tokens lines and the gate a launch line per launch of a role (criteria 1, 2, 6)
2. the history: tokens per issue in history.sh and --compare of two periods (criteria 3, 4, 5)

## Risks

- **The assumed fields** (Facts). If `usage` already holds the roles' requests, the `session` rows are the whole step
  and the split session/roles reads wrong; if `total_tokens` of a launch is its last context size, the role rows
  understate the roles' spend. The numbers are recorded as reported either way, `step total` (from `modelUsage`) bounds
  them, and the manual check names which holds; Left 2 says what then.
- **A window edge** can split a step: its launches before the edge and its `run` and `tokens` lines after it. `--run`
  and periods that do not cut a night avoid it.
- **The gate now writes** (decision 5): one more append per launch to a file that several slots append to. Lines are
  short single writes with `>>`; iteration 41's retries cover a reader holding the file on Windows. A failed write is a
  note only.
- **The record grows** by about 3 lines per step and one per launch; `history.awk` reads it once.
- **`tool_uses` missing** now still runs the gate (point 4, decision 5): one call that today is skipped, with
  `--issue` its `gh api graphql` query. The gate then makes no turns check, as the skill says, but its other checks
  (pause, epic, cost, minutes) run, so such a launch can now stop the run where today it would not; that is the gate's
  meaning, not a new rule.
- **A project without slots** (no `<root>/.slots`) records no launch (decision 5); its launches show only as missing.

## Size estimate

L (more than 400): about 45 lines in `drive.sh`, 55 in `gate.sh`, 25 in `history.sh`, 230 in `history.awk`, 15 in
the skills, 30 in the README, 85 in `smoke-drive.sh`, 85 in `smoke-gate.sh`, 125 in `smoke-history.sh`, 15 in
`smoke-strays.sh`, 5 in `test-limits-docs.sh`, about 90 fixture lines, 1 changelog line: about 806. Hence two pull
requests.

## Not done

- No token limit and no config key (decision 12); no role, prompt or step of a skill changes what it does.
- No tokens for sessions the driver did not start: their launches are recorded but not counted, and their own session
  tokens are not recorded at all (only the driver sees a headless result).
- No cost per launch (the harness gives none; field 11 stays empty), and no split of the session's tokens by the text
  it read (skill, workflow rules, tool output): the cache-read column is the measure of text read again.
- No transcript is read (the session's or the roles' files under the harness's folders): their format is not a
  documented contract.
- The `--html` page, `stages.sh`, `/status`, the dashboard and the driver's step lines show no tokens; the driver's
  summary shows them only through the history block.
- No web view of a task's events (#523, decision 11).
- No PowerShell file.

## Left

1. **The gate writes** (decision 5) amends iteration 53 decision 3 ("writes nothing"). It was chosen because the gate
   already runs after every launch, so no skill grows and no tool call is added (iteration 41's rule, and the epic's
   aim). The other way is a new script the skills call after each launch, which keeps the gate read-only at the cost of
   one more call per launch, a new script in the README, the layout in `.claude/CLAUDE.md`, the bug form and
   `test-script-help.sh`. The maintainer's approval of this spec takes the amendment.
2. **If the manual check shows the assumptions wrong** (Facts, Risks): when `usage` covers the roles, the `session`
   row is the whole step and the session's own share needs another source; when `total_tokens` is not a sum, the role
   rows show a context size, not a spend. Either is for the maintainer to settle in a follow-up story, not a change in
   this one; the record keeps the raw numbers, so the history can be recomputed from it.
3. **#523** could not be read beyond its summary; decision 11 is what it can build on, taken from the code.
