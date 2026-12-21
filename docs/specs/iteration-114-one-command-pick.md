# Iteration 114: one command, scripts/pick.sh, picks and claims the issue and prints it as data

Status: delivered in iteration 114 (PR #593)

Story #541 of epic #533 (reducing the tokens spent), after #540 (iteration 113, `scripts/step.sh`). Today the session
picks and claims its issue from prose: rules 1 to 3 and 5 of "Picking an issue" (`skills/workflow/picking.md`, the
claim of iteration 92), the listing command with its key escaping written out again in `/spec`, `/next` and `/fix`, the
refusal lines of a named issue in each skill, and the five `gh` calls of the claim. The driver has its own copy of the
pick in awk (`scripts/drive.sh`). A new script, `scripts/pick.sh`, does both: in its pick mode it lists the board once,
applies the rules of today, prints the picking line, a tie, or one line saying why there is none, and right after the
picking line runs the gate's point 2 (decisions 1 to 6); when the check is over its budget the skill passes
`--no-gate` and runs point 2 itself after the `Budget` dialog and the picking line, so the order of today holds
(decisions 5 and 10); in its claim mode it runs steps 1 to 4 of **The claim** and takes the assignment
back when the read-back shows another run (decision 8). Every value it prints from the board or the issue has its
control characters removed (decision 7). The skills call it and keep the judgment (the `Tie` and `Budget` dialogs,
the resume, the approval check, the claim comment); the driver picks with it from the board it has read (decisions 9
and 10). Files that change: `scripts/pick.sh` (new), `scripts/drive.sh`, `tests/smoke-pick.sh` (new),
`tests/fixtures/pick/` (new), `tests/test-pick-calls.sh` (new), `skills/workflow/picking.md`,
`skills/workflow/SKILL.md`, `skills/spec/SKILL.md`, `skills/spec/resume.md`, `skills/next/SKILL.md`,
`skills/fix/SKILL.md`, `skills/fix/batch.md`, `skills/init/SKILL.md`, `tests/smoke-drive.sh`,
`tests/fixtures/drive/board-order.tsv` (new), `tests/smoke-flow.sh`, `tests/fixtures/flow/pass.txt`,
`tests/fixtures/flow/expected-gh.txt`, `tests/test-claim.sh`, `tests/test-board-listing.sh`, `tests/check.sh`,
`tests/lint.sh`, `tests/test-script-help.sh`, `tests/test-rebase-conflict.sh`, `tests/test-checkpoints.sh`,
`README.md`, `.claude/CLAUDE.md` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. `scripts/pick.sh` sets no status at all: the pick
  only reads, the claim edits only the issue's assignees, as rule 5 does today. Which issue is picked does not change
  (decision 2). No decision record changes or is needed.
- **No config key** is added, renamed or removed. The script reads keys that exist: `github.owner`, `github.repo`,
  `github.projectNumber`, `github.ghTimeoutSeconds`, `board.statusField`, `board.priorityField`, `board.priorities`,
  `board.statuses.*`, `labels.bug` and `labels.epic`, from the base branch's configuration (`lib/baseconfig.sh`).
- **The slot marker** is not touched: the script reads and writes no slot file.

**Invariants.** **Generic** holds: the script, the tests and the fixtures name no project; the test projects are
`acme`/`widgets` and the logins `agent` and `bob`. **Fixed flow** holds (above). **Bash only** holds: the script and
the new tests are bash (decision 12); no PowerShell file is added. **Config-driven** holds: every status, label,
field, priority and the project come from the configuration, with the defaults the driver uses today. **Compatible**
holds: no marker or key changes.

**The manual check applies.** `skills/spec`, `skills/next`, `skills/fix`, `skills/workflow` and `skills/init` change
(`verification.manualCheckPaths` holds `skills`); no file under `agents/` or `hooks/` changes. What to watch: the
session makes one pick call and one claim call and no `gh project item-list` or `gh issue edit --add-assignee` of its
own, asks the `Tie` dialog from the call's lines, and prints the picking line the call gave. Its steps are at the end
of Tests.

**Shells and smoke steps.** `scripts/pick.sh` gets its smoke steps in the new `tests/smoke-pick.sh` (the bench rule);
`tests/smoke-drive.sh` and `tests/smoke-flow.sh` run it too. They run in bash on Ubuntu in every pull request's CI, and
in bash 3.2 with the BSD tools on macOS and in Git Bash on Windows weekly and on a release pull request. The change can
break bash 3.2 or Git Bash, so before the merge the macOS and Git Bash jobs are run by hand
(`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit b936fb9 (main, after iteration 113); every finding still holds.

- **The driver's pick** (`scripts/drive.sh`, the loop): `read_board` runs `gh project item-list <p> --owner <o>
  --limit 200 --format json`, parses it with `lib/json.awk` and writes one row per item: number, `content.type`, the
  status (key `board.statusField` lower-cased), the priority (key `board.priorityField` lower-cased), the labels as
  `,a,b,` and `content.title` (else the item's `title`). The awk pick then skips an item whose type is not `Issue` or
  whose labels hold `labels.epic`; a Ready item with the label `labels.bug` is a Ready bug, an Approved item without it
  an Approved story; numbers in `tried.tsv` are left out (the bugs still count toward `X`). The rank of a priority is
  its first place in `board.priorities` (default `Critical`, `High`, `Medium`, `Low`); any other value, the empty one
  too, ranks last (999999). More than one story at the best rank is a tie, which ends the run with
  `a tie of priorities among the Approved stories #<a>, #<b> (<priority | no priority>); the maintainer sets one higher`,
  the numbers sorted ascending and `no priority` when the rank is the last one. Ready bugs go to `/nightmill:fix all`
  before any story. `X` counts every Ready bug and Approved story, tried or not: 0 gives `nothing Ready or Approved`,
  more `nothing new to pick: ...`. The driver sets no status and makes no claim; its own `gate --issue <pick>` (with
  `NIGHTMILL_RUN_STARTED` and `NIGHTMILL_ISSUES_LEFT` removed) handles the epic's pause (exit 4: not started, tried),
  a breach (3) and reads `gate: spent on #<n>: $<x>` for the step's budget.
- **The skills' pick** (`skills/spec/SKILL.md`, `skills/next/SKILL.md` step 1, `skills/fix/SKILL.md` step 1, picking
  rules 1 to 3): the same listing with a `--jq` filter of number, type, status, priority, labels and title, "not epics
  and not bugs" (with the bug label for `/fix`), the highest priority, the `Tie` dialog on a tie, the warning at 200
  items, and the lines `Nothing is Ready.` (with `Approved: #N ... Run /next to implement.`), the `/next` list of Ready
  stories with `Nothing is Approved. Run /spec N to write a spec.` or `Nothing is Approved or Ready.`, the refusal
  lines of a named issue (`/spec` and `/next` per status, `/fix` `#12 is at Backlog, not Ready; /fix only takes Ready
  bugs.`), and `Picking #N "<title>": <status>, <priority>, <reason>`. The listing has no state field, so "open" is not
  checked by any pick today. The epic and bug refusals are written "as today" without a fixed line. `/fix` prints no
  picking line. `/fix all` orders its waiting list by rank, then by number.
- **The claim** (rule 5): steps 1 to 4 are `gh api user --jq .login`, `gh issue view <n> --json assignees --jq
  '[.assignees[].login] | join(",")'`, `gh issue edit <n> --add-assignee @me`, the view again and `gh project
  item-list <p> --owner <o> --limit 200 --format json --jq '.items[] | select(.content.number == <n>) | .["<key>"]'`,
  and `gh issue edit <n> --remove-assignee @me` for the take-back, with their stop lines; step 5 (the claim comment)
  needs the slot and branch.
- **The gate's point 2** (`skills/workflow/parallel.md`): "once the issue is known ..., right after the picking line
  and before the first change, with `--issue <n>`".
- **The `Budget` dialog** (`skills/spec/SKILL.md` and `skills/next/SKILL.md`, "The time budget of the check"):
  `status.sh --budget` runs before the board is listed or a named issue is read; only while its line ends with
  `: OVER BUDGET`, for every story taken, "once the story is known and accepted by the rules below and before the
  `Picking` line", the dialog is asked (no question when the parent epic is `verification.budgetEpic`). `/fix` has no
  `Budget` dialog. So today the order is: budget line, pick, `Budget` dialog, picking line, the gate's point 2.
- **Scripts may pass `--jq`** to gh: the lint ("bash files do not use jq") strips `--jq ` before it looks, and
  `scripts/approval.sh` uses it.
- **Tests that pin today's text**: `tests/test-claim.sh` (the claim's commands and stop lines in `picking.md`),
  `tests/test-board-listing.sh` (the listing in `/spec`, `/next`, `/fix` and `/triage`), `tests/test-fix-pick.sh`
  (`Ready` and `labels.bug` in `/fix`), `tests/test-decision-dialogs.sh` (the `Tie` dialog in `picking.md` and its
  name in `/fix`), and `tests/fixtures/flow/pass.txt` (the claim's calls and every status read-back by fragments of
  `picking.md`). The run permissions are `28 + 25 × worktrees.slots` with eight scripts (iteration 113).

