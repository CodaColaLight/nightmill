#!/usr/bin/env bash
# tests/smoke-retro.sh - scripts/retro.sh against a throwaway project, a fake gh and a fixture ledger (iteration 100,
# #387, docs/specs/iteration-100-retrospective.md, "Tests"; part 1: due detection, its keys, the record, --ci).
# The fake gh sources tests/fake-gh.sh, logs every call and answers `pr list` from a listing the test writes; the
# ledger is <worktrees.root>/.slots/ledger.tsv; the clock is NIGHTMILL_CLOCK_FILE. Needs bash and awk, no jq, no
# network. Cases (named as the spec names them): due by count, not due, due by CI time, turned off, union of sources,
# record, plus --ci (and --ci busy time), the usage errors and the failures of --due. Part 2 (--file): stop words agree, not concrete, not in
# the form, duplicate, nothing new, files, the statuses read back, a failing create, the pause and the kill switch.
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
# ev_check <case> <events.tsv> <ledger.tsv> (iteration 157, part 2): every event has 14 fields, the version 2 and a run, and its
# ledger form (kind, stamp, fields 6 to 14) is a line of the ledger
ev_check() {
  local f=$2 l=$3 forms bad
  [ -s "$f" ] || fail "$1: $f was not written (every writer appends through scripts/event.sh)"
  forms=$(mktemp "${TMPDIR:-/tmp}/ev-forms.XXXXXX")
  awk -F'\t' -v OFS='\t' '{ if (NF != 14 || $1 != "2" || $4 == "") { print "bad line: " $0; exit 1 } s = $2 OFS $3; for (i = 6; i <= 14; i++) s = s OFS $i; print s }' "$f" > "$forms" ||
    { bad=$(head -n 1 "$forms"); rm -f "$forms"; fail "$1: $f holds a line that is not an event of version 2: $bad"; }
  bad=$(grep -vxFf "$l" "$forms" | head -n 1 || true)
  rm -f "$forms"
  [ -z "$bad" ] || fail "$1: the event [$bad] has no twin line in $l"
}
unset NIGHTMILL_RUN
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
# iteration 157 (#735): --record goes through scripts/event.sh: the event of the version 2 beside the line, no issue
ev_check "record event" "$c/wt/.slots/events.tsv" "$LEDGER"
[ "$(grep -c '' "$c/wt/.slots/events.tsv")" = 1 ] || fail "record event: $(grep -c '' "$c/wt/.slots/events.tsv") events, 1 expected"
[ "$(awk -F'\t' '{ print $2 "|" $4 "|" $5 }' "$c/wt/.slots/events.tsv")" = "retro|interactive|" ] || fail "record event: kind, run and issue are $(awk -F'\t' '{ print $2 "|" $4 "|" $5 }' "$c/wt/.slots/events.tsv")"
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
# --ci busy time: an idle gap between check runs counts zero, a check that did not run is not named
reset_ledger
cp "$FIX/ci-idle-gap.json" "$GH_PRS"
retro_line 2026-11-30T00:00:00Z ci
run_retro --ci
[ "$code" = 0 ] || fail "--ci busy time: exit $code: $(cat "$c/err.txt")"
want_busy="ci: #110 feat/110-idle-gap merged 2026-11-12T06:00:00Z: 13m00s (tests 10m00s, lint 2m00s, build 2m00s, validate 20s)
ci: median 13m00s of 1 code pull requests"
[ "$(cat "$c/out.txt")" = "$want_busy" ] || fail "--ci busy time: the output is
$(cat "$c/out.txt")
want
$want_busy"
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

# =====================================================================================================================
# part 2: retro.sh --file (decisions 8 to 12): the form, the concrete-finding rule, the duplicate search, the filing
# =====================================================================================================================
SKILL="$here/skills/story/SKILL.md"
AWKF="$here/scripts/lib/retro.awk"

echo "== stop words agree"
# the 53 words of /story's key-word rule and the string of lib/retro.awk are the same list, word for word
skill_words=$(tr '\n' ' ' < "$SKILL" | sed -n 's/.*these 53 stop words are dropped: `\([^`]*\)`.*/\1/p')
set -f; set -- $skill_words; set +f
[ $# = 53 ] || fail "stop words agree: skills/story/SKILL.md lists $# stop words, 53 expected"
skill_words="$*"
set -- ""
found=""
while IFS= read -r lit; do
  set -f; set -- $lit; set +f
  if [ "$*" = "$skill_words" ]; then found=1; fi
done < <(grep -o '"[a-z ]*"' "$AWKF" | tr -d '"')
[ -n "$found" ] || fail "stop words agree: scripts/lib/retro.awk holds no string equal to the 53 stop words of skills/story/SKILL.md ($skill_words)"
set -- ""
# the s rule examples of the skill stay the ones the title search below is checked with
grep -q '`looks` becomes `look`, `issues` becomes `issue`, `class` stays' "$SKILL" || fail "stop words agree: the s-rule examples of skills/story/SKILL.md changed"

# --- the project for filing: labels that differ from the defaults, areas, invariants, a manual check text ---
FILE_INV='["Generic", "Bash only"]'
STARTED=$(ledger_stamp 1800000000) # the fake clock's now: the gate (--started) reads it, so a run that has just begun files
file_cfg() { # file_cfg [status field] [extra members after worktrees]
  local sf=${1:-Status} extra=${2:-}
  mkdir -p "$main/.claude" "$main/scripts"
  [ -f "$main/README.md" ] || printf '# widgets\n' > "$main/README.md"
  [ -f "$main/scripts/slot.sh" ] || printf '#!/bin/sh\n%s\n' 1 2 3 4 5 6 7 8 9 10 11 12 > "$main/scripts/slot.sh"
  cat > "$main/.claude/nightmill.json" <<CFG
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "board": { "statusField": "$sf" },
  "labels": { "epic": "kind:epic", "story": "kind:story", "needsSpec": "wants-spec", "areaPrefix": "area/" },
  "areas": ["scripts", "docs", "tests"],
  "invariants": $FILE_INV,
  "verification": { "check": "true", "manualCheckText": "Open it and look." },
  "worktrees": { "root": "../wt", "slots": 2 }${extra:+,
  $extra}
}
CFG
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2>/dev/null
  git -C "$main" remote set-head origin main >/dev/null 2>&1
  git -C "$main" fetch -q origin
}

