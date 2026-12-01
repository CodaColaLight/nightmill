# Iteration 92: an agent claims its issue (assigns it to its login, re-reads it, comments the claim) before it changes anything

Status: delivered in iteration 92 (PR #457)

Story #176 of epic #107 (hardening from the code review of 0.2.0, feature FE-1). One new rule, **The claim** (rule 5 of
**Picking an issue** in the `workflow` skill), runs in `/spec`, `/next`, `/fix` and each bug of `/fix all` before the
run's first change to the board, a branch or a slot. It refuses an issue that is assigned to a login other than the one
the agent runs as. It assigns the issue to that login with `gh issue edit <n> --add-assignee @me` and reads the
assignees and the board status back. It goes on only when that login is the sole assignee and the status is still the
one the picking accepted. Once the run knows its slot and branch, it comments `claimed by <session> in slot <s> on
<branch>`, unless the same comment already exists. `/spec` gives its assignment back when the spec waits for approval.
`/next` and `/fix` keep theirs. The iteration-number claim of `/spec` step 2 (criterion 4) is done already and does not
change. Files that change: `skills/workflow/SKILL.md`, `skills/spec/SKILL.md`, `skills/next/SKILL.md`,
`skills/fix/SKILL.md`, `README.md`, the new `tests/test-claim.sh`, `tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- **Not a story trigger.** The three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no. The claim sets no status. It reads the status, and a status
    that moved stops the run. The eight statuses, their order and who sets each stay as they are, so no decision record
    is needed.
  - *A new, renamed or removed config key*: no. The claim uses the login the agent runs as (`gh api user --jq .login`,
    which the skills read already), `github.owner`, `github.repo`, `github.projectNumber` and `board.statusField`. It is
    always on. A key to turn it off is not asked for, and an assignee on an issue costs a project nothing (decision 10).
    The schema, the example config and the README configuration table do not change.
  - *A change to the slot marker format*: no. No script changes. The take still records the issue through
    `--issue <n> --kind story|bug` (iteration 79). **Compatible** holds.
- **Bash only, Config-driven, Generic, Fixed flow.** The new test is bash. It reads only text and runs in bash on Linux
  and macOS and in Git Bash on Windows. The skills put no project value in their text. No word of the private word list
  is used. The eight statuses and who sets them stay.
- **The manual check applies.** `skills` is in `verification.manualCheckPaths`, and `skills/workflow/SKILL.md`,
  `skills/spec/SKILL.md`, `skills/next/SKILL.md` and `skills/fix/SKILL.md` change. Nothing under `agents` or `hooks`
  changes. Its steps are at the end of Tests.
- **Shells and smoke steps.** No script in `scripts/` changes, so the bench rule asks for no smoke step. The new text
  test runs in the bash smoke-test job and in the Git Bash parts, like every `add bash` line of `tests/check.sh`
  (iteration 70: the step list is the only list, so `.github/workflows/ci.yml` does not change).
- **Hot file.** `skills/workflow/SKILL.md` is in `parallel.hotFiles`. This story changes it, so it is not paired with
  another task that changes that file.

## Facts this rests on

Read on commit `feb77e9` (main, 2026-12-01). The finding still holds: no skill assigns, re-reads or refuses by assignee.

- **Picking an issue** (`skills/workflow/SKILL.md` lines 110 to 148): rule 1 holds the refusals (each one changes
  nothing) and the rule that a run visibly at work is never joined (a slot whose agent is `running`, a take still
  `taking`, a spec branch checked out in another worktree). Rule 3 prints `Picking #N "<title>": ...` before the first
  change (board, branch, file, slot). Rule 4 makes every resumed step idempotent. No rule names an assignee.
- **The gate** (`skills/workflow/SKILL.md` line 454 ff.): point 2 runs `gate.sh --issue <n>` right after the picking
  line and before the first change. A breach changes no status and reverts nothing.
- `/spec` step 1 (`skills/spec/SKILL.md` lines 35 to 87): the `Picking` line, then `gh issue view N --json
  number,title,labels,body,milestone` and `gh api user --jq .login`, then the resume, then the free-slot check. Step
  2.1 sets **Spec**. Step 2.2 claims N by creating the milestone (HTTP 422, at most 3 tries): criterion 4, done. "The
  spec writer" step 1 takes the slot (`slot.sh --take <git.specPrefix><N>-<slug> --skip-warmup`, with no `--issue`),
  and without slots it runs `git switch -c`. Step 6 ends the run.
