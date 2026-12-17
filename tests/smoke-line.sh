#!/usr/bin/env bash
# tests/smoke-line.sh - scripts/line.sh against a copy of the plugin's scripts/ whose lib/lines.txt is a test file
# (iteration 120, #547, part 1; docs/specs/iteration-120-fixed-lines-one-place.md, decisions 2 to 5 and 10, "Tests"
# steps 1 to 5). The command prints the line of each key with its values, and stops with one line for an unknown key or
# a missing value. Each step checks the exit code, the whole standard output and the whole standard error. A git shim
# and a gh shim log every call, and there must be none; a listing of the temporary folder, $TMPDIR included, is the
# same before and after every call. The test file has a plain key, a key with a placeholder used twice, a choice with an
# empty alternative, a choice whose alternative holds a placeholder, a key with a line placeholder, one with a line
# placeholder in a choice's alternative, and a tail-like choice whose alternatives hold placeholders shared with the
# rest of the text.
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-line.XXXXXX") || exit 1
trap 'chmod -R u+rwx "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }
[ -f "$here/scripts/line.sh" ] || { echo "FAIL: scripts/line.sh does not exist"; exit 1; }

TAB=$'\t'
CR=$'\r'
S="$tmp/plugin"
cwd="$tmp/cwd"
tmpdir="$tmp/tmpdir"
logs="$tmp/logs"
mkdir -p "$S" "$cwd" "$tmpdir" "$logs" "$tmp/bin"
cp -R "$here/scripts" "$S/scripts"
LINE="$S/scripts/line.sh"
LINES="$S/scripts/lib/lines.txt"
USAGE='usage: line.sh <key> [<name>=<value>]... [<key> [<name>=<value>]...]... | --check | --list'

# the shims: every call is logged and fails
for tool in git gh; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.log"\nexit 1\n' "$tool" "$logs" > "$tmp/bin/$tool"
  chmod +x "$tmp/bin/$tool"
done
export PATH="$tmp/bin:$PATH"
export TMPDIR="$tmpdir"
export GIT_CEILING_DIRECTORIES="$tmp"

write_good() {
  {
    printf '# the test lines of tests/smoke-line.sh\n'
    printf '\n'
    printf 'next.plain\tStopped: nothing to do.\n'
    printf 'next.twice\t{branch} is on {branch}, not on {other}\n'
    printf 'next.choice-empty\tPR #{pr} is open{auto:on=|off=; auto-merge is off}.\n'
    printf 'next.choice-ph\t{who:slot=the slot {s}|branch=the branch {branch}|none=nothing} is held\n'
    printf 'next.line\tWithheld: {withheld:line}\n'
    printf 'next.line-in-choice\tDone: {state:on=on|off=off: {withheld:line}}.\n'
    printf '# a comment between records\n'
    printf 'next.tail\tStopped: rebasing {branch} on origin/{base}. {tail:draft=draft PR #{pr} holds {branch}|rejected=the push of {branch} was rejected ({message})} Labelled blocked.\n'
  } > "$LINES"
}
write_good

snap() {
  find "$S" "$tmpdir" "$cwd" -print | LC_ALL=C sort
  cksum "$LINES" 2> /dev/null
}

# L <args...>: runs line.sh from the work folder; sets rc, and the files $tmp/out and $tmp/err; the listing is the same
# before and after
L() {
  snap > "$tmp/snap.before"
  (cd "$cwd" && bash "$LINE" "$@") > "$tmp/out" 2> "$tmp/err" < /dev/null
  rc=$?
  snap > "$tmp/snap.after"
  if ! cmp -s "$tmp/snap.before" "$tmp/snap.after"; then
    fail_ "line.sh $*: the temporary folders or lines.txt changed: $(diff "$tmp/snap.before" "$tmp/snap.after" | head -n 3 | tr '\n' ' ')"
  fi
}

