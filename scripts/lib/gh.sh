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
