# Iteration 148: a task stopped by a limit gets one more run from a button on the page

Status: delivered in iteration 148 (PR #722)

Story #528, epic #518. In a project with the companion, a run that stops now writes why into the slots' record. The
companion's page shows a button for a task stopped by its cost, time or turn limit; a click writes one grant for that issue
into the same record. The next run of the issue uses the grant up: the gate counts its cost and its minutes from zero, the
claim removes the label `blocked`, and the skill continues the work. The driver starts such a run by itself. No limit of the
configuration changes. A task stopped by its fix rounds or check rounds gets no button here (#712). The files that change are
under "Files touched"; the work comes in three pull requests.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. Neither the page nor the grant sets a status, and the skills set the
  ones they set today. A bug that continues is already at In progress or Review. Which issues an agent may take gets wider by
  one case (decision 9); as in iteration 44, that changes no status, no order and nobody who sets one.
- *A new, renamed or removed config key*: no.
- *A change to the slot marker format*: no. The new lines go into `ledger.tsv`, which is not a marker. The previous version
  skips lines of a kind it does not know.

The manual check of `verification.manualCheckPaths` applies: `skills/` changes. Its steps are under "Tests".

The scripts stay bash and run on Linux and macOS and in Git Bash on Windows. The Python is in `companion/` only (decision
record 0011). Without the companion's database no `stop` line is written and nobody can grant a run, so such a project sees no
new file, line or output, as record 0011 asks (decision 2).

**Earlier specs replaced in part**, everything else in them stays:

- iteration 140, decision 11 ("The other scripts do not know the database"): `gate.sh --stopped` and `drive.sh` also look whether
  the database file exists, to decide whether a stop is recorded (decision 2). Neither opens it. `ledger.tsv` and the markers
  stay the record and no script reads the copy; deleting the file also ends the recording of stops;
- iteration 53, decision 3: with a grant the gate counts cost and minutes from a later start (decision 5), and `gate.sh` has
  two modes that write a line; decision 9: with the companion's database a breach is also recorded;
- iteration 46, decision 10 ("is not removed (only the maintainer removes it)"), iteration 53, decision 9 (the same rule), and
  the "Not done" lists of iterations 46, 53 and 136 (nothing removes `blocked`): the claim of a granted run removes the label
  (decision 6), because the issue asks for it and the maintainer's click asked for the run. In every other run, resumed or not,
  the label stays and only the maintainer removes it;
- iteration 44, the rule in "Stories and bugs" that a bug is taken only at Ready and that only a story is continued by number:
  a bug named by number is also taken at In progress or Review, but only with an open grant (decision 9);
- iteration 46, "A check fix round" and "Before the watch": in a granted run a round that a limit interrupted is finished as the
  same round, and a local branch ahead of the pull request's head is no hand-over (decision 8). The bound stays;
- iteration 119, decisions 1 and 2: `pr-body.sh --start --skill fix` also takes `--again`, which keeps entries instead of
  replacing the results file (decision 9);
- iteration 91, decisions 1 and 3, and "A rebase conflict" in `ci.md`: a granted `/fix` whose branch is already on `origin` merges
  the base branch instead of rebasing, as `/next` does since iteration 99, decision 10 (decision 9). Every conflict still stops it;
- iteration 116: `resume.sh` also takes `--skill fix`, and its refusal of a slot at work has one exception (decision 7);
- iterations 44, 99 and 116, row N7 and row N8's refusal of a stash entry: with a grant the run sets the files aside itself
  (decision 8). Without one the maintainer does it, as today;
- iteration 114: the claim can print more lines (decision 6), and `pick.sh --skill fix --issue <n>` takes a stopped bug with a
  grant (decision 9);
- iteration 144, decision 6, and iteration 146, "Not done": a granted issue comes before the queues, and the driver continues a
  story at Spec when it has a grant (decision 10);
- iteration 145, decision 7: reason 6, the cost, does not hold for a queue entry with an open grant (decision 4); decision 9:
  the task table has a tenth column, `One more run`, after the nine (decision 3); decision 10: the mark for the label
  `blocked` (decision 4);
- iteration 147, decision 5: the server also answers a `POST` of `/grant`, a second form with the one field `grant` instead of
  `change`, under the same checks; `/queue` stays as it is (decision 3); decision 7: the page can also write a grant
  (decision 3).

## Facts this rests on

Read on this branch, on 2026-12-28. Nothing was run.

- The record says how many rounds were used and what was spent, not why a run stopped (iteration 145, "Left"). A breach is
  told only by a comment and the label `blocked`.
- `gate.sh` adds up the cost of an issue over all its `run` lines, so an issue at its limit is refused in every later run. Its
  minutes start at the slot's take or the driver's step, whichever is later; a run by hand in the same slot goes on counting.
- `pick.sh --claim` is the first change of every run of `/spec`, `/next` and `/fix`, after the gate has run for the issue. A
  run started by a second session on a slot at work is refused before it.
- `resume.sh` refuses a slot whose last report is at most `worktrees.stalledAfterMinutes` old, even when that report is
  `stopped`.
- `/next` and `/spec` can continue a stopped story. `/fix` cannot: it takes only bugs at Ready.
- The driver picks only Ready bugs and Approved stories (and, with iteration 146, queued Ready stories). It never continues an
  issue at Spec, In progress or Review.
- The results file of a run and the record of the tester's files are in the git folder of the worktree that wrote them. A stopped
  `/fix` keeps its slot, so both are still there.
- A `/next` that stops before its pull request usually leaves uncommitted files in the slot. Row N7 of `resume.sh` refuses them.
  A `/fix` whose fixer is interrupted leaves them too; in a `/fix` only the fixer commits.
- `tester-files.sh --restore` takes back the commits after its `--base` and writes the recorded text into each changed tester's
  file. It exits 5 when a file still differs, as when a commit before the base changed it.
- A check fix round is noted on the pull request before its producer starts, and pushed only after its review. "Before the
  watch" in `ci.md` hands over when the local branch is not the pull request's head.
- The implementations of iterations 146 and 147 are not merged. Iteration 147 adds the first form to the page.

## Decisions

1. **Five new kinds of line** in `<worktrees.root>/.slots/ledger.tsv`, each with 11 fields. A field not named here is empty.

   | Field | `stop` | `stop-end` | `grant` | `grant-use` | `grant-end` |
   |---|---|---|---|---|---|
   | 2 | when, UTC | when, UTC | when, UTC | when, UTC | when, UTC |
   | 3 | the start of the driver's step | - | who granted it | the start of the driver's step | - |
   | 4 | the slot | the time of the stop it ends | the time of the stop it answers | the time of the grant | the time of the grant |
   | 5 | the reason's word (decision 2) | - | the same word | - | - |
   | 7 | the reason as text, at most 200 characters | - | - | - | - |
   | 11 | the issue | the issue | the issue | the issue | the issue |

   In fields 3 and 7 a line break becomes a space, and tabs and other control characters are removed. From these lines, in the
   record's order:
   - An issue **is stopped** when it has a `stop` line and no later `stop-end`, `take`, `grant-use` or `step` line, other than
     the steps `stopped`, `handed-over` and `done`. Whose a line is follows iteration 143, decision 9. Its last `stop` line
     counts. A run without slots writes no `take` and no `step` line, so there the claim's `stop-end` or `grant-use` line ends
     the stop (decision 6).
   - A grant **is open** while it answers that last `stop` line and has no `grant-use`. A new `stop` line makes an unused
     grant lapse. So an issue has at most one open grant.
   - A grant **is in use** from its `grant-use` until the first later `stop`, `run` or `grant-end` line of the issue.

   `scripts/lib/grant.sh` works this out for the scripts and `companion/tasks.py` for the page.

2. **What is recorded.** A run records its stop with
   `gate.sh --issue <n> --stopped <word> [--slot <s>]`, the reason on standard input (a here-document, as for `pr-body.sh
   --add`). It makes none of the gate's checks. Another word is a usage error.
   - **Only with the companion.** When the file of `companion.database` (default `.git/nightmill/state.db`, relative to the main
     checkout) does not exist, the call writes nothing, creates nothing, prints nothing and exits 0. The driver looks for the same
     file before each `stop` line it writes itself. Only the file's existence is tested; no Python is looked for and the database
     is not opened. So a project without the companion sees no change (decision record 0011).
   - With that file it writes one `stop` line, creates the folder `.slots` when it is missing, and exits 0; a failed write is a
     note on standard error and never stops the run.

   | Word | Limit | Recorded when |
   |---|---|---|
   | `cost` | yes | a breach of `limits.costPerIssueUsd`; the driver's budget ended the headless run |
   | `minutes` | yes | a breach of `limits.minutesPerIssue` |
   | `turns` | yes | a breach of `limits.turnsPerRole.<role>`; the driver's turn limit ended the headless run |
   | `decision` | no | the run ends in the decision case of **When the rounds are used up**; the text names the findings and their reasons |
   | `story` | no | `/fix` finds that the bug needs a story; the text names the trigger or the choice |
   | `other` | no | every other stop after the claim: a `Stopped:` line, a check hand-over, a rebase conflict (the text is that line), and a run that ends with a blocking finding open on its pull request, its fix rounds used up or not (the text is `blocking review findings are open on PR #<pr>`) |

   - So a task stopped by its fix rounds or check rounds is recorded, but not as stopped by a limit: it has no button and its
     mark names what it waits for (decision 4). #712 is the story for a button there. A breach keeps its own word, also when
     findings are open.
   - The call comes right before the report `stopped`, `handed-over` or `done`, else before the final message. `/fix all`
     makes it per bug. The driver writes the line itself: for each breach it makes, and for a leftover it labels.
   - **A leftover** is a stuck item of iteration 136, decision 7. It gets the label and the comment as today. For its `stop`
     line the first case that fits counts:
     1. The issue is stopped already (decision 1), or its grant is open: no line. The recorded word, and with it the button or
        the grant, stays. This is a granted run that stopped on a pause after its claim.
     2. Its last `grant-use` is later than its last `stop` line, and that grant is still in use or its use was ended by a `run`
        line that is the issue's last one and has `exit <code>`, `no-result` or `signal` in field 7: the word of the stop the
        grant answered, with the text `the granted run ended without a report`. This is a granted run that crashed, by hand or
        together with its driver.
     3. Else: `other`, with the text `left by an earlier run`.
   - In a granted run, after its claim, a gate exit of 1, 2 or 4 is recorded with the word of the stop the grant answered, and the
     gate's line as the text. So a pause does not cost the task its button.
   - A run that ends before it claimed an issue with an open grant records no stop, whatever ended it, and the driver writes no
     `stop` line for an issue whose grant is open. A new `stop` line would make the grant lapse (decision 1).
   - **A granted run that finishes.** A run whose claim printed the `Grant:` line (decision 6) and that ends without a stop to
     record calls `gate.sh --issue <n> --finished` in the same place, by hand and under the driver, with slots and without. The
     call makes none of the gate's checks. When a grant of the issue is in use it appends one `grant-end` line, so the use is
     over and the page shows the grant as used (decision 4). Else it writes nothing. It prints nothing and exits 0; a failed
     write is a note on standard error. Together with `--stopped` it is a usage error.

3. **The button.** The task table gets a tenth column, `One more run`. A task has a button there when it is stopped by a word
   with "yes" above and no grant is open or in use. Beside the button stands what the run may use, from the base configuration:
   `One more run: <m> minutes; when the driver runs it, also $<c> and <t> turns.` with `limits.minutesPerIssue`,
   `limits.costPerIssueUsd` and `limits.turnsPerRole.session` (defaults 180, 25 and 200).

   When one of the three values is refused by the gate's rules, there is no button but `no run can start: <key> is not usable`.

   **The click.** The button is in a form `method="post" action="/grant"`, with the name `grant` and the value
   `<n> <time of the stop>`. The server checks the request as iteration 147, decision 5, does for `/queue` (`Host`, `Origin`,
   path, length, type, exactly one field), before it reads anything. Then, one request at a time, it reads `ledger.tsv` itself,
   not the copy, and appends one `grant` line, or refuses:

   | Case | Line in the page's results (iteration 147, decision 6) |
   |---|---|
   | granted | `grant: #<n> gets one more run` |
   | a grant is open or in use | `grant: refused: #<n> already has one more run` |
   | another stop, or no longer stopped | `grant: refused: #<n> has gone on since the page was loaded` |
   | the word is not a limit | `grant: refused: #<n> was not stopped by a limit` |
   | the issue is no task in the copy | `grant: refused: #<n> is not an open task` |
   | the record cannot be read or written | `grant: failed: <reason>` |

   After a grant the server runs the local part of a sync, so the page shows it at once. The answer is 303 to `/`. The server
   writes nothing else: no configuration, no label, no status, and it makes no GitHub call.

   **Who** is `git config user.name` of the main checkout, at most 100 characters, else `unknown`. It is a record and no proof:
   the page has no login.

4. **What the page shows** in the column and the marks:
   - an open grant: `granted by <who> at <time>; not started yet`;
   - a grant in use: `runs on a grant by <who> at <time>, since <time>`;
   - otherwise, with an earlier grant, under the button or alone: `last grant: by <who> at <time>, used at <time>`, or
     `not used` when it lapsed;
   - a stop that is no limit has no button. Its mark is `waits for a decision: <text>` for `decision`,
     `waits for a story: <text>` for `story`, and `waits for the maintainer: <text>` for `other`;
   - a stop by a limit has the mark `stopped by its limit: <text>`;
   - the label `blocked` without a recorded stop, as after an update, has no button and the mark
     `stopped: the label blocked is set; the record does not say why, the issue's comments may`.

   The marks `used up: ...` stay. An entry of the queue with an open grant is not shown as skipped for its cost.

5. **The gate with a grant.** With `--issue <n>`:
   - The values, the project's pause and the epic's pause are checked first, as today. A grant changes nothing there.
   - While a grant is open, the cost spent counts as 0 and the minutes are not checked.
   - While a grant is in use, only `run` lines after its `grant-use` count as spent, and the minutes start at the later of
     today's start and the `grant-use`.
   - The limits themselves are those of the configuration, also the turns of a role.
   - On exit 0 the line `gate: grant: #<n> has one more run, granted by <who> at <time>` comes before `gate: spent on ...`,
     which then shows the cost counted.

   The run's own `stop` or `grant-end` line ends the use (decision 2), else the `run` line at the end of a driver step. So
   the cost of a granted run counts for the issue as before, and the next run without a new grant is refused again.

6. **The claim uses the grant up.** When `pick.sh --claim` succeeds and a grant of the issue is open, it appends the
   `grant-use` line and prints, after its line of today:
   `Grant: #<n> runs on one more run, granted by <who> at <time>, after: <text of the stop>.`
   - It then reads the labels and removes `blocked` when it is there. This is the only place where nightmill removes that label;
     a claim without an open grant leaves it, as today. A failure prints
     `The label blocked could not be removed: <the first line of gh's message>.` and the run goes on.
   - When the `grant-use` line cannot be written, the claim stops with exit 7:
     `Stopped: the grant of #<n> could not be recorded as used. The assignment stays.`
   - When no grant is open but one is still in use, that run is over: the claim appends `grant-end` and prints nothing for it. The
     gate's next call then decides without the grant.
   - When no grant is open and the issue is still stopped (decision 1), a run without a grant has begun: the claim appends one
     `stop-end` line and prints nothing for it, with slots and without. So the button goes away when the work goes on, and comes
     back only when that run records a stop by a limit itself. A failed write is a note on standard error and the run goes on.
     An issue that is not stopped gets no such line, so a project without the companion gets none. Only the claim writes it.
   - The skill repeats the `Grant:` line in its final message.

   So a grant is used up at the first change of a run, however the run ends. Only the claim writes `grant-use`. A run stopped
   before that, by the pause, the kill switch, missing results (decision 9) or anything else, leaves it open.

7. **A slot that has stopped.** With an open grant, `resume.sh` does not refuse a slot as at work when the slot has no report
   after the `stop` line but `stopped`, `handed-over` or `done`. This also covers a session the driver's limit ended in the
   middle of a step. A take in progress is refused as today. The exception also holds while the grant is in use, for the second
   call of decision 8: a run that has the slot reports `resumed`, which ends the exception for everyone else.

8. **Where a granted run continues.** At the row `resume.sh` names, as a resumed run does today, with these additions:
   - **Uncommitted files of a `/next`**, after any limit. With a grant as in decision 7, `resume.sh --skill next` does not refuse at
     N7, nor at N8 for a stash entry. It exits 0 with `row N7`, the `branch`, `slot` and `stash` lines and the first line
     `Resuming #<n> at the files of the stopped run: slot <s> (<branch>) has <k> uncommitted <path | paths>.`
     After the claim the session does this in the slot, in this order:
     1. An entry `Tests not yet in a checkpoint of #<n>` is popped, as step 1 of "The checkpoint resume" does.
     2. `tester-files.sh --check`. When it names a changed file, `--restore` with the producer `implementer` and, as the base, the
        commit of `origin/<branch>`, or without one `git merge-base HEAD origin/<git.baseBranch>`. So the interrupted launch is
        undone as by rule 4 of "The tester's files".
     3. When the branch has a commit of its own, the uncommitted tester's files go into the stash
        `Tests not yet in a checkpoint of #<n>`. They are the paths of `tester-files.sh --list`; without a record (exit 3), the
        uncommitted test paths.
     4. All that is still uncommitted goes into the stash `Unfinished work for #<n>`, which the final message names. Nothing is
        deleted.
     5. `resume.sh` is called again, with the same arguments. The tree is clean, so it names N9 or N8, and the run goes on there:
        N9 pops the tester's files and starts at the next criterion; N8, a branch without a commit, starts at the tester, as today.

     A call that fails stops the run with its line. At N1 only step 4 runs, after the claim and before anything else in the slot,
     and it leaves the spec file, whose status line N1 handles. A recorded tester's file that is then missing is not one of
     `<tester files>`. Without slots the checkout must be clean, as today. For `/fix` see decision 9.
   - **An interrupted check fix round.** On red, a granted run of any of the three skills looks at the newest `Check fix round <k> of
     <m>` comment. When it is later than the committer date of the pull request's head, a limit ended round `<k>` before its push.
     The run finishes that round first: it posts no new comment, and the round is not counted again, so the bound of
     `review.maxFixRounds` holds. The round's work is what is committed on the local branch and not on the pull request, in
     `/spec` also the uncommitted spec file.
     - *With such work* the round goes on at its review, on `<the pull request's head>..HEAD` as today, then its paths and its
       push. When the work changed a tester's file (`tester-files.sh --check`), it is first undone with `--restore`, the pull
       request's head as the base, and set aside in the stash `Unfinished work for #<n>`; the round then starts at its producer.
     - *Without it* the round starts at its producer.
     - Everything after that is as today: with a blocking finding the next round runs when the count leaves one, else the
       hand-over, recorded as `other`.
   - **Commits that were not pushed.** In a granted run "Before the watch" does not hand over when the pull request's head is an
     ancestor of the local branch. Any other difference hands over as today. When the checks turn green, or the time runs out,
     such commits stay on the local branch, and the final message says so:
     `<k> <commit | commits> of <branch> <is | are> not on PR #<pr>.`

   **The extra review round and a grant.** They are two things. The extra round stays at most one per pull request, only in the
   session that ran the reviews, on the answer `extra round`. A grant gives time, cost and turns, and no round: a granted run
   proposes no extra round on a pull request it did not review itself, and one that runs the reviews itself (row N9, F3 or F4)
   proposes it as any run does. When a limit ends a session in its extra round, the granted run does not repeat that round. It
   ends with the findings open and records `other`.

9. **`/fix` continues a bug.** `pick.sh --skill fix --issue <n>` takes a bug at In progress or Review only when a grant is open;
   without one it refuses as today. `/fix all` takes Ready bugs only. The first rule of "Stories and bugs" says so too: after
   the stories an agent may finish by number comes
   `, and on a bug at In progress or Review when the maintainer granted it one more run`. The same words go into
   `.claude/CLAUDE.md` and the README. `/fix` then calls
   `resume.sh --skill fix --issue <n> --status <status>`. The branch is the one named `<git.fixPrefix><n>-*`; more than one is
   refused. The first row that fits counts:

   | Row | Found | Then |
   |---|---|---|
   | F1 | an open pull request that closes the bug | Review set when it is not; auto-merge as in step 6 when it is off and the body does not say why; step 7 |
   | F2 | a merged one | refused: nothing is left to do |
   | F3 | a branch with commits | the files set aside (below), then step 5 from the code review, with all its rounds; then steps 6 (a pushed branch: below) and 7 |
   | F4 | no commit, but recorded tester's files | the files set aside (below), then the fixer, with the tester's files; then steps 5 to 7 |
   | F5 | a branch without either | what is uncommitted goes into the stash `Unfinished work for #<n>`; the results file is started (below); then step 4, and on |
   | F6 | no branch | step 3 from the take, then on |

   - A slot that holds the branch is reused, else it is taken; the report is `resumed`. Without slots the session's checkout is
     used: when it is on the bug's branch its files are handled as in a slot, on another branch it must be clean, else
     `resume.sh` refuses.
   - **Uncommitted files at F3 and F4.** An interrupted fixer can leave code, and a tester's file it changed. After the claim and
     the report `resumed`, before any launch, the session does this in the slot, in this order:
     1. `tester-files.sh --check`. When it names a changed file, `--restore` with the producer `fixer` and the commit of `HEAD` as
        the base: the recorded text is written back and no commit is taken back. When that exits 5, a commit changed the file:
        `--restore` once more, with the commit of `origin/<branch>` as the base, or without one
        `git merge-base HEAD origin/<git.baseBranch>`. The commits it takes back are then uncommitted files. A second exit 5 stops
        the run with its line.
     2. Every uncommitted path that `tester-files.sh --list` does not name goes into the stash `Unfinished work for #<n>`
        (`git stash push --include-untracked -m "<message>" -- <paths>`), which the final message names. The tester's files stay
        in the working tree as they are recorded. Without a record (exit 3, as in the fast lane) step 1 is left out and all that is
        uncommitted goes into the stash.
     3. The run goes on at the fixer, as F4 says, when the branch has no commit, a tester's file is uncommitted, or the results file
        has no `fixer-result` entry; in the fast lane the lane's agent takes the fixer's place. Else it goes on at the code
        review, as F3 says.

     So the interrupted launch is done again from the last committed state, and its code is kept in the stash. Only its changes to
     a tester's file are overwritten, as rule 4 of "The tester's files" does today.
   - At F1 all that is uncommitted goes into the same stash, after the claim. An interrupted check fix round is finished as
     decision 8 says.
   - F3 and F4 then call `pr-body.sh --start ... --again`: it keeps the entries of the tester's and the fixer's results and of the
     lane, and drops those of reviews, rounds, disputes, the manual check and the pull request. `resume.sh` refuses F3 and F4
     before the claim when the slot that holds the branch, or without slots the session's checkout, has no results file of the bug
     and the branch, and also when no slot holds it: `#<n> cannot be continued: the results of its stopped run are not there. Nothing was changed.` The grant then stays open.
   - F5 starts the results file as step 3 does, `pr-body.sh --start --dir <slot path> --issue <n> --skill fix` without `--again`, after
     the report `resumed` and the stash and before step 4: no result of the stopped run is used, and a newly taken slot has no
     file. With `review.fastLane` set, the `lane` entry follows at once ("The fast lane", rule 7): the `lane` line of the bug's old
     results file on this branch, read before the `--start`, else the line of the lane decided as in a first run. Step 4 takes
     that lane.
   - F3 follows the lane the results file names. A fast-lane bug without a commit goes to F5.
   - **A branch already pushed.** A limit can end a run between the push and `gh pr create`; a rebased branch could then only be
     pushed by force. So in step 6 of a run continued at one of these rows, after `git fetch origin`, when
     `git -C <slot path> rev-parse -q --verify refs/remotes/origin/<branch>` prints a hash, the session runs
     `git -C <slot path> merge --no-edit origin/<git.baseBranch>` instead of the rebase. Any conflict is **A rebase conflict** with
     `git -C <slot path> merge --abort` as its abort, its other steps and lines unchanged. The push stays as it is, never forced. A
     branch not on `origin` is rebased as today. Without slots the commands run without `-C <slot path>`.
   - In F4 the prompt says that the tester's criteria are not known, as in a resumed `/next`.

   - **A granted `/fix` that died** leaves its grant in use, and a bug has no later run whose claim could end that. So when
     `pick.sh --skill fix --issue <n>` refuses a bug at In progress or Review whose grant is in use, and the `grant-use` and every
     later line of the bug in the record are at least `worktrees.stalledAfterMinutes` (default 30) minutes old, it appends one
     `stop` line with the word of the stop the grant answered and the text `the granted run ended without a report`. After its
     refusal it prints `The granted run of #<n> ended without a report; the page can grant one more.` It exits 5 as today.

   The rows are in the new file `skills/fix/resume.md`, read only on this path.

10. **The driver.** In each round, after the checks before every step and the look at the board, it takes the issue with the
    oldest open grant that is on the board, not Done, not at Backlog and not yet tried in this run. This comes before the queues
    and every pick by priority, because the maintainer asked for it by name.
    - The prompt is `/nightmill:fix <n>` for a bug, `/nightmill:spec <n>` for a story at Ready, Spec or Spec review, and
      `/nightmill:next <n>` for one at Approved, In progress or Review.
    - The kill switch, the time limit, the pause, the issue limit, the clean checkout, the epic's pause and the room check hold
      as for every step. A busy slot that names the issue counts as free for it.
    - `--max-budget-usd` is the full `limits.costPerIssueUsd` and `--max-turns` is `limits.turnsPerRole.session`.
    - The grant is used up only when the session claimed the issue, which wrote the `grant-use` line (decision 6). The driver never
      writes that line. After the step it reads the record:
      - no `grant-use` for the grant: the driver writes neither a `grant-use` nor a `stop` line, however the step ended (the pause,
        missing results, a limit, a crash). The grant stays open and the page goes on showing it as not started;
      - a `grant-use`, no later `stop` or `grant-end` line, and field 7 of the `run` line is `exit <code>`, `no-result` or
        `signal`: the driver appends a `stop` line with the old word and the text `the granted run ended with <field 7>`.
    - Each issue is tried at most once per run. A grant that stayed open, or one for an issue this run has already tried, waits
      for the next run of the driver.
    - It works from `ledger.tsv` alone and needs no Python.

    **The summary** has one more line before "Not run by the driver", only when a step ran on a grant:
    `Runs on a grant: #<n> (granted by <who> at <time>), ...`. The table shows the outcome as for any step.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A task stopped by its cost, time or turn limit shows a button for one more run and what that run may use | Decisions 1 to 3 |
| 2 | The button grants one run for that issue only and changes no limit of the configuration | Decisions 1, 3 and 5 |
| 3 | The granted run is recorded with who granted it and when, and the page and the summary show it | Decisions 1, 3, 4 and 10 |
| 4 | The next run of the issue removes the label blocked, continues from where the work stopped and says it runs on a grant | Decisions 6 to 10 |
| 5 | A grant is used up by one run, whether that run finishes or stops again | Decisions 1, 5, 6 and 10 |
| 6 | A task stopped for another reason, such as a finding that needs a decision or a story trigger, shows no button and names what it waits for | Decisions 2 and 4 |
| 7 | The kill switch and the pause flag still stop a granted run | Decisions 5, 6 and 10 |

## Tests

New cases in existing test files; no new test step.

- Criterion 1, `tests/smoke-companion.sh`:
  - *grant, button*: one task per limit word has the button and the exact text of what the run may use, also with changed
    limits; a refused value of each of the three keys gives its line and no button. A later `step` line, a later `stop-end`
    line in a record with no `take` and no `step` line, and an open grant each take the button away. A new `stop` line by a limit
    after the `stop-end` brings it back.
  - `tests/smoke-pick.sh`, *claim on a stopped issue*, with `worktrees` and without: with no grant, the claim appends exactly one
    `stop-end` line for that issue, prints no line for it and leaves the label `blocked`; a second claim appends none. An issue
    without a `stop` line gets none, and a missing `.slots` stays missing. A record that cannot be written gives a note and
    exit 0. With an open grant only the `grant-use` line is written.
  - `tests/smoke-gate.sh`, *stopped*: with the companion's database, each word writes its exact line and exits 0; a text with a
    tab, a line break and 5000 characters is cleaned and cut to 200; no folder `.slots`; a record that cannot be written gives a
    note and exit 0; an unknown word is a usage error. Without the database, also at a changed `companion.database`: exit 0, no
    output, no new line, and a missing `.slots` stays missing. A database file that is no database counts as there and is not
    changed.
    `tests/smoke-drive-stuck.sh`, *stopped*: a breach by the driver writes its `stop` line with the database and none without.
    *stopped, leftover*: at the driver's start each stuck item gets the label and one comment, and: after a granted run that
    recorded a pause with the word `cost`, no new line, and the issue is still stopped by `cost`; with an open grant, no new line,
    and the grant is still open; with a grant in use and no report, and with a last `run` line `signal` after the `grant-use` and
    no `stop` line, one line with the old word and the exact text; with a granted run that ended well before a later run without
    a grant crashed, and with no grant at all, one line with `other`. Without the database none gets a line.
    `tests/test-limits-docs.sh`: the skills hold the command `gate.sh --issue <n> --stopped <word>` with each word of decision 2,
    and `/next`, `/spec` and `/fix` each hold `gate.sh --issue <n> --finished`.
- Criterion 2, `tests/smoke-companion.sh`, *grant, click*: 303 and exactly one new `grant` line, for that issue. The
  configuration file, every other line of the record and the log of the fake `gh` do not change. The same click twice, and two at
  once, give one line and one refusal. An old stop time, each refusal of the table, and every bad request of iteration 147's list
  sent to `/grant` write nothing.
- Criterion 3:
  - `tests/smoke-companion.sh`, *grant, shown*: open, in use, used and lapsed, with the exact text; after a `grant-end` with no
    `stop` and no `run` line the grant is shown as used and not as running. A `user.name` with `<`,
    a tab and U+202E is shown as text; without a `user.name` it is `unknown`.
  - `tests/smoke-drive-stuck.sh`, *grant, summary*: the exact line after a granted step, and no such line without one.
- Criterion 4:
  - `tests/smoke-pick.sh`, *claim on a grant*: the two lines, the `grant-use` line, the label removed; an issue without the
    label; a failed removal; an unwritable record gives exit 7. A bug at In progress is taken with a grant and refused without.
  - `tests/smoke-resume.sh`, *grant*: a slot that reported `stopped` a minute ago, and one whose session died in `implement`,
    are not refused with a grant and are refused without. *fix*: one case for each row F1 to F6 and for two branches; F3 and F4
    without a results file are refused with the exact line.
    *grant, files*: with an uncommitted tester's file and a code file, N7 refuses without a grant and gives `row N7` and exit 0
    with one, open or in use. After the commands of decision 8 the second call gives N9 with `stash 1`, or N8 on a branch without
    a commit, and both stash entries hold their files. The same with a stash entry left by a launch, and with a tester's file the
    launch changed, uncommitted and committed.
    *grant, files of a fix*: the commands of decision 9 at F4 with an uncommitted code file and a new file: the stash entry holds
    both, and the tester's file stays uncommitted with its recorded text. The same with the tester's file edited and with it
    deleted; at F3 with a code file, where the commits stay; and at F3 with the tester's file changed by a commit, where the
    first `--restore` exits 5, the second takes the commits back, and their code is in the stash entry.
    *grant, pushed fix*: a bug's branch is on `origin` without a pull request and the base has moved: after the merge of decision 9
    the push without force succeeds, and `origin/<branch>` holds the old commits and the base's.
  - `tests/smoke-pr-body.sh`, *again*: `--again` keeps and drops the named entries; with `--skill next` it is a usage error.
    *start, new slot*: in a checkout without a results file `--add` exits 4, and after the plain `--start` of F5 it exits 0; over an
    old file that `--start` leaves none of its entries.
  - `tests/test-resume-calls.sh`, only the commands and what is parsed: `skills/fix/resume.md` holds
    `resume.sh --skill fix --issue <n> --status <status>`, a table row for each row id F1 to F6 that `resume.sh` prints,
    `pr-body.sh --start` with `--again` and without, `merge --no-edit origin/<git.baseBranch>`, and `tester-files.sh` with `--check`, `--restore` and `--list`; `/next` holds the same
    three options of `tester-files.sh`. No test searches the other words of the skills (iteration 73, decision 1).
    The session itself finishes an interrupted check fix round, so no script test can show it; manual step 7 does.
  - `tests/smoke-drive-stuck.sh`, *grant, picked*: the grant's issue comes before a queued one; the prompt for a bug and for a
    story at each status; the budget 25.00 although 25.00 is spent; all slots busy, one of them its own.
- Criterion 5:
  - `tests/smoke-gate.sh`, *grant*: an issue over its cost passes with an open grant and with one in use, and is refused after
    the `run` line, after a `stop` and after a `grant-end`. In use, 180 minutes after the `grant-use` it is refused and one
    minute before it is not. Another issue over its cost is refused all the time.
    *finished*: with a grant in use, `--finished` appends exactly one `grant-end` line, prints nothing and exits 0, and the issue
    over its cost is then refused; a second call, an open grant and no grant write nothing, and a missing `.slots` stays
    missing; a record that cannot be written gives a note and exit 0; with `--stopped` it is a usage error.
  - `tests/smoke-pick.sh`, *claim after a granted run*: a second claim appends `grant-end`, prints no line for it and no `Grant:`
    line. *a granted fix that died*: a bug at Review with its grant in use and its last line 30 minutes
    old is refused, gets one `stop` line with the old word and can be granted again; with a line one minute old it is refused and
    nothing is written.
  - `tests/smoke-drive-stuck.sh`, *grant, used*: a step that finishes, one stopped by the turn limit and one that crashes, each
    after its claim: each uses the grant once, the last two can be granted again, and the driver's next run starts none of them.
    A step that wrote its `grant-end` and then exits with an error gets no `stop` line.
    *grant, not claimed*: a step that ends before its claim by the pause, by missing results, by the turn limit and by a crash:
    no `grant-use` and no `stop` line, the grant is open, the same driver run does not try the issue again, and the next one does.
- Criterion 6, `tests/smoke-companion.sh`, *no button*: `decision`, `story`, `other` (also with the text of open findings and of a
  check hand-over) and a label without a record have their exact mark and no button; a click made up for one is refused.
- Criterion 7:
  - `tests/smoke-gate.sh`, *grant and pause*: `limits.paused` gives exit 1 and the epic's label exit 4, with the grant open and in
    use.
  - `tests/smoke-drive-stuck.sh`, *grant and the switches*: with the kill switch, the pause or the paused epic no step starts and
    the grant stays open.

`bash tests/check.sh` is green. `gh workflow run ci.yml --ref <branch>` is run once before each merge, for bash 3.2 and Git
Bash.

By hand, in a test project with slots and the companion's database (one `companion sync`), and
`claude --plugin-dir <this checkout>`:

1. Set `limits.costPerIssueUsd` to a small amount and let the driver run a story until it stops. The issue is `blocked`, and the
   page shows the button and what the run may use.
2. Click it. The page names the grant. Start the driver: it takes that story first, removes `blocked`, continues on the same
   branch and names the grant in its summary. After it, the page shows the grant as used, and `gate.sh --issue <n>` refuses
   again when the story is not done.
3. Let `/next` end with a blocking finding and its fix rounds used up: the page shows no button and
   `waits for the maintainer: blocking review findings are open on PR #<pr>`.
4. Stop a `/fix` by its time limit while the fixer works, with code uncommitted, grant a run and start `/fix <n>`: the code is in
   the stash entry, the tester's file is in place, and the fixer starts again on the bug's branch.
5. Stop a `/spec` by its time limit, grant a run and start `/spec <n>`: it continues at the writer or the review.
6. Stop a `/next` by its time limit while the implementer works, with a criterion committed and files uncommitted, grant a run and
   start `/next <n>`: the files are in the two stash entries, and it continues at the next criterion.
7. With a check that stays red, stop a `/next` by its time limit after it posted `Check fix round 1 of <m>` and its producer
   committed. Grant a run and start `/next <n>`: it does not hand over before the watch, posts no second `Check fix round 1`
   comment, reviews the commit and pushes it. When the check fix rounds are used up later, the run hands over, `blocked` is set
   and the page shows no button.

Each step belongs to the pull request that delivers it; until the page is there, the `grant` line is written by hand. A
criterion belongs to the pull request after which all its tests can pass; a test of a part that comes earlier is written with
that part.

## Files touched

- `scripts/lib/grant.sh` (new): decision 1.
- `scripts/gate.sh`: decisions 2 and 5. `scripts/pick.sh`: decisions 6 and 9. `scripts/resume.sh`: decisions 7 to 9.
- `scripts/pr-body.sh`: `--again` (decision 9).
- `scripts/drive.sh`: decisions 2 and 10. `scripts/lib/lines.txt`: the new fixed lines of the skills.
- `skills/workflow/parallel.md` (the stop record, the grant), `findings.md`, `ci.md` and `picking.md`: decisions 2, 6, 8 and
  9. In `parallel.md` ("A breach") and `ci.md` (the hand-over) the sentence that a `blocked` label "is not removed" gets the
  exception of decision 6. In `ci.md` ("A rebase conflict") and `parallel.md` (the rebase before the pull request) the merge of a
  branch already pushed also names the granted `/fix` (decision 9).
- `skills/workflow/stories-and-bugs.md`, the first rule, and `.claude/CLAUDE.md`, "Development process": the bug of decision 9.
  Both change in the pull request in which `pick.sh` takes such a bug. A path under `.claude/` withholds auto-merge, so the
  maintainer merges that pull request.
- `skills/shared/extra-round.md`, `skills/spec/extra-round.md`: the stop record of the round (decision 2).
- `skills/next/SKILL.md`, `skills/next/resume.md`, `skills/spec/SKILL.md`, `skills/spec/resume.md`, `skills/fix/SKILL.md`,
  `skills/fix/batch.md`, `skills/fix/resume.md` (new): the calls and the rows.
- `companion/tasks.py`, `companion/page.py`, `companion/serve.py`, `companion/grant.py` (new, the append): decisions 3 and 4.
- `README.md`: "The optional companion", "The driver", "Limits and the kill switch", "The summary", the kinds of line in the
  record, and the rows of the scripts that change. Also the sentence on which issues an agent starts work on (decision 9), and
  the two on who removes `blocked`, under "Leftovers" and "A breach" (decision 6).
- The test files named above, with their fixtures.
- `CHANGELOG.md`, under `Unreleased`, one bullet that grows with each pull request and ends as:
  `- Iteration 148 (#528): a task stopped by its cost, time or turn limit can get one more run: the companion's page has a button for it that says what the run may use. A click records one grant for that issue, with who and when, and changes no limit. The next run of the issue, by hand or by the driver, which takes granted issues first, removes the label blocked, continues the work and uses the grant up, however it ends. /fix can now continue a stopped bug on a grant. In a project with the companion every stop is recorded with its reason, and a task that waits for a decision, a story or the maintainer shows that instead of a button. The pause and the kill switch still hold.`

## Pull requests

1. The stop record, the gate and the claim with a grant, and the driver that takes granted issues first and names them in its summary (criteria 5, 7)
2. The granted run of /next, /spec and /fix continues from where the work stopped (criteria 4)
3. The button and the grants on the companion's page (criteria 1, 2, 3, 6)

## Risks

- **An agent could grant itself a run.** Whoever can run programs on this machine can send the form or append the line, as with
  the queue (iteration 147, decision 9). No skill or script writes a `grant` line, each grant shows on the page, and one gives
  one run. The guard does not look for it.
- **A skill forgets to record a stop.** Then there is no button, and a task with the label `blocked` says that the reason is not
  known. The driver's own stops do not depend on a skill.
- **A granted run that keeps failing before its claim** is tried again, once in each later run of the driver, and costs a step each
  time. The maintainer accepted that (comment on #528, 2026-12-28): a pause or missing results then never waste a grant.
- **A session by hand that dies** in a granted run records nothing: the page shows the grant in use until the next run of the
  issue or, for a stuck item, the next start of the driver. That run gets no second use. A story then continues within the
  limits, or the gate refuses and records the stop; for a bug `/fix <n>` refuses and records it (decision 9); for a stuck item
  the driver does (decision 2, "A leftover"). Each brings the button back.
- **A grant that cannot help.** A limit can end a session in its extra round. The task has a button, but the granted run ends with
  the findings open (decision 8). One click is lost, and the page then says what the task waits for.
- **The results of a stopped `/fix` are gone**, because its worktree was removed or the run was on another machine. Then the
  granted run is refused before the claim and says so. The grant stays open, and the maintainer works on the branch by hand.
- **Two runs started in the same second** could both use a grant. The slot stops the second at its take or its resume.
- **Granted cost adds up.** Each click can cost `limits.costPerIssueUsd` once more. The page shows the whole sum.
- **`user.name` goes into the summary comment**, which others can read. It is the name the commits already show.
- Iterations 146 and 147 change `scripts/drive.sh`, `companion/` and the same tests. Whichever comes second rebases.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #528, 2026-12-28).

## Size estimate

L: about 1310 lines: 290 in the scripts, 200 in `companion/`, 190 in the skills, 570 in the tests, 60 in the README and the other
files. By pull request about 560, 460 and 290.

## Not done

- No limit is raised, no two grants for one issue at once, and nothing with an open blocking finding is merged (the issue's own
  limits).
- No command and no question in a session grants a run; only the page does. No grant can be taken back.
- No button for a task stopped by its fix rounds or check rounds, and no granted round (#712).
- No button for a run without a grant that crashed or that nobody answered: the issue's context names it, its criteria do not.
- No button for a stop from before this version, or from before the companion's database existed: neither has a record.
- A pull request that waits only for its manual check, or for a merge under `.claude/`, is not a stopped task and gets no mark.
- The driver does not run an issue twice in one run, also not when a grant is given meanwhile.
- `/nightmill:status`, the dashboard, the pane and the timeline of `history.sh --html` do not show stops or grants.
- The kill switch still acts between steps only; it does not end a running granted step.

## Left

- **A grant and the extra round.** The issue asks how they go together. This spec keeps them apart: a grant never gives a round,
  so the extra round stays at most one per pull request (decision 8). A round past the limits is a matter for #712.
- **The driver takes granted issues first.** The issue says only "the next run". Without this the maintainer would click and then
  still have to type a command. If a click should only allow the run, the driver's part of the first pull request shrinks to its
  summary line.
- **The order.** The issue depends on #525, which is delivered. The form's checks and the page's results are those of #527. If
  #527 is not merged before the third pull request, that one brings them; merging #527 first is simpler.
