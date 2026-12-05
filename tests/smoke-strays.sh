#!/usr/bin/env bash
# tests/smoke-strays.sh - strays.sh (iteration 81, #328): the processes an earlier run left behind. The rules run against
# a fixture of processes (NIGHTMILL_PROCS_FIXTURE, no /proc, no sleep), the clock and the slot state are fixed
# (NIGHTMILL_CLOCK_FILE, NIGHTMILL_NOW); the real-process case starts busy loops and looks for them with the real
# readers. The cases are those of "Tests" in docs/specs/iteration-81-stray-processes.md. Needs bash, git and awk, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-strays.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
loops=()
cleanup() {
  local p
  for p in "${loops[@]+"${loops[@]}"}"; do kill "$p" 2>/dev/null || true; done
  rm -rf "$tmp"
}
trap cleanup EXIT
ST="$here/scripts/strays.sh"
NOW=1793880000
M="$tmp/repo"
R="$tmp/wt"
PF="$tmp/procs"
CLOCK="$tmp/clock"
nl=$'\n'

# shellcheck source=../scripts/lib/json.sh
. "$here/scripts/lib/json.sh"
# shellcheck source=../scripts/lib/ledger.sh
. "$here/scripts/lib/ledger.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

git init -q -b main "$M"
mkdir -p "$M/.claude" "$R/slot-1" "$R/slot-2" "$R/slot-3" "$R/hand-made" "$R/.slots" "$tmp/outside"
mkdir "$tmp/plain" && git init -q -b main "$tmp/plain"

write_config() { # write_config [<limits members>] [no-worktrees]: the project's config, and origin/HEAD made to hold it
  local limits=${1:-} wt='"worktrees": { "root": "../wt", "slots": 2 }' blob tree commit
  if [ "${2:-}" = no-worktrees ]; then wt='"parallel": { "roomCheck": true }'; fi
  {
    printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n'
    printf '  "verification": { "check": "true" },\n  "git": { "baseBranch": "main" },\n'
    if [ -n "$limits" ]; then printf '  "limits": { %s },\n' "$limits"; fi
    printf '  %s\n}\n' "$wt"
  } > "$M/.claude/nightmill.json"
  # slot.sh reads the config on origin/HEAD (iteration 48): one commit of that file, no remote needed
  blob=$(git -C "$M" hash-object -w -- "$M/.claude/nightmill.json")
  tree=$(printf '100644 blob %s\tnightmill.json\n' "$blob" | git -C "$M" mktree)
  tree=$(printf '040000 tree %s\t.claude\n' "$tree" | git -C "$M" mktree)
  commit=$(git -C "$M" -c user.name=t -c user.email=t@example.invalid commit-tree -m base "$tree")
  git -C "$M" update-ref refs/remotes/origin/main "$commit"
  git -C "$M" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}
write_config

echo "$NOW" > "$CLOCK"
export NIGHTMILL_CLOCK_FILE="$CLOCK" NIGHTMILL_NOW=$NOW
LEDGER="$R/.slots/ledger.tsv"

lstamp() { local s; s=$(ledger_stamp "$1"); printf '%s' "${s%Z}"; } # the local marker stamp of a time

dead_pid() { local p; sleep 0 & p=$!; wait "$p" 2>/dev/null || true; printf '%s' "$p"; }

# a process slot.sh sees as alive on every system (on Git Bash it asks for the Windows id, /proc/<pid>/winpid)
sleep 300 > /dev/null 2>&1 & live_bg=$!
loops+=("$live_bg")
live_pid() { if [ -r "/proc/$live_bg/winpid" ]; then cat "/proc/$live_bg/winpid"; else printf '%s' "$live_bg"; fi; }

