# Iteration 157: every event of a run is one record of a versioned schema

Status: draft, awaiting approval (#735)

Story #735, epic #733 (the event record of the four things a factory needs). A new data file, `schema/events.json`,
lists the twelve kinds of event the slots' record holds today, each with its fields, and carries the version `2`. A new
command, `scripts/event.sh`, appends an event (`--append`) and reads the record (`--read`); every bash writer of the
record goes through it, and the companion's one writer goes through `companion/events.py`, which follows the same
schema file. Each event is written twice: as a line of the new file `<worktrees.root>/.slots/events.tsv`, which names
the schema version, the run and the issue, and as the line of `ledger.tsv` the previous version writes and reads, byte
for byte. `stages.sh`, `history.sh`, `retro.sh` and the companion's sync (and the grant's own read) read the record
through the reader. A lint section fails on a script that writes a line of the record any other way. Changes
`schema/events.json` (new), `scripts/event.sh` (new), `companion/events.py` (new), `scripts/slot.sh`, `scripts/gate.sh`,
`scripts/drive.sh`, `scripts/retro.sh`, `scripts/pick.sh`, `scripts/lib/grant.sh`, `scripts/stages.sh`,
`scripts/history.sh`, `companion/grant.py`, `companion/sync.py`, `tests/lint.sh`, `tests/check.sh`, `README.md`,
`.claude/CLAUDE.md`, `CHANGELOG.md` and the tests named under "Files touched".

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. No status, gate or label changes.
- *A new, renamed or removed config key*: no. The record's folder is the one of `worktrees.root`, as today.
- *A change to the slot marker format*: no. The markers and the claim are untouched. The issue's agent notes name "a
  change of a line's format" a trigger too: no line of `ledger.tsv` changes either, its kinds, its 11 fields and every
  value stay as the previous version writes them (decision 3). The new file `events.tsv` is new, not a changed format.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: nothing under
`skills/`, `agents/` or `hooks/` changes. The skills call the same scripts with the same arguments.

**Shells.** `scripts/event.sh` and every changed script are bash and run in bash on Linux and macOS (bash 3.2) and in
Git Bash on Windows (decision record 0004): awk without GNU extensions under `LC_ALL=C`, no `jq`, no `date -d`, the
JSON read with `scripts/lib/json.sh`. The Python is in `companion/` only, version 3.9 with its standard library
(decision record 0011); no script needs it. Smoke steps: the new `tests/smoke-event.sh`, and new cases in
`smoke-slot.sh`, `smoke-gate.sh`, `smoke-drive.sh`, `smoke-retro.sh`, `smoke-pick.sh`, `smoke-stages.sh`,
`smoke-history.sh`, `smoke-companion.sh` and `smoke-check.sh`.

## Facts this rests on

Read on commit `dc43ae6` (main).

- Every line of `ledger.tsv` has 11 tab-separated fields, the kind in field 1 and the UTC stamp `YYYY-MM-DDTHH:MM:SSZ`
  in field 2 (iteration 41 decision 2, kept by iterations 53, 100, 107, 143 and 148). The kinds and their writers:
  `take`, `step`, `free` (`slot.sh`, function `record` and the take at line 1064); `run`, `tokens` (`drive.sh`,
  `run_line`, `token_lines`); `launch` (`gate.sh` line 186); `retro` (`retro.sh` line 127); `stop`, `stop-end`,
  `grant-use`, `grant-end` (`lib/grant.sh` `grant_append`, called by `gate.sh`, `pick.sh` and `drive.sh`); `grant`
  (`companion/grant.py`, which opens the file itself). Every bash writer but `grant.py` goes through `ledger_append`
  of `scripts/lib/ledger.sh`.
- No line names its run. Only the driver's lines (`run`, `tokens`, and field 3 of `launch`, `stop`, `grant-use`) carry
  the driver step's start; an interactive session's lines carry nothing that ties them together.
