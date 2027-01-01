#!/usr/bin/env bash
# tests/smoke-companion.sh - the companion's sync (iteration 140, #520; docs/specs/iteration-140-local-state-database.md,
# "Tests"): python3 companion sync against a throwaway repository with a slot folder, a fixed clock and a fake gh
# (tests/fixtures/companion/); the database is read with Python's sqlite3. Needs bash, git, awk and Python 3.9 or later
# with sqlite3, no network. tests/check.sh skips it without such a Python, unless CI is set. The cases of iteration
# 145 (#525; docs/specs/iteration-145-web-status-page.md) start 'companion serve' and fetch its page on 127.0.0.1.
# The cases of iteration 147 (#527; docs/specs/iteration-147-web-queue-ordering.md) send that page's forms. The cases of
# iteration 149 (#529; docs/specs/iteration-149-two-queues.md): the two queues, the one queue, what a sync
# moves and the approval switch. The cases of iteration 148 (#528; docs/specs/iteration-148-one-more-run-grant.md) are at
# the end: the button for one more run; its click, what the page shows of a grant and the tasks that have no button are
# in tests/companion-grant-2.part.sh, -3 and -6, which this file sources where they exist.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fx="$here/tests/fixtures/companion"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-companion.XXXXXX")
bg_pids=""
cleanup() {
  : > "$tmp/release"
  # shellcheck disable=SC2086
  [ -z "$bg_pids" ] || kill $bg_pids 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
# shellcheck source=scripts/lib/ledger.sh
. "$here/scripts/lib/ledger.sh"

PY=""
for p in python3 python "py -3"; do
  # shellcheck disable=SC2086
  if $p -c 'import sys, sqlite3; sys.exit(0 if sys.version_info[:2] >= (3, 9) else 1)' >/dev/null 2>&1; then PY=$p; break; fi
done
[ -n "$PY" ] || fail "no Python 3.9 or later with sqlite3"
[ -f "$here/companion/__main__.py" ] || fail "companion/__main__.py does not exist"
# shellcheck disable=SC2086
py() { $PY "$@"; }

mkdir -p "$tmp/bin"
cp "$fx/fake-gh.sh" "$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
# in Git Bash a gh.cmd beside the fake starts it, because Windows Python cannot run a shell script
if command -v cygpath >/dev/null 2>&1; then
  printf '@"%s" "%%~dp0gh" %%*\r\n' "$(cygpath -w "$BASH")" > "$tmp/bin/gh.cmd"
fi
export NM_PY="$PY" GH_DATA="$fx/board.json"
unset GH_MODE GH_ITEMS GH_PAGE GH_RESET NIGHTMILL_SYNC_WAITS PYTHONDONTWRITEBYTECODE

# the companion is run from a copy, so that a __pycache__ it leaves is its own
mkdir -p "$tmp/plugin"
cp -R "$here/companion" "$tmp/plugin/companion"
cp -R "$here/schema" "$tmp/plugin/schema"
find "$tmp/plugin" -name __pycache__ -prune -exec rm -rf {} +

# --- the repository ---
w="$tmp/w"
mkdir -p "$w"
git init -q --bare -b main "$w/origin.git"
git clone -q "$w/origin.git" "$w/main" 2>/dev/null
main="$w/main"
git -C "$main" config user.email t@example.com
git -C "$main" config user.name t
git -C "$main" checkout -q -b main 2>/dev/null || true
mkdir -p "$main/.claude" "$main/db"
printf 'db/\nnodir/\nlinked.db\n' > "$main/.gitignore"

GITHUB='"owner": "acme", "repo": "widgets", "projectNumber": 1'
# config_text [members after the github block] [members of the github block]
config_text() {
  local gh_extra=${2-} extra=${1-}
  printf '{\n  "github": { %s%s },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 3 }%s\n}\n' \
    "$GITHUB" "${gh_extra:+, $gh_extra}" "${extra:+, $extra}"
}
# cfg [...]: that configuration on the base branch
cfg() {
  config_text "$@" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q --allow-empty -m config
  git -C "$main" push -q origin main 2>/dev/null
}
cfg
git -C "$main" remote set-head origin main >/dev/null 2>&1
git -C "$main" fetch -q origin

db="$main/.git/nightmill/state.db"
slots="$w/wt/.slots"
export GH_LOG="$tmp/gh.log" NIGHTMILL_CLOCK_FILE="$tmp/clock"
T0=1800000000
clock() { echo "$1" > "$NIGHTMILL_CLOCK_FILE"; }
stamp() { ledger_stamp "$1"; }
clock $T0

# sync_run [args]: 'companion sync' in the main checkout; $tmp/out, $code
sync_run() {
  : > "$GH_LOG"
  (cd "${RUN_IN:-$main}" && PATH="$tmp/bin:$PATH" py "$tmp/plugin/companion" sync "$@") > "$tmp/out.raw" 2>&1
  code=$?
  tr -d '\r' < "$tmp/out.raw" > "$tmp/out"
}
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected: $(head -c 1500 "$tmp/out") $(grep -v prompt_disabled "$GH_LOG" 2>/dev/null)"; }
line() { grep -qxF -- "$1" "$tmp/out" || fail "$2: the line '$1' is not printed: $(head -c 1500 "$tmp/out")"; }
gh_count() { grep -c "^$1 " "$GH_LOG" 2>/dev/null || true; }

IFS= read -r -d '' QUERY <<'PY' || true
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for row in c.execute(sys.argv[2]):
    print("|".join("NULL" if v is None else str(v) for v in row))
c.commit()
PY
# q <sql> [database]: the rows, fields separated by |, NULL for an absent value
q() { py -c "$QUERY" "${2:-$db}" "$1" | tr -d '\r'; }
is() { local got; got=$(q "$1"); [ "$got" = "$2" ] || fail "$3: '$1' gives
$got
expected
$2"; }
sync_row() { q "SELECT source, ok_at, failed_at, reason, retry_at FROM sync WHERE source = '$1'"; }

IFS= read -r -d '' DUMP <<'PY' || true
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for t in ("items", "record", "slots"):
    for row in c.execute("SELECT * FROM %s ORDER BY 1" % t):
        print(t, repr(row))
PY
dump() { py -c "$DUMP" "$db"; }

# --- a held sync lock, on a repository of its own, in the background: the wait for the lock is long ---
IFS= read -r -d '' HOLD <<'PY' || true
import os, sys, time
f = open(sys.argv[1], "a+")
try:
    import fcntl
    fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    try:
        fcntl.lockf(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        pass
except ImportError:
    import msvcrt
    f.seek(0)
    msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
open(sys.argv[2], "w").close()
for _ in range(600):
    if os.path.exists(sys.argv[3]):
        break
    time.sleep(0.2)
PY
cp -R "$w" "$tmp/locked"
lmain="$tmp/locked/main"
mkdir -p "$lmain/.git/nightmill"
# shellcheck disable=SC2086
$PY -c "$HOLD" "$lmain/.git/nightmill/state.db.sync-lock" "$tmp/held" "$tmp/release" &
bg_pids="$!"
for _ in $(seq 1 100); do [ -e "$tmp/held" ] && break; sleep 0.1; done
[ -e "$tmp/held" ] || fail "lock: the test could not take the lock"
: > "$tmp/locked.gh.log"
# shellcheck disable=SC2086
(cd "$lmain" && PATH="$tmp/bin:$PATH" GH_LOG="$tmp/locked.gh.log" exec $PY "$here/companion" sync) > "$tmp/locked.out" 2>&1 &
locked_pid=$!
bg_pids="$bg_pids $locked_pid"

# --- usage ---
sync_run -h; want_code 0 usage
grep -qi 'sync' "$tmp/out" || fail "usage: the usage does not name sync"
[ ! -e "$db" ] || fail "usage: -h created the database"

# --- board: two pages of items ---
export GH_PAGE=6
sync_run
want_code 0 board
line "local: 0 record lines, 0 busy slots" "board"
line "board: 10 items" "board"
[ -f "$db" ] || fail "board: the database .git/nightmill/state.db was not created"
[ "$(gh_count "api graphql")" = 2 ] || fail "board: $(gh_count "api graphql") graphql calls for two pages, 2 expected"
if grep '^api ' "$GH_LOG" | grep -v 'prompt_disabled=1' >/dev/null; then fail "board: gh may prompt"; fi
is "PRAGMA user_version" "1" board
U=https://github.com/acme/widgets
is "SELECT id, type, number, title, url, status, priority, area, pr_number, pr_state, pr_url FROM items WHERE id != 'PVTI_PR' ORDER BY id" \
"PVTI_01|Issue|1|[Story] All fields|$U/issues/1|In progress|High|core|101|open|$U/pull/101
PVTI_02|Issue|2|Nothing else|$U/issues/2|Backlog|NULL|NULL|NULL|NULL|NULL
PVTI_03|Issue|3|Linked by its title|$U/issues/3|Review|NULL|NULL|103|merged|$U/pull/103
PVTI_04|Issue|4|Spec under review|$U/issues/4|Spec review|NULL|NULL|104|open|$U/pull/104
PVTI_05|Issue|5|Spec merged, code open|$U/issues/5|In progress|NULL|NULL|107|draft|$U/pull/107
PVTI_06|Issue|6|Spec merged only|$U/issues/6|In progress|NULL|NULL|NULL|NULL|NULL
PVTI_07|Issue|7|Two merged, one closed|$U/issues/7|Review|NULL|NULL|110|merged|$U/pull/110
PVTI_08|Issue|8|Closed only|$U/issues/8|Done|NULL|NULL|112|closed|$U/pull/112
PVTI_DR|DraftIssue|NULL|An idea|NULL|Backlog|NULL|NULL|NULL|NULL|NULL" board
is "SELECT type, number, status FROM items WHERE id = 'PVTI_PR'" "PullRequest|101|Review" board
is "SELECT labels FROM items WHERE id = 'PVTI_02'" "[]" "board: no labels"
q "SELECT labels FROM items WHERE id = 'PVTI_01'" | py -c 'import json, sys; sys.exit(0 if json.load(sys.stdin) == ["area:core", "story"] else 1)' ||
  fail "board: the labels of #1 are not the sorted JSON array: $(q "SELECT labels FROM items WHERE id = 'PVTI_01'")"
for s in board local; do
  [ "$(sync_row $s)" = "$s|$(stamp $T0)|NULL|NULL|NULL" ] || fail "board: the sync row of $s: $(sync_row $s)"
done
[ -z "$(find "$tmp/plugin" -name __pycache__)" ] || fail "board: the sync left a __pycache__ in the plugin"

# --- twice: the second import changes no row outside sync ---
# (the record and the slots are filled first)
mkdir -p "$slots"
tab=$'\t'
{
  printf 'take\t2027-01-15T07:00:00Z\t1\tfeat/301-story\n'
  printf 'step\t2027-01-15T07:01:00Z\t1\tfeat/301-story\ttester\n'
  printf 'step\t2027-01-15T07:01:00Z\t1\tfeat/301-story\ttester\n'
  printf 'newkind\t2027-01-15T07:02:00Z\t\t\ta field of its own\n'
} > "$slots/ledger.tsv"
printf 'run\t2027-01-15T07:03:00Z\tnot ended' >> "$slots/ledger.tsv"
printf '{\n  "slot": 1,\n  "branch": "feat/301-story",\n  "since": "2027-01-15T08:00:00",\n  "issue": 301,\n  "issueKind": "story",\n  "skill": "next",\n  "role": "tester",\n  "step": "writes tests",\n  "reported": "2027-01-15T08:05:00"\n}\n' > "$slots/slot-1.json"
printf '{\n  "slot": 2,\n  "branch": "fix/302-bug",\n  "since": "2027-01-15T08:01:00",\n  "state": "taking",\n  "pid": 4242\n}\n' > "$slots/slot-2.json"
printf 'not a marker\n' > "$slots/slot-3.json"
printf '{ "slots": 3 }\n' > "$slots/capacity.json"
printf 'half\n' > "$slots/slot-4.claim.1.tmp"
before=$(cat "$slots"/* | cksum)
sync_run
want_code 0 local
line "local: 4 record lines, 3 busy slots" "local"
want_record=$(awk -F'\t' 'NR <= 4 { print NR "|" $1 "|" $2 "|" $0 }' "$slots/ledger.tsv")
is "SELECT line, kind, at, text FROM record ORDER BY line" "$want_record" "local: the record"
is "SELECT slot, state, pid, branch, since, issue, issue_kind, skill, role, step, reported FROM slots ORDER BY slot" \
"1|NULL|NULL|feat/301-story|2027-01-15T08:00:00|301|story|next|tester|writes tests|2027-01-15T08:05:00
2|taking|4242|fix/302-bug|2027-01-15T08:01:00|NULL|NULL|NULL|NULL|NULL|NULL
3|NULL|NULL|NULL|NULL|NULL|NULL|NULL|NULL|NULL|NULL" "local: the slots"
for n in 1 2 3; do
  [ "$(q "SELECT marker FROM slots WHERE slot = $n")" = "$(cat "$slots/slot-$n.json")" ] || fail "local: marker of slot $n is not the file's text"
done
[ "$(cat "$slots"/* | cksum)" = "$before" ] || fail "local: the sync changed ledger.tsv or a marker"

first=$(dump)
for t in items record slots; do
  q "CREATE TABLE IF NOT EXISTS nm_changes (t TEXT)" >/dev/null
  for op in INSERT UPDATE DELETE; do
    q "CREATE TRIGGER nm_${t}_$op AFTER $op ON $t BEGIN INSERT INTO nm_changes VALUES ('$op $t'); END" >/dev/null
  done
done
clock $((T0 + 10))
sync_run
want_code 0 twice
[ "$(dump)" = "$first" ] || fail "twice: the tables differ after a second sync"
is "SELECT t, count(*) FROM nm_changes GROUP BY t" "" "twice: rows were written again"
for t in items record slots; do
  for op in INSERT UPDATE DELETE; do q "DROP TRIGGER nm_${t}_$op" >/dev/null; done
done
q "DROP TABLE nm_changes" >/dev/null

# a last line gets its line feed, a slot is released
printf '\n' >> "$slots/ledger.tsv"
rm -f "$slots/slot-1.json"
sync_run
want_code 0 "next sync"
line "local: 5 record lines, 2 busy slots" "next sync"
is "SELECT line, kind, text FROM record WHERE line = 5" "5|run|run${tab}2027-01-15T07:03:00Z${tab}not ended" "next sync: the last line"
is "SELECT slot FROM slots ORDER BY slot" $'2\n3' "next sync: the released slot"

# a record that exists and cannot be read fails the local part, keeps its rows; the board part still runs
mv "$slots/ledger.tsv" "$tmp/ledger.keep"
mkdir "$slots/ledger.tsv"
clock $((T0 + 20))
sync_run
want_code 1 "unreadable record"
grep -q '^local: failed: .' "$tmp/out" || fail "unreadable record: no 'local: failed:' line: $(cat "$tmp/out")"
line "board: 10 items" "unreadable record"
is "SELECT count(*) FROM record" "5" "unreadable record: the old rows"
is "SELECT ok_at, failed_at FROM sync WHERE source = 'local'" "$(stamp $((T0 + 10)))|$(stamp $((T0 + 20)))" "unreadable record"
rmdir "$slots/ledger.tsv"

# no files at all: no rows and no error
rm -rf "$slots"
sync_run
want_code 0 "no slot folder"
line "local: 0 record lines, 0 busy slots" "no slot folder"
is "SELECT (SELECT count(*) FROM record), (SELECT count(*) FROM slots)" "0|0" "no slot folder"
clock $T0

# --- failure: the reason, the last success and the old items stay ---
sync_run; want_code 0 "before the failure"
items=$(dump)
clock $((T0 + 100))
export GH_MODE=fail
sync_run
want_code 1 failure
is "SELECT ok_at, failed_at, retry_at FROM sync WHERE source = 'board'" "$(stamp $T0)|$(stamp $((T0 + 100)))|NULL" failure
is "SELECT ok_at, failed_at FROM sync WHERE source = 'local'" "$(stamp $((T0 + 100)))|$(stamp $((T0 + 20)))" "failure: the local part"
reason=$(q "SELECT reason FROM sync WHERE source = 'board'")
case "$reason" in *"could not connect"*) ;; *) fail "failure: the reason is not gh's error: $reason" ;; esac
py -c 'import sqlite3, sys
r = sqlite3.connect(sys.argv[1]).execute("SELECT reason FROM sync WHERE source = \"board\"").fetchone()[0]
sys.exit(0 if len(r) <= 300 and all(ord(x) >= 32 and ord(x) != 127 for x in r) else 1)' "$db" ||
  fail "failure: the reason is not one line of at most 300 characters without control characters"
line "board: failed: $reason" failure
[ "$(dump)" = "$items" ] || fail "failure: the items changed"
unset GH_MODE
clock $((T0 + 200))
sync_run
want_code 0 "after the failure"
is "SELECT ok_at, failed_at, reason, retry_at FROM sync WHERE source = 'board'" "$(stamp $((T0 + 200)))|$(stamp $((T0 + 100)))|$reason|NULL" "after the failure"

# --- failure: gh does not answer; all calls of one sync share the limit ---
cfg "" '"ghTimeoutSeconds": 2'
late="no answer from gh api graphql within 2 s (github.ghTimeoutSeconds)"
for m in hang slow; do
  export GH_MODE=$m
  clock $((T0 + 300))
  sync_run
  want_code 1 "no answer ($m)"
  is "SELECT ok_at, failed_at, reason FROM sync WHERE source = 'board'" "$(stamp $((T0 + 200)))|$(stamp $((T0 + 300)))|$late" "no answer ($m)"
  line "board: failed: $late" "no answer ($m)"
  [ "$(dump)" = "$items" ] || fail "no answer ($m): the items changed"
done
unset GH_MODE
cfg

# --- a status field the board does not have fails the board part; a missing priority or area field gives NULL ---
cfg '"board": { "statusField": "Stage" }'
sync_run
want_code 1 "no status field"
grep -q '^board: failed: .' "$tmp/out" || fail "no status field: no 'board: failed:' line: $(cat "$tmp/out")"
[ "$(dump)" = "$items" ] || fail "no status field: the items changed"
cfg '"board": { "priorityField": "Urgency", "areaField": "Part" }'
sync_run
want_code 0 "no priority or area field"
is "SELECT status, priority, area FROM items WHERE id = 'PVTI_01'" "In progress|NULL|NULL" "no priority or area field"
cfg

# --- 20 pages are read, a 21st page is a failure ---
unset GH_PAGE
export GH_ITEMS=2000
sync_run
want_code 0 "20 pages"
line "board: 2000 items" "20 pages"
export GH_ITEMS=2001
sync_run
want_code 1 "21 pages"
grep -q '^board: failed: .' "$tmp/out" || fail "21 pages: no 'board: failed:' line: $(head -c 500 "$tmp/out")"
is "SELECT count(*) FROM items" "2000" "21 pages: the old items"
unset GH_ITEMS
sync_run; want_code 0 "after 21 pages"

# --- rate limit: recorded with the reset, no call before it, asked again at it ---
R=$((T0 + 1600))
export GH_RESET=$R GH_MODE=ratelimit
clock $((T0 + 1000))
sync_run
want_code 1 "rate limit"
limit="GitHub rate limit exceeded (the GraphQL limit); it resets at $(stamp $R)"
is "SELECT failed_at, reason, retry_at FROM sync WHERE source = 'board'" "$(stamp $((T0 + 1000)))|$limit|$(stamp $R)" "rate limit"
grep -qF -- "$limit" "$tmp/out" || fail "rate limit: the reason is not printed: $(cat "$tmp/out")"
[ "$(gh_count "api rate_limit")" = 1 ] || fail "rate limit: $(gh_count "api rate_limit") calls of gh api rate_limit, 1 expected"
[ "$(gh_count "api graphql")" = 1 ] || fail "rate limit: the query was repeated"
waiting_row=$(sync_row board)
unset GH_MODE
clock $((R - 1))
sync_run
want_code 1 waiting
line "board: waiting: $limit" waiting
[ ! -s "$GH_LOG" ] || fail "waiting: gh was called before the reset: $(cat "$GH_LOG")"
[ "$(sync_row board)" = "$waiting_row" ] || fail "waiting: the board's sync row changed: $(sync_row board)"
is "SELECT ok_at FROM sync WHERE source = 'local'" "$(stamp $((R - 1)))" "waiting: the local part"
clock $R
sync_run
want_code 0 "at the reset"
[ "$(gh_count "api graphql")" -ge 1 ] || fail "at the reset: gh was not asked again"
is "SELECT ok_at, reason, retry_at FROM sync WHERE source = 'board'" "$(stamp $R)|$limit|NULL" "at the reset"

export GH_MODE=secondary
clock $((T0 + 2000))
sync_run
want_code 1 "secondary limit"
second="GitHub rate limit exceeded (a secondary limit; GitHub names no time, 60 s assumed); it resets at $(stamp $((T0 + 2060)))"
is "SELECT reason, retry_at FROM sync WHERE source = 'board'" "$second|$(stamp $((T0 + 2060)))" "secondary limit"
unset GH_MODE GH_RESET
clock $((T0 + 2060))
sync_run; want_code 0 "after the secondary limit"

# --- watch: at once, then every companion.syncSeconds seconds ---
# bounded <seconds> <command...>: the command, ended when it takes longer; $tmp/out, $code
bounded() {
  local n=$(($1 * 5)) p i=0
  shift
  (cd "$main" && PATH="$tmp/bin:$PATH" exec "$@") > "$tmp/out.raw" 2>&1 &
  p=$!
  while kill -0 "$p" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -gt "$n" ]; then kill "$p" 2>/dev/null; sleep 0.5; kill -KILL "$p" 2>/dev/null; break; fi
    sleep 0.2
  done
  wait "$p" 2>/dev/null
  code=$?
  tr -d '\r' < "$tmp/out.raw" > "$tmp/out"
}
# watch_waits <syncs> <seconds> <case>: that many syncs ran and printed that many waits of that length
watch_waits() {
  [ "$(gh_count "api graphql")" = "$1" ] || fail "$3: $(gh_count "api graphql") syncs of the board, $1 expected: $(head -c 800 "$tmp/out")"
  [ "$(grep -c '^local: ' "$tmp/out")" = "$1" ] || fail "$3: not $1 'local:' lines: $(cat "$tmp/out")"
  [ "$(grep -v -e '^local: ' -e '^board: ' "$tmp/out" | grep -cE "(^|[^0-9])$2([^0-9]|$)")" = "$1" ] ||
    fail "$3: not $1 waits of $2 s are printed: $(cat "$tmp/out")"
}
cfg '"companion": { "syncSeconds": 60 }'
: > "$GH_LOG"
# shellcheck disable=SC2086
NIGHTMILL_SYNC_WAITS=3 bounded 30 $PY "$tmp/plugin/companion" sync --watch
watch_waits 3 60 "watch"
cfg
: > "$GH_LOG"
# shellcheck disable=SC2086
NIGHTMILL_SYNC_WAITS=1 bounded 30 $PY "$tmp/plugin/companion" sync --watch
watch_waits 1 300 "watch with the default interval"

# a running watch: it syncs at once, a second one ends, a single sync still runs, Ctrl-C ends it with 130
clock $((T0 + 3000))
set -m
# shellcheck disable=SC2086
(cd "$main" && PATH="$tmp/bin:$PATH" GH_LOG="$tmp/watch.gh.log" exec $PY "$tmp/plugin/companion" sync --watch) > "$tmp/watch.out" 2>&1 &
watch_pid=$!
set +m
bg_pids="$bg_pids $watch_pid"
for _ in $(seq 1 100); do
  [ "$(q "SELECT ok_at FROM sync WHERE source = 'board'" 2>/dev/null)" = "$(stamp $((T0 + 3000)))" ] && break
  sleep 0.2
done
is "SELECT ok_at FROM sync WHERE source = 'board'" "$(stamp $((T0 + 3000)))" "running watch: no sync at once"
sleep 0.5
: > "$GH_LOG"
# shellcheck disable=SC2086
bounded 15 $PY "$tmp/plugin/companion" sync --watch
want_code 1 "second watch"
sync_run
want_code 0 "a sync beside the watch"
kill -0 "$watch_pid" 2>/dev/null || fail "running watch: it ended on its own: $(cat "$tmp/watch.out")"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) kill "$watch_pid" 2>/dev/null; wait "$watch_pid" 2>/dev/null ;;
  *)
    kill -INT "$watch_pid"
    for _ in $(seq 1 50); do kill -0 "$watch_pid" 2>/dev/null || break; sleep 0.2; done
    ! kill -0 "$watch_pid" 2>/dev/null || fail "running watch: Ctrl-C does not end it"
    wait "$watch_pid"; code=$?
    [ "$code" = 130 ] || fail "running watch: exit $code after Ctrl-C, 130 expected: $(cat "$tmp/watch.out")" ;;
esac

# --- a file that is no such database is left alone ---
rm -f "$db"*
printf 'this is not a database, and it stays as it is\n' > "$db"
sum=$(cksum < "$db")
sync_run
want_code 2 "not a database"
[ "$(cksum < "$db")" = "$sum" ] || fail "not a database: the file was changed"
rm -f "$db"*
sync_run
want_code 0 "a new database"
q "PRAGMA user_version = 2" >/dev/null
sum=$(cksum < "$db")
sync_run
want_code 2 "another version"
[ "$(cksum < "$db")" = "$sum" ] || fail "another version: the file was changed"
rm -f "$db"*

# --- keys: the base branch wins over the working tree; a linked worktree writes the same file ---
cfg '"companion": { "database": "db/base.db" }'
config_text '"companion": { "database": "db/tree.db", "syncSeconds": 59 }' > "$main/.claude/nightmill.json"
sync_run
want_code 0 "base branch wins"
[ -f "$main/db/base.db" ] || fail "base branch wins: db/base.db was not written"
[ ! -e "$main/db/tree.db" ] && [ ! -e "$db" ] || fail "base branch wins: another database was written"
git -C "$main" checkout -q -- .claude/nightmill.json
git -C "$main" worktree add -q "$tmp/linked" -b linked 2>/dev/null || fail "linked worktree: the setup failed"
rm -f "$main/db/base.db"
RUN_IN="$tmp/linked" sync_run
want_code 0 "linked worktree"
[ -f "$main/db/base.db" ] || fail "linked worktree: the database is not the one of the main checkout"
cfg '"companion": { "database": "" }'
sync_run
want_code 0 "empty database is the default"
[ -f "$db" ] || fail "empty database is the default: .git/nightmill/state.db was not written"

# refused <case> <companion block> <key> [path that must not appear]
refused() {
  cfg "\"companion\": $2"
  rm -rf "$main/.git/nightmill"
  sync_run
  want_code 2 "$1"
  grep -qF -- "$3" "$tmp/out" || fail "$1: the line does not name $3: $(cat "$tmp/out")"
  [ "$(wc -l < "$tmp/out" | tr -d ' ')" = 1 ] || fail "$1: not one line: $(cat "$tmp/out")"
  [ ! -s "$GH_LOG" ] || fail "$1: gh was called"
  [ -z "$(find "$main/.git" "$main/db" "$tmp" -name state.db -newer "$tmp/mark" 2>/dev/null | grep -v '/locked/')" ] || fail "$1: a database was created"
  [ -z "${4-}" ] || [ ! -e "$4" ] || fail "$1: $4 was created"
}
: > "$tmp/mark"
K=companion.database
refused "an absolute path" "{ \"database\": \"$tmp/abs.db\" }" $K "$tmp/abs.db"
refused "a missing folder" '{ "database": "nodir/x.db" }' $K "$main/nodir"
refused "a missing folder below .git/nightmill" '{ "database": ".git/nightmill/sub/x.db" }' $K "$main/.git/nightmill/sub"
refused "the common git folder" '{ "database": ".git/x.db" }' $K "$main/.git/x.db"
refused "a path git does not ignore" '{ "database": "x.db" }' $K "$main/x.db"
mkdir -p "$main/db/folder.db"
refused "a folder" '{ "database": "db/folder.db" }' $K
if ln -s "$tmp/target.db" "$main/linked.db" 2>/dev/null && [ -L "$main/linked.db" ]; then
  refused "a link" '{ "database": "linked.db" }' $K "$tmp/target.db"
fi
rm -f "$main/linked.db"
refused "a number as the path" '{ "database": 3 }' $K
K=companion.syncSeconds
refused "59 seconds" '{ "syncSeconds": 59 }' $K
refused "3601 seconds" '{ "syncSeconds": 3601 }' $K
refused "a fraction" '{ "syncSeconds": 60.5 }' $K
refused "a string" '{ "syncSeconds": "300" }' $K

# ---------- iteration 144 (#524): the driver's queue (docs/specs/iteration-144-driver-queue.md, decisions 1 to 3) ----------

# the board of the queue cases: a copy of the fixture that a case can change
qboard="$tmp/queue-board.json"
cp "$fx/queue-board.json" "$qboard"
export GH_DATA="$qboard"
unset GH_MODE GH_RESET GH_ITEMS GH_PAGE
clock $T0

# queue_run [args]: 'companion queue'; $tmp/out (standard output), $tmp/err (standard error), $code
queue_run() {
  : > "$GH_LOG"
  (cd "${RUN_IN:-$main}" && PATH="$tmp/bin:$PATH" py "$tmp/plugin/companion" queue "$@") > "$tmp/out.raw" 2> "$tmp/err.raw"
  code=$?
  tr -d '\r' < "$tmp/out.raw" > "$tmp/out"
  tr -d '\r' < "$tmp/err.raw" > "$tmp/err"
}
says() { # says <line> <case>: exit 0 and exactly this line on standard output
  [ "$code" = 0 ] || fail "$2: exit $code, 0 expected: $(head -c 800 "$tmp/err") $(head -c 400 "$tmp/out")"
  [ "$(cat "$tmp/out")" = "$1" ] || fail "$2: standard output is '$(cat "$tmp/out")', '$1' expected"
}
rows_of_queue() { q "SELECT issue, position FROM queue ORDER BY position"; }
order_is() { # order_is <numbers in order> <case>: list --porcelain and the table, positions 1 to k
  local want="" rows="" n p=0
  for n in $1; do p=$((p + 1)); want="$want${want:+$'\n'}$n"; rows="$rows${rows:+$'\n'}$n|$p"; done
  queue_run list --porcelain
  [ "$code" = 0 ] || fail "$2: list --porcelain exit $code: $(cat "$tmp/err")"
  [ "$(cat "$tmp/out")" = "$want" ] || fail "$2: list --porcelain gives '$(cat "$tmp/out")', '$want' expected"
  [ ! -s "$GH_LOG" ] || fail "$2: list --porcelain called gh: $(cat "$GH_LOG")"
  [ "$(rows_of_queue)" = "$rows" ] || fail "$2: the table queue holds '$(rows_of_queue)', '$rows' expected"
}
quiet_gh() { [ ! -s "$GH_LOG" ] || fail "$1: gh was called: $(cat "$GH_LOG")"; }
empty_queue() { q "DELETE FROM queue" >/dev/null; }
fresh_db() { rm -rf "$main/.git/nightmill"; sync_run; want_code 0 "$1: the sync"; }

cfg
rm -rf "$main/.git/nightmill"

echo "== queue, no database: each call ends with the line and creates nothing"
for call in "add 11" "move 11 1" "remove 11" "list" "list --porcelain"; do
  # shellcheck disable=SC2086
  queue_run $call
  [ "$code" = 2 ] || fail "queue, no database ($call): exit $code, 2 expected: $(cat "$tmp/err")"
  [ "$(cat "$tmp/err")" = "queue: there is no database yet; run companion sync first" ] || fail "queue, no database ($call): standard error: $(cat "$tmp/err")"
  [ ! -s "$tmp/out" ] || fail "queue, no database ($call): standard output: $(cat "$tmp/out")"
  quiet_gh "queue, no database ($call)"
  [ ! -e "$db" ] || fail "queue, no database ($call): the database was created"
done

echo "== queue: add, move, remove and list keep the order"
fresh_db queue
sync_run -h; grep -q 'queue' "$tmp/out" || fail "queue: the usage does not name queue: $(cat "$tmp/out")"
queue_run add 11; says "queue: #11 added at position 1 of 1" "queue add"
queue_run add 12; says "queue: #12 added at position 2 of 2" "queue add"
queue_run add 14; says "queue: #14 added at position 3 of 3" "queue add a Ready bug"
order_is "11 12 14" "queue add"
queue_run move 14 1; says "queue: #14 moved to position 1 of 3" "queue move to the front"; quiet_gh "queue move"
order_is "14 11 12" "queue move to the front"
queue_run move 14 3; says "queue: #14 moved to position 3 of 3" "queue move to the end"
order_is "11 12 14" "queue move to the end"
queue_run list
[ "$code" = 0 ] || fail "queue list: exit $code: $(cat "$tmp/err")"
quiet_gh "queue list"
[ "$(sed -n 1p "$tmp/out")" = "queue: 3 issues, titles and statuses as of $(stamp $T0)" ] || fail "queue list: first line: $(sed -n 1p "$tmp/out")"
[ "$(sed -n 2p "$tmp/out")" = '1. #11 "[Story] Eleven": Approved, High' ] || fail "queue list: second line: $(sed -n 2p "$tmp/out")"
case "$(sed -n 3p "$tmp/out")" in '2. #12 "[Story] Twelve'*'": Approved, Medium') ;; *) fail "queue list: third line: $(sed -n 3p "$tmp/out")" ;; esac
[ "$(sed -n 4p "$tmp/out")" = '3. #14 "[Bug] Fourteen": Ready, Low' ] || fail "queue list: fourth line: $(sed -n 4p "$tmp/out")"
[ "$(wc -l < "$tmp/out" | tr -d ' ')" = 4 ] || fail "queue list: a title is not printed as one line: $(cat "$tmp/out")"
if LC_ALL=C tr -d '\n' < "$tmp/out" | LC_ALL=C grep -q '[[:cntrl:]]'; then fail "queue list: a control character of a title is printed"; fi
queue_run remove 12; says "queue: #12 removed; 2 left" "queue remove"; quiet_gh "queue remove"
order_is "11 14" "queue remove"
queue_run add 13; says "queue: #13 added at position 3 of 3" "queue add without a priority"

echo "== queue list: no priority, no status, and an entry that left the board"
edit_board='import json, sys
d = json.load(open(sys.argv[1]))
d["items"] = [i for i in d["items"] if i.get("number") != 14]
for i in d["items"]:
    if i.get("number") == 11:
        del i["status"]
json.dump(d, open(sys.argv[1], "w"))'
py -c "$edit_board" "$qboard"
sync_run; want_code 0 "queue list, changed board: the sync"
order_is "11 14 13" "queue: a sync keeps the queue"
queue_run list
[ "$(sed -n 2p "$tmp/out")" = '1. #11 "[Story] Eleven": no status, High' ] || fail "queue list, no status: $(cat "$tmp/out")"
[ "$(sed -n 3p "$tmp/out")" = '2. #14: not on the board' ] || fail "queue list, left the board: $(cat "$tmp/out")"
[ "$(sed -n 4p "$tmp/out")" = '3. #13 "[Story] Thirteen": Approved, no priority' ] || fail "queue list, no priority: $(cat "$tmp/out")"
cp "$fx/queue-board.json" "$qboard"

echo "== queue: move, remove and list do not wait for a running sync; a linked worktree sees the same queue"
rm -f "$tmp/held2" "$tmp/release2"
# shellcheck disable=SC2086
$PY -c "$HOLD" "$db.sync-lock" "$tmp/held2" "$tmp/release2" &
holder=$!
bg_pids="$bg_pids $holder"
for _ in $(seq 1 100); do [ -e "$tmp/held2" ] && break; sleep 0.1; done
[ -e "$tmp/held2" ] || fail "queue beside a sync: the test could not take the lock"
started_at=$SECONDS
queue_run move 13 1; says "queue: #13 moved to position 1 of 3" "queue move beside a sync"
queue_run remove 13; says "queue: #13 removed; 2 left" "queue remove beside a sync"
queue_run list --porcelain; says $'11\n14' "queue list beside a sync"
[ $((SECONDS - started_at)) -lt 20 ] || fail "queue beside a sync: the calls waited for the sync lock"
: > "$tmp/release2"
wait "$holder" 2>/dev/null
RUN_IN="$tmp/linked" queue_run list --porcelain
says $'11\n14' "queue from a linked worktree"
queue_run remove 11; queue_run remove 14; says "queue: #14 removed; 0 left" "queue remove the last"
queue_run list; says "queue: empty" "queue list, empty"
queue_run list --porcelain
[ "$code" = 0 ] && [ ! -s "$tmp/out" ] || fail "queue list --porcelain, empty: exit $code: $(cat "$tmp/out" "$tmp/err")"

echo "== queue: usage errors"
queue_run add 11; says "queue: #11 added at position 1 of 1" "queue usage: setup"
for call in "" "add" "add 0" "add x" "add 011" "add 1234567890" "move 11" "move 11 0" "move 11 x" "remove" "remove 0" "frob 11" "list --bogus" "add 11 12"; do
  # shellcheck disable=SC2086
  queue_run $call
  [ "$code" = 2 ] || fail "queue usage ($call): exit $code, 2 expected: $(cat "$tmp/out" "$tmp/err")"
  [ -s "$tmp/err" ] || fail "queue usage ($call): nothing on standard error"
  quiet_gh "queue usage ($call)"
done
order_is "11" "queue usage: the queue is unchanged"

echo "== queue, old database: a file of version 1 without the table gets it"
empty_queue
q "DROP TABLE queue" >/dev/null
queue_run list; says "queue: empty" "queue, old database"
is "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'queue'" "queue" "queue, old database: the table"
is "PRAGMA user_version" "1" "queue, old database: the version"
queue_run add 12; says "queue: #12 added at position 1 of 1" "queue, old database: add"
sync_run; want_code 0 "queue, old database: the sync"
order_is "12" "queue, old database: a sync keeps the queue"

# q_refused <line> <case> <args>...: exit 1, the line on standard error, the queue unchanged
q_refused() {
  local want=$1 label=$2 before
  shift 2
  before=$(rows_of_queue)
  queue_run "$@"
  [ "$code" = 1 ] || fail "$label: exit $code, 1 expected: $(cat "$tmp/out" "$tmp/err")"
  [ "$(cat "$tmp/err")" = "$want" ] || fail "$label: standard error is '$(cat "$tmp/err")', '$want' expected"
  [ ! -s "$tmp/out" ] || fail "$label: standard output: $(cat "$tmp/out")"
  [ "$(rows_of_queue)" = "$before" ] || fail "$label: the queue changed"
}

echo "== queue refused: only an Approved story or a Ready bug, with renamed statuses and labels"
cfg '"board": { "statuses": { "ready": "Todo", "approved": "Go" } }, "labels": { "bug": "defect", "epic": "big" }'
sed -e 's/"Approved"/"Go"/g' -e 's/"Ready"/"Todo"/g' -e 's/\["bug"\]/["defect"]/g' -e 's/\["epic"\]/["big"]/g' "$fx/queue-board.json" > "$qboard"
fresh_db "queue refused"
queue_run add 11; says "queue: #11 added at position 1 of 1" "queue refused: a story at the renamed Approved"
queue_run add 14; says "queue: #14 added at position 2 of 2" "queue refused: a bug at the renamed Ready"
q_refused "queue: refused: #11 is already in the queue, at position 1" "already queued" add 11
quiet_gh "already queued"
q_refused "queue: refused: #99 is not an issue on the board" "not on the board" add 99
q_refused "queue: refused: #101 is not an issue on the board" "a pull request's number" add 101
q_refused "queue: refused: #18 is an epic; only a story at Go or a bug at Todo can be queued" "an epic" add 18
q_refused "queue: refused: #16 is a bug at Go; a bug can be queued only at Todo" "an approved bug" add 16
q_refused "queue: refused: #15 is a story at Todo; a story can be queued only at Go" "a Ready story" add 15
q_refused "queue: refused: #17 is a story at no status; a story can be queued only at Go" "no status" add 17
q_refused "queue: refused: #19 is a story at In progress; a story can be queued only at Go" "in progress" add 19
q_refused "queue: refused: #13 is not in the queue" "move: not queued" move 13 1
q_refused "queue: refused: #13 is not in the queue" "remove: not queued" remove 13
q_refused "queue: refused: position 3 is not from 1 to 2" "move: position past the end" move 11 3

echo "== queue add reads the board first: a status set a moment ago counts"
is "SELECT status FROM items WHERE number = 15" "Todo" "queue add, fresh board: the copy before"
sed -e '/"number": 15,/s/"Todo"/"Go"/' "$qboard" > "$qboard.new" && mv "$qboard.new" "$qboard"
queue_run add 15; says "queue: #15 added at position 3 of 3" "queue add, fresh board"
is "SELECT status FROM items WHERE number = 15" "Go" "queue add, fresh board: the copy after"

echo "== queue add: nothing is queued when the board cannot be read"
export GH_MODE=fail
before=$(rows_of_queue)
clock $((T0 + 100))
queue_run add 13
[ "$code" = 1 ] || fail "queue add, failing gh: exit $code, 1 expected: $(cat "$tmp/out" "$tmp/err")"
case "$(cat "$tmp/err")" in "queue: failed: the board could not be read: "*"could not connect"*) ;; *) fail "queue add, failing gh: standard error: $(cat "$tmp/err")" ;; esac
[ "$(wc -l < "$tmp/err" | tr -d ' ')" = 1 ] || fail "queue add, failing gh: not one line"
[ "$(rows_of_queue)" = "$before" ] || fail "queue add, failing gh: the queue changed"
is "SELECT failed_at FROM sync WHERE source = 'board'" "$(stamp $((T0 + 100)))" "queue add, failing gh: the sync row"
R=$((T0 + 1600))
export GH_MODE=ratelimit GH_RESET=$R
q_refused "queue: failed: the board could not be read: GitHub rate limit exceeded (the GraphQL limit); it resets at $(stamp $R)" "queue add, rate limit" add 13
is "SELECT retry_at FROM sync WHERE source = 'board'" "$(stamp $R)" "queue add, rate limit: the sync row"
unset GH_MODE GH_RESET
clock $((R - 1))
queue_run add 13
[ "$code" = 1 ] || fail "queue add before the reset: exit $code, 1 expected: $(cat "$tmp/out" "$tmp/err")"
case "$(cat "$tmp/err")" in "queue: failed: the board could not be read: "*) ;; *) fail "queue add before the reset: standard error: $(cat "$tmp/err")" ;; esac
quiet_gh "queue add before the reset"
[ "$(rows_of_queue)" = "$before" ] || fail "queue add before the reset: the queue changed"
export GH_DATA="$fx/board.json"
clock $T0

# ---------- iteration 146 (#526): the spec queue (docs/specs/iteration-146-driver-spec-queue.md, decisions 1 to 3) ----------

# spec_run [args]: 'companion spec-queue'; $tmp/out (standard output), $tmp/err (standard error), $code
spec_run() {
  : > "$GH_LOG"
  (cd "${RUN_IN:-$main}" && PATH="$tmp/bin:$PATH" py "$tmp/plugin/companion" spec-queue "$@") > "$tmp/out.raw" 2> "$tmp/err.raw"
  code=$?
  tr -d '\r' < "$tmp/out.raw" > "$tmp/out"
  tr -d '\r' < "$tmp/err.raw" > "$tmp/err"
}
rows_of_specs() { q "SELECT issue, position FROM spec_queue ORDER BY position"; }
specs_are() { # specs_are <numbers in order> <case>: list --porcelain and the table, positions 1 to k
  local want="" rows="" n p=0
  for n in $1; do p=$((p + 1)); want="$want${want:+$'\n'}$n"; rows="$rows${rows:+$'\n'}$n|$p"; done
  spec_run list --porcelain
  [ "$code" = 0 ] || fail "$2: spec-queue list --porcelain exit $code: $(cat "$tmp/err")"
  [ "$(cat "$tmp/out")" = "$want" ] || fail "$2: spec-queue list --porcelain gives '$(cat "$tmp/out")', '$want' expected"
  quiet_gh "$2: spec-queue list --porcelain"
  [ "$(rows_of_specs)" = "$rows" ] || fail "$2: the table spec_queue holds '$(rows_of_specs)', '$rows' expected"
}
# ready_stories: the board of these cases, with the stories 11, 12 and 15 at Ready; 13 stays Approved, 14 a Ready bug
ready_stories() {
  cp "$fx/queue-board.json" "$qboard"
  sed -e '/"number": 1[12],/s/"Approved"/"Ready"/' "$qboard" > "$qboard.new" && mv "$qboard.new" "$qboard"
}

cfg
export GH_DATA="$qboard"
ready_stories
rm -rf "$main/.git/nightmill"

echo "== spec queue, no database: each call ends with the line and creates nothing"
for call in "add 11" "move 11 1" "remove 11" "list" "list --porcelain"; do
  # shellcheck disable=SC2086
  spec_run $call
  [ "$code" = 2 ] || fail "spec queue, no database ($call): exit $code, 2 expected: $(cat "$tmp/err")"
  [ "$(cat "$tmp/err")" = "spec-queue: there is no database yet; run companion sync first" ] || fail "spec queue, no database ($call): standard error: $(cat "$tmp/err")"
  [ ! -s "$tmp/out" ] || fail "spec queue, no database ($call): standard output: $(cat "$tmp/out")"
  quiet_gh "spec queue, no database ($call)"
  [ ! -e "$db" ] || fail "spec queue, no database ($call): the database was created"
done

echo "== spec queue: add, move, remove and list keep the order, beside the other queue"
fresh_db "spec queue"
sync_run -h; grep -q 'spec-queue' "$tmp/out" || fail "spec queue: the usage does not name spec-queue: $(cat "$tmp/out")"
queue_run add 13; says "queue: #13 added at position 1 of 1" "spec queue: the other queue"
queue_run add 14; says "queue: #14 added at position 2 of 2" "spec queue: the other queue"
spec_run add 11; says "spec-queue: #11 added at position 1 of 1" "spec queue add"
spec_run add 12; says "spec-queue: #12 added at position 2 of 2" "spec queue add"
spec_run add 15; says "spec-queue: #15 added at position 3 of 3" "spec queue add without a priority"
specs_are "11 12 15" "spec queue add"
spec_run move 15 1; says "spec-queue: #15 moved to position 1 of 3" "spec queue move to the front"; quiet_gh "spec queue move"
specs_are "15 11 12" "spec queue move to the front"
spec_run move 15 3; says "spec-queue: #15 moved to position 3 of 3" "spec queue move to the end"
specs_are "11 12 15" "spec queue move to the end"
spec_run list
[ "$code" = 0 ] || fail "spec queue list: exit $code: $(cat "$tmp/err")"
quiet_gh "spec queue list"
[ "$(sed -n 1p "$tmp/out")" = "spec-queue: 3 issues, titles and statuses as of $(stamp $T0)" ] || fail "spec queue list: first line: $(sed -n 1p "$tmp/out")"
[ "$(sed -n 2p "$tmp/out")" = '1. #11 "[Story] Eleven": Ready, High' ] || fail "spec queue list: second line: $(sed -n 2p "$tmp/out")"
[ "$(sed -n 4p "$tmp/out")" = '3. #15 "[Story] Fifteen": Ready, no priority' ] || fail "spec queue list: fourth line: $(sed -n 4p "$tmp/out")"
[ "$(wc -l < "$tmp/out" | tr -d ' ')" = 4 ] || fail "spec queue list: not four lines: $(cat "$tmp/out")"
spec_run remove 12; says "spec-queue: #12 removed; 2 left" "spec queue remove"; quiet_gh "spec queue remove"
specs_are "11 15" "spec queue remove"
order_is "13 14" "spec queue: the calls of spec-queue leave the queue"
queue_run move 14 1; says "queue: #14 moved to position 1 of 2" "spec queue: move in the other queue"
queue_run remove 14; says "queue: #14 removed; 1 left" "spec queue: remove from the other queue"
specs_are "11 15" "spec queue: the calls of queue leave the spec queue"
sync_run; want_code 0 "spec queue: the sync"
specs_are "11 15" "spec queue: a sync keeps the spec queue"
order_is "13" "spec queue: a sync keeps the queue"
spec_run remove 11; spec_run remove 15; says "spec-queue: #15 removed; 0 left" "spec queue remove the last"
spec_run list; says "spec-queue: empty" "spec queue list, empty"

echo "== spec queue: usage errors"
spec_run add 11; says "spec-queue: #11 added at position 1 of 1" "spec queue usage: setup"
for call in "" "add" "add 0" "add x" "add 011" "move 11" "move 11 0" "remove" "frob 11" "list --bogus" "add 11 12"; do
  # shellcheck disable=SC2086
  spec_run $call
  [ "$code" = 2 ] || fail "spec queue usage ($call): exit $code, 2 expected: $(cat "$tmp/out" "$tmp/err")"
  [ -s "$tmp/err" ] || fail "spec queue usage ($call): nothing on standard error"
  quiet_gh "spec queue usage ($call)"
done
specs_are "11" "spec queue usage: the spec queue is unchanged"

echo "== spec queue, old database: a file of version 1 without the table gets it and keeps its queue"
q "DROP TABLE IF EXISTS spec_queue" >/dev/null
spec_run list; says "spec-queue: empty" "spec queue, old database"
is "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'spec_queue'" "spec_queue" "spec queue, old database: the table"
is "PRAGMA user_version" "1" "spec queue, old database: the version"
order_is "13" "spec queue, old database: the queue"

# s_refused <line> <case> <args>...: exit 1, the line on standard error, the spec queue unchanged
s_refused() {
  local want=$1 label=$2 before
  shift 2
  before=$(rows_of_specs)
  spec_run "$@"
  [ "$code" = 1 ] || fail "$label: exit $code, 1 expected: $(cat "$tmp/out" "$tmp/err")"
  [ "$(cat "$tmp/err")" = "$want" ] || fail "$label: standard error is '$(cat "$tmp/err")', '$want' expected"
  [ ! -s "$tmp/out" ] || fail "$label: standard output: $(cat "$tmp/out")"
  [ "$(rows_of_specs)" = "$before" ] || fail "$label: the spec queue changed"
}

echo "== spec queue refused: only a story at Ready, with renamed statuses and labels"
cfg '"board": { "statuses": { "ready": "Todo", "approved": "Go" } }, "labels": { "bug": "defect", "epic": "big" }'
sed -e 's/"Approved"/"Go"/g' -e 's/"Ready"/"Todo"/g' -e 's/\["bug"\]/["defect"]/g' -e 's/\["epic"\]/["big"]/g' "$fx/queue-board.json" |
  sed -e '/"number": 12,/s/"Go"/"Backlog"/' > "$qboard"
fresh_db "spec queue refused"
spec_run add 15; says "spec-queue: #15 added at position 1 of 1" "spec queue refused: a story at the renamed Ready"
s_refused "spec-queue: refused: #15 is already in the spec queue, at position 1" "spec queue: already queued" add 15
quiet_gh "spec queue: already queued"
s_refused "spec-queue: refused: #99 is not an issue on the board" "spec queue: not on the board" add 99
s_refused "spec-queue: refused: #101 is not an issue on the board" "spec queue: a pull request's number" add 101
s_refused "spec-queue: refused: #18 is an epic; only a story at Todo can be queued for its spec" "spec queue: an epic" add 18
s_refused "spec-queue: refused: #14 is a bug; only a story at Todo can be queued for its spec" "spec queue: a Ready bug" add 14
s_refused "spec-queue: refused: #16 is a bug; only a story at Todo can be queued for its spec" "spec queue: an approved bug" add 16
s_refused "spec-queue: refused: #11 is a story at Go; a story can be queued for its spec only at Todo" "spec queue: an Approved story" add 11
s_refused "spec-queue: refused: #19 is a story at In progress; a story can be queued for its spec only at Todo" "spec queue: in progress" add 19
s_refused "spec-queue: refused: #17 is a story at no status; a story can be queued for its spec only at Todo" "spec queue: no status" add 17
s_refused "spec-queue: refused: #13 is not in the spec queue" "spec queue move: not queued" move 13 1
s_refused "spec-queue: refused: #13 is not in the spec queue" "spec queue remove: not queued" remove 13
s_refused "spec-queue: refused: position 2 is not from 1 to 1" "spec queue move: position past the end" move 15 2

echo "== spec queue add reads the board first: a status set a moment ago counts"
is "SELECT status FROM items WHERE number = 12" "Backlog" "spec queue add, fresh board: the copy before"
sed -e '/"number": 12,/s/"Backlog"/"Todo"/' "$qboard" > "$qboard.new" && mv "$qboard.new" "$qboard"
spec_run add 12; says "spec-queue: #12 added at position 2 of 2" "spec queue add, fresh board"

echo "== spec queue add: nothing is queued when the board cannot be read"
export GH_MODE=fail
before=$(rows_of_specs)
spec_run add 13
[ "$code" = 1 ] || fail "spec queue add, failing gh: exit $code, 1 expected: $(cat "$tmp/out" "$tmp/err")"
case "$(cat "$tmp/err")" in "spec-queue: failed: the board could not be read: "*"could not connect"*) ;; *) fail "spec queue add, failing gh: standard error: $(cat "$tmp/err")" ;; esac
[ "$(rows_of_specs)" = "$before" ] || fail "spec queue add, failing gh: the spec queue changed"
unset GH_MODE

echo "== spec queue: a story that waits for another issue can be queued"
cfg
# the story #2 of this board waits for #1; here it is at Ready
py -c 'import json, sys
d = json.load(open(sys.argv[1]))
for i in d["items"]:
    if i.get("number") == 2:
        i["status"] = "Ready"
json.dump(d, open(sys.argv[2], "w"))' "$fx/deps-board.json" "$qboard"
fresh_db "spec queue, a waiting story"
spec_run add 2; says "spec-queue: #2 added at position 1 of 1" "spec queue: a waiting story"

export GH_DATA="$fx/board.json"
clock $T0

# --- the held sync lock ---
wait "$locked_pid"; code=$?
cp "$tmp/locked.out" "$tmp/out.raw"; tr -d '\r' < "$tmp/out.raw" > "$tmp/out"
: > "$tmp/release"
want_code 1 "held lock"
line "sync: another sync is running" "held lock"
[ ! -s "$tmp/locked.gh.log" ] || fail "held lock: gh was called"

# ---------- iteration 145 (#525): the page (docs/specs/iteration-145-web-status-page.md, "Tests") ----------
# What the page's markup has to be for these cases: a queue entry, a task and a slot without a task are each one <tr> or
# <li>; a task's row has the nine columns as cells, and since iteration 148 the tenth, 'One more run'; a node of the graph is a <g> with its <title> and a <rect>, an arrow a
# <line>, <path> or <polyline> from the edge of one node to the edge of another.

export PYTHONIOENCODING=utf-8
# a zone two hours ahead of UTC, so that a marker's local time that is read as UTC shows (not in Git Bash)
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ;; *) export TZ=XXX-2 ;; esac
unset GH_MODE GH_RESET GH_ITEMS GH_PAGE NIGHTMILL_RUN_STARTED
dboard="$tmp/deps-board.json"
cp "$fx/deps-board.json" "$dboard"
export GH_DATA="$dboard"
clock $T0
cfg
rm -rf "$main/.git/nightmill" "$slots"

issue_rows() { q "SELECT number, state, card, coalesce(status, 'NULL'), replace(depends_on, ' ', ''), paused_epic FROM issues ORDER BY number"; }
want_issues='1|open|board|Approved|[]|NULL
2|open|board|Approved|[1]|NULL
3|open|board|Approved|[20]|NULL
4|open|board|Ready|[21,22]|NULL
5|open|board|Approved|[6]|NULL
6|open|board|Ready|[5]|NULL
7|completed|board|Done|[]|NULL
8|completed|board|Done|[7]|NULL
9|open|board|Spec review|[8]|NULL
10|open|board|In progress|[]|NULL
11|open|board|Approved|[]|10
12|closed|board|Review|[]|NULL
13|open|board|Approved|[12]|NULL
14|open|board|Backlog|[]|NULL
15|open|board|Approved|[1]|NULL
16|open|board|Backlog|[]|NULL
17|open|board|Backlog|[]|NULL
20|completed|archived|Review|[]|NULL
21|open|none|NULL|[23]|NULL
22|missing|none|NULL|[]|NULL
23|completed|none|NULL|[]|NULL'

echo "== page: the sync copies the dependencies into the table issues"
sync_run
want_code 0 "dependencies copied"
[ "$(issue_rows)" = "$want_issues" ] || fail "dependencies copied: the table issues holds
$(issue_rows)
expected
$want_issues"
is "SELECT title FROM issues WHERE number IN (1, 21) ORDER BY number" "[Story] One
[Story] Twenty-one" "dependencies copied: the titles"
is "SELECT title FROM issues WHERE number = 22" "NULL" "dependencies copied: the title of a missing issue"
is "PRAGMA user_version" "1" "dependencies copied: the version"
q "CREATE TABLE nm_changes (t TEXT)" >/dev/null
for op in INSERT UPDATE DELETE; do
  q "CREATE TRIGGER nm_issues_$op AFTER $op ON issues BEGIN INSERT INTO nm_changes VALUES ('$op'); END" >/dev/null
done
sync_run
want_code 0 "dependencies copied: a second sync"
is "SELECT count(*) FROM nm_changes" "0" "dependencies copied: a second sync writes rows again"
for op in INSERT UPDATE DELETE; do q "DROP TRIGGER nm_issues_$op" >/dev/null; done
q "DROP TABLE nm_changes" >/dev/null

echo "== page: dependencies that cannot be read keep the old rows of items and issues"
sed -e 's/"\[Story\] One"/"[Story] One, renamed"/' "$fx/deps-board.json" > "$dboard"
export GH_MODE=failnumber
sync_run
unset GH_MODE
want_code 1 "failed second request"
grep -q '^board: failed: .*by its number' "$tmp/out" || fail "failed second request: no 'board: failed:' line with gh's reason: $(cat "$tmp/out")"
is "SELECT title FROM items WHERE number = 1" "[Story] One" "failed second request: the old items"
[ "$(issue_rows)" = "$want_issues" ] || fail "failed second request: the table issues changed"
cp "$fx/deps-board.json" "$dboard"

echo "== page: a database from before the table issues gets it and keeps its queue"
q "DROP TABLE issues" >/dev/null
q "INSERT INTO queue (issue, position) VALUES (1, 1), (2, 2)" >/dev/null
sync_run
want_code 0 "old database"
[ "$(issue_rows)" = "$want_issues" ] || fail "old database: the table issues"
is "SELECT issue FROM queue ORDER BY position" "1
2" "old database: the queue"
is "PRAGMA user_version" "1" "old database: the version"

# the dependencies as the scripts read them from the same fake gh: <n> TAB '#<n> waits for ...'
: > "$GH_LOG"
(
  PATH="$tmp/bin:$PATH"
  . "$here/scripts/lib/gh.sh"
  . "$here/scripts/lib/deps.sh"
  deps_set acme widgets 1 Status Done
  deps_read "$tmp/deps.tsv" 1 2 3 4 5 6 9 11 13 15
) || fail "same text as the scripts: deps_read failed"
[ -s "$tmp/deps.tsv" ] || fail "same text as the scripts: deps_read names no waiting issue"

# --- the server ---
command -v cygpath >/dev/null 2>&1 && windows=1 || windows=""
serve_pid=""; URL=""; PORT=""
# serve_start <name> <folder> [PATH]: 'companion serve' in the background; $serve_pid, $URL, $PORT
serve_start() {
  local out="$tmp/$1.serve" i=0 first="" path=${3:-$tmp/bin:$PATH}
  : > "$out"
  [ -n "$windows" ] || set -m
  (cd "$2" && PATH="$path" GH_LOG="$GH_LOG" exec "$PYEXE" "$tmp/plugin/companion" serve) > "$out" 2> "$out.err" &
  serve_pid=$!
  [ -n "$windows" ] || set +m
  bg_pids="$bg_pids $serve_pid"
  while [ "$i" -lt 100 ]; do
    first=$(tr -d '\r' < "$out")
    [ -z "$first" ] || break
    kill -0 "$serve_pid" 2>/dev/null || break
    i=$((i + 1)); sleep 0.2
  done
  [[ "$first" =~ ^companion:\ the\ page\ is\ at\ http://127\.0\.0\.1:([0-9]+)/\;\ stop\ with\ Ctrl-C$ ]] ||
    fail "serve: the one line with the address is not printed: $first $(head -c 800 "$out.err")"
  PORT=${BASH_REMATCH[1]}
  URL="http://127.0.0.1:$PORT"
}
serve_stop() { kill "$1" 2>/dev/null; wait "$1" 2>/dev/null; }
PYEXE=$(py -c 'import sys; print(sys.executable)' | tr -d '\r')

IFS= read -r -d '' FETCH <<'PY' || true
import sys, urllib.request, urllib.error
url, method, host, body, head = sys.argv[1:6]
request = urllib.request.Request(url, method=method, data=b"add=1" if method == "POST" else None)
if host:
    request.add_header("Host", host)
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
try:
    answer = opener.open(request, timeout=20)
except urllib.error.HTTPError as e:
    answer = e
except OSError as e:
    print("no answer: %s" % e)
    sys.exit(0)
open(body, "wb").write(answer.read())
open(head, "w").write("".join("%s: %s\n" % (k.lower(), v) for k, v in answer.headers.items()))
print(answer.getcode())
PY
# get [path] [method] [Host header]: the status; the body in $tmp/page.html, the headers in $tmp/headers
get() {
  : > "$tmp/page.html"; : > "$tmp/headers"
  py -c "$FETCH" "$URL${1:-/}" "${2:-GET}" "${3-}" "$tmp/page.html" "$tmp/headers" | tr -d '\r'
}
status_is() { local got; got=$(get "${3:-/}" "${4:-GET}" "${5-}"); [ "$got" = "$1" ] || fail "$2: status $got, $1 expected"; }
load() { status_is 200 "$1: the page"; }

# --- the rows of a case: Python that fills the emptied tables; T0 is the clock of the page ---
IFS= read -r -d '' FILL <<'PY' || true
import json, sqlite3, sys, time
db = sqlite3.connect(sys.argv[1], timeout=20)
T0 = int(sys.argv[2])
db.execute("CREATE TABLE IF NOT EXISTS issues (number INTEGER PRIMARY KEY, title TEXT, state TEXT, card TEXT, "
           "status TEXT, depends_on TEXT, paused_epic INTEGER)")
for table in ("items", "record", "slots", "sync", "queue", "spec_queue", "issues"):
    db.execute("DELETE FROM %s" % table)

def utc(s=0):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(T0 + s))

def local(s):
    return time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(T0 + s))

def item(n, status="In progress", title=None, labels=("story",), pr=None, deps=(), paused=None, state=None):
    title = "[Story] N%d" % n if title is None else title
    db.execute("INSERT INTO items VALUES (?, 'Issue', ?, ?, ?, ?, NULL, NULL, ?, ?, ?, ?)",
               ("I%d" % n, n, title, "https://github.com/acme/widgets/issues/%d" % n, status, json.dumps(list(labels)),
                500 + n if pr else None, pr, "https://github.com/acme/widgets/pull/%d" % (500 + n) if pr else None))
    db.execute("INSERT INTO issues VALUES (?, ?, ?, 'board', ?, ?, ?)",
               (n, title, state or ("completed" if status == "Done" else "open"), status, json.dumps(list(deps)), paused))

def slot(number, issue=None, branch=None, skill="next", role="tester", step="writes tests", reported=-60, state=None):
    branch = "feat/%d" % (issue or number) if branch is None else branch
    marker = {"slot": number, "branch": branch, "since": local(-4000)}
    if issue:
        marker.update(issue=issue, issueKind="story")
    if state:
        marker.update(state=state, pid=4242)
        skill = role = step = reported = None
    else:
        marker.update(skill=skill, role=role, step=step)
        if reported is not None:
            marker["reported"] = local(reported)
    db.execute("INSERT INTO slots VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
               (number, state, 4242 if state else None, branch, marker["since"], issue, "story" if issue else None,
                skill, role, step, marker.get("reported"), json.dumps(marker)))

lines = []

def line(*fields):
    fields = [str(f) for f in fields]
    text = "\t".join(fields)
    lines.append(text)
    db.execute("INSERT INTO record VALUES (?, ?, ?, ?)", (len(lines), fields[0], fields[1], text))

def take(at, s, branch):
    line("take", utc(at), s, branch, "take", "", "", "", utc(at), utc(at), "")

def step(at, s, branch, name, skill, round="", issue=""):
    line("step", utc(at), s, branch, name, skill, "implementer", "", round, "", issue)

def free(at, s, branch, issues=""):
    line("free", utc(at), s, branch, "released", "", "", "", "", "", issues)

def run(at, issues, cost, stepstart=None):
    line("run", utc(at), utc(-90000), 1, "/nightmill:next", issues, "ok", utc(at - 60 if stepstart is None else stepstart),
         60000, cost, 10)

def launch(at, stepstart, s, issue):
    line("launch", utc(at), utc(stepstart), s, "tester", "model-x", 1, "", "", issue, "")

def sync(source, ok=0, failed=None, reason=None, retry=None):
    db.execute("INSERT OR REPLACE INTO sync VALUES (?, ?, ?, ?, ?)",
               (source, None if ok is None else utc(ok), None if failed is None else utc(failed), reason,
                None if retry is None else utc(retry)))

def queue(*numbers):
    db.executemany("INSERT INTO queue VALUES (?, ?)", [(n, p) for p, n in enumerate(numbers, 1)])

def spec_queue(*numbers):
    db.executemany("INSERT INTO spec_queue VALUES (?, ?)", [(n, p) for p, n in enumerate(numbers, 1)])
PY
# fill (Python on standard input): the database holds the rows of the case, both syncs good at the clock's start
fill() {
  local body
  body=$(cat)
  py -c "$FILL"$'\nsync("board"); sync("local")\n'"$body"$'\ndb.commit()' "$db" "$T0" || fail "the case's rows could not be written"
}

# --- reading the page: Python that asserts over $tmp/page.html ---
IFS= read -r -d '' PAGE <<'PY' || true
import html.parser, re, sys, time

class Node:
    def __init__(self, tag, attrs, parent):
        self.tag, self.attrs, self.parent, self.kids = tag, {k: v or "" for k, v in attrs}, parent, []

    def walk(self):
        yield self
        for kid in self.kids:
            if isinstance(kid, Node):
                yield from kid.walk()

VOID = {"br", "hr", "img", "input", "link", "meta", "col", "base", "embed", "source", "area", "wbr"}
BLOCK = {"address", "body", "br", "caption", "dd", "div", "dl", "dt", "footer", "h1", "h2", "h3", "h4", "h5", "h6",
         "header", "li", "main", "nav", "ol", "p", "pre", "section", "table", "tbody", "tfoot", "thead", "tr", "ul",
         "svg", "g", "text", "title"}

class Parser(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = self.at = Node("#root", [], None)

    def handle_starttag(self, tag, attrs):
        node = Node(tag, attrs, self.at)
        self.at.kids.append(node)
        if tag not in VOID:
            self.at = node

    def handle_startendtag(self, tag, attrs):
        self.at.kids.append(Node(tag, attrs, self.at))

    def handle_endtag(self, tag):
        node = self.at
        while node.parent and node.tag != tag:
            node = node.parent
        if node.parent:
            self.at = node.parent

    def handle_data(self, data):
        self.at.kids.append(data)

source = open(sys.argv[1], encoding="utf-8").read()
T0 = int(sys.argv[2])
parser = Parser()
parser.feed(source)
parser.close()
root = parser.root

def raw(node):
    if isinstance(node, str):
        return re.sub(r"[ \t\r\n]+", " ", node)
    if node.tag in ("style", "script", "head"):
        return ""
    inner = "".join(raw(kid) for kid in node.kids)
    if node.tag in ("td", "th"):
        return " " + inner + " "
    return "\n" + inner + "\n" if node.tag in BLOCK else inner

def text(node):
    """The visible lines of a node, blanks collapsed, the empty ones left out."""
    return [line for line in (" ".join(part.split()) for part in raw(node).split("\n")) if line]

def flat(node):
    return " ".join(text(node))

LINES = text(root)
ALL = "\n".join(LINES)

def rows(node=root):
    """Every outermost <tr> or <li>."""
    for kid in node.kids:
        if isinstance(kid, Node):
            if kid.tag in ("tr", "li"):
                yield kid
            elif kid.tag != "svg":
                yield from rows(kid)

def cells(row):
    return [kid for kid in row.kids if isinstance(kid, Node) and kid.tag in ("td", "th")]

def number(n):
    return re.compile(r"#%d(?![0-9])" % n)

def task_rows():
    return [r for r in rows() if len(cells(r)) in (9, 10) and r.tag == "tr" and all(c.tag == "td" or i == 0 for i, c in
                                                                              enumerate(cells(r)))]

def tasks():
    """number -> the nine columns of the task's row, each its lines joined with a blank; marks: the lines."""
    out = {}
    for row in task_rows():
        columns = cells(row)
        found = re.search(r"#([0-9]+)", flat(columns[0]))
        if found:
            out[int(found.group(1))] = dict(zip(("name", "status", "step", "slot", "fix", "check", "cost", "minutes"),
                                               (flat(c) for c in columns[:8])), marks=text(columns[8]))
    return out

def marks(n, word="used up:"):
    if n not in tasks():
        sys.exit("#%d has no row in the task table:\n%s" % (n, ALL[:3000]))
    return [m for m in tasks()[n]["marks"] if m.startswith(word)]

def need(condition, message):
    if not condition:
        sys.exit(str(message))

def has_line(part):
    need(any(part in line for line in LINES), "no line of the page holds '%s':\n%s" % (part, ALL[:3000]))

def want(n, column, value):
    have = tasks()
    need(n in have, "#%d has no row in the task table:\n%s" % (n, ALL[:3000]))
    need(have[n][column] == value, "#%d, %s: '%s', '%s' expected" % (n, column, have[n][column], value))

def entry(pattern):
    """The one row of the queue that the pattern finds."""
    tasklist = task_rows()
    found = [r for r in rows() if r not in tasklist and re.search(pattern, flat(r))]
    need(len(found) == 1, "%d entries match %s, 1 expected:\n%s" % (len(found), pattern, ALL[:3000]))
    return found[0]

def position(row):
    return list(root.walk()).index(row)
PY
# page <case> (Python on standard input): assertions over the loaded page
page() {
  local body
  body=$(cat)
  py -c "$PAGE"$'\n'"$body" "$tmp/page.html" "$T0" > "$tmp/py.out" 2>&1 || fail "$1: $(tail -c 3000 "$tmp/py.out")"
}

fill <<'PY'
item(1, "Approved", title="[Story] One")
PY

# --- criterion 1: the command ---
echo "== serve: refused without a database, with an unknown option or with another file; it creates nothing"
# serve_refused <case> <line or empty> [args]
serve_refused() {
  local label=$1 wanted=$2 before
  shift 2
  before=$(find "$main" -not -path '*/.git/objects*' | sort)
  # shellcheck disable=SC2086
  bounded 15 $PY "$tmp/plugin/companion" serve "$@"
  want_code 2 "$label"
  [ "$(wc -l < "$tmp/out" | tr -d ' ')" = 1 ] || fail "$label: not one line: $(head -c 800 "$tmp/out")"
  [ -z "$wanted" ] || line "$wanted" "$label"
  [ "$(find "$main" -not -path '*/.git/objects*' | sort)" = "$before" ] || fail "$label: a file was created or removed"
}
mv "$db" "$tmp/db.keep"
serve_refused "serve without a database" "serve: there is no database yet; run companion sync first"
[ ! -e "$db" ] || fail "serve without a database: the database was created"
printf 'this is not a database\n' > "$db"
sum=$(cksum < "$db")
serve_refused "serve on a file that is no database" ""
[ "$(cksum < "$db")" = "$sum" ] || fail "serve on a file that is no database: the file was changed"
grep -q '^serve: ' "$tmp/out" || fail "serve on a file that is no database: the line: $(cat "$tmp/out")"
rm -f "$db"
mv "$tmp/db.keep" "$db"
serve_refused "serve with an unknown option" "" --port 8000
sync_run -h; grep -q 'serve' "$tmp/out" || fail "serve: the usage does not name serve: $(cat "$tmp/out")"

echo "== serve: the printed address answers, on 127.0.0.1 only, only GET and HEAD of / and POST of /queue, from a local Host"
serve_start page "$main"
main_pid=$serve_pid main_url=$URL main_port=$PORT
load serve
status_is 200 "HEAD /" / HEAD
status_is 200 "a query string is ignored" "/?add=1"
status_is 200 "Host localhost" / GET "localhost:$PORT"
status_is 403 "a foreign Host" / GET "pages.example.com:$PORT"
status_is 403 "a Host with another port" / GET "127.0.0.1:1"
status_is 404 "another path" /x
# send <method> <path> <body> [Origin] [Host] [Content-Type] [Content-Length]: the status; the headers in $tmp/headers. The
# Origin is the server's own unless given; '-' as Origin, Content-Type or Content-Length leaves that header out, and two
# origins separated by a blank are two headers. A redirect is not followed.
IFS= read -r -d '' SEND <<'PY' || true
import http.client, sys
port, method, path, body, origin, host, ctype, length = sys.argv[1:9]
head, path = sys.argv[9], "/" + path
body = body.encode()
own = "127.0.0.1:%s" % port
c = http.client.HTTPConnection("127.0.0.1", int(port), timeout=60)
try:
    c.putrequest(method, path, skip_host=True, skip_accept_encoding=True)
    c.putheader("Host", host or own)
    if origin != "-":
        for value in (origin or "http://" + (host or own)).split(" "):
            c.putheader("Origin", value)
    if ctype != "-":
        c.putheader("Content-Type", ctype or "application/x-www-form-urlencoded")
    if length != "-":
        c.putheader("Content-Length", length or str(len(body)))
    # with a length that was made up, no body follows: the header alone has to be answered
    c.endheaders(body if not length else None)
    answer = c.getresponse()
    open(head, "w").write("".join("%s: %s\n" % (k.lower(), v) for k, v in answer.getheaders()))
    print(answer.status)
except (OSError, http.client.HTTPException) as e:
    print("no answer: %s" % e)
PY
send() {
  : > "$tmp/headers"
  # the path goes without its slash, which Git Bash would turn into a Windows path
  py -c "$SEND" "$PORT" "$1" "${2#/}" "$3" "${4-}" "${5-}" "${6-}" "${7-}" "$tmp/headers" | tr -d '\r'
}
sum=$(cksum < "$db")
got=$(send POST / "change=remove+1")
[ "$got" = 405 ] || fail "POST of /: status $got, 405 expected"
status_is 404 "GET of /queue" /queue
status_is 404 "HEAD of /queue" /queue HEAD
[ "$(cksum < "$db")" = "$sum" ] || fail "POST: the database changed"
py - "$PORT" <<'PY' || fail "serve: the socket answers on another address than 127.0.0.1"
import socket, sys
port = int(sys.argv[1])
others = ["::1", "127.0.0.2"]
probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
try:
    probe.connect(("192.0.2.1", 9))  # no packet is sent: it only tells this machine's own address
    others.append(probe.getsockname()[0])
except OSError:
    pass
for address in others:
    if address.startswith("127.0.0.1"):
        continue
    try:
        socket.create_connection((address, port), 2).close()
    except OSError:
        continue
    sys.exit("answers on " + address)
PY

echo "== serve: from a linked worktree, on a port of its own, until Ctrl-C (exit 130)"
serve_start linked "$tmp/linked"
[ "$PORT" != "$main_port" ] || fail "serve: two servers share the port $PORT"
load "linked worktree"
if [ -z "$windows" ]; then
  kill -INT "$serve_pid"
  for _ in $(seq 1 50); do kill -0 "$serve_pid" 2>/dev/null || break; sleep 0.2; done
  ! kill -0 "$serve_pid" 2>/dev/null || fail "serve: Ctrl-C does not end it"
  wait "$serve_pid"; code=$?
  [ "$code" = 130 ] || fail "serve: exit $code after Ctrl-C, 130 expected: $(cat "$tmp/linked.serve.err")"
else
  serve_stop "$serve_pid"
fi
URL=$main_url PORT=$main_port

# --- criterion 2: the graph ---
echo "== page graph: the open issues and what they depend on, with status, arrows and columns"
sync_run; want_code 0 "graph: the sync"
q "DELETE FROM queue" >/dev/null
load graph
cp "$tmp/page.html" "$tmp/graph.html"
load "graph, again"
cmp -s "$tmp/page.html" "$tmp/graph.html" || fail "graph: two loads of the same data give other bytes"
page graph <<'PY'
svgs = [n for n in root.walk() if n.tag == "svg"]
need(len(svgs) == 1, "%d <svg> elements, 1 expected" % len(svgs))
svg = svgs[0]

def inside(node, tags):
    while node:
        if node.tag in tags:
            return True
        node = node.parent
    return False

def offset(node):
    x = y = 0.0
    while node:
        found = re.search(r"translate\(\s*(-?[0-9.]+)(?:[ ,]+(-?[0-9.]+))?", node.attrs.get("transform", ""))
        if found:
            x, y = x + float(found.group(1)), y + float(found.group(2) or 0)
        node = node.parent
    return x, y

def inner(node):
    return "".join(inner(k) if isinstance(k, Node) else k for k in node.kids)

nodes, groups = {}, []
for g in svg.walk():
    titles = [k for k in g.kids if isinstance(k, Node) and k.tag == "title"]
    rects = [k for k in g.walk() if k.tag == "rect"]
    if g.tag != "g" or not titles or not rects:
        continue
    label = " ".join(" ".join(inner(k).split()) for k in g.walk() if k.tag == "text")
    found = re.search(r"#([0-9]+)", label)
    need(found, "a node shows no #<n>: " + label)
    n = int(found.group(1))
    need(n not in nodes, "#%d is drawn twice" % n)
    x, y = offset(rects[0])
    x, y = x + float(rects[0].attrs.get("x", 0)), y + float(rects[0].attrs.get("y", 0))
    nodes[n] = {"title": inner(titles[0]).strip(), "text": label, "x": x, "y": y,
                "box": (x, y, x + float(rects[0].attrs["width"]), y + float(rects[0].attrs["height"]))}
    groups.append(g)

drawn = set(nodes) - {23}  # a dependency of a dependency that is off the board: the spec leaves it open
need(drawn == {1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22},
     "the nodes are %s: every open issue on the board and what one depends on, not the done #7" % sorted(nodes))
for n, status in {1: "Approved", 4: "Ready", 8: "Done", 9: "Spec review", 10: "In progress", 12: "Review",
                  14: "Backlog", 20: "not on the board", 21: "not on the board", 22: "no such issue"}.items():
    need(status in nodes[n]["text"], "the node of #%d does not show '%s': %s" % (n, status, nodes[n]["text"]))
need(re.search(r"\bepic\b", nodes[10]["text"]), "the epic's node does not say 'epic': " + nodes[10]["text"])
need(nodes[1]["title"] == "[Story] One", "the <title> of #1: " + nodes[1]["title"])
long = "[Story] Two, with a title that is far longer than a node of the graph holds"
need(nodes[2]["title"] == long, "the <title> of #2 is not its full title: " + nodes[2]["title"])
need(long[:27] in nodes[2]["text"] and "\u2026" in nodes[2]["text"] and long[:40] not in nodes[2]["text"],
     "the node of #2 does not cut its title to 28 characters: " + nodes[2]["text"])

css = []
for style in (n for n in root.walk() if n.tag == "style"):
    for selectors, body in re.findall(r"([^{}]+)\{([^{}]*)\}", inner(style)):
        for selector in selectors.split(","):
            last = selector.split()[-1] if selector.split() else ""
            css.append((last, dict((k.strip(), v.strip()) for k, v in
                                   (d.split(":", 1) for d in body.split(";") if ":" in d))))

def prop(node, name):
    while node and node.tag != "#root":
        inline = dict((k.strip(), v.strip()) for k, v in
                      (d.split(":", 1) for d in node.attrs.get("style", "").split(";") if ":" in d))
        if name in inline:
            return inline[name]
        classes = set(node.attrs.get("class", "").split())
        value = None
        for selector, declared in css:
            tag, _, rest = selector.partition(".")
            if (not tag or tag == node.tag) and (not rest or set(rest.split(".")) <= classes) and (tag or rest):
                value = declared.get(name, value)
        if value is not None:
            return value
        if name in node.attrs:
            return node.attrs[name]
        node = node.parent
    return None

def ends(node):
    if node.tag == "line":
        a = [float(node.attrs[k]) for k in ("x1", "y1", "x2", "y2")]
    else:
        a = [float(v) for v in re.findall(r"-?[0-9]+(?:\.[0-9]+)?", node.attrs.get("d") or node.attrs.get("points", ""))]
    if len(a) < 4:
        return None
    x, y = offset(node)
    return (a[0] + x, a[1] + y), (a[-2] + x, a[-1] + y)

def nearest(point):
    def distance(n):
        x0, y0, x1, y1 = nodes[n]["box"]
        return max(x0 - point[0], 0, point[0] - x1) + max(y0 - point[1], 0, point[1] - y1)
    best = min(nodes, key=distance)
    return best if distance(best) <= 30 else None

arrows = {}
for node in svg.walk():
    if node.tag in ("line", "path", "polyline") and not inside(node, ("defs", "marker")) and not any(
            node in list(g.walk()) for g in groups):
        points = ends(node)
        if points:
            a, b = nearest(points[0]), nearest(points[1])
            if a is not None and b is not None and a != b:
                arrows[a, b] = node
wanted = {(1, 2), (1, 15), (20, 3), (21, 4), (22, 4), (8, 9), (12, 13), (6, 5), (5, 6)}
have = {(a, b) for a, b in arrows if 23 not in (a, b)}
need(have == wanted, "the arrows are %s, %s expected (from the dependency to the one that waits)"
     % (sorted(have), sorted(wanted)))

def red(colour):
    colour = (colour or "").strip().lower()
    if colour in ("red", "crimson", "firebrick", "darkred"):
        return True
    if re.fullmatch(r"#[0-9a-f]{3}", colour):
        colour = "#" + "".join(c * 2 for c in colour[1:])
    if not re.fullmatch(r"#[0-9a-f]{6}", colour):
        return False
    r, g, b = (int(colour[i:i + 2], 16) for i in (1, 3, 5))
    return r >= 0x90 and g <= 0x70 and b <= 0x70

for (a, b), node in arrows.items():
    if 23 in (a, b):
        continue
    dashed = prop(node, "stroke-dasharray") not in (None, "none", "0")
    need(dashed == (a in (8, 20)), "the arrow %d -> %d: %s while #%d is %s" % (a, b, "dashed" if dashed else "solid", a,
                                                                              "done" if a in (8, 20) else "open"))
    need(red(prop(node, "stroke")) == (a in (5, 6) and b in (5, 6)),
         "the arrow %d -> %d has the colour %s; only an arrow of the circle is red" % (a, b, prop(node, "stroke")))
need(ALL.count("#5 > #6 > #5") >= 2, "no line under the graph gives the path of the circle")

for a, b in ((1, 2), (1, 15), (20, 3), (21, 4), (22, 4), (8, 9), (12, 13), (6, 5)):
    need(nodes[a]["x"] < nodes[b]["x"], "#%d does not stand in a column left of #%d" % (a, b))
need(nodes[2]["x"] == nodes[15]["x"] and nodes[1]["x"] == nodes[20]["x"] == nodes[22]["x"], "the columns of the fork")
need(nodes[2]["y"] < nodes[15]["y"], "a column is not ordered by number")
alone = [10, 11, 14, 16, 17]
low = max(nodes[n]["y"] for n in nodes if n not in alone)
need(all(nodes[n]["y"] > low for n in alone), "the issues without an arrow do not stand below the others")
need(len({nodes[n]["y"] for n in alone[:4]}) == 1 and nodes[17]["y"] > nodes[10]["y"],
     "the issues without an arrow do not stand four in a row")
need([nodes[n]["x"] for n in alone[:4]] == sorted({nodes[n]["x"] for n in alone[:4]}), "that row is not by number")
PY

echo "== page: its waits-for text is the one of the scripts"
py - "$tmp/page.html" "$tmp/deps.tsv" "$T0" <<PY > "$tmp/py.out" 2>&1 || fail "same text as the scripts: $(tail -c 2000 "$tmp/py.out")"
import sys
script = dict(line.rstrip("\n").split("\t", 1) for line in open(sys.argv[2], encoding="utf-8"))
sys.argv = [sys.argv[0], sys.argv[1], sys.argv[3]]
$PAGE
for n in (1, 2, 3, 4, 5, 6, 9, 11, 13, 15):
    need(n in tasks(), "#%d has no row in the task table" % n)
    theirs = script.get(str(n))
    wanted = [theirs[len("#%d " % n):]] if theirs else []
    need(marks(n, "waits for") == wanted, "#%d: the page says %s, deps_read %s" % (n, marks(n, "waits for"), wanted))
for n in (7, 8, 10, 14, 16, 17):
    need(n not in tasks(), "#%d is done, an epic or at Backlog and has a row in the task table" % n)
PY

# --- criterion 3: the queue ---
echo "== page queue: in order, each entry with in work, the reason it would be skipped or can start"
queue_rows() {
  fill <<'PY'
item(51, "Approved", title="[Story] Quartz")
item(52, "In progress", title="[Story] Basalt")
item(53, "Approved", title="[Epic] Granite", labels=("epic",))
item(54, "Ready", title="[Story] Marble", deps=(57,))
item(55, "Approved", title="[Bug] Slate", labels=("bug",))
item(56, "Approved", title="[Story] Flint", deps=(57,))
item(57, "Approved", title="[Story] Gneiss")
item(58, "Approved", title="[Story] Pumice", deps=(59,))
item(59, "Approved", title="[Story] Shale", deps=(58,))
item(60, "Approved", title="[Story] Chalk", paused=53)
item(61, "Approved", title="[Story] Obsidian")
item(62, "Ready", title="[Bug] Jasper", labels=("bug",))
slot(1, 52)
run(-500, "61", "30")
queue(62, 56, 51, 99, 53, 54, 55, 52, 58, 60, 61)
PY
}
queue_rows
load queue
page queue <<'PY'
NOT = "would be skipped: "
ENTRIES = [
    (r"Jasper", "#62", "Ready", "can start"),
    (r"Flint", "#56", "Approved", NOT + "waits for #57 (Approved)"),
    (r"Quartz", "#51", "Approved", "can start"),
    (r"#99(?![0-9])", "#99", "", NOT + "is not on the board"),
    (r"Granite", "#53", "Approved", NOT + "is an epic"),
    (r"Marble", "#54", "Ready", NOT + "is at Ready, not Approved"),
    (r"Slate", "#55", "Approved", NOT + "is at Approved, not Ready"),
    (r"Basalt", "#52", "In progress", "in work in slot 1"),
    (r"Pumice", "#58", "Approved", NOT + "waits for #59 (Approved); circle of dependencies: #58 > #59 > #58"),
    (r"Chalk", "#60", "Approved", NOT + "not started: paused: epic #53 has the label paused"),
    (r"Obsidian", "#61", "Approved", NOT + "blocked: limit: #61 has spent $30.00 in headless runs; "
     "the limit is $25.00 (limits.costPerIssueUsd)"),
]
has_line("Implementation queue")
last = -1
for title, n, status, reason in ENTRIES:
    row = entry(title)
    said = flat(row)
    need(n in said and status in said and reason in said, "the entry %s: '%s' lacks '%s' or '%s'" % (n, said, status, reason))
    if reason == "can start":
        need("would be skipped" not in said and "in work" not in said, "the entry %s can start: %s" % (n, said))
    need(position(row) > last, "the entry %s is not in the order of the queue" % n)
    last = position(row)
need("limits.paused" not in ALL, "the project is not paused and the page says so")
PY
cfg '"limits": { "paused": true }'
load "queue, paused"
page "queue, paused" <<'PY'
has_line("The project is paused (limits.paused): the driver starts nothing.")
PY
cfg
q "DELETE FROM queue" >/dev/null
load "queue, empty"
page "queue, empty" <<'PY'
has_line("The implementation queue is empty; the driver picks by priority.")
PY
q "DROP TABLE queue" >/dev/null
load "queue, no table"
page "queue, no table" <<'PY'
has_line("The implementation queue is empty; the driver picks by priority.")
PY
is "SELECT count(*) FROM sqlite_master WHERE name = 'queue'" "0" "queue, no table: a load of the page created it"

echo "== page: before the dependencies are copied it never says that nothing is waited for"
q "CREATE TABLE queue (issue INTEGER PRIMARY KEY, position INTEGER NOT NULL)" >/dev/null
for case in "without the table issues" "with an empty table issues"; do
  queue_rows
  q "UPDATE items SET labels = '[\"story\", \"blocked\"]' WHERE number = 57" >/dev/null
  q "UPDATE items SET status = 'Review' WHERE number = 59" >/dev/null
  if [ "$case" = "without the table issues" ]; then q "DROP TABLE issues" >/dev/null; else q "DELETE FROM issues" >/dev/null; fi
  load "$case"
  page "$case" <<'PY'
said = "The dependencies were not copied yet; run companion sync."
need(LINES.count(said) == 3, "the line stands %d times, 3 expected (queue, tasks, graph):\n%s" % (LINES.count(said), ALL[:3000]))
need(set(tasks()) == {51, 52, 54, 55, 56, 57, 58, 59, 60, 61, 62}, "the tasks are %s" % sorted(tasks()))
unknown = "not known: the dependencies were not copied yet"
for title, reason in ((r"Marble", "would be skipped: is at Ready, not Approved"), (r"Obsidian", "would be skipped: blocked: limit: #61"),
                      (r"Basalt", "in work in slot 1"), (r"Flint", unknown), (r"Chalk", unknown), (r"Quartz", unknown)):
    need(reason in flat(entry(title)), "the entry %s: '%s' lacks '%s'" % (title, flat(entry(title)), reason))
# the texts of the two queues (iteration 149, decisions 2 and 4) hold both phrases and say nothing about an issue's
# dependencies; everything else on the page is still searched
rest = ALL
for fixed in ("The driver takes the first issue of the implementation queue that can start, and a story of the spec queue only "
              "when there is none.", "No story waits for approval.", "What it waits for"):
    rest = rest.replace(fixed, "")
need("can start" not in rest, "the page says 'can start'")
need("waits for" not in rest, "the page says 'waits for'")
need(marks(61) == ["used up: budget, $30.00 of $25.00 (limits.costPerIssueUsd)"], "#61: %s" % tasks()[61]["marks"])
need("stopped: the label blocked is set; the record does not say why, the issue's comments may" in tasks()[57]["marks"], "#57: %s" % tasks()[57]["marks"])
PY
done
sync_run; want_code 0 "copied again: the sync"
q "DELETE FROM queue" >/dev/null
q "INSERT INTO queue (issue, position) VALUES (1, 1), (2, 2)" >/dev/null
load "copied again"
page "copied again" <<'PY'
need("were not copied" not in ALL, "the line stays after a sync")
need("can start" in flat(entry(r"\[Story\] One")), "#1: " + flat(entry(r"\[Story\] One")))
need("waits for #1 (Approved)" in flat(entry(r"\[Story\] Two")), "#2: " + flat(entry(r"\[Story\] Two")))
PY

# --- criterion 4: the tasks ---
echo "== page tasks: stage, slot and agent, fix and check rounds, cost and minutes"
fill <<'PY'
# 31: a spec stage, then two takes of the code stage; a review with 0 after a fix round starts the count again
item(31, "In progress", title="[Story] Rounds"); item(32, "In progress", title="[Story] Old lines")
take(-30000, 2, "spec/31")
step(-29990, 2, "spec/31", "spec-review", "spec", 0, 31)
step(-29980, 2, "spec/31", "fix-round-3", "spec", 3, 31)
step(-29970, 2, "spec/31", "check-fix-2", "spec", "check-2", 31)
free(-29000, 2, "spec/31", "31")
take(-20000, 1, "feat/31-a")
step(-19990, 1, "feat/31-a", "code-review", "next", 0, 31)
step(-19980, 1, "feat/31-a", "check-fix-3", "next", "check-3", 31)
free(-19000, 1, "feat/31-a", "31")
take(-10000, 1, "feat/31")
step(-9990, 1, "feat/31", "code-review", "next", 0, 31)
step(-9980, 1, "feat/31", "fix-round-3", "next", 3, 31)
step(-9970, 1, "feat/31", "check-fix-1", "next", "check-1", 31)
free(-9000, 1, "feat/31", "31")
take(-2520, 1, "feat/31")
step(-2500, 1, "feat/31", "fix-round-3", "next", 3, 31)
step(-2400, 1, "feat/31", "code-review", "next", 0, 31)
step(-2300, 1, "feat/31", "fix-round-1", "next", 1, 31)
step(-2200, 1, "feat/31", "dispute-2", "next", 2, 31)
slot(1, 31, reported=-1800)
run(-500, "31,32", "3.00", stepstart=-40000); run(-400, "31", "2.00", stepstart=-40000)
# 32: lines from before field 9, in a take that was freed after ten minutes
take(-7200, 2, "feat/32")
step(-7190, 2, "feat/32", "code-review", "next")
step(-7180, 2, "feat/32", "fix-round-1", "next")
step(-7170, 2, "feat/32", "fix-round-2", "next")
step(-7160, 2, "feat/32", "code-review", "next")
free(-6600, 2, "feat/32", "32")
# 33: an extra round the maintainer allowed
item(33, "Review")
take(-20000, 3, "feat/33")
step(-19990, 3, "feat/33", "test-finding-4", "next", 4, 33)
free(-19000, 3, "feat/33", "33")
# 34: Approved after a spec stage with rounds
item(34, "Approved")
take(-30000, 4, "spec/34")
step(-29990, 4, "spec/34", "fix-round-2", "spec", 2, 34)
step(-29980, 4, "spec/34", "check-fix-1", "spec", "check-1", 34)
free(-29000, 4, "spec/34", "34")
item(36, "Ready")
# the agents: at the threshold of 30 minutes, one minute past it, without a report, a take in progress
item(37, "In progress"); slot(2, 37, reported=-1860, step="implements", role="implementer")
item(38, "In progress"); slot(3, 38, reported=None)
item(39, "Approved"); slot(4, 39, state="taking")
# a slot without an issue: of no task, and of the task its open take names
slot(5, branch="loose/branch", step="looks around", reported=-60)
item(40, "In progress"); slot(6, branch="feat/forty")
take(-600, 6, "feat/forty")
step(-590, 6, "feat/forty", "implement", "next", "", 40)
# at Backlog, but a slot works on it
item(41, "Backlog"); slot(7, 41)
# a later step of the driver than the claim, from a launch and from a run line
item(42, "In progress"); slot(8, 42)
take(-6000, 8, "feat/42")
step(-5990, 8, "feat/42", "implement", "next", "", 42)
launch(-1190, -1200, 8, 42)
item(43, "In progress"); slot(9, 43)
take(-6000, 9, "feat/43")
step(-5990, 9, "feat/43", "implement", "next", "", 43)
run(-100, "43", "1.00", stepstart=-900)
item(44, "Done"); item(45, "Backlog"); item(46, "Approved", labels=("epic",))
PY
load tasks
cp "$tmp/page.html" "$tmp/tasks.html"
page tasks <<'PY'
have = tasks()
need(set(have) == {31, 32, 33, 34, 36, 37, 38, 39, 40, 41, 42, 43}, "the tasks are %s" % sorted(have))
need("#31" in have[31]["name"] and "[Story] Rounds" in have[31]["name"], "#31: " + have[31]["name"])
for n, column, value in (
        (31, "status", "In progress"), (31, "step", "next/tester: writes tests"), (31, "fix", "2 of 3"),
        (31, "check", "1 of 3"), (31, "cost", "$3.50 of $25.00"), (31, "minutes", "42 of 180"),
        (32, "step", "-"), (32, "fix", "2 of 3"), (32, "check", "0 of 3"), (32, "cost", "$1.50 of $25.00"),
        (32, "minutes", "10 of 180"),
        (33, "fix", "4 of 3"),
        (34, "fix", "-"), (34, "check", "-"), (34, "minutes", "-"),
        (36, "step", "-"), (36, "fix", "-"), (36, "check", "-"), (36, "cost", "$0.00 of $25.00"), (36, "minutes", "-"),
        (37, "step", "next/implementer: implements"), (39, "step", "taking"),
        (42, "minutes", "20 of 180"), (43, "minutes", "15 of 180")):
    want(n, column, value)
for n, slot_number, agent in ((31, 1, "running"), (37, 2, "stalled"), (38, 3, "unknown"), (39, 4, "unknown"),
                              (40, 6, "running"), (41, 7, "running")):
    cell = have[n]["slot"]
    need(re.search(r"\b%d\b" % slot_number, cell) and agent in cell, "#%d, slot and agent: '%s', slot %d %s expected"
         % (n, cell, slot_number, agent))
need(not re.search("running|stalled|unknown", have[36]["slot"]), "#36 has no slot: " + have[36]["slot"])
loose = entry(r"loose/branch")
need(all(word in flat(loose) for word in ("next/tester: looks around", "running")) and re.search(r"\b5\b", flat(loose)),
     "the slot without an issue: " + flat(loose))
need(position(loose) > position(task_rows()[-1]), "the slot without a task does not stand below the table")
PY

echo "== page tasks: the cost and the minutes are the ones of the gate"
mkdir -p "$slots"
fill <<'PY'
item(1, "In progress", title="[Story] One")
take(-6000, 1, "feat/1")
step(-5000, 1, "feat/1", "code-review", "next", 0, 1)
step(-3000, 1, "feat/1", "stopped", "next", "", 1)
step(-2000, 1, "feat/1", "implement", "next", "", 1)
run(-6500, "1,2", "5.00", stepstart=-7000)
slot(1, 1)
PY
q "SELECT text FROM record ORDER BY line" > "$slots/ledger.tsv"
# gate_run: scripts/gate.sh for #1 in slot 1, at the page's clock and on the same record
gate_run() { (cd "$main" && PATH="$tmp/bin:$PATH" bash "$here/scripts/gate.sh" --issue 1 --slot 1) > "$tmp/out" 2> "$tmp/gate.err"; code=$?; }
gate_run
want_code 0 "same numbers as the gate"
line 'gate: spent on #1: $2.50 of $25.00' "same numbers as the gate"
load "same numbers"
page "same numbers: the cost" <<'PY'
want(1, "cost", "$2.50 of $25.00")
PY
cfg '"limits": { "minutesPerIssue": 10 }'
gate_run
want_code 3 "same numbers as the gate: the limit"
minutes=$(sed -n 's/.*worked on for \([0-9]*\) minutes.*/\1/p' "$tmp/out")
[ "$minutes" = 83 ] || fail "same numbers as the gate: the gate says $(cat "$tmp/out"), 83 minutes expected"
load "same numbers, limit"
page "same numbers: the minutes" <<'PY'
want(1, "minutes", "83 of 10")
need(marks(1) == ["used up: time, 83 of 10 minutes (limits.minutesPerIssue)"], "#1: %s" % tasks()[1]["marks"])
PY
cfg
rm -rf "$slots"

# --- criterion 5: the marks ---
echo "== page marks: each limit one below and exactly at it, the label blocked and a merged pull request"
used_rows() {
  fill <<'PY'
def rounds(n, fix, check, last="implement", pr=None, labels=("story",)):
    item(n, "In progress", labels=labels, pr=pr)
    take(-9000, n, "feat/%d" % n)
    step(-8990, n, "feat/%d" % n, "code-review", "next", 0, n)
    if fix:
        step(-8980, n, "feat/%d" % n, "fix-round-%d" % fix, "next", fix, n)
    if check:
        step(-8970, n, "feat/%d" % n, "check-fix-%d" % check, "next", "check-%d" % check, n)
    step(-8960, n, "feat/%d" % n, last, "next", "", n)
    free(-8900, n, "feat/%d" % n, str(n))

rounds(71, 2, 2)
rounds(72, 3, 3)
rounds(73, 0, 0); run(-100, "73", "24.99")
rounds(74, 0, 0); run(-90, "74", "25.00")
for n, claim in ((75, -179 * 60), (76, -180 * 60)):
    item(n, "In progress"); slot(n, n); take(claim, n, "feat/%d" % n); step(claim + 10, n, "feat/%d" % n, "implement", "next", "", n)
rounds(77, 0, 0, labels=("story", "blocked"))
rounds(78, 3, 3, pr="merged")
rounds(79, 0, 0)
rounds(80, 0, 0, last="handed-over")
item(81, "Approved", labels=("story", "blocked"))
PY
}
used_rows
load "used up"
page "used up" <<'PY'
FIX = "used up: fix rounds, 3 of 3 (review.maxFixRounds)"
CHECK = "used up: check rounds, 3 of 3 (review.maxFixRounds)"
for n, wanted in ((71, []), (72, [FIX, CHECK]), (73, []), (74, ["used up: budget, $25.00 of $25.00 (limits.costPerIssueUsd)"]),
                  (75, []), (76, ["used up: time, 180 of 180 minutes (limits.minutesPerIssue)"]), (77, []), (78, []),
                  (79, []), (80, []), (81, [])):
    got = sorted(marks(n))
    need(got == sorted(wanted), "#%d: %s, %s expected" % (n, got, wanted))
for n in (77, 81):
    need("stopped: the label blocked is set; the record does not say why, the issue's comments may" in tasks()[n]["marks"], "#%d: %s" % (n, tasks()[n]["marks"]))
need(not marks(72, "stopped:"), "#72 has no label blocked: %s" % tasks()[72]["marks"])
want(72, "fix", "3 of 3"); want(78, "fix", "3 of 3"); want(75, "minutes", "179 of 180")
PY
cfg '"review": { "maxFixRounds": 0 }'
load "no fix round allowed"
page "no fix round allowed" <<'PY'
want(79, "check", "0 of 0"); want(80, "check", "0 of 0")
need(not any("check rounds" in m for m in marks(79)), "#79: check rounds marked before the hand-over: %s" % marks(79))
need("used up: check rounds, 0 of 0 (review.maxFixRounds)" in marks(80), "#80, handed over: %s" % marks(80))
need(not marks(81), "#81 has no round yet, and '-' is never used up: %s" % marks(81))
PY
# refused_limit <key> <configuration members> <column>: ? as the limit, no mark for it, one line that names the key
refused_limit() {
  cfg "$2"
  load "refused $1: $2"
  export KEY=$1 COLUMN=$3
  page "refused $1: $2" <<'PY'
import os
key, column = os.environ["KEY"], os.environ["COLUMN"]
word = {"review.maxFixRounds": "rounds", "limits.costPerIssueUsd": "budget", "limits.minutesPerIssue": "time"}[key]
for n, row in tasks().items():
    need(not any(word in m for m in marks(n)), "#%d is marked with a refused limit: %s" % (n, row["marks"]))
n, names = {"fix": (72, ("fix", "check")), "cost": (74, ("cost",)), "minutes": (76, ("minutes",))}[column]
for name in names:
    need(tasks()[n][name].endswith("?"), "#%d, %s: '%s' does not show ? as the limit" % (n, name, tasks()[n][name]))
need([l for l in LINES if key in l and not l.startswith("used up:")], "no line above the table names %s:\n%s" % (key, ALL[:3000]))
PY
}
for bad in -1 1.5 '"3"' null; do
  refused_limit review.maxFixRounds "\"review\": { \"maxFixRounds\": $bad }" fix
done
refused_limit limits.costPerIssueUsd '"limits": { "costPerIssueUsd": 0 }' cost
refused_limit limits.minutesPerIssue '"limits": { "minutesPerIssue": "180" }' minutes
cfg

echo "== page marks: a task that was stopped at the time limit and freed keeps its minutes and its mark"
# stopped_rows <status> <minutes at the stop> <Python for more rows>
stopped_rows() {
  fill <<PY
item(35, "$1")
take(-20000, 1, "spec/35")
step(-19940, 1, "spec/35", "spec-review", "spec", 0, 35)
step(-20000 + $2 * 60, 1, "spec/35", "stopped", "spec", "", 35)
free(-20000 + 200 * 60, 1, "spec/35")
$3
PY
}
stopped_rows Spec 180 ""
load "stopped at the limit"
page "stopped at the limit" <<'PY'
want(35, "minutes", "180 of 180")
need(marks(35) == ["used up: time, 180 of 180 minutes (limits.minutesPerIssue)"], "#35: %s" % tasks()[35]["marks"])
PY
clock $((T0 + 500000))
q "UPDATE sync SET ok_at = '$(stamp $((T0 + 500000)))'" >/dev/null
load "stopped at the limit, later"
page "stopped at the limit, later" <<'PY'
want(35, "minutes", "180 of 180")
need(marks(35) == ["used up: time, 180 of 180 minutes (limits.minutesPerIssue)"], "#35: %s" % tasks()[35]["marks"])
PY
clock $T0
stopped_rows Spec 179 ""
load "one minute below"
page "one minute below" <<'PY'
want(35, "minutes", "179 of 180")
need(not marks(35), "#35: %s" % tasks()[35]["marks"])
PY
stopped_rows Spec 180 'run(-50, "35", "1.00", stepstart=-100)'
load "a later driver step"
page "a later driver step does not change a closed take" <<'PY'
want(35, "minutes", "180 of 180")
PY
stopped_rows Spec 180 'take(-600, 2, "spec/35"); slot(2, 35, skill="spec"); step(-590, 2, "spec/35", "spec-review", "spec", 0, 35)'
load "a new take"
page "a new open take counts from its own claim" <<'PY'
want(35, "minutes", "10 of 180")
need(not marks(35), "#35: %s" % tasks()[35]["marks"])
PY
for status in Approved "In progress"; do
  stopped_rows "$status" 180 ""
  load "stopped, now $status"
  page "stopped at Spec, now at $status without a take of next" <<'PY'
want(35, "minutes", "-")
need(not marks(35), "#35: %s" % tasks()[35]["marks"])
PY
done

# --- criterion 6: the syncs ---
echo "== page syncs: never, good, failed after and before the last good one, and a rate limit"
sync_rows() { # sync_rows <Python>: one task with a slot, and the sync rows of the case
  fill <<PY
item(81, "In progress"); slot(1, 81, reported=-600)
take(-2520, 1, "feat/81"); step(-2500, 1, "feat/81", "implement", "next", "", 81)
$1
PY
}
clock $((T0 + 90))
sync_rows ""
load "syncs, good"
page "syncs, good" <<'PY'
good = [l for l in LINES if re.search(r"last sync 2027-01-15 08:00:00 UTC \(.+ ago\)", l)]
need(len(good) == 2 and sum(l.startswith("Board: last sync ") for l in good) == 1,
     "one line for the board and one for the local files: %s" % (good or ALL[:2000]))
need("The last sync failed" not in ALL, "no sync failed")
PY
sync_rows 'db.execute("DELETE FROM sync WHERE source = ?", ("board",))'
load "syncs, never"
page "syncs, never" <<'PY'
has_line("Board: never synced")
PY
sync_rows 'sync("board", ok=0, failed=60, reason="gh: could not connect")'
load "syncs, failed later"
page "syncs, failed later" <<'PY'
has_line("Board: last sync 2027-01-15 08:00:00 UTC")
has_line("The last sync failed at 2027-01-15 08:01:00 UTC: gh: could not connect")
need("GitHub is asked again" not in ALL, "there is no retry time")
PY
sync_rows 'sync("board", ok=None, failed=60, reason="gh: could not connect")'
load "syncs, never good"
page "syncs, failed and never good" <<'PY'
has_line("Board: never synced")
has_line("The last sync failed at 2027-01-15 08:01:00 UTC: gh: could not connect")
PY
sync_rows 'sync("board", ok=0, failed=-60, reason="gh: could not connect")'
load "syncs, failed earlier"
page "syncs, failed before the last good one" <<'PY'
need("The last sync failed" not in ALL, "a failure before the last good sync is shown")
PY
sync_rows 'sync("board", ok=0, failed=60, reason="GitHub rate limit exceeded", retry=1600)'
load "syncs, rate limit"
page "syncs, rate limit" <<'PY'
has_line("The last sync failed at 2027-01-15 08:01:00 UTC: GitHub rate limit exceeded; GitHub is asked again after 2027-01-15 08:26:40 UTC")
PY
clock $((T0 + 500000))
load "syncs, rate limit over"
page "syncs, the rate limit is over and only the clock moved" <<'PY'
need("GitHub is asked again" not in ALL, "a retry time in the past is shown")
want(81, "minutes", "42 of 180")
need("running" in tasks()[81]["slot"], "only the clock moved and the agent is " + tasks()[81]["slot"])
PY
clock $T0

# --- criterion 7: no GitHub call ---
echo "== page: a load makes no GitHub call, changes no file, needs no gh and does not wait for a sync"
sync_rows ""
: > "$GH_LOG"
sum=$(cksum < "$db")
for i in 1 2 3 4 5 6 7 8 9 10; do load "load $i"; done
[ ! -s "$GH_LOG" ] || fail "no call: gh was called: $(cat "$GH_LOG")"
[ "$(cksum < "$db")" = "$sum" ] || fail "no call: the database changed"
page "the page reloads itself" <<'PY'
refresh = [n for n in root.walk() if n.tag == "meta" and n.attrs.get("http-equiv", "").lower() == "refresh"]
need(len(refresh) == 1 and refresh[0].attrs.get("content") == "30", "no <meta http-equiv=\"refresh\" content=\"30\">")
PY
rm -f "$tmp/held3" "$tmp/release3"
# shellcheck disable=SC2086
$PY -c "$HOLD" "$db.sync-lock" "$tmp/held3" "$tmp/release3" &
holder=$!
bg_pids="$bg_pids $holder"
for _ in $(seq 1 100); do [ -e "$tmp/held3" ] && break; sleep 0.1; done
[ -e "$tmp/held3" ] || fail "no call: the test could not take the sync lock"
load "beside a sync"
: > "$tmp/release3"
wait "$holder" 2>/dev/null
if [ -z "$windows" ]; then
  mkdir -p "$tmp/nogh"
  ln -s "$(command -v git)" "$tmp/nogh/git"
  serve_start nogh "$main" "$tmp/nogh"
  load "no gh on the PATH"
  serve_stop "$serve_pid"
  URL=$main_url PORT=$main_port
fi

# --- criterion 8: text is text ---
echo "== page text: what comes from issues, markers, the record and errors is escaped"
fill <<'PY'
EVIL = '<script>alert(1)</script> "><img onerror=x> </title> &amp; a\x01b\u202ec\''
item(91, "In progress", title=EVIL, labels=("story", EVIL))
item(92, "Approved", title="[Story] Plain", deps=(91,))
item(93, "Approved", title=EVIL)
slot(1, 91, branch="feat/<script>b", step='"><img onerror=s>', skill="next", role="tester")
slot(2, branch='</title><script>loose</script>', step="</title>&amp;")
take(-600, 1, "feat/<script>b"); step(-590, 1, "feat/<script>b", "</title><script>", "next", "", 91)
sync("board", ok=0, failed=60, reason="<script>why</script> &amp; \x01\u202e")
queue(91, 92)
PY
load text
page text <<'PY'
ALLOWED = {"#root", "html", "head", "meta", "title", "style", "body", "header", "main", "footer", "section", "div", "span",
           "h1", "h2", "h3", "h4", "p", "br", "hr", "b", "strong", "em", "i", "code", "small", "pre", "abbr", "time", "ul",
           "ol", "li", "dl", "dt", "dd", "table", "caption", "colgroup", "col", "thead", "tbody", "tfoot", "tr", "th", "td",
           "svg", "g", "rect", "circle", "line", "path", "polyline", "polygon", "text", "tspan", "defs", "marker",
           "form", "button"}
forms = [n for n in root.walk() if n.tag == "form"]
need(forms, "the page has no form")
for form in forms:
    need((form.attrs.get("action"), form.attrs.get("method", "").lower()) in
         (("/queue", "post"), ("/spec-queue", "post"), ("/approval", "get"), ("/grant", "post")),
         "a form that the page may not have: %s" % form.attrs)
for node in root.walk():
    need(node.tag in ALLOWED, "an element <%s> is on the page" % node.tag)
    bad = [a for a in node.attrs if a.startswith("on") or a in ("href", "src", "xlink:href", "formaction")
           or a == "action" and node.tag != "form"]
    need(not bad, "<%s> has the attribute %s" % (node.tag, bad))
need("<script" not in source.lower() and "<img" not in source.lower(), "markup of an issue is on the page unescaped")
need("\x01" not in source and "\u202e" not in source, "a control character or U+202E is on the page")
need("&lt;script&gt;alert(1)&lt;/script&gt;" in source and "&amp;amp;" in source, "the text is not there escaped")
seen = "<script>alert(1)</script> \"><img onerror=x> </title> &amp; abc'"
need(seen in tasks()[91]["name"], "the title in the table: " + tasks()[91]["name"])
free = [flat(r) for t in root.walk() if t.tag == "table" for r in t.walk()
        if r.tag == "tr" and len(cells(r)) == 3 and flat(cells(r)[0]).startswith("#93 ")]
need(len(free) == 1 and seen in free[0], "the title in 'Not in the queue': %s" % free)
need('next/tester: "><img onerror=s>' == tasks()[91]["step"], "the step: " + tasks()[91]["step"])
loose = flat(entry(r"loose"))
need("</title><script>loose</script>" in loose and "</title>&amp;" in loose, "the slot without an issue: " + loose)
has_line("The last sync failed at 2027-01-15 08:01:00 UTC: <script>why</script> &amp;")

def inner(node):
    return "".join(inner(k) if isinstance(k, Node) else k for k in node.kids)

titles = [inner(n) for n in root.walk() if n.tag == "title" and n.parent.tag == "g"]
need(seen in titles, "the graph has no <title> with the whole title as text: %s" % titles)
PY
got=$(tr -d '\r' < "$tmp/headers")
for header in "cache-control: no-store" "x-content-type-options: nosniff" \
  "content-security-policy: default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'"; do
  grep -qxF -- "$header" <<< "$got" || fail "text: the header '$header' is not sent: $got"
done
grep -qiE '^content-type: text/html; *charset=utf-8' <<< "$got" || fail "text: the content type: $got"

echo "== page: a database or a configuration that cannot be read gives 503 and the reason"
cfg '"companion": { "database": "nodir/<b>.db" }'
status_is 503 "a refused configuration"
page "503, configuration" <<'PY'
need("companion.database" in ALL and not any(n.tag == "b" for n in root.walk()), "the reason: " + ALL[:500])
PY
cfg
printf 'this is not a database\n' > "$db"
status_is 503 "a file that is no database"
page "503, database" <<'PY'
need("database" in ALL, "the reason is not on the page: " + ALL[:500])
PY
rm -f "$db"
status_is 503 "no database"
[ ! -e "$db" ] || fail "503: a request created the database"
serve_stop "$main_pid"

# ---------- iteration 147 (#527): the queue is changed on the page (docs/specs/iteration-147-web-queue-ordering.md) ----------
# What the page's markup has to be for these cases: the queue is a <table> with the columns Position, Issue, Status, What
# the driver would do and Change; "Not in the queue" one with Issue, Status and Change; a button is a <button> with the name
# change inside a <form method="post" action="/queue">; a result is one line '<time> <line of the command>'.

IFS= read -r -d '' QPAGE <<'PY' || true
QUEUE = ["Position", "Issue", "Status", "What the driver would do", "Change"]
FREE = ["Issue", "Status", "Change"]
STAMP = r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d UTC"

def table_rows(head):
    """The rows below the header of the one table with these columns; [] when the page has no such table."""
    found = []
    for t in (n for n in root.walk() if n.tag == "table"):
        trs = [n for n in t.walk() if n.tag == "tr"]
        if trs and [flat(c) for c in cells(trs[0])] == head:
            found.append(trs[1:])
    need(len(found) < 2, "two tables with the columns %s" % head)
    return found[0] if found else []

def numbered(head):
    """The rows of that table as (number, cells), in its order."""
    column = head.index("Issue")
    return [(int(re.match(r"#([0-9]+)", flat(cells(r)[column])).group(1)), cells(r)) for r in table_rows(head)]

def buttons(node):
    return [b for b in node.walk() if b.tag == "button"]

def labelled(node):
    """label -> value of the buttons in a node, each checked: its name, its form and what names the issue."""
    found = {}
    for b in buttons(node):
        value = b.attrs.get("value", "")
        need(b.attrs.get("name") == "change", "a button without the name change: %s" % b.attrs)
        form = b.parent
        while form and form.tag != "form":
            form = form.parent
        need(form and form.attrs.get("method", "").lower() == "post" and
             (b.attrs.get("formaction") or form.attrs.get("action")) in ("/queue", "/spec-queue"),
             "the button %s is not in a form that posts to a queue" % value)
        n = value.split()[1] if len(value.split()) > 1 else "?"
        need(re.search(r"#%s(?![0-9])" % n, b.attrs.get("aria-label", "")),
             "the aria-label of the button %s does not name the issue: %s" % (value, b.attrs))
        found[flat(b)] = value
    return found

def results():
    """The results on the page, newest first, without their times."""
    out = []
    for line in LINES:
        match = re.match(STAMP + r" ((?:(?:spec-)?queue|approval|grant): .*)$", line)
        if match:
            out.append(match.group(1))
    return out

def is_error(part):
    """Whether the innermost element that holds this text is marked as an error."""
    def holds(n):
        return part in flat(n)
    inner = [n for n in root.walk() if holds(n) and not any(isinstance(k, Node) and holds(k) for k in n.kids)]
    need(inner, "the page does not hold '%s':\n%s" % (part, ALL[:3000]))
    node = inner[0]
    while node:
        if "error" in node.attrs.get("class", "").split():
            return True
        node = node.parent
    return False
PY
# qpage <case> (Python on standard input): assertions over the loaded page, with the helpers of the queue
qpage() {
  local body
  body=$(cat)
  page "$1" <<< "$QPAGE"$'\n'"$body"
}
# button <number> <label>: the value of that button in the issue's row, from the page as it is loaded now
button() {
  load "button $2 of #$1"
  py -c "$PAGE"$'\n'"$QPAGE"$'\n'"
for head in (QUEUE, FREE):
    for n, row in numbered(head):
        if n == $1 and '$2' in labelled(row[-1]):
            print(labelled(row[-1])['$2'])
            sys.exit(0)
sys.exit('#$1 has no button $2:\n' + ALL[:3000])
" "$tmp/page.html" "$T0" > "$tmp/button" 2>&1 || fail "button $2 of #$1: $(tail -c 2000 "$tmp/button")"
  tr -d '\r' < "$tmp/button"
}
# change <value> <case>: the page's form with that value: 303 to /
change() {
  local got
  got=$(send POST /queue "change=${1// /+}")
  [ "$got" = 303 ] || fail "$2: status $got for '$1', 303 expected"
  grep -qxF 'location: /' "$tmp/headers" || fail "$2: the answer to '$1' does not lead to /: $(cat "$tmp/headers")"
}
# press <number> <label> <case>: click that button of the loaded page
press() {
  local value
  value=$(button "$1" "$2") || exit 1
  change "$value" "$3"
}
# newest <line> <case>: the loaded page's newest result is exactly this line
newest() {
  load "$2"
  WANT=$1 qpage "$2" <<'PY'
import os
need(results()[:1] == [os.environ["WANT"]], "the newest result is %s, '%s' expected" % (results()[:1], os.environ["WANT"]))
PY
}
IFS= read -r -d '' TABLES_OF <<'PY' || true
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for (t,) in c.execute("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name").fetchall():
    print(t, "(table)")
    for row in c.execute("SELECT * FROM %s ORDER BY 1" % t):
        print(t, repr(row))
PY
all_tables() { py -c "$TABLES_OF" "$db" | tr -d '\r'; }

# the board of these cases: the one of the queue cases, with a story at Backlog, one that was closed and renamed statuses
# and labels
names147='"board": { "statuses": { "ready": "Todo", "approved": "Go" } }, "labels": { "bug": "defect", "epic": "big" }'
board147() {
  py -c 'import json, sys
d = json.load(open(sys.argv[1]))
d["items"] += [{"id": "PVTI_20", "type": "ISSUE", "number": 20, "title": "[Story] Twenty", "status": "Backlog"},
               {"id": "PVTI_22", "type": "ISSUE", "number": 22, "title": "[Story] Closed", "status": "Approved",
                "state": "CLOSED", "stateReason": "NOT_PLANNED"}]
text = json.dumps(d, indent=1)
for old, new in (("Approved", "Go"), ("Ready", "Todo")):
    text = text.replace("\"%s\"" % old, "\"%s\"" % new)
text = text.replace("\"bug\"", "\"defect\"").replace("\"epic\"", "\"big\"")
open(sys.argv[2], "w").write(text)' "$fx/queue-board.json" "$qboard"
}
server147=""
# new_server <case>: a server of its own, so that no result of an earlier case is on the page
new_server() {
  [ -z "$server147" ] || serve_stop "$server147"
  serve_start "$1" "$main"
  server147=$serve_pid
}
# setup147 <case> <numbers to queue>: the renamed board, a new database, these issues queued, a new server
setup147() {
  local name=$1 n
  shift
  cfg "$names147"
  board147
  export GH_DATA="$qboard"
  clock $T0
  fresh_db "$name"
  for n in "$@"; do queue_run add "$n"; [ "$code" = 0 ] || fail "$name: queue add $n: $(cat "$tmp/err")"; done
  new_server "$name"
}

echo "== page, not in the queue: every open issue, those that may be queued with Add, every other one with the reason"
setup147 free147 12 13
# the reason of the page is the line of 'queue add'
: > "$tmp/reasons"
for n in 16 18 19 15 20 17; do
  queue_run add "$n"
  [ "$code" = 1 ] || fail "not in the queue: queue add $n: exit $code: $(cat "$tmp/out" "$tmp/err")"
  printf '%s|%s\n' "$n" "$(sed 's/^queue: refused: //' "$tmp/err")" >> "$tmp/reasons"
done
load "not in the queue"
REASONS="$tmp/reasons" qpage "not in the queue" <<'PY'
import os
reasons = dict((int(n), why) for n, why in (l.rstrip("\n").split("|", 1) for l in open(os.environ["REASONS"])))
rows = numbered(FREE)
need([n for n, _ in rows] == [11, 14, 15, 16, 18, 19, 20, 17],
     "the rows of 'Not in the queue' are %s:\n%s" % ([n for n, _ in rows], ALL[:3000]))
status = {11: "Go", 14: "Todo", 16: "Go", 18: "Go", 19: "In progress", 15: "Todo", 20: "Backlog", 17: "no status"}
for n, row in rows:
    need(flat(row[1]) == status[n], "#%d, status: '%s'" % (n, flat(row[1])))
    if n in (11, 14, 15):
        need(labelled(row[2]) == {"Add": "add %d" % n} and len(buttons(row[2])) == 1, "#%d: %s" % (n, labelled(row[2])))
        form = buttons(row[2])[0]
        while form.tag != "form":
            form = form.parent
        address = buttons(row[2])[0].attrs.get("formaction") or form.attrs.get("action")
        need(address == ("/spec-queue" if n == 15 else "/queue"), "#%d: Add posts to %s" % (n, address))
        label = buttons(row[2])[0].attrs.get("aria-label", "")
        need(("spec queue" in label) == (n == 15) and "queue" in label, "#%d: the aria-label: %s" % (n, label))
    else:
        need(not buttons(row[2]), "#%d may not be queued and has a button" % n)
        # two reasons are the page's own, because it offers both queues; a bug's is the command's line
        own = {18: "#18 is an epic; an epic cannot be queued",
               19: "#19 is a story at In progress; a story can be queued at Todo for its spec or at Go for its implementation",
               20: "#20 is a story at Backlog; a story can be queued at Todo for its spec or at Go for its implementation",
               17: "#17 is a story at no status; a story can be queued at Todo for its spec or at Go for its implementation"}
        wanted = own.get(n, reasons[n])
        need(flat(row[2]) == wanted, "#%d: '%s', '%s' expected" % (n, flat(row[2]), wanted))
need(flat(rows[0][1][0]) == "#11 [Story] Eleven", "#11: " + flat(rows[0][1][0]))
need(reasons[15] == "#15 is a story at Todo; a story can be queued only at Go", reasons[15])
at = [i for i, l in enumerate(LINES) if l.startswith("Position Issue Status") or l in ("Not in the queue", "Tasks")]
need([LINES[i].split()[0] for i in at] == ["Position", "Not", "Tasks"], "'Not in the queue' does not stand after the queue")
has_line("This is as of the last sync of the board. Add reads the board from GitHub again.")
PY
q "DELETE FROM queue" >/dev/null
q "INSERT INTO queue SELECT number, number FROM items WHERE type = 'Issue' AND number != 22" >/dev/null
load "not in the queue, all queued"
qpage "not in the queue, all queued" <<'PY'
need(not table_rows(FREE), "a table although every open issue is queued")
has_line("Every open issue on the board is in the queue.")
PY
q "UPDATE issues SET state = 'completed'" >/dev/null
q "DELETE FROM queue" >/dev/null
load "not in the queue, no open issue"
qpage "not in the queue, no open issue" <<'PY'
need(not table_rows(FREE), "a table although no issue is open")
after = LINES[LINES.index("Not in the queue") + 1:]
need(after and after[0] == "No issue is open.", "the part says %s" % after[:2])
PY
q "DELETE FROM issues" >/dev/null
q "UPDATE items SET status = 'Done' WHERE number = 19" >/dev/null
load "not in the queue, dependencies not copied"
qpage "not in the queue, dependencies not copied" <<'PY'
got = sorted(n for n, _ in numbered(FREE))
need(got == [11, 12, 13, 14, 15, 16, 17, 18, 20, 22], "every issue that is not at Done counts as open: %s" % got)
PY

echo "== page, add: the issue is queued last by the rules of queue add, and the page shows the line and its time"
setup147 add147 12
load "page add"
qpage "page add, before" <<'PY'
need("Changes made on this page" not in ALL, "a result before any change")
PY
: > "$GH_LOG"
press 11 Add "page add"
order_is "12 11" "page add"
load "page add"
qpage "page add" <<'PY'
line = "2027-01-15 08:00:00 UTC queue: #11 added at position 2 of 2"
need(line in LINES, "no result '%s':\n%s" % (line, ALL[:3000]))
need(LINES.index("Changes made on this page") < LINES.index(line), "the result does not stand under its heading")
head = [i for i, l in enumerate(LINES) if l.startswith("Position Issue Status")]
need(head and LINES.index(line) < head[0], "the results do not stand above the queue")
need(not is_error("queue: #11 added"), "a success is marked as an error")
need([n for n, _ in numbered(QUEUE)] == [12, 11], "the queue: %s" % [n for n, _ in numbered(QUEUE)])
need(11 not in [n for n, _ in numbered(FREE)], "#11 is queued and still listed as not in the queue")
PY
# a status that changed since the last sync: Go in the copy, Todo on the board
py -c 'import json, sys
d = json.load(open(sys.argv[1]))
for i in d["items"]:
    if i.get("number") == 13:
        i["status"] = "Todo"
json.dump(d, open(sys.argv[1], "w"))' "$qboard"
clock $((T0 + 60))
press 13 Add "page add, stale"
order_is "12 11" "page add, stale: the queue is unchanged"
load "page add, stale"
qpage "page add, stale" <<'PY'
line = "queue: refused: #13 is a story at Todo; a story can be queued only at Go"
need(LINES.count("2027-01-15 08:01:00 UTC " + line) == 1, "no result '%s':\n%s" % (line, ALL[:3000]))
need(results() == [line, "queue: #11 added at position 2 of 2"], "newest first: %s" % results())
need(is_error(line), "a refused change is not marked as an error")
row = dict(numbered(FREE))[13]
need([b.attrs.get("formaction") or b.parent.attrs.get("action") for b in buttons(row[2])] != ["/queue"] and
     labelled(row[2]) == {"Add": "add 13"} and "spec queue" in buttons(row[2])[0].attrs.get("aria-label", ""),
     "the row of #13, now a Ready story, has no Add for the spec queue: " + flat(row[2]))
PY
# the change that the page could not have made: a configuration that is refused is a result too
cfg '"companion": { "database": "nodir/<b>.db" }'
change "remove 12" "page, refused configuration"
cfg "$names147"
load "page, refused configuration"
qpage "page, refused configuration" <<'PY'
need(results() and results()[0].startswith("queue: ") and "companion.database" in results()[0] and "<b>.db" in results()[0],
     "no result for the refused configuration: %s" % results())
need(not any(n.tag == "b" for n in root.walk()), "the reason is not escaped")
need(is_error("companion.database"), "the failure is not marked as an error")
PY
order_is "12 11" "page, refused configuration"

echo "== page, add: a board that cannot be read queues nothing"
export GH_MODE=fail
new_server failing147
unset GH_MODE
change "add 14" "page add, failing gh"
order_is "12 11" "page add, failing gh: the queue is unchanged"
load "page add, failing gh"
qpage "page add, failing gh" <<'PY'
need(results() and results()[0].startswith("queue: failed: the board could not be read: ") and "could not connect" in results()[0],
     "no failed result: %s" % results())
need(is_error("queue: failed:"), "a failed change is not marked as an error")
PY

echo "== page, move and remove: the page's buttons move an entry beside its neighbour or remove it"
setup147 move147 11 12 13 14
load "page move"
qpage "page move: the buttons" <<'PY'
rows = numbered(QUEUE)
need([n for n, _ in rows] == [11, 12, 13, 14], "the queue: %s" % [n for n, _ in rows])
want = {11: {"Down": "move 11 after 12", "Remove": "remove 11"},
        12: {"Up": "move 12 before 11", "Down": "move 12 after 13", "Remove": "remove 12"},
        13: {"Up": "move 13 before 12", "Down": "move 13 after 14", "Remove": "remove 13"},
        14: {"Up": "move 14 before 13", "Remove": "remove 14"}}
for n, row in rows:
    need(labelled(row[4]) == want[n] and len(buttons(row[4])) == len(want[n]), "#%d: %s" % (n, labelled(row[4])))
PY
: > "$GH_LOG"
up13=$(button 13 Up) || exit 1
change "$up13" "page Up"
order_is "11 13 12 14" "page Up"
newest "queue: #13 moved to position 2 of 4" "page Up"
change "$up13" "page Up, twice"
order_is "11 13 12 14" "page Up, twice: the same move sent twice moves once"
press 11 Down "page Down"
order_is "13 11 12 14" "page Down"
newest "queue: #11 moved to position 2 of 4" "page Down"
press 12 Remove "page Remove"
order_is "13 11 14" "page Remove"
newest "queue: #12 removed; 3 left" "page Remove"
# a page that is older than the queue: the move keeps to the neighbour, not to a position
up14=$(button 14 Up) || exit 1
queue_run remove 13; says "queue: #13 removed; 2 left" "page, old page: setup"
change "$up14" "page, an entry removed since the load"
order_is "14 11" "page, an entry removed since the load"
setup147 stale147 11 12 13 14
up13=$(button 13 Up) || exit 1
queue_run remove 11; says "queue: #11 removed; 3 left" "page, old page: setup"
change "$up13" "page, an entry removed since the load"
order_is "13 12 14" "page, an entry removed since the load: beside the neighbour"
change "move 14 before 11" "page, the neighbour is gone"
order_is "13 12 14" "page, the neighbour is gone"
newest "queue: refused: #11 is not in the queue" "page, the neighbour is gone"
qpage "page, a refused move" <<'PY'
need(is_error("queue: refused: #11 is not in the queue"), "a refused move is not marked as an error")
PY
change "move 11 after 99" "page, both are gone"
newest "queue: refused: #11 is not in the queue" "page, both are gone: the entry is named first"

echo "== page, results: the last five, newest first"
setup147 five147 11 12 13
for value in "move 13 before 12" "move 13 before 11" "remove 11" "remove 12" "remove 13" "remove 14"; do
  change "$value" "page results"
done
load "page results"
qpage "page results" <<'PY'
want = ["queue: refused: #14 is not in the queue", "queue: #13 removed; 0 left", "queue: #12 removed; 1 left",
        "queue: #11 removed; 2 left", "queue: #13 moved to position 1 of 3"]
need(results() == want, "the results are %s, %s expected" % (results(), want))
PY

echo "== page changes the queue only: no other table, no other request and nothing but the four values"
setup147 only147 11 12 13
before=$(all_tables)
: > "$GH_LOG"
change "move 13 before 12" "queue only: move"
change "remove 12" "queue only: remove"
[ ! -s "$GH_LOG" ] || fail "queue only: move and remove called gh: $(cat "$GH_LOG")"
order_is "11 13" "queue only"
: > "$GH_LOG"
change "move 13 before 11" "queue only: move again"
change "remove 11" "queue only: remove again"
[ ! -s "$GH_LOG" ] || fail "queue only: move and remove called gh: $(cat "$GH_LOG")"
after=$(all_tables)
[ "$(grep -v '^queue ' <<< "$after")" = "$(grep -v '^queue ' <<< "$before")" ] ||
  fail "queue only: move and remove changed another table: $(diff <(echo "$before") <(echo "$after"))"
before=$after
: > "$GH_LOG"
change "add 11" "queue only: add"
grep -q '^api graphql ' "$GH_LOG" || fail "queue only: add did not read the board"
if grep -v -e '^api graphql ' -e '^api rate_limit ' "$GH_LOG" >/dev/null; then
  fail "queue only: add made a call that no sync makes: $(cat "$GH_LOG")"
fi
after=$(all_tables)
[ "$(grep -vE '^(items|issues|sync|queue) ' <<< "$after")" = "$(grep -vE '^(items|issues|sync|queue) ' <<< "$before")" ] ||
  fail "queue only: add changed a table that a sync of the board does not write"
order_is "13 11" "queue only: add"

# no_change <status> <case> <send arguments>...: that status, nothing written and nothing read from GitHub
no_change() {
  local want=$1 label=$2 got before
  shift 2
  before=$(all_tables)
  : > "$GH_LOG"
  got=$(send "$@")
  [ "$got" = "$want" ] || fail "$label: status $got, $want expected"
  [ "$(all_tables)" = "$before" ] || fail "$label: the database changed"
  [ ! -s "$GH_LOG" ] || fail "$label: gh was called: $(cat "$GH_LOG")"
}
for body in "change=status+12" "change=add+12%3B+remove+11" "change=add+012" "change=add+0" "change=add+1234567890" \
  "change=move+11+before+11" "change=move+11+1" "change=" "" "change=remove+11%0A" "change=remove+11&change=remove+13" \
  "change=remove+11&status=Done" "status=remove+11" '{"change": "remove 11"}'; do
  no_change 400 "queue only: the body '$body'" POST /queue "$body"
done
no_change 400 "queue only: JSON" POST /queue '{"change": "remove 11"}' "" "" "application/json"
no_change 400 "queue only: a form sent as text" POST /queue "change=remove+11" "" "" "text/plain"
no_change 413 "queue only: a body over 1000 bytes" POST /queue "" "" "" "" 1001
no_change 413 "queue only: a length that is no number" POST /queue "" "" "" "" "many"
no_change 411 "queue only: no length" POST /queue "" "" "" "" "-"
no_change 404 "queue only: another path" POST /status "change=remove+11"
no_change 405 "queue only: a POST of /" POST / "change=remove+11"
got=$(send POST "/queue?x=1" "change=remove+13")
[ "$got" = 303 ] || fail "queue only: a query string: status $got, 303 expected"
order_is "11" "queue only: a query string is ignored"
py - "$tmp/plugin/companion" <<'PY' || fail "in no other way: companion/ can write to GitHub in another way than the switch's three mutations"
import ast, os, re, sys
bad = []
for name in sorted(os.listdir(sys.argv[1])):
    if not name.endswith(".py"):
        continue
    source = open(os.path.join(sys.argv[1], name), encoding="utf-8").read()
    if name != "approval.py" and re.search(r"\bmutation\b", source):
        bad.append("%s holds the word mutation" % name)
    for forbidden in ("mergePullRequest", "enablePullRequestAutoMerge", "updateRef"):
        if forbidden in source:
            bad.append("%s names %s" % (name, forbidden))
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.Call) and getattr(node.func, "id", getattr(node.func, "attr", "")) == "gh_api":
            if not (node.args and isinstance(node.args[0], ast.Constant) and node.args[0].value in ("graphql", "rate_limit")):
                bad.append("%s calls gh_api with something else than graphql or rate_limit" % name)
path = os.path.join(sys.argv[1], "approval.py")
if not os.path.exists(path):
    bad.append("companion/approval.py does not exist")
else:
    source = open(path, encoding="utf-8").read()
    if not re.search(r"\bmutation\b", source):
        bad.append("approval.py holds no mutation")
    names = set(re.findall(r"\b((?:create|update|delete|merge|enable|add|close)[A-Z]\w*)\s*\(", source))
    if names != {"createRef", "createCommitOnBranch", "createPullRequest"}:
        bad.append("approval.py calls the mutations %s" % sorted(names))
sys.exit("; ".join(bad) or 0)
PY

echo "== page, who may change: only the page's own address on this machine"
setup147 who147 11 12 13
for origin in "-" "null" "http://pages.example.com" "https://127.0.0.1:$PORT" "http://127.0.0.1:1" "http://localhost:$PORT" \
  "http://127.0.0.1:$PORT http://127.0.0.1:$PORT"; do
  sum=$(cksum < "$db")
  no_change 403 "who may change: the Origin '$origin'" POST /queue "change=remove+11" "$origin" "127.0.0.1:$PORT"
  [ "$(cksum < "$db")" = "$sum" ] || fail "who may change ($origin): the database file changed"
done
no_change 403 "who may change: a foreign Host with its own Origin" POST /queue "change=remove+11" "" "pages.example.com:$PORT"
no_change 403 "who may change: the Origin is checked before the path" POST /status "change=remove+11" "null"
got=$(send POST /queue "change=remove+11" "http://localhost:$PORT" "localhost:$PORT")
[ "$got" = 303 ] || fail "who may change: localhost in Origin and Host: status $got, 303 expected"
order_is "12 13" "who may change: localhost"

echo "== page, warning: an entry that stands before one it depends on, and only such an entry"
cfg
export GH_DATA="$qboard"
rm -rf "$main/.git/nightmill"
sync_run; want_code 0 "warning: the sync"
new_server warning147
warning_rows() {
  fill <<'PY'
item(51, "Approved", deps=(53, 52)); item(52, "Approved"); item(53, "Approved")
item(54, "Approved", deps=(55,)); item(55, "Approved")
item(56, "Approved", deps=(57,)); item(57, "Approved")
item(58, "Approved", deps=(59,)); item(59, "Done")
item(60, "Approved", deps=(61,)); item(61, "Approved")
item(62, "In progress", deps=(63,)); item(63, "Approved"); slot(1, 62)
item(65, "Approved", deps=(66,)); item(66, "Approved", deps=(67,)); item(67, "Approved")
queue(51, 54, 57, 56, 58, 60, 62, 65, 52, 53, 55, 59, 63, 67)
PY
}
warning_rows
load warning
qpage warning <<'PY'
said = dict((n, text(row[3])) for n, row in numbered(QUEUE))
warned = dict((n, [l for l in lines if l.startswith("Warning:")]) for n, lines in said.items())
want = {51: ["Warning: it stands before #52, #53, which it depends on."],
        54: ["Warning: it stands before #55, which it depends on."]}
need(len(said) == 14, "the queue table with its column Change has %d rows, 14 expected:\n%s" % (len(said), ALL[:3000]))
for n in said:
    need(warned[n] == want.get(n, []), "#%d: %s, %s expected" % (n, warned[n], want.get(n, [])))
need(said[54] == ["would be skipped: waits for #55 (Approved)", want[54][0]], "#54: %s" % said[54])
need(said[51][0].startswith("would be skipped: waits for #") and said[51][1:] == want[51], "#51: %s" % said[51])
need(is_error("Warning: it stands before #55"), "the warning is not marked as an error")
for n, row in numbered(QUEUE):
    need("Remove" in labelled(row[4]), "#%d, in work or skipped, has no button Remove" % n)
need({"Up", "Down"} <= set(labelled(dict(numbered(QUEUE))[62][4])), "the entry in work has not all buttons")
PY
q "DELETE FROM issues" >/dev/null
load "warning, dependencies not copied"
qpage "warning, dependencies not copied" <<'PY'
need(table_rows(QUEUE), "no queue table with its column Change")
need("Warning:" not in ALL, "a warning before the dependencies are copied")
PY
fill <<'PY'
item(54, "Approved", deps=(55,)); item(55, "Approved")
queue(55, 54)
PY
load "warning, the order turned round"
qpage "warning, the order turned round" <<'PY'
need([n for n, _ in numbered(QUEUE)] == [55, 54] and "Warning:" not in ALL, "a warning although the order is right")
PY
press 54 Up "warning: putting an entry before its dependency is not refused"
order_is "54 55" "warning: the move"
load "warning, after the move"
qpage "warning, after the move" <<'PY'
has_line("Warning: it stands before #55, which it depends on.")
PY
press 54 Down "warning, back"
load "warning, back"
qpage "warning, back" <<'PY'
need("Warning:" not in ALL, "the warning stays although the order is right again")
PY
serve_stop "$server147"
export GH_DATA="$fx/board.json"

# ---------- iteration 149 (#529): two queues or one, and the switch (docs/specs/iteration-149-two-queues.md, "Tests") ----------
# What the page's markup has to be for these cases: each part has a heading (h1 to h4) with its name; its table is the
# first kind of the parts of iteration 147, the joined one with the column Next step after Status; 'Waiting for approval'
# a <table> with Issue and What it waits for; a button sends to its formaction, else to the action of its form.

IFS= read -r -d '' PARTS <<'PY' || true
NAMES = ("Last sync", "Approval of specs", "Queue", "Spec queue", "Waiting for approval", "Implementation queue",
         "Not in the queue", "Tasks", "Dependencies")
JOINED = ["Position", "Issue", "Status", "Next step", "What the driver would do", "Change"]
WAIT = ["Issue", "What it waits for"]

def headings():
    return [flat(n) for n in root.walk() if n.tag in ("h1", "h2", "h3", "h4") and flat(n) in NAMES]

def part(name):
    """The column names and the rows (number, cells) of the table below the heading of that name; ([], []) without one."""
    current, found = None, []
    for n in root.walk():
        if n.tag in ("h1", "h2", "h3", "h4") and flat(n) in NAMES:
            current = flat(n)
        elif n.tag == "table" and current == name:
            found.append([r for r in n.walk() if r.tag == "tr"])
    need(len(found) < 2, "two tables in the part %s" % name)
    if not found:
        return [], []
    head = [flat(c) for c in cells(found[0][0])]
    column = head.index("Issue")
    return head, [(int(re.match(r"#([0-9]+)", flat(cells(r)[column])).group(1)), cells(r)) for r in found[0][1:]]

def numbers(name):
    return [n for n, _ in part(name)[1]]

def address(button):
    form = button.parent
    while form and form.tag != "form":
        form = form.parent
    need(form and form.attrs.get("method", "").lower() == "post", "a button outside a form that posts: %s" % button.attrs)
    return button.attrs.get("formaction") or form.attrs.get("action")

def sends(node):
    """label -> (address, value) of the buttons in a node."""
    return dict((flat(b), (address(b), b.attrs.get("value"))) for b in node.walk() if b.tag == "button")

def under(name, count):
    """The first lines of the page below the heading line of that name."""
    need(name in LINES, "no heading %s:\n%s" % (name, ALL[:3000]))
    at = LINES.index(name) + 1
    return LINES[at:at + count]
PY
# apage <case> (Python on standard input): assertions with the helpers of the parts
apage() {
  local body
  body=$(cat)
  qpage "$1" <<< "$PARTS"$'\n'"$body"
}
APPROVAL_OFF='"approval": { "required": false }'
APPROVAL_ON='"approval": { "required": true }'
export GH_DATA="$fx/board.json"
clock $T0
cfg "$APPROVAL_ON"
rm -rf "$main/.git/nightmill" "$slots"
sync_run; want_code 0 "two queues: the sync"
new_server queues149

# queues_rows [the dependencies of #41, as Python]: entries in both tables and three stories at Spec review
queues_rows() {
  fill <<PY
item(31, "Ready"); item(32, "Spec"); item(33, "Spec review", pr="merged"); item(34, "Spec review", pr="merged"); item(35, "Spec review")
slot(2, 35)
item(36, "Done"); item(37, "Ready", labels=("epic",)); item(38, "Ready", labels=("bug",)); item(39, "Ready", deps=(41,))
item(40, "Approved"); item(41, "Approved", deps=(${1-})); item(42, "In progress"); item(43, "Ready", labels=("bug",))
item(44, "Backlog"); item(45, "Ready"); item(46, "Approved"); item(47, "Ready", labels=("bug",))
queue(41, 43, 44, 42, 35)
spec_queue(31, 32, 37, 38, 39, 40, 99, 33, 36)
PY
}

echo "== page, approval on: the spec queue, the stories that wait for approval and the implementation queue"
queues_rows
load "two queues"
apage "two queues" <<'PY'
got = [h for h in headings() if h in ("Queue", "Spec queue", "Waiting for approval", "Implementation queue")]
need(got == ["Spec queue", "Waiting for approval", "Implementation queue"], "the headings are %s" % got)
NOT = "would be skipped: "
for name, wanted in (
        ("Spec queue", [(31, "Ready", "can start"), (32, "Spec", NOT + "is at Spec, not Ready"), (37, "Ready", NOT + "is an epic"),
                        (38, "Ready", NOT + "is a bug"), (39, "Ready", NOT + "waits for #41 (Approved)"),
                        (40, "Approved", NOT + "is at Approved, not Ready"), (99, "-", NOT + "is not on the board")]),
        ("Implementation queue", [(41, "Approved", "can start"), (43, "Ready", "can start"),
                                  (44, "Backlog", NOT + "is at Backlog, not Approved"),
                                  (42, "In progress", NOT + "is at In progress, not Approved")])):
    head, rows = part(name)
    need(head == QUEUE, "%s: the columns are %s" % (name, head))
    got = [(n, flat(row[2]), flat(row[3])) for n, row in rows]
    need(got == wanted, "%s: %s, %s expected" % (name, got, wanted))
    need([flat(row[0]) for _, row in rows] == [str(i) for i in range(1, len(wanted) + 1)], "%s: the positions" % name)
    want_address = "/spec-queue" if name == "Spec queue" else "/queue"
    order = [n for n, _ in rows]
    for i, (n, row) in enumerate(rows):
        buttons_wanted = {"Remove": (want_address, "remove %d" % n)}
        if i > 0:
            buttons_wanted["Up"] = (want_address, "move %d before %d" % (n, order[i - 1]))
        if i + 1 < len(order):
            buttons_wanted["Down"] = (want_address, "move %d after %d" % (n, order[i + 1]))
        need(sends(row[4]) == buttons_wanted, "%s, #%d: %s, %s expected" % (name, n, sends(row[4]), buttons_wanted))
head, rows = part("Waiting for approval")
need(head == WAIT, "the columns of the waiting stories: %s" % head)
got = [(n, flat(row[1])) for n, row in rows]
need(got == [(33, "your approval"), (34, "your approval"), (35, "in work in slot 2")], "waiting: %s" % got)
need("A story waits here for your approval once its spec pull request is merged into the base branch and its checks passed (decision 0014)." in LINES, "no paragraph under Waiting for approval with the meaning of Spec review:\n" + ALL[:3000])
need("The driver takes the first issue of the implementation queue that can start, and a story of the spec queue only when "
     "there is none." in LINES, "no line about the order of the driver:\n" + ALL[:3000])
free = dict((n, row) for n, row in numbered(FREE))
need(sorted(free) == [45, 46, 47], "'Not in the queue' lists %s" % sorted(free))
for n, where in ((45, "/spec-queue"), (46, "/queue"), (47, "/queue")):
    need(sends(free[n][2]) == {"Add": (where, "add %d" % n)}, "#%d: %s" % (n, sends(free[n][2])))
PY
cfg "$APPROVAL_ON, \"limits\": { \"paused\": true }"
load "two queues, paused"
apage "two queues, paused" <<'PY'
said = "The project is paused (limits.paused): the driver starts nothing."
need(LINES.count(said) == 1, "the line stands %d times" % LINES.count(said))
need("Spec queue" in LINES and LINES.index(said) < LINES.index("Spec queue"), "the line does not stand above the first part")
PY
# iteration 155 (#275): a story at Spec review waits for approval only when its spec pull request is merged
q "UPDATE items SET pr_number = 533, pr_state = 'open' WHERE number = 33" >/dev/null
q "UPDATE items SET pr_number = NULL, pr_state = NULL WHERE number = 34" >/dev/null
load "two queues, spec pull requests not merged"
apage "two queues, spec pull requests not merged" <<'PY'
head, rows = part("Waiting for approval")
got = dict((n, flat(row[1])) for n, row in rows)
need(got.get(33) == "not ready for approval: its spec pull request is open, not merged", "#33: %s" % got.get(33))
need(got.get(34) == "not ready for approval: no spec pull request was found", "#34: %s" % got.get(34))
need(got.get(35) == "in work in slot 2", "#35: %s" % got.get(35))
PY
q "UPDATE items SET pr_number = 533, pr_state = 'merged' WHERE number = 33" >/dev/null
load "two queues, spec pull request merged"
apage "two queues, spec pull request merged" <<'PY'
got = dict((n, flat(row[1])) for n, row in part("Waiting for approval")[1])
need(got.get(33) == "your approval", "#33: %s" % got.get(33))
PY
cfg "$APPROVAL_ON"
q "DELETE FROM queue" >/dev/null
q "DELETE FROM spec_queue" >/dev/null
q "UPDATE items SET status = 'Backlog' WHERE status = 'Spec review'" >/dev/null
q "UPDATE issues SET status = 'Backlog' WHERE status = 'Spec review'" >/dev/null
load "two queues, empty"
apage "two queues, empty" <<'PY'
for name, said in (("Spec queue", "The spec queue is empty; the driver writes no spec."),
                   ("Waiting for approval", "No story waits for approval."),
                   ("Implementation queue", "The implementation queue is empty; the driver picks by priority.")):
    need(under(name, 1) == [said], "%s: %s, '%s' expected" % (name, under(name, 1), said))
PY

echo "== page, approval off: one queue, the implementation entries and then the spec entries, with the next step"
cfg "$APPROVAL_OFF"
queues_rows "31,"
load "one queue"
apage "one queue" <<'PY'
got = [h for h in headings() if h in ("Queue", "Spec queue", "Waiting for approval", "Implementation queue")]
need(got == ["Queue", "Waiting for approval"], "the headings are %s" % got)
head, rows = part("Queue")
need(head == JOINED, "the columns of the queue: %s" % head)
order = [n for n, _ in rows]
need(order == [41, 43, 44, 42, 31, 32, 37, 38, 39, 40, 99], "the queue: %s" % order)
need([flat(row[0]) for _, row in rows] == [str(i) for i in range(1, 12)], "the positions are not numbered through")
steps = dict((n, flat(row[3])) for n, row in rows)
want = {41: "implementation", 43: "fix", 44: "implementation", 42: "implementation"}
want.update((n, "spec") for n in (31, 32, 37, 38, 39, 40, 99))
need(steps == want, "Next step: %s, %s expected" % (steps, want))
border = dict((n, sends(row[5])) for n, row in rows)
need(border[42] == {"Up": ("/queue", "move 42 before 44"), "Remove": ("/queue", "remove 42")},
     "the last entry of the first part: %s" % border[42])
need(border[31] == {"Down": ("/spec-queue", "move 31 after 32"), "Remove": ("/spec-queue", "remove 31")},
     "the first entry of the second part: %s" % border[31])
need(border[41]["Down"] == ("/queue", "move 41 after 43"), "#41: %s" % border[41])
need(border[32]["Up"] == ("/spec-queue", "move 32 before 31"), "#32: %s" % border[32])
need("Warning:" not in ALL, "a warning for a dependency across the border of the parts")
need("An issue that can be implemented stands before a story whose spec is not written." in LINES,
     "no line about the order below the table:\n" + ALL[:3000])
head, rows = part("Waiting for approval")
need(head == WAIT, "the columns of the waiting stories: %s" % head)
said = "your approval, or /spec %d run again, which lets it pass when every condition holds"
got = [(n, flat(row[1])) for n, row in rows]
need(got == [(33, said % 33), (34, said % 34), (35, "in work in slot 2")], "waiting: %s" % got)
need("A story waits here for your approval once its spec pull request is merged into the base branch and its checks passed (decision 0014)." in LINES, "no paragraph under Waiting for approval with approval off:\n" + ALL[:3000])
PY
q "DELETE FROM queue" >/dev/null
q "DELETE FROM spec_queue" >/dev/null
q "UPDATE items SET status = 'Backlog' WHERE status = 'Spec review'" >/dev/null
q "UPDATE issues SET status = 'Backlog' WHERE status = 'Spec review'" >/dev/null
load "one queue, empty"
apage "one queue, empty" <<'PY'
need(under("Queue", 1) == ["The queue is empty; the driver writes no spec and picks by priority."], "Queue: %s" % under("Queue", 1))
need("Waiting for approval" not in LINES, "an empty 'Waiting for approval' is shown with approval off")
PY

echo "== page, switched off: the next load shows the first order followed by the second, and no table changes"
cfg "$APPROVAL_ON"
fill <<'PY'
item(31, "Ready"); item(32, "Ready"); item(41, "Approved"); item(43, "Approved")
queue(43, 41)
spec_queue(32, 31)
PY
load "switched off, before"
apage "switched off, before" <<'PY'
need(numbers("Implementation queue") == [43, 41] and numbers("Spec queue") == [32, 31],
     "the two orders: %s %s" % (numbers("Implementation queue"), numbers("Spec queue")))
PY
before=$(all_tables)
cfg "$APPROVAL_OFF"
load "switched off"
apage "switched off" <<'PY'
need(numbers("Queue") == [43, 41, 32, 31], "the joined queue: %s" % numbers("Queue"))
PY
[ "$(all_tables)" = "$before" ] || fail "switched off: a table changed"

echo "== page, switched on: separated by status; an Approved story that passed with approval off says that /next refuses it"
fill <<'PY'
item(31, "Ready"); item(33, "Spec review"); item(41, "Approved", labels=("story", "approval-off")); item(43, "Approved")
queue(41, 43)
spec_queue(33, 31)
PY
second="It passed with approval off; /next refuses it unless you set Approved again after that."
load "switched on, still off"
SECOND=$second apage "switched on, still off" <<'PY'
import os
need(numbers("Queue") == [41, 43, 31], "the joined queue: %s" % numbers("Queue"))
need(os.environ["SECOND"] not in ALL, "the line of a passed story is shown with approval off")
PY
cfg "$APPROVAL_ON"
load "switched on"
SECOND=$second apage "switched on" <<'PY'
import os
need(numbers("Spec queue") == [31], "the spec queue: %s" % numbers("Spec queue"))
need(numbers("Waiting for approval") == [33], "waiting: %s" % numbers("Waiting for approval"))
need(numbers("Implementation queue") == [41, 43], "the implementation queue: %s" % numbers("Implementation queue"))
said = dict((n, text(row[3])) for n, row in part("Implementation queue")[1])
need(said[41] == ["can start", os.environ["SECOND"]], "#41: %s" % said[41])
need(said[43] == ["can start"], "#43: %s" % said[43])
PY

echo "== page, the spec queue's buttons change the spec queue only, with the lines of the command"
cfg
export GH_DATA="$qboard"
ready_stories
rm -rf "$main/.git/nightmill"
sync_run; want_code 0 "spec buttons: the sync"
queue_run add 13; says "queue: #13 added at position 1 of 1" "spec buttons: setup"
spec_run add 11; spec_run add 12; says "spec-queue: #12 added at position 2 of 2" "spec buttons: setup"
new_server specbuttons149
# pbutton <part> <number> <label>: 'address value' of that button, from the page as it is loaded now
pbutton() {
  load "button $3 of #$2"
  py -c "$PAGE"$'\n'"$QPAGE"$'\n'"$PARTS"$'\n'"
for n, row in (numbered(FREE) if '$1' == 'Not in the queue' else part('$1')[1]):
    if n == $2 and '$3' in sends(row[-1]):
        print('%s %s' % sends(row[-1])['$3'])
        sys.exit(0)
sys.exit('#$2 has no button $3 in $1:\n' + ALL[:3000])
" "$tmp/page.html" "$T0" > "$tmp/button" 2>&1 || fail "button $3 of #$2 in $1: $(tail -c 2000 "$tmp/button")"
  tr -d '\r' < "$tmp/button"
}
# ppress <part> <number> <label> <case>: click it: 303 to /, at the spec queue's address
ppress() {
  local found at value got
  found=$(pbutton "$1" "$2" "$3") || exit 1
  at=${found%% *} value=${found#* }
  [ "$at" = /spec-queue ] || fail "$4: the button $3 of #$2 posts to $at"
  got=$(send POST "$at" "change=${value// /+}")
  [ "$got" = 303 ] || fail "$4: status $got for '$value', 303 expected"
  grep -qxF 'location: /' "$tmp/headers" || fail "$4: the answer does not lead to /"
}
ppress "Spec queue" 12 Up "spec Up"
specs_are "12 11" "spec Up"
order_is "13" "spec Up: the queue"
newest "spec-queue: #12 moved to position 1 of 2" "spec Up"
ppress "Spec queue" 12 Down "spec Down"
specs_are "11 12" "spec Down"
newest "spec-queue: #12 moved to position 2 of 2" "spec Down"
ppress "Spec queue" 12 Remove "spec Remove"
specs_are "11" "spec Remove"
newest "spec-queue: #12 removed; 1 left" "spec Remove"
ppress "Not in the queue" 15 Add "spec Add"
specs_are "11 15" "spec Add"
order_is "13" "spec Add: the queue"
newest "spec-queue: #15 added at position 2 of 2" "spec Add"
for body in "change=pass+11" "change=add+12%3B+remove+11" "change=remove+11&change=remove+15" "status=remove+11"; do
  no_change 400 "spec queue form: the body '$body'" POST /spec-queue "$body"
done
no_change 400 "queue form: pass is no value" POST /queue "change=pass+13"
no_change 403 "spec queue form: a foreign Origin" POST /spec-queue "change=remove+11" "http://pages.example.com"
specs_are "11 15" "spec queue form: the refused requests"

echo "== spec-queue pass: the story leaves the spec queue and stands at the end of the queue, the same in both settings"
for setting in "$APPROVAL_ON" "$APPROVAL_OFF"; do
  cfg "$setting"
  rm -rf "$main/.git/nightmill"
  sync_run; want_code 0 "pass: the sync"
  queue_run add 13; spec_run add 11; spec_run add 12; says "spec-queue: #12 added at position 2 of 2" "pass: setup"
  spec_run pass 11; says "spec-queue: #11 passed on to the queue at position 2 of 2" "pass ($setting)"
  quiet_gh "pass"
  order_is "13 11" "pass: the queue"
  specs_are "12" "pass: the spec queue"
  # one that the queue has already only leaves, with the line of remove
  q "INSERT INTO queue (issue, position) VALUES (12, 3)" >/dev/null
  spec_run pass 12; says "spec-queue: #12 removed; 0 left" "pass: already in the queue"
  quiet_gh "pass: already in the queue"
  order_is "13 11 12" "pass: already in the queue"
  s_refused "spec-queue: refused: #15 is not in the spec queue" "pass: not queued" pass 15
  quiet_gh "pass: not queued"
  order_is "13 11 12" "pass: not queued"
done

echo "== sync: an entry stands in the queue its status puts it in, in both settings"
moves149="$tmp/moves-board.json"
py -c 'import json, sys
items = []
for n, status, label in ((1, "Ready", "story"), (2, "Spec", "story"), (3, "Approved", "story"), (4, "In progress", "story"),
                         (5, "Review", "story"), (6, "Done", "story"), (7, "Ready", "bug"), (8, "Ready", "epic"),
                         (9, "Backlog", "story"), (10, "Spec review", "story"), (11, "Ready", "story"),
                         (12, "Approved", "story"), (13, "Approved", "story"), (14, "Spec review", "story")):
    item = {"id": "PVTI_%d" % n, "type": "ISSUE", "number": n, "title": "[Story] M%d" % n, "status": status, "labels": [label]}
    if status == "Done":
        item.update(state="CLOSED", stateReason="COMPLETED")
    items.append(item)
json.dump({"fields": ["Title", "Status", "Priority", "Area", "Labels"], "items": items, "prs": []}, open(sys.argv[1], "w"))' "$moves149"
export GH_DATA="$moves149"
new_server moves149
# moves_setup <case>: a new database with both tables filled by hand
moves_setup() {
  rm -rf "$main/.git/nightmill"
  sync_run; want_code 0 "$1: the first sync"
  q "INSERT INTO queue (issue, position) VALUES (13, 1), (1, 2), (7, 3), (8, 4), (9, 5), (99, 6), (2, 7), (14, 8), (11, 9), (12, 10)" >/dev/null
  q "INSERT INTO spec_queue (issue, position) VALUES (10, 1), (3, 2), (4, 3), (5, 4), (6, 5), (11, 6), (12, 7), (98, 8)" >/dev/null
}
for setting in "$APPROVAL_ON" "$APPROVAL_OFF"; do
  cfg "$setting"
  moves_setup "the status decides"
  export GH_MODE=fail
  before="$(rows_of_queue)/$(rows_of_specs)"
  sync_run; want_code 1 "the status decides: a failed board part"
  [ "$(rows_of_queue)/$(rows_of_specs)" = "$before" ] || fail "the status decides: a failed board part moved an entry"
  unset GH_MODE
  sync_run; want_code 0 "the status decides: the sync"
  order_is "13 7 8 9 99 14 12 3 4 5" "the status decides ($setting): the queue"
  specs_are "10 6 11 98 1 2" "the status decides ($setting): the spec queue"
  load "the status decides"
  SETTING=$setting apage "the status decides" <<'PY'
import os
if "false" in os.environ["SETTING"]:
    need(numbers("Queue") == [13, 7, 8, 9, 99, 12, 3, 4, 5, 11, 98, 1, 2], "the joined queue: %s" % numbers("Queue"))
else:
    need(numbers("Implementation queue") == [13, 7, 8, 9, 99, 12, 3, 4, 5],
         "the implementation queue: %s" % numbers("Implementation queue"))
    need(numbers("Spec queue") == [11, 98, 1, 2], "the spec queue: %s" % numbers("Spec queue"))
need(numbers("Waiting for approval") == [10, 14], "waiting: %s" % numbers("Waiting for approval"))
need(not re.search(r"#6(?![0-9])", "\n".join(flat(r) for r in rows())), "#6, Done in the spec queue, is on the page")
PY
done

echo "== sync: the statuses and the moves are written in one transaction"
moves_setup "one transaction"
q "CREATE TRIGGER nm_nomove BEFORE INSERT ON spec_queue BEGIN SELECT RAISE(ABORT, 'held by the test'); END" >/dev/null
sed -e 's/"Backlog"/"Ready"/' "$moves149" > "$moves149.new" && mv "$moves149.new" "$moves149"
sync_run
want_code 1 "one transaction: a move that fails fails the board part"
is "SELECT status FROM items WHERE number = 9" "Backlog" "one transaction: the statuses without their moves"
q "DROP TRIGGER nm_nomove" >/dev/null

echo "== page, setting: whether approval is on or off, and where that comes from"
export GH_DATA="$fx/board.json"
cfg
rm -rf "$main/.git/nightmill"
sync_run; want_code 0 "setting: the sync"
new_server setting149
ON="On: you approve each spec."
OFF="Off: a story whose spec meets the conditions passes without you; every other one waits for you."
RULE="On: you approve each spec, except those that approval.byRule passes."
# from_base <branch> <what follows 'as last fetched: '>
from_base() {
  printf 'From .claude/nightmill.json on origin/%s, commit %s, as last fetched: %s' "$1" \
    "$(git -C "$main" rev-parse "origin/$1" | cut -c1-7)" "$2"
}
# setting_is <case> <first line> <second line>: the two lines of the part and the switch for the other value
setting_is() {
  load "$1"
  FIRST=$2 SECOND=$3 apage "setting: $1" <<'PY'
import os
first, second = os.environ["FIRST"], os.environ["SECOND"]
need(under("Approval of specs", 2) == [first, second], "the part says %s, %s expected" % (under("Approval of specs", 2), [first, second]))
need(LINES.index("Last sync") < LINES.index("Approval of specs") and
     all(LINES.index("Approval of specs") < LINES.index(h) for h in headings() if h in ("Queue", "Spec queue")),
     "the part does not stand between the syncs and the queues: %s" % headings())
label = "Turn approval on" if first.startswith("Off") else "Turn approval off"
forms = [n for n in root.walk() if n.tag == "form" and n.attrs.get("action") == "/approval"]
need(len(forms) == 1 and forms[0].attrs.get("method", "").lower() == "get", "no one form that opens the question")
need([flat(b) for b in forms[0].walk() if b.tag == "button"] == [label], "the switch is not '%s'" % label)
PY
}
# agrees <case> <on|off>: scripts/approval.sh --by-rule treats it the same: only with approval on and no rule does it end
# at once with the line about approval.byRule
agrees() {
  local said
  said=$(cd "$main" && PATH="$tmp/bin:$PATH" bash "$here/scripts/approval.sh" --issue 1 --by-rule 2>&1 </dev/null)
  case "$said" in *"approval.byRule is off (approval.byRule)."*) [ "$2" = on ] ;; *) [ "$2" = off ] ;; esac ||
    fail "setting: $1: approval.sh does not treat it as $2: $said"
}
setting_is absent "$ON" "$(from_base main 'approval.required is absent, and the default is true.')"
agrees absent on
cfg "$APPROVAL_ON"
setting_is true "$ON" "$(from_base main 'approval.required is true.')"
agrees true on
cfg "$APPROVAL_OFF"
setting_is false "$OFF" "$(from_base main 'approval.required is false.')"
agrees false off
cfg '"approval": { "required": "false" }'
setting_is "a text" "$ON" "$(from_base main 'approval.required is "false", which is not the boolean false.')"
agrees "a text" on
cfg '"approval": { "byRule": { "enabled": true } }'
setting_is "by rule" "$RULE" "$(from_base main 'approval.required is absent, and the default is true.')"
cfg '"approval": { "required": false, "byRule": { "enabled": true } }'
setting_is "by rule with approval off" "$OFF" "$(from_base main 'approval.required is false.')"
# a change on the remote that was not fetched does not show
other="$tmp/other149"
git clone -q -c core.autocrlf=false "$w/origin.git" "$other" 2>/dev/null
git -C "$other" config user.email t@example.com
git -C "$other" config user.name t
# push_base <file or ''> [branch]: that file as the configuration on the branch of origin, without this checkout knowing
push_base() {
  local branch=${2:-main}
  git -C "$other" fetch -q origin && git -C "$other" checkout -q -B "$branch" "origin/$branch" 2>/dev/null &&
    git -C "$other" reset -q --hard "origin/$branch" || fail "setup: the other clone"
  if [ -n "$1" ]; then cp "$1" "$other/.claude/nightmill.json"; else rm -f "$other/.claude/nightmill.json"; fi
  git -C "$other" add -A && git -C "$other" commit -q --allow-empty -m base &&
    git -C "$other" push -q origin "$branch" 2>/dev/null || fail "setup: the push of the base configuration"
}
cfg "$APPROVAL_ON"
config_text "$APPROVAL_OFF" > "$tmp/base.json"
push_base "$tmp/base.json"
setting_is "not fetched" "$ON" "$(from_base main 'approval.required is true.')"
git -C "$main" pull -q --ff-only origin main 2>/dev/null || fail "setup: pull"
setting_is "fetched" "$OFF" "$(from_base main 'approval.required is false.')"
# git.baseBranch other than the branch of origin/HEAD
cfg '"git": { "baseBranch": "dev" }'
git -C "$main" push -q origin main:refs/heads/dev 2>/dev/null || fail "setup: the branch dev"
config_text '"git": { "baseBranch": "dev" }, "approval": { "required": false }' > "$tmp/base.json"
push_base "$tmp/base.json" dev
git -C "$main" fetch -q origin
setting_is "another base branch" "$OFF" "$(from_base dev 'approval.required is false.')"
cfg "$APPROVAL_ON"

echo "== page, the question: what the switch will change, with issues and with none; it asks and does nothing else"
# question <case>: GET /approval into the page; no GitHub call, no file written
question() {
  local before
  before=$(cksum < "$db")$(git -C "$main" status --porcelain; git -C "$main" for-each-ref)
  : > "$GH_LOG"
  status_is 200 "$1: GET /approval" /approval
  [ ! -s "$GH_LOG" ] || fail "$1: GET /approval called gh: $(cat "$GH_LOG")"
  [ "$(cksum < "$db")$(git -C "$main" status --porcelain; git -C "$main" for-each-ref)" = "$before" ] ||
    fail "$1: GET /approval changed a file or a ref"
}
IFS= read -r -d '' ASK <<'PY' || true
def asks(heading, value, lines):
    need(heading in LINES, "no heading '%s':\n%s" % (heading, ALL[:3000]))
    has_line("This opens a pull request that sets approval.required to %s in .claude/nightmill.json on main. Nothing changes "
             "until you merge it and this checkout has fetched main. It is never merged by itself."
             % ("false" if value == "off" else "true"))
    for line in lines:
        has_line(line)
    has_line("This is as of the last sync of the board, 2027-01-15 08:00:00 UTC.")
    need(not [n for n in root.walk() if n.tag == "meta" and n.attrs.get("http-equiv", "").lower() == "refresh"],
         "the question reloads itself")
    forms = {}
    for form in (n for n in root.walk() if n.tag == "form"):
        for b in (n for n in form.walk() if n.tag == "button"):
            forms[flat(b)] = (form.attrs.get("method", "").lower(), form.attrs.get("action"), b.attrs.get("name"),
                              b.attrs.get("value"))
    need(sorted(forms) == ["Cancel", "Open the pull request"], "the buttons are %s" % sorted(forms))
    need(forms["Open the pull request"] == ("post", "/approval", "approval", value), "the button: %s" % (forms["Open the pull request"],))
    need(forms["Cancel"][:2] == ("get", "/"), "Cancel does not lead to /: %s" % (forms["Cancel"],))
PY
# asked <case> (Python on standard input)
asked() {
  local body
  body=$(cat)
  qpage "$1" <<< "$ASK"$'\n'"$body"
}
question_rows() {
  fill <<'PY'
item(31, "Ready"); item(32, "Ready"); item(34, "Spec review"); item(33, "Spec review")
item(41, "Approved", labels=("story", "approval-off")); item(43, "Ready", labels=("bug",))
queue(43, 41)
spec_queue(32, 31, 33)
PY
}
question_rows
question "question, off"
asked "question, off" <<'PY'
asks("Turn the approval of specs off?", "off", (
    "The two queues become one: #43, #41, then #32, #31.",
    "A story whose spec meets the conditions is then implemented without your approval, and no person reads that spec.",
    "Waiting for approval now: #33, #34. They go on waiting; /spec <n> run again lets one pass when every condition holds.",
    "The repository needs the label approval-off; without it every story still waits for you."))
PY
status_is 200 "HEAD /approval" /approval HEAD
status_is 403 "a foreign Host asks" /approval GET "pages.example.com:$PORT"
fill </dev/null
question "question, off, nothing"
asked "question, off, nothing" <<'PY'
asks("Turn the approval of specs off?", "off", (
    "The two queues become one: none, then none.",
    "Waiting for approval now: none. They go on waiting; /spec <n> run again lets one pass when every condition holds."))
PY
cfg "$APPROVAL_OFF"
question_rows
question "question, on"
asked "question, on" <<'PY'
asks("Turn the approval of specs on?", "on", (
    "The queue is separated by status. Spec queue: #32, #31. Waiting for approval: #33, #34. Implementation queue: #43, #41.",
    "At Approved with the label approval-off: #41. /next refuses each of them unless you set Approved again."))
PY
fill </dev/null
question "question, on, nothing"
asked "question, on, nothing" <<'PY'
asks("Turn the approval of specs on?", "on", (
    "The queue is separated by status. Spec queue: none. Waiting for approval: none. Implementation queue: none.",
    "At Approved with the label approval-off: none. /next refuses each of them unless you set Approved again."))
PY

echo "== page, without a base branch: no switch, on both pages, and a POST is refused"
noremote="$tmp/noremote149"
mkdir -p "$noremote/.claude"
git init -q -b main "$noremote"
config_text "$APPROVAL_OFF" > "$noremote/.claude/nightmill.json"
RUN_IN="$noremote" sync_run
want_code 0 "no remote: the sync"
serve_stop "$server147"
serve_start noremote149 "$noremote"
server147=$serve_pid
cannot="It cannot be changed here: the configuration is not on a base branch."
load "no remote"
CANNOT=$cannot apage "no remote" <<'PY'
import os
first, second = "On: you approve each spec.", ("From the working tree, because no branch of origin is known: there approval "
                                               "is always on.")
need(under("Approval of specs", 3) == [first, second, os.environ["CANNOT"]], "the part says %s" % under("Approval of specs", 3))
need(not [n for n in root.walk() if n.tag == "form" and n.attrs.get("action") == "/approval"], "a switch without a base branch")
PY
status_is 200 "no remote: GET /approval" /approval
CANNOT=$cannot page "no remote: the question" <<'PY'
import os
has_line(os.environ["CANNOT"])
need(not [n for n in root.walk() if n.tag == "button" and " ".join(text(n)) == "Open the pull request"], "a button to open")
PY
: > "$GH_LOG"
got=$(send POST /approval "approval=off")
[ "$got" = 303 ] || fail "no remote: POST /approval: status $got, 303 expected"
[ "$(gh_count "mutation createRef")" = 0 ] || fail "no remote: a mutation was sent"
load "no remote: refused"
qpage "no remote: refused" <<'PY'
need(results() and results()[0].startswith("approval: refused: "), "no refused line: %s" % results())
PY

echo "== switch: a pull request that sets the one value, by the three mutations in order, and nothing local changes"
cfg "$APPROVAL_ON"
rm -rf "$main/.git/nightmill"
sync_run; want_code 0 "switch: the sync"
apboard="$tmp/approval-board.json"
cp "$fx/board.json" "$apboard"
export GH_DATA="$apboard" GH_ORIGIN="$w/origin.git" GH_MUTATIONS="$tmp/mutations" GH_MODE_FILE="$tmp/gh.mode"
new_server switch149
# approve <on|off> <case>: the question's form: 303 to /
approve() {
  local got
  : > "$GH_LOG"; : > "$GH_MUTATIONS"
  got=$(send POST /approval "approval=$1")
  [ "$got" = 303 ] || fail "$2: POST /approval: status $got, 303 expected"
  grep -qxF 'location: /' "$tmp/headers" || fail "$2: the answer does not lead to /"
}
made() { grep '^mutation ' "$GH_LOG" | awk '{ print $2 }' | tr '\n' ' '; }
opened() { printf 'approval: pull request #777 turns it %s when you merge it: https://github.com/acme/widgets/pull/777; then run git fetch origin' "$1"; }
local_state() { git -C "$main" rev-parse HEAD; git -C "$main" for-each-ref; git -C "$main" status --porcelain; cat "$main/.claude/nightmill.json"; }
before=$(local_state)
head=$(git -C "$main" rev-parse origin/main)
approve off "pull request"
[ "$(made)" = "createRef createCommitOnBranch createPullRequest " ] || fail "pull request: the mutations are '$(made)'"
[ "$(sed -n '/^read approval /{=;q;}' "$GH_LOG")" -lt "$(sed -n '/^mutation /{=;q;}' "$GH_LOG")" ] || fail "pull request: no read before the first write"
config_text "$APPROVAL_ON" > "$tmp/old.json"
HEAD_OID=$head py - "$GH_MUTATIONS" "$tmp/old.json" <<'PY' || fail "pull request: what was sent to GitHub"
import base64, json, os, re, sys
sent = [json.loads(line) for line in open(sys.argv[1])]
old = open(sys.argv[2], "rb").read()
ref, commit, pull = (m["input"] for m in sent)
head = os.environ["HEAD_OID"]
assert ref["repositoryId"] == "R_1" and ref["oid"] == head, ref
assert re.fullmatch(r"refs/heads/chore/approval-off-\d{8}-\d{6}", ref["name"]), ref
branch = ref["name"][len("refs/heads/"):]
assert commit["expectedHeadOid"] == head, commit
assert commit["branch"].get("branchName") in (branch, None), commit
changes = commit["fileChanges"]
assert [a["path"] for a in changes["additions"]] == [".claude/nightmill.json"] and not changes.get("deletions"), changes
new = base64.b64decode(changes["additions"][0]["contents"])
assert new == old.replace(b'"required": true', b'"required": false') and new != old, new
title = "Turn the approval of specs off (approval.required false)"
assert commit["message"]["headline"] == title and pull["title"] == title, (commit["message"], pull["title"])
assert pull["baseRefName"] == "main" and pull["headRefName"] == branch and pull["repositoryId"] == "R_1", pull
assert "0012" in pull["body"] and "approval.required" in pull["body"], pull["body"]
PY
newest "$(opened off)" "pull request"
[ "$(local_state)" = "$before" ] || fail "pull request: the checkout, HEAD or a ref changed"
setting_is "after the pull request" "$ON" "$(from_base main 'approval.required is true.')"
for case in "approval=maybe" "approval=off&approval=on" "change=off" "" "approval=true"; do
  no_change 400 "in no other way: the body '$case'" POST /approval "$case"
done
no_change 403 "in no other way: no Origin" POST /approval "approval=off" "-"
no_change 403 "in no other way: a foreign Origin" POST /approval "approval=off" "http://pages.example.com"

echo "== switch, the edit: only the one value changes, in every form the configuration can have"
config_text "$APPROVAL_ON" > "$tmp/plain.json"
# edit_case <kind> <off|on> <case>: $tmp/base.json is the configuration on GitHub; the committed text is checked
edit_case() {
  push_base "$tmp/base.json"
  approve "$2" "edit: $3"
  [ "$(made)" = "createRef createCommitOnBranch createPullRequest " ] || fail "edit: $3: the mutations are '$(made)'"
  py - "$GH_MUTATIONS" "$tmp/base.json" "$1" "$2" <<'PY' || fail "edit: $3: the committed text"
import base64, json, re, sys
sent = [json.loads(line) for line in open(sys.argv[1])]
old = open(sys.argv[2], "rb").read().decode("utf-8")
new = base64.b64decode(sent[1]["input"]["fileChanges"]["additions"][0]["contents"]).decode("utf-8")
kind, value = sys.argv[3], {"off": False, "on": True}[sys.argv[4]]
want = json.loads(old)
want.setdefault("approval", {})["required"] = value
assert json.loads(new) == want, new
assert type(json.loads(new)["approval"]["required"]) is bool
word = "true" if value else "false"
eol = "\r\n" if "\r\n" in old else "\n"
if kind == "replace":
    # the last "required" of the text is the one of approval
    start = old.rindex('"required": ') + len('"required": ')
    end = start + re.match(r'true|false|"no"', old[start:]).end()
    assert new == old[:start] + word + old[end:], new
elif kind == "member":
    assert list(json.loads(new)["approval"])[0] == "required", new
    part = '"required": ' + word
    assert new.count(part) == old.count(part) + 1, new
    bare = lambda s: re.sub(r"[\s,]", "", s)
    assert bare(new.replace(part, "", 1)) == bare(old), new
    assert new.count(eol) - old.count(eol) in (0, 1), new
else:
    line = '  "approval": { "required": %s },' % word
    assert new == old.replace("{" + eol, "{" + eol + line + eol, 1), new
PY
  newest "$(opened "$2")" "edit: $3"
}
cp "$tmp/plain.json" "$tmp/base.json"; edit_case replace off "the key as true"
config_text "$APPROVAL_OFF" > "$tmp/base.json"; edit_case replace on "the key as false"
config_text '"approval": { "required": "no" }' > "$tmp/base.json"; edit_case replace off "the key as a text"
config_text '"approval": { "byRule": { "enabled": false } }' > "$tmp/base.json"; edit_case member off "approval with byRule only"
config_text '"approval": {}' > "$tmp/base.json"; edit_case member off "approval empty"
config_text > "$tmp/base.json"; edit_case line off "no approval"
config_text | awk '{ printf "%s\r\n", $0 }' > "$tmp/base.json"; edit_case line off "no approval, CRLF"
config_text "$APPROVAL_ON" | awk '{ printf "%s\r\n", $0 }' > "$tmp/base.json"; edit_case replace off "the key, CRLF"
grep -v '^  "approval": ' "$here/.claude/nightmill.json" > "$tmp/base.json"; edit_case line off "this repository's own configuration"
config_text '"x": { "required": true }, "note": "\"approval\": {", "approval": { "required": true }' > "$tmp/base.json"
edit_case replace off "a nested required and a text that looks like the key"

echo "== switch, refused and failed: each with its line, and no mutation after what did not succeed"
# refused_switch <case> <off|on> <line>: that newest line and no mutation
refused_switch() {
  approve "$2" "$1"
  [ -z "$(made)" ] || fail "$1: a mutation was sent: $(made)"
  newest "$3" "$1"
}
unsafe="approval: refused: .claude/nightmill.json on main cannot be edited safely; change approval.required by hand"
config_text '"approval": { "required": true, "required": true }' > "$tmp/base.json"; push_base "$tmp/base.json"
refused_switch "the key twice" off "$unsafe"
config_text '"approval": [ true ]' > "$tmp/base.json"; push_base "$tmp/base.json"
refused_switch "approval is a list" off "$unsafe"
printf '{ "approval": { "required": true },, }\n' > "$tmp/base.json"; push_base "$tmp/base.json"
refused_switch "invalid JSON" off "$unsafe"
push_base ""
refused_switch "the file is missing" off "$unsafe"
push_base "$tmp/plain.json"
echo cut > "$GH_MODE_FILE"
refused_switch "the file is cut" off "$unsafe"
rm -f "$GH_MODE_FILE"
config_text "$APPROVAL_OFF" > "$tmp/base.json"; push_base "$tmp/base.json"
refused_switch "off already" off "approval: refused: it is already off on main; run git fetch origin"
push_base "$tmp/plain.json"
refused_switch "on already" on "approval: refused: it is already on on main; run git fetch origin"
py -c 'import json, sys
d = json.load(open(sys.argv[1]))
d["prs"] += [{"number": 900, "title": "switch", "state": "OPEN", "head": "chore/approval-off-20270101-000000", "at": "2027-01-10T00:00:00Z"}]
json.dump(d, open(sys.argv[1], "w"))' "$apboard"
refused_switch "a pull request is open" off "approval: refused: pull request #900 already does this: https://github.com/acme/widgets/pull/900"
# one from a fork, and a closed one, do not count
py -c 'import json, sys
d = json.load(open(sys.argv[1]))
d["prs"][-1]["cross"] = True
d["prs"] += [{"number": 901, "title": "switch", "state": "CLOSED", "head": "chore/approval-off-20270101-000001", "at": "2027-01-10T00:00:00Z"}]
json.dump(d, open(sys.argv[1], "w"))' "$apboard"
approve off "a fork's pull request"
newest "$(opened off)" "a fork's pull request and a closed one do not refuse"
cp "$fx/board.json" "$apboard"
# failed_switch <mode> <mutations> <start of the line> <end of the line, with BRANCH>
failed_switch() {
  echo "$1" > "$GH_MODE_FILE"
  approve off "$1"
  rm -f "$GH_MODE_FILE"
  [ "$(made)" = "$2" ] || fail "$1: the mutations are '$(made)', '$2' expected"
  local branch end
  branch=$(sed -n 's|.*"name": "refs/heads/\(chore/approval-off-[0-9-]*\)".*|\1|p' "$GH_MUTATIONS")
  end=${4//BRANCH/$branch}
  load "$1"
  START=$3 END=$end qpage "$1" <<'PY'
import os
got = results()[0] if results() else ""
need(got.startswith(os.environ["START"]) and got.endswith(os.environ["END"]), "the line is '%s'" % got)
need(is_error(got), "a failure is not marked as an error")
PY
}
failed_switch failread "" "approval: failed: " "boom in the read; nothing was changed"
failed_switch failref "createRef " "approval: failed: " "boom in createRef; nothing was changed"
failed_switch failcommit "createRef createCommitOnBranch " "approval: failed: " "boom in createCommitOnBranch; look on GitHub for the branch BRANCH"
failed_switch failpr "createRef createCommitOnBranch createPullRequest " "approval: failed: " "boom in createPullRequest; look on GitHub for the branch BRANCH"
git -C "$main" pull -q --ff-only origin main 2>/dev/null || fail "setup: pull"
cfg "$APPROVAL_ON" '"ghTimeoutSeconds": 2'
failed_switch hangref "createRef " "approval: failed: " "; look on GitHub for the branch BRANCH"
serve_stop "$server147"
unset GH_MODE_FILE GH_ORIGIN GH_MUTATIONS
export GH_DATA="$fx/board.json"

# ---------- iteration 148 (#528): one more run from the page (docs/specs/iteration-148-one-more-run-grant.md, "Tests") ----------
# What the page's markup has to be for these cases: the task table has a tenth column 'One more run'; the button is a
# <button name="grant" value="<n> <time of the stop>"> in a <form method="post" action="/grant">, in that column of the
# task's row; a time of a grant is written as in the record or as the page writes its other times.
# shellcheck source=scripts/lib/grant.sh
. "$here/scripts/lib/grant.sh"

IFS= read -r -d '' GROWS <<'PY' || true
def stop(at, n, word, why="the limit was reached"):
    line("stop", utc(at), "", "1", word, "", why, "", "", "", n)

def stop_end(at, n, stopped):
    line("stop-end", utc(at), "", utc(stopped), "", "", "", "", "", "", n)

def grant(at, n, stopped, word="cost", who="Alex"):
    line("grant", utc(at), who, utc(stopped), word, "", "", "", "", "", n)

def use(at, n, granted):
    line("grant-use", utc(at), "", "1", utc(granted), "", "", "", "", "", n)

def grant_end(at, n, granted):
    line("grant-end", utc(at), "", "", utc(granted), "", "", "", "", "", n)
PY
# grant_rows (Python on standard input): the rows of the case in the copy, and its record lines in ledger.tsv too
grant_rows() {
  local body
  body=$(cat)
  fill <<< "$GROWS"$'\n'"$body"
  rm -rf "$slots"
  mkdir -p "$slots"
  q "SELECT text FROM record ORDER BY line" > "$slots/ledger.tsv"
}
IFS= read -r -d '' GPAGE <<'PY' || true
LABEL_WITHOUT_RECORD = "stopped: the label blocked is set; the record does not say why, the issue's comments may"

def use_line(minutes=180, cost="25.00", turns=200):
    return "One more run: %d minutes; when the driver runs it, also $%s and %d turns." % (minutes, cost, turns)

def at(s):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(T0 + s))

def when(s):
    """The pattern of one time, as the record or as the page writes it."""
    return "(?:%s|%s)" % (re.escape(at(s)), re.escape(time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime(T0 + s))))

