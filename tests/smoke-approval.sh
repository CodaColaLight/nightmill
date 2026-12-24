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
  want_line "help $h" "usage: approval.sh --issue <n> [--by-rule]"
  [ -z "$err" ] || fail "help $h: standard error is not empty: $err"
  [ ! -s "$GH_LOG" ] || fail "help $h: gh was called"
done

echo "== nine digits are accepted and named in the line"
n=123456789
approval admin.tsv --issue 123456789
want_code 0 "nine digits"
n=5

# ======================================================================================================================
# iteration 129 (#653): approval.sh --by-rule (docs/specs/iteration-129-auto-approve-by-rule.md, "Tests"). A second fake
# gh answers what the rule reads. The answers are plain tab-separated text (the first line "ok"), as the board route's
# are; the script reads them with awk -F'\t'. The shapes the fake gh answers, one row per line:
#   issue query (the query text contains projectItems), $ISSUE:
#     state <OPEN|CLOSED> | edited <lastEditedAt or empty> | label <name> (one row per label)
#     item <owner> <projectNumber> <itemId> <projectId>
#     value <owner> <projectNumber> <fieldName> <optionName>  (single-select values of that project item)
#   comments (api repos/acme/widgets/issues/5/comments --paginate), $COMMENTS: <login> <created_at> <body>
#   pull request query (the query text contains pullRequest( ), $PR:
#     state <OPEN|CLOSED|MERGED> | merged <mergedAt or empty> | base <name> | author <login> | editor <login or empty>
#     auto <enabledAt or empty> | rollup <SUCCESS|FAILURE|PENDING|none> | body <one line of the body> (one row per line)
#   contents read of the spec on the base branch: the file $SPEC (absent: exit 1, "HTTP 404")
#   project field-list, $FIELDS: field <name> <fieldId> | option <name> <optionId>
#   project item-edit: logged; it writes the new option into $ISSUE's Status value. A comment post: its body goes to $POSTED.
#   pr view <pr> --json state --jq .state: the first line of $STATES, which it removes (empty: OPEN); on MERGED the
#     pull request answers MERGED from then on.
# GH_FAIL=edit|noop|comment|issue|view|pr: edit fails the item-edit to Approved, noop logs it and changes nothing,
# comment fails the comment post, issue/pr fail that query, view fails pr view.
# ======================================================================================================================
mkdir -p "$tmp/bin2"
cat > "$tmp/bin2/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
boom() { echo "fake gh: boom" >&2; exit 1; }
case "$*" in
  "api user"*) echo agent; exit 0 ;;
  *PROJECT_V2_ITEM_STATUS_CHANGED_EVENT*) cat "$EVENTS"; exit 0 ;;
  *projectItems*) [ "${GH_FAIL:-}" = issue ] && boom; cat "$ISSUE"; exit 0 ;;
  *"pullRequest("*) [ "${GH_FAIL:-}" = pr ] && boom; cat "$PR"; exit 0 ;;
  "pr view "*)
    [ "${GH_FAIL:-}" = view ] && boom
    st=$(head -1 "$STATES" 2> /dev/null); [ -n "$st" ] || st=OPEN
    tail -n +2 "$STATES" > "$STATES.n" 2> /dev/null; mv "$STATES.n" "$STATES"
    if [ "$st" = MERGED ]; then
      sed -e 's/^state	.*/state	MERGED/' -e 's/^merged	.*/merged	2026-12-10T10:30:00Z/' "$PR" > "$PR.n"; mv "$PR.n" "$PR"
    fi
    echo "$st"; exit 0 ;;
  *"issues/5/comments"*)
    case "$*" in
      *" -f "*)
        [ "${GH_FAIL:-}" = comment ] && boom
        for a in "$@"; do case "$a" in body=*) printf '%s\n' "${a#body=}" > "$POSTED" ;; esac; done
        exit 0 ;;
    esac
    cat "$COMMENTS"; exit 0 ;;
  *"/contents/"*) if [ -f "$SPEC" ]; then cat "$SPEC"; exit 0; fi; echo "HTTP 404" >&2; exit 1 ;;
  "project field-list"*) cat "$FIELDS"; exit 0 ;;
  "project item-edit"*)
    case "$*" in
      *opt-approved*)
        [ "${GH_FAIL:-}" = edit ] && boom
        [ "${GH_FAIL:-}" = noop ] || sed 's/^\(value	acme	1	Status	\).*/\1Approved/' "$ISSUE" > "$ISSUE.n" && mv "$ISSUE.n" "$ISSUE" ;;
      *opt-sr*) sed 's/^\(value	acme	1	Status	\).*/\1Spec review/' "$ISSUE" > "$ISSUE.n" && mv "$ISSUE.n" "$ISSUE" ;;
    esac
    exit 0 ;;
  "api repos/acme/widgets/collaborators/"*)
    login=${2#repos/acme/widgets/collaborators/}; login=${login%/permission}
    case "$login" in alex) echo admin ;; *) echo write ;; esac
    exit 0 ;;
