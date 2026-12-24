# Iteration 126: a docs-only follow-up commit of /next runs the docs pass, not the affected check of the branch

Status: delivered in iteration 126 (PR #665)

Story #643, taken outside the budget epic #337 by the maintainer's answer `Take it`; its parent epic is #533. Today
every check in a slot runs the full check or the affected check, and the affected check tests every path the branch
changed against `origin/<git.baseBranch>`, so the commit of the delivered status line (step 6 of `/next`) pays again
for all the code the checkpoints already checked. After this iteration `slot.sh --run-check` has a third form, **the
docs pass** (`--docs-since <ref>`, decision 1): it runs the affected check over only the paths changed since `<ref>`
when every one of them is a docs path (decision 2), and the affected check of the branch as today when one is not.
`/next` uses it for the status-line commit (decision 3) and for the check before the pull request when a producer ran
in the run and the rebase or merge and the CHANGELOG entry changed only docs paths (decision 4). Changes
`scripts/slot.sh`, `skills/next/SKILL.md`, `skills/workflow/verify.md`, `tests/smoke-slot.sh`,
`tests/test-next-status-line.sh`, `tests/check.sh` (one map entry and its header comment), `README.md` and
`CHANGELOG.md`.

## Story trigger and manual check

**Not a story trigger.** No status, and no rule on who sets one, changes, so no decision record is needed. No config
key is added, renamed or removed: the docs paths are read from the existing keys `iterations.specDir`,
`iterations.decisionsDir` and `iterations.changelog`. The slot marker format does not change: the docs pass writes a
paths file beside the marker (decision 1, step 4) and never writes the marker other than the refresher does today.

**The manual check applies**: `skills/next/SKILL.md` and `skills/workflow/verify.md` change (path `skills`). Run
`/next` on a story with one criterion in a scratch project with `claude --plugin-dir <this checkout>`, in a slot, and
watch the status-line step run `slot.sh --run-check --slot <n> --quiet --docs-since HEAD`, whose first line is
`check: DOCS PASS: 1 changed path since <hash>, all docs; the affected check of those paths follows`.

**Shells**: bash only (decision record 0004), in bash on Linux and macOS (bash 3.2 included) and in Git Bash on
Windows; no `.ps1` file is added or changed. Steps: `tests/smoke-slot.sh` (new section) and
`tests/test-next-status-line.sh` (new checks).

## Facts this rests on

Read on `spec/126-docs-only-follow-up-commits` at f68ce6a (equal to `main`) on 2026-12-24.

- `skills/next/SKILL.md` step 5 rebases (or, for a branch on `origin`, merges `origin/<git.baseBranch>`), resolves a
  conflict in exactly `<iterations.changelog>`, adds the CHANGELOG entry and runs one check before the pull request;
  step 6, "The delivered status line", item 3 runs the check again before the commit of the spec's status line.
- `/next` writes no README row and no spec index; the only docs commit after the pull request opens is the status line.
  The merge of step 5 is the only merge `/next` makes (`resume.md`, `parts.md` and the shared steps make none).
- `slot.sh --run-check --slot N [--affected] [--quiet]` runs `verification.check` (with ` --affected`) in the slot;
  `--affected` of `tests/check.sh` tests the paths changed against `origin/<git.baseBranch>`.
- `tests/check.sh --affected` reads its changed paths from the file `NIGHTMILL_CHECK_PATHS` names when set and then
  calls no git; its first line then ends `(against NIGHTMILL_CHECK_PATHS)`. Its map has `lintonly docs/*`, so a
  changed spec alone runs the lint alone; `CHANGELOG.md` and `README.md` select their mapped steps.
- The last full check of this repository took 11m39s against a budget of 6m00s (`verification.checkBudgetSeconds`
  360).

## Decisions

**1. The docs pass: `slot.sh --run-check --slot N --docs-since <ref> [--quiet]`.** A new option of `--run-check`;
`--docs-since` together with `--affected` is a usage error (exit 2, the usage text). The options are read in any order,
as `--affected` and `--quiet` are today. A skill writes the command as `--run-check --slot <n> --quiet --docs-since <ref>`,
`--quiet` before `--docs-since`: the lint's section "the check runs quiet in a slot" (`tests/lint.sh`) extracts
`--run-check --slot <n>( --affected)?( --quiet)?` from every skill file and fails an occurrence that does not end in
` --quiet`, so that order keeps it green unchanged, and `tests/lint.sh` is not touched. In the slot's worktree, in order:

1. `<ref>` must name a commit: `git -C <dir> rev-parse -q --verify "<ref>^{commit}"`. Else
   `slot: --docs-since: <ref> is not a commit` on standard error, exit 1, nothing run.
2. The changed paths are the union, sorted and without duplicates, of
   `git -C <dir> -c core.quotepath=off diff --name-only --no-renames <ref>` (the working tree, staged or not, against
   `<ref>`) and `git -C <dir> -c core.quotepath=off ls-files --others --exclude-standard`. A git call that fails:
   `slot: --docs-since: git could not list the changed paths: <first line of git's message>`, exit 1, nothing run.
3. No path: prints `check: DOCS PASS: no path changed since <short hash>; no step runs` and then
   `DOCS PASS: nothing to check`, exit 0; the check command does not run.
4. Every path a docs path (decision 2): prints
   `check: DOCS PASS: <k> changed path(s) since <short hash>, all docs; the affected check of those paths follows`
   (`path` for 1, `paths` otherwise), writes the paths, one per line, to `<root>/.slots/slot-<N>.docs-paths` (written
   to a temporary file in that folder and moved into place; removed by the EXIT trap of `--run-check`), and runs
   `verification.check` with ` --affected` appended and `NIGHTMILL_CHECK_PATHS` set to that file in its environment.
   **This changes a rule of iteration 59**: its decision 2 has `NIGHTMILL_CHECK_PATHS` "For the tests only"; from this
   iteration it is also set in real runs, by the docs pass of `slot.sh --run-check` and by nothing else. What
   `tests/check.sh` does with it is unchanged (the paths read from the file, git not called, `<ref>` in its lines
   `NIGHTMILL_CHECK_PATHS`), and CI still does not set it. The header comment of `tests/check.sh` says so (Files
   touched); `docs/specs/iteration-59-affected-steps-check.md` is not edited, as a delivered spec is not.
5. A path that is not a docs path: prints
   `check: DOCS PASS: <the first such path, in sorted order> is not a docs path; the affected check of the branch follows`
   and runs `verification.check --affected` as `--affected` does today, `NIGHTMILL_CHECK_PATHS` not set.
6. Steps 4 and 5 run exactly as `--run-check --affected` does today: the refresher, `--quiet` (its file and printed
   lines follow the `check: DOCS PASS:` line, which is printed in either mode), the exit code of the check.

*Why*: the selection lives in the check command, which already maps paths to steps; the docs pass only narrows the
paths. A check command that does not read `NIGHTMILL_CHECK_PATHS` runs its plain affected check, so nothing is weaker
than today. *Rejected*: running no check at all for a docs-only commit (the `(or none)` of the criterion): this
repository's lint checks the words, the spec template and the changelog of a docs file, and a red lint on the base
branch costs more than the pass; a nothing-changed tree (step 3) is the only case that runs nothing.

**2. A docs path.** A path is a docs path when it does not start with `.claude/` or `.github/` and one of these holds,
the key values read from the base-branch configuration as `slot.sh` reads `verification.check`, with their schema
defaults when absent and a trailing `/` removed: it equals `iterations.changelog`; it starts with
`<iterations.specDir>/`; it starts with `<iterations.decisionsDir>/`; or it equals `README.md`. An empty value counts
for nothing. No other path is a docs path, whatever its extension: in this repository a skill or an agent is a `.md`
file and is code.

**3. The status-line step (step 6, "The delivered status line", item 3).** The check there becomes the docs pass with
`<ref>` `HEAD`: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --quiet --docs-since HEAD`. The
item says so in its text: the spec is the only path the step changes, so the docs pass runs the affected check of that
path alone (the lint, in this repository), and any other changed path makes it the affected check of the branch.
Green and red are read as in decision 5; items 4 and 5 are unchanged. Without slots the check stays
`<verification.check> --affected` (Not done).

**4. The check before the pull request (step 5).** Right before the rebase or merge the session records
`<pre>`, the output of `git -C <slot path> rev-parse HEAD`. The check of step 5 is the docs pass with `<ref>` `<pre>`
(`--run-check --slot <n> --quiet --docs-since <pre>`) when a producer was launched in this run (the run "in which a
producer ran" of step 5 today); otherwise it is the check or the affected check as today, and a run with no producer
launch adds its `check` line from that check as today. So a merge that brings only docs paths from the base, with or
without a resolved CHANGELOG conflict, and the CHANGELOG entry run the docs pass only; a merge or rebase that brings
any other path runs the affected check of the branch (decision 1, step 5). Criterion 3 is applied to this merge, the
only merge `/next` makes, and the docs pass runs there also when no conflict was resolved and the base brought nothing
(the maintainer's answer of 2026-12-24). *Why*: every commit before `<pre>` was made
on a green check by the producer ("never commit red"), so only what changed since then is untested.

**5. What the docs pass counts as (`skills/workflow/verify.md`).** A new paragraph after the affected check's: before a
commit that follows a green commit of the same run, and before the pull request as `/next` step 5 says, the docs pass
may stand for the check. It counts as green when its last line is `AFFECTED CHECK PASSED` (or a passed full check's
line, when the affected check ran the full check) or, for an unchanged tree, `DOCS PASS: nothing to check`. It counts
as a docs pass only when its first line starts with `check: DOCS PASS:` and, except for the unchanged tree, its second
line starts with `check: AFFECTED`; when not (a check command without the affected mode), the agent runs the check
instead, as for the affected check. A `Check:` line may report its last line. The full check still runs before a
release, and CI runs every test.

**6. The CHANGELOG entry and other delivery docs (step 5).** The entry is written in step 5, before the step's one
check and in the one commit of that step, as today. One sentence is added: any other docs edit the project's own
instructions ask of a delivery (a row in the README, a spec index) is made in step 5 too, before that check and in that
commit, never in a commit of its own; the status line of step 6 is the only docs commit after the pull request opens.
This is how criterion 2's "README row" is covered (the maintainer's answer of 2026-12-24): `/next` writes no row of
its own.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | the `next` skill's status-line step runs the docs pass of the check (or none) when the spec file is the only changed path, and says so in its text | Decisions 1, 2, 3 and 5 |
| 2 | the CHANGELOG entry and the README row are written before the one check that precedes the pull request, so a run needs one check, not one per docs commit | Decisions 4 and 6; Tests (criterion 2) |
| 3 | a conflict merge that touches only docs files runs the docs pass only | Decisions 1, 2 and 4 |
| 4 | `tests/lint.sh` still passes and a smoke case covers the docs-only commit | Tests |

## Tests

`tests/smoke-slot.sh`, a new section `== run-check --docs-since (iteration 126)` after the run-check cases, with a
slot whose worktree is a git repository with a commit `c0` and a fake check command (as the run-check cases build it)
that prints `check: AFFECTED fake`, then `paths=<NIGHTMILL_CHECK_PATHS or unset>`, the contents of that file when set,
and `AFFECTED CHECK PASSED`, exiting with the code in a file the case writes (0 unless said). The configuration copy
sets `iterations.specDir` `docs/specs`, `iterations.decisionsDir` `docs/decisions`, `iterations.changelog`
`CHANGELOG.md`.

- Criteria 1 and 4: `docs-only commit`: `docs/specs/iteration-1-x.md` changed against `c0` (its status line rewritten);
  `--run-check --slot 1 --docs-since HEAD` exits 0, line 1 is
  `check: DOCS PASS: 1 changed path since <short c0>, all docs; the affected check of those paths follows`, the fake
  saw `--affected` and `NIGHTMILL_CHECK_PATHS` naming a file whose only line is `docs/specs/iteration-1-x.md`, and the
  file is gone after the run.
- Criterion 1: `docs-only, quiet`: the same with `--quiet`: line 1 is the same `check: DOCS PASS:` line, line 2 is
  `check: AFFECTED fake`.
- Criterion 1: `red`: the same with the fake's exit code 1: `--run-check` exits 1.
- Criterion 3: `merge brings docs`: a commit `c1` adds `docs/decisions/0009-x.md` (untracked in a second case) and
  changes `CHANGELOG.md`; `--docs-since <c0>` runs the docs pass with exactly those two lines, sorted.
- Criterion 3: `not docs`: `scripts/x.sh` changed beside the spec: line 1 is
  `check: DOCS PASS: scripts/x.sh is not a docs path; the affected check of the branch follows`, the fake saw
  `--affected` and `paths=unset`.
- Decision 2: `protected path`: with `iterations.specDir` set to `.claude/specs`, a changed `.claude/specs/a.md` is not
  a docs path (the line names it).
- Decision 1, step 3: `nothing changed`: no change against `HEAD`: exit 0, the output is exactly the two lines of step
  3, and the fake did not run.
- Decision 1, steps 1 and the usage: `--docs-since nosuchref` exits 1 with the line of step 1;
  `--docs-since HEAD --affected` exits 2.

The section sits after `== keep-fresh (iteration 115` and before `== claim (iteration 34)`, so the copy that
`tests/test-smoke-slot-interruption.sh` builds skips it with the other run-check cases.

`tests/test-next-status-line.sh` (its text checks, joined text matched with `case`), new section
`== the docs pass (iteration 126)`: in "The delivered status line" the command
`scripts/slot.sh" --run-check --slot <n> --quiet --docs-since HEAD` comes after the status line and before
`add <the spec>`, and the string `--run-check --slot <n> --affected --quiet` no longer occurs there; step 5 names
`rev-parse HEAD` before `rebase origin/<git.baseBranch>` and names `--run-check --slot <n> --quiet --docs-since <pre>`;
`skills/workflow/verify.md` names `check: DOCS PASS:` and `DOCS PASS: nothing to check`. Its existing order checks
(`--run-check --slot <n>`) keep passing. Criterion 4's lint: `bash tests/lint.sh` passes.

Criterion 2 (decision 6), checks in the same section, each on step 5's text (`$s5`) unless said: `entry for iteration N`
(the CHANGELOG entry) comes before `--run-check --slot <n> --quiet --docs-since <pre>`; the sentence of decision 6
names `a row in the README` and `a spec index`, and both come before that command and before
`git -C <slot path> commit -m "<message>"`; and step 5 names `never in a commit of its own` and
`the only docs commit after the pull request opens`. A check that fails names the string it missed, as the file's
other checks do. Manual scenario: in the manual check's `/next` run, `git -C <slot path> log --oneline <pre>..` once
the pull request is open shows exactly one commit from step 5 (the CHANGELOG entry, with any delivery row) and one
from step 6 (the status line), and the run's output shows one step-5 check, not one per docs edit.

What only the manual check shows: that a real `/next` run takes the docs pass at the status line and the step 5 check.

## Files touched

- `scripts/slot.sh`: `--docs-since <ref>` for `--run-check` (decisions 1 and 2), the usage text and the header comment.
- `skills/next/SKILL.md`: step 5 (`<pre>`, the docs pass for a run with a producer, the sentence of decision 6) and
  item 3 of "The delivered status line" (decision 3).
- `skills/workflow/verify.md`: the paragraph of decision 5.
- `tests/smoke-slot.sh`: the section of Tests.
- `tests/test-next-status-line.sh`: the section of Tests.
- `tests/check.sh`: `test-next-status-line.sh` appended to the `map skills/workflow/*` line, so a change to
  `verify.md` runs it; and in the header comment, the sentence `NIGHTMILL_CHECK_PATHS names a file whose lines are the
  changed paths of --affected; git is then not called.` gains `slot.sh --run-check --docs-since sets it (iteration
  126).` after it (decision 1, step 4). `CI sets none of them.` stays.
- `README.md`: the `scripts/slot.sh` row of the scripts table keeps `--run-check --slot N [--affected] [--quiet]` (the
  lint greps that string) and gains `--run-check --slot N --quiet --docs-since <ref>` after it;
  the `slot.sh --run-check` paragraph gains two sentences: the docs pass and what a docs path is.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 126 (#643): a docs-only follow-up commit of /next no longer pays for the affected check of the whole branch: slot.sh --run-check --slot N --docs-since <ref> (the docs pass) runs the affected check over only the paths changed since <ref> when each is a docs path (the changelog, a file under the spec or decisions folder, README.md; never under .claude/ or .github/), and the affected check of the branch otherwise; /next runs it for the delivered status line and, when a producer ran, for the check before the pull request, so a merge that brings only docs runs the docs pass only.`

## Risks

- A check command that ignores `NIGHTMILL_CHECK_PATHS` runs its plain affected check: no saving, no loss.
- A docs path that a test reads (the README, the changelog) is not skipped: the check command's own map selects its
  tests, as `tests/check.sh` does.
- Decision 4 trusts that the last commit before `<pre>` was made on a green check; a producer that committed red
  breaks a hard rule already, and CI on the pull request runs every test.
- A wrong `iterations.specDir` (for example `.`) would make every path a docs path; it then still runs the affected
  check of those paths, never no check, and `.claude/` and `.github/` are never docs paths.

## Size estimate

M: `scripts/slot.sh` about 60 lines, `tests/smoke-slot.sh` about 80, `tests/test-next-status-line.sh` about 20,
`skills/next/SKILL.md` about 15, `skills/workflow/verify.md` about 8, `README.md` about 5, `tests/check.sh` 3,
`CHANGELOG.md` 1: about 190 changed lines.

## Not done

- `/fix` and `/spec` are unchanged; a bug fix's rebase and its check stay as they are.
- Without slots the status-line check stays `<verification.check> --affected`.
- The check skill (`/nightmill:check`) gets no `docs` mode.
- No commit that changes code, scripts, `.github/` or `.claude/` gets a weaker check.
- `/next` gets no README row or spec index of its own; decision 6 only places such edits that a project's own rules ask
  for.

## Left

Nothing. The two open points of the earlier draft (criterion 3 read for step 5's merge, criterion 2's README row) were
accepted as written by the maintainer on 2026-12-24 and are now in decisions 4 and 6.