def task_row(n):
    for row in task_rows():
        if number(n).match(flat(cells(row)[0])):
            return cells(row)
    sys.exit("#%d has no row in the task table:\n%s" % (n, ALL[:3000]))

def run_cell(n):
    columns = task_row(n)
    need(len(columns) == 10, "the task table has %d columns, 10 expected, the last one 'One more run'" % len(columns))
    return columns[9]

def said(n):
    return flat(run_cell(n))

def all_buttons():
    return [b for b in root.walk() if b.tag == "button" and b.attrs.get("name") == "grant"]

def grant_buttons(n):
    found = [b for b in run_cell(n).walk() if b.tag == "button"]
    for b in found:
        need(b.attrs.get("name") == "grant", "a button of the column without the name grant: %s" % b.attrs)
        form = b.parent
        while form and form.tag != "form":
            form = form.parent
        need(form and form.attrs.get("method", "").lower() == "post" and form.attrs.get("action") == "/grant",
             "the button of #%d is not in a form that posts to /grant" % n)
    return [b.attrs.get("value") for b in found]

def button_at(n, stopped, use=None):
    need(grant_buttons(n) == ["%d %s" % (n, at(stopped))], "#%d: the buttons are %s, one with '%d %s' expected: %s"
         % (n, grant_buttons(n), n, at(stopped), said(n)))
    need((use or use_line()) in said(n), "#%d: '%s' is not beside the button: %s" % (n, use or use_line(), said(n)))

