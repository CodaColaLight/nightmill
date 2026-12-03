#!/usr/bin/env bash
# Test for iteration 93 (#158): the section "every schema key is described" of tests/lint.sh (run alone with --schema)
# fails on a property without a description, on an optional leaf with neither a default nor a "Default: " sentence,
# and on a README configuration table that does not agree with the schema. Every case but the first runs on a small
# schema and README written into a throwaway directory.
# Time: a few seconds.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-schema-described.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
n=0

# newdir: a fresh directory with the lint and the JSON helper at their relative paths; sets d
newdir() {
  n=$((n + 1)); d="$tmp/c$n"
  mkdir -p "$d/tests" "$d/scripts/lib" "$d/schema"
  cp "$here/tests/lint.sh" "$d/tests/lint.sh"
  cp "$here/scripts/lib/json.sh" "$here/scripts/lib/json.awk" "$d/scripts/lib/"
}
# readme <body of table rows>: a README with the configuration table
readme() { printf '# x\n\n| Key | What it holds |\n|---|---|\n%s\n\nafter\n' "$1" > "$d/README.md"; }
# run: out and rc of the section alone
run() { out=$(cd "$d" && bash tests/lint.sh --schema 2>&1); rc=$?; }
expect_rc() { [ "$rc" = "$1" ] || fail "$2: exit $rc, expected $1: $out"; }
expect_has() { grep -qF -- "$1" <<<"$out" || fail "$2: no '$1' in: $out"; }
expect_not() { if grep -qF -- "$1" <<<"$out"; then fail "$2: unexpected '$1' in: $out"; fi; }
p=schema/nightmill.schema.json
desc_line() { printf 'FAIL: %s: %s has no description' "$p" "$1"; }
def_line() { printf 'FAIL: %s: %s is optional and has no default (add "default", or state it in the description as "Default: ...")' "$p" "$1"; }

# 1. the real schema and README pass
newdir; cp "$here/schema/nightmill.schema.json" "$d/$p"; cp "$here/README.md" "$d/README.md"
run; expect_rc 0 "case 1 real schema"
expect_has 'schema: 142 properties described, 104 optional leaves with a default' "case 1"
expect_has 'LINT OK' "case 1"

# 2. a clean small schema
clean='{"type":"object","required":["a"],"properties":{
 "a":{"type":"object","description":"A.","required":["r"],"properties":{
   "r":{"type":"string","description":"R."},
   "b":{"type":"string","default":"x","description":"B."}}},
 "w":{"type":"array","default":[],"description":"W.","items":{"type":"object","required":["c"],"properties":{
   "c":{"type":"string","description":"C."},
   "dir":{"type":"string","default":"","description":"Dir."}}}}}}'
newdir; printf '%s\n' "$clean" > "$d/$p"; readme '| `a` | the a |
| `w` | the w |'
run; expect_rc 0 "case 2 clean"; expect_has 'LINT OK' "case 2"
expect_has 'schema: 6 properties described, 3 optional leaves with a default' "case 2"

# 3. an optional leaf without description
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"object","description":"A.","properties":{"b":{"type":"string","default":"x"}}}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 1 "case 3"; expect_has "$(desc_line a.b)" "case 3"; expect_has 'LINT FAILED' "case 3"

# 4. an object node without description
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"object","properties":{"b":{"type":"string","default":"x","description":"B."}}}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 1 "case 4"; expect_has "$(desc_line a)" "case 4"; expect_not "$(desc_line a.b)" "case 4"

# 5. an empty description counts as missing
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"string","default":"x","description":""}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 1 "case 5"; expect_has "$(desc_line a)" "case 5"

# 6. an optional leaf without a default
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"string","description":"A."}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 1 "case 6"; expect_has "$(def_line a)" "case 6"; expect_not "$(desc_line a)" "case 6"

# 7. a "Default: " sentence in the description is enough
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"string","description":"A. Default: ../x"}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 0 "case 7"; expect_has 'schema: 1 properties described, 0 optional leaves with a default' "case 7"

