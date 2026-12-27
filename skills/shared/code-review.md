## The code review

After the <producer>'s result (not `failed`) and before the manual check, a different agent reviews the [[implementer:
change. || fixer: fix.]] The
findings format, the rounds and the pairing rule are in **Findings and fix rounds** in the `workflow` skill.

1. **The pairing.** Run `validate-config` on the project's base configuration
   (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/validate-config.sh" --base`, run in the project's checkout: the configuration on
   the base branch, **The configuration** in the `workflow` skill; a stop of that rule is exit 2). When it reports a line
   on `roles.codeReviewer.model` with the text `ranks below`, stop with
   `line.sh shared.code-reviewer-ranks-below producer=<producer> text=<the text of that line> issue=<issue>`
   (the line may name the other producer, then name it). When the validator cannot run (exit code 2, missing
   script), stop with `line.sh workflow.pairing-not-checked reason=<the reason>` A reviewer
   model that is not in `models.ranking` is only a warning of the validator and does not stop the run.
2. **Count and launch.** Count the agents as for the <producer>. Then check the room on the machine
   (**Parallel work** in the `workflow` skill). One Agent call: `subagent_type`
   `nightmill:code-reviewer`, not a fork, with the `model` that **Agent roles and models** gives `codeReviewer`
   (`roles.codeReviewer.model`, else the schema default), passed explicitly, and the effort that **Which effort** in the `workflow` skill gives the role, passed explicitly only when it is set. When the
   model cannot be used, stop with that section's line for `codeReviewer`, and when its effort cannot be used, with
   the effort line of **Which effort** for `codeReviewer`; in either case name the status and the slot.