- The previous version's readers require exactly 11 fields: `lib/stages.awk` line 57, `lib/grant.sh` `grant_read`,
  `companion/tasks.py` lines 101 and 185, and `history.awk` (iteration 107 decision 1: a `run` line with more fields is
  malformed). So a 12th field in `ledger.tsv` would lose lines in the previous version, and the run cannot go there.
- The readers named by criterion 6: `stages.sh` passes the file to `lib/stages.awk`; `history.sh` passes its path to
  `lib/history.awk` as `H_LEDGER`; `retro.sh` passes it to `lib/retro.awk` as `RT_LEDGER`; `companion/sync.py`
  `local_part` copies each complete line into the table `record` (`record_rows`: number, kind, stamp, text), which
  `companion/tasks.py` parses. `companion/grant.py` reads it with `record_rows` too.
- Other readers of `ledger.tsv`: `lib/grant.sh` (for `gate.sh`, `pick.sh`, `resume.sh`, `drive.sh`), `gate.sh` (the
  cost and the minutes), `pick.sh`, `resume.sh`, `strays.sh`.
- Windows Python cannot start a shell script (iteration 140, Tests), so the companion cannot call `scripts/event.sh`.
- Decision record 0013 names "the event record of #735" as a local implementation of the engine's `Store` and keeps
  "the slot markers and the ledger" as they are.
- The lint section "the stage record is wired" (`tests/lint.sh` line 1038) requires the text `ledger.tsv` in
  `scripts/slot.sh` and forbids it in `skills/`.

## Decisions

1. **The schema file.** `schema/events.json`, a JSON object:
   - `"version": 2`. Version `1` is the line of `ledger.tsv` as iterations 41 to 150 define it; the schema's
     `"previous"` member says so in one sentence. A later change to a kind's fields raises the version.
   - `"common"`: the five fields every event has, in this order: `version`, `kind`, `stamp`, `run`, `issue`, each with
     a description.
   - `"kinds"`: one member per kind, with `"description"`, `"issue"` (the name of the field that holds the event's
     issue, or `null`) and `"fields"`: an array of exactly 9 entries, the positions 3 to 11 of the kind's `ledger.tsv`
     line in order. An entry is `null` for a position the kind leaves empty, else an object with `"name"`, `"type"`
     and `"description"`, and for type `word` also `"words"`.
   - The types: `whole` (empty or 1 to 15 digits), `list` (empty or whole numbers joined by `,`), `stamp` (empty or
     `YYYY-MM-DDTHH:MM:SSZ`), `word` (empty or one of `words`), `text` (any value). No value of any type holds a tab, a
     carriage return, a line feed, another C0 control character or DEL.
   - The twelve kinds, positions 3 to 11 (`-` is `null`), and the issue field:

     | Kind | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | Issue |
     |---|---|---|---|---|---|---|---|---|---|---|
     | `take` | slot whole | branch text | name word `take` | - | - | - | from stamp | to stamp | - | null |
     | `step` | slot whole | branch text | step text | skill text | role text | criterion text | round text | - | issue whole | issue |
     | `free` | slot whole | branch text | name word `released` `reaped` `abandoned` | - | - | pr whole | from text | to text | issues list | issues |
     | `run` | driver stamp | step whole | prompt text | issues list | ended text | from stamp | duration text | cost text | turns text | issues |
     | `tokens` | driver stamp | step whole | issues list | source word `usage` `model` | model text | input whole | output whole | cacheRead whole | cacheWrite whole | issues |
     | `launch` | stepStart stamp | slot text | role text | model text | turns whole | tokens whole | ms whole | issue whole | cost text | issue |
     | `retro` | started stamp | scope word `code` `ci` `both` | epic whole | filed whole | - | - | - | - | - | null |
     | `stop` | stepStart stamp | slot text | word word (the nine words of `gate.sh --stopped`) | - | text text | - | - | - | issue whole | issue |
     | `stop-end` | - | stopAt stamp | - | - | - | - | - | - | issue whole | issue |
     | `grant` | who text | stopAt stamp | word word (the same nine) | - | - | - | - | - | issue whole | issue |
     | `grant-use` | stepStart stamp | grantAt stamp | - | - | - | - | - | - | issue whole | issue |
     | `grant-end` | - | grantAt stamp | - | - | - | - | - | - | issue whole | issue |

     The descriptions come from the specs that defined each kind (iterations 41, 53, 100, 107, 143 and 148); the types
     are no stricter than what the writers write today, so no event a writer writes today is refused.

