#!/usr/bin/env bash
# scripts/verdict.sh - the lines the guard reads, from code (nightmill, iteration 118, #545). The rules and the texts are
# in docs/specs/iteration-118-checkpoint-lines.md (decisions 1 to 6 and 9); --checkpoints in
# docs/specs/iteration-122-fewer-implementer-launches.md (decision 4).
#
#   verdict.sh --checkpoint --dir <dir> --issue <n> --iteration <N> --criterion <k> --of <c> --text <text> --base <round base> --result complete|partial
#   verdict.sh --checkpoints --dir <dir> --issue <n> --iteration <N> --of <c> --base <round base> --result complete|partial|failed
#              # the group on standard input, one "<k> <text>" line per criterion
#   verdict.sh --criteria --dir <dir> --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>] [--head <ref>]
#   verdict.sh --verdict --reproduced yes|no --fixer complete|partial|failed|none --pr opened|none
#   verdict.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# --checkpoint checks a criterion launch's checkpoint against the rules of "The checkpoints" (decision 3) and prints
# pass<TAB><hash> (or pass<TAB>none), or fail<TAB><rule> and the stop line. --checkpoints checks the checkpoints of a
# launch of 2 to 6 criteria, one commit per criterion in ascending order, and prints pass<TAB><the criteria with a
# checkpoint | none><TAB><HEAD's hash | none>, or fail<TAB><rule> and the stop line. --criteria prints the Criteria met line of a
# story's branch (decision 4). --verdict prints the Verdict line of a bug (decision 5).
# Exit: 0 done or pass; 1 a rule of --checkpoint failed; 2 a usage error (standard error), facts that cannot occur, or a
# stop that could not read. Every line goes to standard output, but the usage error.
# It only reads: it writes no file of the project, no ref, no index and no object; its only file is its temporary
# folder under ${TMPDIR:-/tmp}, removed on exit.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; regular expressions in variables.
set -uo pipefail
LC_ALL=C
export LC_ALL
# git status may refresh the index; a read must not write it
GIT_OPTIONAL_LOCKS=0
export GIT_OPTIONAL_LOCKS
usage_text="usage: verdict.sh --checkpoint --dir <dir> --issue <n> --iteration <N> --criterion <k> --of <c> --text <text> --base <round base> --result complete|partial | --checkpoints --dir <dir> --issue <n> --iteration <N> --of <c> --base <round base> --result complete|partial|failed | --criteria --dir <dir> --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>] [--head <ref>] | --verdict --reproduced yes|no --fixer complete|partial|failed|none --pr opened|none"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

# --- the words (decision 1): a usage error is decided from them alone ---
re_issue='^[1-9][0-9]{0,8}$'
re_iter='^[1-9][0-9]{0,5}$'
re_num4='^[1-9][0-9]{0,3}$'
re_base40='^[0-9a-f]{40}$'
re_base64='^[0-9a-f]{64}$'
re_text="^[A-Za-z0-9 .,;()+=_']{1,60}\$"
re_list='^[1-9][0-9]{0,3}(,[1-9][0-9]{0,3})*$'
re_head='^refs/remotes/origin/[A-Za-z0-9._/-]+$'

