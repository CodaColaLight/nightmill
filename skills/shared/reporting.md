## Reporting the steps

A slot records what its agent is doing, so `/status` shows it `running` or `stalled`. A report is one call, with N
the slot number the take printed (`Slot N is yours`). A report just before a launch of a role, of the manual check and of
the pull request is the step call (**The step call** in **Parallel work**), made right after
the room check where one is made:
[[implementer: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> --slot <n> --skill next --role <role> --step <step> [--criterion <list>] [--round <r>]`;
|| fixer: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> --slot <n> --skill fix --role <role> --step <step> [--round <r>]`;]]
every other report is one call of `slot.sh --report`:
[[implementer: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --report <step> --slot <n> --skill next --role <role>`.
|| fixer: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --report <step> --slot <n> --skill fix --role <role>`.]] The report `watch-checks` is neither:
the watch call makes it itself (**The watch call** in **CI and merging**), so the session makes no report before a
watch call. A
report that
fails never stops the run: go on, and name a failed report you made yourself once, in your final message (a step call
names it in its line). A report
is not a board status. A run without slots (no `worktrees`, `git switch -c` in a single checkout) took no slot and
reports nothing. [[implementer: || fixer: In batch mode each bug reports to its own slot.]]

A step call also says which round is in flight[[implementer:, and which criterion || fixer:]]. A step that fits no line
below is reported without a flag:

- a `code-review`: `--round` with the number of fix rounds used before it, `0` when none;
- a `fix-round-<k>`, `dispute-<k>` or `test-finding-<k>`: `--round <k>`;
- a `check-fix-<k>` or `check-review-<k>`: `--round check-<k>`[[implementer:;
- the `implement` of a launch for one criterion or a group: `--criterion <list>`, the launch's criterion, or the
  group's joined with `,`;
- a relaunch of a criterion or a group after a dispute or an undo: both flags, `--criterion <list> --round <k>`, on each
  report just before it (`fix-round-<k>` and `implement`), with `<k>` the fix round the relaunch counts as. This line
  wins over every other. || fixer:. A bug has no numbered criterion, so no report names one.]]

The <producer> gets its own flags from the tails of its prompt. For a launch that is fix round `<k>` (of the code
review, of the extra review round, or a relaunch after a dispute or an undo) its prompt call therefore gets
`--tail tail-round` with the value `round` (`<k>`), only when there is a slot; with `--slot none` it is never added. A check
fix round takes `tail-check-fix`, never `tail-round`. A line of a step call that ends with `; report: ...` notes a flag
that was not recorded: the report was made, so go on.


The <producer> reports its own steps (the paragraph in its prompt); the session reports the others, the [[implementer:
|| fixer: tester's and the]] code review
[[implementer: too, because || fixer: too: the tester's prompt carries no report command, and]] the code reviewer cannot
run a script. A [[implementer: || fixer: `Stopped:` line of "The tester" reports `stopped` like every other. A]] slot
whose last step is `done` waits for its merge and shows
`stalled` once `worktrees.stalledAfterMinutes` has passed, until it is freed.
