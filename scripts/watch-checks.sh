#!/usr/bin/env bash
# scripts/watch-checks.sh - the watch of a pull request's checks, one call per watch call (nightmill, iteration 115,
# #542). The rules and the texts are in docs/specs/iteration-115-watch-checks.md (decisions 1 to 8 and 11).
#
#   watch-checks.sh --pr <pr> --issue <n> --skill <spec|next|fix> [--slot <s>] [--started <seconds> --minutes <w> [--no-check <k>]]
#   watch-checks.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project. In this order:
#   1. the step call of the gate's point 5: step.sh --issue <n> [--slot <s> --skill <skill> --role session --step
#      watch-checks], before any gh call of its own; a pause, a limit or a gate that cannot check stops it with step.sh's
#      line and exit code;
#   2. with --slot: slot.sh --keep-fresh --slot <s> in the background, stopped in the EXIT trap (the report time kept
#      fresh while it waits);
#   3. the base branch's configuration (scripts/lib/baseconfig.sh): at the first call (no --started) the bound <w> of
#      review.watchChecksMinutes (absent or null: 30; unusable: a note on standard error and 30), with --slot
#      worktrees.stalledAfterMinutes, and github.ghTimeoutSeconds;
#   4. at the first call gh pr view <pr> --json state --jq .state: MERGED gives one verdict call and the green line,
#      CLOSED exit 8;
#   5. the loop: gh pr checks <pr> --watch --fail-fast --interval 30 (bounded by the seconds left of the call's own
#      limit, the smallest of 480 s, the time left of <w> since <start> and, with --slot, the stall threshold in seconds
#      minus 120, that term at least 30), then gh pr checks <pr> --json name,bucket,link,workflow, decided by bucket
#      only: red (fail, cancel), green (every check pass or skipping), else pending; no check at all counts in <k>, and
#      10 in a row end the watch; 3 quick returns of the watch call in a row are a failed call;
#   6. on red the failing job's log, gh api --allow-escape-sequences repos/<owner>/<repo>/actions/jobs/<job>/logs, its
#      end bounded: the last 200 lines, control characters and escape sequences removed, a line at most 500 bytes, at
#      most 16000 bytes in all.
# Every gh call goes through scripts/lib/gh.sh (gh_call). It comments, labels, pushes and merges nothing.
# Every line goes to standard output, but the usage error, the note of an unusable bound and a failed report (standard
# error). Exit codes: 0 green (or merged at the first call), 5 red, 6 still running at the call's own limit (call again
# with the --started, --minutes and --no-check its line names), 7 out of time (or 10 verdicts in a row without a
# check), 8 closed at the first call, 9 rate limited, 10 a failed call, 1 and 4 the gate's pause, 3 the gate's limit,
# 2 the gate could not check, the configuration or a usage error.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; awk without GNU extensions and
# with LC_ALL=C; no sleep, no timeout, no jq; the clock is ledger_clock.
set -uo pipefail
usage_text="usage: watch-checks.sh --pr <pr> --issue <n> --skill <spec|next|fix> [--slot <s>] [--started <seconds> --minutes <w> [--no-check <k>]]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

pr=""; issue=""; skill=""; slot=""; started=""; minutes=""; nocheck=""
while [ $# -gt 0 ]; do
  case "$1" in
    --pr|--issue|--skill|--slot|--started|--minutes|--no-check)
      [ $# -ge 2 ] || usage
      case "$2" in --*) usage ;; esac
      v=$2
      case "$1" in
        --pr) [ -z "$pr" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; pr=$v ;;
        --issue) [ -z "$issue" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; issue=$v ;;
        --skill) [ -z "$skill" ] || usage; case "$v" in spec|next|fix) skill=$v ;; *) usage ;; esac ;;
        --slot) [ -z "$slot" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,9}$ ]] || usage; slot=$v ;;
        --started) [ -z "$started" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,11}$ ]] || usage; started=$v ;;
        --minutes) [ -z "$minutes" ] || usage; [[ "$v" =~ ^[1-9][0-9]{0,5}$ ]] || usage; minutes=$v ;;
        --no-check) [ -z "$nocheck" ] || usage; [[ "$v" =~ ^[0-9]$ ]] || usage; nocheck=$v ;;
      esac
      shift ;;
    *) usage ;;
  esac
  shift
