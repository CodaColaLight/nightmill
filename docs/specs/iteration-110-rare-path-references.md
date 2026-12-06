# Iteration 110: /next, /fix and /spec keep the steps of their rare paths in reference files and read one only when the run takes that path

Status: delivered in iteration 110 (PR #572)

Story #537 of epic #533 (reducing the tokens spent), after #534 (iteration 107, the token records), #535 (iteration
108, the session's model) and #536 (iteration 109, the quiet check). A run of `/next` loads its whole skill, 1316 lines
and 120783 bytes, and reads it again on every turn, although most runs never resume, never make a story in several
pull requests and never get an extra review round; `/fix` loads batch mode and the fast lane for a single bug. After
this iteration each of the three skills is a core, `SKILL.md`, with the steps every run takes, and one reference file
per rare path beside it (decision 1): eight files, each a whole `##` section moved verbatim (decision 2). The core
names each file in a fixed **Rare path:** sentence at the point where its path begins, with the condition that
triggers it (decisions 3 and 4), and says once how a reference file is read (decision 5). One rule that the core and a
rare path both need, the pattern of a checkpoint subject, moves into the core (decision 6). Every other line keeps its
text, so a line-by-line proof shows that no rule is lost or doubled (decision 7). The pins of the lint and the tests
move with the text, and the checks that cover every skill file widen to the reference files (decision 8); a new test
checks the structure (decision 9). This iteration applies on top of iteration 109 (PR #570): the implementer works on
the base branch after #570 has merged, or rebases on it, and every line that #570 changed moves unchanged (decision
10). Files that change: `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/spec/SKILL.md`, eight new files under
`skills/next/`, `skills/fix/` and `skills/spec/`, `tests/test-rare-paths.sh` (new),
`tests/fixtures/rare-paths/edits-110.txt` (new), `tests/lint.sh`, fifteen `tests/test-*.sh` files (listed under Files
touched) and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The eight statuses and who sets them do not change: every line that sets, reads or refuses a
status moves verbatim or stays where it is, and no decision record changes. No config key is added, renamed or
removed: the triggers read keys that exist (`review.fastLane`, the argument `all`, the board status). No script
changes, so the slot marker format stays the same.

**Invariants.** **Generic** holds: nothing names a project. **Fixed flow** holds (above). **Bash only** holds: no
script changes, the new test is bash, and no PowerShell file is added. **Config-driven** holds: the triggers are the
configuration's keys and the run's own state; nothing project-specific is written into a skill. **Compatible** holds:
the reference files ship in the same plugin version as the cores that name them, and a project reads nothing new.

**The manual check applies.** `skills/next`, `skills/fix` and `skills/spec` change (`verification.manualCheckPaths`
holds `skills`). Its steps are at the end of Tests: runs that take no rare path, and runs that take one.

**Shells and smoke steps.** No script and no smoke file changes. `tests/test-rare-paths.sh` (new) and the changed
`tests/test-*.sh` files run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS
and in Git Bash on Windows weekly and on a release PR. The new test uses no associative array, no `mapfile` or
`readarray` and no `${x,,}` or `${x^^}` (bash 3.2 has none of them), and compares line lists with `LC_ALL=C sort` and
`comm`. The temporary git repository of its default run commits with an identity of its own
(`git -c user.name=test -c user.email=test@example.invalid commit ...`), so it runs on a machine without a git identity.

## Facts this rests on

Read and run on `spec/110-rare-path-references` at 54e5501 (equal to `main`) on 2026-12-06, on macOS, with Claude
Code 2.1.337. Iteration 109 (PR #570, branch `feat/109-quiet-check`) is open; iteration 108 (PR #568) is merged.

- **The sections and their sizes** (`awk` over the `## ` headings; a section runs from its heading to the line before
  the next one). `skills/next/SKILL.md`: 1316 lines (the last has no newline, so `wc -l` prints 1315), 120783 bytes,
  20064 words; "Resuming a story" lines 435 to 543 (109 lines, 12554 bytes), "A story in several pull requests" 544 to
  609 (66 lines, 5808 bytes), "The extra review round" 1279 to 1308 (30 lines, 2593 bytes), "Hard rules" 1309 to 1316.
  `skills/fix/SKILL.md`: 1139 lines, 97606 bytes, 16388 words; "The fast lane" 459 to 573 (115 lines, 10161 bytes),
  "The extra review round" 921 to 950 (30 lines, 2762 bytes), "Batch mode: `/fix all`" 951 to 1134 (184 lines, 17632
  bytes), "Hard rules" 1135 to 1139. `skills/spec/SKILL.md`: 616 lines, 55412 bytes, 9206 words; "Resuming a story" 168
  to 242 (75 lines, 7285 bytes), "The extra review round" 452 to 499 (48 lines, 4258 bytes). `skills/workflow/SKILL.md`,
  which every run of the three loads too, is 83982 bytes. The epic's "about 47 thousand tokens" for `/next` is these
  204765 bytes (next and workflow), about 4.36 bytes per token.
- **Iteration 109 changes lines in place.** `git diff main origin/feat/109-quiet-check` changes seven lines of
  `skills/next/SKILL.md` (217, 290, 664, 754, 855, 1107 and 1235; none is in a section that moves) and six of `skills/fix/SKILL.md` (327, 411, 500, 502, 745, 879), and adds or removes no line in either file,
  so every line number here holds on that branch too. Lines 500 and 502 of `skills/fix/SKILL.md` ("The fast lane", rule
  3) move to `skills/fix/fast-lane.md` and carry ` --quiet` there. #570 adds to `tests/lint.sh` (its lines 2052 to
  2061) a loop over `skills/check/SKILL.md skills/next/SKILL.md skills/fix/SKILL.md` that fails on a
  `--run-check --slot <n>` without ` --quiet`; after the move that loop no longer sees fast-lane.md.
- **How a skill is loaded, and what it can name.** A skill is the folder `skills/<name>/` with `SKILL.md`; nothing in
  nightmill's skill folders holds another file today. The Claude Code binary (2.1.337) prepends
  `Base directory for this skill: ` and the folder to a skill's text, substitutes `${CLAUDE_SKILL_DIR}`, and passes the
  plugin's path and the skill's folder to the substitution of a plugin skill's text (`pluginPath`, `skillDir` in the
  strings of the binary). The skills already rely on `${CLAUDE_PLUGIN_ROOT}` being filled in: every script call is
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh"` (for example `skills/next/SKILL.md` lines 23, 37, 164), and line 717
  says the report command is given "with the absolute path of the script, as `${CLAUDE_PLUGIN_ROOT}` expands in the
  session". A file the session reads with the Read tool is a plain file: nothing in it is filled in (not run here; it
  is how a file read works). The moved text names the variable six times: `next/parts.md` once, `fix/fast-lane.md`
  twice, `fix/batch.md` once, `spec/resume.md` once, `spec/extra-round.md` once. None of the moved sections holds
  `$ARGUMENTS`, a `` !` `` line or the word `nightmill.json`.
- **The plugin validates with extra files.** On a copy with the eight sections cut into files beside `SKILL.md`,
  `claude plugin validate . --strict` passed ("Validation passed").
- **The check runs the tests of a changed reference file.** `tests/check.sh` maps `skills/fix/*` (line 281),
  `skills/next/*` (283) and `skills/spec/*` (285) to their tests, and `skills/*` (278) to more; a pattern on the whole
  path, so a new file in those folders selects the same steps. A helper under `tests/` whose name does not start
  `test-` or `smoke-` (like `tests/fake-gh.sh`) needs no step (`tests/lint.sh` lines 1331 to 1342).
- **What pins the wording, measured.** On a throwaway copy with the eight sections cut out exactly as decisions 2 to 6
  say, `tests/lint.sh` and every test that reads the three skills were run. These fail, and only these (each pinned
  text was then found, by the same joined search, in the file named):
  - `tests/lint.sh` lines 963 to 966 (`fx`, the tester items): `-m "Tester files for #<issue>: <title>"` is in
    `fix/batch.md`. Lines 1848 to 1852 (the `/fix all` items, all eight): `fix/batch.md`. Lines 1991 to 1996
    (`pr_need skills/next/SKILL.md`): `Iteration <N>, part <k> of <m>:`, `must not close it, but` and the
    closed-too-early line are in `next/parts.md`, `Resuming #<n> at part` in `next/resume.md`; the other seven stay in
    the core. Lines 1875 and 1881 start `tests/test-extra-round.sh` and `tests/test-fast-lane.sh` (below).
  - `tests/test-extra-round.sh` lines 46 and 48 (`$S`): `spec/extra-round.md`; line 49 (`$N`) and 50 (`$F`):
    `gh pr edit <pr> --body-file` is in `next/extra-round.md` and `fix/extra-round.md`, `fix-round-<k>` stays in the
    cores.
  - `tests/test-fast-lane.sh` lines 81 to 84: the first eight texts are in `fix/fast-lane.md`; the two table rows
    (`` `fixer` | `fast-fix` | `` and `` `session` | `lane-left` | ``) stay in the core's "Reporting the steps".
  - `tests/test-checkpoints.sh` lines 162 to 164 (`next=`, line 68): `next/resume.md`; line 165 (the subject pattern)
    stays in the core by decision 6.
  - `tests/test-claim.sh` line 69 (`spick`, the region up to `## Resuming a story`) and 70 (`sresume`, the region
    `## Resuming a story` to `## The spec writer`): the region moves; lines 74 (`fstart`) and 75 (`fall`, the region
    `## Batch mode` to `## Hard rules`) are in `fix/batch.md`. Twelve assertions fail (lines 97, 102 to 104, 121, 122,
    128, 129, 133 and the two `resume order` lines).
  - `tests/test-decision-dialogs.sh` line 146 (`Decided by the maintainer:` in `$S $N $F`): the three
    `extra-round.md`; line 164 (`proposes no extra round`, `$F`): `fix/batch.md`.
  - `tests/test-guard-rules.sh` line 267 (`no fenced command found`): the loop at line 240 reads `skills/*/SKILL.md`,
    and the only fenced commands it tries are in "A story in several pull requests" (the scan's here-document); line
    271 names `skills/next/SKILL.md` in its message for that command.
  - `tests/test-next-status-line.sh` line 107 and `tests/test-rebase-conflict.sh` line 129: row N1 (found by
    `'| N1 |'` in `$N`, lines 21 and 84) is in `next/resume.md`.
  - `tests/test-resume-stuck.sh` lines 28 (`<git.specPrefix><N>-*`) and 30 to 32 (`closingIssuesReferences`,
    `--status --porcelain`, `slot --abandon <s>`): `spec/resume.md` and `next/resume.md`; `Spec for #<issue>.`,
    `<git.featurePrefix><N>-<slug>` and the `resumed` row stay in the cores.
  - `tests/test-verdict-lines.sh` line 100 (`#<n> Verdict: ...`, `$F`): `fix/batch.md`; lines 122 and 123 (row N1,
    region at line 62): `next/resume.md`.

  Everything else passed, among them `tests/fixtures/flow/pass.txt` (every fragment it pins in the three skills stays
  in a core), `test-approval`, `test-watch-checks`, `test-script-modes`, `test-story-invocable`, `test-limits-docs`,
  `test-spec-template`, `test-slot-behind`, `test-manual-check-line`, `test-config-from-base`,
  `test-skill-config-fallback`, `test-unattended-docs`, `test-fix-pick`, `test-board-listing`, `test-docs-low-gaps`,
  `test-skills-low-gaps` and `test-spec-size-limit`. `test-slot-killed-take.sh` (started by the lint) fails in this
  sandbox on the unchanged checkout too (`waitfor: slot 1 did not show the step 'taking'`): a process test, not a pin.
