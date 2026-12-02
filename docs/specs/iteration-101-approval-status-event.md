# Iteration 101: /next reads who set Approved from the board's status-change event, and falls back to the label and review of #177

Status: delivered in iteration 101 (PR #493)

Story #490 of epic #107 (hardening from the code review). A new read-only script, `scripts/approval.sh`, reads the
last board status change of the issue's item on the configured project from the GraphQL timeline
(`ProjectV2ItemStatusChangedEvent`) and checks that its actor is an admin of the repository. `/next`'s step **The
approval** runs it first: an admin's change to Approved is enough to go on, anyone else's stops the run, and only when
the event cannot be used does `/next` say so and read the label and the review exactly as iteration 97 does. Files that
change: the new `scripts/approval.sh`, `skills/next/SKILL.md`, `skills/workflow/SKILL.md`, `README.md`, the new
`docs/decisions/0007-approved-is-read-from-the-board-status-change.md`, the Status line of
`docs/decisions/0006-an-approval-is-recorded-by-an-admin.md`, the new `tests/smoke-approval.sh` and its fixtures in
`tests/fixtures/approval/`, `tests/test-approval.sh`, `tests/smoke-guard.sh`, `tests/test-script-help.sh`,
`tests/check.sh`, `.claude/CLAUDE.md` (Layout), `.github/ISSUE_TEMPLATE/nightmill-bug.yml`, step 6 of
`skills/spec/SKILL.md`, the `approved` label row and group D of the run permissions in `skills/init/SKILL.md`, the
pins in `tests/lint.sh`, `tests/test-checkpoints.sh` and `tests/test-rebase-conflict.sh`, and `CHANGELOG.md`.

## Story trigger and manual check

- **A story trigger: a change to the status flow** (the first of `escalation.storyTriggers`), in part, as iteration 97
  was. The eight statuses, their order and who sets each do not change: only the maintainer sets Approved, on the board.
  What changes is which record of an approval `/next` accepts first, a rule of the status flow, so it is written in
  the new decision record 0007 (rule 8), which supersedes the route part of 0006. The pull request withholds
  auto-merge, and the maintainer merges it after reading 0007. It would withhold it anyway: it changes
  `.claude/CLAUDE.md` and `.github/ISSUE_TEMPLATE/nightmill-bug.yml`, under `.claude/` and `.github/`, which are
  never auto-merged.
- *A new, renamed or removed config key*: no. The script reads existing keys only: `github.owner`, `github.repo`,
  `github.projectNumber`, `github.ghTimeoutSeconds`, `board.statusField`, `board.statuses.approved`. Config-driven and
  Compatible hold: a project with no label at all now works, and one with the label still works.
- *A change to the slot marker format*: no.

**The manual check applies**: `skills/next/SKILL.md` and `skills/workflow/SKILL.md` are under
`verification.manualCheckPaths` (`skills`). Its steps are in Tests.

**Shells.** `scripts/approval.sh` is bash (decision record 0004) with the smoke step `tests/smoke-approval.sh`, a step of
`tests/check.sh`, so CI runs it in the bash job, on macOS (bash 3.2) and in Git Bash. No PowerShell file.

## Facts this rests on

Read on `spec/101-approval-status-event` at d8e55c2 (equal to `main`), on 2026-12-02, gh 2.106.0, read only.

- **The type exists and is not deprecated.** Introspection `__type(name: "ProjectV2ItemStatusChangedEvent")` returned
  the fields `actor` (interface `Actor`), `createdAt`, `id`, `previousStatus` (String!), `status` (String!),
  `project` (`ProjectV2`) and `wasAutomated` (Boolean!), each `isDeprecated: false`; the type is described as "a
  'project_v2_item_status_changed' event on a given issue or pull request". No preview header was needed. No field
  names the project field whose value changed. GitHub's reference page itself was not read here (Left).
- **It is reachable from the issue.** The query of decision 2, run for #387, printed `ok` and six events oldest first,
  among them `CodaColaLight 2 Spec review User CodaColaLight 2026-12-02T19:47:14Z false` and the first one by
  `Bot github-project-automation` (`__typename` `Bot`, a login without `[bot]`). `scripts/history.sh` and
  `scripts/status.sh` already read the same event type through `timelineItems(itemTypes:
  [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT])` (iterations 8 and 54).
- **One login.** On #387 the agent's own changes (Spec, Spec review) and the maintainer's (Ready, Approved) carry the
  same actor `CodaColaLight`: with one login the actor proves no more than the label does.
- **A failing read fails gh.** The query for a number that is no issue answered `{"data":{"repository":{"issue":null}},
  "errors":[...]}` and gh exited 1 with `gh: Could not resolve to an Issue with the number of ...`.
- **The guard.** `scripts/guard.sh` refuses a status edit to Approved (`gh project item-edit` with its option id, or
  `updateProjectV2ItemFieldValue` naming it) and does not refuse `gh issue edit --add-label approved`; a `bash
  <path>/scripts/<name>.sh ...` command names no gh word and passes. The guard sees only tool calls, not the gh calls
  inside a script.
- **Today's step** (`skills/next/SKILL.md`, `## 1. Pick the issue`, bullet **The approval**): three plain `gh api`
  reads in the skill text, four lines (found, someone else, missing, cannot be read); iteration 97 decision 7 kept it
  out of a script. `gh_call` (`scripts/lib/gh.sh`) exists only for scripts, and `tests/test-gh-bounded.sh` requires it
  of every gh call in `scripts/*.sh`.
- **Run permissions.** `/init` grants an allow rule `Bash(bash "<P>/scripts/<name>.sh" *)` for six scripts only
  (group D, `skills/init/SKILL.md:289-290`, "Other scripts get no rule"); the count is `26 + 25 × worktrees.slots`
  (19 in A, 25 per slot in B, 1 in C, 6 in D). It is pinned in `tests/lint.sh:1951,1953`,
  `tests/test-checkpoints.sh:131-132` and `tests/test-rebase-conflict.sh:106-107`. A headless run uses
  `--permission-mode manual` (`scripts/drive.sh:593`), where a call no rule allows is denied, not asked (README,
  Running unattended): the command never runs and the model gets the tool's refusal, no exit code.

## Decisions

1. **A script, for the event route only.** `scripts/approval.sh --issue <n>` does the event route and nothing else;
   the label and review routes stay text in `/next`, word for word. Reason: the last criterion asks for a test that
   shows the route accept, refuse and fall back, which a text test cannot; the story asks for `gh_call`, which only a
   script has. This replaces iteration 97 decision 7 for this route only. Keeping #177's routes untouched keeps the
   pull request one story.
2. **Where and how it reads.** One call, from the issue's timeline (not the project item), the newest 100 events:
   `gh_call api graphql -f query='query($o: String!, $r: String!, $n: Int!) { repository(owner: $o, name: $r) { issue(number: $n) { timelineItems(last: 100, itemTypes: [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT]) { nodes { ... on ProjectV2ItemStatusChangedEvent { createdAt status wasAutomated actor { __typename login } project { number owner { ... on User { login } ... on Organization { login } } } } } } } } }' -f o=<owner> -f r=<repo> -F n=<n> --jq <F>`,
   with `<F>` =
   `if (.data.repository.issue.timelineItems.nodes | type) == "array" then "ok", (.data.repository.issue.timelineItems.nodes[] | [(.project.owner.login // ""), ((.project.number // "") | tostring), .status, (.actor.__typename // ""), (.actor.login // ""), .createdAt, (.wasAutomated | tostring)] | @tsv) else "unreadable" end`.
   Only events whose project owner equals `github.owner` (compared lower-cased) and whose number equals
   `github.projectNumber` count. Reason: an issue can sit on several boards; the timeline is the one place the
   issue-level read of iterations 8 and 54 already uses; 100 is GraphQL's page maximum and far above the number of
   status changes of one story.
3. **The last status change to Approved.** Of the counted events, the last one (newest `createdAt`, the last line)
   decides. When its `status` equals `board.statuses.approved` exactly, it is the change that counts. A story moved
   away and back is judged by its newest move to Approved only: an earlier admin approval does not carry over.
   When the last counted event is to another status (the board was read at Approved but the event lags or was never
   written, for example an item added at Approved), the route has no answer: fall back.
4. **Who is an admin.** The actor counts as an admin only when all hold: `wasAutomated` is `false`; `__typename` is
   `User`; the login matches `^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$` with at most 39 characters (iteration 97 decision 4);
   and `gh_call api repos/<owner>/<repo>/collaborators/<login>/permission --jq .permission` prints `admin`. A Bot, an
   automated change, an empty or unknown actor (a deleted account) or a login outside the pattern is not an admin, with
   no permission call. Reason: the same rule as 0006; a bot is never an admin.
5. **The status field.** The event names no field. The route runs only when `board.statusField` is `Status` (GitHub's
   built-in field, the one the event is documented for if the implementer finds it so, Left). Any other name falls
   back with no gh call. The script reads `json_get board.statusField Status` and `json_get board.statuses.approved
   Approved`: an absent key takes the schema's default, as `scripts/status.sh` reads `git.specPrefix`. Reason: an event of a field named `Status` on a board whose configured field is another
   would otherwise be read as the configured one; the fallback keeps that case as safe as today.
6. **The script's contract.** `scripts/approval.sh --issue <n>` (`<n>` digits, 1 to 9 of them, no leading zero),
   `-h`/`--help` prints `usage: approval.sh --issue <n>` and exits 0 before any git or gh call. It finds the main
   checkout and reads the base branch's config as `scripts/gate.sh` does (`lib/baseconfig.sh`, `json_load`,
   `gh_timeout_set`). It writes nothing and sets nothing. On exits 0, 1, 3 and 4 it prints exactly one line on
   standard output (rule 3) and nothing on standard error, gh's own messages only inside that line; `--help` prints
   the usage line; exit 2 prints its message on standard error only. It never splits a row with `IFS=$'\t' read`,
   which merges empty fields (tab is IFS white space): it splits with `awk -F'\t'` (a one-character separator keeps
   empty fields), so an unknown actor's two empty fields stay fields and the count of decision 7 holds. Exit codes: `0` found, `1` refused, `3` fall back, `4` the actor's role
   could not be read, `2` usage error or config that cannot be read (message on standard error).
