# Iteration 115: one command, scripts/watch-checks.sh, watches a pull request's checks and prints one result

Status: delivered in iteration 115 (PR #597)

Story #542 of epic #533 (reducing the tokens spent), after #540 (iteration 113, `scripts/step.sh`) and #541
(iteration 114, `scripts/pick.sh`). Today the session watches the checks itself under **Watching the checks**
(`skills/workflow/ci.md`): for every watch call it makes the step call, one `gh pr checks <pr> --watch` and one
`gh pr checks <pr> --json ...`, judges the JSON, counts the calls without a check, and on a red check fetches and cuts
the job log. That is at least three turns per call. A new script, `scripts/watch-checks.sh`, does all of it in one
call. It makes the step call of the gate's point 5 itself (decision 4), applies the rules of today (decisions 2, 3
and 5) with two changes, both in decision 2: one call's limit is 480 s instead of 10 minutes, and the margin taken off
`worktrees.stalledAfterMinutes` is 120 s instead of 30 s (the slot term at least 30 s), and prints green, red with the failing job and the bounded end of its log (decision 6), still
running (call again), out of time, closed, rate limited or a failed call (decision 7). A wait longer than one call is
carried by calling the same command again with the start it printed (decision 2). While it waits, the slot's report
time is kept fresh by the refresher of `slot.sh --run-check`, made callable as `slot.sh --keep-fresh` (decision 8).
The skills call it where they watched by themselves and keep the check fix rounds, the hand-over and the merge
(decision 9). Files that change: `scripts/watch-checks.sh` (new), `scripts/slot.sh`, `skills/workflow/ci.md`,
`skills/workflow/parallel.md`, `skills/shared/reporting.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`,
`skills/spec/SKILL.md`, `skills/init/SKILL.md`, `schema/nightmill.schema.json` (one description), `tests/smoke-watch-checks.sh` (new),
`tests/fixtures/watch-checks/` (new), `tests/smoke-slot.sh`, `tests/test-watch-checks.sh`, `tests/check.sh`,
`tests/lint.sh`, `tests/test-script-help.sh`, `tests/test-rebase-conflict.sh`, `tests/test-checkpoints.sh`,
`tests/fixtures/flow/pass.txt` (a comment), `README.md`, `.claude/CLAUDE.md` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. The script sets no status: its step call has no
  `--status`, and the pull request stays at Review (Spec review for `/spec`) the whole time, as today. No decision
  record changes or is needed.
- **No config key** is added, renamed or removed. The script reads keys that exist: `review.watchChecksMinutes`,
  `worktrees.stalledAfterMinutes` and `github.ghTimeoutSeconds`. `slot.sh --keep-fresh` reads
  `worktrees.reportRefreshMinutes` and `limits.minutesPerIssue`, as `--run-check` does. Only the description of
  `worktrees.reportRefreshMinutes` in the schema names the watch too. That is no change to the key.
- **The slot marker** keeps its format. The refresh rewrites the `reported` time with the writer `--report` uses
  (`json_marker_report`), as `--run-check` does today. The report `watch-checks` is the step call's report of today.

**Invariants.** **Generic** holds: the script, the tests and the fixtures name no project. The test project is
`acme`/`widgets` and the login is `agent`. **Fixed flow** holds (above). **Bash only** holds: the script and the tests
are bash (decision 11), and no PowerShell file is added. **Config-driven** holds: the bound, the stall threshold, the
refresh interval and the gh time limit come from the configuration, with today's defaults. The numbers the spec fixes
(480 s, 200 lines, 16000 bytes and the others) are rules of the command, like the 10 minutes and the 200 lines of
today, not values of a project. **Compatible** holds: no marker or key changes, and an older reader reads the marker
the refresh writes.

**The manual check applies.** `skills/workflow`, `skills/shared`, `skills/next`, `skills/fix`, `skills/spec` and `skills/init` change
(`verification.manualCheckPaths` holds `skills`). No file under `agents/` or `hooks/` changes. What to watch: after
auto-merge is enabled, the session makes watch calls only, one per turn, with the shell tool's timeout at 10 minutes.
It makes no `gh pr checks`, no `gh api .../logs` and no step call `watch-checks` of its own. It calls again with the
flags the line named. It acts on red, green and out of time as **Watching the checks** says. `/status` shows the slot
`running` throughout. The steps are at the end of Tests.

**Shells and smoke steps.** `scripts/watch-checks.sh` gets its smoke steps in the new `tests/smoke-watch-checks.sh`,
and `slot.sh --keep-fresh` gets its steps in `tests/smoke-slot.sh`. They run in bash on Ubuntu in every pull request's
CI. They run in bash 3.2 with the BSD tools on macOS and in Git Bash on Windows weekly and on a release pull request.
Background processes, signals and byte handling can break bash 3.2 or Git Bash, so before the merge the macOS and Git
Bash jobs are run by hand (`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit 15b5e5a (main, after iteration 114). Every finding still holds.

- **The watch today** (`skills/workflow/ci.md`, "Watching the checks"). Only a pull request with auto-merge on is
  watched. `state` `MERGED` at the start prints the green line, and `CLOSED` prints
  `PR #<pr> is closed; checks not watched.` The bound is `review.watchChecksMinutes` (`<w>`, absent or `null`: 30;
  unusable: the note `review.watchChecksMinutes must be a whole number of at least 1; using 30`), counted from the
  watch's start. "Before the watch" are the branch creation and the head check. Each watch call works like this. The
  session reports `watch-checks` (the step call, point 5 of the gate). It then makes one
  `gh pr checks <pr> --watch --fail-fast --interval 30` with the shell tool's timeout set to the smallest of 10
  minutes, the time left and, in a slot, `worktrees.stalledAfterMinutes` minus 30 s. Then one
  `gh pr checks <pr> --json name,bucket,link,workflow` gives the verdict, by `bucket` only: red (`fail`, `cancel`),
  green (all `pass` or `skipping`), else pending. Pending means "no check at all" too. Pending with time left means
  the next call at once, with no sleep. 10 calls in a row without a check end the watch as out of time, with
  `no check reported`. These lines are fixed: green
  `Checks of PR #<pr> are green (<n> <check | checks>); auto-merge is on.`, and out of time
  `Checks of PR #<pr> were still running after <w> min (pending: <names, comma-separated>); <the skill> no longer watches them.`
  On red, the round's step 1 takes the log with `gh api --allow-escape-sequences repos/<owner>/<repo>/actions/jobs/<job>/logs`
  and keeps its last 200 lines, or `not available: <the link>`. Nothing says what a failed `gh` call of the watch is.
- **The refresher** (`scripts/slot.sh`, `rc_refresher` and `rc_cleanup`, iteration 78). It is a subshell that looks
  once a second. Every `worktrees.reportRefreshMinutes` (1 to 999999, default 5) minutes it rewrites `reported` with
  `json_marker_report`, writes no ledger line, and acts only while the marker is the one of the start (finished, same
  branch and since, a reported stamp). It stops when slot.sh or the starting process is gone, or after
  `limits.minutesPerIssue` (default 180) minutes. Its clock is `ledger_clock` (`NIGHTMILL_CLOCK_FILE` in the tests).
  `--status` calls a slot `stalled` when `reported` is older than `worktrees.stalledAfterMinutes` (whole number of at
  least 1, else 30).
