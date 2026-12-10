## Resuming a story

Named by number, `/next` also takes a story at In progress or Review when its own artefacts exist (**Picking an
issue** in the `workflow` skill). N is the number in the spec's file name, found as step 2.1 finds it.

- **The implementation pull requests**: `gh pr list --state all --search "<issue> in:body" --limit 50 --json number,state,headRefName,body,autoMergeRequest,closingIssuesReferences`,
  filtered with its own `--jq` (not piped into `jq` or `python`) to those whose `closingIssuesReferences` holds the
  issue, and the part pull requests of it (a `test()` of the part title in the same `--jq`; "A story in several pull
  requests" below). The head of an open one is the story's branch whatever its name (a branch named before the iteration number
  was in it, `<git.featurePrefix><slug>`, is found this way).
- **The branch**: after `git fetch origin`, `git for-each-ref --format='%(refname:short)' refs/heads/<git.featurePrefix><N>-* refs/remotes/origin/<git.featurePrefix><N>-*`
  (a local branch and its `origin/` twin are one branch). More than one is refused:
  `#<n> has more than one branch of iteration <N>: <names, comma-separated>; the maintainer keeps one. Nothing was changed.`
  For a story in several pull requests the pattern is `<git.featurePrefix><N>-p<k>-*` of the part being made, and more
  than one is refused with
  `#<n> has more than one branch of part <k> of iteration <N>: <names, comma-separated>; the maintainer keeps one. Nothing was changed.`
  A branch only on `origin` is created locally before the take: `git branch --no-track <branch> origin/<branch>`.
- **The slot**: the busy line of `slot --status --porcelain` whose field 3 is the
  branch; field 6 is the agent state, field 9 the step, field 10 the report time.
- **No artefact**: `#<n> is at <status>, but no branch <git.featurePrefix><N>-*, no slot and no pull request of it exists; nothing to continue. The maintainer moves it back to Approved.`
  Nothing is changed. For a story in several pull requests a merged part pull request is an artefact too.

**A run that is visibly at work is never joined.** Refused, changing nothing, when the slot holding the branch is:

| Slot state (porcelain) | Line |
|---|---|
| field 6 `running` | `#<n>: slot <s> (<branch>) is running (last report <field 10>, step <field 9>); another run is working on it. Nothing was changed.` |
| field 9 `taking` | `#<n>: slot <s> (<branch>) is being taken; another run is working on it. Nothing was changed.` |
| field 9 `take-died` | `#<n>: slot <s> (<branch>) holds a take that did not finish; free it with slot --abandon <s> and run /next <n> again. Nothing was changed.` |

`stalled` and `unknown` are resumed (the threshold is `worktrees.stalledAfterMinutes`); the resume line names the
state and the last report.

Right after the picking line print `Resuming #<n> at <step>: <what was found>` (`branch <name>`, with
`, only on origin` when there is no local one; `slot <s> (<agent state>, last report <time> | no report)`;
`pull request #<pr> <open | merged>`; `no pull request`), for example
`Resuming #112 at the code review: branch feat/44-resume-stuck-issues, slot 2 (stalled, last report 2026-11-08T09:14:02), no pull request.`
For a story in several pull requests the line names the part: `Resuming #<n> at part <k> of <m>: <what was found>`,
with `part <k-1> merged (PR #<pr>)` among what was found.
The table is read top to bottom; the first row that matches decides.

