# 0013: an engine carries out the fixed steps of a story, a bug and a spec; the roles keep the judgment

Date: 2026-12-30

Status: accepted by the maintainer's approval of the spec of iteration 153 (#552)

Amends: 0004 and 0011, for the folder engine/

## Question

Which steps of a story, a bug and a spec does a program (the engine) carry out with no model, and which stay a role's
judgment?

## Decision

- The steps of a story, a bug and a spec are split row by row in **The steps**: each row is carried out by code (the
  engine, with no model) or by one bounded call of a role.
- An interactive session and the driver start the engine with one and the same command, one engine per issue and per
  run, as **How the engine is started** says.
- The guard, the gate and the limits hold for the engine's calls as for a session's, as **What the guard, the gate and
  the limits protect** says.
- The flow, its gates and who sets Ready and Approved stay as they are, as **What does not change** lists.
- The engine is written in Python 3.9 with its standard library, which amends 0004 and 0011 for `engine/`, as **The
  language** says.
- The engine reaches GitHub, the slots and Claude Code only through four interfaces, Tracker, Runner, Store and
  Launcher, as **The interfaces** says.
- A later factory project takes over the engine's core unchanged and replaces only its local implementations, while
  the skills, agents, hooks, scripts, templates, schema, companion and configuration stay the plugin's, as **What a
  factory takes over** says.
- The engine's code lives in the folder `engine/`, its local implementations in `engine/local/`, and the rules of
  **Where the code lives** keep the core separable from the plugin.
- The fixed steps go to code because a program carries them out the same way every time, at no model's cost, and the
  judgment stays with the roles, as **Why** says.

## The steps

