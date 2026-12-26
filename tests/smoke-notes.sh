#!/usr/bin/env bash
# tests/smoke-notes.sh - scripts/notes.sh, the run notes (iteration 137, #170;
# docs/specs/iteration-137-run-notes-file.md, decisions 1 to 5, "Tests"). One throwaway repository with a bare origin
# and a slot worktree, a fixed clock (NIGHTMILL_CLOCK_FILE), and a gh shim that logs every call (there must be none).
# Sections: read, paths, add, bad input, limit. Needs bash, git and awk, no jq.
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-notes.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }
NOTES="$here/scripts/notes.sh"
[ -f "$NOTES" ] || { echo "FAIL: scripts/notes.sh does not exist"; exit 1; }

TAB=$'\t'
M="$tmp/repo"
W="$tmp/wt/slot-1"
O="$tmp/origin.git"
F="$M/.git/nightmill/notes.md"
mkdir -p "$tmp/bin" "$tmp/wt" "$tmp/outside"
printf '#!/bin/sh\necho "gh $*" >> "%s/gh.log"\nexit 1\n' "$tmp" > "$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"
export GIT_CEILING_DIRECTORIES="$tmp"
export NIGHTMILL_CLOCK_FILE="$tmp/clock"
echo 1800000000 > "$NIGHTMILL_CLOCK_FILE" # 2027-01-15
D=2027-01-15

g() { git -C "$M" -c user.name=t -c user.email=t@example.invalid -c core.autocrlf=false "$@"; }

# config <notes member or nothing>: the working tree's configuration
config() {
  {
    printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n'
    if [ -n "${1:-}" ]; then printf '  "notes": %s,\n' "$1"; fi
    printf '  "verification": { "check": "true" },\n  "git": { "baseBranch": "main" }\n}\n'
  } > "$M/.claude/nightmill.json"
}
# publish: the working tree's configuration becomes the base branch's
publish() { g add .claude/nightmill.json; g commit -q --allow-empty -m config; g push -q origin main; }
# base_key <value>: notes.file on the base branch
base_key() { config "{ \"file\": \"$1\" }"; publish; }
base_nokey() { config; publish; }

git init -q --bare "$O"
git init -q -b main "$M"
g config core.autocrlf false
mkdir -p "$M/.claude"
printf 'readme\n' > "$M/README.md"
printf '*.local.md\nignored/\n' > "$M/.gitignore"
config
g add -A
g commit -qm base
g remote add origin "$O"
g push -q origin main
g remote set-head origin main
g worktree add -q "$W" -b feat/x > /dev/null 2>&1 || { echo "FAIL: fixture: the slot worktree could not be made"; exit 1; }

# run <dir> <args...>: notes.sh in that checkout, standard input from $tmp/in (empty by default)
: > "$tmp/in"
run() {
  local dir=$1
  shift
  (cd "$dir" && bash "$NOTES" "$@") < "$tmp/in" > "$tmp/out" 2> "$tmp/err"
  rc=$?
}
# add <dir> <issue> <text...>: --add with the texts on standard input, one per line
add() {
  local dir=$1 issue=$2
  shift 2
  printf '%s\n' "$@" > "$tmp/in"
  run "$dir" --add --issue "$issue"
  : > "$tmp/in"
}
# rc_is <label> <exit code>
rc_is() { [ "$rc" = "$2" ] || fail_ "$1: exit $rc, expected $2 (stdout: $(head -n 3 "$tmp/out"); stderr: $(head -n 3 "$tmp/err"))"; }
# out_is <label> <line...>: the whole standard output
out_is() {
  local label=$1
  shift
  printf '%s\n' "$@" > "$tmp/want"
  cmp -s "$tmp/want" "$tmp/out" || fail_ "$label: standard output is '$(cat "$tmp/out")', expected '$(cat "$tmp/want")'"
}
# rec <label> <line number or '$'> <path suffix> <field...>: that line of standard output is the fields and then a path
# ending in the suffix, joined by tabs
rec() {
  local label=$1 n=$2 suffix=$3 line want="" f path
  shift 3
  line=$(sed -n "${n}p" "$tmp/out")
  for f in "$@"; do want="$want$f$TAB"; done
  case "$line" in
    "$want"*) path=${line#"$want"} ;;
    *) fail_ "$label: line $n is '$line', expected '$want<path>'"; return ;;
  esac
  case "$path" in
    *"$TAB"*) fail_ "$label: line $n has more fields than expected: '$line'" ;;
    *"$suffix") ;;
    *) fail_ "$label: line $n names the path '$path', expected it to end in '$suffix'" ;;
  esac
}
lines_are() { local n; n=$(awk 'END { print NR }' "$tmp/out"); [ "$n" = "$2" ] || fail_ "$1: $n lines on standard output, expected $2: $(head -n 5 "$tmp/out")"; }
sum() { if [ -e "$1" ]; then cksum < "$1"; else echo absent; fi; }
# file_is <label> <file> <line...>: the exact bytes, each line with its line feed
file_is() {
  local label=$1 file=$2
  shift 2
  printf '%s\n' "$@" > "$tmp/want"
  cmp -s "$tmp/want" "$file" || fail_ "$label: $file holds '$(cat "$file" 2>/dev/null)', expected '$(cat "$tmp/want")'"
}
# rep <n> <char>: n copies of the character
rep() { awk -v n="$1" -v c="$2" 'BEGIN { s = ""; for (i = 0; i < n; i++) s = s c; printf "%s", s }'; }
# fill <file> <n>: n bullets numbered from 1
fill() { mkdir -p "$(dirname "$1")"; awk -v n="$2" 'BEGIN { for (i = 1; i <= n; i++) printf "- 2027-01-01 #1: note %d\n", i }' > "$1"; }
clean() { rm -rf "$M/.git/nightmill"; }

