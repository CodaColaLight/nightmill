# Iteration 139: a decision record says what the optional companion may use beyond bash

Status: delivered in iteration 139 (PR #695)

Story #519, epic #518. Decision record 0011 lets one folder, `companion/`, use Python 3 and SQLite, and says how it stays
apart from the plugin's bash scripts. The invariant "Bash only" names that exception, and the lint, which today refuses
only PowerShell files, refuses a script in any other language outside that folder. No part of the companion is built.
The files that change are `docs/decisions/0011-the-companion-may-use-python-and-sqlite.md` (new),
`docs/decisions/0004-scripts-in-one-language.md`, `.claude/nightmill.json`, `.github/ISSUE_TEMPLATE/story.yml`,
`.github/ISSUE_TEMPLATE/bug.yml`, `CONTRIBUTING.md`, `.claude/CLAUDE.md`, `tests/test-no-powershell.sh`, `tests/lint.sh`
and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no.
- *A new, renamed or removed config key*: no. One string in the list `invariants` changes; the key does not.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. The pull request changes files under `.claude/` and `.github/`, so it is not auto-merged; the maintainer merges it.

The changed tests are bash and run on Linux and macOS and in Git Bash on Windows. No script changes, so no smoke step is
added.

## Facts this rests on

Read on this branch at 0926ee8 on 2026-12-26.

- **No lint refuses a language other than PowerShell.** `tests/test-no-powershell.sh`, called from `tests/lint.sh`,
  refuses `.ps1`, `.psm1` and `.psd1` files beyond three. A `.py` or `.js` file in `scripts/` passes the lint today.
- The only tracked files with an extension of decision 6 are `hooks/panel.tsx` and `hooks/panel.test.tsx`, a mod that
  Claude Code itself runs. Every file whose first line is a shebang names bash.
- The text of "Bash only" stands word for word in `.claude/nightmill.json`, in both issue forms (rendered from it) and in
  `tests/lint.sh`, section "the invariant is Bash only (#363)", which compares them.
- The plugin's source in `.claude-plugin/marketplace.json` is `./`, the whole repository, so a folder at its top is
  installed with the plugin.
- `/usr/bin/python3` on the macOS machine used here is 3.9.6.
- Number 0010 is taken by iteration 138 (#172), which is not merged yet. This record is 0011 whichever merges first.

## Decisions

1. **The runtime and the engine** (the maintainer's answer on #519): Python 3 with its standard library only, its web
   server (`http.server`) and its `sqlite3` module, so the database engine is SQLite. No package is installed. The oldest
   version is 3.9, the one found on macOS above.

2. **The folder** is `companion/` at the top of the repository. Python is allowed there and nowhere else.

3. **When a project has the companion.** The files come with the plugin, so "without it" cannot mean that they are
   missing. A project has the companion once its maintainer has started it there, which creates its database. Without
   that database no script calls the companion. #520 names the database's path.

4. **The record**, `docs/decisions/0011-the-companion-may-use-python-and-sqlite.md`, dated with the day it is written, with
   `Status: accepted by the maintainer's approval of the spec of iteration 139 (#519)` and
   `Amends: 0004, for the folder companion/ only`. At most 60 lines, in the form of 0009. It says:
   - **What it may use.** Decisions 1 and 2. The page it serves may hold HTML, CSS and JavaScript that run in the
     browser, with no build step and nothing loaded from another host.
   - **Why Python and SQLite.** A page that takes input and a database need a server and an engine, which bash and the
     POSIX tools do not have. Python brings both in one install with no packages. SQLite is one local file with no server
     of its own. `http.server` is not made for production, which is enough here only because the companion serves one
     person on their own machine: it listens on the loopback address alone. Node with its built-in SQLite module was the
     other choice; it needs a recent Node, and that module is newer and less settled.
   - **The plugin never needs it.** No skill, hook or script needs the companion, its database or Python to run. A
     script may use the companion only as an extra: when the project has none, Python is missing or the call fails, the
     script does what it does without it, with the same exit code. The scripts stay bash, and the files they write
     (`ledger.tsv`, the slot markers) stay the record; the database is a copy or an addition.
   - **How it is installed.** With the plugin, in the plugin's folder; there is no second download. The user adds Python
     3.9 or later. Git for Windows does not bring Python, so on Windows it is an extra install. `/nightmill:init` neither
     installs nor asks for it.
   - **How it is started.** By the maintainer, by hand: `python3 "<plugin>/companion" <command>`, on Windows
     `py -3 "<plugin>/companion" <command>` (a folder with a `__main__.py`). The stories that build it name the commands.
     No skill, hook or script starts it for the first time. Without Python 3.9 or the `sqlite3` module it ends with one
     line that says what is missing.
   - **A project without it sees no change**: decision 3, and no new prompt, permission rule, process, file or line of
     output.
   - **What of 0004 this changes.** 0004 chose bash only and turned down a second runtime because every user would have
     to install it. This record adds a runtime for those who choose the companion and for nobody else. Every other rule of
     0004 stands: all scripts are bash, and no PowerShell file is added, in `companion/` either.
   - A second language, a package or a second folder takes a new record.

5. **The texts.**
   - The `Status:` line of 0004 becomes `Status: accepted 2026-11-22 (#361); amended by 0011 for the folder companion/`.
     Nothing else in 0004 changes.
   - The invariant becomes, on one line:

     ```
     Bash only — every script is bash and behaves the same in bash on Linux and macOS and in Git Bash on Windows; the PowerShell files are frozen, and no new one is added; only the optional companion in companion/ may use Python 3 and SQLite (docs/decisions/0011)
     ```

     The issue forms are rendered with `bash scripts/render-templates.sh --project . --force`. Issues filed earlier keep
     their old checkbox text.
   - The "Bash only" bullet of `CONTRIBUTING.md` gets at its end: `The one exception is the optional companion: the
     folder companion/ may use Python 3 and SQLite, and no skill, hook or script may need it
     (docs/decisions/0011-the-companion-may-use-python-and-sqlite.md). The lint fails on a script in another language
     anywhere else.`
   - The "Bash only" bullet of `.claude/CLAUDE.md` gets the same two sentences. Its layout does not change: the folder
     does not exist yet.

6. **The lint** is a rule 4 in `tests/test-no-powershell.sh`, which already walks the tree and has scratch cases. A file
   is a script in another language when one of these holds:
   - its extension, in any case, is one of `py pyw js mjs cjs jsx ts mts cts tsx rb pl pm php lua tcl r go rs java kt cs
     swift bat cmd vbs fish zsh ksh csh`;
   - its first line starts with `#!` and the interpreter is not `bash`. The interpreter is the last path part of the
     first word, or, when that is `env`, of the first word after it that is neither an option nor an assignment. A
     trailing carriage return is ignored.

   Exempt are the files under `companion/` at the top of the repository (exact case) and `hooks/panel.tsx` and
   `hooks/panel.test.tsx` by their full path. The files read are those of rule 2 before it leaves out `docs/` and the
   others: tracked and untracked files that git does not ignore, or the `find` list outside a git checkout. A listed file
   that is gone is skipped. The first lines are read in one pass, not with a process per file, because that is slow in Git
   Bash. Each finding prints, once per file, and exits 1:

   ```
   FAIL: <path> is a script in another language; every script is bash, and only companion/ may use another one (decision record 0011)
   ```

   Rules 1 to 3 do not change, so a PowerShell file under `companion/` is still refused. The last line becomes
   `OK: no PowerShell script is left or named, and no script outside companion/ is in another language`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A decision record names the runtime and the database engine the companion may use, and why | Decisions 1, 2 and 4 |
| 2 | The record says the plugin's skills, hooks and scripts never need the companion to run | Decision 4, "The plugin never needs it" |
| 3 | The record says how the companion is installed and started, and that a project without it sees no change | Decisions 3 and 4 |
| 4 | The invariant text in the configuration and the contributor guide names the exception | Decision 5 |
| 5 | The lint that refuses a script in another language lets the companion's folder through and nothing else | Decision 6 |

## Tests

- Criteria 1 to 3: `tests/lint.sh`, section "the invariant is Bash only (#363)", asserts that the record's file exists.
  What it says is prose that nothing parses (iteration 73, decision 1), so the pull request review reads it against
  decision 4 and against record 0004.
- Criterion 4, same section: its `bash_only` text is the new one, so the configuration and both forms must carry it
  exactly once. `CONTRIBUTING.md` and `.claude/CLAUDE.md` must each name the record's path.
- Criterion 5: cases in `tests/test-no-powershell.sh`, on its scratch trees:
  - *rule 4, let through*: `companion/__main__.py`, `companion/web/page.js` and a `companion/run` that starts with
    `#!/usr/bin/env python3` give no output.
  - *rule 4, extension*: `scripts/a.py`, `tools/b.JS`, `docs/c.rb`, `hooks/other.tsx`, `companion.py`,
    `scripts/companion/a.py` and `companion-old/a.py` are each refused with the exact line.
  - *rule 4, shebang*: a file `scripts/a` with `#!/usr/bin/env python3`, `#!/usr/bin/env -S node`, `#!/bin/sh` or
    `#!/usr/bin/python3` and a carriage return is refused; `#!/usr/bin/env bash` and `#!/bin/bash` are not, also with a
    carriage return.
  - *rule 4, once*: `scripts/a.py` with a Python shebang gives one line.
  - *rule 4, the pane*: `hooks/panel.tsx` and `hooks/panel.test.tsx` give no output.
  - *rule 1 in the companion*: a PowerShell file in `companion/` is still refused by rule 1.
  - The run on the repository itself passes.

`bash tests/check.sh` is green. There is no manual check.

## Files touched

- `docs/decisions/0011-the-companion-may-use-python-and-sqlite.md` (new): decision 4.
- `docs/decisions/0004-scripts-in-one-language.md`: the `Status:` line.
- `.claude/nightmill.json`: the invariant's text.
- `.github/ISSUE_TEMPLATE/story.yml`, `.github/ISSUE_TEMPLATE/bug.yml`: rendered again.
- `CONTRIBUTING.md`, `.claude/CLAUDE.md`: the "Bash only" bullet.
- `tests/test-no-powershell.sh`: rule 4, its cases, the header and the last line.
- `tests/lint.sh`: the text and the new checks of the section "the invariant is Bash only (#363)", and the comment of the
  section that calls `tests/test-no-powershell.sh`.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 139 (#519): decision record 0011 lets an optional companion in the folder companion/ use Python 3 (standard library only) and SQLite; no skill, hook or script may need it, and a project that never starts it sees no change. The invariant Bash only names the exception, and the lint now fails on a script in any other language outside that folder. Nothing of the companion is built yet.`

## Risks

- **A script comes to depend on the companion.** The lint sees files, not calls, so a bash script that starts `python3`
  passes it. The record forbids it, and each story of the epic is reviewed against the record.
- **A language that is not on the list** passes without a shebang. The list is easy to extend.
- **The new rule refuses a file someone adds on purpose**, such as a second mod in `hooks/`. The author then adds its
  exact path to the exemption, where the review sees it.
- **The check is over its budget.** The rule adds one pass over the tree and its cases to a test that takes under a second
  here; no new step.

## Size estimate

M: about 160 lines: 60 in the record, 65 in `tests/test-no-powershell.sh`, 15 in `tests/lint.sh` and 20 in the other files.

## Not done

- No part of the companion: no folder, no Python file, no database, no command and no config key.
- The database's path and tables, the sync, the page and its port are left to the other stories of the epic.
- How the companion's own tests run in the check and in CI is left to the first story that adds code there.
- The lint does not look for another language inside a bash script or a workflow, nor for a script that calls the
  companion.
- The README does not change: there is nothing to install or start yet.
