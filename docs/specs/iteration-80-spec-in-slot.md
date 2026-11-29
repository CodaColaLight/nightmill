# Iteration 80: /spec writes and reviews the spec in a slot, so a spec in progress shows in the slot table

Status: delivered in iteration 80 (PR #425)

Story #204, epic #47 (unattended runs). `/spec` no longer creates its branch in the main checkout and switches that
checkout to it. When the project has slots, it takes one with
`slot.sh --take <git.specPrefix><N>-<slug> --skip-warmup`, and the spec writer and the spec reviewer work in that
slot's worktree. The session commits, pushes and opens the spec pull request from there, reports each step to the slot
with `--skill spec`, and frees the slot with `--abandon` when the run ends, whether it finished or stopped. The
local branch is kept. A new config key, `worktrees.specWarmup` (default `false`), lets a project run the warm-up for a
spec's take anyway. `/init`'s run permissions get one slot rule for a push with the spec prefix. Without slots,
`/spec` runs as it does today. Changes `skills/spec/SKILL.md`, `skills/workflow/SKILL.md`, `skills/init/SKILL.md`,
`schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`, `tests/lint.sh`,
`tests/smoke-slot.sh` and `CHANGELOG.md`. No script changes.

**Never auto-merged, and not paired.** The new config key is a story trigger, so `/next` opens the implementation
pull request without `--auto`, and the maintainer merges it by hand with `gh pr merge <n> --auto --squash`.
`skills/workflow/SKILL.md` and `schema/nightmill.schema.json` are in `parallel.hotFiles`, and `parallel.doNotPair`
names two tasks that both change the schema. So this iteration is not paired with any other story that changes
either file, and its branch is rebased on the latest `main` before its pull request opens.

## Story trigger and manual check

- **A story trigger: "a new, renamed or removed config key".** `worktrees.specWarmup` is new (decision 3). It goes into
  the schema with a description and a default, into `templates/nightmill.example.json` and into the README's
  configuration table. No key is renamed or removed.
- **Not "a change to the status flow or who sets a status".** `/spec` sets Spec and Spec review at the same steps as
  before, and never sets Ready or Approved. No decision record is needed.
- **Not "a change to the slot marker format".** The marker keeps its keys (`slot`, `branch`, `since`, `skill`,
  `role`, `step`, `reported`, and `state`/`pid` for a claim). `spec` is a new value of `skill`, and `specWriter` and
  `specReviewer` are new values of `role`. `--report` already accepts any name of 1 to 40 letters, digits or `-`, so
  a marker that `/spec` writes is read by the previous version as it is.
- **The manual check applies**, because `skills/` changes (`skills/spec`, `skills/workflow`, `skills/init`). Its
  steps are under Tests.
- **Shells.** The issue's "Both shells" invariant now reads **Bash only** (decision record 0004, invariant in
  `.claude/nightmill.json`). No script changes, and no PowerShell file is added or edited. The one new smoke step goes
  into `tests/smoke-slot.sh`, which `tests/check.sh` runs and CI runs in bash on Ubuntu and in Git Bash on Windows.

## Facts this rests on

Read on `531c985` (main, "Iteration 78: a slot whose check runs is refreshed and shows running").

- `skills/spec/SKILL.md` "The spec writer" step 1 requires a clean working tree, runs `git fetch origin` and
  `git switch -c <git.specPrefix><N>-<slug> origin/<git.baseBranch>` in the session's checkout, and remembers the
  branch it came from. Step 4 (the pull request), step 5 (the clean-up after a stop), "The extra review round" step 1
  and "The checks of the spec pull request" step 1 all switch back to that branch or to the spec branch. Its section
  on the checks says "`/spec` takes no slot and reports nothing; its checkout is the session's."
- `scripts/slot.sh --take <branch> [--skip-warmup]` reaps the slots whose PRs have merged, claims a free slot, and
  creates the branch from `origin/<git.baseBranch>`. If the local branch already exists, the take switches to it.
  It then runs `worktrees.warmup`, except with `--skip-warmup` (the `warmup` function returns at once), and prints
  `Slot N is yours`. When every slot is busy it exits 1 with `all <k> slots are busy; see slot.sh --status`.
