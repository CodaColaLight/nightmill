#!/usr/bin/env bash
# Regression test for #641: tests/test-gitbash-part-times.sh must not let a step with no recorded time count as 0
# silently: given a step list with a step it has no time for, it fails or warns. The step times and the check that no
# Git Bash part adds up to more than its limit live in tests/test-gitbash-part-times.sh alone (#651).
#   tests/test-gitbash-part-estimates.sh [<root>]
set -u
export LC_ALL=C
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-gb-est.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0

# a root whose check.sh has one more bash step, with no recorded time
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
[ "$fail" = 0 ] || exit 1
echo "OK: a step with no recorded time is flagged"
