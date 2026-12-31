---
name: check
description: Run the project's configured check command (the local equivalent of CI) and fix the cause of any failure. Use before every commit and whenever asked to run the checks.
allowed-tools: Bash(git symbolic-ref -q --short refs/remotes/origin/HEAD *), Bash(git for-each-ref --count=1 *), Bash(MSYS_NO_PATHCONV=1 git show origin/*:.claude/nightmill.json *), Bash(echo "NO BASE CONFIG*"), Bash(cat .claude/nightmill.json *)
---

**Fixed lines.** `line.sh <key> <name>=<value>...` stands for
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/line.sh" <key> '<name>=<value>'...` (each argument in single quotes, a `'` in a
value written `'\''`): print, post or pass on the lines it prints unchanged, byte for byte. When it exits other than 0,
stop with the line it printed, or, when it printed none, with
`Stopped: line.sh could not run: <the first line of its answer, or "exit <c>">`, as for the skill's other `Stopped:`
lines.

Project configuration on the base branch (`origin/HEAD:.claude/nightmill.json`; the first line names the base ref; see **The configuration** in the `workflow` skill):

!`git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || git for-each-ref --count=1 --format="NO origin/HEAD, but %(refname)" refs/remotes/origin; MSYS_NO_PATHCONV=1 git show origin/HEAD:.claude/nightmill.json 2>/dev/null || echo "NO BASE CONFIG: read .claude/nightmill.json of the working tree (cat .claude/nightmill.json); without it, run /nightmill:init first"`

**Workflow sections.** The rules this skill cites from the `workflow` skill are in its section files. Read each with
the Read tool once per run, at the point named here and not earlier; a run that never reaches a point does not read
its file, and a run resumed at a later step reads, before that step, each file whose point lies before it:
- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/parallel.md` ("Parallel work"): before the first gate call.

**The pause and the limits** (the `workflow` skill): before each run of the check (at most three, as below) run the
gate, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh"`
(with `--issue <n>` and `--slot <s>` when the check runs for an issue in a slot). Exit 0: go on. Exit 1, 2 or 4: stop
with its `Stopped:` line and run nothing. Exit 3: stop with `Stopped: limit: <reason>.` and leave the breach to the
skill that runs the check (in a run of its own, run nothing more).

Run `verification.check` from the repository root (in a slot worktree:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --quiet` for the check and
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --affected --quiet` for the affected check, `<n>` the slot number, which runs
it in the slot and keeps the slot's report time fresh while it runs; `cd <absolute slot path> && <verification.check> --quick`
for the quick check), as one command, and wait for it to finish. With `runner.kind` `container` in the configuration, the
quick check in a slot is `bash "${CLAUDE_PLUGIN_ROOT}/scripts/run.sh" --dir <absolute slot path> -- <verification.check> --quick`,
and the check, the quick check and the affected check at the repository root are
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/run.sh" --dir <absolute repository root> -- <verification.check> [--quick | --affected]`
(`slot.sh --run-check` sends the check through the runner itself).

In a slot the check runs quiet: it prints the check's first line, the lines of the failing steps, the line
`check: the whole output is in <file> (<n> lines)` and the check's summary line. Read that file only when the check
is red and the printed lines do not show the cause, and then only the part you need (the failing step's lines, with
an offset and a limit, or a search for its name); never after a green check. The check at the repository root runs
`verification.check` as before.

If anything fails, first tell an environmental failure from a code failure. An environmental failure is not caused by
the code: no network, a missing tool, a service that is down. Do not change code for it; stop and report what is
missing. A line that starts with `runner: cannot start:` is an environmental failure: the runner of
`runner.kind` could not start; the check is not attempted again, nothing is changed, and the skill stops and reports that
line, as for a check that could not run. A code failure is a cause in the code: fix that cause, not a test that is right; a test written in this task
may be fixed when the test itself is wrong. Re-run the check after each fix, at most three attempts in all; when the
third attempt still fails, stop and report the failing step and what was tried. Report the final summary line. Never
commit red.

`/nightmill:check quick` runs `<verification.check> --quick` instead (the quick check: for the check command this
repository ships, the lint and the bash smoke tests only) and reports its last line with the words "quick check: not
the check before a commit". When its first line does not start with `check: QUICK`, say
`the check command has no quick mode; running the check` and run `verification.check` as above. The quick check
never stands for the check before a commit or a pull request.

`/nightmill:check affected` runs `<verification.check> --affected` (the affected check: the lint and the tests of the
changed paths) and reports its last line. A last line `AFFECTED CHECK PASSED` is enough before a commit and in a fix
round, never before a release. When its first line does not start with `check: AFFECTED`, say
`the check command has no affected mode; running the check` and run `verification.check` as above. The fixing rules
above (at most three runs, an environmental failure versus a code failure) apply to it unchanged.
