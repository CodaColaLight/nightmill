#!/usr/bin/env bash
# tests/smoke-drive-stuck.sh - scripts/drive.sh stops after repeated runs without progress, reconciles at its start what
# an earlier run left, and counts the crashed runs (iteration 136, #168;
# docs/specs/iteration-136-loop-circuit-breaker.md, "Tests"). The fake gh, the fake claude and the helpers are read from
# tests/smoke-drive.sh (from "# --- the fake gh ---" up to the FIX line). Needs bash and awk, no network.
# shellcheck disable=SC2034,SC2154  # the variables of the setup loaded with eval below
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
D="$here/scripts/drive.sh"
smoke="$here/tests/smoke-drive.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-drive-stuck.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp/runs"
mkdir -p "$TMPDIR" "$tmp/bin"
fx="$here/tests/fixtures/drive"
fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$D" ] || fail "scripts/drive.sh does not exist"
setup=$(awk '/^# --- the fake gh ---/ { on = 1 } on { print } on && /^FIX=/ { exit }' "$smoke")
case "$setup" in *"new_case()"*"drive()"*"FIX="*) ;; *) fail "tests/smoke-drive.sh no longer holds the setup this test reads" ;; esac
eval "$setup"

BASE='"summaryIssue": 9, "maxMinutes": 60'
CFG="\"unattended\": { $BASE }"
keyed() { printf '"unattended": { %s, "maxRunsWithoutProgress": %s }' "$BASE" "$1"; }
OLD=2020-01-01T00:00:00Z

# row <number> <status> <label> <title> [priority]: one item of the board of this case
row() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "${5-}" "$3" "$4" >> "$BOARD"; }
# loop_board <stories, at most 4>: one Ready bug (#11) and the Approved stories #21, #22, ... in the order of their
# priorities, so that no two tie
loop_board() {
  : > "$BOARD"
  row 11 Ready bug "[Bug] Crash on start"
  local i p=(Critical High Medium Low)
  for ((i = 1; i <= $1; i++)); do row $((20 + i)) Approved story "[Story] Part $i" "${p[$((i - 1))]}"; done
}
# issue <n> <updatedAt> <login>...: what gh issue view <n> --json assignees,updatedAt answers
issue() {
  local n=$1 at=$2 l="" a
  shift 2
  for a in "$@"; do l="$l${l:+,}{\"login\":\"$a\"}"; done
  printf '{"assignees":[%s],"updatedAt":"%s"}\n' "$l" "$at" > "$ISSUES/$n.json"
}
# left <n> <title>: an item at In progress, assigned to the driver's login, not updated for long
left() { row "$1" "In progress" story "$2"; issue "$1" "$OLD" agent; }
# pr_row <number> <state> <closing issue or 0> <head commit> <head branch> <title>
pr_row() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$@" >> "$PRS"; }
slot() { (cd "$main" && PATH="$tmp/bin:$PATH" GH_LOG=/dev/null bash "$here/scripts/slot.sh" "$@") > "$c/slot.out" 2> "$c/slot.err" || fail "setup: slot.sh $*: $(cat "$c/slot.err" "$c/slot.out")"; }
# take <slot> <issue or ''>: the slot is busy on feat/s<slot>
take() {
  if [ -n "$2" ]; then slot --take "feat/s$1" --slot "$1" --issue "$2" --kind story --skip-warmup
  else slot --take "feat/s$1" --slot "$1" --skip-warmup; fi
}
fresh_report() { slot --report working --slot "$1" --skill next --role worker; }
old_report() {
  fresh_report "$1"
  local m="$c/wt/.slots/slot-$1.json"
  sed 's/"reported": "[^"]*"/"reported": "2020-01-01T00:00:00"/' "$m" > "$m.new" && mv "$m.new" "$m"
  grep -q '"reported": "2020-01-01T00:00:00"' "$m" || fail "setup: the report of slot $1 was not made old"
}
# stuck_case [config] [slots]: a new case with an empty board; the driver's clock is the real time
stuck_case() {
  new_case "${1-$CFG}" "${2:-2}"
  date +%s > "$NIGHTMILL_CLOCK_FILE"
  : > "$BOARD"
}
count() { grep -c -- "$1" "$GH_LOG" 2>/dev/null || true; }
untouched() { # untouched <n> <what>
  [ "$(count "^issue edit $1 ")" = 0 ] || fail "$2: #$1 was labelled"
  [ "$(count "^issue comment $1 ")" = 0 ] || fail "$2: a comment was posted on #$1"
}
text_of() { printf 'Left by an earlier run: this issue is at In progress with no pull request, and %s. Labelled blocked; the board status and the work are left as they are for the maintainer.' "$1"; }
labelled() { # labelled <n> <where> <what>: one label, one comment with the text of decision 8, the line on standard output
  [ "$(count "^issue edit $1 --add-label blocked\$")" = 1 ] || fail "$3: #$1 was not labelled blocked once; $(cat "$c/err.txt" "$c/out.txt" | head -20)"
  [ "$(count "^issue comment $1 ")" = 1 ] || fail "$3: $(count "^issue comment $1 ") comments on #$1, 1 expected"
  [ "$(cat "$COMMENT.$1")" = "$(text_of "$2")" ] || fail "$3: the comment on #$1 is: $(cat "$COMMENT.$1")"
  grep -qxF "drive: #$1: left by an earlier run. Labelled blocked." "$c/out.txt" || fail "$3: no line that #$1 was left by an earlier run"
}
line() { grep -qxF -- "$2" "$1" || fail "$3: no line '$2' in $(basename "$1"): $(head -30 "$1")"; }
reason_of() { echo "$1 runs in a row made no commit and changed no board status (unattended.maxRunsWithoutProgress)"; }
tripped() { # tripped <calls> <k> <what>
  [ "$(calls)" = "$1" ] || fail "$3: $(calls) claude calls, $1 expected"
  want_code 1 "$3"
  line "$c/out.txt" "drive: ended: $(reason_of "$2")" "$3"
  has "$COMMENT" "Ended: $(reason_of "$2")." "$3"
}

# ---------- criterion 1: the breaker ----------

echo "== breaker: three runs without progress end the driver run"
new_case "$CFG"; loop_board 3; script "cost:0.10" "cost:0.10" "cost:0.10" "cost:0.10"; drive
tripped 3 3 breaker
[ "$(count "^issue edit ")" = 0 ] || fail "breaker: the breaker labelled an item"
[ "$(count "^issue comment ")" = 1 ] || fail "breaker: a comment besides the summary"
audit breaker

echo "== breaker number: unattended.maxRunsWithoutProgress sets the number"
new_case "$(keyed 2)"; loop_board 3; script "cost:0.10"; drive
tripped 2 2 "breaker number"
audit "breaker number"

echo "== breaker: it also ends the run when nothing is left to pick"
new_case "$(keyed 1)"; loop_board 0; script "cost:0.10"; drive
tripped 1 1 "nothing left"
audit "nothing left"

echo "== status resets: a status change starts the count again"
new_case "$(keyed 2)"; loop_board 4; script "cost:0.10" "status:21:Review" "cost:0.10" "cost:0.10"; drive
tripped 4 2 "status resets"
audit "status resets"

echo "== commit resets: a commit starts the count again"
new_case "$(keyed 2)"; loop_board 4; script "cost:0.10" "commit:feat/x" "cost:0.10" "cost:0.10"; drive
tripped 4 2 "commit resets"
audit "commit resets"

echo "== a new branch without a commit is no progress"
new_case "$(keyed 2)"; loop_board 3; script "cost:0.10" "branch:feat/x" "cost:0.10"; drive
tripped 2 2 "branch is no commit"
audit "branch is no commit"

echo "== someone else's merge that the run fetched is no progress"
new_case "$(keyed 2)"; loop_board 3; script "cost:0.10" "merged:feat/y" "cost:0.10"; drive
tripped 2 2 "a merge is no commit"
audit "a merge is no commit"

echo "== a run whose board read fails and that made no commit is not judged"
new_case "$(keyed 2)"; loop_board 4; script "cost:0.10" "boardfail" "cost:0.10" "cost:0.10"; drive
tripped 3 2 "not judged"
audit "not judged"

echo "== limit counts: a run that a limit ended and that changed nothing counts"
new_case "$(keyed 1)"; : > "$BOARD"; row 21 Approved story "[Story] Add export" High; row 22 Approved story "[Story] Add import" Low
script "subtype:error_max_turns"; drive
tripped 1 1 "limit counts"
has "$COMMENT.21" "Stopped by a limit: the headless run reached its turn limit of 200" "limit counts"
has "$GH_LOG" "issue edit 21 --add-label blocked" "limit counts"
audit "limit counts"

# ---------- criterion 2: the leftovers of an earlier run ----------

echo "== a slot whose pull request merged is freed at the start"
stuck_case
take 1 ""
git -C "$c/wt/slot-1" commit -q --allow-empty -m work || fail "slot freed: setup commit"
pr_row 7 MERGED 0 "$(git -C "$c/wt/slot-1" rev-parse HEAD)" feat/s1 "Done work"
drive
want_code 0 "slot freed"; [ "$(calls)" = 0 ] || fail "slot freed: claude was called"
[ ! -e "$c/wt/.slots/slot-1.json" ] || fail "slot freed: slot 1 is still busy"
has "$c/out.txt" "drive: Slot 1 is free" "slot freed"
line "$COMMENT" "Leftovers at the start: slots freed 1 (1: feat/s1); items labelled blocked 0." "slot freed"
audit "slot freed"

echo "== a stuck item whose slot stalled gets the label and one comment"
stuck_case; left 40 "[Story] Left behind"; take 1 40; old_report 1; drive
want_code 0 "stuck, stalled slot"; [ "$(calls)" = 0 ] || fail "stuck, stalled slot: claude was called"
labelled 40 "slot 1 (branch feat/s1) has had no report for 30 minutes or more" "stuck, stalled slot"
line "$COMMENT" "Leftovers at the start: slots freed 0; items labelled blocked 1 (#40)." "stuck, stalled slot"
[ -f "$c/wt/.slots/slot-1.json" ] || fail "stuck, stalled slot: the slot was freed"
audit "stuck, stalled slot"

echo "== a stuck item whose take died"
stuck_case; left 40 "[Story] Left behind"
sleep 0.1 & dead=$!; wait "$dead"
mkdir -p "$c/wt/.slots"
printf '{\n  "slot": 1,\n  "branch": "feat/s1",\n  "since": "2020-01-01T00:00:00",\n  "issue": 40,\n  "issueKind": "story",\n  "state": "taking",\n  "pid": %s\n}\n' "$dead" > "$c/wt/.slots/slot-1.json"
drive
want_code 0 "stuck, dead take"
labelled 40 "the take of slot 1 (branch feat/s1) died" "stuck, dead take"
audit "stuck, dead take"

