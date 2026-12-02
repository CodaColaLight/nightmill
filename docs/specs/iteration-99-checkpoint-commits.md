# Iteration 99: /next commits and pushes a checkpoint after each green acceptance criterion

Status: delivered in iteration 99 (PR #485)

Story #149 of epic #107 (hardening from the code review of 0.2.0, finding MD-S15). `/next` stops handing all of a
story to one implementer that commits once at the end. It now launches a fresh implementer for each acceptance
criterion of the run, in the issue's order. That implementer makes the criterion green and commits it as one
**checkpoint commit**, whose message names the criterion. The session then pushes the branch, before any pull
request exists. After six checkpoints in one run, the stand-in for "the context is nearly used", the session stops
cleanly, says where it stopped, and `/next <n>` goes on at the next criterion. Because the branch is on `origin`
before step 5, step 5 merges the base into it instead of rebasing it (a rebased branch could only be pushed by force),
and `/init` adds the two permission rules that merge needs. Files that change: `skills/next/SKILL.md`,
`skills/workflow/SKILL.md`, `skills/init/SKILL.md`, `README.md`, the new `tests/test-checkpoints.sh`,
`tests/check.sh`, `tests/test-rebase-conflict.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- *A change to the status flow or who sets a status*: no. No status is added, set at a new point or set by someone
  else. A checkpoint push sets no status: the story stays In progress until step 6 sets Review (decision 0005 for a
  part that is not the last: In progress until its last part opens, unchanged).
- *A new, renamed or removed config key*: no. The checkpoint count (decision 7) and the length cap (decision 3) are
  fixed rules of the plugin, not values of one project, so the invariant Config-driven holds without a key.
- *A change to the slot marker format*: no. No script changes, and no new step name is reported (decision 9). The
  invariant Compatible holds.

**The manual check applies**: `skills/next/SKILL.md`, `skills/workflow/SKILL.md` and `skills/init/SKILL.md` are under
`verification.manualCheckPaths` (`skills`). Its steps are in Tests.

**Shells.** No script in `scripts/` changes, so the story needs no smoke step. The new `tests/test-checkpoints.sh` is
bash and gets an `add bash` line in `tests/check.sh`, so CI runs it in bash on Ubuntu and macOS and in Git Bash.

## Facts this rests on

Read on `spec/99-checkpoint-commits` at 01467a3 (equal to `main`) on 2026-12-02, without running anything.

- **The finding still holds.** In the implementer's prompt (`skills/next/SKILL.md`, step 3 of "Do this"), the
  implementer runs the check and commits once, "When it is green". The prompt also says "Do not push". The session
  pushes first in step 5, after the rebase. A run whose implementer dies leaves everything uncommitted in the slot.
  On resume, row N7 refuses that tree ("uncommitted files from an earlier run").
- **CI does not run on a branch without a pull request.** `.github/workflows/ci.yml` triggers on `push` to `main`
  and on `pull_request` only, so a pushed checkpoint gets no CI run. Auto-merge needs a pull request, so it cannot act
  on a checkpoint.
- **"The tester's files".** Rule 2 records `<round base>` before every launch of the implementer. Rule 4 takes a
  round back with `reset --mixed -q <round base>`, and says "nothing is pushed (nothing was pushed yet)". A tester
  file "is the tester's as a whole". The implementer leaves the file of an unmet criterion uncommitted as a whole,
  and sets it aside for the check with a stash entry it pops by message.
- **The workflow skill's commit rule.** "Run the check before every commit. Never commit red." Also: "the check or
  the affected check runs before every commit". The affected check (`slot.sh --run-check --slot <n> --affected`) may
  stand for the check before a commit.
- **The gate.** Point 5 runs before every push. `scripts/gate.sh` changes nothing, and point 4 reads `tool_uses` per
  launch. The session cannot read its own context. The only per-launch number it gets is `tool_uses`.
- **The guard.** `scripts/guard.sh` refuses a force push, a push to the base, a remote delete and every merge that is
  not `gh pr merge --auto` (line 388 judges only `gh pr merge`). `git merge` is not refused, and a plain
  `git push -u origin <branch>` of a feature branch is let through. Yet the hard rules of both skills say "Never
  merge any other way than" `gh pr merge` with `git.mergeFlags` (`skills/next/SKILL.md` line 1028,
  `skills/workflow/SKILL.md` line 754), and the workflow's says the guard refuses "any merge without `--auto`".
- **A fresh report reads running.** `slot.sh --status` shows a slot `running` while its last report, whatever the
  step (`stopped` too), is at most `worktrees.stalledAfterMinutes` old (`scripts/slot.sh` lines 687 to 690, workflow
  "Parallel work"). Row N5 refuses a `running` slot; N6 takes a `stalled` one.
- **The shared prompt.** The implementer's prompt serves the first launch, every review fix round, every check fix
  round (step 9) and the undo and dispute relaunches; each adds a paragraph at its end.
- **Step 5's rebase and the push.** Step 5 rebases on `origin/<git.baseBranch>` and then pushes with
  `git -C <slot path> push -u origin <branch>`, never forced. Once the branch is on `origin`, a rebase that moves it
  makes that push a non-fast-forward. Git rejects that push, and forcing it is forbidden.
- **The run permissions.** `/init` writes 16 rules for the main checkout and 23 per slot
  (`23 + 23 × worktrees.slots`, pinned by `tests/test-rebase-conflict.sh` lines 106 and 107). None of them is a
  `git merge` rule (`git -C <S> merge-base *` is the only one starting with `merge`).
- **Tests that pin the text this story touches.** `tests/test-next-status-line.sh` pins step 5's order
  (`rebase origin/<git.baseBranch>` before the check, the check before `commit -m "<message>"`, that before
  `push -u origin <branch>`) and "no force". `tests/test-rebase-conflict.sh` pins step 5's
  `git -C <slot path> rebase --abort`, the rule's order and the init count. `tests/lint.sh` (lines 640 to 664)
  requires a B rule for every `git -C <slot path> <subcommand>` a skill writes, plus the one-form commands
  `git -C <slot path> rebase origin/`, `git -C <slot path> push -u origin`, `-m "<message>"` and
  `scripts/slot.sh" --run-check --slot <n>`. `tests/test-resume-stuck.sh`, `test-claim.sh`, `test-approval.sh`,
  `test-slot-behind.sh` and `test-manual-check-line.sh` pin text this story does not change.
- **/fix.** The fixer also commits once after a green check (`skills/fix/SKILL.md`, the fixer's step 4). A bug has
  one regression test and no list of criteria.
- Iteration 25's manual check step 7 observed that "the first push is the session's in step 6". That was an
  observation of that iteration, not a rule. This iteration replaces it.

## Decisions

1. **One implementer launch per criterion; the session pushes.** For a run with at least one criterion (all the
   issue's acceptance criteria, or for a part the criteria of its list), step 3 launches the implementer once per
   criterion, in the issue's order, after the tester as today. Every launch is a fresh agent with the implementer's
   prompt and the paragraph of decision 4. `<k>` is the criterion's number among the issue's acceptance criteria, also
   in a part. `<c>` is the number of the issue's acceptance criteria, the `<c>` of step 2.1. The implementer commits,
   as today. The session pushes, because the gate's point 5 and the tester's files guard (rule 3) are the session's,
   and both must come before a push. A part whose list is `none` launches the implementer once as before this
   iteration: its commit names the story and is not a checkpoint.
   *Reason:* a crash or a full context in one launch loses only that launch's criterion. An undo never has to take
   back a pushed commit (decision 6).
2. **What is green and what is committed.** A criterion is green when its tests pass and the check is green. Its
   tests are the tests its `Criteria` line names: the tester's line, or, when the tester's lines are not known (a
   resumed run, decision 8), the line the launch returns for it, naming tester tests that are not committed. For a
   criterion marked `not tested`, or one with no tester test the launch can name, it is the test the launch writes
   first and watches failing. The tests of every criterion committed before must still pass.
   The launch sets aside the tester files not yet green (when there are none, it stashes and pops nothing), runs the
   check (or the affected check, which the workflow skill allows before a commit), adds, commits and pops, with the
   commands of decision 4's paragraph. The paths added
   are exactly the files this launch changed or created that are not tester files, plus every tester file whose tests
   all pass now, whole and unchanged; never `-A`, `.`, a directory, or another file. A tester file stays the
   tester's as a whole: it is committed once, at the first checkpoint at which all its tests pass. A file that also
   holds tests of a later or an unmet criterion stays uncommitted until then. The rule needs no criterion-to-file map,
   so it also holds in a resumed run. "Never commit red" holds unchanged: every
   checkpoint is committed on a green check or a green affected check. The stash message carries no issue title, so
   no text from the issue reaches the shell.
3. **The message.** The session builds both forms and passes them in the launch's paragraph. The launch uses one of
   them verbatim with `-m "<message>"`, never through a command substitution or a here-document:
   - met: `Iteration <N>: criterion <k> of <c>: <text> (#<issue>)`
   - not met: `Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)`

   `<text>` is made from the criterion's line in the issue body, without its leading `- [ ] ` or `- [x] `. Every
   character other than an ASCII letter, a digit, a space or one of `. , ; ( ) + = _ '` becomes one space.
   Runs of spaces become one, and leading and trailing spaces are removed. A text longer than 60 characters is cut to
   its first 57, trailing spaces are removed again, and `...` follows. An empty result is `(no text)`. So `"`, `$`,
   `` ` ``, `\`, `!`, `#`, `-`, `:`, `/`, line ends and every non-ASCII character are gone. The message holds nothing
   the shell expands inside double quotes, and no issue reference other than the trailing `(#<issue>)`: every form
   GitHub links (`#12`, `GH-12`, `owner/repo#12`, an issue URL) needs `#`, `-` or `:` and `/`, so a criterion's text
   cannot put a closing keyword next to an issue number, in the commit or in the squash body.
4. **The launch's paragraph.** The implementer's prompt stays word for word, so the launch of a `none` part, the
   fix rounds, the check fix rounds and the relaunches use it exactly as today. A criterion launch, and only it, gets
   this paragraph at the end of the prompt (after the undo or dispute paragraph of a relaunch); it lives in "The
   checkpoints":

   ```markdown
   This launch makes criterion <k> of <c> and no other: <the criterion, verbatim>. Its tests: <the tester's Criteria line for it | not known (resumed run): find them among the tester's files that are not committed and name them in your Criteria line>. Criteria <the numbers already committed as met, comma-separated | none> are committed on the branch. In this launch these rules replace steps 1 and 3 of "Do this", the sentences on committing and setting aside the tester's files, and the stash message "Unmet tests for #<issue>: <title>":
   1. Run the tests of this criterion and watch them fail; for a criterion marked `not tested`, or with no test of the tester, write its test first and watch it fail.
   3. Set aside every uncommitted tester file whose tests do not all pass: `git -C <slot path> stash push --include-untracked -m "Tests not yet in a checkpoint of #<issue>" -- <the paths>`, once; with no such file, run neither this stash push nor the pop below. Run the check, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n>` (or with `--affected`). When it is green, `git -C <slot path> add <each path>` (the files you changed or created, and every tester file whose tests all pass now, whole and unchanged; never `-A`, `.` or a directory), then `git -C <slot path> commit -m "<the met message>"`. When you cannot meet the criterion, commit what you wrote the same way, only on a green check, with `-m "<the not-met message>"`, and list its tester files under Left as `unmet: <path> (criterion <k>)`. Then, when you pushed it, pop that entry by its message (`git -C <slot path> stash list`, then `git -C <slot path> stash pop stash@{<n>}`). Make at most one commit; never commit red.
   ```

   "Do not push" stays. A `Result: complete` launch makes exactly one commit, with the met message. Without slots
   every command of the paragraph and of decisions 5 to 8 runs without `-C <slot path>`.
5. **The push after each checkpoint.** Before every criterion launch the session reads `git -C <slot path> stash
   list`; an entry `Tests not yet in a checkpoint of #<issue>` there (a stale one: the stash is shared by all
   worktrees) stops the run, changing nothing, with
   `Stopped: a stash entry "Tests not yet in a checkpoint of #<issue>" from an earlier run is still there; the maintainer pops or drops it. The status of #<issue> is In progress and the slot is taken.`
   So an entry found after a launch is that launch's own, and at most one entry of the message exists for an issue.
   After a launch returns, the session first puts back a set-aside the launch left (it ended between its stash and
   its pop): one entry `Tests not yet in a checkpoint of #<issue>` in
   `git -C <slot path> stash list` is popped by its message; more than one, or a pop that fails, stops with
   `Stopped: the stash "Tests not yet in a checkpoint of #<issue>" could not be put back: <more than one entry | first line of git's message>. The status of #<issue> is In progress and the slot is taken.`
   Then it checks the tester's files (rule 3) and reads the result. A launch whose result is not `failed` and whose
   one commit is checked as below is a checkpoint. The session then runs the gate (point 5, `--issue` and `--slot`) and
   `git -C <slot path> push -u origin <branch>`, never forced (without slots `git push -u origin <branch>`). Only then
   does it start a dispute exchange (rule 5) or the next launch. The checks on a launch's result:
   - `git -C <slot path> log --format=%s <round base>..HEAD` prints at most one line, and exactly one for
     `Result: complete`.
   - That line is the met message (complete) or the not-met message (partial).
   - `git -C <slot path> status --porcelain --untracked-files=all` lists only paths of `<tester files>`, already
     found unchanged by rule 3.

   When any of these fails, the run stops with
   `Stopped: the implementer returned failed: its commits are not the checkpoint of criterion <k>: <the subjects, joined with "; " | its tree has other files: <paths>>`,
   with the branch and the slot. A partial launch with no commit has nothing to push. Gate exit 1, 2 or 4 stops with
   its line, exit 3 is the breach, and either way the checkpoint stays committed in the slot, not pushed. A rejected
   push stops with the existing line
   `Stopped: the push of <branch> was rejected: <first line of git's message>. Nothing was opened; the status of #<issue> is In progress and the slot is taken.`
   (report `stopped`). A checkpoint is pushed whatever paths it touches. There is no pull request yet, so nothing can
   be auto-merged, and step 7's check of `.claude/` and `.github/` paths runs as today before auto-merge. CI does not
   run on the pushed branch (ci.yml), so the check of decision 2 is the only check a checkpoint gets until step 5's
   check and the pull request's CI. A `Result: failed` launch, or a missing block, stops with the existing line of
   "The implementer", step 3. The checkpoints pushed before it stay on `origin`.
6. **The tester's files, the undo and pushed commits.** The guard stays as it is: rule 1 records the files, rule 2
   records `<round base>` before every launch (now every criterion launch), and rule 3 checks after every launch. A
   pushed commit is never inside an undo, for two reasons. The session pushes a checkpoint only after rule 3 found
   that launch's tester files unchanged, and rule 4's reset reaches back only to the launch's own `<round base>`,
   which is at or after the last pushed checkpoint. Rule 4 gets one check of its own before step 2's reset, after step
   1. When `refs/remotes/origin/<branch>` exists,
   `git -C <slot path> merge-base --is-ancestor refs/remotes/origin/<branch> <round base>` must succeed. Otherwise the
   run stops with `Stopped: the implementer returned failed: undoing the round would take back pushed commits of <branch>`.
   Rule 4's sentence "nothing is pushed (nothing was pushed yet)" becomes "nothing is pushed (the round's commits
   were not pushed)". An undone launch counts as a fix round as today. While a round is left, the same criterion is
   launched again with the paragraph "The previous round changed the tester's files ...". A dispute (rule 5) is
   exchanged after the launch's checkpoint was pushed and counts as a fix round. Then the same criterion is launched
   again with "The tester has answered the dispute", so one criterion can have a not-met checkpoint followed by a met
   one. Fix rounds of the code review and of the checks are not checkpoints: their commits name the story as today
   and are pushed where they are today (step 5, step 9, the extra round). Their `<round base>` is after the last
   checkpoint, so their undo takes back only unpushed commits.
7. **"The context is nearly used": six checkpoints per run.** The session cannot measure its own context, and an
   implementer's context is now bounded by one criterion. The stand-in is a fixed count. A run that has pushed 6
   checkpoints (met or not met, a relaunched criterion's included) stops cleanly when its next step is the first
   launch of a criterion of the run: after the last push and after the dispute exchanges and relaunches of the
   criterion just pushed (rules 4 and 5), never between them. It runs, in order:
   1. `git -C <slot path> stash push --include-untracked -m "Tests not yet in a checkpoint of #<issue>" -- <every path git -C <slot path> status --porcelain --untracked-files=all lists>`.
      These paths are only tester files, unchanged, by decision 5's check. With no path, no stash push runs.
   2. Report `stopped`.
   3. Print
      `Stopped: checkpoint after criterion <k> of <c> of #<issue>: this run pushed 6 checkpoints, the most one run makes before its context is nearly used. <branch> is pushed at <short hash>; <the tester's tests not yet committed are set aside in stash "Tests not yet in a checkpoint of #<issue>" | no test is set aside>. The status of #<issue> is In progress and the slot is taken; /next <issue> goes on at criterion <the next criterion's number> <once slot <s> reads stalled, <worktrees.stalledAfterMinutes> minutes after this line | now (no slot)>.`

   No pull request, no status change, no comment. The slot stays taken. Its last report, `stopped`, is fresh, so
   `/status` shows it `running` and row N5 refuses a `/next <issue>` until `worktrees.stalledAfterMinutes` has passed;
   then it reads `stalled` and N6 takes it. No rule of the resume changes for this. *Reason for 6:* a story of up to
   six criteria runs in one session as before. A larger one is split at a known point, and the spec size limit (iteration 71) already pushes larger
   stories into parts. The count is plain text and testable. A key would be a story trigger and is not needed.
8. **Resuming after a checkpoint.** Row N9 gets three steps before "The code review", in this order. Row N8 (no
   commit) with an entry `Tests not yet in a checkpoint of #<issue>` in `git -C <slot path> stash list` refuses,
   changing nothing:
   `#<n> has a stash entry "Tests not yet in a checkpoint of #<issue>" but no commit on its branch; the maintainer pops or drops it. Nothing was changed.`
   (the tester would write the tests again, so the entry is neither popped nor left beside a second one).
   1. **The stash.** The entries `Tests not yet in a checkpoint of #<issue>` (`git -C <slot path> stash list`), left
      by a clean stop or by a launch or session that died between its stash and its pop:
      - with one entry, pop it, `git -C <slot path> stash pop stash@{<n>}`;
      - with more than one, refuse, changing nothing:
        `#<n> has more than one stash entry "Tests not yet in a checkpoint of #<issue>"; the maintainer keeps one. Nothing was changed.`;
      - when the pop fails, stop with decision 5's line.

      `<tester files>` are the test paths of the branch's diff (as N9 takes them) plus the popped paths; rule 1
      records them, round 0. The code review's prompt lists the popped ones as not committed.
   2. **The verdicts.** `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD`: each subject
      matching `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: ` records criterion `<k>` as met
      or not met, a later subject of the same `<k>` replacing an earlier one. These are the earlier run's results per
      criterion (decision 9). A criterion of the run that is met neither there nor by this run makes the run partial
      (steps 7 and 8), and at step 5 the uncommitted tester files are its `unmet:` paths. Without such a subject the
      run resumes as today.
   3. **Where.** When HEAD's subject matches and the run has a criterion after HEAD's `<k>` in its order, the run
      resumes at `criterion <k'> of <c>`, the first such criterion, whether `<k>` was met or not: a clean stop comes
      only after a criterion's last launch (decision 7). The criterion launches go on from `<k'>`, with
      `not known (resumed run)` for the tester's `Criteria` lines (decision 2 defines their tests). Then come "The
      code review" from step 1 and steps 4 to 9.

   The resume line is `Resuming #<n> at criterion <k'> of <c>: <what was found>`; for a part it is
   `Resuming #<n> at part <p> of <m>, criterion <k'> of <c>: <what was found>` (`<p>` the part's number). "How verified" begins with N9's
   block, with "at the code review" replaced by "at criterion <k'> of <c>". The line under `Closes #<issue>` is
   `Written by the implementer role on <model>, criteria before <k'> in an earlier run that stopped at a checkpoint.`
   A HEAD that is not a checkpoint, or whose criterion is the run's last, resumes at the code review as today.
9. **The implementer's result block and the reports.** No line is added to the block. Per launch, `Criteria:` holds
   the line of its criterion, and `Commits:` holds its one checkpoint. The session keeps each launch's block. The pull
   request takes the `Criteria` line of the last launch of each criterion, and the `Check:` and `New check steps:` lines of the last launch.
   Step 5's set-aside and "How verified" take the `unmet:` paths and open `Disputes:` of every criterion that has no
   met checkpoint at the end (step 5's "its last result counts" becomes "for each criterion, the last launch of it
   counts", with the verdicts decision 8 rebuilds). The run is partial when a criterion of the run has no met
   checkpoint, and steps 7 and 8 apply as for `Result: partial` today. **The code review runs once**, after the last
   criterion's last launch, as it ran once after the one launch before: the sentence "The code review runs after every
   result of the implementer that is not undone and not answered by a dispute exchange" (line 806) becomes "The code
   review runs after the result of the last criterion launch (for a part whose list is `none`, its one launch) and
   after the result of every fix round of the code review, every check fix round and the extra round, each when it
   is not undone and not answered by a dispute exchange. A relaunch of a criterion after an undo or a dispute counts
   against `review.maxFixRounds` but is not one of these rounds: it ends with that criterion's checkpoint, and the
   code review waits for the last criterion's last launch", and "so the last result is always reviewed and a story is
   still reviewed at most `1 + review.maxFixRounds` times" stays. Reports are unchanged: `implement` before each launch, and the
   implementer's `tests`, `code`, `check` and `commit` inside it. No new step name is reported (no slot marker change).
10. **Step 5 merges a branch already pushed.** After `git fetch origin`, when
    `git -C <slot path> rev-parse -q --verify refs/remotes/origin/<branch>` prints a hash, step 5 runs
    `git -C <slot path> merge --no-edit origin/<git.baseBranch>` instead of the rebase. A branch not on `origin` is
    rebased as today, so the rebase sentence stays first in step 5. A conflict in exactly `<iterations.changelog>`
    is resolved as today (both entries in iteration order, `git -C <slot path> add <iterations.changelog>`), then
    `git -C <slot path> commit --no-edit`. That commit keeps git's own merge message, which holds no text from the
    issue. Any other conflict is **A rebase conflict** with `git -C <slot path> merge --abort` as its abort, its
    steps and lines unchanged (they say "rebasing", and the comment's de-duplication prefix stays the same). Without
    slots the same commands run without `-C <slot path>`. In the workflow skill:
    - "Parallel work" says "Rebase on the base branch before the PR, or merge it into a branch already pushed
      (`/next` step 5)".
    - **A rebase conflict** gets one sentence: "In `/next` step 5 a branch already pushed is merged, not rebased:
      the abort is `git -C <slot path> merge --abort`; the steps and lines are the same."
    - **A take behind the base**: "the rebase before the pull request is unchanged" becomes "the rebase (or the
      merge, `/next` step 5) before the pull request is unchanged".
    - The hard rules: "Never merge any other way than with `git.mergeFlags`" becomes "Never merge a pull request any
      other way than with `git.mergeFlags` (`/next` step 5's `git merge` of the base into a branch already pushed
      merges no pull request)". The sentence on the guard keeps "any merge without `--auto`": it is the guard's own
      wording, shared with `scripts/guard.sh`, `skills/init/SKILL.md`, the README and the refusal pinned by
      `tests/test-guard-rules.sh`, and the guard, which judges only `gh pr merge` and the API merge, does not change.

    In `skills/next/SKILL.md` the hard rule "Never merge any other way than `gh pr merge <pr> <git.mergeFlags>`"
    becomes "Never merge a pull request any other way than `gh pr merge <pr> <git.mergeFlags>`", followed by "The one
    other merge is step 5's `git merge --no-edit origin/<git.baseBranch>` into the story's own branch, already pushed;
    it merges no pull request." The guard needs no change: it judges only `gh pr merge` and the API merge.
    *Reason, against the smaller design* (no rebase and no merge of a pushed branch, no init rules): a CHANGELOG
    entry beside one merged meanwhile would then conflict in the pull request, and auto-merge would wait for a hand.
11. **The run permissions.** `/init` adds `Bash(git merge --no-edit origin/<B>)` and `Bash(git merge --abort)` to A
    after its rebase rules, and `Bash(git stash pop *)` after `Bash(git stash push *)` (A had no pop, and a run without
    slots now pops after every criterion): 16 becomes 19 rules. B gets `Bash(git -C <S> merge --no-edit origin/<B>)`
    and `Bash(git -C <S> merge --abort)` after the rebase rules (23 becomes 25). The count becomes
    `26 + 25 × worktrees.slots`: 76 rules for 2 slots, 126 for 4. The README's run-permissions list names the merge,
    its abort and the stash pop, and gives the new count.
12. **/fix is out.** The story names `/next`. A bug has one regression test and no criteria to checkpoint, so
    `/fix`'s fixer still commits once.
13. **One pull request.** The changes depend on each other: the push needs step 5's merge and the init rules, and
    the resume needs the stop.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | After each acceptance criterion that is green, the skill commits and pushes the branch | Decisions 1, 2, 4, 5, 6, 9, 10, 11 |
| 2 | The commit message names the criterion | Decision 3 (with 4) |
| 3 | When the context is nearly used, the skill stops cleanly after a checkpoint and says where it stopped | Decisions 7 and 8 |

## Tests

A new `tests/test-checkpoints.sh` (bash, text joined as in `test-resume-stuck.sh`, an `add bash` line and the map
lines for `skills/next/*`, `skills/workflow/*`, `skills/init/*` and `README.md` in `tests/check.sh`). The sentences
around the pinned strings are the code reviewer's to judge.

- Criterion 1, section `== a checkpoint per criterion`. `skills/next/SKILL.md` contains:
  - `This launch makes criterion <k> of <c> and no other`
  - `Tests not yet in a checkpoint of #<issue>`
  - `scripts/slot.sh" --run-check --slot <n>`
  - `git -C <slot path> push -u origin <branch>`
  - `run neither this stash push nor the pop below`
  - `from an earlier run is still there; the maintainer pops or drops it`
  - `The code review runs after the result of the last criterion launch` and `is not one of these rounds`

  The test also checks the order inside the new section **The checkpoints**: the launch paragraph before `point 5`,
  and that before the push. It checks that "Do this" step 3 still has `a message that names the story` (the shared
  prompt is unchanged).
- Criterion 1, section `== the push never takes back a pushed commit`. `skills/next/SKILL.md` contains
  `git -C <slot path> merge-base --is-ancestor refs/remotes/origin/<branch> <round base>` and
  `undoing the round would take back pushed commits of <branch>`, and does not contain `nothing was pushed yet`.
- Criterion 1, section `== step 5 merges a pushed branch`. Step 5 contains:
  - `rev-parse -q --verify refs/remotes/origin/<branch>`
  - `git -C <slot path> merge --no-edit origin/<git.baseBranch>`
  - `git -C <slot path> merge --abort`
  - `git -C <slot path> commit --no-edit`
  
  `git -C <slot path> rebase origin/` stays before the merge. `skills/workflow/SKILL.md` contains `merge --abort` in
  the region of **A rebase conflict**. `skills/init/SKILL.md` contains the five rules of decision 11 and
  `26 + 25 × worktrees.slots`, and `README.md` contains `26 + 25 × worktrees.slots`. Both skills contain
  `Never merge a pull request any other way than` and `merges no pull request`.
- Criterion 1, section `== no force`. `skills/next/SKILL.md` has no `--force`, `push -f` or `--amend`. This is the
  check `test-next-status-line.sh` already makes, kept.
- Criterion 2, section `== the message names the criterion`. `skills/next/SKILL.md` contains:
  - `Iteration <N>: criterion <k> of <c>: <text> (#<issue>)`
  - `Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)`
  - the character list `` . , ; ( ) + = _ ' ``
  - `60 characters`, `57`, `trailing spaces are removed again` and `(no text)`
  
  No line of the new section passes a message through `$(` or `<<`.
- Criterion 3, section `== the clean stop`. `skills/next/SKILL.md` contains:
  - `pushed 6 checkpoints`
  - `Stopped: checkpoint after criterion <k> of <c> of #<issue>:`
  - `Tests not yet in a checkpoint of #<issue>`
  - `/next <issue> goes on at criterion` and `once slot <s> reads stalled`
  - `Resuming #<n> at criterion <k'> of <c>` and `Resuming #<n> at part <p> of <m>, criterion <k'> of <c>`
  - `but no commit on its branch; the maintainer pops or drops it`
  - the subject pattern `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `
  - `log --reverse --format=%s origin/<git.baseBranch>..HEAD`
- Changed existing tests:
  - `tests/test-rebase-conflict.sh` lines 106 and 107 pin `26 + 25 × worktrees.slots` instead of
    `23 + 23 × worktrees.slots`.
  - `tests/test-next-status-line.sh` stays as it is: step 5 keeps `rebase origin/<git.baseBranch>` before the check
    and the push after the commit.
  - `tests/lint.sh` needs no change. The B-rule check finds `git -C <S> merge` in init, and the one-form commands
    stay.
- Only the manual check can show that the agents behave as the text says: launches per criterion, real pushes, the
  merge, the stop and the resume.

**The manual check.** Run `/next` with `claude --plugin-dir <this checkout>` in a scratch project with slots, on an
Approved story whose spec has three small criteria. Record:
1. One `implement` report and one implementer launch per criterion, in order.
2. After each, `git log --format=%s` shows `Iteration <N>: criterion <k> of 3: <text> (#<issue>)`, and
   `git ls-remote origin <branch>` shows that commit before any pull request exists.
3. A tester file holding tests of criteria 1 and 2 is committed with criterion 2, unchanged.
4. Step 5 merges (main moved meanwhile) and the pull request opens with auto-merge as before.

Then, on a story with seven one-line criteria:
5. The run stops after the sixth push with the clean-stop line, and `git stash list` shows the entry. A `/next <n>`
   right away is refused by row N5 (the slot reads running).
6. Once `worktrees.stalledAfterMinutes` has passed, `/next <n>` prints `Resuming #<n> at criterion 7 of 7`, pops the
   entry, makes criterion 7 and opens the pull request.

Finally:
7. End a session during the second launch. `git ls-remote` shows checkpoint 1, and only criterion 2's work is
   missing from `origin`.

Each step that cannot be performed is reported not done, by the definition of done.

## Files touched

- `skills/next/SKILL.md`:
  - step 3 says the implementer runs once per criterion (decision 1);
  - "The implementer": its prompt is unchanged; one sentence says a criterion launch adds the paragraph of "The
    checkpoints", and its step 3 reads a criterion launch by decision 5;
  - a new section **The checkpoints**, between "The implementer" and "The tester's files", holds decisions 1 to 5
    and 7, the launch paragraph of decision 4 included;
  - "The tester's files" rule 4 gets the pushed-commit check and the reworded sentence (decision 6), and the sentence
    on when the code review runs is reworded (decision 9);
  - step 5 gets the merge (decision 10) and "for each criterion, the last launch of it counts" (decision 9);
  - rows N8 and N9 and "The tester's files in a resumed code review" get the checkpoint resume (decision 8);
  - the hard rule on merging (decision 10).
- `skills/workflow/SKILL.md`: the "Parallel work", **A rebase conflict**, **A take behind the base** and hard-rule
  sentences of decision 10.
- `skills/init/SKILL.md`: the five rules and the counts 19, 25 and `26 + 25 × worktrees.slots` (76 for 2 slots, 126
  for 4) of decision 11.
- `README.md`: "The run permissions": the merge and its abort in the main-checkout and slot lists, the stash pop in
  the main-checkout list, and the count `26 + 25 × worktrees.slots` (76 for 2 slots); the tester paragraph's "commits them with the code once the check is
  green" becomes "commits them with the code, one acceptance criterion at a time, each on a green check, and the
  session pushes each such checkpoint before the pull request".
- `tests/test-checkpoints.sh` (new), `tests/check.sh` (its `add bash` line and map entries),
  `tests/test-rebase-conflict.sh` (the count).
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 99 (#149): /next makes a story one acceptance criterion at a time: a fresh implementer per criterion commits it on a green check as Iteration <N>: criterion <k> of <c>: <text> (#<issue>) (or "not met"), and the session pushes the branch after each such checkpoint, before the pull request, so a crash or a full context loses at most one criterion; after six checkpoints in one run it stops cleanly, sets the tests not yet committed aside in a stash, says where it stopped, and /next <n> goes on at the next criterion; step 5 merges the base into a branch already pushed instead of rebasing it, and /init adds the rules for git merge --no-edit origin/<base>, git merge --abort and, in the main checkout, git stash pop (run /init again after the upgrade). No config key.`

## Risks

- **More launches and more checks.** A story of c criteria runs c implementer launches and c checks instead of one.
  The affected check limits each check to what the branch changed. Step 5's check before the pull request is
  unchanged. The working time limit (`limits.minutesPerIssue`) and the turn limit per launch apply to each launch as
  today. A breach stops with the checkpoints already on `origin`.
- **A launch sees only its criterion.** Code that two criteria share is written by the first launch and extended
  by the next. The code review still reviews the whole change from the base, so a seam between launches is found
  there.
- **Init rules after the upgrade.** Until `/init` runs again, the merge of step 5 prompts. The CHANGELOG bullet says
  so.
- **The merge commit.** The squash merge flattens it, and the part scan reads it (git's message holds no issue
  reference). It replaces a rebase only for a branch already on `origin`.
- **A stop other than the clean one** (a gate stop, a failed launch, a crash) leaves the uncommitted tester files in
  the tree, as today. Row N7 refuses the tree on resume. Every checkpoint before the stop is on `origin`. A crash
  after a not-met checkpoint and before its dispute exchange resumes at the next criterion: the dispute is not raised
  again, and the criterion stays not met (decision 8's verdicts make the run partial).
- **Fix rounds used before the review.** Undone rounds and dispute exchanges of the criterion launches count as fix
  rounds, as they do today for the one launch, so a story with several of them reaches the code review with fewer of
  `review.maxFixRounds` left than one run of one launch would have.
- **One stash message.** The stash is shared by all worktrees. The message names the issue. A criterion launch starts only
  when no entry of it exists (decision 5), N8 refuses one and N9 pops it before any launch, so there is at most one
  entry of it at a time, and every pop is by message, never the top entry.

## Size estimate

M (about 310 changed lines). `skills/next/SKILL.md` about 135, `skills/workflow/SKILL.md` about 8,
`skills/init/SKILL.md` about 8, `README.md` about 6, `tests/test-checkpoints.sh` about 140, `tests/check.sh` 5,
`tests/test-rebase-conflict.sh` 2, `CHANGELOG.md` 1.

## Not done

- `/fix` keeps one commit (decision 12).
- No checkpoint inside one criterion. A crash during a launch loses that criterion's work, which is what the goal
  allows.
- Fix rounds of the code review, check fix rounds and the extra round are not checkpointed. They push where they
  push today.
- No measurement of the context. Six checkpoints stand in for it, and no implementer reports its own context.
- After a stop other than the clean stop, the session makes no stash: row N7 refuses the tree until the maintainer
  stashes the tester files with the message `Tests not yet in a checkpoint of #<issue>` (and discards the rest), and
  then `/next <n>` goes on at the next criterion. On a branch with no commit the maintainer discards them instead:
  row N8 refuses such an entry (decision 8).
- The clean stop does not free or re-report the slot: the resume waits until the slot reads stalled (decision 7).
- No CI on a pushed branch without a pull request, and no change to `ci.yml`.
- No new config key, no new step report, no change to the slot marker, the result block's lines or the statuses.
- `.claude/CLAUDE.md` is not changed (its "Run the check before every commit" still holds: every checkpoint runs the
  check or the affected check).

## Left

- Decision 10 keeps the lines of **A rebase conflict** ("rebasing <branch> on ...", "the rebase was aborted") for the
  merge of a pushed branch, so their de-duplication prefix and the tests that pin them stay. The maintainer may prefer
  merge wording, which would mean a second set of lines in the workflow skill.
- Criterion 3 is met by a stand-in: "the context is nearly used" is read as "six checkpoints were pushed in this
  run", because the session cannot measure its context (decision 7). The maintainer should accept that reading
  explicitly at approval, not only the number. The count 6 is a judgment, not a measurement; whether six launches'
  results plus the rest of the run fit a session's context could only be seen in the manual check.
- Whether `slot.sh --run-check --affected` counts the uncommitted (set-aside) files was not run here. Decision 2
  sets them aside before the check, so the answer does not change the rule.
