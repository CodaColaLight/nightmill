#!/usr/bin/env bash
# tests/smoke-retro.sh - scripts/retro.sh against a throwaway project, a fake gh and a fixture ledger (iteration 100,
# #387, docs/specs/iteration-100-retrospective.md, "Tests"; part 1: due detection, its keys, the record, --ci).
# The fake gh sources tests/fake-gh.sh, logs every call and answers `pr list` from a listing the test writes; the
# ledger is <worktrees.root>/.slots/ledger.tsv; the clock is NIGHTMILL_CLOCK_FILE. Needs bash and awk, no jq, no
# network. Cases (named as the spec names them): due by count, not due, due by CI time, turned off, union of sources,
# record, plus --ci, the usage errors and the failures of --due.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R="$here/scripts/retro.sh"
FIX="$here/tests/fixtures/retro"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-retro.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd)
mkdir -p "$tmp/bin"

export FAKE_GH_LIB="$here/tests/fake-gh.sh"
export FAKE_GH_TMP="$tmp"
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"
# shellcheck source=../scripts/lib/ledger.sh
. "$here/scripts/lib/ledger.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$R" ] || fail "scripts/retro.sh does not exist"

# the fake gh: pr list answers from $GH_PRS (fails with GH_FAIL), api graphql gives an empty board (history.sh), the
# rest is unexpected; every call is logged
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
case "${1:-} ${2:-}" in
  "pr list")
    if [ -n "${GH_FAIL:-}" ]; then echo "HTTP 401: bad credentials" >&2; exit 1; fi
    cat "$GH_PRS"; exit 0 ;;
  "api graphql")
    echo '{"data":{"repositoryOwner":{"projectV2":{"items":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}'
    exit 0 ;;
esac
echo "fake gh: unexpected call: $*" >&2
exit 1
GH
chmod +x "$tmp/bin/gh"

# --- the project: a bare origin, a main checkout, the worktrees root ../wt ---
c="$tmp/p"
mkdir -p "$c"
git init -q --bare -b main "$c/origin.git"
git clone -q "$c/origin.git" "$c/main" 2>/dev/null
main="$c/main"
git -C "$main" config user.email t@example.com
git -C "$main" config user.name t
git -C "$main" checkout -q -b main 2>/dev/null || true
LEDGER="$c/wt/.slots/ledger.tsv"
export GH_PRS="$c/prs.json" GH_LOG="$c/gh.log" NIGHTMILL_CLOCK_FILE="$c/clock"
echo 1800000000 > "$NIGHTMILL_CLOCK_FILE"

# set_cfg [members after the worktrees block]: the config on the base branch (retro.sh reads origin/HEAD's file)
set_cfg() {
  mkdir -p "$main/.claude"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2 }%s\n}\n' "${1:+,$'\n'  $1}" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2>/dev/null
  git -C "$main" remote set-head origin main >/dev/null 2>&1
  git -C "$main" fetch -q origin
}
retro_cfg() { set_cfg "\"retro\": { \"afterStories\": $1, \"ciMinutes\": $2 }"; }

