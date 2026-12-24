# Iteration 129: a project can let a reviewed, merged, low-risk spec pass Approved by a rule a script applies

Status: draft, awaiting approval (#653)

Story #653 of epic #47 (unattended runs). A new config key, `approval.byRule`, off by default and read from the base
branch only, names the priorities and areas of stories whose spec may pass Approved without the maintainer. A new mode
of `scripts/approval.sh`, `--by-rule`, checks every condition of the rule and, only when all hold, sets Approved on the
board itself, reads it back and comments on the issue naming each condition. `/spec` runs it at its stop (step 6);
`/next`'s board route re-checks the rule for an Approved it did not see an admin set. Every other story waits for the
maintainer, and the guard and `scripts/step.sh` still refuse every other way to set Approved. Files that change:
`scripts/approval.sh`, `skills/spec/SKILL.md`, `skills/spec/resume.md`, `skills/next/SKILL.md`,
`skills/workflow/SKILL.md`, `agents/spec-reviewer.md`, `templates/spec.md`, `schema/nightmill.schema.json`,
`templates/nightmill.example.json`, `README.md`, the new `docs/decisions/0009-approved-can-be-set-by-a-rule.md`, the
Status lines of decision records 0006 and 0007, `tests/smoke-approval.sh` and its fixtures, `tests/test-approval.sh`,
`tests/smoke-guard.sh`, `tests/smoke-step.sh`, `tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: a change to the status flow or who sets a status; a new, renamed or removed config key.

- **A change to who sets a status** (the first of `escalation.storyTriggers`). The eight statuses and their order do
  not change; Approved gets a second setter, `scripts/approval.sh --by-rule`, only in a project that turns the key on.
  That is written in the new decision record 0009 (rule 9), which amends the "only the maintainer sets Approved" rule
  of 0006 and 0007 for such a project. The pull request withholds auto-merge and the maintainer merges it after
  reading 0009.
- **A new config key**: `approval.byRule` with `enabled`, `priorities` and `areas` (decision 1). Compatible holds: an
  older version reads a config with the key as an unknown key, a warning of `validate-config`, and never sets Approved
  by rule; a config without the key behaves as today.
- *A change to the slot marker format*: no.

**The manual check applies**: `skills/next/SKILL.md`, `skills/spec/SKILL.md`, `skills/spec/resume.md`,
`skills/workflow/SKILL.md` and `agents/spec-reviewer.md` are under `verification.manualCheckPaths`. Its steps are in
Tests.

**Shells.** `scripts/approval.sh` stays bash (decision record 0004); its new mode gets cases in `tests/smoke-approval.sh`,
already a step of `tests/check.sh`, so CI runs them in the bash job, on macOS (bash 3.2) and in Git Bash. No PowerShell
file.

## Facts this rests on

Read on `spec/129-auto-approve-by-rule` at de7ba0f (equal to `main`), on 2026-12-24, read only.

- **Areas are labels, several per story; the board holds one.** #653 carries `area:scripts`, `area:skills`,
  `area:schema`, `area:docs` and `prio:medium`; `/story` step 4 adds one `labels.areaPrefix` label per area and one
  `labels.priorityPrefix` label, and step 5 sets the single-select fields `board.areaField` and
  `board.priorityField`. `scripts/pick.sh` and the fast lane of `/fix` read the priority from the board field.
- **The guard sees only tool calls.** `scripts/guard.sh` refuses `gh project item-edit` with the option id of Ready or
  Approved and the GraphQL mutation naming it; `bash <path>/scripts/approval.sh ...` passes (case "next approval board
  script" of `tests/smoke-guard.sh`), and the gh calls inside a script are not seen. `scripts/step.sh` refuses
  `--status` Ready or Approved with exit 6 before any call.
- **The records the rule reads exist today.** `/spec` step 5 posts `Spec: <path> (PR #<pr>). Waiting for approval.`
  (`spec.comment-waiting` in `scripts/lib/lines.txt`), with the tail `spec.comment-blocking-tail` after it when a
  blocking finding is open; the spec pull request body has the `## Review` section with `- Reviewer: specReviewer
  role on <model>` and `- Findings still open: <b> blocking, <a> advisory` (`skills/workflow/findings.md`, "The pull
  request"). `/next` already stops when the issue body was edited after the spec comment.
- **No mechanical record of a story trigger exists.** The section `## Story trigger and manual check` of a spec is
  prose, and `escalation.storyTriggers` are sentences; nothing a script can compare (decision 7).
- **`approval.sh` and its allow rule.** Group D of `/init`'s run permissions grants
  `Bash(bash "<P>/scripts/approval.sh" *)`, so a new flag of the same script needs no new rule and no change of the
  count `27 + 25 × worktrees.slots`.
- **Booleans.** The schema has boolean keys (`parallel.roomCheck`, `worktrees.specWarmup`, `control.paused`) and
  `scripts/lib/validate.awk` checks them; an unknown key is a warning, an error only under `--strict`.

## Decisions

1. **The key.** `approval.byRule`, an object: `enabled` (boolean, default `false`), `priorities` (array of names from
   `board.priorities`, default `[]`) and `areas` (array of names from `areas`, default `[]`). It is on only when
   `enabled` is `true` on the base branch's config (`scripts/lib/baseconfig.sh`, as every script reads it); absent,
   `false` or any other value is off. With it on and an empty list no story passes. A name not in `board.priorities`
   or `areas` matches nothing (as `review.fastLane.priorities`). Reason: "off by default" is explicit and an allow-list
   alone could not be off while kept in the file; the `approval` object leaves room for #522's key.
2. **Who applies it.** `scripts/approval.sh --issue <n> --by-rule`, never the model: it reads every record itself,
   decides and sets the status with its own gh calls. `/spec` runs it once at its stop (rule 3); `/next` never sets
   Approved, and its board route re-checks the rule read-only (decision 9). `scripts/step.sh` keeps refusing Approved
   and the guard does not change. Reason: the story asks for a script and the guard already lets the plugin's scripts
   run; `/spec` is the run that sees the spec pull request merge.
3. **The conditions**, checked in this order; the first that fails is named and nothing is changed:
   1. `on`: decision 1.
   2. `status`: the issue's item on the configured project has the status `board.statuses.specReview` in
      `board.statusField`. A story at Backlog, Ready, Spec or any later status never passes, so Ready is never set and
      nothing moves back.
   3. `story`: the issue is open, has the label `labels.story` and neither `labels.bug` nor `labels.epic`.
   4. `priority`: the item's `board.priorityField` value is set and is on `priorities` (exact), and every label of the
      issue that starts with `labels.priorityPrefix` is `<prefix><a name on priorities, lower case>`.
   5. `areas`: the issue has at least one label starting with `labels.areaPrefix`; every such label's rest is on `areas`
      (exact), and the item's `board.areaField` value, when set, is on `areas`.
   6. `spec comment`: of the comments whose author is the login the script runs as (`gh api user`), the last one whose
      body starts `Spec: ` and contains `Waiting for approval.` is, with trailing white space removed, exactly
      `Spec: <path> (PR #<pr>). Waiting for approval.` (no blocking tail), `<pr>` 1 to 9 digits, `<path>` starting
      `<iterations.specDir>/`, made of `A-Za-z0-9._/-`, ending `.md`, with no `..` part.
   7. `body`: the issue's `lastEditedAt` is empty or not later than that comment's `created_at`.
   8. `once`: no comment of that login whose body starts `Approved by rule: ` is later than the spec comment. A story the
      maintainer moves back from Approved after it passed stays with the maintainer.
   9. `merged`: pull request `<pr>` is `MERGED`, its base is `git.baseBranch` (default `main`), its author is that
      login, and its `editor` (the last editor of the body) is empty or that login. **The wait for the merge**: when
      the first pull request query reads `OPEN` with `autoMergeRequest` not null and the rollup `SUCCESS` (green checks
      land before the auto-merge does, and `watch-checks.sh` exits 0 on green without waiting for `MERGED`), the script
      waits for it: at most 18 rounds of `sleep <pause>` then `gh pr view <pr> --json state --jq .state`, `<pause>` 10
      seconds (the environment variable `NIGHTMILL_APPROVAL_PAUSE`, a whole number 0 to 60, overrides it, for the
      tests; any other value is 10). At `MERGED` it runs the pull request query once more and checks this condition
      and the next ones on that answer; `CLOSED`, or `OPEN` after the 18th round, fails this condition. `OPEN` without
      auto-merge, or with a rollup that is not `SUCCESS`, fails at once, with no wait. A read that fails in the wait is
      exit 4. No other condition waits.
   10. `review`: its body has exactly one line `## Review`; the lines after it, up to the next line starting `## ` or
       the end, hold exactly one line `- Reviewer: specReviewer role on <m>` (`<m>` not empty) and exactly one line
       `- Findings still open: <b> blocking, <a> advisory` with `<b>` `0`.
   11. `checks`: the status check rollup of its last commit is `SUCCESS` (none, `PENDING`, `FAILURE`, `ERROR` or
       `EXPECTED` fail).
   12. `story trigger`: the file `<path>` on `git.baseBranch` (read from GitHub, decision 5) has a line exactly
       `Status: draft, awaiting approval (#<n>)`, a line exactly `## Story trigger and manual check`, and the first
       non-empty line after that heading is exactly `Story trigger: none.`
4. **Setting it.** After all hold: look up the status field's id and the option ids of `board.statuses.approved` and
   `board.statuses.specReview` (`gh project field-list`), set Approved with `gh project item-edit`, read the status
   back with the issue query again, then post the comment of rule 2. A read-back that is not Approved stops with no
   comment. A comment that fails sets the status back to Spec review (a second `item-edit`) and stops; when that fails
   too, the stop line says the status is Approved without the comment. Reason: the comment is the record a person and
   `/next` read; Approved never stays without it unless both writes fail, which the line names.
5. **The calls.** All through `gh_call` (`scripts/lib/gh.sh`), at most nine in `--by-rule` plus the wait of condition
   9 (at most 18 `pr view <pr> --json state --jq .state` and one more pull request query, so at most 28 in all):
   `api user --jq .login`;
   one `api graphql` issue query (state, `lastEditedAt`, labels, and of each project item its id, its project's id,
   number and owner, and the single-select values with their field names; only the item of `github.owner` (compared
   lower-cased) and `github.projectNumber` counts); `api repos/<o>/<r>/issues/<n>/comments --paginate` (author, time,
   body); one `api graphql` pull request query (`state`, `mergedAt`, `baseRefName`, `author`, `editor`, `body`,
   `autoMergeRequest { enabledAt }`, and
   `commits(last: 1)`'s `statusCheckRollup { state }`); `api -H 'Accept: application/vnd.github.raw+json'
   repos/<o>/<r>/contents/<path>?ref=<git.baseBranch>`; `project field-list`; `project item-edit`; the issue query
   again; `api repos/<o>/<r>/issues/<n>/comments -f body=<text>`. Every answer is parsed with `awk -F'\t'`, never an
   IFS read (iteration 101 decision 6). Reason: the spec must be the merged one, which a fetch-free `git show` may not
   have yet.
6. **Exits of `--by-rule`**, each with exactly one line on standard output and nothing on standard error (rule 1):
   `0` passed and set; `5` not passed (nothing changed); `4` a record could not be read or a write failed (a stop);
   `2` a usage error or a config that cannot be read (message on standard error). `--by-rule` without `--issue`, or
   given twice, is a usage error. Exits 1 and 3 belong to the plain mode only.
7. **The story trigger is read from one line of the spec.** The writer states it, the spec reviewer checks it, the
   script reads it: `templates/spec.md` asks the section `## Story trigger and manual check` to start with
   `Story trigger: none.` or `Story trigger: <the trigger, as configured>.`; `agents/spec-reviewer.md` point 5 makes
   a `Story trigger: none.` line on a change that is one of the triggers a blocking finding. A spec without the line
   never passes by rule, and its absence is no finding. Reason: the triggers are prose; a line the reviewer has
   checked is the only record a script can compare, and an older spec fails safe.
8. **Priority and areas from both records.** The board field and the labels are both read and must both be on the
   list (decision 3, conditions 4 and 5). Reason: the board holds one area, the labels all; a story must not pass by
   the one record that happens to fit.
9. **`/next` re-checks, read-only.** In the plain mode, with the key on, before printing the refused line (exit 1) or
   the fallback line (exit 3), `approval.sh` checks conditions 3 to 7 and 9 to 12 and, instead of 8, that a comment of
   the login starting `Approved by rule: ` is later than the spec comment. All hold: exit 0 with the found line of rule
   1. Otherwise the refused case prints today's refused line followed by ` The rule approval.byRule does not hold:
   <reason>.` and the fallback case prints today's fallback line unchanged. A read that fails in the re-check is a
   reason (`<what> could not be read: <gh's first line>`), never a new exit. An admin's change (exit 0 today) and exit 4
   are not re-checked. With the key off the plain mode makes exactly today's calls. Reason: a story that passed by
   rule carries the script's own login as the actor, which is not an admin when the agent runs as a separate login.
10. **What a person who can edit priority or area gains.** With the key on, anyone who can change an issue's labels
    (the Triage role or more) or its board fields (Write on the board) can make the spec of a story the maintainer set
    Ready pass Approved without the maintainer reading it, by putting its priority and areas on the lists before
    `/spec` stops or `/next` re-checks; and can make a story wait by taking them off. They cannot set Ready, edit the
    spec pull request after it merged unseen (author and editor are checked), pass a story whose body changed after the
    spec comment, whose last review left a blocking finding, whose checks were not green, or whose spec names a story
    trigger. The README says so (rule 7).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A decision record says who sets Approved by rule, the conditions that must all hold, and what still stops a story | Rule 9; decisions 2, 3 |
| 2 | A config key, off by default and read from the base branch only, holds the allow-list; in the schema with a description and default, in the example and in the README's configuration table | Decision 1; rules 5, 6, 7; Tests (smoke-approval cases 2 and 2a) |
| 3 | With the key absent or off, `/next` and the guard behave as today | Decisions 1, 9; rules 3, 4 |
| 4 | A story passes only when priority and all areas are on the list, the last review has 0 blocking findings, the spec PR is merged with green checks, and no story trigger applies | Decisions 3, 5, 7, 8 |
| 5 | A story that passes gets a comment naming each condition that held | Decision 4; rule 2 |
| 6 | The guard still refuses every other way for an agent to set Approved; the rule is applied by a script | Decisions 2, 4; rules 1, 4 |
| 7 | Ready stays set only by the maintainer | Decision 3 (condition 2); rule 4 |

### Rules

1. **`scripts/approval.sh`**: the usage line becomes `usage: approval.sh --issue <n> [--by-rule]`; the header names this
   spec and lists the `--by-rule` calls of decision 5 and the lines below. `<A>` is `board.statuses.approved`, `<SR>`
   `board.statuses.specReview`, `<o>/<r>` `<owner>/<repo>`, `<login>` the login of `gh api user`:
   - passed (0): `Approved by rule: #<n> was set to <A> on the board by approval.sh; the comment on #<n> names each condition.`
   - not passed (5): `#<n> waits for the maintainer: <reason> (approval.byRule).`, `<reason>` one of
     `approval.byRule is off`; `its status is <s>, not <SR>`; `it is not an open story`; `it has no priority on the
     board`; `its priority <p> is not on the list (<list>)`; `its label <l> is not a priority on the list (<list>)`;
     `it has no area label`; `its area <a> is not on the list (<list>)`; `no spec comment of <login> is on it`; `the
     spec comment of <t> is not exactly "Spec: <path> (PR #<pr>). Waiting for approval."`; `its body was edited at
     <t>, after the spec comment of <t>`; `it already passed by rule at <t>`; `PR #<pr> is <state>, not merged`; `PR
     #<pr> is still OPEN after <s> s of waiting for its auto-merge` (`<s>` 18 × `<pause>`); `PR
     #<pr> was merged into <b>, not <base>`; `PR #<pr> was opened by <a>, not <login>`; `the body of PR #<pr> was last
     edited by <e>`; `PR #<pr> has no Review section of the specReviewer role`; `the last review of PR #<pr> left <b>
     blocking findings open`; `the checks of PR #<pr> are <state or "none">, not SUCCESS`; `the spec <path> is not on
     <base>`; `the spec <path> is not the draft of #<n>`; `the spec <path> does not say "Story trigger: none."`.
     `<list>` is the list joined with `, `, or `empty`.
   - stop (4): `Stopped: approval.sh could not apply the rule to #<n>: <what>: <the first line of gh's message>. <state>`
     with `<state>` `Nothing was changed; the status stays <SR>.`, `The status was set back to <SR>.` or `The status
     is <A> without the comment; set it back to <SR> on the board.`
   - plain mode, found by rule (0): `Approval of #<n>: set to <A> by rule (approval.byRule, the comment of <t>), and every condition still holds.`
     It starts `Approval of #<n>: set to `, so `/next`'s found test does not change.
   The plain mode's other lines and exits stay as they are; it writes nothing in either setting.
2. **The comment**, posted as one body, `<t>` the script's UTC time (`date -u +%Y-%m-%dT%H:%M:%SZ`):
   ```
   Approved by rule: approval.sh set <A> on #<n> at <t>; no person approved this spec. The rule is approval.byRule of the configuration on <base>.
   - priority: <p> (the list: <list>)
   - areas: <a, ...> (the list: <list>)
   - spec comment: <its created_at>; the body of #<n> was not edited after it
   - review: specReviewer role on <m>, 0 blocking, <a> advisory (the Review section of PR #<pr>)
   - spec pull request: #<pr> by <login>, merged into <base> at <mergedAt>, checks SUCCESS
   - story trigger: none (the spec <path> says "Story trigger: none.")
   ```
3. **`/spec`** (`skills/spec/SKILL.md`, step 6): before showing the spec, only when the base configuration's
   `approval.byRule.enabled` is `true`, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/approval.sh" --issue <n> --by-rule`
   with the shell tool's timeout at 600000 ms, as for the watch calls (`skills/workflow/ci.md`, **The watch call**;
   the merge wait of condition 9, 18 × 10 s plus at most 28 gh calls, outlasts the default 120 s), and print its
   line. Exit 0: the stop message says the spec passed Approved by rule and `/next` implements it,
   instead of the sentences on the maintainer's approval. Exit 5: step 6 as today after the line. Exit 4, 2, another
   failure or a denied call: print the line (or `approval.sh failed: <the first line of the tool's answer>`) and go on
   as for exit 5. The call comes after the watch (green or out of time) and after a stop with a blocking finding open
   alike. The session does not wait for the merge itself and does not call the script a second time in the run: after
   a green watch the pull request is usually still `OPEN` with auto-merge on, and the script's own wait (condition 9,
   at most 18 × 10 s) covers the time until it merges. When the run ends with exit 5 or 4 (for example `is still OPEN
   after 180 s of waiting for its auto-merge`), the rule is applied again only by a later `/spec <n>` on the story at
   Spec review: `skills/spec/resume.md`: with the key on and the story at Spec review, the call is an unfinished step,
   so R1 and R2 run step 6 (and with it the call) and do not print `spec.every-step-done` before it ran; nothing else
   applies it again, and the maintainer may approve in the meantime as today. With the key off `/spec` makes no new
   call and prints nothing new.
4. **`skills/workflow/SKILL.md`**: the Approved row keeps `**only the maintainer**` in "Who sets it" and adds `, or
   scripts/approval.sh --by-rule when approval.byRule is on and every condition holds (**Approved by rule** below)`;
   a new paragraph **Approved by rule.** after **The approval.**: the key, the twelve conditions in short, the comment,
   `/next`'s re-check, that Ready and every other status are never set by it, and a link to 0009. **Hard rules**: after
   `Never set Ready or Approved.` the sentence `The one exception is scripts/approval.sh --by-rule, which /spec runs at
   its stop and which sets Approved only by the rule of approval.byRule (docs/decisions/0009); never set it another
   way, never post a comment that starts "Approved by rule: ".` `skills/next/SKILL.md`, bullet **The approval**, step 0:
   one sentence that with `approval.byRule` on the script also finds a story that passed by rule (the found line
   above) and that a refusal may end with ` The rule approval.byRule does not hold: <reason>.`; nothing else of the
   step changes. The guard (`scripts/guard.sh`) and `scripts/step.sh` do not change.
5. **`schema/nightmill.schema.json`**: a top-level `approval` object with `byRule` (object): `enabled` (boolean,
   default `false`), `priorities` and `areas` (arrays of strings, default `[]`), each described: `enabled` "true lets
   scripts/approval.sh --by-rule set Approved for a story whose spec /spec finished, when every condition of
   docs/decisions/0009 holds; read from the base branch only. false or absent: only the maintainer sets Approved.";
   the lists "Names from board.priorities (areas); a story passes only when its board field and every label of it are on
   the list. A name not there matches nothing. Empty: no story passes." `board.statuses.approved`'s description ends
   `Only the maintainer sets it, or scripts/approval.sh --by-rule under approval.byRule.`
6. **`templates/nightmill.example.json`**: `"approval": { "byRule": { "enabled": false, "priorities": ["Low"], "areas":
   ["docs"] } }` after `review`.
7. **README.md**: The flow's Approved row adds the same text as rule 4, and the paragraph after "Two gates belong to the
   maintainer" one sentence on `approval.byRule` with a link to 0009; the scripts table row of `scripts/approval.sh`
   becomes `Who last set the issue's board status to Approved and whether that login is an admin, for /next's approval
   check (read only); with --by-rule, applies approval.byRule: sets Approved and comments when every condition holds.`;
   the configuration table gets `` | `approval.byRule` | Whether a reviewed, merged spec of a story whose priority and
   areas are on `priorities` and `areas` passes Approved by rule (`enabled`, default false; both lists default empty);
   read from the base branch only ([0009](docs/decisions/0009-approved-can-be-set-by-a-rule.md)) | ``; **Who can
   influence it** gets a bullet **Anyone who can edit an issue's priority or area, with approval.byRule on** with
   decision 10; **What is enforced** gets a row `` | Approved by rule | enforced by scripts/approval.sh --by-rule: it
   sets Approved only when every condition of 0009 holds, and /next re-checks them; the conditions' inputs are
   records others with Triage or Write can change (Who can influence it) | #653 | `` (the issue as a link).
8. **`templates/spec.md`** and **`agents/spec-reviewer.md`**: decision 7, one sentence each. The template's comment of
   `## Story trigger and manual check` begins `Start with "Story trigger: none." or "Story trigger: <the trigger, as
   configured>."`; the headings stay. Point 5 of the reviewer ends `; a line "Story trigger: none." on a change that is
   one of those triggers is blocking`.
9. **The decision record** `docs/decisions/0009-approved-can-be-set-by-a-rule.md`, in the form of 0007, at most 40
   lines: title `# 0009: a project can let scripts/approval.sh set Approved by a rule it names; every other story
   waits for the maintainer`; `Date:` the day the pull request opens; `Status: accepted by the maintainer's approval of
   the spec of iteration 129 (#653)`; `Amends: who sets Approved in 0006 and 0007, for a project with approval.byRule
   on`. `## Decision`: who sets it (decision 2), the twelve conditions (decision 3), the comment, what still stops a
   story (any condition failing, the key off, a story moved back after it passed, the maintainer's own refusal by
   moving it), that Ready is never set by it and the statuses and their order do not change. `## Why`: low-risk stories
   should not stop an unattended run; the one-login caveat of 0007 holds (the actor proves nothing; the conditions
   are re-read). The Status lines of 0006 and 0007 get `; who sets Approved amended by 0009 for a project with
   approval.byRule on`.

## Tests

- Criteria 4, 5, 6 and 7: **`tests/smoke-approval.sh`** gets a section `by rule` (same throwaway project, fake gh and
  log; the config on `main` adds `approval.byRule` `{"enabled": true, "priorities": ["Low"], "areas": ["docs"]}`
  unless a case says otherwise). The fake gh answers `api user` with `agent`, the issue query (query contains
  `projectItems`) from `$ISSUE`, the comment list from `$COMMENTS`, the pull request query (contains `pullRequest(`)
  from `$PR`, the contents read from `$SPEC` (absent: exit 1, `HTTP 404`), `project field-list` from a fixture,
  `project item-edit` by logging and writing the new option into `$ISSUE`'s status, and a comment post by logging its
  body to a file; `GH_FAIL=edit|comment|issue|view` fails that call. Fixtures in `tests/fixtures/approval/rule-*`. Cases:
  1. *passes*: Spec review, board Low and `prio:low`, `area:docs` and board Docs field `docs`, exact spec comment, body
     not edited, PR merged into `main` by `agent`, no editor, Review 0 blocking, rollup `SUCCESS`, spec with the two
     lines → 0 and the passed line; the log holds one `item-edit` with Approved's option id and one comment post whose
     body equals rule 2's text line for line.
  2. *off*: key absent; `enabled` `false`; `enabled` `"true"` (a string) → 5 `approval.byRule is off`, empty log.
  2a. *base branch only* (criterion 2): the config on `main` (committed and pushed) has no `approval.byRule`, and the
     checkout's `.claude/nightmill.json` turns it on (`{"enabled": true, "priorities": ["Low"], "areas": ["docs"]}`),
     once as an uncommitted edit of the main checkout's file and once committed on a local branch `local-on` that is
     checked out and not pushed; with every other fixture of case 1 → 5 `approval.byRule is off`, empty log, the
     checkout unchanged (`snap`). The reverse (on on `main`, `enabled` `false` in the uncommitted checkout file) → 0 as
     in case 1. In the plain mode with the same two checkouts and the fixtures of case 12 → 1 with exactly today's
     refused line and today's log. The checkout is restored after the case.
  3. *Ready* (criterion 7): status Ready → 5 `its status is Ready, not Spec review`; also Approved and Spec; no
     `item-edit` in the log.
  4. *priority*: board Medium; board Low with `prio:medium`; no board priority → 5, each its reason.
  5. *areas*: `area:docs` and `area:scripts` → 5 naming `scripts`; no area label; board area `skills` → 5.
  6. *review*: `1 blocking`; no `## Review`; `codeReviewer role` as reviewer; two `## Review` lines → 5.
  7. *pull request*: `OPEN` without auto-merge; base `trunk`; author `someone`; editor `someone`; rollup `FAILURE`,
     `PENDING` and null → 5, each its reason, and no `pr view` in the log.
  7a. *wait for the merge* (`NIGHTMILL_APPROVAL_PAUSE=0`; the fake gh answers `pr view <pr> --json state` from a
     counter file `$STATES`, one state per line): the first query `OPEN` with auto-merge on and rollup `SUCCESS`,
     then `OPEN`, `MERGED` → 0 and the passed line, the log holds two `pr view` calls and two pull request queries;
     `OPEN` 18 times → 5 `PR #5 is still OPEN after 0 s of waiting for its auto-merge`, 18 `pr view` calls and no
     `item-edit`; `CLOSED` at the second poll → 5 `PR #5 is CLOSED, not merged`; `OPEN` with auto-merge and rollup
     `PENDING` → 5 with no `pr view`; `GH_FAIL=view` → 4 `Nothing was changed`.
  8. *trigger*: `Story trigger: a change to the status flow or who sets a status.`; the line missing; the heading
     missing; the Status line naming `#99`; contents 404 → 5.
  9. *comments*: no spec comment; one with the blocking tail; body edited after it; an earlier `Approved by rule: `
     comment later than the spec comment; the spec comment of another login only → 5.
  10. *story*: closed; label `bug`; label `epic`; no label `story` → 5.
  11. *writes fail*: `GH_FAIL=edit` → 4, no comment post; `GH_FAIL=comment` → 4 `The status was set back to Spec
      review.` and a second `item-edit` with Spec review's option id; the read-back not Approved → 4, no comment.
  12. *re-check* (plain mode, criterion 3): last event to Approved by `agent` (role `write`), key on, fixtures of case
      1 plus a by-rule comment → 0 and the found-by-rule line; without that comment → 1, today's refused line then `
      The rule approval.byRule does not hold: `; key off, same fixtures → 1 with exactly today's line and a log equal to
      today's case (no `api user`, no issue or pull request query); in every plain case no `item-edit` and no comment
      post.
  13. *usage*: `--by-rule` alone, `--by-rule --by-rule --issue 5` → 2; `--help` prints the new usage line.
  14. *one line*: over all `--by-rule` cases standard output is exactly one line and standard error is empty.
- Criterion 6 and 3: **`tests/smoke-guard.sh`**: with a config on the base that sets `approval.byRule.enabled` true,
  the `item-edit` to Approved's option id and the mutation naming it are refused as today (exit 2, the same line), and
  `B "spec approval by rule" 'bash "/p/scripts/approval.sh" --issue 5 --by-rule' 0` passes. **`tests/smoke-step.sh`**:
  with the key on, `--status Approved` and `--status Ready` still exit 6 with no gh call.
- Criteria 1, 2, 3: **`tests/test-approval.sh`** section `== iteration 129: approved by rule`: the schema has
  `properties.approval.properties.byRule` with `enabled` boolean default `false` and the two arrays default empty,
  each with a description; the example has `approval.byRule.enabled`; the README has the row `` | `approval.byRule` |``,
  `docs/decisions/0009` and `issues/653`; 0009 exists with `Status: accepted`, `Amends:`, `Story trigger: none.` and
  `one login`; 0006 and 0007 contain `amended by 0009`; the workflow skill's Approved row still has `**only the
  maintainer**` and has `--by-rule`, its Hard rules have `Approved by rule: `; `/spec` step 6 has
  `approval.sh" --issue <n> --by-rule` and `approval.byRule.enabled`; `/next`'s **The approval** has
  `The rule approval.byRule does not hold: `; the template and the spec reviewer have `Story trigger: none.`; the
  script has the usage line and the seven call kinds of decision 5.
- `tests/check.sh`: `tests/fixtures/approval/*` already maps to `smoke-approval.sh`; `map agents/spec-reviewer.md` and
  `map templates/spec.md` add `test-approval.sh`. No new step (the check is over its budget).

Each new pin is broken once in a scratch copy and seen to fail (pass with the key off, pass at Ready, pass with a
blocking finding, pass with a red rollup, skip the comment, post the comment before the read-back, read the area from
the board only, read the key from the checkout's file, skip the wait for the merge), then restored. `bash tests/check.sh` is green.

**Manual check**, in a scratch repository the maintainer owns with a board set up by `/nightmill:init`, from a
separate checkout of the branch (`claude --plugin-dir <that checkout>`):

1. The key on (`enabled` true, `["Low"]`, `["docs"]`) committed on the base branch. A Ready story, Low, area docs:
   `/spec <n>` writes the spec with `Story trigger: none.`, the pull request merges, and step 6 prints the passed
   line; the board shows Approved, the issue has the comment of rule 2. `/next <n>` prints the found-by-rule line and
   reaches the claim (stop it there).
2. A Ready story, Medium, area docs: `/spec <n>` ends with `waits for the maintainer: its priority Medium ...`, the
   story stays at Spec review.
3. The key off (committed on the base branch): story 1's twin goes through `/spec` with no new line and waits at Spec
   review; `/next` on a story at Approved set by a non-admin login, if one is at hand, prints today's refused line
   with no rule sentence. Without a second login, How verified says `Manual check: not done: <why>` for that step.

## Files touched

- `scripts/approval.sh`: `--by-rule` (decisions 2 to 6, rules 1, 2) and the re-check of the plain mode (decision 9).
- `skills/spec/SKILL.md`, `skills/spec/resume.md`: rule 3.
- `skills/workflow/SKILL.md`, `skills/next/SKILL.md`: rule 4.
- `agents/spec-reviewer.md`, `templates/spec.md`: rule 8.
- `schema/nightmill.schema.json`: rule 5. `templates/nightmill.example.json`: rule 6. `README.md`: rule 7.
- `docs/decisions/0009-approved-can-be-set-by-a-rule.md`: new; `docs/decisions/0006-...`, `0007-...`: Status lines
  (rule 9).
- `tests/smoke-approval.sh`, `tests/fixtures/approval/rule-*`, `tests/test-approval.sh`, `tests/smoke-guard.sh`,
  `tests/smoke-step.sh`, `tests/check.sh`: Tests (the tester's; every other file is the implementer's).
- `CHANGELOG.md`, under `Unreleased`: `- Iteration 129 (#653): a project can let a low-risk spec pass Approved by rule:
  the new key approval.byRule (enabled, default false; priorities; areas), read from the base branch, lets /spec run
  scripts/approval.sh --by-rule at its stop, which sets Approved only when the story is at Spec review, its priority
  and every area are on the lists, the spec comment is exact and the body unchanged since, the spec pull request merged
  with green checks and a last review with 0 blocking findings, and the spec says "Story trigger: none.", and then
  comments naming each condition; /next re-checks the rule for an Approved no admin set. docs/decisions/0009 amends who
  sets Approved; the guard and step.sh still refuse every other way, and Ready stays the maintainer's.`

## Risks

- **The inputs are editable.** Priority and area labels and fields can be changed by people with Triage or Write
  (decision 10); the lists, the key and limiting those roles are the project's controls, and the README says so.
- **The trigger line is a model's statement.** A writer can write `Story trigger: none.` wrongly; the reviewer blocks
  it (rule 8), and a blocking finding fails condition 10. Two models agreeing wrongly lets a trigger pass; a narrow
  list (for example docs only) limits what that costs.
- **One login.** With the agent on the maintainer's login, the actor of every change is that login, and an agent could
  post an `Approved by rule: ` comment by hand; only the Hard rule stands against that, and the comment alone passes
  nothing: the re-check reads every other condition again.
- **A copy of the script.** The guard cannot tell the plugin's `approval.sh` from another script that sets Approved;
  this gap exists today for any script and is in the README's list of what the guard cannot see.
- **The check's time.** About 30 more runs of `approval.sh` in an existing smoke step, while the check is over its
  budget; each case is one script run against the fake gh.

## Size estimate

L: about 230 lines in `scripts/approval.sh`, 260 in `tests/smoke-approval.sh`, 80 in fixtures, 45 in
`tests/test-approval.sh`, 15 in the guard and step smoke tests, 30 in the skills, 4 in the agent and template, 20 in
`README.md`, 15 in the schema and example, 40 in 0009, 2 in 0006 and 0007, 2 in `tests/check.sh` and 1 in
`CHANGELOG.md`: about 745 changed lines, in one pull request (the key without the script, or the script without the
decision record, is no use alone).

## Not done

- No approval-off switch for a whole project (#522); no change to the Ready gate.
- No auto-merge of a story's implementation pull request beyond what applies today.
- `/next` never sets Approved and does not pick stories at Spec review; the driver, `/fix` and `/nightmill:status` do
  not change.
- No change to `scripts/guard.sh` or `scripts/step.sh`; the guard still does not refuse an added label `approved`.
- No new status, column, label or board workflow; no `/init` allow rule (the existing one covers the flag).
- The rule does not judge the spec's content, and does not look at who changed a priority or area label, or when.
- Existing specs are not given the `Story trigger:` line.

## Left

- **The decision record's number.** 0009 is free on `main` today; #522 may need one too. Whichever pull request merges
  second renumbers its record.
- **GitHub's `editor` field.** `PullRequest.editor` is documented as the actor who edited the body; whether it is set by
  an edit through the API as well as in the browser was not tried here. The implementer checks it and names it in How
  verified; if it is not reliable, condition 9's editor part can only be dropped by the maintainer.
- **The raw contents read in Git Bash.** `gh api -H 'Accept: application/vnd.github.raw+json'` was not run in Git Bash
  here; the CI Git Bash job covers the script only against the fake gh.
