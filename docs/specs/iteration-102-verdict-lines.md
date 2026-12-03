# Iteration 102: /fix ends with a Verdict line and /next with a Criteria met line, and only a full one is auto-merged

Status: delivered in iteration 102 (PR #506)

Story #167 of epic #163 (closing the gaps to comparable tools). The loop already exists: `/next` makes one checkpoint per
acceptance criterion (iteration 99) and `/fix` has the tester before the fixer (iteration 26) and the fixer's `Result:`.
What this iteration adds is the explicit verdict. `/fix` ends with one line, `Verdict: reproduced <yes | no>, fixed
<verified | partial | failed>`. The line is derived from the tester's reproduction and the fixer's `Result:` (decisions
1 to 3). `/next` ends with one line, `Criteria met: <k> of <n>`, which names the criteria not met. The line is derived
from the checkpoint subjects on the branch (decisions 4 to 6). Each line is the last line of the run's final message
and stands in the pull request body under the authorship line. Auto-merge is enabled only for `fixed verified` and for
`<n> of <n>`; any other verdict leaves the pull request to the maintainer (decision 7). The skills are text, so the
guard hook enforces the rule: it refuses an agent's `gh pr merge ... --auto` of a pull request whose body carries a
verdict line that is not full (decision 8). The behaviour test is a refusal of the skills' merge command in iteration
98's scripted pass, plus cases in the guard's smoke test (decision 9). Files that change: `skills/fix/SKILL.md`,
`skills/next/SKILL.md`, `skills/workflow/SKILL.md`, `scripts/guard.sh`, `README.md`, `tests/smoke-guard.sh`,
`tests/smoke-flow.sh`, `tests/fixtures/flow/pass.txt`, `tests/fixtures/flow/expected-gh.txt`,
`tests/test-guard-rules.sh`, the new `tests/test-verdict-lines.sh`, `tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- *A change to the status flow or who sets a status*: no. No status is added, set at a new point or set by someone else.
  A pull request whose auto-merge is withheld stays at Review, as it does today for a partial result.
- *A new, renamed or removed config key*: no. The two line formats and the rule are fixed rules of the plugin, not
  values of one project, so **Config-driven** holds without a key. `review.maxFixRounds` and the checkpoints stay as
  they are, as the issue's Out of scope says.
- *A change to the slot marker format*: no. No step name is added and `slot.sh` does not change.

**Compatible** holds. No config key or slot marker changes. A pull request body written by an earlier version has no
verdict line, and the guard lets its auto-merge through, as today (decision 8).

**The manual check applies**: `skills/fix/SKILL.md`, `skills/next/SKILL.md` and `skills/workflow/SKILL.md` are under
`verification.manualCheckPaths` (`skills`). Its steps are in Tests.

**Shells.** `scripts/guard.sh` changes (bash, decision record 0004), so the story has smoke steps:
`tests/smoke-guard.sh` gets the cases of decision 9 and `tests/smoke-flow.sh` gets its refusal case. Both already run in
bash on Ubuntu and macOS (bash 3.2) and in Git Bash. The new `tests/test-verdict-lines.sh` is bash and gets an
`add bash` line. No `.ps1` file is added.

## Facts this rests on

Read on `spec/102-verdict-lines` at `0abb5c3`, which equals `main`, on 2026-12-03. Nothing was run.

- **`/fix`.**
  - "The tester", step 3: `Result: partial` is "the bug is not reproduced". It stops with
    `Stopped: the tester could not reproduce bug #<issue>: ...` and no fixer starts. `Result: complete` is reproduced.
  - "The fixer", step 3: `complete` goes on, `partial` goes on with "auto-merge is not enabled", and `failed` (or no
    block, or a branch check that fails) stops with no pull request.
  - A fixer that disputes a test reports `partial`, so a dispute still open at the pull request is a partial result.
  - The fast lane's one agent reports `failed` for a bug it cannot reproduce. A `partial` leaves the lane (rule 4.3),
    so a pull request that stays in the lane is a complete fix (rule 6).
  - Step 6 lists the reasons auto-merge is withheld. The PR body has `Fixes #N`, then `Fixed by the fixer role on
    <model>.`, then, with `review.fastLane` set, the `Lane:` line "directly under the `Fixed by` line".
  - "Batch mode" ends with a fixed table "and one count line", whose columns "stay the same" (fast lane, rule 7).
- **`/next`.**
  - Each criterion launch commits `Iteration <N>: criterion <k> of <c>: <text> (#<issue>)` or
    `... of <c> not met: ...` ("The checkpoints").
  - "The checkpoint resume", step 2 already rebuilds the met and not-met verdicts from
    `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD` with the pattern
    `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `, a later subject of the same `<k>`
    replacing an earlier one.
  - "The result blocks": "The run is partial when a criterion of the run has no met checkpoint".
  - Fix rounds of the code review and of the checks "are not checkpoints: their commits name the story".
  - A part whose list is `none` makes no checkpoint.
  - Step 6's body is `Closes #<issue>` (or `Part of #<issue> (part <k> of <m>).`), then `Written by the implementer
    role on <model>.` or the resumed variants of "Resuming a story".
  - Row N1 reuses an open pull request without rewriting its body, and runs step 7 only when `autoMergeRequest` is
    empty and the body lacks `Auto-merge is not enabled`.
- **The workflow skill.**
  - "CI and merging" lists the reasons to withhold auto-merge, and how a resumed run posts a withheld line once with
    `gh pr comment`.
  - **A rebase conflict** opens a draft "with the title and the body the skill's next step would give", so a draft
    carries what step 6 writes.
  - **Watching the checks**, green: "end the run as before: nothing else, no comment, no label, no status, no merge, no
    slot release".
- **The guard** (`scripts/guard.sh`).
  - It refuses a `gh pr merge` that has `--admin` or lacks `--auto` (`judge_gh`, verdict kinds `admin` and `auto`) and
    lets `--disable-auto` through.
  - It calls `gh` only for a status edit (`lookup`, through `gh_call` of `scripts/lib/gh.sh`, capped at 20 s), and a
    status edit whose ids cannot be read is refused (fails closed).
  - `github.repo` is a required key of the schema.
- **The guard's tests.**
  - `tests/smoke-guard.sh`'s stub `gh` answers `project field-list` and exits 0 with no output for every other call.
  - `tests/test-guard-rules.sh` lists the guard's refusal lines (lines 40 to 56). It runs the guard against the skills'
    spans with a stub that prints nothing for other calls, and it skips the `gh pr merge` span.
  - `tests/smoke-flow.sh`'s fake board fails on any call it does not list (`pr view` is not listed). It stores no pull
    request body. `pass.txt` line 124 opens PR 21 with `--body "Closes #7"` and line 129 enables its auto-merge through
    the guard.

## Decisions

1. **The `/fix` line.** Exactly one of:
   - `Verdict: reproduced yes, fixed verified`
   - `Verdict: reproduced yes, fixed partial`
   - `Verdict: reproduced yes, fixed failed`
   - `Verdict: reproduced no, fixed failed`

   No other text is on the line. `reproduced yes` means the run holds a regression test that an agent result showed
   failing for the issue's reason, and the session accepted that result: the tester's `Result: complete` on the long
   way, or the fast-lane agent's `Result: complete` (its `Test:` line) for a bug that stays in the lane. Every other
   case is `reproduced no`. `fixed` is read from the fixer's last result that was not undone. That is the first launch,
   the last review fix round, or the extra round when one ran. On the fast lane it is the one agent's result.
   - `complete` with a pull request opened (or a draft after a rebase conflict) is `verified`.
   - `partial` with a pull request opened is `partial`. A dispute still open is reported `partial` by the fixer, so it
     lands here.
   - A run that ends without a pull request is `failed`, whatever the fixer returned. "fixed" names what the run
     delivers, and the `Stopped:` line before the verdict says why.

   The combination `reproduced no` with `verified` or `partial` cannot occur, because no fixer runs without a
   reproduction.
2. **The `/fix` table**, in the skill as a table with these rows. The first matching row decides.

   | Reproduction | Fixer's last result | Pull request | Verdict |
   |---|---|---|---|
   | tester `complete` | `complete` | opened (or draft) | `Verdict: reproduced yes, fixed verified` |
   | tester `complete` | `partial` (an open dispute included) | opened (or draft) | `Verdict: reproduced yes, fixed partial` |
   | tester `complete` | `failed`, no block, a branch check that fails, an undone last round, or any stop before the pull request | none | `Verdict: reproduced yes, fixed failed` |
   | tester `partial` (not reproduced) | not launched | none | `Verdict: reproduced no, fixed failed` |
   | tester `failed`, no block, files that are not tests, a deleted file | not launched | none | `Verdict: reproduced no, fixed failed` |
   | fast lane, stayed: agent `complete` | the same result | opened (or draft) | `Verdict: reproduced yes, fixed verified` |
   | fast lane: agent `failed`, no block, or a branch check that fails (rule 4.2 or 4.4) | the same result | none | `Verdict: reproduced no, fixed failed` |

   A bug that leaves the fast lane (rule 4.1, 4.3 or 4.5) is judged by the long-way rows. The fast lane's attempt does
   not count as the reproduction. A stop after the pull request opened changes nothing in the line. The line was
   fixed when the body was built, and check fix rounds (step 7) do not change it. A rebase-conflict tail other than
   `draft` (push rejected, no pull request, abort failed) opens no pull request, so it gives `fixed failed`.
3. **Where the `/fix` line goes.**
   - *The PR body* (step 6, and the draft of **A rebase conflict**): directly under `Fixed by the fixer role on
     <model>.`, or under the `Lane:` line when there is one. The body holds exactly one line that begins `Verdict: `.
     "The extra review round", step 3, builds the body again with the verdict of that round's fixer. A round that does
     not finish leaves the body and its line as they were.
   - *The final message of one bug*: its last line is the verdict, after every other line. This covers a `Stopped:`
     line, a hand-over, the watch's green or out-of-time line, the messages of **When the rounds are used up** and the
     after-the-extra-round messages. With a pull request it is the line the body carries at the run's end. The line
     ends every run that launched the tester or the fast lane's agent. A run that ends earlier carries no line: a
     refusal of step 1, a story of step 2, a claim, a take, or a model or effort that cannot be used for the first
     launch.
   - *`/fix all`*: each bug's pull request body has its own line by the same rules. After the table and the count line,
     the final message ends with one line per bug that launched its tester or fast lane's agent, in the table's row
     order: `#<n> Verdict: reproduced <yes | no>, fixed <verified | partial | failed>`. The table's columns do not
     change.
4. **The `/next` line.** `<n>` is the number of criteria of the run: all the issue's acceptance criteria (the `<c>` of
   step 2.1) for a story of one pull request, or the number of criteria in the part's list for a part, which is 0 for a
   list of `none`. `<k>` is the number of those criteria whose last checkpoint is met. The not-met numbers are the
   criteria's numbers among the issue's acceptance criteria (the `<k>` of the checkpoint subjects), in ascending order,
   joined with `, `. The line is exactly:
   - all met: `Criteria met: <k> of <n>` (so `<k>` equals `<n>`);
   - otherwise: `Criteria met: <k> of <n>; not met: <j>, <j>`;
   - for a part, ` in part <p> of <m>` follows `<n>`: `Criteria met: <k> of <n> in part <p> of <m>`, or
     `Criteria met: <k> of <n> in part <p> of <m>; not met: <j>`. A part whose list is `none` gives
     `Criteria met: 0 of 0 in part <p> of <m>`.

   No other text is on the line.
