#!/usr/bin/env bash
# tests/smoke-watch-checks.sh - scripts/watch-checks.sh against a throwaway project and a fake gh (iteration 115, #542;
# docs/specs/iteration-115-watch-checks.md, decisions 1 to 8 and 11, and "Tests"). The script watches the checks of a
# pull request in one call: the gate and the slot's report first (the step call of point 5), then gh pr checks --watch and
# the JSON verdict until green, red (with the failing job and the bounded end of its log), the call's own limit (exit 6,
# call again with the start it printed), the bound review.watchChecksMinutes (exit 7), closed, rate limited or a failed
# call; the slot's report time is kept fresh while it waits. Needs bash, git, awk and gh's fake; no network. The clock is
# NIGHTMILL_CLOCK_FILE, which the fake gh moves. Every gh call is logged through tests/fake-gh.sh. Fixtures:
# tests/fixtures/watch-checks/.
# bash 3.2 and Git Bash: no associative arrays, no printf %q, no ${x,,}, no mapfile.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WATCH="$here/scripts/watch-checks.sh"
SLOT="$here/scripts/slot.sh"
fx="$here/tests/fixtures/watch-checks"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-watch.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd)
unset NIGHTMILL_RUN_STARTED NIGHTMILL_ISSUES_LEFT NIGHTMILL_CLOCK_FILE WORKER_SLOTS CLAUDE_PLUGIN_ROOT
export FAKE_GH_LIB="$here/tests/fake-gh.sh" FAKE_LEDGER_LIB="$here/scripts/lib/ledger.sh"
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"
# shellcheck source=../scripts/lib/ledger.sh
. "$FAKE_LEDGER_LIB"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$WATCH" ] || fail "scripts/watch-checks.sh does not exist"

