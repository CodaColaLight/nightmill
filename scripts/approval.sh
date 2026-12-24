#!/usr/bin/env bash
# scripts/approval.sh - who last set the issue's board status to Approved, and is that login an admin of the
# repository? The board route of /next's approval check (nightmill, iteration 101, #490). The rules and the lines are
# in docs/specs/iteration-101-approval-status-event.md (decisions 2 to 7, rule 3); docs/decisions/0007 records them.
#
#   approval.sh --issue <n> [--by-rule]
#   approval.sh -h | --help    # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project. It reads the base branch's .claude/nightmill.json
# (scripts/lib/baseconfig.sh; github.owner, github.repo, github.projectNumber, github.ghTimeoutSeconds,
# board.statusField, board.statuses.approved) and makes at most two gh calls, each through scripts/lib/gh.sh (gh_call):
#   1. one gh api graphql query: the newest 100 ProjectV2ItemStatusChangedEvent of the issue's timeline
#      (timelineItems(last: 100, itemTypes: [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT])), as the line "ok" and one row of
#      seven tab-separated fields per event (project owner, project number, status, actor type, actor login, time,
#      wasAutomated); only events of the configured project (owner compared lower-cased) count, and the last one decides;
#   2. when that event is to Approved and its actor may be an admin (a User, not automated, a login of the pattern
#      ^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$, at most 39 characters): gh api repos/<o>/<r>/collaborators/<login>/permission.
# It writes nothing, fetches nothing and changes nothing on GitHub. Rows are split with awk -F'\t' (an IFS read would
# merge the empty fields of an unknown actor).
# On exits 0, 1, 3 and 4 it prints exactly one line on standard output and nothing on standard error:
#   0 found      Approval of #<n>: set to <A> on the board by <login> at <time>, an admin of <o>/<r>.
#   1 refused    Stopped: #<n> was set to <A> on the board by <who> at <time>, not an admin of <o>/<r>. ...
#   3 fall back  The board's status change of #<n> to <A> cannot be used (<reason>); checking the label and the review instead.
#   4 role       Stopped: the approval of #<n> could not be read: the role of <login> on <o>/<r>: <gh's message>. ...
#   2 a usage error or a configuration that cannot be read (the message on standard error only).
#
# --by-rule (iteration 129, #653; docs/specs/iteration-129-auto-approve-by-rule.md, docs/decisions/0009) applies the
# rule of approval.byRule. The key is on only when approval.byRule.enabled is the boolean true in the base branch's
# configuration (scripts/lib/baseconfig.sh); absent, false or any other value is off, and the working tree's file is
# never read for it. Off, it makes no gh call and prints, exit 5:
#   5 not passed #<n> waits for the maintainer: approval.byRule is off (approval.byRule).
set -uo pipefail
usage_text="usage: approval.sh --issue <n>"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

issue=""
by_rule=""
while [ $# -gt 0 ]; do
  case "$1" in
    --issue)
      [ $# -ge 2 ] || usage
      [[ "$2" =~ ^[1-9][0-9]{0,8}$ ]] || usage
      [ -z "$issue" ] || usage
      issue=$2
      shift ;;
    --by-rule)
      [ -z "$by_rule" ] || usage
      by_rule=1 ;;
    *) usage ;;
  esac
  shift
done
[ -n "$issue" ] || usage

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"

