# Iteration 82: a story delivered in several pull requests is closed only by the last one

Status: delivered in iteration 82 (PR #428)

Story #368 under epic #47 (unattended runs). A spec may now list the pull requests of its story, in order, in an
optional section `## Pull requests` with one line per part; the last line is the one that closes the issue. `/next`
reads that list with a new read-only script, `scripts/parts.sh --spec`, works out which part it is making from the
merged part pull requests, gives each part its own branch and title, and opens every part but the last with
`Part of #<issue>` and with no closing keyword next to the issue number in its title, body or commit messages; the new
`scripts/parts.sh --scan` checks that before the pull request opens and stops the run with one line otherwise. After
an earlier part opens, the story stays In progress; only the last part sets Review. `/next <issue>` resumes at the next
part once an earlier one has merged. When the issue was closed after an earlier part anyway, `/next` and `/status` say
so with the one-line fix (`gh issue reopen <n>`). The rule is in the `workflow` skill, so `/fix` and a hand-written
pull request follow it. This changes when Review and In progress are set, not the eight statuses or who sets them;
`docs/decisions/0005-a-story-in-several-pull-requests.md` records it. Adds `scripts/parts.sh`,
`scripts/lib/parts.awk`, `tests/smoke-parts.sh` and that decision record; changes
`skills/next/SKILL.md`, `skills/workflow/SKILL.md`, `skills/spec/SKILL.md`, `skills/status/SKILL.md`,
`skills/init/SKILL.md`, `scripts/lib/status.awk`, `templates/spec.md`, `tests/smoke-status.sh` and a new scenario
under `tests/fixtures/status/`, `tests/test-spec-template.sh`, `tests/lint.sh`, `tests/check.sh`, `README.md`,
`.claude/CLAUDE.md` (the Layout line) and `CHANGELOG.md`.

## Story trigger and manual check

- **A story trigger: "a change to the status flow or who sets a status".** This iteration changes *when* a status is
  set: Review is no longer set when any pull request of the story opens, only when the one that closes the issue
  opens; a story in several pull requests stays In progress while an earlier part is open, and the agent moves it
  from Review back to In progress when board automation moved it (decision 6, row N2a of decision 7). The eight
  statuses, their order and who sets each (the agent sets In progress and Review, the closing pull request's
  `Closes #N` or the maintainer sets Done, only the maintainer sets Ready and Approved) do not change, and no status
  or column is added. Because the **Fixed flow** invariant allows a change to the flow only with a decision record,
  the iteration adds `docs/decisions/0005-a-story-in-several-pull-requests.md` (decision 14, its exact text) and
  amends **The status flow (fixed)** of the `workflow` skill by exactly the edits of decision 14. The maintainer
  approves the decision record by approving this spec. As the trigger requires, `/next` opens this story's
  implementation pull request without auto-merge (step 7: "when the PR changes one of `escalation.storyTriggers`",
  said in the pull request); this spec has no `## Pull requests` section, so the story is one pull request, and the
  maintainer merges it. No config key is added, renamed or removed (decision 12). The slot marker is not touched: the
  part is carried by the branch name the take already records. The rule itself is written as a bullet of **Stories
  and bugs** (decision 9).
- **Earlier rules replaced, named here.** `/next` row N2's "a merged one, none open" now means a merged pull request
  that closes the issue, or for a split story the merged last part (decision 7); the branch rule "more than one branch
  of iteration N is refused" counts, for a split story, only the branches of the part being made; iteration 8
  (`docs/specs/iteration-8-status.md`, "Backlog and Done are hidden unless `--all`", decision 4 there) gains one
  exception: a Done item with the flag of decision 10 is shown without `--all` and is not counted on the `not shown:`
  line. The record format of `--porcelain` and the keys of `--json` (iterations 31, 54, 79) do not change: the flag is
  a new value of the existing Flag cell. Iteration 81 (`docs/specs/iteration-81-stray-processes.md`) is not changed.
- **Not paired with iteration 81.** Both change `skills/workflow/SKILL.md` (a `parallel.hotFiles` entry),
  `skills/status/SKILL.md`, `tests/smoke-status.sh`, `tests/lint.sh`, `tests/check.sh`, `README.md`,
  `.claude/CLAUDE.md` and `CHANGELOG.md`; this iteration is implemented before 81 starts or after 81 has merged, not
  beside it. The sections differ (81: **Parallel work** and the text lines after `capacity:`; 82: **Stories and bugs**,
  **Picking an issue** and the Flag cell), so the second one rebases without a conflict of meaning.
- **The manual check applies**: `skills/next`, `skills/workflow`, `skills/spec`, `skills/status` and `skills/init`
  change (`verification.manualCheckPaths` holds `skills`). No file under `agents/` or `hooks/` changes. Steps under
  Tests.
- **Shells.** Bash only (decision record 0004): the issue's invariant "Both shells" is read as the project's
  **Bash only**. The new script and the awk file run in bash on Linux and macOS and in Git Bash on Windows; the smoke
  steps are in `tests/smoke-parts.sh` and `tests/smoke-status.sh`, run by `tests/check.sh` and by CI on Ubuntu and in
  Git Bash. No PowerShell file is added.

## Facts this rests on

Read on `8b88ac3` (branch `spec/82-split-story-prs`, equal to `main`) on 2026-11-29.

- `/next` step 6 opens every pull request with `Closes #<issue>` and sets Review; "Resuming a story" finds the
  implementation pull requests with `gh pr list --state all --search "<issue> in:body" ... closingIssuesReferences`,
  kept by `closingIssuesReferences`; row N2 refuses a merged one ("its Closes sets Done"); the branch rule refuses more
  than one `<git.featurePrefix><N>-*` branch.
- `scripts/lib/status.awk` takes a pull request as the issue's when its `closingIssuesReferences` holds it or its
  title holds `(#<n>)` (`belongs`); it reads `title`, `headRefName` and `state` of the newest 100 pull requests and
  no body. It hides Backlog and Done without `--all`.
- `skills/init/SKILL.md` writes script rules (group D) for five scripts: `slot`, `room`, `gate`, `validate-config`,
  `status`. A script the skills call without such a rule prompts in a lights-out run.
- The board's own workflows (the `workflow` skill): Review when a pull request is linked, Done when the item is closed
  or a pull request merged, In progress when the item is reopened, archive a day after a closed item's last update.
- GitHub, from its documentation and the issue, not run for this spec: the keywords close, closes, closed, fix, fixes,
  fixed, resolve, resolves, resolved, in any case, directly before an issue reference, close the issue when the pull
  request merges into the default branch, from the pull request's description or from a commit message (the squash
  commit's first line is the pull request's title, its body the commit messages); a keyword inside running prose
  counts. A plain mention such as `Part of #<n>` only cross-references and does not make a linked pull request, so it
  triggers neither the board's "pull request linked" nor its "item closed" workflow.

