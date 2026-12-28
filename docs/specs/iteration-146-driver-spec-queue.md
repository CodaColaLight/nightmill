# Iteration 146: the driver writes the specs of the Ready stories the maintainer queued

Status: delivered in iteration 146 (PR #711)

Story #526, epic #518. The companion's database gets a second queue, the spec queue, and
`python3 "<plugin>/companion" spec-queue` adds, moves, removes and lists its entries. In each round `scripts/drive.sh` runs
`/nightmill:spec <n>` for the first queued Ready story that can start, after the queue of iteration 144 and before the work
that is picked by priority. The summary names the specs written and the stories that wait for approval. The files that
change are under "Files touched".

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. `/spec` sets Spec and Spec review, as when it is started by hand.
  The driver sets no status, and only the maintainer sets Ready.
- *A new, renamed or removed config key*: no. The spec queue is in the file of `companion.database`, and a spec step uses
  the limits that exist (decision 6). Only the description of `companion` in the schema changes.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them changes
(see "Facts this rests on"). The issue's own check with two Ready stories is under "Tests".

`scripts/drive.sh` and `scripts/pick.sh` stay bash and run on Linux and macOS and in Git Bash on Windows. The Python is in
`companion/` only (decision record 0011).

**Earlier specs replaced in part**, everything else in them stays:

- iteration 52, decision 2: a driver step can also be `/nightmill:spec <n>`; decision 10: the outcome and the pull request
  of such a step (decision 8);
- iteration 53, decision 7: field 5 of a `run` line can also be `/nightmill:spec <n>`, with `<n>` in field 6; decision 8:
  its rules for a `/next N` step also hold for that step;
- iteration 114 and iteration 144, decision 5: `pick.sh --all` with `spec` is no longer a usage error (decision 4);
- iteration 144, "Not done": there is now a queue for specs. The queue of that iteration does not change.

## Facts this rests on

Read on this branch at 2769d1b, on 2026-12-28. No headless `/spec` was run.

- `/spec` needs no change for a driver step. `NIGHTMILL_RUN_STARTED` tells it that no person can answer: it goes on past the
  question about the check's budget, and it asks for no extra review round. With a blocking finding still open it opens the
  pull request without auto-merge, sets Spec review and ends.
- With slots, `/spec` works in a slot and frees it at its end. The main checkout stays clean on the base branch, which the
  driver checks before every step.
- `/spec` ends at Spec review, or at Approved when `approval.sh --by-rule` passes the story. After a stop or a breach the
  story stays at Spec.
- `pick.sh --skill spec` looks at stories at Ready and drops those that wait for other issues. Only the usage check forbids
  `--all` with it.
- A spec pull request closes no issue, so the summary's link from an issue to its pull request does not find it. Its branch
  starts with `git.specPrefix` and its title ends with `(#<n>)`.
- `scripts/gate.sh` adds up the cost of an issue from every `run` line that names it, whatever the prompt.
- `open_database` accepts a file of version 1 that has more tables than it knows, so the previous version still works with a
  database that has a table `spec_queue`.

## Decisions

1. **The table.** `spec_queue` has the columns and rules of `queue` (iteration 144, decision 1). It is created when missing,
   `PRAGMA user_version` stays 1, and a sync never changes it.

2. **The command.** `spec-queue add <n>`, `move <n> <p>`, `remove <n>`, `list` and `list --porcelain` work as the calls of
   `queue` (iteration 144, decision 2): the same arguments, output and exit codes. Each line starts with `spec-queue: `
   instead of `queue: `, and an error says `the spec queue` where that of `queue` says `the queue`. The calls of `queue` keep
   their behaviour and their lines.

3. **What can be queued.** `spec-queue add` takes the steps of `queue add` (iteration 144, decision 3): it refuses an issue
   that is already in the spec queue, reads the board from GitHub, then checks and adds in one transaction. The first reason
   that fits is printed after `spec-queue: refused: `:

   | Case | Reason |
   |---|---|
   | already in the spec queue | `#<n> is already in the spec queue, at position <p>` |
   | no item of type `Issue` with this number | `#<n> is not an issue on the board` |
   | it has `labels.epic` | `#<n> is an epic; only a story at <Ready> can be queued for its spec` |
   | it has `labels.bug` | `#<n> is a bug; only a story at <Ready> can be queued for its spec` |
   | it is not at Ready | `#<n> is a story at <status>; a story can be queued for its spec only at <Ready>` |

   - `<Ready>` is the name in `board.statuses`; an issue without a status is at `no status`.
   - When the board cannot be read, the line is `spec-queue: failed: the board could not be read: <reason>`.
   - A story that waits for another issue can be queued. The driver passes over it until it is free.

4. **`pick.sh --all` for `spec`.** `--skill spec --all` prints every Ready story that can start, by rank, then by number, and
   never a tie: the form, the records (`story`, `held`, `none`) and the exit codes of `--skill next --all`.

5. **The pick.** In each round, right after a queue that could be read, the driver reads `spec-queue list --porcelain`.
   1. The queue of iteration 144 comes first, unchanged.
   2. When none of its entries can start and the spec queue has an entry, the driver calls `pick.sh` for `spec` with `--all`,
      `--from`, `--porcelain`, `--no-gate` and `--except <tried>`. It walks the spec queue from its start and takes the first
      story in the answer. Any exit of `pick.sh` but 0 and 5 ends the run as for the other picks.
   3. When no entry can start, the round goes on as today: `/nightmill:fix all`, then the Approved story by priority.

   So the work the maintainer put in an order runs before the work that has none. One step runs at a time.
   - The spec queue does not make a run one that "has a queue" in the sense of iteration 144. With only a spec queue, a tie
     of priorities still ends the run, after the specs that can start.
   - Each issue is still tried at most once per run. A story whose spec was written in this run and that is Approved before
     the run ends is implemented by the next run.
   - The reasons for the end of a run stay as they are. They speak of Ready bugs and Approved stories only.

   **When it is not read.** Without the file of `companion.database` nothing is read and nothing is printed. When the queue
   could not be read in a round, the spec queue is not tried and counts as empty, with today's lines only. When only the spec
   queue cannot be read, it counts as empty too, and standard error gets
   `drive: the spec queue was not read: <reason>; no spec is started in this round`, once per run for each different reason.
   The exit code does not change (decision record 0011).

6. **The step** is `/nightmill:spec <n>`, started as `/nightmill:next <n>` is:
   - *Before every step*: the kill switch, the time limit, the pause, the issue limit and the clean main checkout.
   - *For this story*: `gate --issue <n>` (its paused epic, its cost), then the check for a slot and for room.
   - *The turn limit* is `limits.turnsPerRole.session` (default 200), passed as `--max-turns`.
   - *The cost limit* is `limits.costPerIssueUsd` (default 25) minus what the issue has spent, at least 0.01, passed as
     `--max-budget-usd`. The limit stays one per issue: what the spec cost is no longer there for the implementation.
   - *After it*: the `run` and `tokens` lines, the sync, the count of runs without progress, and the count of started issues,
     where a spec is one of `limits.issuesPerRun` (default 10).
   - *A limit that ended it*: the breach of iteration 53, decision 9, with the comment and the label `blocked`, unless the
     issue is Done, as for `/next`.

7. **When an entry leaves the spec queue.** An entry is finished when its story is at Spec review or a later status:
   Approved, In progress, Review or Done. The driver compares the spec queue with the board and runs `spec-queue remove <n>`
   for each finished entry:
   - after each read of the spec queue, before the pick;
   - for the story of a spec step, after the board read that follows the step.

   The first also covers a step after which the board could not be read, a driver that was killed, and a spec written by
   hand. Every other entry stays, a story left at Spec by a stop or a breach too. A failed removal is one line on standard
   error, `drive: #<n> was not taken out of the spec queue: <reason>`, once per run for each issue, and changes nothing else.
   A finished entry that stays is never started, because `pick.sh` gives only stories at Ready.

8. **The summary.** What follows is added only when the run read an entry in the spec queue at least once; otherwise the
   summary is today's. "The last board" is the last board read that worked, that of the summary included.
   - **The table.** The step is `/spec`. The outcome is that of a breach or a pause, as today; else `spec written` when the
     story is finished (decision 7) on the last board; else `not started: <reason>` or `blocked: <reason>` by today's rule,
     with the `Stopped:` line of the step. The column PR shows the newest pull request whose branch starts with
     `git.specPrefix` and whose title has `(#<n>)`. It never counts as merged or open in the count line.
   - **The count line** ends `, not started <s>, spec written <w>.`
   - **Two lines** before "Not run by the driver":
     - `Specs written: #<n> (PR #<pr>, <merged | open | closed>), ...` in the order of the steps: every story with a `/spec`
       step in this run that is finished on the last board, also one with a breach. Without a pull request found it is
       `#<n> (pull request not found)`. Without a story the line is `Specs written: none.`
     - `Waiting for approval: #<n>, ...` with every story at Spec review on the last board, in ascending order, also from
       earlier runs; else `Waiting for approval: none.`
   - "Not run by the driver" lists the Ready stories of the last board, so a story whose spec was just written is not in it.
   - **`Skipped in the spec queue: #<n> <reason>; ...`** after the lines about the queue, for the entries passed over, by the
     rules of iteration 144, decision 9. The reasons, the first that fits: `not started: <reason>` or `blocked: <reason>`;
     `was tried in this run`; `waits for #<a> (<status>), ...`; `is not on the board`; `is an epic`; `is a bug`;
     `is at <status>, not <Ready>`.
   - `The spec queue could not be read in <k> rounds; no spec was started in them.` when that happened. This line does not
     need an entry.

   The call `gh pr list` of the summary asks also for `title` and `headRefName` when a `/spec` step ran.

9. **What does not change.** The driver makes no new kind of GitHub write. Without the companion, and with an empty spec
   queue, it makes today's picks, `gh` calls and output; with the database there is one more local call per round.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A Ready story can be queued for its spec; anything else is refused with the reason | Decisions 1 to 3 |
| 2 | The driver runs the spec step for the first queued Ready story that has no open dependency | Decisions 4 and 5 |
| 3 | The spec step runs under the same gate, limits and kill switch as the driver's other steps | Decision 6 |
| 4 | A story whose spec run ended at Spec review leaves the spec queue | Decision 7 |
| 5 | The summary lists the specs written and the stories now waiting for approval | Decision 8 |
| 6 | Without a spec queue the driver starts no spec, as today | Decisions 5 and 9 |

## Tests

`tests/smoke-companion.sh` gets the cases of the command. The driver's cases go into `tests/smoke-drive-stuck.sh`, beside
those of iteration 144 and with their helpers, the real companion and the rule for a machine without Python.

- Criterion 1, `smoke-companion.sh`:
  - *spec queue*: add three, move, remove and list, with the exact lines and the order after each call. The queue of
    iteration 144 has other entries and does not change, and the other way round. A sync changes neither.
  - *spec queue, old database*: a version 1 file with `queue` and without `spec_queue` gets the table, stays version 1 and
    keeps its queue. No database gives exit 2 and creates no file. A missing or bad number is a usage error.
  - *spec queue refused*: each row of decision 3 with its exact line, exit 1 and an unchanged spec queue, with renamed
    statuses and labels. Among them: a Ready bug, an Approved story, a story without a status and a pull request's number. A
    story that is Ready on the board but at Backlog in the copy is added. A failing `gh` gives the `failed` line.
- Criterion 2:
  - `tests/smoke-pick.sh`, *--all for spec*: two Ready stories of one priority and one of another, in text and porcelain; a
    waiting one is `held`; a Ready bug is not listed; none gives exit 5. The usage case for `--all` with `spec` goes.
  - `smoke-drive-stuck.sh`, *spec queue order*: two Ready stories queued against their priorities, one queued Approved story,
    a Ready bug that is not queued and a Ready story that is not queued: `next`, `spec`, `spec`, `fix all`, and no step for
    the last story.
  - *spec queue, waits*: the first entry waits and the second runs. When the dependency becomes Done during the run, the
    first runs too.
  - *spec queue and a tie*: two tied Approved stories: the spec runs, then the tie ends the run.
  - *once per run*: a story that is Approved after its spec step gets no `/nightmill:next` in that run.
- Criterion 3, `smoke-drive-stuck.sh`:
  - *spec step, flags*: the exact call with 200 turns and 25.00, then with 21.00 when the ledger has 4.00 for the story; the
    `run` line has the prompt and the issue.
  - *spec step, gate*: a paused epic and a spent budget start no step and keep the entry; the second labels the story
    `blocked`. The kill switch set during the first step and an issue limit of 1 each end the run before the second spec. No
    free slot starts none.
  - *spec step, limit*: a turn limit that leaves the story at Spec is a breach of that story, and the next entry still runs.
- Criterion 4, `smoke-drive-stuck.sh`, *spec queue, left*: a story at Spec review and one at Approved after their steps are
  gone; one at Spec and one still at Ready stay. After a failed board read following the step the entry goes in the next
  round. An entry that is at Spec review at the start goes without a step. A failed removal gives its line once.
- Criterion 5, `smoke-drive-stuck.sh`, *specs in the summary*: one story with a merged spec pull request, one with an open
  one, one without any, one stopped at Spec, and one at Spec review from before: the exact rows, count line and two lines.
  The merged spec pull request is not counted as merged. The case *spec queue skipped* has one entry for each reason of
  decision 8 that a driver run can reach, with the exact line. A run whose specs all failed says `Specs written: none.`
- Criterion 6: every existing case of the two driver tests keeps its output and its `gh` calls. *spec queue empty*: with a
  database, Ready stories and no entry there is no `/nightmill:spec`, no `pick.sh --skill spec`, and none of the new lines.
  *spec queue not read*: a database whose table `spec_queue` has other columns: the queue still works, no spec starts, the
  line appears once and the exit code is today's.
- The `gh` log check of every driver case and part S of `tests/test-drive-docs.sh` stay and pass: the driver sets no status.

The fake Python of `tests/smoke-drive.sh` answers `spec-queue list` with nothing.

`bash tests/check.sh` is green. `gh workflow run ci.yml --ref <branch>` is run once before merging, for bash 3.2 and Git
Bash.

By hand, before the merge, against a test board with slots:

1. Run `companion sync`, queue two small Ready stories with `spec-queue add`, the one of lower priority first, and start the
   driver. It writes both specs in that order, both stories end at Spec review, and both slots are free.
2. The summary names both under `Specs written` and `Waiting for approval`, and `spec-queue list` says `spec-queue: empty`.
3. Note the turns and the cost of the two steps in the pull request (see "Left").

## Files touched

- `companion/__main__.py`: the usage and the command `spec-queue`.
- `companion/queue_command.py`: its functions take the queue they work on; decisions 2 and 3.
- `companion/store.py`: decision 1.
- `scripts/pick.sh`: decision 4, and its header.
- `scripts/drive.sh`: decisions 5 to 8, and its header.
- `schema/nightmill.schema.json`: the description of `companion` names both queues.
- `templates/workflows/nightmill-drive.yml`: the comment on what the driver runs.
- `README.md`:
  - "The optional companion": the command, what can be queued, that deleting the database deletes both queues;
  - "The driver": the place of the spec step in a round, when an entry leaves, and that a Ready story outside the spec queue
    still waits for `/spec`;
  - "Limits and the kill switch": the limits of a spec step, and that its cost counts for the issue;
  - "The summary": the new lines and the outcome `spec written`;
  - the rows of `companion/` and `scripts/drive.sh`.
- `tests/smoke-companion.sh`, `tests/smoke-pick.sh`, `tests/smoke-drive-stuck.sh`, `tests/smoke-drive.sh`: as under "Tests".
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 146 (#526): the driver can write specs: with the optional companion the maintainer queues Ready stories with python3 "<plugin>/companion" spec-queue add, move, remove and list, and the driver runs /nightmill:spec <n> for the first one that waits for no other issue, after the queue of Approved stories and Ready bugs and before the work picked by priority. The step has the gate, the kill switch, the turns and the budget of one issue, and its cost counts for that issue. An entry leaves when its story is at Spec review or later. The summary lists the specs written and the stories that wait for approval. pick.sh --all also works for spec. Without an entry in the spec queue the driver starts no spec, as before.`

## Risks

- **Specs use the run's time and issue limit.** A long spec queue can leave no room for the bugs and stories picked by
  priority. The maintainer queues fewer specs or raises the limits.
- **The implementation has less budget.** A spec written by hand costs the issue nothing in the ledger; one written by the
  driver does. An issue near its limit is stopped earlier, with the comment and the label `blocked`.
- **With approval off, or `approval.byRule`, no person may look between Ready and the code.** The driver writes the spec,
  `approval.sh` sets Approved, and a later run implements it. It holds only for stories the maintainer set to Ready and that
  pass the conditions of decision records 0009 and 0012.
- **A story can wait longer at Ready**, where an edit of its text is not noticed (iteration 142, decision 11).
- **A killed spec step** leaves its story at Spec and can leave its slot busy. The driver's look for leftovers covers only
  In progress. The story stays in the spec queue, and the next summary names it when it is passed over; `/spec <n>` by hand
  continues it.
- **An agent can call the command.** It can start a spec only for a story the maintainer has set to Ready.
- Iteration 145 (#525) also changes `companion/__main__.py`, `companion/store.py`, `README.md` and `tests/smoke-companion.sh`.
  Whichever comes second rebases. `schema/nightmill.schema.json` is a hot file.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #526, 2026-12-28). No new step is
  added.

## Size estimate

L: about 560 lines: 60 in `companion/`, 150 in `scripts/drive.sh`, 5 in `scripts/pick.sh`, 290 in the tests, 55 in the README
and the other files. One pull request.

## Not done

- The driver approves no spec, and nothing moves a story from the spec queue to the other queue. After its approval the
  maintainer queues it with `queue add`, or the driver picks it by priority.
- A story left at Spec is not continued by the driver.
- No joined queue while approval is off; that is #529.
- No change on the companion's page (#525, #527, #529), and `/nightmill:status`, the dashboard and the pane do not show the
  spec queue.
- No two specs at once, and no spec beside another step.
- No config key for the turns or the cost of a spec step.
- `/spec` started by hand does not look at the spec queue.
- No skill changes, although the issue names the area: `/spec` already does the right thing in a driver step.

## Left

- **The place of the spec step.** The issue does not say what runs first. This spec puts the queued specs after the queued
  bugs and stories and before everything picked by priority. Another place changes only decision 5 and its tests.
- **The value for a spec step.** The issue's notes ask for one. This spec takes the existing limits of one issue, 200 turns
  and what is left of 25 dollars, because nothing has measured a headless `/spec` yet. The hand check notes the numbers. A
  limit of its own would be a new config key, and so a story trigger.
- **The page.** The spec of iteration 145 says under "Not done" that #526 adds the spec queue's list to the page. The issue
  of #526 does not ask for it, and the first criterion of #529 does, so this spec leaves it out. The maintainer says if it
  should be here.
- **The dependency.** The issue names #524, which is delivered, in a sentence only. No line `Depends on:` is needed.
