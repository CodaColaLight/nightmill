# Iteration 93: every schema key has a description and every optional key a default, and the lint enforces it

Status: delivered in iteration 93 (PR #459)

Story #158 of epic #107 (hardening from the code review of 0.2.0, finding MD-T7). The schema says it describes every
key, but 37 of its properties have no `description` and 14 optional leaf properties have neither a `default` nor a
default stated in their description. This iteration fills in all of them, with the exact texts and values given under
**Descriptions and defaults to add**. Each default is what the scripts and skills do when the key is absent. A new lint
section, `== every schema key is described`, walks the schema with the project's JSON helper. It fails on a property
without a description, and on an optional leaf with neither a `default` nor a `Default: ` sentence. It also checks that
the README configuration table names every top-level key of the schema, and names no key the schema does not have.
`bash tests/lint.sh --schema` runs that section alone, and a new test, `tests/test-schema-described.sh`, runs it on
small throwaway schemas. No key is added, renamed or removed. No type, `required` list or bound changes. No script
changes. Files that change: `schema/nightmill.schema.json`, `tests/lint.sh`, the new `tests/test-schema-described.sh`,
`tests/check.sh` and `CHANGELOG.md`.

## Story trigger and manual check

- **Not a story trigger.** The three triggers of `escalation.storyTriggers`:
  - *A change to the status flow or who sets a status*: no. The eight entries of `board.statuses` get descriptions.
    Their keys, their defaults, the order and who sets each status stay as they are. No decision record is needed.
  - *A new, renamed or removed config key*: no. `description` and `default` are annotations on keys that already exist.
    `scripts/validate-config.*` checks neither of them, so every config that validated before still validates, and
    every config that failed before still fails. Three scripts read a `default` from the schema:
    `scripts/template-board.*` (the `board` names), and `scripts/models.*` and `scripts/lib/validate.awk`
    (`roles.<role>.model`, `models.ranking`). None of those defaults changes. **Compatible** holds: the previous
    version reads the same keys the same way.
  - *A change to the slot marker format*: no. No script changes.
- **Manual check: does not apply.** Nothing under `skills`, `agents` or `hooks` (`verification.manualCheckPaths`)
  changes. No skill text has to change, because each new default equals what the skills already do when the key is
  absent.
- **Shells and smoke steps.** No script in `scripts/` changes, so the bench rule asks for no smoke step. The new lint
  section and the new test are bash, and use the project's JSON helper (`scripts/lib/json.sh` with
  `scripts/lib/json.awk`), not jq. They run in bash on Linux and macOS and in Git Bash on Windows (decision record 0004).
  The test runs in the bash smoke-test job and in the Git Bash parts, like every `add bash` line of `tests/check.sh`
  (iteration 70), so `.github/workflows/ci.yml` does not change.
- **Hot file.** `schema/nightmill.schema.json` is in `parallel.hotFiles`, and `parallel.doNotPair` names two tasks that
  both change the schema. This story changes the schema, so it is not run beside another task that changes it.

## Facts this rests on

Read and counted on `ff2d7a4` ("Iteration 92: an agent claims its issue ..."), the base of this branch. The counts
come from a walk of `schema/nightmill.schema.json` that applies decisions 1 to 4.

- **The finding still holds.** The schema has 135 properties: 132 under `properties` objects, and 3 under
  `worktrees.warmup.items`. Of these, 25 are object nodes and 110 are leaves, and 6 of the leaves are required
  (`github.owner`, `github.repo`, `github.projectNumber`, `maintainer.name`, `verification.check`,
  `worktrees.warmup[].command`).
- **37 properties have no description.** 10 of them are object nodes: `github`, `maintainer`, `board.statuses`,
  `labels`, `iterations`, `verification`, `escalation`, `git`, `parallel` and `worktrees`. The other 27 are leaves:
  `$schema`, `board.statusField`, `board.priorityField`, `board.areaField`, the 8 keys of `board.statuses`, the 6 keys
  of `labels`, `iterations.specDir`, `iterations.specPattern`, `iterations.changelog`, `iterations.milestonePattern`,
  `iterations.decisionsDir`, `git.baseBranch`, `git.featurePrefix`, `git.fixPrefix` and `git.specPrefix`. This matches
  the 37 in the issue.
