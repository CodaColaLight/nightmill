#!/usr/bin/env bash
# Regression test for #462: tests/test-spec-size-limit.sh (its validate case 'maxSpecLines 120 under --strict') failed
# on macOS, whose bash 3.2 reads the quotes inside "${ex/'pattern'/"replacement"}" differently from bash 5. Bash 5 can
# emulate that reading with BASH_COMPAT=32 (the quote handling of 3.2 is kept up to compat level 42), so the
# test runs under it and expects the same result as on a current bash. Usage: bash tests/test-spec-size-bash32.sh [repository path]
set -uo pipefail
cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" || exit 1
fail=0
if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
  echo "test-spec-size-bash32: skipped (the shell is already an old bash; the other test covers it)"
  exit 0
fi
for c in 32 42; do
  out=$(BASH_COMPAT=$c bash tests/test-spec-size-limit.sh 2>&1); rc=$?
  bad=0
  [ "$rc" != 0 ] && bad=1
  case $'\n'$out in *$'\n'FAIL:*) bad=1 ;; esac
  if [ "$bad" = 1 ]; then
    echo "FAIL: test-spec-size-limit.sh under BASH_COMPAT=$c exits $rc: $(grep '^FAIL:' <<<"$out" | head -3 | tr '\n' ' ' | cut -c1-300)"
    fail=1
  fi
done
[ "$fail" = 0 ] && echo "test-spec-size-bash32: ok"
exit "$fail"
