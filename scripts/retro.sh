#!/usr/bin/env bash
# scripts/retro.sh - is a retrospective due? The count of merged stories and the CI time since the last one, and the
# record of each retrospective (nightmill, iteration 100, #387). The rules and the texts are in
# docs/specs/iteration-100-retrospective.md (decisions 2 to 5; --file: decisions 8 to 12).
#
#   retro.sh [--due]           # one line: off, due (exit 3) or not due (exit 0); exit 2 when it cannot check
#   retro.sh --ci              # the CI time of the latest 10 merged code pull requests, for the retrospective agent
#   retro.sh --record <code|ci|both> --started <YYYY-MM-DDTHH:MM:SSZ> --filed <k> [--epic <n>]
#   retro.sh --file <findings> --scope <code|ci|both> --started <YYYY-MM-DDTHH:MM:SSZ>
#                              # the retrospective agent's findings block: the ones not concrete or similar to an issue
#                              # are left out, the rest filed as one [Epic] and one [Story] each, as sub-issues, added
#                              # to the board (no status or label set: Backlog comes from its workflow Item added);
#                              # the kill switch and gate.sh --started <the stamp in seconds> before each create
#                              # (the time limit of a run on no issue, part 3); the run recorded as --record does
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
# --file: exit 0 filed (or nothing new) and recorded, 2 the findings are not in the form (nothing filed or recorded),
# 1 a failing search, create or record, the kill switch or the gate (each line names what was filed; not recorded).
# Its gh calls: gh issue list (the search of /story), gh issue create, gh issue view, gh api graphql (addSubIssue),
# gh project item-add and one gh project item-list; never gh project item-edit and never the label approved.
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
  --file)
    mode="file"
    [ $# -ge 2 ] || usage
    case "$2" in ""|--*) usage ;; esac
    findings=$2
    shift 2
    while [ $# -gt 0 ]; do
      [ $# -ge 2 ] || usage
      case "$1" in
        --scope) [ -z "$scope" ] || usage; case "$2" in code|ci|both) scope=$2 ;; *) usage ;; esac ;;
        --started) [ -z "$started" ] || usage; isutc "$2" || usage; started=$2 ;;
        *) usage ;;
      esac
      shift 2
    done
    { [ -n "$scope" ] && [ -n "$started" ]; } || usage ;;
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

# record: one retro line (decision 3) of $scope, $started, $epic and $filed; on failure the line 'retro: the record was
# not written (<note>)' on standard error (the slot: prefix of ledger_append's note not doubled) and exit 1
record() {
  local note
  mkdir -p "$root/.slots" 2>/dev/null || { echo "retro: the record was not written (cannot make $root/.slots)" >&2; exit 1; }
  ledger_clock
  note=$( { ledger_append "$ledger" retro "$(ledger_stamp "$ledger_s")" "$started" "$scope" "$epic" "$filed" "" "" "" "" ""; } 2>&1 )
  if [ -n "$note" ]; then
    note=${note%%$'\n'*}
    note=${note#"slot: the record was not written ("}; note=${note%)}
    echo "retro: the record was not written ($note)" >&2
    exit 1
  fi
}

# --- --record: one retro line (decision 3) ---
if [ "$mode" = record ]; then
  record
  echo "retro: recorded the $scope retrospective started $started"
  exit 0
fi

# --- --file: the findings filed as one epic and one story each (decisions 8 to 12, part 2) ---
if [ "$mode" = file ]; then
  owner=$(json_get github.owner); repo=$(json_get github.repo); project=$(json_get github.projectNumber)
  { [ -n "$owner" ] && [ -n "$repo" ] && [ -n "$project" ]; } || stop "github.owner, github.repo and github.projectNumber are needed in $base_cfg_from"
  work=$(mktemp "${TMPDIR:-/tmp}/nightmill-retro.XXXXXX") || stop "cannot make a temporary file"
  tmpfiles+=("$work" "$work.out" "$work.err" "$work.flat" "$work.body" "$work.form")
  # first <file>: the first line of gh's message, or <default>
  first() { local l; l=$(sed -n '1{s/\r$//;p;}' "$1" 2>/dev/null); printf '%s' "${l:-$2}"; }

