#!/usr/bin/env bash
# scripts/approval.sh - who last set the issue's board status to Approved, and is that login an admin of the
# repository? The board route of /next's approval check (nightmill, iteration 101, #490). The rules and the lines are
# in docs/specs/iteration-101-approval-status-event.md (decisions 2 to 7, rule 3); docs/decisions/0007 records them.
#
#   approval.sh --issue <n> [--by-rule | --marked | --landed [--pr <pr>]]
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
# never read for it (a fallback of baseconfig.sh to the working tree is off too). Off, it makes no gh call. On, it checks
# the twelve conditions of the spec's decision 3 in order (on, status, story, priority, areas, spec comment, body, once,
# merged, review, checks, story trigger); the first that fails is named and nothing is changed. When all hold, it sets
# Approved on the board itself, reads it back and comments on the issue naming each condition (decision 4, rule 2).
# Its gh calls, each through gh_call (decision 5): api user --jq .login; one api graphql issue query (projectItems:
# state, lastEditedAt, labels, each project item with its single-select values); api repos/<o>/<r>/issues/<n>/comments
# --paginate; one api graphql pull request query (pullRequest(: state, mergedAt, base, author, editor, body,
# autoMergeRequest, the rollup of its last commit); api -H 'Accept: application/vnd.github.raw+json'
# repos/<o>/<r>/contents/<path>?ref=<base>; project field-list; project item-edit; the issue query again; api
# repos/<o>/<r>/issues/<n>/comments -f body=<text>. The wait for an auto-merge (condition 9): at most 18 rounds of sleep
# <pause> (10 s; NIGHTMILL_APPROVAL_PAUSE, a whole number 0 to 60, overrides it) and pr view <pr> --json state, then the
# pull request query once more. Every answer is read with awk -F'\t'. Its lines, one on standard output, none on
# standard error:
#   0 passed     Approved by rule: #<n> was set to <A> on the board by approval.sh; the comment on #<n> names each condition.
#   5 not passed #<n> waits for the maintainer: <reason> (approval.byRule).
#   4 stop       Stopped: approval.sh could not apply the rule to #<n>: <what>: <gh's first line>. <state>
#   2 a usage error or a configuration that cannot be read (standard error only).
# With approval off (iteration 142, #522; docs/specs/iteration-142-spec-approval-setting.md, docs/decisions/0012), that is
# approval.required the boolean false in the base branch's configuration (absent, any other value and a fallback to the
# working tree are on), --by-rule does not read approval.byRule and checks the same conditions without priority and areas.
# When all hold it adds the label approval-off (issue edit <n> --add-label) before it sets Approved, and comments. When a
# later step fails and the status is not left at Approved, it removes the label again. Its lines:
#   0 passed     Passed with approval off: #<n> was set to <A> on the board by approval.sh; the label approval-off and the comment on #<n> say so.
#   5 not passed #<n> waits for the maintainer: <reason> (approval.required is false).
#   4 stop       as above; it ends with " The label approval-off is still on #<n>." when the label could not go or must stay.
# In the plain mode with the key on (decision 9), before the refused line (1) or the fallback line (3), it re-checks the
# conditions read-only (status and once left out; a comment "Approved by rule: " of its login after the spec comment
# instead) and, when they hold, prints exit 0:
#   0 by rule    Approval of #<n>: set to <A> by rule (approval.byRule, the comment of <t>), and every condition still holds.
# else the refused line ends with " The rule approval.byRule does not hold: <reason>." and the fallback line is as before.
#
# The plain mode with approval off, or with --marked (iteration 142, decision 7; /next passes it when the issue has the
# label approval-off), reads its login and the issue's comments once the last status change is to Approved. When that
# change is not later than the last comment "Passed with approval off: " of its login after the spec comment, the script
# made it, whoever its login is: with approval on it is refused, with approval off the conditions are checked again
# (status and once left out). A later change is judged as above; with approval off, one that is no admin's is compared
# once more, now also with a comment "Approved by rule: ", and the refused line then ends with
# " It did not pass with approval off: <reason>.". With approval off, before the fallback line, the updatedAt of the
# board's status value takes the place of the change. Its lines:
#   0 found      Approval of #<n>: set to <A> with approval off (approval.required, the comment of <t>), and every condition still holds.
#   1 refused    Stopped: #<n> passed with approval off (the comment of <t>), but <reason>. ...
#   1 refused    Stopped: #<n> passed with approval off (the comment of <t>), and approval is on now. ...
#   4 comments   Stopped: the approval of #<n> could not be read: <what>: <gh's first line>. ...
#
# --landed (iteration 155, #275; docs/specs/iteration-155-spec-review-landed.md, decision 2, docs/decisions/0014) checks
# whether the spec has landed: the spec pull request (--pr <pr>, or the one named by the last comment of its login that
# starts "Spec: <path> (PR #<pr>).") is merged into the base branch and its checks passed. It runs the two functions
# --by-rule shares for its conditions 9 (without the author and the editor) and 11, with the same wait for an auto-merge,
# whatever approval.byRule and approval.required say. It changes nothing on GitHub. Its lines, one on standard output,
# none on standard error:
#   0 landed     Landed: the spec pull request #<pr> of #<n> is merged into <base> and its checks passed.
#   5 not landed The spec of #<n> has not landed: <reason>.
#   4 stop       Stopped: approval.sh could not check whether the spec of #<n> landed: <what>: <gh's first line>.
#   2 a usage error or a configuration that cannot be read (standard error only).
set -uo pipefail
usage_text="usage: approval.sh --issue <n> [--by-rule | --marked]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

