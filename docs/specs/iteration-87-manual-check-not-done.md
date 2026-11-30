# Iteration 87: a manual check the agent cannot perform is reported as not done, with the maintainer's merge command

Status: delivered in iteration 87 (PR #442)

Story #147, epic #107 (hardening from the code review; finding MD-S12 of the code review of 0.2.0). Today `/next`
step 4 and `/fix` step 5 tell the session to do `verification.manualCheckText`, and `/next` step 7 and **CI and
merging** withhold auto-merge when a pull request "skipped a required manual check", but nothing says when a manual
check counts as done, what the pull request says when it is not, or how the maintainer merges it afterwards; `/fix`
step 6 does not list the case at all. After this iteration the session reports a manual check as done only when it
performed every step itself (decision 1); otherwise "How verified" carries the fixed line `Manual check: not done:
<why>` (decision 2) and, only when that is the one reason auto-merge is withheld, under it the maintainer's merge
command `Merge after the manual check: gh pr merge <branch> <git.mergeFlags>` (decision 3), and auto-merge is withheld
with one fixed line in `/next` and `/fix` alike (decision 4). No `verification.manualCheckCommand` key is added (decision 5). Changes `skills/next/SKILL.md`,
`skills/fix/SKILL.md`, `skills/workflow/SKILL.md`, adds `tests/test-manual-check-line.sh`, and changes
`tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- **Not a story trigger.** The three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no. No status is added, renamed or set by anyone new; a pull
    request without auto-merge stays at Review, as today. No decision record is needed.
  - *A new, renamed or removed config key*: no. Decision 5 rejects `verification.manualCheckCommand`; the text reads
    `verification.manualCheckPaths`, `verification.manualCheckText` and `git.mergeFlags`, which exist. The schema,
    `templates/nightmill.example.json` and the README's configuration table do not change.
  - *A change to the slot marker format*: no. No script changes and no report step is added.
- **Invariants.** *Compatible*: no marker or key changes. *Config-driven*: the skills name the keys, never this
  project's check text or flags. *Generic*: no word of the private word list. *Bash only*: the new test is bash and
  reads only text. *Fixed flow*: unchanged.
- **The manual check applies**: `skills` is in `verification.manualCheckPaths` and `skills/next/SKILL.md`,
  `skills/fix/SKILL.md` and `skills/workflow/SKILL.md` change. Nothing under `agents` or `hooks` changes. Its steps are
  at the end of Tests.
- **Shells and smoke steps.** No script in `scripts/` changes, so no smoke step is added. The new test runs in the bash
  smoke-test job and the Git Bash parts like every `add bash` line of `tests/check.sh` (iteration 70).
- **Hot file.** `skills/workflow/SKILL.md` is in `parallel.hotFiles`: this story is not paired with another that
  changes it.

## Facts this rests on

Read on commit `eff3b98` (main, 2026-11-30). The finding still holds.

- `skills/next/SKILL.md` step 4 (lines 115 to 118): "do `verification.manualCheckText` yourself ... and note the
  steps for the PR". Step 6 puts "your own manual check" into "How verified" with no fixed form. Step 7 (lines 208 to
  211) withholds auto-merge when the pull request "skipped a required manual check" and says "say why in the PR", with
  a fixed line only for an open dispute.
- `skills/fix/SKILL.md` step 5 (lines 59 to 63) has the session do `verification.manualCheckText`; step 6 (lines 134
  to 137) enables auto-merge "for a complete fix" and lists partial, blocking findings, story triggers and an open
  dispute as exceptions, not the manual check. `/fix all`'s final table already has the Verified forms
  `manual check done`, `manual check not done: <why>` and `manual check not needed` (line 1019 f.).
- `skills/workflow/SKILL.md`: **Definition of done** (line 153 f.) requires the manual check when a change touches
  `verification.manualCheckPaths`; **CI and merging** (line 504 f.) withholds auto-merge when a pull request "skips a
  required manual check". README line 308 f. says the same.
- In this repository `verification.manualCheckText` is "Run the changed skill in a real project with
  `claude --plugin-dir <this checkout>` and watch it take the right steps": a headless session cannot watch an
  interactive session. Iteration 84, PR #433, wrote its own wording: `Manual check: not run. ...` and
  `Auto-merge is not enabled: the manual check required for a change under skills/ was not run.`; no merge command.
- The pull request body is written before the number exists: `gh pr create` takes the body and only then prints the
  number. Iteration 86 decision 5 adds that the body is built before the status-line commit and that commit leaves it
  unchanged. `gh pr merge` takes a number, a URL or a branch name; the branch is known when the body is written.
- `/next` row N1 enables auto-merge in a resumed run only when the body does not have `Auto-merge is not enabled`;
  the extra review round (both skills: `/next` "The extra round" step 3, `/fix` the same) builds the body again as step
  6 builds it and sets it with `gh pr edit <pr> --body-file <file>`, runs step 7's rule unchanged, and does not run the
  manual check again.
- Every reason that decides the merge line is known before the body is written (a red check or a rejected push at the
  delivered status line comes later and does not decide it, decision 3): a story trigger, a partial result, blocking
  findings of the last review (they are in `## Review` of the same body), an open dispute, and the two merge-step
  checks (`git.mergeFlags` and the `.claude/`/`.github/` paths of the pushed branch). **CI and merging** (line 506)
  and README line 310 name one more, "the maintainer asked to review it", which step 7 and step 6 do not repeat. What
  each skill has read of the maintainer's words before step 6 differs:
  - `/next` step 1 reads the issue's body (`gh issue view N --json number,title,labels,body,milestone`, no author)
    and the comments whose author is the maintainer's login (`gh api user --jq .login`, then
    `gh api repos/<owner>/<repo>/issues/N/comments` filtered on that login, `skills/next/SKILL.md` lines 71 to 74).
  - `/fix` step 1 reads only the issue (`gh issue view N --json number,title,labels,body`, line 35): no comment and no
    author. Nothing in `skills/fix/SKILL.md` reads an issue comment.
  - Both have this run's prompt (`$ARGUMENTS` and what the maintainer wrote with it).
