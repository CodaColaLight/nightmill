#!/usr/bin/env bash
# scripts/slot.sh - permanent worktrees, one per worker slot (nightmill).
#   slot.sh --status [--porcelain]      # --porcelain: one tab separated line per slot, for scripts
#   slot.sh --take feat/foo [--slot 2] [--base origin/main] [--skip-warmup] [--issue N --kind story|bug]
#   slot.sh --release 1                 # after the PR merged
#   slot.sh --abandon 1                 # free a slot whose task was dropped (no merged PR)
#   slot.sh --reap                      # free every busy slot whose PR has merged (--take does this first)
#   slot.sh --capacity [--slot-count N] [--agent-limit M] [--porcelain]   # show or set the numbers for the session
#   slot.sh --capacity --clear          # back to the configuration's numbers
#   slot.sh --report <step> --slot N --skill <skill> --role <role> [--issue N] [--criterion <list>] [--round <r>]
#                                       # record what the slot's agent is doing
#   slot.sh --run-check --slot N [--affected] [--quiet]   # run verification.check in slot N, its report time kept fresh
#   slot.sh --run-check --slot N --quiet --docs-since <ref>   # the docs pass: the affected check of the docs changed since <ref>
#   slot.sh --keep-fresh --slot N       # keep slot N's report time fresh until TERM, the parent's end or the cap
#   slot.sh -h | --help                 # print the usage line on standard output and exit 0, in any position
# Needs git and (for --release and --reap) gh. Run it from inside the project: any checkout or worktree of
# it. Configuration comes from .claude/nightmill.json on the base branch (origin/HEAD, then git.baseBranch; lib/baseconfig.sh,
# iteration 48), the working tree's file of the main checkout only without a remote branch, keys under "worktrees"
# (see schema/nightmill.schema.json); WORKER_SLOTS overrides worktrees.slots. A slot is never removed:
# a new task only switches it to a new branch from the base branch, so build output stays warm.
# A slot is busy from --take to --release, --abandon or an automatic release (a marker file in
# <root>/.slots) (a take's claim counts as busy). Slot N gets port base + N.
# Automatic release (--reap, and the first step of every --take; iteration 17): a busy slot is freed when its
# worktree is clean and gh lists a merged PR for its branch whose last commit is the tip of the local branch
# (so a reused branch name or work after the merge keeps the slot busy and nothing is deleted). A slot that
# cannot be judged (gh missing or failing, no fetch) stays busy and a note goes to standard error; the freeing
# never makes a take fail.
# Capacity (--capacity; iteration 22): the slot count and the agent limit can be set during a session. The set
# values are kept in <root>/.slots/capacity.json (untracked, shared by every worktree) until --capacity --clear
# or until set again; the tracked config is never edited. Slot count: the live value, then WORKER_SLOTS, then
# worktrees.slots, then 2. Agent limit: the live value, then parallel.maxAgents, then 2. A busy slot above a
# lowered count is retiring: it is no longer handed out, is never touched, and is no longer listed once released.
# Reports (--report; iteration 23): a skill that works in a slot writes its skill, its role, the current step and the
# time of the report into the slot's marker (the keys skill, role, step, reported after slot, branch, since).
# --status --porcelain prints them with the agent state: running while the last report is at most
# worktrees.stalledAfterMinutes (default 30) old, stalled after that, unknown without a report. The take does not
# report.
# Claim (iteration 34): a take claims its slot before it fetches, switches or warms up: it writes a marker with
# "state": "taking" and its process id ("pid") and gives it the marker's name only if no marker exists (ln),
# so two takes never get the same slot; the finished take replaces it with the marker above.
# A failed fetch, switch or warm-up puts the slot back, removes the claim and prints "<step> failed (exit N)". A
# claim whose process has ended is dead: --status shows take-died, and only --abandon frees it.
# Retries (iteration 35): the take's own marker changes (the move of the finished marker over its claim, the
# rewrite of a claim it leaves behind and the removal of its claim) are tried up to 21 times, 0.25 s apart (at most
# 5 s of waiting), because on Windows a reader that holds the marker open makes them fail for a moment. Nothing is
# printed between tries; only the last try's error is. The publish of the claim is tried once.
# Interruption (iteration 36): a take stopped by INT (Ctrl+C) or TERM after it has claimed its slot runs the same
# restore as a failed step, prints "<step> interrupted (INT)" or "(TERM)" with the outcome and exits 130 or 143.
# Stopped while it writes its finished marker, it leaves its claim without the process id; --abandon frees it. A
# second signal does not stop a restore. A signal sent with kill to the take alone waits for the running command. A
# take killed without a chance to clean up (KILL, a closed window) leaves a claim that is dead once its process has
# ended.
# Record (iteration 41): the take, every report and every freeing append one line to <root>/.slots/ledger.tsv (see
# scripts/stages.sh); a failed append prints one note and changes nothing else.
# Criterion, round, issue (iteration 143): a report writes --criterion (numbers joined by ","), --round (<k> or
# check-<k>) and --issue (without the flag the marker's issue) into fields 8, 9 and 11 of its line, never into the
# marker. A missing or bad value is recorded as empty and a repeated flag counts once, each with one "report: ..." line
# on standard error; the report still exits 0.
# Failures (iteration 57): --release and --abandon exit 1 on every failure; a failed git or gh call ends with one line
# of their own after its text (git fetch failed, gh pr list failed, git switch failed). --release frees the slot
# also when the local branch cannot be deleted. A marker that is not a JSON object is a busy slot in --status (the
# branch and the other fields empty; --porcelain writes "slot N: the marker is not a JSON object" on standard
# error), exit 0.
# Checks (bug 322): --release frees a slot only for a merged PR whose last commit is the tip of the local branch, as
# the reap; --release and --abandon (of a finished take) refuse a slot whose worktree is on another branch;
# --status creates nothing; a git older than 2.31 is named; gh runs with GH_PROMPT_DISABLED.
# Time limit (iteration 90): every gh call goes through scripts/lib/gh.sh; one that has not answered within
# github.ghTimeoutSeconds (default 60) is stopped with 'no answer from gh pr list within <N> s (github.ghTimeoutSeconds)'
# and fails as any other failed gh call.
# Run the check (--run-check; iteration 78): runs verification.check of the base branch's configuration (with
# " --affected" appended when given) with bash -c in the foreground in <root>/slot-N; its output and exit code are the
# check's, and nothing else is printed. While it runs, a refresher subshell rewrites the "reported" time of the slot's
# marker every worktrees.reportRefreshMinutes (default 5) minutes, with the same writer as --report and no ledger line,
# and only while the marker is the one of the start (same branch and since, not a claim, a reported stamp). The
# refresher looks once a second and stops when the check ends, when slot.sh or the process that started it is gone,
# or after limits.minutesPerIssue (default 180) minutes; it never outlives slot.sh by more than 1 s.
# Quiet (--quiet; iteration 109): the same check (--quiet is never passed to it), but its standard output and error
# go together to <root>/.slots/slot-N.check.log (made empty first; the folder made when missing; never removed), and
# after it ends scripts/lib/check-quiet.awk prints only the check's first line, the lines of the steps that failed (40
# per step, 200 in all; for an output without nightmill's step lines, the last 80 lines of a red run), the line
# "check: the whole output is in <file> (<n> lines)" and the check's last line. So with --quiet slot.sh adds one line
# of its own (amending iteration 78's "nothing else is printed"). The exit code is the check's. A file that cannot be
# written gives "slot: cannot write <file>; the check's output follows in full" on standard error and a run as without
# --quiet; an interrupted run prints only "check: interrupted; the output so far is in <file>".
# The docs pass (--docs-since <ref>; iteration 126): <ref> must name a commit, else "slot: --docs-since: <ref> is not a
# commit" and exit 1; --affected beside it is a usage error (exit 2). The changed paths are those of git diff --name-only
# against <ref> (the working tree, staged or not) and the untracked ones, sorted, each once. None: "check: DOCS PASS: no
# path changed since <hash>; no step runs", "DOCS PASS: nothing to check", exit 0, no check runs. Each a docs path
# (iterations.changelog, a path under iterations.specDir/ or iterations.decisionsDir/, README.md; never under .claude/
# or .github/): "check: DOCS PASS: <k> changed path(s) since <hash>, all docs; the affected check of those paths follows"
# and verification.check --affected with NIGHTMILL_CHECK_PATHS naming <root>/.slots/slot-N.docs-paths (the paths, one
# per line; removed on exit). Otherwise "check: DOCS PASS: <path> is not a docs path; the affected check of the branch
# follows" and verification.check --affected as --affected runs it. The refresher and --quiet work as without it.
# Issue (iteration 79): --take <branch> --issue N --kind story|bug writes the keys "issue" (a JSON number, 1 to
# 999999999) and "issueKind" ("story" or "bug") into the claim, a claim left behind and the finished marker, directly
# after since; --report and the refresh of --run-check keep a usable pair as it is and write neither key otherwise.
# --status --porcelain prints them as fields 11 and 12 of a busy line, both empty without a usable pair (a take by
# hand, a release, a marker of an older version, a value of another kind or form).
# Behind (iteration 95): a take that reuses a local branch counts the commits of its base ref (--base, default
# origin/<git.baseBranch>) that the branch lacks (git rev-list --count HEAD..<base>, after the switch; commits ahead are
# not counted; a new branch is never counted). More than behind_limit (20, fixed) prints, as the last line of a take
# that exits 0: "Behind: <branch> is <k> commits behind <base> (more than 20); it was reused as it is, not rebased."
# A count that fails prints "slot: could not count the commits <branch> is behind <base> (<git's first line>)" on
# standard error and changes nothing else. Nothing is stored: the marker, the claim and the ledger are as before.
# The runner (iteration 156, decision 9): with runner.kind none of the base branch's configuration every path is as
# above. With any other kind --run-check (with --affected, --quiet and --docs-since) runs
# bash scripts/run.sh --dir <slot> --out NIGHTMILL_CHECK_RECORD=<git common dir>/nightmill-check.tsv -- <the check>
# (the docs pass adds --in NIGHTMILL_CHECK_PATHS=<the paths file>), so the time record the check appends to its copy is
# moved over the host's; with --quiet a run that exits 125 with the first line "runner: cannot start: ..." prints only
# that line. The take's warm-up runs each command as bash scripts/run.sh --dir <slot> [--cd <dir>] -- <command>; the
# lockfile hash and the stamp stay on the host, and a failure is a failed warm-up.
# Keep fresh (iteration 115): --keep-fresh --slot N runs the refresher of --run-check (rc_refresher, unchanged) in the
# foreground, for scripts/watch-checks.sh while it waits for a pull request's checks. It reads the marker of the start
# as --run-check does: a marker that is missing, a claim or unusable gives exit 0 at once with nothing written.
# Otherwise it rewrites "reported" every worktrees.reportRefreshMinutes (default 5) minutes with the writer of --report
# and no ledger line, only while the marker is the one of the start. It prints nothing and stops on TERM or INT (exit
# 0, its temporary file removed), when its parent process ($PPID) is gone, or after limits.minutesPerIssue (default
# 180) minutes.
set -euo pipefail
usage_text="usage: slot.sh --status | --take <branch> [--slot N] [--base <ref>] [--skip-warmup] [--issue N --kind story|bug] | --release N | --abandon N | --reap | --capacity [--slot-count N] [--agent-limit M] [--clear] [--porcelain] | --report <step> --slot N --skill <s> --role <r> [--issue N] [--criterion <list>] [--round <r>] | --run-check --slot N [--affected] [--quiet] | --run-check --slot N [--quiet] --docs-since <ref> | --keep-fresh --slot N"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() {
  echo "$usage_text" >&2
  exit 1
}