echo "== a stuck item without a slot"
stuck_case; left 40 "[Story] Left behind"; drive
want_code 0 "stuck, no slot"; [ "$(calls)" = 0 ] || fail "stuck, no slot: claude was called"
labelled 40 "no slot works on it" "stuck, no slot"
line "$COMMENT" "Leftovers at the start: slots freed 0; items labelled blocked 1 (#40)." "stuck, no slot"
has "$COMMENT" "Ended: nothing Ready or Approved." "stuck, no slot"
audit "stuck, no slot"

# every other item of this board is left alone; #40 is the control that the reconciliation ran, and its merged pull
# request on a spec/ branch does not save it
echo "== not stuck: items that somebody or something still holds are left alone"
stuck_case "$CFG" 3
left 40 "[Story] Control"
pr_row 30 MERGED 0 "" spec/iteration-1-control "docs: spec (#40)"
left 41 "[Story] Running slot"; take 1 41; fresh_report 1
left 51 "[Story] Slot without a report"; take 2 51
left 42 "[Story] Updated just now"; issue 42 "$(date -u +%Y-%m-%dT%H:%M:%SZ)" agent
row 43 "In progress" blocked "[Story] Labelled already"; issue 43 "$OLD" agent
left 44 "[Story] Open pull request"; pr_row 31 OPEN 44 "" feat/a "Work"
left 45 "[Story] Merged part"; pr_row 32 MERGED 0 "" feat/b "Part one (#45)"
left 46 "[Story] Somebody else"; issue 46 "$OLD" alex
left 49 "[Story] Two assignees"; issue 49 "$OLD" agent alex
row 47 Review story "[Story] In review"; issue 47 "$OLD" agent
left 48 "[Story] Paused epic"; export EPIC_FOR=48
row 50 "In progress" epic "[Epic] Big plan"; issue 50 "$OLD" agent
drive
want_code 0 "not stuck"
labelled 40 "no slot works on it" "not stuck (the control)"
for n in 41 42 43 44 45 46 47 48 49 50 51; do untouched "$n" "not stuck"; done
line "$COMMENT" "Leftovers at the start: slots freed 0; items labelled blocked 1 (#40)." "not stuck"
audit "not stuck"
unset EPIC_FOR

echo "== not stuck: a busy slot that names no issue"
stuck_case "$CFG" 3
left 40 "[Story] Control, stalled"; take 1 40; old_report 1
take 2 ""; fresh_report 2
left 42 "[Story] Maybe in the unnamed slot"
drive
want_code 0 "unnamed slot"
labelled 40 "slot 1 (branch feat/s1) has had no report for 30 minutes or more" "unnamed slot (the control)"
untouched 42 "unnamed slot"
audit "unnamed slot"

echo "== not stuck: one of the two slots of an item is running"
stuck_case "$CFG" 3
left 40 "[Story] Control"
left 41 "[Story] Stalled and running"; take 1 41; old_report 1; take 2 41; fresh_report 2
drive
want_code 0 "two slots"
labelled 40 "no slot works on it" "two slots (the control)"
untouched 41 "two slots"
audit "two slots"

echo "== the label cannot be added: no comment"
stuck_case; left 40 "[Story] Left behind"; export GH_EDIT_FAIL=1; drive
want_code 0 "label fails"
has "$c/out.txt" "The label blocked could not be added: " "label fails"
[ "$(count "^issue comment 40 ")" = 0 ] || fail "label fails: a comment was posted on #40"
audit "label fails"

echo "== the pull requests cannot be read: no item is judged"
stuck_case; left 40 "[Story] Left behind"; export GH_PR_FAIL=1; drive
want_code 0 "not checked"
untouched 40 "not checked"
has "$COMMENT" "Not checked: the pull requests." "not checked"
audit "not checked"

echo "== an item that cannot be read is not judged, the others are"
stuck_case; left 40 "[Story] Left behind"; left 41 "[Story] Unreadable"; export GH_VIEW_FAIL=41; drive
want_code 0 "view fails"
labelled 40 "no slot works on it" "view fails"
untouched 41 "view fails"
line "$COMMENT" "Leftovers at the start: slots freed 0; items labelled blocked 1 (#40). Not checked: #41." "view fails"
audit "view fails"

echo "== a paused project is not touched; after the pause the item is labelled"
stuck_case "$CFG, \"limits\": { \"paused\": true }"; left 40 "[Story] Left behind"; drive
want_code 1 paused
untouched 40 paused
hasnt "$COMMENT" "Leftovers at the start:" paused
sed 's/"paused": true/"paused": false/' "$main/.claude/nightmill.json" > "$c/cfg.new" && cp "$c/cfg.new" "$main/.claude/nightmill.json"
git -C "$main" commit -q -am unpause && git -C "$main" push -q origin main 2>/dev/null || fail "paused: setup unpause"
drive
want_code 0 "after the pause"
labelled 40 "no slot works on it" "after the pause"
audit "after the pause"

echo "== a driver run that cannot start for want of a slot still reports what it reconciled"
stuck_case "$CFG" 1
left 40 "[Story] Left behind"; take 1 40; old_report 1
row 21 Approved story "[Story] Add export"
sleep 0.1 & dead=$!; wait "$dead"
printf '%s\n2026-11-10T00:00:00Z\n' "$dead" > "$main/.git/nightmill-drive.lock"
drive
want_code 1 "could not start"; [ "$(calls)" = 0 ] || fail "could not start: claude was called"
has "$c/err.txt" "drive: cannot start: no free slot" "could not start"
labelled 40 "slot 1 (branch feat/s1) has had no report for 30 minutes or more" "could not start"
has "$COMMENT" "Did not start: no free slot" "could not start"
line "$COMMENT" "Leftovers at the start: slots freed 0; items labelled blocked 1 (#40)." "could not start"
line "$COMMENT" "Crashed driver runs: 1 (started 2026-11-10T00:00:00Z, pid $dead); it posted no end summary." "could not start"
audit "could not start"

# ---------- criterion 3: crashed runs and driver runs ----------

# after_cost: the line right after the Cost: line of the summary
after_cost() { awk 'f { print; exit } /^Cost: / { f = 1 }' "$COMMENT"; }
crashed() { # crashed <line> <what>: the line, right after the Cost: line
  [ "$(after_cost)" = "$1" ] || fail "$2: the line after Cost: is '$(after_cost)', '$1' expected"
}

echo "== a run that exits non-zero is counted as crashed"
new_case "$CFG"; board board-loop.tsv; script "status:11:Review pr:101:OPEN:11" "exit:3"; drive
want_code 1 "crash, exit"
crashed "Crashed runs: 1 of 2 (2. /nightmill:next 21: exit 3)." "crash, exit"
audit "crash, exit"

echo "== a run without a result is counted as crashed"
new_case "$CFG"; board board-loop.tsv; script "nojson" "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"; drive
want_code 0 "crash, no result"
crashed "Crashed runs: 1 of 3 (1. /nightmill:fix all: no-result)." "crash, no result"
audit "crash, no result"

echo "== several crashes are listed, and a non-zero exit ends the run before the breaker"
new_case "$CFG"; loop_board 3; script "nojson" "nojson" "exit:3"; drive
want_code 1 "three crashes"
line "$c/out.txt" "drive: ended: claude exited 3 in /nightmill:next 22" "three crashes"
crashed "Crashed runs: 3 of 3 (1. /nightmill:fix all: no-result; 2. /nightmill:next 21: no-result; 3. /nightmill:next 22: exit 3)." "three crashes"
audit "three crashes"

echo "== a run ended by its turn limit did not crash"
new_case "$CFG"; board board-loop.tsv; script "status:11:Review pr:101:OPEN:11" "status:21:In_progress subtype:error_max_turns exit:1" "status:22:Done pr:122:MERGED:22"; drive
want_code 0 "no crash"
crashed "Crashed runs: none." "no crash"
audit "no crash"

echo "== a driver run that died without a summary is named"
new_case "$CFG"; board board-nothing.tsv
sleep 0.1 & dead=$!; wait "$dead"
printf '%s\n2026-11-10T00:00:00Z\n' "$dead" > "$main/.git/nightmill-drive.lock"
drive
want_code 0 "crashed driver"
line "$COMMENT" "Crashed driver runs: 1 (started 2026-11-10T00:00:00Z, pid $dead); it posted no end summary." "crashed driver"
crashed_at=$(grep -n -m1 '^Crashed driver runs: ' "$COMMENT" | cut -d: -f1)
processes_at=$(grep -n -m1 '^Processes: ' "$COMMENT" | cut -d: -f1)
[ "$crashed_at" -lt "$processes_at" ] || fail "crashed driver: the line is not before the Processes: line"
audit "crashed driver"

# ---------- iteration 141 (#521): an issue that waits for another one ----------

# held_case: a new case with an empty board; #90, at Review, is what the others wait for (its card is its board status)
held_case() {
  new_case "$CFG"; : > "$BOARD"
  export DEPS_FIX="$c/deps.tsv"
  printf '90\tOPEN\t-\tboard\t-\t-\n' > "$DEPS_FIX"
  row 90 Review story "[Story] The base"
}
waits() { printf '%s\tOPEN\t-\tboard\tDepends on: #90\t-\n' "$1" >> "$DEPS_FIX"; }
said_once() { [ "$(grep -cxF -- "drive: not started: $1" "$c/out.txt")" = 1 ] || fail "$2: 'drive: not started: $1' is not printed once: $(head -30 "$c/out.txt")"; }

echo "== held: a waiting story is not run, the free one is; with the dependency Done it runs in the next round"
held_case; row 21 Approved story "[Story] Add export" High; waits 21; row 22 Approved story "[Story] Add import" Low
script "status:22:Done pr:122:MERGED:22 status:90:Done" "status:21:Done pr:121:MERGED:21"; drive
want_code 0 "held, later"
[ "$(sed -n 1p "$CLAUDE_LOG")" = "-p /nightmill:next 22 $FLAGS" ] || fail "held, later: first call: $(sed -n 1p "$CLAUDE_LOG")"
[ "$(sed -n 2p "$CLAUDE_LOG")" = "-p /nightmill:next 21 $FLAGS" ] || fail "held, later: second call: $(sed -n 2p "$CLAUDE_LOG")"
[ "$(calls)" = 2 ] || fail "held, later: $(calls) claude calls, 2 expected"
said_once '#21 waits for #90 (Review)' "held, later"
hasnt "$COMMENT" "Waiting for other issues:" "held, later"
audit "held, later"