slots() { # slots <state of slot 1> [<state of slot 2>]: free, running, stalled, taking or died
  local n=0 s
  rm -f "$R/.slots"/slot-*.json
  for s in "$@"; do
    n=$((n + 1))
    case "$s" in
      free) ;;
      running) json_marker_report "$n" "feat/s$n" "$(lstamp $((NOW - 3000)))" next implementer check "$(lstamp $((NOW - 60)))" > "$R/.slots/slot-$n.json" ;;
      stalled) json_marker_report "$n" "feat/s$n" "$(lstamp $((NOW - 9000)))" next implementer check "$(lstamp $((NOW - 7200)))" > "$R/.slots/slot-$n.json" ;;
      taking) json_marker_taking "$n" "feat/s$n" "$(lstamp $((NOW - 300)))" "$(live_pid)" > "$R/.slots/slot-$n.json" ;;
      died) json_marker_taking "$n" "feat/s$n" "$(lstamp $((NOW - 300)))" "$(dead_pid)" > "$R/.slots/slot-$n.json" ;;
      *) fail "slots: unknown state $s" ;;
    esac
  done
}
: > "$LEDGER"
ledger_line() { # ledger_line <kind> <epoch> <slot> <name>: one line of the ledger, eleven fields
  printf '%s\t%s\t%s\tfeat/x\t%s\tnext\timplementer\t\t\t\t\n' "$1" "$(ledger_stamp "$2")" "$3" "$4" >> "$LEDGER"
}

# P <pid> <ppid> <age s> <cpu> <MB or -> <state> <mark> <cwd> <command>: one process of the fixture
P() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$((NOW - $3))" "$4" "$5" "$6" "$7" "$8" "$9" >> "$PF"; }
fresh() { : > "$PF"; }
claude_row() { P 50 1 90000 0 300 S 0 / claude; }

out=""; err=""; code=0; note=""
strip_note() { # the Git Bash note line, when the text form starts with it, goes to $note; $out keeps the rest
  note=""
  case "$out" in
    "stray: note: "*) note=${out%%$'\n'*}; case "$out" in *$'\n'*) out=${out#*$'\n'} ;; *) out="" ;; esac ;;
  esac
}
run() { # run [args]: strays.sh from the checkout; the output in $out, standard error in $err, the exit code in $code
  set +e
  out=$(cd "$M" && NIGHTMILL_PROCS_FIXTURE="$PF" bash "$ST" "$@" 2> "$tmp/err.txt"; echo "rc=$?")
  set -e
  code=${out##*rc=}; out=${out%rc=*}; out=${out%$'\n'}
  strip_note
  err=$(cat "$tmp/err.txt")
}
code_is() { [ "$code" = "$2" ] || fail "$1: exit code $code, expected $2: $out / $err"; }
pids() { printf '%s\n' "$out" | awk -F '\t' '$1 == "stray" { printf "%s ", $2 }'; } # the porcelain's pids, in order
checked() { printf '%s\n' "$out" | awk -F '\t' '$1 == "checked" { print $2 }'; }
reasons() { printf '%s\n' "$out" | awk -F '\t' '$1 == "stray" { printf "%s ", $7 }'; }
# expect_list <name> <pids>: porcelain run; the leftovers are exactly these pids, in this order
expect_list() {
  run --porcelain
  code_is "$1" 0
  [ "$(pids)" = "$2 " ] || { [ -z "$2" ] && [ -z "$(pids)" ]; } || fail "$1: leftovers [$(pids)], expected [$2]: $out"
}
expect_k() { [ "$(checked)" = "$2" ] || fail "$1: $(checked) processes looked at, expected $2: $out"; }
text_has() { # text_has <name> <needle>: the text form of the last call has the needle
  case "$out" in *"$2"*) ;; *) fail "$1: no '$2' in: $out" ;; esac
}