2. **The line of `events.tsv`.** UTF-8 without a byte order mark, LF, one event per line, exactly 14 tab-separated
   fields, none quoted, an absent value empty: 1 the version the line was written in (`2`), 2 the kind, 3 the stamp,
   4 the run, 5 the issue (1 to 999999999 in digits, or empty), 6 to 14 the kind's positions 3 to 11. So fields 6 to 14
   are fields 3 to 11 of the `ledger.tsv` line, and the *ledger form* of an event is the line `kind TAB stamp TAB
   <fields 6 to 14>`. The file is `<worktrees.root>/.slots/events.tsv`, beside `ledger.tsv`, append-only: no script
   rewrites, truncates or deletes it.

3. **The append: `event.sh --append <kind> --slots <folder> [--run <id>] [--issue <n>] [--stamp <stamp>]
   [<name>=<value>]...`.** `<folder>` is the `.slots` folder the writer uses today (it resolves it as today, so the
   command reads no configuration). Each `<name>=<value>` sets one named field of the kind (split at the first `=`); a
   field not given is empty. The command:
   - refuses, with exit 2, one line `event: <reason>` on standard error and nothing written, when: the kind is not in
     the schema; a name is not a field of the kind or is given twice; a value breaks its type (decision 1); `--issue`
     is not 1 to 999999999 in digits; `--run` breaks decision 4; `--stamp` is not a stamp; `<folder>` is not given.
     A usage error is exit 2 with the usage line;
   - takes the stamp from `--stamp`, else from `ledger_clock` and `ledger_stamp` (so `NIGHTMILL_CLOCK_FILE` moves it);
   - takes the issue from `--issue`, else from the kind's issue field when it holds exactly one whole number, else
     empty;
   - when `<folder>` does not exist, writes nothing, prints `event: the record was not written (no folder <folder>)`
     and exits 1; it never creates the folder (the writers that create it today keep doing so before the call);
   - appends the `events.tsv` line, then the ledger form to `ledger.tsv`, each in one write with the retries of
     `ledger_append` (21 tries, 0.25 s apart); after a write that still fails it prints
     `event: the record was not written (<first line of the error>)` and exits 1 (a failed first write skips the
     second); else exit 0. It prints nothing on standard output.

   `ledger_append` moves its body into `event.sh` and is removed from `lib/ledger.sh`. Each writer keeps every text it
   prints today: where it reworded a failed write of `ledger_append` (`slot: the record was not written (...)`, `gate:
   the launch was not recorded (...)`, `drive: the run ledger was not written (...)`, `drive: the token record was not
   written (...)`, `retro: ... not written (...)`, the `GRANT_WHY` of `grant_append`), it rewords exit 1 and 2 of
   `event.sh` the same way, the `event: ` prefix and the `the record was not written (`/`)` frame stripped as today's
   prefix is. No writer's exit code or standard output changes.

