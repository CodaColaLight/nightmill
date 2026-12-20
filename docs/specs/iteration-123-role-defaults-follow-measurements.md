# Iteration 123: each role's default model and effort follow a recorded comparison on the same issues

Status: draft, awaiting approval (#550)

Story #550, the last story of epic #533 (reducing the tokens spent), after #534 (iteration 107, the token records). Each
of the eight roles has a default model in the schema, and none has a default effort. No one has measured whether a
cheaper model or a lower effort would give the same results. This iteration defines a recorded comparison, the file
`docs/comparisons/role-defaults.tsv` (decision 2). For each role, the file holds a base arm and the candidate arms
tried, each on the same issues, with the tokens, the fix rounds and the verdict per issue (decisions 1 and 3). The
rule for "no worse" and for too little data is made a command, `models.sh --compare <file> [--check]` (decisions 4
to 7). The command also applies the reviewer pairing to the defaults it proposes (decision 6). A lint section ties
the schema defaults, the agents' `model:` lines, the example config and the README table to what the command proposes
(decision 8). The work comes in two pull requests. Part 1 adds the command, the empty file, the lint section and the
"why" text. It changes no default, because with no trial every default stays. Part 2 records the trials that the
maintainer ran (decision 9) and changes the defaults that the command then proposes. Part 1 changes
`scripts/models.sh`, `scripts/lib/role-compare.awk` (new), `docs/comparisons/role-defaults.tsv` (new),
`schema/nightmill.schema.json` (descriptions only), `README.md`, `tests/smoke-models.sh`, `tests/lint.sh`,
`tests/check.sh` (two map lines), the fixtures under `tests/fixtures/models/compare/` (new) and `CHANGELOG.md`. Part 2
changes the rows of the `.tsv` file and, only for a role whose default the command changes, that role's schema default
and "why" sentence. It also changes the README row, `templates/nightmill.example.json`, the `model:` line of the
role's file under `agents/`, the defaults the tests name (`tests/lint.sh`, `tests/smoke-models.sh`,
`tests/smoke-validate.sh`, `tests/test-checkpoints.sh`) and `CHANGELOG.md`.

## Story trigger and manual check

**No story trigger.** Here is each of `escalation.storyTriggers` in turn:

- *A change to the status flow or who sets a status*: no. No status changes, and no rule changes who sets one. In the
  trial copy (decision 9), the maintainer alone sets Ready and Approved, as on this board.
- *A new, renamed or removed config key*: no. A changed `default` of the existing `roles.<role>.model` or
  `roles.<role>.effort` is not a new key. The key keeps its name, type, pattern and meaning, and a config that was
  valid stays valid. That is how this spec reads the trigger. A project that sets no role model will, in part 2, run
  a role on its new default after the upgrade. The CHANGELOG bullet of part 2 names every changed default, so the
  change can be read before an upgrade, and projects pin by version. `--compare` and `--check` are flags of a
  script. `docs/comparisons/role-defaults.tsv` is a file of this repository, not a config.
- *A change to the slot marker format*: no. No marker and no record line changes: `slot-N.json` and `ledger.tsv`
  stay as iteration 107 leaves them.

**Compatible** holds. No config key changes, and the previous version reads every config that this one reads. A
project's own `roles.<role>.model` and `.effort` win over any default, as today (criterion 5). **Config-driven**
holds. The defaults are the plugin's values and live in the schema. A project's values stay in
`.claude/nightmill.json`, and no script writes them. **Generic** holds. The rows name issue numbers, models and
efforts, nothing else.

**The manual check does not apply to part 1.** It changes no file under `skills`, `agents` or `hooks`. **It applies
to part 2 when part 2 changes a default of `tester`, `codeReviewer`, `specReviewer`, `worker` or `retrospective`**,
because those defaults are also the `model:` line of a file under `agents/` (the lint already ties them, `tests/lint.sh`
lines 550, 756, 809, 936 and 1029). The steps are under Tests.

**Shells.** Bash only (decision record 0004). No `.ps1` file is added or changed. `models.sh --compare` runs in
bash 3.2 with the BSD tools, in bash on Linux and in Git Bash. Its awk is POSIX and runs with `LC_ALL=C`. It uses no
associative array in bash and no `gensub`, `length(array)` or regex intervals in awk. A `\r` at the end of a line of
the file is removed. Smoke step: `tests/smoke-models.sh`, which `tests/check.sh` already maps from `scripts/models.*`.
The new map lines add `scripts/lib/role-compare.awk` to it, and add `docs/comparisons/*` to it and to `lint`.