# --- the listing: addpr <number> <head> <mergedAt> <closing issues, comma separated or -> <CI seconds or -> [zero]
# A pull request with a CI time has two check runs, so that no one check holds the whole time: tests from S to
# S + ci - 90 and lint from S + 100 to S + ci (the CI time is ci, the checks are ci-90 and ci-100 long), and a status
# context with a start only. `zero` adds a check run with 0001-01-01T00:00:00Z stamps, which must be ignored.
PRT="$c/prs.tsv"
new_prs() { : > "$PRT"; }
addpr() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "${6:-}" >> "$PRT"; }
gen_prs() {
  local n head merged closing ci extra first=1 refs roll s i
  printf '['
  while IFS=$'\t' read -r n head merged closing ci extra; do
    [ -n "$n" ] || continue
    if [ "$first" = 1 ]; then first=0; else printf ','; fi
    refs=""
    if [ "$closing" != "-" ]; then
      for i in ${closing//,/ }; do refs="$refs${refs:+,}{\"number\":$i}"; done
    fi
    roll=""
    if [ "$ci" != "-" ]; then
      s=$(( $(ledger_epoch "$merged") - ci - 600 ))
      roll="{\"__typename\":\"CheckRun\",\"name\":\"tests\",\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\",\"startedAt\":\"$(ledger_stamp "$s")\",\"completedAt\":\"$(ledger_stamp $((s + ci - 90)))\"}"
      roll="$roll,{\"__typename\":\"CheckRun\",\"name\":\"lint\",\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\",\"startedAt\":\"$(ledger_stamp $((s + 100)))\",\"completedAt\":\"$(ledger_stamp $((s + ci)))\"}"
      roll="$roll,{\"__typename\":\"StatusContext\",\"context\":\"ci\",\"state\":\"SUCCESS\",\"startedAt\":\"$(ledger_stamp "$s")\"}"
      if [ "$extra" = zero ]; then
        roll="$roll,{\"__typename\":\"CheckRun\",\"name\":\"skipped\",\"status\":\"COMPLETED\",\"conclusion\":\"SKIPPED\",\"startedAt\":\"0001-01-01T00:00:00Z\",\"completedAt\":\"0001-01-01T00:00:00Z\"}"
      fi
    fi
    printf '{"number":%s,"headRefName":"%s","mergedAt":"%s","closingIssuesReferences":[%s],"statusCheckRollup":[%s]}' "$n" "$head" "$merged" "$refs" "$roll"
  done < "$PRT"
  printf ']\n'
}
publish_prs() { gen_prs > "$GH_PRS"; }
E0=$(ledger_epoch 2026-11-12T00:00:00Z)
# stories <first pr> <count> [head prefix]: count story pull requests merged after 2026-11-12, each closing issue 200+i
stories() {
  local first=$1 k=$2 pre=${3:-feat/} i
  for ((i = 1; i <= k; i++)); do
    addpr $((first + i - 1)) "$pre$((200 + i))-story" "$(ledger_stamp $((E0 + i * 60)))" $((200 + i)) -
  done
}
# cis <first pr> <head prefix> <ci seconds>...: code pull requests with no closing issue, merged after 2026-11-12
cis() {
  local n=$1 pre=$2 ci i=0
  shift 2
  for ci in "$@"; do
    i=$((i + 1))
    addpr "$n" "$pre$n-work" "$(ledger_stamp $((E0 + 100000 + n * 60)))" - "$ci" "${CIEXTRA:-}"
    n=$((n + 1))
  done
}

# --- the ledger ---
reset_ledger() { rm -rf "$c/wt"; mkdir -p "$c/wt/.slots"; : > "$LEDGER"; }
# free_line <branch> <released|reaped|abandoned> <pr> <mergedAt> <issues>
free_line() { printf 'free\t2026-11-13T00:00:00Z\t1\t%s\t%s\t\t\t%s\t2026-11-12T00:00:00Z\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" >> "$LEDGER"; }
# retro_line <started> <scope> [epic] [filed]: a record of 11 fields
retro_line() { printf 'retro\t2026-11-13T00:00:00Z\t%s\t%s\t%s\t%s\t\t\t\t\t\n' "$1" "$2" "${3:-}" "${4:-0}" >> "$LEDGER"; }

# run_retro <args>: retro.sh in the main checkout; out.txt, err.txt, $code
run_retro() {
  : > "$GH_LOG"
  (cd "$main" && PATH="$tmp/bin:$PATH" bash "$R" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
}
# want <name> <exit code> <the one line of standard output>
want() {
  [ "$code" = "$2" ] || fail "$1: exit $code, $2 expected (out: $(cat "$c/out.txt") err: $(cat "$c/err.txt"))"
  [ "$(cat "$c/out.txt")" = "$3" ] || fail "$1: the line is
  [$(cat "$c/out.txt")]
want
  [$3]"
  [ "$(wc -l < "$c/out.txt" | tr -d ' ')" = 1 ] || fail "$1: not exactly one line: $(cat "$c/out.txt")"
}
want_err() { # want_err <name> <exit code> <first line of standard error>
  [ "$code" = "$2" ] || fail "$1: exit $code, $2 expected (out: $(cat "$c/out.txt") err: $(cat "$c/err.txt"))"
  [ "$(sed -n 1p "$c/err.txt")" = "$3" ] || fail "$1: standard error starts with [$(sed -n 1p "$c/err.txt")], [$3] expected"
}
START='the start (no retrospective recorded)'
S1=2026-11-10T00:00:00Z

echo "== -h and --help"
retro_cfg 10 15
reset_ledger; new_prs; publish_prs
USAGE='usage: retro.sh [--due] | --ci | --record <scope> --started <stamp> --filed <k> [--epic <n>] | --file <findings> --scope <scope> --started <stamp>'
for h in -h --help; do
  run_retro "$h"
  want "retro.sh $h" 0 "$USAGE"
  [ ! -s "$c/err.txt" ] || fail "$h: standard error: $(cat "$c/err.txt")"
  [ ! -s "$GH_LOG" ] || fail "$h called gh"
done

echo "== due by count"
# 10 story pull requests merged after the last code record, a merge at exactly the record's start and one before
# it do not count
reset_ledger; retro_line "$S1" code
new_prs; stories 101 10
addpr 150 feat/250-at-start "$S1" 250 -
addpr 151 feat/251-before 2026-11-09T00:00:00Z 251 -
publish_prs
run_retro --due
want "due by count" 3 "retro: due: 10 stories merged since $S1 (retro.afterStories is 10)"
# no argument is --due
run_retro
want "due by count, no argument" 3 "retro: due: 10 stories merged since $S1 (retro.afterStories is 10)"
# 9 give not due, with the count in the line
new_prs; stories 101 9
addpr 150 feat/250-at-start "$S1" 250 -
publish_prs
run_retro --due
want "9 stories" 0 "retro: not due: 9 of 10 stories merged since $S1; median CI time not measured: 0 of 10 code pull requests with a CI time since $START"
# a lower limit moves the line
retro_cfg 9 15
run_retro --due
want "afterStories 9" 3 "retro: due: 9 stories merged since $S1 (retro.afterStories is 9)"
retro_cfg 10 15

echo "== not due"
reset_ledger; retro_line "$S1" code
# nine stories and an earlier part, every one with a CI time
new_prs
for i in 1 2 3 4 5 6 7 8 9; do
  addpr $((100 + i)) "feat/$((200 + i))-story" "$(ledger_stamp $((E0 + i * 60)))" $((200 + i)) 720
done
addpr 110 feat/110-earlier-part "$(ledger_stamp $((E0 + 600)))" - 720
publish_prs
run_retro --due
want "not due" 0 "retro: not due: 9 of 10 stories merged since $S1; median CI time 12m00s of the last 10 code pull requests, limit 15 min"

echo "== due by CI time"
reset_ledger
# the stories do not decide here: no pull request closes an issue
new_prs; cis 101 feat/ 930 930 930 930 930 930 930 930 930 930
publish_prs
run_retro --due
want "due by CI time" 3 "retro: due: median CI time 15m30s of the last 10 code pull requests is above 15 min (retro.ciMinutes)"
# exactly the limit is not due
new_prs; cis 101 feat/ 900 900 900 900 900 900 900 900 900 900
publish_prs
run_retro --due
want "median of exactly the limit" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time 15m00s of the last 10 code pull requests, limit 15 min"
# 9 code pull requests: the median is not measured
new_prs; cis 101 feat/ 930 930 930 930 930 930 930 930 930
publish_prs
run_retro --due
want "9 code pull requests" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time not measured: 9 of 10 code pull requests with a CI time since $START"
# the median is the mean of the 5th and 6th: 600 and 1260 give 930, though no value is near the limit's side
new_prs; cis 101 feat/ 1260 600 1260 600 1260 600 1260 600 1260 600
publish_prs
run_retro --due
want "even mean" 3 "retro: due: median CI time 15m30s of the last 10 code pull requests is above 15 min (retro.ciMinutes)"
# 900 and 901 give 900 (rounded down): not due
new_prs; cis 101 feat/ 800 800 800 800 900 901 1000 1000 1000 1000
publish_prs
run_retro --due
want "even mean, rounded down" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time 15m00s of the last 10 code pull requests, limit 15 min"
# fix pull requests are code pull requests
new_prs; cis 101 feat/ 930 930 930 930 930; cis 111 fix/ 930 930 930 930 930
publish_prs
run_retro --due
want "fix pull requests count for CI" 3 "retro: due: median CI time 15m30s of the last 10 code pull requests is above 15 min (retro.ciMinutes)"
# a spec pull request with a short CI time is left out: 5 later spec runs of 60 s would pull the median to 495 s
new_prs; cis 101 feat/ 930 930 930 930 930 930 930 930 930 930; cis 121 spec/ 60 60 60 60 60
publish_prs
run_retro --due
want "spec pull requests are left out" 3 "retro: due: median CI time 15m30s of the last 10 code pull requests is above 15 min (retro.ciMinutes)"
# only the latest 10 count: 5 old slow ones before 10 fast ones
new_prs
for i in 1 2 3 4 5; do addpr $((300 + i)) "feat/$((300 + i))-old" "$(ledger_stamp $((E0 - 86400 + i * 60)))" - 3000; done
cis 101 feat/ 600 600 600 600 600 600 600 600 600 600
publish_prs
run_retro --due
want "the window is the latest 10" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time 10m00s of the last 10 code pull requests, limit 15 min"
# an entry with 0001-01-01T00:00:00Z stamps is ignored
new_prs; CIEXTRA=zero cis 101 feat/ 900 900 900 900 900 900 900 900 900 900
publish_prs
run_retro --due
want "a 0001 stamp is ignored" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time 15m00s of the last 10 code pull requests, limit 15 min"
# a pull request without any check run has no CI time and is not used
new_prs; cis 101 feat/ 930 930 930 930 930 930 930 930 930; addpr 120 feat/120-no-checks "$(ledger_stamp $((E0 + 200000)))" - -
publish_prs
run_retro --due
want "no check run, no CI time" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time not measured: 9 of 10 code pull requests with a CI time since $START"

echo "== turned off"
reset_ledger
new_prs; stories 101 20
for i in 1 2 3 4 5 6 7 8 9 10; do addpr $((400 + i)) "feat/$((400 + i))-slow" "$(ledger_stamp $((E0 + 90000 + i * 60)))" - 3000; done
publish_prs
retro_cfg 0 0
run_retro --due
want "both off" 0 "retro: off (retro.afterStories and retro.ciMinutes are 0)"
[ ! -s "$GH_LOG" ] || fail "both off: gh was called: $(cat "$GH_LOG")"
# one key off: its part says so and the other trigger decides
retro_cfg 0 15
run_retro --due
want "stories off, CI due" 3 "retro: due: median CI time 50m00s of the last 10 code pull requests is above 15 min (retro.ciMinutes)"
retro_cfg 0 100
run_retro --due
want "stories off, CI not due" 0 "retro: not due: stories off (retro.afterStories is 0); median CI time 50m00s of the last 10 code pull requests, limit 100 min"
new_prs; stories 101 20
publish_prs
retro_cfg 10 0
run_retro --due
want "CI off, stories due" 3 "retro: due: 20 stories merged since $START (retro.afterStories is 10)"
new_prs; stories 101 4
publish_prs
run_retro --due
want "CI off, stories not due" 0 "retro: not due: 4 of 10 stories merged since $START; CI time off (retro.ciMinutes is 0)"
# a bad value is a cannot-check
for spec in "afterStories|-1|-1|1000" "afterStories|1001|1001|1000" "ciMinutes|1441|1441|1440" "ciMinutes|-5|-5|1440"; do
  IFS='|' read -r key val shown max <<<"$spec"
  if [ "$key" = afterStories ]; then set_cfg "\"retro\": { \"afterStories\": $val, \"ciMinutes\": 15 }"; else set_cfg "\"retro\": { \"afterStories\": 10, \"ciMinutes\": $val }"; fi
  run_retro --due
  want_err "retro.$key $val" 2 "retro: cannot check: retro.$key must be a whole number from 0 to $max, got $shown"
  [ ! -s "$c/out.txt" ] || fail "retro.$key $val: output on standard output: $(cat "$c/out.txt")"
done
set_cfg '"retro": { "afterStories": "10", "ciMinutes": 15 }'
run_retro --due
[ "$code" = 2 ] || fail "a string afterStories: exit $code"
case "$(sed -n 1p "$c/err.txt")" in "retro: cannot check: retro.afterStories must be a whole number from 0 to 1000, got "*) ;; *) fail "a string afterStories: $(cat "$c/err.txt")" ;; esac
set_cfg '"retro": { "afterStories": 10, "ciMinutes": 1.5 }'
run_retro --due
[ "$code" = 2 ] || fail "a fractional ciMinutes: exit $code"
# no retro object: the defaults 10 and 15
set_cfg ""
reset_ledger; new_prs; stories 101 10; publish_prs
run_retro --due
want "defaults" 3 "retro: due: 10 stories merged since $START (retro.afterStories is 10)"
retro_cfg 10 15

echo "== union of sources"
# a story only in the ledger (301), one only in gh (302), one in both and twice in the ledger (303): 3 stories.
# Not counted: an earlier part without closing issues, a fix and a spec pull request, a free line of kind abandoned,
# a free line of a fix branch, and a free line without a merge
reset_ledger
free_line feat/301-ledger-only released 91 2026-11-12T01:00:00Z 301
free_line feat/303-both reaped 93 2026-11-12T03:00:00Z 303
free_line feat/303-both released 93 2026-11-12T03:00:00Z 303
free_line feat/403-dropped abandoned 94 2026-11-12T04:00:00Z 403
free_line fix/404-bug released 95 2026-11-12T05:00:00Z 404
new_prs
addpr 92 feat/302-gh-only 2026-11-12T02:00:00Z 302 -
addpr 93 feat/303-both 2026-11-12T03:00:00Z 303 -
addpr 96 feat/305-part-one 2026-11-12T06:00:00Z - -
addpr 97 fix/401-bug 2026-11-12T07:00:00Z 401 -
addpr 98 spec/402-spec 2026-11-12T08:00:00Z 402 -
publish_prs
set_cfg '"retro": { "afterStories": 3, "ciMinutes": 0 }'
run_retro --due
want "union of sources" 3 "retro: due: 3 stories merged since $START (retro.afterStories is 3)"
fake_gh_expect "union of sources" "$FIX/expected-gh-union.txt" || exit 1
set_cfg '"retro": { "afterStories": 4, "ciMinutes": 0 }'
run_retro --due
want "union of sources, 4" 0 "retro: not due: 3 of 4 stories merged since $START; CI time off (retro.ciMinutes is 0)"
# a ledger line of a story merged at or before the record is covered too
retro_line 2026-11-12T02:00:00Z code
set_cfg '"retro": { "afterStories": 1, "ciMinutes": 0 }'
run_retro --due
want "covered ledger lines" 3 "retro: due: 1 stories merged since 2026-11-12T02:00:00Z (retro.afterStories is 1)"
# a ledger that is not a file cannot be read
retro_cfg 10 15
rm -rf "$LEDGER"; mkdir -p "$LEDGER"
run_retro --due
[ "$code" = 2 ] || fail "an unreadable ledger: exit $code"
case "$(sed -n 1p "$c/err.txt")" in "retro: cannot check: "*) ;; *) fail "an unreadable ledger: $(cat "$c/err.txt")" ;; esac
rm -rf "$LEDGER"
# no ledger at all counts as empty
rm -rf "$c/wt"
new_prs; stories 101 10; publish_prs
run_retro --due
want "a missing ledger" 3 "retro: due: 10 stories merged since $START (retro.afterStories is 10)"