- **Checks that cover every skill file by a glob or a list**, and so would stop seeing the moved text:
  `tests/lint.sh` line 655 (the slot git commands of `next`, `fix`, `spec` and `agents/tester.md` each have a run
  permission rule), 672 (every script call has the one form), 1105 (no skill names `room.sh` or `roomMin`), 1649 (no
  PowerShell form of a script), 1659 (no unfiltered comments read), #570's loop (above);
  `tests/test-guard-rules.sh` lines 161, 216, 226, 240, 272 and 300; `tests/test-approval.sh` 90;
  `tests/test-watch-checks.sh` 51, 73 and 84; `tests/test-script-modes.sh` 28; `tests/test-story-invocable.sh` 22;
  `tests/test-limits-docs.sh` 153; `tests/test-decision-dialogs.sh` 94. The frontmatter and injection checks
  (`tests/lint.sh` lines 278 to 283 and 697 to 713, `tests/test-unattended-docs.sh` 51 to 53,
  `tests/test-skill-config-fallback.sh`) are about `SKILL.md` alone.
- **Who names the moved sections from outside.** `skills/workflow/SKILL.md` line 173 ("tables of where each skill
  resumes are in "Resuming a story" of `/spec` and of `/next`") and line 818 (the scan of "A story in several pull
  requests" in `/next`); `skills/spec/SKILL.md` line 186 ("the three lines of `/next` ("The slot" in its "Resuming a
  story")", which are the table under "A run that is visibly at work is never joined", `skills/next/SKILL.md` lines 457
  to 463). No agent file, README line, script, eval case or decision record names these sections; older specs name them
  with line numbers of their own time and are not changed. `evals/` (three cases) reads no skill file.
- **What the core needs from a rare path.** "The criteria line" of `/next` (line 959) derives the line, on every run,
  from "the pattern of "The checkpoint resume", step 2", which is in "Resuming a story" (line 512). No other rule of a
  core reads a rule of a moved section to do its own steps: the remaining references (for example step 5's "with the
  verdicts "The checkpoint resume" rebuilds", line 198, or step 6's lines of "Resuming a story", lines 236 and 237)
  apply only in a run that takes the path.
- **The headless driver** runs a step as `claude -p "<prompt>" --permission-mode manual` (`scripts/drive.sh` line
  738). Whether a Read of a file in the plugin's folder asks for a permission there was not run here (Risks).

## Decisions

**1. The rare paths and their files.** Eight reference files, one per rare path, each in the folder of its skill:

| File | Heading (its first line, unchanged) | Old lines | Lines | Bytes |
|---|---|---|---|---|
| `skills/next/resume.md` | `## Resuming a story` | 435 to 543 | 109 | 12552 |
| `skills/next/parts.md` | `## A story in several pull requests` | 544 to 609 | 66 | 5808 |
| `skills/next/extra-round.md` | `## The extra review round` | 1279 to 1308 | 30 | 2593 |
| `skills/fix/fast-lane.md` | `## The fast lane` | 459 to 573 | 115 | 10161 |
| `skills/fix/extra-round.md` | `## The extra review round` | 921 to 950 | 30 | 2762 |
| `skills/fix/batch.md` | ``## Batch mode: `/fix all` `` | 951 to 1134 | 184 | 17632 |
| `skills/spec/resume.md` | `## Resuming a story` | 168 to 242 | 77 | 7425 |
| `skills/spec/extra-round.md` | `## The extra review round` | 452 to 499 | 48 | 4258 |

The sizes are those of the files as decisions 2 to 6 make them (measured on a copy; `next/resume.md` is 2 bytes
shorter for decision 6, `spec/resume.md` 2 lines longer for decision 4's pointer). `/fix`'s extra review round is a
reference file too, although the agent notes name only batch mode and the fast lane for `/fix`: criterion 1 asks for a
file for each rare path, the Context names the extra review round as one, and `/fix`'s section is the same kind as the
other two. Every other section stays in its core: the steps, "Reporting the steps", the roles, "The checkpoints", "The
criteria line", "The verdict", "The tester's files", the reviews, the checks of the spec pull request, "Freeing the
slot" and "Hard rules".

**2. Whole sections move, verbatim; text inside a core step stays.** A file holds exactly the lines of its section,
from its heading to the line before the next heading, byte for byte (the trailing blank line included), apart from the
edits of decisions 4 and 6. Sentences of a rare path that sit inside a step every run reads stay in the core, unchanged:
for example `/next` step 1's lines on a closed issue and the resume (62 to 66, 149 to 155), step 6's lines that
"Resuming a story" writes (236, 237), step 9's sentences on row N1; `/fix` step 6's lane line and "How verified in the
fast lane" (131 to 154), its batch-mode clauses (lines 9, 27 to 29, 51) and the lane and batch rows of "Reporting the
steps" and "The verdict"; `/spec` step 6's lines on resumed runs (153 to 156). They are short, and moving them would
split steps that every run follows.

**3. How a core names a file.** By its path with the plugin folder as the variable, as every script call does:
`` `${CLAUDE_PLUGIN_ROOT}/skills/<skill>/<file>` ``, which the loader fills in, so the session sees an absolute path it
can read. Never a relative path, never `${CLAUDE_SKILL_DIR}` (the skills use one form for the plugin folder). A
reference file has no frontmatter, no `` !` `` line and no `$ARGUMENTS`: it is never a skill of its own and nothing in it
is filled in.

**4. The Rare path sentences: their form, their condition, their place.** Each sentence has, in the text with line
breaks made spaces, exactly this form:

```
**Rare path:** <condition>, read `${CLAUDE_PLUGIN_ROOT}/skills/<skill>/<file>` ("<heading>") before <point>; a run that does not take that path does not read it.
```

`<heading>` is the file's first line without `## `; `<point>` is the first step of the path or a named point before it.
The session reads the whole file with the Read tool at that point, once per run, and follows it as if it stood there; a
run whose condition never holds never reads it. These nine sentences are inserted, each as whole lines after the old
line named (no old line is split), with the text and line breaks given here (`/next`'s parts file has two triggers):

- `skills/next/SKILL.md`, after line 71 (the end of the bullet of a named issue's statuses, before the board listing):

  ```
    **Rare path:** when the issue named by number is closed (`gh issue view <n> --json state --jq .state` prints
    `CLOSED`) or its status is Done, read `${CLAUDE_PLUGIN_ROOT}/skills/next/parts.md` ("A story in several pull
    requests") before the check for an issue closed too early; a run that does not take that path does not read it.
  ```

  The state read is the one "Closed too early" makes today for every issue named by number; an open issue not at Done
  can be neither closed too early nor the Done exception, so for it the check is the read alone. The session runs that
  read once: the sentence names it because the condition needs its answer before the file is read, and old line 598 of
  `parts.md` ("read the issue's state") is then that same read, already made, not a second one; line 598 keeps its
  text (decision 7). The exact residual: a closed or Done issue named by number whose story is one pull request also
  reads `parts.md`. Whether the story is split shows only in the second read of "Closed too early" (the merged part
  pull requests), which is in `parts.md`; so the check, the first step of that path, is what the run takes, as the old
  text runs it first for every issue named by number (line 62). Such a run implements nothing: it ends at the Done line
  or as "any other closed issue", as today. Every run on an open issue not at Done, and every run from the board,
  reads `parts.md` only at the trigger of step 2.1.
- after line 151 (the bullet "At In progress or Review ..."):

  ```
    **Rare path:** when the story is at In progress or Review, or the check for an issue closed too early sends it to a
    row of "Resuming a story", read `${CLAUDE_PLUGIN_ROOT}/skills/next/resume.md` ("Resuming a story") before the first
    step of that path; a run that does not take that path does not read it.
  ```
- after line 168 (the end of step 2.1, after the `parts.sh` stop line):

  ```
     **Rare path:** when that command prints `parts <m>` with `<m>` from 2 to 9, read
     `${CLAUDE_PLUGIN_ROOT}/skills/next/parts.md` ("A story in several pull requests") before the part line; a run that
     does not take that path does not read it.
  ```
- after line 1275 (the end of step 5 of "The code review"):

  ```
     **Rare path:** when the maintainer answers `extra round` to the proposal of the final message in the same session
     (typed, or the `Extra round` option), or chooses a resolution in every `Finding <i>` dialog of the decision case,
     read `${CLAUDE_PLUGIN_ROOT}/skills/next/extra-round.md` ("The extra review round") before the first step of that
     path; a run that does not take that path does not read it.
  ```
- `skills/fix/SKILL.md`, after line 29 (the end of the paragraph on the pause and the limits), a blank line and then:

  ```
  **Rare path:** when this run's argument is `all`, read `${CLAUDE_PLUGIN_ROOT}/skills/fix/batch.md` ("Batch mode:
  `/fix all`") before step 1; a run that does not take that path does not read it.
  ```

  It says "this run's argument" and not `$ARGUMENTS`, which the loader would replace by the argument.
- after line 45 (the end of step 2):

  ```
     **Rare path:** when the base-branch configuration has the key `review.fastLane` (any value), read
     `${CLAUDE_PLUGIN_ROOT}/skills/fix/fast-lane.md` ("The fast lane") before the lane line; a run that does not take
     that path does not read it.
  ```

  The key's presence is the trigger, because rule 1 of the fast lane ("`"fastLane": {}` ... is a set key", "a value
  that is not an array of strings means the long way") decides for every set value; with the key absent, `/fix` runs
  as today and step 6 already says that the pull request has no `Lane:` line.
- after line 917 (the end of step 5 of "The code review"):

  ```
     **Rare path:** with one bug, when the maintainer answers `extra round` to the proposal of the final message in the
     same session (typed, or the `Extra round` option), or chooses a resolution in every `Finding <i>` dialog of the
     decision case, read `${CLAUDE_PLUGIN_ROOT}/skills/fix/extra-round.md` ("The extra review round") before the first
     step of that path; a run that does not take that path does not read it.
  ```
- `skills/spec/SKILL.md`, after line 91 (the bullet "At Spec or Spec review ..."):

  ```
    **Rare path:** when the story named by number is at Spec or Spec review, read
    `${CLAUDE_PLUGIN_ROOT}/skills/spec/resume.md` ("Resuming a story") before the first step of that path; a run that
    does not take that path does not read it.
  ```
- after line 160 (the end of the sentence that runs "The extra review round" in step 6):

  ```
     **Rare path:** when the maintainer answers `extra round` to the proposal of step 6 in the same session (typed, or
     the `Extra round` option), or chooses a resolution in every `Finding <i>` dialog of the decision case, read
     `${CLAUDE_PLUGIN_ROOT}/skills/spec/extra-round.md` ("The extra review round") before the first step of that path; a
     run that does not take that path does not read it.
  ```

The conditions are the ones the old text already uses to enter each path (`/next` lines 62 to 66 and 149 to 151, 164
to 167, 1269 to 1271 and 1281 to 1284; `/fix` lines 9, 44 and 45, 923 to 926; `/spec` lines 71, 90, 157 to 160 and 454
to 456), so no run takes a path it did not take before. A run that takes two paths reads both files: a resumed story in
several pull requests reads `next/resume.md` at step 1 and `next/parts.md` at step 2.1, which the resume runs first
(line 149); `/fix all` with `review.fastLane` reads `batch.md` and `fast-lane.md`, each once per run.

`skills/spec/resume.md` gets one pointer after its old line 195 (the end of the bullet "The slot"), so a `/spec` run
finds the three lines of `/next` it names (line 186), now in another file:

```
  The three lines of `/next` are in `${CLAUDE_PLUGIN_ROOT}/skills/next/resume.md`, under "A run that is visibly at
  work is never joined".
```

**5. The paragraph that says how reference files are read**, inserted in each of the three cores as a paragraph of
its own after the paragraph that ends "this skill is the step list." (`/next` line 20, `/spec` line 20) or "The process
rules are in the `workflow` skill of this plugin." (`/fix` line 19), with a blank line before it:

```
The steps of rare paths are in reference files beside this one: each is named by a **Rare path:** sentence where its
path begins, and a run reads it only when it takes that path. A section this text calls "below" or "above" may be in
one of them. A reference file is read as it is written: where it writes the plugin folder as a variable, use the
plugin folder of the path that names the file.
```

It does not write the variable itself, which the loader would fill in. The words "below" and "above" of the old text
stay as they are (decision 7), and this paragraph says how to read them.

**6. A rule that the core and a rare path both need lives in the core; a rule shared by two reference files lives in
the file of its section.** The one rule of the first kind is the pattern of a checkpoint subject: "The criteria line"
derives the line on every run with it, and "The checkpoint resume" (in `next/resume.md`) rebuilds the verdicts with it.
It moves into "The criteria line", and the resume names it there. Three old lines change, and only these:

| Old line | Old text | New text |
|---|---|---|
| 512 (to `next/resume.md`) | ``   `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: ` records criterion `<k>` as met or not met,`` | ``   the pattern of "The criteria line" ("How it is derived", in SKILL.md) records criterion `<k>` as met or not met,`` |
| 959 (core) | ``matches the pattern of "The checkpoint resume", step 2, records criterion `<k>` as met or not met, and a later subject`` | ``matches `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: ` records criterion `<k>` as met or not met, and a later subject`` |
| 960 (core) | ``of the same `<k>` replaces an earlier one, as there. A criterion of the run with no matching subject is not met: a`` | ``of the same `<k>` replaces an earlier one. A criterion of the run with no matching subject is not met: a`` |

(Line 512 keeps its three leading spaces; line 511 ends "each subject matching", so it reads "each subject matching
the pattern of "The criteria line" ...".) One exception, stated: the clause that a later subject of the same `<k>`
replaces an earlier one stands today both in old line 513 (resume step 2) and in old line 960 (the criteria line),
and it keeps both after the move, in `next/resume.md` and in the core. Old line 513 also holds "These are the earlier
run's results per criterion. A", so the clause leaves it only if that line is reworded too, which decision 7 forbids;
the move does not add the second copy (the old text has it), the core holds the rule for every run as criterion 4
asks, and the proof of decision 7 counts line 513 once, in one file. Rules of the second kind stay where they are and
are named by their heading, as today: the part title and the part this run makes ("A story in several pull requests") are read by "The
implementation pull requests" of "Resuming a story", and rows N1 and N2a ("Resuming a story") by "Closed too early" of
the parts file; the run that needs both has read both by decision 4. No reference file is named by two cores: each
belongs to its own skill, and a reference file may name another skill's file only as a pointer to text (the one of
decision 4), never in a **Rare path:** sentence.

**7. No other line changes, and the move is proved line by line.** Every old line other than the three of decision 6
keeps its text, its indentation and its line break, and no old line is split; the only new lines are those of
decisions 4 and 5 and the three new texts of decision 6. So, for each skill, the non-blank lines of the old `SKILL.md`,
counted with their repetitions, minus the three old texts and plus the 46 new lines (`/next` 17 plus the 3 new texts,
`/fix` 13, `/spec` 13), equal the non-blank lines of its new files together. Blank lines are not counted (a moved
section may begin or end with one). `tests/fixtures/rare-paths/edits-110.txt` holds those 49 lines, one per line as
`<skill><TAB>-<TAB><old line>` or `<skill><TAB>+<TAB><new line>`, and `tests/test-rare-paths.sh --moved-from <commit>`
(decision 9) checks the equation against the old text in git. A line of the old text that is in no new file is a lost
rule; one that is in two places, or twice, is a doubled one; the proof finds both. It also covers the headings: each
old `## ` heading is one line, so it is in exactly one new file. The same equation shows that #570's lines are carried
unchanged (decision 10).

**8. The pins move with the text; the checks of every skill file widen to the reference files.** A check that requires
a text of a skill looks in the file that holds the text after the move. A check that forbids a text, or requires a form
of every command, in every skill file runs on every Markdown file of the skill folders (`skills/*/*.md`, or the list
with the reference files added). The frontmatter and injection checks stay on `SKILL.md` alone. The changes, file by
file (lines of 54e5501; #570's loop by its lines on its branch):

- `tests/lint.sh`: lines 963 to 966, the item `-m "Tester files for #<issue>: <title>"` checked in
  `skills/fix/batch.md` (the other six items stay on `$fx`); lines 1848 to 1852, the eight `/fix all` items checked in
  `skills/fix/batch.md`; lines 1991 to 1996, `pr_need skills/next/SKILL.md` keeps `parts.sh" --spec`,
  `<git.featurePrefix><N>-p<k>-`, `Part of #<issue>`, `parts.sh" --scan`, `the status stays In progress: read it back`,
  `Closes #<issue>` and `N2a`, a `pr_need skills/next/parts.md` takes `Iteration <N>, part <k> of <m>:`,
  `must not close it, but` and the closed-too-early line, and a `pr_need skills/next/resume.md` takes
  `Resuming #<n> at part`; line 655, the list adds the eight reference files; line 672 and line 1649, `skills/*/*.md`;
  line 1105, the list adds the reference files of its skills; line 1659, the list adds the eight reference files,
  and the require of lines 1662 to 1665 (a `gh issue view ... --json` read step) is wrapped in
  `case "$f" in */SKILL.md|skills/next/parts.md|skills/fix/batch.md|skills/spec/resume.md) ... ;; esac`, so it runs on
  the three cores and on the three reference files that hold such a read (old lines 598, 977 and 172), while the forbid
  of lines 1666 to 1668 (no unfiltered comments field) runs on all eleven files; #570's loop (its lines 2054 to 2061)
  keeps "does not name the check in a slot" for the three `SKILL.md` files and checks the ` --quiet` of every
  occurrence in every `.md` file of `skills/check`, `skills/next` and `skills/fix`; a new line after the line that
  starts `tests/test-fast-lane.sh` starts the new test: `bash tests/test-rare-paths.sh "$PWD" || fail=1`, under
  `echo "== rare paths are read only when the run takes them (iteration 110)"`.
- `tests/test-extra-round.sh`: line 46 and 48 on `skills/spec/extra-round.md`; lines 49 and 50 split, so that
  `gh pr edit <pr> --body-file` is checked in `skills/next/extra-round.md` and `skills/fix/extra-round.md` and
  `fix-round-<k>` stays on `$N` and `$F`.
- `tests/test-fast-lane.sh`: lines 81 to 84 split; the first eight texts on `skills/fix/fast-lane.md`, the two table
  rows on `$F`.
- `tests/test-checkpoints.sh`: lines 162 to 164 on the text of `skills/next/resume.md` (joined as line 68 joins `$N`);
  line 165 stays on `$N`.
- `tests/test-claim.sh`: line 69, the region ends at `## The spec writer` (after the move the heading after step 2,
  so the region keeps steps 1 and 2 and the checks of lines 94, 100, 101 and 132 still find their texts); line 70, `sresume` is the
  joined text of `skills/spec/resume.md`; lines 74 and 75, `fstart` is the region of `skills/fix/batch.md` and `fall`
  its joined text.
- `tests/test-decision-dialogs.sh`: line 146 runs on the three `extra-round.md` files; line 164 on
  `skills/fix/batch.md`; line 94, `skills/*/*.md`.
- `tests/test-next-status-line.sh` (row N1, lines 17 to 21) and `tests/test-rebase-conflict.sh` (lines 82 to 84): N1 is
  read from `skills/next/resume.md`.
- `tests/test-resume-stuck.sh`: line 28 splits (`<git.specPrefix><N>-*` on `skills/spec/resume.md`, `Spec for
  #<issue>.` on the core); lines 30 to 32 split (`closingIssuesReferences`, `--status --porcelain` and
  `slot --abandon <s>` on `skills/next/resume.md`, the other two on the core).
- `tests/test-verdict-lines.sh`: line 100 on `skills/fix/batch.md`; line 62, the N1 region of
  `skills/next/resume.md`.
- `tests/test-guard-rules.sh`: lines 161, 216, 226, 240, 272 and 300, `skills/*/*.md`; line 271's message names
  `skills/next/parts.md`.
- `tests/test-approval.sh` line 90, `tests/test-watch-checks.sh` lines 51, 73 and 84, `tests/test-script-modes.sh` line
  28, `tests/test-story-invocable.sh` line 22 and `tests/test-limits-docs.sh` line 153: `skills/*/*.md`.
- `tests/test-limits-docs.sh` line 161 (no skill names `gate.ps1`): it runs on every `.md` file of `skills/$sk`
  (`for g in "$root/skills/$sk"/*.md`), its message naming the file; the require of line 160 (the `gate.sh` call)
  stays on `skills/$sk/SKILL.md`, where the call it finds stays (`/next` and `/spec` line 23, `/fix` line 25; none of
  them moves).

No pin is dropped and none is weakened: each text is checked in exactly the file that holds it.

**9. The structure test, `tests/test-rare-paths.sh [<root>]`, started by the lint.** It knows the eight files of
decision 1 (skill, file, heading) as a fixed list, and fails with one line each:

1. a listed file that does not exist: `FAIL: skills/<s>/<f> does not exist`;
2. a file in a skill folder that is not `SKILL.md` and not listed (an orphan):
   `FAIL: skills/<s>/<f> is no reference file of decision 1 (iteration 110)`;
3. a reference file whose first line is not `## <heading>`, or that has a frontmatter, a `` !` `` line or `$ARGUMENTS`:
   `FAIL: skills/<s>/<f>: <what is wrong>`;
4. a listed file that no **Rare path:** sentence of its own core names in the form of decision 4, with its heading:
   `FAIL: skills/<s>/<f> is named by no **Rare path:** sentence of skills/<s>/SKILL.md`; a sentence whose heading is
   not the file's: `FAIL: skills/<s>/SKILL.md names skills/<s>/<f> as "<h>", but its first line is "<line>"`;
5. a **Rare path:** sentence that names a file of another skill, or a file that does not exist:
   `FAIL: skills/<s>/SKILL.md names skills/<x>/<y> in a **Rare path:** sentence, which is not one of its reference files`;
6. a path `${CLAUDE_PLUGIN_ROOT}/skills/<x>/<y>.md` named in any `skills/*/*.md` that does not exist:
   `FAIL: skills/<s>/<f> names skills/<x>/<y>.md, which does not exist`;
7. a core that names one of its reference files (`<f>` with its folder) outside a **Rare path:** sentence, so that a
   run could be sent to it on another way: `FAIL: skills/<s>/SKILL.md names <f> outside a **Rare path:** sentence`;
8. a `## ` heading that is in more than one file of a skill:
   `FAIL: the heading "<heading>" is in <k> files of skills/<s>`;
9. a core with reference files that lacks the paragraph of decision 5 (its first sentence, joined):
   `FAIL: skills/<s>/SKILL.md lacks the paragraph on reference files`.

Then the same checks run on throwaway copies of `<root>` (as `tests/test-spec-template.sh` does), one break each, and
each must fail with its line: a sentence removed from `skills/next/SKILL.md` (4), a new `skills/fix/orphan.md` (2), the
heading of `skills/spec/extra-round.md` changed (3 and 4), a sentence that names `skills/spec/missing.md` (5 and 6),
the line ``## Batch mode: `/fix all` `` added to `skills/fix/SKILL.md` (8), `parts.md` named in a plain sentence of the `/next`
core (7), a frontmatter on `skills/next/resume.md` (3), and the paragraph of decision 5 removed from the `/spec` core
(9). It prints `RARE PATHS OK` or `RARE PATHS FAILED` and exits 0 or 1.

`bash tests/test-rare-paths.sh --moved-from <commit> --edits <file> [<root>]` is the proof of decision 7: for `next`,
`fix` and `spec`, `git -C <root> show <commit>:skills/<s>/SKILL.md` and the `+`/`-` lines of `<s>` in `<file>`, against
`<root>/skills/<s>/*.md`. It prints `moved: <s>: <n> lines in <k> files` per skill, `FAIL: <s>: lost: <line>` for a line
of the old text (or a `+` line) found in no new file, `FAIL: <s>: added or doubled: <line>` for one too many, and
`MOVE OK` or `MOVE FAILED` (exit 0 or 1); a commit that is not in the clone is a usage error (exit 2). The default run
tests this mode too, on a temporary git repository it makes: a fake skill with three sections, one moved into a file
with a sentence and its edits file, gives `MOVE OK`; with a line dropped, `lost:`; with a line doubled, `added or
doubled:`. The mode is not part of the check against the base commit, because every later change of these skills makes
the old text differ by design: the implementer runs it once, against the commit the pull request starts from, and its
output goes into "How verified".

**10. On top of iteration 109.** The implementer starts from the base branch after PR #570 has merged (or rebases on
it before the move). The lines #570 changed move or stay unchanged like every other line; in particular
`skills/fix/fast-lane.md` carries lines 500 and 502 with `--affected --quiet` and `--quiet`, and the proof of decision
7, run against the merge of #570, shows it. If #570 has not merged when this iteration starts, the implementer stops
and says so under Left: the move is made from the text that carries ` --quiet`.

**11. The effect on a normal run**, measured on a copy made exactly by decisions 2 to 6:

| Skill | Before: lines, bytes | Core after: lines, bytes | Core of before | With the workflow skill (83982 bytes): before, after |
|---|---|---|---|---|
| `/next` | 1316, 120783 | 1129, 101543 | 84.1 % | 204765, 185525 (-9.4 %) |
| `/fix` | 1139, 97606 | 825, 68314 | 70.0 % | 181588, 152296 (-16.1 %) |
| `/spec` | 616, 55412 | 506, 44906 | 81.0 % | 139394, 128888 (-7.5 %) |

At the epic's 4.36 bytes per token that is about 4400 tokens fewer for each turn of a normal `/next` run, 6700 for
`/fix` with one bug and no fast lane, and 2400 for `/spec`; a run that takes a path reads its file once, as a tool
result. These are estimates from bytes; the measure is the token records of iteration 107: `history.sh --compare` of a
period before the release with this iteration and a period after it, the session's input and cache-read tokens per
issue. The core lines are those `wc -l` counts; the after-sizes include the paragraph of decision 5 and the sentences of
decision 4.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Each of the three skills has a core with the steps every run takes and names a reference file for each rare path | Decisions 1, 2, 3 and 4 |
| 2 | A run that does not take a rare path never reads its file | Decision 4 (the condition, "a run that does not take that path does not read it"), decision 9 checks 4, 5 and 7 |
| 3 | A run that takes one reads its file before the first step of that path | Decision 4 (the sentence at the start of the path, `before <point>`), decision 5 |
| 4 | Every rule of the skills today is in the core or in exactly one reference file | Decisions 2, 6 and 7 |
| 5 | The lint checks that each reference file exists and that the core names it | Decisions 8 and 9 |

## Tests

- Criterion 1: `tests/test-rare-paths.sh`, checks 1, 3 and 4: the eight files exist, each begins with its heading, and
  each is named by a sentence of decision 4 in its own core; check 9: each of the three cores has the paragraph of
  decision 5. That the core holds exactly the steps every run takes is decisions 1 and 2, checked by the proof
  (criterion 4).
- Criterion 2: `tests/test-rare-paths.sh`, check 7 (no core names a reference file outside its **Rare path:**
  sentence) and check 5 (no core sends a run to another skill's file). That a run whose condition does not hold does
  not read the file is shown only by the manual check.
- Criterion 3: `tests/test-rare-paths.sh`, check 4 (each sentence has the form of decision 4, with its `before`
  point). That the session reads the file before the path's first step is shown only by the manual check.
- Criterion 4: `bash tests/test-rare-paths.sh --moved-from <the commit the pull request starts from> --edits
  tests/fixtures/rare-paths/edits-110.txt` prints `MOVE OK`, its output in "How verified"; the default run tests the
  mode on a temporary repository (`lost:` and `added or doubled:` caught); check 8 (no heading in two files of a skill).
- Criterion 5: the lint starts `tests/test-rare-paths.sh` (decision 8); its break cases on copies (decision 9) show
  that a missing file, an orphan, a wrong heading and a file named by no sentence each fail. The moved pins of
  decision 8 keep every text that was pinned before checked in its new file, and `bash tests/check.sh` is green.

**The manual check** (`verification.manualCheckText`), after the tests are green, in a scratch project on a board of
its own, with `claude --plugin-dir <this checkout>`. After each run, look in the session's transcript
(`~/.claude/projects/<project>/<session>.jsonl`) for the Read tool calls whose `file_path` ends in one of the eight
files:
1. **No rare path.** `/nightmill:next` on an Approved story of one pull request, run to its pull request: no Read of
   `skills/next/resume.md`, `parts.md` or `extra-round.md`. `/nightmill:fix <n>` on a Ready bug in a project without
   `review.fastLane`: no Read of `skills/fix/batch.md`, `fast-lane.md` or `extra-round.md`. `/nightmill:spec` on a Ready
   story: no Read of `skills/spec/resume.md` or `extra-round.md`. Each run takes the steps it took before.
2. **A resume.** `/nightmill:next <n>` on a story at In progress whose branch holds a checkpoint commit and whose slot
   is stalled: one Read of `skills/next/resume.md`, before the line `Resuming #<n> at criterion ...`, and the run goes
   on at the next criterion as before; no Read of `parts.md` or `extra-round.md`. `/nightmill:spec <n>` on a story at
   Spec review whose spec pull request has merged (row R2): one Read of `skills/spec/resume.md` before the line
   `#<n>: every step of /spec is done; ...`.
3. **Batch mode and the fast lane.** `/nightmill:fix all` with one Ready bug, in a project whose configuration has
   `review.fastLane`: one Read of `skills/fix/batch.md` before the board is listed and one of `skills/fix/fast-lane.md`
   before the lane line; the batch's `--abandon` and the fast lane's `--run-check ... --affected --quiet` run with the
   plugin's absolute path in place of the variable, with no permission prompt that the same run did not have before.
4. The extra review round and a story in several pull requests are staged only if a run reaches them; when none is
   staged, the manual check says so for those two paths, and the static checks are what covers them.
5. **A headless step.** In the same project, a step run as the driver runs it:
   `NIGHTMILL_RUN_STARTED=1 claude --plugin-dir <this checkout> -p "/nightmill:spec <n>" --permission-mode manual` on
   a story at Spec review whose spec pull request has merged (row R2): the transcript has the Read of
   `skills/spec/resume.md` with the file's text as its result, not a permission refusal, and the step prints the line
   of row R2 as an interactive run does.

## Files touched

- `skills/next/SKILL.md`: lines 435 to 609 and 1279 to 1308 move out; the paragraph of decision 5, the four sentences of
  decision 4 and the two lines of decision 6 (959, 960). Implementer.
- `skills/next/resume.md`, `skills/next/parts.md`, `skills/next/extra-round.md` (new): the sections of decision 1,
  `resume.md` with the new line 512 of decision 6. Implementer.
- `skills/fix/SKILL.md`: lines 459 to 573 and 921 to 1134 move out; the paragraph of decision 5 and three sentences of
  decision 4. Implementer.
- `skills/fix/fast-lane.md`, `skills/fix/extra-round.md`, `skills/fix/batch.md` (new): the sections of decision 1, with
  #570's lines 500 and 502. Implementer.
- `skills/spec/SKILL.md`: lines 168 to 242 and 452 to 499 move out; the paragraph of decision 5 and two sentences of
  decision 4. Implementer.
- `skills/spec/resume.md`, `skills/spec/extra-round.md` (new): the sections of decision 1, `resume.md` with the pointer
  of decision 4. Implementer.
- `tests/test-rare-paths.sh` (new): decision 9. Tester.
- `tests/fixtures/rare-paths/edits-110.txt` (new): the 49 lines of decision 7. Tester.
- `tests/lint.sh`, `tests/test-extra-round.sh`, `tests/test-fast-lane.sh`, `tests/test-checkpoints.sh`,
  `tests/test-claim.sh`, `tests/test-decision-dialogs.sh`, `tests/test-next-status-line.sh`,
  `tests/test-rebase-conflict.sh`, `tests/test-resume-stuck.sh`, `tests/test-verdict-lines.sh`,
  `tests/test-guard-rules.sh`, `tests/test-approval.sh`, `tests/test-watch-checks.sh`, `tests/test-script-modes.sh`,
  `tests/test-story-invocable.sh`, `tests/test-limits-docs.sh`: the pins and globs of decision 8. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 110 (#537): /next, /fix and /spec keep the steps of their rare paths in reference files beside SKILL.md (next: resume.md, parts.md, extra-round.md; fix: fast-lane.md, extra-round.md, batch.md; spec: resume.md, extra-round.md), each a whole section moved verbatim; the core names each in a "Rare path:" sentence with the condition that triggers it, and a run reads the file only when it takes that path, before the path's first step. No rule changes. A normal run loads about 19 kB less of /next, 29 kB less of /fix and 10 kB less of /spec. tests/test-rare-paths.sh checks the files and the sentences, and proves the move line by line.
  ```

## Risks

- **A read of the plugin's folder asks for a permission.** The session reads a file under the installed plugin's
  folder, outside the project. If Claude Code asks before that read, an interactive run asks once more than today, and
  a headless driver step (`--permission-mode manual`) is refused and stops in the path. The manual check shows
  whether it asks in an interactive run (step 3) and whether a headless step is refused (step 5); if either happens,
  the maintainer decides before the merge (Left).
- **The variable in a reference file.** A session may run a command of a reference file with the variable written as
  it is. Without the variable set in its shell, the script is not found and the call fails visibly; the paragraph of
  decision 5 says what to use, and the manual check (step 3) watches the commands that carry it.
- **A trigger the session misses.** A run that should take a path but does not read its file would go on without its
  steps. The conditions are the old text's own (decision 4), and the sentence stands where the path begins, so the
  session meets it where it met the section's name before.
- **Reading more, once.** A run that takes a path reads its file as a tool result; that text stays in the context like
  the skill did, so such a run costs about what it costs today, plus the sentences.
- **The pins of a later story.** A later change of a moved rule edits a reference file and its pin moves with it;
  the structure test fails on a new file in a skill folder until decision 1's list in the test names it.
- **Words that point elsewhere.** "below" in a core may now point into a reference file; decision 5 says so. Nothing
  else in the old text is reworded, so a reader finds every rule under the heading it had.

## Size estimate

L: 653 lines move (205 of `/next`, 329 of `/fix`, 123 of `/spec`), which `git diff` counts twice, out of the cores and
into eight new files, about 1306 lines; about 50 lines inserted or edited in the skills (the paragraphs of decision 5, the
sentences and the pointer of decision 4, three lines of decision 6); about 220 lines of `tests/test-rare-paths.sh`, 49
of the fixture, about 70 across the lint and the fifteen tests, and one in the changelog. About 1700 changed lines in
one pull request: the move is one change checked line by line by decision 7, and a split would leave a skill half
moved, with the structure test true for only some files.

## Not done

- **The workflow skill** is not split (the issue's Out of scope; its own story). Loading the workflow's sections only
  when needed is another story of the epic, and so are shared steps written once.
- **No rule changes.** No sentence is reworded except the three lines of decision 6, and no step, line, status, stop or
  order changes; "below" and "above" stay as they are (decision 5).
- **Rare-path sentences inside core steps stay in the core** (decision 2): `/next` step 9's row-N1 sentences, `/fix`
  step 6's lane line and "How verified in the fast lane", the batch clauses and the report rows.
- **The other skills** (`init`, `bug`, `story`, `triage`, `retro` and the rest) are not split.
- **No eval case** is added for which files a run reads; the manual check shows it.
- **`.claude/CLAUDE.md`** ("Layout") is not changed: a path under `.claude/` keeps a pull request from auto-merging. The
  maintainer may add the reference files to the layout there by hand.
- **The README** does not change: it describes the skills by what they do, not by their files.

## Left

- **A permission prompt for the read** (Risks) was not tried: whether Claude Code asks before a session reads a file in
  the installed plugin's folder, and whether a headless driver step is then refused, shows only in the manual check
  (steps 3 and 5). If it asks, the maintainer decides whether the files may stay outside the skill text.
- **`/fix`'s extra review round** is a reference file by decision 1, though the agent notes list only batch mode and the
  fast lane for `/fix`; the maintainer may keep it in the core at approval (then 30 lines and 2762 bytes stay in it, and
  decision 1's list, the sentence after line 917 and the fixture lose it).
- **The commit of decision 7** is the one the pull request starts from, after #570 has merged; it is known only then.