mode=""
dir=""; issue=""; iter=""; crit=""; of=""; text=""; base=""; result=""
part=""; parts=""; list=""; head=""; repro=""; fixer=""; pr=""
seen=" "
while [ $# -gt 0 ]; do
  case "$1" in
    --checkpoint|--checkpoints|--criteria|--verdict)
      [ -z "$mode" ] || usage
      mode=${1#--} ;;
    --dir|--issue|--iteration|--criterion|--of|--text|--base|--result|--part|--parts|--list|--head|--reproduced|--fixer|--pr)
      [ $# -ge 2 ] || usage
      case "$2" in --*) usage ;; esac
      case "$seen" in *" $1 "*) usage ;; esac
      seen="$seen$1 "
      v=$2
      case "$1" in
        --dir) case "$v" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) dir=$v ;; *) usage ;; esac ;;
        --issue) [[ $v =~ $re_issue ]] || usage; issue=$v ;;
        --iteration) [[ $v =~ $re_iter ]] || usage; iter=$v ;;
        --criterion) [[ $v =~ $re_num4 ]] || usage; crit=$v ;;
        --of) [[ $v =~ $re_num4 ]] || usage; of=$v ;;
        --text)
          [[ $v =~ $re_text ]] || usage
          case "$v" in ' '*|*' '|*'  '*) usage ;; esac
          text=$v ;;
        --base) [[ $v =~ $re_base40 ]] || [[ $v =~ $re_base64 ]] || usage; base=$v ;;
        --result) case "$v" in complete|partial|failed) result=$v ;; *) usage ;; esac ;;
        --part) case "$v" in [1-9]) part=$v ;; *) usage ;; esac ;;
        --parts) case "$v" in [2-9]) parts=$v ;; *) usage ;; esac ;;
        --list) { [ "$v" = none ] || [[ $v =~ $re_list ]]; } || usage; list=$v ;;
        --head)
          if [ "$v" != HEAD ]; then
            [[ $v =~ $re_head ]] || usage
            case "${v#refs/remotes/origin/}" in -*) usage ;; esac
          fi
          head=$v ;;
        --reproduced) case "$v" in yes|no) repro=$v ;; *) usage ;; esac ;;
        --fixer) case "$v" in complete|partial|failed|none) fixer=$v ;; *) usage ;; esac ;;
        --pr) case "$v" in opened|none) pr=$v ;; *) usage ;; esac ;;
      esac
      shift ;;
    *) usage ;;
  esac
  shift
done
[ -n "$mode" ] || usage
# has <flag>: the flag was given
has() { case "$seen" in *" $1 "*) return 0 ;; esac; return 1; }
# only <flags...>: every flag given is one of these
only() {
  local f ok w
  for f in $seen; do
    ok=""
    for w in "$@"; do [ "$f" != "$w" ] || ok=1; done
    [ -n "$ok" ] || usage
  done
}
case "$mode" in
  checkpoint)
    only --dir --issue --iteration --criterion --of --text --base --result
    for f in --dir --issue --iteration --criterion --of --text --base --result; do has "$f" || usage; done
    [ "$result" != failed ] || usage
    [ "$((10#$crit))" -le "$((10#$of))" ] || usage ;;
  checkpoints)
    only --dir --issue --iteration --of --base --result
    for f in --dir --issue --iteration --of --base --result; do has "$f" || usage; done
    # the group (decision 4): 2 to 6 lines "<k> <text>", <k> ascending and at most --of, <text> of the --text form
    gks=(); gtexts=(); prev=0
    while IFS= read -r line || [ -n "$line" ]; do
      line=${line%$'\r'}
      [ "${#gks[@]}" -lt 6 ] || usage
      case "$line" in *' '*) ;; *) usage ;; esac
      k=${line%% *}; t=${line#* }
      [[ $k =~ $re_num4 ]] || usage
      [[ $t =~ $re_text ]] || usage
      case "$t" in ' '*|*' '|*'  '*) usage ;; esac
      k=$((10#$k))
      [ "$k" -gt "$prev" ] && [ "$k" -le "$((10#$of))" ] || usage
      prev=$k
      gks+=("$k"); gtexts+=("$t")
    done
    [ "${#gks[@]}" -ge 2 ] || usage ;;
  criteria)
    only --dir --iteration --of --part --parts --list --head
    for f in --dir --iteration --of; do has "$f" || usage; done
    if has --part || has --parts || has --list; then
      has --part && has --parts && has --list || usage
      [ "$part" -le "$parts" ] || usage
      if [ "$list" != none ]; then
        listed=","
        IFS=, read -r -a items <<< "$list"
        for k in "${items[@]}"; do
          [ "$((10#$k))" -le "$((10#$of))" ] || usage
          case "$listed" in *",$((10#$k)),"*) usage ;; esac
          listed="$listed$((10#$k)),"
        done
      fi
    fi
    [ -n "$head" ] || head=HEAD ;;
  verdict)
    only --reproduced --fixer --pr
    for f in --reproduced --fixer --pr; do has "$f" || usage; done ;;