echo "== the failures of --due"
reset_ledger
GH_FAIL=1 run_retro --due
[ "$code" = 2 ] || fail "a failing gh: exit $code"
case "$(sed -n 1p "$c/err.txt")" in "retro: cannot check: "*) ;; *) fail "a failing gh: $(cat "$c/err.txt")" ;; esac
[ ! -s "$c/out.txt" ] || fail "a failing gh: output on standard output"
mkdir -p "$tmp/nogit"
(cd "$tmp/nogit" && GIT_CEILING_DIRECTORIES="$tmp" PATH="$tmp/bin:$PATH" bash "$R" --due) > "$c/out.txt" 2> "$c/err.txt"
code=$?
[ "$code" = 2 ] || fail "outside a checkout: exit $code"
case "$(sed -n 1p "$c/err.txt")" in "retro: cannot check: "*) ;; *) fail "outside a checkout: $(cat "$c/err.txt")" ;; esac
git init -q -b main "$tmp/noconfig"
(cd "$tmp/noconfig" && GIT_CEILING_DIRECTORIES="$tmp" PATH="$tmp/bin:$PATH" bash "$R" --due) > "$c/out.txt" 2> "$c/err.txt"
code=$?
[ "$code" = 2 ] || fail "no config: exit $code"
case "$(sed -n 1p "$c/err.txt")" in "retro: cannot check: "*) ;; *) fail "no config: $(cat "$c/err.txt")" ;; esac

