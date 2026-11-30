#!/usr/bin/env bash
# Test for iteration 88 (#152): the forbidden-words section of tests/lint.sh (run alone with --words)
# fails on a push to main without a list, warns on a pull request, ignores blank lines, scans
# tracked files only, and checks file names and the commit messages of a range.
# Every case runs in a scratch git repository with a fake list of made-up tokens; the real list is never read.
# Time: a few seconds.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
unset FORBIDDEN_WORDS FORBIDDEN_WORDS_MISSING FORBIDDEN_WORDS_COMMITS
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-lint-words.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
tok1=zqfakeword
tok2=qzfakename
git_() { git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }

# newrepo <name>: a scratch checkout holding only tests/lint.sh and one clean tracked file, committed
newrepo() {
  d="$tmp/$1"; mkdir -p "$d/tests"
  cp "$here/tests/lint.sh" "$d/tests/lint.sh"
  printf 'clean content\n' > "$d/clean.txt"
  git_ -C "$d" init -q . >/dev/null 2>&1
  printf 'tests/forbidden-words.local.txt\n' > "$d/.gitignore"
  git_ -C "$d" add -A >/dev/null 2>&1
  git_ -C "$d" commit -q -m 'base commit' >/dev/null 2>&1 || fail "setup: commit in $1"
}
# run <dir> [VAR=value ...]: out and rc of the section alone
run() {
  local dir=$1; shift
  out=$(cd "$dir" && env "$@" bash tests/lint.sh --words 2>&1); rc=$?
}
# shellcheck disable=SC2059 # the format is the caller's escape sequences
list() { printf "$2" > "$1/tests/forbidden-words.local.txt"; }  # list <dir> <printf format>
expect_rc() { [ "$rc" = "$1" ] || fail "$2: exit $rc, expected $1: $out"; }
expect_has() { grep -qF -- "$1" <<<"$out" || fail "$2: no '$1' in: $out"; }
expect_not() { if grep -qF -- "$1" <<<"$out"; then fail "$2: unexpected '$1' in: $out"; fi; }

missing_line='FAIL: no word list on a push to main (the secret FORBIDDEN_WORDS is missing or empty)'
warn_line='::warning title=Forbidden words not checked::No word list on this pull request (FORBIDDEN_WORDS is empty: a pull request from a fork, or from Dependabot without its own secret). Check the generic-words rule in review.'
skip_line='skipped: no word list (tests/forbidden-words.local.txt or FORBIDDEN_WORDS)'

# missing, fail
newrepo missing-fail
run "$d" FORBIDDEN_WORDS_MISSING=fail
expect_rc 1 "missing, fail"; expect_has "$missing_line" "missing, fail"
list "$d" '\r\n  \t\r\n\n'
run "$d" FORBIDDEN_WORDS_MISSING=fail
expect_rc 1 "missing, fail, blank-only list"; expect_has "$missing_line" "missing, fail, blank-only list"

# missing, unset
newrepo missing-unset
run "$d"
expect_rc 0 "missing, unset"; expect_has "$skip_line" "missing, unset"; expect_not '::warning' "missing, unset"

# bad mode
run "$d" FORBIDDEN_WORDS_MISSING=yes
expect_rc 1 "bad mode"
expect_has "FAIL: FORBIDDEN_WORDS_MISSING is 'yes'; it must be empty, warn or fail" "bad mode"

# missing, warn
newrepo missing-warn
run "$d" FORBIDDEN_WORDS_MISSING=warn
expect_rc 0 "missing, warn"
first=$(grep -A1 -x '== forbidden words' <<<"$out" | sed -n 2p)
[ "$first" = "$warn_line" ] || fail "missing, warn: first line after the header is '$first'"
expect_has "$skip_line" "missing, warn"

# blank lines
newrepo blank
list "$d" "$tok1\n\n   \n$tok2\n"
run "$d"
expect_rc 0 "blank lines"; expect_has 'words: 2' "blank lines"
# trimmed, case-insensitive
newrepo trimmed
printf 'has ZQFAKEWORD inside\n' > "$d/doc.txt"; git_ -C "$d" add doc.txt
list "$d" "$tok1 \r\n"
run "$d"
expect_rc 1 "trimmed"; expect_has 'doc.txt' "trimmed"

# tracked content
newrepo tracked
printf 'x %s y\n' "$tok1" > "$d/leak.txt"; git_ -C "$d" add leak.txt
list "$d" "$tok1\n"
run "$d"
expect_rc 1 "tracked content"; expect_has 'leak.txt' "tracked content"
# untracked
newrepo untracked
printf 'x %s y\n' "$tok1" > "$d/leak.txt"
list "$d" "$tok1\n"
run "$d"
expect_rc 0 "untracked"; expect_not 'leak.txt' "untracked"

# file name
newrepo filename
printf 'clean\n' > "$d/notes-$tok2.txt"; git_ -C "$d" add -A
list "$d" "$tok2\n"
run "$d"
expect_rc 1 "file name"; expect_has "file name: notes-$tok2.txt" "file name"

# commits
newrepo commits
list "$d" "$tok1\n"
base=$(git_ -C "$d" rev-parse HEAD)
printf 'more\n' >> "$d/clean.txt"
git_ -C "$d" commit -q -a -m 'second' -m "body mentions $tok1 here" >/dev/null 2>&1
run "$d" "FORBIDDEN_WORDS_COMMITS=$base..HEAD"
expect_rc 1 "commits"; expect_has "commit $(git_ -C "$d" rev-parse HEAD | cut -c1-12):" "commits"
expect_has "FAIL: project-specific words found in commit messages of $base..HEAD" "commits"
run "$d"
expect_rc 0 "commits, variable unset"
# a token in the base commit's message only
newrepo commits-base
list "$d" "$tok1\n"
git_ -C "$d" commit -q --amend -m "base $tok1" >/dev/null 2>&1
base=$(git_ -C "$d" rev-parse HEAD)
printf 'more\n' >> "$d/clean.txt"
git_ -C "$d" commit -q -a -m 'second' >/dev/null 2>&1
run "$d" "FORBIDDEN_WORDS_COMMITS=$base..HEAD"
expect_rc 0 "commits, token in base only"

# bad range
newrepo badrange
list "$d" "$tok1\n"
run "$d" FORBIDDEN_WORDS_COMMITS=nosuch..HEAD
expect_rc 1 "bad range"; expect_has 'FAIL: cannot read the commits of FORBIDDEN_WORDS_COMMITS=nosuch..HEAD' "bad range"

# not a checkout
newrepo nogit
printf 'x %s y\n' "$tok1" > "$d/leak.txt"
list "$d" "$tok1\n"
mkdir "$tmp/nogit-copy"; (cd "$d" && tar --exclude=.git -cf - .) | (cd "$tmp/nogit-copy" && tar -xf -)
run "$tmp/nogit-copy"
expect_rc 1 "not a checkout"; expect_has 'leak.txt' "not a checkout"
expect_not 'forbidden-words.local.txt:' "not a checkout"
run "$tmp/nogit-copy" "FORBIDDEN_WORDS_COMMITS=a..b"
expect_rc 1 "not a checkout, commits"
expect_has 'FAIL: FORBIDDEN_WORDS_COMMITS is set, but this is not a git checkout' "not a checkout, commits"

# source: the token only in FORBIDDEN_WORDS
newrepo source
printf 'x %s y\n' "$tok1" > "$d/leak.txt"; git_ -C "$d" add leak.txt
run "$d" "FORBIDDEN_WORDS=$tok1"
expect_rc 1 "source"; expect_has 'leak.txt' "source"

echo "test-lint-words: ok"
