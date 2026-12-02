#!/usr/bin/env bash
# tests/test-fake-gh.sh - iteration 98 (#153), part 1: the shared fake-gh library tests/fake-gh.sh.
# fake_gh_log writes the arguments of one call as one line (bare word, or quoted with \\ \" \t \n \r when it holds a
# space, TAB, LF, CR, backslash or quote, or is empty); fake_gh_expect compares $GH_LOG byte for byte with an expected
# file (FAKE_GH_TMP becomes <tmp>; UPDATE_GH_CALLS_FIXTURES=1 rewrites the file). Cases: (a) one plain call, (b) every
# special argument and a decoder that reads each line back, (c) GH_LOG unset or empty, (d) an equal log, (e) a changed
# flag, a changed order, an extra call, (f) a missing expected file, (g) the rewrite, (h) FAKE_GH_TMP.
# Needs bash only, no network.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-fake-gh.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd)
LIB="$here/tests/fake-gh.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

[ -f "$LIB" ] || fail "tests/fake-gh.sh does not exist"
# shellcheck source=fake-gh.sh
. "$LIB" || fail "tests/fake-gh.sh cannot be sourced"
command -v fake_gh_log >/dev/null 2>&1 || fail "fake_gh_log is not defined by tests/fake-gh.sh"
command -v fake_gh_expect >/dev/null 2>&1 || fail "fake_gh_expect is not defined by tests/fake-gh.sh"

unset UPDATE_GH_CALLS_FIXTURES FAKE_GH_TMP
TAB=$(printf '\t')
CR=$(printf '\r')
LF=$'\n'

newlog() { GH_LOG="$tmp/log.$1"; export GH_LOG; : > "$GH_LOG"; }
logged() { cat "$GH_LOG"; } # the log as it is

echo "== (a) the line of a plain call"
newlog a
fake_gh_log project view 7 --owner acme
[ "$(od -An -c "$GH_LOG" | tr -d ' \n')" = "$(printf 'project view 7 --owner acme\n' | od -An -c | tr -d ' \n')" ] \
  || fail "(a) the line is not 'project view 7 --owner acme' and one LF: [$(logged)]"
[ "$(wc -l < "$GH_LOG" | tr -d ' ')" = 1 ] || fail "(a) not one line"
fake_gh_log api graphql -f 'query=a b'
[ "$(sed -n 2p "$GH_LOG")" = 'api graphql -f "query=a b"' ] || fail "(a) the second line (an argument with a space is quoted): [$(sed -n 2p "$GH_LOG")]"
fake_gh_log
[ "$(wc -l < "$GH_LOG" | tr -d ' ')" = 3 ] || fail "(a) a call is not one line each: [$(logged)]"
[ -z "$(sed -n 3p "$GH_LOG")" ] || fail "(a) a call with no arguments is not an empty line: [$(sed -n 3p "$GH_LOG")]"
fake_gh_log "it's" '--limit=200' '[x]|y' '.' '-'
[ "$(sed -n 4p "$GH_LOG")" = "it's --limit=200 [x]|y . -" ] || fail "(a) bare words stay bare: [$(sed -n 4p "$GH_LOG")]"

echo "== (b) special arguments, and a decoder that reads each line back"
newlog b
want_lines="$tmp/want-b.txt"
{
  printf '%s\n' '"a b"'
  printf '%s\n' '"a\tb"'
  printf '%s\n' '"x\ny"'
  printf '%s\n' '"x\ry"'
  printf '%s\n' '"a\\b"'
  printf '%s\n' '"say \"hi\""'
  printf '%s\n' '""'
} > "$want_lines"
fake_gh_log 'a b'
fake_gh_log "a${TAB}b"
fake_gh_log "x${LF}y"
fake_gh_log "x${CR}y"
fake_gh_log 'a\b'
fake_gh_log 'say "hi"'
fake_gh_log ''
cmp -s "$want_lines" "$GH_LOG" || { diff "$want_lines" "$GH_LOG" >&2; fail "(b) the lines of the special arguments differ"; }
# several arguments in one call: bare and quoted mixed, one space between them
newlog b2
fake_gh_log issue comment 7 --body ''
[ "$(logged)" = 'issue comment 7 --body ""' ] || fail "(b) an empty argument among others: [$(logged)]"