mkdir -p "$tmp/bin" "$tmp/state"
# the fake gh. Knobs (environment):
#   FAKE_EPIC (the file the gate's parent query answers), FAKE_STATE (pr view --json state, default OPEN),
#   FAKE_FAIL_VIEW=1 (pr view fails with "fake gh: boom"),
#   pr checks --watch: appends the GH_SECONDS it was given to $FAKE_OUT/watch-seconds, moves the clock on by FAKE_WATCH_S
#     (default 30; FAKE_WATCH_SEQ="a b c" gives the k-th call the k-th number, the last repeating), holds FAKE_WATCH_HOLD
#     seconds first, with FAKE_WATCH_POLL=1 lets a slot.sh --keep-fresh start (the first call) and then waits up to 6 s after
#     the clock moved until the marker's reported time is the stamp of the new clock,
#     appends the marker's reported time to $FAKE_OUT/reported-seen, and ends with FAKE_WATCH_ERR on standard error and
#     exit 1;
#   pr checks --json: the k-th call answers the k-th file of FAKE_CHECKS (default checks-pending.json; the last repeats),
#     the file none answers "no checks reported on the 'feat/x' branch" with exit 1, FAKE_CHECKS_ERR=<text> answers that
#     text on standard error with exit 1, FAKE_CHECKS_HANG=1 does not answer;
#   api .../logs: the file FAKE_LOG (FAKE_LOG_FAIL=1: "fake gh: boom", exit 1).
# The first pr call writes the marker's step and the number of step lines of the ledger to $FAKE_OUT/order.
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
. "$FAKE_LEDGER_LIB"
S=$FAKE_DIR
bad() { echo "unexpected gh call: $*" >&2; exit 1; }
count() { local n; n=$(cat "$S/$1" 2> /dev/null || echo 0); n=$((n + 1)); echo "$n" > "$S/$1"; echo "$n"; }
nth() { # nth <k> <word>...: the k-th word, the last one when there are fewer
  local k=$1 i=0 w last=""
  shift
  for w in "$@"; do
    i=$((i + 1)); last=$w
    if [ "$i" = "$k" ]; then echo "$w"; return; fi
  done
  echo "$last"
}
rep_of() { grep -o '"reported": "[^"]*"' "$FAKE_MARKER" 2> /dev/null | sed 's/^"reported": "//; s/"$//'; }
first_pr() {
  if [ ! -f "$S/order-done" ]; then
    : > "$S/order-done"
    printf '%s\t%s\n' "$(grep -o '"step": "[^"]*"' "$FAKE_MARKER" 2> /dev/null | sed 's/^"step": "//; s/"$//')" "$(awk -F'\t' '$1 == "step"' "$FAKE_LEDGER" 2> /dev/null | wc -l | tr -d ' ')" > "$FAKE_OUT/order"
  fi
}
case "$1 ${2:-}" in
  "api graphql")
    case "$*" in
      *"parent {"*) if [ -n "${FAKE_EPIC:-}" ]; then cat "$FAKE_EPIC"; else echo '{"data":{"repository":{"issue":{"parent":null}}}}'; fi ;;
      *) bad "$@" ;;
    esac ;;
  "api --allow-escape-sequences")
    if [ -n "${FAKE_LOG_FAIL:-}" ]; then echo "fake gh: boom" >&2; exit 1; fi
    cat "$FAKE_LOG" ;;
  "pr view")
    first_pr
    if [ -n "${FAKE_FAIL_VIEW:-}" ]; then echo "fake gh: boom" >&2; exit 1; fi
    echo "${FAKE_STATE:-OPEN}" ;;
  "pr checks")
    first_pr
    case " $* " in
      *" --watch "*)
        n=$(count watches)
        echo "${GH_SECONDS:-unset}" >> "$FAKE_OUT/watch-seconds"
        if [ -f "$FAKE_MARKER" ] && [ "$n" = 1 ]; then cp "$FAKE_MARKER" "$FAKE_OUT/marker-first"; fi
        if ps -ax -o command= > "$S/ps.txt" 2> /dev/null; then
          grep -c 'slot.sh.* --keep-fresh' "$S/ps.txt" > "$FAKE_OUT/ps-count" || true
        fi
        [ -z "${FAKE_WATCH_HOLD:-}" ] || sleep "$FAKE_WATCH_HOLD"
        if [ -n "${FAKE_WATCH_POLL:-}" ] && [ "$n" = 1 ]; then
          # the refresher reads the clock when it starts: let it start before the clock moves (no ps: wait a fixed time)
          if ps -ax -o command= > /dev/null 2>&1; then
            for i in $(seq 100); do ps -ax -o command= > "$S/ps.txt" 2> /dev/null; grep -q 'slot.sh.* --keep-fresh' "$S/ps.txt" && break; sleep 0.1; done
            sleep 1.5
          else
            sleep 4
          fi
        fi
        secs=${FAKE_WATCH_S:-30}
        if [ -n "${FAKE_WATCH_SEQ:-}" ]; then secs=$(nth "$n" $FAKE_WATCH_SEQ); fi
        v=$(cat "$NIGHTMILL_CLOCK_FILE"); new=$((v + secs)); echo "$new" > "$NIGHTMILL_CLOCK_FILE"
        if [ -n "${FAKE_WATCH_POLL:-}" ]; then
          want=$(ledger_stamp "$new"); want=${want%Z}
          for i in $(seq 60); do [ "$(rep_of)" = "$want" ] && break; sleep 0.1; done
        fi
        rep_of >> "$FAKE_OUT/reported-seen"
        echo "Refreshing checks status every 30 seconds. Press Ctrl+C to quit."
        if [ -n "${FAKE_WATCH_ERR:-}" ]; then echo "$FAKE_WATCH_ERR" >&2; exit 1; fi
        exit 0 ;;
      *" --json "*)
        n=$(count verdicts)
        if [ -n "${FAKE_CHECKS_HANG:-}" ]; then exec sleep 30; fi
        if [ -n "${FAKE_CHECKS_ERR:-}" ]; then echo "$FAKE_CHECKS_ERR" >&2; exit 1; fi
        f=$(nth "$n" ${FAKE_CHECKS:-checks-pending.json})
        if [ "$f" = none ]; then echo "no checks reported on the 'feat/x' branch" >&2; exit 1; fi
        cat "$FAKE_FX/$f" ;;
      *) bad "$@" ;;
    esac ;;
  *) bad "$@" ;;
esac
GH
chmod +x "$tmp/bin/gh"

c="$tmp/p"
mkdir -p "$c" "$tmp/out"
export FAKE_DIR="$tmp/state" FAKE_OUT="$tmp/out" FAKE_FX="$fx"
git init -q --bare -b main "$c/origin.git"
git init -q -b main "$c/main"
main="$c/main"
git -C "$main" config user.email test@example.invalid
git -C "$main" config user.name test
git -C "$main" config commit.gpgsign false
git -C "$main" remote add origin "$c/origin.git"
export GH_LOG="$c/gh.log"
: > "$GH_LOG"

# set_cfg <extra members or empty>: write, commit and push the config on main in the main checkout. GH_EXTRA and WT_EXTRA
# (each empty or ', "key": value') go into the github and the worktrees object.
GH_EXTRA=""; WT_EXTRA=""
set_cfg() {
  mkdir -p "$main/.claude"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1%s },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2%s }%s\n}\n' "$GH_EXTRA" "$WT_EXTRA" "${1:+,$'\n'  $1}" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2> /dev/null
  git -C "$main" fetch -q origin
}
set_cfg ""
git -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