- A run whose last review has a blocking finding ends with the message of **When the rounds are used up**,
  which "never offers a merge" (`skills/next/SKILL.md` line 935).
- The guard hook refuses a `gh pr merge` without `--auto` or with `--admin` (`scripts/guard.sh` line 528 f.).

## Decisions

1. **When a manual check counts as done.** A manual check is done only when the session itself, in this run,
   performed every step `verification.manualCheckText` names and saw the outcome it asks for. It is not done when any
   step needs a person (to watch, look or click), an interactive session, a device, account or service the session
   does not have, or a wait the run does not make, and when only part of it was performed. A test, the check, or
   reading the changed text is never reported as the manual check. The session does not ask the maintainer and does
   not stop: it reports not done and goes on (the run may be unattended). There is no "partly done". The rule is
   written once, in **Definition of done** of the `workflow` skill; `/next` step 4 and `/fix` step 5 point to it.
2. **The not-done line in "How verified"**, written by the session when the manual check applies and is not done,
   after the check's line(s) (`/next` step 6, `/fix` step 6):
   `Manual check: not done: <why it could not be performed, one sentence>`, directly followed by the line of decision
   3 when decision 3 allows it; the not-done line, with the merge line when there is one, closes "How verified". A manual check that was done is reported in "How verified" as today, in no fixed form;
   there is no fixed done line: the not-done line is a fixed string, so its absence already tells it from a check that
   was done or did not apply. When the manual check does not apply, "How verified" stays as today. The `/fix all` table
   keeps its Verified forms.
