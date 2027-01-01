#!/usr/bin/env bash
# scripts/drive.sh - the unattended driver (nightmill): runs /nightmill:fix all and /nightmill:next <N> headless, round
# after round, until no Ready bug and no Approved story is left, its time limit is reached or its kill switch is set,
# then prints and posts one summary. The rules and the texts are in
# docs/specs/iteration-52-unattended-driver.md, and for the pause flag, the limits and the run ledger
# docs/specs/iteration-53-run-limits.md (decisions 7 to 9). The stop after unattended.maxRunsWithoutProgress headless runs
# in a row that made no commit and changed no board status: docs/specs/iteration-136-loop-circuit-breaker.md (decisions 1 to 4).
# In a run with a queue (python3 companion queue, read once per round when the file of companion.database exists) it takes the
# first queued issue that can start before that, a story with /nightmill:next <N>, a bug with /nightmill:fix <N>, and takes it
# out of the queue when its status has changed; a tie of priorities then takes the lowest number. A queue that cannot be read
# is a note, and the pick goes by priority (docs/specs/iteration-144-driver-queue.md, decisions 4 to 8 and 10).
# When no queued issue can start, it runs /nightmill:spec <N> for the first story of the spec queue (companion spec-queue, read
# right after the queue) that is Ready and waits for no other issue, before the work picked by priority; without an entry
# there it starts no spec. A story whose spec is approved moves on to the end of the queue (companion spec-queue pass;
# docs/specs/iteration-149-two-queues.md, decision 5), and is implemented from there. The summary then
# names the specs written and the stories that wait for approval
# (docs/specs/iteration-146-driver-spec-queue.md, decisions 5 to 8).
# Before the queues and every pick by priority it takes the issue with the oldest open grant of one more run in the slots' record
# (lib/grant.sh), once per run: /nightmill:fix <N> for a bug, /nightmill:spec <N> for a story up to Spec review, else
# /nightmill:next <N>, with the full budget. Only the session's claim uses the grant up; a granted run that crashed after its
# claim gets a stop line. With the file of companion.database, a breach and a stuck item are recorded as stop lines too (a
# breach that ended a run on a fix-rounds or check-rounds grant with that word: iteration 150, #712, decision 7). The
# summary names the steps that ran on a grant (docs/specs/iteration-148-one-more-run-grant.md, decisions 2 and 10).
# In its first round, before the pick, it reconciles what an earlier run left (the same spec, decisions 5 to 8): it frees the
# slots of merged pull requests and labels each stuck item (at In progress, assigned to its login only, no pull request, no
# slot at work on it, its epic not paused) blocked with one comment; it moves no status and frees no other slot. The summary
# counts the crashed runs: those whose run line in the ledger ends with exit <code> or no-result (the same spec, decisions 9, 10).
#
#   drive.sh            # no arguments; -h | --help prints the usage line on standard output and exits 0
#
# Run it from inside any checkout of the project. It reads the base branch's .claude/nightmill.json
# (scripts/lib/baseconfig.sh; github, board, labels, git.baseBranch, worktrees, git.specPrefix, unattended.maxMinutes,
# unattended.maxRunsWithoutProgress, unattended.summaryIssue, unattended.session, parallel.fixAllMaxBugs and limits), and calls only: gh auth status, gh project item-list,
# gh pr list, gh issue comment (the summary, the comment of a breached limit and the one of a stuck item), gh api user, gh
# issue view (the comments of an issue whose limit is breached; the assignees and the last update of an item that may be
# stuck), gh issue edit <n> --add-label blocked (a breached limit, a stuck item), git rev-parse /
# fetch origin / symbolic-ref / status / for-each-ref / rev-list (the last two: did a run make a commit), slot.sh --reap, slot.sh --status --porcelain, room.sh, gate.sh (the pause
# flag and the limits, before every step; its gh api graphql query), history.sh --run <its start> (for the summary,
# docs/specs/iteration-54-history-metrics.md decision 9; its gh api graphql query), pick.sh (--from: the pick of
# each round from the board just read, docs/specs/iteration-114-one-command-pick.md decision 9; no gh call for the board,
# its gh api graphql query for the dependencies of the candidates, docs/specs/iteration-141-issue-dependencies.md decision
# 10: an issue that waits for another one is named, not started and not counted as tried), retro.sh (the Retrospective line of
# the summary, docs/specs/iteration-100-retrospective.md decision 7; its gh pr list --state merged; the driver never
# starts a retrospective) and
# NIGHTMILL_RUN_STARTED=<s> NIGHTMILL_ISSUES_LEFT=<k> NIGHTMILL_RUN=drive-<start stamp>-<k> claude -p "<prompt>" --permission-mode manual
# --output-format json --max-turns <T> --max-budget-usd <B> [--model <m>] [--effort <e>] in the main checkout, the last two
# when unattended.session sets them (docs/specs/iteration-108-session-model.md; never --fallback-model, never a rerun on
# another model). After every step it appends one
# run line to <worktrees.root>/.slots/ledger.tsv (through scripts/event.sh, which writes its event, named by the step's
# run NIGHTMILL_RUN, to events.tsv beside it; iteration 157), then one tokens line of source usage and one of source model per
# entry of the result's modelUsage (at most 20), the tokens the headless run reports, an absent value empty
# (docs/specs/iteration-107-token-records.md decisions 2, 3 and 10; a record that cannot be written is a note only). Then, only
# when the file of companion.database exists, it runs python3 companion sync once (sync-<k>.txt in the run's folder; after a signal
# once the summary is posted; docs/specs/iteration-140-local-state-database.md decision 10); a sync that fails is a note only. It sets no board status and adds none. The lock is <git common dir>/nightmill-drive.lock (one driver per repository), the kill
# switch <git common dir>/nightmill-stop (only its existence counts; the driver never creates or removes it).
# Every gh call goes through scripts/lib/gh.sh (iteration 90): one that has not answered within github.ghTimeoutSeconds
# (default 60) is stopped with 'no answer from gh <command> within <N> s (github.ghTimeoutSeconds)'; a gh auth status
# that times out gives that line where 'gh is not signed in' would stand, a timed-out gh pr list of the summary, gh api
# user or gh issue view prints 'drive: <the line>' on standard error, and the run goes on as after any other failure.
# Each step runs as its own process group; whatever is left of it after the step is sent TERM, after 5 seconds KILL.
# The run's files (each step's .json and .err, summary.md) are kept in a mktemp folder named on the last line.
# Exit code 0 the run ended for a reason of the loop (nothing to pick, only issues that wait for others, a tie, the time limit, the kill switch after
# the start, no slot or no room after a step), 1 it could not start, a step's claude exited non-zero, the session's model
# was refused (unattended.session.model), unattended.maxRunsWithoutProgress runs in a row made no progress, a board read failed or the summary could not be posted, 2 a usage error or an unusable configuration, 130 / 143 after SIGINT /
# SIGTERM.
set -uo pipefail
usage_text="usage: drive.sh"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

if [ $# -gt 0 ]; then echo "$usage_text" >&2; exit 2; fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"
# shellcheck source=scripts/lib/grant.sh
. "$here/lib/grant.sh"
# shellcheck source=scripts/lib/gh.sh
. "$here/lib/gh.sh"

stop2() { echo "drive: $*" >&2; exit 2; }
one_line() { tr '\r\n' '  ' < "$1" | sed -e 's/  */ /g' -e 's/^ //' -e 's/ $//'; }

# --- the configuration (a failure here: stderr only, exit 2, no summary) ---
gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || stop2 "run drive.sh from inside a git checkout of the project"
main=$(dirname "$gitdir")
base_config "$main" || stop2 "$base_cfg_stop"
[ -z "$base_cfg_note" ] || echo "$base_cfg_note" >&2
cfg=$base_cfg_file
if [ ! -f "$cfg" ]; then stop2 "no $cfg (run /nightmill:init)"; fi
if ! json_load "$cfg"; then [ -z "$base_cfg_tmp" ] || rm -f "$base_cfg_tmp"; exit 2; fi
[ -z "$base_cfg_tmp" ] || rm -f "$base_cfg_tmp"
gh_timeout_set "$(json_get github.ghTimeoutSeconds)"

# raw_of <path>: the kind and the value of a node, tab separated ("" when absent)
raw_of() {
  printf '%s\n' "$JSON_FLAT" | JSON_P=$1 LC_ALL=C awk -F '\t' '$1 == ENVIRON["JSON_P"] { r = $2 "\t" $3 } END { print r }'
}
# whole <key> <lo> <hi or ""> <default or "">: the value of unattended.<key>, or the stop of decision 6
whole() {
  local key=$1 lo=$2 hi=$3 def=$4 r kind val shown range
  r=$(raw_of "unattended.$key")
  if [ -z "$r" ]; then printf '%s' "$def"; return 0; fi
  kind=${r%%$'\t'*}; val=${r#*$'\t'}
  if [ "$kind" = number ] && [[ "$val" =~ ^[0-9]{1,9}$ ]]; then
    val=$((10#$val))
    if [ "$val" -ge "$lo" ] && { [ -z "$hi" ] || [ "$val" -le "$hi" ]; }; then printf '%s' "$val"; return 0; fi
  fi
  case "$kind" in
    string) shown=$(json_quote "$(printf '%b' "$val")") ;;
    null) shown=null ;;
    object) shown="{...}" ;;
    array) shown="[...]" ;;
    *) shown=$val ;;
  esac
  if [ -n "$hi" ]; then range="from $lo to $hi"; else range="of at least $lo"; fi
  echo "drive: unattended.$key must be a whole number $range, got $shown" >&2
  return 1
}
max_minutes=$(whole maxMinutes 1 1440 240) || exit 2
max_idle=$(whole maxRunsWithoutProgress 1 100 3) || exit 2
summary_issue=$(whole summaryIssue 1 "" "") || exit 2

# the session's model and effort (unattended.session, docs/specs/iteration-108-session-model.md decisions 2, 3 and 6 A):
# sess_args holds --model <m> and --effort <e> when they are set, and is empty otherwise
shown_of() { # shown_of <kind TAB value>: the value as the stops show it
  local kind=${1%%$'\t'*} val=${1#*$'\t'}
  case "$kind" in
    string) json_quote "$(printf '%b' "$val")" ;;
    null) printf 'null' ;;
    object) printf '{...}' ;;
    array) printf '[...]' ;;
    *) printf '%s' "$val" ;;
  esac
}
sess_model=""; sess_effort=""; sess_args=()
r=$(raw_of unattended.session)
if [ -n "$r" ] && [ "${r%%$'\t'*}" != object ]; then stop2 "unattended.session must be an object, got $(shown_of "$r")"; fi
r=$(raw_of unattended.session.model)
if [ -n "$r" ]; then
  v=$(printf '%b' "${r#*$'\t'}")
  re='^(sonnet|opus|haiku|fable|claude-[abcdefghijklmnopqrstuvwxyz0123456789][abcdefghijklmnopqrstuvwxyz0123456789.-]{0,99})$'
  if [ "${r%%$'\t'*}" != string ] || { [ -n "$v" ] && ! [[ "$v" =~ $re ]]; }; then
    stop2 "the session cannot run on $(shown_of "$r") (unattended.session.model): not sonnet, opus, haiku, fable or a full model name starting with claude-. Nothing was started on another model."
  fi
  sess_model=$v
fi
r=$(raw_of unattended.session.effort)
if [ -n "$r" ]; then
  v=$(printf '%b' "${r#*$'\t'}")
  case "${r%%$'\t'*}:$v" in
    string:|string:low|string:medium|string:high|string:xhigh|string:max) sess_effort=$v ;;
    *) stop2 "the session cannot run at effort $(shown_of "$r") (unattended.session.effort): not one of low, medium, high, xhigh, max. Nothing was started at another effort." ;;
  esac
fi
[ -z "$sess_model" ] || sess_args+=(--model "$sess_model")
[ -z "$sess_effort" ] || sess_args+=(--effort "$sess_effort")
if [ -n "$sess_model" ] && [ -n "$sess_effort" ]; then
  sess_line="Session: every step was started with --model $sess_model --effort $sess_effort (unattended.session)."
elif [ -n "$sess_model" ]; then
  sess_line="Session: every step was started with --model $sess_model (unattended.session); effort not set."
