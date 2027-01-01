#!/usr/bin/env bash
# scripts/pick.sh - the pick and the claim of an issue in one call each (nightmill, iteration 114, #541). The rules and
# the texts are in docs/specs/iteration-114-one-command-pick.md (decisions 1 to 8 and 12).
#
#   pick.sh --skill <spec|next|fix> [--issue <n>] [--no-gate]
#   pick.sh --skill <spec|next|fix> [--all] [--from <file>] [--except <n>[,<n>...]] [--porcelain] [--no-gate]
#   pick.sh --claim --issue <n> --expected <status>
#   pick.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project. It reads the base branch's .claude/nightmill.json
# (scripts/lib/baseconfig.sh; github.owner, github.repo, github.projectNumber, github.ghTimeoutSeconds,
# board.statusField, board.priorityField, board.priorities, board.statuses.*, labels.bug, labels.epic). Every gh call
# goes through scripts/lib/gh.sh (gh_call); it sets no board status.
# The pick lists the board once (gh project item-list, or the listing in --from: no gh call for the board), keeps
# the issues at the skill's status (spec: Ready, next: Approved, fix: Ready) without the epic label, without the bug label (with it for
# fix), not named in --except, and picks the one of the best priority rank (the first place in board.priorities, else
# last); two or more at that rank are a tie (exit 6). --issue <n> checks a named issue instead (the refusals of rule 1,
# exit 5; for next the state of the issue, exit 8 when it is closed or at Done; for fix a bug at In progress or Review is
# taken only while it has an open grant of one more run, iteration 148 decision 9). Once the issue is known it prints the
# picking line and, unless --no-gate, runs gate.sh --issue <n> right after it (point 2 of Parallel work), its exits
# mapped as step.sh maps them.
# An issue that waits for another one is not picked (iteration 141, #521; docs/specs/iteration-141-issue-dependencies.md,
# decisions 6 to 8; scripts/lib/deps.sh reads the dependencies, one gh api graphql call or more when there is a
# candidate). Without --issue it is left out before the ranking and named on standard error, 'Not started: #<n> waits for
# #<a> (<status>).', with --porcelain as a record "held" (the fifth field is that text); with none left, exit 5. A named
# issue at the status the skill starts from is refused with the same line on standard output, exit 5, before the picking
# line and the gate; at a later status it is not looked at. Dependencies that cannot be read are exit 2.
# --all (fix, next) prints every Ready bug or Approved story, by rank, then by number, and never a tie (next: iteration
# 144, #524). --porcelain prints records of five tab-separated fields (pick, tie, bug, story or held; the number, the
# status, the priority, the title) or "none<TAB><k>".
# The claim: gh api user, the assignees, the assignment when the login is not listed, the assignees and the status read
# back, and the assignment taken back when another login is now assigned (exit 0, 5 refused, 7 failed or claimed
# meanwhile). A claim that succeeds then looks at the record <worktrees.root>/.slots/ledger.tsv (iteration 148, #528,
# docs/specs/iteration-148-one-more-run-grant.md decision 6; lib/grant.sh): an open grant of the issue is used up with one
# grant-use line, named on a line 'Grant: ', and the label blocked is removed (a use that cannot be written is exit 7);
# after a stop by used-up rounds a line 'Round: ' says that the run has one more fix round or check fix round (iteration
# 150, #712, decision 3); a
# grant an earlier run left in use gets its grant-end line; an issue that is stopped and has no grant gets one stop-end
# line (each appended through scripts/event.sh, iteration 157). Without such lines the record is not touched. The refusal of a bug at In progress or Review whose granted run has
# written nothing for worktrees.stalledAfterMinutes records its stop, so that it can be granted again (decision 9). Every value from the board or gh is printed without control characters (C0, DEL, C1; the escapes \n, \t
# and \r of a flat record removed).
# Every line goes to standard output, but the usage error, the warning at 200 items and the issues that wait (standard
# error).
# Exit codes: 0 an issue (or the issues of --all), 1 and 4 the gate's pause, 2 the gate could not check, the
# configuration, the board, the state or the dependencies could not be read, a usage error, 3 the gate's limit, 5
# nothing to pick or a refusal, 6 a tie, 7 the claim failed, 8 a named issue of next that is closed or at Done.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; awk without GNU extensions.
set -uo pipefail
usage_text="usage: pick.sh --skill <spec|next|fix> [--issue <n> | [--all] [--from <file>] [--except <n>[,<n>...]] [--porcelain]] [--no-gate] | --claim --issue <n> --expected <status>"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

