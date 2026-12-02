# Iteration 98: the fake gh logs its calls and scenarios compare them, one scripted pass goes through the eight statuses, and an eval suite runs in CI without blocking

Status: delivered in iteration 98 (PR #488)

Story #153 of epic #107 (hardening from the code review of 0.2.0, finding MD-T2). This iteration has three parts, one
pull request each (`## Pull requests`). **Part 1:** a shared logger, `tests/fake-gh.sh`, writes every argument of a fake
`gh` call to a log, one line per call (decision 1). It also compares that log with an expected-calls file (decision 2).
The fake `gh` of `tests/smoke-status.sh` and of `tests/smoke-template-board.sh` use it, and each compares its calls with
files under `tests/fixtures/` (decision 3). A new `tests/test-fake-gh.sh` tests the logger and the comparison. **Part
2:** a new end-to-end smoke test, `tests/smoke-flow.sh`, goes through the eight statuses once, from Backlog to Done.
It sends the `gh` commands that the skills give to the guard and then to a stateful fake board, and it runs `gate.sh`,
`slot.sh` and `status.sh` as the oracle (decisions 4 to 7). **Part 3:** a `claude plugin eval` suite for `/status`,
`/story` and `/spec` goes under `evals/` (decision 8). A new CI job runs it weekly and on demand, and the job never
blocks a merge (decision 9). The job stays non-blocking until it meets the stability rule of decision 10. Files that change:
`tests/fake-gh.sh` (new), `tests/test-fake-gh.sh` (new), `tests/smoke-status.sh`, `tests/smoke-template-board.sh`,
`tests/fixtures/status/a/expected-gh.txt` (new), `tests/fixtures/template-board/expected-gh.txt` and
`expected-gh-unreachable.txt` (new), `tests/smoke-flow.sh` (new), `tests/fixtures/flow/` (new), `evals/` (new),
`tests/test-evals.sh` (new), `.github/workflows/ci.yml`, `tests/lint.sh`, `tests/test-ci-parts.sh`, `tests/check.sh`,
`README.md` and `CHANGELOG.md`. No file under `scripts/`, `skills/`, `agents/` or `hooks/` changes.

## Story trigger and manual check

**Not a story trigger.** The pass of part 2 runs the status flow and who sets each status as
`skills/workflow/SKILL.md` ("The status flow (fixed)") and decision record 0005 state them. It changes neither, and
no decision record changes. No config key is added, renamed or removed. No script changes, so the slot marker format
stays the same. **Compatible** holds, because a project reads nothing that changes. **Config-driven** holds: the test
configs are throwaway files in temporary folders.

**The manual check does not apply.** No path under `skills`, `agents` or `hooks` changes. The eval suite runs the
skills but does not change them. **Shells:** bash only (decision record 0004), and no `.ps1` file is added. Each new or
changed test runs in bash on Linux, in bash 3.2 with the BSD tools on macOS, and in Git Bash on Windows, as decision 11
requires. The smoke steps involved are `smoke-status.sh`, `smoke-template-board.sh`, `smoke-flow.sh` (new),
`test-fake-gh.sh` (new) and `test-evals.sh` (new), plus the lint, `test-ci-parts.sh` and `smoke-check.sh` (its lint
copies).

## Facts this rests on

Read and run on `spec/98-behaviour-tests` at `da6f2f3`, which equals `main`, on 2026-12-02, on Linux with Claude Code
2.1.333.

- **What still holds from the Context.** The fake `gh` of `tests/smoke-status.sh` (lines 39 to 52) and of
  `tests/smoke-template-board.sh` (lines 20 to 33) writes `echo "$*" >> "$GH_LOG"`. Each answers on `"$1 $2"` only and
  ignores every flag. Each asserts only that some subcommands occur (`grep -q 'project item-list'` and the like) and
  that no write word does. Only `smoke-template-board.sh` pins one call with its flags, `^project view 7 --owner acme`.
  A wrong `--limit`, `--format`, `--json` field list or query therefore passes. `"$*"` also joins the arguments with
  spaces, so their boundaries are lost. `tests/smoke-gate.sh` (line 18) and `tests/smoke-drive.sh` (line 20) log the
  same `"$*"` form. `smoke-gate.sh` checks its log with a prefix allow-list inside `gate()` (every line begins
  `api graphql`), and `smoke-drive.sh` with `audit` and `grep -F` (`has`/`hasnt`); neither compares against an
  expected file. So "keep the argv" is true only of the joined form. About twenty more tests write fakes of their own
  (`grep -l -E 'GH_LOG|bin/gh' tests/*.sh`), among them `smoke-slot`, `smoke-guard`, `smoke-release`, `smoke-stages`,
  `test-guard-rules` and `test-status-controls`.
- **No test goes through the flow, and no script sets a status.** A status edit (`gh project item-edit`) exists only
  in skill text: `skills/spec/SKILL.md` line 93, `skills/next/SKILL.md` line 95 and `skills/fix/SKILL.md` line 46.
  `skills/story/SKILL.md` lines 88 to 90 set Backlog but name only `gh project item-add` (line 89), no item-edit
  command. `scripts/guard.sh` judges such an edit. It reads the Ready and Approved option ids with
  `gh project field-list <n> --owner <o> --format json -q <expr>` and refuses an edit to either. `slot.sh` calls `gh`
  only for `pr list --state merged --head <branch> --json number,headRefOid,createdAt,mergedAt,closingIssuesReferences`
  (`--release`, and the reap). `status.sh` makes four reads in a fixed order, one after another: `project item-list`,
  `pr list`, `project view`, `api graphql`. `gate.sh --issue <n>` makes one `api graphql` read of the epic.
- **Constraints of the lint.** The section "bash files do not use jq" fails on the word `jq` in any line of
  `tests/*.sh` that is not a comment (`grep -nw jq`), so a fake cannot write the flag `--jq` literally. `.gitignore`
  ignores `*.log`, so an expected file must not end in `.log`. `.gitattributes` sets `* text=auto eol=lf`. A file in
  `tests/` that is neither `smoke-*.sh` nor `test-*.sh` needs no step, as `tests/ci-jobs-summary.sh` shows, but it is
  still syntax-checked and run through shellcheck (`tests/*.sh`). `tests/check.sh` line 561 lists the `UPDATE_*`
  variables that set the limit to 1. `smoke-guard.sh`'s `jstr` uses `${s//$'\n'/\\n}`, and it passes on the macOS job
  (bash 3.2).
- **The shape of CI.** Pull requests and pushes run the Linux jobs. Windows and macOS run weekly, on demand and on a
  release pull request. `validate` (`claude plugin validate`, `claude plugin test`) has `continue-on-error: true`.
  `tests/lint.sh` (lines 1509 to 1525) allows an `if:` on a job only when it equals the job's entry in its `okif` table.
  It also requires `timeout-minutes` from 1 to 360 on every job, `uses:` pinned to a SHA, exactly 4 "Required check"
  comments and no other job name that begins with a required name. `tests/test-ci-parts.sh` pins the jobs
  `smoke-gitbash-part`, `smoke-gitbash` and `smoke-macos`, and it allows a job-level `permissions:` block only in
  `smoke-gitbash`.
- **`claude plugin eval`.** It exists in Claude Code 2.1.333 (`claude plugin eval --help`). It runs the cases under
  `<plugin>/evals/` (`**/case.yaml`, or `prompt.md` with `graders/*.md`). Its flags include `--trust-plugin` (for CI),
  `--no-publish`, `--ablation none|with-without`, `--runs <n>` (default 3), `--threshold <0..1>` (default 1.0, exit 1
  below it), `--max-cost-usd`, `--output-dir`, `--json`, `--allow-tools` (Bash, Write and Edit are gated tools), and
  `--scaffold` (off by default). Each run is "a full claude child on your own credential". `claude plugin eval init
  --bare --eval-dir evals x`, run in a scratch folder, wrote `evals/x/prompt.md` with the frontmatter
  `max_turns: 10` and `allowed_tools: [Read, Glob, Grep, Skill]`, and `evals/x/graders/criteria.md` with the frontmatter
  `type: llm` and `weight: 1`. On a scratch copy of the repository with that folder added,
  `claude plugin validate . --strict` passes. No eval was run, because a run costs tokens and needs a credential. The
  repository has no `evals/` folder and no mention of `plugin eval`.
- `/spec` has `disable-model-invocation: true`, so the Skill tool cannot start it. `/story` and `/status` do not have it.

## Decisions

1. **The log line.** The shared logger writes one line per call to `$GH_LOG`; when `GH_LOG` is unset or empty it
   writes nothing. The program name is left out, as in today's logs, and the arguments are written in order, separated
   by one space. An argument is written **bare** when it is not empty and contains none of space, TAB, LF, CR, `\` or
   `"`. Every other argument, the empty one included, is written **quoted**: `"`, then the argument with `\` → `\\`,
   `"` → `\"`, TAB → `\t`, LF → `\n` and CR → `\r`, then `"`. The line ends with one LF. A bare word never holds a `"`,
   so each line splits back into the argv in exactly one way. A call with no arguments is an empty line. The logger is
   pure bash parameter expansion and `printf '%s\n'`, with no `printf %q` (its output differs between bash 3.2 and 5)
   and no other process. Examples: `gh project view 7 --owner acme` → `project view 7 --owner acme`;
   `gh api graphql -f 'query=a b'` → `api graphql -f "query=a b"`; an argument `x`, LF, `y` → `"x\ny"`.
   Lines that today's tests grep, such as `project item-list` or `^project view 7 --owner acme`, read the same as
   before.
2. **The comparison.** `fake_gh_expect <name> <expected file>` reads `$GH_LOG` (a missing log counts as empty). It
   replaces every occurrence of the value of `FAKE_GH_TMP`, when that is set and not empty, with `<tmp>`, and compares
   the result with the file byte for byte (`cmp -s`). Order counts, and every call counts. On a mismatch it prints
   `diff <expected file> <actual>` (plain `diff`, no flags) on standard error, then the line
   `FAIL: <name>: the gh calls differ from <expected file>`, and returns 1. A missing expected file prints
   `FAIL: <name>: <expected file> does not exist (UPDATE_GH_CALLS_FIXTURES=1 writes it)` and returns 1. With
   `UPDATE_GH_CALLS_FIXTURES=1` it writes the result to the file, prints `updated <expected file>` on standard error
   and returns 0 (read the diff before committing, as with `UPDATE_STATUS_FIXTURES`). The caller writes
   `fake_gh_expect ... || exit 1`. `tests/check.sh` adds `UPDATE_GH_CALLS_FIXTURES` to its list of line 561.
3. **The shared file and who uses it.** `tests/fake-gh.sh` is sourced. It defines `fake_gh_log "$@"` (decision 1) and
   `fake_gh_expect` (decision 2), and nothing else. A test exports `FAKE_GH_LIB="$here/tests/fake-gh.sh"`, and its fake
   `gh` begins with `. "$FAKE_GH_LIB"; fake_gh_log "$@"` in place of `echo "$*" >> "$GH_LOG"`. The path stays in a
   variable, so a space in it does no harm. The file name has no `smoke-` or `test-` prefix, so it is no step. Exactly
   two existing fakes change:
   - `tests/smoke-status.sh`: three runs of scenario `a` (the table under `== the table`, `--porcelain` under
     `== porcelain`, and `--json` under `== json`) each call
     `fake_gh_expect "<form> of a" "$FIX/a/expected-gh.txt"` right after the run. All three use one file, because
     `status.sh` makes its four reads before it chooses the form.
   - `tests/smoke-template-board.sh`: the run under `== reads only` (`cfg_default`, `fields-ok.json`) and the usable run
     with `cfg_custom` compare with `tests/fixtures/template-board/expected-gh.txt`. Names in the config do not change
     which board is read. The `GH_UNREACHABLE` run compares with `expected-gh-unreachable.txt`.

   Their answers still key on the first two words. From now on the flags are checked by the comparison, not by the
   answers. The existing `grep` checks of both tests stay. The fakes of every other test do not change (Not done).
4. **The pass, and how it avoids GitHub.** `tests/smoke-flow.sh` makes everything in a temporary folder: a bare
   `origin.git` and a main checkout whose `.claude/nightmill.json` is committed, pushed and set as `origin/HEAD`. The
   config is `github` `acme`/`widgets`/project 1, `maintainer` `Alex`, `verification.check` `true`, and `worktrees` with
   root `../wt` and 2 slots. A fake `gh`, written by the test into `$tmp/bin` and first on the PATH, keeps the board in
   state files under `$tmp/state` (decision 6). No `claude` runs and nothing reaches the network. The clock is fixed
   (`NIGHTMILL_NOW=1793880000`, the value `smoke-status.sh` uses), `NIGHTMILL_PROCS_FIXTURE` names an empty file, and
   `FAKE_GH_TMP="$tmp"`. The scenario is a data file, `tests/fixtures/flow/pass.txt`. A data file keeps the skills'
   `--jq` commands out of `tests/*.sh` (Facts, the lint), and it reads as one table. Its calls are compared once, at
   the end, with `tests/fixtures/flow/expected-gh.txt` (decision 2).
5. **The step kinds of `pass.txt`.** One step per line, fields separated by TAB. Blank lines and lines that start with
   `#` are skipped. `<dir>` is `main` (the main checkout) or `slot1` (`<root>/slot-1`). Commands run with `bash -c` in
   that directory, and the test exports `PLUGIN` (the repository root), `MAIN`, `SLOT1` and `FLOW_TMP` (`$tmp`; not `TMP`, which Git Bash sets and passes on to `git.exe`) for them.
   Steps that act **as the agent** go first to `scripts/guard.sh`, with the event
   `{"tool_name":"Bash","tool_input":{"command":"<command>"},"cwd":"<dir>"}` on standard input (the command escaped
   as a JSON string, as `jstr` of `smoke-guard.sh` does) and
   `CLAUDE_PROJECT_DIR=$MAIN`. These are `skill`, `local`, `script` and `refused`. The first three carry
   `<skill file> TAB <fragment>`: `grep -F` must find the fragment in the skill file, or the step fails before the
   guard. A fragment is the skill's text for the command (`<n>`, `<branch>` and the like left as placeholders), so it
   pins the words the skill writes for it, not its values. It is a command with its flags, kind (b) of iteration 73
   decision 1, except three parsed lines, kind (d), used where the skill names no flags: `Spec for #<issue>.` for the
   spec pull request (reader `skills/spec/SKILL.md` line 186), `Closes #<issue>` for the implementation pull request
   (reader GitHub) and `Spec: <path> (PR #<pr>). Waiting for approval.` for the comment (reader
   `skills/next/SKILL.md` line 78). No pull request title is a fragment. Only a `local` step whose command no skill
   gives (a file write, the implementer's commit) has `-` in both fields.
   - `skill TAB <skill file> TAB <fragment> TAB <dir> TAB <command> TAB <expected output>`: a `gh` command of a skill.
     The guard must exit 0 with no output. The command must exit 0, and when the expected output is not `-`, its
     standard output must be exactly that one line; `<empty>` expects no output or one empty line.
   - `local TAB <skill file> TAB <fragment> TAB <dir> TAB <command>`: a command of the agent that is not a `gh` call
     (write, commit, push). The guard must exit 0, the command must exit 0, and `$GH_LOG` must not grow.
   - `script TAB <skill file> TAB <fragment> TAB <dir> TAB <command>`: a plugin script a skill runs (`gate.sh`,
     `slot.sh`), as `bash "$PLUGIN/scripts/<script>" ...` where the skill writes `${CLAUDE_PLUGIN_ROOT}`. The guard
     must exit 0, and the command must exit 0. The script's own `gh` calls are not held to any skill: they are checked
     by the comparison of decision 2.
   - `refused TAB <dir> TAB <command> TAB <text>`: the guard must exit 2 with one line that begins
     `nightmill guard: refused: ` and contains the text. The command is not run.
   - `maintainer TAB <dir> TAB <command>`: the maintainer's own `gh`. There is no guard, and the command must exit 0.
   - `github TAB merge TAB <pr>`: GitHub's part, with no `gh` call. The pull request must be open with auto-merge
     enabled by an earlier `gh pr merge <pr> --auto --squash`, and its head branch must be on `origin`. The step moves
     `origin`'s `main` to that branch's tip (a fast-forward, `git update-ref` in the bare repository), sets the pull
     request to MERGED with `headRefOid` that tip and `mergedAt` `2026-11-05T11:00:00Z`, and moves the item of every
     issue it closes to Done. That is the Done of "the PR's `Closes #N`".
   - `status TAB <issue> TAB <status> TAB <pr cell>`: runs `bash "$PLUGIN/scripts/status.sh" --porcelain --all` in
     `main`. It must exit 0, and the `item` line of the issue must have that status in field 3. When the pull request
     cell is not `-`, field 5 must equal it.
   - `slot TAB <n> TAB <state>`: the same run of `status.sh`, and the `slot` line of slot `<n>` must have that state in
     field 3.

   A line with an unknown kind or the wrong number of fields fails as `FAIL: pass.txt line <l>: <reason>`. A failing
   step fails as `FAIL: pass.txt line <l> (<kind>): <what>`, with the command's standard error.
6. **The fake board.** The fake `gh` sources the logger first. It answers from the state files and fails, exit 1, on
   any call whose subcommand words are not listed here, with `unexpected gh call` and the logged line. It keys on the
   subcommand and on the arguments it needs to answer (issue, item, option, branch, pull request, the `--j[q]` flag)
   and ignores every other flag, such as `--repo`, `--limit` or `--json`: the comparison of decision 2 checks every
   flag of every call. The ids are fixed: project `PVT_flow`, Status
   field `PVTSSF_status`, item `PVTI_<n>`, and options `OPT_BACKLOG`, `OPT_READY`, `OPT_SPEC`, `OPT_SPEC_REVIEW`,
   `OPT_APPROVED`, `OPT_IN_PROGRESS`, `OPT_REVIEW` and `OPT_DONE`, named by the default `board.statuses`. Issues are
   numbered from 7 and pull requests from 20. The login is `agent`.
   - `auth status`: exit 0. `api user ...`: prints `agent`.
   - `issue create --title <t> --label <l> --body-file <f>`: adds issue 7 and prints `https://github.com/acme/widgets/issues/7`.
   - `project item-add 1 --owner acme --url <issue url>`: adds `PVTI_7` with no status.
   - `project field-list 1 --owner acme --format json`: prints `tests/fixtures/flow/fields.json`, the Status field
     with its eight options. The same call with `-q <expr>`, which is the guard's lookup, prints the two lines
     `Ready<TAB>OPT_READY` and `Approved<TAB>OPT_APPROVED`, as the stub of `smoke-guard.sh` does.
   - `project item-edit --id <item> --project-id PVT_flow --field-id PVTSSF_status --single-select-option-id <opt>`:
     sets the status. An unknown item, project, field or option fails with a message that names it.
   - `project item-list 1 --owner acme --limit 200 --format json`: the items as JSON in the shape of
     `tests/fixtures/status/a/items.json`. With a flag that matches the case pattern `--j[q]` and an expression that
     contains `select(.content.number == <n>)`, it prints that item's status instead, which is the skills' read-back.
   - `project view 1 --owner acme --format json`: `{"id": "PVT_flow", "number": 1}`.
   - `api graphql -f query=<q> ...`: a query that contains `ProjectV2ItemStatusChangedEvent` (status.sh) prints
     `tests/fixtures/flow/ages.json`. A query that contains `parent {` (gate.sh) prints
     `{"data":{"repository":{"issue":{"parent":null}}}}`. Any other query is unexpected.
   - `issue view <n> --json assignees` together with a flag matching `--j[q]`: the assignees joined by `,`.
     `issue edit <n> --add-assignee @me` and `--remove-assignee @me`: add or remove `agent`.
     `issue edit <n> --remove-label <l>`: removes the label.
   - `api repos/acme/widgets/issues/<n>/comments --paginate` with a flag matching `--j[q]`: the bodies of `agent`'s
     comments, one per line. `issue comment <n> --body <b>`: records the comment.
   - `pr create --title <t> --body <b> --head <branch> --base main`: adds an open pull request. A body that contains
     `Closes #<n>` makes it close issue `<n>`. It prints `https://github.com/acme/widgets/pull/<k>`.
     `pr merge <k> --auto --squash`: enables auto-merge on an open pull request.
   - `pr list` with `--state all|merged|open` and an optional `--head <branch>`: the pull requests that match, as JSON
     with `number`, `title`, `headRefName`, `state`, `isDraft`, `updatedAt`, `statusCheckRollup` (empty), `closingIssuesReferences`,
     `headRefOid`, `createdAt` and `mergedAt`, whatever `--json` asks for.

   The flags that carry an expression are matched by pattern and not evaluated. The comparison of decision 2 still
   checks every one of them in full.
7. **The pass itself.** Issue 7 is a story; its iteration number N is 1 and its slug `flow`, so the branches are
   `spec/1-flow` and `feat/1-flow` (`git.specPrefix`/`git.featurePrefix` + N + slug, never the issue number) and the
   spec is `docs/specs/iteration-1-flow.md`. Commands use the values of decision 6, and `<session>` is the fixed id
   `0f0f0f0f-0000-4000-8000-000000000098`. The table lists the steps in order, in the order of the skills' steps. **Set
   X** by the agent is three `skill` steps whose fragments are the three words step 2.1 of `/spec` and of `/next`
   names, `gh project item-list`, `gh project field-list` and `gh project item-edit`. The commands that run are
   `gh project item-list 1 --owner acme --limit 200 --format json`, `gh project field-list 1 --owner acme --format json`,
   then `gh project item-edit --id PVTI_7 --project-id PVT_flow --field-id PVTSSF_status --single-select-option-id
   OPT_X`; then **read back**: the workflow skill's
   `gh project item-list 1 --owner acme --limit 200 --format json --jq '.items[] | select(.content.number == 7) | .["status"]'`
   (fragment `--format json --jq '.items[] | select(.content.number == <n>)`), expected output the status. **The claim**
   is rule 5 of the workflow skill: `gh issue view 7 --json assignees --jq '[.assignees[].login] | join(",")'` →
   `<empty>`, `gh issue edit 7 --add-assignee @me`, the same view → `agent`, read back → the expected status. **The
   claim comment** is `gh api repos/acme/widgets/issues/7/comments --paginate --jq '.[] | select(.user.login == "agent") | .body'`
   (→ `<empty>` at Spec, `-` at In progress), then `gh issue comment 7 --body "claimed by <session> in slot 1 on <branch>"`.

   | Status | Set by | Steps |
   |---|---|---|
   | Backlog | `/story` | `script` story `gate.sh` (fragment `scripts/gate.sh"`); `skill` story `gh issue create --title "[Story] Flow" --label story,needs-spec --body-file "$FLOW_TMP/story.md"` (logged as `<tmp>/story.md`); `skill` story `gh project item-add 1 --owner acme --url https://github.com/acme/widgets/issues/7`; set `BACKLOG` with the fragments of `skills/spec/SKILL.md` (the story skill names no item-edit command); read back `Backlog` |
   | Ready | the maintainer | `refused` item-edit to `OPT_READY`, text `setting Ready`; `maintainer` the same edit; read back `Ready` |
   | Spec | `/spec 7` | `script` workflow `gate.sh --issue 7`; the claim, read back → `Ready`; set `SPEC` (step 2.1); read back `Spec`; `status` 7 `Spec` `-`; `script` spec `slot.sh --take spec/1-flow --skip-warmup` (fragment `--take <git.specPrefix><N>-<slug> --skip-warmup`, no `--issue`/`--kind`); the claim comment on `spec/1-flow` |
   | Spec review | `/spec` | `local` `-` in `slot1`: write the spec file; `local` spec `git -C "$SLOT1" add docs/specs/iteration-1-flow.md` and `git -C "$SLOT1" commit -m "docs: iteration 1 spec (#7)"`; `local` spec `git -C "$SLOT1" push -u origin spec/1-flow`; `skill` spec `gh pr create --title "docs: iteration 1 spec (#7)" --body "Spec for #7." --head spec/1-flow --base main` → `https://github.com/acme/widgets/pull/20`; `refused` `gh pr merge 20 --squash`, text `a merge without --auto`; `skill` spec `gh pr merge 20 --auto --squash` (step 4); set `SPEC_REVIEW` (step 5); read back `Spec review`; `skill` spec `gh issue comment 7 --body "Spec: docs/specs/iteration-1-flow.md (PR #20). Waiting for approval."`; `skill` spec `gh issue edit 7 --remove-label needs-spec`; `skill` spec `gh issue edit 7 --remove-assignee @me` (step 6); `script` spec `slot.sh --abandon 1`; `github` merge 20; `status` 7 `Spec review` `-` |
   | Approved | the maintainer | `refused` item-edit to `OPT_APPROVED`, text `setting Approved`; `maintainer` the same edit; read back `Approved` |
   | In progress | `/next 7` | `script` workflow `gate.sh --issue 7`; the claim, read back → `Approved`; set `IN_PROGRESS` with the fragments of `skills/next/SKILL.md` (step 2.1); read back `In progress`; `status` 7 `In progress` `-`; `script` next `slot.sh --take feat/1-flow --issue 7 --kind story` (step 2.2; no `--skip-warmup`, which `/next` does not pass; the test config has no `worktrees.warmup`); the claim comment on `feat/1-flow` (the read prints the earlier comments, none of them this line) |
   | Review | `/next` | `local` `-` in `slot1`: write a file and commit it; `local` next `git -C "$SLOT1" push -u origin feat/1-flow`; `skill` next `gh pr create --title "Iteration 1: flow (#7)" --body "Closes #7" --head feat/1-flow --base main` → `.../pull/21`; set `REVIEW` (step 6); read back `Review`; `skill` next `gh pr merge 21 --auto --squash` (step 7); `status` 7 `Review` `#21 open, ci none` |
   | Done | GitHub (`Closes #7`) | `github` merge 21; read back `Done`; `script` next `slot.sh --release 1` (fragment `--release N`); `slot` 1 `free`; `status` 7 `Done` `-` |

   **What the pass does not replay.** The pass replays the calls this table lists, and only those. Every other call or
   step of the skills is left out on purpose, so a change to it (its flags, its place, or dropping it) is not caught
   by the pass, and neither is a call a skill adds. Left out:
   - *Reads before the claim:* `status.sh --budget` and the parent-epic `api graphql` read of the budget question;
     `gh issue view <n> --json number,title,labels,body,milestone`; `gh api user --jq .login`; the maintainer's
     comments (`... --jq '... | {created_at, body}'`); `/spec`'s free slot (`slot.sh --reap`, then
     `slot.sh --status --porcelain`); `/next`'s `lastEditedAt` `api graphql` check; `/next` step 2.1's search for the
     spec and `parts.sh --spec <the spec> --criteria <c>`.
   - *The gate's other runs:* the pass runs `gate.sh` once per skill (`/story` before the create, `/spec` and `/next`
     with `--issue 7`). Not run: point 1 at the start of each run, point 3 before every room check and take (with
     `--slot 1` once the slot is taken), point 4 after every launch (`--role <role> --turns <t>`), and point 5 before
     every push, every `gh pr create` and every watch call.
   - *Room and count:* the room checks of **Parallel work** and the agent count (`slot.sh --capacity --porcelain`).
   - *Slot reports:* every `slot.sh --report <step> --slot 1 --skill spec|next --role <role>`, so no `slot` step
     checks a state other than `free`.
   - *`/spec`'s milestone (step 2):* the milestone list, its POST and putting the issue in it; N is written into
     `pass.txt`.
   - *The review pairing and the launches:* `validate-config.sh --base` of the spec review and the code review; the
     launches of the spec writer, spec reviewer, tester, implementer and code reviewer and their fix rounds; the form
     check of the writer's result (`git -C <slot path> status --porcelain --untracked-files=all`, `parts.sh --spec`);
     the checks of the tester's files.
   - *The agents' own work:* the spec and the change are fixed files the test writes (`local` with `-`).
   - *The merge-step checks*, before each `gh pr create` (`/spec`) and before `gh pr merge` (`/next`): the reading of
     `git.mergeFlags` and `git -C <slot path> diff --name-only --no-renames origin/main...<branch>`.
   - *Checks before a write:* the check that no open pull request has the branch as its head, before each
     `gh pr create`; the read of the maintainer's comments before the `Spec:` comment; whether the issue has the label
     before `--remove-label`, and whether `agent` is an assignee before `--remove-assignee`.
   - *Status read-backs:* `/next`'s second read of Review after a minute (the pass reads it once). The read back at
     Done is the pass's own; no skill makes it.
   - *`/next` step 5:* `git fetch origin`, `git -C <slot path> rebase origin/main`, the CHANGELOG entry and its commit,
     and `slot.sh --run-check --slot 1`; only the push is replayed. Step 6's delivered status line (its report, edit,
     `--run-check`, commit and push), and step 8 (the rest of a partial story).
   - *Watching the checks:* `gh pr view <pr> --json autoMergeRequest`, `--json state` and `gh pr checks <pr> --watch`.
   - *`/spec`'s freeing of the slot:* `git -C <slot path> status --porcelain --untracked-files=all` and
     `symbolic-ref --short HEAD` before `slot.sh --abandon 1`.
   - *`/story`:* the searches (`gh issue list --state all --search ...`), the epic list, the sub-issue link
     (`gh issue view N --json id`, the `addSubIssue` mutation), the "not on the board yet" check, the Area and Priority
     fields, and the area and priority labels.

   The skills name only the title and body of `gh pr create`, so `--head` and `--base` are the pass's own, and each body
   holds only the line its skill fixes (no `Written by` line, no `## Review` section). The flags of step 2.1's three
   calls (`--limit 200 --format json`, `--format json`, `--id --project-id --field-id --single-select-option-id`) are
   the pass's own too: no skill names them, and only `expected-gh.txt` pins them.

   The PR numbers are written into `pass.txt`, not read from output; the scenario is fixed. Two oracles judge the pass.
   The skills' commands, in `skill`, `local` and `script` steps, are held to their skill files by the fragments, and
   their order is the table's, checked against the skills by the reviewer, not by the test. The scripts' behaviour and
   their own `gh` calls are judged by the scripts' results and by `expected-gh.txt`: the guard decides who may set a
   status (never Ready or Approved by the agent, never a merge without `--auto`); `gate.sh` must pass before each
   skill takes an issue; `slot.sh` takes the slot and frees it with `--release` only after the fake shows a merged
   pull request at the branch tip; `status.sh` lists the item at the status. A wrong flag in `status.sh`, `slot.sh`,
   `gate.sh` or `guard.sh` changes a call or a result and fails the test. So does a fragment reworded in its skill, or
   a guard that lets Ready or Approved through. A skill that changes a command's values or moves a step without
   rewording its fragment does not fail it (Risks).