4. **The run.** A run id matches `^[A-Za-z0-9][A-Za-z0-9._:@-]{0,79}$` and does not start with `v1-` (the reader's,
   decision 6). The command takes, in this order: `--run`; the environment variable `NIGHTMILL_RUN` when it matches;
   else `interactive`. A set `NIGHTMILL_RUN` that does not match is a refusal (exit 2).
   - The driver sets `NIGHTMILL_RUN=drive-<the driver run's start stamp>-<k>` (for example
     `drive-2026-12-31T16:50:40Z-3`) in the environment of step `k`'s `claude -p`, beside `NIGHTMILL_RUN_STARTED`, and
     passes the same id with `--run` for its own `run`, `tokens` and `stop` events of that step. Its own gate call
     (`drive.sh` line 730) unsets it as it unsets `NIGHTMILL_RUN_STARTED`. So every event of a driver step, the
     launches, steps and claims its session writes included, names that step's run.
   - The companion's `grant` line names the run `page` (the maintainer's act on the page, not a run's).
   - Every other event (an interactive session, `/nightmill:retro`) names `interactive`: such a session has no id
     today. The engine (#551), which starts every run, sets `NIGHTMILL_RUN` for each of them.

5. **The writers.** Each one appends through `event.sh --append` with the field names of decision 1 and the values it
   writes today, so each `ledger.tsv` line is byte for byte the line of today:
   - `slot.sh`: `take`, `step`, `free`, with `--slots "$state"`; `--issue` the take's `--issue` (take), the report's
     issue (step, already field 11), the marker's issue read before the freeing (free) when it has one.
   - `gate.sh`: `launch` (when `.slots` exists, as today); `stop` and `grant-end` through `grant_append`.
   - `drive.sh`: `run`, `tokens`, and `stop` through `grant_append`, each with `--run` of decision 4.
   - `retro.sh --record`: `retro`.
   - `pick.sh`: `grant-use`, `grant-end`, `stop-end`, `stop` through `grant_append`.
   - `lib/grant.sh`: `grant_append RECORD KIND FIELD3 FIELD4 WORD TEXT ISSUE` keeps its signature and return values and
     calls `event.sh --append` with `--slots` the folder of `RECORD` and the named fields of the kind.
   - `companion/grant.py`: through `companion/events.py` `append(folder, kind, fields, run, issue, stamp=None)`, run
     `page`. `events.py` reads `schema/events.json` from the plugin (`<companion>/../schema/events.json`) and applies
     decisions 1 to 4 the same way; its refusal raises `grant.Refused` with the reason, so the page shows it as it
     shows a refusal today. Its guard for a last line without a line feed (`grant.py`) applies to both files.

6. **The reader: `event.sh --read --slots <folder> [--form events|ledger]`.** It reads `events.tsv` (E) and
   `ledger.tsv` (L) of the folder (a missing file is an empty one; one that exists and cannot be read is exit 2 with
   `event: cannot read <path>`), and pairs each event with its twin:
   - An event of E is *valid* when it has 14 fields, field 1 is `2`, field 3 a stamp, field 4 a run id, field 5 empty
     or an issue, and its kind is in the schema. Others are skipped.
   - L is walked top to bottom. A line of L whose text (one trailing carriage return removed) equals the ledger form of
     a valid event of E not yet paired is that event's twin: it pairs with the first such event in E's order. Each
     event pairs with at most one line, each line with at most one event.
   - The output, in L's order: for a paired line its event; for an unpaired line the line itself, read as an event of
     version `1`. After L, the valid events of E left unpaired, in E's order (an event whose `ledger.tsv` write
     failed, or a `ledger.tsv` the maintainer deleted).
   - `--form ledger` prints each output entry as a `ledger.tsv` line: an unpaired line of L exactly as it is in the
     file (a malformed one too, so each reader keeps counting its malformed lines), an event as its ledger form. A
     last line of L without a line feed is printed as it is, last. It prints nothing on standard error.
   - `--form events` (the default) prints each output entry as a line of decision 2: an event as it is; an unpaired
     line of L that has 11 fields, a stamp in field 2 and a kind of the schema as `1`, its kind, its stamp, the run
     `v1-<its line number in L>`, the issue by the rule of decision 3, its fields 3 to 11. Lines of either file that
     are skipped are counted, and one line per file with a count goes to standard error:
     `event: skipped <k> malformed lines of <path>`.
   - Exit 0, also with both files missing (no output).

   `companion/events.py` `read(folder, form)` gives the same entries in the same order and the same text.

