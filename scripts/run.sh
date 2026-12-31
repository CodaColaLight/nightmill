#!/usr/bin/env bash
# scripts/run.sh - run one command line in one checkout through the runner the configuration names (nightmill,
# iteration 156, #734). The rules are in docs/specs/iteration-156-token-free-runner.md (decisions 1 to 8, 13).
#
#   run.sh --dir <checkout> [--cd <relative dir>] [--in NIGHTMILL_<NAME>=<file>]... [--out NIGHTMILL_<NAME>=<file>]...
#          -- <word>...
#   run.sh -h | --help      # print the usage line on standard output and exit 0 (before --)
#
# The words after --, joined with single spaces, are the command line, run with bash -c in <checkout> (an absolute
# path), or in <checkout>/<relative dir> with --cd. --in hands the command a copy of a file (the variable NAME names
# it), --out lets it write one (NAME names a copy that is moved over <file> after the run). Every NAME matches
# ^NIGHTMILL_[A-Z0-9_]+$.
#
# The runner is runner.kind of the base branch's configuration (scripts/lib/baseconfig.sh) of the repository the
# checkout belongs to:
#   none        (the default) bash -c in the folder, with run.sh's own environment; NAME is <file> itself
#   container   scripts/lib/runner-container.sh: a Docker or Podman container that sees only the checkout, gets no
#               credential and reaches only the hosts of runner.hosts
# A second runner is one more value of runner.kind and one more file scripts/lib/runner-<kind>.sh.
#
# Output: the command's standard output and standard error, unchanged and apart; run.sh adds no line of its own to a
# run that started, except "runner: <NAME> could not be copied back (<reason>)" when an --out copy fails.
# Exit: the command's exit code; 2 a usage error (the usage line on standard error, nothing started); 125 a runner that
# cannot start, with exactly one line "runner: cannot start: <reason>" on standard error and no command started.
# Slot numbers, issues and skills do not appear: the caller hands in a folder and a command line.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile.
set -uo pipefail
usage_text='usage: run.sh --dir <checkout> [--cd <relative dir>] [--in NIGHTMILL_<NAME>=<file>]... [--out NIGHTMILL_<NAME>=<file>]... -- <word>...'
for a in "$@"; do
  case $a in
    --) break ;;
    -h|--help) echo "$usage_text"; exit 0 ;;
  esac
done

RUN_DIR=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LF=$'\n'

usage() { echo "$usage_text" >&2; exit 2; }
cannot() { printf 'runner: cannot start: %s\n' "${1//$LF/ }" >&2; exit 125; }

is_gitbash() { case $(uname -s 2>/dev/null) in MINGW*|MSYS*) return 0 ;; esac; return 1; }
is_abs() {
  case $1 in
    /*) return 0 ;;
    [A-Za-z]:/*|[A-Za-z]:\\*) is_gitbash && return 0 ;;
  esac
  return 1
}

re_name='^NIGHTMILL_[A-Z0-9_]+$'
dir=""; cdrel=""; have_dir=0; have_sep=0
in_names=(); in_files=(); out_names=(); out_files=()
while [ $# -gt 0 ]; do
  case $1 in
    --dir) [ $# -ge 2 ] || usage; dir=$2; have_dir=1; shift 2 ;;
    --cd) [ $# -ge 2 ] || usage; cdrel=$2; shift 2 ;;
    --in|--out)
      [ $# -ge 2 ] || usage
      pair=$2; nm=${pair%%=*}; f=${pair#*=}
      case $pair in *=*) ;; *) usage ;; esac
      [[ $nm =~ $re_name ]] || usage
      [ -n "$f" ] || usage
      case $f in /*) ;; *) is_abs "$f" || f="$PWD/$f" ;; esac
      if [ "$1" = --in ]; then in_names+=("$nm"); in_files+=("$f"); else out_names+=("$nm"); out_files+=("$f"); fi
      shift 2 ;;
    --) have_sep=1; shift; break ;;
    *) usage ;;
  esac
done
[ "$have_sep" = 1 ] && [ $# -gt 0 ] || usage
[ "$have_dir" = 1 ] && [ -n "$dir" ] || usage
is_abs "$dir" || usage
case $cdrel in /*|[A-Za-z]:/*|[A-Za-z]:\\*) usage ;; esac
cmdline="$*"

# the checkout, before any configuration is read (decision 8)
[ -d "$dir" ] && git -C "$dir" rev-parse --show-toplevel >/dev/null 2>&1 || cannot "$dir is not a checkout"

# the configuration of the base branch
# shellcheck source=scripts/lib/json.sh
. "$RUN_DIR/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$RUN_DIR/lib/baseconfig.sh"
common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || cannot "$dir is not a checkout"
main=$(dirname "$common")
# base_cfg_* are set by base_config (lib/baseconfig.sh)
# shellcheck disable=SC2154
{
  base_config "$main" || cannot "$base_cfg_stop"
  if [ -f "$base_cfg_file" ]; then
    err=$(json_load "$base_cfg_file" 2>&1) || { [ -z "$base_cfg_tmp" ] || rm -f "$base_cfg_tmp"; cannot "the configuration cannot be read: ${err%%"$LF"*}"; }
    json_load "$base_cfg_file"
  fi
  [ -z "$base_cfg_tmp" ] || rm -f "$base_cfg_tmp"
}
kind=$(json_text runner.kind none)

case $kind in
  none)
    target=$dir
    [ -z "$cdrel" ] || target="$dir/$cdrel"
    i=0
    while [ $i -lt ${#in_names[@]} ]; do export "${in_names[i]}=${in_files[i]}"; i=$((i + 1)); done
    i=0
    while [ $i -lt ${#out_names[@]} ]; do export "${out_names[i]}=${out_files[i]}"; i=$((i + 1)); done
    cd "$target" || exit 1
    exec bash -c "$cmdline" ;;
  container)
    rk_tool=$(json_text runner.tool docker)
    rk_image=$(json_get runner.image)
    rk_hosts=""
    rk_nhosts=0
    if [ "$(json_kind runner.hosts)" = array ]; then
      rk_nhosts=$(json_len runner.hosts)
      i=0
      while [ "$i" -lt "$rk_nhosts" ]; do
        rk_hosts="$rk_hosts$(json_get "runner.hosts[$i]")$LF"; i=$((i + 1))
      done
    fi
    # shellcheck source=scripts/lib/runner-container.sh
    . "$RUN_DIR/lib/runner-container.sh"
    runner_container_run
    exit $? ;;
  *)
    cannot "runner.kind $kind is not a runner this version knows" ;;
esac