- `--abandon N` refuses a slot whose take is still live, a worktree with uncommitted files, and a worktree on another
  branch. Otherwise it detaches the worktree at `origin/<git.baseBranch>`, removes the marker, writes a `free` ledger
  line (`abandoned`, no PR, no issues) and prints
  `Slot N is free (was <branch>; the local branch is kept, delete it yourself if unwanted).` `--release N` frees a
  slot only for a merged PR whose head is the branch tip, and deletes the local branch.
- `--report <step> --slot N --skill <s> --role <r>` accepts any name that matches
  `^[A-Za-z0-9][A-Za-z0-9-]{0,39}$`. `--status --porcelain` prints, per busy slot, field 6 the agent state
  (`running`, `stalled`, `unknown`), field 7 the skill, field 8 the role, field 9 the step and field 10 the report time.
  A free slot within the count prints `<n> TAB free`. `scripts/lib/status.awk`, `scripts/lib/dashboard.awk` and
  `scripts/panel.sh` print the skill and role they read and do not filter them. So no script needs to change.
- `/fix all` (iteration of #182, "Freeing the slot once the PR is open" in `skills/fix/SKILL.md`) frees a slot with
  `--abandon` once the branch's last commit is the head of the open PR and the tree is clean. This iteration follows
  that rule.
- `/init`'s **Run permissions** B list has 21 rules per slot. Among them are `git -C <S> push -u origin <Fe>*` and
  `<Fx>*`, but there is no rule for `<Sp>*`. Without one, a push from a slot with the spec prefix prompts.
- `scripts/lib/history.awk` counts the fix rounds per issue only for takes whose `free` line names issues, which is a
  release or a reap. An abandoned take has none, so a spec's slot counts toward slot utilisation and not toward an
  issue's fix rounds. This is the same as for `/fix all`.

## Decisions

1. **With slots or without.** `/spec` works in a slot when the base-branch configuration has a `worktrees` object.
   This is the same test that `/next` and `/fix` use ("a run without slots (no `worktrees`, ...)"). Without one,
   every rule of this iteration is skipped, and `/spec` keeps today's flow word for word: a clean tree,
   `git switch -c`, the switch back, and no reports.

2. **The take, and when it happens.** The order of the run becomes: pick the issue (step 1), check for a free slot
   (decision 6), set Spec (step 2.1), pick N and claim its milestone (step 2.2 with decision 9), and then take the
   slot. The take runs before the writer is counted or launched:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --take <git.specPrefix><N>-<slug> --skip-warmup`. `--skip-warmup` is
   left out only when `worktrees.specWarmup` is `true` (decision 3). Right after `Slot <n> is yours`, the session
   reports `slot-taken` and from then on passes `--slot <n>` to the gate. Every git command of the run in the slot,
   the session's own included, is `git -C <absolute slot path> ...`, never `cd <slot> && git ...`. The main checkout
   is never switched, and its working tree does not have to be clean. The clean-tree rule of today's step 1 applies
   only without slots. The room check runs before the take only when the warm-up runs, because a take without a
   warm-up starts no build.

3. **The warm-up (criterion 8).** A spec only writes one Markdown file, so the take skips the warm-up by default. The
   new key `worktrees.specWarmup` is a boolean, default `false`. Set to `true`, it makes every take of `/spec` (first
   take, resumed take, extra review round, check fix round) run `worktrees.warmup` as `/next` does. One example of why
   a project would want that: a check that a check fix round runs needs built output. The value is read from the
   base-branch configuration. A non-boolean value is not used. The session prints
   `worktrees.specWarmup must be true or false; skipping the warm-up` once and goes on without the warm-up. The
   schema marks the key as boolean, so `validate-config` rejects a non-boolean value as well. The key is the smallest
   way to keep "a project can still require it". The other option, honouring a flag on each `worktrees.warmup` entry,
   would add a key per entry and make the warm-up rules harder to read.

   Schema entry, under `worktrees.properties`, after `warmup`:
   `"specWarmup": { "type": "boolean", "default": false, "description": "true runs the worktrees.warmup commands when /spec takes a slot too; by default /spec takes its slot with --skip-warmup, because a spec only writes a document." }`
   The example config gets `"specWarmup": false` after `warmup`. The README row for `worktrees` gets
   `, and specWarmup (default false): run the warm-up when /spec takes a slot, which it otherwise skips`.

4. **What the writer and the reviewer are told (criterion 9).** The writer's prompt keeps its sentence. Only the
   placeholder changes: `Work in the checkout at <absolute slot path>, on branch <branch>; it is up to date with
   <git.baseBranch>.` After it comes one new sentence:
   `Use that absolute path for every file you read or write; your working directory is not that checkout.` The paths
   of the specs and decisions it is told to read, and the spec file's path, are absolute paths in the slot. The
   instruction "Do not commit and do not push, ... do not create or switch branches, do not edit any other file, ..."
   is unchanged word for word. The reviewer's prompt gets the slot's paths for `<absolute path of the spec>`,
   `<absolute repository path>` and the two directories. Without slots, both prompts get the main checkout's path, as
   today.

5. **The form check, in the slot.** "Read the result" checks `git -C <slot path> status --porcelain
   --untracked-files=all`. It must list exactly one path, the spec file, or none in a resumed S5 as today. Before the
   writer's first launch, the session records whether `<main checkout>/<spec path>` exists. After each writer's
   result, a spec file at that path in the main checkout that did not exist before is a wrong form. That gives
   `Stopped: the specWriter returned partial: the spec file was written in the main checkout, not in slot <s>`. The
   session does not delete or move that file, because only the maintainer deletes files.

6. **No free slot (criterion 5).** `/spec` stops and does not wait. Nothing tells a session when a slot frees, and
   nothing in the skills sleeps. The driver, or the maintainer, runs `/spec` again later. Before the first change
   (after the `Picking` line and the reading of the issue, before step 2.1), the session runs
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --reap`, then `slot.sh --status --porcelain`. When no line has field
   2 `free`, it changes nothing and prints
   `Stopped: no slot is free for the spec of #<n>: all <k> slots are busy; see slot.sh --status. Nothing was changed; the status of #<n> is <status>.`
   Here `<k>` is the number of busy lines whose field 5 is not `retiring`, and the text after the first colon is the
   take's own message. A resumed run whose branch a slot already holds (decision 8) skips this check. If the take
   itself still fails after the check passed (another run took the last slot in between), the stop line is
   `Stopped: the slot could not be taken: <the take's line>. The status of #<n> is Spec.` That line holds whatever
   the take printed, `all <k> slots are busy` included. No branch exists then, so the existing "No artefact" refusal
   tells the maintainer to move the story back. `/spec` never falls back to the main checkout when slots exist.

7. **Freeing the slot (criteria 3 and 4).** The slot is always freed with `--abandon`, never with `--release`.
   `--release` needs a merged PR and deletes the branch, while `--abandon` keeps the branch, and the branch holds the
   spec's commits. The slot is held through the watch of the checks, so that a check fix round has its checkout and
   the slot shows `watch-checks` while the run waits. It is freed at **the end of the run**, which is one of these:
   step 6 reached (after a green watch, a watch out of time, or no watch), a `Stopped:` line after the take, a
   hand-over of a check fix round, or the end of an extra review round. At the end of the run:
   1. When the spec file is uncommitted and is the only change, commit it as today:
      `git -C <slot path> add <spec file>`, then
      `git -C <slot path> commit -m "docs: iteration <N> spec (#<issue>), unfinished"`, or the existing message of the
      extra round or of the check fix round. Nothing is pushed.
   2. Report `done` (step 6) or `stopped` (every other end) to the slot.
   3. Free the slot only when all three of these hold, checked in this order: no Agent call of this run is running;
      `git -C <slot path> status --porcelain --untracked-files=all` prints nothing; and
      `git -C <slot path> symbolic-ref --short HEAD` prints the spec branch. Then run
      `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --abandon <n>` and expect exit 0 and `Slot <n> is free`.
   4. Only after a stop: when this run created the branch and nothing is committed on it
      (`git -C <slot path> log origin/<git.baseBranch>..<branch>` was empty before the abandon), delete it from the main
      checkout with `git branch -d <branch>`, after the abandon has detached the slot. If git refuses, leave the branch
      and say so; never force it. A branch the run did not create is never deleted.

   At step 6 the branch's last commit is the head of the open PR. That is the rule of #182: the work is on its PR, and
   nothing is uncommitted. After a stop, the work stays as a local commit, unpushed, on the kept branch (criterion 4).
   When check 3 fails, or the abandon exits non-zero, the slot is **held**: nothing is changed. The final message
   ends with
   `Slot <s> is held: <the check that failed, or the abandon's line>; free it with slot.sh --abandon <s> once it is dealt with.`
   Check 3 can fail only when a file other than the spec file is uncommitted, and that file is never committed,
   discarded or deleted by the session. Nothing is reported to a freed slot: its number may already belong to
   another run.

8. **Resuming in a slot.** "Resuming a story" changes as follows. The tables keep their rows, their order and their
   refusals.
   - **The branch**: found as today. A branch only on `origin` is created locally with
     `git branch --no-track <branch> origin/<branch>` before a take, as `/next` does. This replaces
     `git switch -c <branch> origin/<branch>`.
   - **The slot**: the busy line of `slot.sh --status --porcelain` whose field 3 is the branch. When field 6 is
     `running`, field 9 is `taking`, or field 9 is `take-died`, the run is refused with `/next`'s three lines, `/next`
     replaced by `/spec`. A `stalled`, `unknown` or `done` slot is reused as it is, with no take. A branch checked out
     in a worktree that is no slot (for example, the main checkout that an earlier version of `/spec` left on it) is
     refused with today's line `#<n>: <branch> is checked out in <path>; ... Nothing was changed.`
   - **Which rows need a slot**: S4, S5 and S6 need the slot before the review or the writer. They reuse the slot
     that holds the branch, or else take one with `--take <branch> --skip-warmup` (decision 3). Right after, they
     report `resumed` (role `session`). S1 and R1 need one only for a check fix round, and take it before the round's
     producer, in the same way. A take that fails is the hand-over with the reason
     `the slot could not be taken: <the take's line>`. S2 and R2 need no slot. A resumed run that needs a slot and
     does not hold one runs the free-slot check of decision 6 before its first change.
   - **The tree**: the slot's tree must be clean, except in S5 when the spec file is the only uncommitted change. Any
     other uncommitted path stops the run with
     `Stopped: slot <s> (<branch>) of #<n> has uncommitted files from an earlier run: <paths, at most 10, then "and <k> more">. Nothing else was changed; commit, stash or discard them and run /spec <n> again.`
     The run reports `stopped` and leaves the slot held, because the slot and its files are the earlier run's.
   - S5's "Found" cell reads `(committed `, unfinished`, or uncommitted in the slot that holds the branch, or without
     slots in the session's checkout)`.

9. **Two specs at once (criterion 6).** Two `/spec` runs in two sessions use two slots, and each keeps its own
   branch, files and slot. They share only the base branch. Agents are counted and the room is checked by today's
   rules before every launch. With slots, the iteration number becomes the one other thing that two parallel runs
   could share. So step 2.2 claims N by creating its milestone:
   `gh api -X POST repos/<owner>/<repo>/milestones -f title=<the milestone name>`. GitHub refuses a second milestone
   with the same title (HTTP 422, `already_exists`). On that answer, N is taken: pick N again by today's rule (which
   now sees that milestone), at most 3 tries in all. After the third refusal, stop with
   `Stopped: no free iteration number for #<issue> after 3 tries (last <N>). The status of #<issue> is Spec.` A
   resumed run keeps its milestone and claims nothing. Only the run whose create succeeded puts the issue in the
   milestone and names its branch with that N.

