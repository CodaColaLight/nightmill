# Iteration 130: scripts make fewer GitHub calls and report a rate limit in one plain line

Status: draft, awaiting approval (#446)

Story #446 of epic #107 (quality of what exists). Three changes, in three pull requests. First, `scripts/lib/gh.sh`
learns to recognise a rate-limit answer of `gh` and to turn it into one line with the time the limit resets, and
`scripts/status.sh` and `scripts/gate.sh` print that line and make no further call. Second, `status.sh` no longer
calls `gh project view`: its paged GraphQL query finds the board by owner and number, as `scripts/history.sh` already
does, so every render of `/status` and of the dashboard makes one call fewer. The dashboard's default refresh goes from
60 to 300 seconds, and while GitHub is rate-limiting it rewrites the page from the slots alone and calls nothing until
the limit resets. Third, the gate keeps its answer for an issue's epic and the epic's label `paused` for at most
`limits.epicCacheSeconds` (new key, default 300) in `<worktrees.root>/.slots/cache/`, so the gate calls of one run
share one answer. Files that change: `scripts/lib/gh.sh`, `scripts/status.sh`, `scripts/lib/status.awk`,
`scripts/dashboard.sh`, `scripts/gate.sh`, `skills/workflow/parallel.md`, `schema/nightmill.schema.json`,
`templates/nightmill.example.json`, `README.md`, `CHANGELOG.md`, `tests/lint.sh`, `tests/smoke-status.sh`,
`tests/smoke-dashboard.sh`, `tests/smoke-gate.sh`, the other tests whose fake `gh` answers `status.sh`'s board query
(`tests/smoke-flow.sh`, `tests/test-status-controls.sh`, `tests/test-gh-timeout.sh`, `tests/test-lib-low-defects.sh`,
`tests/test-mktemp-template.sh`) or runs the gate with `--issue` against an answer that changes between calls, and the
fixtures listed under Files touched.

## Story trigger and manual check

- **A story trigger: a new config key**, `limits.epicCacheSeconds` (pull request 3). A changed default of an existing
  key (`worktrees.dashboardRefreshSeconds`, 60 to 300, pull request 2) is not on the list, and the key keeps its name,
  type and range. The status flow and who sets a status do not change. The slot marker format does not change: the
  cache folder `<root>/.slots/cache/` holds no marker, and `slot.sh` reads only `slot-*.json` there.
- **The manual check applies to pull request 3 only**: it changes `skills/workflow/parallel.md` (one sentence about
  what the gate reads and writes). Pull requests 1 and 2 change no path under `skills`, `agents` or `hooks`.
- **Shells**: bash only (decision record 0004). Every changed script runs in bash on Linux, in bash 3.2 on macOS and in
  Git Bash on Windows: no `${v,,}` and no `declare -A`; the case-insensitive match goes through `grep -i` or awk's
  `tolower`. No PowerShell file is added or changed.
- **Smoke steps**: `tests/smoke-status.sh` (status.sh and lib/gh.sh), `tests/smoke-dashboard.sh` (dashboard.sh) and
  `tests/smoke-gate.sh` (gate.sh) each gain a section; the fake `gh` of each counts its calls (iteration 98's log) and
  can answer with a rate-limit message.

## Facts this rests on

Read on `spec/130-fewer-github-calls` at a5f738d (equal to `main`), on 2026-12-24. GitHub was read twice and changed
nothing.

- **The calls of one render today.** `status.sh` makes, in this order, `gh project item-list` (`--limit 200`),
  `gh pr list --state all --limit 100`, `gh project view` (only to learn the project's node id) and one
  `gh api graphql` per page of 100 board items (at most 20 pages). The text form adds `retro.sh`'s
  `gh pr list --state merged`. For scenario `a` of `tests/fixtures/status/` the logs are
  `tests/fixtures/status/a/expected-gh.txt` (porcelain and JSON: 4 calls) and `expected-gh-text.txt` (text: 5 calls).
  `dashboard.sh` runs `status.sh --porcelain` once per render and calls `gh` itself never.
- **The board can be found without its node id.** `scripts/history.sh` asks
  `repositoryOwner(login: $o) { ... on ProjectV2Owner { projectV2(number: $n) { items(first: 100, after: $after) ... } } }`
  with `-f o=<owner> -F n=<number>` and reads `data.repositoryOwner.projectV2.items`. Run once against this
  repository's board (a user account), the query answered with the project's id and its items.
- **`gh api rate_limit`** answers `resources.core` and `resources.graphql`, each with `limit`, `remaining`, `reset`
  (seconds since 1970) and `used`; seen: `"graphql":{"limit":5000,"remaining":4460,"reset":1798144914,"used":540}`.
  GitHub's documentation says a call of this endpoint does not count against the primary rate limit, and that after a
  secondary limit without a `retry-after` header a client waits at least one minute. `gh` does not print response
  headers on an error, so a script never sees `retry-after`.
- **The texts of a limit.** The story saw `API rate limit already exceeded` on `gh project item-list`, `gh pr list`
  and `gh issue list` while the hourly count still had thousands left: a secondary (burst) limit. GitHub's texts are
  `API rate limit exceeded for user ID <n>.` and `API rate limit already exceeded for user ID <n>.` (primary),
  `You have exceeded a secondary rate limit` (secondary) and HTTP status 429; `gh` prints them on standard error after
  `GraphQL: ` or `HTTP 403: ` / `HTTP 429: ` and exits 1.
- **The gate asks GitHub once per call with `--issue`**: one `gh api graphql` for the issue's parent and its labels;
  the label `paused` on the parent stops with exit 4. The workflow skill runs the gate at seven kinds of points
  (`skills/workflow/parallel.md`, **The pause and the limits**), most of them with `--issue`, so one story run calls it
  dozens of times. `limits.paused` is read from the base branch's config through git, never from GitHub.
  `skills/workflow/parallel.md` says the gate "writes only the launch's line in the slots' record (#534)".
- **What the gate may write** is fixed by iteration 53 decision 3 ("Writes nothing"), as amended by iteration 107
  decision 5: "writes nothing but, with `--role` and `--model`, the one `launch` line"; `tests/smoke-gate.sh` checks
  after every call that the tree, the record and the refs are unchanged.
- **The gate's clock** is `ledger_clock` of `scripts/lib/ledger.sh` (`NIGHTMILL_CLOCK_FILE` moves it in the tests);
  `ledger_stamp` and `ledger_epoch` turn seconds into `YYYY-MM-DDTHH:MM:SSZ` and back without `date -d` or `date -r`.
  `status.sh` and the dashboard use `NIGHTMILL_NOW`.
- **Iteration 31, decision 8** set `worktrees.dashboardRefreshSeconds` to default 60, range 10 to 3600, because each
  render makes four or more calls; `tests/lint.sh` pins the default 60 in the schema and the example config.
- **`<worktrees.root>/.slots/`** is outside every checkout by default (`../<repo>-wt`), shared by every worktree and
  session of the project, never committed, and already holds `ledger.tsv`, `capacity.json` and the check logs.

## Decisions

**1. The limit is recognised by its text, after a failed call.** `gh_rate_limited <file>` succeeds when the file
(a failed call's standard error) contains, ignoring case, `rate limit` together with `exceeded`, or contains
`HTTP 429`. It is asked only after a call that failed; a timeout of `gh_call` (exit 124, `no answer from ...`) never
matches. The texts are GitHub's, so a match on them catches the primary and the secondary limit alike, with no extra
call.

**2. The reset time comes from one call of `gh api rate_limit`, else one minute.** After a match the script makes
exactly one `gh_call api rate_limit` (it does not count against the primary limit) and picks, in this order: the
GraphQL limit when `resources.graphql.remaining` is 0 (its `reset`); the REST limit when `resources.core.remaining`
is 0 (its `reset`); otherwise a secondary limit, reset now + 60 s (GitHub's rule without `retry-after`). When that call
fails, or a `remaining` or `reset` it needs is not a whole number of at most 12 digits, the reset is now + 60 s. A
reset that is not later than now becomes now + 60 s. The script never calls `rate_limit` a second time and never
repeats the call that was refused.

**3. A limit still stops the step; it is said plainly.** The gate cannot tell whether an epic is paused without an
answer, so a rate-limited gate call still ends with exit 2 (`cannot check`), as any failed read does today, and
`status.sh` still ends with exit 2. What changes is the line: the limit, its kind and the reset time instead of `gh`'s
raw error. No script waits or retries, except the dashboard's loop, which already repeats on a timer (decision 6).
Exit codes do not change, so `scripts/step.sh`, `scripts/drive.sh` and the skills read them as before.

**4. `status.sh` finds the board by owner and number.** The age query becomes the form `history.sh` uses, and
`gh project view` is dropped. It saves one call on every render without a cache, so no answer can be stale. The other
calls (`item-list`, `pr list`, the pages) stay: folding the item list into the GraphQL query would save more but would
change how `status.awk` reads every item (Not done).

**5. The dashboard's default refresh is 300 seconds.** This replaces the default 60 of iteration 31's decision 8; the
range stays 10 to 3600. A page that is five minutes old is fresh enough for a slot that counts as stalled after 30
minutes (`worktrees.stalledAfterMinutes`), and it makes a fifth of the renders. A project that set its own value
keeps it.

**6. While GitHub is rate-limiting, the dashboard reads only the slots.** After a render whose `status.sh` failed with
the rate-limit line, the dashboard keeps the reset time, and every render before it skips `status.sh` and reads the
slots with `slot.sh --status --porcelain` (no network), as a failed render does today (iteration 31, decision 6). The
page goes on being rewritten every interval, so it never shows "Out of date" because of a limit, and it says when the
board is read again. The first render at or after the reset runs `status.sh` again. `--once` keeps nothing.

**7. The gate keeps one answer per issue for at most `limits.epicCacheSeconds` seconds, default 300.** The answer
(the epic's number, or none, and whether it has the label `paused`) is reused while it is younger than the window; a
label set on GitHub therefore stops a run at its first gate call after the answer is that old, never later. 300 s is
shorter than most steps of a run and still lets the many gate calls of one step and its neighbours share one answer.
0 turns the cache off. The key is under `limits` because the gate reads it with the other limits, from the base branch
only. A value outside 0 to 3600 stops the gate with exit 2, as every other `limits` value does.

**8. The cache lives in `<root>/.slots/cache/`, and only there.** `<root>` is the gate's `worktrees.root` (resolved
as today). The folder is outside the repository's tree, shared by every worktree and session of the project (so the
driver, the skills and the step calls share one answer), and owned by the user, not a shared temporary folder another
user could write into. Without the folder `<root>/.slots` the gate asks GitHub every time and writes nothing, as today.
Only an answer that was read successfully is kept: a failed, timed-out or rate-limited read is never cached, and an
answer is never used past its window, not even when GitHub is rate-limiting.

This amends iteration 53 decision 3, as already amended by iteration 107 decision 5, in one more point: "writes nothing
but, with `--role` and `--model`, the one `launch` line" becomes "writes nothing but, with `--role` and `--model`, the
one `launch` line, and, with `--issue` and a window above 0, the one cache file `epic-of-<n>.tsv` of this decision".
Nothing else of what the gate writes changes: it changes nothing on GitHub, in the working tree or in the refs, and the
cache file is not in the slots' record (`ledger.tsv`), which gets no new line. `tests/smoke-gate.sh`'s check after
every call keeps the tree, the record and the refs, and allows only that file under `<root>/.slots/cache/` (Tests).

## The rate-limit line

`scripts/lib/gh.sh` gains two functions; `json.awk` is found beside `gh.sh`, and `lib/ledger.sh` must be sourced
first (`status.sh`, `gate.sh` and `dashboard.sh` source it).

- `gh_rate_limited FILE`: exit 0 when FILE matches decision 1, else 1. No call, no output.
- `gh_rate_line NOW` (NOW: seconds since 1970, the caller's clock): makes the one call of decision 2, then sets
  `GH_RATE_RESET` (seconds since 1970) and `GH_RATE_TEXT`, and writes nothing.

`GH_RATE_TEXT` is exactly `GitHub rate limit exceeded (<kind>); it resets at <stamp>, in <m> min`, where `<stamp>` is
`ledger_stamp GH_RATE_RESET` (UTC, `YYYY-MM-DDTHH:MM:SSZ`), `<m>` is `(GH_RATE_RESET - NOW + 59) / 60` in whole
numbers, at least 1, and `<kind>` is one of:

| Case (decision 2) | `<kind>` |
|---|---|
| `graphql.remaining` 0 | `the GraphQL limit` |
| `core.remaining` 0 | `the REST limit` |
| neither is 0 | `a secondary limit; GitHub names no time, 60 s assumed` |
| the call failed or gave no usable numbers | `the reset time could not be read; 60 s assumed` |

**In `status.sh`**: the clock (`NIGHTMILL_NOW`, else `date +%s`) is read before the first `gh` call. When a call of
`run` fails and `gh_rate_limited` matches its error, `status.sh` calls `gh_rate_line` and ends with exit 2 and the
one line `status.sh: <what>: <GH_RATE_TEXT>` on standard error, `<what>` being the name `run` already uses
(`gh project item-list`, `gh pr list`, `gh api graphql`); nothing on standard output. Example, for `NIGHTMILL_NOW`
1793880000 and a GraphQL reset of 1793880720:
`status.sh: gh api graphql: GitHub rate limit exceeded (the GraphQL limit); it resets at 2026-11-05T12:12:00Z, in 12 min`.
Every other failure keeps today's line (`status.sh: <what> failed: <error>`). `retro.sh`, run by the text form, is not
changed.

**In `gate.sh`**: when the epic query fails and its error matches, the gate calls `gh_rate_line` with `ledger_s` of
`ledger_clock` and ends as today with exit 2 and
`gate: cannot check: the epic of #<n> could not be read: <GH_RATE_TEXT>`. `scripts/step.sh` passes that reason on
unchanged (`Stopped: the gate could not check the pause and the limits: the epic of #<n> could not be read: GitHub rate
limit exceeded (...); it resets at ..., in <m> min. Nothing more was started.`).

## `status.sh` without `gh project view`

- The page query becomes
  `query($o: String!, $n: Int!, $after: String) { repositoryOwner(login: $o) { ... on ProjectV2Owner { projectV2(number: $n) { items(first: 100, after: $after) { pageInfo { hasNextPage endCursor } nodes { createdAt content { ... on Issue { number timelineItems(last: 1, itemTypes: [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT]) { nodes { ... on ProjectV2ItemStatusChangedEvent { createdAt } } } } } } } } } } }`,
  called as `gh_call api graphql -f query=<q> -f o=<owner> -F n=<projectNumber>` and, from page 2 on, `-f after=<cursor>`.
  The node selection is today's, unchanged.
- `hasNextPage` and `endCursor` are read at `data.repositoryOwner.projectV2.items.pageInfo.*`, and `status.awk`'s
  `load_ages` reads the nodes at `data.repositoryOwner.projectV2.items.nodes[<i>]` (the prefix only changes).
- A page whose flat form has no `data.repositoryOwner.projectV2.items` object (an owner without that project) ends
  the script with exit 2 and `status.sh: gh api graphql did not give the items of project <n> of <owner>`, which
  replaces `gh project view did not give the project id`.
- The order of the calls becomes `project item-list`, `pr list`, then the pages; at most 20 pages, as today.
- Calls per render: porcelain and JSON 2 + pages (today 3 + pages); the text form 3 + pages (today 4 + pages).
  Scenario `a`: 3 and 4 (today 4 and 5). The output of every form does not change byte for byte.

## The dashboard

- `every` defaults to 300; the warning becomes
  `dashboard: worktrees.dashboardRefreshSeconds must be a whole number from 10 to 3600; using 300`.
- **The wait (decision 6).** After a render whose `status.sh` exited non-zero and whose first non-empty line of
  standard error matches `^status\.sh: .*GitHub rate limit exceeded \(.*\); it resets at
  ([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z), in [0-9]+ min$`, the dashboard sets `until` to
  `ledger_epoch` of that stamp. A render whose wait clock is earlier than `until` does not run `status.sh`; it takes the
  failed path of iteration 31 ("One render", step 3) with the reason
  `status.sh: not run: GitHub rate limit exceeded; the board is read again after <stamp>`, so the page shows
  `unknown: the board could not be read (status.sh: not run: ...)` and the slots in fallback form. A render whose
  clock is at or after `until` clears it and runs `status.sh`. `lib/dashboard.awk` does not change.
- **The wait clock**: `NIGHTMILL_NOW` when set, else `date +%s`, read at the start of each render.
- **For the tests**, `NIGHTMILL_DASHBOARD_RENDERS=<k>` (a whole number from 1 to 99; any other value is ignored, as
  if unset) makes the loop end with exit 0 after its k-th render, with no sleep; the wait clock of render `r` is then
  the start's clock plus `(r - 1) * every`. The header comment names it beside `NIGHTMILL_NOW`. Without it nothing
  about the loop changes.
- `--once` renders once and keeps no wait.

## The gate's cache

- **The window**: `limits.epicCacheSeconds` of the base branch's config through `whole epicCacheSeconds 0 3600 300`;
  another value ends with exit 2 and
  `gate: cannot check: limits.epicCacheSeconds must be a whole number from 0 to 3600, got <value>`, checked with the
  other `limits` values (before the project pause).
- **The file**: `<root>/.slots/cache/epic-of-<n>.tsv`, one line, `<asked>` TAB `<epic>` TAB `<paused>` LF:
  `<asked>` the gate's `ledger_s` when the answer came, `<epic>` the parent's number or empty, `<paused>` `1` or `0`.
- **Read**, with `--issue <n>` and a window above 0, before the query: the answer is used when the file is a regular
  file whose only line matches `^[0-9]{1,12}\t([1-9][0-9]{0,9})?\t[01]$` and `0 <= ledger_s - asked < window`.
  A used answer gives the same result as the query would (exit 4 and `gate: paused: epic #<e> has the label paused`
  when `<paused>` is 1 and `<epic>` is not empty; else on to the cost check) and makes no `gh` call. A file that is
  missing, unreadable, malformed, from the future or too old is ignored and asked again.
- **Written** only after a successful query whose JSON was read, with a window above 0 and the folder `<root>/.slots`
  present: `mkdir -p <root>/.slots/cache`, `mktemp <root>/.slots/cache/epic-of-<n>.tsv.XXXXXX`, the line, `mv -f` over
  the file. A failure of any of these is silent and changes nothing else; the gate goes on.
- With a window of 0, or without `<root>/.slots`, nothing is read or written and every call asks GitHub, as today.
- `limits.paused` (the config) is never cached; the gate reads it at every call, as today.
- The header comment of `gate.sh` names the cache, and `skills/workflow/parallel.md`, **The pause and the limits**,
  reads: "It reads `limits` only from the base branch's configuration (...), the label `paused` on the issue's epic (an
  answer at most `limits.epicCacheSeconds` old, kept in `<root>/.slots/cache/`), and the driver's run lines in the
  slots' record; it changes nothing on GitHub and writes only the launch's line in the slots' record (#534) and that
  answer (#446)."

## The config keys

- **New**, `limits.epicCacheSeconds`, in `schema/nightmill.schema.json` after `costPerIssueUsd`, on one line:
  `"epicCacheSeconds": { "type": "integer", "minimum": 0, "maximum": 3600, "default": 300, "description": "How long scripts/gate.sh reuses its answer for an issue's epic and the epic's label paused, in seconds (0 to 3600; 0 asks GitHub at every gate call). A label paused set on GitHub stops a run at its first gate call after the answer is that old. Kept in <worktrees.root>/.slots/cache/; without the folder .slots GitHub is asked every time. Another value stops the gate with exit 2. Read by scripts/gate.sh from the base branch only." }`;
  `"epicCacheSeconds": 300` after `"costPerIssueUsd": 25` in `templates/nightmill.example.json`; this repository's
  `.claude/nightmill.json` is not changed.
- **Changed default**, `worktrees.dashboardRefreshSeconds`: `"default": 300` in the schema (the rest of its line
  unchanged), `300` in the example config, and the lint's two pins (`tests/lint.sh`, the schema line and the example
  value) say 300.
- **README**: the configuration table's `limits` row gains, before "Read from the base branch only", "how long the
  gate reuses its answer for an issue's epic (`epicCacheSeconds`, default 300, 0 to 3600; 0 asks GitHub every time)";
  the `worktrees` row and the dashboard section say `(default 300)` for `dashboardRefreshSeconds`; in **Limits and the
  kill switch**, "the label is read live" becomes "the label is read from GitHub at most every
  `limits.epicCacheSeconds` seconds (default 300), so a label set on an epic stops its runs within that time"; and the
  dashboard section adds that while GitHub is rate-limiting the page shows the slots and when the board is read again.
- **Compatible**: the previous version's gate ignores `limits.epicCacheSeconds` (its validator warns `unknown key`)
  and the folder `.slots/cache/`; no key is renamed or removed.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | One render of `/status` or of the dashboard makes fewer GitHub calls than it does today, counted with a fake `gh` | Decision 4; `status.sh` without `gh project view` (scenario `a`: 3 calls instead of 4 for porcelain and JSON, 4 instead of 5 for text) |
| 2 | The gate does not ask GitHub again for an issue's epic and pause label within a short window, so the steps of one run share one answer; a pause set on GitHub still stops a run within that window | Decisions 7 and 8; The gate's cache; The config keys |
| 3 | When GitHub answers that a rate limit is exceeded, the script says so in one line with the time the limit resets and does not retry in a loop | Decisions 1 to 3; The rate-limit line |
| 4 | The dashboard's default refresh is slower, and a refresh waits while GitHub is rate-limiting instead of adding calls | Decisions 5 and 6; The dashboard |

## Tests

The fake `gh` of each smoke test logs every call (`tests/fake-gh.sh`, or the test's own log for `smoke-gate.sh`) and
gains: `GH_RATE=<first words>` (for example `api graphql`, `project item-list`): the first call whose arguments start
with those words writes `GraphQL: API rate limit already exceeded for user ID 1.` to standard error and exits 1;
`GH_RATE_FIX=<file>`: the answer of `api rate_limit` (a missing variable: `api rate_limit` fails with
`HTTP 500: boom`). The clock is `NIGHTMILL_NOW=1793880000` (2026-11-05T12:00:00Z) in `smoke-status.sh` and
`smoke-dashboard.sh`, and the clock file in `smoke-gate.sh`.

- Criterion 1: `smoke-status.sh` "== fewer calls": scenario `a` porcelain and JSON match the updated
  `tests/fixtures/status/a/expected-gh.txt` (3 lines: `project item-list`, `pr list`, the `api graphql` page with
  `-f o=acme -F n=1`), the text form matches `expected-gh-text.txt` (4 lines); no line starts with `project view`;
  every expected output file of every scenario is unchanged. A board of 250 items (three pages) makes 2 + 3 calls.
  An answer without `data.repositoryOwner.projectV2.items` ends with exit 2 and the line of "`status.sh` without
  `gh project view`". `smoke-dashboard.sh`: one `--once` render logs exactly 3 calls, none `project view`.
- Criterion 2: `smoke-gate.sh` "== the epic cache" (window 300, the default, unless named):
  - two `--issue 7` calls at T and T+299 log one `api graphql`; both print `gate: go`;
  - a call at T+300 logs a second `api graphql`;
  - the pause within the window: the answer for #7 says not paused at T, the fake then says its epic has `paused`; a
    call at T+299 gives `gate: go`, a call at T+300 exits 4 with `gate: paused: epic #<e> has the label paused`;
  - a paused answer cached at T exits 4 at T+10 without a call;
  - `#8` after `#7` asks again (one file per issue);
  - `"epicCacheSeconds": 0`: every call asks and no file appears under `.slots/cache`;
  - `-1`, `3601`, `2.5`, `"300"`, `null`, `true` stop with exit 2 and the exact line of "The gate's cache";
  - a failed answer (`GH_FAIL`) and a rate-limited one write no file, and the next call asks again;
  - a malformed file, a file whose `<asked>` is after now, and a directory in its place are ignored and asked again;
  - without the folder `.slots`, every call asks and nothing is written;
  - the file holds exactly `<T>` TAB `<epic or empty>` TAB `<0|1>` LF; no other file under `<root>/.slots` changes.
- Criterion 3:
  - `smoke-status.sh` "== rate limit": `GH_RATE='api graphql'` with a `rate_limit` answer whose GraphQL `remaining` is
    0 and `reset` 1793880720: exit 2, standard output empty, standard error exactly the example line of "The
    rate-limit line"; the log is `project item-list`, `pr list`, one `api graphql`, one `api rate_limit`, nothing
    after. `GH_RATE='project item-list'` with both `remaining` above 0: `(a secondary limit; GitHub names no time, 60 s
    assumed); it resets at 2026-11-05T12:01:00Z, in 1 min`, the log `project item-list`, `api rate_limit`. Core
    `remaining` 0: `(the REST limit)`. No `GH_RATE_FIX`: `(the reset time could not be read; 60 s assumed)`. A reset
    before now: 60 s. `GH_FAIL=1` (`HTTP 401`) keeps today's line and makes no `api rate_limit` call. Each of these in
    the porcelain, JSON and text forms.
  - `smoke-gate.sh` "== rate limit": exit 2, the exact `gate: cannot check: the epic of #7 could not be read: ...`
    line, the log `api graphql`, `api rate_limit`, nothing else.
- Criterion 4: `smoke-dashboard.sh`:
  - "== the default refresh": a config without the key gives a page with `content="300"` and the out-of-date text
    `more than 900 s` (the fixture `expected.html` is updated); the warning of a bad value ends `using 300`; the lint
    pins the default 300 in the schema and the example config.
  - "== the wait": `NIGHTMILL_DASHBOARD_RENDERS=4`, `GH_RATE='project item-list'`, a GraphQL `reset` of
    NOW + 720 and `every` 300: render 1 logs `project item-list` and `api rate_limit`; renders 2 and 3 (clock NOW + 300
    and NOW + 600) log nothing, and the page after render 3 holds
    `unknown: the board could not be read (status.sh: not run: GitHub rate limit exceeded; the board is read again after 2026-11-05T12:12:00Z)`
    and the slot table in fallback form; render 4 (NOW + 900) logs the 3 calls of a full render, and the final page is
    the page of a successful render. Exit 0.
  - with `NIGHTMILL_DASHBOARD_RENDERS=2` and no rate limit, both renders call `status.sh` (6 calls).
- Existing tests whose fake answers the old age query (`data.node.items`) are moved to the new shape; existing gate
  cases whose fake answer changes between two `--issue` calls at the same clock set `"epicCacheSeconds": 0` in their
  config or remove the cache file between the calls, so their expectations stay.
- **The manual check (pull request 3)** and the issue's own check, in a real project: `gh api rate_limit` before and
  after one `/status` shows one GraphQL call fewer than on the previous version; one `/next` step with several gate
  calls inside 5 minutes makes one epic query (the cache file's `<asked>` does not change); adding the label `paused`
  to the epic stops the run at its first gate call after the cached answer is 300 s old; the dashboard started without
  the key rewrites the page every 300 s.

## Files touched

- `scripts/lib/gh.sh`: `gh_rate_limited`, `gh_rate_line`, the header comment (PR 1).
- `scripts/status.sh`: the clock read first; `run` prints the rate-limit line (PR 1); the query by owner and number,
  no `gh project view`, the new missing-board line, the header comment (PR 2).
- `scripts/lib/status.awk`: the prefix of `load_ages` (PR 2).
- `scripts/gate.sh`: the rate-limit line (PR 1); `epicCacheSeconds`, the cache read and write, the header comment
  (PR 3).
- `scripts/dashboard.sh`: the default 300 and its warning, sourcing `lib/ledger.sh`, the wait,
  `NIGHTMILL_DASHBOARD_RENDERS`, the header comment (PR 2).
- `skills/workflow/parallel.md`: the sentence of "The gate's cache" (PR 3).
- `schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`: "The config keys" (PRs 2 and 3).
- `tests/lint.sh`: the two pins of the dashboard default (PR 2).
- `tests/smoke-status.sh`, `tests/smoke-gate.sh` (PR 1, the rate limit); `tests/smoke-status.sh`,
  `tests/smoke-dashboard.sh`, `tests/smoke-flow.sh`, `tests/test-status-controls.sh`, `tests/test-gh-timeout.sh`,
  `tests/test-lib-low-defects.sh`, `tests/test-mktemp-template.sh` as far as their fake answers or expected calls
  name `project view` or `data.node` (PR 2); `tests/smoke-gate.sh` and the gate cases of other smoke tests as
  "Tests" says (PR 3).
- Fixtures: new `rate-limit-*.json` answers under `tests/fixtures/status/` and `tests/fixtures/gate/` (or the test's
  own folder) (PR 1); the twelve `ages.json` files (`tests/fixtures/status/{a,b,c,d,e,f,g,retro,split}/`,
  `tests/fixtures/dashboard/run-stall-old-free/`, `tests/fixtures/flow/`, `tests/fixtures/status-controls/`) moved
  from `data.node.items` to `data.repositoryOwner.projectV2.items`, `tests/fixtures/status/a/expected-gh.txt` and
  `expected-gh-text.txt`, and `tests/fixtures/dashboard/run-stall-old-free/expected.html` (PR 2).
- `CHANGELOG.md`, under `Unreleased`, one bullet per pull request:
  - `- Iteration 130 (#446), part 1: when GitHub answers that a rate limit is exceeded, status.sh and gate.sh say so in one line, "GitHub rate limit exceeded (<the GraphQL limit | the REST limit | a secondary limit ...>); it resets at <time>, in <m> min", from one call of gh api rate_limit (60 s assumed when GitHub names no time), and make no further call; exit codes unchanged (scripts/lib/gh.sh gh_rate_limited, gh_rate_line).`
  - `- Iteration 130 (#446), part 2: status.sh finds the board by owner and number and no longer calls gh project view, so every /status and every dashboard render makes one GitHub call fewer; the dashboard's default refresh (worktrees.dashboardRefreshSeconds) is 300 s instead of 60, and while GitHub is rate-limiting the dashboard rewrites the page from the slots alone and calls nothing until the limit resets.`
  - `- Iteration 130 (#446), part 3: the gate reuses its answer for an issue's epic and the label paused for at most limits.epicCacheSeconds (new key, default 300, 0 to 3600, 0 off), kept in <worktrees.root>/.slots/cache/, so the gate calls of one run share one answer and a label paused set on GitHub stops a run within that time; the previous version ignores the key.`

## Pull requests

1. The rate-limit line in `lib/gh.sh`, `status.sh` and `gate.sh` (criteria 3)
2. `status.sh` without `gh project view`; the dashboard's default 300 s and its wait while rate-limited (criteria 1, 4)
3. The gate's epic cache and the key `limits.epicCacheSeconds`; closes the issue (criteria 2)

## Risks

- **A pause reaches a run later.** With the cache a label `paused` takes up to 300 s (the window) to stop a run that
  it stopped at once before. Limited by the window, by 0 turning the cache off, and by `limits.paused`, which is never
  cached.
- **Tests that change the fake answer between gate calls** silently get the cached answer and fail or, worse, pass for
  the wrong reason. Limited by the rule under Tests (window 0 or the file removed in those cases) and by the new cases
  that pin the hit and the miss.
- **A false match** on `rate limit ... exceeded` in an error that is not a limit gives the rate-limit line where the
  raw error was. The script still stops with the same exit code; only the text differs, and it costs one
  `rate_limit` call.
- **The board query by owner** fails differently from `gh project view` for a wrong owner or number (an error from
  GraphQL, or no items object); both end with exit 2 and a line naming the project.
- **Twelve fixtures change shape.** A mechanical rewrite can slip; every expected output file staying byte for byte
  the same catches it.
- **Other users of `.slots`.** A script that lists the folder could trip over `cache/`. `slot.sh` reads only
  `slot-*.json` and `strays.sh` matches `slot-*` paths; the implementer checks every reader of `.slots` once.

## Size estimate

L (more than 400 changed lines): PR 1 about 180 (gh.sh 60, status.sh and gate.sh 15, tests and fixtures 105); PR 2
about 250 (status.sh and status.awk 20, dashboard.sh 40, schema, example, README and lint 10, the twelve fixtures and
the expected files 80, tests 100); PR 3 about 170 (gate.sh 50, schema, example, README and skill 10, tests 110).
Each pull request is M.

## Not done

- `gh project item-list` stays a call of its own; folding the items into the GraphQL query would save more calls but
  changes how `status.awk` reads every item.
- No cache of the board, the pull requests or the ages between renders or between `/status` runs; what `/status` and
  the dashboard show is always read fresh.
- The other scripts that call `gh` (`retro.sh`, `step.sh`, `pick.sh`, `drive.sh`, `approval.sh`, `watch-checks.sh`
  and the rest) keep `gh`'s raw error on a limit; they can use `gh_rate_limited` and `gh_rate_line` later.
- No script waits for a reset or retries; a rate-limited gate call still stops the step (decision 3).
- The skills' repeated reads of the board, the pull requests and the issues are not changed.
- The time limits of `gh` calls (#324), the skills' own writes, the data shown, the status flow.
- No PowerShell file, no change to `lib/dashboard.awk` or to the page's template.

## Left

- The goal says a limit is reported "instead of stopping a run with an unclear error". This spec keeps the stop and
  makes the error plain (decision 3), because a gate that cannot read the epic cannot say whether the run is paused.
  If the maintainer wants a run to wait for the reset instead, that is a change to the step calls and the skills and
  needs its own story.
- Criterion 3 says "the script"; this spec gives the line to `status.sh` and `gate.sh` (and through `status.sh` to the
  dashboard), the scripts the story names. Whether every other script that calls `gh` should get it is for the
  maintainer.
- Decision 5 replaces the default of iteration 31's decision 8 (60 s) with 300 s, as the issue asks; iteration 31's
  spec is not edited.
