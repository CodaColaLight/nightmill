# Iteration 106: a question a skill asks the maintainer is a dialog with its options and their trade-offs

Status: delivered in iteration 106 (PR #563)

Story #561 under epic #163 (closing the gaps to comparable tools). Today a skill that needs the maintainer prints one
line and waits for a typed word (`file anyway`, `file as bug`, `file`, `extra round`, `code`, `yes`, `keep`), and a
finding that needs a decision ends the run with the decision named for later (the decision case of **When the rounds
are used up**). This iteration adds one section to the workflow skill, **Asking the maintainer**, that says once how
every question is asked: with the harness's question tool `AskUserQuestion`, one question per decision, the option the
skill recommends first, each option saying what it leads to and what it costs, always one more option `Answer in the
chat`, the typed answers of today still read, a fixed numbered-line form where the tool is missing, a record of the
answer on the pull request or the issue, and today's behaviour where no person can answer. Every question of the
skills is rewritten in one fixed form (decision 4), and the decision case of the review rounds becomes one dialog per
finding whose answers the run goes on with, through the one extra round of iteration 58. Changes
`skills/workflow/SKILL.md`, `skills/story/SKILL.md`, `skills/bug/SKILL.md`, `skills/retro/SKILL.md`,
`skills/init/SKILL.md`, `skills/spec/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `tests/lint.sh`,
`tests/test-config-from-base.sh`, `tests/check.sh`, `CHANGELOG.md`, and adds `tests/test-decision-dialogs.sh`. No script,
agent, hook, schema key, template or README line changes.

## Story trigger and manual check

**No story trigger.** Taking `escalation.storyTriggers` one at a time:

- *A change to the status flow or who sets a status*: no. No question sets a status, and no option may lead to one the
  skill may not set (decision 9). The eight statuses and who sets them stay as `docs/decisions/` 0005 to 0008 leave
  them; only the maintainer sets Ready and Approved.
- *A new, renamed or removed config key*: no. The limits of a dialog are the harness's (decision 2), and "no person
  can answer" is decided as today: the environment variable the driver already sets, `/fix all`, and the headless run
  that `/story` and `/nightmill:bug` name today (decision 7); no key and no new variable is needed (decision 13).
- *A change to the slot marker format*: no. No script changes and no new slot step is reported; the extra round reports
  the step names of iteration 58.

**The manual check applies**: `skills` is in `verification.manualCheckPaths`, and seven files under `skills/` change.
The issue's Verification asks for it; its steps are under Tests. No path under `agents` or `hooks` changes: a role
still asks nothing.

**Shells.** No script under `scripts/` changes, so no smoke step. The new test is bash and runs wherever
`tests/check.sh` runs (bash on Linux and macOS, Git Bash on Windows). No PowerShell file is added. The one command the
skills gain, `printenv NIGHTMILL_RUN_STARTED`, exists in all three shells.

**Auto-merge** is not withheld by a path: no file under `.claude/` or `.github/` changes. **Hot file**:
`skills/workflow/SKILL.md` is in `parallel.hotFiles`.

## Facts this rests on

Read on `a3573c0` (branch `spec/106-decision-dialogs`, equal to `main`) on 2026-12-05.

- **The questions of today**, every place a skill waits for the maintainer (`git grep` for `Answer`, `ask`, `(yes / no)`
  under `skills/`):
  - `/story` step 1, the similar-issue question (``Similar issues exist (above). Answer `file anyway`, `use #<n>` or `do not file`.``), at each of its two searches; step 2, the epic when it is not clear and the new epic before it is created; step 3, the draft ("Show the draft to the maintainer and adjust").
  - `/nightmill:bug` step 1, the empty description; step 2, the similar-issue question; step 3, story or bug (``answer `file as bug`, or `do not file` ``); step 4, the area only when none or several fit and the priority only when the description states no effect (a fitting area and a priority the description gives are proposed without a question); step 5, the acceptance (``File this bug? Answer `file`, `do not file`, or say what to change.``).
  - `/nightmill:retro` step 4, the scope (`Which retrospective? Answer `code` (a full code review), `ci` (the CI time) or `both`.`), pinned word for word by `tests/lint.sh` line 735.
  - `/spec` and `/next` step 1, the budget question (`... Take #<n> "<title>" anyway, ...? (yes / no)`), with its rule
    for no person: "in a step of the driver (`NIGHTMILL_RUN_STARTED` is set), do not ask: print
    `Going on without asking: no one can answer in a driver step (#<n>).`".
  - `/spec`, `/next` and `/fix` (one bug): the final message of **When the rounds are used up** (workflow skill), the
    fixable case's ``Answer `extra round` to run it now`` and the decision case's `Decision needed:` block, which asks
    nothing and ends the run. `/fix all` "fixes every Ready bug without asking the maintainer anything".
  - `/nightmill:init` step 2, eight questions "One question per message, in this order", each "keep" or "change", and
    "defaults" at any point (iteration 1, `docs/specs/iteration-1-init-install-chat.md`, says the same); step 4, the plan
    ("apply all, or name the lines to skip").
  - The workflow skill asks one question, the priority tie of **Picking an issue** rule 2 (line 151, "On a tie ask the
    maintainer which, listing the tied issues"), asked by `/spec` and `/next` run without a number; `/fix` step 1
    (line 31, "ask the maintainer on a tie") asks the same for bugs. No test pins either sentence.
  - The leftover process of the room check (`skills/workflow/SKILL.md` line 513, "a stop is a separate step, only when
    the maintainer asks for it by process id and confirms that id before it runs") is no question a skill asks: it is a
    rule that the run never stops the process on its own and offers no stop; the stop and its confirmed id come from the
    maintainer's own message. It stays as it is.
  - `/check`, `/nightmill:status`, `/nightmill:models`, `/nightmill:control` and `/nightmill:triage` ask nothing.
- **The driver** (`scripts/drive.sh` line 611) starts every step as
  `NIGHTMILL_RUN_STARTED=<s> NIGHTMILL_ISSUES_LEFT=<k> claude -p "<prompt>"` with standard input from `/dev/null`; its
  steps are `/nightmill:next <N>` and `/nightmill:fix all`. Nothing else sets the variable.
- **How today's skills decide that no one can answer.** Three rules, and only the first reads anything:
  - `/spec` and `/next` step 1: the driver's variable, as quoted above.
  - `/story` step 1 (`skills/story/SKILL.md` lines 67 to 70, iteration 37 decision 9) and `/nightmill:bug` (line 20 for
    steps 3 to 5, lines 82 to 84 for the search; iteration 103 line 127 and lines 189 to 191) name the case: "a headless
    run such as `claude -p "/story ..."`, or an agent that follows these steps". They run no command and read no
    variable or key; the session applies the rule before the question, prints
    `Not filed: no one to answer whether #<n> is the same story. Run /story in a session with the maintainer.`,
    `Not filed: no one to answer whether #<n> is the same bug. Run /nightmill:bug in a session with the maintainer.` or
    `Not filed: no one to accept the draft. Run /nightmill:bug in a session with the maintainer.`, and files nothing.
    The absence of an answer is no signal a skill can wait for: a `claude -p` run ends at the session's final message,
    so a question printed there gets no reply in that run. Iteration 37's manual step 9 checks exactly this run.
  - The review rounds detect nothing: a headless run ends with the hand-over and the final message of today as its
    last output (iteration 58 decision 3, manual step 4). `/fix all` asks nothing by its own rule.
  The other questions of today (`/story`'s epic and draft, `/nightmill:retro`'s scope, `/nightmill:init`, the tie, the
  budget question outside a driver step) have no rule for no person: a headless run prints the question and ends.
- **The harness's question tool** in the installed Claude Code (2.1.337, read from its binary) is `AskUserQuestion`. Its
  schema: `questions` holds 1 to 4 questions, each with `question` (a sentence ending in `?`), `header` (a short chip),
  `options` of 2 to 4 entries, each `label` (1 to 5 words) and `description` ("what will happen if chosen ...
  trade-offs"), and `multiSelect`; "The 1-4 questions and 2-4 options bounds are hard schema constraints ... split into
  multiple calls instead". "Users will always be able to select "Other" to provide custom text input", and "If you
  recommend a specific option, make that the first option in the list and add "(Recommended)" at the end of the
  label". The hook of this plugin matches `Bash|PowerShell` only, so the guard never sees the tool.
- **`allowed-tools`.** The six skills `workflow spec next fix story check` must carry exactly one line, pinned by
  `tests/test-config-from-base.sh` (`grep -qxF -- "$allowed"`):
  `allowed-tools: Bash(git symbolic-ref -q --short refs/remotes/origin/HEAD *), Bash(git for-each-ref --count=1 *), Bash(MSYS_NO_PATHCONV=1 git show origin/*:.claude/nightmill.json *), Bash(echo "NO BASE CONFIG*"), Bash(cat .claude/nightmill.json *)`.
  `bug`, `retro` and `triage` have the same line, unpinned; `init` has
  `allowed-tools: Bash(cat .claude/nightmill.json *), Bash(echo "*no .claude/nightmill.json yet*")`.
  `tests/lint.sh` (lines 672 to 687) and `tests/test-skill-config-fallback.sh` check only that the rules cover the
  injection command, so a rule added after them passes both.
- **The tests that pin a question's words**: `tests/lint.sh` line 735 (the retro sentence); `tests/test-story-dedup.sh`
  (`` `file anyway` ``, `` `use #<n>` ``, `` `do not file` ``); `tests/test-bug-skill.sh` (the same three, `` `file` ``,
  `` `file as bug` ``); `tests/test-extra-round.sh` (`` `extra round` `` in the workflow skill). Each searches the joined
  file for a fixed string, so they stay green while the typed answers stay in the text (decision 8).
- **Comments.** `/init` allows `Bash(gh issue:*)` and `Bash(gh pr:*)`, which cover `gh issue comment` and
  `gh pr comment`. The skills that read comments back look for fixed first words (`Spec for #`, `Extra review round on
  PR #<pr>:`, `Stopped by a limit: `, `Triage recommendation: `); none begins `Decision record`.
- **Related issues** #559 (engine questions handed to the session) and #528, #518 (the web page) could not be read: `gh`
  failed with a certificate error from this machine. This spec takes from the story only that #559 depends on its shape;
  decision 4's form and decision 6's record are what #559 can build on.

## Decisions

**1. One section says how to ask.** The workflow skill gains a section `## Asking the maintainer`, between
`## Findings and fix rounds` and `## Parallel work`, holding decisions 2 to 10 (decision 4 as the form a skill
writes its questions in). Every skill that asks points
at it once ("Every question below is asked as **Asking the maintainer** in the `workflow` skill says.") and writes each
of its questions in the form of decision 4. A role (an agent file) still asks nothing, and a skill never hands a
question to a role.

**2. The tool and its limits.** A question is asked with `AskUserQuestion`. The limits are the harness's: at most 4
questions in one call, 2 to 4 options in one question, a label of 1 to 5 words, a header of at most 12 characters,
`multiSelect` always `false`. Of the 4 options, the last is always the chat option (decision 5), so a dialog holds **at
most 3 options of the skill's own**. A decision with more than 3 options of its own (an area or a priority out of a
longer list, an epic out of more than 3 candidates) is not cut: it is asked in the numbered form of decision 10, with
the line `More options than a dialog holds (<k>): answer in the chat.` above it. More than 4 decisions open at the same
point go in calls of 4, in the skill's order, each call made after the previous one is answered.

`allowed-tools` names the tool in the seven skills that ask: `story`, `bug`, `retro`, `init`, `spec`, `next`, `fix`.
Each of their lines ends, after the rules it has today, with exactly `, AskUserQuestion, Bash(printenv NIGHTMILL_RUN_STARTED)`.
`workflow`, `check`, `triage`, `status`, `models` and `control` ask nothing and keep their lines unchanged (the
dialogs written in the workflow skill, decision 11 and the `Tie` dialog of decision 12, are asked by `spec`, `next` and
`fix`, which follow it).

**3. One decision, one question; the decisions of one point together.** Each decision is one question of the call, never
two decisions in one question and never one decision split over two. *Decisions open at the same point* are those the
skill knows at the same step before it acts on any of them; they are put in the same call (up to the 4 of decision 2).
In these skills that is: the findings that need a decision in the decision case (decision 11), and the area and the
priority of `/nightmill:bug` step 4, which it settles independently of each other: when both are asked they are one
call of two dialogs, `Area` first; a question step 4 does not ask (exactly one area fits, or the description names a
priority or states an effect) is not in the call. When either of the two has more than 3 options, both are printed
together in the numbered form (decision 10), so they stay one point. Every other question of today depends on the
answer before it (the draft after the duplicate check, each of `/nightmill:init`'s questions on the value before) and
stays one question per call, in its order. `/nightmill:init` keeps "One question per message" of iteration 1: its questions are asked in sequence, each
proposing a detected default, not open at the same point.

**4. The form of a question in a skill's text.** Every question is written as one block, so a test can read it:

```
Dialog `<header>`: <the question, ending in ?>
- option `<label>`: <what choosing it leads to>. Costs: <what it costs>. Typed: `<answer>`[, `<answer>` ...]
```

one `- option` line per option of the skill's own, 1 to 3 lines (decision 2), in the order shown. The recommended
option, when the skill has one, is the first line and its label ends ` (Recommended)` inside the backticks; no other
line carries the mark. The skill has a recommendation exactly where its text of today proposes a value (init's
detected default and its plan, the extra round of the fixable case); nowhere else, so a question that only the
maintainer may decide (a duplicate, story or bug, a design choice) has none. `/nightmill:bug`'s proposed area or
priority is no question: it is proposed without one, as today, and shown in the draft of step 5.
`Typed:` lists the answers of today that choose this option (decision 8); an option new in this iteration lists its
label in lower case. The description passed to the tool is the text between the label and `Typed:`, both sentences.
The chat option is not written in the block: decision 5 adds it to every dialog. A question whose options come from
the run (the areas, the shown issue, the findings) writes its options with `<...>` placeholders and says where they
come from.

**5. The chat option.** Every dialog ends with the option `Answer in the chat`, description:
`Close this dialog and type the answer as a message; the run waits for it. Costs: nothing; the typed answers of today still work.`
Choosing it prints the question in the numbered form of decision 10 and waits for the maintainer's next message, which
is read as a typed answer (decision 8). The harness's own free-text entry ("Other") is a typed answer too.

**6. The record.** After the answers of one point are in, one comment holds them, its body exactly:

```
Decision record (/nightmill:<skill>, <the point>)

Question: <the question>
- <label>: <description>
- Answer in the chat
Answer: <the label chosen> (<dialog | chat: "<the reply, trimmed, at most 200 characters>">)
```

one `Question:` block per question of the point, in order, separated by a blank line; the options as shown, the
recommended one first with its mark. A typed reply that maps to no option is `Answer: none of the options (chat: "<reply>")`.
`<the point>` names the step: `similar issues`, `story or bug`, `area and priority`, `draft`, `epic`, `scope`, `budget`,
`tie`, `extra round`, `decisions of the review`, as the question's skill gives it. Where it goes:

- **a pull request is open in the run** (the extra round and the decision dialogs of `/spec`, `/next`, `/fix`):
  `gh pr comment <pr> --body-file <file>`;
- **else an issue the run works on** (the budget question of `/spec` and `/next`; the tie, on the issue chosen, right
  after the picking line): `gh issue comment <n> --body-file <file>`;
- **else an issue the run files later** (`/story`, `/nightmill:bug`; `/nightmill:retro`'s epic): the records of the run
  are kept and posted as one comment on that issue right after `gh issue create` (for `/nightmill:retro`, on the epic of
  its `Filed <k> stories under #<epic>.` line), before the board step;
- **else** (nothing filed, a run that stops, `/nightmill:init`): the records are printed in the final message under the
  line `Not recorded on GitHub: this run works on no issue or pull request.`

A comment that fails prints `The decision record could not be posted: <the first line of gh's message>.` and the run
goes on: the answer stands. No skill reads a `Decision record` comment back; it is the maintainer's trace. A question
nobody answered (decision 7) has no record: nothing was decided, and today's hand-over names it.

**7. Who can answer.** The rules of today, kept as they are (Facts), checked once per run before its first question.
No person can answer when any of these holds:

1. `printenv NIGHTMILL_RUN_STARTED` prints a value (exit zero, a non-empty line): the run is a driver step;
2. the run is `/fix all`, which asks nothing by its own rule;
3. the run is headless, the case `/story` and `/nightmill:bug` name today: a `claude -p` run outside the driver, or an
   agent that follows the skill's steps. As today nothing is read for it (no command, variable or key; none is added):
   the session applies the rule from its own run, before the question, because in such a run a printed question ends
   the run and no reply can come.

When none holds, a person can answer. A role never asks (decision 1), so no check is needed for it. Checking these
rules in the review rounds replaces iteration 58's "no detection" (decision 14); rule 3 is iteration 37 decision 9 and
iteration 103's no-one-to-answer rule, unchanged and not superseded.

When one holds, each question that has a rule for no person today does what it does today, word for word, with no
dialog and no numbered form (decision 10):

- `/spec` and `/next` in a driver step: `Going on without asking: no one can answer in a driver step (#<n>).`;
- `/story` and `/nightmill:bug` (rule 3): their `Not filed: no one to answer ...` and
  `Not filed: no one to accept the draft. ...` lines of Facts, at the questions their rules cover today; nothing is filed;
- the review rounds: today's final messages, which name the open decisions (decision 11, last point).

A question that has no rule for no person today (the last line of the Facts bullet on how today's skills decide it),
reached under rule 3, keeps today's outcome with the narrowest change: no dialog; the question goes out in the
numbered form, which is its text now, no answer arrives, the run ends, and nothing that needs the answer is done. In
every case where a pull request is involved it is opened before any question, as iteration 58 decision 3 has it.

**Open for the maintainer: those other questions in a headless run.** The rule above is the narrowest; the other
choice is a no-one-to-answer line of its own for each of them, which would be new lines and is not added here.

**8. The typed answers of today still work.** A reply typed in the chat, in the harness's free-text entry or after the
numbered form is trimmed and lower-cased and then, in this order:

1. a number `1` to `<k>` of the numbered form takes that option;
2. equal to an answer of an option's `Typed:` list takes that option;
3. equal to an option's label, lower-cased and without ` (recommended)`, takes that option;
4. otherwise the question's rule of today for "any other reply" applies, unchanged (ask once more; a second such reply
   counts as the safe answer; in the review rounds, decision 3 of iteration 58: no acceptance, and the reply is the
   maintainer's own instruction).

So `file anyway`, `use #<n>`, `do not file`, `file as bug`, `file`, `yes`, `no`, `extra round`, `code`, `ci`, `both`,
`keep`, `change` and `defaults` mean what they mean today. `use #<m>` with any shown number, not only the one offered
as an option, is read by its rule of today.

**9. No option does what the rules withhold.** No option leads to setting Ready or Approved, adding the label
`approved`, approving a pull request, merging a pull request in any way but the skill's own auto-merge step with its
rules unchanged, `--admin`, editing a decision record, or doing a story trigger's change inside the run. A finding whose
resolution would need one of these gets only `Leave it open` and the chat option (decision 11). A typed reply that asks
for one is handled by the Hard rules of the workflow skill, unchanged.

**10. The numbered form.** Only after decision 7 found that a person can answer (or for a question with no rule for no
person, its last paragraphs), and so never in place of a `Not filed: no one to answer ...` line: where the harness has
no dialog (the tool is not in the session's tool list, or its call returns an error or is refused), where a decision
has more than 3 options (decision 2), and after `Answer in the chat`, the question is printed as exactly:

```
Question: <the question>
1. <label>: <description>
2. <label>: <description>
<k>. Answer in the chat: say it in your own words.
Answer with the number or the label, or as before: <the Typed answers of every option, each in backticks, joined with ", ">.
```

the options in the dialog's order (the recommended one first, label with its mark). Several questions of one point are
printed one after the other, separated by a blank line, and answered one reply each, in order.

**11. The review rounds: the decision case is asked.** In `/spec`, `/next` and `/fix` with one bug, after the pull
request is open as today, when **When the rounds are used up** would make a proposal (the run held the review rounds
and no extra round ran on this pull request) and a person can answer:

- **The fixable case** asks one question in place of the line ``Answer `extra round` to run it now ...``, the rest of
  the final message as today:
  ```
  Dialog `Extra round`: Run one extra review round on PR #<pr>?
  - option `Extra round (Recommended)`: the <producer> role on <model> fixes the <b> blocking findings listed above, then the <reviewer> role on <model> reviews again. Costs: one more producer and one more review, the last round this pull request can have. Typed: `extra round`
  - option `Leave it as it is`: PR #<pr> stays open with auto-merge off and the findings in its Review section, for the maintainer to revise. Costs: nothing now; until the findings are fixed, a revision is the next step, not a merge. Typed: `leave it as it is`
  ```
  `Leave it as it is`, or a reply that chooses no option, prints the decline line of iteration 58 unchanged.
- **The decision case** asks one question per finding that needs a decision (and per open dispute), all in one call,
  more than 4 in calls of 4 (decision 2), after the `Decision needed:` and `Also open, fixable:` blocks of today (their
  first line keeps `so no extra round is proposed` word for word: the session proposes none; the answers may run it,
  decision 14):
  ```
  Dialog `Finding <i>`: <file>:<line> <text>: how is it resolved?
  - option `<a resolution, 1 to 5 words>`: <what the producer changes>. Costs: <what the change gives up or adds>. Typed: `<the label, lower-cased>`
  - option `<a second resolution>`: <what the producer changes>. Costs: <what the change gives up or adds>. Typed: `<the label, lower-cased>` (only when the finding, the issue, the spec or a decision names a second one)
  - option `Leave it open`: the finding stays open in the Review section, and PR #<pr> waits for the maintainer with auto-merge off. Costs: until someone decides, the pull request waits for a decision, not a merge. Typed: `leave it open`
  ```
  `<i>` counts the findings from 1, `<text>` cut to 80 characters in the question (in full in the record). The
  resolutions are at most 2, each one a way the finding's text, the issue, the spec or a decision record names; the
  session invents none and recommends none (the decision is the maintainer's). A finding of reason `a story trigger:`
  or `a conflict with <a decision record>` gets no resolution, only `Leave it open` (decision 9). The record of the
  point (`decisions of the review`) goes on the pull request.

  **The run goes on with the answers.** When every question chose a resolution (by the dialog or typed), each
  finding becomes fixable with the chosen resolution as its fix, and the run runs **the extra review round** of its
  skill at once, with no further question: the answers are its acceptance. The producer gets each such finding as
  `- blocking <file>:<line> <text>` followed by `  Decided by the maintainer: <label>: <description>`, with the fixable
  findings of `Also open, fixable:`. Everything else of the extra round is iteration 58 decision 6 and 7, unchanged:
  fix round `review.maxFixRounds + 1`, the `## Review` line `- Extra rounds used: 1 of 1, accepted by the maintainer`,
  at most one per pull request, the auto-merge step again with its rules. When any question chose `Leave it open`, or a
  reply chose no option, no round runs: the session prints
  `No extra round: PR #<pr> stays as it was opened, with auto-merge off; the decisions are recorded on it.` and the
  answers given are recorded all the same.
- After an extra round, in a resumed run and in `/fix all`, nothing is asked: the messages of today.
- With no person (decision 7: a driver step, `/fix all`, or a headless run outside the driver), the final messages of
  today, word for word: the fixable case keeps ``Answer `extra round` to run it now ...`` as the last output, as
  iteration 58's manual step 4 shows for a headless run, and no dialog or numbered form is printed.

**12. Every question, in the form of decision 4.** The skills write these blocks (`<…>` as the run gives them):

| Skill, step | Header and question | Options (label: Typed) | Recommended |
|---|---|---|---|
| `/story` 1, `/nightmill:bug` 2 | `Duplicate`: `Is this the same as an issue shown above?` | `File anyway`: `file anyway`; `Use #<n>` (`<n>` the first shown): `use #<n>`; `Do not file`: `do not file` | none |
| `/story` 2, epic not clear | `Epic`: `Which epic does this story belong to?` | up to 3 open epics `#<k> <title, cut to 4 words>`: `#<k>`; more than 3: the numbered form | none |
| `/story` 2, new epic | `New epic`: `Create the epic "<title>" for this story?` | `Create the epic`: `yes`; `Do not file`: `no` (no epic is created and the story is not filed, since `/story` files a story only under an epic: step 3's `Epic` field and step 5) | none |
| `/story` 3 | `Story draft`: `File this story as drafted?` | `File it`: `file`, `yes` | none |
| `/nightmill:bug` 1 | none: the empty description stays a typed question, it has no options | | |
| `/nightmill:bug` 3 | `Story or bug`: `This reads as a story, not a bug: <reason>. File it as a bug?` | `File as bug`: `file as bug`; `Do not file`: `do not file` | none |
| `/nightmill:bug` 4, only where step 4 asks today (no area or several fit; no priority named and no effect stated); both asked: one call of the two dialogs (decision 3) | `Area`: `Which area?` / `Priority`: `Which priority?` | the entries of `areas` / `board.priorities`, each: itself lower-cased; more than 3 in either: both in the numbered form | none |
| `/nightmill:bug` 5 | `Bug draft`: `File this bug?` | `File`: `file`, `yes`; `Do not file`: `do not file`, `no` | none |
| `/nightmill:retro` 4 | `Scope`: `Which retrospective?` | `Code`: `code`; `CI`: `ci`; `Both`: `both` | none |
| `/spec` 1, `/next` 1 | `Budget`: `The check is over its budget. Take #<n> "<title>" anyway[, a story outside epic #<budgetEpic>]?` | `Take it`: `yes`; `Do not take it`: `no` | none |
| `/spec` 1, `/next` 1 without a number, `/fix` 1 (workflow skill, **Picking an issue** rule 2) | `Tie`: `Which of the <k> tied issues at <status> and <priority> is taken?` | up to 3 tied issues `#<a> <title, cut to 4 words>`: `#<a>`, `<a>`; more than 3: the numbered form | none |
| `/spec`, `/next`, `/fix` | decision 11 | decision 11 | decision 11 |
| `/nightmill:init` 2, each of the 8 | `Setting` (written literally; the key is named in the question): `Keep <the proposed value> for <key>?` | `Keep (Recommended)`: `keep`; `Change it`: `change`; `Defaults for the rest`: `defaults` | `Keep` |
| `/nightmill:init` 4 | `Plan`: `Apply every line of the plan above?` | `Apply all (Recommended)`: `apply all`, `yes` | `Apply all` |

Each option's `<leads to>. Costs: <...>.` is written in the skill; for example `/story`'s `File anyway`: `the draft is
written and the issue filed beside #<n>. Costs: a possible duplicate on the board for the maintainer to close.`
`Change it` and a typed new value in `/nightmill:init`: a typed reply that is not `keep`, `change` or `defaults` is the
new value, as today; `Change it` asks for the value in the chat. The skipped lines of the plan and the changes of a
draft are given in the chat (`Answer in the chat`), as today. The `Typed:` lists hold every answer of today, so the
lines the tests search for stay (Facts). The retro sentence `Which retrospective? Answer ...` is replaced by its block.

The tie is written once, in rule 2 of **Picking an issue** of the workflow skill, in place of "On a tie ask the
maintainer which, listing the tied issues"; `/spec` and `/next` follow that rule, and `/fix` step 1 replaces "ask the
maintainer on a tie" with "on a tie ask the `Tie` dialog of the workflow skill", for the tied bugs:

```
Dialog `Tie`: Which of the <k> tied issues at <status> and <priority> is taken?
- option `#<a> <title, cut to 4 words>`: the run takes #<a> (one line per tied issue, from the listing, in its order) and prints its picking line. Costs: the other tied issues wait for a later run. Typed: `#<a>`, `<a>`
```

The reason of the picking line stays `highest priority of K <status> stories`, and the record (point `tie`) goes on
the issue chosen, after that line. A driver step always names its issue and `/fix all` asks nothing, so the tie has no
no-person case beyond decision 7's.

**13. No config key.** A project needs no value: the limits are the harness's (a key could not raise them), the
recommendation is the skill's, and whether a person can answer is decided by today's rules (decision 7). A key to turn dialogs off is not
asked for; the numbered form is the fallback.

**14. The rules of iteration 58 this replaces.** Criteria 6 and 8 of the story ask for what iteration 58 ruled out, so
this spec supersedes the rules below, and approving it is the maintainer's acceptance of that supersession. Every other
rule of `docs/specs/iteration-58-extra-review-round.md` stays.

- *No detection of a person.* Iteration 58 decision 3 (line 119, "no rule has to detect whether a person is present"),
  its Not done (line 408, "no detection of whether a person is at the terminal") and `skills/workflow/SKILL.md` line
  406 ("nothing detects whether a person is present"). New rule: decision 7 tells, once per run before its first
  question, whether a person can answer; a headless run still ends with the final message of today, as iteration 58
  has it. The rest of that Not done line stays: no question before the pull request opens.
- *Only `extra round` runs the round.* Iteration 58 decision 3 (lines 119 to 120), its Not done (line 401, "No round
  runs without the maintainer's `extra round`"), `skills/workflow/SKILL.md` lines 406 to 407, and the first line of
  "The extra review round" in `skills/spec/SKILL.md` (line 440), `skills/next/SKILL.md` (line 1268) and
  `skills/fix/SKILL.md` (line 919). New rule: the round runs on `extra round` (typed, or the `Extra round` option) in the
  fixable case, or on a resolution chosen for every decision question in the decision case (decision 11); any other
  reply runs nothing, as today.
- *The decision case proposes no round.* Iteration 58 decision 5 (line 148) and `skills/workflow/SKILL.md` line 432.
  New rule: the line stays word for word and the session still proposes no round; with a person, the decision dialogs
  follow it and their answers may run the one round. Without a person the decision case ends as today.

The bound of one extra round per pull request (iteration 58 decision 4), its cycle (6), its `## Review` line (7) and
`/fix all` (8) are unchanged. The other reading of "the run goes on with the answer" is under Left.

One rule outside iteration 58 ends too: `docs/specs/iteration-100-retrospective.md` lines 315 to 316, the scope is asked
"exactly" ``Which retrospective? Answer `code` (a full code review), `ci` (the CI time) or `both`.``; it is replaced by
the `Scope` block (decision 12), its answers and its second-reply rule unchanged. Iteration 37 decision 9 and
iteration 103's no-one-to-answer rule are not superseded (decision 7, rule 3).

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Every question a skill asks the maintainer is shown as a dialog with one entry per option | Decisions 1, 2, 4, 12 (Left: more than 3 options) |
| 2 | Each option says what choosing it leads to and what it costs | Decision 4 (`<leads to>. Costs: <cost>.`), 12 |
| 3 | The option the skill recommends, if it has one, comes first and is marked as recommended | Decision 4 (the mark and where a skill has one), 12 |
| 4 | Decisions that are open at the same point are shown together, one dialog per decision | Decisions 2 (calls of 4), 3, 11, 12 (`/nightmill:bug` step 4) |
| 5 | Every dialog has an option to answer in the chat instead, and an answer typed as today still works | Decisions 5, 8 |
| 6 | A finding that needs a decision is asked at that point when a person can answer, and the run goes on with the answer | Decisions 11 (the decision case), 14 |
| 7 | The decision, its options and the answer are recorded on the pull request or the issue the run works on | Decision 6 |
| 8 | When no person can answer, the run behaves as today and names the open decisions | Decisions 7 (today's three rules, the headless run included), 10 (never in place of a no-one-to-answer line), 11 (last point), 14 |
| 9 | No option sets Ready or Approved or merges a pull request the rules withhold from auto-merge | Decision 9, 11 (the extra round's auto-merge step unchanged) |
| 10 | Where the harness has no dialog, the question is printed with its options as numbered lines | Decision 10 |

## Tests

The skills are conversations, so as in `tests/test-extra-round.sh` the new **`tests/test-decision-dialogs.sh`** pins the
contracts in the text: it reads files joined (newlines to spaces, runs of spaces made one) and, for the blocks, line by
line; a missing text prints `FAIL: <file> does not say the dialog item: <text>`, a text that must be gone
`FAIL: <file> still says: <text>`. It takes the repository path as `$1` (default: its parent folder), is added to
`tests/check.sh` with `add bash test-decision-dialogs.sh`, as one more entry of the existing `map` lines of
`skills/workflow/*`, `skills/story/*`, `skills/bug/*`, `skills/init/*`, `skills/spec/*`, `skills/next/*` and
`skills/fix/*`, and in a new line `map skills/retro/* test-decision-dialogs.sh` (there is no `skills/retro/*` line
today). `W` is the workflow skill's section `## Asking the maintainer`; `A` the seven asking skills.

- Criterion 1: `W` says `AskUserQuestion`, `at most 4 questions in one call`, `at most 3 options of the skill's own` and
  `More options than a dialog holds (<k>): answer in the chat.`; each of `A` has `AskUserQuestion` on its
  `allowed-tools` line; each of `story`, `bug`, `retro`, `init`, `spec`, `next` has at least one `Dialog `` line, and
  `fix` (whose only dialogs are decision 11's and the tie, written in the workflow skill) says `Asking the maintainer`
  and ``the `Tie` dialog of the workflow skill`` and no longer says `ask the maintainer on a tie`; the workflow skill
  says ``Dialog `Tie`: Which of the <k> tied issues`` and no longer says `On a tie ask the maintainer which`; the `allowed-tools` lines
  of `workflow`, `check`, `triage`, `status`, `models`, `control` have no `AskUserQuestion`. The question lines of decision 12 are there: `/story` and `/nightmill:bug`
  ``Dialog `Duplicate`:``, `/nightmill:bug` ``Dialog `Story or bug`:`` and ``Dialog `Bug draft`:``, `/nightmill:retro`
  ``Dialog `Scope`: Which retrospective?``, `/spec` and `/next` ``Dialog `Budget`:``, `/nightmill:init`
  ``Dialog `Plan`:``, `W` ``Dialog `Extra round`:`` and ``Dialog `Finding <i>`:``.
- Criterion 2: every `- option `` line of every file under `skills/` has ` Costs: `; every `Dialog `` line is followed
  by 1 to 3 `- option `` lines; every header between the backticks of `Dialog `...`` has at most 12 characters.
- Criterion 3: of the `- option `` lines under `skills/`, only the first after a `Dialog `` line holds
  ` (Recommended)`, and only inside its label's backticks;
  `W` says ``is the first line and its label ends ` (Recommended)` ``.
- Criterion 4: `W` says `Each decision is one question of the call`, `Decisions open at the same point` and
  `all in one call, more than 4 in calls of 4`; `/nightmill:bug` says ``Dialog `Area`: Which area?``,
  ``Dialog `Priority`: Which priority?`` and `one call of two dialogs`, and no longer says
  `Which area? Answer one of:` or `Which priority? Answer one of:`.
- Criterion 5: `W` says `Answer in the chat` and `Answer with the number or the label, or as before:`; every
  `- option `` line has `Typed: `` ``; the existing pins stay green unchanged: `tests/test-story-dedup.sh`,
  `tests/test-bug-skill.sh`, `tests/test-extra-round.sh`.
- Criterion 6: `W` says `Decided by the maintainer: <label>: <description>`, `the answers are its acceptance` and
  `No extra round: PR #<pr> stays as it was opened, with auto-merge off; the decisions are recorded on it.`; `S`, `N`
  and `F` (the skills `spec`, `next`, `fix`) each say `Decided by the maintainer:`.
- Criterion 7: `W` says `Decision record (/nightmill:<skill>, <the point>)`, `gh pr comment <pr> --body-file`,
  `gh issue comment <n> --body-file`, `Not recorded on GitHub: this run works on no issue or pull request.` and
  `The decision record could not be posted:`; `/story`, `/nightmill:bug` and `/nightmill:retro` each say
  `Decision record`.
- Criterion 8: `W` says `printenv NIGHTMILL_RUN_STARTED`, ``a `claude -p` run outside the driver`` and
  ``never in place of a `Not filed: no one to answer ...` line``; each of `A` has `Bash(printenv NIGHTMILL_RUN_STARTED)`
  on its `allowed-tools` line; `/spec` and `/next` still say `Going on without asking: no one can answer in a driver step (#<n>).`;
  `/story` still says `a headless run such as` and
  `Not filed: no one to answer whether #<n> is the same story. Run /story in a session with the maintainer.`;
  `/nightmill:bug` still says `a headless run such as`,
  `Not filed: no one to answer whether #<n> is the same bug. Run /nightmill:bug in a session with the maintainer.` and
  `Not filed: no one to accept the draft. Run /nightmill:bug in a session with the maintainer.`; `/fix` still says
  `proposes no extra round`; `W` still says `Decision needed:` and ``Answer `extra round` to run it now`` (the
  messages of today).
- Criterion 9: no label of a `- option `` line under `skills/`, lower-cased, holds `merge`, `ready`, `approve` or
  `admin`; `W` says `No option leads to setting Ready or Approved`; in every `- option `` line under `skills/`, with
  `auto-merge` and `not a merge` taken out, `merge` does not occur (iteration 58 decision 5), and `W` says
  `a revision is the next step, not a merge` and `waits for a decision, not a merge`.
- Criterion 10: `W` holds the numbered form's lines `Question: <the question>`, `1. <label>: <description>` and
  `<k>. Answer in the chat: say it in your own words.`.

**Changed pins.** `tests/lint.sh` line 735 searches ``Dialog `Scope`: Which retrospective?`` and the three
`Typed: `code``, `Typed: `ci``, `Typed: `both`` in place of the old sentence, with the failure text
`FAIL: $rs does not ask the scope as a dialog: Dialog `Scope`: Which retrospective?`. `tests/test-config-from-base.sh`
holds two lines: `allowed` for `workflow` and `check` as today, and `allowed_ask` (`allowed` followed by
`, AskUserQuestion, Bash(printenv NIGHTMILL_RUN_STARTED)`) for `spec`, `next`, `fix`, `story`; the loop picks the line
by the skill's name and its failure text names which line was expected. `tests/lint.sh` and
`tests/test-skill-config-fallback.sh` need no change (Facts).

**Only the manual check can show** that the dialogs appear and read well, that an answer goes on the right way, that
the records land where decision 6 says, and that a driver step asks nothing and a headless run prints today's lines. Its steps, in a scratch project with
`/init` done and a board, started with `claude --plugin-dir <this checkout>`:

1. `/story` with an idea whose title repeats an existing issue: the `Duplicate` dialog with three options and
   `Answer in the chat`; choose `Answer in the chat` and type `file anyway`: the numbered form, then the draft; the
   `Story draft` dialog; `File it`: the issue is filed and has one `Decision record (/nightmill:story, ...)` comment
   with both questions.
2. `/nightmill:bug` with a description that reads as a story: the `Story or bug` dialog; choose `Do not file`: nothing
   filed, the record printed under `Not recorded on GitHub: ...`.
3. `/nightmill:bug` in a project with 3 areas and a description that fits none and states no effect: one call with
   the `Area` and `Priority` dialogs; the record has one point `area and priority`. With 5 areas: both printed in the
   numbered form, the area's with `More options than a dialog holds (5): answer in the chat.`; answer `2`: the second
   area. With a description that fits one area: only the `Priority` dialog.
4. `/nightmill:retro` with no argument: the `Scope` dialog with `Code`, `CI`, `Both`; type `ci` in the free-text entry:
   the CI scope runs.
5. `/nightmill:init` in an unconfigured repository: one dialog per question, `Keep (Recommended)` first; answer one
   with a typed value; `Defaults for the rest`; the `Plan` dialog.
6. `/spec` on a Ready story whose criterion leaves two designs open, with `review.maxFixRounds` 0 on the base branch:
   the pull request opens with auto-merge off, then one `Finding <i>` dialog per finding that needs a decision; choose a
   resolution for each: the extra round runs at once, the writer's prompt has `Decided by the maintainer:`, the body
   has `- Extra rounds used: 1 of 1, accepted by the maintainer`, and the pull request has one `Decision record` comment.
   Run it again choosing `Leave it open`: no round, the no-extra-round line, the record on the pull request.
7. `/next <N>` on an Approved story whose review ends with a fixable blocking finding: the `Extra round` dialog with
   `Extra round (Recommended)` first; type `extra round`: the round runs as in iteration 58.
8. A driver step: `NIGHTMILL_RUN_STARTED=1 claude -p "/nightmill:next <N>" --plugin-dir <this checkout> --permission-mode manual`
   on a story whose review ends with a blocking finding: no dialog, the final message of today word for word, the run
   ends by itself.
9. With the tool denied (`--disallowedTools AskUserQuestion`), `/nightmill:retro`: the numbered form of decision 10.
10. Headless, outside the driver (`NIGHTMILL_RUN_STARTED` unset):
    `claude -p --plugin-dir <this checkout> "/nightmill:story <an idea whose title repeats an existing issue>"`:
    `Not filed: no one to answer whether #<n> is the same story. ...`, no dialog and no numbered form, nothing created
    (iteration 37's manual step 9, unchanged); the same with `/nightmill:bug` and a description that repeats an issue:
    `Not filed: no one to answer whether #<n> is the same bug. ...`; and
    `claude -p "/nightmill:next <N>" --plugin-dir <this checkout> --permission-mode manual` on a story whose review ends
    with a fixable blocking finding: the fixable message of today, with ``Answer `extra round` to run it now``, as the
    last output (iteration 58's manual step 4), and the run ends by itself.

## Files touched

- `skills/workflow/SKILL.md`: the new section `## Asking the maintainer` (decisions 2 to 10, decision 4 as the form);
  in **Picking an issue** rule 2, the `Tie` block of decision 12 in place of the tie sentence; in **When the rounds
  are used up**, decision 11 (the two dialogs, the producer's `Decided by the maintainer:`
  line, the no-extra-round line for the decision case, the record on the pull request).
- `skills/story/SKILL.md`: `allowed-tools`; the pointer line; the blocks `Duplicate`, `Epic`, `New epic`,
  `Story draft`; the record posted after `gh issue create`; its `No one to answer` rule unchanged.
- `skills/bug/SKILL.md`: `allowed-tools`; the pointer line; the blocks `Duplicate`, `Story or bug`, `Area`,
  `Priority`, `Bug draft`; in step 4, `Area` and `Priority` asked as one call of two dialogs when both are asked (a
  question not asked is not in the call); the record after `gh issue create`; its two `No one to answer` rules
  unchanged.
- `skills/retro/SKILL.md`: `allowed-tools`; step 4's block `Scope` in place of the sentence; the record on the epic.
- `skills/init/SKILL.md`: `allowed-tools`; step 2's block per question (still one per message), step 4's `Plan` block;
  the record printed in the report.
- `skills/spec/SKILL.md`, `skills/next/SKILL.md`: `allowed-tools`; step 1's `Budget` block and its record on the issue;
  the final message and "The extra review round" name decision 11 (the round also runs on the answers of the decision
  dialogs, and the producer gets the `Decided by the maintainer:` lines).
- `skills/fix/SKILL.md`: `allowed-tools`; the pointer line; step 1's tie points at the workflow skill's `Tie` dialog;
  the same as `/next` for one bug in the final message and "The extra review round"; no `Dialog` block of its own (its
  dialogs are decision 11's and the tie, in the workflow skill);
  `/fix all` unchanged.
- `tests/test-decision-dialogs.sh`: new, the pins under Tests.
- `tests/lint.sh`: the retro pin (under Tests).
- `tests/test-config-from-base.sh`: the two `allowed-tools` lines.
- `tests/check.sh`: the `add` line, the entry in seven `map` lines and the new `map skills/retro/*` line.
- `CHANGELOG.md`, under `Unreleased`:

  ```
  - Iteration 106 (#561): a question a skill asks the maintainer is a dialog (the harness's AskUserQuestion): one
    question per decision, each option saying what it leads to and what it costs, the recommended one first and
    marked, and always "Answer in the chat"; the typed answers of today still work, and without the tool the
    question is printed as numbered lines. In /spec, /next and /fix a finding that needs a decision is asked when a
    person is at the session, and the answers go into the one extra review round; the decisions and answers are
    recorded as a comment on the pull request or the issue. A driver step asks nothing, and a headless run prints the
    no-one-to-answer lines of /story and /nightmill:bug and ends as before. No new key, no marker change.
  ```

## Risks

- **The harness's limits move.** The bounds 4 and 4 are read from Claude Code 2.1.337; a later version may change
  them. The skill text names the numbers once, in the workflow skill, and the numbered form catches a refused call.
- **Resolutions are the session's reading.** A resolution the session names for a finding may be wrong or slanted;
  the session recommends none, the maintainer chooses, and the extra round's review checks the fix. `Leave it open`
  and the chat are always there.
- **A headless run outside the driver** is told by no variable (decision 7, rule 3): as today, the session applies the
  rule from its own run. If it misses that, at a `/story` or `/nightmill:bug` question the dialog call fails and the
  numbered form goes out in place of the `Not filed:` line; the run still ends with nothing filed, since nothing is
  filed before an answer. The driver's own steps are safe by rule 1, which reads the variable.
- **More comments.** A run with a budget question or decisions adds one comment per point; they begin `Decision
  record`, which no skill reads, so no resume logic is misled.
- **`/nightmill:triage`'s line.** Iteration 105 gave triage "exactly the allowed-tools line of skills/story/SKILL.md";
  after this iteration the two differ, by design (triage asks nothing), and that rule of iteration 105
  (`docs/specs/iteration-105-triage.md` line 74) ends here: triage keeps the line it has. No test pins their equality.

## Size estimate

M: about 385 changed lines. The workflow skill about 95, `/story` about 30, `/nightmill:bug` about 45, `/nightmill:retro`
about 12, `/nightmill:init` about 30, `/spec` about 20, `/next` about 20, `/fix` about 15, the new test about 100,
`tests/lint.sh` 3, `tests/test-config-from-base.sh` about 6, `tests/check.sh` 9, the CHANGELOG 8.

## Not done

- No change to who decides: the maintainer answers what the maintainer answers today; no new question is asked where
  the skills ask none today, except the explicit acceptance of `/story`'s draft, which today is "adjust" without a word.
- No decision on the web page (#518, #528) and no hand-over of the engine's questions (#559).
- No question inside a role: the agent files do not change.
- No question in a driver step, in `/fix all` or where today's `No one to answer` rules apply; their final messages
  and lines stay word for word.
- No second extra round: the decision dialogs feed the one extra round of iteration 58, and none is asked after it.
- `/nightmill:init` keeps one question per message; its questions are not grouped.
- No config key, no README change, no change to the findings format or the `## Review` section.
- No skill reads a `Decision record` comment back, and none is edited or deleted.

## Left

- **More than 3 options.** Criterion 1 asks for one entry per option, which a dialog cannot hold beyond 3 options of the
  skill's own (4 with the chat option). This spec prints such a question in the numbered form, one line per option
  (decision 2); the maintainer may prefer dropping the explicit chat option and counting the harness's own free-text
  entry as it, which would allow 4.
- **Decisions open at the same point.** Only the review's decision findings and `/nightmill:bug`'s area and priority
  are treated as open at the same point (decision 3); `/nightmill:init`'s questions stay one per message because iteration 1 says so. If the maintainer reads
  criterion 4 as grouping init's questions, iteration 1's rule changes with it.
- **The answers start the extra round.** Decision 11 reads "the run goes on with the answer" as the one extra round of
  iteration 58, accepted by the answers, so a pull request still gets at most one; a design where the answers are only
  recorded and a revision waits for the maintainer is the other reading.
- **The other questions in a headless run** (decision 7, its open choice): the numbered form and no answer, or a
  no-one-to-answer line of their own.
- **#559, #528, #518** could not be read from this machine (Facts); the shape here is taken from the story alone.