done
{ [ -n "$pr" ] && [ -n "$issue" ] && [ -n "$skill" ]; } || usage
if [ -n "$started" ] || [ -n "$minutes" ]; then { [ -n "$started" ] && [ -n "$minutes" ]; } || usage; fi
if [ -n "$nocheck" ] && [ -z "$started" ]; then usage; fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"

tmpfiles=()
refresher=""
cleanup() {
  if [ -n "$refresher" ]; then
    kill -TERM "$refresher" 2>/dev/null || true
    wait "$refresher" 2>/dev/null || true
    refresher=""
  fi
  [ ${#tmpfiles[@]} -eq 0 ] || rm -f "${tmpfiles[@]}"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ledger_clock
call_start=$ledger_s
sk="/$skill"

lower() { printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]'; }
# first_line <file>: its first non-empty line, without carriage returns
first_line() { tr -d '\r' < "$1" 2>/dev/null | awk 'NF { print; exit }'; }
# newtmp <variable>: a new temporary file in that variable, removed on exit (called in this shell)
newtmp() {
  local f
  f=$(mktemp "${TMPDIR:-/tmp}/nightmill-watch.XXXXXX") || return 1
  tmpfiles+=("$f")
  eval "$1=\$f"
}

# --- the awk helpers (decision 6, rule 2): bytes by octal escapes, so every awk reads them alike ---
hi=""; fin=""
for ((i = 128; i <= 255; i++)); do hi="$hi$(printf '\\%03o' "$i")"; done
for ((i = 64; i <= 126; i++)); do fin="$fin$(printf '\\%03o' "$i")"; done
# clean(s, tabsp): s made data: a CSI sequence (ESC [ any of 0-9;? then one byte 0x40 to 0x7E) removed whole; a TAB one
# space with tabsp, else removed; every other byte 0x00 to 0x1F and 0x7F removed, and every C1 sequence 0xC2 0x80 to
# 0xC2 0x9F. unflat(s): a string value of a flat record of lib/json.awk decoded (\\, \n, \t, \r).
CLEAN_AWK='
  BEGIN { c0 = "\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177"
          c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237"
          hi = "'"$hi"'"; fin = "'"$fin"'"; csi = "0123456789;?" }
  function clean(s, tabsp,   out, n, i, j, c) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c == "\033" && i < n && substr(s, i + 1, 1) == "[") {
        j = i + 2
        while (j <= n && index(csi, substr(s, j, 1)) > 0) j++
        if (j <= n && index(fin, substr(s, j, 1)) > 0) { i = j; continue }
      }
      if (c == "\t") { if (tabsp) out = out " "; continue }
      if (index(c0, c) > 0) continue
      if (c == "\302" && i < n && index(c1, substr(s, i + 1, 1)) > 0) { i++; continue }
      out = out c
    }
    return out
  }
  function unflat(s,   out, n, i, c, d) {
    if (index(s, "\\") == 0) return s
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c == "\\" && i < n) {
        d = substr(s, i + 1, 1)
        if (d == "n") { out = out "\n"; i++; continue }
        if (d == "t") { out = out "\t"; i++; continue }
        if (d == "r") { out = out "\r"; i++; continue }
        if (d == "\\") { out = out "\\"; i++; continue }
      }
      out = out c
    }
    return out
  }'

# --- 1. the step call of the gate's point 5 (decision 4) ---
gate_cannot() {
  echo "Stopped: the gate could not check the pause and the limits: $1. Nothing more was started."
  exit 2
}
sout=""; serr=""
newtmp sout || gate_cannot "cannot make a temporary file"
newtmp serr || gate_cannot "cannot make a temporary file"
sargs=(--issue "$issue")
[ -z "$slot" ] || sargs+=(--slot "$slot" --skill "$skill" --role session --step watch-checks)
sc=0
bash "$here/step.sh" "${sargs[@]}" > "$sout" 2> "$serr" || sc=$?
sline=$(first_line "$sout")
case "$sc" in
  0)
    case "$sline" in
      *"; the report watch-checks to slot $slot failed: "*) echo "the report watch-checks to slot $slot failed: ${sline#*; the report watch-checks to slot "$slot" failed: }" >&2 ;;
    esac ;;
  1|2|3|4)
    if [ -n "$sline" ]; then echo "$sline"; exit "$sc"; fi
    gate_cannot "step.sh ended with $sc: $(o=$(first_line "$serr"); printf '%s' "${o:-no output}")" ;;
  *)
    o=$sline; [ -n "$o" ] || o=$(first_line "$serr"); [ -n "$o" ] || o="no output"
    gate_cannot "step.sh ended with $sc: $o" ;;
