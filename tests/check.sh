#!/usr/bin/env bash
# tests/check.sh - the local equivalent of CI, in one command (verification.check in .claude/nightmill.json).
#   tests/check.sh [--quick | --only <step|@group>[,...] | --affected [--within <step|@group>[,...]]] [--jobs <1-16>] [--summary <file>] [--quiet]
# The steps are the lines of the step list below (between '# steps: begin' and '# steps: end'; tests/lint.sh reads it
# and fails on a test file that runs nowhere), then the two claude steps:
#   lint                      tests/lint.sh
#   bash <file>               the bash smoke tests and regression tests (they need git and the tools every POSIX shell has, no jq)
#   claude plugin validate    claude plugin validate --strict (when claude is on the PATH)
#   claude plugin test        claude plugin test . (the module test hooks/panel.test.tsx; when claude has it)
# Up to L steps run at the same time (iteration 42): L is --jobs N, else verification.checkJobs, else 4; the last two
# are capped at the machine's processors, and any UPDATE_*_FIXTURES=1 makes L 1. With L = 1 the steps run one after
# another in the foreground; with more, each step's output goes to a file of its own and is printed whole, in the
# order of the list, whatever order the steps finish in. The steps marked 'first' are started before the others. The
# two claude steps run one after the other in one job. A step line is
# add <kind> <name>[ first][ slow][ jq][ nogitbash][ alone], the marks in this order, each at most once: a step marked
# 'slow' (iteration 62) does not run in a selective --affected run (with or without --within), which lists it as
# LEFT OUT:; the full check, --only and the fallbacks of --affected run it as any step. The CI marks (iteration 70,
# bash lines only, never nogitbash with alone) say where CI runs a step: 'jq' in the Ubuntu job before it hides jq
# (every other bash step runs with jq hidden, here too: step_cmd),
# 'nogitbash' in no Git Bash part, 'alone' in a Git Bash part of its own. The bash lines are in name order (LC_ALL=C).
# The groups, which --only and --within take where they take a step name (CI names groups, never a step):
#   @with-jq       the bash steps marked jq          @without-jq   the other bash steps
#   @gitbash-<k>   Git Bash part k: parts 1 to A are the A steps marked alone, one each, in list order, and part A + 1
#                  is every other bash step not marked nogitbash (when there is one); no other part exists
# An unknown group, a part beyond the last and a group with no step are usage errors.
#   --quick        the lint and the bash smoke tests only; never prints the line of a passed full check
#   --only a,b     exactly the named steps (CI runs its smoke jobs this way, with groups)
#   --affected     the lint and the steps the paths changed against origin/<git.baseBranch> map to (iteration 59): the
#                  changed paths are git diff --name-only against the merge base plus the untracked files, and the map
#                  between '# affects: begin' and '# affects: end' below turns each into steps (map <pattern> <steps>,
#                  shared <pattern>, lintonly <pattern>; a pattern is a case pattern on the whole path, a changed
#                  tests/<step> runs itself; a bash step that no map line names runs for every path, iteration 75).
#                  A shared path, a path in no line of the map, or no merge base runs the full check instead. Never prints the line of a passed full check unless it ran the full check.
#                  A changed tests/check.sh whose only change against the merge base is added 'add bash' lines inside
#                  the step list selects the added steps instead of running the full check (iteration 125).
#   --within a,b   with --affected only (iteration 60; CI's smoke jobs on a pull request): of the named steps, those the
#                  changed paths select (the lint only when it is named). Where
#                  --affected alone would run the full check, it runs --only a,b instead. With --summary, the section
#                  also says which steps ran, which were left out, and why.
# verification.platform is not read (iteration 68): the steps are the same on every platform (on Windows the bash
# tests run in Git Bash), and what the machine cannot run is listed as SKIPPED.
#   --jobs N       the limit for this run, 1 to 16, not capped
#   --summary F    appends the check's wall time and its five slowest steps to the Markdown file F, before the
#                  verdict line, whatever the verdict (iteration 55; CI passes $GITHUB_STEP_SUMMARY); an interrupted
#                  check writes none
#   --quiet        (iteration 109) the same steps, the same order and limit, but only the 'check: ' lines before the
#                  first step (the fallback line and the mode line, not the selection lines of --affected), the result
#                  line of each failed step, in list order, and the summary line; an interruption prints only
#                  CHECK INTERRUPTED. The steps' output, the ok lines, the Times: block, the budget line and the
#                  SKIPPED: and LEFT OUT: lines are not printed; --summary and the time record are written as without it
# Exit code is non-zero when any step that ran failed (2 for a usage error). Skipped steps are listed at the end. Each
# result line carries the step's time, and a Times: block after the last step lists every step's time and the total
# (iteration 41; the total is the wall time from the start to the end of the last step).
# For the tests only: NIGHTMILL_CHECK_STEPS names a file of <name> TAB <command> [TAB <kind> [TAB <reason> [TAB first
# [TAB slow [TAB <CI marks>]]]]] lines (kind lint, bash or claude; bash when left out; a step with a reason is not run
# and is listed as SKIPPED: <reason>; first marks a step to start first and slow marks a slow step, as in the step
# list; the CI marks are a space-separated subset of jq nogitbash alone, in that order; empty fields keep their
# place); the check then runs exactly those steps (bash -c <command>) instead of its own. NIGHTMILL_CLOCK_FILE (see
# scripts/lib/ledger.sh) is the clock the times are read from. With NIGHTMILL_CHECK_STEPS set, NIGHTMILL_CHECK_MAP
# names a file of map lines read instead of the map below (unset: an empty map). NIGHTMILL_CHECK_PATHS names a file
# whose lines are the changed paths of --affected; git is then not called. slot.sh --run-check --docs-since sets it
# (iteration 126). NIGHTMILL_CHECK_RECORD names the file of the
# time record (below); with it or NIGHTMILL_CHECK_STEPS set, git is not asked for the record's place, and with it unset
# no record is written. CI sets none of them.
# The time budget (iteration 74): verification.checkBudgetSeconds (one full or --affected run) and
# verification.stepBudgetSeconds (one step), each a whole number from 0 to 86400 (0: no budget; another value is 0,
# with one note). With a budget set, the line 'check: OVER BUDGET: <part>[; <part>]...' follows the total line of the
# Times: block when anything took more seconds than its budget: 'the check took <d> (budget <b>)' (full or --affected
# runs only), then '<step> took <d> (budget <b>)' for each step over, in list order. It never fails the check. A full or
# --affected run that was not interrupted then writes one line, <stamp> TAB <mode> TAB <passed|failed> TAB <total
# seconds> TAB <slowest step> TAB <its seconds>, to <git common dir>/nightmill-check.tsv (scripts/status.sh shows it).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
. scripts/lib/ledger.sh
. scripts/lib/json.sh

USAGE='usage: tests/check.sh [--quick | --only <step|@group>[,...] | --affected [--within <step|@group>[,...]]] [--jobs <1-16>] [--summary <file>] [--quiet]'
usage() { echo "$USAGE" >&2; exit 2; }
whole_1_16() { [[ "$1" =~ ^[1-9][0-9]?$ ]] && [ "$1" -le 16 ]; }

mode=full; only=""; within=""; jobs=""; summary=""; quiet=0; seen=" "
while [ $# -gt 0 ]; do
  case $1 in
    --quick|--only|--affected|--within|--jobs|--summary|--quiet)
      case $seen in *" $1 "*) usage ;; esac
      seen="$seen$1 " ;;
  esac
  case $1 in
    --quick) mode=quick; shift ;;
    --affected) mode=affected; shift ;;
    --quiet) quiet=1; shift ;;
    --only) { [ $# -ge 2 ] && [ -n "$2" ]; } || usage; only=$2; mode=only; shift 2 ;;
    --within) { [ $# -ge 2 ] && [ -n "$2" ]; } || usage; within=$2; shift 2 ;;
    --jobs) [ $# -ge 2 ] || usage; whole_1_16 "$2" || usage; jobs=$2; shift 2 ;;
    --summary) { [ $# -ge 2 ] && [ -n "$2" ]; } || usage; summary=$2; shift 2 ;;
    *) usage ;;
  esac
done
case $seen in *" --quick "*) case $seen in *" --only "*) usage ;; esac ;; esac
case $seen in *" --affected "*) case $seen in *" --quick "*|*" --only "*) usage ;; esac ;; esac
case $seen in *" --within "*) case $seen in *" --affected "*) ;; *) usage ;; esac ;; esac

