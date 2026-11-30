# Iteration 88: the forbidden-words check fails on main without its list, warns on a pull request, ignores blank lines and scans tracked files, file names and commit messages

Status: delivered in iteration 88 (PR #445)

Story #152, epic #107 (hardening from the code review; finding MD-T1 of the code review of 0.2.0). The section
`== forbidden words` of `tests/lint.sh` skips itself whenever the word list is missing, so the lint job stays green on a
pull request from a fork or from Dependabot and would stay green on `main` if the secret were lost. After this
iteration the lint job says what to do when the list is missing: fail on a push to `main`, a `::warning::` annotation
on a pull request, the old skip line everywhere else (decisions 1 to 3). Blank lines in the list are ignored (decision
4), only tracked files are scanned (decision 6), and file names (decision 7) and the commit messages of the pull request
(decision 8) are checked as well. A new argument `--words` runs the section alone (decision 9), for the new test
`tests/test-lint-words.sh`, which exercises every case with a fake list. A lint pin keeps the three `ci.yml` lines
the check depends on (decision 11), tested by new cases in `tests/smoke-check.sh`. Changes `tests/lint.sh`,
`.github/workflows/ci.yml`, `tests/check.sh`, `tests/smoke-check.sh`, `README.md`, `CONTRIBUTING.md` and
`CHANGELOG.md`, and adds `tests/test-lint-words.sh`. Two one-time steps for the maintainer are outside the pull request
(decision 5 and the maintainer's one-time check below).

## Story trigger and manual check

- **Not a story trigger.** Going through the three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no. No status, and nobody who sets one, changes.
  - *A new, renamed or removed config key*: no. `.claude/nightmill.json`, the schema, `templates/nightmill.example.json`
    and the README's configuration table do not change. The two new names `FORBIDDEN_WORDS_MISSING` and
    `FORBIDDEN_WORDS_COMMITS` are environment variables of `tests/lint.sh`, set only by `ci.yml`, like the existing
    `FORBIDDEN_WORDS`; they are not config keys.
  - *A change to the slot marker format*: no. No script under `scripts/` changes.
- **Invariants.** *Generic*: this is the story that enforces it. The spec, the test and the code name no word from
  the private list; the test uses made-up words only (decision 10). *Bash only*: `tests/lint.sh` and the new test are
  bash, use only `git`, `grep`, `awk`, `tr`, `find`, `xargs` and `mktemp` with a template, and run the same in bash on
  Linux and macOS and in Git Bash on Windows; no PowerShell file is added. *Fixed flow*, *Config-driven*,
  *Compatible*: untouched.
- **The manual check does not apply.** Nothing under `skills`, `agents` or `hooks` (`verification.manualCheckPaths`)
  changes.
- **The maintainer's one-time check, outside the pull request.** The workflow's own reaction to a missing secret shows
  only in a real run without it, which no test in the pull request can make. Once, after the merge, the maintainer:
  1. In a personal fork of the repository (Actions enabled; a fork has none of the upstream secrets), pushes the merged
     `main` to the fork's `main`. The fork's lint job fails with the FAIL line of decision 2.
  2. From a throwaway branch of that fork with any harmless change, opens a draft pull request against
     `CodaColaLight/nightmill` (approving the workflow run if GitHub asks). The lint job passes, and the run's summary and
     the pull request's checks show the warning *Forbidden words not checked* of decision 3.
  3. Closes the pull request without merging and deletes the branch; the first lint job on the real `main` after the
     merge shows `words: <n>` and no skip line.
  If a step shows otherwise, the maintainer files a bug.
- **Never auto-merged.** The implementing pull request changes `.github/workflows/ci.yml`, a path under `.github/`, so
  `/next` withholds auto-merge with the fixed line of the workflow skill, and the maintainer merges it by hand with
  `gh pr merge <n> --auto --squash` after the steps under **Risks**. The spec pull request (docs only) is not affected.
- **Shells and steps.** The new test runs as a bash step of `tests/check.sh` (every bash job, so also in the Git Bash
  parts). The lint job runs the changed section on the real list in CI.

## Facts this rests on

Read on 2026-11-30 against `main` at 981ed1b, plus read-only `gh` calls.

- `tests/lint.sh` lines 108 to 119: the list is `tests/forbidden-words.local.txt` or the variable `FORBIDDEN_WORDS`
  (written to a temp file); when that file is empty or missing the section prints
  `skipped: no word list (tests/forbidden-words.local.txt or FORBIDDEN_WORDS)` and does not fail. Otherwise it runs
  `grep -rniF --exclude-dir=.git --exclude=forbidden-words.local.txt -f <list> .`: every file in the tree, tracked or
  not; an empty line of the list is an empty pattern, which matches every line of every file; file names and commit
  messages are never read. The finding holds.
- `.github/workflows/ci.yml`: the job `lint` checks out with the default depth (1) and runs `bash tests/lint.sh` with
  `FORBIDDEN_WORDS: ${{ secrets.FORBIDDEN_WORDS }}`. The workflow runs on `push` to `main` and on `pull_request`.
  The other jobs run `tests/check.sh`, whose step list holds the lint too, without the secret.
- `gh secret list`: the Actions secret `FORBIDDEN_WORDS` exists; `gh secret list --app dependabot` lists none, so a
  Dependabot pull request runs the lint without a list today. The log of the last run on `main` (run 46473339678)
  shows the section ran (no skip line).
- `tests/smoke-status.sh`, `tests/smoke-release.sh`, `tests/smoke-validate.sh`, `tests/test-spec-template.sh` and
  `tests/test-lintcopy-output.sh` run the lint on a copy of the repository made with `tar --exclude=.git`, and
  `tests/smoke-check.sh` runs sections of it in a scratch folder: trees that are not a git checkout. Decision 6 keeps
  them working.
- `tests/lint.sh`, section `== CI selects the steps a pull request affects` (lines 1325 to 1356): the CHECK_SELECT pin
  compares the env line of `ci.yml` with one exact string and fails on any other; its `fetch-depth: 0` rule is checked
  for the job `smoke-bash` only. `tests/smoke-check.sh` runs that section alone on a scratch copy of `ci.yml`
  (`mkcopy`, `lint_in`) and breaks one line per case (`lint_break cienv`, `lint_break cidepth`). Nothing pins the lint
  job's lines today.
- Iteration 4 added the secret to the lint job and kept the skip "without the secret"; this iteration changes that
  skip in CI only, with the reason in decision 1. Iteration 38 hardened `ci.yml`; its lint rules (`== CI runs with
  least privilege`) are not touched: no `: write`, no new job, no new `uses:` line.
- `CONTRIBUTING.md` says the check "does not run on pull requests from forks, so the maintainer checks it in review";
  that stays true and gains the warning (see **Files touched**).

## Decisions

1. **The workflow tells the lint what a missing list means.** A new variable `FORBIDDEN_WORDS_MISSING` takes `fail`,
   `warn` or the empty string. The lint job sets it to
   `${{ github.event_name == 'push' && github.ref == 'refs/heads/main' && 'fail' || 'warn' }}`. The lint does not read
   `GITHUB_EVENT_NAME` or `GITHUB_REF` itself: those are set in every job of the run, and the smoke jobs run the lint
   (in `tests/check.sh` and on copies of the repository) without the secret, so a lint that read them would fail every
   push to `main`. Unset or empty (a developer's machine, the smoke jobs): the old skip line, exit unaffected. Any other
   value: `FAIL: FORBIDDEN_WORDS_MISSING is '<value>'; it must be empty, warn or fail`.
2. **Fail on main.** With `fail` and no list the section prints
   `FAIL: no word list on a push to main (the secret FORBIDDEN_WORDS is missing or empty)` and the lint fails.
3. **Warn on a pull request.** With `warn` and no list the section prints, as its first line, exactly
   `::warning title=Forbidden words not checked::No word list on this pull request (FORBIDDEN_WORDS is empty: a pull request from a fork, or from Dependabot without its own secret). Check the generic-words rule in review.`
   then the old skip line; the lint's exit is unaffected. GitHub shows the line as a warning annotation on the run and
   on the pull request's checks.
4. **What counts as a list.** The list comes from `FORBIDDEN_WORDS` when it is not empty, else from
   `tests/forbidden-words.local.txt` (as today). It is cleaned into a temp file (`mktemp
   "${TMPDIR:-/tmp}/nightmill-lint.XXXXXX"`, removed by the existing `EXIT` trap): a carriage return is removed, leading
   and trailing spaces and tabs are removed, and a line that is then empty is dropped. Every other line is one word,
   matched as a fixed string, case-insensitive, as a substring (as today). A list with no word left counts as no list
   (decisions 1 to 3). After the cleaning the section prints `words: <n>` (the count only, never a word).
5. **Dependabot gets its own copy of the secret.** A Dependabot pull request reads Dependabot secrets, not Actions
   secrets. The maintainer runs `gh secret set FORBIDDEN_WORDS --app dependabot` once, with the same content as the
   Actions secret; the workflow does not change for it. Without it a Dependabot pull request gets the warning of
   decision 3, which is what the criteria ask.
6. **Only tracked files, where there is a checkout.** When `git rev-parse --show-prefix` succeeds and prints an empty
   line (the lint's folder is the top of a git checkout; a worktree counts), the files scanned are those of
   `git ls-files -z`, minus a path that is not a regular file in the tree (deleted, not committed); the section prints
   `scanned: <m> tracked files`. The list file gets no exclusion here: it is gitignored, and if it ever became tracked
   its own lines fail the lint, which is right. Otherwise (a copy without `.git`, as the smoke tests make) every
   regular file is scanned as today, minus `./tests/forbidden-words.local.txt`, and the section prints
   `scanned: <m> files (not a git checkout, every file)`. The scan feeds the names NUL-separated to
   `xargs -0 grep -HniF -f <list> --` (no long command line in Git Bash), with stdout and stderr each kept in a temp
   file: a non-empty stdout is printed and gives `FAIL: project-specific words found in files (see above)`; a non-empty
   stderr is printed and gives `FAIL: the scan could not read every file (see above)`. The exit status of `xargs` is not
   used (it is 123 whenever one batch has no match).
7. **File names.** The same list of paths (decision 6), one per line, is matched with `grep -iF -f <list>`; each match
   is printed as `file name: <path>`, then `FAIL: project-specific words found in file names (see above)`.
8. **Commit messages of the pull request.** A new variable `FORBIDDEN_WORDS_COMMITS` holds a git revision range. The
   lint job sets it to
   `${{ github.event_name == 'pull_request' && format('{0}..{1}', github.event.pull_request.base.sha, github.event.pull_request.head.sha) || '' }}`
   and its checkout gets `fetch-depth: 0`, so both commits are present. When the variable is not empty and there is a
   list, the section writes `git log --format='%x01%H%n%B' <range>` to a temp file: each commit is a line of byte 0x01
   followed by its full SHA, then its message (subject and body). `grep -niF -f <list>` runs over that file; an awk
   pass maps each matching line number to the SHA of the nearest 0x01 line above it, skips the 0x01 lines themselves,
   and prints each matching message line as `commit <first 12 characters of the SHA>: <line>`, then
   `FAIL: project-specific words found in commit messages of <range> (see above)`; it prints
   `commits: <c> in <range>` before, `<c>` being the number of 0x01 lines. When `git log` fails on the range:
   `FAIL: cannot read the commits of FORBIDDEN_WORDS_COMMITS=<range>`. When the variable is set but the folder is not a
   checkout (decision 6): `FAIL: FORBIDDEN_WORDS_COMMITS is set, but this is not a git checkout`. Empty or unset: no
   commit check (a developer's machine, a push to `main`). The SHAs reach the step through `env:`, never inline in
   `run:`.
9. **`--words` runs the section alone.** A test hook mirroring `--specs`; it widens the lint's interface by one flag.
   The section moves into a function `lint_words`, called in place by the full lint; `bash tests/lint.sh --words` runs
   only it and ends with `LINT OK` or `LINT FAILED` (exit 1), like `--specs`. The usage line becomes
   `usage: bash tests/lint.sh [--specs | --words]`. The section reads nothing but the list, git and the files, so it
   runs in a scratch checkout holding only `tests/lint.sh`. Testing through the full lint instead was weighed and
   dropped: every other section would need the whole repository in each scratch checkout and would fail or slow every
   case for reasons unrelated to the words.
10. **The test never sees the real list.** `tests/test-lint-words.sh` unsets `FORBIDDEN_WORDS`,
    `FORBIDDEN_WORDS_MISSING` and `FORBIDDEN_WORDS_COMMITS` and builds each case in a scratch git repository under
    `mktemp -d "${TMPDIR:-/tmp}/nightmill-test-lint-words.XXXXXX"` (git identity passed with `-c user.name=... -c
    user.email=...`), with a copy of `tests/lint.sh` and a fake list made of two made-up tokens, `zqfakeword` and
    `qzfakename`, written to the scratch `tests/forbidden-words.local.txt` or passed in `FORBIDDEN_WORDS`. It never
    reads the repository's own list.
11. **A lint pin keeps the lint job's three lines.** Losing any of them would bring back a silent skip with every test
    green, so the section `== CI selects the steps a pull request affects` of `tests/lint.sh` gains, after its awk
    pass, a pin in the style of the CHECK_SELECT one: exact strings compared with the lines of the job `lint` (from
    `  lint:` to the next line of the form `  <job>:`), each of which must hold its line exactly once:
    - `          FORBIDDEN_WORDS_MISSING: ${{ github.event_name == 'push' && github.ref == 'refs/heads/main' && 'fail' || 'warn' }}`
    - `          FORBIDDEN_WORDS_COMMITS: ${{ github.event_name == 'pull_request' && format('{0}..{1}', github.event.pull_request.base.sha, github.event.pull_request.head.sha) || '' }}`
    - `          fetch-depth: 0`

    A missing or mistyped line prints `FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line
    '<expected line, trimmed>' (iteration 88)`. A line naming `FORBIDDEN_WORDS_MISSING` or `FORBIDDEN_WORDS_COMMITS`
    anywhere else in the file prints `FAIL: .github/workflows/ci.yml: FORBIDDEN_WORDS_MISSING or
    FORBIDDEN_WORDS_COMMITS occurs outside its line in the job lint` (a second assignment would override the first).
    The existing `fetch-depth` rule for `smoke-bash` and its message stay as they are.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A push to `main` without the word list fails the lint job | Decisions 1, 2 and 11; `ci.yml` under **Files touched**; the maintainer's one-time check |
| 2 | A pull request without it shows a visible warning annotation | Decisions 1, 3, 5 and 11; the maintainer's one-time check |
| 3 | Blank lines in the list are ignored | Decision 4 |
| 4 | Only tracked files are scanned, and file names and commit messages of the pull request are checked as well | Decisions 6, 7, 8 and 11 |

## Tests

The section's cases are in the new `tests/test-lint-words.sh` (decision 10), each case running `bash tests/lint.sh --words` in its scratch
checkout and asserting the exit status and the lines named; the test ends with `test-lint-words: ok`.

- Criterion 1: *missing, fail*: no list and `FORBIDDEN_WORDS_MISSING=fail` exits 1 with the FAIL line of decision 2;
  the same with a list of blank and whitespace-only lines (CRLF endings) also exits 1. *missing, unset*: no list and
  the variable unset exits 0 with the skip line and no `::warning` line. *bad mode*: `FORBIDDEN_WORDS_MISSING=yes`
  exits 1 with the FAIL line of decision 1. A lint job on `main` without the secret is the maintainer's to watch (see
  **Risks**); the test proves the lint's side.
- Criterion 2: *missing, warn*: no list and `FORBIDDEN_WORDS_MISSING=warn` exits 0, its first line after the section
  header is exactly the line of decision 3, and the skip line follows. How GitHub renders the annotation only a real
  pull request shows.
- Criterion 3: *blank lines*: a list of `zqfakeword`, an empty line, a line of spaces and `qzfakename`, in a checkout
  whose files hold neither token, exits 0 and prints `words: 2` (today it fails on every line). *trimmed*: a list line
  `zqfakeword` followed by a space and a carriage return still finds a tracked file holding `ZQFAKEWORD` (exit 1:
  trimmed, case-insensitive).
- Criterion 4: *tracked content*: a committed file holding the token exits 1 and its path appears in the output.
  *untracked*: the same file left untracked (not added) exits 0. *file name*: a committed file named
  `notes-qzfakename.txt` with clean content exits 1 with `file name: notes-qzfakename.txt`. *commits*: a commit whose
  message body holds the token, on top of a base commit, exits 1 with `FORBIDDEN_WORDS_COMMITS=<base>..HEAD` and a
  `commit <sha>:` line, and exits 0 with the variable unset; a token in the base commit's message only, with the same
  range, exits 0. *bad range*: `FORBIDDEN_WORDS_COMMITS=nosuch..HEAD` exits 1 with the FAIL line of decision 8.
  *not a checkout*: the scratch tree copied without `.git` and an untracked-there file holding the token exits 1 (every
  file is scanned), its list file is not reported, and `FORBIDDEN_WORDS_COMMITS` set there exits 1 with its FAIL line.
- *source*: the token passed only in `FORBIDDEN_WORDS` (no list file) finds a tracked file holding it.
- The pin (decision 11), criteria 1, 2 and 4: new `lint_break` cases in `tests/smoke-check.sh`, beside `cienv` and
  `cidepth`, each running the section on a scratch copy of `ci.yml` in its temp folder with one line broken and
  expecting a non-zero exit and the FAIL line of decision 11: *wordsmissinggone* (the `FORBIDDEN_WORDS_MISSING:` line
  deleted), *wordsmissingtypo* (`'fail'` changed to `'fial'`), *wordscommitsgone* (the `FORBIDDEN_WORDS_COMMITS:` line
  deleted), *wordscommitstypo* (`base.sha` changed to `base.ref`), *lintdepthgone* (`fetch-depth: 0` deleted between
  `  lint:` and `  smoke-bash:`), *lintdepthtypo* (that line changed to `fetch-depth: 1`), and *wordsoutside* (the
  `FORBIDDEN_WORDS_MISSING:` line copied into the job `smoke-bash`, expecting the second FAIL line). The existing
  unbroken copy (`lint-ok`) still passes, which proves the real `ci.yml` holds all three lines.
- The existing lint-on-a-copy tests (`smoke-status.sh`, `smoke-release.sh`, `smoke-validate.sh`,
  `test-spec-template.sh`, `test-lintcopy-output.sh`, and the section runs of `smoke-check.sh`) keep passing unchanged
  (decision 6, fallback).
- The full lint in the lint job, with the real list, is the CI proof that the real repository is clean under the new
  scan (tracked files, names, the pull request's own commits).

## Files touched

- `tests/lint.sh`: the header comment (point 1) says what a missing list does in CI and that tracked files, file names
  and the pull request's commit messages are checked; the usage line and the `--words` branch (decision 9); the
  section `== forbidden words` rewritten as `lint_words` (decisions 1 to 4 and 6 to 8); the pin of decision 11 at the
  end of the section `== CI selects the steps a pull request affects`, with a comment naming iteration 88.
- `.github/workflows/ci.yml`: the job `lint` gets `with: fetch-depth: 0` on its checkout and, beside
  `FORBIDDEN_WORDS`, the env lines `FORBIDDEN_WORDS_MISSING` (decision 1) and `FORBIDDEN_WORDS_COMMITS` (decision 8).
  The job's name, its comment line and its timeout stay.
- `tests/test-lint-words.sh`: new (**Tests**, decision 10).
- `tests/smoke-check.sh`: the seven `lint_break` cases of the pin (**Tests**, decision 11), after `cidepth`, under a
  comment naming iteration 88. `ci.yml` and `tests/lint.sh` already map to it in `tests/check.sh`.
- `tests/check.sh`: `add bash test-lint-words.sh` in name order (after `test-lint-pipefail.sh`), and
  `test-lint-words.sh` appended to the existing `map tests/lint.sh ...` line.
- `README.md`: the sentence about the private word list (section "Developing nightmill") gains: "In CI a push to `main` fails
  without the list, and a pull request without it passes with a warning annotation; tracked files, file names and the
  pull request's commit messages are checked."
- `CONTRIBUTING.md`: the **Generic** bullet: "does not run on pull requests from forks (the lint job shows a warning
  there), so the maintainer checks it in review".
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 88 (#152): the forbidden-words check of tests/lint.sh can no longer be skipped silently in CI: a push to main without the word list fails the lint job, a pull request without it gets a warning annotation (FORBIDDEN_WORDS_MISSING, set by ci.yml); blank lines of the list are ignored; only tracked files are scanned, and file names and the commit messages of a pull request (FORBIDDEN_WORDS_COMMITS) are checked too. a lint pin keeps the lint job's lines in ci.yml. bash tests/lint.sh --words runs the check alone; tests/test-lint-words.sh covers it with a fake list.`

## Risks

- **Main turns red if the secret goes.** That is the point, but the merge itself must not do it: the Actions secret
  exists today (see **Facts**). Before merging the maintainer confirms it still does (`gh secret list`).
- **Dependabot keeps warning** until the maintainer sets the Dependabot secret (decision 5). Nothing breaks without it.
- **The new scans can find what the old one did not**: a file name or a commit message of an open pull request. They
  fail that pull request, which is the invariant; the fix is a rename or a reworded commit (rebased branch).
- **Untracked files are no longer scanned locally.** A new file is checked once it is added (`git add`) or in CI, where
  every file is tracked; a local run before `git add` does not see it.
- **Matches are printed in the CI log**, as today; a pull request that fails here exposes the matched line in a public
  log. Unchanged behaviour, limited to the line that broke the rule.
- **Manual merge.** The pull request changes `.github/`, so it waits for the maintainer; a mistake in the expressions
  of decisions 1 and 8 shows only in a real run, which the pull request's own lint job is; the pin (decision 11) keeps
  the expressions from changing unnoticed afterwards, and the maintainer's one-time check proves the missing-list path.

## Size estimate

M: about 100 changed lines in `tests/lint.sh`, about 170 in the new test, 10 in `tests/smoke-check.sh`, 4 in `ci.yml`,
2 in `tests/check.sh`, and 4 in the README, `CONTRIBUTING.md` and the changelog, about 290 in all.

## Not done

- **Short words and whole-word matching.** A word still matches as a substring, case-insensitive; there is no minimum
  length. The criteria do not ask for it, and whole-word matching would let a word embedded in an identifier or a
  domain through.
- **The pull request's title and body** are not checked. The criteria name file names and commit messages only; a
  title or body edited after the run would also need a new trigger (`edited`) to be meaningful.
- **A push to `main` checks no commit message** (the squash commit included); only a pull request's commits are read.
- **Comment lines in the list** (`#`) and any list format besides blank lines are not introduced.
- **Setting the Dependabot secret** is the maintainer's one-time step (decision 5), not part of the pull request.
- **Forks** still run without the list; they get the warning, and the maintainer checks the rule in review.
