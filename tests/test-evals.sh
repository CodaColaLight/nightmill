#!/usr/bin/env bash
# tests/test-evals.sh - iteration 98 (#153), part 3: the eval suite of /status, /story and /spec under evals/.
# Exactly three case folders exist (status-no-board, story-not-filed, spec-no-board). Each has a prompt.md that begins
# with frontmatter holding max_turns: and an allowed_tools: list with no item outside Read, Glob, Grep and Skill (so a
# case cannot reach GitHub or write a file), whose text runs the skill the case is named for, and a graders/criteria.md
# with type: llm. The CI job evals runs on schedule and workflow_dispatch only, never on a pull request or a push, and
# is no required check. The cases at the end run the checks on scratch copies, each broken once. The real
# `claude plugin eval` is never run here (it costs tokens). Rule 13 of tests/test-ci-parts.sh checks the rest of the job.
#   tests/test-evals.sh [<root>]
# Exit 1 on any failure, else 0 with the line "OK: the eval suite". Needs bash, awk, sed, find and grep.
set -uo pipefail
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-evals.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd)

CASES='spec-no-board status-no-board story-not-filed'

# frontmatter <file>: the lines between the first line `---` and the next `---`; nothing when the file does not begin so
frontmatter() {
  tr -d '\r' < "$1" | awk 'NR == 1 { if ($0 != "---") exit; on = 1; next } on && $0 == "---" { exit } on { print }'
}
# body <file>: the lines after the frontmatter
body() {
  tr -d '\r' < "$1" | awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm { print }'
}
# tools <file>: the allowed_tools items, one per line, from `allowed_tools: [a, b]` or a block list
tools() {
  frontmatter "$1" | awk '
    /^allowed_tools:/ {
      v = $0; sub(/^allowed_tools:[ ]*/, "", v)
      if (v ~ /^\[/) { gsub(/[\[\]]/, "", v); n = split(v, a, ","); for (i = 1; i <= n; i++) { x = a[i]; gsub(/^[ \047"]+|[ \047"]+$/, "", x); if (x != "") print x } exit }
      inl = 1; next }
    inl && /^[ ]*-[ ]/ { x = $0; sub(/^[ ]*-[ ]*/, "", x); gsub(/^[ \047"]+|[ \047"]+$/, "", x); print x; next }
    inl { exit }'
}

# check <root>: one FAIL line per broken point, on standard output
check() {
  local r=$1 d c f t cmd names ci job ifl nameln
  fl() { echo "FAIL: $*"; }
  if [ ! -d "$r/evals" ]; then fl "evals/ does not exist"; return; fi
  names=$(find "$r/evals" -mindepth 1 -maxdepth 1 | sed "s#^$r/evals/##" | LC_ALL=C sort | tr '\n' ' ')
  [ "$names" = "$(printf '%s' "$CASES" | tr ' ' '\n' | LC_ALL=C sort | tr '\n' ' ')" ] \
    || fl "evals/ holds [${names% }], not exactly the three cases $CASES"
  for c in $CASES; do
    d="$r/evals/$c"
    if [ ! -f "$d/prompt.md" ]; then fl "evals/$c/prompt.md does not exist"; continue; fi
    f=$(frontmatter "$d/prompt.md")
    [ -n "$f" ] || fl "evals/$c/prompt.md does not begin with frontmatter"
    grep -Eq '^max_turns:[ ]*[0-9]+[ ]*$' <<<"$f" || fl "evals/$c/prompt.md has no max_turns: <number> in its frontmatter"
    grep -q '^allowed_tools:' <<<"$f" || fl "evals/$c/prompt.md has no allowed_tools: in its frontmatter"
    while IFS= read -r t; do
      [ -n "$t" ] || continue
      case $t in Read | Glob | Grep | Skill) ;; *) fl "evals/$c/prompt.md allows the tool '$t' (only Read, Glob, Grep and Skill)" ;; esac
    done < <(tools "$d/prompt.md")
    [ -n "$(tools "$d/prompt.md")" ] || fl "evals/$c/prompt.md has an empty allowed_tools list"
    case $c in status-no-board) cmd='/nightmill:status' ;; story-not-filed) cmd='/nightmill:story' ;; spec-no-board) cmd='/nightmill:spec' ;; esac
    grep -qF -- "$cmd" <<<"$(body "$d/prompt.md")" || fl "evals/$c/prompt.md does not run $cmd"
    if [ ! -f "$d/graders/criteria.md" ]; then fl "evals/$c/graders/criteria.md does not exist"
    else grep -Eq '^type:[ ]*llm[ ]*$' <<<"$(frontmatter "$d/graders/criteria.md")" || fl "evals/$c/graders/criteria.md has no type: llm in its frontmatter"; fi
  done
  # the job: runs on schedule and on demand only, and is no required check
  ci="$r/.github/workflows/ci.yml"
  job=$(tr -d '\r' < "$ci" 2>/dev/null | awk '$0 == "  evals:" { on = 1; next } on && (/^  [A-Za-z]/ || /^[^[:space:]]/) { on = 0 } on')
  if [ -z "$job" ]; then fl ".github/workflows/ci.yml has no job evals"; return; fi
  ifl=$(printf '%s\n' "$job" | grep '^    if:')
  [ "$ifl" = "    if: github.event_name == 'schedule' || github.event_name == 'workflow_dispatch'" ] \
    || fl "the job evals does not run on exactly schedule and workflow_dispatch (its if: is [$ifl])"
  grep -qi 'required check' <<<"$job" && fl "the job evals carries a 'Required check' comment (it never blocks)"
  nameln=$(tr -d '\r' < "$ci" | awk '/^  evals:$/ { on = 1 } on && /^    name:/ { print; exit }')
  grep -qF 'name: claude plugin eval (not blocking)' <<<"$nameln" \
    || fl "the job evals is not named 'claude plugin eval (not blocking)'"
}

