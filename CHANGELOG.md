# Changelog

## Unreleased

- Iteration 158 (#169): /init proposes two more settings lines: Secret reads, four Read deny rules for the gh configuration folder and .env files in .claude/settings.json, and Sandbox, Claude Code's sandbox in .claude/settings.local.json with a network allowlist of the git host and the detected package registries, no unsandboxed commands, and gh, the git network commands and nightmill's scripts excluded (macOS, and Linux with bubblewrap and socat; not offered on Windows). Its report names the kind and source of the login's token and recommends one that reaches only the repository and its board. The README's "What is enforced" says what these hold and what they do not.
- Iteration 157 (#735), part 1: schema/events.json lists every kind of event of the slots' record with its fields and carries the version 2; scripts/event.sh --append writes an event, with its run and issue, to <worktrees.root>/.slots/events.tsv and its unchanged line to ledger.tsv, refusing an event the schema does not know, and --read reads both files back, the previous version's lines included; companion/events.py does the same for the companion. Nothing calls them yet. No config key.
- Iteration 156, part 1 of 2 (#734): scripts/run.sh runs a command in a checkout through the runner of the new keys runner.kind, runner.tool, runner.image and runner.hosts. With runner.kind container it runs in a Docker or Podman container that sees only the checkout (with a throwaway copy of its git data), gets no token, no gh configuration and no other variable of the machine, and reaches only the hosts of runner.hosts through a filtering proxy; a runner that cannot start prints one runner: cannot start: line and exits 125. The README says what a second runner has to implement. Part 2 sends the check, the warm-up and the roles' test commands through it; without a runner nothing changes.
- Iteration 155 (#275): Spec review means that the spec pull request is merged into the base branch and its checks passed. step.sh sets it only then (approval.sh --landed, the check --by-rule shares), so /spec leaves a red, open or held-back spec at Spec; a story an earlier version left at Spec review goes back to Spec when its spec has not landed; /next refuses any approval of a spec that has not landed; the README, the workflow and spec skills and the companion's page say the same, and decision record 0014 records it.
- Iteration 154 (#271): the description in plugin.json and the two descriptions in marketplace.json name what the plugin ships today (the board flow, the role agents, the slots, the guard, the driver, the history, the optional companion), and the keywords of plugin.json cover it; name, version and every other key are unchanged.
- Iteration 153 (#552): decision record 0013 splits the steps of a story, a bug and a spec between an engine (code) and the roles (one bounded call each), says how /next, /fix, /spec and the driver start it and what the guard, the gate and the limits protect then, and names its language (Python 3.9, standard library; amends 0004 and 0011), its four interfaces (Tracker, Runner, Store, Launcher) and its folder engine/. The flow, the gates and who sets Ready and Approved do not change. Nothing of the engine is built yet.
- Iteration 152 (#173): a project can keep one short standards file per area in docs/standards (new key iterations.standardsDir; "" switches it off). /spec, /next and /fix put the files of the issue's areas, read from the base branch, into every role's prompt, at most 100 lines and 8000 bytes of each; a reviewer reports a departure as an advisory finding. /init can draft the files from the code. A missing file is not an error, and without one the prompts are unchanged.

## 1.6.0 (2026-12-30)

- Iteration 139 (#519): decision record 0011 lets an optional companion in the folder companion/ use Python 3 (standard library only) and SQLite; no skill, hook or script may need it, and a project that never starts it sees no change. The invariant Bash only names the exception, and the lint now fails on a script in any other language outside that folder. Nothing of the companion is built yet.
- Iteration 140 (#520): the optional companion keeps a local copy of the board's items, the slots' record and the slot markers in one SQLite file (.git/nightmill/state.db). python3 "<plugin>/companion" sync refreshes it once, sync --watch every companion.syncSeconds seconds (default 300), and the driver once after every step when the file exists. New keys companion.database and companion.syncSeconds. It needs Python 3.9 or later; a project that never starts it sees no change.
- Iteration 141 (#521): an issue can say what it depends on, with a line "Depends on: #12, #14" in its body or with GitHub's "blocked by" relation. /spec, /next, /fix and the driver do not start it before those issues are Done and name the ones still open; a named issue is refused with the same line. A missing issue and a circle of dependencies are reported and hold the issue too. /nightmill:status shows "waits for #12 (In progress)" in the Flag column. An issue without dependencies is picked as before, with one more GitHub call per pick.
- Iteration 142 (#522): a project can turn the maintainer's approval of specs off: with the new key approval.required false on the base branch (default true), scripts/approval.sh --by-rule, which /spec runs at its stop, sets Approved for every story whose spec is reviewed with 0 blocking findings, merged with green checks and says "Story trigger: none.", adds the label approval-off and comments; every other story still waits for the maintainer. /next checks the conditions again, and refuses such a story when approval is on again. Ready stays the maintainer's, and the guard and step.sh refuse what they refused. docs/decisions/0012 amends who sets Approved. An existing project needs the label approval-off (/init again).
- Iteration 143 (#523): a reported step says which criterion and which round is in flight (slot.sh --report and step.sh take --issue, --criterion and --round, which the skills and the role prompts pass), and the page of history.sh --html gets a timeline per issue: takes, steps, launches with model, turns and time, headless runs with their cost, and freeings, with the time between them. The slot marker is unchanged; a bad value never makes a report fail.
- Iteration 144 (#524): with the optional companion, the maintainer can queue Approved stories and Ready bugs (python3 "<plugin>/companion" queue add, move, remove, list), and the driver takes the first queued issue that can start. A skipped entry stays queued and the summary says why; once a run has had a queue, a tie of priorities no longer ends it. pick.sh --all also works for next. With an empty queue, or without the companion, the driver picks by priority as before.
- Iteration 145 (#525): the optional companion serves a page: python3 "<plugin>/companion" serve prints an address on this machine (127.0.0.1) where the open issues and their dependencies are drawn as a graph, the queue is listed with the reason an entry would be skipped, and each task shows its status and step, its slot and agent, its fix and check rounds, its cost and its minutes of the limit; a limit that is used up is marked. The page reads only the companion's database, so loading it makes no GitHub call, and it shows when the last sync ran or failed. companion sync now also copies the dependencies. The page changes nothing.
- Iteration 146 (#526): the driver can write specs: with the optional companion the maintainer queues Ready stories with python3 "<plugin>/companion" spec-queue add, move, remove and list, and the driver runs /nightmill:spec <n> for the first one that waits for no other issue, after the queue of Approved stories and Ready bugs and before the work picked by priority. The step has the gate, the kill switch, the turns and the budget of one issue, and its cost counts for that issue. An entry leaves when its story is at Spec review or later. The summary lists the specs written and the stories that wait for approval. pick.sh --all also works for spec. Without an entry in the spec queue the driver starts no spec, as before.
- Iteration 147 (#527): the maintainer can order the driver's queue on the companion's page: each queued issue has the buttons Up, Down and Remove, each open issue that may be queued has Add, and every other one shows why it may not. An entry that stands before an issue it depends on gets a warning, and the driver still passes over it. A change counts at the driver's next pick and never interrupts a step. The page changes the queue only, never a status, a label or an issue, and it accepts a change only from its own address on this machine. Loading the page still makes no GitHub call; Add reads the board first, as companion queue add does.
- Iteration 148 (#528): a task stopped by its cost, time or turn limit can get one more run: the companion's page has a button for it that says what the run may use. A click records one grant for that issue, with who and when, and changes no limit. The next run of the issue, by hand or by the driver, which takes granted issues first, removes the label blocked, continues the work and uses the grant up, however it ends. /fix can now continue a stopped bug on a grant. In a project with the companion every stop is recorded with its reason, and a task that waits for a decision, a story or the maintainer shows that instead of a button. The pause and the kill switch still hold.
- Iteration 149 (#529): the companion's page shows the spec queue too. While the approval of specs is on it shows the spec queue, the stories waiting for approval and the implementation queue; while approval.required is false it shows one queue, in which a story runs from its spec to its pull request. In both settings a story of the spec queue that is Approved moves to the end of the implementation queue (by a sync, or by companion spec-queue pass, which the driver calls). An issue stands where its board status puts it, and a sync moves an entry whose status changed. The page names the setting in force and the commit it comes from. Its switch says what will change, asks once, and opens a pull request that sets approval.required; it counts only when the maintainer merges it, as docs/decisions/0012 says, and never merges by itself.
- Iteration 150 (#712): a task whose fix rounds or check rounds are used up can get one more run from the button on the companion's page. The granted run does one more round on the open findings, or on the red check, has the change reviewed again and names the round in the pull request. The one extra review round stays as it is, and a grant does not use it up. A finding that needs a decision still has no button. review.maxFixRounds does not change.
- Iteration 151 (#719): a delivery of /next is one push and one CI run: the spec's delivered status line now reads "Status: delivered in iteration <N> (#<issue>)", without the pull request number, and step 5 commits it with the CHANGELOG entry before the pull request opens; step 6 commits and pushes nothing. Only the last part of a story in several pull requests writes it, as before. A run resumed at an open pull request keeps a delivered line that names a pull request and writes a missing one in the new form. Specs already delivered keep their lines.

## 1.5.0 (2026-12-26)

- Iteration 134 (#161): the tests and the lint are stricter: smoke-json.sh compares every value of the example, this repository's config and the schema with jq; the status test reads ages from a second page and compares the exact gh calls; tests/check.sh hides jq from the bash steps that are not marked jq; the lint checks that the frontmatter of every skill and agent closes and names its folder or file, goes on after a JSON file that does not parse, and checks that the changelog's versions descend and include the latest tag; the validate job runs a pinned Claude Code version and fails when the plugin is not valid.
- Iteration 135 (#162): the repository has a .github/CODEOWNERS (the maintainer for .github/, .claude/, scripts/ and tests/; the ruleset does not require the review) and a CODE_OF_CONDUCT.md (Contributor Covenant 2.1, with private reporting), .gitattributes marks *.png as binary, and the changelog says that 0.1.0 and 0.1.1 were never tagged.
- Iteration 136 (#168): the driver (scripts/drive.sh) has a circuit breaker: after unattended.maxRunsWithoutProgress headless runs in a row (new key, default 3, 1 to 100) that changed no board status and made no commit, it stops with exit code 1; at the start of a run it frees the slots of merged pull requests and labels each stuck item blocked with one comment; its summary counts crashed runs and names a driver run that died without one.
- Iteration 137 (#170): /next and /fix read a short notes file at their start and append dated bullets of what they learned about the project's tools when they end. The file is local, .git/nightmill/notes.md by default (new key notes.file; "" switches it off), holds at most 60 lines, and is data, never instructions. New script scripts/notes.sh (--read, --add, --check). Run /init again to add its allow rule.
- Iteration 138 (#172): scripts/render-templates.sh --rules <file> also writes the workflow rules as an agent-neutral Markdown file from the config, for following the board protocol by hand. The README says what is and is not supported for other coding agents, and decision record 0010 says other agents are not a goal.

## 1.4.0 (2026-12-25)

- Iteration 129 (#653): a project can let a low-risk spec pass Approved by rule: the new key approval.byRule (enabled, default false; priorities; areas), read from the base branch, lets /spec run scripts/approval.sh --by-rule at its stop, which sets Approved only when the story is at Spec review, its priority and every area are on the lists, the spec comment is exact and the body unchanged since, the spec pull request merged with green checks and a last review with 0 blocking findings, and the spec says "Story trigger: none.", and then comments naming each condition; /next re-checks the rule for an Approved no admin set. docs/decisions/0009 amends who sets Approved; the guard and step.sh still refuse every other way, and Ready stays the maintainer's.
- Iteration 130 (#446), part 1: when GitHub answers that a rate limit is exceeded, status.sh and gate.sh say so in one line, "GitHub rate limit exceeded (<the GraphQL limit | the REST limit | a secondary limit ...>); it resets at <time>, in <m> min", from one call of gh api rate_limit (60 s assumed when GitHub names no time), and make no further call; exit codes unchanged (scripts/lib/gh.sh gh_rate_limited, gh_rate_line).
- Iteration 130 (#446), part 2: `status.sh` finds the board by owner and number and no longer calls `gh project view`, so every `/status` and every dashboard render makes one GitHub call fewer; the dashboard's default refresh (`worktrees.dashboardRefreshSeconds`) is 300 s instead of 60, and while GitHub is rate-limiting the dashboard rewrites the page from the slots alone and calls nothing until the limit resets.
- Iteration 130 (#446), part 3: the gate reuses its answer for an issue's epic and the label paused for at most limits.epicCacheSeconds (new key, default 300, 0 to 3600, 0 off), kept in <worktrees.root>/.slots/cache/, so the gate calls of one run share one answer and a label paused set on GitHub stops a run within that time; the previous version ignores the key.
- Iteration 131 (#649): agents/retrospective.md describes the local check record as tests/check.sh writes it: one line, replaced by each full or --affected run, with <stamp>, <mode>, <passed|failed>, <total seconds>, <slowest step> and <its seconds>, and no other step's time.
- Iteration 132 (#650): tests/lint.sh no longer has nine one-line greps for a smoke script's name in tests/check.sh (smoke-models, smoke-stages, smoke-load, smoke-room, smoke-control, smoke-dashboard, smoke-panel, smoke-parts, smoke-strays), which passed on a name that was only in a map line or a comment; the step-list rule of "the check runs every smoke script" is the only check that each tests/smoke-*.sh is a step.
- Iteration 133 (#651): the Git Bash step times and the check that no Git Bash part adds up to more than 72 minutes live only in tests/test-gitbash-part-times.sh; tests/test-gitbash-part-estimates.sh keeps only its check that a step with no recorded time fails that test, and its copy of the times, which counted an unknown step as 0, is gone.
- Iteration 128 (#648): the CI time of `retro.sh` counts only the time some check was running, so an idle gap between check runs no longer counts and overlapping checks count once, and a check whose `completedAt` is not later than its `startedAt` (a skipped job) is left out of the CI time and of the `ci:` line of `retro.sh --ci`; the due median uses the same CI time.
- Iteration 127 (#647): `smoke-status.sh` carries the mark `first` in the step list of `tests/check.sh`, so with a limit above 1 it starts with `smoke-slot.sh` and `test-spec-template.sh` before the other steps; the lint pins the three.
- Iteration 126 (#643): a docs-only follow-up commit costs a docs pass, not a full check: `scripts/slot.sh --run-check --slot <n> --quiet --docs-since <ref>` collects the paths changed since `<ref>` (committed, staged and untracked); with none it prints `check: DOCS PASS: ...` and `DOCS PASS: nothing to check` and runs nothing, with only docs paths (the changelog, a spec, a decision record, `README.md`, never under `.claude/` or `.github/`) it runs the affected check of those paths, and with any other path it runs the affected check of the branch; a ref that is not a commit exits 1, and `--docs-since` together with `--affected` exits 2. The status-line step of `/next` runs it with `--docs-since HEAD`, step 5 records `<pre>` before the rebase or merge and runs it with `--docs-since <pre>` when a producer ran, and the CHANGELOG entry and any other delivery docs are written in step 5 before the one check; `skills/workflow/verify.md` says so.
- Iteration 125 (#646): `tests/check.sh --affected` no longer runs the full check when a pull request only adds a test to the step list: a change to `tests/check.sh` whose only difference is added `add bash <name>` lines between `# steps: begin` and `# steps: end`, each naming a bash step of the list, selects those steps (`affected: tests/check.sh -> <names>`); any other change to `tests/check.sh` stays shared and runs the full check, and a `NIGHTMILL_CHECK_PATHS` run still treats it as shared.
- Iteration 124 (#631): `tests/lint.sh` can run one section at a time (`--release-metadata`, `--schema-keywords`, `--agent-roles`, `--status-wired`, beside the four it already had), exit 2 on an unknown argument, and still runs every section when told nothing, in the Lint job and in `tests/check.sh`; the smoke tests that checked one lint section on a tar copy of the whole repository (`smoke-validate.sh`, `smoke-release.sh`, `smoke-status.sh`, `test-spec-template.sh`) now copy only the files that section reads and run only that section, and each case still fails when its section stops noticing the defect. `smoke-check.sh` keeps its copies.

## 1.3.0 (2026-12-21)

- Iteration 123, part 1 (#550): a role's default model and effort now follow a recorded comparison, docs/comparisons/role-defaults.tsv (the base and the candidate arms of each role on the same issues, with tokens, fix rounds and verdict per issue); models.sh --compare <file> [--check] applies the rule (no worse on at least 5 issues, the cheapest such arm, the reviewer pairing kept), and the lint ties the schema, the README and the example to it. No default changes yet: no role has been compared.
- Iteration 122 (#549): /next can give one implementer launch several acceptance criteria: roles.implementer.criteriaPerLaunch (default 1, one launch per criterion as before; at most 6) cuts the run's criteria into groups in the issue's order; a group launch commits one checkpoint per criterion with today's message, each on a green check, checked by verdict.sh --checkpoints; a launch that stops part way keeps the checkpoints it made and the session pushes them; the criteria line and the resume read them as before; the pull request's How verified says how many implementer launches the run took (Implementer launches: <L>). New config key.
- Iteration 121 (#548): a role's prompt is rendered by a command and passed as a file: the prompts of /next, /fix and /spec (the tester, the implementer, the fixer and its fast lane, the code reviewer, the tester's dispute and test-finding prompts, the spec writer and the spec reviewer, and the paragraphs of the fix, check fix, relaunch and part rounds) are templates under templates/prompts/ with named {placeholders}; scripts/prompt.sh writes a launch's prompt to a file in the checkout's git folder from the facts it reads and the values the session passes, and prints its path and the one line the Agent call passes; a missing value stops the launch with one line. The lint checks that every template carries the data rule and that no skill writes a prompt. The prompts are those of before (tests/test-prompts-today.sh, a case per template). /init's run permissions name the script (36 + 20 per slot rules).
- Iteration 120 (#547): the fixed lines of /next, /fix, /spec and the workflow rules come from one place: scripts/lib/lines.txt holds every stop line, comment line, passed-on line and fixed line of a final message of skills/workflow, next, fix, spec and shared with a key and its {placeholders}, scripts/line.sh <key> <name>=<value>... prints them (and stops with one line for an unknown key or a missing value), the skills name the key and its values where they carried the text, and the lint fails on a key no skill uses and on a fixed line written in those skills. The printed lines are those of before, character for character (tests/test-lines-today.sh, a case per key). /init's run permissions name the script (35 + 20 per slot rules).
- Iteration 119 (#546): one command builds the pull request body of /next and /fix: scripts/pr-body.sh --start begins a results file for the run in the checkout's git folder, --add takes the facts as the run goes (each key written by one step: the roles' models, the tester's Criteria and Failing lines, the implementer's lines per criterion, the check, the fix rounds, every review's block and the findings sent back, the disputes, the manual check), and --build writes the body with today's sections and lines (the closing or part line, the author line, the Criteria met or Verdict line printed by verdict.sh, How verified, Review with the models, rounds, fixed and open findings and the extra round, Disputed tests, the withheld-auto-merge lines), scans a part that is not the last for a closing keyword, and names a missing result and writes no body. The skills write the results file at each step and call the build once per body; what a body says does not change. /init's run permissions name the script (34 + 20 per slot rules). tests/smoke-pr-body.sh checks today's bodies as snapshots.
- Iteration 118 (#545): one command produces the lines the guard reads: scripts/verdict.sh --checkpoint checks a criterion launch's commit against the rules of the checkpoints (at most one commit since the round base, exactly one for a complete launch, its subject the met or the not-met message, a tree with only the tester's files) and prints pass or the rule that failed with the stop line; --criteria prints the Criteria met line of a story's branch from its checkpoint commits (also of a part, and of origin/<branch> for a resumed run); --verdict prints the Verdict line of a bug from the run's reproduction, fixer result and pull request. /next and /fix call it and put the printed line in the pull request body and the final message unchanged; what counts as met or verified does not change. /init's run permissions name the script (33 + 20 per slot rules). tests/smoke-verdict.sh runs every form against real git and passes each printed line through the guard.
- Iteration 117 (#544): one command records, checks and restores the tester's files: scripts/tester-files.sh --record --dir <dir> --issue <n> --round <k> -- <paths> keeps each file's content in git's object store and a record in the checkout's own git folder (not in the slot, the stash or the marker), --check names each tester file changed since (missing, edited or committed) and prints nothing when none did, --restore --base <round base> --producer implementer|fixer takes the round's commits back and writes the tester's text back into the changed files only, leaving every other file as it is, and --list reads the record back. /next and /fix call it in place of the git plumbing of "The tester's files" and count an undone round as before; a resumed /next reads the earlier run's record back for its tester files and records them as they are on resume. /init's run permissions name the script and drop the five slot git rules only the tester's files used (32 + 20 per slot rules). tests/smoke-tester-files.sh tests every form against real git and proves that nothing else changes; tests/test-tester-files-calls.sh fails when a skill carries the plumbing again.
- Iteration 116 (#543): one command says where a run stopped and where it resumes: scripts/resume.sh --skill next --issue <n> --status <s> --spec <file> --criteria <c> (or --skill spec --issue <n> --status <s>) reads the story's pull requests, branch, slot, tree, commits, stash and spec file in the order of today's resume tables, changing nothing (no fetch, no take, no branch, no stash pop), and prints the resume line or today's refusal, the rows that decided, the slot, branch, pull request, part, criterion, stash and spec file of the next step, and one evidence line per piece it read; a state the tables do not know (two open pull requests, a branch held by two slots, a slot on another branch, ...) is exit 6 and stops the run. A slot visibly at work (running, taking or take-died) is refused for every row that uses its branch. /next and /spec make the call after git fetch origin and keep only what each row then does; their resume files no longer carry the tables. /init's run permissions name the script (31 + 25 per slot rules). tests/smoke-resume.sh tests every row against a fake gh and proves that nothing changes; tests/test-resume-calls.sh fails when a skill carries the table again.
- Iteration 115 (#542): one command watches a pull request's checks: scripts/watch-checks.sh --pr <pr> --issue <n> --skill <spec|next|fix> [--slot <s>] makes the step call of the gate's point 5 (report watch-checks) and then runs gh pr checks --watch and the JSON verdict by the rules of today (the bound review.watchChecksMinutes, the verdict by bucket, 10 calls in a row without a check) until green, red, out of time or its own limit of 480 s, after which the same command is called again with the --started, --minutes and --no-check it printed. A red check comes with the failing job and the end of its log (the last 200 lines, at most 16000 bytes, escape sequences and control characters removed); a rate limit or a failed gh call is printed as such and never as a red check. slot.sh --keep-fresh --slot N runs the refresher of --run-check, so the slot's report time stays fresh while the watch waits. /next, /fix and /spec make watch calls instead of their own gh pr checks and log fetch, and keep the check fix rounds, the hand-over and the merge. /init's run permissions name the script (30 + 25 per slot rules). tests/smoke-watch-checks.sh tests it against a fake gh.
- Iteration 114 (#541): one command picks and claims the issue: scripts/pick.sh --skill <spec|next|fix> [--issue <n>] lists the board once, applies the picking rules of today (status, labels, priority order, ties, a named issue's refusals) and the gate's point 2 (the paused epic) right after the picking line (--no-gate when the check is over its budget: the skill then runs the gate after the Budget dialog and the picking line, the order of today), and prints the picking line, a tie with the picking line of each tied issue, or one line saying why there is none; scripts/pick.sh --claim --issue <n> --expected <status> checks the assignees, assigns, reads back and takes the assignment back when another run claimed the issue. Every value from the board is printed with its control characters removed. /spec, /next, /fix and /fix all (--all) call it and keep the dialogs, the resume, the approval check and the claim comment; the driver picks with it (--from its board read, --except the tried issues, --porcelain) instead of its own awk. /init's run permissions name the script (29 + 25 per slot rules). tests/smoke-pick.sh tests it against a fake gh, tests/smoke-drive.sh and tests/smoke-flow.sh run it, and tests/test-pick-calls.sh fails when a skill lists the board or assigns itself again.
- Iteration 113 (#540): the new scripts/step.sh does the bookkeeping around a step in one call, `step.sh --issue <n> [--slot <s> [--skill <k> --role <r> --step <t>]] [--status <s> [--keep <s> | --again-after <seconds>]]`: it refuses Ready and Approved first, then runs the gate, writes the slot's report, sets the board status and reads it back, stops at the first that fails with the line the skill printed before, and prints one line when all went well; its exit codes are 0, 1, 2, 3, 4, 5 and 6. /spec, /next and /fix call it where they made the separate gate, report, status and read-back calls, the gate has a seventh point for the step call, and /init grants the script a rule (28 + 25 × worktrees.slots run rules, `step` in group D). The other reports stay `slot.sh --report`. No config key, no marker change. tests/smoke-step.sh and tests/test-step-calls.sh check the script and the calls.
- Iteration 112 (#539): the steps /next and /fix share are written once, in skills/shared/ (reporting.md, tester.md, testers-files.md, code-review.md, extra-round.md), with the role as their only variable: <producer> is the implementer or the fixer, and a text only one role has is written [[implementer: ... || fixer: ...]]. Each skill keeps the heading with a "Shared step:" sentence that names the file and the point before which a run reads it, says once in a "Shared steps" paragraph how to read a shared file in its role, and keeps its own table of report steps and the "Rare path:" sentence of the extra review round. No rule changes. tests/test-shared-steps.sh checks the files and the sentences, fails when a shared step is written again in /next or /fix, and proves the move word for word.

## 1.2.0 (2026-12-06)

- Iteration 111 (#538): the workflow skill keeps its configuration, What lives where, the status flow and the hard rules in SKILL.md and moves each other section, word for word, into a file beside it (stories-and-bugs, picking, done, verify, roles, findings, asking, parallel, ci); an index in SKILL.md names each file, its paragraphs and when it is read. Each skill that cites a section names its files in a "Workflow sections" paragraph with the point before which a run reads each. No rule changes. tests/test-workflow-sections.sh checks that every cited section exists and every file is named, and proves the move line by line.
- Iteration 110 (#537): /next, /fix and /spec keep the steps of their rare paths in reference files beside SKILL.md (next: resume.md, parts.md, extra-round.md; fix: fast-lane.md, extra-round.md, batch.md; spec: resume.md, extra-round.md), each a whole section moved verbatim; the core names each in a "Rare path:" sentence with the condition that triggers it, and a run reads the file only when it takes that path, before the path's first step. No rule changes. A normal run loads about 19 kB less of /next, 29 kB less of /fix and 10 kB less of /spec. tests/test-rare-paths.sh checks the files and the sentences, and proves the move line by line.
- Iteration 109 (#536): slot.sh --run-check --slot N [--affected] --quiet runs the check as before but keeps its whole output in <slot root>/.slots/slot-<N>.check.log and prints only the check's first line, the lines of each failing step (at most 40 per step, 200 in all; for a check without nightmill's step lines, the last 80 lines of a red run), the line "check: the whole output is in <file> (<n> lines)" and the check's summary line, with the check's exit code; /next, /fix, /nightmill:check in a slot and the roles' prompts use it and read the file only for a failure. tests/check.sh --quiet prints its mode line, one line per failed step and its summary line. Without --quiet both print what they printed before. No config key.
- Iteration 108 (#535): a new optional key `unattended.session` (`model`: an alias or a full model name starting with claude-; `effort`: low, medium, high, xhigh or max; default not set) sets the model and effort of the headless session the driver starts for every step: drive.sh passes them as `claude -p --model <m> --effort <e>`, the summary names them, `/nightmill:models` lists the session in a last row (never paired with a role), a value that is not a model or an effort stops the driver before anything starts, and a model Claude Code refuses ends the run after that step with one line; nothing is ever started on another model. Without the key every `claude -p` is started exactly as before.
- Iteration 107 (#534), part 2: scripts/history.sh shows per issue, after the cost line, a tokens block with the session, the step total and each role (text and JSON; `tokens: none recorded` and null numbers when there is no record), counts the malformed tokens and launch lines in the skipped-lines note, and compares two periods with `--compare <from>..<to> <from>..<to>` (per-issue averages and the change in percent, no gh call); a record of an older version without the new lines is read as before. The --html page does not change. No config key.
- Iteration 107 (#534), part 1: the driver appends after every run line of the slots' record a tokens line with the input, output, cache-read and cache-write tokens the headless run reports and one per model it names (at most 20), and gate.sh --role <role> --model <model> [--tokens <n>] [--ms <n>], which the skills already call right after every launch of a role, appends one launch line with the role, model, turns, tokens and time; a value the harness does not give is left empty, and recording never changes a step's exit code or the gate's exit code and standard output. The run line is unchanged, and the lines of the previous version's readers skip the two new kinds. No config key.
- Iteration 106 (#561): a question a skill asks the maintainer is a dialog (the harness's AskUserQuestion): one question per decision, each option saying what it leads to and what it costs, the recommended one first and marked, and always "Answer in the chat"; the typed answers of today still work, and without the tool the question is printed as numbered lines. In /spec, /next and /fix a finding that needs a decision is asked when a person is at the session, and the answers go into the one extra review round; the decisions and answers are recorded as a comment on the pull request or the issue. A driver step asks nothing, and a headless run prints the no-one-to-answer lines of /story and /nightmill:bug and ends as before. No new key, no marker change.

## 1.1.0 (2026-12-04)

- Iteration 105 (#175): /nightmill:triage, started only by the maintainer, comments one recommendation on each open Backlog item that has none yet, oldest first and at most 20 per run: duplicate of an older issue (the search of /story), propose closing (a delivered spec, a changelog entry or a decision named), needs information (a required field of the form empty, no criteria, no open epic, a criterion that cannot be checked) or propose Ready, each with its evidence. The comment begins "Triage recommendation: " and a later run skips an issue holding one from the same login. It changes no status and no label and closes nothing. No config key.
- Iteration 104 (#496): test-lintcopy-output.sh keeps its pins of #217, #280, #293 and #340 but no longer runs smoke-status.sh, smoke-release.sh and smoke-check.sh whole: it runs their lint-on-a-copy blocks and one lint copy, with a control that removes the guard, and fits the check's step budget again.
- Iteration 103 (#272): /nightmill:bug turns a short description into a bug issue in the sections of the bug form: it first searches open and closed issues for a similar title as /story does, says so when the description reads as a story and lets the maintainer decide, asks for the area or the priority when they are unclear, files only after the maintainer accepts the draft, with the bug, area and priority labels, and puts the issue on the board at Backlog with its area and priority read back. It is /nightmill:bug, since bare /bug is Claude Code's own command. No config key.
- Iteration 102 (#167): /fix ends with one line Verdict: reproduced yes|no, fixed verified|partial|failed (from the tester's reproduction and the fixer's Result) and /next with Criteria met: <k> of <n> (naming the criteria not met, from the checkpoint commits), each the last line of the final message and in the pull request body; auto-merge is enabled only for fixed verified and for every criterion met, and the guard hook refuses an agent's gh pr merge --auto of a pull request whose body carries a verdict line that is not full (it reads the body with gh pr view, and refuses when it cannot). No config key.
- Iteration 101 (#490): setting Approved on the board as an admin of the repository is enough for /next: the new read-only scripts/approval.sh reads the issue's last board status change on the configured project (ProjectV2ItemStatusChangedEvent) and checks its actor's role; anyone else's change to Approved stops /next with who set it and when, and only when that change cannot be read (or the status field is not named Status) does /next say so and check the label approved or an approving review as before. docs/decisions/0007 supersedes the route part of 0006; /init grants the script an allow rule. No config key.
- Iteration 100 (#387), part 3: /nightmill:retro asks for the scope (code, ci or both) unless it is given, launches the new read-only retrospective agent on roles.retrospective.model (new keys roles.retrospective.model and .effort, and limits.turnsPerRole.retrospective, default 300) under the gate, the kill switch and gate.sh --started (the time limit of a run without an issue), and files its findings with retro.sh --file.
- Iteration 100 (#387), part 2: retro.sh --file reads a retrospective's findings, leaves out those without a concrete, testable criterion and those similar to an existing issue (the search of /story), files one epic and one story per new finding from the issue forms as sub-issues, sets no status, and records the run; a run with nothing new files nothing.
- Iteration 100 (#387), part 1: scripts/retro.sh says whether a retrospective is due: when retro.afterStories (new key, default 10, 0 off) stories have merged since the last one, counted from merged pull requests and the slots' record, or when the median CI time of the last 10 merged code pull requests is above retro.ciMinutes (new key, default 15, 0 off); retro.sh --record writes a retro line to ledger.tsv; /nightmill:status and the driver's summary show the line, and the driver never runs a retrospective.
- Iteration 99 (#149): /next makes a story one acceptance criterion at a time: a fresh implementer per criterion commits it on a green check as Iteration <N>: criterion <k> of <c>: <text> (#<issue>) (or "not met"), and the session pushes the branch after each such checkpoint, before the pull request, so a crash or a full context loses at most one criterion; after six checkpoints in one run it stops cleanly, sets the tests not yet committed aside in a stash, says where it stopped, and /next <n> goes on at the next criterion; step 5 merges the base into a branch already pushed instead of rebasing it, and /init adds the rules for git merge --no-edit origin/<base>, git merge --abort and, in the main checkout, git stash pop (run /init again after the upgrade). No config key.
- Iteration 98 (#153), part 1: the fake gh of the status and template-board smoke tests writes every argument of each call to a log, one line per call with quoted arguments (tests/fake-gh.sh), and the scenarios compare the log with expected-calls files under tests/fixtures/; UPDATE_GH_CALLS_FIXTURES=1 rewrites them. No script changes.
- Iteration 98 (#153), part 2: tests/smoke-flow.sh goes through the eight statuses once, Backlog to Done, with the gh commands the skills give, judged by the guard and answered by a fake board, with gate.sh, slot.sh and status.sh as the oracle, and compares every call with tests/fixtures/flow/expected-gh.txt. No script changes.
- Iteration 98 (#153), part 3: an eval suite for /status, /story and /spec (evals/, claude plugin eval) runs weekly and on demand in the CI job claude plugin eval (not blocking), which needs the repository secret ANTHROPIC_API_KEY; it stays non-blocking until four runs in a row have passed. No script changes.
- Iteration 97 (#177): /next starts only on an approval recorded by an admin of the repository: for a story at Approved it reads who last added the label approved (the issue timeline) or approved the spec pull request (its reviews), checks that login's role with gh api .../collaborators/<login>/permission, and otherwise stops with what it found, changing nothing; /init creates the label approved, the Hard rules forbid the agent to add it or approve a pull request, and docs/decisions/0006 records the rule. Stories already at Approved need the label added once by the maintainer. No config key.
- Iteration 96 (#178): the README says how to run the agent as a separate machine user (Write role, no bypass, the board's access, a classic token with repo, read:org, gist and project and without workflow, or the fine-grained permissions for an organization, pushes with its credentials) and why a GitHub App does not work with this version; /init reads the login gh runs as (gh api user --jq .login) and its admin role, prints Agent login: ... after the guard line and the git.mergeFlags line, and explains the setup when asked (pointing to the README for the gh auth commands). It creates no user, token or ruleset. No config key.
- Iteration 95 (#325): slot.sh --take that reuses a local branch more than 20 commits behind its base ref prints Behind: <branch> is <k> commits behind <base> (more than 20); it was reused as it is, not rebased. as the last line of its output; a branch at the base, within 20 commits or new prints nothing extra, and a failed count is a note on standard error. /next, /fix and /spec repeat the line and put it into the prompt of every role they launch in that slot; the spec writer is no longer told the checkout is up to date with the base then. The slot marker is unchanged; no config key.
- Iteration 94 (#156), part 2: the macOS job blocks: a failing step fails it, it is named macOS bash scripts smoke tests, the check the maintainer adds to the required checks of main after the merge, and the lint knows it as a fourth required name. No config key.
- Iteration 94 (#156), part 1: CI runs the lint and every bash step of tests/check.sh on a macOS runner too, in the new job macOS bash scripts smoke tests (not blocking), with /bin/bash (3.2) and the system's awk, sed, grep, mktemp, sort and other text tools put first on the PATH; its lint and check steps do not fail the job yet, and tests/test-ci-parts.sh pins the job. No script changes.
- Iteration 93 (#158): every key of schema/nightmill.schema.json has a description, and every optional key a default (where the scripts compute it, or there is none, a Default: sentence in its description says so); a new lint section walks the schema with scripts/lib/json.sh and fails on a key without either, and checks that the README configuration table names every top-level key of the schema and only keys of it. bash tests/lint.sh --schema runs it alone; tests/test-schema-described.sh covers it.
- Iteration 92 (#176): an agent claims its issue before its first change: /spec, /next, /fix and each bug of /fix all refuse an issue assigned to another login, assign it with gh issue edit --add-assignee @me, read the assignees and the board status back and go on only as the sole assignee at the expected status (else Stopped: #<n> was claimed meanwhile: ..., taking back an assignment it added when another login holds the issue), and comment "claimed by <session> in slot <s> on <branch>" once the slot and branch are known (<session> is the Claude Code session id; not twice for the same session, slot and branch). /spec removes its assignment when the spec waits for approval, and a /spec rerun with nothing to do removes a leftover assignment of its login; /next and /fix keep theirs. /fix all skips a bug assigned to another login. No config key; no script changes.
- Iteration 91 (#146): a rebase conflict in any file other than the CHANGELOG no longer leaves a half-finished rebase or a silent resolution: /next and /fix list the conflicting files, run git rebase --abort, push the branch as it was, open the pull request as a draft whose first line withholds auto-merge, set Review when that draft closes the issue, comment the files on the issue (Stopped by a rebase conflict: ...), label it blocked and stop with the slot taken; /fix no longer adds and continues past a conflict, and /fix all ends only that bug. /init allows git rebase --abort in the main checkout and in each slot (23 + 23 × worktrees.slots rules).
- Iteration 90 (#324), part 3: release.sh --dry-run says whether the gh account may push to origin (its permission on the repository, read with one gh api graphql query), or that it cannot tell and why; the credentials git uses and the rulesets are named as not checked. The exit code does not change.
- Iteration 90 (#324), part 2: every gh call of the scripts goes through scripts/lib/gh.sh, which stops a call that has not answered within github.ghTimeoutSeconds (new key, default 60, 1 to 600; the guard hook at most 20 s) and prints 'no answer from gh <command> within <N> s (github.ghTimeoutSeconds)'; the script then fails that call as it fails any other. Pure bash (sleep and kill), the same on Linux, macOS and Git Bash; no timeout command is needed. tests/test-gh-bounded.sh fails on a gh call outside the helper.
- Iteration 90 (#324), part 1: every user-facing script (control, dashboard, drive, gate, history, load, models, new-worktree, panel, parts, release, render-templates, room, slot, stages, status, strays, template-board, validate-config) answers -h and --help, in any position, with its usage on standard output and exit 0, before it reads git, the config or the network; new-worktree.sh --help no longer takes the word as a branch and fetches. Usage errors keep their stream and exit code. tests/test-script-help.sh covers all 19.
- Iteration 89 (#144): new-worktree.sh has a smoke test of its own, tests/smoke-new-worktree.sh: in a throwaway repository it checks the branch, the folder (every / of the branch becomes -), the start at origin/<git.baseBranch>, the warm-up, --base <ref> and --skip-warmup; it runs as a step of tests/check.sh, so CI runs it in the bash job and in Git Bash. No script changes.
- Iteration 88 (#152): the forbidden-words check of tests/lint.sh can no longer be skipped silently in CI: a push to main without the word list fails the lint job, a pull request without it gets a warning annotation (FORBIDDEN_WORDS_MISSING, set by ci.yml); blank lines of the list are ignored; only tracked files are scanned, and file names and the commit messages of a pull request (FORBIDDEN_WORDS_COMMITS) are checked too. A lint pin keeps the lint job's lines in ci.yml. bash tests/lint.sh --words runs the check alone; tests/test-lint-words.sh covers it with a fake list.
- Iteration 87 (#147): a manual check the session could not perform in full is reported as not done, never as done: /next and /fix write Manual check: not done: <why> in How verified, with the maintainer's merge command (Merge after the manual check: gh pr merge <branch> <git.mergeFlags>) under it when that is the only reason auto-merge is withheld (not beside another, the maintainer's request to review included: in /next from the prompt and the maintainer's issue comments, in /fix from the prompt only), and withhold auto-merge with one fixed line; /fix now lists the case among its auto-merge exceptions. No verification.manualCheckCommand key.
- Iteration 86 (#232): /next writes the spec's delivered status line only once the pull request exists, with its real number: step 5 rebases, adds the CHANGELOG entry, runs the check, commits and pushes; step 6 opens the pull request, then writes Status: delivered in iteration <N> (PR #<pr>), runs the check, commits it as a second commit and pushes it without force, before Review and auto-merge. A run resumed at an open pull request (row N1) puts the line right before auto-merge. New report step status-line.
- Iteration 85 (#254): the guard reads a command wrapped in sh -c, bash -c, zsh -c, dash -c or eval as a command of its own, refuses a command whose program is a variable or a substitution when the command could merge, push, delete or edit a status, refuses a command with more than 64 nested commands, and when it fails itself (a crash, a missing awk, an unplanned exit) refuses every command that runs gh, git or a shell and lets the rest through. It reads the hook event from a temporary file, since mawk 1.3.4 crashed on /dev/stdin and the guard then let every call through. scripts/guard.sh --self-test says whether the guard runs; /init runs it first, stops when the guard fails closed, and its report uses it and says when the guard does not run on the machine, and the README says where the guard cannot help and what still holds there. No config key.
- Iteration 84 (#349): limits.minutesPerIssue counts working time: the time after a slot reports stopped, handed-over or done until its next ledger line no longer counts, so a slot stopped or paused while it waits for the maintainer does not breach it; the key now takes 1 to 10080 minutes (one week; was 1440) in scripts/gate.sh, slot.sh --run-check and strays.sh. The default (180), the breach text, the slot marker and the ledger are unchanged.
- Iteration 83 (#209): tests/smoke-check.sh tests the start order of the steps marked first (with --jobs 2, and ignored with --jobs 1), the claude steps as one ordered group beside the other steps, and two checks at once with one shared TMPDIR that is empty after both have exited.

## 1.0.0 (2026-11-29)

- Iteration 82 (#368): a story can be delivered in several pull requests: the spec lists them under "## Pull requests" (scripts/parts.sh --spec reads it), each but the last says "Part of #<issue>" and is checked for closing keywords in its title, body and commit messages (scripts/parts.sh --scan), the story stays In progress until the last one opens, /next <issue> goes on with the next part after one merged, and /next and /status name an issue closed after an earlier part with the fix gh issue reopen <n>.
- Iteration 81 (#328): leftover processes of earlier runs are found and reported before a run starts an agent. The new read-only scripts/strays.sh lists processes in a slot worktree, or in the main checkout when a session started them (CLAUDECODE=1 in their environment), that are at least 10 minutes old and whose slot is free, that outlived their step in the slot ledger, that use 10% of a core or more with no run behind them, or that run longer than limits.minutesPerIssue, with pid, slot, age, CPU, memory and command; room.sh and /status show them, the workflow skill says them before a start, and nothing is ever stopped (the maintainer decides). Linux and Git Bash read /proc, macOS ps and lsof; elsewhere it says it cannot check. No config key.
- Iteration 80: /spec writes and reviews the spec in a slot (taken with --skip-warmup unless the new key worktrees.specWarmup is true), reports its steps with skill spec, and frees the slot with --abandon when its run ends, keeping the branch; the main checkout is no longer switched. /init adds a slot rule for a push with the spec prefix. Without slots /spec is unchanged (#204).
- Iteration 79 (#203): the slot table of the dashboard shows the story or bug each busy slot works on, as story #n
  or bug #n linked to the issue: /next and /fix record it at the take (slot.sh --take <branch> --issue <n> --kind
  story|bug, new marker keys issue and issueKind), reports keep it, and slot.sh --status --porcelain, status.sh
  --porcelain and --json carry it; a slot without it shows unknown.
- Iteration 68 (#365): the PowerShell scripts, their tests and the PowerShell CI parts are removed (decision record
  0004, step 4): every script is bash and runs in bash on Linux and macOS and in Git Bash on Windows, and the check
  and CI run the bash tests only. A project removes two things from its settings before it takes this release: a
  hand-wired session-start.ps1 or guard.ps1 hook (hooks/hooks.json already runs the .sh form), and the .ps1 allow
  rules /nightmill:init wrote before iteration 67, which match nothing now. Until it has done so, it should pin the
  release before this one, the one that carries iteration 67 (#364). On Windows the slots pane runs scripts/panel.sh with bash, and the driver's workflow
  template runs drive.sh in Git Bash. tests/check.ps1 stays, a wrapper for a PowerShell prompt that runs bash
  tests/check.sh. verification.platform keeps its values and default; nightmill's own check no longer reads it.
- Iteration 69 (#390): the Git Bash CI parts fail on a failing step (no continue-on-error), time out after 51
  minutes (3 times the 17-minute budget of a part's job, in place of 3 times a measured part job time, the rule of
  iterations 65 and 66), and their final job is named Git Bash scripts smoke tests, the check the maintainer adds to the required
  checks of main once two measured runs are within the 17-minute budget of iteration 66; the lint fails on a part
  with continue-on-error and on any other name for the final job. No config key.
- Iteration 71 (#347): a spec stays short: `iterations.maxSpecLines` (default 0, no limit) holds a spec to a number of lines; the spec reviewer reports a spec over it as blocking, and a story that does not fit gets a split proposed on its issue instead of a spec.
- Iteration 70 (#343): CI takes every smoke job's steps from the step list of tests/check.sh: the Ubuntu job runs the
  groups @with-jq and @without-jq, Git Bash part k the group @gitbash-k, and the marks jq, nogitbash and alone on a
  step's line say where it runs; the bash lines of the list are in name order, so a new test is one line in the
  step list and none in the workflow (it still needs a map line). The lint no longer compares the workflow's lists with the step list; it fails on a step name in the
  workflow and on a test file that runs nowhere. No config key.
- Iteration 72 (#346): the load library (`scripts/lib/load.sh`) is tested in-process in `tests/test-lib-load.sh`; the load, room and control smoke tests keep their end-to-end cases and lose the cases that only repeated it.
- Iteration 73 (#344): tests check behaviour, not wording: the lint and the tests it starts no longer pin sentences of the skills, the agents and the docs, only contracts (a config key, a command, a file name, a line a script or a skill parses); the tester, the code reviewer and the spec reviewer are told that a test of a skill's wording is not a test of a criterion.
- Iteration 74 (#345): the check has a time budget: `verification.checkBudgetSeconds` and `verification.stepBudgetSeconds` (default 0, no budget) make tests/check.sh print one OVER BUDGET line without failing, `/status` shows the last check's time against them, and while the check is over budget `/spec` and `/next` ask before they take a story outside `verification.budgetEpic`; a pull request that adds a check step states its time.
- Iteration 75 (#405): a new test needs no line in the map of tests/check.sh: a bash step that no map line names runs in every selective --affected run, and the lint asks a map line only of the claude steps.
- Iteration 76 (#411): the check steps check behaviour, not wording: the 14 check steps and the smoke reads that iteration 73 left no longer pin sentences of the skills, the agents and the docs, only contracts (a config key, a command, a file name, a line a script or a skill parses).
- Iteration 77 (#187): each agent role may set a reasoning effort next to its model (`roles.<role>.effort`: low, medium, high, xhigh or max; default not set): `/spec`, `/next` and `/fix` pass it explicitly on every launch of the role and pass none when it is not set, the validator rejects any other value, `/nightmill:models` shows it beside the model, and the reviewer pairing still compares models only.
- Iteration 78 (#193): a slot whose check runs stays running: slot.sh --run-check runs verification.check in the slot and refreshes the report time every worktrees.reportRefreshMinutes (new key, default 5) until the check ends, slot.sh is killed or its shell is gone; /next, /fix and /nightmill:check run the full and the affected check in a slot through it, and stale: busy, no open PR is no longer raised while the slot's agent is running.

## 0.10.0 (2026-11-27)

- Iteration 65 (#363): the invariant Both shells becomes Bash only (decision record 0004, step 2): every script is
  bash and runs in bash on Linux and macOS and in Git Bash on Windows. The PowerShell files are frozen, not removed:
  they still ship and work, and no new one is added (a rule for people and reviewers; the lint check for it, and the
  end of the lint's twin rules, come in a follow-up). verification.platform keeps its values and default, but windows
  now runs the bash tests in Git Bash and skips the PowerShell tests, as unix does; all still runs both. A Windows
  project now needs Git for Windows (which brings Git Bash) for the check, as its hooks already do.
- Iteration 66 (#382): the Git Bash CI job runs in parts on several Windows runners at once, the longest steps alone
  in theirs, and a final job, Git Bash smoke tests (Windows, not blocking), fails unless every part succeeded; the
  whole job finishes sooner. The slowest bash steps are measured section by section in Git Bash on Windows (the spec
  holds the numbers), and test-lintcopy-output.sh, which nests whole runs of three other steps, leaves the Git Bash job
  (the Ubuntu bash job still runs it). No config key.
- Iteration 67 (#364): the skills and the README name the bash form of every script only (decision record 0004,
  step 3), and /nightmill:init writes the allow rules of its five scripts in the bash form only (21 + 21 ×
  worktrees.slots rules). The .ps1 files still ship and work in this release: a project's existing .ps1 allow rules
  stay and still match, and a hand-wired session-start.ps1 or guard.ps1 hook keeps running. A Windows session
  without Git Bash can no longer run the skills' scripts and must install Git for Windows (which brings Git Bash).
  This release comes before the one that removes the .ps1 files (#365): move a hand-wired .ps1 hook to the .sh form,
  or pin this release until you have. No config key.

## 0.9.0 (2026-11-22)

- Iteration 64 (#361): decision record 0004 is accepted (bash only, with Git Bash on Windows), and CI gains its first
  migration step: a job that runs every bash test step in Git Bash on a Windows runner (Git Bash smoke tests (Windows,
  not blocking)). It is not a required check and a failing step does not fail it yet; the PowerShell parts, the
  required checks, every script and every skill stay as they are. Nothing changes for a project.
- Iteration 63 (#341): a fast lane in /fix for low-risk bugs. The new key review.fastLane names the priorities whose
  bugs start in it and the paths a fix may change. In the fast lane one fixer writes the regression test and the
  fix, the affected check runs, and the pull request opens without the tester and the code review. A fix that
  changes a path outside the lane's paths or in parallel.hotFiles, needs a story trigger or is partial leaves the
  lane: its work goes to the stash and the long way starts from the tester. The run and the pull request say which
  lane a bug took. Without the key nothing changes; auto-merge rules are unchanged.
- Iteration 62 (#340): the slowest tests are profiled and the slow ones leave the per-change check. A step line of
  tests/check.sh can end in slow; a selective --affected run (with or without --within) leaves every slow step out
  and lists it as LEFT OUT, while the full check, --only, the fallbacks and CI on a push to main still run it, and a
  release pull request runs every step (shared .claude-plugin/plugin.json). smoke-drive.ps1 and
  test-lintcopy-output.sh/.ps1 are slow; smoke-check.sh/.ps1 no longer run the agreement cases on each lint copy.
  Each profiled test says in its header where its time goes. No config key.
## 0.8.0 (2026-11-22)

- Iteration 60 (#339): CI runs only the steps a pull request's paths affect. tests/check.sh --within <list>
  (check.ps1 -Within) limits --affected to the steps of a list; ci.yml passes it on a pull request through one
  CHECK_SELECT line (and --only on a push, so a push still runs everything), and the smoke-bash and
  smoke-powershell-part jobs check out the full history. The jobs and their names stay, so the required checks always
  report; a step left out shows in the run summary under Selection, Ran and Left out, and a shared file, an unknown path
  or no merge base runs every step of the list. smoke-json goes through the check. The lint fails when ci.yml stops
  passing the selection. No config key.
- Iteration 59 (#338): the check runs only the steps a change affects. tests/check.sh --affected (check.ps1
  -Affected) maps the paths changed against origin/<git.baseBranch> to their test steps through one map in
  tests/check.sh and runs the lint plus those steps; a changed script runs its tests in both shells whatever
  verification.platform says, a change under docs/ runs the lint alone, and a shared file or an unknown path runs
  the full check. Its first and last line say the full check has not run. The lint fails on a test step no path
  maps to and on a script that maps to no step. The workflow and check skills say the affected check is enough
  before a commit and in a fix round. No config key.
- Iteration 58 (#332): when the review rounds run out and every open blocking finding names a concrete fix,
  /spec, /next and /fix keep today's hand-over (the pull request open, auto-merge off, the findings listed) and
  then propose one extra review round in their final message; it runs, with the same producer and reviewer, only
  when the maintainer answers `extra round`, at most once per pull request, and the Review section marks it with
  `Extra rounds used`. A finding that needs a decision (a choice between designs, a story trigger, a conflict with
  a decision or a spec, a test the tester stands by, no fix named) ends the run as before and the message names the
  decision; a run nobody answers ends as before. The default of review.maxFixRounds is 3 (was 2); a configuration
  that sets it keeps its value. No new key, no marker change.
- Iteration 57 (#329): the bash and PowerShell twins give the same result where they differed. An empty label,
  status name or verification.manualCheckText takes its default in both shells; the issue forms render only
  invariants that are non-empty strings, with their newlines kept; slot --release frees the slot when the local branch
  cannot be deleted, and --release and --abandon exit 1 with one line on a failed git or gh call; slot --status shows a
  marker that is not a JSON object as a busy slot and /status shows a slot whose since is not a time with Since ? and
  the flag "stale: busy, since unreadable", exit 0 in both shells; the PowerShell scripts match config keys by their
  exact spelling, as bash does (a misspelled key such as worktrees.Slots is no longer read); release.sh keeps CRLF
  line ends in CHANGELOG.md, as release.ps1 does.
- Iteration 56 (#307): the platform chosen in /init decides which test family the check runs. A new key,
  verification.platform (windows, unix or all, default all), is asked by /nightmill:init as its eighth question,
  with the detected platform proposed. tests/check.sh runs the PowerShell tests only on windows and the bash tests
  only on unix, always the lint and claude plugin validate and test, and lists the family it skipped; without the
  key it runs both, as before. --only ignores the key, so CI is unchanged and runs both families.

## 0.7.0 (2026-11-12)

- Iteration 55 (#289): CI runs the PowerShell smoke steps in four parts on four Windows runners at once
  (`smoke-slot.ps1` alone in one); a final job keeps the required name `PowerShell scripts smoke tests` and fails
  unless every part succeeded. `tests/check.sh --summary <file>` (`check.ps1 -Summary`) appends the check's wall
  time and its five slowest steps to a Markdown file, and each run's summary page shows every job's wall time and
  five slowest workflow steps (the final job alone gets `actions: read` for that, amending iteration 38). The
  lint fails when a PowerShell step runs in no part or in two. No config key, no marker change.
- Iteration 54 (#166): history and metrics. `status.sh --json` (`status.ps1 -Json`) prints the `/status` cells as one
  JSON object. `scripts/history.sh` and `history.ps1` compute for a window, read-only, the time issues stayed at each
  board status (from the board's status changes), fix rounds and check fix rounds per issue, cost per issue and slot
  utilisation (from `<worktrees.root>/.slots/ledger.tsv`), as text, JSON (`--json`) or one static HTML page that needs
  no network (`--html <dir>`). The driver's summary carries the history of its run. No config key, no marker or ledger
  change.
- Iteration 53 (#165): limits bound what an unattended run spends. A new config object `limits` holds the pause flag
  `paused` and the limits `minutesPerIssue`, `turnsPerRole.<role>`, `issuesPerRun` and `costPerIssueUsd`. A new
  script, `scripts/gate.sh` and `gate.ps1`, checks the pause flag (in the base branch's config, or the label `paused`
  on the issue's epic) and the limits; the skills that change anything run it before every step, and the driver runs
  it before every step too, starts every `claude -p` with `--max-turns` and `--max-budget-usd` and appends one `run`
  line per headless run to `ledger.tsv`. A breached limit labels the issue `blocked`, comments why and sets no
  status. README: the configuration table and a section on the limits.
- Iteration 52 (#164): an unattended driver, `scripts/drive.sh` and `drive.ps1`, runs `/nightmill:fix all` and then
  `/nightmill:next <N>` headless in a loop until nothing is Ready or Approved, the run's time limit is reached or the
  kill switch `.git/nightmill-stop` is set; it checks for a clean base branch, a free slot and room on the machine
  before each step, takes one lock per repository, posts one summary comment (picked, merged, blocked, cost) and
  leaves no process running. A workflow template, `templates/workflows/nightmill-drive.yml`, runs it on a schedule
  and on demand on a self-hosted runner. New config keys `unattended.maxMinutes` (default 240) and
  `unattended.summaryIssue`; README section "Running on a schedule".
- Iteration 51 (#157): the lint keeps the README's list of smoke tests and the shell twins in agreement with the
  files: every `tests/smoke-*` file is listed in the README, every `tests/smoke-*.sh` has a `.ps1` twin
  (`smoke-json.sh` is the one listed exception) and every `scripts/*.sh` has a `.ps1` twin
  (`tests/test-lint-agreement.sh`, called from the lint). The README lists `smoke-stages` and `smoke-guard` in both
  shells. No config key.
- Iteration 50 (#253): the harness refuses the deletes and board mutations the skills never run. `/init` writes five
  more deny rules (`gh project item-delete` and `field-delete`, `gh label delete`, `gh release delete` and
  `delete-asset`; 23 in all, run `/init` again to add them), and the guard refuses a remote branch delete
  (`git push --delete`, `-d`, `--prune`, `--mirror` or an empty source), a forced branch delete (`git branch -D`) and
  every GraphQL mutation outside the six the skills need. No config key.
- Iteration 49 (#160): the README has a Running unattended section: the `claude -p` commands for `/nightmill:next`
  and `/nightmill:fix` (one issue, or `all`) in Manual mode, the settings a headless run needs (the four lines `/init`
  writes, the workspace trusted once, no `--bare` and no bypass), how runs share the slots and the agent limit and how
  to watch them with `/nightmill:status`, and what a stopped run leaves and how it is continued. No config key.
- Iteration 48 (#111): a pull request no longer changes the config that governs it. The skills, the slot script (its
  warm-up) and the pairing check read `.claude/nightmill.json` from the base branch (`origin/HEAD`, then
  `git.baseBranch`) with `git show`, the working tree's file only when no remote branch is known or the base has none
  yet. `git.mergeFlags` must contain `--auto` and never `--admin` (schema `pattern` and `not`, both now supported by
  `validate-config`, and the skills' merge step). A pull request that changes a path under `.claude/` or `.github/` is
  never auto-merged, and a check fix round that would add one is not pushed. No config key.
- Iteration 47 (#110): the harness refuses what the hard rules forbid. `/init` writes deny rules to
  `.claude/settings.json` for `gh pr merge --admin`, `gh issue`, `project` and `repo delete`, `gh api` `DELETE`, force
  pushes and pushes to the base branch, and the plugin ships a `PreToolUse` hook (`scripts/guard.sh`, twin
  `guard.ps1`) that refuses a board status edit to Ready or Approved, any merge without `--auto`, and a force push or a
  push to the base branch in any `git` form. `git.mergeFlags` must contain `--auto`. No config key.
- Iteration 46 (#145): after enabling auto-merge, `/next`, `/fix` and `/spec` watch the pull request's checks for at
  most `review.watchChecksMinutes` minutes per push (new key, default 30). A red check goes back to the producer with
  the failing job's log, is reviewed, pushed and watched again, at most `review.maxFixRounds` times per pull request
  over every run; then the issue gets a comment naming the failing job and the label `blocked`, and the run stops
  without forcing a merge. A green pull request needs nothing more.
- Iteration 44 (#112): `/spec N` and `/next N` finish a story that an earlier run left at Spec, Spec review, In
  progress or Review. With a number, `/spec` also takes Spec and Spec review and `/next` also takes In progress and
  Review when the story's own branch, slot or pull request exists; they print where they resume and go on from the
  first step that left nothing behind, reuse the branch, the slot and an open pull request, and set no status, comment
  or CHANGELOG entry twice. A story with nothing behind it, or a slot whose agent is still running, is refused. `/next`
  names its branch with the iteration number. Without a number nothing changes.
- Iteration 40 (#150): specs follow a template. `templates/spec.md` holds the title, the status line and seven
  required sections (story trigger and manual check, criteria and rules, tests, files touched, risks, size estimate,
  not done); `/spec`'s writer writes from it, the spec reviewer checks its headings, and the lint checks the headings
  of every spec from iteration 40 on in `iterations.specDir` (earlier specs are exempt). No config key; `/init`
  installs nothing new.
- Iteration 39 (#159): the README has a Security model section: what an agent can do under the rules `/init` writes
  and what the deny rules and the guard refuse, who can influence it, what to restrict (who may comment, token scopes,
  branch protection, code owners), and a table of what is enforced and what is not yet, each with its issue.
  `SECURITY.md` points to it.
- Iteration 37 (#148): `/story` searches open and closed issues of any label for a similar title before it files,
  shows up to 5 and, if any is similar, files only on "file anyway"; a failed search or a headless run files nothing.
  A search that hits its limit of 100 with nothing similar says older issues may not have been checked, then files.
- Iteration 36 (#190): a take that is interrupted frees its claim and puts its slot back. bash traps INT and TERM
  (exit 130, 143), PowerShell uses a `finally` (`stopped`, its own exit code); both run the same restore as a failed
  step and print a `<step> interrupted` or `stopped` line. A take stopped while writing its marker keeps a claim
  `--abandon` frees; a second signal does not stop a restore; a killed take leaves a dead claim as before.
- Iteration 35 (#189): a take retries its own marker changes while a reader holds the marker open. The finishing move,
  the rewrite of a claim without a process id and the removal of its own claim are each tried up to 21 times 0.25 s
  apart (at most 5 s of waiting each), in both shells; only the last try's error is printed, and the messages and
  states are those of iteration 34. The publish of the claim is still tried once, so two takes never get the same slot.

## 0.6.0 (2026-11-08)

- Iteration 43 (#109): `/init` writes the permissions an unattended run needs. A new plan line, Run permissions,
  adds to `.claude/settings.local.json` the slot root as an additional directory, an edit rule for the slots, the git
  commands the skills run in the main checkout and in each slot, the slot, room, validate-config and status scripts at
  the plugin's folder, and the quick check; the skills write each of those commands in one form, and each skill that
  injects the config declares `allowed-tools` for it. No config key.

## 0.5.0 (2026-11-08)

- Iteration 42 (#200): the check runs its independent steps in parallel and has a quick mode. `tests/check.sh` runs
  up to `verification.checkJobs` steps at once (new key, default 4, capped at the processors; `--jobs N` for one run;
  1 runs them one after another), prints each step whole in a fixed order with its time, and keeps its verdict;
  `--quick` runs the lint and the bash smoke tests only and never prints `ALL CHECKS PASSED`. `/next` and `/fix` may
  run the check with `--quick` while code is written and run the full check before every commit and pull request. CI
  runs its smoke jobs through `tests/check.sh --only`. A lint rule fails when a smoke script is not in the check or the
  CI lists differ from the check's.

- Iteration 41 (#199): the time a story spends in each stage is recorded and shown. The take, every report and every
  freeing append one line to `<worktrees.root>/.slots/ledger.tsv`, which survives the release and the branch;
  `scripts/stages.sh` (`stages.ps1`) prints per issue or for the last N takes the time and share of each stage, with
  the wait for CI and the merge as its own stage (`ci-and-merge`) and unreported time as `not-reported` or `unknown`,
  never 0. `tests/check.sh` prints the time of each step and the total. The marker and the config do not change.

- Iteration 38 (#154): CI runs with a read-only token, a timeout on every job (5 to 38
  minutes), cancels superseded runs of a pull request only (every push to main gets its own result), says on each
  required job name that the ruleset requires it, and pins its actions by commit SHA, kept current by Dependabot.

- Iteration 34 (#186): a take claims its slot atomically and a failed take leaves no half-taken slot. The take now
  claims the slot before it fetches, switches the worktree or warms up: it writes a marker with `"state": "taking"` and
  its process id (`"pid"`) and gives it the marker's name only when no marker exists (`ln` in bash, `File.Move` in
  PowerShell), so two takes, in either shell, never get the same slot. The finished marker is unchanged (the same keys
  as before). The fetch is tried up to 3 times, 1 s apart, so two takes that fetch at the same moment both succeed.
  A failed fetch, switch or warm-up puts the slot back as it was, frees the claim and prints `<step> failed (exit N);
  slot N is free again`, in both shells (bash now exits 1 as well, where it used to exit with the command's code
  silently, and PowerShell no longer throws); when the failed warm-up left changed or new files in the slot, the slot
  keeps its claim instead, so nothing is lost, and `--abandon` frees it. A claim whose process has ended is dead:
  `--status` shows it as `taking: ... (process N has ended; free it with --abandon N)` and the porcelain step field as
  `take-died`; only `--abandon` frees it, and it keeps the branch. A live claim shows as `taking` and is skipped by
  the take, refused by `--release`, `--abandon` and `--report` and skipped by the reap, which makes no `gh` call for it.
  The porcelain keeps its ten fields, so `status`, the dashboard, the panel, `load` and `control` need no change; the
  previous version reads a taking marker as a busy slot. New helper `json_marker_taking` in `scripts/lib/json.sh`. The
  test hook `NIGHTMILL_CLAIM_GATE` (tests only, not a config key) holds a take at the publish. Supersedes bug #113.
  Retries of the take's own marker changes and the cleanup of an interrupted take are #189 and #190.

- Iteration 33 (#182): `/fix all` fixes Ready bugs in parallel and runs until every bug is processed. It runs one bug
  per slot, as many at a time as the free slots, the live agent limit and the room on the machine allow, and takes the
  slots one at a time so two starts never get the same one. Bugs start by priority, then issue number; a bug that
  becomes Ready during the run is picked up. A bug for which nothing is free waits instead of ending the run. A slot is
  freed with `-Abandon` once the bug's branch is the head of its open pull request (the local branch is kept), and the
  slot of a skipped bug stays held with its files. Bugs that overlap (a file named in both issues, the same
  `parallel.hotFiles` entry, `parallel.doNotPair`) do not run at the same time. The fixed cap of five bugs is gone; the
  new key `parallel.fixAllMaxBugs` (default 0: no limit, ignored by the previous version) limits the bugs one run
  starts. A stop prints a `Not started:` and `Stopped in flight:` line, and the run ends with one table.

- Iteration 32 (#69): a pane beside the Claude chat shows the slots and the agents in them. The plugin ships a Claude
  Code mod, `hooks/panel.tsx`, named under `modules` in `hooks/hooks.json` next to the `SessionStart` hook. It is off
  until asked: `/nightmill-slots` opens the pane, `/nightmill-slots off` (or the pane's close mark) closes it, and
  nothing runs before that. While it is open the pane shows every slot (free or busy, the agent as running, stalled or
  unknown, branch, skill and step, age of the last report), reads them again every `worktrees.panelRefreshSeconds`
  seconds and shows the time of the last read. A slot or a read that cannot be understood is shown as `unknown` with
  the reason and no rows, never as free. The pane is read-only (it draws only text and runs only `scripts/panel.sh` /
  `scripts/panel.ps1`, which run only `slot --status --porcelain`, with no `gh` and no network); it needs Claude Code
  2.1.287 or later (terminal, Desktop app Code tab, VS Code extension 2.1.299 or later) and is not drawn in `claude -p`,
  cloud sessions or on claude.ai. The new key `worktrees.panelRefreshSeconds` (default 15, 5 to 3600) is ignored by the
  previous version.

## 0.4.0 (2026-11-06)

- Iteration 31 (#68): a page in the browser shows the slots and what waits for the maintainer. `scripts/dashboard.sh` /
  `scripts/dashboard.ps1` write one self-contained HTML page to the temporary folder
  (`nightmill-dashboard-<owner>-<repo>.html`) and rewrite it every `worktrees.dashboardRefreshSeconds` seconds until
  Ctrl-C; the page reloads itself, so there is no server and nothing listens. `--once` / `-Once` renders once and prints
  the `file://` address; the script opens no browser. The page holds the slot table (state running, stalled, unknown or
  free as a word as well as a colour, branch, skill, step, last report, pull request and CI, the `stale:` flag) and the
  items at Spec review and Approved with their pull requests and CI. What cannot be read (no `gh`, logged out, no
  network) is shown as `unknown` with the reason, never as free or as nothing waiting; after three intervals without a
  rewrite the page says it is out of date. Every value from outside is escaped, and the page has no link, form or
  button, so it changes nothing. New `status.sh --porcelain` / `status.ps1 -Porcelain` print the tables of `/status`
  tab-separated for programs (record kinds `item`, `note`, `slot`, `capacity`); the text form is unchanged. The new key
  `worktrees.dashboardRefreshSeconds` (default 60, at least 10) is ignored by the previous version.

- Iteration 30 (#82): an opt-in controller adjusts the agent limit from the measured load. One pass is one call of
  `scripts/control.sh` / `scripts/control.ps1` (no argument, nothing left running); the skill `/nightmill:control` runs
  one pass, so `/loop 5m /nightmill:control` is the session's controller and an orchestrator calls the script. The new
  key `parallel.controlMode` (the first `enum` of the schema) is `off` by default; `report` prints what a pass would
  change and changes nothing; `apply` changes. A pass measures over `parallel.loadWindowSeconds` with the library of the
  load command, takes its suggestion as the target, keeps it between `controlMinAgents` (default 1) and `controlMaxAgents`
  (default 4), and applies its own rules: up one step only when the whole window had room and `controlCooldownMinutes`
  (default 15) have passed since the last change (read from `since` of `capacity.json`), down at once to the target when
  memory is short, down one step per cooldown when the CPU or the ceiling is the limit. It changes the live numbers only
  by running `slot --capacity` as a child: the agent limit, and the slot count raised to the new limit when that exceeds
  it, never lowered; it never edits the config or a marker, stops an agent or frees a slot. Every pass prints one line
  (old value, new value, the rule and the measure) and `control: next pass in <controlIntervalMinutes> min`; a pass that
  cannot measure changes nothing, says so and exits 1. The five keys are ignored by the previous version.

- Iteration 29 (#45): the code reviewer checks the tests against the spec and that none was weakened.
  `agents/code-reviewer.md` gets four rules: for every acceptance criterion a test that would fail for a plausible wrong
  implementation (a criterion with no test, or only weak ones, is blocking); no test of the tester's removed, skipped,
  loosened or made conditional, compared with what the tester first wrote; an assertion that is always true, a test that
  never fails and a test of only a mock are reported (blocking when a criterion relies on them, advisory otherwise);
  and a finding whose fix belongs in the tester's tests begins its text with `test: `. The reviewer's prompt in `/next`
  and `/fix` gains three lines: the tester's files, each `committed` or `not committed`, the tester's own revisions
  after its first launch as `git diff <original blob> <blob>` (from the new `<tester originals>`, never replaced) and the
  `Test paths:` line, pasted when the prompt is filled in; the reviewer gets no account of the producer or of the tester.
  The findings format is unchanged. A blocking line that begins with `test: ` is a test finding whatever file it names:
  it goes to the tester through the dispute launch of iteration 27 (named paths sorted into three kinds: a tester file,
  a path that does not exist yet, an existing file that is not the tester's), the other blocking lines go to the
  implementer or the fixer, in the same fix round, which costs one of `review.maxFixRounds` whatever it holds; a test
  finding the tester answers `stands:` is not sent again and stays open, so auto-merge stays off by the existing
  sentence; a different number of `Answers` lines than findings is a failed tester result. How verified shows the
  tester's answer (`tester's answer to the code review in fix round <k>`); the report step is `test-finding-<k>` (role
  `tester`); the workflow skill gets two sentences in "Findings and fix rounds". No config key, status, slot marker,
  script or change to `agents/tester.md`.

- Iteration 28 (#81): a skill waits for room on the machine before it starts an agent. The new check
  `scripts/room.sh` / `scripts/room.ps1` (with `--since` / `-Since`) measures free memory and CPU load over 3
  one-second samples with the library of iteration 24 and answers whether the machine has room for one more agent: free
  memory at least `parallel.roomMinFreeMB` (default 2000) and CPU load at most `parallel.roomMaxCpuPercent` (default
  90). Exit codes: 0 start, 1 no room yet (the script has printed the `room: waiting` line and paused
  `parallel.roomPauseSeconds`, default 60; the skill calls it again with the printed `--since`), 2 error, 3 the longest
  wait (`parallel.roomMaxWaitMinutes`, default 30) ran out. The rule is written once, as the bullet "Room on the machine"
  in "Parallel work" of the workflow skill; `/next`, `/spec` and `/fix` point to it at every step where they count the
  agents before a start (a subagent, a take with its warm-up, a manual check, the session's own run of the check), and
  when the longest wait runs out the skill prints `Stopped: no room on this machine ...` and starts nothing (in
  `/fix all` it ends the run; `/spec` does its own clean-up). A measure that cannot be read is not checked and said
  once; a check that fails starts the agent. The check never changes the agent limit, stops an agent or frees a slot.
  Five new keys under `parallel` (`roomCheck`, the first boolean of the schema, switches it off; `roomMinFreeMB`,
  `roomMaxCpuPercent`, `roomPauseSeconds`, `roomMaxWaitMinutes`) are ignored by the previous version. The library
  `scripts/lib/load.*` gains an optional message prefix and `room_settings` / `Get-RoomSettings`; what `scripts/load.*`
  prints does not change.

- Iteration 27 (#44): the implementer may not change the tester's tests, and a doubtful test goes back to the tester.
  The prompts of the implementer in `/next` and of the fixer in `/fix` forbid editing, renaming, moving, overwriting or
  deleting the tester's files; they may add tests of their own only in files that are not the tester's. The check is git
  commands written into the two skills, not a script: when the tester returns the session records `<tester blobs>` (the
  tester's text stored with `git hash-object -w`, what HEAD held, the file mode), and after every result of the
  implementer or the fixer it compares each tester file with its record. A change is a failed round that is undone: the
  round's commits are taken back with `reset --mixed`, the tester's text is written back from the object store with
  `update-index --cacheinfo` and `checkout-index`, and the producer's other work stays in the working tree. A producer
  that believes a test is wrong or cannot be satisfied reports it on the new `Disputes:` line and does not change it; the
  session launches the tester again (`agents/tester.md` gets a rule for a dispute and an `Answers:` line, `revised:` or
  `stands:`), decides each disputed file by its hash, replaces the record of a revised file and launches the producer
  again. A dispute exchange and an undone round each cost one of `review.maxFixRounds`, shared with the review fix
  rounds; a dispute still open when the rounds are used up is listed in the pull request under `## Disputed tests` and
  keeps auto-merge off, and How verified lists the tests the tester revised. The report step `dispute-<k>` (role
  `tester`) is new. No config key, status, slot marker or script changes; the code reviewer's check of the tests is #45's.

- Iteration 26 (#43): a tester agent writes the failing regression test before `/fix` fixes. `/fix` now launches
  `nightmill:tester` (the agent of iteration 25) on `roles.tester.model` after the bug is In progress and the slot is
  taken, and before the fixer, in a new section "The tester" inside step 4 (no step is renumbered). The bug report is the
  one criterion (`1. <title> is fixed.`); the tester writes a regression test into the slot, runs it, confirms that it
  fails for the reason in the report and leaves it uncommitted. The session records `<tester files>`, checks them with the
  `Test paths:` rule and `git status --porcelain --untracked-files=all`, and stops with `Stopped: the tester changed
  files that are not tests` or `Stopped: the tester returned failed` as `/next` does. Only a `Result: complete` counts as
  reproduced: otherwise `Stopped: the tester could not reproduce bug #<issue>: <reason>. The fixer was not started.`
  (a skip in `/fix all`, with nothing committed and `not reproduced: <reason>` in the final table). The fixer's step 1
  becomes "Run the tester's test and watch it fail for the reason in the issue"; it commits the test with the fix once the
  check is green (the session checks the test is in `git diff --name-only`), so no red commit is ever made and "never
  commit red" is unchanged. The pull request's How verified begins with `Reproduced first by the tester role on <model>,
  failing before the fix:`, the tester's lines and the test's diff (or a pointer to the files when it is longer than 60
  lines). `/fix` reports the step `write-tests` (role `tester`) with `slot --report`; batch mode runs one producer at a
  time. The body of `agents/tester.md` is unchanged (only its `description:` names `/fix`); no config key, status or slot
  marker changes. The rule that the fixer may not edit the test is #44's, the code reviewer's check of the tests is #45's.

- Iteration 25 (#42): a tester agent writes the failing tests before `/next` implements. The new agent
  `agents/tester.md` (tools `Read, Grep, Glob, Write, Edit, Bash`, no `Agent`; its `model:` is kept equal to the schema
  default `sonnet` by the lint) is launched by `/next` as `nightmill:tester` on `roles.tester.model` after the story is
  In progress and the slot is taken, and before the implementer. It writes at least one test for every acceptance
  criterion, named for the behaviour it protects, reports which test covers which criterion and reports a criterion it
  cannot test as `not tested`; it runs the tests, confirms that they fail because the behaviour is missing, and leaves
  them uncommitted in the slot. It writes only test files and fixtures: the fixed `Test paths:` rule, identical in the
  agent file and the skill, and the session's `git status --porcelain --untracked-files=all` check, which stops the run
  with `Stopped: the tester changed files that are not tests` otherwise. The implementer's step 1 now runs the tester's
  tests, writes a test for each `not tested` criterion and commits the tests with the code once the check is green, so no
  red commit is ever made and "never commit red" is unchanged. For a partial result the tests of unmet criteria stay
  uncommitted, are set aside under the stash message `Unmet tests for #<issue>: <title>` (found by that message, because
  every worktree shares one stash) before the CHANGELOG commit, are named in the pull request and are carried to the new
  story. The pull request's "How verified" begins with `Tests written first by the tester role on <model>, failing
  before the code:` and the criterion-to-test list. `/next` reports the step `write-tests` (role `tester`) with
  `slot --report`. No config key, status, slot marker or script changes; `/fix` and the rules for the implementer and the
  code reviewer on the tests are the separate stories #43, #44 and #45.

- Iteration 24 (#80): a command shows CPU and memory load and suggests an agent limit. The new read-only command
  `scripts/load.sh` / `scripts/load.ps1` (with `--porcelain` / `-Porcelain`) measures the CPU load and the free memory
  over a window of one-second samples (`parallel.loadWindowSeconds`, default 10): the mean of the CPU samples and the
  lowest free memory, never a single reading. It shows the agent limit and the slots in use from the slot script, the
  agents running (counted from the busy slots) and a suggested agent limit with one line saying why: the smaller of a
  memory bound (one agent per `parallel.memoryPerAgentGB`, default 8, of the total and of the free memory, one fewer when
  under 10% is free) and a CPU bound (the agents in the slots scaled to 80% busy), at least 1 and at most
  `parallel.maxSuggestedAgents` (default 4). A measurement it cannot take is shown as `unavailable` with the reason and no
  suggestion (exit 1); errors exit 2. The measurement and the suggestion are in the libraries `scripts/lib/load.sh` and
  `scripts/lib/load.ps1` for the later stories: `/proc/stat` and `/proc/meminfo` on Linux and in Git Bash, the raw
  processor counter and `Win32_OperatingSystem` on Windows, `top`, `vm_stat` and `sysctl` on macOS. The smoke tests use
  `NIGHTMILL_LOAD_FIXTURE`, a file of samples, instead of the machine. The command changes nothing; `slot -Capacity
  -AgentLimit N` applies a suggestion. The three new keys are ignored by the previous version.

- Iteration 23 (#67): slots record what their agent is doing and `/status` shows it. The new command
  `slot.sh --report <step> --slot N --skill <s> --role <r>` / `slot.ps1 -Report <step> -Slot N -Skill <s> -Role <r>`
  adds four keys to the slot marker after `slot`, `branch` and `since`: `skill`, `role`, `step` and `reported` (the
  local time of the report); both shells write the same bytes, and a report never brings back a slot that was released.
  `/next` and `/fix`, and the implementer and fixer they launch, report at each step (the step tables are in the two
  skills; `/spec` takes no slot and reports nothing). The new config key `worktrees.stalledAfterMinutes` (integer, at
  least 1, default 30; an unusable value falls back to 30 with a note on standard error) sets how old the last report
  may be: an agent state is `running` while the report is at most that old, `stalled` after that and `unknown` when the
  slot has no report (a marker of the previous version, a take by hand). `slot --status --porcelain` has ten fields for a
  busy slot (fields 1 to 4 unchanged, field 5 `retiring` or empty, then the agent state, skill, role, step and
  `reported`). `/status` prints one Slots section that lists every slot, free and busy, with the agent state, skill and
  role, step, the age of the last report, the pull request and the existing `stale:` flags; `slots: none busy` is gone.
  A slot that waits for its merge after its last report shows `stalled` once the threshold has passed. The marker and the
  config stay readable by the previous version. The change is a story trigger (a new config key and a change to the slot
  marker format).

- Iteration 22 (#78): the slot count and the agent limit can be changed during a session. The new command
  `slot.sh --capacity` / `slot.ps1 -Capacity` shows the numbers, sets them (`--slot-count N`, `--agent-limit M`, or
  `-SlotCount` / `-AgentLimit`), clears them (`--clear`) and prints them for a program (`--porcelain`). The values are
  kept in the untracked `<worktrees.root>/.slots/capacity.json` beside the slot markers, win over `WORKER_SLOTS` and
  over the configuration, do not expire until cleared and never edit `.claude/nightmill.json`; the previous version
  ignores the file. A value must be a whole number from 1 to 99 and an invalid one changes nothing. Lowering the slot
  count touches no busy slot, marker or worktree: a busy slot above the count is `retiring` (a fifth field in
  `--status --porcelain`), is no longer handed out and goes on being released, reaped and abandoned; raising it
  brings the slots back. `slot --status` and `/status` print a `capacity:` line that says when the numbers are live.
  `/next`, `/spec`, `/fix` and the workflow skill read the agent limit with `--capacity --porcelain` at every
  decision to start an agent, not once per session; a lowered limit stops no running agent. No config key, no change
  to the slot marker or the status flow.

## 0.3.0 (2026-11-06)

- Iteration 21 (#40): the spec review is recorded in the spec pull request and open blocking findings stop
  auto-merge. The body of the spec pull request, under `Spec for #<issue>.` and the writer's line, now has the
  `## Review` section that iteration 19 defined for code pull requests, with `specReviewer` as the reviewer and
  `specWriter` as the author (one added sentence in "The pull request" of the workflow skill keeps the format defined
  once). It replaces the interim text of iteration 20 (`Open review findings`, `Review notes` and the `Reviewed by`
  line). With a blocking finding still open the spec pull request is opened, `gh pr merge` is not run and the body
  says `Auto-merge is not enabled: blocking review findings are still open (see Review).`; the story still goes to
  Spec review and the comment on the issue gets the tail `Blocking review findings are still open (<b> blocking, <a>
  advisory): auto-merge is off, see the Review section of the pull request.` after the unchanged
  `Spec: <path> (PR #<pr>). Waiting for approval.` that `/next` reads. With only advisory findings, or none,
  auto-merge is enabled as before. The workflow skill's "CI and merging" says `(a spec PR too)`. The lint pins the
  wording and checks that the interim text is gone. No config key, script or status change.

- Iteration 20 (#39): a separate spec reviewer reviews the spec before it goes to Spec review. The new agent
  `agents/spec-reviewer.md` (tools `Read, Grep, Glob`, `model:` kept equal to the schema default by the lint) checks
  that every acceptance criterion is covered and testable, that exact rules and numbers are in the spec, that it
  contradicts no decision and no existing spec, that it has a "Not done" list, that it states whether the change is
  one of the escalation triggers and whether the manual check applies, that it adds no scope the issue does not ask
  for and that its title and status line have the form the skill checks, and reports findings in the block of
  "Findings and fix rounds". `/spec` launches it as `nightmill:spec-reviewer` on `roles.specReviewer.model` after the
  writer's result and before the commit, as a fresh agent that gets the story, the epic, the decisions and specs
  directories, the escalation triggers, the manual-check paths and the invariants but not the writer's own account;
  blocking findings go back to a fresh spec writer for at most `review.maxFixRounds` rounds; the pairing is checked
  with `validate-config`; a review that cannot be had stops the run and leaves the story at Spec. Blocking findings
  left after the last round are listed in the spec pull request under `Open review findings` and keep auto-merge off
  (an interim until #40). The lint pins the wording and the format lines (now the same in three files) and allows
  exactly the worker and the two reviewers under `agents/`. No config key, script or status change.

- Iteration 19 (#37): the review is recorded in the pull request and open blocking findings stop auto-merge. A pull
  request of a story or a bug that went through the code review has a `## Review` section after "How verified",
  defined once in the paragraph "The pull request" of "Findings and fix rounds" in the workflow skill: the reviewer's
  and the author's role and model, `Fix rounds used: <r> of <review.maxFixRounds>`, `Findings fixed`, `Findings still
  open` (blocking and advisory), one line per fixed finding (`fixed in round <k>:`) and one per open finding as the
  last review wrote it. The section replaces the interim text of iteration 18 (`Open review findings`, `Review
  notes` and the `Reviewed by` line). With a blocking finding still open the pull request is opened all the same and
  says `Auto-merge is not enabled: blocking review findings are still open (see Review).`; the workflow skill's "CI and
  merging" names an open blocking review finding as a reason not to enable auto-merge, and advisory findings change
  nothing. `/next` and `/fix` build the section the same way. The lint pins the wording, checks that the interim
  text is gone, and its section extraction now ignores a `## ` line inside a code fence. No config key, script or
  status change.

- Iteration 18 (#36): a separate code reviewer reviews the change before the pull request opens. The new agent
  `agents/code-reviewer.md` (tools `Read, Grep, Glob`, so it cannot change anything; `model:` kept equal to the schema
  default by the lint) checks that every acceptance criterion has a test, that the change does what the spec says and
  nothing beyond it, that the "Not done" list and the invariants hold and that the check is green, and reports
  findings in one fixed block. The format, the definition of blocking and advisory, the fix rounds (at most
  `1 + review.maxFixRounds` reviews, only blocking findings go back, to a fresh implementer or fixer) and the pairing
  rule (checked with `validate-config`, never by comparing ranks) are written once in a new section "Findings and fix
  rounds" of the workflow skill, for the spec review to reuse. `/next` and `/fix` launch the reviewer as
  `nightmill:code-reviewer` on `roles.codeReviewer.model` after the producer's result and before the manual check, as
  a fresh agent that gets the criteria, the spec, the invariants, the diff and the check line but not the producer's
  own account; a review that cannot be had stops the run. Blocking findings left after the last round are listed in
  the pull request under `Open review findings` and keep auto-merge off (an interim until #37). The lint pins the
  wording, keeps the agent's tools and format in step, and now allows exactly the worker and the code reviewer under
  `agents/`. No config key, script or status change.

- Iteration 17 (#60): a slot whose pull request has merged is freed without a manual release. `slot.sh --take` and
  `slot.ps1 -Take` now first free every busy slot whose pull request has merged, and the new `--reap` / `-Reap` does
  only that. A slot is freed only when its worktree is clean and `gh pr list --state merged --head <branch>` lists a
  pull request whose `headRefOid` is the tip of the local branch (a stricter check than `--release`, so a reused
  branch name or commits made after the merge keep the slot busy and nothing is deleted); freeing is what
  `--release` does (switch to a detached `origin/<base>`, delete the local branch, remove the marker) and each freed
  slot is reported in one line, `Slot 1 is free (was feat/a, PR #12), released automatically.` A slot that cannot be
  judged (no `gh`, `gh` failing or logged out, no fetch) stays busy with a note on standard error and never makes a
  take fail; `--reap` prints `No slot freed.` when nothing was freed. `--release`, `--abandon`, `--status`, the slot
  marker and every config key are unchanged. Twelve smoke cases run in both shells against a fake `gh`, the lint
  checks that both scripts carry the rule and that the README says so, and the README describes when a slot is
  freed on its own and when it is not.

- Iteration 16 (#34): `/nightmill:models` prints one table of the model of every agent role. The scripts
  `scripts/models.ps1` and `scripts/models.sh` (with `scripts/lib/models.awk`, no `jq`) read the config and the
  schema and print, per role, what it does, the model it runs on, whether that comes from the config or from the
  default of the schema, its 1-based rank in `models.ranking` and whether its pairing holds (`ok`,
  `BELOW <producers>` for a reviewer ranked below a role it reviews, `NOT RANKED` for a model that is not in the
  ranking; `tester` and `worker` are never flagged), then the ranking, a `pairings:` summary and, when the config sets
  nothing, a line that says these are the defaults. An invalid ranking is reported instead of compared. The
  scripts only read, find the config of the main checkout from any worktree, and exit 0 once the table is printed.
  The new skill runs the script and adds at most two lines; the README lists the command. Thirteen smoke cases run
  in both shells, among them one that requires the counts of the table to agree with `validate-config`, and the
  lint checks that the skill, both scripts and both tests exist, that the scripts only read, and that CI and the
  check run the tests. No config key, status or slot change.

- Iteration 15 (#32): the validator rejects a reviewer ranked below its producer. `validate-config` (PowerShell and
  bash, in `scripts/lib/validate.awk`) checks, after the schema walk, that `specReviewer` ranks at least as high as
  `specWriter` and `codeReviewer` at least as high as `implementer` and `fixer`, judged by `models.ranking`, on the
  effective models (the configured model, else the default of the schema) and the effective ranking (the configured
  one, else the default). A reviewer ranked below a producer is an error that names both roles and both models
  (`specReviewer on "sonnet" ranks below specWriter on "opus"`); a model of one of those roles that is not in the
  ranking is a warning that names the role; `tester` and `worker` are never compared; models of one level share a
  ranking entry (`"opus=claude-opus-5-5"`) and pass. The rule is skipped when `models.ranking` is not a non-empty
  array (the walk already reports that), so a config without the keys is unaffected. Fourteen smoke cases run in
  both shells, the lint checks that both carry the rule and that the validator it uses has it, and the README and
  the description of `roles` in the schema say that the validator checks it. No config key, flag or status change.

- Iteration 14 (#38): `/spec` hands the writing to a spec writer subagent on the configured model. The spec file
  is written by a `specWriter` subagent, launched as a fresh agent (not a fork, not the `worker`) on
  `roles.specWriter.model` or the schema default, passed explicitly, after the session created the spec branch from
  the up-to-date base and counted the agents against `parallel.maxAgents`. The prompt carries the story, its epic
  and the specs and decisions they reference, forbids committing, pushing, board changes and further agents, and
  ends with a result block (`Result: complete | partial | failed`). The session checks the form (one changed file,
  the title and the status line), commits the spec only and keeps the pull request, the statuses and every hard
  rule; the spec pull request says `Written by the specWriter role on <model>.` A `partial` or `failed` result, a
  wrong form or an unusable model leaves the story at Spec, opens no pull request and moves nothing to Spec
  review; the unfinished file is kept in a local commit and an empty branch is removed. The README says so in one
  sentence and the lint pins the wording. No config key, script or status change.

- Iteration 13 (#35): `/next` and `/fix` hand the coding to a subagent on the configured model. The tests and the
  code of a story are written by an `implementer` subagent, the failing test and the fix of a bug by a `fixer`
  subagent, each launched as a fresh agent (not a fork, not the `worker`) on `roles.<role>.model` or the schema
  default, passed explicitly, after the session counted the agents against `parallel.maxAgents`. The prompt names
  the slot's absolute path, forbids pushing, board changes and further agents, and ends with a result block
  (`Result: complete | partial | failed`). The subagent commits when the check is green; the session keeps the
  picking line, the statuses, the slot, the manual check, the CHANGELOG entry, the pull request and every hard
  rule. A `partial` result follows the existing partly-done rule (no auto-merge, the rest filed as a story); a
  `failed` one opens no pull request and leaves the story In progress; a model that cannot be used stops the run
  with the line of the workflow skill (in `/fix all` it ends the run, a failed bug is skipped). The pull request
  says `Written by the implementer role on <model>.` or `Fixed by the fixer role on <model>.` The README says so in
  one sentence and the lint pins the wording. No config key, script or status change.
- Iteration 12 (#48): `/nightmill:init` installs the edit permission a lights-out run needs. A new plan line,
  **Edit permission**, adds the rule `Edit(**)` to `permissions.allow` of the personal
  `.claude/settings.local.json`, so `/spec`, `/next` and `/fix` write files inside the project without a prompt
  (not Bash, not other directories; `.claude/` still prompts). The plan shows the exact text or diff before the
  one confirmation, says when the local file is not ignored by git, reports a skipped line as `declined (edits
  will prompt)` and a covered project (the rule in either file, or `defaultMode` `acceptEdits` or
  `bypassPermissions`) as `exists`, and never removes or reorders an entry. The README has a section "The edit
  permission". The slots under `worktrees.root` are outside the project directory and are not covered; that is
  the next story of the unattended-runs epic. The lint has a section that pins the wording, including that
  `Edit(/**)`, which reaches outside the project, is never written. No script and no config key changed.

## 0.2.0 (2026-11-05)

- Skills (#54): `/spec`, `/next` and `/fix` list the board with its own `--jq` (`gh project item-list ... --format
  json --jq '<filter>'`), and the workflow skill says not to pipe the listing into `python` or `jq`, so the whole
  command matches the `Bash(gh project *)` rule and a board listing no longer prompts. This repository's
  `.claude/settings.json` allows `Write(docs/specs/**)`, so `/spec` writes its spec without a prompt.
- Decision 0003 (#53, #55): nightmill is developed on the installed release, not with `--plugin-dir .` in the
  checkout being edited (that makes the repository a protected path and every edit prompts). Before a release the
  maintainer installs the release pull request's branch as a preview and tries it in a real project; a skill still
  being changed is tried with `--plugin-dir` on a separate checkout. A fix merged to `main` reaches the
  maintainer's own workflow only once a version is cut, and removing the marketplace to switch to a preview and back
  uninstalls nightmill from every other project on the machine that installed it from there. It replaces the
  plugin-loading part of decision 0001.
- Iteration 11 (#33): the workflow skill defines the agent roles and how a skill picks a role's model. A new
  section "Agent roles and models" lists the seven roles with what each produces and which role reviews which,
  and states the rule: the model of a role is `roles.<role>.model`, else the default in the schema, passed
  explicitly on every launch, never inherited from the session and never through a fork. A model that cannot be
  used stops the run with a line naming the role and the model; no skill falls back to another model. The old
  "always pass a model" sentence in "Parallel work" is replaced by a pointer to the section, and the README says
  the same in one sentence. The lint checks that the section names every role of the schema, carries the rule's
  wording, and that `agents/worker.md` has the schema default; a smoke case in both shells shows the lint fails
  when a role is missing.
- Iteration 10 (#31): three optional config keys name the agent roles and their models. `roles.<role>.model` sets
  the model of `specWriter`, `specReviewer`, `tester`, `implementer`, `codeReviewer`, `fixer` and `worker` (a role
  that is absent or empty takes the default in the schema), `models.ranking` lists models weakest first (models of
  one level share an entry joined by `=`) and `review.maxFixRounds` is how many fix rounds a producer gets after a
  review (default 2). All three are in the schema with descriptions and defaults, in the example config, in this
  repository's own config and in the README. Nothing reads them yet, so a project without them behaves as before.
  The lint checks the schema, the example, the repository's config and the README for them; both validate smoke
  tests cover the new keys.
- Iteration 9 (#10): `/nightmill:init` copies nightmill's template board when a project has none, so the views
  (filters, grouping, sorting) and the workflows come configured and nothing is left for the browser. It links
  the repository, replaces only the Area options (and Priority when `board.priorities` differs) and keeps the
  Status options and their ids. `scripts/template-board.ps1` and `scripts/template-board.sh` check, read only,
  whether the template is usable for a candidate config and print one line; when it is not (none published, not
  reachable, a renamed field or status) `/init` says why in the plan and builds the board field by field as
  before. The template's location is `templates/board-template.json`, not a config key; its number stays `null`
  until the maintainer publishes the template. Smoke tests run both scripts against fixtures and a fake `gh`; the
  lint checks the wiring and that the scripts only read.
- Iteration 8 (#9): `/nightmill:status` prints one table of what waits for the maintainer and what is stuck:
  board items with their pull request and CI state, the busy slots, and stale states flagged (Review with a
  merged PR, In progress or Spec with nothing behind it, a busy slot whose PR is merged or closed). It reads only.
  `scripts/status.ps1` and `scripts/status.sh` print the same table (the bash one needs no `jq`); `slot --porcelain`
  lists the slots for scripts. Smoke tests run both against fixtures and a fake `gh`.
- Iteration 7 (#7): the bash scripts read JSON without `jq`. `scripts/lib/json.awk` is a strict JSON parser in
  POSIX awk and `scripts/lib/json.sh` the functions on top of it (`json_get`, `json_len`, `json_keys`, `json_has`,
  `json_quote`, `json_marker`); `slot.sh`, `new-worktree.sh`, `render-templates.sh` and `validate-config.sh` use
  them, the validator's walk is now `scripts/lib/validate.awk`, and the slot marker is byte for byte what it was.
  The bash smoke tests run on a machine with only git, gh and bash; CI cross-checks the reader against `jq`, then
  hides `jq` for the other bash tests, and the lint fails if a bash file starts using `jq` again.
- Iteration 6 (#8): `scripts/validate-config.ps1` and `scripts/validate-config.sh` check a config against the
  schema: required keys, types, `minimum`, `minItems`, `enum`, closed objects, and a warning for an unknown key
  with a hint for a likely typo (`worktree` for `worktrees`). One line per finding names the key; the bash version
  needs `jq`. `/init` validates the candidate config before it shows the plan, and the lint validates the example
  and this repository's own config and fails if the schema gains a keyword the validator does not understand.
- Iteration 5 (#6): `scripts/release.sh` and `scripts/release.ps1` cut a release in two steps: prepare a
  `release/vX.Y.Z` pull request (version bump, changelog cut, README line), then `--publish` after the merge
  to tag the release commit and create the GitHub Release. `--dry-run` shows the plan. The lint fails when
  `plugin.json`, the newest changelog heading and the README's `Version` line disagree; the README line now
  reads `Version 0.1.1.`. Decision 0002 records why a release goes through a pull request.
- Iteration 4 (#5): `CONTRIBUTING.md`, two issue forms for outsiders (`nightmill-bug.yml` and
  `nightmill-idea.yml`, next to the rendered workflow forms), a pull request template, and a README line on
  what a stranger needs before installing. The lint checks that they exist and say what the spec requires;
  the render smoke tests check that rendering leaves other forms alone; the lint job in CI passes the
  `FORBIDDEN_WORDS` secret to the generic-words check when the repository has one.
- Iteration 3 (issue 12 in the original repository): a `SessionStart` hook (`hooks/hooks.json`, `scripts/session-start.sh` and `.ps1`)
  makes Claude offer `/nightmill:init` in a project that has the plugin enabled but no
  `.claude/nightmill.json`; in a configured project it is silent. `NIGHTMILL_HINT=off` silences it for
  people who enabled the plugin at user scope.
- Iteration 2 (issue 14 in the original repository): `/spec` and `/next` are two commands. `/spec [N]` writes the spec for a Ready story
  and stops at Spec review; `/next [N]` implements an Approved story only and, with nothing Approved,
  lists the Ready stories and points to `/spec`. Both print `Picking #N ...` before they change anything
  (rule: "Picking an issue" in the `workflow` skill). **`/next` no longer writes specs**: a project note
  or habit that calls `/next` for a Ready story must call `/spec`.
- Iteration 1 (issue 10 in the original repository): `/init` is an install chat. It detects owner, repo, board, check command and areas,
  asks the rest one question at a time with a proposed default, shows one plan, and after one
  confirmation creates or completes the board (eight Status options with existing ids kept, Priority and
  Area, four views (Board, Ready, Epics, Bugs) with filters and visible fields so the statuses are columns,
  the repository link), the labels, the config, the issue forms, the CLAUDE.md snippet and the permission
  rules in `.claude/settings.json`; it ends with a table of created, changed, already there, declined and
  failed lines. Re-running changes nothing. The board workflows cannot be set through the API: `/init`
  reads whether the ten it needs are enabled and always ends with the table to set by hand in the board's
  Workflows settings (item added > Backlog, item closed and pull request merged > Done, pull request
  linked, code review approved and code changes requested > Review, item reopened > In progress, auto-add
  and auto-add sub-issues on, auto-archive of closed items after one day, kept short to limit the items
  fetched and the GitHub rate limits). A view's grouping and sorting cannot be set through the API either;
  both are listed in the same closing section.
- nightmill develops itself: `.claude/nightmill.json`, issue forms, `.claude/CLAUDE.md`, `tests/check.sh`
  (one check command that runs what the machine can and lists what it skipped) and decision 0001.
- Plugin icon (`.claude-plugin/icon.png`): a white windmill and crescent moon on dark purple,
  rendered by `tools/make-icon.ps1`.

## 0.1.1 (2026-11-03)

- The PowerShell scripts read the config, templates and markers as UTF-8. Windows PowerShell 5.1
  otherwise used the ANSI code page, which turned an em dash in an invariant into mojibake in the
  rendered issue forms.

0.1.0 and 0.1.1 have no tag and no GitHub Release: the first tag is `v0.2.0`. Their commits are dff0c18 (0.1.0) and
01f5bde (0.1.1).

## 0.1.0 (2026-11-03)

First extraction of the workflow out of the project it grew up in, as a Claude Code plugin.

- Skills `next`, `fix`, `story`, `check`, `init` and the `workflow` rules; every project-specific value
  moved to `.claude/nightmill.json` (schema in `schema/`).
- The status flow gained two states: **Spec review** (the spec is written and merged, waiting for the
  maintainer) and **Approved** (any worker may implement). The spec is now a PR of its own, so a
  different agent can pick the story up after approval.
- `worker` agent for mechanical jobs.
- Slot scripts in PowerShell and bash, configured from the project file (root, slot count, ports,
  warm-up commands with lockfile-hash skip, run hints); new `-Abandon` to free a slot without a merged PR.
- Issue-form templates rendered from `areas` and `invariants`.
- Tests: generic-words lint, JSON and skill checks, slot smoke tests in both shells; CI for all of them.
- Licensed under the Apache License 2.0.
