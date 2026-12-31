# Iteration 154: plugin.json and the marketplace entry describe what the plugin ships today

Status: delivered in iteration 154 (#271)

Story #271, no epic (release preparation). The `description` of `.claude-plugin/plugin.json` and the two `description`
fields of `.claude-plugin/marketplace.json` still describe the first versions (a worker agent, the slot scripts). They
are rewritten to name the scope of version 1.6.0 as it is on `main`: the board-driven flow from spec to auto-merged pull
request, the role agents with their reviews, the slots, the guard and the deny rules, the unattended driver with its
limits, the history and the retrospectives, the optional companion and the one config file; the `keywords` of
`plugin.json` are widened to cover it. The name, the version and every other key stay as they are. The files that
change are `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no. The texts name the flow; they change nothing of it.
- *A new, renamed or removed config key*: no. `plugin.json` and `marketplace.json` are the plugin's manifest, not keys
  of `.claude/nightmill.json` or of `schema/nightmill.schema.json`.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) does not apply: no file under them
changes. No script changes, so no smoke step is added and no shell is concerned. A change to
`.claude-plugin/plugin.json` is a `shared` path of `tests/check.sh`, so the check runs in full, the release smoke tests
included.

## Facts this rests on

Read on this branch at 67fc5c3 on 2026-12-30.

- `plugin.json` holds the keys `name` (`nightmill`), `displayName`, `version` (`1.6.0`), `description`, `author`,
  `repository`, `license` and `keywords` (`workflow`, `github-projects`, `worktrees`, `spec-first`, `agents`), one key
  per line; `description` is one line.
- `marketplace.json` has a top-level `description` ("board-driven stories and bugs, a spec gate, worker slots") and one
  entry in `plugins` whose `description` lists the skills and ends with "the worker agent and the slot scripts".
- What ships, from the README's "What is in the plugin" and the sections it links: the skills `/spec`, `/next`, `/fix`,
  `/story`, `/nightmill:bug`, `/triage`, `/status`, `/models`, `/control`, `/retro`, `/check`, `/init` and the
  `workflow` rules; the agents `worker`, `tester`, `code-reviewer`, `spec-reviewer`, `retrospective` and the roles of
  `skills/workflow/roles.md` (implementer, fixer, spec writer among them); the guard hook (`scripts/guard.sh`) and the
  deny rules `/init` writes; the driver `scripts/drive.sh` with its time limit, cost limits, runs-without-progress stop
  and kill switch, and the workflow template that schedules it; `scripts/history.sh` and `scripts/stages.sh`; the
  slots pane, the dashboard page and the load controller; the optional companion in `companion/` (Python 3, SQLite);
  the one config file `.claude/nightmill.json` with its schema.
- `tests/lint.sh` reads the version from the line `"version": "X.Y.Z"` of `plugin.json` and compares it with the
  CHANGELOG and the README. `tests/test-docs-low-gaps.sh` fails when the text of `marketplace.json` does not name every
  skill but `workflow` as `/<name>` followed by a character that is not a letter, a digit or `-` (so `/bug` must appear
  as such: `/nightmill:bug` alone does not match). `tests/test-unattended-docs.sh` checks that `name` is `nightmill`.
  `tests/smoke-release.sh` requires that a release changes `plugin.json` by its version line only, which holds as long
  as `version` stays on its own line.
- `claude plugin validate . --strict` passes on this commit.
- The private word list `tests/forbidden-words.local.txt` is not in this checkout; the lint's word check runs where it
  is.

## Decisions

1. **The scope, as eleven pieces.** The scope the texts name is these pieces, in this order:
   (1) a lights-out development workflow for Claude Code; (2) a GitHub project board that takes stories and bugs;
   (3) a spec for each story before code; (4) role agents that write the tests and the code and review them;
   (5) permanent worktree slots; (6) an auto-merged pull request at the end; (7) a guard hook and deny rules;
   (8) an unattended driver within time and cost limits; (9) the history and retrospectives; (10) an optional companion;
   and, as an eleventh, every project value in one config file. Nothing that #551 or #733 plan (the engine, the runner,
   the event record, the lease, the app identity) is named. When `main` at build time removes one of these pieces, the
   text drops it; when `main` has gained a shipped piece that the README's "What is in the plugin" lists and none of
   these covers, the implementer adds it in the same style, and the pull request body names the change. With no such
   change the texts are the ones below, character for character.

2. **`plugin.json` `description`** (criterion 1). Exactly:

   `Lights-out development workflow for Claude Code: a GitHub project board takes stories and bugs from a spec through tests, code and reviews by role agents in permanent worktree slots to an auto-merged pull request. A guard hook and deny rules hold the rules, an unattended driver runs within time and cost limits, and history, retrospectives and an optional companion show how the work went. Every project value lives in one config file.`

   Rules: one line in the file, ASCII only, at most 450 characters, three sentences, the first of which names pieces
   1 to 6 and stands alone (a listing that cuts after it still says what the plugin does). It names every piece of
   decision 1.

3. **`marketplace.json`** (criterion 2). The entry's `description` (`plugins[0].description`), exactly:

   `Lights-out development workflow for Claude Code: a GitHub project board takes stories and bugs from a spec through tests, code and reviews by role agents in permanent worktree slots to an auto-merged pull request, held by a guard hook and deny rules, run unattended by a driver within time and cost limits, with history, retrospectives and an optional companion, and every project value in one config file. Skills: /spec, /next, /fix, /story, /nightmill:bug (bare /bug is Claude Code's own), /triage, /check, /init, /status, /models, /control, /retro.`

   The top-level `description`, exactly:

   `The nightmill plugin: a lights-out development workflow for Claude Code, from a GitHub project board of stories and bugs through specs, role agents and reviews to auto-merged pull requests.`

   "Agree" means: the entry's text names every piece of decision 1 with the same words as `plugin.json`, and the
   top-level text names pieces 1, 2, 3, 4 and 6 and nothing that `plugin.json` does not. Neither names "the worker
   agent" or "the slot scripts" as what the plugin is. The entry keeps naming every skill but `workflow` as `/<name>`,
   so `tests/test-docs-low-gaps.sh` passes unchanged. `name`, `owner`, `source` and `category` stay as they are.

4. **`keywords`** (criterion 3). Exactly, in this order:
   `["workflow", "github-projects", "spec-first", "agents", "test-first", "code-review", "worktrees", "auto-merge", "guardrails", "unattended", "retrospectives", "sqlite"]`.
   The five existing keywords are kept (a project or a search that finds the plugin by one still does). Rules: at most
   12, lowercase ASCII words joined by `-`, no duplicate. Each piece of decision 1 but piece 11 is covered by one:
   1 `workflow`, 2 `github-projects`, 3 `spec-first`, 4 `agents`, `test-first`, `code-review`, 5 `worktrees`,
   6 `auto-merge`, 7 `guardrails`, 8 `unattended`, 9 `retrospectives`, 10 `sqlite`. The array stays on one line.

5. **What stays** (criterion 4). In `plugin.json` only the lines of `description` and `keywords` change; `name`,
   `displayName`, `version`, `author`, `repository` and `license` keep their lines byte for byte, and the key order is
   unchanged. No check of `tests/lint.sh` or of a test it runs is changed.

6. **No new test.** A test that pins these texts would pin the wording, not the scope, and fail on every later change of
   the texts. Criteria 1 to 3 are checked by the code reviewer against decisions 1 to 4; criterion 4 by the existing
   checks. The tester writes no test for this story and says so.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The `description` in `.claude-plugin/plugin.json` names the plugin's scope as it is on `main` when the story is built | Decisions 1 and 2 |
| 2 | The two `description` fields in `.claude-plugin/marketplace.json` agree with it | Decision 3 |
| 3 | The `keywords` in `plugin.json` cover that scope | Decision 4 |
| 4 | `claude plugin validate . --strict` passes, and the version, the name and the lint's checks of `plugin.json` are unchanged | Decision 5; Tests |

## Tests

- Criterion 1: no new test (decision 6). The code reviewer checks the text against decision 2: each piece of decision 1
  named, at most 450 characters (`jq -r .description .claude-plugin/plugin.json | wc -c`, at most 451 with the newline),
  ASCII only, one line.
- Criterion 2: `tests/test-docs-low-gaps.sh` (run by the lint): the entry still names every skill as `/<name>`. The code
  reviewer checks the two texts against decision 3. `jq . .claude-plugin/marketplace.json` parses.
- Criterion 3: the code reviewer checks the array against decision 4; `jq '.keywords | length' .claude-plugin/plugin.json`
  prints at most 12 and `jq '.keywords | unique | length'` the same number.
- Criterion 4: `claude plugin validate . --strict` passes; `bash tests/check.sh` is green, which runs the lint's version
  check, `tests/test-unattended-docs.sh` (the name), and, because `plugin.json` is a `shared` path, the full check with
  `tests/smoke-release.sh`, `tests/test-release-resume.sh` and `tests/test-release-low-defects.sh`.
  `git diff main -- .claude-plugin/plugin.json` shows only the `description` and `keywords` lines, and
  `git diff main -- tests/` shows nothing.

No manual check (see Story trigger and manual check).

## Files touched

- `.claude-plugin/plugin.json`: the `description` line (decision 2) and the `keywords` line (decision 4).
- `.claude-plugin/marketplace.json`: the top-level `description` and `plugins[0].description` (decision 3).
- `CHANGELOG.md`: one bullet under `## Unreleased`, after the existing ones:

  `- Iteration 154 (#271): the description of plugin.json and the two of marketplace.json name what the plugin ships today (the board-driven flow from spec to auto-merged pull request, role agents with their reviews, slots, the guard and deny rules, the unattended driver with its limits, history, retrospectives and the optional companion), and the keywords cover it. The name and the version are unchanged.`

## Risks

- **The texts drift again.** Nothing pins them; the next story that ships a new piece does not update them by itself.
  Limited by the rule of decision 1 for this build only; a lasting pin is not asked for.
- **A listing cuts the text.** A plugin listing may show only the start of a long description. Limited by the first
  sentence of decision 2 standing alone.
- **The skill test.** Rewriting the entry can drop a `/<name>`; `tests/test-docs-low-gaps.sh` fails the lint then.
- **A release.** `release.sh` changes `plugin.json` by its version line; the `description` and `keywords` lines stay
  separate lines, so the release smoke test holds.

## Size estimate

S: about 6 changed lines (two in `plugin.json`, two in `marketplace.json`, one or two in `CHANGELOG.md`).

## Not done

- The version number (the release script sets it).
- The README's first lines and the social preview image.
- `displayName`, `author`, `repository`, `license`, the marketplace `name`, `owner` and `category`.
- No test that pins the texts (decision 6), and no check that the texts follow the README.
- Nothing of what #551 or #733 plan is named.
- No submission to a public marketplace.