echo "== read"
D_PATH=.git/nightmill/notes.md
for dir in "$M" "$W"; do
  run "$dir" --read
  rc_is "read, no key and no file" 0
  lines_are "read, no key and no file" 1
  rec "read, no key and no file" 1 "$D_PATH" notes 0
done
run "$M" --check
rc_is "check, no file" 0
rec "check, no file" 1 "$D_PATH" ok 0
[ ! -e "$M/.git/nightmill" ] || fail_ "read and check created $M/.git/nightmill"

mkdir -p "$M/.git/nightmill"
printf -- '- 2027-01-01 #1: the first\n\n- 2027-01-02 #2: a \001con\033trol\r\nedited by hand\n' > "$F"
for dir in "$M" "$W"; do
  run "$dir" --read
  rc_is "read, a file" 0
  lines_are "read, a file" 4
  rec "read, a file" 1 "$D_PATH" notes 4
  sed 1d "$tmp/out" > "$tmp/body"
  printf 'note\t%s\n' '- 2027-01-01 #1: the first' '- 2027-01-02 #2: a control' 'edited by hand' > "$tmp/want"
  cmp -s "$tmp/want" "$tmp/body" || fail_ "read, a file: the note lines are '$(cat "$tmp/body")', expected '$(cat "$tmp/want")'"
done
clean

printf -- '- 2027-01-01 #1: from the base key\n' > "$M/base.local.md"
printf -- '- 2027-01-01 #1: from the working tree key\n' > "$M/tree.local.md"
base_key base.local.md
config '{ "file": "tree.local.md" }'
for dir in "$M" "$W"; do
  run "$dir" --read
  rc_is "read, the key of the base branch" 0
  rec "read, the key of the base branch" 1 base.local.md notes 1
  [ "$(sed -n 2p "$tmp/out")" = "note$TAB- 2027-01-01 #1: from the base key" ] ||
    fail_ "read: the key on the base branch does not win over the working tree's: $(cat "$tmp/out")"
done
rm -f "$M/base.local.md" "$M/tree.local.md"

base_key ""
config '{ "file": "tree.local.md" }'
run "$M" --read;  rc_is "off, --read" 0;  out_is "off, --read" off
run "$W" --check; rc_is "off, --check" 0; out_is "off, --check" off
add "$M" 7 "a text"; rc_is "off, --add" 0; out_is "off, --add" off
[ ! -e "$M/.git/nightmill" ] || fail_ "off: $M/.git/nightmill was created"
[ ! -e "$M/tree.local.md" ] || fail_ "off: a notes file was created"

