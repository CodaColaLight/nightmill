# Iteration 86: /next writes the delivered status line after the pull request exists, with its real number

Status: delivered in iteration 86 (PR #439)

Story #232, epic #107 (hardening from the code review), replacing bug #121 (finding MD-S6 of the code review of
0.2.0). Today step 5 of `skills/next/SKILL.md` writes `Status: delivered in iteration <N> (PR #<pr>)` and commits it
with the CHANGELOG entry, and step 6 opens the pull request whose number `<pr>` is. After this iteration step 5
rebases, writes the CHANGELOG entry, runs the check, commits only the CHANGELOG and pushes; step 6 opens the pull
request and only then writes the status line with the number GitHub gave it, runs the check, commits it as a new
commit and pushes it without force, all before Review is set and before step 7 enables auto-merge (decisions 1 to 3).
A run resumed at an open pull request (row N1) puts the line right before step 7 (decision 4). A part of a story in
several pull requests that is not the last writes no status line, as today (decision record 0005, iteration 82
decision 6). Changes `skills/next/SKILL.md`, adds `tests/test-next-status-line.sh`, and changes `tests/check.sh`
(its step list and its map) and `CHANGELOG.md`.

## Story trigger and manual check

- **Not a story trigger.** The three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no. No status is added or renamed and none is set by anyone
    new: step 6 still sets Review after the pull request opens, and a part that is not the last still stays In
    progress. Only the moment the session commits the spec's status line moves. No decision record is needed.
  - *A new, renamed or removed config key*: no. The steps read `iterations.changelog`, `git.baseBranch`,
    `git.mergeFlags` and `verification.check`, which exist. The schema, the example config and the README's
    configuration table do not change.
  - *A change to the slot marker format*: no. No script changes. The new report step `status-line` is a value of the
    existing step field (1 to 40 characters of `A-Z`, `a-z`, `0-9` and `-`, iteration 23), which the previous version
    reads as it reads `changelog` or `pull-request`. **Compatible** holds: no marker or key changes.
- **Bash only, Config-driven, Generic, Fixed flow.** The new test is bash, runs in bash on Linux and macOS and in Git
  Bash on Windows and reads only text; no project value is put into the skill; no word of the private word list is
  used; the eight statuses and who sets them stay.
- **The manual check applies**: `skills` is in `verification.manualCheckPaths` and `skills/next/SKILL.md` changes.
  Nothing under `agents` or `hooks` changes. Its steps are at the end of Tests.
- **Shells and smoke steps.** No script in `scripts/` changes, so no smoke step is added. The new test runs in the
  bash smoke-test job and the Git Bash parts like every `add bash` line of `tests/check.sh` (iteration 70: the step
  list is the only list; `.github/workflows/ci.yml` does not change).
- **Not a hot file.** `skills/workflow/SKILL.md` (in `parallel.hotFiles`) does not change: its lines about the status
  line (`a status line once delivered`; `a status line already written is not written twice`) name no step and stay
  true.

## Facts this rests on

Read on commit `4911aad` (main, 2026-11-29).

- Step 5 of `skills/next/SKILL.md` (lines 119 to 137) orders: set the unmet tests aside; add the CHANGELOG entry and
  change the status line to `Status: delivered in iteration <N> (PR #<pr>)`; `git -C <slot path> add
  <iterations.changelog> <the spec>` and commit; rebase on `origin/<git.baseBranch>`; push; then "Before you run the
  check for that commit, check the room". Step 6 (lines 138 to 180) opens the pull request; step 7 (line 181) enables
  auto-merge. So the number is written one step before it exists, and the check of step 5 has no place in the order:
  it is named after the commit it should precede, and iteration 28 placed it "after the rebase, with the CHANGELOG
  entry and the spec's status line uncommitted", which a rebase does not allow (git refuses to rebase a dirty tree).
