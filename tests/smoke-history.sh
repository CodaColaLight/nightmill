#!/usr/bin/env bash
# tests/smoke-history.sh - scripts/history.sh against a fixture ledger, fixture board pages and a fake gh (iteration 54,
# #166; docs/specs/iteration-54-history-metrics.md, "Tests"). The expected files are in tests/fixtures/history/. The clock is NIGHTMILL_CLOCK_FILE (test only): 2026-11-09T12:00:00Z,
# 1794225600 seconds since 1970. Needs bash, git and awk, no jq, no network (the fake gh answers the one board query).
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
H="$here/scripts/history.sh"
FIX="$here/tests/fixtures/history"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-history.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
CLOCK_NOW=1794225600

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$H" ] || fail "scripts/history.sh does not exist"

# shellcheck source=../scripts/lib/json.sh
. "$here/scripts/lib/json.sh"
# shellcheck source=../scripts/lib/ledger.sh
. "$here/scripts/lib/ledger.sh"

# the fake gh: logs every call to $GH_LOG, answers api graphql from $BOARD_DIR/page-<i>.json by the after value it is
# given (no after: page 1; after=cur1: page 2), exit 1 with a message when GH_FAIL is set, fails on any other call
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
if [ "${1:-} ${2:-}" = "api graphql" ]; then
  if [ -n "${GH_FAIL:-}" ]; then echo "fake gh: boom" >&2; exit 1; fi
  after=""; prev=""
  for a in "$@"; do
    case "$prev" in -f|-F|--raw-field|--field) case "$a" in after=*) after=${a#after=} ;; esac ;; esac
    prev=$a
  done
  case "$after" in
    "") f="$BOARD_DIR/page-1.json" ;;
    cur1) f="$BOARD_DIR/page-2.json" ;;
    *) echo "fake gh: no page after $after" >&2; exit 1 ;;
  esac
  cat "$f"
  exit 0
fi
echo "fake gh: unexpected call: $*" >&2
exit 1
GH
chmod +x "$tmp/bin/gh"

# the project: a committed config (the default statuses), the worktrees root ../wt, the ledger in <root>/.slots
main="$tmp/work"
L="$tmp/wt/.slots/ledger.tsv"
git init -q -b main "$main"
git -C "$main" config user.email t@example.com
git -C "$main" config user.name t
mkdir -p "$main/.claude" "$tmp/wt/.slots"
# set_cfg [<the JSON string literal of the Backlog name>]: write and commit the config
set_cfg() {
  local board=""
  [ -z "${1:-}" ] || board=$',\n'"  \"board\": { \"statuses\": { \"backlog\": $1 } }"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "labels": { "epic": "epic" },\n  "worktrees": { "root": "../wt", "slots": 2 }%s\n}\n' "$board" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m config
}
set_cfg
cp "$FIX/ledger.tsv" "$L"
export GH_LOG="$tmp/gh.log" BOARD_DIR="$FIX" NIGHTMILL_CLOCK_FILE="$tmp/clock"
unset GH_FAIL
set_clock() { echo "$1" > "$NIGHTMILL_CLOCK_FILE"; }
set_clock "$CLOCK_NOW"
: > "$GH_LOG"

# snapshot: the checkout (tree and refs) and the ledger; history changes neither
snap() { { git -C "$main" status --porcelain --untracked-files=all; git -C "$main" rev-parse HEAD; [ -f "$L" ] && cksum < "$L"; } 2>&1; }
[ -z "$(git -C "$main" status --porcelain --untracked-files=all)" ] || fail "the test project is not clean before the first run"

# hist <arguments>: history.sh from the main checkout; stdout in out.txt, stderr in err.txt, the exit code in $code. The
# checkout and the ledger are as before, and the fake gh saw nothing but the board query (a read: no mutation).
hist() {
  local before after l
  before=$(snap); : > "$GH_LOG"
  (cd "$main" && PATH="${HIST_PATH:-$tmp/bin:$PATH}" bash "$H" "$@") > "$tmp/out.txt" 2> "$tmp/err.txt"
  code=$?
  out=$(cat "$tmp/out.txt"); err=$(cat "$tmp/err.txt")
  after=$(snap)
  [ "$before" = "$after" ] || fail "history $*: the checkout or the ledger changed"
  if [ -s "$GH_LOG" ]; then
    while IFS= read -r l; do
      case "$l" in "api graphql "*repositoryOwner*) ;; *) fail "history $*: a gh call other than the board query: $l" ;; esac
      case "$l" in *mutation*) fail "history $*: a gh call with a mutation: $l" ;; esac
    done < "$GH_LOG"
  fi
}
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected ($err)"; }
same() { # same <name> <expected file>: the last stdout is byte for byte the file
  if ! cmp -s "$2" "$tmp/out.txt"; then diff "$2" "$tmp/out.txt" >&2 || true; fail "$1: the output differs from $2"; fi
}
has() { case "$1" in *"$2"*) ;; *) fail "$3: '$2' not found in: $1" ;; esac; }
hasnt() { case "$1" in *"$2"*) fail "$3: '$2' found in: $1" ;; esac; }
only_malformed_note() { # the one note on standard error: the skipped malformed line of the fixture ledger
  [ "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" = 1 ] || fail "$1: standard error is not one line: $err"
  grep -qE '^history: skipped 1 malformed lines of .*ledger\.tsv$' <<<"$err" || fail "$1: the note about the malformed line: $err"
}
cell() { # cell <issue number> <column from the left, 1 = #n>: a cell of the first row of the issue (the issue table comes before the tokens block)
  awk -v n="#$1" -v c="$2" '$1 == n { print $c; exit }' "$tmp/out.txt"
}

