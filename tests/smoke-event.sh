#!/usr/bin/env bash
# tests/smoke-event.sh - the event record (iteration 157, #735; docs/specs/iteration-157-event-record.md, part 1):
# schema/events.json, scripts/event.sh (--append and --read) and companion/events.py. Cases: schema, run, issue,
# refuse, append, ledger form, read old, read pairs, deleted ledger, events agree (Python 3.9 or later; skipped
# without). The clock comes from NIGHTMILL_CLOCK_FILE or --stamp, never from the system clock. Needs bash and awk.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-event.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
EV="$here/scripts/event.sh"
SCHEMA="$here/schema/events.json"
FIX="$here/tests/fixtures/events"
T=$'\t'
S1=2026-12-31T10:00:00Z

fail() { echo "FAIL: $*" >&2; exit 1; }
unset NIGHTMILL_RUN NIGHTMILL_CLOCK_FILE

[ -f "$EV" ] || fail "scripts/event.sh does not exist"
[ -f "$SCHEMA" ] || fail "schema/events.json does not exist"

# --- schema -------------------------------------------------------------------------------------------------------
# shellcheck source=scripts/lib/json.sh
. "$here/scripts/lib/json.sh"
json_load "$SCHEMA" || fail "schema: schema/events.json does not parse"
[ "$(json_get version)" = 2 ] || fail "schema: version is '$(json_get version)', 2 expected"
kinds="take step free run tokens launch retro stop stop-end grant grant-use grant-end"
[ "$(json_keys kinds | tr '\n' ' ' | sed 's/ $//')" = "$(printf '%s\n' $kinds | sort | tr '\n' ' ' | sed 's/ $//')" ] ||
  [ "$(json_keys kinds | tr '\n' ' ' | sed 's/ $//')" = "$kinds" ] || fail "schema: the kinds are '$(json_keys kinds | tr '\n' ' ')'"
[ "$(json_len kinds)" = 12 ] || fail "schema: $(json_len kinds) kinds, 12 expected"
[ "$(json_len common)" = 5 ] || fail "schema: common holds $(json_len common) entries, 5 expected"
for k in $kinds; do
  [ "$(json_len "kinds.$k.fields")" = 9 ] || fail "schema: $k has $(json_len "kinds.$k.fields") field entries, 9 expected"
  [ -n "$(json_get "kinds.$k.description")" ] || fail "schema: $k has no description"
  json_has "kinds.$k.issue" || fail "schema: $k has no issue member"
  names=""
  i=0
  while [ "$i" -lt 9 ]; do
    p="kinds.$k.fields[$i]"
    if [ "$(json_kind "$p")" != null ]; then
      n=$(json_get "$p.name"); t=$(json_get "$p.type")
      [ -n "$n" ] || fail "schema: $p has no name"
      [ -n "$(json_get "$p.description")" ] || fail "schema: $p has no description"
      case $t in whole|list|stamp|word|text) ;; *) fail "schema: $p has the type '$t'" ;; esac
      if [ "$t" = word ]; then [ "$(json_len "$p.words")" -ge 1 ] || fail "schema: $p is a word without words"; fi
      names="$names $n"
    fi
    i=$((i + 1))
  done
  if [ "$(json_kind "kinds.$k.issue")" != null ]; then
    case "$names " in *" $(json_get "kinds.$k.issue") "*) ;; *) fail "schema: the issue of $k names no field of it" ;; esac
  fi
done
[ "$(json_kind kinds.take.issue)" = null ] || fail "schema: take has an issue"
[ "$(json_get kinds.launch.issue)" = issue ] || fail "schema: the issue of launch is '$(json_get kinds.launch.issue)'"

# --- helpers ------------------------------------------------------------------------------------------------------
n=0
newdir() { n=$((n + 1)); d="$tmp/s$n"; mkdir -p "$d"; }
count() { [ -f "$1" ] && wc -l < "$1" | tr -d ' ' || echo 0; }

