#!/usr/bin/env bash
# scripts/pr-body.sh - the pull request body of /next and /fix, from code (nightmill, iteration 119, #546). The rules
# and the texts are in docs/specs/iteration-119-pr-body-command.md (decisions 1 to 10, 12 and 13); the line of the
# implementer's launches in docs/specs/iteration-122-fewer-implementer-launches.md (decision 7).
#
#   pr-body.sh --start --dir <dir> --issue <n> --skill next --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>]
#   pr-body.sh --start --dir <dir> --issue <n> --skill fix [--again]
#   pr-body.sh --add --dir <dir> --issue <n>            # the entries on standard input, one "<key> <value>" per line
#   pr-body.sh --build --dir <dir> --issue <n>
#   pr-body.sh --findings --issue <n> --pr <pr>         # in a checkout of the project
#   pr-body.sh --granted-round --dir <dir> --issue <n> --skill next|fix|spec --pr <pr>   # the round's entries on standard input
#   pr-body.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# --start begins the run's results file, <git-path>/nightmill/pr-results-<n>.txt in the checkout's own git folder.
# With --again, for a bug that continues on a grant (iteration 148, #528, decision 9), it keeps the tester's, the fixer's
# and the lane's entries of the stopped run and drops the others; without results to keep it is exit 4.
# --add adds the facts the run has, as the run goes. --build writes the body, <git-path>/nightmill/pr-body-<n>.md, with
# the Criteria met or Verdict line printed by verdict.sh and the closing line the rules allow; a part that is not the
# last is scanned with parts.sh first. A missing result is named, and no body is written.
# --findings and --granted-round (iteration 150, #712, docs/specs/iteration-150-one-more-run-rounds.md, decision 5) read the
# body of the open pull request with one gh pr view; the other modes run no gh. --findings prints round, granted, blocking,
# disputes, stands and verdict, one "<name><TAB><value>" line each, then the open blocking lines. --granted-round writes the
# body with the granted round in it to the body file; it needs no results file. Their exit 3: a body that is not of the
# form, or entries that do not fit it (a round the body has already, no review); 2: the body could not be read.
# Exit: 0 done; 1 the scan of a part found a closing keyword; 2 a usage error (standard error), an entry of no known key
# or form, verdict.sh's facts that cannot occur, or a stop that could not read; 3 a result missing or malformed; 4 no
# results of the issue on this branch. Every line goes to standard output, but the usage error and the note of the
# configuration's fallback.
# It writes only the results file and the body file; the computation is in lib/prbody.awk.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; regular expressions in variables.
set -uo pipefail
LC_ALL=C
export LC_ALL
GIT_OPTIONAL_LOCKS=0
export GIT_OPTIONAL_LOCKS
usage_text="usage: pr-body.sh --start --dir <dir> --issue <n> --skill next|fix [--iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>]] [--again] | --add --dir <dir> --issue <n> | --build --dir <dir> --issue <n> | --findings --issue <n> --pr <pr> | --granted-round --dir <dir> --issue <n> --skill next|fix|spec --pr <pr>"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

# --- the words (decision 1): a usage error is decided from them alone ---
re_issue='^[1-9][0-9]{0,8}$'
re_iter='^[1-9][0-9]{0,5}$'
re_num4='^[1-9][0-9]{0,3}$'
re_list='^[1-9][0-9]{0,3}(,[1-9][0-9]{0,3})*$'

mode=""; dir=""; issue=""; skill=""; iter=""; of=""; part=""; parts=""; list=""; again=""; pr=""
seen=" "
while [ $# -gt 0 ]; do
  case "$1" in
    --start|--add|--build|--findings|--granted-round)
      [ -z "$mode" ] || usage
      mode=${1#--} ;;
    --again)
      [ -z "$again" ] || usage
      again=1 ;;
    --dir|--issue|--skill|--iteration|--of|--part|--parts|--list|--pr)
      [ $# -ge 2 ] || usage
      case "$2" in --*) usage ;; esac
      case "$seen" in *" $1 "*) usage ;; esac
      seen="$seen$1 "
      v=$2
      case "$1" in
        --dir) case "$v" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) dir=$v ;; *) usage ;; esac ;;
        --issue) [[ $v =~ $re_issue ]] || usage; issue=$v ;;
        --pr) [[ $v =~ $re_issue ]] || usage; pr=$v ;;
        --skill) case "$v" in next|fix|spec) skill=$v ;; *) usage ;; esac ;;
        --iteration) [[ $v =~ $re_iter ]] || usage; iter=$((10#$v)) ;;
        --of) [[ $v =~ $re_num4 ]] || usage; of=$((10#$v)) ;;
        --part) case "$v" in [1-9]) part=$v ;; *) usage ;; esac ;;
        --parts) case "$v" in [2-9]) parts=$v ;; *) usage ;; esac ;;
        --list) { [ "$v" = none ] || [[ $v =~ $re_list ]]; } || usage; list=$v ;;
      esac
      shift ;;
    *) usage ;;
  esac
  shift