- `/next` step 1 (`skills/next/SKILL.md` lines 26 to 85): the `Picking` line, the issue view, the login, the check
  for a body edited after the spec comment, the resume. Step 2.1 sets **In progress**. Step 2.2 takes
  `--take <git.featurePrefix><N>-<slug> --issue <n> --kind story` and reports `slot-taken`. "Resuming a story" refuses
  a slot that is `running`, `taking` or `take-died` (N5) before anything is changed.
- `/fix` (`skills/fix/SKILL.md`): step 1 picks only Ready bugs and refuses any other status. Step 2 judges whether it is
  a bug and changes nothing. Step 3 sets **In progress**, then takes
  `--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug`. `/fix` has no resume. In "Batch mode" a start
  (line 900) reads the bug, runs step 2, takes, and "On `Slot <n> is yours`: the claim, once the claim protocol exists,
  then set In progress". Its Hard rules (line 1010) say "Never ... close an issue by hand ..., or edit an issue",
  although the run already labels issues with `gh issue edit` (the breach, the hand-over, a rebase conflict).
- **The commands** (`skills/workflow/SKILL.md` line 683) and `/init`'s rules `Bash(gh issue:*)` and `Bash(gh api:*)`
  cover `gh issue edit`, `gh issue view`, `gh issue comment` and `gh api`. `scripts/guard.sh` does not match
  `gh issue`. No allow rule is needed.
- `gh issue edit --add-assignee` and `--remove-assignee` take `@me` for the logged-in login. `gh issue view --json
  assignees` lists the assignees with their `login`.
- Claude Code replaces `${CLAUDE_SESSION_ID}` in a skill's text with the session's id (the skills documentation, string
  substitutions). Not run for this spec. The manual check shows it (step 2).
- `README.md` "Several runs at once" (line 954) says "because no claim exists yet ([#176](...))". The security model
  table (line 393) has "An agent claims an issue before it changes anything | not enforced yet | [#176](...)".
  `tests/test-security-model.sh` requires the link to #176 to stay.
- Iteration 8 (`/status`): the `Who` column shows the first assignee login. It shows the claim without a change.
- Earlier specs that this spec does not contradict:
  - Iteration 33 (`/fix all`) says in two places where the claim goes. Line 37 says "part of a bug's start, before the
    take"; step 4 (line 152) says "on `Slot <n> is yours`: the claim of #176 once it exists, then set In progress".
    Decision 7 satisfies both: the assignment before the take, the comment on `Slot <n> is yours`.
  - Iteration 34 (the slot claim) and iteration 79 (`--issue`): the slot claim does not change.
  - Iteration 44 (resume) and iteration 80 (`/spec` in a slot): the resume rows and refusals run before the claim and do
    not change.
  - Decision record 0005: a part that is not the last keeps In progress. The claim reads that status as expected.

## Decisions

1. **Where the rule lives.** It is a new rule 5, **The claim**, of **Picking an issue** in the `workflow` skill, after
   rule 4 and before "With nothing at the skill's status". Rule 3's sentence gets the addition
   ` The first change is **The claim** (rule 5).` Each skill names the rule at the place decision 6 or 7 gives it, as
   one bullet or sentence that starts `**The claim**`, and names its comment as `**the claim comment**`. All commands
   are written in the workflow rule. Without slots nothing changes but the slot word of the comment (decision 4).
2. **Who is "someone else".** The run's login `<login>` is `gh api user --jq .login`, which every skill reads already
   to filter the maintainer's comments. *Someone else* is any assignee whose login is not `<login>`. An issue assigned
   to `<login>` alone is the run's own, whether an earlier run or the maintainer assigned it.
