#!/usr/bin/env bash
# scripts/new-worktree.sh - an ad-hoc extra checkout, outside the slot system (nightmill).
#   new-worktree.sh fix/123-short-name
#   new-worktree.sh feat/foo --base main --skip-warmup
#   new-worktree.sh -h | --help   print the usage line on standard output and exit 0
# Creates <worktrees.root>/<branch with / as -> as a new branch from the base branch (or the branch
# itself if it already exists) and runs the configured warm-up commands (through scripts/run.sh when runner.kind is not
# none; iteration 156). For day-to-day tasks use
# slot.sh instead. Remove this one when done:  git worktree remove <dir>  (then git branch -d <branch>)
set -euo pipefail
usage_text="usage: new-worktree.sh <branch> [--base <ref>] [--skip-warmup]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

[ $# -ge 1 ] || { echo "$usage_text" >&2; exit 1; }
branch=$1; shift
base=""; skip=0
while [ $# -gt 0 ]; do
  case "$1" in
    --base) base=${2:?}; shift ;;
    --skip-warmup) skip=1 ;;
    *) echo "unknown option $1" >&2; exit 1 ;;
  esac
  shift
done

. "$(dirname "${BASH_SOURCE[0]}")/lib/json.sh"
if ! gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  # --path-format came with git 2.31: an older git is named, not taken for a missing checkout (bug 322)
  gv=$(git --version 2>/dev/null) || gv=""
  if [[ "$gv" =~ ([0-9]+)\.([0-9]+) ]] && { [ "${BASH_REMATCH[1]}" -lt 2 ] || { [ "${BASH_REMATCH[1]}" = 2 ] && [ "${BASH_REMATCH[2]}" -lt 31 ]; }; }; then
    echo "new-worktree.sh needs git 2.31 or newer; this is ${gv#git version }" >&2; exit 1
  fi
  echo "run new-worktree.sh from inside a git checkout of the project" >&2; exit 1
fi
main=$(dirname "$gitdir")
cfg="$main/.claude/nightmill.json"
[ -f "$cfg" ] || { echo "no $cfg (run /nightmill:init)" >&2; exit 1; }
json_load "$cfg" || exit 1
q() { json_get "$1"; }

base_branch=$(q git.baseBranch); base_branch=${base_branch:-main}
[ -n "$base" ] || base="origin/$base_branch"
root_rel=$(q worktrees.root); root_rel=${root_rel:-"../$(basename "$main")-wt"}
mkdir -p "$main/$root_rel"
root=$(cd "$main/$root_rel" && pwd)

slug=${branch//[\/\\]/-}
dir="$root/$slug"
[ ! -e "$dir" ] || { echo "$dir already exists" >&2; exit 1; }

git fetch origin "$base_branch"
if git show-ref --verify --quiet "refs/heads/$branch"; then
  git worktree add "$dir" "$branch"
else
  git worktree add --no-track -b "$branch" "$dir" "$base"
fi

# the runner (iteration 156): with runner.kind none the warm-up runs with bash -c as before; with any other kind each
# command goes through scripts/run.sh, which reads the base branch's configuration and runs it or says in one line why
# it cannot start. runner.kind itself comes from the base branch's configuration (decision 1): the file on
# origin/<git.baseBranch>, fetched just above, not the working tree's file, so a branch without the runner does not
# send the warm-up to the host. Only when that branch has no configuration is the working tree's file read.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# base_kind: sets runner_kind from the base branch's configuration; JSON_FLAT is the working tree's file again afterwards
base_kind() {
  local t k
  runner_kind=$(json_text runner.kind none)
  t=$(mktemp "${TMPDIR:-/tmp}/nightmill-new-worktree.XXXXXX") || { echo "cannot make a temporary file" >&2; return 1; }
  if git -C "$main" show "origin/$base_branch:.claude/nightmill.json" > "$t" 2>/dev/null; then
    if ! json_load "$t"; then
      rm -f "$t"; echo "origin/$base_branch:.claude/nightmill.json is not valid JSON" >&2; return 1
    fi
    k=$(json_text runner.kind none)
    json_load "$cfg" || { rm -f "$t"; return 1; }
    runner_kind=${k:-none}
  fi
  rm -f "$t"
}
runner_kind=none
if [ "$skip" = 0 ] && [ "$(json_len worktrees.warmup)" -gt 0 ]; then base_kind || exit 1; fi
if [ "$skip" = 0 ]; then
  count=$(json_len worktrees.warmup)
  for ((idx = 0; idx < count; idx++)); do
    where="$dir"
    d=$(json_get "worktrees.warmup[$idx].dir")
    if [ -n "$d" ]; then where="$dir/$d"; fi
    cmd=$(json_get "worktrees.warmup[$idx].command")
    echo "warm-up in $where: $cmd"
    if [ "$runner_kind" = none ]; then
      (cd "$where" && bash -c "$cmd")
    elif [ -n "$d" ]; then
      bash "$here/run.sh" --dir "$dir" --cd "$d" -- "$cmd"
    else
      bash "$here/run.sh" --dir "$dir" -- "$cmd"
    fi
  done
fi

# A port offset per worktree, from the name, so two servers can run at once.
sum=0
for ((i = 0; i < ${#slug}; i++)); do sum=$((sum + $(printf '%d' "'${slug:i:1}"))); done
offset=$((sum % 100))

ports() { # key=value lines, in file order
  local k
  while IFS= read -r k; do
    if [ -n "$k" ]; then printf '%s=%s\n' "$k" "$(json_get "worktrees.ports.$k")"; fi
  done < <(json_keys worktrees.ports)
}
echo
echo "Worktree ready: $dir"
echo "  cd '$dir'"
while IFS='=' read -r name p; do
  [ -n "$name" ] && echo "  port $name: $((p + offset))"
done < <(ports)
hint_count=$(json_len worktrees.runHints)
if [ "$hint_count" -gt 0 ]; then
  echo "Run it next to other checkouts:"
  for ((idx = 0; idx < hint_count; idx++)); do
    line=$(json_get "worktrees.runHints[$idx]")
    line=${line//\{slot\}/$offset}
    while IFS='=' read -r name p; do
      [ -n "$name" ] && line=${line//\{port.$name\}/$((p + offset))}
    done < <(ports)
    echo "  $line"
  done
fi