PATH="$tmp/bin:$PATH"
export PATH
(cd "$main" && bash "$SLOT" --take feat/1-watch --skip-warmup) > "$c/take.out" 2>&1 || { cat "$c/take.out" >&2; fail "slot.sh --take did not work"; }
L="$c/wt/.slots/ledger.tsv"
MARKER="$c/wt/.slots/slot-1.json"
export FAKE_MARKER="$MARKER" FAKE_LEDGER="$L"
B=1793878200
CLOCK="$c/clock"
export NIGHTMILL_CLOCK_FILE="$CLOCK"
CLK=$B

# knobs_off: no knob of the fake gh is set; the clock starts at B
knobs_off() {
  unset FAKE_EPIC FAKE_STATE FAKE_FAIL_VIEW FAKE_WATCH_S FAKE_WATCH_SEQ FAKE_WATCH_HOLD FAKE_WATCH_POLL FAKE_WATCH_ERR \
    FAKE_CHECKS FAKE_CHECKS_ERR FAKE_CHECKS_HANG FAKE_LOG FAKE_LOG_FAIL NIGHTMILL_RUN_STARTED
  CLK=$B
  GH_EXTRA=""; WT_EXTRA=""
}
knobs_off
RA=(--pr 12 --issue 7 --skill next)
USAGE='usage: watch-checks.sh --pr <pr> --issue <n> --skill <spec|next|fix> [--slot <s>] [--started <seconds> --minutes <w> [--no-check <k>]]'

# run <args>: watch-checks.sh from the main checkout with the clock at $CLK; $out (exact standard output), $err, $code; the
# gh log, the fake's counters and its notes start empty
run() {
  : > "$GH_LOG"
  # the gate keeps its epic answer for a while (iteration 130, #446); every run here starts without a kept answer
  rm -rf "$c/wt/.slots/cache"
  rm -f "$FAKE_DIR/verdicts" "$FAKE_DIR/watches" "$FAKE_DIR/order-done" "$FAKE_OUT/watch-seconds" "$FAKE_OUT/reported-seen" \
    "$FAKE_OUT/marker-first" "$FAKE_OUT/ps-count" "$FAKE_OUT/order"
  echo "$CLK" > "$CLOCK"
  (cd "$main" && bash "$WATCH" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt")
}
go() { run "${RA[@]}" "$@"; }
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected (out: $out; err: $err)"; }
want_out() { # want_out <case> <text>: the whole standard output is exactly this text (lines end with LF)
  printf '%s\n' "$2" > "$c/want.txt"
  cmp -s "$c/want.txt" "$c/out.txt" || fail "$1: the standard output is [$out], [$2] expected"
}
want_out_file() { cmp -s "$2" "$c/out.txt" || { diff "$2" "$c/out.txt" >&2; fail "$1: the standard output is not $2"; }; }
want_quiet() { [ -z "$err" ] || fail "$1: standard error is not empty: $err"; }
want_log() { # want_log <case> <line>...: the gh log is exactly these lines (none: empty)
  local label=$1
  shift
  if [ "$#" = 0 ]; then
    [ ! -s "$GH_LOG" ] || fail "$label: gh was called: $(cat "$GH_LOG")"
    return 0
  fi
  printf '%s\n' "$@" > "$c/wantlog.txt"
  cmp -s "$c/wantlog.txt" "$GH_LOG" || fail "$label: the gh calls are [$(cat "$GH_LOG")], [$(cat "$c/wantlog.txt")] expected"
}
log_count() { grep -c "^$1" "$GH_LOG" || true; }
want_count() { # want_count <case> <prefix of a log line> <n>
  [ "$(log_count "$2")" = "$3" ] || fail "$1: $3 calls of '$2' expected, the log is: $(cat "$GH_LOG")"
}
GATE='api graphql -f "query=query { repository(owner: \"acme\", name: \"widgets\") { issue(number: 7) { parent { number labels(first: 100) { nodes { name } } } } } }"'
STATE='pr view 12 --json state --jq .state'
WCALL='pr checks 12 --watch --fail-fast --interval 30'
VCALL='pr checks 12 --json name,bucket,link,workflow'
watch_secs() { tr '\n' ' ' < "$FAKE_OUT/watch-seconds" 2> /dev/null | sed 's/ $//'; }
clock_now() { cat "$CLOCK"; }
step_lines() { awk -F'\t' '$1 == "step"' "$L" 2> /dev/null | wc -l | tr -d ' '; }
red_not_hand_over() { # the first line never starts with the hand-over comment's prefix
  case "$(sed -n 1p "$c/out.txt")" in "Checks of PR #12 are red"*) fail "$1: the first line starts with the hand-over prefix: $(sed -n 1p "$c/out.txt")" ;; esac
}
no_control_bytes() { # no_control_bytes <case> <file> <first line to check> <last line>
  LC_ALL=C awk -v a="$3" -v z="$4" 'NR >= a && NR <= z && /[\001-\037\177]/ { bad = 1 } END { exit bad }' "$2" || fail "$1: a control byte is in the output"
  if LC_ALL=C sed -n "$3,${4}p" "$2" | LC_ALL=C grep -q "$(printf '\302[\200-\237]')"; then fail "$1: a C1 control character is in the output"; fi
}

