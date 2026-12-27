#!/usr/bin/env bash
# tests/test-lib-low-defects.sh - low-severity defects of the shared libraries and the status page (#323, from #140):
#   1. json_load keeps the previous document when a parse fails
#   2. an exported CDPATH corrupts JSON_LIB_DIR and the here= of status.sh
#   3. status.awk cuts a title inside a UTF-8 character and counts bytes for the column widths
# Needs bash and awk, no network.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-lib-low.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset CDPATH
export LC_ALL=C LANG=C LANGUAGE=C

fail() { echo "FAIL: $*" >&2; exit 1; }

echo "== json_load drops the previous document when a parse fails"
printf '{ "a": "first" }\n' > "$tmp/good.json"
printf '{ "a": \n' > "$tmp/bad.json"
got=$(
  # shellcheck source=/dev/null
  . "$here/scripts/lib/json.sh"
  json_load "$tmp/good.json" || exit 3
  [ "$(json_get a)" = first ] || exit 4
  json_load "$tmp/bad.json" 2>/dev/null && exit 5
  json_get a none
) || fail "json_load setup failed (code $?)"
[ "$got" = none ] || fail "after a failed json_load the old value is still read: '$got'"

echo "== an exported CDPATH does not break JSON_LIB_DIR"
got=$(cd "$here/scripts" && CDPATH="$here/scripts" bash -c '. lib/json.sh; printf "%s" "$JSON_LIB_DIR"') || fail "sourcing json.sh failed"
[ "$got" = "$here/scripts/lib" ] || fail "JSON_LIB_DIR is '$got', expected '$here/scripts/lib'"

# a throwaway project and a fake gh, for status.sh
git init -q -b main "$tmp/work"
mkdir -p "$tmp/work/.claude" "$tmp/bin" "$tmp/fix"
cat > "$tmp/work/.claude/nightmill.json" <<'JSON'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "git": { "baseBranch": "main", "specPrefix": "spec/" }
}
JSON
cp -r "$here/scripts" "$tmp/work/scripts"
export FAKE_DEPS="$here/tests/fixtures/deps/gh-deps.sh"
unset DEPS_FIX DEPS_MODE DEPS_BOARD DEPS_LOG
cat > "$tmp/bin/gh" <<'SH'
#!/usr/bin/env bash
# iteration 141 (#521): the dependency query of status.sh, answered without dependencies
case "$*" in *blockedBy*) exec bash "$FAKE_DEPS" "$@" ;; esac
case "$1 $2" in
  "project item-list") cat "$GH_FIX/items.json" ;;
  "project view") echo '{"id": "PVT_test", "number": 1}' ;;
  "pr list") echo '[]' ;;
  "api graphql") echo '{"data":{"repositoryOwner":{"projectV2":{"items":{"pageInfo":{"hasNextPage":false,"endCursor":"x"},"nodes":[]}}}}}' ;;
  *) echo "unexpected gh call: $*" >&2; exit 1 ;;
esac
SH
chmod +x "$tmp/bin/gh"
: > "$tmp/procs-empty"

# item <number> <title>
item() {
  printf '{"id":"PVTI_%s","content":{"number":%s,"title":"%s","type":"Issue","repository":"acme/widgets"},"labels":["story"],"status":"Approved","title":"%s"}' "$1" "$1" "$2" "$2"
}
run_status() { # run_status <script path relative to the project>: output in $tmp/out.txt
  (cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$tmp/fix" NIGHTMILL_NOW=1793880000 NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty" bash "$1") > "$tmp/out.txt" 2> "$tmp/err.txt" || fail "status.sh exit code $?: $(cat "$tmp/err.txt")"
}
printf '{"items":[%s,%s]}\n' "$(item 1 "[Story] abcdefgh")" "$(item 2 "[Story] ÄÄÄÄÄÄÄÄ")" > "$tmp/fix/items.json"

echo "== status.sh finds its library with an exported CDPATH"
run_status scripts/status.sh
cp "$tmp/out.txt" "$tmp/plain.txt"
set +e
(cd "$tmp/work" && CDPATH="$tmp/work" PATH="$tmp/bin:$PATH" GH_FIX="$tmp/fix" NIGHTMILL_NOW=1793880000 NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty" bash scripts/status.sh) > "$tmp/out.txt" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 0 ] || fail "status.sh with CDPATH exits $code: $(cat "$tmp/err.txt")"
cmp -s "$tmp/plain.txt" "$tmp/out.txt" || fail "status.sh prints something else with CDPATH set"

echo "== status.awk: column widths count characters, not bytes"
run_status scripts/status.sh
# drop the UTF-8 continuation bytes: what is left has one byte per character
chars=$(tr -d '\200-\277' < "$tmp/out.txt")
pa=$(printf '%s\n' "$chars" | grep '^ *1  ' || true)
pb=$(printf '%s\n' "$chars" | grep '^ *2  ' || true)
[ -n "$pa" ] && [ -n "$pb" ] || fail "rows not found: $(cat "$tmp/out.txt")"
sa=${pa%%Approved*}; sb=${pb%%Approved*}
[ "${#sa}" = "${#sb}" ] || fail "the Status column is not aligned (by characters): '$pa' / '$pb'"

echo "== status.awk: a long title is not cut inside a character"
long="[Story] $(printf 'Ä%.0s' $(seq 1 40))"
printf '{"items":[%s]}\n' "$(item 3 "$long")" > "$tmp/fix/items.json"
run_status scripts/status.sh
# whole characters only: every lead byte 0xC3 of the title is followed by a continuation byte
broken=$(tr '\303' 'L' < "$tmp/out.txt" | tr -d '\200-\277' | tr -d -c 'L' | wc -c | tr -d ' ')
whole=$(tr -d -c '\303' < "$tmp/out.txt" | wc -c | tr -d ' ')
cont=$(tr -d -c '\200-\277' < "$tmp/out.txt" | wc -c | tr -d ' ')
[ "$whole" = "$cont" ] || fail "a title is cut in the middle of a UTF-8 character ($whole lead bytes, $cont continuation bytes)"
[ "$broken" = 33 ] || fail "the title is not cut after 33 characters ($broken)"
echo "ok"