# --- a fake gh that files: issue list answers $GH_ISSUES, issue create numbers from $GH_FIRST and keeps each body ---
mkdir -p "$tmp/bin2"
cat > "$tmp/bin2/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
case "${1:-} ${2:-}" in
  "issue list")
    if [ -n "${GH_FAIL_SEARCH:-}" ]; then echo "HTTP 401: bad credentials" >&2; echo "second line" >&2; exit 1; fi
    cat "$GH_ISSUES"; exit 0 ;;
  "issue create")
    k=$(( $(cat "$CAP/creates" 2>/dev/null || echo 0) + 1 )); echo "$k" > "$CAP/creates"
    if [ "${GH_FAIL_CREATE:-}" = "$k" ]; then echo "HTTP 422: nope" >&2; echo "second line" >&2; exit 1; fi
    n=$(( GH_FIRST + k - 1 ))
    title=""; label=""; body=""; repo=""
    shift 2
    while [ $# -gt 0 ]; do
      case "$1" in
        --title) title=$2; shift ;;
        --label) label=$2; shift ;;
        --body-file) body=$2; shift ;;
        --repo) repo=$2; shift ;;
      esac
      shift
    done
    [ -f "$body" ] && cp "$body" "$CAP/body-$n.md"
    printf '%s\t%s\t%s\t%s\n' "$n" "$title" "$label" "$repo" >> "$CAP/created.tsv"
    echo "https://github.com/${repo:-acme/widgets}/issues/$n"
    exit 0 ;;
  "issue view")
    echo "NODE_$3"; exit 0 ;;
  "api graphql")
    case "$*" in
      *addSubIssue*)
        if [ -n "${GH_FAIL_ATTACH:-}" ]; then echo "HTTP 403: no access" >&2; echo "second line" >&2; exit 1; fi
        echo '{"data":{"addSubIssue":{"issue":{"number":1}}}}'; exit 0 ;;
    esac
    echo '{"data":{"repositoryOwner":{"projectV2":{"items":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}'
    exit 0 ;;
  "project item-add")
    if [ -n "${GH_FAIL_ADD:-}" ]; then echo "HTTP 403: no board" >&2; echo "second line" >&2; exit 1; fi
    echo '{}'; exit 0 ;;
  "project item-list")
    if [ -n "${GH_FAIL_LIST:-}" ]; then echo "HTTP 502: bad gateway" >&2; exit 1; fi
    cat "$GH_ITEMS"; exit 0 ;;
esac
echo "fake gh: unexpected call: $*" >&2
exit 1
GH
chmod +x "$tmp/bin2/gh"
export GH_ISSUES="$c/issues.json" GH_ITEMS="$c/items.json" GH_FIRST=500 CAP="$c/cap"
cp "$FIX/issues-similar.json" "$GH_ISSUES"

