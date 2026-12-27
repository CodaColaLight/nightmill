# Iteration 142: a project can turn the maintainer's approval of specs off and on

Status: delivered in iteration 142 (PR #702)

Story #522, epic #518. A new key, `approval.required`, on by default and read from the base branch only, says whether a
person approves each spec. With it off, `scripts/approval.sh --by-rule`, which `/spec` already runs at its stop for
`approval.byRule` (iteration 129), sets Approved for every story whose spec is reviewed with no open blocking finding,
merged, green and without a story trigger, and marks it on the board with the label `approval-off`. Every other story
waits for the maintainer, and Ready stays the maintainer's. The files that change are under "Files touched".

## Story trigger and manual check

Story trigger: a change to the status flow or who sets a status; a new, renamed or removed config key.

- *A change to the status flow or who sets a status*: yes. The eight statuses and their order stay; in a project that
  turns the key off, a script sets Approved for more stories than `approval.byRule` allows. Decision record 0012 says so.
- *A new, renamed or removed config key*: yes, `approval.required`. The previous version ignores it and only warns in
  `validate-config`, so there approval stays on.
- *A change to the slot marker format*: no.

The pull request is not auto-merged. The manual check of `verification.manualCheckPaths` applies: files under `skills`
change. Its steps are under "Tests".

`scripts/approval.sh` stays bash and runs on Linux and macOS and in Git Bash on Windows. Its smoke steps are new cases in
`tests/smoke-approval.sh`, with one section each in `tests/smoke-guard.sh` and `tests/smoke-step.sh`.

## Facts this rests on

Read on this branch at f207e0b, on 2026-12-27. Nothing was run against GitHub, except one read of its GraphQL schema for
the last fact.

- `approval.sh --by-rule` checks twelve conditions (iteration 129, decision 3). Only the priority (4) and the areas (5)
  belong to the lists of `approval.byRule`; the others are what this story asks for, or protect it.
- Iteration 129, decision 1 made the object `approval` with room for this story's key.
- `/next`, `scripts/pick.sh` and the driver start a story only at Approved. A story the script sets there needs no
  change in the last two.
- The guard sees tool calls, not the `gh` calls inside a script. It and `scripts/step.sh` refuse Ready and Approved
  whatever the configuration says.
- While the agent runs as the maintainer's login, a status the script set has an admin as its actor. The plain mode of
  `approval.sh` then takes it for a person's approval and reads nothing else.
- `/spec` does not check whether the issue's body was edited after Ready. `/next` and the script check only edits after
  the spec comment.
- GitHub's board shows an issue's labels. `/init` creates the labels `approved` and `blocked`, whose names are fixed.
- A board value (`ProjectV2ItemFieldSingleSelectValue`) has `updatedAt`, the time it was last changed. The re-check's issue
  query reads the values of the board's fields already, without that time.

## Decisions

1. **The key.** `approval.required`, a boolean, default `true`. Approval is off only when the value is the boolean
   `false` in the base branch's configuration (`scripts/lib/baseconfig.sh`). Absent, `true`, any other value, and a
   fallback of `baseconfig.sh` to the working tree are on. With approval off, `approval.byRule` is not read: its stories
   are a part of those that pass anyway.

2. **Who turns it off or on.** Only the maintainer, by merging a change of `.claude/nightmill.json` into the base branch.
   An agent writes that change only when the maintainer asks for it, and never enables auto-merge on it (the rule for
   paths under `.claude/`). No skill, script or question offers it.

3. **What passes.** With approval off, `approval.sh --issue <n> --by-rule` checks these conditions of iteration 129,
   decision 3, in this order and unchanged, except as said here:
   - `status` (2): Spec review. So Ready is never set and no story skips its spec.
   - `story` (3): open, a story, not a bug or an epic.
   - `spec comment` (6): exact, so without the tail for an open blocking finding.
   - `body` (7): not edited after that comment.
   - `once` (8): no later comment of the script's login starts with `Approved by rule: ` or `Passed with approval off: `.
   - `merged` (9), with its wait for the auto-merge.
   - `review` (10): the last review of the specReviewer role has 0 blocking findings.
   - `checks` (11): `SUCCESS`.
   - `story trigger` (12): the merged spec says `Story trigger: none.`

   The first that fails is named, nothing changes, and the story waits for the maintainer at Spec review. The priority
   and the areas are neither checked nor required.

4. **What still stops a story**: a condition of decision 3; the maintainer, who moves it back (it then does not pass again
   on the same spec comment, and only an admin's approval starts it, decision 7); the pause and the limits; and turning
   approval on again before `/next` starts it (decision 7).

5. **The mark on the board** is the label `approval-off`, a fixed name like `approved`. The board shows for a story at
   Approved or later:
   - with the label: it passed with approval off (one exception, in decision 8: a label left on after a move back);
   - without it: a person approved it. The exception is a story that passed by `approval.byRule`, whose comment
     `Approved by rule: ...` says so, as today (see "Left").

   The absence is the mark for a person, because with approval on nothing may change, and a label for every approval
   would be a new write in every project. Before Approved the label says nothing. It is never read as an approval:
   adding it passes nothing.

6. **Setting it.** When all conditions hold, the script does these in order:
   1. looks up the ids, as today;
   2. adds the label (`gh issue edit <n> --repo <o>/<r> --add-label approval-off`);
   3. sets Approved and reads it back;
   4. posts the comment of rule 2.

   When the label cannot be added, for example because the repository does not have it, nothing else happens (exit 4).
   When a later step fails, the script does what it does today for that step. It then removes the label only when the
   status is not left at Approved: the edit to Approved failed, the read-back shows another status, or the status was set
   back to Spec review. When the status could not be set back, the story stays at Approved and the label stays on it. The
   label comes first, and goes last, so that no story the script set is at Approved without its mark.

7. **How `/next` tells the two apart.** The plain mode gets a flag, `--marked`. `/next` passes it when the issue's labels,
   which it has read already, contain `approval-off`. With `--marked`, or with approval off, and the last status change
   being to Approved, the script reads its login and the issue's comments. It looks for the last comment of that login
   that starts with `Passed with approval off: ` and is later than the spec comment.
   - *No such comment, or the change to Approved is later than it*: a person may have approved. The plain mode goes on as
     today: an admin's change is found, anyone else's is refused.
   - *The change is not later than it*: the script made the change, whoever its login is.
     - Approval is on: exit 1 with the line of rule 1. The maintainer sets Approved again (moves the story away and back).
     - Approval is off: the conditions of decision 3 are checked again, without `status` and `once`. All hold: exit 0
       with the found line of rule 1. Otherwise exit 1 with the reason.

   With approval off, a change to Approved that is not an admin's gets the same comparison before the refused line, and
   there a comment `Approved by rule: ` counts too, so a story that passed by rule before the switch is not stuck. Only a
   change that is not later than the comment is checked again. A later one is refused without that check, whatever the
   conditions say: the old comment never covers a new change.

   With approval off, a change that cannot be read from the timeline (today's fallback, for example a status field that is
   not `Status`) is compared by the `updatedAt` of the board's status value, which the issue query then also reads. Not
   later than the comment, and all conditions hold: exit 0 with the found line. Later, absent or not readable, no
   comment, or a condition that fails: today's fallback line (exit 3), and `/next` looks for an admin's label or review.

   A failed read of the login or the comments is exit 4 when the change itself was read. With approval on and no
   `--marked`, the plain mode makes exactly today's calls.

8. **A mark that is no longer true.** The maintainer may move a passed story back and approve it later by hand. No script
   runs at that moment, so the label goes in one of two ways:
   - the maintainer removes it when moving the story back; the comment of rule 2, the README and 0012 say so;
   - otherwise `/next` removes it right after its claim, when the label is on the issue and the approval found is not one
     with approval off. A failure prints a line and the run goes on.

   A label the maintainer did not remove is wrong from the approval by hand until `/next` starts the story (see "Left").

9. **Stories already waiting.** Turning approval off moves nothing on its own. A story at Spec review passes when
   `/spec <n>` runs on it again: the call is then an unfinished step, as with `approval.byRule`. Turning it on again
   does not stop a story that is at In progress or later.

10. **The guard does not change.** `scripts/guard.sh` and `scripts/step.sh` refuse every status edit to Ready or Approved
    in both settings. The only way to pass that is new is the call of decision 3, which the guard lets through today.

11. **What an outsider gains with approval off** (for the README's security model, rule 5):
    - The maintainer's look at the issue before Ready is the last one by a person before the code merges, for a story
      that passes.
    - Whoever can edit the issue (its author, also an outsider on a public repository, and anyone with the Write role
      or more) can change its text after Ready and before `/spec` reads it. The spec is then written from text the
      maintainer did not see, and no person reads that spec. Only the data rule and the reviewers, both models, stand in
      between.
    - After the spec comment an edit only makes the story wait.
    - They cannot set Ready, pass a story with an open blocking finding, a red check or a named story trigger, or turn
      approval off. Whoever can merge into the base branch can turn it off.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A decision record says what turning approval off means for the flow, who may turn it off and what still stops a story | Rule 6; decisions 2, 3, 4 |
| 2 | A configuration key turns approval on or off, with on as the default, read from the base branch only | Decision 1; rule 4 |
| 3 | With approval on, everything behaves as today | Decisions 1, 5, 7 |
| 4 | With approval off, a story whose spec has no open blocking finding is implemented without a person setting Approved | Decisions 3, 6, 7; rule 3 |
| 5 | With approval off, a spec with an open blocking finding or a story trigger still waits for the maintainer | Decision 3 (`spec comment`, `review`, `story trigger`) |
| 6 | The board shows for every story how it passed the gate: approved by a person, or passed with approval off | Decisions 5, 6, 8; rule 2; two gaps, under "Left", both accepted by the maintainer |
| 7 | The guard still refuses every way of passing the gate that the decision record does not name | Decisions 7 (the comparison), 10 |
| 8 | Ready stays set only by the maintainer in both settings | Decision 3 (`status`); decision 10 |

### Rules

`<A>` is `board.statuses.approved`, `<SR>` `board.statuses.specReview`, `<o>/<r>` `<owner>/<repo>`, `<t>` a time in UTC.

1. **The lines of `scripts/approval.sh`.** The usage is `usage: approval.sh --issue <n> [--by-rule | --marked]`; both flags
   together, or one twice, are a usage error (exit 2). The exit codes keep their meaning. New lines, with approval off
   unless said otherwise:
   - `--by-rule`, passed (0): `Passed with approval off: #<n> was set to <A> on the board by approval.sh; the label approval-off and the comment on #<n> say so.`
   - `--by-rule`, not passed (5): `#<n> waits for the maintainer: <reason> (approval.required is false).` The reasons are
     those of iteration 129, and for `once` `it already passed at <t>`.
   - `--by-rule`, the label cannot be added (4): `Stopped: approval.sh could not apply the rule to #<n>: the label approval-off: <gh's first line>. Nothing was changed; the status stays <SR>.`
   - The other stops of `--by-rule` stay. When the label is still on the issue after one, because the status could not be
     set back or because the removal failed, the line ends with ` The label approval-off is still on #<n>.`
   - Plain mode, found (0): `Approval of #<n>: set to <A> with approval off (approval.required, the comment of <t>), and every condition still holds.`
     It starts as `/next`'s found test needs.
   - Plain mode, refused (1), a condition fails: `Stopped: #<n> passed with approval off (the comment of <t>), but <reason>. Nothing was changed; the status stays <A>. An admin of <o>/<r> sets <A> again.`
   - Plain mode, refused (1), the change is not covered by a comment: today's refused line, then
     ` It did not pass with approval off: <reason>.` The reason is the first of these that fits, `<me>` being the script's
     login:
     - no spec comment: `no spec comment of <me> is on it`;
     - no comment that counts (decision 7) after the spec comment:
       `no comment of <me> that starts "Passed with approval off: " or "Approved by rule: " is later than the spec comment of <t>`;
     - a change later than that comment: `the change is later than the comment of <t>`.

     With approval on, also with `--marked`, today's refused line has no such ending.
   - Plain mode, refused (1), `--marked` and approval on: `Stopped: #<n> passed with approval off (the comment of <t>), and approval is on now. Nothing was changed; the status stays <A>. An admin of <o>/<r> sets <A> again.`
   - Plain mode, the comparison cannot be read (4): `Stopped: the approval of #<n> could not be read: <what>: <gh's first line>. Nothing was changed; the status stays <A>.`

   With approval on and `approval.byRule` off, `--by-rule` prints today's `approval.byRule is off` line.
2. **The comment**, one body:
   ```
   Passed with approval off: approval.sh set <A> on #<n> at <t>; no person approved this spec. approval.required is false in the configuration on <base>.
   - spec comment: <its created_at>; the body of #<n> was not edited after it
   - review: specReviewer role on <m>, 0 blocking, <a> advisory (the Review section of PR #<pr>)
   - spec pull request: #<pr> by <login>, merged into <base> at <mergedAt>, checks SUCCESS
   - story trigger: none (the spec <path> says "Story trigger: none.")
   - to approve it by hand after moving it back, remove the label approval-off first
   ```
3. **The skills.**
   - `skills/spec/SKILL.md`, step 6: the call runs when `approval.byRule.enabled` is `true` or `approval.required` is
     `false`. On exit 0 with approval off, the stop message says the spec passed with approval off and `/next` implements
     it. The other exits stay. `skills/spec/resume.md`: the same condition for the unfinished step.
   - `skills/next/SKILL.md`, **The approval**, step 0: `--marked` when the labels contain `approval-off`; the new lines are
     named. After **The claim**: decision 8, with
     `gh issue edit <n> --remove-label approval-off`; a failure prints the new line `next.approval-label-not-removed` of
     `scripts/lib/lines.txt`: `The label approval-off could not be removed from #{n}: {message}. A person approved this spec.`
   - `skills/workflow/SKILL.md`: the Approved row adds `, or for every story that meets the conditions when
     approval.required is false (**Approval off** below)`. A paragraph **Approval off.** after **Approved by rule.** gives
     the key, the conditions, the mark, `/next`'s check and a link to 0012. In **Hard rules** the exception names both
     keys and records 0009 and 0012, and adds: never post a comment that starts `Passed with approval off: `, never add the
     label `approval-off`, and never change `approval.required` unless the maintainer asks.
   - `skills/init/SKILL.md`: the label table gets `approval-off`, `BFD4F2`, `Passed the Approved gate with approval.required false; no person approved the spec`.
4. **The configuration.**
   - `schema/nightmill.schema.json`: `approval.required`, boolean, default `true`, described as: `true or absent: the maintainer
     approves each spec (or approval.byRule passes it). false: scripts/approval.sh --by-rule sets Approved for every story
     that meets the conditions of docs/decisions/0012; the others still wait for the maintainer. Read from the base branch
     only.` The description of `board.statuses.approved` names the key too.
   - `templates/nightmill.example.json`: `"approval": { "required": true, "byRule": ... }`.
   - This repository's own configuration does not change.
5. **`README.md`.**
   - The Approved row, as in rule 3, and one sentence after the paragraph on the two gates.
   - The row of `scripts/approval.sh`, and a row `approval.required` in the configuration table.
   - The security model: the paragraph on `approval.byRule` gets a sentence on this key; **Who can influence it** gets the
     bullet **Anyone who can edit an issue, with approval.required false** with decision 11; **What is enforced** gets a row
     **Passed with approval off** that names the script, `/next`'s check and #522.
   - That whoever moves a passed story back removes the label `approval-off` (decision 8).
   - How an existing project gets the label: `/nightmill:init` again, or the `gh label create` command.
6. **The decision record** `docs/decisions/0012-the-approval-of-specs-can-be-turned-off.md`, in the form of 0009, at most
   45 lines. `Status: accepted by the maintainer's approval of the spec of iteration 142 (#522)`; `Amends: who sets
   Approved in 0006, 0007 and 0009, for a project with approval.required false`. It holds:
   - what approval off means: the statuses and their order stay, a script sets Approved, never the model;
   - who may turn it off (decision 2), the conditions (decision 3) and what still stops a story (decision 4);
   - the mark (decision 5) and who removes it (decision 8), and that Ready is the maintainer's in both settings;
   - that the call of decision 3 is the only new way through the gate, and that its comment never covers a later change to
     Approved (decision 7);
   - why, with decision 11 in short.

   The Status lines of 0006, 0007 and 0009 get `; amended by 0012 for a project with approval.required false`.

## Tests

`tests/smoke-approval.sh` gets a section `approval off`, with the fake `gh` and the fixtures of iteration 129. The fake
also answers `issue edit` with `--add-label` and `--remove-label`, and can fail each, and can fail only the `item-edit`
back to Spec review. "Off" is `required` `false` on `main`.

- Criterion 1: `tests/test-approval.sh`: 0012 exists, has at most 45 lines and names `approval.required`, `--by-rule`,
  `approval-off` and `Ready`; 0006, 0007 and 0009 contain `amended by 0012`.
- Criterion 2: `tests/smoke-approval.sh`:
  - *values*: absent, `true` and `"false"` (a string) → `--by-rule` prints today's `approval.byRule is off` line, no call.
  - *base only*: `false` in an uncommitted edit, and in a local commit that is not pushed → on. `false` on `main` and
    `true` in the checkout → off.

  `tests/test-approval.sh`: the schema has the key as a boolean with default `true` and a description; the example and the
  README's table have it. `tests/smoke-validate.sh`: `false` is valid, `"no"` is an error.
- Criterion 3: every case `smoke-approval.sh` has today passes with its lines and calls unchanged, except the usage line.
  The case *by rule passes* runs once more with `required` `true`: same output, same calls, no label.
- Criterion 4:
  - *passes*: board Medium, no area label, everything else right → 0 with the line of rule 1; the log holds, in order,
    one add of the label, one `item-edit` to Approved and one comment, equal to rule 2 line for line.
  - *found*: at Approved by a login that is not an admin, and by an admin, each with the comment → 0 with the found line
    and no write.
  - *writes fail*: the label → 4 and no `item-edit`; the `item-edit` → 4 and the label removed; the comment → 4, the
    status back at Spec review and the label removed; the read-back not Approved → 4 and the label removed.
  - *set back fails*: the comment and the `item-edit` back to Spec review both fail → 4, the log holds no
    `--remove-label`, and the line says that the status is Approved without the comment and ends with
    ` The label approval-off is still on #5.` The comment fails, the status is set back and the removal fails → 4 and
    the same ending.
- Criterion 5: the blocking tail on the spec comment; `1 blocking`; a named story trigger; no trigger line; red checks; an
  unmerged pull request; an edited body; an earlier pass → 5, each with its reason, and no write.
- Criterion 6:
  - *a person approves later*: an admin's change to Approved later than the comment, with `--marked` → today's found line.
  - *approval on again*: `--marked`, `required` absent, the change not later than the comment → 1 with its line, for an
    admin's login too. Without `--marked` → today's lines and calls.
  - *no comment*: a change by a login that is not an admin, with `--marked` and no comment. Approval off → 1, and the line
    is today's refused line with the "no comment" ending of rule 1; without a spec comment, with the "no spec comment"
    ending. Approval on → 1 with exactly today's refused line.
  - `tests/test-approval.sh`: `/next` names `--marked` and the removal of the label; `/init` lists the label.
- Criterion 7: `tests/smoke-guard.sh`: with `required` `false`, the `item-edit` and the mutation that name Approved are
  refused with today's line, and `approval.sh --issue 5 --by-rule` and `--marked` pass the guard. `tests/smoke-step.sh`:
  `--status Approved` still exits 6 with no call. `tests/smoke-approval.sh`, approval off and every condition holding:
  - *moved back, then set by another*: a change to Approved by a login that is not an admin, later than the comment, with
    and without `--marked` → 1, the line ends with the reason of rule 1, and the log holds no pull request query. The same
    with a comment `Approved by rule: `. At the same second as the comment, or earlier → 0.
  - *another status field*: `updatedAt` later than the comment, and absent → 3 with today's fallback line; not later → 0.
- Criterion 8: with approval off, `--by-rule` on a story at Ready, Backlog, Spec and In progress → 5 and no `item-edit`.
  The two tests of criterion 7 also try Ready.

**The manual check**, in a test project with its own board, from a checkout of the branch with `claude --plugin-dir`:
1. Without the key, run `/spec` on a Ready story: it stops at Spec review, and no label is added.
2. Merge `approval.required` `false`, create the label and fetch. Run `/spec` on a small Ready story: it ends at Approved,
   the board shows `approval-off`, and the comment is there. `/next` implements it.
3. Run `/spec` on a story that adds a config key: it stays at Spec review and the line names the story trigger.
4. Move a passed story back to Spec review and set Approved by hand, leaving the label: `/next` starts it and removes the
   label.
5. Let a story pass, merge `approval.required` `true` and fetch: `/next` stops with the line that approval is on now.

## Files touched

- `scripts/approval.sh`: decisions 1, 3, 6 and 7, rules 1 and 2, and its header.
- `scripts/lib/lines.txt`: the line of rule 3.
- `skills/spec/SKILL.md`, `skills/spec/resume.md`, `skills/next/SKILL.md`, `skills/workflow/SKILL.md`,
  `skills/init/SKILL.md`: rule 3.
- `schema/nightmill.schema.json`, `templates/nightmill.example.json`: rule 4.
- `README.md`: rule 5.
- `docs/decisions/0012-the-approval-of-specs-can-be-turned-off.md` (new); the Status lines of 0006, 0007 and 0009.
- `tests/smoke-approval.sh`, `tests/test-approval.sh`, `tests/smoke-guard.sh`, `tests/smoke-step.sh`,
  `tests/smoke-validate.sh`: as under "Tests".
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 142 (#522): a project can turn the maintainer's approval of specs off: with the new key approval.required false on the base branch (default true), scripts/approval.sh --by-rule, which /spec runs at its stop, sets Approved for every story whose spec is reviewed with 0 blocking findings, merged with green checks and says "Story trigger: none.", adds the label approval-off and comments; every other story still waits for the maintainer. /next checks the conditions again, and refuses such a story when approval is on again. Ready stays the maintainer's, and the guard and step.sh refuse what they refused. docs/decisions/0012 amends who sets Approved. An existing project needs the label approval-off (/init again).`

## Risks

- **No person reads the spec.** That is the setting's purpose; decision 11 and the README say what it costs. The key is
  off only on the base branch, and one merge turns it on again.
- **The story trigger is a line the writer states** and the spec reviewer checks. A wrong `none.` that the reviewer misses
  lets a story pass, as with `approval.byRule`.
- **One login.** While the agent runs as the maintainer's login, a person's approval and the script's are told apart only
  by the comment and the times. Someone who removes the label hides the pass from `/next` once approval is on again.
- **A project without the label.** Every story then stops at Spec review with a line that names the label. It fails safe.
- `skills/workflow/SKILL.md` and `schema/nightmill.schema.json` are hot files: do not implement this beside another story
  that changes them.
- **The check is over its budget.** The new cases use the existing repository and the fake `gh` of `smoke-approval.sh`.

## Size estimate

L: about 480 lines: 130 in `scripts/approval.sh`, 230 in the tests, 50 in the skills and `lines.txt`, 70 in the README, the
record, the schema and the other files.

## Not done

- The Ready gate cannot be turned off.
- No queue, no page and no button for the setting; those are other stories of the epic.
- No setting per story, area or priority. With approval on, `approval.byRule` does that.
- `/spec` does not start `/next`. The story goes on when `/next` or the driver picks it.
- The driver does not run `/spec`, as today.
- No label for a story a person approved or that passed by `approval.byRule` (decision 5).
- `/nightmill:status`, the dashboard and the companion show nothing new.
- No check for an issue edited between Ready and the start of the spec (see "Left").

## Left

- **An edit after Ready.** With approval off, an edit of the issue between Ready and the spec can reach the code with no
  person having read it (decision 11). The issue asks only that the README says so. A further condition, that the body was
  not edited after the maintainer set Ready, would close it, but a small correction by the maintainer would then also make
  the story wait. The maintainer decides whether to add it here or as its own story.
- **A label left on after a move back (accepted).** The maintainer moves a passed story back, leaves the label
  `approval-off` on and approves by hand. The board then shows the wrong way through the gate until `/next` starts the
  story and removes the label (decision 8). Closing it needs something that runs when a person changes the board, which
  nightmill does not have. The maintainer accepted this gap on #522 on 2026-12-27: "i accept that gap. manual intervention
  can break the state".
- **A story that passed by `approval.byRule` (accepted).** It has no mark on the board, so there it looks like one a person
  approved; only its comment `Approved by rule: ...` tells them apart (decision 5). This happens only with approval on,
  where criterion 3 asks that everything behaves as today, so this spec adds no label. The maintainer accepted this
  gap on #522 on 2026-12-27: "Accept the gap".
