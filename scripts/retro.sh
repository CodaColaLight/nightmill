#!/usr/bin/env bash
# scripts/retro.sh - is a retrospective due? The count of merged stories and the CI time since the last one, and the
# record of each retrospective (nightmill, iteration 100, #387). The rules and the texts are in
# docs/specs/iteration-100-retrospective.md (decisions 2 to 5).
#
#   retro.sh [--due]           # one line: off, due (exit 3) or not due (exit 0); exit 2 when it cannot check
#   retro.sh --ci              # the CI time of the latest 10 merged code pull requests, for the retrospective agent
#   retro.sh --record <code|ci|both> --started <YYYY-MM-DDTHH:MM:SSZ> --filed <k> [--epic <n>]
#   retro.sh -h | --help       # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project. It reads the base branch's .claude/nightmill.json
# (scripts/lib/baseconfig.sh; retro.afterStories, retro.ciMinutes, github.owner, github.repo, git.baseBranch,
# git.featurePrefix, git.fixPrefix, worktrees.root, github.ghTimeoutSeconds), the record
# <worktrees.root>/.slots/ledger.tsv (its free lines of merged feature branches and its retro lines) and one
# gh pr list --state merged (through scripts/lib/gh.sh); with both keys 0 it calls no gh. The counting is in
# scripts/lib/retro.awk. Only --record writes: one retro line appended to the ledger (lib/ledger.sh). A session's
# memory is never read. Exit code 0 not due, off or done, 3 due, 2 cannot check (the line 'retro: cannot check:
# <reason>' on standard error, nothing on standard output) or a usage error, 1 a record that was not written.
set -uo pipefail
usage_text="usage: retro.sh [--due] | --ci | --record <scope> --started <stamp> --filed <k> [--epic <n>] | --file <findings> --scope <scope> --started <stamp>"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"

# isutc <stamp>: a valid UTC stamp YYYY-MM-DDTHH:MM:SSZ after 1970-01-01T00:00:00Z
isutc() {
  local s=$1 e
  [[ "$s" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || return 1
  e=$(ledger_epoch "$s")
  [ "$e" -gt 0 ] && [ "$(ledger_stamp "$e")" = "$s" ]
}

mode=due; scope=""; started=""; filed=""; epic=""
case "${1:-}" in
  "") ;;
  --due) [ $# = 1 ] || usage ;;
  --ci) [ $# = 1 ] || usage; mode=ci ;;
  --record)
    mode=record
    [ $# -ge 2 ] || usage
    case "$2" in code|ci|both) scope=$2 ;; *) usage ;; esac
    shift 2
    while [ $# -gt 0 ]; do
      [ $# -ge 2 ] || usage
      case "$1" in
        --started) [ -z "$started" ] || usage; isutc "$2" || usage; started=$2 ;;
        --filed) [ -z "$filed" ] || usage; [[ "$2" =~ ^(0|[1-9][0-9]{0,2})$ ]] || usage; filed=$2 ;;
        --epic) [ -z "$epic" ] || usage; [[ "$2" =~ ^[1-9][0-9]{0,9}$ ]] || usage; epic=$2 ;;
        *) usage ;;
      esac
      shift 2
    done
    { [ -n "$started" ] && [ -n "$filed" ]; } || usage ;;
  *) usage ;;
esac

# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"

tmpfiles=()
cleanup() { [ ${#tmpfiles[@]} -eq 0 ] || rm -f "${tmpfiles[@]}"; }
trap cleanup EXIT
# stop <reason>: cannot check (exit 2), or for --record the record that was not written (exit 1)
stop() {
  if [ "$mode" = record ]; then echo "retro: the record was not written ($*)" >&2; exit 1; fi
  echo "retro: cannot check: $*" >&2; exit 2
}

# --- the config ---
# the common dir made absolute by the shell, as status.sh does, so the ledger's path keeps the caller's spelling
gitdir=$(git rev-parse --git-common-dir 2>/dev/null) || stop "run retro.sh from inside a git checkout of the project"
gitdir=$(CDPATH='' cd -- "$gitdir" && pwd) || stop "the git common dir $gitdir cannot be entered"
main=$(dirname "$gitdir")
base_config "$main" || stop "$base_cfg_stop"
[ -z "$base_cfg_tmp" ] || tmpfiles+=("$base_cfg_tmp")
[ -f "$base_cfg_file" ] || stop "no $base_cfg_file (run /nightmill:init)"
if ! err=$(json_load "$base_cfg_file" 2>&1); then stop "$err"; fi
# the note of a fallback after the stops, so that a stop is the first line of standard error
[ -z "$base_cfg_note" ] || echo "$base_cfg_note" >&2
json_load "$base_cfg_file"
gh_timeout_set "$(json_get github.ghTimeoutSeconds)"

root_rel=$(json_get worktrees.root); root_rel=${root_rel:-"../$(basename "$main")-wt"}
if [ -d "$main/$root_rel" ]; then root=$(cd "$main/$root_rel" && pwd); else root="$main/$root_rel"; fi
ledger="$root/.slots/ledger.tsv"

# --- --record: one retro line (decision 3) ---
if [ "$mode" = record ]; then
  mkdir -p "$root/.slots" 2>/dev/null || stop "cannot make $root/.slots"
  ledger_clock
  note=$( { ledger_append "$ledger" retro "$(ledger_stamp "$ledger_s")" "$started" "$scope" "$epic" "$filed" "" "" "" "" ""; } 2>&1 )
  if [ -n "$note" ]; then
    note=${note%%$'\n'*}
    note=${note#"slot: the record was not written ("}; note=${note%)}
    stop "$note"
  fi
  echo "retro: recorded the $scope retrospective started $started"
  exit 0
fi

# raw_of <path>: the kind and the value of a node, tab separated ("" when absent)
raw_of() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '$1 == ENVIRON["JSON_P"] { r = $2 "\t" $3 } END { print r }'
}
# whole <key> <max> <default>: retro.<key> as a whole number from 0 to max, or the cannot-check line
whole() {
  local r kind val shown
  r=$(raw_of "retro.$1")
  if [ -z "$r" ]; then printf '%s' "$3"; return 0; fi
  kind=${r%%$'\t'*}; val=${r#*$'\t'}
  if [ "$kind" = number ] && [[ "$val" =~ ^[0-9]{1,9}$ ]] && [ "$((10#$val))" -le "$2" ]; then printf '%s' "$((10#$val))"; return 0; fi
  case "$kind" in
    string) shown=$(json_quote "$(printf '%b' "$val")") ;;
    null) shown=null ;;
    object) shown='{...}' ;;
    array) shown='[...]' ;;
    *) shown=$val ;;
  esac
  echo "retro: cannot check: retro.$1 must be a whole number from 0 to $2, got $shown" >&2
  return 1
}
after=$(whole afterStories 1000 10) || exit 2
ci_min=$(whole ciMinutes 1440 15) || exit 2