## Facts this rests on

These facts were read on `6aea4e2` (branch `spec/123-role-defaults-follow-measurements`, equal to `main`) on
2026-12-19. Nothing was run against GitHub.

- **The defaults today** (`schema/nightmill.schema.json` lines 131 to 138): `specWriter`, `specReviewer`,
  `implementer`, `codeReviewer`, `fixer` and `retrospective` default to `opus`, `tester` to `sonnet` and `worker` to
  `haiku`. Every effort defaults to `""` (not set). The default ranking is `haiku < sonnet < opus < fable`. The issue
  says "five of the eight roles default to the strongest listed model", but six default to `opus`, and `fable` ranks
  above it (Left 2).
- **The pairing** (`scripts/lib/models.awk`, `prods`): `specReviewer` must rank at least as high as `specWriter`, and
  `codeReviewer` at least as high as `implementer` and `fixer`, by the effective ranking. Effort is never compared
  (iteration 77). The validator checks the same pairs on the effective models, so it also checks the schema defaults
  when a config sets no role.
- **This project's own setting** (`.claude/nightmill.json` lines 52 to 61) names every role's model explicitly, with
  the values of today's defaults, and no effort. So a changed default never changes what this repository's own runs
  use.
- **What the record holds** (`<worktrees.root>/.slots/ledger.tsv` of this project): 584 lines, of them 128 `launch`
  lines from 2026-12-09 to 2026-12-19, for 13 issues (#540 to #550, #587, #588). There are no `run` and no `tokens`
  lines: no driver run happened in that time. The launches by role, model and tokens:

  | role | model | launches | with tokens |
  |---|---|---|---|
  | specWriter | opus | 28 | 6 |
  | specReviewer | opus | 26 | 0 |
  | tester | sonnet | 21 | 6 |
  | implementer | opus | 41 | 18 |
  | codeReviewer | opus | 10 | 6 |
  | fixer | opus | 2 | 2 |

  So every launch ran on its role's default model, and `worker` and `retrospective` have no launch at all. **No arm
  other than the default exists for any role, so no comparison can be made from the record today.** Field 3 of every
  `launch` line is empty (no driver step). Iteration 107 decision 7 therefore leaves all 127 out of the role rows of
  `history.sh` and counts them only in its note. `history.sh --compare` finds no issue either, because a period's
  issues are those of `usage` lines.
- **The implementer's launches** (iteration 122). `roles.implementer.criteriaPerLaunch` (default 1, at most 6) sets
  how many criteria one implementer launch makes, so it changes the implementer's tokens per issue as much as a model
  can. The pull request body counts the launches from the `implementer-launch` entries of the results file.
- **What the record does not hold.** A `launch` line has no effort field (iteration 107 decision 4, 11 fields). A
  `step` line names the role that reported but not its model. No line holds a verdict: `Criteria met: <k> of <n>`
  and `Verdict: reproduced <...>, fixed <...>` are only in the pull request bodies (`scripts/verdict.sh`). The fix
  rounds are in the step names. `history.awk` counts `fix-round-<k>`, `dispute-<k>` and `test-finding-<k>` only for
  a take with a `code-review` step, so a spec take's rounds (`fix-round-<k>` reported by `specWriter`) are in the
  record but not in the history.
- **The eval suite** (`evals/`, iteration 98) has three cases, and each one checks that a skill stops without a
  board. `claude plugin eval` (2.1.340) has `--model`, which overrides the model of every case's session, but it has
  no effort flag. A case cannot reach a board. So the eval suite can neither run a role on the work of a real issue
  nor vary effort (decision 1).
- **A role's prompt is a file** (iteration 121). `scripts/prompt.sh --template` writes the prompt of a launch to
  `<git-path>/nightmill/prompt-<issue>-<template>.md`, and a later launch of the same template replaces it. This is
  what makes a reviewer's launch repeatable on the same input (decision 9).

## Decisions

**1. What "the same issues" is: a trial.** A *trial* of a role compares arms. An *arm* is a pair of model and effort.
The *base* arm is the role's default when the trial runs. Each *candidate* arm changes the model, the effort or both.
All the arms of a trial work on the same issues, delivered issues of this repository, copied into a *trial copy*
(decision 9). Each arm starts from the same commit and the same issue text, so the arms differ in nothing but that
one role's arm. The eval suite is not the means: it cannot reach a board, cannot vary effort, and runs no review or
fix round (Facts). Production periods (`history.sh --compare`) are not the means either, because their issues differ
from period to period, and the story asks for the same issues.

**2. The recorded comparison: `docs/comparisons/role-defaults.tsv`.** The file has LF line ends (a trailing `\r` is
removed) and tab-separated fields. Empty lines and lines that begin with `#` are skipped; part 2 uses them to name the
trial copy and the dates. The first other line is exactly the header
`role	trial	arm	model	effort	issue	tokens	fixRounds	verdict`. Every further line has 9 fields:

| # | Field | Form |
|---|---|---|
| 1 | role | one of the eight roles |
| 2 | trial | `^[a-z0-9][a-z0-9-]{0,39}$`, the trial's name |
| 3 | arm | `base` or `candidate` |
| 4 | model | `haiku`, `sonnet`, `opus` or `fable` |
| 5 | effort | `-` (not set), `low`, `medium`, `high`, `xhigh` or `max` |
| 6 | issue | `^[1-9][0-9]{0,8}$`: the issue of this repository the trial's issue copies; for `retrospective` the pull request whose merge commit the review ran on |
| 7 | tokens | `^[0-9]{1,15}$` or `?` (not reported, decision 3) |
| 8 | fixRounds | `^[0-9]{1,4}$` for `specWriter`, `tester`, `implementer` and `fixer`; `-` for the other four |
| 9 | verdict | `full`, `partial` or `none` (decision 3) |

A line is malformed when any of these holds: its fields do not match the table, it is a second row for the same role,
trial, model, effort and issue, its `(role, trial)` has more than one `(model, effort)` marked `base`, or a candidate
`(model, effort)` equals the base's. On a malformed line, `models.sh --compare` prints
`models.sh: <file> line <l>: <reason>` on stderr and exits 2. The reasons are `not 9 fields`,
`bad <field name>`, `repeated row`, `two base arms in <trial>` and `candidate equals the base in <trial>`. A file
without the header gives line 1 and `no header`. Part 1 commits the file with two comment lines and the header only.

**3. What each role's numbers are.** All the numbers of a row come from the trial copy's run of that arm on that issue.

- *tokens*: the sum of field 8 of the role's `launch` lines for the issue in the arm's run, read from the trial copy's
  record. It is `?` when any of them is empty; iteration 107's rule is that a value not given is never 0. In a driver
  run (`/next`, `/fix all`) this is the role row of `history.sh --run <stamp>`. For `/spec` and for the reviewers'
  repeats (decision 9), which run outside the driver, it is the same sum over the `launch` lines of the arm's window.
- *fixRounds*:
  - `specWriter`: the highest `k` of the `fix-round-<k>` steps of the spec take, 0 when there is none.
  - `tester`: the highest `k` of `dispute-<k>` and `test-finding-<k>`, 0 when there is none.
  - `implementer` and `fixer`: the `rounds` of the issue in `history.sh --run <stamp>` (iteration 54 decision 4).
  - The other four: `-`.
- *verdict*, with the order `full` > `partial` > `none`:

| Role | full | partial | none |
|---|---|---|---|
| specWriter | spec pull request opened, no open blocking finding after the rounds | opened with an open blocking finding | no spec pull request |
| specReviewer, codeReviewer | raised every blocking finding the base arm raised on the same input (decision 9) | raised some of them | raised none of them while the base raised at least one |
| tester | `Criteria met: <n> of <n>` and no tester file revised after a dispute | met with a revised file, or `<k> of <n>` with `k` < `n` | no pull request |
| implementer | `Criteria met: <n> of <n>` | `<k> of <n>`, `k` < `n` | no pull request |
| fixer | `Verdict: reproduced yes, fixed verified` | `fixed partial` | `fixed failed`, or no pull request |
| worker | the issue's run ended with a `done` step | - | the run stopped on a worker job |
| retrospective | reported every finding of the base arm that `retro.sh --file` filed | some of them | none of them while the base had one |

The reviewers' and the retrospective's verdicts are the maintainer's reading of two reports (Left 3). The other
verdicts are lines a script printed.

**4. "No worse": the rule `models.sh --compare` applies.** For each role, trial and candidate, the *shared issues*
are those that have a row in the base arm and a row in the candidate. Let `n` be their number. The result is the
first of these that holds:

1. `n` < 5: `too little data (<n> issues)`.
2. On one shared issue or more, the candidate's verdict is below the base's: `worse: verdict on #<i>[, #<j>]...`,
   naming the issues in ascending order.
3. The role's fixRounds are numbers, and their sum over the shared issues is higher for the candidate:
   `worse: fix rounds <c> against <b>`.
4. Otherwise: `no worse`.

The minimum of 5 issues was chosen because, at one run per arm and issue, 1 or 2 issues say nothing about a model.
Five is the count a trial can afford, at about 2 to 3 runs per evening on the trial copy. Tokens never make a
candidate worse; they decide among the arms that are no worse (decision 5). The "tokens/issue" of an arm is the sum
of its tokens over the shared issues where both arms give a number, divided by the number of such issues, printed
whole (`int(x + 0.5)`). It is `?` when there is no such issue.

**5. The default the comparison gives.** For each role, the comparison uses the role's last trial in the order of
the file (the trial of its last row). The default is taken from the base arm and that trial's `no worse`
candidates:

1. The lowest rank of the model, by the default ranking of the schema (never a project's ranking: the defaults are
   the plugin's).
2. Among arms of that rank, the fewest tokens/issue. A number wins over `?`.
3. If still tied, the base arm.

A role with no row gets the schema default, with the reason `not compared yet`. Candidates are cheaper on purpose
(Not done: no candidate ranks above the base).

**6. The pairing holds for the defaults.** The producers' defaults (`specWriter`, `implementer`, `fixer`) are taken
first. A reviewer's default is then the arm chosen by decision 5 among only those of its arms whose model ranks at
least as high as every producer it reviews. When decision 5's first choice was skipped for this reason, the reason
gains ` (the pairing with <producer>[, <producer>])`, unless the base is kept and every no-worse candidate was left
out by the pairing: then the reason is `kept in <trial>: a candidate was no worse on <n> issues, but it would rank
below <producer>[, <producer>] (the reviewer pairing)`, with no suffix. If no arm of the reviewer holds the pairing, the command prints
`pairings: <reviewer> below <producer>` and `--check` fails. Otherwise it prints `pairings: ok`. Decision 5 only
lowers a producer, and today's base reviewers hold the pairing, so this happens only when a trial's base was not the
default. The validator's pairing check of the effective models (Facts) stays as it is, and with no role in the config
it checks the new defaults.

**7. The command: `models.sh --compare <file> [--check] [--schema <path>]`.**

- Usage line: `usage: models.sh [--config path] [--schema path] | --compare <file> [--check] [--schema path]`.
  `--compare` together with `--config`, `--check` without `--compare`, and either flag given twice are usage errors
  (exit 2). `--compare` reads no config, because a project's setting has no part in the defaults, so it also runs
  outside a checkout. It writes nothing.
- The work is in `scripts/lib/role-compare.awk`, run with `lib/json.awk` for the schema, as `models.awk` is.
  `models.sh` without `--compare` behaves exactly as today.
- Text, on stdout:

```
comparison: docs/comparisons/role-defaults.tsv, 20 rows, 1 trials
role           trial         arm        model   effort  issues  tokens/issue  fixRounds  verdicts  result
implementer    t-next-1      base       opus    -            5        120000          4  5/0/0     base
implementer    t-next-1      candidate  sonnet  -            5         90000          4  5/0/0     no worse
implementer    t-next-1      candidate  opus    low          5        100000          6  4/1/0     worse: verdict on #544

defaults:
specWriter     opus    -       not compared yet
implementer    sonnet  -       changed in t-next-1: no worse than opus - on 5 issues
...
pairings: ok
```

  The first line is `comparison: <file as given>, <r> rows, <t> trials`. The arm rows use
  `printf '%-14s %-13s %-10s %-7s %-7s %6s %13s %10s  %-8s  %s\n'`. They are ordered by the role's place in the
  role list of `models.awk`, then by the trial's first appearance, then base first, then the candidates in order of
  first appearance. `issues` is `n` (the base row shows its own count of issues). `fixRounds` is the sum over the
  shared issues, or `-`. `verdicts` is `<full>/<partial>/<none>` over the shared issues. A file with no row prints
  neither the header nor any arm row. The `defaults:` rows use `printf '%-14s %-7s %-7s %s\n'`, one per role in the
  same order, and print the reason. The reasons:
  - `not compared yet`
  - `kept in <trial>: no candidate is no worse on 5 issues or more`
  - `kept in <trial>: the base has the fewest tokens of its rank`
  - `changed in <trial>: no worse than <base model> <base effort> on <n> issues`
  - `kept in <trial>: a candidate was no worse on <n> issues, but it would rank below <producer>[, <producer>] (the reviewer pairing)`
  The first four can carry the pairing suffix of decision 6; the last one is decision 6's own.
- `--check` compares each role's schema default with the default the comparison gives. The schema's effort `""` is
  `-`. For each role where they differ, it prints
  `models.sh: roles.<role>: the schema default is <m> <e>, the comparison gives <m'> <e'>` on stderr. It exits 1
  when any role differs or the pairing does not hold, and 0 otherwise. Without `--check`, the exit code is 0 after
  printing.
- A missing or unreadable file prints `models.sh: cannot read comparison: <file>` and exits 2.

**8. The defaults are shown with their reason, in one form.** Each `roles.<role>` description in the schema ends with
the sentence `Its default: <reason> (docs/comparisons/role-defaults.tsv).`, where `<reason>` is the role's reason
from decision 7. The README table of **Agent roles and models** gains a last column `Why`, whose cell is the same
reason. The lint section `== the role defaults follow the comparison` runs
`bash scripts/models.sh --compare docs/comparisons/role-defaults.tsv --check` and fails on an exit other than 0. It
also checks, per role, that:

- the README row's `Default model` and `Default effort` cells (`not set` for `-`) equal the schema default;
- the `Why` cell and the schema sentence equal the reason printed;
- `templates/nightmill.example.json` has the default model and effort (`""` for not set).

The existing ties of `agents/*.md` `model:` to the schema stay as they are. So a default can only change together
with a comparison that gives it (criterion 2).

**9. How a trial runs (part 2; the maintainer's runs, read by the agent).**

- **The trial copy.** The maintainer makes a private repository and board with `/nightmill:init`, outside this
  repository. Its `.claude/nightmill.json` names every role's model and effort explicitly, so that an arm is a
  config change. It sets no `roles.implementer.criteriaPerLaunch`, so every arm of every trial runs at its default 1
  and the implementer's tokens differ only by the arm. It also holds copies of the trial issues as they stood when they
  were delivered. The agent neither
  creates it nor spends its tokens: both are outward-facing and cost money (Left 1).
- **The trial sets.** `specWriter` and `specReviewer`: 5 stories, from Ready. `tester`, `implementer` and
  `codeReviewer`: 5 stories, from Approved, with the spec as approved. `fixer`: 5 bugs, from Ready. `worker`: the
  runs of the `implementer` trial. `retrospective`: 5 merge commits of `main`.
- **The arms.** Each trial is the base plus two candidates: the next lower model in the default ranking with effort
  not set (`sonnet` for an `opus` role, `haiku` for `tester`), and the base model with effort `low`. `worker` has no
  lower model, so its only candidate is `haiku low`.
- **Producers** (`specWriter`, `tester`, `implementer`, `fixer`, `worker`): per arm, the trial copy is reset to the
  same commit, and the maintainer puts the issues back at Ready or Approved. Then `drive.sh` runs `/next` and
  `/fix all`, or `/spec <n>` runs by hand. Each arm differs from the base only in the one role.
- **Reviewers** (`specReviewer`, `codeReviewer`, `retrospective`): the same input is repeated, not regenerated.
  After the base run, the prompt file of the role's first launch on the issue
  (`<git-path>/nightmill/prompt-<issue>-<template>.md`, iteration 121) is copied aside. Each candidate is launched on
  it at the same commit, and its launch is recorded with `gate.sh --issue <n> --role <role> --model <m> --tokens <t>
  --ms <d>` (iteration 107). The verdict compares its blocking findings with the base's (decision 3).
- **Recording.** Part 2's rows are copied from the trial copy's record, from `history.sh --run`, and from the pull
  request bodies, with the comment lines naming the trial copy and the dates. Then `models.sh --compare` is run, and
  the defaults it gives are written where decision 8 says. A role whose trial is too small or worse keeps its
  default and gets its reason.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | For each role a comparison on the same issues is recorded: tokens, fix rounds and the verdict per model and effort tried | Decisions 1, 2, 3 and 9 (the rows in part 2) |
| 2 | A default changes only where the comparison shows no worse results | Decisions 4, 5, 7 (`--check`) and 8 (the lint), all in part 1; part 2 changes defaults only through them |
| 3 | The reviewer pairing rule still holds for the defaults | Decision 6 |
| 4 | The README table and the schema show the new defaults and the reason | Decision 8 (the text in part 1, the new defaults in part 2) |
| 5 | A project's own setting is not changed | Decision 7 (`--compare` reads no config and writes nothing); Story trigger (**Compatible**) |

## Tests

These are bash only. The behaviour cases are in `tests/smoke-models.sh` and run `scripts/models.sh` on fixtures under
`tests/fixtures/models/compare/` (iteration 98: by running the script, not by reading words). Each fixture's
expected stdout is a file beside it, `<name>.want`.

- **Criterion 1**, the format (decision 2):
  - `empty.tsv` (comments and the header) prints `comparison: <path>, 0 rows, 0 trials`, eight `not compared yet`
    rows and `pairings: ok`, and exits 0.
  - Each malformed case exits 2 with its line and reason exactly and prints nothing on stdout: 8 fields, a role
    `nobody`, a trial `T1`, an arm `other`, a model `claude-x`, an effort `none`, an issue `0`, tokens `1.5`,
    fixRounds `-` for `implementer`, fixRounds `2` for `codeReviewer`, verdict `ok`, a repeated row, two base arms,
    a candidate equal to the base, no header, and a `\r` at a line's end (accepted, not malformed).
  - After part 2, `bash scripts/models.sh --compare docs/comparisons/role-defaults.tsv` exits 0 and shows each of the
    eight roles with at least one trial. That assertion is added to the lint section in part 2.
- **Criterion 2**, the rule (decisions 4, 5 and 7):
  - `nowors.tsv`: `implementer`, base `opus -` and candidate `sonnet -` on the same 5 issues, all `full`, rounds
    equal. It prints `no worse` and the default `sonnet -` with the `changed in` reason. `--check` with the real
    schema exits 1 with the line of decision 7. `--check --schema <fixture schema with implementer sonnet>` exits 0.
  - `four.tsv`: 4 shared issues give `too little data (4 issues)`. The default stays `opus -`, with the reason
    `kept in <trial>: no candidate is no worse on 5 issues or more`.
  - `worse-verdict.tsv`: one `partial` against `full` gives `worse: verdict on #544`.
  - `worse-rounds.tsv`: sums 6 against 4 give `worse: fix rounds 6 against 4`.
  - `tokens.tsv`: candidates `opus low` and `opus medium`, both no worse, with fewer and more tokens than the base.
    It gives the default `opus low`. With the base cheapest, the reason is `the base has the fewest tokens of its
    rank`. With every token `?`, the base wins.
  - `last-trial.tsv`: two trials of one role. Only the later one decides.
  - `--compare` with `--config`, `--check` alone, or `--compare` given twice exits 2 with the usage line. Without
    `--compare`, every existing case of `smoke-models.sh` passes unchanged.
  - Lint: `== the role defaults follow the comparison` fails on a scratch copy whose schema default of
    `implementer` is `sonnet` with `empty.tsv`, whose README `Why` cell differs, or whose example names another model.
    The lint runs on scratch copies, as `test-evals.sh` does.
- **Criterion 3**, the pairing (decision 6):
  - `pair-held.tsv`: `codeReviewer`'s candidate `sonnet -` is no worse, but `implementer` and `fixer` stay `opus`. The
    `codeReviewer` default stays `opus -`, with the reason `kept in t-cr: a candidate was no worse on 5 issues, but it
    would rank below implementer, fixer (the reviewer pairing)`, and the run prints
    `pairings: ok`.
  - `pair-both.tsv`: `implementer`, `fixer` and `codeReviewer` all have `sonnet -` no worse. All three get `sonnet`,
    and the run prints `pairings: ok`.
  - `pair-broken.tsv`: a trial whose `codeReviewer` arms are all `sonnet` while `implementer` stays `opus` prints
    `pairings: codeReviewer below implementer`, and `--check` exits 1.
  - `validate-config.sh` on a config with no `roles` and no `models` reports no pairing finding against the schema
    of the checkout. This holds in part 1 and, with the new defaults, in part 2.
- **Criterion 4**, the reason shown (decision 8): the lint section above checks that the README table, the schema
  sentence and the example agree with the command, on this repository. The failing scratch copies show that the check
  bites.
- **Criterion 5**, the project's setting:
  - `--compare` run with a `.claude/nightmill.json` in the folder: the file's bytes and the `git status --porcelain`
    of the checkout are the same before and after, and the stdout is the same as with no config there.
  - `models.sh --config <a config with roles.implementer.model opus> --schema <fixture schema with implementer
    sonnet>` prints `implementer ... opus  config`: the project's value wins over a changed default, as today.

**The manual check** applies to part 2 only, when it changes a default that is an agent's `model:` line. Run
`claude --plugin-dir <this checkout>` in a throwaway project without `roles` in its config, and run `/nightmill:models`:
every row shows the new default and `default`. Then, for each changed agent, run one skill that launches it (`/spec`
for `specReviewer`, `/next` for `tester` and `codeReviewer`, `/retro` for `retrospective`, any for `worker`). The
launch must name the new model, and its `launch` line must carry it in field 6.

## Files touched

Part 1:

- `scripts/models.sh`: the `--compare`, `--check` flags and the usage line, the call of the new awk, and the header.
- `scripts/lib/role-compare.awk` (new): decisions 2 and 4 to 7.
- `docs/comparisons/role-defaults.tsv` (new): two comment lines (what the file is, and that the rules are in this
  spec) and the header.
- `schema/nightmill.schema.json`: the last sentence of each `roles.<role>` description (decision 8). No default and no
  key changes.
- `README.md`, **Agent roles and models**: the `Why` column, and a paragraph that names the file, the command and the
  rule ("a default changes only when `models.sh --compare` gives it"). The script table's `models.sh` row names
  `--compare`.
- `tests/smoke-models.sh`: the cases of criteria 1, 2, 3 and 5.
- `tests/fixtures/models/compare/`: the `.tsv` fixtures, their `.want` files and the fixture schemas.
- `tests/lint.sh`: the section of decision 8.
- `tests/check.sh`: `map scripts/lib/role-compare.awk smoke-models.sh` and `map docs/comparisons/* lint,smoke-models.sh`.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 123, part 1 (#550): a role's default model and effort now follow a recorded comparison, docs/comparisons/role-defaults.tsv (the base and the candidate arms of each role on the same issues, with tokens, fix rounds and verdict per issue); models.sh --compare <file> [--check] applies the rule (no worse on at least 5 issues, the cheapest such arm, the reviewer pairing kept), and the lint ties the schema, the README and the example to it. No default changes yet: no role has been compared.`

Part 2:

- `docs/comparisons/role-defaults.tsv`: the rows of the trials (decision 9).
- For each role whose default the command changes: its schema `default`, the schema and README reason, the README
  row, `templates/nightmill.example.json`, `agents/<role>.md` `model:` where the role has an agent file, and every
  test that names the old default:
  - `tests/lint.sh`: `role_defaults` (line 432) and, for `retrospective`, the literal `opus` of line 755;
  - `tests/smoke-models.sh`: `DEF_ROWS` (lines 77 to 78), the literal table (lines 91 to 98) and the example's role
    lines it edits (`SW`, `SR`, `CR`, lines 85 to 86);
  - `tests/smoke-validate.sh` and `tests/test-checkpoints.sh`: the example's role lines their `edit` and `sed` calls
    match (lines 137, 153, 155, 164 to 165 and 187; lines 345 and 350), so that each still matches the example.

  Every other role changes only in its reason.
- `CHANGELOG.md`, under `Unreleased`:
  `- Iteration 123, part 2 (#550): the comparison of every role is recorded in docs/comparisons/role-defaults.tsv; the defaults change to <role> <model> <effort>, ... (each no worse on its trial's issues); a project that sets roles.<role>.model or .effort keeps its own value.` The list names
  each changed default. If none changes, the bullet says `no default changes`.

## Pull requests

1. The comparison's format, `models.sh --compare`, the lint tie and the reasons, with no default changed; `Part of #550`, the story stays In progress (decision 0005) (criteria 2, 3, 5)
2. The trials recorded and the defaults they give; `Closes #550` (criteria 1, 4)

## Risks

- **Noise.** One run per arm and issue on 5 issues can make a candidate look no worse by luck. The verdict must hold
  on every issue, and the rounds are summed rather than averaged away. A default that turns out worse in use is
  changed back by a later trial, through the same file.
- **Rank is not price.** A cheaper model that uses many more tokens can cost more. Tokens decide only within a rank
  (decision 5). The tokens/issue column shows the difference, and the maintainer can reject part 2 on it.
- **The maintainer's readings** (the reviewers' and the retrospective's verdicts) are judgements. The rows say which
  issues they cover, so they can be checked again.
- **The trial copy drifts.** Issues copied from a later commit, or a plugin version that changes between arms, break
  "the same issues". The comment lines of the file name the commit and the plugin version of each trial.
- **Part 2 waits on data** that only the maintainer's runs produce (Left 1). Until then, part 1 holds every default
  where it is.

## Size estimate

Part 1 is L, about 470 lines: 25 in `models.sh`, 190 in `role-compare.awk`, 10 in the schema, 20 in the README, 45 in
`lint.sh`, 110 in `smoke-models.sh`, about 70 fixture lines, 2 in `check.sh` and 1 in the changelog. Part 2 is S to M:
about 40 rows, plus about 10 lines per changed default. This is why there are two pull requests.

## Not done

- No candidate ranks above the base. The story asks for the cheapest arm that keeps the results, and `fable` is not
  tried.
- No new role, no other vendor's model, and no change to a rule of a skill or to the pairing rule itself.
- No effort field in the record. An arm's effort is the trial copy's config, which is fixed per arm (decision 9).
- No command that writes the rows. Part 2 copies them from the trial copy's record, from `history.sh` and from the
  pull request bodies.
- No new eval case. The eval suite cannot reach a board or vary effort (Facts).
- No trial of `roles.implementer.criteriaPerLaunch` and no change of its default; every arm runs at 1 (decision 9).
- No default for the `session` row of `models.sh`; it is not a role, and its model is the session's own (iteration 108).
- No project config is touched. This repository's own `.claude/nightmill.json` keeps its explicit models.
- No PowerShell file.

## Left

1. **No comparison data exists, and the agent cannot make it.** All 128 recorded launches ran on the defaults
   (Facts). Decision 9 needs a private trial repository and board, and runs that cost tokens. Both are
   outward-facing and cost money, so they are for the maintainer to set up and start. Part 1 can be implemented now.
   Part 2, and with it criteria 1 and 4, waits until the trial copy's record and its pull requests can be read. When
   part 2 is taken, the maintainer names the trial copy's path in the issue.
2. **The issue says five roles default to "the strongest listed model".** Six default to `opus`, and `fable` ranks
   above `opus`. This spec reads the sentence as "the strongest model any role uses" and compares all eight roles. It
   does not try `fable`.
3. **The reviewers' and the retrospective's verdicts are judged by the maintainer** (decision 3), not computed. A
   reviewer's quality is whether it finds the real blocking problems, and no line in the record says that. If the
   maintainer wants these roles kept out of the comparison, their defaults stay, with `not compared yet`.
4. **The minimum of 5 shared issues** (decision 4) is a choice; the maintainer confirms it or approves another number.
5. **The two candidate arms per role** (the next lower model, and the base model at `low`; decision 9) are a choice.
6. **The last trial of a role decides** (decision 5), not all its trials together; a choice to confirm.
7. **Rank before tokens** (decision 5): a lower-ranked model wins even when it spends more tokens; a choice to confirm.
8. **Changing a default as a story trigger.** This spec reads a changed default of an existing key as no trigger
   (Story trigger). If the maintainer reads it as one, part 2 is opened without `--auto` and merged by hand.
