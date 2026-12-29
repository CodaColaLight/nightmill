#!/usr/bin/env bash
# scripts/resume.sh - where a run of /next, /spec or /fix resumes (nightmill, iteration 116, #543). The rules and the texts
# are in docs/specs/iteration-116-resume-command.md (decisions 1 to 8 and 12); a run on a grant of one more run and /fix are
# in docs/specs/iteration-148-one-more-run-grant.md (#528, decisions 7 to 9).
#
#   resume.sh --skill next --issue <n> --status <status> --spec <file> --criteria <c>
#   resume.sh --skill spec --issue <n> --status <status>
#   resume.sh --skill fix --issue <n> --status <status>
#   resume.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# Run it from inside any checkout of the project, right after the session has fetched origin in the main checkout (it
# reads the last fetched state). It reads the base branch's .claude/nightmill.json (scripts/lib/baseconfig.sh; git.baseBranch,
# git.featurePrefix, git.specPrefix, git.fixPrefix, worktrees.root, iterations.specDir, iterations.specPattern, iterations.milestonePattern,
# board.statuses.*, github.ghTimeoutSeconds, and whether a worktrees object exists), the story's pull requests (one gh pr
# list), for /spec and for a split story of /next the issue (one gh issue view), its branches (git for-each-ref), the
# slots (slot.sh --status --porcelain, with slots only) and their worktrees (git worktree list --porcelain), the slot's
# tree (git status --porcelain), the commits, the stash and the spec file, in the order of the resume tables, and stops
# reading as soon as a row decides. For a slot that shows as running, for uncommitted files and for a stash entry of /next it
# also reads the slots' record (lib/grant.sh): with a grant, a slot that has reported nothing since its stop is not at
# work, and its files are row N7 with exit 0. For /fix it reads the run's results file and tester-files.sh --list.
# It changes nothing: no fetch, no branch, no take, no report, nothing taken from the stash, no status, no comment; the only file it
# writes is its temporary folder under ${TMPDIR:-/tmp}, removed on exit. Every gh call goes through scripts/lib/gh.sh
# (gh_call) and is parsed with lib/json.awk.
# Output: line 1 is the resume line (exit 0), a refusal (5), a state the table does not know (6) or a stop (2); then one
# "row<TAB><id>" line per row that decided, then (exit 0 only) the facts of the next step (iteration, branch, slot, pr,
# and part, criterion and stash for /next or spec for /spec), then one "evidence<TAB><name><TAB><value>" line per piece
# read, in the order read. Every line goes to standard output, but the usage error (standard error, exit 2). Every
# value from gh is printed without control characters (C0, DEL, C1).
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; awk without GNU extensions.
set -uo pipefail
usage_text="usage: resume.sh --skill next --issue <n> --status <status> --spec <file> --criteria <c> | --skill spec|fix --issue <n> --status <status>"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

skill=""; issue=""; status=""; spec=""; crit=""
has_skill=""; has_issue=""; has_status=""; has_spec=""; has_crit=""
while [ $# -gt 0 ]; do
  case "$1" in
    --skill|--issue|--status|--spec|--criteria)
      [ $# -ge 2 ] || usage
      case "$2" in --*) usage ;; esac
      v=$2
      case "$1" in
        --skill) [ -z "$has_skill" ] || usage; has_skill=1; case "$v" in next|spec|fix) skill=$v ;; *) usage ;; esac ;;
        --issue) [ -z "$has_issue" ] || usage; has_issue=1; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; issue=$v ;;
        --status) [ -z "$has_status" ] || usage; has_status=1; status=$v ;;
        --spec) [ -z "$has_spec" ] || usage; has_spec=1; [ -n "$v" ] || usage; spec=$v ;;
        --criteria) [ -z "$has_crit" ] || usage; has_crit=1; [[ "$v" =~ ^[1-9][0-9]{0,3}$ ]] || usage; crit=$v ;;
      esac
      shift ;;
    *) usage ;;
  esac
  shift
done
[ -n "$has_skill" ] && [ -n "$has_issue" ] && [ -n "$has_status" ] || usage
if [ "$skill" = next ]; then
  [ -n "$has_spec" ] && [ -n "$has_crit" ] || usage
else
  [ -z "$has_spec$has_crit" ] || usage
fi
# the status: 1 to 60 bytes, no control character (C0, DEL or a C1 sequence 0xC2 0x80 to 0xC2 0x9F)
n_bytes=$(printf '%s' "$status" | LC_ALL=C wc -c | tr -d ' ')
{ [ "$n_bytes" -ge 1 ] && [ "$n_bytes" -le 60 ]; } || usage
case "$status" in *$'\n'*) usage ;; esac
printf '%s' "$status" | LC_ALL=C awk '
  BEGIN { c0 = "\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177"
          c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237" }
  { s = s (NR > 1 ? "\n" : "") $0 }
  END {
    if (NR > 1) exit 1
    n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (index(c0, c) > 0) exit 1
      if (c == "\302" && i < n && index(c1, substr(s, i + 1, 1)) > 0) exit 1
    }
  }' || usage

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"
# shellcheck source=scripts/lib/grant.sh
. "$here/lib/grant.sh"

TAB=$'\t'
n=$issue

# --- the output (decision 7) ---
ROWS=""; FACTS=""; EVID=""
row() { ROWS="$ROWS $1"; }
fact() { FACTS="$FACTS$1"$'\n'; }
ev() { EVID="${EVID}evidence$TAB$1$TAB$2"$'\n'; }
finish() { # finish <exit> <line 1>
  local r
  printf '%s\n' "$2"
  for r in $ROWS; do printf 'row\t%s\n' "$r"; done
  [ "$1" != 0 ] || printf '%s' "$FACTS"
  printf '%s' "$EVID"
  exit "$1"
}
refuse() { ROWS=""; row "$1"; finish 5 "$2"; }  # a refusal names its row or its check only
unknown() { ROWS=""; row "U$1"; finish 6 "Stopped: #$n is in a state the resume table of /$skill does not know: $2. Nothing was changed; the maintainer decides."; }
readfail() { finish 2 "Stopped: where #$n resumes could not be read: $1. Nothing was changed."; }
cfgstop() { finish 2 "Stopped: resume.sh could not read the configuration: $1. Nothing was changed."; }
# first_line <file>: its first non-empty line, without carriage returns
first_line() { tr -d '\r' < "$1" 2>/dev/null | awk 'NF { print; exit }'; }
# joined <sep> <last sep>: the lines of standard input joined
joined() { awk -v s="$1" -v l="$2" 'NF { a[++k] = $0 } END { for (i = 1; i <= k; i++) printf "%s%s", (i == 1 ? "" : (i == k ? l : s)), a[i] }'; }

ev status "$status"

# --- the temporary folder: the base configuration, the gh answers, every temporary file of a script it runs ---
work=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-resume.XXXXXX") || cfgstop "cannot make a temporary folder"
trap 'rm -rf "$work"' EXIT
TMPDIR=$work
export TMPDIR

