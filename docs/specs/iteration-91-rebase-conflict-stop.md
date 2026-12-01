# Iteration 91: a rebase conflict outside the changelog aborts the rebase, opens a draft pull request and labels the issue blocked

Status: delivered in iteration 91 (PR #455)

Story #146 of epic #107 (hardening from the code review of 0.2.0, finding MD-S9). When `/next` (step 5) or `/fix`
(step 6) rebases the branch on `origin/<git.baseBranch>` and the rebase stops on a conflict that is not the
CHANGELOG conflict `/next` already resolves, the run follows one new rule, **A rebase conflict**, in the `workflow`
skill. It lists the conflicting files and aborts the rebase. Then it pushes the branch as it was before the rebase,
opens the pull request as a draft with a line that withholds auto-merge, comments the files on the issue, labels the
issue `blocked` and stops with the slot taken. A draft that closes the issue is an open closing pull request, so the
run sets Review as the status table says; the issue stays labelled `blocked`. `/init` gets the two allow rules the
abort needs. Files that change:
`skills/workflow/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/init/SKILL.md`, `README.md`,
`tests/lint.sh`, the new `tests/test-rebase-conflict.sh`, `tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- **Not a story trigger.** The three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no, because the status flow is unchanged: a closing pull
    request that opens sets Review, and the draft is one (decision 6). A part that is not the last stays In progress by
    decision record 0005. The eight statuses, their order and who sets each stay as they are, so no decision record is
    needed.
  - *A new, renamed or removed config key*: no. The rule reads `git.baseBranch`, `iterations.changelog` and
    `git.mergeFlags`, which exist. The label `blocked` is the one `/init` creates and the breach already uses. The
    schema, the example config and the README configuration table do not change.
  - *A change to the slot marker format*: no. No script changes. The run reports the existing step `stopped`.
    **Compatible** holds.
- **Bash only, Config-driven, Generic, Fixed flow.** The new test is bash. It runs in bash on Linux and macOS and in
  Git Bash on Windows, and reads only text. The skills put no project value in their text (the label `blocked` is the
  fixed name that the breach rule already uses). No word of the private word list is used. The eight statuses and who
  sets them stay.
- **The manual check applies.** `skills` is in `verification.manualCheckPaths`, and `skills/workflow/SKILL.md`,
  `skills/next/SKILL.md`, `skills/fix/SKILL.md` and `skills/init/SKILL.md` change. Nothing under `agents` or `hooks`
  changes. Its steps are at the end of Tests.
- **Shells and smoke steps.** No script in `scripts/` changes, so no smoke step is added. The new text test runs in
  the bash smoke-test job and the Git Bash parts like every `add bash` line of `tests/check.sh` (iteration 70: the step
  list is the only list, so `.github/workflows/ci.yml` does not change).
- **Hot file.** `skills/workflow/SKILL.md` is in `parallel.hotFiles`. This story changes it, so it is not paired with
  another task that changes that file.

## Facts this rests on

Read on commit `87f8c92` (main, 2026-12-01). The finding still holds.

- `skills/next/SKILL.md` step 5 (from line 121) runs `git -C <slot path> rebase origin/<git.baseBranch>`, and has a
  rule only "on a CHANGELOG conflict (an entry an earlier run committed)": keep both entries in iteration order,
  `git -C <slot path> add <iterations.changelog>`, `git -C <slot path> rebase --continue`. It has no rule for a
  conflict in any other file.
- `skills/fix/SKILL.md` step 6 (line 66) runs the same rebase and says "after a conflict,
  `git -C <slot path> add <the files>` and `git -C <slot path> rebase --continue`". So every conflict is resolved
  silently, in any file, by an agent that judges the fix of the conflict alone. Bugs carry no CHANGELOG entry.
- `skills/spec/SKILL.md` has no rebase (no line contains `rebase`). The spec branch starts from
  `origin/<git.baseBranch>` and changes only the spec.
- `skills/workflow/SKILL.md` line 441, under **Parallel work**: "Rebase on the base branch before the PR." That is
  its only rebase rule. **CI and merging** lists when auto-merge is withheld. **The pause and the limits** gives the
  breach (comment, label `blocked`, no status set, slot taken, nothing reverted). **Watching the checks** gives the
  hand-over (comment, label `blocked`, status left, slot taken). Point 5 of the gate runs "before every push, before
  every pull request is opened".
- `agents/worker.md` describes itself as able to "resolve a docs-only merge conflict". No skill launches it for a
  conflict.
- `skills/init/SKILL.md` **Run permissions** allows `Bash(git rebase origin/<B>)` and `Bash(git rebase --continue)`
  (A, 15 rules), and `Bash(git -C <S> rebase origin/<B>)` and `Bash(git -C <S> rebase --continue)` (B, 22 per slot).
  It allows no `rebase --abort`, so an unattended run would be asked, and refused, at the abort. The count is
  `22 + 22 × worktrees.slots` (66 for 2 slots, 110 for 4). `README.md` line 162 states the same count, and lines 153
  and 157 name the rebase commands. `tests/lint.sh` ("init installs the run permissions") lists every rule.
- Neither `scripts/guard.sh` nor `/init`'s deny rules match `rebase`.
- The status table of `skills/workflow/SKILL.md` (line 63) has Review set by "the agent, when that PR opens", for "the
  PR that closes the issue". After opening such a pull request the agent sets Review again once the link has
  registered (docs/decisions/0005).
- `/next` row N1 matches any open pull request that closes the issue, draft or not. It sets Review, writes the
  delivered status line, runs step 9 (the watch), and skips step 7 when the pull request's body has
  `Auto-merge is not enabled`. **CI and merging** puts
  that line "where the skill says why auto-merge was withheld (the pull request body at creation)".
- Earlier specs and decisions that this spec does not contradict:
  - Decision record 0005 and iteration 82: a part that is not the last stays In progress, and only the closing pull
    request sets Review.
  - Iteration 86: step 5's order and its stop lines. The conflict stop comes before the CHANGELOG entry, the check and
    the commit, so none of them happens.
  - Iteration 43: `/init` writes one rule per command the skills type.
  - Iteration 44: every resumed step is idempotent.

## Decisions

1. **What "a conflict outside the changelog" is.** A rebase stops on a conflict when
   `git -C <slot path> diff --name-only --diff-filter=U` lists at least one path. `/next` resolves only one case by
   its existing rule: the list is exactly the one path `iterations.changelog`. Any other list, with or without that
   path, is **a rebase conflict**. The rule is checked at every stop of the rebase, so a CHANGELOG conflict resolved
   at one commit and a conflict in another file at a later commit is a rebase conflict too. The abort then also undoes
   the CHANGELOG resolution. In `/fix` every conflict is a rebase conflict: a bug carries no CHANGELOG entry, and the
   current "add the files and continue" sentence is removed. A rebase that stops with no unmerged path is not this
   story's case (Not done).
2. **Where the rule lives.** It is one paragraph, **A rebase conflict**, in **CI and merging** of the `workflow` skill,
   right before **Watching the checks**. The bullet "Rebase on the base branch before the PR." under **Parallel work**
   gets ` A conflict: **A rebase conflict** in **CI and merging**.` added. `/next` step 5 and `/fix` step 6 each name
   the rule where they rebase, with its commands written out in their slot form, as they already write
   `git -C <slot path> rebase origin/<git.baseBranch>`. `/spec` does not change, because it does not rebase.
3. **The steps of A rebase conflict**, in this order. Without slots, every command runs in the session's checkout
   without `-C <slot path>`. The gate's point 5 runs before the push and before `gh pr create`, as for every push and
   every pull request.
   1. **The files.** `<files>` is the output of `git -C <slot path> diff --name-only --diff-filter=U`, taken before
      the abort. Each path is in backticks, in git's order, joined with `, `. With more than 20 paths, the first 20
      are followed by `and <k> more`.
   2. **The abort.** `git -C <slot path> rebase --abort`. The branch and the tree go back to the commit they were on
      before the rebase. Nothing is resolved, added, committed or continued. A failing abort skips 3 to 5 and uses the
      tail `abort failed` (rule 4).
   3. **The push.** `git -C <slot path> push -u origin <branch>`, never forced. The branch is the one the producer
      committed, not rebased. A rejected push skips 4 and 5 and uses the tail `push rejected`.
   4. **The scan**, only for a part that is not the last: the scan of "A story in several pull requests" in `/next`,
      as before `gh pr create` today, with the draft's title and body. A hit, or exit 2, skips 5 and uses the tail
      `no pull request` with the scan's reason (`<where> says "<text>"`, or its standard error on one line).
   5. **The draft pull request.** `gh pr create --draft`, with the title and the body that the skill's next step would
      give the pull request (`/next` step 6, `/fix` step 6), and with one line added as the body's first line, above
      `Closes #<issue>`, `Part of #<issue> (part <k> of <m>).` or `Fixes #<issue>`:
      `Auto-merge is not enabled: rebasing <branch> on origin/<git.baseBranch> conflicts in <files>; the rebase was aborted, so this draft is not rebased and nothing was resolved.`
      The body goes to `--body-file -` from a quoted here-document, as for a part (`NIGHTMILL_PR_EOF`; a body with a
      line equal to that word uses the tail `no pull request` with the reason `the body has a line NIGHTMILL_PR_EOF`).
      `<pr>` is the number at the end of the URL that `gh pr create` prints. A failing `gh pr create` uses the tail
      `no pull request` with the first line of gh's message. `/next` writes no delivered status line and no
      CHANGELOG entry, and runs no check (decision 7). Step 7 (auto-merge), step 8 and step 9 (the watch) do not run.
      `/fix` does not run its auto-merge part or its step 7. Once the draft is open, the run sets the status of
      decision 6.
   6. **The comment**, posted once with `gh issue comment <issue> --body-file -` from a quoted here-document
      (`NIGHTMILL_COMMENT_EOF`), only when no comment of the agent's login (`gh api user --jq .login`) on the issue
      starts with `Stopped by a rebase conflict: rebasing <branch> `:
      `Stopped by a rebase conflict: rebasing <branch> on origin/<git.baseBranch> conflicts in <files>. <tail> Labelled blocked; the slot is left as it is for the maintainer.`
      A failing comment prints `The comment could not be posted: <the first line of gh's message>.`, and the run
      goes on.
   7. **The label.** `gh issue edit <issue> --add-label blocked`. When it fails, print
      `The label blocked could not be added: <the first line of gh's message>; /init creates it.` and go on. A
      `blocked` label that is already there is not added again and not removed.
   8. **The stop.** Report `stopped` to the slot, print
      `Stopped: rebasing <branch> on origin/<git.baseBranch> conflicts in <files>. <tail> Labelled blocked; the slot is taken.`
      and end the run (in `/fix all`, end that bug only: decision 8).
4. **The tails**, each one sentence that ends with a full stop:
   - draft: `The rebase was aborted and nothing was resolved; draft PR #<pr> holds the branch as it was before the rebase, without auto-merge.`
   - push rejected: `The rebase was aborted and nothing was resolved; the push of <branch> was rejected (<first line of git's message>), so no pull request was opened.`
   - no pull request: `The rebase was aborted and nothing was resolved; <branch> is pushed, but no pull request was opened: <the reason>.`
   - abort failed: `The rebase could not be aborted (<first line of git's message>); the slot holds it as git left it, and nothing was pushed.`
5. **Auto-merge is never enabled for the draft** (criterion 3). `/next` and `/fix` do not reach their auto-merge
   steps after the stop. The body's first line starts with `Auto-merge is not enabled:`, so a later `/next <n>`
   that finds the draft at Review reaches row N1 and skips step 7 by N1's existing rule, whether the pull request is
   still a draft or marked ready. No new resume row is needed. **CI and
   merging** adds to its list of cases that withhold auto-merge: "is a draft after a rebase conflict (**A rebase
   conflict**)". The paragraph **A rebase conflict** says it in one sentence after step 5:
   `No auto-merge step runs for the draft: the maintainer resolves the conflict, marks the draft ready, removes the label blocked and merges it.`
   The paragraph names no merge command, so it never tells the agent to run `gh pr merge`. Why: the branch is not
   rebased on the base branch and no agent has judged the resolution, so CI's green says nothing about the merged
   result. What the maintainer does later is reasoning here, not text of the paragraph: they resolve the conflict on
   the branch, push, run `gh pr ready <pr>`, remove the label, and merge with `gh pr merge <pr> <git.mergeFlags>`, or
   enable auto-merge by hand. No skill does that for them.
