#!/usr/bin/env bash
# tests/smoke-pick.sh - scripts/pick.sh against a throwaway project and a fake gh (iteration 114, #541;
# docs/specs/iteration-114-one-command-pick.md, decisions 1 to 8 and "Tests"). The script picks the issue a skill works
# on (the rules of picking.md: status, label, priority order, ties, a named issue's refusals), runs the gate's point 2
# right after the picking line, prints every value from the board without control characters, and claims the issue
# (assign, read back, take the assignment back when another run claimed it). Iteration 141 (#521;
# docs/specs/iteration-141-issue-dependencies.md): an issue that waits for another one is not picked. Needs bash, git, awk and gh's fake; no
# network. Every gh call is logged through tests/fake-gh.sh. Fixtures: tests/fixtures/pick/.
# bash 3.2 and Git Bash: no associative arrays, no printf %q, no ${x,,}, no mapfile.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PICK="$here/scripts/pick.sh"
fx="$here/tests/fixtures/pick"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-pick.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd)
unset NIGHTMILL_RUN_STARTED NIGHTMILL_ISSUES_LEFT NIGHTMILL_CLOCK_FILE WORKER_SLOTS CLAUDE_PLUGIN_ROOT
export FAKE_GH_LIB="$here/tests/fake-gh.sh"
export FAKE_DEPS="$here/tests/fixtures/deps/gh-deps.sh"
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$PICK" ] || fail "scripts/pick.sh does not exist"

mkdir -p "$tmp/bin" "$tmp/state"
# the fake gh. State (in $FAKE_DIR): assignees (one login per line), status (what the claim's read-back answers), views
# (the number of assignee views so far). Knobs (environment): FAKE_BOARD (the file item-list answers without --jq),
# FAKE_STATE (the answer of issue view --json state, default OPEN), FAKE_STATUS_AFTER=<name> (after an add the status is
# <name>), FAKE_RACE=<login> (an add also adds that login), FAKE_RACE_READ=<login> (the second assignee view also lists
# that login, which is then assigned), FAKE_FAIL=<word> (the call holding the word fails with "fake gh: boom"),
# FAKE_EPIC (the file the gate's parent query answers), FAKE_SNAPSHOT=<copy> with FAKE_PICK_OUT=<file> (the parent query
# first copies that file to <copy>). The dependency query is answered by tests/fixtures/deps/gh-deps.sh (DEPS_FIX,
# DEPS_MODE, DEPS_STATUS_FIELD) and logged as 'deps <n> ...'.
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"
case "$*" in *blockedBy*) DEPS_LOG=$GH_LOG exec bash "$FAKE_DEPS" "$@" ;; esac
fake_gh_log "$@"
S=$FAKE_DIR
bad() { echo "unexpected gh call: $*" >&2; exit 1; }
if [ -n "${FAKE_FAIL:-}" ]; then
  case " $* " in *"$FAKE_FAIL"*) echo "fake gh: boom" >&2; exit 1 ;; esac
fi
hasj=0; json=""; p=""
for a in "$@"; do
  case "$p" in --jq | -q) hasj=1 ;; --json) json=$a ;; esac
  p=$a
done
case "${1:-} ${2:-}" in
  "api user") echo agent ;;
  "api graphql")
    case "$*" in
      *"parent {"*)
        if [ -n "${FAKE_SNAPSHOT:-}" ]; then cp "$FAKE_PICK_OUT" "$FAKE_SNAPSHOT"; fi
        if [ -n "${FAKE_EPIC:-}" ]; then cat "$FAKE_EPIC"; else echo '{"data":{"repository":{"issue":{"parent":null}}}}'; fi ;;
      *) bad "$@" ;;
    esac ;;
  "project item-list")
    if [ "$hasj" = 1 ]; then cat "$S/status"; else cat "$FAKE_BOARD"; fi ;;
  "issue view")
    case "$json" in
      state) echo "${FAKE_STATE:-OPEN}" ;;
      assignees)
        n=$(cat "$S/views" 2> /dev/null || echo 0); n=$((n + 1)); echo "$n" > "$S/views"
        if [ "$n" = 2 ] && [ -n "${FAKE_RACE_READ:-}" ]; then
          grep -qxF "$FAKE_RACE_READ" "$S/assignees" || echo "$FAKE_RACE_READ" >> "$S/assignees"
        fi
        awk 'NR > 1 { printf "," } { printf "%s", $0 } END { print "" }' "$S/assignees" ;;
      labels)
        # iteration 148: the labels of $S/labels, in the form the filter of the call asks for
        f=$S/labels; [ -f "$f" ] || f=/dev/null
        case "$*" in
          *join*) awk 'NR > 1 { printf "," } { printf "%s", $0 } END { print "" }' "$f" ;;
          *) if [ "$hasj" = 1 ]; then cat "$f"
             else awk 'BEGIN { printf "{\"labels\":[" } { printf "%s{\"name\":\"%s\"}", (NR > 1 ? "," : ""), $0 } END { print "]}" }' "$f"; fi ;;
        esac ;;
      *) bad "$@" ;;
    esac ;;
  "issue edit")
    p=""
    for a in "$@"; do
      case "$p" in
        --add-assignee)
          grep -qxF agent "$S/assignees" || echo agent >> "$S/assignees"
          if [ -n "${FAKE_RACE:-}" ]; then grep -qxF "$FAKE_RACE" "$S/assignees" || echo "$FAKE_RACE" >> "$S/assignees"; fi
          if [ -n "${FAKE_STATUS_AFTER:-}" ]; then printf '%s\n' "$FAKE_STATUS_AFTER" > "$S/status"; fi ;;
        --remove-assignee)
          { grep -vxF agent "$S/assignees" || true; } > "$S/assignees.new"; mv "$S/assignees.new" "$S/assignees" ;;
      esac
      p=$a
    done ;;
  *) bad "$@" ;;
esac
GH
chmod +x "$tmp/bin/gh"
export FAKE_DIR="$tmp/state"

c="$tmp/p"
mkdir -p "$c"
git init -q --bare -b main "$c/origin.git"
git init -q -b main "$c/main"
main="$c/main"
git -C "$main" config user.email test@example.invalid
git -C "$main" config user.name test
git -C "$main" config commit.gpgsign false
git -C "$main" remote add origin "$c/origin.git"
export GH_LOG="$c/gh.log"
: > "$GH_LOG"

# set_cfg <extra members or empty> [no-project]: write, commit and push the config on main in the main checkout
set_cfg() {
  local gh='"github": { "owner": "acme", "repo": "widgets", "projectNumber": 1'"${GH_EXTRA:-}"' }'
  [ "${2:-}" != no-project ] || gh='"github": { "owner": "acme", "repo": "widgets" }'
  mkdir -p "$main/.claude"
  printf '{\n  %s,\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2 }%s\n}\n' "$gh" "${1:+,$'\n'  $1}" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2> /dev/null
  git -C "$main" fetch -q origin
}
set_cfg ""
git -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

PATH="$tmp/bin:$PATH"
export PATH

# knobs_off: no knob of the fake gh is set
knobs_off() { unset FAKE_STATE FAKE_STATUS_AFTER FAKE_RACE FAKE_RACE_READ FAKE_FAIL FAKE_EPIC FAKE_SNAPSHOT FAKE_PICK_OUT NIGHTMILL_RUN_STARTED NIGHTMILL_CLOCK_FILE DEPS_FIX DEPS_MODE DEPS_STATUS_FIELD; }
# board <fixture>: the board the fake gh answers; knobs off
board() { FAKE_BOARD="$fx/$1"; export FAKE_BOARD; knobs_off; }
# claim_state <assignees, comma separated or empty> <status>: the issue's state for a claim; knobs off
claim_state() {
  : > "$FAKE_DIR/assignees"
  if [ -n "$1" ]; then printf '%s\n' "$1" | tr ',' '\n' > "$FAKE_DIR/assignees"; fi
  printf '%s\n' "$2" > "$FAKE_DIR/status"
  rm -f "$FAKE_DIR/views"
  knobs_off
}
board board.json

