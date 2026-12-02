# Iteration 95: a take that reuses a local branch far behind the base says so

Status: delivered in iteration 95 (PR #477)

Story #325 of epic #107 (hardening from the code review), split from #140. `slot.sh --take <branch>` switches a slot
to a local branch of that name when one exists, as it is; when that branch is more than 20 commits behind the base
ref of the take, the take now prints one line `Behind: ...` as the last line of its standard output. The slot marker,
the ledger, the exit codes and every other line stay as they are. `/next`, `/fix` and `/spec` pass that line on: the
session repeats it and puts it into the prompt of every role it launches in that slot; `/spec` drops the spec writer's
claim that the checkout is up to date with the base when the line is there. Files: `scripts/slot.sh`,
`tests/smoke-slot.sh`, a new `tests/test-slot-behind.sh`, `tests/check.sh`, `skills/workflow/SKILL.md`,
`skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/spec/SKILL.md`, `CHANGELOG.md`.

## Story trigger and manual check

- None of `escalation.storyTriggers` applies. The status flow and who sets a status do not change. No config key is
  added, renamed or removed: the threshold is a fixed number in the script (decision 2). The slot marker format does
  not change: the finished marker keeps the keys `slot`, `branch`, `since` (and `issue`, `issueKind` with
  `--issue`/`--kind`), the claim is unchanged, and the new information is printed, never stored (decision 5).
- The manual check of `verification.manualCheckPaths` applies: `skills/` changes (workflow, next, fix, spec).
  `agents/` and `hooks/` do not change.
- Shells: bash on Linux and macOS and Git Bash on Windows, as every script (decision record 0004); `scripts/slot.ps1`
  no longer exists, so nothing is frozen in PowerShell for this change. Smoke steps: a new section of
  `tests/smoke-slot.sh`; the skill text is pinned by `tests/test-slot-behind.sh`.

## Facts this rests on

Read on `34dceef` (main, 2026-12-02):

- `scripts/slot.sh`, take step 4 sets `had_branch=1` when `refs/heads/<branch>` exists in the slot's worktree
  (`git show-ref --verify --quiet`); step 5 then runs `git -C <dir> switch <branch>` (no reset, no rebase), else
  `git switch -c <branch> --no-track <base>`. `<base>` is `--base <ref>`, default `origin/<git.baseBranch>`, and step 2
  has fetched `origin <git.baseBranch>` just before. Today nothing compares the reused branch with `<base>`.
- `finish_take` writes the finished marker (`json_marker`), appends the ledger line, then `hints` prints a blank line,
  `Slot N is yours: <dir>  (branch <branch>)`, the port lines and the run hints, all on standard output.
- The skills read only `Slot N is yours` from a take (iteration 34, "Facts"); they report `slot-taken` (or `resumed`)
  right after it. `/next` (step 2 and "The slot", N6), `/fix` (step 3 and `/fix all` start) and `/spec` (step 1 of
  "The spec writer", "The slot" of "Resuming a story", the extra review round) all take with `slot.sh --take`.
- The spec writer prompt in `skills/spec/SKILL.md` says `Work in the checkout at <absolute slot path>, on branch
  <branch>; it is up to date with <git.baseBranch>.` That is false for a resumed spec branch left behind the base.
- The base branch of this repository took 79 commits in the last 7 days and 285 in the last 30
  (`git rev-list --count --since=... origin/main`): about 10 a day.

## Decisions

1. **"Behind" is the count of commits of the base ref that the branch does not have:**
   `git -C <dir> rev-list --count HEAD..<base>`, run right after the switch of step 5 succeeds, only when
   `had_branch=1`. `<base>` is the take's base ref exactly as the take uses it (`--base <ref>`, default
   `origin/<git.baseBranch>`). Commits the branch has and the base lacks (ahead) are not counted and not shown. A new
   branch (`had_branch=0`) is created at `<base>` and is never counted.
2. **"Far" is more than 20 commits, fixed in the script** as `behind_limit=20` beside `marker_tries`. A count of 21 or
   more prints the line; 0 to 20 prints nothing. Reason: at this repository's rate (about 10 commits a day) 20 is two
   days of merges, the age at which a resumed branch starts to meet rebase conflicts in hot files; the line is
   information only and changes no behaviour, so a project with another rate sees it a little earlier or later and
   nothing else differs. A config key would be a story trigger and three more contract entries for a number nothing
   depends on; a later story can add one if a project asks.
