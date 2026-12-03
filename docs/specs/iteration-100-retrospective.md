# Iteration 100: a retrospective becomes due by merged stories or CI time, and /nightmill:retro files its findings

Status: delivered in iteration 100 (PR #495)

Story #387 of epic #386 (Retrospectives). A new script, `scripts/retro.sh`, says whether a retrospective is due. It
counts the stories merged since the last retrospective, from the merged pull requests and the `free` lines of the
slots' record `ledger.tsv`, and takes the median CI time of the last code pull requests from their check runs. It
records each retrospective as a new `retro` line in `ledger.tsv`. `/nightmill:status` and the driver's summary show
its line; the driver never runs a retrospective. A new skill, `/nightmill:retro`, asks for the scope (`code`, `ci` or
`both`) unless it was given. It launches the new read-only agent `retrospective` on `roles.retrospective.model` and
hands the agent's findings block to `retro.sh --file`. That mode drops the findings that are not concrete and
testable, drops duplicates by the search rule of `/story`, and files one epic and one story per finding left, from
the issue forms, as sub-issues. It sets no board status. The story ships in three pull requests (`## Pull requests`).
Files that change: `scripts/retro.sh` (new), `scripts/lib/retro.awk` (new), `scripts/status.sh`, `scripts/drive.sh`,
`scripts/gate.sh`, `scripts/lib/models.awk`, `skills/retro/SKILL.md` (new), `agents/retrospective.md` (new),
`skills/status/SKILL.md`, `skills/workflow/SKILL.md`, `schema/nightmill.schema.json`,
`templates/nightmill.example.json`, `README.md`, `tests/smoke-retro.sh` (new), `tests/fixtures/retro/` (new),
`tests/smoke-status.sh`, `tests/smoke-drive.sh`, `tests/smoke-gate.sh`, `tests/smoke-models.sh`, `tests/lint.sh`,
`tests/test-agent-files.sh` (new), `tests/test-limits-docs.sh`, `tests/check.sh`, `tests/test-script-help.sh`,
`.claude/CLAUDE.md`, `.claude/nightmill.json`, `.github/ISSUE_TEMPLATE/nightmill-bug.yml`,
`.claude-plugin/marketplace.json` and `CHANGELOG.md`.

## Story trigger and manual check

**A story trigger: new config keys.** Of `escalation.storyTriggers`:

- *A change to the status flow or who sets a status*: no. No status is added and none is set by anyone new.
  `retro.sh --file` sets no board status at all. It adds each filed issue to the board with `gh project item-add`.
  The board's own workflow "Item added" then sets Backlog, as the workflow skill already lists (decision 12 below).
  It never sets Ready or Approved. The guard does not protect this: it sees only the Bash command line it is handed
  (`bash .../retro.sh --file ...`), not the `gh` calls inside the script, so only decision 12 below and its test
  (criterion 11: no `project item-edit`, no `--add-label approved` in the log) protect it. No decision record is
  needed. Decisions 0005 and 0006
  are not touched.
- *A new, renamed or removed config key*: **yes**. `retro.afterStories` and `retro.ciMinutes` (part 1), and
  `roles.retrospective.model`, `roles.retrospective.effort` and `limits.turnsPerRole.retrospective` (part 3). Each
  goes into the schema with a description and a default, into the example config and into the README table. Nothing
  is renamed or removed. **Compatible**: the previous version's `validate-config` reports an unknown key as a
  warning, and its gate reads only the eight roles it names. Its `stages.awk` (line 56) and `history.awk` (line 107)
  skip a ledger kind they do not know, so the `retro` lines leave their output unchanged.
- *A change to the slot marker format*: no. No `slot-*.json` or `capacity.json` changes, and `slot.sh` is not
  touched. `ledger.tsv` is not a marker (iteration 53 says the same of its `run` kind). The new `retro` kind keeps
  its 11 fields.

So parts 1 and 3 withhold auto-merge because they carry a story trigger. They also change files under `.claude/`
and `.github/` (Files touched), which are never auto-merged in any case. Part 2 adds no key, touches neither folder
and is auto-merged as usual.

**The manual check applies**: `skills/status/SKILL.md` (part 1), and `skills/retro/SKILL.md`,
`skills/workflow/SKILL.md` and `agents/retrospective.md` (part 3), are under `verification.manualCheckPaths`. Its
steps are in Tests.

**Bash only.** `retro.sh` and `lib/retro.awk` are bash and POSIX awk (`LC_ALL=C`). They use no `jq`, no `date -d`
and no GNU-only flag, and they use the helpers `lib/json.sh`, `lib/baseconfig.sh`, `lib/ledger.sh` and `lib/gh.sh`.
Every new mode and flag has a step in a `tests/smoke-*.sh` (`benchRule`). No PowerShell file is added.

## Facts this rests on

Read on `spec/100-retrospective` at 58182a8 (equal to `main`) on 2026-12-02. One read-only `gh pr list` was run on
this repository, and this machine's `ledger.tsv` was read.

- **Merged pull requests carry what the count and the CI time need.**
  `gh pr list --state merged --json number,headRefName,mergedAt,closingIssuesReferences,statusCheckRollup` returns,
  for each check run of the last commit, `name`, `startedAt` and `completedAt`. A story's closing pull request lists
  its issue in `closingIssuesReferences`. An earlier part of a story in several pull requests lists none (#486 and
  #484 show this), so the parts are not counted.
- **Spec pull requests are short.** Over the last 12 merged pull requests, the first check start to the last check
  end took 1 min or less for `spec/` heads, and 2 to 10 min for `feat/` heads (#488 9m59s, #485 6m59s, #481 6m36s).
  A median over every pull request would be mostly spec runs, so decision 4 takes only code pull requests.
- **The slots' record already lists merges.** In `ledger.tsv`, a `free` line with field 5 `released` or `reaped`
  holds the branch (field 4), the pull request (8), its `mergedAt` (10) and its closing issues joined by `,` (11). For
  example, `free … feat/99-checkpoint-commits reaped … 485 … 2026-12-02T15:06:36Z 149`. The kinds in use are `take`,
  `step`, `free` and `run` (iteration 53, decision 7).
- **Today the kill switch is the driver's alone.** `drive.sh` checks `<git common dir>/nightmill-stop`; `gate.sh`
  does not. `gate.sh` checks `limits.minutesPerIssue` only with `--issue`.
- **The gate, the models table and the lint name the roles one by one.** They are `gate.sh` line 117,
  `lib/models.awk` line 69 and `tests/lint.sh` line 432 (`role_defaults`). For every role of `role_defaults`, the
  lint (lines 472-476) requires `roles.<role>.model` in both `templates/nightmill.example.json` and this
  repository's `.claude/nightmill.json`.
- **The turn limits are pinned by count and name.** `tests/test-limits-docs.sh` (lines 73-92) requires exactly 8
  integer keys under `limits.turnsPerRole` in the schema and checks each name and default in the schema and the
  example; it also pins phrases of the `limits.minutesPerIssue` description and of the README `limits` row.
- **Only four agents have a file.** Iteration 25's rule, enforced by `tests/lint.sh` lines 707-711: only the worker,
  the two reviewers and the tester have an agent file; the producers' prompts live in their skills. Any other
  `agents/*.md` fails the lint.
- **Every skill and script is named in four places.** `tests/test-docs-low-gaps.sh` (bug #143) requires each script
  of `scripts/` and each skill in the README, in the `scripts` and `skills` lines of the layout in
  `.claude/CLAUDE.md`, and in the "What is affected" list of `.github/ISSUE_TEMPLATE/nightmill-bug.yml` (written by
  hand, not rendered from `templates/`; `templates/ISSUE_TEMPLATE/` has no such list); each skill but the workflow
  skill also as `/<name>` in the description of `.claude-plugin/marketplace.json`.
- **Maintainer-only skills say so in their frontmatter.** `/next`, `/fix`, `/spec` and `/init` carry
  `disable-model-invocation: true`, so the Skill tool refuses them to a model; `/story` does not (bug #119).
- **`.github/workflows/ci.yml` lists no smoke test.** Its jobs run `tests/check.sh`, so a new `tests/smoke-*.sh` that
  `tests/check.sh` adds runs in CI without a change to `ci.yml`.

## Decisions

1. **Keys.** A new object `retro`, with:
   - `retro.afterStories`: integer, 0 to 1000, default **10**. 0 turns the count trigger off. Description: `A
     retrospective is due when this many stories have merged since the last one (scripts/retro.sh). 0: never due by
     count.`
   - `retro.ciMinutes`: integer, 0 to 1440, default **15**. 0 turns the CI trigger off. Description: `A retrospective
     is due when the median CI time of the last 10 merged code pull requests (head branch git.featurePrefix or
     git.fixPrefix) is above this many minutes. 0: never due by CI time.`

   They are read from the base branch's configuration (`lib/baseconfig.sh`), as the gate reads `limits`. Part 3 adds:
   - `roles.retrospective.model`, default `opus`, with the same pattern as the other roles.
   - `roles.retrospective.effort`, default `""`.
   - `limits.turnsPerRole.retrospective`, 1 to 10000, default **300**: a full code review reads many files, like the
     implementer.

   Why 10 and 15: see the agent notes of #387. At 10 a review on the strongest model comes about every three days.
   15 min is below iteration 66's 17-minute budget for the slowest job.
2. **A merged story.** It is an issue number, counted once however many sources name it, and taken from either:
   - (a) a pull request from `gh pr list --repo <owner>/<repo> --state merged --base <git.baseBranch> --limit 100
     --json number,headRefName,mergedAt,closingIssuesReferences,statusCheckRollup` whose `headRefName` starts with
     `git.featurePrefix` (default `feat/`). Each number in its `closingIssuesReferences` counts.
   - (b) a `free` line of `ledger.tsv` with field 5 `released` or `reaped` whose field 4 starts with
     `git.featurePrefix`. Each number in its field 11 counts.

   It counts when its `mergedAt` (a: the JSON field; b: field 10) is later than the count's *since*, compared as
   `YYYY-MM-DDTHH:MM:SSZ` strings. Bugs (`git.fixPrefix`), specs and earlier parts close no story, so they do not
   count. A session's memory is never read. The ledger is `<worktrees.root>/.slots/ledger.tsv`, with the root resolved
   as `gate.sh` does (default `../<main folder>-wt`). A missing ledger counts as empty. One that exists but cannot be
   read is exit 2.
3. **The record of a retrospective.** It is a ledger line of the new kind `retro`, written with `ledger_append`, with
   11 tab-separated fields: `retro`, the stamp when it was written, *started* (the retrospective's start, UTC), the
   scope (`code`, `ci` or `both`), the epic number (empty when nothing was filed), the number of stories filed, and
   five empty fields. The count's *since* is the latest *started* of a `retro` line with scope `code` or `both`. The CI
   window's *since* is the latest *started* of one with scope `ci` or `both`. Without such a line, *since* is the
   start: every merge found counts. A CI review therefore does not reset the story count, and a code review does not
   reset the CI window. Stories merged at or before *started* are covered and never count again. A `retro` line whose
   stamps or scope are malformed is skipped, with one note on standard error:
   `retro: skipped <k> malformed retro lines of <ledger>`. Why the ledger: it is the slots' record that decision 2
   already reads, a later session on the same machine reads it, and `stages` and `history` skip the kind.
4. **The CI time.** A **code pull request** is a merged pull request of the listing in decision 2 whose head starts
   with `git.featurePrefix` or `git.fixPrefix`. Its CI time is the latest `completedAt` minus the earliest `startedAt`
   over the entries of its `statusCheckRollup` that have both stamps in the form `YYYY-MM-DDTHH:MM:SSZ`, not
   `0001-01-01T00:00:00Z`. A pull request without such an entry has no CI time and is not used. The **window** is the
   10 code pull requests with a CI time and the latest `mergedAt` after the CI *since*. The **median** of the 10 is
   the mean of the 5th and the 6th in ascending order, in whole seconds rounded down. The CI trigger is due when the
   median is greater than `retro.ciMinutes` × 60 (above, not equal). With fewer than 10 such pull requests the median
   is not measured, and the trigger is not due.
5. **`retro.sh` and its modes.** Usage line:
   `usage: retro.sh [--due] | --ci | --record <scope> --started <stamp> --filed <k> [--epic <n>] | --file <findings> --scope <scope> --started <stamp>`.
   `-h`/`--help` prints it and exits 0. A bad argument prints it on standard error and exits 2. The modes:
   - **`--due`** (the default): prints exactly one line and exits **0** (not due, or off), **3** (due) or **2**
     (cannot check: outside a checkout, no config, a bad `retro` value, `gh` missing or failing, an unreadable ledger;
     the line is `retro: cannot check: <reason>` on standard error). With both keys 0 it calls no `gh`. The lines:
     - `retro: off (retro.afterStories and retro.ciMinutes are 0)`
     - `retro: due: <reasons, joined by "; ">`. A reason is either
       `<k> stories merged since <since> (retro.afterStories is <n>)` or
       `median CI time <d> of the last 10 code pull requests is above <m> min (retro.ciMinutes)`. Only the triggers
       that are due are named.
     - `retro: not due: <stories part>; <CI part>`, where
       - the stories part is `<k> of <n> stories merged since <since>`, or `stories off (retro.afterStories is 0)`;
       - the CI part is `median CI time <d> of the last 10 code pull requests, limit <m> min`, or
         `median CI time not measured: <j> of 10 code pull requests with a CI time since <since>`, or
         `CI time off (retro.ciMinutes is 0)`.

     `<since>` is the stamp, or `the start (no retrospective recorded)`. `<d>` is `ledger_duration` (`16m30s`).
     A bad value prints `retro: cannot check: retro.<key> must be a whole number from 0 to <max>, got <value>`.
   - **`--ci`**: the CI data for the agent, from the same listing. One line per code pull request with a CI time,
     at most the 10 latest merged, newest first. The window's *since* is not applied, so the agent sees the current
     state. Each line is `ci: #<pr> <branch> merged <mergedAt>: <d> (<check> <d>, <check> <d>, ...)`, with the
     checks longest first. Then `ci: median <d> of <j> code pull requests`, or `ci: no code pull request with a CI
     time`. Exit 0, or 2 as above.
   - **`--record`**: appends the `retro` line of decision 3. The scope is `code`, `ci` or `both`, *started* a valid
     UTC stamp, `<k>` 0 to 999 and `<n>` a positive whole number; anything else is a usage error. It creates
     `.slots/` when it is missing and prints `retro: recorded the <scope> retrospective started <stamp>`. When
     `ledger_append` gives its note, it prints `retro: the record was not written (<note>)` and exits 1.
   - **`--file`**: decisions 8 to 11 (part 2).
6. **`/nightmill:status`.** In the text form only, `status.sh` runs `bash "$here/retro.sh"`. It prints that line
   after the leftover lines and before the `check time:` line. Exit 0 or 3 prints the line as it is. Any other exit
   prints `retro: not checked: <first line of its standard error with a leading "retro: cannot check: " removed, or
   "retro.sh exited with <c>">`, so it never reads `retro: not checked: retro: cannot check: ...`. Neither changes
   `status.sh`'s exit code. `--porcelain`, `--json` and `--budget` do not run it, so the JSON contract does not
   change. Point 1 of `skills/status/SKILL.md` gains: a `retro: due` line means a retrospective is due, for the
   reasons it names, and the maintainer runs `/nightmill:retro`.
7. **The driver.** In a summary of kind `end`, `build_summary` runs `bash "$here/retro.sh"` from the main checkout
   after the `Not run by the driver:` line and adds one line:
   - exit 3: `Retrospective: <the line without "retro: ">. The driver does not run it; /nightmill:retro runs it in a session with the maintainer.`
   - exit 0: `Retrospective: <the line without "retro: ">.`
   - otherwise: `Retrospective: not checked: <first line of standard error, the prefix removed as in decision 6, or "retro.sh exited with <c>">.`

   The driver's picking is unchanged: it starts only `/nightmill:fix all` and `/nightmill:next <N>`. A retrospective
   never starts on its own, and nothing prompts.

   **A model-driven step is covered too.** Inside a headless driver step the model could otherwise invoke a skill on
   its own. `skills/retro/SKILL.md` therefore carries `disable-model-invocation: true` in its frontmatter, as `/next`,
   `/fix` and `/spec` do, so the Skill tool refuses `/nightmill:retro` to any model, in a driver step or in a session;
   only a line the maintainer types starts it. `tests/lint.sh` pins the flag (part 3, criterion 8 in Tests). So an
   unattended run can neither pick a retrospective (`drive.sh`) nor have its model start one (the flag).
8. **The findings form** (the end of the agent's last message; the same lines in `agents/retrospective.md` and
   `skills/retro/SKILL.md`, compared by the lint):

   ```
   Retro: findings | no findings
   Findings: <n>
   Finding: <title, one line, without [Story]>
   Area: <one name of areas>
   Context: <why, one line>
   Goal: <one sentence>
   Criterion: <a testable acceptance criterion, naming a command, file, key or output in backticks, with no number>
   Evidence: <file>:<line> | #<pull request>
   ```

   The block starts at the last line that begins with `Retro: `. `no findings` has `Findings: 0` and nothing after
   it. Each finding has, in this order, one `Finding:`, one `Area:`, one `Context:` and one `Goal:`, then at least
   one `Criterion:`, then at least one `Evidence:`. Blank lines are ignored. Anything else is a form error:
   `--file` prints `retro: the findings are not in the form: <why>` on standard error and exits 2, filing and
   recording nothing.
9. **Not concrete, not filed.** A finding is filed only when all of these hold:
   - its title has 1 to 100 characters;
   - its area is one of `areas` (when `areas` is set);
   - `Context` and `Goal` are not empty;
   - it has at least one criterion, and every criterion holds a backticked span of at least one character and no
     digit outside backticks (the story form keeps numbers out of criteria);
   - every `Evidence` is either `<path>:<line>`, with `<path>` relative, without `..`, existing under the main
     checkout, and `<line>` 1 or more, or `#<n>`;
   - it is one of the first 10 findings.

   Otherwise it prints `retro: not filed: "<title>": <reason>`. The reasons are `the title is empty or longer than
   100 characters`, `area <a> is not one of areas`, `no context`, `no goal`, `no acceptance criterion`,
   `a criterion names nothing testable: <criterion>`, `a number in a criterion: <criterion>`,
   `the evidence <e> does not exist` and `over the limit of 10 findings per retrospective`.
10. **No duplicate.** For each finding still kept, in order, the script runs the second search of `/story` step 1
    on its title: the same key words, stop words and `s` rule, and the same command,
    `gh issue list --state all --search "<words> in:title" --limit 100 --json number,title,state,stateReason,labels,url`,
    with the same *Similar* rule. There is no question, because a retrospective may have no one to answer. Any
    similar issue, open or closed, of any label, makes the finding a duplicate:
    `retro: not filed: "<title>": similar to #<n> <title>`. A finding similar to one kept earlier in the same run is
    a duplicate too: `retro: not filed: "<title>": similar to the finding "<title>"`. A search that returns 100
    issues prints the `/story` limit line and goes on. Every search runs before the first issue is created. A failing
    search prints `retro: the search for existing issues failed: <gh's first line>; nothing was filed`, records
    nothing and exits 1. A title without a key word is not filed: `no key word in the title`.
    `lib/retro.awk` holds the 53 stop words as one space-separated string, in the skill's order, so the case
    `stop words agree` of `tests/smoke-retro.sh` (part 2) can compare it with the skill's list (Tests).
11. **Filing.** With no finding left (or `no findings`), it prints `retro: no new finding; nothing filed`, records
    `--filed 0` without an epic, and exits 0. Otherwise:
    - **Before each create**, it checks the kill switch `<git common dir>/nightmill-stop` and then runs
      `bash "$here/gate.sh"`, from part 3 with `--started <s>`: `<s>` is `--started <stamp>` converted to seconds
      since 1970 by `ledger_epoch` of `scripts/lib/ledger.sh` (pure bash, no `date -d`; `gate.sh` line 186 already
      uses it). The stamp was checked as a valid UTC stamp by decision 5, so the conversion cannot fail.
      - A set switch prints `retro: stopped: the kill switch is set (<path>); <k> of <m> issues filed; not recorded`.
      - A gate exit other than 0 prints the gate's line, then `retro: stopped by the gate; <k> of <m> issues filed;
        not recorded`.

      Both exit 1 and record nothing.
    - **The epic** comes first, from the epic form: `gh issue create --repo <owner>/<repo> --title "[Epic]
      Retrospective <YYYY-MM-DD of started>: <code review | CI time | code review and CI time>" --label
      <labels.epic> --body-file <file>`. The body holds the form's headings:
      - `### Intent`: `Findings of the retrospective started <started> (<scope text>), one story per finding, filed by
        /nightmill:retro.`
      - `### In scope / out of scope`: `**In:** the stories below. **Out:** fixing anything not filed as a story.`
      - `### References`: `The evidence in each story's Agent notes.`
      - `### Stories`: empty.
    - **Each story** follows, from the story form: `gh issue create --repo <owner>/<repo> --title "[Story] <title>"
      --label <labels.story>,<labels.needsSpec>,<labels.areaPrefix><area> --body-file <file>`, with the headings:
      - `### Area`: the area.
      - `### Epic`: `#<epic>`.
      - `### Context`: the context, a blank line, then `Found by the retrospective started <started> (<scope text>).`
      - `### Goal`.
      - `### Acceptance criteria`: one `- [ ] <criterion>` each.
      - `### Invariants this story must respect`: one unticked `- [ ] <invariant>` per `invariants`, or `None
        configured.`
      - `### Out of scope`: `- Anything the evidence does not show.`
      - `### Verification`: `` - `<verification.check>` green `` and `- <verification.manualCheckText>`.
      - `### Agent notes`: one `- Evidence: <e>` each.

      There is no priority label: the maintainer sorts the stories.
    - **Each story is attached** to the epic as `/story` step 5 attaches one: node ids from `gh issue view <n> --json
      id --jq .id`, then the `addSubIssue` mutation. Each issue, the epic too, is added with
      `gh project item-add <project> --owner <owner> --url <url>`. A failed attach or add prints
      `retro: #<n> was filed, but <the attach | the board add> failed: <gh's first line>` and goes on.
    - **After the last create**, it reads the statuses back with one `gh project item-list <project> --owner <owner>
      --limit 200 --format json` and prints `retro: filed #<n> <title>: <status | no status>` per issue. With no
      status it adds `; the board's workflow Item added sets Backlog (/nightmill:init lists it)`.
    - **Then it records** `--filed <k> --epic <epic>` and exits 0. A failing `gh issue create` prints
      `retro: <what> could not be filed: <gh's first line>; <k> of <m> issues filed; not recorded` and exits 1.
12. **No status is set.** `retro.sh` never runs `gh project item-edit` and never adds the label `approved`. Backlog
    comes from the board workflow "Item added", which the workflow skill already names. The status table (Backlog:
    "/story, the maintainer") and who sets each status stay as they are.
13. **The agent `retrospective`** (`agents/retrospective.md`) has the frontmatter `name: retrospective`, a
    description, `tools: Read, Grep, Glob` and `model: opus` (equal to the schema default, as the lint checks for the
    code reviewer). It changes nothing, starts no agent and asks nothing. The scope comes from its prompt:
    - `code`: read the whole checkout for drift between modules, duplicated or dead code, tests that pin wording
      instead of behaviour, broken invariants of the project, and documents out of step with the code;
    - `ci`: read the `--ci` data, the local check record `<git common dir>/nightmill-check.tsv`, the CI workflow files
      and the check command's script, for the slowest checks and steps and what would make them faster;
    - `both`: both.

    It reports at most 10 findings, each with a concrete, testable criterion and evidence. It ends with the block of
    decision 8 and nothing after it.

    **An agent file, against iteration 25's rule.** Iteration 25 says only the worker, the two reviewers and the
    tester have an agent file, and `tests/lint.sh` (lines 707-711) fails on any other. The retrospective gets one for
    the reason those four have theirs: a tool list (`Read, Grep, Glob`) that keeps it read-only, which a prompt in a
    skill cannot enforce. So the rule is widened by exactly `agents/retrospective.md`: the check moves from
    `tests/lint.sh` into `tests/test-agent-files.sh [<root>]` (new, run by the lint), whose allowlist is the four
    files plus `agents/retrospective.md`, with the message `FAIL: <file>: only the worker, the two reviewers, the
    tester and the retrospective have an agent file (the implementer's and the fixer's prompts are in the skills)`.
    Any other `agents/*.md` still fails (a test in Tests, criterion 9).
14. **The skill `/nightmill:retro`** (`skills/retro/SKILL.md`, `argument-hint: [code | ci | both]`,
    `disable-model-invocation: true` as in `/next`, `/fix` and `/spec`; decision 7). Its `allowed-tools` and its
    configuration line are those of `/story`. In order:
    1. The gate (point 1, no `--issue`) and the kill switch (`test -e "<git common dir>/nightmill-stop"`). A pause
       or a gate that cannot check stops as the workflow skill says. A set switch stops with `Stopped: the kill
       switch is set (<path>). Nothing was started.`
    2. The checkout must be on `git.baseBranch`, or the run stops with `Stopped: the checkout is on <branch>, not
       <base>; the retrospective reviews the base branch. Nothing was started.`
    3. Print the `retro.sh` line. When the due check fails (exit 2), print `The due check failed: <line>; running
       anyway.`: the maintainer asked for the run.
    4. **The scope.** An argument `code`, `ci` or `both` (trimmed, lower-cased) is the scope. Any other argument stops
       with `Not run: the scope must be code, ci or both, not "<argument>".` Without an argument, ask exactly
       ``Which retrospective? Answer `code` (a full code review), `ci` (the CI time) or `both`.`` A reply equal to one
       of the three is the scope. Any other reply asks once more, and a second one ends with `Not run: no scope
       chosen.` Nothing is recorded or filed in either case.
    5. *started* is `date -u +%Y-%m-%dT%H:%M:%SZ`, and *started seconds* is `date -u +%s`, both taken here, one after
       the other (both portable; no `date -d`, which macOS lacks). For `ci` and `both`, `retro.sh --ci` is saved to a
       temporary file. A failure stops with `Stopped: the CI data could not be read: <line>. Nothing was filed.`
    6. Count the agents, run the gate (point 3, with `--started <started seconds>` of step 5), check the room, and launch
       `nightmill:retrospective` on `roles.retrospective.model` (and its effort), never as a fork. The prompt holds
       the scope, the checkout path, the CI data file, the check record path, `areas` and `invariants`, and the first
       sentence of the data rule. The model rules of **Agent roles and models** apply.
    7. The gate (point 4) with `--role retrospective --turns <t>`. Write the agent's last message to a temporary file
       and run `retro.sh --file <file> --scope <scope> --started <stamp>`.
       - Exit 2: stop with `Stopped: the retrospective's findings are not in the form: <why>. Nothing was filed.` A
         review that cannot be had is never read as "no findings".
       - Exit 1: show its lines and stop.
       - Exit 0: show its lines, then end with `Filed <k> stories under #<epic>; they wait in Backlog for the
         maintainer.` or `No new finding; nothing filed.`
15. **The limits** (part 3). `gate.sh` gets `--started <seconds>`, seconds since 1970: the start of a run that works
    on no issue. Its value is checked as `--issue`, `--slot` and `--turns` are (`^[1-9][0-9]{0,9}$`: digits only, 1
    to 9999999999); anything else, a second `--started`, or `--started` together with `--issue` is a usage error
    (exit 2). The usage line becomes
    `usage: gate.sh [--issue <n> | --started <seconds>] [--slot <s>] [--role <role> --turns <t>]`. With it, after the pause checks, the gate exits 3 when the
    whole minutes since `<s>` are at least `limits.minutesPerIssue`, with
    `gate: limit: the run has been working for <m> minutes; the limit is <l> (limits.minutesPerIssue)`. Without it,
    nothing changes. Since `limits.minutesPerIssue` now also bounds a run without an issue, its schema description
    gains, after its existing text (whose pinned phrases stay): `With scripts/gate.sh --started (a run on no issue,
    /nightmill:retro), the whole minutes since that start.`, and the README `limits` row gains, after the pinned
    working-minutes parenthetical: `; with gate.sh --started, a run on no issue (/nightmill:retro) counts the
    minutes since its start`. `tests/test-limits-docs.sh` pins both phrases (`scripts/gate.sh --started` in the
    description, `gate.sh --started` in the row). The role list of `gate.sh` gains `retrospective`, default 300. The skill handles exit 3 without a
    breach comment or label (there is no issue): `Stopped: limit: <reason>. Nothing more was filed.` Exits 1 and 2
    stop as the workflow skill says. The cost limit counts the driver's headless runs only, and the driver never runs
    a retrospective (decision 7), so it cannot be breached (Not done). The kill switch is checked by the skill
    (decision 14) and by `--file` (decision 11).
16. **Where it is documented.** `skills/workflow/SKILL.md`:
    - under **Agent roles and models**, one paragraph after the table: an eighth role, `retrospective`, reviews the
      code or the CI time for `/retro` and reports findings, read-only, reviewed by the maintainer (the stories it
      files go through `/spec`), not compared with any role;
    - in **The pause and the limits**, `/retro` joins the list of gating skills, and point 6 gains `in /retro, before
      each issue is created (inside retro.sh --file)`.

    `lib/models.awk` gains the row `retrospective` (last, after `worker`) with "reviews the code or the CI time"; its
    rank is that of its model (3 for the default `opus`) and its check cell is `-`, as no reviewer is paired with it.
    The role name has 13 characters, so the role column widens by one. `validate.awk` pairs no reviewer with it. The README gains:
    - the `retro` row and the role in the `roles` and `limits` rows of the configuration table;
    - the skill and the agent under "What is in the plugin" (`/nightmill:retro`; `scripts/retro.sh` is named from
      part 1 on, in "Where a story's time went");
    - a section `### Retrospectives` after "How the work went", with the triggers, the record, the scopes, the
      filing, and that nothing runs on its own.

    As `tests/test-docs-low-gaps.sh` requires: part 1 adds `retro` to the `scripts` line of the layout in
    `.claude/CLAUDE.md` and to the `- A script (...)` option of "What is affected" in
    `.github/ISSUE_TEMPLATE/nightmill-bug.yml`. Part 3 adds `retro` to the `skills` line and `retrospective.md` to the
    `agents` line of that layout, `retro` to the `- A skill (...)` option of the bug form, and `/retro` to the
    description of `.claude-plugin/marketplace.json` (after `/control`). `templates/ISSUE_TEMPLATE/` is not changed:
    its forms have no such list, and `tests/smoke-render.sh` checks only that rendering leaves `nightmill-bug.yml`
    alone.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | Due when the stories merged since the last retrospective reach a configured count | Decisions 1, 2, 3, 5 (`--due`) |
| 2 | Due when the median CI time of the recent merged pull requests is above a configured limit | Decisions 1, 4, 5 |
| 3 | Each trigger can be turned off; with both off nothing is ever due | Decisions 1, 5 (`off`, `stories off`, `CI time off`) |
| 4 | The count comes from merged pull requests and the slots' record, never a session's memory | Decision 2 |
| 5 | The time of the last retrospective is recorded where a later session reads it, so covered stories do not count again | Decisions 3, 5 (`--record`), 11 |
| 6 | `/nightmill:status` shows a due retrospective and why | Decisions 5, 6 |
| 7 | `/nightmill:retro` in an interactive session asks for the scope | Decision 14, step 4 |
| 8 | In an unattended run a due retrospective is in the driver's summary, never prompts, never starts on its own | Decision 7 |
| 9 | The agent is read-only, on its own configured model, with its own turn limit | Decisions 1, 13, 14 (step 6), 15 |
| 10 | It respects the pause flag, the kill switch and the cost and time limits | Decisions 11, 14 (steps 1, 6, 7), 15 |
| 11 | One epic and one story per finding, as sub-issues in Backlog, from the story form, never Ready or Approved | Decisions 11, 12 |
| 12 | A search for a similar title before filing, as `/story` does; no duplicate | Decision 10 |
| 13 | A finding without a concrete, testable criterion is not filed | Decisions 8, 9 |
| 14 | A test shows due by count, by CI time, not due, turned off, and a run that files nothing when no finding is new | Tests, criterion 14 |

Criterion 11 says "the agent files". Criterion 9 says the agent is read-only. Both hold because the agent reports
findings and `retro.sh --file`, run by the skill, files them, as a reviewer reports and the session acts.

## Tests

`tests/smoke-retro.sh` (new; `add bash smoke-retro.sh` and `map` lines for `scripts/retro.*`,
`scripts/lib/retro.awk` and `tests/fixtures/retro/*` in `tests/check.sh`; the two script lines map to
`smoke-retro.sh,smoke-status.sh,smoke-drive.sh` and the generic `test-lint-pipefail.sh,test-script-modes.sh,
test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh`, as `scripts/gate.*` does, and `skills/story/*` also
maps to `smoke-retro.sh` in part 2). It runs in a throwaway repository with a
base-branch config, a fake `gh` that sources `tests/fake-gh.sh` and answers from `tests/fixtures/retro/`, a fixture
ledger and `NIGHTMILL_CLOCK_FILE`.

- **Criterion 1**: `due by count`. 10 story pull requests merged after the last `code` record give exit 3 and
  `retro: due: 10 stories merged since <stamp> (retro.afterStories is 10)`. 9 give exit 0 and `9 of 10 stories`. A
  merge at exactly *started* is not counted.
- **Criteria 1, 2 and 14**: `not due`. 9 stories since the last `code` record and 10 code pull requests with a median
  of 12m00s give exit 0 and exactly `retro: not due: 9 of 10 stories merged since <stamp>; median CI time 12m00s of
  the last 10 code pull requests, limit 15 min` (the `<d>` as `ledger_duration` prints it).
- **Criterion 2**: `due by CI time`. 10 code pull requests with a median of 15m30s give exit 3 and the CI reason. A
  median of exactly 15m00s is not due. With 9 the line says `not measured: 9 of 10`. Two cases check the median: an
  even mean of the 5th and 6th, and a spec pull request with a short CI time that is left out. An entry with
  `0001-01-01T00:00:00Z` is ignored.
- **Criterion 3**: `turned off`. With both keys 0, the `off` line, exit 0, and an empty `GH_LOG` (no call), even with
  20 stories in the fixture. With only one key 0, its `off` part appears and the other trigger still decides. A bad
  value (`-1`, `"10"`, 1001) gives exit 2 and the `must be a whole number` line.
- **Criterion 4**: `union of sources`. One story only in the ledger, one only in `gh`, one in both and twice in the
  ledger: 3 stories. Not counted: an earlier part without closing issues, a `fix/` and a `spec/` pull request, and an
  `abandoned` free line. The fixture's `gh pr list` call is compared with its expected-calls file.
- **Criterion 5**: `record`. `--record both --started S --filed 0` appends one line of 11 fields of kind `retro`;
  after it the count is 0 and the CI is `not measured: 0 of 10`. A `ci` record leaves the count, and a `code` record
  leaves the CI window. A malformed `retro` line gives the skipped note. `stages.sh --last 5` and `history.sh --json`
  print the same output with and without a `retro` line. Usage errors of `--record` exit 2.
- **Criterion 6**: in `tests/smoke-status.sh`, the text form has the `retro:` line directly before `check time:`.
  `--json` and `--porcelain` have none, and their expected gh calls do not change. A failing `retro.sh` (fake `gh`
  failing on that call) gives `retro: not checked: <reason>` without a second `retro: cannot check:`, and the exit
  code stays 0.
- **Criterion 8**: in `tests/smoke-drive.sh`, a scenario in which the fixture makes a retrospective due. The summary
  has the `Retrospective: due: ... The driver does not run it; ...` line, no prompt of the fake `claude` log names
  `retro`, and the run's exit code is unchanged. A not-due scenario has `Retrospective: not due: ...`. In
  `tests/lint.sh` (part 3), the frontmatter of `skills/retro/SKILL.md` (the lines between its first two `---`) has the
  line `disable-model-invocation: true`, read with the awk of `tests/test-story-invocable.sh`; without it the lint
  fails with `FAIL: skills/retro/SKILL.md: no disable-model-invocation: true (a model must never start a
  retrospective)`.
- **Criterion 13** (part 2): `not concrete`. Each reason of decision 9 has one finding that prints its exact `not
  filed` line, and no `gh issue create` for it appears in the log. A form error (`Findings: 2` with one finding, a
  field out of order, no `Retro:` line) exits 2 and adds no record line.
- **Criterion 12** (part 2): `duplicate`. A finding whose title shares the key words of a fixture issue is not filed
  (`similar to #<n>`). Two findings with similar titles file only the first. The search command in the log is
  `/story`'s command with the key words of the title. A failing search exits 1 with no create and no record.
  `stop words agree`: the 53 words between ``these 53 stop words are dropped: ` `` and the next backtick of
  `skills/story/SKILL.md` (newlines read as spaces) equal the stop-word string of `lib/retro.awk`, word for word; and
  retro.awk's key words of the skill's examples give `look`, `issue` and `class`. A drift fails the lint.
- **Criterion 11** (part 2): `files`. Two new findings give one `[Epic] Retrospective ...` create with the epic
  label, then two `[Story] ...` creates with the story, needs-spec and area labels. The body has the story form's
  headings in order (compared with a fixture). There are two `addSubIssue` mutations, three `project item-add` calls,
  no `project item-edit`, no `--add-label approved`, and a record with filed 2 and the epic number.
- **Criterion 10** (parts 2 and 3): `--file` with `limits.paused` true stops before the first create, prints the gate
  line, creates nothing and records nothing; with `nightmill-stop` present it does the same. In
  `tests/smoke-gate.sh`, `--started` 181 minutes ago with the default limit exits 3 with the exact line, 179 minutes
  ago exits 0, and `--started` with `--issue`, `--started 0`, `--started 12x` and two `--started` exit 2 with the new
  usage line. In `tests/smoke-retro.sh` (part 3), with the fake clock at 1800000000 (2027-01-15T08:00:00Z; the gate
  reads now through `ledger_clock`), `--file` with `--started 2000-01-01T00:00:00Z` (946684800: (1800000000 -
  946684800) / 60 = 14221920 minutes, at least 180) prints the gate's
  `gate: limit: the run has been working for` line and `retro: stopped by the gate; 0 of <m> issues filed; not
  recorded`, and with a stamp of the clock's now (`ledger_stamp 1800000000`, never `date -u`) it files (so the stamp
  reaches the gate converted).
- **Criterion 9** (part 3): in `tests/smoke-gate.sh`, `--role retrospective --turns 301` exits 3 with
  `limits.turnsPerRole.retrospective`, and 300 goes. In `tests/lint.sh`, `agents/retrospective.md` has
  `name: retrospective`, exactly `tools: Read, Grep, Glob` and a `model:` equal to the schema default;
  `role_defaults` gains `retrospective:opus`; `skills/retro/SKILL.md` names `nightmill:retrospective`,
  `roles.retrospective.model`, `gate.sh` and `retro.sh --file`. In `tests/smoke-models.sh`, every expected table
  gains the `retrospective` row (rank 3, check `-`) and the wider role column: the literal tables `want1` and `want3`,
  `DEF_ROWS`, `CFG_ROWS`, the inline `table` calls, and `DOES` gains the role. `.claude/nightmill.json` gains `"retrospective": { "model": "opus" }` under `roles`, so the
  lint's check of lines 472-476 holds for this repository. `tests/test-agent-files.sh` passes on this repository, and
  a case in `tests/smoke-retro.sh` copies `agents/` into a throwaway root, adds `agents/other.md`, and checks that
  `bash tests/test-agent-files.sh <root>` exits 1 with the `FAIL: agents/other.md: only the worker, ...` line, and
  exits 0 without it. In `tests/test-limits-docs.sh`, the schema count becomes `9 expected`, and the
  `pair` lists of the schema and of the example gain `retrospective=300`; the README `limits` row is checked for
  `retrospective` and the `gate.sh --started` phrase, and the `minutesPerIssue` description for
  `scripts/gate.sh --started` (decision 15).
- **Criterion 7** (part 3): the lint checks that `skills/retro/SKILL.md` holds the question line and the three
  answers `code`, `ci`, `both` (lines the skill compares replies with), and that the findings-form lines are equal
  in the skill and the agent file. That the session really asks is the manual check's.
- **Criterion 14** (part 2): it is met by the `due by count`, `due by CI time`, `not due` and `turned off` cases
  above (part 1), each a named case of `tests/smoke-retro.sh`. Part 2 adds `nothing new`: every finding is similar to a fixture issue. The log then has searches
  and no `issue create`, no `item-add` and no `addSubIssue`; the output is `retro: no new finding; nothing filed`;
  and one `retro` line with filed 0 and no epic is written. A `no findings` block gives the same output.
- The schema keys: `tests/test-schema-described.sh` (description and default) and the existing lint agreement of
  the schema, the example and the README cover the five keys. `tests/test-script-help.sh` gains `retro`.
- The names: `tests/test-docs-low-gaps.sh`, unchanged, passes after part 1 (`scripts/retro.sh` in the README, the
  layout and the bug form) and after part 3 (the skill `retro` in the README, the layout, the bug form and the
  marketplace description).

**The manual check** (part 1, then again after part 3), in a real project with `claude --plugin-dir <this
checkout>`:

1. `/nightmill:status` shows the `retro:` line with its counts.
2. Part 3: `/nightmill:retro` without an argument asks the scope question. Answer `ci`. Watch it run the gate,
   launch `nightmill:retrospective` on the configured model, run `retro.sh --file`, and end with the filed stories in
   Backlog under a new epic, or `No new finding; nothing filed.`
3. `/nightmill:retro ci` again asks nothing and files no duplicate of step 2.
4. `ledger.tsv` has two `retro` lines, and `/nightmill:status` now counts from the newer one.

## Files touched

- `scripts/retro.sh` (new, part 1; `--file` in part 2; the `--started` pass to the gate in part 3): decisions 2 to 5
  and 8 to 11, with a header naming this spec.
- `scripts/lib/retro.awk` (new): the count, the median, the form parse, the checks of decision 9 and the key words
  and *Similar* rule of decision 10.
- `scripts/status.sh` (part 1): decision 6, and its header names the line.
- `scripts/drive.sh` (part 1): decision 7, and its header names `retro.sh`.
- `scripts/gate.sh` (part 3): `--started` and the `retrospective` role (decision 15).
- `scripts/lib/models.awk` (part 3): the `retrospective` row.
- `skills/status/SKILL.md` (part 1): point 1 of decision 6.
- `skills/retro/SKILL.md` (new, part 3): decision 14.
- `agents/retrospective.md` (new, part 3): decision 13.
- `skills/workflow/SKILL.md` (part 3): decision 16.
- `schema/nightmill.schema.json`: `retro` (part 1); `roles.retrospective` and `limits.turnsPerRole.retrospective`
  (part 3).
- `templates/nightmill.example.json`: `"retro": { "afterStories": 10, "ciMinutes": 15 }` (part 1); the role and its
  turns (part 3).
- `README.md`: the configuration table (parts 1 and 3); "What is in the plugin" and `### Retrospectives` (part 3);
  one sentence each in "Where a story's time went" (the `retro` line kind) and "The summary" (the Retrospective line)
  (part 1); and in part 1 the smoke list line, after `bash tests/smoke-history.sh ...`, which
  `tests/test-lint-agreement.sh` requires for every `tests/smoke-*.sh`:
  `bash tests/smoke-retro.sh  # retro.sh against fixtures, a fixture ledger and a fake gh`.
- `tests/smoke-retro.sh` and `tests/fixtures/retro/` (new, parts 1 and 2, with `stop words agree` in part 2; part 3
  adds the agent-file case of criterion 9 and the `--started` case of criterion 10); `tests/smoke-status.sh` and its
  fixture and expected calls, and `tests/smoke-drive.sh` (part 1); `tests/smoke-gate.sh`, `tests/smoke-models.sh`
  (part 3: every expected table, as in Tests, criterion 9) and
  `tests/lint.sh` (part 3: `role_defaults` gains `retrospective:opus`, the agent-file loop of lines 707-711 is
  replaced by `bash tests/test-agent-files.sh "$PWD"`, and the `disable-model-invocation: true` pin of
  `skills/retro/SKILL.md`); `tests/test-agent-files.sh` (new, part 3: decision 13); `tests/test-limits-docs.sh`
  (part 3: 9 `turnsPerRole` keys, `retrospective=300` in the schema and example lists, the README row and the
  `minutesPerIssue` phrases of decision 15); `tests/check.sh` (part 1: the `add` and `map` lines of Tests, with
  `smoke-status.sh` and `smoke-drive.sh` among the targets of `scripts/retro.*` and `scripts/lib/retro.awk`; part 2:
  `smoke-retro.sh` added to `map skills/story/*`) and `tests/test-script-help.sh` (part 1).
  `.github/workflows/ci.yml` is not changed: it runs `tests/check.sh`, which carries the new smoke step.
- `.claude/nightmill.json` (part 3): `roles.retrospective.model` `opus`, which the lint requires for every role of
  `role_defaults`. A change under `.claude/` is never auto-merged.
- `.claude/CLAUDE.md`: `retro` on the `scripts` line of the layout (part 1); `retro` on the `skills` line and
  `retrospective.md` on the `agents` line (part 3). Never auto-merged.
- `.github/ISSUE_TEMPLATE/nightmill-bug.yml`: `retro` in the script option of "What is affected" (part 1) and in its
  skill option (part 3). Never auto-merged.
- `.claude-plugin/marketplace.json` (part 3): `/retro` in the description.
- `schema/nightmill.schema.json` (part 3) and `README.md` (part 3) also carry the `limits.minutesPerIssue` sentences
  of decision 15.
- `CHANGELOG.md`, under `Unreleased`, one bullet per part:
  - `- Iteration 100 (#387), part 1: scripts/retro.sh says whether a retrospective is due: when retro.afterStories (new key, default 10, 0 off) stories have merged since the last one, counted from merged pull requests and the slots' record, or when the median CI time of the last 10 merged code pull requests is above retro.ciMinutes (new key, default 15, 0 off); retro.sh --record writes a retro line to ledger.tsv; /nightmill:status and the driver's summary show the line, and the driver never runs a retrospective.`
  - `- Iteration 100 (#387), part 2: retro.sh --file reads a retrospective's findings, leaves out those without a concrete, testable criterion and those similar to an existing issue (the search of /story), files one epic and one story per new finding from the issue forms as sub-issues, sets no status, and records the run; a run with nothing new files nothing.`
  - `- Iteration 100 (#387), part 3: /nightmill:retro asks for the scope (code, ci or both) unless it is given, launches the new read-only retrospective agent on roles.retrospective.model (new keys roles.retrospective.model and .effort, and limits.turnsPerRole.retrospective, default 300) under the gate, the kill switch and gate.sh --started (the time limit of a run without an issue), and files its findings with retro.sh --file.`

## Pull requests

1. Due detection, its keys, the record, the status line and the driver's summary line (criteria 1, 2, 3, 4, 5, 6, 8)
2. Filing with retro.sh --file: the form, the concrete-finding rule, the duplicate search, the epic and stories (criteria 11, 12, 13, 14)
3. The retrospective agent, /nightmill:retro, its role keys and gate.sh --started; closes the issue (criteria 7, 9, 10)

## Risks

- **The record is per machine.** `ledger.tsv` lives under `worktrees.root`, outside the repository. A second machine
  counts from its own last `retro` line, or from the start. At worst a retrospective is due there too, and the
  duplicate search of decision 10 keeps a second run from filing the same stories. A shared record is Not done.
- **The listing is capped at 100 pull requests.** Merges older than the newest 100 count only through the ledger.
  With the default of 10 the due count always fits, so the trigger is not delayed, but a `since the start` count can
  be lower than the truth. Most listed pull requests are spec pull requests, so with `retro.afterStories` near or
  above 100 a count from the listing alone may never be reached; only the ledger's `free` lines can then reach it.
- **The check-run stamps are GitHub's.** A rerun job changes the rollup of the last commit, and queue time before a
  job starts is not counted. The median of 10 limits the effect of one odd run.
- **The concrete-finding rule is mechanical.** A backticked name does not make a criterion testable. The agent's
  instructions carry the real rule, and the maintainer still reviews every story before Ready.
- **A stop in the middle of filing** leaves an epic with some stories and no record. The next run files the rest,
  skips the filed ones as duplicates, and files a second epic. The stop line says how many were filed.
- **status.sh makes one more `gh pr list` call** in its text form, so `/status` takes a little longer. Its JSON and
  porcelain forms are unchanged.
- **Parts 1 and 3 change `.claude/` and `.github/` files** (`.claude/CLAUDE.md`, `.claude/nightmill.json`,
  `.github/ISSUE_TEMPLATE/nightmill-bug.yml`), which are never auto-merged; both parts already wait for the
  maintainer's merge for their story trigger, so nothing changes in practice. Part 2 touches neither folder.
- **A pointer ahead of its command.** Part 1's `retro: due` hint in `skills/status/SKILL.md` and the driver's
  `Retrospective:` line for exit 3 name `/nightmill:retro`, which exists only from part 3. A release cut between
  parts 1 and 3 ships a pointer to a missing command; the maintainer cuts no release until part 3 has merged.

## Size estimate

L, about 1500 changed lines over three pull requests:

- part 1, about 600: `retro.sh` 220, `retro.awk` 120, `status.sh` and `drive.sh` 30, schema, example and README 25,
  `smoke-retro.sh` and fixtures 180, the status and drive smoke tests 25;
- part 2, about 550: `retro.sh` 150, `retro.awk` 150, `smoke-retro.sh` and fixtures 250;
- part 3, about 350: the skill 120, the agent 60, `gate.sh` 25, `models.awk` 3, workflow skill 10, schema, example
  and README 40, lint and smoke tests 90.

## Not done

- No retrospective runs by itself: no schedule, no cron, no driver step, no SessionStart hint.
- No finding is fixed. The stories go through `/spec` and `/next`.
- Single pull requests are not reviewed (the code reviewer does that).
- No board status is set and no Area or Priority field is set. Backlog comes from the board's workflow, and the
  priority is the maintainer's.
- There is no cost limit for a retrospective: an interactive session reports no cost, and the driver never runs one.
- There is no record shared across machines and no GitHub-side record of the last retrospective.
- No `--json` or `--porcelain` key for the retrospective in `status.sh`, and no dashboard or slots-pane cell.
- No configurable window size: the 10 pull requests of the CI median and the cap of 10 findings are fixed here.
- The scope question of `/nightmill:retro` gets no new eval in `evals/`.
- No `/init` permission rule for `retro.sh`.
- No sub-issue link from the retrospective's epic to any other epic.