7. **The readers.** `stages.sh`, `history.sh` and `retro.sh` (its `due` mode) run `event.sh --read --slots <folder>
   --form ledger` into a temporary file and give that file to their awk program where they give `ledger.tsv` today;
   the path in their messages (`skipped <k> malformed lines of <path>`, `cannot read <path>`) stays the path of
   `ledger.tsv`. A record that does not exist stays the case it is today (no line read). `companion/sync.py`
   `local_part` and `companion/grant.py` build their rows from `events.read(folder, "ledger")`, numbered by position
   from 1, with the rule of `record_rows` kept: a last line without a line feed waits for the next sync. With a
   `ledger.tsv` that holds every twin, each reader's input is the file of today, so each prints what it prints today;
   the awk programs, `companion/tasks.py` and the table `record` do not change. The ledger form keeps them unchanged;
   a later story may move them to the events form.

8. **The lint section `== the event record is the one way to write`**, run by `bash tests/lint.sh --event-record` and
   in the full run. A *comment line* is a line whose first character that is not a space or a tab is `#`; the section
   never looks at one. It fails, naming the file and the line, on:
   - a line of a `*.sh` file under `scripts/` or `hooks/` but `scripts/event.sh`, not a comment line, that holds the
     word `ledger_append` (not preceded or followed by a letter, a digit or `_`);
   - a line of such a file, not a comment line, with an output redirection whose target names the record: an operator
     `>` or `>>` that is not preceded by a digit, `&` or `<` and not followed by `&`, then any spaces or tabs, then a
     word (up to the next space, tab, `;`, `|`, `&` or `)` outside quotes, its quotes kept) that contains `ledger.tsv`
     or `events.tsv`, or the variable `$ledger`, `${ledger}`, `$record` or `${record}` (the names the writers give the
     file today) not followed by a letter, a digit or `_`. So `> "$ledger"` and `>> "$root/.slots/ledger.tsv"` fail;
     `> "$ct"`, `>/dev/null`, `2>&1`, an argument `"$ledger_s"` and a comment naming `<worktrees.root>/.slots/ledger.tsv`
     pass;
   - a `*.py` file under `companion/` but `companion/events.py` that, on lines that are not comment lines and do not
     start (after spaces) with `"""`, both names `ledger.tsv` or `events.tsv` and has a call `open(` whose mode string
     holds `a`, `w`, `x` or `+`; it names the line of that call (the name and the call sit on different lines in
     `grant.py` today). `sync.py`, which names `ledger.tsv` and opens files only with `"rb"`, passes; `store.py`, which
     opens its own file with `"ab"` and names neither, passes.
   The section "the stage record is wired" names `scripts/event.sh` where it names `scripts/slot.sh` for the text
   `ledger.tsv`, and forbids `events.tsv` in `skills/` as it forbids `ledger.tsv`. The lint is textual; it catches the
   forms the record is written in today, not every form a script could invent (Risks).

9. **Delivered in three pull requests** (decision record 0005), so each stays reviewable: the schema, the command and
   the companion's module first, with no caller; then every writer and the lint; then the readers.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A schema file lists every kind of event with its fields and carries a version | Decision 1 |
| 2 | Every event names its run and, where there is one, its issue | Decisions 2, 3 (the issue), 4 (the run), 6 (`v1-<n>` for a line of the previous version) |
| 3 | Every writer appends through one command, which refuses an event the schema does not know | Decisions 3, 5 (and Left, for the companion) |
| 4 | The lint fails when a script writes a line of the record any other way | Decision 8 |
| 5 | `ledger.tsv` keeps the lines the previous version reads, and the previous version's lines are still read | Decisions 2, 3 (the ledger form, byte for byte), 6 (unpaired lines read as version 1) |
| 6 | The stages, the history, the retrospective and the companion's sync read the events through one reader and print what they print today | Decisions 6, 7 |

## Tests

- Criterion 1: `smoke-event.sh` case `schema`: `schema/events.json` parses, `version` is `2`, the twelve kinds of
  decision 1 and no other are listed, each with 9 field entries, each non-null entry with a name, a type of the five
  and a description, `word` entries with `words`, and the `issue` member naming a field of the kind or `null`.