esac

TAB=$'\t'

# --- --verdict reads nothing ---
if [ "$mode" = verdict ]; then
  # facts that cannot occur (decision 5)
  if { [ "$repro" = no ] && { [ "$pr" = opened ] || [ "$fixer" = complete ] || [ "$fixer" = partial ]; }; } ||
     { [ "$pr" = opened ] && { [ "$fixer" = failed ] || [ "$fixer" = none ]; }; }; then
    echo "Stopped: verdict.sh: the facts \"$repro $fixer $pr\" cannot occur together. Nothing was printed for the verdict."
    exit 2
  fi
  if [ "$pr" = none ]; then
    echo "Verdict: reproduced $repro, fixed failed"
  elif [ "$fixer" = complete ]; then
    echo "Verdict: reproduced yes, fixed verified"
  else
    echo "Verdict: reproduced yes, fixed partial"
  fi
  exit 0
fi

# --- the reads of --checkpoint and --criteria ---
stop_read() { echo "Stopped: verdict.sh could not read $dir: $1. Nothing was changed."; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-verdict.XXXXXX") || stop_read "mktemp failed"
trap 'rm -rf "$work"' EXIT

# G <args...>: git -C <dir> <args...>; standard output in $work/o, G_OUT (without \r), G_RC and G_ERR (its first line
# of standard error, or "exit <c>"); G_OUT holds no NUL byte (bash 4.4+ warns of one in $(...)), so -z output is
# read from $work/o
G() {
  git -C "$dir" "$@" > "$work/o" 2> "$work/e" < /dev/null
  G_RC=$?
  G_OUT=$(tr -d '\000' < "$work/o")
  G_OUT=${G_OUT//$'\r'/}
  G_ERR=$(sed -n '1p' "$work/e")
  G_ERR=${G_ERR//$'\r'/}
  [ -n "$G_ERR" ] || G_ERR="exit $G_RC"
}
git_failed() { stop_read "git $1 failed: $G_ERR"; }
# clean <text>: the text without control characters (C0, DEL)
clean() { CLEAN=${1//[[:cntrl:]]/}; }

# the top of a git working tree, before any other git call
G rev-parse --show-prefix
[ "$G_RC" = 0 ] && [ -z "$G_OUT" ] || stop_read "not the top of a git working tree"

# --- --criteria (decision 4) ---
if [ "$mode" = criteria ]; then
  here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  # shellcheck source=scripts/lib/json.sh
  . "$here/lib/json.sh"
  # shellcheck source=scripts/lib/baseconfig.sh
  . "$here/lib/baseconfig.sh"
  TMPDIR=$work
  export TMPDIR
  base_config "$dir" || stop_read "$base_cfg_stop"
  [ -z "$base_cfg_note" ] || echo "$base_cfg_note" >&2
  bb=main
  if [ -f "$base_cfg_file" ]; then
    if ! err=$(json_load "$base_cfg_file" 2>&1); then stop_read "$err"; fi
    json_load "$base_cfg_file"
    bb=$(json_text git.baseBranch main)
  fi
  for ref in "$head" "origin/$bb"; do
    G rev-parse -q --verify "$ref^{commit}"
    if [ "$G_RC" != 0 ]; then
      [ -s "$work/e" ] && git_failed rev-parse
      stop_read "$ref does not name a commit"
    fi
  done
  G log --reverse --format=%s "origin/$bb..$head"
  [ "$G_RC" = 0 ] || git_failed log
  # the run's criteria
  run=()
  if [ -n "$list" ]; then
    if [ "$list" != none ]; then
      IFS=, read -r -a items <<< "$list"
      for k in "${items[@]}"; do run+=("$((10#$k))"); done
    fi
  else
    k=1
    while [ "$k" -le "$((10#$of))" ]; do run+=("$k"); k=$((k + 1)); done
  fi
  # the last matching subject of each criterion: state[k] is met or not
  state=()
  re_sub="^Iteration $((10#$iter)): criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: "
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line//$'\r'/}
    if [[ $line =~ $re_sub ]]; then
      k=${BASH_REMATCH[1]}
      [ "${#k}" -le 4 ] || continue
      if [ -n "${BASH_REMATCH[3]}" ]; then state[$((10#$k))]=not; else state[$((10#$k))]=met; fi
    fi
  done < "$work/o"
  met=0; notmet=""
  sorted=$(for k in ${run[@]+"${run[@]}"}; do echo "$k"; done | sort -n)
  for k in $sorted; do
    if [ "${state[$k]:-}" = met ]; then met=$((met + 1)); else notmet="${notmet:+$notmet, }$k"; fi
  done
  line="Criteria met: $met of ${#run[@]}"
  [ -z "$part" ] || line="$line in part $part of $parts"
  [ -z "$notmet" ] || line="$line; not met: $notmet"
  printf '%s\n' "$line"
  exit 0
fi

# --- --checkpoint (decision 3) and --checkpoints (iteration 122, decision 4) ---
# the record of the tester's files
bash "$(dirname "${BASH_SOURCE[0]}")/tester-files.sh" --list --dir "$dir" --issue "$issue" \
  > "$work/list" 2> "$work/list.e" < /dev/null
rc=$?
if [ "$rc" = 3 ]; then
  stop_read "no record of the tester's files of #$issue"
elif [ "$rc" != 0 ]; then
  e=$(sed -n '1p' "$work/list.e"); e=${e//$'\r'/}
  [ -n "$e" ] || e="exit $rc"
  stop_read "tester-files.sh failed: $e"
fi
tester=()
while IFS= read -r line || [ -n "$line" ]; do
  line=${line%$'\r'}
  case "$line" in "file$TAB"*) ;; *) continue ;; esac
  p=${line#"file$TAB"}
  tester+=("${p%%"$TAB"*}")
done < "$work/list"

# rule 1, commits: the subjects since the round base, in git log's order (--checkpoints: oldest first)
if [ "$mode" = checkpoints ]; then G log --reverse --format=%s "$base..HEAD"; else G log --format=%s "$base..HEAD"; fi
[ "$G_RC" = 0 ] || git_failed log
subjects=()
while IFS= read -r line || [ -n "$line" ]; do
  subjects+=("${line//$'\r'/}")
done < "$work/o"
n=${#subjects[@]}

detail_subjects() {
  local s out=""
  if [ "$n" = 0 ]; then DETAIL="no commit"; return; fi
  for s in "${subjects[@]}"; do
    clean "$s"
    out="${out:+$out; }$CLEAN"
  done
  DETAIL=$out
}
fail_rule() { # fail_rule <rule> <detail>
  printf 'fail\t%s\n' "$1"
  if [ "$mode" = checkpoints ]; then
    local ks="" k
    for k in "${gks[@]}"; do ks="${ks:+$ks, }$k"; done
    printf 'Stopped: the implementer returned failed: its commits are not the checkpoints of criteria %s: %s\n' "$ks" "$2"
  else
    printf 'Stopped: the implementer returned failed: its commits are not the checkpoint of criterion %s: %s\n' "$crit" "$2"
  fi
  exit 1
}

if [ "$mode" = checkpoints ]; then
  # each subject: the met or the not-met message of a criterion of the group (sk, sm), or foreign (sk 0)
  sk=(); sm=(); foreign=""; last=0; order=ok; nmet=0
  i=0
  while [ "$i" -lt "$n" ]; do
    s=${subjects[$i]}
    k=0; m=""
    j=0
    while [ "$j" -lt "${#gks[@]}" ]; do
      gk=${gks[$j]}; gt=${gtexts[$j]}
      if [ "$s" = "Iteration $((10#$iter)): criterion $gk of $((10#$of)): $gt (#$issue)" ]; then k=$gk; m=met; break; fi
      if [ "$s" = "Iteration $((10#$iter)): criterion $gk of $((10#$of)) not met: $gt (#$issue)" ]; then k=$gk; m=not; break; fi
      j=$((j + 1))
    done
    if [ "$k" = 0 ]; then
      foreign=1
    else
      [ "$k" -gt "$last" ] || order=bad
      last=$k
      [ "$m" = met ] && nmet=$((nmet + 1))
      sk+=("$k"); sm+=("$m")
    fi
    i=$((i + 1))
  done
  g1=${#gks[@]}
  # rule 1, commits: at most one subject per criterion, ascending; complete: one met subject per criterion
  if [ "$n" -gt "$g1" ] || [ "$order" = bad ] ||
     { [ "$result" = complete ] && { [ "$n" != "$g1" ] || [ "${#sk[@]}" != "$nmet" ]; }; }; then
    detail_subjects
    fail_rule commits "$DETAIL"
  fi
  # rule 2, message
  if [ -n "$foreign" ]; then
    detail_subjects
    fail_rule message "$DETAIL"
  fi
else
  if [ "$n" -gt 1 ] || { [ "$n" = 0 ] && [ "$result" = complete ]; }; then
    detail_subjects
    fail_rule commits "$DETAIL"
  fi

  # rule 2, message
  if [ "$n" = 1 ]; then
    if [ "$result" = complete ]; then
      want="Iteration $iter: criterion $crit of $of: $text (#$issue)"
    else
      want="Iteration $iter: criterion $crit of $of not met: $text (#$issue)"
    fi
    if [ "${subjects[0]}" != "$want" ]; then
      detail_subjects
      fail_rule message "$DETAIL"
    fi
  fi
fi

# rule 3, tree: every path of the status is a tester file (--checkpoints: not for a failed launch)
if [ "$result" != failed ]; then
  G status --porcelain=v1 -z --untracked-files=all
  [ "$G_RC" = 0 ] || git_failed status
  others=""
  is_tester() {
    local t
    for t in ${tester[@]+"${tester[@]}"}; do [ "$t" != "$1" ] || return 0; done
    return 1
  }
  note_path() {
    local p=${1//$'\r'/}
    is_tester "$p" && return 0
    clean "$p"
    others="${others:+$others, }$CLEAN"
  }
  second=""
  while IFS= read -r -d '' entry; do
    if [ -n "$second" ]; then
      second=""
      note_path "$entry"
      continue
    fi
    [ -n "$entry" ] || continue
    xy=${entry:0:2}
    note_path "${entry:3}"
    case "$xy" in R*|C*|?R|?C) second=1 ;; esac
  done < "$work/o"
  [ -z "$others" ] || fail_rule tree "its tree has other files: $others"
fi

if [ "$mode" = checkpoints ]; then
  if [ "$n" = 0 ]; then
    printf 'pass\tnone\tnone\n'
  else
    ks=""
    for k in "${sk[@]}"; do ks="${ks:+$ks,}$k"; done
    G rev-parse HEAD
    [ "$G_RC" = 0 ] || git_failed rev-parse
    printf 'pass\t%s\t%s\n' "$ks" "$G_OUT"
  fi
elif [ "$n" = 1 ]; then
  G rev-parse HEAD
  [ "$G_RC" = 0 ] || git_failed rev-parse
  printf 'pass\t%s\n' "$G_OUT"
else
  printf 'pass\tnone\n'
fi
exit 0