skill=""; issue=""; from=""; except=""; expected=""
has_all=""; has_from=""; has_except=""; has_porc=""; has_nogate=""; has_claim=""; has_expected=""
while [ $# -gt 0 ]; do
  case "$1" in
    --skill|--issue|--from|--except|--expected)
      [ $# -ge 2 ] || usage
      case "$2" in --*) usage ;; esac
      v=$2
      case "$1" in
        --skill) [ -z "$skill" ] || usage; case "$v" in spec|next|fix) skill=$v ;; *) usage ;; esac ;;
        --issue) [ -z "$issue" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; issue=$v ;;
        --from) [ -z "$has_from" ] || usage; [ -n "$v" ] || usage; has_from=1; from=$v ;;
        --except)
          [ -z "$has_except" ] || usage
          [[ "$v" =~ ^[1-9][0-9]{0,8}(,[1-9][0-9]{0,8})*$ ]] || usage
          has_except=1; except=$v ;;
        --expected) [ -z "$has_expected" ] || usage; has_expected=1; expected=$v ;;
      esac
      shift ;;
    --all) [ -z "$has_all" ] || usage; has_all=1 ;;
    --porcelain) [ -z "$has_porc" ] || usage; has_porc=1 ;;
    --no-gate) [ -z "$has_nogate" ] || usage; has_nogate=1 ;;
    --claim) [ -z "$has_claim" ] || usage; has_claim=1 ;;
    *) usage ;;
  esac
  shift
done
if [ -n "$has_claim" ]; then
  [ -z "$skill$has_all$has_from$has_except$has_porc$has_nogate" ] || usage
  { [ -n "$issue" ] && [ -n "$has_expected" ]; } || usage
  n_bytes=$(printf '%s' "$expected" | LC_ALL=C wc -c | tr -d ' ')
  { [ "$n_bytes" -ge 1 ] && [ "$n_bytes" -le 60 ]; } || usage
  # a control character: C0, DEL or a C1 sequence (0xC2 0x80 to 0xC2 0x9F)
  case "$expected" in *$'\n'*) usage ;; esac
  printf '%s' "$expected" | LC_ALL=C awk '
    BEGIN { c0 = "\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177"
            c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237" }
    { s = s (NR > 1 ? "\n" : "") $0 }
    END {
      if (NR > 1) exit 1
      n = length(s)
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (index(c0, c) > 0) exit 1
        if (c == "\302" && i < n && index(c1, substr(s, i + 1, 1)) > 0) exit 1
      }
    }' || usage
else
  [ -n "$skill" ] || usage
  [ -z "$has_expected" ] || usage
  if [ -n "$issue" ]; then [ -z "$has_all$has_from$has_except$has_porc" ] || usage; fi
fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"
# shellcheck source=scripts/lib/deps.sh
. "$here/lib/deps.sh"
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"
# shellcheck source=scripts/lib/grant.sh
. "$here/lib/grant.sh"