elif [ -n "$sess_effort" ]; then
  sess_line="Session: every step was started with --effort $sess_effort (unattended.session); model not set (Claude Code's default)."
else
  sess_line=""
fi

owner=$(json_get github.owner); repo=$(json_get github.repo); project=$(json_get github.projectNumber)
{ [ -n "$owner" ] && [ -n "$repo" ] && [ -n "$project" ]; } || stop2 "github.owner, github.repo and github.projectNumber are needed in $base_cfg_from"
base=$(json_get git.baseBranch main); [ -n "$base" ] || base=main
status_key=$(json_get board.statusField Status | tr '[:upper:]' '[:lower:]')
prio_key=$(json_get board.priorityField Priority | tr '[:upper:]' '[:lower:]')
st_ready=$(json_text board.statuses.ready Ready)
st_approved=$(json_text board.statuses.approved Approved)
lb_bug=$(json_text labels.bug bug)
lb_epic=$(json_text labels.epic epic)
spec_prefix=$(json_text git.specPrefix spec/)
has_slots=0; if json_has worktrees; then has_slots=1; fi
st_backlog=$(json_text board.statuses.backlog Backlog)
st_spec=$(json_text board.statuses.spec Spec)
st_done=$(json_text board.statuses.done Done)
st_specreview=$(json_text board.statuses.specReview "Spec review")
st_progress=$(json_text board.statuses.inProgress "In progress")
st_review=$(json_text board.statuses.review Review)
# worktrees.stalledAfterMinutes as slot.sh reads it (which notes an unusable value)
stalled_min=30; r=$(raw_of worktrees.stalledAfterMinutes)
if [[ "$r" =~ ^number$'\t'([1-9][0-9]{0,5})$ ]]; then stalled_min=${BASH_REMATCH[1]}; fi
# the limits (iteration 53): the gate checks their values before every step and stops on a bad one; a value the gate
# would refuse is taken as its default here, as the run does not get that far
num_or() { if [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
int_or() { if [[ "$1" =~ ^[1-9][0-9]{0,8}$ ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
lim_turns=$(int_or "$(json_get limits.turnsPerRole.session)" 200)
lim_cost=$(num_or "$(json_get limits.costPerIssueUsd)" 25)
lim_issues=$(int_or "$(json_get limits.issuesPerRun)" 10)
fix_max=$(json_get parallel.fixAllMaxBugs 0); [[ "$fix_max" =~ ^[0-9]{1,9}$ ]] || fix_max=0
root_rel=$(json_get worktrees.root); root_rel=${root_rel:-"../$(basename "$main")-wt"}
if [ -d "$main/$root_rel" ]; then slot_root=$(cd "$main/$root_rel" && pwd); else slot_root="$main/$root_rel"; fi
ledger="$slot_root/.slots/ledger.tsv"
if [ "$has_slots" = 1 ]; then work_text="the slot and branch"; else work_text="the branch"; fi
companion_db="$main/$(json_text companion.database .git/nightmill/state.db)"
step_issues=""
step_grant=""      # the time of the open grant the issue of this step had at its start, "" without one (iteration 148)
step_rounds=""     # the word of the grant this step's claim used up when it gave a round, fix-rounds or check-rounds (iteration 150)
grant_runs=""      # "#<n> (granted by <who> at <time>), ..." of the steps that used a grant up
tok_usage=""       # the step's usage numbers: input, output, cacheRead, cacheWrite, \037 separated (iteration 107)
tok_models=""      # the step's model rows: name, then the four numbers, \037 separated, one per line
tok_note=""        # the notes of the step's model rows (more than 20, a name with a backslash)
run_stamp=""       # field 2 of the last run line

# --- the run ---
lock="$gitdir/nightmill-drive.lock"
stopfile="$gitdir/nightmill-stop"
ledger_clock; start_s=$ledger_s
run=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-drive.XXXXXX") || stop2 "cannot make the run folder"
own_lock=0
step_pg=""
sync_due=0         # 1 from the start of a step until its sync of the companion has ended (iteration 140 decision 10)
sync_pid=""        # the sync that runs
companion_py=()    # the Python of the companion, looked for once, when first needed
companion_looked=0
queue=""           # the queued issues at the last read, one per line in order (iteration 144)
queue_why=""       # why the last call of companion queue or spec-queue failed
queue_last=""      # the queue at the last read that worked: what the summary names is still in it
queue_failed=0     # the rounds in which the queue could not be read
spec_queue=""      # the stories queued for their spec at the last read, one per line in order (iteration 146)
passed_on=""       # 1 when a story of the spec queue passed on to the queue since the last read (iteration 149)
spec_last=""       # the spec queue at the last read that worked, as queue_last
spec_failed=0      # the rounds in which only the spec queue could not be read
has_specs=""       # 1 from the first read that found an entry in the spec queue until the end of the run
has_queue=""       # 1 from the first read that found an entry until the end of the run
steps=0
gh_ok=""           # "", yes or no: gh auth status was run
gh_why=""
gh_late=""         # the time line of a gh auth status that timed out, else ""
left_total=0
not_ended=""
cleaning=0
: > "$run/tried.tsv"
: > "$run/refused.tsv"   # number TAB the outcome's text of an item the gate refused (its epic is paused, a limit)
: > "$run/skipped.tsv"   # number TAB the steps run so far TAB why the driver passed over this queued issue
: > "$run/skipped-specs.tsv"   # the same for the spec queue (iteration 146 decision 8)
: > "$run/newest.tsv"    # the last board that was read, in a round, after a step or for the summary
: > "$run/outcome.tsv"   # number TAB blocked|not started TAB the outcome's text (a breach or a pause of the item)
idle=0             # the runs in a row that made no commit and changed no board status (iteration 136)
started=0          # the items of this run whose board status after their step differs from before it
agent_login=""     # gh api user -q .login (the short form of the flag), read once, when first needed (read_login)
login_read=0
login_rc=0
crashed_driver=""  # "started <stamp>, pid <p>" of the stale lock this start removed (iteration 136 decision 10)
left_reached=0     # 1 once the leftovers of an earlier run were looked at (iteration 136 decisions 5 to 8)
left_freed=0; left_freed_list=""
left_stuck=0; left_stuck_list=""
left_unchecked=""  # what kept an item from being judged: the slots, the pull requests, the login or #<n>, ...
step_prompt=(); step_rc=(); step_dur=(); step_cost=(); step_turns=()
step_ended=()      # how each run ended, field 7 of its run line: ok, max-turns, max-budget, signal, exit <code> or no-result

on_exit() {
  if [ -n "$step_pg" ]; then end_group "$step_pg" >/dev/null 2>&1 || true; fi
  if [ "$own_lock" = 1 ]; then rm -f "$lock"; fi
}
trap on_exit EXIT

# alive_in <pgid>: the pids of the group; the ps of Git Bash (MSYS) takes neither -A nor -o, so there it reads
# ps -el (PID PPID PGID ..., a row may start with a one-letter state) (#374)
alive_in() {
  local out kind rest
  out=$(ps -A -o pid= -o pgid= 2>/dev/null) ||
    out=$(ps -el 2>/dev/null | LC_ALL=C awk 'NR > 1 { if ($1 !~ /^[0-9]+$/) $1 = ""; $0 = $0; print $1, $3 }')
  printf '%s\n' "$out" | LC_ALL=C awk -v g="$1" '$2 == g { print $1 }'
}
# end_group <pgid>: TERM to what is left of a step's group, KILL after 5 seconds; adds to left_total and not_ended
end_group() {
  local g=$1 pids n i
  pids=$(alive_in "$g")
  [ -n "$pids" ] || return 0
  n=$(printf '%s\n' "$pids" | wc -l | tr -d ' ')
  left_total=$((left_total + n))
  kill -TERM -- "-$g" 2>/dev/null || true
  for ((i = 0; i < 25; i++)); do
    [ -n "$(alive_in "$g")" ] || return 0
    sleep 0.2
  done
  kill -KILL -- "-$g" 2>/dev/null || true
  sleep 0.2
  pids=$(alive_in "$g")
  if [ -n "$pids" ]; then not_ended="$not_ended $(printf '%s' "$pids" | tr '\n' ' ')"; fi
  return 0
}

gh_auth() {
  [ -z "$gh_ok" ] || return 0
  local arc=0
  gh_call auth status > "$run/auth.out" 2> "$run/auth.err" || arc=$?
  if [ "$arc" = 0 ]; then gh_ok=yes; else
    gh_ok=no
    if [ "$arc" = 124 ]; then
      gh_late=$(tail -n 1 "$run/auth.err" | tr -d '\r'); gh_why=$gh_late
    else
      gh_why=$(one_line "$run/auth.err")
      [ -n "$gh_why" ] || gh_why=$(one_line "$run/auth.out")
    fi
  fi
}

# read_board <file>: gh project item-list into <file>.tsv: number, type, status, priority, labels (,a,b,), title
read_board() {
  local f=$1
  if ! gh_call project item-list "$project" --owner "$owner" --limit 200 --format json > "$f.json" 2> "$f.err"; then
    board_why=$(one_line "$f.err"); return 1
  fi
  if ! JSON_MODE=flat JSON_FILE="$f.json" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$f.flat" 2> "$f.err"; then
    board_why="gh project item-list gave no valid JSON"; return 1
  fi
  LC_ALL=C awk -F '\t' -v sk=".$status_key" -v pk=".$prio_key" '
    match($1, /^items\[[0-9]+\]/) {
      i = substr($1, 7, RLENGTH - 7) + 0; rest = substr($1, RLENGTH + 1); if (i + 1 > n) n = i + 1
      if (rest == ".content.number") num[i] = $3
      else if (rest == ".content.type") ty[i] = $3
      else if (rest == ".content.title") ct[i] = $3
      else if (rest == ".title") t[i] = $3
      else if (rest == sk) st[i] = $3
      else if (rest == pk) pr[i] = $3
      else if (rest ~ /^\.labels\[[0-9]+\]$/) lb[i] = lb[i] "," $3 ","
    }
    END {
      for (i = 0; i < n; i++) {
        if (num[i] == "") continue
        tt = (ct[i] != "") ? ct[i] : t[i]
        print num[i] "\t" ty[i] "\t" st[i] "\t" pr[i] "\t" (lb[i] == "" ? "," : lb[i]) "\t" tt
      }
      print n > "/dev/stderr"
    }' "$f.flat" > "$f.tsv" 2> "$f.count"
  board_count=$(tr -d ' \n' < "$f.count")
  if [ "${board_count:-0}" -ge 200 ]; then
    board_full=1
    echo "drive: the board listing returned 200 items, its limit; items past it may be missing"
  fi
  return 0
}
board_full=0

# --- the summary ---
title_of() { # title_of <title>: without a leading [Bug] or [Story], at most 80 characters, no pipe
  local t=$1
  t=${t#\[Bug\] }; t=${t#\[Story\] }
  t=${t//|/\\|}
  printf '%.80s' "$t"
}
money() { LC_ALL=C awk -v x="$1" 'BEGIN { printf "%.2f", x }'; }

build_summary() { # build_summary <start|end> <reason>
  local kind=$1 reason=$2 end_s head over prs_ok=0 prc rows="" p=0 m=0 o=0 b=0 s=0 w=0 k sum="0" nocost=0 text n step kk before title after pr state outcome why line rest avail block cut more c rf len used fields ready_from spec_count
  ledger_clock; end_s=$ledger_s
  head="**nightmill driver run** $(ledger_stamp "$start_s") to $(ledger_stamp "$end_s") UTC ($(ledger_duration $((end_s - start_s))))."
  if [ "$kind" = start ]; then head="$head Did not start: $reason."; else head="$head Ended: $reason."; fi
  text="$head"$'\n'
  if [ "$kind" != start ]; then
    : > "$run/after.tsv"; : > "$run/prs.tsv"
    if [ "$steps" -gt 0 ]; then
      if read_board "$run/board-after" >/dev/null 2>&1; then
        cp "$run/board-after.tsv" "$run/after.tsv"; cp "$run/board-after.tsv" "$run/newest.tsv"
      fi
      prc=0
      # a spec pull request closes no issue: its branch and its title name the story (iteration 146 decision 8)
      fields=number,state,closingIssuesReferences
      if [ -n "$(spec_steps)" ]; then fields="$fields,title,headRefName"; fi
      gh_call pr list --repo "$owner/$repo" --state all --limit 100 --json "$fields" > "$run/prs.json" 2> "$run/prs.err" || prc=$?
      if [ "$prc" = 124 ]; then echo "drive: $(tail -n 1 "$run/prs.err" | tr -d '\r')" >&2; fi
      if [ "$prc" = 0 ] \
        && JSON_MODE=flat JSON_FILE="$run/prs.json" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$run/prs.flat" 2>/dev/null; then
        # issue TAB newest pr TAB its state
        LC_ALL=C awk -F '\t' '
          match($1, /^\[[0-9]+\]/) {
            i = substr($1, 2, RLENGTH - 2) + 0; rest = substr($1, RLENGTH + 1)
            if (rest == ".number") num[i] = $3
            else if (rest == ".state") st[i] = $3
            else if (rest ~ /^\.closingIssuesReferences\[[0-9]+\]\.number$/) refs[i] = refs[i] " " $3
            if (i + 1 > n) n = i + 1
          }
          END {
            for (i = 0; i < n; i++) {
              c = split(refs[i], r, " ")
              for (j = 1; j <= c; j++) if (!(r[j] in best) || num[i] + 0 > best[r[j]] + 0) { best[r[j]] = num[i]; bs[r[j]] = st[i] }
            }
            for (x in best) print x "\t" best[x] "\t" bs[x]
          }' "$run/prs.flat" > "$run/prs.tsv"
        prs_ok=1
      fi
    fi
    text="$text"$'\n''| Item | Step | Before | After | Outcome | PR |'$'\n''|---|---|---|---|---|---|'$'\n'
    while IFS=$'\037' read -r n step kk before title; do
      [ -n "$n" ] || continue
      p=$((p + 1))
      after=$(LC_ALL=C awk -F '\t' -v n="$n" '$1 == n { print $3; exit }' "$run/after.tsv")
      [ -n "$after" ] || after="?"
      pr=""; state=""
      if [ "$prs_ok" = 1 ] && [ "$step" != /spec ]; then
        line=$(LC_ALL=C awk -F '\t' -v n="$n" '$1 == n { print $2 "\037" $3; exit }' "$run/prs.tsv")
        if [ -n "$line" ]; then pr=${line%%$'\037'*}; state=${line#*$'\037'}; fi
      fi
      if [ "$step" = /spec ]; then pr=$(spec_pr_of "$n"); pr=${pr% *}; fi
      why="-"
      if [ -f "$run/step-$kk.result" ]; then
        if [ "$step" != "/fix all" ]; then
          rest=$(grep -m 1 '^Stopped:' "$run/step-$kk.result" || true)
          [ -z "$rest" ] || why=$(printf '%.200s' "$rest")
        else
          rest=$(LC_ALL=C awk -F '|' -v n="$n" 'index($0, "| #" n " ") == 1 { c = $6; gsub(/^ +| +$/, "", c); print c; exit }' "$run/step-$kk.result")
          [ -z "$rest" ] || why=$rest
        fi
      fi
      over=$(LC_ALL=C awk -F '\t' -v n="$n" '$1 == n { print $2 "\037" $3; exit }' "$run/outcome.tsv")
      if [ -n "$over" ]; then
        outcome="${over%%$'\037'*}: ${over#*$'\037'}"
        if [ "${over%%$'\037'*}" = blocked ]; then b=$((b + 1)); else s=$((s + 1)); fi
      elif [ "$step" = /spec ] && spec_finished "$(status_of "$run/newest.tsv" "$n")"; then outcome="spec written"; w=$((w + 1))
      elif [ "$state" = MERGED ]; then outcome="merged"; m=$((m + 1))
      elif [ "$state" = OPEN ]; then outcome="pull request open"; o=$((o + 1))
      elif [ "$after" = "$before" ]; then outcome="not started: $why"; s=$((s + 1))
      else outcome="blocked: $why"; b=$((b + 1)); fi
      if [ -n "$pr" ] && { [ "$step" = /spec ] || [ "$state" = MERGED ] || [ "$state" = OPEN ]; }; then pr="#$pr"; else pr="-"; fi
      rows="$rows| #$n $(title_of "$title") | $step | $before | $after | $outcome | $pr |"$'\n'
    done < "$run/tried.tsv"
    # a granted /spec step can write a spec without a spec queue
    spec_count=""; if [ -n "$has_specs" ] || [ "$w" -gt 0 ]; then spec_count=", spec written $w"; fi
    text="$text$rows"$'\n'"Picked $p, merged $m, pull request open $o, blocked $b, not started $s$spec_count."$'\n\n'
    for ((k = 1; k <= steps; k++)); do
      if [ "${step_cost[$k]}" = "?" ]; then nocost=$((nocost + 1)); c="?"; else
        c="\$$(money "${step_cost[$k]}")"; sum=$(LC_ALL=C awk -v a="$sum" -v b="${step_cost[$k]}" 'BEGIN { print a + b }'); fi
      text="$text$k. ${step_prompt[$k]}: exit ${step_rc[$k]}, ${step_dur[$k]}, $c, ${step_turns[$k]} turns."$'\n'
    done
    if [ "$nocost" = 0 ]; then text="${text}Cost: \$$(money "$sum") in all, as Claude Code reports it (total_cost_usd)."$'\n'
    else text="${text}Cost: at least \$$(money "$sum") ($nocost steps without a cost)."$'\n'; fi
    if [ "$steps" -gt 0 ] && [ -n "$sess_line" ]; then text="$text$sess_line"$'\n'; fi
    if [ "$steps" -gt 0 ]; then text="$text$(crashed_line)"$'\n'; fi
    text="$text"$'\n'"$(history_item)"$'\n'
    # with a spec queue the Ready stories are those of the last board: a spec just written is not waiting for /spec
    ready_from="$run/last.tsv"
    if [ -n "$has_specs" ]; then
      ready_from="$run/newest.tsv"
      text="$text"$'\n'"Specs written: $(specs_written)."$'\n'"Waiting for approval: $(specs_waiting)."$'\n'
    fi
    rest=$(LC_ALL=C awk -F '\t' -v r="$st_ready" -v bug=",$lb_bug," -v epic=",$lb_epic," \
      '$2 == "Issue" && $3 == r && index($5, bug) == 0 && index($5, epic) == 0 { printf "%s#%s", (c++ ? ", " : ""), $1 }' "$ready_from" 2>/dev/null)
    if [ -n "$grant_runs" ]; then text="$text"$'\n'"Runs on a grant: $grant_runs."$'\n'; fi
    if [ -n "$rest" ]; then text="$text"$'\n'"Not run by the driver: Ready stories wait for /spec: $rest."$'\n'
    else text="$text"$'\n'"Not run by the driver: none."$'\n'; fi
    rest=$(cat "$run/held-fix.txt" "$run/held-next.txt" 2>/dev/null | LC_ALL=C awk '{ printf "%s%s", (NR > 1 ? "; " : ""), $0 }')
    if [ -n "$rest" ]; then text="${text}Waiting for other issues: $rest."$'\n'; fi
    rest=$(skipped_items "$queue_last" "$run/skipped.tsv")
    if [ -n "$rest" ]; then text="${text}Skipped in the queue: $rest."$'\n'; fi
    if [ "$queue_failed" -gt 0 ]; then text="${text}The queue could not be read in $queue_failed rounds; those picks went by priority."$'\n'; fi
    rest=$(skipped_items "$spec_last" "$run/skipped-specs.tsv")
    if [ -n "$rest" ]; then text="${text}Skipped in the spec queue: $rest."$'\n'; fi
    if [ "$spec_failed" -gt 0 ]; then text="${text}The spec queue could not be read in $spec_failed rounds; no spec was started in them."$'\n'; fi
    text="$text$(retro_line)"$'\n'
    if [ "$board_full" = 1 ]; then text="${text}The board listing returned 200 items, its limit; items past it may be missing."$'\n'; fi
  fi
  text="$text"$'\n'
  if [ -n "$crashed_driver" ]; then text="${text}Crashed driver runs: 1 ($crashed_driver); it posted no end summary."$'\n'; fi
  if [ "$left_reached" = 1 ]; then text="$text$(leftovers_line)"$'\n'; fi
  text="$text$(processes_line)"$'\n'
  more=0
  printf '%s' "$text" > "$run/summary.md"
  for ((k = 1; k <= steps; k++)); do
    rf="$run/step-$k.result"; [ -f "$rf" ] || : > "$rf"
    len=$(wc -c < "$rf" | tr -d ' ')
    if [ "$more" = 1 ]; then
      printf '\n[cut: %s more characters in the run files]\n' "$len" >> "$run/summary.md"
      continue
    fi
    block=$'\n'"<details><summary>Final message of ${step_prompt[$k]}</summary>"$'\n\n'
    used=$(wc -c < "$run/summary.md" | tr -d ' ')
    avail=$((60000 - used - $(printf '%s' "$block" | wc -c) - 16 - 64 * (steps - k)))
    if [ "$len" -le "$avail" ]; then
      { printf '%s' "$block"; cat "$rf"; printf '\n\n</details>\n'; } >> "$run/summary.md"
    else
      cut=$((avail - 80)); [ "$cut" -ge 0 ] || cut=0
      { printf '%s' "$block"; head -c "$cut" "$rf"; printf '\n[cut: %s more characters in the run files]\n\n</details>\n' "$((len - cut))"; } >> "$run/summary.md"
      more=1
    fi
  done
}

# spec_steps: the stories with a /spec step in this run, one per line in the order of the steps (iteration 146 decision 8)
spec_steps() { LC_ALL=C awk 'BEGIN { FS = "\037" } $2 == "/spec" && $3 > 0 { print $1 }' "$run/tried.tsv"; }
# spec_pr_of <n>: "<number> <state>" of the newest pull request in prs.flat with the spec of story n: its branch starts with
# git.specPrefix and its title has (#n); "" without one
spec_pr_of() {
  SPEC_PREFIX=$spec_prefix LC_ALL=C awk -F '\t' -v n="$1" '
    match($1, /^\[[0-9]+\]/) {
      i = substr($1, 2, RLENGTH - 2); rest = substr($1, RLENGTH + 1)
      if (rest == ".number") num[i] = $3
      else if (rest == ".state") st[i] = $3
      else if (rest == ".title") title[i] = $3
      else if (rest == ".headRefName") head[i] = $3
    }
    END {
      for (i in num) if (index(head[i], ENVIRON["SPEC_PREFIX"]) == 1 && index(title[i], "(#" n ")") > 0 && num[i] + 0 > best) { best = num[i] + 0; state = st[i] }
      if (best) print best " " tolower(state)
    }' "$run/prs.flat" 2>/dev/null
}
# specs_written: "#<n> (PR #<pr>, <state>), ..." of every story with a /spec step in this run whose spec is written on the
# last board that was read, or none
specs_written() {
  local n pr list=""
  for n in $(spec_steps); do
    spec_finished "$(status_of "$run/newest.tsv" "$n")" || continue
    pr=$(spec_pr_of "$n")
    if [ -n "$pr" ]; then pr="PR #${pr% *}, ${pr#* }"; else pr="pull request not found"; fi
    list="$list${list:+, }#$n ($pr)"
  done
  printf '%s' "${list:-none}"
}
# specs_waiting: "#<n>, ..." of every story at Spec review on the last board that was read, in ascending order, or none
specs_waiting() {
  local list
  list=$(LC_ALL=C awk -F '\t' -v r="$st_specreview" -v bug=",$lb_bug," -v epic=",$lb_epic," \
    '$2 == "Issue" && $3 == r && index($5, bug) == 0 && index($5, epic) == 0 { print $1 }' "$run/newest.tsv" |
    sort -n | LC_ALL=C awk '{ printf "%s#%s", (NR > 1 ? ", " : ""), $1 }')
  printf '%s' "${list:-none}"
}

# history_item: the history of this run (iteration 54 decision 9), computed by history.sh of this folder into the run
# files; the block is history.txt as printed but for the two notes that name a local path or the text of another program
history_item() {
  local stamp hrc=0 first
  stamp=$(ledger_stamp "$start_s")
  (cd "$main" && bash "$here/history.sh" --run "$stamp") > "$run/history.txt" 2> "$run/history.err" || hrc=$?
  if [ "$hrc" != 0 ]; then
    first=$(sed -n 1p "$run/history.err" | tr -d '\r')
    case "$first" in "history: skipped "*" malformed lines of "*) first=${first%% of *} ;; esac
    printf 'History: not computed: %s.\n' "${first:-history.sh exited with $hrc}"
    return 0
  fi
  printf 'History of this run (scripts/history.sh --run %s):\n\n```text\n' "$stamp"
  LC_ALL=C awk '
    index($0, "note: no record yet: ") == 1 { print "note: no record yet"; next }
    index($0, "note: the board was not read: ") == 1 { print "note: the board was not read (the reason is in history.txt in the run files)"; next }
    { print }' "$run/history.txt"
  printf '```\n'
}

# retro_line: the Retrospective line of an end summary (iteration 100, docs/specs/iteration-100-retrospective.md
# decision 7): the line of retro.sh, run from the main checkout. The driver never runs a retrospective.
retro_line() {
  local rc=0 l why
  (cd "$main" && bash "$here/retro.sh") > "$run/retro.txt" 2> "$run/retro.err" || rc=$?
  l=$(sed -n 1p "$run/retro.txt" | tr -d '\r')
  case "$rc" in
    3) printf 'Retrospective: %s. The driver does not run it; /nightmill:retro runs it in a session with the maintainer.\n' "${l#retro: }" ;;
    0) printf 'Retrospective: %s.\n' "${l#retro: }" ;;
    *) why=$(sed -n 's/^retro: cannot check: //p' "$run/retro.err" | head -n 1 | tr -d '\r')
       [ -n "$why" ] || why=$(sed -n 1p "$run/retro.err" | tr -d '\r')
       printf 'Retrospective: not checked: %s.\n' "${why:-retro.sh exited with $rc}" ;;
  esac
}

# crashed_line: the runs that crashed, by how their run line in the ledger ended (iteration 136 decisions 9 and 10)
crashed_line() {
  local k c=0 list=""
  for ((k = 1; k <= steps; k++)); do
    case "${step_ended[$k]}" in
      "exit "*|no-result) c=$((c + 1)); list="$list${list:+; }$k. ${step_prompt[$k]}: ${step_ended[$k]}" ;;
    esac
  done
  if [ "$c" = 0 ]; then echo "Crashed runs: none."; else echo "Crashed runs: $c of $steps ($list)."; fi
}

# leftovers_line: what the start reconciled (iteration 136 decision 10)
leftovers_line() {
  printf 'Leftovers at the start: slots freed %s%s; items labelled blocked %s%s.' \
    "$left_freed" "${left_freed_list:+ ($left_freed_list)}" "$left_stuck" "${left_stuck_list:+ ($left_stuck_list)}"
  [ -z "$left_unchecked" ] || printf ' Not checked: %s.' "$left_unchecked"
  echo
}

processes_line() {
  if [ -n "$not_ended" ]; then
    echo "Processes:$(printf '%s' "$not_ended" | sed 's/ *$//') could not be ended."
  elif [ "$left_total" -gt 0 ]; then
    echo "Processes: $left_total left behind by a step were ended; none left running."
  else
    echo "Processes: none left running."
  fi
}

# find_companion_python: the first Python 3.9 or later with sqlite3 in companion_py, which stays empty without one
find_companion_python() {
  local p
  [ "$companion_looked" = 0 ] || return 0
  for p in python3 python "py -3"; do
    # shellcheck disable=SC2086
    if $p -c 'import sys, sqlite3; sys.exit(0 if sys.version_info[:2] >= (3, 9) else 1)' < /dev/null > /dev/null 2>&1; then
      # shellcheck disable=SC2206
      companion_py=($p)
      break
    fi
  done
  companion_looked=1  # last, so that a look a signal cut short is made again
}
# companion_sync: one sync of the optional companion for the last step, when its database exists and that step had none
# yet (iteration 140 decision 10); whatever goes wrong is one line on standard error. The sync runs in the background
# and is waited for, so a signal does not have to wait for its end: on_signal ends it and finish runs it again.
companion_sync() {
  local out="$run/sync-$steps.txt" rc=0 why=""
  [ "$sync_due" = 1 ] || return 0
  if [ ! -f "$companion_db" ]; then sync_due=0; return 0; fi
  find_companion_python
  if [ "${#companion_py[@]}" = 0 ]; then
    why="no Python 3.9 or later with sqlite3 was found"
  else
    (cd "$main" && exec "${companion_py[@]}" "$(dirname "$here")/companion" sync) < /dev/null > "$out" 2>&1 &
    sync_pid=$!
    wait "$sync_pid" || rc=$?
    sync_pid=""
    if [ "$rc" != 0 ]; then
      # the first part that failed or waits, else the last line (the reason of a sync that did not start)
      why=$(tr -d '\r' < "$out" | LC_ALL=C awk '
        /^(local|board): (failed|waiting): / { part = $0; exit }
        NF { last = $0 }
        END { sub(/^sync: /, "", last); print (part != "" ? part : last) }')
      [ -n "$why" ] || why="exit $rc"
    fi
  fi
  sync_due=0
  [ -z "$why" ] || echo "drive: the companion was not synced: $why" >&2
}

# finish <start|end> <reason> <exit code>: the summary, printed and posted; the sync a signal left due; the exit
finish() {
  local kind=$1 reason=$2 code=$3 err
  build_summary "$kind" "$reason"
  cat "$run/summary.md"
  echo
  if [ -z "$summary_issue" ]; then
    echo "drive: summary not posted: unattended.summaryIssue is not set"
  else
    gh_auth
    if [ "$gh_ok" != yes ]; then
      echo "drive: summary not posted: ${gh_late:-gh is not signed in}"
      [ "$code" != 0 ] || code=1
    elif gh_call issue comment "$summary_issue" --repo "$owner/$repo" --body-file "$run/summary.md" > "$run/comment.out" 2> "$run/comment.err"; then
      echo "drive: summary posted to #$summary_issue"
    else
      err=$(one_line "$run/comment.err")
      echo "drive: summary not posted: ${err:-gh issue comment failed}"
      [ "$code" != 0 ] || code=1
    fi
  fi
  if [ -n "$not_ended" ]; then code=1; fi
  echo "drive: run files in $run"
  companion_sync
  exit "$code"
}
cannot() { echo "drive: cannot start: $1" >&2; finish start "$1" 1; }
# ended <reason> <code>: a stop before a later step (or at a reason of the loop)
ended() { echo "drive: ended: $1"; finish end "$1" "$2"; }
# stop_at <reason> <code if a step ran>: before the first step a slot, room or board stop is "cannot start"
stop_at() { if [ "$steps" = 0 ]; then cannot "$1"; else ended "$1" "$2"; fi; }

on_signal() {
  local sig=$1
  [ "$cleaning" = 0 ] || return 0
  cleaning=1
  trap '' INT TERM
  if [ -n "$sync_pid" ]; then
    kill "$sync_pid" 2>/dev/null || true
    wait "$sync_pid" 2>/dev/null || true
  fi
  if [ -n "$step_pg" ]; then
    end_group "$step_pg"
    step_rc[$steps]="stopped"
    ledger_clock; step_dur[$steps]=$(ledger_duration $((ledger_s - step_t0)))
    step_pg=""
    run_line "$steps" signal "$step_issues" "" "" ""
    tok_usage=""; tok_models=""; tok_note=""
    token_lines "$steps" "$step_issues"
    after_grant "$step_issues"
  fi
  echo "drive: ended: stopped by SIG$sig"
  build_code=130; [ "$sig" = TERM ] && build_code=143
  finish end "stopped by SIG$sig" "$build_code"
}
trap 'on_signal INT' INT
trap 'on_signal TERM' TERM

# --- start checks ---
take_lock() {
  ( set -C; printf '%s\n%s\n' "$$" "$(ledger_stamp "$start_s")" > "$lock" ) 2>/dev/null
}
if ! take_lock; then
  lpid=$(sed -n 1p "$lock" 2>/dev/null | tr -d '\r '); lstamp=$(sed -n 2p "$lock" 2>/dev/null | tr -d '\r')
  if [[ "$lpid" =~ ^[0-9]+$ ]] && ps -p "$lpid" >/dev/null 2>&1; then
    cannot "another driver runs for this repository (pid $lpid, since ${lstamp:-?})"
  fi
  rm -f "$lock"
  echo "drive: removed a stale lock of pid ${lpid:-?}"
  [[ "$lpid" =~ ^[0-9]+$ ]] || lpid="?"
  [[ "$lstamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || lstamp="?"
  crashed_driver="started $lstamp, pid $lpid"
  take_lock || cannot "another driver runs for this repository (the lock $lock could not be taken)"
fi
own_lock=1

if [ -e "$stopfile" ]; then cannot "the kill switch is set (.git/nightmill-stop)"; fi
gh_auth
if [ "$gh_ok" != yes ]; then
  if [ -n "$gh_late" ]; then cannot "$gh_late"; else cannot "gh is not signed in: $gh_why"; fi
fi
command -v claude >/dev/null 2>&1 || cannot "claude is not on the PATH"
if ! git -C "$main" fetch origin > "$run/fetch.out" 2> "$run/fetch.err"; then cannot "git fetch origin failed: $(one_line "$run/fetch.err")"; fi

clean_main() {
  local b
  b=$(git -C "$main" symbolic-ref -q --short HEAD 2>/dev/null) || return 1
  [ "$b" = "$base" ] || return 1
  [ -z "$(git -C "$main" status --porcelain --untracked-files=all 2>/dev/null)" ] || return 1
  return 0
}
clean_main || cannot "the main checkout is not on $base with a clean tree"

# gate [--issue <n>]: scripts/gate.sh in the main checkout (iteration 53 decision 3); gate_rc, and gate_reason: its line
# without "gate: " (exit 1, 3, 4) or without "gate: cannot check: " (exit 2 and any other code)
gate() {
  local line
  gate_rc=0
  (cd "$main" && env -u NIGHTMILL_RUN_STARTED -u NIGHTMILL_ISSUES_LEFT -u NIGHTMILL_RUN bash "$here/gate.sh" "$@") > "$run/gate.out" 2> "$run/gate.err" || gate_rc=$?
  gate_reason=""
  case "$gate_rc" in
    0) return 0 ;;
    1|4) line=$(grep -m 1 '^gate: paused: ' "$run/gate.out" || true); gate_reason=${line#gate: } ;;
    3) line=$(grep -m 1 '^gate: limit: ' "$run/gate.out" || true); gate_reason=${line#gate: } ;;
    *) line=$(grep -m 1 '^gate: cannot check: ' "$run/gate.err" || true); gate_reason=${line#gate: cannot check: } ;;
  esac
  [ -n "$gate_reason" ] || gate_reason=$(cat "$run/gate.out" "$run/gate.err" | tr '\r\n' '  ' | sed -e 's/  */ /g' -e 's/^ //' -e 's/ $//')
  [ -n "$gate_reason" ] || gate_reason="gate.sh exited $gate_rc"
}
# gate_stop: the end of the run for a gate exit of 1 or 2 (or a gate that could not run)
gate_stop() {
  if [ "$gate_rc" = 1 ]; then stop_at "$gate_reason" 0; fi
  stop_at "the gate could not check the pause and the limits: $gate_reason" 1
}

# before_step: the kill switch, the time limit, the pause flag and the limits, the issue count, the clean main
# checkout (iteration 52 decision 3 step 1, iteration 53 decision 8)
before_step() {
  if [ -e "$stopfile" ]; then stop_at "the kill switch is set (.git/nightmill-stop)" 0; fi
  ledger_clock
  if [ $((ledger_s - start_s)) -ge $((max_minutes * 60)) ]; then stop_at "the time limit of $max_minutes minutes (unattended.maxMinutes) is reached" 0; fi
  gate
  case "$gate_rc" in 0) ;; *) gate_stop ;; esac
  if [ "$started" -ge "$lim_issues" ]; then stop_at "the issue limit of $lim_issues per run (limits.issuesPerRun) is reached" 0; fi
  clean_main || stop_at "the main checkout is not on $base with a clean tree" 0
}

# run_line <k> <ended> <issues> <duration> <cost> <turns>: the run line of step k in the ledger (decision 7)
run_line() {
  local err
  mkdir -p "$(dirname "$ledger")" 2>/dev/null || true
  ledger_clock
  run_stamp=$(ledger_stamp "$ledger_s")
  step_ended[$1]=$2
  event_append run --slots "$(dirname "$ledger")" --run "$(step_run "$1")" --stamp "$run_stamp" \
    "driver=$(ledger_stamp "$start_s")" "step=$1" "prompt=${step_prompt[$1]}" "issues=$3" "ended=$2" \
    "from=$(ledger_stamp "$step_t0")" "duration=$4" "cost=$5" "turns=$6" ||
    echo "drive: the run ledger was not written ($EVENT_WHY)" >&2
}
# step_run <k>: the run id of step k (iteration 157 decision 4): drive-<the driver run's start stamp>-<k>
step_run() { printf 'drive-%s-%s' "$(ledger_stamp "$start_s")" "$1"; }

# token_read: the tokens the loaded result reports (iteration 107 decision 3), from JSON_FLAT into tok_usage,
# tok_models and tok_note; a value is kept only when it is a JSON number of 1 to 15 digits
token_read() {
  local out kind rest
  out=$(printf '%s\n' "$JSON_FLAT" | LC_ALL=C awk -F '\t' '
    function whole(v) { return (v ~ /^[0-9]+$/ && length(v) <= 15) ? v : "" }
    $2 == "number" && $1 == "usage.input_tokens" { u[1] = whole($3); next }
    $2 == "number" && $1 == "usage.output_tokens" { u[2] = whole($3); next }
    $2 == "number" && $1 == "usage.cache_read_input_tokens" { u[3] = whole($3); next }
    $2 == "number" && $1 == "usage.cache_creation_input_tokens" { u[4] = whole($3); next }
    $2 == "number" && index($1, "modelUsage.") == 1 {
      p = substr($1, 12); f = 0
      if (p ~ /\.inputTokens$/) { f = 1; s = 12 }
      else if (p ~ /\.outputTokens$/) { f = 2; s = 13 }
      else if (p ~ /\.cacheReadInputTokens$/) { f = 3; s = 21 }
      else if (p ~ /\.cacheCreationInputTokens$/) { f = 4; s = 25 }
      if (!f) next
      name = substr(p, 1, length(p) - s)
      if (!(name in idx)) { idx[name] = ++n; nm[n] = name }
      v[idx[name], f] = whole($3)
    }
    END {
      S = "\037"
      print "u" S u[1] S u[2] S u[3] S u[4]
      w = 0
      for (i = 1; i <= n; i++) {
        name = nm[i]
        if ((v[i, 1] v[i, 2] v[i, 3] v[i, 4]) == "") continue
        if (index(name, "\\") > 0) { clean = ""; e = 1 }
        else { clean = name; gsub(/[\001-\037\177]/, "", clean); e = 0; if (clean == "") continue }
        if (w == 20) { print "x" S "more"; break }
        w++
        if (e) esc = 1
        print "m" S clean S v[i, 1] S v[i, 2] S v[i, 3] S v[i, 4]
      }
      if (esc) print "x" S "escaped"
    }' 2>/dev/null) || return 0
  while IFS=$'\037' read -r kind rest; do
    case "$kind" in
      u) tok_usage=$rest ;;
      m) tok_models="$tok_models$rest"$'\n' ;;
      x) tok_note="$tok_note $rest" ;;
    esac
  done <<<"$out"
  return 0
}

# token_lines <k> <issues>: the tokens lines of step k after its run line (iteration 107 decisions 2 and 10): one of
# source usage, then one of source model per model row; stops at the first failed write; always returns 0
token_lines() {
  local k=$1 iss=$2 drv err="" u1="" u2="" u3="" u4="" name m1 m2 m3 m4 ev
  drv=$(ledger_stamp "$start_s")
  case "$tok_note" in *more*) echo "drive: step $k reported more than 20 models; the first 20 are recorded" >&2 ;; esac
  case "$tok_note" in *escaped*) echo "drive: step $k reported a model name with a backslash, tab or line break; it is recorded without its name" >&2 ;; esac
  [ -z "$tok_usage" ] || IFS=$'\037' read -r u1 u2 u3 u4 <<<"$tok_usage"
  ev=(--slots "$(dirname "$ledger")" --run "$(step_run "$k")" --stamp "$run_stamp" "driver=$drv" "step=$k" "issues=$iss")
  event_append tokens "${ev[@]}" source=usage "input=$u1" "output=$u2" "cacheRead=$u3" "cacheWrite=$u4" || err=$EVENT_WHY
  if [ -z "$err" ] && [ -n "$tok_models" ]; then
    while IFS=$'\037' read -r name m1 m2 m3 m4; do
      [ -n "$name$m1$m2$m3$m4" ] || continue
      event_append tokens "${ev[@]}" source=model "model=$name" "input=$m1" "output=$m2" "cacheRead=$m3" "cacheWrite=$m4" ||
        { err=$EVENT_WHY; break; }
    done <<<"$tok_models"
  fi
  [ -z "$err" ] || echo "drive: the token record was not written ($err)" >&2
  return 0
}