echo "== paths"
# refused <label> <value> <file that must stay as it is>
refused() {
  local label=$1 value=$2 file=$3 before mode
  base_key "$value"
  before=$(sum "$file")
  for mode in --read --check --add; do
    if [ "$mode" = --add ]; then add "$M" 7 "a text"; else run "$M" "$mode"; fi
    rc_is "$label, $mode" 3
    [ "$(awk 'END { print NR }' "$tmp/err")" = 1 ] || fail_ "$label, $mode: expected one line on standard error: $(cat "$tmp/err")"
    case "$(cat "$tmp/err")" in "notes: "?*) ;; *) fail_ "$label, $mode: standard error is not 'notes: <reason>': $(cat "$tmp/err")" ;; esac
    [ "$(sum "$file")" = "$before" ] || fail_ "$label, $mode: $file changed"
  done
}
refused "an absolute path" "$tmp/outside/abs.md" "$tmp/outside/abs.md"
refused "a missing folder outside the checkout" "../nodir/notes.md" "$tmp/nodir/notes.md"
refused "a missing folder in the checkout" "ignored/notes.md" "$M/ignored/notes.md"
[ ! -e "$M/ignored" ] && [ ! -e "$tmp/nodir" ] || fail_ "a missing folder was created"
refused "in the git folder" ".git/notes.md" "$M/.git/notes.md"
refused "another folder of the git folder" ".git/info/exclude" "$M/.git/info/exclude"
refused "out of the nightmill folder by .." ".git/nightmill/../notes.md" "$M/.git/notes.md"
refused "a tracked file" "README.md" "$M/README.md"
refused "an untracked file that is not ignored" "open-notes.md" "$M/open-notes.md"
mkdir -p "$M/dir.local.md"
refused "a folder" "dir.local.md" "$M/dir.local.md/x"
rmdir "$M/dir.local.md" 2>/dev/null
printf 'target\n' > "$tmp/outside/target.md"
ln -s "$tmp/outside/target.md" "$M/link.local.md" 2>/dev/null
if [ -L "$M/link.local.md" ]; then
  refused "a symbolic link" "link.local.md" "$tmp/outside/target.md"
else
  echo "(no symbolic links on this machine: the link case is skipped)"
fi
rm -f "$M/link.local.md"

base_key ignored.local.md
add "$W" 7 "a text"
rc_is "an ignored file in the checkout" 0
rec "an ignored file in the checkout" 1 ignored.local.md added 1 1
file_is "an ignored file, added from the slot" "$M/ignored.local.md" "- $D #7: a text"
[ ! -e "$W/ignored.local.md" ] || fail_ "the path is not relative to the main checkout: the file is in the slot"
rm -f "$M/ignored.local.md"

base_key ../outside/notes.md
add "$M" 7 "a text"
rc_is "a file in an existing folder outside" 0
file_is "a file outside" "$tmp/outside/notes.md" "- $D #7: a text"

config '{ "file": "open.local.md" }'
printf '{ "notes": \n' > "$M/.claude/nightmill.json"
publish
run "$M" --read
rc_is "a base configuration that is not JSON" 3
case "$(cat "$tmp/err")" in "notes: "?*) ;; *) fail_ "bad configuration: standard error is not 'notes: <reason>': $(cat "$tmp/err")" ;; esac

echo "== add"
base_nokey
clean
printf 'first text\n  \tsecond\001 text \t \n' > "$tmp/in"
run "$W" --add --issue 7
: > "$tmp/in"
rc_is "the first append" 0
lines_are "the first append" 1
rec "the first append" 1 "$D_PATH" added 2 2
file_is "the first append" "$F" "- $D #7: first text" "- $D #7: second text"

echo 1800086400 > "$NIGHTMILL_CLOCK_FILE"
add "$M" 9 "first text" "third text"
rc_is "a known text" 0
rec "a known text" 1 "$D_PATH" added 1 3
file_is "a known text is not added twice" "$F" "- $D #7: first text" "- $D #7: second text" "- 2027-01-16 #9: third text"
before=$(sum "$F")
add "$M" 9 "second text"
rc_is "only known texts" 0
[ "$(sum "$F")" = "$before" ] || fail_ "only known texts: the file changed: $(cat "$F")"
echo 1800000000 > "$NIGHTMILL_CLOCK_FILE"

printf -- '- 2027-01-01 #1: no last line feed' > "$F"
add "$M" 7 "after it"
rc_is "no last line feed" 0
file_is "no last line feed" "$F" "- 2027-01-01 #1: no last line feed" "- $D #7: after it"

for dir in "$M" "$W"; do
  st=$(git -C "$dir" status --porcelain)
  [ -z "$st" ] || fail_ "git status is not empty in $dir: $st"
done