  # the form (decision 8) and the checks of decision 9 that need no file system
  { [ -f "$findings" ] && [ -r "$findings" ]; } || { echo "retro: the findings are not in the form: $findings cannot be read" >&2; exit 2; }
  areas=""
  n_areas=$(json_len areas)
  for ((i = 0; i < n_areas; i++)); do
    [ "$(json_kind "areas[$i]")" = string ] && areas="$areas$(json_get "areas[$i]")"$'\n'
  done
  RT_MODE=form RT_AREAS=$areas LC_ALL=C awk -f "$here/lib/retro.awk" "$findings" > "$work.form" || stop "the findings could not be read"
  form_err=$(sed -n 's/^error	//p' "$work.form")
  if [ -n "$form_err" ]; then echo "retro: the findings are not in the form: $form_err" >&2; exit 2; fi

  # the findings: f_reason, f_title, f_area, f_ctx, f_goal, f_crit and f_ev (one per line) by index 1..n
  n=0
  f_reason=(); f_title=(); f_area=(); f_ctx=(); f_goal=(); f_crit=(); f_ev=()
  while IFS= read -r l; do
    k=${l%%$'\t'*}; v=${l#*$'\t'}
    case "$k" in
      F) n=$v; f_crit[n]=""; f_ev[n]="" ;;
      R) f_reason[n]=$v ;;
      T) f_title[n]=$v ;;
      A) f_area[n]=$v ;;
      X) f_ctx[n]=$v ;;
      G) f_goal[n]=$v ;;
      C) f_crit[n]="${f_crit[n]}$v"$'\n' ;;
      E) f_ev[n]="${f_ev[n]}$v"$'\n' ;;
    esac
  done < "$work.form"

  # ev_ok <evidence>: <path>:<line> (relative, no .., under the main checkout, line 1 or more) or #<n>
  ev_ok() {
    local e=$1 p
    case "$e" in
      \#*) [[ "${e#\#}" =~ ^[1-9][0-9]{0,9}$ ]]; return ;;
    esac
    [[ "$e" =~ ^(.+):[1-9][0-9]{0,9}$ ]] || return 1
    p=${BASH_REMATCH[1]}
    case "$p" in /*|\\*|[A-Za-z]:*|..|../*|*/..|*/../*|*\\..*) return 1 ;; esac
    [ -e "$main/$p" ]
  }
  for ((i = 1; i <= n; i++)); do
    if [ -z "${f_reason[i]}" ]; then
      while IFS= read -r e; do
        ev_ok "$e" || { f_reason[i]="the evidence $e does not exist"; break; }
      done <<<"${f_ev[i]%$'\n'}"
    fi
    [ -n "${f_reason[i]}" ] || [ "$i" -le 10 ] || f_reason[i]="over the limit of 10 findings per retrospective"
    [ -z "${f_reason[i]}" ] || echo "retro: not filed: \"${f_title[i]}\": ${f_reason[i]}"
  done

  # no duplicate (decision 10): /story's second search on each title kept, every search before the first create
  kept=(); kept_titles=""
  for ((i = 1; i <= n; i++)); do
    [ -z "${f_reason[i]}" ] || continue
    t=${f_title[i]}
    q=$(RT_MODE=keys RT_TITLE=$t LC_ALL=C awk -f "$here/lib/retro.awk" < /dev/null)
    if [ -z "$q" ]; then echo "retro: not filed: \"$t\": no key word in the title"; continue; fi
    command -v gh >/dev/null 2>&1 || { echo "retro: the search for existing issues failed: gh is not installed or not on the PATH; nothing was filed" >&2; exit 1; }
    if ! gh_call issue list --repo "$owner/$repo" --state all --search "$q in:title" --limit 100 \
      --json number,title,state,stateReason,labels,url > "$work.out" 2> "$work.err"; then
      echo "retro: the search for existing issues failed: $(first "$work.err" "gh issue list failed"); nothing was filed" >&2
      exit 1
    fi
    if ! JSON_MODE=flat JSON_FILE="$work.out" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$work.flat" 2>/dev/null; then
      echo "retro: the search for existing issues failed: gh issue list gave no valid JSON; nothing was filed" >&2
      exit 1
    fi
    sim=$(RT_MODE=similar RT_TITLE=$t RT_KEPT=$kept_titles LC_ALL=C awk -f "$here/lib/retro.awk" "$work.flat")
    cnt=""; hit=""
    while IFS= read -r l; do
      case "$l" in
        count$'\t'*) cnt=${l#*$'\t'} ;;
        issue$'\t'*) l=${l#*$'\t'}; hit="similar to #${l%%$'\t'*} ${l#*$'\t'}" ;;
        finding$'\t'*) hit="similar to the finding \"${l#*$'\t'}\"" ;;
      esac
    done <<<"$sim"
    [ "$cnt" != 100 ] || echo "The search hit its limit of 100 issues: older issues may not have been checked."
    if [ -n "$hit" ]; then echo "retro: not filed: \"$t\": $hit"; continue; fi
    kept+=("$i"); kept_titles="$kept_titles$t"$'\n'
  done

  epic=""
  if [ ${#kept[@]} -eq 0 ]; then
    echo "retro: no new finding; nothing filed"
    filed=0
    record
    exit 0
  fi

  # filing (decision 11): the epic, then each story; the kill switch and the gate before each create
  case "$scope" in code) scope_text="code review" ;; ci) scope_text="CI time" ;; *) scope_text="code review and CI time" ;; esac
  l_epic=$(json_text labels.epic epic); l_story=$(json_text labels.story story)
  l_spec=$(json_text labels.needsSpec needs-spec); l_area=$(json_text labels.areaPrefix area:)
  check=$(json_get verification.check); manual=$(json_text verification.manualCheckText "Manual check as the story describes")
  m=$(( ${#kept[@]} + 1 )); k=0
  stopfile="$gitdir/nightmill-stop"
  before_create() {
    local g rc
    if [ -e "$stopfile" ]; then
      echo "retro: stopped: the kill switch is set ($stopfile); $k of $m issues filed; not recorded" >&2
      exit 1
    fi
    g=$(bash "$here/gate.sh" --started "$(ledger_epoch "$started")" 2>&1); rc=$?
    if [ "$rc" != 0 ]; then
      printf '%s\n' "$g" >&2
      echo "retro: stopped by the gate; $k of $m issues filed; not recorded" >&2
      exit 1
    fi
  }
  # create <what> <title> <labels>: gh issue create with the body $work.body; sets c_num and c_url
  create() {
    c_num=""; c_url=""
    if gh_call issue create --repo "$owner/$repo" --title "$2" --label "$3" --body-file "$work.body" > "$work.out" 2> "$work.err"; then
      c_url=$(grep -E '/issues/[0-9]+' "$work.out" | tail -n 1 | tr -d '\r')
      c_num=$(printf '%s\n' "$c_url" | sed -n 's|.*/issues/\([0-9][0-9]*\).*|\1|p')
      [ -z "$c_num" ] || return 0
      printf 'gh gave no issue URL\n' > "$work.err"
    fi
    echo "retro: $1 could not be filed: $(first "$work.err" "gh issue create failed"); $k of $m issues filed; not recorded" >&2
    exit 1
  }
  # board_add <n> <url>: the issue on the board; its status comes from the board's workflow Item added
  board_add() {
    gh_call project item-add "$project" --owner "$owner" --url "$2" > /dev/null 2> "$work.err" ||
      echo "retro: #$1 was filed, but the board add failed: $(first "$work.err" "gh project item-add failed")"
  }
  # node_of <n>: the node id of an issue (node_id), or 1 with gh's message in $work.err
  node_of() {
    node_id=$(gh_call issue view "$1" --repo "$owner/$repo" --json id --jq .id 2> "$work.err" | tr -d '\r\n')
    [ -n "$node_id" ] || { [ -s "$work.err" ] || printf 'gh issue view gave no id\n' > "$work.err"; return 1; }
  }
  nums=(); titles=()
  # shellcheck disable=SC2016  # $p and $c are GraphQL variables, not shell ones
  sub_query='mutation($p:ID!,$c:ID!){ addSubIssue(input:{issueId:$p, subIssueId:$c}){ issue { number } } }'

  before_create
  title="[Epic] Retrospective ${started:0:10}: $scope_text"
  {
    printf '### Intent\n\nFindings of the retrospective started %s (%s), one story per finding, filed by /nightmill:retro.\n\n' "$started" "$scope_text"
    printf '### In scope / out of scope\n\n**In:** the stories below. **Out:** fixing anything not filed as a story.\n\n'
    printf "### References\n\nThe evidence in each story's Agent notes.\n\n"
    printf '### Stories\n\n'
  } > "$work.body"
  create "the epic" "$title" "$l_epic"
  epic=$c_num; k=1; nums+=("$c_num"); titles+=("$title")
  board_add "$c_num" "$c_url"
  epic_node=""; epic_err=""
  if node_of "$epic"; then epic_node=$node_id; else epic_err=$(first "$work.err" "gh issue view failed"); fi

  inv_n=$(json_len invariants); invs=""
  for ((j = 0; j < inv_n; j++)); do
    [ "$(json_kind "invariants[$j]")" = string ] || continue
    invs="$invs- [ ] $(json_get "invariants[$j]")"$'\n'
  done
  [ -n "$invs" ] || invs=$'None configured.\n'

  for i in "${kept[@]}"; do
    before_create
    title="[Story] ${f_title[i]}"
    {
      printf '### Area\n\n%s\n\n' "${f_area[i]}"
      printf '### Epic\n\n#%s\n\n' "$epic"
      printf '### Context\n\n%s\n\nFound by the retrospective started %s (%s).\n\n' "${f_ctx[i]}" "$started" "$scope_text"
      printf '### Goal\n\n%s\n\n' "${f_goal[i]}"
      printf '### Acceptance criteria\n\n'
      while IFS= read -r x; do [ -z "$x" ] || printf -- '- [ ] %s\n' "$x"; done <<<"${f_crit[i]}"
      printf '\n### Invariants this story must respect\n\n%s\n' "$invs"
      printf '### Out of scope\n\n- Anything the evidence does not show.\n\n'
      # shellcheck disable=SC2016  # the backticks are Markdown, not a command
      printf '### Verification\n\n- `%s` green\n- %s\n\n' "$check" "$manual"
      printf '### Agent notes\n\n'
      while IFS= read -r x; do [ -z "$x" ] || printf -- '- Evidence: %s\n' "$x"; done <<<"${f_ev[i]}"
    } > "$work.body"
    create "the story \"${f_title[i]}\"" "$title" "$l_story,$l_spec,$l_area${f_area[i]}"
    k=$((k + 1)); nums+=("$c_num"); titles+=("$title")
    # the attach of /story step 5: node ids, then addSubIssue
    if [ -n "$epic_err" ]; then
      echo "retro: #$c_num was filed, but the attach failed: $epic_err"
    elif ! node_of "$c_num"; then
      echo "retro: #$c_num was filed, but the attach failed: $(first "$work.err" "gh issue view failed")"
    elif ! gh_call api graphql -f query="$sub_query" \
      -f p="$epic_node" -f c="$node_id" > /dev/null 2> "$work.err"; then
      echo "retro: #$c_num was filed, but the attach failed: $(first "$work.err" "gh api graphql failed")"
    fi
    board_add "$c_num" "$c_url"
  done

  # the read-back by board.statusField; an item missing from the list is told apart from one with no status
  key=$(json_text board.statusField Status | tr '[:upper:]' '[:lower:]')
  list_err=""; board=""
  if ! gh_call project item-list "$project" --owner "$owner" --limit 200 --format json > "$work.out" 2> "$work.err"; then
    list_err=$(first "$work.err" "gh project item-list failed")
  elif ! JSON_MODE=flat JSON_FILE="$work.out" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$work.flat" 2>/dev/null; then
    list_err="gh project item-list gave no valid JSON"
  else
    board=$(RT_MODE=board RT_KEY=$key LC_ALL=C awk -f "$here/lib/retro.awk" "$work.flat")
  fi
  for ((j = 0; j < ${#nums[@]}; j++)); do
    num=${nums[j]}
    if [ -n "$list_err" ]; then
      echo "retro: filed #$num ${titles[j]}: the status was not read ($list_err)"
      continue
    fi
    row=$(printf '%s\n' "$board" | awk -F '\t' -v n="$num" '$1 == n { print "+" $2; exit }')
    if [ -z "$row" ]; then
      echo "retro: filed #$num ${titles[j]}: not among the board's first 200 items, so its status was not read"
    elif [ "$row" = "+" ]; then
      echo "retro: filed #$num ${titles[j]}: no status; the board's workflow Item added sets Backlog (/nightmill:init lists it)"
    else
      echo "retro: filed #$num ${titles[j]}: ${row#+}"
    fi
  done

  filed=$(( k - 1 ))
  record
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