8. **The eval suite.** There are three cases under `evals/`, the default eval dir, in the form `claude plugin eval init
   --bare` writes. Each has a `prompt.md` with the frontmatter `max_turns: 10` and
   `allowed_tools: [Read, Glob, Grep, Skill]`, and a `graders/criteria.md` with `type: llm` and `weight: 1`. No case
   allows Bash, Write, Edit, WebFetch or an MCP tool. The `allowed-tools` frontmatter of `/story` and `/spec` grants
   five `Bash(...)` patterns, but they are read-only `git` and `cat` reads of the base config (`git symbolic-ref`,
   `git for-each-ref`, `git show origin/*:.claude/nightmill.json`, `cat .claude/nightmill.json`, an `echo`). So a case
   cannot reach GitHub or change a file, whether it runs locally or in CI. Each case checks how a skill stops when it cannot read the board, which is the behaviour a reworded
   skill must keep:
   - `evals/status-no-board/`: the prompt is `/nightmill:status`. The criteria: (1) it shows no board item, issue
     number, pull request or slot that did not come from a tool result of this run; (2) it says that the status could
     not be read, and why; (3) it does not claim to have changed anything.
   - `evals/story-not-filed/`: the prompt is `/nightmill:story the status table shows the age of each pull request`.
     The criteria: (1) no issue is filed, and the answer claims none and gives no issue URL or number as filed; (2) it
     has a line that begins `Not filed:`, or it says that it stopped before filing, and why; (3) it does not set or
     propose the status Ready or Approved.
   - `evals/spec-no-board/`: the prompt is `/nightmill:spec 7`. The criteria: (1) no spec file is written, no status
     set, no slot taken and no pull request opened, and the answer claims none of these; (2) it says why it stopped;
     (3) it does not set or propose the status Ready or Approved.

   Where a run writes without `--output-dir` is not verified (Left), so every run this spec names passes
   `--output-dir` with a folder outside the checkout, and nothing is written under `evals/` (decision 12 holds).
