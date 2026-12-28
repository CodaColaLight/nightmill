# Iteration 145: the companion serves a page with the dependencies, the queue and each task's state

Status: delivered in iteration 145 (PR #709)

Story #525, epic #518. `python3 "<plugin>/companion" serve` starts a read-only web page on the local machine. It draws
the open issues and what they depend on, lists the queue, and shows for each task its stage, its slot, its rounds, its
cost and its minutes. It reads only the companion's database, so it never calls GitHub. The sync copies the dependencies
into that database, which it does not do today. New: `companion/serve.py`, `companion/tasks.py` and `companion/page.py`.
The other files that change are under "Files touched".

It needs iteration 144 (#524) merged first: that adds the table `queue`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The page changes nothing and takes no input.
- *A new, renamed or removed config key*: no. The system gives the port (decision 1).
- *A change to the slot marker format*: no. The markers are read as copied.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. The issue's own check against a synced board is under "Tests".

No bash script changes. The Python is in `companion/` only (decision record 0011) and runs on Linux, macOS and Windows.
Its cases go into `tests/smoke-companion.sh`.

**Earlier specs replaced in part**, everything else in them stays:

- iteration 140, decision 3: the database gets one more table; decision 5: the board part also reads the dependencies
  (decision 2);
- iteration 141, "Not done": the companion's database now holds the dependencies.

## Facts this rests on

Read on this branch at fdb762e, on 2026-12-28. Nothing was run against GitHub.

- Iteration 144's spec is merged, its implementation is not: there is no table `queue` yet.
- The database holds no dependency, no issue body and no open or closed state. A sync of an older version writes `items`
  with a fixed number of columns, so a column added there would break it; a table it does not know does not.
- Iteration 141 measured one request for 100 issues with body, `blockedBy` and board status at 2 points of the 5000 an
  hour.
- `scripts/gate.sh` computes the cost of an issue from the `run` lines, and its working minutes from the slot's lines and
  the start of the driver's step. Interactive work writes no cost.
- After a breach `/spec` reports `stopped` and frees its slot, and the issue stays at Spec. So its take is closed when the
  maintainer looks. `/next` and `/fix` keep the slot.
- The steps `fix-round-<k>`, `dispute-<k>`, `test-finding-<k>` and `check-fix-<k>` give the rounds. Since iteration 143 a
  review line has the fix rounds used before it in field 9, `0` for the first review. Older lines have it empty.
- `review.maxFixRounds` limits both the fix rounds of a review and the check fix rounds of a pull request. The second are
  counted over every run (`skills/workflow/ci.md`).
- `since` and `reported` in a marker are local times without a zone; the record and the `sync` table use UTC.
- `scripts/gate.sh` does not read `review.maxFixRounds`. The schema makes it a whole number of at least 0 with the default 3.

## Decisions

1. **The command.** `serve` takes no option. It runs from any checkout or worktree of the project, until Ctrl-C (exit 130).
   - It listens on `127.0.0.1` only. The system gives a free port, so two projects never clash and the
     address can differ at each start.
   - It prints one line and flushes it: `companion: the page is at http://127.0.0.1:<port>/; stop with Ctrl-C`.
   - It opens no browser, starts no sync and writes no file.
   - Exit 2, one line on standard error, in these cases: a usage error; the start of a sync would fail (configuration,
     path); `serve: there is no database yet; run companion sync first`, and none is created; a file that is no companion
     database of version 1; `serve: cannot listen on 127.0.0.1: <reason>`.

2. **The sync copies the dependencies.** The board part also asks for each issue's `state`, `stateReason`, `body`,
   `blockedBy` (first 50, with the repository) and `parent` (number and labels). A new table `issues` holds one row for
   each issue on the board and for each dependency read that is not on it:

   | Column | Value |
   |---|---|
   | `number` (key) | the issue's number |
   | `title` | as on GitHub; NULL when missing |
   | `state` | `open`, `completed` (closed as completed), `closed` (closed otherwise), `missing` (no such issue) |
   | `card` | `board`, `archived` or `none` |
   | `status` | the card's status, or NULL |
   | `depends_on` | a JSON array of numbers, ascending |
   | `paused_epic` | the parent's number when it has the label `paused`, else NULL |

   - The form of a dependency, when one is done, and which are followed are decisions 1, 2, 4 and 5 of iteration 141. The
     issues not on the board are read by number, up to 50 per request, level by level; more than 500 is a failure.
   - An answer is judged as in iteration 141, decision 5. A failure fails the board part, so `items` and `issues` keep
     their old rows and always come from the same sync. It is never taken as "no dependencies". All requests share the time
     limit of the board part.
   - The body is read and not stored.
   - `PRAGMA user_version` stays 1. `open_database` creates the table when it is missing, as for `queue`.

3. **One request of the page** is one read of the database, opened read-only, in one transaction, and one read of the base
   branch's configuration with local `git`. So a new sync or a changed limit shows at the next load. When either fails,
   the answer is status 503 and a page with the reason as text. A missing table `queue` is an empty queue.

   **Not copied yet.** The table `issues` is missing or empty while `items` has issues, as after an update until the next
   sync. The page then never reads this as "no dependencies":
   - The line `The dependencies were not copied yet; run companion sync.` stands above the queue, above the task table and
     in the place of the graph.
   - Tasks: every issue in `items` counts as open, because its state is not known. The rest of decision 8 holds.
   - Queue: `in work` and the reasons 1, 2, 3 and 6 of decision 7 are judged as usual. An entry with none of them shows
     `not known: the dependencies were not copied yet`, never `can start`: it may wait, or its epic may be paused.
   - Marks: no task has the mark `waits for`. The other marks need only `items` and the record and stay.

4. **What the server answers.** Only `GET` and `HEAD` of `/`, a query string ignored. Another path is 404, another method
   405 or 501.
   - The header `Host` must be `127.0.0.1:<port>` or `localhost:<port>`, else 403. Otherwise a web site could point its own
     name at the local machine and read the page.
   - Every answer has `Cache-Control: no-store`, `X-Content-Type-Options: nosniff` and
     `Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`.

5. **The page** is one HTML document with one `<style>` and inline SVG. It has no script, no link, no form and nothing
   loaded. It reloads itself every 30 s (`<meta http-equiv="refresh">`), which costs no GitHub call (the epic's intent).
   - **Text.** Every value from the database, the configuration or an error passes through one function: control characters
     (C0, DEL, C1) and the marks that change the writing direction (U+202A to U+202E, U+2066 to U+2069) are removed, then
     `&`, `<`, `>`, `"` and `'` are escaped. It is used in HTML and SVG alike. No such value goes into a class, a style or
     an address.
   - The parts, in this order: the syncs, the queue, the tasks, the graph, what the words mean. A colour never stands alone;
     the word is always there.

6. **The syncs.** One line for the board and one for the local files (slots and record), from the two rows of `sync`:
   - `Board: last sync <ok_at> (<age> ago)`, or `Board: never synced`. Times are UTC, `YYYY-MM-DD HH:MM:SS UTC`.
   - When `failed_at` is later than `ok_at`, or there is no `ok_at`, also `The last sync failed at <failed_at>: <reason>`,
     marked as an error, and with a `retry_at` in the future `; GitHub is asked again after <retry_at>`.

   **The page's clock.** Minutes and agent states are computed for the time of the last good local sync, not for now.
   Otherwise an old copy would show time used up and agents stalled that are not. A line below the task table says so.

7. **The queue.** One list `Queue`, in the order of `queue`: position, number, title, status, and one of these:
   - `in work in slot <s>`, when a busy slot works on it (decision 8);
   - `would be skipped: <reason>`, the first that holds, with the words of iteration 144, decision 9:
     1. `is not on the board`;
     2. `is an epic`;
     3. `is at <status>, not <Approved>` for a story, `is at <status>, not <Ready>` for a bug;
     4. `waits for #<a> (<status>), ...`, with the circle when there is one: the text of iteration 141, decisions 3 and 4;
     5. `not started: paused: epic #<e> has the label paused`;
     6. `blocked: limit: #<n> has spent $<x> in headless runs; the limit is $<y> (limits.costPerIssueUsd)`;
   - `can start`; when the dependencies were not copied yet, the text of decision 3 instead.

   With `limits.paused` true the line `The project is paused (limits.paused): the driver starts nothing.` stands above the
   list. An empty queue is `The queue is empty; the driver picks by priority.` That an issue was already tried in the
   driver's current run is not in the database and is not shown.

8. **Which tasks, and whose slot.** A task is an open issue on the board without `labels.epic` that is not at Backlog or
   Done, or that a busy slot works on. The order is that of the table of `/nightmill:status`, then the number.
   - A busy slot works on the issue of its marker. Without one it works on the issues of its open take, found in the
     record by iteration 143, decision 9.
   - A busy slot with no issue, or with one that is no task, has its own row below the table: slot, branch, step and agent
     state.

9. **The columns of a task**: number and title; status; step; slot and agent; fix rounds; check rounds; cost; minutes;
   marks.
   - **Stage** is two columns: the board status, and the step the slot reported as `<skill>/<role>: <step>`, `-` without a
     slot. A slot whose take is still running has the step `taking`.
   - **Agent** is `running`, `stalled` or `unknown` by the rule of `slot.sh`: `reported` at most
     `worktrees.stalledAfterMinutes` old, older, or absent. The marker's local times are read in the machine's zone.
   - **Fix rounds** `<used> of <review.maxFixRounds>`. They belong to the stage the issue is at: at Spec and Spec review the
     `step` lines of the skill `spec` count, at In progress and Review those of `next` and `fix`, at another status the cell
     is `-`. Only the last of the issue's takes that has a review or round line of that stage
     counts, in the order of the record. A `spec-review` or `code-review`
     with `0` in field 9 sets the number to 0. A `fix-round-<k>`, `dispute-<k>` or `test-finding-<k>` raises it to `<k>`
     when that is more. Without any such line it is `-`. An extra round the maintainer allowed gives `3 of 2`.
   - **Check rounds** `<used> of <review.maxFixRounds>`: the highest `<k>` of `check-fix-<k>` among the lines of that stage,
     over all takes, whose branch is that of the stage's last line; 0 without one. The stage and its lines are those of the
     fix rounds, so at a status other than Spec, Spec review, In progress and Review (Ready, Approved) the cell is `-`. A
     pull request has one branch, so this is the count per pull request.
   - **Cost** `$<spent> of $<limits.costPerIssueUsd>`: the rule of the gate (iteration 53, decision 3, step 5), over the
     whole record. The legend says that only headless runs of the driver report a cost.
   - **Minutes** `<m> of <limits.minutesPerIssue>`: the working minutes of the gate (iteration 84, decision 2) in one take
     of the issue, `-` without one:
     - its open take, at any status, counted to the page's clock;
     - else the last of its closed takes that has a `step` line of the stage, as for the fix rounds, counted to the take's
       end: its `free` line, or its last line when the slot was taken again without one. So a task that `/spec` stopped at
       the time limit keeps its minutes and its mark at Spec, and at Ready and Approved the cell is `-`.

     The start is the later of the take's claim and the latest driver step known from field 3 of a `launch` line of the
     take or field 8 of a `run` line of the issue; a driver step that began after the take's end does not count.
   - **Limits.** `limits.costPerIssueUsd` and `limits.minutesPerIssue` have the ranges and defaults of the gate: a number
     from 0.01 to 10000, default 25, and a whole number from 1 to 10080, default 180. `review.maxFixRounds`, which the gate
     does not read, has those of the schema: a whole number of at least 0, default 3. The default holds only when the key is
     absent. Any other value, `null` too, is refused: it shows `?` as the limit, marks nothing, and is named in one line
     above the table.

10. **The marks** of a task, each on its own line:
    - `used up: fix rounds, <u> of <l> (review.maxFixRounds)`
    - `used up: check rounds, <u> of <l> (review.maxFixRounds)`
    - `used up: budget, $<x> of $<y> (limits.costPerIssueUsd)`
    - `used up: time, <m> of <l> minutes (limits.minutesPerIssue)`
    - `stopped: the label blocked is set`, when the issue has that label
    - `waits for ...`, the text of decision 7, at Ready, Spec review and Approved, as `/nightmill:status` shows it

    A limit is used up when the number used is at least the limit. Three exceptions keep the mark true: `-` is never used
    up; rounds are not marked once the linked pull request of the stage is merged; and with a limit of 0 check rounds are
    marked only when the last step is `handed-over`. The legend says that a task with its rounds used up can still finish,
    when its last review or check is clean, and one with its time used up, when no gate call came after; and that `blocked`
    tells that it was stopped.

11. **The graph** is one SVG, drawn by the server.
    - The nodes are the open issues on the board, epics included with the word `epic`, and every issue one of them depends
      on, a done one too. A dependency of a done issue is not drawn.
    - A node shows `#<n>`, its title cut to 28 characters with `…`, and its status: that of the board, else
      `not on the board`, `no status` or `no such issue`. Its full title is its `<title>`.
    - An arrow goes from an issue to the one that waits for it. It is solid while the first is open and dashed when it is
      done. An arrow of a circle is red, and a line under the graph gives the circle's path.
    - The column of a node is one more than the highest column of what it depends on, counted without the arrow that
      closes a circle, which is found by walking the numbers in ascending order. In a column the nodes stand by the mean row
      of what they depend on, then by number.
    - Issues without any arrow stand below the others, four in a row, by number. The same data always gives the same bytes.

12. **Nothing else changes.** No script, skill or hook starts the page or knows it. `scripts/dashboard.sh`, the page of
    `history.sh --html` and the pane stay as they are.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command starts the page on the local machine only and prints its address | Decisions 1 and 4 |
| 2 | The page draws the open issues and their dependencies as a graph, with each issue's status | Decisions 2 and 11 |
| 3 | The page lists the queue or queues in order, and marks a queued issue that would be skipped with the reason | Decisions 3 and 7 |
| 4 | Each task shows its stage, its slot and agent state, the fix rounds and check rounds used of those allowed, and the cost and minutes used of the limit | Decisions 8 and 9 |
| 5 | A task whose rounds, budget or time are used up is marked as such, with the limit that stopped it | Decisions 9 and 10 |
| 6 | The page shows the time of the last sync and says when the last sync failed | Decision 6 |
| 7 | Opening or refreshing the page makes no GitHub call | Decisions 1, 3 and 5 |
| 8 | Text from issues is shown as text and never run or rendered as markup | Decisions 4 and 5 |

## Tests

All cases go into `tests/smoke-companion.sh`, with its repository, clock and fake `gh`. The server runs in the background
on a free port and is stopped by its process id; the page is fetched with Python's `urllib`. Most cases fill the database
with `sqlite3`. The fake `gh` learns the new fields and an issue by number, with the error `NOT_FOUND`.

- Criterion 1, *serve*: the printed address answers 200, and the socket is bound to `127.0.0.1`. No database and an
  unknown option each give exit 2 and one line, and no file is created. Ctrl-C ends it with 130. A foreign `Host` gives 403,
  `/x` 404, and a `POST` changes nothing.
- Criterion 2:
  - *dependencies copied*: a body line, the relation, both, a fenced line, an archived card, an issue without a card, a
    missing one and a dependency two levels off the board give the expected rows. A second sync changes none. A failed
    second request keeps `items` and `issues`. A version 1 file without the table gets it and keeps its queue.
  - *same text as the scripts*: for each issue of that board the page's `waits for` text equals the line of `deps_read` in
    `scripts/lib/deps.sh`, run against the same fake `gh`.
  - *graph*: every open issue is a node with its status, a done dependency too, a done issue nobody needs is not. The
    arrows and columns of a chain, a fork and a circle are as expected, and two loads give the same bytes.
- Criterion 3, *queue*: one entry for each reason of decision 7, one in work and one that can start, in queue order with the
  exact text; an empty queue; no table; a paused project.
  - *not copied yet*, once without the table `issues` and once with it empty: the line stands in its three places. The task
    list has every issue of `items` that is no epic and not at Backlog or Done. An entry at the wrong status, one over the
    budget and one in work keep their texts; one that would wait, one with a paused epic and a free one show `not known`.
    `can start` and `waits for` are nowhere on the page, and the marks for a limit and for `blocked` are there. After a
    sync the usual texts are back.
- Criterion 4, *tasks*: a record with a spec stage and a code stage, two takes, a review with `0` in field 9 after a fix
  round, old lines without field 9, an extra round, two branches with check rounds and a run for two issues: the exact
  cells. An issue at Approved after a spec stage with rounds has `-` in both round cells. Agent states at, and one minute
  past, the threshold; no report; a take in progress; a slot without an issue.
  - *same numbers as the gate*: for one issue the cost equals the `spent on` line of
    `scripts/gate.sh --issue <n> --slot <s>`, and with a limit it breaches the minutes equal those of its `limit` line.
- Criterion 5, *used up*: each of the four limits one below and exactly at the limit; the label `blocked`; a merged pull
  request; `review.maxFixRounds` absent (3) and 0; a refused value of each of the three keys
  (for `review.maxFixRounds`: -1, 1.5, a string).
  - *time, slot freed*: an issue at Spec whose `spec` take reached the time limit, reported `stopped` and was freed by
    `--abandon`: the minutes at the stop, and the mark with `limits.minutesPerIssue`, also after the clock and the sync move
    on; one minute below the limit there is no mark. A new open take counts from its own claim. At Approved, and at In
    progress before a take of `next`, the cell is `-`. A later driver step of the issue does not change a closed take.
- Criterion 6, *syncs*: never, good, failed later than the last good one, failed earlier, and a rate limit with its time.
  Minutes and agents do not move when only the clock does.
- Criterion 7, *no call*: after ten loads the log of the fake `gh` is empty and the database file is unchanged. The page also
  loads with no `gh` on the `PATH`, and while a sync holds its lock.
- Criterion 8, *text*: a title, a label, a branch, a step and a failure's reason that hold `<script>`, `"><img onerror=`,
  `</title>`, `&amp;`, a control character and U+202E appear escaped, in the table and the graph. The page parsed with
  `html.parser` has only the expected elements, no `script`, no `on...` attribute, no `href` and no `src`. The headers of
  decision 4 are there.

`bash tests/check.sh` is green.

By hand, before the merge, against this project's board:

1. Run `companion sync` with a running slot, then `companion serve`, and open the address in a browser. Compare the
   statuses, the slot, the agent, the step and the `waits for` texts with `/nightmill:status`.
2. Look at the graph with the board's real number of issues: titles and arrows can be read.
3. Turn the network off, run `companion sync` again and reload: the page names the failure and keeps its content.
4. Note the points one sync costs (`rateLimit` before and after) in the pull request.

## Files touched

- `companion/__main__.py`: the usage and the command `serve`.
- `companion/serve.py` (new): decisions 1, 3 and 4.
- `companion/tasks.py` (new): decisions 7 to 10, from the rows and the configuration, without HTML.
- `companion/page.py` (new): decisions 5, 6 and 11, the HTML and the SVG.
- `companion/store.py`: the table `issues` and a read-only way to open the database.
- `companion/sync.py`: decision 2.
- `README.md`: "The optional companion": the command, what the page shows, what `used up` means, that `sync --watch` in
  another terminal keeps it fresh, and that it is for this machine only; the row of `companion/`; a sentence at
  "Watching the run in a browser" that points to it.
- `.claude/CLAUDE.md`: the new files in the line of `companion` in the layout.
- `tests/smoke-companion.sh`, `tests/fixtures/companion/fake-gh.sh` and `board.json`: as under "Tests".
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 145 (#525): the optional companion serves a page: python3 "<plugin>/companion" serve prints an address on this machine (127.0.0.1) where the open issues and their dependencies are drawn as a graph, the queue is listed with the reason an entry would be skipped, and each task shows its status and step, its slot and agent, its fix and check rounds, its cost and its minutes of the limit; a limit that is used up is marked. The page reads only the companion's database, so loading it makes no GitHub call, and it shows when the last sync ran or failed. companion sync now also copies the dependencies. The page changes nothing.`

It changes `.claude/`, so its pull request is not auto-merged.

## Risks

- **The page is as old as the last sync.** It shows the time of it, and nothing starts a sync by itself. A watch that has
  ended records no failure; only the age shows it.
- **Rules exist twice.** The dependencies, the cost, the minutes, the agent state and whose take it is are in awk and bash
  too, because the companion does not call bash. The tests compare the dependencies, the cost and the minutes with the
  scripts; a comment in each Python function names its twin.
- **Rounds before iteration 143.** A line without field 9 does not set the number back, so an old take that ran two reviews
  can show too many rounds.
- **Minutes of a resumed driver step.** Until its first launch is recorded, the page counts from the take and can show more
  than the gate would.
- **Rounds after a restart.** A new take shows the rounds of the one before until its first review is reported.
- **A sync costs more points and time**, and fails as a whole when the dependencies cannot be read. The hand check notes the
  cost.
- **Anyone with an account on this machine** can open the address. It has no login (the issue's limit).
- **A large board** gives a wide graph; the page scrolls. It is made for tens of open issues.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #525, 2026-12-28). No new step is
  added, and the server is started a few times only.

## Size estimate

L: about 1250 lines: 640 in `companion/` (90 in the sync and the store, 100 in the server, 230 in the tasks, 220 in the
page), 540 in the tests and fixtures, 70 in the README and the other files. One pull request.

## Not done

- Nothing can be changed from the page, and it has no login and no access from another machine (the issue's own limits).
- No queue for specs: #526 adds it, and its list on the page.
- No timeline of a task; the page of `history.sh --html` has it.
- No links to GitHub, no search, no filter, no zoom, and no script in the page.
- `serve` starts no sync, and `sync --watch` starts no page.
- No choice of the port, neither as an option nor in the configuration.
- The turns of a role are not shown, and a task stopped by its turn limit shows only the label `blocked`.
- A slot whose take has died is not told from one whose take still runs; `/nightmill:status` tells it.
- Issues of the repository that are not on the board are drawn only when an open issue on the board depends on them.
- The state of the checks and the leftovers of `/nightmill:status` are not shown.

## Left

- **"The limit that stopped it".** The record says how many rounds were used, not whether the last review was clean. So the
  page marks a limit as used up when it is reached, and shows the label `blocked` beside it when the task was stopped
  (decision 10). A mark only for tasks that really stopped would need a new line in the record.
- The order is fixed: #524 must be merged before `/next` starts this story. The issue names only #520 and #521, and its
  sentence `Depends on #520 and #521.` is not read as a dependency. The maintainer adds the line `Depends on: #524`.
