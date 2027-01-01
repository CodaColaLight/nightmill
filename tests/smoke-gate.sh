#!/usr/bin/env bash
# tests/smoke-gate.sh - scripts/gate.sh against a throwaway project and a fake gh (iteration 53, #165;
# docs/specs/iteration-53-run-limits.md, "Tests"). Needs bash, git and awk, no network.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
G="$here/scripts/gate.sh"
fx="$here/tests/fixtures/gate"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-gate.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$G" ] || fail "scripts/gate.sh does not exist"

# the fake gh: answers api graphql from $EPIC (exit 1 when GH_FAIL is set), logs every call, fails on any other
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
# iteration 130 (#446): GH_RATE=1 makes api graphql answer with a rate-limit message; GH_RATE_FIX=<file> is the answer
# of api rate_limit, else that call fails
if [ "${1:-} ${2:-}" = "api rate_limit" ]; then
  if [ -n "${GH_RATE_FIX:-}" ]; then cat "$GH_RATE_FIX"; exit 0; fi
  echo "HTTP 500: boom" >&2; exit 1
fi
if [ "${1:-} ${2:-}" = "api graphql" ]; then
  if [ -n "${GH_RATE:-}" ]; then echo "GraphQL: API rate limit already exceeded for user ID 1." >&2; exit 1; fi
  if [ -n "${GH_FAIL:-}" ]; then echo "fake gh: boom" >&2; exit 1; fi
  cat "$EPIC"
  exit 0
fi
echo "fake gh: unexpected call" >&2
exit 1
GH
chmod +x "$tmp/bin/gh"

T0=1794297600 # the claim of the take of slot 1 in the fixture ledger, 2026-11-10T08:00:00Z

c="$tmp/p"
mkdir -p "$c"
git init -q --bare -b main "$c/origin.git"
git clone -q "$c/origin.git" "$c/main" 2>/dev/null
main="$c/main"
git -C "$main" config user.email t@example.com
git -C "$main" config user.name t
git -C "$main" checkout -q -b main 2>/dev/null || true
L="$c/wt/.slots/ledger.tsv"
export GH_LOG="$c/gh.log" EPIC="$c/epic.json" NIGHTMILL_CLOCK_FILE="$c/clock"
: > "$GH_LOG"
echo $((T0 + 60)) > "$NIGHTMILL_CLOCK_FILE"

# set_cfg <limits member or empty>: write, commit and push the config on main in the main checkout
set_cfg() {
  mkdir -p "$main/.claude"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2 }%s\n}\n' "${1:+,$'\n'  $1}" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2>/dev/null
}
set_cfg ""
git -C "$main" remote set-head origin main >/dev/null 2>&1
git -C "$main" fetch -q origin
reset_ledger() { mkdir -p "$c/wt/.slots"; cp "$fx/ledger.tsv" "$L"; rm -f "$c/wt/.slots/events.tsv"; }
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
EVF="$c/wt/.slots/events.tsv"
unset NIGHTMILL_RUN
reset_ledger
epic() { cp "$fx/$1" "$EPIC"; }
epic epic-none.json

# snapshot: the tree, the ledger and the remote-tracking refs
snap() { { git -C "$main" status --porcelain; git -C "$main" for-each-ref; git -C "$main" rev-parse HEAD; [ -f "$L" ] && cksum < "$L"; } 2>&1; }

# gate <args>: run the gate from the main checkout; $out, $err, $code; the gate changes nothing and calls only api graphql
gate() {
  local before after
  before=$(snap); : > "$GH_LOG"
  # iteration 130 (#446): the gate keeps its epic answer for a while; the cases before "the epic cache" change the
  # fake answer between calls at one clock, so each call starts without a kept answer unless KEEP_CACHE is set
  [ -n "${KEEP_CACHE:-}" ] || rm -rf "$c/wt/.slots/cache"
  (cd "$main" && PATH="$tmp/bin:$PATH" bash "$G" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt"); all="$out"$'\n'"$err"
  after=$(snap)
  [ "$before" = "$after" ] || fail "gate $*: the tree, the ledger or a ref changed"
  if [ -s "$GH_LOG" ]; then
    while IFS= read -r l; do
      case "$l" in "api graphql"*) ;; *) fail "gate $*: a gh call other than api graphql: $l" ;; esac
    done < "$GH_LOG"
  fi
}
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected ($all)"; }
has() { case "$1" in *"$2"*) ;; *) fail "$3: '$2' not found in: $1" ;; esac; }
last_lines() { # last_lines <case> <line>...: the end of stdout is exactly these lines
  local what=$1 want got n
  shift
  want=$(printf '%s\n' "$@"); n=$#
  got=$(tail -n "$n" "$c/out.txt")
  [ "$got" = "$want" ] || fail "$what: the last $n lines are [$got], [$want] expected"
}
clock_at() { echo $((T0 + $1 * 60)) > "$NIGHTMILL_CLOCK_FILE"; }

echo "== go"
gate
want_code 0 go
last_lines go "gate: issues per run: 10" "gate: go"

echo "== paused"
set_cfg '"limits": { "paused": true }'
gate
want_code 1 paused
has "$all" "gate: paused: limits.paused is true on origin/HEAD:.claude/nightmill.json" paused
gate --issue 21
want_code 1 "paused with an issue"
set_cfg ""

echo "== paused on a branch only"
git -C "$main" checkout -q -b feat/unpause 2>/dev/null
mkdir -p "$main/.claude"
printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2 },\n  "limits": { "paused": true }\n}\n' > "$main/.claude/nightmill.json"
git -C "$main" commit -q -am "pause on a branch"
gate
want_code 0 "paused on a branch only"
git -C "$main" checkout -q main

echo "== paused, not yet fetched"
git clone -q "$c/origin.git" "$c/other" 2>/dev/null
git -C "$c/other" config user.email t@example.com
git -C "$c/other" config user.name t
printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2 },\n  "limits": { "paused": true }\n}\n' > "$c/other/.claude/nightmill.json"
git -C "$c/other" commit -q -am "pause"
git -C "$c/other" push -q origin main 2>/dev/null
gate
want_code 0 "paused, not yet fetched (the gate does not fetch)"
git -C "$main" fetch -q origin
gate
want_code 1 "paused after the fetch"
has "$all" "gate: paused: limits.paused is true on origin/HEAD:.claude/nightmill.json" "paused after the fetch"
git -C "$c/other" revert --no-edit HEAD >/dev/null 2>&1
git -C "$c/other" push -q origin main 2>/dev/null
git -C "$main" pull -q --rebase origin main 2>/dev/null
git -C "$main" fetch -q origin
gate
want_code 0 "unpaused again"

echo "== epic"
epic epic-paused.json
gate --issue 21
want_code 4 "epic paused"
has "$all" "gate: paused: epic #5 has the label paused" "epic paused"
epic epic-open.json
gate --issue 21
want_code 0 "epic not paused (a parent without the label)"
epic epic-none.json
gate --issue 21
want_code 0 "epic not paused (no parent)"
# the query is made with --issue only
gate
[ ! -s "$GH_LOG" ] || fail "no --issue: gh was called"

echo "== gh fails"
GH_FAIL=1; export GH_FAIL
gate --issue 21
want_code 2 "gh fails"
has "$all" "gate: cannot check: the epic of #21 could not be read: " "gh fails"
has "$all" "fake gh: boom" "gh fails"
unset GH_FAIL

