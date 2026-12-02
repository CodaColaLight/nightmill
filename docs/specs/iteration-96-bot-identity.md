# Iteration 96: the README says how to run the agent as its own login, and /init reports which login it runs as

Status: delivered in iteration 96 (PR #480)

Story #178, epic #107 (Hardening from the code review), feature FE-8. The agent runs as whatever login `gh` is signed
in as, today the maintainer's, so the maintainer is the author of its pull requests and cannot give the approving
review a ruleset requires. This iteration documents how to run the agent as a separate machine user, with the exact
token scopes or permissions the skills' `gh` calls need, and why a GitHub App does not work with this version. `/init`
reads the login the CLI runs as and its role on the repository, says in one report line whether a required review can
gate that login's pull requests, and offers to explain the setup; it creates no user, token or ruleset. Criterion 3 (a
`CODEOWNERS` file and the code-owner review rule) is already in the README's "Code owners for sensitive paths" and is
not redone; that bullet only gets a link to the new section. Changes `README.md`, `skills/init/SKILL.md`,
`tests/test-security-model.sh` and `CHANGELOG.md`.

## Story trigger and manual check

**Not a story trigger.** Of `escalation.storyTriggers`:

- *A change to the status flow or who sets a status*: no. The eight statuses and who sets them stay; only the login an
  agent's edits come from changes, at the project's choice. No decision record is needed, and none in
  `docs/decisions/` (0001 to 0005) is contradicted.
- *A new, renamed or removed config key*: no. The comparison uses `github.owner` and `maintainer.name`, which exist;
  the login is read at run time. Invariants "Config-driven" and "Compatible" hold.
- *A change to the slot marker format*: no. No script changes.

**The manual check applies**: `skills/init/SKILL.md` is under `verification.manualCheckPaths` (`skills`). Steps are in
Tests. Until it is done in full the pull request is not auto-merged (iteration 87).

**Shells.** No script in `scripts/` changes, so no smoke step is added. `tests/test-security-model.sh` is bash, runs
from `tests/lint.sh`, and so runs in every lint job.

## Facts this rests on

Read on `spec/96-bot-identity` at 6f85471 (equal to `main`), on 2026-12-02, read only.

- **Every skill reads its login with `gh api user --jq .login`** (`workflow` Hard rules and The claim, `/spec` and
  `/next` step 1, the claim comment), and `scripts/drive.sh` with `gh api user -q .login`. Of an issue's comments a
  skill reads only those of that login, and the Hard rules call that login *the maintainer*.
- **The `gh` calls of the skills and scripts** (grep of `skills/`, `agents/`, `scripts/`): `gh issue view|edit|comment|
  reopen|list|create`, `gh issue edit --add-assignee @me|--remove-assignee @me|--add-label`; `gh pr create|view|list|
  edit|comment|checks|merge --auto`; `gh project item-list|item-edit|item-add|field-list|view|list|link|copy|create|
  field-create`; `gh api graphql` (queries, and the mutations `addSubIssue`, `createProjectV2View`,
  `enablePullRequestAutoMerge`, `updateProjectV2Field`, `updateProjectV2ItemFieldValue`, `updateProjectV2View`);
  `gh api repos/<owner>/<repo>/issues/<n>/comments`, `.../milestones` (GET, and `-X POST` in `/spec`),
  `.../actions/jobs/<job>/logs`; `gh label create|list` (`/init` only); `gh release create|view` (`release.sh`, run
  by the maintainer); `gh auth status`; `gh repo view`; `git push -u origin <prefix>...`.
- **`gh auth login --help`** (gh 2.106.0): a classic token passed with `--with-token` needs at least `repo`,
  `read:org` and `gist`; a fine-grained token is better given as `GH_TOKEN`. The README's Token scopes bullet already
  names `repo`, `read:org`, `gist`, `project` and withholds `workflow`.
- **The README already says** (Running on a schedule, "The token scope") that the workflow's `GITHUB_TOKEN` "cannot
  write a board owned by a user". That this holds for any App installation token is this spec's inference (decision
  1), not the README's.
