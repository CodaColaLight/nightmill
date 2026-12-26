# Iteration 135: the repository's community files, attributes and tag history are complete

Status: delivered in iteration 135 (PR #682)

Story #162 of epic #107 lists seven hygiene items from the code review of 0.2.0 (finding LOW-HYGIENE) and wants each one
done or declined with a line in the pull request. This spec does five (`CODEOWNERS`, `CODE_OF_CONDUCT.md`, `*.png` as
binary, the note on the missing 0.1.x tags, the check of private vulnerability reporting) and declines two (the SPDX
headers, and `/init` editing a project's `.gitignore`, which an existing spec forbids; see Decision 3 for what the
maintainer has to settle). The files that change are `.github/CODEOWNERS` (new), `CODE_OF_CONDUCT.md` (new),
`.gitattributes` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none. The status flow and who sets a status stay the same, no config key is added, renamed or removed,
and the slot marker format stays the same. The manual check of `verification.manualCheckPaths` (`skills`, `agents`,
`hooks`) does not apply, because no file under those paths changes. It would apply if the maintainer chose the other
answer of Decision 3. No script changes, so no smoke step is added and nothing depends on the shell.

The pull request changes a path under `.github/`, so `/next` does not enable auto-merge
(`skills/workflow/ci.md`, "The changed paths"); the maintainer merges it.

## Facts this rests on

Read on `main` at 7ae872c and from the GitHub API on 2026-12-25. The finding still holds, except where noted.

- There is no `CODEOWNERS` in the root, `.github/` or `docs/`, and no `CODE_OF_CONDUCT.md`.
- The ruleset `main` requires a pull request with `required_approving_review_count` 0 and `require_code_owner_review`
  false. The repository has one collaborator, `CodaColaLight`, which is also the login the agent runs as. The README
  ("Security model", "Running as a separate login") says that a code-owner review gates nothing in that setup, because
  an author cannot approve their own pull request.
- `.gitignore` of this repository has `.claude/settings.local.json` (already done, ticked in the issue).
- `skills/init/SKILL.md`, **Edit permission**, **Git.**, says of a project's `.gitignore`: "Never edit `.gitignore`".
  That is iteration 12's rule ("What `/init` does", item 3, and its "Not done"), and the README says it too ("The edit
  permission"). `/init` runs `git check-ignore` and tells the user to add the line.
- `.gitattributes` has `* text=auto eol=lf` and `*.ps1 text eol=lf`. Two PNG files are tracked, `.claude-plugin/icon.png`
  and `docs/social-preview.png`. Git detects both as binary today (`git ls-files --eol` prints `i/-text w/-text`), so
  marking them changes no stored byte.
- The first tag is `v0.2.0`. Version 0.1.0 came with commit dff0c18 and 0.1.1 with 01f5bde; neither has a tag or a
  GitHub Release.
- `grep -rl SPDX scripts tests` finds nothing. 186 tracked `.sh` files are under `scripts/` and `tests/`. `LICENSE` is
  Apache License 2.0 and GitHub reports it as `Apache-2.0`.
- `gh api repos/CodaColaLight/nightmill/private-vulnerability-reporting` prints `{"enabled":true}`.

## Decisions

1. **`CODEOWNERS`: done.** The file is `.github/CODEOWNERS`, so that its own rule for `/.github/` covers it. Its
   content, exactly:

   ```
   # Who is asked to review a change to what runs in CI, in a release or on a user's machine.
   # The ruleset of main does not require this review: see "Running as a separate login" in README.md.
   /.github/ @CodaColaLight
   /.claude/ @CodaColaLight
   /scripts/ @CodaColaLight
   /tests/ @CodaColaLight
   ```

   The four paths are those the README tells a project to name (`.github/`, `.claude/`, `scripts/` and the files the
   check runs); they include `ci.yml` and `tests/lint.sh`, which the issue names. The ruleset does not change: with
   `require_code_owner_review` on, no pull request of the only login could merge. Until the agent has its own login the
   file only makes GitHub request the maintainer's review on someone else's pull request.

2. **`CODE_OF_CONDUCT.md`: done.** A short file in the root that adopts the Contributor Covenant 2.1 by link instead of
   copying it. Its content, exactly:

   ```
   # Code of conduct

   This project follows the [Contributor Covenant, version 2.1](https://www.contributor-covenant.org/version/2/1/code_of_conduct/).
   It applies to the issues, pull requests, discussions and every other space of this repository.

   ## Reporting

   Report a problem privately to the maintainer: open the **Security** tab of this repository, choose
   **Report a vulnerability** and begin the title with `Conduct:`. Do not open a public issue for it.

   If the report is about the maintainer, or you would rather not write to them, use GitHub's
   [Report abuse](https://docs.github.com/en/communities/maintaining-your-safety-on-github/reporting-abuse-or-spam).

   nightmill is maintained by one person, so replies are best effort. The maintainer may edit or remove a comment, close
   an issue or pull request, or block an account, and does not name the reporter in public.
   ```

   The Covenant needs a contact. The maintainer's profile shows no address and none is invented here; the private
   reporting form is on and is the one private channel the repository already has.

3. **The ignore rule in projects: declined in this story, for the maintainer to confirm.** The issue says `/init`
   "should add the rule there"; iteration 12 decided that `/init` never edits `.gitignore`. This spec does not
   overturn that decision, so `/init` stays as it is: it says when the file is not ignored. Approving this spec
   confirms it. To have the rule added instead, the maintainer says so before approving, and the spec is revised: a
   change of `skills/init/SKILL.md` and of the README's sentence, with the manual check.

4. **`.gitattributes`: done.** One line, `*.png binary`, between the two existing lines. `binary` stands for
   `-diff -merge -text`, so git never converts line endings in a PNG and never diffs or merges it as text.

5. **0.1.x tags: said in the changelog, not tagged.** These two lines go under the heading `## 0.1.1 (2026-11-03)`,
   after its bullet, with one empty line before them:

   ```
   0.1.0 and 0.1.1 have no tag and no GitHub Release: the first tag is `v0.2.0`. Their commits are dff0c18 (0.1.0) and
   01f5bde (0.1.1).
   ```

   A tag made now would carry a date and a release that never happened, and projects pin by the version in
   `plugin.json`, not by a tag (decision 0002).

6. **SPDX headers: declined.** The issue calls them optional. The root `LICENSE` covers every file, and the headers
   would touch 186 scripts without changing what the license says.

7. **Private vulnerability reporting: confirmed.** It is enabled. The implementer runs the `gh api` call of "Facts this
   rests on" again, read-only, and reports its answer. If it no longer prints `{"enabled":true}`, the item is not met and
   the maintainer turns it on in the repository settings; the implementer changes no setting.

8. **The lines in the pull request.** The issue has one acceptance criterion, so the implementer's `Criteria` line for
   criterion 1 names all seven items, separated by semicolons, in the issue's order, each as `<item>: done` or
   `<item>: declined, <reason>`:

   `CODEOWNERS: done, .github/CODEOWNERS; code of conduct: done, CODE_OF_CONDUCT.md; .gitignore: done here, declined for /init (iteration 12: it never edits .gitignore); .gitattributes: done, *.png binary; 0.1.x tags: done, the changelog says there are none; SPDX headers: declined, optional and LICENSE covers every file; private vulnerability reporting: done, enabled`

   `scripts/pr-body.sh` prints that line under `## How verified`, as `- Implementer, criterion 1: <the line>`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Each item is done or declined with a line in the PR | Decisions 1 to 7, one per item; Decision 8 for the line in the pull request |

## Tests

The criterion is about files, attributes and a repository setting, so the tests are these commands, run in the
checkout, and two manual steps.
No test file and no step of `tests/check.sh` is added: nothing here has behaviour that can regress, and the check is
over its time budget.

- Criterion 1, `CODEOWNERS`: `grep -c '^/[a-z./]*/ @CodaColaLight$' .github/CODEOWNERS` prints 4 (today the file is
  missing). After the push, `gh api 'repos/CodaColaLight/nightmill/codeowners/errors?ref=<branch>'` prints
  `{"errors":[]}`.
- Criterion 1, code of conduct: `grep -c 'contributor-covenant.org/version/2/1' CODE_OF_CONDUCT.md` prints 1 (today the
  file is missing).
- Criterion 1, ignore rules: `git check-ignore .claude/settings.local.json` prints the path, today and after.
- Criterion 1, attributes: `git check-attr text diff merge -- .claude-plugin/icon.png docs/social-preview.png` prints
  `unset` six times (today `text` is `auto` and the others are `unspecified`), and `git status --short` lists no PNG
  file.
- Criterion 1, tags: the commits that the changelog's 0.1.1 section names are the ones that carry the two versions. This
  command prints `"version": "0.1.0"` and `"version": "0.1.1"` (today it prints nothing, because the section names no
  commit):

  ```
  awk '/^## /{p=($2=="0.1.1")} p' CHANGELOG.md | grep -oE '\b[0-9a-f]{7}\b' |
    while read -r c; do git show "$c:.claude-plugin/plugin.json" | grep -o '"version": "[^"]*"'; done
  ```

  The sentence itself is prose and gets no grep (iteration 73, decision 1). Manual step: the implementer reads the
  section and confirms that it says that both versions have no tag; today it does not say so.
- Criterion 1, SPDX: declined, so no file changes; the next test checks that the pull request says so.
- Criterion 1, the line in the pull request: once the pull request is open, this command prints 7, one for each item of
  Decision 8 (before that there is no such line). A lower number means that an item is missing and the criterion is not
  met:

  ```
  gh pr view <pr> --json body --jq .body | grep '^- Implementer, criterion 1: ' |
    grep -oE '(CODEOWNERS|code of conduct|\.gitignore|\.gitattributes|0\.1\.x tags|SPDX headers|private vulnerability reporting): (done|declined)' |
    sort -u | wc -l
  ```

  Manual step, by the session that opened the pull request: read the same line and confirm that each `declined` has its
  reason, for SPDX and for the `/init` part of `.gitignore`.
- Criterion 1, private vulnerability reporting: the `gh api` call of Decision 7 prints `{"enabled":true}`.
- `bash tests/check.sh` is green, the forbidden-words lint over the new files included.

No manual check: no file under `skills`, `agents` or `hooks` changes.

## Files touched

- `.github/CODEOWNERS`: new, the six lines of Decision 1.
- `CODE_OF_CONDUCT.md`: new, the text of Decision 2.
- `.gitattributes`: the line `*.png binary` (Decision 4).
- `CHANGELOG.md`: the two lines of Decision 5 under 0.1.1, and under `Unreleased`: "- Iteration 135 (#162): the repository
  has a .github/CODEOWNERS (the maintainer for .github/, .claude/, scripts/ and tests/; the ruleset does not require
  the review) and a CODE_OF_CONDUCT.md (Contributor Covenant 2.1, with private reporting), .gitattributes marks *.png as
  binary, and the changelog says that 0.1.0 and 0.1.1 were never tagged."

## Risks

- `CODEOWNERS` can be read as protection that is not there. Its second comment line says that the review is not required.
- A conduct report arrives in the form for security advisories. The `Conduct:` title tells them apart. If private
  vulnerability reporting is ever turned off, `SECURITY.md` and `CODE_OF_CONDUCT.md` both lose their channel.
- A fix round of the code review that changes `.github/CODEOWNERS` is not pushed by `/next` and goes to the maintainer.
  The exact text in Decision 1 keeps that unlikely.

## Size estimate

S: about 30 lines added: 6 in `.github/CODEOWNERS`, about 18 in `CODE_OF_CONDUCT.md`, 1 in `.gitattributes`, 4 in
`CHANGELOG.md`.

## Not done

- `/init` does not write `.gitignore` in a project (Decision 3).
- No 0.1.x tag or release is created (Decision 5), and no SPDX header is added (Decision 6).
- The ruleset and the repository settings do not change; the code-owner review stays not required (Decision 1).
- Other binary files get no attribute: the issue names only `*.png`, and git detects the tracked font as binary.
- `README.md`, `CONTRIBUTING.md` and `SECURITY.md` do not change.
