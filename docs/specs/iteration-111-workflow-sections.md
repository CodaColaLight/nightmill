# Iteration 111: the workflow skill keeps the status flow, the hard rules and what lives where, and a run reads each other section from a file of its own before the step that needs it

Status: delivered in iteration 111 (PR #574)

Story #538 of epic #533 (reducing the tokens spent), after #537 (iteration 110, the rare-path reference files). Every
session that touches an issue, a slot or a pull request loads the whole `workflow` skill, 964 lines and 84078 bytes,
and keeps it in its context for every later turn, although most of it applies to a few steps. After this iteration
`skills/workflow/SKILL.md` keeps its frontmatter and configuration preamble, "What lives where", "The status flow
(fixed)" and "Hard rules", and names, in a new short index, a file for each of the nine other sections (decisions 1 to
3); each file is one whole section moved word for word. Every skill that cites a section of the workflow skill gets one
**Workflow sections** paragraph that names each file it needs with the point before which the run reads it (decisions 4
and 5); the citations themselves keep their text. A line-by-line proof shows that every rule is in exactly one place
(decision 6), a new structure test checks that every cited section exists and every file is named (decision 7), and the
pins of the lint and the tests move with the text (decision 8). This iteration applies after iteration 110's pull
request #572 has merged (decision 9). Files that change: `skills/workflow/SKILL.md`; nine new files in
`skills/workflow/`; the `SKILL.md` of `next`, `fix`, `spec`, `bug`, `story`, `retro`, `triage`, `check`, `control`
and `init`; `tests/test-workflow-sections.sh` (new); `tests/fixtures/workflow-sections/edits-111.txt` (new);
`tests/lint.sh`, `tests/check.sh`, fifteen other test files and `tests/fixtures/flow/pass.txt` (listed under Files
touched); `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The status flow stays in `skills/workflow/SKILL.md` verbatim (its lines 49 to 99), the table of
who sets each status included, and no decision record changes: the change is not "a change to the status flow or who
sets a status". No config key is added, renamed or removed: the points of decision 4 name steps and actions, never a
key. No script changes, so the slot marker format stays the same.

**Invariants.** **Generic** holds: the new text names no project. **Fixed flow** holds (above). **Bash only** holds: no
script changes, the new test is bash, no PowerShell file is added. **Config-driven** holds: nothing project-specific is
written into a skill. **Compatible** holds: the section files ship in the same plugin version as the skills that name
them, and a project reads nothing new.

**The manual check applies.** `skills/` changes (`verification.manualCheckPaths` holds `skills`, `agents` and `hooks`;
no file under `agents/` or `hooks/` changes). Its steps are at the end of Tests.

**Shells and smoke steps.** No script and no `tests/smoke-*.sh` logic changes; three smoke files change a path only
(`smoke-flow.sh`, `smoke-check.sh`, `smoke-validate.sh`, decision 8). `tests/test-workflow-sections.sh` and the changed
tests run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS and in Git Bash on
Windows weekly and on a release pull request. The new test uses no associative array, no `mapfile` or `readarray` and
no `${x,,}` or `${x^^}`, compares line lists with `LC_ALL=C sort` and `comm`, strips `\r` before it compares a line,
and commits in its temporary repository with `git -c user.name=test -c user.email=test@example.invalid`, as
`tests/test-rare-paths.sh` does.

## Facts this rests on

Read and run on 2026-12-06, on macOS, on a clone of `origin/feat/110-rare-path-references` at 7d0e429 (iteration 110,
PR #572, open; `main` is e859ac8). Iteration 110 does not change `skills/workflow/SKILL.md` (`git diff main 7d0e429 --
skills/workflow/SKILL.md` is empty), so its line numbers below hold on `main` too. All other line numbers are those of
7d0e429.

- **The sections and their sizes** (a section runs from its `## ` heading to the line before the next `## ` heading
  outside a code fence; bytes with the newline). `skills/workflow/SKILL.md`: 964 lines, 84078 bytes, 14223 words; the
  frontmatter and preamble (lines 1 to 39, the injection of the configuration and **The configuration**) 3878 bytes.

  | Section | Lines | Line count | Bytes |
  |---|---|---|---|
  | What lives where | 40 to 48 | 9 | 618 |
  | The status flow (fixed) | 49 to 99 | 51 | 4417 |
  | Stories and bugs | 100 to 126 | 27 | 2498 |
  | Picking an issue | 127 to 225 | 99 | 9732 |
  | Definition of done | 226 to 238 | 13 | 1025 |
  | Verify before every commit | 239 to 259 | 21 | 1624 |
  | Agent roles and models | 260 to 307 | 48 | 3946 |
  | Findings and fix rounds | 308 to 533 | 226 | 17917 |
  | Asking the maintainer | 534 to 647 | 114 | 8251 |
  | Parallel work | 648 to 764 | 117 | 11049 |
  | CI and merging | 765 to 948 | 184 | 17798 |
  | Hard rules | 949 to 964 | 16 | 1325 |

- **"Review" is not a section.** The line `## Review` (line 361) stands inside a code fence (lines 360 to 368): it is the
  template of a pull request's `## Review` section, part of "Findings and fix rounds". The workflow skill has twelve
  `## ` sections, not thirteen; the story's "largest sections (CI and merging, Parallel work, Review)" are, measured, CI
  and merging, Findings and fix rounds and Parallel work.