6. **The status.** The draft that carries `Closes #<issue>` or `Fixes #<issue>` is an open pull request that closes
   the issue, so the run sets Review as the status table says ("the agent, when that PR opens"): it sets Review, reads
   it back, and sets it again after a minute, like any closing pull request (docs/decisions/0005). This holds for
   `/next` and `/fix`. The issue stays labelled `blocked`, which tells the maintainer the Review is not a finished
   delivery. A draft for a part that is not the last (`Part of #<issue> ...`) leaves the story at In progress, read
   back and set again after a minute when it moved, as for every earlier part by decision record 0005. When the stop
   comes before a pull request opens (the tails `push rejected`, `no pull request` and `abort failed`), no status is
   set: the story or bug stays at In progress, as the breach and the hand-over leave the status.
7. **No check before the draft.** The abort returns the branch to the commit the producer's last check passed on
   (its `Check:` line), and the session commits nothing after it. So the check that the workflow asks for before
   every pull request has run on exactly this branch. `/fix` step 6 opens its pull request on the fixer's check in the
   same way today. CI runs on the draft. The set-aside unmet tests of `/next` stay in their stash.
8. **`/fix all`.** A rebase conflict ends that bug only, and the run goes on. The bug's slot is held. It reported
   `stopped`, not `done`, so "Freeing the slot once the PR is open" does not free it. The final table gets the row
   `| #<n> <title> | stopped | #<pr>, draft, auto-merge off: rebase conflict | <s> held | rebase conflict in <files> | <...> |`
   (`-` in the PR column for every tail but `draft`), counted under `<c> stopped`. "Freeing the slot once the PR is
   open" gets the sentence `A bug stopped by a rebase conflict holds its slot.`
