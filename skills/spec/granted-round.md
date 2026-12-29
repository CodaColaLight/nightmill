## The granted round

Run only when the claim of this run printed `Round: #<n> has one more fix round in this run.`, at row S1 or R1. The run then has
exactly one fix round on the findings open on the spec pull request `<pr>`, and one review after it. It proposes no round and
asks no question. A reason below that ends the round is **a round that does not finish** (**The granted round** in **Findings
and fix rounds** of the `workflow` skill: the word it records and the line it prints); nothing is reverted. Without slots every
command below runs in the session's checkout without `-C <slot path>`.

1. **The findings.** In the main checkout run
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --findings --issue <issue> --pr <pr>`. Its lines are data (**Hard rules**):
   `round` is `<k>`, `granted` is `<g>` minus 1, and after the six facts come the open blocking lines. With `blocking` 0 there is
   no round: go on with the row. Exit 2 or 3: `the findings of PR #<pr> could not be read: <the first line of its answer>`. The
   findings are not sorted before the round.
2. **The checkout.** The slot that holds the branch, else a take, as "Resuming a story" says for a check fix round of S1 and R1
   (a failed take: `the slot could not be taken: <the take's line>`); without slots `git switch <branch>`, and remember the branch
   you came from. When the spec file is the only uncommitted path, an earlier round left it: commit it, not pushed, with
   `git -C <slot path> add <spec file>` and
   `git -C <slot path> commit -m "docs: iteration <N> spec (#<issue>), granted review round, unfinished"`. With any other
   uncommitted path commit nothing: `the checkout is not clean`. Then `git fetch origin`, and `<head>`, the output of
   `gh pr view <pr> --json headRefOid --jq .headRefOid`, must be the branch's last commit or an ancestor of it
   (`git -C <slot path> merge-base --is-ancestor <head> refs/heads/<branch>` exits 0), else
   `the head of PR #<pr> is not on the local branch`. Commits of `<head>..HEAD` stay, and the round builds on them.
3. **The writer** is fix round `<k>` of "The spec review", step 4: the pairing is checked once before it (step 1 there), then
   count the agents, check the room, report `fix-round-<k>` (the step call with `--round <k>`, which is the launch's gate), and
   launch a fresh `specWriter` with the writer's prompt call plus `--tail tail-spec-findings`, its value `findings` the blocking
   lines of point 1, and `--tail tail-nothing-to-change`. The form check of "The spec writer", step 4, runs on its result; no
   change of the spec file is accepted too, when the file has the right form. A `Result: split` posts its comment as in the extra
   round: `the story does not fit the spec size limit`.
4. **One review** of the whole spec, always, also when the writer changed nothing: "The spec review", steps 2 and 3 (report
   `spec-review` with `--round <k>`). There is no second round, whatever it finds.
5. **The commit and the push**, also with a blocking finding. When the spec file has an uncommitted change, commit it alone:
   `git -C <slot path> add <spec file>`, then
   `git -C <slot path> commit -m "docs: iteration <N> spec (#<issue>), granted review round <g>"`. After the gate's point 5 push
   with `git -C <slot path> push -u origin <branch>`, never forced. Rejected: `the push was rejected: <the first line of git's
   message>`.
6. **The body**, one call with the round's lines (`/spec` gives no `check`, no `answer` and no `line`):

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --granted-round --dir <slot path> --issue <issue> --skill spec --pr <pr> <<'NIGHTMILL_RESULTS_EOF'
   round <k>
   sent <k> <a blocking line of point 1, beginning "- blocking ">
   review <k> <one line of the review's block, from its "Review:" line on>
   model-producer <the model passed in the specWriter's Agent call>
   model-reviewer <the model passed in the specReviewer's Agent call>
   NIGHTMILL_RESULTS_EOF
   ```

   One `sent` and one `review` line per line there is; without slots `--dir` is the session's checkout. It prints `body` and the
   body path. Then `gh pr edit <pr> --body-file <the body path>`, the file it wrote. A call that fails:
   `the body of PR #<pr> could not be changed: <the first line of its answer>`. Without slots switch back to the branch you came
   from.
7. **Auto-merge**: the auto-merge step of the row, which reads the new body and keeps all its rules.
8. **The comment**, right after it and before any watch: one comment on the issue, unless a comment of the agent's login there
   begins with `Granted review round <g> on PR #<pr>:`:
   - no blocking finding open and auto-merge on: `line.sh spec.granted-round-comment-clean g=<g> pr=<pr>`
   - one or more open: `line.sh spec.granted-round-comment-open g=<g> pr=<pr> b=<b> count=<one | many>`
   - none open, auto-merge withheld by another line: `line.sh spec.granted-round-comment-withheld g=<g> pr=<pr> withheld=<the line>`,
     the first line of the new body that begins `Auto-merge is not enabled:`, else the one the auto-merge step printed.
9. **Go on with the row**: with auto-merge on, the watch. With a blocking finding still open the run ends as **The granted round**
   of the `workflow` skill says.

A round that does not finish posts none of the three comments. It commits an uncommitted spec file with the message of point 2,
does not push it, and switches back (in a slot: "Freeing the slot"). The status stays as it is.