3. **The steps of The claim**, in this order. `<n>` is the issue, `<expected>` the status the picking accepted
   (Ready or Approved for a fresh run, the status found for a resumed one, Ready for every bug).
   1. **The check before.** `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`. When it
      lists a login other than `<login>`, the issue is refused, changing nothing:
      `#<n> is assigned to <logins, comma-separated>, not to <login>; the maintainer removes that assignee first. Nothing was changed.`
      (criterion 3). In `/fix all` this is a skip (decision 7).
   2. **The assignment**, only when `<login>` is not listed: `gh issue edit <n> --add-assignee @me`. When it fails:
      `Stopped: #<n> could not be assigned to <login>: <the first line of gh's message>. Nothing was changed; the status of #<n> is <expected>.`
      When `<login>` is listed already, no edit is made. A resumed run of the same login therefore passes its own
      earlier claim.
   3. **The re-read.** The same `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`, then the
      status with one command and no pipe, escaped as in the board listing:
      `gh project item-list <project> --owner <owner> --limit 200 --format json --jq '.items[] | select(.content.number == <n>) | .["<board.statusField, lower case>"]'`.
      When either command fails:
      `Stopped: #<n> could not be read back after the assignment: <the first line of gh's message>. The assignment to <login> stays; the status of #<n> is <expected>.`
   4. **The decision.** Go on only when the assignees are exactly `<login>` and the status is `<expected>`
      (criterion 1). Otherwise, when another login is now assigned and this run's step 2 added `<login>`, take it back
      with `gh issue edit <n> --remove-assignee @me`. Then stop with
      `Stopped: #<n> was claimed meanwhile: assignees <logins | none>, status <status>; expected <login> alone at <expected>. <tail>`
      The tails are:
      - taken back: `The assignment to <login> was taken back; nothing else was changed.`
      - `<login>` is still assigned (no other login, or step 2 did not add it): `The assignment to <login> stays; nothing else was changed.`
      - `<login>` is not assigned: `Nothing else was changed.`

      A failing take-back prints `The assignment of #<n> to <login> could not be taken back: <the first line of gh's message>.`
      before the stop line. The assignment is not taken back when no other login is assigned, because a run of the
      same login that moved the status shares the one assignment.
   5. **The claim comment** (criterion 2) is posted once the run knows its slot and branch (decisions 6 and 7):
      `gh issue comment <n> --body "claimed by <session> in slot <s> on <branch>"`. It is skipped when a comment of
      `<login>` whose body is exactly that line exists, by
      `gh api repos/<owner>/<repo>/issues/<n>/comments --paginate --jq '.[] | select(.user.login == "<login>") | .body'`.
      So a rerun in the same session, slot and branch posts no second comment. A resumed run in a new session posts its
      own comment, which records the resume. A failing comment prints
      `The claim comment could not be posted: <the first line of gh's message>.`, and the run goes on: the
      assignment is the claim, and the comment is its record.
4. **The comment's words.** `<session>` is the Claude Code session id, `${CLAUDE_SESSION_ID}` in the skill's text, in
   full. With the id, the maintainer can find the session's transcript (`claude --resume <id>`). Claude Code replaces
   the placeholder wherever it stands in the skill's text, so the fallback names no placeholder; it tests the value
   instead. The rule's sentence reads exactly:

   ```text
   `<session>` is the session id `${CLAUDE_SESSION_ID}`, in full. When that id is empty, or is not one word of only hex digits and hyphens, `<session>` is `unknown`.
   ```

   A replaced id (a uuid) passes the test; a placeholder left unreplaced, an empty value or a note that the id is not
   available fails it and gives `unknown`. The placeholder stands once in the rule. `<s>` is the slot number of `Slot <s> is yours` or of
   the busy slot that holds the branch. It is `none` without slots, and in a resumed run in which no slot holds the
   branch and none is taken. (The issue writes `<n>` for the slot. This spec writes `<s>`, because `<n>` is the issue
   here.) `<branch>` is the run's branch, or in a resumed run the branch found, else the head of the pull request found.
5. **Before every change, after every refusal.** The claim runs after the gate's point 2 (`gate.sh --issue <n>`) and
   after every check that changes nothing: the resume and its refusals (a slot visibly at work, a spec branch checked
   out elsewhere, no artefact), `/spec`'s finding that R1 or R2 has nothing to do, `/spec`'s free-slot check, and
   `/next`'s check for a body edited after the spec comment. It runs before the first status set, milestone, branch or
   take. A refusal or a stop of the gate therefore leaves no assignment: a run that ends before its first change makes
   no claim. A `/spec` resume at Spec review with nothing to do makes no claim either; its only possible change is the
   removal of a leftover assignment of its own login (decision 6). A run of the same login that is visibly at work in another slot is refused by rule 1 before the claim,
   as today. The claim adds no gate point. The gate does not read assignees, and a pause, a breach or a room stop after
   the claim leaves the assignment as it leaves the status and the slot (nothing is reverted).