# --- the configuration ---
gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || cfgstop "run resume.sh from inside a git checkout of the project"
main=$(dirname "$gitdir")
base_config "$main" || cfgstop "$base_cfg_stop"
[ -f "$base_cfg_file" ] || cfgstop "no $base_cfg_file (run /nightmill:init)"
if ! err=$(json_load "$base_cfg_file" 2>&1); then cfgstop "$err"; fi
json_load "$base_cfg_file"
base=$(json_text git.baseBranch main)
fp=$(json_text git.featurePrefix feat/)
sp=$(json_text git.specPrefix spec/)
fixp=$(json_text git.fixPrefix fix/)
specdir=$(json_text iterations.specDir docs/specs); specdir=${specdir%/}
specpat=$(json_text iterations.specPattern 'iteration-<N>-<slug>.md')
milepat=$(json_text iterations.milestonePattern 'iteration-<N>')
st_ready=$(json_text board.statuses.ready Ready)
st_spec=$(json_text board.statuses.spec Spec)
st_specreview=$(json_text board.statuses.specReview "Spec review")
st_approved=$(json_text board.statuses.approved Approved)
st_inprogress=$(json_text board.statuses.inProgress "In progress")
st_review=$(json_text board.statuses.review Review)
st_done=$(json_text board.statuses.done Done)
has_slots=0; [ "$(json_kind worktrees)" != object ] || has_slots=1
root_rel=$(json_text worktrees.root "../$(basename "$main")-wt")
root_name=$(basename "$root_rel")
record="$main/$root_rel/.slots/ledger.tsv"
gh_timeout_set "$(json_get github.ghTimeoutSeconds)" 2>/dev/null
top=$(git rev-parse --show-toplevel 2>/dev/null) || top=""

# --- the status (decision 1) ---
if [ "$skill" = next ]; then
  case "$status" in
    "$st_inprogress"|"$st_review"|"$st_done") ;;
    *) finish 2 "Stopped: resume.sh --skill next resumes a story at $st_inprogress, $st_review or $st_done, not at $status. Nothing was changed." ;;
  esac
elif [ "$skill" = fix ]; then
  case "$status" in
    "$st_inprogress"|"$st_review") ;;
    *) finish 2 "Stopped: resume.sh --skill fix continues a bug at $st_inprogress or $st_review, not at $status. Nothing was changed." ;;
  esac
else
  case "$status" in
    "$st_spec"|"$st_specreview") ;;
    *) finish 2 "Stopped: resume.sh --skill spec resumes a story at $st_spec or $st_specreview, not at $status. Nothing was changed." ;;
  esac
fi

# pat_regex <pattern> <regex of N> <regex of slug>: an ERE of the whole name; every byte other than <N> and <slug> is
# matched as text (decision 12). Sets PAT_RE and PAT_NG (the group of the first <N>, 0 when there is none).
pat_regex() {
  local p=$1 out="" c g=0
  PAT_NG=0
  while [ -n "$p" ]; do
    case "$p" in
      "<N>"*) g=$((g + 1)); [ "$PAT_NG" != 0 ] || PAT_NG=$g; out="$out($2)"; p=${p#"<N>"} ;;
      "<slug>"*) g=$((g + 1)); out="$out($3)"; p=${p#"<slug>"} ;;
      *)
        c=${p:0:1}; p=${p:1}
        case "$c" in
          '.'|'['|']'|'('|')'|'*'|'+'|'?'|'{'|'}'|'|'|'^'|'$'|"\\") out="$out\\$c" ;;
          *) out="$out$c" ;;
        esac ;;
    esac
  done
  PAT_RE="^$out\$"
}

# clean(s, esc), an awk function: s without control characters: with esc (a value of a flat record) the escapes \n,
# \t and \r removed and \\ made one \; every byte 0x01 to 0x1F and 0x7F removed, and every C1 sequence 0xC2 0x80 to
# 0xC2 0x9F. firstline(s): the first line of a flat string value, its escapes decoded.
CLEAN_AWK='
  BEGIN { c0 = "\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177"
          c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237" }
  function clean(s, esc,   out, n, i, c, d) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (esc && c == "\\" && i < n) {
        d = substr(s, i + 1, 1)
        if (d == "n" || d == "t" || d == "r") { i++; continue }
        if (d == "\\") { out = out "\\"; i++; continue }
      }
      if (index(c0, c) > 0) continue
      if (c == "\302" && i < n && index(c1, substr(s, i + 1, 1)) > 0) { i++; continue }
      out = out c
    }
    return out
  }
  function firstline(s,   out, n, i, c, d) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c == "\\" && i < n) {
        d = substr(s, i + 1, 1); i++
        if (d == "n") break
        if (d == "r") continue
        if (d == "t") { out = out " "; continue }
        out = out d; continue
      }
      out = out c
    }
    return clean(out, 0)
  }'

# gh_read <label> <flat file> <gh args>...: one gh call, its answer parsed by json.awk into the flat file; a failure, a
# timeout or an answer that is not JSON stops the run (exit 2)
gh_read() {
  local label=$1 flat=$2 rc=0 w
  shift 2
  gh_call "$@" > "$work/ans.raw" 2> "$work/ans.err" || rc=$?
  if [ "$rc" != 0 ]; then
    w=$(first_line "$work/ans.err")
    case "$rc:$w" in "124:no answer from gh "*) readfail "$w" ;; esac
    readfail "$label failed: ${w:-exit $rc}"
  fi
  tr -d '\r' < "$work/ans.raw" > "$work/ans.json"
  JSON_MODE=flat JSON_FILE="$work/ans.json" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$flat" 2>/dev/null ||
    readfail "the answer of $label is not valid JSON"
}
# git_read <variable> <args>...: git <args>, its output without carriage returns in the variable; a failure stops
git_read() {
  local _v=$1 _o _rc=0 _w
  shift
  _o=$(git "$@" 2> "$work/git.err") || _rc=$?
  if [ "$_rc" != 0 ]; then
    _w=$(first_line "$work/git.err")
    readfail "git $(git_name "$@") failed: ${_w:-exit $_rc}"
  fi
  _o=$(printf '%s' "$_o" | tr -d '\r')
  eval "$_v=\$_o"
}
git_name() { # the subcommand of a git call, -C <dir> and --no-optional-locks left out
  while [ $# -gt 0 ]; do
    case "$1" in -C) shift 2 ;; --no-optional-locks) shift ;; *) break ;; esac
  done
  case "${1:-}" in stash|worktree) printf '%s %s' "$1" "${2:-}" ;; *) printf '%s' "${1:-}" ;; esac
}

