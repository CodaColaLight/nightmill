## The extra review round

[[implementer: || fixer: One bug only (`/fix all` proposes none).]]

Run only when the maintainer answered `extra round` to the proposal of the final message in the same session, by the
typed answer or the `Extra round` option, or chose a resolution in every `Finding <i>` dialog of the decision case
(**When the rounds are used up** in the `workflow` skill: the rule, the dialogs, the bound of one per pull request, the
messages). A finding the maintainer decided goes to the <producer> in the value `findings` of `--tail tail-findings`
(to the tester in the `findings` of its test-finding prompt call) as its blocking line followed by the line
`  Decided by the maintainer: <label>: <description>`. It is fix
round `review.maxFixRounds + 1` (`<k>`) and follows "The code review" step 4 for round `<k>` unchanged: the test findings
first to the `tester` (report `test-finding-<k>`; a test finding answered `stands:` not again), then a fresh <producer>
(report `fix-round-<k>`; only with a slot, `--tail tail-round` with the value `round` `<k>`) with the code
findings, the tester's files guarded by rules 3 and 4 of "The tester's files",
then one fresh review (report `code-review`; the pairing is not checked again). A dispute the <producer> raises here is
not sent to the tester (no round is left): it stays open under `## Disputed tests`. The count of agents, the room on the
machine and the gate apply at every launch and before the push.

**Before the first step**, look at the record: when a granted run has used a grant of the issue since this session's own `stop`
line (**A grant and the extra round** in **When the rounds are used up** says how to tell), nothing of the round runs. Print
`line.sh workflow.no-extra-round-granted pr=<pr>`
and end; the pull request, the status and the record stay as the granted run left them.

1. **The checkout.** The slot that holds the branch (held until the merge). Without slots, the session's checkout on the
   branch, its tree clean (`git status --porcelain --untracked-files=all` prints nothing), else the round does not
   finish with the reason `the checkout is not clean`.
2. **The push**, after the review, whether or not it has a blocking finding: `git -C <slot path> push -u origin <branch>`
   (in the session's checkout without `-C`), never forced.
3. **The body.** The round's entries are in the results file by the steps that have them (`round <k>`, its `sent`
   and `answer` lines, the extra review's `review` lines, the <producer>'s result; a dispute the <producer> raises here is added as
   [[implementer: step 5 || fixer: step 6]] adds one). Build it again
   as step 6 builds it, with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --build --dir <slot path> --issue <issue>`,
   now with the extra round in `## Review`,
   the `How verified` lines of round `<k>`, `## Disputed tests` as the rules give them and the [[implementer: || fixer:
   verdict]] line [[implementer: of "The criteria
   line" || fixer:]] derived [[implementer: again, || fixer: again from the result of round `<k>`'s <producer> ("The
   verdict"),]] and set it with `gh pr edit <pr> --body-file <the body path>`, the file the build wrote. A build that
   fails is the does-not-finish line with the reason `pr-body.sh could not run`. The blocking-findings line is
   in the body only when the extra review has a
   blocking finding. [[implementer: || fixer: A round that does not finish leaves the body and its verdict line as they
   were.]]
4. **Auto-merge.** [[implementer: Step 7 || fixer: The auto-merge part of step 6]] runs again with its rule and its two
   merge-step checks unchanged. With auto-merge on, watch the
   checks (step [[implementer: 9) || fixer: 7)]] as after the first opening. The manual check is not run again.
5. **The final message**: one of the after-the-extra-round messages of the `workflow` skill; no new proposal.

A round that does not finish prints the does-not-finish line of the `workflow` skill, reports `stopped` to the slot, and
reverts nothing; the status stays Review.

**The stop.** A round that did not finish, or that left a blocking finding open, is a new stop of the run, and so is a stop of its
watch. Record it as "The end of the run" says, right before the round's last report to the slot, without slots before its final message.
Findings left open are recorded as `fix-rounds` or `decision` (**What a run with open findings records** in **Findings and fix
rounds**), a round that did not finish as `other`, or with the limit's own word after a breach.
Without such a stop nothing is recorded.