echo "== record"
reset_ledger
new_prs; stories 101 10; publish_prs
run_retro --due
want "before the record" 3 "retro: due: 10 stories merged since $START (retro.afterStories is 10)"
rm -rf "$c/wt"   # .slots is created when it is missing
run_retro --record both --started "$S1" --filed 0
want "record both" 0 "retro: recorded the both retrospective started $S1"
[ "$(grep -c '' "$LEDGER")" = 1 ] || fail "record: $(grep -c '' "$LEDGER") lines, 1 expected"
rec=$(sed -n 1p "$LEDGER")
[ "$(printf '%s\n' "$rec" | awk -F'\t' '{ print NF }')" = 11 ] || fail "record: not 11 fields: $rec"
[ "$(printf '%s\n' "$rec" | awk -F'\t' '{ print $1 "|" $2 "|" $3 "|" $4 "|" $5 "|" $6 "|" $7 $8 $9 $10 $11 }')" = "retro|2027-01-15T08:00:00Z|$S1|both||0|" ] || fail "record: the line is [$rec]"
# stories merged after 2026-11-12 are after S1: move the record past them
run_retro --record both --started 2026-11-20T00:00:00Z --filed 0
run_retro --due
want "after a both record" 0 "retro: not due: 0 of 10 stories merged since 2026-11-20T00:00:00Z; median CI time not measured: 0 of 10 code pull requests with a CI time since 2026-11-20T00:00:00Z"
# a ci record leaves the count, a code record leaves the CI window
reset_ledger
run_retro --record ci --started 2026-11-20T00:00:00Z --filed 3 --epic 500
want "record ci" 0 "retro: recorded the ci retrospective started 2026-11-20T00:00:00Z"
rec=$(sed -n 1p "$LEDGER")
[ "$(printf '%s\n' "$rec" | awk -F'\t' '{ print NF ":" $4 ":" $5 ":" $6 }')" = "11:ci:500:3" ] || fail "record: the epic and the filed count are not in the line: $rec"
run_retro --due
want "a ci record leaves the count" 3 "retro: due: 10 stories merged since $START (retro.afterStories is 10)"
new_prs; cis 101 feat/ 930 930 930 930 930 930 930 930 930 930; publish_prs
run_retro --due
want "a ci record resets the CI window" 0 "retro: not due: 0 of 10 stories merged since $START; median CI time not measured: 0 of 10 code pull requests with a CI time since 2026-11-20T00:00:00Z"
reset_ledger
run_retro --record code --started 2026-11-20T00:00:00Z --filed 0
run_retro --due
want "a code record leaves the CI window" 3 "retro: due: median CI time 15m30s of the last 10 code pull requests is above 15 min (retro.ciMinutes)"
# the latest started of each scope decides
reset_ledger
retro_line 2026-11-30T00:00:00Z code
retro_line 2026-11-14T00:00:00Z code
retro_line 2026-11-25T00:00:00Z ci
new_prs; stories 101 10; publish_prs
run_retro --due
want "the latest code record decides" 0 "retro: not due: 0 of 10 stories merged since 2026-11-30T00:00:00Z; median CI time not measured: 0 of 10 code pull requests with a CI time since 2026-11-25T00:00:00Z"
# a malformed retro line is skipped, with one note
reset_ledger
retro_line "$S1" code
printf 'retro\t2026-11-13T00:00:00Z\tnot-a-stamp\tcode\t\t0\t\t\t\t\t\n' >> "$LEDGER"
printf 'retro\t2026-11-13T00:00:00Z\t2026-11-30T00:00:00Z\tbogus\t\t0\t\t\t\t\t\n' >> "$LEDGER"
new_prs; stories 101 10; publish_prs
run_retro --due
want "a malformed retro line" 3 "retro: due: 10 stories merged since $S1 (retro.afterStories is 10)"
[ "$(cat "$c/err.txt")" = "retro: skipped 2 malformed retro lines of $LEDGER" ] || fail "malformed lines: the note is [$(cat "$c/err.txt")]"
# stages.sh and history.sh print the same with and without a retro line
cp "$here/tests/fixtures/stages/ledger.tsv" "$LEDGER"
echo $(( $(ledger_epoch 2026-11-07T08:00:00Z) + 13700 )) > "$NIGHTMILL_CLOCK_FILE"
base_out() { (cd "$main" && PATH="$tmp/bin:$PATH" bash "$here/scripts/$1" "${@:2}") 2>&1; }
st_before=$(base_out stages.sh --last 5)
hi_before=$(base_out history.sh --from 2026-01-01 --to 2027-12-31 --json)
printf 'retro\t2026-11-07T09:00:00Z\t2026-11-07T08:30:00Z\tboth\t77\t2\t\t\t\t\t\n' >> "$LEDGER"
st_after=$(base_out stages.sh --last 5)
hi_after=$(base_out history.sh --from 2026-01-01 --to 2027-12-31 --json)
[ -n "$st_before" ] && [ "$st_before" = "$st_after" ] || fail "stages.sh --last 5 changed with a retro line"
[ -n "$hi_before" ] && [ "$hi_before" = "$hi_after" ] || fail "history.sh --json changed with a retro line"
echo 1800000000 > "$NIGHTMILL_CLOCK_FILE"