6. **Where it goes in `/spec`, `/next` and `/fix <n>`.**
   - `/spec`: a bullet `**The claim**` at the end of step 1, after "A free slot", so before step 2.1 sets **Spec**. A
     resumed run claims with `<expected>` Spec or Spec review, once its resume row is decided. A resume at Spec review
     that finds nothing to do (R1 or R2, the sentence "When R1 or R2 finds nothing to do ... change nothing" of
     "Resuming a story") makes **no claim**: it prints its line, adds no assignment, posts no claim comment and ends
     there without step 6. An earlier `/spec` that stopped or died after its claim and before step 6's release can
     have left the run's own login assigned, and that assignment would refuse a `/next` of another login. So when
     `<login>` is still an assignee of the issue, removing it is the one thing left to do: the run removes it with
     `gh issue edit <n> --remove-assignee <login>` (nothing else is open, since R1 or R2 found nothing to do) and
     posts no claim comment. When `<login>` is not an assignee, the run prints its line and changes nothing. The
     bullet reads exactly:

     ```text
     - **The claim** (rule 5 of **Picking an issue** in the `workflow` skill), after "A free slot" and before step 2.1. A resumed run claims with the status found as `<expected>`, once its resume row is decided; when R1 or R2 finds nothing to do ("Resuming a story"), no claim is made, and only a leftover assignment of `<login>` is removed.
     ```

     and the sentence of "Resuming a story" becomes exactly:

     ```text
     When R1 or R2 finds nothing to do, print `#<n>: every step of /spec is done; the spec waits for approval (PR #<pr>, <open | merged>).`
     and change nothing else: no **The claim** runs and no claim comment is posted. When `<login>` is still an assignee of #<n> (the leftover of an earlier /spec that did not reach step 6), remove it with `gh issue edit <n> --remove-assignee <login>`; a failure prints `The assignment of #<n> to <login> could not be removed: <the first line of gh's message>.` When `<login>` is not an assignee, nothing is changed. The run ends there without step 6.
     ```

     The assignees are read with the command of step 3.1 of the rule, `gh issue view <n> --json assignees --jq
     '[.assignees[].login] | join(",")'`. Another login's assignment is never removed.

     R1 and R2 with something to do (auto-merge, the missing comment, the label removal, the watch) claim and reach
     step 6, which releases the assignment (decision 8). **The claim comment** comes in "The spec writer" step 1,
     right after `Slot <n> is yours` and the report `slot-taken`, and without slots right after the `git switch` to
     the branch. A resumed run posts it after its take or its reuse of the slot that holds the branch. A resumed run
     that needs no slot (S2, R2) posts it right after the claim.
   - `/next`: a bullet `**The claim**` at the end of step 1, after the resume bullet, so before step 2.1 sets **In
     progress**. A resumed run claims with the status found (In progress, Review, or Done for an open issue of a story
     in several pull requests, row N2a). **The claim comment** comes in step 2.2, right after the take and its
     `slot-taken` report (without slots after the `git switch -c`), and in a resumed run after "The slot" (N6) or, in
     N1, after the checkout of its step 9. Each part of a story in several pull requests has a branch of its own, so it
     gets a comment of its own.
   - `/fix <n>`: step 3 starts with `**The claim**`, before "Set the status to In progress" and before its room check.
     **The claim comment** comes right after the take and its `slot-taken` report (without slots after the
     `git switch -c`).
7. **`/fix all`.** In "A start", after step 2 (a story is skipped as `needs a story`, before any claim) and before the
   room check and the take: `**The claim**`. A bug assigned to someone else (step 3.1), or one that fails step 3.2,
   3.3 or 3.4, is **skipped**: no status, no slot, and the take-back of step 3.4 when it applies. The run goes on with
   the next waiting bug, and the bug does not count toward the run limit (it never took a slot). Its row in the final
   table is `| #<n> <title> | skipped | - | - | assigned to <logins> | - |` or
   `| #<n> <title> | skipped | - | - | claim failed: <the stop line without "Stopped: "> | - |`. A failure of `gh` on
   authentication or the network still stops the whole run, as today. On `Slot <n> is yours`: **the claim comment**,
   then In progress set and read back, as before. The words "the claim, once the claim protocol exists," go. A bug
   whose take failed with `all <k> slots are busy` stays first in waiting with its assignment. When it then ends as
   `not started`, and this run's step 3.2 added the assignment, the run removes it
   (`gh issue edit <n> --remove-assignee @me`), so that a bug that nobody works on shows no assignee. The run limit,
   the order and the overlap rule do not change.