## Decisions

1. **The script and its flags.** `scripts/pick.sh`, bash, mode 100755, sourcing `lib/json.sh`, `lib/baseconfig.sh`
   and `lib/gh.sh`. Three forms:

   ```
   pick.sh --skill <spec|next|fix> [--issue <n>] [--no-gate]
   pick.sh --skill <spec|next|fix> [--all] [--from <file>] [--except <n>[,<n>...]] [--porcelain] [--no-gate]
   pick.sh --claim --issue <n> --expected <status>
   pick.sh -h | --help
   ```

   - The usage line is
     `usage: pick.sh --skill <spec|next|fix> [--issue <n> | [--all] [--from <file>] [--except <n>[,<n>...]] [--porcelain]] [--no-gate] | --claim --issue <n> --expected <status>`.
     `-h` or `--help` in any position prints it on standard output and exits 0, before git or gh runs.
   - `--skill` and `--claim` exclude each other; one is required. `--issue <n>`: `^[1-9][0-9]{0,8}$`. `--all` only with
     `--skill fix`. `--from <file>` (an item listing of `gh project item-list --format json` already read: no listing
     call), `--except` (`^[1-9][0-9]{0,8}(,[1-9][0-9]{0,8})*$`, numbers left out of the candidates) and `--porcelain`
     only without `--issue`. `--claim` needs `--issue` and `--expected`, and takes no other flag. `--expected <status>`:
     1 to 60 bytes, none of them a control character (decision 7), compared exactly.
   - Every flag at most once; a flag without its value, an unknown word or a broken rule above is a usage error: the
     usage line on standard error, nothing on standard output, exit 2, nothing runs.
   - `--no-gate` leaves out the gate's run of decision 5; `--all` never runs it. It is passed by `/spec` and `/next`
     when the check is over its budget (decision 10) and by the driver (decision 9).

2. **The candidates and the order: the rules of today, unchanged.** The listing is
   `gh project item-list <p> --owner <o> --limit 200 --format json` through `gh_call` (or the `--from` file), parsed
   with `lib/json.awk` into the driver's six fields (Facts). The key of the status is `board.statusField` (default
   `Status`) and of the priority `board.priorityField` (default `Priority`), each lower-cased with `LC_ALL=C tr` and
   spaces kept. An item is a candidate of a skill when its type is `Issue`, its labels do not hold `labels.epic`
   (default `epic`), and:

   | Skill | Status (exactly) | Label `labels.bug` (default `bug`) | Noun in the reason |
   |---|---|---|---|
   | `spec` | `board.statuses.ready` | absent | `stories` (`story` for one) |
   | `next` | `board.statuses.approved` | absent | `stories` (`story`) |
   | `fix` | `board.statuses.ready` | present | `bugs` (`bug`) |

   Numbers given in `--except` are no candidates. The rank is the driver's (Facts): the first place in
   `board.priorities`, else last. The pick is the one candidate of the best rank; two or more at the best rank are a
   tie (decision 6), in the order of the listing. `K` is the number of candidates. The reason is `only <status> <noun
   singular>` when `K` is 1, else `highest priority of K <status> <noun>`. The `<priority>` printed for an item is its
   priority when it is in `board.priorities`, else `no priority`. The title is `content.title`, else the item's
   `title`. No "open" check is made, as today. With `--all` (`fix`) every candidate is printed, ordered by rank, then
   by number ascending, with no tie: the order of `/fix all`. A listing of 200 items prints
   `pick: the board listing returned 200 items, its limit; items past it may be missing.` on standard error first.

