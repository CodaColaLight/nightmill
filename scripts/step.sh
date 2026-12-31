#!/usr/bin/env bash
# scripts/step.sh - the bookkeeping of a step in one call (nightmill, iteration 113, #540): the gate, the slot's
# report, the board status change and its read-back, in that order. The rules and the texts are in
# docs/specs/iteration-113-one-command-per-step.md (decisions 1 to 5 and 11).
#
#   step.sh --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step> [--criterion <list>] [--round <r>]]] [--status <status> [--keep <status> | --again-after <seconds>] [--pr <pr>]]
#   step.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project. In this order, each part only when its flags are given:
#   1. with --status: the refusal of Ready and Approved (exit 6), before any call; a status that is not one of the
#      five an agent sets (board.statuses.backlog, spec, specReview, inProgress, review) is exit 2;
#   2. the gate: gate.sh --issue <n> [--slot <s>], its output captured;
#   3. with --step: slot.sh --report <step> --slot <s> --skill <skill> --role <role> --issue <n>, then --criterion and
#      --round as given (iteration 143); a failed report does not stop it. slot.sh checks the two: one that is
#      missing, bad or given twice is no usage error here, and slot.sh's "report: ..." lines end the line of exit 0;
#   4. with --status: the status change and its read-back (gh project item-list, field-list, view, item-edit, every
#      call through scripts/lib/gh.sh); a status already at <status> or at the --keep status is not set again; one read
#      back as anything else is set once more (board automation); with --again-after <w> it is read once more after
#      <w> seconds and set once more when it moved.
#      With --status board.statuses.specReview (iteration 155, #275; docs/specs/iteration-155-spec-review-landed.md,
#      decision 3, docs/decisions/0014), --pr <pr> is required (and allowed with no other status): before any board call
#      it runs approval.sh --issue <n> --landed --pr <pr> from its own folder, and sets Spec review only when that exits
#      0, when the spec pull request is merged into the base branch and its checks passed. Otherwise nothing is set, its
#      line is approval.sh's line, and it exits 7.
# It stops at the first that fails. Every line goes to standard output, exactly one, but the usage error (standard
# error). Exit codes: 0 all went well, 1 and 4 the gate's pause, 2 the gate could not check (also the configuration, a
# status it does not set, a usage error), 3 the gate's limit (its line unchanged), 5 the status could not be set or
# read back, 6 Ready or Approved refused, 7 the spec has not landed (or the landed check could not run), Spec review
# not set.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; awk without GNU extensions.
set -uo pipefail
usage_text="usage: step.sh --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step> [--criterion <list>] [--round <r>]]] [--status <status> [--keep <status> | --again-after <seconds>] [--pr <pr>]]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

issue=""; slot=""; skill=""; role=""; step=""; status=""; keep=""; again=""; pr=""
has_status=""; has_keep=""
event_args=() # --criterion and --round as given, each with its value or bare
name_re='^[A-Za-z0-9][A-Za-z0-9-]{0,39}$'
while [ $# -gt 0 ]; do
  case "$1" in
    --issue|--slot|--skill|--role|--step|--status|--keep|--again-after|--pr)
      [ $# -ge 2 ] || usage
      case "$2" in --*) usage ;; esac
      v=$2
      case "$1" in
        --issue) [ -z "$issue" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; issue=$v ;;
        --slot) [ -z "$slot" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,9}$ ]] || usage; slot=$v ;;
        --skill) [ -z "$skill" ] || usage; [[ "$v" =~ $name_re ]] || usage; skill=$v ;;
        --role) [ -z "$role" ] || usage; [[ "$v" =~ $name_re ]] || usage; role=$v ;;
        --step) [ -z "$step" ] || usage; [[ "$v" =~ $name_re ]] || usage; step=$v ;;
        --status) [ -z "$has_status" ] || usage; has_status=1; status=$v ;;
        --keep) [ -z "$has_keep" ] || usage; has_keep=1; keep=$v ;;
        --again-after)
          [ -z "$again" ] || usage
          [[ "$v" =~ ^[1-9][0-9]{0,2}$ ]] || usage
          [ "$v" -le 120 ] || usage
          again=$v ;;
        --pr) [ -z "$pr" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; pr=$v ;;
      esac
      shift ;;
    --criterion|--round)
      event_args+=("$1")
      if [ $# -ge 2 ]; then case "$2" in --*) ;; *) event_args+=("$2"); shift ;; esac; fi ;;
    *) usage ;;
  esac
  shift
