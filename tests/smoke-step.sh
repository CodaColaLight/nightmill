#!/usr/bin/env bash
# tests/smoke-step.sh - scripts/step.sh against a throwaway project and a fake gh (iteration 113, #540;
# docs/specs/iteration-113-one-command-per-step.md, decision 10 and "Tests"). The script does the bookkeeping of a step in
# one call: the gate, the slot's report, the board status change and its read-back, in that order; it stops at the first
# that fails, prints one line when all went well, and refuses Ready and Approved before any call. Needs bash, git and awk,
# no network. Every gh call is logged through tests/fake-gh.sh and compared with tests/fixtures/step/expected-*.txt.
# bash 3.2 and Git Bash: no associative arrays, no printf %q, no ${x,,}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
STEP="$here/scripts/step.sh"
SLOT="$here/scripts/slot.sh"
fx="$here/tests/fixtures/step"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-step.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd)
unset NIGHTMILL_RUN_STARTED NIGHTMILL_ISSUES_LEFT NIGHTMILL_CLOCK_FILE WORKER_SLOTS CLAUDE_PLUGIN_ROOT
export FAKE_GH_LIB="$here/tests/fake-gh.sh"
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$STEP" ] || fail "scripts/step.sh does not exist"

mkdir -p "$tmp/bin" "$tmp/state"
# the fake gh: the item's status lives in $FAKE_STATE/status. Knobs (environment): FAKE_FIELDS (the field-list answer),
# FAKE_MOVE=<name> (after an item-edit the status becomes <name>; FAKE_MOVE_ALWAYS=1 at every edit, else at the first
# only), FAKE_LIST_NTH=<k> with FAKE_LIST_STATUS=<name> (the k-th item-list answers with that status, which stays),
# FAKE_FAIL=<subcommand> (that project subcommand fails with "fake gh: boom"), FAKE_EPIC (the parent query's answer),
# FAKE_NOITEM=1 (the item is not on the board).
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
S=$FAKE_STATE
bad() { echo "unexpected gh call: $*" >&2; exit 1; }
sub="${1:-} ${2:-}"
case "$sub" in
  "project "*)
    if [ "${FAKE_FAIL:-}" = "$2" ]; then echo "fake gh: boom" >&2; exit 1; fi
    ;;
esac
case "$sub" in
  "api graphql")
    q=""
    for a in "$@"; do case "$a" in query=*) q=${a#query=} ;; esac; done
    case "$q" in
      *"pullRequest("*) cat "$FAKE_PR" ;;
      *"parent {"*) if [ -n "${FAKE_EPIC:-}" ]; then cat "$FAKE_EPIC"; else echo '{"data":{"repository":{"issue":{"parent":null}}}}'; fi ;;
      *) bad "$@" ;;
    esac
    ;;
  "project item-list")
    n=$(cat "$S/lists" 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > "$S/lists"
    if [ -n "${FAKE_LIST_NTH:-}" ] && [ "$n" = "$FAKE_LIST_NTH" ]; then printf '%s\n' "$FAKE_LIST_STATUS" > "$S/status"; fi
    if [ -n "${FAKE_NOITEM:-}" ]; then cat "$FAKE_FIX/items-other.json"; exit 0; fi
    st=$(cat "$S/status")
    if [ -z "$st" ]; then grep -v '@STATUS@' "$FAKE_FIX/items.json"; else sed "s/@STATUS@/$st/" "$FAKE_FIX/items.json"; fi
    ;;
  "project field-list") cat "${FAKE_FIELDS:-$FAKE_FIX/fields.json}" ;;
  "project view") echo '{"id": "PVT_step", "number": 1}' ;;
  "project item-edit")
    opt=""; p=""
    for a in "$@"; do [ "$p" != --single-select-option-id ] || opt=$a; p=$a; done
    name=$(grep -F "\"$opt\"" "$FAKE_FIX/fields.json" | sed 's/.*"name": "\([^"]*\)".*/\1/')
    [ -n "$name" ] || { echo "unknown option $opt" >&2; exit 1; }
    printf '%s\n' "$name" > "$S/status"
    if [ -n "${FAKE_MOVE:-}" ]; then
      if [ -n "${FAKE_MOVE_ALWAYS:-}" ] || [ ! -f "$S/moved" ]; then : > "$S/moved"; printf '%s\n' "$FAKE_MOVE" > "$S/status"; fi
    fi
    ;;
  *) bad "$@" ;;