# run <args>: pick.sh from the main checkout; $out (exact standard output), $err, $code; the gh log starts empty
run() {
  : > "$GH_LOG"
  (cd "$main" && bash "$PICK" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt")
}
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected (out: $out; err: $err)"; }
want_out() { # want_out <case> <text>: the whole standard output is exactly this text (lines end with LF)
  printf '%s\n' "$2" > "$c/want.txt"
  cmp -s "$c/want.txt" "$c/out.txt" || fail "$1: the standard output is [$out], [$2] expected"
}
want_quiet() { [ -z "$err" ] || fail "$1: standard error is not empty: $err"; }
# want_log <case> <line>...: the gh log is exactly these lines (none: empty)
want_log() {
  local label=$1
  shift
  if [ "$#" = 0 ]; then
    [ ! -s "$GH_LOG" ] || fail "$label: gh was called: $(cat "$GH_LOG")"
    return 0
  fi
  printf '%s\n' "$@" > "$c/wantlog.txt"
  cmp -s "$c/wantlog.txt" "$GH_LOG" || fail "$label: the gh calls are [$(cat "$GH_LOG")], [$(cat "$c/wantlog.txt")] expected"
}
LIST='project item-list 1 --owner acme --limit 200 --format json'
gate_line() { printf 'api graphql -f "query=query { repository(owner: \\"acme\\", name: \\"widgets\\") { issue(number: %s) { parent { number labels(first: 100) { nodes { name } } } } } }"\n' "$1"; }
state_line() { printf 'issue view %s --json state --jq .state\n' "$1"; }
no_gate() { if grep -q 'parent {' "$GH_LOG"; then fail "$1: the gate was run: $(cat "$GH_LOG")"; fi; }
no_edit() { if grep -q 'issue edit' "$GH_LOG"; then fail "$1: an issue was edited: $(cat "$GH_LOG")"; fi; }
TAB=$'\t'

USAGE='usage: pick.sh --skill <spec|next|fix> [--issue <n> | [--all] [--from <file>] [--except <n>[,<n>...]] [--porcelain]] [--no-gate] | --claim --issue <n> --expected <status>'

echo "== -h and --help"
for a in -h --help; do
  run "$a"
  want_code 0 "$a"; want_out "$a" "$USAGE"; want_quiet "$a"; want_log "$a"
done
run --skill spec --issue 7 --help
want_code 0 "help last"; want_out "help last" "$USAGE"; want_log "help last"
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
usage_case "no mode" --issue 7
usage_case "nothing at all"
usage_case "--skill other" --skill other
usage_case "--issue 0" --skill spec --issue 0
usage_case "--issue text" --skill spec --issue x
usage_case "--issue too long" --skill spec --issue 1234567890
usage_case "--all with --issue" --skill fix --all --issue 7
usage_case "--from with --issue" --skill spec --from "$fx/board.json" --issue 7
usage_case "--except with --issue" --skill spec --except 5 --issue 7
usage_case "--porcelain with --issue" --skill spec --porcelain --issue 7
usage_case "--except 1,,2" --skill fix --all --except 1,,2
usage_case "--except text" --skill spec --except a
usage_case "--claim without --expected" --claim --issue 7
usage_case "--claim without --issue" --claim --expected Ready
usage_case "--claim with --skill" --claim --issue 7 --expected Ready --skill spec
usage_case "--claim with --no-gate" --claim --issue 7 --expected Ready --no-gate
usage_case "--expected empty" --claim --issue 7 --expected ""
usage_case "--expected too long" --claim --issue 7 --expected "$(printf 'x%.0s' $(seq 1 61))"
usage_case "--expected with a control character" --claim --issue 7 --expected "$(printf 'a\tb')"
usage_case "a flag twice" --skill spec --skill next
usage_case "--issue twice" --skill spec --issue 7 --issue 8
usage_case "an unknown flag" --skill spec --bogus
usage_case "a word" --skill spec 7
usage_case "a flag without its value" --skill spec --issue

echo "== board picks: the rules of today"
run --skill spec
want_code 0 "spec"; want_out "spec" 'Picking #11 "[Story] Eleven": Ready, High, highest priority of 2 Ready stories'; want_quiet "spec"
fake_gh_expect "spec pick" "$fx/expected-pick-spec.txt" || exit 1
run --skill next
want_code 0 "next"; want_out "next" 'Picking #21 "[Story] Twenty-one": Approved, Critical, highest priority of 2 Approved stories'; want_quiet "next"
want_log "next" "$LIST" "deps 21 23" "$(gate_line 21)"
run --skill fix
want_code 0 "fix"; want_out "fix" 'Picking #14 "[Bug] Fourteen": Ready, High, highest priority of 2 Ready bugs'; want_quiet "fix"
want_log "fix" "$LIST" "deps 13 14" "$(gate_line 14)"

echo "== one candidate, and priorities outside the list"
board board-one.json
run --skill next
want_code 0 "one"; want_out "one" 'Picking #21 "[Story] Twenty-one": Approved, Critical, only Approved story'
board board-unranked.json
run --skill next
want_code 0 "unranked"; want_out "unranked" 'Picking #83 "[Story] Eighty-three": Approved, Low, highest priority of 3 Approved stories'
run --skill next --from "$fx/board-unranked.json" --except 83 --no-gate
want_code 6 "unranked tie"
want_out "unranked tie" 'Tie: 2 issues at Approved and no priority.
Picking #81 "[Story] Eighty-one": Approved, no priority, highest priority of 2 Approved stories
Picking #82 "[Story] Eighty-two": Approved, no priority, highest priority of 2 Approved stories'
want_log "unranked tie" "deps 81 82"

echo "== a tie: the issues in the order of the listing, and no gate"
board board-tie.json
run --skill next
want_code 6 "tie"
want_out "tie" 'Tie: 2 issues at Approved and High.
Picking #25 "[Story] Twenty-five": Approved, High, highest priority of 3 Approved stories
Picking #24 "[Story] Twenty-four": Approved, High, highest priority of 3 Approved stories'
want_quiet "tie"
want_log "tie" "$LIST" "deps 24 25 27"

echo "== a named issue (rule 1): every refusal and every acceptance"
board board.json
named() { # named <label> <exit> <skill> <issue> <text>
  run --skill "$3" --issue "$4"
  want_code "$2" "named $1"
  want_out "named $1" "$5"
  want_quiet "named $1"
}
# refused: the log holds the listing, and for /next the state of the issue once the epic and bug checks passed
refused() { # refused <label> <skill> <issue> <text> [state]: exit 5, the line, no gate, no edit
  named "$1" 5 "$2" "$3" "$4"
  no_gate "named $1"; no_edit "named $1"
  if [ "${5:-}" = state ]; then
    case "$(cat "$GH_LOG")" in
      "$LIST" | "$LIST"$'\n'"$(state_line "$3")") ;;
      *) fail "named $1: the gh calls are [$(cat "$GH_LOG")]" ;;
    esac
  else
    want_log "named $1" "$LIST"
  fi
}
for sk in spec next fix; do
  refused "$sk: no such issue" "$sk" 99 "#99 is not an issue among the first 200 items of project 1 of acme."
  refused "$sk: a pull request" "$sk" 70 "#70 is not an issue among the first 200 items of project 1 of acme."
done
refused "spec: an epic" spec 20 '#20 is an epic; /spec takes stories, not epics.'
refused "next: an epic" next 20 '#20 is an epic; /next takes stories, not epics.'
refused "fix: an epic" fix 20 '#20 is an epic, not a bug; /fix only takes Ready bugs.'
refused "spec: a bug" spec 13 '#13 is a bug; /fix takes it.'
refused "next: a bug" next 22 '#22 is a bug; /fix takes it.'
refused "fix: not a bug" fix 11 '#11 is not a bug (no label bug); /spec and /next take stories.'
refused "spec: Backlog" spec 51 '#51 is at Backlog, not Ready, Spec or Spec review; only the maintainer moves a story to Ready.'
refused "spec: Approved" spec 21 '#21 is at Approved, not Ready, Spec or Spec review; /next takes it.'
refused "spec: In progress" spec 41 '#41 is at In progress, not Ready, Spec or Spec review; /next takes it.'
refused "spec: Review" spec 42 '#42 is at Review, not Ready, Spec or Spec review; /next takes it.'
refused "spec: Done" spec 61 '#61 is at Done; nothing is left to do.'
refused "spec: another status" spec 90 '#90 is at Parked, not Ready, Spec or Spec review.'
refused "spec: no status" spec 91 '#91 is at no status, not Ready, Spec or Spec review.'
refused "next: Backlog" next 51 '#51 is at Backlog, not Approved, In progress or Review; only the maintainer moves a story to Ready.' state
refused "next: Ready" next 11 '#11 is at Ready, not Approved, In progress or Review; /spec takes it.' state
refused "next: Spec" next 31 '#31 is at Spec, not Approved, In progress or Review; /spec takes it.' state
refused "next: Spec review" next 32 '#32 is at Spec review, not Approved, In progress or Review; the maintainer approves its spec first.' state
refused "next: another status" next 90 '#90 is at Parked, not Approved, In progress or Review.' state
refused "fix: Approved" fix 22 '#22 is at Approved, not Ready; /fix only takes Ready bugs.'

named "spec: Ready" 0 spec 11 'Picking #11 "[Story] Eleven": Ready, High, named by number'
want_log "named spec: Ready" "$LIST" "deps 11" "$(gate_line 11)"
named "spec: Spec" 0 spec 31 'Picking #31 "[Story] Thirty-one": Spec, no priority, named by number'
want_log "named spec: Spec" "$LIST" "$(gate_line 31)"
named "spec: Spec review" 0 spec 32 'Picking #32 "[Story] Thirty-two": Spec review, no priority, named by number'
named "next: Approved" 0 next 21 'Picking #21 "[Story] Twenty-one": Approved, Critical, named by number'
want_log "named next: Approved" "$LIST" "$(state_line 21)" "deps 21" "$(gate_line 21)"
named "next: In progress" 0 next 41 'Picking #41 "[Story] Forty-one": In progress, no priority, named by number'
want_log "named next: In progress" "$LIST" "$(state_line 41)" "$(gate_line 41)"
named "next: Review" 0 next 42 'Picking #42 "[Story] Forty-two": Review, no priority, named by number'
named "fix: Ready" 0 fix 13 'Picking #13 "[Bug] Thirteen": Ready, Low, named by number'
want_log "named fix: Ready" "$LIST" "deps 13" "$(gate_line 13)"
named "next: Done" 8 next 61 'Picking #61 "[Story] Sixty-one": Done, no priority, named by number'
FAKE_STATE=CLOSED; export FAKE_STATE
named "next: closed" 8 next 21 'Picking #21 "[Story] Twenty-one": Approved, Critical, named by number'
want_log "named next: closed" "$LIST" "$(state_line 21)" "$(gate_line 21)"
knobs_off

