## The tester

The session keeps the [[implementer: || fixer: pick, the decision that it is a bug, the]] board, the slot and every hard
rule; the [[implementer: failing tests are || fixer: regression test
is]] the tester's.

1. **Count.** Before the launch count the agents running, as for the <producer> (the live agent limit from
   `slot.sh --capacity --porcelain`, else `parallel.maxAgents`). At the limit wait for
   one to end and say what you wait for; the session never writes the [[implementer: tests || fixer: test]] itself
   instead. The tester is one agent (its
   agent file has no `Agent` tool), and it has returned before the <producer> is launched, so a [[implementer: story
   || fixer: bug]] runs at most one
   producer at a time. Then check the room on the machine (**Parallel work** in the `workflow` skill).
2. **Launch.** One Agent call: `subagent_type` `nightmill:tester`, not a fork, not nightmill:worker, with the `model`
   that **Agent roles and models** in the `workflow` skill gives the role `tester` (`roles.tester.model`, else the schema
   default), passed explicitly, and the effort that **Which effort** in the `workflow` skill gives the role, passed explicitly only when it is set, and the prompt of the prompt call below. When the model cannot be used, stop
   with the line of that section for `tester`
   (`line.sh shared.tester-model-refused model=<model> reason=<the reason>`), and when
   its effort cannot be used, with the effort line of **Which effort** for `tester`
   (`line.sh shared.tester-effort-refused effort=<effort> reason=<the reason>`);
   in either case add that the status of #<issue> is In progress and the slot is taken; no <producer> is launched.
3. **Read the result.** The subagent's last message ends with the block of `agents/tester.md`. Record `<tester files>`,
   the paths of `git -C <slot> status --porcelain --untracked-files=all` (the path after the two status letters; every
   file is listed, not only its directory), then check, in this order:
   - `git -C <slot> log origin/<git.baseBranch>..HEAD` is empty (the tester committed nothing), and `<tester files>`
     is not empty; the one exception is a `Result: partial` whose [[implementer: every || fixer:]] `Criteria` line is
     `not tested`, where nothing
     is [[implementer: written, || fixer: written and]] `<tester files>` is [[implementer: empty and there is nothing to
     check; || fixer: empty;]]
   - every path of `<tester files>` is a test path by this line, with `iterations.specDir`, `iterations.decisionsDir`
     and `iterations.changelog` read from the configuration:

     `Test paths: a directory in the path is named test, tests, __tests__, spec, testdata, fixtures or __fixtures__, or the file name starts with test_ or test-, or contains _test. .test. -test. _spec. .spec. Test. or Tests.; never under iterations.specDir or iterations.decisionsDir, never iterations.changelog.`

   [[implementer: Then:
   - `Result: complete` or `Result: partial`, and both checks hold: go on with "The <producer>". Keep the tester's
     `Criteria` and `Failing` lines, `<tester files>` and the model passed, for the <producer>'s prompt and the pull
     request. Then record them by rule 1 of "The tester's files" (below); its exit 4 stops with
     its `Stopped:` line. || fixer: Then, in this order:]]
   - A path that is not a test path: print
     `line.sh shared.tester-not-tests paths=<the paths, comma-separated>` with the branch and the slot.
   - `Result: failed`, no result block, an error, a commit, or no changed path outside that exception: print
     `line.sh shared.tester-failed reason=<Left, or the reason>` with the branch and the slot.
   [[implementer: || fixer: - `Result: partial`: the bug is not reproduced. Print
     `line.sh shared.tester-not-reproduced issue=<issue> reason=<the reason> producer=<producer>` with the branch
     and the slot. `<the reason>` is the `not tested:` reason of the `Criteria` line, else every `Failing` line that is
     not `fails:`, joined with `; `.
   - `Result: complete`, and both checks hold: the bug is reproduced; go on with "The <producer>". Keep the tester's
     `Criteria` and `Failing` lines, `<tester files>` and the model passed, for the <producer>'s prompt and the pull request.
     Then record them by rule 1 of "The tester's files" (below); its exit 4 stops with
     its `Stopped:` line.]]

   When the result is accepted (the <producer> goes on), and before the <producer> is launched, add the tester's lines
   to the results file ("The results file") in one call: one `tester-criteria` line per `Criteria` line and one
   `tester-failing` line per `Failing` line, as the tester wrote them, and `model-tester` the exact string passed as
   `model` in the tester's Agent call (without slots `--dir` is the session's checkout):

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   model-tester <the model passed in the tester's Agent call>
   tester-criteria <one Criteria line of the tester, as it wrote it>
   tester-failing <one Failing line of the tester, as it wrote it>
   NIGHTMILL_RESULTS_EOF
   ```

   On [[implementer: either || fixer: any of the three]] `Stopped:` [[implementer: line: || fixer: lines:]] launch no
   <producer>, open no pull request, leave the status at In progress and the slot
   taken, [[implementer: || fixer: the tester's files uncommitted in the slot;]] commit, push and revert nothing. Do not
   start another agent on this [[implementer: story || fixer: bug]] in this run; never set Ready. [[implementer:
   || fixer: In "Batch mode" each of the three is a skip of that bug (see there).]]

**The prompt call** (**Prompt files** in the skill) with `--template [[implementer: next-tester --criteria all` (for a
part `--criteria <the part's list>` and `--tail tail-part`, "A story in several pull requests") || fixer: fix-tester`]]
and the value `spec` ([[implementer: the spec's path in the slot || fixer: the path in the slot of the spec the bug
touches, or `none`]]). The command fills in the [[implementer: criteria and the || fixer:]] body verbatim[[implementer:
|| fixer: , and the title without a leading `[Bug] ` in the criterion]].