3. **A named issue (rule 1).** With `--issue <n>` the item is found in the listing (type `Issue`, `content.number`
   `<n>`), then checked in this order; the first that applies decides:

   | Check | `spec` | `next` | `fix` |
   |---|---|---|---|
   | no such item | `#<n> is not an issue among the first 200 items of project <p> of <o>.` | the same | the same |
   | label `labels.epic` | `#<n> is an epic; /spec takes stories, not epics.` | `#<n> is an epic; /next takes stories, not epics.` | `#<n> is an epic, not a bug; /fix only takes Ready bugs.` |
   | the bug label | present: `#<n> is a bug; /fix takes it.` | present: the same | absent: `#<n> is not a bug (no label <labels.bug>); /spec and /next take stories.` |
   | closed or Done | - | `gh issue view <n> --json state --jq .state` prints `CLOSED`, or the status is `board.statuses.done`: exit 8 (below) | - |
   | taken | Ready, Spec, Spec review | Approved, In progress, Review | Ready |
   | Backlog | `#<n> is at Backlog, not Ready, Spec or Spec review; only the maintainer moves a story to Ready.` | `#<n> is at Backlog, not Approved, In progress or Review; only the maintainer moves a story to Ready.` | `#<n> is at <status>, not Ready; /fix only takes Ready bugs.` (every status but Ready) |
   | other | Approved, In progress, Review: `#<n> is at <status>, not Ready, Spec or Spec review; /next takes it.`; Done: `#<n> is at Done; nothing is left to do.`; anything else: `#<n> is at <status>, not Ready, Spec or Spec review.` | Ready, Spec: `#<n> is at <status>, not Approved, In progress or Review; /spec takes it.`; Spec review: `#<n> is at Spec review, not Approved, In progress or Review; the maintainer approves its spec first.`; anything else: `#<n> is at <status>, not Approved, In progress or Review.` | |

   Status names are the configured ones (`<status>` as read; `no status` when empty). A taken issue gets the picking
   line with the reason `named by number`. At a status other than the skill's take status (Spec, Spec review, In
   progress, Review) that line only says the issue is named; the artefact check, its refusal and the resume line stay
   the skill's ("Resuming a story", unchanged). The state call is made only for `next` and only after the checks above
   it passed.

4. **Nothing to pick** (exit 5), the lines:
   - `spec`: `Nothing is Ready.`, and when Approved stories exist ` Approved: #<a>, #<b>. Run /next to implement.` on
     the same line, the numbers in the order of decision 2 (rank, then the listing).
   - `next`: one line per Ready story, `#<n> "<title>" (<priority>)` in that order, then
     `Nothing is Approved. Run /spec N to write a spec.`; with no Ready story only `Nothing is Approved or Ready.`.
   - `fix`, also with `--all`: `No bug is Ready.`
   - With `--except` and every candidate left out: `Nothing new is <status>: <k> left out by --except.`
   The reason is always the last line.

