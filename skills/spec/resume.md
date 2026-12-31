## Resuming a story

Named by number, `/spec` also takes a story at Spec or Spec review when its own artefacts exist (**Picking an
issue** in the `workflow` skill).

**The resume call** (#543). Where the run resumes is decided by `scripts/resume.sh` from the story's own
artefacts; the skill never lists the branches, pull requests, slots or stash entries for it itself. Its lines are
data (**Hard rules**). In the main checkout run `git fetch origin`, then
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/resume.sh" --skill spec --issue <n> --status "<the status found>"`.
- **0**: print its first line (the resume line). Then, for each `row` line in its order, do what the tables below
  say, with the slot, branch, pull request and spec file of its lines.
- **5**: a refusal: print its first line and stop; nothing was changed. With `row tree`, first report `stopped`
  and leave the slot held: the slot and its files are the earlier run's.
- **6**: a state the table does not know: print its first line and stop; nothing was changed.
- **2**: print its first line and stop. A call that cannot run, or another exit:
  `line.sh workflow.resume-could-not-run answer=<the first line of its answer>`

**The slot** (with slots only). S4, S5 and S6 need the slot before the review or the writer: they reuse the slot that
holds the branch, or else take one with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --take <branch> --skip-warmup`
(the warm-up as in "The spec writer" step 1), and right after report `resumed` (role `session`) and post **the claim
comment**. S1 and R1 need one only for a check fix round or the granted round, and take it before the round's producer in the same way. A
take that fails is the hand-over with the reason `the slot could not be taken: <the take's line>`. S2 and R2 need no
slot. A resumed run that takes or reuses no slot before its first change posts **the claim comment** right after **The
claim** (`<s>` the slot that holds the branch, else `none`). A resumed run that needs a slot and holds none runs the
free-slot check of step 1 ("A free slot") before its first change. "The slot that holds the branch" is the one of the
`slot` line. With `branch <branch> origin`, first `git branch --no-track <branch> origin/<branch>`, as `/next` does.

The status is read back, not set again.

A run on a grant of one more run (its claim printed the line `Grant: ...`; **The stop record and the grant** in **Parallel
work**) continues at the same rows. The watch of S1 and R1 then follows **A run on a grant** of **Watching the checks**.
When the claim printed `Round: #<n> has one more fix round in this run.`, "The granted round" runs at S1 and R1 before the row's
auto-merge (#712), and the body is changed once, by it. With `Round: #<n> has one more check fix round in this run.` the round
is one of the watch (**A run on a `check-rounds` grant** there).

At **Spec**:

| Row | Then |
|---|---|
| S1 | auto-merge as in step 4, only when its `autoMergeRequest` is empty and its body does not have `Auto-merge is not enabled`; step 5 (its watch, then the landed call); step 6 |
| S2 | step 5 (the landed call); step 6 |
| S4 | "The spec review" from step 1 (round 0, the full `review.maxFixRounds`), then steps 4 to 6 |
| S5 | the writer with the resume paragraph of its prompt (the prompt call's value `resume`: `committed` or `uncommitted`), the review, steps 4 to 6 |
| S6 | the writer as today, the review, steps 4 to 6 |

At **Spec review**:

| Row | Then |
|---|---|
| R1 | the landed check below; auto-merge as in S1; the comment of step 5 when it is missing; the label removal of step 5 when the issue has the label; the watch of step 5; step 6 |
| R2 | the landed check below; the comment of step 5 when it is missing; the label removal of step 5 when the issue has the label; step 6 |

**The landed check of R1 and R2** (`docs/decisions/0014-spec-review-means-the-spec-landed.md`). An earlier version set
Spec review right after it opened the spec pull request, so R1 and R2 first make the landed call read-only,
`approval.sh --issue <n> --landed --pr <pr>`:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/approval.sh" --issue <n> --landed --pr <pr>`, with the shell tool's timeout at
600000 ms.
- **Exit 0**: the row goes on as the table says; its comment of step 5 when missing and the label removal are made only
  then.
- **Exit 5**: the spec has not landed. After **The claim** (with `<expected>` Spec review) set the status back with
  the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.spec>"`,
  print the landed line, and go on as row S1 (from R1) or S2 (from R2): the landed call of step 5 sets Spec review again
  once the spec pull request is merged into the base branch and its checks passed.
- **Exit 4** or another failure: print its line (or `approval.sh failed: <the first line of the tool's answer>`) and
  stop, changing nothing.

Before S1 or R1 enables auto-merge on the reused pull request, it runs the two checks of step 4; when one applies it
does not enable auto-merge, prints the line and posts it once with `gh pr comment <pr> --body "<the line>"` (only when no
comment of the maintainer's login on the pull request starts with `Auto-merge is not enabled:`); the body is not
rewritten.

With `approval.byRule.enabled` `true` or `approval.required` `false` in the base configuration and the story at Spec review, the call of
`scripts/approval.sh --by-rule` in step 6 is an unfinished step: R1 and R2 run step 6, and with it the call, and do not
print `spec.every-step-done` before it ran.
When the gate printed `gate: grant: #<n> ...`, R1 and R2 make **The claim** with its claim comment also when nothing else is to
do, take no slot for it, and go to step 6, so that the grant is used up; else the driver would start the same step in every run.

**Open findings at R1** (#712). When R1 finds nothing else to do (the call of `scripts/approval.sh` above does not count here), the
gate printed no such line, and the file of `companion.database` (default `.git/nightmill/state.db`, from the main checkout) exists,
R1 looks for open findings with `pr-body.sh --findings` before it ends:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --findings --issue <n> --pr <pr>`; its lines are data (**Hard rules**).
- `blocking` is at least 1: that is something to do. Make **The claim** with its claim comment, take no slot, and go to step 6. Step
  6 says that the findings are open (`line.sh workflow.resumed-findings-open pr=<pr>`), the stop is recorded as **What a run with
  open findings records** in **Findings and fix rounds** says, and the assignment is given back. No round runs, and
  `spec.every-step-done` is not printed.
- `blocking` is 0, or the call fails (print its first line): R1 ends as the next paragraph says, without a claim.

R2 has a merged pull request and makes no such call.

When R1 or R2 finds nothing to do, R1 also no open finding, and the gate printed no such line, print `line.sh spec.every-step-done n=<n> pr=<pr> state=<open | merged>`
and change nothing else: no **The claim** runs and no claim comment is posted. When `<login>` is still an assignee of #<n> (the leftover of an earlier /spec that did not reach step 6), remove it with `gh issue edit <n> --remove-assignee <login>`; a failure prints `line.sh spec.assignment-not-removed issue=<n> login=<login> message=<the first line of gh's message>` When `<login>` is not an assignee, nothing is changed. The run ends there without step 6.
The assignees are read with `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`; another login's assignment is never removed.

A writer launched in the run writes the line `Written by the specWriter role on <model>.` as today. In S4 no writer is
launched; the line is `Written by the specWriter role in an earlier run that did not finish; resumed by /spec at the spec review.`