echo "== nothing to pick: the reason is the last line"
board board-unranked.json
run --skill spec
want_code 5 "nothing, spec, approved"; want_out "nothing, spec, approved" 'Nothing is Ready. Approved: #83, #81, #82. Run /next to implement.'
want_log "nothing, spec, approved" "$LIST"
board board-empty.json
run --skill spec
want_code 5 "nothing, spec"; want_out "nothing, spec" 'Nothing is Ready.'
run --skill next
want_code 5 "nothing, next"; want_out "nothing, next" 'Nothing is Approved or Ready.'
want_log "nothing, next" "$LIST"
run --skill fix
want_code 5 "nothing, fix"; want_out "nothing, fix" 'No bug is Ready.'
run --skill fix --all
want_code 5 "nothing, fix all"; want_out "nothing, fix all" 'No bug is Ready.'
board board-readyonly.json
run --skill next
want_code 5 "nothing, next, ready"
want_out "nothing, next, ready" '#11 "[Story] Eleven" (High)
#12 "[Story] Twelve" (Medium)
#15 "[Story] Fifteen" (no priority)
Nothing is Approved. Run /spec N to write a spec.'
want_log "nothing, next, ready" "$LIST"
board board.json
run --skill next --except 21,23 --from "$fx/board.json"
want_code 5 "all left out"; want_out "all left out" 'Nothing new is Approved: 2 left out by --except.'
want_log "all left out"
run --skill fix --from "$fx/board-unranked.json"
want_code 5 "no bug from a file"; want_out "no bug from a file" 'No bug is Ready.'

echo "== the gate, right after the picking line (criterion 2: the paused epic)"
board board.json
PL11='Picking #11 "[Story] Eleven": Ready, High, highest priority of 2 Ready stories'
FAKE_EPIC="$fx/epic-paused.json"; export FAKE_EPIC
run --skill spec
want_code 4 "epic paused"
want_out "epic paused" "$PL11
Stopped: paused: epic #5 has the label paused. Nothing more was started."
want_quiet "epic paused"
knobs_off
set_cfg '"limits": { "paused": true }'
run --skill spec
want_code 1 "limits.paused"
[ "$(sed -n 1p "$c/out.txt")" = "$PL11" ] || fail "limits.paused: the first line is not the picking line: $out"
case "$(sed -n 2p "$c/out.txt")" in "Stopped: paused: limits.paused is true on "*". Nothing more was started.") ;; *) fail "limits.paused: the line is: $out" ;; esac
[ "$(awk 'END { print NR }' "$c/out.txt")" = 2 ] || fail "limits.paused: not two lines: $out"
set_cfg '"limits": { "issuesPerRun": 0 }'
run --skill spec
want_code 2 "cannot check"
want_out "cannot check" "$PL11
Stopped: the gate could not check the pause and the limits: limits.issuesPerRun must be a whole number from 1 to 100, got 0. Nothing more was started."
set_cfg '"limits": { "minutesPerIssue": 1 }'
now=$(date +%s)
echo $((now + 3600)) > "$c/clock"
NIGHTMILL_CLOCK_FILE="$c/clock" NIGHTMILL_RUN_STARTED=$now run --skill spec
want_code 3 "a limit"
[ "$(sed -n 1p "$c/out.txt")" = "$PL11" ] || fail "a limit: the first line is not the picking line: $out"
case "$(sed -n 2p "$c/out.txt")" in "gate: limit: #11 has been worked on for "*) ;; *) fail "a limit: the line is: $out" ;; esac
[ "$(awk 'END { print NR }' "$c/out.txt")" = 2 ] || fail "a limit: not two lines: $out"
set_cfg ""
knobs_off
run --skill spec --no-gate
want_code 0 "--no-gate"; want_out "--no-gate" "$PL11"
want_log "--no-gate" "$LIST" "deps 11 12"
run --skill next --issue 41 --no-gate
want_code 0 "--no-gate named"; want_log "--no-gate named" "$LIST" "$(state_line 41)"
echo "== the order: the picking line is written before the gate runs"
snap() { # snap <label> <expected snapshot> <args>...: the standard output goes to a file the fake gh copies at the gate's query
  local label=$1 want=$2
  shift 2
  rm -f "$c/snap.txt"
  : > "$GH_LOG"
  (cd "$main" && FAKE_PICK_OUT="$c/out.txt" FAKE_SNAPSHOT="$c/snap.txt" bash "$PICK" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  [ -f "$c/snap.txt" ] || fail "order: $label: the gate's query was never made (exit $code)"
  printf '%s\n' "$want" > "$c/want.txt"
  cmp -s "$c/want.txt" "$c/snap.txt" || fail "order: $label: at the gate's query the standard output held [$(cat "$c/snap.txt")], [$want] expected"
}
snap "spec" "$PL11" --skill spec
want_code 0 "order spec"
snap "next named" 'Picking #41 "[Story] Forty-one": In progress, no priority, named by number' --skill next --issue 41
FAKE_EPIC="$fx/epic-paused.json"; export FAKE_EPIC
snap "paused epic" "$PL11" --skill spec
[ "$code" = 4 ] || fail "order: paused epic: exit $code, 4 expected"
want_out "order: paused epic" "$PL11
Stopped: paused: epic #5 has the label paused. Nothing more was started."
knobs_off

echo "== --all: every Ready bug, by rank, then by number"
run --skill fix --all
want_code 0 "--all"
want_out "--all" '#14 "[Bug] Fourteen": Ready, High
#13 "[Bug] Thirteen": Ready, Low'
want_quiet "--all"
want_log "--all" "$LIST" "deps 13 14"

echo "== --all for next (iteration 144, #524): every Approved story, by rank, then by number, and never a tie"
board board-tie.json
run --skill next --all
want_code 0 "--all next"
want_out "--all next" '#24 "[Story] Twenty-four": Approved, High
#25 "[Story] Twenty-five": Approved, High
#27 "[Story] Twenty-seven": Approved, Low'
want_quiet "--all next"
want_log "--all next" "$LIST" "deps 24 25 27"
run --from "$fx/board-tie.json" --skill next --all --porcelain --no-gate
want_code 0 "--all next porcelain"
want_out "--all next porcelain" "story${TAB}24${TAB}Approved${TAB}High${TAB}[Story] Twenty-four
story${TAB}25${TAB}Approved${TAB}High${TAB}[Story] Twenty-five
story${TAB}27${TAB}Approved${TAB}Low${TAB}[Story] Twenty-seven"
run --from "$fx/board-tie.json" --skill next --all --except 24,25,27 --porcelain --no-gate
want_code 5 "--all next, all left out"; want_out "--all next, all left out" "none${TAB}3"
DEPS_FIX="$c/deps-all.tsv"; export DEPS_FIX
printf '24\tOPEN\t-\tApproved\tDepends on: #90\t-\n' > "$DEPS_FIX"
run --from "$fx/board-tie.json" --skill next --all --porcelain --no-gate
want_code 0 "--all next, one waits"
want_out "--all next, one waits" "held${TAB}24${TAB}Approved${TAB}High${TAB}#24 waits for #90 (Ready)
story${TAB}25${TAB}Approved${TAB}High${TAB}[Story] Twenty-five
story${TAB}27${TAB}Approved${TAB}Low${TAB}[Story] Twenty-seven"
knobs_off
board board-empty.json
run --skill next --all
want_code 5 "--all next, nothing"
run --from "$fx/board-empty.json" --skill next --all --porcelain --no-gate
want_code 5 "--all next, nothing porcelain"; want_out "--all next, nothing porcelain" "none${TAB}0"
board board.json

echo "== --all for spec (iteration 146, #526): every Ready story, by rank, then by number, and never a tie"
board board-spec.json
run --skill spec --all
want_code 0 "--all spec"
want_out "--all spec" '#12 "[Story] Twelve": Ready, High
#15 "[Story] Fifteen": Ready, High
#11 "[Story] Eleven": Ready, Low'
want_quiet "--all spec"
want_log "--all spec" "$LIST" "deps 11 12 15"
run --from "$fx/board-spec.json" --skill spec --all --porcelain --no-gate
want_code 0 "--all spec porcelain"
want_out "--all spec porcelain" "story${TAB}12${TAB}Ready${TAB}High${TAB}[Story] Twelve
story${TAB}15${TAB}Ready${TAB}High${TAB}[Story] Fifteen
story${TAB}11${TAB}Ready${TAB}Low${TAB}[Story] Eleven"
run --from "$fx/board-spec.json" --skill spec --all --except 11,12,15 --porcelain --no-gate
want_code 5 "--all spec, all left out"; want_out "--all spec, all left out" "none${TAB}3"
DEPS_FIX="$c/deps-spec.tsv"; export DEPS_FIX
printf '12\tOPEN\t-\tReady\tDepends on: #90\t-\n' > "$DEPS_FIX"
run --from "$fx/board-spec.json" --skill spec --all --porcelain --no-gate
want_code 0 "--all spec, one waits"
want_out "--all spec, one waits" "held${TAB}12${TAB}Ready${TAB}High${TAB}#12 waits for #90 (Ready)
story${TAB}15${TAB}Ready${TAB}High${TAB}[Story] Fifteen
story${TAB}11${TAB}Ready${TAB}Low${TAB}[Story] Eleven"
knobs_off
run --from "$fx/board-empty.json" --skill spec --all --porcelain --no-gate
want_code 5 "--all spec, nothing porcelain"; want_out "--all spec, nothing porcelain" "none${TAB}0"
board board.json

echo "== the driver's form: --from, --except, --porcelain, no gh call but the dependencies"
P="$fx/board.json"
run --from "$P" --except 21 --porcelain --no-gate --skill next
want_code 0 "porcelain pick"
want_out "porcelain pick" "pick${TAB}23${TAB}Approved${TAB}no priority${TAB}[Story] Twenty-three"
want_log "porcelain pick" "deps 23"
run --from "$P" --except 21 --porcelain --skill next --no-gate
want_code 0 "porcelain pick, flags in another order"
want_out "porcelain pick, flags in another order" "pick${TAB}23${TAB}Approved${TAB}no priority${TAB}[Story] Twenty-three"
run --from "$P" --except 21,23 --porcelain --no-gate --skill next
want_code 5 "porcelain none"; want_out "porcelain none" "none${TAB}2"
want_log "porcelain none"
run --from "$fx/board-empty.json" --porcelain --no-gate --skill next
want_code 5 "porcelain none, empty board"; want_out "porcelain none, empty board" "none${TAB}0"
want_log "porcelain none, empty board"
run --from "$fx/board-tie.json" --porcelain --no-gate --skill next
want_code 6 "porcelain tie"
want_out "porcelain tie" "tie${TAB}25${TAB}Approved${TAB}High${TAB}[Story] Twenty-five
tie${TAB}24${TAB}Approved${TAB}High${TAB}[Story] Twenty-four"
want_log "porcelain tie" "deps 24 25 27"
run --from "$P" --skill fix --all --porcelain --no-gate
want_code 0 "porcelain bugs"
want_out "porcelain bugs" "bug${TAB}14${TAB}Ready${TAB}High${TAB}[Bug] Fourteen
bug${TAB}13${TAB}Ready${TAB}Low${TAB}[Bug] Thirteen"
want_log "porcelain bugs" "deps 13 14"
run --from "$P" --skill fix --all --except 14 --porcelain --no-gate
want_code 0 "porcelain bugs, one left out"
want_out "porcelain bugs, one left out" "bug${TAB}13${TAB}Ready${TAB}Low${TAB}[Bug] Thirteen"
want_log "porcelain bugs, one left out" "deps 13"
echo "== the driver's form: the listing is a file that is not JSON"
printf 'this is not json\n' > "$c/notjson.json"
run --from "$c/notjson.json" --porcelain --no-gate --skill next
want_code 2 "--from not json"
case "$out" in "Stopped: the board could not be read: "*" is not valid JSON. Nothing was changed.") ;; *) fail "--from not json: the line is: $out" ;; esac
want_log "--from not json"