issue=""
by_rule=""
marked=""
landed=""
lpr=""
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
    --marked)
      [ -z "$marked" ] || usage
      marked=1 ;;
    --landed)
      [ -z "$landed" ] || usage
      landed=1 ;;
    --pr)
      [ $# -ge 2 ] || usage
      [[ "$2" =~ ^[1-9][0-9]{0,8}$ ]] || usage
      [ -z "$lpr" ] || usage
      lpr=$2
      shift ;;
    *) usage ;;
  esac
  shift
done
[ -n "$issue" ] || usage
[ -z "$by_rule" ] || [ -z "$marked" ] || usage
[ -z "$landed" ] || [ -z "$by_rule$marked" ] || usage
[ -z "$lpr" ] || [ -n "$landed" ] || usage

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

# --- iteration 142, decision 1: approval is off only as the boolean false on the base branch ---
off=""
[ -n "$base_cfg_tmp" ] && [ "$(json_kind approval.required)" = boolean ] && [ "$(json_get approval.required)" = false ] && off=1

# --- iteration 129, decision 1: approval.byRule is on only as the boolean true on the base branch; not read with approval off ---
rule_on=""
[ -z "$off" ] && [ -n "$base_cfg_tmp" ] && [ "$(json_kind approval.byRule.enabled)" = boolean ] &&
  [ "$(json_get approval.byRule.enabled)" = true ] && rule_on=1
if [ -n "$by_rule" ] && [ -z "$rule_on$off" ]; then
  printf '#%s waits for the maintainer: approval.byRule is off (approval.byRule).\n' "$issue"
  exit 5
fi

errf=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
tmpfiles+=("$errf")

# first_err: the first non-empty line gh wrote on standard error ("" when none)
first_err() {
  LC_ALL=C awk '{ sub(/\r$/, "") } NF { print; exit }' "$errf"
}

