#!/usr/bin/env bash
# scripts/lib/deps.sh - which issues wait for other issues (iteration 141, #521; the rule is in
# docs/specs/iteration-141-issue-dependencies.md, decisions 1 to 5). Source it after lib/gh.sh:
#   . "$(dirname "$0")/lib/deps.sh"
#
#   deps_set OWNER REPO PROJECT FIELD DONE   the repository, the project number, the name of the status field
#                            (board.statusField) and of the status Done (board.statuses.done)
#   deps_read FILE N...      writes one line '<n> TAB <text>' per given issue that waits into FILE, in ascending order,
#                            and nothing for the others; the text is '#<n> waits for #<a> (<status>), ...', with
#                            '; circle of dependencies: #<n> > ... > #<n>' when the issue is in one. Returns 1 when the
#                            dependencies could not be read, the reason in DEPS_WHY: that never means "none".
#
# A dependency is a line 'Depends on: #<n>[, #<n>]...' of the issue's body, or an entry of GitHub's "blocked by" relation
# in the same repository. It reads GitHub, not the board listing: one gh api graphql query for up to 50 issues, through
# gh_call, repeated for each further level of open dependencies; each issue is read once, 500 at most. Without a given
# issue it makes no call. The parsing is in deps.awk. FILE.* are its temporary files, removed at the end.

DEPS_LIB_DIR=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DEPS_WHY=""

deps_set() { _deps_owner=$1; _deps_repo=$2; _deps_project=$3; _deps_field=$4; _deps_done=$5; }

# _deps_awk <step> <file> [<numbers>]: one step of deps.awk; the file is the answer (parse) or the walk (next, text)
_deps_awk() {
  JSON_MODE='' DEPS_STEP=$1 DEPS_ANSWER=$2 DEPS_WALK=$2 DEPS_ASKED=${3-} DEPS_GIVEN=${3-} DEPS_OWNER=$_deps_owner \
    DEPS_PROJECT=$_deps_project DEPS_DONE=$_deps_done LC_ALL=C awk -f "$DEPS_LIB_DIR/json.awk" -f "$DEPS_LIB_DIR/deps.awk"
}

# _deps_query <file> <n>...: read these issues (50 at most) and add their records to <file>.walk
_deps_query() {
  local file=$1 q n rc=0
  shift
  # $o, $r and $s are GraphQL variables, not the shell's
  # shellcheck disable=SC2016
  q='query($o: String!, $r: String!, $s: String!) { repository(owner: $o, name: $r) { nameWithOwner'
  for n in "$@"; do q="$q i$n: issue(number: $n) { ...dependencies }"; done
  # shellcheck disable=SC2016
  q="$q"' } } fragment dependencies on Issue { state stateReason body blockedBy(first: 50) { nodes { number repository { nameWithOwner } } } projectItems(first: 50, includeArchived: true) { nodes { isArchived project { number owner { ... on User { login } ... on Organization { login } } } fieldValueByName(name: $s) { ... on ProjectV2ItemFieldSingleSelectValue { name } } } } }'
  gh_call api graphql -f query="$q" -f o="$_deps_owner" -f r="$_deps_repo" -f s="$_deps_field" > "$file.answer" 2> "$file.err" || rc=$?
  # gh ends with 1 when an issue does not exist, with the answer for the others: the answer decides, but for a timeout
  # and a failure that names no error in it
  if [ "$rc" != 124 ] && _deps_awk parse "$file.answer" "$*" > "$file.part" 2> /dev/null &&
    { [ "$rc" = 0 ] || grep -q "$(printf '\tmissing\t')" "$file.part"; }; then
    cat "$file.part" >> "$file.walk"
    return 0
  fi
  DEPS_WHY=$(tr -d '\r' < "$file.err" | awk 'NF { print; exit }')
  if [ -z "$DEPS_WHY" ]; then
    if [ "$rc" = 0 ]; then DEPS_WHY="the answer of gh api graphql is not usable"; else DEPS_WHY="exit $rc"; fi
  fi
  return 1
}

_deps_walk() { # _deps_walk <file> <n>...
  local file=$1 given ask n total=0
  shift
  : > "$file.walk" || { DEPS_WHY="cannot write $file.walk"; return 1; }
  given=$(printf '%s\n' "$@" | sort -n -u | tr '\n' ' ')
  ask=$given
  while :; do
    # the numbers are digits only, so splitting them on blanks is safe
    # shellcheck disable=SC2086
    set -- $ask
    [ $# -gt 0 ] || break
    total=$((total + $#))
    if [ "$total" -gt 500 ]; then DEPS_WHY="more than 500 issues"; return 1; fi
    while [ $# -gt 0 ]; do
      n=$#; [ "$n" -le 50 ] || n=50
      _deps_query "$file" "${@:1:$n}" || return 1
      shift "$n"
    done
    ask=$(_deps_awk next "$file.walk" "$given") || { DEPS_WHY="awk could not read the dependencies"; return 1; }
  done
  _deps_awk text "$file.walk" "$given" > "$file" || { DEPS_WHY="awk could not read the dependencies"; return 1; }
}

deps_read() {
  local file=$1 rc=0
  DEPS_WHY=""
  : > "$file" || { DEPS_WHY="cannot write $file"; return 1; }
  shift
  [ $# -gt 0 ] || return 0
  _deps_walk "$file" "$@" || rc=1
  rm -f "$file.walk" "$file.answer" "$file.part" "$file.err"
  return "$rc"
}
