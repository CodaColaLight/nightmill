# Iteration 118: one command, scripts/verdict.sh, checks a checkpoint and prints the criteria line and the verdict line

Status: delivered in iteration 118 (PR #607)

Story #545 of epic #533 (reducing the tokens spent), after #540 to #544 (iterations 113 to 117). Today three steps that
end in a line the guard or a stop depends on are done by the session in prose. After each criterion launch of `/next`
it runs three git checks on the launch's commit ("The checkpoints", "The checks on a launch's result"). At the end of a
run it derives `Criteria met: <k> of <n>` from the checkpoint subjects on the branch ("The criteria line"). `/fix`
derives `Verdict: reproduced <yes | no>, fixed <verified | partial | failed>` from its table ("The verdict"). The
guard (`scripts/guard.sh`, `body_check`) reads the two lines before an agent's auto-merge, so a line the model types
wrong can withhold or allow a merge. A new script, `scripts/verdict.sh`, does each in one call: `--checkpoint` checks a
checkpoint commit and prints `pass` or the rule that failed (decision 3), `--criteria` prints the criteria line of a
story's branch (decision 4), and `--verdict` prints the verdict line of a bug (decision 5). The skills call it and put
its line into the pull request body and the final message unchanged (decision 7). What counts as met, as verified
and as a checkpoint stays as iterations 99 and 102 define it, rule for rule. Files that change: `scripts/verdict.sh`
(new), `tests/smoke-verdict.sh` (new), `skills/next/SKILL.md`, `skills/next/resume.md`, `skills/fix/SKILL.md`,
`skills/fix/batch.md`, `skills/init/SKILL.md`, `tests/test-verdict-lines.sh`, `tests/lint.sh`,
`tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`, `tests/test-script-help.sh`, `tests/check.sh`,
`README.md`, `.claude/CLAUDE.md`, `.github/ISSUE_TEMPLATE/nightmill-bug.yml` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. The script sets no status and runs no `gh`. No
  decision record changes or is needed.
- **No config key** is added, renamed or removed. The script reads one existing key, `git.baseBranch`, from the base
  branch's configuration (decision 4), as `scripts/resume.sh` does.
- **The slot marker** is not touched. The script never runs `slot.sh` and reports no step.

**Invariants.** **Generic** holds: the script and the tests name no project; the test project is `acme`/`widgets`.
**Fixed flow** holds (above). **Bash only** holds: the script and the new test are bash (decision 9), and no
PowerShell file is added. **Config-driven** holds: the base branch comes from `git.baseBranch`, and every other value
is passed by the session or is a fixed rule of the plugin. **Compatible** holds: no marker or key changes, and the
lines are byte for byte the forms of iteration 102, so a body written by an earlier version reads the same to the guard,
and a branch with checkpoints of an earlier run gives the same line.

**The manual check applies.** `skills/next`, `skills/fix` and `skills/init` change (`verification.manualCheckPaths`
holds `skills`). No file under `agents/` or `hooks/` changes. What to watch: after every criterion launch the session
makes one `verdict.sh --checkpoint` call and runs no `git log --format=%s <round base>..HEAD` or `git status --porcelain`
of its own for it; the pull request body's `Criteria met:` or `Verdict:` line is the one the call printed; the final
message ends with it. Its steps are at the end of Tests.

**Shells and smoke steps.** `scripts/verdict.sh` gets its smoke steps in the new `tests/smoke-verdict.sh` (the bench
rule). They run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS and in Git Bash
on Windows weekly and on a release pull request. The change can break bash 3.2 or Git Bash (`[[ =~ ]]` with groups,
`git status -z` parsing, CRLF from git), so the macOS and Git Bash jobs are run by hand before the merge
(`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit 58017f6 (main, after iteration 117 was delivered); every finding still holds.

- **The checks on a launch's result** (`skills/next/SKILL.md`, "The checkpoints", "The push after each checkpoint",
  item 3): `git -C <slot path> log --format=%s <round base>..HEAD` prints at most one line, exactly one for
  `Result: complete`; that line is the met or the not-met message; `git -C <slot path> status --porcelain
  --untracked-files=all` lists only paths of `<tester files>`. A failure stops with
  `Stopped: the implementer returned failed: its commits are not the checkpoint of criterion <k>: <the subjects, joined with "; " | its tree has other files: <paths>>`.
  "A partial launch with no commit has nothing to push." The check runs after rule 3 of "The tester's files".
- **The message** ("The message"): `Iteration <N>: criterion <k> of <c>: <text> (#<issue>)` and
  `Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)`. `<text>` holds only ASCII letters, digits, spaces
  and `. , ; ( ) + = _ '`, no run of spaces, no leading or trailing space, at most 60 characters (57 and `...` when
  cut), or `(no text)`. The session builds it from the issue and passes it in the launch's paragraph.
- **The criteria line** ("The criteria line"): its four forms, `<n>` the criteria of the run (all `<c>`, or a part's
  list, 0 for `none`), `<k>` those whose last matching subject is met, the not-met numbers ascending, joined with `, `.
  Derived from `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD`, for row N1 from
  `git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>` in the main checkout, with the pattern
  `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `; a later subject of the same `<k>` replaces
  an earlier one; a criterion with no matching subject is not met; a `<k>` not of the run is ignored.
  `skills/next/resume.md`, "The checkpoint resume" step 2, refers to that pattern by "How it is derived".
- **The verdict** (`skills/fix/SKILL.md`, "The verdict"): the four lines and the seven-row table (Reproduction,
  Fixer's last result, Pull request, Verdict); "A run that ends without a pull request is `failed`, whatever the fixer
  returned"; `reproduced no` with `verified` or `partial` cannot occur. The verdict is not derived from commits: the
  fixer's commit "names the bug", and nothing on the branch says whether the tester reproduced it or whether the fixer
  returned `partial`. `skills/fix/batch.md` ends the batch's message with `#<n> Verdict: ...` lines.
- **The guard** (`scripts/guard.sh`, `body_check`): a line beginning `Verdict: ` must equal
  `Verdict: reproduced yes, fixed verified`; a line beginning `Criteria met: ` must match
  `^Criteria met: ([0-9]+) of ([0-9]+)( in part [1-9] of [1-9])?$` with the two numbers equal; a trailing CR is
  removed first; otherwise `nightmill guard: refused: auto-merge of a pull request whose verdict is "<the line>". ...`.
- **The record of the tester's files** (iteration 117): `scripts/tester-files.sh --list --dir <dir> --issue <n>`
  prints `record<TAB>...` and one `file<TAB><path><TAB>...` line per tester file, exit 3 when there is none. Every
  criterion launch follows the tester's record at round 0 (rule 1), so a record exists when a checkpoint is checked.
- **The run permissions**: group D of `/init` has 12 rules (`slot` to `tester-files`), **Count.** is
  `32 + 20 × worktrees.slots` (72 for 2 slots, 112 for 4), "the twelve scripts of nightmill". The README has
  `**Twelve scripts**` and `32 + 20 × worktrees.slots`. Pinned by `tests/lint.sh` (`12 rules`, `the twelve scripts of
  nightmill`, `**Twelve scripts**`, one group-D case per script), `tests/test-checkpoints.sh` and
  `tests/test-rebase-conflict.sh` (the count in `/init` and the README). `tests/test-script-help.sh` lists every script;
  `tests/test-docs-low-gaps.sh` checks that the `.claude/CLAUDE.md` layout and the bug form's "A script (...)" list
  name every script.
- **Tests that pin the text this story touches**: `tests/test-verdict-lines.sh` pins the `/fix` table header and its
  seven verdict cells in order (they stay: the table stays, decision 5), `A criterion of the run with no matching
  subject is not met`, and the two `git log --reverse` forms in `skills/next/SKILL.md`. No test pins the three bullets
  of "The checks on a launch's result".
- **Iteration 117 has merged** (58017f6), so the numbers below do not depend on it. No other story that adds a script
  is specified at the time of writing.

## Decisions

1. **The script and its forms.** `scripts/verdict.sh`, bash, mode 100755. It sources `scripts/lib/json.sh` and
   `scripts/lib/baseconfig.sh` (for `--criteria` only) and calls `scripts/tester-files.sh --list` (for `--checkpoint`
   only). Three forms:

   ```
   verdict.sh --checkpoint --dir <dir> --issue <n> --iteration <N> --criterion <k> --of <c> --text <text> --base <round base> --result complete|partial
   verdict.sh --criteria --dir <dir> --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>] [--head <ref>]
   verdict.sh --verdict --reproduced yes|no --fixer complete|partial|failed|none --pr opened|none
   verdict.sh -h | --help
   ```

   - The usage line is
     `usage: verdict.sh --checkpoint --dir <dir> --issue <n> --iteration <N> --criterion <k> --of <c> --text <text> --base <round base> --result complete|partial | --criteria --dir <dir> --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>] [--head <ref>] | --verdict --reproduced yes|no --fixer complete|partial|failed|none --pr opened|none`.
     `-h` or `--help` in any position prints it on standard output and exits 0, before git runs.
   - Values: `--dir` an absolute path: the slot, or
     without slots the session's checkout (in row N1 the main checkout). That it is the top of a git working tree
     (`git -C <dir> rev-parse --show-prefix` succeeds and prints an empty line) is checked first when the mode runs,
     and a `--dir` that is not (a subfolder, a folder outside any repository, a path that does not exist) is the
     `could not read` stop of decision 2, not a usage error.
     `--issue` `^[1-9][0-9]{0,8}$`. `--iteration` `^[1-9][0-9]{0,5}$`. `--of` `^[1-9][0-9]{0,3}$`. `--criterion`
     `^[1-9][0-9]{0,3}$` and at most `--of`. `--base` 40 or 64 lower-case hex digits. `--part` `^[1-9]$`, `--parts`
     `^[2-9]$`, `--part` at most `--parts`; `--part`, `--parts` and `--list` come all three or none. `--list` is `none`
     or numbers from 1 to `--of`, comma-separated, without spaces, each at most once. `--head` is `HEAD` (the default)
     or `refs/remotes/origin/<name>`, `<name>` of `[A-Za-z0-9._/-]` and not starting with `-`.
   - `--text` must already be a `<text>` of "The message": 1 to 60 characters, each an ASCII letter, a digit, a space
     or one of `. , ; ( ) + = _ '`, no leading or trailing space and no two spaces in a row (`(no text)` passes). The
     script never builds the text from the issue: no text of the issue reaches the shell but the one the session has
     already reduced to that set, as today. A text that breaks the rule is a usage error.
   - Exactly one of the three modes, every flag at most once, only the flags of its mode. A flag without its value
     (a next word that starts with `--` counts as missing), an unknown word or a value that breaks its form above is a
     usage error: the usage line on standard error, nothing on standard output, exit 2, nothing runs. A usage error is
     only a wrong flag, decided from the words alone; what needs git to know (the top of a working tree, a ref) is a stop
     of decision 2.

2. **Output and exit codes of every form.** Every line goes to standard output, but the usage error and the note of
   `base_config`'s fallback (standard error, as `resume.sh` prints it). A `\r` is stripped from every line git
   prints, and every subject printed has its control characters (C0, DEL) removed. The script writes no file, no ref,
   no index and no object, and runs no `fetch`, `commit`, `add`, `stash`, `push`, `reset`, `switch` or `gh`.

   | Exit | When | Output |
   |---|---|---|
   | 0 | `--checkpoint`: every rule holds | one line, `pass<TAB><the commit's full hash>`, or `pass<TAB>none` for a partial launch with no commit |
   | 0 | `--criteria`, `--verdict`: done | one line, the line of decision 4 or 5 |
   | 1 | `--checkpoint`: a rule failed | line 1 `fail<TAB><commits \| message \| tree>`, line 2 the stop line of decision 3 |
   | 2 | a usage error | the usage line, on standard error |
   | 2 | `--verdict`: facts that cannot occur (decision 5) | `Stopped: verdict.sh: the facts "<the three values>" cannot occur together. Nothing was printed for the verdict.` |
   | 2 | `--checkpoint`, `--criteria`: `--dir` is not the top of a git working tree (`git -C <dir> rev-parse --show-prefix` fails or prints a non-empty line), checked before any other git call | `Stopped: verdict.sh could not read <dir>: not the top of a git working tree. Nothing was changed.` |
   | 2 | `--checkpoint`: no record of the tester's files (`tester-files.sh --list` exit 3) | `Stopped: verdict.sh could not read <dir>: no record of the tester's files of #<n>. Nothing was changed.` |
   | 2 | `--criteria`: the configuration stops (`base_cfg_stop`), `--head` or `origin/<git.baseBranch>` does not name a commit | `Stopped: verdict.sh could not read <dir>: <base_cfg_stop, or "<ref> does not name a commit">. Nothing was changed.` |
   | 2 | a git command or `tester-files.sh --list` failed otherwise | `Stopped: verdict.sh could not read <dir>: <git <subcommand> \| tester-files.sh> failed: <its first line of standard error, or "exit <c>">. Nothing was changed.` |

3. **`--checkpoint`** (criterion 1). The rules of today, in this order; the first that fails decides:
   1. **commits**: `git -C <dir> log --format=%s <round base>..HEAD` prints at most one line, and exactly one with
      `--result complete`. Else `fail<TAB>commits`.
   2. **message**: with one line, it equals `Iteration <N>: criterion <k> of <c>: <text> (#<issue>)` with
      `--result complete`, or `Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)` with
      `--result partial` (string equality, built from the flags). Else `fail<TAB>message`.
   3. **tree**: every path of `git -C <dir> status --porcelain=v1 -z --untracked-files=all` (both paths of a rename
      or copy entry) is the path of a `file` line of `tester-files.sh --list --dir <dir> --issue <n>`. Else
      `fail<TAB>tree`. Whether those files are unchanged is rule 3 of "The tester's files", which runs before this call
      and is not repeated here.

   Line 2 of a failure is today's line, with `<k>` from `--criterion`:
   `Stopped: the implementer returned failed: its commits are not the checkpoint of criterion <k>: <detail>`.
   `<detail>` is, for `commits` and `message`, the subjects of rule 1 in `git log`'s order, joined with `; `, or
   `no commit` when there is none; for `tree`, `its tree has other files: <the other paths in git's order, joined with
   ", ">`. With every rule holding: `pass<TAB><git -C <dir> rev-parse HEAD>` when rule 1 printed a line, else
   `pass<TAB>none` (only with `--result partial`). A `Result: failed` launch or a missing block is not checked: it
   stops with the line of "The implementer", step 3, as today.

4. **`--criteria`** (criterion 2, a story's branch). `<base>` is `git.baseBranch` (default `main`) of the base
   branch's configuration, read with `base_config <dir>` and `json_text`, as `resume.sh` reads it. The subjects are
   `git -C <dir> log --reverse --format=%s origin/<base>..<head>`, `<head>` the `--head` value. The run's criteria are
   1 to `<c>` (`--of`) without `--part`, or the numbers of `--list` with it (none for `none`); `<n>` is their count.
   Each subject matching `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: ` (with `<N>` from
   `--iteration`) records criterion `<k>` as met or not met, a later subject of the same `<k>` replacing an earlier
   one. A criterion of the run with no matching subject is not met; a `<k>` not of the run is ignored; merge commits
   and fix-round commits do not match. `<k>` of the line is the count of the run's criteria recorded met; the not-met
   numbers are the others, ascending, joined with `, `. The line is exactly one of:
   - `Criteria met: <k> of <n>` (all met, without `--part`);
   - `Criteria met: <k> of <n>; not met: <j>, <j>` (without `--part`);
   - `Criteria met: <k> of <n> in part <p> of <m>` (all met, with `--part <p> --parts <m>`; `0 of 0` for `--list none`);
   - `Criteria met: <k> of <n> in part <p> of <m>; not met: <j>, <j>`.

   These are the rules of "The criteria line", unchanged; the script is their one place.

5. **`--verdict`** (criterion 2, a bug). The verdict of a bug is decided by the run's facts, not by its commits
   (Facts), so the flags carry the three columns of today's table and the script applies it:
   - `--reproduced yes`: the tester's `Result: complete` on the long way, or the fast lane's agent's `Result: complete`
     for a bug that stays in the lane, accepted by the session; `no` otherwise.
   - `--fixer`: the fixer's last result that was not undone (the first launch, the last review fix round, or the extra
     round when one ran; on the fast lane the one agent's): `complete`, `partial` (an open dispute included), `failed`
     (also no block, a branch check that fails, or an undone last round), or `none` when no fixer was launched.
   - `--pr opened`: a pull request is opened (or a draft after a rebase conflict) with the body this line goes into;
     `none` when the run ends without one.

   The line: `--pr none` gives `Verdict: reproduced <yes | no>, fixed failed`; `--pr opened` with `--fixer complete`
   gives `Verdict: reproduced yes, fixed verified`, with `--fixer partial` `Verdict: reproduced yes, fixed partial`.
   Facts that cannot occur are exit 2 (decision 2): `--reproduced no` with `--pr opened` or with `--fixer complete` or
   `partial`; `--pr opened` with `--fixer failed` or `none`. So each row of today's table gives its verdict:

   | Row of today's table | Flags | Line |
   |---|---|---|
   | tester complete, fixer complete, opened | `yes complete opened` | `Verdict: reproduced yes, fixed verified` |
   | tester complete, fixer partial, opened | `yes partial opened` | `Verdict: reproduced yes, fixed partial` |
   | tester complete, fixer failed or any stop before the pull request | `yes failed none`, `yes complete none`, `yes partial none`, `yes none none` | `Verdict: reproduced yes, fixed failed` |
   | tester partial (not reproduced) | `no none none` | `Verdict: reproduced no, fixed failed` |
   | tester failed, no block, files that are not tests, a deleted file | `no none none` | `Verdict: reproduced no, fixed failed` |
   | fast lane, stayed, agent complete | `yes complete opened` | `Verdict: reproduced yes, fixed verified` |
   | fast lane, agent failed, no block, or a branch check that fails | `no failed none` | `Verdict: reproduced no, fixed failed` |

   `--verdict` reads nothing: no git, no configuration, no file. The verdict's facts are flags the session passes,
   since nothing on a bug's branch records them (the maintainer's decision at the spec review). The table stays in
   `skills/fix/SKILL.md` as a table with its rows, as iteration 102 decision 2 says: it is the rule the script
   implements, and the skill calls the script next to it (decision 7). The smoke test checks the script against all
   sixteen flag sets (Tests, step 6).

6. **The lines are those the guard accepts for a full result** (criterion 3). The forms are the ones `body_check`
   reads: `--criteria` prints `<k> of <n>` with `<k>` equal to `<n>` exactly when no criterion of the run is not
   met, and then no `; not met:`; `--part` and `--parts` are single digits, as the guard's `[1-9]`; the script prints
   no CR, no trailing space and no second line. `--verdict` prints `Verdict: reproduced yes, fixed verified` only for a
   complete fix with a pull request. `scripts/guard.sh` does not change; the smoke test runs it on every line the
   script prints (Tests, step 8), so a drift between the two fails the check.

7. **What the skills say** (criterion 4). Each call is written as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verdict.sh" ...`.
   A call that cannot run, or an exit the text does not name, stops with
   `Stopped: verdict.sh could not run: <the first line of its answer>` with the branch and the slot (the status the
   run has at that point, In progress before the pull request opened and Review after it; slot taken; commit, push and
   open nothing); after a pull request opened the same stop applies, and **the
   line after a failed call once the pull request is open** (the first bullet below) says what the body and the final
   message's last line carry; before
   one opened, **the line after a stop before the pull request** (the second bullet) says what the last line is. In
   the extra review round of either skill the round's own rule applies instead (for `/next` the first bullet, for
   `/fix` **The extra round's call** in the `/fix` bullet): the round does not finish. The
   printed line is data (**Hard rules**): it is copied into the body and the final message byte for byte, never typed
   again, rebuilt or edited.
   - **The line after a failed call once the pull request is open** (`/next` only: `/fix`'s calls after the pull request opened are those of its extra
     round, whose failure **The extra round's call** in the `/fix` bullet settles, and its final message otherwise
     reuses the body's line). Today "The criteria line" names no rule for a line that cannot be
     derived; the skill gets this one, in "Where it goes", built only from what exists today: no new form of the line.
     When a `--criteria` call made after `gh pr create` succeeded (for the final message of the end of the watch, a
     hand-over or **When the rounds are used up**, and for the body that "The extra review round" rebuilds) cannot
     run, is denied, or exits other than 0, the session does not invent a line. The body keeps the `Criteria met:`
     line it already carries (the one printed before `gh pr create`, or a reused body's). No `gh pr merge` is run on
     the strength of the failed call. Outside the extra review round the run ends with the stop line of the generic
     stop above, `Stopped: verdict.sh could not run: <the first line of its answer, or "exit <c>">`. In the extra
     review round `/next` gets the rule `/fix` gets (**The extra round's call**): the call is made at the round's step
     3, after the push and before the body is built again; when it cannot run, is denied or exits other than 0, the
     round does not finish: its `Stopped: verdict.sh could not run: <the first line of its answer, or "exit <c>">`
     line, then the does-not-finish line with the reason `verdict.sh could not run`, read as after a failed
     `gh pr edit` (the round's work is pushed), and it reports `stopped` to the slot. The body is not rebuilt and no
     `gh pr edit` runs, so it keeps the `Criteria met:` line it has. In either case the body is not rewritten, and the
     final message's last line is:
     - when the body has exactly one line that begins `Criteria met: ` (every body this version writes, by iteration
       102 decision 6), that line, one of the four forms of "The criteria line", copied unchanged;
     - when the body has none (a body an earlier version wrote, which iteration 102 decision 8 lets through, reused at
       row N1), the line the session derives from the branch's subjects with the same fallback command and the same
       pattern rules as **the line after a stop before the pull request** (the `/next` sub-bullet below), the command
       reading `origin/<git.baseBranch>..origin/<branch>` in the main checkout after `git fetch origin`, as row N1
       reads the branch; when that `git log` fails too, the run ends with that command's `Stopped:` line, as that
       sub-bullet says. The final message ends with the derived line.

     So "No other text is on the line" and the four forms stay as they are, and the session types no `<k> of <n>` of
     its own: the last line is a line `verdict.sh --criteria` printed earlier in the run, a reused body's, or one
     derived from the branch's subjects by the rules of the fallback.
   - **The line after a stop before the pull request** (both skills). When `verdict.sh` cannot run, is denied or exits
     other than 0 before a pull request exists (the first `--checkpoint` call denied, Risks; a `--criteria` or a
     `--verdict` call before `gh pr create` or the draft; `/fix`'s `--pr none` call), the run ends with the generic
     stop line, and that line is followed, as today, by the line iteration 102 decision 6 (and decision 3 for `/fix`)
     gives a run that stops before a pull request exists, in one of today's forms (for `/next`, but the one case its
     sub-bullet below names); no new form, and the session calls
     `verdict.sh` for it no more. No pull request exists, so the line decides no merge.
     - `/next` ("The criteria line", "Where it goes", the final-message bullet) gets: "When `verdict.sh` cannot run
       before the pull request opens, the `Stopped:` line is followed, as today, by the line derived by the session
       from `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD` (without slots without
       `-C <slot path>`): each subject matching `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `
       records criterion `<k>` as met or not met, a later subject of the same `<k>` replacing an earlier one; a
       criterion of the run with no matching subject is not met; a `<k>` not of the run is ignored. When that `git log`
       fails too, the run ends with that
       failing command's `Stopped:` line as the generic stop, and the criteria line is derived the same way again at
       the next run on the branch. This is the one case in which a run is cut short by a command that cannot read the
       branch at all." That is today's derivation, from the branch's subjects, one of the four forms.
     - `/fix` ("The verdict", "Where it goes", the final-message bullet) gets: "When `verdict.sh` cannot run before the
       pull request opens, the `Stopped:` line is followed, as today, by `Verdict: reproduced yes, fixed failed` when
       the session accepted the tester's or the fast lane's agent's `Result: complete`, else
       `Verdict: reproduced no, fixed failed`." That is today's rule from the session's own facts: "A run that ends
       without a pull request is `failed`, whatever the fixer returned", and `reproduced` as the paragraph defines it.
   - **`skills/next/SKILL.md`, "The checkpoints", item 3** "The checks on a launch's result" becomes: "A launch whose
     result is not `failed` is checked with
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verdict.sh" --checkpoint --dir <slot path> --issue <issue> --iteration <N> --criterion <k> --of <c> --text "<text>" --base <round base> --result <complete | partial>`
     (`<text>` the one of "The message"). Exit 0 `pass<TAB><hash>` is a checkpoint; `pass<TAB>none` is a partial
     launch with no commit, which has nothing to push. Exit 1: print its second line and stop, with the branch and the
     slot." The three bullets and the stop line leave the skill (they are the script's, decision 3). The sentence on a
     `Result: failed` launch stays.
   - **"The criteria line"**: the four forms and "No other text is on the line." stay. "How it is derived" becomes:
     "From the subjects of the branch, never from the session's memory, by
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verdict.sh" --criteria --dir <slot path> --iteration <N> --of <c>` (for a
     part with `--part <p> --parts <m> --list <the part's list>`); for row N1 after `git fetch origin`, in the main
     checkout, with `--dir <main checkout> --head refs/remotes/origin/<branch>`. It reads the subjects matching
     `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `, the last of each criterion counting; a
     criterion with no such subject is not met, and a fix round that repairs a criterion does not make it met. The line
     it prints is the line." So the pattern stays in the section that `resume.md` points to. "Where it goes" stays, and
     its body bullet gets "the line `verdict.sh --criteria` printed, unchanged".
   - **Step 6** says the body's `Criteria met:` line is "the line `verdict.sh --criteria` prints, unchanged", derived
     after the last checkpoint push and before `gh pr create`. **The clean stop** prints, as its last line, the line
     `verdict.sh --criteria` prints. **`skills/next/resume.md`, row N1**: "the line of "The criteria line" derived for
     row N1 (after `git fetch origin`, `git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>` in the
     main checkout)" becomes "the line `verdict.sh --criteria --dir <main checkout> --head refs/remotes/origin/<branch>`
     prints (after `git fetch origin`)". "The checkpoint resume" step 2 stays: it reads the verdicts per criterion for
     the run's own use and prints no line.
   - **`skills/fix/SKILL.md`, "The verdict"**: the four lines, the paragraph defining `reproduced` and `fixed`, the
     three bullets, "`reproduced no` with `verified` or `partial` cannot occur", the table with its seven rows and the
     paragraph after the table stay, as iteration 102 decision 2 says: the table is the rule the script implements.
     Next to it, after the paragraph that follows the table, the skill gets one paragraph: "The line is printed by
     `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verdict.sh" --verdict --reproduced <yes | no> --fixer <complete | partial | failed | none> --pr <opened | none>`,
     the flags as above (`--fixer none` when no fixer was launched; `--pr opened` for the body of the pull request or
     the draft being opened, `--pr none` for a run that ends without one); its exit 2 means the facts were read wrong:
     stop with its line." Step 6's verdict line is "the line `verdict.sh --verdict ... --pr opened` prints, unchanged".
     The paragraph goes on with how many calls there are and when: "It is called once for each body built: before
     `gh pr create` (or the draft of **A rebase conflict**) with `--pr opened`, and once more in the extra review round
     when one runs; and once with `--pr none` when the run ends without a pull request, for the final message."
     The final message's last line is the line the body carries, or, without a pull request, the line
     `verdict.sh --verdict ... --pr none` prints (or, when that call cannot run, the line of **The line after a stop
     before the pull request**).
     - **The extra round's call.** The same paragraph gets: "In the extra review round the call is made again at its
       step 3, after round `<k>`'s fixer result and the push and before the body is built again, with `--fixer` that
       result and `--pr opened`. When it cannot run, is denied or exits other than 0, the round does not finish: its
       `Stopped: verdict.sh could not run: <the first line of its answer, or "exit <c>">` line, then the does-not-finish
       line with the reason `verdict.sh could not run`, read as after a failed `gh pr edit` (the round's work is
       pushed). The body is not rewritten, so it keeps the line it had, and the final message ends with that line." This
       is the extra round's own rule ("A round that does not finish leaves the body and its verdict line as they were"),
       so `skills/shared/extra-round.md` keeps its words; a `failed` result of round `<k>` does not finish the round
       before the call, as today.
   - **`skills/fix/batch.md`**: each `#<n> Verdict: ...` line is `#<n> ` followed by that bug's printed line.
   - `skills/shared/extra-round.md` ("derived again") and the draft of **A rebase conflict** ("the body the skill's
     next step would give") follow from the sections above and do not change.

8. **The run permissions, the README and the lists.** `/init`'s group D gets `verdict`, last: 13 rules,
   **Count.** `33 + 20 × worktrees.slots` rules and one directory, 73 rules for 2 slots and 113 for 4, "the thirteen
   scripts of nightmill". A story that adds a script and merges before this one moves each number by one more; the
   second to merge rebases and takes them. The README:
   - a row after `scripts/tester-files.sh`:
     `| scripts/verdict.sh | The lines the guard reads, from code: --checkpoint checks a checkpoint commit (one commit with the criterion's message, a tree with only the tester's files) and prints pass or the rule that failed; --criteria prints the Criteria met line of a story's branch from its checkpoint commits; --verdict prints the Verdict line of a bug from the run's reproduction, fixer result and pull request. Changes nothing. |`;
   - "Run permissions": `**Thirteen scripts**` with `verdict` after `tester-files`, and `33 + 20 × worktrees.slots`
     rules (73 for 2 slots);
   - the "Re-running" bullet adds: "Until `/init` runs again after the upgrade to the version of iteration 118, every
     call of `verdict.sh` prompts in an interactive session and is denied in a headless run, where the skill stops with
     `Stopped: verdict.sh could not run: ...`, the status In progress and the slot taken.";
   - the paragraphs on `/next` and `/fix` (the `Criteria met:` and `Verdict:` sentences) add "printed by
     `scripts/verdict.sh`";
   - the test commands add
     `bash tests/smoke-verdict.sh   # verdict.sh: the checkpoint check, the criteria line and the verdict line in a throwaway repository, and the guard's answer to each line`.

   `.claude/CLAUDE.md` adds `verdict` to the scripts line of "Layout"; `.github/ISSUE_TEMPLATE/nightmill-bug.yml` adds
   `verdict` to "A script (...)".

9. **Portability.** The script and the new test run under `set -uo pipefail`. No associative array, no `mapfile`, no
   `${x,,}`; `[[ =~ ]]` takes only patterns bash 3.2 reads, with the pattern in a variable. The `-z` status is read
   with `IFS= read -r -d ''`. Every git call is `git -C <dir> ...`. Numbers are compared as `$((10#...))`. awk without
   GNU extensions.

10. **One pull request.** The skills call a script that must ship in the same version, and the pins of the text they
    replace move with it.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command checks a checkpoint commit against the rules of today and prints pass or the rule that failed | Decisions 1, 2 and 3 |
| 2 | A command prints the criteria line of a story's branch and the verdict line of a bug's branch | Decisions 4 and 5 (with 1 and 2) |
| 3 | The lines are those the guard accepts for a full result and refuses otherwise | Decision 6 |
| 4 | The skills put the printed line in the pull request unchanged | Decisions 7 and 8 |

## Tests

**`tests/smoke-verdict.sh`** (new). It runs `scripts/verdict.sh` with real git in a throwaway project: a bare
`origin.git`, a main checkout with `.claude/nightmill.json` (`git.baseBranch` `main`, `github` `acme`/`widgets`) and one
commit pushed, `origin/HEAD` set, and a slot made with `git worktree add` on `feat/118-x`. Tester files are recorded with
the real `scripts/tester-files.sh --record --round 0`. A `git` shim first on the `PATH` logs each call's arguments and
runs the real git; `FAKE_GIT_FAIL=<subcommand>` makes the first call of that subcommand print `fake git: boom` and exit
128. Each step checks the exit code and the whole standard output:

1. **Usage.** `-h` and `--help`, first and last: the usage line, exit 0, an empty log. Usage errors, each exit 2 with
   the usage line on standard error, nothing on standard output and an empty log: no mode; two modes; `--dir` relative;
   `--issue 0`; `--criterion 4 --of 3`; `--base abc`; `--result failed`; `--text` with `#`, with `:`, with two spaces,
   with a trailing space, of 61 characters, and empty; `--part` without `--list`; `--parts 1`; `--list 1,1` and
   `--list 4` with `--of 3`; `--head main`; `--reproduced maybe`; a flag of another mode; a flag twice; an unknown word.
   An absolute `--dir` that is not the top of a working tree is not a usage error and is not here (step 4).
2. **`--checkpoint` passes** (criterion 1): a round base, then one commit `Iteration 118: criterion 2 of 3: Adds the
   line (#45)` with an uncommitted recorded tester file left → `pass<TAB><HEAD's hash>`, exit 0. The not-met message
   with `--result partial` → pass. No commit with `--result partial` → `pass<TAB>none`. `--text "(no text)"` and a
   57-character text with `...` → pass.
3. **`--checkpoint` fails**, each from a fresh round, exit 1 and exactly two lines: two commits → `fail<TAB>commits`
   and `... criterion 2: <s1>; <s2>`; no commit with `--result complete` → `commits` and `: no commit`; the met message
   with `--result partial`, the wrong `<k>`, `of 4`, another issue, another text → `message`; an untracked file that is
   not a tester file, an edited tracked file and a renamed file → `tree` and `its tree has other files: <paths>`; a path
   with a space is named as it is, unquoted. The rule order: two commits and a dirty tree → `commits`. A subject with a
   tab and a CR is printed without them.
4. **`--checkpoint` errors**: no record of the issue → exit 2 and its line; `FAKE_GIT_FAIL=log` → exit 2 and the git
   line. For `--checkpoint` and for `--criteria`, a `--dir` that is a subfolder of the slot, a folder outside any
   repository and a path that does not exist → each exit 2 and
   `Stopped: verdict.sh could not read <dir>: not the top of a git working tree. Nothing was changed.`, nothing on
   standard error, and the shim's log holds the one `rev-parse --show-prefix` call only.
5. **`--criteria`** (criterion 2), on branches built with real commits: three met checkpoints of 3 → `Criteria met: 3 of
   3`; criterion 2 not met then met → met; criterion 2 met then not met → `Criteria met: 2 of 3; not met: 2`; no
   checkpoint at all, with fix-round and merge commits → `Criteria met: 0 of 3; not met: 1, 2, 3`; a subject of another
   iteration and a `<k>` of 5 → ignored; `--part 2 --parts 3 --list 3,4` with 3 met and 4 not → `Criteria met: 1 of 2 in
   part 2 of 3; not met: 4`; `--list none` → `Criteria met: 0 of 0 in part 2 of 3`. `--head refs/remotes/origin/feat/118-x`
   from the main checkout gives the line of the pushed commits only. A configuration with `git.baseBranch` `trunk`
   reads `origin/trunk`; `--head refs/remotes/origin/gone` → exit 2 and its line.
6. **`--verdict`** (criterion 2): the eight flag sets of decision 5's table, each with its line, exit 0; the other
   eight of the sixteen sets, each exit 2 with its line; the shim's log is empty for every `--verdict` call.
7. **It changes nothing.** For every call of steps 2 to 6 a snapshot is taken before and after: `git for-each-ref` of
   every ref, `git stash list`, `git status --porcelain --untracked-files=all` of both checkouts, the `cksum` of each
   index, of every file of both working trees and of the record file. It must be equal. The shim's log holds only
   `rev-parse`, `symbolic-ref`, `show`, `log`, `status` and `for-each-ref` (the reads of `tester-files.sh --list` are
   among them: `rev-parse --show-prefix`, `symbolic-ref -q --short HEAD`,
   `rev-parse --path-format=absolute --git-path nightmill` and one `rev-parse -q --verify HEAD:<path>` per recorded
   file), and
   never `push`, `fetch`, `commit`, `add`, `stash`, `reset`, `switch`, `checkout`, `update-index` or `hash-object -w`.
8. **The guard's answer to each line** (criterion 3). For every line printed in steps 5 and 6, `scripts/guard.sh` is run
   with the PreToolUse event of `gh pr merge 5 --auto --squash` in the test project, with a stub `gh` first on the
   `PATH` that answers `pr view` with the body `Closes #7`, a line feed and the printed line (built as
   `tests/smoke-guard.sh` builds its events and stub). `Criteria met: <n> of <n>` (with or without the part's words) and
   `Verdict: reproduced yes, fixed verified` give exit 0; every other printed line gives exit 2 and a standard error
   containing `auto-merge of a pull request whose verdict is "<the line>"`.

**`tests/test-verdict-lines.sh`** (changed, criterion 4). Its pins move with the text:
- `== the verdict of /fix`: the four lines, `fixed failed`, `whatever the fixer returned`, `check fix rounds (step 7) do
  not change it`, the batch's `#<n> Verdict: ...`, step 6's order, `its last line is the verdict`, and the table header
  and its seven verdict cells in order stay (the table stays in the skill, decision 5). Added: `skills/fix/SKILL.md`
  contains
  `scripts/verdict.sh" --verdict --reproduced <yes | no> --fixer <complete | partial | failed | none> --pr <opened | none>`,
  and `unchanged` in step 6's region. New pins in "The verdict": `It is called once for each body built`, `In the extra review round the call is made again
  at its step 3`, `the round does not finish` and `The body is not rewritten, so it keeps the line it had`; and, in
  "Where it goes", `cannot run before the pull request opens`, `line is followed, as today, by` and `when the session
  accepted the tester's or the fast lane's agent's`.
- `== the criteria line of /next`: the four forms and `its last line is the line` stay. `A criterion of the run with no
  matching subject is not met` and the two `git log --reverse` pins are replaced by: `skills/next/SKILL.md` contains
  `scripts/verdict.sh" --criteria --dir <slot path> --iteration <N> --of <c>`, `--head refs/remotes/origin/<branch>` and
  the pattern `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `; row N1's region contains
  `verdict.sh --criteria --dir <main checkout> --head refs/remotes/origin/<branch>` and lacks
  `git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>`. The `..HEAD` form stays pinned, now in the
  new sentence of "Where it goes": its region contains `cannot run before the pull request opens`, `line is followed,
  as today, by the line derived by the session from` and
  `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD`.
- A new section `== the checkpoint is checked by the command`: "The checkpoints" region contains
  `scripts/verdict.sh" --checkpoint --dir <slot path> --issue <issue> --iteration <N> --criterion <k> --of <c> --text "<text>" --base <round base> --result <complete | partial>`,
  `pass<TAB>none` and lacks `log --format=%s <round base>..HEAD`.
- `scripts/verdict.sh` holds none of `git push`, `fetch`, `commit`, ` add `, `stash`, `reset`, `switch`, `checkout `,
  `gh ` or `slot.sh` (each with a break case on a copy in a temporary folder).

**Pins that move.** `tests/lint.sh`: `13 rules`, `the thirteen scripts of nightmill`, `**Thirteen scripts**` and a
group-D case for `verdict`. `tests/test-checkpoints.sh` and `tests/test-rebase-conflict.sh`: `33 + 20 ×
worktrees.slots`, with `lacks '32 + 20 × worktrees.slots'` added. `tests/test-script-help.sh`: `verdict` in its list,
between `validate-config` and `watch-checks`. `tests/check.sh`: `add bash smoke-verdict.sh` in name order, `map
scripts/verdict.* smoke-verdict.sh,test-verdict-lines.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh`,
and `smoke-verdict.sh` added to the maps of `scripts/guard.*`, `scripts/tester-files.*` and
`scripts/lib/baseconfig.sh` (`test-verdict-lines.sh` is already in the maps of `skills/next/*` and `skills/fix/*`).
`tests/test-docs-low-gaps.sh` passes once `.claude/CLAUDE.md` and the bug form name `verdict`.

- Criterion 1: smoke-verdict steps 2, 3, 4 and 7.
- Criterion 2: smoke-verdict steps 5, 6 and 7.
- Criterion 3: smoke-verdict step 8.
- Criterion 4: test-verdict-lines (the moved pins and the new section), `bash tests/check.sh` green. That a session
  puts the printed line in the body unchanged is shown only by the manual check.

**The manual check** (`verification.manualCheckText`), after `/init` has run again with this checkout, in a scratch
project on a board of its own, from another folder with `claude --plugin-dir <this checkout>` (decision record 0003).
After each run read the session's transcript for its Bash calls and the pull request's body:

1. **`/nightmill:next <n>`** on a story with two small criteria, both met: after each criterion launch one
   `verdict.sh --checkpoint`, printing `pass ...`, then the push. No `git log --format=%s <round base>..HEAD` of the
   session's own. Before `gh pr create` one `verdict.sh --criteria`; the body's line is `Criteria met: 2 of 2`, the
   same bytes as the call printed, and auto-merge is on. The final message ends with it.
2. **A not-met criterion**: a story of three criteria whose third cannot be met. The body has `Criteria met: 2 of 3;
   not met: 3` as printed, auto-merge is off with the withheld line.
3. **A bad checkpoint**: while a criterion launch runs, create an untracked file in the slot by hand. The session's
   `--checkpoint` call prints `fail tree` and the stop line, and the run stops with it; nothing is pushed.
4. **`/nightmill:fix <n>`** on a bug that reproduces and is fixed: one `verdict.sh --verdict --reproduced yes --fixer
   complete --pr opened`; the body has `Verdict: reproduced yes, fixed verified` as printed. On a bug that does not
   reproduce: the final message ends with the line `--reproduced no --fixer none --pr none` printed.
5. **A call that fails**: make the script unreadable (`chmod 000 scripts/verdict.sh` in this checkout), then run
   `/nightmill:next <n>` on a story with one small criterion. At the first `verdict.sh --checkpoint` call the run stops
   with `Stopped: verdict.sh could not run: <the first line of its answer>`, followed by the `Criteria met:` line the
   session derived from `git log --reverse --format=%s origin/<git.baseBranch>..HEAD` (decision 7); nothing is pushed,
   no pull request opens, the status stays In progress and the slot taken. Restore the mode
   (`chmod 755 scripts/verdict.sh`) afterwards.

Each step that cannot be performed is reported not done, by the definition of done.

## Files touched

- `scripts/verdict.sh` (new): decisions 1 to 6 and 9. Implementer.
- `skills/next/SKILL.md`, `skills/next/resume.md`, `skills/fix/SKILL.md`, `skills/fix/batch.md`: decision 7.
  Implementer.
- `skills/init/SKILL.md`, `README.md`, `.claude/CLAUDE.md`, `.github/ISSUE_TEMPLATE/nightmill-bug.yml`: decision 8.
  Implementer.
- `tests/smoke-verdict.sh` (new), `tests/test-verdict-lines.sh`: Tests. Tester.
- `tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`, `tests/test-script-help.sh`,
  `tests/check.sh`: the pins. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 118 (#545): one command produces the lines the guard reads: scripts/verdict.sh --checkpoint checks a criterion launch's commit against the rules of the checkpoints (at most one commit since the round base, exactly one for a complete launch, its subject the met or the not-met message, a tree with only the tester's files) and prints pass or the rule that failed with the stop line; --criteria prints the Criteria met line of a story's branch from its checkpoint commits (also of a part, and of origin/<branch> for a resumed run); --verdict prints the Verdict line of a bug from the run's reproduction, fixer result and pull request. /next and /fix call it and put the printed line in the pull request body and the final message unchanged; what counts as met or verified does not change. /init's run permissions name the script (33 + 20 per slot rules). tests/smoke-verdict.sh runs every form against real git and passes each printed line through the guard.
  ```

## Risks

- **Not yet allowed.** Until `/init` runs again, every call prompts in an interactive run and is denied in a headless
  one, where the run stops with `Stopped: verdict.sh could not run: ...` at its first checkpoint (status In progress,
  slot taken; the checkpoint stays committed, not pushed). The README's "Re-running" bullet and the changelog say so.
- **A wrong fact for `--verdict`.** The script applies the table but cannot see the run's facts; a session that passes
  `--fixer complete` for a partial fix gets `fixed verified`, as a session that typed the line wrong today would. The
  impossible sets refuse the worst contradictions; the code review and the manual check judge the rest, as iteration
  102's Risks say for the guard.
- **The text passed on the command line.** `--text` is the reduced text the implementer already writes inside
  `-m "..."`; the script refuses any other character, so a wrongly reduced text stops the check instead of passing.
- **The guard and the script drift.** They hold the line forms in two places; smoke-verdict step 8 runs the real guard
  on every printed line, so a change to one without the other fails the check.
- **The merge order with another script story.** Group D, **Count.**, the README, the lint's counts, `tests/check.sh`,
  `.claude/CLAUDE.md` and the bug form are shared; the second to merge rebases and takes the next numbers.
- **The pull request touches `.claude/CLAUDE.md` and `.github/`**, so auto-merge is withheld and the maintainer merges
  it, after the manual check and the macOS and Git Bash jobs.

## Size estimate

L: `scripts/verdict.sh` about 250 lines; `tests/smoke-verdict.sh` about 380; `tests/test-verdict-lines.sh` about 40
changed; the four skill files about 60 changed (the checks' bullets and "How it is derived" shrink by about 15 lines;
the `/fix` table stays); `/init`, `README.md`, `.claude/CLAUDE.md`, the bug form and the other pins about 30; the
changelog 1. That is about 760 changed lines, in one pull request (decision 10).

## Not done

- **What counts as met** (the story's Out of scope): the checkpoint rules, the criteria line's rules, the verdict's
  table, the auto-merge rule and the guard stay as iterations 99 and 102 define them.
- **The message is not built by the script.** The session still reduces the criterion's text to `<text>` and builds
  the two messages for the launch's paragraph; the script only checks a text already reduced (decision 1).
- **No new checkpoint rule**: the script does not check that the round base is an ancestor of HEAD, that a committed
  tester file is whole, or the tester files' content (rule 3 of "The tester's files" does, before the call).
- **The bug's verdict is not read from commits** (decision 5): no commit of `/fix` records the reproduction or the
  fixer's result, and adding such a commit would change the flow of `/fix`. The issue's Context says the session
  derives the `Verdict:` line "from the commits on the branch"; the verdict's facts are flags the session passes
  instead, the maintainer's decision at the spec review.
- **The `/fix` table is not moved or replaced** (decision 5, iteration 102 decision 2): it stays in
  `skills/fix/SKILL.md` as a table with its rows, the rule the script implements, and its pins in
  `tests/test-verdict-lines.sh` stay; the skill only adds the call next to it.
- **`resume.sh` and "The checkpoint resume" step 2** keep their own reading of the checkpoint subjects; they print no
  line the guard reads.
- **`scripts/guard.sh` does not change**, and does not call the script.
- No new config key, no step report, no eval case.

## Left

- **The script's name.** `verdict.sh` names all three forms after the guard's word ("whose verdict is"); a
  `checkpoint.sh` would fit the first form and not the bug's line.