echo "== -h and --help"
for a in -h --help; do
  run "$a"
  want_code 0 "$a"; want_out "$a" "$USAGE"; want_quiet "$a"; want_log "$a"
done
run --pr 12 --issue 7 --skill next --help
want_code 0 "help last"; want_out "help last" "$USAGE"; want_log "help last"
run --help --pr 0
want_code 0 "help first"; want_out "help first" "$USAGE"; want_log "help first"
run --bogus -h
want_code 0 "help after a bad flag"; want_out "help after a bad flag" "$USAGE"; want_log "help after a bad flag"

echo "== usage errors"
usage_case() { # usage_case <label> <args>...
  local label=$1
  shift
  run "$@"
  want_code 2 "usage: $label"
  [ ! -s "$c/out.txt" ] || fail "usage: $label: standard output is not empty: $out"
  [ "$err" = "$USAGE" ] || fail "usage: $label: standard error is [$err], the usage line expected"
  want_log "usage: $label"
}
usage_case "no --pr" --issue 7 --skill next
usage_case "no --issue" --pr 12 --skill next
usage_case "no --skill" --pr 12 --issue 7
usage_case "nothing at all"
usage_case "--skill other" --pr 12 --issue 7 --skill other
usage_case "--pr 0" --pr 0 --issue 7 --skill next
usage_case "--pr text" --pr x --issue 7 --skill next
usage_case "--issue too long" --pr 12 --issue 1234567890 --skill next
usage_case "--slot 0" --pr 12 --issue 7 --skill next --slot 0
usage_case "--started without --minutes" --pr 12 --issue 7 --skill next --started "$B"
usage_case "--minutes without --started" --pr 12 --issue 7 --skill next --minutes 30
usage_case "--started 0" --pr 12 --issue 7 --skill next --started 0 --minutes 30
usage_case "--minutes 0" --pr 12 --issue 7 --skill next --started "$B" --minutes 0
usage_case "--no-check 3 alone" --pr 12 --issue 7 --skill next --no-check 3
usage_case "--no-check 10" --pr 12 --issue 7 --skill next --started "$B" --minutes 30 --no-check 10
usage_case "a flag twice" --pr 12 --pr 13 --issue 7 --skill next
usage_case "--skill twice" --pr 12 --issue 7 --skill next --skill fix
usage_case "an unknown flag" --pr 12 --issue 7 --skill next --bogus
usage_case "a word" --pr 12 --issue 7 --skill next extra
usage_case "a flag without its value" --pr 12 --issue 7 --skill

echo "== green (criterion 1): the gate, the state, then watch and verdict until every check is done"
FAKE_CHECKS="checks-pending.json checks-green.json"; export FAKE_CHECKS
go
want_code 0 "green"; want_out "green" 'Checks of PR #12 are green (3 checks); auto-merge is on.'; want_quiet "green"
fake_gh_expect "green" "$fx/expected-green-calls.txt" || exit 1
FAKE_CHECKS=checks-one.json; export FAKE_CHECKS
go
want_code 0 "green, one check"; want_out "green, one check" 'Checks of PR #12 are green (1 check); auto-merge is on.'
want_log "green, one check" "$GATE" "$STATE" "$WCALL" "$VCALL"
knobs_off

echo "== merged and closed at the first call"
FAKE_STATE=MERGED FAKE_CHECKS=checks-green.json; export FAKE_STATE FAKE_CHECKS
go
want_code 0 "merged"; want_out "merged" 'Checks of PR #12 are green (3 checks); auto-merge is on.'; want_quiet "merged"
want_log "merged" "$GATE" "$STATE" "$VCALL"
knobs_off
FAKE_STATE=CLOSED; export FAKE_STATE
go
want_code 8 "closed"; want_out "closed" 'PR #12 is closed; checks not watched.'; want_quiet "closed"
want_log "closed" "$GATE" "$STATE"
knobs_off