done
[ -n "$issue" ] || usage
if [ -n "$skill$role$step" ]; then
  { [ -n "$skill" ] && [ -n "$role" ] && [ -n "$step" ]; } || usage
  [ -n "$slot" ] || usage
fi
if [ -z "$has_status" ] && { [ -n "$has_keep" ] || [ -n "$again" ]; }; then usage; fi
if [ -n "$has_keep" ] && [ -n "$again" ]; then usage; fi
if [ -z "$has_status" ] && [ -n "$pr" ]; then usage; fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"

tmpfiles=()
cleanup() { [ ${#tmpfiles[@]} -eq 0 ] || rm -f "${tmpfiles[@]}"; }
trap cleanup EXIT

# trim <text>: without leading and trailing spaces
trim() {
  local s=$1
  while [ "${s# }" != "$s" ]; do s=${s# }; done
  while [ "${s% }" != "$s" ]; do s=${s% }; done
  printf '%s' "$s"
}
lower() { printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]'; }
# first_line <file>: its first non-empty line, without carriage returns
first_line() { tr -d '\r' < "$1" 2>/dev/null | awk 'NF { print; exit }'; }
# newtmp <variable>: a new temporary file in that variable, removed on exit. Called in this shell, never in a command
# substitution, whose subshell would lose the list of files to remove.
newtmp() {
  local f
  f=$(mktemp "${TMPDIR:-/tmp}/nightmill-step.XXXXXX") || return 1
  tmpfiles+=("$f")
  eval "$1=\$f"
}

# --- the configuration (only with --status: the status names, the board) ---
cfg_stop=""
read_config() {
  local gitdir main err
  gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { cfg_stop="run step.sh from inside a git checkout of the project"; return 1; }
  main=$(dirname "$gitdir")
  base_config "$main" || { cfg_stop=$base_cfg_stop; return 1; }
  [ -z "$base_cfg_tmp" ] || tmpfiles+=("$base_cfg_tmp")
  [ -f "$base_cfg_file" ] || { cfg_stop="no $base_cfg_file (run /nightmill:init)"; return 1; }
  if ! err=$(json_load "$base_cfg_file" 2>&1); then cfg_stop=$err; return 1; fi
  json_load "$base_cfg_file"
  st_backlog=$(json_text board.statuses.backlog Backlog)
  st_ready=$(json_text board.statuses.ready Ready)
  st_spec=$(json_text board.statuses.spec Spec)
  st_specreview=$(json_text board.statuses.specReview "Spec review")
  st_approved=$(json_text board.statuses.approved Approved)
  st_inprogress=$(json_text board.statuses.inProgress "In progress")
  st_review=$(json_text board.statuses.review Review)
  field=$(json_text board.statusField Status)
  owner=$(json_get github.owner)
  repo=$(json_get github.repo)
  project=$(json_get github.projectNumber)
  timeout_value=$(json_get github.ghTimeoutSeconds)
  cfg_from=$base_cfg_from
  return 0
}
st_ready=Ready; st_approved=Approved

# --- 1. the refusal of Ready and Approved, and the statuses the script sets ---
refuse() { # refuse <name as given, trimmed>
  echo "Stopped: refused: step.sh never sets $1; only the maintainer sets $st_ready and $st_approved. Nothing was run."
  exit 6
}
if [ -n "$has_status" ]; then
  status=$(trim "$status")
  [ -z "$has_keep" ] || keep=$(trim "$keep")
  refused=""
  for v in "$status" ${has_keep:+"$keep"}; do
    case "$(lower "$v")" in ready|approved) refused=$v; break ;; esac
  done
  if [ -n "$refused" ]; then
    read_config > /dev/null 2>&1 || { st_ready=Ready; st_approved=Approved; }
    refuse "$refused"
  fi
  if ! read_config; then
    echo "Stopped: step.sh could not read the configuration: $cfg_stop. Nothing was run."
    exit 2
  fi
  lr=$(lower "$st_ready"); la=$(lower "$st_approved")
  for v in "$status" ${has_keep:+"$keep"}; do
    lv=$(lower "$v")
    if [ "$lv" = "$lr" ] || [ "$lv" = "$la" ]; then refuse "$v"; fi
  done
  for v in "$status" ${has_keep:+"$keep"}; do
    case "$v" in
      "$st_backlog"|"$st_spec"|"$st_specreview"|"$st_inprogress"|"$st_review") ;;
      *)
        echo "Stopped: step.sh does not set $v: it sets $st_backlog, $st_spec, $st_specreview, $st_inprogress and $st_review. Nothing was run."
        exit 2 ;;
    esac
  done
  # iteration 155, decision 3: --pr goes with Spec review and with no other status
  if [ "$status" = "$st_specreview" ]; then [ -n "$pr" ] || usage; else [ -z "$pr" ] || usage; fi
fi

# --- 2. the gate ---
gate_cannot() {
  echo "Stopped: the gate could not check the pause and the limits: $1. Nothing more was started."
  exit 2
}
gout=""; gerr=""
newtmp gout || gate_cannot "cannot make a temporary file"
newtmp gerr || gate_cannot "cannot make a temporary file"
gargs=(--issue "$issue")
[ -z "$slot" ] || gargs+=(--slot "$slot")
gc=0
bash "$here/gate.sh" "${gargs[@]}" > "$gout" 2> "$gerr" || gc=$?
gline() { tr -d '\r' < "$gout" | awk -v p="$1" 'index($0, p) == 1 { print; exit }'; }
case "$gc" in
  0) ;;
  1|4)
    l=$(gline "gate: paused: ")
    if [ -n "$l" ]; then
      echo "Stopped: paused: ${l#gate: paused: }. Nothing more was started."
      exit "$gc"
    fi ;;
  3)
    l=$(gline "gate: limit: ")
    [ -n "$l" ] || l=$(first_line "$gout")
    if [ -n "$l" ]; then echo "$l"; exit 3; fi ;;
