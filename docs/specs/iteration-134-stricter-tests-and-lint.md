# Iteration 134: stricter tests and lint

Status: delivered in iteration 134 (PR #683)

Story #161 of epic #107 (the code review of 0.2.0, finding LOW-CI) lists nine low-severity gaps in the tests, the lint
and CI. Eight are done here, two of them only for the part that earlier iterations left open, and one is declined
(the ajv oracle). The files that change are `tests/lint.sh`, `tests/check.sh`, `tests/smoke-json.sh`,
`tests/smoke-status.sh`, `tests/smoke-check.sh`, `tests/test-ci-parts.sh`, `tests/test-lintcopy-output.sh`,
`tests/test-gitbash-part-times.sh`, `tests/fixtures/smoke-json-crlf/jq`, `.github/workflows/ci.yml` and `CHANGELOG.md`;
new are `tests/test-lint-strict.sh`, `tests/fixtures/no-jq/jq` and `tests/fixtures/status/a-pages/`.

## Story trigger and manual check

Story trigger: none. The status flow and who sets a status stay the same, no config key is added, renamed or removed,
and the slot marker format stays the same. The manual check of `verification.manualCheckPaths` (`skills`, `agents`,
`hooks`) does not apply: no file under those paths changes; the lint only reads them more strictly. No file under
`scripts/` changes. Everything is bash and awk and runs in bash on Linux and macOS (bash 3.2) and in Git Bash. The steps
that show the change are `lint`, `smoke-json.sh`, `smoke-status.sh`, `smoke-check.sh`, `test-ci-parts.sh`,
`test-lintcopy-output.sh` and the new `test-lint-strict.sh`. Because `tests/check.sh` changes how every bash step starts,
CI is also run by hand on the branch before the merge (`gh workflow run ci.yml --ref <branch>`), for macOS and Git Bash.

## Facts this rests on

Read and run at 7ae872c (1.4.0), on macOS with bash 3.2 and jq 1.7.1; the prototypes ran in a scratch clone.

| Item | Does it still hold? |
|---|---|
| 1 jq cross-check | Yes. It reads 27 paths of the example and 6 of the fixture with `.path // empty`, which gives nothing for `false`; no path with `false` or an exponent is compared, and this repository's config and the schema are not read. The program of decision 1 gives the same records as `json.awk` for all three files (136, 86 and 530 leaves); on a fixture only the spelling of exponent numbers differs (`1e3` and `1E+3`) |
| 2 second page | In part. Iteration 130 added a three-page run that checks the calls and the cursors, but not that the ages of a later page reach the output. With scenario a's ages on two pages the output equals the one-page file; without the second page it differs |
| 3 jq hidden | Yes. Only `ci.yml` hides jq, in the Ubuntu job; the macOS and Git Bash jobs do not. With a stand-in as in decision 3 first on the `PATH`, all steps of `@without-jq` pass on macOS |
| 4 frontmatter | Yes. `grep -q '^name: '` matches anywhere, a name is not compared with its folder, and an agent is checked for a name only. All 13 skills and 5 agents pass the rule of decision 4 today |
| 5 lint aborts | Yes. 30 `json_load` lines are bare. With a syntax error in the schema, the example or `.claude/nightmill.json` the lint stops in "roles and models are described" after 13 sections, without `LINT FAILED`. With the wrapper of decision 5 it reaches the last section and prints `LINT FAILED` in all three cases |
| 6 only reads | In part. Iteration 98 compares the exact calls of scenario a (text, porcelain, JSON); three blocklist greps are left in `tests/smoke-status.sh` (scenario c, `--json` and the `retro:` line). The calls of scenario c and of the `retro:` run equal `a/expected-gh-text.txt` |
| 7 versions | Yes. Only the first version heading is read. All 16 headings are well formed, unique and descending, and the newest tag is `v1.4.0` |
| 8 `validate` job | Yes. `npm install -g @anthropic-ai/claude-code` has no version, and the job has `continue-on-error: true`. With 2.1.358, which is on npm, both of its commands pass |
| 9 ajv oracle | Yes: there is none |

## Decisions

1. **jq cross-check.** `tests/smoke-json.sh` gets one more block in the section "cross-check against jq". For the
   fixture, `templates/nightmill.example.json`, `.claude/nightmill.json` and `schema/nightmill.schema.json`, a jq program
   prints one record per node, `<path> TAB <kind> TAB <value>`, in document order: the path as in `scripts/lib/json.sh`,
   the value as `@tsv` writes it, the length for an object or array. The whole output must equal that of `json.awk` in
   `flat` mode, byte for byte, after the value of each `number` record on both sides is rewritten with awk's
   `sprintf("%.17g", $3 + 0)`. So every leaf is compared, with its kind, `false`, `null` and exponents included. The
   program is written to the scratch folder and run as `jq -b -r -f <program> <file>`. The older loops stay: they test
   `json_get`, `json_len` and `json_keys`. A mismatch prints the diff and
   `FAIL: jq cross-check: the records of <file> differ`. The stand-in `tests/fixtures/smoke-json-crlf/jq` answers the new
   call with the records of `json.awk`, with CRLF line ends unless `-b` is given.
2. **Second page.** `tests/fixtures/status/a-pages/page1.json` and `page2.json` hold the 18 nodes of `a/ages.json`,
   items 1 to 9 and then the rest; page 1 has `hasNextPage` true. `smoke-status.sh` runs scenario a with
   `GH_PAGES_DIR` on that folder and `--porcelain`: the output equals `a/expected-porcelain.txt`, with 4 gh calls.
3. **jq hidden.** `tests/fixtures/no-jq/jq` is a committed executable script that prints
   `jq: hidden by tests/check.sh: only a step marked jq may use jq` on standard error and exits 127. `step_cmd` of
   `tests/check.sh` puts `$PWD/tests/fixtures/no-jq` first on the `PATH` of every step of kind `bash` without the mark
   `jq`, fixture steps included; the lint, the claude steps and marked steps keep their `PATH`. It is a stand-in because
   the real jq may be in `/usr/bin`, which cannot leave the `PATH`. `command -v jq` therefore still finds a file, so a
   script that uses jq when it is there fails too, which is wanted. The step of `ci.yml` that moves jq away stays: it
   also covers a test that sets its own `PATH`.

   This hides jq from the unmarked steps in the macOS and Git Bash jobs too, because they run the same `tests/check.sh`.
   It replaces these earlier rules: in iteration 94, "jq is not hidden" and "with jq left in place" of decision 2, and
   "Hiding jq on macOS" of its "Not done" list; in iteration 64, "and jq not hidden" of the Git Bash job's check line.
   Their reasons were that the Ubuntu job already pins it and that a hide step costs a run line and a guessed jq path.
   Hiding it in `tests/check.sh` needs neither, and a local run then fails where CI on Ubuntu would. The rest of those
   rules stays: jq is not moved or removed on macOS or Windows, `ci.yml` gets no hide step there, its check lines do not
   change, and `smoke-json.sh`, marked `jq`, still cross-checks against the runner's jq.
4. **Frontmatter.** The section "== skills" becomes the function `lint_skills` with the flag `--skills`, last in the
   usage line. For every `skills/*/SKILL.md` and `agents/*.md`, with a trailing carriage return ignored: line 1 is `---`;
   a later line is `---` and closes the block; between them is exactly one line `name: <value>`, whose value is the
   folder of the skill or the file name of the agent without `.md`; and exactly one line `description: <text>` with a
   text that is not empty. The lines are `FAIL: <file> has no frontmatter`, `... the frontmatter does not close`,
   `... has no name`, `... the name is '<value>', expected '<wanted>'` and `... has no description` (a second `name:` or
   `description:` line is `... has <n> name lines` or `... has <n> description lines`). When the block is missing or
   open, only that line is printed for the file. The rule that a skill which mentions the config injects it stays.
5. **No abort.** `tests/lint.sh` gets `lint_load <file>`: `json_load`, and on a failure
   `FAIL: <file> does not parse`, `fail=1` and return code 0. It replaces all 30 bare `json_load` lines; the one inside
   an `if` in `lint_schema` stays. After a failure `JSON_FLAT` is empty, so later sections print more `FAIL:` lines. They
   follow from the first one and are not suppressed. The function is one line that starts with `lint_load() `, at the top
   of the file next to `lint_on`, outside every section. `tests/smoke-check.sh` cuts the section "the check runs every
   smoke script" (five of the 30 lines) out of the lint and runs it with only `scripts/lib/json.sh` sourced, so its
   `lint_in` also writes that line, read from `tests/lint.sh`, after the source line and before the section. It is read
   between the `echo` line of the test's section and `mkcopy`, inside the block that `test-lintcopy-output.sh` cuts out in
   turn. Without such a line the test fails with `lint: tests/lint.sh has no line that starts with 'lint_load() '`.
6. **Only reads.** The three blocklist greps of `smoke-status.sh`, and the loops before two of them that ask whether
   each command was called, go. Scenario c and the first `retro:` run call
   `fake_gh_expect` with `a/expected-gh-text.txt`, the `--json` run with `a/expected-gh.txt`. The grep in the lint's
   "status is wired" stays: it reads the source, so it also sees a call that no scenario makes.
7. **Versions.** `lint_release_metadata` also checks `CHANGELOG.md`:
   - exactly one heading `## Unreleased`, and it is the first `## ` heading;
   - every other `## ` heading is `## X.Y.Z (YYYY-MM-DD)`, and each version is lower than the one above it, compared
     number by number (so `0.10.0` is above `0.9.0`, and a repeated version fails);
   - the newest tag `vX.Y.Z` that is reachable from HEAD (`git tag --merged HEAD`, the highest version; other tag names
     are ignored) is the first or the second version heading. The second is the state between a release pull request and
     its `--publish`.

   Reachable tags only, so a branch that is behind a release does not fail. When the folder is not the top of a git
   checkout or no such tag is reachable, it prints `skipped: the latest tag (<reason>)` and passes. The lines are
   `FAIL: CHANGELOG.md: '<heading>' is not '## X.Y.Z (YYYY-MM-DD)'`,
   `FAIL: CHANGELOG.md: <version> is not below <version above>`,
   `FAIL: CHANGELOG.md: <n> '## Unreleased' headings, or not the first` and
   `FAIL: the latest tag v<version> is not one of the first two versions of CHANGELOG.md`.
8. **The `validate` job.** It installs `@anthropic-ai/claude-code@2.1.358`, with a comment that the pin is raised by
   hand, and loses `continue-on-error: true`: with a fixed CLI a red job means a defect in the plugin. The job name
   stays, `(not blocking)` included, and stays true: the ruleset does not require the job, so it does not block a merge.
   A new rule 14 in `tests/test-ci-parts.sh` says that the job `validate` exists, has exactly one install line that ends
   in `@X.Y.Z`, and has no `continue-on-error:` line. Otherwise: `the validate job is malformed (<reason>)`.
9. **Declined: the ajv oracle.** The two validators differ on purpose: `2.0` is not an integer here (bug #136), an
   unknown key is a warning, and the reviewer pairing is a rule that a schema cannot express. An oracle would need a
   list of exceptions, Node and a third-party package for a validator of 225 lines. `tests/smoke-validate.sh` has cases
   for the keywords, and the lint refuses a schema keyword the validator does not support. The pull request says so.
10. **One pull request.** The items are small and touch the same test files; none grew enough to be split off. The pull
    request body has one line per item: `done`, `done (the rest was done in iteration <N>)` or `declined: <reason>`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Each item is done or declined with a line in the PR | Items 1 to 8 are done by decisions 1 to 8, in the issue's order; item 9 is declined by decision 9; the lines in the pull request by decision 10 |

## Tests

All for criterion 1, by item:

- Item 1, `smoke-json.sh`: the records of the four files equal jq's. The fixture already has `false`, `null`, `1e3` and
  `-0.5E-2`. A control changes one `false` to `true` in a copy of the awk output, and the comparison must fail.
  `test-smoke-json-jq-crlf.sh` still passes with the stand-in.
- Item 2, `smoke-status.sh`: the run of decision 2. A control run with only page 1 (`hasNextPage` false) must differ
  from the expected file.
- Item 3, `smoke-check.sh`, section "groups": the stand-in is copied into its small repository. A step without a mark
  that runs `jq` exits 127 and its output has the text of decision 3; a step marked `jq` does not see the stand-in.
  Both with `--jobs 1` and `--jobs 2`. The committed file is executable.
- Items 4, 5 and 7, the new `test-lint-strict.sh`, which runs single sections on small copies:
  - `--skills`: the repository's own files pass. Each of these fails with its line: no first `---`; no closing `---`; a
    `name:` only in the body; a name that is not the folder; an agent whose name is not its file; an agent without a
    description; two `name:` lines. A file with CRLF line ends passes.
  - `--agent-roles` with a syntax error in the schema prints `FAIL: schema/nightmill.schema.json does not parse`, ends
    with `LINT FAILED` and exits 1. In `tests/lint.sh` no line starts with `json_load`.
  - `--release-metadata` in a scratch git repository: the repository's own changelog passes. Each of these fails with
    its line: a repeated version, two versions exchanged, a heading without a date, a second `## Unreleased`, and a
    reachable tag that is only the third heading. These pass: the tag on the first or the second heading, `0.10.0`
    above `0.9.0`, a newer tag that is not reachable, no tag, and a folder that is not a git checkout.
- Item 5, `smoke-check.sh` and `test-lintcopy-output.sh`: the lint copies of `smoke-check.sh` pass on the repository as
  it is, with the definition of `lint_load` that `lint_in` writes.
- Item 6, `smoke-status.sh`: the three `fake_gh_expect` calls. No line of the file greps for `item-edit|item-add`.
- Item 8, `test-ci-parts.sh`: cases for an install line without a version, one with `@latest`, a
  `continue-on-error: true` in the job and a missing job. The pull request's own `validate` job is green.
- `test-lintcopy-output.sh`: the usage line names `[--skills]`, and `lint_skills` is in its list of functions.
- By hand, once, with the result in the pull request: the whole lint with a syntax error in each of the three files of
  item 5 ends with `LINT FAILED` after the section "== shell".
- `bash tests/check.sh` is green.

No manual check: no file under `skills`, `agents` or `hooks` changes.

## Files touched

- `tests/lint.sh`: `lint_load`, `lint_skills` with `--skills`, the changelog and tag rules (decisions 4, 5 and 7).
- `tests/check.sh`: the `PATH` in `step_cmd` and its comment; the step `add bash test-lint-strict.sh`; the new map
  line `map tests/fixtures/no-jq/* smoke-check.sh`, and `test-lint-strict.sh` added to the line of `tests/lint.sh` (the
  only line it needs: every `--affected` run already runs the lint on the real files).
- `tests/smoke-json.sh`, `tests/fixtures/smoke-json-crlf/jq`: decision 1.
- `tests/smoke-status.sh`, `tests/fixtures/status/a-pages/page1.json` and `page2.json` (new): decisions 2 and 6.
- `tests/smoke-check.sh`: decision 3, and `lint_load` in `lint_in` (decision 5).
- `tests/fixtures/no-jq/jq` (new, mode 755): decision 3.
- `tests/test-lint-strict.sh` (new): items 4, 5 and 7.
- `tests/test-lintcopy-output.sh`: the usage line and the function list.
- `tests/test-gitbash-part-times.sh`: `test-lint-strict.sh` in `untimed`.
- `.github/workflows/ci.yml`, `tests/test-ci-parts.sh`: decision 8.
- `CHANGELOG.md`, under `Unreleased`: "- Iteration 134 (#161): the tests and the lint are stricter: smoke-json.sh
  compares every value of the example, this repository's config and the schema with jq; the status test reads ages from a
  second page and compares the exact gh calls; tests/check.sh hides jq from the bash steps that are not marked jq; the
  lint checks that the frontmatter of every skill and agent closes and names its folder or file, goes on after a JSON
  file that does not parse, and checks that the changelog's versions descend and include the latest tag; the validate job
  runs a pinned Claude Code version and fails when the plugin is not valid."

## Risks

- A test on some machine uses jq unnoticed and now fails in `tests/check.sh`. That is the purpose, and CI on Ubuntu runs
  the same steps without jq already. The CI run by hand covers macOS and Git Bash.
- If the stand-in loses its executable bit, the shell skips it and jq is visible again. The test in `smoke-check.sh`
  fails then.
- The pinned CLI gets old, and nothing raises it. The `evals` job keeps the newest version, so a change in a new CLI can
  still show there every week.
- `validate` can now turn a CI run on `main` red, for example when npm is down. It does not block a merge; the job is
  run again.
- A release that is merged but never tagged makes the lint fail at the release after the next one. Running `--publish`
  for it fixes that.
- The check is over its budget. The new test runs only single lint sections on small copies, and the status test gains
  two runs, so the added time is some seconds.

## Size estimate

L: about 450 lines. `tests/lint.sh` about 100 (30 of them the `lint_load` lines), `test-lint-strict.sh` about 140, the
other tests about 130, the page fixtures about 40 (one node per line), `ci.yml`, `check.sh`, the stand-ins and the
changelog about 40.

## Not done

- No ajv oracle (decision 9).
- The CLI of the `evals` job is not pinned, and no Dependabot entry is added; the issue names only the `validate` job.
- The `validate` job does not become a required check: that is a change to the ruleset.
- No check that every version has a tag (0.1.0 and 0.1.1 have none) or that the dates of the headings descend.
- The frontmatter's other keys, such as `allowed-tools`, `model` and `tools`, are not checked beyond what other sections
  do.
- `json_get` is not called for every leaf: one awk process per leaf would take minutes in Git Bash. The records it reads
  are compared instead.
- The check is not made faster.