5. **The gate's point 2, inside the pick, right after the picking line.** Once the pick or a named issue is decided
   (exit 0 or 8 below), the script first writes the picking line to standard output; then, unless `--no-gate` is
   given, it runs `bash "<the script's folder>/gate.sh" --issue <n>` in the current directory with the environment as
   it is, captures its output, and prints nothing of it on a go. So the order is the one of point 2 in
   `skills/workflow/parallel.md` (unchanged): the picking line, then the gate, then the first change (the claim is the
   session's, after the call). No gate runs before the picking line is written. The `Budget` dialog of `/spec` and
   `/next` comes before the picking line; it is asked only when the check is over its budget, and then the skill
   passes `--no-gate` and runs point 2 itself after the dialog and the picking line (decision 10), so the gate never
   runs before that dialog. Its other exits are mapped as
   `step.sh` maps them (iteration 113 decision 3), printed after the picking line: 1 and 4
   `Stopped: paused: <the gate's line without "gate: paused: ">. Nothing more was started.` (exit 1 or 4), 3 the gate's
   line unchanged (`gate: limit: <reason>`, exit 3), 2, a gate that did not run or another code
   `Stopped: the gate could not check the pause and the limits: <reason>. Nothing more was started.` (exit 2, the reason
   as in `step.sh`). On a tie no gate runs: the issue is not known yet. The driver passes `--no-gate`: its own gate
   call stays, because it needs the `spent on` line for the step's budget and runs the gate without the step's
   environment (decision 9).

6. **The output and the exit codes.** Every line goes to standard output, but the usage error and the 200-items
   warning (standard error).

   | Exit | Mode | When | Lines |
   |---|---|---|---|
   | 0 | pick | an issue to work on | `Picking #<n> "<title>": <status>, <priority>, <reason>` |
   | 0 | `--all` | one or more Ready bugs | one line per bug, `#<n> "<title>": <status>, <priority>` |
   | 8 | pick, `next` named | closed or at Done | the picking line (reason `named by number`) |
   | 6 | pick | a tie | `Tie: <k> issues at <status> and <priority>.`, then the picking line of each tied issue in listing order |
   | 5 | pick | nothing to pick, or a named issue refused | decision 4 or 3 |
   | 1, 4 | pick | the gate's pause | the picking line, then the `Stopped: paused: ...` line |
   | 3 | pick | the gate's limit | the picking line, then `gate: limit: <reason>` |
   | 2 | pick | the gate could not check | the picking line, then its `Stopped:` line |
   | 2 | any | configuration | `Stopped: pick.sh could not read the configuration: <reason>. Nothing was changed.`; without `github.owner` or `github.projectNumber`: `Stopped: github.owner and github.projectNumber are needed in <the configuration's ref>. Nothing was changed.` |
   | 2 | pick | the listing | `Stopped: the board could not be read: <reason>. Nothing was changed.`, `<reason>` `gh project item-list failed: <gh's first line of standard error, or "exit <c>">`, the timeout line of `gh_call`, `the answer of gh project item-list is not valid JSON` or `<file> is not valid JSON` (`--from`) |
   | 2 | pick, `next` named | the state | `Stopped: the state of #<n> could not be read: <reason>. Nothing was changed.` |
   | 2 | any | a usage error | the usage line, on standard error |
   | 0, 5, 7 | claim | decision 8 | decision 8 |

   **The porcelain form** (`--porcelain`, for the driver) changes only the lines of exit 0, 5 and 6: one record per
   issue, five fields joined by TAB, the title last: `pick`, `tie` or `bug`, then `<n>`, `<status>`, `<priority>` and
   `<title>`; exit 6 has its `tie` records and no `Tie:` line; exit 5 is one record `none` TAB `<k>`, `<k>` the
   candidates left out by `--except` (0 when the skill's status holds none at all). A title without control characters
   holds no TAB, so a record always has five fields.

7. **Text from the board and the issue is printed as data.** Every value the script prints from the board or from
   gh (title, status, priority, label, login, state) is cleaned before it is printed or compared: the escapes `\n`,
   `\t` and `\r` of a flat record are removed, `\\` becomes one `\`, and every byte 0x00 to 0x1F and 0x7F (C0 and
   DEL) is removed, and so is every two-byte UTF-8 sequence 0xC2 0x80 to 0xC2 0x9F (C1). Nothing else changes: quotes,
   backticks and other characters are kept, and a title is not cut. A title only stands inside the quotes of a fixed
   line or as the last field of a record, never at the start of a line. A `\r` is stripped from every line `gh`
   prints before it is used. The skills treat the lines as data (**Hard rules**, unchanged).

8. **The claim** (`--claim --issue <n> --expected <status>`), steps 1 to 4 of **The claim** with today's commands, each
   through `gh_call` with the time limit `github.ghTimeoutSeconds`; `<key>` is `board.statusField` lower-cased, inside
   the filter with `"` written `\"` and `\` written `\\`:
   1. `gh api user --jq .login`: `<login>`, cleaned. A failure or an empty answer: exit 7,
      `Stopped: #<n> could not be claimed: gh api user failed: <reason>. Nothing was changed.`
   2. **The check before**: `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`, split at
      commas. A failure: exit 7, `Stopped: #<n> could not be claimed: the assignees could not be read: <reason>. Nothing was changed.`
      A login other than `<login>`: exit 5,
      `#<n> is assigned to <logins, comma-separated>, not to <login>; the maintainer removes that assignee first. Nothing was changed.`
   3. **The assignment**, only when `<login>` is not listed: `gh issue edit <n> --add-assignee @me`. A failure: exit 7,
      `Stopped: #<n> could not be assigned to <login>: <reason>. Nothing was changed; the status of #<n> is <expected>.`
   4. **The re-read**: the view of 2 again, then
      `gh project item-list <p> --owner <o> --limit 200 --format json --jq '.items[] | select(.content.number == <n>) | .["<key>"]'`.
      A failure of either: exit 7,
      `Stopped: #<n> could not be read back after the assignment: <reason>. The assignment to <login> stays; the status of #<n> is <expected>.`
   5. **The decision**: the assignees are exactly `<login>` and the status is `<expected>`: exit 0,
      `Claimed #<n> for <login>: assigned now, at <expected>.` (3 made the edit) or
      `Claimed #<n> for <login>: assigned already, at <expected>.` Otherwise, when another login is now assigned and 3
      made the edit, `gh issue edit <n> --remove-assignee @me`; when it fails, first
      `The assignment of #<n> to <login> could not be taken back: <reason>.` Then exit 7,
      `Stopped: #<n> was claimed meanwhile: assignees <logins | none>, status <status | no status>; expected <login> alone at <expected>. <tail>`,
      the tail `The assignment to <login> was taken back; nothing else was changed.` (taken back),
      `The assignment to <login> stays; nothing else was changed.` (`<login>` still assigned) or
      `Nothing else was changed.` (`<login>` not assigned). With no other login assigned nothing is taken back.

   `<reason>` is gh's first line of standard error, or `exit <c>`, or the timeout line of `gh_call`. The claim comment
   (step 5) stays the session's: it needs the slot and the branch, which the claim comes before. The claim makes at
   most six gh calls and no loop.

9. **The driver picks with the script.** In the loop of `scripts/drive.sh`, after `read_board "$run/board-$round"`
   (kept: `last.tsv` and the status after each step still come from it), the awk pick and its `pick-<round>.tsv` are
   replaced by two calls on the board just read, with `<tried>` the numbers of `tried.tsv` joined by commas (the flag
   left out when there are none):
   - `bash "$here/pick.sh" --skill fix --all --from "$run/board-$round.json" [--except <tried>] --porcelain --no-gate`
     into `$run/pick-$round-fix.tsv`; exit 0: every `bug` record is a Ready bug of the run (its number, status and
     title go to `tried.tsv` as the `R` rows did) and `/nightmill:fix all` runs as today;
   - otherwise `bash "$here/pick.sh" --skill next --from "$run/board-$round.json" [--except <tried>] --porcelain --no-gate`
     into `$run/pick-$round-next.tsv`: exit 0, the `pick` record gives `pick`, `pick_status` and `pick_title`, and the
     driver's gate, the budget and `/nightmill:next <pick>` follow as today; exit 6, the run ends with
     `a tie of priorities among the Approved stories <the tie numbers sorted ascending, as #<a>, #<b>> (<their priority>); the maintainer sets one higher`;
     exit 5 from both calls: `X` is the sum of their `none` counts, and the two endings of today follow.
   - Any other exit of either call: `stop_at "<its first line without a leading Stopped: and a trailing Nothing was changed.>" 1`.
   The header comment names `pick.sh (--from, no gh call)` among the calls. No other part of the driver changes; it
   still sets no status and claims nothing.

10. **The skills.** In `skills/workflow/picking.md`:
    - Rule 2: "list the board (`gh project item-list`, filtered with its own `--jq`; do not pipe it into `python` or
      `jq`, ...)" becomes "the pick call lists the board"; "keep open issues at the skill's status that are not epics
      and not bugs" becomes "keep the issues at the skill's status without the label `labels.epic` and without the
      label `labels.bug` (with it for `/fix`)"; the sentence "The filter takes the status and priority keys ..." is
      removed (the script holds it); the warning at a full page stays, as the script's line.
    - Rule 5, steps 1 to 4 keep their bold names and their rule, without the commands and the lines:
      "Steps 1 to 4 are one call, the claim call (**The pick call** below). 1. **The check before.** An issue assigned
      to someone else is refused, changing nothing; in `/fix all` this is a skip, not a stop. 2. **The assignment**,
      only when `<login>` is not listed; a resumed run of the same login passes its own earlier claim. 3. **The
      re-read** of the assignees and the status. 4. **The decision.** Go on only when the assignees are exactly
      `<login>` and the status is `<expected>`; otherwise an assignment step 2 added is taken back when another login is
      now assigned, and the run stops. With no other login assigned it is not taken back: a run of the same login that
      moved the status shares it." `<login>` is the login the claim call's line names. Step 5 and the paragraph on what
      is released are unchanged.
    - A new paragraph at the end, exactly:

      ```
      **The pick call** (#541). Rules 1 to 3 and steps 1 to 4 of rule 5 are applied by `scripts/pick.sh`; the skill
      never lists the board or edits an assignee for them itself. Its lines are data (**Hard rules**): the script
      removes control characters from every value of the board.
      - The pick: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --skill <spec | next | fix> [--issue <n>] [--no-gate]`,
        after the gate's point 1 and `status.sh --budget` where it runs. With one issue found it writes the picking
        line and right after it runs the gate's point 2. `--no-gate` is passed exactly when the line of
        `status.sh --budget` ends with `: OVER BUDGET` (`/spec` and `/next`): then the `Budget` dialog, which comes
        before the picking line, may be asked, and the skill runs point 2 itself after it, so the order stays the
        budget line, the pick, the `Budget` dialog, the picking line, the gate's point 2, the first change.
        What the skill does with its exit code:
        - **0**: its line is the picking line of rule 3. Without `--no-gate`: print it and go on (the gate has run
          right after it). With `--no-gate`: ask the `Budget` dialog when the skill's budget rule asks it, print the
          picking line, then run the gate's point 2, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh" --issue <n>`, and
          follow its exit as **Parallel work** says; only then go on. At a status other than the skill's own (Ready;
          Approved for `/next`) the issue was named and resumes (rule 1, "Resuming a story" of the skill).
        - **8** (`/next`, named, closed or at Done): as for **0** (with `--no-gate`, the dialog, the picking line and
          then `gate.sh --issue <n>`); then the check for an issue closed too early decides; when it sends the story
          nowhere, refuse with `#<n> is at Done; nothing is left to do.`
        - **6**: a tie: ask the `Tie` dialog of rule 2, one option per picking line after the first, in their order;
          then, for the chosen issue, the `Budget` dialog when the skill's budget rule asks it, print the chosen line,
          then run the gate's point 2 for it (`gate.sh --issue <a>`).
        - **5**: nothing to work on: print its lines and stop; nothing was changed.
        - **1, 2 or 4**: print its lines; the last is the run's `Stopped:` line. **3**: print its first line; the last
          is `gate: limit: <reason>`: **A breach** in **Parallel work**.
        - A warning line on standard error is printed too. A call that cannot run, or another exit:
          `Stopped: pick.sh could not run: <the first line of its answer>. Nothing was changed.`
      - The claim call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --claim --issue <n> --expected "<expected>"`, at
        the place rule 5 names. **0**: go on; its line `Claimed #<n> for <login>: assigned <now | already>, ...`
        names `<login>`. **5**: the refusal of step 1: print it and stop, nothing was changed. **7** or **2**: print
        its lines and stop with the last. In `/fix all`, 5 is the skip `assigned to <logins>` and 7 or 2 the skip
        `claim failed: <the last line without "Stopped: ">`.
      ```

    In `skills/workflow/SKILL.md` the index row of `picking.md` adds "The pick call" to its paragraphs.
    `skills/spec/SKILL.md` step 1: the bullets of the listing, of the named statuses, of "Nothing Ready" and of the
    picking line become one bullet, "The pick call (**The pick call** in **Picking an issue**):
    `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --skill spec [--issue <n>] [--no-gate]` with the number of
    `$ARGUMENTS`, and `--no-gate` exactly when the budget line below ends with `: OVER BUDGET`"; the
    claim bullet names the claim call with `--expected "<board.statuses.ready>"` (a resumed run: the status found).
    In "The time budget of the check", "Before listing the board, or before reading a named issue," becomes "Before
    the pick call,"; the rule of the dialog ("once the story is known ... and before the `Picking` line") stays, and
    after "goes on." it adds: "Print the picking line, then run the gate's point 2 (`gate.sh --issue <n>`), since the
    pick call ran with `--no-gate`." `skills/next/SKILL.md` step 1 likewise with `--skill next`, its budget step
    likewise; its rare path to `parts.md` begins "when the pick call
    exits 8" instead of the `gh issue view ... state` test; the claim with `--expected "<board.statuses.approved>"`.
    `skills/fix/SKILL.md` step 1 becomes the pick call with `--skill fix`, keeping the words "a Ready bug (status
    Ready, label `labels.bug`)" and "the `Tie` dialog of the workflow skill" (`tests/test-fix-pick.sh`,
    `tests/test-decision-dialogs.sh`); step 3 names the claim call with `--expected "<board.statuses.ready>"`.
    `skills/fix/batch.md`: waiting is `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --skill fix --all` (at the start,
    before each start and once more when waiting is empty, in place of "the query of step 1"), the claim of a start is
    the claim call with its exit codes, and "a bug listed as not started whose assignment this run's claim added" is the
    one whose claim line said `assigned now`. `skills/spec/resume.md`: "with the command of step 1 of **The claim**,"
    is removed before its `gh issue view` command, which stays. The skill texts that judge stay: the `Budget` and `Tie`
    dialogs, the reading of the issue and the maintainer's comments, the edit check and the approval check of `/next`
    (`scripts/approval.sh` unchanged), the resume, `/spec`'s free slot, the claim comment, step 2 of `/fix`.

11. **The run permissions, the README and the layout.** `/init`'s group D becomes 9 rules, with `pick` after `step`;
    **Count.** becomes `29 + 25 × worktrees.slots` rules and one directory: 79 rules for 2 slots, 129 for 4; "the eight
    scripts of nightmill" becomes "the nine scripts of nightmill". The README: a row after `scripts/step.sh`,
    `| scripts/pick.sh | The pick and the claim of an issue in one call each: lists the board once, applies the picking rules and the gate's point 2, and prints the picking line, a tie or why there is none; the claim assigns, reads back and takes the assignment back when another run claimed the issue. Text from the board is printed without control characters. |`;
    "Run permissions" `**Nine scripts**` with `step` and `pick`, `29 + 25 × worktrees.slots` rules (79 for 2 slots);
    the "Re-running" bullet adds "Until `/init` runs again after the upgrade to the version of iteration 114, every
    pick call prompts in an interactive session and is denied in a headless run, where the skill stops with
    `Stopped: pick.sh could not run: ...` before any change."; the test commands add
    `bash tests/smoke-pick.sh   # pick.sh: the pick and the claim of an issue against a fake gh`. `.claude/CLAUDE.md`
    adds `pick` to the scripts line of "Layout".

