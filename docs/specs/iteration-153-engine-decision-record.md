# Iteration 153: a decision record splits the steps of a run between an engine and the roles, and names the engine's language and interfaces

Status: delivered in iteration 153 (#552)

Story #552, epic #551. Decision record 0013 settles, before any of it is built, which steps of a story, a bug and a spec
a program (the engine) carries out and which stay a role's judgment, how an interactive session and the driver start
it, what the guard, the gate and the limits protect once the engine makes the calls, what stays as it is, the engine's
language (Python 3.9 with its standard library, as for the companion), the four interfaces through which alone it
reaches the tracker, the place a command runs, its state and the start of a role, what a later factory project takes
over, and where the code lives. No part of the engine is built and no skill, script or config key changes. The files
that change are `docs/decisions/0013-the-engine-carries-out-the-fixed-steps.md` (new),
`docs/decisions/0004-scripts-in-one-language.md` (its `Status:` line),
`docs/decisions/0011-the-companion-may-use-python-and-sqlite.md` (one line), `tests/lint.sh` (one section) and
`CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The record says the eight statuses, their order and who sets
  them stay as they are (decision 5); it changes none of them, so no other record is needed.
- *A new, renamed or removed config key*: no. The switch that turns the engine on for a path is a key of a later story
  of the epic (#555 to #557); `limits.turnsPerRole.session` and `unattended.session` keep their meaning for runs without
  the engine and are neither renamed nor removed (decision 4).
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. No path under `.claude/` or `.github/` changes. No script changes, so no smoke step is added; the new lint
section is bash and runs on Linux and macOS and in Git Bash on Windows.

## Facts this rests on

Read on this branch at e5c6f32 on 2026-12-30.

- **The steps.** `skills/spec/SKILL.md` (steps 1 and 2.1 to 2.6), `skills/fix/SKILL.md` (steps 1 to 7) and
  `skills/next/SKILL.md` (steps 1 and 2.1 to 2.9) with the section files of `skills/workflow/`. Most fixed steps are
  already one command each, from epic #533: `pick.sh` (pick and claim), `step.sh` (gate, slot report, status and
  read-back), `approval.sh`, `resume.sh`, `parts.sh`, `prompt.sh`, `tester-files.sh`, `verdict.sh`, `pr-body.sh`,
  `watch-checks.sh`, `notes.sh`, `slot.sh`, `room.sh`, `gate.sh`. The session still chooses the order, reads every
  result, launches the roles with the Agent tool and decides a few things no role decides today: whether a bug needs
  a story (step 2 of `/fix`), the manual check, the CHANGELOG bullet, the proposal when the rounds are used up, and the
  run notes it learned.
- **The guard** (`scripts/guard.sh`, `hooks/hooks.json`) is a PreToolUse hook on the Bash and PowerShell tools: it
  judges a session's tool calls, a subagent's included, and nothing a process starts on its own. It reads the event
  (`tool_name`, `tool_input.command`) from standard input, so any program can hand it a command in that form. The deny
  rules of `/init` are Claude Code permission rules and hold for tool calls only.
- **The gate** (`scripts/gate.sh`) is a command; its seven points are listed in **The pause and the limits**
  (`skills/workflow/parallel.md`). Point 4 takes the turns, tokens, duration and model of a launch.
- **The driver** (`scripts/drive.sh`) starts each step as
  `claude -p "<prompt>" --permission-mode manual --output-format json --max-turns <T> --max-budget-usd <B>` with
  `NIGHTMILL_RUN_STARTED` and `NIGHTMILL_ISSUES_LEFT` set; `--max-turns` comes from `limits.turnsPerRole.session` and
  the budget from what is left of `limits.costPerIssueUsd`. The skills skip a question when `NIGHTMILL_RUN_STARTED` is
  set ("going on without asking").
- **Python.** Decision 0011 allows Python 3.9 (standard library) and SQLite in `companion/` only and says no skill, hook
  or script needs Python. `/usr/bin/python3` on macOS is 3.9.6 (0011); this machine has 3.14.4. Git for Windows brings
  no Python.
- **Numbers.** The newest record on `main` is 0012; this one is 0013. The later stories of the epic are #553 (the steps
  as a table), #554 (one bounded call per role), #555 (bug), #556 (spec), #557 (story), #558 (several issues), #559 (the
  entry points) and #560 (the steps removed from the skills); those of epic #733 are #734 (runner), #735 (event
  record), #736 (lease) and #737 (app identity).

## Decisions

1. **The record.** `docs/decisions/0013-the-engine-carries-out-the-fixed-steps.md`, dated the day it is written, with
   the lines `Status: accepted by the maintainer's approval of the spec of iteration 153 (#552)` and
   `Amends: 0004 and 0011, for the folder engine/`. At most 260 lines. Its headings, in this order and with this text:
   `## Question`, `## Decision`, `## The steps`, `## How the engine is started`,
   `## What the guard, the gate and the limits protect`, `## What does not change`, `## The language`,
   `## The interfaces`, `## What a factory takes over`, `## Where the code lives`, `## Why`. Each section says what
   decisions 2 to 10 give it, in the record's own words and without the history of the question. `## Decision` is one
   bullet per later heading, each one sentence.

2. **The steps** (criterion 1). The table below goes into the record row for row, with the columns `#`, `Step`,
   `Paths` and `Carried out by`. A cell of `Carried out by` starts with `code` or with `role: `. `code` means the engine
   runs it with no model, through the command named where one exists; `role: <role>` means one bounded call of that
   role decides it (#554). A question to the maintainer is `code`: the engine asks it and applies the answer, which is
   the maintainer's (decision 3). The record says that the table is the rule until #553 makes it the file the engine
   reads, and that moving a step between code and a role amends this record.

   | # | Step | Paths | Carried out by |
   |---|---|---|---|
   | 1 | The gate at the start, before any change (point 1) | story, bug, spec | code: `gate.sh` |
   | 2 | Read the run notes | story, bug, spec | code: `notes.sh --read`; they go into the roles' prompts as data |
   | 3 | The time budget of the check, and the `Budget` question for a story outside `verification.budgetEpic` | story, spec | code: `status.sh --budget`; the answer is the maintainer's |
   | 4 | The pick, the dependencies, the `Tie` question between bugs, and the gate once the issue is known (point 2) | story, bug, spec | code: `pick.sh`; the answer is the maintainer's |
   | 5 | Read the issue, its epic, the specs and decisions it names and the maintainer's own comments | story, bug, spec | code |
   | 6 | The check for a body edited after the spec comment | story | code |
   | 7 | The approval: the board's status change, then the label and the review | story | code: `approval.sh` |
   | 8 | The resume row of an issue named at a later status, and a granted run | story, bug, spec | code: `resume.sh`, `pick.sh` |
   | 9 | The fast lane | bug | code: from `review.fastLane` |
   | 10 | A free slot and the room on the machine | story, bug, spec | code: `slot.sh --reap`, `slot.sh --status`, `room.sh` |
   | 11 | The claim and the claim comment | story, bug, spec | code: `pick.sh --claim` |
   | 12 | The label `approval-off` removed when a person approved | story | code |
   | 13 | Every status change and its read-back (Spec, Spec review, In progress, Review, the read after a minute) | story, bug, spec | code: `step.sh` |
   | 14 | The iteration number and its milestone | spec | code |
   | 15 | The spec's pull requests and the part this run makes | story | code: `parts.sh` |
   | 16 | The branch name, the slot's take and the results file | story, bug, spec | code: `slot.sh --take`, `pr-body.sh --start` |
   | 17 | Every role's prompt | story, bug, spec | code: `prompt.sh` |
   | 18 | Write the spec | spec | role: specWriter |
   | 19 | Review the spec | spec | role: specReviewer |
   | 20 | Write the failing tests, or the regression test that reproduces the bug | story, bug | role: tester |
   | 21 | Whether the fix needs a story trigger or a design choice, before the claim (row 11) | bug | role: tester, in a launch of its own before the claim (decision 10) |
   | 22 | Write the code, one checkpoint commit per criterion of its group | story | role: implementer |
   | 23 | Fix the cause with the smallest diff | bug | role: fixer |
   | 24 | Push after each launch of a producer | story, bug | code |
   | 25 | Guard the tester's files and undo a change to them | story, bug | code: `tester-files.sh` |
   | 26 | A dispute over a test: the producer's reason and the tester's answer | story, bug | role: the producer and the tester; code sends it and counts it |
   | 27 | Review the code | story, bug | role: codeReviewer |
   | 28 | The pairing, sending blocking findings back and counting the fix rounds | story, bug, spec | code |
   | 29 | When the rounds are used up: whether a finding is fixable or a decision, and the proposal | story, bug, spec | role: the reviewer, in its findings; code asks the question and the answer is the maintainer's |
   | 30 | The extra review round and the granted round | story, bug, spec | code; the rounds' roles as in rows 18 to 27 |
   | 31 | The manual check of `verification.manualCheckPaths` | story, bug | role: none yet; code records it not done, which withholds auto-merge (decision 10) |
   | 32 | Set aside the tests of unmet criteria and record them | story | code |
   | 33 | Rebase or merge the base; a conflict only in the CHANGELOG keeps both entries; any other conflict is the draft and `blocked` | story, bug | code |
   | 34 | The CHANGELOG bullet | story | role: implementer, in the result of its last launch |
   | 35 | The delivered status line of the spec | story | code |
   | 36 | The check before the pull request | story, bug | code: `slot.sh --run-check` |
   | 37 | Commit and push | story, bug, spec | code |
   | 38 | The two checks of the merge step and the scan of an earlier part | story, bug, spec | code: `parts.sh --scan` for the scan |
   | 39 | The criteria line or the verdict line | story, bug | code: `verdict.sh` |
   | 40 | The pull request's title and body, from the roles' result blocks | story, bug, spec | code: `pr-body.sh` |
   | 41 | Whether the change touches a story trigger: the spec's `Story trigger:` line | story | code |
   | 42 | Open the pull request, and enable or withhold auto-merge | story, bug, spec | code |
   | 43 | The spec comment and the label `labels.needsSpec` removed | spec | code |
   | 44 | Watch the checks | story, bug, spec | code: `watch-checks.sh` |
   | 45 | A check fix round | story, bug, spec | role: the path's producer and, for a story and a bug, the codeReviewer; code counts the rounds and makes the hand-over |
   | 46 | Approved by rule, or with approval off | spec | code: `approval.sh --by-rule` |
   | 47 | The rest of a partly done story filed as a new story, its body built from the unmet criteria and the set-aside tests word for word | story | code |
   | 48 | A breached limit: the comment, the label `blocked`, the stop record | story, bug, spec | code: `gate.sh --stopped` |
   | 49 | The assignment given back (spec), the slot freed, the slot released after the merge | story, bug, spec | code |
   | 50 | What the run learned for the run notes | story, bug, spec | role: each role, in its result (#554); code adds them with `notes.sh --add` |
   | 51 | The final report | story, bug, spec | code: from the run's state and events |

3. **How the engine is started** (criterion 2). One command for both: `python3 "<plugin>/engine" <path> [<n>]
   [--answer <point>=<value>]...`, on Windows `py -3 "<plugin>/engine" ...`, with `<path>` one of `next`, `fix`, `spec`.
   - *Interactively*: `/next`, `/fix` and `/spec` (#559) run it in the background of the shell tool, because a run is
     longer than the tool's limit of 10 minutes, and read its end when it exits. The session launches no role and makes
     no step of the table. At a question (rows 3, 4, 29) the engine stops, keeps the step it reached in its state, and
     ends with the question in the form of **Asking the maintainer**; the session asks it and starts the engine again
     with `--answer`, which goes on from that step and posts the record of the question. No answer is the answer that
     changes nothing, as today.
   - *By the driver*: `scripts/drive.sh` starts the same command instead of `claude -p "/nightmill:<path> <n>"` for a
     path whose switch is on, with `NIGHTMILL_RUN_STARTED` and `NIGHTMILL_ISSUES_LEFT` set as today. With
     `NIGHTMILL_RUN_STARTED` set the engine asks nothing and applies the rule for no person ("going on without asking",
     or the stop that changes nothing), as the skills do today.
   - Both start one engine per issue and per run; whether the driver or the engine holds several issues at once is
     #558's.

4. **What the guard, the gate and the limits protect** (criterion 3).
   - *The guard* keeps judging every tool call of every Claude Code session: the interactive session, which now only
     starts the engine and asks its questions, and each role's session, which the Launcher starts with the plugin's
     hooks in force. Before its first launch in a run the engine runs `guard.sh --self-test` and launches nothing unless
     it prints `guard: works`.
   - *The engine's own commands* are not tool calls, so the guard hook never sees them. The local implementations of
     the Tracker and the Runner therefore hand every command they start to `scripts/guard.sh` first, as the event of a
     Bash tool call whose command is the argument list quoted for the shell, and run it only on exit 0. A refusal is
     final: the run stops with the guard's line and never tries another form. So Ready and Approved, a merge without
     `--auto` or with `--admin`, an auto-merge of a pull request whose verdict is not full, a force push, a push to the
     base branch, the deletes and the unknown GraphQL mutations stay refused for the engine too.
   - *What the deny rules refuse* and the guard does not (deleting an issue, a board or the repository, a REST
     `DELETE`) the interfaces cannot express: none of them has an operation that deletes an issue, a board, a
     repository, a label, a release or a remote branch, or that sets Ready or Approved; the only way to Approved stays
     `approval.sh --by-rule` (row 46).
   - *The gate* runs at its seven points, now as rows of the table: point 4 takes the turns, tokens, duration, model and
     cost of each launch from the Launcher's result. `limits.paused`, the label `paused` on an epic, the kill switch and
     the lock of the driver stop the engine as they stop a skill.
   - *The limits*: each launch gets `limits.turnsPerRole.<role>` as its turn limit and what is left of
     `limits.costPerIssueUsd` as its budget, and the cost of every launch counts toward that limit (#555 names how the
     record holds it). `limits.minutesPerIssue` and `limits.issuesPerRun` hold as today. `limits.turnsPerRole.session`
     and `unattended.session` apply only to runs without the engine, because an engine run has no session.

5. **What does not change** (criterion 4): the eight statuses, their order and who sets them (Ready only the
   maintainer; Approved the maintainer or `approval.sh --by-rule` under 0009 and 0012); the spec gate; the approval
   check of 0006 and 0007; the review rounds, the pairing and the conditions that withhold auto-merge; the data rule
   and the hard rules of the workflow skill; the configuration read from the base branch; the story triggers; the
   labels and what they mean; the slot markers and the ledger. 0001 stands: the repository runs on the workflow it
   ships, the engine included once its switch is on. 0010 stands: the plugin launches Claude Code only.

6. **The language** (criterion 5): Python 3, version 3.9 or later, standard library only, no package, the runtime 0011
   chose for the companion. The record says:
   - *0004* is amended for `engine/`: 0004 turned down a second runtime because every user would have to install it.
     Every user whose engine is on now needs Python 3.9; until a path's switch is on nobody does, and from #560 on,
     which removes the steps from the skills, Python 3.9 is a requirement of the plugin (#560 makes `/init` check for
     it). Every other rule of 0004 stands: every file in `scripts/` stays bash, the engine calls the scripts and does
     not rewrite them, and no PowerShell file is added, in `engine/` either.
   - *0011* is amended: its rule that no skill, hook or script needs Python no longer holds once the engine is on. Its
     other rules stand: the companion stays optional, and the engine never needs the companion, its database or
     SQLite.
   - *The invariant Bash only*: the first story that adds a file under `engine/` changes its text, in
     `.claude/nightmill.json`, the issue forms, `CONTRIBUTING.md`, `.claude/CLAUDE.md` and `tests/lint.sh`, to

     ```
     Bash only — every script is bash and behaves the same in bash on Linux and macOS and in Git Bash on Windows; the PowerShell files are frozen, and no new one is added; only the optional companion in companion/ may use Python 3 and SQLite (docs/decisions/0011), and the engine in engine/ Python 3 (docs/decisions/0013)
     ```

     and lets `engine/` through rule 4 of `tests/test-no-powershell.sh`. Until then the text stays as it is.

7. **The interfaces** (criterion 6). Four, each with a local implementation that is today's tools:

   | Interface | What it does | Its local implementation |
   |---|---|---|
   | `Tracker` | read an issue, its comments by login, its epic, labels and board status; file an issue from a form with its labels, attach it to its epic as a sub-issue, put it on the board at Backlog and set its area and priority fields, as `/story` step 5 does (row 47); set one of the five statuses an agent sets and read it back; comment; add and remove a label; assign; the milestone; open, edit and read a pull request; enable auto-merge with `git.mergeFlags`; read its checks and a job's log | GitHub, through `gh` and the scripts that call it (`pick.sh`, `step.sh`, `approval.sh`, `watch-checks.sh`, `pr-body.sh`) |
   | `Runner` | take, report to and free a slot; the room on the machine; run a command (git, the check, the warm-up) in a slot and return its exit code and output | `slot.sh`, `room.sh`, `git -C <slot>`; the runner of #734 once built |
   | `Store` | the run's state (the step reached, the answers, the rounds, the launches and their cost), its events, the claim of an issue, the gate, the run notes | the slot markers, `ledger.tsv`, the results file, `pick.sh --claim`, `gate.sh`, `notes.sh`; the event record of #735 and the lease of #736 once built |
   | `Launcher` | start one role with its prompt file, model, effort, turn limit and budget in a slot, or in the project's checkout with no slot for row 21, and return its result block, turns, tokens, duration, cost and model | `claude -p` in the slot, with `--output-format json` and the permission mode the driver passes today; never `--fallback-model` |

   The rule: only the implementations start `gh`, `git`, `claude`, a script of `scripts/` or any other process, and
   only they read the network; the engine's core reaches GitHub, the slots and Claude Code through these four alone.
   The configuration reaches the core as data, read by the local implementation by the base-branch rule of the
   workflow skill. An implementation keeps the refusals of decision 4.

8. **What a factory takes over** (criterion 7). Unchanged: everything under `engine/` but `engine/local/`: the core,
   the four interface definitions, the step table of #553, the parsing of the roles' result blocks and their tests.
   Replaced: `engine/local/`, the implementations of decision 7. The plugin's own: `skills/`, `agents/`, `hooks/`,
   `scripts/`, `templates/` (the prompt templates included, rendered by `prompt.sh` behind the Launcher), `schema/`,
   `companion/`, the configuration and its keys. A factory follows the flow and the rules of decision 5 as they are.

9. **Where the code lives** (criterion 8): the folder `engine/` at the top of the repository, a package with a
   `__main__.py`; `engine/local/` holds the local implementations; the tests are Python under `engine/tests/`, run by a
   step of `tests/check.sh` that the first story with engine code adds, listed as skipped where Python 3.9 is missing.
   What keeps it separable: the core imports only the standard library and `engine/` itself, never `engine/local/`
   (the entry point passes the implementations in); nothing under `engine/` but `engine/local/` names a path of
   `skills/`, `agents/`, `hooks/`, `scripts/`, `templates/` or `companion/`, nor `gh`, `git` or `claude`; nothing under
   `engine/` imports from `companion/` or the reverse, and the companion reads the engine's state only from the files
   the Store writes. The first story that adds engine code adds a lint section that checks these rules.

10. **Steps no role takes yet.** Three things the session decides today get a carrier here: whether a bug needs a story
    (row 21) goes to the tester; the CHANGELOG bullet (row 34) to the implementer; what a run learned (row 50) to each
    role. The manual check (row 31) has no role: the engine records it not done, which withholds auto-merge by today's
    rule, until a story gives it to one (see Left).

    **The bug decision comes before the claim**, as step 2 of `/fix` does today (the maintainer's choice). Row 21 is a
    launch of the tester of its own, after rows 1 to 9 and before rows 10 and 11: the Launcher starts it in the
    project's checkout (`--slot none`, as `prompt.sh` names a launch without a slot), with no slot taken, no branch made
    and no status set; its prompt asks only whether the fix needs one of `escalation.storyTriggers` or a design choice,
    and it writes no file. Its turn limit is `limits.turnsPerRole.tester` and its cost counts toward
    `limits.costPerIssueUsd` like any launch. When its answer is that the bug needs a story:
    - the bug stays at Ready: no status is set and none is read back;
    - nobody is assigned, no claim comment is posted and no slot is taken, reported to or freed;
    - the engine records the stop with the word `story` (`gate.sh --issue <n> --stopped story`, the reason on standard
      input), as a bug that needs a story is recorded today;
    - it ends with the stop of step 2 of `/fix`, which says so and suggests the maintainer files it as a story
      (`/story`), followed by the lane line when `review.fastLane` is set, and carries no verdict line, as a run that
      ends before the tester's regression launch does today.
    When its answer is that the bug is a bug, the engine goes on with rows 10 and 11, and the tester's launch of row 20
    follows in the slot as today. A claim that fails after the decision (another run claimed the bug in between) stops
    as `pick.sh --claim` stops today, with nothing changed. The cost: the engine reads the bug and launches a role
    before it owns the bug, so two runs can both make the decision launch for one bug; only one of them claims it.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A decision record lists the steps of a story, a bug and a spec and marks each as code or as a role's judgment | Decisions 1, 2 and 10 |
| 2 | It says how an interactive session and the driver both start the engine | Decision 3 |
| 3 | It says what the guard, the gate and the limits protect once a program makes the calls | Decision 4 |
| 4 | It says what does not change: the flow, the gates and who sets Ready and Approved | Decision 5 |
| 5 | It names the engine's language and says which of decisions 0004 and 0011 it replaces or amends, and what that means for the invariant Bash only | Decision 6; the two status lines under Files touched |
| 6 | It names the interfaces through which the engine reaches the tracker, the place a command runs, its state and events, and the start of a role, and says the engine calls GitHub, the slots and Claude Code only through them | Decision 7 |
| 7 | It says which parts a later factory project takes over unchanged, and which stay the plugin's | Decision 8 |
| 8 | It says where the engine's code lives and what keeps it separable from the plugin | Decision 9 |

## Tests

The record is prose that no script parses. By iteration 73, decision 1 (`docs/specs/iteration-73-tests-check-behaviour.md`)
a check on its headings, their order, the numbering or count of its rows, or how often a phrase occurs is a prose check
and is not written; only its file name (kind c) is a contract. The invariant line of decision 6 is not yet the
invariant text of `.claude/nightmill.json` (the first story with engine code writes it there), so it is not kind (a)
and is not searched for. So one test guards the file name, and the manual reading below shows the rest (criterion 5
by step 1).

- Criteria 1 to 8: `tests/lint.sh`, a new section `== the engine decision record (#552)`: the file
  `docs/decisions/0013-the-engine-carries-out-the-fixed-steps.md` exists. Run against a checkout without it, the
  section prints one `FAIL:` line.
- `bash tests/check.sh` is green.

What only the reading shows: that the record says what decisions 2 to 10 say (criteria 1 to 8) and contradicts no rule
of 0001 and 0004 without naming it (the issue's Verification). The code reviewer reads it at the pull request and the
maintainer before merging; this is a review of a decision record, not the manual check of
`verification.manualCheckPaths`, which does not apply (no path under it changes). Its steps:

1. Open the record beside this spec. For each of decisions 2 to 10, find the section of the record that decision 1
   assigns to it and confirm it states the same rule: for criterion 1 the 51 rows of decision 2, each marked `code` or
   `role: `, with the paths story, bug and spec all present; for criterion 2 both starts of decision 3; for criterion 3
   the guard, the gate and the limits of decision 4; for criterion 4 the list of decision 5, Ready and Approved by name;
   for criterion 5 the language, the two amendments and the invariant text of decision 6; for criterion 6 the four
   interfaces of decision 7 and the rule that only their implementations start a process; for criterion 7 the three
   lists of decision 8; for criterion 8 the folder and the separation rules of decision 9. A missing or changed rule is
   a blocking finding.
2. Read `docs/decisions/0001-nightmill-develops-itself.md` rule by rule. For each rule, confirm the record either keeps
   it or names it with what changes. Expected: no rule changes; the record says 0001 stands, the engine included once
   its switch is on (decision 5).
3. Read `docs/decisions/0004-scripts-in-one-language.md` rule by rule. Expected: the only rule changed is the refusal
   of a second runtime, named as amended for `engine/` with its reason (decision 6); every file in `scripts/` stays bash
   and no PowerShell file is added, and the record says so. Any other rule of 0004 the record departs from without
   naming it is a blocking finding.
4. Confirm the `Status:` line of 0004 and the `Amended by:` line of 0011 read as under Files touched, and that nothing
   else in either file changed (`git diff main -- docs/decisions/0004-* docs/decisions/0011-*`).

## Files touched

- `docs/decisions/0013-the-engine-carries-out-the-fixed-steps.md` (new): decisions 1 to 10.
- `docs/decisions/0004-scripts-in-one-language.md`: the `Status:` line becomes
  `Status: accepted 2026-11-22 (#361); amended by 0011 for the folder companion/ and by 0013 for the folder engine/`.
  Nothing else changes.
- `docs/decisions/0011-the-companion-may-use-python-and-sqlite.md`: under its `Amends:` line, the line
  `Amended by: 0013, for the engine in engine/, which needs Python 3.9 once it is on; the companion stays optional`.
  Nothing else changes.
- `tests/lint.sh`: the section of Tests.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 153 (#552): decision record 0013 splits the steps of a story, a bug and a spec between an engine (code) and the roles (one bounded call each), says how /next, /fix, /spec and the driver start it and what the guard, the gate and the limits protect then, and names its language (Python 3.9, standard library; amends 0004 and 0011), its four interfaces (Tracker, Runner, Store, Launcher) and its folder engine/. The flow, the gates and who sets Ready and Approved do not change. Nothing of the engine is built yet.`

## Risks

- **The record decides more than later stories can keep.** Rows 21, 31, 34 and 50 give work to roles that do not do
  it today; #554 may find a field or a role does not fit. Moving a row amends the record, which is cheap before code
  exists.
- **Python becomes a requirement.** On Windows it is an extra install, and a project that cannot add it loses `/next`,
  `/fix` and `/spec` from #560 on. Until a switch is on nothing changes, and #560 is the place to weigh it again.
- **The guard per command** adds one process per command the engine starts, and a `gh` call for a status edit or an
  auto-merge, in Git Bash a noticeable cost. It is the price of one set of refusals for both the session and the engine.
- **The roles' sessions must load the plugin's hooks**, or the guard does not judge their calls. The self-test of
  decision 4 checks the script, not the wiring of a headless session; #554 states how the Launcher shows the hook runs.
- **The check is over its budget.** The new lint section tests one file for existence; no new step.
- **The reading is by hand.** Most of the record is guarded only by the review of steps 1 to 4 of Tests; a later edit
  of the record that drops a rule is caught by the review of that edit, not by the check.

## Size estimate

M: about 250 lines: about 230 in the record, 15 in `tests/lint.sh`, and 3 in 0004, 0011 and the CHANGELOG.

## Not done

- No part of the engine: no folder `engine/`, no Python file, no command, no step table file, no switch and no config
  key.
- The invariant Bash only, `CONTRIBUTING.md`, `.claude/CLAUDE.md` and rule 4 of `tests/test-no-powershell.sh` are not
  changed; the first story with engine code changes them (decision 6).
- No skill, script, agent, hook or template changes; `drive.sh` still starts `claude -p`.
- The format of the engine's state, of a role's result and of the question an engine run ends with are left to #553,
  #554 and #559; how the cost of a launch is recorded for `limits.costPerIssueUsd` to #555.
- Who performs the manual check in an engine run.
- How several issues run at once (#558); the runner, the event record, the lease and the app identity (#734 to #737).

## Left

- **The language is the maintainer's call.** The spec proposes Python 3.9, following the hint in the issue's notes that
  one runtime for the companion and the engine is simplest. Bash (0004 unchanged, but the state, the JSON results and
  several issues at once through awk and many processes, slow in Git Bash) is the alternative; approving this spec
  accepts Python and the requirement of decision 6 from #560 on.
- **The manual check** (row 31) has no carrier: with no session, an engine run under `verification.manualCheckPaths`
  always withholds auto-merge. Whether a role, the interactive session after the engine ends, or the maintainer does
  it is left to a story of the epic.
