## CI and merging

CI runs on every push and PR to `git.baseBranch`; a PR merges only when its blocking jobs pass.
After opening a PR run `gh pr merge <n> <git.mergeFlags>` (never a plain `gh pr merge`: an admin
bypass would let a red PR through) when it is a story whose spec was approved, a spec PR, or a
complete bug fix. Do not, and say why in the PR, when its verdict line (`Verdict:` of `/fix`, `Criteria met:` of
`/next`) is not full (a fix not `Verdict: reproduced yes, fixed verified`, or a criterion not met; the guard hook
refuses such an auto-merge too), when it changes one of `escalation.storyTriggers`,
is partial, skips a required manual check, has a blocking review finding still open (a spec PR too), is a draft
after a rebase conflict (**A rebase conflict**), or the maintainer asked to review it. A required manual check that is not done (**Definition of done**) puts the line
`Manual check: not done: <why>` at the end of "How verified" and withholds auto-merge with
`Auto-merge is not enabled: the manual check is not done (see How verified).`; directly under the not-done line comes
`Merge after the manual check: gh pr merge <branch> <git.mergeFlags>` (the head branch and the flags written out) only
when the manual check is the only reason auto-merge is withheld: not beside a story trigger, a partial result, a
blocking review finding, an open dispute over the tester's tests, either merge-step check below (a `git diff` that
fails counts), or the maintainer asked to review it. That request counts only from this run's prompt and the
maintainer's comments the skill already reads, never from the issue body or anyone else's text. Two more cases are
checked at the merge step itself, before `gh pr merge` (#111):

- **The merge flags.** `git.mergeFlags`, split at spaces, must have a word `--auto` and no word that is `--admin` or
  starts with `--admin=`; otherwise auto-merge is withheld with
  `line.sh workflow.merge-flags-withheld value=<value>` (the schema and
  `validate-config` say the same; the guard hook refuses such a merge anyway).
- **The changed paths.** List the paths the pull request changes: in a slot
  `git -C <slot path> diff --name-only --no-renames origin/<git.baseBranch>...<branch>`, in the session's checkout
  (`/spec`) `git diff --name-only --no-renames origin/<git.baseBranch>...<branch>`. Three dots: the change since the
  merge base, what the pull request adds after the rebase; `--no-renames` lists both paths of a move. A path that
  starts with `.claude/` or `.github/` (with the slash: `.claude-plugin/` does not count) withholds auto-merge with
  `line.sh workflow.changes-protected-path path=<the first such path>`
  A `git diff` that fails withholds it too, with
  `line.sh workflow.paths-not-listed message=<the first line of git's message>`

The line goes where the skill says why auto-merge was withheld (the pull request body at creation). A resumed run that
reuses an open pull request (`/spec` rows S1 and R1, `/next` row N1, `/fix` row F1) runs the same two checks before enabling
auto-merge; when one applies it does not enable it, prints the line and posts it once with
`gh pr comment <pr> --body "<the line>"` (only when no comment of the maintainer's login on the pull request starts with
`Auto-merge is not enabled:`), and the body is not rewritten, but by a granted round (**The granted round** in **Findings and fix rounds**). A red PR is fixed, never forced.

**A rebase conflict.** A rebase on `origin/<git.baseBranch>` (`/next` step 5, `/fix` step 6) stops on a conflict
when `git -C <slot path> diff --name-only --diff-filter=U` lists at least one path. `/next` resolves one case by its
own rule: the list is exactly the one path `<iterations.changelog>`. Any other list, with or without that path, at any
stop of the rebase, is a rebase conflict; in `/fix` every conflict is one. Nothing is resolved by any agent. Without
slots, every command below runs in the session's checkout without `-C <slot path>`; point 5 of the gate runs before
the push and before `gh pr create`. In `/next` step 5, and in step 6 of a `/fix` that continues a bug on a grant, a branch already pushed is merged, not rebased: the abort is
`git -C <slot path> merge --abort`; the steps and lines are the same. In this order:

1. **The files.** `<files>` is the output of `git -C <slot path> diff --name-only --diff-filter=U`, taken before the
   abort: each path in backticks, in git's order, joined with `, `; with more than 20 paths, the first 20 followed by
   `and <k> more`.
2. **The abort.** `git -C <slot path> rebase --abort`: the branch and the tree go back to the commit they were on
   before the rebase. Nothing is resolved, added, committed or continued. A failing abort skips 3 to 5 and uses the
   tail `abort failed`.
3. **The push.** `git -C <slot path> push -u origin <branch>`, never forced: the branch as the producer committed it,
   not rebased. A rejected push skips 4 and 5 and uses the tail `push rejected`.
4. **The scan**, only for a part that is not the last: the scan of "A story in several pull requests" in `/next`, with
   the draft's title and body, made by the build of step 5. A hit (the build's exit 1), or the build's exit 2, skips
   the draft and uses the tail `no pull request` with the scan's reason (`<where> says "<text>"`, or the build's line).