esac
echo "fake gh: unexpected call" >&2
exit 1
GH
chmod +x "$tmp/bin2/gh"
export ISSUE="$c/r-issue.tsv" COMMENTS="$c/r-comments.tsv" PR="$c/r-pr.tsv" SPEC="$c/r-spec.md" FIELDS="$c/r-fields.tsv" \
  STATES="$c/r-states.txt" POSTED="$c/r-posted.txt"
TAB=$'\t'

# rule_cfg <the approval member: json, or none>: the config on the base branch (committed, pushed, fetched)
rule_cfg() {
  local ap=""
  [ "$1" = none ] || ap=",\"approval\": { \"byRule\": $1 }"
  mkdir -p "$main/.claude"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "areas": ["docs", "scripts", "skills"],\n  "board": { "statusField": "Status", "priorities": ["High", "Medium", "Low"] },\n  "worktrees": { "root": "../wt", "slots": 2 }%s\n}\n' "$ap" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m "config"
  git -C "$main" push -q origin main 2> /dev/null
  git -C "$main" fetch -q origin
}
ON='{"enabled": true, "priorities": ["Low"], "areas": ["docs"]}'

# rr: reset every knob to the case that passes; mk: write the fixtures from the knobs
rr() {
  R_STATUS="Spec review"; R_STATE=OPEN; R_EDITED=""; R_LABELS="story prio:low area:docs"
  R_PRIO=Low; R_AREA=docs
  R_SPECLINE="Spec: docs/specs/iteration-5-x.md (PR #7). Waiting for approval."
  R_CMT="agent${TAB}2026-12-10T10:00:00Z${TAB}$R_SPECLINE"
  R_PRSTATE=MERGED; R_BASE=main; R_AUTHOR=agent; R_EDITOR=""; R_AUTO=""; R_ROLLUP=SUCCESS
  R_REVIEW=$'## Review\n- Reviewer: specReviewer role on opus\n- Findings still open: 0 blocking, 2 advisory'
  R_SPEC=$'# Iteration 5: x\n\nStatus: draft, awaiting approval (#5)\n\n## Story trigger and manual check\n\nStory trigger: none.\n\nMore.'
  R_STATES=""
  unset GH_FAIL NIGHTMILL_APPROVAL_PAUSE
}
mk() {
  local l
  { echo ok; printf 'state\t%s\nedited\t%s\n' "$R_STATE" "$R_EDITED"
    for l in $R_LABELS; do printf 'label\t%s\n' "$l"; done
    printf 'item\tacme\t1\tPVTI_1\tPVT_1\n'
    printf 'value\tacme\t1\tStatus\t%s\n' "$R_STATUS"
    [ -z "$R_PRIO" ] || printf 'value\tacme\t1\tPriority\t%s\n' "$R_PRIO"
    [ -z "$R_AREA" ] || printf 'value\tacme\t1\tArea\t%s\n' "$R_AREA"
    printf 'item\tother\t9\tPVTI_9\tPVT_9\nvalue\tother\t9\tStatus\tDone\n'
  } > "$ISSUE"
  printf '%s\n' "$R_CMT" > "$COMMENTS"
  { echo ok; printf 'state\t%s\nmerged\t%s\nbase\t%s\nauthor\t%s\neditor\t%s\nauto\t%s\nrollup\t%s\n' \
      "$R_PRSTATE" "$([ "$R_PRSTATE" = MERGED ] && echo 2026-12-10T10:30:00Z)" "$R_BASE" "$R_AUTHOR" "$R_EDITOR" "$R_AUTO" "$R_ROLLUP"
    printf 'body\tSummary line.\n'
    while IFS= read -r l; do printf 'body\t%s\n' "$l"; done <<< "$R_REVIEW"
    printf 'body\t## Other\n'
  } > "$PR"
  if [ "$R_SPEC" = __404__ ]; then rm -f "$SPEC"; else printf '%s\n' "$R_SPEC" > "$SPEC"; fi
  printf 'ok\nfield\tStatus\tPVTSSF_status\noption\tApproved\topt-approved\noption\tSpec review\topt-sr\noption\tReady\topt-ready\n' > "$FIELDS"
  printf '%s' "$R_STATES" > "$STATES"
  : > "$GH_LOG"; rm -f "$POSTED"
}
# rule <args...>: run the script with the rule's fake gh; $code, $out, $err, $lines; the tree and the refs must not change
rule() {
  local before after
  before=$(snap); : > "$GH_LOG"
  (cd "$main" && PATH="$tmp/bin2:$PATH" NIGHTMILL_APPROVAL_PAUSE="${NIGHTMILL_APPROVAL_PAUSE:-0}" bash "$A" "$@") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt")
  lines=$(wc -l < "$c/out.txt" | tr -d ' ')
  after=$(snap)
  [ "$before" = "$after" ] || fail "rule $*: the tree or a ref changed"
  if [ "$code" != 2 ]; then
    [ "$lines" = 1 ] || fail "rule $*: exit $code with $lines lines on standard output: $out"
    [ -z "$err" ] || fail "rule $*: exit $code with standard error: $err"
  fi
}
edits() { grep -c 'project item-edit' "$GH_LOG" || true; }
calls() { grep -c -- "$1" "$GH_LOG" || true; }
# try5 <label> <reason fragment>: mk, run --by-rule; not passed (5), nothing written, the reason named
try5() {
  mk; rule --issue 5 --by-rule
  want_code 5 "$1"
  case "$out" in "#5 waits for the maintainer: "*" (approval.byRule).") ;; *) fail "$1: not the not-passed line: $out" ;; esac
  case "$out" in *"$2"*) ;; *) fail "$1: the line lacks [$2]: $out" ;; esac
  [ "$(edits)" = 0 ] || fail "$1: an item-edit was made: $(cat "$GH_LOG")"
  [ ! -e "$POSTED" ] || fail "$1: a comment was posted"
}

