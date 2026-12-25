#!/usr/bin/env bash
# scripts/lib/gh.sh - the time limit of a script's gh calls (iteration 90, #324). Source it:
#   . "$(dirname "$0")/lib/gh.sh"
#
#   gh_timeout_set VALUE [CAP]   sets GH_SECONDS: VALUE when it is 1 to 600 in digits without a leading zero; 60 when
#                                VALUE is empty (the key github.ghTimeoutSeconds is absent), silently; 60 with one note
#                                on standard error for any other value. With CAP, the smaller of the two.
#   gh_call ARGS...              runs gh ARGS (no prompt, standard input /dev/null). A call that has not answered
#                                within GH_SECONDS is ended (TERM, then KILL 2 s later); gh_call then writes
#                                'no answer from gh <arg1> <arg2> within <N> s (github.ghTimeoutSeconds)' on standard
#                                error and returns 124. Otherwise it returns gh's own exit code and writes nothing.
#   gh_rate_limited FILE         exit 0 when FILE (the standard error of a failed call) holds, ignoring case,
#                                'rate limit' and 'exceeded', or 'HTTP 429': GitHub's texts of a primary and of a
#                                secondary limit (iteration 130, #446, decision 1). No call, no output. A timeout's
#                                'no answer from ...' never matches.
#   gh_rate_line NOW             NOW: seconds since 1970. Makes exactly one gh_call api rate_limit and sets
#                                GH_RATE_RESET (seconds since 1970) and GH_RATE_TEXT, 'GitHub rate limit exceeded
#                                (<kind>); it resets at <YYYY-MM-DDTHH:MM:SSZ>, in <m> min'; writes nothing. The kind is
#                                the GraphQL limit (resources.graphql.remaining 0, its reset), else the REST limit
#                                (resources.core.remaining 0, its reset), else a secondary limit (now + 60 s); a failed
#                                call or unusable numbers give now + 60 s, and so does a reset not later than NOW
#                                (decision 2). Needs lib/ledger.sh (ledger_stamp) sourced first; json.awk is found
#                                beside this file. Never repeats a call.
#
# Pure bash: a background watchdog (sleep and kill), no timeout command, the same on Linux, macOS and Git Bash. The
# marker of a timeout is the watchdog's exit code (1); no file is written. The watchdog sleeps in steps of 1 s (and
# stops as soon as gh is gone), so a kill that is lost (Git Bash, bash before 5.1) leaves a sleep of at most 1 s,
# not one of GH_SECONDS (#473); SECONDS keeps slow steps from stretching the limit. The body runs in one subshell, so
# the watchdog is forked from a shell without the caller's traps: a TERM that reaches a fresh child before it has reset
# them would run the caller's EXIT trap there (status.sh's rm -rf of its temporary folder, #531).

gh_timeout_set() {
  local v=${1:-} cap=${2:-}
  if [ -z "$v" ]; then
    GH_SECONDS=60
  elif [[ "$v" =~ ^[1-9][0-9]*$ ]] && [ "${#v}" -le 3 ] && [ "$v" -le 600 ]; then
    GH_SECONDS=$v
  else
    GH_SECONDS=60
    printf '%s: github.ghTimeoutSeconds must be a whole number from 1 to 600; 60 is used\n' "${0##*/}" >&2
  fi
  if [ -n "$cap" ] && [ "$cap" -lt "$GH_SECONDS" ]; then GH_SECONDS=$cap; fi
  return 0
}

