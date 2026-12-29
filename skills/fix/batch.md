## Batch mode: `/fix all`

Fixes every Ready bug without asking the maintainer anything, several at the same time, one per slot, as far as the
free slots, the live agent limit and the room on the machine allow, and ends only when every Ready bug has a pull
request, was skipped with a reason, or is listed as not started. Steps 1 to 6 are the same for each bug, with these
differences (step 7 does not run: `/fix all` watches no pull request):

- **One results file per bug.** Each bug's results file ("The results file") is in its own slot: every `pr-body.sh`
  call of a bug names that bug's slot as `--dir` and its issue, and step 6 builds one body per bug from its own file.

- **It proposes no extra round.** It asks nothing, so it proposes no extra round (**When the rounds are used up** in
  the `workflow` skill). The final table's `PR` cell of a pull request whose last review has a blocking finding names
  the case instead of `auto-merge off: <why>` (the columns and their order do not change):
  `line.sh fix.table-cell-fixable pr=<pr>` or
  `line.sh fix.table-cell-decision pr=<pr> file=<file> line=<line> reason=<the reason>`
  (several joined by `; `).

- **In parallel, one slot per bug.** The session holds four lists: **waiting** (in order), **in flight** (bug, slot,
  next step), **ended** (pull request, skipped, stopped) and **not started**. It runs one pass of the loop below at the
  start and again after every event: an agent of the run returned, a bug's session step ended, a slot was freed, a
  take failed. One pass:
  1. **In flight first.** For each bug in flight whose next step is a launch (tester, fixer, code review, a dispute or
     fix round), in the order the bugs started, launch it by the bug's own rules: count the agents (the live limit),
     then the room, then the step report (the step call, which is also the gate of that launch). A launch that the count does not allow waits for the next event.
  2. **Then new starts**, while all of these hold: the gate allows a start (below); the number of agents running is
     below the live agent limit; the run limit is not reached; and the last take of this run did not fail with
     `all <k> slots are busy` since the last event that could free a slot (a slot of this run freed, or a bug of this
     run ended).
  3. **A start**, for the first waiting bug that overlaps no bug in flight (see "Overlapping bugs wait"): read it
     (`gh issue view N --json number,title,labels,body`) and record its named files; step 2 (is it a bug?): a story is
     skipped as `needs a story`, with no status change and no slot, and the start goes on with the next waiting bug;
     then **The claim** (rule 5 of **Picking an issue** in the `workflow` skill, `<expected>` Ready), the claim call
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --claim --issue <n> --expected "<board.statuses.ready>"`: a bug
     assigned to another login (exit 5, its step 1) is skipped as `assigned to <logins>`, one that fails its step 2, 3
     or 4 (exit 7 or 2) as `claim failed: <the last line without "Stopped: ">`, with no status, no slot and the
     take-back of its step 4 when it applies; it does not count toward the run limit, and the start goes on with the
     next waiting bug. Check the room for the take (the take's warm-up is a slot build), then take with the form of step 3,
     `--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug` (see "One take at a time"). On
     `Slot <n> is yours` (its `Behind: ` line, if any, passed on to that bug's roles as **A take behind the base** in
     **Parallel work** says): **the claim comment**, then set In progress and read it back and report
     `slot-taken` with one step call,
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> --slot <s> --skill fix --role session --step slot-taken --status "<board.statuses.inProgress>"`,
     and go on with "The tester" (count, room, launch). On `all <k> slots are busy`: the bug stays first
     in waiting, and no start is tried until an event that could free a slot. On any other failure of the take, the
     run stops (see "The whole run stops"). Then try the next start, from 2.
  4. **The board again** (see "Order, the run limit and new Ready bugs").
  5. **Waiting.** When nothing can be launched or started, wait for the next agent of the run to return, and say once
     what you wait for (for example `waiting for a slot: #<n> and #<m> are in flight`).
  6. **The end.** The run ends when waiting is empty after the last board read and nothing is in flight. It also ends
     when nothing of this run is in flight but bugs are still waiting: then the last take failed, and no slot can free
     in this run. Those bugs are listed as not started, with
     `no slot frees in this run: <each busy slot and what holds it, from slot --status>`. A bug listed as not started
     whose assignment this run's claim added (its claim line said `assigned now`) has it removed (`gh issue edit <n> --remove-assignee @me`),
     so that a bug nobody works on shows no assignee. A busy slot therefore never
     ends the run while a bug of this run is still in flight; it ends the run only when nothing this run does can free
     one.

  Agents go out without waiting on each other. Launch each agent as a background agent where the Agent tool runs
  agents in the background and says when one ends; otherwise put the launches that are due at the same moment into one
  message, so they run at the same time. The session's own work for a bug (the board, the slot commands, the tester's
  files checks, the manual check, the pull request) is done for one bug at a time, between events.

  **The gate.** Every new start passes one gate first (2 above). It holds the run limit, the count, the room and
  **The pause and the limits** of the `workflow` skill (the pause flag and the limits): the gate script runs before each start (with `--issue` of the
  bug) and at every other point that paragraph names. Its first call (without `--issue`, at the start of the run)
  sets the run limit: the smallest of `parallel.fixAllMaxBugs` (when not 0) and `<k>` of its
  `gate: issues per run: <k>` line; the reason stays `run limit of <k> reached`, and a bug skipped as `needs a story`
  still does not count. Exit 1 (the project is paused) or 2 (cannot check) stops the whole run (see "The whole run
  stops"): no new start, no further step of any bug, agents already running are waited for. A step call of a bug (**The step call** in **Parallel work**): its 1 and 2 stop the whole run as above, its 3 is the
  breach below, and its 4, 5 and 6 end that bug only, listed as `stopped` with the line's reason. Exit 4 (the bug's epic is
  paused) ends that bug only: not yet started, it is listed as `not started` with
  `paused: epic #<e> has the label paused`; in flight, it stops where it is and is listed as `stopped` with that
  reason. Exit 3 (a limit is breached) is the breach for that bug (comment, label `blocked`, no status), a skip with
  its slot held; the run goes on with the other bugs.