echo "== held: with only waiting items the run ends and says so"
held_case; row 11 Ready bug "[Bug] Crash on start"; waits 11; row 21 Approved story "[Story] Add export" High; waits 21
drive
want_code 0 "only waiting"; [ "$(calls)" = 0 ] || fail "only waiting: claude was called"
why='nothing can start: every Ready bug and Approved story left waits for other issues'
line "$c/out.txt" "drive: ended: $why" "only waiting"
has "$COMMENT" "Ended: $why." "only waiting"
line "$COMMENT" "Waiting for other issues: #11 waits for #90 (Review); #21 waits for #90 (Review)." "only waiting"
not_run_at=$(grep -n -m1 '^Not run by the driver: ' "$COMMENT" | cut -d: -f1)
waiting_at=$(grep -n -m1 '^Waiting for other issues: ' "$COMMENT" | cut -d: -f1)
[ "$not_run_at" -lt "$waiting_at" ] || fail "only waiting: the line is not after 'Not run by the driver'"
said_once '#11 waits for #90 (Review)' "only waiting"
said_once '#21 waits for #90 (Review)' "only waiting"
audit "only waiting"

echo "== held: tried and waiting items; the line of a waiting one is printed once per run"
held_case; row 21 Approved story "[Story] Add export" High; row 22 Approved story "[Story] Add import" Low; waits 22
script "cost:0.10"; drive
want_code 0 "tried and waiting"; [ "$(calls)" = 1 ] || fail "tried and waiting: $(calls) claude calls, 1 expected"
why='nothing new to pick: every Ready bug and Approved story left was tried in this run or waits for other issues'
line "$c/out.txt" "drive: ended: $why" "tried and waiting"
said_once '#22 waits for #90 (Review)' "tried and waiting"
line "$COMMENT" "Waiting for other issues: #22 waits for #90 (Review)." "tried and waiting"
audit "tried and waiting"

echo "== held: the dependencies cannot be read, the run stops"
held_case; row 21 Approved story "[Story] Add export" High; export DEPS_MODE=fail; drive
want_code 1 "dependencies not read"; [ "$(calls)" = 0 ] || fail "dependencies not read: claude was called"
has "$c/err.txt" "drive: cannot start: the dependencies could not be read: fake gh: boom" "dependencies not read"
audit "dependencies not read"

# ---------- iteration 148 (#528): the stop record and the grant (docs/specs/iteration-148-one-more-run-grant.md, 2 and 10) ----------

# lrec <kind> <when> <field 3> <field 4> <word> <text> <issue>: one line of 11 fields appended to the record
lrec() { mkdir -p "$(dirname "$LEDGER")"; printf '%s\t%s\t%s\t%s\t%s\t\t%s\t\t\t\t%s\n' "$@" >> "$LEDGER"; }
# db_on: the file of companion.database exists (the stop record asks no more than that)
db_on() { mkdir -p "$main/.git/nightmill"; echo "this is not a database" > "$main/.git/nightmill/state.db"; }
SAT=2027-01-15T06:00:00Z
# granted <n> [who] [when granted]: #n was stopped by its cost and has an open grant
granted() {
  lrec stop "$SAT" "" "" cost "the limit was reached" "$1"
  lrec grant "${3:-2027-01-15T07:00:00Z}" "${2:-Alex}" "$SAT" cost "" "$1"
}
lines_of() { awk -F'\t' -v k="$1" -v n="$2" '$1 == k && $11 == n' "$LEDGER" | wc -l | tr -d ' '; }
of() { [ "$(lines_of "$1" "$2")" = "$3" ] || fail "$4: $(lines_of "$1" "$2") $1 lines of #$2, $3 expected: $(cat "$LEDGER")"; }
# last_stop <n>: "<field 5>|<field 7>" of the last stop line of #n
last_stop() { awk -F'\t' -v n="$1" '$1 == "stop" && $11 == n { l = $5 "|" $7 } END { print l }' "$LEDGER"; }
# steps_are <what> <prompt>...: exactly these claude calls, in this order, each with the default turns and budget
steps_are() {
  local what=$1 k=0 p
  shift
  [ "$(calls)" = "$#" ] || fail "$what: $(calls) claude calls, $# expected: $(cat "$CLAUDE_LOG" 2>/dev/null; head -c 600 "$c/err.txt")"
  for p in "$@"; do
    k=$((k + 1))
    [ "$(sed -n ${k}p "$CLAUDE_LOG")" = "-p /nightmill:$p $FLAGS" ] || fail "$what: call $k is '$(sed -n ${k}p "$CLAUDE_LOG")', /nightmill:$p expected"
  done
}
# grant_case [status] [config]: a new case with the database and the story #31 at this status
grant_case() { new_case "${2-$CFG}"; : > "$BOARD"; db_on; row 31 "${1:-In progress}" story "[Story] Granted"; }

echo "== grant, picked: the granted issue gets the prompt of its kind and status"
for pair in "Ready=spec" "Spec=spec" "Spec review=spec" "Approved=next" "In progress=next" "Review=next"; do
  grant_case "${pair%=*}"; granted 31; script "cost:0.10 claim:31"; drive
  want_code 0 "grant at ${pair%=*}"
  steps_are "grant at ${pair%=*}" "${pair#*=} 31"
  of grant-use 31 1 "grant at ${pair%=*}: the driver writes no grant-use of its own"
  audit "grant at ${pair%=*}"
done
new_case "$CFG"; : > "$BOARD"; db_on; row 11 Ready bug "[Bug] Crash on start"; granted 11; script "cost:0.10 claim:11"; drive
want_code 0 "granted bug"
steps_are "granted bug" "fix 11"
audit "granted bug"

echo "== grant, picked: before the bugs and the priorities, the oldest grant first"
grant_case "In progress"
row 11 Ready bug "[Bug] Crash on start"; row 21 Approved story "[Story] Add export" Critical; row 32 "In progress" story "[Story] Older" Low
granted 31; granted 32 Alex 2027-01-15T06:30:00Z
script "cost:0.10 claim:32" "cost:0.10 claim:31" "status:11:Review pr:101:OPEN:11" "status:21:Done pr:121:MERGED:21"; drive
want_code 0 "grant first"
steps_are "grant first" "next 32" "next 31" "fix all" "next 21"
audit "grant first"

echo "== grant, picked: not an issue that is off the board, Done or at Backlog"
grant_case "In progress"; row 41 Done story "[Story] Done"; row 42 Backlog story "[Story] Later"
granted 40; granted 41; granted 42; granted 31
script "cost:0.10 claim:31"; drive
want_code 0 "grant, not takeable"
steps_are "grant, not takeable" "next 31"
audit "grant, not takeable"

echo "== grant, picked: the full budget and the configured turns, whatever was spent"
grant_case "In progress" "$CFG, \"limits\": { \"costPerIssueUsd\": 5, \"turnsPerRole\": { \"session\": 150 } }"
mkdir -p "$(dirname "$LEDGER")"
printf 'run\t2027-01-14T08:00:00Z\t2027-01-14T07:00:00Z\t1\t/nightmill:next 31\t31\tok\t2027-01-14T07:30:00Z\t1000\t9.00\t3\n' >> "$LEDGER"
granted 31; script "cost:0.10 claim:31"; drive
want_code 0 "grant, budget"
[ "$(cat "$CLAUDE_LOG" 2>/dev/null)" = "-p /nightmill:next 31 --permission-mode manual --output-format json --max-turns 150 --max-budget-usd 5.00" ] ||
  fail "grant, budget: the call is '$(cat "$CLAUDE_LOG" 2>/dev/null)'"
audit "grant, budget"

echo "== grant, picked: a busy slot that names the issue counts as free for it"
stuck_case; db_on; row 31 "In progress" story "[Story] Granted"
take 1 31; fresh_report 1; take 2 ""; fresh_report 2
granted 31; script "cost:0.10 claim:31"; drive
want_code 0 "grant, its own slot"
steps_are "grant, its own slot" "next 31"
audit "grant, its own slot"

echo "== grant, summary: the steps that ran on a grant are named"
grant_case "In progress"; row 32 "In progress" story "[Story] Older"
granted 31 Kim; granted 32 Alex 2027-01-15T06:30:00Z
script "cost:0.10 claim:32" "cost:0.10 claim:31"; drive
want_code 0 "grant, summary"
grep -qxE 'Runs on a grant: #32 \(granted by Alex at 2027-01-15T06:30:00Z\), #31 \(granted by Kim at 2027-01-15T07:00:00Z\)\.?' "$COMMENT" ||
  fail "grant, summary: no line 'Runs on a grant: ...' with #32 and #31: $(head -30 "$COMMENT")"
a=$(grep -n -m1 '^Runs on a grant: ' "$COMMENT" | cut -d: -f1); b=$(grep -n -m1 '^Not run by the driver: ' "$COMMENT" | cut -d: -f1)
[ "$a" -lt "$b" ] || fail "grant, summary: the line is not before 'Not run by the driver'"
new_case "$CFG"; loop_board 1; db_on; script "status:11:Review pr:101:OPEN:11" "status:21:Done pr:121:MERGED:21"; drive
want_code 0 "no grant, summary"
hasnt "$COMMENT" "Runs on a grant" "no grant, summary"

# unpause: the pause a step or a case committed is taken back
unpause() {
  sed 's/"paused": true/"paused": false/' "$main/.claude/nightmill.json" > "$c/cfg.new" && cp "$c/cfg.new" "$main/.claude/nightmill.json"
  git -C "$main" commit -q -am unpause && git -C "$main" push -q origin main 2>/dev/null || fail "setup: unpause"
}

echo "== grant, not claimed: a step that ends before its claim leaves the grant open, and the next run uses it"
# before the claim <what> <actions of the first step> <exit code of the driver>
before_claim() {
  grant_case "In progress"; granted 31
  script "$2" "cost:0.10 claim:31"
  drive
  want_code "$3" "not claimed, $1"
  steps_are "not claimed, $1" "next 31"
  of grant-use 31 0 "not claimed, $1"
  of stop 31 1 "not claimed, $1: no new stop line while the grant is open"
  [ "$1" != pause ] || unpause
  drive
  [ "$(calls)" = 2 ] || fail "not claimed, $1: the next run made no second call ($(calls) calls)"
  [ "$(sed -n 2p "$CLAUDE_LOG")" = "-p /nightmill:next 31 $FLAGS" ] || fail "not claimed, $1: the second call is $(sed -n 2p "$CLAUDE_LOG")"
  of grant-use 31 1 "not claimed, $1, next run"
  audit "not claimed, $1"
}
before_claim "missing results" "stopped:#31_cannot_be_continued" 0
before_claim "turn limit" "subtype:error_max_turns" 0
before_claim "crash" "exit:3" 1
before_claim "pause" "pause" 0