take=""; release=0; abandon=0; status=0; slot=0; base=""; skip=0; porcelain=0; reap=0
capacity=0; clear=0; set_slots=""; set_agents=""; has_slots=0; has_agents=0
report=""; has_report=0; skill=""; has_skill=0; role=""; has_role=0
run_check=0; affected=0; quiet=0; keep_fresh=0; docs_since=""; has_docs=0
issue=""; has_issue=0; issue_twice=0; issue_kind=""; has_kind=0
criterion=""; has_criterion=0; criterion_twice=0; round=""; has_round=0; round_twice=0
while [ $# -gt 0 ]; do
  case "$1" in
    --report) [ $# -ge 2 ] || usage; report=$2; has_report=1; shift ;;
    --skill) [ $# -ge 2 ] || usage; skill=$2; has_skill=1; shift ;;
    --role) [ $# -ge 2 ] || usage; role=$2; has_role=1; shift ;;
    --issue|--criterion|--round)
      # read without a refusal, because a report never fails on them (iteration 143): no value (the last word, or a next
      # word that starts with --) is the empty value, which is of no form; the first occurrence counts
      flag=$1; v=""
      if [ $# -ge 2 ]; then case "$2" in --*) ;; *) v=$2; shift ;; esac; fi
      case "$flag" in
        --issue) if [ "$has_issue" = 0 ]; then issue=$v; has_issue=1; else issue_twice=1; fi ;;
        --criterion) if [ "$has_criterion" = 0 ]; then criterion=$v; has_criterion=1; else criterion_twice=1; fi ;;
        --round) if [ "$has_round" = 0 ]; then round=$v; has_round=1; else round_twice=1; fi ;;
      esac ;;
    --kind) { [ $# -ge 2 ] && [ "$has_kind" = 0 ]; } || usage; issue_kind=$2; has_kind=1; shift ;;
    --reap) reap=1 ;;
    --run-check) run_check=1 ;;
    --keep-fresh) keep_fresh=1 ;;
    --affected) affected=1 ;;
    --quiet) quiet=1 ;;
    --docs-since) { [ $# -ge 2 ] && [ "$has_docs" = 0 ] && [ -n "$2" ]; } || usage; docs_since=$2; has_docs=1; shift ;;
    --capacity) capacity=1 ;;
    --clear) clear=1 ;;
    --slot-count) { [ $# -ge 2 ] && [ "$has_slots" = 0 ]; } || usage; set_slots=$2; has_slots=1; shift ;;
    --agent-limit) { [ $# -ge 2 ] && [ "$has_agents" = 0 ]; } || usage; set_agents=$2; has_agents=1; shift ;;
    --status) status=1 ;;
    --porcelain) porcelain=1 ;;
    --take) take=${2:?--take needs a branch}; shift ;;
    --slot) [[ "${2:-}" =~ ^[0-9]+$ ]] || usage; slot=$((10#$2)); shift ;;
    --base) base=${2:?}; shift ;;
    --skip-warmup) skip=1 ;;
    --release) [[ "${2:-}" =~ ^[0-9]+$ ]] || usage; release=$((10#$2)); shift ;;
    --abandon) [[ "${2:-}" =~ ^[0-9]+$ ]] || usage; abandon=$((10#$2)); shift ;;
    *) usage ;;
  esac
  shift
done
if [ "$has_kind" = 1 ] || { [ "$has_issue" = 1 ] && [ "$has_report" = 0 ]; }; then
  # --issue N --kind story|bug: both, only with --take, N 1 to 999999999 in digits (iteration 79); --issue alone also
  # with --report (iteration 143)
  { [ "$has_issue" = 1 ] && [ "$issue_twice" = 0 ] && [ "$has_kind" = 1 ] && [ -n "$take" ] && [ "$release" = 0 ] && [ "$abandon" = 0 ] &&
    [ "$reap" = 0 ] && [ "$status" = 0 ] && [ "$capacity" = 0 ] && [ "$clear" = 0 ] && [ "$has_slots" = 0 ] &&
    [ "$has_agents" = 0 ] && [ "$has_report" = 0 ] && [ "$has_skill" = 0 ] && [ "$has_role" = 0 ] &&
    [ "$run_check" = 0 ] && [ "$keep_fresh" = 0 ] && [ "$porcelain" = 0 ] && [[ "$issue" =~ ^[1-9][0-9]{0,8}$ ]] &&
    { [ "$issue_kind" = story ] || [ "$issue_kind" = bug ]; }; } || usage
fi
if [ "$keep_fresh" = 1 ]; then
  # --keep-fresh --slot N and nothing else (iteration 115)
  { [ "$slot" -ge 1 ] && [ "$run_check" = 0 ] && [ "$affected" = 0 ] && [ "$quiet" = 0 ] && [ "$has_docs" = 0 ] && [ -z "$take" ] &&
    [ "$release" = 0 ] && [ "$abandon" = 0 ] && [ "$reap" = 0 ] && [ "$status" = 0 ] && [ "$capacity" = 0 ] &&
    [ "$clear" = 0 ] && [ "$has_slots" = 0 ] && [ "$has_agents" = 0 ] && [ "$has_report" = 0 ] &&
    [ "$has_skill" = 0 ] && [ "$has_role" = 0 ] && [ "$porcelain" = 0 ] && [ -z "$base" ] && [ "$skip" = 0 ]; } || usage
fi
if [ "$run_check" = 1 ]; then
  # --run-check --slot N [--affected] [--quiet] [--docs-since <ref>] and nothing else
  { [ "$slot" -ge 1 ] && [ -z "$take" ] && [ "$release" = 0 ] && [ "$abandon" = 0 ] && [ "$reap" = 0 ] && [ "$status" = 0 ] &&
    [ "$capacity" = 0 ] && [ "$clear" = 0 ] && [ "$has_slots" = 0 ] && [ "$has_agents" = 0 ] && [ "$has_report" = 0 ] &&
    [ "$has_skill" = 0 ] && [ "$has_role" = 0 ] && [ "$porcelain" = 0 ] && [ -z "$base" ] && [ "$skip" = 0 ]; } || usage
  # the docs pass and --affected together: a usage error with exit 2 (iteration 126)
  if [ "$has_docs" = 1 ] && [ "$affected" = 1 ]; then echo "$usage_text" >&2; exit 2; fi
elif [ "$affected" = 1 ] || [ "$quiet" = 1 ] || [ "$has_docs" = 1 ]; then
  usage
fi
if [ "$has_report" = 1 ]; then
  { [ -z "$take" ] && [ "$release" = 0 ] && [ "$abandon" = 0 ] && [ "$reap" = 0 ] && [ "$status" = 0 ] && [ "$capacity" = 0 ]; } || usage
elif [ "$has_skill" = 1 ] || [ "$has_role" = 1 ] || [ "$has_criterion" = 1 ] || [ "$has_round" = 1 ]; then
  usage
fi

. "$(dirname "${BASH_SOURCE[0]}")/lib/json.sh"
. "$(dirname "${BASH_SOURCE[0]}")/lib/ledger.sh"
. "$(dirname "${BASH_SOURCE[0]}")/lib/baseconfig.sh"
. "$(dirname "${BASH_SOURCE[0]}")/lib/gh.sh"

if ! gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  # --path-format came with git 2.31: an older git is named, not taken for a missing checkout (bug 322)
  gv=$(git --version 2>/dev/null) || gv=""
  if [[ "$gv" =~ ([0-9]+)\.([0-9]+) ]] && { [ "${BASH_REMATCH[1]}" -lt 2 ] || { [ "${BASH_REMATCH[1]}" = 2 ] && [ "${BASH_REMATCH[2]}" -lt 31 ]; }; }; then
    echo "slot.sh needs git 2.31 or newer; this is ${gv#git version }" >&2; exit 1
  fi
  echo "run slot.sh from inside a git checkout of the project" >&2; exit 1
fi
# gh never asks a question: --reap, --take and --release run unattended (bug 322)
export GH_PROMPT_DISABLED=1
main=$(dirname "$gitdir")
# The configuration is the one on the base branch (iteration 48, lib/baseconfig.sh): origin/HEAD, then git.baseBranch;
# the working tree's file only without a remote-tracking branch or before the base branch has one.
# base_cfg_* are set by base_config (lib/baseconfig.sh)
# shellcheck disable=SC2154
{
  base_config "$main" || { echo "$base_cfg_stop" >&2; exit 1; }
  # --run-check prints nothing but the check's output (iteration 78)
  [ -z "$base_cfg_note" ] || [ "$run_check" = 1 ] || [ "$keep_fresh" = 1 ] || echo "$base_cfg_note" >&2
  cfg=$base_cfg_file
  [ -f "$cfg" ] || { echo "no $cfg (run /nightmill:init)" >&2; exit 1; }
  if [ -n "$base_cfg_tmp" ]; then
    json_load "$cfg" || { rm -f "$base_cfg_tmp"; exit 1; }
    rm -f "$base_cfg_tmp"
  else
    json_load "$cfg" || exit 1
  fi
  gh_timeout_set "$(json_get github.ghTimeoutSeconds)"
}

q() { json_get "$1"; }
# the runner (iteration 156): none runs the check and the warm-up with bash -c as before; any other kind sends them
# through scripts/run.sh, which runs them or says in one line why it cannot start
runner_kind=$(json_text runner.kind none)
run_sh="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/run.sh"

base_branch=$(q git.baseBranch); base_branch=${base_branch:-main}
[ -n "$base" ] || base="origin/$base_branch"
root_rel=$(q worktrees.root); root_rel=${root_rel:-"../$(basename "$main")-wt"}
if { [ "$status" = 1 ] || [ "$run_check" = 1 ] || [ "$keep_fresh" = 1 ]; } && [ ! -d "$main/$root_rel" ]; then
  # --status only reads (bug 322): a missing root is not created; its path is shown from its parent
  root_up=$(CDPATH='' cd -- "$(dirname "$main/$root_rel")" 2>/dev/null && pwd) || root_up=$(dirname "$main/$root_rel")
  root="$root_up/$(basename "$main/$root_rel")"
else
  mkdir -p "$main/$root_rel"
  root=$(cd "$main/$root_rel" && pwd)
fi
state="$root/.slots"
ledger="$state/ledger.tsv"
# record <kind> <slot> <branch> <name> <skill> <role> <pr> <from> <to> <issues>: one line of the record, stamped now
record() {
  ledger_clock
  # ledger_s is set by ledger_clock (lib/ledger.sh)
  # shellcheck disable=SC2154
  ledger_append "$ledger" "$1" "$(ledger_stamp "$ledger_s")" "${@:2}"
}
# pr_times FLAT PREFIX: the createdAt, mergedAt and closing issue numbers (joined by ,) of the PR at PREFIX ([0]) of
# gh's flat JSON, separated by the unit separator (\037, so that empty fields stay); empty fields when absent
pr_times() {
  printf '%s\n' "$1" | LC_ALL=C awk -F '\t' -v p="$2" '
    $1 == p ".createdAt" && $2 == "string" { c = $3 }
    $1 == p ".mergedAt" && $2 == "string" { m = $3 }
    index($1, p ".closingIssuesReferences[") == 1 && $1 ~ /\]\.number$/ && $2 == "number" {
      rest = substr($1, length(p ".closingIssuesReferences[") + 1)
      if (rest ~ /^[0-9]+\]\.number$/) i = i (i == "" ? "" : ",") $3
    }
    END { printf "%s\037%s\037%s", c, m, i }'
}

