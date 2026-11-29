# Iteration 79: the slot table of the dashboard shows the story or bug each busy slot works on

Status: delivered in iteration 79 (PR #424)

Story #203, epic #47 (unattended runs). A new option pair of the take, `slot.sh --take <branch> --issue <n> --kind
story|bug`, writes the issue number and its kind into the slot's marker as two new keys, `issue` and `issueKind`;
`/next` passes its story (`--kind story`) and `/fix` its bug (`--kind bug`) at every take. `--report` (and the
refresh of iteration 78) carries the two keys over unchanged. `slot.sh --status --porcelain` gets two fields after the
ten of a busy line, `status.sh --porcelain` two fields after the ten cells of a slot record, and `status.sh --json`
two keys per slot. The dashboard page gets an `Issue` column: `story #203` or `bug #12`, the number a link to the
issue on GitHub built from `github.owner` and `github.repo`; a busy slot without the keys shows `unknown`. Changes
`scripts/slot.sh`, `scripts/lib/json.sh`, `scripts/lib/status.awk`, `scripts/status.sh` (its header),
`scripts/lib/dashboard.awk`, `scripts/panel.sh` (one field-count test), `skills/next/SKILL.md`, `skills/fix/SKILL.md`,
`README.md`, `tests/lint.sh`, `tests/smoke-slot.sh`, `tests/smoke-json.sh`, `tests/smoke-status.sh`,
`tests/smoke-dashboard.sh`, `tests/smoke-panel.sh`, `tests/fixtures/status/` (one new scenario, and the expected
porcelain and JSON files of the existing scenarios a to e and of iteration 78's `f`),
`tests/fixtures/dashboard/run-stall-old-free/` and `CHANGELOG.md`. Nothing else; the full list is under Files touched.

**Never auto-merged.** The change of the slot marker is a story trigger, so `/next` opens the pull request without
`--auto` and the maintainer merges it by hand with `gh pr merge <n> --auto --squash`.

**Only after iteration 78.** `scripts/slot.sh` is in `parallel.hotFiles`, and `parallel.doNotPair` names two tasks
that both change the slot scripts. Story #193 (iteration 78, `docs/specs/iteration-78-slot-heartbeat.md`) is being
implemented and changes `scripts/slot.sh`, `scripts/lib/status.awk`, `scripts/lib/dashboard.awk`, the README and the
`next` and `fix` skills, all files of this iteration. This iteration is implemented only after #193 has merged, and
its branch is rebased on that merge; it is not paired with any other story that changes `scripts/slot.sh`.

## Story trigger and manual check

- **A story trigger: "a change to the slot marker format".** Two keys, `issue` and `issueKind`, are added to the
  marker of a finished take, of a report and of a take's claim (decision 1). Nothing is removed or renamed.
  **Compatible** holds both ways (decision 4): the previous version reads every marker by key and ignores the two
  keys; this version reads a marker without them (from the previous version, a take by hand, a release) as a slot
  whose issue is unknown.
- **The porcelain contract grows; earlier rules are replaced in one part.** A busy line of `slot.sh --status
  --porcelain` gets two fields after its ten (decision 6). That replaces, in these rules, only "a busy line has
  (exactly) ten fields": iteration 23 (`docs/specs/iteration-23-slot-reports.md` line 220, "A busy slot, ten fields",
  and line 383, decision 4, "the busy line has ten fields"), iteration 34 (`docs/specs/iteration-34-slot-claim.md`
  line 347, "The line has ten fields", and line 549, "(ten fields)" in a manual scenario), iteration 57 (`docs/specs/iteration-57-twin-parity.md` line 44, "keeps its ten
  fields per busy line") and iteration 32 (`docs/specs/iteration-32-panel.md` line 325: a line that is neither
  `<n> TAB free` nor ten fields gives "slot.sh printed a line the panel cannot read"). From this iteration a busy line
  has ten fields followed by the two new ones, and the panel accepts ten or more. Stays: fields 1 to 10, their order
  and meaning, the free line `<n> TAB free`, and every other rule of the panel (field 2 `busy`, the two-field free
  line with `<n>` digits, the message for a line it cannot read). Every other rule of those specs is unchanged.
- **The `/status` porcelain and JSON grow; earlier rules are replaced in one part.** `status.sh --porcelain` and
  `--json` get two cells and two keys per slot (decision 7). That replaces, in iteration 31
  (`docs/specs/iteration-31-dashboard.md`), only the cell count of a slot record: line 140, "the ten cells `slot`, ...,
  `Flag` (a free slot: the number, `free` and eight empty fields)", and line 143, "every `slot` line eleven (the kind
  included)"; from this iteration a slot record is those ten cells followed by cells 11 and 12 (issue, kind), so a
  `slot` line has thirteen fields and a free slot the number, `free` and ten empty fields. It replaces, in iteration
  54 (`docs/specs/iteration-54-history-metrics.md` lines 307 to 309), only the free-slot count: a free slot object
  is `"state":"free"` and ten empty strings instead of eight. The two new keys follow iteration 54's rule as it stands
  (strings, `""` when empty; decision 7). And it replaces iteration 31's slot header row of ten columns (line 366) by
  the same row with `<th>Issue</th>` between `Agent` and `Branch` (decision 8). Stays: cells 1 to 10, their order and
  meaning, the `item`, `note` and `capacity` lines, the rule that only `number` and `slot` are JSON numbers and an
  empty cell is `""`, and every other rule of those specs (iteration 31 decision 9 in its own bullet, decision 9).
- **Not "a new, renamed or removed config key".** No key is added; the link reads the existing `github.owner` and
  `github.repo`. **Not "a change to the status flow or who sets a status"**: no board status is read or set.
- **The manual check applies**: `skills/next/SKILL.md` and `skills/fix/SKILL.md` change
  (`verification.manualCheckPaths` holds `skills`). No file under `agents/` or `hooks/` changes. Steps under Tests.
- **Shells.** Bash only (decision record 0004): the change is in `.sh` and `.awk` files, runs in bash on Linux and
  macOS and in Git Bash on Windows, and its smoke steps are in `tests/smoke-*.sh`. No PowerShell file is added. How
  the issue's "PowerShell and bash" criterion is read is decision 11 and is under Left.

## Facts this rests on

Read on `a36646f` (branch `spec/79-slot-issue`, equal to `main`) on 2026-11-28. Iteration 78's spec is merged; its
code is not, so the line numbers below are those before it.

- **The marker today.** `slot.sh` writes three texts through `scripts/lib/json.sh`: the claim of a take
  (`json_marker_taking SLOT BRANCH SINCE [PID]`: `slot`, `branch`, `since`, `state`, `pid`; iteration 34), the finished
  take (`json_marker SLOT BRANCH SINCE`: `slot`, `branch`, `since`), and a report (`json_marker_report SLOT BRANCH
  SINCE SKILL ROLE STEP REPORTED`: those three and `skill`, `role`, `step`, `reported`; iteration 23). LF, two-space
  indent. `tests/smoke-json.sh` pins the first two byte for byte. `--report` (lines 497 to 520) reads only `branch`
  and `since` of the marker and rewrites it, so a key it does not know is dropped. Iteration 78's refresh writes
  through `json_marker_report` with the marker's own fields (its decision 4).
- **Every reader reads the marker by key** (`marker_fields`, lines 236 to 244: `json_get` of branch, since, skill,
  role, step, reported, state, pid), as iteration 23 found for the previous versions; unknown keys are ignored.
  `own_claim` (line 695) compares the claim byte for byte with the text the same take wrote.
- **No issue number anywhere today.** `/next` takes `--take <git.featurePrefix><N>-<slug>` with N the **iteration**
  number (`skills/next/SKILL.md` step 2, line 92), and again `--take <branch>` for a resumed run (rows N1 and N6 of
  "Resuming a story", lines 190 and 321). `/fix` takes `--take <git.fixPrefix><number>-<slug>` with the bug's issue
  number (step 3, line 46; "Batch mode" uses the same take, lines 881 and 929). `release.sh` takes no slot. The
  ledger's `take` line has an empty issues field (line 740).
- **The porcelain of the slots.** `slot.sh --status --porcelain` prints `<n> TAB free` or a busy line of ten fields
  (lines 523 to 555; iteration 23). Its readers: `lib/status.awk` (fields 1 to 10, `split` on every tab),
  `lib/dashboard.awk` in its fallback form (fields 1 to 10), `panel.sh` (line 109: **`NF == 10`** exactly, else
  "slot.sh printed a line the panel cannot read"), `control.sh` and `load.sh` (field 2), `drive.sh` (fields 1 to 3),
  and the `next` skill (fields 3, 6, 9, 10). `tests/smoke-slot.sh` line 516 asserts ten fields.
- **The porcelain and JSON of `/status`.** `status.sh --porcelain` prints `slot` records of ten cells (slot, State,
  Agent, Branch, Skill, Step, Report, Since, PR, Flag); `--json` one object per slot with ten keys
  (`lib/status.awk`, `record`). `dashboard.awk` reads fields 2 to 11 of a `slot` record. The expected files
  `tests/fixtures/status/{a,b,c,e}/expected-porcelain.txt` (four slot records each) and `{a,b,c,d,e}/expected.json`
  hold these records; iteration 78 adds a scenario `f` with both files. By iteration 54 every JSON value but `number`
  and `slot` is a string, an empty cell `""`.
- **The page has no links today.** Iteration 31, decision 9 ("No links on the page ... the issue asks for none"); the
  page section there forbids `href` and `https://`; `tests/smoke-dashboard.sh` ("self-contained and read-only",
  line 166) fails on `href`, `https://` and `<a ` in the page, and `tests/lint.sh` ("dashboard is wired", line 948)
  on `<a ` and `href` in `dashboard.sh` and `lib/dashboard.awk`. The README says "The page has no buttons or links".
- **The fixtures write markers** from `markers.txt` (`n branch since [skill role step reported]`, tab separated,
  read with `IFS=$'\t' read`, so empty columns in the middle collapse) in `smoke-status.sh`, `smoke-dashboard.sh` and
  `smoke-panel.sh`, each with its own `markers()`.
- **Time.** The record `nightmill-check.tsv` of the main checkout: the last full check, 2026-11-28T21:17:15Z, passed
  in 280 s (budget 300), slowest step `test-lintcopy-output.sh` 142 s (budget 120; not a step of this change).

## Decisions

1. **The marker keys.** Two keys, always together, directly after `since` (before `skill` in a report and before
   `state` in a claim): `"issue"`, the issue number as a JSON number, a whole number from 1 to 999999999 written in
   digits; `"issueKind"`, the string `"story"` or `"bug"`. The finished take with an issue:

   ```json
   {
     "slot": 2,
     "branch": "feat/79-slot-issue",
     "since": "2026-11-29T09:00:00",
     "issue": 203,
     "issueKind": "story"
   }
   ```

   After a report: `slot`, `branch`, `since`, `issue`, `issueKind`, `skill`, `role`, `step`, `reported`. A claim:
   `slot`, `branch`, `since`, `issue`, `issueKind`, `state`, `pid` (or without `pid`, iteration 34). **Absent** when the
   take had no `--issue` (a take by hand, a release, a script), and in every marker of the previous version: then the
   text is byte for byte today's. The pair is *usable* when `issue` is a JSON number matching `^[1-9][0-9]{0,8}$` and
   `issueKind` is `story` or `bug`; any other value of either (a string `"203"`, `0`, `1.5`, `"epic"`, one key
   without the other) makes the pair unusable, and every reader treats it as absent, so a slot never shows a wrong
   number. Reason for after `since`: the two keys belong to the take, as `slot`, `branch` and `since` do, and keep
   their place in all three texts; readers go by key, so the position only fixes the bytes.

2. **The kind is stored, not derived.** The take does not know the skill (the first report comes after it, and a
   claim has none), the branch prefix is a guess the issue puts out of scope, and the labels would be a second
   lookup. The skill that takes the slot knows: `/next` works on stories, `/fix` on bugs.

3. **Recorded by the take only.** `--take <branch> [--slot N] [--base <ref>] [--skip-warmup] [--issue <n> --kind
   story|bug]`. `--issue` and `--kind` are given both or neither; each at most once; only with `--take`. Refused with
   the usage line and exit 1, before the reap and the claim, so nothing changes: one without the other, a repeat, either
   with another mode (`--report`, `--status`, ...), an `--issue` that does not match `^[1-9][0-9]{0,8}$` (`0`, `01`,
   `x`, `1e3`), a `--kind` other than `story` or `bug`. The usage line names the pair. With the pair, the claim
   (`json_marker_taking`), the claim left behind (`leave_claim`) and the finished marker (`finish_take`) carry the
   two keys, so the number is in the marker from the first moment the slot is busy. `--report` gets no `--issue`: it
   keeps what the marker has. A report on a marker with a usable pair writes the pair unchanged; on one without a
   usable pair it writes neither key. Iteration 78's refresh (`--run-check`) does the same: it writes the pair it read
   from the marker. So the number stays from the take to the release, whatever the pull request.

4. **Compatibility.** *The previous version reading a new marker*: it reads by key (facts), ignores `issue` and
   `issueKind`, and shows the slot as today; a report or refresh of the previous version on such a marker drops the
   two keys (it copies only `branch` and `since`), so the slot then shows `unknown` here, never a wrong number.
   *This version reading a marker without the keys*: fields 11 and 12 of the porcelain are empty, the page shows
   `unknown`. Every other key, its text and its order are unchanged, so removing the two key lines from a new marker
   gives byte for byte the text the previous version writes.

5. **The writers in `scripts/lib/json.sh`.** Two optional trailing arguments, ISSUE and KIND:
   `json_marker SLOT BRANCH SINCE [ISSUE KIND]`, `json_marker_report SLOT BRANCH SINCE SKILL ROLE STEP REPORTED [ISSUE
   KIND]`, `json_marker_taking SLOT BRANCH SINCE [PID [ISSUE KIND]]` (an empty PID writes no `pid` line). An empty or
   absent ISSUE writes neither key and the text of today, byte for byte. ISSUE is written as given, bare (no
   quotes), KIND through `json_quote`; the writers check neither (`slot.sh` checks both at the take, decision 3). `marker_fields` gets two more fields, `issue` and `issueKind`, each empty unless the pair is
   usable (decision 1, the kind of `issue` read with `json_kind`).

6. **`slot.sh --status --porcelain`.** A busy line gets fields 11 and 12 after field 10 (`reported`): the issue
   number and `story` or `bug`, both empty when the pair is not usable. Always present on a busy line, so a busy line
   has twelve fields; a free line stays `<n> TAB free`. A claim (taking or take-died) shows its pair as a finished
   marker does. Fields 1 to 10 keep their positions and meaning, so `status.awk`, `dashboard.awk`, `control.sh`,
   `load.sh`, `drive.sh` and the `next` skill read what they read today. `panel.sh` changes its test of a busy line
   from `NF == 10` to `NF >= 10` and prints what it prints today (the panel shows no issue; Not done).
   **This replaces** "a busy line has ten fields" of iteration 23 (its spec, line 220 and decision 4 at line 383),
   iteration 34 (line 347, and the manual scenario's "(ten fields)" at line 549) and iteration 57 (line 44), and the "exactly ten fields" of iteration 32's panel rule (line
   325), by "ten fields followed by fields 11 and 12" and "the panel accepts ten or more". **Stays**: fields 1 to 10
   and their meaning, the free line, and the panel's other rules (field 2 `busy`, a free line of two fields with
   `<n>` digits, "slot.sh printed a line the panel cannot read" for any other line). Story trigger and manual check.

7. **`status.sh --porcelain` and `--json`.** A `slot` record gets cells 11 and 12 after the Flag cell: the issue
   number and `story` or `bug` from fields 11 and 12 of the slot line, empty for a free slot and for a busy slot
   without a usable pair. The JSON object of a slot gets `"issue"` and `"issueKind"` after `"flag"`, both strings by
   iteration 54's rule (`"issue":"203","issueKind":"story"`), each `""` when empty; a JSON reader that wants a number
   converts a non-empty `issue`, which is always digits. This is the smaller change of the two the review offered: a
   number and `null` would replace iteration 54's rule that only `number` and `slot` are numbers and an empty cell is
   `""`; strings keep that rule and lose nothing the story asks for (`""` is unknown). **This replaces** in iteration
   31 (`docs/specs/iteration-31-dashboard.md`) "the ten cells" of a slot record (line 140, with its free slot of
   "eight empty fields") and "every `slot` line eleven (the kind included)" (line 143): a slot record is now the ten
   cells followed by cells 11 and 12, thirteen fields per `slot` line, a free slot the number, `free` and ten empty
   fields; and in iteration 54 (lines 307 to 309) the free slot's "eight empty strings", now ten. **Stays**: cells 1
   to 10 and their meaning, every other key and its type, the rule that an empty cell is `""`, and every other rule
   of those specs. The **text form of `/status` does not change**: the criterion names `/status` among
   the other views that get the field to show it later, so its table gets no column (Left 3). The header of
   `status.sh` says the slot record has twelve cells (thirteen fields with the kind), two of which the text form does not show.

8. **The `Issue` column of the page.** In `lib/dashboard.awk`, between `Agent` and `Branch`, header `<th>Issue</th>`,
   in the status form (cells 11 and 12 of the `slot` record) and in the fallback form (fields 11 and 12 of the slot
   line, so the number shows when the board cannot be read). The cell:
   - free slot: `<td></td>`;
   - busy, pair usable, and `github.owner` and `github.repo` both match `^[A-Za-z0-9._-]+$`:
     `<td>story <a href="https://github.com/<owner>/<repo>/issues/<n>" target="_blank" rel="noopener">#<n></a></td>`
     (`bug` for a bug); the kind is a word, so colour is not the signal (iteration 31 decision 10);
   - busy, pair usable, owner or repo outside that set: `<td>story #<n></td>`, no link;
   - busy, no usable pair (the renderer checks the number and the kind again): `<td class="unknown">unknown</td>`.
   The link opens in a new tab, so the page that reloads itself stays open. GitHub redirects `issues/<n>` to the pull
   request when the number is one. `dashboard.sh` already passes the owner and the repository (`DB_O`, `DB_R`).
   The legend gets one line after the `unknown` one:
   `<li>Issue: the story or bug the slot was taken for, recorded by /next or /fix at the take, with a link to it;
   unknown for a slot taken by hand, for a release or by an older version.</li>`.
   **This replaces** iteration 31's slot header row of ten columns (`docs/specs/iteration-31-dashboard.md` line 366)
   by the same row with `<th>Issue</th>` between `<th>Agent</th>` and `<th>Branch</th>`, eleven columns, and adds the
   Issue cell between the Agent and Branch cells of every row. **Stays**: the other ten columns, their cells, classes
   and order, and every other rule of iteration 31's page (its decision 9 except as decision 9 below says).

9. **The links replace iteration 31, decision 9, for this column only.** Iteration 31 kept the page free of links
   because its issue asked for none; this issue asks for one. Replaced: "No links on the page" and the bans on `href`,
   `<a ` and `https://` in the page, the smoke step and the lint, for the issue links of decision 8 only. Stays:
   no form, button, input, script request, `src=`, `<link>`, `@import` or `url(`; the pull request numbers stay text;
   the page still changes nothing and makes no request itself; a page without a busy slot with an issue has no `href`
   at all. The lint section "dashboard is wired" keeps every other word and accepts `href` and `<a ` in
   `lib/dashboard.awk` only on a line that also holds `https://github.com/`; `dashboard.sh` still has none. Left 2.

10. **The skills.** Every take of `/next` passes its story: step 2
    `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --take <git.featurePrefix><N>-<slug> --issue <n> --kind story`, with
    `<n>` the story's issue number (not N, the iteration number of the branch), and the resumed takes of rows N1 and N6
    `--take <branch> --issue <n> --kind story`. Every take of `/fix`, single and batch, passes its bug:
    `--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug`. `/init`'s rule
    `Bash(bash "<P>/scripts/slot.sh" *)` covers the new arguments; no permission changes. `tests/lint.sh` requires
    `--issue <n> --kind story` in `next` and `--issue <number> --kind bug` in `fix` (iteration 73, kind (b)).

11. **"Both shells" is read as bash only.** The issue asks for the same behaviour "in PowerShell and in bash, with a
    smoke step in both" and ticks the invariant **Both shells**. Since decision record 0004 (accepted, #361) and
    iteration 68 the project has no PowerShell script and adds none, and the invariant in `.claude/nightmill.json` is
    **Bash only**. This spec reads the criterion as: the behaviour in bash on Linux and macOS and in Git Bash on
    Windows, with the smoke steps in `tests/smoke-*.sh`, run in CI in the Ubuntu job and the Git Bash parts. Left 1.

12. **The README.** "What a slot's agent is doing" gets a paragraph: `/next` and `/fix` record the issue they work on
    when they take the slot (`--take <branch> --issue <n> --kind story|bug`), in the marker keys `issue` and
    `issueKind`; the number stays until the slot is freed and does not need the pull request; a slot taken by hand, for
    a release or by an older version has none and shows `unknown`; nothing guesses it from the branch or the pull
    request. The `scripts/slot.sh` row of the scripts table names `--take <branch> [--issue N --kind story|bug]`. "Watching
    the run in a browser" names the `Issue` column and replaces "The page has no buttons or links" with "The page has no
    buttons, and its only links are those of the Issue column, to the issues on GitHub". "The data comes from
    `status.sh --porcelain`" gains that its `slot` records and `--json` carry the issue, that a busy line of
    `slot.sh --status --porcelain` has twelve fields, and that a reader ignores fields after those it knows.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A skill's take records the issue number in the marker; a marker without it (older version, take by hand) still reads and shows as unknown | Decisions 1, 3, 4, 5, 10 |
| 2 | The slot table shows the issue as a number and a link, and tells a story from a bug | Decisions 2, 8, 9 |
| 3 | The number is shown for the whole run, from the take to the release, independent of the pull request | Decision 3 (claim, finished take, report, refresh) |
| 4 | A slot taken for something that is not an issue shows no number rather than a wrong one | Decisions 1 (usable pair), 3, 8 |
| 5 | The slot status the page reads carries the issue machine-readably, for the other views | Decisions 6, 7 |
| 6 | A marker written by the new version stays readable by the previous version | Decision 4; Story trigger and manual check |
| 7 | Same behaviour in PowerShell and bash, a smoke step in both with a marker with and without the issue and their rows | Decision 11 (bash only); Tests |
| 8 | The README says where the number comes from and what is shown when unknown | Decision 12 |

## Tests

Iteration 73, decision 1: the tests check behaviour (exit codes, marker bytes, porcelain fields, page cells) and the
command forms (kind (b)), never wording. Markers come from the fixtures' `markers.txt`, which get two optional columns
8 and 9 (issue, kind); a line with them and no report has `-` in columns 4 to 7 (bash's `read` collapses empty
columns). In each `markers()` (`smoke-status.sh`, `smoke-dashboard.sh`, `smoke-panel.sh`) a `-` in columns 4 to 7
counts as empty, so such a line is a take-only marker, and a non-empty column 8 passes columns 8 and 9 to the writer
as ISSUE and KIND. No step sleeps.

- Criterion 1: `smoke-json.sh`: the three writers with ISSUE and KIND give the texts of decision 1 byte for byte;
  without them, and with an empty ISSUE, today's texts (the existing comparisons stay). `smoke-slot.sh`, "take with
  an issue": `--take feat/i --slot 1 --skip-warmup --issue 203 --kind story` exits 0 and the marker is byte for byte
  `json_marker 1 feat/i <since> 203 story`; a take without the pair writes today's three keys; each refusal of
  decision 3 exits 1 with the usage line and leaves no marker and no ledger line. The claim of a take held by
  `NIGHTMILL_CLAIM_GATE` carries the pair, and `--status --porcelain` shows fields 11 and 12 while it is `taking`.
  `tests/lint.sh` finds the take forms of decision 10 in `next` and `fix`.
- Criterion 2: `smoke-dashboard.sh` with the fixture's slot 1 `203 story` and slot 2 `12 bug`, slot 3 without:
  the header `<th>Agent</th><th>Issue</th><th>Branch</th>`, the cells of decision 8 for each (link with owner `acme`
  and repo `widgets`), `<td class="unknown">unknown</td>` for slot 3, `<td></td>` for the free slot 4;
  `expected.html` updated. With an owner outside the set (a config copy with `ac me`): `story #203` without `href`.
  The fallback form (gh failing) shows the same Issue cells. The step "self-contained and read-only"
  (`smoke-dashboard.sh` line 166, on the page built from `run-stall-old-free`, which now has issue pairs) is narrowed:
  before its `hasnot` list it removes from a copy of the page every anchor of exactly the form
  `<a href="https://github.com/acme/widgets/issues/<digits>" target="_blank" rel="noopener">` (and its `</a>`), and
  checks that exactly two were removed (slots 1 and 2); on what is left it still rejects every word it rejects today,
  `href`, `<a ` and `https://` among them, so any other link, any other host or any other attribute fails. Every other
  page the smoke file checks for these words keeps today's check unchanged. The other rows the smoke file compares
  change with the column (the tester owns them): in the unreadable-marker step (lines 200 and 201), `row2_old` gets
  slot 2's cell `<td>bug <a href="https://github.com/acme/widgets/issues/12" target="_blank" rel="noopener">#12</a></td>`
  between the Agent and Branch cells (as `expected.html` now has it), and `row2_new` gets
  `<td class="unknown">unknown</td>` there, since an unreadable marker has no pair; the step still asserts the page is
  `expected.html` with that row replaced and the note added. In the "nothing waits" step (lines 219 to 222, scenario
  `c`, whose markers have no pair) each of the four row prefixes gets `<td class="unknown">unknown</td>` between the
  Agent cell and the Branch cell, and the step asserts each row as today.
- Criterion 3: `smoke-slot.sh`: after `--report check --slot 1 --skill next --role implementer` on the marker of
  criterion 1, the marker has the nine keys of decision 1 in order with `issue` 203 and `issueKind` `story`; a second
  report keeps them; a report on a marker without the pair writes the seven keys of today. After iteration 78's
  "run-check refreshes" scenario on a marker with the pair, the pair is unchanged. No pull request exists in any of
  these steps.
- Criterion 4: `smoke-slot.sh`: hand-written markers with `"issue": "203"`, `0`, `1.5`, `"issueKind": "epic"` and
  `issue` without `issueKind`: fields 11 and 12 empty, and a report writes neither key. `smoke-status.sh`, a new
  scenario under `tests/fixtures/status/` (the next free letter after iteration 78's `f`): a reported story slot, a
  take-only bug slot, a slot without the pair and a slot with an unusable pair: cells 11 and 12 `203 story`, `12 bug`,
  empty, empty in `expected-porcelain.txt`; `"issue":"203","issueKind":"story"`, `"issue":"12","issueKind":"bug"`
  and `""` for both keys of the other two slots in `expected.json`.
  The unusable pair is written through the writers like the others: its `markers.txt` line is a take-only line with
  `-` in columns 4 to 7, column 8 `0` and column 9 `story`, so its marker holds `"issue": 0` and
  `"issueKind": "story"` (a JSON number outside `^[1-9][0-9]{0,8}$`, decision 1). The slot without the pair covers the
  absent case of criterion 4 on its own.
- Criterion 5: `smoke-slot.sh`: a busy line has twelve fields, the free line is unchanged. The existing steps that
  compare a whole busy line change with it (the tester owns them): line 515 (the line with a report) and line 576 (a
  three-key marker) and line 800 (claim 2, `taking`) each compare the same ten fields followed by two empty fields
  (`${T}${T}` appended), since their markers have no pair; line 516 asserts `NF` 12 instead of 10.
  `smoke-status.sh`: `fields_ok` (line 201) requires 13 fields per `slot` record instead of 11 (the `item` rule of
  eight stays). The new scenario as above; scenarios a to e and iteration 78's `f` get two empty cells per `slot`
  record (`{a,b,c,e,f}/expected-porcelain.txt`) and two keys `""` per slot object (`{a,b,c,d,e,f}/expected.json`),
  the expected files regenerated with `UPDATE_STATUS_FIXTURES=1` and the diff read;
  their `expected.txt` files do not change, and the new scenario's text form equals the same slots without the pair.
  `smoke-panel.sh`: a busy marker with the pair gives the same panel rows as without it.
- Criterion 6: `smoke-slot.sh`: a marker with the pair, its two key lines removed, is byte for byte the text the
  previous version's writer gives (`json_marker` / `json_marker_report` without ISSUE); `json_get` of `slot`,
  `branch`, `since`, `skill`, `role`, `step`, `reported`, `state`, `pid` returns the same values with and without the
  pair. A marker of the previous version (written by the test as a file) gives fields 1 to 10 as today and 11, 12
  empty.
- Criterion 7: the steps above, in bash, in the existing check steps (decision 11).
- Criterion 8: `tests/lint.sh`: `README.md` carries `--issue N --kind story|bug` (kind (b)); the rest of the README
  text is read by the manual check and the review.
- **The manual check** (the issue's): in a throwaway project with slots, `claude --plugin-dir <a separate checkout of
  this branch>`, start `bash scripts/dashboard.sh` and open the page; run `/nightmill:next` on an Approved story and,
  before any pull request exists, confirm that its slot shows `story #<n>` with a link that opens the story; run
  `/nightmill:fix` on a Ready bug and confirm `bug #<n>`; take a slot by hand (`slot.sh --take feat/hand`) and
  confirm `unknown`. Confirm `/nightmill:status` prints its table as before.
- **Check steps and the budget.** No new check step: the scenarios go into existing smoke files, so no `New check
  steps:` line. Expected added time: about 5 s in `smoke-slot.sh` (three takes with `--skip-warmup` and their
  refusals), under 1 s each in `smoke-json.sh`, `smoke-status.sh`, `smoke-dashboard.sh` and `smoke-panel.sh`. Against
  `checkBudgetSeconds` 300 (last full check 280 s) and `stepBudgetSeconds` 120: `smoke-slot.sh` runs first and alone
  in parallel with the others; the pull request states the full check's time and the `smoke-slot.sh` step's time
  before and after.

## Files touched

- `scripts/lib/json.sh`: the optional ISSUE and KIND of the three writers (decision 5), the header lines.
- `scripts/slot.sh`: `--issue` and `--kind` on the take (decision 3), the pair in the claim, the left claim and the
  finished marker, `marker_fields` and `--report` (and iteration 78's refresh) carrying the pair, fields 11 and 12 of
  the porcelain (decision 6), the usage line and the header.
- `scripts/lib/status.awk`: fields 11 and 12 read, cells 11 and 12 of the `slot` record, the two JSON keys (decision 7).
- `scripts/status.sh`: the header says what a `slot` record and a slot object hold.
- `scripts/lib/dashboard.awk`: the `Issue` column in both forms, the link, the legend line, the header comment
  (decisions 8, 9).
- `scripts/panel.sh`: `NF == 10` to `NF >= 10` (decision 6).
- `skills/next/SKILL.md`, `skills/fix/SKILL.md`: the take forms (decision 10).
- `README.md`: decision 12.
- `tests/lint.sh`: the take forms in the skills, the README's take form, the narrowed link rule of decision 9.
- `tests/smoke-slot.sh`, `tests/smoke-json.sh`, `tests/smoke-status.sh`, `tests/smoke-dashboard.sh`,
  `tests/smoke-panel.sh`, a new `tests/fixtures/status/<letter>/`,
  `tests/fixtures/status/{a,b,c,e,f}/expected-porcelain.txt`, `tests/fixtures/status/{a,b,c,d,e,f}/expected.json`
  where they hold slots (`f` is iteration 78's, on main before this iteration starts),
  `tests/fixtures/dashboard/run-stall-old-free/markers.txt` and `expected.html`: Tests.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 79 (#203): the slot table of the dashboard shows the story or bug each busy slot works on, as story #n
  or bug #n linked to the issue: /next and /fix record it at the take (slot.sh --take <branch> --issue <n> --kind
  story|bug, new marker keys issue and issueKind), reports keep it, and slot.sh --status --porcelain, status.sh
  --porcelain and --json carry it; a slot without it shows unknown.`

## Risks

- **A mixed install drops the number.** A session on the previous version that reports to a slot taken by this one
  rewrites the marker without the pair; the page then shows `unknown` for that slot until it is freed. Never a wrong
  number; it ends with the upgrade.
- **The porcelain grows.** A reader outside this repository that requires exactly ten fields on a busy line breaks,
  as `panel.sh` would have. Every reader in the repository is listed in the facts and keeps working; the README says
  that a busy line has twelve fields and that readers ignore fields they do not know.
- **A link on the page.** It is the first `href` of the page; it points only at `https://github.com/<owner>/<repo>`,
  with owner and repo from the project's config restricted to `[A-Za-z0-9._-]` and the number to digits, and the page
  still sends nothing itself. A project on another GitHub host gets links to github.com; there is no host key today.
- **The wrong number from a skill.** `/next` has two numbers at hand, the iteration N of the branch and the story's
  issue number; the take form names `<n>` as the issue number, and the manual check opens the link.
- **The rebase on iteration 78.** Both change `slot.sh`, `status.awk`, `dashboard.awk`, the README and the two skills;
  this iteration starts only after 78 has merged (top of this spec).

## Size estimate

M: about 380 changed lines: `slot.sh` about 45, `json.sh` 20, `status.awk` 12, `status.sh` 3, `dashboard.awk` 30,
`panel.sh` 1, the two skills about 10, README about 15, lint 10, `smoke-slot.sh` about 90, `smoke-json.sh` 15,
`smoke-status.sh` and the new scenario about 60, the regenerated expected files about 30, `smoke-dashboard.sh` and its
fixture about 30, `smoke-panel.sh` 10, CHANGELOG 4.

## Not done

- No issue title and no board status on the page (out of scope in the issue).
- No column in the text form of `/status`, in `slot.sh --status` without `--porcelain`, in the slots pane
  (`panel.sh`, `hooks/panel.tsx`) or in the terminal view: they get the field; showing it is a change of its own.
- No number found from the pull request or the branch name, and no `--issue` on `--report`: a slot resumed on a
  marker of the previous version stays `unknown` until it is freed.
- No issue in the ledger's `take` line; `stages.sh` and the history do not change.
- No change to `skills/workflow/SKILL.md` (its "Parallel work" names `--take <branch>`; the forms live in `/next` and
  `/fix`), to `/init`'s permission rules, to the schema or to the config.
- No PowerShell file.

## Left

1. **Both shells.** The issue's criterion 7 and its ticked invariant ask for PowerShell and bash. Decision 0004 and
   iteration 68 removed PowerShell; this spec reads the criterion as bash only, with the smoke steps in
   `tests/smoke-*.sh` (decision 11). The maintainer confirms that reading at approval.
2. **Links on the page.** Iteration 31, decision 9 made the page link-free because its issue asked for no links; this
   issue asks for a link, so decision 9 of this spec replaces that rule for the Issue column only, with the smoke step
   and the lint narrowed to it. The maintainer confirms; if decision 9 of iteration 31 is to stay, the cell shows
   `story #<n>` as text and criterion 2 is met without its link.
3. **`/status` without a column.** The issue names "status" among the views that only get the field; this spec
   leaves the text table of `/status` unchanged, although its porcelain carries two cells more than its text shows.
   The maintainer may ask for the column in this iteration instead.
