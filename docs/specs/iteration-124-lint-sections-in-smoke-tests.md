# Iteration 124: the smoke tests run only the lint section they test, on a small copy

Status: delivered in iteration 124 (PR #657)

Story #631, epic #337 (fast verification loop). Four lint cases of the smoke tests copy the whole repository with `tar`
and run the whole `tests/lint.sh` on the copy, twice each (once unchanged, once broken), to check one section. This
iteration lets `tests/lint.sh` run only the sections named by its flags (decision 1). The four lint-on-a-copy cases
(two in `tests/smoke-validate.sh`, one each in `tests/smoke-release.sh` and `tests/smoke-status.sh`) and the lint
cases of `tests/test-spec-template.sh` then run only their section, on a copy that holds only the files that section
reads (decisions 2 to 4). `tests/smoke-check.sh` keeps its copies (decision 5). `tests/test-lintcopy-output.sh` pins
the result (decisions 6 and 7). With no flag the lint runs every section, as the Lint job and `tests/check.sh` do now.
Changes `tests/lint.sh`, `tests/smoke-validate.sh`, `tests/smoke-release.sh`, `tests/smoke-status.sh`,
`tests/test-spec-template.sh`, `tests/test-lintcopy-output.sh`, `tests/check.sh` (map lines only) and `CHANGELOG.md`.

## Story trigger and manual check

**Not a story trigger.** None of `escalation.storyTriggers` applies. The status flow and who sets a status do not
change, so no decision record is needed. No config key is added, renamed or removed: `verification.stepBudgetSeconds`
is read, not changed. The slot marker format does not change. **Compatible** holds: a project reads none of the
changed files. **Config-driven** holds: no project value moves into a script. **Generic** holds: no word of the
private list is added.

**The manual check does not apply.** Nothing under `skills`, `agents` or `hooks` (`verification.manualCheckPaths`)
changes. Only files in `tests/` and the changelog change.

**Shells.** Bash only (decision record 0004). No script in `scripts/` changes, so no new smoke step is needed. The
changed smoke scripts run in bash on Linux and macOS (bash 3.2) and in Git Bash. `test-lintcopy-output.sh` stays
`slow nogitbash`. The change can break bash 3.2 or Git Bash, so the implementer runs the macOS and Windows checks by
hand (`gh workflow run ci.yml --ref <branch>`) before merging, as `.claude/CLAUDE.md` asks. No `.ps1` file is added.

## Facts this rests on

Read and run on `spec/124-lint-sections-in-smoke-tests` at ab334d2 (equal to `main`) on 2026-12-23. The machine was
macOS (Darwin arm64) with 10 processors, `/bin/bash` 3.2.57 and ShellCheck installed. Every run was alone, outside
the check. The checkout was clean after every run.

- **One full lint takes 4m59s** (`bash tests/lint.sh`, 299 s, `LINT OK`). Each of the two lint cases of
  `smoke-validate.sh` runs one, which matches the issue's 10m12s for the script.
- **Without its lint cases, each script is short.** These runs cut each file before its first
  `echo "== the lint notices` line and added the script's OK line:

  | Script | Time without its lint cases |
  |---|---|
  | `smoke-validate.sh` | 30.5 s |
  | `smoke-release.sh` | 5.6 s |
  | `smoke-status.sh` | 43.7 s |

- **One section alone is cheap.** These runs cut each section out with awk, as `smoke-check.sh` does, and ran it in
  the checkout:

  | Section | Time alone |
  |---|---|
  | "schema keywords are supported" | 0.39 s |
  | "agent roles are defined in the workflow skill" | 0.05 s |
  | "release metadata agrees" | 0.01 s |
  | "status is wired" | 0.01 s |

  A `tar` copy of the repository without `.git` takes 0.5 s and holds 9.9 MB.
- **What each section reads:**
  - "schema keywords are supported" reads `schema/nightmill.schema.json` and `scripts/lib/json.awk`.
  - "agent roles are defined in the workflow skill" reads `skills/workflow/roles.md`, `agents/worker.md` and
    `schema/nightmill.schema.json` through `scripts/lib/json.sh` and `scripts/lib/json.awk`.
  - "release metadata agrees" reads `.claude-plugin/plugin.json`, `CHANGELOG.md` and `README.md`.
  - "status is wired" reads `skills/status/SKILL.md`, `scripts/status.sh`, `scripts/lib/status.awk`,
    `tests/smoke-status.sh` and `README.md`.
  - "specs follow the template" (`--specs`) reads `templates/spec.md`, `.claude/nightmill.json` and
    `iterations.specDir` (`docs/specs/`), through `scripts/lib/json.sh` and `scripts/lib/json.awk`.
- **The lint already runs four sections alone.** `--specs`, `--words`, `--schema` and `--role-defaults` each run one
  section function, and only one flag is accepted. Every section function is defined before the first section that
  runs inline (`== json`). The full run calls them in place, in this order: `lint_words`, `lint_schema`,
  `lint_role_defaults`, `lint_specs`.
- **The Lint job and the check run the whole lint.** `ci.yml` has `- run: bash tests/lint.sh` in the Lint job and in
  the macOS job. `tests/check.sh` has `lint) bash tests/lint.sh ;;`.
- **The other scripts named by the issue:**
  - `smoke-check.sh` runs no full lint. Its two lint blocks cut sections out of `tests/lint.sh` with awk and run them
    on partial copies (`mkcopy`). The #293 and #340 pins of `test-lintcopy-output.sh` count on that code.
  - `test-spec-template.sh` runs one full lint on a `tar` copy and nine `--specs` runs, each on a `tar` copy.
  - The #217 pin of `test-lintcopy-output.sh` runs the cut-out lint blocks of `smoke-status.sh` and
    `smoke-release.sh` against a stand-in tree whose only file is a stand-in `tests/lint.sh`.
- **`smoke-drive.sh`** (the maintainer's comment) runs no lint and copies no repository: it copies `scripts/` three
  times and runs `drive.sh` against a fake `gh` and a fake `claude`. The issue puts "tests that do not copy the
  repository" out of scope (see Left).

## Decisions

1. **The lint takes any number of section flags.** `bash tests/lint.sh [flag...]` accepts zero or more of these eight
   flags, and nothing else:

   | Flag | Section |
   |---|---|
   | `--specs` | specs follow the template |
   | `--words` | forbidden words |
   | `--release-metadata` | release metadata agrees |
   | `--schema-keywords` | schema keywords are supported |
   | `--schema` | every schema key is described |
   | `--role-defaults` | the role defaults follow the comparison |
   | `--agent-roles` | agent roles are defined in the workflow skill |
   | `--status-wired` | status is wired |

   With no argument, every section runs, in today's order, with today's output. With flags, the named sections run
   once each, in the order the full run runs them: `--words`, `--release-metadata`, `--schema-keywords`, `--schema`,
   `--role-defaults`, `--agent-roles`, `--status-wired`, `--specs`. The order the flags are given in does not matter,
   and a repeated flag runs once. Then the lint prints `LINT OK` and exits 0, or prints `LINT FAILED` and exits 1.

   Any other argument prints one line to stderr and exits 2, with nothing on stdout:
   `usage: bash tests/lint.sh [--specs] [--words] [--release-metadata] [--schema-keywords] [--schema] [--role-defaults] [--agent-roles] [--status-wired]`.

   Reason: the smoke tests need four more sections alone. One flag per section that a test runs alone follows the
   existing pattern (iterations 88 and 93). A flag for every one of the 86 sections would wrap each of them in a
   function, for no test that needs it.
2. **How the lint is laid out.** The four new sections become functions: `lint_release_metadata`,
   `lint_schema_keywords`, `lint_agent_roles` and `lint_status_wired`. Their bodies are today's lines. They are
   defined with the four existing functions, before the first inline section. The full run calls each one once, at
   its section's place today, so the headers and their order stay as they are.

   The four `if [ "${1:-}" = --x ]` blocks and the one-argument `case` give way to two pieces. An argument loop at the
   top checks the flags (decision 1). One dispatch block, after the last function definition, runs the selected
   functions and exits.

   No variable that a moved section sets becomes `local`, so the sections after it see the same values. Each function
   sources what it needs: `lint_agent_roles` gains `. scripts/lib/json.sh`, as `lint_schema` and `lint_role_defaults`
   already do. The dispatch block sources `scripts/lib/json.sh` before `lint_specs`, as the `--specs` block does now.
3. **Each lint-on-a-copy case is a small, self-contained block.** The four cases each run between their
   `echo "== the lint notices ...` line and the next line that starts with `echo "` in column 1:
   - "a schema keyword the validator does not support" (`smoke-validate.sh`)
   - "a role the workflow skill does not name" (`smoke-validate.sh`)
   - "versions that disagree" (`smoke-release.sh`)
   - "a status script that changes the board" (`smoke-status.sh`)

   Each case uses only `here`, `tmp` and the script's `fail`. It builds its copy with `mkdir -p` and `cp`, copying
   `tests/lint.sh` and the files its section reads (Facts), and nothing else. It makes no `tar` copy.

   Each case then makes two runs:
   - **The unchanged copy.** It runs `bash tests/lint.sh <its flag>` on the copy unchanged. If that run fails, the case
     fails with `the lint fails on an unchanged copy of the repository`, followed by the lint's `FAIL:` lines, or by
     its whole output if there are none. This is today's wording in `smoke-release.sh` and `smoke-status.sh` (#217),
     and the two `smoke-validate.sh` cases gain it.
   - **The broken copy.** It breaks the copy as today and runs the section again. The case fails unless all three
     hold:
     - the exit status is exactly 1
     - the output holds the section's header line
     - the output holds the section's `FAIL:` line

   The `FAIL:` lines to expect:

   | Case | Expected `FAIL:` line |
   |---|---|
   | schema keyword | `FAIL: schema/nightmill.schema.json uses "format", which scripts/validate-config.* does not support` |
   | role | `FAIL: skills/workflow/roles.md does not name the role fixer` |
   | versions | a line holding `FAIL: versions disagree` and `9.9.9`, as today |
   | status script | `FAIL: scripts/status.sh changes something; /status only reads` |

   Reason: an exit of 2 (an unknown flag), a missing file or a lint that passes must not count as the section
   noticing the defect (criterion 3).
4. **`test-spec-template.sh` runs the spec section alone, on small copies.**
   - Its `copy` copies `tests/lint.sh`, `templates/spec.md`, `.claude/nightmill.json`, `docs/specs/` and
     `scripts/lib/json.sh` with `scripts/lib/json.awk`, with `mkdir -p` and `cp`, and no `tar`.
   - Its unchanged-copy run uses `--specs` too, so it runs no full lint. It keeps today's three checks: the header, the
     `exempt:` line, and no `FAIL: docs/specs/`.
5. **`smoke-check.sh` keeps its copies.** It already runs no full lint: it cuts sections out of `tests/lint.sh` and
   runs them on partial copies. Its range of eight sections runs with `NIGHTMILL_CI_PARTS_RULES_ONLY`, and the #293
   and #340 pins count calls in exactly that code. Moving it to flags would add eight more flags and rewrite those
   pins, and the lint time it would save is nil. This decision is the reason the issue asks for when a script keeps
   its copy.
6. **`test-lintcopy-output.sh` checks the cases with one bash shim and three modes.** The shim is named `bash` and
   put first on the PATH, like the #280 shim. It logs every call of `tests/lint.sh` with its arguments, and with the
   list of the files under the directory the call runs in (the copy), `find . -type f` sorted. Its mode variable
   sets what such a call does:
   - `real` passes the call to the real bash.
   - `pass` prints `== stand-in` and `LINT OK` and exits 0.
   - `fail` prints today's three stand-in lines and exits 1.

   Every other call goes to the real bash in all three modes. Each of the four blocks of decision 3 is cut out of its
   file by awk, with the file's `fail()` line. It is run with `here` set to the real checkout, once per mode:
   - **`real`:** the block exits 0, logs at least 2 calls of `tests/lint.sh`, and every call carries at least one
     argument, so no call is a full lint. The file list of every logged call is exactly the block's list below, no
     file more and none less:

     | Block | Files of the copy |
     |---|---|
     | schema keyword | `./tests/lint.sh`, `./schema/nightmill.schema.json`, `./scripts/lib/json.awk` |
     | role | `./tests/lint.sh`, `./skills/workflow/roles.md`, `./agents/worker.md`, `./schema/nightmill.schema.json`, `./scripts/lib/json.sh`, `./scripts/lib/json.awk` |
     | versions | `./tests/lint.sh`, `./.claude-plugin/plugin.json`, `./CHANGELOG.md`, `./README.md` |
     | status script | `./tests/lint.sh`, `./skills/status/SKILL.md`, `./scripts/status.sh`, `./scripts/lib/status.awk`, `./tests/smoke-status.sh`, `./README.md` |

     A block that copies the whole repository, with `tar`, `cp -R` or any other way, fails here. When a section
     comes to read a new file, its row and its block change together.
   - **`pass`:** the block exits non-zero. A section that stops noticing the defect fails the case (criterion 3).
   - **`fail`:** the block exits non-zero, prints `the lint fails on an unchanged copy of the repository` and the line
     `FAIL: ./lintcopy-broken.json does not parse`. This is the #217 pin, now for all four blocks. The stand-in tree
     goes away.

   A block that is not found, or whose cut does not hold `the lint fails on an unchanged copy of the repository`,
   fails with `FAIL: tests/<file> has no lint-on-a-copy case ..., so this test proves nothing`, as today.
7. **The #280 bound tightens to 0.** The whole run of `test-spec-template.sh` under the shim in `real` mode must log 0
   full lints (it allows 1 today). It must log at least one `--specs` call, and only `--specs` calls. The rule that no
   header except `== specs follow the template` appears in their output stays. The `# Time:` note at the top of
   `test-lintcopy-output.sh` is rewritten to say what the step runs now:
   - no copy of the whole repository and no full lint
   - section runs on small copies
   - the two lint copies of `smoke-check.sh` (unchanged)

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `tests/lint.sh` can run only the sections it is told to, and runs all of them when told nothing | Decisions 1 and 2 |
| 2 | The two lint cases of `tests/smoke-validate.sh` run only the section they test, on a copy that holds only what that section reads | Decision 3 |
| 3 | Each case still fails when its section stops noticing the defect | Decision 3 (exact exit status, header and `FAIL:` line), decision 6 (`pass` mode) |
| 4 | `tests/smoke-validate.sh` stays within `verification.stepBudgetSeconds` | Facts (30.5 s plus two section runs, against 180 s); Tests, criterion 4 |
| 5 | The other scripts that run the whole lint on a repository copy do the same, or the story names why a script keeps its copy | Decisions 3, 4 and 7 (`smoke-release.sh`, `smoke-status.sh`, `test-spec-template.sh`, `test-lintcopy-output.sh`); decision 5 (`smoke-check.sh` keeps its copies) |
| 6 | The lint still runs all of its sections in the Lint job and in `tests/check.sh` | Decision 2 (the full run is unchanged); `ci.yml` and the `lint)` step of `tests/check.sh` are not touched; Tests, criterion 6 |

## Tests

All new cases are in `tests/test-lintcopy-output.sh`, which `map tests/lint.sh` already selects.

- **Criterion 1:** cases on one small copy that holds the files of `--schema-keywords` and `--agent-roles`:
  - `--agent-roles --schema-keywords` exits 0. Its `== ` lines are exactly `== schema keywords are supported` then
    `== agent roles are defined in the workflow skill`, and its last line is `LINT OK`.
  - `--schema-keywords --agent-roles` prints the same output.
  - `--agent-roles --agent-roles` prints the one header once.
  - Each of the four new flags alone prints exactly its own header (the release and status flags on their own small
    copies).
  - `--no-such-section` exits 2, prints the usage line of decision 1 on stderr, and prints nothing on stdout.
  - The full run is pinned statically: each of the eight `lint_*` functions is called exactly once by a line that is
    only its name, outside the dispatch block.
  - The existing flags stay covered by `test-schema-described.sh`, `test-role-defaults-lint.sh`,
    `test-lint-first-match-pipe.sh`, `test-lint-words.sh` and `test-spec-template.sh`.
- **Criterion 2:** the `real` mode of decision 6 on the two `smoke-validate.sh` blocks: each exits 0, every lint
  call carries a flag, and the copy of every call holds exactly the files of the block's row in decision 6 (so a
  copy of the whole repository by `tar` or `cp -R` fails). A static check: neither block holds `tar`.
- **Criterion 3:** the `pass` mode of decision 6 on all four blocks: each block exits non-zero. Each case's own
  assertions (decision 3) hold in a whole run of each smoke script.
- **Criterion 4:** no automated test, because `tests/check.sh` reports a step over budget on its `OVER BUDGET` line
  and does not fail. The implementer runs `bash tests/check.sh`. Its time line must show `smoke-validate.sh` under
  180 s, and no `OVER BUDGET` line may name it. The issue's CI check is the release PR (Verification of #631).
- **Criterion 5:**
  - The `real` and `fail` modes of decision 6 on the `smoke-release.sh` and `smoke-status.sh` blocks, the `real`
    mode with its exact file lists.
  - The tightened #280 pin (decision 7) on `test-spec-template.sh`.
  - The #293 and #340 pins on `smoke-check.sh`, unchanged.
  - A static check: no file of `tests/smoke-validate.sh`, `tests/smoke-release.sh`, `tests/smoke-status.sh` and
    `tests/test-spec-template.sh` holds `tar -cf`.
- **Criterion 6:**
  - A static check: `tests/check.sh` holds the line `    lint) bash tests/lint.sh ;;`, and `.github/workflows/ci.yml`
    holds `      - run: bash tests/lint.sh` twice, with no argument after it.
  - The function-call pin of criterion 1.
  - The full lint, run by the check's `lint` step, still prints every one of today's headers. The implementer compares
    the `== ` lines of `bash tests/lint.sh` before and after the change: they must be identical.

## Files touched

- `tests/lint.sh`:
  - the argument loop and the usage line
  - the four new section functions, moved up with their bodies unchanged and called in place
  - one dispatch block in place of four `if` blocks
  - the header comment naming the eight flags
- `tests/smoke-validate.sh`: the two lint cases, with small copies, an unchanged run and exact assertions.
- `tests/smoke-release.sh`: the lint case, with a small copy and `--release-metadata`.
- `tests/smoke-status.sh`: the lint case, with a small copy and `--status-wired`.
- `tests/test-spec-template.sh`: `copy` without `tar`, and `--specs` for the unchanged copy.
- `tests/test-lintcopy-output.sh`:
  - the three-mode shim and the four-block pin (decision 6)
  - the #280 bound of 0 (decision 7)
  - the criterion 1 and 6 cases
  - the header and `# Time:` note
- `tests/check.sh`: map lines so that a change to the pinned files runs `test-lintcopy-output.sh`:
  - `map tests/smoke-validate.sh test-lintcopy-output.sh`
  - `map tests/smoke-status.sh test-lintcopy-output.sh`
  - `test-lintcopy-output.sh` added to `map tests/smoke-release.sh`
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 124 (#631): bash tests/lint.sh takes any number of section flags (--specs, --words, --release-metadata, --schema-keywords, --schema, --role-defaults, --agent-roles, --status-wired) and runs only those sections; with none it runs every section, as the Lint job and the check do. The lint cases of smoke-validate.sh, smoke-release.sh, smoke-status.sh and test-spec-template.sh run only their section, on a copy that holds only the files it reads, instead of the whole lint on a tar copy of the repository; test-lintcopy-output.sh pins that no case runs a full lint and that each still fails when its section stops noticing the defect.`

## Risks

- **A moved section changes the full run.** Moving a section into a function can change what later sections see, for
  example through a variable made `local`, a changed `$1`, or a `return`. This is limited by decision 2 (bodies
  unchanged, no `local`), the before-and-after comparison of the headers, and the full lint passing in the check and
  in CI.
- **A small copy misses a file the section reads.** The unchanged-copy run of every case fails then, with the lint's
  `FAIL:` line. A section that later reads a new file makes its case fail loudly, not pass silently.
- **The shim misses a call.** A case that calls the lint in another way, such as `bash ./tests/lint.sh` or an absolute
  path, is not logged. The `real` mode requires at least 2 logged calls per block, so a block that the shim cannot
  see fails.
- **Git Bash and bash 3.2.** The changed smoke scripts use only `mkdir -p`, `cp`, `sed` and `case`, as today. The macOS
  and Windows jobs are run by hand before merging.

## Size estimate

**M**, about 300 changed lines:

| File | Changed lines |
|---|---|
| `tests/lint.sh` (about 73 lines moved, counted twice) | about 160 |
| `tests/test-lintcopy-output.sh` | about 90 |
| `tests/smoke-validate.sh` | about 30 |
| `tests/test-spec-template.sh` | about 10 |
| `tests/smoke-release.sh` | about 8 |
| `tests/smoke-status.sh` | about 8 |
| `tests/check.sh` | 3 |
| `CHANGELOG.md` | 1 |

## Not done

- No flag for the other 78 sections, and no generic `--section <name>` option.
- `smoke-check.sh` keeps its cut-out sections and partial copies (decision 5).
- `smoke-drive.sh`, `smoke-control.sh` and `smoke-flow.sh` are not made faster. They run no lint on a repository copy.
- The Git Bash parts are not re-split, and no time limit or budget value changes (#630; out of scope in the issue).
- The full lint itself, including its ShellCheck run, is not made faster.

## Left

- The maintainer's comment of 2026-12-22 asks the spec to look at `tests/smoke-drive.sh` (42m06s in Git Bash
  part 7). It runs no lint and copies no repository (Facts), and the issue puts "tests that do not copy the
  repository" out of scope, so this spec does not change it. Its time needs a story of its own under epic #337.
- How long the four cases take in Git Bash is not measured here. That is observed on the next release PR (the
  issue's Verification).
