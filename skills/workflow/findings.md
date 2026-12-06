## Findings and fix rounds

A reviewer role reports its findings in one format, and the producer it reviewed fixes the blocking ones in rounds.

The last message of a reviewer ends with exactly this block:

```
Review: findings | no findings
Blocking: <n>
Advisory: <n>
- blocking <file>:<line> <what is wrong, one line>
- advisory <file>:<line> <what is wrong, one line>
```

`<file>` is relative to the root of the repository and `<line>` is the line after the change; a finding about something
missing (a test that is not there) names the file where it belongs and `-` as the line. `no findings` is an explicit
result, with `Blocking: 0` and `Advisory: 0` and no finding lines. The two counts equal the number of finding lines of
each kind. A reply that is not of this form is no review.

**Blocking** is a finding that breaks something the story promised or the project requires: a criterion without a test
or with only tests that would not fail for a wrong implementation, a tester's test removed, skipped,
loosened or made conditional, a change that does not do what the spec says, work beyond the spec, a violated invariant,
an item of the "Not done" list done anyway, a check that is not green. Everything else is **advisory**. Advisory findings are reported and never
sent back.

**Rounds.** The first review is round 0. While blocking findings remain and fewer than `review.maxFixRounds` fix rounds
have been used, the producer fixes exactly the blocking findings (a new agent of the same role, model and effort, never a
fork), runs the check and commits, and the reviewer runs again. A story is reviewed at most `1 + review.maxFixRounds`
times; with `review.maxFixRounds` at 0 it is reviewed once and nothing is sent back. A reviewer is a fresh agent every
time and never sees the producer's own account of its work.
The check fix rounds after a red check of the open pull request (**Watching the checks** in **CI and merging**) are
counted apart from these, per pull request over every run, and bounded by the same `review.maxFixRounds`.
In `/next` and `/fix` the same rounds also pay for a dispute over a tester's test (the tester answers, then a new
producer runs) and for a round undone because the producer changed the tester's tests: each costs one of
`review.maxFixRounds`, and `Fix rounds used` counts them. A bug that stays in the fast lane of `/fix`
(`review.fastLane`) has no code review, no fix round and no `## Review` section; its pull request says so in its
`Lane:` line. In `/next` and `/fix` a blocking finding of the code reviewer
whose text begins with `test: ` is a test finding, whatever file it names: it goes to the `tester`, the others to the
producer, in the same fix round, which costs one of `review.maxFixRounds` whatever it holds; a test finding the tester
answered `stands:` is not sent to it again, and a round in which the tester answered every test finding `stands:`, added
no file and there is no code finding ends the rounds.

**The pairing.** Before a reviewer is launched, the reviewer's model must rank at least as high as the producer's. A
skill checks it with the validator (`validate-config`) and stops, naming both roles and both models, when the validator
reports `<reviewer> on "<model>" ranks below <producer> on "<model>"`; it never compares ranks itself.

**A review that cannot be had** (the model cannot be used, no valid block, an error) stops the run; it is never read as
"no findings".

**The pull request.** A pull request that went through a review has a section `## Review`, after "How verified", in
this form (the lines are the same for a story and for a bug; `<producer>` is `implementer` or `fixer`):

```
## Review

- Reviewer: codeReviewer role on <model>
- Author: <producer> role on <model>
- Fix rounds used: <r> of <review.maxFixRounds>
- Findings fixed: <n>
- Findings still open: <b> blocking, <a> advisory
```