# items_json <status key> <number:status | number:->...: a project item list; "-" is an item with no status
items_json() {
  local key=$1 first=1 spec n st
  shift
  printf '{"items":['
  for spec in "$@"; do
    n=${spec%%:*}; st=${spec#*:}
    if [ "$first" = 1 ]; then first=0; else printf ','; fi
    printf '{"content":{"number":%s,"title":"t%s","type":"Issue"},"id":"PVTI_%s"' "$n" "$n" "$n"
    [ "$st" = - ] || printf ',"%s":"%s"' "$key" "$st"
    [ "$key" = status ] || printf ',"status":"Done"'
    printf '}'
  done
  printf '],"totalCount":%s}\n' "$#"
}
items_json status 500:Backlog 501:Backlog 502:Backlog > "$GH_ITEMS"

# run_file <findings file> <scope> <started> [more arguments]: out.txt, err.txt, both.txt, $code; the gh calls in $GH_LOG
run_file() {
  local f=$1 s=$2 st=$3
  shift 3
  rm -rf "$CAP"; mkdir -p "$CAP"; : > "$CAP/created.tsv"
  : > "$GH_LOG"
  (cd "$main" && PATH="$tmp/bin2:$PATH" bash "$R" --file "$f" --scope "$s" --started "$st" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  cat "$c/out.txt" "$c/err.txt" > "$c/both.txt"
}
has_line() { grep -Fxq -- "$1" "$c/both.txt"; }
need_line() { has_line "$2" || fail "$1: the line [$2] is missing: $(cat "$c/both.txt")"; }
no_create() { ! grep -q '^issue create' "$GH_LOG" || fail "$1: gh issue create was called: $(cat "$GH_LOG")"; }
no_filing_calls() {
  no_create "$1"
  if grep -qE '^(project item-add|issue view|api graphql)' "$GH_LOG"; then fail "$1: a filing call was made: $(cat "$GH_LOG")"; fi
}
no_record() { [ ! -s "$LEDGER" ] || fail "$1: a record was written: $(cat "$LEDGER")"; }
want_record() { # want_record <name> <scope> <started> <epic> <filed>
  [ -f "$LEDGER" ] || fail "$1: no ledger"
  [ "$(grep -c '' "$LEDGER")" = 1 ] || fail "$1: $(grep -c '' "$LEDGER") ledger lines, 1 expected: $(cat "$LEDGER")"
  local rec
  rec=$(sed -n 1p "$LEDGER")
  [ "$(printf '%s\n' "$rec" | awk -F'\t' '{ print NF "|" $1 "|" $2 "|" $3 "|" $4 "|" $5 "|" $6 "|" $7 $8 $9 $10 $11 }')" = "11|retro|2027-01-15T08:00:00Z|$3|$2|$4|$5|" ] || fail "$1: the record is [$rec]"
}
# section <file> <heading>: the lines under "### <heading>" up to the next heading, blank lines at both ends removed
section() {
  awk -v h="### $2" '$0 == h { on = 1; next } /^### / { on = 0 } on { l[++n] = $0 } END { s = 1; while (s <= n && l[s] == "") s++; e = n; while (e >= s && l[e] == "") e--; for (i = s; i <= e; i++) print l[i] }' "$1"
}
want_section() { # want_section <name> <file> <heading> <expected text>
  [ "$(section "$2" "$3")" = "$4" ] || fail "$1: the section '$3' of $2 is
[$(section "$2" "$3")]
want
[$4]"
}
# findings file builders
fhead() { printf 'Retro: findings\nFindings: %s\n' "$1" > "$c/f.txt"; }
fnd() { # fnd <title> <area> <context> <goal> <evidence> [criterion]...
  local t=$1 a=$2 cx=$3 g=$4 e=$5 k
  shift 5
  {
    printf 'Finding:%s\nArea:%s\nContext:%s\nGoal:%s\n' "${t:+ $t}" "${a:+ $a}" "${cx:+ $cx}" "${g:+ $g}"
    for k in "$@"; do printf 'Criterion:%s\n' "${k:+ $k}"; done
    printf 'Evidence: %s\n' "$e"
  } >> "$c/f.txt"
}
GOOD_C='`bash tests/smoke-x.sh` passes'
# not_filed <name> <title> <reason>: the finding of $c/f.txt is dropped with that line, nothing is filed, filed 0 recorded
not_filed() {
  run_file "$c/f.txt" code "$STARTED"
  [ "$code" = 0 ] || fail "$1: exit $code, 0 expected: $(cat "$c/both.txt")"
  need_line "$1" "retro: not filed: \"$2\": $3"
  need_line "$1" "retro: no new finding; nothing filed"
  no_filing_calls "$1"
  want_record "$1" code "$STARTED" "" 0
}

file_cfg
reset_ledger

echo "== --file: the usage errors"
printf 'Retro: no findings\nFindings: 0\n' > "$c/none.txt"
for args in \
  "--file" \
  "--file $c/none.txt" \
  "--file $c/none.txt --scope code" \
  "--file $c/none.txt --started $STARTED" \
  "--file $c/none.txt --scope bogus --started $STARTED" \
  "--file $c/none.txt --scope code --started 2026-11-20T08:00:00" \
  "--file $c/none.txt --scope code --started 2026-13-45T00:00:00Z" \
  "--file $c/none.txt --scope code --started 2026-11-20" \
  "--file $c/none.txt --scope code --started 1970-01-01T00:00:00Z" \
  "--file $c/none.txt --scope code --started 1969-12-31T23:59:59Z" \
  "--file $c/none.txt --scope code --started $STARTED --scope ci" \
  "--file $c/none.txt --scope code --started $STARTED --started $STARTED" \
  "--file $c/none.txt --scope code --started $STARTED --bogus" \
  "--file $c/none.txt --scope code --started $STARTED --filed 0"; do
  # shellcheck disable=SC2086
  run_retro $args
  [ "$code" = 2 ] || fail "retro.sh $args: exit $code, 2 expected"
  [ "$(cat "$c/err.txt")" = "$USAGE" ] || fail "retro.sh $args: standard error is [$(cat "$c/err.txt")]"
  [ ! -s "$c/out.txt" ] || fail "retro.sh $args: output on standard output"
  [ ! -s "$GH_LOG" ] || fail "retro.sh $args called gh"
  no_record "retro.sh $args"
done

echo "== not concrete"
# every reason of decision 9 has one finding that prints its exact line; no create, filed 0 recorded
long=$(printf 'x%.0s' $(seq 1 101))
reset_ledger; fhead 1; fnd "$long" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
not_filed "title over 100 characters" "$long" "the title is empty or longer than 100 characters"
reset_ledger; fhead 1; fnd "Mapped area is wrong" kitchen "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
not_filed "area outside areas" "Mapped area is wrong" "area kitchen is not one of areas"
reset_ledger; fhead 1; fnd "Context stays empty" scripts "" "A goal." scripts/slot.sh:1 "$GOOD_C"
not_filed "no context" "Context stays empty" "no context"
reset_ledger; fhead 1; fnd "Goal stays empty" scripts "why" "" scripts/slot.sh:1 "$GOOD_C"
not_filed "no goal" "Goal stays empty" "no goal"
reset_ledger; fhead 1; fnd "Criterion stays empty" scripts "why" "A goal." scripts/slot.sh:1 ""
not_filed "no acceptance criterion" "Criterion stays empty" "no acceptance criterion"
reset_ledger; fhead 1; fnd "Criterion names nothing" scripts "why" "A goal." scripts/slot.sh:1 "it works well"
not_filed "a criterion names nothing testable" "Criterion names nothing" "a criterion names nothing testable: it works well"
reset_ledger; fhead 1; fnd "Criterion holds a number" scripts "why" "A goal." scripts/slot.sh:1 '`make check` passes in 3 steps'
not_filed "a number in a criterion" "Criterion holds a number" 'a number in a criterion: `make check` passes in 3 steps'
# a digit inside backticks is fine
reset_ledger; fhead 1; fnd "Digit in backticks is fine" scripts "why" "A goal." scripts/slot.sh:1 '`bash tests/smoke-x.sh` passes'
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "a digit in backticks: exit $code: $(cat "$c/both.txt")"
grep -q 'Digit in backticks is fine' "$CAP/created.tsv" || fail "a digit in backticks: the finding was not filed"
for ev in scripts/nothere.sh:5 ../outside.sh:1 /etc/passwd:1 README.md:0; do
  reset_ledger; fhead 1; fnd "Evidence $ev is bad" scripts "why" "A goal." "$ev" "$GOOD_C"
  not_filed "bad evidence $ev" "Evidence $ev is bad" "the evidence $ev does not exist"
done
# one bad finding does not stop a good one from being filed
reset_ledger; fhead 2
fnd "Mapped area is wrong" kitchen "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
fnd "Docs index lists a removed page" docs "why" "A goal." README.md:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "a good and a bad finding: exit $code: $(cat "$c/both.txt")"
need_line "a good and a bad finding" 'retro: not filed: "Mapped area is wrong": area kitchen is not one of areas'
[ "$(grep -c '' "$CAP/created.tsv")" = 2 ] || fail "a good and a bad finding: not an epic and one story: $(cat "$CAP/created.tsv")"
want_record "a good and a bad finding" code "$STARTED" 500 1
# the 10 finding limit: the 11th is dropped, the first 10 are filed
reset_ledger; fhead 11
set -- wombat:amber quokka:brisk lemur:cobalt ocelot:dusky badger:ember marmot:frosty gecko:gilded heron:hazel newt:ivory otter:jade puffin:khaki
for pair in "$@"; do
  w=${pair%%:*}; a=${pair#*:}
  w="$(printf '%s' "${w:0:1}" | tr '[:lower:]' '[:upper:]')${w:1}"
  fnd "$w $a" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
done
set -- ""
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "11 findings: exit $code: $(cat "$c/both.txt")"
need_line "11 findings" 'retro: not filed: "Puffin khaki": over the limit of 10 findings per retrospective'
[ "$(grep -c '' "$CAP/created.tsv")" = 11 ] || fail "11 findings: an epic and 10 stories expected: $(cat "$CAP/created.tsv")"
want_record "11 findings" code "$STARTED" 500 10

echo "== not in the form"
# exit 2, the form error on standard error, nothing filed and nothing recorded
form_error() { # form_error <name>: $c/f.txt
  reset_ledger
  run_file "$c/f.txt" code "$STARTED"
  [ "$code" = 2 ] || fail "$1: exit $code, 2 expected: $(cat "$c/both.txt")"
  case "$(sed -n 1p "$c/err.txt")" in "retro: the findings are not in the form: "*) ;; *) fail "$1: standard error starts with [$(sed -n 1p "$c/err.txt")]" ;; esac
  no_filing_calls "$1"
  no_record "$1"
}
fhead 2; fnd "Docs index lists a removed page" docs "why" "A goal." README.md:1 "$GOOD_C"
form_error "Findings: 2 with one finding"
fhead 1; printf 'Finding: Docs index lists a removed page\nContext: why\nArea: docs\nGoal: A goal.\nCriterion: %s\nEvidence: README.md:1\n' "$GOOD_C" >> "$c/f.txt"
form_error "a field out of order"
printf 'Finding: Docs index lists a removed page\nArea: docs\nContext: why\nGoal: A goal.\nCriterion: %s\nEvidence: README.md:1\n' "$GOOD_C" > "$c/f.txt"
form_error "no Retro line"
printf 'Retro: no findings\nFindings: 1\n' > "$c/f.txt"
form_error "no findings with a count of 1"
printf 'Retro: no findings\nFindings: 0\nFinding: Docs index lists a removed page\n' > "$c/f.txt"
form_error "something after no findings"
fhead 1; fnd "Docs index lists a removed page" docs "why" "A goal." README.md:1 "$GOOD_C"
printf 'Notes: an extra line\n' >> "$c/f.txt"
form_error "an unknown line"
fhead 1; printf 'Finding: Docs index lists a removed page\nArea: docs\nContext: why\nGoal: A goal.\nEvidence: README.md:1\nCriterion: %s\n' "$GOOD_C" >> "$c/f.txt"
form_error "a criterion after the evidence"
fhead 1; printf 'Finding: Docs index lists a removed page\nArea: docs\nContext: why\nGoal: A goal.\nCriterion: %s\n' "$GOOD_C" >> "$c/f.txt"
form_error "no evidence"
# the block starts at the last line that begins with Retro: ; the text before it, an earlier Retro: line too, is ignored
reset_ledger
printf 'My notes.\nRetro: findings\nFindings: 5\nnot a finding\n\nRetro: no findings\nFindings: 0\n\n' > "$c/f.txt"
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "the last Retro line: exit $code: $(cat "$c/both.txt")"
need_line "the last Retro line" "retro: no new finding; nothing filed"
want_record "the last Retro line" code "$STARTED" "" 0

echo "== duplicate"
# a title that shares the key words of a fixture issue is not filed; a title that shares one word is
reset_ledger; fhead 4
fnd "Stale lock files remain after a crash" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
fnd "Parser error unrelated to anything" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
fnd "Cleanup script skips hidden directories" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
fnd "Cleanup script skips hidden directories entirely" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "duplicate: exit $code: $(cat "$c/both.txt")"
need_line "duplicate" 'retro: not filed: "Stale lock files remain after a crash": similar to #41 [Story] Stale lock files remain after a crash'
need_line "duplicate, a closed issue of another label" 'retro: not filed: "Parser error unrelated to anything": similar to #42 [Bug] Unrelated parser error'
need_line "duplicate of a finding of the same run" 'retro: not filed: "Cleanup script skips hidden directories entirely": similar to the finding "Cleanup script skips hidden directories"'
[ "$(grep -c '' "$CAP/created.tsv")" = 2 ] || fail "duplicate: an epic and one story expected: $(cat "$CAP/created.tsv")"
grep -q '^501	\[Story\] Cleanup script skips hidden directories	' "$CAP/created.tsv" || fail "duplicate: the first of the two similar findings was not filed: $(cat "$CAP/created.tsv")"
want_record "duplicate" code "$STARTED" 500 1
# the search is /story's: the first 8 key words, each as written and in its other form, joined with OR, in:title
q='cleanup OR cleanups OR script OR scripts OR skips OR skip OR hidden OR hiddens OR directories OR directorie in:title'
search_line() { grep -F "issue list" "$GH_LOG" | grep -F -- "--state all --search \"$1\" --limit 100 --json number,title,state,stateReason,labels,url"; }
search_line "$q" > /dev/null || fail "the search command: [$q] is not in the log: $(cat "$GH_LOG")"
# every search runs before the first issue is created
last_search=$(grep -n '^issue list' "$GH_LOG" | tail -n 1 | cut -d: -f1)
first_create=$(grep -n '^issue create' "$GH_LOG" | head -n 1 | cut -d: -f1)
[ -n "$last_search" ] && [ -n "$first_create" ] && [ "$last_search" -lt "$first_create" ] || fail "a search ran after the first create: $(cat "$GH_LOG")"
# the s rule of /story: looks -> look, issues -> issue, class stays (and gets an s added); the stop words are dropped
reset_ledger; fhead 1; fnd "The looks, issues and class" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
search_line "looks OR look OR issues OR issue OR class OR classs in:title" > /dev/null || fail "the s rule: no search for looks, issues and class: $(cat "$GH_LOG")"
# only the first 8 key words are searched
reset_ledger; fhead 1; fnd "Alpha bravo charlie delta echo foxtrot golf hotel india juliet" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
search_line "alpha OR alphas OR bravo OR bravos OR charlie OR charlies OR delta OR deltas OR echo OR echos OR foxtrot OR foxtrots OR golf OR golfs OR hotel OR hotels in:title" > /dev/null || fail "the 8 word limit: $(cat "$GH_LOG")"
# a title of stop words only has no key word and is not searched
reset_ledger; fhead 1; fnd "The story and the bug" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
need_line "no key word" 'retro: not filed: "The story and the bug": no key word in the title'
if grep -q '^issue list' "$GH_LOG"; then fail "no key word: a title without a key word was searched: $(cat "$GH_LOG")"; fi
no_create "no key word"
# a search that returns 100 issues prints the limit line and goes on
awk 'BEGIN { printf "["; for (i = 1; i <= 100; i++) { if (i > 1) printf ","; printf "{\"number\":%d,\"title\":\"[Story] Zzz%d qqq%d\",\"state\":\"OPEN\",\"stateReason\":\"\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/issues/%d\"}", i, i, i, i } print "]" }' > "$GH_ISSUES"
reset_ledger; fhead 1; fnd "Docs index lists a removed page" docs "why" "A goal." README.md:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "100 issues: exit $code: $(cat "$c/both.txt")"
need_line "100 issues" "The search hit its limit of 100 issues: older issues may not have been checked."
[ "$(grep -c '' "$CAP/created.tsv")" = 2 ] || fail "100 issues: the finding was not filed: $(cat "$CAP/created.tsv")"
cp "$FIX/issues-similar.json" "$GH_ISSUES"
# a failing search: exit 1, no create, no record
reset_ledger; fhead 1; fnd "Docs index lists a removed page" docs "why" "A goal." README.md:1 "$GOOD_C"
GH_FAIL_SEARCH=1 run_file "$c/f.txt" code "$STARTED"
[ "$code" = 1 ] || fail "a failing search: exit $code: $(cat "$c/both.txt")"
need_line "a failing search" "retro: the search for existing issues failed: HTTP 401: bad credentials; nothing was filed"
no_filing_calls "a failing search"
no_record "a failing search"

echo "== duplicate: the shared-words rule and the same-title rule of /story"
# fixture issues: #61 Alpha bravo xylophone, #62 Foxtrot golf mango, #63 Kilo lima mike papa, #64 Quasar, #65 Nebula survey drift
cp "$FIX/issues-similar-rule.json" "$GH_ISSUES"
reset_ledger; fhead 5
# (a) 2 shared words of 5 key words (half rounded up is 3): not similar, filed
fnd "Alpha bravo charlie delta echo" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
# (b) 2 shared words of 4 (half is 2): similar; 3 shared of 5 (half rounded up is 3): similar
fnd "Foxtrot golf hotel india" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
fnd "Kilo lima mike november oscar" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
# (c) one key word, the same title as #64: similar
fnd "Quasar" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
# (d) one key word shared with #65, a different title: not similar, filed
fnd "Nebula" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "similar rule: exit $code: $(cat "$c/both.txt")"
need_line "similar rule, half of the key words" 'retro: not filed: "Foxtrot golf hotel india": similar to #62 [Story] Foxtrot golf mango'
need_line "similar rule, half rounded up" 'retro: not filed: "Kilo lima mike november oscar": similar to #63 [Story] Kilo lima mike papa'
need_line "similar rule, same title of one key word" 'retro: not filed: "Quasar": similar to #64 [Story] Quasar'
if grep -q '^retro: not filed: "Alpha bravo charlie delta echo"' "$c/both.txt"; then fail "similar rule: 2 shared words of 5 key words were taken as similar: $(cat "$c/both.txt")"; fi
if grep -q '^retro: not filed: "Nebula"' "$c/both.txt"; then fail "similar rule: one shared word of one key word was taken as similar: $(cat "$c/both.txt")"; fi
[ "$(grep -c '' "$CAP/created.tsv")" = 3 ] || fail "similar rule: an epic and 2 stories expected: $(cat "$CAP/created.tsv")"
grep -q '^501	\[Story\] Alpha bravo charlie delta echo	' "$CAP/created.tsv" || fail "similar rule: (a) was not filed: $(cat "$CAP/created.tsv")"
grep -q '^502	\[Story\] Nebula	' "$CAP/created.tsv" || fail "similar rule: (d) was not filed: $(cat "$CAP/created.tsv")"
want_record "similar rule" code "$STARTED" 500 2
cp "$FIX/issues-similar.json" "$GH_ISSUES"

echo "== not concrete: an area that is empty or holds a comma, with areas unset"
# gh issue create --label splits on commas: an area must never reach the label list, whatever areas says
# (areas is absent from the config; the schema allows that)
noareas=$(grep -v '^  "areas":' "$main/.claude/nightmill.json")
printf '%s\n' "$noareas" > "$main/.claude/nightmill.json.new" && mv "$main/.claude/nightmill.json.new" "$main/.claude/nightmill.json"
git -C "$main" add -A
git -C "$main" commit -q --allow-empty -m "config without areas"
git -C "$main" push -q origin main 2>/dev/null
git -C "$main" fetch -q origin
if grep -q '"areas"' "$main/.claude/nightmill.json"; then fail "the area cases: areas is still in the config"; fi
for spec in "Comma in the area|scripts,approved" "Empty area|"; do
  t=${spec%%|*}; ar=${spec#*|}
  reset_ledger; fhead 1; fnd "$t" "$ar" "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
  run_file "$c/f.txt" code "$STARTED"
  [ "$code" = 0 ] || fail "$t: exit $code: $(cat "$c/both.txt")"
  nl=$(grep -F "retro: not filed: \"$t\": " "$c/both.txt")
  [ -n "$nl" ] || fail "$t: no 'retro: not filed: \"$t\": <reason>' line: $(cat "$c/both.txt")"
  case "$nl" in *[Aa]rea*) ;; *) fail "$t: the reason does not name the area: $nl" ;; esac
  need_line "$t" "retro: no new finding; nothing filed"
  no_filing_calls "$t"
  if [ -s "$CAP/created.tsv" ]; then fail "$t: an issue was created: $(cat "$CAP/created.tsv")"; fi
  if grep -qi 'approved' "$GH_LOG"; then fail "$t: the log names approved: $(cat "$GH_LOG")"; fi
  want_record "$t" code "$STARTED" "" 0
