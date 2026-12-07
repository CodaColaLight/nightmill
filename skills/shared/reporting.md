## Reporting the steps

A slot records what its agent is doing, so `/status` shows it `running` or `stalled`. A report is one call, with N
the slot number the take printed (`Slot N is yours`):
[[implementer: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --report <step> --slot <n> --skill next --role <role>`.
|| fixer: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --report <step> --slot <n> --skill fix --role <role>`.]] A
report that
fails never stops the run: go on, and name a failed report you made yourself once, in your final message. A report
is not a board status. A run without slots (no `worktrees`, `git switch -c` in a single checkout) took no slot and
reports nothing. [[implementer: || fixer: In batch mode each bug reports to its own slot.]]


The <producer> reports its own steps (the paragraph in its prompt); the session reports the others, the [[implementer:
|| fixer: tester's and the]] code review
[[implementer: too, because || fixer: too: the tester's prompt carries no report command, and]] the code reviewer cannot
run a script. A [[implementer: || fixer: `Stopped:` line of "The tester" reports `stopped` like every other. A]] slot
whose last step is `done` waits for its merge and shows
`stalled` once `worktrees.stalledAfterMinutes` has passed, until it is freed.
