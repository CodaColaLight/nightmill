# Iteration 117: one command, scripts/tester-files.sh, records, checks and restores the tester's files

Status: draft, awaiting approval (#544)

Story #544 of epic #533 (reducing the tokens spent), next to #540 to #543 (iterations 113 to 116). Today the session
of `/next` and of `/fix` guards the tester's files by "The tester's files" (`skills/shared/testers-files.md`, rules 1
to 5). It records each file as `<tester blobs>` and `<tester originals>` in its own context, with four git commands per
file. It checks every line with two more after every result of the producer, and undoes a change with about ten
commands in a fixed order. The record lives only in the session's context, so a resumed run rebuilds it from the
branch's diff. A new script, `scripts/tester-files.sh`, does each of these in one call: `--record` (rule 1),
`--check` (rule 3), `--restore` (rule 4) and `--list`, which reads the record back (decisions 1 to 6). The record is a
file in the checkout's own git folder, so it survives a resumed run (decision 2). The skills call the script. Rule 2
(`<round base>`), the dispute's judgement in rule 5 and the counting of an undone round stay the session's, word for
word (decisions 7 and 8). Files that change: `scripts/tester-files.sh` (new), `tests/smoke-tester-files.sh` (new),
`tests/test-tester-files-calls.sh` (new), `skills/shared/testers-files.md`, `skills/shared/code-review.md`,
`skills/shared/tester.md`, `skills/next/SKILL.md`, `skills/next/resume.md`, `skills/fix/SKILL.md`,
`skills/init/SKILL.md`, `tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`,
`tests/test-script-help.sh`, `tests/check.sh`, `README.md`, `.claude/CLAUDE.md` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. The script sets no status and runs no `gh`. No
  decision record changes or is needed.
- **No config key** is added, renamed or removed. The script reads no configuration at all: the session passes the
  checkout, the issue, the round, the round base and the producer (decision 1).
- **The slot marker** is not touched. The record is not in `<root>/.slots/` and not in the marker: it is a file in the
  git folder of the checkout (decision 2). The script never runs `slot.sh`.

**Invariants.** **Generic** holds: the script and the tests name no project; the test project is `acme`/`widgets`.
**Fixed flow** holds (above). **Bash only** holds: the script and the new tests are bash (decision 10), and no
PowerShell file is added. **Config-driven** holds: no value of a project is in the script. **Compatible** holds: no
marker or key changes. A run of an earlier version leaves no record, and a resumed run then builds the tester's files
from the branch's diff as today (decision 8).

**The manual check applies.** `skills/shared`, `skills/next`, `skills/fix` and `skills/init` change
(`verification.manualCheckPaths` holds `skills`). No file under `agents/` or `hooks/` changes. What to watch: after the
tester's first result the session makes one record call. After every result of the producer it makes one check call.
A change is undone with one restore call. The session runs none of `hash-object`, `update-index`, `checkout-index`,
`reset --mixed` or `diff --no-index` of its own for the tester's files. A resumed run reads the record back instead of
building it. Its steps are at the end of Tests.

**Shells and smoke steps.** `scripts/tester-files.sh` gets its smoke steps in the new `tests/smoke-tester-files.sh`
(the bench rule). They run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS and
in Git Bash on Windows weekly and on a release pull request. The change can break bash 3.2 or Git Bash: line endings
and git's filters, the form of `git rev-parse --path-format=absolute`, and `/dev/null` given to git. So the macOS and
Git Bash jobs are run by hand before the merge (`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit 6fd57c6 (main, after iteration 115 was delivered); every finding still holds.

- **The text the command replaces.** `skills/shared/testers-files.md`, "The tester's files": rule 1 (`hash-object
  -w`, `rev-parse -q --verify HEAD:<path>`, `ls-tree HEAD`, `diff --no-index -- /dev/null <path>`, the missing-file
  stop, `<tester originals>`), rule 3 (the two conditions), rule 4 steps 1 to 4 (the two ancestor checks,
  `reset --mixed -q`, then `update-index --add --cacheinfo`, `checkout-index -f` and `reset -q --` per file, the
  check again) and the places in rule 5 that record by rule 1 or check by rule 3. Rule 2 is one `git rev-parse HEAD`.
  Its `<round base>` is used elsewhere too: by the checks on a launch's result (`<round base>..HEAD`, "The
  checkpoints") and by the check fix round ("still `<round base>`").
- **Who uses the record.** `skills/shared/tester.md` step 3 ("Then record `<tester blobs>`", twice).
  `skills/shared/code-review.md` step 3 (committed or not by `<tester blobs>`, the diffs from `<tester originals>`) and
  step 4 (the test findings: "recorded as new in `<tester blobs>` and `<tester originals>` (round k)").
  `skills/next/SKILL.md` and `skills/fix/SKILL.md`, the check fix round's bullet **The tester's files**.
  `skills/next/resume.md`, "The checkpoint resume" step 1 and "The tester's files in a resumed code review".
  `skills/shared/extra-round.md` names rules 3 and 4 only by number.
- **A checkpoint's tester files** are committed whole and unchanged ("The checkpoints", "What is green and what is
  committed"), and the clean stop sets the uncommitted ones aside in the stash entry `Tests not yet in a checkpoint of
  #<issue>`, unchanged, which the checkpoint resume pops. So after a clean stop and a resume every tester file is
  unchanged by rule 3.
- **Where a record can live.** `slot.sh` keeps the marker, the ledger, the capacity and the check logs in
  `<root>/.slots/`. That folder does not exist without slots, and its files are the slots' and not a checkout's. Every
  checkout has a git folder of its own: `git rev-parse --path-format=absolute --git-path <name>` prints
  `<main>/.git/worktrees/slot-<n>/<name>` in a slot and `<main>/.git/<name>` in the main checkout. That folder is not
  in the working tree, not in the stash and not shared between worktrees. `slot.sh` already names a git older than 2.31,
  the first with `--path-format`.
- **The git objects.** An object written with `hash-object -w` is unreachable. `git gc` prunes such an object once it
  is older than `gc.pruneExpire` (two weeks by default). That is today's risk within a run; a record that outlives a
  run makes it longer (Risks).
- **The run permissions.** Group B of `/init` has 25 rules per slot. Five of them are used only by the tester's files:
  `hash-object`, `ls-tree`, `update-index`, `checkout-index` and `reset -q --` (no other skill, agent or reference file
  writes `git -C <slot> <one of them>`). `merge-base` and `reset --mixed -q` are also used by the fast lane
  (`skills/fix/fast-lane.md`, step 5). Group A has no rule for these forms, so without slots they prompt today. Group D
  has 10 rules and **Count.** is `30 + 25 × worktrees.slots`. `tests/lint.sh` checks that every slot git command a skill
  writes has a B rule ("the skills' slot git commands each have a B rule").
- **Tests that pin today's text**: `tests/lint.sh` ("the tester's tests are guarded": the seven git forms in
  `testers-files.md`; "init installs the run permissions": the B rules; the group D count `10 rules`, `the ten scripts
  of nightmill` and `**Ten scripts**`); `tests/test-checkpoints.sh` (the `merge-base --is-ancestor
  refs/remotes/origin/<branch> <round base>` form and `undoing the round would take back pushed commits of <branch>` in
  the shared file with the role `implementer`; `30 + 25 × worktrees.slots` in `/init` and the README);
  `tests/test-rebase-conflict.sh` (the same count); `tests/test-script-help.sh` (the list of scripts).
  `tests/test-shared-steps.sh` copies rule 1 of the shared file into a core as a break case, whatever its text.