# expect <label> <rc> <stdout> <stderr>: the stdout and stderr texts are the whole output without the last line feed ('' for
# nothing); each is compared byte for byte
expect() {
  local label=$1 want_rc=$2 want_out=$3 want_err=$4
  if [ "$rc" != "$want_rc" ]; then fail_ "$label: exit $rc, expected $want_rc (stdout: $(head -n 1 "$tmp/out"); stderr: $(head -n 1 "$tmp/err"))"; return; fi
  if [ -z "$want_out" ]; then : > "$tmp/want.out"; else printf '%s\n' "$want_out" > "$tmp/want.out"; fi
  if [ -z "$want_err" ]; then : > "$tmp/want.err"; else printf '%s\n' "$want_err" > "$tmp/want.err"; fi
  cmp -s "$tmp/out" "$tmp/want.out" || fail_ "$label: standard output is \"$(cat "$tmp/out")\", expected \"$want_out\""
  cmp -s "$tmp/err" "$tmp/want.err" || fail_ "$label: standard error is \"$(cat "$tmp/err")\", expected \"$want_err\""
}
# ok <label> <expected line(s)> <args...>: exit 0, the line on standard output, nothing on standard error
ok() {
  local label=$1 want=$2
  shift 2
  L "$@"
  expect "$label" 0 "$want" ""
}
# usage_error <label> <args...>: exit 2, the usage line on standard error, nothing on standard output
usage_error() {
  local label=$1
  shift
  L "$@"
  expect "$label" 2 "" "$USAGE"
}
# stop <label> <rc> <line> <args...>: the one line on standard output, nothing on standard error
stop() {
  local label=$1 want_rc=$2 want=$3
  shift 3
  L "$@"
  expect "$label" "$want_rc" "$want" ""
}

echo "== step 1: usage"
for args in "-h" "--help" "next.plain -h" "--help next.plain" "next.twice branch=x --help" "bogus --help" "--check -h" "-h --list"; do
  # shellcheck disable=SC2086
  L $args
  expect "help: $args" 0 "$USAGE" ""
done
usage_error "no argument"
usage_error "a first argument that is not a key" bogus
usage_error "a first argument of the name=value form" branch=x
usage_error "a first argument of another folder" docs.plain
usage_error "an upper case key" Next.plain
usage_error "a key with a trailing hyphen" next.plain-
usage_error "an unknown option" --bogus
usage_error "an argument of neither form" next.plain bogus
usage_error "an option after a key" next.plain --x
usage_error "an empty name" next.twice =v
usage_error "an upper case name" next.twice Branch=v
usage_error "a name that begins with a digit" next.twice 1a=v
usage_error "a name given twice for one key" next.twice branch=a branch=b other=c
usage_error "a value that holds a line feed" next.twice $'branch=a\nb' other=c
usage_error "--check with another argument" --check next.plain
usage_error "--list with another argument" --list x
usage_error "--check and --list" --check --list
usage_error "--list and --check" --list --check

echo "== step 2: printing"
ok "a plain key" "Stopped: nothing to do." next.plain
ok "a placeholder used twice" "feat/x is on feat/x, not on main" next.twice branch=feat/x other=main
ok "the same names for two keys" "$(printf 'a is on a, not on b\nc is on c, not on d')" next.twice branch=a other=b next.twice branch=c other=d
ok "three keys in one call, in order" "$(printf 'feat/x is on feat/x, not on main\nStopped: nothing to do.\nPR #7 is open; auto-merge is off.')" \
  next.twice branch=feat/x other=main next.plain next.choice-empty pr=7 auto=off