# prs_of <flat file>: one line per pull request, the fields separated by \037: number, state, closes #n (1/0), auto-merge (on/off), withheld (1/0),
# the body's first line is "Spec for #<n>." (1/0), head, title; head and title without control characters
prs_of() {
  LC_ALL=C awk -F '\t' -v n="$n" "$CLEAN_AWK"'
    match($1, /^\[[0-9]+\]/) {
      i = substr($1, 2, RLENGTH - 2) + 0; rest = substr($1, RLENGTH + 1); if (i + 1 > m) m = i + 1
      if (rest == ".number" && $2 == "number") num[i] = $3
      else if (rest == ".state" && $2 == "string") st[i] = clean($3, 1)
      else if (rest == ".title" && $2 == "string") ti[i] = clean($3, 1)
      else if (rest == ".headRefName" && $2 == "string") hd[i] = clean($3, 1)
      else if (rest == ".body" && $2 == "string") { if (index($3, "Auto-merge is not enabled") > 0) wh[i] = 1; if (firstline($3) == "Spec for #" n ".") sf[i] = 1 }
      else if (rest == ".autoMergeRequest" && $2 == "object") am[i] = 1
      else if (rest ~ /^\.closingIssuesReferences\[[0-9]+\]\.number$/ && $2 == "number" && $3 == n) cl[i] = 1
    }
    END {
      for (i = 0; i < m; i++) {
        if (num[i] == "") continue
        print num[i] "\037" st[i] "\037" (cl[i] ? 1 : 0) "\037" (am[i] ? "on" : "off") "\037" (wh[i] ? 1 : 0) "\037" (sf[i] ? 1 : 0) "\037" hd[i] "\037" ti[i]
      }
    }' "$1"
}

# the variables git_read sets (declared here for the reader and for shellcheck)
refs=""; out=""; subj=""; stl=""; tree=""; sub=""

