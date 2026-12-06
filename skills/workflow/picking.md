## Picking an issue

`/spec` and `/next` pick their issue by one rule and differ only in the status they take: `/spec` takes a
**Ready** story (`board.statuses.ready`), `/next` an **Approved** one (`board.statuses.approved`).

1. **With a number**, take that issue. An epic or a bug is refused (bugs go through `/fix`). Named by number,
   `/spec` also takes Spec and Spec review, and `/next` also takes In progress and Review, but only to finish a story
   whose own artefacts exist: its branch (`<git.specPrefix><N>-*` for `/spec`, `<git.featurePrefix><N>-*` for `/next`,
   N the iteration number; for `/next` also the head of an open pull request that closes the issue), its slot (the
   busy slot holding that branch, `/spec` and `/next`) and its pull requests (open, merged or closed; for `/next` also
   a merged part pull request of a story in several pull requests). A status alone, or a
   milestone alone, is not an artefact; more than one branch of the iteration is refused (for `/next` and a story in
   several pull requests, the branches of the part being made). Any other status is refused
   with one line that names the status found and the skill that takes it, for example
   `#12 is at Approved, not Ready, Spec or Spec review; /next takes it.` At Spec, Spec review, In progress or Review
   without its own artefacts the issue is refused with
   `#<n> is at <status>, but no branch <prefix><N>-*, no slot and no pull request of it exists; nothing to continue. The maintainer moves it back to <Ready | Approved>.`
   A run that is visibly at work is never joined: a slot whose agent is `running` (or a take still `taking`) is
   refused with a line that ends `another run is working on it. Nothing was changed.`, and so is a spec branch
   checked out in another worktree. Every refusal changes nothing. Right after the picking line (rule 3) and before
   the first change, a resumed run prints `Resuming #<n> at <step>: <what was found>` (the branch, the slot with its
   agent state and last report, the pull request, the spec file); a run that starts at Ready or Approved prints none.