echo "== out of time (criterion 1): the bound review.watchChecksMinutes"
set_cfg '"review": { "watchChecksMinutes": 1 }'
FAKE_CHECKS=checks-pending.json; export FAKE_CHECKS
go
want_code 7 "out of time"
want_out "out of time" 'Checks of PR #12 were still running after 1 min (pending: lint, test); /next no longer watches them.'
want_quiet "out of time"
want_count "out of time" 'pr checks 12 --watch' 2
want_count "out of time" 'pr checks 12 --json' 2
[ "$(clock_now)" = $((B + 60)) ] || fail "out of time: the clock is $(clock_now), $((B + 60)) expected"
run --pr 12 --issue 7 --skill fix
want_code 7 "out of time, fix"
want_out "out of time, fix" 'Checks of PR #12 were still running after 1 min (pending: lint, test); /fix no longer watches them.'
run --pr 12 --issue 7 --skill spec
want_out "out of time, spec" 'Checks of PR #12 were still running after 1 min (pending: lint, test); /spec no longer watches them.'
set_cfg '"review": { "watchChecksMinutes": "x" }'
go
want_code 6 "unusable bound"
want_out "unusable bound" "Checks of PR #12 are still running after 8 of 30 min (pending: lint, test); call again with --started $B --minutes 30 --no-check 0."
[ "$err" = 'review.watchChecksMinutes must be a whole number of at least 1; using 30' ] || fail "unusable bound: standard error is [$err]"
set_cfg ""
knobs_off

echo "== a wait longer than one call (criterion 1): exit 6, the same command again with the start it printed"
FAKE_CHECKS=checks-pending.json FAKE_WATCH_S=300; export FAKE_CHECKS FAKE_WATCH_S
go
want_code 6 "first call"
want_out "first call" "Checks of PR #12 are still running after 10 of 30 min (pending: lint, test); call again with --started $B --minutes 30 --no-check 0."
want_quiet "first call"
want_count "first call" 'pr checks 12 --watch' 2
want_count "first call" 'pr view' 1
[ "$(clock_now)" -gt $((B + 480)) ] || fail "first call: the clock did not pass the call's limit"
set_cfg '"review": { "watchChecksMinutes": 5 }'
CLK=$((B + 600))
go --started "$B" --minutes 30 --no-check 0
want_code 6 "second call"
want_out "second call" "Checks of PR #12 are still running after 20 of 30 min (pending: lint, test); call again with --started $B --minutes 30 --no-check 0."
want_count "second call" 'pr view' 0
want_count "second call" 'api graphql' 1
set_cfg ""
knobs_off
FAKE_CHECKS=checks-pending.json; export FAKE_CHECKS
CLK=$((B + 1800))
go --started "$B" --minutes 30 --no-check 0
want_code 7 "no time left"
want_out "no time left" 'Checks of PR #12 were still running after 30 min (pending: lint, test); /next no longer watches them.'
want_count "no time left" 'pr checks 12 --watch' 1
want_count "no time left" 'pr checks 12 --json' 1
[ "$(watch_secs)" = 1 ] || fail "no time left: the watch call had [$(watch_secs)] seconds, 1 expected"
CLK=$((B + 1790))
go --started "$B" --minutes 30 --no-check 0
want_code 7 "10 s left"
want_out "10 s left" 'Checks of PR #12 were still running after 30 min (pending: lint, test); /next no longer watches them.'
want_count "10 s left" 'pr checks 12 --watch' 1
want_count "10 s left" 'pr checks 12 --json' 1
[ "$(watch_secs)" = 10 ] || fail "10 s left: the watch call had [$(watch_secs)] seconds, 10 (not 30) expected"
knobs_off
echo "-- with a slot: the call's limit is worktrees.stalledAfterMinutes x 60 - 120 s"
WT_EXTRA=', "stalledAfterMinutes": 3'; set_cfg ""
FAKE_CHECKS=checks-pending.json; export FAKE_CHECKS
go --slot 1
want_code 6 "slot term"
want_out "slot term" "Checks of PR #12 are still running after 1 of 30 min (pending: lint, test); call again with --started $B --minutes 30 --no-check 0."
want_quiet "slot term"
want_count "slot term" 'pr checks 12 --watch' 2
[ "$(watch_secs)" = "60 30" ] || fail "slot term: the watch calls had [$(watch_secs)] seconds, 60 and 30 expected"
knobs_off; set_cfg ""