echo "== grant, used: a run that finishes uses the grant once, and the next driver run starts nothing"
grant_case "In progress"; granted 31; script "cost:0.10 claim:31 gend:31"; drive
want_code 0 "used, finished"
drive
steps_are "used, finished" "next 31"
of grant-use 31 1 "used, finished"
of stop 31 1 "used, finished"
audit "used, finished"

echo "== grant, used: a run that stops after its claim can be granted again"
# after_claim <what> <actions> <exit code> <word|text of the driver's stop line, a pattern>
after_claim() {
  grant_case "In progress"; granted 31
  script "claim:31 $2" "cost:0.10 claim:31 gend:31"
  drive
  want_code "$3" "used, $1"
  of grant-use 31 1 "used, $1"
  of stop 31 2 "used, $1"
  # shellcheck disable=SC2254  # the expected value is a pattern
  case "$(last_stop 31)" in $4) ;; *) fail "used, $1: the stop line says '$(last_stop 31)', '$4' expected" ;; esac
  drive
  steps_are "used, $1" "next 31"
  nt=$(awk -F'\t' '$1 == "stop" && $11 == 31 { t = $2 } END { print t }' "$LEDGER")
  lrec grant 2027-01-15T09:00:00Z Alex "$nt" "$(last_stop 31 | cut -d'|' -f1)" "" 31
  drive
  [ "$(calls)" = 2 ] || fail "used, $1: the second grant started no step ($(calls) calls)"
  of grant-use 31 2 "used, $1, granted again"
  audit "used, $1"
}
after_claim "turn limit" "subtype:error_max_turns" 0 'turns|*turn limit*'
after_claim "budget" "subtype:error_max_budget_usd" 0 'cost|*budget*'
after_claim "crash" "exit:3" 1 'cost|the granted run ended with exit 3'
after_claim "no result" "nojson" 0 'cost|the granted run ended with no-result'

echo "== grant, used: a run that wrote its grant-end and then exits with an error gets no stop line"
grant_case "In progress"; granted 31; script "claim:31 gend:31 exit:3"; drive
want_code 1 "used, error after the end"
steps_are "used, error after the end" "next 31"
of stop 31 1 "used, error after the end"
audit "used, error after the end"

echo "== grant, rounds: a granted round a limit or a crash ends is recorded with the word of its grant (iteration 150, #712)"
# rounds_granted <n> <word>: #n was stopped with this word and has an open grant
rounds_granted() {
  lrec stop "$SAT" "" "" "$2" "the rounds are used up" "$1"
  lrec grant 2027-01-15T07:00:00Z Alex "$SAT" "$2" "" "$1"
}
# rounds_ended <status> <skill> <grant word> <what> <actions> <exit code> <the driver's stop line, a pattern>
rounds_ended() {
  grant_case "$1"; rounds_granted 31 "$3"
  script "claim:31 $5"
  drive
  want_code "$6" "rounds, $3, $4"
  steps_are "rounds, $3, $4" "$2 31"
  of grant-use 31 1 "rounds, $3, $4"
  of stop 31 2 "rounds, $3, $4"
  # shellcheck disable=SC2254  # the expected value is a pattern
  case "$(last_stop 31)" in $7) ;; *) fail "rounds, $3, $4: the stop line says '$(last_stop 31)', '$7' expected" ;; esac
  drive
  steps_are "rounds, $3, $4: not started again without a grant" "$2 31"
  audit "rounds, $3, $4"
}
rounds_ended Review next fix-rounds "turn limit" "subtype:error_max_turns" 0 'fix-rounds|*turn limit*'
rounds_ended "Spec review" spec fix-rounds "budget" "subtype:error_max_budget_usd" 0 'fix-rounds|*budget*'
rounds_ended Review next check-rounds "turn limit" "subtype:error_max_turns" 0 'check-rounds|*turn limit*'
rounds_ended Review next fix-rounds "crash" "exit:3" 1 'fix-rounds|the granted run ended with exit 3'
rounds_ended Review next cost "turn limit" "subtype:error_max_turns" 0 'turns|*turn limit*'

echo "== grant and the switches: the kill switch stops a granted run"
grant_case "In progress"; granted 31; script "cost:0.10 claim:31"; touch "$STOPFILE"; drive
[ "$(calls)" = 0 ] || fail "grant, kill switch: claude was called"
of grant-use 31 0 "grant, kill switch"
rm -f "$STOPFILE"; drive
steps_are "grant, kill switch removed" "next 31"
audit "grant, kill switch"
grant_case "In progress"; row 32 "In progress" story "[Story] Older"; granted 31; granted 32 Alex 2027-01-15T06:30:00Z
script "stop claim:32" "cost:0.10 claim:31"; drive
steps_are "grant, kill switch during a granted step" "next 32"
of grant-use 31 0 "grant, kill switch during a granted step"
audit "grant, kill switch during a step"

echo "== grant and the switches: the pause stops a granted run"
grant_case "In progress" "$CFG, \"limits\": { \"paused\": true }"; granted 31; script "cost:0.10 claim:31"; drive
[ "$(calls)" = 0 ] || fail "grant, pause: claude was called"
of grant-use 31 0 "grant, pause"
unpause; drive
steps_are "grant, after the pause" "next 31"
audit "grant, pause"

echo "== grant and the switches: a paused epic stops a granted run"
grant_case "In progress"; granted 31; script "cost:0.10 claim:31"; export EPIC_FOR=31; drive
[ "$(calls)" = 0 ] || fail "grant, paused epic: claude was called"
line "$c/out.txt" "drive: #31 not started: paused: epic #5 has the label paused" "grant, paused epic"
of grant-use 31 0 "grant, paused epic"
unset EPIC_FOR
# past the gate's epic cache (limits.epicCacheSeconds, 300 s), or it answers "paused" again
echo $(($(head -n 1 "$NIGHTMILL_CLOCK_FILE") + 301)) > "$NIGHTMILL_CLOCK_FILE"
drive
steps_are "grant, epic no longer paused" "next 31"
audit "grant, paused epic"

# the_stop <n> <what>: field 1, 3, 5 and 11 of the one stop line of #n
the_stop() { of stop "$1" 1 "$2"; awk -F'\t' -v n="$1" '$1 == "stop" && $11 == n { print NF "|" $3 "|" $5 }' "$LEDGER"; }

echo "== stopped: a breach by the driver writes its stop line with the database and none without"
for db in yes no; do
  new_case "$CFG"; : > "$BOARD"; [ "$db" = no ] || db_on
  row 21 Approved story "[Story] Add export" High
  script "subtype:error_max_turns"; drive
  has "$GH_LOG" "issue edit 21 --add-label blocked" "breach, database $db"
  if [ "$db" = yes ]; then
    got=$(the_stop 21 "breach, turns")
    [ "$got" = "11|2027-01-15T08:00:00Z|turns" ] || fail "breach, turns: fields are $got"
    case "$(last_stop 21)" in *"turn limit of 200"*) ;; *) fail "breach, turns: the text is $(last_stop 21)" ;; esac
  elif [ -f "$LEDGER" ]; then
    of stop 21 0 "breach without the database"
  fi
  audit "breach, database $db"
done
new_case "$CFG"; : > "$BOARD"; db_on; row 21 Approved story "[Story] Add export" High
script "subtype:error_max_budget_usd"; drive
case "$(last_stop 21)" in "cost|"*budget*) ;; *) fail "breach, budget: the stop line says '$(last_stop 21)'" ;; esac
new_case "$CFG"; : > "$BOARD"; db_on; row 21 Approved story "[Story] Add export" High
mkdir -p "$(dirname "$LEDGER")"
printf 'run\t2027-01-14T08:00:00Z\t2027-01-14T07:00:00Z\t1\t/nightmill:next 21\t21\tok\t2027-01-14T07:30:00Z\t1000\t30.00\t3\n' >> "$LEDGER"
drive
[ "$(calls)" = 0 ] || fail "breach before the step: claude was called"
case "$(last_stop 21)" in "cost|"*costPerIssueUsd*) ;; *) fail "breach before the step: the stop line says '$(last_stop 21)'" ;; esac
audit "breach before the step"

echo "== stopped, leftover: the word of the stop line follows what the record says"
# old <kind> <time of day> <field 4> <word> <text> <issue>: a line of an earlier day
old() { lrec "$1" "2020-01-01T$2Z" "" "$3" "$4" "$5" "$6"; }
old_grant() { old stop 01:00:00 "" "$2" "the limit" "$1"; lrec grant 2020-01-01T02:00:00Z Alex 2020-01-01T01:00:00Z "$2" "" "$1"; }
old_use() { old grant-use 03:00:00 2020-01-01T02:00:00Z "" "" "$1"; }
# old_run <n> <how it ended>
old_run() { printf 'run\t2020-01-01T05:00:00Z\t2020-01-01T03:00:00Z\t1\t/nightmill:next %s\t%s\t%s\t2020-01-01T03:00:00Z\t1000\t0.10\t3\n' "$1" "$1" "$2" >> "$LEDGER"; }
for db in yes no; do
  stuck_case; [ "$db" = no ] || db_on
  for n in 41 42 43 44 45 46; do left "$n" "[Story] Left $n"; done
  old_grant 41 cost; old_use 41; old stop 04:00:00 "" cost "gate: paused" 41
  old_grant 42 cost
  old_grant 43 minutes; old_use 43
  old_grant 44 turns; old_use 44; old_run 44 signal
  old_grant 45 cost; old_use 45; old grant-end 04:00:00 2020-01-01T02:00:00Z "" "" 45; old_run 45 "exit 1"
  mkdir -p "$(dirname "$LEDGER")"
  drive
  want_code 0 "leftover, database $db"
  for n in 41 42 43 44 45 46; do labelled "$n" "no slot works on it" "leftover, database $db"; done
  if [ "$db" = yes ]; then
    of stop 41 2 "leftover after a recorded pause"
    [ "$(last_stop 41)" = "cost|gate: paused" ] || fail "leftover after a recorded pause: $(last_stop 41)"
    of stop 42 1 "leftover with an open grant"
    of grant-use 42 0 "leftover with an open grant"
    of stop 43 2 "leftover with a grant in use"
    [ "$(last_stop 43)" = "minutes|the granted run ended without a report" ] || fail "leftover with a grant in use: $(last_stop 43)"
    of stop 44 2 "leftover after a run line with signal"
    [ "$(last_stop 44)" = "turns|the granted run ended without a report" ] || fail "leftover after a run line with signal: $(last_stop 44)"
    of stop 45 2 "leftover after a later run without a grant"
    [ "$(last_stop 45)" = "other|left by an earlier run" ] || fail "leftover after a later run without a grant: $(last_stop 45)"
    of stop 46 1 "leftover without a grant"
    [ "$(last_stop 46)" = "other|left by an earlier run" ] || fail "leftover without a grant: $(last_stop 46)"
    steps_are "leftover: the open grant is still open and runs" "next 42"
  else
    of stop 41 2 "leftover without the database"
    for n in 42 43 44 45; do of stop "$n" 1 "leftover without the database"; done
    of stop 46 0 "leftover without the database"
  fi
  audit "leftover, database $db"
