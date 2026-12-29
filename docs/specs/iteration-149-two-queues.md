# Iteration 149: the page shows two queues while the approval of specs is on and one while it is off, and has a switch for it

Status: delivered in iteration 149 (PR #718)

Story #529, epic #518. The companion's page gets the spec queue beside the queue it has. With `approval.required` on it shows
the spec queue, the stories that wait for approval, and the implementation queue. With it off it shows one queue, and a story
whose spec passed moves on in it to its implementation. A new part names the setting in force and where it comes from. Its
switch asks once, then opens a pull request that changes the setting; the maintainer merges it, as decision record 0012 asks.
The files that change are under "Files touched".

It needs iteration 147 (#527) merged first: that adds the forms, the buttons and "Not in the queue".

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The switch only proposes the change that 0012 already allows, and only
  the maintainer's merge makes it count. Neither the page nor the queues set a status.
- *A new, renamed or removed config key*: no. `approval.required` exists (iteration 142).
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them changes.
The issue's own check against a board is under "Tests".

`scripts/drive.sh` stays bash and runs on Linux and macOS and in Git Bash on Windows. The Python is in `companion/` only
(decision record 0011). The new cases are in `tests/smoke-companion.sh` and `tests/smoke-drive-stuck.sh`.

**Earlier specs replaced in part**, everything else in them stays:

- iteration 142, decision 2, "No skill, script or question offers it": the companion's page offers it. Who turns it off or on
  stays;
- iteration 144, decision 1, and iteration 146, decision 1, "A sync never changes it": a sync moves an entry to the other queue
  in the two cases of decision 4. Iteration 144, decision 10: such an entry no longer stays where it was;
- iteration 145, decision 4: the server also answers `GET` and `HEAD` of `/approval`; decision 5: the parts of the page;
  decision 7: the list `Queue` becomes the parts of decisions 2 and 3;
- iteration 146, decision 5, "With only a spec queue, a tie of priorities still ends the run": this stays until a story has moved
  on to the queue. From then on the run has a queue, and a tie takes the lowest number (decision 5);
- iteration 146, decision 7: in both settings a story at Approved, In progress or Review moves on to the other queue instead of
  only leaving (decision 5); "Not done", that nothing moves a story from the spec queue to the other queue;
- iteration 147, decision 1: the spec queue is on the page too; decision 3: which issues "Not in the queue" lists and two of its
  reasons (decision 6); decision 4: the warning looks at one part of the joined queue (decision 3); decision 5: the server also
  answers a `POST` of `/spec-queue` and `/approval`; decision 7: the page can also propose the change of one configuration
  key, and `companion/` holds the three GraphQL mutations of decision 9.

## Facts this rests on

Read on this branch at 2fa1bad, on 2026-12-28. Against GitHub only its GraphQL schema and one read query were run.

- 0012: "Only the maintainer turns it off or on, by merging that change into the base branch. An agent writes the change only when
  the maintainer asks, and never enables auto-merge on it." So a live value, as `slot.sh --capacity` has, is ruled out.
- Approval is off only for the boolean `false` in the base branch's configuration as last fetched. A fallback to the working tree
  is on (iteration 142, decision 1). `base_config` in `companion/sync.py` does not say today which of the two it read.
- The two queues are the tables `queue` and `spec_queue`. The driver takes the first entry of `queue` that can start, and only
  when there is none the first of `spec_queue` (iteration 146, decision 5).
- After a spec step the driver takes the story out of the spec queue, and nothing puts it into the other one. Each issue is tried
  at most once per run.
- During a `/spec` run a story stands at Spec review for minutes before `approval.sh` sets Approved, and a sync can copy it then.
- A story that passed with approval off has the label `approval-off`. When approval is on again, `/next` refuses it until an
  admin sets Approved again (iteration 142, decision 7). The label is in the companion's copy.
- One query gives a branch's head commit and the text of a file in that commit (`Commit.file`). `createCommitOnBranch` takes the
  expected head and needs no checkout and no local git change.
- The implementations of iterations 147 and 148 are not merged.

## Decisions

1. **The setting.** `companion/approval.py` reads it at each load by the rule of `approval.sh`: off only for the boolean `false` on
   the base branch. The part `Approval of specs` stands after the syncs. Its first line is the first that fits:
   - `Off: a story whose spec meets the conditions passes without you; every other one waits for you.`
   - `On: you approve each spec, except those that approval.byRule passes.` when `approval.byRule.enabled` is the boolean `true`;
   - `On: you approve each spec.`

   Its second line says where that comes from:
   - `From .claude/nightmill.json on origin/<base>, commit <7 characters>, as last fetched: approval.required is <value>.` An
     absent key gives `approval.required is absent, and the default is true.` A value that is no boolean is shown as JSON, and
     the line ends `, which is not the boolean false.`
   - `From the working tree, because <why>: there approval is always on.` with the reason `base_config` has.

   This is the setting the scripts use, because they read the same commit. Then comes the switch (decision 7).

2. **Approval on.** Three parts follow in this order, each with its heading:
   - `Spec queue`: the entries of `spec_queue`;
   - `Waiting for approval`: every open story at Spec review, queued or not, by number (decision 4);
   - `Implementation queue`: the entries of `queue`.

   Both queues have the columns and buttons of iteration 147. The line for `limits.paused` stands once, above the first part. Below
   the last one stands
   `The driver takes the first issue of the implementation queue that can start, and a story of the spec queue only when there is none.`
   Empty parts are `The spec queue is empty; the driver writes no spec.`, `No story waits for approval.` and
   `The implementation queue is empty; the driver picks by priority.`

3. **Approval off.** One part, `Queue`, holds the entries of `queue` and then those of `spec_queue`, numbered through. The table has
   one more column after `Status`, `Next step`: `spec` for an entry of `spec_queue`, else `fix` for a bug and `implementation` for
   a story.
   - This is the order in which the driver takes them, so it is one queue for the driver too. Joining changes no table: each queue
     keeps its order.
   - The first story of the spec part gets its spec and, when it passes, stands at the end of the implementation part (decision 5):
     directly before the stories whose spec is not written. So it keeps its place and runs on to its pull request.
   - An entry moves within its part: the last of the first part has no `Down` and the first of the second no `Up`. The warning of
     iteration 147, decision 4, looks at the same part only, because the buttons cannot repair another case. A line below the
     table says `An issue that can be implemented stands before a story whose spec is not written.`
   - `Waiting for approval` follows only when a story is in it. Empty, the queue is
     `The queue is empty; the driver writes no spec and picks by priority.`

4. **The status decides the place**, in both settings:

   | Status in the copy | A queued story stands in |
   |---|---|
   | Ready, Spec | the spec queue |
   | Spec review | `Waiting for approval`, in no queue |
   | Approved, In progress, Review | the implementation queue |

   A bug is only ever in the implementation queue.
   - **A sync moves an entry** that is in the wrong table, in the transaction that writes `items`, after them:
     1. a story of `queue` at Ready or Spec goes to the end of `spec_queue`;
     2. a story of `spec_queue` at Approved, In progress or Review goes to the end of `queue`.

     Several keep their order. One that is in the other table already only leaves the wrong one. "Story" is every issue without
     `labels.bug` and `labels.epic`. A sync removes no other entry, moves no other one and adds none.
   - **The page leaves out** a story of either table at Spec review, which stands in `Waiting for approval`, and one of
     `spec_queue` at Done, which no queue is for. The tables keep them: the driver removes those of `spec_queue` (iteration 146,
     decision 7), and a story of `queue` is back at its place when it is Approved again. A sync must not remove them, because a
     story with approval off passes through Spec review.
   - The statuses and the moves are written in one transaction, so no load sees a status without its move. Only a database that no
     sync of this version has written yet can hold a story of `spec_queue` at Approved, In progress or Review; until the first
     sync it is shown in the spec queue with its reason.
   - Every other entry, such as one at Backlog, stays in its queue with its reason. So does a story of `spec_queue` that is not on
     the board.
   - **`Waiting for approval`** has the columns `Issue` and `What it waits for`. The second is `in work in slot <s>`; else with
     approval on `your approval`; else
     `your approval, or /spec <n> run again, which lets it pass when every condition holds`.
   - **What the driver would do** with an entry of `spec_queue`: as in iteration 145, decision 7, with the reasons of iteration 146,
     decision 8: `is not on the board`, `is an epic`, `is a bug`, `is at <status>, not <Ready>`, then the reasons 4 to 6 of
     iteration 145.
   - With approval on, a story of the implementation queue at Approved with the label `approval-off` gets a second line in that
     cell: `It passed with approval off; /next refuses it unless you set <Approved> again after that.` The copy does not say who
     set the status last, hence "unless".

5. **A story moves on after its spec**, in both settings. `spec-queue` gets one more call for the driver, `spec-queue pass <n>`.
   It takes the story out of the spec queue and puts it at the end of `queue`, in one transaction, and prints
   `spec-queue: #<n> passed on to the queue at position <p> of <k>`. When `queue` has the story already, it does and prints
   exactly what `remove` does. It refuses as `remove` does, and makes no GitHub call.
   - Where the driver takes a finished story out of the spec queue (iteration 146, decision 7), it calls `pass` when the board it
     just read has the story at Approved, In progress or Review, else, at Spec review or Done, `remove` as today. A failure gives
     today's line.
   - When a `pass` before the pick succeeds, the driver reads `queue` once more in that round, by the rules of iteration 144,
     decision 4, so that the story is picked from its place.
   - A story that passed is then an entry of the queue like any other. So the first read of `queue` that finds it gives the run a
     queue, by the unchanged rule of iteration 144, decision 4, also when the run began with only a spec queue and when the story
     was tried in this run. A tie of priorities then no longer ends the run: the driver takes the lowest number and prints the
     line of iteration 144, decision 6. While no story has moved on, a run with only a spec queue still ends at a tie.
   - A story is still tried at most once per run. One whose spec was written in this run stays in the queue as `can start`, and
     the next run implements it (see "Left").
   - A story that the driver finds at Spec review leaves the spec queue as today (iteration 146, criterion 4) and is then not
     queued. It stands in `Waiting for approval`, and after an approval by hand it has `Add` (see "Left").

6. **The buttons and "Not in the queue".** `POST /spec-queue` takes the values, checks and answers of `/queue` (iteration 147,
   decisions 5 and 6) and calls the code of `companion spec-queue`; its results start with `spec-queue: `. `pass` is no value of
   a form. In the joined table the buttons of the spec part carry `formaction="/spec-queue"`.
   - "Not in the queue" lists the open issues that no part of decisions 2 and 3 shows. A story at Ready has `Add` for the spec
     queue, a story at Approved and a bug at Ready `Add` for the implementation queue. The `aria-label` names the queue.
   - Two reasons change on the page, because the page now offers both queues; the commands keep their lines:
     - `#<n> is a story at <status>; a story can be queued at <Ready> for its spec or at <Approved> for its implementation`
     - `#<n> is an epic; an epic cannot be queued`

7. **The switch** is a button `Turn approval off` or `Turn approval on` in the part `Approval of specs`, in a form with
   `method="get" action="/approval"`. It changes nothing: it opens the question. `GET /approval` checks `Host` and reads as `/`
   does, makes no GitHub call, does not reload itself, and always asks about the other value than the one in force. When the
   configuration comes from the working tree there is no button but
   `It cannot be changed here: the configuration is not on a base branch.`, and `/approval` says the same.

8. **The question** is one page, and the only one. Issues are named as `#<n>`, in the order of the page, or `none`.
   - Heading: `Turn the approval of specs off?` or `Turn the approval of specs on?`
   - `This opens a pull request that sets approval.required to <false | true> in .claude/nightmill.json on <base>. Nothing changes until you merge it and this checkout has fetched <base>. It is never merged by itself.`
   - Off:
     - `The two queues become one: <the entries of the implementation queue>, then <those of the spec queue>.`
     - `A story whose spec meets the conditions is then implemented without your approval, and no person reads that spec.`
     - `Waiting for approval now: <issues>. They go on waiting; /spec <n> run again lets one pass when every condition holds.`
     - `The repository needs the label approval-off; without it every story still waits for you.`
   - On:
     - `The queue is separated by status. Spec queue: <issues>. Waiting for approval: <issues>. Implementation queue: <issues>.`
     - `At <Approved> with the label approval-off: <issues>. /next refuses each of them unless you set <Approved> again.`
   - `This is as of the last sync of the board, <time>.`
   - Two buttons: `Open the pull request`, in a form `method="post" action="/approval"` with the name `approval` and the value `off`
     or `on`; and `Cancel`, a form with `method="get" action="/"`.

9. **The change.** `POST /approval` is checked as `/queue` is, with the one field `approval` and the value `off` or `on`. The server
   does one such request at a time, then answers 303 to `/`, and the page shows the result (iteration 147, decision 6). All calls
   to GitHub share one limit of `github.ghTimeoutSeconds` and go through `gh api graphql`:
   1. **Read**: the repository's id, the head commit of `<base>` with the text of `.claude/nightmill.json` in it, and the first 100
      open pull requests. `<base>` is the branch the local rule read.
   2. **Refuse**, with nothing written, in the cases of the table below.
   3. **Edit the text** (decision 10).
   4. **Write**, one mutation per request, each only after the one before succeeded: `createRef` of the branch
      `chore/approval-<off | on>-<YYYYMMDD-HHMMSS, UTC>` at that head commit; `createCommitOnBranch` with this one file and that
      commit as the expected head; `createPullRequest` into `<base>`.

   | Case | Line in the results |
   |---|---|
   | opened | `approval: pull request #<pr> turns it <off or on> when you merge it: <url>; then run git fetch origin` |
   | the base branch has the value already | `approval: refused: it is already <off or on> on <base>; run git fetch origin` |
   | an open pull request from this repository whose branch starts with `chore/approval-<off or on>-` | `approval: refused: pull request #<pr> already does this: <url>` |
   | the working tree is read, or decision 10 refuses | `approval: refused: <reason>` |
   | a call failed before the branch was made | `approval: failed: <reason>; nothing was changed` |
   | a later call failed, or `createRef` got no answer in time | `approval: failed: <reason>; look on GitHub for the branch <branch>` |

   - The title and the commit's message are `Turn the approval of specs <off | on> (approval.required <false | true>)`. The body
     says what the key does with a reference to nightmill's decision record 0012, that the companion's page opened the pull
     request, that only the maintainer merges it, and that it has no auto-merge.
   - **In no other way.** The server never merges, never enables auto-merge, writes no local file, no local commit and no value
     that is in force before the merge, and does not fetch. The three mutations stand in `companion/approval.py` alone, and no value
     of a request reaches them but `off` or `on`.
   - The click is the maintainer's request that 0012 asks for. The server cannot prove who clicked (iteration 147, decision 9);
     the merge is the gate.

10. **The edit** changes the one value and no other byte. A small scanner finds the place in the JSON text:
    - `approval.required` is there: its value is replaced.
    - `approval` is an object without it: `"required": <value>` becomes its first member.
    - There is no `approval`: `"approval": { "required": <value> },` becomes a line of its own directly after the first `{`, with two
      spaces before it and the line end of the file.

    Turning it on writes `true` and does not delete the key. Then the new text is parsed and compared: it must be the old
    configuration with only this value changed. Else, and when `approval` is no object, the file is cut or missing, or the text is
    not valid JSON, the reason is `.claude/nightmill.json on <base> cannot be edited safely; change approval.required by hand`.

11. **What does not change.** A load of `/` and of `/approval` makes no GitHub call and writes nothing. The driver's order, limits and
    summary stay, but for the tie in decision 5. Without the companion nothing changes.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | With approval on, the page shows a spec queue and an implementation queue, and the stories waiting for approval between them | Decisions 2 and 6 |
| 2 | With approval off, the page shows one queue in which a story runs from its spec to its pull request | Decisions 3 and 5 |
| 3 | An issue stands in the queue its board status puts it in, in both settings | Decisions 4 and 5 |
| 4 | Switching approval off joins the two queues into one and keeps each queue's order | Decision 3 |
| 5 | Switching approval on separates them again by status, and a story at Spec review waits for approval | Decisions 2 and 4 |
| 6 | The switch shows what it will change and asks once before it does | Decisions 7 and 8 |
| 7 | The switch changes the setting the way the approval story's decision record allows and in no other way | Decisions 9 and 10 |
| 8 | The page shows the setting that is in force and where it comes from | Decision 1 |

## Tests

The cases of the page go into `tests/smoke-companion.sh`, with its repository, fake `gh`, running server and the form helper of
iteration 147. "Off" is `approval.required` `false` in the commit `origin/main` names. The fake `gh` learns the read and the three
mutations of decision 9, logs each and can fail each.

- Criterion 1, *two queues*: entries in both tables and three stories at Spec review, one of them queued nowhere and one in work: the
  three headings in their order, the exact rows, the buttons of each table with their address, and each empty text. `Up`, `Down`,
  `Remove` and `Add` on the spec queue change `spec_queue` only, and give the lines of the command. "Not in the queue" has `Add` for
  a Ready story, an Approved one and a Ready bug, and both new reasons.
- Criterion 2:
  - *one queue*: the same tables with approval off: one table, numbered through, with `Next step`; no `Down` and no `Up` at the border;
    a dependency across the border gives no warning. `Waiting for approval` is there with its text, and gone when it is empty.
  - *pass*: the exact line and both orders, the same with approval off and on; for a story that `queue` has already, the line of
    `remove`. One that is not queued is refused. No `gh` call.
  - `tests/smoke-drive-stuck.sh`, *spec passes on*: approval off, two stories in the spec queue. The first ends its step at Approved, the
    second at Spec review: the first is the last entry of the queue, the second is in none, and neither gets a second step. A
    second driver run starts `/nightmill:next` for the first. With approval on the result is the same.
    *passed before the pick*, in both settings: an entry of the spec queue is at Approved when the run starts, and an Approved story of a
    better priority is not queued: the first pick is the entry.
    *spec passes on and a tie*, in both settings: only a spec queue with one story, and two tied Approved stories that are not queued.
    When the spec step ends at Approved, the tied ones then run by number, with the line of iteration 144, and the run does not
    end at the tie. When it ends at Spec review, the tie ends the run: the existing case *spec queue and a tie* stays as it is.
- Criterion 3, *the status decides*, once with approval on and once off: after a sync a story of `queue` at Ready and one at Spec are at
  the end of `spec_queue` in their order. Stories of `spec_queue` at Approved, In progress and Review are at the end of `queue` in their
  order, and the page shows them in the implementation queue, or in the first part of the joined one. A story of `spec_queue` at Done
  is on no part of the page. A bug at Ready, an epic, an entry at Backlog and one that is not
  on the board do not move. A story at Spec review is in no queue on the page and still in its table. One that is in both tables
  leaves the wrong one. A failed board part moves nothing.
- Criterion 4, *switched off*: the two orders before; the base branch's commit changes; the next load shows the first order followed by the
  second, and both tables are unchanged.
- Criterion 5, *switched on*: from the joined queue with stories at Ready, Spec review and Approved: each is in its part. The Approved one
  with the label `approval-off` has the second line, one without the label does not.
- Criterion 6, *question*: the exact text for off and on, with issues and with `none`; the page has no reload; `GET /approval` makes no
  `gh` call and changes no file. A foreign `Host` gives 403. `Cancel` leads to `/`. Without a remote there is no button, on both pages.
- Criterion 7:
  - *pull request*: 303; the log holds the read and the three mutations in order, with the base's head as the expected head. The committed
    text differs from the old one in the one value only. The result line is exact. The configuration in the checkout, `HEAD`, all local
    refs and the setting on the page are unchanged.
  - *edit*, called directly: the key there as `true`, `false` and `"no"`; `approval` with `byRule` only, and empty; no `approval`; this
    repository's own configuration; CRLF; a nested `required` elsewhere and a text value that holds `"approval": {`. The key twice,
    `approval` as a list, and invalid JSON are refused.
  - *refused and failed*: each row of the table of decision 9 with its exact line. After a refusal the log holds no mutation, and after a
    failed one no later mutation.
  - *in no other way*: the word `mutation` is in `companion/approval.py` only, with exactly these three names, and no file of `companion/`
    names `mergePullRequest`, `enablePullRequestAutoMerge` or `updateRef`. This takes the place of the case of iteration 147 that finds no
    mutation at all. A `POST` with another value, two fields or no `Origin` gets its error and makes no call.
- Criterion 8, *setting*: absent, `true`, `false`, `"false"`, `approval.byRule` on, `git.baseBranch` other than the default branch, and no remote:
  both lines exact, with the commit. For each the page says off exactly when `approval.sh --by-rule` treats it as off. An unfetched change
  on the remote does not show.

An existing case that has a story at Ready or Spec in `queue` over a sync gets another status. `bash tests/check.sh` is green.
`gh workflow run ci.yml --ref <branch>` is run once before merging, for bash 3.2 and Git Bash.

By hand, before the merge, in a test project with its own board:

1. Queue stories at Ready and Approved, have one at Spec review, run `companion sync --watch` and `companion serve`, and compare the
   three parts with the board.
2. Press `Turn approval off`, read the question, open the pull request, and look at its diff: one value. The page still says on. Merge
   it and run `git fetch origin`: the page says off with the new commit and shows one queue in the expected order.
3. Run the driver on a small Ready story of the queue: after its spec it stands in the implementation part, and the next run
   implements it.
4. Turn it on again the same way: the queues are separate, and the story at Spec review waits.

## Files touched

- `companion/approval.py` (new): decisions 1, 9 and 10.
- `companion/serve.py`: `/approval` and `/spec-queue`, and the read of `spec_queue`.
- `companion/tasks.py`: decisions 2 to 4 and the issues of decision 6.
- `companion/page.py`: the parts, the question, the explanation of the words.
- `companion/queue_command.py`: `pass`, and the moves of decision 4. `companion/__main__.py`: the usage.
- `companion/sync.py`: the board part calls those moves; `base_config` also says where the configuration came from.
- `scripts/drive.sh`: decision 5, and its header.
- `README.md`: "The optional companion" (the parts, the joined queue, `pass`, what a sync moves, the switch and that it needs `gh`,
  the merge and a fetch), "The driver" (a queued story whose spec is approved moves on to the other queue, and
  from then on a tie does not end the run), the paragraph on `approval.required` (the switch), and the
  row of `companion/`.
- `.claude/CLAUDE.md`: `approval.py` in the line of `companion` in the layout.
- `tests/smoke-companion.sh`, `tests/smoke-drive-stuck.sh`, `tests/fixtures/companion/fake-gh.sh`: as under "Tests".
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 149 (#529): the companion's page shows the spec queue too. While the approval of specs is on it shows the spec queue, the stories waiting for approval and the implementation queue; while approval.required is false it shows one queue, in which a story runs from its spec to its pull request. In both settings a story of the spec queue that is Approved moves to the end of the implementation queue (by a sync, or by companion spec-queue pass, which the driver calls). An issue stands where its board status puts it, and a sync moves an entry whose status changed. The page names the setting in force and the commit it comes from. Its switch says what will change, asks once, and opens a pull request that sets approval.required; it counts only when the maintainer merges it, as docs/decisions/0012 says, and never merges by itself.`

It changes `.claude/`, so its pull request is not auto-merged.

## Risks

- **The switch does not act at once.** It needs a merge and a fetch. The result line and the question say so, and the page shows the
  commit in force. A maintainer who expects a light switch may click twice; the second click is refused with the number.
- **The page can write to GitHub for the first time**, with the login of `gh`. A program or another account on this machine can send
  the form and so open a pull request. It cannot turn approval off without a merge. Whoever can merge could do that before.
- **A branch is left on GitHub** when a later call fails. The line names it; the page deletes nothing.
- **A sync that read the board before a story changed** can move an entry back after the driver moved it on. The next sync or the
  driver's next round moves it again, to the end of its queue; its old place is lost.
- **A story the maintainer moves from Approved back to Ready** goes to the spec queue by itself, and the driver then runs `/spec` for it.
  Its status Ready is what allows that.
- **A story in the spec queue whose spec was written and approved by hand** is now queued for its implementation by itself, with
  approval on too. The driver then takes it before the work picked by priority. The maintainer queued and approved it, and can
  remove it. One that is moved at In progress or Review stays until the maintainer removes it (iteration 144, decision 10).
- **After approval is turned on again** the driver can start a story that passed before, and `/next` refuses it. That costs a short
  step. The page and the question name these stories.
- **The rule for "off" exists twice**, in bash and in Python. A test compares them, and a comment names the twin.
- Iterations 147 (#527) and 148 (#528) change the same files of `companion/`, `scripts/drive.sh` and both tests. Whichever comes second
  rebases.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #529, 2026-12-28). No new step is added,
  and the cases use the server that runs.

## Size estimate

L: about 890 lines: 370 in `companion/` (150 in `approval.py`, 45 in the server, 65 in the tasks, 75 in the page, 35 in the queue command and
the sync), 20 in `scripts/drive.sh`, 435 in the tests and the fake `gh`, 65 in the README and the other files. One pull request.

## Not done

- No single spec is approved from the page, and there is no setting per story or per epic (the issue's own limits).
- The switch does not merge, does not fetch, and shows no state of its pull request after the server has ended.
- `approval.byRule` cannot be changed from the page.
- Turning approval off passes no story that already waits at Spec review; `/spec <n>` does (iteration 142, decision 9).
- A story that is in neither table when the maintainer approves it is not queued by itself; it has `Add`.
- No Ready story can be put before an Approved one or a bug in the joined queue (see "Left").
- No script in the page, no login, and no check that the label `approval-off` exists.
- `/nightmill:status`, the dashboard and the pane do not show the queues or the setting.
- No decision record: 0011 and 0012 allow all of this.

## Left

- **The order of the joined queue.** The issue asks for one queue that keeps each queue's order, not how the two are put together. This
  spec puts the implementation part first, the driver's order today, so no order is invented and none is lost at the next
  switch. A queue in which a Ready story can stand before an Approved one would need one table for both and another pick in the
  driver.
- **One run or two.** "Runs from its spec to its pull request" is met over two driver runs, because iterations 144 and 146 try each issue
  once per run. Doing both steps in one run would change that rule, the summary's table and the use of
  `limits.issuesPerRun`. The maintainer says if it should.
- **A story the driver took out at Spec review.** Iteration 146 (its criterion 4) takes a story out of the spec queue when its spec
  run ends at Spec review, so it is no longer queued when the maintainer approves it, and needs `Add`. This spec keeps that, and
  reads criterion 3 as a rule for the issues that are queued. Queueing it by itself after the approval would change that
  criterion of #526. The maintainer says if it should.
- **The dependencies.** #522 and #526 are delivered. #527 is not, and `/next` must not start this story before it is merged. The issue names
  the three in a sentence, which is not read as a dependency; the maintainer adds the line `Depends on: #527`.
