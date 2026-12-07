# Iteration 90: every user-facing script answers -h and --help, the gh calls have a time limit, and release --dry-run says who may push

Status: delivered in iteration 90 (PR #453)

Story #324 of epic #107 (hardening from the code review of 0.2.0; split from #140). There are three parts:

- **Help.** Each of the 19 user-facing scripts prints its usage on standard output and exits 0 when any argument is
  exactly `-h` or `--help`. It checks this before it does anything else.
- **Time limit.** Every `gh` call of a script goes through one helper in the new `scripts/lib/gh.sh`. The helper
  ends a call that has not answered within `github.ghTimeoutSeconds` (a new key, default 60). It writes a line that
  names the call and returns 124.
- **Push rights.** `release.sh --dry-run` prints one line that says whether the `gh` account may push to `origin`,
  or that it cannot tell.

The story ships in three pull requests (see Pull requests). Files that change:

- scripts: `scripts/{control,dashboard,drive,gate,history,load,models,new-worktree,panel,parts,release,render-templates,room,slot,stages,status,strays,template-board,validate-config}.sh`
  and `scripts/guard.sh`, plus the new `scripts/lib/gh.sh`;
- config docs: `schema/nightmill.schema.json` and `templates/nightmill.example.json`;
- tests: the new `tests/test-script-help.sh`, `tests/test-gh-timeout.sh` and `tests/test-gh-bounded.sh`, and
  `tests/check.sh`, `tests/lint.sh`,
  `tests/smoke-{control,dashboard,load,panel,room,release}.sh`, `tests/test-release-low-defects.sh` and
  `tests/test-release-resume.sh`;
- docs: `README.md` and `CHANGELOG.md`.

## Story trigger and manual check

- **Story trigger: yes, "a new, renamed or removed config key".** This story adds `github.ghTimeoutSeconds`
  (decision 5). It goes into the schema, the example config and the README table together. The status flow, who sets
  a status and the slot marker format do not change.
- **Manual check: does not apply.** No path under `skills/`, `agents/` or `hooks/` changes. `hooks/hooks.json` keeps
  its 30-second guard timeout; only `scripts/guard.sh` changes (decision 7).
- **Shells.** bash on Linux and macOS, and Git Bash on Windows (decision record 0004). Only bash files change, and no
  PowerShell file is added.
- **Smoke steps.** Help: the new `tests/test-script-help.sh`. Time limit: the new `tests/test-gh-timeout.sh` and
  `tests/test-gh-bounded.sh`. Push
  line: new cases in `tests/test-release-low-defects.sh`. The existing smoke files that assert the old help
  behaviour are corrected.

## Facts this rests on

Read and run on `b98cef9` ("chore: raise the check budget to 360 s ..."), the base of this branch.

- **Help today.** Each script was run with `-h` and with `--help` from a folder outside any checkout.
  - `drive`, `gate` and `history` print their usage on standard output and exit 0.
  - `control`, `dashboard`, `load`, `models`, `panel`, `parts`, `release`, `room`, `status`, `strays`,
    `template-board` and `validate-config` print it on standard error and exit 2.
  - `render-templates`, `slot` and `stages` print it on standard error and exit 1.
  - `new-worktree.sh` was not run. Its first argument is taken as the branch before any check (`branch=$1`), so
    `--help` goes on to `git fetch origin <base>` and `git worktree add`.
  - Even in `drive`, `gate` and `history`, the help word is taken as a value when it follows an option that needs
    one. For example, `gate.sh --role -h` is a usage error, and `slot.sh --take --help` takes `--help` as the branch.
- **Earlier specs.** Iterations 24, 28, 30, 31 and 32 made `-h` / `--help` a usage error (exit 2, standard error)
  for `load`, `room`, `control`, `dashboard` and `panel`. Their smoke files assert it:
  - `tests/smoke-load.sh` "-h";
  - `tests/smoke-room.sh` `usage_case "-h"`;
  - `tests/smoke-control.sh` "-h";
  - `tests/smoke-dashboard.sh` "--help";
  - `tests/smoke-panel.sh` "--help".

  This story replaces that rule; no decision record names it.
- **The draft help test is gone.** `tests/test-lib-low-defects.sh` on `main` has no help case: the fix of #323
  shipped without it. A new file replaces it.
- **The gh calls.** No call has a time limit today. Some stdout or stderr redirections are left out of this list.

  | Script | Where | Call | What a failure prints today |
  |---|---|---|---|
  | `status.sh` | `run` | `gh project item-list`, `gh pr list`, `gh project view`, `gh api graphql` (one per page) | `<what> failed: <stderr>`, exit 2 |
  | `history.sh` | the board loop | `gh api graphql` (one per page) | the board note is gh's stderr; `?` in the output |
  | `gate.sh` | "4. the epic pause" | `gh api graphql` | `the epic of #n could not be read: <stderr>`, exit 2 |
  | `slot.sh` | `reap_all` | `gh pr list` | `slot N: not checked for a merged PR (<first stderr line>)` |
  | `slot.sh` | `--release` | `prjson=$(gh pr list ...)` | gh's stderr, then `gh pr list failed`, exit 1 |
  | `template-board.sh` | top level | `gh auth status >/dev/null 2>&1` | `gh is not logged in (run gh auth login)`, exit 2 |
  | `template-board.sh` | top level | `gh project view`, `gh project field-list` | `template: not usable: not reachable`, exit 0 |
  | `guard.sh` | `lookup` | `out=$(gh project field-list ... 2>/dev/null)` | reason `gh project field-list failed`; the status edit is refused |
  | `drive.sh` | `gh_auth` | `gh auth status` | `gh is not signed in: <stderr>` |
  | `drive.sh` | `read_board` | `gh project item-list` | the board reason is gh's stderr |
  | `drive.sh` | the summary | `gh pr list` | nothing (the summary has no pull requests) |
  | `drive.sh` | the summary | `gh issue comment` | `drive: summary not posted: <stderr>` |
  | `drive.sh` | `breach` | `gh api user`, `gh issue view` | nothing |
  | `drive.sh` | `breach` | `gh issue comment`, `gh issue edit` | `drive: the comment on #n could not be posted: <stderr>`; `The label blocked could not be added: <stderr>` |
  | `release.sh` | top level | `gh auth status >/dev/null 2>&1` (dry run) | `refused: gh is not logged in`, exit 1 |
  | `release.sh` | publish | `gh release view >/dev/null 2>&1`, `gh release create` | a failed view counts as "no Release"; create under `set -e`: `error: a step failed`, exit 2 |
  | `release.sh` | prepare | `gh pr create` | `error: a step failed (exit code N); release/vX.Y.Z was rolled back`, exit 2 |

  Scripts that only run other scripts (`dashboard` runs `status.sh`; `control`, `load`, `room` and `panel` run
  `slot.sh --status`, which calls no `gh`) get the time limit through those scripts.
- **The guard runs under a 30-second hook timeout** (`hooks/hooks.json`). A hook that Claude Code stops at its
  timeout lets the call through (iteration 85, Facts). So a `gh` call in the guard must end well before 30 s.
- **release.sh is copied alone into throwaway repositories** by `tests/smoke-release.sh`,
  `tests/test-release-low-defects.sh` and `tests/test-release-resume.sh`. It reads no `.claude/nightmill.json`, and
  the README calls it "for nightmill's own releases". Its dry run never fetches. In prepare and publish it runs
  `gh auth status` whenever the real run would need `gh`.
- **`timeout` is not on macOS by default.** GNU `timeout` is in coreutils on Linux and in Git for Windows. On macOS
  it exists only as `gtimeout` from Homebrew. `sleep`, `kill` and `wait` exist in all three shells.

## Decisions

1. **The user-facing scripts are the 19 a person or a skill runs with arguments:** `control`, `dashboard`, `drive`,
   `gate`, `history`, `load`, `models`, `new-worktree`, `panel`, `parts`, `release`, `render-templates`, `room`,
   `slot`, `stages`, `status`, `strays`, `template-board` and `validate-config`.
   - `parts` and `strays` are on the list although the story's list leaves them out. Skills run them, and the README
     tells the reader to run `bash scripts/strays.sh`.
   - Not user-facing: the hooks `guard.sh` and `session-start.sh`. Claude Code starts them with a JSON event on
     standard input, or with nothing. `session-start.sh` must stay silent apart from its hint. `guard.sh --self-test`
     is a probe for `/init`, not a command for a person.
   - Every `scripts/lib/*` file is sourced, not run.
2. **The help rule, the same in all 19 scripts.**
   - **When.** Any argument that is exactly `-h` or `--help`, in any position, counts as a help request. That holds
     even where an option expects a value (`slot.sh --take --help`, `gate.sh --role -h`). The help word is never
     taken as a branch, a value or a file.
   - **What.** The script prints its usage text on standard output and exits 0. Standard error stays empty.
   - **Before anything else.** The script checks for help right after its `set` line. That comes before it reads
     git, the config or the environment, sources a library, makes a temporary file, calls `gh` or touches the
     network.
   - **The text.** The usage text is the text the script prints for a usage error today, character for character.
     It is the line, or for `release.sh` the two lines. `new-worktree.sh`'s text is
     `usage: new-worktree.sh <branch> [--base <ref>] [--skip-warmup]`. Each script keeps the text in one place, a
     variable or a function, used by both paths.
   - **Not help.** `-help`, `--help=x` and `-H` are not help requests. They stay what they are today, usually a usage
     error.
   - **Usage errors do not change.** Their stream and exit code stay the same: standard error, and 2, or 1 for
     `new-worktree`, `render-templates`, `slot` and `stages`.

   Why: one rule that takes no parsing state cannot take the word for a value. And it is checked before any side
   effect, so `new-worktree.sh --help` can no longer fetch.
3. **The time limit is a pure-bash watchdog, the same code on Linux, macOS and Git Bash.** `scripts/lib/gh.sh`
   provides two functions.
   - **`gh_timeout_set <value> [<cap>]`** sets `GH_SECONDS`.
     - An empty `<value>` (the key is absent) gives 60, silently.
     - A value of 1 to 600 written in digits without a leading zero is used as it is.
     - Any other value gives 60. The function then writes one note on standard error:
       `<script>: github.ghTimeoutSeconds must be a whole number from 1 to 600; 60 is used`. Here `<script>` is the
       file name of `$0`.
     - With `<cap>`, `GH_SECONDS` is the smaller of the two numbers.
   - **`gh_call <gh arguments...>`** runs `GH_PROMPT_DISABLED=1 gh "$@" < /dev/null &` and keeps its pid as `gp`.
     It then starts the watchdog, a background subshell whose standard output and standard error go to `/dev/null`
     (so `$(gh_call ...)` does not wait for it), and keeps its pid as `wp`.
   - **Its variables are local.** The first line of `gh_call`'s body is `local gp wp rc wrc`, before any of the four
     is set. Why: bash looks a variable up in the calling functions too, so a bare `rc=0` in `gh_call` would set the
     caller's `rc`. A caller's variables must survive a call. For example, `scripts/drive.sh`'s `run_step` declares
     `local ... rc` (line 560), sets `rc` from claude's exit code (line 571) and then calls `read_board` (line 594),
     which after part 2 calls `gh_call project item-list` in the same shell. Without `local`, a board read that
     succeeds would set `rc` back to 0, the check of line 621 (`if [ "$rc" != 0 ]; then ended "claude exited $rc ..."`)
     would never fire, and a failed headless step would go unreported. The watchdog's own variables `s`, `fired` and
     `stop` are set only inside the background subshell, so they never reach `gh_call` or its caller and need no
     `local`.
   - **One subshell around the rest (bug #531).** After the `local` line, the whole body (gh, the watchdog, the waits
     and the message) runs in one foreground subshell `( ... )`, which ends with `exit` where the body returned. Why: a
     child that bash forks still holds the caller's traps for a moment, until it resets them; the TERM that `gh_call`
     sends to the watchdog as soon as gh has answered could arrive in that moment and run the caller's EXIT trap (or
     TERM trap) in the watchdog, so `status.sh`'s `rm -rf "$tmp"` removed its folder mid-run. The subshell has reset
     the caller's traps before it forks gh and the watchdog, and nothing signals the subshell itself.
   - **The watchdog**, step by step. It inherits `set -euo pipefail` from the caller, so every command that can
     return non-zero is written so that it cannot stop the watchdog, and every variable the trap reads is set before
     the trap is installed:
     1. It sets `fired=0`, `s=` (empty: no sleep yet), `stop=0`, `n=0` and `t0=$SECONDS`, then `trap '' INT`, and
        only then installs
        `trap 'stop=1; [ -z "$s" ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }' TERM`. The trap reads only
        `s`, `fired` and `stop`, all set before it is installed, so it never fails on `set -u`; `gp` is set by the
        parent before the watchdog starts.
        - **`s` set** (a sleep is running and its pid is known): the trap kills that sleep and exits with `$fired`
          at once.
        - **`s` empty** (no sleep yet, or a sleep has been started with `&` but `s=$!` has not run, or between two
          sleeps): the trap only sets `stop=1` and returns. It cannot kill a sleep whose pid it does not know, so the
          flag check below does that.
     2. It waits in steps of 1 s (bug #473): while `stop` is 0, fewer than `GH_SECONDS` steps have run,
        `$((SECONDS - t0))` is at most `GH_SECONDS` and `kill -0 "$gp"` still finds gh, it runs
        `sleep 1 & s=$!; [ "$stop" = 0 ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }; wait "$s" || true`,
        then `s=` and `n=$((n + 1))`.
        Each of its sleeps runs in the background and is waited for, so a TERM during the wait runs the trap at once,
        which kills the sleep that is running. The **flag check** right after `s=$!` closes the window between `&`
        and `s=$!`: a TERM that came in that window has set `stop=1`, so the sleep that was just started is killed at
        once and the watchdog exits with `$fired` (0 here: not a timeout). The steps bound every sleep the watchdog
        starts: where the parent's TERM or the watchdog's `kill "$s"` is lost (seen in Git Bash, and on bash older
        than 5.1, below), what is left is one sleep of at most 1 s, not a `sleep "$GH_SECONDS"` of up to 600 s, and
        the watchdog itself ends within about 1 s, because gh is gone. The `SECONDS` bound keeps the time a step takes
        to start (slow in Git Bash) from stretching the limit: it ends the wait after at least `GH_SECONDS` and at most
        about `GH_SECONDS` + 1 s, never earlier, since `SECONDS` counts whole seconds.
     3. After the loop, `{ [ "$stop" = 0 ] && kill -0 "$gp" 2>/dev/null; } || exit "$fired"`: a watchdog that was
        told to stop, or whose gh has ended, exits with 0 (not a timeout). Otherwise it sets `fired=1` and only then
        sends `kill -TERM "$gp" 2>/dev/null || true` (gh may have ended on its own in the meantime).
     4. It runs
        `sleep 2 & s=$!; [ "$stop" = 0 ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }; wait "$s" || true`,
        then `s=` and `kill -KILL "$gp" 2>/dev/null || true`. The flag check is the same as in step 2; a TERM that
        came while `s` was empty in step 3 is caught here. This sleep is 2 s at most.
     5. It exits with `$fired`.
     - **Every `sleep ... & s=$!` is followed at once by the flag check**, on the same line. These two are the only
        sleeps. So whenever a TERM reaches the watchdog, the running sleep is killed within one command, whether `s`
        was set or not, and none outlives the watchdog, with one exception. On bash older than 5.1 (macOS's bash 3.2),
        a `kill "$s"` sent right after `s=$!` can reach the forked child before it has reset its signal handlers and
        run `sleep`; the child then only runs the trap, and the kill is lost. In Git Bash a kill or the parent's TERM
        is lost too, now and then (#473). That sleep runs on for at most 1 s (2 s in the grace of step 4), and its
        output goes to `/dev/null` and nothing waits for it (Risks). Each command is `set -e` safe: the flag check and every
        `kill` are on the left of `||`, and `exit` ends the subshell on purpose.
   - **The parent, after starting both:**
     1. `rc=0; wait "$gp" 2>/dev/null || rc=$?` gives gh's exit code `rc`, so that `set -e` does not stop it. The
        `2>/dev/null` hides only the shell's own job message for a gh ended by a signal (a non-interactive bash
        prints `line N: <pid> Killed ...`, and bash 3.2 also `Terminated`, on standard error at this `wait`). It does
        not hide gh's own standard error, which was given to gh when it started and goes to the caller's standard
        error directly.
     2. `kill -TERM "$wp" 2>/dev/null || true`. The watchdog may already be gone (after the KILL path, or when its
        kill failed), so this kill can return 1, and `|| true` keeps a bare `gh_call` under `set -e` from ending
        there without the line. Then `wrc=0; wait "$wp" 2>/dev/null || wrc=$?` gives the watchdog's exit code `wrc`;
        `wait` still returns the code of a watchdog that has already exited. The TERM ends the watchdog's sleep,
        through the trap when `s` is set and through the flag check of step 2 or 4 when it is not, so no `sleep` is
        left (apart from a lost kill, above, which leaves one of at most 1 s). Where the TERM itself is lost, this
        `wait` waits for the watchdog to end by itself: within about 1 s, since its loop stops when `kill -0 "$gp"`
        no longer finds the gh that this shell has just reaped.
     - No other command of the call returns non-zero: the two `&` starts, `gp=$!` and `wp=$!` cannot fail, and the
       line is written with `printf` to standard error. The only non-zero code `gh_call` gives is its own return.
     3. The call **timed out** exactly when `wrc` is 1 **and** `rc` is 143 or 137 (gh ended by TERM or KILL). Only
        then does `gh_call` write the one line `no answer from gh <arg1> <arg2> within <N> s (github.ghTimeoutSeconds)`
        on its standard error and return 124. Because both `wait`s send their own messages to `/dev/null`, this
        line is all a timed-out call writes on standard error, apart from what gh itself wrote before it was ended.
     4. In every other case it returns `rc`, writes nothing of its own, and gh's standard output and standard error
        have passed through unchanged.
   - **The marker is the watchdog's exit code.** It is read once, by `wait "$wp"` after gh has ended. There is no file
     and no temporary folder, so there is nothing to clean up. The clock is read only as `SECONDS`, by the
     watchdog's bound of step 2.
   - **Never earlier.** The watchdog sets `fired=1` only after `GH_SECONDS` full 1 s steps, or after `SECONDS` has
     counted more than `GH_SECONDS`, which is at least `GH_SECONDS` real seconds. A gh that exits on its
     own before that, with any code and even with a limit of 1 s, is not a timeout: the parent kills the watchdog
     during its sleep, so `wrc` is 0. If gh exits at the very moment the limit ends, the TERM finds no running gh,
     `rc` stays gh's own code, and the call is not a timeout either. A gh that exits 143 by itself, with the watchdog
     not fired, returns 143 and no line.
   - `<arg1> <arg2>` are the first two arguments, for example `gh api graphql`, `gh project item-list` or
     `gh auth status`. The line goes to the same place as gh's own standard error, so every caller that already shows
     gh's error shows the line.
   - **Where it must work.** It works under `set -euo pipefail` and inside `$(...)`. No process of the call or of the
     watchdog, its sleeps included, outlives `gh_call` by more than 2 s after it returns (a sleep whose kill was lost
     ends within 1 s by itself, or within 2 s in the grace of step 4, above).
   - **No `timeout` command.** `timeout` is not used, even where it exists. It is missing on macOS, and two code
     paths would behave differently. The watchdog needs only bash, `sleep` and `kill`, so there is no case of "no
     timeout tool".
4. **Every `gh` call of a script goes through `gh_call`.** Callers keep their failure paths. Where a caller would
   hide the line, or would say something wrong, a return of 124 does this instead:
   - `guard.sh` `lookup`: the reason is the line (gh's standard error goes to a temporary file, not `/dev/null`).
   - `template-board.sh`:
     - a timed-out `gh auth status` dies with the line instead of "not logged in";
     - a timed-out `gh project view` or `gh project field-list` prints `template: not usable: not reachable (<line>)`.
     - The exit codes stay as they are.
   - `drive.sh`:
     - a timed-out `gh auth status` makes the reason the line. Both texts that say `gh is not signed in` then say the
       line instead.
     - A timed-out `gh pr list` of the summary, `gh api user` or `gh issue view` prints `drive: <line>` on standard
       error. The run goes on as it does after any other failure of those calls.
   - `release.sh`:
     - a timed-out `gh auth status` refuses with `refused: <line>`;
     - a timed-out `gh release view` refuses with `refused: <line>` instead of going on to create the Release;
     - `gh release create` and `gh pr create` keep their path (the line, then `error: a step failed (exit code 124)`,
       a rollback for prepare, exit 2).

   Every other call in the Facts table already shows gh's standard error, so the line arrives there unchanged.

   A new test, `tests/test-gh-bounded.sh` ("every gh call is bounded"), fails on a bare call. It is a standalone test
   like `tests/test-lint-pipefail.sh`, so that its reading rule is tested on canned lines too (Tests, criterion 3).
   It holds one awk program and runs it on each file of `scripts/*.sh` and `scripts/lib/*.sh` except
   `scripts/lib/gh.sh`. The program reads a file character by character, keeps a state across lines, and builds for
   each line its **code text**: the line with every quoted, commented and here-document character left out.
   - **States.** Code (the start), single quotes, `$'...'`, double quotes, `${...}`, and code inside a substitution.
     The states form a stack, so a substitution inside double quotes is code again, and quotes inside it start fresh.
   - **In code:**
     - `#` at the start of the line, or after a space, a tab, `;` or `(`, starts a comment: the rest of the line is
       dropped. A `#` after anything else (`$#`, `${#x}`, `a#b`) is kept. This drops the trailing comments of
       `scripts/drive.sh` lines 127 (`# "", yes or no: gh auth status was run`) and 135
       (`# gh api user -q .login ...`), which therefore need no change.
     - `\` keeps itself and the next character.
     - `'` opens single quotes; `$'` opens `$'...'`; `"` opens double quotes; `${` opens `${...}`.
     - `$(` and a backquote are kept as code. Inside a `$(` opened within double quotes, `(` and `)` are counted, and
       the `)` that brings the count to 0 returns to the double quotes. A backquote inside a backquote substitution
       closes it.
     - `<<` (not `<<<`), with an optional `-` and a word that may be quoted (`<<EOF`, `<<-'EOF'`), marks a
       here-document. From the next line on, lines are skipped up to and including the line that is exactly the word
       (after leading tabs for `<<-`).
   - **In single quotes**, every character is left out up to the next `'`. **In `$'...'`** the same, but `\` also
     leaves out the next character. **In double quotes** every character is left out up to the next `"` that no `\`
     escapes, except that `$(` and a backquote open code (above) and `${` opens `${...}`. **In `${...}`** every
     character is left out up to the `}` that matches, counting `{`.
   - **What fails.** A code text that matches the extended regular expression
     `(^|[^A-Za-z0-9_])gh[ \t]+(api|auth|issue|pr|project|release|repo)([^A-Za-z0-9_-]|$)`. The test prints
     `FAIL: <file>:<line>: a gh call that does not go through gh_call: <the line>` for each, and fails.
   - **So, by example:** `gh pr list`, `x=$(gh api user)`, `y="$(gh pr view 1)"`, ``z="`gh issue view 2`"``,
     `w="a $(echo "$(gh repo view)")"` and `b=$#; gh release view` fail. `echo "gh pr list"`, `echo 'gh pr list'`, a
     comment that names `gh auth status`, `${v:-gh api graphql}`, `gh_call pr list`, `command -v gh`, a here-document
     line `gh pr create` and a `gh pr list` inside a multi-line single-quoted awk program do not.
   - **Checked against today's tree.** On `b98cef9` the program was run on every file above. It reports exactly 26
     lines, the 26 `gh` calls of the Facts table: `drive.sh` 174, 184, 237, 371, 494, 496, 512, 516; `gate.sh` 147;
     `guard.sh` 505; `history.sh` 97, 98; `release.sh` 80, 200, 206, 289; `slot.sh` 390, 971; `status.sh` 130, 133,
     138, 147, 149; `template-board.sh` 88, 92, 93. It does not report the comment lines of `drive.sh` 127 and 135,
     `history.sh` 100 (`${board_note:-gh api graphql failed}`), the guard's messages, rule words, awk program and
     self-test events, the quoted labels of `status.sh`'s `run`, or any `scripts/lib/*.sh` file. With each of those 26 calls written as `gh_call <sub> ...`, it reports nothing. So the
     test passes once part 2 has changed the calls, and no other line of `scripts/` has to change for it.
5. **The key is `github.ghTimeoutSeconds`.** It is an integer with minimum 1, maximum 600 and default 60.
   - **Group.** It goes in the `github` group because it bounds the calls to GitHub's CLI.
   - **Who reads it.** Each script reads it from the config it already reads, right after loading it and before it
     loads any other JSON:
     - `status`, `history`, `gate`, `drive` and `slot` read it from their configuration;
     - `guard` reads it from the project's file;
     - `template-board` reads it from the file given with `--config`.
   - **release.sh** reads no config (Facts) and uses `gh_timeout_set ""`, which gives 60. It is the maintainer's tool
     for this repository, so its value is not project-specific. The three release tests copy `scripts/lib/gh.sh` next
     to the copied script.
   - **Why 60 s and the bounds.** The calls here answer in seconds, and 60 s is a wide margin even for a
     `project item-list` of 200 items. A call silent for a minute is treated as hung. 600 s (ten minutes) is the most
     a script should wait for one call. 1 s is the floor, so the tests can use it.
   - **Compatibility.** The key is optional. A config without it behaves as before, except that a hung call now ends
     after 60 s.
6. **The message and the exit code.**
   - The line is the one in decision 3. It always names the call and the limit, with the key, so the reader knows
     what to raise.
   - `gh_call` returns 124, the code GNU `timeout` uses, so it is easy to recognise. Each script then exits with the
     code its existing failure path uses for that call (Facts table). No script gets a new exit code.
7. **The guard caps the limit at 20 s.** `guard.sh` calls `gh_timeout_set "<value>" 20`, and it writes no note for
   a bad value (a hook stays quiet when it allows a call). 20 s plus the guard's own work stays under the 30-second
   hook timeout. If Claude Code stopped the guard at that timeout, the status edit would go through; with the cap,
   the guard refuses it itself.
8. **Push rights in `release.sh --dry-run`: what can be known.**
   - `git push --dry-run` is not used. It does not run the remote's checks (pre-receive hooks, rulesets, branch
     protection), so it cannot say the push would be accepted.
   - The script asks GitHub instead what the `gh` account may do on the repository that `origin` pushes to.
     1. It reads `git remote get-url --push origin`. It takes `<owner>/<repo>` from a GitHub URL in one of three
        forms: `https://github.com/<o>/<r>[.git]`, `git@github.com:<o>/<r>[.git]` or
        `ssh://git@github.com/<o>/<r>[.git]`.
     2. It runs one read-only query through `gh_call`:
        `gh api graphql -f query='query($o: String!, $r: String!) { viewer { login } repository(owner: $o, name: $r) { viewerPermission } }' -f o=<o> -f r=<r>`.
   - It prints exactly one of three lines, on standard output:
     - `ADMIN`, `MAINTAIN` or `WRITE`:
       `push: the gh account <login> may push to <o>/<r> (<PERMISSION>); not checked: the credentials git uses for origin, and the repository's rulesets`
     - `TRIAGE` or `READ`: `push: the gh account <login> may not push to <o>/<r> (<PERMISSION>)`
     - anything else: `push: cannot tell whether this account may push to origin (<reason>)`. The reason is one of:
       - `origin is not a GitHub repository`
       - `gh is not installed`
       - `gh is not logged in`
       - the 124 line
       - `gh api graphql failed: <first line of its standard error>`
       - `gh gave no permission`
   - **When.** The line is printed in every dry run whose real run would push. That is prepare without `--no-pr` (the
     branch) and every publish (the tag). It comes right before the dry run's last line: `(dry run: nothing was
     changed)` in prepare, and `would tag ...` in publish. It is not printed with `--no-pr`, and never outside
     `--dry-run`.
   - **Exit code.** It stays 0 for all three lines. "may not push" is information, not a refusal, because the real
     run makes no such check (iteration 5's refusals are unchanged).
   - **Why "not checked".** The account is the `gh` account. Git may push with other credentials, such as an SSH key,
     and a ruleset can still refuse a branch or a tag. The "yes" line says both, so it never claims more than GitHub
     answered.
9. **Three pull requests**, in the order of the Pull requests section. The help part does not depend on the rest.
   The push line uses `gh_call`, so it comes after the time limit.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Each user-facing bash script prints its usage on stdout and exits 0 for `-h` and `--help`, and never takes either word as a branch name or another argument | Decisions 1 and 2 |
| 2 | A smoke step in the bash tests covers the help request of every user-facing script | Tests, criterion 2 (`tests/test-script-help.sh`); Files touched |
| 3 | A `gh` call of a script that does not answer within the configured time ends with a message that names the call | Decisions 3, 4, 6 and 7 |
| 4 | The time limit of the `gh` calls is described in the schema, the example config and the README, with a default | Decision 5; Tests, criterion 4; Files touched |
| 5 | `release --dry-run` says whether the account may push, or says that it cannot tell | Decision 8 |

## Tests

- **Criterion 1 and 2: `tests/test-script-help.sh` (new).**
  - **Setup.** The test makes `tmp=$(mktemp -d ...)`, a folder `$tmp/out` outside any checkout
    (`GIT_CEILING_DIRECTORIES=$tmp`), and `$tmp/bin` first on the `PATH`. In `$tmp/bin` it puts a fake `gh` and a
    fake `git`. Each appends its arguments to `$tmp/calls.log` and exits 1.
  - **The runs.** The test sets `root=$(cd "$(dirname "$0")/.." && pwd)`, the checkout it belongs to. For each of
    the 19 scripts of decision 1, it runs `bash "$root/scripts/<s>.sh" -h` and `bash "$root/scripts/<s>.sh" --help`
    with `$tmp/out` as the working folder. For each run it asserts:
    - exit 0;
    - standard error empty;
    - standard output non-empty, with its first line starting with `usage: `;
    - the output equal between `-h` and `--help`.
  - **Help in a value position.** It also runs `slot.sh --take --help`, `new-worktree.sh --help --base main`,
    `gate.sh --role -h` and `release.sh --version --help`. Each must give the same result as `--help` alone.
  - **Nothing ran.** After all runs, `$tmp/calls.log` must not exist: no `git` and no `gh` ran. This shows that
    `new-worktree.sh --help` no longer fetches.
  - **Cost.** About 42 bash starts that end before git, a second or two.
- **Criterion 1, the existing smoke files.**
  - The usage-error assertions on `-h` / `--help` move to another bad argument, `-x` (a short unknown option), in
    `tests/smoke-load.sh`, `tests/smoke-room.sh`, `tests/smoke-control.sh`, `tests/smoke-dashboard.sh` and
    `tests/smoke-panel.sh`. Not `--nope`: `smoke-load.sh` (line 254), `smoke-room.sh` (242) and `smoke-dashboard.sh`
    (307) already test it, and `smoke-panel.sh` already tests `x`. No smoke file tests `-x` today, and all five
    scripts take it as a usage error (`*) usage`, or "no argument allowed" in `control` and `panel`).
  - `tests/smoke-gate.sh` and `tests/smoke-history.sh` already assert exit 0 and keep doing so.
- **Criterion 3: `tests/test-gh-timeout.sh` (new).** It sources `scripts/lib/gh.sh`. Its fake `gh` uses
  `exec sleep 30` for a hang, so TERM reaches the sleeping process itself.
  1. **Hang.** With `GH_SECONDS=1`, `gh_call pr list` of a hanging fake returns 124 within 20 s (bug #510: a bound under the 30 s hang that leaves a loaded runner room). Its standard error is
     exactly the one line `no answer from gh pr list within 1 s (github.ghTimeoutSeconds)`: no `Terminated` or
     `Killed` job message of the shell (the parent's `wait "$gp" 2>/dev/null`, decision 3).
  2. **Hang that ignores TERM.** A fake that runs `trap '' TERM` and then loops on `sleep 1` returns 124 within 20 s
     (the KILL after 2 s), with exactly the same one line on standard error and no `Killed` message. The test also
     makes this call bare, as the last command of a `bash -euo pipefail -c` script: that script exits 124 and its
     standard error is exactly the line, so the parent's kill of the already-ended watchdog does not stop it.
  3. **Answers.** A fake that prints `out`, writes `err` on standard error and exits 3 gives back the same output,
     the same error text and exit code 3. There is no time line. With exit 0, the code is 0.
  4. **Early failures are not timeouts.** With `GH_SECONDS=600`: a fake that exits 1 at once returns 1; a fake that
     sleeps 0.5 s and exits 3 returns 3; a fake that exits 143 at once returns 143. None writes the time line, and
     each returns within 20 s, so none waits for the limit (bug #510).
  5. **Inside `$(...)`.** `x=$(gh_call pr list)` with a hanging fake returns within 20 s.
  6. **`gh_timeout_set`.**
     - `""` gives 60 with no note.
     - `1` and `600` are kept.
     - `0`, `601`, `060`, `1.5`, `x` and `-5` each give 60, with the note of decision 3.
     - `600 20` gives 20 and `5 20` gives 5.
  7. **End to end with `status.sh`.** The test runs `status.sh` in a throwaway repository. Its config sets
     `github.ghTimeoutSeconds` to 1, and a fake `gh` hangs on `project item-list`. The run must exit 2, and
     its standard error must contain
     `gh project item-list failed: no answer from gh project item-list within 1 s (github.ghTimeoutSeconds)`.
  8. **The guard.** The test runs `guard.sh` on a status-edit event, with the config's limit at 1 and a hanging fake
     `gh project field-list`. It must exit 2, with the line in its refusal. Neither case
     bounds the wall clock (bug #510): the exit code and the time line "within 1 s" show that the run ended the call
     at its limit.
  9. **No sleep is left.** The test keeps `real_sleep=$(command -v sleep)` and puts a fake `sleep` first on the
     `PATH` that appends its pid (`$$`) to `$tmp/sleeps` and then runs `exec "$real_sleep" "$@"`, so the pid is the
     sleeping process. With `GH_SECONDS=600`, it makes 10 calls of a fake gh that exits 0 at once, so the parent's
     TERM reaches the watchdog at different points of its start, the window between `&` and `s=$!` among them. Ten
     calls keep the step short (each starts a bash fake gh and a bash fake `sleep`, which is slow in Git Bash), and
     case 10 covers the window by reading the code. It also runs case 1 once more under the fake `sleep`. After that
     call returns, the test polls every 0.2 s for up to 5 s until `kill -0` fails for every pid in `$tmp/sleeps`, and
     fails for any pid that is still running then: a killed process can stay visible for a while on macOS and in Git
     Bash, so a fixed 1 s wait failed there (#465). (A lost kill, decision 3, leaves a sleep of at most 1 s, which ends within the 5 s.)
  10. **The flag check follows every sleep (code reading).** The window between `sleep ... &` and `s=$!` is a few
      instructions wide, and no test can make a TERM land in it on demand: case 9 only makes it likely. So the test
      also reads `scripts/lib/gh.sh`. Every line that contains `s=$!` must contain, right after it,
      `s=$!; [ "$stop" = 0 ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }`, and there must be exactly two such
      lines (the `sleep 1` step and the `sleep 2` of decision 3). The TERM trap line (the one that ends in
      `TERM`) must contain `stop=1` before `[ -z "$s" ]`. `stop=0` must be set before the TERM trap: on an earlier
      line, or on the same line as long as `stop=0` comes before the TERM `trap` text (step 1 may be one line,
      `fired=0; s=; stop=0; trap '' INT; trap '...' TERM`). The `trap '' INT` is not the line this rule means. The
      test fails with the line number of each line that breaks this.
  11. **The caller's variables survive.** A caller function sets its own `local rc=7 wrc=8 gp=9 wp=10`, calls
      `gh_call pr list` (with `|| c=$?`, so `set -e` does not stop it) and then prints `$rc $wrc $gp $wp`. It does so
      once with a fake gh that exits 0 at once, and once with a hanging fake and `GH_SECONDS=1` (code 124). Both times
      the output is `7 8 9 10`: `gh_call` declares its variables `local` (decision 3), so it changes none of the
      caller's.
- **Criterion 3: `tests/test-gh-bounded.sh` (new),** the rule of decision 4.
  - **Its own cases.** The test writes the example lines of decision 4 into `$tmp/cases.sh`, one per line, each
    marked at its end as a comment (`# bad` or `# ok`, which the rule drops). The `ok` lines include a comment line, a
    trailing comment that names `gh auth status`, a two-line here-document and a three-line single-quoted awk
    program. It runs the awk program on that file and asserts that it reports exactly the line numbers of the six
    `bad` lines.
  - **The tree.** It then runs the program on `scripts/*.sh` and `scripts/lib/*.sh` except `scripts/lib/gh.sh`, and
    fails on any report. This passes once part 2 has changed the 26 calls (decision 4, "Checked against today's
    tree"); the trailing comments of `scripts/drive.sh` lines 127 and 135 are dropped by the rule.
- **Criterion 4.**
  - The existing lint and `tests/smoke-validate.sh` read the schema and the example config, so the key must be valid
    JSON Schema and the example must validate.
  - `tests/lint.sh` gets these lines, in the form of the `verification.platform` check (iteration 56, after it):

    ```sh
    # Iteration 90 (#324): github.ghTimeoutSeconds is wired in the schema, the example and the README
    json_load schema/nightmill.schema.json
    gt=properties.github.properties.ghTimeoutSeconds
    [ "$(json_get "$gt.type")" = integer ] || { echo "FAIL: schema: github.ghTimeoutSeconds is not an integer"; fail=1; }
    [ "$(json_get "$gt.minimum")" = 1 ] || { echo "FAIL: schema: github.ghTimeoutSeconds minimum is not 1"; fail=1; }
    [ "$(json_get "$gt.maximum")" = 600 ] || { echo "FAIL: schema: github.ghTimeoutSeconds maximum is not 600"; fail=1; }
    [ "$(json_get "$gt.default")" = 60 ] || { echo "FAIL: schema: github.ghTimeoutSeconds default is not 60"; fail=1; }
    [ -n "$(json_get "$gt.description")" ] || { echo "FAIL: schema: github.ghTimeoutSeconds has no description"; fail=1; }
    json_load templates/nightmill.example.json
    [ "$(json_get github.ghTimeoutSeconds)" = 60 ] || { echo "FAIL: templates/nightmill.example.json does not mention github.ghTimeoutSeconds 60"; fail=1; }
    grep -E '^\| `github` \|.*`ghTimeoutSeconds`' README.md >/dev/null || { echo "FAIL: README.md: the github row of the configuration table does not mention ghTimeoutSeconds"; fail=1; }
    ```

  - The repository has no separate test for lint lines of this kind (the `verification.platform` lines have none),
    so these lines get none either. Each one was written against the values of Files touched, part 2.
- **Criterion 5: new cases in `tests/test-release-low-defects.sh`.** This file already has a fake `gh` and throwaway
  repositories. The fake learns to answer `api graphql` from `$GH_PERM`.
  - **Not GitHub.** Origin is the local bare repository. The dry run prints
    `push: cannot tell whether this account may push to origin (origin is not a GitHub repository)` and exits 0.
  - **WRITE.** The push URL is set to `https://github.com/acme/widgets.git` with `git remote set-url --push`, and the
    fake answers login `bot` with `WRITE`. The "may push" line names `bot`, `acme/widgets` and `WRITE`.
  - **READ.** The fake answers `READ`, and the "may not push" line is printed. The exit code is still 0.
  - **gh fails.** The fake fails the query, and the "cannot tell" line starts its reason with
    `gh api graphql failed`.
  - **--no-pr.** A `--no-pr --dry-run` run prints no `push:` line.
  - **Publish.** A `--publish --dry-run` run prints the line right before `would tag`.
  - In every case the repository is unchanged and nothing is pushed (the fake's log has no `push`).
- **What CI adds.** CI runs `tests/test-gh-timeout.sh` in Git Bash on Windows too, so the watchdog's `sleep`, `kill`
  and `wait` are shown to work there on a bash fake. Killing a native `gh.exe` is covered by no test (Risks). No
  manual check applies.

## Files touched

Pull request 1 (help):

- `scripts/{control,dashboard,drive,gate,history,load,models,new-worktree,panel,parts,release,render-templates,room,slot,stages,status,strays,template-board,validate-config}.sh`:
  - the help pre-check of decision 2, with the usage text in one place per script;
  - `new-worktree.sh` gets its usage line in a variable;
  - each header comment names `-h | --help`.
- `tests/test-script-help.sh` (new, mode 100644 like the other tests).
- `tests/smoke-{load,room,control,dashboard,panel}.sh`: the help cases of Tests, criterion 1.
- `tests/check.sh`:
  - the step line `add bash test-script-help.sh`, with no mark, in `LC_ALL=C` order (between
    `test-resume-stuck.sh` and `test-script-modes.sh`);
  - `,test-script-help.sh` at the end of each `map scripts/<s>.*` line of the 19 scripts.
- `README.md`: one sentence under the table of commands and scripts: every script in it except the two hooks answers
  `-h` and `--help` with its usage on standard output (exit 0).
- `CHANGELOG.md`, under `## Unreleased`:
  `- Iteration 90 (#324), part 1: every user-facing script (control, dashboard, drive, gate, history, load, models, new-worktree, panel, parts, release, render-templates, room, slot, stages, status, strays, template-board, validate-config) answers -h and --help, in any position, with its usage on standard output and exit 0, before it reads git, the config or the network; new-worktree.sh --help no longer takes the word as a branch and fetches. Usage errors keep their stream and exit code. tests/test-script-help.sh covers all 19.`

Pull request 2 (time limit):

- `scripts/lib/gh.sh` (new): `gh_timeout_set` and `gh_call` (decision 3), whose body starts with
  `local gp wp rc wrc`.
- `scripts/{status,history,gate,slot,template-board,guard,drive,release}.sh`:
  - source `lib/gh.sh`;
  - call `gh_timeout_set` after loading their config (decision 5; guard with cap 20, decision 7);
  - every `gh` call becomes `gh_call`;
  - the handling of a 124 return where decision 4 names one;
  - the header comments name the limit.
- `schema/nightmill.schema.json`: in `github.properties`,
  `"ghTimeoutSeconds": { "type": "integer", "minimum": 1, "maximum": 600, "default": 60, "description": "The longest a script waits for one gh call, in seconds (1 to 600). A call that has not answered by then is stopped, and the script prints 'no answer from gh <command> within <N> s (github.ghTimeoutSeconds)' and fails that call as it fails any other. The guard hook waits at most 20 s whatever the value. Not read by scripts/release.*, which always waits 60 s." }`.
- `templates/nightmill.example.json`: the `github` line gets `"ghTimeoutSeconds": 60`.
- `README.md`: the `github` row of the configuration table becomes
  `| `github` | `owner`, `repo`, `projectNumber` of the board, and the longest a script waits for one `gh` call (`ghTimeoutSeconds`, default 60, 1 to 600; the guard waits at most 20) |`.
- `tests/test-gh-timeout.sh` (new) and `tests/test-gh-bounded.sh` (new, decision 4), both mode 100644.
- `tests/check.sh`:
  - the step lines `add bash test-gh-bounded.sh` and `add bash test-gh-timeout.sh`, no mark, in that order between
    `test-fix-pick.sh` and `test-guard-rules.sh` (`LC_ALL=C` order);
  - `,test-gh-timeout.sh` at the end of the map lines of `scripts/status.*`, `scripts/guard.*` and
    `schema/nightmill.schema.json`;
  - `,test-gh-bounded.sh` at the end of every `map scripts/<s>.*` line, the 21 of them (all of `scripts/*.sh`), as
    `test-lint-pipefail.sh` is: the test reads every script, so a new bare call in any of them must run it.
  - A change to any `scripts/lib/*` file, `scripts/lib/gh.sh` included, is already a shared path and runs the full
    check, so the `map scripts/lib/...` lines get nothing.
- `tests/lint.sh`: the schema, example and README lines of Tests, criterion 4.
- `tests/smoke-release.sh`, `tests/test-release-low-defects.sh`, `tests/test-release-resume.sh`: copy
  `scripts/lib/gh.sh` next to the copied `release.sh`.
- `CHANGELOG.md`:
  `- Iteration 90 (#324), part 2: every gh call of the scripts goes through scripts/lib/gh.sh, which stops a call that has not answered within github.ghTimeoutSeconds (new key, default 60, 1 to 600; the guard hook at most 20 s) and prints 'no answer from gh <command> within <N> s (github.ghTimeoutSeconds)'; the script then fails that call as it fails any other. Pure bash (sleep and kill), the same on Linux, macOS and Git Bash; no timeout command is needed. tests/test-gh-bounded.sh fails on a gh call outside the helper.`

Pull request 3 (release dry run):

- `scripts/release.sh`: the push line of decision 8, and the header comment of `--dry-run`.
- `tests/test-release-low-defects.sh`: the cases of Tests, criterion 5.
- `README.md`, "Releasing": after "`--dry-run` shows the plan and changes nothing", add "and whether the `gh` account
  may push to `origin`, or that it cannot tell".
- `CHANGELOG.md`:
  `- Iteration 90 (#324), part 3: release.sh --dry-run says whether the gh account may push to origin (its permission on the repository, read with one gh api graphql query), or that it cannot tell and why; the credentials git uses and the rulesets are named as not checked. The exit code does not change.`

## Pull requests

1. Help flags for the 19 user-facing scripts and their smoke step (criteria 1, 2)
2. The time limit of the gh calls and the key github.ghTimeoutSeconds (criteria 3, 4)
3. release --dry-run says whether the account may push; closes the issue (criteria 5)

## Risks

- **Killing a native `gh.exe` in Git Bash.** MSYS `kill` ends a native process through its wrapper. If it fails on
  a runner, the call still returns after TERM and KILL, but gh may be left running. Before merging, part 2's CI must
  be green in the Git Bash part.
- **Interrupting a script during a call.** A background job in a non-interactive bash ignores SIGINT, so after Ctrl+C
  a gh call can run on until its own end. The watchdog ignores SIGINT too, so it still ends the call at the limit. The
  leftover is bounded by `GH_SECONDS` + 2 s.
- **A write that times out may have happened** (`gh issue comment`, `gh issue edit`, `gh pr create`,
  `gh release create`).
  - The scripts already treat a failed write as not done.
  - A rerun of `release.sh --publish` skips a Release that exists.
  - A prepare that times out at `gh pr create` rolls back the branch, which closes a pull request that was already
    opened.
- **The previous version and the new key.** The previous version's `validate-config` warns about
  `github.ghTimeoutSeconds` as an unknown key, which is an error with `--strict`. The scripts and skills of that
  version ignore it. The key is optional, so no project has to set it.
- **Changed exit codes for help.** A caller that relied on `-h` failing (exit 1 or 2) now sees 0. No skill or test
  outside those listed does this. The grep for `-h` / `--help` in `tests/` and `skills/` found only the five smoke
  files.
- **A sleep left behind when a kill is lost.** On bash older than 5.1 (macOS's bash 3.2), a TERM that lands between
  `sleep ... &` and `s=$!`, followed by a `kill "$s"` that reaches the forked child before it resets its handlers and
  execs, loses the kill (decision 3); in Git Bash a kill or the parent's TERM is lost now and then (#473). One `sleep`
  then runs on, for at most 1 s (2 s in the grace), because the watchdog sleeps in steps of 1 s. Its output goes to
  `/dev/null`, nothing waits for it, and gh itself has already ended, so it costs one idle process for a second.
- **The check's time.** It goes up by three new steps, in the CI part `@gitbash-7`, and the check is already over its
  time budget. `tests/test-gh-timeout.sh` alone waits about 13 s on Linux: case 1 (1 s), case 2 (3 s), cases 5, 7
  and 8 (about 1 s each), case 9's repeat of case 1 and its 1 s wait, and the timeout of case 11. In Git Bash it
  takes several seconds more, because case 9's 10 calls each start a bash fake gh and a bash fake `sleep` (lowered
  from 30 calls for this reason). `tests/test-script-help.sh` takes a second or two on Linux and longer in Git Bash
  (42 bash starts), and `tests/test-gh-bounded.sh` about a second. So the three add about 16 s on Linux and more in
  Git Bash. The hangs use a 1-second limit.

## Size estimate

L: about 650 changed lines in all.

- Part 1 is about 190 lines: 19 scripts at 3 to 5 lines each, about 75 for the new test, 15 in the smoke files, 21
  in `tests/check.sh`, plus README and CHANGELOG.
- Part 2 is about 350 lines: 60 for the helper, 70 for the call sites and their 124 handling, 130 for
  `tests/test-gh-timeout.sh`, 60 for `tests/test-gh-bounded.sh`, 12 for the lint lines, and the rest for the
  schema, example, README, CHANGELOG and test copies.
- Part 3 is about 110 lines: 45 in `release.sh` and 60 of tests.

Each part is M or smaller.

## Not done

- No `timeout` or `gtimeout` command is used, even where one exists (decision 3).
- No time limit for `git` calls (fetch, push, `ls-remote`). The story names only `gh`.
- No time limit for the `gh` calls of the skills (for example `gh pr checks --watch`, which has its own call limit
  from iteration 46). Only the scripts change.
- No change to usage errors: their stream and exit code stay as they are, and `stages`' exit 1 and
  `render-templates`' exit 1 are kept.
- No help for the hooks `guard.sh` and `session-start.sh` (decision 1).
- No longer help text. The usage line, or lines, is the help.
- No push-rights check in a real (not dry) run of `release.sh`, and no refusal when the account may not push
  (decision 8).
- No check of the repository's rulesets or of git's own credentials (decision 8 names them as not checked).
- No retry of a call that timed out.
- The other items of #140 (bugs #321, #322, #323) and a branch reused far behind the base.

## Left

- The story's Context names 16 scripts plus `new-worktree.sh`. This spec adds `parts.sh` and `strays.sh` (decision 1)
  as user-facing too. If the maintainer means only the 17, they come off the list in decision 1 and in the test, and
  nothing else changes.