done

# ---------- iteration 144 (#524): the driver's queue (docs/specs/iteration-144-driver-queue.md, decisions 4 to 10) ----------

PY=""
for p in python3 python "py -3"; do
  # shellcheck disable=SC2086
  if $p -c 'import sys, sqlite3; sys.exit(0 if sys.version_info[:2] >= (3, 9) else 1)' >/dev/null 2>&1; then PY=$p; break; fi
done
if [ -z "$PY" ]; then
  [ -z "${CI:-}" ] || fail "queue: no Python 3.9 or later with sqlite3"
  echo "SKIPPED: the queue cases of smoke-drive-stuck.sh (no Python 3.9 or later with sqlite3)"
  echo "smoke-drive-stuck.sh: ok"
  exit 0
fi
export PY
# in Git Bash a gh.cmd beside the fake starts it, because the companion's Windows Python cannot run a shell script
if command -v cygpath >/dev/null 2>&1; then printf '@"%s" "%%~dp0gh" %%*\r\n' "$(cygpath -w "$BASH")" > "$tmp/bin/gh.cmd"; fi
# the fake claude, after the command of $CLAUDE_HOOK when a case sets one: run once, during the first step
mv "$tmp/bin/claude" "$tmp/bin/claude.plain"
cat > "$tmp/bin/claude" <<'HOOK'
#!/usr/bin/env bash
if [ -n "${CLAUDE_HOOK:-}" ] && [ ! -e "$MAIN/.git/hook-ran" ]; then
  : > "$MAIN/.git/hook-ran"
  (cd "$MAIN" && eval "$CLAUDE_HOOK") > "$MAIN/.git/hook.out" 2>&1
fi
exec "$(dirname "$0")/claude.plain" "$@"
HOOK
chmod +x "$tmp/bin/claude"
export COMPANION="$here/companion"

QDB='import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for t in ("items (id TEXT PRIMARY KEY, type TEXT, number INTEGER, title TEXT, url TEXT, status TEXT, priority TEXT, area TEXT, labels TEXT, pr_number INTEGER, pr_state TEXT, pr_url TEXT)",
          "record (line INTEGER PRIMARY KEY, kind TEXT, at TEXT, text TEXT)",
          "slots (slot INTEGER PRIMARY KEY, state TEXT, pid INTEGER, branch TEXT, since TEXT, issue INTEGER, issue_kind TEXT, skill TEXT, role TEXT, step TEXT, reported TEXT, marker TEXT)",
          "sync (source TEXT PRIMARY KEY, ok_at TEXT, failed_at TEXT, reason TEXT, retry_at TEXT)",
          "queue (issue INTEGER PRIMARY KEY, position INTEGER NOT NULL)"):
    c.execute("CREATE TABLE " + t)
c.execute("PRAGMA user_version = 1")
for p, n in enumerate(sys.argv[2:], 1):
    c.execute("INSERT INTO queue VALUES (?, ?)", (int(n), p))
c.commit()'
# queue_db <issue>...: the companion database of the case, with these issues queued in this order
queue_db() {
  mkdir -p "$main/.git/nightmill"
  # shellcheck disable=SC2086
  $PY -c "$QDB" "$main/.git/nightmill/state.db" "$@" || fail "setup: the queue database"
}
queued() {
  # shellcheck disable=SC2086
  $PY -c 'import sqlite3, sys; print(" ".join(str(r[0]) for r in sqlite3.connect(sys.argv[1]).execute("SELECT issue FROM queue ORDER BY position")))' "$main/.git/nightmill/state.db" | tr -d '\r'
}
queued_is() { [ "$(queued)" = "$1" ] || fail "$2: the queue holds '$(queued)', '$1' expected"; }
# queue_case: a new case with an empty board
queue_case() { new_case "$CFG"; : > "$BOARD"; unset CLAUDE_HOOK; }
# ran <what> <prompt>...: exactly these claude calls, in this order, each with the turns and budget of one issue
ran() {
  local what=$1 k=0 p
  shift
  for p in "$@"; do
    k=$((k + 1))
    [ "$(sed -n ${k}p "$CLAUDE_LOG")" = "-p /nightmill:$p $FLAGS" ] || fail "$what: call $k is '$(sed -n ${k}p "$CLAUDE_LOG")', /nightmill:$p expected; $(head -c 800 "$c/err.txt")"
  done
  [ "$(calls)" = "$#" ] || fail "$what: $(calls) claude calls, $# expected"
}
done_step() { printf 'status:%s:Done pr:1%s:MERGED:%s' "$1" "$1" "$1"; }
tie_line() { printf 'drive: a tie of priorities (%s) among %s: %s is taken, the lowest number (this run has a queue)' "$1" "$2" "${2%%,*}"; }

echo "== queue order: the queued stories run in queue order, against their priorities and before an unqueued bug"
queue_case
row 11 Ready bug "[Bug] Crash on start"
row 21 Approved story "[Story] One" High; row 22 Approved story "[Story] Two" Medium; row 23 Approved story "[Story] Three" Low
queue_db 23 22 21
script "$(done_step 23)" "$(done_step 22)" "$(done_step 21)" "status:11:Review pr:101:OPEN:11"; drive
want_code 0 "queue order"
ran "queue order" "next 23" "next 22" "next 21" "fix all"
queued_is "" "queue order"
hasnt "$COMMENT" "Skipped in the queue:" "queue order"
hasnt "$COMMENT" "The queue could not be read" "queue order"
audit "queue order"

echo "== queued bugs: one at a time with /nightmill:fix <n>, each with its run line and summary row"
queue_case
row 11 Ready bug "[Bug] Crash on start"; row 12 Ready bug "[Bug] Wrong total"; row 21 Approved story "[Story] Add export" High
queue_db 11 21 12
script "$(done_step 11) cost:0.50" "$(done_step 21)" "status:12:In_progress stopped:the_check_is_red"; drive
want_code 0 "queued bugs"
ran "queued bugs" "fix 11" "next 21" "fix 12"
[ "$(awk -F'\t' '$1 == "run" { printf "%s=%s;", $5, $6 }' "$LEDGER")" = "/nightmill:fix 11=11;/nightmill:next 21=21;/nightmill:fix 12=12;" ] ||
  fail "queued bugs: the run lines are: $(awk -F'\t' '$1 == "run" { printf "%s=%s;", $5, $6 }' "$LEDGER")"
line "$COMMENT" "| #11 Crash on start | /fix | Ready | Done | merged | #111 |" "queued bugs"
line "$COMMENT" "| #12 Wrong total | /fix | Ready | In progress | blocked: Stopped: the check is red | - |" "queued bugs"
for n in 11 12; do has "$GH_LOG" "issue(number: $n)" "queued bugs: the gate of #$n"; done
queued_is "" "queued bugs: a changed status takes the entry out"
audit "queued bugs"

echo "== queued bug: a turn limit is a breach of that bug, and the entry stays"
queue_case; row 11 Ready bug "[Bug] Crash on start"; queue_db 11
script "subtype:error_max_turns"; drive
want_code 0 "queued bug, limit"
ran "queued bug, limit" "fix 11"
has "$GH_LOG" "issue edit 11 --add-label blocked" "queued bug, limit"
has "$COMMENT.11" "Stopped by a limit: the headless run reached its turn limit of 200" "queued bug, limit"
queued_is "11" "queued bug, limit"
audit "queued bug, limit"

echo "== queue changed during a step: the entry moved to the front is the next pick"
queue_case
row 21 Approved story "[Story] One" High; row 22 Approved story "[Story] Two" Medium; row 23 Approved story "[Story] Three" Low
queue_db 21 22 23
export CLAUDE_HOOK='$PY "$COMPANION" queue move 23 1'
script "$(done_step 21)" "$(done_step 23)" "$(done_step 22)"; drive
want_code 0 "queue changed"
ran "queue changed" "next 21" "next 23" "next 22"
queued_is "" "queue changed"
unset CLAUDE_HOOK
audit "queue changed"

# iteration 147 (#527; docs/specs/iteration-147-web-queue-ordering.md): the page is a second way to change the queue
# the form of the page's button Up, sent as a browser sends it; it prints the status
IFS= read -r -d '' POST <<'PY' || true
import http.client, sys, urllib.parse
port = int(sys.argv[1])
c = http.client.HTTPConnection("127.0.0.1", port, timeout=20)
c.request("POST", "/queue", urllib.parse.urlencode({"change": sys.argv[2]}),
          {"Origin": "http://127.0.0.1:%d" % port, "Content-Type": "application/x-www-form-urlencoded"})
print(c.getresponse().status)
PY
export POST
echo "== queue changed on the page during a step: the step ends as usual and the next pick follows the new order"
queue_case
row 21 Approved story "[Story] One" High; row 22 Approved story "[Story] Two" Medium; row 23 Approved story "[Story] Three" Low
queue_db 21 22 23
# shellcheck disable=SC2086
(cd "$main" && PATH="$tmp/bin:$PATH" exec $PY "$COMPANION" serve) > "$c/serve.out" 2> "$c/serve.err" &
serve_pid=$!
trap 'kill "$serve_pid" 2>/dev/null; rm -rf "$tmp"' EXIT
PAGE_PORT=""
for _ in $(seq 1 100); do
  PAGE_PORT=$(sed -n 's|.*http://127\.0\.0\.1:\([0-9]*\)/.*|\1|p' "$c/serve.out")
  [ -z "$PAGE_PORT" ] || break
  sleep 0.2