- On 2026-11-29, running `/next` for #349 and #209, the session predicted the number (the highest issue or pull
  request number, from `gh api repos/<owner>/<repo>/issues?state=all&per_page=1&sort=created&direction=desc`, plus
  one) to write the line in step 5. It happened to be right; any issue or pull request created in between makes it
  wrong.
- `.github/workflows/ci.yml` of this repository has `concurrency: group: ci-<ref>` with `cancel-in-progress` on pull
  requests: a second push to an open pull request cancels the run of the first. A project without such a setting runs
  both; the ruleset gates the merge on the checks of the head commit only.
- **Verify before every commit** (`workflow` skill): the check or the affected check runs before every commit and
  before every pull request; the affected check's `AFFECTED CHECK PASSED` is a green check for a commit.
- The guard hook and `/init`'s deny rules refuse a force push in any form; `/init` allows `git -C <S> add`,
  `git -C <S> commit` and `git -C <S> push -u origin <Fe>*`, and no `git restore` or `git checkout --`.
- Earlier specs that this does not contradict: iteration 13 decision 2 (the CHANGELOG entry and the status line are
  the session's commit, "which need the pull request number"; they become two commits of the session, and the
  session's commits still touch only those two files, iteration 13 test 4); iteration 27 (the session pushes only from
  step 5 on); iteration 28 (the room is checked before each of the session's own runs of the check: step 5 keeps its
  check, step 6 adds one with its own room check); iteration 44 (each write is idempotent); iteration 82 decision 6
  and decision record 0005 (only the last part changes the status line).

## Decisions

1. **The line is written after the pull request exists, in a second commit, not as a placeholder.** Both fixes the
   issue names need a commit after the pull request is open: a placeholder must be replaced by a commit too, so it
   saves nothing, and it adds a way for the merged spec to carry the placeholder (a run that stops between the two
   commits on a pull request with auto-merge on). Writing the real number once has no such state. An amend is not
   used: the branch is pushed in step 5, and replacing a pushed commit needs a force push, which is forbidden. The cost
   is one more local check before the new commit (the affected check is enough, see 3) and one more CI run (in this
   repository the earlier run is cancelled by the concurrency group).