9. **The two allow rules.** `/init` **Run permissions** A gets `Bash(git rebase --abort)` after
   `Bash(git rebase --continue)` (16 rules), and B gets `Bash(git -C <S> rebase --abort)` after
   `Bash(git -C <S> rebase --continue)` (23 per slot). **Count** becomes `23 + 23 × worktrees.slots` rules and one
   directory: 69 rules for 2 slots, 115 for 4. The README's run-permissions list says `git rebase origin/<base>`,
   `--continue` and `--abort` (line 153), and "the rebase and its abort" in the slot item (line 157). Its count
   sentence (line 162) becomes `23 + 23 × worktrees.slots` rules (69 for 2 slots). Without these rules an unattended
   run cannot abort, and the rebase stays half-finished. Iteration 43 requires one rule per command a skill types,
   so the rules are part of this story. A project gets the rules by running `/init` again, which adds only the
   missing ones.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The skill aborts the rebase, pushes the branch as it is and opens the PR as a draft | Decisions 1 to 3 (steps 1 to 5), 4, 7 and 9: the files are listed, `rebase --abort`, `push -u origin <branch>` never forced, `gh pr create --draft`; the tails when one step fails |
| 2 | It comments the conflicting files on the issue and labels it `blocked` | Decision 3, steps 6 to 8: the comment once, with `<files>`; `gh issue edit <issue> --add-label blocked`; decision 6: Review for a closing draft as the status table says, the label stays |
| 3 | Auto-merge is not enabled for that PR | Decisions 3.5 and 5: no auto-merge step runs; the body's first line `Auto-merge is not enabled: ...` keeps a resumed `/next` at N1 from enabling it (N1's existing rule); **CI and merging** lists the case |