echo "== cost"
set_cfg '"limits": { "costPerIssueUsd": 5 }'
gate --issue 21; want_code 0 "cost 21 under"
last_lines "cost 21 under" 'gate: spent on #21: $4.00 of $5.00' "gate: go"
set_cfg '"limits": { "costPerIssueUsd": 4 }'
gate --issue 21; want_code 3 "cost 21 at the limit"
has "$all" 'gate: limit: #21 has spent $4.00 in headless runs; the limit is $4.00 (limits.costPerIssueUsd)' "cost 21 at the limit"
set_cfg '"limits": { "costPerIssueUsd": 3.01 }'
gate --issue 12; want_code 0 "cost 12 under (half of the 11,12 line)"
last_lines "cost 12 under" 'gate: spent on #12: $3.00 of $3.01' "gate: go"
set_cfg '"limits": { "costPerIssueUsd": 3 }'
gate --issue 12; want_code 3 "cost 12 at the limit"
has "$all" '#12 has spent $3.00 in headless runs; the limit is $3.00' "cost 12 at the limit"
set_cfg ""

echo "== minutes"
clock_at 179
gate --issue 21 --slot 1; want_code 0 "minutes 179"
clock_at 180
gate --issue 21 --slot 1; want_code 3 "minutes 180"
has "$all" "gate: limit: #21 has been worked on for 180 minutes in this run; the limit is 180 (limits.minutesPerIssue)" "minutes 180"
echo "== run started later"
(cd "$main" && PATH="$tmp/bin:$PATH" NIGHTMILL_RUN_STARTED=$((T0 + 180 * 60 - 600)) bash "$G" --issue 21 --slot 1) > "$c/out.txt" 2> "$c/err.txt"
code=$?; all=$(cat "$c/out.txt" "$c/err.txt")
want_code 0 "run started later"
echo "== not measured"
clock_at 500
gate --issue 21; want_code 0 "not measured"
has "$(cat "$c/err.txt")" "gate: minutes per issue not measured (no slot and no driver run)" "not measured"
clock_at 1

# --- iteration 84 (#349): the limit counts working minutes ---
stamp_at() { # stamp_at <minutes after T0>: the ledger stamp of that moment
  local e=$((T0 + $1 * 60))
  date -u -d "@$e" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -r "$e" +%Y-%m-%dT%H:%M:%SZ
}
add_step() { # add_step <minutes after T0> <slot> <step name>: one step line appended to the ledger
  printf 'step\t%s\t%s\tfeat/work\t%s\tnext\tsession\t\t\t\n' "$(stamp_at "$1")" "$2" "$3" >> "$L"
}

echo "== working time: a stopped period"
add_step 60 1 stopped
add_step 1560 1 resumed
clock_at 1659
gate --issue 21 --slot 1; want_code 0 "a stopped period: 159 working minutes"
clock_at 1680
gate --issue 21 --slot 1; want_code 3 "a stopped period: 180 working minutes"
has "$all" "gate: limit: #21 has been worked on for 180 minutes in this run; the limit is 180 (limits.minutesPerIssue)" "a stopped period"
reset_ledger

echo "== working time: an open stopped period"
for name in stopped handed-over 'done'; do
  add_step 100 1 "$name"
  clock_at 3000
  gate --issue 21 --slot 1; want_code 0 "an open period after $name"
  reset_ledger
done
add_step 100 1 check-fix-1
clock_at 3000
gate --issue 21 --slot 1; want_code 3 "check-fix-1 opens no period"
has "$all" "has been worked on for 3000 minutes" "check-fix-1 opens no period"
reset_ledger

echo "== working time: a period ends at any next line of the slot (decision 2.2)"
# another step name than resumed: stopped at 60, slot-taken at 1560: 159 working at 1659, 180 at 1680
for name in slot-taken implement check-fix-1 stopped-again; do
  add_step 60 1 stopped
  add_step 1560 1 "$name"
  clock_at 1659
  gate --issue 21 --slot 1; want_code 0 "a period ended by step $name: 159 working minutes"
  clock_at 1680
  gate --issue 21 --slot 1; want_code 3 "a period ended by step $name: 180 working minutes"
  has "$all" "has been worked on for 180 minutes" "a period ended by step $name"
  reset_ledger
done
# a free line of the slot
add_step 60 1 stopped
printf 'free\t%s\t1\tfeat/work\treleased\t\t\t\t\t\t\n' "$(stamp_at 1560)" >> "$L"
clock_at 1680
gate --issue 21 --slot 1; want_code 3 "a period ended by a free line: 180 working minutes"
has "$all" "has been worked on for 180 minutes" "a period ended by a free line"
reset_ledger
# a take line ends it at its claim (field 9), not at its stamp (field 2): claim at 1560, stamp at 1565.
# The take of the fixture stays the last one of the slot, so the start is T0.
{
  printf 'step\t%s\t1\tfeat/work\tstopped\tnext\tsession\t\t\t\n' "$(stamp_at 60)"
  printf 'take\t%s\t1\tfeat/work\ttake\t\t\t\t%s\t%s\t\n' "$(stamp_at 1565)" "$(stamp_at 1560)" "$(stamp_at 1565)"
  cat "$fx/ledger.tsv"
} > "$L"
clock_at 1679
gate --issue 21 --slot 1; want_code 0 "a period ended by a take: 179 working minutes"
clock_at 1680
gate --issue 21 --slot 1; want_code 3 "a period ended by a take at its claim: 180 working minutes"
has "$all" "has been worked on for 180 minutes" "a period ended by a take at its claim"
reset_ledger

echo "== working time: another slot's stop"
add_step 10 2 stopped
clock_at 180
gate --issue 21 --slot 1; want_code 3 "another slot's stop"
reset_ledger

echo "== working time: the driver's start inside a stop"
add_step 60 1 stopped
add_step 1000 1 resumed
clock_at 1179
(cd "$main" && PATH="$tmp/bin:$PATH" NIGHTMILL_RUN_STARTED=$((T0 + 500 * 60)) bash "$G" --issue 21 --slot 1) > "$c/out.txt" 2> "$c/err.txt"
code=$?; all=$(cat "$c/out.txt" "$c/err.txt")
want_code 0 "the driver's start inside a stop: 179 working minutes"
clock_at 1180
(cd "$main" && PATH="$tmp/bin:$PATH" NIGHTMILL_RUN_STARTED=$((T0 + 500 * 60)) bash "$G" --issue 21 --slot 1) > "$c/out.txt" 2> "$c/err.txt"
code=$?; all=$(cat "$c/out.txt" "$c/err.txt")
want_code 3 "the driver's start inside a stop: 180 working minutes"
reset_ledger

echo "== a limit above one day"
set_cfg '"limits": { "minutesPerIssue": 2000 }'
clock_at 1999
gate --issue 21 --slot 1; want_code 0 "2000 limit at 1999 minutes"
clock_at 2000
gate --issue 21 --slot 1; want_code 3 "2000 limit at 2000 minutes"
has "$all" "has been worked on for 2000 minutes in this run; the limit is 2000 (limits.minutesPerIssue)" "2000 limit at 2000 minutes"
for v in 1441 10080; do
  set_cfg "\"limits\": { \"minutesPerIssue\": $v }"
  clock_at 1
  gate --issue 21 --slot 1; want_code 0 "limit $v is accepted"