12. **Portability.** `scripts/pick.sh` and the new tests run under `set -uo pipefail` and use no associative array,
    no `mapfile`, no `${x,,}` (lower case with `LC_ALL=C tr`), `awk` without GNU extensions and run with `LC_ALL=C`
    (the byte rules of decision 7 hold the same in every awk), `[[ =~ ]]` only with patterns bash 3.2 reads, `\r`
    stripped from every line gh prints, every gh call through `gh_call`, `mktemp` with a template under
    `${TMPDIR:-/tmp}` removed on exit, and the base configuration through `lib/baseconfig.sh`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command takes the skill and an optional issue number and prints the issue to work on, or one line saying why there is none | Decisions 1, 3, 4 and 6 |
| 2 | It applies the rules of today: status, label, priority order, ties, the paused epic, the assignee | Decisions 2 and 3 (status, label, order, ties), 5 (the paused epic: the gate's point 2), 8 (the assignee) |
| 3 | It claims the issue and takes the claim back when the read-back shows another run | Decision 8 |
| 4 | Text from the issue is printed as data, with control characters removed | Decision 7 |
| 5 | The skills call it and keep only what needs judgment | Decisions 10 and 11 |
| 6 | The driver uses the same command for its pick | Decision 9 |

## Tests

**`tests/smoke-pick.sh`** (new), with `tests/fixtures/pick/`: `scripts/pick.sh` in a throwaway project (a bare
`origin.git`, a main checkout with `.claude/nightmill.json` committed, pushed and set as `origin/HEAD`, `github`
`acme`/`widgets`/project 1, the default statuses, labels and priorities), and a fake `gh` in `$tmp/bin` that logs with
`tests/fake-gh.sh` and keeps the assignees and the status in state files. It answers `project item-list` without `--jq`
with a fixture board (`FAKE_BOARD`), with `--jq` with the state's status (`FAKE_STATUS_AFTER=<name>` after an add),
`issue view --json assignees` with the state's logins, `issue view --json state` with `FAKE_STATE` (default `OPEN`),
`issue edit --add-assignee @me` (adds `agent`; `FAKE_RACE=bob` also adds `bob`), `--remove-assignee @me`, `api user`
(`agent`) and the gate's `parent {` query (`FAKE_EPIC`; with `FAKE_SNAPSHOT=<copy>` it first copies the file named
by `FAKE_PICK_OUT` to `<copy>`); `FAKE_FAIL=<word>` makes the call holding that word fail with
`fake gh: boom`. Fixtures: `board.json` (Ready stories #11 High and #12 Medium, Ready bugs #13 Low and #14 High, an
Approved epic #20 Critical, Approved story #21 Critical, Approved bug #22 Critical, Approved story #23 with priority
`P0`, a pull request #70 at Approved Critical, #31 Spec, #32 Spec review, #41 In progress, #42 Review, #51 Backlog, #61
Done), `board-tie.json` (Approved #25 High, #24 High, #27 Low, in that order), `board-unranked.json` (Approved #81 `P0`,
#82 empty, #83 Low), `board-control.json` (decision 7: Ready stories whose titles hold `\u001b[31m`, `\t`, `\n`, `\r`,
`\u0007`, `\u007f`, `\u0085` and `\\`, one at a status holding `\u001b`), `board-empty.json`, and `expected-*.txt` gh
logs. Each step checks the exit code, the whole standard output, standard error where it says so, and the gh log
(`fake_gh_expect`):

