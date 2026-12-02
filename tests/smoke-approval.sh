#!/usr/bin/env bash
# tests/smoke-approval.sh - scripts/approval.sh against a throwaway project and a fake gh (iteration 101, #490;
# docs/specs/iteration-101-approval-status-event.md, "Tests"). Needs bash, git and awk, no network.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
A="$here/scripts/approval.sh"
fx="$here/tests/fixtures/approval"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-approval.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$A" ] || fail "scripts/approval.sh does not exist"

# the fake gh: logs each call with tests/fake-gh.sh; answers the status-change query with $EVENTS and the permission
# read with admin for alex and write for bob; GH_FAIL=graphql|permission makes that call exit 1 with "fake gh: boom";
# any other call exits 1 (the test then fails on the log)
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
if [ "${1:-} ${2:-}" = "api graphql" ]; then
  case "$*" in
    *PROJECT_V2_ITEM_STATUS_CHANGED_EVENT*)
      if [ "${GH_FAIL:-}" = graphql ]; then echo "fake gh: boom" >&2; exit 1; fi
      cat "$EVENTS"
      exit 0 ;;
  esac
fi
if [ "${1:-}" = api ]; then
  case "${2:-}" in
    repos/acme/widgets/collaborators/*/permission)
      if [ "${GH_FAIL:-}" = permission ]; then echo "fake gh: boom" >&2; exit 1; fi
      login=${2#repos/acme/widgets/collaborators/}; login=${login%/permission}
      case "$login" in alex) echo admin ;; bob) echo write ;; *) echo read ;; esac
      exit 0 ;;
  esac
fi
echo "fake gh: unexpected call" >&2
exit 1
GH
chmod +x "$tmp/bin/gh"

c="$tmp/p"
mkdir -p "$c"
git init -q --bare -b main "$c/origin.git"
git clone -q "$c/origin.git" "$c/main" 2>/dev/null
main="$c/main"
git -C "$main" config user.email t@example.com
git -C "$main" config user.name t
git -C "$main" checkout -q -b main 2>/dev/null || true
export FAKE_GH_LIB="$here/tests/fake-gh.sh" GH_LOG="$c/gh.log" EVENTS="$c/events.tsv"
: > "$GH_LOG"

# set_cfg <statusField>: write, commit and push the config on the base branch (the script reads that one)
set_cfg() {
  mkdir -p "$main/.claude"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "board": { "statusField": "%s" },\n  "worktrees": { "root": "../wt", "slots": 2 }\n}\n' "$1" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2>/dev/null
}
set_cfg Status
git -C "$main" remote set-head origin main >/dev/null 2>&1
git -C "$main" fetch -q origin

snap() { { git -C "$main" status --porcelain; git -C "$main" for-each-ref; git -C "$main" rev-parse HEAD; } 2>&1; }
n=5
# approval <fixture or -> <args...>: run the script from the main checkout; sets $code, $out, $err, $lines
approval() {
  local ev=$1 before after l
  shift
  if [ "$ev" != - ]; then cp "$fx/$ev" "$EVENTS"; fi
  before=$(snap); : > "$GH_LOG"
  (cd "$main" && PATH="$tmp/bin:$PATH" bash "$A" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt")
  lines=$(wc -l < "$c/out.txt" | tr -d ' ')
  after=$(snap)
  [ "$before" = "$after" ] || fail "approval $*: the tree or a ref changed"
  if [ -s "$GH_LOG" ]; then
    while IFS= read -r l; do
      case "$l" in "api graphql "*|"api repos/acme/widgets/collaborators/"*) ;; *) fail "approval $*: a gh call other than the two reads: $l" ;; esac
    done < "$GH_LOG"
  fi
  # exactly one line on standard output starting with the found line when and only when the exit is 0
  # (rule 2's success test), and nothing on standard error on the exits that print a line
  case "$*" in
    --help|-h) ;;
    *)
      case "$code" in
        0)
          [ "$lines" = 1 ] || fail "approval $*: exit 0 with $lines lines on standard output"
          case "$out" in "Approval of #$n: set to "*) ;; *) fail "approval $*: exit 0 without the found line: $out" ;; esac ;;
        1|3|4)
          [ "$lines" = 1 ] || fail "approval $*: exit $code with $lines lines on standard output"
          case "$out" in "Approval of #"*) fail "approval $*: exit $code with a found line: $out" ;; esac
          [ -z "$err" ] || fail "approval $*: exit $code with standard error: $err" ;;
      esac ;;
  esac
}
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected (out: $out; err: $err)"; }
want_line() { [ "$out" = "$2" ] || fail "$1: the line is [$out], [$2] expected"; }
perm_calls() { grep -c 'collaborators/' "$GH_LOG" || true; }
want_no_perm() { [ "$(perm_calls)" = 0 ] || fail "$1: a permission call was made: $(cat "$GH_LOG")"; }

FALL1="The board's status change of #5 to Approved cannot be used ("
FALL2="); checking the label and the review instead."
REFUSED() { printf 'Stopped: #5 was set to Approved on the board by %s at %s, not an admin of acme/widgets. Nothing was changed; the status stays Approved. An admin of acme/widgets sets Approved again.' "$1" "$2"; }

echo "== admin"
approval admin.tsv --issue 5
want_code 0 admin
want_line admin "Approval of #5: set to Approved on the board by alex at 2026-12-02T19:50:00Z, an admin of acme/widgets."

echo "== admin, events of another board after it are ignored (project filter, owner compared lower-cased)"
approval mixed-boards-admin.tsv --issue 5
want_code 0 "mixed boards"
want_line "mixed boards" "Approval of #5: set to Approved on the board by alex at 2026-12-02T19:50:00Z, an admin of acme/widgets."

echo "== non-admin"
approval nonadmin.tsv --issue 5
want_code 1 non-admin
want_line non-admin "$(REFUSED bob 2026-12-02T19:51:00Z)"

echo "== bot and automated: no permission call"
approval bot.tsv --issue 5
want_code 1 bot
want_line bot "$(REFUSED github-project-automation 2026-12-02T19:52:00Z)"
want_no_perm bot
approval automated.tsv --issue 5
want_code 1 automated
want_line automated "$(REFUSED 'alex (board automation)' 2026-12-02T19:53:00Z)"
want_no_perm automated

echo "== away and back"
approval away-and-back.tsv --issue 5
want_code 1 "away and back"
want_line "away and back" "$(REFUSED bob 2026-12-02T19:55:00Z)"

echo "== moved on"
approval moved-on.tsv --issue 5
want_code 3 "moved on"
want_line "moved on" "${FALL1}the last status change on project acme/1 is to In progress, not Approved$FALL2"

echo "== missing, and the other board"
approval missing.tsv --issue 5
want_code 3 missing
want_line missing "${FALL1}no status change on project acme/1 is on the issue's timeline$FALL2"
approval other-board.tsv --issue 5
want_code 3 "other board"
want_line "other board" "${FALL1}no status change on project acme/1 is on the issue's timeline$FALL2"
want_no_perm "other board"

echo "== unreadable"
GH_FAIL=graphql; export GH_FAIL
approval admin.tsv --issue 5
want_code 3 "gh fails"
want_line "gh fails" "${FALL1}the status changes could not be read: fake gh: boom$FALL2"
unset GH_FAIL
approval unreadable.tsv --issue 5
want_code 3 "first line unreadable"
want_line "first line unreadable" "${FALL1}the status changes could not be read: an answer approval.sh cannot read$FALL2"
approval six-fields.tsv --issue 5
want_code 3 "a row of 6 fields"
want_line "a row of 6 fields" "${FALL1}the status changes could not be read: an answer approval.sh cannot read$FALL2"

echo "== other field"
set_cfg Stage
git -C "$main" fetch -q origin
approval admin.tsv --issue 5
want_code 3 "other field"
want_line "other field" "${FALL1}the status field is Stage, not Status$FALL2"
[ ! -s "$GH_LOG" ] || fail "other field: gh was called: $(cat "$GH_LOG")"
set_cfg Status
git -C "$main" fetch -q origin

echo "== pattern and unknown actor: no permission call"
approval pattern.tsv --issue 5
want_code 1 pattern
want_line pattern "$(REFUSED x--y 2026-12-02T19:57:00Z)"
want_no_perm pattern
approval unknown-actor.tsv --issue 5
want_code 1 "unknown actor"
want_line "unknown actor" "$(REFUSED 'an unknown actor' 2026-12-02T19:58:00Z)"
want_no_perm "unknown actor"

echo "== role unreadable"
GH_FAIL=permission; export GH_FAIL
approval admin.tsv --issue 5
want_code 4 "role unreadable"
want_line "role unreadable" "Stopped: the approval of #5 could not be read: the role of alex on acme/widgets: fake gh: boom. Nothing was changed; the status stays Approved."
unset GH_FAIL

echo "== usage"
for a in "" "--issue 0" "--issue 1x" "--issue 0123" "--issue 1234567890" "--issue" "--bogus 5"; do
  # shellcheck disable=SC2086
  approval admin.tsv $a
  want_code 2 "usage [$a]"
  [ -z "$out" ] || fail "usage [$a]: standard output is not empty: $out"
  [ -n "$err" ] || fail "usage [$a]: no message on standard error"
  [ ! -s "$GH_LOG" ] || fail "usage [$a]: gh was called"
done
for h in --help -h; do
  approval - "$h"
  want_code 0 "help $h"
  want_line "help $h" "usage: approval.sh --issue <n>"
  [ -z "$err" ] || fail "help $h: standard error is not empty: $err"
  [ ! -s "$GH_LOG" ] || fail "help $h: gh was called"
done

echo "== nine digits are accepted and named in the line"
n=123456789
approval admin.tsv --issue 123456789
want_code 0 "nine digits"
n=5

echo OK