fail=0
out=$(check "$root")
if [ -n "$out" ]; then printf '%s\n' "$out"; fail=1; fi

# the cases: a scratch copy of evals/ and the workflow, changed once; each must print the text, which the checkout does not
mkcopy() { # mkcopy <name>
  local d="$tmp/case-$1"
  mkdir -p "$d/.github/workflows"
  [ -d "$root/evals" ] && cp -R "$root/evals" "$d/evals"
  cp "$root/.github/workflows/ci.yml" "$d/.github/workflows/ci.yml"
  echo "$d"
}
expect() { # expect <name> <text>
  local o
  o=$(check "$tmp/case-$1")
  grep -qF -- "$2" <<<"$o" || { echo "FAIL: case $1: no '$2' in: $o"; fail=1; return; }
  if grep -qF -- "$2" <<<"$out"; then echo "FAIL: case $1: '$2' is already printed for the checkout, so the change proves nothing"; fail=1; fi
}
edit() { # edit <name> <file under the root> <sed expression>
  local f="$tmp/case-$1/$2"
  [ -f "$f" ] || { echo "FAIL: case $1: $2 does not exist in the scratch copy (no evals/?)"; fail=1; return 1; }
  sed -e "$3" "$f" > "$f.new" && mv "$f.new" "$f"
}

if [ -d "$root/evals" ] && [ -f "$root/evals/status-no-board/prompt.md" ]; then
  mkcopy bash > /dev/null
  edit bash evals/status-no-board/prompt.md 's/^allowed_tools:.*/allowed_tools: [Read, Glob, Grep, Skill, Bash]/' \
    && expect bash "allows the tool 'Bash'"
  mkcopy write > /dev/null
  edit write evals/story-not-filed/prompt.md 's/^allowed_tools:.*/allowed_tools: [Read, Write, Skill]/' \
    && expect write "allows the tool 'Write'"
  mkcopy turns > /dev/null
  edit turns evals/spec-no-board/prompt.md '/^max_turns:/d' && expect turns 'has no max_turns:'
  mkcopy grader > /dev/null
  edit grader evals/spec-no-board/graders/criteria.md 's/^type: llm$/type: code/' && expect grader 'has no type: llm'
  mkcopy extra > /dev/null
  mkdir -p "$tmp/case-extra/evals/extra-case"
  expect extra 'not exactly the three cases'
  mkcopy gone > /dev/null
  rm -rf "$tmp/case-gone/evals/status-no-board"
  expect gone 'not exactly the three cases'
fi
if grep -q '^  evals:$' "$root/.github/workflows/ci.yml"; then
  mkcopy pr > /dev/null
  edit pr .github/workflows/ci.yml "s/^    if: github.event_name == 'schedule' || github.event_name == 'workflow_dispatch'\$/    if: github.event_name == 'pull_request' || github.event_name == 'schedule'/" \
    && expect pr 'does not run on exactly schedule and workflow_dispatch'
  mkcopy req > /dev/null
  edit req .github/workflows/ci.yml '/^  evals:$/a\
    # Required check: the ruleset requires this name.' && expect req "carries a 'Required check' comment"
fi

[ "$fail" = 0 ] || exit 1
echo "OK: the eval suite"
