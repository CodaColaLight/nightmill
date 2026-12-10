# Iteration 113: one command, scripts/step.sh, runs the gate, the slot's report, the status change and its read-back of a step

Status: delivered in iteration 113 (PR #591)

Story #540 of epic #533 (reducing the tokens spent), after #539 (iteration 112, the shared steps). Around a step a
skill makes up to six tool calls of bookkeeping today: the gate, the slot's report, `gh project item-list`,
`gh project field-list`, `gh project item-edit` and the read-back, each with its own lines of instruction. A new
script, `scripts/step.sh`, does them in one call, in the order gate, report, status change, read-back; it stops at the
first that fails with the `Stopped:` line the skill prints today, prints one line when all went well, and refuses
Ready and Approved itself, because the guard judges only the text of a tool call and never sees an edit inside a
script (decisions 1 to 5). `/spec`, `/next` and `/fix` set every status with it, and make it for every session report
that a gate call stands next to: the launch of a role, the manual check, the pull request and each watch call
(decisions 6 to 8). `/init`'s run permissions and the README name it (decision 9). A smoke test runs the script
against a fake `gh`; the end-to-end pass of `tests/smoke-flow.sh` sets its statuses with it; a test fails when a skill
sets a status any other way (decision 10). Files that change: `scripts/step.sh` (new), `tests/smoke-step.sh` (new),
`tests/fixtures/step/` (new), `tests/test-step-calls.sh` (new), `skills/spec/SKILL.md`, `skills/spec/extra-round.md`,
`skills/next/SKILL.md`, `skills/next/parts.md`, `skills/next/resume.md`, `skills/fix/SKILL.md`, `skills/fix/batch.md`,
`skills/fix/fast-lane.md`, `skills/shared/reporting.md`, `skills/workflow/SKILL.md`, `skills/workflow/parallel.md`,
`skills/init/SKILL.md`, `tests/fixtures/flow/pass.txt`, `tests/fixtures/flow/expected-gh.txt`, `tests/check.sh`,
`tests/lint.sh`, `tests/test-script-help.sh`, `tests/test-rebase-conflict.sh`, `tests/test-checkpoints.sh`,
`README.md`, `.claude/CLAUDE.md` and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** The change is none of "a change to the status flow or who sets a status", "a new, renamed or
removed config key" and "a change to the slot marker format":

- **The status flow** keeps its eight statuses, their order and who sets each. The agent sets the same statuses at the
  same moments as before (Spec, Spec review, In progress, Review), now through one script instead of three `gh` calls;
  the script refuses Ready and Approved (decision 4), which adds an enforcement and changes no rule. The "set again
  when board automation moved it" of **The status flow** (workflow skill, docs/decisions/0005) is done by the script
  (decision 5). No decision record changes or is needed.
- **No config key** is added, renamed or removed. The script reads keys that exist: `github.owner`, `github.repo`,
  `github.projectNumber`, `github.ghTimeoutSeconds`, `board.statusField` and `board.statuses.*`, from the base branch's
  configuration as the gate does.
- **The slot marker** keeps its format: the report is still written by `slot.sh --report`, called by the script with
  the same step, skill and role, so the marker's keys and the ledger's `step` lines are the same as before
  (`scripts/stages.sh`, `scripts/history.sh` and `/status` read them unchanged).

**Invariants.** **Generic** holds: the script and the tests name no project; the test projects are `acme`/`widgets`.
**Fixed flow** holds (above). **Bash only** holds: `scripts/step.sh` and the new tests are bash (decision 11); no
PowerShell file is added. **Config-driven** holds: every status name, the field, the project and the owner come from
the configuration. **Compatible** holds: no marker or key changes; a previous version reads every marker and ledger
line this one writes.

**The manual check applies.** `skills/spec`, `skills/next`, `skills/fix`, `skills/shared`, `skills/workflow` and
`skills/init` change (`verification.manualCheckPaths` holds `skills`); no file under `agents/` or `hooks/` changes. Its
steps are at the end of Tests.

**Shells and smoke steps.** `scripts/step.sh` gets its smoke steps in the new `tests/smoke-step.sh` (the project's
bench rule: a script that runs in the smoke tests keeps its scenario there); `tests/smoke-flow.sh` runs it too. Both
run in bash on Ubuntu in every pull request's CI, and in bash 3.2 with the BSD tools on macOS and in Git Bash on
Windows weekly and on a release pull request. The change can break bash 3.2 or Git Bash, so before the merge the
macOS and Git Bash jobs are run by hand (`gh workflow run ci.yml --ref <branch>`), as `.claude/CLAUDE.md` asks.

## Facts this rests on

Read on commit 7847b9d (main, after iteration 112); every finding still holds.

- **The gate** (`scripts/gate.sh`, rules in `skills/workflow/parallel.md`, "The pause and the limits"): exit 0 prints
  `gate: issues per run: <k>`, with `--issue` also `gate: spent on #<n>: $<x> of $<l>`, and `gate: go`; exit 1 prints
  `gate: paused: <reason>`, exit 4 `gate: paused: epic #<e> has the label paused`, exit 3 `gate: limit: <reason>` on
  standard output; exit 2 prints `gate: cannot check: <reason>` on standard error (also a usage error). It may print
  notes on standard error on a go (`gate: minutes per issue not measured (no slot and no driver run)`, the base
  configuration's note). The skills turn exit 1 and 4 into `Stopped: paused: <the gate's reason>. Nothing more was
  started.`, exit 2 (and a gate that cannot run) into
  `Stopped: the gate could not check the pause and the limits: <the reason>. Nothing more was started.`, and exit 3
  into **A breach** (a comment, the label `blocked`, then `Stopped: limit: <reason>. Labelled blocked.`). The gate runs
  "exactly" at six points; point 3 is "right before" the room check, which comes "after the count and before the step
  report of that launch (only a `dispute-<k>` step is reported before its count)".
- **The report** (`slot.sh --report <step> --slot <n> --skill <skill> --role <role>`) exits 1 with one line on standard
  error when the slot is not in use, is held by a claim, or a name is not 1 to 40 letters, digits or `-`. The skills
  say: "A report that fails never stops the run: go on, and name a failed report once in the final message"
  (`skills/spec/SKILL.md` "Reporting the steps", `skills/shared/reporting.md`). No skill prints a line of its own for
  it.
- **The status change** is prose in each skill: "Set the status to **Spec** right away and read it back (a status
  already at Spec is not set again; it is read back) (`gh project item-list` for the item id, `gh project field-list`
  for the field and option ids, then `gh project item-edit`)" (`/spec` step 2.1; the same for Spec review in step 5,
  In progress in `/next` step 2.1 with "a status already at In progress or Review is not set again", `/fix` step 3,
  `/fix all`'s start, Review in `/next` step 6 "read it back, and check it again after a minute", Review in `/fix`
  step 6, a part's In progress in `skills/next/parts.md` "read it back, and again after a minute; when it reads
  anything else (board automation), set In progress and read it back", and rows N1 and N2a of
  `skills/next/resume.md`). **No skill names a line for a status that could not be set or read back.** `gh project
  item-edit` also needs the project id, which no skill names (`tests/smoke-flow.sh` uses `gh project view <p> --owner
  <o> --format json`).
- **The guard** (`scripts/guard.sh`, run by `hooks/hooks.json` before every Bash and PowerShell call) refuses a status
  edit to Ready or Approved only when the tool call's text holds `gh project item-edit` with that option id or the
  GraphQL mutation naming it. A call `bash ".../scripts/step.sh" --issue 7 --status Ready` holds neither, so the guard
  lets it through: the script must refuse.
- **The end-to-end pass** (`tests/smoke-flow.sh`, iteration 98 decision 7) sets each status with three `skill` steps
  whose fragments are `gh project item-list`, `gh project field-list` and `gh project item-edit` of `skills/spec/SKILL.md`
  or `skills/next/SKILL.md`, then reads it back; its fake `gh` answers `project item-list` without `--jq` with the items
  as JSON (`id`, `content.number`, `content.type`, `content.repository`, `status`), `project field-list` with
  `tests/fixtures/flow/fields.json`, `project view` with `{"id": "PVT_flow", "number": 1}`, and the gate's `parent {`
  query. Its Backlog row borrows the fragments of `/spec` because `/story` names no item-edit.
- **The run permissions** (`skills/init/SKILL.md`, group D) name seven scripts; `27 + 25 × worktrees.slots` rules.
  `tests/lint.sh` pins `7 rules`, `the seven scripts of nightmill`, `**Seven scripts**` and each name of group D;
  `tests/test-rebase-conflict.sh` and `tests/test-checkpoints.sh` pin `27 + 25 × worktrees.slots`.
- **The layout** of `.claude/CLAUDE.md` must name every `scripts/*.sh` (`tests/test-docs-low-gaps.sh` (b)), and the
  README must name it (a). `tests/test-script-help.sh` lists every user-facing script.
- `tests/test-claim.sh` pins `Set the status to **Spec**`, `Set the status to **In progress**` and `Set the status to
  In progress` after **The claim** in the three skills.

## Decisions

1. **The script and its flags.** `scripts/step.sh`, bash, mode 100755, sourcing `lib/json.sh`, `lib/baseconfig.sh`
   and `lib/gh.sh`:

   ```
   step.sh --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step>]] [--status <status> [--keep <status> | --again-after <seconds>]]
   step.sh -h | --help
   ```

   - `-h` or `--help` in any position prints the usage line (the first line of the block above, starting `usage:
     step.sh`) on standard output and exits 0, before git or gh runs.
   - `--issue <n>`: required, `^[1-9][0-9]{0,8}$`. `--slot <s>`: `^[1-9][0-9]{0,9}$` (the gate's form), passed to the
     gate. `--skill`, `--role`, `--step`: all three or none, only with `--slot`, each 1 to 40 letters, digits or `-`
     with a letter or digit first (the rule of `slot.sh --report`), so a bad name is a usage error before anything
     runs. `--status <status>`: one status name (decision 4). `--keep <status>` and `--again-after <seconds>` only with
     `--status`, never together; `--keep` is one of the names `--status` accepts; `--again-after` is a whole number
     from 1 to 120, `^[1-9][0-9]{0,2}$`.
   - Every flag at most once; a flag without its value, an unknown word or a broken rule above is a usage error: the
     usage line on standard error, nothing on standard output, exit 2, and nothing else runs.
   - `--issue` alone is allowed: the call is the gate only (decision 6, without slots).

2. **The order, and where it stops.** In this order, each part only when its flags are given:
   1. the refusal of decision 4 (always, when `--status` is given);
   2. the gate: `bash "<the script's folder>/gate.sh" --issue <n>` with `--slot <s>` when given, in the current
      directory, with the environment as it is (`NIGHTMILL_RUN_STARTED`, `NIGHTMILL_ISSUES_LEFT`,
      `NIGHTMILL_CLOCK_FILE` reach it); its standard output and error are captured, never printed on a go;
   3. the report, with `--step`: `bash "<the script's folder>/slot.sh" --report <step> --slot <s> --skill <skill>
      --role <role>`, its output captured;
   4. the status change and its read-back, with `--status` (decision 5).

   It stops at the first that fails: a refusal, a gate exit other than 0, or a status that cannot be set or read back,
   and runs nothing after it. **A failed report does not stop it**: the skills' rule "a report that fails never stops
   the run" stays, and the status after it is still set; the failure is named in the line of decision 3. (The
   criterion "stops at the first that fails" is read with that rule; see Left.)

3. **The lines and the exit codes.** Every line goes to standard output, exactly one line, except the usage error (on
   standard error). The exit codes:

   | Exit | When | The line |
   |---|---|---|
   | 0 | all went well | `step: #<n>: gate go` + the report part + the status part below |
   | 1 | the gate's exit 1 | `Stopped: paused: <the gate's line without "gate: paused: ">. Nothing more was started.` |
   | 4 | the gate's exit 4 | the same form: `Stopped: paused: epic #<e> has the label paused. Nothing more was started.` |
   | 2 | the gate's exit 2, a gate that did not run or ended with another code | `Stopped: the gate could not check the pause and the limits: <reason>. Nothing more was started.` |
   | 3 | the gate's exit 3 | the gate's line unchanged: `gate: limit: <reason>` |
   | 2 | the configuration cannot be read | `Stopped: step.sh could not read the configuration: <reason>. Nothing was run.` |
   | 2 | `--status` or `--keep` names a status the script does not set (decision 4) | `Stopped: step.sh does not set <name>: it sets <backlog>, <spec>, <specReview>, <inProgress> and <review>. Nothing was run.` |
   | 2 | a usage error | the usage line, on standard error |
   | 5 | the status cannot be set or read back | `Stopped: the status of #<n> could not be set to <status>: <reason>.` |
   | 6 | Ready or Approved (decision 4) | `Stopped: refused: step.sh never sets <name>; only the maintainer sets <ready> and <approved>. Nothing was run.` |

   The gate's `<reason>` of exit 2 is its first standard-error line that starts `gate: cannot check: `, without that
   prefix; when there is none, `gate.sh ended with <code>: <its first line of output, or "no output">`. The gate's
   exit 3 line is printed as it is, because the skill's line (`Stopped: limit: <reason>. Labelled blocked.`) is true
   only after the skill has commented and labelled (decision 8). `<backlog>` and the others are the configured names
   (`board.statuses.backlog` and so on), each with its default (`Backlog`, `Spec`, `Spec review`, `In progress`,
   `Review`); `<ready>` and `<approved>` likewise (`Ready`, `Approved`). `<name>` is the value as given, with leading
   and trailing spaces removed.

   **The line of exit 0**, parts joined by `; `:

   | Part | Text |
   |---|---|
   | always | `step: #<n>: gate go` |
   | `--step`, the report made | `reported <step> to slot <s>` |
   | `--step`, the report failed | `the report <step> to slot <s> failed: <slot.sh's first line of standard error, or "exit <c>">` |
   | `--status`, set | `<status> set and read back` |
   | `--status`, already there | `<status> already, read back` |
   | `--status`, at the `--keep` status | `<keep> already, read back` |
   | `--status`, set twice | `<status> set twice and read back (the board had moved it to <X>)` |

   With `--again-after <w>` the status part ends with ` and again after <w> s` when the later read is `<status>`, or
   with `, set again after <w> s (the board had moved it to <Y>)` when it was set once more then. `<X>` and `<Y>` are
   the names read back, `no status` when the item has none. Examples:
   `step: #7: gate go; reported write-spec to slot 1`,
   `step: #7: gate go; In progress set and read back`,
   `step: #7: gate go; Review set and read back and again after 60 s`,
   `step: #7: gate go; reported slot-taken to slot 2; In progress set twice and read back (the board had moved it to Review)`.

   The reasons of exit 5: `github.owner and github.projectNumber are needed in <the configuration's ref>`;
   `gh project <sub> failed: <gh's first line of standard error, or "exit <c>">` for `item-list`, `field-list`, `view`
   and `item-edit`; the line of `gh_call` for a call that timed out (`no answer from gh project item-edit within <N> s
   (github.ghTimeoutSeconds)`); `the answer of gh project <sub> is not valid JSON`; `#<n> is not among the first 200
   items of project <p> of <owner>`; `project <p> has no field <statusField>`; `the field <statusField> has no option
   <status>`; `it reads <X> after it was set again`.

4. **Which statuses, and the refusal.** `--status` and `--keep` accept the five statuses an agent sets by the status
   table: `board.statuses.backlog` (`/story`, `/nightmill:bug`), `spec`, `specReview`, `inProgress` and `review`, each
   compared exactly with the configured name (or its default). **Refused before any call**, exit 6: a value that,
   with leading and trailing spaces removed and compared case-insensitively (`LC_ALL=C tr '[:upper:]'
   '[:lower:]'`), equals `ready` or `approved` is refused first, before the configuration is read; then a value equal
   in the same way to `board.statuses.ready` or `board.statuses.approved` of the configuration. The refusal runs
   before the gate, the report and every `gh` call, so nothing is logged, reported or changed. `--keep Ready` is
   refused the same way. Any other value (Done, an unknown name) is exit 2 with its line. After the field is read
   (decision 5), the option chosen for `<status>` must not have the id of the option named `<ready>` or `<approved>`;
   if it has, the script stops with exit 6 and
   `Stopped: refused: the option <status> of <statusField> is the option <ready | approved>; step.sh never sets it.`
   before any edit.

5. **The status change and its read-back.** With `<p>` `github.projectNumber`, `<o>` `github.owner`, `<r>`
   `github.repo` and `<F>` `board.statusField` (default `Status`), every call through `gh_call` with the time limit
   `github.ghTimeoutSeconds` (`gh_timeout_set`), each answer written to a temporary file made with
   `mktemp "${TMPDIR:-/tmp}/nightmill-step.XXXXXX"` and removed on exit:
   1. **Read.** `gh project item-list <p> --owner <o> --limit 200 --format json`, parsed with `lib/json.sh`
      (`json_load` and the flat lines, as `gate.sh` reads the epic): the item whose `content.number` is `<n>`,
      `content.type` is `Issue` and, when `<r>` is set, whose `content.repository` equals `<o>/<r>` compared
      case-insensitively. Its `id`, and its status: the value of the key that is `<F>` lower-cased (the key `gh` gives
      the field). No such item: exit 5.
   2. **Already there.** When the status read is `<status>`, or the `--keep` status, nothing is edited; that read is
      the read-back (the skills' "a status already at X is not set again; it is read back").
   3. **Set.** Otherwise `gh project field-list <p> --owner <o> --format json` (the field named `<F>`, its id, and the
      ids of its options named `<status>`, `<ready>` and `<approved>`), the check of decision 4,
      `gh project view <p> --owner <o> --format json` (its `id`), then
      `gh project item-edit --id <item> --project-id <project id> --field-id <field id> --single-select-option-id <option id>`.
      The ids are looked up in every call and kept nowhere (the workflow skill's "Look option ids up at runtime").
   4. **Read back** with the call of 1, parsed the same way. `<status>`: done. Anything else (board automation moved
      it): the item-edit of 3 once more (the ids it already has), and read back again; `<status>`: done, "set twice";
      anything else: exit 5, `it reads <X> after it was set again`.
   5. **Again after.** With `--again-after <w>`, after a read-back of `<status>` (set, set twice or already there):
      `sleep <w>`, read once more; `<status>`: done; anything else: the item-edit once more (looking the ids up as in
      3 if it has not yet), and read back; `<status>`: done; anything else: exit 5 as in 4.

   At most one edit plus one more (two more with `--again-after`); no loop. A gh call that fails or times out stops
   with exit 5 at once.

6. **Where the skills make the step call.** The call is named **the step call**; each place below replaces the separate
   calls it lists. `<s>`, `--skill`, `--role` and `--step` are those of the report the skill made there; without slots
   the call has no `--slot`, `--skill`, `--role` or `--step` (a run without slots reports nothing); `--slot <s>` is
   given once a slot is taken, also on a call that reports nothing, as the gate's `--slot` was. Every status name is
   written as the configuration's key, `"<board.statuses.spec>"` and so on.

   | Skill (file) | Where | The step call | It replaces |
   |---|---|---|---|
   | `/spec` (`SKILL.md` step 2.1) | Set the status to **Spec** | `--issue <n> --status "<board.statuses.spec>"` | the three gh calls and the read-back |
   | `/spec` (`SKILL.md` step 5) | Set the status to **Spec review** | `--issue <n> --slot <s> --status "<board.statuses.specReview>"` | the same |
   | `/next` (`SKILL.md` step 2.1) | Set the status to **In progress** | `--issue <n> --status "<board.statuses.inProgress>" --keep "<board.statuses.review>"` | the same, and "a status already at In progress or Review is not set again" |
   | `/next` (`SKILL.md` step 6) | set the status to **Review**, read it back, again after a minute | `--issue <n> --slot <s> --status "<board.statuses.review>" --again-after 60` | the same |
   | `/next` (`parts.md`) | a part that is not the last: In progress read back, again after a minute, set when moved | `--issue <n> --slot <s> --status "<board.statuses.inProgress>" --again-after 60` | the same |
   | `/next` (`resume.md` N1) | Review set when it is not, read back, again after a minute; a part: In progress the same | the two calls above | the same |
   | `/next` (`resume.md` N2a) | In progress set when it is not, read back | `--issue <n> [--slot <s>] --status "<board.statuses.inProgress>"` | the same |
   | `/fix` (`SKILL.md` step 3) | **Set the status to In progress** | `--issue <n> --status "<board.statuses.inProgress>"` | the same |
   | `/fix` (`SKILL.md` step 6) | Set the status to Review and read it back | `--issue <n> --slot <s> --status "<board.statuses.review>"` | the same |
   | `/fix all` (`batch.md`, a start) | the claim comment, then set In progress and read it back, report `slot-taken` | `--issue <n> --slot <s> --skill fix --role session --step slot-taken --status "<board.statuses.inProgress>"` | the status calls, the read-back and the report |
   | all three ("Reporting the steps") | the report just before each launch of a role (every row "just before ... launch", `dispute-<k>` included), `manual-check`, `pull-request` and `watch-checks` | `--issue <n> --slot <s> --skill <spec, next or fix> --role <role> --step <step>` | the report and the gate call of point 3 or 5 beside it |

   Every other report stays `slot.sh --report`: `slot-taken` (but in `/fix all`), `resumed`, `changelog`,
   `status-line`, `lane-left`, `handed-over`, `done` and `stopped`, because no gate call stands next to them or a gate
   stop must not keep the report of an end from being written; and the producer's own reports (`tests`, `code`,
   `check`, `commit`, `test`) in its prompt, because it runs no gate. The words `Set the status to **Spec**`, `Set the
   status to **In progress**` and `Set the status to In progress` stay before the call (`tests/test-claim.sh`).
   The report sentences at each launch ("report `write-tests`", "report `fix-round-<k>`" and the like, in the skills
   and the shared files) keep their words: "Reporting the steps" of `/spec` and `skills/shared/reporting.md` say which
   reports are step calls, so the form is written once per file, not at each site. In `/spec` step 4 the step call of
   `pull-request` (first, as today) is also the gate before the push (point 5); the gate before `gh pr create` stays a
   plain `gate.sh` call. In `/next` and `/fix` step 6 the step call of `pull-request` is the gate before the pull
   request opens.

7. **The gate points.** `gate.sh` does not change. In "The pause and the limits" of `skills/workflow/parallel.md`:
   - point 3 becomes: "at every point where **Room on the machine** says to check the room, whether or not
     `parallel.roomCheck` is on, with `--issue` and, once a slot is taken, `--slot`: for the launch of a role and the
     manual check right after that check, in the step call that reports it (**The step call** below; a `dispute-<k>`
     step's call comes before its count, as its report did); for a take and the session's own check right before that
     check, as `gate.sh`;" — the gate of a launch moves from right before the room check to right after it, so a
     room check that waited is followed by a fresh gate, and the gate and the report are one call;
   - point 5 gains: "where the session reports a step there (`pull-request`, `watch-checks`), the gate is that
     report's step call";
   - a new point 7: "at every status change of `/spec`, `/next` and `/fix`, in the step call that sets it." Where no
     gate point stands before a status change (Spec after the claim, In progress, Spec review and Review after the pull
     request opens), this is one more run of the gate; it only reads (Risks).
   - The three skills' "by the six points listed there" becomes "by the seven points listed there". Points 1, 2, 4 and
     6, and every other skill's gate calls, stay `gate.sh` calls.

8. **What the skills do with the step call's exit code.** A new paragraph at the end of "The pause and the limits" in
   `skills/workflow/parallel.md`, exactly:

   ```
   **The step call** (#540). The bookkeeping of a step is one call,
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step>]] [--status "<status>" [--keep "<status>" | --again-after <seconds>]]`
   (`scripts/step.sh`). It runs, in this order, the gate (with `--issue`, and `--slot` when given), the slot's report
   (with `--step`), and the status change and its read-back (with `--status`: a status already at `<status>` or at the
   `--keep` status is not set again but read back; one read back as anything else is set once more, as after board
   automation; with `--again-after` it is read once more after that many seconds and set once more when it moved). It
   stops at the first that fails; a failed report does not stop it. It never sets `board.statuses.ready` or
   `board.statuses.approved` and refuses them before any call. The skills set every status with it, and never with
   `gh project item-edit`. What the skill does with its exit code:
   - **0**: go on. A line with `; the report <step> to slot <s> failed: ` names a failed report: say it once in the
     final message.
   - **3**: **A breach** below, with `<reason>` its line without `gate: limit: `.
   - **1, 2, 4, 5 or 6**: its line starts with `Stopped: `; stop with it as the run's `Stopped:` line, with the clean-up
     and the `stopped` report (`slot.sh --report`) of the skill's other `Stopped:` lines. In `/fix all` 1 and 2 stop
     the whole run, and 4, 5 and 6 end that bug only, listed as `stopped` with the line's reason, as the gate's 4 does.
   - A call that cannot run, or a non-zero exit without a `Stopped:` line: as 2, with
     `Stopped: the gate could not check the pause and the limits: <its standard error on one line>. Nothing more was started.`
   ```

   The index of `skills/workflow/SKILL.md` adds "The step call" to the paragraphs of `parallel.md` and "or setting a
   status" to its "Read it before". **The status flow** there adds, after "read it back (`gh project item-list`)
   before telling anyone a status": "(the skills do both with **The step call** in Parallel work)"; **Hard rules** adds
   after "the plugin's guard hook refuses a status edit to Ready or Approved": ", `scripts/step.sh` refuses to set
   them". "Reporting the steps" of `/spec` and `skills/shared/reporting.md` say: "A report just before a launch of a
   role, of the manual check, of the pull request and of each watch call is the step call (**The step call** in
   **Parallel work**), made right after the room check where one is made; every other report is one call of
   `slot.sh --report`", followed by the existing command; the failed-report sentence gains "(a step call names it in
   its line)".

9. **The run permissions and the README.** `/init`'s group D becomes 8 rules, with `step` added after `approval`
   (`slot`, `room`, `gate`, `validate-config`, `status`, `parts`, `approval`, `step`); **Count.** becomes
   `28 + 25 × worktrees.slots` rules and one directory: 78 rules for 2 slots, 128 for 4; its report text "the seven
   scripts of nightmill" becomes "the eight scripts of nightmill". The README: a row of the scripts table after
   `scripts/gate.sh`,
   `| scripts/step.sh | The bookkeeping of a step in one call: the gate, the slot's report, the board status change and its read-back, in that order, stopping at the first that fails; refuses Ready and Approved before any call. |`;
   in "Run permissions" `**Eight scripts**` with `approval` and `step`, and `28 + 25 × worktrees.slots` rules (78 for
   2 slots); the "Re-running" bullet adds "Until `/init` runs again after the upgrade to the version of iteration 113,
   every step call of `/spec`, `/next` and `/fix` prompts in an interactive session and is denied in a headless run,
   where the skill stops with the gate's `Stopped:` line."; the security row "An agent cannot set Ready or Approved"
   becomes "enforced by the guard hook, where it runs, and by `scripts/step.sh`, which refuses them before any call";
   the list of test commands adds
   `bash tests/smoke-step.sh   # step.sh: the gate, the report and the status change of a step against a fake gh`.
   `.claude/CLAUDE.md` adds `step` to the scripts line of "Layout" (`tests/test-docs-low-gaps.sh` requires it).

10. **The tests.**
    - **`tests/smoke-step.sh`** (new): `scripts/step.sh` in a throwaway project (a bare `origin.git`, a main checkout
      with `.claude/nightmill.json` committed, pushed and set as `origin/HEAD`, `github` `acme`/`widgets`/project 1,
      `worktrees` root `../wt`, 2 slots, `verification.check` `true`), a slot taken with `slot.sh --take feat/1-step
      --skip-warmup`, and a fake `gh` in `$tmp/bin` that logs with `tests/fake-gh.sh` and keeps the item's status in a
      state file; fixtures in `tests/fixtures/step/` (`fields.json`, the items, the expected calls). The fake answers
      `project item-list` (items JSON), `project field-list`, `project view`, `project item-edit` (sets the state) and
      the gate's `parent {` query; knobs make it move the status after an edit (`FAKE_MOVE=<name>` once, or every
      time), fail one subcommand (`FAKE_FAIL=<sub>`, `fake gh: boom`), give the epic the label `paused`, or leave the
      item out. The steps, each checking the exit code, the whole standard output, an empty standard error where it
      says so, and the gh log against an expected file (`fake_gh_expect`):
      1. `-h` and `--help`, first and last: the usage line, exit 0, no gh call.
      2. Usage errors, each exit 2, the usage line on standard error, nothing on standard output, an empty log and no
         ledger line: no `--issue`; `--issue 0`; `--step` without `--slot`; `--skill` without `--step`; `--keep`
         without `--status`; `--keep` with `--again-after`; `--again-after 0` and `121`; a flag twice; an unknown flag;
         a step name with a space.
      3. Refusals, exit 6, the line, an empty log, the slot's marker unchanged: `--status Ready`, `--status Approved`,
         `--status ready`, `--status " Approved "`, `--keep Ready`; and with `board.statuses.ready` `Groomed`,
         `--status Groomed`.
      4. Not set by the script, exit 2, its line, an empty log: `--status Done`, `--status Nope`.
      5. The gate: `limits.paused` true → exit 1, a line that starts `Stopped: paused: limits.paused is true on ` and
         ends `. Nothing more was started.`; the epic labelled `paused` → exit 4 with `epic #<e> has the label paused`; `limits.issuesPerRun`
         0 → exit 2, `Stopped: the gate could not check the pause and the limits: limits.issuesPerRun must be a whole
         number from 1 to 100, got 0. Nothing more was started.`; a working-minutes limit run out
         (`limits.minutesPerIssue` 1 and `NIGHTMILL_RUN_STARTED` an hour before the clock of `NIGHTMILL_CLOCK_FILE`)
         → exit 3 and a line that starts `gate: limit: #7 has been worked on for `. In each, no report (the marker's step
         unchanged) and no `project` call in the log.
      6. All well: the item at Approved, `--issue 7 --slot 1 --skill next --role implementer --step implement --status
         "In progress"` → exit 0, exactly `step: #7: gate go; reported implement to slot 1; In progress set and read
         back`, an empty standard error, the slot's step `implement` (`slot.sh --status --porcelain`, field 9), one
         ledger `step` line, and the log: the gate's query, item-list, field-list, view, item-edit, item-list.
      7. Already there: at Spec, `--status Spec` → `... Spec already, read back`, the log the gate's query and one
         item-list. With `--keep Review` at Review and `--status "In progress"` → `Review already, read back`.
      8. Moved once: `FAKE_MOVE=Review` after the first edit → `In progress set twice and read back (the board had moved
         it to Review)`, two item-edits in the log. Moved every time → exit 5, `Stopped: the status of #7 could not be
         set to In progress: it reads Review after it was set again.`
      9. `--again-after 1`, moved after the wait → `..., set again after 1 s (the board had moved it to In progress)`;
         not moved → `... and again after 1 s`.
      10. Failures, exit 5, the reason of decision 3: `FAKE_FAIL=item-edit` (`gh project item-edit failed: fake gh:
          boom`), `FAKE_FAIL=item-list`, the item left out (`#7 is not among the first 200 items of project 1 of
          acme`), `--status Spec` on a field without that option (`the field Status has no option Spec`), the config
          without `github.projectNumber`.
      11. A failed report: `--slot 2` (not in use) with `--step implement --status Spec` → exit 0, the line
          `step: #7: gate go; the report implement to slot 2 failed: slot 2 is not in use; Spec set and read back`.
      12. Without slots: `--issue 7` → exactly `step: #7: gate go`; `--issue 7 --status Spec` → `step: #7: gate go;
          Spec set and read back`. One line on standard output in every exit-0 step.
      13. The guard does not see it, and the script refuses anyway: the event of `bash "$PLUGIN/scripts/step.sh"
          --issue 7 --status Ready` given to `scripts/guard.sh` exits 0 (no refusal of the guard), and the command
          itself exits 6.
    - **`tests/smoke-flow.sh`** (behaviour: the pass runs the skills' commands as they are written): in
      `tests/fixtures/flow/pass.txt` the **Set X** of Spec, Spec review, In progress and Review become one `script`
      step each, with the fragment of the step call in the skill that makes it (`scripts/step.sh" --issue <n> --status
      "<board.statuses.spec>"` in `skills/spec/SKILL.md`, and the like) and the command
      `bash "$PLUGIN/scripts/step.sh" --issue 7 --status Spec` (Spec review and Review with `--slot 1`; In progress
      with `--keep Review`; Review with `--again-after 1`, a value of the pass's own); each is followed by the read-back
      step and the `status` step it has today. The Backlog row keeps its three calls with fragments from
      `skills/workflow/SKILL.md` (`gh project item-list`, `gh project field-list`) and `skills/bug/SKILL.md`
      (`gh project item-edit --id <item id>`), since `/spec` no longer names them. After the take at Spec, a `script`
      step `bash "$PLUGIN/scripts/step.sh" --issue 7 --slot 1 --skill spec --role specWriter --step write-spec` (the
      fragment from "Reporting the steps" of `/spec`) and a `slot 1 running` step. `expected-gh.txt` changes with it:
      for each step call the gate's `parent {` query and the script's project calls; the guard's `field-list -q` lines
      of those four edits are gone, which shows the edit no longer passes the guard and is refused in the script.
    - **`tests/test-step-calls.sh`** (new, a lint-like test over the skills' text, and a regression guard for the
      behaviour shown by the two tests above and the manual check): (1) no file under `skills/spec`, `skills/next`,
      `skills/fix` and `skills/shared` names `gh project item-edit` or `gh project field-list`; (2) each row of the
      table of decision 6 has its call in its file (the flags pinned by fragment, e.g. `--status
      "<board.statuses.review>" --again-after 60` in `skills/next/SKILL.md`); (3) "Reporting the steps" of `/spec` and
      `skills/shared/reporting.md` name `scripts/step.sh" --issue <n> --slot <n>` with `--step <step>` and
      `slot.sh" --report <step>`; (4) `skills/workflow/parallel.md` has **The step call** with the five exit-code
      bullets and the points 3, 5 and 7 of decision 7, and the three skills say "the seven points". Each check has a
      break case run on a copy in a temporary folder: an `item-edit` written back into `skills/fix/SKILL.md`, the
      `--again-after 60` removed from `skills/next/parts.md`, the step call removed from `skills/shared/reporting.md`.
    - **Pins that move**: `tests/lint.sh` (`8 rules`, `the eight scripts of nightmill`, `**Eight scripts**`, and a check
      that group D names `step`); `tests/test-rebase-conflict.sh` and `tests/test-checkpoints.sh`
      (`28 + 25 × worktrees.slots`); `tests/test-script-help.sh` (`step` in its list); `tests/check.sh`: `add bash
      smoke-step.sh`, `add bash test-step-calls.sh`, `map scripts/step.* smoke-step.sh,smoke-flow.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh`,
      `map tests/fixtures/step/* smoke-step.sh`, `smoke-step.sh` added to the maps of `scripts/gate.*`,
      `scripts/slot.*` and `tests/fake-gh.sh`, and `test-step-calls.sh` to the maps of `skills/spec/*`,
      `skills/next/*`, `skills/fix/*`, `skills/shared/*` and `skills/workflow/*` (with `smoke-flow.sh` where it is
      missing).

11. **Portability.** `scripts/step.sh` and the new tests run under `set -uo pipefail` and use no associative array, no
    `mapfile` or `readarray`, no `${x,,}` or `${x^^}` (lower case with `LC_ALL=C tr`), `awk` without GNU extensions,
    `[[ =~ ]]` only with patterns bash 3.2 reads, `\r` stripped from every line `gh` prints, whole seconds for
    `sleep`, every `gh` call through `gh_call`, `mktemp` with a template under `${TMPDIR:-/tmp}`, and the base
    configuration through `lib/baseconfig.sh` (`MSYS_NO_PATHCONV=1` there for Git Bash). The test repository commits
    with `-c user.name=test -c user.email=test@example.invalid`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A command takes the issue, the slot, the step and an optional status, and runs the gate, the report, the status change and the read-back in that order | Decisions 1, 2 and 5 |
| 2 | It stops at the first that fails and prints the line the skill prints today | Decisions 2 and 3 (the gate's lines as the skills print them; new lines where the skills have none, see Left) |
| 3 | It refuses to set Ready or Approved | Decision 4 |
| 4 | Its output is one line when all went well | Decision 3 (the line of exit 0) |
| 5 | The skills call it where they made the separate calls | Decisions 6, 7 and 8 (and 9 for the permissions) |

## Tests

- Criterion 1: `tests/smoke-step.sh` steps 1, 2, 6, 7, 9 and 12: the flags and their errors, and the log of step 6
  shows the gate's query first, then the project calls, with the report between (the marker's step and the ledger
  line). `tests/smoke-flow.sh`: the pass sets every agent status with the script.
- Criterion 2: `tests/smoke-step.sh` steps 5, 8 and 10: after a gate stop no report and no project call; after a
  failed edit or read no further call; each line as decision 3 gives it. Step 11: a failed report does not stop the
  status.
- Criterion 3: `tests/smoke-step.sh` steps 3 and 13 (an empty log: refused before any call, also when the guard lets
  the call through); `tests/smoke-flow.sh` keeps its `refused` steps for an agent's own `gh project item-edit` to Ready
  and Approved.
- Criterion 4: `tests/smoke-step.sh` steps 6, 7, 8, 9, 11 and 12: exactly one line on standard output and nothing on
  standard error.
- Criterion 5: `tests/smoke-flow.sh` (the skills' own step calls run in the pass, by fragment, and set the board),
  `tests/test-step-calls.sh` (no other way to set a status is left, and each call of decision 6 is in its file), the
  moved pins of decision 10, and `bash tests/check.sh` green. That a run makes the step call at each point, in place
  of the separate calls, and that a headless run is not refused, is shown only by the manual check.

**The manual check** (`verification.manualCheckText`), after `/init` has been run again with this checkout so the run
permissions name `step`, in a scratch project on a board of its own, from another folder with
`claude --plugin-dir <this checkout>` (decision record 0003). After each run, read the session's transcript
(`~/.claude/projects/<project>/<session>.jsonl`) for its Bash calls:

1. **`/nightmill:spec <n>`** on a Ready story: one step call with `--status "Spec"` after the claim and none of
   `gh project item-list`, `field-list` or `item-edit` for it; one step call with `--step write-spec` right after the
   room check and no separate `gate.sh` or `slot.sh --report` beside it; the same for `spec-review`, `pull-request` and
   `watch-checks`; one step call with `--status "Spec review"` after the pull request opens. The board shows Spec, then
   Spec review; `slot.sh --status` showed the steps.
2. **`/nightmill:next <n>`** on the approved story: In progress set by one step call with `--keep`; `write-tests`,
   `implement`, `code-review` (and `manual-check` when it applies) each one step call; `pull-request`, then the step
   call of Review with `--again-after 60` after the delivered status line, its line `... and again after 60 s` or
   `set again after 60 s`; the run's final message names no failed report.
3. **`/nightmill:fix <n>`** on a Ready bug: In progress and Review by step calls; the tester's, the fixer's and the
   reviewer's reports by step calls.
4. **A refusal.** In the same session, ask the agent to run
   `bash "<this checkout>/scripts/step.sh" --issue <n> --status Ready`: exit 6 and the refusal line; the board is
   unchanged.
5. **A headless step.** `NIGHTMILL_RUN_STARTED=$(date +%s) claude --plugin-dir <this checkout> -p "/nightmill:fix <n>"
   --permission-mode manual` on a Ready bug: the step calls run without a refusal and the run reaches its pull request.

## Files touched

- `scripts/step.sh` (new): decisions 1 to 5 and 11. Implementer.
- `skills/workflow/parallel.md`: points 3, 5 and 7 (decision 7) and the paragraph **The step call** (decision 8).
  Implementer.
- `skills/workflow/SKILL.md`: the index row of `parallel.md`, the sentence of **The status flow** and of **Hard rules**
  (decision 8). Implementer.
- `skills/spec/SKILL.md`: "the seven points"; steps 2.1 and 5 (decision 6); step 4's gate; "Reporting the steps"
  (decision 8). Implementer.
- `skills/spec/extra-round.md`: its launches' reports follow "Reporting the steps"; a gate before a launch named there
  becomes the step call. Implementer.
- `skills/next/SKILL.md`, `skills/next/parts.md`, `skills/next/resume.md`: "the seven points"; the status calls of
  decision 6; step 6's gate. Implementer.
- `skills/fix/SKILL.md`, `skills/fix/batch.md`, `skills/fix/fast-lane.md`: "the seven points"; the status calls of
  decision 6 (and `/fix all`'s exit codes, decision 8); the fast lane's `fast-fix` report follows "Reporting the
  steps". Implementer.
- `skills/shared/reporting.md`: the step call (decision 8). Implementer.
- `skills/init/SKILL.md`: group D, the count and the report text (decision 9). Implementer.
- `README.md`, `.claude/CLAUDE.md`: decision 9. Implementer.
- `tests/smoke-step.sh`, `tests/fixtures/step/` (new): decision 10. Tester.
- `tests/test-step-calls.sh` (new): decision 10. Tester.
- `tests/fixtures/flow/pass.txt`, `tests/fixtures/flow/expected-gh.txt`: decision 10. Tester.
- `tests/check.sh`, `tests/lint.sh`, `tests/test-script-help.sh`, `tests/test-rebase-conflict.sh`,
  `tests/test-checkpoints.sh`: the pins of decision 10. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 113 (#540): one command does the bookkeeping of a step: scripts/step.sh --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step>]] [--status <status> [--keep <status> | --again-after <seconds>]] runs the gate, the slot's report, the board status change and its read-back in that order, stops at the first that fails with the Stopped: line the skill printed (a failed report does not stop it), prints one line when all went well, sets a status once more when the board's automation moved it, and refuses Ready and Approved before any call. /spec, /next and /fix set every status with it and make it for the report of each launch, the manual check, the pull request and each watch call, which is also that point's gate (now right after the room check). /init's run permissions name the script (28 + 25 per slot rules). tests/smoke-step.sh tests it against a fake gh, tests/smoke-flow.sh sets the statuses of its pass with it, and tests/test-step-calls.sh fails when a skill sets a status any other way.
  ```

## Risks

- **A gate run after the pull request opened** (point 7). The step call of Spec review or Review runs the gate first;
  when the project or the epic was paused, a limit ran out or gh failed in the seconds since the pull request opened,
  the run stops with the status still at Spec or In progress while its pull request is open. Today no gate runs in
  that window. For `/next` and `/fix` the board's "Pull request linked to issue" workflow moves the item to Review on
  its own; for `/spec` the item stays at Spec until `/spec <n>` runs again (row S1 of its resume finishes step 5). Left
  names the alternative.
- **Not yet allowed.** Until `/init` runs again, every step call prompts in an interactive run and is denied in a
  headless one, which then stops at its first step call with the gate's `Stopped:` line (decision 8), before any
  change: safe, but every driver step stops. The README's "Re-running" bullet and the changelog say so.
- **The wait inside a call.** `--again-after 60` holds the Bash call for a minute plus up to four gh calls; with
  `github.ghTimeoutSeconds` 60 the worst case is past the Bash tool's default of two minutes. The cap of 120 s and the
  usual answer time of `gh` (under 2 s) limit it; a call ended by the tool counts as one that cannot run (stop, as exit
  2), with the status possibly set.
- **A status read past the first 200 items.** The read uses the board's first 200 items, as the skills' listing does;
  a board kept short by its archive workflow (workflow skill) holds the item. Past it the script stops with exit 5
  and its reason instead of guessing.
- **Fewer calls, the same checks.** A skill that kept a separate gate call beside a step call would run the gate twice;
  `tests/test-step-calls.sh` checks the calls are there, not that the old ones are gone at every launch, so a doubled
  gate is shown only by the manual check. It is harmless (the gate only reads).
- **The pull request touches `.claude/CLAUDE.md`**, so auto-merge is withheld (`.claude/` is never auto-merged) and the
  maintainer merges it, after the manual check and the macOS and Git Bash jobs.

## Size estimate

L: `scripts/step.sh` about 300 lines; `tests/smoke-step.sh` about 300 and its fixtures about 60;
`tests/test-step-calls.sh` about 100; the skills and the workflow files about 70 changed lines; `pass.txt` and
`expected-gh.txt` about 50; `README.md`, `skills/init/SKILL.md`, `.claude/CLAUDE.md`, `tests/check.sh` and the pins about
30; the changelog 1: about 910 changed lines, in one pull request. The skills call a script that must ship in the
same version, and the pass of `smoke-flow.sh` changes with both; a split would leave one pull request whose tests or
skills point at what is not there yet.

## Not done

- **`gate.sh`, `slot.sh --report` and the guard do not change**, nor who sets a status (the story's Out of scope). The
  guard still judges only a tool call's text; it is not taught to read `step.sh` calls.
- **The other gate calls stay `gate.sh`**: point 1 (the start of a run), point 2 (once the issue is known, before the
  claim), point 4 (after a launch returns, with `--role`, `--turns`, `--model`, `--tokens`, `--ms`, which records the
  launch), the gate before a take, before the session's own check, before a push other than `/spec`'s and before
  `gh pr create` in `/spec`; and every gate call of `/check`, `/story`, `/nightmill:bug`, `/nightmill:triage`,
  `/control` and `/retro`.
- **`/story` and `/nightmill:bug`** keep their own board steps (Backlog, the area and the priority); the script accepts
  Backlog, but neither skill calls it here.
- **The room check** stays its own call; the step call does not wait for room.
- **The reports of an end** (`stopped`, `done`, `handed-over`) and `slot-taken`, `resumed`, `changelog`, `status-line`,
  `lane-left`, and the producer's own reports, stay `slot.sh --report`.
- **`/spec`'s resume** reads the status and sets none; it is unchanged.
- **No eval case** is added; the manual check shows the calls a run makes.
- **No change to the board's workflows** or to the time a status is set: each status is set at the moment it is today.

## Left

- **No line today for a failed status change or a failed report.** Criterion 2 asks for "the line the skill prints
  today". For the gate the skills have one per exit code, and the script prints them (decision 3). For the report the
  skills print none and go on ("a report that fails never stops the run"); for a status that cannot be set or read back
  no skill says anything. The spec keeps the report rule (decision 2: a failed report does not stop the call, which
  reads "stops at the first that fails" with the existing rule) and gives the status change a new `Stopped:` line
  (exit 5). The maintainer may rule at approval that a failed report stops the call instead.
- **The gate's place at a launch** moves from right before the room check to right after it (decision 7, point 3), so
  that the gate and the report are one call; otherwise the room check sits between them and no launch could use the
  step call. The other order (the report before the room check, like `dispute-<k>`) would show a launch's step while
  the run still waits for room.
- **The gate before Spec review and Review** (Risks, first item). The alternative is a step call without its gate for a
  status that records a pull request already open, which criterion 1 ("runs the gate") does not allow as written; the
  maintainer may choose it at approval.