- **Iteration 116** (#543, specified, not delivered) changes `skills/next/resume.md`. It keeps "The checkpoint
  resume" step 1's sentence on `<tester files>` and "The tester's files in a resumed code review" as they are. It also
  changes group D, **Count.**, the README's scripts table, the lint's counts, `tests/check.sh` and `.claude/CLAUDE.md`.
  Decision 9 gives the numbers for either merge order.

## Decisions

1. **The script and its forms.** `scripts/tester-files.sh`, bash, mode 100755, sourcing no library.
   Four forms:

   ```
   tester-files.sh --record --dir <dir> --issue <n> --round <k> [-- <path>...]
   tester-files.sh --check --dir <dir> --issue <n>
   tester-files.sh --restore --dir <dir> --issue <n> --base <round base> --producer implementer|fixer
   tester-files.sh --list --dir <dir> --issue <n>
   tester-files.sh -h | --help
   ```

   - The usage line is
     `usage: tester-files.sh --record --dir <dir> --issue <n> --round <k> [-- <path>...] | --check --dir <dir> --issue <n> | --restore --dir <dir> --issue <n> --base <round base> --producer implementer|fixer | --list --dir <dir> --issue <n>`.
     `-h` or `--help` in any position before `--` prints it on standard output and exits 0, before git runs.
   - `--dir <dir>`: the absolute path of the slot, or without slots of the session's checkout. It must be the top of a
     git working tree: `git -C <dir> rev-parse --show-prefix` succeeds and prints an empty line. `--issue <n>`:
     `^[1-9][0-9]{0,8}$`. `--round <k>`: `^(0|[1-9][0-9]{0,2})$`. `--base`: 40 or 64 lower-case hex digits.
     `--producer`: `implementer` or `fixer`.
   - The paths after `--` (with `--record` only): each relative to `<dir>`, not empty, not starting with `/`, with no
     segment `.` or `..`, and with no control character (C0, DEL). A path given twice counts once. `--round 0` may
     come with no path (the tester wrote nothing, or a resumed run found none): the record then holds no file.
   - Exactly one of the four modes. Every flag at most once. A flag without its value, an unknown word or a broken rule
     above is a usage error: the usage line on standard error, nothing on standard output, exit 2, nothing runs.
   - A checkout that is not on a branch (`git -C <dir> symbolic-ref -q --short HEAD` prints nothing) is exit 2,
     `Stopped: tester-files.sh: <dir> is not on a branch. Nothing was changed.`

2. **The record and where it lives.** One file per issue and checkout,
   `<git-path>/nightmill/tester-files-<n>.tsv`, where `<git-path>` is the folder that
   `git -C <dir> rev-parse --path-format=absolute --git-path nightmill` prints, made when missing. It lives in the
   checkout's own git folder: not in the working tree, not in `<root>/.slots/`, not in the marker and not in the stash.
   So it outlives the session, and `--list` in a resumed run finds it. The content of each file stays only in git's
   object store, as today; the record holds hashes. The file is written to a temporary file made with `mktemp` in the
   same folder and then moved over the old one, so a reader never sees half a record. Its lines, separated by tabs:
   - line 1: `nightmill tester files 1<TAB><n><TAB><branch>`, the branch `symbolic-ref` printed at round 0;
   - one line per tester file, in the order recorded:
     `<path><TAB><blob><TAB><head><TAB><mode><TAB><original blob><TAB><round added><TAB><rounds revised>`.
     `<blob>`, `<head>` and `<mode>` are rule 1's. `<original blob>` is the blob first recorded for the path. `<round
     added>` is the round of that first record. `<rounds revised>` lists the rounds whose record changed its blob,
     comma-separated, or `-`.

   A record whose first line is not of that form is exit 2, `Stopped: tester-files.sh cannot read <file>: it is not a
   record of this version. Nothing was changed.` A record of the issue whose branch is not the checkout's branch is no
   record (exit 3 below): the record of part 1 of a split story is not one of part 2. A record is never removed by
   the script; the next `--record --round 0` of the same issue in the same checkout replaces it.

3. **`--record`** (rule 1). For each path, in the order given:
   - `<blob>` is what `git -C <dir> hash-object -w -- <path>` prints. The file's content is written into the object
     store as the pristine copy, with git's filters (never `--no-filters`).
   - `<head>` is what `git -C <dir> rev-parse -q --verify HEAD:<path>` prints, or `none` when it prints nothing (a
     new file).
   - `<mode>` is the first field of `git -C <dir> ls-tree HEAD -- <path>` when `<head>` is not `none`. Otherwise it is
     the mode of the line `new file mode <mode>` that `git -C <dir> diff --no-index -- /dev/null <path>` prints (its
     exit code 1 means only that the files differ).

   With `--round 0` the record is new: its first line, then one line per path with `<original blob>` its `<blob>`,
   `<round added>` 0 and `<rounds revised>` `-`. Any older record of the issue in that checkout is replaced.
   With `--round <k>` (k at least 1) a record of the issue on this branch must exist (else exit 3). A path already in
   it gets new `<blob>`, `<head>` and `<mode>`. Its `<original blob>` and `<round added>` stay, and `k` is appended to
   `<rounds revised>` when the blob changed and is not already listed. A path not in it is added at the end with
   `<original blob>` its `<blob>`, `<round added>` k and `-`. A line is never removed.
   A path whose file is missing (not a regular file under `<dir>`) is exit 4 with
   `Stopped: the tester returned failed: it deleted <path>` (the first such path in the order given). On exit 4, as on
   every exit but 0, the record is left as it was. Exit 0 prints one line,
   `recorded<TAB><count of paths recorded in this call><TAB><count of files in the record>`.

4. **`--check`** (rule 3). For every file line of the record, in its order, the file is unchanged when both hold:
   - `git -C <dir> hash-object -- <path>` prints `<blob>` (the file exists and holds the tester's text), and
   - `git -C <dir> rev-parse -q --verify HEAD:<path>` prints `<blob>`, or prints `<head>` (for `<head>` `none`, it
     prints nothing).

   Anything else is a change, printed as one line, `changed<TAB><path><TAB><kind>`. `<kind>` is `missing` when no
   regular file is at the path (deleted, moved, or now a directory). It is `edited` when the file's hash is not
   `<blob>`. It is `committed` when the file holds the tester's text but HEAD holds other content at the path. The
   hashes are taken with git's filters, so a line-ending conversion on checkout is not a change. Exit 0 with no output
   when no file changed (also for a record with no file); exit 1 with the `changed` lines otherwise. `--check` writes
   nothing: no object (`hash-object` without `-w`), no index, no record.

5. **`--restore`** (rule 4). First the check of decision 4. When nothing changed it changes nothing, prints nothing
   and exits 0. Otherwise, in this order:
   1. `git -C <dir> merge-base --is-ancestor <round base> HEAD` must succeed, else exit 5 with
      `Stopped: the <producer> returned failed: the branch no longer contains <round base>`.
      With `--producer implementer` and `refs/remotes/origin/<branch>` present,
      `git -C <dir> merge-base --is-ancestor refs/remotes/origin/<branch> <round base>` must succeed too, else exit 5
      with `Stopped: the <producer> returned failed: undoing the round would take back pushed commits of <branch>`.
      `<branch>` is the record's. Each line has `<producer>` written out as `implementer` or `fixer`.
   2. Every changed path's `<blob>` must exist in the object store (`git -C <dir> cat-file -e <blob>`). One that is
      gone (pruned, Facts) is exit 5 with the line of step 4 for that path, before anything is changed.
   3. `git -C <dir> reset --mixed -q <round base>`: the round's commits are taken back. Their changes, and everything
      else the round left in the working tree, stay there, uncommitted.
   4. For every changed path, in the record's order: `git -C <dir> update-index --add --cacheinfo
      <mode>,<blob>,<path>`, then `git -C <dir> checkout-index -f -- <path>`, then `git -C <dir> reset -q -- <path>`.
      Git writes the tester's text into the working tree, creating its folder, with git's filters; no shell
      redirection is used. The index at the path is HEAD's again, so the file is uncommitted, as the tester left it.
   5. The check of decision 4 again. A path that still changed is exit 5 with
      `Stopped: the <producer> returned failed: the tester's file <path> could not be restored` (the first such path).

   Exit 0 prints one line `restored<TAB><path>` per path undone, in the record's order. Nothing else changes. No
   other file of the working tree is written, no file is deleted, and nothing is pushed or committed. No stash entry is
   made, popped or dropped, no branch other than the checkout's moves, and the record stays as it was.

6. **`--list`.** Reads the record without changing anything. Line 1 is `record<TAB><n><TAB><branch><TAB><count>`.
   Then one line per file, in its order:
   `file<TAB><path><TAB><blob><TAB><committed | not committed><TAB><original blob><TAB><round added><TAB><rounds revised>`.
   A file is `committed` when `git -C <dir> rev-parse -q --verify HEAD:<path>` prints its `<blob>`. That is the field
   the code review's prompt takes (decision 7). Exit 0, or exit 3 when there is no record.

   **The exit codes of every form.**

   | Exit | When | Output |
   |---|---|---|
   | 0 | done; `--check`: no file changed | decisions 3 to 6 |
   | 1 | `--check`: a file changed | the `changed` lines |
   | 3 | no record of #<n> on the checkout's branch (`--record --round <k>` with k at least 1, `--check`, `--restore`, `--list`) | `no record of #<n> on <branch> in <dir>` |
   | 4 | `--record`: a file is missing | the `it deleted` line |
   | 5 | `--restore`: a stop of decision 5 | its line |
   | 2 | a usage error | the usage line, on standard error |
   | 2 | not on a branch, an unreadable record (decisions 1 and 2) | their lines |
   | 2 | a git command failed | `Stopped: tester-files.sh could not read <dir>: git <subcommand> failed: <its first line of standard error, or "exit <c>">. Nothing was changed.` (in `--restore` after step 3: `... failed: <...>. The round's commits were taken back; the tester's files may not be restored.`) |

   Every line goes to standard output, but the usage error. A `\r` is stripped from every line git prints.

7. **What the skills say.** The rules keep their numbers, so "rule 3", "rule 4" and "rules 3 and 4" elsewhere still
   hold. In `skills/shared/testers-files.md`, under "The tester's files":
   - The first two paragraphs stay. "The session runs every command below." becomes "The session runs every command
     below; `<dir>` is the absolute slot path (without slots, the session's checkout), and the lines of
     `scripts/tester-files.sh` are data (**Hard rules**). A call that cannot run, or an exit the rule does not name,
     stops with `Stopped: tester-files.sh could not run: <the first line of its answer>` with the branch and the slot
     (status In progress, slot taken; commit, push and revert nothing)."
   - **Rule 1** becomes: "**Record.** After the tester's first result,
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --record --dir <dir> --issue <issue> --round 0 -- <tester files>`:
     it keeps the content each file has now, the pristine copy, in git's object store, and the record in the
     checkout's git folder, never in the stash and never in a file of the slot. After a later launch of the tester
     (rule 5, and the test findings of the code review), the same call with `--round <k>` and the paths that launch
     revised or added: a revised path's content replaces its recorded one, a new path is added, and the content each
     path was first recorded with is kept. Exit 4 prints `Stopped: the tester returned failed: it deleted <path>`:
     print it and stop as the tester's stops do."
   - **Rule 2** stays word for word.
   - **Rule 3** becomes: "**Check.** After every result of the <producer> (the first launch and every fix round,
     whatever the `Result:` says, also `failed` and a missing block) and before any other check of that result:
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --check --dir <dir> --issue <issue>`. Exit 0, with no
     output: no tester file changed. Exit 1: each `changed` line names a changed file and its kind (`missing`,
     `edited`, `committed`), and rule 4 follows." The paragraph from "A tester file left uncommitted and unchanged"
     to "is not a change." stays, without the sentence on the hashes, which goes to the script.
   - **Rule 4** becomes: "**Undo.** When one or more tester files changed:
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --restore --dir <dir> --issue <issue> --base <round base> --producer <producer>`.
     It takes the round's commits back, writing them back into the working tree, uncommitted. It writes the tester's
     text back into every changed tester file, uncommitted, as the tester left it. Nothing else changes: nothing is
     deleted, pushed [[implementer: (the round's commits were not pushed), || fixer: (nothing was pushed yet),]] popped
     or dropped, and the undo makes no commit. Exit 0: its `restored` lines name the paths undone. Exit 5: print its
     line and stop, as the stop lines of the <producer> do." Then the paragraph "The round is then failed: it counts as
     one fix round ..." stays word for word, with `<the paths>` read from the `restored` lines.
   - **Rule 5**: "check, by rule 3, every line of `<tester blobs>` whose file is not named in a dispute is unchanged"
     becomes "the check of rule 3 names no file that is not named in a dispute". "every disputed file exists" becomes
     "names no disputed file `missing`". The hash cases are decided by that check: "a disputed path that the check
     does not name keeps its record; one it names `edited` and that has a `revised:` answer is revised; one it names
     `edited` whose answers are all `stands:` fails the check, with `Stopped: the tester returned failed: it changed
     <path> but answered every test in it stands:`." "A revised path's new line is recorded by rule 1" and "Record, by
     rule 1, a line of `<tester blobs>` for every new file" become one sentence: "Record, by rule 1 with `--round <k>`,
     every revised path and every new file in one call, and add the new files to `<tester files>`; so the check after
     the next round compares against the revised text and an undone round restores it." Every other sentence of rule
     5, the paragraphs after it and the dispute prompt stay word for word.

   In `skills/shared/tester.md` step 3, both "Then record `<tester blobs>` (see "The tester's files" below); a path
   whose file is missing stops with ..." become "Then record them by rule 1 of "The tester's files" (below); its exit 4
   stops with ...". In `skills/shared/code-review.md` step 3, the session fills in the tester's part from
   `tester-files.sh --list --dir <dir> --issue <issue>`: a file is `committed` or `not committed` by its field. For
   every file whose `<blob>` differs from its `<original blob>`, the prompt gives `git -C <slot> diff <original blob>
   <blob>`, headed by the path and its `<rounds revised>`. A file whose `<round added>` is not 0 is listed as added in
   that round. The sentence "the session remembers the round of each of its launches that revised the file" is
   removed. In step 4, "Every file the tester created is recorded as new in `<tester blobs>` and `<tester originals>`
   (round k)" becomes "Every file the tester revised or created is recorded by rule 1 with `--round <k>`". In the
   check fix round's bullet **The tester's files** of `skills/next/SKILL.md` and `skills/fix/SKILL.md`, "with this
   run's `<tester files>`, `<tester blobs>` and `<tester originals>` as the review rounds and disputes left them"
   becomes "with this run's `<tester files>` and its record as the review rounds and disputes left them". In
   `skills/next/SKILL.md` the sentences of that bullet from "A resumed run (row N1) builds them" to "an empty list
   leaves nothing to check." become "A resumed run (row N1) takes them before the producer of its first round as
   "The tester's files in a resumed run" in "Resuming a story" says." The rest of the bullet stays. No placeholder
   `<tester blobs>` or `<tester originals>` is left in any skill.

8. **A resumed run reads the record** (criterion 4). In `skills/next/resume.md`, "The tester's files in a resumed
   code review" becomes **The tester's files in a resumed run** (N9, and the check fix round of N1). Its first two
   sentences become:

   ```
   First the earlier run's record: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tester-files.sh" --list --dir <slot path> --issue <issue>`.
   - **0**: `<tester files>` are the paths of its `file` lines, in their order. They are taken as they are now, as
     a resumed run takes them today: record them by rule 1 with `--round 0`, so the record is this run's and holds
     their text on resume; its exit 4 stops as rule 1 says.
   - **3** (no record of the issue on this branch: a run of an earlier version, or another part): take as
     `<tester files>` every path of `git -C <slot> diff --name-only origin/<git.baseBranch>...HEAD` that is a test
     path by the `Test paths:` line of "The tester", plus the paths the stash pop of "The checkpoint resume" put back,
     and record them by rule 1 with `--round 0`; an empty list leaves nothing to check.
   - Another exit: `Stopped: tester-files.sh could not run: <the first line of its answer>` with the branch and the slot.
   ```

   From there they are guarded as today: nothing is checked before the first launch, the first check is rule 3's
   after the producer's first result, and no stop and no hand-over is added (in N1's check fix round neither). The
   code review's prompt gives `committed` and `not committed` from
   `--list` (decision 7). The rest of the paragraph stays: "How verified" with "the earlier run's tester result is not
   known", the line under `Closes #<issue>` and the `Unmet tests for #<issue>: <title>` entry. The record holds files,
   not the tester's `Criteria` and `Failing` lines. Without slots `<slot path>` is the session's checkout, as
   everywhere in the file. In "The checkpoint resume" step 1, the sentence "`<tester files>` are the test paths of the
   branch's diff (as below) plus the popped paths; rule 1 of "The tester's files" records them, round 0. The code
   review's prompt lists the popped ones as not committed." becomes "After the pop, `<tester files>` and their record
   are taken as "The tester's files in a resumed run" says (below)." `/fix` has no resume, so its record is used only
   within a run.

9. **The run permissions, the README and the layout.** `/init`'s group B loses the five rules only the tester's files
   used (Facts): `Bash(git -C <S> hash-object *)`, `Bash(git -C <S> ls-tree *)`, `Bash(git -C <S> update-index *)`,
   `Bash(git -C <S> checkout-index *)` and `Bash(git -C <S> reset -q -- *)`. It becomes 20 rules per slot, the others
   in their order. `/init` never removes a rule a settings file already has ("Merge into the existing arrays without
   removing"), so a project keeps them until the maintainer deletes them. Group D gets `tester-files`, last. On main as
   it is (after iteration 115): group D 11 rules; **Count.** `31 + 20 × worktrees.slots` rules and one directory, 71
   rules for 2 slots and 111 for 4; "the eleven scripts of nightmill". When iteration 116 has merged first: 12 rules,
   `tester-files` after `resume`, `32 + 20 × worktrees.slots`, 72 and 112, "the twelve scripts". The README:
   - a row after `scripts/watch-checks.sh` (after `scripts/resume.sh` when it exists):
     `| scripts/tester-files.sh | The tester's files of a run, one call each: --record keeps each file's content in git's object store and a record in the checkout's git folder, which a resumed run reads back (--list); --check names the files changed since and prints nothing when none did; --restore takes the round's commits back and writes the tester's text back into the changed files, leaving every other file as it is. |`;
   - in "Run permissions" the slot bullet loses "the plumbing for the tester's files" and says "the `reset --mixed`
     form of the fast lane" for "the two `reset` forms". It gets `**Eleven scripts**` (or `**Twelve scripts**`) with
     `tester-files` and the count above;
   - the "Re-running" bullet adds "Until `/init` runs again after the upgrade to the version of iteration 117, every
     call of `tester-files.sh` prompts in an interactive session and is denied in a headless run, where the skill stops
     after the tester's first result with `Stopped: tester-files.sh could not run: ...`, the status In progress and the
     slot taken.";
   - the paragraph on the tester's files ("compares every tester file with what the tester left (`git hash-object`)")
     says "(`scripts/tester-files.sh`, from copies kept in git's object store)";
   - the test commands add
     `bash tests/smoke-tester-files.sh   # tester-files.sh: record, check, restore and list in a throwaway repository`.

   `.claude/CLAUDE.md` adds `tester-files` to the scripts line of "Layout".

10. **Portability.** The script and the new tests run under `set -uo pipefail`. They use no associative array, no
    `mapfile` and no `${x,,}`. The record is read with `IFS=$'\t' read -r`. `[[ =~ ]]` takes only patterns bash 3.2
    reads. Every git call runs as `git -C <dir> ...`. A path is passed after `--`, never inside a pattern. `mktemp` takes
    a template in the record's folder. The paths `--path-format=absolute` prints are used in the form git prints
    (`C:/...` under Git Bash). A git older than 2.31 is exit 2 with the git line of decision 6 (`git rev-parse failed:
    ...`). The fixtures with CRLF files run with `core.autocrlf` set in the test repository only.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command records the tester's files of a slot and their content | Decisions 1, 2 and 3 |
| 2 | A command says which of them changed since, and prints nothing when none did | Decision 4; the exit codes (decision 6) |
| 3 | A command restores the changed ones and leaves every other file as it is | Decision 5 |
| 4 | The record survives a resumed run | Decision 2 (where it lives), decisions 6 and 8 (`--list` and the resumed run) |
| 5 | The skills call the commands and count a restored round as today | Decisions 7, 8 and 9 |

## Tests

**`tests/smoke-tester-files.sh`** (new). It runs `scripts/tester-files.sh` with real git in a throwaway project: a
bare `origin.git`, a main checkout with one commit pushed, and a slot made with `git worktree add` on a branch
`feat/12-x`. A `git` shim first on the `PATH` logs each call's arguments and runs the real git. `FAKE_GIT_FAIL=<subcommand>`
makes the first call of that subcommand print `fake git: boom` and exit 128. Tester files: `tests/a.test.sh` (new,
untracked), `tests/b.test.sh` (committed before, then changed by the tester), `tests/run-c.sh` with mode 100755, a path
with a space, `tests/deep/new/d.test.sh` in a folder that does not exist on HEAD, and a CRLF file with
`core.autocrlf true`. Each step checks the exit code, the whole standard output and, where it says so, the shim's log:

1. `-h` and `--help`, first and last: the usage line, exit 0, an empty log. Usage errors, each exit 2 with the usage
   line on standard error and an empty log: no mode; two modes; `--dir` relative; `--dir` a subfolder of the slot;
   `--issue 0`; `--round 1000`; `--base abc`; `--producer tester`; a path `/abs`, `../x`, `a/./b` and one with a tab;
   a flag twice; an unknown word. A detached HEAD: its line.
2. `--record --round 0` (criterion 1): exit 0 and `recorded<TAB>6<TAB>6`. The record file is at the git-path of the slot (not
   under the slot's working tree and not under `.slots`), and its lines are exactly the expected ones: `<blob>` equals
   `git hash-object` of the file, `<head>` `none` for the new files and HEAD's blob for `b`, the mode `100755` for
   `run-c.sh`, `<original blob>` equals `<blob>`, round 0 and `-`. Each blob exists in the object store (`cat-file -e`).
   A missing path: exit 4, `Stopped: the tester returned failed: it deleted tests/gone.test.sh`, the old record
   unchanged (`cksum`). `--round 0` with no path: a record with no file line. A second `--round 0` replaces the record.
3. `--record --round 2 -- tests/b.test.sh tests/e.test.sh` after `b` was revised and `e` added: `b` gets its new blob,
   keeps its original blob and round 0, and gets `2` in its rounds revised. `e` is added at the end with round 2. A third
   call with `b` unchanged appends nothing. `--round 1` with no record: exit 3 and its line.
4. `--check` (criterion 2), each case from a fresh record: unchanged, exit 0 and no output at all (also with `b`
   committed as the tester wrote it, the CRLF file checked out again, and a record with no file). `a` edited → `changed
   tests/a.test.sh edited`, exit 1. `a` deleted, and `a` replaced by a folder → `missing`. `a` moved → `missing`. `b`
   committed with other content and the tester's text put back in the tree → `committed`. Three files changed → three
   lines in the record's order. An untracked file of the implementer and an edited file that is not a tester file →
   no output, exit 0.
5. `--restore` (criterion 3), with a round base taken and then a round that commits two commits. One commit edits
   `a` and `src/x.sh`; the other deletes `run-c.sh` and adds `src/y.sh`. The round also leaves `src/z.sh` uncommitted
   and edits the tracked `README` in the tree. Exit 0 and `restored<TAB>tests/a.test.sh`, `restored<TAB>tests/run-c.sh`.
   Afterwards: HEAD is the round base. `a` and `run-c.sh` hold the tester's bytes, uncommitted, `run-c.sh` with mode
   100755. `src/x.sh`, `src/y.sh`, `src/z.sh` and `README` hold the bytes the round left. `--check` exits 0. Then
   `deep/new/d.test.sh` deleted with its folder → restored with its folder. Nothing changed → exit 0, no output, and
   the shim's log holds no `reset`, `update-index` or `checkout-index`.
6. The stops of `--restore`: a round base that is no longer an ancestor (the branch reset behind it) → exit 5 and
   `Stopped: the implementer returned failed: the branch no longer contains <base>`, nothing changed. With
   `refs/remotes/origin/feat/12-x` after the round base: with `--producer implementer` exit 5, the pushed-commits line,
   nothing changed; with `--producer fixer` the restore goes on. A changed file's blob removed from the object store (a
   fixture repository whose loose object is deleted) → exit 5, the could-not-be-restored line, before any reset.
   `FAKE_GIT_FAIL=checkout-index` → exit 2 with the after-step-3 line.
7. `--list` (criterion 4): exit 0, the `record` line and one `file` line per file, `committed` for `b` committed with
   the tester's text and `not committed` for the others, and the rounds of step 3. No record → exit 3.
8. **The record survives a resumed run** (criterion 4). A record made, then in a new shell with an empty environment
   but `PATH`: `--list` prints the same lines. The clean stop's sequence follows: `git -C <slot> stash push
   --include-untracked -m "Tests not yet in a checkpoint of #12" -- <the uncommitted tester files>`, then
   `git -C <slot> stash pop stash@{0}`. After it `--check` exits 0 with no output. A `git switch` of the
   slot to another branch `feat/13-y` → `--list` exits 3 (another branch). Back on `feat/12-x` the record is found
   again. A record of issue 12 and one of issue 13 in the same checkout are kept apart. In the main checkout (without
   slots) the record goes to `<main>/.git/nightmill/`. A record whose first line is changed → exit 2 and its line.
9. **It changes nothing it should not** (criterion 3), for every call of steps 2 to 8. A snapshot is taken before and
   after each call: `git for-each-ref` of every ref (`refs/stash` and `refs/remotes` included), `git stash list`, `git
   worktree list --porcelain`, `git status --porcelain --untracked-files=all` of the main checkout and of the slot, the
   `cksum` of each worktree's index, of every file of both working trees, of every file under a `.slots` folder made
   for the test, and of every record file. It must be equal, but for exactly these. `--record` changes its own record
   file and adds objects. `--restore` changes HEAD's branch ref, the slot's index and the files of its `restored` lines.
   `--check` and `--list` change nothing at all. The shim's log holds only `rev-parse`, `symbolic-ref`, `hash-object`,
   `ls-tree`, `diff --no-index`, `cat-file`, `merge-base`, `reset`, `update-index` and `checkout-index` (with `-C`
   before them). `hash-object -w` is only in `--record`. It never holds `push`, `fetch`, `commit`, `add`, `stash`,
   `switch`, `checkout ` (with its space), `clean`, `rm`, `branch` or `reset --hard`.

**`tests/test-tester-files-calls.sh`** (new, criterion 5, a text guard on the repository). Each check has a break
case on a copy in a temporary folder:
(1) `skills/shared/testers-files.md` holds the three calls `scripts/tester-files.sh" --record --dir <dir> --issue
<issue> --round 0 -- <tester files>`, `--check --dir <dir> --issue <issue>` and `--restore --dir <dir> --issue
<issue> --base <round base> --producer <producer>`. Rule 2 holds `git -C <slot> rev-parse HEAD`. Rule 4 is followed
by "The round is then failed: it counts as one fix round" and "The previous round changed the tester's files".
(2) None of `skills/`, `agents/` holds `hash-object`, `update-index`, `checkout-index`, `diff --no-index`, `git -C
<slot> ls-tree`, `reset -q -- <path>`, `<tester blobs>` or `<tester originals>`.
(3) `skills/next/resume.md` holds **The tester's files in a resumed run** with `tester-files.sh" --list --dir`, the
bullets **0** and **3**, each recording with `--round 0`, and no line `changed after the earlier run recorded them`
(a break case puts that line back).
(4) `skills/shared/tester.md` and `skills/shared/code-review.md` name rule 1 or `--list` where decision 7 says.
(5) `scripts/tester-files.sh` holds none of `git push`, `fetch`, `commit`, ` add `, `stash`, `switch`, `checkout `
(with its space), `clean`, `reset --hard`, `gh ` or `slot.sh`.

**Pins that move.** `tests/lint.sh`, "the tester's tests are guarded": the seven git forms are checked in
`scripts/tester-files.sh` instead of `skills/shared/testers-files.md`, as their subcommands (`diff --no-index`,
`hash-object -w`, `rev-parse -q --verify`, `merge-base --is-ancestor`, `reset --mixed -q`, `update-index --add
--cacheinfo`, `checkout-index -f`), and the file must name the script's three
calls. "init installs the run permissions": the five B rules of decision 9 leave the list. Its group D pins become
`11 rules`, `the eleven scripts of nightmill`, `**Eleven scripts**` and `tester-files` in group D (or the twelve of
decision 9). `tests/test-checkpoints.sh`: the `merge-base --is-ancestor refs/remotes/origin/<branch> <round base>` pin
becomes `merge-base --is-ancestor refs/remotes/origin/` in `scripts/tester-files.sh`. The `undoing the round would take
back pushed commits of` pin moves there too, and `lacks 'nothing was pushed yet'` stays on the shared file.
`tests/test-checkpoints.sh` and `tests/test-rebase-conflict.sh`: `31 + 20 × worktrees.slots` (or 32), with `lacks '30 +
25 × worktrees.slots'` added. `tests/test-script-help.sh`: `tester-files` in its list. `tests/check.sh`: `add bash
smoke-tester-files.sh`, `add bash test-tester-files-calls.sh`, `map scripts/tester-files.*
smoke-tester-files.sh,test-tester-files-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh`,
and `test-tester-files-calls.sh` added to the maps of `skills/shared/*`, `skills/next/*` and `skills/fix/*`.
`tests/test-shared-steps.sh` passes unchanged: rule 1 still starts with `1. ` and the **Shared step:** sentences stay.

- Criterion 1: smoke-tester-files steps 2 and 3.
- Criterion 2: smoke-tester-files step 4 (the `changed` lines, and no output at all when none changed).
- Criterion 3: smoke-tester-files steps 5, 6 and 9 (the round's other files byte for byte, and the snapshot).
- Criterion 4: smoke-tester-files steps 7 and 8; test-tester-files-calls (3). Only the manual check shows a resumed
  session taking the record.
- Criterion 5: test-tester-files-calls (1) to (4), the moved pins, `bash tests/check.sh` green. That the session makes
  the calls and counts an undone round as one fix round is shown by the manual check.

**The manual check** (`verification.manualCheckText`), after `/init` has run again with this checkout, in a scratch
project on a board of its own, from another folder with `claude --plugin-dir <this checkout>` (decision record 0003).
`worktrees.stalledAfterMinutes` is 1 there. After each run read the session's transcript for its Bash calls:

1. **`/nightmill:next <n>`** on a story with two criteria: after the tester, one `tester-files.sh --record ... --round
   0 -- <paths>`. After every criterion launch, one `--check`, with no output. No `git hash-object`, `update-index`,
   `checkout-index` or `reset --mixed` of the session's own. The pull request's Review section shows no tester file
   revised.
2. **An undone round**: the same kind of story. While the first criterion launch runs, edit one tester file in the slot
   by hand. The session's check prints `changed <path> edited`. One `--restore` follows and prints `restored <path>`.
   The file holds the tester's text again, uncommitted. The round counts as one fix round (the next launch gets "The
   previous round changed the tester's files ..."), as today.
3. **A resumed run**: stop a run of a three-criterion story with Ctrl+C after its first checkpoint is pushed, set
   aside the uncommitted tester files as "After a stop other than the clean stop" says, and wait a minute. Then
   `/nightmill:next <n>` resumes at criterion 2. It makes one `--list`, then one `--record --round 0` with the listed
   paths, and no `--check` before criterion 2's launch; the first `--check` follows that launch's result.
4. **`/nightmill:fix <n>`** on a bug: one `--record ... --round 0` after the tester, one `--check` after the fixer,
   `--producer fixer` if a round is undone.

## Files touched

- `scripts/tester-files.sh` (new): decisions 1 to 6 and 10. Implementer.
- `skills/shared/testers-files.md`, `skills/shared/tester.md`, `skills/shared/code-review.md`,
  `skills/next/SKILL.md`, `skills/fix/SKILL.md`: decision 7. Implementer.
- `skills/next/resume.md`: decision 8. Implementer.
- `skills/init/SKILL.md`, `README.md`, `.claude/CLAUDE.md`: decision 9. Implementer.
- `tests/smoke-tester-files.sh` (new): Tests. Tester.
- `tests/test-tester-files-calls.sh` (new): Tests. Tester.
- `tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`, `tests/test-script-help.sh`,
  `tests/check.sh`: the pins. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly (with `32 + 20` when iteration 116 merged
  first):

  ```
  - Iteration 117 (#544): one command records, checks and restores the tester's files: scripts/tester-files.sh --record --dir <dir> --issue <n> --round <k> -- <paths> keeps each file's content in git's object store and a record in the checkout's own git folder (not in the slot, the stash or the marker), --check names each tester file changed since (missing, edited or committed) and prints nothing when none did, --restore --base <round base> --producer implementer|fixer takes the round's commits back and writes the tester's text back into the changed files only, leaving every other file as it is, and --list reads the record back. /next and /fix call it in place of the git plumbing of "The tester's files" and count an undone round as before; a resumed /next reads the earlier run's record back for its tester files and records them as they are on resume. /init's run permissions name the script and drop the five slot git rules only the tester's files used (31 + 20 per slot rules). tests/smoke-tester-files.sh tests every form against real git and proves that nothing else changes; tests/test-tester-files-calls.sh fails when a skill carries the plumbing again.
  ```

## Risks

- **A pruned blob.** The pristine copies are unreachable objects, and `git gc` prunes them after `gc.pruneExpire`
  (two weeks by default). A run resumed after that, with a gc in between, could not restore. The restore checks every
  blob it needs before it changes anything and stops with the could-not-be-restored line (decision 5, step 2), so the
  branch is never left half undone for this reason. The check itself does not need the objects.
- **A stale record.** A record of an earlier run of the same issue in the same checkout is replaced by the next run's
  round 0. A resumed run takes its paths only on the same branch, and records their text as it is on resume (decision
  8). So an edit made to a tester file between the stop and the resume is taken as the tester's, as today (Not done).
- **Not yet allowed.** Until `/init` runs again, every call prompts in an interactive run and is denied in a headless
  one. The run then stops after the tester's first result, with the status In progress and the slot taken. The README's
  "Re-running" bullet and the changelog say so.
- **Fewer slot rules.** A project whose skills are of an earlier version but whose `/init` is of this one would prompt
  for the five git forms. `/init` and the skills are of one installed version, and `/init` never removes rules a file
  already has, so this needs a downgrade.
- **The merge order with iteration 116.** Both change group D, **Count.**, the README's scripts table, the lint's
  counts, `tests/check.sh`, `.claude/CLAUDE.md` and `skills/next/resume.md` (116 keeps the two tester-files sentences
  that decision 8 changes). The second to merge rebases and takes the numbers of decision 9.
- **The pull request touches `.claude/CLAUDE.md`**, so auto-merge is withheld and the maintainer merges it, after the
  manual check and the macOS and Git Bash jobs.

## Size estimate

L: `scripts/tester-files.sh` about 330 lines; `tests/smoke-tester-files.sh` about 480; `tests/test-tester-files-calls.sh`
about 105; the five skill files and `resume.md` about 105 changed (rules 1, 3 and 4 shrink by about 40 lines); `/init`,
the pins, `README.md`, `.claude/CLAUDE.md` and `tests/check.sh` about 45; the changelog 1. That is about 1,070 changed
lines, in one pull request. The skills call a script that must ship in the same version, and the pins of
`testers-files.md` move with its text. A split would leave the skills calling a script that is not there yet, or
carrying the plumbing beside an unused script.

## Not done

- **The dispute's judgement** (the story's Out of scope): whether a disputed test is revised or stands, the tester's
  answers, the dispute prompt, the test-path and untracked checks of rule 5, and when a dispute is sent stay the
  session's. Only the record and the check in rule 5 call the script.
- **Rule 2** stays one `git rev-parse HEAD` of the session's: `<round base>` is also used by the checks on a launch's
  result and by the check fix round, so the script does not keep it.
- **Counting** stays as today: an undone round is one fix round, and its stop lines and the next round's paragraph are
  the session's (rule 4's last paragraph, word for word).
- **No removal of records**, and no command that lists the records of other issues. A record is a few hundred bytes
  and is replaced by the issue's next run in that checkout.
- **`resume.sh`** (iteration 116) does not read the record, and the resume rows do not change.
- **The fast lane** of `/fix` keeps its own undo (`merge-base` and `reset --mixed -q` with `<lane base>`): it has no
  tester's files.
- **The tester's `Criteria` and `Failing` lines** are not recorded: a resumed run still says the earlier run's tester
  result is not known.
- **No check on resume.** A resumed run does not compare the tester files with the earlier run's record before its
  first launch, and adds no stop and no hand-over: it records them as they are on resume, as today (decision 8). A
  stop for a tester file changed between the stop and the resume would be a new rule of the process, which the epic
  excludes; it may be a later story, not a promise of this one.
- No eval case.

## Left

- **The five slot rules** (decision 9) are dropped from `/init` because no skill writes those git forms any more. The
  issue does not ask for it. The maintainer may keep them; then group B stays at 25 rules and **Count.** is `31 + 25 ×
  worktrees.slots` (or 32).
- **Where the record lives** (decision 2): the checkout's git folder, not `<root>/.slots/`, because that folder
  exists only with slots and holds the slots' files, not a checkout's. Either keeps the marker and the configuration as
  they are.
