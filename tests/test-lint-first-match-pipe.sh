#!/usr/bin/env bash
# tests/test-lint-first-match-pipe.sh - bug #634: the section "the role defaults follow the comparison" of tests/lint.sh
# (run alone with --role-defaults) reads the first matching row of a text through a pipe whose reader exits at the match
# (printf | awk ... exit). With set -euo pipefail the writer dies of SIGPIPE when the text is longer than the pipe holds,
# the command substitution fails and errexit ends the lint before it prints LINT OK or LINT FAILED. The case below makes
# the description of the last role (retrospective) about a megabyte long, so awk exits at the first row while printf is
# still writing the rest: the lint must still end with LINT OK (the sentence at the end of the description is kept),
# print no "Broken pipe", and exit 0. Needs bash, awk, sed, head and cp. Time: a few seconds.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-lint-first-match-pipe.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

d="$tmp/c"
mkdir -p "$d/tests" "$d/scripts/lib" "$d/schema" "$d/templates" "$d/docs/comparisons"
cp "$here/tests/lint.sh" "$d/tests/lint.sh"
cp "$here/scripts/models.sh" "$d/scripts/models.sh"
cp "$here/scripts/lib/"* "$d/scripts/lib/"
cp "$here/templates/nightmill.example.json" "$d/templates/"
cp "$here/README.md" "$d/"
[ ! -f "$here/docs/comparisons/role-defaults.tsv" ] || cp "$here/docs/comparisons/role-defaults.tsv" "$d/docs/comparisons/"

pad=$(head -c 1000000 /dev/zero | tr '\0' x) || fail "fixture: no padding"
sed -e "s/\"description\": \"Reviews the code or the CI time for/\"description\": \"$pad Reviews the code or the CI time for/" \
  "$here/schema/nightmill.schema.json" > "$d/schema/nightmill.schema.json" || fail "fixture: sed failed"
cmp -s "$here/schema/nightmill.schema.json" "$d/schema/nightmill.schema.json" && fail "fixture: the schema did not change"

out=$(cd "$d" && bash tests/lint.sh --role-defaults 2>&1); rc=$?
short=$(printf '%s' "$out" | cut -c1-600)
grep -qF -- '== the role defaults follow the comparison' <<<"$out" || fail "the section did not run: $short"
if grep -qF 'Broken pipe' <<<"$out"; then fail "a pipe broke in the section: $short"; fi
grep -qF 'LINT OK' <<<"$out" || fail "no LINT OK in: $short"
[ "$rc" = 0 ] || fail "exit $rc, not 0: $short"
echo "ok: the lint ends with LINT OK when the first-match reader exits early"