# status_of <board tsv> <number>: the item's status on that board read ("" when it is not there)
status_of() { LC_ALL=C awk -F '\t' -v n="$2" '$1 == n { print $3; exit }' "$1" 2>/dev/null; }
# story_status_of <board tsv> <number>: the same for a story only: "" for a bug or an epic too
story_status_of() {
  LC_ALL=C awk -F '\t' -v n="$2" -v bug=",$lb_bug," -v epic=",$lb_epic," \
    '$1 == n { if ($2 == "Issue" && index($5, bug) == 0 && index($5, epic) == 0) print $3; exit }' "$1" 2>/dev/null
}

# spec_finished <status>: 0 when a story at this status has its spec: Spec review or a later status (iteration 146 decision 7)
spec_finished() {
  case "$1" in "$st_specreview"|"$st_approved"|"$st_progress"|"$st_review"|"$st_done") return 0 ;; *) return 1 ;; esac
}

# read_login: the login the driver runs as in agent_login ("" when it could not be read), one gh call per driver run
read_login() {
  [ "$login_read" = 0 ] || return 0
  login_read=1
  agent_login=$(gh_call api user -q .login 2> "$run/user.err") || login_rc=$?
  if [ "$login_rc" = 0 ]; then agent_login=$(printf '%s' "$agent_login" | tr -d '\r\n '); else agent_login=""; fi
  if [ "$login_rc" = 124 ]; then echo "drive: $(tail -n 1 "$run/user.err" | tr -d '\r')" >&2; fi
}
# label_blocked <n>: the label blocked; when it cannot be added, one line on standard output and return 1
label_blocked() {
  (cd "$main" && gh_call issue edit "$1" --add-label blocked) > "$run/label-$1.out" 2> "$run/label-$1.err" && return 0
  echo "The label blocked could not be added: $(head -n 1 "$run/label-$1.err"); /init creates it."
  return 1
}