echo "== no check at all (criterion 1): 10 verdicts in a row end the watch"
FAKE_CHECKS=none; export FAKE_CHECKS
go
want_code 7 "no check"
want_out "no check" 'Checks of PR #12 were still running after 30 min (pending: no check reported); /next no longer watches them.'
want_count "no check" 'pr checks 12 --json' 10
go --started "$B" --minutes 30 --no-check 9
want_code 7 "no check, carried"
want_out "no check, carried" 'Checks of PR #12 were still running after 30 min (pending: no check reported); /next no longer watches them.'
want_count "no check, carried" 'pr checks 12 --json' 1
FAKE_CHECKS="none none checks-pending.json"; export FAKE_CHECKS
go --started "$B" --minutes 30 --no-check 7
want_code 6 "no check, then a check"
want_out "no check, then a check" "Checks of PR #12 are still running after 8 of 30 min (pending: lint, test); call again with --started $B --minutes 30 --no-check 0."
knobs_off

echo "== red (criterion 2): the failing job and the bounded end of its log"
FAKE_CHECKS=checks-red.json FAKE_LOG="$fx/log-long.txt"; export FAKE_CHECKS FAKE_LOG
go
want_code 5 "red"; want_out_file "red" "$fx/expected-red-out.txt"; want_quiet "red"
red_not_hand_over "red"
fake_gh_expect "red" "$fx/expected-red-calls.txt" || exit 1
no_control_bytes "red" "$c/out.txt" 3 202
[ "$(awk 'END { print NR }' "$c/out.txt")" = 202 ] || fail "red: not 202 lines: $(awk 'END { print NR }' "$c/out.txt")"
FAKE_LOG="$fx/log-wide.txt"; export FAKE_LOG
go
want_code 5 "red, wide log"
want_quiet "red, wide log"
red_not_hand_over "red, wide log"
[ "$(sed -n 1p "$c/out.txt")" = 'Checks of PR #12: smoke (CI) is red, https://github.com/acme/widgets/actions/runs/9/job/123.' ] || fail "red, wide log: the first line is: $(sed -n 1p "$c/out.txt")"
[ "$(sed -n 2p "$c/out.txt")" = "$(cat "$fx/expected-wide-head.txt")" ] || fail "red, wide log: the Log line is: $(sed -n 2p "$c/out.txt")"
bytes=$(tail -n +3 "$c/out.txt" | wc -c | tr -d ' ')
[ "$bytes" -le 16000 ] || fail "red, wide log: $bytes bytes after the Log line, 16000 at most"
[ "$bytes" = 15953 ] || fail "red, wide log: $bytes bytes after the Log line, 15953 expected"
[ "$(tail -n +3 "$c/out.txt" | awk 'END { print NR }')" = 53 ] || fail "red, wide log: not 53 lines after the Log line"
[ "$(tail -n 1 "$c/out.txt")" = "$(tail -n 1 "$fx/log-wide.txt")" ] || fail "red, wide log: the last line is not the log's last line"
FAKE_CHECKS=checks-red-other.json; export FAKE_CHECKS
go
want_code 5 "red, no job"; want_out_file "red, no job" "$fx/expected-red-other-out.txt"; want_quiet "red, no job"
red_not_hand_over "red, no job"
want_log "red, no job" "$GATE" "$STATE" "$WCALL" "$VCALL"
FAKE_CHECKS=checks-red.json FAKE_LOG_FAIL=1; export FAKE_CHECKS FAKE_LOG_FAIL
go
want_code 5 "red, log call fails"; want_out_file "red, log call fails" "$fx/expected-red-lost-out.txt"
want_count "red, log call fails" 'api --allow-escape-sequences' 1
unset FAKE_LOG_FAIL
: > "$c/empty.log"
FAKE_CHECKS=checks-red.json FAKE_LOG="$c/empty.log"; export FAKE_CHECKS FAKE_LOG
go
want_code 5 "red, empty log"; want_out_file "red, empty log" "$fx/expected-red-lost-out.txt"
FAKE_CHECKS=checks-control.json FAKE_LOG="$fx/log-long.txt"; export FAKE_CHECKS FAKE_LOG
go
want_code 5 "red, control characters"
[ "$(sed -n 1p "$c/out.txt")" = 'Checks of PR #12: abcd (CI) is red, https://github.com/acme/widgets/actions/runs/9/job/123.' ] || fail "red, control characters: the first line is [$(sed -n 1p "$c/out.txt")]"
no_control_bytes "red, control characters" "$c/out.txt" 1 1
red_not_hand_over "red, control characters"
knobs_off

