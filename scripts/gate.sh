#!/usr/bin/env bash
# scripts/gate.sh - may the next step start? The pause flag and the limits of a run (nightmill, iteration 53, #165).
# The rules and the texts are in docs/specs/iteration-53-run-limits.md (decision 3).
#
#   gate.sh [--issue <n> | --started <seconds>] [--slot <s>] [--role <role> [--turns <t>] [--model <model> [--tokens <n>] [--ms <d>]]]
#   gate.sh --issue <n> --stopped <word> [--slot <s>]   # the reason on standard input
#   gate.sh --issue <n> --finished
#   gate.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project. It reads the base branch's .claude/nightmill.json
# (scripts/lib/baseconfig.sh; limits, github.owner, github.repo, worktrees.root), the record
# <worktrees.root>/.slots/ledger.tsv, the clock (lib/ledger.sh; NIGHTMILL_CLOCK_FILE moves it in the tests), the
# environment variables NIGHTMILL_RUN_STARTED (seconds since 1970: the start of the driver's step) and
# NIGHTMILL_ISSUES_LEFT (the issues the driver run may still start), and with --issue one gh api graphql query (the
# issue's epic and its labels; through scripts/lib/gh.sh: a query that has not answered within github.ghTimeoutSeconds,
# default 60, is stopped and the epic cannot be read: 'no answer from gh api graphql within <N> s
# (github.ghTimeoutSeconds)', exit 2; iteration 90; a query refused with a rate limit adds one gh api rate_limit and
# the reason 'GitHub rate limit exceeded (<kind>); it resets at <time>, in <m> min', exit 2; iteration 130). With
# --issue it keeps that answer (the epic's number or none, and whether it has the label paused) for at most
# limits.epicCacheSeconds seconds (default 300, 0 to 3600, 0 off) in <worktrees.root>/.slots/cache/epic-of-<n>.tsv
# (<asked> TAB <epic> TAB <0|1>) and asks GitHub again after that; without the folder .slots it asks every time
# (iteration 130 decisions 7 and 8; that file is the one other thing it writes). It fetches nothing and changes nothing on GitHub; it writes nothing but, with --role and --model, the one launch
# line of iteration 107 (docs/specs/iteration-107-token-records.md decisions 4 and 5): launch, the stamp, the driver
# step's start (NIGHTMILL_RUN_STARTED) or empty, the slot, the role, the model, the turns, --tokens, --ms, the issue and
# an empty cost, appended to the record right after the config is loaded, through scripts/event.sh (iteration 157, which
# writes its event to events.tsv beside it; the stop and the end of a granted run go the same way, lib/grant.sh). --model, --tokens and --ms are read in any
# position; a bad or missing value is recorded empty with a note on standard error, never an exit; --role needs --turns
# or --model (without --turns the turns are not compared); no folder <root>/.slots or a record that cannot be written
# is a note only.
# The checks, in this order; the first that holds prints its line and exits:
#   the config and its limits values (exit 2), limits.paused (exit 1), with --issue the label paused on the epic
#   (exit 4), the cost of the issue over the run lines of the ledger, its working minutes in this run (decision 2 of
#   docs/specs/iteration-84-working-time-limit.md) (exit 3), with --role
#   the turns of the role (exit 3); else the lines "gate: issues per run: <k>", with --issue
#   "gate: spent on #<n>: $<x> of $<l>", and "gate: go".
# Exit code 0 go, 1 the project is paused, 2 cannot check (also a usage error), 3 a limit is breached, 4 the issue's
# epic is paused.
# --started <seconds> (iteration 100, #387, decision 15 of docs/specs/iteration-100-retrospective.md): the start of a
# run that works on no issue (/nightmill:retro), seconds since 1970; after the pause checks the gate exits 3 when the
# whole minutes since it are at least limits.minutesPerIssue. It cannot go with --issue.
# The stop record and the grant (iteration 148, #528, docs/specs/iteration-148-one-more-run-grant.md; lib/grant.sh):
# --stopped <cost|minutes|turns|decision|fix-rounds|check-rounds|undone-round|story|other> (the three words of used-up
# rounds: iteration 150, #712) makes none of the checks: when the file of companion.database
# exists it appends one stop line with the reason from standard input to the record (the folder .slots is made when it is
# missing), else it writes and prints nothing. --finished makes none of them either: when a grant of the issue is in use it
# appends one grant-end line. Both exit 0, also when the record cannot be written, which is a note on standard error.
# With --issue an open grant (one more run, granted by the maintainer) counts no cost and no minutes; one in use counts the
# cost and the minutes from its grant-use line. The pause checks and the limits themselves stay. On a go the line
# "gate: grant: #<n> has one more run, granted by <who> at <time>" comes before "gate: spent on".
set -uo pipefail
usage_text="usage: gate.sh [--issue <n> | --started <seconds>] [--slot <s>] [--role <role> [--turns <t>] [--model <model> [--tokens <n>] [--ms <d>]]] | --issue <n> --stopped <cost|minutes|turns|decision|fix-rounds|check-rounds|undone-round|story|other> [--slot <s>] | --issue <n> --finished"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