10. **The steps reported (criterion 2).** The command is
    `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --report <step> --slot <n> --skill spec --role <role>`. A report
    that fails never stops the run, and a failed report is named once in the final message, as in `/next`. The
    session makes every report. The writer's prompt gets no report paragraph, so its instructions stay as they are
    (criterion 9).

    | When | Role | Step |
    |---|---|---|
    | right after the take | `session` | `slot-taken` |
    | when a resumed run has its slot | `session` | `resumed` |
    | just before the writer's launch | `specWriter` | `write-spec` |
    | just before each launch of the spec reviewer | `specReviewer` | `spec-review` |
    | just before the writer's launch for fix round k ("The spec review" step 4; in the extra round k is `review.maxFixRounds + 1`) | `specWriter` | `fix-round-<k>` |
    | the commit, the push and the pull request (step 4) | `session` | `pull-request` |
    | before each watch call (step 5) | `session` | `watch-checks` |
    | just before the writer's launch of check fix round k | `specWriter` | `check-fix-<k>` |
    | just before the reviewer's launch of check fix round k | `specReviewer` | `check-review-<k>` |
    | after a hand-over | `session` | `handed-over` |
    | at step 6, before the slot is freed | `session` | `done` |
    | on any other `Stopped:` line after the take, before the clean-up | `session` | `stopped` |

    A writer that runs longer than `worktrees.stalledAfterMinutes` shows `stalled` until its next report. That is the
    rule today, for a long code review too.