# record_stop <n> <word> <reason> [<start of the step>]: the stop line of issue n (iteration 148 decision 2), only with the
# companion's database and never for an issue with an open grant, which a new stop would make lapse
record_stop() {
  [ -f "$companion_db" ] || return 0
  grant_read "$ledger" "$1"
  [ "$GRANT_STATE" != open ] || return 0
  mkdir -p "$(dirname "$ledger")" 2>/dev/null || true
  GRANT_RUN=""; [ "$steps" = 0 ] || GRANT_RUN=$(step_run "$steps")
  grant_append "$ledger" stop "${4-}" "" "$2" "$(printf '%s' "$3" | grant_text)" "$1" ||
    echo "drive: the stop of #$1 was not recorded ($GRANT_WHY)" >&2
  GRANT_RUN=""
}
# after_grant <n>: after the run line of a step whose issue had an open grant (decision 10): when the session's claim used
# it, the step goes into the summary, and a run that crashed after that gets a stop line with the word of the old stop
after_grant() {
  [ -n "$step_grant" ] || return 0
  grant_read "$ledger" "$1"
  if [ "$GRANT_STATE" != open ] && [ "$GRANT_AT" = "$step_grant" ]; then
    grant_runs="$grant_runs${grant_runs:+, }#$1 (granted by $GRANT_WHO at $GRANT_AT)"
    case "$GRANT_WORD" in fix-rounds|check-rounds) step_rounds=$GRANT_WORD ;; esac
    [ -z "$GRANT_CRASH" ] || record_stop "$1" "$GRANT_WORD" "the granted run ended with $GRANT_CRASH" "$(ledger_stamp "$step_t0")"
  fi
  step_grant=""
}