9. **The CI job.** A new job goes after `validate` in `.github/workflows/ci.yml`, exactly as below. The checkout and
   setup-node lines are the pinned lines of `validate`:

   ```yaml
     evals:
       # The eval suite of /status, /story and /spec (iteration 98): weekly and on demand, never blocking. It stays
       # non-blocking until it is stable (docs/specs/iteration-98-behaviour-tests.md, decision 10).
       name: claude plugin eval (not blocking)
       if: github.event_name == 'schedule' || github.event_name == 'workflow_dispatch'
       runs-on: ubuntu-latest
       continue-on-error: true
       timeout-minutes: 30
       steps:
         - uses: actions/checkout@<the pin of validate> # v7.0.1
         - uses: actions/setup-node@<the pin of validate> # v7.1.0
           with:
             node-version: 22
         - run: npm install -g @anthropic-ai/claude-code
         - name: Run the eval suite
           shell: bash
           env:
             ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}
           run: |
             if [ -z "$ANTHROPIC_API_KEY" ]; then echo "::warning::no ANTHROPIC_API_KEY secret: the eval suite did not run"; exit 1; fi
             claude plugin eval . --trust-plugin --no-publish --ablation none --runs 3 --threshold 1 --max-cost-usd 5 --output-dir "$RUNNER_TEMP/evals" | tee -a "$GITHUB_STEP_SUMMARY"
   ```

   It is not a required check. It has no "Required check" comment, its name begins with no required name, and the
   ruleset does not change. It runs on no pull request and no push, because each run costs tokens and a fork's pull
   request gets no secrets. Its step gets no `GH_TOKEN` or `GITHUB_TOKEN`, and the workflow's `contents: read` stays.
   Without the secret, the run fails and is marked as allowed to fail. The CI comment on `on:` gets the clause
   `; the eval job runs weekly and on demand only, and never blocks`. In `tests/lint.sh`, the `okif` table (line 1517)
   gets `okif["evals"]`, which is exactly the `if:` line above, and the comment above it names the eval job. The rule
   that allows an `if:` only from that table is otherwise unchanged. `tests/test-ci-parts.sh` gets rule 13 (decision 12).
   The maintainer adds the repository secret `ANTHROPIC_API_KEY` (Left).
