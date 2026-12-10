# Iteration 116: one command, scripts/resume.sh, says where a run stopped and where it resumes

Status: draft, awaiting approval (#543)

Story #543 of epic #533 (reducing the tokens spent), after #537 (iteration 110, the rare-path files) and next to #540,
#541 and #542 (iterations 113 to 115). Today a run of `/next` at In progress or Review, or of `/spec` at Spec or Spec
review, reads `skills/next/resume.md` or `skills/spec/resume.md` and works out where it resumes from a table of rows
(N1 to N10 with N2a, S1 to S7, R1 to R3) and their bullets. To do that it lists the pull requests, the branches, the
slots, the slot's tree, the commits, the stash and the spec file itself, one call and one judgement after another. A
new script, `scripts/resume.sh`, reads the same evidence in the same order without changing anything (decisions 2 to
4). It prints the resume line, or the line of today's refusal, or a line saying the state is one the table does not
know (decision 6). After that line come the rows that decided, the facts the next step needs (slot, branch, pull
request, part, criterion, stash, spec file) and one line for each piece of evidence it read (decisions 7 and 8). The
skills make one call and keep only what each row then does (decision 10). Files that change: `scripts/resume.sh`
(new), `tests/smoke-resume.sh` (new), `tests/fixtures/resume/` (new), `tests/test-resume-calls.sh` (new),
`skills/next/resume.md`, `skills/next/SKILL.md`, `skills/spec/resume.md`, `skills/spec/SKILL.md`,
`skills/workflow/picking.md`, `skills/init/SKILL.md`, `tests/test-checkpoints.sh`, `tests/test-resume-stuck.sh`,
`tests/test-verdict-lines.sh`, `tests/test-rebase-conflict.sh`, `tests/lint.sh`, `tests/test-script-help.sh`,
`tests/check.sh`, `README.md`, `.claude/CLAUDE.md` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses and who sets each. `scripts/resume.sh` sets no status. The statuses
  that rows N1 and N2a set stay the skill's step calls, unchanged. No decision record changes or is needed.
- **No config key** is added, renamed or removed. The script reads keys that exist, from the base branch's
  configuration (`lib/baseconfig.sh`): `git.baseBranch`, `git.featurePrefix`, `git.specPrefix`, `iterations.specDir`,
  `iterations.specPattern`, `iterations.milestonePattern`, `board.statuses.*`, `github.ghTimeoutSeconds`, and whether
  a `worktrees` object exists. `worktrees.stalledAfterMinutes` is read through `slot.sh --status --porcelain`.
- **The slot marker** is not touched. The script reads the slots only through `slot.sh --status --porcelain` and
  writes no slot file.

**Invariants.** **Generic** holds: the script, the tests and the fixtures name no project; the test projects are
`acme`/`widgets` and the login `agent`. **Fixed flow** holds (above). **Bash only** holds: the script and the new tests
are bash (decision 12), and no PowerShell file is added. **Config-driven** holds: every prefix, pattern, folder and
status comes from the configuration, with the schema's defaults. **Compatible** holds: no marker or key changes, and a
busy line of an older marker with fewer fields is read as `slot.sh` writes it.

**The manual check applies.** `skills/next`, `skills/spec`, `skills/workflow` and `skills/init` change
(`verification.manualCheckPaths` holds `skills`); no file under `agents/` or `hooks/` changes. What to watch: a resumed
run makes `git fetch origin`, then one resume call, and none of the listings of today of its own (no `git
for-each-ref`, no `gh pr list`, no `slot.sh --status --porcelain` for the resume). It prints the call's first line and
then takes the steps of the row the call names. Its steps are at the end of Tests.

**Shells and smoke steps.** `scripts/resume.sh` gets its smoke steps in the new `tests/smoke-resume.sh` (the bench
rule). They run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS and in Git
Bash on Windows weekly and on a release pull request. The change can break bash 3.2 or Git Bash (paths of worktrees,
`git worktree list --porcelain`), so the macOS and Git Bash jobs are run by hand before the merge
(`gh workflow run ci.yml --ref <branch>`).

## Facts this rests on

Read on commit bcc0d1e (main, after the spec of iteration 115); every finding still holds.

- **The text the command replaces.** `skills/next/resume.md`: the bullets "The implementation pull requests", "The
  branch", "The slot" and "No artefact"; the table of a run visibly at work (three lines); the resume line; the table
  N1 to N10 with N2a ("read top to bottom; the first row that matches decides"); "The slot" (N6); "The checkpoint
  resume" (N9: the stash, the verdicts, where); "The tester's files in a resumed code review". `skills/spec/resume.md`:
  the milestone's N, the bullets "The branch" (with the worktree refusal), "The slot", "The tree", "The spec pull
  requests" and "No artefact"; the resume line; the tables S1 to S7 and R1 to R3; the paragraphs on auto-merge, on
  "nothing to do" and on the writer's line.
- **Who points to them.** `skills/next/SKILL.md` step 1 (the bullet "At In progress or Review ..." with its
  **Rare path:** sentence; the claim with the status found) and step 2.2 ("A resumed run takes the slot as 'Resuming a
  story' says"). `skills/spec/SKILL.md` step 1 (the bullet "At Spec or Spec review ..." with its **Rare path:**
  sentence; the free-slot check that a resumed run whose branch a slot holds skips; the claim). Rule 4 of
  `skills/workflow/picking.md` ("The tables of where each skill resumes are in 'Resuming a story' of `/spec` and of
  `/next`"). `/fix` has no resume table: neither its `SKILL.md` nor its reference files name one.
- **The evidence of today.** `git fetch origin`, then `git for-each-ref` of `<prefix><N>-*` (local and `origin/`),
  `gh pr list --state all --search "<issue> in:body" --limit 50 --json ...`, `slot.sh --status --porcelain` (field 3
  the branch, 6 the agent state, 9 the step, 10 the report time; `--status` creates nothing, bug 322), the slot's
  `git status`, `git log origin/<base>..HEAD` (count and subjects), `git stash list` (the stash is shared by every
  worktree of the repository), `git worktree list --porcelain` (`/spec`) and `gh issue view <n> --json milestone`
  (`/spec`). The checkpoint subject is `^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: `
  ("The criteria line", `skills/next/SKILL.md`). A part pull request's title matches
  `^Iteration [0-9]+, part [1-9] of [1-9]: .+ \(#<n>\)$` (`skills/next/parts.md`). A take only takes a free slot whose
  tree is clean (`slot.sh`, the free-slot search), so a tree can be unclean only in a slot that already holds the
  branch.
- **Two readings the table leaves open.** (a) The paragraph "A run that is visibly at work is never joined" stands
  above the table, but its row N5 comes after N1: read only top to bottom, an open pull request would be resumed while
  the slot of its branch is `running`. Rule 1 of `picking.md` says without a row that such a slot "is refused". (b)
  N6 and `/spec`'s slot bullet resume a `done` slot. But a slot that reported `done` less than
  `worktrees.stalledAfterMinutes` ago shows field 6 `running` (`skills/shared/reporting.md`; field 6 is only
  `running`, `stalled` or `unknown`, `scripts/slot.sh`), which the refusal table and picking rule 1 refuse. Decision 5
  follows the refusal for both: a `running` slot is refused at every row and every step, as the refusal table and
  picking rule 1 say; reading (b) is named under Left.
- **Tests that pin today's text**: `tests/test-checkpoints.sh` (three lines in `next/resume.md`: the two resume lines
  with a criterion and the N8 stash refusal), `tests/test-resume-stuck.sh` (the branch pattern of `spec/resume.md`;
  `closingIssuesReferences`, `--status --porcelain` and `slot --abandon <s>` in `next/resume.md`),
  `tests/test-verdict-lines.sh` (the region of row N1 up to `| N2 |`), `tests/test-next-status-line.sh` and
  `tests/test-rebase-conflict.sh` (the line that starts `| N1 |`), `tests/test-step-calls.sh` (the step calls of N1
  and N2a), `tests/test-claim.sh` (the "nothing to do" paragraph of `spec/resume.md`), `tests/lint.sh` (line 2037,
  `pr_need skills/next/resume.md 'Resuming #<n> at part'`) and `tests/test-rare-paths.sh` (each reference file starts
  with `## Resuming a story`). The run permissions are `29 + 25 × worktrees.slots`, group D 9 rules (iteration 114).
- **Iteration 115** (#542, approved, not yet delivered) touches the same text in other places: `skills/next/SKILL.md`
  and `skills/spec/SKILL.md` (the watch of step 9 and step 5, not the resume bullets), `skills/init/SKILL.md` (group D
  and **Count.**), `README.md` (the scripts table, "Run permissions", "Re-running", the test commands),
  `.claude/CLAUDE.md` (Layout), `tests/lint.sh`, `tests/test-script-help.sh`, `tests/test-rebase-conflict.sh`,
  `tests/test-checkpoints.sh` (the count) and `tests/check.sh`. It changes neither `resume.md` file.

## Decisions

1. **The script and its flags.** `scripts/resume.sh`, bash, mode 100755, sourcing `lib/json.sh`, `lib/baseconfig.sh`
   and `lib/gh.sh`. Two forms:

   ```
   resume.sh --skill next --issue <n> --status <status> --spec <file> --criteria <c>
   resume.sh --skill spec --issue <n> --status <status>
   resume.sh -h | --help
   ```

   - The usage line is
     `usage: resume.sh --skill next --issue <n> --status <status> --spec <file> --criteria <c> | --skill spec --issue <n> --status <status>`.
     `-h` or `--help` in any position prints it on standard output and exits 0, before git or gh runs.
   - `--issue <n>`: `^[1-9][0-9]{0,8}$`. `--status <status>`: 1 to 60 bytes, none of them a control character,
     compared exactly: the status of the picking line. `--criteria <c>`: `^[1-9][0-9]{0,3}$`, the count of the
     issue's acceptance criteria (the `<c>` of `parts.sh` in step 2.1). `--spec <file>`: the spec step 2.1 found.
     `--spec` and `--criteria` are required with `--skill next` and refused with `--skill spec`.
   - Every flag at most once. A flag without its value, an unknown word or a broken rule above is a usage error: the
     usage line on standard error, nothing on standard output, exit 2, nothing runs.
   - A status the skill does not resume at is exit 2,
     `Stopped: resume.sh --skill <k> resumes a story at <s1>, <s2> or <s3>, not at <status>. Nothing was changed.`
     (`next`: `board.statuses.inProgress`, `review`, `done`; `spec`: `board.statuses.spec` or `specReview`, written
     `<s1> or <s2>`). Done is accepted for `/next` only for the open issue of a story in several pull requests, which
     the check for an issue closed too early sends on (`parts.md`, unchanged).
   - `N` for `next` is read from the spec's file name: `iterations.specPattern` (default `iteration-<N>-<slug>.md`)
     with `<N>` read as `([0-9]+)`, `<slug>` as `(.+)` and every other byte literal, matched against the whole base
     name. A file that cannot be read, or a name that does not match, is exit 2,
     `Stopped: the spec <path> does not name an iteration by iterations.specPattern (<pattern>). Nothing was changed.`
     `N` for `spec` comes from the issue's milestone (decision 4).

2. **It changes nothing.** The script runs only these, each read-only:
   - git: `for-each-ref`, `log`, `rev-parse`, `symbolic-ref`, `ls-tree`, `stash list`, `worktree list --porcelain`,
     `show` (the base configuration), and `status --porcelain` as `git --no-optional-locks -C <dir> status
     --porcelain --untracked-files=all`, so that no index is rewritten;
   - `bash "<the script's folder>/slot.sh" --status --porcelain` (only with slots) and
     `bash "<the script's folder>/parts.sh" --spec <file> --criteria <c>` (only `next`);
   - gh, through `gh_call` with the time limit `github.ghTimeoutSeconds`: `gh pr list --state all --search "<n>
     in:body" --limit 50 --json number,state,title,headRefName,body,autoMergeRequest,closingIssuesReferences` (for
     `spec` without `closingIssuesReferences`), and `gh issue view <n> --json state,milestone` (for `spec` always, for
     `next` only when decision 3 needs the issue's state). The answers are parsed with `lib/json.awk`, not with
     `--jq`.

   It does not fetch: the session runs `git fetch origin` in the main checkout right before the call, as today's
   bullets did before they read (decision 10), and the script reads the last fetched state. It creates no branch: a
   branch only on `origin` is reported, and the skill creates it before the take, as today. It takes, reports to,
   reaps or frees no slot. It pops or pushes no stash entry. It sets no status, edits no issue or pull request and
   posts no comment. It runs neither `gate.sh` nor `step.sh`. The only file it writes is its temporary folder under
   `${TMPDIR:-/tmp}` (the base configuration and the gh answers), made with `mktemp -d` and removed on exit. It makes at
   most two gh calls and no loop.

3. **`/next`: the evidence, its order and the rows.** The script reads in this order and stops reading as soon as a
   row decides. `<fp>` is `git.featurePrefix` (default `feat/`), `<base>` `git.baseBranch` (default `main`). Every
   refusal line below is today's text, with each placeholder filled in, `<Approved>` the configured name.
   1. **The parts**: `parts.sh --spec <file> --criteria <c>`; `parts 1`, or `parts <m>` with its part lines. Exit 1 or
      2 is exit 2,
      `Stopped: the spec <path> has a "## Pull requests" section /next cannot read: <its standard error on one line>. Nothing was changed.`
   2. **The implementation pull requests**: the answer of the `gh pr list` of decision 2, kept to those whose
      `closingIssuesReferences` holds `<n>` and, with `parts <m>`, those whose title matches the part title of
      `parts.md`. A part pull request's `<k>` and `<m>` come from its title. Its title's `<m>` must be the spec's `<m>`
      (else U8). The last part's pull request counts as a closing one. With `parts <m>`, **the part being made** `<k>` is
      the smallest from 1 to `<m>` with no merged part pull request.
   3. **The rows on the pull requests**, in today's order:
      - **N1**: an open one (more than one open is U1). Its head is the branch `<b>`, whatever its name. A head that
        is neither local nor on `origin` is U4. The visibly-at-work check of step 6 runs on `<b>`, then N1 resumes:
        at `Review` for a closing one, at `the open part` for a part that is not the last.
      - **N2**: none open, a merged closing one (for a split story the merged last part): refused,
        `#<n>: its pull request #<pr> has merged; its Closes sets Done. Nothing was changed.`
      - **N2a** (split story, `<k>` at least 2, none open): first `gh issue view <n> --json state,milestone`. `CLOSED`
        is U5. A merged part `<j>` above `<k>` (the highest such `<j>`) is refused,
        `#<n>: part <j> of <m> has merged (PR #<pr>) but part <k> has not; the maintainer decides. Nothing was changed.`
        Part `<k>`'s pull requests, all closed and none merged, are N3 with that part's pull request. Otherwise the
        branch of part `<k>` (step 4): none resumes at `part <k> of <m>` (the take of step 2.2); one goes on to
        step 6 with the row N2a.
      - **N3**: only closed, unmerged ones (for a split story: those of part `<k>`): refused with the highest number,
        `#<n>: its pull request #<pr> was closed without a merge; the maintainer decides. Nothing was changed.`
      - **N4**: `--status` is `board.statuses.review`: refused,
        `#<n> is at <Review>, but no pull request of it is open; the maintainer decides. Nothing was changed.`
   4. **The branch**: `git for-each-ref --format='%(refname:short)' refs/heads/<fp><N>-* refs/remotes/origin/<fp><N>-*`
      (for a split story `<fp><N>-p<k>-*`). A local branch and its `origin/` twin are one branch, `local` when a local
      one exists, else `origin`. More than one is refused,
      `#<n> has more than one branch of iteration <N>: <names, comma-separated>; the maintainer keeps one. Nothing was changed.`
      or, for a part,
      `#<n> has more than one branch of part <k> of iteration <N>: <names, comma-separated>; the maintainer keeps one. Nothing was changed.`
   5. **N10**: no branch and no implementation pull request (a merged part pull request is one): refused,
      `#<n> is at <status>, but no branch <fp><N>-*, no slot and no pull request of it exists; nothing to continue. The maintainer moves it back to <Approved>.`
   6. **The slot** (with slots only): the busy lines of `slot.sh --status --porcelain` whose field 3 is `<b>`. More
      than one is U2. For the one line, the worktree of `slot-<s>` in `git worktree list --porcelain` must be on
      `refs/heads/<b>` (else U3). Decision 5 says when it is at work: then refused, changing nothing. Otherwise **N6**.
      Without slots there is no slot line, and N6 means the switch of today.
   7. **N7** (a slot holds `<b>`): its tree not clean is refused,
      `Stopped: slot <s> (<b>) of #<n> has uncommitted files from an earlier run: <paths, at most 10, then "and <k> more">. Nothing else was changed; commit, stash or discard them and run /next <n> again.`
      The paths come in the order of `status --porcelain`. A slot the skill will take has a clean tree.
   8. **The commits**: `git log --format=%s origin/<base>..<ref>`, where `<ref>` is the slot's `HEAD`, else the local
      `<b>`, else `origin/<b>`. **The stash**: the entries of `git stash list` whose text after `On <branch>: ` is
      `Tests not yet in a checkpoint of #<n>` in full (string equality).
      - **N8**, no commit: with no entry it resumes at `the tester`. With one or more it is refused,
        `#<n> has a stash entry "Tests not yet in a checkpoint of #<n>" but no commit on its branch; the maintainer pops or drops it. Nothing was changed.`
      - **N9**, commits: with more than one entry it is refused,
        `#<n> has more than one stash entry "Tests not yet in a checkpoint of #<n>"; the maintainer keeps one. Nothing was changed.`
        Otherwise **where**: the run's criteria are 1 to `<c>`, or the part's `<list>` in its order (none for
        `none`). When the last subject (HEAD's) matches the checkpoint subject of Facts with a `<k>` that is a
        criterion of the run, and a criterion follows `<k>` in that order, the run resumes at `criterion <k'> of <c>`,
        `<k'>` the first that follows, whether `<k>` was met or not. Otherwise (no checkpoint, the run's last
        criterion, or a `<k>` that is not one of the run's) it resumes at `the code review`.

   So every row of today is decided by the script except what follows a decision: the take, the switch and the
   branch made from `origin` (N6, N2a), the status that N1 and N2a set, N1's scan, criteria line, comment, auto-merge
   and watch, the pop of the stash entry and its failure (N9), the verdicts that make the run partial and the tester's
   files (N9), and the claim. These stay the session's (decision 9).

4. **`/spec`: the evidence, its order and the rows.** `<sp>` is `git.specPrefix` (default `spec/`).
   1. **N**: `gh issue view <n> --json state,milestone`. N is read from the milestone's title by
      `iterations.milestonePattern` (default `iteration-<N>`, `<N>` as `([0-9]+)`, the whole title). No milestone, or
      no match, means no N: no branch and no spec pull request is the issue's own, so the run goes straight to S7 or
      R3.
   2. **The branch**: as in decision 3 step 4 with `<sp><N>-*`. More than one is refused with the line of today (the
      first of decision 3 step 4). A branch checked out in a worktree of `git worktree list --porcelain` other than the
      session's checkout (`git rev-parse --show-toplevel` of the current directory), and with slots not the slot that
      holds it, is refused,
      `#<n>: <branch> is checked out in <path>; another run may be working there. Switch that checkout away from it and run /spec <n> again. Nothing was changed.`
      With slots the main checkout is such a worktree.
   3. **The slot** (with slots only): as in decision 3 step 6, the three lines of decision 5 with `/spec`.
   4. **The tree** (with slots only, as today: a slot holds the branch): any uncommitted path other than the spec file
      of step 6 is refused,
      `Stopped: slot <s> (<branch>) of #<n> has uncommitted files from an earlier run: <paths, at most 10, then "and <k> more">. Nothing else was changed; commit, stash or discard them and run /spec <n> again.`
      Without slots there is no tree check and no stop: the session's checkout is read only for the spec file of
      step 6.
   5. **The spec pull requests**: the answer of the `gh pr list`, kept to those whose head starts with `<sp><N>-` and
      whose body's first line is `Spec for #<n>.`. More than one open is U1.
   6. **The spec file**: the paths of `git ls-tree -r --name-only <ref> -- <iterations.specDir>` whose base name
      matches `iterations.specPattern` with `<N>` the iteration's number and `<slug>` as `([^/]+)`, joined with the
      matching paths that are uncommitted in the slot that holds the branch, or without slots in the session's
      checkout when it is on the branch (today's S5). More than one is U6. Its state: `uncommitted` when that checkout
      shows it changed or untracked; else `committed` when the subject of the last commit on the branch
      that touches it (`git log -1 --format=%s <ref> -- <path>`) is `docs: iteration <N> spec (#<n>)`; else
      `committed unfinished` when that subject starts with `docs: iteration <N> spec (#<n>), ` and ends with
      `, unfinished`; any other subject is U7.

   At `board.statuses.spec`, top to bottom: **S1** an open spec pull request, at `the pull request`; **S2** a merged
   one and none open, at `Spec review`; **S3** only closed, unmerged ones, refused with the highest number,
   `#<n>: its spec pull request #<pr> was closed without a merge; the maintainer decides. Nothing was changed.`;
   **S4** the branch with the spec file `committed` and the tree clean (with slots, step 4; without slots no tree is
   read), at `the spec review`; **S5** the branch with the spec file `committed unfinished` or `uncommitted`, at
   `the spec writer`, without slots whatever else the session's checkout holds uncommitted; **S6** the branch with no spec file, at
   `the spec writer`; **S7** none of these, refused,
   `#<n> is at <status>, but no branch <sp><N>-* and no pull request of it exists; nothing to continue. The maintainer moves it back to <Ready>.`
   (without N `no branch`). At `board.statuses.specReview`: **R1** an open one, at `the pull request`; **R2** a merged
   one and none open, at `the comment`; **R3** anything else, refused,
   `#<n> is at <Spec review>, but no open or merged spec pull request of it exists; the maintainer decides. Nothing was changed.`
   What R1 and R2 then find to do (the comment, the label, the assignment, "nothing to do") stays the session's.

5. **A run visibly at work is never joined, for every row that uses a branch.** The check of decision 3 step 6
   applies to the branch of N1, N2a and N6 (and of S1 to S6 and R1 and R2). It refuses, in this order, when the slot
   holding the branch has:
   - field 9 `taking`: `#<n>: slot <s> (<b>) is being taken; another run is working on it. Nothing was changed.`
   - field 9 `take-died`: `#<n>: slot <s> (<b>) holds a take that did not finish; free it with slot --abandon <s> and run /<skill> <n> again. Nothing was changed.`
   - field 6 `running`, whatever field 9 holds (`done` included):
     `#<n>: slot <s> (<b>) is running (last report <field 10>, step <field 9>); another run is working on it. Nothing was changed.`

   `stalled` and `unknown` are resumed, whatever the step; a slot whose last step is `done` is resumed once it shows
   `stalled`, as today. The resume line names the state and the last report. The rule is today's refusal table and
   picking rule 1 ("a slot whose agent is `running` (or a take still `taking`) is refused"), with no exception for a
   step (Facts, the two readings).

6. **A state the table does not know** is exit 6 and stops the run, changing nothing:
   `Stopped: #<n> is in a state the resume table of /<skill> does not know: <what>. Nothing was changed; the maintainer decides.`
   Today's tables end in a catch-all row (N10, S7, R3), so a state is unknown only where a row presumes one thing and
   finds several, or finds two pieces of evidence that contradict each other. `<what>` is one of:
   - U1 `<k> pull requests of it are open: #<a>, #<b>` (implementation, part or spec pull requests);
   - U2 `slots <a> and <c> both hold <branch>` (every such slot, joined with `, ` and a last ` and `);
   - U3 `slot <s> holds <b>, but its worktree is on <branch | no branch>`;
   - U4 `pull request #<pr> is open, but its branch <head> is neither local nor on origin`;
   - U5 `the issue is closed, but part <k> of <m> has not merged` (the check for an issue closed too early stops
     before this, so it means that check was skipped);
   - U6 `<b> has <k> spec files of iteration <N>: <paths, comma-separated>`;
   - U7 `the last commit of <path> on <b> is neither "docs: iteration <N> spec (#<n>)" nor an unfinished one`;
   - U8 `pull request #<pr> is part <k> of <m'>, but the spec has <m> parts`.

7. **The output.** Every line goes to standard output, but the usage error (standard error).
   - **Line 1** is the line the skill prints: the resume line (exit 0), a refusal (5), the unknown state (6) or the
     stop (2). The resume line is today's, `Resuming #<n> at <step>: <what was found>.`, with `<step>` as the rows of
     decisions 3 and 4 name it. For a split story it is `Resuming #<n> at part <k> of <m>: ...`, or `Resuming #<n> at part
     <k> of <m>, criterion <k'> of <c>: ...`; at `the open part` it stays that. Without a part it is `Resuming #<n> at
     criterion <k'> of <c>: ...`. `<what was found>` joins with `, `, in this order: `branch <b>` (with `, only on
     origin` when it is `origin`), `slot <s> (<agent state>, last report <time> | no report)` when a slot holds it,
     `part <k-1> merged (PR #<pr>)` (N2a), `pull request #<pr> <open | merged>` or `no pull request`, and for `/spec`
     `spec file <path> <committed | committed unfinished | uncommitted>` (S4, S5). Example:
     `Resuming #112 at the code review: branch feat/44-resume-stuck-issues, slot 2 (stalled, last report 2026-11-08T09:14:02), no pull request.`
   - **Row lines**, `row<TAB><id>`, one per row that decided, in order: for example `N2a`, `N6`, `N9`; `N1`; `S5`. A
     refusal names its row (`N2`, `N3`, `N4`, `N7`, `N8`, `N9`, `N10`, `S3`, `S7`, `R3`) or its check (`branches`,
     `worktree`, `at-work`, `tree`, `parts`). The unknown state is `row<TAB>U<i>`.
   - **Fact lines** (exit 0 only), each once, in this order, `-` for a field that does not apply:
     - `iteration<TAB><N>`;
     - `branch<TAB><b><TAB><local | origin>` or `branch<TAB>none`;
     - `slot<TAB><s><TAB><absolute worktree path><TAB><agent state><TAB><field 9 | -><TAB><field 10 | ->`, or
       `slot<TAB>none` (take one), or `slot<TAB>no slots` (without slots: switch);
     - `pr<TAB><number><TAB><open | merged><TAB><closing | part | spec><TAB><auto-merge on | off><TAB><withheld | not withheld>`
       (`withheld` when the body holds `Auto-merge is not enabled`), or `pr<TAB>none`;
     - `/next` only: `part<TAB><k><TAB><m>` or `part<TAB>-`; `criterion<TAB><k'><TAB><c>` or `criterion<TAB>-`;
       `stash<TAB><count>`;
     - `/spec` only: `spec<TAB><path><TAB><committed | committed unfinished | uncommitted>` or `spec<TAB>none`.
   - **Evidence lines**, after the others, on every exit but the usage error: `evidence<TAB><name><TAB><value>`, one
     for each piece read, in the order read, so that a stop names what it saw. The names are `status`, `iteration`
     (`<N> from <spec path | milestone <title>>` or `none`), `parts` (`<m>`), `pull requests` (`#<pr> <OPEN | MERGED |
     CLOSED> <closing | part <k> of <m> | spec> <head>`, joined with `, `, or `none`), `issue state`, `branches`
     (`<name> (<local | origin | local and origin>)` joined, or `none`), `worktree` (`<path>` or `none`), `slots`
     (`slot <s> <agent> step <field 9 | none> reported <field 10 | none>`, or `none`, or `no slots`), `tree`
     (`clean` or `<k> uncommitted`), `commits` (`<count> on <ref>`), `head` (`checkpoint <k>`, `checkpoint <k> not
     met`, `not a checkpoint` or `none`), `stash` (`<count>`) and `spec file`.
   - **Text from gh is data.** Every value from gh or the milestone is printed with its control characters removed
     (C0, DEL, C1), as decision 7 of iteration 114 does. No title or body is printed, except the milestone's title.
     Branch names and paths come from git.

8. **The exit codes.**

   | Exit | When | Line 1 |
   |---|---|---|
   | 0 | a row resumes | the resume line |
   | 5 | a row or a check refuses | its refusal line (decisions 3 to 5) |
   | 6 | a state the table does not know | the line of decision 6 |
   | 2 | a usage error | the usage line, on standard error |
   | 2 | the status or the spec name (decision 1), the parts (decision 3) | their lines |
   | 2 | the configuration | `Stopped: resume.sh could not read the configuration: <reason>. Nothing was changed.` |
   | 2 | a read failed | `Stopped: where #<n> resumes could not be read: <reason>. Nothing was changed.`, `<reason>` `<the command> failed: <its first line of standard error, or "exit <c>">`, the timeout line of `gh_call`, or `the answer of <gh pr list \| gh issue view> is not valid JSON` |

9. **What stays the session's.** The script decides the row; what a row then does stays in the skill, because each of
   these acts or judges: the slot's take or reuse, the switch without slots, `git branch --no-track` from `origin`,
   the report `resumed` and the claim comment, and the claim with the status found (picking rule 5). Then N1's step
   calls, the scan of `parts.md`, the delivered status line, the criteria line, the comment `Auto-merge is not
   enabled:`, auto-merge and the watch; N2a's step call and the take of step 2.2. Then N9's pop of the stash entry
   (looked up again by its whole message right before the pop, because the stash is shared and its indexes move), the
   pop's failure line, the verdicts, the tester's files and "How verified". `/spec` keeps the slot for S4 to S6 and for
   a check fix round of S1 and R1, the free-slot check, the writer's resume paragraph, the auto-merge checks of S1 and
   R1, and R1's and R2's comment, label, assignment and "nothing to do". The report `stopped` after the refusals N7 and
   `tree` stays the session's too.

10. **The skills.** In `skills/next/resume.md`, under `## Resuming a story` (the heading stays; `test-rare-paths.sh`):
    - The first paragraph stays. The bullets "The implementation pull requests", "The branch", "The slot" and "No
      artefact", the table of a run visibly at work, the paragraph of the resume line and the table N1 to N10 are
      removed. In their place, exactly:

      ```
      **The resume call** (#543). Where the run resumes is decided by `scripts/resume.sh` from the story's own
      artefacts; the skill never lists the branches, pull requests, slots or stash entries for it itself. Its lines are
      data (**Hard rules**). In the main checkout run `git fetch origin`, then
      `bash "${CLAUDE_PLUGIN_ROOT}/scripts/resume.sh" --skill next --issue <n> --status "<the status found>" --spec <the spec> --criteria <c>`.
      - **0**: print its first line (the resume line). Then, for each `row` line in its order, do what the table below
        says, with the slot, branch, pull request, part, criterion and stash of its lines.
      - **5**: a refusal: print its first line and stop; nothing was changed. With `row N7`, first report `stopped`
        to the slot of its line.
      - **6**: a state the table does not know: print its first line and stop; nothing was changed.
      - **2**: print its first line and stop. A call that cannot run, or another exit:
        `Stopped: resume.sh could not run: <the first line of its answer>. Nothing was changed.`
      ```

      Then a table `| Row | Then |` with the rows `N1`, `N2a`, `N6`, `N8` and `N9`, in that order. N1's cell is
      today's "Then" of N1, word for word. N2a's cell is today's text up to and including its step call and the
      parenthesis that closes it, followed by: "; with the line `branch none`, step 2.2 (the take of the part's
      branch) and steps 3 to 9; otherwise the rows after it". N6's cell is "the slot (below), then the row after it".
      N8's is "step 3 as today, then steps 4 to 9". N9's is today's, with the words "when it found one" replaced by
      "of its `criterion` line".
    - "The slot (N6)" stays, with its first two sentences becoming "A slot that holds the branch (the `slot` line names
      it) is reused as it is: no take. With `slot none` the branch is taken with ..." and, before the take, "With
      `branch <b> origin`, first `git branch --no-track <b> origin/<b>`."; with `slot no slots`, "the session's
      checkout is switched to it".
    - "The checkpoint resume": step 1 becomes "**The stash.** With `stash 1`, pop the entry whose whole message is
      `Tests not yet in a checkpoint of #<issue>` ('The checkpoints'), found in `git -C <slot path> stash list` right
      before, with `git -C <slot path> stash pop stash@{<n>}`; when the pop fails, stop with the line of 'The
      checkpoints' (...)", followed by the unchanged sentence on `<tester files>`. The refusal of more than one entry is
      removed (decision 3). Step 2 stays. Step 3 becomes "**Where** is the `criterion` line: with one, the criterion
      launches go on from `<k'>`, with `not known (resumed run)` for the tester's `Criteria` lines; then 'The code
      review' from step 1 and steps 4 to 9. With `criterion -` the run resumes at the code review as today." In the
      paragraph after it, the sentence of the resume line is removed; "How verified" and the line under `Closes` stay.
    - "The tester's files in a resumed code review" stays as it is.

    In `skills/spec/resume.md`, under its heading: the first paragraph keeps its first sentence; the milestone's N goes
    to the script. The bullets "The branch", "The tree", "The spec pull requests" and "No artefact", and the paragraph
    of the resume line, are removed, and **The resume call** of `/next` comes in their place, with `--skill spec --issue
    <n> --status "<the status found>"`, `/spec` for `/next`, and for **5** "With `row tree`, first report `stopped`
    and leave the slot held: the slot and its files are the earlier run's." Of "The slot", what is decided goes (the
    busy line, the three lines, "The three lines of `/next` are in ..."). What is done stays word for word, from "S4,
    S5 and S6 need the slot ..." to "... before its first change.", with "the slot that holds the branch" read from
    the `slot` line, and "With `branch <b> origin`, first `git branch --no-track <b> origin/<b>`, as `/next` does."
    added. The tables become `| Row | Then |` at **Spec** with S1, S2, S4, S5 and S6 and at **Spec review** with R1
    and R2, each cell today's "Then" word for word. "The status is read back, not set again." and the paragraphs after
    the tables stay.

    In `skills/next/SKILL.md` step 1 the bullet "At In progress or Review ..." reads "... step 2.1 reads the status
    back and finds the spec; then make the resume call (**The resume call** in "Resuming a story" below) and go on
    from the rows it names; a refusal there changes nothing." Its **Rare path:** sentence stays. In
    `skills/spec/SKILL.md` step 1 the bullet "At Spec or Spec review, find the story's own artefacts and where it
    resumes ..., print the resume line, and go on from there" becomes "At Spec or Spec review, make the resume call
    (**The resume call** in "Resuming a story" below) and go on from the rows it names; a refusal there changes
    nothing." In
    `skills/workflow/picking.md` rule 4 its last sentence becomes "Where `/spec` and `/next` resume is decided by
    `scripts/resume.sh` (**The resume call** in "Resuming a story" of each skill); what each row then does is there."
    `/fix` does not change.

11. **The run permissions, the README and the layout.** On main as it is (after iteration 114): `/init`'s group D
    becomes 10 rules, with `resume` after `pick`; **Count.** becomes `30 + 25 × worktrees.slots` rules and one
    directory, 80 rules for 2 slots and 130 for 4; "the nine scripts of nightmill" becomes "the ten scripts of
    nightmill". When iteration 115 has merged first, the numbers move one further: 11 rules, `resume` after
    `watch-checks`, `31 + 25 × worktrees.slots`, 81 and 131, "the eleven scripts". The README gets a row after
    `scripts/pick.sh` (or after `scripts/watch-checks.sh` when it exists),
    `| scripts/resume.sh | Read-only: where a run of /next or /spec resumes. From the story's pull requests, branch, slot, tree, commits, stash and spec file it prints the resume line, a refusal or a state the table does not know, the rows that decided, the facts of the next step and the evidence it read. Changes nothing. |`;
    "Run permissions" gets `**Ten scripts**` (or `**Eleven scripts**`) with `resume` and the count of above. The
    "Re-running" bullet adds "Until `/init` runs again after the upgrade to the version of iteration 116, every resume
    call prompts in an interactive session and is denied in a headless run, where the skill stops with
    `Stopped: resume.sh could not run: ...` before any change." The test commands add
    `bash tests/smoke-resume.sh   # resume.sh: where a run resumes, against a fake gh, changing nothing`.
    `.claude/CLAUDE.md` adds `resume` to the scripts line of "Layout".

12. **Portability.** `scripts/resume.sh` and the new tests run under `set -uo pipefail` and use no associative array,
    no `mapfile` and no `${x,,}`. `awk` runs without GNU extensions and with `LC_ALL=C`. `[[ =~ ]]` takes only
    patterns bash 3.2 reads. A pattern from the configuration is matched as text, with each byte that is not `<N>` or
    `<slug>` escaped, never as a regular expression of its own. A `\r` is stripped from every line gh or git prints.
    Every gh call goes through `gh_call`. `mktemp -d` takes a template under `${TMPDIR:-/tmp}`, removed on exit. Paths
    from `git worktree list --porcelain` are compared in the form git prints (`C:/...` under Git Bash), and the slot's
    path is that form.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command takes an issue and prints the step to resume from, with the slot, the branch and the pull request it found | Decisions 1, 7 and 8 |
| 2 | It decides from the same evidence as the table of today and names the evidence | Decisions 3, 4 and 5 (the evidence and the rows), 7 (the row and evidence lines) |
| 3 | It changes nothing | Decision 2 |
| 4 | A state the table does not know is reported as such, and the run stops | Decisions 6 and 8; decision 10 (exit 6 stops the skill) |
| 5 | The skills call it and no longer carry the table | Decisions 9, 10 and 11 |

## Tests

**`tests/smoke-resume.sh`** (new), with `tests/fixtures/resume/`. It runs `scripts/resume.sh` in a throwaway project:
a bare `origin.git`, a main checkout with `.claude/nightmill.json` committed, pushed and set as `origin/HEAD`, `github`
`acme`/`widgets`, the default prefixes, patterns and statuses, `worktrees` with `slots` 2 and a root in the temporary
folder, the slots made with `git worktree add`, and their markers written with `json_marker_report` of `lib/json.sh`
(`NIGHTMILL_NOW` fixes the agent state). A copy without `worktrees` covers the cases without slots. A fake `gh` in
`$tmp/bin` logs with `tests/fake-gh.sh`. It answers `pr list` with the fixture `FAKE_PRS` and `issue view` with
`FAKE_ISSUE`, and `FAKE_FAIL=<word>` (or `FAKE_SLEEP`, past `github.ghTimeoutSeconds`) makes that call fail. A `git`
shim on the `PATH` logs each call's arguments and runs the real git. Fixtures: pull request lists (a closing one open,
merged, closed; parts 1 and 2 of 3 merged, part 2 open, part 3 merged above an unmerged part 2, part 2 closed, two open,
a title `part 1 of 2` against a spec of 3 parts; spec pull requests open, merged, closed, two open, one with a body
whose first line is not `Spec for #<n>.`), issues (open, closed, milestone `iteration-12`, none, another title), specs
of one and of three parts, and `expected-*.txt` whole outputs. Each step checks the exit code, the whole standard
output and the gh log:

1. `-h` and `--help`, first and last: the usage line, exit 0, no git or gh call. Usage errors, each exit 2 with the
   usage line on standard error and an empty log: no `--skill`; `--skill fix`; `--issue 0`; `--skill next` without
   `--spec` or without `--criteria`; `--skill spec --spec x`; `--criteria 0`; a flag twice; an unknown flag. The
   status `Approved` → exit 2 and its line; a spec named `notes.md` → exit 2 and its line.
2. `/next`, one pull request (criteria 1 and 2): N1 at `Review` with slot 1 stalled (the example's form of the line,
   `row N1`, the `pr` line `open closing off not withheld`, and the `withheld` line with a body that has `Auto-merge is not
   enabled`); N2, N3 (the highest number) and N4 refused with their lines; N10 with its line, filled in.
3. `/next`, a story in three parts: the open part 2 → `the open part`, `part 2 3`; parts 1 merged, no part-2 branch →
   `Resuming #<n> at part 2 of 3: part 1 merged (PR #<pr>), no pull request.`, `row N2a`, `branch none`; with a part-2
   branch and no slot → `row N2a`, `row N6`, `row N8`, `slot none`; part 3 merged above part 2 → the refusal; part 2
   closed only → N3 with part 2's pull request; the merged last part → N2; two branches of part 2 → their line.
4. The slot (decision 5): `taking`, `take-died` and `running` (step `code-review`) → exit 5 with each line. `running`
   with step `done` → exit 5, the `running` line with `step done`. `stalled` with step `done` → resumed. N1 with its
   branch's slot `running` → refused. Stalled, unknown (`no report`) → resumed with the state in the line. A branch only on `origin` → `, only on origin` and `branch <b> origin`. Without slots →
   `slot no slots`, no `slot.sh` call in the shim's log.
5. N7: a held slot with 12 uncommitted paths → the line with 10 paths and `and 2 more`, `row N7`.
6. N8: no commit → `the tester`, `stash 0`; with one stash entry of the issue → the refusal; an entry of another issue
   (`#<n>0`) is not counted.
7. N9 (criterion 2, where): no checkpoint → `the code review`; HEAD `Iteration 12: criterion 2 of 4: ...` →
   `criterion 3 of 4` in the line and `criterion 3 4`; `criterion 2 of 4 not met` → `criterion 3`; HEAD on criterion 4
   → `the code review`; HEAD on criterion 9 → `the code review`; a part whose list is `2,4` with HEAD on 2 →
   `part <k> of 3, criterion 4 of 4`; two stash entries → the refusal; one → `stash 1`.
8. Two branches of iteration N → the line with both names, comma-separated.
9. Unknown states (criterion 4): U1 to U8 each → exit 6, its line exactly, `row U<i>`, and the evidence lines read
   up to it.
10. `/spec` (criteria 1 and 2): S1, S2, S3, S4 (subject `docs: iteration 12 spec (#7)`), S5 (`..., unfinished`; `...,
    check fix round 1, unfinished`; uncommitted in the slot, the only uncommitted path; without slots uncommitted in
    the session's checkout together with one other uncommitted path → S5, exit 0, no `row tree`), S6, S7 (with N and
    without: `no branch`), R1, R2 and R3, each with its line. A pull request whose body does not start `Spec for #7.`
    is not counted. The worktree refusal: the branch checked out in the main checkout with slots, and in a third
    worktree without slots. The tree stop, with slots only: the spec file and one other path in the slot. The slot's
    three refusals with `/spec`.
11. The evidence (criterion 2): for N9 and for S5 the evidence lines exactly, in the order of decisions 3, 4 and 7;
    for a refusal at N3 none after `pull requests`.
12. Read failures: `FAKE_FAIL=pr` → exit 2, `... could not read: gh pr list failed: fake gh: boom. Nothing was
    changed.`; the time limit → the timeout line of `gh_call`; an answer that is not JSON; a spec whose
    `## Pull requests` section breaks a rule → the parts line.
13. **It changes nothing** (criterion 3), for every case of steps 2 to 12: a snapshot before and after each call is the
    same. It holds `git for-each-ref` of every ref (`refs/stash` and `refs/remotes` included), `git stash list`, `git
    worktree list --porcelain`, `git status --porcelain` of the main checkout and of each slot, the `cksum` of each
    worktree's index and of each file under `<root>/.slots`, and the list of `$TMPDIR` but for the script's own
    folder, which is gone after the call. The gh log holds only `pr list` and `issue view`, at most two calls. The git
    shim's log holds only the subcommands of decision 2 (and `-C`, `--no-optional-locks` before them), and never
    `fetch`, `switch`, `checkout`, `branch`, `stash pop`, `stash push`, `stash drop`, `commit`, `push`, `reset`, `worktree
    add` or `worktree remove`.
14. Control characters: a milestone title with `\u001b[31m` and `\u0007` → the evidence line without them.

**`tests/test-resume-calls.sh`** (new, criterion 5, a text guard on the repository), each check with a break case on
a copy in a temporary folder:
(1) `skills/next/resume.md` and `skills/spec/resume.md` hold **The resume call** with
`scripts/resume.sh" --skill next --issue <n> --status "` (or `--skill spec`), the bullets **0**, **5**, **6** and
**2**, and `git fetch origin` before the call.
(2) Neither holds `| Found | Resumes at |`, `git for-each-ref`, `closingIssuesReferences`, `--status --porcelain`,
`Resuming #<n> at`, `has more than one branch of`, `was closed without a merge`, `but no commit on its branch`,
`has more than one stash entry` or `nothing to continue`.
(3) The `| Row | Then |` tables hold exactly the rows N1, N2a, N6, N8, N9 and S1, S2, S4, S5, S6, R1, R2, in that order.
(4) `skills/next/SKILL.md` and `skills/spec/SKILL.md` name **The resume call** in their step-1 bullet, and
`skills/workflow/picking.md` rule 4 names `scripts/resume.sh`.
(5) `scripts/resume.sh` holds none of `git fetch`, `git switch`, `git branch `, `stash pop`, `stash push`,
`git commit`, `git push`, `pr create`, `pr edit`, `pr comment`, `pr merge`, `issue edit`, `issue comment`, `--take`,
`--report`, `--reap`, `--release`, `--abandon`, `step.sh` or `gate.sh`.

**Pins that move**: `tests/test-checkpoints.sh` (its three lines of `next/resume.md` are checked in
`scripts/resume.sh` and in smoke-resume step 7 instead); `tests/test-resume-stuck.sh` (`'<git.specPrefix><N>-*'` and
`closingIssuesReferences`, `--status --porcelain`, `slot --abandon <s>` move to `scripts/resume.sh`, as
`<sp><N>-*`-forming code and the literal texts; the `SKILL.md` pins stay); `tests/test-verdict-lines.sh` (the region of
N1 ends at `| N2a |`); `tests/lint.sh` (`pr_need skills/next/resume.md 'Resuming #<n> at part'` becomes
`pr_need scripts/resume.sh 'at part '`; `10 rules`, `the ten scripts of nightmill`, `**Ten scripts**` and `resume` in
group D, or the eleven of decision 11); `tests/test-rebase-conflict.sh` and `tests/test-checkpoints.sh`
(`30 + 25 × worktrees.slots`, or 31); `tests/test-script-help.sh` (`resume`); `tests/check.sh` (`add bash
smoke-resume.sh`, `add bash test-resume-calls.sh`, `map scripts/resume.*
smoke-resume.sh,test-resume-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh`,
`map tests/fixtures/resume/* smoke-resume.sh`, `test-resume-calls.sh` added to the maps of `skills/next/*`,
`skills/spec/*` and `skills/workflow/*`, and `smoke-resume.sh` to those of `scripts/slot.*`, `scripts/parts.*`,
`scripts/lib/*` and `tests/fake-gh.sh`). `tests/test-next-status-line.sh`, `tests/test-rebase-conflict.sh` (its N1
line), `tests/test-step-calls.sh`, `tests/test-claim.sh` and `tests/test-rare-paths.sh` pass unchanged: the N1 and N2a
cells keep their text, the "nothing to do" paragraph stays, and each file keeps its heading.

- Criterion 1: smoke-resume steps 1 to 8 and 10 (the resume line and the `slot`, `branch` and `pr` lines).
- Criterion 2: smoke-resume steps 2 to 11 (every row of today from its evidence, and the evidence lines).
- Criterion 3: smoke-resume step 13; test-resume-calls (5).
- Criterion 4: smoke-resume step 9; test-resume-calls (1) (the bullet **6** stops). That the session stops on it is
  shown by the manual check.
- Criterion 5: test-resume-calls (1) to (4), the moved pins, `bash tests/check.sh` green. Only the manual check shows
  that a run makes the call in place of its own listings.

**The manual check** (`verification.manualCheckText`), after `/init` has run again with this checkout, in a scratch
project on a board of its own, from another folder with `claude --plugin-dir <this checkout>` (decision record 0003).
After each run read the session's transcript for its Bash calls:

1. **`/nightmill:next <n>`** on a story at In progress whose run was stopped after its first checkpoint: `git fetch
   origin`, one resume call, the printed `Resuming #<n> at criterion 2 of <c>: ...`, the slot reused, and none of `git
   for-each-ref`, `gh pr list` or `slot.sh --status --porcelain` of the session's own before the claim.
2. **`/nightmill:next <n>`** at Review with its pull request open: the resume call, then N1's steps (the step call of
   Review, the criteria line, the watch).
3. **A refusal**: the same story with its slot reported `running` a minute ago: the line `... is running ...`, nothing
   changed, no claim.
4. **An unknown state**: two open pull requests that close the issue: the `Stopped: ... does not know: 2 pull requests
   of it are open: ...` line, and the run stops without a claim, a take or a status.
5. **`/nightmill:spec <n>`** at Spec with an unfinished spec committed on its branch: the resume call, `Resuming #<n>
   at the spec writer: ..., spec file <path> committed unfinished.`, then the writer with its resume paragraph.

## Files touched

- `scripts/resume.sh` (new): decisions 1 to 8 and 12. Implementer.
- `skills/next/resume.md`, `skills/next/SKILL.md`, `skills/spec/resume.md`, `skills/spec/SKILL.md`,
  `skills/workflow/picking.md`: decisions 9 and 10. Implementer.
- `skills/init/SKILL.md`, `README.md`, `.claude/CLAUDE.md`: decision 11. Implementer.
- `tests/smoke-resume.sh`, `tests/fixtures/resume/` (new): Tests. Tester.
- `tests/test-resume-calls.sh` (new): Tests. Tester.
- `tests/test-checkpoints.sh`, `tests/test-resume-stuck.sh`, `tests/test-verdict-lines.sh`,
  `tests/test-rebase-conflict.sh`, `tests/lint.sh`, `tests/test-script-help.sh`, `tests/check.sh`: the pins. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly (with `31 + 25` when iteration 115 merged
  first):

  ```
  - Iteration 116 (#543): one command says where a run stopped and where it resumes: scripts/resume.sh --skill next --issue <n> --status <s> --spec <file> --criteria <c> (or --skill spec --issue <n> --status <s>) reads the story's pull requests, branch, slot, tree, commits, stash and spec file in the order of today's resume tables, changing nothing (no fetch, no take, no branch, no stash pop), and prints the resume line or today's refusal, the rows that decided, the slot, branch, pull request, part, criterion, stash and spec file of the next step, and one evidence line per piece it read; a state the tables do not know (two open pull requests, a branch held by two slots, a slot on another branch, ...) is exit 6 and stops the run. A slot visibly at work (running, taking or take-died) is refused for every row that uses its branch. /next and /spec make the call after git fetch origin and keep only what each row then does; their resume files no longer carry the tables. /init's run permissions name the script (30 + 25 per slot rules). tests/smoke-resume.sh tests every row against a fake gh and proves that nothing changes; tests/test-resume-calls.sh fails when a skill carries the table again.
  ```

## Risks

- **Two readings are now one** (decision 5). An open pull request whose slot is `running` is refused, where a run
  reading the table only top to bottom resumed it; a slot whose last step is `done` is refused while it still shows
  `running`, as the refusal table says. Both are named under Left for the maintainer. Smoke-resume step 4 pins them, so
  another ruling changes one line of the script and one step.
- **A stale fetch.** The script reads the last fetched state. A skill that left out `git fetch origin` would decide
  from old remote refs. The call's paragraph puts the fetch right before it, test-resume-calls (1) pins that, and
  `gh pr list` is always live.
- **The stash moves.** The count is read by the script and the entry is popped later by the session. Another run may
  push or pop entries in between (the stash is shared). That is why the session looks the entry up again by its whole
  message right before the pop (decision 9), as today.
- **Not yet allowed.** Until `/init` runs again, every resume call prompts in an interactive run and is denied in a
  headless one, which stops before any change. The README's "Re-running" bullet and the changelog say so.
- **The merge order with iteration 115.** Both change group D, **Count.**, the README's scripts table and the lint's
  counts. The second to merge rebases and takes the numbers of decision 11.
- **The pull request touches `.claude/CLAUDE.md`**, so auto-merge is withheld and the maintainer merges it, after the
  manual check and the macOS and Git Bash jobs.

## Size estimate

L: `scripts/resume.sh` about 480 lines; `tests/smoke-resume.sh` about 520 and its fixtures about 160;
`tests/test-resume-calls.sh` about 110; the two `resume.md` files about 150 changed (about 90 removed from
`next/resume.md` and 60 from `spec/resume.md`, the call's paragraph added twice); the two `SKILL.md`, `picking.md`
and `init` about 20; the pins, `README.md`, `.claude/CLAUDE.md` and `tests/check.sh` about 45; the changelog 1. That is
about 1,490 changed lines, in one pull request. The skills call a script that must ship in the same version, and the
pins of `resume.md` move with the text. A split would leave the skills carrying a table whose script is there but
unused, or calling one that is not there yet.

## Not done

- **When a run may resume does not change** (the story's Out of scope): the statuses accepted, the rows and their
  order, the refusal table of a run visibly at work, the tree check of `/spec` (with slots only) and every refusal text
  stay today's. Decision 5 follows today's refusal table where the text reads two ways, and decision 6 says what the
  table does not know.
- **What a row then does** stays the session's (decision 9): the take, the claim, the status, the pop, the scan, the
  watch, the writer's resume paragraph, R1's and R2's "nothing to do".
- **The check for an issue closed too early** (`parts.md`) and the approval and edit checks of `/next` stay where they
  are, before the resume call.
- **`/fix`** has no resume table and does not change. The driver does not call the script.
- **The open stories on resuming, #283, #284, #285 and #287**, are not done here. The epic names this command as where
  they would land; each changes the script and its smoke step when it is specified.
- **The tester's files of a resumed code review** stay as they are: the script does not list the test paths of the
  branch's diff.
- **No fetch inside the script**, no warning at 50 pull requests, and no eval case.

## Left

- **Decision 5 follows the refusal table where the text reads two ways** (Facts): an open pull request whose slot is
  `running` is refused, not joined; a slot whose last step is `done` is refused while it shows `running`. The
  maintainer may rule otherwise at approval; it is one rule of the script.
- **A possible follow-up story: a `done` slot within the threshold.** N6 (`skills/next/resume.md`, "the branch, in a
  stalled, unknown or `done` slot") and the slot bullet of `skills/spec/resume.md` ("A `stalled`, `unknown` or `done`
  slot is reused") resume a `done` slot, but field 6 is only `running`, `stalled` or `unknown` (`scripts/slot.sh`,
  `--status`), a slot that reported `done` shows `running` until `worktrees.stalledAfterMinutes` has passed
  (`skills/shared/reporting.md`), and the refusal table (`skills/next/resume.md`, field 6 `running`) and picking rule
  1 (`skills/workflow/picking.md`) refuse every `running` slot. So a run stopped after its last report `done` (for
  example at N1 after the watch) cannot be resumed until the threshold passes, and the word `done` in N6 is reached
  only as `stalled`. Whether a `done` step should be resumed at once is a change to when a run may resume, so it is
  not done here; the maintainer may file it as a story.
- **The unknown states U1 to U8** (decision 6) are the contradictions the writer found where a row presumes one thing.
  Today the session judged each of them unwritten, so they are new stops. The maintainer may add or drop one.
- **Today's lines without a fixed text** get one here: the resume line's items when no slot holds the branch (no
  item) and N2a without a branch (`part <k-1> merged (PR #<pr>), no pull request`); the highest number in the N3 and
  S3 lines when several pull requests are closed; and the stops of decisions 1 and 8. An earlier draft added a `/spec`
  tree stop without slots; it was removed, because today's tree check is with slots only and a new stop would change
  when a run may resume.