done
[ -n "$PAGE_PORT" ] || fail "queue changed on the page: the server did not start: $(head -c 800 "$c/serve.err")"
export PAGE_PORT CLAUDE_HOOK='$PY -c "$POST" "$PAGE_PORT" "move 23 before 22"'
script "$(done_step 21)" "$(done_step 23)" "$(done_step 22)"; drive
kill "$serve_pid" 2>/dev/null; wait "$serve_pid" 2>/dev/null
trap 'rm -rf "$tmp"' EXIT
[ "$(tr -d '\r' < "$main/.git/hook.out")" = 303 ] ||
  fail "queue changed on the page: the click during the first step was answered: $(head -c 800 "$main/.git/hook.out")"
want_code 0 "queue changed on the page"
ran "queue changed on the page" "next 21" "next 23" "next 22"
[ "$(awk -F'\t' '$1 == "run" { print $5 "=" $7; exit }' "$LEDGER")" = "/nightmill:next 21=ok" ] ||
  fail "queue changed on the page: the first step did not end as usual: $(grep '^run' "$LEDGER" | head -1)"
queued_is "" "queue changed on the page"
unset CLAUDE_HOOK PAGE_PORT
audit "queue changed on the page"

echo "== queue, before its dependency: the driver passes over the entry and takes it once the other one is Done"
held_case; row 21 Approved story "[Story] Add export" High; row 22 Approved story "[Story] Add import" Low
printf '21\tOPEN\t-\tboard\tDepends on: #22\t-\n' >> "$DEPS_FIX"
queue_db 21 22
script "$(done_step 22)" "$(done_step 21)"; drive
want_code 0 "queue, before its dependency"
ran "queue, before its dependency" "next 22" "next 21"
queued_is "" "queue, before its dependency"
audit "queue, before its dependency"

echo "== queue skipped: passed over entries stay queued and the summary says why"
held_case; waits 31
row 31 Approved story "[Story] Waits" High
row 32 "In progress" story "[Story] Started" High
row 34 Approved story "[Story] Paused" High
row 35 Approved story "[Story] No change" High
row 36 Approved story "[Story] Free" Low
export EPIC_FOR=34
queue_db 35 31 32 33 34 36
script "cost:0.10" "$(done_step 36)"; drive
want_code 0 "queue skipped"
ran "queue skipped" "next 35" "next 36"
skipped='Skipped in the queue: #35 was tried in this run; #31 waits for #90 (Review); #32 is at In progress, not Approved; #33 is not on the board; #34 not started: paused: epic #5 has the label paused.'
line "$COMMENT" "$skipped" "queue skipped"
queued_is "35 31 32 33 34" "queue skipped"
not_run_at=$(grep -n -m1 '^Not run by the driver: ' "$COMMENT" | cut -d: -f1)
waiting_at=$(grep -n -m1 '^Waiting for other issues: ' "$COMMENT" | cut -d: -f1)
skipped_at=$(grep -n -m1 '^Skipped in the queue: ' "$COMMENT" | cut -d: -f1)
[ "$not_run_at" -lt "$skipped_at" ] && [ "$waiting_at" -lt "$skipped_at" ] || fail "queue skipped: the line is not after 'Not run by the driver' and 'Waiting for other issues'"
unset EPIC_FOR
audit "queue skipped"

echo "== queue skipped: an epic, and a bug that is not Ready"
queue_case
row 40 Approved epic "[Epic] Big plan"; row 41 Backlog bug "[Bug] Not yet"; row 42 Approved story "[Story] Free"
queue_db 40 41 42
script "$(done_step 42)"; drive
want_code 0 "queue skipped, kinds"
ran "queue skipped, kinds" "next 42"
line "$COMMENT" "Skipped in the queue: #40 is an epic; #41 is at Backlog, not Ready." "queue skipped, kinds"
queued_is "40 41" "queue skipped, kinds"
audit "queue skipped, kinds"

echo "== queue: a board that could not be read after the step leaves the entry"
queue_case; row 21 Approved story "[Story] Add export" High; queue_db 21
script "$(done_step 21) boardfail"; drive
want_code 0 "queue, board not read"
ran "queue, board not read" "next 21"
queued_is "21" "queue, board not read"
line "$COMMENT" "Skipped in the queue: #21 was tried in this run." "queue, board not read"
audit "queue, board not read"

echo "== queue: a waiting entry whose dependency becomes Done during the run is run and not named"
held_case; row 21 Approved story "[Story] Add export" High; waits 21; row 22 Approved story "[Story] Add import" Low
queue_db 21 22
script "$(done_step 22) status:90:Done" "$(done_step 21)"; drive
want_code 0 "queue, freed"
ran "queue, freed" "next 22" "next 21"
hasnt "$COMMENT" "Skipped in the queue:" "queue, freed"
queued_is "" "queue, freed"
audit "queue, freed"

echo "== queue and a tie: the queued story, then the tied ones by number; also after the queue is empty"
queue_case
row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High; row 25 Approved story "[Story] Tags" Low
queue_db 25
script "$(done_step 25)" "$(done_step 21)" "$(done_step 23)"; drive
want_code 0 "queue and a tie"
ran "queue and a tie" "next 25" "next 21" "next 23"
line "$c/out.txt" "$(tie_line High '#21, #23')" "queue and a tie"
audit "queue and a tie"

echo "== queue and a tie: the only entry waits, the run still takes the tied ones"
held_case; row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High; row 25 Approved story "[Story] Tags" Low; waits 25
queue_db 25
script "$(done_step 21)" "$(done_step 23)"; drive
want_code 0 "tie, entry waits"
ran "tie, entry waits" "next 21" "next 23"
line "$c/out.txt" "$(tie_line High '#21, #23')" "tie, entry waits"
line "$COMMENT" "Skipped in the queue: #25 waits for #90 (Review)." "tie, entry waits"
queued_is "25" "tie, entry waits"
audit "tie, entry waits"

echo "== queue empty: the picks are by priority and a tie ends the run"
queue_case
row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High
queue_db
drive
want_code 0 "queue empty"; [ "$(calls)" = 0 ] || fail "queue empty: claude was called"
has "$COMMENT" "a tie of priorities among the Approved stories #21, #23 (High); the maintainer sets one higher" "queue empty"
hasnt "$COMMENT" "queue" "queue empty"
hasnt "$c/err.txt" "the queue was not read" "queue empty"
audit "queue empty"

# not_read <what>: one line on standard error, however many rounds could not read the queue
not_read() {
  [ "$(grep -c '^drive: the queue was not read: ..*; this pick goes by priority$' "$c/err.txt")" = 1 ] ||
    fail "$1: not one line 'drive: the queue was not read: <reason>; this pick goes by priority': $(head -c 800 "$c/err.txt")"
}
rounds_line() { line "$COMMENT" "The queue could not be read in $1 rounds; those picks went by priority." "$2"; }

echo "== queue not read: a file that is no database"
queue_case
row 22 Approved story "[Story] Import" Low; row 21 Approved story "[Story] Export" High
mkdir -p "$main/.git/nightmill"; echo "this is not a database" > "$main/.git/nightmill/state.db"
script "$(done_step 21)" "$(done_step 22)"; drive
want_code 0 "queue not a database"
ran "queue not a database" "next 21" "next 22"
not_read "queue not a database"
rounds_line 3 "queue not a database"
audit "queue not a database"

echo "== queue not read: no usable Python, and a tie ends a run that never had a queue"
queue_case
row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High; row 25 Approved story "[Story] Tags" Critical
queue_db 23
mkdir -p "$c/nopy"
for p in python3 python py; do printf '#!/usr/bin/env bash\nexit 1\n' > "$c/nopy/$p"; chmod +x "$c/nopy/$p"; done
script "$(done_step 25)"
old_path=$PATH; PATH="$c/nopy:$PATH"; drive; PATH=$old_path
want_code 0 "queue, no Python"
ran "queue, no Python" "next 25"
not_read "queue, no Python"
rounds_line 2 "queue, no Python"
has "$COMMENT" "a tie of priorities among the Approved stories #21, #23 (High); the maintainer sets one higher" "queue, no Python"
audit "queue, no Python"

echo "== queue not read after it was read: a tie does not end that run, and the entry that stays is named on standard error"
queue_case
row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High; row 25 Approved story "[Story] Tags" Low
queue_db 25
export CLAUDE_HOOK='echo "this is not a database" > .git/nightmill/state.db'
script "$(done_step 25)" "$(done_step 21)" "$(done_step 23)"; drive
want_code 0 "queue lost"
ran "queue lost" "next 25" "next 21" "next 23"
line "$c/out.txt" "$(tie_line High '#21, #23')" "queue lost"
not_read "queue lost"
grep -q '^drive: #25 was not taken out of the queue: ..*' "$c/err.txt" || fail "queue lost: no line that #25 was not taken out of the queue: $(head -c 800 "$c/err.txt")"
unset CLAUDE_HOOK
audit "queue lost"

echo "== grant, picked: the granted issue comes before a queued one"
queue_case
row 21 Approved story "[Story] Queued" High; row 31 "In progress" story "[Story] Granted" Low
queue_db 21; granted 31
script "cost:0.10 claim:31" "$(done_step 21)"; drive
want_code 0 "grant before the queue"
ran "grant before the queue" "next 31" "next 21"
audit "grant before the queue"

# ---------- iteration 146 (#526): the spec queue (docs/specs/iteration-146-driver-spec-queue.md, decisions 4 to 9) ----------

# spec_db <issue>...: the spec queue of the case's database (queue_db first), with these issues queued in this order
SDB='import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE spec_queue (issue INTEGER PRIMARY KEY, position INTEGER NOT NULL)")
for p, n in enumerate(sys.argv[2:], 1):
    c.execute("INSERT INTO spec_queue VALUES (?, ?)", (int(n), p))
c.commit()'
# sql <statement>: run it on the case's database, the rows on one line
sql() {
  # shellcheck disable=SC2086
  $PY -c 'import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
print(" ".join(str(r[0]) for r in c.execute(sys.argv[2])))
c.commit()' "$main/.git/nightmill/state.db" "$1" | tr -d '\r'
}
spec_db() {
  # shellcheck disable=SC2086
  $PY -c "$SDB" "$main/.git/nightmill/state.db" "$@" || fail "setup: the spec queue"
}
specs_queued() { sql "SELECT issue FROM spec_queue ORDER BY position"; }
specs_left() { [ "$(specs_queued)" = "$1" ] || fail "$2: the spec queue holds '$(specs_queued)', '$1' expected"; }
# spec_case [config]: a new case with an empty board, an empty queue and these issues in the spec queue
spec_case() { new_case "${1-$CFG}"; : > "$BOARD"; unset CLAUDE_HOOK; }
specs() { queue_db; spec_db "$@"; }
ready() { row "$1" Ready story "[Story] $2" "${3-}"; }
written() { printf 'status:%s:Spec_review' "$1"; }
# spent <issue> <dollars>: one run line of an earlier driver run in the ledger
spent() {
  mkdir -p "$(dirname "$LEDGER")"
  printf 'run\t2027-01-14T08:00:00Z\t2027-01-14T07:00:00Z\t1\t/nightmill:spec %s\t%s\tok\t2027-01-14T07:30:00Z\t1000\t%s\t3\n' "$1" "$1" "$2" >> "$LEDGER"
}
spec_pr() { pr_row "$1" "$2" 0 "" "spec/iteration-$1" "docs: iteration $1 spec (#$3)"; }

