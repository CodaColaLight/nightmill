---
name: control
description: Run one pass of the opt-in load controller - measure CPU and memory, then raise or lower the agent limit within the configured bounds, or only say what it would change. Use in a loop (/loop 5m /nightmill:control) or when asked to adjust the agent limit to the machine's load.
---

Run one pass of the load controller. This skill changes nothing itself: only the script changes the agent limit and
the slot count, and only when `parallel.controlMode` is `apply`.

**Fixed lines.** `line.sh <key> <name>=<value>...` stands for
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/line.sh" <key> '<name>=<value>'...` (each argument in single quotes, a `'` in a
value written `'\''`): print, post or pass on the lines it prints unchanged, byte for byte. When it exits other than 0,
stop with the line it printed, or, when it printed none, with
`Stopped: line.sh could not run: <the first line of its answer, or "exit <c>">`, as for the skill's other `Stopped:`
lines.

**Workflow sections.** The rules this skill cites from the `workflow` skill are in its section files. Read each with
the Read tool once per run, at the point named here and not earlier; a run that never reaches a point does not read
its file, and a run resumed at a later step reads, before that step, each file whose point lies before it:
- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/parallel.md` ("Parallel work"): before the first gate call.

**The pause and the limits** (the `workflow` skill): before the pass run the gate, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh"`.
Exit 0: run the pass. Exit 1 or 2: print its
`Stopped:` line and run no pass (a loop goes on with its next pass, which checks again).

Run the script from inside the project (any checkout or worktree), and wait for it (it measures for
`parallel.loadWindowSeconds` seconds, 10 by default):

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/control.sh"`

Show the lines it printed, and any warning on standard error, as they are, and add nothing. Exit 0 or 1 ends the pass
(1: it could not measure and changed nothing). Exit 2: show its standard error and end this pass; a loop goes on with
its next pass.

When this runs in a `/loop` without an interval, run the next pass after the minutes of its `control: next pass in`
line.

Do not change the numbers by hand (`slot --capacity`), do not edit the config or a file under `.slots`, do not stop an
agent or free a slot, and do not turn the controller on or off: the maintainer sets `parallel.controlMode`.