echo "== text"
hist
want_code 0 text
same text "$FIX/expected-text.txt"
only_malformed_note text
# the rules, one line each, so that a wrong table is named and not only different
[ "$(cell 12 8) $(cell 12 9) $(cell 12 11)" = '2 1 $3.00' ] || fail "text: #12 is not rounds 2, checks 1, \$3.00: $(grep '^#12 ' "$tmp/out.txt")"
[ "$(cell 13 8) $(cell 13 9) $(cell 13 11)" = '0 0 $2.50' ] || fail "text: #13 is not rounds 0, checks 0, \$2.50: $(grep '^#13 ' "$tmp/out.txt")"
[ "$(cell 14 8) $(cell 14 9) $(cell 14 11)" = '- 0 $3.00' ] || fail "text: #14 is not rounds -, checks 0, \$3.00: $(grep '^#14 ' "$tmp/out.txt")"
has "$out" 'cost: $8.90 in 4 headless runs; $0.40 on no issue; 1 runs without a cost' text
has "$out" 'slots: 3 (record), utilisation 32%' text
has "$out" 'note: 1 stays at a status not in board.statuses were not counted' text
has "$out" 'note: 1 takes have no take line; their held time starts at their first line' text
# the median is the lower middle of an even count (Backlog: 2h10m and 15h05m) and the middle of an odd one (Ready)
grep -qE '^Backlog +2 +2h10m +15h05m +17h15m$' <<<"$out" || fail "text: the Backlog row (the lower middle of two stays)"
grep -qE '^Ready +3 +30m00s +3h00m +3h40m$' <<<"$out" || fail "text: the Ready row (the middle of three stays)"
# a take that has no code-review has no rounds, an issue with a take and none of the round names has 0
# the epic #5 and the project 2 event are not counted: no #5 row, and the Approved stay of #13 is 2h25m
if grep -q '^#5 ' "$tmp/out.txt"; then fail "text: the epic is listed"; fi
[ "$(cell 13 5)" = 2h25m ] || fail "text: the project 2 event cut the Approved stay of #13: $(cell 13 5)"
# the text holds no carriage return and ends with one LF
if grep -q "$(printf '\r')" "$tmp/out.txt"; then fail "text: a carriage return in the output"; fi
[ "$(tail -c 1 "$tmp/out.txt" | od -An -tx1 | tr -d ' \n')" = 0a ] || fail "text: the output does not end with LF"

echo "== json"
hist --json
want_code 0 json
same json "$FIX/expected.json"
only_malformed_note json
json_check "$tmp/out.txt" || fail "json: the output is not valid JSON"
[ "$(wc -l < "$tmp/out.txt" | tr -d ' ')" = 1 ] || fail "json: the output is not one line"
if grep -q "$(printf '\r')" "$tmp/out.txt"; then fail "json: a carriage return in the output"; fi
# its numbers are the text form's, before formatting
cp "$tmp/out.txt" "$tmp/json.out"
hist
cp "$tmp/out.txt" "$tmp/text.out"
json_load "$tmp/json.out" || fail "json: cannot load the output"
[ "$(json_len statuses)" = 7 ] || fail "json: not seven statuses"
for i in 0 1 2 3 4 5 6; do
  want=$(awk -v r="$((i + 4))" 'NR == r { print $(NF - 3), $(NF - 2), $(NF - 1), $NF }' "$tmp/text.out")
  got="$(json_get "statuses[$i].stays") $(ledger_duration "$(json_get "statuses[$i].median")") $(ledger_duration "$(json_get "statuses[$i].max")") $(ledger_duration "$(json_get "statuses[$i].total")")"
  [ "$got" = "$want" ] || fail "json: status $i is [$got], the text form has [$want]"
done
for i in 0 1 2; do
  n=$(json_get "issues[$i].number")
  want=$(awk -v n="#$n" '$1 == n { print $8, $9, $10, substr($11, 2); exit }' "$tmp/text.out")
  got="$(json_get "issues[$i].rounds" -) $(json_get "issues[$i].checks" -) $(json_get "issues[$i].runs") $(json_get "issues[$i].cost")"
  [ "$got" = "$want" ] || fail "json: issue #$n is [$got], the text form has [$want]"
done
[ "$(json_get cost.total)" = 8.90 ] && [ "$(json_get cost.runs)" = 4 ] && [ "$(json_get cost.withoutCost)" = 1 ] && [ "$(json_get cost.noIssue)" = 0.40 ] || fail "json: the cost object"
[ "$(json_get slots.count)" = 3 ] && [ "$(json_get slots.from)" = record ] && [ "$(json_get slots.utilisation)" = 32 ] || fail "json: the slots object"
[ "$(json_get run -)" = - ] || fail "json: run is not null"

echo "== html"
rm -rf "$tmp/report"
hist --html "$tmp/report/sub"
want_code 0 html
[ "$out" = "history: wrote $tmp/report/sub/index.html" ] || fail "html: stdout is [$out]"
only_malformed_note html
[ "$(ls -A "$tmp/report/sub")" = index.html ] || fail "html: the folder holds more than index.html: $(ls -A "$tmp/report/sub")"
# expected.html is the page without the timeline (iteration 143) and its note; the timeline has its own cases below
awk '/<h2>Timeline<\/h2>/ { skip = 1 } skip && (/^<ul>/ || /^<\/body>/) { skip = 0 } !skip' "$tmp/report/sub/index.html" \
  | grep -v 'name no issue and are not in the timeline' > "$tmp/notimeline.html"
if ! cmp -s "$FIX/expected.html" "$tmp/notimeline.html"; then diff "$FIX/expected.html" "$tmp/notimeline.html" >&2 || true; fail "html: the page without the timeline differs from expected.html"; fi
grep -qF '<h2>Timeline</h2>' "$tmp/report/sub/index.html" || fail "html: the page has no timeline"
for w in '<script' '<link' '<a ' 'href' 'src=' 'url(' '@import' 'http' 'refresh' '<form' '<input'; do
  if grep -qiF -- "$w" "$tmp/report/sub/index.html"; then fail "html: the page contains '$w'"; fi
done
if grep -q "$(printf '\r')" "$tmp/report/sub/index.html"; then fail "html: a carriage return in the page"; fi
[ "$(head -c 3 "$tmp/report/sub/index.html" | od -An -tx1 | tr -d ' \n')" != efbbbf ] || fail "html: a byte order mark"
# a second run replaces the page; a name from the configuration is escaped
set_cfg '"A&B <x>"'
hist --html "$tmp/report/sub"
want_code 0 "html second run"
page=$(cat "$tmp/report/sub/index.html")
has "$page" '<td>A&amp;B &lt;x&gt;</td>' "html escaping"
hasnt "$page" 'A&B' "html escaping"
hasnt "$page" '<x>' "html escaping"
[ "$(ls -A "$tmp/report/sub")" = index.html ] || fail "html second run: the folder holds more than index.html"
set_cfg

echo "== html not writable"
printf 'not a folder\n' > "$tmp/afile"
hist --html "$tmp/afile"
want_code 1 "html not writable"
has "$err" "history: cannot write " "html not writable"
[ -z "$out" ] || fail "html not writable: stdout is [$out]"
[ "$(cat "$tmp/afile")" = "not a folder" ] || fail "html not writable: the file was changed"
if [ -n "$(find "$tmp" -name '.index.html.*' 2>/dev/null)" ]; then fail "html not writable: a temporary file is left"; fi
# a folder that cannot be written to (skipped when the process may write anywhere)
mkdir -p "$tmp/ro"
chmod a-w "$tmp/ro"
if ! ( : > "$tmp/ro/probe" ) 2>/dev/null; then
  hist --html "$tmp/ro/sub"
  want_code 1 "html in a read-only folder"
  has "$err" "history: cannot write " "html in a read-only folder"
  if [ -n "$(find "$tmp" -name '.index.html.*' 2>/dev/null)" ]; then fail "html in a read-only folder: a temporary file is left"; fi