It is followed by one line per fixed finding, `fixed in round <k>: blocking <file>:<line> <text>`, and one line per open
finding exactly as the reviewer wrote it in its last review, `- blocking <file>:<line> <text>` or
`- advisory <file>:<line> <text>`. `<model>` is the exact string passed as `model` in the Agent call. The findings still
open are those of the last review; the findings fixed are the blocking findings that were sent back in an earlier round
and are not repeated in the last review with the same file and text (the line is not compared). With no findings the
counts are 0 and there are no finding lines. With a blocking finding still open the pull request is opened all the
same, the section says so, and the pull request says
`Auto-merge is not enabled: blocking review findings are still open (see Review).`
Only when an extra round ran (**When the rounds are used up**, below), the section gets one line directly after
`- Fix rounds used: <r> of <review.maxFixRounds>`, exactly `- Extra rounds used: 1 of 1, accepted by the maintainer`;
`Fix rounds used` stays `<m> of <m>`, the extra round is counted on its own line. A blocking finding the extra round
fixed (sent back to it and not repeated in the extra review with the same file and text) gets the line
`fixed in the extra round: blocking <file>:<line> <text>` after the `fixed in round <k>:` lines and is counted in
`Findings fixed`; `Findings still open` and the open finding lines are those of the extra review. A pull request
without an extra round has the section exactly as above.

A spec pull request has the same section with `specReviewer role on <model>` as the reviewer and `specWriter role on
<model>` as the author, after the two lines `Spec for #<issue>.` and `Written by the specWriter role on <model>.` (it
has no "How verified"); when a blocking finding is still open the comment on the issue says so (see `/spec`).

**When the rounds are used up.** After the last review of a run's review rounds, when it has at least one blocking
finding, the session (never the reviewer: the findings format does not change) sorts each blocking finding of that
review, in order. A finding **needs a decision** when one of these holds, checked in this order; its reason is the
first that holds, as printed:

- a. its text names more than one way to resolve it, or asks which, or its fix needs a value, behaviour or design that
  neither the issue, the spec (in `/next` the approved spec, in `/fix` the bug report) nor a decision settles:
  `a choice between designs`;
- b. its fix is one of `escalation.storyTriggers` (in `/fix` also: the fix would make the bug a story):
  `a story trigger: <the trigger, as configured>`;
- c. it says the work, the issue or the spec conflicts with a decision in `iterations.decisionsDir`, with an existing
  spec, with the approved spec, or that the issue is unclear or contradicts itself:
  `a conflict with <the decision's or spec's path, or the issue>`;
- d. it is a test finding (text beginning `test: `) that the tester answered `stands:` in this run:
  `the tester stands by the test`;
- e. its text does not name what to change, neither the missing piece nor the wrong thing and its right form:
  `no concrete fix named`.

Every other blocking finding is **fixable**. A dispute over the tester's tests still open (`## Disputed tests`) counts
as one more finding that needs a decision, with the reason `a dispute over <file>: <test name>`. The run is then in
exactly one case: the **decision case** when at least one finding (or open dispute) needs a decision; the **fixable
case** when every finding is fixable and the fix rounds are used up (`Fix rounds used` equals `review.maxFixRounds`, 0
included). The rounds end short of that with a blocking finding open only by row d, which is the decision case. When
the session cannot tell a finding's kind, it needs a decision (row e or a): a stop is the safe side.