# --- the branches (decision 3 step 4) ---
# branches_of <pattern after refs/heads/>: sets BR_N (the number), BR_NAMES (", " joined), BR (the one), BR_WHERE
# (local or origin), BR_EV (the evidence value)
branches_of() {
  local refs names b ev_v="" w
  git_read refs -C "$main" for-each-ref --format='%(refname)' "refs/heads/$1" "refs/remotes/origin/$1"
  names=$(printf '%s\n' "$refs" | awk '
    index($0, "refs/heads/") == 1 { print substr($0, 12); next }
    index($0, "refs/remotes/origin/") == 1 { print substr($0, 21) }' | LC_ALL=C sort -u)
  BR_N=0; BR_NAMES=""; BR=""; BR_WHERE=""
  while IFS= read -r b; do
    [ -n "$b" ] || continue
    BR_N=$((BR_N + 1))
    BR_NAMES="$BR_NAMES${BR_NAMES:+, }$b"
    if printf '%s\n' "$refs" | awk -v r="refs/heads/$b" '$0 == r { f = 1 } END { exit !f }'; then w=local; else w=origin; fi
    ev_v="$ev_v${ev_v:+, }$b ($(refs_place "$refs" "$b"))"
    BR=$b; BR_WHERE=$w
  done <<< "$names"
  BR_EV=${ev_v:-none}
}
# refs_place <refs> <name>: where a branch is, for its evidence: local, origin, local and origin, or nothing
refs_place() {
  printf '%s\n' "$1" | awk -v h="refs/heads/$2" -v o="refs/remotes/origin/$2" '
    $0 == h { l = 1 } $0 == o { r = 1 }
    END { if (l && r) print "local and origin"; else if (l) print "local"; else if (r) print "origin" }'
}
# branch_where <name>: local, origin or nothing: where the branch of an open pull request is
branch_where() {
  local refs
  git_read refs -C "$main" for-each-ref --format='%(refname)' "refs/heads/$1" "refs/remotes/origin/$1"
  if printf '%s\n' "$refs" | awk -v r="refs/heads/$1" '$0 == r { f = 1 } END { exit !f }'; then printf local
  elif printf '%s\n' "$refs" | awk -v r="refs/remotes/origin/$1" '$0 == r { f = 1 } END { exit !f }'; then printf origin; fi
}
# branch_place <name>: refs_place of one branch, read from git
branch_place() {
  local refs
  git_read refs -C "$main" for-each-ref --format='%(refname)' "refs/heads/$1" "refs/remotes/origin/$1"
  refs_place "$refs" "$1"
}

# --- the worktrees: one line per worktree, path TAB branch ref (empty when detached) ---
WT=""; wt_read=0
worktrees() {
  local out
  [ "$wt_read" = 0 ] || return 0
  git_read out -C "$main" worktree list --porcelain
  WT=$(printf '%s\n' "$out" | awk '
    index($0, "worktree ") == 1 { if (p != "") print p "\t" b; p = substr($0, 10); b = ""; next }
    index($0, "branch ") == 1 { b = substr($0, 8) }
    END { if (p != "") print p "\t" b }')
  wt_read=1
}
# slot_path <s>: the worktree of slot-<s> (path and branch ref, TAB separated), empty when none
slot_path() {
  worktrees
  printf '%s\n' "$WT" | awk -F '\t' -v s="/$root_name/slot-$1" -v t="/slot-$1" '
    { p = $1; while (length(p) > 1 && substr(p, length(p)) == "/") p = substr(p, 1, length(p) - 1) }
    length(p) >= length(s) && substr(p, length(p) - length(s) + 1) == s { print; f = 1; exit }
    length(p) >= length(t) && substr(p, length(p) - length(t) + 1) == t && alt == "" { alt = $0 }
    END { if (!f && alt != "") print alt }'
}

# --- the slots (decision 3 step 6, decision 5) ---
SL_OUT=""; sl_read=0
slots_read() {
  local rc=0 w
  [ "$sl_read" = 0 ] || return 0
  SL_OUT=$(bash "$here/slot.sh" --status --porcelain 2> "$work/slot.err") || rc=$?
  if [ "$rc" != 0 ]; then
    w=$(first_line "$work/slot.err")
    readfail "slot.sh --status --porcelain failed: ${w:-exit $rc}"
  fi
  SL_OUT=$(printf '%s' "$SL_OUT" | tr -d '\r')
  sl_read=1
}
# holders <branch>: the busy lines holding it: slot, agent, step, reported, separated by \037
holders() {
  printf '%s\n' "$SL_OUT" | awk -F '\t' -v b="$1" '$2 == "busy" && $3 == b { print $1 "\037" $6 "\037" $9 "\037" $10 }'
}
# slot_granted: 0 when the issue has a grant that is open or in use and slot S has reported nothing after the issue's last
# stop line but stopped, handed-over or done (iteration 148 decision 7): the slot has stopped, and this run may go on in it.
# A run that takes the slot or reports in it ends that for everyone else. Read once, after slot_step set S
GRANTED=""
slot_granted() {
  if [ -z "$GRANTED" ]; then
    GRANTED=no
    if [ -n "$S" ]; then grant_read "$record" "$n"; else GRANT_STATE=""; fi
    case "$GRANT_STATE" in
      open|in-use)
        if tr -d '\r' < "$record" | LC_ALL=C awk -F '\t' -v n="$n" -v s="$S" '
          NF != 11 { next }
          $1 == "stop" && $11 == n { seen = 1; late = 0; next }
          $3 != s { next }
          $1 == "take" { late = 1 }
          $1 == "step" && $5 != "stopped" && $5 != "handed-over" && $5 != "done" { late = 1 }
          END { exit !(seen && !late) }'; then GRANTED=yes; fi ;;
    esac
  fi
  [ "$GRANTED" = yes ]
}
# slot_step <branch>: the slot that holds the branch; sets S (the slot, "" for none), S_PATH, S_AGENT, S_STEP, S_REP;
# U2, U3 and the three refusals of a run visibly at work stop here
S=""; S_PATH=""; S_AGENT=""; S_STEP=""; S_REP=""
slot_step() {
  local b=$1 h cnt line s a st rp evv="" nums="" wt wb
  if [ "$has_slots" = 0 ]; then ev slots "no slots"; return 0; fi
  slots_read
  h=$(holders "$b")
  cnt=0
  while IFS=$'\037' read -r s a st rp; do
    [ -n "$s" ] || continue
    cnt=$((cnt + 1))
    evv="$evv${evv:+, }slot $s $a step ${st:-none} reported ${rp:-none}"
    nums="$nums$s"$'\n'
    S=$s; S_AGENT=$a; S_STEP=$st; S_REP=$rp
  done <<< "$h"
  ev slots "${evv:-none}"
  if [ "$cnt" -gt 1 ]; then
    S=""
    unknown 2 "slots $(printf '%s' "$nums" | joined ', ' ' and ') both hold $b"
  fi
  [ "$cnt" = 1 ] || return 0
  line=$(slot_path "$S")
  wt=${line%%"$TAB"*}; wb=${line#*"$TAB"}
  [ -n "$line" ] || wb=""
  if [ "$wb" != "refs/heads/$b" ]; then
    if [ -n "$wb" ]; then wb=${wb#refs/heads/}; else wb="no branch"; fi
    unknown 3 "slot $S holds $b, but its worktree is on $wb"
  fi
  S_PATH=$wt
  case "$S_STEP" in
    taking) refuse at-work "#$n: slot $S ($b) is being taken; another run is working on it. Nothing was changed." ;;
    take-died) refuse at-work "#$n: slot $S ($b) holds a take that did not finish; free it with slot --abandon $S and run /$skill $n again. Nothing was changed." ;;
  esac
  if [ "$S_AGENT" = running ] && ! slot_granted; then
    refuse at-work "#$n: slot $S ($b) is running (last report ${S_REP:-none}, step ${S_STEP:-none}); another run is working on it. Nothing was changed."
  fi
}
slot_fact() {
  if [ "$has_slots" = 0 ]; then fact "slot${TAB}no slots"
  elif [ -z "$S" ]; then fact "slot${TAB}none"
  else fact "slot$TAB$S$TAB$S_PATH$TAB$S_AGENT$TAB${S_STEP:--}$TAB${S_REP:--}"; fi
}
slot_found() { # the slot's item of the resume line
  [ -n "$S" ] || return 0
  if [ -n "$S_REP" ]; then printf ', slot %s (%s, last report %s)' "$S" "$S_AGENT" "$S_REP"
  else printf ', slot %s (%s, no report)' "$S" "$S_AGENT"; fi
}
branch_found() { # the branch's item of the resume line
  if [ "$2" = origin ]; then printf 'branch %s, only on origin' "$1"; else printf 'branch %s' "$1"; fi
}
# uncommitted <dir>: the paths git status --porcelain shows, one per line, in its order
uncommitted() {
  local o
  git_read o --no-optional-locks -C "$1" status --porcelain --untracked-files=all
  printf '%s\n' "$o" | awk 'length($0) > 3 { print substr($0, 4) }'
}
# dirty_list <paths>: at most 10, then "and <k> more"
dirty_list() {
  printf '%s\n' "$1" | awk 'NF { k++; if (k <= 10) printf "%s%s", (k > 1 ? ", " : ""), $0 } END { if (k > 10) printf ", and %d more", k - 10 }'
}

# stash_count: the stash entries of the tester's files not yet in a checkpoint of the issue, in ns, with its evidence
stash_count() {
  git_read stl -C "$main" stash list --format=%gs
  ns=$(printf '%s\n' "$stl" | awk -v msg="Tests not yet in a checkpoint of #$n" '
    index($0, "On ") == 1 { r = substr($0, 4); p = index(r, ": "); if (p > 0 && substr(r, p + 2) == msg) k++ }
    END { print k + 0 }')
  ev stash "$ns"
}
# count_lines <text>: its lines that are not empty
count_lines() { printf '%s\n' "$1" | awk 'NF { k++ } END { print k + 0 }'; }

# ============================== /next (decision 3) ==============================
if [ "$skill" = next ]; then
  pat_regex "$specpat" '[0-9]+' '.+'
  bn=$(basename "$spec")
  N=""
  if [ -f "$spec" ] && [ -r "$spec" ] && [ "$PAT_NG" != 0 ] && [[ "$bn" =~ $PAT_RE ]]; then N=${BASH_REMATCH[$PAT_NG]}; fi
  if [ -z "$N" ]; then
    finish 2 "Stopped: the spec $spec does not name an iteration by iterations.specPattern ($specpat). Nothing was changed."
  fi
  N=$((10#$N))
  ev iteration "$N from $spec"
  # 1. the parts
  rc=0
  pout=$(bash "$here/parts.sh" --spec "$spec" --criteria "$crit" 2> "$work/parts.err") || rc=$?
  if [ "$rc" != 0 ]; then
    w=$(tr '\r\n\t' '   ' < "$work/parts.err" | sed -E 's/ +/ /g; s/^ //; s/ $//')
    finish 2 "Stopped: the spec $spec has a \"## Pull requests\" section /next cannot read: ${w:-exit $rc}. Nothing was changed."
  fi
  pout=$(printf '%s' "$pout" | tr -d '\r')
  m=$(printf '%s\n' "$pout" | awk '$1 == "parts" { print $2; exit }')
  [[ "$m" =~ ^[1-9]$ ]] || m=1
  ev parts "$m"
  # 2. the implementation pull requests
  gh_read "gh pr list" "$work/prs.flat" pr list --state all --search "$n in:body" --limit 50 \
    --json number,state,title,headRefName,body,autoMergeRequest,closingIssuesReferences
  np=0; pevs=""
  part_re="^Iteration [0-9]+, part ([1-9]) of ([1-9]): .+ \\(#$n\\)\$"
  u8=""
  while IFS=$'\037' read -r num state cl am wh _sf head title; do
    [ -n "$num" ] || continue
    pk=""; pm=""
    if [ "$m" -gt 1 ] && [[ "$title" =~ $part_re ]]; then pk=${BASH_REMATCH[1]}; pm=${BASH_REMATCH[2]}; fi
    if [ "$cl" = 1 ]; then kind=closing
    elif [ -n "$pk" ]; then kind=part
    else continue; fi
    if [ -n "$pk" ] && [ "$pm" != "$m" ] && [ -z "$u8" ]; then u8="pull request #$num is part $pk of $pm, but the spec has $m parts"; fi
    P_NUM[np]=$num; P_ST[np]=$state; P_KIND[np]=$kind; P_K[np]=$pk; P_AM[np]=$am; P_WH[np]=$wh; P_HEAD[np]=$head
    if [ "$kind" = part ]; then d="part $pk of $pm"; else d=closing; fi
    pevs="$pevs${pevs:+, }#$num $state $d $head"
    np=$((np + 1))
  done <<< "$(prs_of "$work/prs.flat")"
  ev "pull requests" "${pevs:-none}"
  [ -z "$u8" ] || unknown 8 "$u8"
  # the part being made: the smallest k with no merged part pull request
  k=""
  if [ "$m" -gt 1 ]; then
    for ((j = 1; j <= m; j++)); do
      merged=0
      for ((i = 0; i < np; i++)); do
        if [ "${P_K[i]}" = "$j" ] && [ "${P_ST[i]}" = MERGED ]; then merged=1; fi
      done
      if [ "$merged" = 0 ]; then k=$j; break; fi
    done
  fi
  part_list=""
  if [ -n "$k" ]; then part_list=$(printf '%s\n' "$pout" | awk -F '\t' -v k="$k" '$1 == "part" && $2 == k { print $3; exit }'); fi
  pr_fact() { # pr_fact <index>
    local w=withheld kd
    [ "${P_WH[$1]}" = 1 ] || w="not withheld"
    kd=${P_KIND[$1]}
    fact "pr$TAB${P_NUM[$1]}$TAB$(printf '%s' "${P_ST[$1]}" | tr '[:upper:]' '[:lower:]')$TAB$kd$TAB${P_AM[$1]}$TAB$w"
  }
  # highest <state> [<part>]: the index of the highest-numbered pull request in that state (of that part), or nothing
  highest() {
    local i best="" bn=0
    for ((i = 0; i < np; i++)); do
      [ "${P_ST[i]}" = "$1" ] || continue
      if [ -n "${2:-}" ] && [ "${P_K[i]}" != "$2" ]; then continue; fi
      if [ "${P_NUM[i]}" -gt "$bn" ]; then bn=${P_NUM[i]}; best=$i; fi
    done
    printf '%s' "$best"
  }
  # 3. the rows on the pull requests
  opens=""; no=0
  for ((i = 0; i < np; i++)); do
    if [ "${P_ST[i]}" = OPEN ]; then opens="$opens${opens:+, }#${P_NUM[i]}"; no=$((no + 1)); oi=$i; fi
  done
  [ "$no" -le 1 ] || unknown 1 "$no pull requests of it are open: $opens"
  if [ "$no" = 1 ]; then
    b=${P_HEAD[oi]}
    bw=$(branch_where "$b")
    [ -n "$bw" ] || unknown 4 "pull request #${P_NUM[oi]} is open, but its branch $b is neither local nor on origin"
    ev branches "$b ($(branch_place "$b"))"
    slot_step "$b"
    row N1
    if [ "${P_KIND[oi]}" = part ] && [ "${P_K[oi]}" != "$m" ]; then step="part ${P_K[oi]} of $m"; pk=${P_K[oi]}
    else step=Review; pk=$k; fi
    fact "iteration$TAB$N"; fact "branch$TAB$b$TAB$bw"; slot_fact; pr_fact "$oi"
    if [ "$m" -gt 1 ] && [ -n "$pk" ]; then fact "part$TAB$pk$TAB$m"; else fact "part$TAB-"; fi
    fact "criterion$TAB-"; fact "stash$TAB-"
    finish 0 "Resuming #$n at $step: $(branch_found "$b" "$bw")$(slot_found), pull request #${P_NUM[oi]} open."
  fi
  # N2: a merged closing one; for a split story the merged last part
  mi=""
  for ((i = 0; i < np; i++)); do
    [ "${P_ST[i]}" = MERGED ] && [ "${P_KIND[i]}" = closing ] || continue
    if [ "$m" = 1 ] || [ -z "$k" ] || [ -z "${P_K[i]}" ]; then
      if [ -z "$mi" ] || [ "${P_NUM[i]}" -gt "${P_NUM[mi]}" ]; then mi=$i; fi
    fi
  done
  if [ -z "$mi" ] && [ "$m" -gt 1 ] && [ -z "$k" ]; then mi=$(highest MERGED "$m"); fi
  [ -z "$mi" ] || refuse N2 "#$n: its pull request #${P_NUM[mi]} has merged; its Closes sets Done. Nothing was changed."
  pre=""; merged_item=""
  if [ "$m" -gt 1 ]; then
    if [ "$k" -ge 2 ]; then
      # N2a
      gh_read "gh issue view" "$work/issue.flat" issue view "$n" --json state,milestone
      ist=$(LC_ALL=C awk -F '\t' "$CLEAN_AWK"'$1 == "state" && $2 == "string" { print clean($3, 1) }' "$work/issue.flat")
      ev "issue state" "${ist:-none}"
      [ "$ist" != CLOSED ] || unknown 5 "the issue is closed, but part $k of $m has not merged"
    fi
    # a merged part above the part being made
    for ((j = m; j > k; j--)); do
      hi=$(highest MERGED "$j")
      [ -z "$hi" ] || refuse N2a "#$n: part $j of $m has merged (PR #${P_NUM[hi]}) but part $k has not; the maintainer decides. Nothing was changed."
    done
    # N3 on the part's pull requests
    ci=$(highest CLOSED "$k")
    [ -z "$ci" ] || refuse N3 "#$n: its pull request #${P_NUM[ci]} was closed without a merge; the maintainer decides. Nothing was changed."
    if [ "$k" -ge 2 ]; then
      pre=N2a
      hi=$(highest MERGED $((k - 1)))
      [ -z "$hi" ] || merged_item=", part $((k - 1)) merged (PR #${P_NUM[hi]})"
    fi
  else
    ci=$(highest CLOSED)
    [ -z "$ci" ] || refuse N3 "#$n: its pull request #${P_NUM[ci]} was closed without a merge; the maintainer decides. Nothing was changed."
  fi
  if [ -z "$pre" ] && [ "$status" = "$st_review" ]; then
    refuse N4 "#$n is at $status, but no pull request of it is open; the maintainer decides. Nothing was changed."
  fi
  # 4. the branch
  if [ "$m" -gt 1 ]; then branches_of "$fp$N-p$k-*"; else branches_of "$fp$N-*"; fi
  ev branches "$BR_EV"
  if [ "$BR_N" -gt 1 ]; then
    if [ "$m" -gt 1 ]; then
      refuse branches "#$n has more than one branch of part $k of iteration $N: $BR_NAMES; the maintainer keeps one. Nothing was changed."
    fi
    refuse branches "#$n has more than one branch of iteration $N: $BR_NAMES; the maintainer keeps one. Nothing was changed."
  fi
  if [ "$BR_N" = 0 ]; then
    if [ "$pre" = N2a ]; then
      row N2a
      fact "iteration$TAB$N"; fact "branch${TAB}none"; slot_fact; fact "pr${TAB}none"; fact "part$TAB$k$TAB$m"
      fact "criterion$TAB-"; fact "stash$TAB-"
      finish 0 "Resuming #$n at part $k of $m: ${merged_item#, }, no pull request."
    fi
    # 5. N10
    refuse N10 "#$n is at $status, but no branch $fp$N-*, no slot and no pull request of it exists; nothing to continue. The maintainer moves it back to $st_approved."
  fi
  b=$BR; bw=$BR_WHERE
  [ -z "$pre" ] || row "$pre"
  # 6. the slot
  slot_step "$b"
  row N6
  # 7. N7: the held slot's tree. In a run on a grant the run sets the files of the stopped run aside itself (iteration 148
  # decision 8): only row N7, so that nothing of row N6 or N2a runs before that
  files_row() { # files_row <count>
    local w=paths
    [ "$1" != 1 ] || w=path
    ROWS=""; row N7
    fact "iteration$TAB$N"; fact "branch$TAB$b$TAB$bw"; slot_fact; fact "pr${TAB}none"
    if [ "$m" -gt 1 ]; then fact "part$TAB$k$TAB$m"; else fact "part$TAB-"; fi
    fact "criterion$TAB-"; fact "stash$TAB$ns"
    finish 0 "Resuming #$n at the files of the stopped run: slot $S ($b) has $1 uncommitted $w."
  }
  if [ -n "$S" ]; then
    dirty=$(uncommitted "$S_PATH")
    if [ -n "$dirty" ]; then
      nd=$(count_lines "$dirty")
      ev tree "$nd uncommitted"
      if slot_granted; then stash_count; files_row "$nd"; fi
      refuse N7 "Stopped: slot $S ($b) of #$n has uncommitted files from an earlier run: $(dirty_list "$dirty"). Nothing else was changed; commit, stash or discard them and run /next $n again."
    fi
    ev tree clean
  fi
  # 8. the commits and the stash
  if [ -n "$S" ]; then git_read subj -C "$S_PATH" log --format=%s "origin/$base..HEAD"; ref="HEAD of slot $S"
  elif [ "$bw" = local ]; then git_read subj -C "$main" log --format=%s "origin/$base..refs/heads/$b"; ref=$b
  else git_read subj -C "$main" log --format=%s "origin/$base..refs/remotes/origin/$b"; ref="origin/$b"; fi
  nc=$(printf '%s\n' "$subj" | awk 'NF { k++ } END { print k + 0 }')
  ev commits "$nc on $ref"
  headsub=$(printf '%s\n' "$subj" | awk 'NF { print; exit }')
  ck=""; ckv="none"
  if [ "$nc" -gt 0 ]; then
    ckre="^Iteration $N: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: "
    if [[ "$headsub" =~ $ckre ]]; then
      ck=${BASH_REMATCH[1]}
      if [ -n "${BASH_REMATCH[3]}" ]; then ckv="checkpoint $ck not met"; else ckv="checkpoint $ck"; fi
    else
      ckv="not a checkpoint"
    fi
  fi
  ev head "$ckv"
  stash_count
  if [ "$nc" = 0 ]; then
    if [ "$ns" != 0 ] && slot_granted; then files_row 0; fi
    [ "$ns" = 0 ] || { refuse N8 "#$n has a stash entry \"Tests not yet in a checkpoint of #$n\" but no commit on its branch; the maintainer pops or drops it. Nothing was changed."; }
    row N8
    if [ "$m" -gt 1 ]; then step="part $k of $m"; else step="the tester"; fi
    kp=""
  else
    [ "$ns" -le 1 ] || { refuse N9 "#$n has more than one stash entry \"Tests not yet in a checkpoint of #$n\"; the maintainer keeps one. Nothing was changed."; }
    row N9
    # where: the criterion after HEAD's checkpoint in the run's order
    if [ "$m" -gt 1 ]; then order=$(printf '%s' "$part_list" | tr -d ' ' | tr ',' ' ')
    else order=$(awk -v c="$crit" 'BEGIN { for (i = 1; i <= c; i++) printf "%d ", i }'); fi
    [ "$order" != none ] || order=""
    kp=""
    if [ -n "$ck" ]; then
      kp=$(printf '%s' "$order" | tr ' ' '\n' | awk -v k="$ck" 'f { print; exit } $0 == k { f = 1 }')
    fi
    if [ "$m" -gt 1 ]; then step="part $k of $m"; [ -z "$kp" ] || step="$step, criterion $kp of $crit"
    elif [ -n "$kp" ]; then step="criterion $kp of $crit"
    else step="the code review"; fi
  fi
  fact "iteration$TAB$N"; fact "branch$TAB$b$TAB$bw"; slot_fact; fact "pr${TAB}none"
  if [ "$m" -gt 1 ]; then fact "part$TAB$k$TAB$m"; else fact "part$TAB-"; fi
  if [ -n "$kp" ]; then fact "criterion$TAB$kp$TAB$crit"; else fact "criterion$TAB-"; fi
  fact "stash$TAB$ns"
  finish 0 "Resuming #$n at $step: $(branch_found "$b" "$bw")$(slot_found)$merged_item, no pull request."
fi

# ============================== /fix (iteration 148 decision 9) ==============================
if [ "$skill" = fix ]; then
  # 1. the pull requests that close the bug
  gh_read "gh pr list" "$work/prs.flat" pr list --state all --search "$n in:body" --limit 50 \
    --json number,state,title,headRefName,body,autoMergeRequest,closingIssuesReferences
  pevs=""; opens=""; no=0; merged=""; o_num=""; o_am=""; o_wh=""; b=""; bw=""
  while IFS=$'\037' read -r num state cl am wh _sf head _title; do
    [ -n "$num" ] && [ "$cl" = 1 ] || continue
    pevs="$pevs${pevs:+, }#$num $state closing $head"
    case "$state" in
      OPEN) opens="$opens${opens:+, }#$num"; no=$((no + 1)); o_num=$num; o_am=$am; o_wh=$wh; b=$head ;;
      MERGED) if [ -z "$merged" ] || [ "$num" -gt "$merged" ]; then merged=$num; fi ;;
    esac
  done <<< "$(prs_of "$work/prs.flat")"
  ev "pull requests" "${pevs:-none}"
  [ "$no" -le 1 ] || unknown 1 "$no pull requests of it are open: $opens"
  # 2. the branch: the head of the open pull request, else the one named for the bug
  if [ "$no" = 1 ]; then
    bw=$(branch_where "$b")
    [ -n "$bw" ] || unknown 4 "pull request #$o_num is open, but its branch $b is neither local nor on origin"
    ev branches "$b ($(branch_place "$b"))"
  else
    [ -z "$merged" ] || refuse F2 "#$n: its pull request #$merged has merged; nothing is left to do. Nothing was changed."
    branches_of "$fixp$n-*"
    ev branches "$BR_EV"
    [ "$BR_N" -le 1 ] || refuse branches "#$n has more than one branch: $BR_NAMES; the maintainer keeps one. Nothing was changed."
    b=$BR; bw=$BR_WHERE
  fi
  # 3. the slot that holds it, or without slots the session's checkout: dir is where its files are, "" for nowhere
  dir=""
  if [ -n "$b" ]; then slot_step "$b"; dir=$S_PATH; fi
  if [ "$has_slots" = 0 ] && [ -n "$top" ]; then
    hr=$(git -C "$top" symbolic-ref -q HEAD 2>/dev/null | tr -d '\r') || hr=""
    if [ -n "$b" ] && [ "$hr" = "refs/heads/$b" ]; then dir=$top
    else
      dirty=$(uncommitted "$top")
      if [ -n "$dirty" ]; then
        ev tree "$(count_lines "$dirty") uncommitted"
        refuse tree "Stopped: the checkout is on ${hr#refs/heads/} and has uncommitted files: $(dirty_list "$dirty"). Nothing was changed; commit, stash or discard them and run /fix $n again."
      fi
    fi
  fi
  if [ -n "$dir" ]; then
    dirty=$(uncommitted "$dir")
    if [ -n "$dirty" ]; then ev tree "$(count_lines "$dirty") uncommitted"; else ev tree clean; fi
  fi
  fix_row() { # fix_row <row> <where>: the facts and the resume line
    local pre=""
    row "$1"
    if [ -n "$b" ]; then fact "branch$TAB$b$TAB$bw"; pre="$(branch_found "$b" "$bw")$(slot_found), "; else fact "branch${TAB}none"; fi
    slot_fact
    if [ "$1" = F1 ]; then
      if [ "$o_wh" = 1 ]; then o_wh=withheld; else o_wh="not withheld"; fi
      fact "pr$TAB$o_num${TAB}open${TAB}closing$TAB$o_am$TAB$o_wh"
      finish 0 "Resuming #$n at $2: ${pre}pull request #$o_num open."
    fi
    fact "pr${TAB}none"
    finish 0 "Resuming #$n at $2: ${pre}no pull request."
  }
  [ "$no" = 0 ] || fix_row F1 "$st_review"
  [ -n "$b" ] || fix_row F6 "the take of a slot"
  # 4. the commits, the results file and the recorded tester's files
  if [ "$bw" = local ]; then ref="refs/heads/$b"; else ref="refs/remotes/origin/$b"; fi
  git_read subj -C "$main" log --format=%h "origin/$base..$ref"
  nc=$(count_lines "$subj")
  ev commits "$nc on $b"
  # the results file is in the git folder of the checkout that wrote it; its first line names the issue, the skill and the
  # branch (scripts/pr-body.sh)
  rdir=$dir; res=none; lane=""
  if [ "$has_slots" = 0 ]; then rdir=$top; fi
  if [ -n "$rdir" ]; then
    git_read out -C "$rdir" rev-parse --path-format=absolute --git-path "nightmill/pr-results-$n.txt"
    if [ -f "$out" ] && [ -r "$out" ]; then
      if tr -d '\r' < "$out" | LC_ALL=C awk -F '\t' -v n="$n" -v b="$b" 'NR == 1 { ok = ($1 == "nightmill pr results 1" && $2 == n && $3 == "fix" && $4 == b) } END { exit !ok }'; then
        res=found
        if tr -d '\r' < "$out" | awk 'index($0, "lane ") == 1 { f = (index($0, "lane Lane: fast ") == 1) } END { exit !f }'; then lane=fast; fi
      fi
    fi
  fi
  ev results "$res"
  nt=0
  if [ -n "$dir" ]; then
    rc=0
    tout=$(bash "$here/tester-files.sh" --list --dir "$dir" --issue "$n" 2> "$work/tester.err") || rc=$?
    case "$rc" in
      0) nt=$(printf '%s\n' "$tout" | awk -F '\t' '$1 == "file" { k++ } END { print k + 0 }') ;;
      3) ;;
      *) w=$(printf '%s\n' "$tout" | awk 'NF { print; exit }'); [ -n "$w" ] || w=$(first_line "$work/tester.err")
        readfail "tester-files.sh --list failed: ${w:-exit $rc}" ;;
    esac
  fi
  ev "tester's files" "$nt recorded"
  cannot() { [ "$res" = found ] || refuse "$1" "#$n cannot be continued: the results of its stopped run are not there. Nothing was changed."; }
  if [ "$nc" -gt 0 ]; then
    cannot F3
    fix_row F3 "the code review"
  fi
  if [ "$nt" -gt 0 ] && [ "$lane" != fast ]; then
    cannot F4
    fix_row F4 "the fixer"
  fi
  fix_row F5 "the tester"
