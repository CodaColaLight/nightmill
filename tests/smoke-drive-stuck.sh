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

echo "smoke-drive-stuck.sh: ok"
