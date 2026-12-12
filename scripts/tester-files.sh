#!/usr/bin/env bash
# scripts/tester-files.sh - the tester's files of a run of /next or /fix, one call each (nightmill, iteration 117, #544).
# The rules and the texts are in docs/specs/iteration-117-tester-files.md (decisions 1 to 6 and 10).
#
#   tester-files.sh --record --dir <dir> --issue <n> --round <k> [-- <path>...]
#   tester-files.sh --check --dir <dir> --issue <n>
#   tester-files.sh --restore --dir <dir> --issue <n> --base <round base> --producer implementer|fixer
#   tester-files.sh --list --dir <dir> --issue <n>
#   tester-files.sh -h | --help        # print the usage line on standard output and exit 0, in any position before --
#
# --record keeps the content of each tester file in git's object store (the pristine copy) and one line per file in
# the record, <git-path>/nightmill/tester-files-<n>.tsv, the checkout's own git folder (not the working tree, not
# <root>/.slots/, not the marker). --check names each file changed since (missing, edited or committed) and prints
# nothing when none did. --restore takes the round's commits back (reset --mixed to the round base) and writes the
# tester's text back into the changed files only. --list reads the record back.
# Exit: 0 done; 1 --check found a change; 2 a usage error (standard error), not on a branch, an unreadable record or a
# git call that failed; 3 no record of the issue on the checkout's branch; 4 --record: a file is missing; 5 a stop of
# --restore. Every line goes to standard output, but the usage error.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}.
set -uo pipefail
usage_text="usage: tester-files.sh --record --dir <dir> --issue <n> --round <k> [-- <path>...] | --check --dir <dir> --issue <n> | --restore --dir <dir> --issue <n> --base <round base> --producer implementer|fixer | --list --dir <dir> --issue <n>"
for a in "$@"; do
  case $a in
    --) break ;;
    -h|--help) echo "$usage_text"; exit 0 ;;
  esac
done

usage() { echo "$usage_text" >&2; exit 2; }