echo "== a listing of 200 items"
awk 'BEGIN {
  printf "{\"items\":[\n"
  for (i = 1; i <= 200; i++) {
    if (i > 1) printf ",\n"
    if (i == 7) printf "{\"id\":\"PVTI_7\",\"content\":{\"number\":7,\"title\":\"[Story] Seven\",\"type\":\"Issue\"},\"labels\":[\"story\"],\"status\":\"Ready\",\"priority\":\"High\",\"title\":\"[Story] Seven\"}"
    else printf "{\"id\":\"PVTI_%d\",\"content\":{\"number\":%d,\"title\":\"T%d\",\"type\":\"Issue\"},\"labels\":[\"story\"],\"status\":\"Backlog\",\"title\":\"T%d\"}", i, i, i, i
  }
  printf "\n],\"totalCount\":200}\n"
}' > "$c/board200.json"
FAKE_BOARD="$c/board200.json"; export FAKE_BOARD
run --skill spec
want_code 0 "200 items"
want_out "200 items" 'Picking #7 "[Story] Seven": Ready, High, only Ready story'
[ "$err" = 'pick: the board listing returned 200 items, its limit; items past it may be missing.' ] || fail "200 items: standard error is [$err]"
board board.json

echo "== the board or the configuration cannot be read"
FAKE_FAIL=item-list; export FAKE_FAIL
run --skill spec
want_code 2 "item-list fails"
want_out "item-list fails" 'Stopped: the board could not be read: gh project item-list failed: fake gh: boom. Nothing was changed.'
knobs_off
FAKE_FAIL=state; export FAKE_FAIL
run --skill next --issue 21
want_code 2 "state fails"
want_out "state fails" 'Stopped: the state of #21 could not be read: fake gh: boom. Nothing was changed.'
no_gate "state fails"
knobs_off
set_cfg "" no-project
run --skill spec
want_code 2 "no project number"
case "$out" in "Stopped: github.owner and github.projectNumber are needed in "*". Nothing was changed.") ;; *) fail "no project number: the line is: $out" ;; esac
want_log "no project number"
set_cfg ""

echo "== control characters are removed from every value printed (criterion 4)"
board board-control.json
run --skill spec
want_code 6 "control, tie"
first=$(sed -n 1p "$c/out.txt")
[ "$first" = 'Tie: 8 issues at Ready and High.' ] || fail "control: the first line is [$first]"
[ "$(awk 'END { print NR }' "$c/out.txt")" = 9 ] || fail "control: not nine lines (a title carried a line end): $out"
ctl() { # ctl <issue> <title as printed>: that issue's picking line holds the title without control characters
  local l
  l=$(grep -F "Picking #$1 " "$c/out.txt" | head -n 1)
  case "$l" in "Picking #$1 \"$2\": Ready, High, "*) ;; *) fail "control: #$1: the line is [$l], the title [$2] expected" ;; esac
}
ctl 101 'A[31mred[0m'
ctl 102 'tabhere'
ctl 103 'newline'
ctl 104 'crhere'
ctl 105 'bellx'
ctl 106 'delx'
ctl 107 'c1x'
ctl 108 'back\slash'
if grep -q 'Picking #109' "$c/out.txt"; then fail "control: #109 (a status that is not Ready) was picked"; fi
LC_ALL=C awk '/[\001-\037\177]/ { bad = 1 } END { exit bad }' "$c/out.txt" || fail "control: a byte below 0x20 or 0x7F is on standard output"
if LC_ALL=C grep -q "$(printf '\302[\200-\237]')" "$c/out.txt"; then fail "control: a C1 control character is on standard output"; fi
run --from "$fx/board-control.json" --skill spec --porcelain --no-gate
want_code 6 "control, porcelain"
[ "$(awk -F '\t' 'NF != 5' "$c/out.txt" | wc -l | tr -d ' ')" = 0 ] || fail "control: a porcelain record has not five fields: $out"
[ "$(awk 'END { print NR }' "$c/out.txt")" = 8 ] || fail "control: not eight porcelain records: $out"
LC_ALL=C awk '/[\001-\010\012-\037\177]/ { bad = 1 } END { exit bad }' "$c/out.txt" || fail "control: a control byte is in the porcelain output"
[ "$(awk -F '\t' '$2 == 108 { print $5 }' "$c/out.txt")" = 'back\slash' ] || fail "control: the porcelain title of #108 is not back\\slash"
[ "$(awk -F '\t' '$2 == 101 { print $5 }' "$c/out.txt")" = 'A[31mred[0m' ] || fail "control: the porcelain title of #101 is not A[31mred[0m"
run --skill spec --issue 109
want_code 5 "control, status"
want_out "control, status" '#109 is at Board, not Ready, Spec or Spec review.'
board board.json