The proposal comes after the pull request is open: the pull request, its `## Review` section, the withheld auto-merge
and (in `/spec`) the issue comment are made exactly as before, in every case; the judgement and the proposal are only
the final message. Whether a person can answer is told once per run, before its first question, as **Asking the
maintainer** says: a run nobody can answer (a driver step, `/fix all`, a headless `claude -p` run outside the driver)
ends with that hand-over and the final message below, word for word, and no dialog or numbered form is printed. With a
person, the fixable case asks the `Extra round` dialog and the decision case the `Finding <i>` dialogs (below). The
round runs on `extra round` (the maintainer's next message in the same session, trimmed and lower-cased, or the
`Extra round` option) in the fixable case, or on a resolution chosen for every decision question in the decision case.
Any other reply is no acceptance: in the fixable case the session prints
`No extra round: PR #<pr> stays as it was opened, with auto-merge off and the findings listed in its Review section.`
and runs nothing of the round (what else that reply asks is the maintainer's own instruction).

There is at most one extra round per pull request. Only the run that ran the review rounds itself (round 0 in this
run) makes a proposal, once, in its final message: `/spec` through "The spec review", `/next` through "The code
review", `/fix` with one bug. No proposal is made by `/fix all`, by a run resumed at an open or merged pull request, or
after an extra round; a later session never gets one for the same pull request. More rounds without asking, or more
than one extra round, are not done.

The final messages. `<r>` is `Fix rounds used`, `<m>` is `review.maxFixRounds`, `<b>` the count of open blocking
findings, `<finding is | findings are>` by `<b>`; `<producer>` is `specWriter`, `implementer` or `fixer`, `<reviewer>`
`specReviewer` or `codeReviewer`, each with the model passed in the run. The fixable case:

```
PR #<pr> is open with auto-merge off: <b> blocking review <finding is | findings are> still open after <r> of <m> fix rounds, and each names a concrete fix. A revision is the next step, not a merge.
Proposed: one extra review round, the <producer> role on <model> and then the <reviewer> role on <model>, to fix:
<one line per open blocking finding: - blocking <file>:<line> <text>>
Answer `extra round` to run it now; any other answer leaves the pull request as it is for the maintainer.
```

The decision case (the `Also open, fixable:` block only when a finding is fixable):

```
PR #<pr> is open with auto-merge off: <b> blocking review <finding is | findings are> still open after <r> of <m> fix rounds, and a decision by the maintainer is needed, so no extra round is proposed.
Decision needed:
<one line per finding that needs a decision: - <file>:<line> <text> (<the reason>)>
Also open, fixable:
<one line per fixable finding: - blocking <file>:<line> <text>>
```

**With a person** (the run held the review rounds, no extra round ran on this pull request, and a person can answer),
the final message is asked further, as **Asking the maintainer** says:

- **The fixable case** asks one question in place of the line ``Answer `extra round` to run it now ...``, the rest of
  the message as above:

  ```
  Dialog `Extra round`: Run one extra review round on PR #<pr>?
  - option `Extra round (Recommended)`: the <producer> role on <model> fixes the <b> blocking findings listed above, then the <reviewer> role on <model> reviews again. Costs: one more producer and one more review, the last round this pull request can have. Typed: `extra round`
  - option `Leave it as it is`: PR #<pr> stays open with auto-merge off and the findings in its Review section, for the maintainer to revise. Costs: nothing now; until the findings are fixed, a revision is the next step, not a merge. Typed: `leave it as it is`
  ```

  `Leave it as it is`, or a reply that chooses no option, prints the `No extra round: ...` line above unchanged.
  The record (point `extra round`) goes on the pull request.
- **The decision case** asks one question per finding that needs a decision (and per open dispute), all in one call,
  more than 4 in calls of 4, after the `Decision needed:` and `Also open, fixable:` blocks above (their first line
  keeps `so no extra round is proposed`: the session proposes none; the answers may run it):

  ```
  Dialog `Finding <i>`: <file>:<line> <text>: how is it resolved?
  - option `<a resolution, 1 to 5 words>`: <what the producer changes>. Costs: <what the change gives up or adds>. Typed: `<the label, lower-cased>`
  - option `<a second resolution>`: <what the producer changes>. Costs: <what the change gives up or adds>. Typed: `<the label, lower-cased>` (only when the finding, the issue, the spec or a decision names a second one)
  - option `Leave it open`: the finding stays open in the Review section, and PR #<pr> waits for the maintainer with auto-merge off. Costs: until someone decides, the pull request waits for a decision, not a merge. Typed: `leave it open`
  ```

  `<i>` counts the findings from 1, `<text>` is cut to 80 characters in the question (in full in the record). The
  resolutions are at most 2, each one a way the finding's text, the issue, the spec or a decision record names; the
  session invents none and recommends none (the decision is the maintainer's). A finding of reason
  `a story trigger:` or `a conflict with <a decision record>` gets no resolution, only `Leave it open`. The record of
  the point (`decisions of the review`) goes on the pull request.

  **The run goes on with the answers.** When every question chose a resolution (by the dialog or typed), each finding
  becomes fixable with the chosen resolution as its fix, and the run runs **the extra review round** of its skill at
  once, with no further question: the answers are its acceptance. The producer gets each such finding as
  `- blocking <file>:<line> <text>` followed by the line
  `  Decided by the maintainer: <label>: <description>`, with the fixable findings of `Also open, fixable:`.
  Everything else of the extra round is as below: fix round `review.maxFixRounds + 1`, the `## Review` line
  `- Extra rounds used: 1 of 1, accepted by the maintainer`, at most one per pull request, the auto-merge step again
  with its rules. When any question chose `Leave it open`, or a reply chose no option, no round runs: the session
  prints
  `No extra round: PR #<pr> stays as it was opened, with auto-merge off; the decisions are recorded on it.`
  and the answers given are recorded all the same.

After an extra round, in a resumed run and in `/fix all`, nothing is asked: the messages of today. With no person,
the final messages above are the last output, word for word.

After an extra round whose review still has a blocking finding, the case is judged again and no new proposal is made:

```
PR #<pr> is open with auto-merge off: <b> blocking review <finding is | findings are> still open after the extra review round. <fixable: Each names a concrete fix; a revision is the next step, not a merge. No further round is proposed. | decision: A decision by the maintainer is needed:>
```

followed, in the decision case, by the `Decision needed:` and `Also open, fixable:` blocks, and in the fixable case by
the finding lines. After an extra round whose review has no blocking finding:
`The extra review round fixed the blocking findings of PR #<pr>; auto-merge is <on | off: <the line that withheld it>>.`
The `<file>:<line> <text>` parts are the reviewer's lines of the last review, as written. No message of a run with an
open blocking finding speaks of a merge other than in `not a merge`. A run resumed at an open pull request that finds
blocking findings open in its body says
`PR #<pr> has blocking review findings still open (see its Review section), so auto-merge is off; this run did not hold the review and proposes no extra round.`

The extra round runs the same cycle as a normal round. It is fix round `review.maxFixRounds + 1` (`<k>`), and it follows
the skill's rules for round `<k>` unchanged: the blocking lines of the last review go to a fresh producer of the same
role, model and effort (in `/next` and `/fix` test findings first to the `tester`, a test finding answered `stands:` not again;
the tester's files guarded and an undone round handled as in any round), the producer runs the check and commits (in
`/spec` the session commits), then one fresh review by the same reviewer role and model with the same prompt (the
pairing is not checked again). The count of agents, the room on the machine and the gate apply at every launch and
before the push, as for any round. A dispute the producer raises in the extra round is not sent to the tester (no round
is left): it stays open. The reports are those of a normal round (`test-finding-<k>`, `fix-round-<k>`, `code-review`;
`/spec` in a slot `fix-round-<k>` and `spec-review`, without slots nothing). The skill says the steps around it (the push, `gh pr edit`, the auto-merge step again). A
round that does not finish (a `Stopped:` line of one of its launches, a `failed` or wrong-form result, an undone round,
a review that cannot be had, a checkout that is not clean, a rejected push or a failed `gh pr edit`) prints the round's
`Stopped:` line when it has one, then
`The extra review round did not finish: <the reason>. PR #<pr> stays as it was opened, with auto-merge off; <the slot <s> | the branch <branch>> keeps the round's work, not pushed.`
(after a rejected push or a failed `gh pr edit` the last part reads `the round's work is pushed` when the push went
through). Nothing is reverted and the status stays; `/next` and `/fix` report `stopped` to the slot. A gate exit 1, 2, 3
or 4 is handled as **The pause and the limits** says, and the line above follows its own line.

An extra round is not a check fix round: it posts no `Check fix round` comment and uses none of them, and a check fix
round never leads to a proposal.

