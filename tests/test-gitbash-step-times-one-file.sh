#!/usr/bin/env bash
# Story #651: the Git Bash step times and the part-sum check live in one test file only
# (tests/test-gitbash-part-times.sh), and no test file counts an unknown step as 0.
#   tests/test-gitbash-step-times-one-file.sh [<root>]
set -u
export LC_ALL=C
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
cd "$root" || exit 1
fail=0
# The patterns are built from pieces so that this file does not match itself.
marker="smoke-drive.sh)"" echo"
fallback='\*)'' echo 0'

holders=$(grep -l "$marker" tests/*.sh | sort)
if [ "$holders" != "tests/test-gitbash-part-times.sh" ]; then
  echo "FAIL: the step times are held by: $(printf '%s' "$holders" | tr '\n' ' ')(want only tests/test-gitbash-part-times.sh)"
  fail=1
fi

# a weight() with a silent 0 fallback, in any test file
bad=$(grep -l "$fallback" tests/*.sh | sort)
if [ -n "$bad" ]; then
  echo "FAIL: a weight() counts an unknown step as 0 in: $(printf '%s' "$bad" | tr '\n' ' ')"
  fail=1
fi

# the one remaining copy still passes on its own
if ! bash tests/check.sh --only test-gitbash-part-times.sh > /dev/null 2>&1; then
  echo "FAIL: bash tests/check.sh --only test-gitbash-part-times.sh does not pass"
  fail=1
fi

# the probe that a step with no recorded time is flagged stays
out=$(bash tests/test-gitbash-part-estimates.sh 2>&1); rc=$?
if [ "$rc" != 0 ] || ! printf '%s' "$out" | grep -q 'OK: a step with no recorded time is flagged'; then
  echo "FAIL: tests/test-gitbash-part-estimates.sh no longer ends with the probe result: $out"
  fail=1
fi

[ "$fail" = 0 ] && echo "OK: the Git Bash step times live in one test file"
exit "$fail"