7. **Unreadable versus empty.** *Cannot be read*: gh exits non-zero (a timeout of `gh_call` included), or its first
   line is not `ok`, or a later line has not 7 tab-separated fields. *Empty*: the first line is `ok` and no counted
   event follows. Both fall back, with different reasons (rule 3). A permission read that fails is not a fallback: it
   stops (exit 4), because the event named an actor whose role is unknown and the label must not override it.
8. **A refusal is final.** Exit 1 stops `/next` even when an admin added the label `approved`: the status change is
   the stronger record (the guard refuses an agent's edit of the status to Approved, not an added label). The way out
   is that an admin sets Approved again (moves it away and back), named in the line.
9. **Both routes fail.** After the fallback line, the label and review routes run as in iteration 97, with their own
   four lines unchanged; a stop there prints the fallback line first and then the #177 stop line. No new line is
   added for that case.
10. **An allow rule for the script.** `approval` joins group D of `/init`'s run permissions (rule 9), so `/next` runs
    it without a prompt and unattended. Until `/init` runs again in an existing project (the rules name the plugin's
    version folder, so every upgrade already needs that run), the call prompts in an interactive session and is
    denied in a headless one. A denied call never starts the script, so the script cannot detect it: the skill text
    recognises it by the tool's refusal text (never by a missing exit code, which a success also has), treats it as
    *cannot be read* and falls back, with its own reason (rule 2). Reason: iteration 97 decision 7 named the allow rule as the cost of a script; without it the
    board route would never work where the driver runs.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `/next` accepts a story as approved when the last status change of its project item to Approved was made by an admin | Decisions 1 to 6, 10; rules 1, 2, 3, 9 |
| 2 | Anyone else's last change to Approved is refused, with a line naming who set it and when | Decisions 3, 4, 8; rule 3 |
| 3 | When the event cannot be read, `/next` falls back to the label and review routes of #177 and says so | Decisions 5, 7, 9; rules 2, 3 |
| 4 | The routes, refusal lines and fallback are stated in `/next`, the README and a decision record superseding the route part of 0006 | Rules 2, 4, 5, 6, 7, 8 |
| 5 | A test shows the event route accepting an admin, refusing a non-admin and falling back to the label route when the event is missing | Tests |

### Rules

1. **`scripts/approval.sh`**, decisions 2 to 7, a header comment in the style of `scripts/gate.sh` naming this spec,
   the one GraphQL query and the permission read; `set -uo pipefail`; committed 100755; no `mktemp` unless with a
   template (`tests/test-mktemp-template.sh`).
2. **`/next`** (`skills/next/SKILL.md`, bullet **The approval**): its first sentence stays; before the numbered label
   read a new first step:
   `0. The board: bash "${CLAUDE_PLUGIN_ROOT}/scripts/approval.sh" --issue <n>`; print its line. The tool shows an
   exit code only when a command fails, so the step never reads the mere absence of an exit code:
   - *Found*: the command ended with exit 0 (no failure shown) **and** its output is exactly one line that starts
     with `Approval of #<n>: set to ` (the script's found line); nothing more is read. An exit 0 never counts without
     that line.
   - Exit 1 or 4: stop with the script's line; when the answer holds no line of the script (a crash under `set -u`
     exits 1), print `Stopped: approval.sh failed: <the first line of the tool's answer>. Nothing was changed; the status stays Approved.`
     and do not fall back.
   - Exit 3, or any other failure shown (then print
     `The board's status change of #<n> to <A> cannot be used (approval.sh ended with <code>: <its first line on standard error>); checking the label and the review instead.`).
   - A denied or not-run call, recognised by the tool's refusal text (the permission denial it reports), or a
     success with no found line: not an approval; print
     `The board's status change of #<n> to <A> cannot be used (approval.sh did not run: <the first line of the tool's answer>); checking the label and the review instead.`,
     or, when the output is empty, the same line with the reason `approval.sh printed no result`.
   After exit 3 and the two fallback cases, go on with step 1 (the label). The bullet states the five lines of rule
   3 and the rule of decision 8 in one sentence, and says the label and review are read only after exit 3, another
   failure, a denied or not-run call, or a success without the found line (decision 10). Steps 1 to 3, the login
   pattern, `<found>` and #177's four lines do not change. The bullet names `docs/decisions/0007`.
3. **The lines** the script prints, `<o>/<r>` being `<owner>/<repo>`, `<A>` `board.statuses.approved`; `<who>` is
   the event's login, followed by ` (board automation)` when `wasAutomated` is true, or `an unknown actor` when the
   login is empty:
   - found (0): `Approval of #<n>: set to <A> on the board by <login> at <createdAt>, an admin of <o>/<r>.`
   - refused (1): `Stopped: #<n> was set to <A> on the board by <who> at <createdAt>, not an admin of <o>/<r>. Nothing was changed; the status stays <A>. An admin of <o>/<r> sets <A> again.`
   - fallback (3): `The board's status change of #<n> to <A> cannot be used (<reason>); checking the label and the review instead.`
     with `<reason>` one of: `the status field is <board.statusField>, not Status`;
     `no status change on project <owner>/<number> is on the issue's timeline`;
     `the last status change on project <owner>/<number> is to <status>, not <A>`;
     `the status changes could not be read: <the first line of gh's message, or "an answer approval.sh cannot read">`.
   - role unreadable (4): `Stopped: the approval of #<n> could not be read: the role of <login> on <o>/<r>: <the first line of gh's message>. Nothing was changed; the status stays <A>.`
   A stop changes nothing, as in iteration 97 (no status, label, assignment, comment, milestone, branch or slot, no
   step reported) and a stop of a board pick ends the run.
4. **`skills/workflow/SKILL.md`**, paragraph **The approval.**: first the board route (the last status change of the
   issue's item on the configured project is to Approved and made by an admin, read by `scripts/approval.sh`; anyone
   else's stops `/next`), then, only when that change cannot be used (rule 3's reasons in short), the label or review
   of 0006 as today. It points to `docs/decisions/0007-approved-is-read-from-the-board-status-change.md` and keeps the
   0006 link. The Approved row of the status table keeps `**only the maintainer**`; its Meaning reads: the maintainer
   approved the spec by setting Approved as an admin (**The approval** below).
5. **README.md.**
   - `## The flow`, the sentences after "Two gates belong to the maintainer, Ready and Approved.": approving is setting
     Approved on the board as an admin of the repository; `/next` reads who made that change and stops when it was
     anyone else; the label `approved` (or an approving review) is needed only when the board's change cannot be read
     or the status field is not named `Status`; the two `gh label create` / `gh issue edit` commands stay, as that
     fallback. Links to 0007.
   - `### The run permissions` (around line 167): `**Six scripts**` becomes `**Seven scripts**`, the list ends
     `` `status`, `parts` and `approval` ``; `26 + 25 × worktrees.slots` rules (76 for 2 slots) becomes
     `27 + 25 × worktrees.slots` rules (77 for 2 slots). **Re-running** gets one sentence: until `/init` runs again
     after the upgrade to this version, `/next`'s call of `scripts/approval.sh` prompts in an interactive session and
     is denied in a headless run, where `/next` says the script did not run and checks the label and the review.
   - The scripts table: a row `` | `scripts/approval.sh` | Read-only: who last set the issue's board status to Approved
     and whether that login is an admin, for /next's approval check. Changes nothing. | `` after `scripts/strays.sh`.
   - `### Who can influence it`, "Anyone with write access to the board": `/next` starts only when an admin of the
     repository made the last change to Approved (or, when it cannot be read, added the label or approved the spec
     pull request); links #490 and keeps #177.
   - `### What is enforced`, row `` `/next` checks who set Approved ``: State `enforced by /next's text and
     scripts/approval.sh: it reads who last set the status to Approved (the board's status-change event) and refuses
     anyone but an admin of the repository, and falls back to the label approved or an approving review when that
     cannot be read; while the agent runs as the maintainer's login it cannot tell the two apart, and the guard's
     refusal of an agent's status edit to Approved is what stands in the way`; Issue `#177, #490` as links.
6. **0006's Status line** gets, after the existing text: `; its route part (which records count) superseded by 0007`.
   Nothing else in 0006 changes.
7. **`.claude/CLAUDE.md`**, Layout, `scripts`: `approval` added to the list.
8. **The decision record** `docs/decisions/0007-approved-is-read-from-the-board-status-change.md`, in the form of
   0006, at most 40 lines: title `# 0007: /next reads who set Approved from the board's status change, and the label or
   review of 0006 only when that cannot be read`; `Date:` the day the pull request opens; `Status: accepted by the
   maintainer's approval of the spec of iteration 101 (#490)`; `Supersedes: the route part of 0006 (which records
   count); 0006's admin rule and its other rules stand`. `## Question`: setting Approved on the board was not enough
   though the board's status change carries its actor. `## Decision`: decisions 3, 4, 8 and 9 as rules, the fallback
   reasons of rule 3, that the eight statuses and who sets each do not change. `## Why`: the event carries the actor,
   the new status and the project, and needs no second step from the maintainer; and the one-login caveat, in one
   paragraph containing the words `one login`: while the agent runs as the maintainer's login, the actor of every
   status change is that login whoever made it, so the event proves no more than the label; the protection is the
   guard, which refuses an agent's status edit to Approved but not an added label, so in that setup the event route is
   stronger than the label only because of the guard, and only where the guard runs.
9. **`skills/init/SKILL.md`, Run permissions** (decision 10): group D reads `**D. The scripts**, 7 rules, for
   `<name>` in `slot`, `room`, `gate`, `validate-config`, `status`, `parts`, `approval``; **Count** reads
   `27 + 25 × worktrees.slots` rules and one directory: 77 rules for 2 slots, 127 for 4; the plan sentence says `the
   seven scripts of nightmill <version>`. Nothing else in the group changes.

## Tests

- Criteria 1, 2, 3 and 5: new **`tests/smoke-approval.sh`** (bash, no network; style of `tests/smoke-gate.sh`): a
  throwaway project with a bare origin and the config on `main` (`acme/widgets`, project 1, `board.statusField`
  `Status`), a fake gh on `PATH` that logs each call with `tests/fake-gh.sh` and answers `api graphql` whose query
  contains `PROJECT_V2_ITEM_STATUS_CHANGED_EVENT` with the file `$EVENTS` (the lines gh would print after `--jq`:
  `ok` and TSV rows; fixtures in `tests/fixtures/approval/`), and `api repos/acme/widgets/collaborators/<login>/permission`
  with `admin` for `alex`, `write` for `bob`; `GH_FAIL=graphql|permission` makes that call exit 1 with `fake gh:
  boom`; any other call exits 1 and fails the test. Each case asserts the exit code and the exact line:
  1. *admin*: last event `Approved` by `alex` → 0, the found line.
  2. *non-admin*: by `bob` → 1, the refused line naming `bob` and the event's time.
  3. *bot* (`Bot`, `github-project-automation`) and *automated* (`wasAutomated` true, user `alex`) → 1, the refused
     line, and no permission call in the log.
  4. *away and back*: `Approved` by `alex`, `Spec review`, `Approved` by `bob` → 1 naming `bob`.
  5. *moved on*: `Approved` by `alex`, then `In progress` → 3, reason `the last status change ... is to In progress`.
  6. *missing*: only `ok` → 3, reason `no status change on project acme/1 ...`; and *other board*: events only of
     project 2 or of owner `other` → 3, the same reason.
  7. *unreadable*: `GH_FAIL=graphql` → 3 with `fake gh: boom` in the reason; a first line `unreadable`, and a row of 6
     fields → 3 with `an answer approval.sh cannot read`.
  8. *other field*: `board.statusField` `Stage` → 3, reason `the status field is Stage, not Status`, empty log.
  9. *pattern*: login `x--y` (type `User`) → 1, no permission call; *unknown actor*: type and login empty (two empty
     fields in a row of 7) → 1, the refused line with `an unknown actor`, no permission call.
  10. *role unreadable*: `GH_FAIL=permission` with `alex` → 4, its line.
  11. *usage*: no argument, `--issue 0`, `--issue 1x` → 2; `--help` → 0 with the usage line and an empty log.
  12. *reads only*: over all cases the log holds only `api graphql ...` and `api repos/acme/widgets/collaborators/...`
      calls; the work tree and the refs are unchanged (snapshot before and after).
  13. *found only with its line*: over all cases, standard output is exactly one line starting with
      `Approval of #<n>: set to ` when and only when the exit is 0 (`--help` aside), so rule 2's success test holds.
- Criterion 5, the fallback reaching the label route, and criterion 4: **`tests/test-approval.sh`** gets a section
  `== iteration 101: the board route` (same helpers; line 118 reassigns `S` to a line ending, so the section reads
  `/spec` through `sall`, never `$S`):
  - in the **The approval** bullet of `/next`: `scripts/approval.sh" --issue <n>` stands before
    `/issues/<n>/timeline --paginate` (the label read); it contains `Exit 0`, `Exit 1 or 4`, `Exit 3`, the starts
    `Approval of #<n>: set to `, `Stopped: #<n> was set to `, `The board's status change of #<n> to `,
    `checking the label and the review instead.`, `approval.sh did not run: ` (the denied call, decision 10), `the
    role of <login> on ` and `docs/decisions/0007`; for rule 2's success test `exactly one line`, `refusal text`,
    `An exit 0 never counts without`, `approval.sh printed no result` and `Stopped: approval.sh failed: `, and it does
    not contain `no exit code at all` (an exit 0 with a wrong or empty line is not an approval); #177's pins stay.
  - `scripts/approval.sh` contains `PROJECT_V2_ITEM_STATUS_CHANGED_EVENT`, `timelineItems(last: 100`, `wasAutomated`,
    `gh_call api graphql`, `/collaborators/`, the login pattern, and the same four line starts.
  - `skills/workflow/SKILL.md` contains `scripts/approval.sh` and `docs/decisions/0007`; its Approved row still has
    `**only the maintainer**`.
  - `README.md` contains `scripts/approval.sh`, `docs/decisions/0007` and `issues/490`; the row
    `` `/next` checks who set Approved `` contains `status-change event` and `issues/177`.
  - `skills/spec/SKILL.md` contains `Setting Approved on the board is enough`; the init label row contains
    ``| `approved` | `1A7F37` | Fallback approval record``; neither contains `/next checks that an admin added it`.
  - 0007 exists and contains `Status: accepted`, `Supersedes:`, `0006` and `one login`; 0006 contains
    `superseded by 0007` and still `Status: accepted`.
- `tests/smoke-guard.sh`: one `B` case, exit 0, after "next approval permission read", in the quoted form `/next`
  emits (as the parts case does): `B "next approval board script" 'bash "/p/scripts/approval.sh" --issue 5' 0`.
- The allow rule (rule 9, decision 10): `tests/lint.sh:1951` becomes `pr_need skills/init/SKILL.md '7 rules' 'the
  seven scripts of nightmill'` plus a check that group D names `approval`; `:1953` becomes `pr_need README.md
  '**Seven scripts**'`; `tests/test-checkpoints.sh:131-132` and `tests/test-rebase-conflict.sh:106-107` pin
  `27 + 25 × worktrees.slots` and `tests/test-rebase-conflict.sh` fails on a leftover `26 + 25 × worktrees.slots`;
  `tests/test-approval.sh` pins `prompts in an interactive session` in the README's **Re-running**.
- `tests/test-script-help.sh`: `approval` in its `scripts=` list. `test-gh-bounded.sh`, `test-script-modes.sh`,
  `test-lint-pipefail.sh` and `test-mktemp-template.sh` cover the new script through `scripts/*.sh`.

Each new pin is broken once in a scratch copy and seen to fail (drop the script call, put it after the label read,
drop the fallback line, let an exit 0 count without the found line, make the script treat a Bot as a login, drop the project filter, split rows with `read`), then restored; How verified
lists the results. `bash tests/check.sh` is green.

What only the manual check shows: that the model runs the script, prints its line and goes on, stops or falls back as
the exit says. **Manual check**, in a scratch repository the maintainer owns with a board set up by `/nightmill:init`,
from a separate checkout of the branch (`claude --plugin-dir <that checkout>`):

1. A story whose spec comment is posted, set to Approved on the board by the owner, no label: `/next <n>` prints
   `Approval of #<n>: set to Approved on the board by <owner> ...` and reaches the claim (stop it there).
2. With a second login that has Write on the repository and the board, if one is at hand: that login sets Approved
   (in the browser): `/next <n>` prints the refused line naming it; the board, labels, assignees, comments and
   `slot.sh --list` are unchanged. Without one, How verified says `Manual check: not done: <why>` for this step.
3. The scratch board gets a second single-select field, `Stage`, with the eight statuses, and the story at Approved
   in it (a board made by `/init` has only `Status`, and `/next` must read the story's status from the configured
   field to reach the approval). A config with `board.statusField` `Stage`, committed and pushed to the base
   branch (`approval.sh` reads the base branch's config, not the working tree's): the fallback line, then #177's missing
   line (no label); the owner adds `approved`: the fallback line, then #177's found line.
4. In a settings file without the new rule (before `/init` runs again), interactive `/next <n>` asks for
   `approval.sh`; refusing it gives the `approval.sh did not run` fallback line, then #177's lines.

## Files touched

- `scripts/approval.sh`: new (rule 1, decisions 2 to 7).
- `skills/next/SKILL.md`: step 0 of **The approval** and its lines (rules 2, 3).
- `skills/workflow/SKILL.md`: the paragraph **The approval.** and the Approved row's Meaning (rule 4).
- `README.md`: The flow, the scripts table, Who can influence it, the What is enforced row (rule 5), and in
  `## Developing nightmill` the line `bash tests/smoke-approval.sh # approval.sh: who last set Approved on the board, against a fake gh`
  after `bash tests/smoke-flow.sh ...`, the last smoke line (`tests/test-lint-agreement.sh`, run by `tests/lint.sh`,
  needs every `tests/smoke-*.sh` listed exactly once).
- `.github/ISSUE_TEMPLATE/nightmill-bug.yml`: the option `- A script (slot, ..., parts, strays)` ends
  `parts, strays, approval)` (check (c) of `tests/test-docs-low-gaps.sh`, run by `tests/lint.sh`, needs every script
  named). A change under `.github/` is never auto-merged (above).
- `skills/spec/SKILL.md`, step 6: `Only the maintainer sets Approved and records the approval (the label ...)` becomes
  `Only the maintainer sets Approved. Setting Approved on the board is enough when the maintainer is an admin; the
  label `approved` or an approving review of the spec pull request from another login than its author is the
  fallback (**The approval** in the `workflow` skill)`.
- `skills/init/SKILL.md`: group D, **Count** and the plan sentence of Run permissions (rule 9); label row `approved`: Description `Fallback approval record: /next reads it when the
  board's change to Approved cannot be read`; the README's `gh label create approved ... --description` in The flow
  takes the same text.
- `docs/decisions/0007-approved-is-read-from-the-board-status-change.md`: new (rule 8).
- `docs/decisions/0006-an-approval-is-recorded-by-an-admin.md`: its Status line (rule 6).
- `.claude/CLAUDE.md`: the Layout's scripts list, `approval` after `strays` (rule 7).
- `tests/smoke-approval.sh` and `tests/fixtures/approval/*.tsv`: new (Tests).
- `tests/test-approval.sh`: the section of Tests.
- `tests/smoke-guard.sh`: one pass case. `tests/test-script-help.sh`: `approval` in its list.
- `tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`: the count and script pins (Tests).
- `tests/check.sh`: `add bash smoke-approval.sh` in name order (before `add bash smoke-check.sh alone`); a line
  `map scripts/approval.* smoke-approval.sh,test-approval.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh`;
  before `map scripts/control.*` (name order); `map tests/fixtures/approval/* smoke-approval.sh` before
  `map tests/fixtures/ci-summary/*`; `smoke-approval.sh` appended to `map tests/fake-gh.sh`.
- `CHANGELOG.md`, under `Unreleased`: `- Iteration 101 (#490): setting Approved on the board as an admin of the
  repository is enough for /next: the new read-only scripts/approval.sh reads the issue's last board status change
  on the configured project (ProjectV2ItemStatusChangedEvent) and checks its actor's role; anyone else's change to
  Approved stops /next with who set it and when, and only when that change cannot be read (or the status field is not
  named Status) does /next say so and check the label approved or an approving review as before. docs/decisions/0007
  supersedes the route part of 0006; /init grants the script an allow rule. No config key.`

Who writes what: every test path is the TESTER's (`tests/smoke-approval.sh`, `tests/fixtures/approval/`,
`tests/test-approval.sh`, `tests/smoke-guard.sh`, `tests/test-script-help.sh`, `tests/check.sh`, the pins in
`tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`); every other file is the implementer's
(`scripts/approval.sh`, the skills, `README.md`, the decision records, `.claude/CLAUDE.md`, the bug form, `CHANGELOG.md`).

