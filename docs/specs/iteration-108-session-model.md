# Iteration 108: the driver's headless session runs on the model and effort that unattended.session names

Status: delivered in iteration 108 (PR #568)

Story #535, the second story of epic #533 (reducing the tokens spent), after #534 (iteration 107, the token records).
Each role already has its model in `roles`, but the session that moves the board, runs git and launches the roles
has none. `scripts/drive.sh` starts `claude -p` without `--model`, so every step runs on the user's default model.
After this iteration a new optional key `unattended.session` holds that session's `model` and `effort` (decision 1).
When it is set, the driver adds `--model <m>` and `--effort <e>` to every `claude -p` it starts (decision 3), and the
summary names them (decision 4). `/nightmill:models` lists the session in a row after the roles (decision 5). A value
that is not a model or an effort stops the driver before anything starts. A model that Claude Code refuses stops the
run after that step, with one line (decision 6). Nothing is ever retried on another model. Without the key, or with
both values empty, the argument vector of every `claude -p` is byte for byte the one of today (decision 7). Changes
`scripts/drive.sh`, `scripts/models.sh` (header comment only), `scripts/lib/models.awk`,
`schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`, `CHANGELOG.md`,
`tests/smoke-drive.sh`, `tests/smoke-models.sh`, `tests/smoke-validate.sh`, `tests/lint.sh` and
`tests/test-drive-docs.sh`.

**Never auto-merged.** A new config key is a story trigger. `/next` therefore opens the pull request without
`--auto`, and the maintainer merges it by hand with `gh pr merge <n> --auto --squash`.

## Story trigger and manual check

**A story trigger: "a new, renamed or removed config key".** `unattended.session` and its two leaves
`unattended.session.model` and `unattended.session.effort` are new. No status changes, and neither does who sets one.
No decision record changes. The slot marker format does not change: `slot-N.json` is not touched, and the `run` and
`tokens` lines of `ledger.tsv` keep their 11 fields (iteration 107 decision 1).

**Compatible** holds. Today `unattended` has no `additionalProperties`. The previous version's driver reads only
`unattended.maxMinutes` and `unattended.summaryIssue`, so it ignores the key and starts `claude -p` as before. Its
validator reports `warning: unattended.session: unknown key`, which is an error only with `--strict`. Its
`models.sh` does not read the key. Two earlier specs fix the step line, and decision 3 amends both: iteration 52
decision 2 ("Each step is exactly one of: ...", "No other flag") and iteration 53 decision 8 ("The step line gains two
flags and two variables, nothing else"). Two earlier rules fix how a step ends, and decision 3 amends both for stop B
(decision 6): iteration 52 decision 3 step 5 (a non-zero exit ends the run with `claude exited <code> in <prompt>`,
also as iteration 53 decision 8 repeats it) and iteration 52 decision 11's exit 1 "when a step's `claude` exited
non-zero". Decision 5 amends iteration 16's table rule (one row per agent role) and, for the session row, its `from` cell rule.
Without the key, the step line is still the one of iteration 53 (decision 7). **Config-driven** holds: the model and the effort live in
`.claude/nightmill.json`, and no script holds a project value. **Generic** holds. **Bash only** holds: the change is in
bash scripts and their smoke steps, and no PowerShell file is added.

**The manual check does not apply.** No file under `skills`, `agents` or `hooks` changes (decision 5 explains why
`skills/models/SKILL.md` stays as it is). The issue's Verification still asks for one run of the real driver with the
key set. That run is under Tests, as the maintainer's verification after the merge. One real `claude -p` with an
unknown model is required before the merge (Tests, "The real refusal run").

**Shells and smoke steps.** `tests/smoke-drive.sh`, `tests/smoke-models.sh` and `tests/smoke-validate.sh` run in bash
on Ubuntu in every pull request's CI, and on macOS (bash 3.2) and in Git Bash on Windows weekly and on a release PR.
Decision 3 uses an array that may be empty under `set -u`, which can break on bash 3.2. So before the merge, the
`/next` session runs the macOS and Windows checks by hand with `gh workflow run ci.yml --ref <branch>`
(`.claude/CLAUDE.md`, "CI and merging").

## Facts this rests on

Read on `spec/108-session-model` at 6ebd396 (equal to `main`) on 2026-12-05, with Claude Code 2.1.337 on macOS. The
sandbox blocks network access, so no real `claude -p` call reached the API.

- **How the driver starts a step today** (`scripts/drive.sh` `run_step`, line 691): `(cd "$main" &&
  NIGHTMILL_RUN_STARTED=$step_t0 NIGHTMILL_ISSUES_LEFT=$left exec claude -p "$prompt" --permission-mode manual
  --output-format json --max-turns "$3" --max-budget-usd "$4")`. There is no `--model`, no `--effort` and no
  `--fallback-model`. Both kinds of step use this one line: `/nightmill:fix all` (line 800) and
  `/nightmill:next <N>` (line 834). The script runs with `set -uo pipefail`.
- **How the driver reads its keys.** `whole <key>` (lines 70 to 89) reads `unattended.<key>` through `raw_of`, which
  gives the kind and value of a node from `JSON_FLAT`. A bad value prints
  `drive: unattended.<key> must be ..., got <shown>` on stderr and exits 2, before any `gh` or `claude` call. `<shown>`
  is `json_quote` of a string, `null`, `{...}`, `[...]`, or the number as written. `tests/smoke-drive.sh`
  `bad_limit` checks this (exit 2, no `gh` call, no comment).
- **What `claude` takes** (`claude --help`, 2.1.337). `--model <model>` is described as "Model for the current
  session. Use an alias for the latest model (e.g. 'fable', 'opus', or 'sonnet') or a model's full name."
  `--effort <level>` is described as "Effort level for the current session (low, medium, high, xhigh, max)".
  `--fallback-model <model>` gives "Models to fall back to when the main model is busy or unavailable". So
  `claude -p` takes a full model name where the Agent tool takes only aliases: the roles' pattern
  `^(sonnet|opus|haiku|fable)?$` exists because "a full model id is refused at launch" (schema, `roles.<role>.model`).
  The effort levels are the same five that `roles.<role>.effort` already takes (iteration 77 decision 2).
- **What `claude` says about a model it cannot use.** The binary of 2.1.337 holds the text
  `There's an issue with the selected model (<model>). It may not exist or you may not have access to it.`,
  followed by `Run /model to pick a different model.` or a `Try switching to <model>.` hint. The hint only suggests a
  switch: without `--fallback-model`, nothing in the help says that a headless run changes model by itself.
  **Assumed, not run** (there is no network here): `claude -p --output-format json` with such a model exits non-zero,
  or prints a result with `is_error` true, and this text is in `result` or on stderr. One real run must confirm it
  before the pull request is merged (Tests, "The real refusal run").
- **The models a step ran on are in its result.** Since iteration 107, `<run>/step-<k>.json` keeps the result as
  printed, and its `modelUsage` has one key per model the run used. The driver writes one `tokens` line of source
  `model` per key. `modelUsage` also lists the roles' models, which the skills pass explicitly in every Agent call
  (workflow skill, **Which model**). So the result shows the session's model among others, and not apart from them.
- **The table of `/nightmill:models`** (`scripts/lib/models.awk`) has one row for each of the eight roles, with the
  columns `role`, `does`, `model`, `from`, `effort`, `rank` and `check`. Every column but the last is padded to its
  widest cell. The table is followed by the `ranking:` line, the `pairings:` line and, when `nconfig == 0` and there
  is no ranking, the line on the schema's defaults. `tests/lint.sh` ("models is wired") checks that `models.awk`
  knows every key of `properties.roles.properties`. "Agent roles are defined in the workflow skill" checks that the
  workflow skill names each of those keys.
- **The schema lint** ("every schema key is described") needs a description on every property and, on every optional
  leaf, a default (or a `Default: ` sentence). The README table must name every top-level key, and only paths of the
  schema in its first cells. "Schema keywords are supported" allows only letters, digits, space and `-=_.*()?|^$` in a
  `pattern`: no character class and no backslash.
- **`tests/test-drive-docs.sh` line 61** (`entry`) takes the schema lines of an `unattended` key from that key's own
  line to the first line with `}`. `maxMinutes` and `summaryIssue` are each one line that ends in `}`, so their
  entries are that one line wherever `session` stands. The position of `session` does not matter to the test.
- **What a step's result holds.** `run_step` writes the result text to `<run>/step-<k>.result` (line 701).
  `build_summary` reads a skill's stop from it with `grep -m 1 '^Stopped:'` (line 295). A skill whose role's model is
  refused prints `Stopped: the <role> role cannot run on <model>: <the reason>. Nothing was started on another model.`
  (workflow skill, **When the model cannot be used**), and that reason may quote Claude Code's `selected model` text.
- **How a run ends.** `ended <reason> <code>` (line 424) prints `drive: ended: <reason>` and builds the summary, whose
  head is `Ended: <reason>.` (`build_summary`, line 251, adds the full stop). Every reason passed today has no final
  full stop. An end can come with no step run: `Ended: nothing Ready or Approved.` (line 838, `steps` 0).
- **The exit codes in the header comment** of `drive.sh` (lines 32 to 35) list for exit 1 "it could not start, a
  step's claude exited non-zero, a board read failed or the summary could not be posted". README "The driver" step 4
  lists the ends of a run: no item left, the time limit, the kill switch, a step's `claude` fails, no slot or no room.
- **The name `session`** is already in use: `limits.turnsPerRole.session` is "the turns of a headless run per issue",
  read by the driver as `--max-turns` (iteration 53).

## Decisions

1. **The key is `unattended.session`, and it is not a role.** In `properties.unattended.properties`, after
   `summaryIssue`:

   ```json
   "session": {
     "type": "object",
     "description": "The model and the reasoning effort of the headless session the driver starts for every step (claude -p), the session that moves the board, runs git and launches the roles. Not a role: the roles keep their own models (roles), and the session is never compared with a role. Read by scripts/drive.* and shown by scripts/models.*; an interactive session is not affected.",
     "properties": {
       "model": { "type": "string", "pattern": "^(sonnet|opus|haiku|fable|claude-.*)?$", "default": "", "description": "The model every driver step is started on, passed as claude -p --model: an alias (sonnet, opus, haiku, fable) or a full model name: claude- followed by a lowercase letter or digit, then lowercase letters, digits, . and -, at most 100 characters after claude-. The driver refuses any other value before a step starts; this pattern lets more through, because a schema pattern here cannot hold a character class. Empty or absent: not set, so no --model is passed and the step runs on Claude Code's default model, as before. A model Claude Code cannot use stops the run; the driver never starts a step on another model." },
       "effort": { "type": "string", "pattern": "^(low|medium|high|xhigh|max)?$", "default": "", "description": "The effort every driver step is started at, passed as claude -p --effort: low, medium, high, xhigh or max. Empty or absent: not set, so no --effort is passed." }
     }
   }
   ```

   The description of `unattended` ("Read by scripts/drive.* only") gets `; unattended.session is also shown by
   scripts/models.*` before its final full stop. Why not `roles.session`:
   - The session is not an agent role. It is not launched through the Agent tool, so the Agent tool's alias-only
     pattern does not fit it.
   - Every key under `roles` must be a role that the workflow skill defines, that has an agent and that `models.awk`
     pairs. Adding `session` there would change those rules and the workflow skill.
   - The issue keeps an interactive session out of scope, and `unattended` is the group read only by the driver.
   The shape `{ model, effort }` mirrors `roles.<role>`, and the name follows `limits.turnsPerRole.session`.
   `scripts/validate-config.sh` and `scripts/lib/validate.awk` do not change: the schema alone makes the validator
   reject a value outside the patterns (`error: unattended.session.model: must match the pattern ..., got "..."`)
   and a value that is not a string (`expected string, got <kind>`).
2. **The values the driver accepts.** The driver reads the key in its configuration phase, right after
   `summaryIssue`, with `raw_of`.
   - **`unattended.session`** may be absent or an object. Anything else stops the driver:
     `drive: unattended.session must be an object, got <shown>`.
   - **`model`** is absent or `""` (not set), or a string matching
     `^(sonnet|opus|haiku|fable|claude-[a-z0-9][a-z0-9.-]{0,99})$`. Anything else stops the driver (decision 6, stop A).
   - **`effort`** is absent or `""` (not set), or one of `low`, `medium`, `high`, `xhigh`, `max`, case-sensitive.
     Anything else stops the driver (decision 6, stop A).

   The driver's model rule is stricter than the schema pattern (`claude-.*`), because the lint allows no character
   class in a schema pattern (Facts). So the validator lets through `"claude- x"`, and the driver refuses it before
   anything starts. The description of `unattended.session.model` (decision 1) states the driver's form and says that
   the driver refuses more than the validator, so the maintainer reads one rule. A Bedrock or Vertex model id, and a suffix such as `[1m]`, are not accepted (Not done).
3. **How the values reach `claude -p`.** The driver builds an array `sess_args` once in its configuration phase:
   `--model <m>` when the model is set, then `--effort <e>` when the effort is set. In `run_step`, the command
   becomes:

   ```
   exec claude -p "$prompt" --permission-mode manual --output-format json --max-turns "$3" --max-budget-usd "$4" ${sess_args[@]+"${sess_args[@]}"}
   ```

   The `${a[@]+"${a[@]}"}` form expands an empty array to nothing under `set -u`, also on bash 3.2. The two flags come
   last, so the existing ten arguments keep their order. Every step gets the same flags: `/nightmill:fix all` and
   `/nightmill:next <N>`, the first step and every later one. The driver never passes `--fallback-model`, and it never
   reruns a step without `--model`. The header comment of `drive.sh` names `unattended.session` among the keys read,
   and the optional `--model <m> --effort <e>` in the command line it quotes. Its exit-code list adds to exit 1
   "the session's model was refused (unattended.session.model)" (decision 6 B).

   **This amends two earlier rules of the step line**, and nothing else in them:
   - iteration 52 decision 2: "Each step is exactly one of: ..." and "No other flag". A step may now also end in
     `--model <m>` and `--effort <e>`. The flags it forbids (`--bare`, `--dangerously-skip-permissions`,
     `--permission-mode bypassPermissions` or `auto`, `--allowedTools`, `--continue`, `--resume`) stay forbidden.
   - iteration 53 decision 8: "The step line gains two flags and two variables, nothing else". The step line of
     iteration 53 is kept as it is, and these two flags are the only ones added after it.

   **Stop B (decision 6) amends two earlier rules of how a step ends**, and nothing else in them:
   - iteration 52 decision 3 step 5: "A step whose `claude` exits non-zero ends the run with `claude exited <code> in
     <the step's prompt>`. Otherwise go to 1." A step that stop B counts as refused now ends the run with stop B's
     reason instead of `claude exited ...`, and it does so also when its `claude` exited 0 with `is_error` true,
     where step 5 today goes to 1. Stop B is checked first, before iteration 53 decision 8's amendment of step 5 (a
     limit breach). What stays: every other step whose `claude` exits non-zero ends the run with
     `claude exited <code> in <the step's prompt>`, a limit breach still goes on as iteration 53 decision 8 says, and
     every other step that exits 0 goes to 1. Iteration 53 decision 8 repeats the rule ("Every other step whose
     `claude` exits non-zero ... still ends the run by step 5 as iteration 52 says"); it holds with the same exception.
   - iteration 52 decision 11, the exit codes: exit 1 "when a step's `claude` exited non-zero" (narrowed by iteration
     53 decision 8 to a step that ends the run by step 5). Exit 1 now also covers a run that stop B ends, also when
     that step's `claude` exited 0. The other exit codes and the other causes of exit 1 stay as they are.
4. **The summary names it.** In an end summary in which at least one step ran (`steps` > 0), directly after the
   `Cost:` line, the driver adds one line when the key sets anything:
   - model and effort: `Session: every step was started with --model <m> --effort <e> (unattended.session).`
   - model only: `Session: every step was started with --model <m> (unattended.session); effort not set.`
   - effort only: `Session: every step was started with --effort <e> (unattended.session); model not set (Claude Code's default).`

   When neither is set, there is no line, and the summary is the one of today. An end summary with no step run (such as
   `Ended: nothing Ready or Approved.`) has no line either, so "every step was started with" always speaks of at least
   one step. A start summary ("Did not start") lists no step, so it never has the line. The run line and the tokens lines of the ledger do not change: the model each
   step ran on is already in its `tokens` lines of source `model` and in `<run>/step-<k>.json` (Facts).
5. **`/nightmill:models` lists the session after the roles.** `lib/models.awk` prints a ninth row, the last one:
   - **role** `session`; **does** `runs the steps of a driver run`.
   - **model** and **from**: the value with `config` when `unattended.session.model` is a non-empty string (shown
     as written, also when the driver would refuse it); otherwise `-` with `-`. As for a role (iteration 16), a value
     of the wrong type counts as not set, and the validator reports the type. There is no schema default to show, so
     `default` never appears in this row. `-` is the cell iteration 16 already gives a role that has no model.
   - **effort**: the rule of the roles' effort cell (iteration 77 decision 6), on `unattended.session.effort`:
     `<value> (config)`, `invalid (config)` or `not set`.
   - **rank**: the model's rank in the effective ranking when it is ranked (an alias, or a full name in an entry
     joined by `=`, such as `opus=claude-opus-5-5`); otherwise `-`.
   - **check**: always `-`. The session reviews no role, and no role reviews it, so no pairing applies to it. An
     unranked session model is not flagged `NOT RANKED`. It is not counted in the `pairings:` line or in `nconfig`,
     so the line on the schema's defaults keeps its condition, which counts the roles' models and the ranking.
   - **Widths.** The column widths are worked out over all nine rows, the session row included, by the same loop as
     the roles' rows (iteration 16: every column but the last padded to its widest cell). With the key absent the row
     is `session`, the does text (30 characters), `-`, `-`, `not set`, `-`, `-`. Each of these cells is at most as
     wide as the widest cell of its column in every existing table (`retrospective` 13, the tester's does text 40,
     `model` 5, `from` 4, the effort `not set` of at least one role in every existing case, `rank` 4), so no
     existing column gets wider: an existing table only gains its last row. A session model longer than the column
     (such as `claude-opus-5-5`) widens the column, as a role's model does; that happens only in the new cases.

   **This amends iteration 16's table rule**: "one table of each agent role's model", with one row per role and a fixed
   "does" line per role (iteration 16 decision 5). The table now has one row that is not a role, always the last. It
   also amends one of iteration 16's cell rules, for this row only: `from` is `config` or `default` for a role, and is
   `config` or `-` for the session. The other cell rules of iteration 16 hold for the row as written: `model` is `-`
   when nothing gives one, a value of the wrong type counts as not set, and the widths are worked out as above. The
   effort cell follows iteration 77 decision 6 unchanged. The
   lint's check that the roles of `models.awk` are the keys of `properties.roles.properties` ("models is wired") still
   compares only the roles: `session` is not a key of `roles`, and the check leaves the row out. The rest of
   iteration 16 stands.

   The `ranking:` and `pairings:` lines and the exit codes do not change. The header comments of `scripts/models.sh`
   and `scripts/lib/models.awk` name the row. `skills/models/SKILL.md` does not change: it prints the table as the
   script prints it, and a `-` check needs none of its two explanations.
6. **A model that cannot be used stops the run with one line.** There are two stops, and in both nothing is started
   on another model.
   - **A. Before anything starts.** A value that breaks decision 2 prints one line on stderr and exits 2. There is no
     summary, no `gh` call and no `claude` call, as with `unattended.maxMinutes`. `<shown>` follows the rule of
     `whole` (Facts):
     - `drive: the session cannot run on <shown> (unattended.session.model): not sonnet, opus, haiku, fable or a full model name starting with claude-. Nothing was started on another model.`
     - `drive: the session cannot run at effort <shown> (unattended.session.effort): not one of low, medium, high, xhigh, max. Nothing was started at another effort.`
   - **B. When Claude Code refuses the model.** This applies only when the model is set. A step counts as refused when
     its `claude` exited non-zero, or its result has `is_error` true, and `<run>/step-<k>.result` or
     `<run>/step-<k>.err` has a line that holds `selected model` (case-insensitive), the text of Facts, and does not
     begin with `Stopped:` (after any leading spaces). A skill's `Stopped: the <role> role cannot run on <model>: ...`
     line can quote the same text about a role's model (Facts); such a line never counts, so a role's refused model
     is not blamed on the session. The driver then writes the step's run line and tokens lines as for every step.
     Before the limit check and the `claude exited` stop, it calls `ended` with the reason
     `the session cannot run on <m> (unattended.session.model): <reason>. Nothing was started on another model`,
     which has no final full stop, like every reason of `ended` (Facts), and the code 1 (decision 3 names the rules of
     iterations 52 and 53 this amends). That prints one line on
     stdout, posts the summary as for every end, and exits 1. The stdout line is exactly

     `drive: ended: the session cannot run on <m> (unattended.session.model): <reason>. Nothing was started on another model`

     and the summary's head ends in exactly

     `Ended: the session cannot run on <m> (unattended.session.model): <reason>. Nothing was started on another model.`

     with the one full stop that `build_summary` adds. `<reason>` is the first counting line, taken from the result
     and else from the error file, with CR removed, at most 200 characters, and a trailing full stop removed. No later
     step starts, and the driver does not retry the step without `--model` or on another model. The maintainer fixes `unattended.session.model`. The stop line has the form of the
     workflow skill's `Stopped: the <role> role cannot run on <model>: ...` (**When the model cannot be used**).

   An effort that Claude Code refuses at run time has no text of its own to recognise. It ends the run with today's
   `claude exited <rc> in <prompt>` line, which is also a stop. When the model is not set, a refused default model
   ends the run as today.
7. **Without the key, a run behaves as today.** When `unattended.session` is absent, is `{}`, or has both values
   absent or `""`, `sess_args` is empty. The argument vector of every `claude -p` is then exactly the ten arguments
   of today: `-p`, the prompt, `--permission-mode`, `manual`, `--output-format`, `json`, `--max-turns`, `<T>`,
   `--max-budget-usd`, `<B>`. The environment is unchanged too, and the summary has no `Session:` line. The ledger,
   the exit codes and every other line are as before.
8. **The example and the docs.**
   - `templates/nightmill.example.json`: `"unattended": { "maxMinutes": 240, "session": { "model": "", "effort": "" } }`,
     the schema defaults. This repository's `.claude/nightmill.json` does not change: choosing the model is the
     maintainer's (Not done).
   - The README `unattended` row adds: `, and the model and effort of the session it starts for every step
     (`session.model`: an alias or a full model name starting with `claude-`; `session.effort`: `low` to `max`;
     default not set: no `--model` or `--effort` is passed and the step runs on Claude Code's default)`.
   - "The driver", step 2, adds after the command: `with `--model <m>` and `--effort <e>` added when
     `unattended.session` sets them`.
   - "The driver", step 4 ("The run ends when ..."), adds after "a step's `claude` fails": `, Claude Code refuses the
     session's model (`unattended.session.model`; the run ends after that step and nothing is started on another
     model)`.
   - "The driver", the exit-code paragraph ("Exit codes: 0 ..."): exit 1 becomes `it could not start, a step's
     `claude` exited non-zero, Claude Code refused the session's model (`unattended.session.model`, also when
     `claude` exited 0 with `is_error` true) or the summary could not be posted`. Stop B can end a run whose `claude`
     exited 0 (decision 6 B), which today's wording does not cover.
   - The `/nightmill:models` row of the table of pieces ("One table of each agent role's model, ...") becomes `One
     table of each agent role's model and, in a last row, the model of the driver's session (`unattended.session`),
     where it comes from ...`, the rest as it is. The sentence "`/nightmill:models` prints the table of every role,
     ..." (section on the reviews) adds before "; it only reads": `, and a last row for the driver's session, which is
     never paired`.
   - The header comment of `drive.sh`: the keys read, the command line and the exit-code list (decision 3).
   - "Agent roles and models" gets one sentence after the pairing paragraph: `The driver's own session is not a role:
     its model and effort are `unattended.session` (see The driver), `/nightmill:models` lists it in its last row, and
     it is never compared with a role.`

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | A configuration key names the session's model and effort, with a description and a default | Decisions 1, 2, 8 |
| 2 | The driver starts every headless step on that model, and the summary names it | Decisions 3, 4 |
| 3 | The models command lists the session beside the roles | Decision 5 |
| 4 | A model that cannot be used stops the run with one line, and nothing is started on another model | Decisions 2, 6, 3 (no `--fallback-model`, no rerun) |
| 5 | Without the key a run behaves as today | Decision 7 |

## Tests

These test behaviour and contracts (iteration 73 decision 1, iteration 98): the driver runs against its fake `claude`,
`models.sh` and the validator run on edited configs, and the lint checks the schema, the example and the README. No
test searches a skill's wording. No new check step is added: 11 cases in `smoke-drive.sh` (one of them,
`session bad value`, with seven configs), 6 in `smoke-models.sh` and 4 in `smoke-validate.sh` join the existing
scripts, as listed below.

**`loop_script`** is the existing helper of `tests/smoke-drive.sh` (the loop of iteration 52: a `/fix all` step for
#11 and `/next` steps for #21 and #22). It holds only the `script` line, so the new cases use
`board board-loop.tsv; loop_script`, as eight existing cases do. The helper does not change.

**The fake `claude`** in `tests/smoke-drive.sh` gets two changes:
- It writes its exact argument vector to `$ARGV_LOG` (exported by `new_case` as `$c/argv.log`), one line per call:
  the count, then each argument, `\037` separated.
- It gets two new actions. When the call has `--model <m>`, the result's `modelUsage` gets an entry `<m>` (numbers
  `1:1:1:1`) before the entries of `model:` actions. The new action `modelerr` prints
  `{"type":"result","subtype":"success","is_error":true,"result":"There's an issue with the selected model (<m>). It may not exist or you may not have access to it. Run /model to pick a different model.",...}`
  and exits 1. `<m>` is the value after `--model`; when the call has no `--model`, `<m>` is empty and the text reads
  `There's an issue with the selected model (). It may not exist ...`. The new action `rolestop` prints a result with `is_error` true whose `result` is the one line
  `Stopped: the tester role cannot run on haiku: There's an issue with the selected model (haiku). It may not exist or you may not have access to it. Nothing was started on another model.`
  and exits 1.

The existing `CLAUDE_LOG` line stays as it is.

- **Criterion 1.**
  - `tests/lint.sh`, section `== roles and models are described`: `properties.unattended.properties.session` has
    `type` `object` and a description. `.model` has `type` `string`, `pattern` `^(sonnet|opus|haiku|fable|claude-.*)?$`,
    `default` `""` and a description. `.effort` has `type` `string`, `pattern` `^(low|medium|high|xhigh|max)?$`,
    `default` `""` and a description. None has `required`. The example has `unattended.session.model` and
    `unattended.session.effort`, both `""`. The README row that starts with `` | `unattended` | `` names
    `session.model` and `session.effort`. The section `== every schema key is described` passes unchanged with the
    two new leaves.
  - `tests/test-drive-docs.sh`: its `entry` cases for `maxMinutes` and `summaryIssue` still pass; they do wherever
    `session` stands (Facts), and decision 1 places it last. The README names `unattended.session`.
  - `tests/smoke-validate.sh`:
    - `session model and effort valid`: `sonnet` / `low`, `claude-opus-5-5` / `max`, and `""` / `""` give exit 0 and
      `0 errors, 0 warnings`.
    - `session model not a model`: `"Sonnet"` gives exit 1 and
      `error: unattended.session.model: must match the pattern ^(sonnet|opus|haiku|fable|claude-.*)?$, got "Sonnet"`.
    - `session effort outside the set`: `"huge"` gives the pattern line of `unattended.session.effort`.
    - `session effort not a string`: `3` gives `error: unattended.session.effort: expected string, got integer`.
- **Criterion 2**, `tests/smoke-drive.sh`:
  - `session model on every step`: the config `"unattended": { "summaryIssue": 9, "maxMinutes": 60, "session": { "model": "sonnet", "effort": "low" } }`
    and `board board-loop.tsv; loop_script` (a `/fix all` step and two `/next` steps). Every line of `$ARGV_LOG` is the ten arguments of
    today followed by `--model`, `sonnet`, `--effort`, `low` (count 14). No line has `--fallback-model`. Each
    `<run>/step-<k>.json` holds `"modelUsage":{"sonnet":`. The ledger has a `tokens` line of source `model` with
    model `sonnet` for each step. The posted summary has
    `Session: every step was started with --model sonnet --effort low (unattended.session).` directly after the
    `Cost:` line. Exit 0.
  - `session model only` and `session effort only`: the config of the case above with `"session": { "model": "opus" }`
    and `"session": { "effort": "high" }` (`summaryIssue` 9 kept), the same board and script. The vectors end with `--model`, `opus` (count 12) and with
    `--effort`, `high` (count 12). The summary lines are the two other forms of decision 4, word for word.
  - `full model name`: `claude-opus-5-5` is passed as given.
  - `no step, no session line`: the config `"unattended": { "summaryIssue": 9, "maxMinutes": 60, "session": { "model": "sonnet", "effort": "low" } }`
    and `board board-nothing.tsv` (nothing Ready or Approved). The run
    ends with `Ended: nothing Ready or Approved.`, `calls` 0, `$ARGV_LOG` empty, and the posted summary has no
    `Session:` line. Exit 0.
- **Criterion 3**, `tests/smoke-models.sh`. `DOES` gets `[session]='runs the steps of a driver run'`. The oracle
  `table` appends the row `session|-|-|-|-` (effort `not set`) when no `session|...` argument is given, and works out
  the widths over it too (decision 5), so the existing oracle calls need no change. The two literal tables, `want1`
  ("no keys") and `want3` ("spec reviewer below", also compared from a subfolder and a second worktree), each gain
  one last line, and no other line of them changes (decision 5, Widths):
  `session        runs the steps of a driver run            -       -        not set  -     -`
  (padded to 13, 40, 6, 7, 7 and 4 characters, two spaces between, no trailing space). The `fixture:` check that the
  oracle equals `want1` stays.
  - Each case below passes its session row to the oracle `table` as the last argument, after the eight role rows, in
    the form `role|model|from|rank|check|effort` the existing cases use, so the oracle pads it with the rest.
  - `session from the config`: `sonnet` / `low` gives the row `session|sonnet|config|2|-|low (config)`.
  - `session full name ranked`: ranking `["haiku","sonnet","opus=claude-opus-5-5","fable"]` and model
    `claude-opus-5-5` give rank `3`.
  - `session not ranked`: `claude-x-1` gives rank `-` and check `-`, with `pairings: ok`.
  - `session does not pair`: session `fable` and every role on `haiku` give `pairings: ok` (no `BELOW`).
  - `session invalid`: model `3` and effort `"huge"` give the row `session|-|-|-|-|huge (config)` (a wrong type
    counts as not set). Exit 0.
  - `session only`: the bare config plus the key still prints the line on the schema's defaults.
- **Criterion 4**, `tests/smoke-drive.sh`:
  - `session bad value` (the `bad_limit` pattern: exit 2, no `gh` call, no comment, `calls` 0):
    - model `"Sonnet"`, `"claude- x"`, `"claude-"` and `3` each print the model line of decision 6 A with `<shown>`
      `"Sonnet"`, `"claude- x"`, `"claude-"` and `3`.
    - effort `"huge"` and `null` print the effort line with `"huge"` and `null`.
    - `"session": "sonnet"` prints `drive: unattended.session must be an object, got "sonnet"`.
  - `session model refused`: the config `"unattended": { "summaryIssue": 9, "maxMinutes": 60, "session": { "model": "sonnet" } }`
    (`summaryIssue` so that the summary is posted to `$COMMENT`), `board board-loop.tsv` (the Ready bug #11 and the
    Approved stories #21 and #22), and `script "modelerr" "status:21:Done pr:121:MERGED:21"`. The first step is
    `/nightmill:fix all`. The result:
    - exit 1, and `calls` 1 (no `/next` step is started);
    - stdout has the line `drive: ended: the session cannot run on sonnet (unattended.session.model): There's an issue with the selected model (sonnet). It may not exist or you may not have access to it. Run /model to pick a different model. Nothing was started on another model`, with no final full stop;
    - the posted summary's head ends in `Ended: the session cannot run on sonnet (unattended.session.model): There's an issue with the selected model (sonnet). It may not exist or you may not have access to it. Run /model to pick a different model. Nothing was started on another model.`, with one full stop and no `..`;
    - the ledger has the step's run line and tokens lines;
    - no `$ARGV_LOG` line lacks `--model` or has `--fallback-model`.
  - `refused only with the key`: the default `new_case` (its config has `summaryIssue` 9 and no `session`),
    `board board-loop.tsv` and the same script. The step's call has no `--model`, so the fake's result reads
    `There's an issue with the selected model (). It may not exist or you may not have access to it. Run /model to pick a different model.`
    The run ends with today's `drive: ended: claude exited 1 in /nightmill:fix all`, the posted summary has
    `claude exited 1 in /nightmill:fix all`, and neither has `the session cannot run on`. Exit 1, `calls` 1.
  - `a role's refusal is not the session's`: the config and the board of `session model refused`, and
    `script "rolestop"`. The run ends with
    today's `drive: ended: claude exited 1 in /nightmill:fix all`, and neither stdout nor the summary has
    `the session cannot run on`. Exit 1.
- **Criterion 5**, `tests/smoke-drive.sh`:
  - `no session key`: the default `new_case` with `board board-loop.tsv; loop_script`. Every `$ARGV_LOG` line has count 10 and the
    arguments of today exactly; for the first `/next` step that is `-p`, `/nightmill:next 21`, `--permission-mode`,
    `manual`, `--output-format`, `json`, `--max-turns`, `200`, `--max-budget-usd`, `25.00`. The summary has no
    `Session:` line.
  - `empty session key`: `"unattended": { "summaryIssue": 9, "maxMinutes": 60, "session": { "model": "", "effort": "" } }`
    and the same with `"session": {}`, with `board board-loop.tsv; loop_script`, give the same vectors and no
    `Session:` line.
  - Every existing case of `smoke-drive.sh` and `smoke-models.sh` stays green. In the latter the only change to an
    expected output is the new last row: appended by the oracle, and written into `want1` and `want3`.

**The real refusal run, before the merge.** Criterion 4 rests on what Claude Code does with a model it cannot use,
which was assumed, not run (Facts). So, before the pull request is merged, the implementer (the `/next` session) must
run once, outside the fake and with network access:
`claude -p "Say ok." --model claude-none-1 --output-format json --max-turns 1; echo "exit $?"`. The pull request's
"How verified" gives the command, the exit code, `is_error`, the keys of the result's `modelUsage` (or that it has
none), and the line of the output that holds `selected model` (or says that there is none). The maintainer checks that
entry before merging by hand; a pull request without it is not merged. What follows from the result:
- **The run could not be made** (the `/next` session has no network, or a nested `claude -p` is refused, for example
  under the driver's `--permission-mode manual`): the implementer says so under "How verified", with the error, and
  leaves the rest of the entry open. The maintainer then runs the same command in a terminal before merging, adds the
  same facts to the pull request, and applies the outcome below that the result gives. If that outcome asks for a
  change, it is made on the branch before the merge.
- **Exit non-zero or `is_error` true, and a line with `selected model`**: decision 6 B holds as written.
- **Exit non-zero or `is_error` true, but the text differs**: the implementer changes the recognised text of decision
  6 B to the real one, and with it every place that quotes the assumed text: the refusal text in Facts ("What `claude`
  says about a model it cannot use"), the fake's `modelerr` and `rolestop` texts, and the expected stdout line and
  summary head of `session model refused` (Criterion 4). The implementer says so in the pull request. The rule of
  decision 6 B, the form of the stop line and the list of cases do not change.
- **Exit 0 and `is_error` not true**: stop B cannot tell the refusal, and the run would go on. If `modelUsage` names a
  model other than `claude-none-1`, Claude Code switched model by itself, and the run would go on on another model;
  if not, it would go on on the configured model. Either way criterion 4 is not met. The implementer does not widen
  the rule in the pull request: it is not merged, and the spec goes back to the maintainer, who decides between an
  amended spec and a follow-up story.

**The maintainer's verification after the merge** (the issue's Verification, not the manual check of
`manualCheckPaths`):
1. In a project with an Approved story, set `unattended.session` to `{ "model": "sonnet", "effort": "low" }` on the
   base branch and run `bash "<plugin>/scripts/drive.sh"`.
2. Read `<run>/step-1.json`: its `modelUsage` has the full name of `sonnet`, beside the roles' models. The summary has
   the `Session:` line.
3. Set the model to a name that does not exist, such as `claude-none-1`, and run again. The run ends after one step
   with the line of decision 6 B, as the real refusal run before the merge showed for one bare `claude -p`.
4. Compare the tokens and the fix rounds before and after with
   `bash scripts/history.sh --compare <before>..<after> <after>..<now>` (iteration 107). This is the issue's Agent
   note, and it measures, it does not gate the merge.

## Files touched

- `scripts/drive.sh`: reading and checking `unattended.session` (decisions 2 and 6 A), `sess_args` in `run_step`
  (decision 3), the refused-model stop (decision 6 B), the `Session:` line in `build_summary` (decision 4), and the
  header comment: the keys read, the command line and the exit-code list (decisions 3 and 8). Implementer.
- `scripts/lib/models.awk`: the `session` row (decision 5). `scripts/models.sh`: the header comment. Implementer.
- `schema/nightmill.schema.json`: `unattended.session` and its two leaves, and the `unattended` description
  (decision 1). Implementer.
- `templates/nightmill.example.json`: the `session` object with both values `""` (decision 8). Implementer.
- `README.md`: the `unattended` row, steps 2 and 4 and the exit-code paragraph of "The driver", the
  `/nightmill:models` row of the table of pieces and the `/nightmill:models` sentence of the reviews section, and the
  sentence in "Agent roles and models" (decision 8). Implementer.
- `tests/smoke-drive.sh`: the fake `claude`'s `$ARGV_LOG`, the `--model` entry, `modelerr` and `rolestop`, and the cases of
  Tests. Tester.
- `tests/smoke-models.sh`, `tests/smoke-validate.sh`, `tests/lint.sh`, `tests/test-drive-docs.sh`: the cases and
  checks of Tests. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 108 (#535): a new optional key `unattended.session` (`model`: an alias or a full model name starting with claude-; `effort`: low, medium, high, xhigh or max; default not set) sets the model and effort of the headless session the driver starts for every step: drive.sh passes them as `claude -p --model <m> --effort <e>`, the summary names them, `/nightmill:models` lists the session in a last row (never paired with a role), a value that is not a model or an effort stops the driver before anything starts, and a model Claude Code refuses ends the run after that step with one line; nothing is ever started on another model. Without the key every `claude -p` is started exactly as before.
  ```

## Risks

- **Claude Code's refusal text changes, or a refusal exits 0.** The real refusal run before the merge (Tests) settles
  what this version does, and its result decides whether the pull request merges. A later Claude Code may change it:
  stop B then does not fire. The run still ends on `claude exited <rc>` when the exit is non-zero, so it never moves on
  to another model. With exit 0 and no `is_error`, the run goes on, on the configured model; that is a bug then.
- **A weaker session misreads a skill.** The session still follows `/next` and `/fix` step by step. The judgment is
  in the roles, which keep their models, but a cheap session may slip on a long skill. Nothing is set by default, and
  the comparison of verification step 4 shows the effect before the maintainer keeps a choice.
- **bash 3.2 and an empty array.** `"${a[@]}"` with an empty array fails under `set -u` before bash 4.4. Decision 3
  uses the form that does not. The macOS and Windows jobs run by hand before the merge (Story trigger).
- **An effort the model does not support.** Claude Code may cap it or refuse it. A refusal ends the run with
  `claude exited`, and a cap is Claude Code's choice. The driver passes only the configured value.
- **Amended rules read alone.** Iteration 52 decision 2 and iteration 53 decision 8 still say "exactly" and "nothing
  else" about the step line. A reader of those specs alone misses the two flags. Iteration 52 decision 3 step 5 and
  decision 11 (and iteration 53 decision 8, which repeats step 5) still say that a non-zero exit ends the run with
  `claude exited ...` and that exit 1 comes from a non-zero exit; a reader of those alone misses stop B, also after
  an exit 0 with `is_error` true. Decision 3 names all four amendments, and the README (steps 2 and 4 and the
  exit-code paragraph) and the header comment of `drive.sh` show the flags and stop B.

## Size estimate

M: about 45 changed lines in `drive.sh`, 25 in `models.awk` and `models.sh`, 8 in the schema, 1 in the example, 7 in
the README, 1 in the changelog, 110 in `smoke-drive.sh`, 40 in `smoke-models.sh` (`DOES`, the
oracle's appended row, one line in each of `want1` and `want3`, and the 6 new cases; no existing line is rewritten,
decision 5), 15 in `smoke-validate.sh`, 15 in `lint.sh` and 3 in `test-drive-docs.sh`. About 270 lines in one pull
request.

## Not done

- No model or effort is chosen for this repository or as a default. The key is not set in `.claude/nightmill.json`.
- The model of an interactive session, and of a headless run that a person starts by hand, does not change
  (out of scope).
- No role's default model or effort changes (out of scope), and no pairing rule changes.
- No `--fallback-model`, and no retry of a refused step on another model.
- The driver does not check from `modelUsage` which model the session itself ran on: the result does not tell the
  session's model apart from the roles' models (Facts).
- No Bedrock or Vertex model id, and no `[1m]` suffix, in `unattended.session.model`. Widening the accepted values
  is a change to a config key, so it is a story.
- No change to `scripts/validate-config.sh`, `scripts/lib/validate.awk`, `scripts/gate.sh`, `scripts/history.sh`,
  the ledger's lines, any skill, agent or hook, or any PowerShell file.

## Left

- **The refusal text and exit code are assumed** (Facts): the sandbox of this spec writer had no network, so no real
  `claude -p --model <unknown>` was run. The implementer must run it once before the merge (or, when it cannot, the maintainer
  does), the pull request reports it under "How verified", and the maintainer checks it before merging (Tests, "The real refusal run"). If the run
  exits 0 without `is_error`, the pull request is not merged and the spec comes back to the maintainer.
- **Where the key sits** is a choice the issue does not settle (decision 1: `unattended.session`, not
  `roles.session`). The maintainer confirms it at approval, because a key cannot be renamed later without a story.
