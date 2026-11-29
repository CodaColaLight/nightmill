#!/usr/bin/env bash
# tests/smoke-parts.sh - scripts/parts.sh (iteration 82, #368): --spec reads the optional "## Pull requests" section of a
# spec, --scan looks for a closing keyword next to an issue number in a pull request's title, body and commit messages
# (a pure reading of text). Needs bash, awk and git; no network.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-parts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
P="$here/scripts/parts.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

[ -f "$P" ] || fail "scripts/parts.sh does not exist"

run() { # run <args...>: stdout in $out, stderr in $err, exit code in $code
  set +e
  out=$(bash "$P" "$@" 2> "$tmp/err.txt" < /dev/null)
  code=$?
  set -e
  err=$(cat "$tmp/err.txt")
}
want() { # want <name> <code> <stdout> <stderr>: exact comparison
  [ "$code" = "$2" ] || fail "$1: exit code $code, not $2 (stdout: $out; stderr: $err)"
  [ "$out" = "$3" ] || fail "$1: standard output is not as expected: got [$out], want [$3]"
  [ "$err" = "$4" ] || fail "$1: standard error is not as expected: got [$err], want [$4]"
}
T=$'\t'

echo "== --spec"
# a spec without the section is one pull request
printf '# Iteration 9: x\n\n## Files touched\n\n- a\n\n## Risks\n\n- none\n' > "$tmp/none.md"
run --spec "$tmp/none.md"
want "a spec without the section" 0 "parts 1" ""

# a two-part spec
cat > "$tmp/two.md" <<'XX'
# Iteration 9: x

## Files touched

- a

## Pull requests

1. the keyword scan script (criteria 2)
2. the skills use it (criteria 1, 3, 4, 5, 6, 7)

## Risks

- none
XX
run --spec "$tmp/two.md"
want "a two-part spec" 0 "parts 2
part${T}1${T}2${T}the keyword scan script
part${T}2${T}1, 3, 4, 5, 6, 7${T}the skills use it" ""
run --spec "$tmp/two.md" --criteria 7
want "a two-part spec with every criterion in one part" 0 "parts 2
part${T}1${T}2${T}the keyword scan script
part${T}2${T}1, 3, 4, 5, 6, 7${T}the skills use it" ""

# a part with the list none, blank lines inside the section, and the section ended by a heading of level one
cat > "$tmp/none-list.md" <<'XX'
# Iteration 9: x

## Pull requests

1. the groundwork (criteria none)

2. the rest (criteria 1, 2)

# Appendix

not a part line
XX
run --spec "$tmp/none-list.md" --criteria 2
want "a list of none and a blank line" 0 "parts 2
part${T}1${T}none${T}the groundwork
part${T}2${T}1, 2${T}the rest" ""

# a heading inside a fence is ignored, and so are the part lines in it; also with tildes
cat > "$tmp/fenced.md" <<'XX'
# Iteration 9: x

The format:

```
## Pull requests

1. the first (criteria 1)
2. the second (criteria 2)
```

~~~
## Pull requests
~~~

## Risks

- none
XX
run --spec "$tmp/fenced.md"
want "a section inside a fence" 0 "parts 1" ""

# a real section next to a fenced example of it: one heading only
cat > "$tmp/fence-and-real.md" <<'XX'
# Iteration 9: x

```
## Pull requests
```

## Pull requests

1. one (criteria none)
2. two (criteria none)
XX
run --spec "$tmp/fence-and-real.md"
want "a fenced heading beside a real one" 0 "parts 2
part${T}1${T}none${T}one
part${T}2${T}none${T}two" ""

# each reason of decision 2
printf '# I\n\n## Pull requests\n\n1. a (criteria none)\n2. b (criteria none)\n\n## Pull requests\n\n1. c (criteria none)\n' > "$tmp/twice.md"
run --spec "$tmp/twice.md"
want "two headings" 1 "" "parts: $tmp/twice.md: the heading \"## Pull requests\" appears more than once"

printf '# I\n\n## Pull requests\n\n\n## Risks\n' > "$tmp/empty.md"
run --spec "$tmp/empty.md"
want "no part line" 1 "" "parts: $tmp/empty.md: the section has no part line"

