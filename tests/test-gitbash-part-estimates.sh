#!/usr/bin/env bash
# Regression test for #641 (two halves).
#  1. tests/test-gitbash-part-times.sh must not let a step with no recorded time count as 0 silently: given a step list
#     with a step it has no time for, it fails or warns.
#  2. With the times of run 51168653365 (job "Git Bash smoke part 9 of 9") and 8 minutes estimated for
#     test-smoke-tester-files-spelling.sh, no Git Bash part adds up to more than 75 minutes, with a margin of 3 minutes.
#   tests/test-gitbash-part-estimates.sh [<root>]
set -u
export LC_ALL=C
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-gb-est.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0

# half 1: a root whose check.sh has one more bash step, with no recorded time
mkdir -p "$tmp/root/tests"
cp -R "$root/scripts" "$tmp/root/scripts"
cp "$root/tests/test-gitbash-part-times.sh" "$tmp/root/tests/test-gitbash-part-times.sh"
awk '{ print } !done && /^add bash test-smoke-tester-files-spelling\.sh/ { print "add bash test-zzz-unrecorded-step.sh"; done = 1 }' \
  "$root/tests/check.sh" > "$tmp/root/tests/check.sh"
grep -q 'test-zzz-unrecorded-step.sh' "$tmp/root/tests/check.sh" || { echo "FAIL: could not add the probe step"; exit 1; }
out=$(bash "$tmp/root/tests/test-gitbash-part-times.sh" "$tmp/root" 2>&1); rc=$?
if [ "$rc" = 0 ] && ! printf '%s' "$out" | grep -qi 'warn\|no recorded\|unrecorded\|no time'; then
  echo "FAIL: a step with no recorded time counts as 0 without a failure or a warning: $out"
  fail=1
fi

# half 2: the sum of each part, with an estimate for the step that has no recorded time
weight() {
  case $1 in
    smoke-drive.sh) echo $((42 * 60 + 38)) ;;
    test-gh-call-keeps-caller-tmp.sh) echo $((17 * 60 + 55)) ;;
    smoke-pr-body.sh) echo $((16 * 60 + 30)) ;;
    test-fixed-lines.sh) echo $((11 * 60 + 16)) ;;
    smoke-prompt.sh) echo $((10 * 60 + 33)) ;;
    test-smoke-slot-interruption.sh) echo $((12 * 60 + 28)) ;;
    smoke-flow.sh) echo $((8 * 60 + 59)) ;;
    smoke-verdict.sh) echo $((8 * 60 + 18)) ;;
    smoke-tester-files.sh) echo $((7 * 60 + 50)) ;;
    smoke-resume.sh) echo $((3 * 60 + 38)) ;;
    test-resume-calls.sh) echo $((4 * 60)) ;;
    test-smoke-tester-files-spelling.sh) echo $((8 * 60)) ;;
    *) echo 0 ;;
  esac
}
limit=$((72 * 60))
log="$tmp/log"
awk '/^# steps: begin/ { on = 1; next } /^# steps: end/ { on = 0 } on && $1 == "add" && $2 == "bash" { print }' \
  "$root/tests/check.sh" | while read -r _ _ name marks; do
  first=""; slow=""; ci=""
  for m in $marks; do
    case $m in first) first=first ;; slow) slow=slow ;; jq|nogitbash|alone) ci="$ci${ci:+ }$m" ;; esac
  done
  printf '%s\techo %s >> "%s"\tbash\t\t%s\t%s\t%s\n' "$name" "$name" "$log" "$first" "$slow" "$ci"
done > "$tmp/steps.txt"
k=1
while [ "$k" -le 100 ]; do
  : > "$log"
  NIGHTMILL_CHECK_STEPS="$tmp/steps.txt" bash "$root/tests/check.sh" --jobs 1 --only "@gitbash-$k" >"$tmp/out" 2>"$tmp/err"
  rc=$?
  if [ "$rc" != 0 ]; then
    grep -q 'no Git Bash part' "$tmp/err" && break
    echo "FAIL: part $k: check.sh exit $rc: $(cat "$tmp/err")"; fail=1; break
  fi
  total=0
  while IFS= read -r s; do total=$((total + $(weight "$s"))); done < "$log"
  if [ "$total" -gt "$limit" ]; then
    echo "FAIL: Git Bash part $k adds up to $((total / 60))m$((total % 60))s, over $((limit / 60)) minutes"
    fail=1
  fi
  k=$((k + 1))
done
[ "$fail" = 0 ] || exit 1
echo "OK: unrecorded steps are flagged and every Git Bash part stays under the limit"