3. **The prompt**, written by the command. It carries facts, not the <producer>'s own account (its [[implementer:
   `Criteria`,
   `Left`, `Decisions` || fixer: `Cause`, `Fix`,
   `Left`]] and `Disputes` lines) and not the tester's (its `Criteria`, `Failing` and `Answers` lines): the
   reviewer shares no context with either.

   It is the prompt call (**Prompt files** in the skill) with `--template [[implementer: next-code-reviewer
   --criteria all` (for a part `--criteria <the part's list>` and `--tail tail-part`) || fixer: fix-code-reviewer`]] and
   the values `spec` ([[implementer: the spec's path in the slot || fixer: the path in the slot of the spec the bug
   touches, or `none`]]), `producer-check` (the <producer>'s `Check:` line) and `range`
   (`origin/<git.baseBranch>...<branch>`). The command fills in the [[implementer: criteria || fixer: bug report and
   the title without a leading `[Bug] `]] verbatim, the invariants and the three paths of the test paths line, and
   the tester's part from `tester-files.sh --list --dir <dir> --issue <issue>`: a tester file is `committed` or
   `not committed` by its field; every revision of the tester is given as its diff from the blob first recorded,
   headed by the path and its rounds; an added file is listed with its round, without a diff (the reviewer reads it).
   These diffs are given in full and never cut; the 2000-line rule counts the change's diff alone. With no record both
   tester lines say `none`. The change is the `git diff` of the range; when it is longer than 2000 lines, its `--stat`
   and the line that tells the reviewer to read the changed files.
4. **Read the block.** `no findings`, or advisory findings only: go on and keep the advisory lines. With blocking
   findings, while fewer than `review.maxFixRounds` fix rounds have been used (a dispute exchange, an undone round and a
   round for test findings count too), sort the blocking lines. A blocking line is a test finding when its text begins with `test: `, whatever file it names;
   every other blocking line is a code finding. A test finding with the same file and text as one the tester answered `stands:` earlier in this run is not sent to the tester again; it stays open.

   **The results file.** Every block read here (the first review, every review after a fix round, the extra round's
   included; not the review of a check fix round) goes to the results file first, in one call: one `review` line per
   line of the block from its `Review:` line on, `<k>` the fix round before the review (0 for the first review), and,
   with the run's first review, `model-reviewer`, the exact string passed as `model` in the code reviewer's Agent call:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   model-reviewer <the model passed in the code reviewer's Agent call>
   review <k> <one line of the block, as the reviewer wrote it>
   NIGHTMILL_RESULTS_EOF
   ```

   When fix round `<k>` begins, at its first launch (the tester's for test findings, else the <producer>'s; also a
   dispute exchange and the relaunch after an undone round of "The tester's files", rules 5 and 4, and the extra review
   round), add `round <k>` and one `sent` line per blocking line the round passes on (to the tester or to the
   <producer>, as the reviewer wrote it; a dispute exchange passes none), in one call:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   round <k>
   sent <k> <the blocking line, beginning "- blocking ">
   NIGHTMILL_RESULTS_EOF
   ```

   After the tester's result for test findings is checked (below), add one `answer` line per `Answers` line:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   answer <k> <one Answers line of the tester, as it wrote it>
   NIGHTMILL_RESULTS_EOF
   ```

   Then fix round k:
   - **Test findings first.** With test findings to send: report `test-finding-<k>` and count the agents as for a
     dispute launch. Then check the room on the machine (**Parallel work** in the `workflow` skill). Record
     `<dispute base>`, launch `nightmill:tester` (on `roles.tester.model`, passed explicitly, and its effort
     (the effort that **Which effort** in the `workflow` skill gives the role, passed explicitly only when it is set), not a fork) with the prompt of the test-finding prompt call below, and check and record its result by rule 5 of "The tester's files", each named path by
     its kind: a path in `<tester files>` is decided by hash; a path that did not exist may be created or left absent;
     an existing file outside `<tester files>` stays unchanged. Every file the tester revised or created is recorded by
     rule 1 with `--round <k>`. Its `Answers` lines come one per test finding, in their order.
     When their number differs from the number of test findings sent (a missing or an extra line), the result is failed:
     stop with `line.sh shared.tester-failed-count reason=<the reason>`, the reason naming both counts, as rule 5 stops
     (status In progress, slot taken; commit, push and revert nothing). A model that cannot be used stops with the line
     of **Agent roles and models** for `tester`, and an effort that cannot be used with the effort line of **Which
     effort** for `tester`, adding that the status of #<issue> is In progress and the slot is taken.
   - **Then the <producer>.** When there is a code finding or the tester revised or wrote a test (an `Answers` line is
     `revised:`, or it added a new file beside answers that are all `stands:`): report `fix-round-<k>` and launch the
     fix (a fresh <producer>, as in "The <producer>", with its prompt call plus `--tail tail-findings-answered`, the
     value `answers` the tester's `Answers` lines, when the tester was launched in this round, and
     `--tail tail-findings`, the value `findings` the code findings' lines as the reviewer wrote them, when there are
     any, and, only with a slot, `--tail tail-round`, the value `round` `<k>`), read its `Result:` block as in "The <producer>", step 3 (the tester's files first, then a
     dispute) (`failed` stops the run as there), and review again from step 2 (the pairing is checked once, not
     again).
   - **Otherwise** (every test finding was answered `stands:` or stays open, the tester added no file, and there is no
     code finding): launch no <producer> and review no more; this review is the last.

   Round k is one fix round when the tester or the <producer> was launched in it, whatever the number and kinds of
   findings. With blocking findings and no round left (or the rounds ended by the tester's `stands:`): **When the
   rounds are used up** in **Findings and fix rounds** of the `workflow` skill applies to the final [[implementer:
   message, || fixer: message of one bug,]] once the
   pull request is open [[implementer: (steps 6 || fixer: (step 6); in "Batch mode" only]] to [[implementer: 8).
   || fixer: the `PR` cell of the final table.]] No valid block, or an error: stop with
   `line.sh shared.code-review-not-had reason=<the reason>` [[implementer: || fixer: In "Batch
   mode" this is a stop of
   that bug, handled like a `failed` <producer> (skipped), except for a model or an effort that cannot be used, which ends the run. A
   `Stopped:` line of the tester's launch for test findings is a skip of that bug in the same way; "Commit what exists"
   does not apply to it (the tester's uncommitted files stay as they are in the bug's slot).]]

   **The test-finding prompt call** (**Prompt files** in the skill) with `--template [[implementer:
   next-tester-findings --criteria all` (for a part `--criteria <the part's list>` and `--tail tail-part`) and the
   values `spec` (the spec's path in the slot), || fixer: fix-tester-findings` and the values]] `findings` (the test
   findings, one per line, without the leading `- blocking `) and `finding-paths` (one line per path the test findings
   name: `exists <path>` for a path in `<tester files>`, `absent <path>` for a path that does not exist in the slot,
   `other <path>` for an existing file outside `<tester files>`). The command writes each path with the one sentence of
   its kind. The prompt carries no line of the <producer>'s result and no advisory finding. The tail
   `tail-findings-answered` is written after the <producer>'s prompt, before the code findings when there are any.
5. **After the last review: the `## Review` section.** The build of `pr-body.sh` writes the section that **Findings
   and fix rounds** describes (the paragraph "The pull request" of the `workflow` [[implementer: skill) || fixer: skill,
   with `Author: <producer> role on <model>`)]] from the `review`, `round` and `sent` entries and the models of the
   results file. `Findings still open` are those of the
   last review, as the reviewer wrote them; `Findings fixed` are the blocking findings sent back in an earlier round
   and not repeated in the last review with the same file and text. The section comes after "How verified". When the last review has a blocking finding, do **not** enable auto-merge and say, where
   step [[implementer: 7 || fixer: 6]] says why auto-merge was withheld,
   `Auto-merge is not enabled: blocking review findings are still open (see Review).`
   Otherwise the rule of step [[implementer: 7 || fixer: 6]] decides, unchanged. Your final message to the maintainer
   says whether auto-merge is
   on and, if not, that blocking findings are open, and ends with the [[implementer: || fixer: verdict]] line
   [[implementer: of "The criteria line". When || fixer: ("The verdict"). With one bug, when]] the last review of this
   run has a blocking finding, the
   final message is the one of **When the rounds are used up** in the `workflow` skill: the fixable case with its
   proposal, or the decision case; it never offers a merge. With a person, the `Extra round` dialog or the `Finding <i>`
   dialogs of that paragraph follow, as **Asking the maintainer** in the `workflow` skill says, their record on the
   pull request. [[implementer: A run resumed at an open pull request (row N1) that finds
   blocking findings open in its body says
   `line.sh workflow.resumed-findings-open pr=<pr>` || fixer:]]
   After an extra round the section also has `- Extra rounds used: 1 of 1, accepted by the maintainer` and the
   `fixed in the extra round:` lines, as the `workflow` skill gives them.

A `partial` result is reviewed like a complete one.