issue=""; slot=""; role=""; turns=""; started=""; stopped=""; finished=""
# the recording flags (iteration 107 decision 5): read in any position, never a usage error; rec_notes are printed later
rec_model=""; rec_tokens=""; rec_ms=""; seen_model=""; seen_tokens=""; seen_ms=""; rec_notes=()
model_re='^[A-Za-z0-9][]A-Za-z0-9._:/@[-]{0,99}$'
whole_re='^[0-9]{1,15}$'
while [ $# -gt 0 ]; do
  case "$1" in
    --model|--tokens|--ms)
      f=$1; v=""; hasv=""
      if [ $# -ge 2 ] && [ "${2#--}" = "$2" ]; then v=$2; hasv=1; fi
      seen=""
      case "$f" in --model) seen=$seen_model; seen_model=1 ;; --tokens) seen=$seen_tokens; seen_tokens=1 ;; --ms) seen=$seen_ms; seen_ms=1 ;; esac
      if [ -n "$seen" ]; then
        rec_notes+=("twice$f")
      elif [ -z "$hasv" ]; then
        rec_notes+=("novalue$f")
      else
        case "$f" in
          --model) if [[ "$v" =~ $model_re ]]; then rec_model=$v; else rec_notes+=("bad$f"$'\t'"$v"); fi ;;
          --tokens) if [[ "$v" =~ $whole_re ]]; then rec_tokens=$v; else rec_notes+=("bad$f"$'\t'"$v"); fi ;;
          --ms) if [[ "$v" =~ $whole_re ]]; then rec_ms=$v; else rec_notes+=("bad$f"$'\t'"$v"); fi ;;
        esac
      fi
      [ -z "$hasv" ] || shift ;;
    --issue|--slot|--turns|--started)
      [ $# -ge 2 ] || usage
      [[ "$2" =~ ^[1-9][0-9]{0,9}$ ]] || usage
      case "$1" in
        --issue) [ -z "$issue" ] || usage; issue=$2 ;;
        --slot) [ -z "$slot" ] || usage; slot=$2 ;;
        --turns) [ -z "$turns" ] || usage; turns=$2 ;;
        --started) [ -z "$started" ] || usage; started=$2 ;;
      esac
      shift ;;
    --stopped)
      { [ $# -ge 2 ] && [ -z "$stopped" ]; } || usage
      case "$2" in cost|minutes|turns|decision|fix-rounds|check-rounds|undone-round|story|other) stopped=$2 ;; *) usage ;; esac
      shift ;;
    --finished) [ -z "$finished" ] || usage; finished=1 ;;
    --role)
      [ $# -ge 2 ] || usage
      [[ "$2" =~ ^[A-Za-z][A-Za-z0-9]{0,39}$ ]] || usage
      [ -z "$role" ] || usage
      role=$2
      shift ;;
    *) usage ;;
  esac
  shift
done
if [ -n "$role" ] && [ -z "$turns" ] && [ -z "$seen_model" ]; then usage; fi
if [ -z "$role" ] && [ -n "$turns" ]; then usage; fi
if [ -n "$issue" ] && [ -n "$started" ]; then usage; fi
if [ -n "$stopped$finished" ]; then
  { [ -n "$issue" ] && [ -z "$role$seen_model$seen_tokens$seen_ms" ]; } || usage
  if [ -n "$finished" ] && [ -n "$stopped$slot" ]; then usage; fi
fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"
# shellcheck source=scripts/lib/grant.sh
. "$here/lib/grant.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"