# breach <n> <reason> <status> <work> [<start of the step>]: iteration 53 decision 9 by the driver: one comment, the label
# blocked, no status; and the stop line of iteration 148, in a step that used up a grant for a round with that grant's word
breach() {
  local n=$1 reason=$2 status=$3 work=$4 key found=0 vrc word
  key=$(printf '%s\n' "$reason" | grep -o 'limits\.[A-Za-z.]*[A-Za-z]' | tail -n 1 || true)
  case "$key" in *minutesPerIssue) word=minutes ;; *turnsPerRole*) word=turns ;; *) word=cost ;; esac
  # the fifth argument is given for the step that just ended, never for an issue the gate refused before its step
  if [ -n "${5-}" ] && [ -n "$step_rounds" ]; then word=$step_rounds; fi
  record_stop "$n" "$word" "$reason" "${5-}"
  read_login
  vrc=1
  if [ -n "$agent_login" ]; then
    vrc=0
    gh_call issue view "$n" --repo "$owner/$repo" --json comments > "$run/view-$n.json" 2> "$run/view-$n.err" || vrc=$?
    if [ "$vrc" = 124 ]; then echo "drive: $(tail -n 1 "$run/view-$n.err" | tr -d '\r')" >&2; fi
  fi
  if [ "$vrc" = 0 ] \
    && JSON_MODE=flat JSON_FILE="$run/view-$n.json" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$run/view-$n.flat" 2>/dev/null; then
    if LC_ALL=C awk -F '\t' -v who="$agent_login" -v key="$key" '
      match($1, /^comments\[[0-9]+\]/) {
        i = substr($1, 11, RLENGTH - 11); rest = substr($1, RLENGTH + 1)
        if (rest == ".author.login") a[i] = $3
        else if (rest == ".body") b[i] = $3
      }
      END {
        for (i in a) if (a[i] == who && index(b[i], "Stopped by a limit: ") == 1 && (key == "" || index(b[i], key) > 0)) exit 0
        exit 1
      }' "$run/view-$n.flat"; then found=1; fi
  fi
  if [ "$found" = 0 ]; then
    printf 'Stopped by a limit: %s. Labelled blocked; the board status (%s) and the work (%s) are left as they are for the maintainer.\n' \
      "$reason" "$status" "$work" > "$run/breach-$n.md"
    if ! gh_call issue comment "$n" --repo "$owner/$repo" --body-file "$run/breach-$n.md" > "$run/breach-$n.out" 2> "$run/breach-$n.err"; then
      echo "drive: the comment on #$n could not be posted: $(one_line "$run/breach-$n.err")" >&2
    fi
  fi
  label_blocked "$n" || true
  echo "drive: #$n: Stopped: limit: $reason. Labelled blocked."
}

# reap_slots: slot.sh --reap, its lines in reap.out; a failure is a note
reap_slots() {
  if ! (cd "$main" && bash "$here/slot.sh" --reap) > "$run/reap.out" 2> "$run/reap.err"; then
    echo "drive: slot --reap failed: $(one_line "$run/reap.err")" >&2
  fi
}