echo "== record: the usage errors"
reset_ledger
retro_cfg 10 15
for args in \
  "--record" \
  "--record bogus --started $S1 --filed 0" \
  "--record code --filed 0" \
  "--record code --started $S1" \
  "--record code --started 2026-11-10T00:00:00 --filed 0" \
  "--record code --started 2026-11-10 --filed 0" \
  "--record code --started 2026-11-10T00:00:00Z.x --filed 0" \
  "--record code --started 1970-01-01T00:00:00Z --filed 0" \
  "--record code --started 1969-12-31T23:59:59Z --filed 0" \
  "--record code --started $S1 --filed -1" \
  "--record code --started $S1 --filed 1000" \
  "--record code --started $S1 --filed x" \
  "--record code --started $S1 --filed 0 --epic 0" \
  "--record code --started $S1 --filed 0 --epic x" \
  "--record code --started $S1 --filed 0 --epic" \
  "--record code --started $S1 --filed 0 --bogus" \
  "--bogus"; do
  # shellcheck disable=SC2086
  run_retro $args
  [ "$code" = 2 ] || fail "retro.sh $args: exit $code, 2 expected"
  [ "$(cat "$c/err.txt")" = "$USAGE" ] || fail "retro.sh $args: standard error is [$(cat "$c/err.txt")]"
  [ ! -s "$c/out.txt" ] || fail "retro.sh $args: output on standard output"
  [ ! -s "$LEDGER" ] || fail "retro.sh $args: a line was written: $(cat "$LEDGER")"