The table is the rule until #553 makes it the file the engine reads; moving a step between code and a role amends this
record. A cell of `Carried out by` starts with `code` or with `role: `. `code` means the engine runs the step with no
model, through the command named where one exists. `role: <role>` means one bounded call of that role decides it
(#554). A question to the maintainer is `code`: the engine asks it and applies the answer, which is the maintainer's.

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
| 21 | Whether the fix needs a story trigger or a design choice, before the claim (row 11) | bug | role: tester, in a launch of its own before the claim |
| 22 | Write the code, one checkpoint commit per criterion of its group | story | role: implementer |
| 23 | Fix the cause with the smallest diff | bug | role: fixer |
| 24 | Push after each launch of a producer | story, bug | code |
| 25 | Guard the tester's files and undo a change to them | story, bug | code: `tester-files.sh` |
| 26 | A dispute over a test: the producer's reason and the tester's answer | story, bug | role: the producer and the tester; code sends it and counts it |
| 27 | Review the code | story, bug | role: codeReviewer |
| 28 | The pairing, sending blocking findings back and counting the fix rounds | story, bug, spec | code |
| 29 | When the rounds are used up: whether a finding is fixable or a decision, and the proposal | story, bug, spec | role: the reviewer, in its findings; code asks the question and the answer is the maintainer's |
| 30 | The extra review round and the granted round | story, bug, spec | code; the rounds' roles as in rows 18 to 27 |
| 31 | The manual check of `verification.manualCheckPaths` | story, bug | role: none yet; code records it not done, which withholds auto-merge |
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

Three things no role decides before this record get a carrier: whether a bug needs a story (row 21) goes to the tester;
the CHANGELOG bullet (row 34) to the implementer; what a run learned (row 50) to each role. The manual check (row 31)
has no role: the engine records it not done, which withholds auto-merge by the rule that already holds, until a story
gives it to one.

The bug decision comes before the claim. Row 21 is a launch of the tester of its own, after rows 1 to 9 and before rows
10 and 11: it is started in the project's checkout (`--slot none`, as `prompt.sh` names a launch without a slot), with
no slot taken, no branch made and no status set; its prompt asks only whether the fix needs one of
`escalation.storyTriggers` or a design choice, and it writes no file. Its turn limit is `limits.turnsPerRole.tester`
and its cost counts toward `limits.costPerIssueUsd` like any launch. When its answer is that the bug needs a story:

- the bug stays at Ready: no status is set and none is read back;
- nobody is assigned, no claim comment is posted and no slot is taken, reported to or freed;
- the engine records the stop with the word `story` (`gate.sh --issue <n> --stopped story`, the reason on standard
  input);
- it ends with the stop of step 2 of `/fix`, which says so and suggests the maintainer files it as a story (`/story`),
  followed by the lane line when `review.fastLane` is set, and carries no verdict line.

When its answer is that the bug is a bug, the engine goes on with rows 10 and 11, and the tester's launch of row 20
follows in the slot. A claim that fails after the decision (another run claimed the bug in between) stops as
`pick.sh --claim` stops, with nothing changed. Two runs can both make the decision launch for one bug, since the engine
reads the bug and launches a role before it owns it; only one of them claims it.

## How the engine is started

One command for both: `python3 "<plugin>/engine" <path> [<n>] [--answer <point>=<value>]...`, on Windows
`py -3 "<plugin>/engine" ...`, with `<path>` one of `next`, `fix`, `spec`.

- *Interactively*: `/next`, `/fix` and `/spec` (#559) run the command in the background of the shell tool, because a
  run is longer than the tool's limit of 10 minutes, and read its end when it exits. The session launches no role and
  makes no step of the table. At a question (rows 3, 4, 29) the engine stops, keeps the step it reached in its state,
  and ends with the question in the form of **Asking the maintainer**; the session asks it and starts the engine again
  with `--answer`, which goes on from that step and posts the record of the question. No answer is the answer that
  changes nothing.
- *By the driver*: `scripts/drive.sh` starts the same command instead of `claude -p "/nightmill:<path> <n>"` for a path
  whose switch is on, with `NIGHTMILL_RUN_STARTED` and `NIGHTMILL_ISSUES_LEFT` set. With `NIGHTMILL_RUN_STARTED` set
  the engine asks nothing and applies the rule for no person ("going on without asking", or the stop that changes
  nothing), as the skills do.
- Both start one engine per issue and per run; whether the driver or the engine holds several issues at once is #558's.

## What the guard, the gate and the limits protect

- *The guard* keeps judging every tool call of every Claude Code session: the interactive session, which only starts
  the engine and asks its questions, and each role's session, which the Launcher starts with the plugin's hooks in
  force. Before its first launch in a run the engine runs `guard.sh --self-test` and launches nothing unless it prints
  `guard: works`.
- *The engine's own commands* are not tool calls, so the guard hook never sees them. The local implementations of the
  Tracker and the Runner therefore hand every command they start to `scripts/guard.sh` first, as the event of a Bash
  tool call whose command is the argument list quoted for the shell, and run it only on exit 0. A refusal is final: the
  run stops with the guard's line and never tries another form. So Ready and Approved, a merge without `--auto` or with
  `--admin`, an auto-merge of a pull request whose verdict is not full, a force push, a push to the base branch, the
  deletes and the unknown GraphQL mutations stay refused for the engine too.
- *What the deny rules refuse* and the guard does not (deleting an issue, a board or the repository, a REST `DELETE`)
  the interfaces cannot express: none of them has an operation that deletes an issue, a board, a repository, a label, a
  release or a remote branch, or that sets Ready or Approved; the only way to Approved stays `approval.sh --by-rule`
  (row 46).
- *The gate* runs at its seven points, as rows of the table: point 4 takes the turns, tokens, duration, model and cost
  of each launch from the Launcher's result. `limits.paused`, the label `paused` on an epic, the kill switch and the
  lock of the driver stop the engine as they stop a skill.
- *The limits*: each launch gets `limits.turnsPerRole.<role>` as its turn limit and what is left of
  `limits.costPerIssueUsd` as its budget, and the cost of every launch counts toward that limit (#555 names how the
  record holds it). `limits.minutesPerIssue` and `limits.issuesPerRun` hold as they do for a skill.
  `limits.turnsPerRole.session` and `unattended.session` apply only to runs without the engine, because an engine run
  has no session.

## What does not change

The engine carries out the steps; it does not change the rules they follow. These stay as they are:

- The eight statuses, their order and who sets them: **Ready** only the maintainer; **Approved** the maintainer, or
  `approval.sh --by-rule` under 0009 and 0012.
- The spec gate, and the approval check of 0006 and 0007.
- The review rounds, the pairing of a reviewer with the role it reviews, and the conditions that withhold auto-merge.
- The data rule and the hard rules of the workflow skill.
- The configuration, read from the base branch.
- The story triggers.
- The labels and what they mean.
- The slot markers and the ledger.

0001 stands: the repository runs on the workflow it ships, the engine included once its switch is on. 0010 stands: the
plugin launches Claude Code only.

## The language

The engine is Python 3, version 3.9 or later, with its standard library only and no package: the runtime 0011 chose
for the companion.

- *0004 is amended for `engine/`.* 0004 turned down a second runtime because every user would have to install it. Every
  user whose engine is on now needs Python 3.9; until a path's switch is on nobody does, and from #560 on, which removes
  the steps from the skills, Python 3.9 is a requirement of the plugin (#560 makes `/init` check for it). Every other
  rule of 0004 stands: every file in `scripts/` stays bash, the engine calls the scripts and does not rewrite them, and
  no PowerShell file is added, in `engine/` either.
- *0011 is amended.* Its rule that no skill, hook or script needs Python no longer holds once the engine is on. Its
  other rules stand: the companion stays optional, and the engine never needs the companion, its database or SQLite.
- *The invariant Bash only.* The first story that adds a file under `engine/` changes its text, in
  `.claude/nightmill.json`, the issue forms, `CONTRIBUTING.md`, `.claude/CLAUDE.md` and `tests/lint.sh`, to

  ```
  Bash only — every script is bash and behaves the same in bash on Linux and macOS and in Git Bash on Windows; the PowerShell files are frozen, and no new one is added; only the optional companion in companion/ may use Python 3 and SQLite (docs/decisions/0011), and the engine in engine/ Python 3 (docs/decisions/0013)
  ```

  and lets `engine/` through rule 4 of `tests/test-no-powershell.sh`. Until then the text stays as it is.

## The interfaces

The engine reaches the tracker, the place a command runs, its state and events, and the start of a role through four
interfaces, each with a local implementation that is the tools the plugin has:

| Interface | What it does | Its local implementation |
|---|---|---|
| `Tracker` | read an issue, its comments by login, its epic, labels and board status; file an issue from a form with its labels, attach it to its epic as a sub-issue, put it on the board at Backlog and set its area and priority fields, as `/story` step 5 does (row 47); set one of the five statuses an agent sets and read it back; comment; add and remove a label; assign; the milestone; open, edit and read a pull request; enable auto-merge with `git.mergeFlags`; read its checks and a job's log | GitHub, through `gh` and the scripts that call it (`pick.sh`, `step.sh`, `approval.sh`, `watch-checks.sh`, `pr-body.sh`) |
| `Runner` | take, report to and free a slot; the room on the machine; run a command (git, the check, the warm-up) in a slot and return its exit code and output | `slot.sh`, `room.sh`, `git -C <slot>`; the runner of #734 once built |
| `Store` | the run's state (the step reached, the answers, the rounds, the launches and their cost), its events, the claim of an issue, the gate, the run notes | the slot markers, `ledger.tsv`, the results file, `pick.sh --claim`, `gate.sh`, `notes.sh`; the event record of #735 and the lease of #736 once built |
| `Launcher` | start one role with its prompt file, model, effort, turn limit and budget in a slot, or in the project's checkout with no slot for row 21, and return its result block, turns, tokens, duration, cost and model | `claude -p` in the slot, with `--output-format json` and the permission mode the driver passes; never `--fallback-model` |

- Only the implementations start `gh`, `git`, `claude`, a script of `scripts/` or any other process, and only they read
  the network. The engine's core reaches GitHub, the slots and Claude Code through these four interfaces alone.
- The configuration reaches the core as data, read by the local implementation by the base-branch rule of the workflow
  skill.
- An implementation keeps the refusals of **What the guard, the gate and the limits protect**: every command it starts
  goes to `scripts/guard.sh` first, and no interface has an operation the deny rules refuse.

## What a factory takes over

A later factory project takes the engine and puts its own tools behind the four interfaces.

- *Unchanged:* everything under `engine/` but `engine/local/`: the core, the four interface definitions, the step table
  of #553, the parsing of the roles' result blocks, and their tests.
- *Replaced:* `engine/local/`, the local implementations of **The interfaces**.
- *The plugin's own:* `skills/`, `agents/`, `hooks/`, `scripts/`, `templates/` (the prompt templates included, which
  `prompt.sh` renders behind the Launcher), `schema/`, `companion/`, the configuration and its keys.

A factory follows the flow and the rules of **What does not change** as they are.

## Where the code lives

The engine is the folder `engine/` at the top of the repository, a package with a `__main__.py`. `engine/local/` holds
the local implementations of **The interfaces**. The tests are Python under `engine/tests/`, run by a step of
`tests/check.sh` that the first story with engine code adds, and listed as skipped where Python 3.9 is missing.

What keeps it separable from the plugin:

- The core imports only the standard library and `engine/` itself, never `engine/local/`: the entry point passes the
  implementations in.
- Nothing under `engine/` but `engine/local/` names a path of `skills/`, `agents/`, `hooks/`, `scripts/`, `templates/`
  or `companion/`, nor `gh`, `git` or `claude`.
- Nothing under `engine/` imports from `companion/`, nor the reverse; the companion reads the engine's state only from
  the files the Store writes.
- The first story that adds engine code adds a lint section that checks these rules.

## Why

The fixed steps are already one command each, and a session that strings them together spends a model's turns on
order and bookkeeping and can skip or reorder a step. A program carries them out the same way every time, its runs can
be tested, and each role gets one bounded call for the judgment that is its own. The guard, the gate and the limits
stay one set of rules for a session and the engine. Python, the runtime the companion already uses, holds the state,
the JSON results and the rounds more simply than bash, and the four interfaces let a factory reuse the core with its
own tools.
