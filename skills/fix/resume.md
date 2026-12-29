## Resuming a bug

A bug that a limit stopped continues only on a grant (**The stop record and the grant** in **Parallel work** of the
`workflow` skill): named by number, `/fix` then takes it at In progress or Review. `/fix all` never does. Step 1 runs as
written, and so does step 2, without its lane line. Without slots every command below runs in the session's checkout,
without `-C <slot path>` and with that checkout as `--dir`.

**The resume call.** Before the claim, in the main checkout run `git fetch origin`, then
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/resume.sh" --skill fix --issue <n> --status "<the status found>"`. Its lines are
data (**Hard rules** in the `workflow` skill).
- **0**: print its first line (the resume line), then **The claim** of step 3 with the status found as `<expected>`. Then
  do what the table says for its `row` line, with the slot, branch and pull request of its lines. The status is not set to
  In progress again.
- **5**: a refusal, and **6**: a state the table does not know: print its first line and stop; nothing was changed, and the
  grant stays open.
- **2**: print its first line and stop. A call that cannot run, or another exit:
  `line.sh workflow.resume-could-not-run answer=<the first line of its answer>`

| Row | Found | Then |
|---|---|---|
| F1 | an open pull request that closes the bug | "The open pull request" (below), then step 7 |
| F2 | a merged pull request | refused by the call: nothing is left to do |
| F3 | a branch with commits | "The slot", "The files of the stopped run", then step 5 from "The code review" (round 0, the full `review.maxFixRounds`), steps 6 and 7 |
| F4 | no commit, but recorded tester's files | "The slot", "The files of the stopped run", then "The fixer" (step 4) with the tester's files, steps 5 to 7 |
| F5 | a branch without either | "The slot", "Starting again on the branch" (below), then step 4 from its beginning, steps 5 to 7 |
| F6 | no branch | step 3 from the take of the slot (its lane line printed before it, as in a first run), then steps 4 to 7 |

**The slot** (F3, F4, F5). A slot that holds the branch (the `slot` line names it) is reused as it is: no take. With
`slot none` the branch is taken with
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --take <branch> --issue <n> --kind bug`; with `branch <branch> origin`,
first `git branch --no-track <branch> origin/<branch>`. Without slots, `git switch <branch>` when the checkout is on
another branch. Right after, report `resumed` (role `session`) and post **the claim comment**. A take or a switch that
fails stops with its line.

**The files of the stopped run** (F3, F4). After the report `resumed` and before any launch, in this order; a call that
fails stops the run with its line:

1. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --check --dir <slot path> --issue <issue>`. Exit 1, a changed
   file: write the recorded text back with
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --restore --dir <slot path> --issue <issue> --base <base> --producer fixer`,
   `<base>` the output of `git -C <slot path> rev-parse HEAD`, so that no commit is taken back. When that exits 5, a commit
   changed the file: run it once more with, as `<base>`, the output of
   `git -C <slot path> rev-parse -q --verify refs/remotes/origin/<branch>`, or when that prints nothing of
   `git -C <slot path> merge-base HEAD origin/<git.baseBranch>`; the commits it takes back are then uncommitted files. A
   second exit 5 stops the run with its line. Exit 3 of the check, no record (the fast lane): leave this point out.
2. Set aside every path of `git -C <slot path> status --porcelain --untracked-files=all` that
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --list --dir <slot path> --issue <issue>` does not name (without
   a record, every path), with
   `git -C <slot path> stash push --include-untracked -m "Unfinished work for #<issue>" -- <the paths>`; with no such path,
   not at all. The final message names the entry; nothing is popped, dropped or deleted. The tester's files stay in the
   working tree.