11. **The extra review round and the check fix rounds.** Their step 1, "The checkout", becomes the slot. A check fix
    round uses the slot that the run holds through the watch (decision 7), or the slot of decision 8 in a resumed S1
    or R1. The extra review round comes after step 6 has freed the slot, so it takes one again with
    `--take <branch>` (with `--skip-warmup` unless `worktrees.specWarmup` is true), reports `slot-taken`, and frees
    the slot at its end by decision 7. A failed take ends the round with the reason
    `the slot could not be taken: <the take's line>`. In a slot, "the round's paths" is
    `git -C <slot path> diff --name-only --no-renames <the pull request's head>`, and the push is
    `git -C <slot path> push -u origin <branch>`. No rule switches back. Without slots, both rounds stay as they are
    today.

12. **The permission rule.** `/init`'s **Run permissions** B list gets a 22nd rule per slot after
    `Bash(git -C <S> push -u origin <Fx>*)`: `Bash(git -C <S> push -u origin <Sp>*)`. The count becomes
    `21 + 22 × worktrees.slots` (65 rules for 2 slots, 109 for 4), in the init skill and in the README. Without it, an
    unattended run would stop at a prompt on the spec's push, which is what epic #47 removes. A project gets the rule
    when it runs `/init` again. The B list's other rules already cover the other slot commands of `/spec` (`status`,
    `diff`, `log`, `add`, `commit`, `symbolic-ref`, `rev-parse`).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `/spec` takes a slot for the spec branch, writes and reviews the spec in that slot's worktree, and the main checkout is neither switched nor required to be clean | Decisions 1, 2, 4, 5 |