8. **What is released, and when.** Minimal: one release, in `/spec`, with its catch-up on a rerun.
   - `/spec` step 6, before the final message, also in a resumed run that reaches it (R1 or R2 with something to do;
     R1 or R2 with nothing to do makes no claim and does not reach step 6, but removes a leftover assignment of
     `<login>` with `gh issue edit <n> --remove-assignee <login>`, decision 6):
     `gh issue edit <issue> --remove-assignee @me`, only when `<login>` is assigned. A failure prints
     `The assignment of #<issue> to <login> could not be removed: <the first line of gh's message>.` and the run goes
     on. Why: at Spec review the story waits for the maintainer, and "Approved: **any** worker may implement it"
     (status table). A `/next` run under another login is not refused by the assignment of the login that wrote the
     spec.
   - `/next` and `/fix` keep the assignee after the pull request opens and after it merges. Why: the merge closes the
     issue (Done), and nothing picks a closed issue. The assignee records who delivered it. Removing it would need a
     step after the merge, which `/fix all` and an auto-merged pull request never wait for.
   - A stopped run keeps its assignment (a `/spec` that stopped after its spec reached Spec review gives it back on its
     rerun, above): a `/spec` stop at Spec, a hand-over, a breach, a rebase conflict, a `/fix all`
     skip after the take, a take that found every slot busy in `/next` or `/fix <n>`. The work and the slot are the
     run's. A resumed run of the same login goes on, and a run of another login is refused until the maintainer
     removes the assignee. A stopped earlier part of a story keeps it too.
9. **A board pick without a number** in `/spec` and `/next` that finds its issue assigned to someone else stops with
   the refusal line of step 3.1. It does not skip to the next story, because the listing and its `--jq` stay as they
   are (`tests/test-board-listing.sh` pins them) and the issue asks for a refusal. `/fix all` skips (decision 7),
   because it never stops for one bug.
10. **No config key, no new line in `/init`.** The claim is always on. Every command it types is covered by
    `Bash(gh issue:*)` and `Bash(gh api:*)`, which `/init` writes already. The **Hard rules** of `/fix all` change
    "or edit an issue" to "or edit an issue's title or body", because the claim edits the assignees and the run already
    edits labels.