echo "== spec queue order: after the queue, in queue order against the priorities, before the bugs picked by priority"
spec_case
row 11 Ready bug "[Bug] Crash on start"; row 21 Approved story "[Story] Add export" High
ready 31 "Low one" Low; ready 32 "High one" High; ready 33 "Not queued" Critical
queue_db 21; spec_db 31 32
script "$(done_step 21)" "$(written 31)" "$(written 32)" "status:11:Review pr:101:OPEN:11"; drive
want_code 0 "spec queue order"
ran "spec queue order" "next 21" "spec 31" "spec 32" "fix all"
specs_left "" "spec queue order"
line "$COMMENT" "Not run by the driver: Ready stories wait for /spec: #33." "spec queue order"
audit "spec queue order"

echo "== spec queue, waits: the waiting entry is passed over and runs once its dependency is Done"
held_case; ready 31 "Waits"; waits 31; ready 32 "Free"
specs 31 32
script "$(written 32) status:90:Done" "$(written 31)"; drive
want_code 0 "spec queue, waits"
ran "spec queue, waits" "spec 32" "spec 31"
specs_left "" "spec queue, waits"
hasnt "$COMMENT" "Skipped in the spec queue:" "spec queue, waits"
audit "spec queue, waits"

echo "== spec queue and a tie: the spec runs, then the tie ends the run"
spec_case
row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High; ready 31 "Spec me"
specs 31
script "$(written 31)"; drive
want_code 0 "spec queue and a tie"
ran "spec queue and a tie" "spec 31"
has "$COMMENT" "a tie of priorities among the Approved stories #21, #23 (High); the maintainer sets one higher" "spec queue and a tie"
audit "spec queue and a tie"

echo "== spec queue, once per run: a story approved by its spec step is not implemented in that run"
spec_case; ready 31 "Spec me" High; specs 31
script "status:31:Approved"; drive
want_code 0 "once per run"
ran "once per run" "spec 31"
line "$COMMENT" "| #31 Spec me | /spec | Ready | Approved | spec written | - |" "once per run"
specs_left "" "once per run"
audit "once per run"

echo "== spec step, flags: the turns and the budget of one issue, and its run line"
spec_case; ready 31 "Spec me"; specs 31
script "$(written 31) cost:0.50"; drive
want_code 0 "spec step, flags"
ran "spec step, flags" "spec 31"
[ "$(awk -F'\t' '$1 == "run" { printf "%s=%s;", $5, $6 }' "$LEDGER")" = "/nightmill:spec 31=31;" ] ||
  fail "spec step, flags: the run lines are: $(awk -F'\t' '$1 == "run" { printf "%s=%s;", $5, $6 }' "$LEDGER")"
has "$GH_LOG" "issue(number: 31)" "spec step, flags: the gate of #31"
audit "spec step, flags"

echo "== spec step, flags: what the story has spent is taken off its budget, and the turns are the configured ones"
spec_case "$CFG, \"limits\": { \"turnsPerRole\": { \"session\": 150 } }"; ready 31 "Spec me"; specs 31; spent 31 4.00
script "$(written 31)"; drive
want_code 0 "spec step, spent"
[ "$(cat "$CLAUDE_LOG" 2>/dev/null)" = "-p /nightmill:spec 31 --permission-mode manual --output-format json --max-turns 150 --max-budget-usd 21.00" ] ||
  fail "spec step, spent: the call is '$(cat "$CLAUDE_LOG" 2>/dev/null)'"
audit "spec step, spent"

echo "== spec step, gate: a paused epic starts no step and keeps the entry"
spec_case; ready 31 "Paused"; specs 31; export EPIC_FOR=31
drive
want_code 0 "spec step, paused epic"; [ "$(calls)" = 0 ] || fail "spec step, paused epic: claude was called"
line "$c/out.txt" "drive: #31 not started: paused: epic #5 has the label paused" "spec step, paused epic"
grep -q '^| #31 Paused | /spec | Ready | [^|]* | not started: paused: epic #5 has the label paused | - |$' "$COMMENT" ||
  fail "spec step, paused epic: no row of #31: $(grep '^| #31' "$COMMENT")"
line "$COMMENT" "Skipped in the spec queue: #31 not started: paused: epic #5 has the label paused." "spec step, paused epic"
specs_left "31" "spec step, paused epic"
unset EPIC_FOR
audit "spec step, paused epic"

echo "== spec step, gate: a spent budget starts no step, labels the story and keeps the entry"
spec_case; ready 31 "Expensive"; specs 31; spent 31 30.00
drive
want_code 0 "spec step, spent budget"; [ "$(calls)" = 0 ] || fail "spec step, spent budget: claude was called"
[ "$(count "^issue edit 31 --add-label blocked\$")" = 1 ] || fail "spec step, spent budget: #31 was not labelled blocked once"
specs_left "31" "spec step, spent budget"
audit "spec step, spent budget"

# one_spec <what> <action of the first step> <reason> [config]: two queued stories, the run ends before the second spec
one_spec() {
  spec_case "${4-$CFG}"; ready 31 "One"; ready 32 "Two"; specs 31 32
  script "$(written 31) $2"; drive
  want_code 0 "$1"
  ran "$1" "spec 31"
  line "$c/out.txt" "drive: ended: $3" "$1"
  specs_left "32" "$1"
  audit "$1"
}
echo "== spec step, the kill switch, the time limit, the pause and the issue limit end the run before the next spec"
one_spec "spec step, kill switch" stop "the kill switch is set (.git/nightmill-stop)"
one_spec "spec step, time limit" clock:+3600 "the time limit of 60 minutes (unattended.maxMinutes) is reached"
spec_case; ready 31 "One"; ready 32 "Two"; specs 31 32
script "$(written 31) pause"; drive
ran "spec step, pause" "spec 31"
specs_left "32" "spec step, pause"
has "$COMMENT" "paused" "spec step, pause"
audit "spec step, pause"
one_spec "spec step, issue limit" "cost:0.10" "the issue limit of 1 per run (limits.issuesPerRun) is reached" "$CFG, \"limits\": { \"issuesPerRun\": 1 }"

echo "== spec step, no free slot: nothing is started"
stuck_case "$CFG" 1; ready 31 "One"; specs 31; take 1 ""; fresh_report 1
drive
want_code 1 "spec step, no free slot"; [ "$(calls)" = 0 ] || fail "spec step, no free slot: claude was called"
has "$c/err.txt" "drive: cannot start: no free slot" "spec step, no free slot"
specs_left "31" "spec step, no free slot"
audit "spec step, no free slot"

echo "== spec step, limit: a turn limit is a breach of that story, and the next entry still runs"
spec_case; ready 31 "Too long"; ready 32 "Fine"; ready 33 "Long but done"; specs 31 32 33
script "status:31:Spec subtype:error_max_turns" "$(written 32)" "$(written 33) subtype:error_max_turns"; drive
want_code 0 "spec step, limit"
ran "spec step, limit" "spec 31" "spec 32" "spec 33"
[ "$(count "^issue edit 31 --add-label blocked\$")" = 1 ] || fail "spec step, limit: #31 was not labelled blocked once"
has "$COMMENT.31" "Stopped by a limit: the headless run reached its turn limit of 200" "spec step, limit"
has "$COMMENT.31" "the board status (Spec)" "spec step, limit"
specs_left "31" "spec step, limit"
line "$COMMENT" "| #33 Long but done | /spec | Ready | Spec review | blocked: the headless run reached its turn limit of 200 (limits.turnsPerRole.session × 1) | - |" "spec step, limit"
line "$COMMENT" "Specs written: #32 (pull request not found), #33 (pull request not found)." "spec step, limit: a breached story with its spec is written"
audit "spec step, limit"

echo "== spec queue, left: an entry goes at Spec review or Approved, one at Spec or Ready stays"
spec_case; ready 31 "Review"; ready 32 "By rule"; ready 33 "Stopped"; ready 34 "Nothing"; specs 31 32 33 34
script "$(written 31)" "status:32:Approved" "status:33:Spec" "cost:0.10"; drive
want_code 0 "spec queue, left"
ran "spec queue, left" "spec 31" "spec 32" "spec 33" "spec 34"
specs_left "33 34" "spec queue, left"
queued_is "32" "spec queue, left: the story approved by its step passed on to the queue"
audit "spec queue, left"

echo "== spec queue, left: the entry goes right after its step, also when the run then ends"
spec_case; ready 31 "Review"; specs 31
script "$(written 31) stop"; drive
want_code 0 "spec queue, left after the step"
ran "spec queue, left after the step" "spec 31"
specs_left "" "spec queue, left after the step"
audit "spec queue, left after the step"

echo "== spec queue, left: after a board read that failed the entry goes in the next round"
spec_case; ready 31 "Review"; specs 31
script "$(written 31) boardfail"; drive
want_code 0 "spec queue, board not read"
ran "spec queue, board not read" "spec 31"
specs_left "" "spec queue, board not read"
audit "spec queue, board not read"

echo "== spec queue, left: an entry already past its spec goes without a step"
spec_case
row 31 "Spec review" story "[Story] A"; row 32 Done story "[Story] B"; row 33 Review story "[Story] C"
row 34 Approved story "[Story] D" High; row 35 Spec story "[Story] E"; row 36 "In progress" blocked "[Story] F"
specs 31 32 33 34 35 36
script "$(done_step 34)"; drive
want_code 0 "spec queue, finished at the start"
ran "spec queue, finished at the start" "next 34"
specs_left "35" "spec queue, finished at the start"
# 33 and 36 passed on to the queue and cannot start; 34 passed on and ran; 31 at Spec review and 32 at Done only left
queued_is "33 36" "spec queue, finished at the start: the entries past Approved passed on"
audit "spec queue, finished at the start"