printf '# I\n\n## Pull requests\n\n1. a (criteria none)\nthe second one\n' > "$tmp/bad.md"
run --spec "$tmp/bad.md"
want "a malformed line" 1 "" "parts: $tmp/bad.md: line 6 is not \"<k>. <what> (criteria <list>)\""

printf '# I\n\n## Pull requests\n\n1. a (criteria 1,2)\n2. b (criteria none)\n' > "$tmp/bad2.md"
run --spec "$tmp/bad2.md"
want "a list without the space after the comma" 1 "" "parts: $tmp/bad2.md: line 5 is not \"<k>. <what> (criteria <list>)\""

printf '# I\n\n## Pull requests\n\n1. a (criteria none)\n3. b (criteria none)\n' > "$tmp/numbering.md"
run --spec "$tmp/numbering.md"
want "numbering 1 3" 1 "" "parts: $tmp/numbering.md: the parts are not numbered 1 to 2 in order"

printf '# I\n\n## Pull requests\n\n1. only (criteria none)\n' > "$tmp/one.md"
run --spec "$tmp/one.md"
want "one part" 1 "" "parts: $tmp/one.md: it has 1 parts, not 2 to 9"

{ printf '# I\n\n## Pull requests\n\n'; for k in 1 2 3 4 5 6 7 8 9 1; do printf '%s. part (criteria none)\n' "$k"; done; } > "$tmp/ten.md"
run --spec "$tmp/ten.md"
want "ten parts" 1 "" "parts: $tmp/ten.md: it has 10 parts, not 2 to 9"

printf '# I\n\n## Pull requests\n\n1. a (criteria 1)\n2. b (criteria 3)\n' > "$tmp/c1.md"
run --spec "$tmp/c1.md" --criteria 3
want "a criterion in no part" 1 "" "parts: $tmp/c1.md: criterion 2 is in no part"

printf '# I\n\n## Pull requests\n\n1. a (criteria 1, 2)\n2. b (criteria 2, 3)\n' > "$tmp/c2.md"
run --spec "$tmp/c2.md" --criteria 3
want "a criterion in two parts" 1 "" "parts: $tmp/c2.md: criterion 2 is in more than one part"

printf '# I\n\n## Pull requests\n\n1. a (criteria 1, 2, 4)\n2. b (criteria 3)\n' > "$tmp/c3.md"
run --spec "$tmp/c3.md" --criteria 3
want "a criterion above the count" 1 "" "parts: $tmp/c3.md: criterion 4 is above the 3 criteria of the issue"

# the criteria are not checked without --criteria
run --spec "$tmp/c3.md"
[ "$code" = 0 ] || fail "without --criteria the numbers are not checked: exit $code ($err)"

# usage and unreadable file: exit 2
run
[ "$code" = 2 ] || fail "no argument: exit code $code, not 2"
case "$err" in 'usage: parts.sh --spec <file> [--criteria <c>] | --scan --issue <n> [--pr <file>] [--commits <checkout> <range>]') ;; *) fail "no argument: the usage line is wrong: $err" ;; esac
run --spec
[ "$code" = 2 ] || fail "--spec without a file: exit code $code, not 2"
run --bogus
[ "$code" = 2 ] || fail "an unknown option: exit code $code, not 2"
run --spec "$tmp/missing.md"
want "an unreadable spec" 2 "" "parts: cannot read $tmp/missing.md"

echo "== --scan"
# scan_text <title> <body>...: the title and each further argument as one line of the body, into $tmp/pr.txt
scan() { # scan <title> [body line...]: run --scan --issue 12 --pr <file>
  local t=$1; shift
  { printf '%s\n' "$t"; [ "$#" -eq 0 ] || printf '%s\n' "$@"; } > "$tmp/pr.txt"
  run --scan --issue 12 --pr "$tmp/pr.txt"
}
hit() { # hit <name> <where> <text>: exactly one hit line, exit 1
  [ "$code" = 1 ] || fail "$1: exit code $code, not 1 (stdout: $out; stderr: $err)"
  [ "$out" = "parts: closing keyword in $2: \"$3\"" ] || fail "$1: got [$out], want a hit in $2 for [$3]"
}
nohit() { # nohit <name>
  [ "$code" = 0 ] || fail "$1: exit code $code, not 0 (stdout: $out; stderr: $err)"
  [ "$out" = "parts: no closing keyword next to #12" ] || fail "$1: got [$out]"
}

