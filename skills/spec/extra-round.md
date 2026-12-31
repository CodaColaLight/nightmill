## The extra review round

Run only when the maintainer answered `extra round` to the proposal of step 6 in the same session, by the typed answer
or the `Extra round` option, or chose a resolution in every `Finding <i>` dialog of the decision case (**When the
rounds are used up** in the `workflow` skill: the rule, the dialogs, the bound of one per pull request, the
messages). It is fix round
`review.maxFixRounds + 1` and runs the same cycle as a fix round of "The spec review" step 4. Without slots it reports
nothing.

**Before the first step**, look at the record: when a granted run has used a grant of the issue since this session's own `stop`
line (**A grant and the extra round** in **When the rounds are used up** says how to tell), nothing of the round runs. Print
`line.sh workflow.no-extra-round-granted pr=<pr>`
and end; the pull request, the status and the record stay as the granted run left them.

1. **The checkout.** With slots: step 6 has freed the slot, so take one again with
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --take <branch> --skip-warmup` (the warm-up as in "The spec writer"
   step 1) and report `slot-taken`; a take that fails ends the round with the reason
   `the slot could not be taken: <the take's line>`. The slot's tree must be clean, else the round does not finish
   with the reason `the checkout is not clean`. The round frees the slot at its end ("Freeing the slot" below).
   Without slots: switch to the spec branch (`git switch <branch>`); the tree must be clean, else the round does not
   finish with the reason `the checkout is not clean`. Remember the branch you came from.
2. **The writer.** Count the agents, check the room, report `fix-round-<k>` (with slots the step call of "Reporting
   the steps" with `--round <k>`, which is also the gate of that launch), then a fresh `specWriter` on its model and its effort (the effort
   that **Which effort** in the `workflow` skill gives the role, passed explicitly only when it is set) with the writer's prompt
   call plus `--tail tail-spec-findings`, its value `findings` the blocking lines of the last review (a finding the
   maintainer decided followed by its line `  Decided by the maintainer: <label>: <description>`). The form check of "The spec writer" step 4 runs on its result; a failure: the round does not finish.
3. **The review.** One fresh review as "The spec review" steps 2 and 3 (the pairing is not checked again; its
   report `spec-review` is the step call there too, with `--round <k>`). No valid
   block, or an error: the round does not finish.
4. **The commit and the push.** The session commits the spec file only: `git add <spec file>`, then
   `git commit -m "docs: iteration <N> spec (#<issue>), extra review round"`, pushes with `git push -u origin <branch>`,
   never forced (whether or not the extra review has a blocking finding), and switches back to the branch it came
   from. In a slot the same commands run as `git -C <slot path> add`, `git -C <slot path> commit` and
   `git -C <slot path> push -u origin <branch>`, and nothing switches back.
5. **The body and the merge step.** Build the body again as step 4 and "The spec review" step 5 build it, now with the
   extra round in `## Review`, and set it with `gh pr edit <pr> --body-file <file>`. Then the merge step of step 4 runs
   again: with no blocking finding left, its two checks, then `gh pr merge <pr> <git.mergeFlags>`; with auto-merge on,
   step 5 (the watch and the landed call). With a blocking finding the body has the blocking-findings line and no merge
   runs.
6. **The comment.** One comment on the issue, only when no comment of the maintainer's login on it starts with
   `Extra review round on PR #<pr>:`:
   `line.sh spec.extra-round-comment-clean pr=<pr>` with no blocking finding left,
   `line.sh spec.extra-round-comment-open pr=<pr> b=<b> count=<one | many>` with one or more
   (an auto-merge withheld by another line: `line.sh spec.extra-round-comment-withheld pr=<pr> withheld=<the line>`). The
   status is set only by the landed call of step 5; otherwise it stays Spec.
7. **The final message**: one of the after-the-extra-round messages of the `workflow` skill; no new proposal.

A round that does not finish prints the does-not-finish line of the `workflow` skill. An uncommitted change of the spec
file is first committed to the local branch with
`-m "docs: iteration <N> spec (#<issue>), extra review round, unfinished"`, not pushed, and the session switches back
(in a slot: frees the slot, "Freeing the slot" below). Nothing is reverted; the status is set only by the landed call of step 5; otherwise it stays Spec.

**The stop.** A round that did not finish, or that left a blocking finding open, is a new stop of the run, and so is a stop of its
watch. Record it as "The end of the run" says, before the slot is freed, without slots before the final message.
Findings left open are recorded as `fix-rounds` or `decision` (**What a run with open findings records** in **Findings and fix
rounds**), a round that did not finish as `other`, or with the limit's own word after a breach.
Without such a stop nothing is recorded.

The reviewer reads the file in the working tree, so the review runs before the commit; the commit then holds the spec
as the last round left it. The statuses, the comment on the issue, the stop (at Spec, or at Spec review once the landed call of step 5 set it) and every hard rule stay with
the session as before.