def no_button(n):
    need(grant_buttons(n) == [], "#%d has a button: %s" % (n, said(n)))
    need("One more run:" not in said(n), "#%d says what a run may use without a button: %s" % (n, said(n)))
PY
# gpage <case> (Python on standard input): assertions over the loaded page, with the helpers of the grants
gpage() {
  local body
  body=$(cat)
  qpage "$1" <<< "$GPAGE"$'\n'"$body"
}
# grant_value <number> <case>: the value of the button in the issue's row, from the page as it is loaded now
grant_value() {
  load "$2"
  py -c "$PAGE"$'\n'"$GPAGE"$'\n'"
values = grant_buttons($1)
need(len(values) == 1, '#$1 has %d buttons for one more run, 1 expected:\n%s' % (len(values), ALL[:3000]))
print(values[0])
" "$tmp/page.html" "$T0" > "$tmp/grant.value" 2>&1 || fail "$2: $(tail -c 2000 "$tmp/grant.value")"
  tr -d '\r' < "$tmp/grant.value"
}
# grant_body <value>: the form's body as a browser sends it
grant_body() {
  local body="grant=${1// /+}"
  printf '%s' "${body//:/%3A}"
}
# grant_click <value> <case>: the page's form with that value: 303 to /
grant_click() {
  local got
  got=$(send POST /grant "$(grant_body "$1")")
  [ "$got" = 303 ] || fail "$2: status $got for the click '$1', 303 expected"
  grep -qxF 'location: /' "$tmp/headers" || fail "$2: the answer to the click does not lead to /: $(cat "$tmp/headers")"
}
grant_lines() { tr -d '\r' < "$slots/ledger.tsv" 2>/dev/null | grep "^grant${tab}" || true; }
# grant_line <who> <time of the stop> <word> <issue>: the line a click at T0 appends
grant_line() {
  printf 'grant\t%s\t%s\t%s\t%s\t\t\t\t\t\t%s' "$(stamp $T0)" "$1" "$2" "$3" "$4"
}