for kw in close closes closed fix fixes fixed resolve resolves resolved; do
  up=$(printf '%s' "$kw" | tr 'a-z' 'A-Z')
  cap="$(printf '%s' "${kw:0:1}" | tr 'a-z' 'A-Z')${kw:1}"
  mixed="${kw:0:2}$(printf '%s' "${kw:2}" | tr 'a-z' 'A-Z')"
  for form in "$kw" "$up" "$cap" "$mixed"; do
    scan "Iteration 9, part 1 of 2: x (#12)" "Part of #12" "$form #12"
    hit "$form #12 in the body" "the body, line 2" "$form #12"
  done
done

scan "t" "Closes: #12"
hit "a colon after the keyword" "the body, line 1" "Closes: #12"
scan "t" "fixes acme/widgets#12"
hit "owner/repo#12" "the body, line 1" "fixes acme/widgets#12"
scan "t" "resolves https://github.com/acme/widgets/issues/12"
hit "an issue URL" "the body, line 1" "resolves https://github.com/acme/widgets/issues/12"
scan "t" "closes GH-12"
hit "GH-12" "the body, line 1" "closes GH-12"
scan "t" "closes	#12"
hit "a tab between keyword and number" "the body, line 1" "closes #12"
scan "t" "the next pull request closes #12 once this one is in"
hit "running prose" "the body, line 1" "closes #12"
scan "t" 'in a span `fixes #12` too'
hit "a code span" "the body, line 1" "fixes #12"
scan "t" "first line" "closes" "#12"
hit "a line break between keyword and number" "the body, line 2" "closes #12"
scan "t" "line one" "" "closes #12"
hit "the line number counts blank lines" "the body, line 3" "closes #12"

# the hit text ends at the reference, whatever follows it
scan "t" "fixes acme/widgets#12 in this change"
hit "text after owner/repo#12" "the body, line 1" "fixes acme/widgets#12"
scan "t" "closes GH-12 and more"
hit "text after GH-12" "the body, line 1" "closes GH-12"
scan "t" "closes  #12 and more"
hit "two spaces, text after the number" "the body, line 1" "closes  #12"
scan "t" "resolves https://github.com/acme/widgets/issues/12 in this change"
hit "text after an issue URL" "the body, line 1" "resolves https://github.com/acme/widgets/issues/12"

# no hit
scan "Iteration 9, part 1 of 2: x (#12)" "Part of #12 (part 1 of 2)."
nohit "Part of #12 and the title"
for text in "Part of #12" "closing #12" "unclosed #12" "#12 closes" "closes #120" "fixes the crash in #12" "closes #13" "prefixes #12"; do
  scan "t" "$text"
  nohit "'$text'"
done
scan "t" "closes #1" "fixes #123"
nohit "another issue's number that is a prefix of this one"

# the title
scan "Fixes #12 early" "Part of #12"
hit "a keyword in the title" "the title" "Fixes #12"

# the order of the hits: title, then body lines in order
scan "closes #12" "ok" "fixed #12" "resolves #12"
[ "$code" = 1 ] || fail "three hits: exit code $code"
[ "$out" = "parts: closing keyword in the title: \"closes #12\"
parts: closing keyword in the body, line 2: \"fixed #12\"
parts: closing keyword in the body, line 3: \"resolves #12\"" ] || fail "three hits: the lines or their order are wrong: $out"