# one case per kind: <kind>|<issue field of events.tsv>|<name=value ...>|<fields 3 to 11, | between>
# args are tab separated in cases below
cases() {
  printf '%s\n' \
    "take${T}-${T}slot=2${T}branch=feat/a${T}name=take${T}from=2026-12-31T09:59:00Z${T}to=$S1" \
    "step${T}41${T}slot=2${T}branch=feat/a${T}step=implement${T}skill=next${T}role=worker${T}criterion=c1${T}round=1${T}issue=41" \
    "free${T}41${T}slot=2${T}branch=feat/a${T}name=released${T}pr=9${T}from=2026-12-31T09:00:00Z${T}to=$S1${T}issues=41" \
    "run${T}41${T}driver=2026-12-31T09:00:00Z${T}step=1${T}prompt=p.md${T}issues=41${T}ended=ok${T}from=2026-12-31T09:01:00Z${T}duration=5m00s${T}cost=1.20${T}turns=30" \
    "tokens${T}41${T}driver=2026-12-31T09:00:00Z${T}step=1${T}issues=41${T}source=usage${T}model=opus${T}input=1${T}output=2${T}cacheRead=3${T}cacheWrite=4" \
    "launch${T}41${T}stepStart=2026-12-31T09:00:00Z${T}slot=2${T}role=worker${T}model=opus${T}turns=5${T}tokens=9${T}ms=1200${T}issue=41${T}cost=0.5" \
    "retro${T}-${T}started=2026-12-31T09:00:00Z${T}scope=both${T}epic=7${T}filed=3" \
    "stop${T}41${T}stepStart=2026-12-31T09:00:00Z${T}slot=2${T}word=cost${T}text=over the limit${T}issue=41" \
    "stop-end${T}41${T}stopAt=2026-12-31T09:30:00Z${T}issue=41" \
    "grant${T}41${T}who=Alex${T}stopAt=2026-12-31T09:30:00Z${T}word=turns${T}issue=41" \
    "grant-use${T}41${T}stepStart=2026-12-31T09:00:00Z${T}grantAt=2026-12-31T09:31:00Z${T}issue=41" \
    "grant-end${T}41${T}grantAt=2026-12-31T09:31:00Z${T}issue=41"
}
# the twelve cases' expected fields 3 to 11
exp_fields() {
  case $1 in
    take) printf '2\tfeat/a\ttake\t\t\t\t2026-12-31T09:59:00Z\t%s\t' "$S1" ;;
    step) printf '2\tfeat/a\timplement\tnext\tworker\tc1\t1\t\t41' ;;
    free) printf '2\tfeat/a\treleased\t\t\t9\t2026-12-31T09:00:00Z\t%s\t41' "$S1" ;;
    run) printf '2026-12-31T09:00:00Z\t1\tp.md\t41\tok\t2026-12-31T09:01:00Z\t5m00s\t1.20\t30' ;;
    tokens) printf '2026-12-31T09:00:00Z\t1\t41\tusage\topus\t1\t2\t3\t4' ;;
    launch) printf '2026-12-31T09:00:00Z\t2\tworker\topus\t5\t9\t1200\t41\t0.5' ;;
    retro) printf '2026-12-31T09:00:00Z\tboth\t7\t3\t\t\t\t\t' ;;
    stop) printf '2026-12-31T09:00:00Z\t2\tcost\t\tover the limit\t\t\t\t41' ;;
    stop-end) printf '\t2026-12-31T09:30:00Z\t\t\t\t\t\t\t41' ;;
    grant) printf 'Alex\t2026-12-31T09:30:00Z\tturns\t\t\t\t\t\t41' ;;
    grant-use) printf '2026-12-31T09:00:00Z\t2026-12-31T09:31:00Z\t\t\t\t\t\t\t41' ;;
    grant-end) printf '\t2026-12-31T09:31:00Z\t\t\t\t\t\t\t41' ;;
  esac
}

