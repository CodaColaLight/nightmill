#!/usr/bin/env bash
# tests/smoke-companion.sh - the companion's sync (iteration 140, #520; docs/specs/iteration-140-local-state-database.md,
# "Tests"): python3 companion sync against a throwaway repository with a slot folder, a fixed clock and a fake gh
# (tests/fixtures/companion/); the database is read with Python's sqlite3. Needs bash, git, awk and Python 3.9 or later
# with sqlite3, no network. tests/check.sh skips it without such a Python, unless CI is set.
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

# --- the held sync lock ---
wait "$locked_pid"; code=$?
cp "$tmp/locked.out" "$tmp/out.raw"; tr -d '\r' < "$tmp/out.raw" > "$tmp/out"
: > "$tmp/release"
want_code 1 "held lock"
line "sync: another sync is running" "held lock"
[ ! -s "$tmp/locked.gh.log" ] || fail "held lock: gh was called"

echo "smoke-companion.sh: ok"