# The step list: k_kind, k_name, k_first ('first' or empty), k_slow ('slow' or empty), k_jq, k_nogb and k_alone (the
# CI marks jq, nogitbash and alone, or empty), k_skip (a reason, or empty), k_cmd (fixture steps only)
n=0
add() { # add <kind> <name> [first] [slow] [jq] [nogitbash] [alone]
  local w rest=" first slow jq nogitbash alone " bad=""
  k_first[n]=""; k_slow[n]=""; k_jq[n]=""; k_nogb[n]=""; k_alone[n]=""
  # each mark at most once and in this order: what is left of the order after a mark is the marks that may follow it
  for w in "${@:3}"; do
    case $rest in *" $w "*) rest=" ${rest#*" $w "}" ;; *) bad=1; break ;; esac
    case $w in
      first) k_first[n]=first ;;
      slow) case $1 in bash) k_slow[n]=slow ;; esac ;; # a lint or claude step is never slow
      jq) k_jq[n]=jq ;;
      nogitbash) k_nogb[n]=nogitbash ;;
      alone) k_alone[n]=alone ;;
    esac
  done
  # the CI marks go on bash lines only, and a step that runs in no Git Bash part has no part of its own
  if [ "$1" != bash ] && [ -n "${k_jq[n]}${k_nogb[n]}${k_alone[n]}" ]; then bad=1; fi
  if [ -n "${k_nogb[n]}" ] && [ -n "${k_alone[n]}" ]; then bad=1; fi
  [ -z "$bad" ] || { echo "check: the step list is malformed: add $*" >&2; exit 2; }
  k_kind[n]=$1; k_name[n]=$2; k_skip[n]=""; k_cmd[n]=""
  n=$((n + 1))
}

has_companion_python() {
  local p
  for p in python3 python "py -3"; do
    # shellcheck disable=SC2086
    $p -c 'import sys, sqlite3; sys.exit(0 if sys.version_info[:2] >= (3, 9) else 1)' >/dev/null 2>&1 </dev/null && return 0
  done
  return 1
}

real_steps() {
# steps: begin
add lint lint
add bash smoke-approval.sh
add bash smoke-check.sh alone
add bash smoke-companion.sh
add bash smoke-control.sh
add bash smoke-dashboard.sh
add bash smoke-drive-stuck.sh alone
add bash smoke-drive.sh alone
add bash smoke-event.sh
add bash smoke-flow.sh
add bash smoke-gate.sh
add bash smoke-guard.sh
add bash smoke-history.sh
add bash smoke-hook.sh
add bash smoke-json.sh jq
add bash smoke-line.sh
add bash smoke-load.sh
add bash smoke-models.sh
add bash smoke-new-worktree.sh
add bash smoke-notes.sh
add bash smoke-panel.sh
add bash smoke-parts.sh
add bash smoke-pick.sh
add bash smoke-pr-body.sh alone
add bash smoke-prompt.sh
add bash smoke-release.sh alone
add bash smoke-render.sh
add bash smoke-resume.sh
add bash smoke-retro.sh
add bash smoke-room.sh
add bash smoke-run.sh
add bash smoke-runner-container.sh slow
add bash smoke-slot.sh first alone
add bash smoke-stages.sh
add bash smoke-status.sh first alone
add bash smoke-step.sh
add bash smoke-strays.sh
add bash smoke-template-board.sh
add bash smoke-tester-files.sh
add bash smoke-validate.sh alone
add bash smoke-verdict.sh
add bash smoke-watch-checks.sh
add bash test-approval.sh
add bash test-baseconfig-pathconv.sh
add bash test-board-listing.sh
add bash test-bug-skill.sh
add bash test-changelog-refs.sh
add bash test-checkpoints.sh
add bash test-ci-parts-sed-portable.sh
add bash test-ci-summary.sh
add bash test-claim.sh
add bash test-decision-dialogs.sh
add bash test-evals.sh
add bash test-fake-gh.sh
add bash test-fix-pick.sh
add bash test-fixed-lines.sh
add bash test-gh-bounded.sh
add bash test-gh-call-keeps-caller-tmp.sh alone
add bash test-gh-timeout-case9-diagnostics.sh
add bash test-gh-timeout-slack.sh
add bash test-gh-timeout-slow-teardown.sh
add bash test-gh-timeout-watchdog-sleep.sh
add bash test-gh-timeout.sh
add bash test-gitbash-part-estimates.sh
add bash test-gitbash-part-times.sh
add bash test-gitbash-step-times-one-file.sh
add bash test-guard-rules.sh alone
add bash test-json-bom.sh
add bash test-json-speed.sh
add bash test-lib-load.sh
add bash test-lib-low-defects.sh
add bash test-lines-today.sh
add bash test-lint-first-match-pipe.sh
add bash test-lint-pipefail.sh
add bash test-lint-strict.sh
add bash test-lint-words.sh
add bash test-lintcopy-output.sh slow nogitbash
add bash test-manual-check-line.sh
add bash test-mktemp-template.sh
add bash test-next-status-line.sh
add bash test-pick-calls.sh
add bash test-pr-body-calls.sh
add bash test-prompt-calls.sh
add bash test-prompt-templates.sh
add bash test-prompts-today.sh
add bash test-rebase-conflict.sh
add bash test-release-low-defects.sh
add bash test-release-resume.sh
add bash test-render-quoting.sh
add bash test-restricted-path-git.sh
add bash test-resume-calls.sh
add bash test-resume-stuck.sh
add bash test-role-defaults-lint.sh
add bash test-schema-described.sh
add bash test-script-help.sh
add bash test-script-modes.sh
add bash test-sed-portable.sh
add bash test-shared-steps-sentences.sh
add bash test-skill-config-fallback.sh
add bash test-slot-behind.sh
add bash test-slot-issue-claim.sh
add bash test-slot-low-defects.sh
add bash test-slot-number.sh
add bash test-smoke-release-locale.sh
add bash test-smoke-resume-slot-spelling.sh
add bash test-smoke-slot-interruption.sh
add bash test-smoke-slot-locale.sh
add bash test-smoke-slot-private-var-spelling.sh
add bash test-smoke-slot-tmp-spelling.sh
add bash test-smoke-tester-files-spelling.sh alone
add bash test-spec-114-status.sh
add bash test-spec-review-meaning.sh
add bash test-spec-size-bash32.sh
add bash test-spec-template.sh first
add bash test-status-controls.sh
add bash test-status-tmp-slash.sh
add bash test-step-calls.sh
add bash test-story-dedup.sh
add bash test-strays-no-ps-env.sh
add bash test-tester-files-calls.sh
add bash test-triage-skill.sh
add bash test-verdict-lines.sh
add bash test-watch-checks.sh
add bash test-wc-padding.sh
add bash test-worker-merge.sh
# steps: end
  # iteration 140 (#520): the companion's test needs Python 3.9 or later with sqlite3; CI never skips it
  if [ -z "${CI:-}" ] && ! has_companion_python; then
    local i
    for ((i = 0; i < n; i++)); do
      [ "${k_name[i]}" != smoke-companion.sh ] || k_skip[i]="smoke-companion.sh (no Python 3.9 or later with sqlite3)"
    done
  fi
  # iteration 156 (#734): the container runner's step needs a container tool that answers; CI runs it on Ubuntu
  if [ -z "${CI:-}" ] && ! docker version >/dev/null 2>&1 </dev/null; then
    local j
    for ((j = 0; j < n; j++)); do
      [ "${k_name[j]}" != smoke-runner-container.sh ] || k_skip[j]="smoke-runner-container.sh (docker does not answer)"
    done
  fi
  add claude "claude plugin validate"
  add claude "claude plugin test"
  if command -v claude >/dev/null 2>&1; then
    if ! claude plugin test --help >/dev/null 2>&1 </dev/null; then
      k_skip[n - 1]="claude plugin test not available"
    fi
  else
    k_skip[n - 2]="claude plugin validate (claude is not installed)"
    k_skip[n - 1]="claude plugin test not available"
  fi
}