# --- append, ledger form --------------------------------------------------------------------------------------------
newdir; slots=$d
: > "$tmp/exp-events"; : > "$tmp/exp-ledger"
while IFS="$T" read -r kind issue rest; do
  # shellcheck disable=SC2046
  args=(); IFS=$'\t' read -r -a args <<< "$rest"
  bash "$EV" --append "$kind" --slots "$slots" --run x --stamp "$S1" "${args[@]}" > "$tmp/out" 2> "$tmp/err"
  rc=$?
  [ "$rc" = 0 ] || fail "append $kind: exit $rc: $(cat "$tmp/err")"
  [ ! -s "$tmp/out" ] || fail "append $kind: standard output not empty"
  [ ! -s "$tmp/err" ] || fail "append $kind: standard error not empty"
  f=$(exp_fields "$kind")
  [ "$issue" != - ] || issue=""
  printf '2\t%s\t%s\t%s\t%s\t%s\n' "$kind" "$S1" x "$issue" "$f" >> "$tmp/exp-events"
  printf '%s\t%s\t%s\n' "$kind" "$S1" "$f" >> "$tmp/exp-ledger"
done < <(cases)
cmp -s "$slots/events.tsv" "$tmp/exp-events" || fail "append: events.tsv differs: $(diff "$tmp/exp-events" "$slots/events.tsv" | head -5)"
cmp -s "$slots/ledger.tsv" "$tmp/exp-ledger" || fail "ledger form: ledger.tsv differs: $(diff "$tmp/exp-ledger" "$slots/ledger.tsv" | head -5)"
[ "$(awk -F'\t' '{print NF}' "$slots/events.tsv" | sort -u)" = 14 ] || fail "append: a line of events.tsv has not 14 fields"
[ "$(awk -F'\t' '{print NF}' "$slots/ledger.tsv" | sort -u)" = 11 ] || fail "ledger form: a line of ledger.tsv has not 11 fields"

# --- the stamp from the clock file ----------------------------------------------------------------------------------
newdir
echo 1794038400 > "$tmp/clock"
NIGHTMILL_CLOCK_FILE="$tmp/clock" bash "$EV" --append retro --slots "$d" started=2026-11-07T07:00:00Z scope=ci epic=1 filed=0 ||
  fail "clock: append failed"
[ "$(awk -F'\t' '{print $3}' "$d/events.tsv")" = 2026-11-07T08:00:00Z ] || fail "clock: stamp is '$(cut -f3 "$d/events.tsv")'"
[ "$(awk -F'\t' '{print $2}' "$d/ledger.tsv")" = 2026-11-07T08:00:00Z ] || fail "clock: the ledger stamp"

# --- run -------------------------------------------------------------------------------------------------------------
runof() { awk -F'\t' '{print $4}' "$1/events.tsv" | tail -n 1; }
newdir
bash "$EV" --append retro --slots "$d" --stamp "$S1" started="$S1" scope=ci epic=1 filed=0 || fail "run: append"
[ "$(runof "$d")" = interactive ] || fail "run: default is '$(runof "$d")', interactive expected"
NIGHTMILL_RUN=drive-2026-12-31T16:50:40Z-3 bash "$EV" --append retro --slots "$d" --stamp "$S1" started="$S1" scope=ci epic=1 filed=0 || fail "run: env append"
[ "$(runof "$d")" = drive-2026-12-31T16:50:40Z-3 ] || fail "run: env gives '$(runof "$d")'"
NIGHTMILL_RUN=drive-2026-12-31T16:50:40Z-3 bash "$EV" --append retro --slots "$d" --stamp "$S1" --run x started="$S1" scope=ci epic=1 filed=0 || fail "run: --run append"
[ "$(runof "$d")" = x ] || fail "run: --run does not beat the variable"
before=$(cat "$d/events.tsv" "$d/ledger.tsv")
for bad in v1-3 'a b' '-x'; do
  NIGHTMILL_RUN=$bad bash "$EV" --append retro --slots "$d" --stamp "$S1" started="$S1" scope=ci epic=1 filed=0 2> "$tmp/err"
  rc=$?
  [ "$rc" = 2 ] || fail "run: NIGHTMILL_RUN='$bad' exit $rc, 2 expected"
  [ "$(grep -c '^event: ' "$tmp/err")" = 1 ] || fail "run: NIGHTMILL_RUN='$bad' one event: line expected: $(cat "$tmp/err")"
  [ "$(cat "$d/events.tsv" "$d/ledger.tsv")" = "$before" ] || fail "run: NIGHTMILL_RUN='$bad' wrote something"