11. **The README.** "Several runs at once": the bullet "Two runs without a number can take the same item until the
    first has set In progress, because no claim exists yet ([#176](...))..." becomes
    `Every run claims its issue before its first change: it assigns the issue to the login it runs as, reads it back and goes on only as its sole assignee at the expected status, and it refuses an issue assigned to another login ([#176](https://github.com/CodaColaLight/nightmill/issues/176)). Two runs under the same login share that one assignment, so between them only the status read back and the slots tell them apart; give each /next its own issue number, run at most one /next without a number at a time, and run no other /fix beside /fix all.`
    The security model row keeps its link, and its state becomes
    `not enforced yet: the skills' text assigns, reads back and refuses; no mechanism refuses a second run, and two runs under one login are told apart only by the status read back`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Before any change an agent assigns the issue to the login it runs as, re-reads it, and continues only if it is the sole assignee and the status is still the expected one | Decisions 2, 3 (steps 3.2 to 3.4), 5, 6 and 7: `gh issue edit <n> --add-assignee @me`, the re-read of the assignees and the status, the stop lines and their tails; placed after every refusal and before the first status, milestone, branch or take; a resumed run of the same login passes its own claim; a `/spec` resume at Spec review with nothing to do (R1, R2) makes no claim; it removes a leftover assignment of its own login (`gh issue edit <n> --remove-assignee <login>`) and otherwise changes nothing (decisions 5, 6 and 8) |
| 2 | It comments `claimed by <session> in slot <s> on <branch>` | Decisions 3 (step 3.5), 4, 6 and 7: `gh issue comment <n> --body "claimed by <session> in slot <s> on <branch>"` once slot and branch are known, skipped when the same comment of the login exists; `<session>` is `${CLAUDE_SESSION_ID}`, or `unknown` when that id is empty or not one word of only hex digits and hyphens |
| 3 | An issue assigned to someone else is refused | Decisions 2, 3 (step 3.1), 7 and 9: the refusal line before any change; a skip in `/fix all`; decision 8: when the assignment is kept or released |
| 4 | A duplicate iteration number is detected after the milestone is created and a new number is taken | Done by `/spec` step 2.2 (Facts); not changed |

## Tests

`tests/test-claim.sh`, a new bash test in the style of `tests/test-rebase-conflict.sh`. It uses `set -uo pipefail`,
runs from the repository root and has no `| grep -q`. It matches with `case` on joined text (newlines to spaces, runs
of spaces made one). "Before" compares the offsets of first occurrences, and a missing string fails. A section whose
start line is missing is empty, and every assertion on it fails, the "does not contain" ones too. The test prints one
`FAIL:` line per broken assertion and exits 1 when any failed, else prints `OK` and exits 0. Its sections:

- **The rule**: `skills/workflow/SKILL.md` from the line that starts `5. **The claim**` to the line before the line
  that starts `With nothing at the skill's status`.
- **Spec pick**: `skills/spec/SKILL.md` from `## 1. Pick the issue` to the line before `## Resuming a story`
  (steps 1 and 2). **Spec resume**: from `## Resuming a story` to the line before `## The spec writer`. **Spec writer step 1**: from the line that starts `1. **The slot, or the branch.**` to the line
  before the line that starts `2. **Count.**`.
- **Next pick**: `skills/next/SKILL.md` from `## 1. Pick the issue` to the line before the line that starts
  `3. **Have the tests written first`.
- **Fix step 3**: `skills/fix/SKILL.md` from the line that starts `3. **` to the line before the line that starts
  `4. **Have the bug reproduced`. **Fix start**: the line that starts `  3. **A start**` to the line before the line
  that starts `  4. **The board again**`. **Fix all**: from `## Batch mode` to the line before `## Hard rules`.

Assertions:

- Criterion 1, `rule commands`: the rule contains `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`,
  `gh issue edit <n> --add-assignee @me`, `select(.content.number == <n>)`, `gh issue edit <n> --remove-assignee @me`
  and `gh api user --jq .login`. The first `gh issue view <n> --json assignees` comes before `--add-assignee @me`,
  which comes before `select(.content.number == <n>)`.
- Criterion 1, `rule stops`: the rule contains `Stopped: #<n> could not be assigned to <login>:`,
  `Stopped: #<n> could not be read back after the assignment:` and `Stopped: #<n> was claimed meanwhile: assignees `.
  These are the lines a reader or the driver's log is scanned for. The tails are prose (manual check).
- Criterion 1, `first change`: `skills/workflow/SKILL.md` (Picking an issue) contains
  `The first change is **The claim** (rule 5).`. In spec pick, `**The claim**` comes before `Set the status to **Spec**`.
  In next pick, `**The claim**` comes before `Set the status to **In progress**`. In fix step 3, `**The claim**` comes
  before `Set the status to In progress`. In fix start, `**The claim**` comes before
  `--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug`.
- Criterion 1, `nothing to do`: spec pick contains
  `when R1 or R2 finds nothing to do ("Resuming a story"), no claim is made, and only a leftover assignment of `<login>` is removed.`,
  after `**The claim**`. Spec resume contains `and change nothing else: no **The claim** runs and no claim comment is posted.`,
  `gh issue edit <n> --remove-assignee <login>`, `is not an assignee, nothing is changed.` and `The run ends there without step 6.`; the first comes after
  `#<n>: every step of /spec is done; the spec waits for approval`, and `--remove-assignee <login>` comes after the
  first. Spec resume does not contain `--add-assignee` (the claim's commands live only in the rule).
- Criterion 2, `comment`: the rule contains
  `gh issue comment <n> --body "claimed by <session> in slot <s> on <branch>"`,
  `select(.user.login == "<login>") | .body` and `is not one word of only hex digits and hyphens`, and it contains
  `${CLAUDE_SESSION_ID}` exactly once (the fallback names no placeholder, decision 4). The `--add-assignee @me` comes
  before `gh issue comment <n>`.
- Criterion 2, `comment placed`: spec writer step 1 contains `**the claim comment**` after `Slot <n> is yours`. Next
  pick contains `**the claim comment**` after `--take <git.featurePrefix><N>-<slug> --issue <n> --kind story`. Fix
  step 3 contains `**the claim comment**` after `--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug`.
  Fix start contains `**the claim comment**` after `Slot <n> is yours` and before `set In progress`, and does not
  contain `once the claim protocol exists`.
- Criterion 3, `refusal`: the rule contains `#<n> is assigned to ` and `not to <login>;`. Fix all contains
  `| skipped | - | - | assigned to <logins> | - |` and `| skipped | - | - | claim failed: `.
- Criterion 3, `release`: spec pick (step 6) contains `gh issue edit <issue> --remove-assignee @me`. Fix all contains
  `--remove-assignee @me`. Next pick does not contain `--remove-assignee` (the assignee stays, decision 8).
- `docs`: `README.md` does not contain `because no claim exists yet`, and still contains
  `[#176](https://github.com/CodaColaLight/nightmill/issues/176)`. `skills/fix/SKILL.md` does not contain
  `or edit an issue. Never set Ready`.
- Each assertion fails on the text of `feb77e9`, except the `#176` link half of `docs`, next pick's
  `--remove-assignee` absence and spec resume's `--add-assignee` absence, which guard what stays. None of the strings exists yet, and fix start has
  `once the claim protocol exists`. The implementer runs the test on the unchanged skills, sees the failures, and then
  sees it pass after the change.
- The test checks only commands, the comment line, the stop lines' starts and the bold names other text refers to. It
  does not check the tails, the order sentences of decision 5, the release reasons or the README wording beyond the two
  strings; the manual check below covers those.
- `tests/check.sh`: the line `add bash test-claim.sh` in name order under `LC_ALL=C` (`tests/lint.sh`), between
  `add bash test-ci-summary.sh` and `add bash test-fix-pick.sh`.
  `test-claim.sh` is added to the `map` lines of `skills/workflow/*`, `skills/spec/*`, `skills/next/*`,
  `skills/fix/*` and `README.md`. The lint (a test step that no map line names fails) and `bash tests/check.sh` are
  green, and `tests/test-lint-pipefail.sh` passes on the new file.

What only the manual check can show: that an agent following the text assigns, reads back, comments and refuses in the
right order. It also shows that `${CLAUDE_SESSION_ID}` is replaced, and that a resumed run is not refused by its own
claim.

**The manual check** (`claude --plugin-dir <a checkout of this branch>`, in a folder other than this repository,
decision record 0003), in a test project with nightmill set up and slots:

1. A Ready story with no assignee. Run `/spec <n>`. Before the status turns Spec, the issue's assignee is the session's
   login (`gh issue view <n> --json assignees`).
2. After the take, the issue has one comment `claimed by <id> in slot <s> on spec/<N>-<slug>`, and `<id>` is a session
   id, not `${CLAUDE_SESSION_ID}` and not `unknown`. After the run ends at Spec review, the issue has no assignee.
   Run `/spec <n>` again: it prints `#<n>: every step of /spec is done; the spec waits for approval ...`, and the issue
   still has no assignee and no new comment. Then assign the session's login to the issue by hand (the leftover of a
   `/spec` that died before step 6) and run `/spec <n>` once more: it prints the same line, the login is no longer
   assigned, no comment is added and the status stays Spec review.
3. The maintainer approves. Run `/next <n>`: the login is assigned before In progress, the comment names the
   `feat/<N>-...` branch and its slot, and after the pull request merges the assignee is still there.
4. A Ready bug assigned to another login (a collaborator of the test repository). `/fix <n>` prints
   `#<n> is assigned to <other>, not to <login>; the maintainer removes that assignee first. Nothing was changed.`,
   and the status, the slots and the issue are unchanged. `/fix all` with that bug and one free bug lists it as
   `skipped | - | - | assigned to <other>` and fixes the other.
5. Stop a `/next <n>` after its take (end the session). Run `/next <n>` again in a new session: it resumes and is not
   refused by its own assignment, and it posts a second comment with the new session id. Run `/next <n>` once more in
   that same session after it stopped: no third comment for the same session, slot and branch.
6. The race, in an interactive session without the run permissions: run `/next <n>` on an Approved story with no
   assignee. When it asks permission for `gh issue edit <n> --add-assignee @me`, first assign another login in the
   browser, then allow it. The run stops with `Stopped: #<n> was claimed meanwhile: ...` and the tail
   `The assignment to <login> was taken back; nothing else was changed.`. The issue's only assignee is the other login,
   and the status stays Approved.

## Files touched

- `skills/workflow/SKILL.md`: rule 5 **The claim** of **Picking an issue** (decisions 2 to 5 and 8, the release and
  keep rules in short form); the addition to rule 3 (decision 1).
- `skills/spec/SKILL.md`: the `**The claim**` bullet at the end of step 1; `**the claim comment**` in "The spec
  writer" step 1 and in the resumed takes of "Resuming a story" (the slot); the sentence "When R1 or R2 finds nothing
  to do ..." amended to make no claim and to remove a leftover assignment of the run's login; the release in step 6
  (decisions 6 and 8).
- `skills/next/SKILL.md`: the `**The claim**` bullet at the end of step 1; `**the claim comment**` in step 2.2, in "The
  slot" (N6) and in N1's checkout (decision 6). The resume table rows do not change otherwise.
- `skills/fix/SKILL.md`: `**The claim**` at the start of step 3 and `**the claim comment**` after its take; in "Batch
  mode", "A start" with the claim before the take and the comment on `Slot <n> is yours`, the two table rows, the
  release of a not-started bug, and the Hard rules wording (decisions 6, 7 and 10).
- `README.md`: the "Several runs at once" bullet and the security model row's state (decision 11).
- `tests/test-claim.sh`: new, the text test above.
- `tests/check.sh`: one `add bash` line, and the name on five `map` lines.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 92 (#176): an agent claims its issue before its first change: /spec, /next, /fix and each bug of /fix all refuse an issue assigned to another login, assign it with gh issue edit --add-assignee @me, read the assignees and the board status back and go on only as the sole assignee at the expected status (else Stopped: #<n> was claimed meanwhile: ..., taking back an assignment it added when another login holds the issue), and comment "claimed by <session> in slot <s> on <branch>" once the slot and branch are known (<session> is the Claude Code session id; not twice for the same session, slot and branch). /spec removes its assignment when the spec waits for approval, and a /spec rerun with nothing to do removes a leftover assignment of its login; /next and /fix keep theirs. /fix all skips a bug assigned to another login. No config key; no script changes.`
- `docs/specs/iteration-92-claim-protocol.md`: the status line at delivery.

## Risks

- **One login, several runs.** Most projects run every agent as the maintainer's login, and the assignment cannot tell
  two such runs apart. Between them only the status read back (step 3.4) and the existing slot rules separate them.
  Two fresh runs that both pass the re-read before either sets the status (a window of a few seconds) can still take
  the same issue. The README says so and keeps its advice (decision 11). The comment shows both sessions on the issue
  afterwards.
- **`${CLAUDE_SESSION_ID}` not replaced** (an older Claude Code, another host): the comment says `claimed by unknown`.
  A resumed run in the same slot and on the same branch then finds "the same comment" and posts none. The assignment
  still holds. The manual check (step 2) shows whether the id is replaced.
- **A login that cannot be assigned** (no write access to the repository): GitHub may accept the edit and assign
  nobody. The re-read then shows `assignees none`, and the run stops with the tail `Nothing else was changed.` before
  any status. Such a run cannot work on the issue at all, so the stop is the right end.
- **The driver** picks for `/next` in its own script and does not read assignees. A story assigned to another login
  makes each `/next <n>` step refuse with a line that changes nothing (Left).
- **An extra API call or three per run** (view, edit, view, item list, comments list, comment). The item list is the
  same size as the pick's listing. This is small against a run, and the gh timeout of iteration 90 bounds the scripts,
  not these skill calls.

## Size estimate

M: about 36 changed lines in `skills/workflow/SKILL.md`, about 14 in `skills/spec/SKILL.md`, about 8 in
`skills/next/SKILL.md`, about 14 in `skills/fix/SKILL.md`, 2 in `README.md`, about 126 in the new test, 6 in
`tests/check.sh` and 1 in `CHANGELOG.md`: about 207.

## Not done

- No mechanism enforces the claim: no hook, script or deny rule refuses a second run. It is the skills' text, held by a
  text test. The security model row stays "not enforced yet".
- Runs under the same login are not told apart by the assignment, and no tie-break between their comments is added
  (Risks, Left).
- A board pick without a number does not skip an issue assigned to someone else in `/spec` and `/next`. It stops on it
  (decision 9). The board listing and its `--jq` do not change.
- The driver (`scripts/drive.sh`) does not read assignees. No script changes.
- `/next` and `/fix` do not remove their assignee after the merge. No run removes an assignee it did not add, except
  `/spec` step 6 and `/spec`'s rerun with nothing to do (decision 6), which remove only the run's own login.
- `/spec`'s take still passes no `--issue` (iteration 79 left that for a story of its own).
- The iteration-number claim (criterion 4) is unchanged. `/story`, `/check`, `/control`, `/status` and `/init` do not
  claim, because they do not take an issue to work on.
- No new status, label, config key, report step or allow rule. The status flow and the slot marker are unchanged.

## Left

- The maintainer's call: two runs under the same login keep a window of a few seconds in which both can pass the claim
  (Risks). Closing it needs a tie-break, for example the earliest claim comment wins. That is not asked for and would be
  a story of its own.
- The maintainer's call: the driver may start `/next <n>` again and again for an Approved story assigned to another
  login, each step refused and changing nothing, until its time limit. Teaching the driver's pick about assignees is a
  change to `scripts/drive.sh` and is not in this story.