# ============================== dependencies (iteration 141, #521) ==============================
# deps_new: an empty dependency fixture; an issue not listed in it is open, at Ready and depends on nothing
deps_new() { DEPS_FIX="$c/deps.tsv"; export DEPS_FIX; : > "$DEPS_FIX"; }
# dep <n> [state] [stateReason] [cards] [body as inside a JSON string] [blockedBy] (tests/fixtures/deps/gh-deps.sh)
dep() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "${2:-OPEN}" "${3:--}" "${4:-Ready}" "${5:--}" "${6:--}" >> "$DEPS_FIX"; }
# needs <n> <card> <body> [blockedBy]: an open issue
needs() { dep "$1" OPEN - "$2" "$3" "${4:--}"; }
# held <label> <skill> <issue> <text>: the named issue is refused with that text and nothing is changed
held() {
  run --skill "$2" --issue "$3"
  want_code 5 "$1"; want_out "$1" "Not started: $4."; want_quiet "$1"
  no_gate "$1"; no_edit "$1"
}
# taken <label> <skill> <issue> <picking line>
taken() {
  run --skill "$2" --issue "$3"
  want_code 0 "$1"; want_out "$1" "$4"; want_quiet "$1"
}
want_err() { [ "$err" = "$2" ] || fail "$1: standard error is [$err], [$2] expected"; }
# read_once <label>: no number stands twice in the dependency calls, and no call asks more than 50
read_once() {
  awk '$1 == "deps" { if (NF > 51) big = 1; for (i = 2; i <= NF; i++) if (seen[$i]++) twice = 1 } END { exit (big || twice) }' "$GH_LOG" ||
    fail "$1: an issue was read twice, or more than 50 in one call: $(cat "$GH_LOG")"
}
P11='Picking #11 "[Story] Eleven": Ready, High, named by number'
P12='Picking #12 "[Story] Twelve": Ready, Medium, only Ready story'

echo "== dependency form: only a line 'Depends on: #<n>[, #<n>]' outside a fence is read"
board board.json
deps_new
needs 11 Ready 'Depends on: #101\r\nDepends on: #102, #103\nDepends on: #104  \n\nThis depends on #201.\nDepends on #202.\nDepends on: #203.\n- Depends on: #204\n> Depends on: #205\n  Depends on: #206\ndepends on: #207\nDepends On: #208\nDepends on:#209\nDepends on: #210,#211\nDepends on: #212 and #213\nDepends on: 214\nDepends on: #0\nDepends on: #0215\nDepends on: #1234567890\n```\nDepends on: #216\n```\n~~~\nDepends on: #217\n~~~\n```sh\nDepends on: #218\n```\nDepends on: #105'
held "dependency form" spec 11 '#11 waits for #101 (Ready), #102 (Ready), #103 (Ready), #104 (Ready), #105 (Ready)'
want_log "dependency form" "$LIST" "deps 11" "deps 101 102 103 104 105"
deps_new
needs 11 Ready 'Depends on #101.\n- Depends on: #102\n```\nDepends on: #103\n```\nDepends on: #0'
taken "dependency form: nothing that counts" spec 11 "$P11"
want_log "dependency form: nothing that counts" "$LIST" "deps 11" "$(gate_line 11)"

echo "== dependency relation: blockedBy, joined with the body, of this repository only"
deps_new
needs 11 Ready '-' '12'
held "dependency relation" spec 11 '#11 waits for #12 (Ready)'
deps_new
needs 11 Ready 'Depends on: #14, #12' '12,13@other/thing'
held "dependency relation: joined" spec 11 '#11 waits for #12 (Ready), #14 (Ready)'
deps_new
needs 11 Ready '-' '13@other/thing'
taken "dependency relation: another repository" spec 11 "$P11"
want_log "dependency relation: another repository" "$LIST" "deps 11" "$(gate_line 11)"

echo "== dependency done: the card at Done, or closed as completed with no card on the board"
deps_new
needs 11 Ready 'Depends on: #201, #202, #203, #204, #205, #206, #207, #208, #209, #210, #211'
dep 201 OPEN - Done
dep 202 CLOSED COMPLETED arch:Review
dep 203 CLOSED COMPLETED -
dep 204 OPEN - -
dep 205 CLOSED NOT_PLANNED -
dep 206 CLOSED COMPLETED Review
dep 207 OPEN - @
dep 208 OPEN - arch:Review
dep 209 OPEN - arch:Done
dep 210 OPEN - other:Done
dep 211 OPEN - "$(printf 'Re\177vi\302\205ew')"
held "dependency done" spec 11 '#11 waits for #204 (not on the board), #205 (not on the board), #206 (Review), #207 (no status), #208 (not on the board), #210 (not on the board), #211 (Review)'
deps_new
needs 11 Ready 'Depends on: #201, #202, #203, #209'
dep 201 CLOSED COMPLETED Done
dep 202 CLOSED COMPLETED arch:Review
dep 203 CLOSED COMPLETED -
dep 209 CLOSED NOT_PLANNED arch:Done
taken "dependency done: all done" spec 11 "$P11"
want_log "dependency done: all done" "$LIST" "deps 11" "deps 201 202 203 209" "$(gate_line 11)"

echo "== dependency done: a renamed Done status and status field are used"
set_cfg '"board": { "statusField": "Stage", "statuses": { "done": "Shipped" } }'
printf '{"items":[{"id":"PVTI_11","content":{"number":11,"title":"[Story] Eleven","type":"Issue"},"labels":["story"],"stage":"Ready","priority":"High","title":"[Story] Eleven"}],"totalCount":1}\n' > "$c/board-stage.json"
FAKE_BOARD="$c/board-stage.json"
deps_new
needs 11 Ready 'Depends on: #201, #202'
dep 201 OPEN - Shipped
dep 202 OPEN - Done
DEPS_STATUS_FIELD=Stage; export DEPS_STATUS_FIELD
held "dependency done: renamed" spec 11 '#11 waits for #202 (Done)'
set_cfg ""

echo "== held: the best candidate waits, so the next one is picked (/spec, /next, /fix)"
board board.json
deps_new
needs 11 Ready 'Depends on: #90'
dep 90 OPEN - "In progress"
run --skill spec
want_code 0 "held spec"; want_out "held spec" "$P12"
want_err "held spec" 'Not started: #11 waits for #90 (In progress).'
want_log "held spec" "$LIST" "deps 11 12" "deps 90" "$(gate_line 12)"
deps_new
needs 21 Approved 'Depends on: #90'
run --skill next
want_code 0 "held next"; want_out "held next" 'Picking #23 "[Story] Twenty-three": Approved, no priority, only Approved story'
want_err "held next" 'Not started: #21 waits for #90 (Ready).'
deps_new
needs 14 Ready 'Depends on: #90'
run --skill fix
want_code 0 "held fix"; want_out "held fix" 'Picking #13 "[Bug] Thirteen": Ready, Low, only Ready bug'
want_err "held fix" 'Not started: #14 waits for #90 (Ready).'
run --skill fix --all
want_code 0 "held --all"; want_out "held --all" '#13 "[Bug] Thirteen": Ready, Low'
want_err "held --all" 'Not started: #14 waits for #90 (Ready).'
run --from "$fx/board.json" --skill fix --all --porcelain --no-gate
want_code 0 "held --all porcelain"
want_out "held --all porcelain" "held${TAB}14${TAB}Ready${TAB}High${TAB}#14 waits for #90 (Ready)
bug${TAB}13${TAB}Ready${TAB}Low${TAB}[Bug] Thirteen"
want_quiet "held --all porcelain"

echo "== held: a waiting issue is no part of a tie, and K counts only what can start"
board board-tie.json
deps_new
needs 25 Approved 'Depends on: #90'
run --skill next
want_code 0 "held tie"; want_out "held tie" 'Picking #24 "[Story] Twenty-four": Approved, High, highest priority of 2 Approved stories'
want_err "held tie" 'Not started: #25 waits for #90 (Ready).'

echo "== held: all waiting"
board board.json
deps_new
needs 11 Ready 'Depends on: #90'
needs 12 Ready 'Depends on: #91, #90'
run --skill spec
want_code 5 "all held spec"; want_out "all held spec" 'No Ready story can start: 2 waiting for other issues.'
want_err "all held spec" 'Not started: #11 waits for #90 (Ready).
Not started: #12 waits for #90 (Ready), #91 (Ready).'
no_gate "all held spec"
run --skill spec --except 11
want_code 5 "all held, except"; want_out "all held, except" 'No Ready story can start: 1 waiting for other issues, 1 left out by --except.'
want_err "all held, except" 'Not started: #12 waits for #90 (Ready), #91 (Ready).'
deps_new
needs 21 Approved 'Depends on: #90'
needs 23 Approved 'Depends on: #90'
run --skill next
want_code 5 "all held next"; want_out "all held next" 'No Approved story can start: 2 waiting for other issues.'
run --from "$fx/board.json" --skill next --porcelain --no-gate
want_code 5 "all held porcelain"
want_out "all held porcelain" "held${TAB}21${TAB}Approved${TAB}Critical${TAB}#21 waits for #90 (Ready)
held${TAB}23${TAB}Approved${TAB}no priority${TAB}#23 waits for #90 (Ready)
none${TAB}0"
want_quiet "all held porcelain"
run --from "$fx/board.json" --skill next --except 21 --porcelain --no-gate
want_code 5 "all held porcelain, except"
want_out "all held porcelain, except" "held${TAB}23${TAB}Approved${TAB}no priority${TAB}#23 waits for #90 (Ready)
none${TAB}1"
deps_new
needs 13 Ready 'Depends on: #90'
needs 14 Ready 'Depends on: #90'
run --skill fix --all
want_code 5 "all held bugs"; want_out "all held bugs" 'No Ready bug can start: 2 waiting for other issues.'