done
for bad in '' v1-3 'a b'; do
  bash "$EV" --append retro --slots "$d" --stamp "$S1" --run "$bad" started="$S1" scope=ci epic=1 filed=0 2> /dev/null
  [ "$?" = 2 ] || fail "run: --run '$bad' not refused with 2"
  [ "$(cat "$d/events.tsv" "$d/ledger.tsv")" = "$before" ] || fail "run: --run '$bad' wrote something"
done

# --- issue -----------------------------------------------------------------------------------------------------------
issueof() { awk -F'\t' '{print $5}' "$1/events.tsv" | tail -n 1; }
newdir
bash "$EV" --append launch --slots "$d" --stamp "$S1" stepStart="$S1" slot=1 role=worker model=m turns=1 tokens=1 ms=1 issue=21 cost=1 || fail "issue: launch"
[ "$(issueof "$d")" = 21 ] || fail "issue: launch gives '$(issueof "$d")'"
bash "$EV" --append run --slots "$d" --stamp "$S1" driver="$S1" step=1 prompt=p issues=12,13 ended=ok from="$S1" duration=1s cost=1 turns=1 || fail "issue: run 2"
[ -z "$(issueof "$d")" ] || fail "issue: two issues give '$(issueof "$d")', empty expected"
bash "$EV" --append run --slots "$d" --stamp "$S1" driver="$S1" step=1 prompt=p issues=12 ended=ok from="$S1" duration=1s cost=1 turns=1 || fail "issue: run 1"
[ "$(issueof "$d")" = 12 ] || fail "issue: one issue gives '$(issueof "$d")'"
bash "$EV" --append take --slots "$d" --stamp "$S1" --issue 7 slot=1 branch=b name=take from="$S1" to="$S1" || fail "issue: take"
[ "$(issueof "$d")" = 7 ] || fail "issue: --issue gives '$(issueof "$d")'"
before=$(cat "$d/events.tsv" "$d/ledger.tsv")
for bad in 0 x 1000000000 -1 ''; do
  bash "$EV" --append take --slots "$d" --stamp "$S1" --issue "$bad" slot=1 branch=b name=take 2> "$tmp/err"
  [ "$?" = 2 ] || fail "issue: --issue '$bad' not refused with 2"
  [ "$(cat "$d/events.tsv" "$d/ledger.tsv")" = "$before" ] || fail "issue: --issue '$bad' wrote something"
done