esac
if [ "$gc" != 0 ]; then
  l=""
  [ "$gc" != 2 ] || l=$(tr -d '\r' < "$gerr" | awk 'index($0, "gate: cannot check: ") == 1 { print; exit }')
  if [ -n "$l" ]; then gate_cannot "${l#gate: cannot check: }"; fi
  o=$(first_line "$gout"); [ -n "$o" ] || o=$(first_line "$gerr"); [ -n "$o" ] || o="no output"
  gate_cannot "gate.sh ended with $gc: $o"
fi
line="step: #$issue: gate go"

# --- 3. the report ---
notes="" # the "report: ..." lines of slot.sh, each after "; "
if [ -n "$step" ]; then
  newtmp rerr || rerr=/dev/null
  rc=0
  bash "$here/slot.sh" --report "$step" --slot "$slot" --skill "$skill" --role "$role" --issue "$issue" \
    ${event_args[@]+"${event_args[@]}"} > /dev/null 2> "$rerr" || rc=$?
  if [ "$rc" = 0 ]; then
    line="$line; reported $step to slot $slot"
    [ "$rerr" = /dev/null ] || notes=$(tr -d '\r' < "$rerr" | awk 'index($0, "report: ") == 1 { printf "; %s", $0 }')
  else
    why=""; [ "$rerr" = /dev/null ] || why=$(first_line "$rerr")
    line="$line; the report $step to slot $slot failed: ${why:-exit $rc}"
  fi
fi

if [ -z "$has_status" ]; then
  echo "$line$notes"
  exit 0
fi