echo "== held, named: the same text on standard output, and nothing is changed (/spec, /next, /fix)"
board board.json
deps_new
needs 11 Ready 'Depends on: #90'
needs 21 Approved 'Depends on: #90'
needs 13 Ready 'Depends on: #90'
held "named held spec" spec 11 '#11 waits for #90 (Ready)'
held "named held next" next 21 '#21 waits for #90 (Ready)'
held "named held fix" fix 13 '#13 waits for #90 (Ready)'
echo "== held, named: an issue already started is still taken, and today's refusals come first"
deps_new
needs 31 Spec 'Depends on: #90'
needs 32 'Spec review' 'Depends on: #90'
needs 41 'In progress' 'Depends on: #90'
needs 42 Review 'Depends on: #90'
needs 51 Backlog 'Depends on: #90'
taken "started: Spec" spec 31 'Picking #31 "[Story] Thirty-one": Spec, no priority, named by number'
want_log "started: Spec" "$LIST" "$(gate_line 31)"
taken "started: Spec review" spec 32 'Picking #32 "[Story] Thirty-two": Spec review, no priority, named by number'
taken "started: In progress" next 41 'Picking #41 "[Story] Forty-one": In progress, no priority, named by number'
want_log "started: In progress" "$LIST" "$(state_line 41)" "$(gate_line 41)"
taken "started: Review" next 42 'Picking #42 "[Story] Forty-two": Review, no priority, named by number'
run --skill spec --issue 51
want_code 5 "refusal first"; want_out "refusal first" '#51 is at Backlog, not Ready, Spec or Spec review; only the maintainer moves a story to Ready.'
want_log "refusal first" "$LIST"

echo "== no such issue: a missing number and a pull request's number hold the issue"
deps_new
needs 11 Ready 'Depends on: #99, #70'
dep 99 MISSING - -
dep 70 MISSING - -
held "no such issue" spec 11 '#11 waits for #70 (no such issue), #99 (no such issue)'
run --skill spec
want_code 0 "no such issue, pick"; want_out "no such issue, pick" "$P12"
want_err "no such issue, pick" 'Not started: #11 waits for #70 (no such issue), #99 (no such issue).'
deps_new
dep 11 MISSING - -
taken "the given issue itself is not found" spec 11 "$P11"
want_log "the given issue itself is not found" "$LIST" "deps 11" "$(gate_line 11)"

echo "== circle"
deps_new
needs 11 Ready 'Depends on: #11'
held "circle: itself" spec 11 '#11 waits for #11 (Ready); circle of dependencies: #11 > #11'
deps_new
needs 11 Ready 'Depends on: #12'
needs 12 Ready - 11
run --skill spec
want_code 5 "circle of two"; want_out "circle of two" 'No Ready story can start: 2 waiting for other issues.'
want_err "circle of two" 'Not started: #11 waits for #12 (Ready); circle of dependencies: #11 > #12 > #11.
Not started: #12 waits for #11 (Ready); circle of dependencies: #12 > #11 > #12.'
read_once "circle of two"
deps_new
needs 11 Ready 'Depends on: #12'
needs 12 Ready - 31
needs 31 Spec 'Depends on: #11'
held "circle of three" spec 11 '#11 waits for #12 (Ready); circle of dependencies: #11 > #12 > #31 > #11'
read_once "circle of three"
deps_new
needs 11 Ready 'Depends on: #14, #12'
needs 12 Ready 'Depends on: #11'
needs 14 Ready 'Depends on: #11'
held "circle: the lowest number first" spec 11 '#11 waits for #12 (Ready), #14 (Ready); circle of dependencies: #11 > #12 > #11'
deps_new
needs 11 Ready 'Depends on: #31'
needs 31 Spec 'Depends on: #32'
needs 32 'Spec review' 'Depends on: #31'
held "leads into a circle" spec 11 '#11 waits for #31 (Spec)'
read_once "leads into a circle"
deps_new
needs 11 Ready 'Depends on: #31'
dep 31 OPEN - Done 'Depends on: #11'
taken "circle with a done member" spec 11 "$P11"
want_log "circle with a done member" "$LIST" "deps 11" "deps 31" "$(gate_line 11)"

echo "== dependencies: up to 50 issues in one call"
awk 'BEGIN { printf "{\"items\":["; for (i = 1001; i <= 1060; i++) printf "%s{\"id\":\"PVTI_%d\",\"content\":{\"number\":%d,\"title\":\"B%d\",\"type\":\"Issue\"},\"labels\":[\"bug\"],\"status\":\"Ready\",\"title\":\"B%d\"}", (i > 1001 ? "," : ""), i, i, i, i; print "],\"totalCount\":60}" }' > "$c/board60.json"
deps_new
run --from "$c/board60.json" --skill fix --all --porcelain --no-gate
want_code 0 "60 bugs"
[ "$(awk '$1 == "deps" { c++; n += NF - 1 } END { print c + 0, n + 0 }' "$GH_LOG")" = "2 60" ] || fail "60 bugs: not two calls for 60 issues: $(cat "$GH_LOG")"
read_once "60 bugs"

echo "== dependencies not read: exit 2, no gate, no edit"
board board.json
unread() { # unread <label> <reason> <args>...
  local label=$1 want="Stopped: the dependencies could not be read: $2. Nothing was changed."
  shift 2
  run "$@"
  want_code 2 "not read: $label"; want_out "not read: $label" "$want"
  no_gate "not read: $label"; no_edit "not read: $label"
}
deps_new
DEPS_MODE=fail; export DEPS_MODE
unread "gh fails" 'fake gh: boom' --skill spec
unread "gh fails, named" 'fake gh: boom' --skill spec --issue 11
unread "gh fails, --from" 'fake gh: boom' --skill next --from "$fx/board.json" --porcelain --no-gate
DEPS_MODE=internal
unread "another error" 'gh: Something went wrong' --skill spec
DEPS_MODE=norepo
unread "no repository" 'gh: Could not resolve to a Repository' --skill spec
DEPS_MODE=slow
GH_EXTRA=', "ghTimeoutSeconds": 1' set_cfg ""
unread "timeout" 'no answer from gh api graphql within 1 s (github.ghTimeoutSeconds)' --skill spec
set_cfg ""
unset DEPS_MODE
# 500 issues are walked, 501 are not
many() { awk -v n="$1" 'BEGIN { printf "Depends on: #1001"; for (i = 2; i <= n; i++) printf ", #%d", 1000 + i }'; }
deps_new
needs 11 Ready "$(many 499)"
run --skill spec --issue 11
want_code 5 "a walk of 500"
case "$out" in "Not started: #11 waits for #1001 (Ready), "*"#1499 (Ready).") ;; *) fail "a walk of 500: the line is: $out" ;; esac
read_once "a walk of 500"
deps_new
needs 11 Ready "$(many 500)"
unread "a walk of 501" 'more than 500 issues' --skill spec --issue 11
board board.json

echo "== the claim (criterion 3)"
claim_state "" Ready
run --claim --issue 11 --expected Ready
want_code 0 "claim now"; want_out "claim now" 'Claimed #11 for agent: assigned now, at Ready.'; want_quiet "claim now"
fake_gh_expect "claim now" "$fx/expected-claim-now.txt" || exit 1
claim_state agent Ready
run --claim --issue 11 --expected Ready
want_code 0 "claim already"; want_out "claim already" 'Claimed #11 for agent: assigned already, at Ready.'
no_edit "claim already"
VIEW='issue view 11 --json assignees --jq "[.assignees[].login] | join(\",\")"'
want_log "claim already" 'api user --jq .login' "$VIEW" "$VIEW" 'project item-list 1 --owner acme --limit 200 --format json --jq ".items[] | select(.content.number == 11) | .[\"status\"]"'
claim_state bob Ready
run --claim --issue 11 --expected Ready
want_code 5 "claim: someone else"
want_out "claim: someone else" '#11 is assigned to bob, not to agent; the maintainer removes that assignee first. Nothing was changed.'
want_log "claim: someone else" 'api user --jq .login' "$VIEW"
claim_state bob,carol Ready
run --claim --issue 11 --expected Ready
want_code 5 "claim: two others"
want_out "claim: two others" '#11 is assigned to bob,carol, not to agent; the maintainer removes that assignee first. Nothing was changed.'
claim_state "" Ready
FAKE_FAIL="api user"; export FAKE_FAIL
run --claim --issue 11 --expected Ready
want_code 7 "claim: api user fails"
want_out "claim: api user fails" 'Stopped: #11 could not be claimed: gh api user failed: fake gh: boom. Nothing was changed.'
claim_state "" Ready
FAKE_FAIL="issue view"; export FAKE_FAIL
run --claim --issue 11 --expected Ready
want_code 7 "claim: view fails"
want_out "claim: view fails" 'Stopped: #11 could not be claimed: the assignees could not be read: fake gh: boom. Nothing was changed.'
claim_state "" Ready
FAKE_FAIL=add-assignee; export FAKE_FAIL
run --claim --issue 11 --expected Ready
want_code 7 "claim: add fails"
want_out "claim: add fails" 'Stopped: #11 could not be assigned to agent: fake gh: boom. Nothing was changed; the status of #11 is Ready.'
claim_state "" Ready
FAKE_FAIL=item-list; export FAKE_FAIL
run --claim --issue 11 --expected Ready
want_code 7 "claim: read-back fails"
case "$out" in
  "Stopped: #11 could not be read back after the assignment: "*"fake gh: boom"*". The assignment to agent stays; the status of #11 is Ready.") ;;
  *) fail "claim: read-back fails: the line is: $out" ;;
