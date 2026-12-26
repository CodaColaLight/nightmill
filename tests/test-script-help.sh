#!/usr/bin/env bash
# Iteration 90 (#324), part 1: every user-facing script prints its usage on standard output and exits 0
# for -h and --help, in any position, before it runs git or gh.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nm-help.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }

mkdir -p "$tmp/out" "$tmp/bin"
for tool in gh git; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.log"\nexit 1\n' "$tool" "$tmp" > "$tmp/bin/$tool"
  chmod +x "$tmp/bin/$tool"
done
export PATH="$tmp/bin:$PATH"
export GIT_CEILING_DIRECTORIES="$tmp"

scripts="approval control dashboard drive gate history line load models new-worktree notes panel parts pick prompt pr-body release render-templates resume retro room slot stages status step strays template-board tester-files validate-config verdict watch-checks"

# run_help <label> <script> <args...>: sets code, out_text, err_text
run_help() {
  local label=$1 s=$2
  shift 2
  (cd "$tmp/out" && bash "$root/scripts/$s.sh" "$@") > "$tmp/o.txt" 2> "$tmp/e.txt" < /dev/null
  code=$?
  out_text=$(cat "$tmp/o.txt")
  err_text=$(cat "$tmp/e.txt")
  [ "$code" = 0 ] || bad "$label: exit code $code, expected 0 (stderr: $err_text)"
  [ -z "$err_text" ] || bad "$label: standard error is not empty: $err_text"
  [ -n "$out_text" ] || bad "$label: standard output is empty"
  case "${out_text%%$'\n'*}" in
    "usage: "*) ;;
    *) bad "$label: first line of standard output does not start with 'usage: ': ${out_text%%$'\n'*}" ;;
  esac
}

for s in $scripts; do
  run_help "$s.sh -h" "$s" -h
  short=$out_text
  run_help "$s.sh --help" "$s" --help
  [ "$short" = "$out_text" ] || bad "$s.sh: -h and --help print different text"
  declare "ref_$(echo "$s" | tr - _)=$out_text"
done

# the help word in a value position is still a help request, with the same text as --help alone
value_case() {
  local s=$1
  shift
  run_help "$s.sh $*" "$s" "$@"
  local ref
  ref=ref_$(echo "$s" | tr - _)
  [ "$out_text" = "${!ref}" ] || bad "$s.sh $*: text differs from $s.sh --help"
}
value_case slot --take --help
value_case new-worktree --help --base main
value_case gate --role -h
value_case release --version --help

[ ! -e "$tmp/calls.log" ] || bad "git or gh ran during a help request: $(cat "$tmp/calls.log")"

[ "$fail" = 0 ] && echo "test-script-help: ok"
exit "$fail"
