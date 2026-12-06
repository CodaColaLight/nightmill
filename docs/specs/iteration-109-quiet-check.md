# Iteration 109: the check in a slot prints only its failures and its summary line, with --quiet

Status: delivered in iteration 109 (PR #570)

Story #536, the third story of epic #533 (reducing the tokens spent), after #534 (iteration 107, the token records)
and #535 (iteration 108, the session's model). `/next`, `/fix` and their roles run the check in a slot through
`slot.sh --run-check`, which prints the whole output of `verification.check`. Every line of every green step then
enters the session's context and is read again on every later turn. After this iteration `slot.sh --run-check` takes
`--quiet` (decision 1). The check runs as before, but its whole output goes to a file,
`<slot root>/.slots/slot-<N>.check.log` (decision 2). On the output come only the check's first line, the lines of the
steps that failed (at most 40 per step and 200 in all), one line that names the file, and the check's summary line
(decisions 3 and 4). A check whose output has no step structure of nightmill's form gets the last 80 lines when it
fails, and nothing between its first and its last line when it passes (decision 5). The exit code is always the
check's (decision 6). The skills and the roles' prompts write the quiet form, and a session reads the file only when the
check is red and the printed lines do not show the cause (decision 8). nightmill's own check, `tests/check.sh`, gets
`--quiet` too: its mode line, one line per failed step and its summary line (decision 7). Without `--quiet`, both
commands print exactly what they print today. Changes `scripts/slot.sh`, `scripts/lib/check-quiet.awk` (new),
`tests/check.sh`, `skills/check/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`,
`skills/workflow/SKILL.md`, `agents/tester.md`, `README.md`, `CHANGELOG.md`, `tests/smoke-slot.sh`,
`tests/smoke-check.sh` and `tests/lint.sh`.

## Story trigger and manual check

**No story trigger.** No status changes, and neither does who sets one. No config key is added, renamed or removed:
the flag is a command-line option, and the file's place follows `worktrees.root`, which exists. The slot marker format
does not change: `slot-<N>.json` is not touched, and the new file `slot-<N>.check.log` is not a marker (nothing reads
`.slots/slot-*.json` differently, and no reader globs `slot-*` without `.json`; facts). No decision record changes.

**Two earlier rules are amended, for the quiet form only.** Iteration 78 decision 5 ("Nothing of its own on the
output": `--run-check` prints nothing besides the check's output) and its fact that "a wrapper must add no line". With
`--quiet`, `slot.sh` drops lines and adds one, the file line (decision 4). The first and the last line stay the
check's, which is what the skills read (facts), so the reason behind both rules still holds. Without `--quiet` both
rules hold unchanged.

**Invariants.** **Generic** holds: nothing names a project. **Config-driven** holds: no project value is in a script
or a skill; the numbers 40, 200 and 80 are the plugin's own, fixed, like `behind_limit` of iteration 95. **Bash only**
holds: the change is in bash and awk, with smoke steps; no PowerShell file changes (`tests/check.ps1` is frozen,
decision 0004, and stays untouched). **Fixed flow** holds. **Compatible**
holds: the form without `--quiet` is byte for byte the one of today, and the skills and the script ship in one version.

**The manual check applies.** `skills/check`, `skills/next`, `skills/fix`, `skills/workflow` and `agents/tester.md`
change (`verification.manualCheckPaths`). Its steps are under Tests.

**Shells and smoke steps.** `tests/smoke-slot.sh` and `tests/smoke-check.sh` run in bash on Ubuntu in every pull
request's CI, and on macOS (bash 3.2, BSD awk) and in Git Bash on Windows weekly and on a release PR. The filter is
awk, and the quiet form of `tests/check.sh` touches its job loop, which has broken bash 3.2 before. So before the
merge, the `/next` session runs the macOS and Windows checks by hand with `gh workflow run ci.yml --ref <branch>`
(`.claude/CLAUDE.md`, "CI and merging").

## Facts this rests on

Read on `spec/109-quiet-check` at b4fbdd5 (equal to `main`) on 2026-12-06, on macOS. Iteration 108 (#535, PR #568) is
open; it changes `scripts/drive.sh`, `scripts/models.sh`, `scripts/lib/models.awk`, the schema, the example and the
README's `unattended` rows, none of which this spec touches.

- **How `--run-check` runs the check** (`scripts/slot.sh` lines 551 to 579). It refuses any mode but
  `--slot N [--affected]` (lines 129 to 133, `usage`, exit 1), reads `verification.check` of the base branch, appends
  ` --affected` when given, starts the refresher subshell, `cd`s into `<root>/slot-N` and runs
  `c=0; bash -c "$check_cmd" || c=$?; exit "$c"`. Standard output and error are the check's, and the traps are
  `rc_cleanup` on EXIT, `exit 130` on INT and `exit 143` on TERM. The state folder is `state="$root/.slots"` (line 191),
  where the marker `slot-N.json`, `ledger.tsv`, `capacity.json` and the temporary files `slot-N.*.tmp` and
  `slot-N.warmup-<i>` live. `slot.sh --status` globs `"$state"/slot-*.json` (line 274); no other script globs that
  folder (`grep` of `scripts/`).
- **Where the skills write the command.** `skills/check/SKILL.md` lines 18 and 19 (the check and the affected check);
  `skills/next/SKILL.md` lines 220 and 293 (the session's check before the pull request and before the delivered
  status line, each "or with `--affected`"), 667, 1110 and 1238 (the "the check:" line of the tester's, the
  implementer's and the extra round's prompts), 757 and 858 (the implementer's step 3, and its one-criterion form);
  `skills/fix/SKILL.md` lines 330, 748 and 882 (the "the check:" lines), 414 (the fixer's step 4), 500 and 502 (the
  fast lane's affected check and its fallback). `skills/workflow/SKILL.md` ("Verify before every commit", lines 238 to
  256) gives the rules of the quick and the affected check. `agents/tester.md` step 4 says "the project's check is in
  your prompt". `skills/spec` does not run the check.
- **What the skills read of the output.** The first line (`check: QUICK`, `check: AFFECTED`, `check: AFFECTED:`) and
  the last line (`Stopped: ... is red: <its last line>`, `Check: <the last line of the check ...>`, `AFFECTED CHECK
  PASSED`). Nothing between them is read by a rule.
- **What `tests/check.sh` prints** (lines 595 to 876). First the mode line (`check: full, ...`, `check: AFFECTED, ...`,
  `check: QUICK, ...`, `check: only ...`), with `check: AFFECTED: <reason>; running ...` before it on a fallback, and
  for `--affected` the selection lines after it. Then, per step in list order, an empty line, `== <name>`, the step's
  output and `-- <name>: ok (<d>)` or `-- <name>: FAILED (<d>)` (a step whose job died prints
  `(the step ended without a result)` before its FAILED line). Then the `Times:` block, the `check: OVER BUDGET:` line
  when a budget is passed, an empty line, the `SKIPPED:` and `LEFT OUT:` lines, and the summary line, the last line:
  `ALL CHECKS PASSED`, `CHECK FAILED: <names>`, `QUICK CHECK PASSED (...)`, `QUICK CHECK FAILED: <names> (...)`,
  `SELECTED CHECKS PASSED (...)`, `SELECTED CHECKS FAILED: <names> (...)`, `AFFECTED CHECK PASSED (...)` or
  `AFFECTED CHECK FAILED: <names> (...)`. An interruption prints an empty line and `CHECK INTERRUPTED` (exit 130).
  Exit codes: 0 green, 1 a failed step, 2 a usage error or a malformed list. The usage line is
  `usage: tests/check.sh [--quick | --only <step|@group>[,...] | --affected [--within <step|@group>[,...]]] [--jobs <1-16>] [--summary <file>]`,
  repeated in `tests/smoke-check.sh` line 14. The step list has 84 `add` lines.
- **How much the check prints.** `bash tests/check.sh --quick` on this commit, in this session's sandbox, printed
  1082 lines (36,812 bytes) in 6 min 39 s. It was red for reasons of the sandbox, not the code (9 steps, among them
  `smoke-slot.sh` and `smoke-drive.sh`, which need what the sandbox denies), so a green run's count is not measured
  here; the full check runs more steps than the quick one. 626 of its lines start with `== `: the steps' own headers
  and the `== <section>` lines the smoke tests print inside their output (`tests/smoke-check.sh` line 47,
  `echo "== order and verdict"`, and the like). The quiet form of a green run prints 3 lines. The last full check
  on this machine (the time record `nightmill-check.tsv`) failed after 404 s.
- **The run permissions and #213.** `/init`'s rule D writes `Bash(bash "<P>/scripts/slot.sh" *)`
  (`skills/init/SKILL.md`, "D. The scripts"), so every argument list of the slot script matches it, `--quiet`
  included: no new rule is needed. `<P>` holds the plugin's version, so after the upgrade `/init` runs again, as after
  every upgrade until #213 (README, "Re-running"). The quick check's rule is the exact text `Bash(<C> --quick)`; a
  quiet quick check would need a new rule, which is one reason it is left out (Not done).
- **The tests that pin the command's text.** `tests/lint.sh` lines 659 to 664 require the substring
  `scripts/slot.sh" --run-check --slot <n>` in `next` and `fix`; `tests/test-checkpoints.sh` line 96 and
  `tests/test-next-status-line.sh` line 73 look for the same substring or `--run-check --slot <n>`. Each stays a
  substring of the quiet form. `tests/smoke-slot.sh` lines 729 to 905 hold the cases of `--run-check`, with a fake
  check (`$FAKE`, modes) and the refusals (`refuse usage ...`).

## Decisions

1. **The flag: `--quiet`, on both commands.** `slot.sh --run-check --slot N [--affected] [--quiet]`, in any order, as
   the other flags. `--quiet` with any other mode, or without `--run-check`, is a usage error (the usage line on
   standard error, exit 1, nothing runs). Given twice it is the same as once, as `--affected`. `tests/check.sh` takes
   `--quiet` with every mode and with `--jobs` and `--summary`; given twice it is a usage error (exit 2), as every
   other option there. The usage lines become
   `usage: slot.sh ... | --run-check --slot N [--affected] [--quiet]` and
   `usage: tests/check.sh [--quick | --only <step|@group>[,...] | --affected [--within <step|@group>[,...]]] [--jobs <1-16>] [--summary <file>] [--quiet]`.
   `slot.sh` never passes `--quiet` to the check: a project's check command is run as given (the issue's Out of scope),
   with ` --affected` appended exactly as today. The quiet form is `slot.sh`'s own reading of the output.

2. **The file.** `<root>/.slots/slot-<N>.check.log`, `<root>` the slot root as `slot.sh` resolves it (the same form
   as the slot path the skills already use: `/c/...` under Git Bash, `/...` elsewhere), `<N>` the slot number without
   leading zeros. One file per slot, the last quiet run's: `slot.sh` creates the folder when it is missing
   (`mkdir -p`), empties the file before the check starts, and the check writes into it standard output and standard
   error together (`bash -c "$check_cmd" > <file> 2>&1`), in the order the check writes them. Nothing removes it: a
   `--release`, a `--reap` or the next take leaves it, and the next quiet run in that slot replaces it. The file is
   outside the slot's worktree, so `git status` and the changed paths of `--affected` never see it. When the folder
   cannot be made or the file cannot be emptied (it is a directory, or the folder is read-only), `slot.sh` prints
   `slot: cannot write <file>; the check's output follows in full` on standard error and runs the check as without
   `--quiet` (the check's output, the check's exit code).

3. **What the quiet form prints for a check with steps.** After the check ends, `scripts/lib/check-quiet.awk` reads
   the file. The *first line* is the first line of the file that is not empty, the *last line* the last one that is not
   empty, a line being empty when it is empty after its trailing carriage return is cut. A *result line* is a line that
   is exactly `-- <name>: ok (<d>)` or `-- <name>: FAILED (<d>)`, `<d>` any text without `)`. The blocks are found
   from the top: at a line `== <name>` that is in no block, a *step block* begins when a result line of the same
   `<name>` comes later, and it ends at the first such line; the lines between are its *body*, whatever they look
   like (the smoke tests print their own `== <section>` and `-- ...` lines, facts), and the search goes on after its
   end. A `== <name>` line with no later result line of its name begins no block, and the search goes on at the next
   line. The output has *steps* when it has at least one block. Lines are matched with their trailing carriage return
   cut, and printed as the file has them. With
   steps, and with at least one block that ends in FAILED, the quiet form prints, in this order:
   1. the first line;
   2. for each block that ends in FAILED, in file order: its `== <name>` line; its body, or when the body has more
      lines than it may print, the line `... <k> earlier lines of <name> left out` and then the last lines it may
      print; and its `-- <name>: FAILED (<d>)` line. A step may print at most 40 lines of its body, and all steps
      together at most 200: a step prints the smaller of 40 and what is left of the 200, so a step after the 200 are
      used prints its `==` line, `... <k> earlier lines of <name> left out` (all of its body) and its FAILED line;
   3. the file line (decision 4);
   4. the last line.
   The first and the last line are never printed twice: a body line that is the first or the last line is left out of
   the body (and not counted in `<k>`); it is matched by its position in the file, not by its text, so a body line
   that only reads the same as the first or the last line is printed. The blocks that end in `ok`, the lines outside the blocks (for
   `tests/check.sh`: the selection lines, the `Times:` block, the budget line, `SKIPPED:` and `LEFT OUT:`) and the
   empty lines are not printed. For a green run with steps, the quiet form prints the first line, the file line and the
   last line.

4. **The file line and the summary line.** The file line is exactly
   `check: the whole output is in <file> (<n> lines)`, `<n>` the number of lines of the file (a last line without a
   newline counts). It is always printed, one line before the last line, so the last line of the quiet form is the
   check's summary line and its first line is the check's first line. When the file has one line that is not empty, the
   quiet form prints the file line and then that line. When it has none, it prints only the file line. In no case does
   a line of the quiet form other than the check's own first line start with `check: QUICK` or `check: AFFECTED`.

5. **A check without the step structure.** When the output has no ended block (a project's own check), or has steps
   but the check exited non-zero with no block that ends in FAILED (a usage error, a crash after the last step), the
   quiet form prints the first line; when the exit code is not 0, the lines between the first and the last line, or
   when there are more than 80, the line `... <k> earlier lines left out` and then the last 80 of them; the file line;
   and the last line. Empty lines among them are printed as they are. A green run without steps prints the first line,
   the file line and the last line. The quiet form never guesses another structure.

6. **The exit code.** `slot.sh --run-check --quiet` exits with the check's exit code, whatever it printed; the filter
   cannot change it (a failing `awk` prints `slot: the output could not be read; it is in <file>` on standard error and
   the exit code is still the check's). A refusal before the check starts exits 1 as today. An interrupted `slot.sh`
   (INT or TERM) exits 130 or 143 as today and prints, from its EXIT trap, only
   `check: interrupted; the output so far is in <file>` on standard output. The refresher of iteration 78 runs as
   today. The check's standard input stays `slot.sh`'s.

7. **`tests/check.sh --quiet`: one line per failed step.** The check runs the same steps in the same order and with
   the same limit; only what it prints changes. It prints:
   1. the lines it prints today before the first step that start with `check: ` (the fallback line
      `check: AFFECTED: <reason>; running ...` when there is one, then the mode line), but not the selection lines of
      `--affected`;
   2. for each step that fails, in list order, its result line, exactly `-- <name>: FAILED (<d>)` as without
      `--quiet`;
   3. the summary line, unchanged.
   It does not print the empty lines, the `== <name>` lines, any step's output (with one job, a step's standard output
   and error go to `/dev/null`; with more, to the log file of today, which is not printed), the `-- <name>: ok` lines,
   `(the step ended without a result)`, the `Times:` block, the `check: OVER BUDGET:` line, or the `SKIPPED:` and
   `LEFT OUT:` lines. On an interruption it prints `CHECK INTERRUPTED` without the empty line before it. Standard error
   is as today (the notes of the configuration and the usage line). The `--summary` file and the time record are
   written as without `--quiet`. The exit codes are those of today (0, 1, 2, 130). A full run on `slot.sh --quiet`
   still prints the failing steps' bodies, since `slot.sh` reads the full output (decision 1).

8. **The skills and the roles.** Every place of the facts writes the quiet form:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --quiet` for the check and
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --affected --quiet` for the affected check;
   "or with `--affected`" becomes "or `... --run-check --slot <n> --affected --quiet`". The quick check stays
   `cd <absolute slot path> && <verification.check> --quick`. `skills/check/SKILL.md` gets the rule, in these words or
   closer: "In a slot the check runs quiet: it prints the check's first line, the lines of the failing steps, the line
   `check: the whole output is in <file> (<n> lines)` and the check's summary line. Read that file only when the check
   is red and the printed lines do not show the cause, and then only the part you need (the failing step's lines, with
   an offset and a limit, or a search for its name); never after a green check." `skills/workflow/SKILL.md` ("Verify
   before every commit") gets one sentence that points to it: "The check in a slot runs with `--quiet` (the check
   skill): its file is read only for a failure." In the prompts of `/next` and `/fix` the "the check:" line gains
   "(quiet: read the file it names only when it is red)". `agents/tester.md` step 4 gains: "The check in your prompt
   prints only what failed and names a file with its whole output; read the file only when the printed lines do not
   show why a test fails." The first-line and last-line rules of the skills do not change (decision 4). The check at
   the repository root (`/nightmill:check` outside a slot) runs `verification.check` as today.

9. **The README.** The `scripts/slot.sh` row of the table of pieces gets `--run-check --slot N [--affected] [--quiet]`;
   "The run permissions" says that the full and the affected check are written as
   `bash "<plugin>/scripts/slot.sh" --run-check --slot <n> [--affected] --quiet` and fall under the slot script's rule;
   the paragraph on `--run-check` (line 704) gets two sentences: what `--quiet` prints and where the file is
   (decisions 2 to 5); the paragraph on `tests/check.sh` (line 1385) gets one sentence on `--quiet` (decision 7).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The slot script's run of the check has a quiet form that prints the failing steps' output and the summary line only (it also prints the check's first line and the file line; the failing steps' output is capped at 40 lines per step and 200 in all, 80 for a check without steps) | Decisions 1, 3, 5 |
| 2 | The full output is kept in a file the quiet form names | Decisions 2, 4 |
| 3 | The skills and the roles use the quiet form and read the file only for a failure | Decisions 8, 9 |
| 4 | The exit code and the summary line are those of the check | Decisions 4, 6, 7 |
| 5 | nightmill's own check has a quiet form that prints one line per failed step | Decision 7 |

## Tests

New cases go into `tests/smoke-slot.sh` after "run-check refusal" (section `run-check quiet (iteration 109)`), with
the fake check given new modes that print a fixed output and exit with a fixed code, and into `tests/smoke-check.sh`
(section `== quiet`), against fixture steps (`NIGHTMILL_CHECK_STEPS`) and the fixed clock, so every `<d>` is `0s`.

- Criterion 1: `run-check quiet: failing steps`: a fake that prints `check: full, 4 at a time (x)`, an ok block `a`
  with 5 body lines, a FAILED block `b` with 50 body lines, an ok block `c`, a `Times:` block, `SKIPPED: s` and
  `CHECK FAILED: b`, exit 1. Asserts standard output is exactly: the mode line, `== b`,
  `... 10 earlier lines of b left out`, the last 40 body lines of `b`, `-- b: FAILED (0s)`, the file line, `CHECK
  FAILED: b`; standard error is empty.
- Criterion 1: `run-check quiet: sections inside a step`: the FAILED block `b` holds the body lines `== part one`,
  `-- part one: ok (0s)` and `-- x: FAILED (1s)`. Asserts all three are printed as body lines of `b`, and `b` is
  printed with its own `== b` and `-- b: FAILED (0s)` lines. A line `== stray` with no result line, before block `a`,
  begins no block, and `a` and `b` are still found.
- Criterion 1: `run-check quiet: the cap of 200`: six FAILED blocks of 50 body lines each. Asserts blocks 1 to 5 print
  40 lines each, block 6 prints `== f`, `... 50 earlier lines of f left out` and its FAILED line.
- Criterion 1: `run-check quiet: green`: the same structure with every block ok, exit 0. Asserts exactly three lines:
  the mode line, the file line, `ALL CHECKS PASSED`.
- Criterion 1: `run-check quiet: no steps`: a fake that prints 100 numbered lines, exit 3. Asserts: line 1,
  `... 18 earlier lines left out`, lines 20 to 99, the file line, line 100. The same fake with exit 0 prints line 1,
  the file line, line 100. A fake with a usage line and exit 2 after two ok blocks prints its lines as a check without
  steps (decision 5).
- Criterion 1: `run-check quiet: carriage returns`: blocks whose lines end in `\r` are found, and the printed lines
  keep their `\r`.
- Criterion 1: `run-check quiet refusals`: `--quiet` alone, `--quiet --status`, `--quiet --slot 1` without
  `--run-check`: the usage line, exit 1, the check did not run; `--run-check --slot 1 --quiet --quiet` runs.
- Criterion 2: `run-check quiet: the file`: the file line names `<root>/.slots/slot-1.check.log`, the file holds the
  fake's standard output and standard error in full (byte for byte, the fake writing them one after the other), `<n>`
  is its line count; a second run with another output replaces it; a missing `.slots` is created. With the file made a
  directory: the stderr note of decision 2, the fake's output in full on standard output, the fake's exit code. A
  `git -C <slot> status --porcelain` after the run is empty.
- Criterion 3: `tests/lint.sh` (section `the check runs quiet in a slot`): in `skills/check`, `skills/next` and
  `skills/fix` every occurrence of `--run-check --slot <n>` is followed by ` --quiet` or ` --affected --quiet`;
  `skills/check/SKILL.md` contains `check: the whole output is in`, `skills/workflow/SKILL.md` contains
  `its file is read only for a failure`, and
  `agents/tester.md` contains `names a file with its whole output`; the README contains `[--affected] [--quiet]`.
  That a session reads the file only for a failure is shown only by the manual check.
- Criterion 4: `run-check quiet: exit codes and the last line`: exits 0, 1, 3 and 4 of the fake are passed through;
  the last line of standard output equals the fake's last non-empty line, also when the fake ends with two empty
  lines; the first line equals the fake's first non-empty line; a one-line output prints the file line and that line;
  an empty output prints only the file line; with `--affected` the fake sees `--affected` and not `--quiet` in its
  arguments. `run-check quiet: interrupted`: a fake that waits, `slot.sh` sent TERM: exit 143 and the one line of
  decision 6.
- Criterion 4 and 5: `smoke-check.sh` `== quiet: the same verdict`: for the full mode (green and with failures), with
  `--jobs 1` and `--jobs 4`, `--quick`, `--only` and `--affected` (with `NIGHTMILL_CHECK_PATHS` and a fallback), the
  last line and the exit code of the quiet run equal those of the run without `--quiet`, and the first line too.
- Criterion 5: `smoke-check.sh` `== quiet: one line per failed step`: steps `a` ok, `b` failing with output, `c` ok,
  `d` failing, `s` skipped. Asserts standard output is exactly `check: full, ...`, `-- b: FAILED (0s)`,
  `-- d: FAILED (0s)`, `CHECK FAILED: b d`, with `--jobs 1` and with `--jobs 4`; a green run prints the mode line and
  `ALL CHECKS PASSED`; `--affected` prints no selection line; `--quiet --quiet` is a usage error, exit 2, with the new
  usage line (also the `USAGE` of `smoke-check.sh` line 14); `--summary` writes the same file as without `--quiet`.

**The manual check** (`verification.manualCheckText`), after the tests are green:
1. In a project with a check that has steps (this repository in a slot works), start
   `claude --plugin-dir <this checkout>` and run `/nightmill:next <a story>` up to its first check. Watch the session
   run `slot.sh --run-check --slot <n> --quiet`, see three lines when it is green, and not read the file.
2. Make one test fail in the slot and run the check again (or let the implementer meet it). Watch the session or the
   role see the failing step's lines and read the file only when they do not show the cause, in part.
3. Run `/nightmill:fix` on a bug in a project whose check prints no steps (`verification.check` a plain script) and
   watch the affected check fall back on its first line as before and the red run show the last lines.

## Files touched

- `scripts/slot.sh`: `--quiet` in the parsing and the `--run-check` validation, the usage line, the header comment
  (decisions 1 to 6), the quiet run: the file, the fallback, the filter call, the interrupt line. Implementer.
- `scripts/lib/check-quiet.awk` (new): the filter of decisions 3 to 5, with the exit code and the file's path and line
  count passed as variables. Implementer.
- `tests/check.sh`: `--quiet` in the parsing, `USAGE`, the header comment, and what is printed (decision 7).
  Implementer.
- `skills/check/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/workflow/SKILL.md`,
  `agents/tester.md`: the command forms and the sentences of decision 8. Implementer.
- `README.md`: the four places of decision 9. Implementer.
- `tests/smoke-slot.sh`, `tests/smoke-check.sh`, `tests/lint.sh`: the cases of Tests. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 109 (#536): slot.sh --run-check --slot N [--affected] --quiet runs the check as before but keeps its whole output in <slot root>/.slots/slot-<N>.check.log and prints only the check's first line, the lines of each failing step (at most 40 per step, 200 in all; for a check without nightmill's step lines, the last 80 lines of a red run), the line "check: the whole output is in <file> (<n> lines)" and the check's summary line, with the check's exit code; /next, /fix, /nightmill:check in a slot and the roles' prompts use it and read the file only for a failure. tests/check.sh --quiet prints its mode line, one line per failed step and its summary line. Without --quiet both print what they printed before. No config key.
  ```

## Risks

- **A failure whose cause is outside the printed lines.** A step that prints its error early and then 40 lines of
  noise shows only the noise. The `left out` line says so, and the rule of decision 8 sends the session to the file.
  That costs one read, which is still less than the whole output on every turn.
- **A project's check that looks like nightmill's.** Lines `== x` and `-- x: FAILED (...)` in another check are read as
  steps; the result is still a subset of its output with its first and last line, so nothing is lost but lines.
- **A long check prints nothing until it ends.** The Bash tool returns the output at the end in any case, so the
  session sees no difference; a person watching a terminal does, which is why the form is opt-in.
- **Two quiet runs in one slot at once** (a tester and an implementer do not overlap, but a person may run one by
  hand) write the same file: the later run's content wins, and the earlier run's file line points to mixed output.
  The exit codes and the summary lines stay right.
- **bash 3.2 and BSD awk.** The filter uses only POSIX awk (no `gensub`, no arrays of arrays, no `length(arr)`), and
  `tests/check.sh` keeps its forms that work under bash 3.2; the macOS and Windows jobs run by hand before the merge.
- **The amended rules read alone.** Iteration 78 decision 5 still says `--run-check` prints nothing of its own. The
  header comment of `slot.sh` and the README say what `--quiet` adds.

## Size estimate

M: about 40 changed lines in `slot.sh`, 70 in `check-quiet.awk`, 30 in `tests/check.sh`, 25 across the skills and
the agent, 8 in the README, 1 in the changelog, 140 in `smoke-slot.sh`, 70 in `smoke-check.sh` and 15 in `lint.sh`.
399 lines by these counts, at the top of M (101 to 400), in one pull request.

## Not done

- **The quick check stays loud.** `cd <slot> && <verification.check> --quick` is a project's command run as given, and
  its permission rule is the exact text; making it quiet needs a new rule in `/init` and is another story.
- **The check at the repository root** (`/nightmill:check` outside a slot) runs `verification.check` as before; only
  the run through the slot script is quiet.
- **No change to what the check runs**, its steps, their order or the limit of jobs (the issue's Out of scope).
- **No flag for a project's check.** `slot.sh` never appends `--quiet` to `verification.check`; the filter reads the
  output instead.
- **No cleanup of the file.** `slot-<N>.check.log` stays until the next quiet run in that slot; `--release`, `--reap`
  and `/status` do not touch it.
- **`tests/check.sh --quiet` keeps no file.** To see a failing step's output, run it again without `--quiet`, or with
  `--only <step>`; in a slot, `slot.sh --quiet` keeps the file.
- **No new config key** for the numbers 40, 200 and 80, and no quiet default: without `--quiet` nothing changes.
- **CI does not use `--quiet`**: its logs keep the full output.
- **No `-Quiet` in `tests/check.ps1`.** The PowerShell files are frozen (decision 0004), so `check.ps1` stays
  untouched; a PowerShell prompt keeps running the quick check as before, and `bash tests/check.sh --quiet` is there
  for anyone who wants the quiet form.

## Left

- **The numbers are the writer's.** 40 lines per failed step, 200 in all and 80 for a check without steps are not in
  the issue; the maintainer may change them at approval.
- **The path under Git Bash.** The file line uses the form `slot.sh` resolves (`/c/...`), as the slot paths the skills
  already read do. Whether every tool of a Windows session reads that form was not run here; the manual check on
  Windows, or the Git Bash CI job, does not show it either.
- **The quick check's output** stays whole (Not done); quieting it needs a new `/init` rule, a separate story if
  wanted.