# --- refuse ----------------------------------------------------------------------------------------------------------
newdir; slots=$d
printf 'keep\n' > "$slots/ledger.tsv"; printf 'keep\n' > "$slots/events.tsv"
refuse() { # refuse WHY ARGS...
  local why=$1; shift
  bash "$EV" --append "$@" > "$tmp/out" 2> "$tmp/err"
  rc=$?
  [ "$rc" = 2 ] || fail "refuse $why: exit $rc, 2 expected"
  [ "$(wc -l < "$tmp/err" | tr -d ' ')" = 1 ] || fail "refuse $why: one line on standard error expected: $(cat "$tmp/err")"
  case $(cat "$tmp/err") in event:*|usage:*) ;; *) fail "refuse $why: the line is '$(cat "$tmp/err")'" ;; esac
  [ ! -s "$tmp/out" ] || fail "refuse $why: standard output not empty"
  [ "$(cat "$slots/ledger.tsv")" = keep ] && [ "$(cat "$slots/events.tsv")" = keep ] || fail "refuse $why: a file changed"
}
refuse "unknown kind" nothing --slots "$slots" --stamp "$S1" a=b
refuse "unknown name" take --slots "$slots" --stamp "$S1" bogus=1
refuse "name twice" take --slots "$slots" --stamp "$S1" slot=1 slot=2
refuse "slot not whole" take --slots "$slots" --stamp "$S1" slot=x
refuse "word not in words" free --slots "$slots" --stamp "$S1" name=other
refuse "take name" take --slots "$slots" --stamp "$S1" name=released
refuse "tab in value" take --slots "$slots" --stamp "$S1" "branch=a${T}b"
refuse "line feed in value" take --slots "$slots" --stamp "$S1" "branch=a
b"
refuse "carriage return" take --slots "$slots" --stamp "$S1" "branch=a"$'\r'
refuse "control char" take --slots "$slots" --stamp "$S1" "branch=a"$'\001'
refuse "list type" run --slots "$slots" --stamp "$S1" issues=1,x
refuse "stamp type" take --slots "$slots" --stamp "$S1" from=yesterday
refuse "stamp date only" take --slots "$slots" --stamp 2026-12-31 slot=1
refuse "no slots" take --stamp "$S1" slot=1
refuse "issue zero" take --slots "$slots" --stamp "$S1" --issue 0
refuse "whole too long" take --slots "$slots" --stamp "$S1" slot=1234567890123456
# a value is split at the first =
bash "$EV" --append step --slots "$slots" --stamp "$S1" slot=1 branch=a=b step=s || fail "split: append"
[ "$(tail -n 1 "$slots/events.tsv" | cut -f7)" = 'a=b' ] || fail "split: branch is '$(tail -n 1 "$slots/events.tsv" | cut -f7)'"

# --- a missing folder, an unwritable ledger ---------------------------------------------------------------------------
out=$(bash "$EV" --append retro --slots "$tmp/nofolder" --stamp "$S1" started="$S1" scope=ci epic=1 filed=0 2>&1 >/dev/null)
rc=$?
[ "$rc" = 1 ] || fail "missing folder: exit $rc, 1 expected"
[ "$out" = "event: the record was not written (no folder $tmp/nofolder)" ] || fail "missing folder: note is '$out'"
[ ! -e "$tmp/nofolder" ] || fail "missing folder: it was created"
newdir
mkdir "$d/ledger.tsv"
out=$(bash "$EV" --append retro --slots "$d" --stamp "$S1" started="$S1" scope=ci epic=1 filed=0 2>&1 >/dev/null)
rc=$?
[ "$rc" = 1 ] || fail "unwritable ledger: exit $rc, 1 expected"
case $out in "event: the record was not written ("*")") ;; *) fail "unwritable ledger: note is '$out'" ;; esac
[ "$(count "$d/events.tsv")" = 1 ] || fail "unwritable ledger: the events.tsv line should be written"

# --- read old: a ledger.tsv of the previous version only --------------------------------------------------------------
newdir; slots=$d
cp "$FIX/v1/ledger.tsv" "$slots/ledger.tsv"
bash "$EV" --read --slots "$slots" --form events > "$tmp/o" 2> "$tmp/e" || fail "read old: exit $?"
[ "$(count "$tmp/o")" = 12 ] || fail "read old: $(count "$tmp/o") events, 12 expected"
[ "$(cat "$tmp/e")" = "event: skipped 2 malformed lines of $slots/ledger.tsv" ] || fail "read old: standard error is '$(cat "$tmp/e")'"
[ "$(awk -F'\t' '{print NF}' "$tmp/o" | sort -u)" = 14 ] || fail "read old: lines have not 14 fields"
[ "$(cut -f1 "$tmp/o" | sort -u)" = 1 ] || fail "read old: version is not 1 for each"
[ "$(sed -n 1p "$tmp/o" | cut -f1-8)" = "1${T}take${T}2026-11-07T08:00:00Z${T}v1-1${T}${T}2${T}feat/a${T}take" ] || fail "read old: take line is '$(sed -n 1p "$tmp/o")'"
[ "$(sed -n 2p "$tmp/o" | cut -f4,5)" = "v1-2${T}41" ] || fail "read old: step run/issue '$(sed -n 2p "$tmp/o" | cut -f4,5)'"
[ "$(sed -n 3p "$tmp/o" | cut -f4,5)" = "v1-3${T}41" ] || fail "read old: run run/issue"
[ "$(sed -n 4p "$tmp/o" | cut -f4,5)" = "v1-4${T}" ] || fail "read old: tokens with two issues: '$(sed -n 4p "$tmp/o" | cut -f4,5)'"
[ "$(sed -n 11p "$tmp/o" | cut -f4,5)" = "v1-11${T}" ] || fail "read old: retro run/issue"
[ "$(sed -n 12p "$tmp/o" | cut -f2,4,5)" = "free${T}v1-12${T}41" ] || fail "read old: free line '$(sed -n 12p "$tmp/o")'"
bash "$EV" --read --slots "$slots" > "$tmp/o2" 2>/dev/null || fail "read old: default form"
cmp -s "$tmp/o" "$tmp/o2" || fail "read old: the default form is not events"
bash "$EV" --read --slots "$slots" --form ledger > "$tmp/o" 2> "$tmp/e" || fail "read old ledger: exit $?"
cmp -s "$tmp/o" "$slots/ledger.tsv" || fail "read old: --form ledger is not the file"
[ ! -s "$tmp/e" ] || fail "read old: --form ledger prints on standard error"
# both files missing, an empty folder
newdir
out=$(bash "$EV" --read --slots "$d" 2>&1); rc=$?
[ "$rc" = 0 ] && [ -z "$out" ] || fail "read empty: exit $rc, output '$out'"