- **One producer at a time per bug.** A bug keeps its own order: its tester has returned before its fixer is launched,
  and it never runs two of its agents at once. Each launch is counted (the live agent limit), the room is checked and
  the step is reported, as "The tester", "The fixer" and "The code review" say; bugs in flight run their agents beside
  each other within the agent limit.
- **Order, the run limit and new Ready bugs.** Waiting holds all `labels.bug` items with status Ready, by
  `board.priorities` (highest first; no priority ranks last), then by issue number, lowest first; no ties to ask about:
  the lines of `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --skill fix --all` (`#<n> "<title>": <status>, <priority>`,
  in that order; exit 5 `No bug is Ready.` or `No <status> bug can start: ...`), run at the start. A bug that waits for
  another issue (**Dependencies** in **Picking an issue**) is not among them: the call names it on standard error,
  `Not started: #<n> waits for ...`, and each later call may bring it in. Before each start, and once more when waiting is empty,
  run it again: every `labels.bug` issue at Ready that this run has not seen yet joins waiting in its place in the order. Each issue is
  processed at most once per run: a bug skipped as `needs a story` stays Ready and is not taken again. The run limit is
  `parallel.fixAllMaxBugs`, read from the configuration once at the start of the run: the most bugs one run starts; 0,
  absent or `null` is no limit. It is used when it is a JSON number written as a whole number from 0 without sign,
  fraction or exponent; any other value (`-1`, `2.5`, `"3"`, `true`) stops the run before anything is started with
  `line.sh fix.fix-all-max-bugs value=<the value as JSON>`
  A limit that cannot be read is never taken as no limit. A bug counts when its take succeeds (or, without slots, when
  its step 3 begins); a bug skipped as `needs a story` before a take does not count. With the limit reached no new
  start happens: bugs in flight finish, and every bug still waiting (also one that became Ready later) is listed as not
  started with `run limit of <k> reached`. The bugs the last call named as waiting for other issues are listed as
  `not started` too, with that text after `#<n> ` as the reason.
- **One take at a time.** The session runs one take at a time: a take (`slot.sh --take`) only as a
  foreground shell call, never in the background and never in the same message as another take or an abandon, and the
  next slot command only after the previous one has exited. So two starts of this run never get the same slot.