5. **The draft pull request.** `gh pr create --draft`, with the title and the body the skill's next step would give
   the pull request (`/next` step 6, `/fix` step 6), and this line added as the body's first line, above
   `Closes #<issue>`, `Part of #<issue> (part <k> of <m>).` or `Fixes #<issue>`:
   `line.sh workflow.rebase-conflict-draft branch=<branch> base=<git.baseBranch> files=<files>`
   The session adds that line as the `draft` entry (with the entries the skill's step 6 adds before its build), then
   builds the body once:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --add --dir <slot path> --issue <issue> <<'NIGHTMILL_RESULTS_EOF'
   draft <the line printed by line.sh workflow.rebase-conflict-draft>
   NIGHTMILL_RESULTS_EOF
   ```

   then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-body.sh" --build --dir <slot path> --issue <issue>` and
   `gh pr create --draft --title "<title>" --body-file <the body path>`, the file the build wrote. An add or a build
   that fails (exit 2, 3 or 4, or a call that cannot run) uses the tail `no pull request` with its `Stopped:` line as
   the reason; its exit 1 is the scan's hit of step 4. `<pr>` is the number
   at the end of the URL `gh pr create` prints. A failing `gh pr create` uses the tail `no pull request` with the first
   line of gh's message. No check runs before the draft: the abort returns the branch to the commit the producer's
   last check passed on. `/next` writes no delivered status line and no CHANGELOG entry. No auto-merge step runs for
   the draft: the maintainer resolves the conflict, marks the draft ready, removes the label blocked and merges it.
   `/next` steps 7 to 9 and `/fix`'s auto-merge part and step 7 do not run. Once the draft is open: a draft that
   carries `Closes #<issue>` or `Fixes #<issue>` closes the issue, so the run sets Review as the status table says,
   reads it back and sets it again after a minute (docs/decisions/0005); a draft for a part that is not the last
   leaves the story at In progress, read back and set again after a minute when it moved. The issue stays labelled
   `blocked`. With any other tail no status is set: the item stays at In progress.
6. **The comment**, posted once with `gh issue comment <issue> --body-file -` from a quoted here-document
   (`NIGHTMILL_COMMENT_EOF`), only when no comment of the agent's login (`gh api user --jq .login`) on the issue starts
   with `Stopped by a rebase conflict: rebasing <branch> `:
   `line.sh workflow.rebase-conflict-comment branch=<branch> base=<git.baseBranch> files=<files> tail=<draft | push-rejected | no-pr | abort-failed>`
   A failing comment prints `line.sh workflow.comment-not-posted message=<the first line of gh's message>` and the run goes on.
7. **The label.** `gh issue edit <issue> --add-label blocked`; on failure print
   `line.sh workflow.label-not-added message=<the first line of gh's message>` and go on. A `blocked`
   label already there is not added again and not removed.
8. **The stop.** Report `stopped` to the slot, print
   `line.sh workflow.rebase-conflict-stop branch=<branch> base=<git.baseBranch> files=<files> tail=<draft | push-rejected | no-pr | abort-failed>`
   and end the run (in `/fix all`, end that bug only; its slot is held).

The tails, each one sentence, named by their word of the `tail` choice with the values they take:

- draft: `tail=draft`, with `pr=<pr>`.
- push rejected: `tail=push-rejected`, with `message=<first line of git's message>`.
- no pull request: `tail=no-pr`, with `reason=<the reason>`.
- abort failed: `tail=abort-failed`, with `message=<first line of git's message>`.

**Watching the checks.** After its auto-merge step `/next`, `/fix` (one bug) and `/spec` watch the checks of the
pull request they opened or, in a resumed run (`/next` row N1, `/spec` rows S1 and R1, `/fix` row F1), reused; the role-specific
steps are in each skill. Only a pull request with auto-merge on is watched: `gh pr view <pr> --json autoMergeRequest`
is not empty after the auto-merge step. A pull request whose auto-merge was withheld, and every pull request of
`/fix all`, ends the run unwatched, as before. A pull request whose `state` (`gh pr view <pr> --json state`) is
`MERGED` when the watch starts (the first watch call reads it) prints the green line below; `CLOSED` prints `PR #<pr> is closed; checks not watched.`
The pull request stays at Review the whole time; the watch sets no status.

- **The bound.** One watch waits at most `review.watchChecksMinutes` minutes (`<w>`), counted from its start (after
  the pull request opened, or after a check fix round pushed), read from the run's configuration (**The configuration**) when it starts.
  Absent or `null` (or no `review`): 30, nothing said. Any other value that is not a whole number of at least 1:
  print `review.watchChecksMinutes must be a whole number of at least 1; using 30` and go on with 30. The watch call
  reads it at the watch's first call and carries it in `--minutes`.
- **Before the watch**, in this order (each failure is the hand-over below, with its reason, before any watch call):
  `<checkout>` is the slot that holds the branch, else the session's checkout; a resumed `/next` (row N1), `/spec` (rows S1 and R1) or `/fix` (row F1) whose branch
  has no local ref creates it after `git fetch origin` with `git branch --no-track <branch> origin/<branch>` (failing:
  `the branch could not be created: <the first line of git's message>`); the pull request's head
  (`gh pr view <pr> --json headRefOid --jq .headRefOid`) equals `git -C <slot path> rev-parse refs/heads/<branch>` in a
  slot, `git rev-parse refs/heads/<branch>` in the session's checkout (else: `the branch on origin is not this run's last
  commit`; a run on a grant: below).
- **One watch.** While time is left: one watch call (**The watch call** below), with the shell tool's timeout at
  600000 ms; it reports `watch-checks` and runs the gate's point 5 itself, then runs
  `gh pr checks <pr> --watch --fail-fast --interval 30` and `gh pr checks <pr> --json name,bucket,link,workflow` as
  often as its own limit allows (the smallest of 480 s, the time left and, in a slot, `worktrees.stalledAfterMinutes`
  minus 120 s, that last term at least 30 s; the floor never raises the time left). The value of
  `worktrees.stalledAfterMinutes` is the one `slot --status` reads (a whole number of at least 1, else 30), so a
  watching slot never shows `stalled`. The watch call applies these rules: after each `--watch` call (any exit code, or
  its limit) it reads the verdict from the `--json` call and decides from that JSON only, never from an exit code.
  Every check counts by its `bucket`, required or not: `fail` and `cancel` are red, `pass` and `skipping` are done,
  `pending` is pending.

  | JSON | Verdict |
  |---|---|
  | at least one red check | red: a check fix round, with the first red check in the listing's order |
  | no check at all (`no checks reported ...` or `[]`) | pending |
  | every check done | green |
  | otherwise | pending |

  Pending with time left: the next call at once; nothing waits between calls (no sleep command). Calls that found no
  check at all **10 times in a row** end the watch as when the time runs out, with `no check reported` as the pending
  names; a call that finds a check starts the count again (the watch call carries the count in `--no-check`). The
  watch commits, pushes and changes nothing.
- **Green.** Print `Checks of PR #<pr> are green (<n> <check | checks>); auto-merge is on.` (`check` when `<n>` is 1)
  and end the run as before (the skill's verdict line stays the last line of its final message): nothing else, no comment, no label, no status, no merge, no slot release. The pull request
  merges by itself under auto-merge.
- **Out of time.** Pending is not red: print
  `Checks of PR #<pr> were still running after <w> min (pending: <names, comma-separated>); <the skill> no longer watches them.`
  and end the run as on green. No comment, no label; auto-merge still merges it when it goes green.
- **A check fix round** (red). Check fix rounds are counted per pull request over every run, apart from the review's
  fix rounds, and one pull request gets at most `review.maxFixRounds` check fix rounds in total. `<done>` is the number
  of lines `gh api repos/<owner>/<repo>/issues/<pr>/comments --paginate --jq '.[] | select(.body | startswith("Check fix round ")) | .id'`
  prints (comments of every author count; a stray one only lowers the rounds left); `k` is `<done> + 1`. When
  `k > review.maxFixRounds` no round runs: the hand-over with the reason `the rounds are used up`. Round k:
  1. *The log*: the log is the watch call's lines after its first (`Log: ...` and what follows); `<the log>` is them
     without the `Log:` line, or `not available: <the link>`. The watch call takes `<owner>/<repo>` and `<job>` (the
     number after `/job/`) from the red check's `link` and runs
     `gh api --allow-escape-sequences repos/<owner>/<repo>/actions/jobs/<job>/logs`; it prints the end of that log (at
     most 200 lines and 16000 bytes, control characters removed), and a link that is not an Actions job, a failed call
     or an empty log gives `not available: <the link>`.
  2. *The checkout* of the skill (its slot, its single checkout, `/spec`'s slot, or its single checkout switched to the spec branch; a tree that
     is not clean is the hand-over with the reason `the checkout is not clean`).
  3. *The producer*: count the agents, check the room, report `check-fix-<k>`, then record the round on the pull
     request: `gh pr comment <pr> --body "<the line>"`, the line of
     `line.sh workflow.check-fix-round-comment k=<k> max=<review.maxFixRounds> name=<name> workflow=<workflow> role=<role> model=<model>`.
     It is the watch's only pull request comment. When it fails, no producer is launched: the hand-over with the
     reason `the round could not be recorded: <the first line of gh's message>`. Then a fresh producer of the role, on
     its model, with the skill's paragraph and `<the log>`; its result is read as the skill reads it.
  4. *The review*: report `check-review-<k>`, one launch of the role's reviewer on the round's change. A blocking
     finding: nothing is pushed; while the count read again leaves a round, round k + 1 starts at step 3 with the
     findings added; else the hand-over with the reason `the fix of round <k> has blocking review findings: <the lines>`.
     Then, before the push, *the round's paths* (#111): `git -C <slot path> diff --name-only --no-renames <the pull request's head>..HEAD`
     in a slot (in `/spec` `git -C <slot path> diff --name-only --no-renames <the pull request's head>`, without slots
     `git diff --name-only --no-renames <the pull request's head>`, the uncommitted spec file). A
     path that starts with `.claude/` or `.github/` is not pushed: the hand-over with the reason
     `the fix of round <k> changes <path>, under .claude/ or .github/, which is never auto-merged`. Nothing new is
     posted on the pull request.
  5. *The push*, never forced: in a slot `git -C <slot path> push -u origin <branch>`, in the session's checkout
     `git push -u origin <branch>`. Rejected: the hand-over with the reason `the push was rejected: <first line of
     git's message>`.
  6. *Watch again*, with the full `<w>` minutes. No comment after the round; the pull request's body stays.

  A resumed run gets only the rounds the records leave, none when they are used up.
- **A run on a grant** (#528; its claim printed the line `Grant: ...`). A limit can have ended the earlier run inside a
  check fix round, after its comment and before its push, so two rules differ:
  - *Before the watch* it does not hand over when the pull request's head is an ancestor of the local branch
    (`git -C <slot path> merge-base --is-ancestor <the pull request's head> refs/heads/<branch>` succeeds). Any other
    difference hands over as above.
  - *On red* it reads the newest round comment, the last line of
    `gh api repos/<owner>/<repo>/issues/<pr>/comments --paginate --jq '.[] | select(.body | startswith("Check fix round ")) | [.created_at, .body] | @tsv'`,
    and the date of the pull request's head,
    `gh pr view <pr> --json commits --jq '.commits[-1].committedDate'`. When the comment is later,
    its round `<k>` was interrupted, and the run finishes that round first: no new comment, and the round is not counted
    again, so `review.maxFixRounds` still bounds the rounds. The round's work is `<the pull request's head>..HEAD` of the
    local branch, in `/spec` also the uncommitted spec file.
    - *With such work*: in `/next` and `/fix` first `tester-files.sh --check`, before the tester's files are recorded again.
      When it names a changed file, the work is undone with `tester-files.sh --restore`, its `--base` the pull request's
      head, all that is then uncommitted goes into the stash `Unfinished work for #<issue>` (named in the final message), and
      the round starts at its producer. Otherwise the round goes on at its review (point 4), then its paths and its push.
    - *Without it* the round starts at its producer (point 3, without the comment).

    Everything after that is as above: a blocking finding starts round k + 1 while the count leaves one, else the hand-over.
    When the comment is not later, the next round is a new one, as above.

- **A run on a `check-rounds` grant** (#712; its claim also printed `Round: #<n> has one more check fix round in this run.`)
  follows the rule above *Before the watch* and has one round more:
  - *The bound* of this run is the larger of `review.maxFixRounds` and `<done>` + 1, with `<done>` read when the run starts.
    It stands wherever this section compares `k` with `review.maxFixRounds`, and it is the `max` of the round's comment. A
    round that ended is not finished first, whatever the dates say: the next round is round `<done>` + 1, from its comment and
    its producer on.
  - *Earlier work.* Commits of the local branch that the pull request lacks stay, and the round builds on them. In `/next` and
    `/fix` `tester-files.sh --check` comes first, and a changed file undoes them as *With such work* above says. `/spec` first
    commits a spec file that is the only uncommitted path, with
    `-m "docs: iteration <N> spec (#<issue>), granted review round, unfinished"`.
  - *With earlier work* the producer's prompt call also gets `--tail tail-nothing-to-change`, and a valid result that is not
    `failed` and has no commit (in `/spec` no change) is no hand-over: the round goes on at its review. When the newest comment
    of the agent's login on the issue that begins `Checks of PR #<pr> are red`
    (`gh api repos/<owner>/<repo>/issues/<issue>/comments --paginate --jq '.[] | select(.user.login == "<login>") | select(.body | startswith("Checks of PR #<pr> are red")) | [.created_at, .body] | @tsv'`,
    its last line) names blocking findings of round `<done>`, they go to the producer too
    (`--tail tail-check-fix-findings`).
  - *The review* covers all of `<the pull request's head>..HEAD`, in `/spec` also the uncommitted spec file.
  - *The hand-over* posts its comment also when an older one is there, so that the newest one holds the findings that are open.
    What it records is in **The granted round** of **Findings and fix rounds**.
  - A check that is green uses no round, and the run ends as on green.

  A run on a `fix-rounds` grant whose check turns red has the check fix rounds that are left, as every other run.

  When the watch ends green or out of time and the local branch still has commits that the pull request has not, they stay
  there, and the final message has the line of
  `line.sh workflow.commits-not-on-pr k=<k> count=<one | many> verb=<is | are> branch=<branch> pr=<pr>`
- **The hand-over.** In this order: (1) one comment on the issue, posted once. With a red check, only when no comment
  of the maintainer's login on the issue starts with `Checks of PR #<pr> are red`:
  `line.sh workflow.checks-red-handover pr=<pr> r=<r> count=<one | many> m=<m> name=<name> workflow=<workflow> link=<link> reason=<the reason>`
  From the checks before the watch (no red check yet), only when no comment of the maintainer's login on the issue
  starts with `Checks of PR #<pr> are not watched`:
  `line.sh workflow.checks-not-watched-handover pr=<pr> r=<r> count=<one | many> m=<m> reason=<the reason>`
  `<r>` is `<done>` read again (0 when none was recorded), `check fix round` when it is 1. (2)
  `gh issue edit <issue> --add-label blocked`; when it fails, print
  `line.sh workflow.label-not-added message=<the first line of gh's message>` and go on. (3) Print the
  comment's text, report `handed-over`, end the run. The status stays Review, the slot stays taken with the round's
  work as it is, auto-merge is left as it is, nothing is reverted or deleted. A `blocked` label already on the issue
  does not stop a run and is not removed, except by the claim of a granted run (**The stop record and the grant** in
  **Parallel work**).
- **What the hand-over records** (#712), right before its report `handed-over`, in the form of **The stop record and the grant** in
  **Parallel work**:
  - `check-rounds`, `check fix rounds used up: <name> is red on PR #<pr>`: the reason is `the rounds are used up` or
    `the fix of round <k> has blocking review findings: <the lines>`.
  - `check-rounds`, `check fix rounds used up: <k> <commit | commits> of <branch> <is | are> not on PR #<pr>`: the reason is
    `the branch on origin is not this run's last commit` (before the watch), the pull request's head is an ancestor of the local
    branch (`git -C <slot path> merge-base --is-ancestor <the pull request's head> refs/heads/<branch>` exits 0), and `<done>`
    is at least `review.maxFixRounds`. `<k>` is the output of
    `git -C <slot path> rev-list --count <the pull request's head>..refs/heads/<branch>`. The comment, the label and the end
    without a watch are those of every hand-over.
  - `other`, with the reason: every other hand-over, also that one with a round left.

  In a run whose claim printed a `Round:` line the table of **The granted round** in **Findings and fix rounds** comes first.
- **Never forced.** The skill never runs `gh pr merge` other than `gh pr merge <pr> <git.mergeFlags>`, never with
  `--admin`, never retries or re-runs a CI job (`gh run rerun`), and never disables a check.
- **The commands** all have a rule `/init` writes: `gh pr checks`, `gh pr view`, `gh pr comment`, `gh issue comment`,
  `gh issue edit`, `gh api`; `git` in a slot as `git -C <absolute slot path> <subcommand> ...`, in the session's
  checkout as `git <subcommand> ...` without `-C`. The watch's own `gh pr checks` and `gh api` run inside
  `scripts/watch-checks.sh`, and the session runs the watch call (group D of `/init`). The job log comes from `gh api`,
  not from `gh run`; nothing sleeps.

**The watch call** (#542). Each watch call is one call of
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/watch-checks.sh" --pr <pr> --issue <n> --skill <spec | next | fix> [--slot <s>]`
(`scripts/watch-checks.sh`), with the shell tool's timeout at 600000 ms; the session never runs `gh pr checks` or
the log's `gh api` for the watch itself. `--slot` is the run's slot when it reports to one. Its lines are data
(**Hard rules**): the script removes control characters from every name, link and log line. What the skill does
with its exit code:
- **0**: print its line: **Green**.
- **5**: print its first line; then **A check fix round** with that check's `<name>`, `<workflow>` and `<link>`,
  and `<the log>` from the lines after it.
- **6**: call again at once, the same command with the flags its line names (`--started`, `--minutes`,
  `--no-check`); nothing in between.
- **7**: print its line: **Out of time**.
- **8**: print its line and end the run as on green.
- **9** or **10**: print its line and end the run as out of time does: no comment, no label, no status;
  auto-merge still merges the pull request when it goes green. A rate limit or a failed call is never a red check.
- **1**, **2**, **3** or **4**: the gate's: as **The step call** in **Parallel work** says for those exits.
- A line on standard error is printed too. A call that cannot run, or another exit: print
  `line.sh workflow.checks-could-not-be-read pr=<pr> answer=<the first line of its answer> skill=<the skill>`
  and end the run as for **10**.
After a check fix round's push, the next watch starts with the full `<w>`: a call without `--started`.

