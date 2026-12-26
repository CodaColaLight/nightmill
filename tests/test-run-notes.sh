#!/usr/bin/env bash
# tests/test-run-notes.sh - the run notes are wired (iteration 137, #170;
# docs/specs/iteration-137-run-notes-file.md, "Tests"). Only the contracts are checked: the config key, the commands the
# skills run, the fixed line's key and text, and the key and script names in the README. Whether a run reads the notes
# before step 1 and does not follow them is the manual check's.
#   tests/test-run-notes.sh [<root>]   # root: the checkout to read (default: this one)
set -uo pipefail
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
bad=0
fail() { echo "FAIL: $*" >&2; bad=1; }
# shellcheck source=../scripts/lib/json.sh
. "$root/scripts/lib/json.sh"

default=.git/nightmill/notes.md
if json_load "$root/schema/nightmill.schema.json"; then
  [ "$(json_get properties.notes.properties.file.type)" = string ] || fail "schema: notes.file is not a string"
  [ "$(json_get properties.notes.properties.file.default)" = "$default" ] || fail "schema: notes.file has no default $default"
  [ -n "$(json_get properties.notes.properties.file.description)" ] || fail "schema: notes.file has no description"
else
  fail "schema/nightmill.schema.json does not parse"
fi
if json_load "$root/templates/nightmill.example.json"; then
  [ "$(json_get notes.file)" = "$default" ] || fail "templates/nightmill.example.json: notes.file is not $default"
else
  fail "templates/nightmill.example.json does not parse"
fi

has() { grep -qF -- "$2" "$root/$1" || fail "$1 does not contain: $2"; }
call='bash "${CLAUDE_PLUGIN_ROOT}/scripts/notes.sh"'
for f in skills/next/SKILL.md skills/fix/SKILL.md; do
  has "$f" "$call --read"
  has "$f" 'workflow.notes-could-not-run'
done
for f in skills/next/SKILL.md skills/fix/SKILL.md skills/fix/batch.md; do
  has "$f" "$call --add --issue <n> <<'NIGHTMILL_NOTES_EOF'"
done

got=$(bash "$root/scripts/line.sh" workflow.notes-could-not-run answer=x 2>&1)
[ "$got" = 'The notes file could not be used: x.' ] || fail "line.sh workflow.notes-could-not-run answer=x prints: $got"

has README.md '| `scripts/notes.sh` |'
has README.md '`notes.file`'

exit "$bad"
