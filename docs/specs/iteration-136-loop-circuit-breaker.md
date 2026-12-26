# Iteration 136: the driver stops after repeated runs without progress, and its start reconciles what an earlier run left

Status: delivered in iteration 136 (PR #686)

Story #168, epic #163. The loop is the unattended driver, `scripts/drive.sh` (iterations 52 and 53). It gets a circuit
breaker: after `unattended.maxRunsWithoutProgress` (new key, default 3) headless runs in a row that made no commit and
changed no board status, the driver stops and says so. Before its first headless run it frees the slots of merged pull
requests and labels stuck items `blocked` with a comment. Its summary counts the runs that crashed. The files that
change are `scripts/drive.sh`, `schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`,
`tests/smoke-drive.sh`, `tests/smoke-drive-stuck.sh` (new), `tests/test-drive-docs.sh`, `tests/test-gh-timeout.sh`,
`tests/check.sh`, `tests/smoke-check.sh`, `tests/test-gitbash-part-times.sh`, `tests/test-ci-parts.sh`,
`.github/workflows/ci.yml` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: a new, renamed or removed config key.

- *A change to the status flow or who sets a status*: no. The driver still sets no status. `blocked` is a label.
- *A new, renamed or removed config key*: yes, one new key, `unattended.maxRunsWithoutProgress` (decision 1). Nothing is
  renamed or removed. The previous version ignores it, and its `validate-config` warns about an unknown key (an error
  only with `--strict`), so the config stays readable.
- *A change to the slot marker format*: no. The driver only reads `slot.sh --status --porcelain`.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. The issue's area is `skills`, but the loop is a script.

The issue ticks "Both shells". Decision record 0004 replaced that invariant with bash only, so there is no PowerShell
file and no PowerShell smoke step. The new smoke test runs in bash on Linux and macOS and in Git Bash on Windows.

## Facts this rests on

Read on this branch at c73a5d8 on 2026-12-26. The finding holds for runs that change nothing.

- `drive.sh` tries each item at most once per driver run. `limits.issuesPerRun` counts only items whose status changed,
  so headless runs that change nothing are bounded only by the number of items and by `unattended.maxMinutes`.
- A headless run whose `claude` exits non-zero already ends the driver run (iteration 52, decision 3 step 5), except
  when its turn or budget limit ended it (iteration 53, decision 8). Output that is not one JSON result, with exit 0, is
  recorded as `no-result` and the loop goes on.
- `slot.sh --reap` frees the slots of merged pull requests. The driver calls it only right before a headless run
  (`slot_room`), so not when there is nothing to pick.
- A driver that was killed leaves its lock. The next start prints `drive: removed a stale lock of pid <p>`, and the
  summary does not mention it.
- `/next` and `/fix` assign the issue to their login before they set In progress (iteration 92). A busy line of
  `slot.sh --status --porcelain` has the agent state in field 6, the step in field 9 and the issue in field 11.
- A story in several pull requests stays In progress between its parts, without a slot (decision record 0005).
- A prototype of the breaker with the default 3, run against `tests/smoke-drive.sh` in a scratch copy, changed the
  result of one case, `tried once`. That file took 2 min 35 s here, close to the step budget of 180 s.
- Section 13 of `tests/test-gh-timeout.sh` runs the driver on a board with three pickable items and a `claude` that ends
  every run on its turn limit without a status change. Three of its four cases require exit 0, which the default 3 would
  turn into 1.
- The packed Git Bash part (every step not marked `alone`) adds up to 67 min 2 s of the 72 minutes that
  `tests/test-gitbash-part-times.sh` allows. The new step, at about 13 minutes there, does not fit in it.

## Decisions

A *run* below is one headless `claude -p` that the driver starts, which `drive.sh` also calls a step. A *driver run* is
one start of `drive.sh`.

1. **The key.** `unattended.maxRunsWithoutProgress`, a whole number from 1 to 100, default 3. The driver reads it with
   the function that reads `unattended.maxMinutes`, so another value stops it before anything else with
   `drive: unattended.maxRunsWithoutProgress must be a whole number from 1 to 100, got <value>` and exit 2. It sits
   beside `maxMinutes` because only the driver reads it. Three lets two unrelated stories stop without ending the
   night. There is no off switch, as for the other limits; 100 is one in practice.

2. **Progress.** A run made progress when at least one of these holds:
   - *A status change*: the board read after the run shows an item of the run at another status than before it (the
     comparison that `started` uses today).
   - *A commit*: a commit is reachable from a local branch after the run that was reachable from no local or
     remote-tracking branch before it and is not in `origin/<git.baseBranch>` after it. Slots are worktrees of the main
     checkout, so their branches are seen there. A new branch without a commit of its own is not a commit, and neither
     is someone else's merge that the run fetched. The commands, in the main checkout, are
     `git for-each-ref --format='^%(objectname)' refs/heads refs/remotes` into `refs-<k>.txt` of the run files before
     the run, and `git rev-list --count --branches ^refs/remotes/origin/<base> --stdin` with that file after it.

3. **The count.** The driver counts runs without progress in a row, from 0 at the start of each driver run. Progress
   sets the count to 0; a run without progress adds 1. When the board read or a git command fails and the other sign
   does not show progress, the run is not judged and the count stays as it is. An item skipped before its run (a paused
   epic, a spent budget) is no run.

4. **The stop.** After each run, once its ledger lines and any limit breach are written, a count that has reached the key
   ends the driver run, also when nothing would be left to pick. The reason, printed as `drive: ended: <reason>` and
   shown in the summary's first line, is
   `<k> runs in a row made no commit and changed no board status (unattended.maxRunsWithoutProgress)`.
   The exit code is 1, so that a scheduled workflow run shows red. The existing stops of the same run come first: a
   refused session model, then a non-zero exit. The breaker labels nothing and comments on no item.

5. **When the leftovers are reconciled.** Once per driver run, in the first round, after the checks before a step (kill
   switch, time limit, pause, limits, clean main checkout) and the board read, and before the pick. A paused or stopped
   project is therefore not touched, and a start with nothing to pick still cleans up. Nothing here ends the run or
   changes its exit code.

6. **Slots of merged pull requests.** With `worktrees`, the driver runs `slot.sh --reap`, prints each
   `Slot <n> is free ...` line with the prefix `drive: ` and counts them. A failure is the note it is today. The reap
   before each run stays.

7. **A stuck item** is an issue on the board just read for which all of these hold:
   1. It is at In progress, is not an epic and has no label `blocked`.
   2. Nobody works on it. When busy slots name it (field 11), each of them has the agent state `stalled` or the step
      `take-died`. When none names it, no busy slot is without an issue, and the issue was last updated at least
      `worktrees.stalledAfterMinutes` (default 30) minutes ago.
   3. No open or merged pull request belongs to it: one that closes it or has `(#<n>)` in its title, not counting a
      branch that starts with `git.specPrefix`.
   4. Its only assignee is the login the driver runs as.
   5. Its epic does not have the label `paused`. An epic pause leaves no label and no comment (iteration 53, decisions 5
      and 8), so such an item is left as it is.

   Rule 3 keeps out work that waits for its checks and a story between two parts. Rule 4 keeps out what another person
   does by hand. Spec and Review are not judged: the driver starts no `/spec`, and an item at Review has a pull request
   that waits for its checks or the maintainer.

   The reads come after rule 1 and only when it leaves a candidate: `slot.sh --status --porcelain` (with `worktrees`),
   `gh pr list --state all --limit 100 --json number,state,title,headRefName,closingIssuesReferences`,
   `gh api user -q .login` (the read a breach uses, once per driver run) and, for each item that passes rules 2 (its
   slot part) and 3, `gh issue view <n> --json assignees,updatedAt`. When one of the first three fails, no item is
   judged. When the view of an item fails, that item is not judged. Each failure is a note on standard error.

   Rule 5 is read last, only for an item that passes the other four, with the driver's own `gate --issue <n>`. Exit 4
   means the epic is paused: no label, no comment. Exit 0 and exit 3 (a limit is breached; the gate checks the pause
   first) mean it is not. With any other exit the item is not judged, and the gate's reason is the note on standard
   error.

8. **What a stuck item gets.** First `gh issue edit <n> --add-label blocked`. When that fails, the driver prints the
   existing line `The label blocked could not be added: ...` and posts no comment, so the next start tries again
   without repeating a comment. Then one comment:

   ```
   Left by an earlier run: this issue is at <status> with no pull request, and <where>. Labelled blocked; the board status and the work are left as they are for the maintainer.
   ```

   `<where>` is `slot <s> (branch <b>) has had no report for <m> minutes or more` for a stalled slot (`<m>` is
   `worktrees.stalledAfterMinutes`), `the take of slot <s> (branch <b>) died` for a dead take, and `no slot works on it`
   otherwise. With several slots the lowest is named. A failed comment is a note on standard error, and the label
   stays. The driver prints `drive: #<n>: left by an earlier run. Labelled blocked.`. It sets no status, frees no slot
   without a merged pull request, and starts no run on the item. An item that has the label is never commented on again
   (rule 1). This adds one comment to the GitHub writes that iteration 53, decision 8, allows the driver.

9. **A crashed run** is a run whose `run` line in the ledger ends with `exit <code>` or `no-result` (field 7). A run
   ended by its turn or budget limit, or by a signal to the driver, did not crash. A crash changes nothing in the loop:
   a non-zero exit still ends the driver run, and `no-result` still goes on and counts for decision 3.

10. **The summary** gets up to three lines:
    - After the `Cost:` line and the `Session:` line, when at least one run was made: `Crashed runs: none.` or
      `Crashed runs: <c> of <n> (<k>. <prompt>: <ended>[; ...]).`, for example
      `Crashed runs: 1 of 2 (2. /nightmill:next 21: exit 3).`
    - Before the `Processes:` line, when the start removed a stale lock:
      `Crashed driver runs: 1 (started <stamp>, pid <p>); it posted no end summary.` An unreadable value is `?`.
    - Before the `Processes:` line, when decision 5 was reached:
      `Leftovers at the start: slots freed <s>; items labelled blocked <i>.`, each number above 0 followed by its list,
      ` (<slot>: <branch>, ...)` and ` (#<n>, ...)`. When not every item could be judged,
      ` Not checked: <what>.` follows, `<what>` being `the slots`, `the pull requests`, `the login` or `#<n>, ...`.
      The text of the failure stays on standard error, because the comment names no local path.

    The last two are also in the summary of a run that could not start, since stuck items are a usual cause of
    `no free slot`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The driver stops after a configured number of consecutive runs with no commit and no status change | Decisions 1 to 4 |
| 2 | At the start of a run, leftovers are reconciled (slots of merged PRs freed, a stuck item labelled `blocked` with a comment) | Decisions 5 to 8, 10 |
| 3 | A crashed run is counted and reported in the summary | Decisions 9, 10 |

## Tests

The new cases are in `tests/smoke-drive-stuck.sh`, a step of its own, because `tests/smoke-drive.sh` is close to the
step budget. It loads the fakes and helpers from `tests/smoke-drive.sh`, as `tests/test-drive-leftover.sh` does. The
fakes there gain: a `commit:<branch>` action of the fake `claude` (one commit on that branch, made without switching the
main checkout), a `branch:<branch>` action (a branch at `main`), and optional fields of a pull request row for the head
commit, the head branch and the title. Every case ends with `audit`: no `gh` call but the driver's own, the only
`issue edit` is the label `blocked`, and no lock is left.

- Criterion 1, in `tests/smoke-drive-stuck.sh`:
  - `breaker`: 1 bug and 3 stories, runs that change nothing, no key: 3 `claude` calls, exit 1, the reason of decision 4
    with `3` in the output and the comment.
  - `breaker number`: the key at 2: 2 calls, and the reason says `2`.
  - `status resets`: the key at 2, the second run changes a status, the others do not: 4 calls.
  - `commit resets`: the same with `commit:feat/x` in the second run: 4 calls.
  - `branch is no commit`: the same with `branch:feat/x`: 2 calls.
  - `limit counts`: the key at 1, a `/next` run that ends with `error_max_turns` and changes nothing: the item gets its
    breach, then the breaker ends the run.
- Criterion 1, in `tests/smoke-drive.sh`: `bad limit` also covers `maxRunsWithoutProgress` 0, 101 and `"3"` (exit 2, the
  line of decision 1, no `gh` call). `tried once` sets the key to 10 and otherwise stays as it is.
- Criterion 1, in `tests/test-drive-docs.sh`: the schema's key is an integer with minimum 1, maximum 100 and default 3,
  the example has it at 3, and the README names `unattended.maxRunsWithoutProgress` with the schema's default.
- Criterion 1, in `tests/test-gh-timeout.sh`: the config of section 13 sets the key to 10, so its three runs do not trip
  the breaker. Its cases and the exit codes they require stay as they are.
- Criterion 2, in `tests/smoke-drive-stuck.sh`; except in `could not start`, nothing is Ready or Approved, so there is
  no `claude` call:
  - `slot freed`: a real slot whose branch tip is the head commit of a merged pull request: the slot is free afterwards
    and the summary has `slots freed 1 (1: <branch>)`.
  - `stuck, stalled slot`: an item at In progress assigned to `agent`, its slot with an old report: one `issue edit`, one
    comment with the text of decision 8, the summary has `items labelled blocked 1 (#<n>)`, the slot stays busy.
  - `stuck, no slot`: the same without a slot and with an old `updatedAt`: `no slot works on it`.
  - `not stuck`, one item each, no edit and no comment: a running slot; `updatedAt` a minute ago; the label `blocked`; an
    open pull request; a merged pull request titled `(#<n>)`; another assignee; a busy slot that names no issue; an
    item at Review; an item whose epic has the label `paused` (`EPIC_FOR` with `tests/fixtures/gate/epic-paused.json`,
    otherwise the item of `stuck, no slot`). A merged pull request on a `spec/` branch does not save an item.
  - `label fails`: `issue edit` fails: the existing line, no comment, exit 0.
  - `not checked`: `gh pr list` fails: no edit, `Not checked: the pull requests.` in the summary, exit 0.
  - `paused`: `limits.paused` true and a stuck item: no edit and no comment.
  - `could not start`: one slot, stalled on a stuck item, and an Approved story: `no free slot`, exit 1, and the start
    summary has the `Leftovers at the start:` line.
- The twelfth Git Bash part, in `tests/smoke-check.sh`: on the real step list `--only @gitbash-13` exits 2
  with `check: no Git Bash part 13 (the step list makes 12)`.
- Criterion 3, in `tests/smoke-drive-stuck.sh`:
  - `crash, exit`: the second run exits 3: `Crashed runs: 1 of 2 (2. /nightmill:next 21: exit 3).`
  - `crash, no result`: the first of 3 runs prints no JSON: `Crashed runs: 1 of 3 (1. /nightmill:fix all: no-result).`,
    exit 0.
  - `no crash`: a run ended by `error_max_turns` with exit 1: `Crashed runs: none.`
  - `crashed driver`: a stale lock: the line `Crashed driver runs: 1 (...)` with its stamp and pid.

`bash tests/check.sh` is green. The pull request states the time of the new step, as iteration 74 asks. Only a real
night shows whether 3 and the 30 minutes are good defaults.

## Files touched

- `scripts/drive.sh`: decisions 1 to 10; the header comment names the new calls, the key, exit code 1 for the breaker
  and this spec.
- `schema/nightmill.schema.json`: `unattended.maxRunsWithoutProgress`, on one line, with what decisions 1 and 2 say.
- `templates/nightmill.example.json`: `"maxRunsWithoutProgress": 3` after `maxMinutes`.
- `README.md`: the `unattended` row of the configuration table and the `scripts/drive.sh` row of the plugin table; under
  "The driver" the reconciliation, the new reason to end and the exit code; under "Limits and the kill switch" one
  bullet for the breaker and one for the leftovers; under "The summary" the new lines; the new smoke test in the list
  under "Developing nightmill".
- `tests/smoke-drive.sh`: the fakes, `bad limit` and `tried once`.
- `tests/smoke-drive-stuck.sh` (new, `100755`): the cases above.
- `tests/test-drive-docs.sh`: the key.
- `tests/test-gh-timeout.sh`: `"maxRunsWithoutProgress": 10` in the `unattended` object of section 13's config.
- `tests/check.sh`: `add bash smoke-drive-stuck.sh alone` directly before `smoke-drive.sh` (the name order the lint
  checks), and the step in the map lines of `scripts/drive.*`, `scripts/slot.*`, `tests/fixtures/drive/*` and, new,
  `tests/smoke-drive.sh`. The mark gives the step a Git Bash part of its own (iteration 66, decision 5).
- `.github/workflows/ci.yml`: the job `smoke-gitbash-part` gets a twelfth part: its name ends with `of 12` and its matrix
  is `part: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]`.
- `tests/smoke-check.sh`: the case on the real step list asks for `@gitbash-13` instead of `@gitbash-12` and expects
  `the step list makes 12` instead of 11, in the call, both failure texts and the comment above it (`twelve parts`).
- `tests/test-ci-parts.sh`: `smoke-drive-stuck.sh` in `gitbash_alone` before `smoke-drive.sh`, and in the comment above
  it; the cases that hold the number of parts go up by one: `gbeight` (12 to 13 in the workflow, the step list makes 12),
  `gbnewalone` (`makes 13`) and `gbunalone` (`makes 11`).
- `tests/test-gitbash-part-times.sh`: a weight for the new step, estimated from `smoke-drive.sh` (42 min 38 s there) by
  the ratio of the two times on the implementer's machine.
- `CHANGELOG.md`, under `Unreleased`: "- Iteration 136 (#168): the driver stops, with exit code 1, after
  unattended.maxRunsWithoutProgress (new key, default 3, 1 to 100) headless runs in a row that made no commit and changed
  no board status. Before its first headless run it frees the slots of merged pull requests and labels each stuck item
  (at In progress, assigned to its login, no pull request, no slot at work on it, its epic not paused) blocked with one
  comment; it sets no status. The summary counts the crashed runs, names a driver run that died without a summary, and
  lists what was reconciled. The previous version ignores the key."

## Risks

- **A run that fails after it set In progress counts as progress**, because the criterion says "no status change". A
  loop in which every story is claimed and then fails is bounded by `limits.issuesPerRun` (10) and the cost limits, not
  by the breaker.
- **A commit of an interactive session** during a run counts as progress of that run. The error is towards going on.
- **A false stuck item.** An interactive session under the same login that waits more than 30 minutes for an answer looks
  stalled and gets the label and one comment. The label stops no run, no status or file changes, and the maintainer
  removes the label. If the item is still stuck at the next start, it is labelled again.
- **Only the newest 100 pull requests are read.** A story whose merged part is older than those is labelled wrongly.
- **A night that used to end with exit 0** can now end with 1. The README's exit codes and the changelog say so.
- **The check gets a longer step** while it is over its budget (10 min 48 s against 6 min). The step runs in parallel.
  The weekly, manual and release runs of CI use one more Windows runner.
- `schema/nightmill.schema.json` is a hot file: no other schema change runs beside this one.

## Size estimate

L: about 535 lines: 150 in `scripts/drive.sh`, 260 in `tests/smoke-drive-stuck.sh`, 30 in `tests/smoke-drive.sh`, 45 in
`README.md`, 12 in `tests/test-drive-docs.sh`, 25 in the check, `tests/smoke-check.sh`, the
times, the CI parts and `tests/test-gh-timeout.sh`, 2 in the schema and the example, 8 in `CHANGELOG.md`.

## Not done

- No breaker in `/fix all`, `/next` or `/loop`: the criterion names the driver.
- No count across driver runs. Each start begins at 0.
- No restart of a crashed run, and no change to which exits end the driver run.
- No stuck item is moved to another status, continued or released from its slot. `/next <N>`, `slot.sh --abandon` and
  the board stay with the maintainer, and nothing removes `blocked`.
- Items at Spec and Review are not judged. Leftover processes stay with `scripts/strays.sh`.
- `/nightmill:status`, the dashboard, `scripts/history.sh` and the ledger format do not change.

## Left

- **"Consecutive runs"** is read as headless runs within one driver run. A schedule that starts the driver every night
  and fails once each night never trips the breaker. Counting across starts needs a stored count and a way to reset
  it; the maintainer says so before approving if that is wanted.
- **"No status change"** is taken literally (first risk). To count a claimed story that then fails as no progress, the
  maintainer would change the criterion.
- **A non-zero exit still ends the driver run at once** (iteration 52), so at most one such crash is counted per driver
  run. To count crashes and go on, that decision would have to change.
