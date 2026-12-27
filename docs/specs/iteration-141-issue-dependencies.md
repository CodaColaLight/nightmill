# Iteration 141: an issue names the issues it depends on, and no run starts it before they are Done

Status: delivered in iteration 141 (PR #698)

Story #521, epic #518. An issue says what it depends on with a line `Depends on: #12, #14` in its body or with GitHub's
own "blocked by" relation. `scripts/pick.sh`, which `/spec`, `/next`, `/fix` and the driver all pick with, leaves out an
issue that still waits and names what it waits for; `/nightmill:status` shows the same. One new library,
`scripts/lib/deps.sh` with `scripts/lib/deps.awk`, holds the rule for both. The other files that change are under "Files
touched".

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. No status is set because of a dependency.
- *A new, renamed or removed config key*: no.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` applies: files under `skills` change. Its steps are under "Tests".

The scripts are bash and awk and run on Linux and macOS and in Git Bash on Windows. The smoke steps are new cases in
`tests/smoke-pick.sh`, `tests/smoke-status.sh` and `tests/smoke-drive-stuck.sh`.

## Facts this rests on

Read on this branch at 37ac6d5, and run against this project's board, on 2026-12-27.

- All four callers pick through `scripts/pick.sh`. The driver calls it with `--from`, which today makes no `gh` call
  (iteration 114, decision 9).
- GraphQL gives `Issue.blockedBy`. One request for 100 issues with their body, `blockedBy` and board status cost 2
  points of the 5000 an hour.
- A request that names an issue that does not exist, or a pull request's number, answers with the other issues, `null`
  for that one and an error of type `NOT_FOUND`; `gh` then exits 1.
- **An archived card keeps its last status.** Of the newest 100 issue numbers, 18 closed as completed are archived at
  Review and 53 at Done; #519, which #520 needs, is one of the 18. The board listing leaves archived cards out.
- `Flag` in the table of `/status` is always empty at Backlog, Ready, Spec review and Approved.
- No issue on the board has a line `Depends on: ...` or a "blocked by" relation. 16 have a sentence such as
  `Depends on #520 and #521.` inside a paragraph.

## Decisions

1. **The form.** A dependency is read from two places, and the two lists are joined:
   - **The body**: every line that is exactly `Depends on: #<n>`, with more numbers as `, #<n>`. It starts at the
     beginning of the line, in this spelling; blanks and a carriage return at its end are ignored. `<n>` has 1 to 9
     digits and does not start with 0. A body may have several such lines. A line inside a fenced code block (``` or
     `~~~`) is not read. Nothing else in the body counts, a sentence such as `Depends on #12.` included, and neither do
     comments: an issue's text is data.
   - **GitHub's relation**: `blockedBy` of the issue, its first 50 entries, those of the same repository only.

2. **When a dependency is done.** One of these holds:
   - its card on the project, archived or not, is at `board.statuses.done`;
   - its card is archived, or it has none on the project, and the issue is closed as completed. Without this rule an
     issue archived at Review would block for ever (Facts).

   Every other dependency is open. A closed issue whose card is still on the board at another status is open: the status
   is what counts there. The field name comes from `board.statusField`.

3. **Which issues wait.** An issue *waits* when it has at least one open dependency, or one that does not exist as an
   issue of the repository. It is described by one text, the dependencies in ascending order:

   `#<n> waits for #<a> (<status>), #<b> (not on the board), #<c> (no such issue)`

   `(not on the board)` stands for an open dependency with no card or an archived one, `(no status)` for a card without
   one. Status names are printed without control characters.

4. **A circle.** The dependencies of an open dependency are read too, and so on, until nothing new is open. When an issue
   can be reached from itself, an issue that names itself included, its text ends with the shortest such path, the lowest
   number first when two are equally short:

   `#12 waits for #14 (Ready); circle of dependencies: #12 > #14 > #12`

   Every issue in the circle waits. An issue that only leads into one waits as in decision 3, without the path. A done
   issue is not followed, so it ends a circle.

5. **Reading.** `deps_read <file> <n>...` in `scripts/lib/deps.sh` writes one line `<n>` TAB `<text>` per given issue
   that waits, and nothing for the others. It reads from GitHub, not from the board listing, so a dependency past the 200
   items is found.
   - One `gh api graphql` query, through `gh_call`, reads up to 50 issues: state and its reason, body, `blockedBy`, and
     the cards with archived ones included. It is repeated for each further level, and each issue is read once. No
     issue given means no call.
   - An answer is good when it has the repository and every error in it is `NOT_FOUND` for one of the issues asked. A
     given issue that is not found there does not wait: today's steps deal with it.
   - Anything else is a failure, and so is a walk of more than 500 issues. It is never taken as "no dependencies".

6. **The pick without a number.** `pick.sh` finds the candidates as today, reads their dependencies, and drops those that
   wait before it ranks. So `K` in the reason, the tie and `--all` count only issues that can start.
   - Each dropped issue gives one line on standard error, in ascending order: `Not started: <text>.` The skills already
     print that stream.
   - Nothing left, with at least one dropped, is exit 5 with one line on standard output:
     `No <status> <story | bug> can start: <h> waiting for other issues.` With issues left out by `--except`, it ends
     `<h> waiting for other issues, <k> left out by --except.`
   - With `--porcelain` a dropped issue is instead a record on standard output, before the others: `held`, `<n>`,
     `<status>`, `<priority>`, `<text>`, joined by TAB. `none` keeps its count, the issues left out by `--except`.

7. **A named issue.** At the status the skill starts from (Ready for `/spec` and `/fix`, Approved for `/next`), and after
   all of today's refusals, `pick.sh` reads the dependencies. When the issue waits it prints `Not started: <text>.` on
   standard output and exits 5, before the picking line, the gate and the claim, so nothing is changed.

   At Spec, Spec review, In progress and Review, and for exit 8, it does not look: the issue was started before, and the
   run finishes work that exists. See "Left".

8. **A failed read** is exit 2: `Stopped: the dependencies could not be read: <reason>. Nothing was changed.`, the reason
   being the first line `gh` wrote, `gh_call`'s timeout line, or `more than 500 issues`. The driver ends its run there,
   as when the board cannot be read.

9. **Without dependencies nothing changes**: the same issue, the same lines, the same exit code. The only difference is
   one more `gh` call when there is a candidate. This amends iteration 114: `--from` still makes no call for the board,
   but the driver's pick now asks for the dependencies.

10. **The driver.** It takes its picks from the records as today.
    - A `held` issue does not count as tried, so a later round starts it once its dependencies are Done.
    - It prints `drive: not started: <text>` once per run for each different text.
    - When neither pick finds anything and some issue is held, the run ends with exit 0 and the reason
      `nothing can start: every Ready bug and Approved story left waits for other issues`, or, with tried ones too,
      `nothing new to pick: every Ready bug and Approved story left was tried in this run or waits for other issues`.
      It does not stay to wait for a merge.
    - The summary gets one line after "Not run by the driver": `Waiting for other issues: <text>; <text>.`, from the last
      pick of each kind. Without a held issue there is no such line.

11. **`/nightmill:status`.** For every item it shows at Backlog (with `--all`), Ready, Spec review or Approved,
    `status.sh` asks `deps_read` once, and an item that waits has its text without the leading `#<n> ` in the Flag cell:
    `waits for #9 (In progress)`. The porcelain and JSON forms carry it in the same cell, with no new field. An item at
    another status shows nothing: its work has started. A failed read ends `status.sh` with exit 2, as its other `gh`
    calls do, the rate-limit line included.

12. **The skills.**
    - `skills/workflow/picking.md` gets a paragraph **Dependencies**: decisions 1, 2 and 7 in short, and that the pick
      call applies them. Its list of exit codes says that exit 5 also covers an issue that waits.
    - `skills/spec/SKILL.md`, `skills/next/SKILL.md` and `skills/fix/SKILL.md` name the new refusal among the lines of the
      pick call.
    - `skills/fix/batch.md`: a bug that waits is not in the waiting list. Each new `--all` call may bring it in. The bugs
      the last call named as waiting are listed in the final table as `not started`, with their text as the reason.
    - `skills/workflow/parallel.md`: the bullet on waiting for a dependency points to **Dependencies**.
    - `skills/status/SKILL.md`: a `waits for` flag is not stale. The item starts by itself when the issues named are Done;
      one with `no such issue` or a circle is for the maintainer to correct in the issue. An Approved item that waits is
      not listed as waiting for a worker.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A dependency is read from the issue, in one documented form, and from GitHub's own blocked-by relation where it is set | Decisions 1, 2, 5 and 12; the README |
| 2 | `/next`, `/spec`, `/fix` and the driver skip an issue with a dependency that is not Done and name the open one | Decisions 3, 6, 8 and 10 |
| 3 | An issue named by number with an open dependency is refused with the same line, and nothing is changed | Decision 7 |
| 4 | A dependency on an issue that does not exist, or a circle of dependencies, is reported and the issues in it are not started | Decisions 3 and 4 |
| 5 | `/nightmill:status` shows for each waiting item which issues it waits for | Decision 11 |
| 6 | An issue without dependencies is picked exactly as today | Decision 9 |

## Tests

The fake `gh` of each test answers the new query from a small fixture of issues.

- Criterion 1, `tests/smoke-pick.sh`:
  - *dependency form*: one number, several, two lines, and a carriage return at the end are read. A sentence, a list
    item, a quote, another spelling, a line in a fenced block and `#0` are not.
  - *dependency relation*: a `blockedBy` entry holds the issue; the same number in both places is named once; an entry
    of another repository is ignored.
  - *dependency done*: a card at Done, an archived card at Review closed as completed, and a completed issue without a
    card are done. An open issue without a card, one closed as not planned without a card, and a closed one whose card is
    on the board at Review are open. A renamed Done status and status field are used.
- Criterion 2:
  - `tests/smoke-pick.sh`, *held*, for each of the three skills: the best-ranked candidate waits, so the next one is
    picked, with `K` one lower and the exact line on standard error. A tie of two, one of them waiting, is no tie. All
    waiting gives exit 5 and the exact line, also with `--except`. `--all` and `--porcelain` give their exact output.
  - `tests/smoke-pick.sh`, *dependencies not read*: a failing `gh`, a timeout, an answer with another error and a walk of
    501 issues each give exit 2 and the line; no gate call, no edit.
  - `tests/smoke-drive-stuck.sh`, *held*: a waiting Approved story is not run and the free one is; after that step the
    dependency is Done and the story runs in the next round. With only waiting items the run ends with exit 0, the reason
    and the summary line, and no `claude` call.
- Criterion 3, `tests/smoke-pick.sh`, *held, named*: for each skill the text on standard output is the one the skip gives,
  exit 5, no gate call and no edit. A waiting story at Spec and one at In progress are still taken.
- Criterion 4, `tests/smoke-pick.sh`, *no such issue* and *circle*: a missing number and a pull request's number; an issue
  that names itself; a circle of two and one of three, half in the body and half in the relation; an issue that leads into
  a circle; a circle with a done member, which holds nobody.
- Criterion 5, `tests/smoke-status.sh`, *waits for*: the Flag cell at Ready, Spec review and Approved, and at Backlog with
  `--all`, in the table, the porcelain and the JSON; none at In progress; a failed read and a rate limit give exit 2.
- Criterion 6: the expected output of today's cases in the three smoke tests stays as it is; only their expected `gh`
  calls gain the query. A board without candidates makes no such call.
- `tests/test-pick-calls.sh` checks that `picking.md` names the form `Depends on: #<n>`.

`bash tests/check.sh` is green.

The manual check, in a real project with `claude --plugin-dir <this checkout>`:

1. Give a Ready story the line `Depends on: #<a>`, `#<a>` not Done. `/nightmill:spec <n>` refuses it, and its status and
   assignee are unchanged. `/nightmill:spec` without a number takes another story and names the first.
2. `/nightmill:status` shows `waits for #<a> (<status>)` for it.
3. Remove the line and set "blocked by" on GitHub instead: the same result.
4. The maintainer sets `#<a>` to Done: `/nightmill:spec <n>` starts.

## Files touched

- `scripts/lib/deps.sh`, `scripts/lib/deps.awk` (new): decisions 1 to 5.
- `scripts/pick.sh`: decisions 6 to 8, and its header.
- `scripts/drive.sh`: decision 10, and its header, which says that the pick makes no `gh` call.
- `scripts/status.sh`, `scripts/lib/status.awk`: decision 11, and the header.
- `skills/workflow/picking.md`, `skills/workflow/parallel.md`, `skills/spec/SKILL.md`, `skills/next/SKILL.md`,
  `skills/fix/SKILL.md`, `skills/fix/batch.md`, `skills/status/SKILL.md`: decision 12.
- `README.md`: a short part "Dependencies between issues" after "The flow" (the form, the relation, what Done means, what
  a waiting issue looks like), the row of `scripts/pick.sh`, and points 3 and 4 and the summary of the driver.
- `tests/smoke-pick.sh`, `tests/smoke-status.sh`, `tests/smoke-drive-stuck.sh`, `tests/test-pick-calls.sh`: as under
  "Tests", with fixtures under `tests/fixtures/pick/` and `tests/fixtures/status/`.
- The fake `gh` of the other tests that reach a pick or the status table (`tests/smoke-drive.sh`, `tests/smoke-flow.sh`,
  `tests/smoke-dashboard.sh`, `tests/test-gh-timeout.sh`, `tests/test-status-controls.sh` and any the check names): an
  answer without dependencies.
- `tests/check.sh`: a map line for `scripts/lib/deps.*`.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 141 (#521): an issue can say what it depends on, with a line "Depends on: #12, #14" in its body or with GitHub's "blocked by" relation. /spec, /next, /fix and the driver do not start it before those issues are Done and name the ones still open; a named issue is refused with the same line. A missing issue and a circle of dependencies are reported and hold the issue too. /nightmill:status shows "waits for #12 (In progress)" in the Flag column. An issue without dependencies is picked as before, with one more GitHub call per pick.`

## Risks

- **A misspelled line is not read**, so its issue starts too early. `/status` shows what was understood; the README says to
  look there after writing the line.
- **A pick now needs one more answer from GitHub.** A failure stops the run before any change. A GitHub server that does
  not know `blockedBy` would stop every pick; github.com knows it.
- **A dependency closed as not planned holds its issue** unless its card is at Done. The maintainer removes the line or
  sets Done.
- **More calls.** A pick or a `/status` makes one call when nothing is open, and one more per level of open dependencies;
  the chains here are short. The dashboard runs `status.sh` at every render, so it makes them too.
- **An issue's author can edit its body** and so add or remove a dependency. That only delays or allows an issue the
  maintainer has set to Ready or Approved.
- Iteration 140 also changes `scripts/drive.sh`, `README.md` and `tests/check.sh`. Whichever comes second rebases.
- **The check is over its budget.** No new step is added; the new cases use the repositories the tests already make.

## Size estimate

L: about 660 lines: 170 in the library, 105 in the three scripts, 50 in the skills, 30 in the README and the changelog, 305
in the tests and their fixtures.

## Not done

- Dependencies across repositories are not read, and no status changes because a dependency closed (the issue's own
  limits).
- `/nightmill:story`, `/nightmill:bug` and the issue forms do not ask for dependencies; the maintainer writes the line or
  sets the relation.
- A dependency of an epic does not hold the stories under it.
- The dashboard's page, the pane and the companion's database do not show dependencies; #525 builds the view.
- The lists `/spec` and `/next` print when nothing is at their status (`Approved: #N ...`, the Ready stories) do not say
  which of those wait.
- The rendered rules file for work by hand (iteration 138) does not mention dependencies.
- Nothing watches a dependency or starts an issue by itself when it becomes free; the next run finds it.

## Left

- **A story already started.** The criterion says a named issue with an open dependency is refused; the goal says no run
  *starts* it. Decision 7 follows the goal, so `/spec <n>` at Spec or Spec review and `/next <n>` at In progress or Review
  still finish their work when a dependency is added later. If the maintainer wants those refused too, only decision 7
  and its test change.
- **The existing issues.** 16 issues on the board, #520 and #523 to #529 among them, name their dependencies in a sentence,
  which is not read. The maintainer adds the line or the relation before setting them to Ready. This story edits no issue.