echo "== a rate limit or a failed call is said as such, never as red (criterion 4)"
never_red() { # never_red <case>: no log call, no red line
  if grep -q 'api --allow-escape-sequences' "$GH_LOG"; then fail "$1: a log was fetched: $(cat "$GH_LOG")"; fi
  case "$out" in *"is red"*) fail "$1: the output says red: $out" ;; esac
}
checks_err() { # checks_err <case> <exit> <gh's first line> <reason prefix, 'rate limited: ' or empty>
  FAKE_CHECKS=checks-pending.json FAKE_CHECKS_ERR=$3; export FAKE_CHECKS FAKE_CHECKS_ERR
  go
  want_code "$2" "$1"
  want_out "$1" "Checks of PR #12 could not be read: $4gh pr checks failed: $3; /next no longer watches them."
  never_red "$1"
  want_count "$1" 'pr checks 12 --watch' 1
  unset FAKE_CHECKS_ERR
}
checks_err "primary rate limit" 9 'HTTP 403: API rate limit exceeded for user ID 1.' 'rate limited: '
checks_err "secondary rate limit" 9 'You have exceeded a secondary rate limit. Please wait a few minutes before you try again.' 'rate limited: '
checks_err "HTTP 429" 9 'HTTP 429: Too Many Requests' 'rate limited: '
checks_err "rate limit in capitals" 9 'API RATE LIMIT exceeded' 'rate limited: '
checks_err "bad gateway" 10 'HTTP 502: Bad Gateway' ''
FAKE_CHECKS=notjson.txt; export FAKE_CHECKS
go
want_code 10 "not JSON"
want_out "not JSON" 'Checks of PR #12 could not be read: the answer of gh pr checks is not a JSON list; /next no longer watches them.'
never_red "not JSON"
knobs_off
FAKE_FAIL_VIEW=1; export FAKE_FAIL_VIEW
go
want_code 10 "pr view fails"
want_out "pr view fails" 'Checks of PR #12 could not be read: gh pr view failed: fake gh: boom; /next no longer watches them.'
want_log "pr view fails" "$GATE" "$STATE"
knobs_off
echo "-- a verdict call that hangs ends with the timeout line"
GH_EXTRA=', "ghTimeoutSeconds": 1'; set_cfg ""
FAKE_CHECKS=checks-pending.json FAKE_CHECKS_HANG=1; export FAKE_CHECKS FAKE_CHECKS_HANG
go
want_code 10 "hanging verdict"
want_out "hanging verdict" 'Checks of PR #12 could not be read: no answer from gh pr checks within 1 s (github.ghTimeoutSeconds); /next no longer watches them.'
never_red "hanging verdict"
knobs_off; set_cfg ""
echo "-- quick returns of gh pr checks --watch"
FAKE_CHECKS=checks-pending.json FAKE_WATCH_S=0; export FAKE_CHECKS FAKE_WATCH_S
go
want_code 10 "3 quick returns"
want_out "3 quick returns" 'Checks of PR #12 could not be read: gh pr checks --watch returned at once 3 times: exit 0; /next no longer watches them.'
want_count "3 quick returns" 'pr checks 12 --watch' 3
never_red "3 quick returns"
FAKE_WATCH_ERR='API rate limit exceeded'; export FAKE_WATCH_ERR
go
want_code 9 "3 quick returns, rate limited"
case "$out" in 'Checks of PR #12 could not be read: rate limited: gh pr checks --watch returned at once 3 times: '*'; /next no longer watches them.') ;; *) fail "3 quick returns, rate limited: the line is: $out" ;; esac
want_count "3 quick returns, rate limited" 'pr checks 12 --watch' 3
unset FAKE_WATCH_ERR FAKE_WATCH_S
FAKE_WATCH_SEQ="0 0 30"; export FAKE_WATCH_SEQ
go
want_code 6 "2 quick returns, then one that is not"
case "$out" in "Checks of PR #12 are still running after 8 of 30 min "*) ;; *) fail "2 quick returns, then one that is not: the line is: $out" ;; esac
knobs_off