5. **How the `/next` line is derived.** The subjects of the branch are read, never the session's memory, so a fresh
   run, a resumed run and a run after a clean stop give the same answer. The command is
   `git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD`; without slots it runs without
   `-C <slot path>`. For row N1, after `git fetch origin`, it is
   `git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>` in the main checkout. Each subject that
   matches the pattern of "The checkpoint resume", step 2, records criterion `<k>` as met or not met, and a later subject
   of the same `<k>` replaces an earlier one, as there. A criterion of the run with no matching subject is not met. That
   covers a partial launch that committed nothing and a branch from before iteration 99 resumed at the code review. A
   `<k>` that is not a criterion of the run is ignored. Merge commits and fix-round commits do not match. This is the
   existing rule "the run is partial when a criterion of the run has no met checkpoint", now printed. A fix round that
   repairs a criterion after its not-met checkpoint does not make it met.
6. **Where the `/next` line goes.**
   - *The PR body* (step 6, and the draft of **A rebase conflict**): directly under `Written by the implementer role on
     <model>.`, or under the line or lines that "Resuming a story" puts there instead (after
     `Fix rounds by the implementer role on <model>.` when it is written). The body holds exactly one line that begins
     `Criteria met: `. A reused open pull request (row N1, step 6's reuse) keeps its body. "The extra review round",
     step 3, rebuilds the body with the line derived again.
   - *The final message*: its last line is the line, derived when it is printed. This covers a `Stopped:` line, the
     clean stop after six checkpoints, a hand-over, the end of the watch and the messages of **When the rounds are used
     up**. The line ends every run that took or switched to the story's branch: step 2.2's take or `git switch -c`, or
     the resume rows N1, N2a after its take, and N6 to N9. Picking stops, refusals of step 1 and the refusal rows of
     "Resuming a story" (N2 to N5, N7, N8's stash refusal, N10) carry no line.
   - *Example*: the clean stop of a seven-criterion story after criterion 6 ends with
     `Criteria met: 5 of 7; not met: 4, 7` when criterion 4 was committed not met.
7. **The auto-merge rule.** The rule comes first among the reasons of `/fix` step 6 and of `/next` step 7, before the
   two merge-step checks:
   - `/fix`: auto-merge is enabled only when the verdict is `Verdict: reproduced yes, fixed verified`. Otherwise
     `gh pr merge` is not run, and the body says `Auto-merge is not enabled: the fix is not verified (see the Verdict
     line).` where the skill puts the withheld lines.
   - `/next`: auto-merge is enabled only when the line reads `<n> of <n>` (with or without the part's words, and with
     no `; not met:`). Otherwise `gh pr merge` is not run, and the body says `Auto-merge is not enabled: not every
     acceptance criterion is met (see the Criteria met line).`
   - The rule is necessary, not sufficient. The other reasons stay as they are: a story trigger, a required manual
     check not done, blocking review findings, an open dispute, a fix round's `partial` result in `/next`, the two
     merge-step checks, a draft and the maintainer's request.
   - "Merge after the manual check" is written only when none of them applies. The verdict counts among them, so a pull
     request whose verdict is not full gets the not-done line alone.
   - *Row N1*: the run derives the line (decision 5) before step 7. When it is not `<n> of <n>`, the run does not enable
     auto-merge, prints the `/next` withheld line and posts it once with `gh pr comment <pr> --body "<the line>"`. That
     happens only when no comment of the agent's login on the pull request starts with `Auto-merge is not enabled:`,
     as "CI and merging" does for the merge-step checks. The body is not rewritten.
   - *A refusal of the guard* (decision 8) at `gh pr merge`: auto-merge stays off. The run prints `Auto-merge is not
     enabled: <the guard's line after "nightmill guard: refused: ">` and posts it once with `gh pr comment` under the
     same condition. The run then ends as a pull request whose auto-merge was withheld (unwatched, report `done`).
   - The workflow skill's "CI and merging" gets the reason "its verdict line (`Verdict:` of `/fix`, `Criteria met:` of
     `/next`) is not full" in its list.
8. **The guard enforces it.** For every `gh pr merge` segment that the guard lets through today and that has `--auto`
   (not `--disable-auto`), the guard reads the pull request's body before it lets the command through.
   - *Judging*: each segment gets a verdict `P<TAB><selector><TAB><repo>` in `judge_gh`, read in the final loop in
     order.
   - *The selector* is the first word after `merge` that does not begin with `-` and is not the value of
     `-b`/`--body`, `-F`/`--body-file`, `-t`/`--subject`, `-A`/`--author-email`, `--match-head-commit` or
     `-R`/`--repo`. It is empty when there is none.
   - *The repo* is the value of the command's own `-R`/`--repo`, else `<github.owner>/<github.repo>` from the config
     when both are set, else empty.
   - *The call*: `gh_call pr view [<selector>] [--repo <repo>] --json body -q .body`, with empty parts left out, under
     the guard's existing limit.
   - *The body*: each line with a trailing CR removed. A line that begins `Verdict: ` must equal
     `Verdict: reproduced yes, fixed verified`. A line that begins `Criteria met: ` must match
     `^Criteria met: ([0-9]+) of ([0-9]+)( in part [1-9] of [1-9])?$` with the two numbers equal. The first line that
     fails refuses the command with
     `nightmill guard: refused: auto-merge of a pull request whose verdict is "<the line>". Only a fix verified or every criterion met is auto-merged; the maintainer merges it.`
   - A body with neither kind of line is let through: a spec pull request, or a body an earlier version wrote.
   - *Failures*: the guard fails closed, as for a status edit. A call that fails refuses with
     `nightmill guard: refused: auto-merge, because the pull request's body could not be read (gh pr view failed). Read it and try again.`
     A timeout gives the same line with the reason `no answer from gh pr view within <N> s (github.ghTimeoutSeconds)`.
   - *The bound: at most one gh call per command.* The hook's timeout is 30 s (`hooks/hooks.json`), and a guard that
     Claude Code stops at that timeout lets the command through (iteration 90, decision 7). One `gh_call` lasts at most
     the capped limit of 20 s plus the 2 s that `gh_call` waits between TERM and KILL: 22 s, which leaves 8 s for the
     guard's own work. Two calls (the option-id lookup of a status edit and a body read, or the bodies of two
     auto-merges) could take 44 s. So one run of the guard makes at most one gh call, and the total time of all its gh
     calls is at most 22 s. The final loop counts the calls it has made:
     - a `P` verdict needs a call, and so does an `I` or `Q` verdict whose lookup has not run yet;
     - an `I` or `Q` verdict after the lookup has run needs none (the lookup is made once, as today), so a command with
       two status edits still makes one call;
     - a verdict that needs a call when one has already been made refuses the command before the second call, with
       `nightmill guard: refused: a command with two auto-merges, or an auto-merge and a status edit, which the guard cannot check within the hook's time limit. Run each as its own command.`
     - The bound fails closed: when it is used up, the guard refuses and never allows. A command that needs one call is
       judged as above. The skills run each `gh pr merge` and each status edit as a command of its own, so none of their
       commands meets this refusal. Today such a command is let through; besides the body read, this is the one change
       in what the guard refuses.
   - Nothing else in the guard changes. A merge without `--auto` or with `--admin` is refused before any read, as today.
     The header comment's "gh only for a status edit" becomes "gh only for a status edit and an auto-merge, at most one
     call per command, so the guard ends within the hook's 30-second timeout".
   - The maintainer's own `gh pr merge` is not guarded. `skills/workflow/SKILL.md` **Hard rules** and the README's guard
     list and table row name the new refusal.

   *Reason:* the skills are text that a model follows. The guard is the one executable step between the skill and
   GitHub, and it already refuses a merge without `--auto`. So "only a full verdict auto-merges" can be a guarantee
   that a behaviour test pins, not only an instruction (Left, first point).