fi

# ============================== /spec (decision 4) ==============================
# 1. N from the milestone
gh_read "gh issue view" "$work/issue.flat" issue view "$n" --json state,milestone
ist=$(LC_ALL=C awk -F '\t' "$CLEAN_AWK"'$1 == "state" && $2 == "string" { print clean($3, 1) }' "$work/issue.flat")
mt=$(LC_ALL=C awk -F '\t' "$CLEAN_AWK"'$1 == "milestone.title" && $2 == "string" { print clean($3, 1) }' "$work/issue.flat")
N=""
pat_regex "$milepat" '[0-9]+' '.+'
if [ -n "$mt" ] && [ "$PAT_NG" != 0 ] && [[ "$mt" =~ $PAT_RE ]]; then N=$((10#${BASH_REMATCH[$PAT_NG]})); fi
if [ -n "$N" ]; then ev iteration "$N from milestone $mt"; else ev iteration none; fi
ev "issue state" "${ist:-none}"
# 2. the branch and the worktree check
b=""; bw=""
if [ -n "$N" ]; then
  branches_of "$sp$N-*"
  ev branches "$BR_EV"
  [ "$BR_N" -le 1 ] || refuse branches "#$n has more than one branch of iteration $N: $BR_NAMES; the maintainer keeps one. Nothing was changed."
  b=$BR; bw=$BR_WHERE
else
  ev branches none
fi
if [ -n "$b" ]; then
  worktrees
  keep=""
  if [ "$has_slots" = 1 ]; then
    slots_read
    while IFS=$'\037' read -r s _; do
      [ -n "$s" ] || continue
      l=$(slot_path "$s"); keep="$keep${l%%"$TAB"*}"$'\n'
    done <<< "$(holders "$b")"
  else
    keep="$top"$'\n'
  fi
  on=$(printf '%s\n' "$WT" | awk -F '\t' -v r="refs/heads/$b" '$2 == r { print $1 }')
  onv=$(printf '%s\n' "$on" | joined ', ' ', ')
  ev worktree "${onv:-none}"
  other=$(printf '%s\n' "$on" | KEEP=$keep awk 'BEGIN { nk = split(ENVIRON["KEEP"], ks, "\n"); for (i = 1; i <= nk; i++) if (ks[i] != "") kp[ks[i]] = 1 }
    NF && !($0 in kp) { print; exit }')
  [ -z "$other" ] || refuse worktree "#$n: $b is checked out in $other; another run may be working there. Switch that checkout away from it and run /spec $n again. Nothing was changed."
  # 3. the slot
  slot_step "$b"
fi
# the spec file's name
pat_regex "$specpat" "$N" '[^/]+'
is_spec() { # is_spec <path>: under iterations.specDir and named by iterations.specPattern with N
  local p=$1 bn
  [ -n "$N" ] || return 1
  case "$p" in "$specdir"/*) ;; *) return 1 ;; esac
  bn=${p##*/}
  [[ "$bn" =~ $PAT_RE ]]
}
# 4. the tree (with slots, a slot holds the branch)
unc=""
if [ -n "$S" ]; then
  unc=$(uncommitted "$S_PATH")
  others=""
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_spec "$p" || others="$others$p"$'\n'
  done <<< "$unc"
  if [ -n "$unc" ]; then ev tree "$(printf '%s\n' "$unc" | awk 'NF { k++ } END { print k + 0 }') uncommitted"; else ev tree clean; fi
  if [ -n "$others" ]; then
    refuse tree "Stopped: slot $S ($b) of #$n has uncommitted files from an earlier run: $(dirty_list "$others"). Nothing else was changed; commit, stash or discard them and run /spec $n again."
  fi
elif [ -n "$b" ] && [ "$has_slots" = 0 ] && [ -n "$top" ]; then
  # without slots: the session's checkout, when it is on the branch, is read only for the spec file
  hr=$(git -C "$top" symbolic-ref -q HEAD 2>/dev/null | tr -d '\r') || hr=""
  if [ "$hr" = "refs/heads/$b" ]; then unc=$(uncommitted "$top"); fi
fi
# 5. the spec pull requests
gh_read "gh pr list" "$work/prs.flat" pr list --state all --search "$n in:body" --limit 50 \
  --json number,state,title,headRefName,body,autoMergeRequest
np=0; pevs=""; no=0; opens=""
while IFS=$'\037' read -r num state _cl am wh sf head _title; do
  [ -n "$num" ] || continue
  [ -n "$N" ] && [ "$sf" = 1 ] || continue
  case "$head" in "$sp$N-"*) ;; *) continue ;; esac
  P_NUM[np]=$num; P_ST[np]=$state; P_AM[np]=$am; P_WH[np]=$wh
  pevs="$pevs${pevs:+, }#$num $state spec $head"
  if [ "$state" = OPEN ]; then no=$((no + 1)); opens="$opens${opens:+, }#$num"; oi=$np; fi
  np=$((np + 1))
