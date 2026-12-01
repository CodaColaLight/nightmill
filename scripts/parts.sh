#!/usr/bin/env bash
# scripts/parts.sh - a story delivered in several pull requests (iteration 82, #368).
#   parts.sh --spec <file> [--criteria <c>]
#     reads the optional "## Pull requests" section of a spec: "parts 1" without it, else "parts <m>" and one
#     "part TAB <k> TAB <list> TAB <what>" per part; a section that breaks a rule: one line on standard error, exit 1.
#   parts.sh --scan --issue <n> [--pr <file>|-] [--commits <checkout> <range>]
#     looks for a closing keyword next to #<n> in a pull request's title (the first line of <file>, or of standard
#     input with -) and body (the later lines), and in the whole message of every commit of <range>: one line per hit
#     on standard output and exit 1, or "parts: no closing keyword next to #<n>" and exit 0.
#   parts.sh -h | --help
#     prints the usage line on standard output and exits 0.
# Exit 2 for a usage error, an unreadable file or a failing git call. Read-only: no network, no file written, no
# temporary file. The rules are decisions 1, 2 and 4 of docs/specs/iteration-82-split-story-prs.md; the computation
# is in lib/parts.awk.
set -euo pipefail
usage_text="usage: parts.sh --spec <file> [--criteria <c>] | --scan --issue <n> [--pr <file>] [--commits <checkout> <range>]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() {
  echo "$usage_text" >&2
  exit 2
}

here=$(dirname "${BASH_SOURCE[0]}")
mode=""; spec=""; criteria=""; issue=""; pr=""; has_pr=0; checkout=""; range=""; has_commits=0
while [ $# -gt 0 ]; do
  case "$1" in
    --spec) [ $# -ge 2 ] && [ -z "$mode" ] || usage; mode=spec; spec=$2; shift ;;
    --criteria) [ $# -ge 2 ] && [ -z "$criteria" ] || usage; criteria=$2; shift ;;
    --scan) [ -z "$mode" ] || usage; mode=scan ;;
    --issue) [ $# -ge 2 ] && [ -z "$issue" ] || usage; issue=$2; shift ;;
    --pr) [ $# -ge 2 ] && [ "$has_pr" = 0 ] || usage; pr=$2; has_pr=1; shift ;;
    --commits) [ $# -ge 3 ] && [ "$has_commits" = 0 ] || usage; checkout=$2; range=$3; has_commits=1; shift 2 ;;
    *) usage ;;
  esac
  shift
done

if [ "$mode" = spec ]; then
  [ -n "$spec" ] && [ -z "$issue" ] && [ "$has_pr" = 0 ] && [ "$has_commits" = 0 ] || usage
  [ -z "$criteria" ] || [[ "$criteria" =~ ^[1-9][0-9]{0,3}$ ]] || usage
  if [ ! -f "$spec" ] || [ ! -r "$spec" ]; then echo "parts: cannot read $spec" >&2; exit 2; fi
  set +e
  res=$(LC_ALL=C awk -v MODE=spec -v CRITERIA="$criteria" -f "$here/lib/parts.awk" < "$spec")
  code=$?
  set -e
  if [ "$code" = 0 ]; then printf '%s\n' "$res"; exit 0; fi
  case "$res" in
    error$'\t'*) echo "parts: $spec: ${res#error$'\t'}" >&2; exit 1 ;;
    *) echo "parts: cannot read $spec" >&2; exit 2 ;;
  esac
fi

[ "$mode" = scan ] || usage
[ -z "$criteria" ] || usage
[[ "$issue" =~ ^[1-9][0-9]{0,9}$ ]] || usage
[ "$has_pr" = 1 ] || [ "$has_commits" = 1 ] || usage

# the pull request's text, read whole into a variable (no temporary file)
prtext=""
if [ "$has_pr" = 1 ]; then
  if [ "$pr" = - ]; then
    prtext=$(cat; printf x) || { echo "parts: cannot read standard input" >&2; exit 2; }
  else
    if [ ! -f "$pr" ] || [ ! -r "$pr" ]; then echo "parts: cannot read $pr" >&2; exit 2; fi
    prtext=$(cat -- "$pr"; printf x) || { echo "parts: cannot read $pr" >&2; exit 2; }
  fi
  prtext=${prtext%x}
fi

gitfail() { # gitfail <git args...>: run git again for its standard error, print it on one line, exit 2
  local e
  e=$(git "$@" 2>&1 >/dev/null || true)
  e=$(printf '%s' "$e" | tr '\r\n\t' '   ' | sed -E 's/ +/ /g; s/^ //; s/ $//')
  echo "parts: git failed: ${e:-git $1 failed}" >&2
  exit 2
}

hashes=""
if [ "$has_commits" = 1 ]; then
  case "$range" in -*|"") usage ;; esac
  hashes=$(git -C "$checkout" rev-list --reverse "$range" -- 2>/dev/null) || gitfail -C "$checkout" rev-list --reverse "$range" --
fi

# lines of a text as "line TAB <line>" records; a last line without a line end counts too
records() {
  local text=$1 l
  while IFS= read -r l || [ -n "$l" ]; do printf 'line\t%s\n' "$l"; done <<< "$text"
}

stream() {
  if [ "$has_pr" = 1 ]; then
    local title body
    title=${prtext%%$'\n'*}
    printf 'text\tthe title\n'
    printf 'line\t%s\n' "$title"
    if [ "$title" != "$prtext" ]; then
      body=${prtext#*$'\n'}
      body=${body%$'\n'}
      printf 'text\tthe body\n'
      [ -z "$body" ] || records "$body"
    fi
  fi
  local h msg
  for h in $hashes; do
    msg=$(git -C "$checkout" log -1 --format=%B "$h" 2>/dev/null) || gitfail -C "$checkout" log -1 --format=%B "$h"
    printf 'text\tcommit %s\n' "${h:0:7}"
    records "$msg"
  done
}

input=$(stream) || exit 2
set +e
res=$(printf '%s\n' "$input" | LC_ALL=C awk -v MODE=scan -v ISSUE="$issue" -f "$here/lib/parts.awk")
code=$?
set -e
case "$code" in
  0) echo "parts: no closing keyword next to #$issue"; exit 0 ;;
  1) printf '%s\n' "$res"; exit 1 ;;
  *) echo "parts: the scan failed" >&2; exit 2 ;;
esac