- **The citations, measured.** A citation is, in the text with line breaks made spaces and runs of spaces made one, a
  bold name, optionally followed by ` in **...**`, ` of **...**` or ` and **...**`, then ` in the `workflow` skill`,
  ` of the `workflow` skill`, ` (the `workflow` skill` or ` (`workflow` skill`; or a quoted name followed by
  ` of the `workflow` skill`. In `skills/*/*.md` outside `skills/workflow/` there are 135 cited names in 18 files. 120
  name a part of a section that moves, 15 a part that stays (**The configuration** 11 times, once in each skill with the
  injection; **Hard rules** in `next` line 94 and `spec` line 94; **The approval** in `next` line 102 and `spec` line
  156). By section of the moved names:

  | Section | Names | Cited as | Files that cite it |
  |---|---|---|---|
  | Parallel work | 36 | Parallel work, The pause and the limits, A take behind the base | `next` (core 9, `resume.md` 2), `fix` (core 10, `batch.md` 1), `spec` 7, `retro` 2, `bug`, `story`, `triage`, `check`, `control` (1 each) |
  | Agent roles and models | 23 | Agent roles and models, Which effort | `next` 8, `fix` (core 8, `fast-lane.md` 1), `spec` (core 4, `extra-round.md` 1), `retro` 1 |
  | Findings and fix rounds | 20 | Findings and fix rounds, When the rounds are used up, "The pull request" | `next` (core 5, `extra-round.md` 1), `fix` (core 5, `batch.md` 1, `extra-round.md` 1), `spec` (core 6, `extra-round.md` 1) |
  | Asking the maintainer | 16 | Asking the maintainer | `next` 3, `spec` 3, `fix` 2, `bug` 2, `story` 2, `retro` 2, `init` 2 |
  | Picking an issue | 13 | Picking an issue, The claim | `next` (core 3, `resume.md` 2), `fix` (core 2, `batch.md` 1), `spec` (core 4, `resume.md` 1) |
  | CI and merging | 9 | CI and merging, Watching the checks, A rebase conflict | `next` 3, `fix` 3, `spec` 3 |
  | Definition of done | 2 | Definition of done | `next` line 209, `fix` line 81 |
  | Stories and bugs | 1 | Stories and bugs | `next/parts.md` line 3 |
  | Verify before every commit | 0 | | named only without a section name: `next` line 662 ("which the workflow skill allows before a commit") |

  Every cited name is a `## ` heading or a bold name at the start of a line of the section that holds it. The other
  mentions without a section name ("the workflow rule", "the findings block of the workflow skill", "the `Tie` dialog
  of the workflow skill", "the does-not-finish line of the `workflow` skill" and the like, in `next` lines 409, 525,
  526, 1003, 1114, `fix` 41, 229, 357, 358, 698, 813, `retro` 85, `spec` 206, 207, 364, 387 and the three
  `extra-round.md`) point into Parallel work, Picking an issue, Findings and fix rounds and CI and merging, which the
  same skill cites by name. `models` and `status` cite nothing; no agent file, hook or script names a section.
- **Where each run first needs a section** (the steps of the cores): `next` runs the gate before every step (line 27),
  picks in step 1 (line 35), launches the tester in step 3 ("The tester", line 458), has the review and the manual
  check in step 4 (lines 205 to 210), rebases in step 5 (line 220), merges in step 7 (line 334), watches in step 9
  (line 352); `fix`: step 1 picks (the `Tie` dialog, line 41), step 3 claims (line 57), step 4 launches the tester or
  the fast lane's one agent, step 5 reviews and does the manual check (lines 76 to 81), step 6 rebases and merges (lines
  83 to 176), step 7 watches; `spec`: step 1 picks (line 44), step 3 launches the writer and then the reviewer (lines
  125 to 128), step 4 opens and merges the pull request (line 141). A dispute exchange over a tester's test (rule 5 of
  "The tester's files", `next` line 882, `fix` line 577) can come before the code review.