done
[ -n "$mode" ] || usage
has() { case "$seen" in *" $1 "*) return 0 ;; esac; return 1; }
only() {
  local f ok w
  for f in $seen; do
    ok=""
    for w in "$@"; do [ "$f" != "$w" ] || ok=1; done
    [ -n "$ok" ] || usage
  done
}
has --issue || usage
[ "$mode" = findings ] || has --dir || usage
[ "$skill" != spec ] || [ "$mode" = granted-round ] || usage
[ -z "$again" ] || { [ "$mode" = start ] && [ "$skill" = fix ]; } || usage
case "$mode" in
  start)
    has --skill || usage
    if [ "$skill" = next ]; then
      has --iteration && has --of || usage
      if has --part || has --parts || has --list; then
        has --part && has --parts && has --list || usage
        [ "$part" -le "$parts" ] || usage
        if [ "$list" != none ]; then
          listed=","
          IFS=, read -r -a items <<< "$list"
          for k in "${items[@]}"; do
            [ "$((10#$k))" -le "$of" ] || usage
            case "$listed" in *",$((10#$k)),"*) usage ;; esac
            listed="$listed$((10#$k)),"
          done
        fi
      fi
    else
      only --dir --issue --skill
    fi ;;
  findings) only --issue --pr; has --pr || usage ;;
  granted-round) only --dir --issue --skill --pr; has --skill && has --pr || usage ;;
  *) only --dir --issue ;;
esac

TAB=$'\t'
here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)