ok "a choice with an empty alternative, the empty word" "PR #7 is open." next.choice-empty pr=7 auto=on
ok "a choice with an empty alternative, the other word" "PR #7 is open; auto-merge is off." next.choice-empty pr=7 auto=off
ok "a choice word whose text holds a placeholder (slot)" "the slot 2 is held" next.choice-ph who=slot s=2
ok "a choice word whose text holds a placeholder (branch)" "the branch feat/x is held" next.choice-ph who=branch branch=feat/x
ok "a choice word whose text holds no placeholder" "nothing is held" next.choice-ph who=none
ok "an empty value" " is on , not on main" next.twice branch= other=main
ok "a command substitution is not run" 'a$(touch x)b is on a$(touch x)b, not on Z' next.twice 'branch=a$(touch x)b' other=Z
[ ! -e "$cwd/x" ] && [ ! -e "$S/x" ] && [ ! -e "$tmp/x" ] || fail_ "a value with \$(touch x) created the file x"
ok "a backtick" 'a`id`b is on a`id`b, not on Z' next.twice 'branch=a`id`b' other=Z
ok "an ampersand" 'a&b is on a&b, not on Z' next.twice 'branch=a&b' other=Z
ok "a backslash and a digit" 'a\1b is on a\1b, not on Z' next.twice 'branch=a\1b' other=Z
ok "a backslash and an n, as two characters" 'a\nb is on a\nb, not on Z' next.twice 'branch=a\nb' other=Z
ok "a double backslash" 'a\\b is on a\\b, not on Z' next.twice 'branch=a\\b' other=Z
ok "single quotes" "it's is on it's, not on Z" next.twice "branch=it's" other=Z
ok "a percent sign" 'a%sb%d is on a%sb%d, not on Z' next.twice 'branch=a%sb%d' other=Z
ok "a placeholder written in a value is not replaced" '{branch} is on {branch}, not on {other}' next.twice 'branch={branch}' 'other={other}'
ok "a brace and a pipe in a value" 'a|b} is on a|b}, not on Z' next.twice 'branch=a|b}' other=Z
ok "UTF-8" 'héllo ✓ 日本 is on héllo ✓ 日本, not on Z' next.twice 'branch=héllo ✓ 日本' other=Z
ok "a value with an equals sign" 'a=b is on a=b, not on Z' next.twice 'branch=a=b' other=Z
ok "a tab becomes one space" 'a b is on a b, not on Z' next.twice "branch=a${TAB}b" other=Z
ok "a carriage return is removed" 'ab is on ab, not on Z' next.twice "branch=a${CR}b" other=Z
ok "other control characters are removed" 'ab is on ab, not on Z' next.twice $'branch=a\001b' other=Z
ok "an escape character is removed" 'ab is on ab, not on Z' next.twice $'branch=a\033b' other=Z
ok "a line placeholder takes a whole line" 'Withheld: Auto-merge is not enabled: it changes {x} <y>, a:b}' next.line 'withheld=Auto-merge is not enabled: it changes {x} <y>, a:b}'
ok "a line placeholder in the chosen alternative" 'Done: off: Auto-merge is not enabled: it changes {x} <y>, a:b}.' next.line-in-choice state=off 'withheld=Auto-merge is not enabled: it changes {x} <y>, a:b}'
ok "the other word of that choice" "Done: on." next.line-in-choice state=on
ok "the tail-like choice, the first word" "Stopped: rebasing feat/x on origin/main. draft PR #9 holds feat/x Labelled blocked." next.tail branch=feat/x base=main tail=draft pr=9
ok "the tail-like choice, the second word" "Stopped: rebasing feat/x on origin/main. the push of feat/x was rejected (boom) Labelled blocked." next.tail branch=feat/x base=main tail=rejected message=boom
ok "a value that holds a space at its ends" '  a   is on   a  , not on Z' next.twice 'branch=  a  ' other=Z

echo "== step 3: failures"
stop "an unknown key" 3 "Stopped: line.sh: no line has the key next.nope. Nothing was printed." next.nope
stop "a key of another folder that is no record" 3 "Stopped: line.sh: no line has the key spec.plain. Nothing was printed." spec.plain
stop "a missing value" 4 "Stopped: line.sh: next.twice lacks other. Nothing was printed." next.twice branch=b
stop "every missing name, in the order of the text" 4 "Stopped: line.sh: next.twice lacks branch, other. Nothing was printed." next.twice
stop "a missing choice" 4 "Stopped: line.sh: next.choice-empty lacks auto. Nothing was printed." next.choice-empty pr=7
stop "a missing plain name and a missing choice, in the order of the text" 4 "Stopped: line.sh: next.choice-empty lacks pr, auto. Nothing was printed." next.choice-empty
stop "a missing placeholder of the chosen alternative" 4 "Stopped: line.sh: next.choice-ph lacks s. Nothing was printed." next.choice-ph who=slot
stop "a missing placeholder of another chosen alternative" 4 "Stopped: line.sh: next.choice-ph lacks branch. Nothing was printed." next.choice-ph who=branch
stop "a choice with nothing given" 4 "Stopped: line.sh: next.choice-ph lacks who. Nothing was printed." next.choice-ph
stop "a placeholder of the chosen alternative that is shared with the text" 4 "Stopped: line.sh: next.tail lacks branch, base, pr. Nothing was printed." next.tail tail=draft
stop "a line placeholder given an empty value" 4 "Stopped: line.sh: next.line lacks withheld. Nothing was printed." next.line withheld=
stop "a line placeholder not given" 4 "Stopped: line.sh: next.line lacks withheld. Nothing was printed." next.line
stop "a line placeholder of the chosen alternative given an empty value" 4 "Stopped: line.sh: next.line-in-choice lacks withheld. Nothing was printed." next.line-in-choice state=off withheld=
stop "a name the key has not" 4 "Stopped: line.sh: next.plain has no placeholder extra. Nothing was printed." next.plain extra=1
stop "a missing value is named before a name the key has not" 4 "Stopped: line.sh: next.twice lacks other. Nothing was printed." next.twice branch=b zzz=1
stop "a name the key has not is named before a choice value that is not a word" 4 "Stopped: line.sh: next.choice-empty has no placeholder zzz. Nothing was printed." next.choice-empty pr=7 auto=maybe zzz=1
stop "a choice value that is not one of its words" 4 'Stopped: line.sh: next.choice-empty: auto is one of on, off, not "maybe". Nothing was printed.' next.choice-empty pr=7 auto=maybe
stop "a choice value cut to 40 characters" 4 'Stopped: line.sh: next.choice-empty: auto is one of on, off, not "0123456789012345678901234567890123456789". Nothing was printed.' \
  next.choice-empty pr=7 auto=01234567890123456789012345678901234567890123456789
