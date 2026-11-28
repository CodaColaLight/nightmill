# Iteration 77: each agent role has an optional reasoning effort next to its model

Status: delivered in iteration 77 (PR #419)

Story #187, epic #47 (unattended runs). A new optional key `roles.<role>.effort` holds the reasoning effort of each of
the seven roles, one of the values the Agent tool takes (decision 2). The schema checks it, so the validator rejects
any other value with a line that names the role, with no change to the validator's code (decision 1). When the key is
set, `/spec`, `/next` and `/fix` pass it as the `effort` of every Agent call that launches the role. When it is not
set, the call has no `effort`, as today (decision 4). `/nightmill:models` shows it in a new column beside the model
(decision 6). The reviewer pairing still compares models only, and the docs say so (decision 7). Changes
`schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`, `skills/workflow/SKILL.md`,
`skills/spec/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`, `skills/models/SKILL.md`, `scripts/models.sh`
(header comment only), `scripts/lib/models.awk`, `tests/lint.sh`, `tests/smoke-validate.sh`, `tests/smoke-models.sh`
and `CHANGELOG.md`.

**Never auto-merged.** A new config key is a story trigger, so `/next` opens the pull request without `--auto`, and
the maintainer merges it by hand with `gh pr merge <n> --auto --squash`.

## Story trigger and manual check

**A story trigger: "a new, renamed or removed config key".** `roles.<role>.effort` is new, under each of the seven
roles. No status changes, and neither does who sets one. No decision record changes. The slot marker format does not
change: `slot-N.json` and `ledger.tsv` are not touched.

**Compatible** holds. A config without the key behaves exactly as today (criterion 2). Today a role object has no
`additionalProperties`, so the previous version reads a config that has the key, its skills ignore the key, and its
validator only warns `warning: roles.<role>.effort: unknown key` (`tests/smoke-validate.sh` has this as a case today;
it is an error only with `--strict`). **Config-driven** holds: the levels live in the config, and no skill or script
holds a project value. **Generic** holds.

**The manual check applies.** `skills/workflow`, `skills/spec`, `skills/next`, `skills/fix` and `skills/models`
change (path `skills`). `agents/` and `hooks/` do not change. The steps are under Tests.

**Shells: bash only.** Criterion 7 asks for the change "the same in PowerShell and in bash ... with a smoke step in
both", and the issue ticks the invariant **Both shells**. Since decision record 0004 (accepted 2026-11-22) and
iterations 65 and 68, the invariant is **Bash only**: `scripts/` holds no `.ps1` file, `tests/test-no-powershell.sh`
allows only `tests/check.ps1` and the two tools, and no PowerShell file is added. This spec reads criterion 7 as: every
script that reads roles is bash and runs the same in bash on Linux and macOS and in Git Bash on Windows (CI runs both),
and its smoke steps are in `tests/smoke-*.sh`. The scripts that read `roles` are `scripts/models.sh` (with
`lib/models.awk`) and `scripts/validate-config.sh` (with `lib/validate.awk`). `scripts/gate.sh` names the roles for
`limits.turnsPerRole` but does not read `roles`. The smoke steps are in `tests/smoke-models.sh` and
`tests/smoke-validate.sh`. This reading is under Left, for the maintainer to confirm at approval.

## Facts this rests on

Read on `spec/77-role-effort` at 3699dad (equal to `main`) on 2026-11-28, with Claude Code 2.1.332, on Linux.

- **The Agent tool's `effort`.** The Agent tool definition this spec writer was given (Claude Code 2.1.332) has an
  optional parameter `effort` with the enum `low`, `medium`, `high`, `xhigh`, `max`. Its description reads: "Set this
  ONLY when the user, or instructions such as CLAUDE.md or a skill, explicitly ask that this agent or delegated work run
  at a specific effort level, never on your own judgment; otherwise omit it and the agent runs at its usual effort.
  Ignored for subagent_type: "fork"". A configured key that a skill reads and passes counts as that explicit request.
  Nothing in the repository states these values. They come from the tool's definition only.
- **An agent file's effort.** The same Agent tool description says that "Each agent type's model, reasoning effort,
  and tools come from its definition (`.claude/agents/*.md` frontmatter or SDK `agents`)". Outside this repository, 20
  agent files of other plugins in `~/.claude/plugins/marketplaces/` have a frontmatter line `effort: <level>` (`low` 4,
  `medium` 5, `high` 1, `xhigh` 10). So an agent file can carry an effort. What was read does not say which wins when
  both the file and the Agent call give an effort. For `model`, the tool says the call "Takes precedence over the agent
  definition's model frontmatter". For `effort`, it says no such thing. No `agents/*.md` of nightmill has an `effort:`
  line, and no file in the repository uses the word `effort` as a setting.
- **The schema today.** Each `properties.roles.properties.<role>` has only `properties.model` (`type` string,
  `pattern` `^(sonnet|opus|haiku|fable)?$`, a `default`, a description) and no `additionalProperties`. The
  validator's `pattern` finding reads `error: <path>: must match the pattern <p>, got <value>`. Its type finding reads
  `error: <path>: expected <type>, got <kind>`. `<path>` is `roles.<role>.effort`, so both name the role.
  `vpairs()` in `scripts/lib/validate.awk` reads only `roles.<role>.model` and `models.ranking`.
- **The table of `/nightmill:models`** (iteration 16) has the columns `role`, `does`, `model`, `from`, `rank` and
  `check`. Every column but the last is padded to its widest cell, with two spaces between columns. `lib/models.awk`
  reads `roles.<role>.model` only.
- **The launches.** At 3699dad, the Agent calls of roles pass `model` in these places. `/spec`: the writer (step 3 of
  "The spec writer", line 188), its fix rounds (line 354), its check fix rounds (line 395), and the reviewer (step 2 of
  the review, line 298). `/next`: the tester (line 351), its dispute (lines 590 and 722), the implementer (line 417),
  its check fix rounds (line 204), and the code reviewer (line 676). `/fix`: the tester (line 234), its dispute (lines
  594 and 729), the fixer (line 313), the fast lane's agent (line 452), the check fix rounds (line 155), and the code
  reviewer (line 682). The `workflow` skill states the model rule in **Agent roles and models** ("Which model", line
  181), in **Findings and fix rounds** ("a new agent of the same role and model", lines 223 and 356), and in its
  agent guidance (line 408). The `worker` is launched under the rule of **Agent roles and models**, by no numbered step
  of a skill.
- **Tests that pin the example's role lines.** `tests/smoke-models.sh` and `tests/smoke-validate.sh` edit the
  example with exact strings such as `"specReviewer": { "model": "opus" }`, and fail when the string is missing.
  `tests/lint.sh` line 232 does the same with `sed`. Iteration 10 (its validator table) and `tests/smoke-validate.sh`
  line 132 use `"effort": "high"` as the example of an unknown key in a role.
- **Times.** `bash tests/smoke-validate.sh` took 38 s here (57 cases), and `bash tests/smoke-models.sh` took 0.8 s.
  This repository's budget is `checkBudgetSeconds` 300 and `stepBudgetSeconds` 120 (iteration 74).

## Decisions

1. **The key.** In each of the seven `properties.roles.properties.<role>.properties`, directly after `model`:

   ```json
   "effort": { "type": "string", "pattern": "^(low|medium|high|xhigh|max)?$", "default": "", "description": "The reasoning effort the role is launched at: low, medium, high, xhigh or max, the values the Agent tool takes. Empty or absent: not set, so no effort is passed and the role runs at its usual effort. Not compared between a reviewer and the role it reviews." }
   ```

   The description of `properties.roles` gets this sentence after its first one: `A role may also set its reasoning
   effort (effort); a role without one runs at its usual effort.` Its last sentence (the pairing) gets
   `Effort is not compared.` at its end. The default is `""`, which means not set, so the key has a default (the config
   contract) and works like an empty `model`. The pattern uses only the characters the lint allows in a pattern.
   `scripts/validate-config.sh` and `scripts/lib/validate.awk` do not change. The schema alone makes the validator
   reject a value outside the five, case-sensitive (`"High"` is rejected), with
   `error: roles.<role>.effort: must match the pattern ^(low|medium|high|xhigh|max)?$, got "<value>"`, and a value
   that is not a string with `error: roles.<role>.effort: expected string, got <kind>`. Each is exit 1.
2. **The values** are the enum of the Agent tool's `effort` (Facts): `low`, `medium`, `high`, `xhigh`, `max`. If the
   tool's set changes, the pattern changes in a story, because changing what a config key accepts is a contract change.
3. **Agent files carry no effort.** No `agents/*.md` gets an `effort:` frontmatter line. The lint fails on one
   (a frontmatter field that Claude Code reads is a contract, iteration 73, decision 1 b). So the config key is the
   only source of a role's effort, and the question of whether an agent file or the Agent call wins does not arise for
   nightmill's agents. Whether a call's `effort` overrides a file's `effort:` was not confirmed (Facts). It is under
   Left, for a story that would ever add one.
4. **Which effort.** **Agent roles and models** in `skills/workflow/SKILL.md` gets a paragraph after "Which model",
   exactly:

   > **Which effort.** The effort of a role R is `roles.R.effort` of the configuration when it is present and not the
   > empty string; otherwise the role has no effort set. When it is set, pass it explicitly as the `effort` of the
   > Agent call on every launch of the role, beside its `model`, in every skill and in every round. When it is not set,
   > the Agent call has no `effort`. A skill never passes the session's effort, the effort of another role, or an effort
   > the configuration does not set, and it never changes the effort between the launches of one role. When the value
   > is not one of `low`, `medium`, `high`, `xhigh`, `max`, or the launch is refused because of it, stop. Print
   > `Stopped: the <role> role cannot run at effort <effort>: <the reason>. Nothing was started at another effort.`
   > and handle it as a model that cannot be used: nothing further changes, and the line says what already did. The
   > maintainer fixes `roles.<role>.effort`. Effort is not compared between a reviewer and the role it reviews.

   "The configuration" is the base configuration the skill already reads for the model (**The configuration** in the
   `workflow` skill). The `worker` follows the same rule. The two sentences on fresh agents in **Findings and fix
   rounds** (lines 223 and 356) read "of the same role, model and effort", and the agent guidance (line 408) reads
   "the model and the effort that **Agent roles and models** gives it".
5. **The launches.** Each launch step of Facts adds, after the part on the `model`: `and the effort that **Which
   effort** in the `workflow` skill gives the role, passed explicitly only when it is set`. Where a step names the
   model only by reference ("on its model", "with the `model` of the role `tester` passed explicitly", "on
   `roles.fixer.model`, passed explicitly"), it adds "and its effort" in the same way. Where a launch step has a
   "cannot be used" stop for the model, it also names the effort stop of decision 4, with the same status and
   clean-up text that the step gives for the model. The pull request lines that name a model
   (`Written by the <role> role on <model>.` and the like) do not change.
6. **The table of `/nightmill:models`.** A new column `effort` between `from` and `rank`:
   `role  does  model  from  effort  rank  check`. A cell is `<value> (config)` when `roles.<role>.effort` is a
   non-empty string (shown as written, also when the validator would reject it), `invalid (config)` when the key is
   present and not a string, and `not set` when the key is absent or `""`. The column follows the padding rule of
   iteration 16. The `check` column, the `ranking:` and `pairings:` lines, the last line on the defaults of the schema
   (its condition counts models and the ranking only, as today) and the exit codes do not change. The header comments
   of `scripts/models.sh` and `scripts/lib/models.awk` name the column. The `models` skill's description and first
   sentence read "which model and effort every agent role runs on". Its steps do not change.
7. **The pairing does not change.** `vpairs()` and the `check` column compare models only. A note goes into the
   README (decision 9), the schema (decision 1) and the `workflow` skill (decision 4): effort is not compared.
8. **The example.** Each of the seven roles in `templates/nightmill.example.json` becomes
   `{ "model": "<its model>", "effort": "" }`, the schema default. This repository's `.claude/nightmill.json` does not
   change: choosing levels is out of scope. The test fixtures that edit the example's role strings change to the
   new strings (Tests).
9. **The README.** In the `roles` row of the configuration table, after the closing parenthesis of the model part:
   `and, optionally, its reasoning effort (`roles.<role>.effort`: `low`, `medium`, `high`, `xhigh` or `max`, the values
   the Agent tool takes; default not set: no effort is passed and the role runs at its usual effort)`. In
   "Agent roles and models", the role table gets a last column `Default effort` with `not set` in every row. The
   pairing paragraph gets: `A role's `effort` is passed to the Agent call when it is set and left out when it is not;
   the pairing compares models only, and effort is not compared.` The sentence on `/nightmill:models` names the effort.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Each role accepts an optional effort level next to its model; the allowed values are those the Agent tool accepts, and the validator rejects any other value with a message naming the role | Decisions 1, 2; Facts (the tool's enum) |
| 2 | A role without an effort level behaves exactly as before: nothing is passed and the role runs at its usual effort | Decisions 3, 4, 6 (`not set`), 8 |
| 3 | Every skill that launches a role passes its configured effort, explicitly, on each launch, and only when one is set; a launch never inherits the effort of the session by accident | Decisions 4, 5 |
| 4 | `/nightmill:models` shows the effort of every role beside its model and says whether it comes from the config or is not set | Decision 6 |
| 5 | The README configuration table, the example config and the schema describe the new key, with a description and a default (not set) | Decisions 1, 8, 9 |
| 6 | The reviewer rule is unchanged: the pairing check compares models only, and a note in the docs says effort is not compared | Decisions 1, 4, 7, 9 |
| 7 | The change is the same in PowerShell and in bash for every script that reads roles, with a smoke step in both | Story trigger and manual check (bash only); Tests |

## Tests

Behaviour and contracts only (iteration 73, decision 1). The tests run the validator and `models.sh` on edited
copies of the example, and the lint checks the key, its schema values, the example, the README row and the
frontmatter. No test searches the wording of a skill. **No new check step** is added. `smoke-validate.sh` gains about
12 cases (about 8 s at the measured 0.67 s per case, so about 46 s, under the step budget of 120 s), and
`smoke-models.sh` gains 5 cases (well under 1 s more). The pull request says that no check step was added.

**Fixtures.** In `tests/smoke-models.sh`, `tests/smoke-validate.sh` and `tests/lint.sh` line 232, every string that
edits a role of the example changes from `"<role>": { "model": "<m>" }` to `"<role>": { "model": "<m>", "effort": "" }`.
The replacements keep their meaning. The expected outputs of the existing cases stay the same, apart from the new
column in `smoke-models.sh`.

- Criterion 1, `tests/smoke-validate.sh`:
  - `effort <v> in a role`: for each of `low`, `medium`, `high`, `xhigh`, `max`, the tester's effort set to it:
    exit 0, `0 errors, 0 warnings`. `an empty effort is not set`: `""` gives the same result.
  - `effort outside the set`: `"huge"` on `implementer`: exit 1,
    `error: roles.implementer.effort: must match the pattern ^(low|medium|high|xhigh|max)?$, got "huge"`. `"High"` on
    `codeReviewer`: the same line for `roles.codeReviewer.effort` with `"High"`. `"high "` (with a trailing space)
    is rejected too.
  - `effort not a string`: `3` on `worker`: exit 1, `error: roles.worker.effort: expected string, got integer`.
  - `unknown key in a role` (today's case at line 132) keeps its rule with another key:
    `"implementer": { "model": "opus", "effort": "", "thinking": "high" }` gives exit 0 and
    `warning: roles.implementer.thinking: unknown key`.
- Criterion 1 and 5, `tests/lint.sh`, section `== roles and models are described`, for each role:
  `properties.roles.properties.<role>.properties.effort` has `type` `string`, `pattern`
  `^(low|medium|high|xhigh|max)?$`, `default` `""` and a non-empty description, and no `required`. The example has
  `roles.<role>.effort` equal to `""`. `README.md` has `roles.<role>.effort` in the row that starts with `| `roles` |`.
  `skills/workflow/SKILL.md` names `roles.<role>.effort` or `roles.R.effort` (a key path, kind a), in section
  `== agent roles are defined in the workflow skill`. The `== config validates` section still runs `--strict` on the
  example and this repository's config.
- Criterion 2, `tests/smoke-models.sh`: the existing cases (the example, the bare config, the empty model) show
  `not set` in every effort cell, and every other cell and line is as before. In `tests/smoke-validate.sh`, the
  existing cases stay green with the effort in the example. `tests/lint.sh`: no `agents/*.md` has a frontmatter line
  that starts with `effort:` (decision 3). Whether a launch without an `effort` really carries none is a skill read,
  `not tested`, and covered by the manual check.
- Criterion 3: `not tested` (only the skills' Agent calls show it). Covered by the manual check, steps 2 to 5.
- Criterion 4, `tests/smoke-models.sh`, the `table` oracle gets the `effort` column:
  - `effort from the config`: specWriter `high` and tester `low`: their cells are `high (config)` and `low (config)`,
    and every other cell is `not set`.
  - `effort not valid`: `"huge"` on fixer shows `huge (config)`, and `3` on worker shows `invalid (config)`. Exit 0.
  - `effort only`: the bare config plus `"roles": { "tester": { "effort": "max" } }`: tester shows
    `sonnet  default  max (config)`, and the defaults line is still printed.
- Criterion 6, `tests/smoke-validate.sh`: `effort is not compared`: specWriter `max` and specReviewer `low`, both on
  `opus`, give exit 0 and `0 errors, 0 warnings`. codeReviewer on `haiku` with `max` gives exit 1 and the existing
  `ranks below` line, word for word. `tests/smoke-models.sh`: the same two configs give `ok` and `BELOW implementer,
  fixer` in the `check` column, and `pairings:` as without the effort. The docs note is prose (the manual check
  reads it).
- Criterion 7: the cases above are in `tests/smoke-models.sh` and `tests/smoke-validate.sh`, which CI runs in bash on
  Ubuntu and in Git Bash on Windows. `tests/test-no-powershell.sh` stays green (no `.ps1` added).

**The manual check.** In a scratch project with a board, start `claude --plugin-dir <a separate checkout of the
feature branch>` (never `--plugin-dir .` here). The project's base config sets `roles.specWriter.effort` `"high"`,
`roles.tester.effort` `"low"` and `roles.fixer.effort` `"medium"`, and no effort for the other roles. Read each launch
in the session transcript (the Agent `tool_use` input in the session's `.jsonl` under `~/.claude/projects/`).

1. `/nightmill:models`: the effort column shows `high (config)`, `low (config)` and `medium (config)` for those three
   roles, and `not set` for the others.
2. `/spec` on a Ready story: the writer's Agent call has `"effort": "high"`, and the specReviewer's has no `effort`.
   A fix round's writer has `"effort": "high"` again.
3. `/next` on an Approved story: the tester's call has `"effort": "low"`, and the implementer's and the code
   reviewer's have none.
4. `/fix` on a bug: the tester's call has `"effort": "low"`, and the fixer's has `"effort": "medium"`. In the fast
   lane, the one agent has `"effort": "medium"`.
5. With `roles.specWriter.effort` `"huge"` on the base branch (committed past the validator), `/spec` stops with
   `Stopped: the specWriter role cannot run at effort huge: ...` and starts no writer.
6. Remove the three keys: every launch of steps 2 to 4 has no `effort`, and the runs go as before this iteration.
7. Read the README rows and the `workflow` paragraph: they say effort is not compared.

## Files touched

- `schema/nightmill.schema.json`: the `effort` key under each of the seven roles, and the `roles` description
  (decision 1). Implementer.
- `templates/nightmill.example.json`: `"effort": ""` in each role (decision 8). Implementer.
- `README.md`: the `roles` row, the role table's column and the pairing paragraph (decision 9). Implementer.
- `skills/workflow/SKILL.md`: the "Which effort" paragraph and the three lines of decision 4. Implementer.
- `skills/spec/SKILL.md`, `skills/next/SKILL.md`, `skills/fix/SKILL.md`: the launches of decision 5. Implementer.
- `skills/models/SKILL.md`: the description and the first sentence (decision 6). Implementer.
- `scripts/lib/models.awk`: the `effort` column; `scripts/models.sh`: the header comment (decision 6). Implementer.
- `tests/lint.sh`: the checks of Tests and the `sed` pattern at line 232. Tester.
- `tests/smoke-validate.sh`, `tests/smoke-models.sh`: the fixture strings and the cases of Tests. Tester.
- `CHANGELOG.md`, under `Unreleased`, added by the `/next` session, exactly:

  ```
  - Iteration 77 (#187): each agent role may set a reasoning effort next to its model (`roles.<role>.effort`: low, medium, high, xhigh or max; default not set): `/spec`, `/next` and `/fix` pass it explicitly on every launch of the role and pass none when it is not set, the validator rejects any other value, `/nightmill:models` shows it beside the model, and the reviewer pairing still compares models only.
  ```

## Risks

- **The tool's set changes.** A new or dropped level in the Agent tool makes the pattern wrong. The effort stop of
  decision 4 reports a refused level, the run never falls back to another one, and the pattern is fixed in a story.
- **A level a model does not support.** If a model refuses a level, the launch is refused and the run stops (decision
  4). The maintainer then changes the effort or the model. Nothing runs at a different effort unnoticed.
- **The fixtures.** Changing the example's role lines breaks every test that edits them until their strings follow.
  The `edit` helper fails loudly on a missing string, so no case passes by not editing.
- **Cost.** A high level on a role that runs often costs more usage. Nothing is set by default, and the maintainer
  chooses.

## Size estimate

M: about 10 changed lines in the schema, 7 in the example, 6 in the README, 12 in the `workflow` skill, 18 across
`/spec`, `/next` and `/fix`, 2 in the `models` skill, 20 in `lib/models.awk` and `models.sh`, 16 in the lint, 25 in
`smoke-validate.sh` and 40 in `smoke-models.sh` (the oracle and 18 expected rows), and 1 in the changelog: about 157
lines.

## Not done

- No default level for any role, and no recommended levels in the README. This repository's config sets none.
- No comparison of effort between a producer and its reviewer.
- No change to the effort of the main session, and no per-story or per-issue override.
- No `effort:` line in any agent file (decision 3).
- The pull request lines that name a role's model do not name its effort.
- No change to `scripts/validate-config.sh`, `scripts/lib/validate.awk`, `scripts/gate.sh`, `scripts/drive.sh` or
  the hooks. No PowerShell file.

## Left

- **Criterion 7 is read as bash only.** The issue asks for PowerShell and bash and ticks **Both shells**. Decision
  record 0004 and iterations 65 and 68 replaced that invariant with **Bash only** and removed every PowerShell script,
  so this spec adds no PowerShell and puts the smoke steps in `tests/smoke-models.sh` and `tests/smoke-validate.sh`,
  which run in bash and in Git Bash. The maintainer confirms this reading at approval. The issue's invariant box is
  older than the decision.
- **Which wins, an agent file's `effort:` or the call's `effort`.** It could not be confirmed from the repository or
  from the tool's description (Facts). This spec avoids the question by keeping agent files free of `effort:`
  (decision 3). A story that adds one needs the precedence checked first.
- **"Never inherits the effort of the session by accident".** nightmill passes no `effort` when none is set, and never
  passes the session's. What effort Claude Code gives a subagent launched without one ("its usual effort", in the
  tool's words) is the platform's behaviour, not nightmill's. Whether it equals the session's effort was not checked.
  If the maintainer reads criterion 3 as requiring a set effort on every launch, that conflicts with criterion 2 and
  needs the issue changed.
- **Recommended levels.** The issue's out-of-scope note says recommended levels belong in the README, but no
  criterion asks for them, and the issue's context (higher for the spec writer and the reviewers, lower for the
  tester, the implementer and the worker) names no levels. This spec adds none. A follow-up can add them.