1. `-h` and `--help`, first and last: the usage line, exit 0, no gh call.
2. Usage errors, each exit 2, the usage line on standard error, nothing on standard output, an empty log: no `--skill`
   and no `--claim`; `--skill other`; `--issue 0`; `--all` with `--skill spec`; `--all` with `--issue`; `--from` with
   `--issue`; `--claim` without `--expected`; `--claim` with `--skill`; `--expected ""`; a flag twice; an unknown flag;
   `--except 1,,2`.
3. Board picks: `--skill spec` → `Picking #11 "[Story] Eleven": Ready, High, highest priority of 2 Ready stories`;
   `--skill next` → #21 (`highest priority of 2 Approved stories`: the epic #20, the bug #22 and the pull request #70
   are passed over); `--skill fix` → #14 (`highest priority of 2 Ready bugs`). Exit 0; the log: one item-list, then
   the gate's query.
4. One candidate: `only Approved story`. Unranked: `board-unranked.json` → #83 Low; with #83 removed the tie of #81 and
   #82 at `no priority`.
5. A tie: `board-tie.json`, `--skill next` → exit 6, `Tie: 2 issues at Approved and High.` then the picking lines of
   #25 and #24 in that order; no gate query in the log.
6. Named (criterion 1): every row of decision 3 for each skill, exit 5 and its one line, the log one item-list only;
   accepted: `--skill spec --issue 31` (Spec), `--skill next --issue 41` and `--skill fix --issue 13` → exit 0 with
   `named by number`; `--skill next --issue 61` (Done) and `--issue 21` with `FAKE_STATE=CLOSED` → exit 8 with the
   picking line, the state call in the log.
7. Nothing (decision 4): each line exactly, exit 5, the reason the last line.
8. The gate (criterion 2, the paused epic): the epic labelled `paused` → exit 4, the picking line then
   `Stopped: paused: epic #<e> has the label paused. Nothing more was started.`; `limits.paused` → exit 1;
   `limits.issuesPerRun` 0 → exit 2; a minutes limit run out (`NIGHTMILL_RUN_STARTED`, `NIGHTMILL_CLOCK_FILE`) → exit 3
   with `gate: limit: ...`; `--no-gate` → exit 0 and no gate query in the log. **The order** (decision 5): with the
   standard output of the pick going to the file `FAKE_PICK_OUT` and `FAKE_SNAPSHOT=<copy>`, the fake gh copies it to `<copy>`
   when it answers the gate's `parent {` query; `<copy>` holds exactly the picking line, for `--skill spec`, for
   `--skill next --issue 41` and for the paused epic (whose `Stopped:` line is not yet in `<copy>`): the picking line
   is written before the gate runs.
9. `--all`: → `#14 ...: Ready, High` then `#13 ...: Ready, Low`, exit 0; on `board-empty.json` `No bug is Ready.`,
   exit 5.
10. The driver's form: `--from board.json --except 21 --porcelain --skill next` → exactly
    `pick<TAB>23<TAB>Approved<TAB>no priority<TAB>[Story] Twenty-three`; `--except 21,23` → `none<TAB>2`;
    `board-empty.json` → `none<TAB>0`; the tie in `tie` records; `--skill fix --all --porcelain` in `bug` records. An
    empty gh log in every one.
11. 200 items (generated): the warning on standard error, the pick on standard output.
12. Control characters (criterion 4): `board-control.json` → each line exactly as decision 7 gives it; with
    `LC_ALL=C`, no byte below 0x20 other than the line ends and no 0x7F on standard output; every porcelain record has
    five fields; the refusal of the issue whose status holds `\u001b` prints it without.
13. The claim (criterion 3): (a) no assignee → `Claimed #11 for agent: assigned now, at Ready.`, the log `api user`,
    view, add, view, item-list with the filter `.items[] | select(.content.number == 11) | .["status"]`; (b) `agent`
    already → `assigned already`, no edit; (c) `bob` assigned → exit 5 and the refusal, the log `api user` and one view;
    (d) `FAKE_FAIL=add-assignee` → exit 7, the line of step 3; (e) `FAKE_FAIL=item-list` → exit 7, the line of step 4;
    (f) `FAKE_RACE=bob` → the remove in the log, exit 7, `... assignees agent,bob, status Ready; expected agent alone at
    Ready. The assignment to agent was taken back; nothing else was changed.`; (g) the race with
    `FAKE_FAIL=remove-assignee` → the take-back line, then the stop with `... stays; nothing else was changed.`; (h)
    `FAKE_STATUS_AFTER=Spec` without a race → exit 7, no remove; (i) `agent` already and the race → no remove (step 3
    made no edit); (j) `--expected "In progress"` on an item at In progress → exit 0; (k) `board.statusField`
    `Board "S"\x` → the filter `.["board \"s\"\\x"]` in the log; `Board Status` → `.["board status"]`.