## Risks

- **One login.** With the agent on the maintainer's login, every status change has that actor; the route then rests
  on the guard refusing an agent's status edit to Approved, and where the guard does not run (see the README's list of
  what it cannot see) nothing tells them apart. 0007 and the README row say so.
- **The event is wrong or changes.** If GitHub stops writing the event or changes its fields, the read is empty or
  unreadable and `/next` falls back to #177's routes, which are as safe as today; a changed meaning of `status` (for
  example another field) is limited by decision 5.
- **A non-admin re-sets Approved after an admin.** Refused by design (decision 3); the line says an admin sets it
  again. A maintainer who used to add the label after the agent re-set the status is now refused; with the guard in
  place the agent cannot set it.
- **Event lag.** An event not yet on the timeline seconds after the change gives the moved-on or missing reason and a
  fallback. But when a later change (away from Approved, or back by another login) is missing from the timeline, an
  earlier admin event to Approved still counts and is accepted; the label route of iteration 97 has the same gap (a
  label an admin added earlier stays).
- **The model misreads the exit.** The lines and the order are pinned; only the manual check shows the model follows
  them.

## Size estimate

L: about 140 lines in `scripts/approval.sh`, 180 in `tests/smoke-approval.sh`, 30 in fixtures, 35 in
`tests/test-approval.sh`, 25 in `skills/next/SKILL.md`, 10 in `skills/workflow/SKILL.md`, 15 in `README.md`, 35 in
0007, 1 in 0006, 1 in `.claude/CLAUDE.md`, 1 in the bug form, 4 in `skills/spec/SKILL.md` and `skills/init/SKILL.md`,
5 in `tests/check.sh`, 2 in the two other tests, 10 for the allow rule and its pins and 1 in `CHANGELOG.md`: about
500 changed lines, in one pull request (no part is useful alone).

