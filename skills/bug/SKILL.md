---
name: bug
description: Turn the maintainer's short description of a defect into a bug issue on the board at Backlog, filed from the bug form. Use when asked to file, write or report a bug.
argument-hint: <short description>
allowed-tools: Bash(git symbolic-ref -q --short refs/remotes/origin/HEAD *), Bash(git for-each-ref --count=1 *), Bash(MSYS_NO_PATHCONV=1 git show origin/*:.claude/nightmill.json *), Bash(echo "NO BASE CONFIG*"), Bash(cat .claude/nightmill.json *), AskUserQuestion, Bash(printenv NIGHTMILL_RUN_STARTED)
---

Turn this description into a bug issue: $ARGUMENTS

**Fixed lines.** `line.sh <key> <name>=<value>...` stands for
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/line.sh" <key> '<name>=<value>'...` (each argument in single quotes, a `'` in a
value written `'\''`): print, post or pass on the lines it prints unchanged, byte for byte. When it exits other than 0,
stop with the line it printed, or, when it printed none, with
`Stopped: line.sh could not run: <the first line of its answer, or "exit <c>">`, as for the skill's other `Stopped:`
lines.

Every question below is asked as **Asking the maintainer** in the `workflow` skill says.

Project configuration on the base branch (`origin/HEAD:.claude/nightmill.json`; the first line names the base ref; see **The configuration** in the `workflow` skill):

!`git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || git for-each-ref --count=1 --format="NO origin/HEAD, but %(refname)" refs/remotes/origin; MSYS_NO_PATHCONV=1 git show origin/HEAD:.claude/nightmill.json 2>/dev/null || echo "NO BASE CONFIG: read .claude/nightmill.json of the working tree (cat .claude/nightmill.json); without it, run /nightmill:init first"`

Read the configuration first. *The maintainer* is `maintainer.name`; `<owner>`, `<repo>`, `<project>` come
from `github`; label names from `labels`; areas from `areas`. Where this text and the configuration
disagree, the configuration wins.

**Workflow sections.** The rules this skill cites from the `workflow` skill are in its section files. Read each with
the Read tool once per run, at the point named here and not earlier; a run that never reaches a point does not read
its file, and a run resumed at a later step reads, before that step, each file whose point lies before it:
- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/asking.md` ("Asking the maintainer"): before the run's first question.
- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/parallel.md` ("Parallel work"): before the first gate call.

This skill is `/nightmill:bug`: bare `/bug` is Claude Code's own command. Follow the steps in this order.

**No one to answer.** Every question below goes to the maintainer. When no person can answer the question of step 3,
a question of step 4 or the acceptance of step 5 (a headless run such as `claude -p "/nightmill:bug ..."`, or an agent
that follows these steps), create nothing; print
`Not filed: no one to accept the draft. Run /nightmill:bug in a session with the maintainer.` and stop. The question of
the search has its own line (step 2).

1. **The configuration, the form and the description.**
   - Read the configuration from the injection above; on `NO BASE CONFIG`, run `cat .claude/nightmill.json`. Neither
     found: print `Not filed: no .claude/nightmill.json; run /nightmill:init first.` and stop.
   - Read the form `.github/ISSUE_TEMPLATE/bug.yml` with the Read tool. Missing: print
     `Not filed: .github/ISSUE_TEMPLATE/bug.yml is missing; run /nightmill:init, which writes the issue forms.` and stop.
   - An empty description: ask `Describe the bug in a sentence or more.` once; still empty, or no answer: print
     `Not filed: no description.` and stop.
2. **Look for an existing issue first.** Do this before anything else: before the story question, the area, the
   priority and the draft, so no work is done for a duplicate.
   - **Two searches.** The first runs now, on the description. The second runs in step 7, after the gate and right
     before the issue is created, on the accepted draft's title: everything below holds for it with the title in place
     of the description; it asks only about similar issues the first search did not show, and with none it creates
     the issue. Each search runs at most once per run, so nothing loops.
   - **Key words.** A text (the description, or an issue's title) is reduced to key words: a leading `[...] `
     (`[Story] `, `[Bug] `, `[Epic] `, `[Idea] `) is removed, the text is lower-cased, every character that is not a
     letter or a digit becomes a space, it is split on spaces, words of 1 character and these 53 stop words are
     dropped: `a an the and or but of to in on at by for from with without into onto is are was were be been it its
     this that these those as not no when then than if so do does can has have one all every any before after story
     bug epic idea`, and duplicates are dropped. For comparing, a word longer than 3 characters that ends in `s` but
     not `ss` loses the `s` (`looks` becomes `look`, `issues` becomes `issue`, `class` stays).
   - **What GitHub searches.** The first 8 key words of the description, in its order, each as written and in its
     other form (the word without its `s` when the `s` rule removed one, else the word with `s` added), joined with
     ` OR `, at most 16 words:
     `gh issue list --state all --search "<w1> OR <w1'> OR ... OR <w8'> in:title" --limit 100 --json number,title,state,stateReason,labels,url`
     No label filter and no state filter beyond all states: open and closed issues of every label come back. GitHub
     returns the candidates; you decide which are similar. A description with no key word is not searched: ask for
     the description in more words and file nothing until it has one.
   - **Similar.** A candidate is similar when either holds. *Same title:* its title, reduced up to the split (prefix
     removed, lower-cased, non-letters and non-digits as spaces, spaces collapsed, nothing dropped), equals the
     description reduced the same way. *Shared words:* it shares at least 2 key words with the description (after the
     `s` rule) and at least half of the description's key words, rounded up. A description of 1 key word is therefore
     matched only by the same title.
   - **What is shown.** At most 5 similar issues, ordered: same title first, then more shared words, then open before
     closed, then the higher number. One line each:
     `#<number> <title> — <open | closed as completed | closed as not planned> — <labels, comma-separated> — <url>`.
     More than 5 similar issues adds one line `... and <k> more`. A closed issue's line says how it was closed; every
     line lists the issue's labels, whatever they are. No similar issue prints
     `No similar issue found (open and closed, any label).` and you go on; no question is asked.
   - **The limit.** When a search returns exactly 100 issues, its limit, print
     `The search hit its limit of 100 issues: older issues may not have been checked.` With no similar issue among
     them, go on as when nothing similar was found: no question is asked and the issue is filed as usual. With similar
     ones, show them and ask as below. This holds for the first and the second search alike.
   - **The question.** When similar issues are shown, ask (`<n>` the first issue shown):

     ```
     Dialog `Duplicate`: Is this the same as an issue shown above?
     - option `File anyway`: the run goes on with step 3 and files the bug beside #<n> (at the second search: filed now). Costs: a possible duplicate on the board for the maintainer to close. Typed: `file anyway`
     - option `Use #<n>`: nothing is created and nothing is changed on #<n>. Costs: the description is not filed on its own; what it adds to #<n> is the maintainer's to write there. Typed: `use #<n>`
     - option `Do not file`: nothing is created and the run stops. Costs: the defect is not on the board unless it is filed again later. Typed: `do not file`
     ```

     The whole reply or the option chosen, trimmed and lower-cased:
     - equals `file anyway`: at the first search, go on with step 3 and the rest; at the second search, create the
       issue now: no third search, no return to the draft.
     - equals `use #<n>` with a shown number: nothing is created and nothing is changed on #<n>; print
       `Not filed: #<n> is the existing issue.` and stop, at either search.
     - equals `do not file`, or no answer: print `Not filed: possible duplicate of #<n>.` and stop, at either search.
     - any other reply, `yes` included: ask once more; a second such reply counts as `do not file`, at either search.

     Only `file anyway` files past a similar issue. The draft is still shown before creating (step 5).
   - **The search fails.** `gh` is missing, not logged in, offline, rate-limited or exits non-zero: print
     `Not filed: the search for existing issues failed: <gh's message>. Nothing was created; run /nightmill:bug again when gh works.`
     and stop. Do not offer to file without the search.
   - **No one to answer the search.** When the question would be asked and no person can answer, do not file; print
     `Not filed: no one to answer whether #<n> is the same bug. Run /nightmill:bug in a session with the maintainer.`
     With no similar issue, go on as usual.
3. **Story or bug.** The description *reads as a story* when either holds:
   - it asks for behaviour that nothing shipped promises (a new skill, command, flag, option, config key, status,
     board field or form field) instead of describing shipped behaviour that differs from what the project's README,
     docs, specs, skill text, messages or tests say it does; or
   - what should happen needs one of `escalation.storyTriggers`.

   Then ask:

   ```
   Dialog `Story or bug`: This reads as a story, not a bug: <the reason, one clause>. File it as a bug?
   - option `File as bug`: the run goes on with step 4 and files it as a bug. Costs: what may be a story is fixed as a bug, with no spec. Typed: `file as bug`
   - option `Do not file`: nothing is created; the maintainer can file it with /nightmill:story. Costs: it is not on the board until it is filed as a story. Typed: `do not file`
   ```

   The whole reply or the option chosen, trimmed and lower-cased: `file as bug` goes on with step 4; `do not file`, or no answer, prints
   `Not filed: it reads as a story; the maintainer can file it with /nightmill:story.` and stops; any other reply asks
   once more, and a second such reply counts as `do not file`. Otherwise print nothing for this step. You do not
   decide that a bug is a story: the maintainer does. Never create a story, never add the story or needs-spec label,
   and never run the story skill yourself.
4. **Area and priority.** One area and one priority per bug.
   - **Area.** An area of `areas` *fits* when the description names it, names a file or folder of the repository whose
     path starts with it, or is about a thing that belongs to it. Exactly one fits: propose it. None or more than one:
     ask the `Area` dialog below.
   - **Priority.** The order of `board.priorities` is highest first. When the description names one of them as the
     priority (`priority high`, `high priority`, `prio: low`; compared lower-cased), propose that one. Otherwise
     propose by the effect the description states, by position: data loss, a security hole, or a hard rule of the
     workflow skill broken: the first; a skill or script that stops with no workaround: the second (the first when the
     list has fewer than 4 entries); a wrong result with a workaround: the one before the last (the last when the list
     has fewer than 3 entries); wording, layout or a message only, with no wrong result: the last. The description
     states no effect: ask the `Priority` dialog below.
   - **The questions.** The area and the priority are settled independently of each other, so when both are asked
     they are one call of two dialogs, `Area` first; a question this step does not ask (exactly one area fits, or the
     description names a priority or states an effect) is not in the call. When either has more than 3 entries, both
     are printed together in the numbered form, the line `More options than a dialog holds (<k>): answer in the chat.`
     above the one that has more, so they stay one point:

     ```
     Dialog `Area`: Which area?
     - option `<an entry of areas>`: the bug is filed with this area, its label and its board field (one line per entry of `areas`, in its order). Costs: the other areas do not get it; it can still be changed in the draft. Typed: `<the entry, lower-cased>`
     ```

     ```
     Dialog `Priority`: Which priority?
     - option `<an entry of board.priorities>`: the bug is filed with this priority, its label and its board field (one line per entry, in the order of `board.priorities`). Costs: it ranks on the board where this priority ranks; it can still be changed in the draft. Typed: `<the entry, lower-cased>`
     ```
   - **The answers.** A reply, trimmed and lower-cased, equal to an entry lower-cased takes that entry. Any other reply
     asks once more; a second such reply, or no answer, prints `Not filed: no area chosen.` or
     `Not filed: no priority chosen.` and stops.

   A proposed area or priority is shown in the draft and can be changed there (step 5).
5. **The draft and the acceptance.**
   - **Title:** `[Bug] <title>`, `<title>` one line that says what goes wrong (not the fix).
   - **Body:** one section per field of `.github/ISSUE_TEMPLATE/bug.yml`, in the form's order, each
     `### <the field's label>`, a blank line and the value, sections separated by a blank line. Read the labels from
     the form at run time; do not write them from memory. The values:
     - the area field: the chosen area;
     - what happens and what should happen: from the description and from what you have seen in this conversation
       (files read, commands run and their output); file paths and names in backticks;
     - how to reproduce: numbered steps (setup, commands run, steps taken);
     - evidence: output, logs or measurements you have; a guess is written as a guess ("a guess to confirm, not a
       measurement"), never as a fact. With none: `_No response_` (what GitHub writes for an empty form field);
     - the invariants: every option of the form, in its order, `- [x] <text>` for those the fix must respect, else
       `- [ ] <text>`.
     - Nothing is invented. A required field you cannot fill from the description or the conversation gets
       `Not known yet: <what is missing>.`, and the draft says above it which fields hold that text.
   - Below the body show
     `Labels: <labels.bug>, <labels.areaPrefix><area>, <labels.priorityPrefix><prio>` and
     `Board: <board.statuses.backlog>, <board.areaField> <area>, <board.priorityField> <priority>`.
   - **The acceptance.** After the draft, ask (what to change is said in the chat, `Answer in the chat`):

     ```
     Dialog `Bug draft`: File this bug?
     - option `File`: the run goes on with the gate, the second search and the create, at Backlog. Costs: nothing more is asked about the text; a later change is an edit of the issue. Typed: `file`, `yes`
     - option `Do not file`: nothing is created and the run stops. Costs: the defect is not on the board. Typed: `do not file`, `no`
     ```

     The whole reply or the option chosen, trimmed and lower-cased: `file` or `yes` accepts, and the run goes on with step 6; `do not file`
     or `no` prints `Not filed: the maintainer declined the draft.` and stops; any other reply is a change (to the
     text, the area or the priority, which takes only an entry of `areas` or `board.priorities`): change the draft,
     show it whole again and ask again. Nothing is created before `file` or `yes`.
6. **The gate** (**The pause and the limits** in the `workflow` skill): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh"`.
   Exit 0: go on. Any other exit: stop with its `Stopped:` line and create nothing.
7. **The second search** of step 2, on the accepted title.
8. **Create it:** write the body to a file and run
   `gh issue create --title "[Bug] <title>" --label <labels.bug>,<labels.areaPrefix><area>,<labels.priorityPrefix><prio> --body-file <file>`
   (`<prio>` the chosen entry of `board.priorities`, lower-cased). No other label. A non-zero exit (a missing label
   included): print `Not filed: gh issue create failed: <gh's message>.` and stop. Right after the create, before
   step 9, post the run's decision records (each a `Decision record` of **Asking the maintainer** in the `workflow` skill; points
   `similar issues`, `story or bug`, `area and priority`, `draft`) as one comment,
   `gh issue comment <n> --body-file <file>`; a failure prints
   `The decision record could not be posted: <the first line of gh's message>.` and the run goes on. A run that files
   nothing prints its records under `Not recorded on GitHub: this run works on no issue or pull request.`
9. **The board**, with `<project>` and `<owner>` from `github`:
   1. `gh project item-add <project> --owner <owner> --url <issue url> --format json --jq .id` gives the item id (it
      returns the existing item when board automation already added it).
   2. `gh project view <project> --owner <owner> --format json --jq .id` gives the project id;
      `gh project field-list <project> --owner <owner> --format json` the ids of `board.statusField`,
      `board.areaField`, `board.priorityField` and their options.
   3. Set the area and the priority, each with
      `gh project item-edit --id <item id> --project-id <project id> --field-id <field id> --single-select-option-id <option id>`.
   4. Read the item back with one query:
      `gh api graphql -f query='query($id:ID!){ node(id:$id){ ... on ProjectV2Item { fieldValues(first:20){ nodes { ... on ProjectV2ItemFieldSingleSelectValue { name field { ... on ProjectV2FieldCommon { name } } } } } } } }' -f id=<item id>`
   5. When the status read back is empty, set it to `board.statuses.backlog` with the item-edit of 3 and read back
      once more. When it is another status than Backlog, change nothing and say so in the report. Never edit the
      status to any option but `board.statuses.backlog`.

   The report, one line:
   `Filed #<n> <url>: labels <labels, comma-separated>; board: <status> | <board.areaField> <area> | <board.priorityField> <priority> (read back).`
   A field read back with another value than set, or empty, adds `; <field> is <value or empty>, not <wanted>.`; a
   field whose option does not exist adds `; <field> has no option <value>: set it by hand.` A failing board command
   after the create prints
   `Filed #<n> <url>, but the board step failed: <gh's message>. Add it to the board at Backlog by hand.` No step is
   retried beyond 5.

Never set Ready, Approved or any status but Backlog; only the maintainer sets Ready and Approved. A new bug starts in Backlog.