# --- read pairs ------------------------------------------------------------------------------------------------------
newdir; slots=$d
v1a="take${T}2026-11-07T08:00:00Z${T}1${T}b${T}take${T}${T}${T}${T}2026-11-07T07:00:00Z${T}2026-11-07T08:00:00Z${T}"
v1b="free${T}2026-11-07T08:20:00Z${T}1${T}b${T}released${T}${T}${T}3${T}2026-11-07T08:00:00Z${T}2026-11-07T08:20:00Z${T}"
printf '%s\n' "$v1a" > "$slots/ledger.tsv"
bash "$EV" --append step --slots "$slots" --stamp "$S1" --run r1 slot=1 branch=b step=s1 issue=5 || fail "pairs: a"
printf '%s\n' "$v1b" >> "$slots/ledger.tsv"
bash "$EV" --append step --slots "$slots" --stamp "$S1" --run r2 slot=1 branch=b step=s2 issue=6 || fail "pairs: b"
# an event without a twin: remove the last ledger line
bash "$EV" --append step --slots "$slots" --stamp "$S1" --run r3 slot=1 branch=b step=s3 issue=7 || fail "pairs: c"
sed '$d' "$slots/ledger.tsv" > "$tmp/l" && cp "$tmp/l" "$slots/ledger.tsv"
bash "$EV" --read --slots "$slots" --form ledger > "$tmp/o" 2>&1 || fail "pairs: ledger form"
{ cat "$slots/ledger.tsv"; printf 'step\t%s\t1\tb\ts3\t\t\t\t\t\t7\n' "$S1"; } > "$tmp/exp"
cmp -s "$tmp/o" "$tmp/exp" || fail "pairs: --form ledger: $(diff "$tmp/exp" "$tmp/o" | head -5)"
bash "$EV" --read --slots "$slots" --form events > "$tmp/o" 2>&1 || fail "pairs: events form"
[ "$(count "$tmp/o")" = 5 ] || fail "pairs: $(count "$tmp/o") entries, 5 expected"
[ "$(cut -f1,4 "$tmp/o" | tr '\t\n' '/ ')" = "1/v1-1 2/r1 1/v1-3 2/r2 2/r3 " ] || fail "pairs: versions and runs '$(cut -f1,4 "$tmp/o" | tr '\t\n' '/ ')'"
# two identical ledger lines and one event: one paired, one read as version 1
newdir; slots=$d
bash "$EV" --append retro --slots "$slots" --stamp "$S1" --run r1 started="$S1" scope=ci epic=1 filed=0 || fail "twins: append"
cat "$slots/ledger.tsv" "$slots/ledger.tsv" > "$tmp/l" && cp "$tmp/l" "$slots/ledger.tsv"
bash "$EV" --read --slots "$slots" --form events > "$tmp/o" 2>&1 || fail "twins: read"
[ "$(cut -f1,4 "$tmp/o" | tr '\t\n' '/ ')" = "2/r1 1/v1-2 " ] || fail "twins: '$(cut -f1,4 "$tmp/o" | tr '\t\n' '/ ')'"
# a carriage return at the end of a ledger line still pairs
newdir; slots=$d
bash "$EV" --append retro --slots "$slots" --stamp "$S1" --run r1 started="$S1" scope=ci epic=1 filed=0 || fail "crlf: append"
sed 's/$/\r/' "$slots/ledger.tsv" > "$tmp/l" && cp "$tmp/l" "$slots/ledger.tsv"
[ "$(bash "$EV" --read --slots "$slots" --form events 2>&1 | cut -f1,4 | tr '\t\n' '/ ')" = "2/r1 " ] || fail "crlf: not paired"
# a last ledger line without a line feed is printed as it is, last
newdir; slots=$d
printf '%s\n%s' "$v1a" "$v1b" > "$slots/ledger.tsv"
bash "$EV" --read --slots "$slots" --form ledger > "$tmp/o" 2>&1 || fail "no lf: read"
cmp -s "$tmp/o" "$slots/ledger.tsv" || fail "no lf: --form ledger changes the file"