done
file_cfg

echo "== nothing new"
# every finding is similar to a fixture issue: searches, no create, no item-add, no addSubIssue, filed 0 and no epic
reset_ledger; fhead 2
fnd "Stale lock files remain after a crash" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
fnd "Parser error unrelated to anything" scripts "why" "A goal." scripts/slot.sh:1 "$GOOD_C"
run_file "$c/f.txt" code "$STARTED"
[ "$code" = 0 ] || fail "nothing new: exit $code: $(cat "$c/both.txt")"
need_line "nothing new" "retro: no new finding; nothing filed"
grep -q '^issue list' "$GH_LOG" || fail "nothing new: no search was made"
no_filing_calls "nothing new"
if grep -qE 'item-add|addSubIssue|item-edit' "$GH_LOG"; then fail "nothing new: a filing call was made: $(cat "$GH_LOG")"; fi
want_record "nothing new" code "$STARTED" "" 0
# a block of no findings gives the same output
reset_ledger
run_file "$c/none.txt" code "$STARTED"
[ "$code" = 0 ] || fail "no findings: exit $code: $(cat "$c/both.txt")"
need_line "no findings" "retro: no new finding; nothing filed"
no_filing_calls "no findings"
want_record "no findings" code "$STARTED" "" 0
# the record that cannot be written does not double the slot: prefix of ledger_append's note
rm -rf "$LEDGER"; mkdir -p "$LEDGER"
run_file "$c/none.txt" code "$STARTED"
[ "$code" = 1 ] || fail "an unwritable record after --file: exit $code, 1 expected: $(cat "$c/both.txt")"
grep -q '^retro: the record was not written (.*)$' "$c/both.txt" || fail "an unwritable record after --file: no 'retro: the record was not written (...)' line: $(cat "$c/both.txt")"
if grep -q 'slot:' "$c/both.txt"; then fail "an unwritable record after --file: the slot: prefix is doubled: $(cat "$c/both.txt")"; fi
rm -rf "$LEDGER"