- **Comments the skills read and post as the agent's login** (`skills/next/SKILL.md`, `skills/spec/SKILL.md`, the
  workflow skill's Hard rules and Picking an issue): `/spec` and `/next` step 1 read only the comments of the login
  they run as. `/next`'s edit stop (step 1, line 77 to 82) takes the last of those comments that starts with `Spec: `
  and contains `Waiting for approval.`, stops when the body was edited after it, and is cleared only by "posting the
  spec comment again as that login"; the text does not say what happens when no such comment of the login exists.
  `/spec` posts that comment in step 6, and on a rerun at Spec review (rows R1, R2) "when it is missing", judged by
  the comments of its own login; `/spec` refuses a story at Approved. "The maintainer asked to review it" counts only
  from the run's prompt and that login's comments (`/next` step 6, workflow Review). Each "only when no comment of
  the maintainer's login starts with ..." (the claim comment, `Auto-merge is not enabled:`, `Split proposed for`,
  `Checks of PR`, the stop comments) looks only at that login's comments.
- **This repository** has no `CODEOWNERS` file; its board is owned by a user account.

## Decisions

1. **A machine user is the supported way; a GitHub App is described and stated as not working with this version.** An
   App's installation token cannot call `GET /user`, so every skill stops at `gh api user --jq .login`; it cannot
   reach a board owned by a user account; and it expires after one hour, inside one run. The README lists the App
   permissions (rule 4) so that a later story can start from them, and says these three reasons. An App acting for a
   user (a user-to-server token) is that user, so it is not a separate login.
2. **Classic token or fine-grained token, by who owns the repository and the board.** A machine user that is an outside
   collaborator on a repository owned by a user account can use only a classic token there; a fine-grained token works
   only for an organization the machine user is a member of. So: user-owned repository or board, classic token (rule
   3); organization-owned repository and board, a fine-grained token is allowed (rule 4).
3. **Repository role Write, never Admin, and no bypass.** Write covers every call above (push, issues, assignees,
   labels, milestones, pull requests, auto-merge). An admin can change the ruleset through `gh api`, which no rule
   refuses, and an admin bypass would let the agent past the review it is meant to wait for.
4. **Pushes use the machine user's credentials too.** With "require approval of the most recent reviewable push" on,
   the last pusher cannot approve; pushes with the maintainer's SSH key would make the maintainer that pusher. So the
   README says: an HTTPS remote with `gh auth setup-git` while the machine user is the active `gh` account, or an SSH
   key of the machine user.
5. **One login for every run.** A claim (iteration 92) refuses an issue assigned to another login, so all runs of a
   project use the same machine user; a switch leaves assignments the maintainer removes by hand.
6. **The skills' comment rule is not changed.** With a machine user, "the login the agent runs as" is the machine user,
   so only its own comments are read and the maintainer's comments no longer steer a run. Reading a second login needs
   a key for the human's login, which the story excludes (no new key). The README states the consequences in full
   (rule 2a): the maintainer's words reach a run through the issue body, read before Ready or Approved, and the run's
   prompt; `/next`'s edit stop is cleared only by a spec comment of the machine user; spec comments and other comments
   made by the maintainer's login before the switch are no longer read.
7. **The login check classifies in a fixed order** (rule 6): owner, maintainer, admin, separate. The admin step makes
   the check right for an organization's repository, where the maintainer's login never equals `github.owner`.
8. **An offer, not a question.** Iteration 1's rule that a configured project is asked nothing holds: the offer is one
   report line; the explanation is printed only when the user then asks for it.
9. **The `/init` explanation names no `gh auth` command that signs in or changes anything; it points to the README
   for them.** Of the two ways to make rule 8 and check 8 agree, this keeps `/init` read-only and testable by
   absence: the skill text contains none of `gh auth login`, `gh auth refresh`, `gh auth switch` and
   `gh auth setup-git` (check 8), so neither the explanation nor any step can lead the agent to run one. The README
   names them (rule 2, check 7).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The README describes how to run the agent as a separate machine user or GitHub App, with the token scopes it needs | Decisions 1 to 6; rules 1 to 5 |