esac

# --- 2. the report time kept fresh while it waits (decision 8) ---
if [ -n "$slot" ]; then
  bash "$here/slot.sh" --keep-fresh --slot "$slot" < /dev/null > /dev/null 2>&1 &
  refresher=$!
fi

# --- 3. the configuration (decision 2) ---
cfg_stop=""
read_config() {
  local gitdir main err
  gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { cfg_stop="run watch-checks.sh from inside a git checkout of the project"; return 1; }
  main=$(dirname "$gitdir")
  base_config "$main" || { cfg_stop=$base_cfg_stop; return 1; }
  [ -z "$base_cfg_tmp" ] || tmpfiles+=("$base_cfg_tmp")
  [ -f "$base_cfg_file" ] || { cfg_stop="no $base_cfg_file (run /nightmill:init)"; return 1; }
  if ! err=$(json_load "$base_cfg_file" 2>&1); then cfg_stop=$err; return 1; fi
  json_load "$base_cfg_file"
  return 0
}
if ! read_config; then
  echo "Stopped: watch-checks.sh could not read the configuration: $cfg_stop. Nothing was watched."
  exit 2
fi
# key_rec <path>: the kind and the value of a key, tab-separated; empty when absent
key_rec() { printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '$1 == ENVIRON["JSON_P"] { r = $2 "\t" $3 } END { print r }'; }
first=0
if [ -z "$started" ]; then
  first=1
  started=$call_start
  rec=$(key_rec review.watchChecksMinutes)
  kind=${rec%%$'\t'*}; val=${rec#*$'\t'}
  if [ -z "$rec" ] || [ "$kind" = null ]; then
    minutes=30
  elif [ "$kind" = number ] && [[ "$val" =~ ^[1-9][0-9]{0,5}$ ]]; then
    minutes=$val
  else
    echo "review.watchChecksMinutes must be a whole number of at least 1; using 30" >&2
    minutes=30
  fi
fi
k=${nocheck:-0}
ght=$(json_get github.ghTimeoutSeconds)
gh_timeout_set "$ght" 30
vsecs=$GH_SECONDS
gh_timeout_set "$ght" 60 2>/dev/null
lsecs=$GH_SECONDS
export GH_SECONDS

# the call's own limit <c> (decision 2), from the call's start
left_at() { # left_at <now>: the seconds left of the bound
  local e=$(($1 - started))
  [ "$e" -ge 0 ] || e=0
  echo $((minutes * 60 - e))
}
c=480
left=$(left_at "$call_start")
[ "$left" -ge 0 ] || left=0
[ "$left" -ge "$c" ] || c=$left
if [ -n "$slot" ]; then
  rec=$(key_rec worktrees.stalledAfterMinutes)
  kind=${rec%%$'\t'*}; val=${rec#*$'\t'}
  st=30
  if [ "$kind" = number ] && [[ "$val" =~ ^[1-9][0-9]{0,5}$ ]]; then st=$val; fi
  term=$((st * 60 - 120))
  [ "$term" -ge 30 ] || term=30
  [ "$term" -ge "$c" ] || c=$term
fi
deadline=$((call_start + c))

# --- the lines (decision 7) ---
cannot_read() { # cannot_read <reason> <text to search for a rate limit>
  local l
  l=$(lower "$2")
  case "$l" in
    *"rate limit"*|*"http 429"*)
      echo "Checks of PR #$pr could not be read: rate limited: $1; $sk no longer watches them."
      exit 9 ;;
  esac
  echo "Checks of PR #$pr could not be read: $1; $sk no longer watches them."
  exit 10
}
green() { # green <n>
  local w=checks
  [ "$1" != 1 ] || w=check
  echo "Checks of PR #$pr are green ($1 $w); auto-merge is on."
  exit 0
}
out_of_time() { # out_of_time <pending names>
  echo "Checks of PR #$pr were still running after $minutes min (pending: $1); $sk no longer watches them."
  exit 7
}

ans=""; aerr=""
newtmp ans || cannot_read "cannot make a temporary file" ""
newtmp aerr || cannot_read "cannot make a temporary file" ""
# ghc <args>...: gh_call <args>, its answer in $ans without carriage returns, its standard error in $aerr; the exit code
ghc() {
  local rc=0
  gh_call "$@" > "$ans.raw" 2> "$aerr" || rc=$?
  tr -d '\r' < "$ans.raw" > "$ans" 2>/dev/null
  rm -f "$ans.raw"
  return "$rc"
}
# failed <sub> <rc>: the reason of a failed gh call: the timeout line of gh_call, else gh's first line or "exit <rc>"
failed() {
  local w
  w=$(first_line "$aerr")
  if [ "$2" = 124 ] && [ "${w#no answer from gh }" != "$w" ]; then printf '%s' "$w"; return 0; fi
  printf 'gh %s failed: %s' "$1" "${w:-exit $2}"
}
both() { cat "$ans" "$aerr" 2>/dev/null; }

# verdict: the verdict call, decided by bucket (decision 5). Sets v_kind (green, red, none, pending) and v_n (green),
# v_names (pending), v_name, v_wf, v_link (red); a failed call ends the call (exit 9 or 10).
flat=""
newtmp flat || cannot_read "cannot make a temporary file" ""
verdict() {
  local rc=0 res
  GH_SECONDS=$vsecs
  ghc pr checks "$pr" --json name,bucket,link,workflow || rc=$?
  res=""
  if JSON_MODE=flat JSON_FILE="$ans" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$flat" 2>/dev/null; then
    res=$(LC_ALL=C awk -F '\t' "$CLEAN_AWK"'
      NR == 1 { if ($1 != "" || $2 != "array") { bad = 1; exit } ; n = $3 + 0; next }
      match($1, /^\[[0-9]+\]\./) {
        i = substr($1, 2, RLENGTH - 3) + 0; key = substr($1, RLENGTH + 1)
        if ($2 != "string") next
        if (key == "name") nm[i] = $3
        else if (key == "bucket") bk[i] = $3
        else if (key == "link") lk[i] = $3
        else if (key == "workflow") wf[i] = $3
      }
      END {
        if (bad || NR == 0) { print "X"; exit }
        if (n == 0) { print "N"; exit }
        for (i = 0; i < n; i++) {
          b = bk[i]
          if (b == "fail" || b == "cancel") {
            print "R\t" clean(unflat(nm[i]), 0) "\t" clean(unflat(wf[i]), 0) "\t" clean(unflat(lk[i]), 0); exit
          }
        }
        p = ""
        for (i = 0; i < n; i++) {
          b = bk[i]
          if (b != "pass" && b != "skipping") p = p (p == "" ? "" : ", ") clean(unflat(nm[i]), 0)
          else done++
        }
        if (done == n) print "G\t" n
        else print "P\t" p
      }' "$flat")
  fi
  case "$res" in
    G$'\t'*) v_kind=green; v_n=${res#G$'\t'}; return 0 ;;
    N) v_kind=none; return 0 ;;
    P$'\t'*) v_kind=pending; v_names=${res#P$'\t'}; return 0 ;;
    R$'\t'*)
      v_kind=red; res=${res#R$'\t'}
      v_name=${res%%$'\t'*}; res=${res#*$'\t'}
      v_wf=${res%%$'\t'*}; v_link=${res#*$'\t'}
      return 0 ;;
  esac
  if grep -q 'no checks reported' "$ans" "$aerr" 2>/dev/null; then v_kind=none; return 0; fi
  if [ "$rc" = 0 ]; then cannot_read "the answer of gh pr checks is not a JSON list" "$(both)"; fi
  cannot_read "$(failed "pr checks" "$rc")" "$(both)"
}

# red: the first line and the bounded end of the job's log (decision 6); exit 5
red() {
  local re='^https://[^/]+/([^/]+)/([^/]+)/actions/runs/[0-9]+/job/([0-9]+)([?#].*)?$' o r j rc logf out head
  echo "Checks of PR #$pr: $v_name ($v_wf) is red, $v_link."
  if [[ "$v_link" =~ $re ]]; then
    o=${BASH_REMATCH[1]}; r=${BASH_REMATCH[2]}; j=${BASH_REMATCH[3]}
    logf=""; out=""
    if newtmp logf && newtmp out; then
      GH_SECONDS=$lsecs
      rc=0
      gh_call api --allow-escape-sequences "repos/$o/$r/actions/jobs/$j/logs" > "$logf" 2>/dev/null || rc=$?
      if [ "$rc" = 0 ] && [ -s "$logf" ]; then
        LC_ALL=C awk "$CLEAN_AWK"'
          { ring[NR % 200] = $0 }
          END {
            a = NR - 199; if (a < 1) a = 1
            m = 0
            for (x = a; x <= NR; x++) {
              s = ring[x % 200]
              if (substr(s, length(s), 1) == "\r") s = substr(s, 1, length(s) - 1)
              s = clean(s, 1)
              if (length(s) > 500) {
                s = substr(s, 1, 500)
                while (length(s) > 0 && index(hi, substr(s, length(s), 1)) > 0) s = substr(s, 1, length(s) - 1)
                s = s " [cut]"
              }
              m++; ln[m] = s; tot += length(s) + 1
            }
            f = 1
            while (f <= m && tot > 16000) { tot -= length(ln[f]) + 1; f++ }
            print (m - f + 1) " " tot + 0
            for (x = f; x <= m; x++) print ln[x]
          }' "$logf" > "$out" 2>/dev/null || rc=1
        head=$(head -n 1 "$out")
        if [ "$rc" = 0 ] && [ -n "$head" ]; then
          echo "Log: the last ${head% *} lines of job $j (${head#* } bytes):"
          tail -n +2 "$out"
          exit 5
        fi
      fi
    fi
  fi
  echo "Log: not available: $v_link"
  exit 5
}

# --- 4. the state, at the first call (decision 3) ---
if [ "$first" = 1 ]; then
  GH_SECONDS=$vsecs
  rc=0; ghc pr view "$pr" --json state --jq .state || rc=$?
  [ "$rc" = 0 ] || cannot_read "$(failed "pr view" "$rc")" "$(both)"
  state=$(head -n 1 "$ans")
  case "$state" in
    MERGED)
      verdict
      case "$v_kind" in
        green) green "$v_n" ;;
        none) green 0 ;;
        *) green "$(LC_ALL=C awk -F '\t' 'NR == 1 { print $3 + 0; exit }' "$flat")" ;;
      esac ;;
    CLOSED) echo "PR #$pr is closed; checks not watched."; exit 8 ;;
  esac
