#!/usr/bin/env bash
# tests/test-lint-strict.sh - the stricter rules of tests/lint.sh (iteration 134, #161): the frontmatter of every skill
# and agent (--skills), a JSON file that does not parse does not abort the lint (--agent-roles), and the changelog's
# version headings and the latest tag (--release-metadata). Each case runs one section on a small copy.
# Needs bash, git, awk and sed, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-lint-strict.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
bad=0

miss() { echo "FAIL: $*"; bad=1; }
run_lint() { # run_lint <dir> <flag>: out and rc of the section in <dir>
  set +e
  out=$(cd "$1" && bash tests/lint.sh "$2" 2>&1); rc=$?
  set -e
}
passes() { # passes <name>: the last run ended well
  if [ "$rc" != 0 ] || [ "$(tail -n 1 <<<"$out")" != "LINT OK" ] || [[ $'\n'$out == *$'\n'FAIL* ]]; then
    miss "$1: expected LINT OK, got exit $rc: $out"
  fi
}
fails_with() { # fails_with <name> <whole line, as an extended regular expression>
  if [ "$rc" != 1 ] || ! grep -qxE -- "$2" <<<"$out"; then miss "$1: expected exit 1 and the line '$2', got exit $rc: $out"; fi
}
copy() { # copy <dir> <file of the checkout>...
  local d=$1 f; shift
  for f in "$@"; do mkdir -p "$d/$(dirname "$f")"; cp "$here/$f" "$d/$f"; done
}