esac
GH
chmod +x "$tmp/bin/gh"
export FAKE_STATE="$tmp/state" FAKE_FIX="$fx"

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
(cd "$main" && bash "$SLOT" --take feat/1-step --skip-warmup) > "$c/take.out" 2>&1 || { cat "$c/take.out" >&2; fail "slot.sh --take did not work"; }
L="$c/wt/.slots/ledger.tsv"

# board <status>: the item's status on the fake board (empty: none); the knobs off
board() {
  printf '%s\n' "$1" > "$tmp/state/status"
  rm -f "$tmp/state/moved" "$tmp/state/lists"
  unset FAKE_MOVE FAKE_MOVE_ALWAYS FAKE_LIST_NTH FAKE_LIST_STATUS FAKE_FAIL FAKE_EPIC FAKE_NOITEM FAKE_FIELDS
}
# run <args>: step.sh from the main checkout; $out (exact standard output), $err, $code; the gh log starts empty
run() {
  : > "$GH_LOG"
  # the gate keeps its epic answer for a while (iteration 130, #446); every run here starts without a kept answer
  rm -rf "$c/wt/.slots/cache"
  (cd "$main" && bash "$STEP" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt")
}
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected (out: $out; err: $err)"; }
want_out() { # want_out <case> <line>: the whole standard output is exactly this one line
  printf '%s\n' "$2" > "$c/want.txt"
  cmp -s "$c/want.txt" "$c/out.txt" || fail "$1: the standard output is [$out], [$2] expected"
}
want_quiet() { [ -z "$err" ] || fail "$1: standard error is not empty: $err"; }
log_empty() { [ ! -s "$GH_LOG" ] || fail "$1: gh was called: $(cat "$GH_LOG")"; }
no_project_call() { if grep -q '^project ' "$GH_LOG"; then fail "$1: a project call was made: $(grep '^project ' "$GH_LOG")"; fi; }
no_edit() { if grep -q 'item-edit' "$GH_LOG"; then fail "$1: an item-edit was made"; fi; }
step_lines() { awk -F'\t' '$1 == "step"' "$L" 2> /dev/null | wc -l | tr -d ' '; }
slot_line() { (cd "$main" && bash "$SLOT" --status --porcelain) | awk -F'\t' '$1 == 1'; }
slot_step() { slot_line | awk -F'\t' '{ print $9 }'; }
want_step() { [ "$(slot_step)" = "$1" ] || fail "$2: the slot's step is '$(slot_step)', '$1' expected"; }

echo "== -h and --help"
for a in -h --help; do
  run "$a"
  want_code 0 "$a"; want_quiet "$a"; log_empty "$a"
  case "$out" in "usage: step.sh"*) ;; *) fail "$a: not the usage line: $out" ;; esac
  [ "$(awk 'END { print NR }' "$c/out.txt")" = 1 ] || fail "$a: more than one line"
done
usage_line=$out
run --issue 7 --status Spec --help
want_code 0 "help last"; log_empty "help last"
[ "$out" = "$usage_line" ] || fail "help in the last position prints other text: $out"
run --help --issue 0
want_code 0 "help first"
[ "$out" = "$usage_line" ] || fail "help in the first position prints other text: $out"