tmpfiles=()
cleanup() { [ ${#tmpfiles[@]} -eq 0 ] || rm -f "${tmpfiles[@]}"; }
trap cleanup EXIT
cannot() { echo "gate: cannot check: $*" >&2; exit 2; }

# --- 1. the config ---
gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || cannot "run gate.sh from inside a git checkout of the project"
main=$(dirname "$gitdir")
base_config "$main" || cannot "$base_cfg_stop"
[ -z "$base_cfg_tmp" ] || tmpfiles+=("$base_cfg_tmp")
[ -z "$base_cfg_note" ] || echo "$base_cfg_note" >&2
[ -f "$base_cfg_file" ] || cannot "no $base_cfg_file (run /nightmill:init)"
if ! err=$(json_load "$base_cfg_file" 2>&1); then cannot "$err"; fi
json_load "$base_cfg_file"
gh_timeout_set "$(json_get github.ghTimeoutSeconds)"
roles="session specWriter specReviewer tester implementer codeReviewer fixer worker retrospective"
root_rel=$(json_get worktrees.root); root_rel=${root_rel:-"../$(basename "$main")-wt"}
if [ -d "$main/$root_rel" ]; then root=$(cd "$main/$root_rel" && pwd); else root="$main/$root_rel"; fi

# --- 1a. the stop record and the end of a granted run (iteration 148 decision 2): no check is made ---
record="$root/.slots/ledger.tsv"
if [ -n "$stopped" ]; then
  [ -f "$main/$(json_text companion.database .git/nightmill/state.db)" ] || exit 0
  text=""; [ -t 0 ] || text=$(grant_text)
  step=""; rs=${NIGHTMILL_RUN_STARTED:-}
  if [[ "$rs" =~ ^[0-9]{1,12}$ ]]; then step=$(ledger_stamp $((10#$rs))); fi
  mkdir -p "$root/.slots" 2>/dev/null || true
  grant_append "$record" stop "$step" "$slot" "$stopped" "$text" "$issue" || echo "gate: the stop was not recorded ($GRANT_WHY)" >&2
  exit 0
fi
if [ -n "$finished" ]; then
  grant_read "$record" "$issue"
  if [ "$GRANT_STATE" = in-use ]; then
    grant_append "$record" grant-end "" "$GRANT_AT" "" "" "$issue" || echo "gate: the end of the granted run was not recorded ($GRANT_WHY)" >&2
  fi
  exit 0
fi

# --- 1b. the launch line (iteration 107 decision 5): written before the values are checked, so a pause, a breach or
# a bad limits value still records the launch; never an exit, never a line on standard output ---
if [ ${#rec_notes[@]} -gt 0 ]; then
  for rn in "${rec_notes[@]}"; do
    case "$rn" in
      twice*) echo "gate: ${rn#twice} is given twice; its first value is recorded" >&2 ;;
      novalue*) echo "gate: ${rn#novalue} has no value" >&2 ;;
      bad*)
        rf=${rn#bad}; rv=${rf#*$'\t'}; rf=${rf%%$'\t'*}
        what="a whole number"; [ "$rf" != --model ] || what="a model name"
        echo "gate: the launch's $rf is not recorded: $(json_quote "$rv") is not $what" >&2 ;;
    esac
  done
fi
if [ -n "$seen_model$seen_tokens$seen_ms" ]; then
  if [ -z "$role" ] || [ -z "$seen_model" ]; then
    echo "gate: the launch is recorded only with --role and --model" >&2
  elif case " $roles " in *" $role "*) true ;; *) false ;; esac; then
    if [ ! -d "$root/.slots" ]; then
      echo "gate: the launch was not recorded (no folder $root/.slots)" >&2
    else
      ledger_clock
      rs=${NIGHTMILL_RUN_STARTED:-}; rec_step=""
      if [[ "$rs" =~ ^[0-9]{1,12}$ ]]; then rec_step=$(ledger_stamp $((10#$rs))); fi
      event_append launch --slots "$root/.slots" --stamp "$(ledger_stamp "$ledger_s")" "stepStart=$rec_step" "slot=$slot" \
        "role=$role" "model=$rec_model" "turns=$turns" "tokens=$rec_tokens" "ms=$rec_ms" "issue=$issue" ||
        echo "gate: the launch was not recorded ($EVENT_WHY)" >&2
    fi
  fi
fi

# raw_of <path>: the kind and the value of a node, tab separated ("" when absent)
raw_of() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '$1 == ENVIRON["JSON_P"] { r = $2 "\t" $3 } END { print r }'
}
# shown <kind> <value>: the value as JSON, for the line of a bad value
shown() {
  case "$1" in
    string) json_quote "$(printf '%b' "$2")" ;;
    null) printf 'null' ;;
    object) printf '{...}' ;;
    array) printf '[...]' ;;
    *) printf '%s' "$2" ;;
  esac
}
# whole <key> <lo> <hi> <default>: limits.<key> as a whole number in range, or the stop of decision 2
whole() {
  local r kind val
  r=$(raw_of "limits.$1")
  if [ -z "$r" ]; then printf '%s' "$4"; return 0; fi
  kind=${r%%$'\t'*}; val=${r#*$'\t'}
  if [ "$kind" = number ] && [[ "$val" =~ ^[0-9]{1,9}$ ]]; then
    val=$((10#$val))
    if [ "$val" -ge "$2" ] && [ "$val" -le "$3" ]; then printf '%s' "$val"; return 0; fi
  fi
  echo "gate: cannot check: limits.$1 must be a whole number from $2 to $3, got $(shown "$kind" "$val")" >&2
  return 1
}

r=$(raw_of limits.paused)
paused=false
if [ -n "$r" ]; then
  kind=${r%%$'\t'*}; val=${r#*$'\t'}
  [ "$kind" = boolean ] || cannot "limits.paused must be true or false, got $(shown "$kind" "$val")"
  paused=$val
fi
minutes=$(whole minutesPerIssue 1 10080 180) || exit 2
role_limit=""
for rl in $roles; do
  case $rl in
    session) d=200 ;; specWriter) d=150 ;; specReviewer) d=80 ;; tester) d=150 ;;
    implementer) d=300 ;; codeReviewer) d=80 ;; fixer) d=200 ;; retrospective) d=300 ;; *) d=40 ;;
  esac
  v=$(whole "turnsPerRole.$rl" 1 10000 "$d") || exit 2
  [ "$rl" != "$role" ] || role_limit=$v