stop_read() { echo "Stopped: pr-body.sh could not read $dir: $1. Nothing was changed."; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-pr-body.XXXXXX") || stop_read "mktemp failed"
tmpfile=""
trap 'rm -rf "$work"; [ -z "$tmpfile" ] || rm -f "$tmpfile"' EXIT

# --- the body of the open pull request, for --findings and --granted-round (iteration 150, decision 5) ---
body_unread() { echo "Stopped: pr-body.sh could not read the body of PR #$pr: $1. Nothing was changed."; exit 2; }
# pr_body: the body in $work/pr, without control characters but a tab
pr_body() {
  local rc=0 e
  # shellcheck source=scripts/lib/json.sh
  . "$here/lib/json.sh"
  # shellcheck source=scripts/lib/baseconfig.sh
  . "$here/lib/baseconfig.sh"
  # shellcheck source=scripts/lib/gh.sh
  . "$here/lib/gh.sh"
  TMPDIR=$work
  export TMPDIR
  base_config "$dir" || body_unread "$base_cfg_stop"
  [ -z "$base_cfg_note" ] || echo "$base_cfg_note" >&2
  v=""
  if [ -f "$base_cfg_file" ]; then
    if ! e=$(json_load "$base_cfg_file" 2>&1); then body_unread "$e"; fi
    json_load "$base_cfg_file"
    v=$(json_get github.ghTimeoutSeconds)
  fi
  gh_timeout_set "$v"
  (cd "$dir" && gh_call pr view "$pr" --json body --jq .body) > "$work/raw" 2> "$work/raw.e" || rc=$?
  if [ "$rc" != 0 ]; then
    e=$(sed -n '1p' "$work/raw.e"); e=${e//$'\r'/}
    body_unread "${e:-exit $rc}"
  fi
  tr -d '\000-\010\013-\037\177' < "$work/raw" > "$work/pr" || body_unread "the answer could not be written"
}
if [ "$mode" = findings ]; then
  dir=$(git rev-parse --show-toplevel 2> /dev/null) || dir=""
  [ -n "$dir" ] || body_unread "not in a checkout of the project"
  pr_body
  awk -v ISSUE="$issue" -v PR="$pr" -v MODE=findings -f "$here/lib/prbody.awk" "$work/pr" > "$work/facts"
  rc=$?
  [ "$rc" = 0 ] || [ "$rc" = 3 ] || body_unread "awk ended with $rc"
  cat "$work/facts"
  exit "$rc"
fi

# G <args...>: git -C <dir> <args...>; standard output in $work/o, G_OUT (without \r), G_RC and G_ERR (its first line
# of standard error, or "exit <c>")
G() {
  git -C "$dir" "$@" > "$work/o" 2> "$work/e" < /dev/null
  G_RC=$?
  G_OUT=$(tr -d '\000\r' < "$work/o")
  G_ERR=$(sed -n '1p' "$work/e")
  G_ERR=${G_ERR//$'\r'/}
  [ -n "$G_ERR" ] || G_ERR="exit $G_RC"
}
git_failed() { stop_read "git $1 failed: $G_ERR"; }

# the top of a git working tree, before any other git call
G rev-parse --show-prefix
[ "$G_RC" = 0 ] && [ -z "$G_OUT" ] || stop_read "not the top of a git working tree"
G symbolic-ref -q --short HEAD
[ "$G_RC" = 0 ] || [ "$G_RC" = 1 ] || git_failed symbolic-ref
branch=$G_OUT
[ -n "$branch" ] || stop_read "not on a branch"
G rev-parse --path-format=absolute --git-path nightmill
[ "$G_RC" = 0 ] && [ -n "$G_OUT" ] || git_failed rev-parse
nmd=$G_OUT
results="$nmd/pr-results-$issue.txt"
bodyfile="$nmd/pr-body-$issue.md"
header="nightmill pr results 1"

# put <file> <target>: the file moved over the target (a reader never sees half a file)
put() { mv -f "$1" "$2" || stop_read "$2 could not be written"; tmpfile=""; }
newtmp() { tmpfile=$(mktemp "$nmd/$1.XXXXXX") || stop_read "mktemp failed in $nmd"; }

# --- --granted-round (iteration 150, decision 5) ---
if [ "$mode" = granted-round ]; then
  tr -d '\000-\010\013-\037\177' > "$work/in" || stop_read "the entries could not be read"
  # awk tells the two files apart by their names, so an empty first one is still read as the entries
  pr_body
  mkdir -p "$nmd" || stop_read "$nmd could not be made"
  newtmp "pr-body-$issue.md"
  awk -v ISSUE="$issue" -v PR="$pr" -v SKILL="$skill" -v MODE=granted -f "$here/lib/prbody.awk" "$work/in" "$work/pr" > "$tmpfile"
  rc=$?
  if [ "$rc" = 2 ] || [ "$rc" = 3 ]; then cat "$tmpfile"; exit "$rc"; fi
  [ "$rc" = 0 ] || stop_read "the body could not be written"
  put "$tmpfile" "$bodyfile"
  printf 'body\t%s\n' "$bodyfile"
  exit 0
fi

# --- the results file of the issue on this branch (exit 4) ---
no_results() { echo "Stopped: pr-body.sh: no results of #$issue on $branch; the run did not start them. Nothing was changed."; exit 4; }
read_results() {
  [ -f "$results" ] || no_results
  first=""
  IFS= read -r first < "$results" || [ -n "$first" ] || no_results
  first=${first%$'\r'}
  IFS="$TAB" read -r f_head f_issue f_skill f_branch f_iter f_of f_part f_parts f_list f_extra <<< "$first"
  [ "$f_head" = "$header" ] && [ "$f_issue" = "$issue" ] && [ "$f_branch" = "$branch" ] && [ -z "${f_extra:-}" ] || no_results
  case "$f_skill" in next|fix) ;; *) no_results ;; esac
  [ -n "${f_list:-}" ] || no_results
}

# --- --start (decision 2) ---
if [ "$mode" = start ]; then
  mkdir -p "$nmd" || stop_read "$nmd could not be made"
  if [ "$skill" = next ]; then
    h="$header$TAB$issue${TAB}next$TAB$branch$TAB$iter$TAB$of$TAB${part:--}$TAB${parts:--}$TAB${list:--}"
  else
    h="$header$TAB$issue${TAB}fix$TAB$branch$TAB-$TAB-$TAB-$TAB-$TAB-"
  fi
  if [ -n "$again" ]; then
    read_results
    [ "$f_skill" = fix ] || no_results
  fi
  newtmp "pr-results-$issue.txt"
  printf '%s\n' "$h" > "$tmpfile" || stop_read "$results could not be written"
  if [ -n "$again" ]; then
    tr -d '\r' < "$results" | awk 'NR > 1 && $1 ~ /^(model-tester|tester-criteria|tester-failing|model-fixer|cause|fix|check|reproduced|fixer-result|lane|fast-test|fast-test-file)$/' >> "$tmpfile" ||
      stop_read "$results could not be written"
  fi
  put "$tmpfile" "$results"
  rm -f "$bodyfile" || stop_read "$bodyfile could not be removed"
  printf 'results\t%s\n' "$results"
  exit 0
fi

read_results

AWK() { awk -v ISSUE="$issue" -f "$here/lib/prbody.awk" "$@"; }

# --- --add (decision 3) ---
if [ "$mode" = add ]; then
  tr -d '\000-\010\013-\037\177' > "$work/in" || stop_read "the entries could not be read"
  newtmp "pr-results-$issue.txt"
  AWK -v MODE=add "$results" "$work/in" > "$tmpfile"
  rc=$?
  if [ "$rc" = 2 ]; then
    cat "$tmpfile"
    rm -f "$tmpfile"; tmpfile=""
    exit 2
  fi
  [ "$rc" = 0 ] || stop_read "the results file could not be written"
  put "$tmpfile" "$results"
  exit 0
fi

# --- --build: the configuration (decision 5 of the facts: git.baseBranch, git.mergeFlags, review.maxFixRounds, the
# budgets; roles.implementer.criteriaPerLaunch, 1 when absent or not an integer from 1 to 6) ---
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
TMPDIR=$work
export TMPDIR
base_config "$dir" || stop_read "$base_cfg_stop"
[ -z "$base_cfg_note" ] || echo "$base_cfg_note" >&2
bb=main; flags="--auto --squash"; maxr=3; b_check=0; b_step=0; gpl=1
if [ -f "$base_cfg_file" ]; then
  if ! err=$(json_load "$base_cfg_file" 2>&1); then stop_read "$err"; fi
  json_load "$base_cfg_file"
  bb=$(json_text git.baseBranch main)
  flags=$(json_text git.mergeFlags "--auto --squash")
  v=$(json_get review.maxFixRounds)
  [[ $v =~ ^[0-9]{1,3}$ ]] && maxr=$((10#$v))
  v=$(json_get verification.checkBudgetSeconds)
  [[ $v =~ ^[0-9]{1,5}$ ]] && [ "$((10#$v))" -le 86400 ] && b_check=$((10#$v))
  v=$(json_get verification.stepBudgetSeconds)
  [[ $v =~ ^[0-9]{1,5}$ ]] && [ "$((10#$v))" -le 86400 ] && b_step=$((10#$v))
  v=$(json_get roles.implementer.criteriaPerLaunch)
  case "$v" in [1-6]) gpl=$v ;; esac
fi
# duration <seconds>: as status.sh formats a budget
duration() {
  local t=$1
  if [ "$t" -lt 60 ]; then printf '%ds' "$t"
  elif [ "$t" -lt 3600 ]; then printf '%dm%02ds' $((t / 60)) $((t % 60))
  else printf '%dh%02dm' $((t / 3600)) $((t % 3600 / 60)); fi
}
budget=""
if [ "$b_check" -gt 0 ] || [ "$b_step" -gt 0 ]; then
  if [ "$b_step" -gt 0 ]; then budget=$(duration "$b_step"); else budget=none; fi
fi

BAWK() {
  AWK -v SKILL="$f_skill" -v BRANCH="$branch" -v N="$f_iter" -v C="$f_of" -v P="$f_part" -v M="$f_parts" \
    -v LIST="$f_list" -v MAXR="$maxr" -v MERGEFLAGS="$flags" -v BUDGET="$budget" -v GPL="$gpl" "$@" "$results"
}

# --- decision 10: a missing or malformed result ---
BAWK -v MODE=check > "$work/facts"
rc=$?
if [ "$rc" = 3 ]; then
  rm -f "$bodyfile"
  cat "$work/facts"
  exit 3
fi
[ "$rc" = 0 ] || stop_read "the results file could not be read"
fast=no; repro=""; fixer=""; title=""; ftf=()
while IFS="$TAB" read -r tag name value; do
  [ "$tag" = fact ] || continue
  case "$name" in
    fast) fast=$value ;;
    reproduced) repro=$value ;;
    fixer-result) fixer=$value ;;
    title) title=$value ;;
    fast-test-file) ftf+=("$value") ;;
  esac
done < "$work/facts"

# --- decision 6: the line from verdict.sh ---
if [ "$f_skill" = next ]; then
  vargs=(--criteria --dir "$dir" --iteration "$f_iter" --of "$f_of")
  [ "$f_part" = - ] || vargs+=(--part "$f_part" --parts "$f_parts" --list "$f_list")
else
  vargs=(--verdict --reproduced "$repro" --fixer "$fixer" --pr opened)
fi
bash "$here/verdict.sh" "${vargs[@]}" > "$work/v" 2> "$work/v.e" < /dev/null
rc=$?
line2=$(sed -n '1p' "$work/v"); line2=${line2%$'\r'}
if [ "$rc" = 2 ] && [ "$f_skill" = fix ]; then
  printf '%s\n' "$line2"
  exit 2
fi
if [ "$rc" != 0 ] || [ -z "$line2" ]; then
  e=$line2
  [ -n "$e" ] || { e=$(sed -n '1p' "$work/v.e"); e=${e//$'\r'/}; }
  [ -n "$e" ] || e="exit $rc"
  stop_read "verdict.sh failed: $e"
fi

# --- the test's diff (decision 5) ---
: > "$work/diff"
dpaths=""
if [ "$f_skill" = fix ]; then
  paths=()
  if [ "$fast" = yes ]; then
    paths=(${ftf[@]+"${ftf[@]}"})
  else
    bash "$here/tester-files.sh" --list --dir "$dir" --issue "$issue" > "$work/list" 2> "$work/list.e" < /dev/null
    rc=$?
    if [ "$rc" = 3 ]; then
      stop_read "no record of the tester's files of #$issue"
    elif [ "$rc" != 0 ]; then
      e=$(sed -n '1p' "$work/list"); [ -n "$e" ] || e=$(sed -n '1p' "$work/list.e")
      e=${e//$'\r'/}; [ -n "$e" ] || e="exit $rc"
      stop_read "tester-files.sh failed: $e"
    fi
    while IFS= read -r l || [ -n "$l" ]; do
      l=${l%$'\r'}
      case "$l" in "file$TAB"*) ;; *) continue ;; esac
      p=${l#"file$TAB"}
      paths+=("${p%%"$TAB"*}")
    done < "$work/list"
  fi
  for p in ${paths[@]+"${paths[@]}"}; do dpaths="${dpaths:+$dpaths,}$p"; done
  if [ "${#paths[@]}" -gt 0 ]; then
    G diff --no-color --no-ext-diff "origin/$bb..HEAD" -- "${paths[@]}"
    [ "$G_RC" = 0 ] || git_failed diff
    tr -d '\r' < "$work/o" > "$work/diff"
  fi
fi

# --- the body (decisions 4, 5, 7 and 9) ---
mkdir -p "$nmd" || stop_read "$nmd could not be made"
newtmp "pr-body-$issue.md"
BAWK -v MODE=body -v LINE2="$line2" -v DIFF="$work/diff" -v DIFFPATHS="$dpaths" > "$tmpfile" ||
  stop_read "the body could not be written"

# --- decision 8: a part that is not the last is scanned ---
if [ "$f_skill" = next ] && [ "$f_part" != - ] && [ "$f_part" -lt "$f_parts" ]; then
  { printf '%s\n' "$title"; cat "$tmpfile"; } |
    bash "$here/parts.sh" --scan --issue "$issue" --pr - --commits "$dir" "origin/$bb..HEAD" > "$work/scan" 2> "$work/scan.e"
  rc=$?
  if [ "$rc" = 1 ]; then
    rm -f "$tmpfile"; tmpfile=""
    cat "$work/scan"
    exit 1
  elif [ "$rc" != 0 ]; then
    rm -f "$tmpfile"; tmpfile=""
    e=$(sed -n '1p' "$work/scan.e"); e=${e//$'\r'/}; [ -n "$e" ] || e="exit $rc"
    stop_read "parts.sh failed: $e"
  fi
fi

put "$tmpfile" "$bodyfile"
printf 'body\t%s\n' "$bodyfile"
printf 'line\t%s\n' "$line2"
exit 0