fi
chmod u+w "$tmp/ro"

# page_rows <page> before|timeline: the table rows (R|cell|cell...) and summaries (S|text) before the timeline, or of it
page_rows() {
  awk -v part="$2" '{ s = s $0 " " }
    END {
      i = index(s, "<h2>Timeline</h2>")
      if (part == "before") { if (i) s = substr(s, 1, i - 1) }
      else { if (!i) exit; s = substr(s, i); j = index(s, "<ul>"); if (j) s = substr(s, 1, j - 1) }
      gsub(/<summary[^>]*>/, "\nS|", s); gsub(/<tr[^>]*>/, "\nR|", s); gsub(/<\/summary>|<\/tr>/, "\n", s)
      n = split(s, L, "\n")
      for (k = 1; k <= n; k++) {
        l = L[k]
        if (l !~ /^[SR][|]/) continue
        t = substr(l, 1, 1); l = substr(l, 3)
        if (t == "R") { gsub(/<\/t[dh]>[ ]*<t[dh][^>]*>/, "|", l); sub(/^[ ]*<t[dh][^>]*>/, "", l); sub(/<\/t[dh]>[ ]*$/, "", l) }
        sub(/^[ ]+/, "", l); sub(/[ ]+$/, "", l)
        print t "|" l
      }
    }' "$1"
}

echo "== page equals text"
# the time per status, the rounds and the cost per issue on the page are those of the text form, for the same window
page_equals_text() { # page_equals_text <label> <options>...
  local label=$1 pg; shift
  hist "$@"
  want_code 0 "page equals text, $label"
  cp "$tmp/out.txt" "$tmp/eq.txt"
  rm -rf "$tmp/eq"
  hist "$@" --html "$tmp/eq"
  want_code 0 "page equals text, $label, --html"
  pg="$tmp/eq/index.html"
  page_rows "$pg" before > "$tmp/eq.rows"
  awk 'NR >= 4 && NR <= 10 { n = substr($0, 1, 14); sub(/ +$/, "", n); split(substr($0, 15), f, " "); print n "|" f[1] "|" f[2] "|" f[3] "|" f[4] }' "$tmp/eq.txt" > "$tmp/eq.want"
  awk '/^status / || /^R[|]status[|]/ { next } /^R[|]/' "$tmp/eq.rows" | head -n 7 | cut -d'|' -f2-6 > "$tmp/eq.got"
  cmp -s "$tmp/eq.want" "$tmp/eq.got" || fail "page equals text, $label: the statuses: $(diff "$tmp/eq.want" "$tmp/eq.got")"
  awk '/^cost:/ { exit } /^#/ { l = $1; for (i = 2; i <= 11; i++) l = l "|" $i; print l }' "$tmp/eq.txt" > "$tmp/eq.want"
  grep '^R|#' "$tmp/eq.rows" | cut -d'|' -f2-12 > "$tmp/eq.got"
  [ -s "$tmp/eq.want" ] || fail "page equals text, $label: the text has no issue row"
  cmp -s "$tmp/eq.want" "$tmp/eq.got" || fail "page equals text, $label: the issues: $(diff "$tmp/eq.want" "$tmp/eq.got")"
  grep -qF "<p>$(sed -n 1p "$tmp/eq.txt")</p>" "$pg" || fail "page equals text, $label: the window line"
  grep -qF "<p>$(grep '^cost:' "$tmp/eq.txt")</p>" "$pg" || fail "page equals text, $label: the cost line"
  awk '/^<p>cost:/ { c = NR } /<h2>Timeline<\/h2>/ { t = NR } END { exit !(c && t > c) }' "$pg" || fail "page equals text, $label: the tables do not come before the timeline"
}
page_equals_text "the default window"
page_equals_text "a window" --from 2026-11-09T04:30:00Z --to 2026-11-09T05:15:00Z
page_equals_text "a driver run" --run 2026-11-09T01:00:00Z

