#!/usr/bin/env bash
# scripts/lib/json.sh - read JSON from bash without jq. Source it:  . "$(dirname "$0")/lib/json.sh"
# The parsing is done by json.awk (POSIX awk, run with LC_ALL=C); the functions below query the records it
# prints. Paths are keys joined with dots and [i] for an array item: worktrees.warmup[0].command.
# A key that contains a dot, a bracket, a tab or a newline cannot be addressed by path.
#
#   json_load FILE            parse FILE and keep the records in JSON_FLAT; prints the error and returns 1
#                             for an unreadable or invalid file, and then JSON_FLAT is empty (the previous document is gone)
#   json_check FILE           like json_load but keeps nothing (is the file valid JSON?)
#   json_get PATH [DEFAULT]   the string value at PATH, decoded; DEFAULT (empty when not given) when the
#                             path is absent, null, an object or an array
#   json_text PATH [DEFAULT]  the string value at PATH, decoded; DEFAULT (empty when not given) when the
#                             path is absent, null, an object, an array or the empty string (iteration 57)
#   json_kind PATH            the kind of the value at PATH (string, number, boolean, null, object, array);
#                             empty when absent
#   json_len PATH             the number of items of the array or object at PATH; 0 when absent
#   json_keys PATH            the keys of the object at PATH, one per line, in file order (PATH "" = root)
#   json_has PATH             exit code 0 when PATH exists, also when its value is null
#   json_quote STRING         STRING as a JSON string literal, like jq's tojson
#   json_marker SLOT BRANCH SINCE [ISSUE KIND]   the slot marker text, byte for byte what jq -n printed before
#   json_marker_report SLOT BRANCH SINCE SKILL ROLE STEP REPORTED [ISSUE KIND]   the marker after a report (iteration 23)
#   json_marker_taking SLOT BRANCH SINCE [PID [ISSUE KIND]]   the marker of a take's claim, "state": "taking"
#                             (iteration 34); without PID (or with an empty one) the same text without the pid line
#                             (a claim left behind)
#                             ISSUE and KIND (iteration 79): the keys "issue" (bare) and "issueKind" directly after
#                             since; an empty or absent ISSUE writes neither, the text of before byte for byte

JSON_LIB_DIR=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
JSON_FLAT=""

_json_awk() { LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk"; }

json_load() {
  local out
  out=$(JSON_MODE=flat JSON_FILE="$1" _json_awk) || { JSON_FLAT=""; return 1; }
  JSON_FLAT=$out
}

json_check() {
  JSON_MODE=check JSON_FILE="$1" _json_awk
}

json_get() {
  local p=$1 def=${2-} res val
  res=$(printf '%s\n' "$JSON_FLAT" | JSON_P=$p LC_ALL=C awk -F '\t' '
    $1 == ENVIRON["JSON_P"] { kind = $2; val = $3; found = 1 }
    END {
      if (found && (kind == "string" || kind == "number" || kind == "boolean")) print kind "\t" val
      else print "-"
    }')
  if [ "$res" = "-" ]; then printf '%s' "$def"; return 0; fi
  val=${res#*$'\t'}
  printf '%b' "$val"
}

json_text() {
  local v
  v=$(json_get "$1")
  if [ -z "$v" ]; then printf '%s' "${2-}"; else printf '%s' "$v"; fi
}

json_kind() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '
    $1 == ENVIRON["JSON_P"] { k = $2 }
    END { print k }'
}

json_len() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '
    $1 == ENVIRON["JSON_P"] && ($2 == "array" || $2 == "object") { n = $3 }
    END { print n + 0 }'
}

json_keys() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '
    BEGIN { p = ENVIRON["JSON_P"]; pl = length(p); if (pl > 0) { p = p "."; pl++ } }
    $1 != "" && (pl == 0 || substr($1, 1, pl) == p) {
      rest = substr($1, pl + 1)
      if (rest != "" && index(rest, ".") == 0 && index(rest, "[") == 0) print rest
    }'
}

json_has() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '
    $1 == ENVIRON["JSON_P"] { f = 1 }
    END { exit !f }'
}

json_quote() {
  JSON_MODE=quote JSON_S=$1 _json_awk
}

# _json_issue ISSUE KIND: sets _JSON_ISSUE to the two key lines of a take's issue (iteration 79), each ending in
# ",<LF>"; empty for an empty ISSUE. ISSUE is written bare, KIND quoted; neither is checked here (slot.sh checks both
# at the take).
_json_issue() {
  _JSON_ISSUE=""
  [ -n "${1-}" ] || return 0
  printf -v _JSON_ISSUE '  "issue": %s,\n  "issueKind": %s,\n' "$1" "$(json_quote "${2-}")"
}

json_marker() {
  if [ -n "${4-}" ]; then
    printf '{\n  "slot": %s,\n  "branch": %s,\n  "since": %s,\n  "issue": %s,\n  "issueKind": %s\n}\n' "$1" "$(json_quote "$2")" "$(json_quote "$3")" "$4" "$(json_quote "${5-}")"
  else
    printf '{\n  "slot": %s,\n  "branch": %s,\n  "since": %s\n}\n' "$1" "$(json_quote "$2")" "$(json_quote "$3")"
  fi
}

json_marker_report() {
  _json_issue "${8-}" "${9-}"
  printf '{\n  "slot": %s,\n  "branch": %s,\n  "since": %s,\n%s  "skill": %s,\n  "role": %s,\n  "step": %s,\n  "reported": %s\n}\n' \
    "$1" "$(json_quote "$2")" "$(json_quote "$3")" "$_JSON_ISSUE" "$(json_quote "$4")" "$(json_quote "$5")" "$(json_quote "$6")" "$(json_quote "$7")"
}

json_marker_taking() {
  _json_issue "${5-}" "${6-}"
  if [ -n "${4-}" ]; then
    printf '{\n  "slot": %s,\n  "branch": %s,\n  "since": %s,\n%s  "state": "taking",\n  "pid": %s\n}\n' "$1" "$(json_quote "$2")" "$(json_quote "$3")" "$_JSON_ISSUE" "$4"
  else
    printf '{\n  "slot": %s,\n  "branch": %s,\n  "since": %s,\n%s  "state": "taking"\n}\n' "$1" "$(json_quote "$2")" "$(json_quote "$3")" "$_JSON_ISSUE"
  fi
}