- **16 optional leaves have no `default` key.** 2 of them already state their default in their description:
  `worktrees.root` ("Default: ../<checkout-folder>-wt") and `worktrees.warmup[].dir` ("Default: the worktree root").
  The other 14 fail the rule of decision 4: `$schema`, `areas`, `invariants`, `verification.manualCheckPaths`,
  `verification.manualCheckText`, `verification.benchRule`, `escalation.storyTriggers`, `parallel.hotFiles`,
  `parallel.doNotPair`, `worktrees.ports`, `worktrees.warmup`, `worktrees.warmup[].lockfile`, `worktrees.runHints`
  and `unattended.summaryIssue`. The issue counts 13. That is most likely these 14 without `$schema`.
- **What the lint checks today.** Section `== roles and models are described` checks descriptions and defaults only for
  `roles`, `models` and `review.maxFixRounds`. No section walks the whole schema.
- **What the README checks look like today.** The lint greps single rows for single keys: the `roles` row for
  `roles.<role>.effort`, the `verification` row for `platform`, and the `github` row for `ghTimeoutSeconds`. The
  `unattended`, `limits` and `review.fastLane` rows are checked by `tests/test-drive-docs.sh`,
  `tests/test-limits-docs.sh` and `tests/test-fast-lane.sh`. No check compares the keys of the table with the keys of
  the schema. The table starts at the line `| Key | What it holds |`, the only such line in `README.md`. Its first cells
  name, in backticks: `github`, `maintainer.name`, `board`, `labels`, `areas`, `invariants`, `iterations`,
  `verification`, `escalation.storyTriggers`, `roles`, `models.ranking`, `review.maxFixRounds`,
  `review.watchChecksMinutes`, `review.fastLane`, `git`, `parallel`, `worktrees`, `unattended` and `limits`. That is
  every top-level key except `$schema`, and every name in the list is a property path of the schema.
- **What happens when each of the 14 keys is absent.** This was read in the scripts and skills that use each key:
  - `areas`: `scripts/render-templates.sh` exits 1 with "nightmill.json needs at least one entry in areas", and
    `/nightmill:init` always writes the key.
  - `invariants`: render-templates renders no invariant, and the block is removed.
  - `verification.manualCheckText`: render-templates uses `json_text ... "Manual check as the story describes"`, so an
    empty value counts as absent too.
  - `verification.manualCheckPaths`: the skills do the manual check only for a change under one of these paths, so an
    absent key means no change needs it.
  - `verification.benchRule`: the skills print it "or none".
  - `escalation.storyTriggers`, `parallel.hotFiles`, `parallel.doNotPair`: the skills list them, so an absent key
    means none.
  - `worktrees.warmup`, `worktrees.runHints`, `worktrees.ports`: `scripts/slot.sh` and `scripts/new-worktree.sh`
    read them with `json_len` or `json_keys`, which give 0 or nothing. No warm-up runs, no hint is printed and no port
    is printed.
  - `worktrees.warmup[].lockfile`: slot.sh runs the command at every take when it is empty or absent.
    new-worktree.sh never reads it.
  - `unattended.summaryIssue`: `scripts/drive.sh` (`whole summaryIssue 1 "" ""`) only prints the summary,
    "drive: summary not posted: unattended.summaryIssue is not set".
  - `$schema`: no script or skill reads its value. `scripts/lib/validate.awk` skips the key only where it matches no
    property of the schema; at the root it is a property, so it is checked as a string.
- **The two computed defaults.** `worktrees.root`: slot.sh and new-worktree.sh use `../<basename of the main
  checkout>-wt` when the key is empty or absent. `worktrees.warmup[].dir`: slot.sh runs in the worktree root when it is
  empty or absent. Both descriptions already say so.