echo "== usage errors"
board Approved
steps0=$(step_lines)
usage_case() { # usage_case <label> <args>...
  local label=$1
  shift
  run "$@"
  want_code 2 "usage: $label"
  [ ! -s "$c/out.txt" ] || fail "usage: $label: standard output is not empty: $out"
  [ "$err" = "$usage_line" ] || fail "usage: $label: standard error is [$err], the usage line expected"
  log_empty "usage: $label"
  [ "$(step_lines)" = "$steps0" ] || fail "usage: $label: a step line was written"
}
usage_case "no --issue" --status Spec
usage_case "--issue 0" --issue 0
usage_case "--issue text" --issue x
usage_case "--step without --slot" --issue 7 --skill next --role implementer --step implement
usage_case "--skill without --step" --issue 7 --slot 1 --skill next
usage_case "--step without --skill and --role" --issue 7 --slot 1 --step implement
usage_case "--keep without --status" --issue 7 --keep Review
usage_case "--keep with --again-after" --issue 7 --status Spec --keep Review --again-after 5
usage_case "--again-after without --status" --issue 7 --again-after 5
usage_case "--again-after 0" --issue 7 --status Spec --again-after 0
usage_case "--again-after 121" --issue 7 --status Spec --again-after 121
usage_case "--again-after text" --issue 7 --status Spec --again-after soon
usage_case "a flag twice" --issue 7 --issue 8
usage_case "--status twice" --issue 7 --status Spec --status Review
usage_case "an unknown flag" --issue 7 --bogus
usage_case "a word" --issue 7 Spec
usage_case "a flag without its value" --issue 7 --status
usage_case "a step name with a space" --issue 7 --slot 1 --skill next --role implementer --step "a b"
usage_case "a step name with a slash" --issue 7 --slot 1 --skill next --role implementer --step a/b

echo "== refusals: Ready and Approved are never set, and nothing is called"
refuse_case() { # refuse_case <label> <name as given, trimmed> <ready name> <args>...
  local label=$1 name=$2 rdy=$3 before after
  shift 3
  before=$(slot_line)
  run "$@"
  want_code 6 "refused: $label"
  want_out "refused: $label" "Stopped: refused: step.sh never sets $name; only the maintainer sets $rdy and Approved. Nothing was run."
  want_quiet "refused: $label"; log_empty "refused: $label"
  after=$(slot_line)
  [ "$before" = "$after" ] || fail "refused: $label: the slot's marker changed"
  [ "$(step_lines)" = "$steps0" ] || fail "refused: $label: a step line was written"
}
refuse_case "Ready" Ready Ready --issue 7 --status Ready
refuse_case "Approved" Approved Ready --issue 7 --status Approved
refuse_case "ready in lower case" ready Ready --issue 7 --status ready
refuse_case "Approved with spaces" Approved Ready --issue 7 --status " Approved "
refuse_case "--keep Ready" Ready Ready --issue 7 --status Spec --keep Ready
refuse_case "with a slot and a step" Ready Ready --issue 7 --slot 1 --skill next --role implementer --step implement --status Ready
echo "== iteration 129: with approval.byRule on, step.sh still refuses Approved and Ready before any call"
set_cfg '"approval": { "byRule": { "enabled": true, "priorities": ["Low"], "areas": ["docs"] } }'
board Approved
refuse_case "Approved, rule on" Approved Ready --issue 7 --status Approved
refuse_case "Ready, rule on" Ready Ready --issue 7 --status Ready
set_cfg ""

echo "== iteration 142: with approval.required false, step.sh still refuses Approved and Ready before any call"
set_cfg '"approval": { "required": false }'
board "Spec review"
refuse_case "Approved, approval off" Approved Ready --issue 7 --status Approved
refuse_case "Ready, approval off" Ready Ready --issue 7 --status Ready
set_cfg ""

set_cfg '"board": { "statuses": { "ready": "Groomed" } }'
refuse_case "a configured Ready name" Groomed Groomed --issue 7 --status Groomed
refuse_case "Ready still, with a configured name" Ready Groomed --issue 7 --status Ready
set_cfg ""

echo "== statuses the script does not set"
for v in Done Nope; do
  run --issue 7 --status "$v"
  want_code 2 "not set: $v"
  want_out "not set: $v" "Stopped: step.sh does not set $v: it sets Backlog, Spec, Spec review, In progress and Review. Nothing was run."
  want_quiet "not set: $v"; log_empty "not set: $v"
done