done
set_cfg ""
clock_at 1

echo "== turns"
gate --role tester --turns 150; want_code 0 "tester 150"
gate --role tester --turns 151; want_code 3 "tester 151"
has "$all" "gate: limit: the tester role took 151 turns; the limit is 150 (limits.turnsPerRole.tester)" "tester 151"
gate --role session --turns 201; want_code 3 "session 201"
gate --role session --turns 200; want_code 0 "session 200"
gate --role boss --turns 1; want_code 2 "unknown role"
has "$all" "gate: cannot check: unknown role boss" "unknown role"
set_cfg '"limits": { "turnsPerRole": { "worker": 5 } }'
gate --role worker --turns 6; want_code 3 "a configured role limit"
has "$all" "(limits.turnsPerRole.worker)" "a configured role limit"
gate --role tester --turns 150; want_code 0 "a role keeps its default beside a configured one"
set_cfg ""

echo "== issues left"
for pair in 3=3 0=0 20=10 10=10 x=10; do
  (cd "$main" && PATH="$tmp/bin:$PATH" NIGHTMILL_ISSUES_LEFT="${pair%%=*}" bash "$G") > "$c/out.txt" 2> "$c/err.txt"
  code=$?; all=$(cat "$c/out.txt" "$c/err.txt")
  want_code 0 "issues left ${pair%%=*}"
  last_lines "issues left ${pair%%=*}" "gate: issues per run: ${pair#*=}" "gate: go"
done

echo "== bad value"
bad() { # bad <limits members> <message>
  set_cfg "\"limits\": { $1 }"
  gate --issue 21
  want_code 2 "bad value ($1)"
  has "$all" "gate: cannot check: $2" "bad value ($1)"
  [ ! -s "$GH_LOG" ] || fail "bad value ($1): gh was called"
}
bad '"paused": "yes"' 'limits.paused must be true or false, got "yes"'
bad '"minutesPerIssue": 0' 'limits.minutesPerIssue must be a whole number from 1 to 10080, got 0'
bad '"minutesPerIssue": 10081' 'limits.minutesPerIssue must be a whole number from 1 to 10080, got 10081'
bad '"minutesPerIssue": 2.5' 'limits.minutesPerIssue must be a whole number from 1 to 10080, got 2.5'
bad '"minutesPerIssue": "60"' 'limits.minutesPerIssue must be a whole number from 1 to 10080, got "60"'
bad '"costPerIssueUsd": 0' 'limits.costPerIssueUsd must be a number from 0.01 to 10000, got 0'
bad '"turnsPerRole": { "tester": "9" }' 'limits.turnsPerRole.tester must be a whole number from 1 to 10000, got "9"'
bad '"issuesPerRun": 101' 'limits.issuesPerRun must be a whole number from 1 to 100, got 101'
set_cfg ""

echo "== no ledger"
rm -f "$L"
gate --issue 21; want_code 0 "no ledger"
last_lines "no ledger" 'gate: spent on #21: $0.00 of $25.00' "gate: go"
reset_ledger

echo "== a run on no issue: --started"
clock_at 1000
now=$(cat "$NIGHTMILL_CLOCK_FILE")
gate --started $((now - 181 * 60)); want_code 3 "started 181 minutes ago"
has "$all" "gate: limit: the run has been working for 181 minutes; the limit is 180 (limits.minutesPerIssue)" "started 181 minutes ago"
gate --started $((now - 179 * 60)); want_code 0 "started 179 minutes ago"
gate --started $((now - 180 * 60)); want_code 3 "started exactly 180 minutes ago"
gate --started $((now - 181 * 60)) --issue 21; want_code 2 "started with an issue"
has "$err" "usage: gate.sh [--issue <n> | --started <seconds>] [--slot <s>] [--role <role> [--turns <t>] [--model <model> [--tokens <n>] [--ms <d>]]]" "started with an issue"
gate --started 0; want_code 2 "started 0"
has "$err" "usage: gate.sh [--issue <n> | --started <seconds>]" "started 0"
gate --started 12x; want_code 2 "started 12x"
has "$err" "usage: gate.sh [--issue <n> | --started <seconds>]" "started 12x"
gate --started 5 --started 6; want_code 2 "two started"
has "$err" "usage: gate.sh [--issue <n> | --started <seconds>]" "two started"
gate --started; want_code 2 "started without a value"
gate --help; want_code 0 "help names started"
has "$out" "--started <seconds>" "help names started"
set_cfg '"limits": { "paused": true }'
gate --started $((now - 60)); want_code 1 "started under a pause"
set_cfg ""
clock_at 1

echo "== the retrospective role"
gate --role retrospective --turns 300; want_code 0 "retrospective 300"
gate --role retrospective --turns 301; want_code 3 "retrospective 301"
has "$all" "gate: limit: the retrospective role took 301 turns; the limit is 300 (limits.turnsPerRole.retrospective)" "retrospective 301"
set_cfg '"limits": { "turnsPerRole": { "retrospective": 7 } }'
gate --role retrospective --turns 8; want_code 3 "a configured retrospective limit"
set_cfg ""