# 8. a required leaf and an object node need no default
newdir
printf '%s\n' '{"type":"object","required":["r"],"properties":{"r":{"type":"string","description":"R."},"o":{"type":"object","description":"O.","properties":{"x":{"type":"string","default":"","description":"X."}}}}}' > "$d/$p"
readme '| `r`, `o` | both |'; run
expect_rc 0 "case 8"; expect_not 'is optional and has no default' "case 8"

# 9. an optional key under items.properties fails as w[].dir; required through items.required it passes
newdir
printf '%s\n' '{"type":"object","properties":{"w":{"type":"array","default":[],"description":"W.","items":{"type":"object","properties":{"dir":{"type":"string","description":"Dir."}}}}}}' > "$d/$p"
readme '| `w` | w |'; run
expect_rc 1 "case 9 optional"; expect_has "$(def_line 'w[].dir')" "case 9 optional"
newdir
printf '%s\n' '{"type":"object","properties":{"w":{"type":"array","default":[],"description":"W.","items":{"type":"object","properties":{"dir":{"type":"string","description":"Dir."}},"required":["dir"]}}}}' > "$d/$p"
readme '| `w` | w |'; run
expect_rc 0 "case 9 required"

# 10. "", [] and {} count as defaults
newdir
printf '%s\n' '{"type":"object","properties":{"s":{"type":"string","default":"","description":"S."},"l":{"type":"array","default":[],"description":"L."},"m":{"type":"object","default":{},"description":"M.","additionalProperties":{"type":"integer"}}}}' > "$d/$p"
readme '| `s`, `l`, `m` | all |'; run
expect_rc 0 "case 10"; expect_has 'schema: 3 properties described, 3 optional leaves with a default' "case 10"

# 11. the value schema of additionalProperties is not walked
newdir
printf '%s\n' '{"type":"object","properties":{"m":{"type":"object","default":{},"description":"M.","additionalProperties":{"type":"integer"}}}}' > "$d/$p"
readme '| `m` | m |'; run
expect_rc 0 "case 11"; expect_has 'schema: 1 properties described' "case 11"

# 12. no property at all
newdir; printf '%s\n' '{"type":"object"}' > "$d/$p"; readme '| `a` | a |'; run
expect_rc 1 "case 12"; expect_has "FAIL: $p: no property found" "case 12"

# 13. a file that does not parse
newdir; printf '%s\n' '{"type":"object",' > "$d/$p"; readme '| `a` | a |'; run
expect_rc 1 "case 13"; expect_has "FAIL: $p does not parse" "case 13"

# 14. a top-level key no row names
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"string","default":"","description":"A."},"zz":{"type":"string","default":"","description":"Z."}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 1 "case 14"
expect_has 'FAIL: README.md: the configuration table has no row for the key zz of the schema' "case 14"
expect_not 'no row for the key a ' "case 14"

# 15. a row for a key the schema does not have
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"object","description":"A.","properties":{"b":{"type":"string","default":"","description":"B."}}}}}' > "$d/$p"
readme '| `a` | a |
| `a.gone` | gone |'; run
expect_rc 1 "case 15"
expect_has 'FAIL: README.md: the configuration table names a.gone, which is not a key of the schema' "case 15"

# 16. $schema needs no row
newdir
printf '%s\n' '{"type":"object","properties":{"$schema":{"type":"string","description":"S. Default: none"},"a":{"type":"string","default":"","description":"A."}}}' > "$d/$p"
readme '| `a` | a |'; run
expect_rc 0 "case 16"; expect_not 'no row for the key $schema' "case 16"

# 17. a README without the table
newdir
printf '%s\n' "$clean" > "$d/$p"; printf '# x\n\nno table here\n' > "$d/README.md"; run
expect_rc 1 "case 17"
expect_has 'FAIL: README.md has no configuration table (the line | Key | What it holds |)' "case 17"

# 18. a first cell with two names counts for both, and a sub-key row counts for its top-level key
newdir
printf '%s\n' '{"type":"object","properties":{"a":{"type":"string","default":"","description":"A."},"b":{"type":"string","default":"","description":"B."},"c":{"type":"object","description":"C.","properties":{"d":{"type":"string","default":"","description":"D."}}}}}' > "$d/$p"
readme '| `a`, `b` | two |
| `c.d` | sub |'; run
expect_rc 0 "case 18"; expect_not 'no row for the key' "case 18"

echo "test-schema-described: ok"