# --- the leftovers of an earlier run (iteration 136 decisions 5 to 8) ---
# slot_where <n>: who works on item n by the busy slots of slots.tsv: "busy" when a slot that is neither stalled nor a dead
# take names it, or when none names it and a busy slot names no issue; the where text of its lowest slot when all of its
# slots are stalled or dead; "" when no slot can hold it
slot_where() {
  LC_ALL=C awk -F '\t' -v n="$1" -v m="$stalled_min" '
    $2 != "busy" { next }
    $11 == "" { unnamed = 1; next }
    $11 != n { next }
    $6 == "stalled" { if (w == "") w = "slot " $1 " (branch " $3 ") has had no report for " m " minutes or more"; next }
    $9 == "take-died" { if (w == "") w = "the take of slot " $1 " (branch " $3 ") died"; next }
    { live = 1 }
    END { if (live || (w == "" && unnamed)) print "busy"; else print w }' "$run/slots.tsv"
}
# has_pr <n>: an open or merged pull request closes item n or has (#n) in its title, the branches of specs left out
has_pr() {
  SPEC_PREFIX=$spec_prefix LC_ALL=C awk -F '\t' -v n="$1" '
    match($1, /^\[[0-9]+\]/) {
      i = substr($1, 2, RLENGTH - 2); rest = substr($1, RLENGTH + 1)
      if (rest == ".state") st[i] = $3
      else if (rest == ".headRefName") head[i] = $3
      else if (rest == ".title") { if (index($3, "(#" n ")") > 0) hit[i] = 1 }
      else if (rest ~ /^\.closingIssuesReferences\[[0-9]+\]\.number$/ && $3 == n) hit[i] = 1
    }
    END {
      for (i in hit) if ((st[i] == "OPEN" || st[i] == "MERGED") && index(head[i], ENVIRON["SPEC_PREFIX"]) != 1) exit 0
      exit 1
    }' "$run/left-prs.flat"
}
# not_judged <n> <why>: the item stays as it is; a note, and its number in the summary
not_judged() {
  echo "drive: #$1 was not checked for a leftover: $2" >&2
  left_unchecked="$left_unchecked${left_unchecked:+, }#$1"
}
# judge_item <n>: the label and one comment when nobody works on item n (decisions 7 and 8)
judge_item() {
  local n=$1 where who updated f="$run/left-$1"
  where=$(slot_where "$n")
  [ "$where" != busy ] || return 0
  if has_pr "$n"; then return 0; fi
  if ! gh_call issue view "$n" --repo "$owner/$repo" --json assignees,updatedAt > "$f.json" 2> "$f.err"; then
    not_judged "$n" "$(one_line "$f.err")"; return 0
  fi
  if ! JSON_MODE=flat JSON_FILE="$f.json" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$f.flat" 2> "$f.err"; then
    not_judged "$n" "gh issue view gave no valid JSON"; return 0
  fi
  who=$(LC_ALL=C awk -F '\t' '$1 ~ /^assignees\[[0-9]+\]\.login$/ { printf "%s%s", (c++ ? "," : ""), $3 }' "$f.flat")
  [ "$who" = "$agent_login" ] || return 0
  if [ -z "$where" ]; then
    updated=$(LC_ALL=C awk -F '\t' '$1 == "updatedAt" { print $3; exit }' "$f.flat")
    if ! [[ "$updated" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2} ]]; then
      not_judged "$n" "gh issue view gave no time of the last update"; return 0
    fi
    ledger_clock
    [ $((ledger_s - $(ledger_epoch "$updated"))) -ge $((stalled_min * 60)) ] || return 0
    where="no slot works on it"
  fi
  # the pause of its epic: exit 4; a breached limit (exit 3) is checked after the pause, so the epic is not paused
  gate --issue "$n"
  case "$gate_rc" in 0|3) ;; 4) return 0 ;; *) not_judged "$n" "$gate_reason"; return 0 ;; esac
  label_blocked "$n" || return 0
  left_stuck=$((left_stuck + 1)); left_stuck_list="$left_stuck_list${left_stuck_list:+, }#$n"
  printf 'Left by an earlier run: this issue is at %s with no pull request, and %s. Labelled blocked; the board status and the work are left as they are for the maintainer.\n' \
    "$st_progress" "$where" > "$f.md"
  if ! gh_call issue comment "$n" --repo "$owner/$repo" --body-file "$f.md" > "$f.out" 2> "$f.err"; then
    echo "drive: the comment on #$n could not be posted: $(one_line "$f.err")" >&2
  fi
  echo "drive: #$n: left by an earlier run. Labelled blocked."
  # its stop line (iteration 148 decision 2): none when the issue is stopped already or its grant is open
  grant_read "$ledger" "$n"
  if [ -n "$STOP_NOW" ]; then return 0; fi
  if [ "$GRANT_STATE" = in-use ] || [ -n "$GRANT_CRASH" ]; then record_stop "$n" "$GRANT_WORD" "the granted run ended without a report"
  else record_stop "$n" other "left by an earlier run"; fi
}
# reconcile <board tsv>: once per driver run; nothing here ends the run or changes its exit code
reconcile() {
  local items n
  left_reached=1
  : > "$run/slots.tsv"
  if [ "$has_slots" = 1 ]; then
    reap_slots
    sed -n 's/^Slot [0-9][0-9]* is free .*/drive: &/p' "$run/reap.out"
    left_freed=$(grep -c '^Slot [0-9][0-9]* is free ' "$run/reap.out" || true)
    left_freed_list=$(sed -n 's/^Slot \([0-9][0-9]*\) is free (was \(.*\), PR #[0-9]*).*/\1: \2/p' "$run/reap.out" |
      LC_ALL=C awk '{ printf "%s%s", (NR > 1 ? ", " : ""), $0 }')
  fi
  items=$(ST=$st_progress EPIC=",$lb_epic," LC_ALL=C awk -F '\t' '
    $2 == "Issue" && $3 == ENVIRON["ST"] && index($5, ENVIRON["EPIC"]) == 0 && index($5, ",blocked,") == 0 { print $1 }' "$1")
  [ -n "$items" ] || return 0
  if [ "$has_slots" = 1 ] && ! (cd "$main" && bash "$here/slot.sh" --status --porcelain) > "$run/slots.tsv" 2> "$run/slots.err"; then
    echo "drive: slot --status failed: $(one_line "$run/slots.err")" >&2
    left_unchecked="the slots"; return 0
  fi
  if ! gh_call pr list --repo "$owner/$repo" --state all --limit 100 --json number,state,title,headRefName,closingIssuesReferences > "$run/left-prs.json" 2> "$run/left-prs.err"; then
    echo "drive: gh pr list failed: $(one_line "$run/left-prs.err")" >&2
    left_unchecked="the pull requests"; return 0
  fi
  if ! JSON_MODE=flat JSON_FILE="$run/left-prs.json" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" > "$run/left-prs.flat" 2> "$run/left-prs.err"; then
    echo "drive: gh pr list gave no valid JSON" >&2
    left_unchecked="the pull requests"; return 0
  fi
  read_login
  if [ -z "$agent_login" ]; then
    [ "$login_rc" = 124 ] || echo "drive: gh api user gave no login: $(one_line "$run/user.err")" >&2
    left_unchecked="the login"; return 0
  fi
  for n in $items; do judge_item "$n"; done
}

# slot_room [<n>]: a free slot (with worktrees) and room on the machine, before a step; a busy slot that names issue n counts
# as free (a granted run, iteration 148 decision 10)
slot_room() {
  local since="" rc line busy
  if [ "$has_slots" = 1 ]; then
    reap_slots
    if ! (cd "$main" && bash "$here/slot.sh" --status --porcelain) > "$run/slots.tsv" 2> "$run/slots.err"; then
      echo "drive: slot --status failed: $(one_line "$run/slots.err")" >&2
    elif ! LC_ALL=C awk -F '\t' -v n="${1-}" '$2 == "free" || (n != "" && $2 == "busy" && $11 == n) { f = 1 } END { exit !f }' "$run/slots.tsv"; then
      busy=$(LC_ALL=C awk -F '\t' '$2 == "busy" { printf "%s%s: %s", (c++ ? ", " : ""), $1, $3 } END { printf "\t%d", c }' "$run/slots.tsv")
      stop_at "no free slot: all ${busy##*$'\t'} slots are busy (${busy%$'\t'*})" 0
    fi
  fi
  while :; do
    rc=0
    if [ -z "$since" ]; then (cd "$main" && bash "$here/room.sh") > "$run/room.out" 2> "$run/room.err" || rc=$?
    else (cd "$main" && bash "$here/room.sh" --since "$since") > "$run/room.out" 2> "$run/room.err" || rc=$?; fi
    case "$rc" in
      0) return 0 ;;
      1)
        grep '^room: waiting' "$run/room.out" | sed 's/^/drive: /' || true
        since=$(sed -n 's/^room: call again with --since \([0-9][0-9]*\).*/\1/p' "$run/room.out" | head -n 1)
        [ -n "$since" ] || { echo "drive: room: no --since value; the step starts" >&2; return 0; } ;;
      3)
        line=$(grep -m 1 '^room: gave up' "$run/room.out" || tail -n 1 "$run/room.out")
        stop_at "no room on this machine: ${line#room: }" 0 ;;
      *)
        echo "drive: room: not checked ($(one_line "$run/room.err")); the step starts" >&2
        return 0 ;;
    esac
  done
}

# refs_before <k>: every commit a local or remote-tracking branch points at before run k, each as an exclusion for
# commit_made; a failure leaves no file
refs_before() {
  git -C "$main" for-each-ref --format='^%(objectname)' refs/heads refs/remotes > "$run/refs-$1.txt" 2> "$run/refs-$1.err" ||
    rm -f "$run/refs-$1.txt"
}
# commit_made <k>: 0 when a local branch has a commit that no branch had before run k and that is not on the base branch of
# origin, 1 when none has, 2 when git could not say (iteration 136 decision 2)
commit_made() {
  local n
  [ -f "$run/refs-$1.txt" ] || return 2
  n=$(git -C "$main" rev-list --count --branches "^refs/remotes/origin/$base" --stdin < "$run/refs-$1.txt" 2>> "$run/refs-$1.err") || return 2
  [[ "$n" =~ ^[0-9]+$ ]] || return 2
  [ "$n" -gt 0 ]
}