DEC=()
decode() { # decode <line>: DEC becomes the argv the line holds
  local line=$1 i=0 n c cur
  n=${#line}
  DEC=()
  while [ "$i" -lt "$n" ]; do
    c=${line:$i:1}
    if [ "$c" = " " ]; then i=$((i + 1)); continue; fi
    cur=""
    if [ "$c" = '"' ]; then
      i=$((i + 1))
      while [ "$i" -lt "$n" ]; do
        c=${line:$i:1}
        if [ "$c" = '"' ]; then break; fi
        if [ "$c" = '\' ]; then
          i=$((i + 1))
          c=${line:$i:1}
          case "$c" in
            t) cur="$cur$TAB" ;;
            n) cur="$cur$LF" ;;
            r) cur="$cur$CR" ;;
            *) cur="$cur$c" ;;
          esac
        else
          cur="$cur$c"
        fi
        i=$((i + 1))
      done
      i=$((i + 1))
    else
      while [ "$i" -lt "$n" ]; do
        c=${line:$i:1}
        [ "$c" != " " ] || break
        cur="$cur$c"
        i=$((i + 1))
      done
    fi
    DEC[${#DEC[@]}]=$cur
  done
}

roundtrip() { # roundtrip <arg>...: log one call, decode its one line, compare with the arguments
  newlog rt
  fake_gh_log "$@"
  [ "$(wc -l < "$GH_LOG" | tr -d ' ')" = 1 ] || fail "(b) the call is not one line: $(od -An -c "$GH_LOG")"
  local line k
  IFS= read -r line < "$GH_LOG"
  decode "$line"
  [ "${#DEC[@]}" = "$#" ] || fail "(b) $# arguments in, ${#DEC[@]} out of the line [$line]"
  k=0
  for a in "$@"; do
    [ "${DEC[$k]}" = "$a" ] || fail "(b) argument $k read back as [${DEC[$k]}], not [$a] (line [$line])"
    k=$((k + 1))
  done
}
roundtrip project view 7 --owner acme
roundtrip 'a b' "a${TAB}b" "x${LF}y" "x${CR}y" 'a\b' 'say "hi"' '' plain
roundtrip '\' '"' '\"' '\\' 'a\nb' '\t' ' ' "${LF}" "${TAB}" "${CR}" "${LF}${LF}"
roundtrip '' '' ''
roundtrip -f 'query=query { a(b: "c") { d } }' --expr '.[] | select(.x == "y") | .z'
roundtrip 'a\' '"b' 'c"' '"d"'

echo "== (c) GH_LOG unset or empty writes nothing"
mkdir "$tmp/c"
(
  cd "$tmp/c" || exit 1
  unset GH_LOG
  set -u
  fake_gh_log project view 7 || exit 3
  GH_LOG=""
  export GH_LOG
  fake_gh_log project view 7 || exit 4
) 2> "$tmp/c.err"
rc=$?
[ "$rc" = 0 ] || fail "(c) fake_gh_log with GH_LOG unset or empty exits $rc: $(cat "$tmp/c.err")"
[ ! -s "$tmp/c.err" ] || fail "(c) fake_gh_log with GH_LOG unset printed: $(cat "$tmp/c.err")"
[ -z "$(ls -A "$tmp/c")" ] || fail "(c) fake_gh_log with GH_LOG unset created a file: $(ls -A "$tmp/c")"

echo "== (d) an equal log: return 0 and print nothing"
newlog d
fake_gh_log project view 7 --owner acme
fake_gh_log api graphql -f 'query=a b'
printf '%s\n' 'project view 7 --owner acme' 'api graphql -f "query=a b"' > "$tmp/exp-d.txt"
fake_gh_expect "equal" "$tmp/exp-d.txt" > "$tmp/d.out" 2> "$tmp/d.err"
rc=$?
[ "$rc" = 0 ] || fail "(d) an equal log returned $rc: $(cat "$tmp/d.err")"
[ ! -s "$tmp/d.out" ] && [ ! -s "$tmp/d.err" ] || fail "(d) an equal log printed: $(cat "$tmp/d.out" "$tmp/d.err")"
# a missing log counts as empty
GH_LOG="$tmp/no-such-log"; export GH_LOG
: > "$tmp/exp-empty.txt"
fake_gh_expect "no log" "$tmp/exp-empty.txt" > "$tmp/d.out" 2> "$tmp/d.err"
rc=$?
[ "$rc" = 0 ] || fail "(d) a missing log against an empty expected file returned $rc: $(cat "$tmp/d.err")"
fake_gh_expect "no log, calls expected" "$tmp/exp-d.txt" > "$tmp/d.out" 2> "$tmp/d.err"
rc=$?
[ "$rc" = 1 ] || fail "(d) a missing log against an expected file with calls returned $rc, not 1"

echo "== (e) a changed flag, a changed order, an extra call, a missing call: return 1 with the diff and the FAIL line"
newlog e
fake_gh_log project item-list 1 --owner acme --limit 20 --format json
printf '%s\n' 'project item-list 1 --owner acme --limit 200 --format json' > "$tmp/exp-e.txt"
fake_gh_expect "table of a" "$tmp/exp-e.txt" > "$tmp/e.out" 2> "$tmp/e.err"
rc=$?
[ "$rc" = 1 ] || fail "(e) a changed flag returned $rc, not 1"
grep -qxF "FAIL: table of a: the gh calls differ from $tmp/exp-e.txt" "$tmp/e.err" || fail "(e) no FAIL line: $(cat "$tmp/e.err")"
[ "$(tail -n 1 "$tmp/e.err")" = "FAIL: table of a: the gh calls differ from $tmp/exp-e.txt" ] || fail "(e) the FAIL line is not the last line: $(cat "$tmp/e.err")"
grep -qF -- '--limit 200' "$tmp/e.err" && grep -qF -- '--limit 20 ' "$tmp/e.err" || fail "(e) the diff of both sides is not on standard error: $(cat "$tmp/e.err")"
[ -z "$(grep -F 'FAIL' "$tmp/e.out")" ] || fail "(e) the FAIL line went to standard output"
# order counts
newlog e2
fake_gh_log pr list
fake_gh_log project view 1
printf '%s\n' 'project view 1' 'pr list' > "$tmp/exp-e2.txt"
fake_gh_expect "order" "$tmp/exp-e2.txt" > /dev/null 2> "$tmp/e.err"
[ $? = 1 ] || fail "(e) a changed order returned 0"
grep -qxF "FAIL: order: the gh calls differ from $tmp/exp-e2.txt" "$tmp/e.err" || fail "(e) no FAIL line for the order: $(cat "$tmp/e.err")"
# every call counts
fake_gh_log api graphql
printf '%s\n' 'pr list' 'project view 1' > "$tmp/exp-e3.txt"
fake_gh_expect "extra" "$tmp/exp-e3.txt" > /dev/null 2> "$tmp/e.err"
[ $? = 1 ] || fail "(e) an extra call returned 0"
printf '%s\n' 'pr list' 'project view 1' 'api graphql' 'auth status' > "$tmp/exp-e4.txt"
fake_gh_expect "missing" "$tmp/exp-e4.txt" > /dev/null 2> "$tmp/e.err"
[ $? = 1 ] || fail "(e) a missing call returned 0"
# byte for byte: no final LF in the expected file
printf '%s' 'pr list' > "$tmp/exp-e5.txt"
newlog e5
fake_gh_log pr list
fake_gh_expect "no final newline" "$tmp/exp-e5.txt" > /dev/null 2> "$tmp/e.err"
[ $? = 1 ] || fail "(e) an expected file without the final LF counted as equal"
# a failed comparison leaves the expected file as it was
[ "$(cat "$tmp/exp-e.txt")" = 'project item-list 1 --owner acme --limit 200 --format json' ] || fail "(e) a failed comparison changed the expected file"

echo "== (f) a missing expected file"
newlog f
fake_gh_log pr list
fake_gh_expect "no file" "$tmp/does-not-exist.txt" > "$tmp/f.out" 2> "$tmp/f.err"
rc=$?
[ "$rc" = 1 ] || fail "(f) a missing expected file returned $rc, not 1"
grep -qxF "FAIL: no file: $tmp/does-not-exist.txt does not exist (UPDATE_GH_CALLS_FIXTURES=1 writes it)" "$tmp/f.err" \
  || fail "(f) not the line of a missing file: $(cat "$tmp/f.err")"
[ ! -e "$tmp/does-not-exist.txt" ] || fail "(f) the file was written without UPDATE_GH_CALLS_FIXTURES=1"

echo "== (g) UPDATE_GH_CALLS_FIXTURES=1 writes the file and returns 0"
newlog g
fake_gh_log project view 7 --owner acme
fake_gh_log api graphql -f 'query=a b'
export UPDATE_GH_CALLS_FIXTURES=1
fake_gh_expect "update" "$tmp/new-g.txt" > "$tmp/g.out" 2> "$tmp/g.err"
rc=$?
[ "$rc" = 0 ] || fail "(g) the rewrite returned $rc: $(cat "$tmp/g.err")"
cmp -s "$GH_LOG" "$tmp/new-g.txt" || fail "(g) the file is not the log: $(cat "$tmp/new-g.txt")"
grep -qxF "updated $tmp/new-g.txt" "$tmp/g.err" || fail "(g) no 'updated <file>' line on standard error: $(cat "$tmp/g.err")"
# an existing file that differs is overwritten
printf '%s\n' 'something else' > "$tmp/old-g.txt"
fake_gh_expect "update" "$tmp/old-g.txt" > /dev/null 2> /dev/null
rc=$?
[ "$rc" = 0 ] || fail "(g) the rewrite of an existing file returned $rc"
cmp -s "$GH_LOG" "$tmp/old-g.txt" || fail "(g) the existing file was not overwritten"
unset UPDATE_GH_CALLS_FIXTURES
# without the variable, a value other than 1 does not rewrite
UPDATE_GH_CALLS_FIXTURES=0 fake_gh_expect "update off" "$tmp/exp-e.txt" > /dev/null 2> /dev/null
[ $? = 1 ] || fail "(g) UPDATE_GH_CALLS_FIXTURES=0 rewrote or accepted"
unset UPDATE_GH_CALLS_FIXTURES

echo "== (h) FAKE_GH_TMP becomes <tmp>"
newlog h
fake_gh_log issue create --title 'A b' --body-file "$tmp/story.md"
fake_gh_log pr create --body "see $tmp/a and $tmp/b"
printf '%s\n' 'issue create --title "A b" --body-file <tmp>/story.md' 'pr create --body "see <tmp>/a and <tmp>/b"' > "$tmp/exp-h.txt"
export FAKE_GH_TMP="$tmp"
fake_gh_expect "tmp" "$tmp/exp-h.txt" > "$tmp/h.out" 2> "$tmp/h.err"
rc=$?
[ "$rc" = 0 ] || fail "(h) FAKE_GH_TMP did not become <tmp> (returned $rc): $(cat "$tmp/h.err")"
# the rewrite writes the replaced text
export UPDATE_GH_CALLS_FIXTURES=1
fake_gh_expect "tmp update" "$tmp/new-h.txt" > /dev/null 2> /dev/null
unset UPDATE_GH_CALLS_FIXTURES
cmp -s "$tmp/exp-h.txt" "$tmp/new-h.txt" || fail "(h) the rewritten file holds the unreplaced text: $(cat "$tmp/new-h.txt")"
# without it, or empty, nothing is replaced (and an empty value does not replace every position)
unset FAKE_GH_TMP
fake_gh_expect "tmp unset" "$tmp/exp-h.txt" > /dev/null 2> /dev/null
[ $? = 1 ] || fail "(h) the text was replaced with FAKE_GH_TMP unset"
FAKE_GH_TMP=""; export FAKE_GH_TMP
printf '%s\n' 'project view 7 --owner acme' 'api graphql -f "query=a b"' > "$tmp/exp-h2.txt"
newlog h2
fake_gh_log project view 7 --owner acme
fake_gh_log api graphql -f 'query=a b'
fake_gh_expect "tmp empty" "$tmp/exp-h2.txt" > /dev/null 2> "$tmp/h.err"
[ $? = 0 ] || fail "(h) an empty FAKE_GH_TMP changed the log: $(cat "$tmp/h.err")"
unset FAKE_GH_TMP

echo "FAKE-GH OK"
