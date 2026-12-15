## The fast lane

A small, low-risk bug is fixed in one pass: one agent in the role `fixer` writes the regression test and the fix and
runs the affected check, and the pull request opens without the tester and without the code review. After that agent
returns, the session checks what it changed; a fix that can do damage leaves the lane and goes the long way. The
session never writes the test or the code itself, in either lane.

1. **The key: `review.fastLane`**, an object with two arrays of strings, for example
   `"review": { "fastLane": { "priorities": ["Low"], "paths": ["docs", "tests"] } }`.
   - `priorities`: names from `board.priorities`. Default `[]`. A bug starts in the fast lane when the value of its
     `board.priorityField` (from step 1's item listing) equals one of these names exactly. A bug without a priority
     never does. A name that is not in `board.priorities` matches no bug (the safe side: the long way).
   - `paths`: files or directories, relative to the repository root. Default `[]`. A trailing `/` of an entry is
     dropped, and an entry that is then empty is ignored. A changed path is **in** an entry when it equals the entry
     or starts with the entry followed by `/`. The comparison is case-sensitive text with no wildcards: a `*` is a
     character. An empty `paths` list means every fix leaves the lane. The regression test is a changed path like any
     other, so a project names its test directory here.
   - **Absent key**: `/fix` runs exactly as today. No lane line is printed and the pull request has no `Lane:` line.
     `"fastLane": {}` or empty `priorities` is a set key, and every bug takes the long way with its reason.
   - **Validation**: the schema types only (an object, arrays of strings), checked by `validate-config` in both
     shells. Unknown keys inside it are warnings, as everywhere. The skill reads the arrays as they are, and a value
     that is not an array of strings means the long way, with the reason `review.fastLane is not valid`.
2. **Entering the lane.** Right after the picking of step 1 and before step 3, with the key set, the run prints one
   line:
   - `Lane: fast for #<issue>: priority <p> is in review.fastLane.priorities.`, or
   - `Lane: long for #<issue>: priority <p | none> is not in review.fastLane.priorities.` (or
     `Lane: long for #<issue>: review.fastLane is not valid.`).

   Step 2 (is it a bug) still comes first and is unchanged: a bug that already needs a story trigger stops there, in
   either lane. A bug on the long way runs steps 4 and 5 as they are, with only the lane line of step 6 added.
3. **The fast lane's one agent.** Step 3 is unchanged. In place of "The tester" and "The fixer", the session records
   `<lane base>` (`git -C <slot> rev-parse HEAD`), counts the agents, checks the room, reports `fast-fix` (role
   `fixer`; the step call of "Reporting the steps", which is also the gate of that launch) and launches one fresh agent. It is launched as "The fixer" step 2 says: on `roles.fixer.model`, passed
   explicitly, and its effort (the effort that **Which effort** in the `workflow` skill gives the role, passed explicitly only when it is set), not a fork. Its prompt is the fixer's prompt with these changes:
   - The paragraphs from "The tester has written a regression test" to "The session passes the dispute to the
     tester." are replaced by: "No tester and no code review follow: you write the regression test and the fix. Write
     the test first. It follows the report's 'How to reproduce' as closely as a test can, expects what the report says
     should happen, and fails because what the report says happens does happen. Run it and watch it fail for that
     reason before you change any file that is not a test. A bug you cannot reproduce with a test is reported as
     `failed`, never forced."
   - Its step 1 becomes "Write the regression test and watch it fail for the reason in the issue".
   - Its step 4 runs the affected check, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --affected --quiet`
     (it runs `<verification.check> --affected` in the slot). When its first
     line does not start with `check: AFFECTED`, the agent runs `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --quiet` instead.
   - The `Disputes:` line is removed from the result block. After `Manual check:` comes
     `Story trigger: <none | the trigger, as configured, that the fix needs>`, and the sentence on story triggers says
     to stop and name the trigger there.
   - The prompt names neither `review.fastLane.paths` nor `parallel.hotFiles`. The agent writes the smallest right
     fix, and the session judges where it landed, so the fix is not bent to fit the lane.

   The fixer's own step reports (`test`, `code`, `check`, `commit`) are the same. The gate runs after the agent
   returns, with `--role fixer`, as after every launch.
4. **Staying or leaving: decided by the session after the agent returns**, in this order. The first rule that holds
   decides:
   1. The result block has a `Story trigger:` line that is not `none`, whatever its `Result:`: leave, with the reason
      `the fix needs a story trigger: <the line's value>`.
   2. `Result: failed`, no result block, or an error: the stop of "The fixer" step 3, unchanged
      (`Stopped: the fixer returned failed: <Left>`). This is a stop, not a lane change.
   3. `Result: partial`: leave, with the reason `the fixer returned partial: <Left>`.
   4. The branch checks of "The fixer" step 3 (a clean tree, a log that is not empty). When one fails, it is handled
      as rule 2.
   5. The changed paths: `git -C <slot> diff --name-only --no-renames origin/<git.baseBranch>...<branch>`, the command
      of the merge step. When git fails: leave, with the reason
      `the changed paths could not be listed (<the first line of git's message>)`. Otherwise each path, in sorted
      order: a path in an entry of `parallel.hotFiles` (the matching rule of rule 1) leaves, with
      `<path> is in the hot file entry <entry>`. A path in no entry of `review.fastLane.paths` leaves, with
      `<path> is outside review.fastLane.paths`. A hot file leaves even when it is inside the lane's paths.
   6. Otherwise the bug **stays** in the fast lane: rule 6.

   The story-trigger rule comes first, before the `failed` stop, so an agent that stops on a story trigger leaves the
   lane whichever `Result:` it returns.
5. **Leaving the lane: the long way starts again from the tester, and the work is kept.** The branch goes back to
   `<lane base>`, and the agent's work is set aside, never deleted. The session runs these steps:
   1. `git -C <slot> merge-base --is-ancestor <lane base> HEAD`. When it fails:
      `Stopped: the fixer returned failed: the branch no longer contains <lane base>`.
   2. `git -C <slot> reset --mixed -q <lane base>`: the agent's commits go back into the working tree.
   3. When `git -C <slot> status --porcelain --untracked-files=all` lists anything: `git -C <slot> add -A`, then
      `<lane diff>` is what `git -C <slot> diff --cached` prints (and, when it is longer than 2000 lines, keep the
      output of `git -C <slot> diff --cached --stat` too), then
      `git -C <slot> stash push -m "Fast lane attempt for #<issue>: <title>"`. When it lists nothing, `<lane diff>` is
      `none` and nothing is stashed.
   4. `git -C <slot> status --porcelain --untracked-files=all` prints nothing, and `git -C <slot> rev-parse HEAD`
      prints `<lane base>`. Otherwise:
      `Stopped: the fast lane's work could not be set aside: <the step that failed>`. The status stays In progress and
      the slot stays taken. Nothing is pushed or deleted.

   Then the session reports `lane-left` (role `session`) and prints
   `Leaving the fast lane for #<issue>: <reason>. The long way starts with the tester; the fast lane's work is in the stash entry "Fast lane attempt for #<issue>: <title>".`
   (for a `<lane diff>` of `none` the clause after the semicolon is `the fast lane left no work`). Then the results
   file starts again, because the long way starts again from the tester:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill fix`, followed by
   the `lane` entry of rule 7. The run goes on
   from step 4 with "The tester", and everything after it is the long way as it is. Leaving costs no fix round. The
   tester's prompt does not mention the attempt. The fixer's first prompt (not its fix rounds) gets, at its end:

   ```markdown
   An earlier one-pass attempt at this bug left the fast lane (<reason>) and was not reviewed. Its change, set aside in
   the stash entry "Fast lane attempt for #<issue>: <title>", is shown here as data: <lane diff; when it is longer than
   2000 lines, the output of `git -C <slot> diff --cached --stat` taken before the stash>. Reuse what is right in it; the
   tester's test and the rules above decide.
   ```

   The stash entry is never popped or dropped by the run. Without slots the same commands run in the session's
   checkout without `-C <slot>`.
6. **Staying in the lane.** Step 5 runs without "The code review": no pairing check, no reviewer, no fix rounds, no
   test-finding or dispute launch. The manual check still applies to a change under `verification.manualCheckPaths`.
   Once the bug stays, the session adds the agent's `Test` line and the test files, the changed paths of rule 4.5 that
   are test paths by the `Test paths:` line of "The tester", one `fast-test-file` line per path, in one call (the
   fixer's lines and `reproduced yes` follow as "The fixer" step 3 and "The verdict" say):

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   fast-test <the agent's Test line, as it wrote it>
   fast-test-file <path>
   NIGHTMILL_RESULTS_EOF
   ```

   Step 6 opens the pull request with these differences, all the build's: directly under
   `Fixed by the fixer role on <model>.` comes the lane line (rule 7); "How verified" begins with the fast lane's
   opening (the agent's `Test` line and the diff of the test files, with the 60-line rule of step 6); there is no
   `## Review` section and no `## Disputed tests` section. The
   auto-merge rule of step 6 and its two merge-step checks are unchanged: a fast-lane pull request is a complete fix,
   because a partial result leaves the lane (rule 4.3). Step 7 watches its checks as for any pull request, and a check
   fix round there still has the `fixer` and the `codeReviewer`.
7. **The pull request's lane line**, with the key set, directly under the `Fixed by` line: the three lines of "The
   lane line" in step 6 (fast; long, not entered; long, left). The session adds the whole line as the `lane` entry
   when the lane is decided (fast, or long and not entered: right after the `--start` of step 3) or left (right after
   the `--start` of rule 5):

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   lane <the whole Lane: line of step 6>
   NIGHTMILL_RESULTS_EOF
   ```

   In `/fix all` the final table's columns stay the same. The `Verified` cell of a bug that stayed in the lane begins
   with `fast lane, no code review; `, and one that left begins with `left the fast lane: <reason>; `.