# --- deleted ledger: only events.tsv ----------------------------------------------------------------------------------
newdir; slots=$d
for s in a b c; do
  bash "$EV" --append step --slots "$slots" --stamp "$S1" --run "r-$s" slot=1 branch=b step="$s" issue=3 || fail "deleted: append"
done
rm -f "$slots/ledger.tsv"
bash "$EV" --read --slots "$slots" --form events > "$tmp/o" 2>&1 || fail "deleted: events form"
[ "$(cut -f4 "$tmp/o" | tr '\n' ' ')" = "r-a r-b r-c " ] || fail "deleted: runs '$(cut -f4 "$tmp/o" | tr '\n' ' ')'"
bash "$EV" --read --slots "$slots" --form ledger > "$tmp/o" 2>&1 || fail "deleted: ledger form"
[ "$(cut -f5 "$tmp/o" | tr '\n' ' ')" = "a b c " ] || fail "deleted: ledger entries '$(cut -f5 "$tmp/o" | tr '\n' ' ')'"
# an event of another version or a short line in events.tsv is skipped
printf '3\tstep\t%s\tr\t\ta\n' "$S1" >> "$slots/events.tsv"
[ "$(bash "$EV" --read --slots "$slots" --form events 2> "$tmp/e" | cut -f4 | tr '\n' ' ')" = "r-a r-b r-c " ] || fail "deleted: bad lines were not skipped"
grep -q "^event: skipped 1 malformed lines of $slots/events.tsv\$" "$tmp/e" || fail "deleted: skip note is '$(cat "$tmp/e")'"
# usage errors
bash "$EV" --bogus > /dev/null 2>&1; [ "$?" = 2 ] || fail "usage: an unknown flag is not exit 2"
bash "$EV" > /dev/null 2>&1; [ "$?" = 2 ] || fail "usage: no flag is not exit 2"
bash "$EV" --read > /dev/null 2>&1; [ "$?" = 2 ] || fail "usage: --read without --slots is not exit 2"

# --- events agree: companion/events.py gives the bytes event.sh gives -------------------------------------------------
PY=""
for p in python3 python; do
  if $p -c 'import sys, sqlite3; sys.exit(0 if sys.version_info[:2] >= (3, 9) else 1)' >/dev/null 2>&1; then PY=$p; break; fi
done
if [ -z "$PY" ]; then
  echo "smoke-event.sh: events agree skipped (no Python 3.9 with sqlite3)"