# ======================================================================================================================
# The rule of approval.byRule (iteration 129, decisions 3 to 9). Read only when the key is on,
# with approval off (iteration 142, decision 3), with --marked (its decision 7) or with --landed (iteration 155).
# ======================================================================================================================
if [ -n "$rule_on$off$marked$landed" ]; then
  SR=$(json_text board.statuses.specReview "Spec review")
  base=$(json_text git.baseBranch main)
  spec_dir=$(json_text iterations.specDir docs/specs)
  spec_dir=${spec_dir%/}
  lb_story=$(json_text labels.story story)
  lb_bug=$(json_text labels.bug bug)
  lb_epic=$(json_text labels.epic epic)
  p_prefix=$(json_text labels.priorityPrefix prio:)
  a_prefix=$(json_text labels.areaPrefix area:)
  f_prio=$(json_text board.priorityField Priority)
  f_area=$(json_text board.areaField Area)
  lowner=$(printf '%s' "$owner" | tr '[:upper:]' '[:lower:]')
  pause=${NIGHTMILL_APPROVAL_PAUSE:-10}
  { [[ "$pause" =~ ^(0|[1-9][0-9]?)$ ]] && [ "$pause" -le 60 ]; } || pause=10
  # names <path>: the strings of the array at <path>, one per line
  names() {
    local i k
    [ "$(json_kind "$1")" = array ] || return 0
    k=$(json_len "$1")
    for ((i = 0; i < k; i++)); do json_get "$1[$i]"; echo; done
  }
  # on_list <name> <list>: exit 0 when <name> is not empty and a line of <list>
  on_list() { [ -n "$1" ] && printf '%s\n' "$2" | N=$1 LC_ALL=C awk '$0 == ENVIRON["N"] { f = 1 } END { exit !f }'; }
  # known <list> <known>: the lines of <list> that are on <known> (a name not there matches nothing)
  known() { printf '%s\n' "$1" | K=$2 LC_ALL=C awk 'BEGIN { n = split(ENVIRON["K"], k, "\n"); for (i = 1; i <= n; i++) if (k[i] != "") ok[k[i]] = 1 } ($0 in ok) { print }'; }
  # joined <list>: the lines joined with ", ", or "empty"
  joined() { if [ -z "$1" ]; then printf empty; else printf '%s\n' "$1" | LC_ALL=C awk 'NR > 1 { printf ", " } { printf "%s", $0 }'; fi; }
  if json_has board.priorities; then known_p=$(names board.priorities); else known_p=$'Critical\nHigh\nMedium\nLow'; fi
  allow_p=$(known "$(names approval.byRule.priorities)" "$known_p")
  allow_a=$(known "$(names approval.byRule.areas)" "$(names areas)")
  allow_p_low=$(printf '%s' "$allow_p" | tr '[:upper:]' '[:lower:]')
  list_p=$(joined "$allow_p")
  list_a=$(joined "$allow_a")

  t_user=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  t_issue=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  t_cmt=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  t_pr=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  t_view=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  t_spec=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  t_fld=$(mktemp "${TMPDIR:-/tmp}/nightmill-approval.XXXXXX") || cannot "cannot make a temporary file"
  tmpfiles+=("$t_user" "$t_issue" "$t_cmt" "$t_pr" "$t_view" "$t_spec" "$t_fld")

  # The queries and their filters: every answer is plain tab-separated text, the first line "ok" (the comments: none).
  issue_q='query($o: String!, $r: String!, $n: Int!) { repository(owner: $o, name: $r) { issue(number: $n) { state lastEditedAt labels(first: 100) { nodes { name } } projectItems(first: 100) { nodes { id project { id number owner { ... on User { login } ... on Organization { login } } } fieldValues(first: 50) { nodes { ... on ProjectV2ItemFieldSingleSelectValue { name field { ... on ProjectV2SingleSelectField { name } } } } } } } } } }'
  issue_f='.data.repository.issue as $i | if ($i | type) == "object" then "ok", (["state", $i.state] | @tsv), (["edited", ($i.lastEditedAt // "")] | @tsv), ($i.labels.nodes[] | ["label", .name] | @tsv), ($i.projectItems.nodes[] | (.project.owner.login // "") as $po | ((.project.number // "") | tostring) as $pn | (["item", $po, $pn, .id, .project.id] | @tsv), (.fieldValues.nodes[] | select(.name != null and .field.name != null) | ["value", $po, $pn, .field.name, .name] | @tsv)) else "unreadable" end'
  cmt_f='.[] | [(.user.login // ""), .created_at, ((.body // "") | sub("\\s+$"; ""))] | @tsv'
  pr_q='query($o: String!, $r: String!, $p: Int!) { repository(owner: $o, name: $r) { pullRequest(number: $p) { state mergedAt baseRefName author { login } editor { login } body autoMergeRequest { enabledAt } commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } } } }'
  pr_f='.data.repository.pullRequest as $p | if ($p | type) == "object" then "ok", (["state", $p.state] | @tsv), (["merged", ($p.mergedAt // "")] | @tsv), (["base", $p.baseRefName] | @tsv), (["author", ($p.author.login // "")] | @tsv), (["editor", ($p.editor.login // "")] | @tsv), (["auto", ($p.autoMergeRequest.enabledAt // "")] | @tsv), (["rollup", ($p.commits.nodes[0].commit.statusCheckRollup.state // "none")] | @tsv), (($p.body // "") | gsub("\r"; "") | split("\n")[] | ["body", .] | @tsv) else "unreadable" end'
  fld_f="\"ok\", (.fields[] | select(.name == $(json_quote "$field")) | ([\"field\", .name, .id] | @tsv), (.options[]? | [\"option\", .name, .id] | @tsv))"
  # approval off (iteration 142, decision 7): the value row gets a sixth field, the time the value was last changed
  if [ -n "$off" ]; then
    issue_q=${issue_q/'SingleSelectValue { name field'/'SingleSelectValue { name updatedAt field'}
    issue_f=${issue_f/'.field.name, .name]'/'.field.name, .name, (.updatedAt // "")]'}
  fi
  unread="an answer approval.sh cannot read"

  # row <file> <key>: the second field of the first row <key>; rows: of every such row, one per line
  row() { K=$2 LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") } $1 == ENVIRON["K"] { print $2; exit }' "$1"; }
  rows() { K=$2 LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") } $1 == ENVIRON["K"] { print $2 }' "$1"; }
  # ivalue <field name>: the single-select value of the item of the configured project; iupdated: the time it was changed
  icolumn() {
    O=$lowner P=$project F=$1 C=$2 LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") }
      $1 == "value" && tolower($2) == ENVIRON["O"] && $3 == ENVIRON["P"] && $4 == ENVIRON["F"] { print $(ENVIRON["C"] + 0); exit }' "$t_issue"
  }
  ivalue() { icolumn "$1" 5; }
  iupdated() { icolumn "$1" 6; }
  # later <a> <b>: exit 0 when the time <a> is later than <b> (ISO 8601, compared as text)
  later() { A_=$1 B_=$2 LC_ALL=C awk 'BEGIN { exit !(ENVIRON["A_"] "" > ENVIRON["B_"] "") }'; }
  # gh_read <file> <what> <args...>: run gh into <file>; on a failure R_WHAT and R_MSG are set and it returns 4
  gh_read() {
    local out=$1 what=$2
    shift 2
    if ! gh_call "$@" > "$out" 2> "$errf"; then
      R_WHAT=$what; R_MSG=$(first_err); R_MSG=${R_MSG:-gh printed no message}
      return 4
    fi
    return 0
  }
  # need_ok <file> <what>: the answer's first line is "ok", else 4
  need_ok() {
    [ "$(LC_ALL=C awk '{ sub(/\r$/, "") } NR == 1 { print; exit }' "$1")" = ok ] && return 0
    R_WHAT=$2; R_MSG=$unread
    return 4
  }
  nope() { R_REASON=$1; return 5; }
  read_issue() {
    gh_read "$t_issue" "the issue #$issue" api graphql -f query="$issue_q" -f o="$owner" -f r="$repo" -F n="$issue" --jq "$issue_f" || return
    need_ok "$t_issue" "the issue #$issue" || return
    item=$(O=$lowner P=$project LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") }
      $1 == "item" && tolower($2) == ENVIRON["O"] && $3 == ENVIRON["P"] { print $4 "\t" $5; exit }' "$t_issue")
    return 0
  }
  read_pr() {
    gh_read "$t_pr" "PR #$spr" api graphql -f query="$pr_q" -f o="$owner" -f r="$repo" -F p="$spr" --jq "$pr_f" || return
    need_ok "$t_pr" "PR #$spr" || return
  }

  # read_me, read_comments: the login the script runs as, and the comments of the issue; each is read once per run
  have_me="" have_comments="" have_issue=""
  read_me() {
    [ -z "$have_me" ] || return 0
    gh_read "$t_user" "the login approval.sh runs as" api user --jq .login || return
    me=$(LC_ALL=C awk '{ sub(/\r$/, "") } NF { print; exit }' "$t_user")
    [ -n "$me" ] || { R_WHAT="the login approval.sh runs as"; R_MSG=$unread; return 4; }
    have_me=1
  }
  read_comments() {
    [ -z "$have_comments" ] || return 0
    gh_read "$t_cmt" "the comments of #$issue" api "repos/$owner/$repo/issues/$issue/comments" --paginate --jq "$cmt_f" || return
    have_comments=1
  }
  # spec_comment: the last comment of the login that starts "Spec: " and holds "Waiting for approval." (sct, sb)
  spec_comment() {
    local sc
    sc=$(ME=$me LC_ALL=C awk -F '\t' '{ sub(/\r$/, ""); sub(/[ \t]+$/, "") }
      $1 == ENVIRON["ME"] && index($3, "Spec: ") == 1 && index($3, "Waiting for approval.") { t = $2; b = $3 }
      END { if (t != "") print t "\t" b }' "$t_cmt")
    [ -n "$sc" ] || { nope "no spec comment of $me is on it"; return; }
    sct=${sc%%$'\t'*}
    sb=${sc#*$'\t'}
  }
  # comment_after <start> [<start>]: the time of the last comment of the login after the spec comment that starts so
  comment_after() {
    ME=$me T=$sct S1=$1 S2=${2:-$1} LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") }
      $1 == ENVIRON["ME"] && (index($3, ENVIRON["S1"]) == 1 || index($3, ENVIRON["S2"]) == 1) && ($2 "") > (ENVIRON["T"] "") { t = $2 }
      END { print t }' "$t_cmt"
  }
  by_rule_start="Approved by rule: "

  # pr_merged: condition 9 without the author and the editor (shared by --by-rule and --landed, iteration 155): PR #$spr
  # is MERGED into the base branch, after a wait of at most 18 pauses for an auto-merge that is on and green.
  # 0 it is; 5 it is not (R_REASON); 4 a read failed (R_WHAT, R_MSG).
  pr_merged() {
    local ps k pbase
    read_pr || return
    ps=$(row "$t_pr" state)
    if [ "$ps" = OPEN ] && [ -n "$(row "$t_pr" auto)" ] && [ "$(row "$t_pr" rollup)" = SUCCESS ]; then
      k=0
      while [ "$k" -lt 18 ]; do
        sleep "$pause"
        k=$((k + 1))
        gh_read "$t_view" "the state of PR #$spr" pr view "$spr" --repo "$or" --json state --jq .state || return
        ps=$(LC_ALL=C awk '{ sub(/\r$/, "") } NF { print; exit }' "$t_view")
        [ "$ps" = OPEN ] || break
      done
      if [ "$ps" = OPEN ]; then nope "PR #$spr is still OPEN after $((18 * pause)) s of waiting for its auto-merge"; return; fi
      if [ "$ps" = MERGED ]; then
        read_pr || return
        ps=$(row "$t_pr" state)
      fi
    fi
    [ "$ps" = MERGED ] || { nope "PR #$spr is ${ps:-unknown}, not merged"; return; }
    pbase=$(row "$t_pr" base)
    [ "$pbase" = "$base" ] || { nope "PR #$spr was merged into $pbase, not $base"; return; }
    return 0
  }
  # pr_checks: condition 11 (shared by --by-rule and --landed): the rollup of the last commit of PR #$spr is SUCCESS
  pr_checks() {
    local a
    a=$(row "$t_pr" rollup)
    [ "$a" = SUCCESS ] || { nope "the checks of PR #$spr are ${a:-none}, not SUCCESS"; return; }
    return 0
  }
  off_start="Passed with approval off: "

  # rule_lists: the conditions 4 and 5 (priority, areas) on the labels rule_eval read
  rule_lists() {
    local l rest a
    # 4. priority: the board field and every priority label
    prio=$(ivalue "$f_prio")
    [ -n "$prio" ] || { nope "it has no priority on the board"; return; }
    on_list "$prio" "$allow_p" || { nope "its priority $prio is not on the list ($list_p)"; return; }
    while IFS= read -r l; do
      case "$l" in "$p_prefix"*) ;; *) continue ;; esac
      on_list "${l#"$p_prefix"}" "$allow_p_low" || { nope "its label $l is not a priority on the list ($list_p)"; return; }
    done <<EOF
$labels
EOF
    # 5. areas: every area label, and the board field when it is set
    areas=""
    while IFS= read -r l; do
      case "$l" in "$a_prefix"*) ;; *) continue ;; esac
      rest=${l#"$a_prefix"}
      on_list "$rest" "$allow_a" || { nope "its area $rest is not on the list ($list_a)"; return; }
      areas="$areas${areas:+, }$rest"
    done <<EOF
$labels
EOF
    [ -n "$areas" ] || { nope "it has no area label"; return; }
    a=$(ivalue "$f_area")
    [ -z "$a" ] || on_list "$a" "$allow_a" || { nope "its area $a is not on the list ($list_a)"; return; }
    return 0
  }

  # rule_eval <set|check>: the conditions of decision 3 (set) or of the re-check of decision 9 (check).
  # 0 all hold; 5 one does not (R_REASON); 4 a read failed (R_WHAT, R_MSG).
  rule_eval() {
    local mode=$1 st a rv
    read_me || return
    [ -n "$have_issue" ] || read_issue || return
    # 2. status (set only)
    if [ "$mode" = set ]; then
      st=$(ivalue "$field")
      [ "$st" = "$SR" ] || { nope "its status is ${st:-not set}, not $SR"; return; }
    fi
    # 3. story
    labels=$(rows "$t_issue" label)
    { [ "$(row "$t_issue" state)" = OPEN ] && on_list "$lb_story" "$labels" && ! on_list "$lb_bug" "$labels" &&
      ! on_list "$lb_epic" "$labels"; } || { nope "it is not an open story"; return; }
    # 4 and 5. priority and areas: the lists of approval.byRule, not asked for with approval off
    [ -n "$off" ] || rule_lists || return
    # 6. the spec comment
    read_comments || return
    spec_comment || return
    local re='^Spec: ([A-Za-z0-9._/-]+\.md) \(PR #([1-9][0-9]{0,8})\)\. Waiting for approval\.$' okc=""
    if [[ "$sb" =~ $re ]]; then
      spath=${BASH_REMATCH[1]}
      spr=${BASH_REMATCH[2]}
      okc=1
      case "$spath" in "$spec_dir"/*) ;; *) okc="" ;; esac
      case "/$spath/" in */../*) okc="" ;; esac
    fi
    [ -n "$okc" ] || { nope "the spec comment of $sct is not exactly \"Spec: <path> (PR #<pr>). Waiting for approval.\""; return; }
    # 7. body
    edited=$(row "$t_issue" edited)
    [ -z "$edited" ] || ! later "$edited" "$sct" || { nope "its body was edited at $edited, after the spec comment of $sct"; return; }
    # 8. once (set; with approval off a pass of either kind counts), or the comment of the rule (check); the check with
    # approval off has compared its comment before (find_pass)
    if [ "$mode" = set ]; then
      if [ -n "$off" ]; then rule_at=$(comment_after "$off_start" "$by_rule_start"); else rule_at=$(comment_after "$by_rule_start"); fi
      [ -z "$rule_at" ] || { nope "it already passed ${by_words}at $rule_at"; return; }
    elif [ -z "$off" ]; then
      rule_at=$(comment_after "$by_rule_start")
      [ -n "$rule_at" ] || { nope "no comment of $me that starts \"$by_rule_start\" is later than the spec comment of $sct"; return; }
    fi
    # 9. merged, with the wait for an auto-merge that is on and green (pr_merged), then the author and the editor
    pr_merged || return
    a=$(row "$t_pr" author)
    [ "$a" = "$me" ] || { nope "PR #$spr was opened by ${a:-an unknown login}, not $me"; return; }
    a=$(row "$t_pr" editor)
    [ -z "$a" ] || [ "$a" = "$me" ] || { nope "the body of PR #$spr was last edited by $a"; return; }
    merged_at=$(row "$t_pr" merged)
    # 10. review: one "## Review", in it one reviewer line of the specReviewer role and one findings line
    rv=$(LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") }
      $1 == "body" {
        l = substr($0, 6); sub(/[ \t]+$/, "", l)
        if (l == "## Review") { nh++; inr = 1; next }
        if (substr(l, 1, 3) == "## ") { inr = 0; next }
        if (!inr) next
        if (l ~ /^- Reviewer: specReviewer role on ./) { nr++; m = substr(l, 34) }
        if (l ~ /^- Findings still open: [0-9]+ blocking, [0-9]+ advisory$/) {
          nf++; x = l; sub(/^- Findings still open: /, "", x)
          b = x; sub(/ .*/, "", b); a = x; sub(/^[0-9]+ blocking, /, "", a); sub(/ advisory$/, "", a)
        }
      }
      END { if (nh == 1 && nr == 1 && nf == 1) print b "\t" a "\t" m }' "$t_pr")
    [ -n "$rv" ] || { nope "PR #$spr has no Review section of the specReviewer role"; return; }
    rb=${rv%%$'\t'*}
    rv=${rv#*$'\t'}
    radv=${rv%%$'\t'*}
    rmodel=${rv#*$'\t'}
    [ "$rb" = 0 ] || { nope "the last review of PR #$spr left $rb blocking findings open"; return; }
    # 11. checks
    pr_checks || return
    # 12. the story trigger line of the spec on the base branch
    if ! gh_call api -H 'Accept: application/vnd.github.raw+json' "repos/$owner/$repo/contents/$spath?ref=$base" > "$t_spec" 2> "$errf"; then
      if grep -q '404' "$errf"; then nope "the spec $spath is not on $base"; return; fi
      R_WHAT="the spec $spath on $base"; R_MSG=$(first_err); R_MSG=${R_MSG:-gh printed no message}
      return 4
    fi
    a=$(N=$issue LC_ALL=C awk '{ sub(/\r$/, "") }
      $0 == "Status: draft, awaiting approval (#" ENVIRON["N"] ")" { d = 1 }
      h && !got && NF { first = $0; got = 1 }
      !h && $0 == "## Story trigger and manual check" { h = 1 }
      END { print (d ? "draft" : "other") " " ((h && first == "Story trigger: none.") ? "none" : "other") }' "$t_spec")
    case "$a" in draft*) ;; *) nope "the spec $spath is not the draft of #$issue"; return ;; esac
    [ "$a" = "draft none" ] || { nope "the spec $spath does not say \"Story trigger: none.\""; return; }
    return 0
  }
