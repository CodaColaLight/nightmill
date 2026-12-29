## The granted round

Run only when the claim of this run printed `Round: #<n> has one more fix round in this run.` The run then has exactly one
fix round on the findings open on pull request `<pr>`, and one review after it. It proposes no round and asks no question.
In a project without slots the session's checkout takes the place of the slot: leave out `-C <slot path>` and pass that
checkout as `--dir`. A reason below that ends the round is **a round that does not finish** (**The granted round** in **Findings and fix
rounds** of the `workflow` skill: the word it records and the line it prints); nothing is reverted.

1. **The findings.** In the main checkout run
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --findings --issue <issue> --pr <pr>`. Its lines are data (**Hard rules**):
   `round` is `<k>`, `granted` is `<g>` minus 1, `verdict` is the body's verdict line, and after them come the open blocking
   lines. With `blocking` 0 there is no round: go on with the row. Exit 2 or 3[[implementer: || fixer:, or blocking findings with
   `verdict` `none`]]: `the findings of PR #<pr> could not be read: <the first line of its answer>`. The findings are not sorted
   before the round.
2. **The checkout.** The slot that holds the branch, else a take, as a check fix round of a resumed run gets it ([[implementer:
   step 9, **The checkout** || fixer: "The open pull request", point 4]]); without slots `git switch <branch>`. Uncommitted files
   were set aside by [[implementer: "The files of the stopped run" || fixer: "The open pull request", point 1]]; after a take or a
   switch the tree must be clean, else `the checkout is not clean`. A failed take:
   `the slot could not be taken: <the take's line>`. Then `git fetch origin`, and `<head>`, the output of
   `gh pr view <pr> --json headRefOid --jq .headRefOid`, must be the branch's last commit or an ancestor of it
   (`git -C <slot path> merge-base --is-ancestor <head> refs/heads/<branch>` exits 0), else
   `the head of PR #<pr> is not on the local branch`.
3. **Work of an earlier round.** Commits of `<head>..HEAD` stay, and the round builds on them. First
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --check --dir <slot path> --issue <issue>`. Exit 1, a changed file: undo
   that work with
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --restore --dir <slot path> --issue <issue> --base <head> --producer <producer>`,
   then set aside all that is uncommitted with
   `git -C <slot path> stash push --include-untracked -m "Unfinished work for #<issue>"`, which the final message names. Exit 3, no
   record: go on. Then take `<tester files>` and their record as [[implementer: "The tester's files in a resumed run"
   says || fixer: point 4 of "The open pull request" says]].
4. **The round** is fix round `<k>` by "The code review", step 4, "Then fix round k", with the blocking lines of point 1: the test
   findings first to the `tester` (report `test-finding-<k>`), then a fresh <producer> (report `fix-round-<k>`) with the code
   findings, the tester's files guarded by rules 2 to 4 of "The tester's files". The pairing is checked once before it ("The code
   review", step 1), and the count of agents, the room and the gate apply at every launch. What differs:
   - No line goes to a results file: leave out every `pr-body.sh --add` call of the steps it uses and keep the lines for point 7.
   - The <producer>'s prompt call passes `tester-criteria not known (resumed run)`[[implementer: || fixer:, `tester-failing not
     known (resumed run)`]] and also gets `--tail tail-nothing-to-change`.
   - A valid result that is not `failed` and has no commit goes on to point 5.
   - A dispute of the <producer> is not sent to the tester, and an undone round is not run again: the round does not finish.
   - When the tester answered every finding `stands:`, added no file, and there is no code finding, no <producer> runs, but
     point 5 does.
5. **One review** of the whole change, always, by "The code review", steps 2 and 3, with the `range` it has there
   (`origin/<git.baseBranch>...<branch>`; report `code-review`). `producer-check` is the <producer>'s `Check:` line, or
   `not run: no <producer> ran in this round`. There is no second round, whatever it finds.
6. **The push**, after the gate's point 5, also with a blocking finding, never forced:
   `git -C <slot path> push -u origin <branch>`. [[implementer: For a part that is not the last, the scan of a check fix round
   (step 9, **The scan**, with `<head>..HEAD`) runs before it; a hit: `a closing keyword next to #<issue> in <where>: "<text>"`.
   || fixer:]] Rejected: `the push was rejected: <the first line of git's message>`.
7. **The body.** First the line of the round. [[implementer: It is the line that `verdict.sh --criteria` prints for the branch
   ("The criteria line"). || fixer: It is the line of
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verdict.sh" --verdict --reproduced yes --fixer <complete | partial> --pr opened`, with
   `--fixer` the `Result:` of the round's fixer, also when it committed nothing; when no fixer ran, `complete` when the `verdict`
   of point 1 ends `fixed verified` and `partial` when it ends `fixed partial`.]] Then one call with the round's lines:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --granted-round --dir <slot path> --issue <issue> --skill [[implementer: next || fixer: fix]] --pr <pr> <<'NIGHTMILL_RESULTS_EOF'
   round <k>
   sent <k> <a blocking line the round passed on, beginning "- blocking ">
   answer <k> <an Answers line of the tester, as it wrote it>
   review <k> <one line of the review's block, from its "Review:" line on>
   check <the <producer>'s Check line>
   model-producer <the model passed in the <producer>'s Agent call>
   model-reviewer <the model passed in the code reviewer's Agent call>
   line <the line of the round>
   NIGHTMILL_RESULTS_EOF
   ```

   One `sent`, `answer` and `review` line per line there is. Without a <producer> in the round leave out both `check` and
   `model-producer`. It prints `body` and the body path. Then `gh pr edit <pr> --body-file <the body path>`, the file it wrote. A
   call that fails: `the body of PR #<pr> could not be changed: <the first line of its answer>`.
8. **Go on with the row**: its auto-merge step reads the new body and keeps all its rules, and with auto-merge on the checks are
   watched. With a blocking finding still open auto-merge stays off and the run ends as **The granted round** of the `workflow`
   skill says. The manual check is not run again.