PASSED="Approved by rule: #5 was set to Approved on the board by approval.sh; the comment on #5 names each condition."

echo "== by rule: passes, sets Approved, comments naming each condition"
rule_cfg "$ON"
rr; mk; rule --issue 5 --by-rule
want_code 0 "by rule passes"
want_line "by rule passes" "$PASSED"
[ "$(edits)" = 1 ] || fail "passes: one item-edit expected: $(cat "$GH_LOG")"
grep -q 'project item-edit.*opt-approved' "$GH_LOG" || fail "passes: the item-edit does not name Approved's option id"
[ -f "$POSTED" ] || fail "passes: no comment was posted"
IFS= read -r -d '' want_body <<'EOF' || true
Approved by rule: approval.sh set Approved on #5 at <t>; no person approved this spec. The rule is approval.byRule of the configuration on main.
- priority: Low (the list: Low)
- areas: docs (the list: docs)
- spec comment: 2026-12-10T10:00:00Z; the body of #5 was not edited after it
- review: specReviewer role on opus, 0 blocking, 2 advisory (the Review section of PR #7)
- spec pull request: #7 by agent, merged into main at 2026-12-10T10:30:00Z, checks SUCCESS
- story trigger: none (the spec docs/specs/iteration-5-x.md says "Story trigger: none.")
EOF
want_body=${want_body%$'\n'}
got_body=$(sed -E '1s/ at [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z;/ at <t>;/' "$POSTED")
[ "$got_body" = "$want_body" ] || fail "passes: the comment differs:
$got_body"
[ "$(calls 'comments -f')" -le 1 ] || true
st=$(awk -F'\t' '$1 == "value" && $2 == "acme" && $4 == "Status" { print $5 }' "$ISSUE")
[ "$st" = Approved ] || fail "passes: the board status is [$st]"

echo "== by rule: off (absent, false, a string) changes nothing and calls nothing"
for cfgv in none '{"enabled": false, "priorities": ["Low"], "areas": ["docs"]}' '{"enabled": "true", "priorities": ["Low"], "areas": ["docs"]}'; do
  rule_cfg "$cfgv"; rr; mk; rule --issue 5 --by-rule
  want_code 5 "off [$cfgv]"
  want_line "off [$cfgv]" "#5 waits for the maintainer: approval.byRule is off (approval.byRule)."
  [ ! -s "$GH_LOG" ] || fail "off [$cfgv]: gh was called: $(cat "$GH_LOG")"
done

echo "== by rule: the key is read from the base branch only"
rule_cfg none; rr; mk
printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "areas": ["docs"],\n  "board": { "priorities": ["Low"] },\n  "approval": { "byRule": %s }\n}\n' "$ON" > "$main/.claude/nightmill.json"
rule --issue 5 --by-rule
want_code 5 "uncommitted edit turns it on"
want_line "uncommitted edit turns it on" "#5 waits for the maintainer: approval.byRule is off (approval.byRule)."
[ ! -s "$GH_LOG" ] || fail "uncommitted edit: gh was called"
git -C "$main" checkout -q -- .claude/nightmill.json
git -C "$main" checkout -q -b local-on
printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "areas": ["docs"],\n  "board": { "priorities": ["Low"] },\n  "approval": { "byRule": %s }\n}\n' "$ON" > "$main/.claude/nightmill.json"
git -C "$main" commit -q -am "local on"
rule --issue 5 --by-rule
want_code 5 "local branch turns it on"
want_line "local branch turns it on" "#5 waits for the maintainer: approval.byRule is off (approval.byRule)."
[ ! -s "$GH_LOG" ] || fail "local branch: gh was called"
git -C "$main" checkout -q main
git -C "$main" branch -q -D local-on
rule_cfg "$ON"; rr; mk
sed 's/"enabled": true/"enabled": false/' "$main/.claude/nightmill.json" > "$c/off.json"; cp "$c/off.json" "$main/.claude/nightmill.json"
rule --issue 5 --by-rule
want_code 0 "the checkout turns it off, the base keeps it on"
git -C "$main" checkout -q -- .claude/nightmill.json