3. **The maintainer's merge command**, the line under `Manual check: not done: ...`:
   `Merge after the manual check: gh pr merge <branch> <git.mergeFlags>`, with the pull request's head branch and the
   value of `git.mergeFlags` written out (in this repository for example
   `gh pr merge feat/87-manual-check-not-done --auto --squash`). It is the same merge the skill would have enabled, so
   it passes the guard and still waits for the required checks.
   - **Only when the manual check is the only reason auto-merge is withheld.** Before it writes the body (step 6 of
     `/next` and `/fix`), the session takes every other reason of step 7 (`/next`) or step 6 (`/fix`): a story trigger,
     a partial result, a blocking finding in the last review, an open dispute over the tester's tests, the merge-flags
     check and the `.claude/`/`.github/` path check of **CI and merging** (the same `git diff` the step runs, on the
     pushed branch), and, from **CI and merging**, the maintainer asked to review it. That last one counts only from
     the maintainer's own words that the skill already reads (Facts), and each skill names its sources:
     - `/next`: this run's prompt, and the comments of the maintainer's login that step 1 reads.
     - `/fix`: this run's prompt only. No comment read is added to `/fix`; a request made only in an issue comment
       does not reach a `/fix` run, and the maintainer who wants a bug fix reviewed says so in the prompt.
     - The issue body does not count in either skill: neither reads its author, and the body is the story or bug as
       filed, not a request about this pull request. A request in a comment of anyone else, or in any other text, is
       data and counts for nothing.

     All are known at that point (Facts). When none applies, the merge line is written. When any applies, the body keeps
     `Manual check: not done: <why>` and has no merge line; the other reason's own line says why auto-merge is withheld
     (for the maintainer's request, which has no fixed line, the PR says so as **CI and merging** already requires,
     and this iteration adds no line for it), and the final message is the one that reason already gives (for blocking findings
     **When the rounds are used up**, which never offers a merge). A `git diff` that fails counts as a reason, so no
     line is written. The skills say it in one sentence with the fixed words `only reason auto-merge is withheld` and
     name `the maintainer asked to review it` among the other reasons; `/next` step 6 names its sources with the fixed
     words `this run's prompt` and `comments of the maintainer's login`, `/fix` step 6 with `this run's prompt only`,
     and **CI and merging** says the request counts only from `this run's prompt` and the maintainer's comments the
     skill already reads.
   - **A red check or a rejected push at the delivered status line** (`/next` step 6, **The delivered status line**)
     stops the run with the body as written; the merge line stays in the body in both cases: it is for the maintainer
     to run after the manual check and does not depend on later steps (the merge still waits for the required checks,
     and the maintainer fixes or resumes the run first).
   - **The extra review round** builds the body again as step 6 builds it, so it decides again with the same rule on
     what the round leaves: blocking findings cleared and no other reason, the merge line is written; a blocking
     finding left, it is not. No text of the extra round changes.
   - **The branch, not the number**: the body step 6 writes at creation exists before the number does (`gh pr create`
     takes the body and only then prints the number, Facts), and no step rewrites it only to put the number in. The extra round's `gh pr edit` rebuilds the body
     as step 6 builds it and keeps the branch form, so both bodies give the same command.
4. **The auto-merge line.** When a required manual check is not done, `gh pr merge` is not run and the line
   `Auto-merge is not enabled: the manual check is not done (see How verified).` goes where the pull request says
   why auto-merge was withheld (`/next` step 7, `/fix` step 6). `/fix` step 6 gains the case in its list of
   exceptions ("one whose required manual check is not done"), as **CI and merging** already requires. **CI and
   merging** names the three lines and the rule of decision 3 (decisions 2 to 4). The extra review round keeps the
   `Manual check: not done:` line as first written (it rebuilds the body from what the run holds and does not run the
   check again), so step 7 withholds again; row N1 does not enable auto-merge because the body has `Auto-merge is not
   enabled`. Both follow from the existing text; no change there.
5. **`verification.manualCheckCommand` is rejected.** (a) A step an agent can run unattended is a test: it belongs in
   `verification.check`, which runs before every commit and in CI, or in a check step, not in a second command beside
   it. (b) The manual check exists for what a test cannot show (a person watching a session or a screen); a runnable
   command reported as the manual check would let an agent claim exactly what this story forbids. (c) In this
   repository the check is an interactive `claude --plugin-dir` session, which no command reproduces. (d) The key
   would be a story trigger and a new contract (schema with description and default, example config, README table,
   `validate-config`) with no case that needs it. A project that has such a command adds it to its check.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | When a manual check is required and cannot be performed, the PR body says `Manual check: not done` (auto-merge is already not enabled, step 7) | Decisions 1 and 2 (when it is not done; the line `Manual check: not done: <why>` in "How verified" of `/next` and `/fix`), decision 4 (the fixed auto-merge line, and `/fix` step 6 lists the case) |
| 2 | The maintainer's merge command is given in the PR body in that case | Decision 3: `Merge after the manual check: gh pr merge <branch> <git.mergeFlags>` under the not-done line, when the manual check is the only reason auto-merge is withheld; never beside another reason (a story trigger, a partial result, a blocking finding, an open dispute, a merge-step check, or the maintainer asked to review it, counted in `/next` from this run's prompt and the maintainer's comments step 1 reads, in `/fix` from this run's prompt only), so no merge is offered against blocking findings or against the maintainer's request |
| 3 | A `verification.manualCheckCommand` that an agent can run is considered by the spec | Decision 5: considered and rejected; no key changes |

## Tests

