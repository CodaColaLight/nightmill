# Iteration 147: the maintainer adds, moves and removes queued issues on the companion's page

Status: delivered in iteration 147 (PR #716)

Story #527, epic #518. The page of `companion serve` gets buttons: `Up`, `Down` and `Remove` on each queued issue, and `Add`
on each issue that may be queued; an issue that may not shows why. A button sends one form to the page's server, which
calls the code of `companion queue`. An entry that stands before one it depends on gets a warning. The files that change are
under "Files touched".

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The page can change the order of the queue and nothing else
  (decision 7).
- *A new, renamed or removed config key*: no.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them changes.
The issue's own check with a running driver is under "Tests".

No script in `scripts/` changes. The Python is in `companion/` only (decision record 0011) and runs on Linux, macOS and
Windows. The new cases are in `tests/smoke-companion.sh` and `tests/smoke-drive-stuck.sh`.

**Earlier specs replaced in part**, everything else in them stays:

- iteration 145:
  - decision 1, "starts no sync and writes no file": this now holds for the start of `serve` and for every load of the page.
    A click on `Add` runs the board part of a sync in the server, as `queue add` does, and every button can write the
    companion's database (decisions 6 and 7). `serve` still starts no sync by itself and writes no other file;
  - decision 4: the server also answers a `POST` of `/queue`, and the policy header says `form-action 'self'`;
  - decision 5: the page has one kind of form, and a part "Not in the queue" after the queue;
  - decision 7: the queue's table has a column with the buttons, and an entry can have a warning;
  - "Not done": that nothing can be changed from the page, and that `serve` starts no sync, which `Add` now does for the
    board part.
- iteration 144: nothing. The page is a second way to call the same code.

## Facts this rests on

Read on this branch at 9cd37a2, on 2026-12-28. Nothing was run.

- `companion/queue_command.py` holds every rule of the queue and is the only code that writes the table `queue`. Its `add`
  first reads the board from GitHub, waiting up to 30 s for another sync and then up to `github.ghTimeoutSeconds` for the
  answer. `move` and `remove` do not call GitHub.
- `scripts/drive.sh` reads the queue once per round, right after the board (iteration 144, decision 4). After the step of a
  queued issue whose status changed it runs `queue remove <n>`; when the entry is already gone, it prints one line on
  standard error and goes on.
- The server listens on `127.0.0.1` and refuses a foreign `Host`. That does not stop a web site that is open in the
  maintainer's browser from sending a form to `http://127.0.0.1:<port>/`: such a request has the right `Host`. It carries the
  site's own address in `Origin`, which a page cannot change.
- The page reloads itself every 30 s, so a text typed into a field would be lost, and a reload can replace the answer to a
  click that takes long.
- The spec of iteration 146 (#526) is merged and its implementation is not. It also changes `companion/queue_command.py`.

## Decisions

1. **The queue** means the queue of iteration 144: Approved stories and Ready bugs. The spec queue of iteration 146 is not on
   the page; #529 puts it there (see "Left").

2. **The buttons of an entry.** The queue's table gets a fifth column, `Change`, with `Up`, `Down` and `Remove`. The first
   entry has no `Up` and the last has no `Down`. An entry that is in work or would be skipped has the same buttons.
   - `Up` puts the entry directly before the one that stood above it on the page, `Down` directly after the one below it. The
     form names that neighbour, not a position. So a page that is up to 30 s old, or a double click, never moves an entry
     past an issue the maintainer did not see it pass, and a second click of the same button changes nothing.
   - When the entry or its neighbour is no longer queued, the move is refused with `#<n> is not in the queue`, `<n>` being
     the one that is missing (the entry first).

3. **"Not in the queue".** This part stands after the queue, with a table of three columns: `Issue` (number and title),
   `Status` and `Change`.
   - It lists every open issue on the board that is not queued, epics and issues at Backlog included. When the
     dependencies were not copied yet (iteration 145, decision 3), every issue in `items` that is not at Done counts as open.
   - An issue that may be queued has the button `Add`. Every other one has the reason, in the exact words of the last three
     rows of iteration 144, decision 3, such as `#12 is a story at Ready; a story can be queued only at Approved`. One
     function gives the reason to the command and to the page.
   - The issues with a button come first. In both groups the order is that of the task table: status, then number.
   - Below the table: `This is as of the last sync of the board. Add reads the board from GitHub again.`
   - Without such an issue the part is `Every open issue on the board is in the queue.`, or `No issue is open.` when the
     board has none.

   `Add` puts the issue at the end, by the rules of `queue add`: it reads the board and checks again, so an issue whose
   status changed since the last sync is refused with today's reason. An issue that waits for another one can be added.

4. **The warning.** An entry that depends on an issue that stands later in the queue and is not done gets, in the cell of what
   the driver would do, a second line marked as an error:
   `Warning: it stands before #<a>, #<b>, which it depends on.` with every such issue in ascending order.
   - It is worked out at each load from the order and the copied dependencies. So it also comes from an order made with the
     command or by adding the other issue later, and it goes when the order is right or the other issue is done.
   - Only direct dependencies count. An entry in work has no warning.
   - The first line of the cell stays `would be skipped: <the first reason>`, which for an entry at its status is
     `waits for #<a> (<status>)`. The change is not refused, and the driver passes over the entry as before.
   - When the dependencies were not copied yet there is no warning; the page already says that they are missing.

5. **The request.** Each table with buttons is inside one `<form method="post" action="/queue">`. Each button has the name
   `change` and one of these values. There is no other field and no script.

   | Button | Value |
   |---|---|
   | `Add` | `add <n>` |
   | `Remove` | `remove <n>` |
   | `Up` | `move <n> before <m>` |
   | `Down` | `move <n> after <m>` |

   `<n>` and `<m>` are 1 to 9 digits, do not start with 0 and differ. Each button has an `aria-label` that names the issue,
   such as `Move #12 up`. The server checks a `POST` in this order and answers the first that fails with an error, having
   read and changed nothing in the database:
   1. `Host` as for a `GET`, else 403.
   2. `Origin` is there once and equals `http://` and the request's `Host`, else 403. Absent and `null` are refused too.
   3. The path without a query string is `/queue`, else 405 for `/` and 404 for any other.
   4. `Content-Length` is a whole number of at most 1000, else 413 (411 when it is absent). `Content-Type` is
      `application/x-www-form-urlencoded`, and the body is exactly one field `change` with a value of the table, else 400.

   A body of at most 1000 bytes is read before any answer, so that the browser gets the error instead of a closed
   connection. `GET` and `HEAD` of `/queue` stay 404. The policy header changes only `form-action 'none'` to
   `form-action 'self'`.

6. **The change and its answer.** The server calls the functions of `queue_command.py` in its own process, with its own
   connection that can write; a load of the page keeps its read-only one. A move is one transaction, in which the
   place is worked out from the neighbour. Each request reads the configuration again, as a load does.
   - Whatever the command says, the answer is 303 to `/`. So a reload never sends the change again.
   - The server keeps the last 5 results in memory. The page shows them above the queue, newest first, under
     `Changes made on this page`, each as `<time> <line>`: the time as in iteration 145, decision 6, and the line of the
     command, such as `queue: #12 moved to position 1 of 3` or `queue: refused: #12 is not in the queue`. A refused or failed
     one is marked as an error. The texts pass through the function of iteration 145, decision 5.
   - Without a result the part is not there. The list ends with the server; no file and no table holds it.
   - It is kept rather than sent with the answer because a reload can replace an answer that takes long, and a double click
     on `Add` gives a success followed by a refusal: both must be seen.
   - A failure before the queue is reached (configuration, no database) is a result too: `queue: <reason>`.

7. **Only the queue can change.** The server knows the four values of decision 5 and nothing else. No value of a request
   reaches a shell, a file name, SQL text or a call to GitHub: the numbers are matched, turned into integers and bound as
   parameters.
   - `move` and `remove` write only the table `queue`.
   - `add` also refreshes the copy of the board (`items`, `issues` and the board's row of `sync`), as `queue add` does. Its
     calls to GitHub are the reads of the sync. `companion/` holds no GraphQL mutation and no `gh` call other than
     `gh api graphql` and `gh api rate_limit`, and a test keeps it so.
   - The page has no button, value or address for a status, a label, an issue's text, the driver or the configuration.

8. **While the driver is in a step** a change writes the queue at once and touches no process, slot or record. The driver
   sees it at its next round. When the maintainer removes the entry whose step is running, the step goes on, and the driver
   may print its line that the entry was not taken out of the queue. No script changes for this.

9. **Local machine only.** The server still listens on `127.0.0.1` alone. With `Host` and `Origin` checked, another machine
   cannot reach it and a web site in the maintainer's browser cannot change the queue through it. There is no login: a
   program or another account on this machine can send the same request, as the first can call the command. A secret in the
   form would not change that, because whoever can load the page can read it.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | An issue that may be queued can be added to its queue from the page, and one that may not shows why | Decisions 1, 3 and 6 |
| 2 | A queued issue can be moved up or down and removed, and the driver's next pick follows the new order | Decisions 2, 6 and 8 |
| 3 | Putting an issue before one it depends on is shown as a warning, and the driver still skips it | Decision 4 |
| 4 | A change made while the driver is in a step takes effect at its next pick and never interrupts the step | Decision 8 |
| 5 | The page changes the queue only: no board status, no label, no issue text | Decisions 5 and 7 |
| 6 | The page accepts changes from the local machine only | Decisions 5 and 9 |

## Tests

The cases of the page go into `tests/smoke-companion.sh`, with its repository, clock, fake `gh` and running server. A helper
sends a form with Python's `urllib`, by default with the right `Origin`, and does not follow the 303.

- Criterion 1:
  - *page, not in the queue*: an Approved story, a Ready bug, a Ready story, an Approved bug, an epic, an issue without a
    status, one at Backlog, a closed one and a queued one, with renamed statuses and labels: the exact rows in their order,
    `Add` on the first two only. Each reason equals the line of `queue add` for that issue. All queued, no open issue, and
    dependencies not copied yet.
  - *page, add*: 303 to `/`; the issue is last in `queue list --porcelain`, and the page shows the line and its time. An issue
    that is Approved in the copy and at Ready on the board is refused and its row then shows the reason. A failing `gh` gives
    the `failed` line and an unchanged queue.
- Criterion 2:
  - *page, move and remove*: `Up`, `Down` and `Remove` taken from the page's own buttons give the exact order and line; the
    first entry has no `Up`, the last no `Down`. The same move sent twice moves once. With an entry removed since the load the
    move keeps to its neighbour; with the neighbour gone it is refused. Six changes show the last five, newest first.
  - `smoke-drive-stuck.sh`, *queue changed on the page during a step*: `companion serve` runs, three Approved stories are
    queued, and the fake `claude` sends `Up` for the third during the first step: the picks are the first, the third, the
    second.
- Criterion 3:
  - *page, warning*: a story before the one it depends on has the skip reason and the exact warning; two later
    dependencies are both named. No warning with the order turned round, with a done dependency, with one that is not queued,
    for an entry in work, and before the dependencies are copied.
  - `smoke-drive-stuck.sh`, *queue, before its dependency*: of two queued Approved stories the first depends on the second: the
    driver takes the second, then, once that is Done, the first. (The cases of iteration 144 wait for an issue that is not
    queued.)
- Criterion 4: the case of criterion 2 in `smoke-drive-stuck.sh` also asserts that the first step ends as usual, with its `run`
  line and exit code 0.
- Criterion 5, *page changes the queue only*:
  - after `move` and `remove` the log of the fake `gh` is empty and every table but `queue` has the same rows;
  - after `add` the log holds only the calls of a sync, and only `items`, `issues`, `sync` and `queue` may differ;
  - `status 12`, `add 12; remove 11`, `add 012`, `add 0`, `move 11 before 11`, `move 11 1`, an empty value, two fields, another
    field, JSON and a body over 1000 bytes get their error and change nothing;
  - no file of `companion/` holds the word `mutation`, and `gh_api` is called only with `graphql` and `rate_limit`.
- Criterion 6, *page, who may change*: no `Origin`, `null`, `http://pages.example.com`, `https://127.0.0.1:<port>`, another
  port, and `http://localhost:<port>` with the `Host` `127.0.0.1:<port>`: each 403 and an unchanged database file.
  `localhost` in both is accepted. The case that the socket is bound to `127.0.0.1` stays.

Three cases of iteration 145 change: a `POST` of `/` is 405; the case *text* allows `form` and `button`, with the `action`
`/queue` only, and expects the new policy header; its title full of markup also stands in "Not in the queue". A load still
makes no `gh` call and changes no file.

`bash tests/check.sh` is green. `gh workflow run ci.yml --ref <branch>` is run once before merging, for macOS and Git Bash.

By hand, before the merge, against a test board:

1. Run `companion sync` and `companion serve`, and open the page in a browser. Add three Approved stories. Start the driver.
2. During its first step move the last entry up with the button. The step goes on, and the next pick is that story.
3. Put a story before one it depends on: the warning is there, and the driver passes over it.
4. Do one change in each browser at hand (Chrome, Firefox, Safari), to see that each sends the `Origin` of decision 5. Name
   them in the pull request.

## Files touched

- `companion/serve.py`: decisions 5 and 6: the `POST`, its checks, the last results, the policy header.
- `companion/queue_command.py`: a call that gives its exit code and line without printing, used by the command and the page;
  the move beside a neighbour; the reason of decision 3 as a function of its own. The command's behaviour and lines stay.
- `companion/tasks.py`: the issues of "Not in the queue" and the warning.
- `companion/page.py`: the buttons, the part "Not in the queue", the warning, the results, the explanation of the words.
- `companion/__main__.py`: its header no longer calls the page read-only.
- `README.md`: "The optional companion": the buttons, what they can and cannot change, that `Add` calls GitHub, the warning,
  and who can send a change; "starts a read-only web page" and "never calls GitHub" are corrected to hold for loading only;
  the row of `companion/`.
- `tests/smoke-companion.sh`, `tests/smoke-drive-stuck.sh`: as under "Tests".
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 147 (#527): the maintainer can order the driver's queue on the companion's page: each queued issue has the buttons Up, Down and Remove, each open issue that may be queued has Add, and every other one shows why it may not. An entry that stands before an issue it depends on gets a warning, and the driver still passes over it. A change counts at the driver's next pick and never interrupts a step. The page changes the queue only, never a status, a label or an issue, and it accepts a change only from its own address on this machine. Loading the page still makes no GitHub call; Add reads the board first, as companion queue add does.`

## Risks

- **`Add` can take long.** It waits for a running sync and for GitHub, up to 30 s plus `github.ghTimeoutSeconds`, and the page
  shows nothing meanwhile but the browser's own sign. The result is on the page after the next reload in any case.
- **The buttons are as old as the last sync.** A story approved a moment ago shows the reason and no `Add` until a sync has
  run. `sync --watch` keeps the page fresh, and `queue add` works at once.
- **A browser that sends no `Origin` with a form** cannot change the queue: each click gives 403. The command still works. The
  hand check looks at the browsers at hand.
- **Programs and other accounts on this machine** can change the order (decision 9). They can start nothing that the maintainer
  has not set to Approved or Ready.
- **A reload can come while the maintainer reaches for a button**, and the rows can have moved. The button names its issue, and
  the result is shown.
- **A long backlog makes a long page.** "Not in the queue" has a row for each open issue; those that can be added come first.
- Iteration 146 (#526) also changes `companion/queue_command.py`, `companion/__main__.py`, `README.md` and both test files.
  Whichever comes second rebases.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #527, 2026-12-28). No new step is
  added; `smoke-companion.sh` uses its running server, and `smoke-drive-stuck.sh` starts one.

## Size estimate

L: about 560 lines: 210 in `companion/` (75 in the server, 45 in the queue command, 35 in the tasks, 55 in the page), 310 in
the tests, 40 in the README and the other files. One pull request.

## Not done

- No status, label or issue text is changed from the page, and it does not start or stop the driver (the issue's own limits).
- No spec queue on the page, no list of stories that wait for approval and no switch for the approval of specs (#529).
- No button for one more run (#528).
- No dragging, no field for a position, no change of several issues at once, no undo, and no script in the page.
- No new word of `companion queue`: a move beside a neighbour is only for the page.
- No login, no access from another machine and no choice of the port.
- No record of who changed the order; the results end with the server.
- `/nightmill:status`, the dashboard and the pane do not show the queue.
- The warning does not name an indirect dependency; the driver's reason names what the entry waits for.

## Left

- **"Its queue" in criterion 1.** With iteration 146 there are two queues. The issue depends on #524 and #525 only, and the
  first criterion of #529 puts the spec queue on the page, so this spec takes the queue of iteration 144. A Ready story
  therefore shows `a story can be queued only at Approved`. When the maintainer wants `Add` for the spec queue here, #526 has
  to be merged first.
- **The dependencies** #524 and #525 are delivered. The issue names them in a sentence only; no line `Depends on:` is needed.