echo "== by rule: Ready, Approved, Spec and the other statuses never pass"
rule_cfg "$ON"
for st in Ready Approved Spec Backlog "In progress"; do
  rr; R_STATUS=$st; try5 "status $st" "its status is $st, not Spec review"
done

echo "== by rule: priority"
rr; R_PRIO=Medium; R_LABELS="story prio:medium area:docs"; try5 "board Medium" "its priority Medium is not on the list (Low)"
rr; R_LABELS="story prio:medium area:docs"; try5 "label prio:medium" "its label prio:medium is not a priority on the list (Low)"
rr; R_PRIO=""; try5 "no board priority" "it has no priority on the board"

echo "== by rule: areas, from the labels and the board"
rr; R_LABELS="story prio:low area:docs area:scripts"; try5 "an area off the list" "its area scripts is not on the list (docs)"
rr; R_LABELS="story prio:low"; try5 "no area label" "it has no area label"
rr; R_AREA=skills; try5 "board area skills" "its area skills is not on the list (docs)"
rr; R_AREA=""; mk; rule --issue 5 --by-rule
want_code 0 "board area not set, labels on the list"

echo "== by rule: the last review"
rr; R_REVIEW=$'## Review\n- Reviewer: specReviewer role on opus\n- Findings still open: 1 blocking, 0 advisory'
try5 "1 blocking" "the last review of PR #7 left 1 blocking findings open"
rr; R_REVIEW=$'## Notes\n- nothing'; try5 "no Review section" "PR #7 has no Review section of the specReviewer role"
rr; R_REVIEW=$'## Review\n- Reviewer: codeReviewer role on opus\n- Findings still open: 0 blocking, 0 advisory'
try5 "another reviewer" "PR #7 has no Review section of the specReviewer role"
rr; R_REVIEW=$'## Review\n- Reviewer: specReviewer role on opus\n- Findings still open: 0 blocking, 0 advisory\n## Review\n- Reviewer: specReviewer role on opus\n- Findings still open: 0 blocking, 0 advisory'
try5 "two Review sections" "PR #7 has no Review section of the specReviewer role"