echo "== spec queue, left: a removal that fails is one line per issue and changes nothing else"
spec_case; row 31 "Spec review" story "[Story] A"; ready 32 "B"; ready 33 "C"; specs 31 32 33
sql "CREATE TRIGGER nm_keep BEFORE DELETE ON spec_queue BEGIN SELECT RAISE(ABORT, 'held by the test'); END" >/dev/null
script "$(written 32)" "$(written 33)"; drive
want_code 0 "spec queue, removal fails"
ran "spec queue, removal fails" "spec 32" "spec 33"
specs_left "31 32 33" "spec queue, removal fails"
for n in 31 32 33; do
  [ "$(grep -c "^drive: #$n was not taken out of the spec queue: ..*" "$c/err.txt")" = 1 ] ||
    fail "spec queue, removal fails: not one line for #$n: $(head -c 800 "$c/err.txt")"
done
audit "spec queue, removal fails"

# before_not_run <line prefix> <what>: the line stands before 'Not run by the driver'
before_not_run() {
  local a b
  a=$(grep -n -m1 "^$1" "$COMMENT" | cut -d: -f1); b=$(grep -n -m1 '^Not run by the driver: ' "$COMMENT" | cut -d: -f1)
  { [ -n "$a" ] && [ "$a" -lt "$b" ]; } || fail "$2: '$1' is not before 'Not run by the driver'"
}

echo "== specs in the summary: the rows, the count line, the specs written and the stories that wait for approval"
spec_case
ready 31 "Merged"; ready 32 "Open"; ready 33 "No request"; ready 34 "Stopped"; ready 35 "Closed"
ready 36 "Not queued"; row 29 "Spec review" story "[Story] Earlier"
spec_pr 131 MERGED 31; spec_pr 130 CLOSED 32; spec_pr 132 OPEN 32; spec_pr 135 CLOSED 35
pr_row 140 MERGED 0 "" feat/other "Part of it (#33)"
specs 32 31 33 34 35
script "$(written 32)" "$(written 31)" "$(written 33)" "status:34:Spec stopped:the_check_is_red" "$(written 35)"; drive
want_code 0 "specs in the summary"
ran "specs in the summary" "spec 32" "spec 31" "spec 33" "spec 34" "spec 35"
line "$COMMENT" "| #31 Merged | /spec | Ready | Spec review | spec written | #131 |" "specs in the summary"
line "$COMMENT" "| #32 Open | /spec | Ready | Spec review | spec written | #132 |" "specs in the summary"
line "$COMMENT" "| #33 No request | /spec | Ready | Spec review | spec written | - |" "specs in the summary"
line "$COMMENT" "| #34 Stopped | /spec | Ready | Spec | blocked: Stopped: the check is red | - |" "specs in the summary"
line "$COMMENT" "Picked 5, merged 0, pull request open 0, blocked 1, not started 0, spec written 4." "specs in the summary"
line "$COMMENT" "Specs written: #32 (PR #132, open), #31 (PR #131, merged), #33 (pull request not found), #35 (PR #135, closed)." "specs in the summary"
line "$COMMENT" "Waiting for approval: #29, #31, #32, #33, #35." "specs in the summary"
line "$COMMENT" "Not run by the driver: Ready stories wait for /spec: #36." "specs in the summary"
before_not_run "Specs written: " "specs in the summary"
before_not_run "Waiting for approval: " "specs in the summary"
case "$(grep '^pr list .*title' "$GH_LOG")" in
  *headRefName*) ;;
  *) fail "specs in the summary: gh pr list does not ask for title and headRefName" ;;
esac
audit "specs in the summary"

echo "== specs in the summary: a run whose specs all failed"
spec_case; ready 34 "Stopped"; specs 34
script "status:34:Spec stopped:the_check_is_red"; drive
want_code 0 "no spec written"
ran "no spec written" "spec 34"
line "$COMMENT" "Picked 1, merged 0, pull request open 0, blocked 1, not started 0, spec written 0." "no spec written"
line "$COMMENT" "Specs written: none." "no spec written"
line "$COMMENT" "Waiting for approval: none." "no spec written"
audit "no spec written"

echo "== spec queue skipped: passed over entries stay queued and the summary says why"
held_case; waits 32
ready 31 "Tried"; ready 32 "Waits"; ready 34 "Paused"; ready 35 "Expensive"
row 40 Approved epic "[Epic] Big plan"; row 41 Backlog bug "[Bug] Not yet"; row 42 Backlog story "[Story] Later"; ready 43 "Free"
specs 31 32 33 34 35 40 41 42 43
export EPIC_FOR=34; spent 35 30.00
script "cost:0.10" "$(written 43)"; drive
want_code 0 "spec queue skipped"
ran "spec queue skipped" "spec 31" "spec 43"
line "$COMMENT" 'Skipped in the spec queue: #31 was tried in this run; #32 waits for #90 (Review); #33 is not on the board; #34 not started: paused: epic #5 has the label paused; #35 blocked: limit: #35 has spent $30.00 in headless runs; the limit is $25.00 (limits.costPerIssueUsd); #40 is an epic; #41 is a bug; #42 is at Backlog, not Ready.' "spec queue skipped"
specs_left "31 32 33 34 35 40 41 42" "spec queue skipped"
unset EPIC_FOR
audit "spec queue skipped"

echo "== spec queue empty: it is read, no spec is started and the summary is as before"
spec_case; ready 31 "Not queued"; queue_db
drive
want_code 0 "spec queue empty"; [ "$(calls)" = 0 ] || fail "spec queue empty: claude was called"
[ "$(sql "SELECT name FROM sqlite_master WHERE name = 'spec_queue'")" = spec_queue ] || fail "spec queue empty: the spec queue was not read"
[ "$(count "blockedBy")" = 0 ] || fail "spec queue empty: the Ready stories were picked: their dependencies were read"
for t in "Specs written" "Waiting for approval" "spec queue" "spec written"; do hasnt "$COMMENT" "$t" "spec queue empty"; done
hasnt "$c/err.txt" "spec queue" "spec queue empty"
audit "spec queue empty"

echo "== spec queue not read: the queue still works, no spec starts, one line"
spec_case; row 21 Approved story "[Story] Add export" High; ready 31 "Spec me"; queue_db 21
sql "CREATE TABLE spec_queue (other TEXT)" >/dev/null
script "$(done_step 21)"; drive
want_code 0 "spec queue not read"
ran "spec queue not read" "next 21"
queued_is "" "spec queue not read"
[ "$(grep -c '^drive: the spec queue was not read: ..*; no spec is started in this round$' "$c/err.txt")" = 1 ] ||
  fail "spec queue not read: not one line: $(head -c 800 "$c/err.txt")"
line "$COMMENT" "The spec queue could not be read in 2 rounds; no spec was started in them." "spec queue not read"
hasnt "$COMMENT" "Specs written" "spec queue not read"
audit "spec queue not read"

# ---------- iteration 149 (#529): a story moves on after its spec (docs/specs/iteration-149-two-queues.md, decision 5) ----------

OFF_CFG="$CFG, \"approval\": { \"required\": false }"
for setting in off on; do
  if [ "$setting" = off ]; then pass_cfg=$OFF_CFG; else pass_cfg=$CFG; fi

  echo "== spec passes on, approval $setting: an Approved story is the last entry of the queue, one at Spec review is in none; the next run implements it"
  spec_case "$pass_cfg"; row 29 Backlog story "[Story] Later"; ready 31 "One"; ready 32 "Two"
  queue_db 29; spec_db 31 32
  script "status:31:Approved" "$(written 32)" "$(done_step 31)"; drive
  want_code 0 "spec passes on ($setting)"
  ran "spec passes on ($setting)" "spec 31" "spec 32"
  queued_is "29 31" "spec passes on ($setting)"
  specs_left "" "spec passes on ($setting)"
  audit "spec passes on ($setting)"
  drive
  want_code 0 "spec passes on ($setting): the next run"
  # its budget is what the spec step left of it, so only the command of the call is compared
  [ "$(calls)" = 3 ] || fail "spec passes on ($setting): the next run: $(calls) claude calls, 3 expected"
  case "$(sed -n 3p "$CLAUDE_LOG")" in "-p /nightmill:next 31 "*) ;; *) fail "spec passes on ($setting): the next run: call 3 is '$(sed -n 3p "$CLAUDE_LOG")', /nightmill:next 31 expected" ;; esac
  queued_is "29" "spec passes on ($setting): the next run"
  audit "spec passes on ($setting): the next run"

  echo "== passed before the pick, approval $setting: an Approved entry of the spec queue is the first pick, before a better priority"
  spec_case "$pass_cfg"; row 21 Approved story "[Story] Better" High; row 31 Approved story "[Story] Passed" Low
  specs 31
  script "$(done_step 31)" "$(done_step 21)"; drive
  want_code 0 "passed before the pick ($setting)"
  ran "passed before the pick ($setting)" "next 31" "next 21"
  specs_left "" "passed before the pick ($setting)"
  queued_is "" "passed before the pick ($setting)"
  audit "passed before the pick ($setting)"

  echo "== spec passes on and a tie, approval $setting: the run has a queue now, so the tied stories run by number"
  spec_case "$pass_cfg"
  row 23 Approved story "[Story] Print" High; row 21 Approved story "[Story] Export" High; ready 31 "Spec me"
  specs 31
  script "status:31:Approved" "$(done_step 21)" "$(done_step 23)"; drive
  want_code 0 "spec passes on and a tie ($setting)"
  ran "spec passes on and a tie ($setting)" "spec 31" "next 21" "next 23"
  line "$c/out.txt" "$(tie_line High '#21, #23')" "spec passes on and a tie ($setting)"
  queued_is "31" "spec passes on and a tie ($setting): the story stays in the queue for the next run"
  audit "spec passes on and a tie ($setting)"
done

echo "== spec passes on, the move fails: one line, the story stays in the spec queue and the queue is as before"
spec_case; row 31 Approved story "[Story] Passed"; specs 31
sql "CREATE TRIGGER nm_nopass BEFORE INSERT ON queue BEGIN SELECT RAISE(ABORT, 'held by the test'); END" >/dev/null
script "cost:0.10"; drive
want_code 0 "the move fails"
[ "$(grep -c '^drive: #31 was not taken out of the spec queue: ..*' "$c/err.txt")" = 1 ] ||
  fail "the move fails: not one line for #31: $(head -c 800 "$c/err.txt")"
specs_left "31" "the move fails"
queued_is "" "the move fails"
audit "the move fails"

echo "smoke-drive-stuck.sh: ok"
