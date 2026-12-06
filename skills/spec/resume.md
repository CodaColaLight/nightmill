## Resuming a story

Named by number, `/spec` also takes a story at Spec or Spec review when its own artefacts exist (**Picking an
issue** in the `workflow` skill). N is the issue's milestone, when its title matches `iterations.milestonePattern`
(`gh issue view <issue> --json milestone`); no such milestone means no N, so no branch and no spec pull request is
its own.

- **The branch**: after `git fetch origin`, `git for-each-ref --format='%(refname:short)' refs/heads/<git.specPrefix><N>-* refs/remotes/origin/<git.specPrefix><N>-*`
  (a local branch and its `origin/` twin are one branch). More than one is refused:
  `#<n> has more than one branch of iteration <N>: <names, comma-separated>; the maintainer keeps one. Nothing was changed.`
  A branch checked out in a worktree other than the session's own (`git worktree list --porcelain`) is refused:
  `#<n>: <branch> is checked out in <path>; another run may be working there. Switch that checkout away from it and run /spec <n> again. Nothing was changed.`
  With slots, a slot holding the branch is not such a worktree (see "The slot"), and the main checkout is one: an
  earlier version of `/spec` may have left it on the branch, and that is refused with the line above. A branch only
  on `origin` is created locally with `git branch --no-track <branch> origin/<branch>` before a take, as `/next`
  does.
- **The slot** (with slots only): the busy line of `slot.sh --status --porcelain` whose field 3 is the branch. When
  field 6 is `running`, field 9 is `taking`, or field 9 is `take-died`, the run is refused with the three lines of
  `/next` ("The slot" in its "Resuming a story"), `/next` replaced by `/spec`. A `stalled`, `unknown` or `done` slot
  is reused as it is, with no take. S4, S5 and S6 need the slot before the review or the writer: they reuse the slot
  that holds the branch, or else take one with
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --take <branch> --skip-warmup` (the warm-up as in "The spec writer"
  step 1), and right after report `resumed` (role `session`) and post **the claim comment**. S1 and R1 need one only
  for a check fix round, and take it before the round's producer in the same way. A take that fails is the hand-over
  with the reason `the slot could not be taken: <the take's line>`. S2 and R2 need no slot. A resumed run that takes
  or reuses no slot before its first change posts **the claim comment** right after **The claim** (`<s>` the slot
  that holds the branch, else `none`). A resumed run that needs a slot and holds
  none runs the free-slot check of step 1 ("A free slot") before its first change.
  The three lines of `/next` are in `${CLAUDE_PLUGIN_ROOT}/skills/next/resume.md`, under "A run that is visibly at
  work is never joined".
- **The tree** (with slots only): the slot's tree must be clean, except in S5 when the spec file is the only
  uncommitted change. Any other uncommitted path stops the run with
  `Stopped: slot <s> (<branch>) of #<n> has uncommitted files from an earlier run: <paths, at most 10, then "and <k> more">. Nothing else was changed; commit, stash or discard them and run /spec <n> again.`
  The run reports `stopped` and leaves the slot held: the slot and its files are the earlier run's.
- **The spec pull requests**: `gh pr list --state all --search "<issue> in:body" --limit 50 --json number,state,headRefName,body,autoMergeRequest`
  filtered with its own `--jq` (not piped into `jq` or `python`) to those whose head starts with
  `<git.specPrefix><N>-` and whose body's first line is `Spec for #<issue>.`.
- **No artefact**: `#<n> is at <status>, but no branch <git.specPrefix><N>-* and no pull request of it exists; nothing to continue. The maintainer moves it back to Ready.`
  (without N the branch part reads `no branch`). Nothing is changed.

Right after the picking line print `Resuming #<n> at <step>: <what was found>` (`branch <name>`, with
`, only on origin` when there is no local one; `pull request #<pr> <open | merged>`; `spec file <path> <committed |
committed unfinished | uncommitted>`; `no pull request`). The tables are read top to bottom; the first row that
matches decides. The status is read back, not set again.

At **Spec**:

| # | Found | Resumes at | Then |
|---|---|---|---|
| S1 | an open spec pull request | `the pull request` | auto-merge as in step 4, only when its `autoMergeRequest` is empty and its body does not have `Auto-merge is not enabled`; step 5 with its watch; step 6 |
| S2 | a merged spec pull request, none open | `Spec review` | step 5; step 6 |
| S3 | only closed, unmerged spec pull requests | refused: `#<n>: its spec pull request #<pr> was closed without a merge; the maintainer decides. Nothing was changed.` | |
| S4 | the branch, the spec file on it committed with the subject `docs: iteration <N> spec (#<issue>)` (the last commit that touches it), the tree clean | `the spec review` | "The spec review" from step 1 (round 0, the full `review.maxFixRounds`), then steps 4 to 6 |
| S5 | the branch, the spec file on it (committed `, unfinished`, or uncommitted in the slot that holds the branch, or without slots in the session's checkout) | `the spec writer` | the writer with the resume paragraph of its prompt, the review, steps 4 to 6 |
| S6 | the branch, no spec file on it | `the spec writer` | the writer as today, the review, steps 4 to 6 |
| S7 | no artefact | refused (no artefact, above) | |

At **Spec review**:

| # | Found | Resumes at | Then |
|---|---|---|---|
| R1 | an open spec pull request | `the pull request` | auto-merge as in S1; the comment of step 5 when it is missing; the label removal of step 5 when the issue has the label; the watch of step 5; step 6 |
| R2 | a merged spec pull request, none open | `the comment` | the comment of step 5 when it is missing; the label removal of step 5 when the issue has the label; step 6 |
| R3 | anything else | refused: `#<n> is at Spec review, but no open or merged spec pull request of it exists; the maintainer decides. Nothing was changed.` | |

Before S1 or R1 enables auto-merge on the reused pull request, it runs the two checks of step 4; when one applies it
does not enable auto-merge, prints the line and posts it once with `gh pr comment <pr> --body "<the line>"` (only when no
comment of the maintainer's login on the pull request starts with `Auto-merge is not enabled:`); the body is not
rewritten.

When R1 or R2 finds nothing to do, print `#<n>: every step of /spec is done; the spec waits for approval (PR #<pr>, <open | merged>).`
and change nothing else: no **The claim** runs and no claim comment is posted. When `<login>` is still an assignee of #<n> (the leftover of an earlier /spec that did not reach step 6), remove it with `gh issue edit <n> --remove-assignee <login>`; a failure prints `The assignment of #<n> to <login> could not be removed: <the first line of gh's message>.` When `<login>` is not an assignee, nothing is changed. The run ends there without step 6.
The assignees are read with the command of step 1 of **The claim**, `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`; another login's assignment is never removed.

A writer launched in the run writes the line `Written by the specWriter role on <model>.` as today. In S4 no writer is
launched; the line is `Written by the specWriter role in an earlier run that did not finish; resumed by /spec at the spec review.`

