# Iteration 159: the steps of the three paths are a table, engine/steps.json, and `engine next-step <n>` names the next step of an issue

Status: draft, awaiting approval (#553)

Story #553, epic #551, after #552 (iteration 153, decision record 0013). The steps of a spec, a story and a bug, which
the skills carry in prose and 0013 lists as 51 rows, become one data file, `engine/steps.json`: for each path the steps
in order, each with the 0013 row it carries out, its condition, its actor and what it leaves behind, the statuses of
the fixed flow and the map from the skills' resume rows to the steps (decisions 1 to 4). A lint section fails when the
table and the status flow of the configuration disagree, or when the table names a slot, a tool of Claude Code or a
`gh` call (decision 5). A read-only command, `python3 "<plugin>/engine" next-step <n>`, the engine's first code, reads
the issue, its board status, its branch, slot and pull requests through the Tracker and the Store of 0013 and prints
the next step of the issue by the table, or why there is none, or that the table does not cover its state (decisions
6 to 11). No step is run, no status, branch, slot, label, comment or file changes, and no skill calls the command yet.
The files that change are listed under Files touched: `engine/steps.json`, `engine/__main__.py`, `engine/interfaces.py`,
`engine/table.py`, `engine/nextstep.py`, `engine/local/*.py`, `engine/tests/*.py` (all new), `tests/test-step-table.sh`,
`tests/smoke-engine.sh`, `tests/test-engine-layout.sh`, `tests/fixtures/engine/` (new), `tests/lint.sh`,
`tests/test-no-powershell.sh`, `tests/check.sh`, `.claude/nightmill.json`, `.github/ISSUE_TEMPLATE/story.yml`,
`.github/ISSUE_TEMPLATE/bug.yml`, `CONTRIBUTING.md`, `.claude/CLAUDE.md`, `README.md` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The table reads the eight statuses, their order and who sets
  them as they are (decision 2), and the lint fails when it departs from them; nothing sets a status. No decision
  record changes.
- *A new, renamed or removed config key*: no. The command reads keys that exist (decision 10). `engine/steps.json` is a
  file of the plugin, not a key of `.claude/nightmill.json`. The invariant text of `.claude/nightmill.json` changes as
  0013 ("The language") already decided; no key changes.
- *A change to the slot marker format*: no. Slots are read only through `scripts/resume.sh`, as today.

**Invariants.** *Generic*: the table, the engine and the tests name no project; the test project is `acme`/`widgets`.
*Fixed flow*: held, and guarded (decision 5). *Bash only*: every new script is bash; the Python is in `engine/` only, as
0013 allows, and the invariant's text changes to the one 0013 gives (decision 12). *Config-driven*: every status name,
prefix, pattern and folder comes from the base branch's configuration. *Compatible*: no marker and no key changes.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. Pull request 2 changes `.claude/nightmill.json`, `.claude/CLAUDE.md` and `.github/ISSUE_TEMPLATE/*.yml`, so
its auto-merge is withheld and the maintainer merges it.

**Shells.** `tests/test-step-table.sh`, `tests/smoke-engine.sh` and `tests/test-engine-layout.sh` are bash and run in bash
on Linux and macOS (bash 3.2) and in Git Bash on Windows: awk without GNU extensions under `LC_ALL=C`, no `jq`, JSON read
with `scripts/lib/json.sh`. The engine runs the scripts with `bash` and must find the paths Git Bash prints (`C:/...`),
so before pull request 2 merges the macOS and Git Bash jobs are run by hand (`gh workflow run ci.yml --ref <branch>`).
No script under `scripts/` changes, so no script gets a new smoke step.

## Facts this rests on

Read on `f9e3a10` (main, after iteration 158).

- **0013** lists 51 rows, each marked `code` or `role: `, with the paths story, bug and spec; it says the table is the rule
  until #553 makes it the file the engine reads, that the step table of #553 is part of the core a factory takes over
  unchanged, that the core names no path of `scripts/` and no `gh`, `git` or `claude`, and that the local
  implementations hand every command they start to `scripts/guard.sh` first.
- **No folder `engine/` exists yet.** 0013 says the first story that adds a file under it changes the invariant Bash
  only, lets `engine/` through rule 4 of `tests/test-no-powershell.sh`, adds a step of `tests/check.sh` for the Python
  tests under `engine/tests/` (skipped where Python 3.9 is missing) and adds a lint section for the separation rules.
- **The status flow**: `board.statuses` has the eight keys `backlog`, `ready`, `spec`, `specReview`, `approved`,
  `inProgress`, `review`, `done`, in that order, in `schema/nightmill.schema.json`; `.claude/nightmill.json` names all
  eight. `scripts/step.sh` sets only `backlog`, `spec`, `specReview`, `inProgress` and `review`; Ready is only the
  maintainer's; Approved the maintainer's or `approval.sh --by-rule`'s (the workflow skill, "The status flow").
- **The pick** (`scripts/pick.sh --skill <spec|next|fix> --issue <n> --no-gate`) applies the refusals of a named issue
  with the skill's own lines and changes nothing, with one exception: for a bug at In progress or Review without an open
  grant whose granted run has written nothing for `worktrees.stalledAfterMinutes`, it appends a stop line to the record
  (iteration 148, decision 9). Exit 0 the picking line, 5 a refusal, 8 a story closed or at Done (`next`), 2 a read
  failure.
- **The resume** (`scripts/resume.sh --skill next|spec|fix ...`) reads the pull requests, branch, slot, tree, commits,
  stash, spec file, results file and stop record of an issue at a later status and changes nothing. Exit 0 with `row`
  lines (N1, N2a, N6, N7, N8, N9; S1, S2, S4, S5, S6, R1, R2; F1, F3, F4, F5, F6) and fact lines (`pr<TAB><n><TAB><open |
  merged><TAB><closing | part | spec>...`, `criterion<TAB><k'><TAB><c>` or `criterion<TAB>-`), 5 a refusal, 6 a state
  its table does not know, 2 a stop. The skills' "Then" of each row is in `skills/next/resume.md`,
  `skills/spec/resume.md` and `skills/fix/resume.md`. `/next` passes `--spec` (the spec comment `Spec: <path> (PR
  #<pr>)`, else the milestone's spec) and `--criteria` (the count of the issue's acceptance criteria).
- **Done**: `/next` refuses a story at Done with `#<n> is at Done; nothing is left to do.` unless the check for an issue
  closed too early (`skills/next/parts.md`) sends it to a resume row; `resume.sh --skill next` accepts Done and decides
  it by its rows (N2 refuses a merged last part, U5 is a closed issue whose last part has not merged).
- **The grant**: `scripts/lib/grant.sh` (`grant_read`, `GRANT_STATE=open`) decides from the lines `stop`, `grant`,
  `grant-use` of `<worktrees.root>/.slots/ledger.tsv`; `scripts/event.sh --read --slots <folder> --form ledger` reads
  that record (iteration 157, part 1, merged).
- **The acceptance criteria** are counted by `scripts/prompt.sh`: the lines matching `^- \[[ xX]\] ` between the line
  `### Acceptance criteria` and the next line that starts `### `.
- **Iteration 73, decision 1**: a check of the text of a file under `docs/` that is not a key, command, file name or
  parsed line is prose and is not written; so the lint does not read 0013's table, and the row map is data of the
  test (decision 5).

## Decisions

1. **The file.** `engine/steps.json`, UTF-8 without a byte order mark, LF line ends, valid JSON. Its top-level keys,
   exactly these and in this order: `version`, `flow`, `setBy`, `conditions`, `artefacts`, `paths`, `resume`.
   - `version`: the number `1`.
   - `flow`: the eight keys of `board.statuses`, in the order of the flow.
   - `setBy`: for each key of `flow`, in that order, the list of who sets it, from `filer`, `maintainer`, `agent`,
     `rule`, `pullRequest`: `backlog` `["filer","maintainer"]`, `ready` `["maintainer"]`, `spec` `["agent"]`,
     `specReview` `["agent"]`, `approved` `["maintainer","rule"]`, `inProgress` `["agent"]`, `review` `["agent"]`,
     `done` `["pullRequest","maintainer"]`.
   - `conditions` and `artefacts`: objects from a name (`^[a-z][A-Za-z]{1,39}$`) to one sentence that says what it
     means (decision 3).
   - `paths`: the objects `spec`, `story` and `bug`, in that order, each with exactly the keys `kind` (`story` or
     `bug`), `starts` (the status the path starts from), `takes` (the statuses at which it takes an issue, in flow
     order) and `steps` (decision 2). `spec`: `story`, `ready`, `["ready","spec","specReview"]`. `story`: `story`,
     `approved`, `["approved","inProgress","review","done"]`. `bug`: `bug`, `ready`, `["ready","inProgress","review"]`.
   - `resume`: decision 4.

   A step is an object with the keys, in this order, `id` (`^[a-z][a-z0-9-]{0,39}$`, unique within its path), `row`
   (an integer 1 to 51, the 0013 row it carries out), `does` (one sentence of at most 160 characters: the Step cell of
   that row with every command, slot and tool name left out; for a row split into several steps, the part this step
   does), `actor`, `when`, `leaves`, and optionally `back`, `ends` and `any`; no other key.
   - `actor`: `code`, or `role:` followed by one of `specWriter`, `specReviewer`, `tester`, `implementer`, `fixer`,
     `codeReviewer`, `producer` (the path's producer: specWriter, implementer or fixer), `reviewer` (the role paired with
     the producer), `all` (every role of the run, each in its result) or `none` (no role carries it yet; row 31). It is
     `code` exactly when 0013's cell starts with `code`.
   - `when`: an array of condition names, all of which must hold for the step to run; `[]` runs it always.
   - `leaves`: an array of what the step leaves behind when it runs: `status:<key>` with a key of `flow`, or an
     artefact name. `[]` for a step that leaves nothing a later run can see (a read, a check, a prompt, the final
     report).
   - `back`: `{"to": "<id of an earlier step of the path>", "when": "<condition>"}`: after this step, while the
     condition holds, the path goes on from that step (a fix round, the next criterion, a check fix round).
   - `ends`: `{"when": "<condition>", "leaves": [...]}`: after this step the path ends when the condition holds, leaving
     those artefacts (the bug that needs a story, a rebase conflict).
   - `any`: `true` for a step that can come after any step when its condition holds (the stop at a breached limit).
   The engine of #555 to #557 reads `when`, `back`, `ends` and `any`; the command of this iteration reads the order, the
   ids, the rows, the actors, the statuses and `resume`.

2. **The steps**, as the file lists them, each path in this order. `when` and `leaves` name the entries of decision 3;
   `-` is `[]`.

   **spec** (from `/spec`):

   | # | id | row | actor | when | leaves | back / ends / any |
   |---|---|---|---|---|---|---|
   | 1 | `gate-start` | 1 | code | - | - | |
   | 2 | `notes-read` | 2 | code | - | - | |
   | 3 | `budget` | 3 | code | overBudget | decisionRecord | |
   | 4 | `pick` | 4 | code | - | - | |
   | 5 | `read-issue` | 5 | code | - | - | |
   | 6 | `resume` | 8 | code | laterStatus | - | |
   | 7 | `room` | 10 | code | - | - | |
   | 8 | `claim` | 11 | code | - | claim | |
   | 9 | `status-spec` | 13 | code | - | status:spec | |
   | 10 | `iteration` | 14 | code | - | milestone | |
   | 11 | `take` | 16 | code | - | branch, workspace | |
   | 12 | `claim-comment` | 11 | code | - | claimComment | |
   | 13 | `writer-prompt` | 17 | code | - | - | |
   | 14 | `write-spec` | 18 | role:specWriter | - | specFile | |
   | 15 | `reviewer-prompt` | 17 | code | - | - | |
   | 16 | `review-spec` | 19 | role:specReviewer | - | review | |
   | 17 | `fix-round` | 28 | code | blockingFindings | - | back to `writer-prompt` when blockingFindings |
   | 18 | `rounds-used-up` | 29 | role:reviewer | roundsUsedUp | decisionRecord | |
   | 19 | `extra-round` | 30 | code | extraRound | - | back to `writer-prompt` when extraRound |
   | 20 | `commit-push` | 37 | code | - | specCommit, pushed | |
   | 21 | `merge-checks` | 38 | code | - | - | |
   | 22 | `pr-body` | 40 | code | - | - | |
   | 23 | `open-pr` | 42 | code | - | pullRequest, autoMergeDecision | |
   | 24 | `watch` | 44 | code | - | - | |
   | 25 | `check-fix-round` | 45 | role:producer | checksRed | - | back to `watch` when checksRed |
   | 26 | `status-spec-review` | 13 | code | - | status:specReview | |
   | 27 | `spec-comment` | 43 | code | - | specComment, needsSpecLabelRemoved | |
   | 28 | `by-rule` | 46 | code | approvalByRule | status:approved | |
   | 29 | `limit-stop` | 48 | code | limitBreached | stopRecord, blockedLabel | any |
   | 30 | `release` | 49 | code | - | assignmentReturned, workspaceFreed | |
   | 31 | `notes-add` | 50 | role:all | - | notes | |
   | 32 | `report` | 51 | code | - | - | |

   **story** (from `/next`):

   | # | id | row | actor | when | leaves | back / ends / any |
   |---|---|---|---|---|---|---|
   | 1 | `gate-start` | 1 | code | - | - | |
   | 2 | `notes-read` | 2 | code | - | - | |
   | 3 | `budget` | 3 | code | overBudget | decisionRecord | |
   | 4 | `pick` | 4 | code | - | - | |
   | 5 | `read-issue` | 5 | code | - | - | |
   | 6 | `body-edited` | 6 | code | - | - | |
   | 7 | `approval` | 7 | code | - | - | |
   | 8 | `resume` | 8 | code | laterStatus | - | |
   | 9 | `room` | 10 | code | - | - | |
   | 10 | `claim` | 11 | code | - | claim | |
   | 11 | `approval-off-label` | 12 | code | approvalOffLabel | approvalOffLabelRemoved | |
   | 12 | `status-in-progress` | 13 | code | - | status:inProgress | |
   | 13 | `parts` | 15 | code | - | - | |
   | 14 | `take` | 16 | code | - | branch, workspace, resultsFile | |
   | 15 | `claim-comment` | 11 | code | - | claimComment | |
   | 16 | `tester-prompt` | 17 | code | - | - | |
   | 17 | `write-tests` | 20 | role:tester | - | testerFiles | |
   | 18 | `implementer-prompt` | 17 | code | - | - | |
   | 19 | `implement` | 22 | role:implementer | - | checkpoints | |
   | 20 | `guard-tests` | 25 | code | - | - | |
   | 21 | `push` | 24 | code | - | pushed | back to `implementer-prompt` when criteriaLeft |
   | 22 | `dispute` | 26 | role:producer | disputed | - | |
   | 23 | `review-prompt` | 17 | code | - | - | |
   | 24 | `code-review` | 27 | role:codeReviewer | - | review | |
   | 25 | `fix-round` | 28 | code | blockingFindings | - | back to `implementer-prompt` when blockingFindings |
   | 26 | `rounds-used-up` | 29 | role:reviewer | roundsUsedUp | decisionRecord | |
   | 27 | `extra-round` | 30 | code | extraRound | - | back to `implementer-prompt` when extraRound |
   | 28 | `manual-check` | 31 | role:none | manualCheck | manualCheckRecord | |
   | 29 | `set-aside` | 32 | code | unmetCriteria | setAsideTests | |
   | 30 | `rebase` | 33 | code | - | - | ends when rebaseConflict, leaving pullRequest, blockedLabel |
   | 31 | `changelog` | 34 | role:implementer | - | changelogEntry | |
   | 32 | `delivered-line` | 35 | code | closingPullRequest | deliveredLine | |
   | 33 | `check` | 36 | code | - | - | |
   | 34 | `commit-push` | 37 | code | - | pushed | |
   | 35 | `merge-checks` | 38 | code | - | - | |
   | 36 | `criteria-line` | 39 | code | - | - | |
   | 37 | `pr-body` | 40 | code | - | - | |
   | 38 | `story-trigger` | 41 | code | - | - | |
   | 39 | `open-pr` | 42 | code | - | pullRequest, autoMergeDecision | |
   | 40 | `status-part` | 13 | code | partNotLast | status:inProgress | |
   | 41 | `status-review` | 13 | code | closingPullRequest | status:review | |
   | 42 | `watch` | 44 | code | - | - | |
   | 43 | `check-fix-round` | 45 | role:producer | checksRed | - | back to `watch` when checksRed |
   | 44 | `file-rest` | 47 | code | partlyDone | storyFiled | |
   | 45 | `limit-stop` | 48 | code | limitBreached | stopRecord, blockedLabel | any |
   | 46 | `release` | 49 | code | - | workspaceFreed | |
   | 47 | `notes-add` | 50 | role:all | - | notes | |
   | 48 | `report` | 51 | code | - | - | |

   **bug** (from `/fix`; row 21 after rows 1 to 9 and before rows 10 and 11, as 0013 says):

   | # | id | row | actor | when | leaves | back / ends / any |
   |---|---|---|---|---|---|---|
   | 1 | `gate-start` | 1 | code | - | - | |
   | 2 | `notes-read` | 2 | code | - | - | |
   | 3 | `pick` | 4 | code | - | - | |
   | 4 | `read-issue` | 5 | code | - | - | |
   | 5 | `resume` | 8 | code | laterStatus | - | |
   | 6 | `fast-lane` | 9 | code | - | - | |
   | 7 | `bug-decision` | 21 | role:tester | - | - | ends when needsStory, leaving stopRecord |
   | 8 | `room` | 10 | code | - | - | |
   | 9 | `claim` | 11 | code | - | claim | |
   | 10 | `status-in-progress` | 13 | code | - | status:inProgress | |
   | 11 | `take` | 16 | code | - | branch, workspace, resultsFile | |
   | 12 | `claim-comment` | 11 | code | - | claimComment | |
   | 13 | `tester-prompt` | 17 | code | - | - | |
   | 14 | `reproduce` | 20 | role:tester | notFastLane | testerFiles | |
   | 15 | `fixer-prompt` | 17 | code | - | - | |
   | 16 | `fix` | 23 | role:fixer | - | commits | |
   | 17 | `guard-tests` | 25 | code | - | - | |
   | 18 | `push` | 24 | code | - | pushed | |
   | 19 | `dispute` | 26 | role:producer | disputed | - | |
   | 20 | `review-prompt` | 17 | code | - | - | |
   | 21 | `code-review` | 27 | role:codeReviewer | notFastLane | review | |
   | 22 | `fix-round` | 28 | code | blockingFindings | - | back to `fixer-prompt` when blockingFindings |
   | 23 | `rounds-used-up` | 29 | role:reviewer | roundsUsedUp | decisionRecord | |
   | 24 | `extra-round` | 30 | code | extraRound | - | back to `fixer-prompt` when extraRound |
   | 25 | `manual-check` | 31 | role:none | manualCheck | manualCheckRecord | |
   | 26 | `rebase` | 33 | code | - | - | ends when rebaseConflict, leaving pullRequest, blockedLabel |
   | 27 | `check` | 36 | code | - | - | |
   | 28 | `commit-push` | 37 | code | - | pushed | |
   | 29 | `merge-checks` | 38 | code | - | - | |
   | 30 | `verdict-line` | 39 | code | - | - | |
   | 31 | `pr-body` | 40 | code | - | - | |
   | 32 | `open-pr` | 42 | code | - | pullRequest, autoMergeDecision | |
   | 33 | `status-review` | 13 | code | - | status:review | |
   | 34 | `watch` | 44 | code | - | - | |
   | 35 | `check-fix-round` | 45 | role:producer | checksRed | - | back to `watch` when checksRed |
   | 36 | `limit-stop` | 48 | code | limitBreached | stopRecord, blockedLabel | any |
   | 37 | `release` | 49 | code | - | workspaceFreed | |
   | 38 | `notes-add` | 50 | role:all | - | notes | |
   | 39 | `report` | 51 | code | - | - | |

   Every row of 0013 appears in each path its `Paths` cell names, and in no other path; in the fast lane the one agent
   of `review.fastLane` stands in the fixer's place (step 16), as `/fix` says.

3. **The conditions and the artefacts**, the entries of `conditions` and `artefacts`, exactly these names; each
   sentence is the meaning given here, in the file's words.

   Conditions: `laterStatus` (the issue was named at a status after the path's start: Spec or Spec review; In progress,
   Review or Done; a bug at In progress or Review on a grant of one more run), `overBudget` (the check is over its time
   budget and the story is outside `verification.budgetEpic`), `approvalOffLabel` (the story has the label
   `approval-off` and a person approved it), `notFastLane` (the bug is not in the fast lane of `review.fastLane`),
   `needsStory` (the fix needs a story trigger or a design choice), `criteriaLeft` (a criterion of the run has no
   checkpoint yet), `disputed` (the producer disputes one of the tester's tests), `blockingFindings` (the last review
   has a blocking finding and fix rounds are left), `roundsUsedUp` (a blocking finding is left after
   `review.maxFixRounds` rounds), `extraRound` (the maintainer granted an extra or a granted round), `manualCheck` (the
   change touches `verification.manualCheckPaths`), `unmetCriteria` (a criterion of the run is not met),
   `rebaseConflict` (the rebase on the base branch has a conflict outside the CHANGELOG), `closingPullRequest` (the
   pull request closes the issue), `partNotLast` (the pull request is a part of a story that is not its last),
   `checksRed` (a check of the pull request failed and check fix rounds are left), `approvalByRule` (approval by rule
   is on, or approval is off), `partlyDone` (the story ends with a criterion not met), `limitBreached` (a point of the
   gate finds a limit breached).

   Artefacts: `decisionRecord` (the comment that records a question to the maintainer and its answer), `claim` (the
   issue assigned to the run's login), `claimComment`, `milestone` (the iteration's milestone on the issue), `branch`,
   `workspace` (a workspace of the runner holds the branch), `resultsFile`, `specFile` (the spec file, unfinished or
   uncommitted), `specCommit` (the spec committed as finished), `review` (a reviewer's findings, kept for the pull
   request's Review section), `testerFiles` (the tester's files and their record), `checkpoints` (one commit per
   criterion), `commits`, `pushed` (the branch on the remote), `approvalOffLabelRemoved`, `manualCheckRecord` (the
   manual check recorded, or recorded not done), `setAsideTests` (the set-aside tests of unmet criteria and their
   record), `changelogEntry`, `deliveredLine` (the spec's delivered status line), `pullRequest`, `autoMergeDecision`
   (auto-merge enabled, or the comment that says why it is not), `specComment`, `needsSpecLabelRemoved`,
   `storyFiled` (the rest of the story filed as a new story), `stopRecord`, `blockedLabel`, `assignmentReturned`,
   `workspaceFreed`, `notes` (the run notes added).

4. **The resume map.** `resume` has the objects `spec`, `story` and `bug`; each maps a row id of the skill's resume
   table at which a run goes on (the rows of `resume.sh` exit 0) to where the run resumes, as one of:
   - a step id of that path;
   - `{"by": "pullRequestKind", "cases": {"closing": "<id>", "part": "<id>"}}` or
     `{"by": "criterion", "cases": {"none": "<id>", "some": "<id>"}}`: chosen by a fact of the resume read;
   - `{"passes": true}` or `{"passes": true, "alone": "<id>"}`: the row hands on to the row line after it; when it is
     the last row line, `alone`, and without `alone` that is a state the table does not cover.

   The entries, exactly these:

   | Path | Row | Resumes at | Why (the skill's "Then") |
   |---|---|---|---|
   | spec | S1 | `open-pr` | the auto-merge of the open spec pull request, then the watch |
   | spec | S2 | `status-spec-review` | the landed call of step 5 |
   | spec | S4 | `review-spec` | "The spec review" from step 1 |
   | spec | S5 | `write-spec` | the writer with its resume paragraph |
   | spec | S6 | `write-spec` | the writer as today |
   | spec | R1 | `open-pr` | the landed check, then the auto-merge and the watch |
   | spec | R2 | `spec-comment` | the landed check, then the comment and the label of step 5 |
   | story | N1 | by `pullRequestKind`: closing `status-review`, part `status-part` | the status of the open pull request |
   | story | N2a | passes; alone `take` | with no branch of the part, the take of step 2.2 |
   | story | N6 | passes | the slot, then the row after it |
   | story | N7 | `resume` | a run on a grant sets the files of the stopped run aside first (row 8) |
   | story | N8 | `write-tests` | step 3 |
   | story | N9 | by `criterion`: some `implement`, none `code-review` | the checkpoint resume |
   | bug | F1 | `status-review` | "The open pull request" |
   | bug | F3 | `resume` | "The files of the stopped run" first; its point 4 then chooses the fixer or the code review |
   | bug | F4 | `resume` | as F3 |
   | bug | F5 | `reproduce` | "Starting again on the branch", then step 4 from its beginning |
   | bug | F6 | `take` | step 3 from the take |

   A row maps to the step whose work comes first after the claim and the workspace (the step the resume line names);
   a prompt step before it runs with it. F3, F4 and N7 map to `resume`, because the skill chooses where they go on only
   after it has set the stopped run's files aside, which changes the tree (row 8 covers "a granted run").

5. **The lint** (criteria 5 and 6). `tests/test-step-table.sh [<root>]`, called from `tests/lint.sh` as the section
   `== the step table (#553)`, reads `<root>/engine/steps.json` with `scripts/lib/json.sh` and prints one
   `FAIL: engine/steps.json: <what>` line per rule broken, exit 1, else `OK: the step table agrees with the status flow`:
   1. The file is valid JSON without a byte order mark, with the top-level keys of decision 1 in their order, and
      `version` is `1`.
   2. **The status flow** (criterion 5): `flow` is the keys of `board.statuses.properties` of
      `schema/nightmill.schema.json` in their order; the keys of `board.statuses` of `.claude/nightmill.json` and of
      `templates/nightmill.example.json`, as a set, are `flow` (a file without `board.statuses` is skipped); `setBy`
      has exactly the keys of `flow` in that order; `setBy.ready` is `["maintainer"]`, `setBy.approved` is
      `["maintainer","rule"]`, and `agent` is in `setBy.<k>` exactly for `spec`, `specReview`, `inProgress` and
      `review`.
   3. **The paths**: `paths` has `spec`, `story`, `bug` with the `kind`, `starts` and `takes` of decision 1; each status
      in `takes` is a key of `flow`, in flow order, and `starts` is the first.
   4. **The statuses a step leaves**: each `status:<k>` is a key of `flow`; it is not `ready`, `backlog` or `done`; it
      is in the path's `takes`, or it is `approved` on a step of row 46 with the condition `approvalByRule`; `setBy.<k>`
      holds `agent`, or `k` is `approved`. Within a path the flow positions of the statuses its steps leave, in step
      order, never go down.
   5. **The vocabulary**: each step has the keys of decision 1 in their order and no other; each `id` matches its
      pattern and is unique in its path; `row` is 1 to 51; `actor` is one of decision 1; every name in `when`,
      `back.when` and `ends.when` is a key of `conditions`; every entry of `leaves` and `ends.leaves` is `status:<k>` or
      a key of `artefacts`; `back.to` is the id of an earlier step of the same path; `any` is `true` when present;
      `does` has 1 to 160 characters.
   6. **The rows** (criterion 1): the map of 0013's rows, kept as data in the test file (row number, its paths, `code`
      or `role`), is compared with the file: each row appears in at least one step of every path it names and in no
      step of another path, and the actor of each step is `code` exactly when the row is `code`.
   7. **The resume map**: `resume.spec` has exactly the keys S1, S2, S4, S5, S6, R1, R2; `resume.story` N1, N2a, N6,
      N7, N8, N9; `resume.bug` F1, F3, F4, F5, F6; each value has one of the forms of decision 4, and every step id in
      it is a step of that path.
   8. **Names no slot, no tool and no `gh` call** (criterion 6): the file, read as text, matches none of these, case
      insensitive where marked `(i)`: `slot` (i), `\bgh\b`, `\bgit\b`, `claude` (i), `\.sh\b`, `scripts/`, `skills/`,
      `/nightmill:`, `CLAUDE_`, and the names of Claude Code's tools as whole words: `Bash`, `PowerShell`, `Agent`,
      `AskUserQuestion`, `TodoWrite`, `WebFetch`, `WebSearch`, `NotebookEdit`, `Grep`, `Glob`, `Task`, and `Read`,
      `Write` or `Edit` followed by ` tool`. Each match is one `FAIL` line with its line number and the word.

   Cases at the end of the file run rules 2 to 8 on copies in a temporary folder: a schema with a ninth status, a
   config without `approved`, `flow` in another order, `setBy.ready` with `agent`, a step that leaves `status:ready`, a
   story step that leaves `status:specReview`, `status:review` before `status:inProgress` in the story path, an unknown
   condition, an unknown artefact, a `back.to` of a later step, a duplicate id, a row 21 step in the story path, row 18
   with actor `code`, a missing row 44 in the bug path, a resume key N5, a resume value naming no step, and a `does`
   with the words `a free slot` and with `gh pr view`. Each must print its `FAIL` line and exit 1; the unchanged file
   exits 0.

6. **The command.** `python3 "<plugin>/engine" next-step <n>`, on Windows `py -3 "<plugin>/engine" next-step <n>`, run
   from inside any checkout of the project. `-h` or `--help` in any position prints
   `usage: engine next-step <n>` on standard output and exits 0. `<n>` matches `^[1-9][0-9]{0,8}$`; any other word, a
   missing or second `<n>`, or any other first word is a usage error: the usage line on standard error, exit 2, nothing
   read. Under Python older than 3.9 it prints
   `Stopped: the engine needs Python 3.9 or later, not <major>.<minor>. Nothing was changed.` and exits 2. The 0013
   paths `next`, `fix` and `spec` are not accepted yet (#555 to #557).

7. **What it reads, in order** (criteria 2 and 7). The core reaches the state only through these methods of the 0013
   interfaces, which the entry point passes in (decision 10); it stops at the first that decides.
   1. The table: `engine/steps.json`, read by `engine/table.py` (the checks of decision 5, rules 1, 5 and 7, again; a
      broken one is exit 2).
   2. `Tracker.issue(n)`: its title, state (`OPEN` or `CLOSED`), labels, milestone title, body, and the name of its
      board status or none (no card on the board). The status key is the key of `board.statuses` whose configured name
      is that name.
   3. No card, or a name that is none of the eight: not covered, C1 (decision 9).
   4. **A bug** (the label `labels.bug`):
      - at `inProgress` or `review`: `Store.grant(n)`. `open`: `Tracker.pick("fix", n)`, then the resume read
        `Store.resume("fix", n, <status name>)`. Otherwise no step, with the line
        `#<n> is at <status name>, not <Ready name>; /fix only takes Ready bugs.` (pick.sh's line), made by the core:
        `Tracker.pick` is not called, because the pick records a stop there (Facts) and the command changes nothing;
      - at `spec`, `specReview` or `approved`: not covered, C2;
      - at `backlog`, `ready` or `done`: `Tracker.pick("fix", n)`.
   5. **Otherwise** (a story; an epic is refused by the pick with its own line):
      - at `backlog`, `ready`, `spec` or `specReview`: `Tracker.pick("spec", n)`; then at `spec` or `specReview` the
        resume read `Store.resume("spec", n, <status name>)`;
      - at `approved`, `inProgress`, `review` or `done`: `Tracker.pick("next", n)`; then at `inProgress` or `review`
        the spec and `<c>` (decision 8) and the resume read
        `Store.resume("next", n, <status name>, <spec>, <c>)`. Pick exit 8 (closed or at Done): the spec and `<c>`, then
        `Runner.parts(<spec>, <c>)`: `parts 1` is no step with `#<n> is at Done; nothing is left to do.`; `parts <m>`
        with `<m>` at least 2 is the resume read with the name of `board.statuses.done` as the status, whose rows
        decide (N2 refuses a merged last part, U5 is not covered).
   6. The pick's answer: exit 0 at the path's `starts` status is the path's first step, `gate-start`; at a later
      status the resume read follows. Exit 5 is no step with the pick's first line. Exit 8 is as above. Exit 2, or any
      other exit, is exit 2 (decision 9).
   7. The resume read's answer: exit 0: the row lines in order; the step is the entry of decision 4 for the last row
      line, where a `passes` row that is not last hands on; a `by` entry takes its fact (`pullRequestKind` from field 4
      of the `pr` line; `criterion` `none` for `criterion<TAB>-`, else `some`); a row with no entry in `resume.<path>`,
      a `by` fact with no case, or a last row that passes with no `alone` is not covered, C4. Exit 5 is no step with
      its first line. Exit 6 is not covered, C3. Exit 2, or any other exit, is exit 2.

8. **The spec and `<c>` of a story** (as step 2.1 of `/next` finds them). `<c>` is the count of the body's lines
   matching `^- \[[ xX]\] ` between the line `### Acceptance criteria` and the next line that starts `### ` (carriage
   returns removed), the rule of `scripts/prompt.sh`; 0 is not covered, C6. The spec: `Tracker.login()`, then
   `Tracker.comments(n, <login>)`; the last of them whose first line matches `^Spec: (\S+) \(PR #[1-9][0-9]*\)` names
   it (group 1, a path relative to the project's root). Without one: `N` from the milestone's title by
   `iterations.milestonePattern` (`<N>` as `([0-9]+)`, every other character literal, the whole title), then
   `Runner.files(<iterations.specDir>)` (the base branch is the local Runner's to name, decision 10; the core names
   no git key), kept to the base names that match
   `iterations.specPattern` with that `N` (`<slug>` as `(.+)`); exactly one is the spec. No milestone, no match, or
   zero or several files: not covered, C6. The spec is passed to the resume read as the absolute path under the main
   checkout.

9. **The output.** Every line goes to standard output but the usage error; every value from the tracker, the board or a
   script is printed without control characters (C0, DEL, C1).
   - **Line 1**, by exit code:

     | Exit | When | Line 1 |
     |---|---|---|
     | 0 | a step | `Next step of #<n>: <id> on the <path> path (row <row>, <actor>): <does>` |
     | 5 | no step: a refusal, nothing left to do, the grant line | `No step for #<n>: <the line of the pick, the resume read or the core>` |
     | 6 | a state the table does not cover | `Not covered: #<n> is in a state the step table does not cover: <what>. Nothing was started.` |
     | 2 | a usage error | the usage line, on standard error |
     | 2 | Python, the table, a read, the guard | `Stopped: ...` (below) |

     The `Stopped:` lines: the Python line of decision 6;
     `Stopped: engine/steps.json is not a valid step table: <reason>. Nothing was changed.`;
     `Stopped: the next step of #<n> could not be read: <reason>. Nothing was changed.`, `<reason>` being
     `<command> failed: <its first line of standard error, or "exit <c>">`,
     `no answer from <command> within <N> s (<the limit's name>)`, `the answer of <command> is not valid JSON`, or
     `the configuration: <why>`; and `Stopped: the guard refused <command>: <the guard's line>. Nothing was changed.`
   - `<what>` is one of: C1 `it has no card on the board` or `its board status <name> is not one of board.statuses`;
     C2 `it is a bug at <name>, a status the bug path does not take`; C3 the resume read's first line after
     `does not know: ` up to its `. Nothing was changed`; C4 `the resume row <id> of the <path> path is not in the
     table` (or `... ends in <id>, which hands on to no row`, or `... has no case <value> of <fact>`); C6
     `no spec of it is found` or `its body has no criterion under ### Acceptance criteria`.
   - Then, tab-separated: `path<TAB><spec | story | bug | ->` (the path decision 7 chose, also for no step; `-` for
     C1); `status<TAB><key><TAB><name>` or
     `status<TAB>none<TAB><name | no card>`; with exit 0 `step<TAB><id><TAB><row><TAB><actor>`;
     `rows<TAB><the resume read's row ids, space-separated>` or `rows<TAB>-`; then one
     `read<TAB><pick | resume | parts><TAB><line>` per line of each script answer read, in the order read.

   Examples: `Next step of #12: gate-start on the spec path (row 1, code): The gate at the start, before any change.`
   and `Next step of #40: write-tests on the story path (row 20, role:tester): Write the failing tests.`

10. **The interfaces and their local implementations** (criterion 7). `engine/interfaces.py` defines four abstract
    classes with these methods only (the Launcher has none yet); values are plain `str`, `int`, `list` and `dict`:
    - `Tracker`: `issue(n) -> dict` (keys `title`, `state`, `labels`, `milestone`, `body`, `status`), `login() -> str`,
      `comments(n, login) -> list` (the bodies of that login's comments, oldest first), `pick(path, n) -> (int, list)`
      (the exit code and the lines of the pick of a named issue, with no gate; `path` `spec`, `next` or `fix`).
    - `Runner`: `files(folder) -> list` (the paths under that folder on the base branch, as last fetched),
      `parts(spec, c) -> (int, list)`.
    - `Store`: `grant(n) -> str` (`open`, `in-use`, `used` or `none`), `resume(path, n, status, spec=None, c=None) ->
      (int, list)` (where a run of the path stopped: the state a run left).
    - `Launcher`: no method.

    The local implementations in `engine/local/`, one module each (`tracker.py`, `runner.py`, `store.py`), with
    `config.py` and `command.py` beside them and `__init__.py` building them:
    - `config.py` reads the configuration by the base-branch rule of the workflow skill ("The configuration", points 1
      to 5: `git symbolic-ref -q --short refs/remotes/origin/HEAD`, `git show origin/HEAD:.claude/nightmill.json`, then
      `origin/<git.baseBranch>`; the working tree's file only in the fallbacks of points 2 and 3, with their note on
      standard error). It passes the core the configuration as a `dict` and the main checkout's path (the parent of
      `git rev-parse --path-format=absolute --git-common-dir`). Every script and git command runs in the main checkout.
    - `command.py` runs every command the implementations start (decision 11).
    - `Tracker`: `issue` is `gh issue view <n> --json title,state,labels,milestone,body` and
      `gh project item-list <github.projectNumber> --owner <github.owner> --limit 200 --format json` (the item whose
      `content.number` is `<n>`, its value of `board.statusField` as `pick.sh` reads it); `login` is
      `gh api user --jq .login`; `comments` is `gh api repos/<owner>/<repo>/issues/<n>/comments --paginate` kept to
      that login; `pick` is `bash <plugin>/scripts/pick.sh --skill <path> --issue <n> --no-gate`.
    - `Runner`: `files` is `git ls-tree -r --name-only origin/<git.baseBranch> -- <folder>`, the base branch read by
      `config.py`; `parts` is
      `bash <plugin>/scripts/parts.sh --spec <spec> --criteria <c>`.
    - `Store`: `grant` reads `bash <plugin>/scripts/event.sh --read --slots <the record's folder> --form ledger`, the
      folder `<main>/<worktrees.root>/.slots` (with the default `../<name of the main checkout>-wt` as `pick.sh` takes
      it), and answers as `grant_read` of `scripts/lib/grant.sh` sets `GRANT_STATE`: `open` when the issue has a `stop`
      line and, after its last one, a `grant` line whose field 4 is that stop's field 2 and which comes after the
      issue's last `grant-use` line; `in-use`, `used` or `none` otherwise, by the same function (a line counts only with
      11 fields and a stamp `YYYY-MM-DDTHH:MM:SSZ` in field 2); `resume` is
      `bash <plugin>/scripts/resume.sh --skill <next | spec | fix> --issue <n> --status <status> [--spec <spec>
      --criteria <c>]`.

    Only these calls are made. Each `gh` call is limited to `github.ghTimeoutSeconds` (default 60) and each script to
    600 seconds; a call over its limit is stopped and is the read failure `no answer from <command> within <N> s
    (<github.ghTimeoutSeconds | the script limit>)`. The command does not fetch: like `resume.sh`, it reads the last
    fetched state; a caller that wants today's branches runs `git fetch origin` first, as the skills do.

11. **Every command through the guard, and it changes nothing** (criterion 2). `command.py` hands each command, before
    it starts it, to `bash <plugin>/scripts/guard.sh` as the event
    `{"tool_name":"Bash","tool_input":{"command":"<the argument list quoted for the shell>"}}` on standard input, with
    `CLAUDE_PROJECT_DIR` the main checkout and `CLAUDE_PLUGIN_ROOT` the plugin folder, and starts it only on exit 0;
    any other exit is the guard's refusal (decision 9), final, and nothing else is tried. It starts programs by their
    argument list, never through a shell string. The engine writes no file and starts nothing but the calls of decision
    10 and the guard; the scripts keep their own temporary folders. It sets no status, assigns no one, posts no
    comment, changes no label, takes no slot, makes no branch, fetches nothing, appends nothing to the record and
    launches no role. Nothing is started at any exit (criterion 4).

12. **The first code under `engine/`** (0013, "The language" and "Where the code lives").
    - The invariant Bash only becomes, word for word, the text 0013 gives, in `.claude/nightmill.json`, in
      `.github/ISSUE_TEMPLATE/story.yml` and `bug.yml` (rendered with `bash scripts/render-templates.sh --project .
      --force`) and in the variable `bash_only` of `tests/lint.sh`.
    - `CONTRIBUTING.md` and `.claude/CLAUDE.md`: after the sentence of the companion's exception, the sentence
      `The engine in engine/ may use Python 3.9 or later with its standard library and no package
      (docs/decisions/0013-the-engine-carries-out-the-fixed-steps.md).`; the lint's check that both guides name 0011
      checks 0013 too. `.claude/CLAUDE.md`'s Layout gets the line
      `engine           the engine in Python 3 (0013): steps.json (the step table), __main__.py (the command), interfaces.py, table.py, nextstep.py; local/ (the local implementations), tests/`.
    - `tests/test-no-powershell.sh` rule 4 lets `engine/` through as it lets `companion/` through.
    - `tests/check.sh`: `add bash smoke-engine.sh` in the step list; it is skipped, outside CI, with
      `smoke-engine.sh (no Python 3.9 or later)` when none of `python3`, `python` and `py -3` answers a version of at
      least 3.9 (no `sqlite3` needed); the line `lintonly engine/steps.json` of pull request 1 becomes
      `map engine/* lint,smoke-engine.sh`, and `smoke-engine.sh` is added to the map lines of `scripts/pick.*`,
      `scripts/resume.*`, `scripts/parts.*`, `scripts/event.*`, `scripts/guard.*` and `tests/fake-gh.sh`
      (`scripts/lib/*` runs the full check already).
    - **The separation lint**: `tests/test-engine-layout.sh [<root>]`, called from `tests/lint.sh` as the section
      `== the engine's layout (#553)`: (1) no file under `engine/` other than `engine/__main__.py` and the files under
      `engine/local/` imports `local` (`import local`, `from local`); (2) no file under `engine/` other than those under
      `engine/local/` names `skills/`, `agents/`, `hooks/`, `scripts/`, `templates/` or `companion/`, nor `gh`, `git` or
      `claude` as a whole word (`engine/__main__.py` included; a test under `engine/tests/` included); (3) no file under
      `engine/` imports `companion` or a module of it, and no file under `companion/` imports from `engine`; (4) every
      `.py` file under `engine/` is Python, and there is no other language but JSON there. Each break is one `FAIL:`
      line; cases on scratch copies for each rule.
    - `README.md`: in "What is in the plugin" after the row of `companion/`, the row
      `| engine/ | Python 3.9 (decision record 0013), not yet used by a skill: engine/steps.json lists the steps of the spec, story and bug paths; python3 "<plugin>/engine" next-step <n> prints the next step of an issue from its board status, branch, slot and pull requests, or why there is none, and changes nothing. |`;
      in "Developing nightmill" the line
      `bash tests/smoke-engine.sh  # the engine: the step table and next-step against a fake gh and a throwaway repository (needs Python 3.9 or later)`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A file lists the steps of the story, bug and spec paths, with each step's condition, its actor and what it leaves behind | Decisions 1, 2 and 3; decision 5 rule 6 |
| 2 | A command prints the next step of an issue from the board, the branch, the slot and the pull request, and changes nothing | Decisions 6, 7, 9, 10 and 11 |
| 3 | Its answer matches the resume rules of the skills for the cases the skills name | Decisions 4 and 7 (the pick, the resume read and Done), 8 (the spec and `<c>`) |
| 4 | A state the table does not cover is reported, and nothing is started | Decision 9 (exit 6, C1 to C6), decisions 7 and 11 |
| 5 | The lint fails when the table and the status flow of the configuration disagree | Decision 5, rules 2 to 4 |
| 6 | The file is data in a format any program reads, and names no slot, no tool of Claude Code and no `gh` call | Decision 1 (JSON); decision 5, rules 1 and 8 |
| 7 | The command reads the state through the interfaces the decision record names | Decisions 7 and 10; decision 12 (the separation lint) |

## Tests

**`tests/test-step-table.sh`** (new, pull request 1): the rules and cases of decision 5, run by the lint.

- Criterion 1: rule 6 (every 0013 row in the paths it names, the actor kind) and rule 5; the case of a missing row 44 in
  the bug path, of row 21 in the story path and of row 18 as `code`.
- Criterion 5: rules 2 to 4 and their cases (a ninth status in the schema, a config without `approved`, another order,
  `setBy.ready` with `agent`, `status:ready`, `status:specReview` in the story path, a status going down).
- Criterion 6: rule 1 and rule 8 with the cases `a free slot` and `gh pr view`.

**`engine/tests/test_next_step.py`** (new, pull request 2, `unittest`, standard library), the core with fake Tracker,
Runner and Store objects that return canned answers and record every call:

1. The table: `table.load` of the real file passes; a copy with a broken rule 1, 5 or 7 raises the error whose reason
   the `Stopped: engine/steps.json ...` line carries.
2. Every status for a story and a bug (criterion 2): `backlog`, `ready`, `spec`, `specReview`, `approved`,
   `inProgress`, `review`, `done`, each with the pick and resume answers of the Facts, asserting line 1, the `path`,
   `status`, `step` and `rows` lines and the exit code: a Ready story is `gate-start` on the spec path, an Approved one
   `gate-start` on the story path, a Ready bug `gate-start` on the bug path; a Backlog issue is exit 5 with the pick's
   line; a bug at Spec is C2.
3. The resume rows (criterion 3): for each row of decision 4, a canned `resume.sh` answer with that row (and N2a with
   and without a following `N6`/`N8`; N1 with `closing` and with `part`; N9 with `criterion<TAB>3<TAB>4` and with
   `criterion<TAB>-`) gives the step of the table; each refusal row (N2, N3, N4, N10, N7 with exit 5, S3, S7, R3, F2)
   gives exit 5 with its line; Done with `parts 1` gives the Done line and with `parts 3` the resume read.
4. The bug at In progress or Review: with `grant` `open` the pick and the resume read are called; with `none`, `in-use`
   and `used` the grant line, exit 5, and `pick` is never called.
5. Not covered (criterion 4): C1 (no card; the name `Blocked`), C2, C3 (resume exit 6), C4 (a row `N5`; `N6` last; a
   `pr` kind `spec` for N1), C6 (no spec comment and two spec files; a body without criteria): exit 6, the line, and no
   call after the one that decided.
6. The spec and `<c>` (decision 8): the spec comment wins over the milestone; the last matching comment counts; a
   comment `Spec: see below` does not; the milestone `iteration-12` and the files `iteration-12-x.md` and
   `iteration-120-y.md` find `iteration-12-x.md`; `<c>` of a body with 4 criteria, `- [x]` counted, a criterion under
   another `###` not.
7. Control characters in a title and in a pick line are removed in the output.

**`tests/smoke-engine.sh`** (new, pull request 2): it finds a Python of at least 3.9 as `tests/check.sh` does (else prints
`SKIP` and exits 0), compiles every `.py` file under `engine/` with it, runs `python -m unittest discover -s engine/tests`,
and then runs the command end to end in a throwaway project as `tests/smoke-resume.sh` does: a bare `origin.git`, a main
checkout with `.claude/nightmill.json` (`acme`/`widgets`, slots 2) committed and set as `origin/HEAD`, a fake `gh` in
`$tmp/bin` (`tests/fake-gh.sh`) with fixtures in `tests/fixtures/engine/` (the issue, the board listing, the login, the
comments, the pull requests), and a copy of the plugin's `engine/`, `scripts/` and `schema/` whose `scripts/guard.sh` is a
wrapper that logs each event to a file and then runs the real guard.

1. `--help`, usage errors (`next-step`, `next-step 0`, `next-step 1 2`, `next 1`): their lines and exit codes, an empty gh
   log.
2. A Ready story, an Approved story and a Ready bug: `gate-start` on their paths (criterion 2).
3. A story at In progress with a branch and no commit and no slot (`N6`, `N8`): `write-tests`; with the spec found by
   the spec comment and by the milestone (criterion 3).
4. A story at Spec with an open spec pull request (`S1`): `open-pr`.
5. A bug at In progress without a grant: exit 5 and the grant line; with an open grant in the record and its pull request
   open (`F1`): `status-review` (criterion 3).
6. A board status `Blocked`, and a story at In progress with two open pull requests that close it (resume's U1): exit 6
   and their lines (criterion 4).
7. The guard (criteria 2 and 7): the log holds one event per gh, git and script call the command made, each before its
   call, and every call of the fake gh's log has its event; with a guard that refuses every command, exit 2, the
   `Stopped: the guard refused ...` line, and an empty gh log.
8. It changes nothing (criterion 2), for every case of steps 2 to 6: a snapshot before and after each call is the same:
   `git for-each-ref` of every ref, `git stash list`, `git worktree list --porcelain`, `git status --porcelain` of the
   main checkout and each slot, the `cksum` of each file under `<root>/.slots`, and the list of `$TMPDIR` after the
   call; the gh log holds only `issue view`, `project item-list`, `api user`, `api repos/acme/widgets/issues/<n>/comments`,
   `pr list` and `api graphql` queries, never an edit, a comment or a mutation.
9. The grant (decision 10): for each ledger of `tests/fixtures/engine/ledgers/` (no stop; a stop; a stop and its grant; a
   grant of an earlier stop; a grant used; a grant used and a new stop with its grant; lines of 10 fields), the Store's
   answer equals `GRANT_STATE` of `grant_read` (`scripts/lib/grant.sh`, sourced in the test), `none` for empty.

**`tests/test-engine-layout.sh`** (new, pull request 2): rules 1 to 4 of decision 12 on the checkout, with a break case
for each on a scratch copy (a core file with `import local`, a core file naming `scripts/pick.sh`, a test naming `gh`, a
file importing `companion`, a `.rb` file under `engine/`).

**The lint pins that move** (pull request 2): the variable `bash_only` of `tests/lint.sh` and its check that both guides
name 0013; `tests/test-no-powershell.sh` rule 4 and its cases in `tests/test-script-languages.sh` (an engine `.py` file
passes, a `.py` file elsewhere still fails).

- Criterion 2: test_next_step 2; smoke-engine 2 to 5, 7 and 8.
- Criterion 3: test_next_step 3, 4 and 6; smoke-engine 3 to 5.
- Criterion 4: test_next_step 5; smoke-engine 6.
- Criterion 7: smoke-engine 7 (every read goes through the local implementations and the guard); test-engine-layout 1 to
  3; test_next_step uses only the fakes, so the core reads nothing else.

**The issue's Verification, by hand** (not the manual check of `verification.manualCheckPaths`, which does not apply),
after pull request 2 is merged, in a scratch project on a board of its own with an issue at each of the eight statuses
and a bug at Ready and at In progress: run `python3 "<this checkout>/engine" next-step <n>` for each, and compare line 1
with what `/nightmill:spec <n>`, `/nightmill:next <n>` or `/nightmill:fix <n>` prints as its picking line, resume line or
refusal for the same issue; record the table of both in the pull request's "How verified".

## Files touched

Pull request 1:

- `engine/steps.json` (new): decisions 1 to 4.
- `tests/test-step-table.sh` (new): decision 5.
- `tests/lint.sh`: the section `== the step table (#553)`, calling it.
- `tests/check.sh`: the map line `lintonly engine/steps.json`: a change to the table runs the lint, which calls the test.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 159 (#553), part 1 of 2: engine/steps.json lists the steps of the spec, story and bug paths in order, each with the row of decision record 0013 it carries out, its condition, its actor (code or a role) and what it leaves behind, the eight statuses with who sets them, and where each resume row of /spec, /next and /fix goes on. The lint fails when the table and the status flow disagree, when a row of 0013 is missing from a path, or when the table names a slot, a tool of Claude Code or a gh call.`

Pull request 2:

- `engine/__main__.py`, `engine/interfaces.py`, `engine/table.py`, `engine/nextstep.py` (new): decisions 6 to 9 and 11.
- `engine/local/__init__.py`, `engine/local/config.py`, `engine/local/command.py`, `engine/local/tracker.py`,
  `engine/local/runner.py`, `engine/local/store.py` (new): decisions 10 and 11.
- `engine/tests/test_next_step.py` (new), `tests/smoke-engine.sh` (new), `tests/fixtures/engine/` (new),
  `tests/test-engine-layout.sh` (new): Tests.
- `.claude/nightmill.json`, `.github/ISSUE_TEMPLATE/story.yml`, `.github/ISSUE_TEMPLATE/bug.yml`, `CONTRIBUTING.md`,
  `.claude/CLAUDE.md`, `tests/lint.sh`, `tests/test-no-powershell.sh`, `tests/test-script-languages.sh`,
  `tests/check.sh`, `README.md`: decision 12.
- `CHANGELOG.md`, the part 1 bullet replaced by:
  `- Iteration 159 (#553): engine/steps.json lists the steps of the spec, story and bug paths in order, each with the row of decision record 0013 it carries out, its condition, its actor (code or a role) and what it leaves behind, the eight statuses with who sets them, and where each resume row of /spec, /next and /fix goes on; the lint fails when it and the status flow disagree or when it names a slot, a tool of Claude Code or a gh call. python3 "<plugin>/engine" next-step <n>, the engine's first code (Python 3.9, standard library), reads the issue, its board status and, through pick.sh, resume.sh, parts.sh and event.sh, its branch, slot, pull requests and grant, each command handed to the guard first, and prints the next step by the table, why there is none, or that the table does not cover the state; it changes nothing and no skill calls it yet. The invariant Bash only names the engine.`

## Pull requests

1. The step table `engine/steps.json` and its lint (criteria 1, 5, 6)
2. The command `engine next-step`, its interfaces and local implementations, its tests, and the invariant and layout rules of the first engine code; closes the issue (criteria 2, 3, 4, 7)

## Risks

- **The table and the skills drift.** The skills still carry the steps in prose until #560; a change to a skill's order
  that forgets the table is not caught by any check. The resume map is pinned by rule 7 against the resume rows, and
  the row map against 0013 by rule 6; the order within a path is checked only by reading.
- **The row map in the test copies 0013.** Moving a step between code and a role then needs the record, the table and
  the test changed together, which is what 0013 asks.
- **A guard per command** adds one bash process per read, about ten for a resumed story, slow in Git Bash; the command
  is run once per issue.
- **Git Bash paths.** The engine hands paths to bash scripts and compares them in the form git prints; the macOS and
  Git Bash jobs run by hand before pull request 2 merges.
- **A stale fetch.** The command reads the last fetched state, as `resume.sh`; its help line and the README say so.
- **The check is over its budget.** The lint section reads one file; smoke-engine is one new step of Python tests and
  about ten end-to-end calls.

## Size estimate

L: pull request 1 about 550 lines (`engine/steps.json` about 250, `tests/test-step-table.sh` about 280, the rest 20);
pull request 2 about 1,700 (the core about 400, the local implementations about 350, `test_next_step.py` about 450,
`smoke-engine.sh` about 350 with 80 of fixtures, `test-engine-layout.sh` about 100, the invariant, README, guides and
check lines about 50). About 2,250 changed lines in two pull requests.

## Not done

- No step is run (the story's Out of scope): no `next`, `fix` or `spec` path of the engine, no Launcher, no state file
  of the engine; `when`, `back`, `ends` and `any` are data for #555 to #557 and the command does not evaluate them.
- No skill, agent, hook or script changes; no skill calls the command, and `drive.sh` does not.
- The command does not fetch, and does not record the stop that `pick.sh` records for a bug whose granted run died
  (iteration 148, decision 9): it reports the refusal and changes nothing.
- At Approved the answer is `gate-start` even when a later check of the path (the body edited after the spec comment,
  the approval check) will refuse the story; those are steps 6 and 7 of the story path, not the next step.
- The check for an issue closed too early is not repeated: a closed story in several pull requests is decided by the
  resume read's rows (N2, U5).
- The steps of `/fix all`, `/story`, `/bug`, `/triage`, `/retro` and the driver are not in the table.
- The decision record 0013 is not edited.

## Left

- **"Names no slot"** is read as: no slot number, no slot path and not the word `slot`; where a step needs a place to
  work, the table says `workspace`, the Runner's word for what the local implementation calls a slot (decision 5 rule
  8). The maintainer may allow the word.
- **F3, F4 and N7 resume at the step `resume`** (decision 4), not at the code review or the fixer that the resume line
  names for F3 and F4: `/fix` chooses between them (point 4 of "The files of the stopped run") only after it set files
  aside. The maintainer may prefer the resume line's step.
- **0013 says its table is the rule until #553 makes it the file the engine reads.** This spec does not edit the record;
  the file and the record's table now say the same, pinned by rule 6. Whether the record should point at the file as
  the rule from here on is the maintainer's call.