fi

# --- 5. the loop (decision 3) ---
quick=0
while :; do
  ledger_clock; t0=$ledger_s
  s=$((deadline - t0)); [ "$s" -gt 0 ] || s=1
  GH_SECONDS=$s
  rc=0; ghc pr checks "$pr" --watch --fail-fast --interval 30 || rc=$?
  : > "$ans"
  cp "$aerr" "$aerr.w" 2>/dev/null || : > "$aerr.w"
  tmpfiles+=("$aerr.w")
  wrc=$rc
  ledger_clock; t1=$ledger_s
  verdict
  case "$v_kind" in
    green) green "$v_n" ;;
    red) red ;;
    none)
      quick=0
      k=$((k + 1))
      [ "$k" -lt 10 ] || out_of_time "no check reported"
      names="no check reported" ;;
    pending)
      k=0
      names=$v_names
      if [ $((t1 - t0)) -le 5 ]; then
        quick=$((quick + 1))
        if [ "$quick" -ge 3 ]; then
          w=$(first_line "$aerr.w")
          cannot_read "gh pr checks --watch returned at once 3 times: ${w:-exit $wrc}" "$(cat "$aerr.w")"
        fi
      else
        quick=0
      fi ;;
  esac
  ledger_clock; now=$ledger_s
  left=$(left_at "$now")
  if [ "$left" -le 0 ]; then out_of_time "$names"; fi
  [ "$now" -lt "$deadline" ] || break
done
e=$((now - started)); [ "$e" -ge 0 ] || e=0
echo "Checks of PR #$pr are still running after $((e / 60)) of $minutes min (pending: $names); call again with --started $started --minutes $minutes --no-check $k."
exit 6