echo "== the gate stops it before the report and every project call"
gate_case() { # gate_case <label> <exit> <args>...
  local label=$1 want=$2 before
  shift 2
  board Approved
  before=$(slot_step)
  run --issue 7 --slot 1 --skill next --role implementer --step implement --status "In progress" "$@"
  want_code "$want" "gate: $label"
  want_quiet "gate: $label"
  [ "$(awk 'END { print NR }' "$c/out.txt")" = 1 ] || fail "gate: $label: not one line: $out"
  [ "$(slot_step)" = "$before" ] || fail "gate: $label: a report was made"
  no_project_call "gate: $label"
}
set_cfg '"limits": { "paused": true }'
gate_case paused 1
case "$out" in "Stopped: paused: limits.paused is true on "*". Nothing more was started.") ;; *) fail "gate paused: the line is: $out" ;; esac
set_cfg ""
board Approved
FAKE_EPIC="$fx/epic-paused.json"; export FAKE_EPIC
before=$(slot_step)
run --issue 7 --slot 1 --skill next --role implementer --step implement --status "In progress"
want_code 4 "gate: epic paused"
want_out "gate: epic paused" "Stopped: paused: epic #5 has the label paused. Nothing more was started."
want_quiet "gate: epic paused"; no_project_call "gate: epic paused"
[ "$(slot_step)" = "$before" ] || fail "gate: epic paused: a report was made"
unset FAKE_EPIC
set_cfg '"limits": { "issuesPerRun": 0 }'
gate_case "cannot check" 2
want_out "gate: cannot check" "Stopped: the gate could not check the pause and the limits: limits.issuesPerRun must be a whole number from 1 to 100, got 0. Nothing more was started."
set_cfg '"limits": { "minutesPerIssue": 1 }'
now=$(date +%s)
echo $((now + 3600)) > "$c/clock"
NIGHTMILL_CLOCK_FILE="$c/clock" NIGHTMILL_RUN_STARTED=$now gate_case "a limit" 3
case "$out" in "gate: limit: #7 has been worked on for "*) ;; *) fail "gate limit: the line is: $out" ;; esac
set_cfg ""

echo "== all well: the gate, the report, the status and its read-back, one line"
board Approved
ledger0=$(step_lines)
run --issue 7 --slot 1 --skill next --role implementer --step implement --status "In progress"
want_code 0 "all well"
want_out "all well" "step: #7: gate go; reported implement to slot 1; In progress set and read back"
want_quiet "all well"
want_step implement "all well"
[ "$(awk -F'\t' '$1 == "step" && $5 == "implement"' "$L" | wc -l | tr -d ' ')" = 1 ] || fail "all well: not one ledger step line for implement"
[ "$(step_lines)" = $((ledger0 + 1)) ] || fail "all well: the ledger did not get exactly one step line"
[ "$(cat "$tmp/state/status")" = "In progress" ] || fail "all well: the board holds '$(cat "$tmp/state/status")'"
fake_gh_expect "all well" "$fx/expected-all-well.txt" || exit 1

echo "== already there: read, not set again"
board Spec
run --issue 7 --status Spec
want_code 0 "already"; want_out "already" "step: #7: gate go; Spec already, read back"; want_quiet "already"
fake_gh_expect "already" "$fx/expected-already.txt" || exit 1
board Review
run --issue 7 --status "In progress" --keep Review
want_code 0 "keep"; want_out "keep" "step: #7: gate go; Review already, read back"; want_quiet "keep"
no_edit "keep"
fake_gh_expect "keep" "$fx/expected-already.txt" || exit 1
board Approved
run --issue 7 --status "In progress" --keep Review
want_code 0 "keep, not there"; want_out "keep, not there" "step: #7: gate go; In progress set and read back"
[ "$(cat "$tmp/state/status")" = "In progress" ] || fail "keep, not there: the board holds '$(cat "$tmp/state/status")'"