- Criterion 2: `smoke-event.sh` cases `run`: no `--run` and no `NIGHTMILL_RUN` → field 4 `interactive`;
  `NIGHTMILL_RUN=drive-2026-12-31T16:50:40Z-3` → that id; `--run x` beats the variable; `NIGHTMILL_RUN=v1-3`,
  `NIGHTMILL_RUN='a b'` and `--run ''` → exit 2, nothing written. `issue`: a `launch` with `issue=21` → field 5 `21`;
  a `run` with `issues=12,13` → field 5 empty, with `issues=12` → `12`; a `take` with `--issue 7` → `7`; `--issue 0` →
  exit 2. `read old`: a `ledger.tsv` of the fixture `tests/fixtures/events/v1/` (every kind of decision 1, one
  malformed line, one unknown kind) and no `events.tsv` → `--form events` prints each good line as version `1` with
  run `v1-<line>` and the issue of decision 3, and `event: skipped 2 malformed lines of <path>`. `smoke-drive.sh` case
  `run id`: the fake `claude` writes its environment; `NIGHTMILL_RUN` is `drive-<start stamp>-1` for step 1, and the
  step's `run` and `tokens` events in `events.tsv` name the same run.
- Criterion 3: `smoke-event.sh` cases `refuse`: an unknown kind, an unknown name, a name twice, `slot=x` on a `take`,
  `name=other` on a `free`, a value with a tab and one with a line feed, `--stamp 2026-12-31`, no `--slots` → each exit
  2 with one `event:` line and neither file changed. `append`: one event of each kind → one `events.tsv` line of 14
  fields and one `ledger.tsv` line, equal to the expected lines of `tests/fixtures/events/expected/`; a missing folder
  → exit 1 and the note; a ledger file that cannot be written → exit 1 with the note after the tries, the `events.tsv`
  line written. `smoke-companion.sh` case `events agree`: `events.append` gives byte for byte the lines `event.sh`
  gives for the same twelve events and refuses the same refusals (skipped where Python 3.9 is missing, as the file
  is); the grant of the page writes its `grant` line with run `page` in `events.tsv` and the same `ledger.tsv` line as
  before. The existing cases of `smoke-slot.sh`, `smoke-gate.sh`, `smoke-drive.sh`, `smoke-retro.sh`,
  `smoke-pick.sh` and `smoke-companion.sh` that read `ledger.tsv` pass unchanged, and each gets an assertion that the
  `events.tsv` twin of each line it checks is there.
- Criterion 4: `smoke-check.sh` case `event record lint`: on a small copy of the repository, `bash tests/lint.sh
  --event-record` passes; adding a script with `printf '%s\n' "$l" >> "$root/.slots/ledger.tsv"` fails naming it and
  the line; one that calls `ledger_append` fails; a `companion/x.py` with `open(os.path.join(f, "events.tsv"), "ab")`
  fails; a script with only the comment `# appends to <worktrees.root>/.slots/ledger.tsv (ledger_append)`, the line
  `f "$ledger_s" >/dev/null 2>&1` and the line `printf '%s\n' "$x" > "$ct"` passes. The full lint passes on the tree
  of part 2 and later (the section comes with part 2, which removes the last call of `ledger_append`).
- Criterion 5: `smoke-event.sh` case `ledger form`: the `ledger.tsv` line of each appended event equals the line the
  previous version's writer wrote for the same values (the expected lines are copied from the current smoke tests'
  expectations). `read pairs`: a fixture with v1 lines, then events with their twins, then one event without a twin
  and one v1 line written between two events → `--form ledger` prints the ledger file, then the event without a twin;
  `--form events` prints the paired events with their runs, the v1 lines as version `1`, the unpaired event last; two
  identical ledger lines and one event → one paired, one read as version `1`. `deleted ledger`: only `events.tsv` →
  every event, in order.
- Criterion 6: `smoke-stages.sh`, `smoke-history.sh`, `smoke-retro.sh` and `smoke-companion.sh` keep every expected
  output and pass unchanged, reading through the reader. Each gets a case `with events`: the fixture's ledger lines
  written again through `event.sh --append` into an empty folder (both files) → the output is byte for byte the
  expected output of the fixture; and a case `no ledger twin`: one fixture line only in `events.tsv` → it is counted
  as if it stood at the end of `ledger.tsv`.

