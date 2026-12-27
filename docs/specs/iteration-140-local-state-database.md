# Iteration 140: the companion keeps a local copy of the board and the slots' record

Status: delivered in iteration 140 (PR #697)

Story #520, epic #518. The first part of the optional companion: `python3 "<plugin>/companion" sync` copies the board's
items, the slots' record and the slot markers into one SQLite file, once or on an interval, and the driver runs it once
after every step when that file exists. Two config keys are added. New: `companion/__main__.py`, `companion/store.py`,
`companion/sync.py` and `tests/smoke-companion.sh`. The other files that change are under "Files touched".

It needs iteration 139 (#519) merged first: that adds decision record 0011 and lets the lint accept `companion/`.

## Story trigger and manual check

Story trigger: a new, renamed or removed config key.

- *A change to the status flow or who sets a status*: no. The sync only reads GitHub.
- *A new, renamed or removed config key*: yes, two new keys, `companion.database` and `companion.syncSeconds`
  (decision 2). The previous version ignores them; its `validate-config` only warns about an unknown key.
- *A change to the slot marker format*: no. The markers are read, never written.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. The issue's own two checks against a real board are under "Tests".

The change in `scripts/drive.sh` is bash and gets its smoke steps in `tests/smoke-drive.sh`; the companion gets
`tests/smoke-companion.sh`. Both run on Linux and macOS and in Git Bash on Windows.

## Facts this rests on

Read on this branch at e4b87f1, and run against this project's board, on 2026-12-27.

- Iteration 139's spec is merged, its implementation is not: there is no `companion/` and no record 0011 yet.
- One GraphQL request for 41 items with their fields and labels and the newest 100 pull requests cost 2 points of the
  5000 an hour. A sync every 300 s is then about 24 points an hour.
- `field(name:)` of a project fails the request when the field does not exist.
- `ledger.tsv` here has 128 KB and about 1550 lines. Two of them repeat an earlier line byte for byte, so the text of a
  line does not identify it. Scripts only append to the file.
- A marker is replaced by a move, so a reader never sees half of one. Its `since` and `reported` are local times without
  a zone; the record's times are UTC.
- `scripts/status.sh` links a pull request to an issue by the rule of iteration 8 and reads the newest 100.
- `scripts/drive.sh` writes a step's record in `run_step`, in `run_line` and `token_lines`; several exits follow.
  A step ended by SIGINT or SIGTERM is recorded in `on_signal` instead, which then posts the summary and exits. A
  cancelled workflow run is killed soon after its signals (iteration 52).

## Decisions

1. **The command.** `sync` runs one sync and ends. `sync --watch` runs one at once, then one every
   `companion.syncSeconds` seconds, counted from the end of the last, until Ctrl-C (exit 130). `-h | --help` prints the
   usage. It runs from any checkout or worktree of the project. The first sync creates the database, which is how a
   project gets the companion (iteration 139, decision 3). `__main__.py` checks for Python 3.9 and `sqlite3` before it
   loads the other files, and turns off bytecode files, so no `__pycache__` appears in the plugin.

2. **The keys.** Both are read from the base branch's configuration by the rule of `scripts/lib/baseconfig.sh`, as the
   driver reads it, so both find the same file.
   - `companion.database`: a string, default `.git/nightmill/state.db`, relative to the main checkout (the parent of the
     common git folder). Absent or empty is the default. Refused, as `notes.file` is (iteration 137, decision 2): an
     absolute path; a folder that does not exist, other than `.git/nightmill`, which is created; a path in the common git
     folder outside its `nightmill/`; a path in the checkout that git does not ignore; a link or anything but a file.
   - `companion.syncSeconds`: a whole number from 60 to 3600, default 300.

   Another value ends the command with exit 2 and one line that names the key. `--watch` reads the keys at its start.

3. **The tables.** `PRAGMA user_version` is 1. A file with another version, or one that is no such database, is left
   alone (exit 2).

   | Table | Key | Columns |
   |---|---|---|
   | `items` | `id`, the project item's id | `type` (`Issue`, `PullRequest`, `DraftIssue`), `number`, `title`, `url`, `status`, `priority`, `area`, `labels` (a JSON array, sorted), `pr_number`, `pr_state` (`open`, `draft`, `merged`, `closed`), `pr_url` |
   | `record` | `line`, the line's number in `ledger.tsv` | `kind` (field 1), `at` (field 2), `text` (the whole line) |
   | `slots` | `slot` | `state`, `pid`, `branch`, `since`, `issue`, `issue_kind`, `skill`, `role`, `step`, `reported`, `marker` (the file's text) |
   | `sync` | `source`: `board` or `local` | `ok_at`, `failed_at`, `reason`, `retry_at` |

   A value that is absent is NULL. The times in `sync` are UTC, `YYYY-MM-DDTHH:MM:SSZ`, from the clock of
   `NIGHTMILL_CLOCK_FILE` when a test sets it. Text from GitHub is stored as it is; whoever shows it must escape it.

4. **The local part comes first** and makes no GitHub call. The paths follow `worktrees.root`, with the default
   `scripts/history.sh` uses.
   - Every complete line of `ledger.tsv` becomes the row of its number; a last line without a line feed waits for the
     next sync. `text` keeps the fields as the scripts wrote them, so a new kind or field needs no new column.
   - Every `slot-<n>.json` becomes a row; a free slot has none. A marker that is not a JSON object gives a row with only
     `slot` and `marker`, as `slot.sh` counts it as busy.
   - A missing file or folder means no rows and is no error. One that exists and cannot be read fails the part.

5. **The board part** sends GraphQL through `gh api graphql`, modelled on the query of `scripts/history.sh`: the items in
   pages of 100, and on the first page the newest 100 pull requests. Archived items are left out. The field names come
   from `board`; a status field the board does not have fails the part, a missing priority or area field gives NULL. The
   linked pull request is the one `/status` would show (iteration 8, "An issue's pull requests are"),
   the rule for spec branches included. More than 20 pages is a failure, because a cut list would look complete.
   All these calls of one sync share one limit of `github.ghTimeoutSeconds`; `gh` never prompts.

6. **What a sync writes.** Each part writes in one transaction, after everything it needs has been read: rows that
   differ are changed, missing ones added and gone ones deleted. A second import of the same state therefore changes no
   row outside `sync`. A part that fails keeps its old rows, and the other part still runs.

7. **The result of a sync** is one row per source, because the board can fail while the local files are fine.
   - Success sets `ok_at` and clears `retry_at`. `failed_at` and `reason` stay: they describe the last failure, which is
     current only when it is later than `ok_at`.
   - Failure sets `failed_at` and `reason`: one line without control characters, at most 300 characters, from `gh`'s
     error or, for a timeout, the text of `scripts/lib/gh.sh`.

   The command prints one line per part: `local: <n> record lines, <m> busy slots`, `board: <n> items`,
   `<part>: failed: <reason>` or `board: waiting: <reason>`. Exit 0 when both parts succeeded, 1 when one failed or
   waits, 2 when it could not start. `--watch` goes on after a failure.

8. **A rate limit.** An error is a rate limit by the rule of `gh_rate_limited`. The sync then makes one
   `gh api rate_limit` call and takes the kind and the reset by the rules of `gh_rate_line` (iteration 130, decisions 1
   and 2), 60 s ahead when no reset is known. `reason` is
   `GitHub rate limit exceeded (<kind>); it resets at <time>` and `retry_at` that time. Until then no sync, whoever
   starts it, calls GitHub: the board part prints `waiting`, exits 1 and leaves its `sync` row as it is, and the local
   part runs as usual. The first sync at or after `retry_at` asks again.

9. **One sync at a time.** A sync holds a system lock on `<database>.sync-lock` (`fcntl`, on Windows `msvcrt`), which the
   system frees when the process ends. Another waits up to 30 s, then ends with exit 1 and `sync: another sync is
   running`; in `--watch` it tries again at the next interval. `--watch` also holds `<database>.watch-lock`, so a second
   one ends at once with exit 1. Neither lock is held between two syncs of the watch or blocks a reader.

10. **The driver.** Every step gets a sync. `run_step` runs it right after `token_lines`, before any exit.
    - A step ended by SIGINT or SIGTERM is synced on the signal path: after `on_signal` has written its records and
      `finish` has printed and posted the summary, just before the exit. The summary comes first because a cancelled
      workflow run may be killed before the sync ends. A signal that arrives after the step but before its sync has
      ended gets the sync there too; a signal with no such step starts none. A second signal does not interrupt it, as
      with the rest of that clean-up.
    - Without the file of `companion.database` nothing happens: no Python is looked for and no line is printed.
    - With it, the first of `python3`, `python` and `py -3` that is 3.9 or later and has `sqlite3` is used; the driver
      looks once per run.
    - The output goes to `sync-<k>.txt` in the run's folder. When there is no Python or the exit is not 0, one line goes
      to standard error: `drive: the companion was not synced: <first failed or waiting line, or the reason>`.
    - Nothing else changes: not the driver's exit code, its limits, its summary or its picks.

11. **The other scripts** do not know the database. `ledger.tsv` and the markers stay the record, no script reads the
    copy, and deleting the file only removes the companion from the project.

12. **The companion's tests** are one bash step, `smoke-companion.sh`, that runs the command and reads the file with
    Python's `sqlite3`. Without a usable Python `tests/check.sh` lists it as SKIPPED, unless `CI` is set: there it runs
    and fails, so CI never passes without it.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A sync command writes the board's items, with status, priority, area, labels and linked pull request, into the local database | Decisions 1, 3 and 5 |
| 2 | The sync imports the slots' record and the slot markers, and importing twice changes nothing | Decisions 3, 4 and 6 |
| 3 | The sync runs on an interval from the configuration and once after every step of the driver | Decisions 1, 9 and 10 |
| 4 | The database records the time of the last successful sync and the reason of the last failed one | Decisions 3 and 7 |
| 5 | A rate limit answer from GitHub makes the sync wait and try later, and is recorded as the reason | Decision 8 |
| 6 | The slots' record stays the file the scripts write; no script needs the database to run | Decisions 10 and 11 |
| 7 | The interval and the database path are configuration keys with a description and a default | Decision 2 |

## Tests

`tests/smoke-companion.sh` (new) works in one throwaway repository with a slot folder, a fixed clock and a fake `gh`. In
Git Bash a `gh.cmd` beside the fake starts it, because Windows Python cannot run a shell script.

- Criterion 1, *board*: two pages of items give the expected rows: an issue with all fields, one without priority, area
  or pull request, a draft, and no archived item. The linked pull request is right for an open one beside a merged one,
  one found by `(#n)` in its title, and a spec branch at Spec review and at In progress. A 21st page is a failure.
- Criterion 2, *local* and *twice*: the record's rows equal the file's lines, two equal lines give two rows, and a last
  line without a line feed comes with the next sync. A finished marker, a claim and a broken marker give their rows; a
  released slot's row goes. After a second sync the dump of all tables but `sync` is byte for byte the same.
- Criterion 3:
  - *watch*: with the lowest interval, 60, and a stand-in for the wait, `--watch` syncs three times and waits 60 s each
    time; a second `--watch` ends with exit 1; a held sync lock gives the line of decision 9. `NIGHTMILL_SYNC_WAITS=<k>`
    is that stand-in, for the tests only: the watch prints its waits instead of sleeping and ends after the k-th.
  - `tests/smoke-drive.sh`, *companion*: with a database and a run of two steps the sync ran twice, each time with that
    step's `run` line in `record`, also when the step ends the run with an error.
  - `tests/smoke-drive.sh`, *companion signal*: SIGTERM during a step, with a database: one sync ran, after the summary
    was posted, with the step's `signal` run line in `record`, and the exit is 143. SIGINT takes the same path.
- Criterion 4, *failure*: a failing `gh` and one that does not answer each set `failed_at` and `reason`, keep `ok_at` and
  the items, and leave the local part at success; the next good sync moves `ok_at` and keeps the reason.
- Criterion 5, *rate limit*: a primary limit records the reason and the reset; a sync before the reset makes no `gh` call
  and leaves the board's `sync` row as it is; one at the reset asks again. A secondary limit waits 60 s.
- Criterion 6: `tests/smoke-drive.sh`: without the database the fake Python is never called, and the output is what
  today's cases expect; with a sync that fails, or no usable Python, the exit code is the same and the one line appears.
  *local* also asserts that `ledger.tsv` and the markers are unchanged.
- Criterion 7: `tests/smoke-validate.sh` accepts both keys and reports 59 and a string for `syncSeconds`.
  `smoke-companion.sh`, *keys*: the defaults apply, the base branch wins over the working tree, and each refusal of
  decision 2 exits 2 and creates nothing. `tests/lint.sh` compares the default in the schema and the example.

`bash tests/check.sh` is green.

By hand, before the merge, against this project's board:

1. Run `sync` twice and compare two dumps of the tables without `sync`: they are equal while the board does not change.
2. Turn the network off and run it again: exit 1, the reason is in `sync`, and the items are still there.

## Files touched

- `companion/__main__.py` (new): the usage, the Python check, the commands.
- `companion/store.py` (new): the path, the tables, the locks, the writes of decision 6.
- `companion/sync.py` (new): the configuration, the local part, the board part, the watch.
- `scripts/drive.sh`: decision 10, and its header.
- `schema/nightmill.schema.json`: `companion` with both keys, described, with defaults; `syncSeconds` with its bounds.
- `templates/nightmill.example.json`: `"companion": { "database": ".git/nightmill/state.db", "syncSeconds": 300 }`.
- `README.md`: a section on the companion (what it is, that Python 3.9 is needed, both commands, how to remove it), the
  `companion/` row, the row of the configuration table, a sentence under "The driver", and the new test in the list.
- `.claude/CLAUDE.md`: `companion` in the layout.
- `tests/smoke-companion.sh` (new, `100755`), with its fixtures under `tests/fixtures/companion/`.
- `tests/smoke-drive.sh`, `tests/smoke-validate.sh`, `tests/lint.sh`: as under "Tests".
- `tests/check.sh`: the step in name order, its skip, and map lines for `companion/*` and the fixtures;
  `tests/test-gitbash-part-times.sh`: the step's time.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 140 (#520): the optional companion keeps a local copy of the board's items, the slots' record and the slot markers in one SQLite file (.git/nightmill/state.db). python3 "<plugin>/companion" sync refreshes it once, sync --watch every companion.syncSeconds seconds (default 300), and the driver once after every step when the file exists. New keys companion.database and companion.syncSeconds. It needs Python 3.9 or later; a project that never starts it sees no change.`

It is a story trigger and changes `.claude/`, so its pull request is not auto-merged.

## Risks

- **A stale copy looks current.** Every reader must show `ok_at`; the table keeps it per source for that reason.
- **The driver waits for the sync.** With the defaults at most about 150 s in the worst case (30 s for the lock, 60 s for
  the board, 60 s for the rate limit call), usually a few seconds after a step of many minutes.
  After a signal the exit waits as long; a driver killed in that time leaves the step to the next sync.
- **The rules of three bash files exist twice** (the base configuration, the rate limit, the linked pull request), because
  the companion does not call bash. The tests of both sides use the same cases; a change to one must name the other.
- **A label the driver sets after the sync**, when a step breaches a limit, reaches the copy with the next sync.
- **The marker is open while it is read**, which can block a move on Windows for a moment. `slot.sh` retries for 5 s.
- **The check is over its budget.** The new step uses one repository and must stay under 20 s on Linux.
- `schema/nightmill.schema.json` is a hot file: do not implement this beside another story that changes it.

## Size estimate

L: about 950 lines: 430 in `companion/`, 330 in `tests/smoke-companion.sh` and its fixtures, 45 in `scripts/drive.sh`, 80
in the other tests and the check, 65 in the README, the schema and the other files.

## Not done

- No page, no queue, no dependencies and no command that shows the copy; those are other stories of the epic.
- `/status`, the dashboard, the history and the driver's picks still read GitHub and the files.
- No events beyond the lines `ledger.tsv` has today; its lines are not split into columns (#523 builds on them).
- The state of the checks, the issue's text, its comments and its history on the board are not copied.
- A pull request older than the newest 100 is not linked, as in `/status`.
- Nothing starts `--watch` on its own, and there is no service, no webhook and no write to the board.
- `/nightmill:init` does not ask about the companion or install Python.

## Left

- The order is fixed: #519 must be merged before `/next` starts this story, or the lint refuses the Python files.
