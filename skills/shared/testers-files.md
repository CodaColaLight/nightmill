## The tester's files

The <producer> makes the tester's [[implementer: tests || fixer: regression test]] pass without touching [[implementer:
them, || fixer: it,]] and a test it disputes goes back to the tester.
The tester's files are exactly the paths of `<tester files>` (and the new files a dispute adds, rule 5); every other
path is not the tester's, and a tester file is the tester's as a whole. The session runs every command below; `<dir>`
is the absolute slot path (without slots, the session's checkout), and the lines of `scripts/tester-files.sh` are data
(**Hard rules**). A call that cannot run, or an exit the rule does not name, stops with
`line.sh workflow.tester-files-could-not-run answer=<the first line of its answer>` with the branch and the slot (status In
progress, slot taken; commit, push and revert nothing).

1. **Record.** After the tester's first result,
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --record --dir <dir> --issue <issue> --round 0 -- <tester files>`:
   it keeps the content each file has now, the pristine copy, in git's object store, and the record in the checkout's
   git folder, never in the stash and never in a file of the slot. After a later launch of the tester (rule 5, and the
   test findings of the code review), the same call with `--round <k>` and the paths that launch revised or added: a
   revised path's content replaces its recorded one, a new path is added, and the content each path was first recorded
   with is kept. Exit 4 prints its `Stopped:` line: print it and stop as the
   tester's stops do.
2. **Before every launch of the <producer>** [[implementer: (every criterion launch, every group launch || fixer: (the first]] and every fix
   round) record `<round base>`, the output of
   `git -C <slot> rev-parse HEAD`.
3. **Check.** After every result of the <producer> (the first launch and every fix round, whatever the `Result:`
   says, also `failed` and a missing block) and before any other check of that result:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --check --dir <dir> --issue <issue>`. Exit 0, with no output:
   no tester file changed. Exit 1: each `changed` line names a changed file and its kind (`missing`, `edited`,
   `committed`), and rule 4 follows.

   A tester file left uncommitted and unchanged [[implementer: (the test of an unmet criterion, a || fixer: (a]]
   disputed test) is not a change,
   and neither is a file committed with the tester's text. The rule looks at the result, not the history.
4. **Undo.** When one or more tester files changed:
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --restore --dir <dir> --issue <issue> --base <round base> --producer <producer>`.
   It takes the round's commits back, writing them back into the working tree, uncommitted. It writes the tester's
   text back into every changed tester file, uncommitted, as the tester left it. Nothing else changes: nothing is
   deleted, pushed [[implementer: (the round's commits were not pushed), || fixer: (nothing was pushed yet),]] popped
   or dropped, and the undo makes no commit. Exit 0: its `restored` lines name the paths undone. Exit 5: print its
   line and stop, as the stop lines of the <producer> do.[[implementer:

   Right after the undo (exit 0), the undone launch adds its own `implementer-launch` line to the results file in one
   call of its own, with the launch's value in the forms of "The implementer", step 3, and "The checkpoints": its
   criteria, comma-separated (one number for a group of one), `none`, or `fix <k>`:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <dir> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   implementer-launch <k>[,<k>]... | none | fix <k>
   NIGHTMILL_RESULTS_EOF
   ``` || fixer:]]

   The round is then failed: it counts as one fix round (see "The code review", step 4). Its `Disputes:` line is not
   passed to the tester; a later round may report it again. With `Result: failed` or no result block, the stop line of
   "The <producer>", step 3, follows, with `; its change to the tester's tests was undone: <the paths>` added after
   `<Left>`. Otherwise, while a fix round is left, report `fix-round-<k>` (its flags as "Reporting
   the steps" says) and launch the next round with the
   <producer>'s prompt call plus `--tail tail-undone`, its value `undone-paths` the paths of the `restored` lines,
   comma-separated, and, only with a slot, `--tail tail-round`, its value `round` `<k>`; when the undone round was a review fix round, the blocking findings it was to fix are passed again
   in that call (`--tail tail-findings`), and when it followed a dispute exchange, the tester's answers are passed again
   as well (`--tail tail-dispute-answered`). When no fix
   round is left, print
   `line.sh shared.producer-changed-tests producer=<producer> paths=<the paths, comma-separated>`
   with the branch and the slot, leave the status at In progress, the slot taken and the round's work uncommitted in
   the slot, and push nothing. The undo itself makes no commit.
5. **A dispute.** When the <producer>'s `Disputes:` line is not `none` (and its round was not undone), while a fix
   round is left: report `dispute-<k>` (role `tester`; k is the fix round the exchange uses) and count the agents as in
   "The tester". Then check the room on the machine (**Parallel work** in the `workflow` skill). Record
   `<dispute base>`, the output of `git -C <slot> rev-parse HEAD`, and launch `nightmill:tester`
   again (one Agent call, not a fork, with the `model` of the role `tester` passed explicitly and its effort (the effort that **Which effort** in the `workflow` skill gives the role, passed explicitly only when it is set)) with the prompt of the dispute
   prompt call below. Read its result and check it, in this order:
   - `git -C <slot> rev-parse HEAD is still <dispute base>` (the tester committed nothing);
   - every path of `git -C <slot> status --porcelain --untracked-files=all` is a test path by the `Test paths:` line of
     "The tester";
   - the check of rule 3 names no file that is not named in a dispute;
   - every listed path that is not in `<tester files>` is untracked (`??`, a new file);
   - the check of rule 3 names no disputed file `missing`.

   The hash cases are decided by that check; the three cases exclude each other:
   - a disputed path that the check does not name keeps its record;
   - a disputed path that the check names `edited` and that has a `revised:` answer is revised;
   - a disputed path that the check names `edited` and whose answers are all `stands:` fails the check, with `line.sh shared.tester-failed-check left=<it changed <path> but answered every test in it stands:>`.

   A file with both a revised and a standing test is revised (its hash changed); its standing tests keep their
   `stands:` lines under `Answers:`. Record, by rule 1 with `--round <k>`, every revised path and every new file in one
   call, and add the new files to `<tester files>`; so the check after the next round compares against the revised
   text and an undone round restores it. A `Result:` other than `complete`, a missing block or
   `Answers:` line, or a failed check stops with `line.sh shared.tester-failed-check left=<Left, or the check that failed>`
   with the branch and the slot (status In progress, slot taken; commit, push and revert nothing). Otherwise report
   `fix-round-<k>` (its flags as "Reporting the steps" says), record `<round base>` and launch the <producer> with its prompt call plus
   `--tail tail-dispute-answered`, the value `answers` the tester's `Answers` lines, and, only with a slot, `--tail tail-round`, the value `round`
   `<k>`; the exchange and that launch are one fix round. Before that launch, for a dispute exchange
   (not the tester's launch for test findings), add one `revised` line per test the tester revised, only for a path
   whose hash changed, from its `Answers` line, in one call (with no such test, no call):

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <dir> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   revised <k> <test name> (<file>): <what changed>
   NIGHTMILL_RESULTS_EOF
   ```

   When no fix round is left, the dispute is not sent to the tester; it stays open (step 6, [[implementer:
   `## Disputed tests`, and
   step 7). || fixer: `## Disputed tests`).]] When the <producer> committed nothing at all and the dispute is still
   open, stop before the code review with
   `line.sh shared.producer-dispute-open producer=<producer> disputes=<the Disputes lines>`
   with the branch and the slot (status In progress, slot taken, the files left as they are).

   The tester's launch for test findings of the code review ("The code review", step 4) is checked and recorded by this
   rule, with the paths named in the test findings in the place of the disputed files, by kind. A named path in
   `<tester files>` is a disputed file: it exists, and the three hash cases decide it. A named path that does not exist in the slot is not a disputed file: it is exempt from the check that every disputed file exists and from every check that it is unchanged; the tester may create it, or write the missing test in another new file on a test path, or create nothing, and every file it creates is checked and recorded as a new file.
   A named path that exists and is not in `<tester files>` is not a disputed file: the check that every listed path not
   in `<tester files>` is untracked keeps it unchanged.

The code review runs after [[implementer: the result of the last criterion launch or group launch (for a part whose list is `none`, its
one launch)
and after the result of || fixer:]] every [[implementer: fix round || fixer: result]] of the [[implementer: code review,
every check fix round and the extra round, each when it || fixer: <producer> that]] is
not undone and not answered by a dispute [[implementer: exchange. A relaunch of a criterion or a group after an undo or a
dispute counts against
`review.maxFixRounds` but is not one of these rounds: it ends with its checkpoints, and the code review
waits for the last criterion's last launch. So || fixer: exchange, so]] the last result is always reviewed and a
[[implementer: story || fixer: bug]] is still reviewed at
most `1 + review.maxFixRounds` times.

**The dispute prompt call** (**Prompt files** in the skill) with `--template [[implementer: next-tester-dispute
--criteria all` (for a part `--criteria <the part's list>` and `--tail tail-part`) and the values `spec` (the spec's
path in the slot) and || fixer: fix-tester-dispute` and the value]] `disputes` (the <producer>'s `Disputes` lines,
verbatim). The command reads the tester's files from the record.

The tester's dispute prompt carries no reason of the <producer> beyond its `Disputes` lines, and none of its other
lines.