done
per_run=$(whole issuesPerRun 1 100 10) || exit 2
cost=25
r=$(raw_of limits.costPerIssueUsd)
if [ -n "$r" ]; then
  kind=${r%%$'\t'*}; val=${r#*$'\t'}
  if [ "$kind" = number ] && LC_ALL=C awk -v x="$val" 'BEGIN { exit !(x + 0 >= 0.01 && x + 0 <= 10000) }'; then cost=$val
  else cannot "limits.costPerIssueUsd must be a number from 0.01 to 10000, got $(shown "$kind" "$val")"; fi
fi
# the window of the epic cache (iteration 130, #446, decision 7)
cache_s=$(whole epicCacheSeconds 0 3600 300) || exit 2
money() { LC_ALL=C awk -v x="$1" 'BEGIN { printf "%.2f", x }'; }

# --- 3. the project pause ---
if [ "$paused" = true ]; then echo "gate: paused: limits.paused is true on $base_cfg_from"; exit 1; fi

owner=$(json_get github.owner); repo=$(json_get github.repo)
[ -f "$record" ] && [ -r "$record" ] || record=""

if [ -n "$issue" ]; then
  # --- 4. the epic pause ---
  { [ -n "$owner" ] && [ -n "$repo" ]; } || cannot "the epic of #$issue could not be read: github.owner and github.repo are needed in $base_cfg_from"
  # the epic cache (iteration 130, #446, decisions 7 and 8): one answer per issue, at most cache_s seconds old, in
  # <root>/.slots/cache/epic-of-<n>.tsv (<asked> TAB <epic or empty> TAB <0|1>); only with a window above 0 and the
  # folder <root>/.slots; a missing, unreadable, malformed, future or old file is asked again
  cache_f=""; cached=""
  if [ "$cache_s" -gt 0 ] && [ -d "$root/.slots" ]; then
    cache_f="$root/.slots/cache/epic-of-$issue.tsv"
    ledger_clock
    if [ -f "$cache_f" ] && [ -r "$cache_f" ]; then
      cached=$(LC_ALL=C awk -v now="$ledger_s" -v w="$cache_s" '
        NR > 1 { bad = 1; exit }
        { line = $0 }
        END {
          if (bad || NR != 1) exit
          if (line !~ /^[0-9][0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?\t([1-9][0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?)?\t[01]$/) exit
          split(line, f, "\t"); age = now - f[1]
          if (age >= 0 && age < w + 0) print "hit\t" f[2] "\t" f[3]
        }' "$cache_f" 2>/dev/null) || cached=""
    fi
  fi
  if [ -n "$cached" ]; then
    # a kept answer gives what the query would give, with no call
    cached=${cached#hit$'\t'}; epic=${cached%%$'\t'*}; c_paused=${cached#*$'\t'}
  else
    out=$(mktemp "${TMPDIR:-/tmp}/nightmill-gate.XXXXXX") || cannot "cannot make a temporary file"
    tmpfiles+=("$out")
    q="query { repository(owner: \"$owner\", name: \"$repo\") { issue(number: $issue) { parent { number labels(first: 100) { nodes { name } } } } } }"
    if ! gh_call api graphql -f query="$q" > "$out" 2> "$out.err"; then
      tmpfiles+=("$out.err")
      why=$(tr '\r\n' '  ' < "$out.err" | sed -e 's/  */ /g' -e 's/^ //' -e 's/ $//')
      # a rate limit (iteration 130, #446): the reset time from one gh api rate_limit, instead of gh's raw error
      if gh_rate_limited "$out.err"; then ledger_clock; gh_rate_line "$ledger_s"; why=$GH_RATE_TEXT; fi
      cannot "the epic of #$issue could not be read: ${why:-gh api graphql failed}"
    fi
    tmpfiles+=("$out.err")
    if ! flat=$(JSON_MODE=flat JSON_FILE="$out" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" 2>/dev/null); then
      cannot "the epic of #$issue could not be read: gh api graphql gave no valid JSON"
    fi
    # the epic's number (or empty) and 1 when it has the label paused
    answer=$(printf '%s\n' "$flat" | LC_ALL=C awk -F '\t' '
      $1 == "data.repository.issue.parent.number" { n = $3 }
      $1 ~ /^data\.repository\.issue\.parent\.labels\.nodes\[[0-9]+\]\.name$/ && $3 == "paused" { p = 1 }
      END { printf "%s\t%d", n, (n != "" && p) ? 1 : 0 }')
    c_paused=${answer#*$'\t'}; epic=${answer%%$'\t'*}
    [[ "$epic" =~ ^[1-9][0-9]{0,9}$ ]] || { epic=""; c_paused=0; }
    # keep the answer, stamped when it came; a failure of any step is silent and changes nothing else
    if [ -n "$cache_f" ]; then
      ledger_clock; ct=""
      if mkdir -p "$root/.slots/cache" 2>/dev/null && ct=$(mktemp "$cache_f.XXXXXX" 2>/dev/null); then
        if printf '%s\t%s\t%s\n' "$ledger_s" "$epic" "$c_paused" > "$ct" 2>/dev/null && mv -f "$ct" "$cache_f" 2>/dev/null; then ct=""; fi
      fi
      [ -z "$ct" ] || rm -f "$ct" 2>/dev/null
    fi
  fi
  if [ "$c_paused" = 1 ] && [ -n "$epic" ]; then echo "gate: paused: epic #$epic has the label paused"; exit 4; fi

  # --- 5. the cost per issue; with a grant that is open or in use it is 0: a run line would have ended the use ---
  grant_read "$record" "$issue"
  spent=0
  if [ -n "$record" ] && [ "$GRANT_STATE" != open ] && [ "$GRANT_STATE" != in-use ]; then
    spent=$(LC_ALL=C awk -F '\t' -v n="$issue" '
      $1 == "run" && $6 != "" {
        c = split($6, l, ",")
        for (i = 1; i <= c; i++) if (l[i] == n) { s += ($10 + 0) / c; break }
      }
      END { printf "%.6f", s + 0 }' "$record")
  fi
  if LC_ALL=C awk -v s="$spent" -v l="$cost" 'BEGIN { exit !(s + 0 >= l - 0.0000001) }'; then
    echo "gate: limit: #$issue has spent \$$(money "$spent") in headless runs; the limit is \$$(money "$cost") (limits.costPerIssueUsd)"
    exit 3
  fi

  # --- 6. the minutes per issue: not checked while a grant is open, from the grant-use line at the earliest while one is
  # in use ---
  start=""
  if [ -n "$slot" ] && [ -n "$record" ]; then
    claim=$(LC_ALL=C awk -F '\t' -v s="$slot" '$1 == "take" && $3 == s && $9 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/ { c = $9 } END { print c }' "$record")
    [ -z "$claim" ] || start=$(ledger_epoch "$claim")
  fi
  rs=${NIGHTMILL_RUN_STARTED:-}
  if [[ "$rs" =~ ^[0-9]{1,12}$ ]]; then
    rs=$((10#$rs))
    if [ -z "$start" ] || [ "$rs" -gt "$start" ]; then start=$rs; fi
  fi
  if [ -n "$start" ] && [ "$GRANT_STATE" = in-use ]; then
    used=$(ledger_epoch "$GRANT_USED_AT")
    [ "$used" -le "$start" ] || start=$used
  fi
  if [ "$GRANT_STATE" = open ]; then
    :
  elif [ -z "$start" ]; then
    echo "gate: minutes per issue not measured (no slot and no driver run)" >&2
  else
    ledger_clock
    # ledger_s is set by ledger_clock (lib/ledger.sh)
    # shellcheck disable=SC2154
    # the idle periods of the slot (iteration 84 decision 2): from a step stopped, handed-over or done to the slot's
    # next line (or to now), each clipped to [start, now]
    idle=0
    if [ -n "$slot" ] && [ -n "$record" ]; then
      idle=$(LC_ALL=C awk -F '\t' -v s="$slot" -v S="$start" -v now="$ledger_s" '
        # epoch: a copy of the one in lib/stages.awk
        function isstamp(x) { return x ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ }
        function epoch(x,    y, m, d, era, yoe, doy, doe) {
          y = substr(x, 1, 4) + 0; m = substr(x, 6, 2) + 0; d = substr(x, 9, 2) + 0
          if (m <= 2) y = y - 1
          era = int((y >= 0 ? y : y - 399) / 400)
          yoe = y - era * 400
          doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
          doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
          return (era * 146097 + doe - 719468) * 86400 + substr(x, 12, 2) * 3600 + substr(x, 15, 2) * 60 + substr(x, 18, 2)
        }
        function close_at(e,    b, l) {
          if (!open) return
          b = (begin > S) ? begin : S; if (e > now) e = now
          l = e - b; if (l > 0) idle += l
          open = 0
        }
        ($1 == "take" || $1 == "step" || $1 == "free") && $3 == s && isstamp($2) {
          if ($1 == "take") close_at(isstamp($9) ? epoch($9) : epoch($2))
          else close_at(epoch($2))
          if ($1 == "step" && ($5 == "stopped" || $5 == "handed-over" || $5 == "done")) { open = 1; begin = epoch($2) }
        }
        END { close_at(now + 0); printf "%d", idle + 0 }' "$record")
      [[ "$idle" =~ ^[0-9]+$ ]] || idle=0
    fi
    el=$(( (ledger_s - start - idle) / 60 )); [ "$el" -ge 0 ] || el=0
    if [ "$el" -ge "$minutes" ]; then
      echo "gate: limit: #$issue has been worked on for $el minutes in this run; the limit is $minutes (limits.minutesPerIssue)"
      exit 3
    fi
  fi
fi

# --- 6b. the minutes of a run on no issue (--started, iteration 100 decision 15) ---
if [ -n "$started" ]; then
  ledger_clock
  # shellcheck disable=SC2154
  el=$(( (ledger_s - started) / 60 )); [ "$el" -ge 0 ] || el=0
  if [ "$el" -ge "$minutes" ]; then
    echo "gate: limit: the run has been working for $el minutes; the limit is $minutes (limits.minutesPerIssue)"
    exit 3
  fi
fi

# --- 7. the turns per role ---
if [ -n "$role" ]; then
  [ -n "$role_limit" ] || cannot "unknown role $role"
  if [ -n "$turns" ] && [ "$turns" -gt "$role_limit" ]; then
    echo "gate: limit: the $role role took $turns turns; the limit is $role_limit (limits.turnsPerRole.$role)"
    exit 3
  fi
fi

# --- 8. go ---
k=$per_run
left=${NIGHTMILL_ISSUES_LEFT:-}
if [[ "$left" =~ ^[0-9]{1,9}$ ]] && [ "$((10#$left))" -lt "$per_run" ]; then k=$((10#$left)); fi
echo "gate: issues per run: $k"
if [ -n "$issue" ] && { [ "$GRANT_STATE" = open ] || [ "$GRANT_STATE" = in-use ]; }; then
  echo "gate: grant: #$issue has one more run, granted by $GRANT_WHO at $GRANT_AT"
fi
[ -z "$issue" ] || echo "gate: spent on #$issue: \$$(money "$spent") of \$$(money "$cost")"
echo "gate: go"
exit 0
