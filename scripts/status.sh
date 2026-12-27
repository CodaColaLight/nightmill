#!/usr/bin/env bash
# scripts/status.sh - one table of what waits for the maintainer and what is stuck (nightmill).
#
#   status.sh [--all] [--porcelain | --json] | --budget
#   status.sh -h | --help   print the usage line on standard output and exit 0
#
# --porcelain prints the same cells for a program, tab separated, one record per line ending with LF:
# item (#, Status, Who, PR, Age, Flag, Title), note, slot (twelve cells, thirteen fields with the kind: the ten cells of
# the Slots section, then the issue and its kind, story or bug, both empty when not known; iteration 79) and capacity
# (docs/specs/iteration-31-dashboard.md); the text form does not change and does not show the last two cells. A slot
# object of --json has the keys issue and issueKind after flag, strings, "" when not known. --json prints the same cells as one JSON
# object on one line: {"items":[...],"notes":[...],"slots":[...]|null,"capacity":"..."|null}
# (docs/specs/iteration-54-history-metrics.md decision 10).
# Joins the board items, the pull requests and the slots and prints them as one table, Spec review and
# Approved first, with stale states flagged, then the Slots section: every slot with what its agent is doing
# (running, stalled or unknown, as slot.sh decides it; iteration 23). --all also lists the items at Backlog and Done. It only reads:
# gh project item-list, gh pr list, gh api graphql (a query that finds the board by owner and number, with no
# gh project view; iteration 130), slot.sh --status --porcelain and slot.sh --capacity (the last line, when the
# project has worktrees).
# Run it from inside the project: any checkout or worktree of it. Settings come from .claude/nightmill.json
# in the main checkout (github, board.statuses, labels.epic, git.specPrefix, worktrees). The rules and the
# texts are in docs/specs/iteration-8-status.md.
# Needs git, gh, bash and awk, no jq. Exit code 0 when the table was printed (flags do not change it), 2 for a
# usage error, a missing or unreadable config, a missing gh or a failed gh call.
# Every gh call goes through scripts/lib/gh.sh: one that has not answered within github.ghTimeoutSeconds (default 60)
# is stopped and fails with 'no answer from gh <command> within <N> s (github.ghTimeoutSeconds)' (iteration 90).
# A call that GitHub refuses with a rate limit ends the script with exit 2 and one line, 'status.sh: <command>: GitHub
# rate limit exceeded (<kind>); it resets at <time>, in <m> min', after one gh api rate_limit (iteration 130, #446).
# A busy slot whose since is not YYYY-MM-DDTHH:MM:SS shows the Since cell ? and, unless its PR is merged or closed,
# the flag "stale: busy, since unreadable" (iteration 57, #329).
# The check time (iteration 74): with verification.checkBudgetSeconds or verification.stepBudgetSeconds set (1 to
# 86400; another value is 0, no budget, with one note), the text form ends with one 'check time:' line: the record
# <git common dir>/nightmill-check.tsv of the main checkout (written by nightmill's tests/check.sh) against the budgets.
# --budget prints only that line (or 'check time: no budget set') and exits 0; it needs git and the config, not gh.
# --porcelain and --json do not show it.
# The leftover processes (iteration 81, docs/specs/iteration-81-stray-processes.md decision 9): the text form runs
# scripts/strays.sh and prints, after the capacity line and before the check time line, at most five 'leftover: process'
# lines and 'leftover: and <j> more ...', or 'leftover: not checked: ...'; nothing for an empty list. --porcelain,
# --json and --budget do not run it, and it never changes the exit code.
# The retrospective (iteration 100, docs/specs/iteration-100-retrospective.md decision 6): the text form runs
# scripts/retro.sh and prints its one line ('retro: off', 'retro: due: ...', 'retro: not due: ...') or
# 'retro: not checked: <reason>' after the leftover lines and before the check time line; that adds one
# gh pr list --state merged. --porcelain, --json and --budget do not run it, and it never changes the exit code.
# The dependencies (iteration 141, docs/specs/iteration-141-issue-dependencies.md decision 11): a shown item at Backlog,
# Ready, Spec review or Approved that waits for other issues has 'waits for #<a> (<status>), ...' in its Flag cell, in
# all three forms. lib/deps.sh reads them, one gh api graphql call or more when there is such an item; a failed read
# ends the script with exit 2 like every other gh call.
# NIGHTMILL_NOW (seconds since 1970, with the local time zone taken as UTC) fixes the clock; the smoke test uses it.
set -euo pipefail
usage_text="usage: status.sh [--all] [--porcelain | --json] | --budget"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }
die() { echo "status.sh: $*" >&2; exit 2; }

