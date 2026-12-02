# Iteration 94: CI runs the lint and the bash steps on macOS, with bash 3.2 and the BSD tools

Status: delivered in iteration 94 (PR #472)

Story #156 of epic #107 (quality from the code review of 0.2.0, finding MD-T5). A new CI job, `smoke-macos`, runs the
lint and every bash step of `tests/check.sh` on `macos-latest`. Before the check runs, the job puts `/bin/bash`
(3.2) and the system's BSD text tools first on the PATH. It is a separate job, not a matrix on `smoke-bash`, so the
required names `Lint (generic, JSON, skills, shell)` and `bash scripts smoke tests` stay exactly as they are. The story
ships in two pull requests:

- **Part 1** adds the job as not blocking: its lint step and its check step have `continue-on-error: true`, and its name is
  `macOS bash scripts smoke tests (not blocking)`. Its first run is the measurement. Each step that fails there is a
  bug of its own. One such failure is already known (Facts).
- **Part 2** makes the job blocking. It comes after those bugs are fixed and the job is green on `main`. The lint and
  check steps lose `continue-on-error`, the job is renamed `macOS bash scripts smoke tests`, and the lint learns that name
  as a fourth required name. The maintainer adds the name to the ruleset by hand after the merge.

Files that change: `.github/workflows/ci.yml`, `tests/test-ci-parts.sh`, `tests/lint.sh` (part 2 only), `README.md`,
`.claude/CLAUDE.md` and `CHANGELOG.md`.

**Never auto-merged.** Both parts change `.github/workflows/ci.yml`, and both change `.claude/CLAUDE.md`. So `/next`
opens each part without `--auto`, its rule for `.github/` and `.claude/`. It does not watch the pull request. The
maintainer merges each part by hand after reading that part's own CI run (decisions 6 and 8).

## Story trigger and manual check

**Not a story trigger.**

- *Status flow*: no status changes, and neither does who sets one. No board call and no decision record change.
- *Config key*: none is added, renamed or removed. A CI job name belongs to this repository's workflow and its ruleset.
  It is not a key of `.claude/nightmill.json` or of the schema (the same reading as iteration 69).
- *Slot marker*: no script changes, so the slot marker does not change either.

**Compatible** holds, because a project reads nothing that changes.

**The manual check does not apply.** `verification.manualCheckPaths` is `skills`, `agents` and `hooks`, and no file
under them changes. In its place the maintainer reads each part's own CI run (decisions 6 and 8).

**Shells.** No file under `scripts/` changes. The changed tests are bash (`tests/test-ci-parts.sh`, `tests/lint.sh`).
No `.ps1` file is added or changed.

- No step line is added to `tests/check.sh`: `tests/test-ci-parts.sh` is started by the lint.
- The lint copies of `tests/smoke-check.sh` run the new rule through `NIGHTMILL_CI_PARTS_RULES_ONLY=1`.

## Facts this rests on

Read on branch `spec/94-ci-macos` at 913001c ("Iteration 93: ...", equal to `main`) on 2026-12-01. The only network
calls were reads (`gh api`). Nothing was run that changes the repository, and no check was run.

- **The finding still holds.** `.github/workflows/ci.yml` (111 lines) has no `macos`. It has these jobs:
  - `lint`, line 19, name `Lint (generic, JSON, skills, shell)`, `ubuntu-latest`. Only this job passes
    `FORBIDDEN_WORDS`, `FORBIDDEN_WORDS_MISSING` and `FORBIDDEN_WORDS_COMMITS`; the lint fails when one of them stands
    outside that job (iteration 88 decision 11).
  - `smoke-bash`, line 34, name `bash scripts smoke tests`, `ubuntu-latest`, timeout 22. It runs
    `$CHECK_SELECT @with-jq`, then hides jq, then runs `$CHECK_SELECT @without-jq`.
  - `smoke-gitbash-part`, line 50: seven Windows parts.
  - `smoke-gitbash`, line 68, name `Git Bash scripts smoke tests`.
  - `validate`, line 99, not blocking.
- **The ruleset.** `gh api repos/CodaColaLight/nightmill/rules/branches/main` (ruleset 26558992, "main") requires
  exactly two status checks: `Lint (generic, JSON, skills, shell)` and `bash scripts smoke tests`, both with
  integration 15368 (GitHub Actions). Merges are squash only. `Git Bash scripts smoke tests` is **not** required,
  although the lint and `.claude/CLAUDE.md` describe it as required (Left 1).
- **A matrix renames the job.** A job with `strategy.matrix` whose `name:` does not use the matrix gets the matrix
  values appended, for example `bash scripts smoke tests (ubuntu-latest)`. The required check
  `bash scripts smoke tests` would then never report, and every pull request would wait.
- **The lint pins the names literally.**
  - `tests/lint.sh` lines 1363 to 1373: each of the three names is the `name:` line of exactly one job, and no job
    name begins with a required name (`bash scripts smoke tests (1)` is refused).
  - `tests/lint.sh` lines 1747 to 1754, rule 4: the `Required check` comment stands directly above each name, exactly
    3 times.
  - `tests/test-ci-smoke-bash-timeout.sh` line 35 greps the exact line `    name: bash scripts smoke tests`.
  - `tests/smoke-check.sh` lines 1010, 1011 and 1016 break those rules on copies. The sed range of `cidepth` runs from
    `  smoke-bash:` to `  smoke-gitbash-part:`.
- **The groups.** `tests/check.sh` has 63 steps: the lint, 60 bash steps and 2 claude steps.
  - `@with-jq` is the bash steps marked `jq` (only `smoke-json.sh`). `@without-jq` is the other 59.
  - `--only` and `--within` take step names and groups mixed, and `lint` is a step name (lines 324 to 360).
  - Under `--within` the lint runs only when it is named.
  - CI names groups, never a step (the header of `tests/check.sh`, line 20; iteration 70: "The workflow names groups,
    never a step"). A group holds bash steps only. `--only @with-jq,@without-jq` selects the 60 bash steps and prints
    `SELECTED CHECKS PASSED (60 of 63 steps; the full check has not run)` (line 832).
  - The job `lint` runs the lint as its own step, `- run: bash tests/lint.sh`, with its three env lines.
  - The number of steps run at once is capped by `nproc` or `getconf _NPROCESSORS_ONLN` (line 536), and macOS has
    `getconf`.
- **The map.** `shared .github/workflows/*` means a pull request that changes `ci.yml` runs every step of every
  job's list.
- **Known bash 3.2 failure.** `tests/smoke-models.sh` line 25 has `declare -A DOES=(`. Bash 3.2 has no associative
  arrays, so that step fails on macOS. A search of `scripts/`, `tests/*.sh`, `skills/` and `hooks/` for other
  constructs newer than 3.2 or GNU-only found none. The search covered `mapfile`, `readarray`, `${x,,}`, `${x^^}`,
  `[[ -v`, `EPOCHSECONDS`, `${a[-1]}`, `wait -n`, `${x@Q}`, `globstar`, `coproc`, `sed -i`, `stat -c`,
  `readlink -f`, `grep -P` and `sort -V`. `date -d` appears only in a comment of `scripts/lib/ledger.sh`. `nproc` has
  a `getconf` fallback. Other differences can still show up at run time.
- **The test of the CI jobs.** `tests/test-ci-parts.sh` (405 lines) holds rules 8, 10a, 10b, 11a and 11b, plus
  their cases on scratch copies:
  - The cases use the helpers `mkcase`, `ci_sed`, `ci_awk`, `changed` and `expect_gb`. `expect_gb` fails a case
    whose text the checkout already prints.
  - The lint starts the file once.
  - With `NIGHTMILL_CI_PARTS_RULES_ONLY=1` it checks only the rules.
- **Precedent.** Iteration 64 decisions 3 and 4 added the Git Bash job as not blocking, with `continue-on-error` on its
  check step, and made each failing step a bug of its own. Iteration 69 then made it blocking and named, with the
  maintainer's ruleset step written in the pull request. That iteration also fixed a job timeout from a budget of 17
  minutes (3 × 17 = 51), without a measured run (its decision 4).
- **Who sees the first run.** `/next` withholds auto-merge for `.github/` and `.claude/`. A pull request whose
  auto-merge is withheld "ends the run as before, unwatched" (`skills/next/SKILL.md` step 9). So no agent reads the
  macOS run: the maintainer does.

## Decisions

**1. A separate job, not a matrix** (criterion 3). `smoke-bash` stays word for word, and a new job `smoke-macos`
runs the macOS leg. Three facts decide this:

- a matrix on `smoke-bash` appends `(ubuntu-latest)` to the required name;
- the expression trick `name: ${{ matrix.os == 'macos-latest' && '...' || 'bash scripts smoke tests' }}` would break
  the literal pins of the lint, `tests/test-ci-smoke-bash-timeout.sh` and `tests/smoke-check.sh`, and rewriting them
  costs more than the job's 26 lines;
- a second job lets the macOS leg run, and be seen, before anything requires it.

Criterion 1 ("the bash smoke job runs on `ubuntu-latest` and `macos-latest`") is met in this sense: the same bash
steps run on both runners. On Ubuntu they run in the required job, unchanged. On macOS they run in `smoke-macos`.

The new job's place is after `smoke-gitbash` and before `validate`, so the sed ranges of `tests/smoke-check.sh`
(`cidepth`: `smoke-bash` to `smoke-gitbash-part`) keep meaning the jobs they mean.

**2. What runs on macOS: the lint in a step of its own, then every bash step in one check step, with jq left in
place** (criterion 2). The lint step is exactly `run: bash tests/lint.sh`, as the job `lint` runs it, without its env
lines. The check step is exactly
`run: bash tests/check.sh --summary "$GITHUB_STEP_SUMMARY" $CHECK_SELECT @with-jq,@without-jq`.

- The check step names groups only, never the step `lint`: CI names groups, never a step (iteration 70, the header of
  `tests/check.sh`). The lint therefore runs as its own workflow step, not through the selection.
- On a push the check step is `--only`: 60 steps, `SELECTED CHECKS PASSED (60 of 63 steps; ...)`. On a pull request
  it is `--affected --within`, so the selection works as in every smoke job, and the lint is not among its steps.
- The lint step comes after the tools step, so the lint runs under bash 3.2 and the BSD tools. That includes the
  sub-tests it starts (`tests/test-ci-parts.sh` and the others). It runs on every push and pull request, whatever
  paths changed.
- jq is not hidden. That the scripts need no jq is already pinned in the required Ubuntu job, as iteration 64 decided
  for Git Bash. A second hide step on macOS would only add a run line and a jq path to guess
  (Homebrew's, or a system one).
- No `FORBIDDEN_WORDS*` variable goes into the job (iteration 88 decision 11 forbids it outside `lint`). On macOS the
  word section of the lint prints `skipped: no word list`; the words are checked in the Ubuntu lint job.
- No tool is installed. Whether shellcheck runs depends on the image; the lint skips it when missing, and the Ubuntu
  lint job runs it.
- No new CI mark or group: `@with-jq` and `@without-jq` exist. A step that cannot pass on macOS is a bug,
  not something to mark out.
- The whole suite runs, not a part, because the story is about any difference in any step. The cost is one macOS
  runner per run. The repository is public, so its standard runners cost no minutes; the limit that matters is time
  (decision 6).

**3. bash 3.2 and the BSD tools first on the PATH.** The step before the check links `bash` and 15 text tools from
`/bin` or `/usr/bin` into one folder, and adds that folder to `$GITHUB_PATH`. A Homebrew bash 5 or GNU tool on the
image therefore cannot stand in for the system ones. Every later step's `bash`, every `#!/usr/bin/env bash` and every
`awk`, `sed` and `mktemp` then resolves to the system's version.

The step fails the job when a tool is missing or `/bin/bash` is not 3.2. It prints the bash version and the first
line of `awk --version`. The tools: `bash awk sed grep mktemp sort tr find xargs date stat cut head tail wc`. It has
no `continue-on-error`: a broken tools step is a fault of this workflow, and part 1's own run shows it before the
merge (decision 6).

**4. Part 1's job, exactly** (the implementer's, `.github/workflows/ci.yml`, between `smoke-gitbash` and `validate`;
26 lines, plus one blank line that separates it from `validate`):

```yaml
  smoke-macos:
    # The lint and the bash steps on a macOS runner, with the system's bash 3.2 and BSD tools first on the PATH
    # (iteration 94). Not a required check, and its steps do not fail the job, until part 2 of iteration 94.
    name: macOS bash scripts smoke tests (not blocking)
    runs-on: macos-latest
    timeout-minutes: 51
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          fetch-depth: 0
      - name: Put the system bash 3.2 and BSD tools first on the PATH
        run: |
          d="$RUNNER_TEMP/macos-tools"; mkdir -p "$d"
          for t in bash awk sed grep mktemp sort tr find xargs date stat cut head tail wc; do
            if [ -x "/bin/$t" ]; then ln -s "/bin/$t" "$d/$t"
            elif [ -x "/usr/bin/$t" ]; then ln -s "/usr/bin/$t" "$d/$t"
            else echo "FAIL: no $t in /bin or /usr/bin"; exit 1; fi
          done
          v=$("$d/bash" -c 'echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')
          echo "bash $v; awk: $("$d/awk" --version 2>&1 | head -n 1)"
          [ "$v" = 3.2 ] || { echo "FAIL: /bin/bash is bash $v, not 3.2"; exit 1; }
          echo "$d" >> "$GITHUB_PATH"
      - continue-on-error: true
        run: bash tests/lint.sh
      - continue-on-error: true
        run: bash tests/check.sh --summary "$GITHUB_STEP_SUMMARY" $CHECK_SELECT @with-jq,@without-jq
```

- No `if:`, no `needs:`, no `strategy:`, no job-level `permissions:` and no `Required check` comment.
- Its name begins with no required name.
- `continue-on-error` sits on the lint step and the check step, not on the job, so the job's result stays `success`
  when a step fails (iteration 64 decision 3), and the check step runs even when the lint step failed. The watches of `/next` and `/fix` count every check, so they start no fix round for a
  macOS failure that lies outside their change. A failing step still shows in the job's log, and a failing bash step
  also in its summary (`Wall time: ... FAILED`). The lint step writes no summary; GitHub shows it as
  `Run bash tests/lint.sh`, and its last line is `LINT OK` or `LINT FAILED`.
- The lint step has no `env:`: no `FORBIDDEN_WORDS*` line stands outside the job `lint` (decision 2).
- The timeout is 51 minutes: 3 times the 17-minute budget of decision 6, the factor and reasoning of iteration 69
  decision 4. No test pins it, and the lint's 1 to 360 holds.

**5. Part 2's change, exactly** (the implementer's):

- In `smoke-macos`, the comment's second sentence ("Not a required check ... until part 2 of iteration 94.") goes.
- The line `    # Required check: the ruleset on main requires this name; renaming it blocks every pull request.` stands
  directly above `    name: macOS bash scripts smoke tests`.
- The lint step becomes the one line `      - run: bash tests/lint.sh`.
- The check step becomes the one line
  `      - run: bash tests/check.sh --summary "$GITHUB_STEP_SUMMARY" $CHECK_SELECT @with-jq,@without-jq`.
- Nothing else in `ci.yml` changes.
- `tests/lint.sh`: `'macOS bash scripts smoke tests'` is added after `'Git Bash scripts smoke tests'` in the loops at
  lines 1363 and 1369, and as a fourth line of the heredoc of rule 4. The count becomes `[ "$n_cm" = 4 ]` with the
  text `(exactly 4 expected, one per required job)`. The comment of rule 4's header says "four job names" for
  "three". No `lint_break` is added (bug #270).

**6. Part 1 lands as a measurement.** Every macOS failure is a bug of its own. Part 1 changes `ci.yml`, a shared path,
so its own run runs the lint and all 60 bash steps on macOS: this is the "run the macOS leg once before it is
required" of the story. The implementer cannot run macOS and does not try. Its "How verified" says that the macOS result is read by the
maintainer on this pull request's run.

`/next` writes into part 1's body a section `## macOS run`, exactly:

```
## macOS run

The maintainer's steps, by hand (spec decision 6):

1. After CI has run on this pull request's final commit, open the job `macOS bash scripts smoke tests (not blocking)`: its step `Put the system bash 3.2 and BSD tools first on the PATH` is green and prints `bash 3.2`, and its check step's summary (`### tests/check.sh`) exists.
2. When step 1 holds, merge with `gh pr merge <n> --auto --squash`, whatever the check's verdict. When it does not hold, the workflow is wrong: no merge.
3. For each step that failed on macOS, file a bug under epic #107 with its first FAIL line (tests/smoke-models.sh's `declare -A`, bash 3.2, is expected).
4. Start part 2 (`/next 156`) only when the latest push run on `main` shows that job's step `Run bash tests/lint.sh` with the last line `LINT OK` and its check step with the last line `SELECTED CHECKS PASSED (<n> of <n + 3> steps; the full check has not run)`, and its job time is at most 17m00s.
```

The fixes are not in this story:

- A failing step is a defect of a script or a test that claims bash 3.2 and the BSD tools (the invariant
  **Bash only**). That makes it a bug, fixed by `/fix` (iteration 64 decision 3; iteration 69 "Not done").
- Once part 1 has merged, each fix's pull request shows the macOS leg, not blocking, as its evidence.
- The spec cannot know the failures before that run, so it does not size or scope them.

**The budget is 17 minutes** of job time, the Git Bash chain's budget (iteration 66 decision 2). Requiring the macOS
job then does not lengthen the wait of a pull request. A job over it is not required; splitting it into parts is a
story of its own (Left 3).

**7. Blocking from part 2, and required only after the merge** (the story's goal). With part 1's
`continue-on-error`, a change that breaks on macOS shows in the summary but does not fail CI. So the goal holds only
from part 2 on: the check step fails the job, and the job's name is a required check.

The job is not blocking from the start, because one failure is already known (Facts) and an unknown number may
follow. A blocking job would hold every pull request red, `/next` and `/fix` watches included, until fixes land that
could not themselves show a macOS run.

**8. Part 2's ruleset step: the maintainer's, by hand, named in the pull request.** No code changes the ruleset.
`/next` writes into part 2's body a section `## Ruleset`, exactly:

```
## Ruleset

The maintainer's steps, by hand, in this order (spec decision 8):

1. After CI has run on this pull request's final commit: `macOS bash scripts smoke tests` has the conclusion `success`, its check step's last line is `SELECTED CHECKS PASSED (<n> of <n + 3> steps; the full check has not run)`, and its job time is at most 17m00s. Write one comment: `macOS leg: <conclusion>, job time <m>m<ss>s, run <id>`.
2. Only when step 1 holds: merge with `gh pr merge <n> --auto --squash`. Otherwise no merge and no ruleset change.
3. After the merge, in Settings > Rules > Rulesets > main > Require status checks to pass, add the check `macOS bash scripts smoke tests` (source GitHub Actions). `Lint (generic, JSON, skills, shell)` and `bash scripts smoke tests` stay.
4. Bring every pull request opened before the merge up to date with `main`: until then it lacks the job and waits for the new required check.
```

**9. Who writes which file** (the tester guard of `/next`).

- **The tester** writes `tests/test-ci-parts.sh` only (rule 12, its header lines and its cases), in each part.
- **The implementer** writes `ci.yml`, `tests/lint.sh` (part 2), `README.md` and `.claude/CLAUDE.md`, and the
  `CHANGELOG.md` bullet of its part. It never writes `tests/test-ci-parts.sh`.
- **Each part's `CHANGELOG.md` bullet** is prescribed word for word in Files touched. The part's implementer adds it
  under `## Unreleased` and commits it with the part, as in iteration 90, whose three parts each committed their own
  bullet. The `/next` session's prompt for the part names that bullet as one of the part's files, so for this one path
  it replaces the prompt's "do not edit `CHANGELOG.md`". Part 2's bullet is therefore in part 2's diff, although
  part 1 already wrote an entry for iteration 94. Two bullets for iteration 94 depart from the rule that an
  iteration's entry is one bullet under `Unreleased`; they follow iteration 90's precedent, and part 2's bullet is a
  new bullet under `## Unreleased`, not a second section.
- **The `/next` session** writes no `CHANGELOG.md` line in either part. The rule of `skills/next/SKILL.md` step 5,
  "only when `iterations.changelog` on the branch has no entry for iteration N", governs the session's own fallback
  entry. It is not applied when the spec prescribes the bullet, and in each part the implementer's bullet is already
  on the branch when step 5 runs. In part 2, the last part, the session changes the spec's `Status:` line to
  delivered (step 6), as for any last part.
- No new test file: rule 12 joins the rules that the lint starts once and that the lint copies run alone (bugs #270
  and #293, as iteration 69 decision 7 kept it).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The bash smoke job runs on `ubuntu-latest` and `macos-latest` | Decisions 1, 2, 3 and 4 (part 1); rule 12 in Tests |
| 2 | The lint runs under the macOS tools too | Decisions 2 and 3 (the lint as its own step of the macOS job, after the tools step) |
| 3 | The job names that the ruleset requires keep working | Decision 1 (no matrix; `smoke-bash` and `lint` unchanged in both parts); decisions 5, 7 and 8 (part 2: the macOS name required after the merge) |

## Tests

**Rule 12 in `tests/test-ci-parts.sh`** (the tester's). It reads the block of `smoke-macos` with the file's `block`
function and prints at most one line, `FAIL: .github/workflows/ci.yml: the macOS job is malformed (<what>)`. Each line
is read with its indent and a leading `- ` stripped, as rule 10a does. The first check that fails gives `<what>`:

1. `the job smoke-macos is missing`: the block is empty.
2. `missing: name: macOS bash scripts smoke tests (not blocking)` (part 2: `missing: name: macOS bash scripts smoke
   tests`): no line equals `    name: ...` with that text.
3. `missing: runs-on: macos-latest`: no line equals `    runs-on: macos-latest`.
4. `no fetch-depth: 0`.
5. `an if: line`, `a needs: line` or `a matrix`: a line's text begins with `if:`, `needs:`, `strategy:` or `matrix:`.
6. `a job-level continue-on-error: line`: a line begins with exactly four spaces and `continue-on-error:`. In part 2
   this becomes `a continue-on-error: line`, for any line whose text begins `continue-on-error:`.
7. `<n> run steps, not exactly three`: the count of lines whose text begins `run:`.
8. `no step before the check that puts bash 3.2 and the BSD tools first on the PATH`. This holds unless one step
   (from its `      - ` line to the next) has all of the following, and that step comes before every line whose text
   begins `run: bash tests/` (the lint line and the check line):
   - a line ending `>> "$GITHUB_PATH"`;
   - a line containing `[ "$v" = 3.2 ]`;
   - a line beginning `for t in ` whose words include `bash`, `awk`, `sed` and `mktemp`.
9. `the lint step is not a run: bash tests/lint.sh in a step with continue-on-error: true`. In part 2 the text ends at
   `tests/lint.sh`, and the check is only that a line's text is exactly `run: bash tests/lint.sh`.
10. `the check step is not a run: bash tests/check.sh --summary "$GITHUB_STEP_SUMMARY" $CHECK_SELECT @with-jq,@without-jq in a step with continue-on-error: true`.
    In part 2 the text ends at `@without-jq`, and the check is only that the line is present. The line's text must
    equal that text exactly, so a selection that names the step `lint` fails it.

The file's header comment names rule 12 (iteration 94).

- **Criterion 1** (part 1). Rule 12 passes on the checkout. Its cases go through a new helper,
  `mac_case <name> <sed commands> <text>`. It is `gb_case` with the range `/^  smoke-macos:$/,/^  [A-Za-z]/`, so
  `changed` and `expect_gb` guard every case. Each case expects `the macOS job is malformed (` followed by:
  - `macgone`: the job removed with `ci_awk` (as `gbgone`); expects `the job smoke-macos is missing`.
  - `macname`: `s/ (not blocking)$//` on the name line; expects the text of check 2.
  - `macubuntu`: `s/^    runs-on: macos-latest$/    runs-on: ubuntu-latest/`; expects check 3.
  - `macdepth`: `/fetch-depth: 0/d`; expects check 4.
  - `macif`: `/^    runs-on: /a\` + `    if: github.event_name == 'push'`; expects `an if: line`.
  - `macneeds`: the same with `    needs: lint`; expects `a needs: line`.
  - `macmatrix`: the same with `    strategy:`, `      matrix:` and `        os: [macos-latest]`; expects
    `a matrix`.
  - `macjobcoe`: the same with `    continue-on-error: true`; expects check 6.
  - `macfour`: `/run: bash tests\/check\.sh/a\` + `      - run: echo x`; expects
    `4 run steps, not exactly three`.
  - `macpath`: `/>> "\$GITHUB_PATH"/d`; expects check 8.
  - `macbash`: `/= 3\.2 \]/d`; expects check 8.
  - `macawk`: `s/^\( *for t in bash\) awk /\1 /`; expects check 8.
  - `macorder`: an awk that deletes the two lines of the check step and prints them again directly above
    `      - name: Put the system bash 3.2 and BSD tools first on the PATH`; expects check 8.
  - `maccoe`: an awk that deletes the line `      - continue-on-error: true` directly above
    `        run: bash tests/check.sh ...` and turns that line into `      - run: bash tests/check.sh ...`; expects
    check 10. (A sed `/^      - continue-on-error: true$/d` would also strip the lint step's line and give check 9.)
  - `macsel`: `s/\$CHECK_SELECT @with-jq,/$CHECK_SELECT lint,@with-jq,/`; expects check 10 (the step `lint` named in
    the selection, which iteration 70 forbids).
  - `macnowithout`: `s/,@without-jq$//`; expects check 10.
- **Criterion 2** (part 1):
  - `maclintgone`: `s/run: bash tests\/lint\.sh$/run: bash tests\/smoke-json.sh/`; expects check 9 (the step count
    and check 8 still hold).
  - `maclintcoe`: the awk of `maccoe` for the lint step: it deletes the line `      - continue-on-error: true`
    directly above `        run: bash tests/lint.sh` and turns that line into `      - run: bash tests/lint.sh`;
    expects check 9.
  - `maclintorder`: an awk that deletes the two lines of the lint step and prints them again directly above
    `      - name: Put the system bash 3.2 and BSD tools first on the PATH`; expects check 8. It shows that the lint
    runs only after the tools are on the PATH.
  - That BSD awk, sed and mktemp and bash 3.2 really run the lint is shown only by CI: the tools step's printed
    `bash 3.2` line and the summary (decision 6).
- **Criterion 3**:
  - Both parts: the existing lint passes unchanged in part 1. Its literal names, its begins-with rule (part 1's name
    begins with no required name) and rule 4's count of 3 hold, and `tests/test-ci-smoke-bash-timeout.sh` passes.
  - Part 2: rule 12 in its part 2 form passes on the checkout. Cases:
    - `macname` becomes `s/^    name: macOS bash scripts smoke tests$/    name: macOS bash scripts smoke tests (not blocking)/`
      and expects `missing: name: macOS bash scripts smoke tests`.
    - `macjobcoe` expects `a continue-on-error: line`.
    - `maccoe` becomes `s/^      - run: bash tests\/check/      - continue-on-error: true\n        run: bash tests\/check/`
      (written as a sed `c\` or an awk) and expects `a continue-on-error: line`.
    - A new `maccoefalse` is the same with `continue-on-error: false`.
    - `maclintcoe` becomes `s/^      - run: bash tests\/lint\.sh$/      - continue-on-error: true\n        run: bash tests\/lint.sh/`
      (written as a sed `c\` or an awk) and expects `a continue-on-error: line`.
    - `macorder` and `maclintorder` move the one line of their step (`      - run: bash tests/check.sh ...` or
      `      - run: bash tests/lint.sh`) directly above the tools step's `- name:` line; both still expect check 8.
    - `macsel` and `macnowithout` expect the part 2 text of check 10; `maclintgone` expects the part 2 text of check 9.
  - `tests/lint.sh` passes on the checkout with four names and four comments (decision 5).
  - On each part's run, `Lint (generic, JSON, skills, shell)` and `bash scripts smoke tests` report and are green.
  - The ruleset change is shown only by the maintainer's steps (decision 8). The code reviewer checks the `## Ruleset`
    and `## macOS run` sections word for word against decisions 6 and 8.
- **Every part**: `bash tests/check.sh` is green on the branch. It runs the full check, because `ci.yml` is shared.
  The code reviewer checks the following:
  - `git diff origin/main --stat` lists exactly that part's files of Files touched, `CHANGELOG.md` included: five
    files in part 1, six in part 2. This spec is not among them in either part: part 2's status line is written by the
    session in step 6, after the review (decision 9), so it is in the pull request's diff but not in the reviewed one;
  - the `CHANGELOG.md` diff is that part's one bullet of Files touched, word for word (decision 9);
  - the `ci.yml` diff is the lines of decision 4 (part 1) or decision 5 (part 2) only.

  The tester runs `bash tests/test-ci-parts.sh`, which fails on the checkout before the workflow change. The
  implementer runs it, then `bash tests/lint.sh`, then the full check.

## Files touched

Pull request 1 (the macOS job, not blocking):

- `.github/workflows/ci.yml`: the job `smoke-macos` of decision 4, between `smoke-gitbash` and `validate`. 27 lines
  added (the job's 26 and one blank line).
- `tests/test-ci-parts.sh`: rule 12 in its part 1 form, the header, `mac_case` and the cases of criteria 1 and 2.
  About 85 lines.
- `README.md`, `## Developing nightmill`: after "the required check `Git Bash scripts smoke tests` is a final job that
  fails unless every part succeeded;", insert: "the lint and the same bash steps run on a macOS runner, with the
  system's bash 3.2 and BSD tools first on the PATH, in the job `macOS bash scripts smoke tests (not blocking)`, whose
  failing steps show in its summary without failing the job;".
- `.claude/CLAUDE.md`, rule "Bash only": "CI runs all of it (bash on Ubuntu, and in Git Bash on Windows)" becomes "CI
  runs all of it (bash on Ubuntu and on macOS, and in Git Bash on Windows)".
- `CHANGELOG.md`, under `## Unreleased`, added and committed by part 1's implementer (decision 9):
  `- Iteration 94 (#156), part 1: CI runs the lint and every bash step of tests/check.sh on a macOS runner too, in the new job macOS bash scripts smoke tests (not blocking), with /bin/bash (3.2) and the system's awk, sed, grep, mktemp, sort and other text tools put first on the PATH; its lint and check steps do not fail the job yet, and tests/test-ci-parts.sh pins the job. No script changes.`

Pull request 2 (the macOS job blocks and is required):

- `.github/workflows/ci.yml`: the lines of decision 5 (the comment, the `Required check` comment, the name, the lint
  and check steps without `continue-on-error`). 11 lines: 5 added, 6 removed.
- `tests/test-ci-parts.sh`: rule 12 in its part 2 form and the changed cases of criterion 3. About 20 lines.
- `tests/lint.sh`: the fourth required name in two loops and the heredoc, the count 4 and its text, the comment
  (decision 5). About 6 lines.
- `README.md`: the part 1 clause becomes "the lint and the same bash steps run on a macOS runner, with the system's
  bash 3.2 and BSD tools first on the PATH, and a failing step fails the required check
  `macOS bash scripts smoke tests`;".
- `.claude/CLAUDE.md`, rule "CI and merging": "a PR merges only when the lint, the bash smoke-test job and the Git
  Bash smoke tests pass" becomes "a PR merges only when the lint, the bash smoke-test job, the macOS smoke-test job and
  the Git Bash smoke tests pass".
- `docs/specs/iteration-94-ci-macos.md`: the `Status:` line becomes delivered, written by the `/next` session
  (step 6 of the last part, after the code review; decision 9). 1 line.
- `CHANGELOG.md`, under `## Unreleased`, above part 1's bullet, added and committed by part 2's implementer
  (decision 9), although an entry for iteration 94 already exists:
  `- Iteration 94 (#156), part 2: the macOS job blocks: a failing step fails it, it is named macOS bash scripts smoke tests, the check the maintainer adds to the required checks of main after the merge, and the lint knows it as a fourth required name. No config key.`

Not touched:

- `tests/check.sh`: no step line, no map line and no mark;
- the jobs `lint`, `smoke-bash`, `smoke-gitbash-part`, `smoke-gitbash` and `validate`;
- `tests/test-ci-smoke-bash-timeout.sh`, `tests/test-ci-job-times.sh`, `tests/test-ci-run-steps.sh` and
  `tests/smoke-check.sh`;
- every file under `scripts/`, `skills/`, `agents/`, `hooks/`, `schema/` and `templates/`;
- `docs/decisions/`.

## Pull requests

1. The macOS job runs the lint and the bash steps with bash 3.2 and the BSD tools, not blocking (criteria 1, 2)
2. The macOS job blocks and takes a name for the ruleset; closes the issue (criteria 3)

## Risks

- **Part 2 waits on bugs.** At least `tests/smoke-models.sh` (`declare -A`) fails on macOS, and others may follow.
  The story stays In progress between the parts (decision record 0005) until those bugs are fixed and the macOS leg
  is green on `main` (decision 6, step 4).
- **The tool list is not every tool.** A GNU tool outside the 15 that the image puts first (`diff`, `od`, `tar` and
  the like) still shadows the system's. What limits this: the list covers the tools the story names, plus the text
  tools the scripts use most, and a difference found later is a bug.
- **The image changes.** `macos-latest` moves to new macOS versions. `/bin/bash` has stayed 3.2 on every macOS
  release, and the tools step fails loudly when it is not.
- **Time and queueing.** macOS runners have fewer processors, and the check caps its parallel steps by `getconf`.
  GitHub also limits concurrent macOS jobs per account more tightly than Linux ones, so a busy day queues them. What
  limits this: the 17-minute budget checked before part 2 merges (decision 8, step 1), and `--within` on pull
  requests.
- **The ruleset step is forgotten.** The goal then does not hold, because a red macOS job does not block auto-merge.
  What limits this: part 2's body names the step (decision 8), and the lint's comment says the name is required.
- **Open pull requests after the ruleset change** lack the job and wait until they are brought up to date (decision 8,
  step 4).

## Size estimate

`M`: about 160 changed lines. Part 1 is about 117: `ci.yml` 27, `tests/test-ci-parts.sh` 85, README 3, CLAUDE.md 1,
CHANGELOG 1. Part 2 is about 42: `ci.yml` 11, `tests/test-ci-parts.sh` 20, `tests/lint.sh` 6, README 3, CLAUDE.md 1,
CHANGELOG 1.

## Not done

- Fixing any step that fails on macOS: each is a bug of its own (decision 6).
- A matrix on `smoke-bash`, a new CI mark such as `nomacos`, or macOS parts.
- Hiding jq on macOS, installing shellcheck or other tools, or running the claude steps there.
- Changing the ruleset in code. Adding `Git Bash scripts smoke tests` to the ruleset (Left 1).
- A macOS job time budget pinned by a test. The 17 minutes are the maintainer's merge condition.

## Left

1. **The ruleset does not require `Git Bash scripts smoke tests`.** Iteration 69, the lint's rule 4 and
   `.claude/CLAUDE.md` all say that it is required, but the API read in Facts shows only two required checks. That is
   outside this story. The maintainer may add it in the same visit as decision 8, step 3.
2. **Which other steps fail on macOS** is known only after part 1's run (decision 6). The bugs, their number and their
   size are not specified here.
3. **Over the budget.** If the macOS job takes more than 17 minutes, part 2 is not merged (decision 8). Splitting the
   job into parts, as iteration 66 did for Git Bash, would be a story of its own, which the maintainer files.