tmpfiles=()
cleanup() { [ ${#tmpfiles[@]} -eq 0 ] || rm -f "${tmpfiles[@]}"; }
trap cleanup EXIT

lower() { printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]'; }
# first_line <file>: its first non-empty line, without carriage returns
first_line() { tr -d '\r' < "$1" 2>/dev/null | awk 'NF { print; exit }'; }
# newtmp <variable>: a new temporary file in that variable, removed on exit (called in this shell)
newtmp() {
  local f
  f=$(mktemp "${TMPDIR:-/tmp}/nightmill-pick.XXXXXX") || return 1
  tmpfiles+=("$f")
  eval "$1=\$f"
}
# clean(s, esc), an awk function: s without control characters (decision 7): with esc (a value of a flat record) the
# escapes \n, \t and \r removed and \\ made one \; every byte 0x01 to 0x1F and 0x7F removed, and every C1 sequence
# 0xC2 0x80 to 0xC2 0x9F. Byte by byte (LC_ALL=C), the sets as strings of octal escapes, so every awk reads them alike.
CLEAN_AWK='
  BEGIN { c0 = "\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177"
          c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237" }
  function clean(s, esc,   out, n, i, c, d) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (esc && c == "\\" && i < n) {
        d = substr(s, i + 1, 1)
        if (d == "n" || d == "t" || d == "r") { i++; continue }
        if (d == "\\") { out = out "\\"; i++; continue }
      }
      if (index(c0, c) > 0) continue
      if (c == "\302" && i < n && index(c1, substr(s, i + 1, 1)) > 0) { i++; continue }
      out = out c
    }
    return out
  }'
clean_text() { LC_ALL=C awk "$CLEAN_AWK"' { print clean($0, 0) }'; }

# --- the configuration ---
cfg_stop=""; main=""
read_config() {
  local gitdir err
  gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { cfg_stop="run pick.sh from inside a git checkout of the project"; return 1; }
  main=$(dirname "$gitdir")
  base_config "$main" || { cfg_stop=$base_cfg_stop; return 1; }
  [ -z "$base_cfg_tmp" ] || tmpfiles+=("$base_cfg_tmp")
  [ -f "$base_cfg_file" ] || { cfg_stop="no $base_cfg_file (run /nightmill:init)"; return 1; }
  if ! err=$(json_load "$base_cfg_file" 2>&1); then cfg_stop=$err; return 1; fi
  json_load "$base_cfg_file"
  return 0
}
if ! read_config; then
  echo "Stopped: pick.sh could not read the configuration: $cfg_stop. Nothing was changed."
  exit 2
fi
owner=$(json_get github.owner)
project=$(json_get github.projectNumber)
st_backlog=$(json_text board.statuses.backlog Backlog)
st_ready=$(json_text board.statuses.ready Ready)
st_spec=$(json_text board.statuses.spec Spec)
st_specreview=$(json_text board.statuses.specReview "Spec review")
st_approved=$(json_text board.statuses.approved Approved)
st_inprogress=$(json_text board.statuses.inProgress "In progress")
st_review=$(json_text board.statuses.review Review)
st_done=$(json_text board.statuses.done Done)
status_key=$(lower "$(json_text board.statusField Status)")
prio_key=$(lower "$(json_text board.priorityField Priority)")
lb_bug=$(json_text labels.bug bug)
lb_epic=$(json_text labels.epic epic)
prios=""
if json_has board.priorities; then
  np=$(json_len board.priorities)
  for ((i = 0; i < np; i++)); do prios="$prios$(json_get "board.priorities[$i]")"$'\n'; done
else
  prios=$'Critical\nHigh\nMedium\nLow\n'
fi
gh_timeout_set "$(json_get github.ghTimeoutSeconds)"
if [ -z "$owner" ] || [ -z "$project" ]; then
  echo "Stopped: github.owner and github.projectNumber are needed in $base_cfg_from. Nothing was changed."
  exit 2
fi

# why <rc> <stderr file>: gh's first line of standard error (the timeout line of gh_call too), else "exit <rc>"
why() {
  local w
  w=$(first_line "$2")
  if [ -n "$w" ]; then printf '%s' "$w"; else printf 'exit %s' "$1"; fi
}
# the slots' record and the start of the driver's step, for the grant (iteration 148)
root_rel=$(json_get worktrees.root); record="$main/${root_rel:-"../$(basename "$main")-wt"}/.slots/ledger.tsv"
step_start=""; rs=${NIGHTMILL_RUN_STARTED:-}
if [[ "$rs" =~ ^[0-9]{1,12}$ ]]; then step_start=$(ledger_stamp $((10#$rs))); fi
ans=""; aerr=""
newtmp ans || { echo "Stopped: pick.sh could not read the configuration: cannot make a temporary file. Nothing was changed."; exit 2; }
newtmp aerr || { echo "Stopped: pick.sh could not read the configuration: cannot make a temporary file. Nothing was changed."; exit 2; }
# ghc <args>...: gh_call <args>, its answer in $ans without carriage returns, its standard error in $aerr; the exit code
ghc() {
  local rc=0
  gh_call "$@" > "$ans.raw" 2> "$aerr" || rc=$?
  tr -d '\r' < "$ans.raw" > "$ans" 2>/dev/null
  rm -f "$ans.raw"
  return "$rc"
}

# ============================== the claim (decision 8) ==============================
if [ -n "$has_claim" ]; then
  n=$issue
  # claim_grant: what the claim writes into the record (iteration 148 decision 6)
  claim_grant() {
    local rc=0
    grant_read "$record" "$n"
    if [ "$GRANT_STATE" = open ]; then
      if ! grant_append "$record" grant-use "$step_start" "$GRANT_AT" "" "" "$n"; then
        echo "pick: the record was not written ($GRANT_WHY)" >&2
        echo "Stopped: the grant of #$n could not be recorded as used. The assignment stays."; exit 7
      fi
      echo "Grant: #$n runs on one more run, granted by $GRANT_WHO at $GRANT_AT, after: ${STOP_TEXT%.}."
      case "$GRANT_WORD" in
        fix-rounds) echo "Round: #$n has one more fix round in this run." ;;
        check-rounds) echo "Round: #$n has one more check fix round in this run." ;;
      esac
      ghc issue view "$n" --json labels --jq '.labels[].name' || rc=$?
      if [ "$rc" = 0 ]; then
        grep -qxF blocked "$ans" || return 0
        ghc issue edit "$n" --remove-label blocked || rc=$?
      fi
      [ "$rc" = 0 ] || echo "The label blocked could not be removed: $(why "$rc" "$aerr" | clean_text)."
    elif [ "$GRANT_STATE" = in-use ]; then
      grant_append "$record" grant-end "" "$GRANT_AT" "" "" "$n" || echo "pick: the end of the earlier granted run was not recorded ($GRANT_WHY)" >&2
    elif [ -n "$STOP_NOW" ]; then
      grant_append "$record" stop-end "" "$STOP_AT" "" "" "$n" || echo "pick: the end of the stop was not recorded ($GRANT_WHY)" >&2
    fi
  }
  # logins <file>: the logins of a comma-separated answer, cleaned, one per line, empty ones left out
  logins() { head -n 1 "$1" | tr ',' '\n' | clean_text | awk 'NF'; }
  joined() { awk 'NR > 1 { printf "," } { printf "%s", $0 }'; }
  rc=0; ghc api user --jq .login || rc=$?
  if [ "$rc" != 0 ]; then
    echo "Stopped: #$n could not be claimed: gh api user failed: $(why "$rc" "$aerr"). Nothing was changed."; exit 7
  fi
  login=$(head -n 1 "$ans" | clean_text)
  if [ -z "$login" ]; then
    echo "Stopped: #$n could not be claimed: gh api user failed: the answer is empty. Nothing was changed."; exit 7
  fi
  view_filter='[.assignees[].login] | join(",")'
  # 2. the check before
  rc=0; ghc issue view "$n" --json assignees --jq "$view_filter" || rc=$?
  if [ "$rc" != 0 ]; then
    echo "Stopped: #$n could not be claimed: the assignees could not be read: $(why "$rc" "$aerr"). Nothing was changed."; exit 7
  fi
  before=$(logins "$ans")
  others=$(printf '%s\n' "$before" | awk -v me="$login" 'NF && $0 != me')
  if [ -n "$others" ]; then
    echo "#$n is assigned to $(printf '%s\n' "$before" | joined), not to $login; the maintainer removes that assignee first. Nothing was changed."
    exit 5
  fi
  # 3. the assignment
  made=0
  if ! printf '%s\n' "$before" | awk -v me="$login" '$0 == me { f = 1 } END { exit !f }'; then
    rc=0; ghc issue edit "$n" --add-assignee @me || rc=$?
    if [ "$rc" != 0 ]; then
      echo "Stopped: #$n could not be assigned to $login: $(why "$rc" "$aerr"). Nothing was changed; the status of #$n is $expected."; exit 7
    fi
    made=1
  fi
  # 4. the re-read
  readback() { echo "Stopped: #$n could not be read back after the assignment: $1. The assignment to $login stays; the status of #$n is $expected."; exit 7; }
  rc=0; ghc issue view "$n" --json assignees --jq "$view_filter" || rc=$?
  [ "$rc" = 0 ] || readback "$(why "$rc" "$aerr")"
  after=$(logins "$ans")
  k=$(printf '%s' "$status_key" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
  rc=0; ghc project item-list "$project" --owner "$owner" --limit 200 --format json --jq ".items[] | select(.content.number == $n) | .[\"$k\"]" || rc=$?
  [ "$rc" = 0 ] || readback "$(why "$rc" "$aerr")"
  now=$(head -n 1 "$ans" | clean_text)
  [ "$now" != null ] || now=""
  # 5. the decision
  if [ "$after" = "$login" ] && [ "$now" = "$expected" ]; then
    if [ "$made" = 1 ]; then w=now; else w=already; fi
    echo "Claimed #$n for $login: assigned $w, at $expected."
    claim_grant
    exit 0
  fi
  others=$(printf '%s\n' "$after" | awk -v me="$login" 'NF && $0 != me')
  mine=0
  if printf '%s\n' "$after" | awk -v me="$login" '$0 == me { f = 1 } END { exit !f }'; then mine=1; fi
  if [ -n "$others" ] && [ "$made" = 1 ]; then
    rc=0; ghc issue edit "$n" --remove-assignee @me || rc=$?
    if [ "$rc" = 0 ]; then
      mine=back
    else
      echo "The assignment of #$n to $login could not be taken back: $(why "$rc" "$aerr")."
    fi
  fi
  case "$mine" in
    back) tail_text="The assignment to $login was taken back; nothing else was changed." ;;
    1) tail_text="The assignment to $login stays; nothing else was changed." ;;
    *) tail_text="Nothing else was changed." ;;
  esac
  shown_a=$(printf '%s\n' "$after" | awk 'NF' | joined); [ -n "$shown_a" ] || shown_a=none
  shown_s=$now; [ -n "$shown_s" ] || shown_s="no status"
  echo "Stopped: #$n was claimed meanwhile: assignees $shown_a, status $shown_s; expected $login alone at $expected. $tail_text"
  exit 7
fi

# ============================== the pick (decisions 2 to 6) ==============================
board_stop() { echo "Stopped: the board could not be read: $1. Nothing was changed."; exit 2; }
flat=""; rows=""
newtmp flat || board_stop "cannot make a temporary file"
newtmp rows || board_stop "cannot make a temporary file"
if [ -n "$has_from" ]; then
  tr -d '\r' < "$from" > "$ans" 2>/dev/null || board_stop "$from is not valid JSON"
  JSON_MODE=flat JSON_FILE="$ans" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$flat" 2>/dev/null || board_stop "$from is not valid JSON"
else
  rc=0; ghc project item-list "$project" --owner "$owner" --limit 200 --format json || rc=$?
  if [ "$rc" != 0 ]; then
    w=$(first_line "$aerr")
    if [ "$rc" = 124 ] && [ -n "$w" ]; then board_stop "$w"; fi
    board_stop "gh project item-list failed: ${w:-exit $rc}"
  fi
  JSON_MODE=flat JSON_FILE="$ans" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$flat" 2>/dev/null || board_stop "the answer of gh project item-list is not valid JSON"
fi
# the rows: number, type, status, priority, labels (,a,b,), title, each cleaned; the item count on the last line
LC_ALL=C awk -F '\t' -v sk="$status_key" -v pk="$prio_key" "$CLEAN_AWK"'
  match($1, /^items\[[0-9]+\]/) {
    i = substr($1, 7, RLENGTH - 7) + 0; rest = substr($1, RLENGTH + 1); if (i + 1 > n) n = i + 1
    if (rest == ".content.number" && $2 == "number") num[i] = $3
    else if (rest == ".content.type" && $2 == "string") ty[i] = clean($3, 1)
    else if (rest == ".content.title" && $2 == "string") ct[i] = clean($3, 1)
    else if (rest == ".title" && $2 == "string") t[i] = clean($3, 1)
    else if (rest == "." sk && $2 == "string") st[i] = clean($3, 1)
    else if (rest == "." pk && $2 == "string") pr[i] = clean($3, 1)
    else if (rest ~ /^\.labels\[[0-9]+\]$/ && $2 == "string") lb[i] = lb[i] "," clean($3, 1) ","
  }
  END {
    for (i = 0; i < n; i++) {
      if (num[i] == "") continue
      tt = (ct[i] != "") ? ct[i] : t[i]
      print num[i] "\t" ty[i] "\t" st[i] "\t" pr[i] "\t" (lb[i] == "" ? "," : lb[i]) "\t" tt
    }
    print "#\t" n + 0
  }' "$flat" > "$rows"
count=$(tail -n 1 "$rows" | cut -f 2)
if [ "${count:-0}" -ge 200 ]; then
  echo "pick: the board listing returned 200 items, its limit; items past it may be missing." >&2
fi

# shown_prio <priority>: the priority when it is in board.priorities, else "no priority"
shown_prio() {
  if [ -n "$1" ] && printf '%s' "$prios" | awk -v p="$1" '$0 == p { f = 1 } END { exit !f }'; then printf '%s' "$1"; else printf 'no priority'; fi
}
# read_deps <n>...: the issues among these that wait, in $held (lib/deps.sh); a failed read ends the pick (decision 8)
held=""
newtmp held || board_stop "cannot make a temporary file"
deps_set "$owner" "$(json_get github.repo)" "$project" "$(json_text board.statusField Status)" "$st_done"
read_deps() {
  deps_read "$held" "$@" && return 0
  echo "Stopped: the dependencies could not be read: $(printf '%s\n' "$DEPS_WHY" | clean_text). Nothing was changed."
  exit 2
}
shown_status() { if [ -n "$1" ]; then printf '%s' "$1"; else printf 'no status'; fi; }

# --- the gate's point 2, right after the picking line (decision 5) ---
gate_cannot() {
  echo "Stopped: the gate could not check the pause and the limits: $1. Nothing more was started."
  exit 2
}
run_gate() { # run_gate <n> <exit code on a go>
  local gout="" gerr="" gc=0 l o
  [ -z "$has_nogate" ] || exit "$2"
  newtmp gout || gate_cannot "cannot make a temporary file"
  newtmp gerr || gate_cannot "cannot make a temporary file"
  bash "$here/gate.sh" --issue "$1" > "$gout" 2> "$gerr" || gc=$?
  gline() { tr -d '\r' < "$gout" | awk -v p="$1" 'index($0, p) == 1 { print; exit }'; }
  case "$gc" in
    0) exit "$2" ;;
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
  l=""
  [ "$gc" != 2 ] || l=$(tr -d '\r' < "$gerr" | awk 'index($0, "gate: cannot check: ") == 1 { print; exit }')
  if [ -n "$l" ]; then gate_cannot "${l#gate: cannot check: }"; fi
  o=$(first_line "$gout"); [ -n "$o" ] || o=$(first_line "$gerr"); [ -n "$o" ] || o="no output"
  gate_cannot "gate.sh ended with $gc: $o"
}