if [ -n "${WORKER_SLOTS:-}" ]; then
  [[ "$WORKER_SLOTS" =~ ^[1-9][0-9]?$ ]] || { echo "WORKER_SLOTS must be a number from 1 to 99" >&2; exit 1; }
fi

# The numbers: what the configuration alone gives, and the effective ones (see the header)
cap="$state/capacity.json"
cfg_slots=$(q worktrees.slots); cfg_slots_from=config
if [ -z "$cfg_slots" ]; then cfg_slots=2; cfg_slots_from=default
elif ! [[ "$cfg_slots" =~ ^[0-9]+$ ]]; then
  # bug 136: 2.0 or 1e0 is no count for the shell's arithmetic
  # (this also stops --release and --abandon until the configuration is fixed)
  echo "slot: worktrees.slots must be a whole number written in digits, got \"$cfg_slots\"" >&2; exit 1
fi
cfg_agents=$(q parallel.maxAgents); cfg_agents_from=config
if [ -z "$cfg_agents" ]; then cfg_agents=2; cfg_agents_from=default; fi
valid_n() { [[ "$1" =~ ^[1-9][0-9]?$ ]]; }

# read_capacity: the usable values of capacity.json in live_slots and live_agents (empty when not set); an unusable
# file or value is ignored, with one note on standard error
read_capacity() {
  local flat k rec kind val reason=""
  live_slots=""; live_agents=""
  [ -f "$cap" ] || return 0
  if ! flat=$(JSON_MODE=flat JSON_FILE="$cap" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" 2>/dev/null); then
    echo "slot: capacity.json: not valid JSON; using the configuration" >&2; return 0
  fi
  rec=${flat%%$'\n'*}
  if [ "$(printf '%s\n' "$rec" | cut -f2)" != object ]; then
    echo "slot: capacity.json: not an object; using the configuration" >&2; return 0
  fi
  for k in slots maxAgents; do
    rec=$(printf '%s\n' "$flat" | K=$k LC_ALL=C awk -F '\t' '$1 == ENVIRON["K"] { print $2 "\t" $3 }')
    [ -n "$rec" ] || continue
    kind=${rec%%$'\t'*}; val=${rec#*$'\t'}
    if [ "$kind" = number ] && valid_n "$val"; then
      if [ "$k" = slots ]; then live_slots=$val; else live_agents=$val; fi
    else
      reason="${reason:+$reason, }$k is not a whole number from 1 to 99"
    fi
  done
  if [ -n "$reason" ]; then echo "slot: capacity.json: $reason; using the configuration" >&2; fi
  return 0
}

# resolve: count and slots_from, agents and agents_from, from the live values, WORKER_SLOTS and the configuration
resolve() {
  if [ -n "$live_slots" ]; then count=$live_slots; slots_from=live
  elif [ -n "${WORKER_SLOTS:-}" ]; then count=$WORKER_SLOTS; slots_from=WORKER_SLOTS
  else count=$cfg_slots; slots_from=$cfg_slots_from; fi
  if [ -n "$live_agents" ]; then agents=$live_agents; agents_from=live
  else agents=$cfg_agents; agents_from=$cfg_agents_from; fi
}
# from <source> <value of the configuration alone>: the text in brackets
from() { case "$1" in live|WORKER_SLOTS) echo "$1; config $2" ;; *) echo "$1" ;; esac; }

if [ "$run_check" = 1 ] || [ "$keep_fresh" = 1 ]; then read_capacity 2>/dev/null; else read_capacity; fi
resolve