# --- the frontmatter -------------------------------------------------------------------------------------------------
echo "== the frontmatter of the repository's own skills and agents passes"
own="$tmp/own"
# shellcheck disable=SC2046
copy "$own" tests/lint.sh $(cd "$here" && ls skills/*/SKILL.md agents/*.md)
run_lint "$own" --skills
passes "the repository's own skills and agents"

echo "== a broken frontmatter fails with its line"
sk=skills/demo/SKILL.md
ag=agents/helper.md
fm_dir() { # fm_dir <name>: a copy with one good skill and one good agent, in $d
  d="$tmp/fm-$1"
  copy "$d" tests/lint.sh
  mkdir -p "$d/skills/demo" "$d/agents"
  printf '%s\n' '---' 'name: demo' 'description: A demo skill.' '---' '' '# Demo' > "$d/$sk"
  printf '%s\n' '---' 'name: helper' 'description: A helper agent.' 'model: haiku' '---' '' 'Help.' > "$d/$ag"
}
q() { printf '%s' "$1" | sed 's/[.[\*^$()+?{|]/\\&/g'; }
# file_line <file> <text>: the FAIL line of a file, as a regular expression
file_line() { printf 'FAIL: %s:? %s' "$(q "$1")" "$(q "$2")"; }
only_line() { # only_line <name> <file>: exactly one FAIL line names the file
  [ "$(grep -c "^FAIL: $2" <<<"$out" || true)" = 1 ] || miss "$1: not exactly one FAIL line for $2: $out"
}

fm_dir good
run_lint "$d" --skills
passes "a good skill and agent"

fm_dir nostart
printf '%s\n' '# Demo' 'name: demo' 'description: A demo skill.' '---' > "$d/$sk"
run_lint "$d" --skills
fails_with "no first ---" "$(file_line "$sk" 'has no frontmatter')"
only_line "no first ---" "$sk"

fm_dir open
printf '%s\n' '---' 'name: demo' 'description: A demo skill.' '' '# Demo' > "$d/$sk"
run_lint "$d" --skills
fails_with "no closing ---" "$(file_line "$sk" 'the frontmatter does not close')"
only_line "no closing ---" "$sk"

fm_dir body
printf '%s\n' '---' 'description: A demo skill.' '---' 'name: demo' > "$d/$sk"
run_lint "$d" --skills
fails_with "name only in the body" "$(file_line "$sk" 'has no name')"

fm_dir folder
printf '%s\n' '---' 'name: other' 'description: A demo skill.' '---' > "$d/$sk"
run_lint "$d" --skills
fails_with "the name is not the folder" "$(file_line "$sk" "the name is 'other', expected 'demo'")"

fm_dir agentname
printf '%s\n' '---' 'name: other' 'description: A helper agent.' '---' > "$d/$ag"
run_lint "$d" --skills
fails_with "an agent whose name is not its file" "$(file_line "$ag" "the name is 'other', expected 'helper'")"

fm_dir agentnodesc
printf '%s\n' '---' 'name: helper' 'model: haiku' '---' 'description: in the body' > "$d/$ag"
run_lint "$d" --skills
fails_with "an agent without a description" "$(file_line "$ag" 'has no description')"

fm_dir emptydesc
printf '%s\n' '---' 'name: demo' 'description: ' '---' > "$d/$sk"
run_lint "$d" --skills
fails_with "an empty description" "$(file_line "$sk" 'has no description')"

fm_dir twonames
printf '%s\n' '---' 'name: demo' 'name: demo' 'description: A demo skill.' '---' > "$d/$sk"
run_lint "$d" --skills
fails_with "two name lines" "$(file_line "$sk" 'has 2 name lines')"

fm_dir twodesc
printf '%s\n' '---' 'name: demo' 'description: One.' 'description: Two.' '---' > "$d/$sk"
run_lint "$d" --skills
fails_with "two description lines" "$(file_line "$sk" 'has 2 description lines')"

fm_dir inject
printf '%s\n' '---' 'name: demo' 'description: A demo skill.' '---' 'Reads nightmill.json.' > "$d/$sk"
run_lint "$d" --skills
fails_with "the config is mentioned, not injected" "$(file_line "$sk" 'mentions the config but does not inject it')"

fm_dir crlf
for f in "$sk" "$ag"; do awk '{ printf "%s\r\n", $0 }' "$d/$f" > "$d/$f.new"; mv "$d/$f.new" "$d/$f"; done
run_lint "$d" --skills
passes "CRLF line ends"

# --- a JSON file that does not parse ---------------------------------------------------------------------------------
echo "== a schema that does not parse does not abort the lint"
ab="$tmp/abort"
copy "$ab" tests/lint.sh schema/nightmill.schema.json scripts/lib/json.awk scripts/lib/json.sh skills/workflow/roles.md agents/worker.md
printf '{ "broken": \n' > "$ab/schema/nightmill.schema.json"
run_lint "$ab" --agent-roles
fails_with "a broken schema" 'FAIL: schema/nightmill\.schema\.json does not parse'
[ "$(tail -n 1 <<<"$out")" = "LINT FAILED" ] || miss "a broken schema: the lint does not end with LINT FAILED: $out"
bare=$(grep -c '^[[:space:]]*json_load ' "$here/tests/lint.sh" || true)
[ "$bare" = 0 ] || miss "tests/lint.sh has $bare lines that start with json_load, which abort the lint under set -e"

# --- the changelog's versions and the latest tag ---------------------------------------------------------------------
g() { git -C "$repo" -c user.name=t -c user.email=t@example.invalid -c commit.gpgSign=false -c tag.gpgSign=false "$@"; }
rel_files() { # rel_files <dir> <changelog heading lines>...: plugin.json and README at 0.10.0, a changelog of the headings
  local d=$1 h; shift
  copy "$d" tests/lint.sh
  mkdir -p "$d/.claude-plugin"
  printf '{\n  "name": "demo",\n  "version": "0.10.0"\n}\n' > "$d/.claude-plugin/plugin.json"
  printf 'Version 0.10.0.\n' > "$d/README.md"
  { echo '# Changelog'; for h in "$@"; do printf '\n%s\n\n- an entry\n' "$h"; done; } > "$d/CHANGELOG.md"
}
U='## Unreleased'
V10='## 0.10.0 (2026-03-01)'
V9='## 0.9.0 (2026-02-01)'
V8='## 0.8.0 (2026-01-01)'
rel_repo() { # rel_repo <name> <headings>...: a git repository in $repo holding these files, one commit
  repo="$tmp/rel-$1"; shift
  rel_files "$repo" "$@"
  git init -q "$repo"
  g add -A
  g commit -q -m base
}
skipped() { # skipped <name>: the run passes and says the tag was not checked
  passes "$1"
  grep -q '^skipped: the latest tag (.*)$' <<<"$out" || miss "$1: no 'skipped: the latest tag (<reason>)' line: $out"
}
cl() { printf 'FAIL: CHANGELOG\\.md: %s' "$(q "$1")"; }

echo "== the repository's own changelog passes"
repo="$tmp/rel-own"
copy "$repo" tests/lint.sh .claude-plugin/plugin.json CHANGELOG.md README.md
git init -q "$repo"; g add -A; g commit -q -m base
run_lint "$repo" --release-metadata
passes "the repository's own changelog"

echo "== version headings are unique and descending, with one Unreleased first"
rel_repo good "$U" "$V10" "$V9" "$V8"
run_lint "$repo" --release-metadata
skipped "0.10.0 above 0.9.0, no tag"
rel_repo repeated "$U" "$V10" "$V9" "$V9"
run_lint "$repo" --release-metadata
fails_with "a repeated version" "$(cl '0.9.0 is not below 0.9.0')"
rel_repo swapped "$U" "$V10" "$V8" "$V9"
run_lint "$repo" --release-metadata
fails_with "two versions exchanged" "$(cl '0.9.0 is not below 0.8.0')"
rel_repo nodate "$U" "$V10" '## 0.9.0' "$V8"
run_lint "$repo" --release-metadata
fails_with "a heading without a date" "$(cl "'## 0.9.0' is not '## X.Y.Z (YYYY-MM-DD)'")"
rel_repo twounreleased "$U" "$V10" "$U" "$V9"
run_lint "$repo" --release-metadata
fails_with "a second Unreleased" "$(cl "2 '## Unreleased' headings, or not the first")"
rel_repo notfirst "$V10" "$U" "$V9"
run_lint "$repo" --release-metadata
fails_with "Unreleased is not first" "$(cl "1 '## Unreleased' headings, or not the first")"

echo "== the latest reachable tag is the first or the second version"
rel_repo tagfirst "$U" "$V10" "$V9" "$V8"
g tag v0.8.0; g tag v0.10.0; g tag release-99
run_lint "$repo" --release-metadata
passes "the tag on the first heading (the highest of the tags)"
rel_repo tagsecond "$U" "$V10" "$V9" "$V8"
g tag v0.9.0
run_lint "$repo" --release-metadata
passes "the tag on the second heading"
rel_repo tagthird "$U" "$V10" "$V9" "$V8"
g tag v0.8.0
run_lint "$repo" --release-metadata
fails_with "the tag is only the third heading" "$(q 'FAIL: the latest tag v0.8.0 is not one of the first two versions of CHANGELOG.md')"
rel_repo unreachable "$U" "$V10" "$V9" "$V8"
g tag v0.9.0
start=$(g rev-parse HEAD)
g commit -q --allow-empty -m later
g tag v0.11.0
g checkout -q "$start"
run_lint "$repo" --release-metadata
passes "a newer tag that is not reachable"

echo "== without a git checkout at this folder the tag is not checked"
nogit="$tmp/rel-nogit"
rel_files "$nogit" "$U" "$V10" "$V9"
run_lint "$nogit" --release-metadata
skipped "a folder that is not a git checkout"
rel_repo parent "$U" "$V10" "$V9" "$V8"
g tag v0.8.0
rel_files "$repo/sub" "$U" "$V10" "$V9"
run_lint "$repo/sub" --release-metadata
skipped "a folder below the top of a git checkout"

[ "$bad" = 0 ] || exit 1
echo "LINT STRICT OK"