| 2 | The slot reports its steps with skill `spec` and the role of the agent working, so `/status`, the dashboard page and the panel show it as running or stalled | Decision 10; Facts (no script change) |
| 3 | The slot is freed when the spec is on its pull request and nothing is uncommitted, or when the run stops; a finished or failed run never leaves a busy slot behind | Decision 7 (and its one held case, see Left) |
| 4 | A stop after the spec file exists keeps the work as a local commit, nothing pushed, in the slot's worktree, and the slot is then freed with the branch kept | Decision 7, steps 1 to 4 |
| 5 | When no slot is free, `/spec` says so and waits or stops with the existing message; no switch of the main checkout as a fallback | Decision 6 |
| 6 | Two specs at the same time in two slots, within the agent limit and the room check, nothing shared except the base branch | Decisions 2, 9 |
| 7 | In a single checkout without slots, `/spec` works as it does today | Decision 1 |
| 8 | The take skips the warm-up when the spec only writes a document, and a project can still require it | Decision 3 |
| 9 | The spec writer is told the slot's path; the instruction that it changes no other file and creates no branch is unchanged | Decision 4 |
| 10 | The lint pins the new wording of the skill, and the README and the workflow skill describe that a spec uses a slot | Files touched (workflow, README); Tests (lint section) |

## Tests

New lint section `== /spec works in a slot` in `tests/lint.sh`. Each pin is a `grep -qF` on the file named. A missing
pin prints `FAIL: <file> does not say the spec-in-slot item: <text>`.