# last_slot: the last slot to list or reap: the count, or a higher slot that is busy (retiring)
last_slot() {
  local f n top=$count
  for f in "$state"/slot-*.json; do
    [ -e "$f" ] || continue
    n=${f##*/slot-}; n=${n%.json}
    if [[ "$n" =~ ^[1-9][0-9]*$ ]] && [ "$n" -gt "$top" ]; then top=$n; fi
  done
  echo "$top"
}

slot_dir() { echo "$root/slot-$1"; }
marker() { echo "$state/slot-$1.json"; }
has_marker() { [ -f "$(marker "$1")" ]; }
marker_field() { ( json_load "$(marker "$1")" && json_get "$2" ); }
# marker_fields N: branch, since, skill, role, step, reported, state, pid, issue and issueKind of the marker, separated
# by the unit separator (\037, not whitespace, so that empty fields stay); empty when absent. issue and issueKind are
# both empty unless the pair is usable (iteration 79: issue a JSON number of 1 to 999999999 in digits, issueKind the
# string story or bug). Exit code 3 and nothing printed when the marker is not valid JSON or its top level is not an
# object (iteration 57, #329)
marker_fields() {
  ( json_load "$(marker "$1")" 2>/dev/null || exit 3
    [ "$(json_kind "")" = object ] || exit 3
    mi=$(json_get issue); mk_=$(json_get issueKind)
    if ! { [ "$(json_kind issue)" = number ] && [[ "$mi" =~ ^[1-9][0-9]{0,8}$ ]] && [ "$(json_kind issueKind)" = string ] &&
      { [ "$mk_" = story ] || [ "$mk_" = bug ]; }; }; then mi=""; mk_=""; fi
    printf '%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s' "$(json_get branch)" "$(json_get since)" "$(json_get skill)" "$(json_get role)" \
      "$(json_get step)" "$(json_get reported)" "$(json_get state)" "$(json_get pid)" "$mi" "$mk_" )
}
# my_pid: the process id a claim records: the Windows id where there is one (Git for Windows, MSYS2, Cygwin), else $$
my_pid() { if [ -r "/proc/$$/winpid" ]; then cat "/proc/$$/winpid"; else echo "$$"; fi; }
# pid_alive PID: exit 0 while a process with that id runs on this machine; live when nothing can tell
pid_alive() {
  if [ -r "/proc/$$/winpid" ]; then /usr/bin/kill -0 -W "$1" >/dev/null 2>&1; return; fi
  if [ -d /proc/self ]; then [ -d "/proc/$1" ]; return; fi
  if command -v ps >/dev/null 2>&1; then ps -p "$1" >/dev/null 2>&1; return; fi
  return 0
}
# claim_from STATE PID: sets claim (none for a finished marker, live or dead for a taking one) and claim_pid (the
# usable pid, 1 to 2147483647, or empty)
claim_from() {
  claim=none; claim_pid=""
  [ "$1" = taking ] || return 0
  if [[ "$2" =~ ^[1-9][0-9]{0,9}$ ]] && [ "$2" -le 2147483647 ]; then claim_pid=$2; fi
  if [ -n "$claim_pid" ] && pid_alive "$claim_pid"; then claim=live; else claim=dead; fi
}
# claim_of N: claim and claim_pid of slot N's marker (none without a marker)
claim_of() {
  local f st="" p=""
  claim=none; claim_pid=""
  has_marker "$1" || return 0
  f=$(marker_fields "$1" 2>/dev/null) || f=""
  IFS=$'\037' read -r _ _ _ _ _ _ st p _ <<<"$f" || true
  claim_from "$st" "$p"
}
# claim_line N: the refusal of a command on a taking slot (decision 7 of iteration 34)
claim_line() {
  if [ "$claim" = live ]; then echo "slot $1 is being taken (process $claim_pid is still running); wait for the take to end"
  elif [ -n "$claim_pid" ]; then echo "slot $1 has a take that did not finish (process $claim_pid has ended); free it with --abandon $1"
  else echo "slot $1 has a take that did not finish (no process recorded); free it with --abandon $1"; fi
}
is_stamp() { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}$ ]]; }
# epoch_of YYYY-MM-DDTHH:MM:SS: seconds since 1970 with the time read as UTC, the arithmetic of stamp in lib/status.awk
epoch_of() {
  local s=$1 y m d era yoe doy doe
  y=$((10#${s:0:4})); m=$((10#${s:5:2})); d=$((10#${s:8:2}))
  if [ "$m" -le 2 ]; then y=$((y - 1)); fi
  era=$(( (y >= 0 ? y : y - 399) / 400 ))
  yoe=$((y - era * 400))
  doy=$(( (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1 ))
  doe=$((yoe * 365 + yoe / 4 - yoe / 100 + doy))
  echo $(( (era * 146097 + doe - 719468) * 86400 + 10#${s:11:2} * 3600 + 10#${s:14:2} * 60 + 10#${s:17:2} ))
}
# stalled_after: the threshold in minutes, worktrees.stalledAfterMinutes or 30 (an unusable value with one note)
stalled_after() {
  local rec kind val
  rec=$(printf '%s\n' "$JSON_FLAT" | LC_ALL=C awk -F '\t' '$1 == "worktrees.stalledAfterMinutes" { print $2 "\t" $3 }')
  kind=${rec%%$'\t'*}; val=${rec#*$'\t'}
  if [ -z "$rec" ] || [ "$kind" = null ]; then echo 30; return 0; fi
  if [ "$kind" = number ] && [[ "$val" =~ ^[1-9][0-9]{0,5}$ ]]; then echo "$val"; return 0; fi
  echo "slot: worktrees.stalledAfterMinutes must be a whole number of at least 1; using 30" >&2
  echo 30
}
dirty_count() { git -C "$1" status --porcelain | wc -l | tr -d ' '; }
# is_worktree DIR: DIR is the top of a git worktree (bug 129: a plain or broken directory is not, and dirty_count
# cannot judge it)
is_worktree() { local p; p=$(git -C "$1" rev-parse --show-prefix 2>/dev/null) && [ -z "$p" ]; }
# broken_line N DIR: the refusal of a command on a slot whose directory is no git worktree
broken_line() { echo "slot $1 is broken: $2 is not a git worktree (move what you need out of it, remove it and run git worktree prune)"; }
sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# pr_at_tip FLAT TIP: the first merged PR of gh's flat JSON, in the order gh printed them, whose head commit is TIP
# (the tip of the local branch), as PREFIX TAB number (PREFIX for pr_times); empty when none
pr_at_tip() {
  printf '%s\n' "$1" | LC_ALL=C awk -F '\t' -v tip="$2" '
    $1 ~ /^\[[0-9]+\]\.number$/ { k = $1; sub(/\]\.number$/, "", k); num[k] = $3 }
    $1 ~ /^\[[0-9]+\]\.headRefOid$/ { k = $1; sub(/\]\.headRefOid$/, "", k); oid[k] = $3; order[++cnt] = k }
    END { for (i = 1; i <= cnt; i++) if (oid[order[i]] == tip) { print order[i] "]\t" num[order[i]]; exit } }'
}
# on_branch N DIR BRANCH: the slot's worktree is on the marker's branch or detached (it holds no branch); on another
# branch one line on standard error and return 1 (bug 322: --release and --abandon never free a slot that holds
# another branch)
on_branch() {
  local cur
  cur=$(git -C "$2" symbolic-ref -q --short HEAD 2>/dev/null) || cur=""
  { [ -z "$cur" ] || [ "$cur" = "$3" ]; } && return 0
  echo "slot $1 is on $cur, not on its branch $3 (switch it back first: git -C '$2' switch $3)" >&2
  return 1
}

freed=0
# reap_all: free every busy slot whose PR has merged (see the header); prints one line per freed slot
reap_all() {
  local n dir branch tip tmpf errf flat pr prkey pr_from pr_to pr_issues fetched=0 freason ferr top
  top=$(last_slot)
  for ((n = 1; n <= top; n++)); do
    has_marker "$n" || continue
    # a take's claim (live or dead) is never judged, freed or switched
    if [ "$(marker_field "$n" state 2>/dev/null)" = taking ]; then continue; fi
    dir=$(slot_dir "$n")
    [ -d "$dir" ] || continue
    is_worktree "$dir" || continue
    [ "$(dirty_count "$dir")" -eq 0 ] || continue
    branch=$(marker_field "$n" branch)
    [ -n "$branch" ] || continue
    tip=$(git -C "$dir" rev-parse "refs/heads/$branch" 2>/dev/null) || continue
    if ! command -v gh >/dev/null 2>&1; then
      echo "slot $n: not checked for a merged PR (gh is not on the PATH)" >&2; continue
    fi
    tmpf=$(mktemp "${TMPDIR:-/tmp}/nightmill-slot.XXXXXX"); errf=$(mktemp "${TMPDIR:-/tmp}/nightmill-slot.XXXXXX")
    if ! gh_call pr list --state merged --head "$branch" --json number,headRefOid,createdAt,mergedAt,closingIssuesReferences > "$tmpf" 2> "$errf"; then
      echo "slot $n: not checked for a merged PR ($(head -n 1 "$errf"))" >&2
      rm -f "$tmpf" "$errf"; continue
    fi
    if ! flat=$(JSON_MODE=flat JSON_FILE="$tmpf" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" 2>/dev/null); then
      echo "slot $n: not checked for a merged PR (gh did not answer with JSON)" >&2
      rm -f "$tmpf" "$errf"; continue
    fi
    rm -f "$tmpf" "$errf"
    pr=$(pr_at_tip "$flat" "$tip")
    [ -n "$pr" ] || continue
    prkey=${pr%%$'\t'*}; pr=${pr#*$'\t'}
    if [ "$fetched" = 0 ]; then
      if ferr=$(git fetch origin "$base_branch" 2>&1); then fetched=1; else fetched=-1; freason=$(printf '%s\n' "$ferr" | head -n 1); fi
    fi
    if [ "$fetched" != 1 ]; then
      echo "slot $n: not checked for a merged PR (git fetch origin $base_branch failed: $freason)" >&2; continue
    fi
    git -C "$dir" switch --detach "origin/$base_branch" >/dev/null 2>&1 || continue
    git branch -D "$branch" >/dev/null 2>&1 || true
    rm -f "$(marker "$n")"
    IFS=$'\037' read -r pr_from pr_to pr_issues <<<"$(pr_times "$flat" "$prkey")" || true
    record free "$n" "$branch" reaped "" "" "$pr" "$pr_from" "$pr_to" "$pr_issues"
    echo "Slot $n is free (was $branch, PR #$pr), released automatically."
    freed=$((freed + 1))
  done
}

# warmup <slot> <dir>: runs the warm-up commands; on a failure returns 1 with the failing command's number in
# warm_idx and its exit code in warm_code (the hash of the lockfile, the read and the write of the stamp belong to
# the command)
warmup() {
  local n=$1 dir=$2 i=0 idx count where d cmd lf stamp hash have c
  warm_idx=0; warm_code=0
  [ "$skip" = 1 ] && return 0
  count=$(json_len worktrees.warmup)
  for ((idx = 0; idx < count; idx++)); do
    i=$((i + 1))
    take_step="warm-up $i"
    where="$dir"
    d=$(json_get "worktrees.warmup[$idx].dir")
    if [ -n "$d" ]; then where="$dir/$d"; fi
    cmd=$(json_get "worktrees.warmup[$idx].command")
    lf=$(json_get "worktrees.warmup[$idx].lockfile")
    stamp="$state/slot-$n.warmup-$i"
    hash=""
    if [ -n "$lf" ] && [ -f "$dir/$lf" ]; then
      c=0; hash=$(sha256 "$dir/$lf") || c=$?
      if [ "$c" != 0 ]; then warm_idx=$i; warm_code=$c; return 1; fi
      have=""
      if [ -f "$stamp" ]; then
        c=0; have=$(cat "$stamp") || c=$?
        if [ "$c" != 0 ]; then warm_idx=$i; warm_code=$c; return 1; fi
      fi
      if [ "$have" = "$hash" ]; then continue; fi
    fi
    echo "warm-up $i in $where: $cmd"
    c=0
    if [ "$runner_kind" = none ]; then
      (cd "$where" && bash -c "$cmd") || c=$?
    elif [ -n "$d" ]; then
      bash "$run_sh" --dir "$dir" --cd "$d" -- "$cmd" || c=$?
    else
      bash "$run_sh" --dir "$dir" -- "$cmd" || c=$?
    fi
    if [ "$c" != 0 ]; then warm_idx=$i; warm_code=$c; return 1; fi
    if [ -n "$hash" ]; then
      c=0; echo "$hash" > "$stamp" || c=1
      if [ "$c" != 0 ]; then warm_idx=$i; warm_code=$c; return 1; fi
    fi
  done
}

ports() { # key=value lines, in file order
  local k
  while IFS= read -r k; do
    if [ -n "$k" ]; then printf '%s=%s\n' "$k" "$(json_get "worktrees.ports.$k")"; fi
  done < <(json_keys worktrees.ports)
}

hints() { # slot dir branch
  local n=$1 dir=$2 branch=$3 line name p idx count
  echo
  echo "Slot $n is yours: $dir  (branch $branch)"
  echo "  cd '$dir'"
  while IFS='=' read -r name p; do
    [ -n "$name" ] && echo "  port $name: $((p + n))"
  done < <(ports)
  count=$(json_len worktrees.runHints)
  if [ "$count" -gt 0 ]; then
    echo "Run it next to other slots:"
    for ((idx = 0; idx < count; idx++)); do
      line=$(json_get "worktrees.runHints[$idx]")
      line=${line//\{slot\}/$n}
      while IFS='=' read -r name p; do
        [ -n "$name" ] && line=${line//\{port.$name\}/$((p + n))}
      done < <(ports)
      echo "  $line"
    done
  fi
}

# whole_key KEY LOW HIGH DEFAULT: the configuration's value of KEY when it is a whole number from LOW to HIGH, else
# DEFAULT (absent, null or unusable alike, without a note)
whole_key() {
  local rec kind val
  rec=$(printf '%s\n' "$JSON_FLAT" | K=$1 LC_ALL=C awk -F '\t' '$1 == ENVIRON["K"] { print $2 "\t" $3 }')
  kind=${rec%%$'\t'*}; val=${rec#*$'\t'}
  if [ -n "$rec" ] && [ "$kind" = number ] && [[ "$val" =~ ^[1-9][0-9]{0,8}$ ]] && [ "$val" -ge "$2" ] && [ "$val" -le "$3" ]; then
    echo "$val"
  else
    echo "$4"
  fi
}
# rc_refresher N INTERVAL CAP START BRANCH SINCE PARENT: the loop of --run-check (see the header); a subshell
rc_refresher() {
  local n=$1 interval=$2 cap_s=$3 start=$4 branch0=$5 since0=$6 parent=$7 last=$4 now f mk tmpr st
  local m_branch m_since m_skill m_role m_step m_reported m_state m_issue m_kind me
  # its own id, as $! gives it to slot.sh (BASHPID came with bash 4; macOS ships bash 3.2)
  me=${BASHPID:-$(exec sh -c 'echo "$PPID"')}
  mk=$(marker "$n"); tmpr="$state/slot-$n.refresh.$me.tmp"
  while :; do
    sleep 1
    # the stop tests come first: slot.sh gone ($$ is its id in this subshell), its parent gone, the cap
    kill -0 "$$" 2>/dev/null || exit 0
    if [ "$parent" -gt 1 ]; then kill -0 "$parent" 2>/dev/null || exit 0; fi
    ledger_clock; now=$ledger_s
    [ "$now" -lt $((start + cap_s)) ] || exit 0
    [ $((now - last)) -ge "$interval" ] || continue
    # a due refresh writes only over the marker of the start, finished and reported
    [ -f "$mk" ] || { last=$now; continue; }
    f=$(marker_fields "$n" 2>/dev/null) || { last=$now; continue; }
    m_branch=""; m_since=""; m_skill=""; m_role=""; m_step=""; m_reported=""; m_state=""; m_issue=""; m_kind=""
    IFS=$'\037' read -r m_branch m_since m_skill m_role m_step m_reported m_state _ m_issue m_kind <<<"$f" || true
    if [ -n "$m_state" ] || [ "$m_branch" != "$branch0" ] || [ "$m_since" != "$since0" ] || ! is_stamp "$m_reported"; then
      last=$now; continue
    fi
    if [ -n "${NIGHTMILL_CLOCK_FILE:-}" ]; then st=$(ledger_stamp "$now"); st=${st%Z}; else st=$(date +%Y-%m-%dT%H:%M:%S); fi
    json_marker_report "$n" "$m_branch" "$m_since" "$m_skill" "$m_role" "$m_step" "$st" "$m_issue" "$m_kind" > "$tmpr" || { rm -f "$tmpr"; continue; }
    # moved over the marker only while it still exists; a failed move is tried again on the next tick
    if [ -f "$mk" ] && mv -f "$tmpr" "$mk"; then last=$now; else rm -f "$tmpr"; fi
  done
}
# rc_cleanup: the EXIT trap of --run-check: the refresher is stopped and waited for, its temporary file removed
rc_cleanup() {
  trap '' INT TERM
  # a quiet run stopped by INT or TERM: one line, the file named (iteration 109)
  [ "$rc_intr" = 0 ] || [ -z "$rc_log" ] || echo "check: interrupted; the output so far is in $rc_log"
  if [ -n "$rc_pid" ]; then
    kill -TERM "$rc_pid" 2>/dev/null || true
    wait "$rc_pid" 2>/dev/null || true
    rm -f "$state/slot-$slot.refresh.$rc_pid.tmp" || true
    rc_pid=""
  fi
  # the paths file of the docs pass (iteration 126)
  if [ -n "$rc_docs" ]; then rm -f "$rc_docs" "$rc_docs.$$.tmp" 2>/dev/null || true; fi
}

# docs_key KEY DEFAULT: the configuration's value of KEY, DEFAULT when absent, trailing slashes removed (iteration 126)
docs_key() {
  local v
  if json_has "$1"; then v=$(json_get "$1"); else v=$2; fi
  while [ "${v%/}" != "$v" ]; do v=${v%/}; done
  printf '%s' "$v"
}
# is_docs_path PATH: true when PATH is a docs path (iteration 126, decision 2); dp_* are set by --run-check
is_docs_path() {
  case "$1" in .claude/*|.github/*) return 1 ;; esac
  [ "$1" != README.md ] || return 0
  if [ -n "$dp_changelog" ] && [ "$1" = "$dp_changelog" ]; then return 0; fi
  if [ -n "$dp_spec" ]; then case "$1" in "$dp_spec"/*) return 0 ;; esac; fi
  if [ -n "$dp_dec" ]; then case "$1" in "$dp_dec"/*) return 0 ;; esac; fi
  return 1
}

if [ "$run_check" = 1 ]; then
  # --run-check --slot N [--affected] [--quiet] (iteration 78, iteration 109): see the header
  # LEDGER_NOTED is read by ledger_clock (lib/ledger.sh): set, the check's output gets no note of the clock
  # shellcheck disable=SC2034
  LEDGER_NOTED=1
  n=$slot; dir=$(slot_dir "$n")
  [ -d "$dir" ] || { echo "slot $n has no worktree ($dir)" >&2; exit 1; }
  check_cmd=$(q verification.check)
  [ -n "$check_cmd" ] || { echo "verification.check is not set" >&2; exit 1; }
  if [ "$affected" = 1 ]; then check_cmd="$check_cmd --affected"; fi
  rc_docs=""; dp_all=0; dp_line=""
  if [ "$has_docs" = 1 ]; then
    # the docs pass (iteration 126): see the header
    if ! dp_full=$(git -C "$dir" rev-parse -q --verify "$docs_since^{commit}" 2>/dev/null); then
      echo "slot: --docs-since: $docs_since is not a commit" >&2; exit 1
    fi
    dp_short=$(git -C "$dir" rev-parse --short "$dp_full" 2>/dev/null) || dp_short=$dp_full
    dp_err=$(mktemp "${TMPDIR:-/tmp}/nightmill-slot.XXXXXX")
    if ! dp_diff=$(git -C "$dir" -c core.quotepath=off diff --name-only --no-renames "$dp_full" 2>"$dp_err") ||
       ! dp_new=$(git -C "$dir" -c core.quotepath=off ls-files --others --exclude-standard 2>"$dp_err"); then
      echo "slot: --docs-since: git could not list the changed paths: $(sed -n 1p "$dp_err")" >&2
      rm -f "$dp_err"; exit 1
    fi
    rm -f "$dp_err"
    dp_paths=$(printf '%s\n%s\n' "$dp_diff" "$dp_new" | sed '/^$/d' | LC_ALL=C sort -u)
    if [ -z "$dp_paths" ]; then
      echo "check: DOCS PASS: no path changed since $dp_short; no step runs"
      echo "DOCS PASS: nothing to check"
      exit 0
    fi
    dp_changelog=$(docs_key iterations.changelog docs/CHANGELOG.md)
    dp_spec=$(docs_key iterations.specDir docs/specs)
    dp_dec=$(docs_key iterations.decisionsDir docs/decisions)
    dp_k=0; dp_not=""
    while IFS= read -r p; do
      dp_k=$((dp_k + 1))
      if [ -z "$dp_not" ] && ! is_docs_path "$p"; then dp_not=$p; fi
    done <<<"$dp_paths"
    check_cmd="$check_cmd --affected"
    if [ -n "$dp_not" ]; then
      dp_line="check: DOCS PASS: $dp_not is not a docs path; the affected check of the branch follows"
      unset NIGHTMILL_CHECK_PATHS
    else
      dp_all=1
      if [ "$dp_k" = 1 ]; then dp_word=path; else dp_word=paths; fi
      dp_line="check: DOCS PASS: $dp_k changed $dp_word since $dp_short, all docs; the affected check of those paths follows"
    fi
  fi
  interval=$(( $(whole_key worktrees.reportRefreshMinutes 1 999999 5) * 60 ))
  cap_s=$(( $(whole_key limits.minutesPerIssue 1 10080 180) * 60 ))
  parent=$PPID
  rc_pid=""; rc_log=""; rc_intr=0
  if [ "$quiet" = 1 ]; then
    # the whole output goes to this file; one that cannot be written runs the check as without --quiet
    rc_log="$state/slot-$n.check.log"
    rc_awk="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/check-quiet.awk"
    if ! { mkdir -p "$state" && : > "$rc_log"; } 2>/dev/null; then
      echo "slot: cannot write $rc_log; the check's output follows in full" >&2
      rc_log=""
    fi
  fi
  # the marker of the start: refreshed only when it is a finished marker (an unusable one runs the check unrefreshed)
  rc_branch=""; rc_since=""; rc_state=""; rc_ok=0
  if has_marker "$n" && f=$(marker_fields "$n" 2>/dev/null); then
    IFS=$'\037' read -r rc_branch rc_since _ _ _ _ rc_state _ <<<"$f" || true
    [ -n "$rc_state" ] || rc_ok=1
  fi
  trap rc_cleanup EXIT
  trap 'rc_intr=1; exit 130' INT
  trap 'rc_intr=1; exit 143' TERM
  if [ "$dp_all" = 1 ]; then
    # the paths file: written beside it and moved into place, removed by rc_cleanup
    rc_docs="$state/slot-$n.docs-paths"
    if ! { mkdir -p "$state" && printf '%s\n' "$dp_paths" > "$rc_docs.$$.tmp" && mv -f "$rc_docs.$$.tmp" "$rc_docs"; } 2>/dev/null; then
      echo "slot: --docs-since: cannot write $rc_docs" >&2; exit 1
    fi
    export NIGHTMILL_CHECK_PATHS="$rc_docs"
  fi
  [ -z "$dp_line" ] || echo "$dp_line"
  if [ "$rc_ok" = 1 ]; then
    ledger_clock
    rc_refresher "$n" "$interval" "$cap_s" "$ledger_s" "$rc_branch" "$rc_since" "$parent" </dev/null >/dev/null 2>&1 &
    rc_pid=$!
  fi
  cd "$dir" || exit 1
  # the check, with bash -c in the slot, or through the runner (iteration 156, decision 9): the paths file of the docs
  # pass and the time record go in as copies, and the record the check leaves is moved back (a command, not a function:
  # the EXIT trap's line of an interrupted quiet run must not go into the file)
  rc_cmd=(bash -c "$check_cmd")
  if [ "$runner_kind" != none ]; then
    rc_cmd=(bash "$run_sh" --dir "$dir" --out "NIGHTMILL_CHECK_RECORD=$gitdir/nightmill-check.tsv")
    [ -z "$rc_docs" ] || rc_cmd+=(--in "NIGHTMILL_CHECK_PATHS=$rc_docs")
    rc_cmd+=(-- "$check_cmd")
  fi
  c=0
  if [ -n "$rc_log" ]; then
    "${rc_cmd[@]}" > "$rc_log" 2>&1 || c=$?
    rc_first=""
    [ "$c" != 125 ] || [ "$runner_kind" = none ] || IFS= read -r rc_first < "$rc_log" || true
    case $rc_first in
      "runner: cannot start:"*) printf '%s\n' "$rc_first" ;;
      *) awk -v file="$rc_log" -v code="$c" -f "$rc_awk" "$rc_log" ||
           echo "slot: the output could not be read; it is in $rc_log" >&2 ;;
    esac
  else
    "${rc_cmd[@]}" || c=$?
  fi
  exit "$c"
fi

if [ "$keep_fresh" = 1 ]; then
  # --keep-fresh --slot N (iteration 115): rc_refresher in the foreground, see the header
  # LEDGER_NOTED is read by ledger_clock (lib/ledger.sh): set, nothing is printed about the clock
  # shellcheck disable=SC2034
  LEDGER_NOTED=1
  n=$slot
  kf_branch=""; kf_since=""; kf_state=""; kf_ok=0
  if has_marker "$n" && f=$(marker_fields "$n" 2>/dev/null); then
    IFS=$'\037' read -r kf_branch kf_since _ _ _ _ kf_state _ <<<"$f" || true
    [ -n "$kf_state" ] || kf_ok=1
  fi
  [ "$kf_ok" = 1 ] || exit 0
  interval=$(( $(whole_key worktrees.reportRefreshMinutes 1 999999 5) * 60 ))
  cap_s=$(( $(whole_key limits.minutesPerIssue 1 10080 180) * 60 ))
  kf_parent=$PPID
  kf_cleanup() { rm -f "$state/slot-$n.refresh.$$.tmp" 2>/dev/null || true; }
  trap kf_cleanup EXIT
  trap 'exit 0' INT TERM
  ledger_clock
  rc_refresher "$n" "$interval" "$cap_s" "$ledger_s" "$kf_branch" "$kf_since" "$kf_parent" </dev/null >/dev/null 2>&1
  exit 0
fi

if [ "$capacity" = 1 ]; then
  { [ -z "$take" ] && [ "$release" = 0 ] && [ "$abandon" = 0 ] && [ "$status" = 0 ] && [ "$reap" = 0 ]; } || usage
  if [ "$clear" = 1 ] && { [ "$has_slots" = 1 ] || [ "$has_agents" = 1 ]; }; then usage; fi
  bad=0
  if [ "$has_slots" = 1 ] && ! valid_n "$set_slots"; then
    echo "capacity: --slot-count must be a whole number from 1 to 99, got \"$set_slots\"" >&2; bad=1
  fi
  if [ "$has_agents" = 1 ] && ! valid_n "$set_agents"; then
    echo "capacity: --agent-limit must be a whole number from 1 to 99, got \"$set_agents\"" >&2; bad=1
  fi
  [ "$bad" = 0 ] || exit 1
  was_slots=$count; was_agents=$agents; msg=""
  if [ "$clear" = 1 ]; then
    if [ -f "$cap" ]; then
      rm -f "$cap"
      live_slots=""; live_agents=""; resolve
      msg="capacity: cleared (slots $was_slots -> $count, agents $was_agents -> $agents)"
    else
      msg="capacity: nothing to clear"
    fi
  elif [ "$has_slots" = 1 ] || [ "$has_agents" = 1 ]; then
    if [ "$has_slots" = 1 ]; then live_slots=$set_slots; fi
    if [ "$has_agents" = 1 ]; then live_agents=$set_agents; fi
    # written to a temporary file in the same folder and moved over the old one: a reader never sees half a file
    mkdir -p "$state"
    tmpf=$(mktemp "$state/capacity.json.XXXXXX")
    {
      printf '{\n'
      if [ -n "$live_slots" ]; then printf '  "slots": %s,\n' "$live_slots"; fi
      if [ -n "$live_agents" ]; then printf '  "maxAgents": %s,\n' "$live_agents"; fi
      printf '  "since": %s\n}\n' "$(json_quote "$(date +%Y-%m-%dT%H:%M:%S)")"
    } > "$tmpf"
    mv -f "$tmpf" "$cap"
    resolve
    change() { if [ "$2" = "$3" ]; then echo "$1 $3 (unchanged)"; else echo "$1 $2 -> $3"; fi; }
    msg="capacity: "
    if [ "$has_slots" = 1 ]; then msg="$msg$(change slots "$was_slots" "$count")"; fi
    if [ "$has_slots" = 1 ] && [ "$has_agents" = 1 ]; then msg="$msg, "; fi
    if [ "$has_agents" = 1 ]; then msg="$msg$(change agents "$was_agents" "$agents")"; fi
  fi
  if [ "$porcelain" = 1 ]; then
    printf 'slots\t%s\t%s\t%s\n' "$count" "$slots_from" "$cfg_slots"
    printf 'agents\t%s\t%s\t%s\n' "$agents" "$agents_from" "$cfg_agents"
  elif [ -n "$msg" ]; then
    echo "$msg"
  else
    echo "slots: $count ($(from "$slots_from" "$cfg_slots"))"
    echo "agents: $agents ($(from "$agents_from" "$cfg_agents"))"
  fi
  exit 0
fi
if [ "$clear" = 1 ] || [ "$has_slots" = 1 ] || [ "$has_agents" = 1 ]; then usage; fi

if [ "$has_report" = 1 ]; then
  # --report <step> --slot N --skill <skill> --role <role> [--issue N] [--criterion <list>] [--round <r>]: rewrite the
  # marker of slot N with the report; the last three go only into the record
  if ! [[ "$slot" =~ ^[0-9]+$ ]] || [ $((10#$slot)) = 0 ]; then echo "report needs a slot number" >&2; exit 1; fi
  n=$((10#$slot))
  has_marker "$n" || { echo "slot $n is not in use" >&2; exit 1; }
  claim_of "$n"
  if [ "$claim" != none ]; then claim_line "$n" >&2; exit 1; fi
  name_ok() { [[ "$1" =~ ^[ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789][ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-]{0,39}$ ]]; }
  for what in step skill role; do
    case "$what" in step) v=$report ;; skill) v=$skill ;; role) v=$role ;; esac
    name_ok "$v" || { echo "report: the $what must be 1 to 40 letters, digits or -, got \"$v\"" >&2; exit 1; }
  done
  mk=$(marker "$n")
  json_load "$mk" 2>/dev/null || { echo "slot $n: the marker is not valid JSON" >&2; exit 1; }
  tmpr="$state/slot-$n.report.tmp"
  # the issue pair of the take is kept when it is usable (iteration 79)
  r_issue=""; r_kind=""
  if r_f=$(marker_fields "$n" 2>/dev/null); then IFS=$'\037' read -r _ _ _ _ _ _ _ _ r_issue r_kind <<<"$r_f" || true; fi
  json_marker_report "$n" "$(json_get branch)" "$(json_get since)" "$skill" "$role" "$report" "$(date +%Y-%m-%dT%H:%M:%S)" "$r_issue" "$r_kind" > "$tmpr"
  # the issue, the criterion and the round of the record's line; one that is not of its form is empty (iteration 143)
  re_ev_issue='^[1-9][0-9]*$'; re_ev_criterion='^[1-9][0-9]{0,3}(,[1-9][0-9]{0,3})*$'; re_ev_round='^(check-)?[0-9]{1,2}$'
  ev_notes=""
  not_usable() { ev_notes="${ev_notes}report: $1 is not usable; recorded without it"$'\n'; }
  given_twice() { ev_notes="${ev_notes}report: $1 is given twice; the first one counts"$'\n'; }
  if [ "$has_issue" = 0 ]; then issue=$r_issue
  elif ! [[ "$issue" =~ $re_ev_issue ]]; then issue=""; not_usable --issue; fi
  [ "$issue_twice" = 0 ] || given_twice --issue
  if [ "$has_criterion" = 1 ] && ! { [[ "$criterion" =~ $re_ev_criterion ]] && [ "${#criterion}" -le 40 ]; }; then
    criterion=""; not_usable --criterion
  fi
  [ "$criterion_twice" = 0 ] || given_twice --criterion
  if [ "$has_round" = 1 ] && ! [[ "$round" =~ $re_ev_round ]]; then round=""; not_usable --round; fi
  [ "$round_twice" = 0 ] || given_twice --round
  # moved over the marker only while it still exists: a report never brings back a released slot
  if [ -f "$mk" ]; then
    mv -f "$tmpr" "$mk"
    record step "$n" "$(json_get branch)" "$report" "$skill" "$role" "$criterion" "$round" "" "$issue"
  else
    rm -f "$tmpr"
  fi
  # the notes only after a report that was made; a standard error that cannot be written changes nothing
  printf '%s' "$ev_notes" >&2 || true
  exit 0
fi

if [ "$status" = 1 ] && [ "$porcelain" = 1 ]; then
  # A free slot: <n> TAB free. A busy slot, twelve fields: <n> TAB busy TAB <branch> TAB <since> TAB <retiring> TAB
  # <agent> TAB <skill> TAB <role> TAB <step> TAB <reported> TAB <issue> TAB <issue kind>; the last two (iteration 79)
  # empty without a usable pair; a reader ignores fields after those it knows; retiring for a busy slot above the count, else empty;
  # agent: running, stalled or unknown (see the header). A take's claim (iteration 34) is a busy line with the agent
  # unknown, empty skill, role and reported, and the step taking while its take runs or take-died once it has ended
  threshold=$(( $(stalled_after) * 60 ))
  if [ -n "${NIGHTMILL_NOW:-}" ]; then now=$NIGHTMILL_NOW; else now=$(epoch_of "$(date +%Y-%m-%dT%H:%M:%S)"); fi
  top=$(last_slot)
  for ((i = 1; i <= top; i++)); do
    if has_marker "$i"; then
      m_branch=""; m_since=""; m_skill=""; m_role=""; m_step=""; m_reported=""; m_state=""; m_pid=""; m_issue=""; m_kind=""
      # a marker that is not a JSON object is a busy slot with empty fields and one note (iteration 57, #329)
      if m_fields=$(marker_fields "$i"); then :; else m_fields=""; echo "slot $i: the marker is not a JSON object" >&2; fi
      IFS=$'\037' read -r m_branch m_since m_skill m_role m_step m_reported m_state m_pid m_issue m_kind <<<"$m_fields" || true
      claim_from "${m_state:-}" "${m_pid:-}"
      if [ "$claim" != none ]; then
        m_skill=""; m_role=""; m_reported=""
        if [ "$claim" = live ]; then m_step="taking"; else m_step="take-died"; fi
      fi
      retiring=""; if [ "$i" -gt "$count" ]; then retiring=retiring; fi
      agent=unknown
      if is_stamp "${m_reported:-}"; then
        age=$((now - $(epoch_of "$m_reported"))); if [ "$age" -lt 0 ]; then age=0; fi
        if [ "$age" -le "$threshold" ]; then agent=running; else agent=stalled; fi
      fi
      printf '%s\tbusy\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$i" "${m_branch:-}" "${m_since:-}" "$retiring" "$agent" \
        "${m_skill:-}" "${m_role:-}" "${m_step:-}" "${m_reported:-}" "${m_issue:-}" "${m_kind:-}"
    elif [ "$i" -le "$count" ]; then
      printf '%s\tfree\n' "$i"
    fi
  done
  exit 0
fi

if [ "$status" = 1 ]; then
  echo "slots = $count  root = $root"
  echo "capacity: slots $count ($(from "$slots_from" "$cfg_slots")), agents $agents ($(from "$agents_from" "$cfg_agents"))"
  top=$(last_slot)
  for ((i = 1; i <= top; i++)); do
    if [ "$i" -gt "$count" ] && ! has_marker "$i"; then continue; fi
    dir=$(slot_dir "$i")
    where="not created yet"
    if [ -d "$dir" ]; then if is_worktree "$dir"; then where="ready"; else where="broken"; fi; fi
    busy="free"
    if has_marker "$i"; then
      # one read of the marker; one that is not a JSON object is a busy slot (iteration 57, #329)
      if m_fields=$(marker_fields "$i"); then
        m_branch=""; m_since=""; m_state=""; m_pid=""
        IFS=$'\037' read -r m_branch m_since _ _ _ _ m_state m_pid _ <<<"$m_fields" || true
        claim_from "${m_state:-}" "${m_pid:-}"
        case "$claim" in
          none) busy="busy: $m_branch since $m_since" ;;
          live) busy="taking: $m_branch since $m_since (process $claim_pid)" ;;
          *) if [ -n "$claim_pid" ]; then what="process $claim_pid has ended"; else what="no process recorded"; fi
             busy="taking: $m_branch since $m_since ($what; free it with --abandon $i)" ;;
        esac
      else
        busy="busy: (the marker is not a JSON object)"
      fi
    fi
    if [ "$i" -gt "$count" ]; then busy="$busy (retiring)"; fi
    dirty=""
    if [ "$where" = broken ]; then
      dirty="  (not a git worktree)"
    elif [ -d "$dir" ]; then
      n=$(dirty_count "$dir")
      [ "$n" -gt 0 ] && dirty="  ($n uncommitted files)"
    fi
    printf 'slot %s  %-15s %s%s\n' "$i" "$where" "$busy" "$dirty"
  done
  exit 0
fi

if [ "$reap" = 1 ]; then
  mkdir -p "$state"
  reap_all
  [ "$freed" -gt 0 ] || echo "No slot freed."
  exit 0
fi

# claim_slot N: claims slot N for the take (see Claim in the header): the complete taking marker is written to a
# temporary file and given the marker's name only if no marker exists. Returns 1 when another take has the slot;
# exits 1 when the claim cannot be written or published.
claim_slot() {
  local n=$1 tmpc mk c=0 lerr g=0
  tmpc="$state/slot-$n.claim.$me.tmp"; mk=$(marker "$n")
  claim_since=$(date +%Y-%m-%dT%H:%M:%S)
  ledger_clock; claim_at=$ledger_s
  # what the interruption handler needs: the slot, the temporary file and the claim's text (decision 3 of iteration 36)
  claim_n=$n; claim_mk=$mk; claim_tmp=$tmpc
  claim_text=$(json_marker_taking "$n" "$take" "$claim_since" "$me" "$issue" "$issue_kind")
  ( set -C; json_marker_taking "$n" "$take" "$claim_since" "$me" "$issue" "$issue_kind" > "$tmpc" ) || c=$?
  if [ "$c" != 0 ]; then
    trap ':' INT TERM
    rm -f "$tmpc"
    echo "claim failed (exit $c); slot $n was not claimed" >&2; exit 1
  fi
  # for the tests only: hold every take here until the file exists (60 s at most)
  if [ -n "${NIGHTMILL_CLAIM_GATE:-}" ]; then
    while [ ! -e "$NIGHTMILL_CLAIM_GATE" ] && [ "$g" -lt 600 ]; do g=$((g + 1)); sleep 0.1; done
  fi
  if lerr=$(ln "$tmpc" "$mk" 2>&1); then
    # the second name may stay while a reader holds the marker open on Windows; no command reads it
    rm -f "$tmpc" || true
    return 0
  fi
  if [ -e "$mk" ]; then rm -f "$tmpc"; return 1; fi
  trap ':' INT TERM
  rm -f "$tmpc"
  echo "slot $n: could not claim ($(printf '%s\n' "$lerr" | head -n 1))" >&2; exit 1
}
# the take's own marker changes are tried this often, this many seconds apart (see Retries in the header)
marker_tries=21
# a reused branch more than this many commits behind the base ref gets the Behind line (see Behind in the header)
behind_limit=20
marker_pause=0.25
# retry_marker <command> <args...>: runs the command until it succeeds, at most marker_tries times, marker_pause
# apart, printing nothing for a failed try; returns the last try's status and, on failure, writes its text to
# standard error
retry_marker() {
  local t=1 rc out
  while :; do
    rc=0; out=$("$@" 2>&1) || rc=$?
    [ "$rc" != 0 ] || return 0
    [ "$t" -lt "$marker_tries" ] || break
    t=$((t + 1)); sleep "$marker_pause"
  done
  [ -z "$out" ] || printf '%s\n' "$out" >&2
  return "$rc"
}
# leave_claim: the claim stays, rewritten without its pid, so that it is dead at once and --abandon frees it
leave_claim() {
  local tmpl="$state/slot-$n.left.$me.tmp"
  if ( set -C; json_marker_taking "$n" "$take" "$claim_since" "" "$issue" "$issue_kind" > "$tmpl" ); then
    retry_marker mv -f "$tmpl" "$mk" || rm -f "$tmpl"
  else
    rm -f "$tmpl"
  fi
}
# restore_take <step> <code> [<signal>]: after a failed step, or with the signal after an interruption (iteration 36),
# put the slot back as it was and remove the claim; exits 1, or 130 for INT and 143 for TERM
restore_take() {
  trap ':' INT TERM
  local step=$1 code=$2 sig=${3:-} ok=1 cur_head cur_branch tip what rc=1
  what="failed (exit $code)"
  if [ -n "$sig" ]; then
    what="interrupted ($sig)"
    if [ "$sig" = TERM ]; then rc=143; else rc=130; fi
  fi
  if [ "$created" = 1 ]; then
    git worktree remove --force "$dir" || ok=0
  elif [ "$recorded" = 1 ]; then
    if [ "$(dirty_count "$dir")" -gt 0 ]; then
      echo "slot $n has uncommitted files: $dir (commit, stash or discard them first)" >&2; ok=0
    else
      cur_head=$(git -C "$dir" rev-parse HEAD 2>/dev/null) || cur_head=""
      cur_branch=$(git -C "$dir" symbolic-ref -q --short HEAD 2>/dev/null) || cur_branch=""
      if [ "$cur_head" != "$old_head" ] || [ "$cur_branch" != "$old_branch" ]; then
        if [ -n "$old_branch" ]; then git -C "$dir" switch "$old_branch" || ok=0
        else git -C "$dir" switch --detach "$old_head" || ok=0; fi
      fi
    fi
  fi
  if [ "$ok" = 1 ] && [ "$recorded" = 1 ] && [ "$had_branch" = 0 ]; then
    tip=$(git -C "$main" rev-parse --verify -q "refs/heads/$take" 2>/dev/null) || tip=""
    if [ -n "$tip" ] && [ "$tip" = "$base_commit" ]; then git -C "$main" branch -D "$take" || ok=0; fi
  fi
  if [ "$ok" = 1 ]; then retry_marker rm -f "$mk" || ok=0; fi
  if [ "$ok" = 1 ]; then echo "$step $what; slot $n is free again" >&2; exit "$rc"; fi
  leave_claim
  echo "$step $what; slot $n could not be put back and stays claimed: free it with --abandon $n" >&2
  exit "$rc"
}
# own_claim: slot claim_n's marker holds byte for byte the claim this take wrote (decision 3 of iteration 36)
own_claim() {
  local cur
  [ -n "$claim_text" ] && [ -f "$claim_mk" ] || return 1
  cur=$(cat "$claim_mk" 2>/dev/null) || return 1
  [ "$cur" = "$claim_text" ]
}
# on_signal <INT|TERM>: the take was interrupted after the trap was set (see Interruption in the header)
on_signal() {
  trap ':' INT TERM
  local sig=$1 rc=130 what
  if [ "$sig" = TERM ]; then rc=143; fi
  what="interrupted ($sig)"
  if [ "$take_step" = "write marker" ]; then
    if own_claim; then
      rm -f "$state/slot-$n.take.tmp" || true
      leave_claim
      echo "write marker $what; slot $n stays claimed: free it with --abandon $n" >&2
    else
      echo "write marker $what; slot $n is taken (branch $take): free it with --abandon $n if it is not used" >&2
    fi
    exit "$rc"
  fi
  if ! own_claim; then
    if [ -n "$claim_tmp" ]; then rm -f "$claim_tmp" || true; fi
    echo "claim $what; no slot was claimed" >&2
    exit "$rc"
  fi
  n=$claim_n; mk=$claim_mk; dir=$(slot_dir "$n")
  # a worktree counts as created by the take when it did not exist before step 3 and exists now
  if [ "$had_dir" = 0 ] && [ -d "$dir" ]; then created=1; fi
  restore_take "$take_step" "" "$sig"
}
# finish_take: the finished marker over the claim, then the hints
finish_take() {
  local tmpt="$state/slot-$n.take.tmp" c=0
  json_marker "$n" "$take" "$(date +%Y-%m-%dT%H:%M:%S)" "$issue" "$issue_kind" > "$tmpt" || c=$?
  if [ "$c" = 0 ]; then retry_marker mv -f "$tmpt" "$mk" || c=$?; fi
  if [ "$c" = 0 ]; then trap - INT TERM; fi
  if [ "$c" != 0 ]; then
    trap ':' INT TERM
    rm -f "$tmpt"
    leave_claim
    echo "write marker failed (exit $c); slot $n stays claimed: free it with --abandon $n" >&2; exit 1
  fi
  ledger_clock
  ledger_append "$ledger" take "$(ledger_stamp "$ledger_s")" "$n" "$take" take "" "" "" "$(ledger_stamp "$claim_at")" "$(ledger_stamp "$ledger_s")" ""
  hints "$n" "$dir" "$take"
  if [ -n "$behind_k" ] && [ "$behind_k" -gt "$behind_limit" ]; then
    echo "Behind: $take is $behind_k commits behind $base (more than $behind_limit); it was reused as it is, not rebased."
  fi
}

if [ -n "$take" ]; then
  mkdir -p "$state"
  reap_all
  me=$(my_pid)
  claim_since=""
  n=$slot
  mk=""; dir=""
  created=0; recorded=0; old_head=""; old_branch=""; had_branch=1; base_commit=""; behind_k=""
  # the interruption handler (iteration 36): armed from the first claim attempt to the finished marker
  claim_n=0; claim_mk=""; claim_tmp=""; claim_text=""; had_dir=""; take_step=claim
  trap 'on_signal INT' INT
  trap 'on_signal TERM' TERM
  # 1 pick and claim
  if [ "$n" = 0 ]; then
    for ((i = 1; i <= count; i++)); do
      has_marker "$i" && continue
      if claim_slot "$i"; then n=$i; break; fi
    done
    [ "$n" != 0 ] || { trap ':' INT TERM; echo "all $count slots are busy; see slot.sh --status" >&2; exit 1; }
  else
    { [ "$n" -ge 1 ] && [ "$n" -le "$count" ]; } || { trap ':' INT TERM; echo "slot must be 1..$count" >&2; exit 1; }
    if has_marker "$n"; then trap ':' INT TERM; echo "slot $n is busy" >&2; exit 1; fi
    claim_slot "$n" || { trap ':' INT TERM; echo "slot $n is busy" >&2; exit 1; }
  fi
  mk=$(marker "$n"); dir=$(slot_dir "$n")

  # 2 fetch, at most 3 attempts, 1 s apart
  take_step="git fetch"
  for attempt in 1 2 3; do
    c=0; git fetch origin "$base_branch" || c=$?
    if [ "$c" = 0 ]; then break; fi
    if [ "$attempt" -lt 3 ]; then sleep 1; fi
  done
  [ "$c" = 0 ] || restore_take "git fetch" "$c"

  # 3 the worktree
  take_step="git worktree add"
  if [ -d "$dir" ]; then had_dir=1; else had_dir=0; fi
  if [ ! -d "$dir" ]; then
    c=0; git worktree add --detach "$dir" "$base" || c=$?
    [ "$c" = 0 ] || restore_take "git worktree add" "$c"
    created=1
  elif ! is_worktree "$dir"; then
    trap ':' INT TERM
    retry_marker rm -f "$mk" || leave_claim
    broken_line "$n" "$dir" >&2; exit 1
  elif [ "$(dirty_count "$dir")" -gt 0 ]; then
    trap ':' INT TERM
    retry_marker rm -f "$mk" || leave_claim
    echo "slot $n has uncommitted files; deal with them first: $dir" >&2; exit 1
  fi

  # 4 what the restore puts back
  take_step="git switch"
  c=0; old_head=$(git -C "$dir" rev-parse HEAD) || c=$?
  [ "$c" = 0 ] || restore_take "git switch" "$c"
  c=0; old_branch=$(git -C "$dir" symbolic-ref -q --short HEAD) || c=$?
  case "$c" in 0) ;; 1) old_branch="" ;; *) restore_take "git switch" "$c" ;; esac
  c=0; git -C "$dir" show-ref --verify --quiet "refs/heads/$take" || c=$?
  case "$c" in 0) had_branch=1 ;; 1) had_branch=0 ;; *) restore_take "git switch" "$c" ;; esac
  if [ "$had_branch" = 0 ]; then
    c=0; base_commit=$(git -C "$dir" rev-parse "$base^{commit}") || c=$?
    [ "$c" = 0 ] || restore_take "git switch" "$c"
  fi
  recorded=1

  # 5 switch
  c=0
  if [ "$had_branch" = 1 ]; then
    git -C "$dir" switch "$take" || c=$?
  else
    git -C "$dir" switch -c "$take" --no-track "$base" || c=$?
  fi
  [ "$c" = 0 ] || restore_take "git switch" "$c"
  # how far a reused branch is behind the base ref (see Behind in the header); a failed count is only a note
  if [ "$had_branch" = 1 ]; then
    c=0; behind_out=$(git -C "$dir" rev-list --count "HEAD..$base" 2>&1) || c=$?
    if [ "$c" = 0 ] && [[ "$behind_out" =~ ^[0-9]+$ ]]; then
      behind_k=$behind_out
    else
      echo "slot: could not count the commits $take is behind $base (${behind_out%%$'\n'*})" >&2
    fi
  fi

  # 6 warm-up
  warmup "$n" "$dir" || restore_take "warm-up $warm_idx" "$warm_code"

  # 7 finish
  take_step="write marker"
  finish_take
  exit 0
fi

if [ "$release" != 0 ]; then
  n=$release
  has_marker "$n" || { echo "slot $n is not in use" >&2; exit 1; }
  claim_of "$n"
  if [ "$claim" != none ]; then claim_line "$n" >&2; exit 1; fi
  dir=$(slot_dir "$n")
  branch=$(marker_field "$n" branch)
  is_worktree "$dir" || { broken_line "$n" "$dir" >&2; exit 1; }
  [ "$(dirty_count "$dir")" -eq 0 ] || { echo "slot $n has uncommitted files: $dir" >&2; exit 1; }
  on_branch "$n" "$dir" "$branch" || exit 1
  tip=$(git -C "$dir" rev-parse "refs/heads/$branch") || { echo "git rev-parse failed" >&2; exit 1; }
  # a failed git or gh call: its own text, then one line of ours, exit 1 (iteration 57, #329)
  git fetch origin "$base_branch" || { echo "git fetch failed" >&2; exit 1; }
  prjson=$(gh_call pr list --state merged --head "$branch" --json number,headRefOid,createdAt,mergedAt,closingIssuesReferences) || { echo "gh pr list failed" >&2; exit 1; }
  tmpf=$(mktemp "${TMPDIR:-/tmp}/nightmill-slot.XXXXXX"); printf '%s\n' "$prjson" > "$tmpf"
  flat=$(JSON_MODE=flat JSON_FILE="$tmpf" LC_ALL=C awk -f "$JSON_LIB_DIR/json.awk" 2>/dev/null) || flat=""
  rm -f "$tmpf"
  # the merged PR whose head commit is the branch tip, as the reap chooses it (bug 322)
  pr=$(pr_at_tip "$flat" "$tip")
  [ -n "$pr" ] || { echo "no merged PR for $branch. Merge it first, or free the slot with --abandon $n." >&2; exit 1; }
  prkey=${pr%%$'\t'*}; merged=${pr#*$'\t'}
  git -C "$dir" switch --detach "origin/$base_branch" || { echo "git switch failed" >&2; exit 1; }
  # a branch that cannot be deleted (in use elsewhere) does not keep the slot busy; git's error stays visible
  git branch -D "$branch" || true
  rm -f "$(marker "$n")"
  IFS=$'\037' read -r pr_from pr_to pr_issues <<<"$(pr_times "$flat" "$prkey")" || true
  record free "$n" "$branch" released "" "" "$merged" "$pr_from" "$pr_to" "$pr_issues"
  echo "Slot $n is free (was $branch, PR #$merged)."
  exit 0
fi

if [ "$abandon" != 0 ]; then
  n=$abandon
  has_marker "$n" || { echo "slot $n is not in use" >&2; exit 1; }
  claim_of "$n"
  if [ "$claim" = live ]; then claim_line "$n" >&2; exit 1; fi
  dir=$(slot_dir "$n")
  branch=$(marker_field "$n" branch)
  if [ "$claim" = dead ]; then
    # a take that did not finish: freed after the same checks, the local branch is kept
    if [ -d "$dir" ]; then
      is_worktree "$dir" || { broken_line "$n" "$dir" >&2; exit 1; }
      [ "$(dirty_count "$dir")" -eq 0 ] || { echo "slot $n has uncommitted files: $dir (commit, stash or discard them first)" >&2; exit 1; }
      git -C "$dir" switch --detach "$base" || { echo "git switch failed" >&2; exit 1; }
    fi
    rm -f "$(marker "$n")"
    echo "Slot $n is free (was $branch, a take that did not finish; the local branch is kept, delete it yourself if unwanted)."
    exit 0
  fi
  # a removed directory has nothing to switch (bug 129); one that is no worktree is refused
  if [ -d "$dir" ]; then
    is_worktree "$dir" || { broken_line "$n" "$dir" >&2; exit 1; }
    [ "$(dirty_count "$dir")" -eq 0 ] || { echo "slot $n has uncommitted files: $dir (commit, stash or discard them first)" >&2; exit 1; }
    on_branch "$n" "$dir" "$branch" || exit 1
    git -C "$dir" switch --detach "$base" || { echo "git switch failed" >&2; exit 1; }
  fi
  rm -f "$(marker "$n")"
  record free "$n" "$branch" abandoned "" "" "" "" "" ""
  echo "Slot $n is free (was $branch; the local branch is kept, delete it yourself if unwanted)."
  exit 0
fi

usage