cfg
export GH_DATA="$fx/board.json"
clock $T0
rm -rf "$main/.git/nightmill" "$slots"
sync_run; want_code 0 "grant: the sync"
new_server grant148

echo "== grant, button: a task stopped by its cost, time or turn limit has a button and what the run may use"
limit_rows() {
  grant_rows <<'PY'
item(31, "In progress", labels=("story", "blocked")); item(32, "Spec"); item(33, "Review", labels=("bug", "blocked"))
stop(-3600, 31, "cost", "#31 has spent $26.00 in headless runs")
stop(-3500, 32, "minutes", "#32 has been worked on for 181 minutes")
stop(-3400, 33, "turns", "the tester role took 151 turns")
PY
}
limit_rows
load "grant, button"
gpage "grant, button" <<'PY'
heads = [[flat(c) for c in cells(r)] for r in root.walk() if r.tag == "tr" and len(cells(r)) > 8 and
         all(c.tag == "th" for c in cells(r))]
need(heads == [["Issue", "Status", "Step", "Slot and agent", "Fix rounds", "Check rounds", "Cost", "Minutes", "Marks",
                "One more run"]], "the columns of the task table: %s" % heads)
for n, stopped, why in ((31, -3600, "#31 has spent $26.00 in headless runs"),
                        (32, -3500, "#32 has been worked on for 181 minutes"),
                        (33, -3400, "the tester role took 151 turns")):
    button_at(n, stopped)
    need("stopped by its limit: " + why in tasks()[n]["marks"], "#%d: %s" % (n, tasks()[n]["marks"]))
    need(LABEL_WITHOUT_RECORD not in tasks()[n]["marks"], "#%d has a recorded stop: %s" % (n, tasks()[n]["marks"]))