2. **The order of steps 5 to 7.** Each step uses only values that earlier steps made:
   1. Step 5: set the unmet tests aside (as today); `git fetch origin` in the main checkout and
      `git -C <slot path> rebase origin/<git.baseBranch>` (the tree is clean; the CHANGELOG conflict rule stays, for a
      CHANGELOG entry an earlier run committed); add the CHANGELOG entry by its rule (only when the CHANGELOG on the
      branch has none for iteration N); check the room on the machine; run the check
      (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n>`, or with `--affected`); green: when the
      CHANGELOG changed, `git -C <slot path> add <iterations.changelog>` and `git -C <slot path> commit -m "<message>"`;
      then `git -C <slot path> push -u origin <branch>` (its Stopped line for a rejected push as today); for a part that
      is not the last, the scan before `gh pr create` (as today). The check runs also when there is nothing to commit:
      it is the check before the pull request. Step 5 no longer reads or writes the spec.
   2. Step 6: open the pull request with `gh pr create` (or reuse the open one, as today). `<pr>` is the number at
      the end of the URL `gh pr create` prints, or the reused pull request's number. Then **the delivered status
      line** (rule 3), then set Review as today (a part that is not the last: In progress as today, and no status
      line).
   3. Step 7: auto-merge, unchanged, so it runs only after the line holds `<pr>` and is pushed.
3. **The delivered status line** (a new paragraph of step 6, only for a story of one pull request and for the last
   part):
   1. Report the step `status-line` (role `session`).
   2. In the spec in the slot's tree, the first line that starts with `Status: ` is replaced by
      `Status: delivered in iteration <N> (PR #<pr>)` only when it is not exactly that line (a line naming another
      number, a placeholder or the draft line is replaced; the right line is left). When the file then has no change
      against HEAD (`git -C <slot path> status --porcelain -- <the spec>` prints nothing), nothing more happens here.
   3. Otherwise check the room on the machine, then run the check or the affected check as in step 5.
   4. Green: `git -C <slot path> add <the spec>`,
      `git -C <slot path> commit -m "docs: iteration <N> delivered in PR #<pr> (#<issue>)"`, then
      `git -C <slot path> push -u origin <branch>`, a fast-forward of the pull request's branch, never forced and never
      `--amend`.
   5. Red, after the fixing rules of the check skill: nothing is committed or pushed and auto-merge is not enabled;
      the edit stays in the tree (no restore command is allowed, and row N1 picks it up). Stop with
      `Stopped: the check before the delivered status line of #<issue> is red: <its last line>. PR #<pr> is open without auto-merge; the status of #<issue> is In progress and the slot is taken.`
      (report `stopped`). A rejected push stops with
      `Stopped: the push of <branch> was rejected: <first line of git's message>. PR #<pr> is open without auto-merge; the status of #<issue> is In progress and the slot is taken.`
   6. Without slots the same commands run in the session's checkout without `-C <slot path>`, the check as
      `<verification.check>` (or with ` --affected`).
   The same red-check rule holds in step 5, with the tail
   `Nothing was pushed or opened; the status of #<issue> is In progress and the slot is taken.` and the line
   `Stopped: the check before the commit of #<issue> is red: <its last line>. ...`; today step 5 names no outcome for
   a red check.
4. **A resumed run at an open pull request (row N1).** For a closing pull request (one story, or the last part), after
   Review is set and read back and before step 7, row N1 runs **the delivered status line** of step 6 (decision 3)
   with that pull request's number: a line already right changes nothing; a line missing, wrong (a predicted number
   of the previous version) or uncommitted from a stopped run is written, checked, committed and pushed. It needs a
   checkout of the branch: the one that "The checkout" of step 9 gives a resumed run (the slot that holds the branch,
   else `--take <branch> --issue <n> --kind story` and the report `resumed`; without slots `git switch <branch>`, the
   tree clean but for the spec), and a take that fails stops with the take's line. A part that is not the last writes
   no line. Row N1 names the line `Status: delivered in iteration <N> (PR #<pr>)` before its words `step 7 only when`.
5. **The other mentions.** The bullet "The status of a part that is not the last" of "A story in several pull
   requests" says step 6, not step 5, changes the spec's status line, only in the last part. "Reporting the steps"
   gets the row `| the delivered status line (step 6) | \`session\` | \`status-line\` |` after the `pull-request` row.
   The steps keep their numbers, so no reference to "step 5", "step 6" or "step 7" elsewhere changes. The PR body of
   step 6 is unchanged (it is built before the status line commit and does not describe it).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `/next` writes the spec's delivered status line only with a pull request number that exists, or with a placeholder that a later step replaces with that number before the run ends | Decisions 1, 3 and 4: the line is written only after `gh pr create` printed the number, or with a reused pull request's number; no placeholder |
| 2 | The order of the steps in `skills/next/SKILL.md` (CHANGELOG entry, status line, rebase, check, pull request, auto-merge) is one an agent can follow as written, with no step that needs a value from a later one | Decision 2: rebase, CHANGELOG entry, check, commit, push, pull request, status line, check, commit, push, Review, auto-merge |
| 3 | A change made after the pull request is opened (an amend or a new commit) is pushed without a force push, and the check rule ("never commit red", the check before every commit) still holds for it | Decision 1 (a new commit, no amend) and decision 3.3 to 3.5 (check before the commit, red stops, `push -u origin <branch>` never forced) |
| 4 | Auto-merge is enabled only after the status line holds the real number, so the merged spec never carries a placeholder | Decisions 2.3, 3.5 and 4: step 7 comes after the line is pushed; a red check or rejected push stops before step 7; row N1 writes the line before step 7 |
| 5 | A text test of `skills/next/SKILL.md` fails for the current order and passes for the fixed one | Tests: `tests/test-next-status-line.sh` |