- **What pins the workflow text, measured.** On a throwaway copy of 7d0e429 with the nine sections cut out into files
  exactly as decisions 1 and 2 say, `tests/lint.sh` and 34 tests that read the skills were run, and compared with the
  same runs on the unchanged copy. Failures new on the cut copy, and only these (each pinned text was then found in the
  file named; the full list of changes is decision 8):
  - `tests/lint.sh`: line 538 (`wf`, the role names, `roles.<role>.model`, the schema path, `roles.<role>.effort`):
    `roles.md`. Line 793 (`wf`, the findings block, `review.maxFixRounds`, `validate-config`, and line 821's
    `Auto-merge is not enabled:`): `findings.md`. Line 840 (`--capacity --porcelain`): `parallel.md`. Line 1018 (the
    format lines of the spec reviewer's block): `findings.md`. Line 1108 (`scripts/room.sh`, `Stopped: `):
    `parallel.md`. Line 1990 (`in `/fix all` and in `/spec``): `parallel.md`. Lines 2024 to 2032: of `pr_need
    skills/workflow/SKILL.md`, `except the earlier pull requests of a story delivered in several` is in
    `stories-and-bugs.md`, the other three stay in `SKILL.md`; `pr_bullet ... 'only the last one says'`:
    `stories-and-bugs.md`. Lines 2070 and 2071 (`room: leftover process`, `a stop is a separate step`): `parallel.md`.
    Line 2095 (`its file is read only for a failure`): `verify.md`. The `--quick`, `check: QUICK`, `--affected` and
    `check: AFFECTED` pins (lines 1392, 1535) pass: the preamble, which stays, holds them.
  - Started by the lint: `tests/test-limits-docs.sh` line 125 (`wf`: `scripts/gate.sh`, `Stopped by a limit: `,
    `--add-label blocked`, `tool_uses`, `--model`, `total_tokens`, `duration_ms`): `parallel.md`.
    `tests/test-extra-round.sh` line 35 (`W`, used at lines 43 and 54): `findings.md`. `tests/test-config-from-base.sh`
    lines 54 and 89 (the workflow entry of each list: `--admin=`, `diff --name-only --no-renames
    origin/<git.baseBranch>...<branch>`): `ci.md`; lines 73 and 74 pass (the preamble).
  - `tests/test-checkpoints.sh` line 127 (the region `**A rebase conflict.**` to `**Watching the checks.**`): `ci.md`;
    line 72 (`work`, the hard rules) passes. `tests/test-board-listing.sh` lines 43 and 44 (`skills/workflow/SKILL.md`
    names `board.statusField` and `board.priorityField`): `picking.md`. `tests/test-claim.sh` line 8 (`W`, used at
    lines 67 and 68): `picking.md`. `tests/test-decision-dialogs.sh`: the `need_sec "$W" "$SEC"` lines (61, 128, 135,
    141, 149, 155, 168, 172): `asking.md`; lines 83 and 84 (the `Tie` dialog): `picking.md`; lines 91, 136, 144, 165,
    169 and 182 (the `Extra round` and `Finding <i>` dialogs and the final messages): `findings.md`.
    `tests/test-manual-check-line.sh` line 52 (`## Definition of done`): `done.md`; line 53 (`## CI and merging`):
    `ci.md`; line 110 (no `manualCheckCommand`) forbids a text in `$W`. `tests/test-rebase-conflict.sh` line 9 (`W`, used
    at 59 and 61): `ci.md`. `tests/test-slot-behind.sh` line 37 (the region `## Parallel work` to `## CI and merging`):
    `parallel.md`. `tests/test-watch-checks.sh` line 26 (`W`, used at 34 and 81): `ci.md`. `tests/test-verdict-lines.sh`
    line 64 (the region `## CI and merging` to `**Watching the checks.**`): `ci.md`; line 65 (`## Hard rules`) passes.
  - `tests/smoke-flow.sh` with `tests/fixtures/flow/pass.txt`: the 22 rows whose second field is
    `skills/workflow/SKILL.md` (rows 59, 65, 68 to 72, 76, 79, 80, 93, 104, 107 to 111, 115, 118, 119, 128, 134):
    every fragment is in `picking.md`; `smoke-flow.sh` lines 474 and 475 break and name the same file.
    `tests/smoke-check.sh` line 1182 (`lint_break shflag skills/workflow/SKILL.md 's/--capacity --porcelain/...'`)
    passes a broken copy, because the text moved: `parallel.md`. `tests/smoke-validate.sh` line 327 breaks the role
    name in `skills/workflow/SKILL.md`; after line 538 checks `roles.md`, that break must edit `roles.md`.

  Everything else passed: `test-approval` (the status flow and the hard rules stay), `test-resume-stuck`,
  `test-bug-skill` (the Backlog row stays), `test-skill-config-fallback`, `test-guard-rules`, `test-triage-skill`,
  `test-script-modes`, `test-next-status-line`, `test-fix-pick`, `test-story-dedup`, `test-story-invocable`,
  `test-docs-low-gaps`, `test-skills-low-gaps`, `test-security-model`, `test-unattended-docs`, `test-fast-lane` and
  `test-rare-paths`. The checks that run on every skill file by the glob `skills/*/*.md` (since iteration 110:
  `tests/lint.sh` lines 675 and 1657, `test-approval.sh` 90, `test-guard-rules.sh` 161, 216, 226, 240, 272, 300,
  `test-script-modes.sh` 28, `test-story-invocable.sh` 22, `test-limits-docs.sh` 153, `test-watch-checks.sh` 51, 73,
  84, `test-decision-dialogs.sh` 94) see the section files without a change. Two failures occur on the unchanged copy
  too, in this sandbox (`waitfor: slot 1 did not show the step 'taking'`, a step's background process left behind):
  process tests, not pins.
- **The structure test of iteration 110 stays true.** With the cut, the index of decision 3 and the paragraphs of
  decision 4 applied to the copy, `bash tests/test-rare-paths.sh` printed `RARE PATHS OK`: its check 6 (a path
  `${CLAUDE_PLUGIN_ROOT}/skills/<x>/<y>.md` named in a skill file exists) now also covers the nine new paths, and its
  orphan and heading checks cover only `next`, `fix` and `spec`. Its check 7 fails on a core that names one of its own
  reference files outside a **Rare path:** sentence; so no section file may be called `resume.md`, `parts.md`,
  `extra-round.md`, `fast-lane.md` or `batch.md`, and no **Workflow sections** item names one of those files.
- **The proof works on the copy.** For `workflow`, `next`, `fix`, `spec`, `bug`, `story`, `retro`, `triage`, `check`,
  `control` and `init`, the non-blank lines of all `.md` files of the folder before and after, sorted, differ by
  exactly the 83 added and the one removed line of decision 6 (`workflow` +20 -1, `next` +12, `fix` +10, `spec` +9,
  `bug` +5, `story` +5, `retro` +6, `triage`, `check`, `control` and `init` +4 each).
- **How a file is read.** As iteration 110 measured: the loader fills in `${CLAUDE_PLUGIN_ROOT}` in a plugin skill's
  `SKILL.md`, so the paths of decisions 3 and 4 reach the session as absolute paths; a file read with the Read tool is
  read as it is written. `claude plugin validate . --strict` passes with extra files beside a `SKILL.md` (iteration
  110). `tests/check.sh` line 295 maps `skills/workflow/*` to its tests, a pattern on the path, so a section file
  selects the same steps.

## Decisions

**1. The sections and their files.** Nine files in `skills/workflow/`, one per `## ` section other than the three the
criteria keep:

| File | Heading (its first line, unchanged) | Old lines | Bytes | Why it moves |
|---|---|---|---|---|
| `stories-and-bugs.md` | `## Stories and bugs` | 100 to 126 | 2498 | cited once, on the rare path of a story in several pull requests |
| `picking.md` | `## Picking an issue` | 127 to 225 | 9732 | needed at step 1 of `/spec`, `/next`, `/fix`, never by the other skills |
| `done.md` | `## Definition of done` | 226 to 238 | 1025 | needed at the manual check of `/next` and `/fix` only |
| `verify.md` | `## Verify before every commit` | 239 to 259 | 1624 | needed where a run commits or runs the check |
| `roles.md` | `## Agent roles and models` | 260 to 307 | 3946 | needed at the first launch of a role |
| `findings.md` | `## Findings and fix rounds` | 308 to 533 | 17917 | needed from the first review or dispute on; largest with `ci.md` |
| `asking.md` | `## Asking the maintainer` | 534 to 647 | 8251 | needed only by a run that reaches a question |
| `parallel.md` | `## Parallel work` | 648 to 764 | 11049 | needed by the gate of every skill but `/status`, `/models`, `/init` |
| `ci.md` | `## CI and merging` | 765 to 948 | 17798 | needed from the rebase on (`/next` step 5, `/fix` step 6, `/spec` step 4) |

**What stays in `SKILL.md`:** the frontmatter and the preamble (lines 1 to 39, 3878 bytes; the injection of the
configuration works only in `SKILL.md`, and **The configuration** is cited by all eleven skills that inject it), "What
lives where" (618 bytes), "The status flow (fixed)" (4417 bytes; **The approval** is cited by `/next` and `/spec`) and
"Hard rules" (1325 bytes; cited by `/next` and `/spec`, and every run is bound by them): 10238 bytes, small, and needed
by every run that touches an issue. Each file name is the section's subject in one word or a hyphenated phrase, and none
equals a reference file name of iteration 110 (Facts).

**2. Whole sections move, verbatim.** A file holds exactly the lines of its section, from its heading to the line
before the next heading, byte for byte, the trailing blank line included. `SKILL.md` keeps its old lines 1 to 99 and 949
to 964 unchanged, apart from the description (line 3), and gets the section of decision 3 between them, so its
headings are, in order: "What lives where", "The status flow (fixed)", "The section files", "Hard rules". Inside the
moved text nothing is reworded: the cross-references between sections (for example **CI and merging** in "Definition
of done", **Asking the maintainer** in "Findings and fix rounds", **A rebase conflict** in **CI and merging** in
"Parallel work", "below" in the status table) keep their words, and the index of decision 3 resolves them. The
citations in the other skills keep their words too (`... in the `workflow` skill`): the skill's paragraph of decision 4
names the file. The description, line 3, changes from

```
description: The development process of this project under nightmill - the issue board and its status flow, stories versus bugs, specs, the spec gate, worker slots and parallel work, PRs and auto-merge, verification. Load this before touching an issue, a board status, a spec, a worktree slot or a pull request.
```

to

```
description: The development process of this project under nightmill - the issue board and its status flow, stories versus bugs, specs, the spec gate, worker slots and parallel work, PRs and auto-merge, verification. Load this before touching an issue, a board status, a spec, a worktree slot or a pull request, and to answer a question about the process; it names the file that holds each part.
```

so that a session asked only about the process loads the skill and finds the index (criterion 3).

**3. The index: `## The section files` in `SKILL.md`**, inserted after old line 99 (the end of "The status flow
(fixed)"), exactly these lines (22, 19 of them not blank), followed by a blank line:

```
## The section files

The other rules of the process are in nine files beside this one, one `## ` section each, moved word for word
(iteration 111). Read a file with the Read tool before the step that needs it, once per session: at the point a
skill's **Workflow sections** paragraph names, else before the first action its row names under "Read it before". To
answer a question about the process, read the file whose row names the topic, its section or one of its paragraphs,
and answer from it. A rule this text or a section file cites by its bold name is in the file whose row lists that
name; a section a file calls "below" or "above" may be in another file. A section file is read as it is written: where
it writes the plugin folder as a variable, use the plugin folder of the path that names the file.

| File | Section | Its paragraphs | Read it before |
|---|---|---|---|
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/stories-and-bugs.md` | Stories and bugs | "Bugs are not iterations", "A story only partly done", "A story in several pull requests", "Spec first" | taking up an issue, filing a story or a bug, or opening a pull request that does not close its issue |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/picking.md` | Picking an issue | "With a number", "Without a number", "Before the first change", "A resumed run", "The claim", "The check before", "The assignment", "The re-read", "The decision", "The claim comment" | picking, resuming or claiming an issue |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/done.md` | Definition of done | - | calling a story or a bug done, or doing or reporting a manual check |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/verify.md` | Verify before every commit | - | a commit, or running the check, the quick check or the affected check |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/roles.md` | Agent roles and models | "Which model", "Which effort", "When the model cannot be used" | launching a role, or choosing a role's model or effort |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/findings.md` | Findings and fix rounds | "Blocking", "Rounds", "The pairing", "A review that cannot be had", "The pull request", "When the rounds are used up", "With a person", "The fixable case", "The decision case", "The run goes on with the answers" | launching a reviewer, sending a finding back, or writing the `## Review` section of a pull request |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/asking.md` | Asking the maintainer | "The tool and its limits", "One decision, one question", "The form", "The chat option", "Typed answers", "Who can answer", "The numbered form", "No option does what the rules withhold", "The record" | asking the maintainer a question |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/parallel.md` | Parallel work | "A take behind the base", "Room on the machine", "The pause and the limits", "A breach" | running the gate, taking, reporting to or freeing a slot, or starting an agent or a build |
| `${CLAUDE_PLUGIN_ROOT}/skills/workflow/ci.md` | CI and merging | "The merge flags", "The changed paths", "A rebase conflict", "The files", "The abort", "The push", "The scan", "The draft pull request", "The comment", "The label", "The stop", "Watching the checks", "The bound", "Before the watch", "One watch", "Green", "Out of time", "A check fix round", "The hand-over", "Never forced", "The commands" | a rebase on the base branch, or opening, merging or watching a pull request |
```

"Its paragraphs" lists, in file order, the bold names that open a paragraph, a list item or a numbered rule of the file
(the names the skills and the sections cite, and the ones a question may use), written in quotes, never in bold, so
that each name stands in bold in exactly one file. The column "Read it before" gives every session a point for a step
no skill names (an interactive commit, a pull request opened by hand), so a rule that applied before still applies: it
is read before the first such action. A row's names are unique across rows. This section is 3430 bytes; `SKILL.md`
after the change is 137 lines and 13752 bytes.

**4. The Workflow sections paragraph of each citing skill.** Every `SKILL.md` of a skill folder whose `.md` files cite
a name of a section file (Facts: `next`, `fix`, `spec`, `bug`, `story`, `retro`, `triage`, `check`, `control`, `init`)
gets one paragraph, inserted after the old line named below, a blank line before it, as whole lines (no old line is
split). Its first three lines are, in every skill, exactly:

```
**Workflow sections.** The rules this skill cites from the `workflow` skill are in its section files. Read each with
the Read tool once per run, at the point named here and not earlier; a run that never reaches a point does not read
its file, and a run resumed at a later step reads, before that step, each file whose point lies before it:
```

followed by one line per file, in the order of the points, each in exactly this form, on one line:

```
- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/<file>` ("<heading>"): before <point>.
```

`<heading>` is the file's first line without `## `. The items, skill by skill (`<file>`: `<point>`):

| Skill (insert after old line) | Items |
|---|---|
| `next` (25, the end of iteration 110's paragraph on reference files) | `parallel.md`: the first gate call; `picking.md`: step 1; `asking.md`: the run's first question; `stories-and-bugs.md`: the first step of "A story in several pull requests"; `roles.md`: step 3; `verify.md`: step 3; `findings.md`: the first dispute exchange or step 4, whichever comes first; `done.md`: step 4; `ci.md`: step 5 |
| `fix` (24, the end of iteration 110's paragraph) | `parallel.md`: the first gate call; `picking.md`: step 1; `asking.md`: the run's first question; `roles.md`: step 4; `findings.md`: the first dispute exchange or step 5, whichever comes first; `done.md`: step 5; `ci.md`: step 6 |
| `spec` (25, the end of iteration 110's paragraph) | `parallel.md`: the first gate call; `picking.md`: step 1; `asking.md`: the run's first question; `roles.md`: step 3; `findings.md`: the first launch of the spec reviewer; `ci.md`: step 4 |
| `bug` (18, "disagree, the configuration wins.") | `asking.md`: the run's first question; `parallel.md`: the first gate call |
| `story` (18, "disagree, the configuration wins.") | `asking.md`: the run's first question; `parallel.md`: the first gate call |
| `retro` (21, "(decisions 13 to 15).") | `asking.md`: the run's first question; `parallel.md`: the first gate call; `roles.md`: step 6 |
| `triage` (18, the end of the paragraph "Read the configuration first ...") | `parallel.md`: step 2 |
| `check` (9, the injection line) | `parallel.md`: the first gate call |
| `control` (7, the end of its first paragraph) | `parallel.md`: the first gate call |
| `init` (19, the end of the paragraph "The plugin's files are under ...") | `asking.md`: the run's first question |

For example the `fix` paragraph's fourth line is
``- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/roles.md` ("Agent roles and models"): before step 4.``. The items name every
file a skill's files cite (the reference files of iteration 110 included: `next`'s `stories-and-bugs.md` is cited only
by `parts.md`), and `next` also names `verify.md`, which it points to without a section name (line 662). The points are
the first step in which the skill's text cites the file (Facts, "Where each run first needs a section"), or the action
itself where it can come at different steps (the first gate call, the first question, the first dispute exchange). A
question is reached by few runs (the `Tie` dialog, the time budget, the decision dialogs of the review), so a run that
asks none does not read `asking.md`. `fix` and `spec` name neither `stories-and-bugs.md` nor `verify.md`: they cite
neither, and the "Read it before" column of decision 3 covers a commit and an issue taken up. A reference file of
iteration 110 gets no paragraph of its own: it is read inside a run of its core, whose paragraph names every file the
skill's files cite. The paragraphs add 63 lines and 6828 bytes over the ten skills (`next` 1304, `fix` 1060, `spec`
949).

**5. How a run reads a file.** With the Read tool, the whole file, once per run (once per session for a question), at
the point and not earlier, and follows it as if it stood in the workflow skill. A run resumed at a later step (the
resume tables of `/next` and `/spec`) reads, before that step, each file whose point it skipped, so a resume at an open
pull request has `ci.md` and `roles.md` before it watches or launches. A file already read is not read again; two
points that name the same step read their files there in the paragraph's order. Text in a section file that writes the
variable is read as decision 3's paragraph says, as iteration 110's decision 5 does for reference files. A section file
has no frontmatter, no `` !` `` line and no `$ARGUMENTS`: it is never a skill of its own.

**6. Every rule exactly once, proved line by line.** Every old line keeps its text, its indentation and its line break,
and no old line is split; the only changed old line is line 3 of `skills/workflow/SKILL.md` (decision 2); the only new
lines are those of decisions 3 and 4. So for each of the eleven folders `workflow`, `next`, `fix`, `spec`, `bug`,
`story`, `retro`, `triage`, `check`, `control` and `init`, the non-blank lines of all its old `.md` files, counted with
their repetitions, minus the old line 3 and plus the new lines, equal the non-blank lines of its new `.md` files.
`tests/fixtures/workflow-sections/edits-111.txt` holds those 84 lines, one per line as `<skill><TAB>-<TAB><line>` (1) or
`<skill><TAB>+<TAB><line>` (83: `workflow` 20, being the new line 3 and the 19 non-blank lines of decision 3; `next`
12, `fix` 10, `spec` 9, `bug` 5, `story` 5, `retro` 6, `triage`, `check`, `control`, `init` 4 each). A line of the old
text in no new file is a lost rule; one too many is a doubled rule; each old `## ` heading is one line, so it is in
exactly one file. The proof is `tests/test-workflow-sections.sh --moved-from <commit> --edits <file>` (decision 7).

**7. The structure test, `tests/test-workflow-sections.sh [<root>]`, started by the lint.** It holds the nine files of
decision 1 as a fixed list (file, heading) and fails with one line each:

1. a listed file that does not exist, whose first line is not `## <heading>`, or that has a frontmatter, a `` !` ``
   line or `$ARGUMENTS`: `FAIL: skills/workflow/<f>: <what is wrong>`;
2. a file in `skills/workflow/` that is neither `SKILL.md` nor listed:
   `FAIL: skills/workflow/<f> is no section file of decision 1 (iteration 111)`;
3. `SKILL.md`'s `## ` headings outside code fences are not exactly "What lives where", "The status flow (fixed)", "The
   section files", "Hard rules", in this order: `FAIL: skills/workflow/SKILL.md has the headings <list>`;
4. the index (the table under `## The section files`) has not exactly one row per listed file, in the list's order, of
   the form `` | `${CLAUDE_PLUGIN_ROOT}/skills/workflow/<f>` | <heading> | <names or -> | <text> | ``, with the file's
   heading: `FAIL: skills/workflow/SKILL.md: the index <has no row for | names twice | names as "<h>"> skills/workflow/<f>`;
5. a name of a row (each `"..."` of its third cell) that is not, in its file, at the start of a line (after spaces and
   an optional `- ` or `<digits>. `) as `**<name>**` or `**<name>.**`, or that is in two rows:
   `FAIL: the index names "<name>" for skills/workflow/<f>, which does not open a paragraph there` or
   `FAIL: the index names "<name>" in two rows`;
6. a `## ` heading outside a code fence that is in two files of `skills/workflow/`:
   `FAIL: the heading "<h>" is in <k> files of skills/workflow`;
7. a cited name (the citation pattern of Facts, in every `skills/*/*.md` outside `skills/workflow/`) that is neither the
   heading of a workflow file, nor a bold name at the start of a line of `SKILL.md` (as in check 5), nor a name of an
   index row: `FAIL: <file> cites "<name>" of the workflow skill, which is no section or paragraph of it`;
8. a skill folder whose files cite a name of a section file, while its `SKILL.md` has no **Workflow sections**
   paragraph with the three lines of decision 4 (joined) or no item for that file:
   `FAIL: skills/<s> cites "<name>" (skills/workflow/<f>), but skills/<s>/SKILL.md names no item for it`;
9. an item line (form of decision 4) that names a file not in the list, or names it with another heading, or a file in
   two items of one paragraph, or an item outside a `SKILL.md`:
   `FAIL: skills/<s>/<file>: the item for skills/workflow/<f> <what is wrong>`.

Check 7 is criterion 5's "every cited section exists"; checks 1, 2 and 4 that every section file exists and is named by
`SKILL.md`. Then the same checks run on throwaway copies of `<root>` (as `tests/test-rare-paths.sh` does), one break
each, and each must fail with its line: `skills/workflow/done.md` removed (1, 4), a new `skills/workflow/orphan.md` (2),
`## Picking an issue` added to `SKILL.md` (3, 6), the heading of `verify.md` changed (1, 4, 9), "A breach" in
the `parallel.md` row replaced by "A broach" (5), a citation in `skills/fix/SKILL.md` renamed to
`**Watching the clocks** in the `workflow` skill` (7), the `roles.md` item removed from the `spec` paragraph (8), an item
naming `skills/workflow/missing.md` added to the `check` paragraph (9). It prints `WORKFLOW SECTIONS OK` or
`WORKFLOW SECTIONS FAILED` and exits 0 or 1.

`bash tests/test-workflow-sections.sh --moved-from <commit> --edits <file> [<root>]` is the proof of decision 6, the
same algorithm as `tests/test-rare-paths.sh --moved-from` (old lines from `git -C <root> show <commit>:<path>` for every
`.md` file of the folder at `<commit>`), for the eleven folders of decision 6. It prints
`moved: <s>: <n> lines in <k> files` per folder, `FAIL: <s>: lost: <line>` and `FAIL: <s>: added or doubled: <line>`,
and `MOVE OK` or `MOVE FAILED` (exit 0 or 1); a commit not in the clone is a usage error (exit 2). The default run tests
the mode on a temporary git repository (a correct move gives `MOVE OK`, a dropped line `lost:`, a doubled one `added or
doubled:`). The mode is not part of the check, because a later change of these skills makes the old text differ by
design: the implementer runs it once, against the commit the pull request starts from, and its output goes into "How
verified".

**8. The pins move with the text.** A check that requires a text of the workflow skill looks in the file that holds it
after the move; a check that forbids a text looks in every file of `skills/workflow/`; no pin is dropped or weakened.
Lines of 7d0e429:

- `tests/lint.sh`: line 538 `wf=skills/workflow/roles.md`; line 793 `wf=skills/workflow/findings.md` (lines 803, 808
  and 821 use it); line 840 on `skills/workflow/parallel.md`; line 1018 on `skills/workflow/findings.md` (its message
  names that file); line 1108 on `skills/workflow/parallel.md`; line 1990 `sp_need skills/workflow/parallel.md`; lines
  2024 to 2032: `pr_need skills/workflow/SKILL.md` keeps `The PR that closes the issue is open`, `stays here until its
  last one opens` and `docs/decisions/0005`, a new `pr_need skills/workflow/stories-and-bugs.md` takes `except the
  earlier pull requests of a story delivered in several`, and `pr_bullet` and its messages use
  `skills/workflow/stories-and-bugs.md`; lines 2070 and 2071 on `skills/workflow/parallel.md`; line 2095 on
  `skills/workflow/verify.md`. After line 1903 (the start of `tests/test-rare-paths.sh`), under
  `echo "== the workflow rules are read section by section (iteration 111)"`, the new line
  `bash tests/test-workflow-sections.sh "$PWD" || fail=1`.
- `tests/test-limits-docs.sh` line 125: `wf="$root/skills/workflow/parallel.md"` (its messages at 127, 132 and 139 name
  that file).
- `tests/test-extra-round.sh` line 35: `W=skills/workflow/findings.md`.
- `tests/test-config-from-base.sh` lines 54 and 89: the list names `skills/workflow/ci.md` in place of
  `skills/workflow/SKILL.md`; lines 73 and 74 stay.
- `tests/test-checkpoints.sh` line 127: the region is read from `skills/workflow/ci.md`; line 72 stays.
- `tests/test-board-listing.sh` lines 43 and 44: the loop checks `skills/workflow/picking.md` for the workflow skill
  (the `SKILL.md` of the other four).
- `tests/test-claim.sh` line 8: `W=skills/workflow/picking.md`.
- `tests/test-decision-dialogs.sh`: `WA=skills/workflow/asking.md`, `WP=skills/workflow/picking.md`,
  `WF=skills/workflow/findings.md` after line 49; the `need_sec` lines 61, 128, 135, 141, 149, 155, 168 and 172 on
  `$WA`; lines 83 and 84 on `$WP`; lines 91, 136, 144, 165, 169 and the pair of line 182 on `$WF`.
- `tests/test-manual-check-line.sh` line 52 on `skills/workflow/done.md`, line 53 on `skills/workflow/ci.md`; line 110's
  list takes `skills/workflow/*.md` in place of `$W`.
- `tests/test-rebase-conflict.sh` line 9: `W=skills/workflow/ci.md`.
- `tests/test-slot-behind.sh` line 37: `parallel` is the joined text of `skills/workflow/parallel.md`.
- `tests/test-watch-checks.sh` line 26: `W=skills/workflow/ci.md`.
- `tests/test-verdict-lines.sh` line 64: the region is read from `skills/workflow/ci.md`; line 65 stays on `$W`.
- `tests/fixtures/flow/pass.txt`: the second field of its 22 rows (Facts) is `skills/workflow/picking.md`;
  `tests/smoke-flow.sh` lines 474 and 475 break and name `skills/workflow/picking.md`.
- `tests/smoke-check.sh` line 1182: `lint_break shflag skills/workflow/parallel.md ...`.
- `tests/smoke-validate.sh` line 327: the break edits `skills/workflow/roles.md`.
- `tests/check.sh`: after line 311 (`map tests/fixtures/rare-paths/* lint`), `map tests/fixtures/workflow-sections/* lint`.

**9. After iteration 110.** The citations this story names live in the cores and in the reference files that PR #572
creates. The implementer starts from the base branch after #572 has merged (or rebases on it before the move), as
iteration 110 did for #570. The line numbers of the nine skill files of decision 4 and of the tests in decision 8 are
those of 7d0e429; when #572 changes in review before it merges, the implementer measures them again on the merge and
keeps the rules of decisions 4 and 8 (after the same paragraph, the same pin in the file that holds it). If #572 has not
merged when this iteration starts, the implementer stops and says so under Left.

**10. The effect, measured in bytes on the copy** (the workflow text a run holds; `SKILL.md` after is 13752 bytes; the
paragraph of decision 4 counted; before, 84078 bytes):

| Run | Files read | After | Change |
|---|---|---|---|
| `/next`, a story of one pull request, no question | all but `asking.md`, `stories-and-bugs.md` | 78147 | -5931 (-7.1 %) |
| `/next` that reads all nine | all | 88896 | +4818 (+5.7 %) |
| `/fix <n>`, no question | `parallel`, `picking`, `roles`, `findings`, `done`, `ci` | 76279 | -7799 (-9.3 %) |
| `/spec`, no question | `parallel`, `picking`, `roles`, `findings`, `ci` | 75143 | -8935 (-10.6 %) |
| `/story`, `/nightmill:bug` | `asking`, `parallel` | 33605 | -60.0 % |
| `/nightmill:retro` | `asking`, `parallel`, `roles` | 37645 | -55.2 % |
| `/check`, `/control`, `/nightmill:triage` | `parallel` | about 25240 | -70.0 % |
| a question about the process | one file | 14777 to 31669 | -62 % to -82 % |

Beyond these totals, a file read at its point is not in the context of the turns before it: `ci.md` (17798 bytes) is
read at `/next` step 5, after the turns of the tests, the implementer and the review. At the epic's 4.36 bytes per
token, a normal `/next` run holds about 1400 tokens less in each turn after step 5 and about 7000 less in each turn
before step 3. Each loaded `${CLAUDE_PLUGIN_ROOT}` grows to the plugin's absolute path. These are estimates from bytes;
the measure is the token records of iteration 107 (`history.sh --compare` of a period before the release with this
iteration and a period after it: the session's input and cache-read tokens per issue).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The workflow skill keeps the status flow, the hard rules and what lives where, and names a file for each other section | Decisions 1, 2 and 3 |
| 2 | A skill that cites a section names its file, and a run reads it before the step that needs it | Decisions 4 and 5 |
| 3 | A session that only asks about the process still gets the right section | Decision 2 (the description), decision 3 (the index and its paragraph) |
| 4 | Every rule of the workflow skill today is in the skill or in exactly one section file | Decisions 2 and 6 |
| 5 | The lint checks that every cited section exists | Decision 7 (check 7, and checks 1, 2, 4, 8, 9), decision 8 (the lint starts it) |

## Tests

- Criterion 1: `tests/test-workflow-sections.sh` checks 1 and 2 (the nine files, each with its heading, and no other
  file), 3 (`SKILL.md` keeps exactly "What lives where", "The status flow (fixed)", "The section files", "Hard rules")
  and 4 (one index row per file, with its heading); its break cases on copies (a file removed, an orphan, a moved heading
  back in `SKILL.md`, a heading changed). The kept text is unchanged: the proof (criterion 4), and the pins that stay on
  `SKILL.md` (`test-approval.sh`, `test-bug-skill.sh` line 104, `test-resume-stuck.sh` line 26, `test-checkpoints.sh`
  line 72, `test-verdict-lines.sh` line 65, `test-config-from-base.sh` lines 73 and 74, `tests/lint.sh` lines 1392 and
  1535 and the three texts of line 2024).
- Criterion 2: checks 8 (each skill that cites a section file has an item for it) and 9 (each item names a listed file
  with its heading), with their break cases (an item removed from `spec`, an item for a missing file in `check`); check 6
  of `tests/test-rare-paths.sh` (every named path exists). That a run reads the file at its point, and not earlier, is
  shown only by the manual check.
- Criterion 3: check 5 (every name of the index opens a paragraph of its file, and no name is in two rows) and its break
  case. That a session asked about the process loads the skill and reads the right file is shown only by the manual
  check (step 1).
- Criterion 4: `bash tests/test-workflow-sections.sh --moved-from <the commit the pull request starts from> --edits
  tests/fixtures/workflow-sections/edits-111.txt` prints `MOVE OK`, its output in "How verified"; the default run tests
  the mode on a temporary repository (`lost:` and `added or doubled:` caught); check 6 (no heading in two files). Every
  pin of decision 8 finds its text in its new file.
- Criterion 5: the lint starts `tests/test-workflow-sections.sh` (decision 8); check 7 fails on a cited name that is no
  section or paragraph (break case: `**Watching the clocks**` in `skills/fix/SKILL.md`); `bash tests/check.sh` is green.

**The manual check** (`verification.manualCheckText`), after the tests are green, in a scratch project on a board of
its own, with `claude --plugin-dir <this checkout>`. After each run, look in the session's transcript
(`~/.claude/projects/<project>/<session>.jsonl`) for the Read tool calls whose `file_path` is under
`skills/workflow/`, and their order against the run's step reports:

1. **A question only.** In a new session, ask "When does a pull request get auto-merge, and when is it withheld?": the
   session loads the workflow skill, reads `ci.md` (and no other section file, or one more that its row names), and the
   answer gives the rules of "CI and merging".
2. **`/nightmill:next <n>`** on an Approved story of one pull request with no time budget set: reads of `parallel.md`
   before the first gate call, `picking.md` before the picking line, `roles.md` and `verify.md` before the tester's
   launch, `findings.md` before the code review, `done.md` before the manual check, `ci.md` before the rebase; no read
   of `asking.md` or `stories-and-bugs.md` when no question is asked; each file once; the run takes the steps it took
   before.
3. **`/nightmill:fix <n>`** on a Ready bug, and **`/nightmill:spec <n>`** on a Ready story: the reads of decision 4 in
   their order, `ci.md` only from step 6 (`/fix`) or step 4 (`/spec`) on.
4. **A question.** `/nightmill:story <idea>` in a session with the maintainer: `asking.md` is read before the first
   dialog, `parallel.md` before the gate; no other section file.
5. **A headless step.** `NIGHTMILL_RUN_STARTED=1 claude --plugin-dir <this checkout> -p "/nightmill:spec <n>"
   --permission-mode manual` on a Ready story: the transcript has the Reads of `parallel.md` and `picking.md` with the
   file's text as their result, not a permission refusal, and the step goes on as before.

## Files touched

- `skills/workflow/SKILL.md`: lines 100 to 948 move out; line 3 (decision 2); the section of decision 3. Implementer.
- `skills/workflow/stories-and-bugs.md`, `picking.md`, `done.md`, `verify.md`, `roles.md`, `findings.md`, `asking.md`,
  `parallel.md`, `ci.md` (new): the sections of decision 1, verbatim. Implementer.
- `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/spec/SKILL.md`, `skills/bug/SKILL.md`,
  `skills/story/SKILL.md`, `skills/retro/SKILL.md`, `skills/triage/SKILL.md`, `skills/check/SKILL.md`,
  `skills/control/SKILL.md`, `skills/init/SKILL.md`: the paragraph of decision 4. Implementer.
- `tests/test-workflow-sections.sh` (new): decision 7. Tester.
- `tests/fixtures/workflow-sections/edits-111.txt` (new): the 84 lines of decision 6. Tester.
- `tests/lint.sh`, `tests/check.sh`, `tests/test-limits-docs.sh`, `tests/test-extra-round.sh`,
  `tests/test-config-from-base.sh`, `tests/test-checkpoints.sh`, `tests/test-board-listing.sh`, `tests/test-claim.sh`,
  `tests/test-decision-dialogs.sh`, `tests/test-manual-check-line.sh`, `tests/test-rebase-conflict.sh`,
  `tests/test-slot-behind.sh`, `tests/test-watch-checks.sh`, `tests/test-verdict-lines.sh`, `tests/smoke-flow.sh`,
  `tests/smoke-check.sh`, `tests/smoke-validate.sh`, `tests/fixtures/flow/pass.txt`: the pins of decision 8. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 111 (#538): the workflow skill keeps its configuration, What lives where, the status flow and the hard rules in SKILL.md and moves each other section, word for word, into a file beside it (stories-and-bugs, picking, done, verify, roles, findings, asking, parallel, ci); an index in SKILL.md names each file, its paragraphs and when it is read. Each skill that cites a section names its files in a "Workflow sections" paragraph with the point before which a run reads each. No rule changes. tests/test-workflow-sections.sh checks that every cited section exists and every file is named, and proves the move line by line.
  ```

## Risks

- **Reading too early.** A session may read every file at the start and save nothing. The paragraph says "at the point
  named here and not earlier", and the manual check (steps 2 and 3) shows the order.
- **A rule not read.** A step that needs a file its skill does not name (a commit in `/fix` needs `verify.md`) gets it
  only by the index's "Read it before" column, which a session follows only when it has loaded the workflow skill. The
  skills name every file they cite (checked), and the column names the actions of every file.
- **A run that reads everything costs more.** A `/next` run that reads all nine files holds 4818 bytes more than today
  (the index and the paragraph); one that asks no question and is no story in several pull requests holds less
  (decision 10). The measure of iteration 107 shows the net.
- **A read of the plugin's folder asks for a permission** (iteration 110's risk, now on every run). If an interactive
  run asks or a headless driver step is refused, the manual check (step 5) shows it, and the maintainer decides before
  the merge.
- **Pins of later stories.** A later change of a rule edits a section file; a test that pins `skills/workflow/SKILL.md`
  for a moved text fails until it points at the file, and the structure test fails on a new file until decision 1's
  list names it.

## Size estimate

L: 849 lines move out of `skills/workflow/SKILL.md` into nine new files, which `git diff` counts twice (about 1700
lines); 22 lines of the index and one changed line; 63 lines of paragraphs in ten skills; about 280 lines of
`tests/test-workflow-sections.sh`, 84 of the fixture, about 60 across the lint, `tests/check.sh`, the fourteen tests and
the flow fixture, and one in the changelog: about 2200 changed lines in one pull request. The move is one change, proved
by decision 6; a split would leave citations pointing at sections that are in neither place the structure test expects.

## Not done

- **No rule changes.** No sentence of the workflow skill is reworded except the description; no step, status, stop or
  order changes; the citations in the skills keep their words.
- **No section is split further.** "When the rounds are used up" (in `findings.md`), "A rebase conflict" and "Watching
  the checks" (in `ci.md`) stay inside their section's file, though most runs need only part of it.
- **The preamble stays in `SKILL.md`**, with the injection, as does "The configuration".
- **No reference file of iteration 110 gets a paragraph of its own**; its core's paragraph covers it (decision 4).
- **`/status` and `/models`** cite no section and do not change. No agent file, hook or script changes.
- **No eval case** is added for which files a run reads; the manual check shows it.
- **`.claude/CLAUDE.md`** ("Layout") and the README are not changed: a path under `.claude/` keeps the pull request from
  auto-merging, and the README describes the workflow skill by what it does.

## Left

- **The scope beyond `next`, `fix` and `spec`.** The agent notes name `next`, `fix` and `spec`; criterion 2 says "a
  skill that cites a section", and `bug`, `story`, `retro`, `triage`, `check`, `control` and `init` cite sections too, so
  decision 4 gives them a paragraph and check 7 covers them. The maintainer may limit it to the three at approval (then
  those seven would cite sections whose file they do not name).
- **`/check` and `/control` read `parallel.md` (11049 bytes)** for their gate, which their own text already handles;
  whether they loaded the whole workflow skill before is not measured here. The maintainer may accept the citation as a
  pointer only.
- **"Review" is no section** (Facts): the story's Context counts the fenced `## Review` line as one.
- **The commit of decision 6** is the one the pull request starts from, after #572 has merged; it is known only then.
