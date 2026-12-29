# Iteration 150: a task stopped by its fix rounds or check rounds gets one more run from a button on the page

Status: delivered in iteration 150 (PR #727)

Story #712, epic #518. Iteration 148 gives a task stopped by its cost, time or turn limit a button for one more run. This
iteration adds the tasks whose fix rounds or check rounds are used up. Such a stop is recorded with a word of its own, the page
shows the button for it, and the granted run does exactly one more round: it fixes the open findings, or the red check, and has
the change reviewed again. The grant itself is that of iteration 148. No configured limit changes. The files that change are
under "Files touched"; the work comes in two pull requests.

It needs all three pull requests of iteration 148 (#528) merged first. The first is merged; the second (the run that
continues) and the third (the button) are not.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The granted run sets the statuses its row sets today.
- *A new, renamed or removed config key*: no. `review.maxFixRounds` keeps its meaning and its value.
- *A change to the slot marker format*: no. `ledger.tsv`, which is no marker, gets three new words in a field that exists.

The manual check of `verification.manualCheckPaths` applies: `skills/` changes. Its steps are under "Tests".

The scripts stay bash and run on Linux and macOS and in Git Bash on Windows. The Python is in `companion/` only (decision
record 0011). Without the companion's database no stop is recorded and nobody can grant a run, so such a project behaves as
today.

**Earlier specs replaced in part**, everything else in them stays:

- iteration 148:
  - decision 2: three new words; the row that records open findings as `other` goes (decision 1); in a run on a rounds grant a
    breach keeps the word of the grant (decision 7);
  - decision 3: the three words have a button, with a text of their own; decision 4: their mark (decision 2);
  - decision 6: the claim can print one more line (decision 3);
  - decision 8: a grant for used-up rounds gives a round; the extra round and a grant (decision 8); an interrupted check fix
    round is not finished first in a run on a `check-rounds` grant (decision 6);
  - "Not done": the line on #712;
- iteration 46: in a run on a `check-rounds` grant the bound is one round higher, and the hand-over posts its comment also when
  an older one is there (decision 6);
- iteration 58, decision 4: stays. A granted round is no extra round (decision 8);
- iteration 106: the words "the last round this pull request can have" in the `Extra round` dialog (decision 8);
- iteration 119: `pr-body.sh` gets two modes that read the body of an open pull request with `gh`, one also for `/spec`. Without
  them it still runs no `gh` (decision 5). Its decision 11, "No other step rebuilds a body (row N1 ...)": as the next line says;
- **a reused open pull request keeps its body** (iteration 44, "its body is not rewritten" at S1, R1 and N1; iteration 102,
  decision 6, "A reused open pull request (row N1, step 6's reuse) keeps its body", and decision 7, *Row N1*, "The body is not
  rewritten"): a run that did a granted fix round changes the lines of decision 5 in it, once, after its push. In every other
  resumed run, and in a granted check fix round, the body stays as it is;
- iteration 44, rows R1 and R2 of `/spec`, and iteration 92, "A `/spec` resume at Spec review with nothing to do makes no claim either":
  with an open grant both rows claim the issue also when nothing else is to do (decision 3); without one, R1 does so when a
  blocking finding is open on the pull request (decision 1). In every other case they make no claim, as today.

## Facts this rests on

Read on this branch at 5db220e, on 2026-12-29. Nothing was run. Of iteration 148, the first pull request was read as code; the
other two only as their spec.

- A pull request opened with blocking findings lists them in its `## Review` section, as the reviewer wrote them. That section
  has the same form for `/spec`, `/next` and `/fix`.
- Findings stay open on a pull request in two cases only: every finding is fixable and the rounds are used up, or one needs a
  decision (**When the rounds are used up**).
- A run resumed at an open pull request (rows N1, S1, R1, and F1 of iteration 148) has no step for these findings. It says they
  are open and ends.
- `/spec` and `/fix all` free their slot once the pull request is open, so the run's results file can be gone. The pull request's
  body is always there.
- When the check fix rounds are used up there are two hand-over reasons: `the rounds are used up`, and
  `the fix of round <k> has blocking review findings: <the lines>`. In the second case the round's commits are on the local
  branch and not on the pull request.
- Check fix rounds are counted by the comments that begin `Check fix round `, over every run.
- `scripts/lib/grant.sh` takes the word of a stop as it is; only `gate.sh --stopped` has a list of words. The driver keeps the
  old word when a granted run crashes. Both hold for new words without a change.

## Decisions

1. **Three new words** for `gate.sh --stopped`. All three can be granted.

   | Word | Recorded when | The text |
   |---|---|---|
   | `fix-rounds` | the run ends with blocking findings open on its pull request and each is fixable | `fix rounds used up: <b> blocking <finding is \| findings are> open on PR #<pr>` |
   | `check-rounds` | the hand-over of a red check with one of the two reasons above | `check fix rounds used up: <name> is red on PR #<pr>` |
   | `check-rounds` | the hand-over before the watch, when no check fix round is left and only commits that were not pushed keep the run from its watch (below) | `check fix rounds used up: <k> <commit \| commits> of <branch> <is \| are> not on PR #<pr>` |
   | `undone-round` | the stop `shared.producer-changed-tests`: no pull request yet, the last round was undone and none is left | that line |

   - **Every run that ends with a blocking finding open on its pull request sorts the findings**, by the rules a to e of
     **When the rounds are used up**, and records `fix-rounds` or, when one needs a decision, `decision`. That holds for a run
     that held the reviews, for the end of an extra round, for each bug of `/fix all`, and for a run resumed at an open pull
     request, with a grant or without.
   - A resumed run did not see the reviews. It takes the findings from the pull request (decision 5). An open dispute there is a
     finding that needs a decision. So is a finding whose text begins with `test: ` when the body holds a tester's answer
     with `stands: `. When it cannot tell, the finding needs a decision.
   - So a run of a story without a grant that comes past such a pull request ends the stop with its claim and records it again.
     The button comes back.
   - **Row R1 of `/spec` with nothing else to do** makes no claim today, so it would record nothing. When the file of
     `companion.database` exists (the test `gate.sh --stopped` makes) and no grant is open, R1 therefore calls
     `pr-body.sh --findings` (decision 5) before it says that every step is done. With `blocking` at least 1 that counts as
     something to do: the run makes the claim with its claim comment, takes no slot, and goes to step 6. There it says that the
     findings are open (`workflow.resumed-findings-open`), records the stop as above, and gives the assignment back. It does not
     print `spec.every-step-done`. With no blocking finding, or when the call fails (its line is printed), R1 ends without a
     claim, as today. R2 has a merged pull request and nothing to fix; it stays as it is.
   - **A bug stopped with `other` gets no button any more.** A bug at In progress or Review is taken only with an open grant
     (iteration 148, decision 9), and `other` cannot be granted. So no later run can record one of the three words for it, and the
     maintainer finishes the bug by hand. Wherever this spec says that a later run without a grant records a stop again, it
     means a story. A bug whose stop is recorded with one of the three words has the button at once, as a story has.
   - **Commits that were not pushed, in a run without a grant.** After a `check-rounds` stop the last round's commits can be on the
     local branch only. The next run of a story without a grant then hands over before the watch, as today, with the reason
     `the branch on origin is not this run's last commit`: same comment, same label, no watch. It records `check-rounds`, not `other`, when both
     hold: `git merge-base --is-ancestor <the pull request's head> refs/heads/<branch>` exits 0, and `<done>`, the count the
     hand-over reads anyway, is at least `review.maxFixRounds`. So the button comes back, and the granted run watches and builds
     on these commits (decision 6). Any other difference between the two, or a round that is left, stays `other`. The check itself
     is not read here; when it is green by then, the granted run finds nothing to use the round on (decision 3).
   - Outside a granted round (decision 7) every other hand-over of the watch stays `other`: a producer that committed nothing, a dispute, a path under `.claude/`, a
     rejected push. When a later run of a story finds the check still red and no round left, it records `check-rounds`.
   - The stop `shared.producer-dispute-open` stays `other`: the maintainer has to settle the dispute.

2. **The button.** A task stopped by one of the three words has the button of iteration 148, decision 3, under the same rules for
   the click, the refusals and the values of the limits. The text beside it says what the run may use:

   | Word | Text |
   |---|---|
   | `fix-rounds` | `One more run: one fix round on the open findings and a review of the change; <m> minutes; when the driver runs it, also $<c> and <t> turns.` |
   | `check-rounds` | `One more run: one check fix round on the red check and a review of it; <m> minutes; when the driver runs it, also $<c> and <t> turns.` |
   | `undone-round` | `One more run: the work goes on from its last commit, with its fix rounds counted from zero; <m> minutes; when the driver runs it, also $<c> and <t> turns.` |

   The mark is `stopped by its rounds: <text of the stop>`. The marks `used up: ...` and the columns stay; a granted round counts
   there too, so they can read `4 of 3`, as after an extra round today.

3. **The claim says that the run has a round.** Directly after the `Grant:` line, `pick.sh --claim` prints for the first two words
   - `Round: #<n> has one more fix round in this run.` or
   - `Round: #<n> has one more check fix round in this run.`

   Only this line gives a round, and only one. A grant for `undone-round` or for a limit prints none: such a run continues as
   iteration 148, decisions 8 and 9, say, at the row `resume.sh` names.
   - The skill repeats the line in its final message.
   - A run on such a grant that finds nothing to use the round on (the pull request has no blocking finding any more, or the check
     is green) goes on with its row and ends as today. The grant is used up.
   - Rows R1 and R2 of `/spec` run the claim whenever the gate printed `gate: grant:` for the issue, also when nothing is left to
     do. Else the grant would stay open and the driver would start the same step in every run.

4. **The granted fix round.** With the first `Round:` line, `/next` at N1, `/spec` at S1 and R1, and `/fix` at F1 do this after the
   claim and the row's own first steps (the status, the status line of the spec), and before the row's auto-merge step:
   1. **The findings**: `pr-body.sh --findings` (decision 5). None is blocking: no round; the row goes on. The findings are not
      sorted again before the round: the recorded word says that they were fixable.
   2. **The checkout**: the slot that holds the branch, else a take, as for a check fix round in a resumed run; without slots the
      session's checkout on the branch. `/next` and `/fix` set uncommitted files aside as iteration 148 says for these rows.
      In `/spec` an uncommitted spec file, left by a round that a limit or a crash ended, is kept: when it is the only uncommitted
      path, the session commits it to the local branch as `docs: iteration <N> spec (#<issue>), granted review round, unfinished`,
      not pushed, and it is then work of an earlier round (step 3). With any other uncommitted path nothing is committed, and the
      checkout is not clean (decision 7). After that, the
      pull request's head must be the local branch's last commit or an ancestor of it.
   3. **Work of an earlier granted round** that was committed and not pushed stays, and the round builds on it. When it changed a
      tester's file (`tester-files.sh --check`), it is first undone and set aside, as iteration 148, decision 8, does for a check fix
      round. The tester's files are then taken as "The tester's files in a resumed run" says, in `/fix` too.
   4. **The round** is fix round `<k>`, the number `--findings` prints. It is one normal round of the skill: in `/next` and `/fix`
      step 4 of "The code review" (test findings first to the `tester`, then a fresh producer, the tester's files guarded), in
      `/spec` step 4 of "The spec review". The models, the pairing, the gate, the counts and the reports `fix-round-<k>` and
      `test-finding-<k>` are those of any round. The tester's criteria are not known, as in a resumed run. The
      producer's prompt call also gets `--tail tail-nothing-to-change` (new):
      `An earlier round may already have fixed this on the branch. What is already fixed needs no new change: when nothing is left to change, change nothing and return complete.`
   5. **One review of the whole change** by a fresh reviewer, not only of the round's commits. It also runs when nothing new
      was committed: work of an earlier round, pushed or not, can already hold the fix, and only the review can tell. So a valid
      result that is not `failed` and has no commit (in `/spec`: no change of the spec file, whose form is still checked) goes on
      here. When the tester answered every finding `stands: ` and there is no code finding, no producer runs, but the review does,
      unlike in any other round.
   6. **The push**, whether or not the review has a blocking finding, never forced. In `/spec` the session first commits
      `docs: iteration <N> spec (#<issue>), granted review round <g>`, when the file has an
      uncommitted change. With nothing to push the push changes nothing and the round goes on. For a part that is not the last,
      the scan of a check fix round runs before it.
   7. **The body**: `pr-body.sh --granted-round` (decision 5), then `gh pr edit <pr> --body-file <the body path>`.
   8. The row goes on with its auto-merge step and all its rules. With no blocking finding left and no other reason against it,
      auto-merge goes on and the checks are watched. With one left it stays off, and the run ends as decision 1 says. There is no
      second round and no proposal.

   **The comment of `/spec`.** Right after the auto-merge step, before any watch, `/spec` posts one comment on the issue, unless a
   comment of the agent's login there begins with `Granted review round <g> on PR #<pr>:`. `<g>` is the number in the body's new
   `Granted rounds used` line, `<b>` the blocking findings of the round's review. The whole comment is one of:

   | After the round | The comment |
   |---|---|
   | no blocking finding open, auto-merge is on | `Granted review round <g> on PR #<pr>: no blocking review finding is open; auto-merge is on.` |
   | one or more open, whatever else withholds auto-merge | `Granted review round <g> on PR #<pr>: <b> blocking review <finding is \| findings are> still open; auto-merge is off, see the Review section of the pull request.` |
   | none open, auto-merge withheld by another line | `Granted review round <g> on PR #<pr>: no blocking review finding is open; auto-merge is off: <the line>` |

   `<the line>` is the whole line that begins `Auto-merge is not enabled:`: the first one in the new body, else the one the
   auto-merge step printed. A round that does not finish (decision 7) posts none of the three.

   The manual check is not run again, as in the extra round. The results file of the run is neither needed nor written.

5. **The body of an open pull request**, two new modes of `pr-body.sh`. Both read it with one `gh pr view` through `lib/gh.sh`.
   - `pr-body.sh --findings --issue <n> --pr <pr>` prints `round<TAB><k>`, `granted<TAB><g>`, `blocking<TAB><b>`,
     `disputes<TAB><d>`, `stands<TAB><yes | no>` and `verdict<TAB><the body's line that begins "Verdict: " | none>`, then the
     `<b>` open blocking lines as they are. `<g>` is the number of
     granted rounds so far; `<k>` is the fix rounds, the extra round and the granted rounds used so far, plus 1. A body without
     `## Review` (the fast lane) has no finding. Exit 3: the section is there twice, lacks its count lines, or a count differs from
     its lines; or the body has more than one line that begins `Verdict: `, or one that is neither
     `Verdict: reproduced yes, fixed verified` nor `Verdict: reproduced yes, fixed partial`, the only two an open pull request can
     have. Exit 2: the body could not be read.
   - `pr-body.sh --granted-round --dir <dir> --issue <n> --skill <next | fix | spec> --pr <pr>` takes the round's entries on
     standard input, writes the new body to the body file and prints its path. The entries are `round`, `sent`, `answer`,
     `review` and `check` in the forms of today, `model-producer` and `model-reviewer`, and `line` with the criteria line or the
     verdict line that `verdict.sh` prints after the round (`/spec` gives none). A round other than `<k>` is exit 3, so a round is
     never entered twice; so is a call without a `review` entry.
   - **A round without a producer** (decision 4, step 5: the tester answered every finding `stands: ` and there is no code finding)
     has neither `model-producer` nor `check`. The session runs no check for it, and the reviewer's prompt gets
     `not run: no <producer> ran in this round` as its `producer-check`. The body says so in the two lines below. The script takes
     such a call only for `/next` and `/fix`, with at least one `answer`, each of them `stands: `. Any other call without
     `model-producer`, and in `/next` and `/fix` a call with only one of the two entries, is exit 3.
   - **`/spec`** always has a producer. Its body has no "How verified", so its call has no `check` and no `answer` entry (one is
     exit 3), and no line is added there.
   - **The verdict line of a granted `/fix` round.** After the review the session runs
     `verdict.sh --verdict --reproduced yes --fixer <complete | partial> --pr opened` and gives the printed line as `line`. Its facts
     come from the `verdict` line that `--findings` printed before the round and from the round, never from the results file:
     - `--reproduced` is `yes`, as both forms of that line say.
     - `--fixer` is the `Result:` of the round's fixer when one ran, also when it committed nothing. When no fixer ran (decision 4,
       step 5), it is what the old line says: `complete` for `fixed verified`, `partial` for `fixed partial`. So the line then stays
       as it was. A fixer that failed, gave no valid result or was undone gives no line: the round does not finish (decision 7).
     - When `--findings` printed blocking findings and `verdict<TAB>none`, `/fix` starts no round: that is a body `--findings` cannot
       read (decision 7).

   It changes these lines and copies every other line:
   - under `Fix rounds used`, or under `Extra rounds used` when it is there, one line, replaced by the next granted round:
     `- Granted rounds used: <g>, each granted by the maintainer; the last by the <producer> role on <model>, reviewed by the <reviewer> role on <model>`;
     in a round without a producer
     `- Granted rounds used: <g>, each granted by the maintainer; the last with the tester's answers only, reviewed by the <reviewer> role on <model>`;
   - `Findings fixed` grows by the sent findings that the new review does not repeat with the same file and text, and each gets
     `fixed in granted round <g>: blocking <file>:<line> <text>` after the other fixed lines;
   - `Findings still open` and the open lines are those of the new review;
   - in `/next` and `/fix` only, in "How verified", before the manual check: one line
     `- Granted round <g>: check: <the check line>`, in a round without a producer
     `- Granted round <g>: check: not run: no <producer> ran in this round`, and one line per tester's answer in the form of today;
   - the criteria line or the verdict line becomes the given one;
   - `Auto-merge is not enabled: blocking review findings are still open (see Review).` is there exactly when a blocking finding is
     open, and the line on the criteria or on the verdict exactly when that line is not full. Other lines that withhold auto-merge
     stay.

6. **The granted check fix round.** With the second `Round:` line the run goes to its watch as today. When the check is red, the
   bound of that run is the larger of `review.maxFixRounds` and `<done>` + 1, with `<done>` the rounds recorded when the run
   started. So one round runs, `<done>` + 1, by all rules of a check fix round: its comment, whose `of <m>` is that bound, its
   producer, its review, its push and the new watch.
   - Work that an earlier round committed and did not push stays on the local branch, and the round builds on it. "Before the
     watch" accepts it as in any granted run (iteration 148, decision 8). The round starts at its producer: an earlier round is not
     finished first, because that round did end. A tester's file changed by that work is first undone as that decision says.
     In `/spec` an uncommitted spec file is first committed as decision 4, step 2, says, and is then such work.
   - With such work the producer's prompt call also gets `--tail tail-nothing-to-change` (decision 4). A valid result that is not
     `failed` and has no commit (in `/spec`: no change) is then no hand-over: the round goes on at its review, and with no
     blocking finding the earlier work is pushed and watched. Without such work a producer that commits nothing leaves nothing to
     review, and the round does not finish (decision 7).
   - When there is such work and the newest comment of the agent's login on the issue that begins `Checks of PR #<pr> are red` names
     blocking findings of round `<done>`, the producer gets them with the red check (`--tail tail-check-fix-findings`).
   - The review covers everything between the pull request's head and the local branch.
   - A blocking finding, or a check that is red again after the push, is the hand-over, recorded as `check-rounds`. In a run on
     this grant the hand-over posts its comment also when an older one is there, so that the newest comment always holds the
     findings that are open.
   - A run on any other grant, or on none, keeps the bound of today. A run on a `fix-rounds` grant whose check turns red uses the
     check fix rounds that are left; none left is `check-rounds`.

7. **A granted round that does not finish** always leaves a recorded stop, so the grant is used up and the page says what is next.
   Nothing is reverted. The first row that fits counts:

   | What happened | Word | Text |
   |---|---|---|
   | a limit, a pause or a gate that cannot check | the word of the grant | the gate's line |
   | the driver's budget or turn limit ended the session, or it crashed | the word of the grant | the driver's reason, as today |
   | the producer disputes a tester's test, whether or not it committed | `decision` | `the <producer> disputes the tester's test: <the Disputes line>` |
   | the producer failed or gave no valid result; in a check fix round, it committed nothing and the local branch has no commit that the pull request lacks; the round was undone; the review could not be had | the word of the grant | `the granted round did not finish: <reason>` |
   | the checkout is not clean (in `/spec`: a path other than the spec file is uncommitted), no slot, a head that is no ancestor, a body `--findings` cannot read, a closing keyword, a rejected push, a failed edit of the body, a spec over its size limit, a path under `.claude/` or `.github/` in a check fix round | `other` | `the granted round did not finish: <reason>` |

   - So a task whose round failed on the way has the button again, and one that needs a hand first has not. After that hand, the
     next run of a story by number records `fix-rounds` or `check-rounds` again when the pull request still needs a round. A bug
     gets no button in that case and is finished by hand (decision 1).
   - A dispute is not sent to the tester: no round is left for its answer.
   - The first two rows hold for the whole run on such a grant, also after its round. The next grant then offers a round, and a run
     that finds nothing to use it on goes on without (decision 3). `drive.sh` writes this word when the session's claim used a grant
     with one of the two words; else it writes the limit's own word, as today.
   - The final message has the line `The granted round did not finish: <reason>.` and says where the round's work is: in the slot,
     on the branch, or pushed. `/spec` commits an uncommitted spec file with the message of decision 4, step 2, and does not push it.

8. **A grant and the extra review round.** They are two things, and neither uses up the other.

   | | Extra round | Granted round |
   |---|---|---|
   | Asked for by | `extra round`, or the answers to the `Finding` dialogs, in the session that held the reviews | a click on the page |
   | How many | at most one per pull request | one per grant; each further one needs a new stop and a new click |
   | When a finding needs a decision | runs when the maintainer decides each in the dialog | no button |
   | In `## Review` | `Extra rounds used: 1 of 1, ...` | `Granted rounds used: <g>, ...` |

   - The stop is recorded before the proposal, so the maintainer can answer or click. A task whose extra round ran and left
     fixable findings has a button too.
   - A run on a grant never proposes an extra round on a pull request it did not open, as every resumed run today. A run on an
     `undone-round` grant that opens the pull request itself proposes one as any run does.
   - **Both at once.** Before the first step of an extra round the session reads the record. When it has a `grant-use` line of the
     issue later than the session's own `stop` line, no extra round runs, and the session prints
     `No extra round: a granted run has worked on PR #<pr> since.` In the other order, a click during an extra round gives a grant
     that lapses when the round ends with a new stop. When the round fixed everything, a granted run finds no finding and only
     finishes its row.
   - An extra round that does not finish records its stop as today. For a story the next run by number brings the button back; a
     bug whose stop is then `other` gets no button and is finished by hand (decision 1).
   - In the `Extra round` dialog, `the last round this pull request can have` becomes `the only extra round of this pull request`.

9. **Everything else of a grant** is iteration 148 unchanged: one issue, recorded with who and when, at most one open grant, used up
   by the claim, no `grant` line written by a skill or script. The driver takes granted issues first and names them in its
   summary. The pause and the kill switch hold. A granted round runs without a question, so it needs no person.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A task stopped by its fix rounds or check rounds shows the button for one more run and what that run may use | Decisions 1 and 2 |
| 2 | The granted run works on the open findings or the red check, then reviews the change again | Decisions 3 to 7 |
| 3 | A grant follows the same rules as for a cost, time or turn limit: one issue, no limit changed, recorded with who and when, used up by one run | Decisions 2, 3, 7 and 9 |
| 4 | The spec says how a grant and the one extra review round go together | Decision 8 |

## Tests

New cases in existing test files; no new test step.

- Criterion 1:
  - `tests/smoke-companion.sh`, *rounds, button*: a task per new word has the button, the exact text also with changed limits, and
    the exact mark. A refused limit value gives its line and no button. `decision`, `story` and `other` still have none.
  - `tests/smoke-gate.sh`, *stopped*: each new word writes its line with the database and none without; an unknown word stays a
    usage error.
  - `tests/test-claim.sh`, *resume order*: in `skills/spec/resume.md` the look for open findings at R1, with its claim, comes
    before `spec.every-step-done`, and the end without a claim stays for every other case. That the button then comes back, only
    the manual check shows (step 10).
  - That a run without a grant records `check-rounds` before the watch, only the manual check shows (step 6).
  - `tests/test-limits-docs.sh`: `parallel.md` holds the three words.
- Criterion 2:
  - `tests/smoke-pick.sh`, *claim on a rounds grant*: each of the two words gives its `Round:` line directly after `Grant:`;
    `undone-round`, `cost` and a claim without a grant give none.
  - `tests/smoke-pr-body.sh`, *findings*: a body of `/next`, `/fix` and `/spec`; after two fix rounds, with and without an extra
    round, and after a granted one the round is 3, 4 and one more; no `## Review`; a body with CRLF; a tester's `stands: `; an open
    dispute; two sections and a wrong count give exit 3; a failed `gh` gives exit 2. The `verdict` line is each of the two forms for `/fix` and
    `none` for `/next` and `/spec`; two verdict lines, and one with `fixed failed`, give exit 3.
    *granted round*: for each skill the whole new body against a fixture: all findings fixed, one repeated, one new, a round
    without a commit whose review finds nothing, a second granted round, a criteria line and a verdict line that become full and that do not, another withholding line that stays.
    A round without a producer gives its two lines for `/next` and `/fix`; the `/spec` body gets no "How verified" line.
    The same round twice, a call without a `review` entry, one without `model-producer` that has a `check` or an answer other than
    `stands: `, and a `/spec` call with a `check` give exit 3 and leave the body file. The other modes still run no `gh`.
  - `tests/smoke-resume.sh`, *grant, rounds*: with an open `fix-rounds` or `check-rounds` grant a slot that reported `done` or
    `handed-over` a minute ago is not refused; with an `undone-round` grant and uncommitted files it gives `row N7`.
  - `tests/test-extra-round.sh`: `skills/shared/granted-round.md` and `skills/spec/granted-round.md` hold the commands
    `pr-body.sh --findings`, `pr-body.sh --granted-round`, `gh pr edit <pr> --body-file` and the step `fix-round-<k>`; the three
    skills name their file; the new records of `lines.txt` begin as decisions 4, 7 and 8 say.
  - `tests/smoke-prompt.sh`: `tail-nothing-to-change` gives its exact text with each of the three producers' templates, after
    `tail-findings`, `tail-spec-findings` and `tail-check-fix-findings`.
  - That the session runs one round and stops there, and that a round without a new commit is reviewed, only the manual check
    shows.
- Criterion 3:
  - `tests/smoke-companion.sh`, *rounds, click*: one `grant` line with the word, who and when; the configuration does not change; a
    second click is refused.
  - `tests/smoke-gate.sh`, *grant*: with a `fix-rounds` grant in use the issue passes over its cost, and is refused after the
    `grant-end` line and after a new `stop` line.
  - `tests/smoke-drive-stuck.sh`, *grant, rounds*: a story at Review with a `fix-rounds` grant starts `/nightmill:next <n>`, one at
    Spec review `/nightmill:spec <n>`. A step the turn limit ends after its claim, and one that crashes, record `fix-rounds`
    again; with a `cost` grant the turn limit records `turns` as before. The next step without a grant does not start it.
- Criterion 4: decision 8 of this spec. `tests/test-extra-round.sh`: both extra-round files name
  `workflow.no-extra-round-granted`.

`bash tests/check.sh` is green. `gh workflow run ci.yml --ref <branch>` is run once before each merge, for bash 3.2 and Git
Bash.

By hand, in a test project with slots, the companion's database and `claude --plugin-dir <this checkout>`:

1. Set `review.maxFixRounds` to 0 and let `/next` end with a fixable finding. The page shows the button and its text. Click it and
   run `/next <n>`: `blocked` goes when it was set, one producer and one review run, the body names the granted round, and with no
   finding left auto-merge goes on and the checks are watched.
2. The same with a finding that is still open after the round: no second round, auto-merge stays off, and the button is there again.
3. The same with a spec: `/spec <n>` at Spec review does one round and comments on the issue.
4. The same with a bug fixed by `/fix all`, whose slot is free: `/fix <n>` takes a slot and does the round.
5. Let a check stay red until the hand-over. Grant a run: one more `Check fix round` comment, one producer, one review, a push and a
   new watch. Red again: the hand-over, a new comment and the button.
6. Let the last check fix round end with a blocking review finding, so that its commits are not pushed. Run `/next <n>` without a
   grant: it hands over before the watch, and the button is there again. Grant a run: it watches, and its round builds on those
   commits.
7. End the session of a granted fix round after its producer committed, once before the push and once between the push and the edit
   of the body. Grant a run each time: the producer commits nothing, the review runs, and the branch and the body are brought up
   to date. The same with a commit that fixes a red check and was not pushed: it is reviewed, pushed and watched.
   The same with a granted `/spec` round ended after its writer changed the spec file, before the commit: the next granted run
   commits the file as unfinished, its round builds on it, and the review and the push cover it.
8. Answer `extra round` in the session that proposed it, after a granted run worked on the same pull request: no round runs.
9. Let a finding need a decision: no button, and the mark names the decision.
10. Take a story at Spec review with a fixable blocking finding open on its spec pull request, every step of `/spec` done and its
    last stop recorded as `other` (the `stop` line written by hand). The page shows no button. Run `/spec <n>` without a grant: it
    claims, says that the findings are open, records `fix-rounds` and removes its assignment; no round runs, and the button is
    there. Without the companion's database, and with no blocking finding open, the same call says that every step is done and
    makes no claim.

In the first pull request the scripts take the new words and decisions 3 to 8 are built, but a run that is not on a rounds grant
goes on recording `other`. So no button promises a round before the round exists. Until the second one is there, the `stop` and
`grant` lines of these steps are written by hand.

## Files touched

- `scripts/gate.sh`: the three words. `scripts/pick.sh`: the `Round:` line. `scripts/drive.sh`: the word of decision 7.
- `scripts/pr-body.sh`, `scripts/lib/prbody.awk`: decision 5. `scripts/lib/lines.txt`: the new fixed lines.
- `templates/prompts/tail-nothing-to-change.md` (new), and its place in the order of the tails in `scripts/prompt.sh`: decisions 4
  and 6.
- `skills/shared/granted-round.md` (new, for `/next` and `/fix`), `skills/spec/granted-round.md` (new): decision 4; read only in a
  run with the first `Round:` line.
- `skills/next/SKILL.md`, `skills/next/resume.md`, `skills/fix/SKILL.md`, `skills/fix/resume.md`, `skills/fix/batch.md`,
  `skills/spec/SKILL.md`, `skills/spec/resume.md`: where the round runs, and what each end records.
- `skills/shared/extra-round.md`, `skills/spec/extra-round.md`: the look at the record before the round, and the stop after it.
- `skills/workflow/findings.md`: the granted round, the sorting in a resumed run, the dialog's text. `ci.md`: decision 6.
  `parallel.md`: the words, and what is recorded in a run on a rounds grant. `picking.md`: the `Round:` line.
- `companion/tasks.py`, `companion/page.py`, `companion/grant.py`: decision 2.
- `README.md`: "The optional companion", "Limits and the kill switch", the two paragraphs on the extra review round, and the rows of
  the scripts that change.
- The test files named above, with their fixtures.
- `CHANGELOG.md`, under `Unreleased`, one bullet that ends as:
  `- Iteration 150 (#712): a task whose fix rounds or check rounds are used up can get one more run from the button on the companion's page. The granted run does one more round on the open findings, or on the red check, has the change reviewed again and names the round in the pull request. The one extra review round stays as it is, and a grant does not use it up. A finding that needs a decision still has no button. review.maxFixRounds does not change.`

## Pull requests

1. The granted fix round and the granted check fix round of /next, /spec and /fix, and how they go with the extra round (criteria 2, 4)
2. The stops of used-up rounds are recorded with their own words, and the page shows the button for them (criteria 1, 3)

## Risks

- **Rounds without an end.** Each click gives one more round, with no upper bound. Every one needs a stop, a click and a review, and
  the pull request counts them.
- **The findings come from the pull request's body**, which people with write access can edit. They go to the producer as data, as
  the reviewer's lines do, and the review afterwards looks at the whole change.
- **The session sorts findings it did not see reviewed.** A wrong "fixable" costs one round; when unsure it says "needs a decision".
- **A limit after the round** brings a button that offers a round nobody needs. The run then only finishes the row (decision 7).
- **Work on another machine.** Unpushed commits of an earlier round are missing there. The round then starts from the pull request's
  head, without the findings of a check fix round.
- **Two sessions in one checkout.** Without slots nothing stops a granted run while another session is in its extra round, as for any
  two runs today.
- **The rest of iteration 148 can still change.** Its rows F1 and N1 and its page are only specified. When they are built
  otherwise, this spec is adapted before `/next` starts.
- **The check is over its budget.** The maintainer accepted that for this story (comment on #712, 2026-12-29).

## Size estimate

L: about 830 lines: 230 in the scripts, 60 in `companion/`, 190 in the skills, 310 in the tests, 40 in the README and the other
files. By pull request about 640 and 190.

## Not done

- No limit is raised, no two grants for one issue at once, and nothing with an open blocking finding is merged (the issue's own
  limits).
- No button when a finding needs a decision; the decision cannot be given on the page.
- No fix round on a grant for a cost, time or turn limit. When such a run ends with fixable findings open, the page then has the
  button for the round: a second click.
- No extra round and no granted round for a fast-lane bug, which has no review. Its red check can get a granted round.
- The line `Merge after the manual check: ...` is not added when a granted round removes the last other reason against auto-merge.
- `/nightmill:status`, the dashboard and the pane do not show the new words.
- No button for rounds used up before this version: the record then says `other`. For a story a run by number records the
  stop anew; a bug at In progress or Review stays without a button.
- No button for a bug whose stop is recorded as `other`, such as a granted round that ended at a rejected push, also not after the
  cause is gone. The maintainer finishes such a bug by hand (decision 1; decided by the maintainer).

## Left

- **Order.** #528 is still in progress. `/next` on this story waits until its last pull request is merged.
- **A task stopped by an undone round** (`undone-round`) is not named in the issue. It is a stop because no fix round is left, so it
  is counted as one here. If it should stay without a button, that word and its row are dropped and nothing else changes.
