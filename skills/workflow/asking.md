## Asking the maintainer

Every question a skill asks the maintainer is asked as this section says. A role (an agent file) asks nothing, and a
skill never hands a question to a role.

**The tool and its limits.** A question is asked with the harness's question tool `AskUserQuestion`. The limits are
the harness's: at most 4 questions in one call, 2 to 4 options in one question, a label of 1 to 5 words, a header of
at most 12 characters, `multiSelect` always `false`. Of the 4 options the last is always the chat option (below), so a
dialog holds at most 3 options of the skill's own. A decision with more than 3 options of its own (an area or a
priority out of a longer list, an epic out of more than 3 candidates) is not cut: it is asked in the numbered form
(below), with the line `More options than a dialog holds (<k>): answer in the chat.` above it. More than 4 decisions
open at the same point go in calls of 4, in the skill's order, each call made after the previous one is answered.

**One decision, one question.** Each decision is one question of the call, never two decisions in one question and
never one decision split over two. Decisions open at the same point (those the skill knows at the same step before it
acts on any of them) are put in the same call, up to 4: the findings that need a decision in the decision case of
**When the rounds are used up**, and the area and the priority of `/nightmill:bug` step 4. Every other question depends
on the answer before it and is one call of its own, in its order; `/nightmill:init` asks one question per message.

**The form.** A skill writes each question as one block:

```
Dialog `<header>`: <the question, ending in ?>
- option `<label>`: <what choosing it leads to>. Costs: <what it costs>. Typed: `<answer>`[, `<answer>` ...]
```

one `- option` line per option of the skill's own, 1 to 3 lines, in the order shown. The recommended option, when the
skill has one, is the first line and its label ends ` (Recommended)` inside the backticks; no other line carries the
mark. A skill has a recommendation only where its text proposes a value (init's detected default and its plan, the
extra round of the fixable case); a question only the maintainer may decide (a duplicate, story or bug, a design
choice) has none. `Typed:` lists the typed answers that choose the option. The tool gets the header, the question,
each label and, as the option's description, the text between the label and `Typed:` (both sentences). A question
whose options come from the run writes them with `<...>` placeholders and says where they come from.

**The chat option.** Every dialog ends with one more option, `Answer in the chat`, description
`Close this dialog and type the answer as a message; the run waits for it. Costs: nothing; the typed answers of today still work.`
Choosing it prints the question in the numbered form and waits for the maintainer's next message, which is read as a
typed answer. The harness's own free-text entry ("Other") is a typed answer too.

**Typed answers.** A reply typed in the chat, in the free-text entry or after the numbered form is trimmed and
lower-cased and then, in this order: a number `1` to `<k>` of the numbered form takes that option; equal to an answer of
an option's `Typed:` list takes that option; equal to an option's label, lower-cased and without ` (recommended)`,
takes that option; otherwise the question's own rule for any other reply applies, unchanged (in the review rounds: no
acceptance, and the reply is the maintainer's own instruction). `use #<m>` with any shown number is read by its rule.

**Who can answer.** Checked once per run, before its first question. No person can answer when any of these holds:

1. `printenv NIGHTMILL_RUN_STARTED` prints a value (exit zero, a non-empty line): the run is a driver step;
2. the run is `/fix all`, which asks nothing by its own rule;
3. the run is headless: a `claude -p` run outside the driver, or an agent that follows the skill's steps. Nothing is
   read for it; the session applies the rule from its own run, before the question, because in such a run a printed
   question ends the run and no reply can come.

When none holds, a person can answer. When one holds, each question that has a rule for no person does what that rule
says, word for word, with no dialog and no numbered form: `/spec` and `/next` in a driver step print
`Going on without asking: no one can answer in a driver step (#<n>).`; `/story` and `/nightmill:bug` print their
`Not filed: no one to answer ...` and `Not filed: no one to accept the draft. ...` lines and file nothing; the review
rounds end with the final messages of **When the rounds are used up**, which name the open decisions. A question with
no such rule, reached under rule 3, gets no dialog: it goes out in the numbered form, no answer arrives, the run ends,
and nothing that needs the answer is done. Where a pull request is involved it is opened before any question.

**The numbered form.** Only after a person was found able to answer (or for a question with no rule for no person,
as just said), and so never in place of a `Not filed: no one to answer ...` line: where the harness has no dialog (the
tool is not in the session's tool list, or its call returns an error or is refused), where a decision has more than 3
options, and after `Answer in the chat`, the question is printed as exactly:

```
Question: <the question>
1. <label>: <description>
2. <label>: <description>
<k>. Answer in the chat: say it in your own words.
Answer with the number or the label, or as before: <the Typed answers of every option, each in backticks, joined with ", ">.
```

the options in the dialog's order (the recommended one first, its label with the mark). Several questions of one point
are printed one after the other, separated by a blank line, and answered one reply each, in order.

**No option does what the rules withhold.** No option leads to setting Ready or Approved, adding the label `approved`,
approving a pull request, merging a pull request in any way but the skill's own auto-merge step with its rules
unchanged, `--admin`, editing a decision record, or doing a story trigger's change inside the run. A finding whose
resolution would need one of these gets only `Leave it open` and the chat option. A typed reply that asks for one is
handled by the Hard rules, unchanged.

**The record.** After the answers of one point are in, one comment holds them, its body exactly:

```
Decision record (/nightmill:<skill>, <the point>)

Question: <the question>
- <label>: <description>
- Answer in the chat
Answer: <the label chosen> (<dialog | chat: "<the reply, trimmed, at most 200 characters>">)
```

one `Question:` block per question of the point, in order, separated by a blank line; the options as shown, the
recommended one first with its mark. A typed reply that maps to no option is
`Answer: none of the options (chat: "<reply>")`. `<the point>` names the step: `similar issues`, `story or bug`,
`area and priority`, `draft`, `epic`, `scope`, `budget`, `tie`, `extra round`, `decisions of the review`. Where it
goes:

- a pull request is open in the run (the extra round and the decision dialogs of `/spec`, `/next`, `/fix`):
  `gh pr comment <pr> --body-file <file>`;
- else an issue the run works on (the budget question of `/spec` and `/next`; the tie, on the issue chosen, right
  after the picking line): `gh issue comment <n> --body-file <file>`;
- else an issue the run files later (`/story`, `/nightmill:bug`; `/nightmill:retro`'s epic): the records of the run
  are kept and posted as one comment on that issue right after `gh issue create` (for `/nightmill:retro`, on the epic
  of its `Filed <k> stories under #<epic>.` line), before the board step;
- else (nothing filed, a run that stops, `/nightmill:init`): the records are printed in the final message under the
  line `Not recorded on GitHub: this run works on no issue or pull request.`

A comment that fails prints `The decision record could not be posted: <the first line of gh's message>.` and the run
goes on: the answer stands. No skill reads a `Decision record` comment back. A question nobody answered has no record:
nothing was decided, and the hand-over names it.