echo "== rule 1: no slot"
slots free free
fresh; P 101 1 700 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "slot 1 is free" 101
run
text_has "slot 1 is free" "stray: process 101, slot 1, running 11m"
text_has "slot 1 is free" ", slot 1 is free: sleep 99"
fresh; P 102 1 700 0 10 S 0 "$R/slot-3" "sleep 99"
expect_list "slot above the count" 102
fresh; P 103 1 700 0 10 S 0 "$R/slot-1/sub/dir" "sleep 99"
expect_list "below a slot folder" 103
slots died free
fresh; P 104 1 700 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "take died" 104
run
text_has "take died" "slot 1's take died"
run --porcelain
[ "$(reasons)" = "no-slot " ] || fail "take died: reason $(reasons)"

echo "== rule 2: outlived its step"
slots running free
: > "$LEDGER"
fresh; P 110 1 700 0 10 S 0 "$R/slot-1" "sleep 99"
ledger_line step $((NOW - 700 + 61)) 1 implement
expect_list "ledger line 61 s after the start" 110
run
text_has "outlived" "outlived its step (slot 1 recorded implement at $(ledger_stamp $((NOW - 700 + 61))))"
run --porcelain
[ "$(reasons)" = "outlived-step " ] || fail "outlived: reason $(reasons)"
: > "$LEDGER"
ledger_line step $((NOW - 700 + 60)) 1 implement
expect_list "ledger line 60 s after the start" ""
: > "$LEDGER"
ledger_line step $((NOW - 700 + 500)) 2 other
expect_list "a line of another slot" ""
: > "$LEDGER"
ledger_line step $((NOW - 700 + 100)) 1 tests
ledger_line report $((NOW - 700 + 200)) 1 ""
expect_list "two later lines" 110
run
text_has "latest line, empty name" "(slot 1 recorded report at $(ledger_stamp $((NOW - 700 + 200))))"
: > "$LEDGER"
# iteration 107 (#534): a launch line (field 3 a stamp, field 4 the slot, field 10 the issue) and a tokens line newer
# than the process are not lines of slot 1: the process is not outlived-step, and the porcelain is the same as without them
ledger_line step $((NOW - 700 + 20)) 1 implement
run --porcelain
without=$out
printf 'launch\t%s\t%s\t1\timplementer\tm\t5\t3000\t60000\t1\t\n' "$(ledger_stamp $((NOW - 700 + 300)))" "$(ledger_stamp $((NOW - 700 + 100)))" >> "$LEDGER"
printf 'tokens\t%s\t%s\t1\t1\tusage\t\t1\t2\t3\t4\n' "$(ledger_stamp $((NOW - 700 + 400)))" "$(ledger_stamp $((NOW - 700 + 100)))" >> "$LEDGER"
expect_list "a launch line and a tokens line newer than the process" ""
run --porcelain
[ "$out" = "$without" ] || fail "the porcelain changes with a launch line and a tokens line: [$out] / [$without]"
: > "$LEDGER"

echo "== rule 3: busy with no run behind it"
slots stalled free
fresh; P 120 1 700 10 10 S 0 "$R/slot-1" "python3 loop.py"; P 121 1 700 9 10 S 0 "$R/slot-2" "python3 other.py"
slots stalled stalled
expect_list "cpu 10 listed, 9 not" 120
run
text_has "busy" "busy with no run behind it: python3 loop.py"
slots running free
fresh; P 122 1 700 90 10 S 0 "$R/slot-1" "python3 loop.py"
expect_list "a running slot" ""
slots taking free
expect_list "a taking step" ""
slots stalled free
fresh; claude_row; P 123 50 700 90 10 S 0 "$R/slot-1" "python3 loop.py"
expect_list "a claude ancestor" ""