- **Overlapping bugs wait.** Before a bug starts, record its **named files**: each token of the issue's title or body
  that, with surrounding backticks, quotes, brackets, a trailing `:` `,` `.` `)` and a leading `./` removed, equals a
  path listed by `git ls-tree -r --name-only origin/<git.baseBranch>`. Two bugs overlap when their named files share a
  path; when each names a file inside the same entry of `parallel.hotFiles` (an entry is a file or a directory; a path
  is inside a directory entry when it starts with the entry followed by `/`); or when, by their named files and
  titles, they are a pair `parallel.doNotPair` describes (a judgement, stated in the final table's reason when it
  delays a bug). A bug that overlaps a bug started earlier in this run that is still in flight does not start: it waits
  until that bug has its pull request open or has ended, and bugs after it in the order may start before it. No guess
  is made about files beyond those the issue names. Each bug has a branch of its own from up-to-date
  `origin/<git.baseBranch>`, not on top of the previous fix, and nothing waits for a merge. If a bug's PR changes a
  file an earlier PR of this run changed, say so in its PR as a comment, not in the body (the session types no line of
  the body, step 6): right after `gh pr create`,
  `gh pr comment <pr> --body "<the line>"`, the line of `line.sh fix.overlap-comment n=<N>`.
- **Freeing the slot once the PR is open.** Right after step 6 (PR open, status Review read back, auto-merge decided)
  and its `done` report, free the bug's slot only when all of these hold, checked in this order:
  1. no agent of this bug is running (every Agent call of the bug has returned);
  2. `git -C <slot> status --porcelain --untracked-files=all` prints nothing;
  3. `git -C <slot> symbolic-ref --short HEAD` prints the bug's branch;
  4. `git -C <slot> rev-parse HEAD` equals what `gh pr view <pr> --json headRefOid --jq .headRefOid` prints (the
     branch's last commit is the head of the open PR, so it is pushed).

  Then run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --abandon <n>` and expect exit 0 and the line `Slot <n> is free`; the
  local branch is kept, and its commits are on the open PR. When any check fails, or the abandon exits non-zero, the
  slot is **held**: change nothing, the slot keeps its marker and its files, and the final table names the check that
  failed. A bug that ends without a PR (skipped, or stopped in flight) never has its slot freed, whether its tree is
  dirty (uncommitted tester files, a round's work) or clean (local commits, not pushed), so `/status` keeps showing it
  with the step `stopped` for the maintainer. A bug stopped by a rebase conflict holds its slot. Only a slot this run freed is reused by it, through the next take; a slot
  held by this run is never reused in this run. Nothing more is reported to a freed slot: its number may already
  belong to the next bug.
- **A bug that cannot be done is skipped, not stopped on.** Skip it when step 2 says it is a story (report
  "needs a story", no status change), when the tester cannot reproduce it
  (`Stopped: the tester could not reproduce bug #`), when the check is still red after three honest attempts, or
  when the fix grows into one of `escalation.storyTriggers`. Commit what exists to the local branch (do not push).
  For a bug skipped at the tester, commit nothing: the tester's files stay uncommitted in the bug's slot; in a single
  checkout without slots set them aside with
  `git stash push --include-untracked -m "Tester files for #<issue>: <title>" -- <tester files>` before switching
  back to the base branch. The stops `line.sh shared.producer-changed-tests producer=fixer paths=<paths>` and
  `line.sh shared.producer-dispute-open producer=fixer disputes=<disputes>` are skips of that bug too,
  like a `failed` fixer, and "Commit what exists" does not apply to them: the round's work stays uncommitted in the
  bug's slot, so the red disputed test is never committed; in a single checkout without slots set those files aside
  with `git stash push --include-untracked -m "Tester files for #<issue>: <title>" -- <the paths>` before switching
  back to the base branch. Leave the status as it is (never set Ready), and say why in the report.
  A `failed` fixer, each `Stopped:` line of "The tester" except a model or an effort that cannot be used, a code review that
  could not be had, and a prompt call that stops (**Prompt files**: its line, or the line of `workflow.prompt-could-not-run`)
  are skips of that bug too; nothing is launched for it. A skip ends that bug only, and the run goes on: its slot stays held (see
  "Freeing the slot once the PR is open"), and the session records the stop ("The end of the run"; `undone-round` for `shared.producer-changed-tests`) and reports `stopped` to it.
- **The whole run stops** if the working tree is dirty at the start, `git` or `gh` fails on authentication
  or network, or the check is red on a clean base branch (that is not a bug fix: report it). It also stops on a model
  or an effort that cannot be used (any role; every later bug would fail the same way), a wait for room that runs out, an unusable
  `parallel.fixAllMaxBugs`, and a take that fails other than with `all <k> slots are busy`. After a stop no new bug
  starts and no agent is launched; every agent already running is waited for, and its result is read and checked by
  that bug's rules; a bug whose next step needs no agent, no manual check and no room (only opening the PR after its
  last review) opens its PR and is freed as above; every other bug in flight stays where it is (status In progress,
  slot taken, files as they are) and reports `stopped`. Then print one line, the stop's own text followed by the two
  lists (`<step>` is the bug's last reported step), and then the final table:

  `<the Stopped: line of the cause> Not started: #<n>, #<n> | none. Stopped in flight: #<n> at <step>, #<n> at <step> | none.`
- **Never** merge any other way than with `git.mergeFlags` on a complete fix, push to the base branch,
  close an issue by hand (the PR's `Fixes #N` does), or edit an issue's title or body. Never set Ready or Approved.
- **The run notes.** They are read once, at the start of the run ("The run notes" in SKILL.md), not per bug. After every
  agent of the run has returned and before the final table, make one call for each bug whose claim succeeded and that
  taught something, with that bug's number, by the rules there:

  ```
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/notes.sh" --add --issue <n> <<'NIGHTMILL_NOTES_EOF'
  <one text per line>
  NIGHTMILL_NOTES_EOF
  ```

  The end marker is typed at the start of its line. The `added` lines, and for `full` the texts that were not added, go
  above the table.
- **End with a table:** after the `Stopped:` line when there is one, and after every agent of the run has returned,
  one table and one count line:

  ```
  | Bug | Result | PR | Slot | Cause or reason | Verified |
  |---|---|---|---|---|---|
  | #<n> <title> | pull request | #<pr>, auto-merge on | <s> freed | <the fixer's Cause line> | check green; manual check done |
  | #<n> <title> | pull request | #<pr>, auto-merge off: <why> | <s> held: <the check of decision 2 that failed> | <Cause> | <...> |
  | #<n> <title> | pull request | <the line of line.sh fix.table-cell-fixable pr=<pr>> | <s> freed | <Cause> | <...> |
  | #<n> <title> | pull request | <the line of line.sh fix.table-cell-decision pr=<pr> file=<file> line=<line> reason=<the reason>> | <s> freed | <Cause> | <...> |
  | #<n> <title> | skipped | - | <s> held: uncommitted files | not reproduced: <the reason> | - |
  | #<n> <title> | skipped | - | <s> held: local commits, not pushed | <why it was skipped> | <...> |
  | #<n> <title> | skipped | - | - | needs a story | - |
  | #<n> <title> | skipped | - | - | assigned to <logins> | - |
  | #<n> <title> | skipped | - | - | claim failed: <the stop line without "Stopped: "> | - |
  | #<n> <title> | stopped | - | <s> held | stopped at <step> | - |
  | #<n> <title> | stopped | #<pr>, draft, auto-merge off: rebase conflict | <s> held | rebase conflict in <files> | <...> |
  | #<n> <title> | not started | - | - | run limit of <k> reached / the run stopped / no slot frees in this run: <...> / waits for #<a> (<status>) | - |

  <a> with a pull request, <b> skipped, <c> stopped, <d> not started; local branches kept by freed slots: <branches | none>.
  ```

  After the table and the count line, the final message ends with one verdict line per bug that launched its tester
  or its fast lane's agent, in the table's row order, by the rules of "The verdict" (each bug's pull request body has
  its own line):
  `#<n> Verdict: reproduced <yes | no>, fixed <verified | partial | failed>`: `#<n> ` followed by that bug's line as
  `verdict.sh --verdict` printed it, unchanged. The table's columns do not change.

  `<title>` is without a leading `[Bug] `. A bug stopped by a rebase conflict has `-` in the PR column for every tail
  but `draft`, and counts under `<c> stopped`. "The check of decision 2" is the check of "Freeing the slot once the PR is
  open" that failed. The rows are the started bugs in the order they started, then the skipped `needs a story`,
`assigned to` and `claim failed` bugs
  and the not-started bugs in the order of waiting. Verified is `check <green | red>`, then `manual check done`,
  `manual check not done: <why>` or `manual check not needed`; with `review.fastLane` set, the cell of a bug that
  stayed in the fast lane begins with `fast lane, no code review; `, and one that left it begins with
  `left the fast lane: <reason>; ` ("The fast lane", rule 7). A bug delayed by an overlap adds
  `; waited for #<n> (overlap: <the shared path, the hot file entry, or doNotPair>)` to its Cause or reason.

**Without `worktrees`** (one checkout, no slots) nothing runs in parallel: one bug at a time, as before, each on its
own branch from up-to-date `origin/<git.baseBranch>`. After a bug's PR is open, switch back to the base branch,
`git pull --ff-only`, and start the next. The order, the run limit, the board read, the gate, the stops and the table
are the same.