2. **Without a number**, list the board (`gh project item-list`, filtered with its own `--jq`; do not pipe it into `python` or `jq`, which the project's permission rule `Bash(gh project:*)` does not cover), keep open issues at the skill's status
   that are not epics and not bugs, and take the highest `board.priorityField` (the order of
   `board.priorities`; an item without a priority ranks last). On a tie ask the `Tie` dialog, as **Asking the
   maintainer** says, one option per tied issue from the listing, in its order (more than 3 tied issues: the
   numbered form):

   ```
   Dialog `Tie`: Which of the <k> tied issues at <status> and <priority> is taken?
   - option `#<a> <title, cut to 4 words>`: the run takes #<a> (one line per tied issue, from the listing, in its order) and prints its picking line. Costs: the other tied issues wait for a later run. Typed: `#<a>`, `<a>`
   ```

   The reason of the picking line stays `highest priority of K <status> stories`, and the record (point `tie`) goes
   on the issue chosen, right after that line (`gh issue comment <n> --body-file <file>`). A driver step always names
   its issue and `/fix all` asks nothing, so the tie has no case of no person beyond those of **Asking the
   maintainer**. The filter takes the status and priority keys from the configured `board.statusField` and
   `board.priorityField` (lower-cased, spaces kept); a listing that returns as many items as its `--limit` gets a
   visible warning that items past it may be missing.
3. **Before the first change** (board, branch, file, slot) print one line:
   `Picking #N "<title>": <status>, <priority>, <reason>`, where the reason is `named by number`,
   `only <status> story` or `highest priority of K <status> stories`. The first change is **The claim** (rule 5).
4. **A resumed run** goes on from the first unfinished step: the first step that left no artefact (what a dead run
   held only in its memory, a result block or a review, counts as not done and runs again). Every step is
   idempotent: a status already set is not set again but read back, an existing branch is switched to, an open pull
   request is reused, and a comment, a CHANGELOG entry or a status line already written is not written twice. The
   tables of where each skill resumes are in "Resuming a story" of `/spec` and of `/next`.
5. **The claim**. `/spec`, `/next`, `/fix` and each bug of `/fix all` claim their issue before the run's first change
   to the board, a branch or a slot: after the gate's point 2 (`gate.sh --issue <n>`) and after every check that
   changes nothing (the resume and its refusals, `/spec`'s free-slot check, `/next`'s check for a body edited after
   the spec comment and its approval check), and before the first status set, milestone, branch or take. A run that ends before its first
   change makes no claim. `<n>` is the issue, `<login>` the login the run works as (`gh api user --jq .login`), and
   `<expected>` the status the picking accepted (Ready or Approved for a fresh run, the status found for a resumed
   one, Ready for every bug). Someone else is any assignee whose login is not `<login>`; an issue assigned to
   `<login>` alone is the run's own, whoever assigned it. The steps, in this order:
   1. **The check before.** `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`. When it
      lists a login other than `<login>`, the issue is refused, changing nothing:
      `#<n> is assigned to <logins, comma-separated>, not to <login>; the maintainer removes that assignee first. Nothing was changed.`
      In `/fix all` this is a skip, not a stop.
   2. **The assignment**, only when `<login>` is not listed: `gh issue edit <n> --add-assignee @me`. When it fails:
      `Stopped: #<n> could not be assigned to <login>: <the first line of gh's message>. Nothing was changed; the status of #<n> is <expected>.`
      When `<login>` is listed already, no edit is made, so a resumed run of the same login passes its own earlier
      claim.
   3. **The re-read.** The same `gh issue view <n> --json assignees --jq '[.assignees[].login] | join(",")'`, then the
      status with one command and no pipe, the key escaped as in the board listing:
      `gh project item-list <project> --owner <owner> --limit 200 --format json --jq '.items[] | select(.content.number == <n>) | .["<board.statusField, lower case>"]'`.
      When either command fails:
      `Stopped: #<n> could not be read back after the assignment: <the first line of gh's message>. The assignment to <login> stays; the status of #<n> is <expected>.`
   4. **The decision.** Go on only when the assignees are exactly `<login>` and the status is `<expected>`. Otherwise,
      when another login is now assigned and this run's step 2 added `<login>`, take it back with
      `gh issue edit <n> --remove-assignee @me`; a failing take-back prints
      `The assignment of #<n> to <login> could not be taken back: <the first line of gh's message>.` first. Then stop
      with `Stopped: #<n> was claimed meanwhile: assignees <logins | none>, status <status>; expected <login> alone at <expected>. <tail>`,
      where the tail is `The assignment to <login> was taken back; nothing else was changed.` (taken back),
      `The assignment to <login> stays; nothing else was changed.` (`<login>` still assigned: no other login, or step 2
      did not add it) or `Nothing else was changed.` (`<login>` not assigned). With no other login assigned the
      assignment is not taken back: a run of the same login that moved the status shares it.
   5. **The claim comment**, once the run knows its slot and branch (each skill names the place):
      `gh issue comment <n> --body "claimed by <session> in slot <s> on <branch>"`. It is skipped when a comment of
      `<login>` whose body is exactly that line exists
      (`gh api repos/<owner>/<repo>/issues/<n>/comments --paginate --jq '.[] | select(.user.login == "<login>") | .body'`),
      so a rerun in the same session, slot and branch posts no second one; a resumed run in a new session posts its
      own. A failing comment prints `The claim comment could not be posted: <the first line of gh's message>.` and the
      run goes on: the assignment is the claim, the comment its record.
      `<session>` is the session id `${CLAUDE_SESSION_ID}`, in full. When that id is empty, or is not one word of only hex digits and hyphens, `<session>` is `unknown`.
      `<s>` is the slot number of `Slot <s> is yours` or of the busy slot that holds the branch; it is `none` without
      slots, and in a resumed run in which no slot holds the branch and none is taken. `<branch>` is the run's branch,
      or in a resumed run the branch found, else the head of the pull request found.

   The claim adds no gate point; a pause, a breach or a room stop after it leaves the assignment as it leaves the
   status and the slot. What is released: `/spec` removes its assignment in step 6, when the spec waits for approval
   (`gh issue edit <issue> --remove-assignee @me`), so that any login may implement it; `/next` and `/fix` keep theirs
   after the pull request opens and merges (the assignee records who delivered it); a stopped run keeps its
   assignment, and a run of another login is refused until the maintainer removes it. A board pick without a number
   that finds its issue assigned to someone else stops with the refusal line of step 1; `/fix all` skips it.

With nothing at the skill's status the skill changes nothing and says so. `/next` then lists the Ready
stories and points to `/spec N`; it never starts a spec itself.