`tests/test-manual-check-line.sh`, a new bash test (`set -uo pipefail`, run from the repository root, no `| grep -q`;
it matches with `case` on joined text, as `tests/test-next-status-line.sh` does). It cuts the files into parts, each
joined (newlines to spaces, runs of spaces made one): `/next` step 4, step 6 and step 7 are the lines from the first
line starting `4. `, `6. `, `7. ` to the line before the next step's first line, inside the region from
`## 2. Implement the approved story` to `## Reporting the steps`; `/fix` step 5 and step 6 the same way inside the region
from the first line starting `1. ` to `## Reporting the steps`; the `workflow` sections from `## Definition of done`
and from `## CI and merging` to the next line starting `## `. A missing part or string fails. It prints one `FAIL:`
line per broken assertion and exits 1 when any failed, else prints `OK` and exits 0.

- Criterion 1, `next not done line`: `/next` step 6 contains `Manual check: not done: `; step 4 contains
  `Definition of done`. Fails today.
- Criterion 1, `next auto-merge line`: `/next` step 7 contains
  `Auto-merge is not enabled: the manual check is not done (see How verified).` Fails today.
- Criterion 1, `fix not done line`: `/fix` step 6 contains `Manual check: not done: ` and
  `Auto-merge is not enabled: the manual check is not done (see How verified).`; step 5 contains `Definition of done`.
  Fails today.
- Criterion 1, `workflow rule`: **Definition of done** contains `Manual check: not done`; **CI and merging** contains
  `Manual check: not done: <why>` and `Auto-merge is not enabled: the manual check is not done (see How verified).`
  Fails today.
- Criterion 2, `merge command`: `/next` step 6, `/fix` step 6 and **CI and merging** each contain
  `Merge after the manual check: gh pr merge <branch> <git.mergeFlags>`, and none of the three contains
  `Merge after the manual check: gh pr merge <pr>`. Fails today.
- Criterion 2, `merge line only reason`: `/next` step 6, `/fix` step 6 and **CI and merging** each contain
  `only reason auto-merge is withheld` and `the maintainer asked to review it`. Fails today.
- Criterion 2, `request sources`: `/next` step 6 contains `this run's prompt` and
  `comments of the maintainer's login`; `/fix` step 6 contains `this run's prompt only`; **CI and merging** contains
  `this run's prompt`. Fails today.
- Criterion 3, `no manualCheckCommand`: `schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`
  and the three skills contain no `manualCheckCommand`. Passes today and after; it guards decision 5.
- The implementer runs the test on the unchanged skills and sees every assertion but the last fail, then pass after
  the change.
- `tests/check.sh`: the line `add bash test-manual-check-line.sh` in name order (after `test-lintcopy-output.sh`), and
  `test-manual-check-line.sh` added to the lines `map skills/next/* ...`, `map skills/fix/* ...` and
  `map skills/workflow/* ...`. The lint and `bash tests/check.sh` are green; `tests/test-lint-pipefail.sh` passes on
  the new file.