- Criterion 1: lint pins in `skills/spec/SKILL.md`: `scripts/slot.sh" --take <git.specPrefix><N>-<slug>`,
  `git -C <slot path> commit -m "docs: iteration <N> spec (#<issue>)"`, `git -C <slot path> push -u origin <branch>`
  and `the main checkout is never switched`. A negative pin: the file no longer contains `` `/spec` takes no slot ``.
  The existing pins `git fetch origin`, `git switch -c` and `git push -u origin` stay, for the path without slots.
  The loop "the skills' slot git commands each have a B rule" also runs over `skills/spec/SKILL.md`.
- Criterion 2: lint pins `--skill spec --role <role>`, `write-spec`, `spec-review` and `slot-taken` in
  `skills/spec/SKILL.md`. Smoke step `spec take, report and abandon` in `tests/smoke-slot.sh`, in a scratch repository
  with one slot and one `worktrees.warmup` command that writes a file. The step runs
  `--take spec/9-x --skip-warmup` and asserts exit 0, `Slot 1 is yours`, and that the warm-up's file does not exist.
  It then runs `--report write-spec --slot 1 --skill spec --role specWriter` and asserts that the porcelain line of
  slot 1 has field 6 `running`, field 7 `spec`, field 8 `specWriter` and field 9 `write-spec`. Only the manual check
  can show the rows on the dashboard page and in the panel. Their scripts print the fields as they read them, and
  smoke tests already cover that.
- Criteria 3 and 4: the same smoke step commits one file on `spec/9-x` in the slot and runs `--abandon 1`. It asserts
  exit 0, the line `Slot 1 is free (was spec/9-x; the local branch is kept`, the porcelain line `1<TAB>free`, and that
  `git rev-parse --verify refs/heads/spec/9-x` still succeeds. Lint pins in `skills/spec/SKILL.md`:
  `scripts/slot.sh" --abandon <n>`, `Slot <s> is held:` and `, unfinished`. The manual check shows the stop midway.
- Criterion 5: lint pin `Stopped: no slot is free for the spec of #<n>: all <k> slots are busy` in
  `skills/spec/SKILL.md`.
- Criterion 6: lint pin `gh api -X POST repos/<owner>/<repo>/milestones` and `no free iteration number` in
  `skills/spec/SKILL.md`. Two runs at the same time are not tested automatically (manual check, step 2).
- Criterion 7: the pins of the path without slots above (`git switch -c`, `git push -u origin`), plus a lint pin of
  the sentence `Without slots, `/spec` runs as it does today`.
- Criterion 8: lint pins `--skip-warmup` and `worktrees.specWarmup` in `skills/spec/SKILL.md`. A lint pin of the
  schema entry: the text `"specWarmup": { "type": "boolean", "default": false,` is in `schema/nightmill.schema.json`.
  `json_get worktrees.specWarmup` on `templates/nightmill.example.json` prints `false`. `specWarmup` is in
  `README.md`. The smoke step above covers the skipped warm-up.
- Criterion 9: lint pins in `skills/spec/SKILL.md`: `Work in the checkout at <absolute slot path>` and
  `do not create or switch branches, do not edit any other file`.
- Criterion 10: lint pins `` `/spec` writes and reviews the spec in a slot `` in `README.md` and `in `/fix all` and in
  `/spec`` in `skills/workflow/SKILL.md`. Negative pins: `README.md` no longer contains `` `/spec` takes no slot ``. A
  lint pin `Bash(git -C <S> push -u origin <Sp>*)` in `skills/init/SKILL.md` and `21 + 22 × worktrees.slots` in
  `skills/init/SKILL.md` and `README.md`.

**Manual check** (the skill changes), with two slots and a separate checkout of this branch:

1. In a project with `worktrees.slots` 2, put a slot to work elsewhere (`/next N`, or a take by hand plus one
   `--report`). Leave the main checkout on `main` with one uncommitted file. Start `claude --plugin-dir <the separate
   checkout>` and run `/nightmill:spec <a Ready story>`. Confirm the following. The `Picking` line appears. The take
   prints `Slot 2 is yours` and runs no warm-up. `/nightmill:status`, the dashboard page and the slots pane show slot
   2 with skill `spec`, role `specWriter` and step `write-spec`, `running`. The main checkout stays on `main` with its
   uncommitted file.