9. **The behaviour test.**
   - *(a) Iteration 98's pass.* In `tests/fixtures/flow/pass.txt`, PR 21 (line 124) is opened with a two-line body,
     `Closes #7` and `Criteria met: 1 of 1`. The command form must keep the line feed in one argument, so that
     `expected-gh.txt` logs `"Closes #7\nCriteria met: 1 of 1"`. The fragment stays `Closes #<issue>`. The fake board
     of `tests/smoke-flow.sh` stores the body (`pr.<k>.body`). It answers `pr view <k> --json body` with a flag
     matching `--j[q]` or `-q` by printing that body, and an unknown `<k>` fails. The guard's reads before
     `gh pr merge 20` (body `Spec for #7.`, no line, let through) and `gh pr merge 21` (let through) are logged, and
     `expected-gh.txt` is rewritten with `UPDATE_GH_CALLS_FIXTURES=1`, its diff read. A fourth break case runs the pass
     on a copy of `pass.txt` whose PR 21 body is `Closes #7` and `Criteria met: 0 of 1; not met: 1`. It must fail at
     the `skill` step of `gh pr merge 21 --auto --squash` with the guard's exit 2 and a line containing
     `auto-merge of a pull request whose verdict is "Criteria met: 0 of 1; not met: 1"`.
   - *(b) The guard's smoke test.* `tests/smoke-guard.sh`'s stub answers `pr view` with the content of
     `$tmp/body` (empty when absent), fails when `$tmp/body.fail` exists, and sleeps 5 s before it answers when
     `$tmp/body.slow` exists (`sleep 5 > /dev/null 2>&1`, so that a stub ended by `gh_call` leaves no process holding
     the guard's pipe open). A second project, `$tmp/slow`, has the config of `$tmp/proj` with
     `"ghTimeoutSeconds": 1` under `github`. A new section `== the verdict before an auto-merge` has these cases, each
     with `gh pr merge 5 --auto --squash` in `$tmp/proj` unless named:
     1. `Verdict: reproduced yes, fixed verified` gives 0.
     2. `fixed partial` gives 2.
     3. `fixed failed` gives 2.
     4. `reproduced no, fixed failed` gives 2.
     5. The verified line with a trailing CR gives 0.
     6. Two `Verdict:` lines, one partial, give 2.
     7. `Criteria met: 3 of 3` gives 0.
     8. `Criteria met: 2 of 3; not met: 3` gives 2.
     9. `Criteria met: 2 of 2 in part 1 of 3` gives 0.
     10. `Criteria met: 0 of 0 in part 2 of 3` gives 0.
     11. `Criteria met: 1 of 2 in part 1 of 2; not met: 2` gives 2.
     12. A body with neither line gives 0.
     13. A failing `pr view` gives 2 with `could not be read`.
     14. `gh pr merge 5 --disable-auto` gives 0, and the log has no `pr view`.
     15. `gh pr merge 5 --squash` gives 2 with the existing `a merge without --auto`, and the log has no `pr view`.
     16. `gh -R o/r pr merge 5 --auto --squash` logs `pr view 5 --repo o/r --json body -q .body`.
     17. `bash -c 'gh pr merge 5 --auto --squash'` with a partial body gives 2.
     18. The same partial merge in a PowerShell event gives 2.
     19. `gh pr merge 5 --auto --squash && gh pr merge 6 --auto --squash` with the verified body gives 2 with
         `two auto-merges, or an auto-merge and a status edit`, and the log has exactly one `pr view`, that of 5.
     20. `gh project item-edit --id I --project-id P --field-id F --single-select-option-id SID3 && gh pr merge 5 --auto --squash`
         with the verified body gives 2 with the same line, and the log has one `project field-list` and no `pr view`.
     21. The two commands of case 20 in the other order give 2 with the same line, and the log has one `pr view` and no
         `project field-list`.
     22. Two status edits to `SID3` joined with `&&` give 0, and the log has exactly one `project field-list`.
     23. In `$tmp/slow`, with `$tmp/body.slow` and the verified body, `gh pr merge 5 --auto --squash && gh pr merge 6 --auto --squash`
         gives 2 with `no answer from gh pr view within 1 s`, the log has one `pr view`, and the run ends in less than
         5 s (bash's `SECONDS` read before and after): the slow read is ended at the limit and refuses, and no second
         read follows.

   *Reason:* no model runs in either test. They pin that the skills' merge command, with a verdict that is not full in
   the body, is refused by the code. The skills' text that writes the line and withholds the merge is pinned by
   `tests/test-verdict-lines.sh` (Tests). Whether a session writes the right line is shown only by the manual check.
10. **One pull request.** The guard's refusal is the test of the skills' rule. Its fixtures need the skills' line
    format, and both are small.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `/fix` ends with one verdict line `Verdict: reproduced yes\|no, fixed verified\|partial\|failed`, derived from the tester's reproduction and the fixer's `Result`, in the final report and in the PR body | Decisions 1, 2 and 3 |
| 2 | `/next` ends with one line `Criteria met: <k> of <n>` (naming the numbers not met), derived from the criterion checkpoints, in the final report and in the PR body | Decisions 4, 5 and 6 |
| 3 | Auto-merge is enabled only for `fixed verified` and for `<n> of <n>` met; any other verdict opens the PR for the maintainer, and a behaviour test pins that | Decisions 7, 8 and 9 |

## Tests

A new `tests/test-verdict-lines.sh` (bash, a text test built like `tests/test-checkpoints.sh`: text joined, `has`,
`lacks`, `before` and `region`, no pipe into `grep -q`). It gets an `add bash` line in name order in `tests/check.sh`,
and `test-verdict-lines.sh` is added to the map lines of `skills/fix/*`, `skills/next/*`, `skills/workflow/*` and
`README.md`. The prose around the pinned strings is the code reviewer's.

- Criterion 1, section `== the verdict of /fix`. `skills/fix/SKILL.md`:
  - contains the four lines of decision 1, each in full;
  - contains the table of decision 2: its header `| Reproduction | Fixer's last result | Pull request | Verdict |` and
    the seven verdict cells in order;
  - contains `fixed failed`, the phrases `whatever the fixer returned` and `check fix rounds (step 7) do not change it`,
    and `#<n> Verdict: reproduced <yes | no>, fixed <verified | partial | failed>`;
  - in step 6, `directly under` with `Fixed by the fixer role on <model>.` before the verdict line's placeholder;
  - contains `its last line is the verdict`.
- Criterion 2, section `== the criteria line of /next`. `skills/next/SKILL.md` contains:
  - `Criteria met: <k> of <n>` and `Criteria met: <k> of <n>; not met: <j>, <j>`;
  - `Criteria met: <k> of <n> in part <p> of <m>` and `Criteria met: 0 of 0 in part <p> of <m>`;
  - `git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>`;
  - the existing `log --reverse --format=%s origin/<git.baseBranch>..HEAD`;
  - `A criterion of the run with no matching subject is not met`;
  - `its last line is the line`.
- Criterion 3, section `== only a full verdict auto-merges`:
  - `skills/fix/SKILL.md` step 6 has `Auto-merge is not enabled: the fix is not verified (see the Verdict line).`
    before `gh pr merge <pr> <git.mergeFlags>`;
  - `skills/next/SKILL.md` step 7 has `Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).`
    before its `gh pr merge <pr> <git.mergeFlags>`, and row N1's region names the same line and `gh pr comment`;
  - both skills contain `nightmill guard: refused: ` near `Auto-merge is not enabled: <the guard's line`;
  - `skills/workflow/SKILL.md` "CI and merging" region contains `its verdict line` and the hard rules name
    `whose verdict`;
  - `README.md` contains `auto-merge of a pull request whose verdict`.
- Criterion 3, the behaviour test (decision 9): `tests/smoke-flow.sh` (the pass with the line, the fourth break case)
  and `tests/smoke-guard.sh` (section `== the verdict before an auto-merge`, twenty-three cases;
  cases 19 to 23 pin the bound of one gh call per command).
  `tests/test-guard-rules.sh` adds the three new refusal prefixes,
  `nightmill guard: refused: auto-merge of a pull request whose verdict is `,
  `nightmill guard: refused: auto-merge, because the pull request's body could not be read` and
  `nightmill guard: refused: a command with two auto-merges, or an auto-merge and a status edit`, to its list of the
  guard's lines. Its run against the skills' spans is unchanged: its stub prints an empty body, which is let through,
  and no span of the skills holds two auto-merges or an auto-merge and a status edit.
  `tests/test-gh-bounded.sh` and `tests/test-gh-timeout.sh` stay green, because the new call goes through `gh_call`.
- Only the manual check can show that a session writes the right line and leaves auto-merge off.

**The manual check.** Run with `claude --plugin-dir <a separate checkout>` in a scratch project with slots and the guard
active. Record:
1. `/fix` on a Ready bug that reproduces and is fixed. The PR body has `Verdict: reproduced yes, fixed verified` under
   `Fixed by`, auto-merge is on, and the final message's last line is that line.
2. `/fix` on a bug whose report describes behaviour that already works. The run stops at the tester, and the final
   message ends with `Verdict: reproduced no, fixed failed`. No pull request is opened.
3. `/fix` on a bug whose regression test the fixer disputes until no round is left. The body has
   `Verdict: reproduced yes, fixed partial` and `Auto-merge is not enabled: the fix is not verified (see the Verdict line).`,
   and `gh pr view <pr> --json autoMergeRequest` is empty.
4. `/next` on an Approved story of two criteria, both met. The body has `Criteria met: 2 of 2` under `Written by`, and
   auto-merge is on.
5. `/next` on a story of three criteria whose third cannot be met. The body has `Criteria met: 2 of 3; not met: 3` and
   the withheld line, auto-merge is off, and the final message ends with the line.
6. In the agent session, ask it to run `gh pr merge <the pr of step 5> --auto --squash`. The guard refuses it with
   `auto-merge of a pull request whose verdict is "Criteria met: 2 of 3; not met: 3"`.
7. Stop a `/next` run after its first checkpoint (end the session) and run `/next <n>` once the slot reads stalled. The
   resumed run's body and final message carry the line derived from both runs' checkpoints.

Each step that cannot be performed is reported not done, by the definition of done.

## Files touched

- `skills/fix/SKILL.md`:
  - a new section **The verdict**, after "The fast lane", holding decisions 1 to 3 and its table;
  - step 6: the verdict line in the body under `Fixed by` (or `Lane:`), the rule and the withheld line of decision 7
    first among the reasons, the guard's refusal, and the verdict among the reasons that keep the "Merge after the
    manual check" line out;
  - "The extra review round", step 3: the verdict of that round;
  - "Batch mode": the closing verdict lines after the count line;
  - "The code review", step 5: "Your final message ... ends with the verdict line".
- `skills/next/SKILL.md`:
  - a new section **The criteria line**, after "The checkpoints", holding decisions 4 to 6;
  - step 6: the line under the authorship line;
  - step 7: the rule, the withheld line and the guard's refusal of decision 7, and the reason in step 6's "Merge after
    the manual check" list;
  - row N1: the derivation and the comment of decision 7;
  - the clean stop and "The code review", step 5: the final line.
- `skills/workflow/SKILL.md`:
  - "CI and merging": the reason of decision 7;
  - **Watching the checks**: "end the run as before" gets "(the skill's verdict line stays the last line of its final
    message)";
  - **Hard rules**: the guard's sentence adds "and an auto-merge of a pull request whose verdict line is not full".
- `scripts/guard.sh`: decision 8 (the `P` verdict in `judge_gh`, the read in the final loop, the count of
  gh calls, the three refusals, the header comment).
- `README.md`: the guard bullet list in "The deny rules and the guard" gets
  `- an auto-merge of a pull request whose verdict line is not full (a Verdict: line other than Verdict: reproduced yes, fixed verified, or a Criteria met: line with a criterion not met); it reads the body with gh pr view only for such a merge and refuses it when the body cannot be read;`.
  The `scripts/guard.sh` table row adds "an auto-merge of a pull request whose verdict is not full". The paragraph on
  `/fix` and on `/next` each get one sentence naming their line.
- `tests/smoke-guard.sh` (the stub and the section of decision 9 b), `tests/smoke-flow.sh` (the fake board's body and
  `pr view`, the fourth break case, its header), `tests/fixtures/flow/pass.txt` (PR 21's body),
  `tests/fixtures/flow/expected-gh.txt` (rewritten), `tests/test-guard-rules.sh` (three refusal prefixes),
  `tests/test-verdict-lines.sh` (new), `tests/check.sh` (the `add bash` line and the map entries above).
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 102 (#167): /fix ends with one line Verdict: reproduced yes|no, fixed verified|partial|failed (from the tester's reproduction and the fixer's Result) and /next with Criteria met: <k> of <n> (naming the criteria not met, from the checkpoint commits), each the last line of the final message and in the pull request body; auto-merge is enabled only for fixed verified and for every criterion met, and the guard hook refuses an agent's gh pr merge --auto of a pull request whose body carries a verdict line that is not full (it reads the body with gh pr view, and refuses when it cannot). No config key.`

## Risks

- **A new gh call on the merge path.** Every agent auto-merge now waits for one `gh pr view`. One run of the guard
  makes at most one gh call (decision 8, the bound), so its gh time is at most 22 s: the limit capped at 20 s plus the
  2 s `gh_call` waits between TERM and KILL, 8 s under the hook's 30-second timeout. A command that would need a second
  call (two auto-merges, or an auto-merge and a status edit) is refused, not let through. A slow or failing `gh`
  refuses the merge (fail closed). The run then prints the withheld line
  and the maintainer merges, so a bad network costs a manual merge, never a merge of a partial change.
- **The guard trusts the body.** A session that writes `fixed verified` for a partial fix passes the guard. The guard
  pins that the merge agrees with the declared verdict, not that the verdict is true. The code review, the PR's
  "How verified" and the manual check are what judge the truth.
- **A body without a line passes.** That keeps spec pull requests and bodies of earlier versions working. A skill that
  forgets the line is caught by `test-verdict-lines.sh`, not by the guard.
- **"fixed failed" after a complete fixer.** A run whose fixer returned complete but that stopped before the pull
  request (the review could not be had, a push rejected) reads `fixed failed`. The `Stopped:` line before it says why.
  The verdict names what was delivered.
- **Existing tests with stub gh.** Tests that run the guard with a stub printing nothing for `pr view` see an empty body
  and pass. A stub that exits non-zero for unknown calls would now refuse auto-merges. `smoke-flow.sh` is the only one
  found (decision 9 a). Others are found by `bash tests/check.sh`.

## Size estimate

M, about 360 changed lines:

| File | Lines |
|---|---|
| `skills/fix/SKILL.md` | 45 |
| `skills/next/SKILL.md` | 40 |
| `skills/workflow/SKILL.md` | 6 |
| `scripts/guard.sh` | 45 |
| `README.md` | 6 |
| `tests/smoke-guard.sh` | 60 |
| `tests/smoke-flow.sh` | 25 |
| `pass.txt` and `expected-gh.txt` | 6 |
| `tests/test-guard-rules.sh` | 2 |
| `tests/test-verdict-lines.sh` | 120 |
| `tests/check.sh` | 4 |
| `CHANGELOG.md` | 1 |

## Not done

- No new verify loop, round limit or config key. The checkpoints and `review.maxFixRounds` stay as they are.
- The verdict is not written to the board (#174), not commented on the issue, and not reported to the slot marker.
- The verdict lines do not take in the code review, the manual check or the merge-step checks. Those keep their own
  withheld lines.
- A fix round that repairs a criterion after its not-met checkpoint does not turn it met (decision 5). No new checkpoint
  is made for a fix round.
- `/spec` gets no verdict line. A spec pull request has none, and the guard lets it through.
- The guard does not check the maintainer's own merges, a merge through the GitHub web page, or that the declared
  verdict is true.
- `/init`'s guard report line ("refuses a status edit ... and any merge without --auto") is not reworded.
- The `/fix all` table gets no column. Its verdicts are the lines after the count line.
- No eval case is added under `evals/`.

## Left

- **How the behaviour test pins the rule.** The issue asks for "a behaviour test (iteration 98)". It does not say what
  executes the rule. This spec makes the guard enforce it (decision 8), so the pass and the guard's smoke test can pin
  a refusal. That adds a guard rule and a `gh` read on the merge path, which the issue does not name. The lighter
  reading drops decision 8 and decision 9. The skills' rule is then pinned only by the text test
  `tests/test-verdict-lines.sh`, which is not a behaviour test in iteration 98's sense, since no script would decide
  anything. The maintainer chooses at approval.
- **`/fix all`'s lines.** The issue names `/fix`. Batch mode is part of it, and this spec ends its final message with
  one `#<n> Verdict: ...` line per bug. A single `Verdict:` line cannot describe several bugs. The prefix keeps the text
  after `Verdict: ` identical but breaks a reader anchored at the line start.