gh_call() {
  local gp wp rc wrc
  (
    GH_PROMPT_DISABLED=1 gh "$@" < /dev/null &
    gp=$!
    (
      fired=0; s=; stop=0; n=0; t0=$SECONDS; trap '' INT
      trap 'stop=1; [ -z "$s" ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }' TERM
      while [ "$stop" = 0 ] && [ "$n" -lt "${GH_SECONDS:-60}" ] && [ $((SECONDS - t0)) -le "${GH_SECONDS:-60}" ] &&
        kill -0 "$gp" 2>/dev/null; do
        sleep 1 & s=$!; [ "$stop" = 0 ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }; wait "$s" || true
        s=
        n=$((n + 1))
      done
      { [ "$stop" = 0 ] && kill -0 "$gp" 2>/dev/null; } || exit "$fired"
      fired=1
      kill -TERM "$gp" 2>/dev/null || true
      sleep 2 & s=$!; [ "$stop" = 0 ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }; wait "$s" || true
      s=
      kill -KILL "$gp" 2>/dev/null || true
      exit "$fired"
    ) > /dev/null 2>&1 &
    wp=$!
    rc=0; wait "$gp" 2>/dev/null || rc=$?
    kill -TERM "$wp" 2>/dev/null || true
    wrc=0; wait "$wp" 2>/dev/null || wrc=$?
    if [ "$wrc" = 1 ] && { [ "$rc" = 143 ] || [ "$rc" = 137 ]; }; then
      printf 'no answer from gh %s within %s s (github.ghTimeoutSeconds)\n' "${1:-} ${2:-}" "${GH_SECONDS:-60}" >&2
      exit 124
    fi
    exit "$rc"
  )
}

GH_LIB_DIR=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)

gh_rate_limited() {
  [ -f "${1:-}" ] || return 1
  if grep -qi 'HTTP 429' "$1" 2>/dev/null; then return 0; fi
  LC_ALL=C awk '{ l = tolower($0) } index(l, "rate limit") && index(l, "exceeded") { f = 1 } END { exit f ? 0 : 1 }' "$1" 2>/dev/null
}

_gh_whole() { [[ "${1:-}" =~ ^[0-9]{1,12}$ ]]; }

gh_rate_line() {
  local now=$1 f vals="" gr="" gt="" cr="" ct="" kind reset m
  f=$(mktemp "${TMPDIR:-/tmp}/nightmill-rate.XXXXXX" 2>/dev/null) || f=""
  if [ -n "$f" ] && gh_call api rate_limit > "$f" 2> /dev/null; then
    vals=$(JSON_MODE=flat JSON_FILE="$f" LC_ALL=C awk -f "$GH_LIB_DIR/json.awk" 2>/dev/null | LC_ALL=C awk -F '\t' '
      $1 == "resources.graphql.remaining" { gr = $3 } $1 == "resources.graphql.reset" { gt = $3 }
      $1 == "resources.core.remaining" { cr = $3 } $1 == "resources.core.reset" { ct = $3 }
      END { printf "%s %s %s %s", (gr == "" ? "-" : gr), (gt == "" ? "-" : gt), (cr == "" ? "-" : cr), (ct == "" ? "-" : ct) }') || vals=""
  fi
  [ -z "$f" ] || rm -f "$f"
  read -r gr gt cr ct <<< "$vals" || true
  kind="the reset time could not be read; 60 s assumed"; reset=""
  if _gh_whole "$gr" && _gh_whole "$cr"; then
    if [ "$((10#$gr))" = 0 ]; then
      if _gh_whole "$gt"; then kind="the GraphQL limit"; reset=$((10#$gt)); fi
    elif [ "$((10#$cr))" = 0 ]; then
      if _gh_whole "$ct"; then kind="the REST limit"; reset=$((10#$ct)); fi
    else
      kind="a secondary limit; GitHub names no time, 60 s assumed"
    fi
  fi
  if [ -z "$reset" ] || [ "$reset" -le "$now" ]; then reset=$((now + 60)); fi
  m=$(( (reset - now + 59) / 60 )); [ "$m" -ge 1 ] || m=1
  # GH_RATE_RESET and GH_RATE_TEXT are the function's output, read by its callers
  # shellcheck disable=SC2034
  GH_RATE_RESET=$reset
  # shellcheck disable=SC2034
  GH_RATE_TEXT="GitHub rate limit exceeded ($kind); it resets at $(ledger_stamp "$reset"), in $m min"
  return 0
}