# --- iteration 155, decision 3: Spec review only once the spec has landed (approval.sh --landed), before any board call ---
if [ "$status" = "$st_specreview" ]; then
  lout=""; lerr=""
  newtmp lout || { echo "Stopped: the landed check of #$issue could not run: cannot make a temporary file."; exit 7; }
  newtmp lerr || { echo "Stopped: the landed check of #$issue could not run: cannot make a temporary file."; exit 7; }
  lc=0
  bash "$here/approval.sh" --issue "$issue" --landed --pr "$pr" > "$lout" 2> "$lerr" || lc=$?
  if [ "$lc" != 0 ]; then
    l=$(first_line "$lout")
    if [ -z "$l" ]; then
      o=$(first_line "$lerr"); [ -n "$o" ] || o="exit $lc"
      l="Stopped: the landed check of #$issue could not run: $o."
    fi
    echo "$l"
    exit 7
  fi
fi

# --- 4. the status change and its read-back ---
stop5() { echo "Stopped: the status of #$issue could not be set to $status: $1."; exit 5; }
{ [ -n "$owner" ] && [ -n "$project" ]; } || stop5 "github.owner and github.projectNumber are needed in $cfg_from"
gh_timeout_set "$timeout_value"
key=$(lower "$field")
ans=""; aerr=""; raw=""
newtmp ans || stop5 "cannot make a temporary file"
newtmp aerr || stop5 "cannot make a temporary file"
newtmp raw || stop5 "cannot make a temporary file"

# ghp <sub> <args>...: gh project <sub> <args> through gh_call, the answer in $ans without carriage returns (Git
# Bash); a failure stops with exit 5
ghp() {
  local sub=$1 rc=0 why
  shift
  gh_call project "$sub" "$@" > "$raw" 2> "$aerr" || rc=$?
  if [ "$rc" = 0 ]; then
    tr -d '\r' < "$raw" > "$ans" || stop5 "cannot read the answer of gh project $sub"
    return 0
  fi
  why=$(first_line "$aerr")
  if [ "$rc" = 124 ] && [ -n "$why" ]; then stop5 "$why"; fi
  stop5 "gh project $sub failed: ${why:-exit $rc}"
}
# ghp_json <sub>: the answer of the last call loaded into JSON_FLAT
ghp_json() { json_load "$ans" > /dev/null 2>&1 || stop5 "the answer of gh project $1 is not valid JSON"; }