## Tests

`tests/test-rebase-conflict.sh`, a new bash test. It uses `set -uo pipefail`, runs from the repository root and has
no `| grep -q`: it matches with `case` on joined text (newlines to spaces, runs of spaces made one), as
`tests/test-next-status-line.sh` does. Its sections:

- **The rule** is the text of `skills/workflow/SKILL.md` from the line that starts `**A rebase conflict.**` to the
  line before `**Watching the checks.**`.
- **Next step 5** is the region of `skills/next/SKILL.md` from `## 2. Implement the approved story`, from the first
  line starting `5. ` to the line before the first line starting `6. `.
- **Fix step 6** is the text of `skills/fix/SKILL.md` from the line starting `6. **Push, then open a PR.**` to the
  line before the line starting `7. `.

A section whose start line is missing is empty, and every assertion on it fails, the "does not contain" ones too.
"Before" compares the offsets of first occurrences (`${text%%"$s"*}`), and a missing string fails. The test prints
one `FAIL:` line per broken assertion and exits 1 when any failed, else prints `OK` and exits 0.

- Criterion 1, `rule order`: in the rule, `diff --name-only --diff-filter=U` comes before `rebase --abort`, which
  comes before `push -u origin <branch>`, which comes before `gh pr create --draft`.
- Criterion 1, `next names the rule`: next step 5 contains `**A rebase conflict**` and
  `git -C <slot path> rebase --abort`. It still contains `add <iterations.changelog>` (the CHANGELOG rule stays).
