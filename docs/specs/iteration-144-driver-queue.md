# Iteration 144: the driver works the issues in the order the maintainer queued them

Status: delivered in iteration 144 (PR #707)

Story #524, epic #518. The companion's database gets a table `queue`, and `python3 "<plugin>/companion" queue` adds,
moves, removes and lists its entries. Each round `scripts/drive.sh` takes the first queued issue that can start, and
picks by priority only when there is none. `scripts/pick.sh --all` also lists Approved stories, so the driver sees every
issue that can start. The files that change are under "Files touched".

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The queue is an order, never an approval: the board status is
  checked when an issue is queued and again at every pick, and neither the command nor the driver sets one.
- *A new, renamed or removed config key*: no. The queue is in the file of `companion.database`. Only the description of
  `companion` in the schema gets a sentence.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. The issue's own check against a test board is under "Tests".

`scripts/drive.sh` and `scripts/pick.sh` stay bash and run on Linux and macOS and in Git Bash on Windows. The Python is
in `companion/` only (decision record 0011).

**Earlier specs replaced in part**, everything else in them stays:

- iteration 52, decisions 2 and 3: a run with a queue has a third step, `/nightmill:fix <n>`, and there a tie does not end
  the run (decisions 6 to 8);
- iteration 53, decision 7: field 5 of a `run` line can also be `/nightmill:fix <n>`, with `<n>` in field 6; decision 8: its
  rules for a `/next N` step also hold for that step (decision 7);
- iteration 114: `--all` was for `fix` only (decision 5);
- iteration 140, decisions 10 and 11: that the driver's picks and summary do not change, that no script reads the
  database, and that deleting it only removes a copy. The queue exists only there.

## Facts this rests on

Read on this branch at 296841c, on 2026-12-28.

- `open_database` accepts a file of version 1 that has more tables than it knows, and a sync writes only its own tables.
  So the previous version still works with a database that has a table `queue`.
- `items` holds what a pick looks at: type, number, status and labels. It is as old as the last sync.
- `pick.sh` leaves out issues that wait for others and names them in `held` records. For stories it prints only the best
  one or the tied ones, not the rest.
- `/nightmill:fix all` reads the board itself and takes Ready bugs by priority, several at once. It takes no list of bugs.
  `/nightmill:fix <n>` takes one, and is a documented headless command.
- No reader of `ledger.tsv` looks at the prompt in field 5 of a `run` line.

## Decisions

1. **The table.** `queue` has two columns: `issue INTEGER PRIMARY KEY` and `position INTEGER NOT NULL`. Positions are 1 to
   `k` without gaps; every change rewrites them in one transaction. `PRAGMA user_version` stays 1. `open_database` creates
   the table when it is missing, in an old database too. A sync never changes it.

2. **The command.** It runs from any checkout or worktree. `<n>` and `<p>` are 1 to 9 digits and do not start with 0.

   | Call | Does | Line on standard output |
   |---|---|---|
   | `queue add <n>` | puts the issue at the end | `queue: #<n> added at position <p> of <k>` |
   | `queue move <n> <p>` | puts it at position `<p>`; the others close up | `queue: #<n> moved to position <p> of <k>` |
   | `queue remove <n>` | takes it out | `queue: #<n> removed; <k> left` |
   | `queue list` | prints the queue | below |
   | `queue list --porcelain` | the same for scripts | one number per line in order; nothing when empty |

   - `queue list` prints `queue: <k> issues, titles and statuses as of <ok_at>`, with `ok_at` of the board's `sync` row,
     then per entry `<p>. #<n> "<title>": <status>, <priority>`, or `<p>. #<n>: not on the board`. Without a status or a
     priority it says `no status` or `no priority`. An empty queue is `queue: empty`.
   - Text from the board is printed as one line without control characters.
   - Only `add` calls GitHub. `move`, `remove` and `list` do not wait for a running sync.
   - Exit 0: done. Exit 1: refused or failed, with one line on standard error and the queue unchanged. Exit 2: it could not
     start, or a usage error.
   - Without a database every call ends with exit 2 and `queue: there is no database yet; run companion sync first`, and
     creates nothing. The first sync stays the only thing that creates it.

3. **What can be queued.** `queue add` first refuses an issue that is already queued. Then it runs the board part of a
   sync, so that a status set a moment ago counts, with that part's rules for the lock, the timeout, the rate limit and the
   `sync` row. Then it checks and adds in one transaction. The first reason that fits is printed after `queue: refused: `:

   | Case | Reason |
   |---|---|
   | already queued | `#<n> is already in the queue, at position <p>` |
   | no item of type `Issue` with this number | `#<n> is not an issue on the board` |
   | it has `labels.epic` | `#<n> is an epic; only a story at <Approved> or a bug at <Ready> can be queued` |
   | it has `labels.bug` and is not at Ready | `#<n> is a bug at <status>; a bug can be queued only at <Ready>` |
   | it has no `labels.bug` and is not at Approved | `#<n> is a story at <status>; a story can be queued only at <Approved>` |

   - `<Ready>` and `<Approved>` are the names in `board.statuses`; an issue without a status is at `no status`. "Story" is
     every issue without the two labels, as in `pick.sh`.
   - `move` and `remove` refuse `#<n> is not in the queue`; `move` also `position <p> is not from 1 to <k>`.
   - When the board cannot be read: `queue: failed: the board could not be read: <reason>`. Nothing is queued on old data.
   - An issue that waits for another one can be queued. The driver passes over it until it is free.

4. **The driver reads the queue once per round**, right after the board, with `queue list --porcelain`. A change made
   during a step therefore counts at the next pick and never interrupts the step.
   - Without the file of `companion.database` no Python is looked for and nothing is printed.
   - Python is found as for the sync, once per run.
   - When there is no Python, the exit is not 0 or a line is not a number, this round picks by priority as today, a tie
     included unless the run already has a queue. Standard error gets
     `drive: the queue was not read: <reason>; this pick goes by priority`, once per run for each different reason. The
     exit code does not change (decision record 0011).

   **A run has a queue** from the first read that finds an entry until its end, also after the queue has become empty.
   Until then every round makes exactly today's picks and calls.

5. **`pick.sh --all` for `next`.** `--skill next --all` prints every Approved story that can start, by rank, then by number,
   and never a tie: the form and exit codes of `--skill fix --all`. With `--porcelain` its records start with `story`.
   `--all` with `spec` stays a usage error.

6. **The pick of a run with a queue.** Each round calls `pick.sh` for the bugs and for the stories, both with `--all`,
   `--from`, `--porcelain`, `--no-gate` and `--except <tried>`. An issue in either answer *can start*. Then:
   1. The driver walks the queue from its start. It passes over an entry that cannot start (decision 9) and takes the first
      one that can, a bug or a story.
   2. When no entry can start, it goes on as today with the issues that can start: `/nightmill:fix all` when there is a bug,
      else the story of the best priority. When several stories share that priority it takes the lowest number and prints
      `drive: a tie of priorities (<priority>) among #<a>, #<b>: #<a> is taken, the lowest number (this run has a queue)`.
   3. When nothing can start, the run ends with today's reasons.

   So a queued story runs before a Ready bug that is not queued.

7. **The step of a queued issue** is `/nightmill:next <n>` for a story and `/nightmill:fix <n>` for a bug. Both get what
   `/next` gets today: `gate --issue <n>` first, the check for a slot and room, the turns of one session, the budget of one
   issue minus what it has spent, and, when a limit ended the step and the issue is not Done, the breach. In the summary the step of such a bug is `/fix`, and its reason comes from the `Stopped:` line, as for `/next`.

8. **Queued bugs and free slots.** The driver runs one queued issue at a time, bug or story, in one slot. The other slots
   stay free meanwhile, even when the next entries are bugs. `/nightmill:fix <n>` also watches its pull request, so a later
   entry that depends on the bug can start in the next round. `/nightmill:fix all` cannot be used for queued bugs, because
   it would also take the others and use its own order. When no queued issue can start, it takes the bugs that are left,
   several at once in the free slots, as today. `parallel.fixAllMaxBugs` holds for that step only.

9. **An entry that is passed over stays in the queue.** Its reason is the first of these:
   - `not started: <reason>` or `blocked: <reason>`: the pause of its epic or a limit stopped it in this run (`gate`
     exit 4 or 3), with today's outcome text;
   - `was tried in this run`;
   - `waits for #<a> (<status>), ...`: the text of its `held` record;
   - `is not on the board`: not an issue among the items the driver read;
   - `is an epic`;
   - `is at <status>, not <Approved>` for a story, `is at <status>, not <Ready>` for a bug.

   The summary gets one line after "Not run by the driver" and "Waiting for other issues":
   `Skipped in the queue: #<n> <reason>; #<m> <reason>.` It holds every entry passed over at some pick, or refused by
   `gate`, that did not run later and was still queued at the last read, in queue order and with its last reason. Without
   such an entry there is no line. When a read failed, the summary also says
   `The queue could not be read in <k> rounds; those picks went by priority.` It gives no reason, because that can name a
   local path.

10. **When an entry leaves the queue.** After the step of a queued issue the driver reads the board, as today. When the
    issue's status is no longer the one before the step, the driver runs `queue remove <n>`. A step that changed no status,
    or a board that could not be read, leaves the entry. A failed removal is one line on standard error,
    `drive: #<n> was not taken out of the queue: <reason>`, and changes nothing else. The driver removes no other entry, so
    one that someone moved by hand stays and is named until the maintainer removes it.

11. **What does not change**: each issue is tried at most once per run, and the kill switch, the time limit, the limits and
    the stop after runs without progress work as today. The driver makes no new kind of GitHub write.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A queue in the local database holds issues in an order, and a command adds, moves and removes an entry | Decisions 1 and 2 |
| 2 | Only an Approved story or a Ready bug can be queued for implementation; anything else is refused with the reason | Decision 3 |
| 3 | The driver takes the first queued issue that is still at its status and has no open dependency | Decisions 4 to 8 |
| 4 | A queued issue the driver skips stays in the queue and the summary says why it was skipped | Decisions 9 and 10 |
| 5 | With an empty queue, or without the companion, the driver picks by priority as today | Decision 4; one difference after a queue has become empty, under "Left" |
| 6 | A tie of priorities does not end a run that has a queue | Decisions 4 and 6 |
| 7 | The driver sets no board status and adds none, as today | Decision 11 |

## Tests

`tests/smoke-companion.sh` gets the cases of the command, with its repository and fake `gh`. The driver's cases go into
`tests/smoke-drive-stuck.sh`, whose fake `gh` answers dependencies. They use the real companion and a database filled with
Python's `sqlite3`. Without a usable Python they are skipped with a line, unless `CI` is set: then they fail.

- Criterion 1, `smoke-companion.sh`:
  - *queue*: add three, move the last to 1 and the first to 3, remove the middle one: after each call the exact line, and
    `list --porcelain` gives the order. `list` gives its exact lines, also for an entry that left the board and an empty
    queue. `move`, `remove` and `list` make no `gh` call.
  - *queue, old database*: a version 1 file without the table gets it and stays version 1. A sync keeps the queue.
  - *queue, no database*: each call gives exit 2 and the line, and creates no file. A missing or bad number, `0` and an
    unknown word are usage errors.
- Criterion 2, `smoke-companion.sh`, *queue refused*: each row of decision 3 with its exact line, exit 1 and an unchanged
  queue: a pull request's number, a Ready story, an Approved bug and an issue without a status among them. Renamed statuses
  and labels are used. An issue that is Approved on the board but Ready in the copy is added. A failing `gh` and a rate
  limit give the `failed` line.
- Criterion 3:
  - `tests/smoke-pick.sh`, *--all for next*: two stories of one priority and one of another, in text and porcelain; one that
    waits is `held`; none gives exit 5; `--all` with `spec` is still a usage error.
  - `smoke-drive-stuck.sh`, *queue order*: three Approved stories queued against their priorities, and a Ready bug that is
    not queued: `/nightmill:next` for the three in queue order, then `/nightmill:fix all`; the queue is empty at the end.
  - *queued bugs*: bug, story, bug: `/nightmill:fix <n>`, `/nightmill:next <n>`, `/nightmill:fix <n>`, each with the turns and
    budget of one issue, its `run` line and its summary row. A `/nightmill:fix <n>` ended by its turn limit is a breach of
    that bug.
  - *queue changed during a step*: an entry moved to the front by the fake `claude` is the next pick.
- Criterion 4, `smoke-drive-stuck.sh`, *queue skipped*: one entry each that waits, is at In progress, is not on the board,
  has a paused epic, and was tried without a status change. The one behind them runs. The summary line is exact, and all of
  them are still queued. A waiting entry whose dependency becomes Done during the run is run and is not in the line.
- Criterion 5: every case of the two driver tests without a database keeps its output and its calls. *queue empty*: with a
  database and no entry the picks and calls are today's, and a tie ends the run. *queue not read*: a file that is no
  database, and no usable Python: the pick goes by priority, the exit code is today's, and both lines appear once.
- Criterion 6, `smoke-drive-stuck.sh`, *queue and a tie*: two tied Approved stories and one queued: the queued one runs,
  then the tied ones by number, with the line. The same when the only entry waits.
- Criterion 7: the `gh` log check of every driver case, and part S of `tests/test-drive-docs.sh`, stay as they are and pass.

The fake Python of `tests/smoke-drive.sh` answers `queue list` with nothing and does not count it as a look for Python.

`bash tests/check.sh` is green. `gh workflow run ci.yml --ref <branch>` is run once before merging, for bash 3.2 and Git
Bash.

By hand, before the merge, against a test board:

1. Run `companion sync`, queue three Approved stories in an order that is not their priority order, and start the driver:
   it takes them in the queued order.
2. Queue a Ready story: it is refused with the reason.

## Files touched

- `companion/__main__.py`: the usage and the command `queue`.
- `companion/queue_command.py` (new): decisions 2 and 3. It is not named `queue.py`, which would hide Python's own module.
- `companion/store.py`: decision 1. `companion/sync.py`: the board part can run alone.
- `scripts/pick.sh`: decision 5, its usage line and header.
- `scripts/drive.sh`: decisions 4 and 6 to 10, and its header.
- `schema/nightmill.schema.json`: the description of `companion` says that the file also holds the driver's queue.
- `README.md`:
  - "The optional companion": the command, what can be queued, that deleting the database deletes the queue, and that the
    driver reads it;
  - "The driver": the order with a queue, queued bugs and slots, the tie;
  - "The summary": the two lines;
  - the rows of `companion/`, `scripts/drive.sh` and `scripts/pick.sh`.
- `tests/smoke-companion.sh`, `tests/smoke-pick.sh`, `tests/smoke-drive-stuck.sh`, `tests/smoke-drive.sh`: as under "Tests",
  with their fixtures.
- `tests/check.sh`: `smoke-drive-stuck.sh` in the map line of `companion/*`.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 144 (#524): the maintainer can queue Approved stories and Ready bugs for the driver: python3 "<plugin>/companion" queue add, move, remove and list keep the order in the companion's database. The driver takes the first queued issue that is still at its status and waits for no other issue, one at a time (a bug with /nightmill:fix <n>), and picks by priority when none can start; in a run with a queue a tie of priorities takes the lowest number instead of ending the run. An entry it passes over stays queued, and the summary says why. pick.sh --all also lists the Approved stories. With an empty queue or without the companion the driver picks as before.`

## Risks

- **Queued bugs are slower than `/fix all`.** They run one after the other, each until its pull request has merged or its
  watch ends. The maintainer leaves bugs out of the queue when their order does not matter.
- **The queue is not an exclusive list.** After it, the run goes on with everything else that is Approved or Ready. The
  README says so.
- **`/fix all` can take a queued bug** that the driver passed over, when other Ready bugs start that step: it reads the board
  itself. It still holds back a bug that waits or is paused. One that was tried and is still Ready can be tried twice, as
  today.
- **A step that is killed, or whose board read fails, leaves its entry** at In progress in the queue. The next run names it,
  and the maintainer removes it.
- **Deleting the database deletes the queue.** Until now the file could be made again by a sync.
- **An unreadable queue changes the order.** The run then goes by priority, because decision record 0011 asks that a script
  works without the companion. Standard error and the summary say so.
- **An agent can call the command.** It can change the order, but it can start nothing the maintainer has not set to
  Approved or Ready.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #524, 2026-12-28). No new step is
  added.
- `schema/nightmill.schema.json` is a hot file: do not implement this beside another story that changes it.

## Size estimate

L: about 720 lines: 170 in `companion/`, 150 in `scripts/drive.sh`, 15 in `scripts/pick.sh`, 330 in the tests, 55 in the
README and the other files. One pull request.

## Not done

- No queue for specs (#526), and a Ready story cannot be queued.
- No queue on a page (#525, #527).
- No two queued issues at once, no `/nightmill:fix` with a list of bugs, and no change to `/fix all`.
- `/next`, `/fix all` and `/spec` started by hand do not look at the queue.
- `/nightmill:status`, the dashboard and the pane do not show it.
- `queue add` does not warn about an open dependency, takes one issue at a time and has no position; `move` sets it.
- The driver does not say which queued issues it did not reach before its time or issue limit; `queue list` shows them.
- No decision record: 0011 already lets the database hold an addition.

## Left

- **What runs after the queue.** The issue does not say whether a run with a queue also takes issues that are not queued.
  This spec says yes, by priority. The other reading, that such a run ends when no queued issue can start, would change
  only decision 6, point 2, and its tests.
- **A tie in such a run.** Criterion 6 says that it does not end the run, not which story is taken. This spec takes the
  lowest number, the order `/fix all` uses. It holds until the run ends, also after the queue has become empty, although
  criterion 5 says "as today" for an empty queue: otherwise a run would end at a tie as soon as its last queued issue is
  done.