3. **The line**, exactly, on standard output, as the last line of the take's output (after the hints, so
   `Slot N is yours` and the lines after it keep their place):

   `Behind: <branch> is <k> commits behind <base> (more than 20); it was reused as it is, not rebased.`

   `<k>` is the count in digits, `<base>` as in decision 1, `20` the value of `behind_limit`. It is printed only by a
   take that exits 0; a take that fails or is interrupted prints no `Behind:` line.
4. **A count that fails does not fail the take.** When `git rev-list` exits non-zero, the take prints
   `slot: could not count the commits <branch> is behind <base> (<first line of git's message>)` on standard error,
   prints no `Behind:` line, and goes on; its exit code is what it would have been. The count runs while
   `take_step` is `git switch`, so an interruption during it is restored as today (iteration 36).
5. **Nothing is stored.** The finished marker, the claim, a claim left behind, `--status` and `--status --porcelain`
   and the ledger line of the take are byte for byte what they are today. The header comment of `slot.sh` gets a
   paragraph `Behind (iteration 95)` stating decisions 1 to 4.
6. **The skills pass it on; the rule lives once in the `workflow` skill.** A new bullet of **Parallel work**: when a
   take's output has a line that starts with `Behind: ` after `Slot <n> is yours`, the session (a) prints that line
   unchanged in its own output right after the take, and (b) puts it, as a line of its own directly after the
   paragraph that names the slot path, into the prompt of every role it launches in that slot for the rest of the run
   (tester, implementer, fixer, spec writer, the reviewers, a check fix round's producer). A later take of the run
   replaces it with that take's line, or with none. The session does not rebase, reset or otherwise act on it (out of
   scope); the existing rebase before the pull request (`/next` step 5, `/fix` step 6) is unchanged. A slot reused
   with no take prints no line and passes none.
7. **Each taking skill points to that rule** with one sentence at its take: `/next` step 2 and "The slot" (N6),
   `/fix` step 3 and the start of `/fix all`, `/spec` step 1 of "The spec writer" (which covers every take of the run).
   In the spec writer prompt, `; it is up to date with <git.baseBranch>` becomes a conditional part: written without
   a `Behind:` line, left out with one (the line then follows the paragraph, by decision 6).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `slot --take` of a branch that exists locally prints how many commits it is behind the base, when that is more than the spec's threshold | Decisions 1, 2, 3, 4 |
| 2 | The line appears and the slot marker format does not change | Decisions 3, 5 |
| 3 | A branch at the base, or within the threshold, prints nothing extra | Decisions 1, 2 |
| 4 | The skills that take a slot pass the line on to the worker, or the spec says why they do not | Decisions 6, 7 |

## Tests

A new section `== behind the base (iteration 95, #325)` of `tests/smoke-slot.sh`, in a repository of its own made
with `mkbase` and run with `in_repo` (both exist). `ahead <n>` commits `n` empty commits on `main` in the main checkout
and pushes them to `origin main`. Each case uses `--skip-warmup`, checks `rc` 0, and abandons its slot after.

- Criterion 1:
  - `behind 21`: create local `feat/old` at `origin/main`, `ahead 21`, take `feat/old`. The last line of `out` is
    exactly `Behind: feat/old is 21 commits behind origin/main (more than 20); it was reused as it is, not rebased.`;
    the slot is on `feat/old` at its old commit (not rebased).
  - `behind and ahead`: local `feat/both` with 2 commits of its own, then `ahead 25` on main; the take's last line
    says `is 25 commits behind` (the own commits are not counted).
  - `--base`: local `feat/b` 21 behind `origin/main`, taken with `--base origin/main~21`: no `Behind:` line (counted
    against the given ref).
  - `count fails`: with a `git` wrapper first on the PATH that fails `rev-list` only, a take of a branch 21 behind
    exits 0, has `Slot 1 is yours`, no `Behind:` line, and `err` has
    `slot: could not count the commits feat/old2 is behind origin/main (`.
- Criterion 2: in `behind 21`, the marker keys are `"slot":"branch":"since":` in that order (the check of case 10 of
  "automatic release"); with `--issue 7 --kind story` they are `"slot":"branch":"since":"issue":"issueKind":`; the
  `--status --porcelain` line has 12 fields; `out` has exactly one line that starts with `Behind:`, and it comes after
  `Slot 1 is yours`.