# run_step <prompt> <issues> <T> <B> <k of the limits> [1 when the issue is queued]: one headless step in the main
# checkout, as its own process group; then a queued issue whose status changed leaves the queue and a story whose spec is
# written the spec queue, its run line, the breach of every item it left undone when a limit inside it ended it, and the stop after
# unattended.maxRunsWithoutProgress runs in a row without progress (iteration 136 decisions 3 and 4)
run_step() {
  local prompt=$1 k rc left how="" sub="" dur="" cst="" trn="" changed="" n before now limit_kind="" reason iserr="" refused board_read=0 made=0
  step_issues=$2; step_rounds=""
  steps=$((steps + 1)); k=$steps
  step_prompt[$k]=$prompt; step_rc[$k]="?"; step_cost[$k]="?"; step_turns[$k]="?"; step_dur[$k]="0s"; step_ended[$k]=""
  tok_usage=""; tok_models=""; tok_note=""
  ledger_clock; step_t0=$ledger_s
  left=$((lim_issues - started))
  refs_before "$k"
  sync_due=1
  set -m
  (cd "$main" && NIGHTMILL_RUN_STARTED=$step_t0 NIGHTMILL_ISSUES_LEFT=$left NIGHTMILL_RUN=$(step_run "$k") exec claude -p "$prompt" --permission-mode manual --output-format json --max-turns "$3" --max-budget-usd "$4" ${sess_args[@]+"${sess_args[@]}"}) < /dev/null > "$run/step-$k.json" 2> "$run/step-$k.err" &
  step_pg=$!
  set +m
  rc=0
  wait "$step_pg" || rc=$?
  end_group "$step_pg"
  step_pg=""
  ledger_clock; step_dur[$k]=$(ledger_duration $((ledger_s - step_t0)))
  step_rc[$k]=$rc
  if json_load "$run/step-$k.json" 2>/dev/null && [ "$(json_get type)" = result ]; then
    json_get result > "$run/step-$k.result"
    iserr=$(json_get is_error)
    local c t
    c=$(json_get total_cost_usd); t=$(json_get num_turns); sub=$(json_get subtype); dur=$(json_get duration_ms)
    token_read
    [[ "$c" =~ ^[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?$ ]] && { step_cost[$k]=$c; cst=$c; }
    [[ "$t" =~ ^[0-9]+$ ]] && { step_turns[$k]=$t; trn=$t; }
    [[ "$dur" =~ ^[0-9]+(\.[0-9]+)?$ ]] || dur=""
    case "$sub" in
      error_max_turns) how=max-turns ;;
      error_max_budget_usd) how=max-budget ;;
      success|"") [ "$rc" != 0 ] || how=ok ;;
    esac
    [ -n "$how" ] || how="exit $rc"
  else
    : > "$run/step-$k.result"
    how=no-result
  fi
  # the items whose board status the step changed (field 6 for /fix all, and the count of started items)
  if read_board "$run/board-post-$k" >/dev/null 2>&1; then
    board_read=1
    cp "$run/board-post-$k.tsv" "$run/newest.tsv"
    while IFS=$'\037' read -r n _ kk before _; do
      [ "$kk" = "$k" ] || continue
      now=$(status_of "$run/board-post-$k.tsv" "$n")
      if [ -n "$now" ] && [ "$now" != "$before" ]; then changed="$changed${changed:+,}$n"; started=$((started + 1)); fi
      if [ -n "${6-}" ] && [ "$now" != "$before" ]; then unqueue "$n"; fi
      if [ "$prompt" = "/nightmill:spec $n" ] && in_list "$spec_queue" "$n" && spec_finished "$now"; then unqueue_spec "$n" "$now"; fi
    done < "$run/tried.tsv"
  fi
  # progress sets the count to 0, a run without it adds 1; a run that could not be judged leaves it
  commit_made "$k" || made=$?
  if [ -n "$changed" ] || [ "$made" = 0 ]; then idle=0
  elif [ "$board_read" = 1 ] && [ "$made" = 1 ]; then idle=$((idle + 1)); fi
  if [ "$prompt" = "/nightmill:fix all" ]; then step_issues=$changed; fi
  run_line "$k" "$how" "$step_issues" "$dur" "$cst" "$trn"
  token_lines "$k" "$step_issues"
  after_grant "$step_issues"
  # stop B of iteration 108 (decision 6): Claude Code refused the session's model; checked before the limits and the exit
  if [ -n "$sess_model" ] && { [ "$rc" != 0 ] || [ "$iserr" = true ]; }; then
    # each file read on its own: the result file has no trailing newline, so cat would fuse its last line with the error file's first
    refused=$(for f in "$run/step-$k.result" "$run/step-$k.err"; do [ -f "$f" ] && { cat "$f"; echo; }; done 2>/dev/null | tr -d '\r' \
      | LC_ALL=C awk 'tolower($0) ~ /selected model/ && $0 !~ /^[ \t]*Stopped:/ { print substr($0, 1, 200); exit }')
    if [ -n "$refused" ]; then
      ended "the session cannot run on $sess_model (unattended.session.model): ${refused%.}. Nothing was started on another model" 1
    fi
  fi
  case "$how" in
    max-turns) limit_kind=turns; reason="the headless run reached its turn limit of $3 (limits.turnsPerRole.session × $5)" ;;
    max-budget) limit_kind=budget; reason="the headless run reached its budget of \$$4 (limits.costPerIssueUsd × $5)" ;;
  esac
  if [ -n "$limit_kind" ]; then
    # every item of the step that is not done gets the breach, whatever status the run left it at
    for n in $(printf '%s' "$step_issues" | tr ',' ' '); do
      now=$(status_of "$run/board-post-$k.tsv" "$n")
      if [ "$prompt" != "/nightmill:fix all" ]; then
        [ "$now" != "$st_done" ] || continue
      else
        { [ "$now" = "$st_progress" ] || [ "$now" = "$st_review" ]; } || continue
      fi
      breach "$n" "$reason" "${now:-?}" "$work_text" "$(ledger_stamp "$step_t0")"
      printf '%s\t%s\t%s\n' "$n" blocked "$reason" >> "$run/outcome.tsv"
    done
  fi
  companion_sync  # after the stop lines of the step, so that the page has them
  if [ -z "$limit_kind" ] && [ "$rc" != 0 ]; then
    ended "claude exited $rc in $prompt" 1
  fi
  if [ "$idle" -ge "$max_idle" ]; then
    ended "$idle runs in a row made no commit and changed no board status (unattended.maxRunsWithoutProgress)" 1
  fi
}

# pick_stop <records file> <exit code>: an exit of pick.sh but 0, 5 and 6 stops the run with its first line, without a
# leading "Stopped: " and a trailing ". Nothing was changed."
pick_stop() {
  local l
  l=$(tr -d '\r' < "$1" 2>/dev/null | awk 'NF { print; exit }')
  [ -n "$l" ] || l=$(tr -d '\r' < "$1.err" 2>/dev/null | awk 'NF { print; exit }')
  [ -n "$l" ] || l="pick.sh ended with $2"
  l=${l#Stopped: }; l=${l% Nothing was changed.}
  stop_at "${l%.}" 1
}
# note_held <records file> <fix|next>: the issues this pick left out because they wait for others (iteration 141 decision
# 10): their texts in held-<kind>.txt for the summary, and one line per run for each different text
note_held() {
  local t
  LC_ALL=C awk -F '\t' '$1 == "held" { print $5 }' "$1" > "$run/held-$2.txt"
  while IFS= read -r t; do
    if grep -qxF -- "$t" "$run/held-seen.txt" 2>/dev/null; then continue; fi
    printf '%s\n' "$t" >> "$run/held-seen.txt"
    echo "drive: not started: $t"
  done < "$run/held-$2.txt"
}

# --- the queues of the companion (iterations 144 and 146) ---
# companion_queue <queue|spec-queue> <word> <argument> <file>: that call of the companion in the main checkout, its output
# in <file> without carriage returns; on a failure return 1 with the reason in queue_why
companion_queue() {
  local rc=0
  find_companion_python
  if [ "${#companion_py[@]}" = 0 ]; then queue_why="no Python 3.9 or later with sqlite3 was found"; return 1; fi
  (cd "$main" && "${companion_py[@]}" "$(dirname "$here")/companion" "$1" "$2" "$3") < /dev/null > "$4.raw" 2> "$4.err" || rc=$?
  tr -d '\r' < "$4.raw" > "$4"
  [ "$rc" != 0 ] || return 0
  queue_why=$(one_line "$4.err"); queue_why=${queue_why#"$1": }
  [ -n "$queue_why" ] || queue_why="exit $rc"
  return 1
}
# list_queue <queue|spec-queue> <file>: the issues of that queue in <file>, one per line in order; on a failure return 1 with
# the reason in queue_why
list_queue() {
  companion_queue "$1" list --porcelain "$2" || return 1
  LC_ALL=C grep -qvE '^[1-9][0-9]{0,8}$' "$2" || return 0
  queue_why="a line of the list is not an issue number"
  return 1
}
# in_list <list> <n>: 0 when the list, one number per line, has the issue
in_list() { case $'\n'"$1"$'\n' in *$'\n'"$2"$'\n'*) return 0 ;; *) return 1 ;; esac; }
# first_time <file> <line>: 0 when the line is not in the file yet, which then has it
first_time() {
  if grep -qxF -- "$2" "$1" 2>/dev/null; then return 1; fi
  printf '%s\n' "$2" >> "$1"
}
# read_first_queue <file>: the driver's queue in $queue and queue_last; on a failure $queue is empty, and return 1
read_first_queue() {
  if ! list_queue queue "$1"; then
    queue=""
    queue_failed=$((queue_failed + 1))
    if first_time "$run/queue-seen.txt" "$queue_why"; then echo "drive: the queue was not read: $queue_why; this pick goes by priority" >&2; fi
    return 1
  fi
  queue=$(cat "$1"); queue_last=$queue
  [ -z "$queue" ] || has_queue=1
}
# read_queue: the queued issues in $queue, one per line in order (decision 4). Empty without the companion's database, and
# when the queue cannot be read, which is one line on standard error per run for each different reason. Right after a queue
# that could be read, the spec queue in $spec_queue, by the same rules (iteration 146 decision 5), its finished entries
# taken out (decision 7); when one of them passed on to the queue, the queue is read once more, so that the story is picked
# from its place (iteration 149 decision 5)
read_queue() {
  local f="$run/queue-$round.txt"
  queue=""; spec_queue=""
  if [ ! -f "$companion_db" ]; then queue_last=""; spec_last=""; return 0; fi
  read_first_queue "$f" || return 0
  f="$run/spec-queue-$round.txt"
  if list_queue spec-queue "$f"; then
    [ ! -s "$f" ] || has_specs=1
    passed_on=""
    drop_finished_specs "$f"
    spec_last=$spec_queue
    # as after a first read that failed, this pick then goes by priority alone
    if [ -n "$passed_on" ]; then read_first_queue "$run/queue-$round-again.txt" || spec_queue=""; fi
  else
    spec_failed=$((spec_failed + 1))
    if first_time "$run/spec-queue-seen.txt" "$queue_why"; then
      echo "drive: the spec queue was not read: $queue_why; no spec is started in this round" >&2
    fi
  fi
}
# unqueue <n>: take the issue out of the queue after its step (decision 10); a failure is a note only
unqueue() {
  companion_queue queue remove "$1" "$run/unqueue-$1.txt" || echo "drive: #$1 was not taken out of the queue: $queue_why" >&2
}
# unqueue_spec <n> <its status>: take the story out of the spec queue (iteration 146 decision 7); one at Approved or a later
# status but Done passes on to the end of the queue, and passed_on is 1 (iteration 149 decision 5). A failure is a note only,
# once per run for each story, and return 1
unqueue_spec() {
  local word=remove
  case "$2" in "$st_approved"|"$st_progress"|"$st_review") word=pass ;; esac
  if companion_queue spec-queue "$word" "$1" "$run/unqueue-spec-$1.txt"; then
    [ "$word" = remove ] || passed_on=1
    return 0
  fi
  if first_time "$run/unqueue-spec-seen.txt" "$1"; then echo "drive: #$1 was not taken out of the spec queue: $queue_why" >&2; fi
  return 1
}
# drop_finished_specs <file of list_queue>: the entries whose spec is written on this round's board leave the spec queue
# (iteration 146 decision 7): after a step whose board could not be read, a driver that was killed, a spec written by hand.
# The others, a bug or an epic at any status too, and one that could not be taken out, in $spec_queue, one per line in order
drop_finished_specs() {
  local n now
  while IFS= read -r n; do
    now=$(story_status_of "$run/board-$round.tsv" "$n")
    if spec_finished "$now" && unqueue_spec "$n" "$now"; then continue; fi
    printf '%s\n' "$n"
  done < "$1" > "$1.left"
  spec_queue=$(cat "$1.left")
}
# first_queued <queue> <records file>...: the record of the first issue of that queue that can start, "" when none can
# (decision 6)
first_queued() {
  local q=$1
  shift
  QUEUE=$q LC_ALL=C awk -F '\t' '
    $1 == "bug" || $1 == "story" { rec[$2] = $0 }
    END { k = split(ENVIRON["QUEUE"], q, "\n"); for (i = 1; i <= k; i++) if (q[i] in rec) { print rec[q[i]]; exit } }' "$@"
}
# note_skipped <queue> <the status a story needs> <file> <board tsv> <taken issue, "" when none> <records file>...: the
# issues of that queue before the taken one, or all of them, were passed over; each with the first reason that fits
# (decision 9; for the spec queue iteration 146 decision 8) into <file>. A bug in the queue needs Ready
note_skipped() {
  local q=$1 needs=$2 to=$3 board=$4 taken=$5
  shift 5
  [ -n "$q" ] || return 0
  QUEUE=$q TAKEN=$taken STEPS=$steps READY=$st_ready NEEDS=$needs SPECS=$([ "$to" != "$run/skipped-specs.tsv" ] || echo 1) BUG=",$lb_bug," EPIC=",$lb_epic," LC_ALL=C awk -F '\t' '
    kind == "refused" { why[$1] = $2; next }
    kind == "tried" { split($0, a, "\037"); if (!(a[1] in why)) why[a[1]] = "was tried in this run"; next }
    kind == "board" {
      if ($2 != "Issue") next
      seen[$1] = 1
      if (index($5, ENVIRON["EPIC"]) > 0) { state[$1] = "is an epic"; next }
      if (ENVIRON["SPECS"] != "" && index($5, ENVIRON["BUG"]) > 0) { state[$1] = "is a bug"; next }
      state[$1] = "is at " ($3 == "" ? "no status" : $3) ", not " (index($5, ENVIRON["BUG"]) > 0 ? ENVIRON["READY"] : ENVIRON["NEEDS"])
      next
    }
    $1 == "held" { t = $5; sub(/^#[0-9]+ /, "", t); wait[$2] = t }
    END {
      k = split(ENVIRON["QUEUE"], q, "\n")
      for (i = 1; i <= k && q[i] != ENVIRON["TAKEN"]; i++) {
        n = q[i]
        r = (n in why) ? why[n] : (n in wait) ? wait[n] : (n in seen) ? state[n] : "is not on the board"
        print n "\t" ENVIRON["STEPS"] "\t" r
      }
    }' kind=refused "$run/refused.tsv" kind=tried "$run/tried.tsv" kind=board "$board" kind=records "$@" >> "$to"
}
# skipped_items <queue at the last read> <file of note_skipped>: "#<n> <reason>; ..." of every issue passed over that did not
# run later and was still queued at the last read, in queue order, each with its last reason (decision 9)
skipped_items() {
  QUEUE=$1 LC_ALL=C awk -F '\t' '
    kind == "tried" { split($0, a, "\037"); if (a[3] + 0 > ran[a[1]] + 0) ran[a[1]] = a[3]; next }
    { at[$1] = $2; why[$1] = $3 }
    END {
      k = split(ENVIRON["QUEUE"], q, "\n")
      for (i = 1; i <= k; i++) if (q[i] in why && ran[q[i]] + 0 <= at[q[i]] + 0) printf "%s#%s %s", (c++ ? "; " : ""), q[i], why[q[i]]
    }' kind=tried "$run/tried.tsv" kind=skipped "$2"
}
# note_tie <records file of --all>: one line when several stories share the priority of the first, which is taken (decision 6)
note_tie() {
  LC_ALL=C awk -F '\t' '
    $1 != "story" { next }
    !n { prio = $4; first = $2 }
    $4 == prio { list = list (n++ ? ", " : "") "#" $2 }
    END { if (n > 1) print "drive: a tie of priorities (" prio ") among " list ": #" first " is taken, the lowest number (this run has a queue)" }' "$1"
}

# pick_next [--all]: the Approved story of the best rank, a tie or, with --all, every one that can start: the records in
# $pn, the exit code in pc
pick_next() {
  pc=0
  bash "$here/pick.sh" --skill next --from "$run/board-$round.json" "$@" ${ex[@]+"${ex[@]}"} --porcelain --no-gate > "$pn" 2> "$pn.err" || pc=$?
  case "$pc" in 0|5|6) ;; *) pick_stop "$pn" "$pc" ;; esac
  note_held "$pn" next
}
# pick_spec: the record of the first story of the spec queue that can start in $rec, "" when none can (iteration 146
# decision 5); the exit code of pick.sh stays out of pc, which belongs to the other picks
pick_spec() {
  local ps="$run/pick-$round-spec.tsv" rc=0
  bash "$here/pick.sh" --skill spec --all --from "$run/board-$round.json" ${ex[@]+"${ex[@]}"} --porcelain --no-gate > "$ps" 2> "$ps.err" || rc=$?
  case "$rc" in 0|5) ;; *) pick_stop "$ps" "$rc" ;; esac
  rec=$(first_queued "$spec_queue" "$ps")
  local n=${rec#*$'\t'}
  note_skipped "$spec_queue" "$st_ready" "$run/skipped-specs.tsv" "$run/board-$round.tsv" "${n%%$'\t'*}" "$ps"
}
# pick_grant: the skill in $granted_skill and the record in $rec of the issue with the oldest open grant that is on the
# board, neither Done nor at Backlog, and not tried in this run (iteration 148 decision 10); $rec is "" without one
pick_grant() {
  local n
  rec=""; granted_skill=""
  for n in $(grant_list "$ledger"); do
    ! in_list "$(cut -d $'\037' -f 1 "$run/tried.tsv")" "$n" || continue
    rec=$(LC_ALL=C awk -F '\t' -v n="$n" -v bug=",$lb_bug," -v epic=",$lb_epic," \
      '$1 == n && $2 == "Issue" { if (index($5, epic) == 0) print (index($5, bug) ? "bug" : "story") "\t" $1 "\t" $3 "\t" $4 "\t" $6; exit }' "$run/board-$round.tsv")
    [ -n "$rec" ] || continue
    case "$(status_of "$run/board-$round.tsv" "$n")" in
      ""|"$st_done"|"$st_backlog") rec=""; continue ;;
      "$st_ready"|"$st_spec"|"$st_specreview") granted_skill=spec ;;
      "$st_approved"|"$st_progress"|"$st_review") granted_skill=next ;;
      *) rec=""; continue ;;
    esac
    case "$rec" in bug*) granted_skill=fix ;; esac
    return 0
  done
}
# start_issue <next|fix|spec> <record of pick.sh> <1 when it comes from the queue, else "">: the step of one issue
start_issue() {
  local skill=$1 r=$2 queued=$3 pick pick_status pick_title spent budget refusal
  r=${r#*$'\t'}; pick=${r%%$'\t'*}; r=${r#*$'\t'}; pick_status=${r%%$'\t'*}; r=${r#*$'\t'}; pick_title=${r#*$'\t'}
  # the pause of its epic and its limits (iteration 53 decision 8): a skip counts as tried, the step is not run
  gate --issue "$pick"
  case "$gate_rc" in
    0) ;;
    4|3)
      printf '%s\037%s\037%s\037%s\037%s\n' "$pick" "/$skill" 0 "$pick_status" "$pick_title" >> "$run/tried.tsv"
      if [ "$gate_rc" = 4 ]; then
        printf '%s\t%s\t%s\n' "$pick" "not started" "$gate_reason" >> "$run/outcome.tsv"
        echo "drive: #$pick not started: $gate_reason"
      else
        breach "$pick" "${gate_reason#limit: }" "$pick_status" nothing
        printf '%s\t%s\t%s\n' "$pick" blocked "$gate_reason" >> "$run/outcome.tsv"
      fi
      refusal="not started: $gate_reason"; [ "$gate_rc" = 4 ] || refusal="blocked: $gate_reason"
      printf '%s\t%s\n' "$pick" "$refusal" >> "$run/refused.tsv"
      if [ "$skill" = spec ]; then printf '%s\t%s\t%s\n' "$pick" "$steps" "$refusal" >> "$run/skipped-specs.tsv"
      elif [ -n "$queued" ]; then printf '%s\t%s\t%s\n' "$pick" "$steps" "$refusal" >> "$run/skipped.tsv"; fi
      return 0 ;;
    *) gate_stop ;;
  esac
  spent=$(sed -n "s/^gate: spent on #$pick: \$\([0-9.]*\) of .*/\1/p" "$run/gate.out" | tail -n 1)
  budget=$(LC_ALL=C awk -v c="$lim_cost" -v s="${spent:-0}" 'BEGIN { b = c - s; if (b < 0.01) b = 0.01; printf "%.2f", b }')
  grant_read "$ledger" "$pick"
  step_grant=""
  if [ "$GRANT_STATE" = open ]; then step_grant=$GRANT_AT; slot_room "$pick"; else slot_room; fi
  printf '%s\037%s\037%s\037%s\037%s\n' "$pick" "/$skill" "$((steps + 1))" "$pick_status" "$pick_title" >> "$run/tried.tsv"
  run_step "/nightmill:$skill $pick" "$pick" "$lim_turns" "$budget" 1 "$queued"
}