echo "== rule 4: running longer than limits.minutesPerIssue"
slots running free
fresh; P 130 1 $((181 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "181 min, no limits" 130
run
text_has "too long" "running longer than limits.minutesPerIssue (180 min)"
fresh; P 131 1 $((180 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "180 min" ""
write_config '"minutesPerIssue": 1440'
fresh; P 132 1 $((181 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "limit 1440, 181 min" ""
write_config '"minutesPerIssue": 200'
fresh; P 133 1 $((201 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "limit 200, 201 min" 133
run
text_has "limit 200" "(200 min)"
write_config '"minutesPerIssue": 2000'
fresh; P 135 1 $((1500 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "limit 2000, 1500 min" ""
fresh; P 136 1 $((2001 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "limit 2000, 2001 min" 136
run
text_has "limit 2000" "running longer than limits.minutesPerIssue (2000 min)"
write_config '"minutesPerIssue": 10081'
fresh; P 137 1 $((181 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "limit 10081 counts as 180" 137
write_config '"minutesPerIssue": 0'
fresh; P 134 1 $((181 * 60)) 0 10 S 0 "$R/slot-1" "sleep 99"
expect_list "limit 0 counts as 180" 134
[ -z "$err" ] || fail "limit 0: a note on standard error: $err"
write_config '"minutesPerIssue": "x"'
expect_list "limit x counts as 180" 134
[ -z "$err" ] || fail "limit x: a note on standard error: $err"
write_config

echo "== the age floor"
slots free free
fresh; P 140 1 599 0 10 S 0 "$R/slot-1" "sleep 99"; P 141 1 600 0 10 S 0 "$R/slot-1" "sleep 98"
expect_list "599 and 600 s" 141
expect_k "599 and 600 s" 2

echo "== the main checkout: only a run's processes"
slots free free
fresh; P 150 1 700 50 10 S 1 "$M" "node server.js"
expect_list "orphan with the mark, parent 1" 150
run
text_has "main checkout" "stray: process 150, no slot, running 11m"
text_has "main checkout" "busy with no run behind it: node server.js"
fresh; P 2 1 90000 0 5 S 0 / systemd; P 151 2 700 50 10 S 1 "$M" "node server.js"
expect_list "parent named systemd" 151
fresh; P 3 1 90000 0 5 S 0 / launchd; P 152 3 700 50 10 S 1 "$M/sub" "node server.js"
expect_list "parent named launchd, below the checkout" 152
for mark in 0 -; do
  fresh; P 153 1 $((300 * 60)) 50 10 S "$mark" "$M" "node server.js"
  run --porcelain
  code_is "mark $mark" 0
  [ -z "$(pids)" ] || fail "mark $mark: listed: $out"
  expect_k "mark $mark" 0
done
fresh; claude_row; P 154 50 $((181 * 60)) 0 10 S 0 "$M" "node server.js"; P 155 50 700 0 10 S 0 "$M" "node other.js"
expect_list "a child of a claude process" 154
expect_k "a child of a claude process" 2
fresh; P 60 1 90000 0 5 S 0 / gnome-terminal; P 61 60 90000 0 5 S 1 "$M" "bash"; P 62 61 $((181 * 60)) 50 10 S 1 "$M" "node server.js"
run --porcelain
[ -z "$(pids)" ] || fail "the maintainer's own shell: listed: $out"
expect_k "the maintainer's own shell" 0
fresh; P 70 1 $((300 * 60)) 90 10 S 1 "$M" "claude"; P 71 1 $((300 * 60)) 90 10 S 1 "$M" "node /usr/lib/claude-code/cli.js"
run --porcelain
[ -z "$(pids)" ] || fail "a claude process: listed: $out"
expect_k "a claude process" 0
slots free free
fresh; P 80 1 $((300 * 60)) 90 10 Z 0 "$R/slot-1" "defunct"
run --porcelain
[ -z "$(pids)" ] || fail "a zombie: listed: $out"
expect_k "a zombie" 0
fresh; P 81 1 $((300 * 60)) 90 10 S 0 "$R/hand-made" "node server.js"; P 82 1 $((300 * 60)) 90 10 S 1 "$tmp/outside" "node server.js"
run --porcelain
[ -z "$(pids)" ] || fail "a folder that is not a slot: listed: $out"
expect_k "a folder that is not a slot" 0
write_config "" no-worktrees
fresh; P 83 1 $((300 * 60)) 90 10 S 0 "$tmp/repo-wt/slot-1" "node server.js"
run --porcelain
code_is "no worktrees" 0
[ -z "$(pids)" ] && expect_k "no worktrees" 0
write_config

echo "== the order, and the first reason only"
slots free free
fresh
P 300 1 700 20 10 S 0 "$R/slot-1" "a"
P 200 1 800 50 10 S 0 "$R/slot-1" "b"
P 100 1 900 20 10 S 0 "$R/slot-1" "c"
P 90 1 900 20 10 S 0 "$R/slot-1" "d"
expect_list "the order" "200 90 100 300"
fresh; P 160 1 $((181 * 60)) 50 10 S 0 "$R/slot-1" "sleep 99"
run
[ "$(printf '%s\n' "$out" | grep -c '^stray: process')" = 1 ] || fail "two reasons: not one line: $out"
text_has "first reason" "slot 1 is free"
case "$out" in *"busy with no run"*|*"running longer"*) fail "a second reason is named: $out" ;; esac

echo "== the body, the porcelain and the command"
slots free free
fresh; P 4321 1 22320 37 128 S 0 "$R/slot-1" "python3 serve.py"
run
code_is "body" 0
want="stray: process 4321, slot 1, running 6h12m, CPU 37%, memory 128 MB, slot 1 is free: python3 serve.py${nl}stray: 1 leftover; nothing was stopped (the maintainer decides)"
[ "$out" = "$want" ] || { printf '%s\n--- wanted\n%s\n' "$out" "$want"; fail "body: the text form differs"; }
run --porcelain
want=$(printf 'checked\t1\nstray\t4321\t1\t22320\t37\t128\tno-slot\tpython3 serve.py')
[ "$out" = "$want" ] || { printf '%s\n--- wanted\n%s\n' "$out" "$want"; fail "porcelain differs"; }
printf '%s\n' "$out" | awk -F '\t' '$1 == "stray" && NF != 8 { bad = 1 } END { exit bad }' || fail "a stray line has not eight fields"
fresh; P 4322 1 22320 37 - S 0 "$R/slot-1" "python3 serve.py"
run
text_has "unknown memory" "memory unknown, slot 1 is free"
run --porcelain
[ "$(printf '%s\n' "$out" | awk -F '\t' '$1 == "stray" { print $6 }')" = - ] || fail "unknown memory is not - in the porcelain: $out"
fresh; P 4324 1 700 90 10 S 1 "$M" "node server.js"
run --porcelain
[ "$(printf '%s\n' "$out" | awk -F '\t' '$1 == "stray" { print "[" $3 "]" }')" = "[]" ] || fail "no slot is not an empty field: $out"
# a command is cleaned (control characters removed, runs of spaces made one) and cut with "..."
esc=$(printf '\033')
long=$(printf 'z%.0s' $(seq 1 100))
fresh; P 4325 1 22320 1 10 S 0 "$R/slot-1" "echo${esc}x     y $long"
run
case "$out" in *"$esc"*) fail "an escape character is left in the output" ;; esac
line=$(printf '%s\n' "$out" | grep '^stray: process 4325')
cmd=${line#*slot 1 is free: }
case "$cmd" in "echox y zzz"*"...") ;; *) fail "the command is not cleaned and cut: [$cmd]" ;; esac
[ "${#cmd}" -ge 80 ] && [ "${#cmd}" -le 83 ] || fail "the command is not cut to 80 characters: ${#cmd} [$cmd]"
run --porcelain
case "$out" in *"$esc"*) fail "an escape character is left in the porcelain" ;; esac

echo "== none, and the fixture's own rules"
fresh
run
code_is "none" 0
[ "$out" = "stray: none (0 processes of this project looked at)" ] || fail "none: $out"
run --porcelain
[ "$out" = "$(printf 'checked\t0')" ] || fail "none, porcelain: $out"
fresh; printf '# a comment\n\n' >> "$PF"; P 170 1 700 0 10 S 0 "$R/slot-1" "sleep 99"
run
text_has "comments" "stray: process 170"
printf 'unavailable\tno process list here\n' > "$PF"
run
code_is "unavailable" 1
[ "$out" = "stray: not checked: unavailable (no process list here)" ] || fail "unavailable: $out"
run --porcelain
code_is "unavailable, porcelain" 1
[ "$out" = "$(printf 'unavailable\tno process list here')" ] || fail "unavailable, porcelain: $out"
printf 'garbage\n' > "$PF"
run
code_is "a bad line" 2
[ "$err" = "stray: NIGHTMILL_PROCS_FIXTURE line 1 is not a process record" ] || fail "a bad line: $err"
saved_pf=$PF; PF="$tmp/no-such-file"
run
code_is "a missing fixture" 2
[ "$err" = "stray: cannot read NIGHTMILL_PROCS_FIXTURE: $tmp/no-such-file" ] || fail "a missing fixture: $err"
PF=$saved_pf
fresh
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    run
    [ "$note" = "stray: note: Git Bash shows only processes it started, and a process started by Claude Code shows the parent 1" ] || fail "Git Bash: no note first: $out" ;;
  *)
    run
    case "$out" in *"Git Bash"*) fail "the Git Bash note on another system: $out" ;; esac ;;
esac

echo "== usage and configuration errors"
for args in "--x" "--porcelain x" "x" "--porcelain --porcelain"; do
  # shellcheck disable=SC2086
  run $args
  code_is "usage: $args" 2
  [ "$err" = "usage: strays.sh [--porcelain]" ] || fail "usage: $args: $err"
  [ -z "$out" ] || fail "usage: $args: something on standard output: $out"
done
set +e
(cd "$tmp/outside" && GIT_CEILING_DIRECTORIES="$tmp" NIGHTMILL_PROCS_FIXTURE="$PF" bash "$ST") > "$tmp/o.txt" 2> "$tmp/e.txt"
code=$?
set -e
code_is "outside a checkout" 2
grep -qF "stray: run strays.sh from inside a checkout of the project" "$tmp/e.txt" || fail "outside a checkout: $(cat "$tmp/e.txt")"
set +e
(cd "$tmp/plain" && NIGHTMILL_PROCS_FIXTURE="$PF" bash "$ST") > "$tmp/o.txt" 2> "$tmp/e.txt"
code=$?
set -e
code_is "no config" 2
grep -qF "run /nightmill:init" "$tmp/e.txt" || fail "no config: $(cat "$tmp/e.txt")"

echo "== nothing is changed"
before=$(git -C "$M" status --porcelain --untracked-files=all)
slots free free
fresh; P 180 1 700 90 10 S 0 "$R/slot-1" "sleep 99"
s1=$(ls -R "$R" | cksum)
run
run --porcelain
[ "$(git -C "$M" status --porcelain --untracked-files=all)" = "$before" ] || fail "the repository changed"
[ "$(ls -R "$R" | cksum)" = "$s1" ] || fail "the worktree root changed"

echo "== real processes"
unset NIGHTMILL_PROCS_FIXTURE
export -n NIGHTMILL_PROCS_FIXTURE 2>/dev/null || true
slots free free
cd "$M"
loopcmd='while :; do :; done'
( cd "$R/slot-1" && exec bash -c "$loopcmd" ) & slot_pid=$!
loops+=("$slot_pid")
( cd "$tmp/outside" && exec bash -c "$loopcmd" ) & out_pid=$!
loops+=("$out_pid")
detached() { # detached <pidfile> <marked|unmarked>: a loop in the checkout whose starter has ended
  if [ "$2" = marked ]; then
    ( cd "$M" && CLAUDECODE=1 bash -c 'echo $$ > "$0"; exec bash -c "$1"' "$1" "$loopcmd" & )
  else
    ( cd "$M" && env -u CLAUDECODE bash -c 'echo $$ > "$0"; exec bash -c "$1"' "$1" "$loopcmd" & )
  fi
  local i=0
  while [ ! -s "$1" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
  [ -s "$1" ] || fail "a detached loop did not start"
  loops+=("$(cat "$1")")
}
detached "$tmp/marked.pid" marked
detached "$tmp/unmarked.pid" unmarked
marked_pid=$(cat "$tmp/marked.pid"); unmarked_pid=$(cat "$tmp/unmarked.pid")
( cd "$M" && true & )
sleep 1
alive() { # alive <name>: every loop still runs
  local p
  for p in "$slot_pid" "$out_pid" "$marked_pid" "$unmarked_pid"; do kill -0 "$p" 2>/dev/null || fail "$1: the process $p was stopped"; done
}
real() { # real: strays.sh with the real readers; $out, $err and $code as run sets them
  set +e
  out=$(cd "$M" && env -u NIGHTMILL_PROCS_FIXTURE bash "$ST" "$@" 2> "$tmp/err.txt"; echo "rc=$?")
  set -e
  code=${out##*rc=}; out=${out%rc=*}; out=${out%$'\n'}
  strip_note
  err=$(cat "$tmp/err.txt")
}
real_ok=1
case "$(uname -s)" in Linux|MINGW*|MSYS*|CYGWIN*) must=1 ;; *) must=0 ;; esac
unset NIGHTMILL_CLOCK_FILE NIGHTMILL_NOW
real
if [ "$code" = 1 ] && [ "$must" = 0 ]; then
  case "$out" in "stray: not checked: unavailable ("*")") real_ok=0 ;; esac
fi
if [ "$real_ok" = 1 ]; then
  code_is "real, young processes" 0
  case "$out" in "stray: none ("*" processes of this project looked at)") ;; *) fail "real, young processes: $out" ;; esac
  alive "real, young processes"
  later=$(( $(date +%s) + 3600 ))
  echo "$later" > "$CLOCK"
  export NIGHTMILL_CLOCK_FILE="$CLOCK"
  real
  code_is "real, an hour later" 0
  alive "real, an hour later"
  n=$(printf '%s\n' "$out" | grep -c '^stray: process ' || true)
  [ "$n" = 2 ] || fail "real, an hour later: $n leftovers, expected 2: $out"
  slot_line=$(printf '%s\n' "$out" | grep "^stray: process $slot_pid, " || true)
  [ -n "$slot_line" ] || fail "real: the slot loop $slot_pid is not listed: $out"
  case "$slot_line" in "stray: process $slot_pid, slot 1, running 1h00m, CPU "*"slot 1 is free: bash -c while :; do :; done") ;; *) fail "real: the slot loop line: $slot_line" ;; esac
  marked_line=$(printf '%s\n' "$out" | grep "^stray: process $marked_pid, " || true)
  [ -n "$marked_line" ] || fail "real: the marked loop $marked_pid is not listed: $out"
  case "$marked_line" in "stray: process $marked_pid, no slot, running 1h00m, CPU "*"busy with no run behind it: bash -c while :; do :; done") ;; *) fail "real: the marked loop line: $marked_line" ;; esac
  case "$out" in *"$unmarked_pid"*) fail "real: the unmarked loop in the checkout is listed" ;; esac
  case "$out" in *"$out_pid"*) fail "real: the loop outside the project is listed" ;; esac
  case "$out" in *"process $$,"*) fail "real: the test's own shell is listed" ;; esac
  real --porcelain
  [ "$(printf '%s\n' "$out" | awk -F '\t' '$1 == "stray"' | wc -l | tr -d ' ')" = 2 ] || fail "real, porcelain: not two leftovers: $out"
  alive "real, porcelain"
fi

echo "STRAYS OK"