echo "== bad input"
# bad_add <label> <args...>: --add with $tmp/in exits 2 and leaves the file as it was
bad_add() {
  local label=$1 before
  shift
  before=$(sum "$F")
  run "$M" "$@"
  rc_is "$label" 2
  [ "$(sum "$F")" = "$before" ] || fail_ "$label: the file changed: $(cat "$F")"
}
: > "$tmp/in";                                       bad_add "no text" --add --issue 7
printf 'a\nb\nc\nd\ne\nf\n' > "$tmp/in";             bad_add "6 texts" --add --issue 7
printf '%s\n' "$(rep 201 x)" > "$tmp/in";            bad_add "a text of 201 bytes" --add --issue 7
printf '%s\n' "$(rep 101 'é')" > "$tmp/in";          bad_add "a text of 101 characters in 202 bytes" --add --issue 7
printf 'good\n   \n' > "$tmp/in";                    bad_add "an empty text beside a good one" --add --issue 7
printf 'good\n%s\n' "$(rep 201 x)" > "$tmp/in";      bad_add "a long text beside a good one" --add --issue 7
printf 'good\n' > "$tmp/in";                         bad_add "no --issue" --add
: > "$tmp/in"
bad_add "no mode"
bad_add "an unknown option" --nonsense

clean
add "$M" 7 "$(rep 200 x)"
rc_is "a text of 200 bytes" 0
file_is "a text of 200 bytes" "$F" "- $D #7: $(rep 200 x)"
clean
add "$M" 7 a b c d e
rc_is "5 texts" 0
rec "5 texts" 1 "$D_PATH" added 5 5

echo "== limit"
clean
fill "$F" 59
printf '\n' >> "$F"
run "$M" --check
rc_is "60 lines, one of them empty" 0
rec "60 lines" 1 "$D_PATH" ok 60
printf -- '- 2027-01-01 #1: one more\n' >> "$F"
run "$M" --check
rc_is "61 lines" 1
lines_are "61 lines" 1
rec "61 lines" 1 "$D_PATH" over 61 0

fill "$F" 61
before=$(sum "$F")
run "$M" --read
rc_is "read of 61 lines" 0
lines_are "read of 61 lines" 62
[ "$(sed -n 2p "$tmp/out")" = "note$TAB- 2027-01-01 #1: note 2" ] || fail_ "read of 61 lines: the oldest printed line is '$(sed -n 2p "$tmp/out")', expected note 2"
[ "$(sed -n 61p "$tmp/out")" = "note$TAB- 2027-01-01 #1: note 61" ] || fail_ "read of 61 lines: line 61 is '$(sed -n 61p "$tmp/out")', expected note 61"
rec "read of 61 lines" '$' "$D_PATH" over 61 0
[ "$(sum "$F")" = "$before" ] || fail_ "read shortened or changed the file"

printf '%s\n' "$(rep 240 x)" > "$F"
run "$M" --check
rc_is "a line of 240 bytes" 0
rec "a line of 240 bytes" 1 "$D_PATH" ok 1
printf '%s\n%s\n%s\n' short "$(rep 241 x)" last > "$F"
run "$M" --check
rc_is "a line of 241 bytes" 1
rec "a line of 241 bytes" 1 "$D_PATH" over 3 1
run "$M" --read
rc_is "read with a long line" 0
lines_are "read with a long line" 4
[ "$(sed -n '2,3p' "$tmp/out")" = "note${TAB}short
note${TAB}last" ] || fail_ "read with a long line: the long line is not left out: $(cat "$tmp/out")"
rec "read with a long line" '$' "$D_PATH" over 3 1

fill "$F" 59
before=$(sum "$F")
add "$M" 7 "one" "two"
rc_is "2 texts to 59 lines" 1
lines_are "2 texts to 59 lines" 1
rec "2 texts to 59 lines" 1 "$D_PATH" full 59 60
[ "$(sum "$F")" = "$before" ] || fail_ "2 texts to 59 lines: something was added"
add "$M" 7 "one"
rc_is "1 text to 59 lines" 0
rec "1 text to 59 lines" 1 "$D_PATH" added 1 60
[ "$(tail -n 1 "$F")" = "- $D #7: one" ] || fail_ "1 text to 59 lines: the last line is '$(tail -n 1 "$F")'"

[ ! -e "$tmp/gh.log" ] || fail_ "notes.sh called gh: $(head -n 3 "$tmp/gh.log")"

[ "$fails" = 0 ] || { echo "smoke-notes: $fails failures"; exit 1; }
echo "NOTES OK"
