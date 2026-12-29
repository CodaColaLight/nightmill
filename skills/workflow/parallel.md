## Parallel work

- One task per slot. Slots are permanent worktrees with warm build output; take one with the slot
  script (`--take <branch>`), free it after the merge (`--release N`), or, in `/fix all` and in `/spec`,
  once its pull request is open and its branch pushed or its run stopped (`--abandon N`; see those skills), list them (`--status`). The
  script is at `${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh`. A skill
  that works in a slot reports each step with `--report <step>` (the steps, and the criterion and the round some of them
  name, are in `/next`, `/fix` and `/spec`), and `/status` shows the slot `running` while the last report is at most `worktrees.stalledAfterMinutes`
  old, `stalled` after that (also a slot that waits for its merge after its last step, `done`), `unknown` without a
  report.
- **A take behind the base** (iteration 95). When a take's output has a line that starts with `Behind: ` after
  `Slot <n> is yours` (a reused local branch more than 20 commits behind the take's base ref), the session prints that
  line unchanged in its own output right after the take, and passes it as the `behind` value of every prompt call
  (`none` without one; **Prompt files** in the skill) for every role it launches in that slot for the rest of the run
  (tester, implementer, fixer, spec writer, the reviewers, a check fix round's producer); the template puts it, as a
  line of its own, directly after the paragraph that names the slot path. A later take of the run replaces it
  with that take's line, or with none. The session does not rebase, reset or otherwise act on it; the rebase (or the
  merge, `/next` step 5) before the pull request is unchanged. A slot reused without a take prints no line and passes none.
- In a slot every git command is `git -C <absolute slot path> ...`; `/init`'s **Run permissions** covers exactly the
  forms the skills write.
- At most the agent limit agents (subagents, slot builds, your own builds) at the same time. The limit is the live
  value set during the session, else `parallel.maxAgents`. Read it at every decision to start an agent, never once per
  session: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --capacity --porcelain` (the line `agents`, second field). When the
  command fails, use `parallel.maxAgents` of the configuration and say so. Before launching one, count the running
  ones; queue or do the work inline otherwise. A lowered limit stops no running agent: wait until fewer run than it
  says. The slot count is changed the same way (`--capacity --slot-count N`); a raised count
  is used by the next take.
- **Room on the machine.** When the count allows a start (a subagent, a slot build such as a take's warm-up, your own
  build), check right before it that the machine has room, after the count and before the step report of that launch
  (only a `dispute-<k>` step is reported before its count):
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/room.sh"`. Exit 0: start; say a
  `not checked: unavailable` line once per run. Exit 1: say its `room: waiting` line, then run it again at once with
  the value of its `room: call again with` line (`--since <n>`; the script has paused), until another
  exit code; then count again before the start. Exit 3: start nothing and print
  `line.sh workflow.no-room what=<role, slot, manual check or check> w=<w> details=<the details of its gave-up line>`
  The check itself commits, pushes, reverts, stops or releases nothing, and the board status stays. In `/next` and
  `/fix` the slot (taken or not), the branch and the files stay as they are; `/spec` does its clean-up of "The spec
  writer" step 5 (in a slot it frees the slot), as for its other `Stopped:` lines. Exit 2, or a script that cannot run: say once per run
  `line.sh workflow.room-check-failed error=<its standard error on one line>` and start.
  A `room: leftover process` line names a process an earlier run left behind (`scripts/strays.sh`): say it before
  that start, once per run for each process id, and go on; never stop it on your own: the maintainer decides,
  and a stop is a separate step, only when the maintainer asks for it by process id and confirms that id before it runs.
  The `room: leftover processes not checked` line is said once per run, like the other `not checked` lines.
  The check never changes the agent limit, stops an agent or releases a slot; `parallel.roomCheck` false turns it off.
- Not two tasks over the same files; `parallel.hotFiles` stay with one task. Never pair
  `parallel.doNotPair`. Rebase on the base branch before the PR, or merge it into a branch already pushed (`/next`
  step 5, and step 6 of a `/fix` that continues a bug on a grant). A conflict: **A rebase conflict** in **CI and
  merging**.
- Prefer a fresh agent with a short, specific prompt over a fork. Give a role's agent the model and the effort that
  **Agent roles and models** gives it.
- Do not launch agents just to wait on a dependency; the pick leaves an issue out until its dependencies are Done
  (**Dependencies** in **Picking an issue**).

**The pause and the limits** (#165). The pause flag and the limits of every run are checked by the gate,
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh" [--issue <n> | --started <seconds>] [--slot <s>] [--role <role> [--turns <t>] [--model <model> [--tokens <n>] [--ms <d>]]]`
(`scripts/gate.sh`). It reads `limits` only from the base branch's configuration (a branch cannot
unpause or raise the limits of its own run), the label `paused` on the issue's epic (an
answer at most `limits.epicCacheSeconds` old, kept in `<root>/.slots/cache/`), and the driver's run lines in the slots'
record; it changes nothing on GitHub and writes only the launch's line in the slots' record (#534) and that answer (#446). `/next`, `/fix`, `/spec`, `/check`, `/story`, `/nightmill:bug`, `/nightmill:triage`, `/control` and `/retro` run it before every
step, that is exactly:

1. at the start of the run, before the first change (before the picking line), without `--issue`;
2. once the issue is known (`/spec`, `/next`, `/fix`; each bug of `/fix all`), right after the picking line and before
   the first change, with `--issue <n>`;
3. at every point where **Room on the machine** says to check the room, whether or not `parallel.roomCheck` is on, with
   `--issue` and, once a slot is taken, `--slot`: for the launch of a role and the manual check right after that check,
   in the step call that reports it (**The step call** below; a `dispute-<k>` step's call comes before its count, as its
   report did); for a take and the session's own check right before that check, as `gate.sh`;
4. right after every launch of a role returns, with `--role <role> --turns <t> --model <model> --tokens <n> --ms <d>`
   added: `<t>` the `tool_uses`, `<n>` the `total_tokens` and `<d>` the `duration_ms` of the Agent result's usage, and
   `<model>` the model passed in the Agent call (**Which model**); the gate records the launch with them. A value the
   result does not name is left out with its flag. When the result names no `tool_uses`, the gate still runs, without
   `--turns` (the launch is still recorded; the turns check is not made), and the skill says once per run
   `line.sh workflow.turns-not-reported`;
5. before every push, before every pull request is opened, and before every watch call of **Watching the checks**;
   where the session reports a step there (`pull-request`), the gate is that report's step call; for a watch call the
   step call is made by `scripts/watch-checks.sh` itself, first (**The watch call** in **CI and merging**), and the
   session makes none;
6. in `/check`, before each run of the check (at most three, unchanged); in `/story`, before step 4 (create); in `/nightmill:bug`, before it creates the issue (step 8); in `/nightmill:triage`, before each comment; in
   `/control`, before the pass; in /retro, before each issue is created (inside retro.sh --file);
7. at every status change of `/spec`, `/next` and `/fix`, in the step call that sets it.

`/status`, `/models` and `/init` do not run it. What the skill does with the exit code:

- **0** (go): go on. `/fix all` takes `<k>` of the `gate: issues per run: <k>` line of its first gate call as part of
  its run limit: the smallest of `parallel.fixAllMaxBugs` (when not 0) and `<k>`.
- **1** (the project is paused): stop the run with `line.sh workflow.paused-stop reason=<the gate's reason>`
  No label, no comment, no status; the slot, branch and files stay as they are and the slot reports `stopped`. In
  `/fix all` it stops the whole run: no new start, no further step of any bug; agents already running are waited for
  and their results checked by that bug's rules.
- **4** (the issue's epic is paused): as 1 for `/spec`, `/next` and `/fix <n>`; in `/fix all` it ends that bug only:
  a bug not yet started is listed as `not started` with the reason `paused: epic #<e> has the label paused`, a bug in
  flight stops where it is and is listed as `stopped` with that reason. The run goes on.
- **2** (cannot check): as 1, with
  `line.sh workflow.gate-cannot-check-reason reason=<the reason>` A gate that
  cannot run (a missing script, a shell error) is the same: a pause that cannot be read is never taken as no pause.
- **3** (a limit is breached): the breach below for that issue. `/spec`, `/next` and `/fix <n>` then end the run; in
  `/fix all` it ends that bug only (a skip, with its slot held), and the run goes on.

**A breach** of issue `<n>` with the gate's reason `<reason>` (its line without `gate: limit: `), in this order:

1. One comment, `gh issue comment <n> --body-file <file>`, unless a comment of the agent's login
   (`gh api user --jq .login`) among the issue's comments (`gh issue view <n> --json comments`) already starts with
   `Stopped by a limit: ` and names the same config key:
   `line.sh workflow.limit-comment reason=<reason> status=<status> work=<slot | branch | none>`
   (with `s=<s>` and `branch=<branch>` for `slot`, `branch=<branch>` for `branch`)
2. The label: `gh issue edit <n> --add-label blocked`; on failure print
   `line.sh workflow.label-not-added message=<the first line of gh's message>` and go on.
3. Stop: print `line.sh workflow.limit-stop reason=<reason>`, report `stopped` to the slot when the run has one, and
   end the issue's work as above.

No status is set or added: the item stays at Spec, In progress or Review, the slot stays taken with its files, and
nothing is reverted, pushed or deleted. A `blocked` label already on the issue does not stop a run and is not removed,
except by the claim of a run the maintainer granted (**The stop record and the grant** below).
The issue limit, `unattended.maxMinutes`, the kill switch and a pause breach no issue and label nothing.

What each limit counts: `limits.minutesPerIssue` the working minutes from the later of the slot's take and the
driver's step start (`NIGHTMILL_RUN_STARTED`): the time after the slot reports `stopped`, `handed-over` or `done` until
its next ledger line does not count, so a stopped or paused slot uses none of it; `limits.costPerIssueUsd` the cost of the driver's headless runs of the
issue, from the ledger; `limits.turnsPerRole.<role>` the tool uses of one launch (checked after it returns), and for
`session` the driver's `--max-turns` per issue; `limits.issuesPerRun` the issues one `/fix all` run or one driver run
starts (in a driver step, `NIGHTMILL_ISSUES_LEFT` lowers it to what the driver run has left). A run on no issue
(`/retro`, `/nightmill:triage`) passes `--started <seconds>` (its start, seconds since 1970) instead of `--issue`, and
`limits.minutesPerIssue` then counts the whole minutes since that start; its exit 3 has no issue to comment on or
label, so `/retro` only stops with `line.sh workflow.limit-stop-filed reason=<reason>`
`/nightmill:triage` stops with `line.sh workflow.limit-stop-commented reason=<reason>`

**The stop record and the grant** (#528). A run of `/spec`, `/next` or `/fix` that stops after its claim records why, by
hand and under the driver, right before its report `stopped`, `handed-over` or `done`, without slots before its final
message; `/fix all` does it for each bug:

```sh
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh" --issue <n> --stopped <word> [--slot <s>] <<'NIGHTMILL_STOP_EOF'
<the reason, one line>
NIGHTMILL_STOP_EOF
```

The first row that fits counts, but for a run whose claim printed a `Round:` line: there the table of **The granted round** in
**Findings and fix rounds** comes first.

| `<word>` | When | The reason |
|---|---|---|
| `cost`, `minutes`, `turns` | **A breach** of `limits.costPerIssueUsd`, `limits.minutesPerIssue` or `limits.turnsPerRole.<role>`, also with findings open | the gate's reason |
| `story` | `/fix` finds that the bug needs a story | the story trigger or the choice |
| `other` | an extra review round that did not finish | its line |
| `undone-round` | the stop `shared.producer-changed-tests`: no pull request yet, the last round was undone and no fix round is left | that line |
| `check-rounds` | the hand-over of a red check with the reason `the rounds are used up` or `the fix of round <k> has blocking review findings: ...` | `check fix rounds used up: <name> is red on PR #<pr>` |
| `check-rounds` | the hand-over before the watch, when no check fix round is left and only commits that were not pushed keep the run from its watch (**What the hand-over records** in **Watching the checks**) | `check fix rounds used up: <k> <commit \| commits> of <branch> <is \| are> not on PR #<pr>` |
| `decision` | the run ends in the decision case of **When the rounds are used up**, or with a blocking finding open on its pull request of which one needs a decision | the findings that need a decision and why |
| `fix-rounds` | the run ends with blocking findings open on its pull request and each is fixable (**What a run with open findings records** in **Findings and fix rounds**) | `fix rounds used up: <b> blocking <finding is \| findings are> open on PR #<pr>` |
| `other` | every other stop: a `Stopped:` line, also `shared.producer-dispute-open`, any other hand-over, a rebase conflict | that line |

It makes none of the gate's checks, and without the companion's database it writes nothing. A failure is a note and
never stops the run. A run that ends before its claim records nothing.

A **grant** is one more run for an issue that a limit or its used-up rounds stopped, given by the maintainer; no skill or script
gives one. A stop recorded as `decision`, `story` or `other` cannot get one. The
claim call of the next run uses it up, however that run ends, and prints `Grant: #<n> runs on one more run, ...`: print
that line, and repeat it in the final message. While the run lasts the gate counts its cost and minutes from the claim. In a
run whose claim printed that line:
- a gate exit of 1, 2 or 4 after the claim, and in a run with a `Round:` line also exit 3, is recorded with the word of the stop the grant answered (the last `stop` line
  of the issue in the slots' record, field 5) and the gate's line as the reason, so that the pause does not cost the
  issue its next grant;
- an end without a stop to record is told, in the same place, by
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh" --issue <n> --finished`.

A granted run continues from where the work stopped, at the row its resume call names ("Resuming a story" of `/spec` and
`/next`, "Resuming a bug" of `/fix`). A slot that has reported nothing since the stop but `stopped`, `handed-over` or `done`
is then not at work, however short ago that was; the report `resumed` of the run that goes on in it ends that. Uncommitted
files are set aside in the stash `Unfinished work for #<n>`, never deleted. A check fix round that the limit interrupted is
finished first (**A run on a grant** in **Watching the checks**). A grant for a cost, time or turn limit gives time, cost and
turns, and no review round. One that answers a stop with the word `fix-rounds` or `check-rounds` gives one round: after `Grant:`
the claim prints `Round: #<n> has one more fix round in this run.` or `Round: #<n> has one more check fix round in this run.`,
and only that line gives it (**The granted round** in **Findings and fix rounds**). Print it, and repeat it in the final message. A
grant for `undone-round` prints none: the run goes on from its last commit with its fix rounds counted from zero.

**The step call** (#540). The bookkeeping of a step is one call,
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step> [--criterion <list>] [--round <r>]]] [--status "<status>" [--keep "<status>" | --again-after <seconds>]]`
(`scripts/step.sh`). It runs, in this order, the gate (with `--issue`, and `--slot` when given), the slot's report
(with `--step`; `--criterion` and `--round` say which criterion and which round are in flight and never make a call
fail), and the status change and its read-back (with `--status`: a status already at `<status>` or at the
`--keep` status is not set again but read back; one read back as anything else is set once more, as after board
automation; with `--again-after` it is read once more after that many seconds and set once more when it moved). It
stops at the first that fails; a failed report does not stop it. It never sets `board.statuses.ready` or
`board.statuses.approved` and refuses them before any call. The skills set every status with it, and never with
`gh project item-edit`. What the skill does with its exit code:
- **0**: go on. A line with `; the report <step> to slot <s> failed: ` names a failed report: say it once in the
  final message. One that ends with `; report: ...` made the report without the flag it names: go on.
- **3**: **A breach** below, with `<reason>` its line without `gate: limit: `.
- **1, 2, 4, 5 or 6**: its line starts with `Stopped: `; stop with it as the run's `Stopped:` line, with the clean-up
  and the `stopped` report (`slot.sh --report`) of the skill's other `Stopped:` lines. In `/fix all` 1 and 2 stop
  the whole run, and 4, 5 and 6 end that bug only, listed as `stopped` with the line's reason, as the gate's 4 does.
- A call that cannot run, or a non-zero exit without a `Stopped:` line: as 2, with
  `line.sh workflow.gate-cannot-check-error error=<its standard error on one line>`