fi

# ---------------------------------------------------- --landed -----------------------------------------------------
if [ -n "$landed" ]; then
  # landed_pr: the pull request named by the last comment of the login that starts "Spec: <path> (PR #<pr>)." (spr)
  landed_pr() {
    local n
    read_me || return
    read_comments || return
    n=$(ME=$me LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") }
      $1 == ENVIRON["ME"] && $3 ~ /^Spec: [A-Za-z0-9._\/-]+\.md \(PR #[1-9][0-9]*\)\./ {
        b = $3; sub(/^Spec: [A-Za-z0-9._\/-]+\.md \(PR #/, "", b); sub(/\).*/, "", b); n = b
      }
      END { print n }' "$t_cmt")
    [[ "$n" =~ ^[1-9][0-9]{0,8}$ ]] || { nope "no comment of $me names its spec pull request"; return; }
    spr=$n
  }
  rc=0
  if [ -n "$lpr" ]; then spr=$lpr; else landed_pr || rc=$?; fi
  [ "$rc" != 0 ] || pr_merged || rc=$?
  [ "$rc" != 0 ] || pr_checks || rc=$?
  case $rc in
    0) printf 'Landed: the spec pull request #%s of #%s is merged into %s and its checks passed.\n' "$spr" "$issue" "$base"
       exit 0 ;;
    5) printf 'The spec of #%s has not landed: %s.\n' "$issue" "$R_REASON"
       exit 5 ;;
    *) printf 'Stopped: approval.sh could not check whether the spec of #%s landed: %s: %s.\n' "$issue" "$R_WHAT" "$R_MSG"
       exit 4 ;;
  esac
