#!/usr/bin/env bash
# tests/smoke-pick.sh - scripts/pick.sh against a throwaway project and a fake gh (iteration 114, #541;
# docs/specs/iteration-114-one-command-pick.md, decisions 1 to 8 and "Tests"). The script picks the issue a skill works
# on (the rules of picking.md: status, label, priority order, ties, a named issue's refusals), runs the gate's point 2
# right after the picking line, prints every value from the board without control characters, and claims the issue
# (assign, read back, take the assignment back when another run claimed it). Needs bash, git, awk and gh's fake; no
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
# first copies that file to <copy>).
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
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
  local gh='"github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 }'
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
knobs_off() { unset FAKE_STATE FAKE_STATUS_AFTER FAKE_RACE FAKE_RACE_READ FAKE_FAIL FAKE_EPIC FAKE_SNAPSHOT FAKE_PICK_OUT NIGHTMILL_RUN_STARTED NIGHTMILL_CLOCK_FILE; }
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
no_gate() { if grep -q 'api graphql' "$GH_LOG"; then fail "$1: the gate was run: $(cat "$GH_LOG")"; fi; }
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
usage_case "--all with spec" --skill spec --all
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
want_log "next" "$LIST" "$(gate_line 21)"
run --skill fix
want_code 0 "fix"; want_out "fix" 'Picking #14 "[Bug] Fourteen": Ready, High, highest priority of 2 Ready bugs'; want_quiet "fix"
want_log "fix" "$LIST" "$(gate_line 14)"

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
want_log "unranked tie"

echo "== a tie: the issues in the order of the listing, and no gate"
board board-tie.json
run --skill next
want_code 6 "tie"
want_out "tie" 'Tie: 2 issues at Approved and High.
Picking #25 "[Story] Twenty-five": Approved, High, highest priority of 3 Approved stories
Picking #24 "[Story] Twenty-four": Approved, High, highest priority of 3 Approved stories'
want_quiet "tie"
want_log "tie" "$LIST"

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
want_log "named spec: Ready" "$LIST" "$(gate_line 11)"
named "spec: Spec" 0 spec 31 'Picking #31 "[Story] Thirty-one": Spec, no priority, named by number'
want_log "named spec: Spec" "$LIST" "$(gate_line 31)"
named "spec: Spec review" 0 spec 32 'Picking #32 "[Story] Thirty-two": Spec review, no priority, named by number'
named "next: Approved" 0 next 21 'Picking #21 "[Story] Twenty-one": Approved, Critical, named by number'
want_log "named next: Approved" "$LIST" "$(state_line 21)" "$(gate_line 21)"
named "next: In progress" 0 next 41 'Picking #41 "[Story] Forty-one": In progress, no priority, named by number'
want_log "named next: In progress" "$LIST" "$(state_line 41)" "$(gate_line 41)"
named "next: Review" 0 next 42 'Picking #42 "[Story] Forty-two": Review, no priority, named by number'
named "fix: Ready" 0 fix 13 'Picking #13 "[Bug] Thirteen": Ready, Low, named by number'
want_log "named fix: Ready" "$LIST" "$(gate_line 13)"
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
want_log "--no-gate" "$LIST"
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
want_log "--all" "$LIST"

echo "== the driver's form: --from, --except, --porcelain, no gh call"
P="$fx/board.json"
run --from "$P" --except 21 --porcelain --no-gate --skill next
want_code 0 "porcelain pick"
want_out "porcelain pick" "pick${TAB}23${TAB}Approved${TAB}no priority${TAB}[Story] Twenty-three"
want_log "porcelain pick"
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
want_log "porcelain tie"
run --from "$P" --skill fix --all --porcelain --no-gate
want_code 0 "porcelain bugs"
want_out "porcelain bugs" "bug${TAB}14${TAB}Ready${TAB}High${TAB}[Bug] Fourteen
bug${TAB}13${TAB}Ready${TAB}Low${TAB}[Bug] Thirteen"
want_log "porcelain bugs"
run --from "$P" --skill fix --all --except 14 --porcelain --no-gate
want_code 0 "porcelain bugs, one left out"
want_out "porcelain bugs, one left out" "bug${TAB}13${TAB}Ready${TAB}Low${TAB}[Bug] Thirteen"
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

echo "SMOKE PICK OK"