echo "== files"
# two new findings: one epic, two stories, two sub-issue links, three board adds, no status set
reset_ledger
items_json status 500:Backlog 501:Backlog 502:Backlog > "$GH_ITEMS"
run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 0 ] || fail "files: exit $code: $(cat "$c/both.txt")"
[ "$(grep -c '' "$CAP/created.tsv")" = 3 ] || fail "files: not 3 issues created: $(cat "$CAP/created.tsv")"
[ "$(sed -n 1p "$CAP/created.tsv")" = "500	[Epic] Retrospective 2027-01-15: code review	kind:epic	acme/widgets" ] || fail "files: the epic is [$(sed -n 1p "$CAP/created.tsv")]"
[ "$(sed -n 2p "$CAP/created.tsv")" = "501	[Story] Cleanup script skips hidden directories	kind:story,wants-spec,area/scripts	acme/widgets" ] || fail "files: the first story is [$(sed -n 2p "$CAP/created.tsv")]"
[ "$(sed -n 3p "$CAP/created.tsv")" = "502	[Story] Docs index lists a removed page	kind:story,wants-spec,area/docs	acme/widgets" ] || fail "files: the second story is [$(sed -n 3p "$CAP/created.tsv")]"
[ "$(grep -c '^issue create' "$GH_LOG")" = 3 ] || fail "files: not 3 issue create calls: $(cat "$GH_LOG")"
# the story form's headings in order, and the epic form's
diff <(grep '^### ' "$CAP/body-501.md") "$FIX/expected-story-headings.txt" > /dev/null || fail "files: the headings of the story body differ from expected-story-headings.txt: $(grep '^### ' "$CAP/body-501.md")"
diff <(grep '^### ' "$CAP/body-502.md") "$FIX/expected-story-headings.txt" > /dev/null || fail "files: the headings of the second story body differ"
diff <(grep '^### ' "$CAP/body-500.md") "$FIX/expected-epic-headings.txt" > /dev/null || fail "files: the headings of the epic body differ from expected-epic-headings.txt: $(grep '^### ' "$CAP/body-500.md")"
B=$CAP/body-501.md
want_section "files" "$B" Area "scripts"
want_section "files" "$B" Epic "#500"
want_section "files" "$B" Context "the cleanup pass ignores dot folders, so stale files stay