done <<< "$(prs_of "$work/prs.flat")"
ev "pull requests" "${pevs:-none}"
[ "$no" -le 1 ] || unknown 1 "$no pull requests of it are open: $opens"
hi_of() { # hi_of <state>: the index of the highest-numbered spec pull request in that state
  local i best="" bn=0
  for ((i = 0; i < np; i++)); do
    [ "${P_ST[i]}" = "$1" ] || continue
    if [ "${P_NUM[i]}" -gt "$bn" ]; then bn=${P_NUM[i]}; best=$i; fi
  done
  printf '%s' "$best"
}
spec_facts() { # spec_facts <pr index or ""> <spec fact value>
  local w
  if [ -n "$N" ]; then fact "iteration$TAB$N"; else fact "iteration$TAB-"; fi
  if [ -n "$b" ]; then fact "branch$TAB$b$TAB$bw"; else fact "branch${TAB}none"; fi
  slot_fact
  if [ -n "$1" ]; then
    w=withheld; [ "${P_WH[$1]}" = 1 ] || w="not withheld"
    fact "pr$TAB${P_NUM[$1]}$TAB$(printf '%s' "${P_ST[$1]}" | tr '[:upper:]' '[:lower:]')${TAB}spec$TAB${P_AM[$1]}$TAB$w"
  else
    fact "pr${TAB}none"
  fi
  fact "spec$TAB$2"
}
found_head() { # the branch and the slot of the resume line, each followed by ", "
  [ -z "$b" ] || printf '%s, ' "$(branch_found "$b" "$bw")"
  if [ -n "$S" ]; then printf '%s, ' "$(slot_found | sed 's/^, //')"; fi
}
mi=$(hi_of MERGED)
if [ "$status" = "$st_specreview" ]; then
  if [ "$no" = 1 ]; then
    row R1; spec_facts "$oi" none
    finish 0 "Resuming #$n at the pull request: $(found_head)pull request #${P_NUM[oi]} open."
  fi
  if [ -n "$mi" ]; then
    row R2; spec_facts "$mi" none
    finish 0 "Resuming #$n at the comment: $(found_head)pull request #${P_NUM[mi]} merged."
  fi
  refuse R3 "#$n is at $status, but no open or merged spec pull request of it exists; the maintainer decides. Nothing was changed."
