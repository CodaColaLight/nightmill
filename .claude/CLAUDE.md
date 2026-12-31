# .claude/CLAUDE.md

nightmill is a Claude Code plugin that carries a lights-out development workflow; `README.md` says what
it is and how a project installs it. This file is for working *on* nightmill.

## Development process

This project runs on the [nightmill](https://github.com/CodaColaLight/nightmill) workflow plugin: itself, from
the installed release. The rules are in `skills/workflow/SKILL.md`
(`/nightmill:workflow`); this project's values are in `.claude/nightmill.json` (board 2 on the
`CodaColaLight` account, labels, areas, the check command, slots). `/spec` writes the
spec for a Ready story, `/next` implements an Approved one, `/fix` fixes a bug, `/story` files a story,
`/check` runs the check. An agent only works on issues whose board status is Ready or Approved, and, named by
number, on a story at Spec, Spec review, In progress or Review to finish its own work, and on a bug at In progress or Review when the maintainer granted it one more run; only the maintainer sets
Ready and Approved. Run the check before every commit; never commit red.

**Work on the installed release; never `claude --plugin-dir .` here** (`docs/decisions/0003`). A folder
loaded with `--plugin-dir` is a protected path, so with `.` almost every edit in this repository prompts.
Edit in a worktree (`../nightmill-wt/<slug>`). To try a skill that is still changing, start a session in
another folder with `claude --plugin-dir <a separate checkout>`. Before a release, install the release
branch as a preview: `claude plugin marketplace add CodaColaLight/nightmill#release/vX.Y.Z`. Only one
marketplace named `nightmill` is registered at a time (stable or preview), and never load the same skills
twice (installed and `--plugin-dir`) in one session; they shadow each other.

## Rules the workflow skill does not know

- **Generic.** `tests/lint.sh` fails on any word from the private word list (`tests/forbidden-words.local.txt`): the name of the project
  nightmill was extracted from, its maintainer, its domain. That holds for issues and specs too.
- **Bash only.** A script in `scripts/` is bash and runs in bash on Linux and macOS and in Git Bash on Windows
  (decision record 0004); a change to one has a smoke step in `tests/smoke-*.sh`. No PowerShell file is added: the
  lint fails on one that is not on the list of `tests/test-no-powershell.sh`, which holds only `tests/check.ps1`
  (a wrapper that runs `bash tests/check.sh`) and `tools/make-icon.ps1` and `tools/make-social-preview.ps1` (run by
  hand). `tests/check.sh` runs what the machine can run and lists what it skipped; CI runs all of it (bash on
  Ubuntu and on macOS, and in Git Bash on Windows). The one exception is the optional companion: the folder
  companion/ may use Python 3 and SQLite, and no skill, hook or script may need it
  (docs/decisions/0011-the-companion-may-use-python-and-sqlite.md). The lint fails on a script in another
  language anywhere else.
- **Config keys are a contract.** A new key goes into `schema/nightmill.schema.json` with a description
  and a default, into `templates/nightmill.example.json`, and into the README's configuration table.
  Renaming or removing one is a story, never a bug fix.
- **The status flow is fixed.** The eight statuses and who sets them change only with a decision record
  in `docs/decisions/` (short, dated, `NNNN-title.md`).
- **CHANGELOG by version.** `CHANGELOG.md` has one section per plugin version. An iteration's entry is a
  bullet under `Unreleased` naming the iteration and the issue; any other change under `skills/`, `agents/`,
  `scripts/` or `hooks/` (not only an iteration) gets a bullet there too, naming the issue or pull request (a bug
  fix excepted: bugs carry no entry); the maintainer cuts a version with
  `scripts/release.sh --version X.Y.Z`, merges the release pull request it opens, then runs
  it again with `--publish` to tag. The lint keeps `plugin.json`, the changelog and the README line in step.
  Projects pin by version.
- **CI and merging.** `ci.yml` runs on every push and PR to `main`. A ruleset protects `main`: squash
  only, no force push, a PR merges only when the lint, the bash smoke-test job, the macOS smoke-test job
  and the Git Bash smoke tests pass (`claude plugin validate` does not block). The two macOS and Windows checks are
  required but skipped on an ordinary PR: they run weekly (Monday 04:00 UTC), on `workflow_dispatch` and on a release
  PR (head branch `release/*`, which also runs the full steps), so a release cannot merge without them. A change that
  can break bash 3.2 or Git Bash: run them by hand (`gh workflow run ci.yml --ref <branch>`) before merging. Only ever `gh pr merge <n> --auto --squash`; a plain
  `gh pr merge` would let the admin bypass merge a red PR. A red PR is fixed, never forced.

## Commands

```sh
bash tests/check.sh                                   # everything the machine can run
bash tests/lint.sh                                    # generic words, JSON, skill frontmatter, shell syntax
bash tests/smoke-slot.sh; bash tests/smoke-render.sh; bash tests/smoke-json.sh
claude plugin validate . --strict
bash scripts/render-templates.sh --project . --force   # after editing areas or invariants
powershell -ExecutionPolicy Bypass -File tools/make-icon.ps1                               # after editing the icon
powershell -ExecutionPolicy Bypass -File tools/make-social-preview.ps1                     # after the icon or the tagline changes; upload docs/social-preview.png in Settings > General by hand
```

## Layout

```
.claude-plugin   plugin.json (name, version), marketplace.json, icon.png
skills           one folder per skill: workflow (rules), spec, next, fix, story, bug, triage, check, init, status, models,
                 control, retro
agents           worker.md, code-reviewer.md, spec-reviewer.md, tester.md, retrospective.md
scripts          slot, new-worktree, render-templates, status, models, validate-config, stages, history, load,
                 room, control, panel, dashboard, drive, gate, template-board, guard, session-start, release, parts,
                 strays, retro, approval, step, pick, watch-checks, resume, tester-files, verdict, pr-body, line,
                 prompt, notes, run, event;
                 each as .sh; lib/ holds what they share (awk and sh helpers)
companion        the optional companion in Python 3: __main__.py (the command), sync.py, store.py (the SQLite file),
                 serve.py (the page's server), tasks.py (what the page shows), page.py (its HTML),
                 approval.py (the approval setting and the pull request that changes it), events.py (the event record)
hooks            hooks.json (SessionStart hint, PreToolUse guard), panel.tsx (the slots pane), panel.test.tsx
schema           nightmill.schema.json, every config key described; events.json, every kind of event of a run
templates        nightmill.example.json, ISSUE_TEMPLATE/*.yml with {{placeholders}}, CLAUDE.snippet.md, prompts/*.md
tests            lint.sh, smoke-*.sh, test-*.sh, check.sh and check.ps1 (its wrapper for a PowerShell prompt), fixtures/ (canned inputs for the tests)
tools            make-icon.ps1, make-social-preview.ps1, fonts/ (Creepster, SIL OFL, licence beside it)
docs             specs/ (iteration specs), decisions/
evals            the claude plugin eval suite of /status, /story and /spec: one folder per case, prompt.md and graders/
```
