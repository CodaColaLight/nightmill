# Iteration 155: Spec review is set only once the spec pull request is merged with its checks passed, and every document says so

Status: delivered in iteration 155 (#275)

Story #275, epic #107. Today `/spec` sets Spec review right after it opens the spec pull request and enables auto-merge,
so a story whose spec pull request is red, still open or held back by a blocking finding stands at Spec review, the
status the README and the workflow skill call "merged; waiting for the maintainer", and a person can approve a spec
that never landed, while `approval.sh --by-rule` refuses the same state. This iteration gives Spec review one meaning,
*the spec pull request is merged into the base branch and its checks passed*, makes `step.sh` refuse to set Spec review
before that holds (one check in `approval.sh`, shared with `--by-rule`), makes `/next` check the same state for every
approval it finds, moves a story that an earlier version left at Spec review back to Spec when its spec has not landed,
makes the companion's page say so, and records the meaning in decision record 0014. The files that change:
`scripts/approval.sh`, `scripts/step.sh`, `scripts/lib/lines.txt`, `skills/spec/SKILL.md`, `skills/spec/resume.md`,
`skills/spec/extra-round.md`, `skills/next/SKILL.md`, `skills/workflow/SKILL.md`, `README.md`, `companion/tasks.py`,
`companion/page.py`, `docs/decisions/0014-spec-review-means-the-spec-landed.md` (new),
`docs/decisions/0007-approved-is-read-from-the-board-status-change.md` (its `Status:` line),
`tests/test-spec-review-meaning.sh` (new), `tests/check.sh`, `tests/smoke-approval.sh`, `tests/smoke-step.sh`,
`tests/smoke-companion.sh`, `tests/test-step-calls.sh`, `tests/fixtures/lines/today.txt` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: a change to the status flow or who sets a status.

- *A change to the status flow or who sets a status*: yes. The eight statuses, their order and who sets each stay (the
  agent sets Spec review, only the maintainer or `approval.sh --by-rule` sets Approved), but the meaning of Spec review
  and the moment the agent sets it change, and `/next` reads one more condition before it accepts an approval. That is
  a rule of the fixed flow, so decision record 0014 records it (criterion 5), and the story waits for the maintainer's
  approval.
- *A new, renamed or removed config key*: no. `board.statuses.specReview` keeps its name and meaning as the label of
  the status.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` applies: files under `skills` change (`skills/spec/SKILL.md`,
`skills/spec/resume.md`, `skills/spec/extra-round.md`, `skills/next/SKILL.md`, `skills/workflow/SKILL.md`). No path
under `agents`, `hooks`, `.claude/` or `.github/` changes. Two scripts change (`approval.sh`, `step.sh`): each gets
smoke steps in `tests/smoke-approval.sh` and `tests/smoke-step.sh`, bash only, run in bash on Linux and macOS and in Git
Bash on Windows; the new test is bash too. The companion change is Python under `companion/` (decision 0011).

## Facts this rests on

Read on branch `spec/155-spec-review-landed` at 5011347 on 2026-12-31.

- **The order in `/spec` today.** `skills/spec/SKILL.md` step 4 opens the pull request and runs `gh pr merge <pr>
  <git.mergeFlags>` (not when a blocking finding is open); step 5 sets Spec review with `step.sh`, posts
  `Spec: <path> (PR #<pr>). Waiting for approval.`, removes `labels.needsSpec`, and only then watches the checks; step 6
  runs `approval.sh --by-rule` and shows the spec "for approval". A red check, a watch out of time and a withheld
  auto-merge all end at Spec review.
- **The documents disagree today.** `README.md` (the flow table): Spec review "The spec is merged as a docs PR; waiting
  for the maintainer", set by "the agent". `skills/workflow/SKILL.md` (the flow table): "The spec is written and
  merged; waiting for the maintainer", set by "the agent, when the spec PR is open". `skills/spec/resume.md` row R1 and
  `skills/spec/extra-round.md` assume a story at Spec review with its pull request open. `companion/page.py`
  (`waiting_list`) and `companion/tasks.py` (`waits_for_approval`) show every open story at Spec review as waiting for
  "your approval".
- **`approval.sh --by-rule`** (decisions 0009 and 0012) checks, as its conditions 9 and 11, that the spec pull request
  named by the last spec comment of its login is MERGED into the base branch (waiting at most 18 rounds of
  `NIGHTMILL_APPROVAL_PAUSE`, default 10 s, for an auto-merge that is on and green) and that the `statusCheckRollup`
  state of its last commit is `SUCCESS`; between them it checks the author, the editor and the `## Review` section.
- **`/next`'s approval check** (`skills/next/SKILL.md`, **The approval**) reads the board change (`approval.sh`), then
  the label and the review of 0006; none of these routes looks at the spec pull request's state.
- **`step.sh`** sets one of five statuses, Spec review among them, with exit codes 0 to 6.
- **The driver** (`scripts/drive.sh`, `spec_finished`) counts a story as "spec written" at Spec review or later and takes
  it out of the spec queue then; a `/spec` run that ends with a `Stopped:` line and the story at Spec counts as blocked.
- **The companion's items** carry the state of the linked pull request (`open`, `draft`, `merged`, `closed`; `sync.py`
  `pull_state`), but not its checks.
- **Numbers.** The newest decision record is 0013; this one is 0014.

## Decisions

1. **The meaning.** Spec review means: *the spec pull request is merged into the base branch and its checks passed;
   waiting for the maintainer's approval* (or for `approval.sh --by-rule`). "Its checks passed" is the
   `statusCheckRollup` state `SUCCESS` of the pull request's last commit, the state `--by-rule` already reads. The fixed
   phrase `spec pull request is merged into the base branch and its checks passed` stands verbatim in the README's flow
   table, the workflow skill's flow table, step 5 of the spec skill, the companion's page and decision record 0014
   (criteria 4 and 6). Chosen over "the spec pull request is open" because the issue's goal is that the board shows a
   spec as waiting only when it really is, and because the rule of `--by-rule` already reads that state.
2. **The landed check, one function.** `approval.sh` gets the mode `--landed`:
   `approval.sh --issue <n> --landed [--pr <pr>]`, exclusive with `--by-rule` and `--marked`; `--pr` only with
   `--landed`. Without `--pr` the pull request is the one named by the last comment of the script's login that starts
   `Spec: <path> (PR #<pr>).`, the comment `--by-rule` reads. It runs the code of condition 9 without the author and
   editor checks (state, the wait for an auto-merge that is on and green, at most 18 rounds of the same pause, the base
   branch), then the code of condition 11 (the rollup is `SUCCESS`). Those two parts become two functions of
   `approval.sh` that `--by-rule` and `--landed` both call; `--by-rule` keeps its order of conditions and its reason
   texts unchanged. It changes nothing on GitHub. Its lines, one on standard output, none on standard error:
   - exit 0: `Landed: the spec pull request #<pr> of #<n> is merged into <base> and its checks passed.`
   - exit 5: `The spec of #<n> has not landed: <reason>.`, `<reason>` the text the shared function gives (for example
     `PR #<pr> is OPEN, not merged`, `the checks of PR #<pr> are FAILURE, not SUCCESS`), or
     `no comment of <login> names its spec pull request` without `--pr`;
   - exit 4: `Stopped: approval.sh could not check whether the spec of #<n> landed: <what>: <gh's first line>.`;
   - exit 2: a usage error or a configuration that cannot be read (standard error only).
3. **`step.sh` refuses Spec review before it holds.** `step.sh` gets `--pr <pr>` (a whole number 1 to 999999999). With
   `--status` equal to `board.statuses.specReview`, `--pr` is required (else a usage error, exit 2, before any call), and
   after the gate and the report, before any board call, it runs `approval.sh --issue <n> --landed --pr <pr>` from its own
   folder. Exit 0: the status is set and read back as today. Any other result: nothing is set, its line is
   `approval.sh`'s line (or `Stopped: the landed check of #<n> could not run: <first line of its answer>.` when it printed
   none), and the new exit code is **7**. `--pr` with any other status is a usage error. So every way through the step
   table (a session, the engine's row 13 of 0013) sets Spec review only at the point decision 1 names (criterion 2).
4. **The new order of `/spec` step 5.** (a) Watch the checks, as today, when auto-merge is on. (b) The landed call:
   `step.sh --issue <n> [--slot <s>] --status "<board.statuses.specReview>" --pr <pr>`. (c) Exit 0: post the spec comment
   (with its blocking tail when a blocking finding is open, as today) and remove `labels.needsSpec`, then step 6. Exit 7:
   the story stays at Spec; no comment is posted, the label stays; print the step's line and
   `line.sh spec.not-landed n=<n> spec=<board.statuses.spec>`, a new fixed line:
   `Stopped: #{n} stays at {spec}: it waits for approval only once its spec pull request is merged into the base branch and its checks passed.`
   Then step 6. Another exit stops as a failed step call does today. A withheld auto-merge (blocking finding open) skips
   (a) and gets exit 7 at (b), unless the maintainer merged it by hand. So the paragraph **After the last review: the
   `## Review` section** of the spec skill loses its "the story still goes to Spec review, with the comment of the
   numbered step 5 above"; in its place:
   `the story stays at Spec: the landed call of step 5 sets Spec review only once the spec pull request is merged into the base branch and its checks passed, which a pull request without auto-merge reaches only when the maintainer merges it by hand.`
5. **Step 6 when the spec has not landed.** The call of `approval.sh --by-rule` runs only when the status is Spec review
   (after exit 0 of the landed call); otherwise it is not made and nothing is printed for it. The stop message does not
   show the spec as waiting for approval: it carries the `Decisions` and `Left` lines, the not-landed lines, and, with a
   blocking finding open, the message of **When the rounds are used up** as today. The sentences on the maintainer's
   approval are said only after exit 0.
6. **Check fix rounds, the extra round, the granted round** run at Spec now (the pull request is open, so the story has
   not reached Spec review). "The checks of the spec pull request": green or out of time goes to the landed call of step
   5, then step 6. `extra-round.md` step 5: with auto-merge on, step 5 (the watch and the landed call); its "status stays
   Spec review" (three places) becomes "the status is set only by the landed call of step 5; otherwise it stays Spec".
   The split paragraph of step 3 says "(status Spec, the spec pull request open)", and the line
   `spec.split-comment-closing-review` becomes
   `The maintainer decides. #{issue} stays at Spec; the spec pull request #{pr} is not changed by this proposal.` (its
   key stays). The hand-over's "The status stays Spec review" becomes "The status stays Spec".
7. **A story an earlier version left at Spec review.** Rows R1 and R2 (`resume.md`) first make the landed call read-only:
   `approval.sh --issue <n> --landed --pr <pr>`. Exit 0: the row goes on as today; its comment of step 5 when missing
   and the label removal are made only then. Exit 5: after **The claim** (with `<expected>` Spec review) set the status
   back with `step.sh --issue <n> [--slot <s>] --status "<board.statuses.spec>"`, print the landed line, and go on as row
   S1 (R1) or S2 (R2). Exit 4 or another failure: print its line and stop, changing nothing. `resume.sh` and its rows do
   not change. The agent already sets Spec, so no one sets a status they did not set before.
8. **The rule for a person's approval: the same state.** In `/next`, **The approval**, after an approval is found by any
   route (the board, the label, the review, by rule, with approval off) and before the claim, step 4:
   `approval.sh --issue <n> --landed` (the pull request from the spec comment, no `--pr`). Exit 0: go on. Exit 5: print
   its line and `line.sh next.spec-not-landed n=<n>`, a new fixed line:
   `Stopped: #{n} is at Approved, but its spec has not landed. Nothing was changed; once the spec pull request is merged into the base branch and its checks passed (a failed check can be run again), run /next {n} again.`
   Exit 4, another failure, a denied call or no line: `line.sh next.landed-not-checked n=<n> answer=<the first line of the answer>`,
   a new fixed line: `Stopped: whether the spec of #{n} landed could not be checked: {answer}. Nothing was changed.`
   A story found at In progress, Review or Done is not checked, as today. Who sets Approved does not change (out of
   scope); `/next` only refuses to implement an approval of a spec that has not landed, as `--by-rule` refuses to set
   one (criterion 3).
9. **The companion's page.** `waits_for_approval` (after the slot case): when the item's linked pull request is not
   `merged`, the cell is `not ready for approval: its spec pull request is <state>, not merged`, or
   `not ready for approval: no spec pull request was found` without one; otherwise as today. Under the heading
   `Waiting for approval` the page has one paragraph, with approval on and off:
   `A story waits here for your approval once its spec pull request is merged into the base branch and its checks passed (decision 0014).`
   The page does not read checks (the sync copies none); a merged pull request with red checks at Spec review can come
   only from a person's board edit or an earlier version, and R1 and R2 move it back (decision 7).
10. **The documents.** README flow table, Spec review row: `The spec pull request is merged into the base branch and its checks passed; waiting for the maintainer`
    | `the agent, only once that holds`. The workflow skill's flow table: the same Meaning cell, and Who sets it
    `the agent, through step.sh, only once that holds`. The workflow skill's **The approval** gets one sentence: the
    maintainer approves a story at Spec review, whose spec pull request is merged into the base branch and its checks
    passed, and `/next` checks that state for every approval it finds (`approval.sh --landed`) and stops when it does not
    hold. **Approved by rule** names the same phrase for the merged and checks conditions (their order unchanged). The
    README's `/nightmill:spec` row says it sets Spec review once the spec pull request is merged into the base branch and
    its checks passed; the rows of `scripts/approval.sh` and `scripts/step.sh` name `--landed` and `--pr`.
11. **Decision record 0014**, `docs/decisions/0014-spec-review-means-the-spec-landed.md`, dated 2026-12-31, status
    `accepted by the maintainer's approval of the spec of iteration 155 (#275)`, `Amends: 0007, what /next reads before
    it accepts an approval`. It states decisions 1, 3, 7 and 8 as rules and keeps the flow: the eight statuses, their
    order and who sets each stay; the conditions of 0009 and 0012 stay and share the state. 0007's `Status:` line gets
    `; amended by 0014 (the spec must have landed)`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A spec whose pull request has failing checks is not presented as ready for approval | Decisions 3, 4, 5, 7 and 9 |
| 2 | `/spec` sets Spec review only at the point the chosen rule names, and the spec says which | Decisions 1, 3, 4 and 6 |
| 3 | The rule for a person's approval and the conditions of `approval.sh --by-rule` name the same state of the spec pull request | Decisions 2, 8 and 10 |
| 4 | The README, the workflow skill, the spec skill and the companion's page state the same meaning of Spec review | Decisions 1, 9 and 10 |
| 5 | A decision record records the chosen meaning and the status flow it keeps | Decision 11 |
| 6 | A test fails when those documents disagree | Decision 1; Tests, criterion 6 |

## Tests

- Criterion 1: `tests/smoke-step.sh`, new steps with the smoke's fake gh answering the pull request query:
  `--status "Spec review" --pr 7` with the pull request OPEN and auto-merge off gives exit 7, the line
  `The spec of #<n> has not landed: PR #7 is OPEN, not merged.` and no `item-edit` call; MERGED with rollup FAILURE gives
  exit 7 and no `item-edit`; MERGED with SUCCESS sets the status (one `item-edit`) and exits 0. `tests/smoke-companion.sh`:
  a story at Spec review whose linked spec pull request is `open` shows `not ready for approval: its spec pull request is open, not merged`,
  one with a `merged` one shows `your approval`.
- Criterion 2: `tests/smoke-step.sh`: `--status "Spec review"` without `--pr` is exit 2 before any gh call; `--pr` with
  `--status Spec` is exit 2. `tests/test-step-calls.sh`: the step call of `/spec` step 5 for Spec review carries
  `--pr <pr>`, and `resume.md` R1 and R2 name `approval.sh --issue <n> --landed --pr <pr>` and the step call back to
  `board.statuses.spec`.
- Criterion 3: `tests/smoke-approval.sh`, new steps (`NIGHTMILL_APPROVAL_PAUSE=0`): `--landed --pr 7` with MERGED into
  the base and SUCCESS exits 0 with the landed line; with FAILURE exits 5 and its reason is the same text `--by-rule`
  prints for the same pull request (`the checks of PR #7 are FAILURE, not SUCCESS`); OPEN with auto-merge off exits 5
  with `PR #7 is OPEN, not merged`, the same text as `--by-rule`; merged into another branch exits 5 with
  `PR #7 was merged into <x>, not <base>`; without `--pr` and no spec comment exits 5 with the no-comment reason;
  `--landed --by-rule` and `--pr` without `--landed` are exit 2. The existing `--by-rule` steps pass unchanged.
- Criterion 4 and 6: `tests/test-spec-review-meaning.sh` (new, listed in `tests/check.sh` with `add bash` and in the
  `map` lines of `README.md`, `skills/workflow/*`, `skills/spec/*` and `companion/*`), grep only, no gh:
  1. each of `README.md`, `skills/workflow/SKILL.md`, `skills/spec/SKILL.md`, `companion/page.py` and
     `docs/decisions/0014-spec-review-means-the-spec-landed.md` contains the phrase
     `spec pull request is merged into the base branch and its checks passed`; in the README and the workflow skill it
     stands in the table row that starts `| Spec review |`;
  2. none of those files nor `skills/spec/resume.md` and `skills/spec/extra-round.md` contains
     `merged as a docs PR`, `when the spec PR is open`, `The spec is written and merged`, `stays Spec review` or
     `still goes to Spec review`;
  3. the workflow skill's **The approval** and **Approved by rule** paragraphs both contain the phrase, and
     `skills/next/SKILL.md` contains `approval.sh --issue <n> --landed`;
  4. run with a root whose README row says something else (a copy in a temporary directory, the row edited), it fails
     and names the file.
- Criterion 5: `tests/test-spec-review-meaning.sh` part 1 above, and it checks that the record has the lines `Date:`,
  `Status:` and `Amends:` and names `0007`.
- The fixed lines: `tests/fixtures/lines/today.txt` gets the cases of `spec.not-landed`, `next.spec-not-landed` and
  `next.landed-not-checked`, and the new text of `spec.split-comment-closing-review`, so `test-fixed-lines.sh` and
  `test-lines-today.sh` stay green.
- The manual check: in a project with `claude --plugin-dir <this checkout>`, run `/spec <n>` on a Ready story with a
  check that fails on the spec pull request: the story stays at Spec, no `Waiting for approval.` comment is posted and
  the run ends with the two not-landed lines; run the failed check again until green, then `/spec <n>`: it resumes at
  S1, the landed call passes, the board shows Spec review and the comment is posted. Set a story with an unmerged spec
  pull request to Approved by hand and run `/next <n>`: it stops with `next.spec-not-landed` and changes nothing.

## Files touched

- `scripts/approval.sh`: the mode `--landed [--pr <pr>]`; conditions 9 (without author and editor) and 11 as two
  functions shared with `--by-rule`; the header names the mode and its lines.
- `scripts/step.sh`: `--pr <pr>`, required with Spec review; the landed call; exit 7; header and usage line.
- `scripts/lib/lines.txt`: `spec.not-landed`, `next.spec-not-landed`, `next.landed-not-checked`; the new text of
  `spec.split-comment-closing-review`.
- `skills/spec/SKILL.md`: step 5 in the order of decision 4 with the phrase of decision 1; the paragraph **After the
  last review: the `## Review` section** (the withheld auto-merge) as decision 4; step 6 as decision 5; "The checks of
  the spec pull request", the split paragraph and the hand-over as decision 6.
- `skills/spec/resume.md`: R1 and R2 as decision 7.
- `skills/spec/extra-round.md`: as decision 6.
- `skills/next/SKILL.md`: step 4 of **The approval**, decision 8.
- `skills/workflow/SKILL.md`: the flow table's Spec review row, **The approval**, **Approved by rule** (decision 10).
- `README.md`: the flow table's Spec review row, the `/nightmill:spec` row, the rows of `scripts/approval.sh` and
  `scripts/step.sh`.
- `companion/tasks.py`: `waits_for_approval` (decision 9).
- `companion/page.py`: the paragraph under `Waiting for approval` (decision 9).
- `docs/decisions/0014-spec-review-means-the-spec-landed.md`: new (decision 11).
- `docs/decisions/0007-approved-is-read-from-the-board-status-change.md`: its `Status:` line.
- `tests/test-spec-review-meaning.sh`: new. `tests/check.sh`: its `add` line and its `map` entries.
- `tests/smoke-approval.sh`, `tests/smoke-step.sh`, `tests/smoke-companion.sh`, `tests/test-step-calls.sh`,
  `tests/fixtures/lines/today.txt`: the steps and cases of Tests.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 155 (#275): Spec review means that the spec pull request is merged into the base branch and its checks passed. step.sh sets it only then (approval.sh --landed, the check --by-rule shares), so /spec leaves a red, open or held-back spec at Spec; a story an earlier version left at Spec review goes back to Spec when its spec has not landed; /next refuses any approval of a spec that has not landed; the README, the workflow and spec skills and the companion's page say the same, and decision record 0014 records it.`

## Risks

- **Stories wait longer at Spec.** A spec pull request whose checks stay red or out of time now leaves the story at
  Spec, where the driver keeps it in its spec queue and may run `/spec <n>` again (row S1), as for any `/spec` run that
  stops at Spec today; the stop record, the grant and the limits bound it.
- **A merged pull request with red checks** (merged by an admin past a red check) never lands by this rule; the way out
  is to run the failed checks again on its last commit, which the `next.spec-not-landed` line says.
- **Slower step call.** The landed call may wait up to 18 pauses (180 s by default) for an auto-merge, as `--by-rule`
  does; the skill keeps the shell tool's timeout of 600000 ms for it.
- **Stories in flight at the upgrade** at Spec review with an open pull request are moved back to Spec by R1 the next
  time `/spec <n>` runs; until then the companion's page shows them as not ready (decision 9).
- **The by-rule order.** Splitting conditions 9 and 11 into functions must keep `--by-rule`'s order and texts; the
  existing smoke steps of `--by-rule` guard that.

## Size estimate

L: about 480 changed lines. `approval.sh` 70, `step.sh` 30, `lines.txt` 4, `skills/spec/SKILL.md` 35, `resume.md` 12,
`extra-round.md` 8, `skills/next/SKILL.md` 15, `skills/workflow/SKILL.md` 10, `README.md` 8, companion 15, decision
record 0014 45 and 0007 1, `test-spec-review-meaning.sh` 90, smoke and call tests 130, fixtures 6, `check.sh` 5,
CHANGELOG 1.

## Not done

- Who sets Approved does not change (out of scope); no guard rule is added for a person's board edit.
- `scripts/drive.sh`, `scripts/resume.sh`, `scripts/status.sh` and `scripts/dashboard.sh` do not change: they read the
  board status, whose meaning is now the landed one.
- The companion does not copy or show the checks of a pull request.
- The text of the spec comment `Spec: <path> (PR #<pr>). Waiting for approval.` and of `spec.every-step-done` do not
  change; only the moment of the comment moves.
- The engine of 0013 is not built here; its row 13 reaches Spec review through `step.sh` and so keeps this rule.
- No config key is added, renamed or removed.

## Left

- The choice of meaning (merged with its checks passed, decision 1) is the writer's; the issue leaves it to "the chosen
  rule". The other choice, Spec review as "the spec pull request is open, waiting for its merge", would keep the order of
  `/spec` and change only the documents, the page and `/next`, but the board would still show a red spec at Spec review.