Found by the retrospective started $STARTED (code review)."
want_section "files" "$B" Goal "The cleanup pass removes stale files from hidden directories too."
want_section "files" "$B" "Acceptance criteria" '- [ ] `bash scripts/cleanup.sh` removes a file under a hidden directory
- [ ] `README.md` names the hidden directories the cleanup covers'
want_section "files" "$B" "Invariants this story must respect" '- [ ] Generic
- [ ] Bash only'
want_section "files" "$B" "Out of scope" "- Anything the evidence does not show."
want_section "files" "$B" Verification '- `true` green
- Open it and look.'
want_section "files" "$B" "Agent notes" '- Evidence: scripts/slot.sh:10
- Evidence: #123'
want_section "files" "$CAP/body-502.md" Epic "#500"
want_section "files" "$CAP/body-500.md" Intent "Findings of the retrospective started $STARTED (code review), one story per finding, filed by /nightmill:retro."
want_section "files" "$CAP/body-500.md" "In scope / out of scope" "**In:** the stories below. **Out:** fixing anything not filed as a story."
want_section "files" "$CAP/body-500.md" References "The evidence in each story's Agent notes."
want_section "files" "$CAP/body-500.md" Stories ""
# the attach: node ids from gh issue view, then the addSubIssue mutation; every issue is added to the board
[ "$(grep -c 'addSubIssue' "$GH_LOG")" = 2 ] || fail "files: not 2 addSubIssue mutations: $(cat "$GH_LOG")"
lk=$(grep 'addSubIssue' "$GH_LOG" | grep -F 'p=NODE_500'); grep -qF 'c=NODE_501' <<<"$lk" || fail "files: no sub-issue link of #501 under #500: $(cat "$GH_LOG")"
lk=$(grep 'addSubIssue' "$GH_LOG" | grep -F 'p=NODE_500'); grep -qF 'c=NODE_502' <<<"$lk" || fail "files: no sub-issue link of #502 under #500: $(cat "$GH_LOG")"
for n in 500 501 502; do
  iv=$(grep -E "^issue view $n( |\$)" "$GH_LOG"); grep -qF -- '--json id' <<<"$iv" || fail "files: no gh issue view $n --json id: $(cat "$GH_LOG")"
  grep -Fxq "project item-add 1 --owner acme --url https://github.com/acme/widgets/issues/$n" "$GH_LOG" || fail "files: no project item-add of #$n: $(cat "$GH_LOG")"