done
# the largest filed count and epic are accepted
run_retro --record code --started "$S1" --filed 999 --epic 99999
want "filed 999" 0 "retro: recorded the code retrospective started $S1"
reset_ledger

echo "== record: a record that cannot be written"
rm -rf "$LEDGER"; mkdir -p "$LEDGER"
run_retro --record code --started "$S1" --filed 0
[ "$code" = 1 ] || fail "an unwritable record: exit $code, 1 expected"
cat "$c/out.txt" "$c/err.txt" > "$c/both.txt"
grep -q '^retro: the record was not written (.*)$' "$c/both.txt" || fail "an unwritable record: no 'retro: the record was not written (...)' line: $(cat "$c/both.txt")"
if grep -q 'slot:' "$c/both.txt"; then fail "an unwritable record: the slot: prefix of ledger_append's note is doubled: $(cat "$c/both.txt")"; fi
if grep -q 'recorded the' "$c/both.txt"; then fail "an unwritable record says it recorded: $(cat "$c/both.txt")"; fi
rm -rf "$LEDGER"

echo "== --ci"
reset_ledger
new_prs
addpr 103 feat/103-oldest 2026-11-12T01:00:00Z - 900
addpr 101 feat/101-newest 2026-11-12T03:00:00Z - 600
addpr 102 fix/102-middle 2026-11-12T02:00:00Z - 720
addpr 104 spec/104-spec 2026-11-12T04:00:00Z - 60
addpr 105 feat/105-no-checks 2026-11-12T05:00:00Z - -
publish_prs
# a ci record after every merge: --ci does not apply the window's since
retro_line 2026-11-30T00:00:00Z ci
run_retro --ci
[ "$code" = 0 ] || fail "--ci: exit $code: $(cat "$c/err.txt")"
want_ci="ci: #101 feat/101-newest merged 2026-11-12T03:00:00Z: 10m00s (tests 8m30s, lint 8m20s)
ci: #102 fix/102-middle merged 2026-11-12T02:00:00Z: 12m00s (tests 10m30s, lint 10m20s)
ci: #103 feat/103-oldest merged 2026-11-12T01:00:00Z: 15m00s (tests 13m30s, lint 13m20s)
ci: median 12m00s of 3 code pull requests"
[ "$(cat "$c/out.txt")" = "$want_ci" ] || fail "--ci: the output is
$(cat "$c/out.txt")
want
$want_ci"
new_prs; addpr 105 feat/105-no-checks 2026-11-12T05:00:00Z - -; publish_prs
run_retro --ci
want "--ci without data" 0 "ci: no code pull request with a CI time"
# at most the 10 latest
new_prs; cis 101 feat/ 600 600 600 600 600 600 600 600 600 600 600 600; publish_prs
run_retro --ci
[ "$(grep -c '^ci: #' "$c/out.txt")" = 10 ] || fail "--ci: not 10 pull request lines: $(cat "$c/out.txt")"
grep -qx 'ci: median 10m00s of 10 code pull requests' "$c/out.txt" || fail "--ci: the median line: $(tail -n 1 "$c/out.txt")"
GH_FAIL=1 run_retro --ci
[ "$code" = 2 ] || fail "--ci with a failing gh: exit $code"

echo "SMOKE-RETRO OK"