PY
cfg '"limits": { "minutesPerIssue": 10, "costPerIssueUsd": 7.5, "turnsPerRole": { "session": 50 } }'
load "grant, button, changed limits"
gpage "grant, button, changed limits" <<'PY'
button_at(31, -3600, use_line(10, "7.50", 50))
PY
for pair in 'limits.minutesPerIssue|"minutesPerIssue": "180"' 'limits.costPerIssueUsd|"costPerIssueUsd": 0' \
  'limits.turnsPerRole.session|"turnsPerRole": { "session": 0 }'; do
  key=${pair%%|*}
  cfg "\"limits\": { ${pair#*|} }"
  load "grant, button, refused $key"
  KEY=$key gpage "grant, button, refused $key" <<'PY'
import os
need(said(31) == "no run can start: %s is not usable" % os.environ["KEY"], "#31: " + said(31))
need(not all_buttons(), "a button although a limit is refused")
PY
done
cfg

echo "== grant, button: gone when the work goes on or a grant is open, back after a new stop by a limit"
grant_rows <<'PY'
for n in (31, 32, 34, 35, 36, 37):
    item(n, "In progress")
# a later step of the work
stop(-3600, 31, "cost")
take(-1800, 1, "feat/31"); step(-1790, 1, "feat/31", "implement", "next", "", 31)
# a run without slots: only the claim's stop-end line
stop(-3600, 32, "minutes"); stop_end(-1800, 32, -3600)
# an open grant
stop(-3600, 34, "turns"); grant(-3000, 34, -3600, "turns")
# a new stop by a limit after the stop-end
stop(-3600, 35, "cost"); stop_end(-1800, 35, -3600); stop(-600, 35, "cost")
# the steps that end a run do not take the button away
take(-4000, 2, "feat/36"); stop(-3600, 36, "cost")
step(-3590, 2, "feat/36", "stopped", "next", "", 36); step(-3580, 2, "feat/36", "handed-over", "next", "", 36)
step(-3570, 2, "feat/36", "done", "next", "", 36)
# a step of another issue
stop(-3600, 37, "cost"); take(-1800, 3, "feat/99"); step(-1790, 3, "feat/99", "implement", "next", "", 99)
PY
load "grant, button, gone and back"
gpage "grant, button, gone and back" <<'PY'
for n in (31, 32, 34):
    no_button(n)