# --- a named issue (rule 1, decision 3) ---
if [ -n "$issue" ]; then
  n=$issue
  row=$(LC_ALL=C awk -F '\t' -v n="$n" '$1 != "#" && $1 == n && $2 == "Issue" { print; exit }' "$rows")
  if [ -z "$row" ]; then
    echo "#$n is not an issue among the first 200 items of project $project of $owner."; exit 5
  fi
  r=${row#*$'\t'}; r=${r#*$'\t'}
  status=${r%%$'\t'*}; r=${r#*$'\t'}
  prio=${r%%$'\t'*}; r=${r#*$'\t'}
  labels=${r%%$'\t'*}; title=${r#*$'\t'}
  refuse() { echo "$1"; exit 5; }
  is_bug=0; case "$labels" in *",$lb_bug,"*) is_bug=1 ;; esac
  case "$labels" in
    *",$lb_epic,"*)
      case "$skill" in
        fix) refuse "#$n is an epic, not a bug; /fix only takes Ready bugs." ;;
        *) refuse "#$n is an epic; /$skill takes stories, not epics." ;;
      esac ;;
  esac
  if [ "$skill" = fix ]; then
    [ "$is_bug" = 1 ] || refuse "#$n is not a bug (no label $lb_bug); /spec and /next take stories."
  else
    [ "$is_bug" = 0 ] || refuse "#$n is a bug; /fix takes it."
  fi
  s=$(shown_status "$status")
  # died_grant: a bug has no later run whose claim could end a granted run that died, so its refusal records the stop
  # (iteration 148 decision 9)
  died_grant() {
    local stalled
    grant_read "$record" "$n"
    [ "$GRANT_STATE" = in-use ] || return 0
    stalled=$(json_get worktrees.stalledAfterMinutes); [[ "$stalled" =~ ^[1-9][0-9]{0,5}$ ]] || stalled=30
    ledger_clock
    # ledger_s is set by ledger_clock (lib/ledger.sh)
    # shellcheck disable=SC2154
    [ $((ledger_s - $(ledger_epoch "$GRANT_LAST_AT"))) -ge $((stalled * 60)) ] || return 0
    if grant_append "$record" stop "$step_start" "" "$GRANT_WORD" "the granted run ended without a report" "$n"; then
      echo "The granted run of #$n ended without a report; the page can grant one more."
    else
      echo "pick: the stop of the granted run was not recorded ($GRANT_WHY)" >&2
    fi
  }
  # not_waiting: refuse the issue when it waits for another one (iteration 141, decision 7)
  not_waiting() {
    read_deps "$n"
    [ ! -s "$held" ] || refuse "Not started: $(cut -f 2 "$held")."
  }
  line="Picking #$n \"$title\": $s, $(shown_prio "$prio"), named by number"
  if [ "$skill" = next ]; then
    rc=0; ghc issue view "$n" --json state --jq .state || rc=$?
    if [ "$rc" != 0 ]; then
      echo "Stopped: the state of #$n could not be read: $(why "$rc" "$aerr"). Nothing was changed."; exit 2
    fi
    state=$(head -n 1 "$ans" | clean_text)
    if [ "$state" = CLOSED ] || [ "$status" = "$st_done" ]; then
      echo "$line"
      run_gate "$n" 8
    fi
  fi
  case "$skill" in
    spec)
      case "$status" in
        "$st_ready") not_waiting; echo "$line"; run_gate "$n" 0 ;;
        "$st_spec"|"$st_specreview") echo "$line"; run_gate "$n" 0 ;;
        "$st_backlog") refuse "#$n is at $s, not $st_ready, $st_spec or $st_specreview; only the maintainer moves a story to $st_ready." ;;
        "$st_approved"|"$st_inprogress"|"$st_review") refuse "#$n is at $s, not $st_ready, $st_spec or $st_specreview; /next takes it." ;;
        "$st_done") refuse "#$n is at $s; nothing is left to do." ;;
        *) refuse "#$n is at $s, not $st_ready, $st_spec or $st_specreview." ;;
      esac ;;
    next)
      case "$status" in
        "$st_approved") not_waiting; echo "$line"; run_gate "$n" 0 ;;
        "$st_inprogress"|"$st_review") echo "$line"; run_gate "$n" 0 ;;
        "$st_backlog") refuse "#$n is at $s, not $st_approved, $st_inprogress or $st_review; only the maintainer moves a story to $st_ready." ;;
        "$st_ready"|"$st_spec") refuse "#$n is at $s, not $st_approved, $st_inprogress or $st_review; /spec takes it." ;;
        "$st_specreview") refuse "#$n is at $s, not $st_approved, $st_inprogress or $st_review; the maintainer approves its spec first." ;;
        *) refuse "#$n is at $s, not $st_approved, $st_inprogress or $st_review." ;;
      esac ;;
    fix)
      if [ -n "$status" ] && [ "$status" = "$st_ready" ]; then not_waiting; echo "$line"; run_gate "$n" 0; fi
      stopped_bug=""
      if [ -n "$status" ] && { [ "$status" = "$st_inprogress" ] || [ "$status" = "$st_review" ]; }; then stopped_bug=1; fi
      if [ -n "$stopped_bug" ]; then
        grant_read "$record" "$n"
        if [ "$GRANT_STATE" = open ]; then echo "$line"; run_gate "$n" 0; fi
      fi
      echo "#$n is at $s, not $st_ready; /fix only takes Ready bugs."
      [ -z "$stopped_bug" ] || died_grant
      exit 5 ;;
  esac