echo "== moved by the board: set once more"
board Approved
FAKE_MOVE=Review; export FAKE_MOVE
run --issue 7 --status "In progress"
want_code 0 "moved once"
want_out "moved once" "step: #7: gate go; In progress set twice and read back (the board had moved it to Review)"
want_quiet "moved once"
fake_gh_expect "moved once" "$fx/expected-moved-once.txt" || exit 1
board Approved
FAKE_MOVE=Review FAKE_MOVE_ALWAYS=1; export FAKE_MOVE FAKE_MOVE_ALWAYS
run --issue 7 --status "In progress"
want_code 5 "moved every time"
want_out "moved every time" "Stopped: the status of #7 could not be set to In progress: it reads Review after it was set again."
[ "$(grep -c 'item-edit' "$GH_LOG")" = 2 ] || fail "moved every time: not exactly two item-edits: $(cat "$GH_LOG")"
want_quiet "moved every time"

echo "== --again-after: read once more after the wait"
board "Spec review"
run --issue 7 --status Review --again-after 1
want_code 0 "again after"; want_out "again after" "step: #7: gate go; Review set and read back and again after 1 s"; want_quiet "again after"
fake_gh_expect "again after" "$fx/expected-again-after.txt" || exit 1
board "Spec review"
FAKE_LIST_NTH=3 FAKE_LIST_STATUS="In progress"; export FAKE_LIST_NTH FAKE_LIST_STATUS
run --issue 7 --status Review --again-after 1
want_code 0 "again after, moved"
want_out "again after, moved" "step: #7: gate go; Review set and read back, set again after 1 s (the board had moved it to In progress)"
want_quiet "again after, moved"
fake_gh_expect "again after, moved" "$fx/expected-again-moved.txt" || exit 1

echo "== failures of the status change"
board Approved
FAKE_FAIL=item-edit; export FAKE_FAIL
run --issue 7 --status Spec
want_code 5 "item-edit fails"
want_out "item-edit fails" "Stopped: the status of #7 could not be set to Spec: gh project item-edit failed: fake gh: boom."
want_quiet "item-edit fails"
[ "$(grep -c 'item-edit' "$GH_LOG")" = 1 ] || fail "item-edit fails: the edit was repeated"
[ "$(tail -n 1 "$GH_LOG" | cut -c1-17)" = "project item-edit" ] || fail "item-edit fails: a call came after it"
board Approved
FAKE_FAIL=item-list; export FAKE_FAIL
run --issue 7 --status Spec
want_code 5 "item-list fails"
want_out "item-list fails" "Stopped: the status of #7 could not be set to Spec: gh project item-list failed: fake gh: boom."
[ "$(grep -c '^project ' "$GH_LOG")" = 1 ] || fail "item-list fails: more than one project call"
board Approved
FAKE_NOITEM=1; export FAKE_NOITEM
run --issue 7 --status Spec
want_code 5 "item left out"
want_out "item left out" "Stopped: the status of #7 could not be set to Spec: #7 is not among the first 200 items of project 1 of acme."
no_edit "item left out"
board Approved
FAKE_FIELDS="$fx/fields-no-spec.json"; export FAKE_FIELDS
run --issue 7 --status Spec
want_code 5 "no such option"
want_out "no such option" "Stopped: the status of #7 could not be set to Spec: the field Status has no option Spec."
no_edit "no such option"
board Approved
set_cfg "" no-project
run --issue 7 --status Spec
want_code 5 "no project number"
case "$out" in "Stopped: the status of #7 could not be set to Spec: github.owner and github.projectNumber are needed in "*".") ;; *) fail "no project number: the line is: $out" ;; esac
no_edit "no project number"
set_cfg ""

echo "== a failed report does not stop the status"
board Approved
run --issue 7 --slot 2 --skill next --role implementer --step implement --status Spec
want_code 0 "failed report"
want_out "failed report" "step: #7: gate go; the report implement to slot 2 failed: slot 2 is not in use; Spec set and read back"
want_quiet "failed report"
[ "$(cat "$tmp/state/status")" = Spec ] || fail "failed report: the board holds '$(cat "$tmp/state/status")'"