# --- the loop ---
round=0
while :; do
  round=$((round + 1))
  before_step
  if ! read_board "$run/board-$round"; then stop_at "the board could not be read: $board_why" 1; fi
  cp "$run/board-$round.tsv" "$run/last.tsv"; cp "$run/board-$round.tsv" "$run/newest.tsv"
  read_queue
  if [ "$round" = 1 ]; then reconcile "$run/board-1.tsv"; fi
  # the pick (iteration 114, #541): scripts/pick.sh on the board just read (--from), the tried issues left
  # out; the first queued issue that can start (iteration 144), else the first story of the spec queue that can start
  # (iteration 146), else the Ready bugs (/nightmill:fix all), else the
  # Approved story of the best rank
  tried=$(LC_ALL=C awk 'BEGIN { FS = "\037" } $1 != "" { printf "%s%s", (c++ ? "," : ""), $1 }' "$run/tried.tsv")
  ex=(); [ -z "$tried" ] || ex=(--except "$tried")
  pf="$run/pick-$round-fix.tsv"
  pc=0
  bash "$here/pick.sh" --skill fix --all --from "$run/board-$round.json" ${ex[@]+"${ex[@]}"} --porcelain --no-gate > "$pf" 2> "$pf.err" || pc=$?
  case "$pc" in 0|5) ;; *) pick_stop "$pf" "$pc" ;; esac
  note_held "$pf" fix
  pcf=$pc
  # an issue the maintainer granted one more run comes first (iteration 148); when it is queued too, it leaves the queue
  pick_grant
  if [ -n "$rec" ]; then
    n=${rec#*$'\t'}; n=${n%%$'\t'*}
    if in_list "$queue" "$n"; then start_issue "$granted_skill" "$rec" 1; else start_issue "$granted_skill" "$rec" ""; fi
    continue
  fi
  # a run with a queue lists the stories too, all of them, and first takes the first queued issue that can start
  pn="$run/pick-$round-next.tsv"
  if [ -n "$has_queue" ]; then
    pick_next --all
    rec=$(first_queued "$queue" "$pf" "$pn")
    n=${rec#*$'\t'}
    note_skipped "$queue" "$st_approved" "$run/skipped.tsv" "$run/board-$round.tsv" "${n%%$'\t'*}" "$pf" "$pn"
    if [ -n "$rec" ]; then
      case "$rec" in bug*) start_issue fix "$rec" 1 ;; *) start_issue next "$rec" 1 ;; esac
      continue
    fi
  fi
  if [ -n "$spec_queue" ]; then
    pick_spec
    if [ -n "$rec" ]; then start_issue spec "$rec" ""; continue; fi
  fi
  if [ "$pcf" = 0 ]; then
    slot_room
    nr=0
    while IFS= read -r rec; do
      [ "${rec%%$'\t'*}" = bug ] || continue
      r=${rec#*$'\t'}; n=${r%%$'\t'*}; r=${r#*$'\t'}; s=${r%%$'\t'*}; r=${r#*$'\t'}; t=${r#*$'\t'}
      printf '%s\037%s\037%s\037%s\037%s\n' "$n" "/fix all" "$((steps + 1))" "$s" "$t" >> "$run/tried.tsv"
      nr=$((nr + 1))
    done < "$pf"
    # k: the smallest of the Ready bugs, the issues left and parallel.fixAllMaxBugs (when not 0)
    kf=$nr; left=$((lim_issues - started))
    [ "$left" -ge "$kf" ] || kf=$left
    if [ "$fix_max" -gt 0 ] && [ "$fix_max" -lt "$kf" ]; then kf=$fix_max; fi
    [ "$kf" -ge 1 ] || kf=1
    run_step "/nightmill:fix all" "" $((lim_turns * kf)) "$(LC_ALL=C awk -v c="$lim_cost" -v k="$kf" 'BEGIN { printf "%.2f", c * k }')" "$kf"
    continue
  fi
  [ -n "$has_queue" ] || pick_next
  if [ "$pc" = 6 ]; then
    tie=$(LC_ALL=C awk -F '\t' '$1 == "tie" { print $2 "\t" $4 }' "$pn" | sort -n -k 1,1 |
      LC_ALL=C awk -F '\t' '{ o = o (NR > 1 ? ", " : "") "#" $1; p = $2 } END { print o "\t" p }')
    ended "a tie of priorities among the Approved stories ${tie%%$'\t'*} (${tie#*$'\t'}); the maintainer sets one higher" 0
  fi
  if [ "$pc" = 0 ]; then
    # the pick, or with --all the first of the best priority (the lowest number of a tie, iteration 144 decision 6)
    rec=$(LC_ALL=C awk -F '\t' '$1 == "pick" || $1 == "story" { print; exit }' "$pn")
    note_tie "$pn"
    start_issue next "$rec" ""
    continue
  fi
  # exit 5 of both calls: X is the sum of their none counts (the Ready bugs and Approved stories left out as tried)
  x=$(LC_ALL=C awk -F '\t' '$1 == "none" { x += $2 } END { print x + 0 }' "$pf" "$pn")
  if [ -s "$run/held-fix.txt" ] || [ -s "$run/held-next.txt" ]; then
    if [ "$x" = 0 ]; then ended "nothing can start: every Ready bug and Approved story left waits for other issues" 0; fi
    ended "nothing new to pick: every Ready bug and Approved story left was tried in this run or waits for other issues" 0
  fi
  if [ "$x" = 0 ]; then ended "nothing Ready or Approved" 0; fi
  ended "nothing new to pick: every Ready bug and Approved story left was tried in this run" 0
done