done
[ "$(grep -c '^project item-add' "$GH_LOG")" = 3 ] || fail "files: not 3 project item-add calls: $(cat "$GH_LOG")"
# no status is set: no item-edit, no label approved, no word approved at all
if grep -q 'item-edit' "$GH_LOG"; then fail "files: gh project item-edit was called: $(cat "$GH_LOG")"; fi
if grep -q -e '--add-label' "$GH_LOG"; then fail "files: a label was added: $(cat "$GH_LOG")"; fi
if grep -qi 'approved' "$GH_LOG"; then fail "files: the log names approved: $(cat "$GH_LOG")"; fi
# the read-back: one item-list after the last create, and a line per issue with its status
[ "$(grep -Fxc 'project item-list 1 --owner acme --limit 200 --format json' "$GH_LOG")" = 1 ] || fail "files: not one project item-list call as specified: $(cat "$GH_LOG")"
[ "$(grep -n '^project item-list' "$GH_LOG" | cut -d: -f1)" -gt "$(grep -n '^issue create' "$GH_LOG" | tail -n 1 | cut -d: -f1)" ] || fail "files: the statuses were read before the last create"
for n in 500 501 502; do grep -Eq "^retro: filed #$n .*: Backlog\$" "$c/both.txt" || fail "files: no 'retro: filed #$n <title>: Backlog' line: $(cat "$c/both.txt")"; done
grep -Eq '^retro: filed #501 .*Cleanup script skips hidden directories.*: Backlog$' "$c/both.txt" || fail "files: the line of #501 does not carry its title: $(cat "$c/both.txt")"
want_record "files" code "$STARTED" 500 2
# the order: the epic first, the statuses after the last create
[ "$(sed -n 1p "$CAP/created.tsv" | cut -f1)" = 500 ] || fail "files: the epic is not created first"

echo "== files: the statuses read back"
# the status is read by board.statusField, not by a literal key; an item that is not in the list is not 'no status'
file_cfg Stage
items_json stage 500:Backlog 501:Backlog 502:Backlog > "$GH_ITEMS"
reset_ledger
run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 0 ] || fail "statusField Stage: exit $code: $(cat "$c/both.txt")"
for n in 500 501 502; do grep -Eq "^retro: filed #$n .*: Backlog\$" "$c/both.txt" || fail "statusField Stage: #$n is not read as Backlog (a literal .status would read Done): $(cat "$c/both.txt")"; done
items_json stage 500:Backlog 501:- > "$GH_ITEMS"
reset_ledger
run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 0 ] || fail "an item with no status: exit $code: $(cat "$c/both.txt")"
grep -Eq "^retro: filed #501 .*: no status; the board's workflow Item added sets Backlog \(/nightmill:init lists it\)\$" "$c/both.txt" || fail "an item with no status: the line of #501 is not 'no status; the board's workflow Item added sets Backlog (/nightmill:init lists it)': $(cat "$c/both.txt")"
# #502 is missing from the item list (a page of 200 can miss new items): its line says so, not 'no status'
grep -Eq '^retro: filed #502 ' "$c/both.txt" || fail "a missing item: no line for #502: $(cat "$c/both.txt")"
l502=$(grep -E '^retro: filed #502 ' "$c/both.txt"); if grep -q 'no status' <<<"$l502"; then fail "a missing item is told as 'no status': $(grep '^retro: filed #502 ' "$c/both.txt")"; fi
grep -q ': Backlog$' <<<"$l502" && fail "a missing item is told as Backlog"
want_record "a missing item" code "$STARTED" 500 2
# a failing read-back does not undo the filing
GH_FAIL_LIST=1 run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 0 ] || fail "a failing item-list: exit $code, 0 expected: $(cat "$c/both.txt")"
[ "$(grep -c '' "$CAP/created.tsv")" = 3 ] || fail "a failing item-list: issues were not all created"
reset_ledger
file_cfg Status
items_json status 500:Backlog 501:Backlog 502:Backlog > "$GH_ITEMS"

echo "== files: the scope in the epic title, no invariants"
FILE_INV='[]'; file_cfg
for spec in "ci|CI time" "both|code review and CI time"; do
  sc=${spec%%|*}; txt=${spec#*|}
  reset_ledger
  run_file "$FIX/findings-two.txt" "$sc" "$STARTED"
  [ "$code" = 0 ] || fail "scope $sc: exit $code: $(cat "$c/both.txt")"
  [ "$(sed -n 1p "$CAP/created.tsv" | cut -f2)" = "[Epic] Retrospective 2027-01-15: $txt" ] || fail "scope $sc: the epic is [$(sed -n 1p "$CAP/created.tsv")]"
  want_section "scope $sc" "$CAP/body-501.md" Context "the cleanup pass ignores dot folders, so stale files stay

Found by the retrospective started $STARTED ($txt)."
  want_section "scope $sc" "$CAP/body-501.md" "Invariants this story must respect" "None configured."
  want_record "scope $sc" "$sc" "$STARTED" 500 2
done
FILE_INV='["Generic", "Bash only"]'; file_cfg

echo "== files: a failing create, attach and board add"
reset_ledger
GH_FAIL_CREATE=2 run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 1 ] || fail "a failing story create: exit $code: $(cat "$c/both.txt")"
grep -Eq '^retro: .* could not be filed: HTTP 422: nope; 1 of 3 issues filed; not recorded$' "$c/both.txt" || fail "a failing story create: no 'could not be filed ... 1 of 3 issues filed; not recorded' line: $(cat "$c/both.txt")"
[ "$(grep -c '^issue create' "$GH_LOG")" = 2 ] || fail "a failing story create: creating went on: $(cat "$GH_LOG")"
no_record "a failing story create"
reset_ledger
GH_FAIL_CREATE=1 run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 1 ] || fail "a failing epic create: exit $code: $(cat "$c/both.txt")"
grep -Eq '^retro: .* could not be filed: HTTP 422: nope; 0 of 3 issues filed; not recorded$' "$c/both.txt" || fail "a failing epic create: no line: $(cat "$c/both.txt")"
[ "$(grep -c '^issue create' "$GH_LOG")" = 1 ] || fail "a failing epic create: creating went on: $(cat "$GH_LOG")"
no_record "a failing epic create"
reset_ledger
GH_FAIL_ATTACH=1 run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 0 ] || fail "a failing attach: exit $code: $(cat "$c/both.txt")"
need_line "a failing attach" "retro: #501 was filed, but the attach failed: HTTP 403: no access"
need_line "a failing attach" "retro: #502 was filed, but the attach failed: HTTP 403: no access"
want_record "a failing attach" code "$STARTED" 500 2
reset_ledger
GH_FAIL_ADD=1 run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 0 ] || fail "a failing board add: exit $code: $(cat "$c/both.txt")"
need_line "a failing board add" "retro: #500 was filed, but the board add failed: HTTP 403: no board"
want_record "a failing board add" code "$STARTED" 500 2