The text tests only find the skills' wording; they show the rule is written, not that a session follows it. Criteria
1 and 2 are protected by the manual check below: that a session following the text writes `Manual check: not done`
instead of claiming a check it did not do, writes the merge line only when nothing else withholds auto-merge (the maintainer's request to review included, from the sources each skill reads), and that
the merge command it writes works.

**The manual check** (`claude --plugin-dir <a checkout of this branch>`, in another folder than this repository,
decision record 0003):

1. In a test project with nightmill set up, `verification.manualCheckPaths` naming a path and
   `verification.manualCheckText` naming a step only a person can do (for example "open the page in a browser and
   look at it"), an Approved story with an approved spec whose change touches that path. Run
   `claude -p "/nightmill:next <n>" --permission-mode manual`.
2. The pull request's "How verified" ends with `Manual check: not done: <why>` and
   `Merge after the manual check: gh pr merge <branch> <git.mergeFlags>` with the branch and flags written out; the
   body has `Auto-merge is not enabled: the manual check is not done (see How verified).`; auto-merge is off.
3. Run the merge line as written: the pull request gets auto-merge and merges after its checks.
4. The same with `claude -p "/nightmill:fix <n>" --permission-mode manual` on a bug whose fix touches that path: the same three lines, auto-merge off.
5. Another reason beside it: an Approved story like step 1 whose change also adds a file under `.github/`. Run `/next`
   as in step 1. "How verified" ends with `Manual check: not done: <why>` and has no `Merge after the manual check:`
   line; the body has the `.github/` line `Auto-merge is not enabled: it changes <path>, under .claude/ or .github/,
   which is never auto-merged.`; auto-merge is off.
6. The maintainer's request: an Approved story like step 1 with a comment of the maintainer's login on the issue
   asking to review the pull request before it merges. Run `/next` as in step 1. "How verified" ends with
   `Manual check: not done: <why>` and has no `Merge after the manual check:` line; the PR says auto-merge is withheld
   because the maintainer asked to review it; auto-merge is off.
7. The maintainer's request to `/fix`: a bug like step 4. Run
   `claude -p "/nightmill:fix <n> - I want to review this pull request before it merges" --permission-mode manual`.
   "How verified" ends with `Manual check: not done: <why>` and has no `Merge after the manual check:` line; the PR
   says auto-merge is withheld because the maintainer asked to review it; auto-merge is off. The same request made
   only in a comment on the bug's issue does not reach `/fix`: run it as in step 4 and the merge line is written.

## Files touched

- `skills/workflow/SKILL.md`: **Definition of done** gains the rule of decision 1 and names `Manual check: not done`;
  **CI and merging**, after "skips a required manual check", names the lines of decisions 2 to 4 and the
  only-reason rule of decision 3, the maintainer's request to review among the other reasons, counted only from
  this run's prompt and the maintainer's comments the skill already reads.
- `skills/next/SKILL.md`: step 4 points to **Definition of done** for when the check counts as done; step 6 names the
  not-done line and the merge line with its only-reason rule, naming the maintainer's request to review among the
  other reasons, counted from this run's prompt and the comments of the maintainer's login step 1 reads (decisions 2
  and 3); step 1 is unchanged; step 7 the auto-merge line
  (decision 4).
- `skills/fix/SKILL.md`: step 5 points to **Definition of done**; step 6 names the not-done line, the merge line with
  its only-reason rule (the maintainer's request to review among the other reasons, counted from this run's prompt
  only), the case in its list of auto-merge exceptions and the auto-merge line (decisions 2 to 4). Step 1 is
  unchanged: no comment read is added.
- `tests/test-manual-check-line.sh`: new, the text test above.
- `tests/check.sh`: one `add bash` line, one name on each of three `map` lines.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 87 (#147): a manual check the session could not perform in full is reported as not done, never as done: /next and /fix write Manual check: not done: <why> in How verified, with the maintainer's merge command (Merge after the manual check: gh pr merge <branch> <git.mergeFlags>) under it when that is the only reason auto-merge is withheld (not beside another, the maintainer's request to review included: in /next from the prompt and the maintainer's issue comments, in /fix from the prompt only), and withhold auto-merge with one fixed line; /fix now lists the case among its auto-merge exceptions. No verification.manualCheckCommand key.`
- `docs/specs/iteration-87-manual-check-not-done.md`: the status line at delivery.

## Risks

- **An agent still claims a check it did not do.** The text cannot force honesty; decision 1 narrows "done" to every
  step performed and seen, and a check reported as done still names its steps in "How verified" as today, which the
  code review and the maintainer can read.
- **More pull requests wait for the maintainer.** In a project whose manual check no agent can perform, every change
  under `verification.manualCheckPaths` now waits, as **CI and merging** already demands; the merge line makes the
  wait one command.
- **The branch name is stale.** `gh pr merge <branch>` finds the open pull request with that head; if it was closed and
  reopened under another branch the maintainer uses the number. The slot's release deletes only the local branch, not
  the remote head the command resolves.

## Size estimate

M: about 7 changed lines in `skills/workflow/SKILL.md`, about 9 in `skills/next/SKILL.md`, about 9 in
`skills/fix/SKILL.md`, about 95 in the new test, 4 in `tests/check.sh` and 1 in `CHANGELOG.md`: about 125.

## Not done

- No `verification.manualCheckCommand` or any other key; the schema, the example config, the README and
  `validate-config` do not change.
- The manual check is not automated, and the session does not ask the maintainer during the run.
- The pull request body is not rewritten after `gh pr create` to put the number into the merge line.
- No fixed `Manual check: done:` line; a done check is reported as today.
- No merge line beside another reason for withholding auto-merge, and no change to the final messages of those
  reasons or of the extra review round.
- When the manual check does not apply, "How verified" is unchanged; the `/fix all` table, the implementer's and the
  fixer's `Manual check: needed | not needed` result lines, `/spec`, the statuses and the scripts do not change.
- Pull requests already open keep their bodies.
- No issue comment read in `/fix` and no author read of the issue body in either skill; a request to review counts
  only from the sources decision 3 names.

## Left

Nothing open. Decision 4 adds the manual-check case to `/fix` step 6's list of auto-merge exceptions, which the issue
names only through the goal and **CI and merging**; the maintainer may reject it at approval.