## Not done

- No change to who sets Ready or Approved, no new status, no board column or workflow.
- No config key; the event route does not support a status field not named `Status` (it falls back).
- The label and review routes are not removed or changed; their reads stay text in `/next`.
- No approval check in `/spec`, `/fix`, the driver or a resumed `/next` (In progress, Review, Done), and
  `/nightmill:status` does not show the approval.
- The guard does not change: it still does not refuse an added label `approved`.
- The project item's own history (`ProjectV2Item`) is not read; only the issue's timeline.
- No label is removed and no story is touched in any project by the pull request.

## Left

- **GitHub's reference not read here.** Introspection shows the type and fields and that none is deprecated, but the
  page "Objects > ProjectV2ItemStatusChangedEvent" of GitHub's GraphQL reference was not read. The implementer reads
  it and names it in How verified: whether the event is documented as stable, and which field it tracks. If it is
  documented to cover the field a project names as its status field whatever its name, decision 5 can widen in a later
  story; if it is in preview or behaves otherwise, the fallback keeps `/next` as safe as iteration 97.
- **A field not named `Status`** was not tried (that would need a scratch board). Decision 5 assumes the event tracks
  only the built-in `Status` field; that is unverified either way.
- **The second login** (manual check step 2) needs an account with Write that this repository may not have at hand.