No manual check of `verification.manualCheckPaths` applies. The issue's verification is the maintainer's: before the
first part merges, run `stages.sh --last 5` and `history.sh` (text) on the maintainer's machine and keep the output;
after the last part, run one story and one bug with the driver, and run both again: the lines of the earlier runs are
the same, and the new runs show as before; `event.sh --read --slots <folder>` shows the new runs' events with
`drive-...` runs.

## Files touched

- `schema/events.json` (new): decision 1.
- `scripts/event.sh` (new): `--append`, `--read`, `-h`/`--help`; decisions 2 to 4 and 6.
- `companion/events.py` (new): `append` and `read`, decisions 2 to 6 from the same schema file.
- `scripts/lib/ledger.sh`: `ledger_append` removed (moved into `event.sh`); the header names `event.sh`.
- `scripts/slot.sh`: `record` and the take call `event.sh --append`; the header's "Record" paragraph names the
  command and `events.tsv`.
- `scripts/gate.sh`: the launch through `event.sh`; the header names it.
- `scripts/drive.sh`: `NIGHTMILL_RUN` set for each step and unset for its gate call; `run_line` and `token_lines`
  through `event.sh --run`; its `stop` through `grant_append` with the run.
- `scripts/retro.sh`: `--record` through `event.sh`; `due` reads through the reader.
- `scripts/pick.sh`: no change of its calls (they go through `grant_append`); the header names the record's command.
- `scripts/lib/grant.sh`: `grant_append` calls `event.sh --append`; signature and returns unchanged.
- `scripts/stages.sh`, `scripts/history.sh`: read through `event.sh --read --form ledger`.
- `companion/grant.py`: appends with `events.append`, reads with `events.read`.
- `companion/sync.py`: `local_part` reads with `events.read`.
- `tests/smoke-event.sh` (new); `tests/fixtures/events/` (new: `v1/`, `expected/`, the pairing fixtures).
- `tests/smoke-slot.sh`, `tests/smoke-gate.sh`, `tests/smoke-drive.sh`, `tests/smoke-retro.sh`, `tests/smoke-pick.sh`,
  `tests/smoke-stages.sh`, `tests/smoke-history.sh`, `tests/smoke-companion.sh`, `tests/smoke-check.sh`: the cases of
  "Tests".
- `tests/lint.sh`: the section and flag of decision 8; the section "the stage record is wired" as decision 8 says; the
  header's flag list.
- `tests/check.sh`: `add bash smoke-event.sh`; `map scripts/event.sh` and `map schema/events.json` to
  `smoke-event.sh` and the smoke tests of the writers and readers; `map companion/events.py` to `smoke-companion.sh`.