echo "== without slots"
board Approved
run --issue 7
want_code 0 "gate only"; want_out "gate only" "step: #7: gate go"; want_quiet "gate only"
fake_gh_expect "gate only" "$fx/expected-gate-only.txt" || exit 1
run --issue 7 --status Spec
want_code 0 "status only"; want_out "status only" "step: #7: gate go; Spec set and read back"; want_quiet "status only"
[ "$(cat "$tmp/state/status")" = Spec ] || fail "status only: the board holds '$(cat "$tmp/state/status")'"

echo "== the guard does not see a status edit inside the script, so the script refuses it"
jstr() { local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; printf '%s' "$s"; }
cmd='bash "'"$here"'/scripts/step.sh" --issue 7 --status Ready'
ev='{"tool_name":"Bash","tool_input":{"command":"'$(jstr "$cmd")'"},"cwd":"'$(jstr "$main")'"}'
CLAUDE_PROJECT_DIR=$main bash "$here/scripts/guard.sh" <<< "$ev" > "$c/g.out" 2> "$c/g.err"
gc=$?
[ "$gc" = 0 ] || fail "the guard refused the step call (exit $gc): $(cat "$c/g.err")"
board Approved
run --issue 7 --status Ready
want_code 6 "refused behind the guard"
log_empty "refused behind the guard"
[ "$(cat "$tmp/state/status")" = Approved ] || fail "refused behind the guard: the board changed to '$(cat "$tmp/state/status")'"

echo "== the criterion, the round and the issue reach the record, and never fail the step (iteration 143)"
nu() { printf 'report: %s is not usable; recorded without it' "$1"; }
tw() { printf 'report: %s is given twice; the first one counts' "$1"; }
case "$usage_line" in *"--step <step> [--criterion <list>] [--round <r>]"*) ;; *) fail "the usage line does not name --criterion and --round after --step: $usage_line" ;; esac
new_fields() { awk -F'\t' '$1 == "step" { l = $8 "|" $9 "|" $10 "|" $11 } END { print l }' "$L"; }
rs=(--issue 7 --slot 1 --skill next --role implementer --step tests)
ok="step: #7: gate go; reported tests to slot 1"
# ev <label> <fields 8|9|10|11> <the line> <the further arguments>...
ev() {
  local label=$1 want=$2 line=$3 n0; shift 3
  board Approved
  n0=$(step_lines)
  run "${rs[@]}" "$@"
  want_code 0 "$label"; want_out "$label" "$line"; want_quiet "$label"
  [ "$(step_lines)" = $((n0 + 1)) ] || fail "$label: not one step line more"
  [ "$(new_fields)" = "$want" ] || fail "$label: fields 8 to 11 are [$(new_fields)], expected [$want]"
}
ev "the flags and the issue" "2,3|1||7" "$ok" --criterion 2,3 --round 1
ev "no flag: the issue alone" "|||7" "$ok"
ev "a check fix round" "|check-2||7" "$ok" --round check-2
ev "a bad value" "|||7" "$ok; $(nu --criterion)" --criterion x
ev "a value with a space is one word" "|||7" "$ok; $(nu --criterion)" --criterion "1 2"
ev "--criterion without its value" "|1||7" "$ok; $(nu --criterion)" --criterion --round 1
ev "--round as the last word" "|||7" "$ok; $(nu --round)" --round
ev "--criterion twice" "1|||7" "$ok; $(tw --criterion)" --criterion 1 --criterion 2
ev "two notes in order" "|||7" "$ok; $(nu --criterion); $(nu --round)" --round x --criterion x
board Approved
run "${rs[@]}" --round x --status Spec
want_code 0 "a note after the status part"
want_out "a note after the status part" "$ok; Spec set and read back; $(nu --round)"
board Approved
FAKE_FAIL=item-edit; export FAKE_FAIL
run "${rs[@]}" --round x --status Spec
want_code 5 "a bad flag and a failed status keep the exit code"
want_out "a bad flag and a failed status" "Stopped: the status of #7 could not be set to Spec: gh project item-edit failed: fake gh: boom."
board Approved
run --issue 7 --slot 2 --skill next --role implementer --step tests --round x
want_code 0 "failed report with a bad flag"
want_out "failed report with a bad flag" "step: #7: gate go; the report tests to slot 2 failed: slot 2 is not in use"
board Approved
n0=$(step_lines)
run --issue 7 --criterion x --round
want_code 0 "without --step the flags are ignored"; want_out "without --step the flags are ignored" "step: #7: gate go"; want_quiet "without --step"
[ "$(step_lines)" = "$n0" ] || fail "without --step: a step line was written"

