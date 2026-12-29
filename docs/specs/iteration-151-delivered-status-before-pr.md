# Iteration 151: /next commits the delivered status line with the CHANGELOG entry, before the pull request opens

Status: delivered in iteration 151 (PR #726)

Story #719, epic #337. The delivered status line names the iteration and the issue instead of the pull request, so
step 5 of `/next` can write it together with the CHANGELOG entry, in the same commit, before the pull request exists.
Step 6 then opens the pull request and commits and pushes nothing. Row N1 (a run resumed at an open pull request) keeps
a delivered line of either form and writes a missing one in the new form. Changes `skills/next/SKILL.md`,
`skills/next/resume.md`, `skills/next/parts.md`, `templates/agent-rules.md`, `tests/test-next-status-line.sh`,
`tests/test-spec-template.sh`, `tests/smoke-render.sh`, two `from` lines in `tests/fixtures/lines/today.txt`, a comment
in `tests/fixtures/flow/pass.txt`, and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The line is text in the spec file, not a board status. Step 6
  still sets Review after the pull request opens, and a part that is not the last still stays In progress.
- *A new, renamed or removed config key*: no.
- *A change to the slot marker format*: no. The step `status-line` keeps its name and is reported in row N1 only.
- **The manual check applies**: files under `skills` change (`verification.manualCheckPaths`). Nothing under `agents` or
  `hooks` changes. Its steps are at the end of Tests.
- **Shells.** No file in `scripts/` changes. The changed tests are bash and run where they run today: bash on Linux and
  macOS, and Git Bash on Windows. `tests/smoke-render.sh` gets two assertions for the changed template.

## Facts this rests on

Read on commit `d78de6e`.

- Step 5 of `skills/next/SKILL.md` rebases or merges, adds the CHANGELOG entry, runs one check, makes one commit and
  pushes. It says that it does not read or write the spec. Step 6 opens the pull request, then runs "The delivered
  status line": edit, docs pass, commit, push. That push starts the second CI run.
- The spec is a docs path of the docs pass (iteration 126, decision 2), so `--docs-since <pre>` in step 5 covers the
  changed spec without a change to `slot.sh`.
- No script reads the delivered line. The lint asks only for a line that starts with `Status: ` before the first `## `
  heading, and `/triage` looks for the word `delivered`. `scripts/approval.sh` matches only the draft line.
- 137 specs have the form `Status: delivered in iteration <N> (PR #<pr>)`. `tests/test-spec-114-status.sh` pins that
  form for iteration 114.

## Decisions

1. **The form.** The delivered line is `Status: delivered in iteration <N> (#<issue>)`: the number in brackets is the
   issue, as in the draft line. `/next` writes no other form. The pull request is found from the issue, or from the
   squash commit's title.
2. **Step 5 writes it.** Only for a story of one pull request and for the last part. After the rebase or merge, next to
   the CHANGELOG entry and before the step's one check:
   1. In the spec in the slot's tree, the first line that starts with `Status: ` becomes the line of decision 1, unless
      it is exactly that line already. An old-form line is replaced here: no pull request is open at step 5, so its
      number could only be that of a closed one.
   2. The check is unchanged: the docs pass since `<pre>`, or the check or affected check when no producer ran.
   3. Green, when the CHANGELOG, the spec or another delivery docs file changed: one
      `git -C <slot path> add <iterations.changelog> <the spec>` (and `add` each other delivery docs file), then the
      step's one `git -C <slot path> commit -m "<message>"`, then the push as today. For a part that is not the last,
      `<the spec>` is not in the `add`. A CHANGELOG entry that was already there does not stop the line from being
      committed.
   4. Red, or a rejected push: the step's existing stops, unchanged.
   5. The sentences that step 5 does not read or write the spec, and that the status line of step 6 is the only docs
      commit after the pull request opens, go. In their place: no docs commit follows once the pull request is open.
3. **Step 6 writes nothing.** The paragraph "The delivered status line" leaves step 6. After `gh pr create` (or the
   reuse of an open pull request) step 6 sets Review, or for a part that is not the last reads In progress back. It has
   no edit, check, commit or push. This replaces decisions 1 to 3 of iteration 86 and decision 3 of iteration 126; the
   docs pass itself stays as iteration 126 defines it.
4. **Row N1.** For a closing pull request, at the same place as today (after Review is read back, before step 7) and in
   the same checkout, row N1 runs a paragraph of `skills/next/resume.md`, **The status line of an open pull request**:
   1. Report the step `status-line`.
   2. Read the first line of the spec that starts with `Status: `. It is a delivered line when it is
      `Status: delivered in iteration <N> (#<issue>)` or `Status: delivered in iteration <N> (PR #<digits>)`, with this
      story's `<N>`. A delivered line is left as it is, whatever its pull request number. Any other line is replaced by
      the new form.
   3. When `git -C <slot path> status --porcelain -- <the spec>` prints nothing, the paragraph ends: no check, commit
      or push. An edit that a stopped run left uncommitted prints a line and goes on with point 4.
   4. Check the room, then run
      `bash "${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh" --run-check --slot <n> --quiet --docs-since HEAD`. Green:
      `git -C <slot path> add <the spec>`,
      `git -C <slot path> commit -m "docs: iteration <N> delivered (#<issue>)"` and
      `git -C <slot path> push -u origin <branch>`, never forced and never an amend.
   5. Red, or a rejected push: the stops of today with their keys `next.status-line-check-red` and
      `next.status-line-push-rejected`, texts unchanged. Nothing is merged; the edit stays in the tree for the next run.
   6. Without slots: the same commands in the session's checkout without `-C <slot path>`, the check as
      `<verification.check>` (or with ` --affected`).

   A push here is the one exception to "nothing afterwards". It happens only when the open pull request has no
   committed delivered line, which a run of this version does not leave behind. Leaving a wrong old number alone
   replaces the part of iteration 86 decision 4 that corrected it: criterion 4 asks for it, and a correction would cost
   a CI run.
5. **The other mentions.** `skills/next/parts.md`: step 5, not step 6, changes the spec's status line, only in the last
   part. "Reporting the steps": the row of `changelog` reads `the CHANGELOG entry, the delivered status line and the
   rebase (step 5)`, and the row of `status-line` reads `the status line of an open pull request (row N1)`.
   `templates/agent-rules.md`: the story bullet names `Status: delivered in iteration <N> (#<issue>)`. The steps keep
   their numbers.
6. **Delivered specs are not touched**, and no check is added for the form of the line. Both forms stay valid.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The delivered status line names the iteration and the issue, not the pull request number | Decisions 1 and 5 |
| 2 | `/next` commits it together with the changelog entry, before the pull request opens, and pushes nothing afterwards for it | Decisions 2 and 3 |
| 3 | In a story delivered in several pull requests, only the last part writes the line, as today | Decisions 2 and 5 |
| 4 | A resumed run at an open pull request leaves an existing delivered line that has a pull request number as it is, and writes a missing one in the new form | Decision 4 |
| 5 | Specs already delivered keep their lines and no check rejects them | Decision 6 |

## Tests

`tests/test-next-status-line.sh` keeps its way of cutting and joining the text. `NEW` is
`Status: delivered in iteration <N> (#<issue>)`, `OLD` is `Status: delivered in iteration <N> (PR #`. It also cuts the
paragraph **The status line of an open pull request** out of `skills/next/resume.md`, up to the next line that starts
with `**`. These assertions of iterations 86 and 126 contradict decisions 2 to 4 and go; all others stay:

- `step 5 writes no status line`, both: that step 5 has no delivered line and no `<the spec>`. `step 5 order` below
  asserts the opposite.
- `step 6 order`, all; `docs pass: step 6`, all; and the counts of docs commits, `commit -m`, docs passes and `add` in
  step 6. `step 6 writes nothing` below replaces them.
- In `delivery docs`, only that step 5 names `the only docs commit after the pull request opens`: decision 2 removes
  that sentence. `never in a commit of its own` stays.
- `auto-merge: row N1`, that row N1 holds the old line before `step 7 only when`. `row N1` below replaces it. The other
  `auto-merge` assertions stay.

- Criterion 1: `the new form`: `skills/next/SKILL.md` contains `NEW` and not `OLD`. In `tests/smoke-render.sh`, the
  rendered rules file contains `NEW` and does not contain `OLD`.
- Criterion 2: `step 5 order`: in step 5, `rebase origin/<git.baseBranch>` before `NEW` before
  `--run-check --slot <n> --quiet --docs-since <pre>` before `add <iterations.changelog> <the spec>` before
  `commit -m "<message>"` before `push -u origin <branch>`. The counts of iteration 126 stay: one commit and one docs
  pass in step 5.
- Criterion 2: `step 6 writes nothing`: step 6 contains `gh pr create` and none of `Status: delivered`, `--run-check`,
  `git -C <slot path> add `, `commit -m "` and `push -u origin`.
- Criterion 3: no text test, because only a sentence of the skill states it and a search for that wording protects no
  behaviour. Step 4 of the manual check protects it: a story in two pull requests, run to its end.
- Criterion 4: `row N1`: row N1 names `The status line of an open pull request` before `step 7 only when`. The paragraph
  contains `NEW` and `OLD`, and in this order `status --porcelain -- <the spec>`, `--docs-since HEAD`, `add <the spec>`,
  `commit -m "docs: iteration <N> delivered (#<issue>)"` and `push -u origin <branch>`.
- Criterion 4: `report step`: the row with `` `session` | `status-line` `` stays. `no force` is checked in
  `skills/next/resume.md` too.
- Criterion 5: in `tests/test-spec-template.sh`, one copy holds two specs made from the template, one with
  `Status: delivered in iteration 98 (PR #7)` and one with `Status: delivered in iteration 99 (#7)`; the lint's
  `--specs` run prints no `FAIL: ` for either. It passes before the change too and guards against a later check of the
  form. `tests/test-spec-114-status.sh` stays unchanged and green.
- `bash tests/check.sh` is green.

Only the manual check can show that an agent follows the text, and how many pushes and CI runs a delivery has.

**The manual check** (`claude --plugin-dir <a checkout of this branch>`, in another folder than this repository,
decision record 0003):

1. In a test project with CI on pull requests, run `/next <n>` on a small Approved story. The last commit before the
   pull request holds the CHANGELOG entry and `Status: delivered in iteration <N> (#<n>)`. The pull request's timeline
   shows no commit after it opened, and `gh run list --branch <branch>` shows one run per workflow for it.
2. On an open pull request of a second story, with auto-merge off, change the line on the branch to
   `Status: delivered in iteration <N> (PR #1)`, commit and push. Run `/next <n>`: the line stays, and no commit is
   made.
3. On the same pull request, set the line back to the draft line, commit and push. Run `/next <n>`: one commit
   `docs: iteration <N> delivered (#<n>)` with the new form is pushed before auto-merge is enabled.
4. On an Approved story whose spec lists two pull requests under `## Pull requests`, with auto-merge off, run
   `/next <n>`: part 1 opens, `gh pr diff <pr> --name-only` does not list the spec, and the spec on the branch still
   has its draft line. Run `/next <n>` again while part 1 is open: no commit is made. Merge part 1 and run `/next <n>`:
   the last commit before the pull request of part 2 opens holds `Status: delivered in iteration <N> (#<n>)`, and no
   commit follows it.

## Files touched

- `skills/next/SKILL.md`: step 5 writes and commits the line (decision 2); step 6 loses its paragraph (decision 3); two
  rows of "Reporting the steps" (decision 5).
- `skills/next/resume.md`: row N1 and the new paragraph (decision 4).
- `skills/next/parts.md`: the step that changes the line (decision 5).
- `templates/agent-rules.md`: the form of the line (decision 5).
- `tests/test-next-status-line.sh`: the assertions above and the header comment.
- `tests/test-spec-template.sh`: the two delivered forms.
- `tests/smoke-render.sh`: two assertions on the rendered rules file.
- `tests/fixtures/lines/today.txt`: in the cases `next.status-line-check-red` and `next.status-line-push-rejected`,
  `from skills/next/SKILL.md` becomes `from skills/next/resume.md`, because the two stops move there (decision 4).
  Rule 7 of `tests/test-fixed-lines.sh` asks that the `from` file names the key. Their other lines stay.
- `tests/fixtures/flow/pass.txt`: the comment on what the pass does not replay names the line in step 5, not step 6.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 151 (#719): a delivery of /next is one push and one CI run: the spec's delivered status line now reads "Status: delivered in iteration <N> (#<issue>)", without the pull request number, and step 5 commits it with the CHANGELOG entry before the pull request opens; step 6 commits and pushes nothing. Only the last part of a story in several pull requests writes it, as before. A run resumed at an open pull request keeps a delivered line that names a pull request and writes a missing one in the new form. Specs already delivered keep their lines.`

`scripts/lib/lines.txt`, `tests/check.sh`, `skills/workflow/ci.md` and `skills/workflow/picking.md` need no change: what
they say stays true.

## Risks

- **The branch says "delivered" before the pull request exists.** A run that stops between step 5 and
  `gh pr create` leaves the line on the branch only. The base branch still has the draft line, and the resumed run finds
  the line and does not write it twice.
- **A red check in step 5** now leaves the spec edit uncommitted beside the CHANGELOG entry. The entry alone already
  leaves the tree that way today, so row N7 handles it as before.
- **Two forms in the spec folder.** A reader or a project's own script that takes the pull request number from the line
  finds none in new specs. The changelog entry says so.
- **Pull requests opened by the previous version** and still open at the update: row N1 handles both forms.

## Size estimate

M: about 60 changed lines in the three skill files, 1 in the template, about 75 in the tests and the fixture comment,
and 1 in `CHANGELOG.md`: about 140.

## Not done

- The lines of delivered specs are not rewritten, not even a wrong number.
- The spec pull request's own status line (`/spec`) does not change.
- Other causes of a second CI run stay: check fix rounds, the extra review round and a base branch that moves.
- The checkpoint pushes of "The checkpoints" before the pull request opens stay as they are.
- The draft of **A rebase conflict** still carries no delivered line and no CHANGELOG entry.
- The two stop lines of row N1 keep their text, which names the status In progress.
- This spec's own line may get the old form, because the installed release delivers it. Both forms are valid.