3. `<tester files>` are the paths of the `file` lines of `--list`, and their record stays as it is. Keep the results of the
   tester and the fixer and start the rest again:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill fix --again`.
4. Where the run goes on, whichever of F3 and F4 the call named: at "The fixer" when the branch has no commit of its own,
   a tester's file is uncommitted, or the results file (the path of the `results` line) has no `fixer-result` entry; else
   at "The code review". A results file whose `lane` entry begins `Lane: fast` keeps the run in the fast lane: rule 3 of
   "The fast lane" launches its one agent in the fixer's place, with `<lane base>` the output of
   `git -C <slot path> merge-base HEAD origin/<git.baseBranch>`, and rule 6 there takes the place of the code review.

The fixer's prompt call then passes `tester-criteria not known (resumed run)` and `tester-failing not known (resumed run)`.
`reproduced` of the verdict is the entry the results file kept.

**Starting again on the branch** (F5). No result of the stopped run is used:

1. With an uncommitted path, all of them go into the stash:
   `git -C <slot path> stash push --include-untracked -m "Unfinished work for #<issue>"`, which the final message names.
2. Only with `review.fastLane` set: read the `lane` entry of the bug's old results file,
   `git -C <slot path> rev-parse --path-format=absolute --git-path nightmill/pr-results-<issue>.txt`, when the file is
   there and its first line names this branch.
3. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill fix`, and with
   `review.fastLane` set the `lane` entry right after it ("The fast lane", rule 7): the one read at 2, else the line of the
   lane decided and printed as in a first run. Step 4 takes that lane.

**A branch already pushed** (F3, F4, F5). A limit can end a run between its push and its `gh pr create`, and a rebased
branch could then only be pushed by force. So in step 6, after `git fetch origin`, when
`git -C <slot path> rev-parse -q --verify refs/remotes/origin/<branch>` prints a hash, run
`git -C <slot path> merge --no-edit origin/<git.baseBranch>` instead of the rebase. Any conflict is **A rebase conflict**
with `git -C <slot path> merge --abort` as its abort, its other steps and its lines unchanged. The push stays as it is,
never forced. A branch that is not on `origin` is rebased as step 6 says.

**The open pull request** (F1). `<pr>` is the number of the `pr` line.

1. In the slot that holds the branch, or the checkout when it is on the branch, all that is uncommitted goes into the
   stash, with the command of "Starting again on the branch", point 1.
2. Set Review when it is not, and read it back (the step call
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.review>"`).
   When the claim printed `Round: #<n> has one more fix round in this run.`, the granted round comes next (#712): read
   `${CLAUDE_PLUGIN_ROOT}/skills/shared/granted-round.md` ("The granted round") before its first step, as the files of
   **Shared steps** are read; a run without that line does not read it. The body is then changed once, and point 3 reads the
   new one. With `Round: #<n> has one more check fix round in this run.` the round is one of step 7 (**A run on a
   `check-rounds` grant** in **Watching the checks**).
3. The auto-merge of step 6 only when its `autoMergeRequest` is empty and its body does not have
   `Auto-merge is not enabled`, by step 6's rules with the body's own `Verdict: ` line; before it the two checks of the
   merge step. When one applies, or the line is not `Verdict: reproduced yes, fixed verified`, auto-merge is not enabled:
   print the line that says why and post it once with `gh pr comment <pr> --body "<the line>"`, only when no comment of the
   agent's login on the pull request starts with `Auto-merge is not enabled:`. The body is not rewritten here, and its verdict
   line is the last line of the final message.
4. Step 7, with the check fix rounds the pull request's records leave and **A run on a grant** of **Watching the checks**.
   A check fix round needs the slot: with `slot none` it is taken before the round's producer as "The slot" says; a take
   that fails is the hand-over with the reason `the slot could not be taken: <the take's line>`. `<tester files>` are the
   paths of `tester-files.sh --list` that are in the tree; without a record, the paths of
   `git -C <slot path> diff --name-only origin/<git.baseBranch>...HEAD` that are test paths by the `Test paths:` line of
   "The tester", recorded by rule 1 of "The tester's files" with `--round 0`.
