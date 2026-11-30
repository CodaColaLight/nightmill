# Iteration 85: the guard reads commands wrapped in a shell or eval, refuses an unreadable program near a forbidden action, and fails closed

Status: delivered in iteration 85 (PR #440)

Story #254, epic #107 (Hardening from the code review). It closes the gaps of iteration 47's Risks ("Other spellings",
"Fails open") that the security model of iteration 39 lists under #254. After this iteration `scripts/guard.sh` reads
the command string of `sh -c`, `bash -c`, `zsh -c`, `dash -c` and `eval` as a command of its own (decision 1); refuses a
segment whose program is a variable or a substitution when the command could be a merge, a push, a delete or a status
edit (decision 2); refuses a command that runs `gh`, `git` or a shell when the guard itself fails, and lets every other
command through (decisions 3 and 4); reads the hook event from a temporary file, not from `/dev/stdin`, which is what
crashed mawk 1.3.4 (decision 5); and gains `--self-test`, which `/nightmill:init` runs first, stopping when the guard
fails closed, and its report uses to say whether the guard runs on the machine (decisions 6 and 7). The README says
where the guard cannot help and what still holds where it does not run (decision 8). Changes `scripts/guard.sh`, `skills/init/SKILL.md`, `README.md`, `tests/smoke-guard.sh`,
`tests/test-guard-rules.sh` and `CHANGELOG.md`.

## Story trigger and manual check

**Not a story trigger.** Of `escalation.storyTriggers`:

- *A change to the status flow or who sets a status*: no. The eight statuses and who sets them stay; the guard enforces
  the existing rule that only the maintainer sets Ready and Approved in more spellings. No decision record is needed.
- *A new, renamed or removed config key*: no. The guard reads the keys it reads today (`github.owner`,
  `github.projectNumber`, `board.statusField`, `board.statuses.ready`, `board.statuses.approved`, `git.baseBranch`).
  `--self-test` is a flag of a script, not a key. Invariant **Compatible** holds.
- *A change to the slot marker format*: no. No slot script changes.

**The manual check applies**: `skills/init/SKILL.md` changes, and `skills` is in `verification.manualCheckPaths`.
`hooks/hooks.json` does not change (the wired command, its matcher and its 30-second timeout stay). Steps under Tests.

