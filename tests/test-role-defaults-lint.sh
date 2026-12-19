#!/usr/bin/env bash
# tests/test-role-defaults-lint.sh - iteration 123, part 1 (#550): the section "the role defaults follow the comparison" of
# tests/lint.sh (run alone with --role-defaults) on scratch copies. A copy of the checkout's own files passes; each case
# below breaks one thing in a copy and the section must fail and name the role: a schema default that the comparison does
# not give (the comparison empty, the schema default of implementer sonnet), a comparison that gives a default the schema
# does not have, a README Why cell, a README default cell, the sentence at the end of the schema description, and an
# example config that names another model. Needs bash, awk, sed and cp. Time: a few seconds.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-role-defaults-lint.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
CMP="$here/tests/fixtures/models/compare"
n=0

# newcopy: a scratch copy of the files the section reads; sets d
newcopy() {
  n=$((n + 1)); d="$tmp/c$n"
  mkdir -p "$d/tests" "$d/scripts/lib" "$d/schema" "$d/templates" "$d/docs/comparisons"
  cp "$here/tests/lint.sh" "$d/tests/lint.sh"
  cp "$here/scripts/models.sh" "$d/scripts/models.sh"
  cp "$here/scripts/lib/"* "$d/scripts/lib/"
  cp "$here/schema/nightmill.schema.json" "$d/schema/"
  cp "$here/templates/nightmill.example.json" "$d/templates/"
  cp "$here/README.md" "$d/"
  [ ! -f "$here/docs/comparisons/role-defaults.tsv" ] || cp "$here/docs/comparisons/role-defaults.tsv" "$d/docs/comparisons/"
}
run() { out=$(cd "$d" && bash tests/lint.sh --role-defaults 2>&1); rc=$?; }
# sed_edit <file in the copy> <expression>: the file has to change
sed_edit() {
  local f="$d/$1"
  sed -e "$2" "$f" > "$f.new" || fail "fixture: sed failed on $1"
  if cmp -s "$f" "$f.new"; then fail "fixture: '$2' changes nothing in $1"; fi
  mv "$f.new" "$f"
}
# broken <name> <text>: the section fails and prints the text
broken() {
  run
  [ "$rc" != 0 ] || fail "$1: the section passed: $out"
  grep -qF -- '== the role defaults follow the comparison' <<<"$out" || fail "$1: the section did not run: $out"
  grep -qF -- "$2" <<<"$out" || fail "$1: no '$2' in: $out"
  grep -qF 'LINT FAILED' <<<"$out" || fail "$1: no LINT FAILED in: $out"
}

# 1. the files of the checkout pass
newcopy; run
[ "$rc" = 0 ] || fail "the checkout's own files: exit $rc: $out"
grep -qF 'LINT OK' <<<"$out" || fail "the checkout's own files: no LINT OK in: $out"

# 2. the schema default of implementer is sonnet and the comparison is empty
newcopy; cp "$CMP/empty.tsv" "$d/docs/comparisons/role-defaults.tsv"
ln=$(grep -n '"implementer": { "type": "object"' "$d/schema/nightmill.schema.json" | cut -d: -f1)
[ -n "$ln" ] || fail "fixture: the implementer line is not in the schema"
sed_edit schema/nightmill.schema.json "${ln}s/\"default\": \"opus\"/\"default\": \"sonnet\"/"
broken "a schema default the comparison does not give" 'roles.implementer'

# 3. the comparison gives a default (nowors.tsv: implementer sonnet) that the schema does not have
newcopy; cp "$CMP/nowors.tsv" "$d/docs/comparisons/role-defaults.tsv"
broken "a comparison that gives a default the schema does not have" 'roles.implementer'

# 4. the Why cell of the README row of implementer is another text
newcopy
awk -F'|' -v OFS='|' '$2 ~ /^ *`implementer` *$/ { $6 = " another reason " } { print }' "$d/README.md" > "$d/README.new" && mv "$d/README.new" "$d/README.md"
cmp -s "$d/README.md" "$here/README.md" && fail "fixture: the README is unchanged"
broken "a README Why cell that differs" 'roles.implementer'

# 5. the Default model cell of the README row of implementer is sonnet
newcopy
awk -F'|' -v OFS='|' '$2 ~ /^ *`implementer` *$/ { $4 = " `sonnet` " } { print }' "$d/README.md" > "$d/README.new" && mv "$d/README.new" "$d/README.md"
cmp -s "$d/README.md" "$here/README.md" && fail "fixture: the README is unchanged"
broken "a README Default model cell that differs" 'roles.implementer'

# 6. the sentence at the end of the schema description of implementer is another reason
newcopy
ln=$(grep -n '"implementer": { "type": "object"' "$d/schema/nightmill.schema.json" | cut -d: -f1)
sed_edit schema/nightmill.schema.json "${ln}s/Its default: [^(]*(docs/Its default: another reason (docs/"
broken "a schema sentence that differs" 'roles.implementer'

# 7. the example config names another model for implementer
newcopy
sed_edit templates/nightmill.example.json 's/"implementer": { "model": "opus"/"implementer": { "model": "sonnet"/'
broken "an example that names another model" 'roles.implementer'

echo "OK: the role defaults lint"