| # | Found | Resumes at | Then |
|---|---|---|---|
| N1 | an open pull request that closes the issue, or for a split story an open part pull request | `Review`, or for a part that is not the last `the open part` | a part that is not the last: the scan of "A story in several pull requests" (its title and body read by `gh pr view <pr> --json title,body`), then In progress set when it is not, read back, again after a minute (the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.inProgress>" --again-after 60`), then step 7 and step 9 as for a closing one; a closing one: set Review when it is not, read it back, again after a minute (the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.review>" --again-after 60`); then **the delivered status line** of step 6 with that pull request's number, `Status: delivered in iteration <N> (PR #<pr>)` (a line already right changes nothing; a line missing, wrong or left uncommitted by a stopped run is written, checked, committed and pushed, with its red-check and rejected-push stops), in the checkout that "The checkout" of step 9 gives a resumed run (the slot that holds the branch, else `--take <branch> --issue <n> --kind story` and the report `resumed`; without slots `git switch <branch>`, the tree clean but for the spec; a take that fails stops with the take's line); a part that is not the last writes no line; step 7 only when its `autoMergeRequest` is empty and its body does not have `Auto-merge is not enabled`, and before it the line of "The criteria line" derived for row N1 (after `git fetch origin`, `git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>` in the main checkout): when it is not `<n> of <n>`, auto-merge is not enabled, the run prints `Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).` and posts it once with `gh pr comment <pr> --body "<the line>"`, only when no comment of the agent's login on the pull request starts with `Auto-merge is not enabled:` (the body is not rewritten); then step 9 (Watching the checks), with the full `review.watchChecksMinutes` and the check fix rounds the pull request's records leave; report `done` to the slot that holds its branch, if any, when the watch ends green or out of time |
| N2 | a merged one that closes the issue, none open; for a split story the merged last part | refused: `#<n>: its pull request #<pr> has merged; its Closes sets Done. Nothing was changed.` | |
| N2a | a split story, the issue open, parts 1 to k-1 merged, none open | `part <k> of <m>` | In progress set when it is not, read back (the step call `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s>] --status "<board.statuses.inProgress>"`); N3 on part k's pull requests; then the branch of part k: none, step 2.2 (the take of the part's branch) and steps 3 to 9; one, N5 to N9 on it. A merged part above an unmerged one is refused: `#<n>: part <j> of <m> has merged (PR #<pr>) but part <k> has not; the maintainer decides. Nothing was changed.` |
| N3 | only closed, unmerged ones | refused: `#<n>: its pull request #<pr> was closed without a merge; the maintainer decides. Nothing was changed.` | |
| N4 | at Review, none of the above | refused: `#<n> is at Review, but no pull request of it is open; the maintainer decides. Nothing was changed.` | (N2a is read first, so a split story at Review with an earlier part merged is resumed there) |
| N5 | the branch in a slot that is visibly at work (above) | refused (the table above) | |
| N6 | the branch, in a stalled, unknown or `done` slot, or in no slot | `the slot` | the slot (below), then N7 to N9 on what the branch holds |
| N7 | the slot's tree not clean | refused: `Stopped: slot <s> (<branch>) of #<n> has uncommitted files from an earlier run: <paths, at most 10, then "and <k> more">. Nothing else was changed; commit, stash or discard them and run /next <n> again.` (report `stopped`) | |
| N8 | no commit on the branch (`git -C <slot> log origin/<git.baseBranch>..HEAD` empty) | `the tester` | step 3 as today, then steps 4 to 9; with an entry `Tests not yet in a checkpoint of #<issue>` (its whole message, "The checkpoints") in `git -C <slot path> stash list` refused, changing nothing: `#<n> has a stash entry "Tests not yet in a checkpoint of #<issue>" but no commit on its branch; the maintainer pops or drops it. Nothing was changed.` (the tester would write the tests again, so the entry is neither popped nor left beside a second one) |
| N9 | commits on the branch | `the code review`, or `criterion <k'> of <c>` after a checkpoint | "The checkpoint resume" (below), the tester's files (below), then the criterion launches from `<k'>` when it found one, then "The code review" from step 1 (round 0, the full `review.maxFixRounds`), steps 4 to 9 |
| N10 | no artefact | refused (no artefact, above) | |

**The slot** (N6). A slot that holds the branch (stalled, unknown or `done`) is reused as it is: no take. Otherwise the
branch is taken with `--take <branch> --issue <n> --kind story`, `<n>` the story's issue number (the take switches to
the existing local branch); a `Behind: ` line of that take is passed on as **A take behind the base** in **Parallel
work** (`workflow` skill) says. Without
slots, the session's checkout is switched to it (`git switch <branch>`, the tree clean). Right after, report the step
`resumed` (role `session`) to the slot, so that it shows `running` again; from there every step is reported as today.
Then post **the claim comment** (step 5 of **The claim** in the `workflow` skill).
A take that fails because the branch is checked out elsewhere stops with the take's line, as every failed take does.

**The checkpoint resume** (N9), three steps before "The code review", in this order:

1. **The stash.** The entries whose whole message is `Tests not yet in a checkpoint of #<issue>` ("The checkpoints")
   in `git -C <slot path> stash list`, left by a clean stop or by a launch or session that died between its stash and
   its pop:
   - with one entry, pop it, `git -C <slot path> stash pop stash@{<n>}`;
   - with more than one, refuse, changing nothing:
     `#<n> has more than one stash entry "Tests not yet in a checkpoint of #<issue>"; the maintainer keeps one. Nothing was changed.`;
   - when the pop fails, stop with the line of "The checkpoints" (`Stopped: the stash "Tests not yet in a checkpoint of #<issue>" could not be put back: ...`).

   `<tester files>` are the test paths of the branch's diff (as below) plus the popped paths; rule 1 of "The tester's
   files" records them, round 0. The code review's prompt lists the popped ones as not committed.
2. **The verdicts.** `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD`: each subject matching
   the pattern of "The criteria line" ("How it is derived", in SKILL.md) records criterion `<k>` as met or not met,
   a later subject of the same `<k>` replacing an earlier one. These are the earlier run's results per criterion. A
   criterion of the run that is met neither there nor by this run makes the run partial (steps 7 and 8), and at step 5
   the uncommitted tester files are its `unmet:` paths. Without such a subject the run resumes as today.
3. **Where.** When HEAD's subject matches and the run has a criterion after HEAD's `<k>` in its order, the run resumes
   at `criterion <k'> of <c>`, the first such criterion, whether `<k>` was met or not: a clean stop comes only after a
   criterion's last launch. The criterion launches go on from `<k'>`, with `not known (resumed run)` for the tester's
   `Criteria` lines. Then come "The code review" from step 1 and steps 4 to 9. A HEAD that is not a checkpoint, or
   whose criterion is the run's last, resumes at the code review as today.

The resume line is then `Resuming #<n> at criterion <k'> of <c>: <what was found>`; for a part it is
`Resuming #<n> at part <p> of <m>, criterion <k'> of <c>: <what was found>` (`<p>` the part's number). "How verified"
begins with the block below, with "at the code review" replaced by "at criterion <k'> of <c>", and the line under
`Closes #<issue>` is
`Written by the implementer role on <model>, criteria before <k'> in an earlier run that stopped at a checkpoint.`

**The tester's files in a resumed code review** (N9). The dead run's `<tester files>` are not known. Take as
`<tester files>` every path of `git -C <slot> diff --name-only origin/<git.baseBranch>...HEAD` that is a test path by
the `Test paths:` line of "The tester", record `<tester blobs>` and `<tester originals>` for them by rule 1 of "The
tester's files" (round 0), and from there guard them as today. The code review's prompt lists them as committed. "How
verified" begins, instead of the tester's block, with:

```
Resumed by /next at the code review; the earlier run's tester result is not known. Tests on the branch:
- <path>, one per line
```

and the line under `Closes #<issue>` is `Written by the implementer role in an earlier run that did not finish; resumed by /next at the code review.`,
followed by `Fix rounds by the implementer role on <model>.` when this run launched the implementer. A stash entry whose
message is `Unmet tests for #<issue>: <title>` (`git stash list`) is named in the final message and in "How verified" as
`- set aside by an earlier run: stash "<message>"`; it is not popped.