echo "== the gate (point 5) runs first and stops the watch"
FAKE_EPIC="$fx/epic-paused.json"; export FAKE_EPIC
go
want_code 4 "epic paused"
want_out "epic paused" 'Stopped: paused: epic #5 has the label paused. Nothing more was started.'
want_quiet "epic paused"
want_log "epic paused" "$GATE"
knobs_off
set_cfg '"limits": { "paused": true }'
go
want_code 1 "limits.paused"
case "$out" in "Stopped: paused: limits.paused is true on "*". Nothing more was started.") ;; *) fail "limits.paused: the line is: $out" ;; esac
want_log "limits.paused"
set_cfg '"limits": { "issuesPerRun": 0 }'
go
want_code 2 "cannot check"
want_out "cannot check" 'Stopped: the gate could not check the pause and the limits: limits.issuesPerRun must be a whole number from 1 to 100, got 0. Nothing more was started.'
want_log "cannot check"
set_cfg '"limits": { "minutesPerIssue": 1 }'
now=$(date +%s)
NIGHTMILL_RUN_STARTED=$now; export NIGHTMILL_RUN_STARTED
CLK=$((now + 3600))
go
want_code 3 "a limit"
case "$out" in "gate: limit: #7 has been worked on for "*) ;; *) fail "a limit: the line is: $out" ;; esac
want_log "a limit" "$GATE"
set_cfg ""
knobs_off
echo "-- the order: the slot's report is made before the first pr call"
steps0=$(step_lines)
FAKE_CHECKS=checks-green.json; export FAKE_CHECKS
go --slot 1
want_code 0 "order"
[ -f "$FAKE_OUT/order" ] || fail "order: the fake gh saw no pr call"
[ "$(cat "$FAKE_OUT/order")" = "$(printf 'watch-checks\t%s' $((steps0 + 1)))" ] || fail "order: at the first pr call the marker's step and the ledger's step lines were [$(cat "$FAKE_OUT/order")], watch-checks and $((steps0 + 1)) expected"
[ "$(step_lines)" = $((steps0 + 1)) ] || fail "order: not exactly one step line for one call"
want_quiet "order"
knobs_off

echo "== the slot's report time is kept fresh while it waits (criterion 3)"
WT_EXTRA=', "reportRefreshMinutes": 1'; set_cfg ""
FAKE_CHECKS="checks-pending.json checks-pending.json checks-pending.json checks-green.json" FAKE_WATCH_S=60 FAKE_WATCH_POLL=1
export FAKE_CHECKS FAKE_WATCH_S FAKE_WATCH_POLL
steps0=$(step_lines)
go --slot 1
want_code 0 "refresh"; want_quiet "refresh"
want_out "refresh" 'Checks of PR #12 are green (3 checks); auto-merge is on.'
want_count "refresh" 'pr checks 12 --watch' 4
want="$(ledger_stamp $((B + 60)) | tr -d Z)
$(ledger_stamp $((B + 120)) | tr -d Z)
$(ledger_stamp $((B + 180)) | tr -d Z)
$(ledger_stamp $((B + 240)) | tr -d Z)"
[ "$(cat "$FAKE_OUT/reported-seen")" = "$want" ] || fail "refresh: the marker's reported time at each watch call was [$(tr '\n' ' ' < "$FAKE_OUT/reported-seen")], [$(printf '%s' "$want" | tr '\n' ' ')] expected"
strip_rep() { grep -v '"reported"' "$1"; }
[ "$(strip_rep "$MARKER")" = "$(strip_rep "$FAKE_OUT/marker-first")" ] || fail "refresh: more than reported changed in the marker: $(cat "$MARKER")"
[ "$(step_lines)" = $((steps0 + 1)) ] || fail "refresh: the refresh wrote a ledger line (or the step call did not): $(step_lines) step lines, $((steps0 + 1)) expected"
after=$(cat "$MARKER")
echo $((B + 240 + 120)) > "$CLOCK"
sleep 2.5
[ "$(cat "$MARKER")" = "$after" ] || fail "refresh: the marker changed after the call ended: the refresher is not gone"
for f in "$c"/wt/.slots/slot-1.refresh.*.tmp; do [ ! -e "$f" ] || fail "refresh: a temporary file is left: $f"; done
knobs_off; WT_EXTRA=', "reportRefreshMinutes": 1'
echo "-- without --slot there is no refresh"
FAKE_CHECKS="checks-pending.json checks-green.json" FAKE_WATCH_S=60 FAKE_WATCH_HOLD=2.5
export FAKE_CHECKS FAKE_WATCH_S FAKE_WATCH_HOLD
before=$(cat "$MARKER")
go
want_code 0 "no slot"; want_quiet "no slot"
[ "$(cat "$MARKER")" = "$before" ] || fail "no slot: the marker changed during the call"
if [ -s "$FAKE_OUT/ps-count" ] && [ "$(cat "$FAKE_OUT/ps-count")" != 0 ]; then fail "no slot: a slot.sh --keep-fresh process ran during the call"; fi
knobs_off; set_cfg ""

echo "SMOKE WATCH CHECKS OK"