item=""; now=""
# read_status: item-list; sets item and now ("" for no status, else "S<name>")
read_status() {
  local r
  ghp item-list "$project" --owner "$owner" --limit 200 --format json
  ghp_json item-list
  r=$(printf '%s\n' "$JSON_FLAT" | N=$issue R="$(lower "$owner/$repo")" HASR="$repo" K="$key" LC_ALL=C awk -F '\t' '
    BEGIN { n = ENVIRON["N"]; r = ENVIRON["R"]; hasr = ENVIRON["HASR"] != ""; k = ENVIRON["K"]; max = -1 }
    match($1, /^items\[[0-9]+\]\./) {
      i = substr($1, 7, RLENGTH - 8) + 0; rest = substr($1, RLENGTH + 1)
      if (i > max) max = i
      if (rest == "id" && $2 == "string") id[i] = $3
      else if (rest == "content.number" && $2 == "number") num[i] = $3
      else if (rest == "content.type" && $2 == "string") ty[i] = $3
      else if (rest == "content.repository" && $2 == "string") rp[i] = tolower($3)
      else if (rest == k && $2 == "string") st[i] = "S" $3
    }
    END {
      for (i = 0; i <= max; i++) {
        if (num[i] != n || ty[i] != "Issue" || id[i] == "") continue
        if (hasr && rp[i] != r) continue
        print id[i] "\t" st[i]; exit
      }
    }')
  [ -n "$r" ] || stop5 "#$issue is not among the first 200 items of project $project of $owner"
  item=${r%%$'\t'*}
  now=${r#*$'\t'}
  [ -z "$now" ] || now="S$(printf '%b' "${now#S}")"
}
shown() { if [ -z "$now" ]; then printf 'no status'; else printf '%s' "${now#S}"; fi; }

fid=""; oid=""; pid=""
lookup() {
  local r
  ghp field-list "$project" --owner "$owner" --format json
  ghp_json field-list
  r=$(printf '%s\n' "$JSON_FLAT" | F="$field" S="$status" RD="$st_ready" AP="$st_approved" LC_ALL=C awk -F '\t' '
    BEGIN { max = -1 }
    match($1, /^fields\[[0-9]+\]\./) {
      i = substr($1, 8, RLENGTH - 9) + 0; rest = substr($1, RLENGTH + 1)
      if (i > max) max = i
      if (rest == "name" && $2 == "string") fn[i] = $3
      else if (rest == "id" && $2 == "string") fd[i] = $3
      else if (match(rest, /^options\[[0-9]+\]\./)) {
        j = substr(rest, 9, RLENGTH - 10) + 0; what = substr(rest, RLENGTH + 1)
        if (j + 0 > om[i] + 0) om[i] = j
        if (what == "name" && $2 == "string") on[i, j] = $3
        else if (what == "id" && $2 == "string") oi[i, j] = $3
      }
    }
    END {
      for (i = 0; i <= max; i++) {
        if (fn[i] != ENVIRON["F"] || fd[i] == "") continue
        s = ""; rd = ""; ap = ""
        for (j = 0; j <= om[i]; j++) {
          if (on[i, j] == ENVIRON["S"] && s == "") s = oi[i, j]
          if (on[i, j] == ENVIRON["RD"] && rd == "") rd = oi[i, j]
          if (on[i, j] == ENVIRON["AP"] && ap == "") ap = oi[i, j]
        }
        print "F\t" fd[i] "\t" s "\t" rd "\t" ap; exit
      }
    }')
  [ -n "$r" ] || stop5 "project $project has no field $field"
  r=${r#F$'\t'}
  fid=${r%%$'\t'*}; r=${r#*$'\t'}
  oid=${r%%$'\t'*}; r=${r#*$'\t'}
  local rid=${r%%$'\t'*} aid=${r#*$'\t'}
  [ -n "$oid" ] || stop5 "the field $field has no option $status"
  if [ -n "$rid" ] && [ "$oid" = "$rid" ]; then
    echo "Stopped: refused: the option $status of $field is the option $st_ready; step.sh never sets it."; exit 6
  fi
  if [ -n "$aid" ] && [ "$oid" = "$aid" ]; then
    echo "Stopped: refused: the option $status of $field is the option $st_approved; step.sh never sets it."; exit 6
  fi
  ghp view "$project" --owner "$owner" --format json
  ghp_json view
  pid=$(json_get id)
  [ -n "$pid" ] || stop5 "the answer of gh project view has no id"
}
edit() {
  [ -n "$oid" ] || lookup
  ghp item-edit --id "$item" --project-id "$pid" --field-id "$fid" --single-select-option-id "$oid"
}

read_status
if [ "$now" = "S$status" ]; then
  part="$status already, read back"
elif [ -n "$has_keep" ] && [ "$now" = "S$keep" ]; then
  part="$keep already, read back"
else
  edit
  read_status
  if [ "$now" = "S$status" ]; then
    part="$status set and read back"
  else
    moved=$(shown)
    edit
    read_status
    [ "$now" = "S$status" ] || stop5 "it reads $(shown) after it was set again"
    part="$status set twice and read back (the board had moved it to $moved)"
  fi
fi
if [ -n "$again" ]; then
  sleep "$again"
  read_status
  if [ "$now" = "S$status" ]; then
    part="$part and again after $again s"
  else
    moved=$(shown)
    edit
    read_status
    [ "$now" = "S$status" ] || stop5 "it reads $(shown) after it was set again"
    part="$part, set again after $again s (the board had moved it to $moved)"
  fi
fi
echo "$line; $part$notes"
exit 0
