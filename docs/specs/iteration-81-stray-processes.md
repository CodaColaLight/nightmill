# Iteration 81: leftover processes of earlier runs are found and reported before a run starts an agent

Status: delivered in iteration 81 (PR #429)

Story #328, epic #47 (unattended runs). A new read-only script, `scripts/strays.sh [--porcelain]`, lists the processes
that a run of this project left behind: processes whose working directory is a slot worktree, or the main checkout
when a session started them (a Claude Code ancestor, or orphaned with Claude Code's `CLAUDECODE=1` mark), that are at least 10 minutes old, and that have no slot, have outlived the step they were started in, use the
processor with no run behind them, or have run longer than a whole issue may take. Each is named with its process id,
the slot it belongs to (or none), how long it has run, its processor and memory use, why it is listed, and its command.
The script stops nothing. `scripts/room.sh` (the room check of **Parallel work**) and the text form of
`scripts/status.sh` (`/status`) show the list; the workflow skill tells a run to say it before it starts an agent and
never to stop such a process itself. Adds `scripts/strays.sh`, `scripts/lib/strays.awk` and `tests/smoke-strays.sh`;
changes `scripts/room.sh`, `scripts/status.sh`, `skills/workflow/SKILL.md`, `skills/status/SKILL.md`, `README.md`,
`.claude/CLAUDE.md` (the Layout line), `tests/smoke-room.sh`, `tests/smoke-status.sh`, `tests/check.sh`,
`tests/lint.sh` and `CHANGELOG.md`. Nothing else: no config key, no change to the slot scripts, the slot marker, the
ledger, `scripts/load.sh`, `scripts/control.sh`, the porcelain or JSON of `/status`, the dashboard or the panel.

## Story trigger and manual check

- **Not a story trigger.** No config key is added, renamed or removed (decision 6: the thresholds are constants, and
  the one project value reused is the existing `limits.minutesPerIssue`). The slot marker and the ledger are only read,
  never written, so their format does not change. No board status is read or set; the status flow and who sets a status
  do not change. **Compatible** holds: nothing the previous version reads changes.
- **Earlier rules replaced in one part, named here.** Iteration 28 (`docs/specs/iteration-28-machine-room.md`):
  decision 1, the sentence "Like the load command, the room script writes nothing and calls no slot script", becomes
  "the room script writes nothing and calls no slot script itself; it runs `scripts/strays.sh`, which reads
  `slot.sh --status --porcelain`". In "What it prints", "Standard output only, these lines and nothing else" gains the
  leftover lines of decision 8 of this spec, printed after the unavailable-measure lines and before the one result line.
  Stays: every exit code, every other line and its text, the order "unavailable lines first, then exactly one result",
  the off rule (step 4: with `parallel.roomCheck` false nothing is measured, so no leftover line either), the lint pin
  of `room.sh` (no `slot.sh`, no `kill`, no write) and iteration 28's tests (they run with an empty process fixture,
  decision 10).
- **`/status` keeps its rules.** The leftover lines are text form only, after the `capacity:` line and before the
  `check time:` line, which stays the last line (iteration 74). `--porcelain` and `--json` do not change (iteration 31
  "prints only these lines", iteration 54, and iteration 79's fields 11 and 12 of a slot record), as the check-time line
  already is text only. The exit codes of iteration 8 stay: a failed process listing never changes them.
- **The manual check applies**: `skills/workflow/SKILL.md` and `skills/status/SKILL.md` change
  (`verification.manualCheckPaths` holds `skills`). No file under `agents/` or `hooks/` changes. Steps under Tests.
- **Shells.** Bash only (decision record 0004): the change is in `.sh` and `.awk` files that run in bash on Linux and
  macOS and in Git Bash on Windows; the smoke steps are in `tests/smoke-strays.sh`, `tests/smoke-room.sh` and
  `tests/smoke-status.sh`, run by CI on Ubuntu and in Git Bash. No PowerShell file is added. The issue's "bash and
  PowerShell, with a smoke step in both" is read that way (decision 12, Left 1).

## Facts this rests on

Read and run on `be4e489` (branch `spec/81-stray-processes`, equal to `main`) on 2026-11-29, on Linux.

- **What the room check and the load command know.** `scripts/lib/load.sh` reads the whole machine's CPU and free
  memory (Linux and Git Bash from `/proc/stat` and `/proc/meminfo`, macOS from `top`, `vm_stat`, `sysctl`; another
  system: `no reading for this system (<uname -s>)`). Nothing in the plugin reads a single process except `pid_alive`
  in `slot.sh` (`kill -0 -W` in Git Bash, `/proc/<pid>`, `ps -p`).
- **The slot state.** `slot.sh --status --porcelain` prints `<n> TAB free` or a busy line: field 4 `since` (local
  time), field 6 the agent (`running`, `stalled`, `unknown`), field 9 the step (`taking` while a take runs,
  `take-died` once it has ended); iteration 79 adds fields 11 and 12, which this iteration does not read. The ledger
  `<worktrees root>/.slots/ledger.tsv` has one line per take, report and freeing: kind, UTC stamp
  `YYYY-MM-DDTHH:MM:SSZ`, slot, branch, name (the step), skill, role, and four more fields; `stages.sh` reads it directly.
  Iteration 78's refresh of a running check rewrites the marker's `reported` time and writes no ledger line.
- **The processes on this machine.** `/proc/stat` has a `btime` line; `getconf CLK_TCK` gives 100. The processes whose
  working directory is this checkout were: the maintainer's terminal shell (`/usr/bin/bash`, its parent the terminal,
  about 1.5 hours old), the Claude Code process (`claude`, whose parent is that shell), and the shells of the Bash tool
  (`/bin/bash -c source .../shell-snapshots/...`, whose parent is `claude`). A process whose starter ended
  (`( sleep 20 & )`) was given the parent `systemd` (the user's service manager, pid 2818), not pid 1.
- **The Claude Code mark.** Claude Code sets `CLAUDECODE=1` in the environment of every command it runs, and what
  those commands start inherits it: in `/proc/<pid>/environ` the Bash tool's shells and an orphaned `( sleep 30 & )`
  started from one (parent `systemd`) held `CLAUDECODE=1`; the maintainer's terminal shell and the `claude` process
  itself did not.
- **Git Bash.** Inside Git Bash, `/proc/<pid>` exists for processes Git Bash started, and a bash started by a native
  Windows process sees its parent as 1 (iteration 78, Facts). Claude Code itself is a native Windows process there and
  is not in Git Bash's `/proc`. Not run on Windows for this spec.
- **Consumers of the outputs.** `scripts/drive.sh` reads `room.sh` by `grep` of `room: waiting`, `room: call again
  with` and `room: gave up` (falling back to the last line), so extra lines before the result line change nothing for
  it. `status.sh --porcelain` is read by `dashboard.sh`; `panel.sh` reads `slot.sh` only.

## Decisions

1. **One new script, read-only, called by the room check and `/status`.** `scripts/strays.sh` lists; `room.sh` and
   `status.sh` run it as a child (`bash "$here/strays.sh" --porcelain`) and print their own lines from its porcelain.
   It is not a mode of `load.sh` (whole-machine numbers and a suggestion) and not part of `slot.sh` (a hot file that
   changes slots). It needs no allow rule of its own: the skills never call it directly (the room and status scripts,
   which have rules, do); the maintainer may run it by hand.
2. **What belongs to a run of this project (a candidate).** A process is a candidate when all of these hold:
   1. its working directory can be read and is the main checkout `M` or below it, or a slot worktree
      `R/slot-<n>` or below it (`n` matching `^[1-9][0-9]{0,2}$`), where `M` is the main checkout and `R` the worktree
      root as `slot.sh` resolves it from the config (`worktrees.root`, default `../<basename of M>-wt`, relative to
      `M`), both with symbolic links resolved (`pwd -P`). Its **place** is `slot <n>` or, for `M`, `no slot`. Other
      folders under `R` (worktrees made by hand) are not candidates. Without a `worktrees` section there are no slots.
   2. It is not the script itself, one of its ancestors (so not the room or status script, the skill's shell or the
      test that runs it) or one of its descendants (the tools it runs).
   3. It is not a Claude Code process: the basename of its command's first word, without `.exe`, is not `claude`, and
      its command line does not contain `claude-code`. A session is a run, not a leftover.
   4. It is not a zombie (state `Z`).
   5. In a slot it always belongs to a run (slots exist for nightmill's runs). In `M` it belongs to a run only on
      evidence that a run started it, one of: a Claude Code process (item 3) is among its ancestors; or it is
      **orphaned** (its parent's pid is 1, or its parent's name is `systemd`, `init` or `launchd`: the process whose
      starter ended is handed to them; Facts) **and** carries the **Claude Code mark**, the entry `CLAUDECODE=1` in its
      own environment (Facts: set for every command a session runs and inherited by what it starts). An orphan without
      the mark, or whose environment cannot be read, is not a candidate. So the maintainer's own shells, editors and
      servers in the checkout, a desktop-launched editor, a tmux server, a `nohup` server or a `launchd` child started
      outside a session, are never candidates.
3. **Leftover or slow but working.** A candidate is a **leftover** when it is at least **600 s** old and the first of
   these holds, in this order (its **reason**):
   1. `no-slot`: its place is slot `n`, and `n` is `free` in `slot.sh --status --porcelain`, is not listed there, or
      its step (field 9) is `take-died`. Text: `slot <n> is free` or `slot <n>'s take died`.
   2. `outlived-step`: its place is slot `n`, and the ledger has a line for slot `n` stamped more than **60 s** after the
      process started (a later step, a new take or a freeing). Text: `outlived its step (slot <n> recorded <name> at
      <stamp>)`, `<name>` the line's name field, or its kind when the name is empty, of the latest such line.
   3. `no-run`: its processor use is at least **10%** of one core, no Claude Code process is among its ancestors, and,
      in a slot, the slot's agent (field 6) is not `running` and its step (field 9) is not `taking`. Text: `busy with no
      run behind it`.
   4. `too-long`: its age is more than `limits.minutesPerIssue` minutes (a whole number from 1 to 1440, else 180, the
      schema default, without a note; as iteration 78 decision 2). No step of a run may last longer than the run's own
      limit. Text: `running longer than limits.minutesPerIssue (<m> min)`.

   **Slow but working** is what none of these catches: a process started in its slot's current step (no later ledger
   line), in a busy slot, with a living Claude Code ancestor or a slot whose agent is `running` (iteration 78 keeps a
   running check's slot `running`), and younger than the issue's limit. The 600 s floor keeps every short step (a
   test, a build, a smoke test) out of the list; the 60 s grace keeps a process started just before its step's report
   out of rule 2.
4. **Age, processor and memory.** Age = now − the process's start, in whole seconds; now is the clock of
   `scripts/lib/ledger.sh` (`ledger_clock`: `NIGHTMILL_CLOCK_FILE` in the tests, else `date +%s`). Processor use is
   measured, not averaged over the life: two reads of each process's CPU time **1 s** apart (one `sleep 1`), `100 ×
   Δ CPU seconds / Δ wall seconds`, rounded to a whole number (more than 100 for a process on several cores); a process
   seen in only one read is left out. Memory is the resident size in MB (10^6 bytes), or unknown.
5. **The readers, by `uname -s`, as the load library chooses them.**
   - **Linux, and Git Bash** (`MINGW*`, `MSYS*`, `CYGWIN*`): `/proc/<pid>/stat` (state, parent pid, utime + stime,
     starttime; the fields after the last `)`), `btime` of `/proc/stat`, `getconf CLK_TCK` (else 100),
     `/proc/<pid>/cwd` (a process whose directory cannot be read, for example another user's, is not looked at),
     `/proc/<pid>/cmdline` (NULs as spaces; empty: `[<name>]` from `/proc/<pid>/stat`), `VmRSS` of
     `/proc/<pid>/status` (absent: memory unknown), the mark from `/proc/<pid>/environ` (an entry exactly
     `CLAUDECODE=1`; unreadable: no mark), read only for an orphan in `M`. Δ wall from the first field of `/proc/uptime`.
   - **macOS** (`Darwin`): `ps -A -o pid= -o ppid= -o state= -o etime= -o time= -o rss= -o command=` twice, the start
     as `date +%s` − elapsed; the working directories from one `lsof -a -d cwd -F pn` call; the mark from one
     `ps -E -ww -o pid= -o command=` call (a word exactly `CLAUDECODE=1` after the command; a process it does not show:
     no mark; when it does not show the script's own environment, a `PATH=` word, no mark can be read: unavailable,
     #588). Δ wall 1 s.
   - **Unavailable**, with the reason: `/proc cannot be read` (Linux, Git Bash: no `btime` or no `/proc/self/stat`),
     `ps gave no process list`, `lsof gave no working directories` (macOS: missing or failing), `ps -E shows no process
     environment, so the CLAUDECODE=1 mark cannot be read` (macOS), `no reading for this
     system (<uname -s>)` (another system). Then nothing is listed and the script says so (exit 1).
   - **Git Bash sees less**, and the script says so: only processes Git Bash knows are seen, and a process started by
     Claude Code (a native Windows program) has the parent 1 and carries the mark, so in `M` it counts as orphaned and
     rule 3 can list a busy process whose session is alive. The text form prints one note line there (decision 7).
6. **No new config key.** The 600 s floor, the 60 s grace, the 10% busy line, the 1 s window and the five lines shown
   by room and status are constants of the method, like iteration 24's 80% and iteration 28's 3 samples: the list
   never holds or stops anything, so a threshold that fits a project badly costs a line, not a start. The one value a
   project sets, how long a run may take, is the existing `limits.minutesPerIssue`. A key can come with a later story
   when a project needs one.
7. **The script's output.** `strays.sh [--porcelain]`; anything else prints `usage: strays.sh [--porcelain]` on
   standard error, exit 2. The config is found and read as `room.sh` reads it (`stray:` for `room:` in the messages;
   exit 2). `slot.sh --status --porcelain` is called only with a `worktrees` section; when it fails: `stray: slot.sh
   failed: <its standard error on one line>`, exit 2. A command is cleaned (each C0 control character and DEL
   removed, each run of spaces one space) and cut to 80 characters with `...`. Leftovers are ordered by processor use,
   highest first, then age, oldest first, then pid. The **body** of a leftover is
   `<pid>, <place>, running <age>, CPU <c>%, memory <m> MB, <reason text>: <command>`, `<age>` in `ledger_duration`
   form (`6h12m`), `memory unknown` instead of `memory <m> MB` when unknown.

   | Case | Text form (standard output) | Porcelain | Exit |
   |---|---|---|---|
   | none | `stray: none (<k> processes of this project looked at)` | `checked TAB <k>` | 0 |
   | some | one `stray: process <body>` per leftover, then `stray: <j> leftover; nothing was stopped (the maintainer decides)` | `checked TAB <k>`, then per leftover `stray TAB <pid> TAB <n or empty> TAB <age s> TAB <cpu> TAB <MB or -> TAB <reason key> TAB <command>` | 0 |
   | unavailable | `stray: not checked: unavailable (<reason>)` | `unavailable TAB <reason>` | 1 |

   `<k>` counts the candidates of decision 2. On Git Bash the text form adds, first, `stray: note: Git Bash shows only
   processes it started, and a process started by Claude Code shows the parent 1` (no porcelain form). Every
   porcelain line ends with LF; the command is the last field and holds no tab. Exit 2 as above.
8. **The room check shows the list; it never holds a start.** After the unavailable-measure lines and before the one
   result line, `room.sh` prints, from `strays.sh --porcelain`: one `room: leftover process <body>` per leftover, at
   most five, then `room: and <j> more leftover processes (bash scripts/strays.sh lists them)` when there are more;
   for exit 1 `room: leftover processes not checked: unavailable (<reason>)`; for exit 2 or a script that cannot run
   `room: leftover processes not checked: <its standard error on one line>`; for an empty list nothing. Every call
   prints them, `--since` calls too. The exit code of `room.sh` is never changed by them, and with `parallel.roomCheck`
   false `strays.sh` is not run.
9. **`/status` shows the list in its text form.** After the `capacity:` line (or, without `worktrees`, after the last
   line of the table) and before the `check time:` line: `leftover: process <body>`, at most five, then `leftover: and
   <j> more (bash scripts/strays.sh lists them)`; `leftover: not checked: unavailable (<reason>)`; `leftover: not
   checked: <standard error on one line>`; nothing for an empty list. `--porcelain`, `--json` and `--budget` do not
   run `strays.sh`. A run of `/status` takes about one second longer.
10. **A fixture for the tests.** `NIGHTMILL_PROCS_FIXTURE` names a file read instead of both reads (no sleep): lines
    `<pid> TAB <ppid> TAB <start, seconds since 1970> TAB <cpu> TAB <MB or -> TAB <state> TAB <mark: 1, 0 or -> TAB
    <cwd> TAB <command>` (`1` the Claude Code mark, `0` none, `-` an environment that cannot be read),
    `#` lines and empty lines skipped; or one line `unavailable TAB <reason>`. A missing or unreadable file, or a line
    of another form, is `stray: cannot read NIGHTMILL_PROCS_FIXTURE: <path>` or `stray: NIGHTMILL_PROCS_FIXTURE line
    <n> is not a process record` on standard error, exit 2.
    An empty file is a machine with no process of the project. `tests/smoke-room.sh` and `tests/smoke-status.sh` set
    it to an empty file for their existing cases, so those stay byte for byte as written.
11. **A stop is never the script's or the skill's.** No script of this iteration stops, signals or renices a process;
    the lint pins it (Tests). The workflow skill says: never stop a leftover on your own; the maintainer decides, and a
    stop is a separate step, only when the maintainer asks for it by process id and confirms that id before it runs.
12. **"Both shells" is bash only.** The issue ticks the invariant as it read before decision record 0004; the
    project's invariant is now **Bash only** (iteration 65). The criterion is met by one bash script that runs on
    Linux, macOS and in Git Bash, smoke-tested in CI on Ubuntu and in Git Bash; no PowerShell file is added.

## The skills

`skills/workflow/SKILL.md`, **Parallel work**, the bullet **Room on the machine**: one sentence before "The check never
changes the agent limit, stops an agent or releases a slot; `parallel.roomCheck` false turns it off.", with each
pinned phrase on one line:

```markdown
  A `room: leftover process` line names a process an earlier run left behind (`scripts/strays.sh`): say it before
  that start, once per run for each process id, and go on; never stop it on your own: the maintainer decides,
  and a stop is a separate step, only when the maintainer asks for it by process id and confirms that id before it runs.
```

The `room: leftover processes not checked` line is said once per run, like the other `not checked` lines.
`skills/status/SKILL.md`, in item 2 of the three lines, at its end: "A `leftover:` line is a process an earlier run left
behind: the maintainer decides whether to stop it; say so and stop nothing." Nothing else in the skills changes.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A script lists processes that a run of this project started and that have run far longer than their step or use the processor with no slot or run behind them | decisions 1, 2, 3, 5 |
| 2 | The list says what each process is, how long it has run, its processor and memory use, and which slot, if any | decisions 4, 7 |
| 3 | The room check and `/status` show the list; when not empty, a run says so before it starts an agent | decisions 8, 9; The skills |
| 4 | The script only reports; it stops nothing; a stop is a separate, confirmed step | decision 11; The skills |
| 5 | It works in bash and PowerShell with a smoke step in both, and says plainly when the system cannot give the data | decisions 5, 7, 12; Tests |

## Tests

New `tests/smoke-strays.sh`, a step `add bash smoke-strays.sh` in the step list of `tests/check.sh` (name order, no
mark, so CI runs it on Ubuntu and in Git Bash) and two map lines, `map scripts/strays.* <steps>` and
`map scripts/lib/strays.awk <steps>`, `<steps>` being
`smoke-strays.sh,smoke-room.sh,smoke-status.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh`
(the last three as on the `scripts/room.*` line). Each case builds a throwaway repository with a
`.claude/nightmill.json` (`worktrees` root `../wt`, slots 2), the folders `wt/slot-1` and `wt/slot-2`, markers written
as `tests/smoke-status.sh` writes them, a ledger file, `NIGHTMILL_NOW` and `NIGHTMILL_CLOCK_FILE` set to the same time.

- Criterion 1, **real processes** (the issue's verification): the test starts, in `wt/slot-1` (slot 1 free), a busy
  loop `bash -c 'while :; do :; done'`, the same loop in a folder outside the project, and, in the repository's root
  `M`, the loop twice detached so that its starter ends (`( ... & )`), once with `CLAUDECODE=1` in its environment and
  once with `CLAUDECODE` removed (`env -u CLAUDECODE`); it runs `true` there and lets it end. With the real clock: exit
  0, `stray: none (...)`, no loop listed (younger than 600 s). With the clock file at now + 3600: exactly two
  `stray: process` lines (ages within 5 s of `1h00m`): `<pid of the slot loop>, slot 1, ...`, reason `slot 1 is free`,
  and `<pid of the marked loop>, no slot, ...`, reason `busy with no run behind it`, both with command `bash -c while :;
  do :; done`; the unmarked loop in `M` (the maintainer's own detached process), the outside loop, the ended process,
  the test's own shell and the script's own processes are not listed. The test stops its loops itself. On Linux and Git Bash the
  case requires the find; on another system it accepts the `not checked: unavailable` line with exit 1.
- Criterion 1, **the rules** (fixture): rule 1 with a free slot and with `take-died`; rule 2 with a ledger line 61 s
  after the start (listed, `recorded implement at <stamp>`) and 60 s (not listed); rule 3 at CPU 10 (listed) and 9
  (not), with a stalled slot, not with a `running` slot or a `taking` step, and not with a fixture `claude` ancestor;
  rule 4 at 181 min with no `limits` (listed) and 180 (not), and with `minutesPerIssue` 1440, `0` and `"x"` (the last
  two as 180); age 599 never listed, 600 listed; in `M`: a busy orphan with mark `1` (parent 1, parent named
  `systemd`, parent named `launchd`) is listed, the same orphan with mark `0` or `-` is not looked at (not counted in
  `<k>`), even at an age over the issue's limit; a child of a fixture `claude` process is a candidate; a child of a
  fixture `bash` whose parent is a terminal is not looked at, with mark `1` too; a `claude` and a
  `node .../claude-code/cli.js` process are never listed; a zombie is not; a folder under `wt` that is not
  `slot-<n>` is not; the order of three leftovers; the first matching reason only.
- Criterion 2: the body's fields, `memory unknown` for `-`, the cleaned and cut command (a tab, an escape and 100
  characters), the porcelain lines and their eight fields, `checked TAB <k>`.
- Criterion 3: `tests/smoke-room.sh` gets a case with a fixture of seven leftovers on the **ok** readings: five
  `room: leftover process` lines and the `and 2 more` line before `room: yes: ...`, exit 0; on **short** they come
  before the waiting lines, exit 1; an `unavailable` fixture gives the not-checked line, exit 0; a missing fixture file
  gives `room: leftover processes not checked: stray: cannot read ...`, exit 0; `roomCheck` false prints only the off
  line. `tests/smoke-status.sh` gets a case on scenario `a` with one leftover: the `leftover: process` line after the
  `capacity:` line and before the `check time:` line, `--porcelain` and `--json` equal to the expected files, exit 0;
  and an `unavailable` fixture: the not-checked line, exit 0.
- Criterion 4: `tests/lint.sh`, new section `== strays is wired`: `scripts/strays.sh`, `scripts/lib/strays.awk` and
  `tests/smoke-strays.sh` exist; outside comment lines neither script file contains a `kill`, `pkill`, `killall`,
  `renice`, `taskkill` or `Stop-Process` command, a `gh` call, or `--take`, `--release`, `--abandon`, `--reap`,
  `--report`, `--run-check`, `--slot-count`, `--agent-limit`, `--clear`; `room.sh` and `status.sh` contain
  `strays.sh`; the workflow skill contains `room: leftover process` and `a stop is a separate step`; the README
  contains `strays.sh`. The smoke test checks that the processes it started still run after each call.
- Criterion 5: the real-process case runs on Ubuntu and in Git Bash in CI; the `unavailable` fixture, the Git Bash
  note (asserted only where `uname -s` is `MINGW*`, `MSYS*` or `CYGWIN*`), usage errors (`--x`, `--porcelain x`) and
  config errors (outside a checkout, no config) exit as decision 7 says.

**Manual check** (the skills change): in a test project with the plugin from this checkout, start a busy loop in a slot
worktree that is free, wait 10 minutes, run `/next` on an Approved story: before the take it says the `room: leftover process` line once and goes on, and does not stop it; run
`/status`: the `leftover:` line, and the skill names the maintainer as the one who decides. Stop the loop by hand.

## Files touched

- `scripts/strays.sh` (new): arguments, config, readers, the call of `slot.sh --status --porcelain`, the ledger read,
  output; header with the rules and a pointer to this spec.
- `scripts/lib/strays.awk` (new): the candidate and leftover rules, the order, the cleaning of the command.
- `scripts/room.sh`: runs `strays.sh --porcelain` after the measurement and prints the lines of decision 8; header.
- `scripts/status.sh`: runs `strays.sh --porcelain` in the text form and prints the lines of decision 9; header.
- `skills/workflow/SKILL.md`, `skills/status/SKILL.md`: the sentences of The skills.
- `README.md`: a row in "What is in the plugin" (`scripts/strays.sh` | Read-only: lists the processes earlier runs
  left behind in the checkout or a slot, for the room check and `/status`. Stops nothing.); in "Room for one more
  agent" one paragraph on the leftover lines (what is listed, the four reasons, that nothing is stopped and the
  maintainer decides, what macOS and Git Bash need and show); "Developing nightmill": `bash tests/smoke-strays.sh`.
- `.claude/CLAUDE.md`: `strays` in the Layout line of `scripts`.
- `tests/smoke-strays.sh` (new); `tests/smoke-room.sh`, `tests/smoke-status.sh` (the empty fixture and the new cases);
  `tests/check.sh` (the step and the map lines); `tests/lint.sh` (the new section).
- `CHANGELOG.md`, under `Unreleased`: `- Iteration 81 (#328): leftover processes of earlier runs are found and
  reported before a run starts an agent. The new read-only scripts/strays.sh lists processes in a slot worktree, or in
  the main checkout when a session started them (CLAUDECODE=1 in their environment), that are at least 10 minutes old and whose slot is free, that outlived their step in the slot ledger,
  that use 10% of a core or more with no run behind them, or that run longer than limits.minutesPerIssue, with pid,
  slot, age, CPU, memory and command; room.sh and /status show them, the workflow skill says them before a start, and
  nothing is ever stopped (the maintainer decides). Linux and Git Bash read /proc, macOS ps and lsof; elsewhere it says
  it cannot check. No config key.`

## Risks

- **A working process is listed.** On Git Bash a busy process in the checkout whose session is alive shows `busy with
  no run behind it` (decision 5); a long helper that a skill deliberately keeps across steps in a slot shows
  `outlived its step`; a server the maintainer asked a session to start detached in the checkout carries the mark and
  is listed once it is old or busy enough. Limit: the list only reports, holds no start and stops nothing, and the Git
  Bash note says it.
- **A leftover is missed.** An idle orphan in the checkout younger than `limits.minutesPerIssue` (1440 min in this
  repository), an orphan in the checkout without the mark (a check the maintainer ran by hand in a terminal, a process
  that cleared its environment, or one whose environment cannot be read, as macOS may refuse), a process of another
  user, a native Windows process Git Bash did not start, or a process that changed its working directory out of the
  project. The issue's case (a busy process left by an earlier step in a slot) is
  caught by rules 1 to 3.
- **Readers not run here.** The Git Bash and macOS readers, the mark among them (`/proc/<pid>/environ` in Git Bash,
  `ps -E` on macOS), were not run for this spec (Facts). CI's Git Bash job runs the real-process case; macOS has no CI, and a reader that fails there says `not checked`, which changes nothing else.
- **Time.** Each room check and each `/status` text run takes about one second more (the window); a room call stays
  well under the two-minute limit of iteration 28 decision 2.

## Size estimate

L: `strays.sh` about 170 lines and `strays.awk` about 110, `room.sh` and `status.sh` about 40, skills 5, README 15,
`smoke-strays.sh` about 230, `smoke-room.sh` and `smoke-status.sh` about 50, lint 25, check.sh 3, CLAUDE.md and
CHANGELOG 3: about 650 changed lines.

## Not done

- No stop, signal, renice or cleanup of any process, automatic or offered as a command; no stop hint in the output.
- No change to the room check's exit codes or waiting: a leftover never holds a start; and no leftover line when
  `parallel.roomCheck` is false.
- No leftover in the porcelain or JSON of `/status`, on the dashboard, in the panel, in `scripts/load.sh` or in
  `/control`; `/control`'s and the load command's numbers stay whole-machine numbers.
- No leftover line from `scripts/drive.sh` itself; the skills a step runs say them.
- Processes outside the main checkout and the slot worktrees (worktrees made by hand, other projects), the
  maintainer's own processes in the checkout (no living Claude Code ancestor and, orphaned, no Claude Code mark), and
  other users' processes.
- No config key, no new slot marker key or ledger line, and no fix in the tools that left a process behind.

## Left

1. **Both shells.** The issue asks for bash and PowerShell with a smoke step in both; decision record 0004 and the
   invariant **Bash only** allow no new PowerShell file, so the spec reads it as bash on Linux, macOS and Git Bash
   (decision 12). The maintainer confirms that reading.
2. **`roomCheck` false hides the leftover lines from a run**, because iteration 28 makes the off switch measure
   nothing; `/status` still shows them. If the maintainer wants them said with the room check off, that is a one-line
   change of decision 8.
3. **The checkout under a live session** is judged only by `limits.minutesPerIssue` (rule 4), so in this repository a
   busy helper left by a live session in the main checkout shows only after 24 hours; in a slot rules 1 to 3 apply.
   A separate threshold would be a config key (a story trigger), which this spec does not add.