echo "== the timeline shows a task's events in order"
# tests/fixtures/history/ledger-timeline.tsv: #14 has old step lines (fields 8 to 11 empty) and its issue only from the
# freeing; #15 only from a launch; #17 and #18 from one freeing; #41 has all five kinds, two events with one stamp and a
# launch line written out of stamp order; #51 and #52 share a run; #60 is in a run of another driver; slot 4 names none
cp "$FIX/ledger-timeline.tsv" "$L"
# timeline <label> <options>...: the page in $tmp/tl/index.html, its rows in tl.rows
timeline() {
  local label=$1; shift
  rm -rf "$tmp/tl"
  hist "$@" --html "$tmp/tl"
  want_code 0 "timeline, $label"
  page_rows "$tmp/tl/index.html" timeline > "$tmp/tl.rows"
}
summaries() { grep '^S|' "$tmp/tl.rows" | cut -c3-; }
# block <n>: the event rows of issue #n, without the header row
block() { awk -v p="S|#$1:" '/^S[|]/ { on = (index($0, p) == 1); next } on && !/^R[|]at[|]/' "$tmp/tl.rows" | cut -c3-; }
want_block() { # want_block <label> <n> <rows>
  [ "$(block "$2")" = "$3" ] || { diff <(printf '%s\n' "$3") <(block "$2") >&2 || true; fail "timeline, $1: the rows of #$2 differ"; }
}
D=2026-11-09T
timeline "all events"
grep -qF '<h2>Timeline</h2>' "$tmp/tl/index.html" || fail "timeline: no heading"
[ "$(summaries)" = "#14: 4 events, ${D}03:00:00Z to ${D}03:20:00Z (20m00s)
#15: 4 events, ${D}04:00:00Z to ${D}04:30:00Z (30m00s)
#17: 3 events, ${D}05:00:00Z to ${D}05:05:00Z (5m00s)
#18: 3 events, ${D}05:00:00Z to ${D}05:05:00Z (5m00s)
#41: 11 events, ${D}01:00:30Z to ${D}02:40:00Z (1h39m)
#51: 2 events, ${D}06:00:00Z to ${D}06:30:00Z (30m00s)
#52: 1 events, ${D}06:00:00Z to ${D}06:00:00Z (0s)
#60: 1 events, ${D}02:00:00Z to ${D}02:00:00Z (0s)" ] || fail "timeline: the blocks, by issue number: $(summaries)"
[ "$(awk '{ n += gsub(/<details>/, "") } END { print n + 0 }' "$tmp/tl/index.html")" = 8 ] || fail "timeline: not eight closed blocks"
if grep -q '<details [^>]*open' "$tmp/tl/index.html"; then fail "timeline: a block is open"; fi
[ "$(grep '^R|at|' "$tmp/tl.rows" | head -n 1)" = 'R|at|after|event|skill|who|criterion|round|model|turns|took|tokens|cost' ] || fail "timeline: the columns: $(grep '^R|at|' "$tmp/tl.rows" | head -n 1)"
want_block "all five kinds, every cell" 41 "${D}01:00:30Z|-|slot 1 taken|-|-|-|-|-|-|30s|-|-
${D}01:01:00Z|30s|slot-taken|next|session|-|-|-|-|-|-|-
${D}01:02:00Z|1m00s|implement|next|implementer|1,2|-|-|-|-|-|-
${D}01:17:00Z|15m00s|launch ended|-|implementer|-|-|claude-x|12|15s|3456|-
${D}01:18:00Z|1m00s|launch ended|-|codeReviewer|-|-|claude-y|-|-|-|-
${D}01:19:00Z|1m00s|code-review|next|code-reviewer|-|0|-|-|-|-|-
${D}01:19:00Z|0s|fix-round-1|next|fixer|-|1|-|-|-|-|-
${D}01:20:00Z|1m00s|a&lt;b|next|fixer|-|-|-|-|-|-|-
${D}01:21:00Z|1m00s|check-fix-1|next|implementer|-|check-1|-|-|-|-|-
${D}02:30:00Z|1h09m|headless run 1: ok|-|-|-|-|-|30|1h10m|-|\$2.50
${D}02:40:00Z|10m00s|slot 1 released (PR #70)|-|-|-|-|-|-|-|-|-"
want_block "old lines, the issue from the freeing" 14 "${D}03:00:00Z|-|slot 2 taken|-|-|-|-|-|-|0s|-|-
${D}03:05:00Z|5m00s|slot-taken|fix|session|-|-|-|-|-|-|-
${D}03:10:00Z|5m00s|implement|fix|implementer|-|-|-|-|-|-|-
${D}03:20:00Z|10m00s|slot 2 reaped|-|-|-|-|-|-|-|-|-"
want_block "the issue from a launch" 15 "${D}04:00:00Z|-|slot 3 taken|-|-|-|-|-|-|-|-|-
${D}04:01:00Z|1m00s|slot-taken|next|session|-|-|-|-|-|-|-
${D}04:02:00Z|1m00s|launch ended|-|specWriter|-|-|-|-|-|-|-
${D}04:30:00Z|28m00s|slot 3 abandoned|-|-|-|-|-|-|-|-|-"
two="${D}05:00:00Z|-|slot 2 taken|-|-|-|-|-|-|0s|-|-
${D}05:01:00Z|1m00s|slot-taken|next|session|-|-|-|-|-|-|-
${D}05:05:00Z|4m00s|slot 2 released|-|-|-|-|-|-|-|-|-"
want_block "a take of two issues" 17 "$two"
want_block "a take of two issues" 18 "$two"
want_block "a run for two issues shares its cost" 52 "${D}06:00:00Z|-|headless run 3: ok|-|-|-|-|-|-|0s|-|\$1.50"
want_block "two runs" 51 "${D}06:00:00Z|-|headless run 3: ok|-|-|-|-|-|-|0s|-|\$1.50
${D}06:30:00Z|30m00s|headless run 4: ok|-|-|-|-|-|-|2s|-|\$1.50"
grep -qF '4 events name no issue and are not in the timeline' "$tmp/tl/index.html" || fail "timeline: the events without an issue are not counted"
awk '/<h2>Timeline<\/h2>/ { t = NR } /^<table>/ && !t { b = NR } /name no issue/ { n = NR } END { exit !(t && b < t && n > t) }' "$tmp/tl/index.html" || fail "timeline: it is not after the slot table and before the notes"
for w in '<script' '<link' '<a ' 'href' 'src=' 'url(' '@import' 'http' 'refresh' '<form' '<input' 'a<b'; do
  if grep -qiF -- "$w" "$tmp/tl/index.html"; then fail "timeline: the page contains '$w'"; fi
done
[ "$(grep -c '<style>' "$tmp/tl/index.html")" = 1 ] || fail "timeline: not one <style>"
# the text and JSON forms have no event and no note about one
hist
hasnt "$out" "name no issue" "timeline, text form"
hist --json
hasnt "$out" "name no issue" "timeline, json"
hasnt "$out" "launch ended" "timeline, json"

echo "== the timeline of a window holds its events, with issues known from the whole record"
timeline "a window" --from ${D}03:00:00Z --to ${D}03:15:00Z
[ "$(summaries)" = "#14: 3 events, ${D}03:00:00Z to ${D}03:10:00Z (10m00s)" ] || fail "timeline, a window: $(summaries)"
timeline "a window in a take" --from ${D}01:02:00Z --to ${D}01:17:00Z
[ "$(block 41 | cut -d'|' -f1-3)" = "${D}01:02:00Z|-|implement
${D}01:17:00Z|15m00s|launch ended" ] || fail "timeline, a window in a take: $(block 41)"
timeline "a driver run" --run ${D}00:59:00Z
[ "$(summaries)" = "#41: 10 events, ${D}01:00:30Z to ${D}02:30:00Z (1h29m)" ] || fail "timeline, --run: $(summaries)"
hasnt "$(cat "$tmp/tl/index.html")" "name no issue" "timeline, --run"
timeline "no event" --from 2026-11-01 --to 2026-11-01
grep -qF '<p>no event in the window</p>' "$tmp/tl/index.html" || fail "timeline, an empty window: no line 'no event in the window'"
if grep -q '<details' "$tmp/tl/index.html"; then fail "timeline, an empty window: a block"; fi
cp "$FIX/ledger.tsv" "$L"

echo "== names from the configuration lose their control characters"
set_cfg '"Back\u0007log"'
hist
want_code 0 names
grep -qE '^Backlog +[0-9?]+ ' <<<"$out" || fail "names: the Backlog row (the name without its control character): $out"
if LC_ALL=C grep -q "[$(printf '\001-\010\013-\037\177')]" "$tmp/out.txt"; then fail "names: a control character reached the output"; fi
set_cfg

echo "== window"
hist --from 2026-11-09T04:30:00Z --to 2026-11-09T05:15:00Z
want_code 0 window
# the take without a take line is outside this window; the note about it is not part of this comparison
grep -v 'no take line' "$tmp/out.txt" > "$tmp/out.window"
cp "$tmp/out.window" "$tmp/out.txt"
same window "$FIX/expected-window.txt"
# the boundaries are included: the In progress stay of #13 ends at 04:30:00, the window's start
[ "$(cell 13 6)" = 30m00s ] || fail "window: the stay that ends at the start of the window is not counted: $(cell 13 6)"
if grep -q '^#12 \|^#14 ' "$tmp/out.window"; then fail "window: an issue without a take, a stay or a run in the window is listed"; fi
hist --from 2026-11-09 --to 2026-11-09
want_code 0 "window of dates"
has "$out" "history 2026-11-09T00:00:00Z to 2026-11-09T00:00:00Z (0s)" "window of dates"
# a window of 0 seconds: no share and no utilisation
has "$out" "utilisation -" "window of 0 seconds"

echo "== run"
hist --run 2026-11-09T01:00:00Z
want_code 0 run
same run "$FIX/expected-run.txt"
has "$out" "driver run 2026-11-09T01:00:00Z" run
has "$out" 'cost: $8.50 in 2 headless runs;' run
hist --json --run 2026-11-09T01:00:00Z
want_code 0 "run json"
json_load "$tmp/out.txt" || fail "run json: not valid JSON"
[ "$(json_get run)" = 2026-11-09T01:00:00Z ] && [ "$(json_get to)" = 2026-11-09T05:10:00Z ] || fail "run json: run and to: $(cat "$tmp/out.txt")"

echo "== run unknown"
hist --run 2026-11-08T00:00:00Z
want_code 0 "run unknown"
has "$out" "note: no run lines for the driver run 2026-11-08T00:00:00Z" "run unknown"
has "$out" "history 2026-11-08T00:00:00Z to 2026-11-09T12:00:00Z (36h00m), driver run 2026-11-08T00:00:00Z" "run unknown"
has "$out" 'cost: $0.00 in 0 headless runs; $0.00 on no issue; 0 runs without a cost' "run unknown"
has "$out" "tokens: none recorded" "run unknown"

echo "== gate agrees"
# the fixture ledger of the gate (iteration 53): the spend of #21 is $4.00 and of #12 $3.00 (half of $6.00 for #11,#12)
cp "$here/tests/fixtures/gate/ledger.tsv" "$L"
set_clock 1794297660
hist --from 1970-01-01
want_code 0 "gate agrees"
[ "$(cell 21 11)" = '$4.00' ] || fail "gate agrees: the cost of #21 is [$(cell 21 11)], \$4.00 expected: $out"
[ "$(cell 12 11)" = '$3.00' ] || fail "gate agrees: the cost of #12 is [$(cell 12 11)], \$3.00 expected: $out"
[ "$(cell 11 11)" = '$3.00' ] || fail "gate agrees: the cost of #11 is [$(cell 11 11)], \$3.00 expected: $out"
has "$out" 'cost: $10.00 in 2 headless runs; $0.00 on no issue; 0 runs without a cost' "gate agrees"
cp "$FIX/ledger.tsv" "$L"
set_clock "$CLOCK_NOW"

echo "== board fails"
GH_FAIL=1; export GH_FAIL
hist
want_code 0 "board fails"
same "board fails" "$FIX/expected-boardfails.txt"
hist --json
want_code 0 "board fails json"
same "board fails json" "$FIX/expected-boardfails.json"
json_check "$tmp/out.txt" || fail "board fails json: not valid JSON"
unset GH_FAIL
# no gh at all: only the system tools and git on the PATH (git is not in /usr/bin in Git for Windows)
if ! PATH="/usr/bin:/bin:$(command -v git | sed 's,/[^/]*$,,')" command -v gh >/dev/null 2>&1; then
  HIST_PATH="/usr/bin:/bin:$(command -v git | sed 's,/[^/]*$,,')"; export HIST_PATH
  hist
  want_code 0 "no gh"
  has "$out" "note: the board was not read: " "no gh"
  grep -qE '^Backlog +\? +\? +\? +\?$' <<<"$out" || fail "no gh: the status rows are not ?: $out"
  grep -qE '^#12 +\? +\? +\? +\? +\? +\? +2 +1 +1 +\$3\.00$' <<<"$out" || fail "no gh: the row of #12 (times ?, the ledger parts as in text): $out"
  [ ! -s "$GH_LOG" ] || fail "no gh: the fake gh was called"
  unset HIST_PATH
fi

echo "== no ledger"
rm -f "$L"
hist
want_code 0 "no ledger"
grep -qE '^note: no record yet: .*/wt/\.slots/ledger\.tsv$' <<<"$out" || fail "no ledger: the note: $out"
# the window is the default week before now, and the status block comes from the board
has "$out" "history 2026-11-02T12:00:00Z to 2026-11-09T12:00:00Z (168h00m)" "no ledger"
[ "$(sed -n 3,10p "$tmp/out.txt")" = "$(sed -n 3,10p "$FIX/expected-text.txt")" ] || fail "no ledger: the status block is not the one of the board: $out"
hasnt "$out" "no issue in the window" "no ledger"
has "$out" "tokens: none recorded" "no ledger"
[ "$(printf '%s\n' "$out" | grep -c '^tokens:')" = 1 ] || fail "no ledger: the tokens block is not the one line: $out"
for n in 12 13 14; do
  [ "$(cell $n 11)" = - ] || fail "no ledger: the cost of #$n is [$(cell $n 11)], - expected: $out"
done
hist --json
want_code 0 "no ledger json"
json_check "$tmp/out.txt" || fail "no ledger json: not valid JSON"
has "$out" '"tokens":{"session":null,"stepTotal":null,"launches":null,"launchesWithoutTokens":null,"launchesNotCounted":null}' "no ledger json: the empty numbers of the tokens object"
has "$out" '"cost":null,"tokens":{"session":null,"stepTotal":null,"roles":[]}}' "no ledger json: an issue without a record has no tokens"
cp "$FIX/ledger.tsv" "$L"

echo "== fix rounds are the highest step number"
# tests/fixtures/history/ledger-rounds.tsv: #31 repeats its steps (code-review, fix-round-1 twice, dispute-3, test-finding-2,
# check-fix-1 twice): the highest k is 3 and 1, a count of lines would be 7 or 4 and 2; #32 has only test-finding-2; #33 a
# code-review and no round; #34 a take without code-review and check-fix-2 before check-fix-1; #35 has a run line and no
# take; #25 has one counted board stay and nothing else. The board page is the one of board-rounds/.
cp "$FIX/ledger-rounds.tsv" "$L"
BOARD_DIR="$FIX/board-rounds" hist
want_code 0 "fix rounds"
[ -z "$err" ] || fail "fix rounds: standard error is [$err]"
[ "$(cell 31 8) $(cell 31 9) $(cell 31 10) $(cell 31 11)" = '3 1 0 -' ] || fail "fix rounds: #31 (dispute-3 and test-finding-2 among repeated steps) is not rounds 3, checks 1, runs 0, cost -: $(grep '^#31 ' "$tmp/out.txt")"
[ "$(cell 32 8) $(cell 32 9) $(cell 32 10) $(cell 32 11)" = '2 0 0 -' ] || fail "fix rounds: #32 (test-finding-2 alone) is not rounds 2, checks 0: $(grep '^#32 ' "$tmp/out.txt")"
[ "$(cell 33 8) $(cell 33 9) $(cell 33 10) $(cell 33 11)" = '0 0 0 -' ] || fail "fix rounds: #33 (a code-review and no round) is not rounds 0, checks 0: $(grep '^#33 ' "$tmp/out.txt")"
[ "$(cell 34 8) $(cell 34 9) $(cell 34 10) $(cell 34 11)" = '- 2 0 -' ] || fail "fix rounds: #34 (no code-review; check-fix-2 then check-fix-1) is not rounds -, checks 2: $(grep '^#34 ' "$tmp/out.txt")"
[ "$(cell 35 8) $(cell 35 9) $(cell 35 10) $(cell 35 11)" = '- - 1 $1.50' ] || fail "fix rounds: #35 (a run line, no take) is not rounds -, checks - (not 0), runs 1, \$1.50: $(grep '^#35 ' "$tmp/out.txt")"
[ "$(cell 25 2) $(cell 25 8) $(cell 25 9) $(cell 25 10) $(cell 25 11)" = '10m00s - - 0 -' ] || fail "fix rounds: #25 (a board stay, no take) is not ready 10m00s, rounds -, checks - (not 0): $(grep '^#25 ' "$tmp/out.txt")"
BOARD_DIR="$FIX/board-rounds" hist --json
want_code 0 "fix rounds json"
json_check "$tmp/out.txt" || fail "fix rounds json: not valid JSON"
has "$out" '"number":31,' "fix rounds json"
has "$out" '"rounds":3,"checks":1,"runs":0,"cost":null,"tokens":{"session":null,"stepTotal":null,"roles":[]}},{"number":32,' "fix rounds json: #31 is rounds 3, checks 1"
has "$out" '"rounds":2,"checks":0,"runs":0,"cost":null,"tokens":{"session":null,"stepTotal":null,"roles":[]}},{"number":33,' "fix rounds json: #32 is rounds 2, checks 0"
has "$out" '"rounds":0,"checks":0,"runs":0,"cost":null,"tokens":{"session":null,"stepTotal":null,"roles":[]}},{"number":34,' "fix rounds json: #33 is rounds 0, checks 0"
has "$out" '"rounds":null,"checks":2,"runs":0,"cost":null,"tokens":{"session":null,"stepTotal":null,"roles":[]}},{"number":35,' "fix rounds json: #34 is rounds null, checks 2"
has "$out" '"rounds":null,"checks":null,"runs":1,"cost":1.50,"tokens":{"session":{"runs":1,"withoutTokens":1,"input":null,"output":null,"cacheRead":null,"cacheWrite":null,"total":null},"stepTotal":{"runs":1,"withoutTokens":1,"input":null,"output":null,"cacheRead":null,"cacheWrite":null,"total":null},"roles":[]}}' "fix rounds json: #35 (no take) is rounds null, checks null"
has "$out" '{"number":25,"times":{"ready":600,"spec":null,"specReview":null,"approved":null,"inProgress":null,"review":null},"rounds":null,"checks":null,"runs":0,"cost":null,"tokens":{"session":null,"stepTotal":null,"roles":[]}},{"number":31,' "fix rounds json: #25 (a stay, no take) is checks null"
cp "$FIX/ledger.tsv" "$L"

echo "== tokens per issue"
# tests/fixtures/history/ledger-tokens.tsv (iteration 107, #534): two driver runs on 2026-11-20 and 2026-11-21 with tokens lines
# and launch lines; the clock is after both. expected-tokens.txt holds the tokens block and the notes about tokens only.
CLOCK_TOK=1795305600
tok_part() { # the tokens block (from the tokens: line to the blank line) and the notes about tokens, of the last text output
  awk '/^tokens:/ { on = 1 } on && /^$/ { on = 0 } on { print } /^note: .*(have no tokens recorded|have no tokens reported|outside a driver step)/ { print }' "$tmp/out.txt"
}
tok_same() { # tok_same <name> <expected file>
  tok_part > "$tmp/tokpart.txt"
  if ! cmp -s "$2" "$tmp/tokpart.txt"; then diff "$2" "$tmp/tokpart.txt" >&2 || true; fail "$1: the tokens block differs from $2"; fi
}
issue_tokens() { # issue_tokens <number>: the "tokens" value of the issue object in the last JSON output, without the issue's closing brace
  printf '%s' "$out" | sed -e "s/.*{\"number\":$1,//" -e 's/},{"number":.*//' -e 's/}\],"cost":{.*//' -e 's/^.*"cost":[^,]*,"tokens"://'
}
top_tokens() { # the "tokens" object after the top-level "cost" object of the last JSON output
  printf '%s' "$out" | sed -e 's/.*"cost":{"total"/"total"/' -e 's/^[^}]*},"tokens"://' -e 's/,"slots":.*//'
}
cp "$FIX/ledger-tokens.tsv" "$L"
set_clock "$CLOCK_TOK"
hist --from 2026-11-20 --to 2026-11-20T12:00:00Z
want_code 0 "tokens text"
[ -z "$err" ] || fail "tokens text: standard error is [$err]"
tok_same "tokens text" "$FIX/expected-tokens.txt"
# the block comes after the cost line and before the blank line of the slot block
awk '/^cost:/ { c = NR } /^tokens:/ { t = NR } /^slots:/ { s = NR } END { exit !(c && t == c + 1 && s > t) }' "$tmp/out.txt" || fail "tokens text: the block is not right after the cost line: $out"
[ "$(awk '/^tokens:/ { f = 1; next } f && /^$/ { exit } f { n++ } END { print n }' "$tmp/out.txt")" = 11 ] || fail "tokens text: not a header and ten rows"
if grep -q "$(printf '\r')" "$tmp/out.txt"; then fail "tokens text: a carriage return in the output"; fi
hist --json --from 2026-11-20 --to 2026-11-20T12:00:00Z
want_code 0 "tokens json"
json_check "$tmp/out.txt" || fail "tokens json: not valid JSON"
[ "$(wc -l < "$tmp/out.txt" | tr -d ' ')" = 1 ] || fail "tokens json: the output is not one line"
SESS='{"runs":1,"withoutTokens":0,"input":1000,"output":200,"cacheRead":30000,"cacheWrite":4000,"total":35200}'
STEP='{"runs":1,"withoutTokens":0,"input":1500,"output":300,"cacheRead":35000,"cacheWrite":4600,"total":41400}'
[ "$(issue_tokens 21)" = "{\"session\":$SESS,\"stepTotal\":$STEP,\"roles\":[{\"role\":\"codeReviewer\",\"launches\":1,\"withoutTokens\":1,\"tokens\":null},{\"role\":\"implementer\",\"launches\":1,\"withoutTokens\":0,\"tokens\":3000}]}" ] || fail "tokens json: #21: $(issue_tokens 21)"
SPLIT='{"runs":1,"withoutTokens":0,"input":1000,"output":200,"cacheRead":5000,"cacheWrite":500,"total":6700}'
for n in 22 23; do
  [ "$(issue_tokens $n)" = "{\"session\":$SPLIT,\"stepTotal\":$SPLIT,\"roles\":[]}" ] || fail "tokens json: #$n (half of the run each): $(issue_tokens $n)"
done
NONE='{"runs":1,"withoutTokens":1,"input":null,"output":null,"cacheRead":null,"cacheWrite":null,"total":null}'
[ "$(issue_tokens 24)" = "{\"session\":$NONE,\"stepTotal\":$NONE,\"roles\":[]}" ] || fail "tokens json: #24 (a run without a tokens line): $(issue_tokens 24)"
[ "$(top_tokens)" = '{"session":{"runs":3,"withoutTokens":1,"input":3000,"output":600,"cacheRead":40000,"cacheWrite":5000,"total":48600},"stepTotal":{"runs":3,"withoutTokens":1,"input":3500,"output":700,"cacheRead":45000,"cacheWrite":5600,"total":54800},"launches":2,"launchesWithoutTokens":1,"launchesNotCounted":1}' ] || fail "tokens json: the totals: $(top_tokens)"
has "$out" '"1 headless runs have no tokens recorded (an older record, or a run that reported none)","1 launches have no tokens reported; their rows count the others","1 launches outside a driver step are not counted"' "tokens json: the notes"
# the JSON numbers are the ones the text prints (iteration 54 decision 10)
cp "$tmp/out.txt" "$tmp/tokjson.out"
hist --from 2026-11-20 --to 2026-11-20T12:00:00Z
[ "$(awk '$1 == "#21" && $2 == "session" { print $4, $5, $6, $7, $8 }' "$tmp/out.txt")" = "1000 200 30000 4000 35200" ] || fail "tokens text: the #21 session row"
json_load "$tmp/tokjson.out" || fail "tokens json: cannot load the output"
[ "$(json_get 'cost.runs')" = 3 ] || fail "tokens json: the cost object lost its runs"

echo "== tokens per issue of one driver run"
hist --run 2026-11-20T01:00:00Z
want_code 0 "tokens run"
tok_part > "$tmp/tokpart.txt"
# the same block and rows; a launch outside a driver step belongs to no driver run, so the third note is not printed
grep -v 'outside a driver step' "$FIX/expected-tokens.txt" > "$tmp/tokrun.txt"
if ! cmp -s "$tmp/tokrun.txt" "$tmp/tokpart.txt"; then diff "$tmp/tokrun.txt" "$tmp/tokpart.txt" >&2 || true; fail "tokens run: the tokens block differs from the window's without the third note"; fi
hist --json --run 2026-11-20T01:00:00Z
want_code 0 "tokens run json"
json_check "$tmp/out.txt" || fail "tokens run json: not valid JSON"
has "$(top_tokens)" '"launches":2,"launchesWithoutTokens":1,"launchesNotCounted":0}' "tokens run json"

echo "== a malformed tokens or launch line is skipped and counted"
{
  cat "$FIX/ledger-tokens.tsv"
  printf 'tokens\t2026-11-20T01:30:00Z\t2026-11-20T01:00:00Z\t1\t21\tusage\t\t1\t2\t3\n'
  printf 'tokens\t2026-11-20T01:30:00Z\t2026-11-20T01:00:00Z\t1\t21\tbogus\t\t1\t2\t3\t4\n'
  printf 'launch\t2026-11-20T01:20:00Z\t2026-11-20T01:00:10Z\t1\timplementer\tm\t1\t1\t1\t21\n'
  printf 'launch\t2026-11-20T01:20:00Z\t2026-11-20T01:00:10Z\t1\timplementer\tm\t1\t12x\t1\t21\t\n'
} > "$L"
hist --from 2026-11-20 --to 2026-11-20T12:00:00Z
want_code 0 "malformed tokens lines"
[ "$err" = "history: skipped 4 malformed lines of $(cd "$tmp/wt/.slots" && pwd -P)/ledger.tsv" ] || fail "malformed tokens lines: the note is [$err]"
tok_same "malformed tokens lines" "$FIX/expected-tokens.txt"

echo "== two periods"
cp "$FIX/ledger-tokens.tsv" "$L"
hist --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-21..2026-11-21T23:59:59Z
want_code 0 compare
[ -z "$err" ] || fail "compare: standard error is [$err]"
same compare "$FIX/expected-compare.txt"
[ ! -s "$GH_LOG" ] || fail "compare: the board was read: $(cat "$GH_LOG")"
hist --json --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-21..2026-11-21T23:59:59Z
want_code 0 "compare json"
same "compare json" "$FIX/expected-compare.json"
json_check "$tmp/out.txt" || fail "compare json: not valid JSON"
[ ! -s "$GH_LOG" ] || fail "compare json: the board was read"
# the order of the arguments: the options may come first
hist --json --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-21..2026-11-21T23:59:59Z
hist --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-21..2026-11-21T23:59:59Z --json
want_code 0 "compare, --json last"
same "compare, --json last" "$FIX/expected-compare.json"
# a period with no issue with session tokens: n is 0, every value is -
hist --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-25..2026-11-25T23:59:59Z
want_code 0 "compare with an empty period"
has "$out" "b: 2026-11-25T00:00:00Z to 2026-11-25T23:59:59Z (23h59m), 0 issues" "compare with an empty period"
grep -qE '^session +16200 +- +-$' <<<"$out" || fail "compare with an empty period: the session row: $out"
hist --json --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-25..2026-11-25T23:59:59Z
has "$out" '"issues":0,"perIssue":{"session":null,"stepTotal":null,"roles":{}}' "compare with an empty period json"
# no record: the note and no issue
rm -f "$L"
hist --compare 2026-11-20..2026-11-20T23:59:59Z 2026-11-21..2026-11-21T23:59:59Z
want_code 0 "compare, no record"
has "$out" "note: no record yet: " "compare, no record"
has "$out" "a: 2026-11-20T00:00:00Z to 2026-11-20T23:59:59Z (23h59m), 0 issues" "compare, no record"
cp "$FIX/ledger-tokens.tsv" "$L"

echo "== the previous readers skip the new lines"
# stages.sh, which the previous version also has, prints the same with and without the tokens and launch lines
st_run() { (cd "$main" && NIGHTMILL_CLOCK_FILE="$tmp/clock" bash "$here/scripts/stages.sh" --last 9 2>&1); }
stripped() { awk -F '\t' '$1 != "tokens" && $1 != "launch"' "$1"; }
cp "$FIX/ledger-tokens.tsv" "$L"
with=$(st_run)
stripped "$FIX/ledger-tokens.tsv" > "$L"
without=$(st_run)
[ "$with" = "$without" ] || fail "stages: the output changes with the tokens and launch lines: [$with] / [$without]"
{ cat "$FIX/ledger.tsv"; awk -F '\t' '$1 == "tokens" || $1 == "launch"' "$FIX/ledger-tokens.tsv"; } > "$L"
with=$(st_run)
cp "$FIX/ledger.tsv" "$L"
without=$(st_run)
[ -n "$without" ] || fail "stages: no output on the fixture ledger"
[ "$with" = "$without" ] || fail "stages: the output of the fixture ledger changes with tokens and launch lines appended: [$with] / [$without]"
cp "$FIX/ledger.tsv" "$L"
set_clock "$CLOCK_NOW"

echo "== an older record has no tokens"
# the fixture ledger has no tokens line: every number of before is as it was, the tokens block says ?
hist
want_code 0 "older record"
tok_part > "$tmp/tokpart.txt"
[ "$(sed -n 1p "$tmp/tokpart.txt")" = 'tokens: session ? in 4 headless runs (4 without tokens); step total ?; 0 launches of roles in driver steps (0 without tokens)' ] || fail "older record: the tokens line: $(sed -n 1p "$tmp/tokpart.txt")"
hasnt "$out" "launches have no tokens reported" "older record"
hasnt "$out" "outside a driver step" "older record"
hist --json
json_load "$tmp/out.txt" || fail "older record: not valid JSON"
[ "$(json_get tokens.launches)" = 0 ] && [ "$(json_get tokens.launchesNotCounted)" = 0 ] && [ "$(json_get tokens.session.runs)" = 4 ] && [ "$(json_get tokens.session.input -)" = - ] || fail "older record: the tokens object: $(cat "$tmp/out.txt")"

echo "== usage"
for args in "--json --html $tmp/x" "--run 2026-11-09T01:00:00Z --from 2026-01-01" "--run 2026-11-09T01:00:00Z --to 2026-11-10" "--from 2026-13-01" \
  "--from 2026-11-09 --to 2026-11-08" "--html" "--json --json" "--bogus" "--run 2026-11-09" "--from" "--from 2026-11-09 --from 2026-11-09" "extra" \
  "--compare 2026-11-20..2026-11-21 2026-11-21..2026-11-22" "--compare 2026-11-20..2026-11-20" "--compare 2026-11-21..2026-11-20 2026-11-22..2026-11-23" \
  "--compare 2026-11-20 2026-11-22" "--compare 2026-11-20..2026-11-20 2026-11-22..2026-11-22 --from 2026-11-01" \
  "--compare 2026-11-20..2026-11-20 2026-11-22..2026-11-22 --to 2026-11-30" "--compare 2026-11-20..2026-11-20 2026-11-22..2026-11-22 --run 2026-11-09T01:00:00Z" \
  "--compare 2026-11-20..2026-11-20 2026-11-22..2026-11-22 --html $tmp/x" \
  "--compare 2026-11-20..2026-11-20 2026-11-22..2026-11-22 --compare 2026-11-24..2026-11-24 2026-11-26..2026-11-26"; do
  # shellcheck disable=SC2086
  hist $args
  want_code 2 "usage ($args)"
  grep -q '^usage: history\.sh' <<<"$err" || fail "usage ($args): no usage line on standard error: [$err]"
  [ -z "$out" ] || fail "usage ($args): printed [$out]"
  [ ! -s "$GH_LOG" ] || fail "usage ($args): gh was called"
done
[ ! -e "$tmp/x" ] || fail "usage: a folder was made"
hist --help
want_code 0 help
[[ "$out" == "usage: history.sh"* ]] || fail "help: no usage line on standard output: [$out]"
[ "$out" = "usage: history.sh [--from <t>] [--to <t>] | [--run <stamp>] | [--compare <from>..<to> <from>..<to>]   [--json | --html <dir>]" ] || fail "help: the usage line does not name --compare: [$out]"

echo "== outside a checkout and without a config"
mkdir -p "$tmp/plain"
if ! git -C "$tmp/plain" rev-parse --git-dir >/dev/null 2>&1; then
  (cd "$tmp/plain" && PATH="$tmp/bin:$PATH" bash "$H") > "$tmp/out.txt" 2> "$tmp/err.txt"; code=$?
  [ "$code" = 2 ] || fail "outside a checkout: exit $code"
fi
git init -q -b main "$tmp/plain"
(cd "$tmp/plain" && PATH="$tmp/bin:$PATH" bash "$H") > "$tmp/out.txt" 2> "$tmp/err.txt"; code=$?
[ "$code" = 2 ] && grep -q 'nightmill.json' "$tmp/err.txt" || fail "no config: exit $code: $(cat "$tmp/err.txt")"

echo "== a ledger that cannot be read"
rm -f "$L"
mkdir "$L"
hist
want_code 1 "a ledger that is a folder"
has "$err" "history: cannot read " "a ledger that is a folder"
rmdir "$L"
cp "$FIX/ledger.tsv" "$L"

echo "smoke-history.sh: ok"