- Criterion 1, `fix names the rule`: fix step 6 contains `**A rebase conflict**` and
  `git -C <slot path> rebase --abort`, and does not contain `add <the files>` (the silent resolution is gone).
- Criterion 1, `abort allowed`: `skills/init/SKILL.md` contains `Bash(git rebase --abort)`,
  `Bash(git -C <S> rebase --abort)` and `23 + 23 × worktrees.slots`. `README.md` contains `23 + 23 × worktrees.slots`
  and does not contain `22 + 22 × worktrees.slots`.
- Criterion 2, `comment and label`: the rule contains `Stopped by a rebase conflict: rebasing <branch> on origin/<git.baseBranch> conflicts in <files>.`,
  `gh issue comment <issue> --body-file -` and `gh issue edit <issue> --add-label blocked`. The comment command comes
  before the label command.
- Criterion 3, `auto-merge withheld`: the rule contains
  `Auto-merge is not enabled: rebasing <branch> on origin/<git.baseBranch> conflicts in <files>;` and
  `No auto-merge step runs for the draft`. No line of the rule contains `gh pr merge`, so the paragraph never
  instructs the agent to run it: the test reads the rule (its first line `**A rebase conflict.**` up to, not
  including, the line `**Watching the checks.**`, the next bold paragraph start) line by line, and fails on any line
  that matches `*"gh pr merge"*`. The maintainer's `gh pr merge <pr> <git.mergeFlags>` of decision 5 is in this spec's
  reasoning only, not in the paragraph. The **CI and merging** text of the workflow skill (from `## CI and merging` to `**Watching the
  checks.**`) contains `is a draft after a rebase conflict`. `skills/next/SKILL.md` still has, on the line starting
  `| N1 |`, `does not have \`Auto-merge is not enabled\`` (the existing rule decision 5 relies on).