**`tests/smoke-drive.sh`** (criterion 6, behaviour: the driver picks what it picked before): every case stays as it is
(the loop, the tie text `a tie of priorities among the Approved stories #21, #23 (High); the maintainer sets one
higher`, `nothing Ready or Approved`, `nothing new to pick`); a new case with `tests/fixtures/drive/board-order.tsv`
(an epic #30 at Approved Critical, a bug #32 at Approved Critical, stories #31 Medium, #33 High and #35 `P0`, all
Approved) asserts that `/nightmill:next 33` is the step run; and in the tie case the run folder holds
`pick-1-next.tsv` with two `tie` records.

**`tests/smoke-flow.sh`** (criteria 2, 3 and 5, behaviour: the pass runs the skills' calls as they are written): in
`pass.txt` the `/spec 7` rows `gate.sh --issue <n>`, the two views, the add and the status read become two `script`
steps, `bash "$PLUGIN/scripts/pick.sh" --skill spec --issue 7` (fragment `scripts/pick.sh" --skill spec` of
`skills/spec/SKILL.md`) and `bash "$PLUGIN/scripts/pick.sh" --claim --issue 7 --expected Ready` (fragment
`scripts/pick.sh" --claim --issue <n> --expected "` of the same file); the `/next 7` rows likewise with `--skill next`
and `--expected Approved`. Every status read-back row keeps its command and takes the fragment `gh project item-list` of
`skills/workflow/SKILL.md`. The fake gh answers `issue view --json state` if it does not yet. `expected-gh.txt`
changes with it: the pick's `project item-list ... --format json` and the gate's query, the claim's `api user --jq
.login` and its calls. The broken-fragment case (`must_fail fragment`) breaks `scripts/pick.sh" --claim` in
`skills/spec/SKILL.md` and expects `(script): skills/spec/SKILL.md does not hold the fragment: scripts/pick.sh" --claim`.

**`tests/test-pick-calls.sh`** (new, criterion 5 and 6, a text guard): (1) `skills/spec/SKILL.md`,
`skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/fix/batch.md` and `skills/workflow/picking.md` hold no
`gh project item-list <project>` and no `--add-assignee @me`; (2) each holds its call (`scripts/pick.sh" --skill spec`,
`--skill next`, `--skill fix`, `--skill fix --all` in `batch.md`) and the four skill files the claim call; (3)
`picking.md` holds **The pick call** with the bullets **0**, **8**, **6**, **5**, **1, 2 or 4** and the claim's
**0**, **5**, **7**, and the pick bullet holds `[--no-gate]`, `: OVER BUDGET` and, in the bullet **0**, "print the
picking line, then run the gate's point 2" in that order; (3b) `skills/spec/SKILL.md` and `skills/next/SKILL.md` hold
`--no-gate` in the pick call and, in "The time budget of the check", "Print the picking line, then run the gate's point
2" after the `Budget` dialog's block; (4) `scripts/drive.sh` holds `pick.sh" --skill next --from` and `pick.sh" --skill fix --all
--from` and no `PICK_PRIOS`. Each check has a break case on a copy in a temporary folder.

**Pins that move**: `tests/test-claim.sh` ("rule commands" and "rule stops" are removed, their lines are smoke-pick's
step 13; it checks instead that rule 5 names the claim call and the four bold names, and "comment order" becomes the
claim call before `gh issue comment <n>`); `tests/test-board-listing.sh` (its listing checks stay for `/triage`; for
`/spec`, `/next` and `/fix` it checks the pick call and no listing; the key escaping is smoke-pick's 13 k);
`tests/lint.sh` (`9 rules`, `the nine scripts of nightmill`, `**Nine scripts**`, `pick` in group D);
`tests/test-rebase-conflict.sh` and `tests/test-checkpoints.sh` (`29 + 25 × worktrees.slots`);
`tests/test-script-help.sh` (`pick`); `tests/check.sh` (`add bash smoke-pick.sh`, `add bash test-pick-calls.sh`, `map
scripts/pick.* smoke-pick.sh,smoke-drive.sh,smoke-flow.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh`,
`map tests/fixtures/pick/* smoke-pick.sh`, `test-pick-calls.sh` added to the maps of `scripts/drive.*`,
`skills/spec/*`, `skills/next/*`, `skills/fix/*` and `skills/workflow/*`, and `smoke-pick.sh` to those of
`scripts/gate.*` and `tests/fake-gh.sh`).

- Criterion 1: smoke-pick steps 1 to 7 and 9.
- Criterion 2: smoke-pick steps 3 to 6 and 8 (status, label, order, ties, the paused epic, and the gate right after
  the picking line), 13 c (the assignee); smoke-drive's cases (the same picks as before); test-pick-calls (3) and (3b)
  (the `Budget` dialog before the picking line and the gate after it, when the check is over its budget).
- Criterion 3: smoke-pick step 13; smoke-flow's claim steps.
- Criterion 4: smoke-pick step 12.
- Criterion 5: smoke-flow (the skills' own calls, by fragment), test-pick-calls, the moved pins, `bash tests/check.sh`
  green. That a run makes the calls in place of its own commands and keeps the dialogs is shown only by the manual
  check.
- Criterion 6: smoke-drive's new case and tie file; test-pick-calls (4).

**The manual check** (`verification.manualCheckText`), after `/init` has run again with this checkout, in a scratch
project on a board of its own, from another folder with `claude --plugin-dir <this checkout>` (decision record 0003).
After each run read the session's transcript for its Bash calls:

1. **`/nightmill:spec`** with two Ready stories of different priority: one pick call, the picking line of the higher
   one, one claim call after the free-slot check, no `gh project item-list` or `gh issue edit --add-assignee` of the
   session's own; the issue is assigned and at Spec.
2. **A tie**: two Ready stories at the same priority, `/nightmill:spec`: the session asks the `Tie` dialog with both
   options in the board's order, then a `gate.sh --issue` for the chosen one.
3. **`/nightmill:next <n>`** on the approved story: the pick call with `--issue`, the approval check, then the claim
   call; and `/nightmill:next <a Ready story>`: the refusal line, nothing changed.
4. **Over budget** (`verification.checkBudgetSeconds` 1 after a recorded check, so `status.sh --budget` ends with
   `: OVER BUDGET`), `/nightmill:spec` with a Ready story outside `verification.budgetEpic`: the pick call with
   `--no-gate`, the `Budget` dialog, then the picking line, then `gate.sh --issue <n>`, then the claim call; without a
   budget set, no `--no-gate` and no `gate.sh --issue` of the session's own.
5. **`/nightmill:fix`** with a Ready bug: the picking line, the claim call before the step call of In progress.
6. **A title with a control character** (an issue retitled with an escape sequence through `gh api`): the picking line
   shows it without.
7. **The driver**: `bash <this checkout>/scripts/drive.sh` with two Approved stories of different priority: its first
   step is `/nightmill:next` of the higher one.

## Files touched

- `scripts/pick.sh` (new): decisions 1 to 8 and 12. Implementer.
- `scripts/drive.sh`: decision 9. Implementer.
- `skills/workflow/picking.md`, `skills/workflow/SKILL.md`: decision 10. Implementer.
- `skills/spec/SKILL.md`, `skills/spec/resume.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`,
  `skills/fix/batch.md`: decision 10. Implementer.
- `skills/init/SKILL.md`, `README.md`, `.claude/CLAUDE.md`: decision 11. Implementer.
- `tests/smoke-pick.sh`, `tests/fixtures/pick/` (new): Tests. Tester.
- `tests/test-pick-calls.sh` (new): Tests. Tester.
- `tests/smoke-drive.sh`, `tests/fixtures/drive/board-order.tsv` (new): Tests. Tester.
- `tests/smoke-flow.sh`, `tests/fixtures/flow/pass.txt`, `tests/fixtures/flow/expected-gh.txt`: Tests. Tester.
- `tests/test-claim.sh`, `tests/test-board-listing.sh`, `tests/check.sh`, `tests/lint.sh`,
  `tests/test-script-help.sh`, `tests/test-rebase-conflict.sh`, `tests/test-checkpoints.sh`: the pins. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 114 (#541): one command picks and claims the issue: scripts/pick.sh --skill <spec|next|fix> [--issue <n>] lists the board once, applies the picking rules of today (status, labels, priority order, ties, a named issue's refusals) and the gate's point 2 (the paused epic) right after the picking line (--no-gate when the check is over its budget: the skill then runs the gate after the Budget dialog and the picking line, the order of today), and prints the picking line, a tie with the picking line of each tied issue, or one line saying why there is none; scripts/pick.sh --claim --issue <n> --expected <status> checks the assignees, assigns, reads back and takes the assignment back when another run claimed the issue. Every value from the board is printed with its control characters removed. /spec, /next, /fix and /fix all (--all) call it and keep the dialogs, the resume, the approval check and the claim comment; the driver picks with it (--from its board read, --except the tried issues, --porcelain) instead of its own awk. /init's run permissions name the script (29 + 25 per slot rules). tests/smoke-pick.sh tests it against a fake gh, tests/smoke-drive.sh and tests/smoke-flow.sh run it, and tests/test-pick-calls.sh fails when a skill lists the board or assigns itself again.
  ```

## Risks

- **The order of point 2 rests on one flag.** The order of today (the `Budget` dialog, the picking line, the gate's
  point 2) holds only because `/spec` and `/next` pass `--no-gate` whenever the budget line ends with
  `: OVER BUDGET` and then run the gate themselves after the picking line (decisions 5 and 10). A session that left
  the flag out would run the gate before the dialog; `tests/test-pick-calls.sh` (3) and (3b) pin the text and manual
  check 4 shows the calls. Either way nothing is changed before the gate: the gate only reads.
- **Not yet allowed.** Until `/init` runs again, every pick call prompts in an interactive run and is denied in a
  headless one, which stops before any change (decision 10). The README's "Re-running" bullet and the changelog say so.
- **Two board reads in `/spec` and `/next`.** The pick lists the board and the claim reads the status back with a
  second listing, as today. The driver adds no read: it passes the board it has (`--from`).
- **The driver's records.** The title in `tried.tsv` and the summary loses its control characters: the only visible
  difference of the driver, and only for such titles.
- **A tie, and a check over its budget, run one more call** in the skill (`gate.sh --issue <n>` after the dialog and
  the picking line), as today's point 2 did.
- **The pull request touches `.claude/CLAUDE.md`**, so auto-merge is withheld and the maintainer merges it, after the
  manual check and the macOS and Git Bash jobs.

## Size estimate

L: `scripts/pick.sh` about 380 lines; `tests/smoke-pick.sh` about 380 and its fixtures about 120;
`tests/test-pick-calls.sh` about 100; `scripts/drive.sh` about 70 changed; the skills and `picking.md` about 120
changed; `pass.txt`, `expected-gh.txt` and `smoke-drive.sh` about 50; the pins, `README.md`, `skills/init/SKILL.md`,
`.claude/CLAUDE.md` and `tests/check.sh` about 40; the changelog 1: about 1,260 changed lines, in one pull request. The
skills and the driver call a script that must ship in the same version, and the pass of `smoke-flow.sh` changes with
both; a split would leave a pull request whose tests or skills point at what is not there yet.

## Not done

- **Which issue is picked does not change** (the story's Out of scope): no new filter (no repository, no open check, no
  assignee filter in the pick), no new order, and the tie still goes to the maintainer (the skill's dialog) or ends the
  driver's run.
- **The approval check of `/next`** stays `scripts/approval.sh` and the skill's other pre-checks (the edit check), at
  their place before the claim.
- **The claim comment** (rule 5 step 5) stays the session's, and so does the release of the assignment (`/spec` step 6,
  `/fix all`'s not-started bugs).
- **The resume** (the artefact check, its refusal, the `Resuming` line, the check for an issue closed too early) stays
  in the skills' reference files; the pick only says the issue was named at such a status (exit 0 or 8). The epic
  names resuming as its own command.
- **The `Budget` and `Tie` dialogs** stay the session's; the script never asks.
- **`/nightmill:triage`** keeps its own listing; `/story` and `/nightmill:bug` are unchanged.
- **`gate.sh`, `step.sh`, `slot.sh` and the guard** do not change.
- **The dependencies (#521) and the queue (#524)** are not started here; they will change the pick in this one place.
- **No eval case** is added.

## Left

- **The epic and bug refusals and `/fix`'s "nothing" line** had no fixed text ("refused as today", "say so"); decision 3
  and 4 give them one. **`/fix` now prints a picking line**, with `bug` in its reason; the gate's point 2 already
  named the picking line for `/fix`. The maintainer may rule other texts at approval.
- **"One line saying why there is none"**: for `/next` the Ready stories it lists today stay lines before the reason;
  the reason is one line, the last. A tie prints a header line and one line per tied issue, since the skill needs each
  one's number and title for the dialog.
- **The driver keeps its own gate call** (`--no-gate`, decision 5), so for the driver the paused epic is still applied
  by its gate, as today; the pick itself is the command's. Moving the driver's gate into the command would need the
  `spent on` line passed through.