- Criterion 3:
  - `at the base`: local `feat/zero` at `origin/main`, nothing pushed after: no `Behind:` line.
  - `at the threshold`: local `feat/twenty` exactly 20 behind: no `Behind:` line.
  - `new branch`: `feat/new` does not exist: no `Behind:` line.
- Criterion 4: `tests/test-slot-behind.sh`, a text test in the style of `tests/test-rebase-conflict.sh` (text joined,
  matched with `case`): the **Parallel work** section of `skills/workflow/SKILL.md` has `Behind: `, the repeat in the
  session's output and the prompt rule of decision 6; `skills/next/SKILL.md`, `skills/fix/SKILL.md` and
  `skills/spec/SKILL.md` each name the `Behind:` line at their take; the spec writer prompt has the conditional
  `it is up to date with <git.baseBranch>`. What the session really does with the line only the manual check shows.

The manual check (`verification.manualCheckText`): in a throwaway project with slots and a Ready bug `#<n>`, create
the local branch `/fix` will take (`<git.fixPrefix><n>-<slug>`) at `origin/<base>`, push 21 commits to the base, then
run `/fix <n>` with `claude --plugin-dir <this checkout>`: after `Slot <s> is yours` the session prints the `Behind:`
line, and the tester's prompt contains it. Stop the run there and abandon the slot.

## Files touched

- `scripts/slot.sh`: header paragraph `Behind (iteration 95)`; `behind_limit=20`; the count after step 5 when
  `had_branch=1` (decisions 1, 4); `finish_take` prints the line after `hints` (decision 3).
- `tests/smoke-slot.sh`: the section of "Tests"; its header comment names the behind line.
- `tests/test-slot-behind.sh`: new, the text test of criterion 4.
- `tests/check.sh`: `add bash test-slot-behind.sh` in the step list, and the new test in the `map` lines of
  `skills/workflow/*`, `skills/next/*`, `skills/fix/*` and `skills/spec/*` (and wherever else the lint requires a new
  test step to be named).
- `skills/workflow/SKILL.md`: the bullet of decision 6 in **Parallel work**.
- `skills/next/SKILL.md`, `skills/fix/SKILL.md`: one sentence at each take named in decision 7.
- `skills/spec/SKILL.md`: one sentence at step 1 of "The spec writer"; the conditional clause in the prompt.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 95 (#325): slot.sh --take that reuses a local branch more than 20 commits behind its base ref prints Behind: <branch> is <k> commits behind <base> (more than 20); it was reused as it is, not rebased. as the last line of its output; a branch at the base, within 20 commits or new prints nothing extra, and a failed count is a note on standard error. /next, /fix and /spec repeat the line and put it into the prompt of every role they launch in that slot; the spec writer is no longer told the checkout is up to date with the base then. The slot marker is unchanged; no config key.`

## Risks

- A warm-up command that prints a line starting with `Behind: ` could be mistaken for the take's line; the skills
  read only a `Behind: ` line after `Slot <n> is yours`, and the warm-up runs before the hints.
- `rev-list --count` over a long history costs a few milliseconds; it runs once per take of an existing branch.
- 20 may be early for a busy project and late for a quiet one (decision 2); the line changes nothing, so the cost of
  a wrong threshold is one line too many or too few.
- An older skill with a newer script ignores the line; a newer skill with an older script sees none. Both behave as
  today.

## Size estimate

M: about 15 lines in `slot.sh` (header 6, code 9), 70 in `tests/smoke-slot.sh`, 50 in the new test, 5 in
`tests/check.sh`, 15 across the four skills, 1 in the CHANGELOG: about 155 changed lines.

## Not done

- No rebase, reset or merge of the reused branch, by the script or by a skill (out of scope).
- No ahead count, no age of the branch, no line for a branch within 20 commits.
- No config key for the threshold; no change to the marker, the claim, the ledger, `--status` or the porcelain.
- No `Behind:` line for a slot reused without a take (`/next` N6, `/spec` "The slot"); such a slot was taken by an
  earlier run, whose take printed it then.
- Nothing of #140 besides this item (bugs #321, #322, #323; the help-flag story).