button_at(35, -600)
button_at(36, -3600)
button_at(37, -3600)
for n in (31, 32):
    need(not any(m.startswith("stopped by its limit:") for m in tasks()[n]["marks"]),
         "#%d goes on and is still marked as stopped: %s" % (n, tasks()[n]["marks"]))
PY

click_rows() {
  grant_rows <<'PY'
item(31, "In progress", labels=("story", "blocked")); item(32, "In progress", labels=("story", "blocked"))
run(-4000, "31", "26.00"); run(-3900, "32", "26.00")
stop(-3600, 31, "cost"); stop(-3500, 32, "cost")
PY
}
# refused_click <value> <line> <case>: 303, the record unchanged and that newest result, marked as an error
refused_click() {
  local before
  before=$(cksum < "$slots/ledger.tsv")
  grant_click "$1" "$3"
  [ "$(cksum < "$slots/ledger.tsv")" = "$before" ] || fail "$3: the record changed: $(cat "$slots/ledger.tsv")"
  newest "$2" "$3"
  WANT=$2 gpage "$3" <<'PY'
import os
need(is_error(os.environ["WANT"]), "a refusal is not marked as an error")
PY
}
# iteration 150 (#712; docs/specs/iteration-150-one-more-run-rounds.md, "Tests"): a stop by used-up rounds
# rounds_text <word> [minutes] [cost] [turns]: exported as Python, the text beside the button of such a task
IFS= read -r -d '' RTEXT <<'PY' || true
def rounds_line(word, minutes=180, cost="25.00", turns=200):
    may = {"fix-rounds": "one fix round on the open findings and a review of the change",
           "check-rounds": "one check fix round on the red check and a review of it",
           "undone-round": "the work goes on from its last commit, with its fix rounds counted from zero"}[word]
    return "One more run: %s; %d minutes; when the driver runs it, also $%s and %d turns." % (may, minutes, cost, turns)