# --- iteration 107 (#534): a launch of a role is recorded: the gate writes one launch line with --role and --model ---
# the helpers: rgate runs the gate and checks that the tree and the refs are unchanged and the record changed only by
# appended lines ($newlines); plain_of runs the same call without the recording flags and keeps its exit code and output
snap_tree() { { git -C "$main" status --porcelain; git -C "$main" for-each-ref; git -C "$main" rev-parse HEAD; } 2>&1; }
rgate() {
  local before after lb n
  before=$(snap_tree); lb="$c/ledger.before"
  if [ -f "$L" ]; then cp "$L" "$lb"; else : > "$lb"; fi
  : > "$GH_LOG"
  (unset NIGHTMILL_RUN_STARTED; [ -z "${RS:-}" ] || export NIGHTMILL_RUN_STARTED=$RS; cd "$main" && PATH="$tmp/bin:$PATH" bash "$G" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt"); all="$out"$'\n'"$err"
  after=$(snap_tree)
  [ "$before" = "$after" ] || fail "gate $*: the tree or a ref changed"
  if [ -s "$GH_LOG" ]; then
    while IFS= read -r l; do
      case "$l" in "api graphql"*) ;; *) fail "gate $*: a gh call other than api graphql: $l" ;; esac
    done < "$GH_LOG"
  fi
  n=$(wc -c < "$lb" | tr -d ' ')
  if [ -f "$L" ]; then
    # macOS head refuses -c 0; with no earlier record there is nothing to compare
    [ "$n" = 0 ] || head -c "$n" "$L" | cmp -s - "$lb" || fail "gate $*: the record's earlier lines changed"
    tail -c +$((n + 1)) "$L" > "$c/newlines.txt"
  else
    : > "$c/newlines.txt"
  fi
  newlines=$(cat "$c/newlines.txt")
  nnew=$(grep -c '' "$c/newlines.txt")
}
plain_of() { # plain_of <args>: the call without the recording flags; PC and POUT (the file) keep its result
  gate "$@"
  PC=$code; cp "$c/out.txt" "$c/plain-out.txt"
}
same_as_plain() { # same_as_plain <case>
  [ "$code" = "$PC" ] || fail "$1: exit $code, $PC expected (as without the recording flags)"
  cmp -s "$c/out.txt" "$c/plain-out.txt" || fail "$1: standard output differs from the call without the recording flags"
}
lf() { printf '%s\n' "$newlines" | awk -F'\t' -v n="$1" '{ print $n }'; } # lf <n>: field n of the one new line
no_line() { [ "$nnew" = 0 ] || fail "$1: $nnew lines written, none expected: $newlines"; }
one_launch() { # one_launch <case>: exactly one launch line of 11 fields
  [ "$nnew" = 1 ] || fail "$1: $nnew lines written, 1 expected: $newlines"
  [ "$(lf 1)" = launch ] || fail "$1: the line is not a launch line: $newlines"
  [ "$(printf '%s\n' "$newlines" | awk -F'\t' '{ print NF }')" = 11 ] || fail "$1: the launch line has not 11 fields: $newlines"
  [[ "$(lf 2)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail "$1: field 2 is not a stamp: $(lf 2)"
}
RS=""

echo "== launch: recorded"
RS=$((T0 + 60 * 60))
plain_of --issue 21 --slot 1 --role implementer --turns 10
rgate --issue 21 --slot 1 --role implementer --turns 10 --model claude-x --tokens 3000 --ms 600000
same_as_plain launch
one_launch launch
[ "$(lf 3)" = "$(stamp_at 60)" ] || fail "launch: field 3 is '$(lf 3)', the stamp of NIGHTMILL_RUN_STARTED ($(stamp_at 60)) expected"
[ "$(lf 4)" = 1 ] || fail "launch: field 4 (slot) is '$(lf 4)'"
[ "$(lf 5)" = implementer ] || fail "launch: field 5 (role) is '$(lf 5)'"
[ "$(lf 6)" = claude-x ] || fail "launch: field 6 (model) is '$(lf 6)'"
[ "$(lf 7)" = 10 ] || fail "launch: field 7 (turns) is '$(lf 7)'"
[ "$(lf 8)" = 3000 ] || fail "launch: field 8 (tokens) is '$(lf 8)'"
[ "$(lf 9)" = 600000 ] || fail "launch: field 9 (duration) is '$(lf 9)'"
[ "$(lf 10)" = 21 ] || fail "launch: field 10 (issue) is '$(lf 10)'"
[ -z "$(lf 11)" ] || fail "launch: field 11 (cost) is '$(lf 11)', empty expected"
# iteration 157 (#735): the launch goes through scripts/event.sh: one event of the version 2, its issue in field 5, its run
ev_check "launch event" "$EVF" "$L"
[ "$(grep -c '' "$EVF")" = 1 ] || fail "launch event: $(grep -c '' "$EVF") events, 1 expected: $(cat "$EVF")"
[ "$(awk -F'\t' '{ print $2 "|" $4 "|" $5 }' "$EVF")" = "launch|interactive|21" ] || fail "launch event: kind, run and issue are $(awk -F'\t' '{ print $2 "|" $4 "|" $5 }' "$EVF")"
reset_ledger

echo "== launch: the recording flags in any position"
plain_of --issue 21 --role implementer --turns 10
rgate --ms 5 --model claude-x --issue 21 --tokens 7 --role implementer --turns 10
same_as_plain "flags in another order"
one_launch "flags in another order"
[ "$(lf 6)|$(lf 8)|$(lf 9)|$(lf 10)" = "claude-x|7|5|21" ] || fail "flags in another order: $newlines"
reset_ledger

echo "== launch: no usage reported"
plain_of
rgate --role implementer --model m
want_code 0 "no usage"
same_as_plain "no usage"
one_launch "no usage"
[ "$(lf 5)|$(lf 6)" = "implementer|m" ] || fail "no usage: role and model: $newlines"
[ -z "$(lf 7)$(lf 8)$(lf 9)" ] || fail "no usage: fields 7 to 9 are not empty: $newlines"
case "$all" in *"took"*) fail "no usage: a turns line was printed: $all" ;; esac
reset_ledger

echo "== launch: outside the driver"
RS=""
rgate --role implementer --turns 3 --model m
one_launch "variable unset"
[ -z "$(lf 3)" ] || fail "variable unset: field 3 is '$(lf 3)', empty expected"
reset_ledger
RS=abc
rgate --role implementer --turns 3 --model m
one_launch "variable abc"
[ -z "$(lf 3)" ] || fail "variable abc: field 3 is '$(lf 3)', empty expected"
reset_ledger
RS=""

echo "== launch: bad values never exit 2 and say so"
plain_of --role implementer --turns 3
bad_rec() { # bad_rec <case> <note> <field 6> <field 8> <field 9> <args>...
  local what=$1 note=$2 f6=$3 f8=$4 f9=$5
  shift 5
  rgate "$@"
  same_as_plain "$what"
  [ "$code" != 2 ] || fail "$what: exit 2"
  has "$err" "$note" "$what"
  one_launch "$what"
  [ "$(lf 6)|$(lf 8)|$(lf 9)" = "$f6|$f8|$f9" ] || fail "$what: fields 6, 8, 9: $(lf 6)|$(lf 8)|$(lf 9), $f6|$f8|$f9 expected"
  reset_ledger
}
bad_rec "tokens 12x" "gate: the launch's --tokens is not recorded: \"12x\" is not a whole number" m "" "" --role implementer --turns 3 --model m --tokens 12x
bad_rec "ms -1" "gate: the launch's --ms is not recorded: \"-1\" is not a whole number" m "" "" --role implementer --turns 3 --model m --ms -1
bad_rec "model with a space" "gate: the launch's --model is not recorded: \"a b\" is not a model name" "" "" "" --role implementer --turns 3 --model 'a b'
bad_rec "tokens twice" "gate: --tokens is given twice; its first value is recorded" m 5 "" --role implementer --turns 3 --model m --tokens 5 --tokens 6
bad_rec "model without a value" "gate: --model has no value" "" "" "" --role implementer --turns 3 --model
bad_rec "model then a flag" "gate: --model has no value" "" 5 "" --role implementer --turns 3 --model --tokens 5

echo "== launch: no line without --role and --model"
plain_of --role implementer --turns 3
rgate --role implementer --turns 3 --tokens 5
same_as_plain "tokens without model"
no_line "tokens without model"
has "$err" "gate: the launch is recorded only with --role and --model" "tokens without model"
plain_of
rgate --model m
same_as_plain "model without role"
no_line "model without role"
has "$err" "gate: the launch is recorded only with --role and --model" "model without role"
reset_ledger

echo "== launch: an unknown role records nothing"
plain_of --role nobody --turns 1
want_code 2 "unknown role with turns"
rgate --role nobody --model m
want_code 2 "unknown role with model"
has "$all" "gate: cannot check: unknown role nobody" "unknown role with model"
no_line "unknown role"
reset_ledger

echo "== launch: recorded before a pause, a breach or a bad value"
set_cfg '"limits": { "paused": true }'
rgate --role implementer --turns 3 --model m
want_code 1 "recorded under a pause"
one_launch "recorded under a pause"
reset_ledger
set_cfg '"limits": { "minutesPerIssue": 0 }'
rgate --role implementer --turns 3 --model m
want_code 2 "recorded with a bad limits value"
one_launch "recorded with a bad limits value"
reset_ledger
set_cfg ""

echo "== launch: a run on no issue"
clock_at 1000
now=$(cat "$NIGHTMILL_CLOCK_FILE")
rgate --started $((now - 60)) --role retrospective --model m
want_code 0 "retrospective launch"
one_launch "retrospective launch"
[ -z "$(lf 10)" ] || fail "retrospective launch: field 10 is '$(lf 10)', empty expected"
[ "$(lf 5)|$(lf 6)" = "retrospective|m" ] || fail "retrospective launch: $newlines"
clock_at 1
reset_ledger

echo "== launch: no folder for the record"
rm -rf "$c/wt"
rgate --role implementer --turns 3 --model m
want_code 0 "no folder"
no_line "no folder"
has "$err" "gate: the launch was not recorded (no folder " "no folder"
[ ! -e "$c/wt/.slots" ] || fail "no folder: .slots was created"
[ ! -e "$c/wt" ] || fail "no folder: the worktrees root was created"
reset_ledger

echo "== launch: a record that cannot be written never fails the gate"
rm -f "$L"
plain_of --issue 21 --role implementer --turns 3
mkdir "$L"
rgate --issue 21 --role implementer --turns 3 --model m --tokens 5
same_as_plain "record is a folder"
has "$err" "gate: the launch was not recorded (" "record is a folder"
has "$out" 'gate: spent on #21: $0.00' "record is a folder"
rmdir "$L"
reset_ledger

echo "== launch: a role alone is a usage error"
gate --role implementer; want_code 2 "role alone"
has "$err" "usage" "role alone"
rgate --role implementer
want_code 2 "role alone writes nothing"
no_line "role alone"

echo "== the spend line is the same with tokens and launch lines in the record"
# iteration 107 (#534): the previous reader of the record skips the kinds tokens and launch; its spend of #21 does not change
reset_ledger
gate --issue 21; want_code 0 "spent, before"
spent_before=$(grep '^gate: spent on #21:' "$c/out.txt")
[ -n "$spent_before" ] || fail "spent: no spent line: $(cat "$c/out.txt")"
{
  printf 'tokens\t2026-11-10T06:30:00Z\t2026-11-10T06:00:00Z\t1\t21\tusage\t\t1000\t200\t30000\t4000\n'
  printf 'tokens\t2026-11-10T06:30:00Z\t2026-11-10T06:00:00Z\t1\t21\tmodel\tm-big\t1000\t200\t30000\t4000\n'
  printf 'launch\t2026-11-10T06:20:00Z\t2026-11-10T06:00:10Z\t1\timplementer\tm-big\t10\t3000\t600000\t21\t\n'
  printf 'launch\t2026-11-10T06:21:00Z\t\t1\tcodeReviewer\tm-big\t\t\t\t21\t\n'
} >> "$L"
gate --issue 21; want_code 0 "spent, with tokens and launch lines"
spent_after=$(grep '^gate: spent on #21:' "$c/out.txt")
[ "$spent_before" = "$spent_after" ] || fail "spent: [$spent_before] before, [$spent_after] with tokens and launch lines"
gate --issue 21 --slot 1; want_code 0 "working minutes, with tokens and launch lines"
reset_ledger

echo "== rate limit (iteration 130, #446)"
# the clock is T0 + 60 s; a GraphQL reset 720 s later is 12 min away
rl_now=$((T0 + 60))
rl_stamp() { # the UTC stamp of $1 seconds since 1970, from a fixed base
  local d=$(( $1 - 1794297600 )) h m s
  h=$(( 8 + d / 3600 )); m=$(( (d % 3600) / 60 )); s=$(( d % 60 ))
  printf '2026-11-10T%02d:%02d:%02dZ' "$h" "$m" "$s"
}
rl_gate() { # rl_gate <rate_limit answer file or empty>: the gate for #7 against a rate-limited graphql
  local before after
  before=$(snap); : > "$GH_LOG"
  (cd "$main" && PATH="$tmp/bin:$PATH" GH_RATE=1 GH_RATE_FIX="$1" bash "$G" --issue 7) > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  err=$(cat "$c/err.txt"); out=$(cat "$c/out.txt")
  after=$(snap)
  [ "$before" = "$after" ] || fail "rate limit: the tree, the ledger or a ref changed"
}
rl_want() { # rl_want <case> <text after the colon> <calls...>
  local what=$1 text=$2 calls
  shift 2
  [ "$code" = 2 ] || fail "$what: exit $code, 2 expected ($out / $err)"
  [ "$err" = "gate: cannot check: the epic of #7 could not be read: $text" ] || fail "$what: standard error is [$err]"
  calls=$(printf '%s\n' "$@")
  [ "$(awk '{ print $1, $2 }' "$GH_LOG")" = "$calls" ] || fail "$what: the calls are [$(tr '\n' ';' < "$GH_LOG")]"
}
printf '{"resources":{"core":{"limit":5000,"remaining":4000,"reset":%s,"used":1},"graphql":{"limit":5000,"remaining":0,"reset":%s,"used":5000}}}\n' $((rl_now + 3000)) $((rl_now + 720)) > "$c/rl.json"
rl_gate "$c/rl.json"
rl_want "graphql limit" "GitHub rate limit exceeded (the GraphQL limit); it resets at $(rl_stamp $((rl_now + 720))), in 12 min" "api graphql" "api rate_limit"
printf '{"resources":{"core":{"limit":5000,"remaining":0,"reset":%s,"used":5000},"graphql":{"limit":5000,"remaining":10,"reset":%s,"used":1}}}\n' $((rl_now + 300)) $((rl_now + 3000)) > "$c/rl.json"
rl_gate "$c/rl.json"
rl_want "rest limit" "GitHub rate limit exceeded (the REST limit); it resets at $(rl_stamp $((rl_now + 300))), in 5 min" "api graphql" "api rate_limit"
printf '{"resources":{"core":{"limit":5000,"remaining":10,"reset":%s,"used":1},"graphql":{"limit":5000,"remaining":10,"reset":%s,"used":1}}}\n' $((rl_now + 300)) $((rl_now + 3000)) > "$c/rl.json"
rl_gate "$c/rl.json"
rl_want "secondary limit" "GitHub rate limit exceeded (a secondary limit; GitHub names no time, 60 s assumed); it resets at $(rl_stamp $((rl_now + 60))), in 1 min" "api graphql" "api rate_limit"
rl_gate ""
rl_want "no rate_limit answer" "GitHub rate limit exceeded (the reset time could not be read; 60 s assumed); it resets at $(rl_stamp $((rl_now + 60))), in 1 min" "api graphql" "api rate_limit"
# a failure that is not a limit keeps today's reason and makes no rate_limit call
: > "$GH_LOG"
(cd "$main" && PATH="$tmp/bin:$PATH" GH_FAIL=1 bash "$G" --issue 7) > "$c/out.txt" 2> "$c/err.txt"; code=$?
[ "$code" = 2 ] || fail "plain failure: exit $code"
grep -q 'could not be read: fake gh: boom' "$c/err.txt" || fail "plain failure: the reason changed: $(cat "$c/err.txt")"
! grep -q rate_limit "$GH_LOG" || fail "plain failure: api rate_limit was called"

echo "== the epic cache (iteration 130, #446)"
KEEP_CACHE=1
CF="$c/wt/.slots/cache/epic-of-7.tsv"
at_s() { echo $((T0 + $1)) > "$NIGHTMILL_CLOCK_FILE"; }
ncalls() { wc -l < "$GH_LOG" | tr -d ' '; }
cache_reset() { rm -rf "$c/wt/.slots/cache"; reset_ledger; set_cfg ""; epic epic-none.json; }
cache_reset
at_s 60
gate --issue 7; want_code 0 "cache: first call"
[ "$(ncalls)" = 1 ] || fail "cache: the first call made $(ncalls) calls, 1 expected"
last_lines "cache: first call" "gate: go"
[ -f "$CF" ] || fail "cache: no file $CF after a read"
[ "$(cat "$CF")" = "$(printf '%s\t%s\t%s' $((T0 + 60)) "" 0)" ] || fail "cache: the file holds [$(cat "$CF" | od -c | head -3 | tr '\n' ' ')]"
[ "$(wc -l < "$CF" | tr -d ' ')" = 1 ] || fail "cache: the file is not one line"
at_s 359
gate --issue 7; want_code 0 "cache: inside the window"
[ "$(ncalls)" = 0 ] || fail "cache: a call inside the window asked GitHub ($(ncalls) calls)"
last_lines "cache: inside the window" "gate: go"
at_s 360
gate --issue 7; want_code 0 "cache: at the window"
[ "$(ncalls)" = 1 ] || fail "cache: a call at the window's end made $(ncalls) calls, 1 expected"
[ "$(cut -f1 "$CF")" = $((T0 + 360)) ] || fail "cache: the file was not renewed: $(cat "$CF")"

echo "== the epic cache: a pause set on GitHub stops a run within the window"
cache_reset
at_s 60
gate --issue 7; want_code 0 "pause: before"
epic epic-paused.json
at_s 359
gate --issue 7; want_code 0 "pause: inside the window (the old answer)"
[ "$(ncalls)" = 0 ] || fail "pause: asked inside the window"
at_s 360
gate --issue 7; want_code 4 "pause: at the window's end"
has "$all" "gate: paused: epic #5 has the label paused" "pause: at the window's end"
[ "$(ncalls)" = 1 ] || fail "pause: no new question at the window's end"

echo "== the epic cache: a paused answer is kept too"
cache_reset
epic epic-paused.json
at_s 60
gate --issue 7; want_code 4 "paused kept: first"
[ "$(cat "$CF")" = "$(printf '%s\t5\t1' $((T0 + 60)))" ] || fail "paused kept: the file holds [$(cat "$CF")]"
epic epic-open.json
at_s 70
gate --issue 7; want_code 4 "paused kept: second"
has "$all" "gate: paused: epic #5 has the label paused" "paused kept: second"
[ "$(ncalls)" = 0 ] || fail "paused kept: asked again inside the window"

echo "== the epic cache: one file per issue"
cache_reset
at_s 60
gate --issue 7; want_code 0 "per issue: 7"
gate --issue 8; want_code 0 "per issue: 8"
[ "$(ncalls)" = 1 ] || fail "per issue: #8 did not ask GitHub"
[ -f "$c/wt/.slots/cache/epic-of-8.tsv" ] || fail "per issue: no file for #8"
gate --issue 7; want_code 0 "per issue: 7 again"
[ "$(ncalls)" = 0 ] || fail "per issue: #7 asked again"
others=$(find "$c/wt/.slots" -type f ! -path "$c/wt/.slots/cache/epic-of-7.tsv" ! -path "$c/wt/.slots/cache/epic-of-8.tsv" ! -path "$L" | wc -l | tr -d ' ')
[ "$others" = 0 ] || fail "per issue: another file under .slots: $(find "$c/wt/.slots" -type f | tr '\n' ' ')"
ledger_after=$(cksum < "$L"); [ "$ledger_after" = "$(cksum < "$fx/ledger.tsv")" ] || fail "per issue: the ledger changed"

echo "== the epic cache: a window of 0 and a window set"
set_cfg '"limits": { "epicCacheSeconds": 0 }'
rm -rf "$c/wt/.slots/cache"
at_s 60
gate --issue 7; want_code 0 "window 0: first"
gate --issue 7; want_code 0 "window 0: second"
[ "$(ncalls)" = 1 ] || fail "window 0: the second call made $(ncalls) calls, 1 expected"
[ ! -e "$c/wt/.slots/cache" ] || fail "window 0: a file was written: $(find "$c/wt/.slots/cache" | tr '\n' ' ')"
set_cfg '"limits": { "epicCacheSeconds": 10 }'
gate --issue 7; want_code 0 "window 10: first"
at_s 69
gate --issue 7; want_code 0 "window 10: inside"
[ "$(ncalls)" = 0 ] || fail "window 10: asked inside the window"
at_s 70
gate --issue 7; want_code 0 "window 10: at the end"
[ "$(ncalls)" = 1 ] || fail "window 10: did not ask at the end of the window"
set_cfg '"limits": { "epicCacheSeconds": 3600 }'
rm -rf "$c/wt/.slots/cache"
at_s 60
gate --issue 7; want_code 0 "window 3600: first"
at_s 3659
gate --issue 7; want_code 0 "window 3600: inside"
[ "$(ncalls)" = 0 ] || fail "window 3600: asked inside the window"
set_cfg ""

echo "== the epic cache: bad values"
bad_c() { # bad_c <value as written in the config> <value as shown>
  set_cfg "\"limits\": { \"epicCacheSeconds\": $1 }"
  gate --issue 7
  want_code 2 "bad epicCacheSeconds ($1)"
  has "$all" "gate: cannot check: limits.epicCacheSeconds must be a whole number from 0 to 3600, got $2" "bad epicCacheSeconds ($1)"
  [ "$(ncalls)" = 0 ] || fail "bad epicCacheSeconds ($1): gh was called"
}
bad_c -1 -1
bad_c 3601 3601
bad_c 2.5 2.5
bad_c '"300"' '"300"'
bad_c null null
bad_c true true
set_cfg ""

echo "== the epic cache: only a successful read is kept"
cache_reset
at_s 60
GH_FAIL=1; export GH_FAIL
gate --issue 7; want_code 2 "failed read"
unset GH_FAIL
[ ! -e "$CF" ] || fail "failed read: a file was written"
gate --issue 7; want_code 0 "after a failed read"
[ "$(ncalls)" = 1 ] || fail "after a failed read: no new question"
rm -rf "$c/wt/.slots/cache"
rl_gate ""
[ "$code" = 2 ] || fail "rate-limited read: exit $code"
[ ! -e "$CF" ] || fail "rate-limited read: a file was written"
gate --issue 7; want_code 0 "after a rate-limited read"
[ "$(ncalls)" = 1 ] || fail "after a rate-limited read: no new question"

echo "== the epic cache: an answer past its window is not used while GitHub rate-limits"
at_s 400
rl_gate ""
[ "$code" = 2 ] || fail "stale answer, rate-limited: exit $code (an old answer was used)"

echo "== the epic cache: a bad file is ignored"
cache_reset
at_s 60
mkdir -p "$c/wt/.slots/cache"
for bad_line in 'garbage' "$(printf '%s\t\t2' $((T0 + 50)))" "$(printf '%s\tx\t0' $((T0 + 50)))" "$(printf '%s\t\t0\textra' $((T0 + 50)))" "$(printf '%s\t\t0' $((T0 + 500)))"; do
  printf '%s\n' "$bad_line" > "$CF"
  gate --issue 7; want_code 0 "bad file [$bad_line]"
  [ "$(ncalls)" = 1 ] || fail "bad file [$bad_line]: not asked again"
done
rm -f "$CF"; mkdir "$CF"
gate --issue 7; want_code 0 "directory in place of the file"
[ "$(ncalls)" = 1 ] || fail "directory in place of the file: not asked again"
rm -rf "$CF"

echo "== the epic cache: without the folder .slots GitHub is asked every time"
cache_reset
mv "$c/wt/.slots" "$c/wt/.slots.off"
at_s 60
gate --issue 7; want_code 0 "no .slots: first"
gate --issue 7; want_code 0 "no .slots: second"
[ "$(ncalls)" = 1 ] || fail "no .slots: the second call made $(ncalls) calls, 1 expected"
[ ! -e "$c/wt/.slots" ] || fail "no .slots: the gate made the folder"
mv "$c/wt/.slots.off" "$c/wt/.slots"
unset KEEP_CACHE
at_s 60
echo $((T0 + 60)) > "$NIGHTMILL_CLOCK_FILE"

echo "== usage"
gate --turns 3; want_code 2 "turns without role"
has "$err" "usage" "turns without role"
gate --issue x; want_code 2 "issue x"
has "$err" "usage" "issue x"
gate --role tester; want_code 2 "role without turns"
gate --bogus; want_code 2 "unknown option"
gate --help; want_code 0 "help"
has "$out" "gate.sh" "help"

# --- iteration 148 (#528): the stop record and the grant (docs/specs/iteration-148-one-more-run-grant.md, 1, 2, 5) ---
DB="$main/.git/nightmill/state.db"
db_on() { mkdir -p "$(dirname "$DB")"; : > "$DB"; }
# lrec <kind> <when> <field 3> <field 4> <word> <text> <issue>: one line of 11 fields appended to the record
lrec() { printf '%s\t%s\t%s\t%s\t%s\t\t%s\t\t\t\t%s\n' "$@" >> "$L"; }
ST=2026-11-10T06:40:00Z; GT=2026-11-10T06:45:00Z
UT=$(stamp_at 60)
open_grant() { lrec stop "$ST" "" 1 cost "over the limit" "$1"; lrec grant "$GT" Alex "$ST" cost "" "$1"; }
use_grant() { lrec grant-use "$UT" "" "$GT" "" "" "$1"; }
GRANT_LINE="gate: grant: #21 has one more run, granted by Alex at $GT"
run_of_21() { printf 'run\t%s\t2026-11-10T08:30:00Z\t1\t/nightmill:next 21\t21\tok\t2026-11-10T08:30:00Z\t1000\t1.50\t3\n' "$(stamp_at 90)" >> "$L"; }

echo "== stopped: with the companion's database each word writes one stop line"
reset_ledger; db_on; clock_at 100
for w in cost minutes turns decision fix-rounds check-rounds undone-round story other; do
  RS=$((T0 + 60 * 60))
  rgate --issue 21 --slot 2 --stopped "$w" <<< "the reason of $w"
  want_code 0 "stopped $w"
  [ -z "$out$err" ] || fail "stopped $w: output: $out $err"
  [ "$nnew" = 1 ] || fail "stopped $w: $nnew lines written, 1 expected: $newlines"
  want=$(printf 'stop\t%s\t%s\t2\t%s\t\t%s\t\t\t\t21' "$(stamp_at 100)" "$(stamp_at 60)" "$w" "the reason of $w")
  [ "$newlines" = "$want" ] || fail "stopped $w: the line is [$newlines], [$want] expected"
  [ ! -s "$GH_LOG" ] || fail "stopped $w: gh was called"
done
RS=""
reset_ledger
rgate --issue 21 --stopped other <<< "no slot, no driver"
want=$(printf 'stop\t%s\t\t\tother\t\tno slot, no driver\t\t\t\t21' "$(stamp_at 100)")
[ "$newlines" = "$want" ] || fail "stopped without slot and driver: the line is [$newlines], [$want] expected"

echo "== stopped: none of the gate's checks is made"
set_cfg '"limits": { "paused": true, "minutesPerIssue": 0 }'
reset_ledger
rgate --issue 21 --stopped cost <<< "while paused"
want_code 0 "stopped while paused"
[ "$nnew" = 1 ] || fail "stopped while paused: $nnew lines written ($all)"
set_cfg ""

echo "== stopped: the reason is cleaned and cut to 200 characters"
reset_ledger
long=$(head -c 5000 /dev/zero | tr '\0' x)
rgate --issue 21 --stopped other <<< "$(printf 'a\tb\001c\nd')$long"
want_code 0 "stopped, long text"
[ "$nnew" = 1 ] || fail "stopped, long text: $nnew lines written ($all)"
want="abc d$(printf '%s' "$long" | head -c 195)"
[ "$(lf 7)" = "$want" ] || fail "stopped, long text: field 7 is [$(lf 7)]"
[ "$(printf '%s\n' "$newlines" | awk -F'\t' '{ print NF }')" = 11 ] || fail "stopped, long text: not 11 fields: $newlines"

echo "== stopped: a missing folder .slots is created, a record that cannot be written is a note"
rm -rf "$c/wt"
rgate --issue 21 --stopped cost <<< "no folder"
want_code 0 "stopped, no folder"
[ "$nnew" = 1 ] || fail "stopped, no folder: $nnew lines written ($all)"
rm -f "$L"; mkdir "$L"
rgate --issue 21 --stopped cost <<< "cannot write"
want_code 0 "stopped, cannot write"
[ -z "$out" ] || fail "stopped, cannot write: standard output: $out"
[ -n "$err" ] || fail "stopped, cannot write: no note on standard error"
rmdir "$L"; reset_ledger

echo "== stopped: an unknown word is a usage error"
rgate --issue 21 --stopped other <<< "x"
want_code 0 "stopped, a known word"
reset_ledger
rgate --issue 21 --stopped boredom <<< "x"
want_code 2 "stopped, unknown word"
has "$err" "usage" "stopped, unknown word"
no_line "stopped, unknown word"

echo "== stopped: without the companion's database nothing is written, printed or created"
rm -rf "$main/.git/nightmill"
rgate --issue 21 --stopped cost <<< "no companion"
want_code 0 "stopped, no database"
[ -z "$out$err" ] || fail "stopped, no database: output: $out $err"
no_line "stopped, no database"
# iteration 150 (#712): the three words of used-up rounds write no line without the database either
for w in fix-rounds check-rounds undone-round; do
  rgate --issue 21 --stopped "$w" <<< "no companion"
  want_code 0 "stopped $w, no database"
  [ -z "$out$err" ] || fail "stopped $w, no database: output: $out $err"
  no_line "stopped $w, no database"
done
rm -rf "$c/wt"
rgate --issue 21 --stopped cost <<< "no companion"
want_code 0 "stopped, no database and no folder"
[ ! -e "$c/wt" ] || fail "stopped, no database: the folder was created"
[ ! -e "$DB" ] || fail "stopped, no database: the database was created"
reset_ledger

echo "== stopped: companion.database says where the database is"
set_cfg '"companion": { "database": "data/c.db" }'
db_on
rgate --issue 21 --stopped cost <<< "other place"
want_code 0 "stopped, database elsewhere"
no_line "stopped, only the default database is there"
mkdir -p "$main/data"; echo "this is not a database" > "$main/data/c.db"
rgate --issue 21 --stopped cost <<< "other place"
want_code 0 "stopped, configured database"
[ "$nnew" = 1 ] || fail "stopped, configured database: $nnew lines written ($all)"
[ "$(cat "$main/data/c.db")" = "this is not a database" ] || fail "stopped: the database file was changed"
rm -rf "$main/data"; set_cfg ""; reset_ledger

echo "== grant: an open grant counts no cost and no minutes, and the gate names it"
set_cfg '"limits": { "costPerIssueUsd": 4 }'
reset_ledger
gate --issue 21; want_code 3 "no grant yet"
open_grant 21
clock_at 500
gate --issue 21 --slot 1
want_code 0 "open grant"
last_lines "open grant" "$GRANT_LINE" 'gate: spent on #21: $0.00 of $4.00' "gate: go"
gate --issue 21 --role tester --turns 151
want_code 3 "open grant: the turns of a role are the configured ones"
lrec stop 2026-11-10T06:50:00Z "" 1 cost "again" 21
gate --issue 21; want_code 3 "a new stop makes the unused grant lapse"
reset_ledger
lrec stop 2026-11-10T06:30:00Z "" 1 cost "first" 21
lrec stop "$ST" "" 1 cost "second" 21
lrec grant "$GT" Alex 2026-11-10T06:30:00Z cost "" 21
gate --issue 21; want_code 3 "a grant for an earlier stop is not open"

echo "== grant: another issue over its cost is refused all the time"
set_cfg '"limits": { "costPerIssueUsd": 3 }'
reset_ledger; open_grant 21
gate --issue 21; want_code 0 "granted issue"
gate --issue 12; want_code 3 "the issue without a grant"
use_grant 21
gate --issue 12; want_code 3 "the issue without a grant, the other grant in use"
set_cfg '"limits": { "costPerIssueUsd": 4 }'

echo "== grant: in use, cost and minutes count from the grant-use line"
reset_ledger; open_grant 21; use_grant 21
clock_at 239
gate --issue 21 --slot 1
want_code 0 "in use, 179 minutes after the grant-use"
last_lines "in use" "$GRANT_LINE" 'gate: spent on #21: $0.00 of $4.00' "gate: go"
clock_at 240
gate --issue 21 --slot 1
want_code 3 "in use, 180 minutes after the grant-use"
has "$all" "has been worked on for 180 minutes" "in use, minutes"

echo "== grant: the use ends with the run line, a stop or a grant-end"
clock_at 100
run_of_21
gate --issue 21
want_code 3 "after the run line"
has "$all" '#21 has spent $5.50 in headless runs' "after the run line"
reset_ledger; open_grant 21; use_grant 21
gate --issue 21; want_code 0 "in use before the stop"
lrec stop "$(stamp_at 90)" "" 1 cost "again" 21
gate --issue 21; want_code 3 "after a stop"
reset_ledger; open_grant 21; use_grant 21
gate --issue 21; want_code 0 "in use before the grant-end"
lrec grant-end "$(stamp_at 90)" "" "$GT" "" "" 21
gate --issue 21; want_code 3 "after a grant-end"

echo "== grant, rounds: a grant for used-up rounds passes the cost for one run of one issue (iteration 150, #712)"
rounds_in_use() {
  reset_ledger
  lrec stop "$ST" "" 1 fix-rounds "fix rounds used up: 1 blocking finding is open on PR #12" 21
  gate --issue 21; want_code 3 "fix-rounds, no grant yet"
  lrec grant "$GT" Alex "$ST" fix-rounds "" 21
  use_grant 21
  gate --issue 21; want_code 0 "fix-rounds grant in use"
  last_lines "fix-rounds grant in use" "$GRANT_LINE" 'gate: spent on #21: $0.00 of $4.00' "gate: go"
}
rounds_in_use
lrec grant-end "$(stamp_at 90)" "" "$GT" "" "" 21
gate --issue 21; want_code 3 "fix-rounds, after the grant-end"
rounds_in_use
lrec stop "$(stamp_at 90)" "" 1 fix-rounds "fix rounds used up: 1 blocking finding is open on PR #12" 21
gate --issue 21; want_code 3 "fix-rounds, after a new stop"

echo "== grant: the pause flag and the paused epic still stop a granted run"
for state in open in-use; do
  set_cfg '"limits": { "costPerIssueUsd": 4 }'
  reset_ledger; open_grant 21
  [ "$state" = open ] || use_grant 21
  clock_at 100
  epic epic-none.json
  gate --issue 21; want_code 0 "$state grant, not paused"
  has "$out" "$GRANT_LINE" "$state grant, not paused"
  set_cfg '"limits": { "costPerIssueUsd": 4, "paused": true }'
  gate --issue 21; want_code 1 "$state grant, limits.paused"
  has "$all" "gate: paused: limits.paused is true" "$state grant, limits.paused"
  set_cfg '"limits": { "costPerIssueUsd": 4 }'
  epic epic-paused.json
  gate --issue 21; want_code 4 "$state grant, paused epic"
  epic epic-none.json
done

echo "== finished: a granted run that ends writes one grant-end line"
reset_ledger; open_grant 21; use_grant 21; db_on; clock_at 120
rgate --issue 21 --finished
want_code 0 "finished"
[ -z "$out$err" ] || fail "finished: output: $out $err"
[ "$nnew" = 1 ] || fail "finished: $nnew lines written, 1 expected: $newlines"
want=$(printf 'grant-end\t%s\t\t%s\t\t\t\t\t\t\t21' "$(stamp_at 120)" "$GT")
[ "$newlines" = "$want" ] || fail "finished: the line is [$newlines], [$want] expected"
ev_check "finished event" "$EVF" "$L"
[ "$(awk -F'\t' '{ print $2 "|" $4 "|" $5 }' "$EVF" | tail -n 1)" = "grant-end|interactive|21" ] || fail "finished event: the last event is $(tail -n 1 "$EVF")"
gate --issue 21; want_code 3 "after finished the cost counts again"
rgate --issue 21 --finished
want_code 0 "finished twice"; no_line "finished twice"
reset_ledger; open_grant 21
rgate --issue 21 --finished
want_code 0 "finished, open grant"; no_line "finished, open grant"
reset_ledger
rgate --issue 21 --finished
want_code 0 "finished, no grant"; no_line "finished, no grant"
rm -rf "$c/wt"
rgate --issue 21 --finished
want_code 0 "finished, no folder"; [ ! -e "$c/wt" ] || fail "finished: the folder was created"
reset_ledger; open_grant 21; use_grant 21
chmod 444 "$L"
if [ ! -w "$L" ]; then
  rgate --issue 21 --finished
  want_code 0 "finished, cannot write"
  [ -z "$out" ] || fail "finished, cannot write: standard output: $out"
  [ -n "$err" ] || fail "finished, cannot write: no note on standard error"
fi
chmod 644 "$L"
rgate --issue 21 --stopped cost --finished <<< "x"
want_code 2 "finished with stopped"
has "$err" "usage" "finished with stopped"
no_line "finished with stopped"
rm -rf "$main/.git/nightmill"; set_cfg ""; reset_ledger; clock_at 1

echo "smoke-gate.sh: ok"
