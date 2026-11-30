# Iteration 89: new-worktree has a smoke test in bash

Status: delivered in iteration 89 (PR #448)

Story #144 of epic #107 (hardening from the code review of 0.2.0, finding HI-10). `scripts/new-worktree.sh` gets a
smoke test of its own, `tests/smoke-new-worktree.sh`. It runs the script in a throwaway repository and checks the
branch, the path, the start point, the warm-up, `--base <ref>` and `--skip-warmup`. The new file is registered as a
step of `tests/check.sh`, which is how CI runs it, is added to the map line of `scripts/new-worktree.*`, and is listed
in the README. Files that change: `tests/smoke-new-worktree.sh` (new), `tests/check.sh`, `README.md` and
`CHANGELOG.md`. `scripts/new-worktree.sh` and `.github/workflows/ci.yml` do not change.

## Story trigger and manual check

- Story trigger: none. The status flow and who sets a status do not change, no config key is added, renamed or
  removed, and the slot marker format does not change (`new-worktree.sh` writes no marker).
- Manual check: does not apply. No path under `skills/`, `agents/` or `hooks/` changes.
- Shells: bash on Linux and macOS, and Git Bash on Windows (decision record 0004). No PowerShell file is added.
- Smoke steps: the new `tests/smoke-new-worktree.sh` is the smoke step. No script changes, so no other script needs
  a smoke step.

## Facts this rests on

These were read on `aff673c` (the base of this branch, "Iteration 88 ...").

- **The finding still holds.** `tests/smoke-new-worktree.sh` does not exist. Only two files run `new-worktree.sh`.
  `tests/test-slot-low-defects.sh` case 4 checks that a git older than 2.31 is named in the error.
  `tests/test-warmup-interpreter.sh` checks that a warm-up command runs through `bash -c`; it runs only from
  `tests/lint.sh` line 1551 and is no step of the check. `tests/smoke-slot.sh` never names `new-worktree`.
- **The script's interface.** `new-worktree.sh <branch> [--base <ref>] [--skip-warmup]`:
  - It reads `.claude/nightmill.json` from the main checkout's working tree, using `git.baseBranch` (default `main`)
    and `worktrees.root` (default `../<checkout>-wt`).
  - It creates `<root>/<branch with every / and \ replaced by ->`.
  - It always runs `git fetch origin <baseBranch>`.
  - A branch that does not exist yet is created with `git worktree add --no-track -b <branch> <dir> <base>`, where the
    base is `--base <ref>` or else `origin/<baseBranch>`. A local branch that already exists is checked out as it is.
  - Unless `--skip-warmup` is given, it runs each `worktrees.warmup[]` command with `bash -c` in `<dir>/<dir key>` and
    prints `warm-up in <where>: <command>` before each one.
  - At the end it prints `Worktree ready: <dir>`, the port lines and the run hints.
  - It never calls `gh`.
- **How a smoke file reaches CI.** `ci.yml` names no smoke file. Every smoke job runs `tests/check.sh $CHECK_SELECT`
  with a group:
  - `smoke-bash`: `@with-jq`, then `@without-jq`.
  - `smoke-gitbash-part`: `@gitbash-1` to `@gitbash-7`.

  The lint ("the check runs every smoke script", `tests/lint.sh` lines 1132 to 1271) fails if `ci.yml` names any
  step, or runs a `tests/smoke-*` file outside `tests/check.sh`. It also fails if a `tests/smoke-*.sh` file is not
  exactly one line of the step list, or if the bash lines are not in `LC_ALL=C` name order.
- **The pinned marks.** `tests/test-ci-parts.sh` rule 11 pins the steps marked `jq`, `nogitbash` and `alone`. Its
  matrix of 7 parts equals the 6 steps marked `alone` plus one part for the rest. Rule 11 is started from
  `tests/lint.sh`. The steps marked `first` (`tests/lint.sh` line 1126) and `slow` (line 1157) are pinned too.
- **The README rule.** `tests/test-lint-agreement.sh` checks that every `tests/smoke-*.sh` is listed exactly once.
  It looks for README lines of the form `bash tests/<name>` followed by nothing, or by blanks and a `#` comment.
- **The map.** A bash step that no map line names runs in every selective `--affected` run (iteration 75). If a map
  line names the step, it runs only for the paths that line names, for its own file, and in a full check
  (`shared scripts/lib/*` covers `scripts/lib/json.sh`, which the script reads).
- **Paths in Git Bash.** In Git for Windows, `git rev-parse --path-format=absolute` gives a `C:/...` path, so the
  `<root>` that the script prints is in the `/c/...` form. A `$tmp` made by `mktemp` is in the `/tmp/...` form. The two
  strings differ for the same folder, and on macOS `/var` and `/private/var` differ the same way. That is why
  `tests/smoke-slot.sh` checks paths with file tests and `git -C`, never by comparing the printed string.

## Decisions

1. **"Wired into ci.yml" means it runs through the step list. `ci.yml` does not change.** CI runs the step list of
   `tests/check.sh`, and the lint forbids a step name in `ci.yml`. So the new test is wired into CI by one line in the
   step list:

   `add bash smoke-new-worktree.sh`

   It has no mark, and it goes between `add bash smoke-models.sh` and `add bash smoke-panel.sh`, which is its place in
   `LC_ALL=C` order. With no mark, it runs:
   - in `smoke-bash` in the group `@without-jq`, since it needs no jq;
   - in the Git Bash part `@gitbash-7`, the part that holds every step not marked `alone`.

   The reasons for each missing mark:
   - No `alone`: it would break the pin of rule 11 and make 8 parts, which would need a change to `ci.yml`.
   - No `first` and no `slow`: both are pinned lists.
   - No `jq`: the test does not use jq.
   - No `nogitbash`: the bash-only invariant asks for Git Bash.

   A change to `.github/workflows/ci.yml` is never merged automatically, and this story does not need one.
2. **Map line.** `smoke-new-worktree.sh` is added at the end of the existing line, which becomes:

   `map scripts/new-worktree.* test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-slot-low-defects.sh,smoke-new-worktree.sh`

   A selective run then starts the test only when the script, the test itself or a shared path changes. This follows
   the comment on the map, which says a map line names the paths that each test names. No other map line changes.
3. **No fake `gh` that answers; a guard instead.** The agent notes ask to reuse the fake `gh` of
   `tests/smoke-status.sh`, but `new-worktree.sh` never calls `gh`, so there is nothing for it to answer. The test
   puts a `gh` first on the `PATH` in the shape of that fake. It logs each call to `$GH_LOG`, prints
   `unexpected gh call: <args>` on standard error and exits 1. The test then asserts that the log is empty after every
   run. This keeps a real `gh` out of the test and checks that the script stays offline apart from git.
4. **Paths are compared through git, never as strings.** Here "the path" means four things:
   - The folder `$tmp/wt/<slug>` exists (a file test).
   - `git -C "$tmp/work" worktree list --porcelain` has a `branch refs/heads/<branch>` line.
   - The output has exactly one line that starts with `Worktree ready: `. The path on it ends in `/wt/<slug>`.
   - `git -C <that path> rev-parse --show-toplevel` equals `git -C "$tmp/wt/<slug>" rev-parse --show-toplevel`.

   That works the same in all three shells (see Facts).
5. **The default start point is told apart from local `main`.** Before the first run, the test makes one commit on the
   local `main` of `$tmp/work` and does not push it. A worktree that starts from `origin/main` then has a different
   HEAD from one that starts from the local `main`.
6. **The branch name has two slashes:** `feat/sub/a`. It must become the folder `feat-sub-a`, which shows that every
   `/` is replaced, not only the first.
7. **The typo is read as "checks".** In criterion 1, "check the branch and the path" is read as "checks the branch and
   the path". The criterion does not change otherwise.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `tests/smoke-new-worktree.sh` creates a worktree in a throwaway repository and checks the branch and the path | Tests, run 1; decisions 4 to 7 |
| 2 | `--base <ref>` starts from that ref and `--skip-warmup` skips the warm-up, in `new-worktree` | Tests, runs 2 to 4 |
| 3 | The new test is wired into `ci.yml`, `tests/check.sh` and the README | Decisions 1 and 2; Files touched |

### The throwaway repository

The test follows the setup of `tests/smoke-slot.sh` and `tests/test-warmup-interpreter.sh`:

- **Shell and temp folder.** The file starts with `set -euo pipefail`. It makes
  `tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-new-worktree.XXXXXX")` and removes it with `trap 'rm -rf "$tmp"'
  EXIT`. It also has a `fail()` that prints `FAIL: <why>` on standard error and exits 1.
- **Repositories.** It creates a bare `$tmp/origin.git` and `$tmp/work` (`git init -q -b main`, with
  `core.autocrlf false`).
- **The config.** `.claude/nightmill.json` holds `github`, `maintainer`, `verification.check` `"true"`,
  `git.baseBranch` `"main"`, `worktrees.root` `"../wt"`, and one warm-up `{ "dir": "client", "command": "echo warm >
  warmed.txt" }`. It has no ports and no run hints.
- **First commit.** The test adds `client/keep.txt` and commits with `-c user.name=t -c user.email=t@example.invalid`.
  It then adds `origin` and pushes `main`.
- **Two local commits.**
  - On a local branch `side`, made from `main`, it adds one commit (`side.txt`). The branch is not pushed.
  - Back on `main`, it adds one commit (`local.txt`). That commit is not pushed (decision 5).
- **The guard.** It puts the guard `gh` of decision 3 first on the `PATH`, with `GH_LOG="$tmp/gh.log"`.
- **How each run works.** Every run is `cd "$tmp/work" && bash "$here/scripts/new-worktree.sh" ...`. Its standard
  output and standard error are captured in one variable, and its exit code is captured with `set +e` and `set -e`
  around it. Output is matched with `grep` on a here-string, never `... | grep -q` (`tests/test-lint-pipefail.sh`).

## Tests

All tests are in `tests/smoke-new-worktree.sh`, one `echo "== ..."` heading per run. Every run must exit 0, and every
run must leave `$tmp/gh.log` empty.

- **Criterion 1, run 1: "a new branch from origin/main, with the warm-up".** The command is
  `new-worktree.sh feat/sub/a`. It asserts:
  - The folder and the printed path, by decision 4, with slug `feat-sub-a`.
  - `git -C "$tmp/wt/feat-sub-a" branch --show-current` is `feat/sub/a`.
  - Its `rev-parse HEAD` equals `git -C "$tmp/work" rev-parse origin/main`, and differs from
    `git -C "$tmp/work" rev-parse main`.
  - `git -C "$tmp/wt/feat-sub-a" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}'` fails, because the branch
    was made with `--no-track`.
  - `$tmp/wt/feat-sub-a/client/warmed.txt` exists and holds `warm`, compared after `tr -d '\r'`.
  - The output has a line that matches `warm-up in .*/wt/feat-sub-a/client: echo warm > warmed.txt`.
- **Criterion 2, run 2: "--base starts from that ref".** The command is `new-worktree.sh feat/based --base side`. It
  asserts:
  - The folder and the printed path, by decision 4, with slug `feat-based`.
  - The branch is `feat/based`.
  - HEAD equals `git -C "$tmp/work" rev-parse side` and differs from `origin/main`.
  - `side.txt` exists in the worktree.
- **Criterion 2, run 3: "--skip-warmup skips the warm-up".** The command is `new-worktree.sh feat/cold --skip-warmup`.
  It asserts:
  - The folder and the printed path, by decision 4, with slug `feat-cold`.
  - The branch is `feat/cold`.
  - HEAD equals `origin/main`.
  - `$tmp/wt/feat-cold/client/warmed.txt` does not exist.
  - No output line starts with `warm-up in `.
- **Criterion 2, run 4: "both flags, in the other order".** The command is
  `new-worktree.sh feat/both --skip-warmup --base side`. It asserts:
  - The branch is `feat/both`.
  - HEAD equals `side`.
  - `client/warmed.txt` does not exist, and no `warm-up in ` line is printed.
- **Criterion 3, existing lint sections.** No new lint rule is added; the sections below fail if the wiring is missing
  or wrong.
  - "the check runs every smoke script" fails when `tests/smoke-new-worktree.sh` is not exactly one line of the step
    list, or is out of name order. It also fails when `ci.yml` names it.
  - "the CI parts are well formed" (`tests/test-ci-parts.sh` rule 11) fails when the line carries a mark that is
    pinned elsewhere.
  - "the README lists every smoke file" (`tests/test-lint-agreement.sh`) fails when the README does not list it
    exactly once.
  - "every script and every step is placed by the map" fails when the map names something that is not a step.
  - `tests/test-mktemp-template.sh`, `tests/test-lint-pipefail.sh` and `tests/test-restricted-path-git.sh` read the
    new file like every other `tests/*.sh`.
- **Shown only by CI.** That the test passes in Git Bash on Windows (part `@gitbash-7`) and on macOS (where the check
  runs locally). No manual check, since none of its paths changes.
- **Defects.** If a run finds a defect in `new-worktree.sh`, the script is not changed in this iteration. The failing
  run is left out of the test, and the defect is reported under Left in the pull request, to be filed as a bug.

## Files touched

- `tests/smoke-new-worktree.sh` (new, mode 100644 like the other smoke files): the test above. Its header comment
  says what it covers, and that `gh` is a guard only.
- `tests/check.sh`:
  - In the step list, the line `add bash smoke-new-worktree.sh` between `smoke-models.sh` and `smoke-panel.sh`
    (decision 1).
  - In the map, `,smoke-new-worktree.sh` at the end of the line `map scripts/new-worktree.* ...` (decision 2).
- `README.md`: in the "Developing nightmill" block, right after the `bash tests/smoke-slot.sh` line, add the line
  `bash tests/smoke-new-worktree.sh # new-worktree.sh against a throwaway repository: branch, path, --base, --skip-warmup`.
- `CHANGELOG.md`: under `## Unreleased`, at the top, add the bullet:
  `- Iteration 89 (#144): new-worktree.sh has a smoke test of its own, tests/smoke-new-worktree.sh: in a throwaway repository it checks the branch, the folder (every / of the branch becomes -), the start at origin/<git.baseBranch>, the warm-up, --base <ref> and --skip-warmup; it runs as a step of tests/check.sh, so CI runs it in the bash job and in Git Bash. No script changes.`

## Risks

- **Path forms in Git Bash and macOS.** A string comparison of paths would pass on Linux and fail on Windows or macOS.
  Decision 4 avoids it, and CI's Git Bash part shows it.
- **The CI part time.** `@gitbash-7` gets one more step. The step makes a few git repositories and runs the script four
  times, so it adds seconds, not minutes. The time budget only reports and never fails the check.
- **Offline git.** The fetch goes to a local bare repository, so no network is used. The guard `gh` fails loudly if a
  later change to the script starts calling `gh`.

## Size estimate

S: about 95 lines changed. That is about 90 for the new test, 2 in `tests/check.sh`, 1 in the README and 1 in the
CHANGELOG.

## Not done

- No change to `scripts/new-worktree.sh`, and no change to `.github/workflows/ci.yml` (decision 1).
- No smoke step for what the criteria do not name:
  - a local branch that already exists (checked out without `--base`);
  - the refusals: no argument, an unknown option, an existing folder, no config;
  - the port lines and the run hints;
  - the defaults when `git.baseBranch` or `worktrees.root` is missing.
- Not repeated here, since they are already tested: the old-git message (`tests/test-slot-low-defects.sh` case 4) and
  the quoting of the warm-up (`tests/test-warmup-interpreter.sh`).
- `tests/test-warmup-interpreter.sh` stays where it runs today, started by the lint.
- No PowerShell test (decision record 0004).
- No new lint rule. The wiring lint is a separate story (see the agent notes).