## Decisions

1. **The spec's list of pull requests.** An optional section of the spec, the heading line exactly `## Pull requests`,
   placed after `## Files touched` and before `## Risks` (the template gets it there, its comment beginning
   `Optional.`). Every line of the section that is not blank is a part line, exactly:

   ```
   <k>. <what> (criteria <list>)
   ```

   `<k>` a digit 1 to 9; `<what>` one line of text, not empty, without the text `(criteria `, used in the pull
   request's title; `<list>` is `none` or the numbers of the issue's acceptance criteria (1 is the first, in the
   issue's order), comma and space separated (`1, 3`). The parts are numbered 1 to `<m>` in order, `<m>` from 2 to 9;
   the line with `<k>` = `<m>` is the last part, the one that closes the issue. The section ends at the next line that
   starts with `# ` or `## `, or at the end of the file. Lines inside a fenced block (between lines starting with
   three backticks or three tildes) are never read as a heading or a part line, so a spec can show the format. A spec
   without the heading is one pull request, as today. An example, outside a fence:
   `1. the keyword scan script (criteria 2)` and `2. the skills use it (criteria 1, 3, 4, 5, 6, 7)`.
2. **`scripts/parts.sh --spec <file> [--criteria <c>]`** reads it. Output on standard output, exit 0:
   `parts 1` for a spec without the section; else `parts <m>` and then per part, in order,
   `part TAB <k> TAB <list> TAB <what>` (`<list>` as written: `none` or `1, 3`). With `--criteria <c>` (the count of
   the issue's acceptance criteria) every number 1 to `<c>` is in exactly one part. A section that breaks a rule prints
   `parts: <file>: <reason>` on standard error, exit 1, the reason one of:
   `the heading "## Pull requests" appears more than once`, `the section has no part line`,
   `line <l> is not "<k>. <what> (criteria <list>)"`, `the parts are not numbered 1 to <m> in order`,
   `it has <m> parts, not 2 to 9`, `criterion <c> is in no part`, `criterion <c> is in more than one part`,
   `criterion <c> is above the <count> criteria of the issue` (`<l>` the line number in the file). A usage error or an
   unreadable file: `usage: parts.sh --spec <file> [--criteria <c>] | --scan --issue <n> [--pr <file>] [--commits <checkout> <range>]`
   or `parts: cannot read <file>` on standard error, exit 2.
3. **How `/next` knows the part.** A **part pull request** of issue `<n>` is one whose title matches
   `^Iteration [0-9]+, part [1-9] of [1-9]: .+ \(#<n>\)$`; its `<k>` and `<m>` are read from the title. With a spec
   of `<m>` parts, the part this run makes is the smallest `<k>` from 1 to `<m>` that has no merged part pull request,
   read from the implementation pull requests of "Resuming a story" (decision 7). A fresh run from Approved makes part
   1. Each part has its own branch, `<git.featurePrefix><N>-p<k>-<slug>` (the same `<slug>` for every part), and its own
   title, `Iteration <N>, part <k> of <m>: <what> (#<issue>)`, `<what>` from the part line; a story of one pull request
   keeps `<git.featurePrefix><N>-<slug>` and `Iteration <N>: <what> (#<issue>)`. Right after step 2.1 has read the
   spec, a split run prints `Part <k> of <m> of #<issue>: <what>.`
4. **The keyword scan, `scripts/parts.sh --scan --issue <n> [--pr <file>] [--commits <checkout> <range>]`.** A pure
   reading of text: no network, no write, no temporary file. `--pr <file>`: the file's first line is the pull request's
   title, every later line its body; `--pr -` reads the same text from standard input (what `/next` uses, decision 5). `--commits <checkout> <range>`: the script lists the commits with `git -C <checkout> rev-list <range>`
   and reads each whole message (`git -C <checkout> log -1 --format=%B <hash>`), every line, not only the first. At
   least one of the two options is given. The scan, the same for every text:
   - **The keywords**: close, closes, closed, fix, fixes, fixed, resolve, resolves, resolved, compared without case,
     each as a whole word: the character before it is the start of a line or not a letter, digit or `_`.
   - **Next to** means: the keyword, then an optional `:`, then one or more spaces or tabs, or the end of the line
     followed by optional spaces or tabs at the start of the next line, then a reference to `<n>`: `#<n>`, `GH-<n>`,
     `<owner>/<repo>#<n>` (any owner and repository of letters, digits, `.`, `_`, `-`) or
     `http(s)://github.com/<owner>/<repo>/issues/<n>`, case ignored, `<n>` written without leading zeros and not
     followed by a digit. Nothing else may stand between them (`fixes the crash in #<n>` is no hit; GitHub does not
     close on it).
   - **Running prose** is scanned like any line: `the next pull request closes #<n>` is a hit wherever it stands, in
     a code span or block too. `Part of #<n>`, `closing #<n>`, `unclosed #<n>`, `#<n> closes`, `closes #<n>0` and a
     keyword next to another issue's number are no hits.

   Output on standard output: per hit, in the order title, body, commits (oldest first), lines in order,
   `parts: closing keyword in <where>: "<text>"`, `<where>` one of `the title`, `the body, line <l>` (counted from the
   body's first line), `commit <7-character hash>, line <l>`, and `<text>` the keyword through the reference as
   written (a line break as one space, control characters removed, cut to 80 characters with `...`). Exit 0 with the
   line `parts: no closing keyword next to #<n>` when there is no hit, 1 with the hit lines, 2 for a usage error, an
   unreadable file or a failing git call (`parts: git failed: <its standard error on one line>`), on standard error.
5. **When `/next` scans, and the stop line.** For a part that is not the last, the session writes no file: no
   `mktemp`, nothing under `$TMPDIR` or outside the project directory (epic #47). It runs, as one command with a quoted
   here-document holding the title on its first line and the body after it,
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/parts.sh" --scan --issue <issue> --pr - --commits <slot path> origin/<git.baseBranch>..HEAD <<'NIGHTMILL_PR_EOF'`
   (without slots the checkout's absolute path), covered by the `/init` rule of group D for `parts` (decision 11), after
   the push of step 5 and before `gh pr create`; `gh pr create` then gets the same body from a quoted here-document with
   `--body-file -`, covered by the existing `Bash(gh pr:*)` rule. A body with a line equal to `NIGHTMILL_PR_EOF` stops
   the run as exit 2 below (`the body has a line NIGHTMILL_PR_EOF`). A reused open part pull request (row N1) is
   scanned before step 7 with its title and body read by `gh pr view <pr> --json title,body`, passed the same way. Exit 1 stops the run with the first hit line's
   `<where>` and `<text>`:
   `Stopped: part <k> of <m> of #<issue> must not close it, but <where> says "<text>". <Nothing was opened | Auto-merge was not enabled>; the status of #<issue> is In progress and the slot is taken.`
   (`Nothing was opened` before `gh pr create`, `Auto-merge was not enabled` for a reused one; report `stopped`). Exit
   2 stops with `Stopped: the closing keywords of part <k> of <m> could not be checked: <its standard error on one line>.`
   and the same tail. A check fix round of a part that is not the last scans its commits
   (`--commits <slot path> <the pull request's head>..HEAD`) before its push; a hit is the hand-over with the reason
   `the fix of round <k> has a closing keyword next to #<issue> in <where>: "<text>"`. The last part is not scanned.
6. **The pull request and the status of a part that is not the last.** Step 6 opens it with the title of decision 3
   and, where the body today has `Closes #<issue>`, the line `Part of #<issue> (part <k> of <m>).`; the lines under
   it are as today. After it opens, the status stays In progress: read it back, and again after a minute; when it
   reads anything else (board automation), set In progress and read it back. Review is not set. Step 7 (auto-merge,
   with its rules and its two checks) and step 9 (the watch) run as for any pull request. Step 5 writes the CHANGELOG
   entry by its rule (only when none for iteration N exists, so the first part to reach step 5 writes it) and changes
   the spec's status line only in the last part. Step 8 applies only to the last part: a partial earlier part is not
   auto-merged (step 7), files no new story (the rest of the story stays in the open issue, which the later parts
   deliver; the **A story only partly done** bullet is for a story that ends partly done, decision 9), and its final
   message says `Part <k> of <m> of #<issue> is partial; the maintainer decides before the next part.` A partial last
   part is handled by step 8 as today: it files the rest as a new story and closes the issue.
   The last part is opened exactly as a story of one pull request today, with its part title and `Closes #<issue>`,
   and sets Review.
7. **The resume rows.** "The implementation pull requests" keeps the search and keeps, besides those whose
   `closingIssuesReferences` holds the issue, the part pull requests of decision 3 (a `test()` of its own `--jq`, not
   piped). For a split story "The branch" looks for `<git.featurePrefix><N>-p<k>-*` of the part being made (more than
   one: `#<n> has more than one branch of part <k> of iteration <N>: <names, comma-separated>; the maintainer keeps one. Nothing was changed.`),
   and "No artefact" needs no merged part pull request either. The rows, top to bottom (N3 and N5 to N10 as today):

   | # | Found | Resumes at | Then |
   |---|---|---|---|
   | N1 | an open pull request that closes the issue, or for a split story an open part pull request | `Review`, or for a part that is not the last `the open part` | a closing one: as today; a part that is not the last: the scan of decision 5, then In progress set when it is not, read back, again after a minute; step 7 as row N1 today; then step 9 |
   | N2 | a merged pull request that closes the issue, none open; for a split story the merged last part | refused: `#<n>: its pull request #<pr> has merged; its Closes sets Done. Nothing was changed.` | |
   | N2a | a split story, the issue open, parts 1 to k-1 merged, none open | `part <k> of <m>` | In progress set when it is not, read back; N3 on part k's pull requests; then the branch of part k: none, step 2.2 (the take of decision 3) and steps 3 to 9; one, N5 to N9 on it. A merged part above an unmerged one is refused: `#<n>: part <j> of <m> has merged (PR #<pr>) but part <k> has not; the maintainer decides. Nothing was changed.` |
   | N4 | at Review, none of the above | refused, the line as today | (N2a is read first, so a split story at Review with an earlier part merged is resumed there) |

   The resume line names the part: `Resuming #<n> at part <k> of <m>: <what was found>`, with
   `part <k-1> merged (PR #<pr>)` among what was found.
8. **An issue closed after an earlier part.** It is **closed too early** when its state is `CLOSED`
   (`gh issue view <n> --json state --jq .state`), at least one part pull request of it has
   merged, and none whose `<k>` equals its `<m>` has. `/next <n>`, named by number, checks this first, before the
   status refusals of step 1 (`gh pr list --state merged --search "<n> in:title" --limit 50 --json number,title`
   with its own `--jq` for decision 3's title), and then stops, changing nothing:
   `#<n> is closed, but only part <k> of <m> has merged (PR #<pr>); the rest of the story is not done. Fix: gh issue reopen <n>, then /next <n>. Nothing was changed.`
   (`<k>`, `<m>` and `<pr>` of the merged part with the highest `<k>`). It never reopens the issue, sets a status or
   takes a slot itself. Reopening moves the item to In progress through the board's "item reopened" workflow; when the
   item was already archived the maintainer restores it on the board first (said in the `workflow` bullet). Any other
   closed issue is handled as today. An issue that is still **open** but at Done (board automation moved it), with at
   least one part pull request merged and the last part not merged, is not closed too early and is not refused by
   step 1's Done line (`is at Done; nothing is left to do`): the same search runs for it in the same place, and it goes
   to row N2a of decision 7, which sets In progress and reads it back before the next part (none open), or to row N1
   when a part pull request is open.
9. **The rule in the `workflow` skill.** In **Stories and bugs**, the bullet "Every PR closes exactly one story or fixes
   one bug." gains `, except the earlier pull requests of a story delivered in several (below)`. The bullet
   "**A story only partly done**" gains, after "Never leave a half-done issue open or tick criteria that were not
   met.", the sentence `This is for a story that ends partly done; an earlier pull request of a story delivered in several (below) leaves the issue open on purpose, is not a story partly done and files no new story.`
   One new bullet after "A story only partly done" says, in this order: a spec may list the pull requests of its story under
   `## Pull requests` (`scripts/parts.sh --spec` reads it); only the last one says `Closes #<issue>` and sets Review;
   every earlier one says `Part of #<issue>`, carries no closing keyword next to the issue number in its title, body or
   any commit message (GitHub closes on the keyword at the merge, in running prose too, such as "the next pull request
   closes #N"), is checked with `scripts/parts.sh --scan` before it opens, and leaves the story In progress; an issue
   closed after an earlier part is reopened by the maintainer (`gh issue reopen <n>`, then `/next <n>`; an archived item
   restored on the board first). A last sentence applies to every pull request, by `/fix` or by hand: a closing
   keyword stands only next to the issue that pull request closes. **Picking an issue**, rule 1, gains for `/next`
   "a merged part pull request of a story in several pull requests" among the artefacts and "the branches of the part
   being made" for the branch rule. `skills/fix/SKILL.md` does not change: a bug is one pull request.
10. **`/status` finds an issue closed too early.** In `status.awk`, for an item at Done: of the pull requests that
    belong to it (`belongs`, not a spec pull request), the merged part pull requests by their title (decision 3); when
    at least one exists and none has `<k>` equal to its `<m>`, the item's flag is
    `stale: closed after part <k> of <m> (gh issue reopen <n>)` (`<k>` and `<m>` of the merged part with the highest
    `<k>`). Such an item is shown without `--all` and not counted among the hidden Done items. The Flag cell carries it
    in the text form, `--porcelain` (field 7 of an item record) and `--json` (`flag`); no field or key is added. A Done
    item without this flag stays hidden as before. `skills/status/SKILL.md` line 2 says who fixes it: the maintainer,
    with `gh issue reopen <n>`, then `/next <n>` (for an issue still open at Done the reopen does nothing and
    `/next <n>` resumes it through row N2a, decision 8). An item already archived is not on the board listing and is not
    found (Not done).
11. **`/spec` and `/init`.** The spec writer's prompt gains one sentence: "When the story needs more than one pull
    request, add the section `## Pull requests` of the template, one line per pull request in order, the last one
    closing the issue." The form check of "The spec writer" step 4 adds: when the spec has the heading,
    `bash "${CLAUDE_PLUGIN_ROOT}/scripts/parts.sh" --spec <file> --criteria <c>` exits 0 (`<c>` the issue's
    acceptance criteria); exit 1 is a wrong form, with its reason. `/next` step 2.1 runs the same command; exit 1 or 2
    stops with `Stopped: the spec <path> has a "## Pull requests" section /next cannot read: <its standard error on one line>. The status of #<issue> is In progress; no slot was taken.`
    `/init`'s group D becomes 6 rules, `parts` added to the names (`slot`, `room`, `gate`, `validate-config`,
    `status`, `parts`). The derived numbers, counted from **Run permissions** of `skills/init/SKILL.md` as it is on
    `8b88ac3`: A has 15 rules, C 1 and D 5, so the fixed term is 15 + 1 + 5 = 21; B has 21 per slot. **The delta** this
    iteration applies: the fixed term of the count grows by exactly 1 (the one rule of `parts`), the per-slot term does
    not change, so every total grows by 1 and "five scripts" becomes "six scripts". It does not touch the B list.
    - On today's `main` (21 per slot): `21 + 21 × worktrees.slots` becomes `22 + 21 × worktrees.slots`;
      63 rules for 2 slots becomes 64, 105 for 4 becomes 106.
    - After iteration 80 (#204, pull request #425, `docs/specs/iteration-80-spec-in-slot.md`), which makes B 22 per
      slot and the count `21 + 22 × worktrees.slots` (65 for 2, 109 for 4): `22 + 22 × worktrees.slots`, 66 rules for
      2 slots, 110 for 4.

    Iteration 80 and this one change the same sentences; whichever merges second rebases. The implementation reads
    each of these sentences as it stands on `main` when it starts (and again after a rebase) and applies the delta to
    it: fixed term + 1, each stated total + 1, `five` to `six` and `parts` added to the list of script names, the rest
    of the sentence (iteration 80's wording included) kept. The places: `skills/init/SKILL.md` **Run permissions** D
    (`5 rules, for <name> in ...` becomes `6 rules`, `parts` added), its **Count** line (the formula and the two
    totals), and its **Show the exact text** sentence (`the five scripts of nightmill <version>` becomes `the six
    scripts`); `README.md`, the run-permissions list (`**Five scripts** at the plugin's folder, slot, room, gate,
    validate-config and status` becomes `**Six scripts**`, `parts` added) and the sentence after it (`That makes
    21 + 21 × worktrees.slots rules (63 for 2 slots)`, by the delta).
12. **No config key.** The part numbering, the 2 to 9 parts and the keyword list are fixed by GitHub and by this
    spec, not by a project.
13. **The tester, the implementer and the reviewer of a part.** Their prompts, for a split story, take as "the
    acceptance criteria" only those of the part's `<list>`, verbatim, and add one line: `This run makes part <k> of <m> of the story: <what>. The other parts are not yours.`
    The result blocks have one `Criteria` line per criterion of the part. A part whose list is `none` launches no
    tester; the implementer's prompt then has the paragraph "The tester could test no acceptance criterion and wrote no
    test." as today. The code review's prompt names the part's criteria the same way.
14. **The decision record and the fixed flow.** In **The status flow (fixed)** of `skills/workflow/SKILL.md` exactly
    these edits, and no other:
    - the In progress row: the meaning `Being implemented (stories) or fixed (bugs)` becomes
      `Being implemented (stories) or fixed (bugs); a story in several pull requests stays here until its last one opens`,
      and who sets it, `the agent, when it starts`, becomes
      `the agent, when it starts, and again when board automation moved a story in several pull requests on while an earlier part is open or merged`;
    - the Review row: the meaning `A PR is open` becomes `The PR that closes the issue is open (for a story in several pull requests, its last one)`,
      and who sets it, `the agent, when the PR opens`, becomes `the agent, when that PR opens`;
    - the sentence `Board automation may overwrite a status seconds after a PR is linked; after opening a PR set Review again once the link has registered.`
      becomes
      `Board automation may overwrite a status seconds after a PR is linked; after opening a PR that closes the issue set Review again once the link has registered, and after opening an earlier part of a story in several pull requests read In progress back and set it again when it moved (docs/decisions/0005).`
    The flow line, the other six rows and "Bugs skip the spec" stay. The record,
    `docs/decisions/0005-a-story-in-several-pull-requests.md` (0005 the next free number; `docs/decisions/` holds 0001
    to 0004), exactly:

    ```
    # 0005: a story in several pull requests stays In progress until its last one

    Date: 2026-11-29

    Status: accepted by the maintainer's approval of the spec of iteration 82 (#368)

    ## Question

    A story too large for one pull request was closed by its first one: every pull request of /next said
    Closes #<issue> and set Review. The status flow says Review is set "when the PR opens". Which pull request of a
    story in several sets Review, and what status does the story hold between them?

    ## Decision

    - Only the pull request that closes the issue, the last part, says Closes #<issue> and sets Review. Done comes
      from its Closes #N or from the maintainer, as before.
    - Every earlier part says Part of #<issue>, carries no closing keyword next to the issue number, and leaves the
      story In progress. When board automation moves the story on, the agent sets In progress again and reads it
      back.
    - The eight statuses, their order and who sets each do not change; no status or board column is added, and the
      board's own workflows are not changed.

    ## Why

    A board that shows Review or Done while parts are still to come does not show the real state. A new status would
    change the eight; keeping In progress until the last part opens says the truth with the statuses there are.
    ```

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The spec states the pull requests in order and the last; `/next` reads it and knows which it is making | Decisions 1, 2, 3, 11 |
| 2 | A non-final pull request says "Part of #<issue>", no closing keyword in title, body or commits; checked before it opens, a stop line naming the text | Decisions 4, 5, 6 |
| 3 | After a non-final pull request opens, the status stays In progress and is read back | Decisions 6, 14 |
| 4 | Only the last pull request says "Closes #<issue>" and sets Review | Decisions 6, 9, 14 |
| 5 | After a non-final pull request merged, `/next <issue>` carries on with the next part | Decisions 3, 7 (row N2a) |
| 6 | A non-final pull request merged and the issue closed: `/next` and `/status` say so with the one-line fix; `/next` starts no work | Decisions 8, 10 |
| 7 | The rule is in the `workflow` skill, for `/fix` and a hand-written pull request too | Decision 9 |

## Tests

- Criterion 1: `tests/smoke-parts.sh`, section `--spec`: a spec without the section prints `parts 1`; a two-part
  spec prints `parts 2` and both part lines with their lists; a `## Pull requests` inside a fence is ignored; each
  reason of decision 2 (two headings, no part line, a malformed line, numbering 1 3, one part, ten parts, with
  `--criteria 3` a criterion in no part, in two parts and above 3) prints its exact line, exit 1; usage and an
  unreadable file exit 2. `tests/test-spec-template.sh`: the template has `## Pull requests` once, between
  `## Files touched` and `## Risks`, its comment beginning `Optional.`. The lint, section
  `== a story in several pull requests (iteration 82)`: `skills/next/SKILL.md` names `parts.sh" --spec`, the part
  title `Iteration <N>, part <k> of <m>:` and the branch `<git.featurePrefix><N>-p<k>-`; `skills/spec/SKILL.md` names
  `## Pull requests` and `parts.sh" --spec`.
- Criterion 2: `tests/smoke-parts.sh`, section `--scan` (the pure function the issue asks for), with `--issue 12`:
  each of the nine keywords before `#12`, in lower, upper and mixed case, a hit; `Closes: #12`; `fixes acme/widgets#12`;
  `resolves https://github.com/acme/widgets/issues/12`; `closes GH-12`; the running prose `the next pull request
  closes #12 once this one is in` a hit; `closes` at a line's end with `#12` on the next line a hit, reported at the
  keyword's line; no hit for `Part of #12`, `closing #12`, `unclosed #12`, `#12 closes`, `closes #120`,
  `fixes the crash in #12`, `closes #13`; a hit in the title line reported as `the title`, in the body with its line
  number; `--commits` on a throwaway repository with two commits, the keyword in the third line of the second
  commit's message, reported as `commit <hash>, line 3`; `--pr -` with the same title and body on standard input gives
  the same lines as `--pr <file>`; exit codes 0, 1, 2 (no option, an unreadable file, a range git
  rejects). The lint: `skills/next/SKILL.md` has `Part of #<issue>`, `parts.sh" --scan` and the stop line's text
  `must not close it, but`.
- Criterion 3: the lint: `skills/next/SKILL.md` states for a part that is not the last that the status stays In
  progress and is read back (the phrase `the status stays In progress: read it back`). Only the manual check shows the
  board.
- Criterion 4: the lint: `skills/workflow/SKILL.md` has `only the last one says` with `Closes #<issue>` and `Review`
  in the same bullet; `skills/next/SKILL.md` keeps `Closes #<issue>` for the last part; the Review row of
  **The status flow (fixed)** has `The PR that closes the issue is open` and the In progress row
  `stays here until its last one opens` (decision 14); `docs/decisions/0005-a-story-in-several-pull-requests.md`
  exists. The manual check shows it.
- Criterion 5: the lint: `skills/next/SKILL.md` has the row `N2a` and the resume line `Resuming #<n> at part`. The
  manual check runs it.
- Criterion 6: `tests/smoke-status.sh`, a new scenario `tests/fixtures/status/split/`: an item at Done whose merged
  pull request is titled `Iteration 9, part 1 of 2: the scan (#21)` shows the flag
  `stale: closed after part 1 of 2 (gh issue reopen 21)` without `--all`, in the text form, the porcelain and the JSON,
  and the `not shown:` line does not count it; an item at Done with parts 1 and 2 of 2 merged has no flag and stays
  hidden. The lint: `skills/next/SKILL.md` has the line of decision 8 up to `Fix: gh issue reopen <n>, then /next <n>.`,
  and `skills/status/SKILL.md` names `stale: closed after part`.
- Criterion 7: the lint: `skills/workflow/SKILL.md`, **Stories and bugs**, has `Part of #<issue>`, `parts.sh --scan`
  and `a closing keyword stands only next to the issue that pull request closes`. `skills/init/SKILL.md` has
  `6 rules` and `parts` in group D and `the six scripts of nightmill`; `README.md` has `**Six scripts**`. The count
  formula is not pinned, so the pin holds in either merge order with iteration 80.
- The check: `bash tests/check.sh` green, with `smoke-parts.sh` in its step list and `map scripts/parts.*` and
  `map scripts/lib/parts.awk` lines; the new script passes the existing script lints (`test-lint-pipefail.sh`,
  `test-script-modes.sh`, `test-mktemp-template.sh`).
- **The manual check** (`verification.manualCheckText`): in a throwaway project with a board, start
  `claude --plugin-dir <this checkout>`; give an Approved story a spec with `## Pull requests` of two parts; run
  `/next <issue>`: it prints `Part 1 of 2`, takes `feat/<N>-p1-<slug>`, opens a pull request with `Part of #<issue>`
  and the part title, and the status stays In progress (read on the board after a minute). After it merges, the issue
  is still open and In progress; `/next <issue>` prints `Resuming #<issue> at part 2 of 2`, opens the second with
  `Closes #<issue>` and sets Review. Then once: put `the next pull request closes #<issue>` into a commit message of a
  part 1 branch and see the stop line; close the issue after part 1 merged and see the closed line from `/next` and
  the flag from `/status`.

## Files touched

- `scripts/parts.sh` (new): `--spec` and `--scan` of decisions 2 and 4, `set -euo pipefail`, no network, no write.
- `scripts/lib/parts.awk` (new): the section parser and the keyword scan.
- `scripts/lib/status.awk`: the flag of decision 10 and the Done exception of the hidden count.
- `skills/next/SKILL.md`: step 1 (the closed-too-early check, decision 8), step 2.1 and 2.2 (the parts, the branch),
  step 3 and the prompts (decision 13), steps 5 to 8 (decisions 5, 6), step 9 (the scan before a round's push), the
  resume rows and lines (decision 7).
- `skills/workflow/SKILL.md`: **The status flow (fixed)**, the two rows and the sentence of decision 14;
  **Stories and bugs** (the "Every PR closes" bullet, the "A story only partly done" bullet and the new bullet) and
  **Picking an issue** rule 1 (decision 9).
- `docs/decisions/0005-a-story-in-several-pull-requests.md` (new): the record of decision 14, exactly.
- `skills/spec/SKILL.md`: the writer's prompt sentence and the form check (decision 11).
- `skills/status/SKILL.md`: line 2, the new flag and who fixes it.
- `skills/init/SKILL.md`, **Run permissions** (by the delta of decision 11, on the text as it stands on `main`):
  group D (line 264 on `8b88ac3`), `6 rules` with `parts` among the names; the **Count** line (line 270),
  `22 + 21 × worktrees.slots` rules and one directory, 64 rules for 2 slots, 106 for 4 (after iteration 80:
  `22 + 22 × worktrees.slots`, 66 and 110); **Show the exact text** (line 287), `the six scripts of nightmill
  <version>`.
- `templates/spec.md`: the optional `## Pull requests` with its comment
  `<!-- Optional. Only for a story delivered in more than one pull request: one line per pull request, in order, "<k>. <what> (criteria <numbers, comma-separated | none>)"; the last line closes the issue. -->`.
- `tests/smoke-parts.sh` (new); `tests/smoke-status.sh` and `tests/fixtures/status/split/` (new scenario);
  `tests/test-spec-template.sh`; `tests/lint.sh`; `tests/check.sh` (step and map lines).
- `README.md`: a row for `scripts/parts.sh` in the scripts table, a line for `smoke-parts.sh` in the test commands;
  in the run-permissions list (line 154 on `8b88ac3`) `**Six scripts** at the plugin's folder, slot, room, gate,
  validate-config, status and parts`, and the sentence after it (line 158) `That makes
  22 + 21 × worktrees.slots rules (64 for 2 slots)` (after iteration 80: `22 + 22 × worktrees.slots`, 66), both by
  the delta of decision 11.
- `.claude/CLAUDE.md`: `parts` in the Layout line of `scripts`.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 82 (#368): a story can be delivered in several pull requests: the spec lists them under "## Pull requests" (scripts/parts.sh --spec reads it), each but the last says "Part of #<issue>" and is checked for closing keywords in its title, body and commit messages (scripts/parts.sh --scan), the story stays In progress until the last one opens, /next <issue> goes on with the next part after one merged, and /next and /status name an issue closed after an earlier part with the fix gh issue reopen <n>.`

## Risks

- **GitHub's parsing is wider than the scan.** A form the scan does not know would still close the issue. The scan
  errs to the stop side (any owner and repository, a line break between keyword and number, code spans), and
  decision 8 and the `/status` flag catch what slips through, while the board item is not archived.
- **A story resumed after its spec changed the parts.** The part being made comes from merged titles and the current
  spec; a renumbered spec can make `/next` pick a part already delivered under another number. Changing an approved
  spec goes through the maintainer, who sees the parts.
- **The 100 pull requests `/status` reads** and the `in:title` search of `/next` miss a part pull request older than
  that window; the flag is then not shown. A closed issue whose merged part lies outside the 50 results of the search
  is not recognised as closed too early: `/next <n>` gives it the ordinary handling of a closed issue (decision 8,
  "Any other closed issue is handled as today"), without the reopen line.
- **More `/next` text.** The part rules add to a long skill; the lint pins the lines that carry the rule.

## Size estimate

L: about 680 changed lines: the decision record about 30, `scripts/parts.sh` and `scripts/lib/parts.awk` about 220, `tests/smoke-parts.sh` about
170, `status.awk` and the status scenario about 70, `skills/next/SKILL.md` about 70, the other skills, the template, the
lint, `check.sh`, the README, `.claude/CLAUDE.md` and the CHANGELOG about 120.

## Not done

- No new status or board column for a part delivered; the story stays In progress between parts.
- The board's own workflows are not changed; the skills only avoid triggering them.
- No automatic split: the spec writer and the maintainer decide the parts; `/spec` does not propose them by itself.
- `/next` without a number and the driver do not pick a story at In progress, so the next part starts only with
  `/next <issue>`; no flag tells the maintainer an In progress story waits for its next part.
- `/next` and `/status` never reopen an issue; an archived board item is not found by `/status` and is restored by
  the maintainer.
- `/fix` is unchanged (a bug is one pull request) and is not scanned; the rule binds it through the `workflow` skill.
- The spec reviewer's instructions (`agents/spec-reviewer.md`) and `stages.sh`/`history.sh`, which count a story's
  takes by its closing pull request, are not changed.
- No new config key; no change to the slot marker, the porcelain record format or the JSON keys of `/status`.
