# Iteration 97: /next starts only on an approval recorded by an admin of the repository, as a label or an approving review

Status: delivered in iteration 97 (PR #481)

Story #177 of epic #107 (hardening from the code review of 0.2.0, feature FE-3). The maintainer approves a spec as
before, by setting Approved on the board, and now also records the approval where GitHub keeps its author: the label
`approved` on the issue, or an approving review of the spec pull request. A new step of `/next`, **The approval**, runs
for a story found at Approved, after the check for a body edited after the spec comment and before the claim. It reads
who added the label from the issue timeline and who approved the spec pull request from its reviews, and goes on only
when that login is an admin of the repository. Otherwise it says what it found and stops, changing nothing. The board
status stays the signal that picks a story; the record is what `/next` verifies. Files that change:
`skills/workflow/SKILL.md`, `skills/next/SKILL.md`, `skills/spec/SKILL.md`, `skills/init/SKILL.md`, `README.md`, the
new `docs/decisions/0006-an-approval-is-recorded-by-an-admin.md`, the new `tests/test-approval.sh`,
`tests/smoke-guard.sh`, `tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- **A story trigger: a change to the status flow** (the first of `escalation.storyTriggers`), in part. The eight
  statuses, their order and who sets each do not change: only the maintainer sets Approved, on the board, as today.
  What changes is what an approval is: the status alone no longer lets `/next` start; it needs the record of decision 1
  as well. That is a rule of the status flow, so it is written down in the decision record
  `docs/decisions/0006-an-approval-is-recorded-by-an-admin.md` (rule 9), which is part of the pull request, as 0005
  was for a rule about statuses that changed none of them. Being a story trigger, the pull request withholds
  auto-merge (`/next`'s rule for a story trigger) and the maintainer merges it after reading 0006.
- *A new, renamed or removed config key*: no. The label name is fixed in the skills, like `blocked` and `paused`
  (decision 2); the maintainer's login is read from GitHub at run time (decision 3). Invariants Config-driven and
  Compatible hold.
- *A change to the slot marker format*: no. No script changes.

**The manual check applies**: `skills/next/SKILL.md`, `skills/workflow/SKILL.md`, `skills/spec/SKILL.md` and
`skills/init/SKILL.md` are under `verification.manualCheckPaths` (`skills`). Its steps are in Tests.

**Shells.** No script in `scripts/` changes (decision 7), so no smoke step for a script is added. The new
`tests/test-approval.sh` is bash and a step of `tests/check.sh`, so CI runs it in the bash job, on macOS and in Git
Bash. `tests/smoke-guard.sh` gets three cases that show the guard lets the new reads through.

## Facts this rests on

Read on `spec/97-verify-approval` at ae92797 (equal to `main`), on 2026-12-02, with gh 2.106.0, read only.

- **The issue timeline records labels with their actor.** `gh api repos/CodaColaLight/nightmill/issues/177/timeline
  --paginate --jq '.[] | {event, actor: .actor.login, label: .label.name, created_at}'` returned `labeled` events with
  `actor.login`, `label.name` and `created_at`, oldest first (for example `labeled`, `CodaColaLight`, `needs-spec`,
  `2026-11-06T19:22:57Z`). The filter of rule 3 run on that issue for `needs-spec` printed exactly
  `labeled	CodaColaLight	2026-11-06T19:22:57Z`. No `unlabeled` event was found in this repository to read; that
  it carries `label.name` and `actor.login` the same way is from GitHub's "Issue event types" page (Left).
- **A pull request's reviews.** `gh api repos/<owner>/<repo>/pulls/<n>/reviews` answers a JSON array (`[]` for spec
  PR #476, which has none); gh prints a hint about `gh event listen` on standard error for a pull request read, and
  standard output holds only the filtered result. No pull request of this repository has a review, so the fields
  `user.login`, `state` (`APPROVED`, `CHANGES_REQUESTED`, `COMMENTED`, `DISMISSED`) and `submitted_at` are from
  GitHub's "Pull request reviews" REST page, not from a run (Left).
- **The repository role of any login is readable.** `gh api repos/CodaColaLight/nightmill/collaborators/<login>/permission
  --jq .permission` printed `admin` for the owner, `read` for an unrelated public account and `none` for
  `github-project-automation[bot]` (with `%5Bbot%5D` in the path), each with exit 0. `gh api repos/CodaColaLight/nightmill
  --jq .owner.type` is `User`, and its `.permissions.admin` is `true` for the login gh runs as.
- **A board status change is in the timeline after all**, contrary to the issue's Context. The REST timeline has
  `project_v2_item_status_changed` events with `actor.login` but no status names. GraphQL
  `issue(number: 177) { timelineItems(itemTypes: [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT]) { nodes { ... on
  ProjectV2ItemStatusChangedEvent { actor { login } createdAt previousStatus status project { number } } } } }`
  answered three events, among them `CodaColaLight`, `previousStatus: "Backlog"`, `status: "Ready"`, project 2. This
  spec follows the acceptance criteria (label or review) and does not use it; see Left.
- **The guard lets the new reads through.** `scripts/guard.sh` fed the three commands of rule 3 (timeline, reviews,
  permission) as Bash tool calls, in an empty project folder, exited 0 with no output for each.
- **Who adds a label, who reviews.** Adding a label needs the triage role or more; any account that can read a public
  repository can submit a review, and its state is `APPROVED` whatever its role. So the actor's role, not only its
  `APPROVED`, decides (decision 3). That a pull request's author cannot approve their own pull request is said in the
  README (Security model, Code owners) and in the spec of iteration 96; it was not run here (Left).
- **What `/next` reads today** (`skills/next/SKILL.md` step 1): the login with `gh api user --jq .login`, only that
  login's comments, the last of them that starts with `Spec: ` and contains `Waiting for approval.` (it names the spec
  pull request as `Spec: <path> (PR #<pr>)`), and `lastEditedAt`; the claim comes after the edit check. Spec pull
  requests are auto-merged before the story reaches Spec review (`workflow`, status table), unless a ruleset holds
  them for a review (iteration 96).
- **The labels `/init` creates** (`skills/init/SKILL.md`, Labels table) include two fixed names that are not config
  keys, `blocked` and `paused`. This repository has no label `approved` (`gh api repos/CodaColaLight/nightmill/labels`).
- **The driver** (`scripts/drive.sh`) tries each Approved story at most once per run, so a `/next` that stops on the
  approval does not loop it.
- **CR-1** is bug #108 (closed): text from issues and comments was read as instructions. Its fix is the data rule of
  the Hard rules, the read of only the agent login's comments, and `/next`'s edit stop; none of them shows who set
  Approved.

## Decisions

1. **The record.** An approval counts when one of these holds, read in this order:
   1. *The label.* Of the issue's timeline events `labeled` and `unlabeled` for the label `approved`, the last one is
      `labeled`, and its actor is an admin of the repository (decision 3).
   2. *The review*, only when the spec comment names a pull request (`Spec: <path> (PR #<pr>)`). Of the reviews of
      PR `<pr>`, take for each login its last review whose state is `APPROVED`, `CHANGES_REQUESTED` or `DISMISSED`
      (a `COMMENTED` review changes nothing); one login whose last such review is `APPROVED` is an admin.
   Reason: these are the two records the criterion names; a label removed, a review dismissed or followed by changes
   requested no longer approves. No time order against the spec comment or the body edit is added: the edit stop
   already covers a body changed after the spec went to approval.
2. **The label is `approved`**, a fixed name in the skills, not a config key. `/init` creates it like `blocked` and
   `paused` (colour `1A7F37`, description `The maintainer approved the spec; /next checks that an admin added it`); a
   project already set up runs `/nightmill:init` again (it creates missing labels and leaves existing ones) or creates
   it by hand (`gh label create approved --color 1A7F37 --description "..."`, in the README). Reason: a key would be a
   second story trigger for a name no project needs to change, and `blocked` and `paused` set the precedent.
3. **The maintainer's login is any admin of the repository**: `gh api repos/<owner>/<repo>/collaborators/<login>/permission
   --jq .permission` prints `admin`. For a repository owned by a user, that is the owner alone (a user's repository
   has no other admins); for an organization's, its owners and the repository's admins. `maintainer.name` is not used:
   it is a display name (iteration 96, rule 6). Reason: it is what gh can read for any login, it needs no key, and it
   agrees with iteration 96: the agent's own login has Write and never Admin (its decision 3), so with a separate login
   the agent can make neither record count, and the maintainer approves as the human login. The Hard rules' sentence
   that the comments read are those of the login the agent runs as does not change.
4. **A login is looked up only when it is letters, digits and single hyphens** (`^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$`, at
   most 39 characters). Any other actor (a bot such as `name[bot]`, an empty one) is not an admin, with no call. Reason:
   the login comes from the API and goes into a command; the pattern keeps data out of the shell, and no bot is an
   admin.
5. **Only a story found at Approved is checked.** A run that resumes at In progress, Review, or Done for a story in
   several pull requests (row N2a) is not checked again: its start was the approved one. Reason: a story already In
   progress before this change must not be stranded, and the record was checked when its first run started.
6. **Stories approved before this change.** No grace rule: a story at Approved without a record is refused with the
   missing line (rule 4), which names the way forward. The maintainer's one step is to add the label `approved` to the
   issue as the admin login (`gh issue edit <n> --add-label approved`, or in the browser), then run `/next` again.
   Reason: a rule that let old approvals through would let any story at Approved through, which is the gap this story
   closes.
7. **Text in the skill, no script.** The three reads are single `gh api ... --jq` commands that the skill already has
   the permission for (`Bash(gh api:*)`, iteration 43), and the decision over their few output lines is a short rule,
   like the claim of iteration 92. A script would add a smoke test, a `gh.sh` timeout path and an allow rule for no
   gain in what is enforced: the check is a step of the model either way.
8. **The agent never makes the record.** The Hard rules of `workflow` and of `/next` say: never add the label
   `approved` and never submit an approving review. No skill text contains `--add-label approved`, and the stop lines
   say "the maintainer adds the label" without the command, so the agent is never shown a command for it. The guard
   does not refuse it yet (Not done).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The approval is recorded as a label added by the maintainer's login, or as an approving review by that login on the spec PR | Decisions 1, 2, 3, 6; rules 1, 6, 7, 8, 9 |
| 2 | `/next` reads the actor from the issue timeline or the PR and refuses an approval made by anyone else | Decisions 1, 3, 4, 5, 7; rules 2, 3 |
| 3 | The skill says what it found and changes nothing when it refuses | Rule 4 |

### Rules

1. **The status flow** (`skills/workflow/SKILL.md`, `## The status flow (fixed)`). The Approved row keeps its Who sets
   it cell (`**only the maintainer**`); its Meaning becomes: the maintainer approved the spec and recorded it (**The
   approval** below); **any** worker may implement it. Under the table, after "Bugs skip the spec", a paragraph
   starting `**The approval.**` states decision 1 (the label `approved` or an approving review of the spec pull
   request), decision 3 (an admin of the repository, read with `/collaborators/<login>/permission`), that the board
   status still picks the story and `/next` verifies the record (rule 3 of `/next`), and points to
   `docs/decisions/0006`. Rule 5 of **Picking an issue** (The claim) names `/next`'s approval check among the checks
   that change nothing, after the check for a body edited after the spec comment.
2. **Where in `/next`** (`skills/next/SKILL.md`, `## 1. Pick the issue`): a new bullet starting `**The approval**`,
   directly after the bullet of the check for a body edited after the spec comment and before the bullet "At In
   progress or Review". It runs only when the status found is Approved (decision 5), named by number or picked from
   the board. The claim bullet then reads "after the check for a body edited after the spec comment, the approval
   check and the resume". A refusal of a board pick stops the run; `/next` does not go on to the next Approved story
   (as the claim's refusal does).
3. **The reads**, in this order, each one command with no pipe; `<pr>` is the number in the spec comment found by the
   edit check, absent when that comment names none:
   1. `gh api repos/<owner>/<repo>/issues/<n>/timeline --paginate --jq '.[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "approved") | [.event, .actor.login, .created_at] | @tsv'`;
      the last line counts.
   2. When the last line is `labeled`, the role of its actor (decision 4 first):
      `gh api repos/<owner>/<repo>/collaborators/<login>/permission --jq .permission`. `admin`: the approval is found;
      the review is not read.
   3. Otherwise, with `<pr>`: `gh api repos/<owner>/<repo>/pulls/<pr>/reviews --paginate --jq '.[] | select(.state == "APPROVED" or .state == "CHANGES_REQUESTED" or .state == "DISMISSED") | [.user.login, .state, .submitted_at] | @tsv'`;
      for each login its last line counts; for each login whose last line is `APPROVED`, oldest first, the role as in
      2, until one is `admin`. A login's role is read once per run.
4. **What it prints**, each one line, the fixed style of the skills. `<o>/<r>` is `<owner>/<repo>`; `<found>` lists
   what was read, joined with `; `: `label approved added by <login> at <created_at>` for the label's last `labeled`
   event, `approving review by <login> on PR #<pr> at <submitted_at>` for each last `APPROVED` review.
   - Found: `Approval of #<n>: <the one record that counts, in the form of <found>>, an admin of <o>/<r>.` and go on.
   - Made by someone else (no record counts, and `<found>` is not empty):
     `Stopped: the approval of #<n> was not made by an admin of <o>/<r>: <found>. Nothing was changed; the status stays Approved. The maintainer adds the label approved as an admin.`
   - Missing (no `labeled` last event and no `APPROVED` last review):
     `Stopped: #<n> is at Approved, but no approval is recorded: no label approved added by an admin of <o>/<r> and no approving review by one on <PR #<pr> | the spec pull request (the spec comment names none)>. Nothing was changed; the status stays Approved. The maintainer adds the label approved as an admin.`
   - Cannot be read (any of the commands fails, or answers what the rule cannot read):
     `Stopped: the approval of #<n> could not be read: <the first line of gh's message>. Nothing was changed; the status stays Approved.`
   A stop changes nothing: no status, label, assignment, comment, milestone, branch or slot (the claim comes after it),
   and it reports no step.
5. **The edit stop does not change.** It runs first, with its line and its rule; the approval is read only when it
   passes. A body edited after the spec comment stops the run as today, whatever the record says.
6. **`/spec` step 6** (`skills/spec/SKILL.md`): "Only the maintainer sets Approved" becomes: only the maintainer sets
   Approved and records the approval (the label `approved`, or an approving review of the spec pull request from
   another login than its author; **The approval** in the `workflow` skill). The spec comment
   (`Spec: <path> (PR #<pr>). Waiting for approval.`) does not change.
7. **`/init`** (`skills/init/SKILL.md`, the Labels table): a row `` | `approved` | `1A7F37` | The maintainer approved the spec; /next checks that an admin added it | ``
   after the `paused` row.
8. **README.md.**
   - `## The flow`: the Approved row's Meaning as in rule 1; after "Two gates belong to the maintainer, Ready and
     Approved." one or two sentences: approving takes the board status and the label `approved` on the issue (or, when
     the agent runs as a separate login, an approving review of the spec pull request); `/next` checks that an admin
     of the repository made it and stops otherwise; a project set up before this version creates the label
     (`gh label create approved --color 1A7F37 --description "..."`, or `/nightmill:init` again) and adds it to every
     story already at Approved (`gh issue edit <n> --add-label approved`).
   - `### Who can influence it`, item "Anyone with write access to the board": it can still set a status, but `/next`
     starts only on an approval recorded by an admin of the repository, keeping the link to #177.
   - `### What is enforced`, row `` `/next` checks who set Approved ``: State `enforced by /next's text only: it reads
     who added the label approved (the issue timeline) or approved the spec pull request (its reviews) and refuses
     anyone but an admin of the repository; while the agent runs as the maintainer's login it cannot tell the two
     apart`; the Issue cell keeps #177.
9. **The decision record** `docs/decisions/0006-an-approval-is-recorded-by-an-admin.md`, in the form of 0005: title
   `# 0006: an approval is recorded by a label or a review of an admin, and /next checks it`, `Date:` the day the pull
   request opens, `Status: accepted by the maintainer's approval of the spec of iteration 97 (#177)`, then `## Question`
   (the board keeps no record GitHub ties to the maintainer that the skills read; an agent or an injected instruction
   with board access could set Approved), `## Decision` (decisions 1, 2, 3 and 5 as rules; the eight statuses, their
   order and who sets each do not change; Approved alone no longer starts `/next`), `## Why` (the label event and the
   review carry their actor; an admin is the role the agent's own login never has in the setup of iteration 96), at
   most 35 lines.
10. **Hard rules.** `skills/workflow/SKILL.md` and `skills/next/SKILL.md`, after "Never set Ready or Approved": "Never
    add the label `approved` and never submit an approving review." The existing sentence stays word for word.

## Tests

Text tests (iteration 73: commands, line starts, names and order, not the prose). New **`tests/test-approval.sh`**,
in the style of `tests/test-claim.sh` (text joined, newlines to spaces, runs of spaces made one; `has`, `lacks`,
`before`; each miss `FAIL: ...`), a step of `tests/check.sh`:

- Criterion 1:
  - `skills/workflow/SKILL.md` contains `**The approval.**`, `` `approved` ``, `/collaborators/<login>/permission`
    and `docs/decisions/0006`; the Approved row of the status table still contains `**only the maintainer**`; its
    Hard rules contain ``Never add the label `approved` and never submit an approving review.`` and still
    `Never set Ready or Approved.`
  - `skills/next/SKILL.md` Hard rules contain the same sentence.
  - `skills/spec/SKILL.md` step 6 contains `` `approved` ``; it still contains `Waiting for approval.`
  - `skills/init/SKILL.md` contains `` | `approved` | `1A7F37` | ``.
  - `docs/decisions/0006-an-approval-is-recorded-by-an-admin.md` exists and contains `Status: accepted`.
  - No file `skills/*/SKILL.md` or `agents/*.md` contains `--add-label approved` (decision 8).
  - `README.md` contains `gh label create approved` and `gh issue edit <n> --add-label approved`, and the row
    `` `/next` checks who set Approved `` no longer contains `not enforced yet`.
- Criterion 2, in the region of `/next` from `## 1. Pick the issue` to `## 2. Implement the approved story`: it
  contains `/issues/<n>/timeline --paginate`, `.label.name == "approved"`, `/pulls/<pr>/reviews --paginate`,
  `/collaborators/<login>/permission --jq .permission` and the login pattern of decision 4; `lastEditedAt` stands
  before `**The approval**`, and `**The approval**` before `**The claim**`. `tests/smoke-guard.sh` gets three `B`
  cases, exit 0, after "next last edited query": the three commands of rule 3 with `o`, `r` and numbers filled in (the
  guard lets `/next`'s reads through).
- Criterion 3, same region: it contains the starts `Approval of #<n>: `,
  `Stopped: the approval of #<n> was not made by an admin of `, `Stopped: #<n> is at Approved, but no approval is recorded: `
  and `Stopped: the approval of #<n> could not be read: `, and `Nothing was changed; the status stays Approved.` at
  least three times in the bullet.

Each new pin is broken once in a scratch copy and seen to fail (drop the timeline command, put **The approval** after
the claim, drop a stop line, add `--add-label approved` to `skills/next/SKILL.md`, drop the `/init` row), then restored;
How verified lists the results. The pins that read text this iteration touches still pass: `tests/lint.sh` "== text
from issues is data" (`gh api user --jq .login`, `lastEditedAt`, `Waiting for approval.` stay), `tests/test-claim.sh`
(the claim before `Set the status to **In progress**`), `tests/test-security-model.sh` (the #177 link stays),
`tests/test-next-status-line.sh`, `tests/test-resume-stuck.sh`, `tests/test-guard-rules.sh`. `bash tests/check.sh` is
green.

What only the manual check shows: that the model runs the reads, applies decision 1 to their output and prints the
right line. **Manual check**, in a scratch repository the maintainer owns with a board set up by `/nightmill:init`
from a separate checkout of the branch (`claude --plugin-dir <that checkout>`):

1. `/nightmill:init` again: the label `approved` is created (or reported as existing).
2. A story at Approved with a spec comment and no label: `/next <n>` prints the missing line; the board, the issue's
   labels, assignees and comments and `slot.sh --list` are as before.
3. The owner adds `approved`: `/next <n>` prints `Approval of #<n>: label approved added by <owner> ...` and goes on to
   the claim (stop it there).
4. With a second login that has Write (or triage) on the repository, if one is at hand: the label removed by the
   owner and added by that login: `/next <n>` prints the someone-else line naming it. Then, as that second login acting
   as the agent (`gh auth switch`), the owner approves the spec pull request: whether GitHub accepts a review on a
   merged pull request is seen here (Left), and `/next` finds the review when it does.
5. A failing read (for example a wrong `github.repo` in a scratch config): the cannot-be-read line.
6. Without a second login, step 4 is not done, and How verified says `Manual check: not done: <why>`.

## Files touched

- `skills/workflow/SKILL.md`: the Approved row's Meaning, the paragraph **The approval** (rule 1), the claim's list
  of checks (rule 1), the Hard rules sentence (rule 10).
- `skills/next/SKILL.md`: the bullet **The approval** with its reads and lines (rules 2 to 5), the claim bullet's
  order sentence, the Hard rules sentence (rule 10).
- `skills/spec/SKILL.md`: step 6's sentence (rule 6).
- `skills/init/SKILL.md`: the Labels row (rule 7).
- `README.md`: `## The flow`, the Who can influence it item and the #177 row (rule 8).
- `docs/decisions/0006-an-approval-is-recorded-by-an-admin.md`: new (rule 9).
- `tests/test-approval.sh`: new (Tests).
- `tests/smoke-guard.sh`: three pass cases (Tests).
- `tests/check.sh`: `add bash test-approval.sh` in name order (before `add bash test-baseconfig-pathconv.sh`), and
  `test-approval.sh` added to the `map` lines of `README.md`, `skills/init/*`, `skills/next/*`, `skills/spec/*` and
  `skills/workflow/*`.
- `CHANGELOG.md`, under `Unreleased`: `- Iteration 97 (#177): /next starts only on an approval recorded by an admin of
  the repository: for a story at Approved it reads who last added the label approved (the issue timeline) or approved
  the spec pull request (its reviews), checks that login's role with gh api .../collaborators/<login>/permission, and
  otherwise stops with what it found, changing nothing; /init creates the label approved, the Hard rules forbid the
  agent to add it or approve a pull request, and docs/decisions/0006 records the rule. Stories already at Approved
  need the label added once by the maintainer. No config key.`

## Risks

- **One login for agent and maintainer.** The check then cannot tell them apart: an agent, or an injected instruction
  it obeys, could add the label as that admin login, and only the Hard rule (decision 8) stands in the way. The check
  binds fully only with a separate agent login without admin (iteration 96). The README row says so.
- **A maintainer who is not an admin** (an organization's member with Maintain) cannot approve. Stated in 0006 and the
  README sentence; widening the role would be a later story.
- **Stranded stories at the upgrade.** Every story at Approved without the label stops `/next` until the maintainer
  adds it; the stop line says what to do, and the CHANGELOG and README say it before the upgrade. The driver tries the
  story once per run and goes on.
- **API facts not run here** (the `unlabeled` payload, the review fields, a review on a merged pull request, the
  self-approval refusal). The implementer checks each against GitHub's documentation and names the page in How
  verified; the manual check shows what it can.
- **The model misreads the output.** The rule is short and the lines are pinned, but only the manual check shows the
  model applies it; the README row calls it "the skill's text only".

## Size estimate

M: about 15 lines in `skills/workflow/SKILL.md`, 35 in `skills/next/SKILL.md`, 3 in `skills/spec/SKILL.md`, 1 in
`skills/init/SKILL.md`, 10 in `README.md`, 30 in the decision record, 90 in `tests/test-approval.sh`, 4 in
`tests/smoke-guard.sh`, 6 in `tests/check.sh` and 1 in `CHANGELOG.md`: about 195 changed lines.

## Not done

- No new status, no change to who sets a status, no board column or workflow.
- No config key for the label or for the maintainer's login; `maintainer.name` is not read.
- The guard does not refuse `gh issue edit --add-label approved` or an approving review by the agent; the Hard rule is
  text only (a possible later story).
- The board's own status events (`ProjectV2ItemStatusChangedEvent`) are not read (Left).
- No check of the record in a resumed run, in `/spec`, `/fix` or the driver, and `/nightmill:status` does not show it.
- No order check of the record against the spec comment or a body edit beyond the existing edit stop.
- No label is created and no story is labelled in this repository or any project by the pull request; the maintainer
  does that after the merge.
- The Hard rules' wording that the maintainer is the login the agent runs as (for comments) is not changed.

## Left

- **The issue's premise does not hold today.** GitHub's GraphQL timeline has `ProjectV2ItemStatusChangedEvent` with
  the actor, the previous and new status and the project number (Facts), so the board's Approved could be traced
  without a label. In a one-login setup that route would be stronger than the label, because the guard refuses an
  agent's status edit to Approved but not an added label. This spec follows the criteria (label or review); whether to
  read the status event instead or as well is the maintainer's call, and a change of the story's criteria. The
  implementer should not use it under this spec. Whether that event is stable and documented (and whether it covers a
  status field not named `Status`) was not checked; the page to read is GitHub's GraphQL reference, objects,
  `ProjectV2ItemStatusChangedEvent`.
- **A review on a merged spec pull request.** Spec pull requests are auto-merged before Spec review. Whether GitHub
  accepts an approving review on a merged pull request was not checked; if it does not, the review route works only
  where a ruleset holds the spec pull request open for the review (iteration 96's setup), and the label is the route
  otherwise. Manual check step 4 shows it; How verified names GitHub's "Pull request reviews" REST page and "Approving
  a pull request with required reviews".
- **Self-approval.** That GitHub refuses an approving review by the pull request's author (so with one login only the
  label route exists) is taken from the README and iteration 96, not run here; the implementer names GitHub's "About
  pull request reviews" page.
- **The `unlabeled` event and the review fields** are from GitHub's "Issue event types" and "Pull request reviews"
  REST pages, not seen in this repository; the implementer checks them there.
- **The admin rule against an organization's practice.** For an organization whose maintainer has Maintain, not
  Admin, no approval counts. Whether that should widen is the maintainer's call.