- Each assertion fails on the text of `87f8c92` (none of the strings exists yet, and fix step 6 has
  `add <the files>`; the rule's region is missing, so its no-`gh pr merge` half fails too), except
  `next names the rule`'s CHANGELOG half and the N1 half of `auto-merge withheld`, which
  guard rules that stay. The implementer runs the test on the unchanged skills, sees the failures, and then sees it
  pass after the change.
- The text test checks only commands, the lines another step parses (the comment's start, which step 6 searches
  for, and the body's first line, which N1 reads) and the start of the sentence that withholds auto-merge (decision
  5). It does not check other prose: the four tails of decision 4, the
  wording of the stop line and the comment after `<files>`, and the status sentences of decision 6 are protected by
  the manual check below, not by the text test.
- `tests/lint.sh` ("init installs the run permissions"): `'Bash(git rebase --abort)'` is added to the list after
  `'Bash(git rebase --continue)'`, and `'Bash(git -C <S> rebase --abort)'` after
  `'Bash(git -C <S> rebase --continue)'`.
- `tests/check.sh`: the line `add bash test-rebase-conflict.sh` in name order (after `test-next-status-line.sh`).
  `test-rebase-conflict.sh` is added to the `map` lines of `skills/next/*`, `skills/fix/*`, `skills/workflow/*`,
  `skills/init/*` and `README.md`. The lint (a test step that no map line names fails) and `bash tests/check.sh` are
  green, and `tests/test-lint-pipefail.sh` passes on the new file.

What only the manual check can show: that an agent following the text lists the files, aborts, pushes, opens a draft,
sets Review, comments, labels and stops, and resolves nothing, and that the tails and the stop lines read as decision
3 and 4 write them.

**The manual check** (`claude --plugin-dir <a checkout of this branch>`, in a folder other than this repository,
decision record 0003):

1. In a test project with nightmill set up (`/init` run again, so the abort rules are there), an Approved story with
   an approved spec that changes one line of a file `a.txt`. Run `/next <n>` and, while the code review runs, merge a
   change to the same line of `a.txt` into the base branch.
2. After the run: `git -C <slot> status` shows no rebase in progress. The pull request is a draft (`gh pr view <pr>
   --json isDraft`). Its body's first line is `Auto-merge is not enabled: rebasing ... conflicts in \`a.txt\`; ...`.
   `autoMergeRequest` is empty. The branch's head is the implementer's last commit, not rebased.
3. The issue has the comment `Stopped by a rebase conflict: ...` naming `a.txt`, with the draft tail, and the label
   `blocked`. Its board status is Review, still Review a minute after the run. The printed stop line carries the
   draft tail. `/status` shows the slot with the step `stopped`.
4. Run `/next <n>` again: it reaches N1, and auto-merge stays off (`autoMergeRequest` is empty).
5. A CHANGELOG-only conflict (an entry for another iteration merged into the base branch meanwhile, on a story whose
   branch has its entry from an earlier run) is still resolved and continued as before.
6. For `/fix`: a bug whose fix line conflicts with a merged change the same way gives a draft `fix: ... (#<n>)`, the
   comment, the label, Review, and no auto-merge.
7. With the push made to fail (a remote branch of that name with another commit), the run prints the stop line with
   the tail `push rejected`, opens no pull request and sets no status.

## Files touched

- `skills/workflow/SKILL.md`: the new paragraph **A rebase conflict** in **CI and merging** (decisions 1 and 3 to 6,
  with decision 5's sentence `No auto-merge step runs for the draft: ...`; no line of the paragraph has `gh pr merge`);
  the case `is a draft after a rebase conflict` in the list of that section (decision 5); the added sentence of the
  **Parallel work** bullet (decision 2).
- `skills/next/SKILL.md`: step 5 names the rule after its CHANGELOG sentence ("on any other conflict, or one in more
  files than `<iterations.changelog>`, at any stop of the rebase: **A rebase conflict** in the `workflow` skill") with
  `git -C <slot path> diff --name-only --diff-filter=U` and `git -C <slot path> rebase --abort` (decisions 1, 3 and
  7). The resume table does not change.
- `skills/fix/SKILL.md`: step 6 replaces "(after a conflict, `git -C <slot path> add <the files>` and
  `git -C <slot path> rebase --continue`)" with the reference to the rule and its two commands (decision 1); the row
  and the sentence of `/fix all` (decision 8).
- `skills/init/SKILL.md`: A 16 rules with `Bash(git rebase --abort)`, B 23 per slot with
  `Bash(git -C <S> rebase --abort)`, **Count** `23 + 23 × worktrees.slots`, 69 for 2 slots, 115 for 4 (decision 9).
- `README.md`: the run-permissions list and the count sentence (decision 9).
- `tests/test-rebase-conflict.sh`: new, the text test above.
- `tests/lint.sh`: the two rules in the run-permissions list.
- `tests/check.sh`: one `add bash` line, and the name on five `map` lines.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 91 (#146): a rebase conflict in any file other than the CHANGELOG no longer leaves a half-finished rebase or a silent resolution: /next and /fix list the conflicting files, run git rebase --abort, push the branch as it was, open the pull request as a draft whose first line withholds auto-merge, set Review when that draft closes the issue, comment the files on the issue (Stopped by a rebase conflict: ...), label it blocked and stop with the slot taken; /fix no longer adds and continues past a conflict, and /fix all ends only that bug. /init allows git rebase --abort in the main checkout and in each slot (23 + 23 × worktrees.slots rules).`
- `docs/specs/iteration-91-rebase-conflict-stop.md`: the status line at delivery.

## Risks

- **A project that has not run `/init` again** has no abort rule. Interactively the abort prompts. Unattended it is
  refused, and the run stops with the tail `abort failed`, the comment and the label, so the half-finished rebase is
  at least named on the issue. The changelog bullet says to run `/init` again.
- **Review on a blocked draft.** A closing draft sits at Review with the label `blocked` (decision 6). The label and
  the draft state, not the status, show the maintainer that the delivery is not finished. Board automation that moves
  the item when the draft is linked is answered as for any closing pull request: Review is set again after a minute,
  and an earlier part's In progress is read back and set again.
- **The draft carries `Closes #<issue>` or `Fixes #<issue>`.** A maintainer who merges it as it is closes the issue.
  That is intended: merging is their decision, after the conflict is resolved.
- **A draft whose base moves further** may conflict in more files when the maintainer resolves it. The comment names
  the files at the time of the stop only.
- **A body that is longer than gh accepts** fails `gh pr create`. The branch stays pushed, and the tail
  `no pull request` names gh's message.

## Size estimate

M: about 27 changed lines in `skills/workflow/SKILL.md`, about 8 in `skills/next/SKILL.md` (step 5), about 8 in
`skills/fix/SKILL.md`, 4 in `skills/init/SKILL.md`, 3 in `README.md`, about 95 in the new test, 2 in `tests/lint.sh`,
6 in `tests/check.sh` and 1 in `CHANGELOG.md`: about 155.

## Not done

- No conflict is resolved by any agent. The worker agent's description ("resolve a docs-only merge conflict") stays
  as it is and is still delegated by no skill. Changing or using it would be a story of its own.
- A rebase that stops with no unmerged path, or that fails before it starts, is not covered.
- No new status, board column, label, config key or report step. The flow is unchanged.
- `/spec` does not change, because it does not rebase. The CHANGELOG conflict rule of `/next` stays as it is.
- No check runs before the draft (decision 7). No CHANGELOG entry or delivered status line is written for a stopped
  story.
- Nothing marks a draft ready, removes the label, or merges. `/fix` gets no resume table.
- `/next`'s resume table does not change: no row refuses a draft, and "The implementation pull requests" reads no
  new field. A resumed `/next` at the draft goes through N1 as for any closing pull request (Left).
- A conflict when the maintainer merges a pull request whose base moved after the rebase is not handled. Like today,
  GitHub shows it.

## Left

- The maintainer's call: a resumed `/next <n>` on a blocked draft reaches N1, which never enables auto-merge (the
  body's first line starts `Auto-merge is not enabled:`), but still writes the delivered status line of the spec and
  waits for the checks (step 9) on a branch that is not rebased. This story does not stop that, because the issue does
  not ask for a refusal rule. A separate story could add a resume row that refuses a draft pull request.