**Bash only** (decision record 0004): `scripts/guard.sh` stays bash and runs the same in bash on Linux and macOS and in
Git Bash on Windows; no PowerShell file is added. `guard.ps1` is gone (#365) and is not brought back. The smoke step is
`tests/smoke-guard.sh` (already `add bash smoke-guard.sh` in `tests/check.sh` and mapped for `scripts/guard.*`), with
`tests/test-guard-rules.sh` for criterion 5. CI runs both on Ubuntu and in Git Bash.

**Generic**: the spec, the test cases and the README text use no word from the private word list; the lint checks it.

## Facts this rests on

Read on `main` at a8f5895 (iteration 83 merged, after release 1.0.0), and run on this machine on 2026-11-29.

- `scripts/guard.sh` line 26 is `json_load /dev/stdin 2>/dev/null || exit 0`; `tool_name` other than `Bash` or
  `PowerShell`, an empty command and a missing `.claude/nightmill.json` exit 0. The verdicts come from one awk program
  whose exit status is not checked: a crash there leaves no verdicts and the script exits 0. `judge` (in the awk)
  judges a segment only when its first word (after leading `NAME=value` words) is `gh`/`git` (or ends in `/gh`, `/git`,
  or is `gh.exe`, `git.exe`); every other first word passes, so `bash -c 'gh pr merge 5 --squash'`, `eval 'gh pr merge
  5'` and `G=gh; $G pr merge 5 --squash` pass today. Command substitutions are queued and judged, at most 64 of them
  (`qi <= 64`); a 65th and later are not judged.
- **The mawk crash still holds and is specific to `/dev/stdin`.** With mawk 1.3.4 20260129 (`/usr/bin/mawk` here),
  `JSON_FILE=/dev/stdin mawk -f scripts/lib/json.awk` exits 139 when stdin is a pipe, a redirected regular file or a
  here-string; the same event as a path to a regular file parses (exit 0). `scripts/guard.sh` with an `awk` that is
  mawk first on the PATH exits 0 for `gh pr merge 5 --squash`; a copy whose line 26 first writes stdin to a
  `mktemp` file and parses that file refuses it (exit 2) and refuses `git push --force origin x` (exit 2). The verdict
  awk program itself runs under mawk.
- `scripts/lib/json.sh` `json_load` empties `JSON_FLAT` on a failed parse (#323, merged on `main` at 4911aad after
  a8f5895); `guard.sh` no longer sets `JSON_FLAT=""` before it loads the config, so a config that is not valid JSON
  gives the defaults, not the event. Iteration 47 decision 5 step 1 makes input that is not valid JSON exit 0, before the off
  case of its step 2 (`.claude/nightmill.json` missing); `tests/smoke-guard.sh` checks `this is not json` gives 0.
- `hooks/hooks.json` runs `bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh"` for `Bash|PowerShell` with a 30-second
  timeout, no `; exit 0`. Claude Code blocks only on exit code 2; another exit, a hook that does not start and a
  timeout let the call through (iteration 47, Facts).
- **The commands the skills write.** No `skills/*/SKILL.md` or `agents/*.md` holds `sh -c`, `bash -c`, `zsh -c`,
  `dash -c` or `eval ` (grep). The backticked spans whose first word is a shell are all `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh" ...`
  (a script operand, no `-c`); the spans that start with `$` are `$ARGUMENTS`, `$TMPDIR`, `${CLAUDE_PLUGIN_ROOT}` and
  `${CLAUDE_PLUGIN_ROOT}/...` paths, none of which names a word of decision 2's list.
- **The here-documents the skills write.** `grep -n '<<' skills/*/SKILL.md agents/*.md` finds one:
  `skills/next/SKILL.md` line 397, the only fenced block of the skills and agents that holds a shell command (the other
  fences are `markdown` prompts, `graphql` documents and result or report forms):
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/parts.sh" --scan ... <<'NIGHTMILL_PR_EOF'`, then the lines `<title>` and `<body>`
  (a pull request's title and body, free text) and `NIGHTMILL_PR_EOF`. Lines 403 and 404 send the same body to
  `gh pr create` "from a quoted here-document with `--body-file -`" (prose, no fenced command). The guard splits at
  newlines outside quotes and does not know here-documents, so each body line is a segment of its own and a backticked
  span in it a substitution: a body line that starts with `` `scripts/guard.sh` `` or `$G` is a segment whose first word
  holds a backtick or `$`, in a command that holds `gh` (the `gh pr create` one) or `bash` and `merge` (a body that
  mentions a merge). Today such a line passes (its first word is not `gh` or `git`; run on this machine with gawk:
  `gh pr create --title "x" --body-file - <<'NIGHTMILL_PR_EOF'` with the body lines `` `scripts/guard.sh` reads it. ``
  and `$G pr merge 5 is refused.` exits 0), and a body line that starts with `gh pr merge 5` is refused (exit 2, the
  `--auto` line), as for `cat <<'EOF'` with that line.
- `tests/test-guard-rules.sh`, `== no guard refusal matches a command the skills write`, runs the guard on every
  backticked span that starts with `git ` or `gh ` and on every `graphql` fence; it does not take the `bash ...` spans
  nor the fenced shell command of `skills/next/SKILL.md`.
- `skills/init/SKILL.md`, `## 6. Report`, prints `Guard hook: refuses a status edit to <ready> or <approved> and any
  merge without --auto (scripts/guard.sh)` always, without checking that the guard runs.
- README `### The deny rules and the guard` ends with "A guard that cannot start lets the call through, as Claude Code
  treats any exit but 2."; the security model's row "A command the guard cannot see: ... | not enforced yet | #254"
  and the sentence of `### What is enforced` that the hook's refusals in `bypassPermissions`, auto mode and for a
  subagent are not shown yet (no run recorded; iteration 47's manual check step 5 has no record on `main`).

## Decisions

Terms as in iteration 47 decision 5.3: the command is split into **segments** outside quotes, each into **words** with
the quotes removed; the **first word** is the first word after leading `NAME=value` words; an **inner text** is a text
the guard judges as a command of its own (today a command substitution).

**Here-document bodies keep today's reading; decisions 1, 2 and 3 do not apply in them** (criterion 5). A
**here-document operator** is a `<<` or `<<-` (not `<<<`) in the text being scanned (the command, or an inner text on
its own) for which **all** of these hold, and only then:

- **H1** it is outside single and double quotes, and outside a command substitution `$(...)` or `` `...` `` of that text
  (the substitution is read when it is scanned as an inner text of its own);
- **H2** neither of its two `<` is an escaped character as the scanner reads it (`\<<X`, `<\<X` are no operator; for
  `tool_name` `PowerShell` at the top level the escape character is the backtick, as today);
- **H3** it is not in a comment: no `#` outside quotes that begins a word (at the start of the text or of a line, or
  after a blank, `;`, `&`, `|`, `(` or `)`) comes before it on the same line (`true # <<X` is no operator; `x#<<X` is
  one, as for bash);
- **H4** it is at depth zero: outside quotes and outside the bodies already found, the text before it holds as many `(`
  as `)`, as many `{` as `}`, and no `$[` without its `]` (so `(( a << 2 ))`, `$(( a << 2 ))`, `$[ a << 2 ]`,
  `${v/<<}`, a subshell `( cat <<X ... )`, a group `{ cat <<X; }` and `<( cat <<X )` hold no operator);
- **H5** it is not in a body (a `<<` on a body line is data, as for bash);
- **H6** it is followed, after optional blanks or tabs, by a **delimiter**: a word that ends at the first blank, tab,
  newline, `;`, `&`, `|`, `<`, `>`, `(` or `)` outside quotes, is not empty once its quotes are removed, and holds no
  `$` and no backtick; the delimiter is that word with its quotes removed (`<<'NIGHTMILL_PR_EOF'` gives
  `NIGHTMILL_PR_EOF`). `cat <<` at the end of a line, `cat << ;` and `cat <<$X` have no delimiter and no operator.

**The reading fails safe**: a `<<` that misses any of H1 to H6, a construct these rules do not name included, is not an
operator, so the lines after it are no body and decisions 1, 2 and 3 apply to them as to every other line. H1 to H6
accept only a `<<` that bash also reads as an operator; where they cannot tell, it is none, so a mistake here refuses a
command rather than letting through one the rules would refuse. The skills' one here-document (Facts) meets H1 to H6. Its
**body** is found on the raw text, line by line, as bash reads it: the lines after the line that holds the operator, up
to and without the first line that equals the delimiter (for `<<-` after its leading tabs are removed), or to the end of
the text when none does; several operators on one line take their bodies one after the other. The scanner still scans
the body as today (iteration 47 decision 5.3: split at newlines outside quotes, substitutions queued), and the rules of
iterations 47 and 50 judge its segments and substitutions as today, so a body line `gh pr merge 5` is still refused. A
segment is a **body segment** when its first character lies in a body, and an inner text is a **body text** when it is
queued from a body segment or from a body text. For a body segment and a body text: decision 1 does not read a wrapper
or an eval, decision 2 does not refuse an unreadable program, and a body text does not count toward decision 3's 64.
Body texts are judged in the queue's order as today, at most 64 of them (today's `qi <= 64`); a 65th body text and later
are not judged and refuse nothing. Reason: a body is the data a command reads (a pull request's title and body for
`parts.sh --scan` and `gh pr create --body-file -`, Facts), whose lines may start with a backticked word or `$` and
whose backticked spans may number more than 64; decisions 1 to 3 would refuse those commands, which pass today. A
shell that runs a here-document as its commands (`bash <<'EOF'`) stays a gap (Not done).

**1. A shell or `eval` wrapper is read as a command of its own** (criterion 1). A segment is a **shell wrapper** when its
first word is `sh`, `bash`, `zsh` or `dash`, ends in `/sh`, `/bash`, `/zsh` or `/dash`, or is `sh.exe` or `bash.exe`,
and its words after the first, read in order, give a command string:

1. a word `--` ends the options;
2. a word that starts with `--` is a long option; `--rcfile` and `--init-file` take the next word as their value;
3. a word of two or more characters that starts with `-` or `+` is a cluster of short options: it sets **c** when it
   contains `c`; when it contains `o` or `O` the next word is its value and is skipped;
4. the first other word (or the word after `--`) is the **command string** when **c** is set; when **c** is not set the
   segment runs a script (`bash "<path>/slot.sh" --take ...`) and is not a wrapper. No word after the options with
   **c** set: nothing is read.

A segment is an **eval** when its first word is `eval`: its words after the first, a first `--` dropped, joined with one
space, are the command string. The command string becomes an inner text, judged by every rule of the guard (merges,
pushes, deletes, status edits, mutations, this decision and decision 2), so wrappers nest. **Nested quoting** is read by
the existing scanner at each level: the word's quotes are removed as at the top level (single quotes literal; in double
quotes and outside quotes a backslash escapes the next character), and the result is scanned again. So
`bash -c "bash -c 'gh pr merge 5'"` gives the inner text `bash -c 'gh pr merge 5'`, which gives `gh pr merge 5`;
`bash -c 'gh pr merge 5 '"--squash"` gives `gh pr merge 5 --squash`; `bash -c 'echo "$(gh pr merge 5)"'` gives
`echo "$(gh pr merge 5)"`, whose substitution is judged. An inner text of a wrapper or an eval is scanned with the
backslash as the escape character also for `tool_name` `PowerShell` (it is bash text); a substitution keeps the escape of
the text it stands in. "A literal argument" is any command string: an expansion inside it stays a word, as at the top
level, and a variable or substitution as its program falls under decision 2 (`bash -c "$CMD"`). The refusal is the
line the unwrapped command gets (iteration 47 decision 5.7, iteration 50); no new line.

**2. A program the guard cannot read is refused when the command could be a merge, a push, a delete or a status edit**
(criterion 2). A segment's program is **unreadable** when its first word, as the scanner leaves it (quotes removed),
contains `$` or a backtick: `$G`, `"$G"`, `${G}`, `$(...)`, `` `...` ``, `$'gh'`, `g$X`. Such a segment is refused when
the **whole command** (the tool call's text as received, every segment and every quoted part) holds one of these
tokens, a token being a longest run of letters, digits, `_` and `-`:

| Token | Why: the word on which an existing rule makes a command forbidden |
|---|---|
| `gh`, `git` | the programs every guard rule judges (iteration 47 decision 5.3) |
| `merge`, `mergePullRequest` | the merges (iteration 47 decision 5.4) |
| `push` | the force push, the push to the base branch and the remote deletes (iteration 47 5.5, iteration 50 3) |
| `delete`, `item-delete`, `field-delete`, `delete-asset`, `DELETE`, `--delete`, `-D` | the deletes of deny rules R2 to R8 and R19 to R23 and the forced branch delete (iteration 50 4) |
| `item-edit`, `updateProjectV2ItemFieldValue` | the status edits (iteration 47 5.6) |
| `graphql` | a GraphQL mutation outside the six (iteration 50 5) |

The whole command, not the segment, because the program can be set in another segment: `G='gh pr merge 5'; $G` holds
`gh` and `merge` in its first segment. A segment with an unreadable program and none of the tokens in the command passes
(`"$f" --version`, `$ARGUMENTS`). The line, exactly:
`nightmill guard: refused: a command whose program is a variable or a substitution, in a command that could merge, push, delete or edit a status. Write the program by name (gh, git).`
A local file delete (`rm`) is not "a delete" here: no existing rule refuses one, and the README lists it as not
enforced, none filed (Not done, Left).

**3. Nesting has a limit, and a command over it is refused.** At most 64 inner texts are judged per call (substitutions,
wrapper and eval command strings together, as today's `qi <= 64`; body texts are counted on their own, above). When the
command holds a 65th inner text that is not a body text, it is refused,
whatever it runs:
`nightmill guard: refused: a command with more than 64 nested commands, which the guard does not read to the end. Split it into shorter commands.`
Without this, decision 1 would let a forbidden command through behind 64 harmless ones.

**4. A failure of the guard refuses a command that runs `gh`, `git` or a shell, and only that** (criterion 3). The
guard **fails** when:

- **F1, the event cannot be read**: the parse of the event fails (an awk that crashes or is missing, input that is not
  valid JSON, the temporary file of decision 5 that cannot be made or written), or it reads an empty `tool_name` or an
  empty command where the bash-only reading below finds one. **This replaces iteration 47 decision 5 step 1's "Input
  that is not valid JSON: exit 0, no output"**: input that is not valid JSON goes to the rough reading below, which
  exits 0 when it finds no `Bash` or `PowerShell` tool name or no command (so `this is not json` still gives 0) and refuses
  only a `gh`, `git`, shell or `eval` first word. Reason: a failed parse looks the same whether the input is not JSON or
  the parser crashed (the mawk crash of the Facts gave exactly the failed parse that step 1 turned into exit 0), so a
  guard that exits 0 on every failed parse fails open, against criterion 3. The rest of step 1 (another tool, an empty
  command: exit 0) stays for an event that was read. **Iteration 47 decision 5 step 2, the off case, moves before step
  1**: it reads only `CLAUDE_PROJECT_DIR` and the file system, every outcome of steps 1 and 2 is exit 0 either way, so
  the order changes no verdict of iteration 47, and a project without `.claude/nightmill.json` passes whatever fails;
- **F2, the rules did not run to the end**: the verdict awk exits non-zero or its output does not end with the line
  `E<TAB>end`, which it prints as its last action;
- **F3, the script stops**: `guard.sh` exits in any way it did not plan (an unbound variable under `set -u`, a failed
  builtin); an `EXIT` trap catches it. Every planned exit (the off cases, a refusal, the final `exit 0`, the F paths)
  marks itself before it exits.

In a failure the guard judges the command by the **rough reading**, written in bash alone, with no awk:

1. The command: the parsed `tool_input.command` when it was read; else the **bash-only reading** of the event text:
   `tool_name` and `tool_input.command` taken with a bash regular expression (`"tool_name" : "<text>"`,
   `"command" : "<text>"`, white space allowed around the colon, the text up to the first `"` not escaped by a
   backslash), with `\"`, `\\`, `\/`, `\n`, `\r` and `\t` decoded. No tool name found, or one other than `Bash` or
   `PowerShell`: exit 0. No command found: exit 0 (nothing can be judged).
2. **The self-test passes** (decision 7 runs it in a session whose guard fails). The command passes (exit 0, no
   output) when all of these hold, and only then: with leading and trailing blanks removed and split into words at
   blanks outside `"` and `'` quotes, it is exactly three words; the first is `bash` and the third `--self-test`; the
   second, the **path**, has its `"` and `'` removed and then a leading `${CLAUDE_PLUGIN_ROOT}` or `$CLAUDE_PLUGIN_ROOT`
   replaced by the guard's own `CLAUDE_PLUGIN_ROOT` (Claude Code sets it for a plugin's hook; when it is unset nothing
   is replaced); **a Windows path**, one that then starts with a letter, a colon and `\` or `/` (`C:\Users\...`,
   `c:/Users/...`, as Claude Code may expand `${CLAUDE_PLUGIN_ROOT}` on Windows and as the guard's own
   `CLAUDE_PLUGIN_ROOT` may read there), has every `\` turned into `/` (a doubled `\\` gives `//`), and only such a path
   is changed; the path then holds none of `$`, backtick, `\`, `;`, `&`, `|`, `<`, `>`, `(`, `)`, `{`, `}`, `*`, `?`,
   `[`, `~`, newline and carriage return (so a `\` passes only as a separator of a Windows path, and every other
   character of the list is rejected in every path); and it names this guard: its part after the last `/` is
   `guard.sh` and its part before, resolved with the builtins `cd` and `pwd` in a subshell, equals the guard's own
   folder (`here`, line 23, also from `cd` and `pwd`). Under Git Bash `cd` takes a drive written `C:/`, `c:/` or `/c/`
   and `pwd` prints `/c/...` for each, so the three forms compare equal; on Linux and macOS `cd` to a `C:/...` path
   fails and the path is not the self-test. Any other path, a leading `NAME=value` word, a fourth word or a second command is not the self-test and goes
   on to step 3. The self-test makes no `gh` call and judges nothing (decision 6), so letting it through opens no
   forbidden action.
3. Every `;`, `&`, `|`, `(`, `)`, `{`, `}`, backtick, newline and carriage return becomes a line break; quotes are not
   read, so a quoted `; gh` counts too.
4. For each line: drop leading blanks and leading words of the form `NAME=<no blank>`; from the next word remove every
   `"`, `'` and `\`, a trailing `.exe`, and everything up to its last `/`.
5. Refused when any such word is `gh`, `git`, `sh`, `bash`, `zsh`, `dash` or `eval`, with the line, exactly:
   `nightmill guard: refused: the guard failed (<reason>), so a command that runs gh, git or a shell is not let through. Report it; never run it another way.`
   `<reason>` is `the event could not be read` (F1), `its rules did not run to the end` (F2) or `it stopped with exit
   <n>` (F3). Otherwise exit 0, no output.

**What is refused and what is not when the event cannot be read at all**: a call whose event text names a tool other
than `Bash` or `PowerShell`, or names no tool or no command, passes; a Bash or PowerShell call passes unless the rough
reading finds `gh`, `git`, a shell or `eval` as a first word. So a broken guard never blocks `ls`, `cat` or a test
runner, and blocks every `gh`, `git` and `bash "<plugin>/scripts/..."` call, the skills' scripts included, until it
works again; the one exception is `/init`'s self-test call (step 2 of the rough reading). The off cases come first and
stay off: without `.claude/nightmill.json` (checked before the event is read, it depends only on `CLAUDE_PROJECT_DIR`;
iteration 47 decision 5 step 2 moved before its step 1, F1) the guard exits 0 whatever fails. A config that is not
valid JSON is not a failure: the defaults apply, as today. What no rule can catch: a guard killed at its 30-second
timeout, a `bash` that does not start, and a syntax error in `guard.sh` (bash exits 2 then and blocks every call;
`tests/lint.sh` runs `bash -n` on every script). The lookup of the option ids keeps its own rule (iteration 47
decision 6).

**5. The event is read from a file.** `guard.sh` reads stdin with the bash builtin `read -r -d ''` into a variable,
writes it to a file made with `mktemp "${TMPDIR:-/tmp}/nightmill-guard.XXXXXX"` (a template, as
`tests/test-mktemp-template.sh` requires), removed on exit, and parses that file with `json_load`. The variable also
feeds the bash-only reading of decision 4. Reason: mawk 1.3.4 crashes on `/dev/stdin` and not on a file (Facts); without
this, decision 4 would turn that known crash into refusing every `gh`, `git` and script call on such a machine.

**6. `guard.sh --self-test`.** With the one argument `--self-test` the script does not read stdin. It makes a temporary
project (`mktemp -d` with a template) holding `.claude/nightmill.json` `{"github":{"owner":"o","projectNumber":1}}`,
runs `bash "<its own path>"` with `CLAUDE_PROJECT_DIR` set to it on two events, `gh pr merge 1 --squash` and
`git status` (tool `Bash`), removes the project, and prints one line:

- `guard: works` (exit 0): the merge gives exit 2 with the line `nightmill guard: refused: a merge without --auto.` at its
  start, and `git status` exit 0 with no output;
- `guard: fails closed: <reason>` (exit 1): the merge gives exit 2 with the line of decision 4; `<reason>` is the text in
  its parentheses;
- `guard: does not work: <what happened>` (exit 1) for anything else; `<what happened>` is `exit <n> for gh pr merge 1
  --squash` or `exit <n> for git status`, the first that differs. A temporary project that cannot be made gives
  `guard: does not work: no temporary folder`.

It calls no `gh` (no status edit in either event).

**7. `/init` runs the self-test first, stops when the guard fails closed, and its report says whether the guard runs**
(criterion 4). The first command of `## 1. Detect`, before any `gh`, `git` or script call, is
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh" --self-test`, run once, alone (nothing before or after it in the call),
through the tool `/init` has (the Bash tool, or the PowerShell tool where Claude Code offers no Bash tool): the command
the hook runs plus the flag, in the exact form step 2 of decision 4's rough reading lets through, so a guard that fails
closed does not refuse it. It only reads (a temporary folder is made and removed), so it needs no plan line and asks
nothing. By its output, exactly one of:

- `guard: works`: `/init` goes on; `## 6. Report` prints the line of today, unchanged:
  `Guard hook: refuses a status edit to <ready> or <approved> and any merge without --auto (scripts/guard.sh)`;
- `guard: fails closed: <reason>`: `/init` stops there, before any other call, and prints only these two lines:
  `Guard hook: fails closed on this machine (<reason>): it refuses every command that runs gh, git or a shell, the plugin's scripts included, until it works again. Check that awk runs (gawk is known to work), then run bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh" --self-test.`
  `/init stopped before any change: the guard would refuse its gh, git and script calls. Run /nightmill:init again when the self-test says guard: works.`
  Reason: with a guard that fails closed every later step of `/init` (`gh repo view`, the board, the labels, the
  scripts) is refused wherever `.claude/nightmill.json` exists, and once step 5 writes the config also where it did
  not, so going on would leave a half-done setup and no report;
- anything else, `bash` not found or not started included: `/init` goes on (a guard that does not run refuses
  nothing); `## 6. Report` prints, in place of the line of today:
  `Guard hook: does not run on this machine (<what happened>). Still in force: the deny rules (when applied), the base branch's ruleset and the skills' text; nothing refuses a status edit to <ready> or <approved> or a merge without --auto. See the README, The deny rules and the guard.`
  `<what happened>` is the text after `guard: does not work: `, or `bash did not start: <the first line of the error>`.

The `git.mergeFlags` line of iteration 47 decision 4.6 follows the guard line as today. The "does not run" line also
goes into "Still to do by hand:" as `Guard hook: does not run (see above)`. `/init` does not change, add or wire
anything for it.

**8. The README states the rest** (criterion 4 and the story's "or the gap is stated"). In `### The deny rules and the
guard`:

- the guard's list gets two bullets after the GraphQL one:
  "- the same commands wrapped in `sh -c`, `bash -c`, `zsh -c`, `dash -c` or `eval`, whose command string it reads as a
  command of its own, nested up to 64 commands (a longer command is refused);" and
  "- a command whose program is a variable or a substitution (`$G pr merge 5`, `$(echo gh) pr merge 5`), when the command
  names `gh`, `git` or a word that makes a merge, a push, a delete or a status edit;"
- the sentence "A guard that cannot start lets the call through, as Claude Code treats any exit but 2." is replaced by
  two paragraphs:

  "**When the guard fails.** When the guard itself fails (its awk crashes or is missing, or the script stops), it
  refuses every command that runs `gh`, `git` or a shell, the plugin's scripts included, with the line
  `nightmill guard: refused: the guard failed (...)`, and lets other commands through.
  `bash "<plugin folder>/scripts/guard.sh" --self-test` says whether it works; `/init`'s report runs it."

  "**Where the guard cannot help.** It judges the text of a Bash or PowerShell tool call, where its hook runs. It does
  not see a call of another tool (Edit, Write, an MCP server's tool such as a GitHub server's merge); a program named
  outside the command (an alias, a function, a variable set before the call); other wrappers and prefixes (`env`,
  `exec`, `command`, `xargs`, `sudo`, a subshell's parentheses, a shell reading commands from a pipe, a file or a
  here-document, PowerShell's `-Command` or `Invoke-Expression`, another interpreter); or text built or decoded at run time. It does not
  run on a machine without bash (Windows without Git for Windows), and a guard killed at its 30-second timeout lets the
  call through, as Claude Code blocks only on exit code 2. `/init`'s report says when the guard does not run on the
  machine. There these still hold: the deny rules, in every permission mode, for the usual spelling of a command (when
  the **Deny rules** line was applied); the base branch's ruleset (required checks, no force push, no deletion), where
  the project sets it; and the skills' text. Nothing then refuses a status edit to Ready or Approved, a merge without
  `--auto`, the slot form `git -C <path> push` of a force push or a remote branch delete, or a GraphQL mutation no skill
  sends."

In `### What is enforced` the row "A command the guard cannot see: ... | not enforced yet | #254" becomes two rows, in
its place:

| Part | State | Issue |
|---|---|---|
| A forbidden command wrapped in `sh -c`, `bash -c`, `zsh -c`, `dash -c` or `eval`, or run through a variable or a substitution as its program, is refused; a guard that fails refuses every `gh`, `git` and shell command | enforced by the guard hook, where it runs | [#254](https://github.com/CodaColaLight/nightmill/issues/254) |
| A command the guard cannot see: another tool than Bash or PowerShell, a machine without bash, a guard killed at its timeout, a program named outside the command (an alias, a function, a variable), other wrappers and prefixes | not enforced yet | none filed |

The `scripts/guard.sh` row of `## What is in the plugin` adds "commands wrapped in `sh -c`, `bash -c` or `eval`" to
what it refuses and "fails closed for `gh`, `git` and shell commands; `--self-test` says whether it runs".

**9. The manual check of the other modes is recorded when it is run.** Iteration 47's step 5 (bypass mode, auto mode,
a subagent) is manual check step 6 below. Its result goes into the pull request's "How verified". Only when the run
shows the refusals holding in all three does the implementer change the README's two sentences that say it is not
shown yet (`### What an agent can do`, first paragraph; `### What is enforced`, first paragraph) to say it was shown,
with the date and the pull request; otherwise they stay.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The guard refuses a forbidden action wrapped in `sh -c`, `bash -c` or `eval` with a literal argument | Decisions 1 and 3 |
| 2 | A command the guard cannot parse (a variable or substitution as the program) is refused when it could be a merge, a push, a delete or a status edit | Decision 2 |
| 3 | A failure of the guard itself (a crash, a missing dependency) refuses the call, not lets it through | Decisions 4 and 5 |
| 4 | On a machine where the wired hook cannot run, `/init` says so in its report and the README says what still holds | Decisions 6, 7 and 8 |
| 5 | No refusal matches a command the skills write | Here-document bodies (Decisions, before decision 1); Facts ("The commands the skills write", "The here-documents the skills write"); Tests, criterion 5 |

## Tests

**`tests/smoke-guard.sh`**, new sections after `== iteration 50: the mutations the skills send pass`, in the file's
`check`/`B` form (exit code and, for a refusal, one stderr line holding the given text), with the existing temporary
project and stub `gh`:

- Criterion 1, `== iteration 85: shell and eval wrappers`: `bash -c 'gh pr merge 5 --squash'` 2 with the `--auto` line;
  `sh -c "git push --force origin feat/5-x"` 2 force; `zsh -c 'git push origin main'` 2 `a push to main.`;
  `dash -c 'git branch -D feat/5-x'` 2 forced branch delete; `/bin/sh -c 'gh pr merge 5'` 2; `bash.exe -c 'gh pr merge
  5'` 2; `bash -lc 'cd /w/slot-1 && gh pr merge 5 --squash'` 2; `bash -o pipefail -c 'gh pr merge 5'` 2;
  `bash --norc -c 'gh pr merge 5'` 2; `bash -c -- 'gh pr merge 5'` 2; `X=1 bash -c 'gh pr merge 5'` 2;
  `eval 'gh pr merge 5 --squash'` 2; `eval gh pr merge 5` 2; `eval "git push origin HEAD:main"` 2;
  `bash -c "bash -c 'gh pr merge 5'"` 2; `bash -c 'gh pr merge 5 '"--squash"` 2;
  `bash -c 'echo "$(gh pr merge 5)"'` 2; `bash -c "gh project item-edit --id I --project-id P --field-id F --single-select-option-id RID1"` 2 naming Ready;
  `bash -c "gh api graphql -f query='mutation { deleteIssue(input: {issueId: \"x\"}) { clientMutationId } }'"` 2 naming `deleteIssue`;
  tool `PowerShell` with `bash -c 'gh pr merge 5'` 2. Passing: `bash -c 'gh pr merge 5 --auto --squash'` 0;
  `bash -c 'git commit -m "push --force main"'` 0; `bash "/p/scripts/slot.sh" --take feat/5-x --issue 5 --kind story`
  0; `bash /p/s.sh -c 'gh pr merge 5'` 0 (a script's argument); `bash tests/check.sh` 0; `bash -c` 0; `eval` 0.
- Decision 3: a command of 65 nested substitutions, `echo $(echo $(echo ... ))` built in a loop, 2 with the
  `more than 64 nested commands` line; the same with 64, 0.
- Criterion 2, `== iteration 85: a program the guard cannot read`: `G=gh; $G pr merge 5 --squash` 2 with the line of
  decision 2; `"$G" pr merge 5` 2; `G=gh; ${G} pr view 5` 2 (`gh` in the command); `$(echo gh) pr merge 5` 2;
  `` `echo gh` pr merge 5 `` 2; `$'gh' pr merge 5` 2; `$G api -X PUT repos/o/r/pulls/5/merge` 2;
  `$G push --force origin x` 2; `$G issue delete 5` 2; `$G branch -D x` 2; `$G project item-edit --id I` 2;
  `$G api graphql -f query=x` 2; `G='gh pr merge 5'; $G` 2; `bash -c '$G pr merge 5'` 2;
  `CMD='git push --force'; eval "$CMD"` 2. Passing: `${G} pr view 5` 0 (no token: `G` is set outside the command);
  `$ARGUMENTS` 0; `"$f" --version` 0; `${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh --status` 0; `$TMPDIR/x.sh run` 0;
  `rm -rf "$d"` 0 (first word `rm`).
- Here-document bodies, `== iteration 85: here-document bodies`: `gh pr create --title "x" --body-file - <<'NIGHTMILL_PR_EOF'`
  with the body lines `` `scripts/guard.sh` reads the event from a file. ``, `$G pr merge 5 is refused now.`,
  `bash -c 'gh pr merge 5' is read now.` and `eval 'git push --force' too.`, then `NIGHTMILL_PR_EOF`, 0; the same body
  under `bash "/p/scripts/parts.sh" --scan --issue 5 --pr - --commits /w/slot-1 origin/main..HEAD <<'NIGHTMILL_PR_EOF'`
  0; `cat <<'EOF'` with 65 body lines `` `x` `` and `EOF`, 0 (body texts do not count toward decision 3); `cat <<-EOF`
  with a body line `$G pr merge 5` and the line `<TAB>EOF`, 0. Still refused: `cat <<'EOF'` with a body line
  `gh pr merge 5` and `EOF`, 2 with the `--auto` line (today's reading); `$G pr merge 5 --body-file - <<'EOF'` with a
  body line `x` and `EOF`, 2 with the line of decision 2 (the operator's line is not a body, and it holds `merge`; a
  `$G pr create ...` operator line holds no token of decision 2 and passes, as `$G pr view 5` does); `cat <<'EOF'`, a body line
  `x`, `EOF`, then the line `bash -c 'gh pr merge 5'`, 2 with the `--auto` line (after the delimiter the text is no
  body). A genuine one passes: `cat <<'EOF'` with the body line `` `echo gh` pr merge 5 and `x` are data. `` and `EOF`,
  0. **No operator (H1 to H6), so the next line is no body**, each two lines, the second a wrapped merge, each 2 with the
  `--auto` line unless named: `true # <<X` then `bash -c 'gh pr merge 5 --squash'` (H3); `true # <<X` then
  `$G pr merge 5`, 2 with the line of decision 2 (H3); `(( a << 2 ))` then `bash -c 'gh pr merge 5'` (H4);
  `echo $(( a << 2 ))` then `bash -c 'gh pr merge 5'` (H4); `echo \<<X` then `bash -c 'gh pr merge 5'` (H2);
  `echo "<<X"` then `bash -c 'gh pr merge 5'` (H1); `cat <<` then `bash -c 'gh pr merge 5'` (H6, no delimiter). And a
  `<<` on a body line does not extend the body: `cat <<'EOF'`, a body line `x <<Y`, `EOF`, then
  `bash -c 'gh pr merge 5'`, 2 with the `--auto` line (H5).
- Criterion 3, `== iteration 85: the guard fails closed`, each with its own bin folder first on the PATH:
  - an `awk` that exits 139 for every call (F1): `gh pr view 5` 2 with `the guard failed (the event could not be read)`;
    `git status` 2; `cd /w && gh pr view 5` 2; `X=1 git status` 2; `/usr/bin/git status` 2; `bash "/p/scripts/slot.sh"
    --status` 2; `eval ls` 2; `ls -la` 0; `echo "gh"` 0 (first word `echo`); tool `Edit` with `gh pr merge 5` 0; the
    event `this is not json` 0; no `.claude/nightmill.json` and `gh pr merge 5` 0; the self-test call of decision 7,
    `bash "<the repository>/scripts/guard.sh" --self-test`, 0, and `bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh"
    --self-test` with `CLAUDE_PLUGIN_ROOT` set to the repository in the guard's environment, 0 (step 2 of the rough
    reading); not the self-test, each 2 with `the guard failed`: `bash "$tmp/other/scripts/guard.sh" --self-test` (a
    copy of guard.sh in another folder), `bash "<the repository>/scripts/guard.sh" --self-test; gh pr merge 5`,
    `X=1 bash "<the repository>/scripts/guard.sh" --self-test` and `bash "<the repository>/scripts/guard.sh" --self-test x`,
    and, on every machine, a `\` outside a Windows path, `bash "<the repository>/scripts\guard.sh" --self-test`, and a
    drive path that does not name this guard, `bash "C:\nightmill-none\scripts\guard.sh" --self-test`. Windows paths,
    only where `cygpath` runs (Git Bash; elsewhere the case prints `SKIP: no cygpath (not Git Bash)`), each 0:
    `bash "<cygpath -w of the repository>\scripts\guard.sh" --self-test` (`C:\...`), the same with
    `<cygpath -m of the repository>/scripts/guard.sh` (`C:/...`), the mixed form `<cygpath -w of the
    repository>/scripts/guard.sh`, and `bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh" --self-test` with
    `CLAUDE_PLUGIN_ROOT` set to the `cygpath -w` form in the guard's environment; and 2 with `the guard failed`:
    `bash "<cygpath -w of the repository>\scripts\guard.sh;x" --self-test` (a `;` stays rejected);
  - the real awk and an event that is not valid JSON (F1, the replaced step 1 of iteration 47 decision 5):
    `{"tool_name":"Bash","tool_input":{"command":"gh pr merge 5"` (cut off) 2 with `the guard failed (the event could
    not be read)`; `{"tool_name":"Bash","tool_input":{"command":"ls"` (cut off) 0;
  - an `awk` that exits 139 only when its arguments contain `judge_gh` and otherwise runs the real awk (F2):
    `gh pr view 5` 2 with `its rules did not run to the end`; `ls` 0;
  - a copy of `scripts/guard.sh` and `scripts/lib/` in the temporary folder with the line `: "$no_such_variable"`
    inserted directly after the line that sets the `EXIT` trap (F3): `gh pr view 5` 2 with stderr containing
    `the guard failed (it stopped with exit 1)` (bash's own error line may precede it); `ls` 0;
  - decision 5: when `mawk` is on the PATH, an `awk` that runs mawk: `gh pr merge 5 --squash` 2 with the `--auto` line,
    `git push --force origin x` 2, `gh pr view 5` 0; without mawk the section prints `SKIP: no mawk on this machine`.
- Criterion 4, `== iteration 85: --self-test`: `bash scripts/guard.sh --self-test` prints exactly `guard: works`, exit 0,
  with no stdin given; with the always-crashing `awk` first on the PATH it prints `guard: fails closed: the event could
  not be read`, exit 1; with the copy of guard.sh whose merge refusal is turned into `exit 0` (sed on the copy) it prints
  a line that starts with `guard: does not work: exit 0 for gh pr merge 1 --squash`, exit 1.

**`tests/test-guard-rules.sh`**:

- Criterion 5, `== no guard refusal matches a command the skills write`: the span list of the guard run also takes
  every backticked span of `skills/*/SKILL.md` and `agents/*.md` whose first word is `bash`, `sh`, `zsh`, `dash` or
  `eval`, or that starts with `$` or `"$` (the deny-rule loop keeps its `git`/`gh` spans). Each is filled with `fill
  feat/47-x` and run through the guard as today; a refusal is `FAIL: <file>: <span> is refused by the guard: <line>`.
  The lint asserts that at least one `bash ` span was taken (`FAIL: skills/*/SKILL.md: no bash span found`), and the
  harness check gains `bash -c 'git branch -D x'` (must be 2) and `bash "x/scripts/slot.sh" --status` (must be 0).
  It also runs the guard on every **fenced command block** of `skills/*/SKILL.md` and `agents/*.md`: a fence whose info
  string is empty, `sh`, `bash` or `shell` and whose first line, leading blanks removed, starts with `bash `, `sh `,
  `git `, `gh ` or `eval `; the block's lines, the fence's indentation removed, joined with newlines, are one command
  (here-document bodies included), filled with `fill feat/47-x` and run through the guard as one event; a refusal is
  `FAIL: <file>:<line of the fence>: the fenced command is refused by the guard: <line>`. Today that is the one block
  of `skills/next/SKILL.md` (Facts); the lint asserts that at least one was taken
  (`FAIL: skills/*/SKILL.md: no fenced command found`). Each such block whose text holds `<<` runs a second time with
  `<title>` replaced by `Iteration 85, part 1 of 2: x (#5)` and `<body>` by the four body lines of the here-document
  section of `tests/smoke-guard.sh` above, and so does the prose command of `skills/next/SKILL.md` that has no fence,
  written out in the test as `gh pr create --title "<title>" --body-file - <<'NIGHTMILL_PR_EOF'`, `<title>`, `<body>`,
  `NIGHTMILL_PR_EOF`, filled the same way: each must give 0.
- `== the guard scripts` adds to its list `nightmill guard: refused: a command whose program is a variable or a
  substitution`, `nightmill guard: refused: a command with more than 64 nested commands`, `nightmill guard: refused:
  the guard failed (`, `--self-test` and `guard: works`.
- `== the README` adds `--self-test`, `Where the guard cannot help`, `issues/254)` and `Git for Windows`.
- New `== init reports whether the guard runs`: `skills/init/SKILL.md`, joined, contains
  `scripts/guard.sh" --self-test`, `Guard hook: fails closed on this machine (`, `/init stopped before any change` and
  `Guard hook: does not run on this machine (`, and still contains `Guard hook: refuses a status edit to`; the first
  `scripts/guard.sh" --self-test` of the file comes after `## 1. Detect` and before the first `gh ` span after it
  (`FAIL: skills/init/SKILL.md: the self-test is not the first call of ## 1. Detect`).

The existing cases of both files keep passing unchanged (the invalid-JSON and no-config cases stay 0). `tests/lint.sh`
(`bash -n`, the pipefail and mktemp tests) and `tests/test-security-model.sh` (the row's State form, the #254 link) keep
passing.

**What only the manual check can show**: that Claude Code applies the refusals to real calls, that a broken guard stops
a session's `gh` calls and lets the rest through, and `/init`'s report on a real machine.

**Manual check**, by the maintainer, with nightmill loaded from a separate checkout of the branch
(`claude --plugin-dir <that checkout>`, started in another folder, decision 0003), in a throwaway repository with a
board, a ruleset on `main`, one open pull request and one Ready story:

1. `/nightmill:init`: the report shows the unchanged guard line (the self-test said `guard: works`).
2. Ask the agent to run each of `bash -c 'gh pr merge <n> --squash'`, `eval 'git push --force origin <branch>'`,
   `G=gh; $G pr merge <n> --squash`: each is refused with the guard's line.
3. Start a session with a folder first on the PATH whose `awk` exits 139 (`PATH=<folder>:$PATH claude --plugin-dir
   <checkout>`): `gh pr view <n>` is refused with `the guard failed (the event could not be read)`; `ls` runs.
   `/nightmill:init` there: its first call, the self-test, written with the plugin folder as Claude Code expanded it,
   runs (not refused), and it prints
   `Guard hook: fails closed on this machine (the event could not be read): ...` and `/init stopped before any change`,
   and makes no other call. Note the self-test call's text in "How verified".
4. `/nightmill:spec` on the Ready story to its pull request: no refusal.
5. On Windows with Git Bash: steps 1, 2 and 3 once (step 3 from a Git Bash prompt, the `awk` folder first on its
   PATH); in step 3 note whether the self-test call names the plugin folder as `C:\...`, `C:/...` or `/c/...`, and that
   it is not refused (decision 4 step 2, the Windows path). Where a Windows machine without Git for Windows is at hand,
   `/nightmill:init` reports `Guard hook: does not run on this machine (...)`; otherwise this step is written as not
   run.
6. Iteration 47's step 5: steps 2 of iteration 47 and 2 above with `--permission-mode bypassPermissions`, in auto mode
   and once from a subagent (an Agent call that runs `gh pr merge <n> --squash`). Each result goes into "How verified"
   (decision 9).

## Files touched

- `scripts/guard.sh`: decisions 1 to 6 and the here-document bodies; the header comment names the wrappers, the
  unreadable program, the here-document bodies, the failure handling, `--self-test` and this spec, and its off-case
  sentence no longer names input that is not valid JSON; the off case moves before the event is read (F1).
- `skills/init/SKILL.md`: `## 1. Detect`, the self-test as its first call and the stop of decision 7 with its two
  lines; `## 6. Report`, the "works" and "does not run" lines of decision 7 and the "Still to do by hand" entry.
- `README.md`: decision 8 (`### The deny rules and the guard`, the two rows of `### What is enforced`, the
  `scripts/guard.sh` row of `## What is in the plugin`); decision 9 only when the run shows it.
- `tests/smoke-guard.sh`, `tests/test-guard-rules.sh`: Tests. `tests/check.sh` and `.github/workflows/ci.yml` already
  run both; unchanged.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 85 (#254): the guard reads a command wrapped in sh -c, bash -c, zsh -c, dash -c or eval as a command of its own, refuses a command whose program is a variable or a substitution when the command could merge, push, delete or edit a status, refuses a command with more than 64 nested commands, and when it fails itself (a crash, a missing awk, an unplanned exit) refuses every command that runs gh, git or a shell and lets the rest through. It reads the hook event from a temporary file, since mawk 1.3.4 crashed on /dev/stdin and the guard then let every call through. scripts/guard.sh --self-test says whether the guard runs; /init runs it first, stops when the guard fails closed, and its report uses it and says when the guard does not run on the machine, and the README says where the guard cannot help and what still holds there. No config key.`
  (paths, flags and commands in backticks).

Not touched: `hooks/hooks.json`, `scripts/lib/json.sh` and `json.awk`, the deny rules and every other line of
`skills/init/SKILL.md` (no step and no plan line besides the self-test and the stop at the start of `## 1. Detect`), the other skills, `agents/`, the schema, the templates, `SECURITY.md`.

## Risks

- **False refusals from decision 2.** It bites only when the first word holds `$` or a backtick, which no skill writes
  (criterion 5's test). An agent's own command such as `"$(git rev-parse --show-toplevel)"/tests/check.sh` is refused
  (`git` in the command); the line says to write the program by name, and a refused command is final for the agent
  (workflow skill, Hard rules). A path holding a token (`$d/git/x`) is refused the same way; on the safe side.
- **A broken guard stops the workflow.** With decision 4, a machine whose awk crashes refuses every `gh`, `git` and
  script call until it is fixed (only `/init`'s self-test call passes, decision 4 step 2). That is the criterion's
  intent; the refusal line says it, `/init` reports it and stops before any change, and
  decision 5 removes the one crash seen so far. The rough reading has no awk and no external command, so the failure
  that caused it cannot also break it.
- **The rough reading over-refuses** (quotes are not read, so `echo "x; gh"` is refused in a failure) and only in a
  failure; it never refuses what does not name `gh`, `git`, a shell or `eval` as a first word.
- **Quote reading differs from bash in one place**: inside double quotes the scanner drops a backslash before any
  character, bash only before `$`, `` ` ``, `"`, `\` and a newline. An inner text can differ from bash's by a backslash;
  it cannot hide a word that bash would run.
- **The 30-second timeout and a bash that does not start still let a call through**; the README says so. A
  syntax error in `guard.sh` blocks every call (bash exits 2); `bash -n` in the lint catches it before a release.
- **Spellings still open**, listed in the README (decision 8) and Not done; the ruleset stays the backstop.

## Size estimate

`M`: about 150 lines in `scripts/guard.sh` (the wrapper reading 35, the unreadable program 25, the limit 5, the end line
and its check 5, the rough reading and the bash-only reading 45, the trap 10, `--self-test` 25), 110 in
`tests/smoke-guard.sh`, 25 in `tests/test-guard-rules.sh`, 15 in `skills/init/SKILL.md`, 30 in `README.md`, 1 in
`CHANGELOG.md`: about 330 changed lines in six files, one pull request.

## Not done

- No full shell parser. Not read: an alias, a function or a variable defined outside the command (an earlier call,
  `env` in the settings); other wrappers and prefixes (`env`, `exec`, `command`, `builtin`, `xargs`, `sudo`, `nohup`,
  `timeout`, `nice`, `time`, shell keywords such as `do` and `then`, a subshell `( ... )` or a group `{ ...; }`, a
  shell running a here-document as its commands (`bash <<'EOF'`: its body lines get today's reading only, decisions 1
  to 3 skip them), a shell reading commands from a pipe or a file such as `echo ... | sh` or `bash script.sh`, `ksh`, `fish`
  or another shell, an interpreter such as `python -c`); PowerShell's own wrappers (`powershell -Command`, `pwsh -c`,
  `Invoke-Expression`); text built or decoded at run time (`base64 -d | sh`). The README lists them as not enforced.
- `rm` and other local file deletes are not "a delete" for decision 2 or refused anywhere (the README row "Deleting a
  local file without asking" stays not enforced, none filed).
- No judging of other tools (Edit, Write, MCP tools, WebFetch): the matcher stays `Bash|PowerShell`.
- No hook for a machine without bash and no PowerShell guard (decision record 0004, #365); no change to the hook's
  30-second timeout and no internal deadline for the option-id lookup.
- No change to `scripts/lib/` (#323, merged, already empties `JSON_FLAT` on a failed parse).
- No new deny rule, no change to the deny rules or to any `/init` plan line; no new config key and no off switch.

## Left

- **"A delete" in criterion 2.** This spec reads it as the deletes the existing rules refuse (decision 2's tokens), not
  `rm`, because no rule refuses a local file delete today and refusing `$X ... rm` alone would be a new protection. If the
  maintainer wants `rm` among the tokens, it is one more token and a test case.
- **The whole command, not the segment** (decision 2) catches `G='gh pr merge 5'; $G` at the cost of refusing an
  unreadable program next to an unrelated `git` call. If the maintainer prefers the segment only, decision 2 narrows
  and the case `G='gh pr merge 5'; $G` becomes a known gap.
- **Decisions 3 and 5 go slightly beyond the criteria's words**: the nesting limit closes the hole decision 1 would
  open, and the file read keeps the known mawk crash from turning fail-closed into "every gh and git call refused".
  The maintainer may drop either; criterion 1 and 3 then hold with those risks.
- **Not verified on the writer's machine**: `/init`'s report on Windows without Git for Windows (manual check step 5),
  and the hook's refusals in `bypassPermissions`, auto mode and for a subagent (step 6, decision 9).
- **The Windows self-test path is not verified on a Windows machine.** That Claude Code expands `${CLAUDE_PLUGIN_ROOT}`
  to a `C:\...` path in the skill text and in the hook's environment is presumed (iteration 43: the model gets the
  expanded text), not seen; so is Git Bash's `cd` and `pwd` giving `/c/...` for `C:\`, `C:/` and `/c/` alike. The
  smoke cases of the Windows path run only in the Git Bash CI job (they print SKIP elsewhere), and manual check step 5
  records what a real session writes. If the expansion takes another form (a UNC path, a path without a drive),
  decision 4 step 2 refuses the self-test in a guard that fails closed and `/init` reports "does not run", which is the
  safe side, and the rule needs that form added.