- `README.md`: a row for `scripts/event.sh` in the table of scripts ("Appends one event of a run to the slots' record,
  `events.tsv` and `ledger.tsv`, as `schema/events.json` describes it, and reads the record back; every script that
  records goes through it"), and in "Where a story's time went" one sentence that the record is `events.tsv` with its
  `ledger.tsv` lines and that `NIGHTMILL_RUN` names a driver step's run.
- `.claude/CLAUDE.md`: `event` in the list of `scripts`, `events.py` in the list of `companion`, `events.json` beside
  `nightmill.schema.json` under `schema`.
- `CHANGELOG.md`, under `Unreleased`, one bullet per part:
  - `- Iteration 157 (#735), part 1: schema/events.json lists every kind of event of the slots' record with its fields and carries the version 2; scripts/event.sh --append writes an event, with its run and issue, to <worktrees.root>/.slots/events.tsv and its unchanged line to ledger.tsv, refusing an event the schema does not know, and --read reads both files back, the previous version's lines included; companion/events.py does the same for the companion. Nothing calls them yet. No config key.`
  - `- Iteration 157 (#735), part 2: every script that writes the slots' record, and the companion's grant, goes through scripts/event.sh (companion/events.py); the driver names each step's run in NIGHTMILL_RUN; ledger.tsv gets the same lines as before, and the lint fails on a script that writes the record any other way.`
  - `- Iteration 157 (#735), part 3: stages.sh, history.sh, retro.sh and the companion's sync read the slots' record through scripts/event.sh --read (companion/events.py) and print what they printed before.`

## Pull requests

1. The schema file, `scripts/event.sh` and `companion/events.py`, with no caller (criteria 1, 2)
2. Every writer through the command, the driver's run id and the lint section (criteria 3, 4, 5)
3. The stages, the history, the retrospective and the companion's sync read through the reader; closes #735 (criteria 6)

## Risks

- **A refused event is a lost line.** A writer whose value breaks its type would lose a line it writes today. The
  types of decision 1 are no stricter than today's values, and the smoke tests of every writer keep their expected
  `ledger.tsv` lines; a refusal is a note on standard error and never changes a writer's exit code.
- **The two files can drift.** A failed second write leaves an event without its twin, or a line without its event;
  the reader shows both (decision 6), so nothing is lost, and the pairing is by text, so it holds when the previous
  version writes lines in between (another session on the previous release).
- **Two runtimes, one rule.** `event.sh` and `events.py` implement the same rules; the `events agree` case compares
  them byte for byte, and CI runs it on all three systems.
- **Speed.** Every recorded line now starts one more bash process that reads the schema (tens of milliseconds, more
  in Git Bash). The record is written a few dozen times per run, so the run is not measurably slower; the readers'
  pass over both files is one awk program, linear in the lines.
- **The lint is textual.** It catches `ledger_append` and redirections to the record's names; a script that hides the
  path in another variable would pass. Review catches that; the section's comment says so.
- **Rollout.** A machine on the previous release keeps writing only `ledger.tsv`; its lines are read as version 1.
  The previous version ignores `events.tsv`. Going back to the previous release loses nothing it reads.

## Size estimate

L: about 1,150 changed lines. `schema/events.json` 170, `scripts/event.sh` 230, `companion/events.py` 150, the writers
110, the readers 40, the lint 50, the tests and fixtures 350, the README, `.claude/CLAUDE.md` and the changelog 50.
Part 1 about 600, part 2 about 350, part 3 about 200.

## Not done

- The slot markers, the stop record's meaning, and the results file of a pull request body (`pr-body.sh`) stay where
  and as they are; the issue's Context names them as places a run keeps state, but no criterion asks to move them
  (Left).
- The other readers of `ledger.tsv` (`lib/grant.sh` for `gate.sh`, `pick.sh`, `resume.sh` and `drive.sh`, the cost and
  minutes of `gate.sh`, `strays.sh`) keep reading the file directly, which still holds every line.
- The awk programs, `companion/tasks.py` and the companion's table `record` keep the ledger form; nothing reads the run
  yet but `event.sh --read --form events`.
- An id for an interactive session's run (it names `interactive`); the engine (#551) gives every run one.
- No new kind of event, no event moved off the machine, the record not the source of truth in place of the board, no
  removal of the slot markers (the issue's Out of scope).
- No config key.

## Left

- **One command, two runtimes.** Criterion 3 asks for one command. The scripts have one, `scripts/event.sh`; the
  companion's grant cannot start it (Windows Python cannot run a shell script) and gets `companion/events.py`, which
  follows the same schema file and is tested to write the same bytes and refuse the same events. If the maintainer
  reads "one command" strictly, the alternative is to take the grant's write away from the page (it would ask a script
  to write it), which changes iteration 148's page and is a story of its own.
- **The run of an interactive session** is the fixed `interactive` (decision 4). Giving it a real id needs a command
  that starts a run and keeps its id across the session's tool calls; that is the engine's (#551, #559), not this
  story's.
- **The results file and the markers.** The issue's Context names four places; this spec takes in the record's lines
  only. Moving the results file or the markers' state into events would change a format the previous version reads
  (a story trigger) and is not asked by a criterion.