fi
if [ "$no" = 1 ]; then
  row S1; spec_facts "$oi" none
  finish 0 "Resuming #$n at the pull request: $(found_head)pull request #${P_NUM[oi]} open."
fi
if [ -n "$mi" ]; then
  row S2; spec_facts "$mi" none
  finish 0 "Resuming #$n at $st_specreview: $(found_head)pull request #${P_NUM[mi]} merged."
fi
ci=$(hi_of CLOSED)
[ -z "$ci" ] || refuse S3 "#$n: its spec pull request #${P_NUM[ci]} was closed without a merge; the maintainer decides. Nothing was changed."
if [ -z "$b" ]; then
  if [ -n "$N" ]; then what="no branch $sp$N-*"; else what="no branch"; fi
  refuse S7 "#$n is at $status, but $what and no pull request of it exists; nothing to continue. The maintainer moves it back to $st_ready."
fi
# 6. the spec file
if [ -n "$S" ]; then lsdir=$S_PATH; lsref=HEAD
elif [ "$bw" = local ]; then lsdir=$main; lsref="refs/heads/$b"
else lsdir=$main; lsref="refs/remotes/origin/$b"; fi
git_read tree -C "$lsdir" ls-tree -r --name-only --full-tree "$lsref" -- "$specdir"
files=""
while IFS= read -r p; do
  [ -n "$p" ] || continue
  if is_spec "$p"; then files="$files$p"$'\n'; fi