if [ "$mode" = due ] && [ "$after" = 0 ] && [ "$ci_min" = 0 ]; then
  echo "retro: off (retro.afterStories and retro.ciMinutes are 0)"
  exit 0
fi

owner=$(json_get github.owner); repo=$(json_get github.repo)
{ [ -n "$owner" ] && [ -n "$repo" ]; } || stop "github.owner and github.repo are needed in $base_cfg_from"
base=$(json_text git.baseBranch main)
feat=$(json_text git.featurePrefix feat/)
fix=$(json_text git.fixPrefix fix/)

led=""
if [ "$mode" = due ] && [ -e "$ledger" ]; then
  { [ -f "$ledger" ] && [ -r "$ledger" ]; } || stop "the record $ledger cannot be read"
  led=$ledger
fi

# --- the merged listing (decision 2) ---
command -v gh >/dev/null 2>&1 || stop "gh is not installed or not on the PATH"
out=$(mktemp "${TMPDIR:-/tmp}/nightmill-retro.XXXXXX") || stop "cannot make a temporary file"
tmpfiles+=("$out" "$out.err" "$out.flat")
if ! gh_call pr list --repo "$owner/$repo" --state merged --base "$base" --limit 100 \
  --json number,headRefName,mergedAt,closingIssuesReferences,statusCheckRollup > "$out" 2> "$out.err"; then
  why=$(tr '\r\n' '  ' < "$out.err" | sed -e 's/  */ /g' -e 's/^ //' -e 's/ $//')
  stop "gh pr list failed: ${why:-no message}"
fi
JSON_MODE=flat JSON_FILE="$out" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$out.flat" 2>/dev/null || stop "gh pr list gave no valid JSON"

if [ "$mode" = ci ]; then
  RT_MODE=ci RT_FEAT=$feat RT_FIX=$fix RT_LEDGER="" LC_ALL=C awk -f "$here/lib/retro.awk" "$out.flat" || stop "the CI data could not be computed"
  exit 0
fi

res=$(RT_MODE=due RT_FEAT=$feat RT_FIX=$fix RT_LEDGER=$led LC_ALL=C awk -f "$here/lib/retro.awk" "$out.flat") || stop "the record $ledger cannot be read"
bad=""; cs=""; cis=""; ns=""; nc=""; med=""
while IFS=$'\t' read -r k a b; do
  case "$k" in
    bad) bad=$a ;;
    cs) cs=$a ;;
    cis) cis=$a ;;
    stories) ns=$a ;;
    ci) nc=$a; med=$b ;;
  esac
done <<<"$res"
[ -n "$ns" ] && [ -n "$nc" ] || stop "the counts could not be computed"
[ "${bad:-0}" = 0 ] || echo "retro: skipped $bad malformed retro lines of $ledger" >&2

start_text='the start (no retrospective recorded)'
cs_text=${cs:-$start_text}; cis_text=${cis:-$start_text}
reasons=""; parts=""
if [ "$after" = 0 ]; then
  parts="stories off (retro.afterStories is 0)"
elif [ "$ns" -ge "$after" ]; then
  reasons="$ns stories merged since $cs_text (retro.afterStories is $after)"
else
  parts="$ns of $after stories merged since $cs_text"
fi
if [ "$ci_min" = 0 ]; then
  ci_part="CI time off (retro.ciMinutes is 0)"
elif [ -z "$med" ]; then
  ci_part="median CI time not measured: $nc of 10 code pull requests with a CI time since $cis_text"
elif [ "$med" -gt $((ci_min * 60)) ]; then
  reasons="${reasons:+$reasons; }median CI time $(ledger_duration "$med") of the last 10 code pull requests is above $ci_min min (retro.ciMinutes)"
  ci_part=""
else
  ci_part="median CI time $(ledger_duration "$med") of the last 10 code pull requests, limit $ci_min min"
fi
if [ -n "$reasons" ]; then
  echo "retro: due: $reasons"
  exit 3
fi
echo "retro: not due: $parts; $ci_part"
exit 0
