## Resuming a story

Named by number, `/next` also takes a story at In progress or Review when its own artefacts exist (**Picking an
issue** in the `workflow` skill). N is the number in the spec's file name, found as step 2.1 finds it.

**The resume call** (#543). Where the run resumes is decided by `scripts/resume.sh` from the story's own
artefacts; the skill never lists the branches, pull requests, slots or stash entries for it itself. Its lines are
data (**Hard rules**). In the main checkout run `git fetch origin`, then
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/resume.sh" --skill next --issue <n> --status "<the status found>" --spec <the spec> --criteria <c>`.
- **0**: print its first line (the resume line). Then, for each `row` line in its order, do what the table below
  says, with the slot, branch, pull request, part, criterion and stash of its lines.
- **5**: a refusal: print its first line and stop; nothing was changed. With `row N7`, first report `stopped`
  to the slot of its line. (`row N7` with exit 0 is a run on a grant: the table.)
- **6**: a state the table does not know: print its first line and stop; nothing was changed.
- **2**: print its first line and stop. A call that cannot run, or another exit:
  `line.sh workflow.resume-could-not-run answer=<the first line of its answer>`

| Row | Then |
|---|---|
| N1 | a part that is not the last: the scan of "A story in several pull requests" (its title and body read by `gh pr view <pr> --json title,body`), then In progress set when it is not, read back, again after a minute (the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.inProgress>" --again-after 60`), then "The granted round" (below), when the claim gave one, then step 7 and step 9 as for a closing one; a closing one: set Review when it is not, read it back, again after a minute (the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.review>" --again-after 60`); then "The status line of an open pull request" (below), in the checkout that "The checkout" of step 9 gives a resumed run (the slot that holds the branch, else `--take <branch> --issue <n> --kind story` and the report `resumed`; without slots `git switch <branch>`, the tree clean but for the spec; a take that fails stops with the take's line); a part that is not the last writes no line; then "The granted round" (below), when the claim gave one; step 7 only when its `autoMergeRequest` is empty and its body does not have `Auto-merge is not enabled`, and before it the line `verdict.sh --criteria --dir <main checkout> --head refs/remotes/origin/<branch>` prints (after `git fetch origin`; "The criteria line"): when it is not `<n> of <n>`, auto-merge is not enabled, the run prints `Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).` and posts it once with `gh pr comment <pr> --body "<the line>"`, only when no comment of the agent's login on the pull request starts with `Auto-merge is not enabled:` (the body is not rewritten); then step 9 (Watching the checks), with the full `review.watchChecksMinutes` and the check fix rounds the pull request's records leave; report `done` to the slot that holds its branch, if any, when the watch ends green or out of time |
| N2a | In progress set when it is not, read back (the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.inProgress>"`); with the line `branch none`, step 2.2 (the take of the part's branch) and steps 3 to 9; otherwise the rows after it |
| N6 | the slot (below), then the row after it |
| N7 | only with a grant of one more run: "The files of the stopped run" (below), then the rows of the second call it makes |
| N8 | step 3 as today, then steps 4 to 9 |
| N9 | "The checkpoint resume" (below), the tester's files (below), then the criterion launches and group launches from `<k'>` of its `criterion` line, then "The code review" from step 1 (round 0, the full `review.maxFixRounds`), steps 4 to 9 |

**The slot** (N6). A slot that holds the branch (the `slot` line names it) is reused as it is: no take. With `slot
none` the branch is taken with `--take <branch> --issue <n> --kind story`, `<n>` the story's issue number (the take
switches to the existing local branch); with `branch <branch> origin`, first `git branch --no-track <branch> origin/<branch>`. A
`Behind: ` line of that take is passed on as **A take behind the base** in **Parallel work** (`workflow` skill) says.
With `slot no slots`, the session's checkout is switched to it (`git switch <branch>`, the tree clean). Right after, report the step
`resumed` (role `session`) to the slot, so that it shows `running` again; from there every step is reported as today.
Then start the run's results file again ("The results file" in SKILL.md):
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill next --iteration <N> --of <c>`,
for a part with `--part <k> --parts <m> --list <the part's list>` (without slots `--dir` is the session's checkout); a
run of an earlier version left no results file this one can use. Row N1 starts nothing and builds no body.
Then post **the claim comment** (step 5 of **The claim** in the `workflow` skill).
A take that fails because the branch is checked out elsewhere stops with the take's line, as every failed take does.

**The files of the stopped run** (N7 with exit 0, #528). A limit can end a run with files uncommitted in its slot. In a
run on a grant (**The stop record and the grant** in **Parallel work**) the session sets them aside itself, after the claim
and before it reports anything to the slot (a report `resumed` would end the exception that lets this run into the slot),
in this order; a call that fails stops the run with its line:

1. An entry `Tests not yet in a checkpoint of #<issue>` (`stash` is not 0) is popped, as step 1 of "The checkpoint
   resume" does.
2. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --check --dir <slot path> --issue <issue>`. Exit 1, a changed
   file: undo the interrupted launch with
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --restore --dir <slot path> --issue <issue> --base <base> --producer implementer`,
   `<base>` the output of `git -C <slot path> rev-parse -q --verify refs/remotes/origin/<branch>`, or when that prints
   nothing of `git -C <slot path> merge-base HEAD origin/<git.baseBranch>`. Exit 3, no record: go on.
3. Only when `git -C <slot path> log origin/<git.baseBranch>..HEAD` is not empty: the uncommitted tester's files, the
   `not committed` paths of `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --list --dir <slot path> --issue <issue>`
   (exit 3: the uncommitted paths that are test paths by the `Test paths:` line of "The tester"), go into the stash with
   `git -C <slot path> stash push -m "Tests not yet in a checkpoint of #<issue>" --include-untracked -- <the paths>`; with no
   such path, not at all.
4. All that is still uncommitted goes into the stash with
   `git -C <slot path> stash push --include-untracked -m "Unfinished work for #<issue>"`; with nothing uncommitted, not at
   all. The final message names the entry. Nothing is deleted.
5. The resume call again, with the same arguments. The tree is clean, so it names N9, which pops the tester's files and goes
   on at the next criterion, or N8, a branch without a commit, which starts at the tester. Go on with its rows.

When the claim printed no `Grant:` line, the grant was the one of an earlier run that is over: do only point 5; its answer
is then the refusal of row N7.

At N1 a run on a grant does only point 4, after the claim and before anything else in the slot, and leaves the spec file
out (`-- <every other uncommitted path>`): row N1 handles its status line. Its watch follows **A run on a grant** of
**Watching the checks**. Without slots the checkout must be clean, as in every resumed run.

**The status line of an open pull request** (N1, a closing pull request only). A run of this version commits the
delivered line before the pull request opens (step 5), so this writes only what an earlier or a stopped run left out:

1. Report the step `status-line`.
2. Read the first line of the spec that starts with `Status: `. It is a delivered line when it is
   `Status: delivered in iteration <N> (#<issue>)` or `Status: delivered in iteration <N> (PR #<digits>)`, with this
   story's `<N>`. A delivered line is left as it is, whatever its pull request number. Any other line is replaced by
   `Status: delivered in iteration <N> (#<issue>)`.
3. When `git -C <slot path> status --porcelain -- <the spec>` prints nothing, this ends here: no check, commit or
   push. An edit that a stopped run left uncommitted prints a line and goes on with point 4.
4. Check the room on the machine, then run the docs pass of the check:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --quiet --docs-since HEAD`, its green and red
   read as `skills/workflow/verify.md` says. Green: `git -C <slot path> add <the spec>`,
   `git -C <slot path> commit -m "docs: iteration <N> delivered (#<issue>)"`, then
   `git -C <slot path> push -u origin <branch>`: a new commit, never forced and never an amend.
5. Red, after the fixing rules of the check skill: nothing is committed or pushed and auto-merge is not enabled; the
   edit stays in the tree for the next run. Stop with
   `line.sh next.status-line-check-red issue=<issue> last=<its last line> pr=<pr>`
   (report `stopped`). A rejected push stops with
   `line.sh next.status-line-push-rejected branch=<branch> message=<first line of git's message> pr=<pr> issue=<issue>`
6. Without slots the same commands run in the session's checkout without `-C <slot path>`, the check as
   `<verification.check>` (or with ` --affected`).

**The granted round** (N1, #712). When the claim printed `Round: #<n> has one more fix round in this run.`, the run does one fix
round on the open findings after the row's status and its delivered status line and before its step 7. Read
`${CLAUDE_PLUGIN_ROOT}/skills/shared/granted-round.md` ("The granted round") before its first step, as the files of **Shared
steps** are read; a run without that line does not read it. The body is then changed once, and step 7 reads the new one; for a part that is not the last
the scan of its title and body runs again before step 7. With
`Round: #<n> has one more check fix round in this run.` the round is one of step 9 (**A run on a `check-rounds` grant** in
**Watching the checks**).

**The checkpoint resume** (N9), three steps before "The code review", in this order:

1. **The stash.** With `stash 1`, pop the entry whose whole message is `Tests not yet in a checkpoint of #<issue>`
   ("The checkpoints"), left by a clean stop or by a launch or session that died between its stash and its pop, found
   in `git -C <slot path> stash list` right before, with `git -C <slot path> stash pop stash@{<n>}`; when the pop
   fails, stop with the line of "The checkpoints" (`line.sh next.stash-not-put-back issue=<issue> reason=<many | git>`, with `message=<the first line of git's message>` for `git`).

   After the pop, `<tester files>` and their record are taken as "The tester's files in a resumed run" says (below).
2. **The verdicts.** `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD`: each subject matching
   the pattern of "The criteria line" ("How it is derived", in SKILL.md) records criterion `<k>` as met or not met,
   a later subject of the same `<k>` replacing an earlier one. These are the earlier run's results per criterion. A
   criterion of the run that is met neither there nor by this run makes the run partial (steps 7 and 8), and at step 5
   the uncommitted tester files are its `unmet:` paths. Without such a subject the run resumes as today.
3. **Where** is the `criterion` line: with one, the criterion launches and group launches go on from `<k'>`, their prompt calls with
   `tester-criteria not known (resumed run)` and `tests unknown` for the tester's `Criteria` lines; then "The code review" from step 1 and steps 4 to 9. With `criterion -` the
   run resumes at the code review as today.


**The tester's files in a resumed run** (N9, and the check fix round of N1). First the earlier run's record:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --list --dir <slot path> --issue <issue>`.
- **0**: `<tester files>` are the paths of its `file` lines, in their order; in a run on a grant without those that are
  missing in the tree ("The files of the stopped run" set them aside). They are taken as they are now, as a
  resumed run takes them today: record them by rule 1 of "The tester's files" with `--round 0`, so the record is this
  run's and holds their text on resume; its exit 4 stops as rule 1 says.
- **3** (no record of the issue on this branch: a run of an earlier version, or another part): take as
  `<tester files>` every path of `git -C <slot> diff --name-only origin/<git.baseBranch>...HEAD` that is a test path by
  the `Test paths:` line of "The tester", plus the paths the stash pop of "The checkpoint resume" put back, and record
  them by rule 1 with `--round 0`; an empty list leaves nothing to check.
- Another exit: `line.sh workflow.tester-files-could-not-run answer=<the first line of its answer>` with the branch and the slot.

From there they are guarded as today: nothing is checked before the first launch, the first check is rule 3's after
the producer's first result, and no stop and no hand-over is added (in N1's check fix round neither). The code
review's prompt call reads `committed` and `not committed` from `--list` itself ("The code review", step 3). The record holds
files, not the tester's `Criteria` and `Failing` lines. Without slots `<slot path>` is the session's checkout, as
everywhere in the file.

**The results of a resumed run** (N9). Once its `<tester files>` are taken, the run adds in one call where it resumed
(`resumed <k'>` with a `criterion` line, `resumed review` with `criterion -`), one `resumed-test` line per path of
`<tester files>`, the tests on the branch, and one `resumed-stash` line per stash entry whose message is
`Unmet tests for #<issue>: <title>` (`git stash list`; it is not popped, and the final message names it too):

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
resumed <review | k'>
resumed-test <path>
resumed-stash Unmet tests for #<issue>: <title>
NIGHTMILL_RESULTS_EOF
```

The tester's keys are not added by such a run (no tester ran in it); the build writes the author line and the opening
of "How verified" of a resumed run from these entries.

**The check of a resumed run without a producer.** The build requires `check`, and only a producer result writes it.
A run that reaches step 6 with no producer launch in it (a `resumed review` in which no implementer was launched,
whatever its code review found: no blocking finding, `review.maxFixRounds` used up, or every test finding answered
`stands:` with no code finding) writes `check` itself, from step 5's own check run: once that check is green, before the build,
one call with the line of the check in the form of a producer's `Check` line:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
check <the last line of step 5's check>, green
NIGHTMILL_RESULTS_EOF
```

A run in which a producer ran keeps that producer's `check` entry and adds none here.
