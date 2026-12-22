#!/usr/bin/env bash
# Regression test for #636: no Git Bash part of CI may add up to more than its 75-minute limit. The split into parts is
# computed by tests/check.sh itself (--only @gitbash-<k> on a fixture step list built from the real `add bash` lines, so
# the marks are the real ones and each step only logs its name). The weights are the step times of run 51030186806
# (job "Git Bash smoke part 7 of 7", release PR #629), in seconds; a step not listed there weighs 0. No wall clock.
#   tests/test-gitbash-part-times.sh [<root>]
set -u
export LC_ALL=C
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
limit=$((75 * 60))
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-gb-times.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
log="$tmp/log"

weight() {
  case $1 in
    smoke-drive.sh) echo $((42 * 60 + 38)) ;;
    test-gh-call-keeps-caller-tmp.sh) echo $((17 * 60 + 55)) ;;
    smoke-pr-body.sh) echo $((16 * 60 + 30)) ;;
    test-fixed-lines.sh) echo $((11 * 60 + 16)) ;;
    smoke-prompt.sh) echo $((10 * 60 + 33)) ;;
    test-smoke-slot-interruption.sh) echo $((10 * 60 + 10)) ;;
    smoke-flow.sh) echo $((8 * 60 + 59)) ;;
    smoke-verdict.sh) echo $((8 * 60 + 18)) ;;
    *) echo 0 ;;
  esac
}

# the fixture: every real `add bash` line, with its marks, as a step that logs its name
awk '/^# steps: begin/ { on = 1; next } /^# steps: end/ { on = 0 } on && $1 == "add" && $2 == "bash" { print }' \
  "$root/tests/check.sh" | while read -r _ _ name marks; do
  first=""; slow=""; ci=""
  for m in $marks; do
    case $m in
      first) first=first ;;
      slow) slow=slow ;;
      jq|nogitbash|alone) ci="$ci${ci:+ }$m" ;;
    esac
  done
  printf '%s\techo %s >> "%s"\tbash\t\t%s\t%s\t%s\n' "$name" "$name" "$log" "$first" "$slow" "$ci"
done > "$tmp/steps.txt"
[ -s "$tmp/steps.txt" ] || { echo "FAIL: no bash step read from $root/tests/check.sh"; exit 1; }

fail=0
k=1
while :; do
  : > "$log"
  NIGHTMILL_CHECK_STEPS="$tmp/steps.txt" bash "$root/tests/check.sh" --jobs 1 --only "@gitbash-$k" >"$tmp/out" 2>"$tmp/err"
  rc=$?
  if [ "$rc" != 0 ]; then
    grep -q 'no Git Bash part' "$tmp/err" && break
    echo "FAIL: part $k: check.sh exit $rc: $(cat "$tmp/err")"; fail=1; break
  fi
  total=0; n=0
  while IFS= read -r s; do total=$((total + $(weight "$s"))); n=$((n + 1)); done < "$log"
  if [ "$total" -gt "$limit" ]; then
    echo "FAIL: Git Bash part $k ($n steps) adds up to $((total / 60))m$((total % 60))s, over the limit of $((limit / 60)) minutes"
    fail=1
  fi
  k=$((k + 1))
  [ "$k" -le 100 ] || break
done
[ "$fail" = 0 ] || exit 1
echo "OK: every Git Bash part adds up to at most $((limit / 60)) minutes"