echo "== by rule: the spec pull request"
rr; R_PRSTATE=OPEN; R_AUTO=""; try5 "OPEN without auto-merge" "PR #7 is OPEN, not merged"
[ "$(calls 'pr view')" = 0 ] || fail "OPEN without auto-merge: waited"
rr; R_BASE=trunk; try5 "base trunk" "PR #7 was merged into trunk, not main"
rr; R_AUTHOR=someone; try5 "author someone" "PR #7 was opened by someone, not agent"
rr; R_EDITOR=someone; try5 "editor someone" "the body of PR #7 was last edited by someone"
for rl in FAILURE PENDING none; do
  rr; R_ROLLUP=$rl; try5 "rollup $rl" "the checks of PR #7 are $rl, not SUCCESS"
  [ "$(calls 'pr view')" = 0 ] || fail "rollup $rl: waited"
done
rr; R_PRSTATE=OPEN; R_AUTO=2026-12-10T10:20:00Z; R_ROLLUP=PENDING; try5 "OPEN, auto-merge, rollup PENDING" "PR #7 is OPEN, not merged"
[ "$(calls 'pr view')" = 0 ] || fail "OPEN with a PENDING rollup: waited"

echo "== by rule: the wait for the auto-merge"
rr; R_PRSTATE=OPEN; R_AUTO=2026-12-10T10:20:00Z; R_STATES=$'OPEN\nMERGED\n'; mk; rule --issue 5 --by-rule
want_code 0 "wait then merged"
want_line "wait then merged" "$PASSED"
[ "$(calls 'pr view')" = 2 ] || fail "wait then merged: two pr view calls expected: $(cat "$GH_LOG")"
[ "$(calls 'pullRequest(')" = 2 ] || fail "wait then merged: two pull request queries expected"
rr; R_PRSTATE=OPEN; R_AUTO=2026-12-10T10:20:00Z; R_STATES=$(printf 'OPEN\n%.0s' $(seq 1 30))
try5 "never merges" "PR #7 is still OPEN after 0 s of waiting for its auto-merge"
[ "$(calls 'pr view')" = 18 ] || fail "never merges: 18 pr view calls expected, got $(calls 'pr view')"
rr; R_PRSTATE=OPEN; R_AUTO=2026-12-10T10:20:00Z; R_STATES=$'OPEN\nCLOSED\n'; try5 "closed while waiting" "PR #7 is CLOSED, not merged"
rr; R_PRSTATE=OPEN; R_AUTO=2026-12-10T10:20:00Z; R_STATES=$'OPEN\n'; export GH_FAIL=view; mk; rule --issue 5 --by-rule
want_code 4 "pr view fails"
case "$out" in "Stopped: approval.sh could not apply the rule to #5: "*"Nothing was changed; the status stays Spec review.") ;; *) fail "pr view fails: $out" ;; esac
[ "$(edits)" = 0 ] || fail "pr view fails: an item-edit was made"