- **Values of the keys that get only a description.** These were read against the scripts that read them, and they
  agree with their existing defaults: `git.baseBranch` (`main` in baseconfig, new-worktree, guard and drive),
  `git.specPrefix` (`spec/` in status), `board.*Field` and `board.statuses.*` (drive, template-board), and
  `labels.epic|story|bug|needsSpec` (render-templates, status).

## Decisions

1. **What a property is.** A schema node is the root, a property, or the `items` object of a property. A property is
   each key of the `properties` object of a schema node. `worktrees.warmup.items` is a schema node, so its three keys
   are properties, shown as `worktrees.warmup[].dir`, `worktrees.warmup[].command` and `worktrees.warmup[].lockfile`.
   The following are not walked:
   - The value schema of `additionalProperties`, here `worktrees.ports`'s `{ "type": "integer" }`. It describes values
     under names the project picks, not a key of the schema.
   - `patternProperties`. The schema has none, and the validator does not support it.
   - `not` and `items` objects that have no `properties`, such as the `items` of a string array.

   A key called `properties` that sits directly under `properties` is a property, not the keyword, in the way the
   section `== schema keywords are supported` (`tests/lint.sh:312-316`) treats `pattern` and `not` there. A path is shown with the `properties` segments dropped and with `[]`
   for `items` (`board.statuses.backlog`).
2. **Optional and required.** A property is required when its name is in the `required` list of its own schema node
   (for `items` properties, `items.required`). Every other property is optional. A `required` list anywhere else plays
   no part.
3. **Leaf and object node.** A property that has a `properties` key is an object node. Every other property is a leaf,
   whatever its type. So an array is a leaf, and so is `worktrees.ports`, an object with only `additionalProperties`.
   Every property needs a description: a `description` key with a non-empty string. Only an optional leaf needs a
   default. An object node never needs one, because its leaves carry the defaults. A required leaf does not need one.
4. **The default rule, and where a default is computed or there is none.** An optional leaf passes when it has a
   `default` key, with any value (`""`, `[]` and `{}` count), or when its description contains the exact text
   `Default: ` (capital D, colon, space). This is the issue's "a computed default is stated in the description". It is
   used only where no literal default can equal what the scripts do:
   - `worktrees.root`: computed, `../<checkout-folder>-wt` (unchanged).
   - `worktrees.warmup[].dir`: the worktree root (unchanged).
   - `areas`: none. render-templates stops without it, and `[]` would contradict `minItems: 1`.
   - `unattended.summaryIssue`: none. Absent means printed only, and `0` would contradict `minimum: 1`.
   - `$schema`: none. Nothing reads it.

   Every other optional leaf gets a literal `default` equal to what happens when the key is absent.
5. **`$schema` is a property like any other.** It gets a description and a `Default: ` sentence. It is exempt only
   from the README table rule (decision 6), because it is the JSON Schema address an editor reads, not configuration
   nightmill reads.