## Tests

`tests/test-next-status-line.sh`, a new bash test (`set -uo pipefail`, run from the repository root, no `| grep -q`:
it matches with `case` on joined text, as `tests/test-watch-checks.sh` does). It reads `skills/next/SKILL.md` and cuts
it into sections: the region from the line `## 2. Implement the approved story` to the line `## Reporting the steps`;
in it, step 5 is the lines from the first line starting `5. ` to the line before the first line starting `6. `, step 6
from there to the line before `7. `, step 7 from there to the line before `8. `. Row N1 is the line starting `| N1 |`.
Each part is joined (newlines to spaces, runs of spaces made one). "Before" means the first occurrence of one string
has a smaller offset than the first occurrence of the other (`${text%%"$s"*}` lengths); "the last occurrence" is
taken with `${text%"$s"*}` instead; a missing string fails. It
prints one `FAIL:` line per broken assertion and exits 1 when any failed, else prints `OK` and exits 0.

- Criterion 1, `step 5 writes no status line`: step 5 contains neither `Status: delivered in iteration` nor
  `<the spec>`. Fails today (step 5 has both).
- Criterion 2, `step 5 order`: in step 5, `rebase origin/<git.baseBranch>` before `--run-check --slot <n>` before
  `commit -m "<message>"` before `push -u origin <branch>` (first occurrences); and the last occurrence of
  `add <iterations.changelog>` in step 5 comes after the first occurrence of `--run-check --slot <n>`. The first
  occurrence of `add <iterations.changelog>` is not compared: the CHANGELOG conflict rule kept after the rebase
  (decision 2.1) puts one before the check in the fixed text too; the last one is the add of the CHANGELOG commit,
  which follows the check. Fails today: step 5 has no `--run-check`, and its `commit -m "<message>"` (line 128) comes
  before `rebase origin/<git.baseBranch>` (line 129). Passes on the text decision 2.1 prescribes: rebase (with the
  conflict rule's add), the check, the add and `commit -m "<message>"`, then the push.
- Criteria 1 and 2, `step 6 order`: in step 6, `gh pr create` before `Status: delivered in iteration <N> (PR #<pr>)`
  before `--run-check --slot <n>` before `add <the spec>` before
  `commit -m "docs: iteration <N> delivered in PR #<pr> (#<issue>)"` before `push -u origin <branch>`. Fails today
  (step 6 has none of them).
- Criterion 3, `no force`: the whole file contains none of `--force`, `--force-with-lease`, `push -f`, `--amend`.
  Passes today and after; it keeps the fix from turning into an amend.
- Criterion 4, `auto-merge after the line`: `gh pr merge` is in neither step 5 nor step 6 and is in step 7; in row N1,
  `Status: delivered in iteration <N> (PR #<pr>)` before `step 7 only when`. Fails today (row N1 has no status line).
- Criterion 4, `report step`: the file contains `` `session` | `status-line` ``. Fails today.
- Criterion 5: the assertions above; the implementer runs the test on the unchanged `skills/next/SKILL.md` and sees
  `step 5 writes no status line`, `step 5 order`, `step 6 order`, `auto-merge after the line` and `report step` fail,
  then pass after the change. The test checks command strings and the one fixed status line, not the wording of the
  prose around them.
- `tests/check.sh`: the line `add bash test-next-status-line.sh` in name order (after `test-mktemp-template.sh`), and
  `test-next-status-line.sh` added to the line `map skills/next/* ...`. The lint (a test step no map line names fails)
  and `bash tests/check.sh` are green; `tests/test-lint-pipefail.sh` passes on the new file.

What only the manual check can show: that an agent following the text opens the pull request first, gets the number
from it, commits the line as a second commit, and enables auto-merge after it.

**The manual check** (`claude --plugin-dir <a checkout of this branch>`, in another folder than this repository,
decision record 0003):

1. In a test project with nightmill set up, an Approved story with an approved spec (a one-line change). Run
   `/next <n>`.
2. After the run: `git log --oneline origin/<base>..<branch>` (before the merge) or the pull request's commits show,
   last, the session's CHANGELOG commit and then `docs: iteration <N> delivered in PR #<pr> (#<issue>)`, with `<pr>`
   the pull request's own number; the pull request's timeline has no "force-pushed" event.
3. Auto-merge was enabled after that commit was pushed (the timeline order); the merged spec on the base branch reads
   `Status: delivered in iteration <N> (PR #<pr>)` with that number.
4. Resume: on a second story, end the session when the slot reports `status-line` (before its commit), then run
   `/next <n>` again: row N1 writes, checks, commits and pushes the line, then enables auto-merge; the merged spec has
   the right number.

## Files touched

- `skills/next/SKILL.md`: step 5 reordered and without the status line (decision 2.1); step 6 names `gh pr create`
  and gains the paragraph "The delivered status line" (decision 3); row N1 (decision 4); the bullet "The status of a
  part that is not the last" and a row of "Reporting the steps" (decision 5).
- `tests/test-next-status-line.sh`: new, the text test above.
- `tests/check.sh`: one `add bash` line, one name on the `map skills/next/*` line.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 86 (#232): /next writes the spec's delivered status line only once the pull request exists, with its real number: step 5 rebases, adds the CHANGELOG entry, runs the check, commits and pushes; step 6 opens the pull request, then writes Status: delivered in iteration <N> (PR #<pr>), runs the check, commits it as a second commit and pushes it without force, before Review and auto-merge. A run resumed at an open pull request (row N1) puts the line right before auto-merge. New report step status-line.`
- `docs/specs/iteration-86-delivered-status-line.md`: the status line at delivery.

## Risks

- **A second CI run per pull request.** In this repository the first is cancelled by the concurrency group; a project
  without one runs both, and only the head's checks gate the merge. Step 9 watches after step 7, so it watches the
  head's run.
- **A second local check.** One more run of the check per story; the affected check is allowed and runs the tests of
  what the branch changes, so it costs what step 5's check costs, not the full check.
- **A stop between the two commits** leaves an open pull request without the line and without auto-merge, at In
  progress, with the edit possibly uncommitted in the slot. Row N1 comes before row N7 (tree not clean), so `/next <n>`
  finishes it; nothing merges in that state because auto-merge is off.
- **A pull request of the previous version** already has auto-merge on and may carry a predicted number. Row N1 fixes
  the line and pushes; GitHub then waits for the checks of the new head. When it merged before the run, the spec is
  delivered and out of scope.
- **The base branch moves after step 5.** The status-line commit is not rebased (that would need a force push); a
  conflict at the merge is the same as today's.

## Size estimate

M: about 40 changed lines in `skills/next/SKILL.md` (step 5 about 15, step 6 about 18, row N1, the parts bullet and the
report row about 5), about 90 in the new test, 2 in `tests/check.sh` and 1 in `CHANGELOG.md`: about 135.

## Not done

- No placeholder such as `(this PR)` is ever written; no amend; no force push.
- Specs already delivered keep their status lines, right or wrong.
- `/spec`, `/fix`, the board statuses, `skills/workflow/SKILL.md`, the PR body and CI (`ci.yml`, its concurrency) do
  not change.
- The steps are not renumbered, and step 6 still opens the pull request only when none is open.
- A part that is not the last still writes no status line and makes no second commit.
- The extra review round and the check fix rounds of step 9 do not touch the status line; it is already right.

## Left

Nothing open. Decision 3.5 and its step 5 twin give a red check a `Stopped:` line, which today's text does not have;
it is the least the "never commit red" rule needs, and the maintainer may reject it at approval.
