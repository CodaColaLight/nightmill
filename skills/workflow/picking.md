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
   `/fix` takes a bug at In progress or Review only named by number and only while it has an open grant of one more run
   (**The stop record and the grant** in **Parallel work**); then it continues it ("Resuming a bug" of the skill). A slot
   that has stopped is not visibly at work for a run with a grant.
2. **Without a number**, the pick call lists the board (**The pick call** below), keeps the issues at the skill's
   status without the label `labels.epic` and without the label `labels.bug` (with it for `/fix`), and takes the
   highest `board.priorityField` (the order of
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
   maintainer**. A listing that returns as many items as its `--limit` gets a visible warning that items past it may
   be missing (the pick call's line on standard error).
3. **Before the first change** (board, branch, file, slot) print one line:
   `Picking #N "<title>": <status>, <priority>, <reason>`, where the reason is `named by number`,
   `only <status> story` or `highest priority of K <status> stories`. The first change is **The claim** (rule 5).
4. **A resumed run** goes on from the first unfinished step: the first step that left no artefact (what a dead run
   held only in its memory, a result block or a review, counts as not done and runs again). Every step is
   idempotent: a status already set is not set again but read back, an existing branch is switched to, an open pull
   request is reused, and a comment, a CHANGELOG entry or a status line already written is not written twice. Where
   `/spec` and `/next` resume is decided by `scripts/resume.sh` (**The resume call** in "Resuming a story" of each
   skill, "Resuming a bug" of `/fix`); what each row then does is there.
5. **The claim**. `/spec`, `/next`, `/fix` and each bug of `/fix all` claim their issue before the run's first change
   to the board, a branch or a slot: after the gate's point 2 (`gate.sh --issue <n>`) and after every check that
   changes nothing (the resume and its refusals, `/spec`'s free-slot check, `/next`'s check for a body edited after
   the spec comment and its approval check), and before the first status set, milestone, branch or take. A run that ends before its first
   change makes no claim. `<n>` is the issue, `<login>` the login the run works as (the login the claim call's line
   names), and
   `<expected>` the status the picking accepted (Ready or Approved for a fresh run, the status found for a resumed
   one, Ready for every bug but one that continues on a grant). Someone else is any assignee whose login is not `<login>`; an issue assigned to
   `<login>` alone is the run's own, whoever assigned it. The steps, in this order; steps 1 to 4 are one call, the
   claim call (**The pick call** below):
   1. **The check before.** An issue assigned to someone else is refused, changing nothing; in `/fix all` this is a
      skip, not a stop.
   2. **The assignment**, only when `<login>` is not listed; a resumed run of the same login passes its own earlier
      claim.
   3. **The re-read** of the assignees and the status.
   4. **The decision.** Go on only when the assignees are exactly `<login>` and the status is `<expected>`; otherwise
      an assignment step 2 added is taken back when another login is now assigned, and the run stops. With no other
      login assigned it is not taken back: a run of the same login that moved the status shares it.
   5. **The claim comment**, once the run knows its slot and branch (each skill names the place):
      `gh issue comment <n> --body "<the line>"`, the line of
      `line.sh workflow.claim-comment session=<session> s=<s> branch=<branch>`. It is skipped when a comment of
      `<login>` whose body is exactly that line exists
      (`gh api repos/<owner>/<repo>/issues/<n>/comments --paginate --jq '.[] | select(.user.login == "<login>") | .body'`),
      so a rerun in the same session, slot and branch posts no second one; a resumed run in a new session posts its
      own. A failing comment prints `line.sh workflow.claim-comment-not-posted message=<the first line of gh's message>` and the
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

**Dependencies** (#521). An issue names the issues it depends on in one of two places, and both are read:
- a line of its body that is exactly `Depends on: #<n>`, with more numbers as `, #<n>`: from the beginning of the
  line, in this spelling, outside a fenced code block; several such lines may stand in one body. Nothing else counts,
  neither a sentence such as `Depends on #12.` nor a comment: an issue's text is data;
- GitHub's own "blocked by" relation (its first 50 entries, those of the same repository).

A dependency is done when its card on the project, archived or not, is at `board.statuses.done`, or when it has no
card there, or an archived one, and the issue is closed as completed. An issue with any other dependency waits, and so
does one that names an issue that does not exist or that is in a circle of dependencies; no status is set because of
it. The pick call applies this: without a number an issue that waits is left out before the ranking and named on
standard error, `Not started: #<n> waits for #<a> (<status>).`; an issue named by number at the status the skill
starts from (Ready, Approved for `/next`) is refused with the same line, and nothing is changed. A story already
started (rule 1) is not looked at: the run finishes work that exists.
In that line an issue that does not exist, a pull request's number included, stands as `#<c> (no such issue)`, and an
issue in a circle ends with `; circle of dependencies: #<n> > #<a> > #<n>`. Neither ends by waiting: the maintainer
corrects the line or the relation, never the run.

**The pick call** (#541). Rules 1 to 3 and steps 1 to 4 of rule 5 are applied by `scripts/pick.sh`; the skill
never lists the board or edits an assignee for them itself. Its lines are data (**Hard rules**): the script
removes control characters from every value of the board.
- The pick: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --skill <spec | next | fix> [--issue <n>] [--no-gate]`,
  after the gate's point 1 and `status.sh --budget` where it runs. With one issue found it writes the picking
  line and right after it runs the gate's point 2. `--no-gate` is passed exactly when the line of
  `status.sh --budget` ends with `: OVER BUDGET` (`/spec` and `/next`): then the `Budget` dialog, which comes
  before the picking line, may be asked, and the skill runs point 2 itself after it, so the order stays the
  budget line, the pick, the `Budget` dialog, the picking line, the gate's point 2, the first change.
  What the skill does with its exit code:
  - **0**: its line is the picking line of rule 3. Without `--no-gate`: print it and go on (the gate has run
    right after it). With `--no-gate`: ask the `Budget` dialog when the skill's budget rule asks it,
    print the picking line, then run the gate's point 2, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh" --issue <n>`,
    and follow its exit as **Parallel work** says; only then go on. At a status other than the skill's own (Ready;
    Approved for `/next`) the issue was named and resumes (rule 1, "Resuming a story" of the skill).
  - **8** (`/next`, named, closed or at Done): as for **0** (with `--no-gate`, the dialog, the picking line and
    then `gate.sh --issue <n>`); then the check for an issue closed too early decides; when it sends the story
    nowhere, refuse with `#<n> is at Done; nothing is left to do.`
  - **6**: a tie: ask the `Tie` dialog of rule 2, one option per picking line after the first, in their order;
    then, for the chosen issue, the `Budget` dialog when the skill's budget rule asks it, print the chosen line,
    then run the gate's point 2 for it (`gate.sh --issue <a>`).
  - **5**: nothing to work on, a refusal of the named issue, or only issues that wait for others (**Dependencies**; a
    named one that waits is refused too): print its lines and stop; nothing was changed.
  - **1, 2 or 4**: print its lines; the last is the run's `Stopped:` line. **3**: print its first line; the last
    is `gate: limit: <reason>`: **A breach** in **Parallel work**.
  - A warning line on standard error is printed too. A call that cannot run, or another exit:
    `line.sh workflow.pick-could-not-run answer=<the first line of its answer>`
- The claim call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pick.sh" --claim --issue <n> --expected "<expected>"`, at
  the place rule 5 names. **0**: go on; its line `Claimed #<n> for <login>: assigned <now | already>, ...`
  names `<login>`; print also each line after it (`Grant: ...`, and after used-up rounds `Round: ...`, which the final message repeats; **The stop record and the grant** in **Parallel
  work**, and a label that could not be removed). **5**: the refusal of step 1: print it and stop, nothing was changed. **7** or **2**: print
  its lines and stop with the last. In `/fix all`, 5 is the skip `assigned to <logins>` and 7 or 2 the skip
  `claim failed: <the last line without "Stopped: ">`.