stop "the three words of a choice" 4 'Stopped: line.sh: next.choice-ph: who is one of slot, branch, none, not "x". Nothing was printed.' next.choice-ph who=x
stop "an empty choice value" 4 'Stopped: line.sh: next.choice-empty: auto is one of on, off, not "". Nothing was printed.' next.choice-empty pr=7 auto=
stop "a good key first and an unknown one second: nothing of the first is printed" 3 "Stopped: line.sh: no line has the key next.nope. Nothing was printed." next.plain next.nope
stop "a good key first and one with a missing value second" 4 "Stopped: line.sh: next.twice lacks other. Nothing was printed." next.plain next.twice branch=b
stop "the first fault of several keys is named" 3 "Stopped: line.sh: no line has the key next.nope. Nothing was printed." next.nope next.twice
stop "the keys are taken in the call's order" 4 "Stopped: line.sh: next.twice lacks other. Nothing was printed." next.twice branch=b next.nope

echo "== step 4: the file"
# --check and --list on the good file
L --check
expect "--check on the good file" 0 "" ""
L --list
expect "--list" 0 "$(printf 'next.plain\tStopped: nothing to do.\nnext.twice\t{branch} is on {branch}, not on {other}\nnext.choice-empty\tPR #{pr} is open{auto:on=|off=; auto-merge is off}.\nnext.choice-ph\t{who:slot=the slot {s}|branch=the branch {branch}|none=nothing} is held\nnext.line\tWithheld: {withheld:line}\nnext.line-in-choice\tDone: {state:on=on|off=off: {withheld:line}}.\nnext.tail\tStopped: rebasing {branch} on origin/{base}. {tail:draft=draft PR #{pr} holds {branch}|rejected=the push of {branch} was rejected ({message})} Labelled blocked.')" ""

# a file checked out with CRLF prints the same bytes as with LF, and --list drops the carriage returns
cp "$LINES" "$tmp/lines.lf"
L --list; cp "$tmp/out" "$tmp/list.lf"
L next.twice branch=a other=b next.choice-empty pr=7 auto=off next.line-in-choice state=off 'withheld=W: x'; cp "$tmp/out" "$tmp/print.lf"
awk '{ printf "%s\r\n", $0 }' "$tmp/lines.lf" > "$LINES"
L --check
expect "--check on a CRLF file" 0 "" ""
L --list
cmp -s "$tmp/out" "$tmp/list.lf" && [ "$rc" = 0 ] || fail_ "--list of a CRLF file differs from the LF file's"
L next.twice branch=a other=b next.choice-empty pr=7 auto=off next.line-in-choice state=off 'withheld=W: x'
cmp -s "$tmp/out" "$tmp/print.lf" && [ "$rc" = 0 ] || fail_ "printing from a CRLF file differs from the LF file's"
cp "$tmp/lines.lf" "$LINES"

# the file is missing
rm -f "$LINES"
stop "a missing file" 5 "Stopped: line.sh could not read $LINES: it does not exist. Nothing was printed." next.plain
stop "a missing file, --list" 5 "Stopped: line.sh could not read $LINES: it does not exist. Nothing was printed." --list
write_good

# the file cannot be read (skipped where chmod does not stop the reader: root, Git Bash)
chmod 000 "$LINES" 2> /dev/null
if [ ! -r "$LINES" ]; then
  stop "an unreadable file" 5 "Stopped: line.sh could not read $LINES: it cannot be read. Nothing was printed." next.plain
  stop "an unreadable file, --list" 5 "Stopped: line.sh could not read $LINES: it cannot be read. Nothing was printed." --list
else
  echo "(the unreadable-file step is skipped: chmod 000 does not stop the reader here)"
fi
chmod 644 "$LINES"
write_good