done <<< "$tree
$unc"
files=$(printf '%s' "$files" | awk 'NF && !s[$0]++')
nf=$(printf '%s\n' "$files" | awk 'NF { k++ } END { print k + 0 }')
if [ "$nf" = 0 ]; then
  ev "spec file" none
  row S6; spec_facts "" none
  finish 0 "Resuming #$n at the spec writer: $(found_head)no pull request."
fi
if [ "$nf" -gt 1 ]; then
  ev "spec file" "$(printf '%s\n' "$files" | joined ', ' ', ')"
  unknown 6 "$b has $nf spec files of iteration $N: $(printf '%s\n' "$files" | joined ', ' ', ')"
fi
f=$files
if printf '%s\n' "$unc" | awk -v p="$f" '$0 == p { k = 1 } END { exit !k }'; then
  fs=uncommitted
else
  git_read sub -C "$lsdir" log -1 --format=%s "$lsref" -- "$f"
  sub=$(printf '%s\n' "$sub" | awk 'NF { print; exit }')
  done_sub="docs: iteration $N spec (#$n)"
  if [ "$sub" = "$done_sub" ]; then fs=committed
  else
    case "$sub" in
      "$done_sub, unfinished" | "$done_sub, "*", unfinished") fs="committed unfinished" ;;
      *) ev "spec file" "$f"; unknown 7 "the last commit of $f on $b is neither \"$done_sub\" nor an unfinished one" ;;
    esac
  fi
fi
ev "spec file" "$f $fs"
if [ "$fs" = committed ]; then
  row S4; spec_facts "" "$f$TAB$fs"
  finish 0 "Resuming #$n at the spec review: $(found_head)spec file $f $fs, no pull request."
fi
row S5; spec_facts "" "$f$TAB$fs"
finish 0 "Resuming #$n at the spec writer: $(found_head)spec file $f $fs, no pull request."
