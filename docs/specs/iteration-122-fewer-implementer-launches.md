# Iteration 122: /next gives one implementer launch up to `roles.implementer.criteriaPerLaunch` criteria, one checkpoint commit each

Status: delivered in iteration 122 (PR #622)

Story #549 of epic #533 (reducing the tokens spent). It depends on #534 (iteration 107), whose `launch` records let the
two ways be compared. Today `/next` launches the implementer once per acceptance criterion ("The checkpoints",
iteration 99 decision 1), and every launch reads the spec and the code again. A new config key,
`roles.implementer.criteriaPerLaunch` (default 1, at most 6), sets the most criteria one launch makes. With 1 every run
is byte for byte what it is today. With more than 1, the run's criteria are cut into consecutive groups in the issue's
order (decision 2). A group launch commits one checkpoint per criterion, each with today's message and on a green
check (decision 3), and is checked by a new form of `scripts/verdict.sh` (decision 4). A launch that stops part way
keeps the checkpoints it made, and the session pushes them (decision 5). The criteria line and the resume read the
same subjects as today (decision 6). The pull request body gets one line that counts the implementer launches
(decision 7). The change comes in two pull requests (decision 9). Files that change: `scripts/verdict.sh`,
`scripts/prompt.sh`, `scripts/pr-body.sh`, `scripts/lib/prbody.awk`, `scripts/lib/lines.txt`, the new
`templates/prompts/tail-criteria.md`, `skills/next/SKILL.md`, `skills/shared/testers-files.md`,
`schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`, `tests/smoke-verdict.sh`,
`tests/smoke-prompt.sh`, `tests/smoke-pr-body.sh`, `tests/fixtures/prompts/tail-criteria.case` and `.want` (new),
`tests/fixtures/pr-body/` (one new case), `tests/fixtures/lines/today.txt`, `tests/test-checkpoints.sh`,
`tests/test-pr-body-calls.sh` and `CHANGELOG.md`.

## Story trigger and manual check

**One story trigger: a new config key.** `roles.implementer.criteriaPerLaunch` is a new key, so the story trigger "a
new, renamed or removed config key" applies. The story itself covers it. The key goes into
`schema/nightmill.schema.json` with a description and a default, into `templates/nightmill.example.json` and into the
README's configuration table (decision 1). Pull request 2 adds the key, so its auto-merge is withheld with the trigger's
line, and the maintainer merges it. Pull request 1 adds no key and touches no trigger. The other triggers do not apply:

- *A change to the status flow or who sets a status*: no. No status is added, set at a new point or set by someone
  else. A group launch's push sets no status, as a checkpoint push does today. Decision 0005 holds: a part that is
  not the last stays In progress.
- *A change to the slot marker format*: no. No script writes the marker differently, and no new step name is
  reported. The implementer reports `tests`, `code`, `check` and `commit` as today, once per criterion of its group.

**Invariants.** **Generic** holds: the tests use the project `acme`/`widgets` as today. **Fixed flow** holds (above).
**Bash only** holds: the three scripts stay bash, each change gets smoke steps, and no PowerShell file is added.
**Config-driven** holds: the group size is the project's value, read from the base-branch configuration. The cap of 6
is a fixed rule of the plugin (decision 2). **Compatible** holds: an absent key reads as 1, so a project that does not
set it runs as today. The previous version ignores the key. Its validator reports it as an unknown key, which is a
warning (an error only with `--strict`), as for every key a release adds. No slot marker changes. Lines 1 to 9 of a
results file keep their form, and only a new key is added.

**The manual check applies to pull request 2 only.** It changes `skills/next/SKILL.md` and
`skills/shared/testers-files.md`, and `skills` is in `verification.manualCheckPaths`. No file under `agents/` or
`hooks/` changes. Pull request 1 changes only `scripts/`, `templates/` and `tests/`, so no manual check applies to it.
The steps are at the end of Tests.

**Shells and smoke steps.** `scripts/verdict.sh`, `scripts/prompt.sh` and `scripts/pr-body.sh` (with
`scripts/lib/prbody.awk`) get their steps in `tests/smoke-verdict.sh`, `tests/smoke-prompt.sh` and
`tests/smoke-pr-body.sh`. CI runs them in bash on Ubuntu in every pull request. The changes read standard input and
match regular expressions with groups, which can break bash 3.2 or Git Bash. So the macOS and Git Bash jobs are run by
hand before each merge (`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on `spec/122-criteria-in-few-launches` at 20b469f (equal to `main`, after iteration 121 was delivered), without
running anything.

- **One launch per criterion.** `skills/next/SKILL.md`, step 3 and "The checkpoints", says the implementer is
  launched once per criterion of the run, in the issue's order. Each launch adds `--tail tail-criterion` with the
  values `k`, `iteration`, `text`, `tests` and `done`. `templates/prompts/tail-criterion.md` replaces steps 1 and 3
  of "Do this", ends with "Make at most one commit; never commit red", and carries the met and the not-met message.
- **The checks on a launch's result.** `verdict.sh --checkpoint` checks `<round base>..HEAD`. It requires at most
  one commit, and exactly one for `complete`. The subject must be the met message (complete) or the not-met message
  (partial). The tree may hold only tester files from the record. It prints `pass<TAB><hash>`, `pass<TAB>none`, or
  `fail<TAB><commits | message | tree>` with the stop line
  `Stopped: the implementer returned failed: its commits are not the checkpoint of criterion <k>: <detail>` (exit 1).
  `--text` must match `^[A-Za-z0-9 .,;()+=_']{1,60}$` with no leading, trailing or double space.
- **A failed launch.** "The implementer" step 3: `Result: failed`, no block or an error opens no pull request and
  prints `line.sh next.implementer-failed left=<Left>` (`Stopped: the implementer returned failed: {left}`). Its
  sentence says to commit and push nothing. Checkpoints pushed before it stay on `origin`. Rule 3 of "The tester's
  files" runs first, and a change there is undone by rule 4 (reset to `<round base>`).
- **The clean stop.** A run that has pushed 6 checkpoints stops cleanly before the first launch of a criterion, with
  `next.clean-stop` ("this run pushed 6 checkpoints"). Relaunches after an undo or a dispute are never cut off.
- **The criteria line and the resume.** `verdict.sh --criteria` and `scripts/resume.sh` (line 586) read the subjects
  `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `, and the last subject of each criterion
  counts. resume.sh resumes at the first criterion of the run after HEAD's `<k>`, and reads the slot's local `HEAD`
  (`skills/next/resume.md`, "The checkpoint resume").
- **The prompt command.** `scripts/prompt.sh` writes tails in `TAIL_ORDER`. It reads the facts `criteria`, `c` and
  `criterion` from the issue body (iteration 121 decision 4). A session value that names a fact is refused, and a
  value not of its form exits 4 with `Stopped: prompt.sh: <template>: <name> is not of its form: "<...>". Nothing was
  written.` (iteration 121 decision 7).
- **The pull request body.** `scripts/lib/prbody.awk` knows the many-keys `implementer-criterion`, `implementer-test`
  and others. "How verified" writes `- Implementer, criterion <k>: <line>` per criterion, then
  `- Implementer's tests: ...`, then `- Check: ...`. The build reads the base-branch configuration (`git.baseBranch`,
  `git.mergeFlags`, `review.maxFixRounds`, the budgets). The Review section has `- Fix rounds used: <r> of <max>`.
  A check fix round of step 9 builds no body.
- **The record of launches** (iteration 107 decision 4). The gate writes one `launch` line per launch (role, model,
  turns, tokens, time, issue) to `ledger.tsv`. `history.sh` shows the tokens per issue and role and compares two
  periods (`--compare`). This is what lets the two ways be compared.
- **The schema.** `roles.implementer` holds `model` and `effort`. `scripts/validate-config.sh` walks the schema and
  ignores `maximum` (`tests/lint.sh` line 393: the script that reads the key clamps it).
- **Pins.** `tests/test-checkpoints.sh` pins `This launch makes criterion {k} of {c} and no other` in
  `tail-criterion.md` and the clean-stop text. `tests/smoke-prompt.sh` pins the rendered criterion tail.
  `tests/smoke-pr-body.sh` holds today's bodies as snapshots.

## Decisions

1. **The key.** `roles.implementer.criteriaPerLaunch`, integer, `minimum` 1, `maximum` 6, default 1. Description:
   "The most acceptance criteria /next gives one launch of the implementer, taken in the issue's order; each criterion
   still gets its own checkpoint commit on a green check. 1, the default, launches the implementer once per criterion.
   At most 6, the checkpoints one run makes before it stops cleanly." `templates/nightmill.example.json` writes
   `"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }`. The README's `roles` row adds: "and, for
   the implementer, the most acceptance criteria one launch makes (`roles.implementer.criteriaPerLaunch`, 1 to 6,
   default 1: one launch per criterion, each criterion its own checkpoint either way)". It goes under `roles` because
   it says how a role is launched, as `model` and `effort` do. `scripts/models.sh` reads only `model` and `effort`,
   so its table does not change. Every reader (the session and `pr-body.sh --build`) takes `g` from the base-branch
   configuration. A value that is absent or not an integer from 1 to 6 counts as 1, with no note: the validator
   reports a wrong value.
2. **The groups.** Before every first launch of the run's criteria, the session forms the next group from the run's
   criteria not yet launched, in the issue's order. Those are all the issue's criteria, a part's list, or, for a
   resumed run, the list from `<k'>`. The group holds the next `min(g, 6 − p, r)` criteria, where `p` is the
   checkpoints this run has pushed (the count of the clean stop) and `r` the criteria left. When `6 − p` is 0 or less,
   the clean stop runs as today. So no group has more than 6 criteria, no group spans two parts, and a run reaches its
   sixth checkpoint exactly as today (except through relaunches, as today). With `g` = 1 every group is one
   criterion. Example: 5 criteria and `g` = 2 give {1, 2}, {3, 4}, {5}. With `g` = 6 and 7 criteria, the first
   group is {1..6} and then comes the clean stop. **A group of one criterion is a criterion launch exactly as today**:
   `--tail tail-criterion`, `verdict.sh --checkpoint`, the same lines. Relaunches:
   - **After an undo** (rule 4 of "The tester's files"), the same group is launched again, because the reset took
     back every commit of the launch.
   - **After a dispute** (rule 5), the criteria of the group whose last checkpoint is not met, or that have none,
     are launched again as one group, in order. When only one is left, that is today's single launch.

   The clean stop is not checked between a launch and its relaunches, as today.
3. **A group launch** (2 to 6 criteria). It is "The launch" of "The checkpoints", with `--tail tail-criteria` instead
   of `--tail tail-criterion`. Its values are:
   - `group`: one entry per criterion, `<k> <text>`, `<text>` that of "The message";
   - `group-tests`: one entry per criterion, `<k> <the tester's Criteria line for it | unknown>`;
   - `iteration`;
   - `done`.

   The command reads two facts from them. `group-ks` is the numbers joined with `, `. `group-criteria` holds one line
   per criterion:
   ``- Criterion <k>: <its line in the issue body, verbatim>. Its tests: <the tests | not known (resumed run): find them among the tester's files that are not committed and name them in your Criteria line>. Met message: `Iteration <N>: criterion <k> of <c>: <text> (#<issue>)`. Not-met message: `Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)`.``
   Its checks: `group` has 2 to 6 entries, with `<k>` ascending, distinct and at most `c`, and each `<text>` of the
   `--text` form of `verdict.sh`. `group-tests` names the same numbers in the same order. A `k` above `c` exits 6, as
   for `criterion`. Any other fault exits 4 with `Stopped: prompt.sh: next-implementer: <group | group-tests> is not
   of its form: "<the first bad entry, cut to 40 characters>". Nothing was written.` `tail-criteria` comes right after
   `tail-criterion` in `TAIL_ORDER`, and a call with both is a usage error (exit 2). The template
   `templates/prompts/tail-criteria.md` reads, word for word:

   ```
   This launch makes criteria {group-ks} of {c} and no others, one checkpoint commit for each, in this order:
   {group-criteria}
   Criteria {done} are committed on the branch. In this launch these rules replace steps 1 and 3 of "Do this", the sentences on committing and setting aside the tester's files, and the stash message "Unmet tests for #{issue}: {title}". Take steps 1 to 3 for one criterion at a time, in the order above, and make its commit before you start the next:
   1. Run the tests of the criterion and watch them fail; for a criterion marked `not tested`, or with no test of the tester, write its test first and watch it fail.
   3. Set aside every uncommitted tester file whose tests do not all pass: `git -C {dir} stash push --include-untracked -m "Tests not yet in a checkpoint of #{issue}" -- <the paths>`, once; with no such file, run neither this stash push nor the pop below. Run the check, {slot:none=`cd {dir} && {check}`|*=`bash "{root}/scripts/slot.sh" --run-check --slot {*} --quiet` (or `bash "{root}/scripts/slot.sh" --run-check --slot {*} --affected --quiet`)}. When it is green, `git -C {dir} add <each path>` (the files you changed or created for this criterion, and every tester file whose tests all pass now, whole and unchanged; never `-A`, `.` or a directory), then `git -C {dir} commit -m "<the criterion's met message>"`. When you cannot meet the criterion, commit what you wrote for it the same way, only on a green check, with `-m "<the criterion's not-met message>"`, and list its tester files under Left as `unmet: <path> (criterion <k>)`. Then, when you ran that stash push, pop that entry by its whole message: in `git -C {dir} stash list` the entry whose message, after `On <branch>: `, is equal to "Tests not yet in a checkpoint of #{issue}" in full (never a substring match: other issues' entries share the stash), then `git -C {dir} stash pop stash@{{<n>}}`. Make at most one commit per criterion, in the order above; never commit red, never amend and never reorder a commit.
   When your turns or your context run out before every criterion is committed, stop after your last commit and say under Left which criteria you did not reach: each commit you made stays a checkpoint.
   ```

   What is green and what is committed ("The checkpoints") holds per criterion, unchanged. The paths a commit adds
   are exactly the files changed or created for its criterion that are not tester files, plus every tester file whose
   tests all pass now, whole and unchanged. A tester file is committed once, at the first checkpoint at which all its
   tests pass. So a file holding tests of criteria 1 and 2 of one group is committed with criterion 2, as it is today
   across two launches. Each commit runs on its own green check (or green affected check). The result block keeps its
   lines: `Criteria:` holds one line per criterion of the group, and `Commits:` one line per checkpoint.
4. **The check of a group launch: `verdict.sh --checkpoints`.** The new form is
   `verdict.sh --checkpoints --dir <dir> --issue <n> --iteration <N> --of <c> --base <round base> --result complete|partial|failed`.
   The group comes on standard input, one `<k> <text>` line per criterion (the session's quoted here-document
   `<<'NIGHTMILL_GROUP_EOF'`), with the same checks as `group` in decision 3. A fault there, a flag of another mode, or
   a flag missing is a usage error (exit 2). The usage line gains
   ` | --checkpoints --dir <dir> --issue <n> --iteration <N> --of <c> --base <round base> --result complete|partial|failed`.
   The subjects of `<round base>..HEAD` are read oldest first. The rules, in order:
   - **commits**: each subject is the met or the not-met message of a criterion of the group, with each criterion
     at most once and the `<k>` strictly ascending. For `complete`, there is exactly one subject per criterion of the
     group and every one is met. For `partial` and `failed`, there are 0 to `g'` subjects (`g'` the group's size).
   - **message**: a subject that is neither message of any criterion of the group fails here. Ordering, a repeat and
     a missing criterion of `complete` fail under `commits`.
   - **tree**: as today, for `complete` and `partial` only. A `failed` launch's tree may hold anything.

   Exit 0 prints `pass<TAB><the criteria with a checkpoint, ascending, comma-separated | none><TAB><HEAD's hash |
   none>`. Exit 1 prints `fail<TAB><commits | message | tree>` and then
   `Stopped: the implementer returned failed: its commits are not the checkpoints of criteria <k>, <k>...: <the subjects, joined with "; " | no commit | its tree has other files: <paths>>`.
   The subjects and paths have their control characters removed, as `--checkpoint` removes them. `--checkpoint` does
   not change. Like every form, the new one writes nothing.
   After a group launch the session runs "The push after each checkpoint" as today: the set-aside, then the tester's
   files, then this call in place of `--checkpoint`, then the gate and the push. After exit 0 the results-file call
   holds one `implementer-criterion` line per criterion of the group, `implementer-test` for each one marked
   `not tested`, the launch's `implementer-tests` and `check`, and `model-implementer` for the run's first launch.
   `pass<TAB>none` has nothing to push. The count `p` of decision 2 grows by the number of criteria the pass line
   names.
5. **A launch that stops part way.** A group launch whose result is `failed`, that has no result block, or that ends
   in an error still runs the set-aside and rule 3 of "The tester's files" first, as today. A tester file it changed
   is undone by rule 4, and the reset takes back its commits too. After that comes
   `verdict.sh --checkpoints ... --result failed`:
   - **Exit 0 naming criteria.** The session runs the gate (point 5) and `git -C <slot path> push -u origin <branch>`
     (never forced). It prints
     `line.sh next.checkpoints-kept issue=<issue> list=<the criteria, comma-separated> hash=<short hash>`, then today's
     `line.sh next.implementer-failed left=<Left>`, and stops as today: status In progress, slot taken, no pull
     request. The new line in `scripts/lib/lines.txt` is
     `next.checkpoints-kept	Criteria {list} of #{issue} were committed as checkpoints before the implementer stopped; {branch} is pushed at {hash}.`
     with `branch=<branch>` passed too. A gate stop or a rejected push stops with its own line as today, and the
     commits stay in the slot.
   - **Exit 0 with `none`.** The run stops as today.
   - **Exit 1.** The session pushes nothing, prints the call's second line in place of `next.implementer-failed`, and
     stops.
   - **Another exit, or a call that cannot run.** The stop of "The criteria line", *A call that fails*.

   The sentence "commit and push nothing" of "The implementer" step 3 becomes "commit nothing; a group launch's
   checkpoints are pushed as 'The checkpoints' says". Usable means the resume reads them (decision 6). The uncommitted
   rest of the tree is the case "After a stop other than the clean stop", unchanged: row N7 refuses the tree until the
   maintainer stashes the tester files under `Tests not yet in a checkpoint of #<issue>` and discards the rest. Then
   `/next <n>` goes on after HEAD's criterion. With `g` = 1 a launch has at most one checkpoint, so this path never
   names one and the run is as today.
6. **The criteria line and the resume read the checkpoints as today.** Every checkpoint of a group launch has
   today's subject, one commit per criterion, ascending within the launch. `verdict.sh --criteria`, `scripts/resume.sh`
   and "The checkpoint resume" do not change. A criterion of a group left without a commit has no subject, so it is
   not met, as today. A crash of the session during a group launch leaves the commits made so far on the slot's local
   branch, and resume.sh reads the slot's `HEAD`. The resume goes on at the first criterion after HEAD's `<k>` (row
   N9). From there the groups are formed again by decision 2, with `p` = 0 for the new run.
7. **The launches in the body.** The results file gets the many-key `implementer-launch`. Its value is
   `<k>[,<k>]...` for a criterion launch (the group's numbers, one number for a group of one), `none` for the one
   launch of a part whose list is `none`, or `fix <k>` for a fix round of "The code review" (the extra round:
   `fix <review.maxFixRounds + 1>`). That gives the form
   `^([1-9][0-9]{0,3}(,[1-9][0-9]{0,3})*|none|fix [1-9][0-9]{0,2})$`, and any other form is the `--add` exit 2 of
   today. Every implementer launch before the build adds exactly one such line:
   - in the results-file call its result already makes: a criterion launch after its verdict exit 0, and the `none`
     launch and a fix round in "The implementer" step 3;
   - for an undone launch (rule 4), in one call of its own right after the undo.

   A failed launch adds none, since the run stops and builds no body. A check fix round of step 9 adds none, since it
   builds no body. The build writes, in "How verified" right after the `- Implementer, criterion <k>:` lines and before
   `- Implementer's tests:`, exactly one line, and only when the file has at least one `implementer-launch` entry:
   `- Implementer launches: <L> (<a> for the criteria, at most <g> criteria per launch; <f> in fix rounds)`.
   For a resumed run (a `resumed` entry), the line begins `- Implementer launches in this run: `. Here `<a>` counts
   the entries that are a list or `none`, `<f>` the `fix` entries, `<L>` = `<a>` + `<f>`, and `<g>` comes from
   decision 1. The build never requires the key: a results file without it (every `/fix` run, pull request 1 before
   pull request 2) gives today's body byte for byte. The tests and the lint of decision 8 check that the skill
   adds it.
8. **What `/next` says where.** In `skills/next/SKILL.md`:
   - Step 3 says the implementer is launched once per group of decision 2, `g` from
     `roles.implementer.criteriaPerLaunch`, and one per criterion with the default.
   - "The implementer" gets the `implementer-launch` line in its step 3 call and the sentence of decision 5.
   - "The checkpoints" gets decisions 2 to 5 and the `implementer-launch` line in the call after exit 0. Its
     opening sentence becomes "A crash or a full context loses at most one launch of work".
   - "The clean stop" counts `p` as in decision 2 and keeps its line.

   In `skills/shared/testers-files.md`, the sentence "A relaunch of a criterion after an undo or a dispute" (line 104)
   reads "A relaunch of a criterion or a group after an undo or a dispute", and "that criterion's checkpoint" reads
   "its checkpoints". Rule 4 gets, inside `[[implementer: ...]]`, the one-call add of an undone launch from
   decision 7. `README.md` line 621 becomes "one acceptance criterion at a time, each on a green check, in one launch
   per criterion or, with `roles.implementer.criteriaPerLaunch`, per group of criteria".
9. **Two pull requests.** Pull request 1 holds the commands, the template and their tests (decisions 3, 4 and 7 on
   the command side). It changes no skill, so nothing calls the new forms yet, every body stays as it is, and no
   manual check applies. Pull request 2 holds the key, the skills, the line key and the docs (decisions 1, 2, 5, 6
   and 8). It is the story trigger's pull request and carries the manual check. Each one can be held in mind alone,
   and pull request 1 can merge on its own.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A configuration key sets how criteria are grouped into launches, with one per launch, as today, as the default | Decisions 1, 2 and 8 |
| 2 | A launch that covers several criteria commits one checkpoint per criterion, each on a green check | Decisions 3 and 4 |
| 3 | The criteria line and the resume read the checkpoints as today | Decision 6 (with 4) |
| 4 | A launch that stops part way leaves the finished criteria's checkpoints usable | Decision 5 (with 6) |
| 5 | The pull request says how many launches the story took | Decision 7 |

## Tests

Pull request 1 (behaviour, by running the scripts, as iteration 98 asks):

- Criterion 2, `tests/smoke-verdict.sh`, section `== --checkpoints`. A scratch repository with a tester record
  (`tester-files.sh --record`), a round base and commits:
  - `complete` with the met messages of {1, 2, 3} in order prints `pass	1,2,3	<HEAD>` (exit 0);
  - `complete` with only {1, 2} fails `commits`;
  - {2, 1} fails `commits`;
  - a repeated 2 fails `commits`;
  - a foreign subject fails `message`;
  - a non-tester file left in the tree fails `tree`;
  - each failure prints the stop line of decision 4 exactly (exit 1);
  - `partial` with the met message of 1 and the not-met message of 3 passes `1,3`;
  - `partial` with no commit passes `none	none`;
  - `failed` with {1} and a dirty tree passes `1`;
  - usage errors (one line, ascending broken, 7 lines, a text with `"`, `--criterion` given) exit 2 with nothing on
    standard output;
  - `--checkpoint`'s existing steps pass unchanged.
- Criterion 2, `tests/smoke-prompt.sh` and the new case `tests/fixtures/prompts/tail-criteria.case`/`.want`. A group
  {2, 3} of a three-criterion body renders `This launch makes criteria 2, 3 of 3 and no others`, one
  `- Criterion <k>:` line each with the issue's line verbatim, both messages and `Its tests: not known (resumed run)`
  for `unknown`. `group` with one entry, with 7 entries, descending, with a bad text, or `group-tests` naming other
  numbers exits 4 with decision 3's line. `k` 4 exits 6. Both tails at once exit 2. `prompt.sh --check` passes the
  new template.
- Criterion 5, `tests/smoke-pr-body.sh`, one new case under `tests/fixtures/pr-body/`. Entries `implementer-launch 1,2`,
  `implementer-launch 3`, `implementer-launch fix 1` with `roles.implementer.criteriaPerLaunch` 2 in the base
  configuration give `- Implementer launches: 3 (2 for the criteria, at most 2 criteria per launch; 1 in fix rounds)`
  at its place. With a `resumed 3` entry the line begins `- Implementer launches in this run: `. Without the key in the
  configuration, or with 9, `<g>` is 1. Every existing snapshot passes unchanged, since none has the key.
  `implementer-launch fix x` and `implementer-launch 1,,2` exit 2.

Pull request 2:

- Criterion 1, `tests/test-checkpoints.sh`, section `== the key`. The schema has `roles.implementer.criteriaPerLaunch`
  with type integer, minimum 1, maximum 6, default 1 and a description. The example config sets it to 1. The README's
  configuration table names it. `skills/next/SKILL.md` names it, `min(g, 6 − p, r)`, `--tail tail-criteria` and
  `verdict.sh" --checkpoints`. `bash scripts/validate-config.sh` passes the example.
- Criterion 4, same test, section `== a stop part way`. `skills/next/SKILL.md` contains
  `line.sh next.checkpoints-kept` before `line.sh next.implementer-failed` in "The checkpoints", and `--result failed`.
  `tests/fixtures/lines/today.txt` gets the case of the new key, and `tests/test-lines-today.sh` prints it exactly.
- Criterion 3. No change: `tests/test-verdict-lines.sh` and the resume tests (`tests/smoke-resume.sh`) pass unchanged.
  `tests/smoke-verdict.sh` adds a branch whose checkpoints come from one group commit sequence (1, 2 met, 3 not met)
  and checks that `--criteria` prints `Criteria met: 2 of 3; not met: 3`.
- Criterion 5, `tests/test-pr-body-calls.sh`. `implementer-launch` appears in the `--add` call after exit 0 of "The
  checkpoints", in the call of "The implementer" step 3, and in rule 4 of `skills/shared/testers-files.md`.
- Only the manual check can show that a group launch makes its commits one by one on green checks, and what the two
  ways cost.

**The manual check** (pull request 2). Use `claude --plugin-dir <this checkout>` in a scratch project with slots, and
an Approved story whose spec has four small criteria:
1. With the key absent, `/next <n>` makes four implementer launches, each with `tail-criterion`, and four checkpoint
   commits. Its body says `- Implementer launches: 4 (4 for the criteria, at most 1 criteria per launch; ...)`.
2. The same story again (a fresh copy) with `"criteriaPerLaunch": 4` on the base branch gives one launch with
   `tail-criteria`. `git log --format=%s` shows four `Iteration <N>: criterion <k> of 4: ...` commits, and the slot's
   reports show one `check` before each `commit`. One `verdict.sh --checkpoints` call follows, then one push. The body
   says `- Implementer launches: 1 (1 for the criteria, at most 4 criteria per launch; ...)`.
3. Compare the two runs with `bash scripts/history.sh --compare <from>..<to> <from>..<to>`: the implementer's tokens
   and the fix rounds of each. Note both in the pull request. The default stays 1 whatever they show.
4. End a group launch after its second commit (stop the session). `/next <n>`, once the slot reads stalled and after
   the tree is cleaned as "After a stop other than the clean stop" says, prints `Resuming #<n> at criterion 3 of 4`.

## Files touched

Pull request 1:
- `scripts/verdict.sh`: the `--checkpoints` form, its usage line and its header (decision 4).
- `scripts/prompt.sh`: `tail-criteria` in `TAIL_ORDER`, the facts `group-ks` and `group-criteria`, the values `group`
  and `group-tests` and their checks (decision 3).
- `templates/prompts/tail-criteria.md` (new, decision 3).
- `scripts/lib/prbody.awk`: the key `implementer-launch`, its form, the line in "How verified" (decision 7).
  `scripts/pr-body.sh`: reads `roles.implementer.criteriaPerLaunch` for `<g>` and passes it to the awk.
- `tests/smoke-verdict.sh`, `tests/smoke-prompt.sh`, `tests/smoke-pr-body.sh`,
  `tests/fixtures/prompts/tail-criteria.case` and `.want` (new), one new case under `tests/fixtures/pr-body/`.
- `README.md`: the rows of `scripts/verdict.sh` ("--checkpoints checks the checkpoints of a launch of several
  criteria") and `scripts/pr-body.sh` ("the implementer's launches").
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 122 (#549): /next can give one implementer launch several acceptance criteria: roles.implementer.criteriaPerLaunch (default 1, one launch per criterion as before; at most 6) cuts the run's criteria into groups in the issue's order; a group launch commits one checkpoint per criterion with today's message, each on a green check, checked by verdict.sh --checkpoints; a launch that stops part way keeps the checkpoints it made and the session pushes them; the criteria line and the resume read them as before; the pull request's How verified says how many implementer launches the run took (Implementer launches: <L>). New config key.`

Pull request 2:
- `schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md` (the configuration table's `roles`
  row and line 621) (decision 1, 8).
- `skills/next/SKILL.md`: step 3, "The implementer", "The checkpoints" and "The clean stop" (decision 8).
- `skills/shared/testers-files.md`: the two sentences and rule 4's add (decision 8).
- `scripts/lib/lines.txt`: `next.checkpoints-kept` (decision 5). `tests/fixtures/lines/today.txt`: its case.
- `tests/test-checkpoints.sh`, `tests/test-pr-body-calls.sh`.

## Pull requests

1. The commands, the group prompt and the launch count in the body, with their tests (criteria none)
2. The key, and /next launches the implementer per group of criteria (criteria 1, 2, 3, 4, 5)

## Risks

- **A bigger launch needs more turns.** `limits.turnsPerRole.implementer` (default 300) bounds each launch, and a
  group of six may reach it. Its breach is the gate's exit 3 after the launch. With decision 5, the checkpoints made
  before it are kept, and the default of 1 avoids the risk unless a project sets the key.
- **More work lost by a crash of the session.** Up to `g` checkpoints wait for one push. They are committed in the
  slot and the resume reads them there (decision 6), but a slot that is abandoned loses them. With the default
  nothing changes.
- **A seam inside a launch.** The launch must commit criterion by criterion, and a launch that writes everything and
  then commits once fails `commits` and stops the run. The prompt says so in decision 3's words, and the stop is
  loud. Fix rounds stay as they are.
- **Fix rounds used.** An undone group is relaunched whole and counts one fix round, as a single launch does today.
- **The comparison is one sample.** Manual-check step 3 runs one story both ways. The default does not change in this
  iteration, so a wrong reading costs nothing until a later story changes it.

## Size estimate

L (about 480 changed lines):
- pull request 1, about 360: `verdict.sh` about 90, `prompt.sh` about 50, the template 8, `prbody.awk` and
  `pr-body.sh` about 25, `smoke-verdict.sh` about 80, `smoke-prompt.sh` about 40, the fixtures about 50, `README.md`
  2, `CHANGELOG.md` 1;
- pull request 2, about 120: `SKILL.md` about 60, `testers-files.md` 4, schema 8, example 1, `README.md` 3,
  `lines.txt` 1, the lines fixture 2, `test-checkpoints.sh` about 30, `test-pr-body-calls.sh` about 10.

## Not done

- The default stays 1. Changing it is a later story, after the comparison of manual-check step 3.
- No measure of a criterion's size: the key groups every story's criteria by count, not by how small each is. The
  spec does not mark criteria as small.
- The tester's and the reviewer's part are not changed (out of scope): one tester launch, one code review after the
  last criterion launch, the same fix rounds.
- `/fix` is not changed. A bug has no criteria.
- The body counts the implementer's launches of the run up to the build only. Check fix rounds of step 9 build no
  body and are not counted there. Launches of an earlier run of a resumed story, and of other parts, are not summed.
  `history.sh` shows them per issue from the `launch` records.
- No new step name, no slot marker change, no status change, and no change to the clean stop's line or its count of 6.
- `verdict.sh --checkpoint`, `--criteria`, `scripts/resume.sh` and the subject pattern are unchanged.

## Left

- The issue's title says "as few launches as its size allows". This spec reads "size" as the number of criteria up
  to a configured cap (decisions 1 and 2), not as the spec's size estimate (S, M, L) or the size of each criterion.
  The maintainer should accept that reading at approval. Grouping by the spec's size estimate would need the spec
  writer to mark it in a form a command reads, which is more than the issue asks.
- The cap of 6 is tied to the clean stop's count. A larger cap would mean changing that count, which iteration 99
  fixed.
