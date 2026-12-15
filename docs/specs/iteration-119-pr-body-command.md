# Iteration 119: one command, scripts/pr-body.sh, builds the pull request body of /next and /fix from a results file

Status: delivered in iteration 119 (PR #611)

Story #546 of epic #533 (reducing the tokens spent), after #540 to #545 (iterations 113 to 118). Today the session of
`/next` and of `/fix` writes the pull request body by hand from the rules of step 6. Those rules cover the closing line,
the author line, the criteria or verdict line, "How verified" with the tester's lines and the lines derived from
them, `## Review` with the models, the rounds and the findings, `## Disputed tests` and the withheld-auto-merge lines.
It writes them again in the extra review round. A new script, `scripts/pr-body.sh`, keeps a results file
for the run: the session adds the facts with `--add` as the run goes, each fact once, at the step that has it
(decisions 2 and 3). It builds the body from that file in one `--build` call per body (decisions 4 to 9). The command
takes the `Criteria met:` and `Verdict:` lines from `scripts/verdict.sh`, never deriving them itself (decision 6). It
writes `Closes #<n>`, `Part of #<n> (part <k> of <m>).` or `Fixes #<n>` by the rules of the closing keyword and scans a
part that is not the last (decision 8). It names a missing result and then writes no body (decision 10). What a body
says does not change; only who writes it changes. The story comes in two pull requests (decision 14): first the
command and its tests, then the skills. Files that change: `scripts/pr-body.sh` (new), `scripts/lib/prbody.awk` (new),
`tests/smoke-pr-body.sh` (new), `tests/fixtures/pr-body/` (new), `tests/test-pr-body-calls.sh` (new),
`skills/next/SKILL.md`, `skills/next/parts.md`, `skills/next/resume.md`, `skills/fix/SKILL.md`, `skills/fix/batch.md`,
`skills/fix/fast-lane.md`, `skills/shared/tester.md`, `skills/shared/code-review.md`, `skills/shared/extra-round.md`,
`skills/shared/testers-files.md`,
`skills/workflow/ci.md`, `skills/init/SKILL.md`, `tests/lint.sh`, `tests/test-checkpoints.sh`,
`tests/test-rebase-conflict.sh`, `tests/test-script-help.sh`, `tests/test-verdict-lines.sh`, `tests/check.sh`,
`README.md`, `.claude/CLAUDE.md`, `.github/ISSUE_TEMPLATE/nightmill-bug.yml` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. The script sets no status and runs no `gh`; Review is
  still set by the skills after the pull request opens. Decision record 0005 holds unchanged (decision 8). No decision
  record changes or is needed.
- **No config key** is added, renamed or removed. The script reads five existing keys from the base branch's
  configuration, `git.baseBranch`, `git.mergeFlags`, `review.maxFixRounds`, `verification.checkBudgetSeconds` and
  `verification.stepBudgetSeconds`, as `verdict.sh` reads `git.baseBranch` (decision 5).
- **The slot marker** is not touched. The results file lives in the checkout's own git folder, next to the record of
  `tester-files.sh`: not in `<root>/.slots/`, not in the marker, not in the working tree (decision 2). The script never
  runs `slot.sh`.

**Invariants.** **Generic** holds: the script, the fixtures and the tests name no project; the test project is
`acme`/`widgets`. **Fixed flow** holds (above). **Bash only** holds: the script and the tests are bash, the
computation is POSIX awk (decision 13), and no PowerShell file is added. **Config-driven** holds: the five values come
from the configuration, every other value from the results file or git. **Compatible** holds: no marker or key
changes. The body has today's lines, so the guard and `resume.sh` read a body of this version as one of the previous
version. A run of the previous version resumed by this one starts its results file at the resume (decision 11).

**The manual check applies to pull request 2.** It changes `skills/next`, `skills/fix`, `skills/shared`,
`skills/workflow` and `skills/init` (`verification.manualCheckPaths` holds `skills`). Pull request 1 changes
`skills/init` only by the count of its run permissions, so the manual check applies to it too: its step is step 1
of the manual check below. No file under `agents/` or `hooks/` changes. What to watch: one `pr-body.sh --start` after
the take, `--add` calls with quoted here-documents at the steps of decision 3, and one `--build` before `gh pr create`
(and one more in an extra round, and one at step 8 for a story only partly done). The body is the file the build printed, passed with `--body-file`, never typed again.
The steps are at the end of Tests.

**Shells and smoke steps.** `scripts/pr-body.sh` gets its smoke steps in the new `tests/smoke-pr-body.sh` (the bench
rule). They run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS and in Git Bash
on Windows weekly and on a release pull request. The change can break bash 3.2 or Git Bash: here-documents read from
standard input, CRLF from git and in the input, `mktemp` and `mv` in the git folder, awk on the BSD tools. So the macOS
and Git Bash jobs are run by hand before each of the two merges (`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit bf6b96c (main, after iteration 118 was delivered); every finding still holds.

- **The body of `/next`** (`skills/next/SKILL.md`, step 6). `Closes #<issue>`, or for a part that is not the last
  `Part of #<issue> (part <k> of <m>).` (`skills/next/parts.md`). Directly under it
  `Written by the implementer role on <model>.`, or the resumed run's lines (`skills/next/resume.md`). Then the
  criteria line printed by `verdict.sh --criteria`, "How verified", `## Review` (`skills/shared/code-review.md` step
  5, `skills/workflow/findings.md` "The pull request"), `## Disputed tests` when a dispute is open, and the
  `Auto-merge is not enabled: ...` lines "where it says why auto-merge was withheld" (step 7; `ci.md`: "the pull
  request body at creation"). "How verified" begins with
  `Tests written first by the tester role on <model>, failing before the code:` and the tester's `Criteria` lines. It
  goes on with the derived lines (`; tested by the implementer: ...`, `- not failing as expected: ...`,
  `- not committed: criterion not met: ...`, `- revised by the tester after a dispute in fix round <k>: ...`,
  `- tester's answer to the code review in fix round <k>: ...`). Then comes "the rest (the implementer's tests, the
  check, the manual check)", with no fixed form, then `- New check step ...`, `Manual check: not done: ...` and
  `Merge after the manual check: ...`.
- **The body of `/fix`** (`skills/fix/SKILL.md`, step 6, "The verdict", `skills/fix/fast-lane.md` rules 6 and 7):
  `Fixes #<issue>`, `Fixed by the fixer role on <model>.`, the `Lane:` line when `review.fastLane` is set, the verdict
  line, the sections Cause, Fix and How verified. How verified begins
  `Reproduced first by the tester role on <model>, failing before the fix:`, then the Criteria line, the Failing lines
  and the diff of the tester files, or the 60-line line. The fast lane has its own opening and no `## Review` or
  `## Disputed tests`. The long way has `## Review` and, when a dispute is open, `## Disputed tests`.
- **The draft of a rebase conflict** (`skills/workflow/ci.md`, "A rebase conflict", steps 4 and 5): the body the
  skill's step 6 would give, with
  `Auto-merge is not enabled: rebasing <branch> on origin/<git.baseBranch> conflicts in <files>; the rebase was aborted, so this draft is not rebased and nothing was resolved.`
  as its first line; a part that is not the last is scanned first.
- **The closing keyword.** Only the last part of a story in several pull requests (or a story of one) says
  `Closes #<issue>`. Every earlier part has no closing keyword next to the issue number in its title, body or commits.
  `parts.sh --scan --issue <n> --pr <file>|- --commits <checkout> <range>` checks it (iteration 82 decision 4: exit 0,
  1 with one `parts: closing keyword in <where>: "<text>"` line per hit, 2). A bug says `Fixes #<issue>`. A spec pull
  request says `Spec for #<issue>.`, not `Closes`.
- **The guard** (`scripts/guard.sh`, `body_check`) reads only the lines beginning `Verdict: ` and `Criteria met: `
  before an agent's auto-merge. `resume.sh` and row N1 look for the substring `Auto-merge is not enabled` in a body.
- **`verdict.sh`** (iteration 118) prints the two lines: `--criteria --dir <dir> --iteration <N> --of <c> [--part <p>
  --parts <m> --list <...>]` and `--verdict --reproduced <yes|no> --fixer <complete|partial|failed|none> --pr
  <opened|none>`. Today the skills call it before `gh pr create` and copy its line into the body unchanged.
- **The record of the tester's files** (iteration 117) is `<git-path>/nightmill/tester-files-<n>.tsv`, `<git-path>`
  printed by `git -C <dir> rev-parse --path-format=absolute --git-path nightmill`; `tester-files.sh --list` reads it.
- **Bodies written today drift from the rules.** For example the body of PR #607 has a `## What changed` section, the
  review's raw block after `## Review` and a How verified that does not begin with the tester's opening. No rule asks for
  any of that. `.github/pull_request_template.md` is this repository's form for a pull request a person opens; no skill
  reads it.
- **The run permissions**: group D of `/init` has 13 rules (`slot` to `verdict`), **Count.** is
  `33 + 20 × worktrees.slots` (73 for 2 slots, 113 for 4), "the thirteen scripts of nightmill"; the README has
  `**Thirteen scripts**`. Pinned by `tests/lint.sh`, `tests/test-checkpoints.sh` and `tests/test-rebase-conflict.sh`;
  `tests/test-script-help.sh` lists every script; `tests/test-docs-low-gaps.sh` checks the `.claude/CLAUDE.md` layout
  and the bug form's "A script (...)" list.
- **Pins on the text this story moves**: `tests/test-verdict-lines.sh` pins, in `/fix` step 6, `Fixed by the fixer role
  on <model>.` before `Verdict: reproduced`, and in "The verdict" `It is called once for each body built`.
  `tests/test-manual-check-line.sh` and `tests/test-next-status-line.sh` pin `Merge after the manual check: gh pr merge
  <branch> <git.mergeFlags>` and the withheld lines. `tests/test-fast-lane.sh` pins the lane lines.
  `tests/test-extra-round.sh` and `tests/test-decision-dialogs.sh` pin `- Extra rounds used: 1 of 1, accepted by the
  maintainer` and the extra round's steps. No test pins the How verified openings, the derived lines or the
  `## Disputed tests` block.

## Decisions

1. **The script and its forms.** `scripts/pr-body.sh`, bash, mode 100755. It sources `scripts/lib/json.sh` and
   `scripts/lib/baseconfig.sh`, runs its computation in `scripts/lib/prbody.awk`, and calls `verdict.sh`,
   `tester-files.sh --list` and `parts.sh --scan` as `bash "$here/<name>.sh"`. Four forms:

   ```
   pr-body.sh --start --dir <dir> --issue <n> --skill next --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>]
   pr-body.sh --start --dir <dir> --issue <n> --skill fix
   pr-body.sh --add --dir <dir> --issue <n>            # the entries on standard input, decision 3
   pr-body.sh --build --dir <dir> --issue <n>
   pr-body.sh -h | --help
   ```

   - The usage line is
     `usage: pr-body.sh --start --dir <dir> --issue <n> --skill next|fix [--iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>]] | --add --dir <dir> --issue <n> | --build --dir <dir> --issue <n>`.
     `-h` or `--help` in any position prints it on standard output and exits 0, before anything runs.
   - Values as in `verdict.sh` (iteration 118 decision 1): `--dir` an absolute path, the top of a git working tree (the
     slot, or without slots the session's checkout), checked first when a mode runs, else the `could not read` stop
     of decision 12. `--issue` `^[1-9][0-9]{0,8}$`, `--iteration` `^[1-9][0-9]{0,5}$`, `--of` `^[1-9][0-9]{0,3}$`,
     `--part` `^[1-9]$`, `--parts` `^[2-9]$` and at least `--part`, `--list` `none` or numbers from 1 to `--of`,
     comma-separated, each at most once. `--skill next` needs `--iteration` and `--of`; `--part`, `--parts` and
     `--list` come all three or none; `--skill fix` takes none of these five.
   - Exactly one mode, every flag at most once, only the flags of its mode. A flag without its value, an unknown word
     or a value that breaks its form is a usage error: the usage line on standard error, nothing on standard output,
     exit 2, nothing runs.

2. **The results file.** One file per issue and checkout, `<git-path>/nightmill/pr-results-<n>.txt`, `<git-path>` as
   iteration 117 decision 2 finds it, the folder made when missing. The body is written next to it,
   `<git-path>/nightmill/pr-body-<n>.md`. Both live in the checkout's own git folder. So the working tree stays as the
   checkpoint check of `verdict.sh` needs it (only tester files uncommitted), and a resumed session finds the file.
   Line 1, written by `--start`, separated by tabs:
   `nightmill pr results 1<TAB><n><TAB><skill><TAB><branch><TAB><N | -><TAB><c | -><TAB><p | -><TAB><m | -><TAB><list | ->`,
   `<branch>` what `git -C <dir> symbolic-ref -q --short HEAD` prints (exit 2 when it prints nothing: not on a branch).
   Every later line is one entry, `<key> <value>`, in the order added. `--start` replaces the file of the issue in that
   checkout with line 1 alone and removes a body file of the issue. Every write goes to a file made with `mktemp` in the
   same folder, then `mv` over the old one, so a reader never sees half a file. A file whose line 1 is not of that form, or
   whose `<n>` or `<branch>` is not the checkout's, is no results file (exit 4, decision 12): the file of part 1 of a
   split story is not one of part 2.

3. **The entries, and one writer each** (criterion 1, criterion 5). `--add` reads standard input. The skills always
   pass it as a quoted here-document, `<<'NIGHTMILL_RESULTS_EOF'`, so nothing in a value is expanded by the shell. Every
   line is `<key> <value>`: the key, one space, the value to the end of the line. A trailing CR is removed and every
   other control character but a tab is removed from the value. Empty lines are skipped. An entry cannot equal the
   terminator, because it begins with a key and a space. **once** keys keep the last entry (a later launch replaces an
   earlier one: "the last launch counts"); **many** keys keep every entry in order. Each key has one writer, the step
   named here, and the skills write it nowhere else. A line whose key is not in the table, or whose value breaks its
   form, makes the whole call add nothing: exit 2 and
   `Stopped: pr-body.sh: line <i> of the entries is not "<key> <value>" of a known key: "<the line, cut to 80 characters>". Nothing was added.`

   | Key | Skill | Count | Value | Writer (step) |
   |---|---|---|---|---|
   | `title` | next | once | the pull request's title, for a part that is not the last | step 6, before the build |
   | `model-tester` | both | once | the `model` of the tester's Agent call | the tester's result, read ("The tester") |
   | `model-implementer` | next | once | the `model` of the implementer's Agent call | the first implementer result of the run |
   | `model-fixer` | fix | once | the `model` of the fixer's (or fast lane agent's) Agent call | the first fixer result |
   | `model-reviewer` | both | once | the `model` of the code reviewer's Agent call | the first review read |
   | `tester-criteria` | both | many | one `Criteria` line of the tester, verbatim | the tester's result, read |
   | `tester-failing` | both | many | one `Failing` line of the tester, verbatim | the tester's result, read |
   | `implementer-criterion` | next | many, last per `<k>` | `<k> <the Criteria line of the launch for criterion k>` | each implementer result ("The checkpoints", after the checks) |
   | `implementer-test` | next | many, last per `<k>` | `<k> <the test of the implementer's Criteria line>`, only for a criterion the tester marked `not tested` | the same |
   | `implementer-tests` | next | once | the `Tests` line of the last launch | the same |
   | `check` | both | once | the `Check` line of the producer's last result | each producer result |
   | `new-check-step` | next | many | `<name> <duration>`, from the last launch's `New check steps` line | the last launch's result |
   | `cause`, `fix` | fix | once each | the fixer's `Cause` and `Fix` lines | each fixer result |
   | `reproduced` | fix | once | `yes` or `no`, as "The verdict" defines it | the tester's (or fast lane agent's) result, read |
   | `fixer-result` | fix | once | `complete`, `partial` or `failed`, the last result not undone | each fixer result |
   | `lane` | fix | once | the whole `Lane:` line of step 6 | "The fast lane", rule 7, when the lane is decided or left |
   | `fast-test` | fix | once | the fast lane agent's `Test` line | the fast lane agent's result |
   | `fast-test-file` | fix | many | a path of `<test files>` of the fast lane | the same |
   | `round` | both | many | `<k>`: fix round `<k>` began | the first launch of round `<k>` (a dispute, a test finding, a fix round, an undone round's relaunch, the extra round) |
   | `sent` | both | many | `<k> - blocking <file>:<line> <text>`, a blocking line sent back in round `<k>` | the launch of round `<k>` |
   | `review` | both | many | `<k> <one line of the reviewer's block>`, every line from `Review:` on, `<k>` the fix round before it (0 for the first review) | each review read ("The code review", step 4) |
   | `answer` | both | many | `<k> <one Answers line of the tester to a test finding>` | the test-finding launch of round `<k>` |
   | `revised` | both | many | `<k> <test name> (<file>): <what changed>`, a test revised after a dispute, only for a path whose hash changed | the dispute exchange (rule 5 of "The tester's files") |
   | `unmet` | next | many | `<path> <n>`, an `unmet:` path of criterion `<n>` that has no met checkpoint at the end | step 5's set-aside |
   | `dispute` | both | many | `<file>: <test name>: <the producer's reason>; tester: <stands: <why> \| not asked: no fix round left>` | step 5 (`/next`), step 6's set-aside (`/fix`) |
   | `dispute-set-aside` | both | once | `<paths, comma-separated> (stash "<message>")` | the same |
   | `dispute-committed` | both | once | `<paths, comma-separated>` | the same |
   | `resumed` | next | once | `review`, or `<k'>` for "The checkpoint resume" at criterion `<k'>` | the resume row, right after `--start` |
   | `resumed-test` | next | many | a path of "Tests on the branch" | the same |
   | `resumed-stash` | next | many | the message of an `Unmet tests for #<issue>: <title>` stash entry | the same |
   | `manual` | both | once | `done <the steps, one sentence>`, `not-needed <why>` or `not-done <why it could not be performed, one sentence>` | step 4 (`/next`), step 5 (`/fix`) |
   | `maintainer-asked` | both | once | `yes`: the maintainer asked to review it (counted as step 6 says) | step 6, before the build |
   | `withheld` | both | many | a line beginning `Auto-merge is not enabled: ` that decision 9 does not derive (the two merge-step checks, a story trigger) | step 6, before the build |
   | `draft` | both | once | the first line of the draft of **A rebase conflict** | `ci.md` step 5, before the build |
   | `note` | next | once | `The rest is filed as #<new issue> (<its title>), a new story under the same epic.`: what step 8 says in the pull request when the story ends up only partly done | `/next` step 8, after the new story is filed and linked (decision 11: the body is rebuilt) |

   Forms checked by `--add`: `<k>` `^(0|[1-9][0-9]{0,2})$` (`round` and `sent` from 1); `implementer-criterion` and
   `implementer-test` start with `^[1-9][0-9]{0,3} `; `reproduced` `^(yes|no)$`; `fixer-result`
   `^(complete|partial|failed)$`; `resumed` `review` or `^[1-9][0-9]{0,3}$`; `manual` starts with `done `, `not-needed `
   or `not-done `; `sent` and the finding lines of `review` match `- (blocking|advisory) [^ ]+:([0-9]+|-) .+`;
   `withheld` starts with `Auto-merge is not enabled: `; `draft` starts with `Auto-merge is not enabled: rebasing `;
   `lane` is one of the forms of `/fix` step 6 ("The lane line"); `maintainer-asked` is `yes`; `note` matches
   `^The rest is filed as #[1-9][0-9]{0,8} \(.+\), a new story under the same epic\.$`; every other value is
   any text of at least one character. `--add` prints nothing on success.

4. **The body of `/next`** (criterion 2). Blocks are separated by one empty line; the file ends with one line feed and
   holds no CR and no trailing space. In order, each block only when it has a line:
   1. the `draft` line;
   2. `Closes #<issue>`, or with `<p>` below `<m>` (from line 1) `Part of #<issue> (part <p> of <m>).` (decision 8);
   3. the author line: `Written by the implementer role on <model-implementer>.`; with `resumed <k'>`
      `Written by the implementer role on <model-implementer>, criteria before <k'> in an earlier run that stopped at a checkpoint.`;
      with `resumed review`
      `Written by the implementer role in an earlier run that did not finish; resumed by /next at the code review.`,
      followed on the next line by `Fix rounds by the implementer role on <model-implementer>.` when `model-implementer`
      is there;
   4. the criteria line (decision 6);
   5. the `note` line (only in a body rebuilt at step 8, decision 11);
   6. `## How verified`, then:
      - the opening. Fresh: `Tests written first by the tester role on <model-tester>, failing before the code:`, then
        `- <tester-criteria>` per line, a line whose text after `-> ` begins `not tested` getting
        `; tested by the implementer: <implementer-test of its <k>>`. Resumed:
        `Resumed by /next at the code review; the earlier run's tester result is not known. Tests on the branch:` (with
        `resumed <k'>`, `at criterion <k'> of <c>` in place of `at the code review`), then `- <path>` per
        `resumed-test`. A part whose list is `none` has no opening (no tester runs; today's rules name none);
      - `- not failing as expected: <line>` per `tester-failing` line that does not contain `: fails: `, or contains
        `: fails for another reason: ` or `: passes: `;
      - `- not committed: criterion not met: <path> (criterion <n>)` per `unmet`;
      - `- revised by the tester after a dispute in fix round <k>: <rest>` per `revised`;
      - `- tester's answer to the code review in fix round <k>: <rest>` per `answer`;
      - `- Implementer, criterion <k>: <line>` per criterion of the run with an `implementer-criterion`, in criterion
        order (the pull request "takes the Criteria line of the last launch of each criterion");
      - `- Implementer's tests: <implementer-tests>`;
      - `- Check: <check>`;
      - `- New check step <name>: <duration> (step budget <S>)` per `new-check-step`, only when a budget is set
        (`verification.checkBudgetSeconds` or `verification.stepBudgetSeconds` from 1 to 86400), `<S>` the duration of
        `verification.stepBudgetSeconds` formatted as `status.sh` formats it (iteration 74 decision 5), `none` for 0;
      - `- set aside by an earlier run: stash "<message>"` per `resumed-stash`;
      - after an empty line, `Manual check: done: <text>`, `Manual check: not needed: <text>` or
        `Manual check: not done: <text>`, and directly under the not-done line
        `Merge after the manual check: gh pr merge <branch> <git.mergeFlags>` (the branch of line 1, the value of
        `git.mergeFlags` written out) only when decision 9 gives no other withheld line and there is no
        `maintainer-asked`;
   7. `## Review` (decision 7);
   8. `## Disputed tests`, only with a `dispute` entry: `- Disputes still open: <d>` (the count of `dispute` entries),
      `- disputed <rest>` per `dispute`, `- set aside, not committed: <dispute-set-aside>` and
      `- committed as it was, disputed: <dispute-committed>`, each of the last two only when written;
   9. the withheld lines of decision 9, one per line.

5. **The body of `/fix`** (criterion 2). The same layout rules. In order: the `draft` line; `Fixes #<issue>`;
   `Fixed by the fixer role on <model-fixer>.`; the `lane` line; the verdict line (decision 6);
   `## Cause` and the `cause` line; `## Fix` and the `fix` line; `## How verified`, then:
   - long way: `Reproduced first by the tester role on <model-tester>, failing before the fix:`, `- <tester-criteria>`,
     `- <tester-failing>` per line, an empty line, then a fenced block opened with ```` ```diff ```` that holds
     `git -C <dir> diff origin/<git.baseBranch>..HEAD -- <tester files>`, `<tester files>` the paths of the `file`
     lines of `tester-files.sh --list --dir <dir> --issue <n>`. When that diff is longer than 60 lines the block is
     replaced by `The test's diff is longer than 60 lines: see <tester files, comma-separated> in the change.`;
   - fast lane (a `lane` line beginning `Lane: fast`):
     `Reproduced first by the fixer role on <model-fixer> in the fast lane, failing before the fix:`, `- <fast-test>`,
     an empty line and the block of the same diff of the `fast-test-file` paths, with the same 60-line rule;
   - after an empty line, `- revised ...` per `revised`, `- tester's answer ...` per `answer`, `- Check: <check>`;
   - the manual check line and the merge line, as in `/next`;

   then `## Review` (long way only), `## Disputed tests` (long way only, as in `/next`), the withheld lines.
   `/fix all` builds one body per bug, each from its own results file in its own slot.

6. **The criteria and the verdict line come from `verdict.sh`** (criterion 2). For `/next` the build runs
   `verdict.sh --criteria --dir <dir> --iteration <N> --of <c>`, with `--part <p> --parts <m> --list <list>` for a part,
   from line 1. For `/fix` it runs `verdict.sh --verdict --reproduced <reproduced> --fixer <fixer-result> --pr opened`.
   The printed line goes into the body byte for byte and is printed as line 2 of the build's output
   (decision 12), so the skills read the line from there for step 7 and the final message. Its exit 2 is passed on as
   decision 12 says. The command never builds a `Criteria met:` or a `Verdict:` line itself.

7. **The `## Review` section** (criterion 1, criterion 2), by the rules of `findings.md` "The pull request",
   unchanged. `<m>` is `review.maxFixRounds` (default 3). The last review is the `review` entries with the highest
   `<k>`; a review whose `Blocking:` or `Advisory:` count is not its number of finding lines is malformed (decision 10).
   - `- Reviewer: codeReviewer role on <model-reviewer>`
   - `- Author: <implementer | fixer> role on <model>`; with `resumed review` and no `model-implementer`, `<model>` is
     `not known (resumed run)`
   - `- Fix rounds used: <r> of <m>`, `<r>` the count of distinct `round` values from 1 to `<m>`
   - `- Extra rounds used: 1 of 1, accepted by the maintainer`, only with a `round` of `<m> + 1`
   - `- Findings fixed: <f>`
   - `- Findings still open: <b> blocking, <a> advisory`, the last review's counts

   Then, after an empty line, one line per fixed finding. The fixed findings are the `sent` lines whose file and text
   (the `<file>` before the last `:` of the location, and the text after it) are not those of a blocking line of the
   last review. A finding sent in several rounds counts once, with the last `<k>`. Each is printed as
   `fixed in round <k>: blocking <file>:<line> <text>`, in the order of `<k>` and then of writing, and as
   `fixed in the extra round: blocking ...` for `<k>` equal to `<m> + 1`, after the others. `<f>` is their count. Then,
   after an empty line, the last review's finding lines as the reviewer wrote them, the advisory lines included. With
   no findings the counts are 0 and neither group is printed.

8. **The closing keyword** (criterion 4). The command writes exactly one closing or part line, block 2 of
   decision 4 or `Fixes #<issue>`, and no other line of its own holds a closing keyword. `Closes #<issue>` is written
   for a story of one pull request and for the last part (`<p>` equal to `<m>`). `Part of #<issue> (part <p> of <m>).`
   is written for every earlier part (decision record 0005). A bug always gets `Fixes #<issue>`. For a part that is not
   the last, the build runs `parts.sh --scan --issue <n> --pr - --commits <dir> origin/<git.baseBranch>..HEAD`, with
   the `title` on the first line of standard input and the built body after it, before the body is written. Exit 1 of
   the scan is exit 1 of the build (decision 12): its hit lines, no body. Text in a value (a finding, a title)
   that would close the issue from an earlier part is therefore caught where today's scan catches it. Exit 2 of the
   scan is the `could not read` stop. A story of one pull request, the last part and a bug are not scanned, as today.

9. **The withheld lines** (criterion 2). The build derives these from the file, in this order, each at most once:
   - `/next`, a criteria line that is not `<n> of <n>` (with or without the part's words, no `; not met:`):
     `Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).`
   - `/fix`, a verdict line other than `Verdict: reproduced yes, fixed verified`:
     `Auto-merge is not enabled: the fix is not verified (see the Verdict line).`
   - a last review with a blocking finding:
     `Auto-merge is not enabled: blocking review findings are still open (see Review).`
   - a `dispute` entry: `Auto-merge is not enabled: a dispute over the tester's tests is still open (see Disputed tests).`
   - `manual not-done`: `Auto-merge is not enabled: the manual check is not done (see How verified).`

   The `withheld` entries follow in their order. The two merge-step checks of step 7 (`git.mergeFlags`, the
   `.claude/` and `.github/` paths) run before the build, as reads, and their lines are `withheld` entries. Step 7 still
   decides whether `gh pr merge` runs, by its rules. The command only writes the lines.

10. **A missing result** (criterion 3). Before it writes anything, the build checks that the file holds every result the
    body needs. When one is missing, it writes no body, removes a body file of the issue left from an earlier build,
    and exits 3 with one line naming every missing key in the table's order:
    `Stopped: pr-body.sh: the results of #<n> lack <key>[, <key>...]. No body was written.`
    When nothing is missing but a result is malformed, it does the same and exits 3 with
    `Stopped: pr-body.sh: the results of #<n> are not complete: <what>. No body was written.`
    A missing result is checked first: with one missing, only the `lack` line is printed. Otherwise the checks run in
    the order of the list below, and only the first hit is printed, one line. The list is closed: `<what>` is exactly
    one of these texts, with `<k>`, `<i>`, `<x>` and `<y>` written as decimal numbers (always `lines`, also for 1) and
    no quotes but those shown:
    1. `the fast lane has a <key> entry`: `/fix` with a `lane` line beginning `Lane: fast`, `<key>` the first of
       `review`, `round`, `sent`, `dispute`, `model-tester`, `tester-criteria`, `tester-failing` (in this order) the
       file holds.
    2. `round <k> is past the extra round, round <x>`: a `round` entry above `<m> + 1`, `<x>` that is `<m> + 1`; the
       first such entry in the file's order.
    3. `sent <k> has no round <k>`: a `sent` entry whose `<k>` has no `round` entry; the first in the file's order.
    4. `answer <k> has no round <k>`: the same for an `answer` entry.
    5. `review <k> has no Blocking: line`: a review (the `review` entries of one `<k>`) without a line beginning
       `Blocking: `.
    6. `review <k> has no Advisory: line`: the same for `Advisory: `.
    7. `review <k> says Blocking: <x> and has <y> blocking lines`: `<x>` the review's `Blocking:` count, `<y>` its
       number of `- blocking ` lines, the two different.
    8. `review <k> says Advisory: <x> and has <y> advisory lines`: the same for `Advisory:` and `- advisory ` lines.
    9. `tester-criteria has <x> lines, expected <y>`: `/next` fresh with at least one `tester-criteria` line and a
       count `<x>` other than `<y>`, the number of criteria of the run; `/fix` long way with `<x>` above 1 (`<y>` 1).
    10. `tester-criteria line <i> does not begin "<k>. "`: `/next` fresh, the `<i>`-th `tester-criteria` line (from 1)
        does not begin with `<k>`, the `<i>`-th criterion of the run, a full stop and a space; the lowest `<i>`.

    Checks 5 to 8 go through the reviews by `<k>` from the lowest, all four checks for one review before the next.
    No other malformed case exists; a fact the file cannot check is copied as written (Risks).
    A result is required as follows:
    - `/next`, fresh: `model-tester`, `model-implementer`, `model-reviewer`, one `tester-criteria` line per
      criterion of the run, beginning `<k>. ` in criterion order; an `implementer-criterion` per criterion of the run;
      an `implementer-test` per `not tested` line; `check`; `manual`; a review (`review` with `<k>` 0). A part whose
      list is `none` needs no tester key and no `implementer-criterion`.
    - `/next`, `resumed <k'>`: as fresh, without the tester keys, with an `implementer-criterion` from `<k'>` on.
      `resumed review`: `model-reviewer`, `check`, `manual`, a review.
    - `/next`, a part that is not the last, in every case: `title` (the scan of decision 8 reads it).
    - `/fix`, long way: `model-tester`, `model-fixer`, `model-reviewer`, exactly one `tester-criteria`, at least one
      `tester-failing`, `cause`, `fix`, `check`, `manual`, `reproduced`, `fixer-result`, a review.
    - `/fix`, fast lane: `lane`, `model-fixer`, `fast-test`, at least one `fast-test-file`, `cause`, `fix`, `check`,
      `manual`, `reproduced`, `fixer-result`; a `review`, `round`, `sent`, `dispute` or tester key there is check 1.
    - A `round` above `<m> + 1` is check 2; a `sent` or `answer` whose `<k>` has no `round` is check 3 or 4.

11. **Who calls what, and when** (criterion 5). Each call is written as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" ...`.
    `--start` runs right after the take (or the `git switch -c`) of `/next` step 2.2 and `/fix` step 3, and in a
    resumed run of rows N6 to N9 right after its slot (row N1 builds no body and starts nothing). Leaving the fast lane
    starts the file again before the `lane` entry, because the long way starts again from the tester. Each step of the
    table adds its entries in one `--add` call, all its lines in one here-document. The build runs once per body:
    before `gh pr create` (step 6 of both skills, the pull request created with
    `gh pr create --title "<title>" --body-file <the body path>`). It runs once more in "The extra review round" step 3,
    before `gh pr edit <pr> --body-file <the body path>`, and once for the draft of **A rebase conflict**, after the
    `draft` entry. A body is rebuilt only in two places, each time with `gh pr edit <pr> --body-file <the body path>`
    after the build: the extra round, and `/next` step 8. Step 8 runs after `gh pr create`, and its "say so in the PR" needs
    the number of the story it files. So when the story ends up only partly done, step 8 files and links the new story,
    adds the `note` entry, builds again and sets the body with `gh pr edit`. The rebuilt body is the body of step 6
    with the `note` line under the criteria line; its line 2 is the criteria line of step 6. A rebuild that fails, or
    a `gh pr edit` that fails, leaves the body as it was. Step 8 then prints the call's `Stopped:` line (decision 12)
    and posts the `note` line once with `gh pr comment <pr> --body "<the note line>"`, so the pull request still says
    so, and the run goes on to step 9. No other step rebuilds a body (row N1 and the check fix rounds do not). The
    session no longer types a line of the body. The `/fix` call `verdict.sh --verdict ... --pr none`
    for a run without a pull request, the `--criteria` calls for the final message and the clean stop, and every
    `--checkpoint` call stay the session's, as iteration 118 says.

12. **Output and exit codes.** Every line goes to standard output, but the usage error and the note of
    `base_config`'s fallback (standard error). The script writes only the results file and the body file, and runs no
    `fetch`, `commit`, `add`, `stash`, `push`, `reset`, `switch`, `checkout` or `gh`.

    | Exit | When | Output |
    |---|---|---|
    | 0 | `--start` | `results<TAB><the results path>` |
    | 0 | `--add` | nothing |
    | 0 | `--build` | line 1 `body<TAB><the body path>`, line 2 `line<TAB><the criteria or verdict line>` |
    | 1 | `--build`: the scan of decision 8 found a closing keyword | the scan's hit lines, unchanged; no body |
    | 2 | a usage error | the usage line, on standard error |
    | 2 | `--add`: a line of no known key or a broken value | the line of decision 3 |
    | 2 | `--build`: `verdict.sh --verdict` exit 2 | its `Stopped: verdict.sh: the facts ...` line; no body |
    | 2 | `--dir` is not the top of a git working tree, the checkout is not on a branch, the configuration stops, a git command, `verdict.sh`, `tester-files.sh` or `parts.sh` failed otherwise, or a file could not be written | `Stopped: pr-body.sh could not read <dir>: <the reason, as verdict.sh words its own>. Nothing was changed.` |
    | 3 | `--build`: a result missing or malformed | a line of decision 10; no body |
    | 4 | `--add`, `--build`: no results file of the issue on this branch | `Stopped: pr-body.sh: no results of #<n> on <branch>; the run did not start them. Nothing was changed.` |

    In the skills, "The criteria line", **Where it goes**, *A call that fails* (and the same paragraph of "The verdict")
    gets `pr-body.sh` beside `verdict.sh`. A call that cannot run, is denied, or exits other than 0 (and other than 1
    for the build of a part) stops with its `Stopped:` line, or with
    `Stopped: pr-body.sh could not run: <the first line of its answer, or "exit <c>">` when it printed none. Before the
    pull request it is followed by the line of *Before the pull request*; in the extra review round, the round does not
    finish with the reason `pr-body.sh could not run`, and the body keeps its lines. Exit 1 of the build is the stop
    of "The scan" in `parts.md` (`Stopped: part <k> of <m> of #<issue> must not close it, but <where> says "<text>". Nothing was opened; ...`,
    with the first hit). For the draft it is the tail `no pull request` of `ci.md` with the scan's reason.

13. **Portability.** The script and the new tests run under `set -uo pipefail`. No associative array, no `mapfile`,
    no `${x,,}`; `[[ =~ ]]` only with the pattern in a variable. The awk is POSIX (no `gensub`, no `asort`, no
    `length(array)`), run with `LC_ALL=C`. Standard input is read with `IFS= read -r` and a last line without a line
    feed counts. Every git call is `git -C <dir> ...`, `GIT_OPTIONAL_LOCKS=0`; a CR is stripped from every line git
    prints. A path from git under Git Bash is used as it prints it.

14. **Two pull requests.** Pull request 1 ships the command, its tests and its listings, and no skill calls it yet
    (the listings only grow the count of the run permissions). Pull request 2 changes the skills and adds the skills-text
    test. The command is complete and tested before a run depends on it, and pull request 2's review reads only the
    skills' change. Pull request 1 writes the CHANGELOG entry (`/next` step 5 adds it once per iteration).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command builds the body from a results file with the roles' models, the rounds, the findings and the tests per criterion | Decisions 1, 2, 3 and 7 |
| 2 | The body has the sections and the lines of today, the Review section included | Decisions 4, 5, 6, 7 and 9 |
| 3 | A missing result is named, and no body is written | Decisions 10 and 12 |
| 4 | The closing keyword is written only where the rules allow it | Decision 8 |
| 5 | The skills write the results file as the run goes and call the command once | Decisions 3, 11 and 12; Files touched |

## Tests

**`tests/smoke-pr-body.sh`** (new, pull request 1). It runs `scripts/pr-body.sh` with real git in a throwaway project,
built as `tests/smoke-verdict.sh` builds its own. It has a bare `origin.git` and a main checkout with
`.claude/nightmill.json` (`git.baseBranch` `main`, `git.mergeFlags` `--auto --squash`, `review.maxFixRounds` 2,
`github` `acme`/`widgets`), with one commit pushed and `origin/HEAD` set. A slot made with `git worktree add` is on
`feat/119-x`, with checkpoint commits `Iteration 119: criterion <k> of <c>: ...` and tester files recorded by the real
`tester-files.sh --record --round 0`. A `git` shim and a `gh` shim log every call. Each step checks the exit code and the
whole standard output:

1. **Usage.** `-h` and `--help`, first and last: the usage line, exit 0, an empty log. Usage errors, each exit 2 with
   the usage line on standard error, nothing on standard output and nothing written: no mode; two modes; `--dir`
   relative; `--issue 0`; `--skill story`; `--skill next` without `--of`; `--skill fix --of 3`; `--part` without
   `--list`; `--parts 1`; `--list 4` with `--of 3`; a flag twice; an unknown word.
2. **The file** (criterion 1). `--start` prints `results<TAB><path>`, the path under `rev-parse --git-path nightmill`,
   and line 1 is decision 2's. `--add` with a quoted here-document of every key keeps once keys last and many keys in
   order. A value with `$(touch x)`, a backtick, a tab, a CR and a `\` is kept as written (no file `x` appears). A line
   with an unknown key, `round x`, `reproduced maybe` or `withheld no prefix` makes the call add nothing (the file's
   `cksum` is unchanged), with exit 2 and decision 3's line. `--add` before `--start`, after a switch to another
   branch, and for another issue give exit 4.
3. **Today's bodies, as snapshots** (criteria 1 and 2). For each case `tests/fixtures/pr-body/<case>.entries` holds
   the entries, and `<case>.md` holds the body. The tester writes the expected body by hand from today's rules (step 6
   of both skills, `findings.md`, `parts.md`, `resume.md`, `fast-lane.md`, `ci.md`) and decisions 4 to 9, before the
   command exists. The step starts, adds the entries, builds, and compares the body file byte for byte and line 2 of the
   output. The cases:
   `next-all-met` (3 criteria, no findings); `next-not-met` (criterion 3 not met, an `unmet`, a `not tested` criterion
   with `implementer-test`, a `passes:` Failing line); `next-findings` (two rounds, a finding sent in rounds 1 and 2 and
   fixed, a test finding answered, one advisory open); `next-extra-round` (`round 3` with `maxFixRounds` 2, a
   `fixed in the extra round:` line); `next-blocking-open`; `next-dispute` (with both stash lines); `next-manual-not-done`
   (with the merge line) and `next-manual-not-done-trigger` (a `withheld` line, so no merge line); `next-maintainer-asked`;
   `next-budget` (a `new-check-step` with `stepBudgetSeconds` 120); `next-part-1-of-2`; `next-part-2-of-2`;
   `next-part-none`; `next-resumed-review` (with and without `model-implementer`); `next-resumed-criterion`
   (`resumed 3`); `next-draft`; `next-note` (the entries of `next-not-met`, built once, then a `note` entry and a
   second build: the second body is the first with the `note` line under the criteria line, line 2 the same); `fix-verified`; `fix-partial-dispute`; `fix-long-diff` (a tester diff of 61 lines);
   `fix-fast-lane`; `fix-left-lane`; `fix-draft`.
4. **The lines come from `verdict.sh`** (criterion 2). The shim log of every build of step 3 holds the one `verdict.sh`
   call's git reads. For `/fix` a `fixer-result failed` builds nothing: exit 2 with `verdict.sh`'s line. In a copy of
   the plugin's scripts where `verdict.sh` prints a marker line, the body carries the marker, so the line is copied,
   not rebuilt.
5. **A missing result** (criterion 3). From `next-all-met`, `next-resumed-review`, `fix-verified` and `fix-fast-lane`,
   each required key of decision 10 is removed in turn: exit 3, the line names exactly that key, no body file exists,
   and a body file left by an earlier build is gone. Two keys removed are both named, in the table's order. Each
   malformed case of decision 10 is checked the same way (exit 3, no body file, a left body file gone), its whole
   standard output the one line
   `Stopped: pr-body.sh: the results of #<n> are not complete: <what>. No body was written.` with `<what>` exactly:
   - `fix-fast-lane` plus `review 0 Review: no findings`: `the fast lane has a review entry`;
   - `next-findings` plus `round 4` (`maxFixRounds` 2): `round 4 is past the extra round, round 3`;
   - `next-all-met` plus `sent 2 - blocking a.sh:3 the loop stops one short` and no `round 2`:
     `sent 2 has no round 2`;
   - `next-all-met` plus `answer 1 test_a still fails for the right reason` and no `round 1`: `answer 1 has no round 1`;
   - `next-all-met` without its `review 0 Advisory: 0` line: `review 0 has no Advisory: line`;
   - `next-all-met` with `review 0 Blocking: 1` in place of `review 0 Blocking: 0`:
     `review 0 says Blocking: 1 and has 0 blocking lines`;
   - `next-findings` with its last review's (`review 2`) `Advisory: 1` changed to `Advisory: 2`:
     `review 2 says Advisory: 2 and has 1 advisory lines`;
   - `next-all-met` with a fourth `tester-criteria` line: `tester-criteria has 4 lines, expected 3`;
   - `next-all-met` with its second `tester-criteria` line beginning `3. ` and the third `2. `:
     `tester-criteria line 2 does not begin "2. "`;
   - `fix-verified` with a second `tester-criteria` line: `tester-criteria has 2 lines, expected 1`.

   And the order: `next-all-met` without `check` and with `review 0 Blocking: 1` prints only the `lack check` line;
   with both the `sent 2` and the `Blocking: 1` change it prints only the `sent 2 has no round 2` line.
6. **The closing keyword** (criterion 4). Every body of step 3 has exactly one line matching
   `^(Closes|Fixes|Part of) #`. It is `Closes #<n>` for a story of one pull request and the last part, `Part of #<n> (part 1 of 2).`
   for part 1 and `Fixes #<n>` for a bug. `parts.sh --scan --issue <n> --pr <the body>` finds no hit in a part-1 body.
   For part 1 a `review` finding line `- advisory a.sh:3 this closes #<n>`, a `title` with `fixes #<n>` and a commit
   message with `Resolves #<n>` each give exit 1, the scan's hit line and no body. The same finding in the last part's
   body is written (not scanned).
7. **The guard's answer to each body.** For every body of step 3, `scripts/guard.sh` is run on the PreToolUse event of
   `gh pr merge 5 --auto --squash`, the stub `gh` answering `pr view` with that body (as `tests/smoke-verdict.sh` step 8
   does). A full criteria or verdict line gives exit 0, every other gives exit 2 with the guard's refusal.
8. **Errors and what it changes.** A `--dir` that is a subfolder, outside a repository or missing gives exit 2 and the
   `not the top of a git working tree` line. `FAKE_GIT_FAIL=diff` on `fix-verified` gives exit 2 and the git line. For
   every call of steps 2 to 7 a snapshot of the refs, the stash, both trees' status, the index `cksum`s and every file
   but the results and body files is equal before and after. The logs hold no `push`, `fetch`, `commit`, `add`,
   `stash`, `reset`, `switch`, `checkout`, `hash-object -w` and no `gh` call at all.

**`tests/test-pr-body-calls.sh`** (new, pull request 2, criterion 5), a text test as `tests/test-verdict-lines.sh`
is (text joined, matched with `case`):
- `skills/next/SKILL.md` contains `scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill next --iteration <N> --of <c>`
  in step 2.2's region, and `scripts/pr-body.sh" --build --dir <slot path> --issue <issue>` and
  `--body-file <the body path>` in step 6's region. `skills/fix/SKILL.md` contains
  `scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill fix` and the build in step 6.
  `skills/shared/extra-round.md` step 3 contains `--build` and `gh pr edit <pr> --body-file <the body path>`;
  `skills/workflow/ci.md` step 5 contains the `draft` key. `skills/next/SKILL.md` step 8's region contains the `note`
  key, `--build`, `gh pr edit <pr> --body-file <the body path>` and `gh pr comment <pr> --body "<the note line>"`.
- Every `--add` call in the skills is followed by `<<'NIGHTMILL_RESULTS_EOF'`. No `--add` text has an unquoted
  terminator.
- Each key of decision 3 is named in the file of its writer: `title`, `maintainer-asked`, `withheld` in step 6 of both
  skills; the model and tester keys in `skills/shared/tester.md`; `implementer-criterion`, `implementer-test`,
  `implementer-tests`, `new-check-step` in "The checkpoints"; `review`, `round`, `sent`, `answer`, `model-reviewer`
  in `skills/shared/code-review.md`; `revised` in `skills/shared/testers-files.md`; `unmet` in `/next` step 5; the
  `dispute` keys in `/next` step 5 and `/fix` step 6; the `resumed` keys in `skills/next/resume.md`; `lane`,
  `fast-test`, `fast-test-file` in `skills/fix/fast-lane.md`; `cause`, `fix`, `reproduced`, `fixer-result` in
  `skills/fix/SKILL.md`; `manual` in `/next` step 4 and `/fix` step 5; `draft` in `ci.md`; `note` in `/next` step 8.
- The moved forms are gone. `skills/next/SKILL.md` lacks `Tests written first by the tester role on <model>, failing
  before the code:` and `- Disputes still open: <d>`; `skills/fix/SKILL.md` lacks `Reproduced first by the tester role
  on <model>, failing before the fix:`; `skills/next/resume.md` lacks `Resumed by /next at the code review; the earlier
  run's tester result is not known`; `skills/shared/code-review.md` step 5 lacks `Build the section that`.
- `scripts/pr-body.sh` holds none of `git push`, `fetch`, `commit`, ` add `, `stash`, `reset`, `switch`, `checkout `,
  `gh ` or `slot.sh`, each with a break case on a copy in a temporary folder.

**Pins that move.** Pull request 1: `tests/lint.sh` gets `14 rules`, `the fourteen scripts of nightmill`,
`**Fourteen scripts**` and a group-D case for `pr-body`. `tests/test-checkpoints.sh` and
`tests/test-rebase-conflict.sh` get `34 + 20 × worktrees.slots`, with `lacks '33 + 20 × worktrees.slots'`.
`tests/test-script-help.sh` gets `pr-body` in its list, between `pick` and `release`. `tests/check.sh` gets
`add bash smoke-pr-body.sh` in name order and
`map scripts/pr-body.* smoke-pr-body.sh,test-pr-body-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh`
(the test of pull request 2 is added to this line in pull request 2). `map scripts/lib/prbody.awk smoke-pr-body.sh`
is added, and `smoke-pr-body.sh` joins the maps of `scripts/verdict.*`, `scripts/parts.*`, `scripts/tester-files.*`,
`scripts/guard.*` and `scripts/lib/baseconfig.sh`. Pull request 2: `test-pr-body-calls.sh` joins the maps of
`skills/next/*`, `skills/fix/*`, `skills/shared/*` and `skills/workflow/*`. `tests/test-verdict-lines.sh` changes
its `/fix` pin `It is called once for each body built` to `pr-body.sh` builds each body with the line
`verdict.sh --verdict ... --pr opened` prints. Its other pins stay; `/fix` step 6 keeps one sentence naming the body's
order, `Fixed by the fixer role on <model>.` before `Verdict: reproduced`. The pins of `test-manual-check-line.sh`,
`test-next-status-line.sh`, `test-fast-lane.sh`, `test-extra-round.sh` and `test-decision-dialogs.sh` stay
(their rules stay in the skills: decision 9 and **The text that stays** in Files touched).
`tests/test-docs-low-gaps.sh` passes once `.claude/CLAUDE.md` and the bug form name `pr-body`.

- Criterion 1: smoke-pr-body steps 2, 3 (the `findings` and `extra-round` cases) and 8.
- Criterion 2: smoke-pr-body steps 3, 4 and 7.
- Criterion 3: smoke-pr-body step 5.
- Criterion 4: smoke-pr-body step 6.
- Criterion 5: test-pr-body-calls (the calls of decision 11, step 8's rebuild included) and `bash tests/check.sh`
  green. Only the manual check can show that a session writes
  the entries at the right steps and passes the built file to `gh` unchanged.

**The manual check** (`verification.manualCheckText`), after `/init` has run again with this checkout. It runs in a
scratch project on a board of its own, from another folder, with `claude --plugin-dir <this checkout>` (decision record
0003). After each run, read the session's transcript for its Bash calls, and compare the pull request's body with the
body file:

1. **Pull request 1**: `/nightmill:init` in the scratch project reports group D with `pr-body` and `34 + 20 ×
   worktrees.slots` rules; `/nightmill:next <n>` on a small story still opens its pull request as before, since no
   skill calls the command yet.
2. **`/nightmill:next <n>`** on a story with two small criteria (pull request 2): one `--start` after the take; an
   `--add` after the tester, after each criterion launch and after the review; one `--build` before `gh pr create`.
   The body on GitHub is the file's, with `Closes #<n>`, the author line, `Criteria met: 2 of 2`, How verified with the
   tester's lines and `## Review`.
3. **A blocking finding fixed in round 1**: the body has `- Fix rounds used: 1 of <m>`, `- Findings fixed: 1` and the
   `fixed in round 1:` line.
4. **`/nightmill:fix <n>`** on a bug that reproduces: the body has `Fixes #<n>`, `Fixed by ...`, the verdict line
   from the build's line 2, Cause, Fix, How verified with the diff, `## Review`.
5. **A missing result**: during a `/next` run, remove the `check` entry from the results file by hand before step 6.
   The build stops with `Stopped: pr-body.sh: the results of #<n> lack check. No body was written.`, no pull request
   opens, the status stays In progress and the slot taken, and the last line is the criteria line.

Each step that cannot be performed is reported not done, by the definition of done.

## Files touched

Pull request 1:
- `scripts/pr-body.sh` (new), `scripts/lib/prbody.awk` (new): decisions 1 to 10, 12 and 13. Implementer.
- `skills/init/SKILL.md`: group D gets `pr-body`, last: 14 rules, **Count.** `34 + 20 × worktrees.slots` rules and one
  directory, 74 rules for 2 slots and 114 for 4, "the fourteen scripts of nightmill". A story that adds a script and
  merges before this one moves each number by one more; the second to merge rebases and takes them. Implementer.
- `README.md`: a row after `scripts/verdict.sh`:
  `| scripts/pr-body.sh | The pull request body of /next and /fix, from code: --start begins the run's results file in the checkout's git folder, --add adds the facts the run has (the roles' models, the tester's lines, the rounds, the reviews, the manual check), --build writes the body with today's sections, the Criteria met or Verdict line printed by verdict.sh and the closing line the rules allow, or names the missing result and writes none. Changes nothing else. |`;
  "Run permissions" with `**Fourteen scripts**`, `pr-body` after `verdict`, and `34 + 20 × worktrees.slots` rules (74
  for 2 slots). The "Re-running" bullet adds: "Until `/init` runs again after the upgrade to the version of iteration
  119, every call of `pr-body.sh` prompts in an interactive session and is denied in a headless run, where the skill
  stops with `Stopped: pr-body.sh could not run: ...`, the status In progress and the slot taken." The test commands
  add `bash tests/smoke-pr-body.sh   # pr-body.sh: the results file, today's bodies as snapshots, a missing result, the closing keyword, the guard's answer`.
  Implementer.
- `.claude/CLAUDE.md` adds `pr-body` to the scripts line of "Layout"; `.github/ISSUE_TEMPLATE/nightmill-bug.yml` adds
  `pr-body` to "A script (...)". Implementer.
- `tests/smoke-pr-body.sh` (new), `tests/fixtures/pr-body/` (new): Tests. Tester.
- `tests/lint.sh`, `tests/test-checkpoints.sh`, `tests/test-rebase-conflict.sh`, `tests/test-script-help.sh`,
  `tests/check.sh`: the pins of pull request 1. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session of pull request 1, exactly:

  ```
  - Iteration 119 (#546): one command builds the pull request body of /next and /fix: scripts/pr-body.sh --start begins a results file for the run in the checkout's git folder, --add takes the facts as the run goes (each key written by one step: the roles' models, the tester's Criteria and Failing lines, the implementer's lines per criterion, the check, the fix rounds, every review's block and the findings sent back, the disputes, the manual check), and --build writes the body with today's sections and lines (the closing or part line, the author line, the Criteria met or Verdict line printed by verdict.sh, How verified, Review with the models, rounds, fixed and open findings and the extra round, Disputed tests, the withheld-auto-merge lines), scans a part that is not the last for a closing keyword, and names a missing result and writes no body. The skills write the results file at each step and call the build once per body; what a body says does not change. /init's run permissions name the script (34 + 20 per slot rules). tests/smoke-pr-body.sh checks today's bodies as snapshots.
  ```

Pull request 2 (decision 11), implementer:
- `skills/next/SKILL.md`: step 2.2 the `--start` call; step 3 and "The checkpoints" the `--add` of each launch's keys;
  step 4 `manual`; step 5 `unmet` and the dispute keys; step 6 replaces the body's line forms (the How verified opening
  and its derived lines, the `## Disputed tests` block, "the rest") with the `title`, `maintainer-asked` and `withheld`
  entries, the build, and `gh pr create --title "<title>" --body-file <the body path>`; step 7 reads the criteria line
  from the build's line 2; step 8, after the new story is filed and linked, the `note` entry, the rebuild and
  `gh pr edit <pr> --body-file <the body path>`, and the `gh pr comment` of the note when either fails (decision 11). "The criteria line", **Where it goes**: *The PR body* says the build puts the
  line there; *A call that fails* names `pr-body.sh` (decision 12).
- `skills/next/parts.md`: "The scan" before `gh pr create` is the build's (decision 8). The here-document command stays
  for a reused part pull request (row N1) and for a check fix round's commits.
- `skills/next/resume.md`: the `resumed` keys after `--start` in rows N6 to N9. The resumed How verified and author
  line forms leave the file (they are the command's).
- `skills/fix/SKILL.md`: step 3 `--start`; the fixer's and verdict keys at each result; step 5 `manual`; step 6 as in
  `/next`, keeping one sentence of the body's order. "The verdict": `--pr opened` is called by the build; the
  session's own call is `--pr none` only.
- `skills/fix/fast-lane.md`: `lane`, `fast-test`, `fast-test-file`; leaving the lane runs `--start` again.
- `skills/fix/batch.md`: each bug's results file is in its slot; nothing else changes.
- `skills/shared/tester.md`, `skills/shared/testers-files.md`, `skills/shared/code-review.md`: the keys of their steps.
  Code review step 5 says the section is built by the build from the `review`, `round` and `sent` entries; the
  auto-merge and final-message sentences stay.
- `skills/shared/extra-round.md` step 3: the round's entries, the build, `gh pr edit <pr> --body-file <the body path>`.
- `skills/workflow/ci.md`, "A rebase conflict", steps 4 and 5: the `draft` entry and the build. The build's exit 1
  or 2 is the tail `no pull request` with the scan's reason.
- **The text that stays**: `skills/workflow/findings.md` keeps "The pull request" word for word (the rule the command
  implements, as `/fix`'s verdict table stays for `verdict.sh`), and step 7's withheld lines and the rule for
  `Manual check: not done` and `Merge after the manual check` stay in step 6 and 7 of both skills. The lane lines stay
  in `/fix` step 6, since the session writes the `lane` entry from them.
- `tests/test-pr-body-calls.sh` (new), `tests/test-verdict-lines.sh`, `tests/check.sh`: the pins of pull request 2.
  Tester.

## Pull requests

1. The command, its tests and its listings (criteria 1, 2, 3, 4)
2. The skills write the results file and call the command (criteria 5)

## Risks

- **Not yet allowed.** Until `/init` runs again, every call prompts in an interactive run and is denied in a headless
  one. The run then stops at its first `--start` with `Stopped: pr-body.sh could not run: ...`, the status In progress,
  the slot taken. The README's "Re-running" bullet says so.
- **A fact the session gets wrong.** The command copies what the entries say: a wrong model, a wrong `fixer-result` or a
  `sent` line left out gives a wrong body, as a body typed wrong does today. The required keys and the consistency
  checks of decision 10 catch missing facts and counts that do not add up. The code review and the manual check judge
  the rest.
- **More calls, fewer tokens.** Each step's `--add` is one more Bash call. The lines it carries are the ones the
  session holds and would type into the body anyway. What the epic saves is the body's rules no longer read and
  applied at step 6, and the second body of the extra round. The epic's measurements (iteration 107) show whether the
  trade holds.
- **Snapshots that drift from the rules.** The tester writes the expected bodies from the rules and this spec, not from
  the script's output, so a script that drifts fails the check. A later change to a line's form changes the fixture
  in the same pull request.
- **The merge order with another script story.** Group D, **Count.**, the README, the lint's counts, `tests/check.sh`,
  `.claude/CLAUDE.md` and the bug form are shared; the second to merge rebases and takes the next numbers.
- **Both pull requests touch `.claude/` or `.github/`** (pull request 1 the layout and the bug form; pull request 2
  only if a pin needs it), so auto-merge is withheld for pull request 1 and the maintainer merges it, after the macOS
  and Git Bash jobs.

## Size estimate

L. Pull request 1: `scripts/pr-body.sh` about 300 lines and `scripts/lib/prbody.awk` about 250;
`tests/smoke-pr-body.sh` about 400; the 24 fixture pairs about 730; `/init`, the README, `.claude/CLAUDE.md`, the bug
form and the pins about 30; the changelog 1. That is about 1710 lines. Pull request 2: the eleven skill files about 200
changed (the body's forms leave step 6 of both skills, about 90 lines, and the calls come in); the new text test about
150; the other pins about 20. That is about 370 lines.

## Not done

- **The spec pull request's body** (`/spec` step 4): two fixed lines and `## Review`. The epic is about `/next` and
  `/fix`, and the story names their step 6. `/spec` keeps writing its body.
- **The text of a finding, a summary, a note, a cause or a fix** (the story's Out of scope): the roles and the session
  write it; the command only places it.
- **What a body says**: no section, line or wording is added or removed beyond the forms today's rules leave open
  (decision 4: "the rest" of How verified; decision 5: the empty lines). No `## What changed` section, no review block
  after `## Review`, no template text.
- **`.github/pull_request_template.md`** does not change and is not read: it is this repository's form for a person's
  pull request.
- **The title** stays the session's (`title` is an entry, used for the scan); the command does not build it.
- **Step 7's decision** stays the session's: the command writes the withheld lines, and the session still decides
  whether to run `gh pr merge` by step 7's rules. The guard does not change.
- **Row N1** (a reused open pull request) builds no body and does not rewrite one; check fix rounds do not rewrite the
  body.
- **No new scan for other issues**: a closing keyword next to another issue's number in a finding's text is not
  checked, as today.
- No new config key, no step report, no eval case.

## Left

- **"Call the command once"** (criterion 5): the build is called once per body, and once more only where a body
  is rebuilt (the extra round, and step 8's `note` for a story only partly done, decision 11). The results file is written with
  `--add` calls of the same script, because a session cannot write a file in the git folder without a prompt, and a
  file in the working tree would break the checkpoint check. A second script just for the entries would cost a second
  run permission for no gain. The maintainer may read the criterion otherwise.
- **The forms today's rules leave open** are fixed by this spec and are the maintainer's to confirm: the empty lines
  between the head lines (decision 4, as the bodies opened today have them), "the rest" of How verified
  (`- Implementer, criterion <k>: ...`, `- Implementer's tests: ...`, `- Check: ...`, `Manual check: done: ...` and
  `Manual check: not needed: ...`), the How verified of a part whose list is `none`, and the Author line of a run
  resumed at the code review with no implementer launched.
- **The story's Area names templates**, but no file under `templates/` changes. The body's forms live in the script
  and this spec, as the lines of iteration 118 do; a template file would be a second place for them.
