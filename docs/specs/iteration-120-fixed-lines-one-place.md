# Iteration 120: the fixed lines of /next, /fix, /spec and the workflow rules come from one file, printed by scripts/line.sh

Status: delivered in iteration 120 (PR #615)

Story #547 of epic #533 (reducing the tokens spent), after #540 to #546 (iterations 113 to 119). Today the skills a
run loads carry their fixed lines word for word: each stop line, each line the session posts as a comment or passes on
as a withheld-auto-merge line, each line it prints along the way and each fixed line of a final message. Each comes
with its `<placeholders>`, and the model copies it out. This iteration moves every such line of the five folders
`skills/workflow`, `skills/next`, `skills/fix`, `skills/spec` and `skills/shared` into one data file,
`scripts/lib/lines.txt`. There each line has a key and `{placeholders}` (decisions 1 to 4). A new command,
`scripts/line.sh <key> <name>=<value>...`, prints the line with its values. It fails for an unknown key or a missing
value (decision 5). The skills name the key and its values where they carried the text (decision 6). A test per key
compares the printed line with the text the skill carried before (decision 7). The lint fails on a key no skill uses
and on a fixed line written in a skill (decision 8). What a run prints does not change; only who writes the words
changes. The story comes in two pull requests (decision 11): first the file, the command and their tests, then the
skills and the lint. Files that change: `scripts/line.sh` (new), `scripts/lib/lines.awk` (new),
`scripts/lib/lines.txt` (new), `tests/smoke-line.sh` (new), `tests/test-lines-today.sh` (new),
`tests/fixtures/lines/today.txt` (new), `tests/test-fixed-lines.sh` (new), the Markdown files of the five folders that
carry a fixed line, the `SKILL.md` of every skill that reads a file of `skills/workflow` or `skills/shared`,
`skills/init/SKILL.md`, `tests/lint.sh`, `tests/check.sh`, `tests/test-script-help.sh`, `tests/test-checkpoints.sh`,
`tests/test-rebase-conflict.sh`, the tests whose pins move (decision 9), `README.md`, `.claude/CLAUDE.md`,
`.github/ISSUE_TEMPLATE/nightmill-bug.yml` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. The command sets no status, runs no `gh` and no
  `git`, and only prints. No decision record changes or is needed.
- **No config key** is added, renamed or removed. The command reads no configuration: every value of a line is passed
  by the session.
- **The slot marker** is not touched. The command never runs `slot.sh` and writes no file.

**Invariants.** **Generic** holds: the file, the command and the fixtures name no project; the test values are
`acme`/`widgets`, `feat/120-x` and the like. **Fixed flow** holds (above). **Bash only** holds: the command and the
tests are bash, the computation is POSIX awk (decision 10), and no PowerShell file is added. **Config-driven** holds:
a line holds no project value; a key name of the configuration in a line (such as `review.maxFixRounds`) is text, and
its value is passed. **Compatible** holds: no marker or key changes. The printed lines are byte for byte those of
before, so `scripts/drive.sh` (`^Stopped:` at line 334, the comment prefix `Stopped by a limit: ` at line 668), the
guard and `resume.sh` (the substring `Auto-merge is not enabled`) read the output of this version as that of the
previous one.

**The manual check applies to both pull requests.** Pull request 1 changes `skills/init` (group D of the run
permissions); pull request 2 changes `skills/workflow`, `skills/next`, `skills/fix`, `skills/spec`, `skills/shared` and
one sentence in the other skills' `SKILL.md` (decision 6). `verification.manualCheckPaths` holds `skills`. No file
under `agents/` or `hooks/` changes. What to watch: where a run printed a fixed line, it now makes one `line.sh` call
and prints the call's output unchanged. A stop is the same line as before. A call that fails stops the run with the
call's own `Stopped:` line. The steps are at the end of Tests.

**Shells and smoke steps.** `scripts/line.sh` gets its smoke steps in the new `tests/smoke-line.sh` (the bench rule).
They run in bash on Ubuntu in every pull request's CI. In bash 3.2 with the BSD tools on macOS and in Git Bash on
Windows they run weekly and on a release pull request. The change can break bash 3.2 or Git Bash: arguments with
quotes, `$` and backslashes, `ENVIRON` in BSD awk, a CRLF checkout of `lines.txt`, UTF-8 in a value. So the macOS
and Git Bash jobs are run by hand before each of the two merges (`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit c382467 (main, after iteration 119 was delivered); every finding still holds.

- **The five folders** hold 24 Markdown files, 4213 lines (`cat skills/{workflow,next,fix,spec,shared}/*.md | wc -l`).
  127 of those lines name `Stopped:`. They hold 93 code spans that begin `Stopped: ` and go on, 77 of them distinct.
  They also hold 4 distinct spans that begin `Stopped by a ` (`grep -oE` of `` `Stopped: [^`]+` `` and
  `` `Stopped by a [^`]+` ``, `sort -u`), 81 distinct stop spans in all. 18 of the 81 have a fixed head (as in the
  next bullet but one) that a file under `scripts/` holds, so about 63 are stop lines of the skills. Beside the stops
  they carry about 60 further printed, posted or passed-on lines of their own in code spans and fenced blocks, among
  them `The claim comment could not be posted: ...`, the `Auto-merge is not enabled: ...` lines the skills post with
  `gh pr comment` (`git.mergeFlags is "<value>"; ...`, `it changes <the first such path>, ...`,
  `the changed paths could not be listed ...`, the guard's line, the rebase-conflict draft line of
  `skills/workflow/ci.md`), the `Check fix round <k> of ...` comment, the rebase-conflict comment and its tails, the
  split comment of `/spec` and the final messages of `skills/workflow/findings.md`. In all, about 120 fixed lines. The
  lines a script prints or builds are not among them (next bullet but one).
- **Outside the five folders** `skills/bug`, `story`, `triage`, `retro`, `check` and `control` hold 11 more distinct
  `Stopped: ` spans and their own `Not filed:`, `Not run:` and `Not triaged:` lines. `skills/init` holds the lines of
  its plan. Every skill but `status` and `models` names a file of `skills/workflow` (`asking.md`, `parallel.md`,
  `roles.md`) and reads it during a run.
- **Lines a script prints.** Many lines the skills quote are printed by a script, and the skill only tells the session
  to print them. Of 136 distinct spans in all skills with a stop, comment or final-message prefix, 33 have a fixed head (the text
  before the first `<`, cut to 40 characters) that a file under `scripts/` holds. Examples: the gate's
  `Stopped: paused: ...` and `Stopped: limit: ...` lines, `tester-files.sh`'s
  `Stopped: the tester returned failed: it deleted <path>`, `watch-checks.sh`'s `Checks of PR #<pr> are green ...`.
  Among the lines the skills quote beside the stops: `pick.sh`'s `Nothing is Approved. Run /spec N to write a spec.`
  and `Nothing is Approved or Ready.` (`scripts/pick.sh:473-474`, quoted at `skills/next/SKILL.md:101`), `resume.sh`'s
  `Resuming #<n> at <step>: ...` lines (`skills/workflow/picking.md:21`), the two `nightmill: ...` lines of the
  configuration rule (`skills/workflow/SKILL.md:27,30`, held by `scripts/lib/baseconfig.sh:36,42`, which the scripts
  print on standard error), `approval.sh`'s found, refused, fallback and role-unreadable lines
  (`Approval of #<n>: set to ...`, `Stopped: #<n> was set to ...`, `The board's status change of #<n> to <A> cannot be
  used (<reason>); ...`, `skills/next/SKILL.md:143-151`), and the lines `pr-body.sh` builds (`scripts/lib/prbody.awk`):
  the five withheld lines `Auto-merge is not enabled: not every acceptance criterion is met ...`, `... the fix is not
  verified ...`, `... blocking review findings are still open (see Review).`, `... a dispute over the tester's tests
  is still open ...` and `... the manual check is not done (see How verified).`, and the `Lane:`, `Written by`,
  `Fixed by`, `Manual check:` and `Verdict:` lines. Under decision 1 none of these is a fixed line of the skills.
- **How the scripts print** (`scripts/verdict.sh`, `scripts/pr-body.sh`): the usage line on standard output and exit 0
  for `-h` or `--help` in any position, before anything runs (`tests/test-script-help.sh`). A usage error prints the
  usage line on standard error, nothing on standard output, exit 2. Other failures print one line beginning
  `Stopped: <script>` on standard output. Each script has `set -uo pipefail`, `LC_ALL=C`, no associative array, no
  `mapfile`, regular expressions in variables, and its awk in `scripts/lib/`. A skill names a call as
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh" ...`, the one form `tests/lint.sh` accepts (iteration 110).
- **Bash 5.2** has `patsub_replacement` on by default: `&` in the replacement of `${v//p/r}` stands for the match. A
  substitution in bash would therefore change a value with `&` on one bash and not on another.
- **Pins on the text of fixed lines.** `tests/lint.sh` pins, in `skills/spec/SKILL.md` ("/spec works in a slot"),
  `Slot <s> is held:` (line 1996; the final-message line of `skills/spec/SKILL.md:517`) and
  `Stopped: no slot is free for the spec of #<n>: all <k> slots are busy` (line 1997). In `skills/next/parts.md` ("a
  story in several pull requests") it pins `must not close it, but` (line 2038; the stop of `parts.md:41`) and
  `is closed, but only part <k> of <m> has merged (PR #<pr>); the rest of the story is not done. Fix: gh issue reopen <n>, then /next <n>.`
  (line 2039; the stop of `parts.md:64`). Its other pin there, `Iteration <N>, part <k> of <m>:` (line 2038), is a
  pull request title (decision 1). Four pins hold only a prefix: `Stopped: ` in `/next` and `/fix` (line 725),
  `Auto-merge is not enabled:` in `skills/workflow/findings.md`, `skills/next/SKILL.md` and `skills/fix/SKILL.md`
  (lines 819-821) and in `skills/spec/SKILL.md` (line 1037), and `Stopped: ` in `skills/workflow/parallel.md` (line
  1112). Those files keep each prefix after the change: `/next` and `/fix` in the sentence of decision 6 (its fallback
  `Stopped: line.sh could not run: ...`); `Auto-merge is not enabled: ` as the start of a line the skill refers to
  ("a line beginning `Auto-merge is not enabled: ` that names the trigger", `skills/next/SKILL.md:323-324`,
  `skills/fix/SKILL.md:172-173`) and in the lines `pr-body.sh` builds and the `/spec` body's line, which stay
  (`skills/workflow/findings.md:70`, `skills/spec/SKILL.md:176,396`); `parallel.md` in "its line starts with
  `Stopped: `" (line 135, the gate's line). Of the `tests/test-*.sh`, these pin text of a line of the
  five folders: `test-approval.sh` (the found line `Approval of #<n>: ` and the three stops of the label and review
  route, `skills/next/SKILL.md:168-174`, and the session's own `Stopped: approval.sh failed: ` and fallback forms
  `approval.sh did not run: ` and `approval.sh printed no result`; its pins `Approval of #<n>: set to `,
  `Stopped: #<n> was set to `, `The board's status change of #<n> to ` (also the start of the session's two fallback
  forms, lines 138 and 141) and `the role of <login> on ` are on `approval.sh`'s lines, which it also pins in
  `scripts/approval.sh`),
  `test-checkpoints.sh` (`Stopped: checkpoint after criterion <k> of <c> of #<issue>:`), `test-decision-dialogs.sh`
  (the two `No extra round:` lines), `test-rebase-conflict.sh` (the `Stopped by a rebase conflict:` comment),
  `test-limits-docs.sh` (`Stopped by a limit: `), `test-spec-size-limit.sh`, `test-step-calls.sh`,
  `test-watch-checks.sh`, `test-manual-check-line.sh` and `test-next-status-line.sh` (the withheld lines).
  `test-shared-steps.sh` and `test-shared-steps-sentences.sh` compare `skills/shared/` with its rendered sentences.
  The smoke tests pin lines the scripts print, not the skills.
- **The run permissions**: group D of `/init` has 14 rules (`slot` to `pr-body`), **Count.** is
  `34 + 20 × worktrees.slots` (74 for 2 slots, 114 for 4), "the fourteen scripts of nightmill". The README has
  `**Fourteen scripts**`. These are pinned by `tests/lint.sh`, `tests/test-checkpoints.sh` and
  `tests/test-rebase-conflict.sh`.
- **The evals** `story-not-filed` and `spec-no-board` run with `allowed_tools: [Read, Glob, Grep, Skill]`, so no Bash.
  Their graders accept a line beginning `Not filed:`, or a run that says it stopped and why.

## Decisions

1. **Which lines.** A *fixed line* is a line that a Markdown file of the five folders gives in a code span or a fenced
   block, as fixed words with `<...>` placeholders. The file tells the session to do one of three things with it:
   print it (a stop, a notice, a line of the final message), post it as a comment or as a line of a comment's body,
   or pass it on as a line (a `withheld` entry of `pr-body.sh --add`, `gh pr comment --body "<the line>"`). Every fixed
   line becomes one record of the file. These are no fixed line and stay where they are:
   - commands, and the text of a command's own arguments other than a comment body (titles, commit messages, stash
     messages, branch names);
   - the lines a script prints. The skill names them as "its `Stopped:` line" or "the line it printed", and no longer
     quotes the text;
   - the lines a role writes (result blocks, findings, `Left`, `Cause`, the spec writer's split lines), the evidence
     and items the session writes between fixed lines, and the lines `verdict.sh` and `pr-body.sh` build;
   - the body of the `/spec` pull request and the lines of a spec file (`Status: ...`), the prompts given to an agent,
     and the dialogs of **Asking the maintainer** (`Dialog ...`, `option ...`);
   - example lines that show a form (`#12 is at Approved, not Ready, Spec or Spec review; /next takes it.`).

   A line written the same in several places is one record; two lines that differ in a word are two records.

2. **The file.** `scripts/lib/lines.txt`, UTF-8, read line by line. A carriage return at the end of a line is
   dropped. An empty line, or one that begins with `#`, is a comment. Every other line is a record:
   `<key><TAB><text>`, with exactly one tab. The text is the rest of the line: at least one character, no tab, no space
   at its start or end. Records may come in any order; the implementer groups them by folder under comment headings.
   The file holds no `{` or `}` other than those of placeholders. It is read with awk and bash only (no `jq`), on
   bash 3.2 and Git Bash.

3. **Keys.** `^(workflow|next|fix|spec|shared)\.[a-z0-9]+(-[a-z0-9]+)*$`, at most 48 characters, each at most once in
   the file. The first part is the folder of the file that uses the line, `workflow` for a line used in several
   folders. The rest is 1 to 5 words taken from the line's own text (`next.push-rejected`,
   `workflow.rebase-conflict-comment`, `spec.no-slot-free`).

4. **Placeholders.** Today's `<...>` become placeholders. A placeholder takes the name of the thing it stands for:
   `<branch>` gives `{branch}`, `<the first line of git's message>` gives `{message}`.
   - **Plain**: `{<name>}`, `<name>` `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`, at most 24 characters. A name may appear several
     times in one text; each place gets the same value.
   - **Choice**: `{<name>:<word>=<text>|<word>=<text>...}`, for today's `<A | B>` of fixed texts, such as
     `<Nothing was opened | Auto-merge was not enabled>` or `<finding is | findings are>`. It has 2 to 9 alternatives.
     Each `<word>` has the form of a name and appears once in the choice. An alternative's `<text>` may be empty and
     may hold plain placeholders (`{work:slot=the slot {s}|branch=the branch {branch}|none=nothing}`), `:` and `=`
     (an alternative is split at its first `=`), but no choice and no `|`. A choice name appears once in a text.
   - **Line**: `{<name>:line}`, for today's `<...>` that stands for a whole line another command printed earlier in the
     run: `<the line that withheld it>` of `skills/workflow/findings.md:201` and `<the line>` of
     `skills/spec/extra-round.md:38` (a withheld-auto-merge line, built by `pr-body.sh` or printed by a `line.sh` call).
     It is filled like a plain placeholder, may stand in a choice's alternative, and its value must not be empty. Its
     value is that line as the command printed it, copied unchanged (decision 6), never text the session writes.
   - **A tail of a fixed set.** Today's `<tail>` of `skills/workflow/ci.md:87` (the rebase-conflict comment) and
     `ci.md:93` (its stop) stands for one of the four fixed sentences of `ci.md:98-101`. It becomes a choice,
     `{tail:draft=<the draft tail>|push-rejected=<...>|no-pr=<...>|abort-failed=<...>}`, each alternative the tail's text
     with its plain placeholders (`{pr}`, `{branch}`, `{message}`, `{reason}`). The tails are no records of their own;
     the comment's record and the stop's record carry the same choice, and the cases check both (decision 7).
   - A name is only one of plain, choice and line in a text.
   - An alternative of today that holds a nested alternative becomes two records.

5. **The command.** `scripts/line.sh`, bash, mode 100755. It runs its computation in `scripts/lib/lines.awk`.

   ```
   line.sh <key> [<name>=<value>]... [<key> [<name>=<value>]...]...
   line.sh --check
   line.sh --list
   line.sh -h | --help
   ```

   - The usage line is `usage: line.sh <key> [<name>=<value>]... [<key> [<name>=<value>]...]... | --check | --list`.
     `-h` or `--help` in any position prints it on standard output and exits 0, before anything runs.
   - **Arguments.** An argument of the key form (decision 3) starts a line. An argument `<name>=<value>` (the name
     before the first `=`, of the form of decision 4) gives a value to the key before it. Each argument is a separate
     word: the session writes it in single quotes, and a `'` in a value as `'\''`. A value is any text. A carriage
     return in it is removed, a tab becomes one space, and every other control character but the line feed is removed.
     A value may be empty, and it is inserted as it is, never read again for placeholders. For a choice the value is
     one of its words.
   - **Usage errors** (exit 2, the usage line on standard error, nothing on standard output): no argument; a first
     argument that is not of the key form; an argument of neither form; a name given twice for one key; a value that
     holds a line feed; `--check` or `--list` with another argument.
   - **Printing** (exit 0). One line per key, in the order given, each the key's text with every placeholder replaced
     by its value (a choice by its word's text, with that text's plain placeholders replaced), and one line feed after
     it. Nothing else is written. Every key of the call is checked first, and either every line is printed or none.
   - **Failures**, each with nothing printed but one line on standard output. Only the first fault is named, the keys
     taken in the call's order and, for one key, the cases in the order below:

   | Exit | When | Output |
   |---|---|---|
   | 3 | a key that is not in the file | `Stopped: line.sh: no line has the key <key>. Nothing was printed.` |
   | 4 | a value missing: a plain or line placeholder outside a choice, a choice, or a plain or line placeholder of the chosen alternative, with no value (for a line placeholder: no value or an empty one) | `Stopped: line.sh: <key> lacks <name>[, <name>...]. Nothing was printed.` (every missing name of that key, in the order of the text) |
   | 4 | a name the key has no placeholder for | `Stopped: line.sh: <key> has no placeholder <name>. Nothing was printed.` |
   | 4 | a choice value that is not one of its words | `Stopped: line.sh: <key>: <name> is one of <w1>, <w2>[, ...], not "<the value, cut to 40 characters>". Nothing was printed.` |
   | 5 | the file is missing or unreadable, or fails a check of `--check` | `Stopped: line.sh could not read <path>: <it does not exist \| it cannot be read \| line <i>: <what>>. Nothing was printed.` |

   - **`--check`** checks the file against decisions 2 to 4. It prints nothing and exits 0, or prints one line per
     fault, `line.sh: line <i>: <what>`, and exits 1. `<what>` is one of: `not "<key><TAB><text>"`,
     `the key <key> is not of the form`, `the key <key> is also on line <j>`, `the text begins or ends with a space`,
     `a placeholder is not closed`, `a } without a {`, `the placeholder <name> is not of the form`,
     `the choice <name> has <n> alternatives, not 2 to 9`, `the choice <name> has the word <w> twice`,
     `the word <w> of the choice <name> is not of the form`, `the choice <name> holds a choice`,
     `the placeholder <name> has the mark <m>, not line` (a `{<name>:<m>}` with no `=`, `<m>` other than `line`),
     `<name> is two of a placeholder, a choice and a line`, `the choice <name> appears twice`. A file with no record gives
     `line.sh: line 0: the file has no line`.
   - **`--list`** prints `<key><TAB><text>` per record, in the file's order, with comments left out and carriage
     returns removed. It exits 0, or 5 as above.
   - The command reads only `lines.txt` (found beside it as `$(dirname "${BASH_SOURCE[0]}")/lib/lines.txt`), writes no
     file, makes no temporary file and runs no `git` or `gh`.

6. **How a skill names a key** (criterion 3). Where a file of the five folders carried a fixed line, it carries the
   reference `` `line.sh <key> <name>=<what>...` ``. `<what>` is today's placeholder text (`message=<the first line of
   git's message>`), a choice's words (`outcome=<opened | no-auto-merge>`), or a fixed word where the place knows it
   (`outcome=opened`). The words around it stay: "stop with", "print", "post once with ... only when". In a fenced final
   message, each fixed line becomes its reference line, and the lines a role writes stay between them as they are.
   A reference to the start of a line, used to find an earlier comment, may stay as a code span of that start
   ("starts with `Stopped by a limit: `"). Every `skills/*/SKILL.md` that names `line.sh `, `skills/workflow/` or
   `skills/shared/` carries this sentence once, near its top (line breaks free):

   > **Fixed lines.** `line.sh <key> <name>=<value>...` stands for `bash "${CLAUDE_PLUGIN_ROOT}/scripts/line.sh" <key> '<name>=<value>'...` (each argument in single quotes, a `'` in a value written `'\''`): print, post or pass on the lines it prints unchanged, byte for byte. When it exits other than 0, stop with the line it printed, or, when it printed none, with `Stopped: line.sh could not run: <the first line of its answer, or "exit <c>">`, as for the skill's other `Stopped:` lines.

   The session never types a fixed line of the five folders itself, and the lines it passes on are the command's
   output. So a comment body that has fixed lines and the session's own lines is the command's lines and the
   session's lines in the order the skill gives. A line placeholder (decision 4) is named with a `<...>` that says
   which printed line it takes (`withheld=<the line that withheld it>`), and the session passes that line as the
   command printed it, unchanged; it is never a fixed line typed from a skill. The list of tails at
   `skills/workflow/ci.md:97-101` keeps when each tail applies and names its word of the `tail` choice (`draft`,
   `push-rejected`, `no-pr`, `abort-failed`) in place of its text.

7. **Character for character** (criterion 4). `tests/fixtures/lines/today.txt` holds one case per key, and one more
   per further choice word. The cases are separated by an empty line. Each case is these lines, in order:
   - `key <key>`;
   - `from <path>`, one per file of the five folders that carries the line at the from commit (below);
   - `text <the line as that file carried it, between its backticks or as its fence line, verbatim, a line break inside it written as one space>`;
   - `part <the text of a tail, as ci.md carried it>`, zero or more: for a case of a `tail` choice word (decision 4),
     the tail of that word;
   - `arg <name>=<value>`, zero or more, in the order passed (for a line placeholder, a line a script or `line.sh`
     prints, such as `withheld=Auto-merge is not enabled: the manual check is not done (see How verified).`);
   - `want <the line the skill gave, with the values put in for its placeholders by hand>`.

   The tester writes every case from the skills at the from commit, before `lines.txt` exists. `tests/test-lines-today.sh`
   runs `line.sh <key> <args>` per case and compares standard output with `want` and one line feed, byte for byte. It
   also checks `want` against `text` and each `part`. Each is cut at its outermost `<...>` groups into fixed pieces;
   `want` must begin with the first piece of `text`, end with its last, and hold the pieces of `text` in order, and it
   must hold the pieces of each `part` in order. These two checks run in every clone.

   **The from commit** F is `git merge-base HEAD origin/<base>`, `<base>` being `git.baseBranch` of
   `.claude/nightmill.json` or `main` (as `tests/check.sh` finds it). In a pull request's CI the checkout is the
   pull request's merge commit with `fetch-depth: 0` in every job that runs the test, so F is the tip of the base
   branch the pull request is tested against: pull request 1 and pull request 2 each check at their own base, and a
   fixed line edited on the base branch after pull request 1 merged fails pull request 2 until its record and its case
   are changed to the new text. Then:
   - **The skills at F carry the lines** (no Markdown file of the five folders at F holds `line.sh `, so pull request 2
     has not merged): every `text` and every `part` must be in one of its `from` files at F, both flattened (line
     breaks as spaces, runs of spaces as one), else `FAIL: <key>: <the text | the part> is not in <from> at <F>`; and
     the stops of F are accounted for (Tests).
   - **The skills at F name the keys** (F is a commit of the base branch with pull request 2 in it, as on a push to
     the base branch after it merged): there is no text left to compare with, and the test prints
     `(from-check done: the skills at <F> name the keys)`. The cases were checked at pull request 2's own base before
     it could merge.
   - **No F** (no `origin/<base>` or no merge base in the clone, as in a shallow clone or a copy with no remote): the
     test prints `(no merge base with origin/<base>: from-check skipped)` and checks the rest.

8. **The lint** (criterion 5, and criterion 3's references). `tests/lint.sh` gets the section
   `== fixed lines come from one place`, which runs `bash tests/test-fixed-lines.sh "$PWD"` (rules and break cases,
   as `tests/test-no-powershell.sh` is run). *Spans* are the texts between two backticks on one line of a Markdown
   file. *Fence lines* are the lines between two lines that begin with ```` ``` ````. The *skeleton* of a text has each
   outermost `<...>` (in a skill) or `{...}` (in the file) replaced by `<>` and runs of spaces made one. The *fixed
   length* of a key is the length of its skeleton without the `<>`. The rules, each failing with the line shown:
   1. `line.sh --check` exits 0: `FAIL: scripts/lib/lines.txt: <its lines>`.
   2. **No key unused.** Every key of the file is named as `line.sh <key>` in a Markdown file of the five folders:
      `FAIL: scripts/lib/lines.txt: the key <key> is used by no skill`.
   3. **No unknown key.** Every `line.sh <key>` named in a `skills/*/*.md` is a key of the file:
      `FAIL: <file>:<n>: line.sh <key>: no such key`.
   4. **The values named** (criterion 3). In a span or fence line that begins `line.sh <key>`, every `<name>=` is a
      placeholder of the key, every plain or line placeholder outside a choice and every choice of the key is named,
      and the value named for a line placeholder is a `<...>` (the printed line it takes), never written text:
      `FAIL: <file>:<n>: line.sh <key>: <name> is not a placeholder of it | lacks <name> | <name> is a line: name the printed line as <...>`.
   5. **No copy.** No span or fence line of the five folders has a skeleton that contains the skeleton of a key of
      fixed length 20 or more: `FAIL: <file>:<n>: writes the line of <key>; name the key`.
   6. **No stop written.** No span or fence line of the five folders begins `Stopped: ` or `Stopped by a ` and goes on
      past those words, unless its skeleton is the start of the skeleton of a key (a reference to a line's start) or
      it is the fallback span of decision 6:
      `FAIL: <file>:<n>: a fixed line written in a skill: <the span, cut to 80 characters>`.
   7. **Named where carried** (criterion 3). Every `from` file of `today.txt` names `line.sh <key>` of its case:
      `FAIL: <from>: carried <key> and does not name it`.
   8. **The sentence** (criterion 3). Every `skills/*/SKILL.md` that names `line.sh `, `skills/workflow/` or
      `skills/shared/` carries the sentence of decision 6, flattened: `FAIL: <file>: lacks the Fixed lines sentence`.

   **What the lint does not catch.** Rule 5 leaves short lines to the code review (`Decision needed:` is a key of
   fixed length 16 and also a word the prose cites). Rule 6 catches every new stop line in the five folders. A new
   fixed line that is not a stop and copies no key of fixed length 20 or more (a new notice, comment or final-message
   line with words of its own, or a copy of a short key) passes the lint; only the code review finds it. So criterion
   5's "a fixed line written in a skill" is met by the lint for stops and for copies of a key of fixed length 20 or
   more, not for every kind of line (Criteria and rules, Not done, Left).

9. **Pins that move** (pull request 2). Every pin of a test or of `tests/lint.sh` on the text of a line that leaves a
   skill moves; none is dropped. A pin `<file>` holds `<a part of the line>` becomes two pins: the record of the key in
   `line.sh --list` holds the same part (each `<...>` as its `{name}`), and `<file>` names `line.sh <key>`. In
   `tests/lint.sh` that is, for each of the pins of Facts:
   - `Slot <s> is held:` and `Stopped: no slot is free for the spec of #<n>: all <k> slots are busy` (lines
     1996-1997): the records of their two `spec.` keys hold `Slot {s} is held:` and
     `Stopped: no slot is free for the spec of #{n}: all {k} slots are busy` (the names as the implementer chose
     them), and `sp_need skills/spec/SKILL.md` gets `line.sh <key>` of each in their place;
   - `must not close it, but` and the closed-too-early line (lines 2038-2039): the records of their two `next.` keys
     hold `must not close it, but` and the line with `{k}`, `{m}`, `{pr}` and `{n}`, and `pr_need skills/next/parts.md`
     gets `line.sh <key>` of each in their place; `Iteration <N>, part <k> of <m>:` stays as it is (a title);
   - the four prefix pins (lines 725, 819-821, 1037 and 1112) stay as they are, because each file keeps its prefix
     (Facts). Should a file lose it all the same, the pin moves as above: a record whose text begins with the prefix,
     and `line.sh <key>` of that record in the file.
   A pin on a line a script prints, which the skill no longer quotes (decision 1), moves the same way to the script:
   the script holds the same part (as `test-approval.sh` already pins `scripts/approval.sh`), and the skill names the
   script's call and says it prints its line. The tests of Facts are the ones known; any other test that pull request
   2 turns red for this reason is moved the same way. The shared-step fixtures are updated to the new text of
   `skills/shared/`.

10. **Portability.** `line.sh` and the new tests run under `set -uo pipefail` with `LC_ALL=C`. There is no
    associative array, no `mapfile`, no `${x,,}`, and `[[ =~ ]]` is used only with the pattern in a variable. Values
    reach awk through the environment (`ENVIRON["NM_LINE_V<i>"]`), never through `-v`, so a backslash stays as
    written. The awk replaces with `index` and `substr`, never `sub`/`gsub`, so `&` and `\` stay. The substitution is
    not done in bash, which is not the same on bash 3.2 and 5.2 (Facts). The awk is POSIX (no `gensub`, no `asort`, no
    `length(array)`).

11. **Two pull requests.** Pull request 1 ships the file with every fixed line of the five folders, the command, their
    tests and the listings. No skill calls the command yet, so lint rule 2 is not yet in force. Criterion 1's
    implementer launch writes the file with `--check` and `--list`, and criterion 2's adds the printing. Pull request 2
    changes the skills, adds `tests/test-fixed-lines.sh` and its lint section, and moves the pins. The lines are proved
    equal to today's before a run depends on them, and pull request 2's review reads only the skills' change. Between
    the two merges the lines are in both places; the skills still govern. A fixed line that changes on the base
    branch between the two merges, or a stop added there, fails pull request 2's `tests/test-lines-today.sh` at its
    own from commit (decision 7); pull request 2 then changes the record and its case (or adds them) to the line of
    that base. Pull request 1 writes the CHANGELOG entry.

12. **The run permissions.** `line` joins group D of `/init` as its last name: 15 rules, **Count.**
    `35 + 20 × worktrees.slots` rules and one directory (75 for 2 slots, 115 for 4), "the fifteen scripts of nightmill".
    A story that adds a script and merges first moves each number by one more; the second to merge rebases and takes
    them.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Every fixed line of the skills is in one file with a key and its placeholders | Decisions 1, 2, 3 and 4 (the five folders: Left) |
| 2 | A command prints the line for a key and its values, and fails for an unknown key or a missing value | Decisions 5 and 10 |
| 3 | The skills name keys where they carried the text | Decision 6; decision 8 rules 3, 4, 7 and 8 |
| 4 | The printed lines are those of today, character for character | Decision 7 |
| 5 | The lint fails on a key no skill uses and on a fixed line written in a skill | Decision 8 rules 1, 2, 5 and 6; decision 9. Partly: the lint fails on a written stop and on a copy of a key of fixed length 20 or more, not on a new line of another kind with words of its own (decision 8, Not done, Left) |

## Tests

**`tests/smoke-line.sh`** (new, pull request 1, criterion 2). It runs `scripts/line.sh` from a copy of the plugin's
`scripts/` in a temporary folder whose `lib/lines.txt` is a test file: a plain key, a key with a placeholder used
twice, a choice with an empty alternative, and a choice whose alternative holds a placeholder. A `git` shim and a
`gh` shim log every call. The test file also has a key with a line placeholder, one with a line placeholder in a
choice's alternative, and a key with a `tail`-like choice whose alternatives hold placeholders shared with the rest of
the text. Each step checks the exit code, the whole standard output and the whole standard error:

1. **Usage.** `-h` and `--help`, first and last: the usage line, exit 0. Each usage error of decision 5 gives exit 2,
   the usage line on standard error and nothing on standard output.
2. **Printing.** One key; three keys in one call, in order; a placeholder used twice; each choice word; a choice word
   whose text holds a placeholder; an empty value. Values with `$(touch x)`, a backtick, `&`, `\1`, `\n` written as
   two characters, `'`, `%s`, `{branch}` and UTF-8 are printed as written (no file `x` appears, `{branch}` is not
   replaced). A tab becomes a space and a carriage return is removed. A line placeholder takes a whole line with
   `{`, `}`, `<` and `:` in it as written, and so does one in the chosen alternative; each word of the tail-like
   choice prints its alternative with the shared placeholder's one value in both places.
3. **Failures.** An unknown key gives exit 3 and its line. A missing value gives exit 4 and `lacks` with every missing
   name; so does a choice word whose alternative's placeholder is missing, and so does a line placeholder given an
   empty value. A name the key has not, and a choice value
   not among the words, give exit 4 and their lines. With a good key first and a bad one second, nothing of the first
   is printed. Each failure prints exactly its one line.
4. **The file.** A missing `lines.txt` and an unreadable one give exit 5 and their lines. `--check` on each fault of
   decision 5 prints exactly its line and exits 1, and so does printing with that file (exit 5,
   `line <i>: <what>`). A file checked out with CRLF prints the same bytes as with LF. `--list` prints the records
   and leaves the comments out.
5. **What it touches.** The logs hold no `git` and no `gh` call. A listing of the temporary folder, `$TMPDIR` included,
   is the same before and after every step.

**`tests/test-lines-today.sh`** (new, pull request 1, criteria 1 and 4), on `tests/fixtures/lines/today.txt`:

- Criterion 1: `line.sh --check` on the real file exits 0. Every key of `line.sh --list` has a case, and every case's
  key is in the file. Every choice word has a case, and every case of a `tail` word has its `part`. While the skills at
  the from commit F carry the lines (decision 7), every distinct span of the five folders at F that begins
  `Stopped: ` or `Stopped by a ` and goes on is accounted for in one of three ways. Its skeleton equals the skeleton
  of a case's `text`; or it is the start of one; or its fixed head, the text before the first `<` cut to 40
  characters and at least 16 long, is in a file under `scripts/` (a script's line, decision 1). Otherwise the test
  prints `FAIL: <file>: the stop <span> has no key`. This accounting is done, or skipped, with the from-check.
- Criterion 4: per case, decision 7: the output against `want`, `want` against `text` and each `part`, and `text` and
  each `part` against the `from` files at F.
- The from commit, in a temporary repository with its own bare `origin` (criterion 4 at each pull request's base):
  a base branch whose skill carries a case's text gives a pass; a further commit on that base branch that changes one
  word of the text, merged into the branch under test, gives `FAIL: <key>: the text is not in <from> at <F>`; a stop
  added on the base branch gives `FAIL: <file>: the stop <span> has no key`; a base branch whose skill names
  `line.sh ` gives `(from-check done: the skills at <F> name the keys)` and a pass; a clone with no `origin` gives
  `(no merge base with origin/<base>: from-check skipped)` and a pass. The output-against-`want` check fails in each
  of these repositories when a case's `want` is changed by one byte.

**`tests/test-fixed-lines.sh`** (new, pull request 2, criteria 3 and 5), run by the lint section of decision 8. It
checks the eight rules on the repository. It then copies `skills/`, `scripts/` and the fixture to a temporary folder
and breaks each rule there once: it adds a key to `lines.txt` that no skill names; writes `line.sh next.nope` in
`skills/next/SKILL.md`; drops a value from a reference; gives a line placeholder of a reference written text in place
of its `<...>`; writes the text of a key of fixed length 20 or more into a
span of `skills/fix/SKILL.md`; writes `` `Stopped: something new happened.` `` into `skills/spec/SKILL.md`; removes a
reference from a `from` file; removes the sentence from `skills/bug/SKILL.md`. Each break makes the rule fail with its
line and exit 1. It also checks that these pass: a span that is the start of a key's line
(`` `Stopped by a limit: ` ``); the fallback span; and a span `` `Stopped: ` `` alone.

**Pins that move** (decision 9). Pull request 1: `tests/lint.sh` gets `15 rules`, `the fifteen scripts of nightmill`,
`**Fifteen scripts**` and a group-D case for `line`. `tests/test-checkpoints.sh` and `tests/test-rebase-conflict.sh`
get `35 + 20 × worktrees.slots`, with `lacks '34 + 20 × worktrees.slots'`. `tests/test-script-help.sh` gets `line` in
its list, between `history` and `load`. `tests/check.sh` gets `add bash smoke-line.sh` and
`add bash test-lines-today.sh` in name order, and three maps:
`map scripts/line.* smoke-line.sh,test-lines-today.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh`,
`map scripts/lib/lines.* smoke-line.sh,test-lines-today.sh` and `map tests/fixtures/lines/* test-lines-today.sh`.
Pull request 2: `add bash test-fixed-lines.sh`, and `test-fixed-lines.sh` joins those three maps and `map skills/*`. The
pins of decision 9 move in `tests/lint.sh` and the tests of Facts. `tests/test-docs-low-gaps.sh` passes once `.claude/CLAUDE.md` and the bug
form name `line`.

- Criterion 1: test-lines-today (the file's check, a case per key, the stops of the from commit accounted for); lint rule 1.
- Criterion 2: smoke-line steps 1 to 5.
- Criterion 3: test-fixed-lines rules 3, 4, 7 and 8 and their break cases.
- Criterion 4: test-lines-today, per case, at the from commit of the pull request it runs in, and its from-commit
  cases.
- Criterion 5: test-fixed-lines rules 2, 5 and 6 and their break cases; `bash tests/check.sh` green. These show the
  lint failing on an unused key, a written stop and a copy of a key of fixed length 20 or more; no test shows it
  failing on a new line of another kind, because it does not (decision 8). Only the manual check can show that a
  session calls the command where the skill names a key and prints its output unchanged.

**The manual check** (`verification.manualCheckText`), after `/init` has run again with this checkout. It runs in a
scratch project on a board of its own, from another folder, with `claude --plugin-dir <this checkout>` (decision record
0003). After each run, read the session's transcript for its Bash calls and compare each printed line with the line the
skill gave before:

1. **Pull request 1**: `/nightmill:init` reports group D with `line` and `35 + 20 × worktrees.slots` rules. A small
   `/nightmill:next <n>` still runs as before; no skill calls the command yet.
2. **A stop of `/nightmill:next`** (pull request 2): on a story whose spec comment is posted and that an admin set to
   Approved on the board, edit the issue's body, then run `/nightmill:next <n>`. One `line.sh next.<key>` call prints
   `Stopped: the body of #<issue> was edited after the spec comment (<lastEditedAt>). Nothing was changed; the status stays Approved.`
   exactly as before (`skills/next/SKILL.md:121`), and the status stays Approved.
3. **A script's line** (pull request 2, decision record 0007): post the spec comment again as the same login, which
   clears the stop of step 2, and run `/nightmill:next <n>` again, the story still set to Approved on the board by the
   admin and without the label `approved`. `approval.sh` finds the board's status change and prints
   `Approval of #<n>: set to <A> on the board by <login> at <createdAt>, an admin of <o>/<r>.`; the session prints
   that line unchanged with no `line.sh` call for it (decision 1), reads neither the label nor the reviews, and goes
   on to the claim. This run may be the run of step 5.
4. **`/nightmill:spec <n>`** with every slot busy: the `Stopped: no slot is free for the spec of #<n>: ...` line comes
   from one call.
5. **A final message**: a `/nightmill:next <n>` run whose review leaves a blocking finding after the last fix round.
   The fixable-case message has its fixed lines from `line.sh` calls and the reviewer's finding lines between them.
6. **The evals** (pull request 2): the `gh workflow run ci.yml --ref <branch>` run of "Shells and smoke steps" also
   runs the `evals` job (`claude plugin eval`, on `workflow_dispatch`, not blocking). Its summary shows
   `story-not-filed` and `spec-no-board` passing; a run that ends with the fallback stop line counts as a pass when
   their graders accept it. Without the `ANTHROPIC_API_KEY` secret the job does not run, and the step is reported not
   done.

Each step that cannot be performed is reported not done, by the definition of done.

## Files touched

Pull request 1:
- `scripts/line.sh` (new), `scripts/lib/lines.awk` (new): decisions 5 and 10. Implementer.
- `scripts/lib/lines.txt` (new): one record per fixed line of the five folders at its from commit (decision 7), by decisions 1 to 4.
  Implementer.
- `skills/init/SKILL.md`: group D gets `line`, last; decision 12. Implementer.
- `README.md`: a row after `scripts/pr-body.sh`:
  `| scripts/line.sh | The fixed lines of /next, /fix, /spec and the workflow rules, from one file: line.sh <key> <name>=<value>... prints the line of each key of scripts/lib/lines.txt with its values, or stops with one line naming the unknown key or the missing value; --check checks the file, --list prints it. Changes nothing. |`.
  "Run permissions" gets `**Fifteen scripts**`, `line` after `pr-body`, and `35 + 20 × worktrees.slots` rules (75 for
  2 slots). The "Re-running" bullet adds: "Until `/init` runs again after the upgrade to the version of iteration 120,
  every call of `line.sh` prompts in an interactive session and is denied in a headless run, where the skill stops with
  `Stopped: line.sh could not run: ...`." The test commands add
  `bash tests/smoke-line.sh   # line.sh: printing, unknown keys, missing values, the file's form` and
  `bash tests/test-lines-today.sh   # every fixed line prints as the skill gave it`. Implementer.
- `.claude/CLAUDE.md` adds `line` to the scripts line of "Layout"; `.github/ISSUE_TEMPLATE/nightmill-bug.yml` adds
  `line` to "A script (...)". Implementer.
- `tests/smoke-line.sh`, `tests/test-lines-today.sh`, `tests/fixtures/lines/today.txt` (new): Tests. Tester.
- `tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`, `tests/test-script-help.sh`,
  `tests/check.sh`: the pins of pull request 1. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session of pull request 1, exactly:

  ```
  - Iteration 120 (#547): the fixed lines of /next, /fix, /spec and the workflow rules come from one place: scripts/lib/lines.txt holds every stop line, comment line, passed-on line and fixed line of a final message of skills/workflow, next, fix, spec and shared with a key and its {placeholders}, scripts/line.sh <key> <name>=<value>... prints them (and stops with one line for an unknown key or a missing value), the skills name the key and its values where they carried the text, and the lint fails on a key no skill uses and on a fixed line written in those skills. The printed lines are those of before, character for character (tests/test-lines-today.sh, a case per key). /init's run permissions name the script (35 + 20 per slot rules).
  ```

Pull request 2 (decision 6), implementer:
- Every Markdown file of `skills/workflow`, `skills/next`, `skills/fix`, `skills/spec` and `skills/shared` that carried
  a fixed line: the line becomes its reference, and a quoted script line becomes "its `Stopped:` line" or "the line it
  printed" (decision 1). The rules around each line (when it is printed, the dedup of a comment, the order of a body)
  stay word for word.
- The `SKILL.md` of `workflow`, `next`, `fix` and `spec`, and of every other skill that names `skills/workflow/` or
  `skills/shared/` (`bug`, `story`, `triage`, `retro`, `check`, `control`, `init`): the sentence of decision 6.
- `tests/test-fixed-lines.sh` (new), `tests/lint.sh` (the section of decision 8 and the pins of decision 9),
  `tests/check.sh`, the tests of
  decision 9 and the shared-step fixtures: the pins of pull request 2. Tester.

## Pull requests

1. The lines file, the command and their tests (criteria 1, 2, 4)
2. The skills name the keys, and the lint keeps them in one place (criteria 3, 5)

## Risks

- **Not yet allowed.** Until `/init` runs again, every call prompts in an interactive run and is denied in a headless
  one. The run then stops at its first fixed line with `Stopped: line.sh could not run: ...`. The README's
  "Re-running" bullet says so.
- **A run without the Bash tool.** The evals `story-not-filed` and `spec-no-board` allow no Bash. `/story` keeps its
  own `Not filed:` lines, but a fixed line of `skills/workflow` or `/spec` it reaches cannot be printed there, and the
  run ends with the fallback stop line. That line says the run stopped and why, which both graders accept; step 6 of
  the manual check runs the eval suite (`claude plugin eval`, the `evals` job) to see it.
- **A failure that is not a stop.** A call for a notice or a comment that fails stops the run. That is the safe side,
  and it can only come from a reference that names a wrong key or value. Lint rules 3 and 4 catch those for the top
  level, the runtime for a choice's inner placeholder.
- **More calls.** Each fixed line is one Bash call, or one call for several lines printed together. What the epic
  saves is the text of the lines no longer loaded with each skill. The epic's measurements (iteration 107) show
  whether the trade holds.
- **A new line with new words.** Lint rule 6 catches only a stop. A new notice or comment line written in a skill
  passes the lint, and only the code review finds it (decision 8, Not done).
- **A case written from the wrong text, or a line changed between the merges.** The from-check of decision 7
  compares each case with the skills at the from commit of the pull request it runs in, so each pull request checks
  at its own base. In a clone with no merge base it is skipped, and the check says so; every CI job that runs it
  checks out with `fetch-depth: 0`. A line edited on the base branch after pull request 2's last CI run and before
  its squash merge is not seen; the ruleset does not require the branch to be up to date, so the maintainer reruns
  the checks of pull request 2 after a fixed line changed on the base branch.
- **The merge order with another script story.** Group D, **Count.**, the README, the lint's counts, `tests/check.sh`,
  `.claude/CLAUDE.md` and the bug form are shared; the second to merge rebases and takes the next numbers.
- **Pull request 1 touches `.claude/` and `.github/`** (the layout line and the bug form), so auto-merge is withheld
  and the maintainer merges it, after the macOS and Git Bash jobs.

## Size estimate

L. Pull request 1: `scripts/line.sh` about 120 lines and `scripts/lib/lines.awk` about 180. `lines.txt` is about 140
lines (about 120 records and the comment headings). `tests/smoke-line.sh` is about 250. The fixture is about 125 cases
of 5 to 7 lines, about 800 lines, and `tests/test-lines-today.sh` about 150. `/init`, the README, `.claude/CLAUDE.md`,
the bug form and the pins come to about 30, the changelog 1. That is about 1670 lines. Pull request 2: about 120
references and about 40 quoted script lines named instead, in 24 skill files, about 350 changed lines, and the sentence in 11 `SKILL.md`, about 40. Then
`tests/test-fixed-lines.sh` about 250, the lint section and `check.sh` about 10, and the moved pins about 120. That is
about 770 lines.

## Not done

- **The lines of `bug`, `story`, `triage`, `retro`, `check`, `control` and `init`** stay in their skills (Left).
  These skills only get the sentence of decision 6, because they read files of `skills/workflow`.
- **Translating the lines** (the story's Out of scope): the file is not a catalogue per language.
- **Lines a role writes itself** (the story's Out of scope), and the lines a script prints, which stay the script's.
- **Pull request bodies, titles, commit and stash messages, spec lines, agent prompts and dialogs** (decision 1). The
  bodies of `/next` and `/fix` are built by `pr-body.sh`, and the `/spec` body stays its own (iteration 119, Not done).
- **The lines `verdict.sh` and `pr-body.sh` build** do not move into the file.
- **A wording change.** No line is reworded, merged or split beyond decision 4's choice rule; a line read two ways
  today stays two records.
- **A lint for every kind of new fixed line** (part of criterion 5). The lint fails on a written stop and on a copy
  of a key of fixed length 20 or more (decision 8, rules 5 and 6). A new notice, comment or final-message line with
  words no key has, or a copy of a short key, passes the lint and is left to the code review.
- No new config key, no step report, no eval case, and no change to the guard or the driver.

## Left

- **"Every fixed line of the skills"** (criterion 1) is read as the fixed lines of the five folders `skills/workflow`,
  `next`, `fix`, `spec` and `shared`. Those are the folders the story's agent notes name (with `shared`, which holds the
  steps `/next` and `/fix` share since iteration 112), and the text a lights-out run loads. `/init` runs before its own
  run permission for the command exists. `/bug` and `/story` run with a person and have evals without the Bash tool.
  The maintainer may want the other skills in a later story; the file, the command and the lint rules then take them
  by widening "the five folders".
- **Criterion 5 is met in part** (decision 8, Not done): the lint catches a written stop and a copy of a long key,
  not a new line of another kind. The maintainer decides at approval whether that is enough or a later story widens
  the lint (for example by a list of the spans of the five folders that are no fixed line).
- **The forms this spec fixes** are the maintainer's to confirm. They are the choice placeholder for today's `<A | B>` and for the rebase tails, the line placeholder for a line
  another command printed,
  one key per line (a fenced message becomes several references), the failure of any call as a stop, and the fallback
  stop line written out in every `SKILL.md` that reads the shared folders.