fi

# --- the board's pick (decisions 2, 4 and 6) ---
case "$skill" in
  spec) take=$st_ready; one=story; many=stories; want_bug=0 ;;
  next) take=$st_approved; one=story; many=stories; want_bug=0 ;;
  *) take=$st_ready; one=bug; many=bugs; want_bug=1 ;;
esac
numf=""
newtmp numf || board_stop "cannot make a temporary file"
# choose <list>: the pick from the rows; with <list> 1 only the numbers of the candidates, one per line. The issues in
# $held are left out before the ranking (iteration 141, decision 6)
choose() {
  LIST=$1 HELD=$held PRIOS=$prios TAKE=$take RD=$st_ready AP=$st_approved BUG=",$lb_bug," EPIC=",$lb_epic," \
  EXCEPT=",$except," SKILL=$skill WANTBUG=$want_bug ONE=$one MANY=$many ALL=${has_all:-0} PORC=${has_porc:-0} NUMF=$numf \
  LC_ALL=C awk -F '\t' '
  function rank_of(p) { return (p != "" && (p in rank)) ? rank[p] : 999999 }
  function prio_of(p) { return (p != "" && (p in rank)) ? p : "no priority" }
  function shown(s) { return s == "" ? "no status" : s }
  # order <count> <array> <by number>: the rows in the array sorted by rank, then by place in the listing (or, with
  # by number 1, by number; with 2 by number alone), in place
  function order(m, idx, bynum,   i, j, x, a, b) {
    for (i = 2; i <= m; i++) {
      x = idx[i]
      for (j = i - 1; j >= 1; j--) {
        a = idx[j]
        if (bynum == 2) { if (kn[a] + 0 <= kn[x] + 0) break; idx[j + 1] = a; continue }
        if (kr[a] > kr[x] || (kr[a] == kr[x] && ((bynum && kn[a] + 0 > kn[x] + 0) || (!bynum && a > x)))) idx[j + 1] = a
        else break
      }
      idx[j + 1] = x
    }
  }
  BEGIN {
    np = split(ENVIRON["PRIOS"], pl, "\n"); for (i = 1; i <= np; i++) if (pl[i] != "" && !(pl[i] in rank)) rank[pl[i]] = i
    take = ENVIRON["TAKE"]; bug = ENVIRON["BUG"]; epic = ENVIRON["EPIC"]; ex = ENVIRON["EXCEPT"]; wantbug = ENVIRON["WANTBUG"] + 0
    while ((getline l < ENVIRON["HELD"]) > 0) { i = index(l, "\t"); held[substr(l, 1, i - 1)] = substr(l, i + 1) }
    list = ENVIRON["LIST"] + 0
    skill = ENVIRON["SKILL"]; porc = ENVIRON["PORC"] + 0; all = ENVIRON["ALL"] + 0
  }
  $1 == "#" { next }
  $2 != "Issue" || index($5, epic) > 0 { next }
  {
    r++; kn[r] = $1; ks[r] = $3; kp[r] = $4; kt[r] = $6; kr[r] = rank_of($4)
    isbug = index($5, bug) > 0
    if ($3 == take && isbug == wantbug) {
      if (index(ex, "," $1 ",") > 0) { left++; next }
      if (list) { print $1; next }
      if ($1 in held) { nh++; hr[nh] = r; next }
      nc++; cand[nc] = r
    }
    if (!isbug && $3 == ENVIRON["AP"]) { na++; appr[na] = r }
    if (!isbug && $3 == ENVIRON["RD"]) { nr++; rdy[nr] = r }
  }
  END {
    if (list) exit 0
    order(nh, hr, 2)
    for (i = 1; i <= nh; i++) {
      x = hr[i]
      if (porc) print "held\t" kn[x] "\t" shown(ks[x]) "\t" prio_of(kp[x]) "\t" held[kn[x]]
      else print "Not started: " held[kn[x]] "." > "/dev/stderr"
    }
    if (nc == 0) {
      if (porc) { print "none\t" left + 0; exit 5 }
      if (nh > 0) {
        print "No " take " " ENVIRON["ONE"] " can start: " nh " waiting for other issues" (left > 0 ? ", " left " left out by --except" : "") "."
        exit 5
      }
      if (left > 0) { print "Nothing new is " take ": " left " left out by --except."; exit 5 }
      if (skill == "spec") {
        order(na, appr, 0)
        l = "Nothing is Ready."
        if (na > 0) {
          l = l " Approved: "
          for (i = 1; i <= na; i++) l = l (i > 1 ? ", " : "") "#" kn[appr[i]]
          l = l ". Run /next to implement."
        }
        print l
      } else if (skill == "next") {
        order(nr, rdy, 0)
        for (i = 1; i <= nr; i++) { x = rdy[i]; print "#" kn[x] " \"" kt[x] "\" (" prio_of(kp[x]) ")" }
        if (nr > 0) print "Nothing is Approved. Run /spec N to write a spec."
        else print "Nothing is Approved or Ready."
      } else print "No bug is Ready."
      exit 5
    }
    if (all) {
      order(nc, cand, 1)
      for (i = 1; i <= nc; i++) {
        x = cand[i]
        if (porc) print ENVIRON["ONE"] "\t" kn[x] "\t" shown(ks[x]) "\t" prio_of(kp[x]) "\t" kt[x]
        else print "#" kn[x] " \"" kt[x] "\": " shown(ks[x]) ", " prio_of(kp[x])
      }
      exit 0
    }
    best = 1000000
    for (i = 1; i <= nc; i++) if (kr[cand[i]] < best) best = kr[cand[i]]
    nt = 0
    for (i = 1; i <= nc; i++) if (kr[cand[i]] == best) { nt++; tied[nt] = cand[i] }
    reason = (nc == 1) ? "only " take " " ENVIRON["ONE"] : "highest priority of " nc " " take " " ENVIRON["MANY"]
    if (nt > 1 && !porc) print "Tie: " nt " issues at " take " and " prio_of(kp[tied[1]]) "."
    for (i = 1; i <= nt; i++) {
      x = tied[i]
      if (porc) print (nt > 1 ? "tie" : "pick") "\t" kn[x] "\t" shown(ks[x]) "\t" prio_of(kp[x]) "\t" kt[x]
      else print "Picking #" kn[x] " \"" kt[x] "\": " shown(ks[x]) ", " prio_of(kp[x]) ", " reason
    }
    if (nt > 1) exit 6
    print kn[tied[1]] > ENVIRON["NUMF"]
    exit 0
  }' "$rows"
}
cands=$(choose 1) || board_stop "the listing could not be read (awk failed)"
# the candidates are numbers, one per line
# shellcheck disable=SC2086
read_deps $cands
pc=0
choose 0 || pc=$?
case "$pc" in
  0)
    [ -z "$has_all" ] || exit 0
    run_gate "$(cat "$numf")" 0 ;;
  5|6) exit "$pc" ;;
  *) board_stop "the listing could not be read (awk ended with $pc)" ;;
esac