6. **The README table agrees with the schema: two rules on the top level.** The table is the run of lines that start
   with `|` directly after the line `| Key | What it holds |`, without the `|---|---|` line. A name is a backticked word
   in a row's first cell. A first cell may hold several names (`` `labels`, `areas`, `invariants` ``).
   - **Rule A.** Every top-level property of the schema except `$schema` has a row whose first cell names it, as
     `` `K` `` or as `` `K.<sub>` ``. This is the test that fails when a key is in the schema but not in the table.
   - **Rule B.** Every name in a first cell is a property path of the schema in the dotted form of decision 1
     (`maintainer.name`, `review.fastLane`). This catches a row for a key that was renamed or removed.

   Keys below the top level are not required in the table: its rows summarise them in prose ("Field names, status
   names"). The existing single-key checks for `platform`, `ghTimeoutSeconds`, `roles.<role>.effort`, `unattended`,
   `limits` and `review.fastLane` stay. Today's README passes both rules, so `README.md` does not change.
7. **One pass, not one process per key.** The section loads the schema once with `json_load` from
   `scripts/lib/json.sh`, which parses it with `scripts/lib/json.awk` into one record per value in `JSON_FLAT`
   (`path TAB kind TAB value`, the path keys joined with dots and `[i]` for an array item). It then runs one
   `LC_ALL=C awk` program over `JSON_FLAT` that applies decisions 1 to 4 in its END block. The END block is needed
   because a `required` list may come after `properties` in the file. The program prints the FAIL lines and the list of
   top-level keys and property paths. A second small awk reads the README table against that list (decision 6). It
   never calls `json_get` or `json_keys` per key: 135 keys at several processes each would be the per-path cost that
   bug #270 removed. A value is matched as `json.awk` prints it. The check for `Default: ` and for an empty description
   is not affected by the escapes, so no decoding is needed.
8. **Its FAIL lines, exact.**
   - `FAIL: schema/nightmill.schema.json: <path> has no description`
   - `FAIL: schema/nightmill.schema.json: <path> is optional and has no default (add "default", or state it in the description as "Default: ...")`
   - `FAIL: schema/nightmill.schema.json: no property found` (the walk found 0 properties, so a broken helper cannot
     pass silently)
   - `FAIL: schema/nightmill.schema.json does not parse`
   - `FAIL: README.md has no configuration table (the line | Key | What it holds |)`
   - `FAIL: README.md: the configuration table has no row for the key <K> of the schema`
   - `FAIL: README.md: the configuration table names <name>, which is not a key of the schema`

   On success the section prints one line, `schema: <P> properties described, <D> optional leaves with a default`.
   `<D>` counts only the optional leaves that have a `default` key; it leaves out those that pass by a `Default: `
   sentence alone. After this change that is `schema: 135 properties described, 99 optional leaves with a default`:
   104 optional leaves, less the 5 that pass by their `Default: ` sentence.
9. **Where the section lives and how it runs alone.** The section is the function `lint_schema` in `tests/lint.sh`. It
   is defined directly after `lint_words` and sources `scripts/lib/json.sh` itself. `bash tests/lint.sh --schema` runs
   only that function, then prints `LINT OK` or `LINT FAILED` and exits 0 or 1, as `--specs` and `--words` do. The
   usage line becomes `usage: bash tests/lint.sh [--specs | --words | --schema]`, and the comment above it names
   `--schema` and `tests/test-schema-described.sh`. In a full run it is called directly after the section
   `== schema keywords are supported`. The section `== roles and models are described` stays unchanged, because it
   also pins the values of those defaults.
10. **The test uses inline fixtures.** Each case of `tests/test-schema-described.sh` writes a small schema and a small
    `README.md` with `printf` or a heredoc into a fresh directory under
    `mktemp -d "${TMPDIR:-/tmp}/nightmill-test-schema-described.XXXXXX"`, removed by a trap. The directory also gets
    copies of `tests/lint.sh`, `scripts/lib/json.sh` and `scripts/lib/json.awk`, at the same relative paths. The case
    then runs `bash tests/lint.sh --schema` there. No file goes under `tests/fixtures/`, which would need a map line
    (bug #379).
11. **The check's map.** `add bash test-schema-described.sh` goes into the step list in name order under `LC_ALL=C`,
    directly after `test-resume-stuck.sh` and before `test-script-help.sh` (`sch` < `scr`). `test-schema-described.sh`
    is appended to three existing map lines: `map tests/lint.sh ...`, `map README.md ...` (case 1 reads the real
    README) and `map schema/nightmill.schema.json ...` (`tests/check.sh:221`; case 1 reads the real schema). A bash
    step that no map line names runs for every path, but once the test is named on the first two lines it runs only for
    the paths of the lines that name it, so without the third a change to the schema alone would not run it. The
    schema line then reads `map schema/nightmill.schema.json smoke-json.sh,smoke-validate.sh,smoke-template-board.sh,smoke-check.sh,test-watch-checks.sh,test-gh-timeout.sh,test-schema-described.sh`.
    No new map line is added.

## Descriptions and defaults to add

Every change is to `schema/nightmill.schema.json`, and each adds keys to a node that exists. In a leaf, `description`
goes after the existing keys and `default` before `description`. In an object node, `description` goes directly after
`"type": "object"`, as `board` has it. No existing description, default, type or bound is edited, except the
`summaryIssue` sentence below. The texts carry no iteration or issue number.

**Object nodes (description only).**

| Path | `description` |
|---|---|
| `github` | `The repository and the project board the workflow runs on.` |
| `maintainer` | `The person who sets Ready and Approved.` |
| `board.statuses` | `The option name of each status in board.statusField. Only the names can be changed: the eight statuses, their order and who sets each are fixed.` |
| `labels` | `Names of the labels the skills put on issues. An empty string counts as not set.` |
| `iterations` | `Where the specs, the changelog and the decisions live, and how specs and milestones are named.` |
| `verification` | `How a change is verified: the check command, the manual check, the bench rule and the settings of the check.` |
| `escalation` | `When a bug becomes a story.` |
| `git` | `Branch names and the merge step.` |
| `parallel` | `How much work runs at the same time on this machine: the agent limit, the room check, the load controller and the tasks that must not run side by side.` |
| `worktrees` | `The permanent slots (worktrees) the agents work in: where they live, how many there are, their ports, their warm-up and their reports.` |

**Leaves that have a default (description only).**

| Path | `description` |
|---|---|
| `board.statusField` | `Name of the board's single select field that holds the status.` |
| `board.priorityField` | `Name of the board's single select field that holds the priority; its options are board.priorities.` |
| `board.areaField` | `Name of the board's single select field that holds the area; its options are areas.` |
| `board.statuses.backlog` | `Option name of Backlog: filed, not reviewed.` |
| `board.statuses.ready` | `Option name of Ready: the acceptance criteria are reviewed and an agent may start the spec, or for a bug the fix. Only the maintainer sets it.` |
| `board.statuses.spec` | `Option name of Spec: an agent is writing the spec.` |
| `board.statuses.specReview` | `Option name of Spec review: the spec is written and waits for the maintainer.` |
| `board.statuses.approved` | `Option name of Approved: the maintainer approved the spec and any worker may implement it. Only the maintainer sets it.` |
| `board.statuses.inProgress` | `Option name of In progress: a story is being implemented or a bug fixed.` |
| `board.statuses.review` | `Option name of Review: the pull request that closes the issue is open.` |
| `board.statuses.done` | `Option name of Done: merged or closed.` |
| `labels.epic` | `Label of an epic.` |
| `labels.story` | `Label of a story.` |
| `labels.bug` | `Label of a bug.` |
| `labels.needsSpec` | `Label of a story whose spec is not written yet: the story issue form (templates/ISSUE_TEMPLATE/story.yml) and /story set it, and /spec removes it.` |
| `labels.areaPrefix` | `Prefix of the area labels: one label per entry of areas, the prefix followed by the area.` |
| `labels.priorityPrefix` | `Prefix of the priority labels: one label per entry of board.priorities, the prefix followed by the priority in lower case.` |
| `iterations.specDir` | `Directory of the iteration specs, relative to the repository root.` |
| `iterations.specPattern` | `File name of a spec: <N> is the iteration number, <slug> a short name.` |
| `iterations.changelog` | `The changelog file, relative to the repository root: one entry per iteration, newest first.` |
| `iterations.milestonePattern` | `Title of an iteration's milestone: <N> is the iteration number. /spec takes an issue's iteration number from a milestone whose title matches it.` |
| `iterations.decisionsDir` | `Directory of the decision records, relative to the repository root.` |
| `git.baseBranch` | `The branch that pull requests target and new branches start from.` |
| `git.featurePrefix` | `Prefix of the branch /next creates for a story, followed by the iteration number and a slug.` |
| `git.fixPrefix` | `Prefix of the branch /fix creates for a bug, followed by the bug's number and a slug.` |
| `git.specPrefix` | `Prefix of the branch /spec creates for a spec, followed by the iteration number and a slug.` |

**Leaves that get a default or a `Default: ` sentence.** "Append" adds the text, after one space, to the end of the
existing description.

| Path | `default` | Description change |
|---|---|---|
| `$schema` | none (decision 4) | new: `The address of this schema, for an editor that checks the file while it is written. No skill or script reads it. Default: none; without it an editor does not check the file.` |
| `areas` | none (decision 4) | append: `Default: none; scripts/render-templates.* stops when areas is absent or empty, and /nightmill:init always writes it.` |
| `invariants` | `[]` | append: `Empty or absent: the forms have no invariant list.` |
| `verification.manualCheckPaths` | `[]` | append: `Empty or absent: no change needs it.` |
| `verification.manualCheckText` | `"Manual check as the story describes"` | append: `Empty counts as not set: the story form then shows the default.` |
| `verification.benchRule` | `""` | append: `Empty or absent: none.` |
| `escalation.storyTriggers` | `[]` | append: `Empty or absent: no kind of change does.` |
| `parallel.hotFiles` | `[]` | append: `Empty or absent: none.` |
| `parallel.doNotPair` | `""` | append: `Empty or absent: none.` |
| `worktrees.ports` | `{}` | append: `Empty or absent: no port bases, and a {port.<name>} in runHints stays as written.` |
| `worktrees.warmup` | `[]` | append: `Empty or absent: a slot runs no warm-up command.` |
| `worktrees.warmup[].lockfile` | `""` | append: `Empty or absent: the command runs at every take.` |
| `worktrees.runHints` | `[]` | append: `Empty or absent: no lines are printed.` |
| `unattended.summaryIssue` | none (decision 4) | replace `No default: when absent the summary is printed only.` with `Default: none; when absent the summary is printed only.` |

`worktrees.root` and `worktrees.warmup[].dir` do not change: each already has its `Default: ` sentence.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Every property has a description | Decisions 1 and 3; **Descriptions and defaults to add** (the 37 properties) |
| 2 | Every optional property has a default (a computed default is stated in the description) | Decisions 2, 3 and 4; **Descriptions and defaults to add** (the 14 leaves); computed: `worktrees.root`, `worktrees.warmup[].dir` |
| 3 | A lint section walks the schema and fails on a property without a description or an optional one without a default | Decisions 7, 8 and 9 (`== every schema key is described`, `--schema`) |
| 4 | The README configuration table still agrees with the schema | Decision 6 (rules A and B, in the same section); `README.md` does not change |

## Tests

The lint section is the test of the schema itself. `bash tests/lint.sh` and `bash tests/lint.sh --schema` pass on the
changed tree. On the base commit the section prints 37 "has no description" lines and 14 "is optional and has no
default" lines, so a tester can show it fails before the schema change. `tests/test-schema-described.sh` proves the
rules on small schemas (decision 10). Each case asserts the exit status of `bash tests/lint.sh --schema` and the exact
line, by fixed-string match. The test ends with `test-schema-described: ok`.

- Criterion 1:
  - Case 3: an optional string leaf `a.b` without `description` gives exit 1 and
    `FAIL: schema/nightmill.schema.json: a.b has no description`.
  - Case 4: an object node `a` without a description gives exit 1 and the same line for `a`.
  - Case 5: a description of `""` counts as missing.
- Criterion 2:
  - Case 6: an optional leaf without `default` or `Default: ` gives exit 1 and the exact "is optional and has no
    default" line.
  - Case 7: the same leaf whose description contains `Default: ../x` passes.
  - Case 8: a required leaf without a default passes, and so does an object node without one.
  - Case 9: an optional key under `items.properties` of an array `w`, without a default, fails as `w[].dir`.
    Making it required through `items.required` makes it pass.
  - Case 10: defaults of `""`, `[]` and `{}` count as defaults.
  - Case 11: the inner value schema of an `additionalProperties`, which has no description, is not walked: the
    case passes.
- Criterion 3:
  - Case 1: on copies of the real `schema/nightmill.schema.json` and `README.md`, the section passes and prints
    `schema: 135 properties described, 99 optional leaves with a default`.
  - Case 2: a clean small schema passes with `LINT OK`. It has a root `required` list, a required leaf, an optional
    leaf with a default, an object node and an array of objects.
  - Case 12: a schema with no `properties` gives `no property found`.
  - Case 13: a file that does not parse gives `does not parse`.
- Criterion 4:
  - Case 14: a top-level key `zz` that no first cell names gives exit 1 and
    `FAIL: README.md: the configuration table has no row for the key zz of the schema`.
  - Case 15: a first cell naming `` `a.gone` `` gives `... names a.gone, which is not a key of the schema`.
  - Case 16: a top-level `$schema` with no row passes.
  - Case 17: a README without the header line gives the "has no configuration table" line.
  - Case 18: a first cell with two names (`` `a`, `b` ``) counts for both.

The section `== config validates` keeps running the validator with `--strict` on `templates/nightmill.example.json`
and `.claude/nightmill.json`, and both must still pass. `tests/smoke-validate.sh` and `tests/smoke-models.sh` still pass
too: they read the defaults of `roles` and `models.ranking`, which do not change. There is no manual check
(**Story trigger and manual check**).

## Files touched

- `schema/nightmill.schema.json`: the descriptions, defaults and the `summaryIssue` sentence of **Descriptions and
  defaults to add**. Nothing else.
- `tests/lint.sh`: the function `lint_schema` with the section `== every schema key is described` (decisions 6 to 9),
  the `--schema` mode, the new usage line and its comment, and the call after `== schema keywords are supported`.
- `tests/test-schema-described.sh`: new (decision 10, **Tests**).
- `tests/check.sh`: `add bash test-schema-described.sh` after `add bash test-resume-stuck.sh`, and
  `test-schema-described.sh` appended to the `map tests/lint.sh ...`, `map README.md ...` and
  `map schema/nightmill.schema.json ...` lines (decision 11).
- `CHANGELOG.md`, one bullet at the top of `## Unreleased`:
  `- Iteration 93 (#158): every key of schema/nightmill.schema.json has a description, and every optional key a default (where the scripts compute it, or there is none, a Default: sentence in its description says so); a new lint section walks the schema with scripts/lib/json.sh and fails on a key without either, and checks that the README configuration table names every top-level key of the schema and only keys of it. bash tests/lint.sh --schema runs it alone; tests/test-schema-described.sh covers it.`

## Risks

- **A default that differs from the behaviour.** A wrong default would mislead every reader of the schema. Each value
  above was read against the scripts and skills that use the key (**Facts this rests on**), and a literal default is
  used only where it equals the behaviour when the key is absent. The code reviewer checks each one against those
  readers.
- **A script that starts reading a new default.** Only `template-board.*`, `models.*` and `validate.awk` read schema
  defaults, and only for keys whose defaults do not change. A later script that reads, say, the `default` of
  `verification.manualCheckText` gets the same text render-templates uses today.
- **The `Default: ` sentence as a way around the rule.** A new key could pass with a vague sentence. The sentence must
  state the computed value or "none" and why. Decision 4 lists the five keys that use it, and review holds new keys to
  that.
- **Keys the JSON helper cannot address.** A key with a dot or a bracket cannot be addressed by a `json.sh` path. The
  schema has none, and the config keys are camelCase words.
- **Hot file.** A parallel change to the schema would conflict line by line. `parallel.hotFiles` and
  `parallel.doNotPair` keep that from happening.
- **Lint time.** Two awk passes over about 620 records add well under a second.

## Size estimate

M. Changed lines:

| File | Lines |
|---|---|
| `schema/nightmill.schema.json` | about 50 (one line per touched key, most in place) |
| `tests/lint.sh` | about 70 |
| `tests/test-schema-described.sh` | about 150 |
| `tests/check.sh` | 4 |
| `CHANGELOG.md` | 1 |
| **Total** | about 275 |

## Not done

- No key is added, renamed or removed, and no type, `required` list, bound or pattern changes. `areas` stays optional
  in the schema although render-templates needs it: making it required would be a contract change for a story of its
  own.
- The README table is checked on the top level only (decision 6). Keys below it are not required to appear there, and
  the README text does not change.
- The existing defaults of keys that already had one are not re-audited, except the few read for the facts above. A
  mismatch found later is a bug.
- `patternProperties` is not added to the unsupported keywords of `== schema keywords are supported`.
- `templates/nightmill.example.json` and `.claude/nightmill.json` do not change.