echo "== by rule: the story trigger line of the spec"
rr; R_SPEC=$'# x\n\nStatus: draft, awaiting approval (#5)\n\n## Story trigger and manual check\n\nStory trigger: a change to the status flow or who sets a status.\n'
try5 "a trigger named" 'does not say "Story trigger: none."'
rr; R_SPEC=$'# x\n\nStatus: draft, awaiting approval (#5)\n\n## Story trigger and manual check\n\nNo trigger here.\n'
try5 "the line missing" 'does not say "Story trigger: none."'
rr; R_SPEC=$'# x\n\nStatus: draft, awaiting approval (#5)\n\nStory trigger: none.\n'
try5 "the heading missing" 'does not say "Story trigger: none."'
rr; R_SPEC=$'# x\n\nStatus: draft, awaiting approval (#99)\n\n## Story trigger and manual check\n\nStory trigger: none.\n'
try5 "the Status line names another story" "is not the draft of #5"
rr; R_SPEC=__404__; try5 "the spec is not on the base branch" "is not on main"

echo "== by rule: the comments and the body"
rr; R_CMT="agent${TAB}2026-12-10T10:00:00Z${TAB}Some other comment."; try5 "no spec comment" "no spec comment of agent is on it"
rr; R_CMT="agent${TAB}2026-12-10T10:00:00Z${TAB}$R_SPECLINE The spec has a blocking finding open."
try5 "the blocking tail" 'is not exactly "Spec: <path> (PR #<pr>). Waiting for approval."'
rr; R_EDITED=2026-12-10T12:00:00Z; try5 "body edited after" "its body was edited at 2026-12-10T12:00:00Z, after the spec comment of 2026-12-10T10:00:00Z"
rr; R_CMT="$R_CMT"$'\n'"agent${TAB}2026-12-10T11:00:00Z${TAB}Approved by rule: approval.sh set Approved on #5 at x; no person approved this spec."
try5 "passed before" "it already passed by rule at"
rr; R_CMT="someone${TAB}2026-12-10T10:00:00Z${TAB}$R_SPECLINE"; try5 "a spec comment of another login" "no spec comment of agent is on it"
rr; R_CMT="agent${TAB}2026-12-10T10:00:00Z${TAB}Spec: ../etc/x.md (PR #7). Waiting for approval."; try5 "a path with .." 'is not exactly "Spec:'

echo "== by rule: only an open story passes"
rr; R_STATE=CLOSED; try5 "closed" "it is not an open story"
rr; R_LABELS="story bug prio:low area:docs"; try5 "label bug" "it is not an open story"
rr; R_LABELS="story epic prio:low area:docs"; try5 "label epic" "it is not an open story"
rr; R_LABELS="prio:low area:docs"; try5 "no label story" "it is not an open story"

echo "== by rule: a write that fails"
rr; export GH_FAIL=edit; mk; rule --issue 5 --by-rule
want_code 4 "edit fails"
[ ! -e "$POSTED" ] || fail "edit fails: a comment was posted"
case "$out" in *"Nothing was changed; the status stays Spec review.") ;; *) fail "edit fails: $out" ;; esac
rr; export GH_FAIL=comment; mk; rule --issue 5 --by-rule
want_code 4 "comment fails"
case "$out" in *"The status was set back to Spec review.") ;; *) fail "comment fails: $out" ;; esac
[ "$(edits)" = 2 ] || fail "comment fails: two item-edits expected: $(cat "$GH_LOG")"
[ "$(grep 'project item-edit' "$GH_LOG" | tail -1 | grep -c opt-sr)" = 1 ] || fail "comment fails: the second item-edit is not Spec review's"
rr; export GH_FAIL=noop; mk; rule --issue 5 --by-rule
want_code 4 "read-back not Approved"
[ ! -e "$POSTED" ] || fail "read-back not Approved: a comment was posted"
rr; export GH_FAIL=issue; mk; rule --issue 5 --by-rule
want_code 4 "issue unreadable"
[ "$(edits)" = 0 ] || fail "issue unreadable: an item-edit was made"
# the comment is posted after the read-back: the last issue query comes before the comment post
rr; mk; rule --issue 5 --by-rule
want_code 0 "order"
last_q=$(grep -n 'projectItems' "$GH_LOG" | tail -1 | cut -d: -f1)
post=$(grep -n -- ' -f ' "$GH_LOG" | tail -1 | cut -d: -f1)
[ -n "$last_q" ] && [ -n "$post" ] && [ "$last_q" -lt "$post" ] || fail "order: the comment is not posted after the read-back"