2. Start a second session and run `/nightmill:spec <another Ready story>` while the first is writing. Confirm that it
   stops with `Stopped: no slot is free for the spec of #<n>: all 2 slots are busy; ...` and changes nothing. Then free
   the other slot, run it again, and confirm that the second spec gets the other slot and a different N.
3. Stop the first run midway, after the spec file exists, by touching `.claude/nightmill-pause` or interrupting the
   session after the writer returned. Confirm the following. The spec is committed `, unfinished` on the spec branch
   and not pushed. The slot reported `stopped`, and then `slot.sh --status` shows it free. The branch exists. The
   main checkout is untouched.
4. Run `/nightmill:spec <n>` again. Confirm that it resumes at S4 or S5 with `--take <branch>`, reports `resumed`,
   opens the spec PR from the slot, reports `watch-checks`, and frees the slot at step 6.
5. With no `worktrees` in a test project's config, run `/nightmill:spec` and confirm today's flow: clean tree required,
   the switch, the switch back.

## Files touched

- `skills/spec/SKILL.md`: decisions 1 to 11. The free-slot check of decision 6 goes before step 2.1. Steps 2 and 4
  to 6 apply in the slot. "Resuming a story" changes by decision 8. "The spec writer" steps 1, 4 and 5 and the prompt
  change by decisions 2, 4, 5 and 7. "The spec review" prompt changes by decision 4. "The extra review round" and "The
  checks of the spec pull request" change by decision 11. There is a new section "Reporting the steps" (decision
  10). The pause paragraph gets `--slot <n>` once a slot is taken. The sentence `` `/spec` takes no slot and reports
  nothing; its checkout is the session's. `` goes. Every text of the single-checkout path stays and is marked
  "Without slots".
- `skills/workflow/SKILL.md`: in "Picking an issue" rule 1, `its slot (the busy slot holding that branch, `/next`
  only)` becomes `` (the busy slot holding that branch, `/spec` and `/next`) ``. In "Parallel work" the first item
  reads `... free it after the merge (`--release N`), or, in `/fix all` and in `/spec`, once its pull request is open
  and its branch pushed or its run stopped (`--abandon N`; see those skills) ...`, and the steps are `in `/next`,
  `/fix` and `/spec``. In "Watching the checks", the checkout of step 2 reads `/spec`'s slot, or its single checkout
  switched to the spec branch. Step 4's `/spec` paths gain the `git -C <slot path>` form. The line on a missing local
  ref names `/spec` rows S1 and R1 beside `/next` row N1. The room-check item keeps "`/spec` does its clean-up of
  "The spec writer" step 5", which now frees the slot.
- `skills/init/SKILL.md`: the B list gets `Bash(git -C <S> push -u origin <Sp>*)` (22 rules per slot), and the count
  line becomes `21 + 22 × worktrees.slots` rules and one directory: 65 rules for 2 slots, 109 for 4.
- `schema/nightmill.schema.json`: `worktrees.specWarmup` (decision 3).
- `templates/nightmill.example.json`: `"specWarmup": false` in `worktrees`.
- `README.md`: in the commands table, the `/nightmill:spec` row adds `in a slot (or, without slots, in a branch of the
  checkout)`. In "Why slots", one sentence: `` `/spec` writes and reviews the spec in a slot, taken without the warm-up
  (`worktrees.specWarmup` true runs it), and frees it with `--abandon` when its run ends, finished or stopped; the
  local branch is kept. `` In "What a slot's agent is doing", `/next` and `/fix` become `/next`, `/fix` and `/spec`, and
  the sentence `` `/spec` takes no slot and is not shown. `` goes. In the stages paragraph, `` `/spec` takes no slot
  and is not recorded. `` becomes `` A take of `/spec` is freed with `--abandon`: `--last` shows it, `--issue` does not. ``
  In "How the work went", `` Spec review rounds (`/spec` takes no slot) `` becomes `Spec review rounds (a spec's slot
  is abandoned, so its rounds count toward no issue; its time counts toward the slots)`. In the run permissions, the
  slot item names a push `with the spec, feature or fix prefix`, and the count becomes `21 + 22 × worktrees.slots`
  rules (65 for 2 slots). The configuration table's `worktrees` row gets the text of decision 3.