esac
[ "$(awk 'END { print NR }' "$c/out.txt")" = 1 ] || fail "claim: read-back fails: not one line: $out"
no_remove() { if grep -q 'remove-assignee' "$GH_LOG"; then fail "$1: the assignment was taken back: $(cat "$GH_LOG")"; fi; }
no_remove "claim: read-back fails"
claim_state "" Ready
FAKE_RACE=bob; export FAKE_RACE
run --claim --issue 11 --expected Ready
want_code 7 "claim: race"
want_out "claim: race" 'Stopped: #11 was claimed meanwhile: assignees agent,bob, status Ready; expected agent alone at Ready. The assignment to agent was taken back; nothing else was changed.'
want_log "claim: race" 'api user --jq .login' "$VIEW" 'issue edit 11 --add-assignee @me' "$VIEW" 'project item-list 1 --owner acme --limit 200 --format json --jq ".items[] | select(.content.number == 11) | .[\"status\"]"' 'issue edit 11 --remove-assignee @me'
claim_state "" Ready
FAKE_RACE=bob FAKE_FAIL=remove-assignee; export FAKE_RACE FAKE_FAIL
run --claim --issue 11 --expected Ready
want_code 7 "claim: race, take-back fails"
want_out "claim: race, take-back fails" 'The assignment of #11 to agent could not be taken back: fake gh: boom.
Stopped: #11 was claimed meanwhile: assignees agent,bob, status Ready; expected agent alone at Ready. The assignment to agent stays; nothing else was changed.'
claim_state "" Ready
FAKE_STATUS_AFTER=Spec; export FAKE_STATUS_AFTER
run --claim --issue 11 --expected Ready
want_code 7 "claim: the status moved"
want_out "claim: the status moved" 'Stopped: #11 was claimed meanwhile: assignees agent, status Spec; expected agent alone at Ready. The assignment to agent stays; nothing else was changed.'
no_remove "claim: the status moved"
claim_state agent Ready
FAKE_RACE_READ=bob; export FAKE_RACE_READ
run --claim --issue 11 --expected Ready
want_code 7 "claim: race without an edit"
want_out "claim: race without an edit" 'Stopped: #11 was claimed meanwhile: assignees agent,bob, status Ready; expected agent alone at Ready. The assignment to agent stays; nothing else was changed.'
no_edit "claim: race without an edit"
claim_state "" "In progress"
run --claim --issue 11 --expected "In progress"
want_code 0 "claim at In progress"; want_out "claim at In progress" 'Claimed #11 for agent: assigned now, at In progress.'

echo "== the claim reads the status by the configured field name"
set_cfg '"board": { "statusField": "Board \"S\"\\x" }'
claim_state "" Ready
run --claim --issue 11 --expected Ready
want_code 0 "claim: a field with a quote and a backslash"
arg='.items[] | select(.content.number == 11) | .["board \"s\"\\x"]'
want_log "claim: a field with a quote and a backslash" 'api user --jq .login' "$VIEW" 'issue edit 11 --add-assignee @me' "$VIEW" "project item-list 1 --owner acme --limit 200 --format json --jq \"$(printf '%s' "$arg" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')\""
set_cfg '"board": { "statusField": "Board Status" }'
claim_state "" Ready
run --claim --issue 11 --expected Ready
want_code 0 "claim: a field with a space"
want_log "claim: a field with a space" 'api user --jq .login' "$VIEW" 'issue edit 11 --add-assignee @me' "$VIEW" 'project item-list 1 --owner acme --limit 200 --format json --jq ".items[] | select(.content.number == 11) | .[\"board status\"]"'
set_cfg ""

echo "== the claim never lists the board for a pick and a pick never edits"
board board.json
run --skill spec
no_edit "pick"
if grep -q 'api user' "$GH_LOG"; then fail "pick: a claim call was made: $(cat "$GH_LOG")"; fi

echo "== iteration 148 (#528): the claim and the grant (docs/specs/iteration-148-one-more-run-grant.md, decisions 6 and 9)"
set_cfg ""
board board.json
RL="$c/wt/.slots/ledger.tsv"
T0=1794297600 # 2026-11-10T08:00:00Z
ST=2026-11-10T06:40:00Z; GT=2026-11-10T06:45:00Z; NOW=2026-11-10T08:00:00Z; STEP=2026-11-10T07:59:00Z
lrec() { mkdir -p "$(dirname "$RL")"; printf '%s\t%s\t%s\t%s\t%s\t\t%s\t\t\t\t%s\n' "$@" >> "$RL"; }
stopped_issue() { lrec stop "$ST" "" 1 cost "the limit was reached" "$1"; }
granted() { stopped_issue "$1"; lrec grant "$GT" Alex "$ST" cost "" "$1"; }
# claim <n> [labels]: a claim of #n at Ready with these labels on the issue; $new: the lines appended to the record
claim() {
  local n=0
  claim_state "" Ready
  : > "$FAKE_DIR/labels"; [ -z "${2:-}" ] || printf '%s\n' "$2" | tr ',' '\n' > "$FAKE_DIR/labels"
  echo "$T0" > "$c/clock"; NIGHTMILL_CLOCK_FILE="$c/clock"; export NIGHTMILL_CLOCK_FILE
  [ -z "${FAIL_WORD:-}" ] || { FAKE_FAIL=$FAIL_WORD; export FAKE_FAIL; }
  [ -z "${RS:-}" ] || { NIGHTMILL_RUN_STARTED=$RS; export NIGHTMILL_RUN_STARTED; }
  [ ! -f "$RL" ] || n=$(wc -c < "$RL" | tr -d ' ')
  run --claim --issue "$1" --expected Ready
  new=""; [ ! -f "$RL" ] || new=$(tail -c +$((n + 1)) "$RL")
  knobs_off
}
FAIL_WORD=""; RS=""
CLAIMED='Claimed #11 for agent: assigned now, at Ready.'
GRANTLINE="Grant: #11 runs on one more run, granted by Alex at $GT, after: the limit was reached."
removed() { grep -cE '^issue edit 11 (.* )?--remove-label blocked' "$GH_LOG" || true; }
USE=$(printf 'grant-use\t%s\t\t%s\t\t\t\t\t\t\t11' "$NOW" "$GT")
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

echo "== claim on a grant: the grant is used up, the line says so and the label blocked is removed"
rm -rf "$c/wt"; granted 11
claim 11 story,blocked
want_code 0 "claim on a grant"
want_out "claim on a grant" "$CLAIMED
$GRANTLINE"
want_quiet "claim on a grant"
[ "$new" = "$USE" ] || fail "claim on a grant: the record got [$new], [$USE] expected"
[ "$(removed)" = 1 ] || fail "claim on a grant: the label blocked was not removed once: $(cat "$GH_LOG")"
# iteration 157 (#735): the use goes through scripts/event.sh: the event of the version 2, its issue and its run
ev_check "claim on a grant event" "$c/wt/.slots/events.tsv" "$RL"
[ "$(awk -F'\t' '{ print $2 "|" $4 "|" $5 }' "$c/wt/.slots/events.tsv" | tail -n 1)" = "grant-use|interactive|11" ] || fail "claim on a grant event: the last event is $(tail -n 1 "$c/wt/.slots/events.tsv")"

echo "== claim after a granted run: the grant was used by that one run"
claim 11 story,blocked
want_code 0 "claim after a granted run"; want_out "claim after a granted run" "$CLAIMED"
want=$(printf 'grant-end\t%s\t\t%s\t\t\t\t\t\t\t11' "$NOW" "$GT")
[ "$new" = "$want" ] || fail "claim after a granted run: the record got [$new], [$want] expected"
[ "$(removed)" = 0 ] || fail "claim after a granted run: the label was removed"
claim 11 story,blocked
want_out "a third claim" "$CLAIMED"
[ -z "$new" ] || fail "a third claim: the record got [$new]"

echo "== claim on a grant: under the driver the line has the start of the step; no label, a failed removal"
rm -rf "$c/wt"; granted 11
RS=$((T0 - 60)); claim 11 story; RS=""
want_code 0 "grant, driver"
want=$(printf 'grant-use\t%s\t%s\t%s\t\t\t\t\t\t\t11' "$NOW" "$STEP" "$GT")
[ "$new" = "$want" ] || fail "grant, driver: the record got [$new], [$want] expected"
[ "$(removed)" = 0 ] || fail "grant, no label: a label was removed: $(cat "$GH_LOG")"
rm -rf "$c/wt"; granted 11
FAIL_WORD=--remove-label; claim 11 blocked; FAIL_WORD=""
want_code 0 "grant, removal fails"
want_out "grant, removal fails" "$CLAIMED
$GRANTLINE
The label blocked could not be removed: fake gh: boom."
[ "$new" = "$USE" ] || fail "grant, removal fails: the record got [$new]"