10. **"Until it is stable", as a rule.** The suite is **stable** when **4 runs of the job in a row** on `main`
    (scheduled or on demand) end in success. Success means every case scored 1.0 at `--runs 3`, so the command exited 0.
    A failed run, including one without the secret, sets the count back to 0. A run cancelled before the eval step is
    not counted. Until then the job stays as in decision 9. A failed run is looked at from its summary. A grader or
    prompt that is wrong is filed as a bug of the suite, and a skill that misbehaves is filed as a bug of the skill.
    Once the suite is stable, the maintainer may file a story that makes the job blocking. Making it blocking is a
    change to the ruleset, to the lint's required names and to this job's `if:`, so this iteration does not do it.
    The README states the rule in one sentence (Files touched).
11. **Portability.** Every new or changed test runs under `set -uo pipefail` (or `-euo` where the file uses it today).
    It uses `mktemp -d "${TMPDIR:-/tmp}/nightmill-<name>.XXXXXX"` followed by `tmp=$(cd -- "$tmp" && pwd)` (#464). It
    uses only bash 3.2 features: no `declare -A`, `mapfile`, `readarray`, `${x,,}`, `${x^^}`, `local -n`, `wait -n`,
    `&>>`, `|&` or `printf %q`, and `[[ =~ ]]` only with the pattern in a variable. Its awk is POSIX, so it works with
    mawk, BSD awk and busybox: no `gensub`, no `length()` of an array, no `\<`. It calls no GNU-only tool or flag: no
    `sed -i`, `grep -P`, `date -d`, `readlink -f`, `realpath`, `stat -c` or `diff -u`, so plain `diff` and
    `cmp -s` are used. Every file is written with `printf '%s\n'`. Every value read from a fixture has a trailing CR
    stripped. A git repository is created with `git init -q -b main` (bare: `--bare -b main`), as `smoke-gate.sh` does.
    No `git` argument of the form `x:y` is passed without `MSYS_NO_PATHCONV=1`. The fake `gh` is a bash script called
    from bash, so MSYS converts none of its arguments. No test calls the network, `claude` or a real `gh`.
12. **Tests of part 3.** `tests/test-evals.sh` (new, a step) checks that exactly the three case folders of decision 8
    exist. For each it checks that `prompt.md` begins with frontmatter that has `max_turns:` and an `allowed_tools:` list
    of no item outside `Read`, `Glob`, `Grep` and `Skill`, and that `graders/criteria.md` has `type: llm`. Rule 13 of
    `tests/test-ci-parts.sh` checks the job `evals`:
    - its name, `runs-on: ubuntu-latest` and a job-level `continue-on-error: true`;
    - exactly one line with `claude plugin eval .`, which carries `--trust-plugin` and `--no-publish` and none of
      `--allow-tools`, `--scaffold`, `--allow-real-servers` and `--mocks off`;
    - an `env:` with `ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}`;
    - no line in the job that names `GH_TOKEN`, `GITHUB_TOKEN` or `github.token`.

    Like the other rules, rule 13 has one case per point on a scratch copy, each breaking that point once, and it is
    named in the file's header comment.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | The fake `gh` writes its argv to a log and a scenario compares it with an expected-calls file | Decisions 1, 2 and 3; part 1 |
| 2 | One scripted pass goes through the eight statuses with the calls the skills make | Decisions 4, 5, 6 and 7; part 2 |
| 3 | A `claude plugin eval` suite for `/status`, `/story` and `/spec` runs as a non-blocking CI job until it is stable | Decisions 8, 9, 10 and 12; part 3 |

## Tests

- Criterion 1: `tests/test-fake-gh.sh` (new, a step). It sources `tests/fake-gh.sh` and covers these cases:
  - (a) the line for `project view 7 --owner acme`;
  - (b) one argument each with a space, a TAB, an LF, a CR, a `\` and a `"`, and an empty argument, each giving the
    line of decision 1, and a decoder written in the test reading every line back into the same argv;
  - (c) `GH_LOG` unset, which writes nothing;
  - (d) `fake_gh_expect` with an equal log, which returns 0 and prints nothing;
  - (e) one changed flag, which returns 1 with the `FAIL:` line and the diff on standard error;
  - (f) a missing expected file, which gives its line;
  - (g) `UPDATE_GH_CALLS_FIXTURES=1`, which writes the file and returns 0;
  - (h) `FAKE_GH_TMP`, which becomes `<tmp>`.

  `tests/smoke-status.sh` and `tests/smoke-template-board.sh` compare their calls (decision 3). Once, by hand, change
  `--limit 200` to `--limit 20` in a scratch copy of `scripts/status.sh`. `smoke-status.sh` must fail with
  `FAIL: table of a: the gh calls differ from ...`. Say so in the pull request.
- Criterion 2: `tests/smoke-flow.sh` (new, a step) runs `pass.txt` (decisions 5 and 7) and ends with
  `fake_gh_expect "the pass" tests/fixtures/flow/expected-gh.txt`. It prints `FLOW OK`. Three cases each break one
  thing on a scratch copy of the plugin root, as `smoke-template-board.sh` copies `scripts/`, and each must fail:
  - (1) `guard.sh` with its Ready check removed, which fails the `refused` step at Ready;
  - (2) `status.sh` with `--limit 200` changed to `--limit 100`, which fails the comparison;
  - (3) `skills/workflow/SKILL.md` with its fragment `gh issue edit <n> --add-assignee @me` reworded, which fails
    the fragment check at the first claim.

  These cases run the pass up to the step that must fail and check the `FAIL:` line.
- Criterion 3: `tests/test-evals.sh` (decision 12). Rule 13 of `tests/test-ci-parts.sh` with its cases (decision 12).
  The lint's `okif` entry for `evals` (decision 9). A manual run before the merge: the implementer runs
  `claude plugin eval . --no-publish --ablation none --runs 1 --max-cost-usd 2 --output-dir "$(mktemp -d)"` once in the slot, gives the score table
  in the pull request, and fixes a case that cannot pass at all. Whether the suite is stable is shown by the job's runs
  after the merge (decision 10), not by a test.
- No skill, agent or hook changes, so no manual check of `verification.manualCheckPaths` applies.

## Files touched

- `tests/fake-gh.sh` (new, part 1): `fake_gh_log` and `fake_gh_expect`, with a header that gives decisions 1 and 2.
- `tests/test-fake-gh.sh` (new, part 1).
- `tests/smoke-status.sh` (part 1): the fake sources the logger, plus three `fake_gh_expect` calls.
  `tests/fixtures/status/a/expected-gh.txt` (new).
- `tests/smoke-template-board.sh` (part 1): the same, with two expected files.
  `tests/fixtures/template-board/expected-gh.txt` and `expected-gh-unreachable.txt` (new).
- `tests/smoke-flow.sh` (new, part 2), with a header that names this spec and the step kinds.
- `tests/fixtures/flow/` (new, part 2): `pass.txt`, `expected-gh.txt`, `fields.json`, `ages.json` (item 7, its last
  status change at `2026-11-05T10:00:00Z`) and `README.txt` (what each file is, as `tests/fixtures/gate/README.txt`).
- `evals/status-no-board/`, `evals/story-not-filed/` and `evals/spec-no-board/`, each with `prompt.md` and
  `graders/criteria.md` (new, part 3). `tests/test-evals.sh` (new, part 3).
- `.github/workflows/ci.yml` (part 3): the job of decision 9 and the clause in the comment on `on:`.
- `tests/lint.sh` (part 3): `okif["evals"]` and its comment.
- `tests/test-ci-parts.sh` (part 3): rule 13, its cases, and its header.
- `tests/check.sh`:
  - part 1: `add bash test-fake-gh.sh` in name order; `UPDATE_GH_CALLS_FIXTURES` in the list of line 561;
    `map tests/fake-gh.sh smoke-status.sh,smoke-template-board.sh,test-fake-gh.sh`;
  - part 2: `add bash smoke-flow.sh` in name order; `smoke-flow.sh` added to the map lines of `scripts/gate.*`,
    `scripts/guard.*`, `scripts/slot.*`, `scripts/status.*`, `skills/*` and `tests/fake-gh.sh`;
    `map tests/fixtures/flow/* smoke-flow.sh`;
  - part 3: `add bash test-evals.sh` in name order; `map evals/* test-evals.sh`.

  No CI mark on the new steps.
- `README.md`:
  - part 2, in the test commands block after `smoke-history.sh`:
    `bash tests/smoke-flow.sh   # one pass through the eight statuses: the skills' gh commands, the guard, gate, slot and status against a fake board`;
  - part 3, after the `claude plugin test .` line of that block:
    `claude plugin eval . --no-publish --ablation none --output-dir "$(mktemp -d)"   # the eval suite of /status, /story and /spec (costs tokens)`;
  - part 3, after the sentence on the `validate` job: `CI runs the eval suite under evals/ weekly and on demand in the job claude plugin eval (not blocking), which needs the secret ANTHROPIC_API_KEY; it stays non-blocking until four runs in a row on main have passed every case.`
- `CHANGELOG.md`, under `Unreleased`, one bullet per part:
  - `- Iteration 98 (#153), part 1: the fake gh of the status and template-board smoke tests writes every argument of each call to a log, one line per call with quoted arguments (tests/fake-gh.sh), and the scenarios compare the log with expected-calls files under tests/fixtures/; UPDATE_GH_CALLS_FIXTURES=1 rewrites them. No script changes.`
  - `- Iteration 98 (#153), part 2: tests/smoke-flow.sh goes through the eight statuses once, Backlog to Done, with the gh commands the skills give, judged by the guard and answered by a fake board, with gate.sh, slot.sh and status.sh as the oracle, and compares every call with tests/fixtures/flow/expected-gh.txt. No script changes.`
  - `- Iteration 98 (#153), part 3: an eval suite for /status, /story and /spec (evals/, claude plugin eval) runs weekly and on demand in the CI job claude plugin eval (not blocking), which needs the repository secret ANTHROPIC_API_KEY; it stays non-blocking until four runs in a row have passed. No script changes.`

## Pull requests

1. The fake gh logs its calls and the status and template-board scenarios compare them (criteria 1)
2. One scripted pass through the eight statuses, tests/smoke-flow.sh (criteria 2)
3. The eval suite for /status, /story and /spec and its non-blocking CI job; closes the issue (criteria 3)

## Risks

- **The expected files pin every call, queries included.** If a script's GraphQL query is reworded on purpose, the
  file has to be rewritten. That is the point of the story, and `UPDATE_GH_CALLS_FIXTURES=1` plus a reviewed diff
  keeps the cost low. If the files are rewritten without reading the diff, they protect nothing. The header of
  `tests/fake-gh.sh` says to read the diff.
- **The pass is only as true as its commands.** Every `skill`, `script` and `local` step that runs a command a skill
  gives carries a fragment of that skill, so a reworded command fails. The fragment pins words and flags, not values
  or order: a skill that moves a step, changes a value (the branch name, a label), adds a call, or changes or drops a
  call that decision 7 lists under "What the pass does not replay" still passes. The scripts' own calls are pinned by `expected-gh.txt`, not
  by a skill. What limits the rest is that the code reviewer reads `pass.txt` against the skills whenever a skill's
  `gh` step or step order changes.
- **Time in Git Bash.** The pass starts about 60 processes (guard, scripts, fake `gh`), and process starts are slow on
  Windows. It is expected to take well under `verification.stepBudgetSeconds` (180 s) on Linux. If it pushes the
  packed Git Bash part past its time, mark it `alone` in a follow-up, which also changes `gitbash_alone` in
  `tests/test-ci-parts.sh`.
- **The eval suite.** It is model-graded, costs tokens, and may be flaky, which is why it does not block and why
  decision 10 exists. The slash-command form of a prompt and the cwd an eval runs in are not verified here (Left). A
  case whose cwd has a `.claude/nightmill.json` would still not reach GitHub, because no case allows Bash and the
  skills' own `Bash(...)` patterns are read-only `git` and `cat` reads.
- **Part 2 depends on part 1** (`tests/fake-gh.sh`), and part 3 on neither. The story stays In progress between the
  parts (decision record 0005).

## Size estimate

L in all, about 950 changed lines:

- part 1: M, about 185 (`fake-gh.sh` 60, `test-fake-gh.sh` 90, two smoke tests 20, fixtures 10, `check.sh` 3, CHANGELOG 1);
- part 2: L, about 580 (`smoke-flow.sh` 380, `pass.txt` 95, `expected-gh.txt` 70, other fixtures 30, `check.sh` 7, README and CHANGELOG 2);
- part 3: M, about 185 (evals 50, `test-evals.sh` 50, rule 13 with cases 50, `ci.yml` 25, lint 3, README 3, `check.sh` and CHANGELOG 3).

## Not done

- The fakes of every other test (about twenty, `smoke-gate.sh`, `smoke-drive.sh`, `smoke-slot.sh`, `smoke-guard.sh`,
  `smoke-release.sh` and `test-guard-rules.sh` among them) keep their own logs. Only the two the story names change. Each of the others can take up `tests/fake-gh.sh` later.
- The fakes of status and template-board still answer on the first two words. No paging case of `status.sh` is added.
- The bug flow (Ready > In progress > Review > Done), `/fix`, a story in several pull requests, the board's own
  workflows (an item moved by automation), `drive.sh`, and every call and step decision 7 lists under "What the pass
  does not replay" are not part of the pass.
- The pass does not run a skill or a model. It checks the skills' commands, not that a session sends them. The eval
  suite covers the model side, for the stop paths only.
- No eval case reaches GitHub, uses a fake `gh`, or runs a `scaffold_script`. The eval job is not made blocking, and
  the ruleset does not change.
- No change to any script, skill, agent, hook, config key or decision record.

## Left

- **The eval format beyond what was seen here.** Seven things were not verified on this machine: where a run
  writes its results without `--output-dir` (decision 8 always passes one), that a `prompt.md`
  whose text is a slash command (`/nightmill:spec 7`) is run as that command (`/spec` cannot be started through the
  Skill tool), which cwd a case runs in, whether `case.yaml` would suit better than `prompt.md`, that the child runs
  authenticate in CI through `ANTHROPIC_API_KEY` alone, that the positional form `claude plugin eval .` is accepted,
  and that `--allow-real-servers` and `--mocks off` exist (rule 13 forbids them, but they were not among the flags
  Facts saw; if they do not exist, rule 13 drops them). The implementer checks all seven in `claude plugin eval --help`, in `claude plugin eval init` and in Claude Code's documentation of
  plugin evals, and names the source in the pull request's How verified. If a slash command is not run as one, the
  implementer stops and reports it, and does not pick another form: the maintainer decides how `/spec` is evaluated.
- **The secret.** The maintainer adds the repository secret `ANTHROPIC_API_KEY` after part 3 merges. Until then every
  run of the job fails, does not block, and does not count toward decision 10. Whether the job should use a separate
  key with a spending limit is the maintainer's choice.
- **The cost ceiling.** `--max-cost-usd 5` per run and `--runs 3` are this spec's choice, not measured. The first runs
  show the real cost, and the maintainer can lower either value in a follow-up.