echo "== files: the pause and the kill switch"
# a pause stops before the first create: the gate's line, nothing created, nothing recorded
file_cfg Status '"limits": { "paused": true }'
reset_ledger
run_file "$FIX/findings-two.txt" code "$STARTED"
[ "$code" = 1 ] || fail "paused: exit $code, 1 expected: $(cat "$c/both.txt")"
grep -q '^gate: paused: ' "$c/both.txt" || fail "paused: the gate's line is missing: $(cat "$c/both.txt")"
need_line "paused" "retro: stopped by the gate; 0 of 3 issues filed; not recorded"
no_create "paused"
no_record "paused"
file_cfg Status
# the kill switch is <git common dir>/nightmill-stop
reset_ledger
touch "$main/.git/nightmill-stop"
run_file "$FIX/findings-two.txt" code "$STARTED"
rm -f "$main/.git/nightmill-stop"
[ "$code" = 1 ] || fail "the kill switch: exit $code, 1 expected: $(cat "$c/both.txt")"
need_line "the kill switch" "retro: stopped: the kill switch is set ($main/.git/nightmill-stop); 0 of 3 issues filed; not recorded"
no_create "the kill switch"
no_record "the kill switch"

echo "== files: the time limit of a run on no issue (gate.sh --started, part 3)"
# the gate reads now through ledger_clock (1800000000, 2027-01-15T08:00:00Z); a retrospective that began in 2000 has
# worked for 14221920 minutes, far above limits.minutesPerIssue, so nothing is created and nothing recorded
file_cfg Status
reset_ledger
run_file "$FIX/findings-two.txt" code 2000-01-01T00:00:00Z
[ "$code" = 1 ] || fail "started long ago: exit $code, 1 expected: $(cat "$c/both.txt")"
grep -q '^gate: limit: the run has been working for ' "$c/both.txt" || fail "started long ago: the gate's limit line is missing: $(cat "$c/both.txt")"
need_line "started long ago" "retro: stopped by the gate; 0 of 3 issues filed; not recorded"
no_create "started long ago"
no_record "started long ago"
# a stamp of the clock's now (never date -u) reaches the gate converted to seconds and files
reset_ledger
run_file "$FIX/findings-two.txt" code "$(ledger_stamp 1800000000)"
[ "$code" = 0 ] || fail "started now: exit $code, 0 expected: $(cat "$c/both.txt")"
[ "$(grep -c '^issue create' "$GH_LOG")" = 3 ] || fail "started now: not 3 issue create calls: $(cat "$GH_LOG")"
# a start just under the limit goes, one at the limit stops (the default is 180 minutes)
reset_ledger
run_file "$FIX/findings-two.txt" code "$(ledger_stamp $((1800000000 - 179 * 60)))"
[ "$code" = 0 ] || fail "started 179 minutes ago: exit $code, 0 expected: $(cat "$c/both.txt")"
reset_ledger
run_file "$FIX/findings-two.txt" code "$(ledger_stamp $((1800000000 - 180 * 60)))"
[ "$code" = 1 ] || fail "started 180 minutes ago: exit $code, 1 expected: $(cat "$c/both.txt")"
no_create "started 180 minutes ago"

echo "== the agent files: only the five named ones (part 3, decision 13)"
AF="$here/tests/test-agent-files.sh"
[ -f "$AF" ] || fail "tests/test-agent-files.sh does not exist"
[ -f "$here/agents/retrospective.md" ] || fail "agents/retrospective.md does not exist"
rm -rf "$c/af"; mkdir -p "$c/af"
cp -R "$here/agents" "$c/af/agents"
[ -f "$c/af/agents/retrospective.md" ] || fail "agent files: the copy of agents/ has no retrospective.md"
afout=$(bash "$AF" "$c/af" 2>&1); afcode=$?
[ "$afcode" = 0 ] || fail "agent files: the repository's agents fail the rule (exit $afcode): $afout"
bash "$AF" >/dev/null 2>&1 || fail "agent files: tests/test-agent-files.sh fails on this repository"
printf -- '---\nname: other\n---\n' > "$c/af/agents/other.md"
afout=$(bash "$AF" "$c/af" 2>&1); afcode=$?
[ "$afcode" = 1 ] || fail "agent files: agents/other.md gives exit $afcode, 1 expected: $afout"
grep -qF "FAIL: agents/other.md: only the worker, the two reviewers, the tester and the retrospective have an agent file (the implementer's and the fixer's prompts are in the skills)" <<<"$afout" || fail "agent files: the FAIL line for agents/other.md is missing: $afout"
rm -f "$c/af/agents/other.md"
bash "$AF" "$c/af" >/dev/null 2>&1 || fail "agent files: without agents/other.md the rule fails"

echo "SMOKE-RETRO OK"