def rounds_button(n, stopped, text):
    button_at(n, stopped, text)
    need(said(n).count("One more run:") == 1, "#%d says more than once what a run may use: %s" % (n, said(n)))
PY
rounds_rows() {
  grant_rows <<'PY'
item(61, "In progress", labels=("story", "blocked")); item(62, "Review", labels=("story", "blocked"))
item(63, "In progress", labels=("story", "blocked"))
stop(-3600, 61, "fix-rounds", "fix rounds used up: 2 blocking findings are open on PR #12")
stop(-3500, 62, "check-rounds", "check fix rounds used up: lint is red on PR #13")
stop(-3400, 63, "undone-round", "Stopped: the implementer changed the tester's tests: tests/a.sh.")
PY
}

echo "== rounds, button: a task stopped by its fix rounds or check rounds has the button and what that run may use"
new_server grant150-button
rounds_rows
load "rounds, button"
gpage "rounds, button" <<PY
$RTEXT
for n, stopped, word, why in ((61, -3600, "fix-rounds", "fix rounds used up: 2 blocking findings are open on PR #12"),
                              (62, -3500, "check-rounds", "check fix rounds used up: lint is red on PR #13"),
                              (63, -3400, "undone-round",
                               "Stopped: the implementer changed the tester's tests: tests/a.sh.")):
    rounds_button(n, stopped, rounds_line(word))
    marks = tasks()[n]["marks"]
    need("stopped by its rounds: " + why in marks, "#%d: %s" % (n, marks))
    need(not any(m.startswith(("waits for the maintainer:", "stopped by its limit:")) for m in marks),
         "#%d: %s" % (n, marks))
    need(LABEL_WITHOUT_RECORD not in marks, "#%d has a recorded stop: %s" % (n, marks))