all=0
porcelain=0
json=0
budget=0
nargs=$#
while [ $# -gt 0 ]; do
  case "$1" in
    --all) all=1 ;;
    --porcelain) porcelain=1 ;;
    --json) json=1 ;;
    --budget) budget=1 ;;
    *) echo "unknown option: $1" >&2; usage ;;
  esac
  shift
done
if [ "$porcelain" = 1 ] && [ "$json" = 1 ]; then usage; fi
if [ "$budget" = 1 ] && [ "$nargs" != 1 ]; then usage; fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$here/lib/json.sh"
. "$here/lib/ledger.sh"
. "$here/lib/gh.sh"
# shellcheck source=scripts/lib/deps.sh
. "$here/lib/deps.sh"

[ "$budget" = 1 ] || command -v gh >/dev/null 2>&1 || die "gh is not installed or not on the PATH"
gitdir=$(git rev-parse --git-common-dir 2>/dev/null) || die "run status.sh from inside a git checkout of the project"
# made absolute by the shell, not by git: from the main checkout git prints .git and pwd builds the path
# from the shell's own $PWD (git's absolute form resolves symlinks and, in Git Bash, prints C:/...; the
# check-time line names the record by this path); from a linked worktree git prints it absolute
gitdir=$(CDPATH='' cd -- "$gitdir" && pwd) || die "the git common dir $gitdir cannot be entered"
main=$(dirname "$gitdir")
cfg="$main/.claude/nightmill.json"
[ -f "$cfg" ] || die "no $cfg (run /nightmill:init)"
json_load "$cfg" || exit 2
gh_timeout_set "$(json_get github.ghTimeoutSeconds)"