- `tests/lint.sh`: the section of Tests, and `skills/spec/SKILL.md` in the B-rule loop.
- `tests/smoke-slot.sh`: the step `spec take, report and abandon`.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 80: /spec writes and reviews the spec in a slot (taken with --skip-warmup unless the new key worktrees.specWarmup is true), reports its steps with skill spec, and frees the slot with --abandon when its run ends, keeping the branch; the main checkout is no longer switched. /init adds a slot rule for a push with the spec prefix. Without slots /spec is unchanged (#204).`

## Risks

- **A slot per spec.** A spec now takes a slot that a `/next` or `/fix` could have used, for the writer, the review
  and the watch, about as long as the spec run takes. Freeing at the end of the run (decision 7) limits that. The watch
  holds the slot for at most `review.watchChecksMinutes`.
- **The rule is missing until `/init` runs again.** A project that does not run `/init` again after the upgrade
  gets a prompt on the spec's push from a slot. The init report already says to run it again after a version change.
- **The previous version and the new key.** The previous version's `validate-config` warns about
  `worktrees.specWarmup` as an unknown key, and fails only with `--strict`. The skills run it without `--strict`, so
  that version still reads the config. A slot marker of a spec reads the same in both versions.
- **A race after the free-slot check.** Another take can claim the last slot between the check and the take. The run
  then stops at Spec with no branch, and the maintainer moves the story back (decision 6). The check removes the
  common case: a full set of slots at the start.
- **The milestone claim.** If the POST fails other than with HTTP 422, the run stops with its first line as today's
  failed `gh` calls do. A project whose token cannot create milestones could not run `/spec` before either.
- **Stale local branches.** Each abandoned spec slot keeps its local branch, as today's switch back did. Nothing deletes
  them after the merge, and `git branch -d` by hand does.
- **Smoke time.** The new smoke step takes one take, one report and one abandon in a scratch repository. That is about
  as long as the existing abandon step, well within `verification.stepBudgetSeconds` (120 s) for `smoke-slot`.

## Size estimate

M: about 250 changed lines. That is `skills/spec/SKILL.md` about 140 (the new reporting table 20, the resumed rows 25,
the writer and the clean-up 40, the rounds 25, the free-slot check and the milestone claim 20, the prompts 10),
`skills/workflow/SKILL.md` 10, `skills/init/SKILL.md` 4, the schema 1, the example 1, `README.md` 15,
`tests/lint.sh` 40, `tests/smoke-slot.sh` 35 and `CHANGELOG.md` 1.

## Not done

- No change to `scripts/slot.sh` or any other script. `--skip-warmup`, `--report` and `--abandon` already do what
  `/spec` needs.
- No issue number in the marker (iteration 79). A spec's slot shows its branch, skill and role. The `Issue` column of
  iteration 79, once it is there, shows `unknown` for it until `/spec` passes `--issue`, which is a story of its own.
- No change to how the spec is written or reviewed: the writer, the reviewer, the rounds, the form, the pull request
  and its body all stay the same.
- No change to the status flow or to who sets a status. Spec is still set before the take.
- No slot for `/story` or `/status`.
- No wait for a free slot. `/spec` stops instead (decision 6).
- No report from the spec writer itself (decision 10). Its prompt keeps its instructions.
- No protection against two runs that pick the same Ready story without a number at the same moment. The same holds
  for `/next` today.
- No deletion of the local spec branch after its merge, and no `--release` of a spec slot.
- No PowerShell file, and no change to `skills/next/SKILL.md` or `skills/fix/SKILL.md`.

## Left

- Criterion 3 says that a finished or failed run "never leaves a busy slot behind". Decision 7 holds the slot in one
  case: a file other than the spec file is uncommitted in the slot, which happens only when the writer broke its
  prompt. Freeing the slot would mean discarding that file, and the hard rules say files are deleted only after
  asking. The run says so, and names the abandon that frees the slot. The maintainer may prefer another rule for this
  case, for example stashing the file under a named message before the abandon.
- Decision 9 (the milestone claimed by a POST, three tries) and decision 12 (the push rule in `/init`) go slightly
  beyond the agent notes. They are what criterion 6 and the epic's unattended runs need once two specs can run at the
  same time from slots. The maintainer may move either one to a story of its own.