PY
cfg '"limits": { "minutesPerIssue": 10, "costPerIssueUsd": 7.5, "turnsPerRole": { "session": 50 } }'
load "rounds, button, changed limits"
gpage "rounds, button, changed limits" <<PY
$RTEXT
for n, stopped, word in ((61, -3600, "fix-rounds"), (62, -3500, "check-rounds"), (63, -3400, "undone-round")):
    rounds_button(n, stopped, rounds_line(word, 10, "7.50", 50))
PY
cfg '"limits": { "minutesPerIssue": 0 }'
load "rounds, button, a refused limit"
gpage "rounds, button, a refused limit" <<'PY'
for n in (61, 62, 63):
    need(said(n) == "no run can start: limits.minutesPerIssue is not usable", "#%d: %s" % (n, said(n)))
need(not all_buttons(), "a button although a limit is refused")
PY
cfg

echo "== rounds, used up: no button while a grant is open, in use or used; back after a new stop by the rounds"
new_server grant150-used
grant_rows <<'PY'
for n in (61, 62, 63, 64, 65, 66):
    item(n, "In progress")
stop(-3600, 61, "fix-rounds"); grant(-3000, 61, -3600, "fix-rounds")
stop(-3600, 62, "check-rounds"); grant(-3000, 62, -3600, "check-rounds"); use(-1800, 62, -3000)
stop(-3600, 63, "fix-rounds"); grant(-3000, 63, -3600, "fix-rounds"); use(-1800, 63, -3000); run(-600, "63", "1.00")
stop(-3600, 64, "fix-rounds"); grant(-3000, 64, -3600, "fix-rounds"); use(-1800, 64, -3000); stop(-600, 64, "check-rounds")
stop(-3600, 65, "check-rounds"); grant(-3000, 65, -3600, "check-rounds"); use(-1800, 65, -3000)
stop(-600, 65, "other", "the granted round did not finish: a rejected push")
stop(-3600, 66, "fix-rounds"); stop_end(-1800, 66, -3600)
PY
load "rounds, used up"
gpage "rounds, used up" <<PY
$RTEXT
for n in (61, 62, 63, 65, 66):
    no_button(n)
need(re.fullmatch("granted by Alex at %s; not started yet" % when(-3000), said(61)), "#61: " + said(61))
need(re.fullmatch("runs on a grant by Alex at %s, since %s" % (when(-3000), when(-1800)), said(62)), "#62: " + said(62))
rounds_button(64, -600, rounds_line("check-rounds"))
need(re.search("last grant: by Alex at %s, used at %s" % (when(-3000), when(-1800)), said(64)), "#64: " + said(64))
PY

echo "== rounds, click: one grant line with the word, who and when; no limit changes; a second click is refused"
new_server grant150-click
rounds_rows
value=$(grant_value 61 "rounds, click") || exit 1
[ "$value" = "61 $(stamp $((T0 - 3600)))" ] || fail "rounds, click: the button's value is '$value'"
config_sum=$(cksum < "$main/.claude/nightmill.json")
record=$(cat "$slots/ledger.tsv")
grant_click "$value" "rounds, click"
[ "$(tr -d '\r' < "$slots/ledger.tsv")" = "$record
$(grant_line t "$(stamp $((T0 - 3600)))" fix-rounds 61)" ] || fail "rounds, click: the record is not the old one and one grant line:
$(cat "$slots/ledger.tsv")"
[ "$(cksum < "$main/.claude/nightmill.json")" = "$config_sum" ] || fail "rounds, click: the configuration changed"
newest "grant: #61 gets one more run" "rounds, click"
gpage "rounds, click: the page at once" <<PY
$RTEXT
no_button(61)
rounds_button(62, -3500, rounds_line("check-rounds"))
need(re.fullmatch("granted by t at %s; not started yet" % when(0), said(61)), "#61: " + said(61))
PY
refused_click "$value" "grant: refused: #61 already has one more run" "rounds, the same click twice"
grant_click "62 $(stamp $((T0 - 3500)))" "rounds, click, check rounds"
grant_click "63 $(stamp $((T0 - 3400)))" "rounds, click, an undone round"
[ "$(grant_lines)" = "$(grant_line t "$(stamp $((T0 - 3600)))" fix-rounds 61)
$(grant_line t "$(stamp $((T0 - 3500)))" check-rounds 62)
$(grant_line t "$(stamp $((T0 - 3400)))" undone-round 63)" ] || fail "rounds, click: the grant lines: $(grant_lines)"
[ "$(grant_list "$slots/ledger.tsv" | tr '\n' ' ' | sed 's/ $//')" = "61 62 63" ] ||
  fail "rounds, click: the scripts see the open grants '$(grant_list "$slots/ledger.tsv")', 61 62 63 expected"
# iteration 157 (#735): the page's grant goes through companion/events.py: one event of the version 2 per click, the run
# "page", the issue in field 5, its ledger form the line above
[ -s "$slots/events.tsv" ] || fail "events agree: the grant wrote no $slots/events.tsv"
[ "$(tr -d '\r' < "$slots/events.tsv" | awk -F'\t' '$1 == "2" && $2 == "grant" && NF == 14 { print $4 "|" $5 }' | tr '\n' ' ')" = "page|61 page|62 page|63 " ] ||
  fail "events agree: the grant events are: $(cat "$slots/events.tsv")"
[ "$(tr -d '\r' < "$slots/events.tsv" | awk -F'\t' -v OFS='\t' '{ s = $2 OFS $3; for (i = 6; i <= 14; i++) s = s OFS $i; print s }')" = "$(grant_lines)" ] ||
  fail "events agree: the ledger forms of the events are not the grant lines: $(cat "$slots/events.tsv")"

# the cases of criteria 2, 3 and 6 of iteration 148, one file each: tests/companion-grant-<criterion>.part.sh
for part in "$here"/tests/companion-grant-*.part.sh; do
  [ -f "$part" ] || continue
  # shellcheck source=/dev/null
  . "$part"
done
serve_stop "$server147"
rm -rf "$slots"

echo "smoke-companion.sh: ok"