- **`scripts/lib/gh.sh`**: `gh_call` bounds a call by `GH_SECONDS`. `gh_timeout_set <value> [cap]` sets it from
  `github.ghTimeoutSeconds` (default 60, at most 600), capped. A call over its limit returns 124 with
  `no answer from gh <a> <b> within <N> s (github.ghTimeoutSeconds)`.
- **`scripts/step.sh`** (iteration 113): `--issue <n> [--slot <s> --skill <skill> --role <role> --step <step>]` runs
  the gate and the report and prints one line. It exits 0 on a go (its line names a failed report), 1 and 4 for a
  pause, 2 when the gate cannot check, and 3 on a limit, with today's lines.
- **Iteration 113's rule for `watch-checks`** (`docs/specs/iteration-113-one-command-per-step.md`, decision 6, the
  row "all three ("Reporting the steps")", line 248): the report `watch-checks` is a step call the session makes, and
  that call is the gate call of point 5 beside it. The texts that carry it today: `skills/shared/reporting.md` lines
  4-5 and `skills/spec/SKILL.md` line 461 ("A report just before a launch of a role, of the manual check, of the pull
  request and of each watch call is the step call"), the gate sentence of `skills/next/SKILL.md` line 54,
  `skills/fix/SKILL.md` line 54 and `skills/spec/SKILL.md` line 39 ("where it reports a launch, the manual check, the
  pull request or a watch call, or sets a status"), `skills/workflow/parallel.md` point 5 ("where the session reports
  a step there (`pull-request`, `watch-checks`), the gate is that report's step call"), and `skills/spec/SKILL.md`
  line 404 ("report it before each watch call"). `tests/test-step-calls.sh` pins `scripts/step.sh" --issue <n> --slot
  <n>`, `--step <step>` and `slot.sh" --report <step>` in `reporting.md` and `/spec`, `that report's step call` in
  `parallel.md` and `the seven points` in the three skills; none of these words is about the watch call.
- **The shell tool** allows at most 600000 ms (10 minutes) for a foreground call, which is the "10 minutes" of today.
  That limit is Claude Code's default; the environment variable `BASH_MAX_TIMEOUT_MS` can raise it. This spec neither
  depends on it nor sets it: a project cannot assume a raised limit, so every call here stays under 600000 ms.
- **Pins on today's text**: `tests/test-watch-checks.sh` needs, in `ci.md`, the two `gh pr checks` commands,
  `actions/jobs/<job>/logs`, `--allow-escape-sequences` and the prefixes `Check fix round `,
  `Checks of PR #<pr> are red` and `Checks of PR #<pr> are not watched`. It needs the rows
  `| \`session\` | \`watch-checks\` |` in `/next` and `/fix`. The run permissions are `29 + 25 × worktrees.slots`
  with nine scripts (iteration 114), pinned by `tests/lint.sh`, `tests/test-rebase-conflict.sh` and
  `tests/test-checkpoints.sh`.

## Decisions

1. **The script and its flags.** `scripts/watch-checks.sh`, bash, mode 100755, sourcing `lib/json.sh`,
   `lib/baseconfig.sh`, `lib/ledger.sh` (the clock) and `lib/gh.sh`.

   ```
   watch-checks.sh --pr <pr> --issue <n> --skill <spec|next|fix> [--slot <s>] [--started <seconds> --minutes <w> [--no-check <k>]]
   watch-checks.sh -h | --help
   ```

   - The usage line is the first form with `usage: ` in front. `-h` or `--help` in any position prints it on standard
     output and exits 0, before git or gh runs.
   - `--pr` and `--issue`: `^[1-9][0-9]{0,8}$`. `--skill`: `spec`, `next` or `fix`. `--slot`: `^[1-9][0-9]{0,9}$`.
     `--started`: `^[1-9][0-9]{0,11}$` (seconds since 1970). `--minutes`: `^[1-9][0-9]{0,5}$`. `--no-check`: `^[0-9]$`.
     `--pr`, `--issue` and `--skill` are required. `--started` and `--minutes` come together or not at all.
     `--no-check` needs them.
   - Every flag at most once. A flag without its value, an unknown word or a broken rule above is a usage error: the
     usage line on standard error, nothing on standard output, exit 2, nothing runs.
   - A call without `--started` is **the first call** of a watch. A call with it is **a later call** of the same watch.

2. **The bound, across calls.** The first call reads `<w>` from `review.watchChecksMinutes` of the base branch's
   configuration (`lib/baseconfig.sh`) by the rule of today. An unusable value writes today's note on standard error
   and uses 30. `<start>` is the clock at the first call's start. A later call takes `<w>` from `--minutes` and
   `<start>` from `--started`, and reads no `review.watchChecksMinutes`. So a watch keeps the bound it started with.
   The time left is `<w> × 60 − (now − <start>)`. An elapsed time below 0 counts as 0.

   **The call's own limit.** One call waits at most `<c>` seconds from its own start: the smallest of 480, the time
   left and, with `--slot`, the slot term `worktrees.stalledAfterMinutes × 60 − 120` (that value as `slot.sh --status`
   reads it, 30 when unusable). The floor of 30 applies to the slot term only: a slot term below 30 counts as 30. The
   time left is not raised to any floor, so a call never waits past the bound. When the time left is below 30, `<c>`
   is the time left; when it is 0, `<c>` is 0. A `<c>` of 0 still runs one watch call of 1 s and its verdict call
   (decision 3), so a check that turned green at the bound is seen.

   **The bound of one call, from these rules.** The calls of one call are, in order: the step call (decision 4), at
   the first call `gh pr view` (decision 3), then the loop's watch calls and verdict calls (decision 3), and on red one
   log call (decision 6). Each `gh` call of the script goes through `gh_call`, which ends a call over its limit with
   TERM and 2 s later KILL, so a call lasts at most its limit + 2 s. The limits: `gh pr view` and every verdict call
   `gh_timeout_set <github.ghTimeoutSeconds> 30`, the log call `gh_timeout_set <github.ghTimeoutSeconds> 60`, and a
   watch call the seconds left of `<c>` (1 when 0 or less), not `github.ghTimeoutSeconds`. `gh_timeout_set` takes the
   smaller of the value and the cap, so a configured `github.ghTimeoutSeconds` above 30 (or 60) does not matter here,
   and one below lowers the limit. The loop starts a further pass only while seconds of `<c>` are left, so its last
   watch call ends by `<c>` + 2 s from the call's start, or, when the step call and `gh pr view` used up `<c>`, 1 + 2 s
   after they ended. One verdict call follows it (at most 32 s), and on red one log call (at most 62 s). So one call
   ends within 480 + 2 + 32 + 62 = 576 s of its start, under the shell tool's 600 s, whenever the step call and
   `gh pr view` end within 480 s. The step call is step.sh's, unchanged: its gh calls are bounded by step.sh's own
   rules (`github.ghTimeoutSeconds` per call), not by this script. When the step call and `gh pr view` end only after
   480 s, at `<g>` s from the call's start, the call ends within `<g>` + 3 + 32 + 62 s; the Risks say what happens
   when that passes 600 s. The session sets the
   shell tool's timeout to 600000 ms. The 120 s keep today's guarantee that a watching slot never shows `stalled`, even
   when `worktrees.reportRefreshMinutes` is not below the threshold. The refresh of decision 8 keeps the time fresh
   inside the call.

   **A wait longer than one call** ends that call with exit 6 (decision 7). Its line names the flags of the next call:
   `--started <start> --minutes <w> --no-check <k>`. The session makes that call at once, the same command with those
   flags added, with nothing in between. There is no sleep, as today. Each call starts with the step call of decision 4.

3. **One call's loop** (the rules of "One watch", unchanged). The first call first reads
   `gh pr view <pr> --json state --jq .state` through `gh_call` with `gh_timeout_set <github.ghTimeoutSeconds> 30`
   (at most 30 s, decision 2): `MERGED` gives one verdict call and the green line with `<n>` the number
   of checks it lists (exit 0, no watch call), `CLOSED` gives exit 8, and `OPEN` goes on. A later call does not read
   the state, so the state is read when the watch starts, as today. Then the loop runs its first pass always, even with
   a `<c>` of 0 (decision 2), and each further pass while the call's limit and the time left last:
   1. **The watch call**: `gh pr checks <pr> --watch --fail-fast --interval 30` through `gh_call` with `GH_SECONDS` set
      to the seconds left of the call's limit, and to 1 when that is 0 or less. Its standard output is discarded. Its standard error is
      kept, and its exit code is not read, as today, but for the quick return below.
   2. **The verdict call**: `gh pr checks <pr> --json name,bucket,link,workflow` (at most 30 s). It decides by
      decision 5. Red, green and the 10th call in a row without a check end the call. A failed call ends it with
      exit 9 or 10.
   3. **Pending**: the next watch call at once, if the call's limit and the time left last; else the loop ends.

   A watch call that returned within 5 s by the clock, and after which the verdict is pending with at least one check,
   is **a quick return**. A watch call that does not return quickly resets the count, and so does any verdict that is
   not pending. 3 quick returns in a row end the call as a failed call (exit 10, or 9 by decision 7's rate-limit rule
   applied to that watch call's standard error). The reason is
   `gh pr checks --watch returned at once 3 times: <its first line of standard error, or "exit <c>">`. This rule is
   new. Without it, a `gh` that keeps failing at once would turn the loop into hundreds of calls a minute, where today
   each call costs a turn. When the loop ends pending with time left, the exit is 6. When it ends pending and the time
   left is 0 (also after the single pass of a call that started with none left), the exit is 7.

4. **The gate's point 5 is the script's.** Every call, before any `gh` call of its own, runs
   `bash "<the script's folder>/step.sh" --issue <n>` (gate only), or with `--slot <s>`
   `... --slot <s> --skill <skill> --role session --step watch-checks`. It runs in the current directory with the
   environment as it is, and its output is captured. This is exactly the step call that point 5 of the gate and the
   reporting tables of today ask before every watch call. Each call of the script is one watch call of today, so
   moving the step call inside keeps "before every watch call" and saves a turn per call. Iteration 114 did the same
   for point 2.

   **This overrides iteration 113 in one point only** (Facts). Iteration 113's decision 6 (its row "all three
   ("Reporting the steps")") has the session make the step call of the report `watch-checks`, which is also the gate
   call of point 5 before a watch call. From this iteration that one step call, with the same flags, is made by the
   script, and the session makes no report and no gate call of its own before a watch call. Nothing else of iteration
   113 changes: the step calls of the launches, `manual-check` and `pull-request`, the gate before every push and
   before a pull request opens, the status calls, and the plain `slot.sh --report` reports stay as they are. The
   texts that still have the session make it change by decision 9.

   On exit 0, nothing of it goes to standard output. When its line names a failed report
   (`the report watch-checks to slot <s> failed: ...`), that line goes to standard error, so the skill names it once.
   Its other exits are passed on with its line on standard output and nothing watched: 1 and 4 (pause), 3
   (`gate: limit: <reason>`, unchanged), and 2. A step.sh that does not run or ends with another code gives
   `Stopped: the gate could not check the pause and the limits: step.sh ended with <c>: <its first line, or "no output">. Nothing more was started.`
   (exit 2).

5. **The verdict, from the JSON only** (the table of today). The verdict call's standard output, with `\r` stripped,
   is parsed with `lib/json.sh`. Whatever the exit code:
   - a JSON array: every element counts by its `bucket`, required or not. `fail` and `cancel` are red, `pass` and
     `skipping` are done, and anything else is pending. One red check gives **red**, with the first red element in
     the array's order. An empty array is **no check at all**. Every check done gives **green**. Anything else is
     **pending**, and the pending names are the `name`s of the pending elements in their order.
   - not an array, but its standard output or standard error holds `no checks reported`: **no check at all**.
   - anything else is a failed call (decision 7).

   No check at all is pending, with the pending names `no check reported`. It adds 1 to `<k>` (from `--no-check`, else
   0), and a verdict that finds a check sets `<k>` to 0. `<k>` reaching 10 ends the watch as when the time runs out
   (exit 7, `pending: no check reported`), across calls, since `<k>` is carried. `<n>` of the green line is the length
   of the array.

6. **Red: the failing job and the bounded end of its log.** From the red check's `link`,
   `^https://[^/]+/([^/]+)/([^/]+)/actions/runs/[0-9]+/job/([0-9]+)([?#].*)?$` gives `<owner>`, `<repo>` and `<job>`.
   Then `gh api --allow-escape-sequences repos/<owner>/<repo>/actions/jobs/<job>/logs` (at most 60 s) writes the whole
   log to a temporary file, removed on exit. A link that does not match makes no call. A link that does not match, a
   failed or timed-out call, and an empty log each give the log line `Log: not available: <link>`. That is today's
   `<the log>`. It is never exit 9 or 10, because the check is red whatever the log does. **The bound**, in
   `LC_ALL=C awk`, in this order:
   1. the last 200 lines of the log (today's 200);
   2. each line made data: a `\r` at its end is removed; every CSI escape sequence (byte 0x1B, then `[`, then any
      bytes `0-9;?`, then one byte 0x40 to 0x7E) is removed whole; each TAB becomes one space; every other byte 0x00
      to 0x1F and 0x7F is removed, and so is each two-byte UTF-8 sequence 0xC2 0x80 to 0xC2 0x9F (iteration 114,
      decision 7, with the TAB and CSI rules added for logs);
   3. a line longer than 500 bytes keeps its first 500 bytes, then loses any trailing bytes 0x80 to 0xFF (no broken
      UTF-8 at the cut), and gets ` [cut]`;
   4. while the lines kept, each with its LF, come to more than 16000 bytes, the first one is dropped.

   So the log part is at most 200 lines and 16000 bytes. The output of exit 5:

   ```
   Checks of PR #<pr>: <name> (<workflow>) is red, <link>.
   Log: the last <k> lines of job <job> (<b> bytes):
   <k lines>
   ```

   or the first line, then `Log: not available: <link>`. `<k>` and `<b>` are the counts after the bound. `<name>`,
   `<workflow>` and `<link>` are cleaned by rule 2, without the TAB rule (a TAB is removed). The first line never
   starts with `Checks of PR #<pr> are red`, the prefix of the hand-over comment that the skills search for.

7. **The lines and the exit codes.** Every line goes to standard output, except the usage error, the note of
   decision 2 and a failed report of decision 4 (standard error). Each case prints one result line, the first one.
   Only red adds its log lines after it. `<skill>` is `/spec`, `/next` or `/fix`. Every name, workflow and link is
   cleaned by decision 6 rule 2.

   | Exit | When | Lines |
   |---|---|---|
   | 0 | green, or merged at the first call | `Checks of PR #<pr> are green (<n> <check \| checks>); auto-merge is on.` (today's) |
   | 5 | red | decision 6 |
   | 6 | pending, the call's limit reached, time left | `Checks of PR #<pr> are still running after <m> of <w> min (pending: <names, comma-separated>); call again with --started <start> --minutes <w> --no-check <k>.` |
   | 7 | the time is up, or 10 in a row without a check | `Checks of PR #<pr> were still running after <w> min (pending: <names, comma-separated>); <skill> no longer watches them.` (today's) |
   | 8 | closed at the first call | `PR #<pr> is closed; checks not watched.` (today's) |
   | 9 | rate limited | `Checks of PR #<pr> could not be read: rate limited: <reason>; <skill> no longer watches them.` |
   | 10 | a failed call | `Checks of PR #<pr> could not be read: <reason>; <skill> no longer watches them.` |
   | 1, 4 | the gate's pause | step.sh's `Stopped: paused: ...` line |
   | 3 | the gate's limit | `gate: limit: <reason>` |
   | 2 | the gate could not check | decision 4 |
   | 2 | the configuration | `Stopped: watch-checks.sh could not read the configuration: <reason>. Nothing was watched.` |
   | 2 | a usage error | the usage line, on standard error |

   `<m>` is the whole minutes since `<start>`, rounded down. **A failed call** is a call of `gh pr view` (decision 3),
   of the verdict (decision 5) or the 3 quick returns (decision 3). It is **rate limited** when its standard error or
   standard output, compared without regard to case, holds `rate limit` or `http 429`. Those are the words of GitHub's
   primary limit (`API rate limit exceeded`), its secondary limit (`You have exceeded a secondary rate limit`) and
   HTTP 429. `<reason>` is `gh <sub> failed: <gh's first line of standard error, or "exit <c>">`, the timeout line of
   `gh_call`, `the answer of gh pr checks is not a JSON list`, or the quick-return reason. A failed call is never red:
   the script prints no red line and fetches no log for it. The script comments, labels, pushes and merges nothing.

8. **The report time, kept fresh: `slot.sh --keep-fresh --slot <s>`.** A new mode of `scripts/slot.sh` (usage line:
   `| --keep-fresh --slot N` added, nothing else with it). It reads the marker of the start as `--run-check` does
   (`rc_ok`). A marker that is missing, a claim or unusable gives exit 0 at once with nothing written. Otherwise it
   runs `rc_refresher` unchanged in the foreground, with `<parent>` its parent process (`$PPID`), the interval of
   `worktrees.reportRefreshMinutes` and the cap of `limits.minutesPerIssue`. It prints nothing and stops on TERM or
   INT (exit 0, its temporary file removed), when its parent is gone, or at the cap. The header comment gets a
   paragraph "Keep fresh (iteration 115)". `watch-checks.sh` with `--slot` starts
   `bash "<the script's folder>/slot.sh" --keep-fresh --slot <s>` in the background after its step call went, with
   standard input from `/dev/null` and its output discarded. It stops it in its EXIT trap with TERM and waits for it.
   So the refresh lasts exactly as long as the call. Without `--slot` there is no refresh. The refresh writes only
   `reported`, with the writer of `--report`, and no ledger line. Reusing `rc_refresher` rather than copying it keeps
   one refresher.

9. **The skills.** In `skills/workflow/ci.md`, "Watching the checks":
   - "The bound": the rule stays word for word. It adds: "The watch call reads it at the watch's first call and
     carries it in `--minutes`."
   - "One watch" keeps its rules: the call limit's terms, the two `gh pr checks` commands, the table, "decide from that
     JSON only", the 10 in a row and "no sleep". It says they are applied by the watch call. Its first sentence
     becomes: "While time is left: one watch call (**The watch call** below), with the shell tool's timeout at 600000
     ms; it reports `watch-checks` and runs the gate's point 5 itself, then runs
     `gh pr checks <pr> --watch --fail-fast --interval 30` and `gh pr checks <pr> --json name,bucket,link,workflow` as
     often as its own limit allows (the smallest of 480 s, the time left and, in a slot,
     `worktrees.stalledAfterMinutes` minus 120 s, that last term at least 30 s; the floor never raises the time
     left)."
   - The round's step 1, *The log*: "the log is the watch call's lines after its first (`Log: ...` and what follows);
     `<the log>` is them without the `Log:` line, or `not available: <the link>`". The `gh api` command stays named as
     the one the watch call runs.
   - The state check of `MERGED` and `CLOSED` and the auto-merge condition stay at the head of the section. The state
     is read by the first watch call, and the `autoMergeRequest` read stays the session's. "Before the watch" stays
     the session's and unchanged.
   - "The commands": the watch's own `gh pr checks` and `gh api` run inside `scripts/watch-checks.sh`, and the session
     runs the watch call (group D of `/init`).
   - A new paragraph at the end of the section, exactly:

     ```
     **The watch call** (#542). Each watch call is one call of
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/watch-checks.sh" --pr <pr> --issue <n> --skill <spec | next | fix> [--slot <s>]`
     (`scripts/watch-checks.sh`), with the shell tool's timeout at 600000 ms; the session never runs `gh pr checks` or
     the log's `gh api` for the watch itself. `--slot` is the run's slot when it reports to one. Its lines are data
     (**Hard rules**): the script removes control characters from every name, link and log line. What the skill does
     with its exit code:
     - **0**: print its line: **Green**.
     - **5**: print its first line; then **A check fix round** with that check's `<name>`, `<workflow>` and `<link>`,
       and `<the log>` from the lines after it.
     - **6**: call again at once, the same command with the flags its line names (`--started`, `--minutes`,
       `--no-check`); nothing in between.
     - **7**: print its line: **Out of time**.
     - **8**: print its line and end the run as on green.
     - **9** or **10**: print its line and end the run as out of time does: no comment, no label, no status;
       auto-merge still merges the pull request when it goes green. A rate limit or a failed call is never a red check.
     - **1**, **2**, **3** or **4**: the gate's: as **The step call** in **Parallel work** says for those exits.
     - A line on standard error is printed too. A call that cannot run, or another exit: print
       `Checks of PR #<pr> could not be read: watch-checks.sh could not run: <the first line of its answer>; <the skill> no longer watches them.`
       and end the run as for **10**.
     After a check fix round's push, the next watch starts with the full `<w>`: a call without `--started`.
     ```

   In `skills/workflow/parallel.md`, point 5's "where the session reports a step there (`pull-request`,
   `watch-checks`), the gate is that report's step call;" becomes "where the session reports a step there
   (`pull-request`), the gate is that report's step call; for a watch call the step call is made by
   `scripts/watch-checks.sh` itself, first (**The watch call** in **CI and merging**), and the session makes none;".

   **The texts of iteration 113's rule** (Facts, decision 4), exactly:
   - `skills/shared/reporting.md` lines 4-5: "A report just before a launch of a role, of the manual check, of the
     pull request and of each watch call is the step call" becomes "A report just before a launch of a role, of the
     manual check and of the pull request is the step call". After the sentence that ends with the `slot.sh --report`
     command (line 11, "... --role <role>`.]]"), a new sentence: "The report `watch-checks` is neither: the watch call
     makes it itself (**The watch call** in **CI and merging**), so the session makes no report before a watch call."
   - `skills/spec/SKILL.md` line 461 ("Reporting the steps"): the same change of the first sentence ("... of the manual
     check and of the pull request is the step call"), and after the sentence that ends with the `slot.sh --report`
     command (`... --skill spec --role <role>`.) the same new sentence.
   - The gate sentence of `skills/next/SKILL.md` line 54, `skills/fix/SKILL.md` line 54 and `skills/spec/SKILL.md`
     line 39: "(in a step call, **The step call** there, where it reports a launch, the manual check, the pull request
     or a watch call, or sets a status)" becomes "(in a step call, **The step call** there, where it reports a launch,
     the manual check or the pull request, or sets a status; before a watch call, inside the watch call, **The watch
     call** in **CI and merging**)".
   - `skills/spec/SKILL.md` line 404: "(report it before each watch call)" becomes "(the watch call reports it)", as
     below.

   `tests/test-step-calls.sh` keeps passing: its pinned words stay in each of these files. The shared file keeps its
   heading, its role blocks and its Shared step sentence in `/next` and `/fix`, and its new sentence is written in no
file of `skills/next/` or `skills/fix/` (check 6 of `tests/test-shared-steps.sh`, "a shared step written again"), so
that test needs no change.

   In `skills/workflow/SKILL.md` the index row of `ci.md`
   adds "The watch call" to its paragraphs. In `skills/next/SKILL.md` step 9, `skills/fix/SKILL.md` step 7 and
   `skills/spec/SKILL.md` ("The checks of the spec pull request", and step 5's sentence), "Watch the checks" names the
   watch call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/watch-checks.sh" --pr <pr> --issue <issue> --skill next [--slot <s>]`
   (likewise `--skill fix` and `--skill spec`). The reporting rows `before each watch call | session | watch-checks`
   stay and add "(made by the watch call)". `/spec`'s "(report it before each watch call)" becomes "(the watch call
   reports it)". The round's paragraph "The last 200 lines of its job's log:" becomes "The end of its job's log (at
   most 200 lines):" in the three skills. The rounds, their records, the producer, the review, the push, the
   hand-over and the merge stay the skills' and are otherwise unchanged.

10. **The run permissions, the README and the layout.** `/init`'s group D becomes 10 rules, with `watch-checks`
    after `pick`. **Count.** becomes `30 + 25 × worktrees.slots` rules and one directory: 80 rules for 2 slots, 130
    for 4. "the nine scripts of nightmill" becomes "the ten scripts of nightmill". The README:
    - a row after `scripts/pick.sh`:
      `| scripts/watch-checks.sh | Watches a pull request's checks in one call: the gate and the slot's report first, then gh pr checks until green, red, its own limit (call again with the start it printed) or the bound review.watchChecksMinutes; a red check comes with the failing job and the end of its log (at most 200 lines, 16000 bytes, control characters removed); a rate limit or a failed call is said as such. Keeps the slot's report time fresh while it waits. |`;
    - "Run permissions" becomes `**Ten scripts**` with `watch-checks`, `30 + 25 × worktrees.slots` rules (80 for 2
      slots);
    - the "Re-running" bullet adds: "Until `/init` runs again after the upgrade to the version of iteration 115, every
      watch call prompts in an interactive session and is denied in a headless run, where the skill ends the watch
      with `... watch-checks.sh could not run: ...; <the skill> no longer watches them.` and auto-merge still merges a
      green pull request.";
    - the `slot.sh --run-check` paragraph adds one sentence: "`slot.sh --keep-fresh --slot N` is the same refresh for
      the watch of a pull request's checks (`scripts/watch-checks.sh`); it lasts as long as one watch call.";
    - the test commands add
      `bash tests/smoke-watch-checks.sh   # watch-checks.sh: the watch of a pull request's checks against a fake gh`.

    The schema's description of `worktrees.reportRefreshMinutes` names "or `scripts/watch-checks.sh` waits for the
    checks" beside `slot.sh --run-check`. Its type, minimum and default stay. `.claude/CLAUDE.md` adds `watch-checks`
    to the scripts line of "Layout".

11. **Portability.** `scripts/watch-checks.sh` and the new tests run under `set -uo pipefail`. They use no associative
    array, no `mapfile` and no `${x,,}` (lower case with `LC_ALL=C tr`). They use `awk` without GNU extensions and
    with `LC_ALL=C`, so the byte rules of decision 6 hold the same in every awk. `[[ =~ ]]` is used only with patterns
    bash 3.2 reads, and `\r` is stripped from every line gh prints. Every gh call goes through `gh_call`, the clock is
    `ledger_clock` (so the tests move it with `NIGHTMILL_CLOCK_FILE`), and `mktemp` takes a template under
    `${TMPDIR:-/tmp}`, removed on exit. The script runs no `sleep`, no `timeout` and no `jq` (`--jq` of `gh` only).
    The background refresher is stopped and waited for in the EXIT trap, on INT and TERM too.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command waits for the checks of a pull request up to the configured minutes and prints one result | Decisions 1, 2, 3, 5 and 7. One call waits at most 480 s, so a longer wait is several calls (about four for the default 30 minutes), each made again at once on exit 6. Met as "one result per watch, reached by calls of at most 480 s each, the session calling again at once on exit 6": a departure from the issue's one call, for the maintainer to accept at approval (Left, item 1). |
| 2 | For a red check it names the failing job and prints the end of its log, bounded in length | Decision 6 |
| 3 | It keeps the slot's report time fresh while it waits | Decisions 4 and 8 |
| 4 | A rate limit or a failed call is reported as such and not as a red check | Decision 7 (and the quick return of decision 3) |
| 5 | The skills call it where they watched by themselves | Decisions 9 and 10 |

## Tests

**`tests/smoke-watch-checks.sh`** (new), with `tests/fixtures/watch-checks/`. `scripts/watch-checks.sh` runs in a
throwaway project shaped like `tests/smoke-step.sh`'s: a bare `origin.git`, and a main checkout with
`.claude/nightmill.json` committed, pushed and set as `origin/HEAD`. The project is `github` `acme`/`widgets`/project
1, with `worktrees` and one busy slot whose marker has a report. The clock is `NIGHTMILL_CLOCK_FILE` from `B`. A fake
`gh` in `$tmp/bin` logs with `tests/fake-gh.sh` and answers:
- the gate's `parent {` query (`FAKE_EPIC`);
- `pr view --json state` with `FAKE_STATE` (default `OPEN`);
- `pr checks --watch`: it writes the `GH_SECONDS` it was given to `$tmp/watch-seconds` (one line per call), moves
  the clock on by `FAKE_WATCH_S` (default 30), and with `FAKE_WATCH_POLL=1` it first
  waits up to 5 s until the marker's `reported` is the new clock's stamp; `FAKE_WATCH_ERR` is its standard error and
  exit 1;
- `pr checks --json`: the k-th call answers the k-th file of `FAKE_CHECKS` (space-separated; the last one repeats);
  a file named `none` answers `no checks reported on the 'feat/x' branch` on standard error with exit 1, and
  `FAKE_CHECKS_ERR=<text>` gives that text on standard error with exit 1;
- `api .../actions/jobs/<job>/logs` with `FAKE_LOG` (`FAKE_LOG_FAIL=1`: `fake gh: boom`, exit 1).

The fixtures: `checks-green.json` (two `pass`, one `skipping`), `checks-pending.json` (one `pass`, `lint` and `test`
`pending`), `checks-red.json` (`pass`, then `smoke` `fail` with the link `https://github.com/acme/widgets/actions/runs/9/job/123`,
then `build` `cancel`), `checks-red-other.json` (a red check whose link is not an Actions job),
`checks-control.json` (a red check whose name holds `\u001b[31m`, `\t` and `\u0085`), `log-long.txt` (250 numbered
lines, line 240 with `\u001b[1;31m...\u001b[0m`, a CR, a TAB, a BEL, a 0x7F, a C1 byte and a 900-byte line with a
multibyte character across byte 500), `log-wide.txt` (200 lines of 300 bytes), and `expected-*.txt` (the gh logs and
the outputs). Each step checks the exit code, the whole standard output, standard error where it says so, and the gh
log (`fake_gh_expect`):

1. `-h` and `--help`, first and last: the usage line, exit 0, no gh call.
2. Usage errors, each exit 2 with the usage line on standard error, nothing on standard output and an empty log: no
   `--pr`; no `--issue`; `--skill other`; `--pr 0`; `--started` without `--minutes`; `--no-check 3` alone;
   `--no-check 10`; a flag twice; an unknown word.
3. Green (criterion 1): `FAKE_CHECKS=checks-pending.json checks-green.json` gives exit 0 and
   `Checks of PR #12 are green (3 checks); auto-merge is on.`. The log has the gate's query, `pr view 12 --json state
   --jq .state`, then watch, `--json`, watch, `--json`. With one check: `(1 check)`.
4. Merged and closed: `FAKE_STATE=MERGED` gives the green line with no watch call in the log. `CLOSED` gives exit 8
   and `PR #12 is closed; checks not watched.`, with no checks call.
5. Out of time (criterion 1): `review.watchChecksMinutes` 1 with always pending gives two watch calls (the clock
   +60 s), exit 7 and `Checks of PR #12 were still running after 1 min (pending: lint, test); /next no longer watches them.`.
   An unusable value (`"x"`) gives today's note on standard error and the bound 30.
6. A wait longer than one call (criterion 1): `review.watchChecksMinutes` 30, `FAKE_WATCH_S=300` and pending give two
   watch calls (the clock past 480 s), exit 6 and
   `Checks of PR #12 are still running after 10 of 30 min (pending: lint, test); call again with --started <B> --minutes 30 --no-check 0.`.
   The same command with those flags, the config changed to 5, makes no `pr view` call and keeps 30. With the clock
   at `B + 1800` (no time left, so `<c>` is 0) it makes exactly one watch call, `$tmp/watch-seconds` holding `1`,
   and one verdict call, then exit 7 `after 30 min`. With the clock at `B + 1790` (10 s left, below the floor) it
   makes one watch call, `$tmp/watch-seconds` holding `10` (not `30`), and one verdict call, then exit 7. With `--slot 1` and
   `worktrees.stalledAfterMinutes` 3, the call's limit is 60 s: two watch calls of 30 s, then exit 6 (the count of
   watch calls in the log).
7. No check (criterion 1): `FAKE_CHECKS=none` gives 10 verdict calls, exit 7 and `(pending: no check reported)`.
   `--started <B> --minutes 30 --no-check 9` gives one verdict call, then exit 7. `none none checks-pending.json` (the last
   repeats) with `--no-check 7` gives no exit 7 (the count started again at the third), and exit 6 at the call's
   limit.
8. Red (criterion 2): `checks-red.json` with `log-long.txt` gives exit 5. The output equals
   `expected-red-out.txt`: `Checks of PR #12: smoke (CI) is red, https://github.com/acme/widgets/actions/runs/9/job/123.`,
   then `Log: the last 200 lines of job 123 (<b> bytes):`, then lines 51 to 250 made data (no byte below 0x20 but
   the LFs, no 0x7F, no 0xC2 0x80-0x9F, no `[1;31m`, the TAB a space, the long line 500 bytes + ` [cut]` with no
   broken UTF-8). The log has `api --allow-escape-sequences repos/acme/widgets/actions/jobs/123/logs` after the
   verdict. `log-wide.txt` gives at most 16000 bytes after the `Log:` line, its last line the log's last line, and
   `<k>` equal to the lines printed. `checks-red-other.json` gives `Log: not available: <link>` and no `api` call in
   the log. `FAKE_LOG_FAIL=1` gives `Log: not available: <link>` and exit 5. `checks-control.json` gives a first line
   without the control characters. In none of these does a first line start with `Checks of PR #12 are red`.
9. Rate limit and failed calls (criterion 4): `FAKE_CHECKS_ERR="HTTP 403: API rate limit exceeded for user ID 1."`
   gives exit 9 and `Checks of PR #12 could not be read: rate limited: gh pr checks failed: HTTP 403: API rate limit exceeded for user ID 1.; /next no longer watches them.`.
   `You have exceeded a secondary rate limit` and `HTTP 429` also give exit 9. `HTTP 502: Bad Gateway` gives exit 10,
   and so does a non-JSON answer (`the answer of gh pr checks is not a JSON list`), with no `api` call and no `is red`
   in any of them. `github.ghTimeoutSeconds` 1 with a verdict call that hangs gives exit 10 with the timeout line. A
   failing `pr view` gives exit 10. Quick returns: `FAKE_WATCH_S=0` and always pending give three watch calls, exit 10
   and `gh pr checks --watch returned at once 3 times: ...`; with `FAKE_WATCH_ERR="API rate limit exceeded"` exit 9.
   Two quick returns, then one that is not quick, then pending give no exit 10.
10. The gate (point 5): `FAKE_EPIC` paused gives exit 4 and the step line `Stopped: paused: epic #5 has the label
    paused. Nothing more was started.`, with only the gate's query in the log. `limits.paused` gives exit 1. A
    minutes limit run out gives exit 3 and `gate: limit: ...`. **The order**: the fake gh's first `pr` call finds the
    marker's step already `watch-checks` and a new ledger line (the report came first).
11. The refresh (criterion 3): `--slot 1`, `worktrees.reportRefreshMinutes` 1, `FAKE_WATCH_S=60`,
    `FAKE_WATCH_POLL=1` and three pending verdicts, then green. The marker's `reported` is the stamp of the moved
    clock at each watch call, only `reported` changes, and no ledger line is added by the refresh. After exit the clock
    is moved 120 s on, and 2 s later the marker is unchanged: the refresher is gone, and no `slot-1.refresh.*.tmp` is
    left. Without `--slot`: no refresh, and no `slot.sh --keep-fresh` process during the call.

**`tests/smoke-slot.sh`**, a new section "keep-fresh (iteration 115, #542)" beside the run-check section, in its
style:
- `--keep-fresh --slot 1` started from a parent shell refreshes `reported` as `--run-check` does, with no ledger line,
  and stops on TERM (exit 0, no temporary file left);
- it stops when the parent shell is killed and at the cap of `limits.minutesPerIssue`;
- on a claim, or with no marker, it exits 0 at once and writes nothing;
- `--keep-fresh` with `--affected`, `--report` or without `--slot` is a usage error (exit 1).

**`tests/test-watch-checks.sh`** (a text guard, criterion 5) keeps its checks. It adds that:
- `ci.md` holds **The watch call** with `scripts/watch-checks.sh" --pr <pr> --issue <n> --skill`, `600000` and the
  bullets **0**, **5**, **6**, **7**, **8** and **9** or **10**;
- `skills/next/SKILL.md`, `skills/fix/SKILL.md` and `skills/spec/SKILL.md` hold `scripts/watch-checks.sh" --pr <pr>`
  with `--skill next`, `--skill fix` and `--skill spec`;
- no file under `skills/` other than `ci.md` holds `gh pr checks` or `actions/jobs/`;
- `parallel.md`'s point 5 names `scripts/watch-checks.sh`;
- no skill tells the session to report `watch-checks` itself (decision 4): no file under `skills/` holds, joined,
  `of each watch call is the step call`, `the pull request or a watch call, or sets a status`,
  `` `pull-request`, `watch-checks` `` or `report it before each watch call`, and `skills/shared/reporting.md` and `skills/spec/SKILL.md`
  hold `the watch call makes it itself`.

Each new check has a break case on a copy in a temporary folder.

**Pins that move**:
- `tests/lint.sh`: `10 rules`, `the ten scripts of nightmill`, `**Ten scripts**`, and `watch-checks` in group D;
- `tests/test-rebase-conflict.sh` and `tests/test-checkpoints.sh`: `30 + 25 × worktrees.slots`;
- `tests/test-script-help.sh`: `watch-checks` in its list;
- `tests/check.sh`: `add bash smoke-watch-checks.sh`, and
  `map scripts/watch-checks.* smoke-watch-checks.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh`
  and `map tests/fixtures/watch-checks/* smoke-watch-checks.sh`; `smoke-watch-checks.sh` is added to the maps of
  `scripts/slot.*`, `scripts/step.*`, `scripts/gate.*` and `tests/fake-gh.sh`;
- `tests/fixtures/flow/pass.txt`: its header comment's watching line names the watch call (`scripts/watch-checks.sh`)
  in place of `--json state and gh pr checks <pr> --watch`. Nothing replayed changes.

- Criterion 1: smoke-watch-checks steps 1 to 7.
- Criterion 2: smoke-watch-checks step 8.
- Criterion 3: smoke-watch-checks steps 10 (the report first) and 11; smoke-slot's keep-fresh section.
- Criterion 4: smoke-watch-checks step 9.
- Criterion 5: test-watch-checks' new checks, the moved pins, and `bash tests/check.sh` green. Only the manual check
  shows that a run makes the watch calls in place of its own commands and acts on their exit codes.

**The manual check** (`verification.manualCheckText`) runs after `/init` has run again with this checkout. It uses a
scratch project with a board of its own and a CI workflow of its own, from another folder with
`claude --plugin-dir <this checkout>` (decision record 0003). After each run, read the session's transcript for its
Bash calls:

1. **`/nightmill:fix <n>`** on a Ready bug whose CI takes about 12 minutes. Watch for: after auto-merge, watch calls
   only, with a timeout of 600000 ms, the second with the `--started ... --minutes ... --no-check ...` the first
   printed, and the green line at the end. There is no `gh pr checks` and no step call `watch-checks` of the session's
   own: no Bash call of the session names `--step watch-checks`, and the ledger has exactly one `watch-checks` report
   per watch call. `/nightmill:status` in another session during the wait shows the slot `running`.
2. **A red check**: a story whose change makes one CI step fail, `/nightmill:next <n>`. Watch for: the watch call
   exits 5, the round's record comment names the check and the workflow from its first line, and the implementer's
   prompt holds the log lines it printed (at most 200, no escape sequences). After the push, a watch call without
   `--started`.
3. **Without slots** (no `worktrees`), `/nightmill:spec <n>`: watch calls without `--slot`, and the spec pull
   request's checks end green.
4. **Out of time**: `review.watchChecksMinutes` 1 with a CI of several minutes: the out-of-time line, no comment, no
   label, and the run ends. A rate limit cannot be forced here; smoke step 9 shows it.

## Files touched

- `scripts/watch-checks.sh` (new): decisions 1 to 7 and 11. Implementer.
- `scripts/slot.sh`: decision 8 (`--keep-fresh`, the usage line, the header). Implementer.
- `skills/workflow/ci.md`, `skills/workflow/parallel.md`, `skills/workflow/SKILL.md`: decision 9. Implementer.
- `skills/shared/reporting.md` (the first sentence and the new sentence on `watch-checks`): decision 9, "The texts of
  iteration 113's rule". Implementer.
- `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/spec/SKILL.md`: decision 9, with the gate sentence, and in
  `/spec` "Reporting the steps". Implementer.
- `skills/init/SKILL.md`, `README.md`, `schema/nightmill.schema.json` (the description only), `.claude/CLAUDE.md`:
  decision 10. Implementer.
- `tests/smoke-watch-checks.sh`, `tests/fixtures/watch-checks/` (new, with a `README.txt` naming its files): Tests.
  Tester.
- `tests/smoke-slot.sh`: the keep-fresh section. Tester.
- `tests/test-watch-checks.sh`: the new checks. Tester.
- `tests/lint.sh`, `tests/test-rebase-conflict.sh`, `tests/test-checkpoints.sh`, `tests/test-script-help.sh`,
  `tests/check.sh`, `tests/fixtures/flow/pass.txt`: the pins. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 115 (#542): one command watches a pull request's checks: scripts/watch-checks.sh --pr <pr> --issue <n> --skill <spec|next|fix> [--slot <s>] makes the step call of the gate's point 5 (report watch-checks) and then runs gh pr checks --watch and the JSON verdict by the rules of today (the bound review.watchChecksMinutes, the verdict by bucket, 10 calls in a row without a check) until green, red, out of time or its own limit of 480 s, after which the same command is called again with the --started, --minutes and --no-check it printed. A red check comes with the failing job and the end of its log (the last 200 lines, at most 16000 bytes, escape sequences and control characters removed); a rate limit or a failed gh call is printed as such and never as a red check. slot.sh --keep-fresh --slot N runs the refresher of --run-check, so the slot's report time stays fresh while the watch waits. /next, /fix and /spec make watch calls instead of their own gh pr checks and log fetch, and keep the check fix rounds, the hand-over and the merge. /init's run permissions name the script (30 + 25 per slot rules). tests/smoke-watch-checks.sh tests it against a fake gh.
  ```

## Risks

- **A call cut by the shell tool.** One call can run 576 s (decision 2), against the tool's 600 s. A step call or a
  `gh pr view` slower than usual eats into the 480 s from the call's own start, so the margin holds while they end
  within it. Only a step call far slower than usual (its gh calls hanging up to `github.ghTimeoutSeconds` each) can
  take a call past 600 s. A cut call would print nothing, and the skill then ends the watch as for exit 10 (decision 9), which merges nothing
  and labels nothing.
- **The quick-return rule is new** (decision 3). A `gh` that returns at once three times while checks are pending ends
  the watch with exit 10 where today's session would have gone on turn by turn. The cost is a watch ended early. The
  pull request still merges under auto-merge, and the maintainer sees the line.
- **A rate limit or a failed call ends the watch** (exit 9 or 10) without a retry. A red check then gets no check fix
  round in this run. That is the cost of never treating a failed call as red. Auto-merge never merges a red pull
  request, and `/status` shows its CI.
- **The refresher in the background.** A `slot.sh --keep-fresh` left behind by a killed watch call stops at its next
  tick once its parent is gone, as the one of `--run-check` does (smoke-slot's kill case).
- **Not yet allowed.** Until `/init` runs again, every watch call prompts in an interactive run and is denied in a
  headless one, which ends the watch without a change (decisions 9 and 10). The README and the changelog say so.
- **The pull request touches `.claude/CLAUDE.md`**, so auto-merge is withheld and the maintainer merges it, after the
  manual check and the macOS and Git Bash jobs.

## Size estimate

L. `scripts/watch-checks.sh` is about 330 lines and `scripts/slot.sh` about 40 changed. `tests/smoke-watch-checks.sh`
is about 420 and its fixtures about 300 (mostly the generated log files' scripts). The smoke-slot section is about 70.
`tests/test-watch-checks.sh` is about 50 changed, and `ci.md`, `parallel.md` and the three skills about 90. The pins,
`README.md`, `skills/init/SKILL.md`, the schema, `.claude/CLAUDE.md` and `tests/check.sh` come to about 30, and the
changelog 1. That is about 1,330 changed lines, in one pull request. The skills call a script that must ship in the
same version, and the run permissions of `/init` name it. A split would leave a pull request whose skills point at a
command that is not there yet.

## Not done

- **The rules of the watch do not change**, except the two of decision 2 (one call's limit 480 s instead of 10 minutes,
  the stall margin 120 s instead of 30 s): the bound and its default, the verdict table by `bucket`, the 10 in a row,
  the green, out-of-time and closed lines, "only with auto-merge on", "Before the watch", and no status set.
- **The check fix rounds** (their count, the record comment, the producer, the review, the round's paths, the push)
  and **the hand-over** stay the skills' (the story's Out of scope). Only the log they get comes from the watch call.
- **Merging** is not touched: the script never runs `gh pr merge`, and auto-merge does the merge as today.
- **No retry after a rate limit**: the script does not wait for the limit's reset and does not call
  `gh api rate_limit`.
- **The full job log is not kept**; only its bounded end is printed. No file of it stays after the call.
- **The `gh pr checks` and `gh api` rules of `/init`** stay as they are; none is removed.
- **`/fix all`** still watches no pull request.
- **`gate.sh`, `step.sh`, `pick.sh` and the guard** do not change. `slot.sh` gets only `--keep-fresh`.
- **No eval case** is added.

## Left

**For the maintainer to accept at approval:**

1. **Criterion 1 is met as one result per watch, not one call.** The issue's goal is that the session makes one call.
   This spec meets criterion 1 as "one result per watch, reached by calls of at most 480 s each, the session calling
   again at once on exit 6": on exit 6 the session calls the same command again with the `--started`, `--minutes` and
   `--no-check` the line printed, with nothing in between. For the default `review.watchChecksMinutes` of 30 that is
   about four calls, against at least three turns per call of today. The reason is the shell tool's default limit of
   600000 ms (Facts), which a project cannot assume raised: one call cannot wait 30 minutes, and 480 s leaves room for
   the verdict and log calls under that limit (decision 2). A longer foreground call would need the shell tool's
   limit raised (`BASH_MAX_TIMEOUT_MS`), which a project cannot assume.

   The maintainer accepts one of two options at approval. This spec's rules are those of option 1; option 2 would
   change decisions 2, 3, 7 and 9 and the Tests before `/next` starts.

   - **Option 1 (this spec): foreground calls of at most 480 s.** Costs: about four calls (four turns) for the
     default 30 minutes; the flags `--started`, `--minutes` and `--no-check` carried between calls; exit 6; the slot
     term of the call's limit; and the risk of a call cut by the shell tool's 600 s (Risks).
   - **Option 2: one call in the shell tool's background mode.** The session starts the same command with the shell
     tool's `run_in_background` option. The script waits the whole configured time (its limit is the time left only:
     no 480 s and no slot term), and the session is told when it exits and reads its output then. So the session
     makes one call and no second one, which meets the issue's goal as written. What can be said from the repository:
     - The guard hook (`hooks/hooks.json`, `PreToolUse` with matcher `Bash|PowerShell`) reads only
       `tool_input.command` (`scripts/guard.sh` line 201), so it judges a background call as it judges the same
       command in the foreground. Whether `/init`'s allow rules match a background call the same way is not shown by
       the repository (unverified).
     - The refresh does not depend on the mode: `slot.sh --keep-fresh` is started by the script and stops when the
       script ends or its parent is gone (`rc_refresher`, `scripts/slot.sh` line 531). Its cap,
       `limits.minutesPerIssue` (default 180), would then be the only bound on it within one call, so a
       `review.watchChecksMinutes` above that cap lets the slot show `stalled` late in the watch (the same holds for
       `--run-check` today).
     - No nightmill skill waits this way today: no text under `skills/` names the shell tool's background mode, and `/fix all`
       (`skills/fix/batch.md`) runs its background work as background agents and forbids a take in the background.
       Option 2 would be the first background shell call of a skill; the skills would need a rule for what the
       session does while it waits (nothing but wait for the notice) and for the output it reads after the exit.
     - Unverified, not shown by the repository: whether the shell tool's 600000 ms limit applies to a background run
       (this session's own tool description names it as the limit "for a foreground command", which suggests it does
       not, but nothing in the repository states it); whether a headless `claude -p` run, such as the ones
       `scripts/drive.sh` starts, stays alive until a background call ends and its notice comes, rather than ending
       when the session ends its turn; what becomes of a background call when the session ends or is stopped; and
       whether the session's turn and token count during the wait are as small as one call.
     - What it would remove: exit 6, the flags of a later call, the 480 s limit and the risk of a cut call. What stays:
       every other exit, the verdict, the log bound, the step call first (decision 4) and the refresh.

Further:
- **The time limit of one call** (480 s, so the call ends within the tool's 10 minutes) and the 120 s taken off the
  stall threshold are this spec's numbers, not the issue's. So is the log's byte bound (16000 bytes, 500 bytes a
  line). The maintainer may set others at approval.
- **The quick-return rule** (decision 3) and **ending the watch on a rate limit or a failed call** (decision 9) are new
  behaviour that the issue implies but does not fix. The alternative would be to call again while time is left, which
  risks a loop of calls against a rate limit (#446).
- **The state is read only by the first call**, as today ("when the watch starts"). A pull request closed during a
  watch of several calls is still watched until the time is up, as today.
