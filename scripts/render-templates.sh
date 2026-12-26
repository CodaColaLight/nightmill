#!/usr/bin/env bash
# scripts/render-templates.sh - write the project's GitHub issue forms from the nightmill templates, and
# with --rules also the workflow rules as plain Markdown for people who use another coding agent.
#   render-templates.sh [--project <dir>] [--force] [--rules <file>]
#   render-templates.sh -h | --help   print the usage line on standard output and exit 0
# Reads areas, invariants, labels and verification from .claude/nightmill.json and fills the {{...}}
# placeholders in templates/ISSUE_TEMPLATE/*.yml. Without --force an existing form that differs is
# left alone and listed. Needs bash and awk, no jq.
# --rules <file> (iteration 138, #172): also renders templates/agent-rules.md to <file>, a path relative to the project
# folder, under the same rule for an existing file. A bad path or a missing required key exits 1 before any write.
set -euo pipefail
usage_text="usage: render-templates.sh [--project <dir>] [--force] [--rules <file>]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

project=$(pwd); force=0; rules=""; with_rules=0
while [ $# -gt 0 ]; do
  case "$1" in
    --project) project=${2:?}; shift ;;
    --force) force=1 ;;
    --rules)
      case "${2-}" in ""|--*) echo "--rules needs a file path relative to the project folder" >&2; exit 1 ;; esac
      rules=$2; with_rules=1; shift ;;
    *) echo "$usage_text" >&2; exit 1 ;;
  esac
  shift
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/json.sh"

cfg="$project/.claude/nightmill.json"
[ -f "$cfg" ] || { echo "no $cfg (run /nightmill:init)" >&2; exit 1; }
json_load "$cfg" || exit 1
here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
src="$here/../templates/ISSUE_TEMPLATE"
dst="$project/.github/ISSUE_TEMPLATE"

# rules_value NAME KEY [DEFAULT]: exports NAME with the value at KEY, DEFAULT when that is absent or empty, each control
# character a space. The value is read with a sentinel, so a trailing newline is kept and becomes a space too.
rules_value() {
  local v
  v=$(json_get "$2"; printf x); v=${v%x}
  [ -n "$v" ] || v=${3-}
  v=$(printf '%s' "$v" | LC_ALL=C tr '[:cntrl:]' ' ')
  export "$1=$v"
}
# rules_cell: like rules_value, for a value that stands in a Markdown table: | is escaped
rules_cell() {
  rules_value "$@"
  export "$1=$(printf '%s\n' "${!1}" | LC_ALL=C sed 's/|/\\|/g')"
}
render_rules() { # one pass over each line, so a value that itself holds {{...}} is not filled in again
  awk '{
    out = ""; line = $0
    while ((i = index(line, "{{")) > 0 && (j = index(substr(line, i), "}}")) > 0) {
      out = out substr(line, 1, i - 1) ENVIRON[substr(line, i + 2, j - 3)]
      line = substr(line, i + j + 1)
    }
    print out line
  }' "$here/../templates/agent-rules.md"
}
if [ "$with_rules" = 1 ]; then
  case "/$rules/" in
    //*|*//|*/../*) echo "--rules needs a file path inside the project folder, not $rules" >&2; exit 1 ;;
  esac
  [ ! -d "$project/$rules" ] || { echo "--rules needs a file path, and $rules is a folder" >&2; exit 1; }
  for key in github.owner github.repo github.projectNumber maintainer.name verification.check; do
    [ "$(json_get "$key"; printf x)" != x ] \
      || { echo "nightmill.json needs $key for --rules" >&2; exit 1; }
  done
  rules_value R_OWNER github.owner
  rules_value R_REPO github.repo
  rules_value R_PROJECT github.projectNumber
  rules_cell R_MAINTAINER maintainer.name
  rules_value R_CHECK verification.check
  rules_value R_MANUAL_CHECK verification.manualCheckText "Manual check as the story describes"
  rules_value R_STATUS_FIELD board.statusField "Status"
  rules_value R_PRIORITY_FIELD board.priorityField "Priority"
  rules_cell R_BACKLOG board.statuses.backlog "Backlog"
  rules_cell R_READY board.statuses.ready "Ready"
  rules_cell R_SPEC board.statuses.spec "Spec"
  rules_cell R_SPEC_REVIEW board.statuses.specReview "Spec review"
  rules_cell R_APPROVED board.statuses.approved "Approved"
  rules_cell R_IN_PROGRESS board.statuses.inProgress "In progress"
  rules_cell R_REVIEW board.statuses.review "Review"
  rules_cell R_DONE board.statuses.done "Done"
  rules_value R_BUG labels.bug "bug"
  rules_value R_EPIC labels.epic "epic"
  rules_value R_NEEDS_SPEC labels.needsSpec "needs-spec"
  rules_value R_BASE git.baseBranch "main"
  rules_value R_FEATURE git.featurePrefix "feat/"
  rules_value R_FIX git.fixPrefix "fix/"
  rules_value R_SPEC_PREFIX git.specPrefix "spec/"
  rules_value R_MERGE_FLAGS git.mergeFlags "--auto --squash"
  rules_value R_SPEC_DIR iterations.specDir "docs/specs"
  rules_value R_SPEC_PATTERN iterations.specPattern "iteration-<N>-<slug>.md"
  rules_value R_MILESTONE iterations.milestonePattern "iteration-<N>"
  rules_value R_CHANGELOG iterations.changelog "docs/CHANGELOG.md"
  rules_text=$(render_rules)
