# Iteration 103: a /nightmill:bug skill files a bug from a short description

Status: delivered in iteration 103 (PR #511)

Story #272 under epic #163 (closing the gaps to comparable tools). A new skill, `skills/bug/SKILL.md`, invoked as
`/nightmill:bug <description>`, turns a short description into a bug issue in the sections of the project's bug form, in
its order and with its headings: it reads the configuration as `/story` does, first searches open and closed issues for
a similar title by the rule of `/story` (iteration 37), says so when the description reads as a story and lets the
maintainer decide, chooses the area and the priority (asking when they are unclear), shows the draft and files it only
after the maintainer accepts it, with the bug label, the area label and the priority label, and puts it on the board at
Backlog with the area and priority fields set and read back. It never sets another status. The README's skill list and
the workflow skill name it where they name `/story`. Adds `skills/bug/SKILL.md` and `tests/test-bug-skill.sh`; changes
`skills/workflow/SKILL.md`, `README.md`, `tests/test-skill-config-fallback.sh`, `tests/check.sh` and `CHANGELOG.md`.
Nothing else.

## Story trigger and manual check

- **Not a story trigger.** No config key is added, renamed or removed: the skill reads only keys that exist
  (`github`, `maintainer.name`, `areas`, `invariants` through the rendered form, `labels.bug`, `labels.areaPrefix`,
  `labels.priorityPrefix`, `board.statusField`, `board.areaField`, `board.priorityField`, `board.statuses.backlog`,
  `board.priorities`, `escalation.storyTriggers`). The slot marker is not touched: the skill takes no slot. The status
  flow, its eight statuses and who sets each do not change: a new issue lands at Backlog as it does today when the
  maintainer files it by hand (the board's workflow "Item added to project: Status = Backlog", which `/init` enables)
  or through `/story`; `/nightmill:bug` is a tool the maintainer types, and it sets nothing but Backlog (decision 9).
  The Backlog row of **The status flow (fixed)** gains the skill's name beside `/story` because criterion 6 asks for it;
  the row's meaning and the actor (the maintainer, or a filing skill the maintainer runs) stay as they are, so no
  decision record is added (see Left).
- **The manual check applies**: `skills/bug` is new and `skills/workflow` changes (`verification.manualCheckPaths`
  holds `skills`). No file under `agents/` or `hooks/` changes. Steps under Tests.
- **Shells.** Bash only (decision record 0004). No script changes, so no smoke step; the new test file is bash and runs
  in every shell `tests/check.sh` runs in (bash on Linux and macOS, Git Bash on Windows). No PowerShell file is added.
- **Hot file.** `skills/workflow/SKILL.md` is in `parallel.hotFiles`: this story is not implemented beside another one
  that changes it.

## Facts this rests on

Read on `0abb5c3` (branch `spec/103-bug-skill`, equal to `main`) on 2026-12-03.

- **Claude Code has a built-in `/bug`.** The installed Claude Code defines a local command named `bug` ("Report a bug
  or share your session", alias `share`). A built-in command takes the bare name, so a plugin skill in `skills/bug/`
  runs as `/nightmill:bug`, not as bare `/bug`. README line 88 says bare `/spec`, `/next`, `/fix`, `/story`, `/check`
  work "unless another plugin or the project defines them"; for `/bug` that is never true (decision 1).
- `skills/story/SKILL.md` has no `disable-model-invocation` (bug #119 was fixed by removing it;
  `tests/test-story-invocable.sh` prints `ok: ... is invocable by the model`), so the premise of the issue's agent note
  ("the model cannot invoke `/story` itself") no longer holds. The skills with the flag are `spec`, `next`, `fix`,
  `init` and `retro`.
- `/story` reads the configuration with the base-branch injection (iteration 48) and its `allowed-tools`; its step 1 is
  the search of iteration 37 (`docs/specs/iteration-37-story-dedup.md`, decisions 1 to 9); it runs the gate right
  before creating (workflow skill, **The pause and the limits**, point 6); it adds the item with `gh project item-add`,
  sets the area and priority fields and reads the item back.
- `.github/ISSUE_TEMPLATE/bug.yml` is **generated**: `scripts/render-templates.sh` writes it from
  `templates/ISSUE_TEMPLATE/bug.yml` (`{{LABEL_BUG}}`, `{{AREAS}}`, `{{INVARIANTS}}`), and `/init` runs it. Its body, in
  order: `Area` (dropdown, `multiple: true`, required), `What happens` (required), `What should happen` (required),
  `How to reproduce` (required, prefilled `1.` / `2.`), `Evidence` (optional), `Invariants the fix must respect`
  (checkboxes, one per entry of `invariants`). It has no Epic field. Neither form file changes here (out of scope).
- A bug filed through the form by hand, #270, has exactly this body: `### <label>` per field, a blank line, the value;
  the checkboxes as `- [x] <text>` / `- [ ] <text>`; labels `bug`, `prio:<p>`, `area:<a>`.
- `scripts/guard.sh` refuses an item-edit only when its option id is the Ready or Approved option of
  `board.statusField`, and a `gh api graphql` mutation outside six fields; a query is not judged. `/init` allows
  `Bash(gh project:*)`, `Bash(gh issue:*)`, `Bash(gh api:*)` and a rule for `scripts/gate.sh`. Every command of the
  skill below is covered by these, so neither the guard nor `/init` changes (decision 10).
- The lint's `== skills` section globs `skills/*/SKILL.md` (frontmatter `name:` and `description:`, the injection) and
  the section on `allowed-tools` globs it too; the only fixed list of skills that read the config is the loop of
  `tests/test-skill-config-fallback.sh` (`workflow spec next fix story check`). The lint fails on a `tests/test-*.sh`
  that is no step of `tests/check.sh`.
- `/fix` refuses an issue without `labels.bug` or not at Ready; a bug filed here at Backlog waits for the maintainer.

## Decisions

**1. The name.** The skill's folder and `name:` are `bug`; it is invoked as `/nightmill:bug <description>`. Everywhere
this iteration names it (the skill, the workflow skill, the README) it is written `/nightmill:bug`, never bare `/bug`,
because bare `/bug` is Claude Code's own command. README line 88 gets one sentence after the list of bare names:
``Bare `/bug` is Claude Code's own command; file a bug with `/nightmill:bug`.``

**2. The frontmatter.**

```
name: bug
description: Turn the maintainer's short description of a defect into a bug issue on the board at Backlog, filed from the bug form. Use when asked to file, write or report a bug.
argument-hint: <short description>
allowed-tools: <exactly the allowed-tools line of skills/story/SKILL.md>
```

No `disable-model-invocation`: the maintainer may ask in plain words ("file a bug about ...") and the session follows
these steps instead of none. A run without a person cannot file (decision 8), so an agent that finds a bug keeps
reporting it as today. Below the frontmatter: the line `Turn this description into a bug issue: $ARGUMENTS`, then the
configuration preamble and injection line of `skills/story/SKILL.md`, unchanged, then the steps of decision 3.

**3. The steps, in this order.** Each step's lines are in decisions 4 to 9.

1. **The configuration.** Read it as `/story` does (the injection; on `NO BASE CONFIG`, `cat .claude/nightmill.json`).
   Neither found: print `Not filed: no .claude/nightmill.json; run /nightmill:init first.` and stop. Read the form
   `.github/ISSUE_TEMPLATE/bug.yml` (the Read tool); missing: print
   `Not filed: .github/ISSUE_TEMPLATE/bug.yml is missing; run /nightmill:init, which writes the issue forms.` and stop.
   An empty description: ask `Describe the bug in a sentence or more.` once; still empty or no answer: print
   `Not filed: no description.` and stop.
2. **The first search** (decision 4) on the description.
3. **Story or bug** (decision 5).
4. **Area and priority** (decision 6).
5. **The draft** (decision 7), shown, and **the acceptance** (decision 8).
6. **The gate**: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh"`. Exit 0: go on. Any other exit: stop with its
   `Stopped:` line and create nothing.
7. **The second search** (decision 4) on the accepted title.
8. **Create**: write the body to a file and run
   `gh issue create --title "[Bug] <title>" --label <labels.bug>,<labels.areaPrefix><area>,<labels.priorityPrefix><prio> --body-file <file>`
   (`<prio>` the chosen entry of `board.priorities`, lower-cased). No other label: not `labels.story`, not
   `labels.needsSpec`. A non-zero exit (a missing label included): print
   `Not filed: gh issue create failed: <gh's message>.` and stop.
9. **The board** (decision 9), then the report line.

**4. The two searches: the rule of `/story`.** Step 1 of `skills/story/SKILL.md` (iteration 37, decisions 1 to 9)
holds, written out in the skill in full (a skill is loaded alone, so it does not point to `/story` for it): the key
words with the same 53 stop words and the `s` rule, the same command
`gh issue list --state all --search "<w1> OR <w1'> OR ... OR <w8'> in:title" --limit 100 --json number,title,state,stateReason,labels,url`
with the first 8 key words (at most 16 words, no label filter), *similar* by the same title or by at least 2 shared key
words and at least half of the description's key words rounded up, at most 5 shown in the same order and the same line
format with `... and <k> more`, the line `No similar issue found (open and closed, any label).`, the limit line
`The search hit its limit of 100 issues: older issues may not have been checked.`, the same question
``Similar issues exist (above). Answer `file anyway`, `use #<n>` or `do not file`.`` with the same four answers
(trimmed and lower-cased; `file anyway` goes on, at the second search it creates at once with no third search; `use #<n>`
prints `Not filed: #<n> is the existing issue.`; `do not file` or no answer prints
`Not filed: possible duplicate of #<n>.`; any other reply asks once more, a second one counts as `do not file`), each
search at most once per run. The description takes the place of the idea; a description with no key word is asked for in
more words, as in `/story`. Three lines differ only in the skill's name and the word bug:

- failed search: `Not filed: the search for existing issues failed: <gh's message>. Nothing was created; run /nightmill:bug again when gh works.`
- no one to answer: `Not filed: no one to answer whether #<n> is the same bug. Run /nightmill:bug in a session with the maintainer.`
- the first search runs before step 3, so nothing is drafted for a duplicate; the second runs after the gate, right
  before `gh issue create`, on the accepted draft's title, and asks only about issues the first did not show.

**5. Story or bug.** The description *reads as a story* when either holds:

- it asks for behaviour that nothing shipped promises (a new skill, command, flag, option, config key, status, board
  field or form field) instead of describing shipped behaviour that differs from what the project's README, docs, specs,
  skill text, messages or tests say it does; or
- what should happen needs one of `escalation.storyTriggers`.

Then the skill prints, as one line:
``This reads as a story, not a bug: <the reason, one clause>. The maintainer decides: answer `file as bug`, or `do not file` and file it with /nightmill:story.``
The whole reply, trimmed and lower-cased: `file as bug` goes on with step 4; `do not file` or no answer prints
`Not filed: it reads as a story; the maintainer can file it with /nightmill:story.` and stops; any other reply asks once
more, and a second such reply counts as `do not file`. Otherwise nothing is printed for this step. The skill never files
a story, never adds `labels.story` or `labels.needsSpec`, and never runs `/story` itself. In `skills/bug/SKILL.md` each
source line that names `/nightmill:story` together with the word file also holds the word `maintainer` (so
`tests/test-story-invocable.sh` keeps passing should `/story` ever get `disable-model-invocation` back).

**6. Area and priority.** One area and one priority per bug.

- **Area.** An area of `areas` *fits* when the description names it, names a file or folder of the repository whose
  path starts with it, or is about a thing that belongs to it. Exactly one fits: it is proposed. None or more than one:
  ask `Which area? Answer one of: <the areas, separated by " | ">.`
- **Priority.** The order of `board.priorities` is highest first (as `/fix` reads it). When the description names one
  of them as the priority (`priority high`, `high priority`, `prio: low`; compared lower-cased), that one is proposed.
  Otherwise the skill proposes by the effect the description states, by position: data loss, a security hole, or a
  hard rule of the workflow skill broken: the first; a skill or script that stops with no workaround: the second (the
  first when the list has fewer than 4 entries); a wrong result with a workaround: the one before the last (the last
  when the list has fewer than 3 entries); wording, layout or a message only, with no wrong result: the last. The
  description states no effect: ask `Which priority? Answer one of: <board.priorities, separated by " | ">.`
- **The answers.** A reply, trimmed and lower-cased, equal to an entry lower-cased takes that entry. Any other reply asks
  once more; a second such reply, or no answer, prints `Not filed: no area chosen.` or `Not filed: no priority chosen.`
  and stops.

A proposed area or priority is shown in the draft and can be changed there (decision 8).

**7. The draft.** The title is `[Bug] <title>`, `<title>` one line that says what goes wrong (not the fix). The body
has one section per field of `.github/ISSUE_TEMPLATE/bug.yml`, in its order, each `### <the field's label>`, a blank
line and the value, sections separated by a blank line; the labels are read from the form at run time, never written
into the skill. The values:

- **Area**: the chosen area.
- **What happens**, **What should happen**: from the description and from what the session has seen in this
  conversation (files read, commands run and their output); file paths and names in backticks.
- **How to reproduce**: numbered steps (setup, commands run, steps taken).
- **Evidence**: output, logs or measurements the session has; a guess is written as a guess ("a guess to confirm, not
  a measurement"), never as a fact. With none: `_No response_` (what GitHub writes for an empty form field).
- **Invariants the fix must respect**: every option of the form, in its order, `- [x] <text>` for those the fix must
  respect, else `- [ ] <text>`.
- Nothing is invented. A required field the skill cannot fill from the description or the conversation gets
  `Not known yet: <what is missing>.`, and the draft says above it which fields hold that text.

Below the body the draft shows `Labels: <labels.bug>, <labels.areaPrefix><area>, <labels.priorityPrefix><prio>` and
`Board: <board.statuses.backlog>, <board.areaField> <area>, <board.priorityField> <priority>`.

**8. The acceptance.** After the draft, ask:
``File this bug? Answer `file`, `do not file`, or say what to change.``
The whole reply, trimmed and lower-cased: `file` or `yes` accepts, and the run goes on with the gate; `do not file` or
`no` prints `Not filed: the maintainer declined the draft.` and stops; any other reply is a change (to the text, the
area or the priority, which takes only an entry of `areas` or `board.priorities`): the skill changes the draft, shows
it whole again and asks again. Nothing is created before `file` or `yes`. When no person can answer this question, the
question of decision 5 or a question of decision 6 (a headless run such as `claude -p "/nightmill:bug ..."`, or an agent
that follows these steps), the skill prints
`Not filed: no one to accept the draft. Run /nightmill:bug in a session with the maintainer.` and stops.

**9. The board and the report.** After the create, with `<project>` and `<owner>` from `github`:

1. `gh project item-add <project> --owner <owner> --url <issue url> --format json --jq .id` gives the item id (it
   returns the existing item when board automation already added it).
2. `gh project view <project> --owner <owner> --format json --jq .id` gives the project id;
   `gh project field-list <project> --owner <owner> --format json` the ids of `board.statusField`,
   `board.areaField`, `board.priorityField` and their options.
3. Set the area and the priority, each with
   `gh project item-edit --id <item id> --project-id <project id> --field-id <field id> --single-select-option-id <option id>`.
4. Read the item back with one query:
   `gh api graphql -f query='query($id:ID!){ node(id:$id){ ... on ProjectV2Item { fieldValues(first:20){ nodes { ... on ProjectV2ItemFieldSingleSelectValue { name field { ... on ProjectV2FieldCommon { name } } } } } } } }' -f id=<item id>`.
5. When the status read back is empty, set it to `board.statuses.backlog` with the item-edit of 3 and read back once
   more. When it is another status than Backlog, change nothing and say so in the report. The skill never edits the
   status to any option but `board.statuses.backlog`, and never to Ready or Approved.

The report, one line:
`Filed #<n> <url>: labels <labels, comma-separated>; board: <status> | <board.areaField> <area> | <board.priorityField> <priority> (read back).`
A field read back with another value than set, or empty, adds `; <field> is <value or empty>, not <wanted>.`; a field
whose option does not exist adds `; <field> has no option <value>: set it by hand.` A failing board command after the
create prints `Filed #<n> <url>, but the board step failed: <gh's message>. Add it to the board at Backlog by hand.` No
step is retried beyond 5. The last line of the skill: `Never set Ready, Approved or any status but Backlog; only the
maintainer sets Ready and Approved. A new bug starts in Backlog.`

**10. Guard, `/init`, lint.** No change to `scripts/guard.sh` (the item-edits name the area, priority or Backlog option,
which it lets through; the GraphQL call is a query), to `skills/init/SKILL.md` (every command is covered by
`Bash(gh issue:*)`, `Bash(gh project:*)`, `Bash(gh api:*)` and the gate's rule; the injection by the skill's own
`allowed-tools`) or to `tests/lint.sh` (its skill checks glob every skill folder). The fixed list of
`tests/test-skill-config-fallback.sh` gains `bug`.

**11. The workflow skill**, exactly these edits where it names `/story`:

- the Backlog row of **The status flow (fixed)**: `| Backlog | Filed, not reviewed | /story, /nightmill:bug, the maintainer |`;
- **Stories and bugs**, the sentence of line 106: `` `/story` files a story, `/nightmill:bug` files a bug. ``;
- **The pause and the limits**: the list of skills that run the gate becomes `` `/next`, `/fix`, `/spec`, `/check`,
  `/story`, `/nightmill:bug`, `/control` and `/retro` ``, and point 6 gains `` in `/nightmill:bug`, before it creates
  the issue (step 8); `` after the clause of `/story`.

The line on a story only partly done (line 109) names `/story` for filing a story and does not change.

**12. The README.** The skill table gets, right after the `/nightmill:story <idea>` row:
`` | `/nightmill:bug <description>` | Turns a short description into a bug issue in the sections of the bug form, after it has shown any open or closed issue with a similar title and asked; files it only when the maintainer accepts the draft, with the bug, area and priority labels, in Backlog with its area and priority set. Never decides that a bug is a story. | ``
The flow table's Backlog row becomes `` | Backlog | Filed, not reviewed | `/story`, `/nightmill:bug`, the maintainer | ``
(it restates the workflow skill's row). Line 88 gets the sentence of decision 1.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A skill `/bug` turns a short description into a bug issue that fills every field of the bug form, in its order and with its headings | Decisions 1, 2, 3 and 7 |
| 2 | Before filing, it looks for an open or closed issue with a similar title, as `/story` does, and says so instead of filing a duplicate | Decision 4 |
| 3 | It shows the draft and files it only after the maintainer accepts it | Decisions 7 and 8 |
| 4 | Bug, area and priority labels; on the board at Backlog with area and priority set and read back | Decisions 3 (step 8), 6 and 9 |
| 5 | Never sets Ready, Approved or any status but Backlog; never decides a bug is a story, says so and suggests `/story` | Decisions 5 and 9 |
| 6 | The README's skill list and the workflow skill name `/bug` where they name `/story` | Decisions 1, 11 and 12 |

## Tests

`/nightmill:bug` is a conversation; by iterations 73 and 76 a check on its text is kept only for a contract (a command
form, a reply the skill compares, a name another file depends on). New file **`tests/test-bug-skill.sh`** (bash, `set -u`,
the joined-text `need` helper of `tests/test-story-dedup.sh`), one `FAIL:` line per miss, exit 1 on any:

- Criterion 1: `skills/bug/SKILL.md` exists, its frontmatter has `name: bug`; it names `.github/ISSUE_TEMPLATE/bug.yml`;
  `tests/test-skill-config-fallback.sh` (its loop gains `bug`) runs the skill's injection without a config, with
  `origin/HEAD` and without it, and checks its `allowed-tools`.
- Criterion 2: the text holds `gh issue list --state all --search`, `in:title`, `--limit 100` and
  `--json number,title,state,stateReason,labels,url`; the backticked command with `--state all --search` holds neither
  `--label` nor `--state open`; the answers `` `file anyway` ``, `` `use #<n>` ``, `` `do not file` ``; the first line
  holding `--state all --search` comes before the first holding `gh issue create`.
- Criterion 3: the text holds the answers `` `file` `` and `` `do not file` `` of the acceptance question.
- Criterion 4: the text holds
  `--label <labels.bug>,<labels.areaPrefix><area>,<labels.priorityPrefix><prio>`, `gh project item-add`,
  `gh project item-edit`, `board.areaField`, `board.priorityField`, and a `gh api graphql -f query='query(` read-back;
  the backticked `gh issue create` command holds neither `labels.story` nor `labels.needsSpec`.
- Criterion 5: the text holds `board.statuses.backlog` and neither `board.statuses.ready` nor
  `board.statuses.approved`; it holds `` `file as bug` ``; no `gh api graphql` command in it names a `mutation`
  (the guard checks the item-edits at run time: `tests/test-guard-rules.sh`, unchanged).
- Criterion 6: `README.md` has a table row that begins `` | `/nightmill:bug ``; the Backlog row of
  `skills/workflow/SKILL.md` (the line beginning `| Backlog |`) holds `/nightmill:bug`.

`tests/check.sh`: `add bash test-bug-skill.sh` in name order (after `test-board-listing.sh`); a new map line
`map skills/bug/* test-bug-skill.sh,test-skill-config-fallback.sh`; `test-bug-skill.sh` appended to the map lines of
`README.md` and `skills/workflow/*`. `bash tests/check.sh` stays green.

What only the manual check shows: that the draft follows the form and fills it truthfully (1), that a duplicate is found
and each answer does what decision 4 says (2), that nothing is filed before the acceptance (3), the labels and the item
read back (4), the story line and that no other status is set (5).

**Manual check.** In a throwaway repository with a board, issue forms and a config from `/nightmill:init`, with
nightmill loaded from a separate checkout of this branch (`claude --plugin-dir <checkout>`; never the checkout being
edited, decision record 0003):

1. `/nightmill:bug the status table shows a negative age for a pull request opened a minute ago`: `No similar issue
   found ...`; the area (asked or proposed) and a priority; the draft with the form's six headings in order, the labels
   and board lines; answer `file`; the report line shows Backlog, the area and the priority read back; the issue on
   GitHub has the three labels and the body sections.
2. The same description again: the issue of step 1 is listed and the question asked; `do not file` files nothing.
3. A description with no stated effect and no area, such as `the panel looks wrong`: both questions are asked; answer
   `nonsense` twice to the area: `Not filed: no area chosen.`
4. A new description; at the draft answer `use the priority low`: the draft is shown again with it; then `do not file`:
   `Not filed: the maintainer declined the draft.`; nothing created (`gh issue list --state all`).
5. `/nightmill:bug add a --verbose flag to the status script`: the story line; `do not file`: the `Not filed:` line
   naming `/nightmill:story`; nothing created. Again with `file as bug`: drafted and, on `file`, filed as a bug.
6. In plain words, `please file a bug: the dashboard shows no slots`: the session runs the skill's steps.
7. `claude -p --plugin-dir <checkout> "/nightmill:bug the panel shows no slots"`: `Not filed: no one to accept the
   draft ...`; nothing created.
8. Run once with the board's "Item added to project" workflow disabled: the report still shows Backlog (set by step 5 of
   decision 9).

The pull request's "How verified" lists the eight results and the check.

## Files touched

- `skills/bug/SKILL.md` (new): decisions 2 to 9.
- `tests/test-bug-skill.sh` (new): the checks under Tests.
- `skills/workflow/SKILL.md`: the four edits of decision 11.
- `README.md`: the row and the two edits of decision 12.
- `tests/test-skill-config-fallback.sh`: `bug` in the loop and in its header comment's list of skills.
- `tests/check.sh`: the step line and the map lines under Tests.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 103 (#272): /nightmill:bug turns a short description into a bug issue in the sections of the bug form: it first searches open and closed issues for a similar title as /story does, says so when the description reads as a story and lets the maintainer decide, asks for the area or the priority when they are unclear, files only after the maintainer accepts the draft, with the bug, area and priority labels, and puts the issue on the board at Backlog with its area and priority read back. It is /nightmill:bug, since bare /bug is Claude Code's own command. No config key.`

Not changed: `.github/ISSUE_TEMPLATE/bug.yml` (generated by `scripts/render-templates.sh` from
`templates/ISSUE_TEMPLATE/bug.yml`; neither changes), `scripts/guard.sh`, `skills/init/SKILL.md`, `tests/lint.sh`,
`skills/story/SKILL.md`, `skills/fix/SKILL.md`, the schema and the example config.

## Risks

- **The name.** Bare `/bug` opens Claude Code's own report dialog, which can send the session to Anthropic as feedback;
  a maintainer who types `/bug ...` out of habit from `/story` gets that instead. Limited by writing `/nightmill:bug`
  everywhere and the README sentence of decision 1; the skill's description also lets the session pick it up from plain
  words.
- **A guessed field.** The model may fill What happens or How to reproduce with more than it knows. Limited by
  decision 7 (nothing invented, `Not known yet:`, guesses marked) and by the draft shown before filing.
- **Area and priority by judgement.** Decision 6 proposes from the text; the proposal is shown and can be changed, and
  a wrong one costs one field edit at triage.
- **Board automation.** With auto-add on, the item may exist before `item-add`; `item-add` returns it. With the
  "Item added" workflow off, step 5 of decision 9 sets Backlog.
- **The workflow skill is a hot file**; the edits are four short insertions, so a rebase over another change is local.
- **The search is copied text.** `/story`'s rule now lives in two skills (and in `scripts/retro.sh`); a later change to
  one must change the others. The test pins the same command in both.

## Size estimate

M: `skills/bug/SKILL.md` about 120 lines, `tests/test-bug-skill.sh` about 70, the workflow skill 4, the README 3,
`tests/check.sh` 4, `tests/test-skill-config-fallback.sh` 2, `CHANGELOG.md` 1: about 205 changed lines.

## Not done

- No bare `/bug`: the skill is `/nightmill:bug` (decision 1).
- No filing by an agent or a headless run: a run that finds a bug keeps reporting it as today (decision 8).
- No change to the bug form's fields, to `templates/ISSUE_TEMPLATE/bug.yml` or to the generated form.
- No epic for a bug (the form has none), no milestone, no assignee, no sub-issue.
- No status but Backlog; no move to Ready.
- No several areas per bug, although the form's dropdown allows several (decision 6).
- No change to `/story`, `/fix`, the guard, `/init`, the schema or the config; no config key, no script, no decision
  record.
- No eval case for `/nightmill:bug` under `evals/` (`tests/test-evals.sh` holds exactly three cases).
- `templates/CLAUDE.snippet.md` and `.claude/CLAUDE.md` (its process paragraph and its Layout line) still name only
  `/story` for filing; the criterion names the README and the workflow skill only.

## Left

- **Who sets Backlog.** This spec reads adding `/nightmill:bug` to the Backlog row as no change to who sets a status
  (the maintainer runs it, as they run `/story`), so it adds no decision record. If the maintainer reads it as a change
  under the Fixed flow invariant, a decision record is needed before this is implemented.
- **The name.** The issue says `/bug`; bare `/bug` is Claude Code's own command, so the spec uses `/nightmill:bug`
  (decision 1). If the maintainer wants a bare command that works, the skill needs another name, which the issue does
  not give.
- The issue's agent note on #119 (the model cannot invoke `/story`) no longer holds on `main`; the spec follows
  `main` (decision 2).