fi

# ---------------------------------------------------- --by-rule ----------------------------------------------------
if [ -n "$by_rule" ]; then
  nothing="Nothing was changed; the status stays $SR."
  by_words="by rule "
  why_key="approval.byRule"
  [ -z "$off" ] || { by_words=""; why_key="approval.required is false"; }
  still=""   # what every stop line ends with: that the label approval-off is still on the issue
  stop() { printf 'Stopped: approval.sh could not apply the rule to #%s: %s: %s. %s%s\n' "$issue" "$1" "$2" "$3" "$still"; exit 4; }
  # keep_label: the label stays on the issue; unlabel: remove it, for a story the status of which is not left at Approved
  keep_label() { [ -z "$off" ] || still=" The label approval-off is still on #$issue."; }
  unlabel() {
    [ -n "$off" ] || return 0
    gh_call issue edit "$issue" --repo "$or" --remove-label approval-off > /dev/null 2> "$errf" || keep_label
  }
  rule_eval set
  rc=$?
  case $rc in
    0) ;;
    5) printf '#%s waits for the maintainer: %s (%s).\n' "$issue" "$R_REASON" "$why_key"; exit 5 ;;
    *) stop "$R_WHAT" "$R_MSG" "$nothing" ;;
  esac
  # decision 4: the ids, (approval off: the label), the edit, the read-back, the comment
  item_id=${item%%$'\t'*}
  proj_id=${item#*$'\t'}
  [ -n "$item" ] && [ -n "$item_id" ] && [ -n "$proj_id" ] || stop "the item of #$issue on project $owner/$project" "not found" "$nothing"
  gh_read "$t_fld" "the status field $field" project field-list "$project" --owner "$owner" --limit 100 --format json --jq "$fld_f" ||
    stop "$R_WHAT" "$R_MSG" "$nothing"
  need_ok "$t_fld" "the status field $field" || stop "$R_WHAT" "$R_MSG" "$nothing"
  fid=$(F=$field LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") } $1 == "field" && $2 == ENVIRON["F"] { print $3; exit }' "$t_fld")
  opt() { F=$1 LC_ALL=C awk -F '\t' '{ sub(/\r$/, "") } $1 == "option" && $2 == ENVIRON["F"] { print $3; exit }' "$t_fld"; }
  oa=$(opt "$A")
  osr=$(opt "$SR")
  [ -n "$fid" ] && [ -n "$oa" ] && [ -n "$osr" ] || stop "the status field $field" "it has no options $A and $SR" "$nothing"
  # set_to <option id>: the item-edit
  set_to() { gh_call project item-edit --id "$item_id" --project-id "$proj_id" --field-id "$fid" --single-select-option-id "$1" > /dev/null 2> "$errf"; }
  # back <what> <msg>: set the status back to Spec review and stop
  back() {
    if set_to "$osr"; then unlabel; stop "$1" "$2" "The status was set back to $SR."; fi
    keep_label
    stop "$1" "$2" "The status is $A without the comment; set it back to $SR on the board."
  }
  if [ -n "$off" ] && ! gh_call issue edit "$issue" --repo "$or" --add-label approval-off > /dev/null 2> "$errf"; then
    m=$(first_err)
    stop "the label approval-off" "${m:-gh printed no message}" "$nothing"
  fi
  set_to "$oa" || { m=$(first_err); unlabel; stop "setting $A" "${m:-gh printed no message}" "$nothing"; }
  read_issue || back "$R_WHAT" "$R_MSG"
  st=$(ivalue "$field")
  [ "$st" = "$A" ] || { unlabel; stop "the status read back" "it is ${st:-not set}, not $A" "$nothing"; }
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [ -n "$off" ]; then
    body="Passed with approval off: approval.sh set $A on #$issue at $now; no person approved this spec. approval.required is false in the configuration on $base."
  else
    body="Approved by rule: approval.sh set $A on #$issue at $now; no person approved this spec. The rule is approval.byRule of the configuration on $base.
- priority: $prio (the list: $list_p)
- areas: $areas (the list: $list_a)"
  fi
  body="$body
- spec comment: $sct; the body of #$issue was not edited after it
- review: specReviewer role on $rmodel, 0 blocking, $radv advisory (the Review section of PR #$spr)
- spec pull request: #$spr by $me, merged into $base at $merged_at, checks SUCCESS
- story trigger: none (the spec $spath says \"Story trigger: none.\")"
  [ -z "$off" ] || body="$body
- to approve it by hand after moving it back, remove the label approval-off first"
  if ! gh_call api "repos/$owner/$repo/issues/$issue/comments" -f "body=$body" > /dev/null 2> "$errf"; then
    m=$(first_err)
    back "the comment on #$issue" "${m:-gh printed no message}"
  fi
  if [ -n "$off" ]; then
    printf 'Passed with approval off: #%s was set to %s on the board by approval.sh; the label approval-off and the comment on #%s say so.\n' "$issue" "$A" "$issue"
    exit 0
  fi
  printf 'Approved by rule: #%s was set to %s on the board by approval.sh; the comment on #%s names each condition.\n' "$issue" "$A" "$issue"
  exit 0
fi

# recheck: with the key on, the read-only re-check of decision 9 before a refused or a fallback line; exit 0 with the
# found-by-rule line when every condition holds, else rule_why holds the reason
rule_why=""
recheck() {
  [ -n "$rule_on" ] || return 0
  local rc
  rule_eval check
  rc=$?
  case $rc in
    0) printf 'Approval of #%s: set to %s by rule (approval.byRule, the comment of %s), and every condition still holds.\n' "$issue" "$A" "$rule_at"
       exit 0 ;;
    5) rule_why=$R_REASON ;;
    *) rule_why="$R_WHAT could not be read: $R_MSG" ;;
  esac
}

# --- iteration 142, decision 7: did the script set Approved with approval off? ---
# find_pass [both]: the last comment "Passed with approval off: " (both: or "Approved by rule: ") of the script's login
# after its spec comment, its time in pass_at. 5: there is none (R_REASON); 4: a read failed (R_WHAT, R_MSG).
pass_at=""
find_pass() {
  read_me || return
  read_comments || return
  spec_comment || return
  if [ -n "${1:-}" ]; then pass_at=$(comment_after "$off_start" "$by_rule_start"); else pass_at=$(comment_after "$off_start"); fi
  [ -n "$pass_at" ] || nope "no comment of $me that starts \"$off_start\" or \"$by_rule_start\" is later than the spec comment of $sct"
}
# covered <time>: exit 0 when a change at <time> is not later than that comment; what is not a time is never covered
covered() { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] && ! later "$1" "$pass_at"; }
# still_holds: check the conditions again; exit 0 with the found line when all hold, else return with why_not set
still_holds() {
  rule_eval check
  case $? in
    0) printf 'Approval of #%s: set to %s with approval off (approval.required, the comment of %s), and every condition still holds.\n' "$issue" "$A" "$pass_at"
       exit 0 ;;
    5) why_not=$R_REASON ;;
    *) why_not="$R_WHAT could not be read: $R_MSG" ;;
  esac
}
# passed_off: the script made the last change; found or refused, it always ends the run
passed_off() {
  local end="and approval is on now"
  if [ -n "$off" ]; then still_holds; end="but $why_not"; fi
  printf 'Stopped: #%s passed with approval off (the comment of %s), %s. Nothing was changed; the status stays %s. An admin of %s sets %s again.\n' \
    "$issue" "$pass_at" "$end" "$A" "$or" "$A"
  exit 1
}
pass_unread() {
  printf 'Stopped: the approval of #%s could not be read: %s: %s. Nothing was changed; the status stays %s.\n' "$issue" "$R_WHAT" "$R_MSG" "$A"
  exit 4
}
# board_pass: before a fallback line, with approval off: the time of the board's own status value instead of the change
board_pass() {
  [ -n "$off" ] || return 0
  find_pass both || return 0
  read_issue || return 0
  have_issue=1
  [ "$(ivalue "$field")" = "$A" ] && covered "$(iupdated "$field")" || return 0
  still_holds
}

fall() {
  recheck
  board_pass
  printf "The board's status change of #%s to %s cannot be used (%s); checking the label and the review instead.\n" "$issue" "$A" "$1"
  exit 3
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

if [ -n "$off$marked" ]; then
  find_pass
  case $? in
    0) if covered "$at"; then passed_off; fi ;;
    5) ;;
    *) pass_unread ;;
  esac
fi

refuse() {
  local who=${login:-an unknown actor}
  [ "$automated" != true ] || who="$who (board automation)"
  recheck
  local tail=""
  [ -z "$rule_why" ] || tail=" The rule approval.byRule does not hold: $rule_why."
  if [ -n "$off" ]; then
    find_pass both
    case $? in
      0) if covered "$at"; then passed_off; fi
         tail=" It did not pass with approval off: the change is later than the comment of $pass_at." ;;
      5) tail=" It did not pass with approval off: $R_REASON." ;;
      *) pass_unread ;;
    esac
  fi
  printf 'Stopped: #%s was set to %s on the board by %s at %s, not an admin of %s. Nothing was changed; the status stays %s. An admin of %s sets %s again.%s\n' \
    "$issue" "$A" "$who" "$at" "$or" "$A" "$or" "$A" "$tail"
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