fi
mkdir -p "$dst"

areas_count=$(json_len areas)
[ "$areas_count" -gt 0 ] || { echo "nightmill.json needs at least one entry in areas" >&2; exit 1; }
# json_quote gives a double-quoted JSON string, which is a valid double-quoted YAML scalar: areas, labels and
# invariants all go through it, so `,` `:` `#` and `"` in them keep the forms valid YAML.
export AREAS; AREAS="["
for ((i = 0; i < areas_count; i++)); do
  if [ "$i" -gt 0 ]; then AREAS+=", "; fi
  AREAS+=$(json_quote "$(json_get "areas[$i]")")
done
AREAS+="]"
# Iteration 57 (#329): only an item that is a string with at least one character is rendered, every character
# kept (a trailing newline too: the value is read with a sentinel, so the command substitution drops nothing);
# the block is removed when no item is rendered.
inv_total=$(json_len invariants); inv_count=0
export INVARIANTS; INVARIANTS=""
for ((i = 0; i < inv_total; i++)); do
  [ "$(json_kind "invariants[$i]")" = string ] || continue
  inv=$(json_get "invariants[$i]"; printf x); inv=${inv%x}
  [ -n "$inv" ] || continue
  if [ "$inv_count" -gt 0 ]; then INVARIANTS+=$'\n'; fi
  INVARIANTS+="        - label: $(json_quote "$inv")"$'\n'"          required: false"
  inv_count=$((inv_count + 1))
done
export CHECK_COMMAND; CHECK_COMMAND=$(json_get verification.check "")
# An empty label or manualCheckText counts as not set (iteration 57, #329)
export MANUAL_CHECK; MANUAL_CHECK=$(json_text verification.manualCheckText "Manual check as the story describes")
export LABEL_EPIC; LABEL_EPIC=$(json_quote "$(json_text labels.epic "epic")")
export LABEL_STORY; LABEL_STORY=$(json_quote "$(json_text labels.story "story")")
export LABEL_BUG; LABEL_BUG=$(json_quote "$(json_text labels.bug "bug")")
export LABEL_NEEDS_SPEC; LABEL_NEEDS_SPEC=$(json_quote "$(json_text labels.needsSpec "needs-spec")")
export INV_COUNT=$inv_count

render() { # file
  awk '
    function sub_all(line, key, val) { # literal replacement, no regex, no & magic
      out = ""; k = "{{" key "}}"
      while ((i = index(line, k)) > 0) { out = out substr(line, 1, i - 1) val; line = substr(line, i + length(k)) }
      return out line
    }
    BEGIN { skip = 0 }
    /^  # \{\{INVARIANTS_BEGIN\}\}$/ { if (ENVIRON["INV_COUNT"] == "0") skip = 1; next }
    /^  # \{\{INVARIANTS_END\}\}$/   { skip = 0; next }
    skip == 1 { next }
    /^\{\{INVARIANTS\}\}$/ { print ENVIRON["INVARIANTS"]; next }
    {
      line = $0
      line = sub_all(line, "AREAS", ENVIRON["AREAS"])
      line = sub_all(line, "CHECK_COMMAND", ENVIRON["CHECK_COMMAND"])
      line = sub_all(line, "MANUAL_CHECK", ENVIRON["MANUAL_CHECK"])
      line = sub_all(line, "LABEL_EPIC", ENVIRON["LABEL_EPIC"])
      line = sub_all(line, "LABEL_STORY", ENVIRON["LABEL_STORY"])
      line = sub_all(line, "LABEL_BUG", ENVIRON["LABEL_BUG"])
      line = sub_all(line, "LABEL_NEEDS_SPEC", ENVIRON["LABEL_NEEDS_SPEC"])
      print line
    }' "$1"
}

kept=()
for f in "$src"/*.yml; do
  name=$(basename "$f")
  out="$dst/$name"
  text=$(render "$f")
  if [ -f "$out" ] && [ "$force" = 0 ]; then
    if [ "$(tr -d '\r' < "$out")" != "$text" ]; then kept+=("$name"); continue; fi
  fi
  printf '%s\n' "$text" > "$out"
  echo "wrote $out"
done
if [ "$with_rules" = 1 ]; then
  out="$project/$rules"
  if [ -f "$out" ] && [ "$force" = 0 ] && [ "$(tr -d '\r' < "$out")" != "$rules_text" ]; then
    kept+=("$rules")
  else
    mkdir -p "$(dirname "$out")"
    printf '%s\n' "$rules_text" > "$out"
    echo "wrote $out"
  fi
fi
if [ ${#kept[@]} -gt 0 ]; then
  echo "kept (differ from the rendered text; use --force to overwrite): ${kept[*]}"
fi