echo "== iteration 155 (#275): Spec review is set only once the spec pull request landed (approval.sh --landed)"
export FAKE_PR="$c/pr.tsv"
# pr <state> <merged at> <base> <rollup>: what the fake gh answers to the pull request query
pr() {
  printf 'ok\nstate\t%s\nmerged\t%s\nbase\t%s\nauthor\tagent\neditor\t\nauto\t\nrollup\t%s\nbody\tSummary.\n' "$1" "$2" "$3" "$4" > "$FAKE_PR"
}
board Spec
run --issue 7 --status "Spec review"
want_code 2 "Spec review without --pr"
[ ! -s "$c/out.txt" ] || fail "Spec review without --pr: standard output is not empty: $out"
[ "$err" = "$usage_line" ] || fail "Spec review without --pr: standard error is [$err], the usage line expected"
log_empty "Spec review without --pr"
[ "$(cat "$tmp/state/status")" = Spec ] || fail "Spec review without --pr: the board changed"
case "$usage_line" in *"--pr <pr>"*) ;; *) fail "the usage line does not name --pr: $usage_line" ;; esac
for bad in "--status Spec --pr 7" "--status Review --pr 7" "--pr 7"; do
  # shellcheck disable=SC2086
  run --issue 7 $bad
  want_code 2 "--pr with another status [$bad]"
  log_empty "--pr with another status [$bad]"
done
for bad in 0 x 1000000000 -3 ""; do
  run --issue 7 --status "Spec review" --pr "$bad"
  want_code 2 "bad --pr [$bad]"
  log_empty "bad --pr [$bad]"
done
run --issue 7 --status "Spec review" --pr 7 --pr 8
want_code 2 "--pr twice"; log_empty "--pr twice"

board Spec
pr OPEN "" main none
run --issue 7 --status "Spec review" --pr 7
want_code 7 "an open spec pull request"
want_out "an open spec pull request" "The spec of #7 has not landed: PR #7 is OPEN, not merged."
want_quiet "an open spec pull request"; no_edit "an open spec pull request"
[ "$(cat "$tmp/state/status")" = Spec ] || fail "an open spec pull request: the board holds '$(cat "$tmp/state/status")'"

board Spec
pr MERGED 2026-12-10T10:30:00Z main FAILURE
run --issue 7 --status "Spec review" --pr 7
want_code 7 "merged, checks failed"
want_out "merged, checks failed" "The spec of #7 has not landed: the checks of PR #7 are FAILURE, not SUCCESS."
want_quiet "merged, checks failed"; no_edit "merged, checks failed"
[ "$(cat "$tmp/state/status")" = Spec ] || fail "merged, checks failed: the board holds '$(cat "$tmp/state/status")'"

board Spec
pr MERGED 2026-12-10T10:30:00Z main SUCCESS
run --issue 7 --status "Spec review" --pr 7
want_code 0 "merged, checks passed"
want_out "merged, checks passed" "step: #7: gate go; Spec review set and read back"
want_quiet "merged, checks passed"
[ "$(grep -c 'item-edit' "$GH_LOG")" = 1 ] || fail "merged, checks passed: not exactly one item-edit: $(cat "$GH_LOG")"
[ "$(cat "$tmp/state/status")" = "Spec review" ] || fail "merged, checks passed: the board holds '$(cat "$tmp/state/status")'"

echo "== the other statuses need no spec pull request, and Spec review with a slot report"
board Approved
run --issue 7 --status Spec
want_code 0 "Spec without --pr"
board Spec
pr OPEN "" main none
run --issue 7 --slot 1 --skill spec --role specWriter --step spec --status "Spec review" --pr 7
want_code 7 "a report and an unlanded spec"
no_edit "a report and an unlanded spec"

echo "STEP OK"