# a long text is cut to 80 characters
long=$(printf 'x%.0s' $(seq 1 120))
scan "t" "fixes https://github.com/$long/widgets/issues/12"
[ "$code" = 1 ] || fail "a long hit: exit code $code"
case "$out" in 'parts: closing keyword in the body, line 1: "fixes https://github.com/xxx'*'..."') ;; *) fail "a long hit is not cut with ...: $out" ;; esac
txt=${out#*: \"}; txt=${txt%\"}
txt=${txt#*line 1: \"}
[ "${#txt}" -le 83 ] || fail "a long hit is longer than 80 characters and the dots: ${#txt}"

# --commits on a throwaway repository: the keyword in the fourth line of the second commit's message
r="$tmp/repo"
git init -q -b main "$r"
git -C "$r" config user.name t; git -C "$r" config user.email t@example.invalid
git -C "$r" commit -q --allow-empty -m "base"
git -C "$r" commit -q --allow-empty -m "first commit" -m "Part of #12"
git -C "$r" commit -q --allow-empty -m "second commit" -m "something
the next pull request closes #12"
h2=$(git -C "$r" rev-parse --short=7 HEAD)
printf 'Iteration 9, part 1 of 2: x (#12)\nPart of #12\n' > "$tmp/clean.txt"
run --scan --issue 12 --commits "$r" "main~2..HEAD" --pr "$tmp/clean.txt"
[ "$code" = 1 ] || fail "--commits: exit code $code, not 1 ($out / $err)"
[ "$out" = "parts: closing keyword in commit $h2, line 4: \"closes #12\"" ] || fail "--commits: got [$out], want a hit in commit $h2, line 4"
run --scan --issue 12 --commits "$r" "main~2..main~1"
nohit "--commits on a clean range"
run --scan --issue 12 --commits "$r" "main~2..HEAD"
[ "$code" = 1 ] || fail "--commits alone: exit code $code, not 1"

# two commits with a hit each: oldest first
git -C "$r" commit -q --allow-empty -m "third" -m "fixes #12"
h3=$(git -C "$r" rev-parse --short=7 HEAD)
run --scan --issue 12 --commits "$r" "main~3..HEAD"
[ "$out" = "parts: closing keyword in commit $h2, line 4: \"closes #12\"
parts: closing keyword in commit $h3, line 3: \"fixes #12\"" ] || fail "--commits: two hits, oldest first: $out"

# the title, the body and the commits together: title, body, commits
printf 'closes #12\nfixed #12\n' > "$tmp/both.txt"
run --scan --issue 12 --pr "$tmp/both.txt" --commits "$r" "main~2..main~1"
[ "$out" = "parts: closing keyword in the title: \"closes #12\"
parts: closing keyword in the body, line 1: \"fixed #12\"
parts: closing keyword in commit $h2, line 4: \"closes #12\"" ] || fail "title, body and commits in this order: $out"

# --pr - reads the same text from standard input and gives the same lines
printf 'closes #12\nok\nresolves #12\n' > "$tmp/stdin.txt"
run --scan --issue 12 --pr "$tmp/stdin.txt"
expected=$out
set +e
out=$(bash "$P" --scan --issue 12 --pr - < "$tmp/stdin.txt" 2> "$tmp/err.txt"); code=$?
set -e
[ "$code" = 1 ] || fail "--pr -: exit code $code, not 1"
[ "$out" = "$expected" ] || fail "--pr - gives other lines than --pr <file>: [$out] and [$expected]"

# exit 2: no option, an unreadable file, a range git rejects, no issue
run --scan --issue 12
[ "$code" = 2 ] || fail "--scan with neither --pr nor --commits: exit code $code, not 2"
[ -n "$err" ] || fail "--scan with neither option: nothing on standard error"
run --scan --issue 12 --pr "$tmp/missing.txt"
[ "$code" = 2 ] || fail "an unreadable pull request file: exit code $code, not 2"
case "$err" in *"cannot read $tmp/missing.txt"*) ;; *) fail "an unreadable pull request file: $err" ;; esac
run --scan --issue 12 --commits "$r" "nosuchref..HEAD"
[ "$code" = 2 ] || fail "a range git rejects: exit code $code, not 2"
case "$err" in 'parts: git failed: '*) ;; *) fail "a range git rejects: standard error is not 'parts: git failed: ...': $err" ;; esac
case "$err" in *$'\n'*) fail "the git failure is not on one line: $err" ;; esac
run --scan --pr "$tmp/clean.txt"
[ "$code" = 2 ] || fail "--scan without --issue: exit code $code, not 2"

# the scan writes nothing in the directory it runs in
mkdir "$tmp/cwd"
( cd "$tmp/cwd" && bash "$P" --scan --issue 12 --pr "$tmp/clean.txt" >/dev/null 2>&1 || true )
[ -z "$(ls -A "$tmp/cwd")" ] || fail "the scan wrote a file in the current directory: $(ls -A "$tmp/cwd")"

echo "PARTS OK"