# The budgets (iteration 74): b_check and b_step in seconds, 0 for none
b_check=0; b_step=0
for b_key in checkBudgetSeconds stepBudgetSeconds; do
  json_has "verification.$b_key" || continue
  v=$(json_get "verification.$b_key")
  if [[ "$v" =~ ^[0-9]{1,5}$ ]] && [ "$((10#$v))" -le 86400 ]; then
    v=$((10#$v))
    if [ "$b_key" = checkBudgetSeconds ]; then b_check=$v; else b_step=$v; fi
  else
    echo "status.sh: verification.$b_key must be a whole number from 0 to 86400; no budget" >&2
  fi
done
# budget_text <seconds>: the duration, or none for 0
budget_text() { if [ "$1" -gt 0 ]; then ledger_duration "$1"; else printf 'none'; fi; }
# check_time_line: the check time line of the record against the budgets
check_time_line() {
  local rec="$gitdir/nightmill-check.tsv" bb bs line="" extra="" stamp mode verdict total top top_s state="within budget"
  bb=$(budget_text "$b_check"); bs=$(budget_text "$b_step")
  if [ ! -e "$rec" ]; then
    echo "check time: no check recorded yet (budget $bb per check, $bs per step)"; return 0
  fi
  { IFS= read -r line && ! IFS= read -r extra && [ -z "$extra" ]; } < "$rec" 2>/dev/null || line=""
  IFS=$'\t' read -r stamp mode verdict total top top_s extra <<<"$line"
  if ! [[ "$line" =~ ^[^$'\t']+$'\t'[^$'\t']+$'\t'[^$'\t']+$'\t'[^$'\t']+$'\t'[^$'\t']+$'\t'[^$'\t']+$ ]] ||
    ! [[ "$stamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] ||
    ! [[ "$mode" =~ ^(full|affected)$ ]] || ! [[ "$verdict" =~ ^(passed|failed)$ ]] ||
    ! [[ "$total" =~ ^[0-9]{1,9}$ ]] || ! [[ "$top_s" =~ ^[0-9]{1,9}$ ]]; then
    echo "check time: the record $rec is not readable (budget $bb per check, $bs per step)"; return 0
  fi
  total=$((10#$total)); top_s=$((10#$top_s))
  if { [ "$b_check" -gt 0 ] && [ "$total" -gt "$b_check" ]; } || { [ "$b_step" -gt 0 ] && [ "$top_s" -gt "$b_step" ]; }; then
    state="OVER BUDGET"
  fi
  echo "check time: last $mode check $stamp ($verdict) took $(ledger_duration "$total") (budget $bb); slowest step $top $(ledger_duration "$top_s") (budget $bs): $state"
}
if [ "$budget" = 1 ]; then
  if [ "$b_check" -gt 0 ] || [ "$b_step" -gt 0 ]; then check_time_line; else echo "check time: no budget set"; fi
  exit 0
fi

owner=$(json_get github.owner); repo=$(json_get github.repo); number=$(json_get github.projectNumber)
{ [ -n "$owner" ] && [ -n "$repo" ] && [ -n "$number" ]; } || die "github.owner, github.repo and github.projectNumber are needed in $cfg"
st() { json_text "board.statuses.$1" "$2"; } # an empty name counts as not set (iteration 57)
# the statuses in the order of the table, tab separated
order="$(st specReview 'Spec review')	$(st approved Approved)	$(st inProgress 'In progress')	$(st review Review)	$(st spec Spec)	$(st ready Ready)	$(st backlog Backlog)	$(st 'done' Done)"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-status.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

flat() { JSON_MODE=flat JSON_FILE="$1" LC_ALL=C awk -f "$here/lib/json.awk"; }
run() { # run <what> <output file> <command...>: a failed call ends the script with the reason
  local what=$1 out=$2
  shift 2
  "$@" > "$out" 2> "$tmp/err" && return 0
  # a rate limit (iteration 130, #446): one line with the reset time, after one call of gh api rate_limit, and no more
  if gh_rate_limited "$tmp/err"; then gh_rate_line "$now"; die "$what: $GH_RATE_TEXT"; fi
  die "$what failed: $(tr '\n' ' ' < "$tmp/err")"
}

# the clock, read before the first gh call (the rate-limit line counts from it)
if [ -n "${NIGHTMILL_NOW:-}" ]; then now=$NIGHTMILL_NOW; nowl=""; else now=$(date +%s); nowl=$(date +%Y-%m-%dT%H:%M:%S); fi

run "gh project item-list" "$tmp/items.json" gh_call project item-list "$number" --owner "$owner" --limit 200 --format json
flat "$tmp/items.json" > "$tmp/items.flat" || die "gh project item-list gave no valid JSON"

run "gh pr list" "$tmp/prs.json" gh_call pr list --repo "$owner/$repo" --state all --limit 100 \
  --json number,title,headRefName,state,isDraft,updatedAt,statusCheckRollup,closingIssuesReferences
flat "$tmp/prs.json" > "$tmp/prs.flat" || die "gh pr list gave no valid JSON"

# the time of each item's last status change: GraphQL, a page of 100 items at a time
# found by owner and number, as scripts/history.sh does: no gh project view (iteration 130, #446)
query='query($o: String!, $n: Int!, $after: String) { repositoryOwner(login: $o) { ... on ProjectV2Owner { projectV2(number: $n) { items(first: 100, after: $after) { pageInfo { hasNextPage endCursor } nodes { createdAt content { ... on Issue { number timelineItems(last: 1, itemTypes: [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT]) { nodes { ... on ProjectV2ItemStatusChangedEvent { createdAt } } } } } } } } } } }'
agefiles=""; after=""; page=0
while :; do
  page=$((page + 1))
  if [ -z "$after" ]; then
    run "gh api graphql" "$tmp/age$page.json" gh_call api graphql -f query="$query" -f o="$owner" -F n="$number"
  else
    run "gh api graphql" "$tmp/age$page.json" gh_call api graphql -f query="$query" -f o="$owner" -F n="$number" -f after="$after"
  fi
  flat "$tmp/age$page.json" > "$tmp/age$page.flat" || die "gh api graphql gave no valid JSON"
  awk -F '\t' '$1 == "data.repositoryOwner.projectV2.items" && $2 == "object" { f = 1 } END { exit !f }' "$tmp/age$page.flat" ||
    die "gh api graphql did not give the items of project $number of $owner"
  agefiles="$agefiles $tmp/age$page.flat"
  more=$(awk -F '\t' '$1 == "data.repositoryOwner.projectV2.items.pageInfo.hasNextPage" { print $3 }' "$tmp/age$page.flat")
  after=$(awk -F '\t' '$1 == "data.repositoryOwner.projectV2.items.pageInfo.endCursor" { print $3 }' "$tmp/age$page.flat")
  { [ "$more" = true ] && [ -n "$after" ] && [ "$page" -lt 20 ]; } || break
done

# what the items that have not started wait for (iteration 141); status.awk names them, so the rule of what is shown is
# in one place
epic=$(json_text labels.epic epic)
waiting=$(ST_LIST=1 ST_ALL=$all ST_EPIC=$epic ST_ORDER=$order ST_ITEMS="$tmp/items.flat" LC_ALL=C awk -f "$here/lib/status.awk") ||
  die "awk could not read the board items"
deps_set "$owner" "$repo" "$number" "$(json_text board.statusField Status)" "$(st 'done' Done)"
read_waits() { deps_read "$tmp/waits.tsv" "$@" || { printf '%s\n' "$DEPS_WHY" >&2; return 1; }; }
# issue numbers, split on purpose
# shellcheck disable=SC2086
run "gh api graphql (dependencies)" "$tmp/waits.out" read_waits $waiting

# the slots, only when the project has a worktrees section
slots_configured=0
capline=""
: > "$tmp/slots.tsv"
if json_has worktrees; then
  slots_configured=1
  bash "$here/slot.sh" --status --porcelain > "$tmp/slots.tsv" 2> "$tmp/err" || die "slot.sh failed: $(tr '\n' ' ' < "$tmp/err")"
  # a note of the slot script (an unusable worktrees.stalledAfterMinutes) is passed through
  cat "$tmp/err" >&2
  # the capacity line, with the text of slot.sh --capacity (iteration 22)
  bash "$here/slot.sh" --capacity > "$tmp/capacity.txt" 2> "$tmp/err" || die "slot.sh failed: $(tr '\n' ' ' < "$tmp/err")"
  capline="capacity: $(sed -n 's/^slots: /slots /p' "$tmp/capacity.txt"), $(sed -n 's/^agents: /agents /p' "$tmp/capacity.txt")"
fi


ST_ALL=$all ST_PORCELAIN=$porcelain ST_JSON=$json ST_CAPACITY="${capline#capacity: }" ST_NOW=$now ST_NOWL=$nowl ST_SPECPREFIX=$(json_get git.specPrefix spec/) ST_EPIC=$epic \
  ST_ORDER=$order ST_ITEMS="$tmp/items.flat" ST_PRS="$tmp/prs.flat" ST_AGEFILES="${agefiles# }" ST_SLOTS="$tmp/slots.tsv" \
  ST_WAITS="$tmp/waits.tsv" ST_SLOTS_CONFIGURED=$slots_configured LC_ALL=C awk -f "$here/lib/status.awk"
if [ "$slots_configured" = 1 ] && [ "$json" = 0 ]; then
  if [ "$porcelain" = 1 ]; then printf 'capacity\t%s\n' "${capline#capacity: }"; else printf '%s\n' "$capline"; fi
fi
# the leftover processes of earlier runs (iteration 81), text form only: the lines of strays.sh, at most five
if [ "$porcelain" = 0 ] && [ "$json" = 0 ]; then
  st_rc=0
  bash "$here/strays.sh" > "$tmp/strays.txt" 2> "$tmp/strays.err" || st_rc=$?
  case "$st_rc" in
    0) LC_ALL=C awk '
         sub(/^stray: process /, "") { n++; if (n <= 5) print "leftover: process " $0 }
         END { if (n > 5) print "leftover: and " (n - 5) " more (bash scripts/strays.sh lists them)" }' "$tmp/strays.txt" ;;
    1) st_why=$(sed -n 's/^stray: not checked: //p' "$tmp/strays.txt" | head -n 1)
       [ -n "$st_why" ] || st_why=$(tr '\n' ' ' < "$tmp/strays.err" | sed 's/ *$//')
       echo "leftover: not checked: $st_why" ;;
    *) st_why=$(tr '\n' ' ' < "$tmp/strays.err" | sed 's/ *$//')
       echo "leftover: not checked: ${st_why:-strays.sh ended with exit code $st_rc}" ;;
  esac
fi
# the retrospective (iteration 100, docs/specs/iteration-100-retrospective.md decision 6), text form only: the line of
# retro.sh for exit 0 (not due, off) and 3 (due), else 'retro: not checked: <reason>'; never changes the exit code
if [ "$porcelain" = 0 ] && [ "$json" = 0 ]; then
  rt_rc=0
  bash "$here/retro.sh" > "$tmp/retro.txt" 2> "$tmp/retro.err" || rt_rc=$?
  case "$rt_rc" in
    0|3) sed -n 1p "$tmp/retro.txt" ;;
    *) rt_why=$(sed -n 's/^retro: cannot check: //p' "$tmp/retro.err" | head -n 1 | tr -d '\r')
       [ -n "$rt_why" ] || rt_why=$(sed -n 1p "$tmp/retro.err" | tr -d '\r')
       echo "retro: not checked: ${rt_why:-retro.sh exited with $rt_rc}" ;;
  esac
fi
if [ "$porcelain" = 0 ] && [ "$json" = 0 ] && { [ "$b_check" -gt 0 ] || [ "$b_step" -gt 0 ]; }; then check_time_line; fi