| 2 | `/init` offers to explain it and checks which login the CLI runs as | Decisions 7 to 9; rules 6 to 8 |
| 3 | A `CODEOWNERS` file protecting sensitive paths is described, with the ruleset setting that makes it effective | Already done in the README, "Code owners for sensitive paths"; not redone. Rule 5 adds one link to it |

### Rules

1. **Where.** A new section `## Running as a separate login` in `README.md`, directly after `## Security model` (after
   its table and the paragraph below it) and before `## Configuration`. Iteration 39's rule that the Security model has
   only its four sub-headings holds: the new section is outside it.
2. **What the section says**, each item present; the wording is the implementer's:
   - why: a pull request's author cannot approve it, so a required review or code-owner review gates nothing while the
     agent runs as the maintainer; with its own login, the maintainer reviews its pull requests and auto-merge waits
     for that review (`gh pr merge --auto` stays on; the run ends green with auto-merge on, as today);
   - the steps: create a machine user (GitHub allows one free machine account per person) with two-factor
     authentication; invite it to the repository with the Write role, not Admin, and put neither it nor its role on
     the ruleset's bypass list (decision 3); give it Write access to the board (a user's board: the project's
     Manage access; an organization's board: the same, as a member); create its token (rule 3 or 4); sign `gh` in
     with it (`gh auth login --with-token`, and `gh auth switch --user <login>` to choose between stored accounts, or
     a separate OS user on the machine, for example the self-hosted runner's user of Running on a schedule); make
     pushes use it (decision 4: `gh auth setup-git`, or the machine user's SSH key); add `CODEOWNERS` and the
     code-owner review rule (link [Security model](#security-model) and name the bullet "Code owners for
     sensitive paths", which is a list item, not a heading); run `/nightmill:init` again and read its login line;
   - who runs `/init`: the board, labels and repository link of a first setup need the board owner's rights, so the
     maintainer runs a first `/init` as their own login and switches afterwards; the login line then says so;
   - the consequences: decision 5 (one login for every run) and decision 6, as rule 2a;
   - the GitHub App paragraph of decision 1, with rule 4's permissions;
   - how to check: `gh api user --jq .login` prints the login, `gh auth status` the scopes,
     `gh api repos/<owner>/<repo> --jq .permissions.admin` prints `false` for the machine user.

   2a. **What changes for the maintainer**, inside the section without a sub-heading, each item present, from the
   skills as they are (nothing here changes a skill):
   - *Only the machine user's comments are read.* `/spec` and `/next` read an issue's comments only of the login they
     run as, so a comment the maintainer writes as their own login no longer steers a run, and "the maintainer asked
     to review it" counts only from the run's prompt. The maintainer steers through the issue body (before Ready or
     Approved) and the run's prompt.
   - *`/next`'s edit stop.* `/next` stops when the story body was edited after the last spec comment
     (`Spec: ... Waiting for approval.`) of the machine user, and only a spec comment of the machine user clears it.
     So the maintainer edits a story body only before `/spec` posts its spec comment. After that, at any status, the
     maintainer checks the edit and clears the stop by posting the spec comment as the machine user:
     `gh auth switch --user <machine user>`, then
     `gh issue comment <n> --body "Spec: <path> (PR #<pr>). Waiting for approval."`, then switches back (or from the
     machine user's OS account). A `/spec <n>` rerun does not clear it: it posts the spec comment only when the machine
     user has none (rows R1, R2), and refuses a story at Approved.
   - *Comments from before the switch.* Spec comments and every other comment made by the maintainer's login before
     the switch are no longer read. For a story at Spec or Spec review, `/spec <n>` run as the machine user posts the
     spec comment again; for a story at Approved, the maintainer posts it as the machine user as above before the
     next `/next`, since the skill text does not say what `/next` does when the machine user has no spec comment. A
     comment the skills post only once (the claim comment, `Auto-merge is not enabled:`, `Split proposed for`,
     `Checks of PR`, the stop comments) can appear a second time, under the machine user, on an issue or pull request
     the old login already commented.
   - *Assignments* (decision 5): an issue assigned to the old login is refused to the machine user until the
     maintainer removes that assignee.
3. **Classic token** (the machine user's; required when the repository or the board is owned by a user account):
   `repo` (contents, issues, pull requests, milestones, Actions job logs, the comments API), `read:org` and `gist`
   (the minimum `gh` accepts with `--with-token`; nightmill uses neither), `project` (board reads, `item-edit`,
   `item-add`, `link`, the `ProjectV2` mutations). Not `workflow`, as the Token scopes bullet says. No other scope.
4. **Fine-grained token or App permissions** (organization-owned repository and board only), each with the calls that
   need it: repository **Contents** read and write (`git push`, `gh pr create`'s head); **Issues** read and write
   (`gh issue view|edit|comment|reopen|create`, assignees, labels, milestones, `addSubIssue`); **Pull requests** read
   and write (`gh pr create|edit|comment|view|list`, `enablePullRequestAutoMerge`); **Actions** read (job logs);
   **Commit statuses** read (`gh pr checks`); **Metadata** read (always required); organization **Projects** read and
   write (`gh project`, the `ProjectV2` queries and mutations). An App also needs **Checks** read for `gh pr checks`.
   Not **Workflows**, **Administration** or **Members**. The implementer checks each name against GitHub's
   permissions pages for fine-grained tokens and Apps; the pull request's How verified names the pages, and a name the
   page spells otherwise is corrected, never widened.
5. **Links from the Security model.** `### Who can influence it`, item "The maintainer's login": one sentence added,
   that the agent can run as a separate login, linking `(#running-as-a-separate-login)`. `### What to restrict`: a new
   bullet **A separate login for the agent**, after Branch protection and before Code owners, two sentences and the
   link. The Code owners bullet keeps its text and gets the link at the end of "It gates nothing while the agent runs
   as the maintainer" sentence group (one clause, `see [Running as a separate login](#running-as-a-separate-login)`).
   The `### What is enforced` row of #178 becomes: State `enforced by the base branch's ruleset (a required review
   from code owners) where the agent runs as a separate login that is not an admin and the project sets the rule;
   /init reports the login`, Issue cell unchanged. The `## Install` sentence on `gh` gets: signed in as the login the
   agent runs as, linking the new section.
6. **`/init` reads the login** in step 1, two new rows of the Detect table after `github.owner`, `github.repo`, both
   after the guard's self-test (which stays the first call):
   | Value | Source |
   |---|---|
   | the agent's login | `gh api user --jq .login` |
   | its admin role | `gh api repos/<owner>/<repo> --jq .permissions.admin` (`true` or `false`) |

   Neither is a config key and neither is asked. The classification, first match wins, logins compared without
   regard to case: **owner** when the login equals `github.owner`; **maintainer** when it equals `maintainer.name` of
   the existing config (a name detected in this run from the same login is not compared; `maintainer.name` is a
   display name, so this step matches only where a project wrote the login there, and rarely does); **admin** when the role read
   is `true`; **separate** otherwise.
7. **The report line**, printed in step 6 every run, with no plan line and nothing asked. **Its place** (iteration 47
   decision 4.6 and iteration 85 decision 7 keep the `git.mergeFlags` line directly after the guard line): the
   `Agent login:` line is the last of the three, in every combination:
   - guard line (`refuses ...` or `does not run ...`), then `Agent login: ...`, when `git.mergeFlags` contains `--auto`;
   - guard line, then `git.mergeFlags is "<value>", without --auto: ...`, then `Agent login: ...`, when it does not;
   - the guard self-test said `guard: fails closed`: `/init` stops in step 1 with its two lines (iteration 85), before
     the login is read, so no `Agent login:` line and no `git.mergeFlags` line is printed.

   The "Guard hook: does not run (see above)" entry of "Still to do by hand:" is unchanged. `<o>/<r>` is
   `github.owner`/`github.repo`; `<tail>` is
   `Ask me to explain the agent login to see how to run it as a machine user (README: Running as a separate login).`
   - owner: `Agent login: <login>, the owner of <o>/<r>: its pull requests are yours, so a required review cannot gate them. <tail>`
   - maintainer: `Agent login: <login>, the maintainer (maintainer.name): its pull requests are yours, so a required review cannot gate them. <tail>`
   - admin: `Agent login: <login>, an admin of <o>/<r>: it can change the rulesets and use an admin bypass. A machine user needs only Write. <tail>`
   - separate: `Agent login: <login>, not the owner, the maintainer or an admin of <o>/<r>: a required review from code owners can gate its pull requests.`
   - role not read (the second call failed, and the login is not owner or maintainer):
     `Agent login: <login>; its role on <o>/<r> could not be read (<the first line of gh's message>). <tail>`
   - login not read: `Agent login: could not be read (<the first line of gh's message>). The skills read it the same way (gh api user --jq .login); an App's installation token cannot. <tail>`

   The line is not added to "Still to do by hand:" (a recommendation, not a setup step).
8. **The explanation**, printed only when the user asks for it after the report: at most 12 lines, the steps of rule 2
   in order (machine user, Write role and no bypass, board access, classic token with `repo`, `read:org`, `gist`,
   `project` and without `workflow`, sign `gh` in with that token and make pushes use it, `CODEOWNERS` and the
   code-owner review rule, `/nightmill:init` again), the consequences of rule 2a in one sentence (only the machine
   user's comments are read, `/next`'s edit stop included), and the link `README.md#running-as-a-separate-login`.
   For signing in and pushes it names no command and points to that link (decision 9): the skill text contains none
   of `gh auth login`, `gh auth refresh`, `gh auth switch` and `gh auth setup-git`. It runs no command and changes
   nothing: `/init` never creates a user, a token, a collaborator, a ruleset or a `CODEOWNERS` file, and never signs
   `gh` in or switches its account.

## Tests

The README and the skill text are pinned by contracts (iteration 73: commands, links, names; the wording is the manual
check's). **`tests/test-security-model.sh`** (run by `tests/lint.sh`), two new numbered checks after check 6, each
miss `FAIL: <file> ...` and `bad=1`:

- Criterion 1, check 7, on `README.md`: a line exactly `## Running as a separate login` exists, after the line
  `## Security model` and before `## Configuration`; the flat text of the whole file contains
  `(#running-as-a-separate-login)` at least twice (rule 5); the flat text of the new section alone (from its heading
  to the next line starting with `## `) contains `gh api user --jq .login`, `gh auth login --with-token`,
  `gh auth switch`, `gh auth setup-git`, `.permissions.admin`, `CODEOWNERS`, `Waiting for approval.` (rule 2a), and
  the permission names `Contents`, `Issues`, `Pull requests`, `Actions`, `Commit statuses`, `Metadata`, `Projects`.
  The scopes are already pinned by check 3.
- Criterion 2, check 8, on `skills/init/SKILL.md`: it contains `gh api user --jq .login`,
  `--jq .permissions.admin`, `Agent login: ` and `#running-as-a-separate-login`; it contains none of `/collaborators`,
  `/rulesets`, `gh auth login`, `gh auth refresh`, `gh auth switch` and `gh auth setup-git` (rule 8, decision 9: it
  only checks and explains, and the explanation points to the README for those commands). In the text of `## 6.
  Report`, the line `git.mergeFlags is "` comes before `Agent login: ` (rule 7). The guard self-test stays the first
  call of Detect, as `tests/test-guard-rules.sh` already checks.
- Criterion 3: no new check; done before this iteration (check 7 keeps `CODEOWNERS` present).

Each new pin is broken once in a scratch copy and seen to fail (drop the heading, move it after `## Configuration`,
drop one link, drop `gh auth setup-git`, drop `Waiting for approval.`, drop `Agent login: `, add `/rulesets` and
`gh auth login` to the skill, put the `Agent login:` text before the `git.mergeFlags` line), then restored; the
pull request's How verified lists the results. `bash tests/check.sh` is green; the existing pins of
`tests/lint.sh` (`== init skill keeps the install-chat steps`, `== init installs the edit permission`, `== init
installs the run permissions`), `tests/test-guard-rules.sh`, `tests/test-rebase-conflict.sh`,
`tests/test-limits-docs.sh`, `tests/test-skill-config-fallback.sh` and `tests/test-config-from-base.sh` read text this
iteration does not change.

**Manual check** (only it shows the classification and the lines): in a separate checkout of the branch, in a scratch
repository the maintainer owns, start `claude --plugin-dir <that checkout>` and run `/nightmill:init`:

1. Signed in as the owner: the report shows the owner line with the tail, after the guard line (and after the
   `git.mergeFlags` line when a scratch config without `--auto` is used); nothing is asked
   about it. Ask to explain: the explanation of rule 8 appears and no command runs.
2. A configured project (run again): no question, the same line.
3. Signed in as a second login with Write on the repository (`gh auth switch --user <it>`): the separate line.
4. If no second login is at hand, step 3 is not done, and How verified says `Manual check: not done: <why>`.

## Files touched

- `README.md`: the new `## Running as a separate login` (rules 1 to 4); the links and the #178 row of rule 5; the
  `## Install` sentence of rule 5. No other section changes.
- `skills/init/SKILL.md`: the two Detect rows (rule 6), the report line (rule 7), the explanation (rule 8).
- `tests/test-security-model.sh`: checks 7 and 8; its header comment names iteration 96 (#178).
- `CHANGELOG.md`, under `Unreleased`: `- Iteration 96 (#178): the README says how to run the agent as a separate
  machine user (Write role, no bypass, the board's access, a classic token with repo, read:org, gist and project and
  without workflow, or the fine-grained permissions for an organization, pushes with its credentials) and why a GitHub
  App does not work with this version; /init reads the login gh runs as (gh api user --jq .login) and its admin role,
  prints Agent login: ... after the guard line and the git.mergeFlags line, and explains the setup when asked
  (pointing to the README for the gh auth commands). It creates no user, token or
  ruleset. No config key.`

## Risks

- **GitHub facts change** (token kinds, App limits, the one-machine-account rule). Each is checked on the day of
  writing against GitHub's documentation, and How verified names the page.
- **A machine user silences the maintainer's comments** (decision 6). Stated in the README; a project that relies on
  issue comments to steer runs keeps the maintainer's login until a later story.
- **A switch in mid-flight stops or confuses `/next`** (rule 2a): a story approved before the switch has no spec
  comment of the machine user. The README tells the maintainer to post it as the machine user before `/next`; what
  `/next` does without one is not settled by its text (Left).
- **False "separate"**: a login that is neither owner nor admin but is the maintainer under another name, with no
  configured `maintainer.name` matching it. The line then claims a review can gate it; the README's how-to-check
  commands let the maintainer see the truth.
- **Two token routes drift from the calls.** A new `gh` call in a later skill may need a permission rule 3 or 4 does
  not list; the list names the calls behind each permission so the next change can see it.

## Size estimate

M: about 85 lines in `README.md`, 30 in `skills/init/SKILL.md`, 30 in `tests/test-security-model.sh` and 1 in
`CHANGELOG.md`, about 146 changed lines.

## Not done

- No machine user, token, collaborator invite, board access, ruleset or `CODEOWNERS` file is created, for any project
  or for this repository (`CODEOWNERS` here is #162).
- No new config key: no key for the agent's or the human's login, and the skills keep reading only the comments of
  the login they run as (decision 6).
- No support for a GitHub App: `gh api user` and the board access stay as they are.
- `/init` asks no new question and adds no plan line; the login check changes nothing in the config or settings.
- No check of who set Approved (#177) and no change to the claim (#176), the guard or the deny rules.
- No change to `/next`'s edit stop or to any skill's comment rule (rule 2a only describes them).
- The workflow skill's Hard rules keep calling the login the agent runs as *the maintainer* ("the maintainer is the
  login the agent runs as"). With a machine user the new README section contradicts that wording: the machine user is
  not the maintainer. The wording is not changed here (no skill beyond `/init` changes).

## Left

- Decision 6 leaves the maintainer's issue comments unread once the agent has its own login. Whether a later story
  adds a key for the human's login (a story trigger) is the maintainer's call; with it, `/next`'s edit stop could also
  accept a spec comment of the human's login, so no switch of `gh` accounts is needed to clear it.
- `/next` does not say what its edit stop does when the login has no spec comment at all (a story approved before a
  switch). Settling it is a change to `skills/next/SKILL.md`, outside this story; a possible later story.
- The Hard rules' wording "the maintainer is the login the agent runs as" (Not done): rewording it for a machine user
  is a possible later story.