echo "== by rule: plain mode re-checks the rule read-only when /next finds an Approved no admin set"
AGENT_EV="acme${TAB}1${TAB}Approved${TAB}User${TAB}agent${TAB}2026-12-10T11:00:00Z${TAB}false"
RULE_CMT="agent${TAB}2026-12-10T11:00:00Z${TAB}Approved by rule: approval.sh set Approved on #5 at 2026-12-10T11:00:00Z; no person approved this spec."
plain() { printf 'ok\n%s\n' "$AGENT_EV" > "$EVENTS"; mk; rule --issue 5; }
no_writes() { [ "$(edits)" = 0 ] || fail "$1: an item-edit"; [ ! -e "$POSTED" ] || fail "$1: a comment post"; }
rule_cfg "$ON"
rr; R_STATUS=Approved; R_CMT="$R_CMT"$'\n'"$RULE_CMT"; plain
want_code 0 "plain re-check holds"
case "$out" in "Approval of #5: set to Approved by rule (approval.byRule, the comment of 2026-12-10T11:00:00Z), and every condition still holds.") ;; *) fail "plain re-check: $out" ;; esac
no_writes "plain re-check"
rr; R_STATUS=Approved; plain
want_code 1 "plain re-check without the by-rule comment"
case "$out" in "Stopped: #5 was set to Approved on the board by agent at 2026-12-10T11:00:00Z, not an admin of acme/widgets. Nothing was changed; the status stays Approved. An admin of acme/widgets sets Approved again. The rule approval.byRule does not hold: "*) ;; *) fail "plain refused with the reason: $out" ;; esac
no_writes "plain refused"
rr; R_STATUS=Approved; R_CMT="$R_CMT"$'\n'"$RULE_CMT"; R_ROLLUP=FAILURE; plain
want_code 1 "plain re-check, red checks"
rule_cfg none
rr; R_STATUS=Approved; R_CMT="$R_CMT"$'\n'"$RULE_CMT"; plain
want_code 1 "plain, key off"
want_line "plain, key off" "$(REFUSED agent 2026-12-10T11:00:00Z)"
[ "$(calls 'api user')" = 0 ] && [ "$(calls 'projectItems')" = 0 ] && [ "$(calls 'pullRequest(')" = 0 ] || fail "plain, key off: calls beyond today's: $(cat "$GH_LOG")"
no_writes "plain, key off"
# the checkout turns it on without the base branch: still today's line
printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "areas": ["docs"],\n  "board": { "priorities": ["Low"] },\n  "approval": { "byRule": %s }\n}\n' "$ON" > "$main/.claude/nightmill.json"
rr; R_STATUS=Approved; R_CMT="$R_CMT"$'\n'"$RULE_CMT"; plain
want_code 1 "plain, key on in the checkout only"
want_line "plain, key on in the checkout only" "$(REFUSED agent 2026-12-10T11:00:00Z)"
git -C "$main" checkout -q -- .claude/nightmill.json

echo "== by rule: usage"
rule_cfg "$ON"
rr; mk
for a in "--by-rule" "--by-rule --by-rule --issue 5"; do
  # shellcheck disable=SC2086
  rule $a
  want_code 2 "usage [$a]"
  [ -z "$out" ] || fail "usage [$a]: standard output is not empty: $out"
  [ -n "$err" ] || fail "usage [$a]: no message on standard error"
  [ ! -s "$GH_LOG" ] || fail "usage [$a]: gh was called"
done
rule --help
want_code 0 "help"
want_line "help" "usage: approval.sh --issue <n> [--by-rule]"

echo OK