echo "== claim on a grant: a grant of another issue is left alone"
rm -rf "$c/wt"; granted 12
claim 11 blocked
want_code 0 "another issue's grant"; want_out "another issue's grant" "$CLAIMED"
[ -z "$new" ] || fail "another issue's grant: the record got [$new]"
[ "$(removed)" = 0 ] || fail "another issue's grant: the label was removed"
claim 12 blocked
grep -qxF "Grant: #12 runs on one more run, granted by Alex at $GT, after: the limit was reached." "$c/out.txt" || fail "another issue's grant: #12 does not run on its own grant: $out"

echo "== claim on a grant: a use that cannot be written stops the claim"
rm -rf "$c/wt"; granted 11; chmod 444 "$RL"
if [ ! -w "$RL" ]; then
  claim 11 blocked
  want_code 7 "grant, unwritable"
  [ "$(tail -n 1 "$c/out.txt")" = 'Stopped: the grant of #11 could not be recorded as used. The assignment stays.' ] || fail "grant, unwritable: the output is: $out"
  if grep -q '^Grant: ' "$c/out.txt"; then fail "grant, unwritable: the grant line was printed"; fi
  [ "$(removed)" = 0 ] || fail "grant, unwritable: the label was removed"
fi
chmod 644 "$RL"

claim_on_stopped() { # claim_on_stopped <what>: the record $RL, with and without worktrees
  rm -rf "$(dirname "$(dirname "$RL")")"; stopped_issue 11
  claim 11 blocked
  want_code 0 "$1"; want_out "$1" "$CLAIMED"; want_quiet "$1"
  want=$(printf 'stop-end\t%s\t\t%s\t\t\t\t\t\t\t11' "$NOW" "$ST")
  [ "$new" = "$want" ] || fail "$1: the record got [$new], [$want] expected"
  [ "$(removed)" = 0 ] || fail "$1: the label blocked was removed without a grant"
  claim 11 blocked
  [ -z "$new" ] || fail "$1, second claim: the record got [$new]"
}
echo "== claim on a stopped issue without a grant: one stop-end line, the label stays"
claim_on_stopped "stopped issue, with slots"
rm -rf "$c/wt"; stopped_issue 12
claim 11
[ -z "$new" ] || fail "an issue without a stop line: the record got [$new]"
rm -rf "$c/wt"
claim 11
[ ! -e "$c/wt/.slots" ] || fail "a claim without a stop created the folder .slots"
stopped_issue 11; chmod 444 "$RL"
if [ ! -w "$RL" ]; then
  claim 11
  want_code 0 "stop-end, unwritable"; want_out "stop-end, unwritable" "$CLAIMED"
  [ -n "$err" ] || fail "stop-end, unwritable: no note on standard error"
fi
chmod 644 "$RL"
printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" }\n}\n' > "$main/.claude/nightmill.json"
git -C "$main" commit -q -am "no worktrees"
git -C "$main" push -q origin main 2> /dev/null
git -C "$main" fetch -q origin
RL="$c/main-wt/.slots/ledger.tsv"
claim_on_stopped "stopped issue, without slots"
RL="$c/wt/.slots/ledger.tsv"
set_cfg ""

echo "== a granted fix that died: the refusal records the stop, after worktrees.stalledAfterMinutes"
printf '{"items":[{"id":"PVTI_14","content":{"number":14,"title":"[Bug] Fourteen","type":"Issue"},"labels":["bug"],"status":"Review","title":"[Bug] Fourteen"}],"totalCount":1}\n' > "$c/board-bugreview.json"
# died <minutes since the grant-use>: the refusal of #14 at Review with its grant in use
died() {
  local n=0
  FAKE_BOARD="$c/board-bugreview.json"; export FAKE_BOARD; knobs_off
  echo $((T0 + $1 * 60)) > "$c/clock"
  n=$(wc -c < "$RL" | tr -d ' ')
  NIGHTMILL_CLOCK_FILE="$c/clock" run --skill fix --issue 14
  new=$(tail -c +$((n + 1)) "$RL")
  want_code 5 "a granted fix, $1 minutes"
  [ "$(sed -n 1p "$c/out.txt")" = '#14 is at Review, not Ready; /fix only takes Ready bugs.' ] || fail "a granted fix, $1 minutes: the output is: $out"
}
used_14() { rm -rf "$c/wt"; granted 14; lrec grant-use "$NOW" "" "$GT" "" "" 14; }
used_14; died 30
[ "$(sed -n 2p "$c/out.txt")" = 'The granted run of #14 ended without a report; the page can grant one more.' ] || fail "a granted fix that died: the output is: $out"
[ "$(printf '%s\n' "$new" | awk -F'\t' '{ print NR "|" NF "|" $1 "|" $5 "|" $7 "|" $11 }')" = '1|11|stop|cost|the granted run ended without a report|14' ] ||
  fail "a granted fix that died: the record got [$new]"
died 90
[ -z "$new" ] || fail "a granted fix that died, asked again: the record got [$new]"
[ "$(awk 'END { print NR }' "$c/out.txt")" = 1 ] || fail "a granted fix that died, asked again: the output is: $out"
used_14; died 1
[ -z "$new" ] || fail "a granted fix, one minute old: the record got [$new]"
[ "$(awk 'END { print NR }' "$c/out.txt")" = 1 ] || fail "a granted fix, one minute old: the output is: $out"
used_14; lrec stop-end 2026-11-10T08:44:00Z "" "$ST" "" "" 14; died 45
[ -z "$new" ] || fail "a granted fix with a young later line: the record got [$new]"
board board.json

echo "== a granted bug named by number is taken at In progress or Review (decision 9)"
for st in "In progress" Review; do
  printf '{"items":[{"id":"PVTI_14","content":{"number":14,"title":"[Bug] Fourteen","type":"Issue"},"labels":["bug"],"status":"%s","title":"[Bug] Fourteen"}],"totalCount":1}\n' "$st" > "$c/board-bugat.json"
  FAKE_BOARD="$c/board-bugat.json"; export FAKE_BOARD; knobs_off
  refused_line="#14 is at $st, not Ready; /fix only takes Ready bugs."
  rm -rf "$c/wt"
  run --skill fix --issue 14
  want_code 5 "a bug at $st without a grant"; want_out "a bug at $st without a grant" "$refused_line"
  rm -rf "$c/wt"; granted 12
  run --skill fix --issue 14
  want_code 5 "a bug at $st, the grant of another issue"
  rm -rf "$c/wt"; granted 14
  run --skill fix --issue 14
  want_code 0 "a bug at $st with a grant"
  want_out "a bug at $st with a grant" "Picking #14 \"[Bug] Fourteen\": $st, no priority, named by number"
  if grep -q '^grant-use' "$RL"; then fail "a bug at $st with a grant: the pick used the grant up"; fi
  # a new stop makes the unused grant lapse
  lrec stop "$NOW" "" 1 cost "stopped again" 14
  run --skill fix --issue 14
  want_code 5 "a bug at $st with a lapsed grant"
done
board board.json

echo "== claim on a rounds grant: the line after Grant: says that the run has a round (iteration 150, #712, decision 3)"
set_cfg ""
RL="$c/wt/.slots/ledger.tsv"
# rounds_granted <n> <word>: #n was stopped with this word and has an open grant
rounds_granted() { lrec stop "$ST" "" 1 "$2" "the rounds are used up" "$1"; lrec grant "$GT" Alex "$ST" "$2" "" "$1"; }
RGRANT="Grant: #11 runs on one more run, granted by Alex at $GT, after: the rounds are used up."
for pair in "fix-rounds=fix round" "check-rounds=check fix round"; do
  rm -rf "$c/wt"; rounds_granted 11 "${pair%=*}"
  claim 11 blocked
  want_code 0 "claim on a ${pair%=*} grant"
  want_out "claim on a ${pair%=*} grant" "$CLAIMED
$RGRANT
Round: #11 has one more ${pair#*=} in this run."
  [ "$new" = "$USE" ] || fail "claim on a ${pair%=*} grant: the record got [$new]"
done
rm -rf "$c/wt"; rounds_granted 11 fix-rounds
FAIL_WORD=--remove-label; claim 11 blocked; FAIL_WORD=""
want_out "rounds grant, removal fails" "$CLAIMED
$RGRANT
Round: #11 has one more fix round in this run.
The label blocked could not be removed: fake gh: boom."
claim 11
want_out "claim after the granted round" "$CLAIMED"
rm -rf "$c/wt"; rounds_granted 11 undone-round
claim 11
want_out "claim on an undone-round grant" "$CLAIMED
$RGRANT"

echo "SMOKE PICK OK"