# faults: one file per fault, the fault on line 2 (line 1 is a comment); --check prints exactly the line and exits 1, and
# printing with that file stops with it (exit 5)
fault() { # <label> <what> <the record line(s) after the comment> [<the line number, default 2>]
  local label=$1 what=$2 body=$3 at=${4:-2}
  printf '# faulty file\n%b\n' "$body" > "$LINES"
  L --check
  expect "--check: $label" 1 "line.sh: line $at: $what" ""
  L next.plain
  expect "printing with a faulty file: $label" 5 "Stopped: line.sh could not read $LINES: line $at: $what. Nothing was printed." ""
}
fault "a record with no tab" 'not "<key><TAB><text>"' 'next.notab no tab here'
fault "a record with two tabs" 'not "<key><TAB><text>"' 'next.two\ta\tb'
fault "a record with an empty text" 'not "<key><TAB><text>"' 'next.empty\t'
fault "a key that is not of the form" 'the key Bad.key is not of the form' 'Bad.key\ttext'
fault "a key of an unknown folder" 'the key docs.plain is not of the form' 'docs.plain\ttext'
fault "a key longer than 48 characters" 'the key next.aaaa-bbbb-cccc-dddd-eeee-ffff-gggg-hhhh-iiii is not of the form' 'next.aaaa-bbbb-cccc-dddd-eeee-ffff-gggg-hhhh-iiii\ttext'
fault "a key twice" 'the key next.dup is also on line 2' 'next.dup\ta\nnext.dup\tb' 3
fault "a text that begins with a space" 'the text begins or ends with a space' 'next.sp\t text'
fault "a text that ends with a space" 'the text begins or ends with a space' 'next.sp\ttext '
fault "a placeholder that is not closed" 'a placeholder is not closed' 'next.open\tText {a and no end'
fault "a } without a {" 'a } without a {' 'next.close\tText } here'
fault "a placeholder name that is not of the form" 'the placeholder Bad_Name is not of the form' 'next.name\tText {Bad_Name} here'
fault "a placeholder name that begins with a digit" 'the placeholder 1a is not of the form' 'next.name\tText {1a} here'
fault "an empty placeholder" 'the placeholder  is not of the form' 'next.name\tText {} here'
fault "a choice of one alternative" 'the choice c has 1 alternatives, not 2 to 9' 'next.alts\tText {c:a=x} here'
fault "a choice of ten alternatives" 'the choice c has 10 alternatives, not 2 to 9' 'next.alts\tText {c:a=1|b=2|c=3|d=4|e=5|f=6|g=7|h=8|i=9|j=10} here'
fault "a choice with a word twice" 'the choice c has the word a twice' 'next.twice\tText {c:a=x|a=y} here'
fault "a word that is not of the form" 'the word A of the choice c is not of the form' 'next.word\tText {c:A=x|b=y} here'
fault "a choice that holds a choice" 'the choice c holds a choice' 'next.nest\tText {c:a={d:x=1|y=2}|b=z} here'
fault "a mark that is not line" 'the placeholder p has the mark foo, not line' 'next.mark\tText {p:foo} here'
fault "a name that is a placeholder and a line" 'a is two of a placeholder, a choice and a line' 'next.two\t{a} and {a:line}'
fault "a name that is a placeholder and a choice" 'a is two of a placeholder, a choice and a line' 'next.two\t{a} and {a:x=1|y=2}'
fault "a name that is a choice and a line" 'a is two of a placeholder, a choice and a line' 'next.two\t{a:x=1|y=2} and {a:line}'
fault "a choice that appears twice" 'the choice c appears twice' 'next.twice\t{c:a=x|b=y} and {c:a=x|b=y}'
# a file with no record
printf '# only a comment\n\n' > "$LINES"
L --check
expect "--check: a file with no record" 1 "line.sh: line 0: the file has no line" ""
L next.plain
expect "printing with a file with no record" 5 "Stopped: line.sh could not read $LINES: line 0: the file has no line. Nothing was printed." ""
: > "$LINES"
L --check
expect "--check: an empty file" 1 "line.sh: line 0: the file has no line" ""
write_good

echo "== step 5: what it touches"
if [ -s "$logs/calls.log" ]; then fail_ "git or gh was called: $(head -n 3 "$logs/calls.log" | tr '\n' ' ')"; fi
L next.plain
[ ! -e "$logs/calls.log" ] || fail_ "git or gh was called by a last call"
leftover=$(find "$tmpdir" -mindepth 1 -print | head -n 3)
[ -z "$leftover" ] || fail_ "line.sh left something in \$TMPDIR: $leftover"
leftover=$(find "$cwd" -mindepth 1 -print | head -n 3)
[ -z "$leftover" ] || fail_ "line.sh left something in the work folder: $leftover"

if [ "$fails" = 0 ]; then
  echo "smoke-line: ok"
  exit 0
fi
echo "smoke-line: $fails failure(s)"
exit 1