else
  [ -f "$here/companion/events.py" ] || fail "events agree: companion/events.py does not exist"
  newdir; sh_dir=$d
  newdir; py_dir=$d
  cases > "$tmp/cases"
  while IFS="$T" read -r kind issue rest; do
    args=(); IFS=$'\t' read -r -a args <<< "$rest"
    bash "$EV" --append "$kind" --slots "$sh_dir" --run page --stamp "$S1" "${args[@]}" || fail "events agree: event.sh $kind"
  done < "$tmp/cases"
  cat > "$tmp/agree.py" <<'PYEOF'
import sys
sys.path.insert(0, sys.argv[1] + "/companion")
import events
folder, cases = sys.argv[2], sys.argv[3]
for line in open(cases, encoding="utf-8").read().split("\n"):
    if not line:
        continue
    parts = line.split("\t")
    kind, issue = parts[0], parts[1]
    fields = dict(p.split("=", 1) for p in parts[2:])
    events.append(folder, kind, fields, "page", int(issue) if issue != "-" else None, "2026-12-31T10:00:00Z")
refusals = [
    ("nothing", {}, "page", None, "2026-12-31T10:00:00Z"),
    ("take", {"bogus": "1"}, "page", None, "2026-12-31T10:00:00Z"),
    ("take", {"slot": "x"}, "page", None, "2026-12-31T10:00:00Z"),
    ("free", {"name": "other"}, "page", None, "2026-12-31T10:00:00Z"),
    ("take", {"branch": "a\tb"}, "page", None, "2026-12-31T10:00:00Z"),
    ("take", {"branch": "a\nb"}, "page", None, "2026-12-31T10:00:00Z"),
    ("take", {}, "page", None, "2026-12-31"),
    ("take", {}, "page", 0, "2026-12-31T10:00:00Z"),
    ("take", {}, "v1-3", None, "2026-12-31T10:00:00Z"),
    ("take", {}, "a b", None, "2026-12-31T10:00:00Z"),
    ("take", {}, "", None, "2026-12-31T10:00:00Z"),
]
for kind, fields, run, issue, stamp in refusals:
    try:
        events.append(folder, kind, fields, run, issue, stamp)
    except Exception as e:
        if not str(e):
            print("refusal without a reason: %r" % (kind,))
            sys.exit(1)
        continue
    print("not refused: %r %r %r %r %r" % (kind, fields, run, issue, stamp))
    sys.exit(1)
PYEOF
  $PY -I "$tmp/agree.py" "$here" "$py_dir" "$tmp/cases" || fail "events agree: events.py"
  cmp -s "$sh_dir/events.tsv" "$py_dir/events.tsv" || fail "events agree: events.tsv differs: $(diff "$sh_dir/events.tsv" "$py_dir/events.tsv" | head -5)"
  cmp -s "$sh_dir/ledger.tsv" "$py_dir/ledger.tsv" || fail "events agree: ledger.tsv differs: $(diff "$sh_dir/ledger.tsv" "$py_dir/ledger.tsv" | head -5)"
  # the reader of events.py: the same entries as event.sh, in both forms, over the old fixture and over the pairs
  newdir; rd=$d
  cp "$FIX/v1/ledger.tsv" "$rd/ledger.tsv"
  cat "$sh_dir/events.tsv" >> "$rd/events.tsv"
  cat > "$tmp/read.py" <<'PYEOF'
import sys
sys.path.insert(0, sys.argv[1] + "/companion")
import events
r = events.read(sys.argv[2], sys.argv[3])
if not isinstance(r, str):
    r = "".join(line.rstrip("\n") + "\n" for line in r)
sys.stdout.write(r)
PYEOF
  for form in events ledger; do
    bash "$EV" --read --slots "$rd" --form "$form" > "$tmp/sh.out" 2>/dev/null || fail "events agree: read $form"
    $PY -I "$tmp/read.py" "$here" "$rd" "$form" > "$tmp/py.out" || fail "events agree: events.read $form"
    cmp -s "$tmp/sh.out" "$tmp/py.out" || fail "events agree: read $form differs: $(diff "$tmp/sh.out" "$tmp/py.out" | head -5)"
  done
fi

echo "smoke-event.sh: ok"