tmpfiles=()
cleanup() { [ ${#tmpfiles[@]} -eq 0 ] || rm -f "${tmpfiles[@]}"; }
trap cleanup EXIT
cannot() { echo "approval: cannot check: $*" >&2; exit 2; }

# --- the config (the base branch's; a fallback note of baseconfig.sh is not printed: stderr stays empty) ---
gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || cannot "run approval.sh from inside a git checkout of the project"
main=$(dirname "$gitdir")
base_config "$main" || cannot "$base_cfg_stop"
[ -z "$base_cfg_tmp" ] || tmpfiles+=("$base_cfg_tmp")
[ -f "$base_cfg_file" ] || cannot "no $base_cfg_file (run /nightmill:init)"
if ! err=$(json_load "$base_cfg_file" 2>&1); then cannot "$err"; fi
json_load "$base_cfg_file"
gh_timeout_set "$(json_get github.ghTimeoutSeconds)" 2>/dev/null
owner=$(json_get github.owner)
repo=$(json_get github.repo)
project=$(json_get github.projectNumber)
field=$(json_get board.statusField Status)
A=$(json_get board.statuses.approved Approved)
[ -n "$owner" ] || cannot "github.owner is not set in $base_cfg_from"
[ -n "$repo" ] || cannot "github.repo is not set in $base_cfg_from"
[[ "$project" =~ ^[1-9][0-9]*$ ]] || cannot "github.projectNumber is not a number in $base_cfg_from"
[ -n "$A" ] || A=Approved
or="$owner/$repo"

# --- iteration 129, decision 1: approval.byRule is on only as the boolean true on the base branch ---
rule_on=""
[ "$(json_kind approval.byRule.enabled)" = boolean ] && [ "$(json_get approval.byRule.enabled)" = true ] && rule_on=1
if [ -n "$by_rule" ]; then
  wait_line() { printf '#%s waits for the maintainer: %s (approval.byRule).\n' "$issue" "$1"; exit 5; }
  [ -n "$rule_on" ] || wait_line "approval.byRule is off"
  # The conditions after "on" (decision 3) are not applied yet: nothing is set, the story waits for the maintainer.
  wait_line "the conditions of approval.byRule are not checked by this version"
fi

errf=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
tmpfiles+=("$errf")

fall() {
  printf "The board's status change of #%s to %s cannot be used (%s); checking the label and the review instead.\n" "$issue" "$A" "$1"
  exit 3
}
# first_err: the first non-empty line gh wrote on standard error ("" when none)
first_err() {
  LC_ALL=C awk '{ sub(/\r$/, "") } NF { print; exit }' "$errf"
}

# --- decision 5: the event names no field; only the built-in Status ---
[ "$field" = Status ] || fall "the status field is $field, not Status"

# --- decision 2: the one query ---
query='query($o: String!, $r: String!, $n: Int!) { repository(owner: $o, name: $r) { issue(number: $n) { timelineItems(last: 100, itemTypes: [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT]) { nodes { ... on ProjectV2ItemStatusChangedEvent { createdAt status wasAutomated actor { __typename login } project { number owner { ... on User { login } ... on Organization { login } } } } } } } } }'
filter='if (.data.repository.issue.timelineItems.nodes | type) == "array" then "ok", (.data.repository.issue.timelineItems.nodes[] | [(.project.owner.login // ""), ((.project.number // "") | tostring), .status, (.actor.__typename // ""), (.actor.login // ""), .createdAt, (.wasAutomated | tostring)] | @tsv) else "unreadable" end'
unread="an answer approval.sh cannot read"
if ! answer=$(gh_call api graphql -f query="$query" -f o="$owner" -f r="$repo" -F n="$issue" --jq "$filter" 2>"$errf"); then
  msg=$(first_err)
  fall "the status changes could not be read: ${msg:-$unread}"
fi

# --- decisions 3 and 7: the last counted event, or none, or an answer that cannot be read ---
# Prints "bad", "none", or "row" and then the seven fields of the last counted event, one per line.
last=$(printf '%s\n' "$answer" | O=$(printf '%s' "$owner" | tr '[:upper:]' '[:lower:]') P=$project LC_ALL=C awk -F '\t' '
  { sub(/\r$/, "") }
  NR == 1 { if ($0 != "ok") { bad = 1; exit } next }
  NF != 7 { bad = 1; exit }
  tolower($1) == ENVIRON["O"] && $2 == ENVIRON["P"] { found = 1; for (i = 1; i <= 7; i++) f[i] = $i }
  END {
    if (bad || NR == 0) { print "bad"; exit }
    if (!found) { print "none"; exit }
    print "row"
    for (i = 1; i <= 7; i++) print f[i]
  }')
case "${last%%$'\n'*}" in
  row) ;;
  none) fall "no status change on project $owner/$project is on the issue's timeline" ;;
  *) fall "the status changes could not be read: $unread" ;;
esac
{
  IFS= read -r _
  IFS= read -r _
  IFS= read -r _
  IFS= read -r status
  IFS= read -r atype
  IFS= read -r login
  IFS= read -r at
  IFS= read -r automated
} <<EOF
$last
EOF
[ "$status" = "$A" ] || fall "the last status change on project $owner/$project is to $status, not $A"

refuse() {
  local who=${login:-an unknown actor}
  [ "$automated" != true ] || who="$who (board automation)"
  printf 'Stopped: #%s was set to %s on the board by %s at %s, not an admin of %s. Nothing was changed; the status stays %s. An admin of %s sets %s again.\n' \
    "$issue" "$A" "$who" "$at" "$or" "$A" "$or" "$A"
  exit 1
}

# --- decision 4: who is an admin ---
[ "$automated" = false ] || refuse
[ "$atype" = User ] || refuse
[ "${#login}" -le 39 ] || refuse
[[ "$login" =~ ^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$ ]] || refuse
if ! perm=$(gh_call api "repos/$owner/$repo/collaborators/$login/permission" --jq .permission 2>"$errf"); then
  msg=$(first_err)
  printf 'Stopped: the approval of #%s could not be read: the role of %s on %s: %s. Nothing was changed; the status stays %s.\n' \
    "$issue" "$login" "$or" "${msg:-gh printed no message}" "$A"
  exit 4
fi
perm=${perm%$'\r'}
[ "$perm" = admin ] || refuse
printf 'Approval of #%s: set to %s on the board by %s at %s, an admin of %s.\n' "$issue" "$A" "$login" "$at" "$or"
exit 0