# The map of --affected (iteration 59, decision 3; tests/lint.sh reads it and fails on a claude step that no map line
# names and on a script that maps to no step). A bash step that no map line names runs in every selective run
# (iteration 75), so a new test needs no line here; a map line narrows it to the paths the line names. map <pattern> <step>[,<step>...]: a changed path that matches selects
# the steps; shared <pattern>: a changed path that matches runs the full check; lintonly <pattern>: a changed path
# that matches and matches no map line runs the lint alone. A pattern is a case pattern on the whole path ('*' also
# matches '/'); a script is scripts/<x>.*. The map lines name
# the repository paths each test file names. A changed tests/check.sh whose only change against the merge base is
# added 'add bash' lines inside the step list selects the added steps instead of running the full check (iteration 125).
affects_map() {
  cat <<'MAP'
# affects: begin
shared scripts/lib/*
shared tests/check.sh
shared tests/check.ps1
shared .github/workflows/*
shared .claude-plugin/plugin.json
lintonly docs/*
map .claude-plugin/* claude plugin validate,claude plugin test
map .claude-plugin/plugin.json smoke-release.sh,test-release-resume.sh,test-release-low-defects.sh
lintonly .claude/CLAUDE.md
map .github/workflows/ci.yml smoke-check.sh,test-evals.sh
map CHANGELOG.md smoke-release.sh,test-release-resume.sh,test-release-low-defects.sh,test-changelog-refs.sh
map CONTRIBUTING.md smoke-check.sh
map README.md smoke-release.sh,smoke-check.sh,test-release-resume.sh,test-release-low-defects.sh,test-resume-stuck.sh,test-story-dedup.sh,test-spec-template.sh,test-watch-checks.sh,test-guard-rules.sh,test-rebase-conflict.sh,test-claim.sh,test-schema-described.sh,test-approval.sh,test-checkpoints.sh,test-verdict-lines.sh,test-bug-skill.sh,test-triage-skill.sh,test-spec-review-meaning.sh
map agents/* test-script-modes.sh,test-guard-rules.sh,claude plugin validate,claude plugin test
map agents/spec-reviewer.md test-spec-template.sh,test-approval.sh
map agents/worker.md test-worker-merge.sh
map companion/* smoke-companion.sh,smoke-drive-stuck.sh,test-spec-review-meaning.sh
map evals/* test-evals.sh
map hooks/* claude plugin validate,claude plugin test
map hooks/hooks.json smoke-hook.sh,smoke-guard.sh,test-guard-rules.sh
map docs/comparisons/* lint,smoke-models.sh
map schema/nightmill.schema.json smoke-json.sh,smoke-validate.sh,smoke-template-board.sh,smoke-check.sh,test-watch-checks.sh,test-gh-timeout.sh,test-schema-described.sh
map scripts/approval.* smoke-approval.sh,test-approval.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/control.* smoke-control.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/dashboard.* smoke-dashboard.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/drive.* test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,smoke-drive-stuck.sh,smoke-drive.sh,test-script-help.sh,test-gh-bounded.sh,test-pick-calls.sh
map scripts/event.* smoke-event.sh,smoke-slot.sh,smoke-gate.sh,smoke-drive.sh,smoke-retro.sh,smoke-pick.sh,smoke-stages.sh,smoke-history.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map schema/events.json smoke-event.sh,smoke-slot.sh,smoke-gate.sh,smoke-drive.sh,smoke-retro.sh,smoke-pick.sh,smoke-stages.sh,smoke-history.sh,smoke-companion.sh
map tests/fixtures/events/* smoke-event.sh,smoke-stages.sh,smoke-history.sh,smoke-companion.sh
map scripts/gate.* test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,smoke-gate.sh,test-script-help.sh,test-gh-bounded.sh,smoke-flow.sh,smoke-step.sh,smoke-pick.sh,smoke-watch-checks.sh
map scripts/guard.* smoke-pr-body.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,smoke-guard.sh,smoke-verdict.sh,test-guard-rules.sh,test-gh-timeout.sh,test-gh-bounded.sh,smoke-flow.sh
map scripts/history.* test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,smoke-drive.sh,smoke-history.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/lib/baseconfig.sh smoke-notes.sh,smoke-pr-body.sh,test-baseconfig-pathconv.sh,smoke-resume.sh,smoke-verdict.sh
map scripts/lib/json.awk smoke-json.sh,smoke-resume.sh
map scripts/lib/json.sh smoke-json.sh,smoke-slot.sh,smoke-status.sh,smoke-dashboard.sh,smoke-panel.sh,test-json-bom.sh,test-json-speed.sh,smoke-history.sh,test-baseconfig-pathconv.sh,smoke-resume.sh
map scripts/lib/ledger.sh smoke-history.sh,smoke-notes.sh
map scripts/lib/lines.* smoke-line.sh,test-lines-today.sh,test-fixed-lines.sh
map scripts/lib/load.sh smoke-load.sh,smoke-room.sh,smoke-control.sh,test-lib-load.sh
map scripts/lib/role-compare.awk smoke-models.sh
map scripts/lib/retro.awk smoke-retro.sh,smoke-status.sh,smoke-drive.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/lib/strays.awk smoke-strays.sh,smoke-room.sh,smoke-status.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh
map scripts/line.* smoke-line.sh,test-lines-today.sh,test-fixed-lines.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map scripts/load.* smoke-load.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/models.* smoke-models.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/new-worktree.* test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-slot-low-defects.sh,smoke-new-worktree.sh,test-script-help.sh,test-gh-bounded.sh,smoke-run.sh
map scripts/lib/parts.awk smoke-parts.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,smoke-resume.sh
map scripts/lib/prbody.awk smoke-pr-body.sh
map scripts/lib/prompt.* smoke-prompt.sh,test-prompts-today.sh,test-prompt-templates.sh
map scripts/parts.* smoke-pr-body.sh,smoke-parts.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh,smoke-resume.sh
map scripts/notes.* smoke-notes.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/panel.* smoke-panel.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/pick.* smoke-pick.sh,smoke-drive.sh,smoke-flow.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/pr-body.* smoke-pr-body.sh,test-pr-body-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map scripts/prompt.* smoke-prompt.sh,test-prompts-today.sh,test-prompt-templates.sh,test-prompt-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map scripts/release.* smoke-release.sh,test-lint-pipefail.sh,test-release-resume.sh,test-release-low-defects.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/render-templates.* smoke-render.sh,test-lint-pipefail.sh,test-render-quoting.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/resume.* smoke-resume.sh,test-resume-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh,test-smoke-resume-slot-spelling.sh
map scripts/retro.* smoke-retro.sh,smoke-status.sh,smoke-drive.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/room.* smoke-room.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,smoke-drive.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/run.* smoke-run.sh,smoke-runner-container.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map scripts/lib/runner-container.sh smoke-run.sh,smoke-runner-container.sh
map scripts/session-start.* smoke-hook.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-gh-bounded.sh
map scripts/slot.* smoke-slot.sh,smoke-control.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-skill-config-fallback.sh,test-slot-number.sh,smoke-drive-stuck.sh,smoke-drive.sh,test-slot-low-defects.sh,test-slot-issue-claim.sh,test-script-help.sh,test-gh-bounded.sh,smoke-flow.sh,test-smoke-slot-tmp-spelling.sh,test-smoke-slot-private-var-spelling.sh,smoke-step.sh,smoke-watch-checks.sh,smoke-resume.sh
map scripts/stages.* smoke-slot.sh,smoke-stages.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/status.* smoke-status.sh,smoke-dashboard.sh,test-lint-pipefail.sh,test-status-controls.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-timeout.sh,test-gh-bounded.sh,test-status-tmp-slash.sh,smoke-flow.sh
map scripts/step.* smoke-step.sh,smoke-flow.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh,smoke-watch-checks.sh
map scripts/strays.* smoke-strays.sh,smoke-room.sh,smoke-status.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/template-board.* smoke-template-board.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/tester-files.* smoke-pr-body.sh,smoke-tester-files.sh,smoke-verdict.sh,test-tester-files-calls.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map scripts/validate-config.* smoke-validate.sh,smoke-models.sh,test-lint-pipefail.sh,test-json-bom.sh,test-script-modes.sh,test-mktemp-template.sh,test-board-listing.sh,test-script-help.sh,test-gh-bounded.sh
map scripts/verdict.* smoke-pr-body.sh,smoke-verdict.sh,test-verdict-lines.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh
map scripts/watch-checks.* smoke-watch-checks.sh,test-lint-pipefail.sh,test-script-modes.sh,test-mktemp-template.sh,test-script-help.sh,test-gh-bounded.sh
map skills/* test-fixed-lines.sh,test-prompt-calls.sh,test-script-modes.sh,test-watch-checks.sh,test-guard-rules.sh,claude plugin validate,claude plugin test,smoke-flow.sh
map skills/bug/* test-bug-skill.sh,test-skill-config-fallback.sh,test-decision-dialogs.sh
map skills/check/* smoke-check.sh
map skills/fix/* test-fix-pick.sh,test-watch-checks.sh,test-manual-check-line.sh,test-rebase-conflict.sh,test-claim.sh,test-slot-behind.sh,test-verdict-lines.sh,test-decision-dialogs.sh,test-step-calls.sh,smoke-flow.sh,test-pick-calls.sh,test-tester-files-calls.sh,test-pr-body-calls.sh
map skills/init/* smoke-check.sh,test-skill-config-fallback.sh,test-guard-rules.sh,test-rebase-conflict.sh,test-approval.sh,test-checkpoints.sh,test-decision-dialogs.sh
map skills/next/* test-resume-stuck.sh,test-watch-checks.sh,test-next-status-line.sh,test-manual-check-line.sh,test-rebase-conflict.sh,test-claim.sh,test-slot-behind.sh,test-approval.sh,test-checkpoints.sh,test-verdict-lines.sh,test-decision-dialogs.sh,test-step-calls.sh,smoke-flow.sh,test-pick-calls.sh,test-resume-calls.sh,test-tester-files-calls.sh,test-pr-body-calls.sh
map skills/shared/* test-resume-stuck.sh,test-watch-checks.sh,test-next-status-line.sh,test-manual-check-line.sh,test-rebase-conflict.sh,test-claim.sh,test-slot-behind.sh,test-approval.sh,test-checkpoints.sh,test-verdict-lines.sh,test-decision-dialogs.sh,test-fix-pick.sh,test-step-calls.sh,smoke-flow.sh,test-tester-files-calls.sh,test-pr-body-calls.sh
map skills/retro/* test-decision-dialogs.sh
map skills/spec/* test-resume-stuck.sh,test-spec-template.sh,test-watch-checks.sh,test-guard-rules.sh,test-claim.sh,test-slot-behind.sh,test-approval.sh,test-decision-dialogs.sh,test-step-calls.sh,smoke-flow.sh,test-pick-calls.sh,test-resume-calls.sh,test-spec-review-meaning.sh
map skills/status/* test-resume-stuck.sh
map skills/triage/* test-triage-skill.sh,test-skill-config-fallback.sh,test-board-listing.sh
map skills/story/* test-story-dedup.sh,smoke-retro.sh,test-triage-skill.sh,test-decision-dialogs.sh
map skills/workflow/* smoke-validate.sh,test-board-listing.sh,test-resume-stuck.sh,test-watch-checks.sh,test-guard-rules.sh,test-manual-check-line.sh,test-rebase-conflict.sh,test-claim.sh,test-slot-behind.sh,test-approval.sh,test-checkpoints.sh,test-verdict-lines.sh,test-bug-skill.sh,test-triage-skill.sh,test-decision-dialogs.sh,test-step-calls.sh,smoke-flow.sh,test-pick-calls.sh,test-resume-calls.sh,test-pr-body-calls.sh,test-next-status-line.sh,test-spec-review-meaning.sh
map templates/agent-rules.md smoke-render.sh
map templates/ISSUE_TEMPLATE/* smoke-render.sh,test-render-quoting.sh
map templates/board-template.json smoke-template-board.sh
map templates/nightmill.example.json smoke-json.sh,smoke-validate.sh,smoke-models.sh,smoke-check.sh,test-json-bom.sh,test-board-listing.sh,test-watch-checks.sh
map templates/prompts/* test-prompts-today.sh,test-prompt-templates.sh,test-prompt-calls.sh
map templates/spec.md test-spec-template.sh,test-approval.sh
map tests/*.sh test-lint-pipefail.sh,test-mktemp-template.sh,test-restricted-path-git.sh
map tests/ci-jobs-summary.sh test-ci-summary.sh
map tests/fake-gh.sh smoke-status.sh,smoke-template-board.sh,test-fake-gh.sh,smoke-flow.sh,smoke-approval.sh,smoke-step.sh,smoke-pick.sh,smoke-watch-checks.sh,smoke-resume.sh
map tests/shared-step.sh test-checkpoints.sh
map tests/fixtures/approval/* smoke-approval.sh
map tests/fixtures/ci-summary/* test-ci-summary.sh
map tests/fixtures/companion/* smoke-companion.sh
map tests/fixtures/dashboard/* smoke-dashboard.sh
map tests/fixtures/deps/* smoke-pick.sh,smoke-status.sh,smoke-drive-stuck.sh,smoke-drive.sh,smoke-flow.sh,smoke-dashboard.sh,test-status-controls.sh,test-gh-timeout.sh
map tests/fixtures/drive/* smoke-drive-stuck.sh,smoke-drive.sh
map tests/fixtures/flow/* smoke-flow.sh
map tests/fixtures/gate/* smoke-gate.sh,smoke-history.sh
map tests/fixtures/history/* smoke-history.sh
map tests/fixtures/lines/* test-lines-today.sh,test-fixed-lines.sh
map tests/fixtures/runner/* smoke-run.sh,smoke-runner-container.sh
map tests/fixtures/no-jq/* smoke-check.sh
map tests/fixtures/panel/* smoke-panel.sh
map tests/fixtures/models/* smoke-models.sh,test-role-defaults-lint.sh
map tests/fixtures/pick/* smoke-pick.sh
map tests/fixtures/pr-body/* smoke-pr-body.sh
map tests/fixtures/prompts/* test-prompts-today.sh
map tests/fixtures/resume/* smoke-resume.sh
map tests/fixtures/step/* smoke-step.sh
map tests/fixtures/watch-checks/* smoke-watch-checks.sh
map tests/fixtures/rare-paths/* lint
map tests/fixtures/workflow-sections/* lint
map tests/fixtures/shared-steps/* lint
map tests/fixtures/retro/* smoke-retro.sh
map tests/fixtures/smoke-json-crlf/* lint
map tests/fixtures/stages/* smoke-stages.sh
map tests/fixtures/status-controls/* test-status-controls.sh
map tests/fixtures/status/* smoke-status.sh,smoke-dashboard.sh,test-mktemp-template.sh
map tests/fixtures/template-board/* smoke-template-board.sh
map tests/lint.sh smoke-release.sh,smoke-validate.sh,smoke-status.sh,smoke-check.sh,test-lintcopy-output.sh,test-story-dedup.sh,test-spec-template.sh,test-lint-words.sh,test-schema-described.sh,test-lint-strict.sh
map tests/smoke-check.sh test-lintcopy-output.sh
map tests/smoke-drive.sh smoke-drive-stuck.sh
map tests/smoke-history.sh test-restricted-path-git.sh
map tests/smoke-release.sh test-smoke-release-locale.sh,test-lintcopy-output.sh
map tests/smoke-resume.sh test-smoke-resume-slot-spelling.sh
map tests/smoke-slot.sh test-smoke-slot-interruption.sh,test-smoke-slot-tmp-spelling.sh,test-smoke-slot-private-var-spelling.sh
map tests/smoke-status.sh test-lintcopy-output.sh
map tests/smoke-tester-files.sh test-smoke-tester-files-spelling.sh
map tests/smoke-validate.sh test-lintcopy-output.sh
map tests/test-ci-parts.sh smoke-check.sh,test-lintcopy-output.sh,test-ci-parts-sed-portable.sh
map tests/test-gh-timeout.sh test-gh-timeout-slack.sh
map tests/test-spec-template.sh test-lintcopy-output.sh
# affects: end
MAP
}

if [ -n "${NIGHTMILL_CHECK_STEPS:-}" ]; then
  # Split on every tab, so an empty field (an empty reason before 'first') keeps its place; read with IFS=$'\t'
  # would merge adjacent tabs, because a tab is IFS white space.
  while IFS= read -r f_line || [ -n "$f_line" ]; do
    f_line=${f_line%$'\r'}
    f=(); while :; do
      case $f_line in *$'\t'*) f+=("${f_line%%$'\t'*}"); f_line=${f_line#*$'\t'} ;; *) f+=("$f_line"); break ;; esac
    done
    f_name=${f[0]}; f_cmd=${f[1]:-}; f_kind=${f[2]:-}; f_reason=${f[3]:-}; f_first=${f[4]:-}; f_slow=${f[5]:-}; f_ci=${f[6]:-}
    [ -n "$f_name" ] || continue
    case ${f_kind:-bash} in lint|bash|claude) ;; *) echo "check: $NIGHTMILL_CHECK_STEPS: unknown kind $f_kind" >&2; exit 2 ;; esac
    case $f_first in ""|first) ;; *) echo "check: $NIGHTMILL_CHECK_STEPS: the fifth field is first or empty, not $f_first" >&2; exit 2 ;; esac
    case $f_slow in ""|slow) ;; *) echo "check: $NIGHTMILL_CHECK_STEPS: the sixth field is slow or empty, not $f_slow" >&2; exit 2 ;; esac
    case $f_ci in ""|jq|nogitbash|alone|"jq nogitbash"|"jq alone"|"nogitbash alone"|"jq nogitbash alone") ;;
      *) echo "check: $NIGHTMILL_CHECK_STEPS: the seventh field is a subset of jq nogitbash alone, in that order, not $f_ci" >&2; exit 2 ;;
    esac
    # shellcheck disable=SC2086
    add "${f_kind:-bash}" "$f_name" $f_first $f_slow $f_ci
    k_cmd[n - 1]=$f_cmd; k_skip[n - 1]=$f_reason
  done < "$NIGHTMILL_CHECK_STEPS"
  fixture=1
else
  real_steps
  fixture=0
fi

# The groups (iteration 70): @with-jq (the bash steps marked jq), @without-jq (the other bash steps) and @gitbash-<k>,
# Git Bash part k: parts 1 to A are the A steps marked alone, one each, in list order; part A + 1 is every other bash
# step not marked nogitbash, when there is one. gb_n is the number of parts.
gb_alone=(); gb_packed=""
for ((i = 0; i < n; i++)); do
  [ "${k_kind[i]}" = bash ] || continue
  if [ -n "${k_alone[i]}" ]; then gb_alone+=("${k_name[i]}")
  elif [ -z "${k_nogb[i]}" ]; then gb_packed="$gb_packed${gb_packed:+,}${k_name[i]}"; fi
done
gb_n=${#gb_alone[@]}; [ -z "$gb_packed" ] || gb_n=$((gb_n + 1))
# expand_groups <list>: grp_list is the list with each element that begins with @ replaced by the steps of its group,
# in list order; an unknown group, a part beyond gb_n or a group with no step is the usage error
expand_groups() {
  local rest=$1, want names i k
  grp_list=""
  while [ -n "$rest" ]; do
    want=${rest%%,*}; rest=${rest#*,}
    [ -n "$want" ] || usage
    case $want in
      @*)
        names=""
        case $want in
          @with-jq|@without-jq)
            for ((i = 0; i < n; i++)); do
              [ "${k_kind[i]}" = bash ] || continue
              if { [ "$want" = @with-jq ] && [ -n "${k_jq[i]}" ]; } || { [ "$want" = @without-jq ] && [ -z "${k_jq[i]}" ]; }; then
                names="$names${names:+,}${k_name[i]}"
              fi
            done ;;
          @gitbash-*)
            k=${want#@gitbash-}
            [[ "$k" =~ ^[1-9][0-9]*$ ]] || { echo "check: no group named $want" >&2; usage; }
            if [ "${#k}" -gt 6 ] || [ "$k" -gt "$gb_n" ]; then
              echo "check: no Git Bash part $k (the step list makes $gb_n)" >&2; usage
            fi
            if [ "$k" -le "${#gb_alone[@]}" ]; then names=${gb_alone[k - 1]}; else names=$gb_packed; fi ;;
          *) echo "check: no group named $want" >&2; usage ;;
        esac
        [ -n "$names" ] || { echo "check: the group $want has no step" >&2; usage; }
        grp_list="$grp_list${grp_list:+,}$names" ;;
      *) grp_list="$grp_list${grp_list:+,}$want" ;;
    esac
  done
}
if [ -n "$within" ]; then expand_groups "$within"; within=$grp_list; fi
if [ -n "$only" ]; then expand_groups "$only"; only=$grp_list; fi

# --within (iteration 60): w_in[i] is 1 for a step of the list, wn is how many steps the list names; a name that is no
# step is the usage error, as with --only
wn=0; w_lint=""
for ((i = 0; i < n; i++)); do w_in[i]=0; done
if [ -n "$within" ]; then
  rest=$within,
  while [ -n "$rest" ]; do
    want=${rest%%,*}; rest=${rest#*,}
    [ -n "$want" ] || usage
    hit=""
    for ((i = 0; i < n; i++)); do
      if [ "${k_name[i]}" = "$want" ]; then
        hit=1
        if [ "${w_in[i]}" = 0 ]; then w_in[i]=1; wn=$((wn + 1)); [ "${k_kind[i]}" != lint ] || w_lint=1; fi
      fi
    done
    [ -n "$hit" ] || { echo "check: no step named $want" >&2; usage; }
  done
fi

# --affected (iteration 59): the changed paths, each turned into steps by the map. aff is selective (the lint and the
# selected steps run) or full (the full check runs, and its reason is aff_reason); aff_sel[i] is 1 for a step that a
# changed path selected. A bash step that no map line names is selected by every path of a selective run (iteration
# 75, rule 5, applied after the rules that make the run the full check).
aff=""; aff_reason=""; aff_c=0; aff_ref=""; aff_lines=(); aff_paths=(); aff_texts=()
for ((i = 0; i < n; i++)); do aff_sel[i]=0; done
if [ "$mode" = affected ]; then
  if [ "$fixture" = 1 ]; then
    map_text=""
    if [ -n "${NIGHTMILL_CHECK_MAP:-}" ]; then map_text=$(cat "$NIGHTMILL_CHECK_MAP") || exit 2; fi
  else
    map_text=$(affects_map)
  fi
  # the map: m_kind[j] (map, shared or lintonly), m_pat[j], m_steps[j] (',<step>,<step>,' for a map line)
  nm=0
  while IFS= read -r ml; do
    ml=${ml%$'\r'}
    case $ml in ''|'#'*) continue ;; esac
    m_kind[nm]=${ml%% *}; m_rest=${ml#* }; m_steps[nm]=""
    case ${m_kind[nm]} in
      map) case $m_rest in *' '?*) ;; *) echo "check: the map line '$ml' is malformed" >&2; exit 2 ;; esac
        m_pat[nm]=${m_rest%% *}; m_steps[nm]=",${m_rest#* }," ;;
      shared|lintonly) m_pat[nm]=$m_rest ;;
      *) echo "check: the map line '$ml' is malformed" >&2; exit 2 ;;
    esac
    nm=$((nm + 1))
  done <<<"$map_text"
  # the steps a map line names (iteration 75, decision 1): a bash step that no map line names is selected by every
  # path of a selective run (rule 5); a step's own path (rule 2) does not name it
  map_named=","
  for ((j = 0; j < nm; j++)); do [ "${m_kind[j]}" != map ] || map_named="$map_named${m_steps[j]#,}"; done
  # the changed paths, sorted and unique
  paths=""
  if [ -n "${NIGHTMILL_CHECK_PATHS:-}" ]; then
    aff_ref=NIGHTMILL_CHECK_PATHS
    [ -f "$NIGHTMILL_CHECK_PATHS" ] || { echo "check: NIGHTMILL_CHECK_PATHS names no file: $NIGHTMILL_CHECK_PATHS" >&2; exit 2; }
    paths=$(while IFS= read -r l || [ -n "$l" ]; do l=${l%$'\r'}; [ -z "$l" ] || printf '%s\n' "$l"; done < "$NIGHTMILL_CHECK_PATHS" | LC_ALL=C sort -u)
  else
    base=main
    if [ -f .claude/nightmill.json ] && json_load .claude/nightmill.json >/dev/null 2>&1 && json_has git.baseBranch; then
      base=$(json_get git.baseBranch); [ -n "$base" ] || base=main
    fi
    aff_ref=origin/$base
    if mb=$(git merge-base "origin/$base" HEAD 2>/dev/null) && [ -n "$mb" ] &&
      paths=$({ git -c core.quotepath=off diff --name-only --no-renames "$mb" &&
        git -c core.quotepath=off ls-files --others --exclude-standard; } 2>/dev/null | LC_ALL=C sort -u); then :
    else
      aff_reason="the changed paths are unknown (no merge base with origin/$base)"; paths=""
    fi
  fi
  # step_list_additions (iteration 125, decision 1): prints ',<name>,<name>,', the steps that the added lines of
  # tests/check.sh name, when its only change against the merge base is added 'add bash' lines strictly inside the step
  # list of the working-tree file, each naming a bash step of the list in use; fails otherwise (the path is shared)
  step_list_additions() {
    local d l nl=0 begin=0 end=0 nb=0 ne=0 ln=0 hunk="" added="," nadd=0 h i hit
    local re='^add bash ([A-Za-z0-9._-]+)( (first|slow|jq|nogitbash|alone))*$'
    [ "$aff_ref" != NIGHTMILL_CHECK_PATHS ] && [ -n "${mb:-}" ] || return 1
    d=$(git -c core.quotepath=off diff --no-color --no-ext-diff --no-renames --unified=0 "$mb" -- tests/check.sh 2>/dev/null) || return 1
    while IFS= read -r l || [ -n "$l" ]; do
      l=${l%$'\r'}; nl=$((nl + 1))
      case $l in
        '# steps: begin') begin=$nl; nb=$((nb + 1)) ;;
        '# steps: end') end=$nl; ne=$((ne + 1)) ;;
      esac
    done < tests/check.sh
    [ "$nb" = 1 ] && [ "$ne" = 1 ] || return 1
    while IFS= read -r l; do
      l=${l%$'\r'}
      if [ -z "$hunk" ]; then case $l in '@@'*) hunk=1 ;; *) continue ;; esac; fi
      case $l in
        '@@'*)
          h=${l#@@ -* +}; h=${h%% *}; h=${h%%,*}
          [[ "$h" =~ ^[0-9]+$ ]] || return 1
          ln=$h ;;
        '\'*) ;;
        +*)
          [[ "${l#+}" =~ $re ]] || return 1
          [ "$ln" -gt "$begin" ] && [ "$ln" -lt "$end" ] || return 1
          hit=""
          for ((i = 0; i < n; i++)); do
            if [ "${k_kind[i]}" = bash ] && [ "${k_name[i]}" = "${BASH_REMATCH[1]}" ]; then hit=1; break; fi
          done
          [ -n "$hit" ] || return 1
          added="$added${BASH_REMATCH[1]},"; nadd=$((nadd + 1)); ln=$((ln + 1)) ;;
        *) return 1 ;;
      esac
    done <<<"$d"
    [ "$nadd" -gt 0 ] || return 1
    printf '%s\n' "$added"
  }
  # each path in sorted order (decision 4): a shared path or a path in no line of the map makes the run the full
  # check, the first such path names the reason; a shared tests/check.sh that is a step-list addition (iteration 125)
  # takes the added names, as if a map line named them
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    aff_c=$((aff_c + 1))
    is_shared=""; is_lintonly=""; names=","
    for ((j = 0; j < nm; j++)); do
      # shellcheck disable=SC2254
      case $p in
        ${m_pat[j]})
          case ${m_kind[j]} in
            shared) is_shared=1 ;;
            lintonly) is_lintonly=1 ;;
            map) names="$names${m_steps[j]#,}" ;;
          esac ;;
      esac
    done
    if [ -n "$is_shared" ]; then
      if [ "$p" = tests/check.sh ] && sl_added=$(step_list_additions); then
        names="$names${sl_added#,}"
      else
        [ -n "$aff_reason" ] || aff_reason="$p is shared by many steps"
        continue
      fi
    fi
    case $p in tests/*) names="$names${p#tests/}," ;; esac
    got=""
    for ((i = 0; i < n; i++)); do
      case $names in *",${k_name[i]},"*) got=1; break ;; esac
    done
    if [ -z "$got" ] && [ -z "$is_lintonly" ]; then
      [ -n "$aff_reason" ] || aff_reason="$p is in no line of the map"
      continue
    fi
    # its steps (rule 2), and then rule 5 (iteration 75), after the full-check rules: every bash step no map line names
    got=""; got_w=""
    for ((i = 0; i < n; i++)); do
      case $names in
        *",${k_name[i]},"*) ;;
        *) [ "${k_kind[i]}" = bash ] || continue
          case $map_named in *",${k_name[i]},"*) continue ;; esac ;;
      esac
      aff_sel[i]=1; got="$got${got:+,}${k_name[i]}"
      [ "${w_in[i]}" = 0 ] || got_w="$got_w${got_w:+,}${k_name[i]}"
    done
    # what the path selects: its steps, the lint only, or (with --within) none of the steps of the list
    if [ -z "$within" ]; then
      if [ -n "$got" ]; then sel_text=$got; else sel_text="the lint only"; fi
    elif [ -n "$got_w" ]; then sel_text=$got_w
    elif [ -z "$got" ] && [ -n "$w_lint" ]; then sel_text="the lint only"
    else sel_text="none of the --within steps"
    fi
    aff_lines+=("affected: $p -> $sel_text"); aff_paths+=("$p"); aff_texts+=("$sel_text")
  done <<<"$paths"
  if [ -n "$aff_reason" ]; then
    aff=full
    # with --within the fallback is --only <the list> (decision 2, rule 3)
    if [ -n "$within" ]; then mode=only; only=$within; else mode=full; fi
  else
    aff=selective
  fi
fi

# The selection: sel[i] is 1 for a step this run takes
for ((i = 0; i < n; i++)); do
  case $mode in
    full) sel[i]=1 ;;
    quick) case ${k_kind[i]} in lint|bash) sel[i]=1 ;; *) sel[i]=0 ;; esac ;;
    only) sel[i]=0 ;;
    affected)
      if [ "${k_kind[i]}" = lint ]; then sel[i]=1; else sel[i]=${aff_sel[i]}; fi
      [ -z "$within" ] || [ "${w_in[i]}" = 1 ] || sel[i]=0 ;;
  esac
done
if [ "$mode" = only ]; then
  rest=$only,
  while [ -n "$rest" ]; do
    want=${rest%%,*}; rest=${rest#*,}
    [ -n "$want" ] || usage
    hit=""
    for ((i = 0; i < n; i++)); do
      if [ "${k_name[i]}" = "$want" ]; then sel[i]=1; hit=1; fi
    done
    [ -n "$hit" ] || { echo "check: no step named $want" >&2; usage; }
  done
fi
# A selective --affected run leaves out every selected step marked slow (iteration 62, decision 5): it does not run,
# is not counted and is listed as LEFT OUT: (k_left[i] is 1), even with a skip reason
n_left=0
for ((i = 0; i < n; i++)); do
  k_left[i]=0
  if [ "$mode" = affected ] && [ "${sel[i]}" = 1 ] && [ "${k_slow[i]}" = slow ]; then
    sel[i]=0; k_left[i]=1; n_left=$((n_left + 1))
  fi
done

# The limit L and why
if [ -n "$jobs" ]; then
  L=$jobs; why="--jobs $jobs"
else
  L=4; why="default 4"
  if [ -f .claude/nightmill.json ] && json_load .claude/nightmill.json >/dev/null 2>&1; then
    if json_has verification.checkJobs; then
      v=$(json_get verification.checkJobs)
      if whole_1_16 "$v"; then
        L=$v; why="verification.checkJobs $v"
      else
        echo "check: verification.checkJobs must be a whole number from 1 to 16; using 4" >&2
      fi
    fi
  fi
  procs=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || true)
  if [[ "$procs" =~ ^[0-9]+$ ]] && [ "$procs" -ge 1 ] && [ "$L" -gt "$procs" ]; then
    L=$procs; why="$why, capped at $procs processors"
  fi
fi
# The time budget (iteration 74): b_check and b_step in seconds, 0 for none
b_check=0; b_step=0
if [ -f .claude/nightmill.json ] && json_load .claude/nightmill.json >/dev/null 2>&1; then
  for b_key in checkBudgetSeconds stepBudgetSeconds; do
    json_has "verification.$b_key" || continue
    v=$(json_get "verification.$b_key")
    if [[ "$v" =~ ^[0-9]{1,5}$ ]] && [ "$((10#$v))" -le 86400 ]; then
      v=$((10#$v))
      if [ "$b_key" = checkBudgetSeconds ]; then b_check=$v; else b_step=$v; fi
    else
      echo "check: verification.$b_key must be a whole number from 0 to 86400; no budget" >&2
    fi
  done
fi
for u in UPDATE_STATUS_FIXTURES UPDATE_DASHBOARD_FIXTURES UPDATE_PANEL_FIXTURES UPDATE_GH_CALLS_FIXTURES; do
  if [ "${!u:-}" = 1 ]; then L=1; why="$u is set"; break; fi
done

case $mode in
  full)
    [ "$aff" != full ] || echo "check: AFFECTED: $aff_reason; running the full check"
    echo "check: full, $L at a time ($why)" ;;
  affected)
    # with --within, <n> is the number of steps of the list
    k=0; for ((i = 0; i < n; i++)); do [ "${sel[i]}" = 1 ] && k=$((k + 1)); done
    aff_n=$n; [ -z "$within" ] || aff_n=$wn
    echo "check: AFFECTED, $L at a time ($why): $k of $aff_n steps, changed paths: $aff_c (against $aff_ref); the full check does not run"
    [ "$quiet" = 1 ] || for l in ${aff_lines[@]+"${aff_lines[@]}"}; do printf '%s\n' "$l"; done ;;
  quick) echo "check: QUICK, $L at a time ($why): the lint and the bash smoke tests only; the full check does not run" ;;
  only)
    [ "$aff" != full ] || echo "check: AFFECTED: $aff_reason; running every --within step"
    names=""
    for ((i = 0; i < n; i++)); do [ "${sel[i]}" = 1 ] && names="$names${names:+,}${k_name[i]}"; done
    echo "check: only $names, $L at a time ($why)" ;;
esac

# step_cmd <i>: runs step i. A bash step without the mark jq gets the stand-in tests/fixtures/no-jq/jq first on its PATH
# (iteration 134), which fails, so a use of jq shows here and not only in the Ubuntu job, which moves jq away.
step_cmd() {
  local i=$1 path=$PATH
  if [ "${k_kind[i]}" = bash ] && [ -z "${k_jq[i]}" ]; then path="$PWD/tests/fixtures/no-jq:$PATH"; fi
  if [ "$fixture" = 1 ]; then PATH=$path bash -c "${k_cmd[i]}"; return; fi
  case ${k_kind[i]} in
    lint) bash tests/lint.sh ;;
    bash) PATH=$path bash "tests/${k_name[i]}" ;;
    claude)
      case ${k_name[i]} in
        "claude plugin validate") claude plugin validate . --strict ;;
        "claude plugin test") claude plugin test . ;;
      esac ;;
  esac
}

failed=(); times=(); t_names=(); t_secs=()
ledger_clock; check_start=$ledger_s; check_end=$ledger_s
# result <i> <rc> <t0> <t1>: the result line of step i, its time and the verdict
result() {
  local name=${k_name[$1]} d
  d=$(ledger_duration $(($4 - $3)))
  if [ "$2" = 0 ]; then [ "$quiet" = 1 ] || echo "-- $name: ok ($d)"; else echo "-- $name: FAILED ($d)"; failed+=("$name"); fi
  [ "$4" -le "$check_end" ] || check_end=$4
  times+=("$(printf '  %-28s %8s' "$name" "$d")")
  t_names+=("$name"); t_secs+=($(($4 - $3)))
}
# times_block: the Times: block (every step that ran, in list order, then the total from the start to the end of the
# last step)
times_block() {
  local l
  echo
  echo "Times:"
  for l in ${times[@]+"${times[@]}"}; do printf '%s\n' "$l"; done
  printf '  %-28s %8s\n' total "$(ledger_duration $((check_end - check_start)))"
}
# budget_line: the OVER BUDGET line, when a budget is set and the run or a step took more seconds than its budget
budget_line() {
  local parts="" i total=$((check_end - check_start))
  if [ "$b_check" -gt 0 ] && [ "$total" -gt "$b_check" ]; then
    case $mode in full|affected) parts="the check took $(ledger_duration "$total") (budget $(ledger_duration "$b_check"))" ;; esac
  fi
  if [ "$b_step" -gt 0 ]; then
    for ((i = 0; i < ${#t_names[@]}; i++)); do
      [ "${t_secs[i]}" -gt "$b_step" ] || continue
      parts="$parts${parts:+; }${t_names[i]} took $(ledger_duration "${t_secs[i]}") (budget $(ledger_duration "$b_step"))"
    done
  fi
  [ -z "$parts" ] || echo "check: OVER BUDGET: $parts"
}
# write_record: the time record of a full or --affected run (one line, replaced through a temporary file and mv -f);
# outside a git checkout none; a failed write gives one note on standard error
write_record() {
  local rec gd verdict=passed i top=- top_s=0 tmpf err
  if [ -n "${NIGHTMILL_CHECK_RECORD:-}" ] || [ "$fixture" = 1 ]; then
    rec=${NIGHTMILL_CHECK_RECORD:-}
    [ -n "$rec" ] || return 0
  else
    gd=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 0
    [ -n "$gd" ] || return 0
    rec=$gd/nightmill-check.tsv
  fi
  [ ${#failed[@]} -eq 0 ] || verdict=failed
  for ((i = 0; i < ${#t_names[@]}; i++)); do
    if [ "${t_secs[i]}" -gt "$top_s" ] || [ "$top" = - ]; then top=${t_names[i]}; top_s=${t_secs[i]}; fi
  done
  tmpf="$(dirname "$rec")/.nightmill-check.tsv.$$"
  if ! err=$( { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(ledger_stamp "$check_end")" "$mode" "$verdict" \
      "$((check_end - check_start))" "$top" "$top_s" > "$tmpf" && mv -f "$tmpf" "$rec"; } 2>&1 ); then
    rm -f "$tmpf" 2>/dev/null
    echo "check: the time record was not written (${err%%$'\n'*})" >&2
  fi
}
# selection_md: the selection section of a --within run (iteration 60, decision 6), its trailing empty lines cut: which
# steps ran and which were left out, and why; for the fallback, the reason every step of the list ran
selection_md() {
  local i r=0 ran="" left="" slow="" ns=0 nk=0 c=${#aff_paths[@]}
  if [ "$aff" = full ]; then printf 'Selection: --affected ran every --within step: %s.\n\n' "$aff_reason"; return; fi
  for ((i = 0; i < n; i++)); do
    [ "${w_in[i]}" = 1 ] || continue
    if [ "${sel[i]}" = 1 ]; then ran="$ran${ran:+, }\`${k_name[i]}\`"; nk=$((nk + 1))
    else left="$left${left:+, }\`${k_name[i]}\`"; fi
    if [ "${k_left[i]}" = 1 ]; then slow="$slow${slow:+, }\`${k_name[i]}\`"; ns=$((ns + 1)); fi
  done
  if [ "$ns" -gt 0 ]; then
    # iteration 62, decision 9: the slow steps left out are counted apart
    printf 'Selection: --affected against %s: %s of %s steps ran, %s left out (%s slow, %s selected by no changed path).\n\n' "$aff_ref" "$nk" "$wn" "$((wn - nk))" "$ns" "$((wn - nk - ns))"
  else
    printf 'Selection: --affected against %s: %s of %s steps ran, %s left out (no changed path selects them).\n\n' "$aff_ref" "$nk" "$wn" "$((wn - nk))"
  fi
  if [ "$c" -gt 0 ]; then
    printf '| Changed path | Selects |\n|---|---|\n'
    for ((r = 0; r < c && r < 50; r++)); do printf '| `%s` | %s |\n' "${aff_paths[r]}" "${aff_texts[r]}"; done
    [ "$c" -le 50 ] || printf 'And %s more changed paths (the log lists every one).\n' "$((c - 50))"
    printf '\n'
  fi
  printf 'Ran: %s\n\nLeft out: %s\n\n' "${ran:-none}" "${left:-none}"
  [ "$ns" = 0 ] || printf 'Slow steps left out: %s (a push to the base branch runs them).\n\n' "$slow"
}
# write_summary <file>: appends the wall time and the five slowest steps that ran (most seconds first, a tie in list
# order) as Markdown (iteration 55, decision 6); a file that cannot be written gets a note on standard error
write_summary() {
  local sum_file=$1 text verdict=passed k=${#t_names[@]} i row
  [ ${#failed[@]} -eq 0 ] || verdict=FAILED
  text="### tests/check.sh"$'\n\n'"Wall time: $(ledger_duration $((check_end - check_start))) for $k steps, $L at a time: $verdict"$'\n\n'
  [ -z "$within" ] || text="$text$(selection_md)"$'\n\n'
  if [ "$k" -gt 0 ]; then
    text="$text| Slowest step | Time |"$'\n'"|---|---|"$'\n'
    while IFS=$'\t' read -r _ i; do
      row="| \`${t_names[i]}\` | $(ledger_duration "${t_secs[i]}") |"
      text="$text$row"$'\n'
    done < <(for ((i = 0; i < k; i++)); do printf '%s\t%s\n' "${t_secs[i]}" "$i"; done | sort -t$'\t' -k1,1nr -k2,2n | head -n 5)
    text="$text"$'\n'
  fi
  printf '%s' "$text" 2>/dev/null >> "$sum_file" || echo "check: cannot write the summary to $sum_file" >&2
}

# The steps that run, in list order (prints), and the jobs, in start order (starts: the steps marked first, then the
# rest). Consecutive claude steps form one group: they run one after the other in the job of the first (g_next).
prints=(); starts=(); lead=""
for ((i = 0; i < n; i++)); do
  g_next[i]=""; s_job[i]=""
  [ "${sel[i]}" = 1 ] && [ -z "${k_skip[i]}" ] || { lead=""; continue; }
  prints+=("$i")
  if [ "${k_kind[i]}" = claude ] && [ -n "$lead" ]; then
    j=$lead; while [ -n "${g_next[j]}" ]; do j=${g_next[j]}; done
    g_next[j]=$i; s_job[i]=$lead
  else
    s_job[i]=$i
    if [ "${k_kind[i]}" = claude ]; then lead=$i; else lead=""; fi
  fi
done
# With L = 1 the start order is the list order (the 'first' marks are ignored)
if [ "$L" = 1 ]; then
  starts=(${prints[@]+"${prints[@]}"})
else
  for pass in first rest; do
    for i in ${prints[@]+"${prints[@]}"}; do
      [ "${s_job[i]}" = "$i" ] || continue
      if { [ "$pass" = first ] && [ "${k_first[i]}" = first ]; } || { [ "$pass" = rest ] && [ "${k_first[i]}" != first ]; }; then
        starts+=("$i")
      fi
    done
  done
fi

dir=""; started=()
# stop_jobs: TERM to the process group of every job this run started that still runs, then the run's folder is
# removed
stop_jobs() {
  local s
  for s in ${started[@]+"${started[@]}"}; do
    [ "${j_live[s]}" != 1 ] || kill -TERM -- "-${j_pid[s]}" 2>/dev/null || kill -TERM "${j_pid[s]}" 2>/dev/null
  done
  [ -z "$dir" ] || rm -rf "$dir"
}
interrupted() {
  stop_jobs
  [ "$quiet" = 1 ] || echo
  echo "CHECK INTERRUPTED"
  exit 130
}
trap interrupted INT TERM

if [ "$L" = 1 ]; then
  for i in ${prints[@]+"${prints[@]}"}; do
    ledger_clock; t0=$ledger_s
    if [ "$quiet" = 1 ]; then
      step_cmd "$i" </dev/null >/dev/null 2>&1; rc=$?
    else
      echo; echo "== ${k_name[i]}"
      step_cmd "$i" </dev/null; rc=$?
    fi
    ledger_clock
    result "$i" "$rc" "$t0" "$ledger_s"
  done
else
  dir=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-check.XXXXXX") || { echo "check: mktemp -d failed" >&2; exit 1; }
  trap stop_jobs EXIT
  # start_job <i>: step i (and the steps of its group) as one background job, in a process group of its own (set -m):
  # without job control a background job has INT ignored, which no step could undo (the interruption cases of
  # tests/smoke-slot.sh signal their takes with INT); stop_jobs ends the group
  start_job() {
    local i=$1
    set -m
    (
      j=$i
      while [ -n "$j" ]; do
        ledger_clock; t0=$ledger_s
        step_cmd "$j" > "$dir/$j.log" 2>&1 < /dev/null; rc=$?
        ledger_clock; t1=$ledger_s
        printf '%s %s %s\n' "$rc" "$t0" "$t1" > "$dir/$j.tmp" && mv "$dir/$j.tmp" "$dir/$j.done"
        j=${g_next[j]}
      done
    ) &
    j_pid[i]=$!; set +m; j_live[i]=1; started+=("$i")
    ledger_clock; j_t0[i]=$ledger_s
  }
  ns=${#starts[@]}; np=${#prints[@]}; next=0; running=0; p=0
  while [ "$p" -lt "$np" ]; do
    for ((q = 0; q < next; q++)); do
      i=${starts[q]}
      if [ "${j_live[i]}" = 1 ] && ! kill -0 "${j_pid[i]}" 2>/dev/null; then
        wait "${j_pid[i]}" 2>/dev/null; j_live[i]=0; running=$((running - 1))
      fi
    done
    while [ "$running" -lt "$L" ] && [ "$next" -lt "$ns" ]; do
      start_job "${starts[next]}"; next=$((next + 1)); running=$((running + 1))
    done
    while [ "$p" -lt "$np" ]; do
      i=${prints[p]}; job=${s_job[i]}
      if [ -f "$dir/$i.done" ]; then
        read -r rc t0 t1 < "$dir/$i.done"
        [ "$quiet" = 1 ] || { echo; echo "== ${k_name[i]}"; cat "$dir/$i.log"; }
        result "$i" "$rc" "$t0" "$t1"
      elif [ -n "${j_live[job]:-}" ] && ! kill -0 "${j_pid[job]}" 2>/dev/null && [ ! -f "$dir/$i.done" ]; then
        ledger_clock
        if [ "$quiet" = 0 ]; then
          echo; echo "== ${k_name[i]}"
          [ ! -f "$dir/$i.log" ] || cat "$dir/$i.log"
          echo "(the step ended without a result)"
        fi
        result "$i" 1 "${j_t0[job]}" "$ledger_s"
      else
        break
      fi
      p=$((p + 1))
    done
    [ "$p" -ge "$np" ] || sleep 0.2
  done
  wait 2>/dev/null
fi

# with --quiet the Times: block, the budget line, the empty line and the SKIPPED: and LEFT OUT: lines are not printed
[ "$quiet" = 1 ] || times_block
if [ "$b_check" -gt 0 ] || [ "$b_step" -gt 0 ]; then
  [ "$quiet" = 1 ] || budget_line
  case $mode in full|affected) write_record ;; esac
fi
[ "$quiet" = 1 ] || echo
# the steps that cannot run, in list order, each text once (the steps --quick leaves out are not listed)
shown="|"
for ((i = 0; i < n; i++)); do
  [ "${sel[i]}" = 1 ] && [ -n "${k_skip[i]}" ] || continue
  case $shown in *"|${k_skip[i]}|"*) continue ;; esac
  shown="$shown${k_skip[i]}|"
  [ "$quiet" = 1 ] || echo "SKIPPED: ${k_skip[i]}"
done
# the slow steps a selective --affected run left out, in list order (iteration 62, decision 9)
for ((i = 0; i < n; i++)); do
  [ "${k_left[i]}" = 1 ] || continue
  [ "$quiet" = 1 ] || echo "LEFT OUT: ${k_name[i]} (a slow step; the full check and CI on the base branch run it)"
done
[ -z "$summary" ] || write_summary "$summary"
case $mode in
  quick)
    if [ ${#failed[@]} -gt 0 ]; then echo "QUICK CHECK FAILED: ${failed[*]} (the full check has not run)"; exit 1; fi
    echo "QUICK CHECK PASSED (the lint and the bash smoke tests only; the full check has not run)"
    exit 0 ;;
  only)
    if [ ${#failed[@]} -gt 0 ]; then echo "SELECTED CHECKS FAILED: ${failed[*]} (the full check has not run)"; exit 1; fi
    k=0; for ((i = 0; i < n; i++)); do [ "${sel[i]}" = 1 ] && k=$((k + 1)); done
    echo "SELECTED CHECKS PASSED ($k of $n steps; the full check has not run)"
    exit 0 ;;
  affected)
    if [ ${#failed[@]} -gt 0 ]; then echo "AFFECTED CHECK FAILED: ${failed[*]} (the full check has not run)"; exit 1; fi
    echo "AFFECTED CHECK PASSED ($k of $aff_n steps, changed paths: $aff_c; the full check has not run)"
    exit 0 ;;
esac
if [ ${#failed[@]} -gt 0 ]; then echo "CHECK FAILED: ${failed[*]}"; exit 1; fi
echo "ALL CHECKS PASSED"