mode=""; dir=""; issue=""; round=""; base=""; producer=""
has_dir=""; has_issue=""; has_round=""; has_base=""; has_producer=""; has_sep=""
paths=()
while [ $# -gt 0 ]; do
  case "$1" in
    --record|--check|--restore|--list)
      [ -z "$mode" ] || usage
      mode=${1#--} ;;
    --dir|--issue|--round|--base|--producer)
      [ $# -ge 2 ] || usage
      v=$2
      case "$1" in
        --dir) [ -z "$has_dir" ] || usage; has_dir=1; dir=$v ;;
        --issue) [ -z "$has_issue" ] || usage; has_issue=1; [[ "$v" =~ ^[1-9][0-9]{0,8}$ ]] || usage; issue=$v ;;
        --round) [ -z "$has_round" ] || usage; has_round=1; [[ "$v" =~ ^(0|[1-9][0-9]{0,2})$ ]] || usage; round=$v ;;
        --base) [ -z "$has_base" ] || usage; has_base=1
          [[ "$v" =~ ^[0-9a-f]{40}$ ]] || [[ "$v" =~ ^[0-9a-f]{64}$ ]] || usage; base=$v ;;
        --producer) [ -z "$has_producer" ] || usage; has_producer=1
          case "$v" in implementer|fixer) producer=$v ;; *) usage ;; esac ;;
      esac
      shift ;;
    --)
      has_sep=1
      shift
      while [ $# -gt 0 ]; do
        p=$1
        shift
        [ -n "$p" ] || usage
        case "$p" in /*) usage ;; esac
        case "/$p/" in */./*|*/../*) usage ;; esac
        case "$p" in *[[:cntrl:]]*) usage ;; esac
        dup=""
        for q in ${paths[@]+"${paths[@]}"}; do [ "$q" = "$p" ] && { dup=1; break; }; done
        [ -n "$dup" ] || paths+=("$p")
      done
      break ;;
    *) usage ;;
  esac
  shift
done

[ -n "$mode" ] && [ -n "$has_dir" ] && [ -n "$has_issue" ] || usage
case "$dir" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;; *) usage ;; esac
case "$mode" in
  record) [ -n "$has_round" ] && [ -z "$has_base" ] && [ -z "$has_producer" ] || usage ;;
  restore) [ -n "$has_base" ] && [ -n "$has_producer" ] && [ -z "$has_round" ] && [ -z "$has_sep" ] || usage ;;
  *) [ -z "$has_round" ] && [ -z "$has_base" ] && [ -z "$has_producer" ] && [ -z "$has_sep" ] || usage ;;
esac

TAB=$'\t'
work=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-tester-files.XXXXXX") || {
  echo "Stopped: tester-files.sh could not read $dir: mktemp failed. Nothing was changed."; exit 2; }
tmprec=""
trap 'rm -rf "$work"; [ -z "$tmprec" ] || rm -f "$tmprec"' EXIT

# G <args...>: git -C <dir> <args...>; sets G_OUT (standard output, without \r), G_RC and G_ERR (its first line of
# standard error, or "exit <c>")
G() {
  git -C "$dir" "$@" > "$work/o" 2> "$work/e" < /dev/null
  G_RC=$?
  G_OUT=$(cat "$work/o")
  G_OUT=${G_OUT//$'\r'/}
  G_ERR=$(sed -n '1p' "$work/e")
  G_ERR=${G_ERR//$'\r'/}
  [ -n "$G_ERR" ] || G_ERR="exit $G_RC"
}
after_reset=""
git_failed() { # git_failed <subcommand>
  if [ -n "$after_reset" ]; then
    echo "Stopped: tester-files.sh could not read $dir: git $1 failed: $G_ERR. The round's commits were taken back; the tester's files may not be restored."
  else
    echo "Stopped: tester-files.sh could not read $dir: git $1 failed: $G_ERR. Nothing was changed."
  fi
  exit 2
}

# the top of a working tree
G rev-parse --show-prefix
[ "$G_RC" = 0 ] && [ -z "$G_OUT" ] || usage
G symbolic-ref -q --short HEAD
if [ -z "$G_OUT" ]; then
  echo "Stopped: tester-files.sh: $dir is not on a branch. Nothing was changed."
  exit 2
fi
branch=$G_OUT
G rev-parse --path-format=absolute --git-path nightmill
[ "$G_RC" = 0 ] || git_failed rev-parse
# one line that is an absolute path (/..., C:/... or C:\...); a git older than 2.31 echoes the option instead
case "$G_OUT" in
  *$'\n'*) git_failed rev-parse ;;
  /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;;
  *) git_failed rev-parse ;;
esac
recdir=$G_OUT
recfile="$recdir/tester-files-$issue.tsv"
header="nightmill tester files 1${TAB}${issue}${TAB}"

# the record, in parallel arrays: r_path r_blob r_head r_mode r_orig r_added r_revised
r_path=(); r_blob=(); r_head=(); r_mode=(); r_orig=(); r_added=(); r_revised=()
unreadable() {
  echo "Stopped: tester-files.sh cannot read $recfile: it is not a record of this version. Nothing was changed."
  exit 2
}
no_record() { echo "no record of #$issue on $branch in $dir"; exit 3; }
read_record() {
  local first rbranch line p b h m o a r extra n=0
  [ -f "$recfile" ] || no_record
  IFS= read -r first < "$recfile" || first=""
  case "$first" in "$header"*) ;; *) unreadable ;; esac
  rbranch=${first#"$header"}
  case "$rbranch" in ''|*"$TAB"*) unreadable ;; esac
  [ "$rbranch" = "$branch" ] || no_record
  while IFS="$TAB" read -r p b h m o a r extra; do
    n=$((n + 1))
    [ "$n" -gt 1 ] || continue
    [ -n "$p" ] && [ -n "$r" ] && [ -z "$extra" ] || unreadable
    r_path+=("$p"); r_blob+=("$b"); r_head+=("$h"); r_mode+=("$m"); r_orig+=("$o"); r_added+=("$a"); r_revised+=("$r")
  done < "$recfile"
}
write_record() {
  local i
  mkdir -p "$recdir" || { echo "Stopped: tester-files.sh could not write $recfile. Nothing was changed."; exit 2; }
  tmprec=$(mktemp "$recdir/tester-files-$issue.XXXXXX") || {
    echo "Stopped: tester-files.sh could not read $dir: mktemp failed. Nothing was changed."; exit 2; }
  {
    printf '%s%s\n' "$header" "$branch"
    i=0
    while [ "$i" -lt "${#r_path[@]}" ]; do
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${r_path[$i]}" "${r_blob[$i]}" "${r_head[$i]}" "${r_mode[$i]}" \
        "${r_orig[$i]}" "${r_added[$i]}" "${r_revised[$i]}"
      i=$((i + 1))
    done
  } > "$tmprec" || { echo "Stopped: tester-files.sh could not write $recfile. Nothing was changed."; exit 2; }
  mv -f "$tmprec" "$recfile" || { echo "Stopped: tester-files.sh could not write $recfile. Nothing was changed."; exit 2; }
  tmprec=""
}

is_file() { [ -f "$dir/$1" ] && [ ! -L "$dir/$1" ]; }
# head_of <path>: sets HEADBLOB to HEAD's blob at the path, or empty
head_of() {
  G rev-parse -q --verify "HEAD:$1"
  if [ "$G_RC" = 0 ]; then HEADBLOB=$G_OUT
  elif [ ! -s "$work/e" ]; then HEADBLOB=""
  else git_failed rev-parse
  fi
}

# check_all: sets CH_PATHS and CH_KINDS to the changed files of the record, in its order
check_all() {
  local i p
  CH_IDX=(); CH_KINDS=()
  i=0
  while [ "$i" -lt "${#r_path[@]}" ]; do
    p=${r_path[$i]}
    if ! is_file "$p"; then
      CH_IDX+=("$i"); CH_KINDS+=(missing)
    else
      G hash-object -- "$p"
      [ "$G_RC" = 0 ] || git_failed hash-object
      if [ "$G_OUT" != "${r_blob[$i]}" ]; then
        CH_IDX+=("$i"); CH_KINDS+=(edited)
      else
        head_of "$p"
        if [ "$HEADBLOB" = "${r_blob[$i]}" ]; then :
        elif [ "${r_head[$i]}" = none ] && [ -z "$HEADBLOB" ]; then :
        elif [ "${r_head[$i]}" != none ] && [ "$HEADBLOB" = "${r_head[$i]}" ]; then :
        else CH_IDX+=("$i"); CH_KINDS+=(committed)
        fi
      fi
    fi
    i=$((i + 1))
  done
}

do_record() {
  local p j found b h m line
  for p in ${paths[@]+"${paths[@]}"}; do
    is_file "$p" || { echo "Stopped: the tester returned failed: it deleted $p"; exit 4; }
  done
  if [ "$round" = 0 ]; then
    r_path=(); r_blob=(); r_head=(); r_mode=(); r_orig=(); r_added=(); r_revised=()
  else
    read_record
  fi
  for p in ${paths[@]+"${paths[@]}"}; do
    G hash-object -w -- "$p"
    [ "$G_RC" = 0 ] && [ -n "$G_OUT" ] || git_failed hash-object
    b=$G_OUT
    head_of "$p"
    if [ -n "$HEADBLOB" ]; then
      h=$HEADBLOB
      G ls-tree HEAD -- "$p"
      [ "$G_RC" = 0 ] || git_failed ls-tree
      m=${G_OUT%% *}
    else
      h=none
      G diff --no-index -- /dev/null "$p"
      [ "$G_RC" = 0 ] || [ "$G_RC" = 1 ] || git_failed diff
      m=""
      while IFS= read -r line; do
        case "$line" in "new file mode "*) m=${line#new file mode }; break ;; esac
      done <<EOF
$G_OUT
EOF
      if [ -z "$m" ]; then
        if [ -x "$dir/$p" ]; then m=100755; else m=100644; fi
      fi
    fi
    found=""
    j=0
    while [ "$j" -lt "${#r_path[@]}" ]; do
      [ "${r_path[$j]}" = "$p" ] && { found=$j; break; }
      j=$((j + 1))
    done
    if [ -n "$found" ]; then
      if [ "${r_blob[$found]}" != "$b" ]; then
        case ",${r_revised[$found]}," in
          *",$round,"*) ;;
          ,-,) r_revised[found]=$round ;;
          *) r_revised[found]="${r_revised[$found]},$round" ;;
        esac
      fi
      r_blob[found]=$b; r_head[found]=$h; r_mode[found]=$m
    else
      r_path+=("$p"); r_blob+=("$b"); r_head+=("$h"); r_mode+=("$m"); r_orig+=("$b"); r_added+=("$round"); r_revised+=(-)
    fi
  done
  write_record
  printf 'recorded\t%s\t%s\n' "${#paths[@]}" "${#r_path[@]}"
}

do_check() {
  local k i
  read_record
  check_all
  [ "${#CH_IDX[@]}" -gt 0 ] || exit 0
  k=0
  while [ "$k" -lt "${#CH_IDX[@]}" ]; do
    i=${CH_IDX[$k]}
    printf 'changed\t%s\t%s\n' "${r_path[$i]}" "${CH_KINDS[$k]}"
    k=$((k + 1))
  done
  exit 1
}

do_restore() {
  local i p
  read_record
  check_all
  [ "${#CH_IDX[@]}" -gt 0 ] || exit 0
  G merge-base --is-ancestor "$base" HEAD
  [ "$G_RC" = 0 ] || { echo "Stopped: the $producer returned failed: the branch no longer contains $base"; exit 5; }
  if [ "$producer" = implementer ]; then
    G rev-parse -q --verify "refs/remotes/origin/$branch"
    if [ "$G_RC" = 0 ] && [ -n "$G_OUT" ]; then
      G merge-base --is-ancestor refs/remotes/origin/"$branch" "$base"
      [ "$G_RC" = 0 ] || {
        echo "Stopped: the $producer returned failed: undoing the round would take back pushed commits of $branch"; exit 5; }
    elif [ -s "$work/e" ]; then
      git_failed rev-parse
    fi
  fi
  for i in "${CH_IDX[@]}"; do
    G cat-file -e "${r_blob[$i]}"
    [ "$G_RC" = 0 ] || { echo "Stopped: the $producer returned failed: the tester's file ${r_path[$i]} could not be restored"; exit 5; }
  done
  G reset --mixed -q "$base"
  [ "$G_RC" = 0 ] || git_failed reset
  after_reset=1
  for i in "${CH_IDX[@]}"; do
    p=${r_path[$i]}
    G update-index --add --cacheinfo "${r_mode[$i]},${r_blob[$i]},$p"
    [ "$G_RC" = 0 ] || git_failed update-index
    G checkout-index -f -- "$p"
    [ "$G_RC" = 0 ] || git_failed checkout-index
    G reset -q -- "$p"
    [ "$G_RC" = 0 ] || git_failed reset
  done
  RESTORED_IDX=("${CH_IDX[@]}")
  check_all
  if [ "${#CH_IDX[@]}" -gt 0 ]; then
    echo "Stopped: the $producer returned failed: the tester's file ${r_path[${CH_IDX[0]}]} could not be restored"
    exit 5
  fi
  for i in "${RESTORED_IDX[@]}"; do
    printf 'restored\t%s\n' "${r_path[$i]}"
  done
}

do_list() {
  local i c
  read_record
  printf 'record\t%s\t%s\t%s\n' "$issue" "$branch" "${#r_path[@]}"
  i=0
  while [ "$i" -lt "${#r_path[@]}" ]; do
    head_of "${r_path[$i]}"
    c="not committed"
    [ "$HEADBLOB" = "${r_blob[$i]}" ] && c=committed
    printf 'file\t%s\t%s\t%s\t%s\t%s\t%s\n' "${r_path[$i]}" "${r_blob[$i]}" "$c" "${r_orig[$i]}" "${r_added[$i]}" \
      "${r_revised[$i]}"
    i=$((i + 1))
  done
}

case "$mode" in
  record) do_record ;;
  check) do_check ;;
  restore) do_restore ;;
  list) do_list ;;
esac
exit 0
