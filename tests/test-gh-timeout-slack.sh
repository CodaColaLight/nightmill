#!/usr/bin/env bash
# Bug #510: tests/test-gh-timeout.sh must not count the runner's speed. A wall-clock bound on a script run
# (`[ "$el" -le N ]`, `[ $((SECONDS - t0)) -le N ]`) fails on a loaded Git Bash runner although the script ended at its
# timeout. The fake gh hangs for 30 s, so a bound is still a proof of "did not wait for gh" only below 30 s; to leave a
# loaded runner room it must be at least 20 s. A bound outside 20..29, such as 1 to 8, is red; no wall-clock bound at all
# (counts and the time line instead) is green.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
f="$root/tests/test-gh-timeout.sh"
fail=0
[ -f "$f" ] || { echo "FAIL: tests/test-gh-timeout.sh does not exist"; exit 1; }
n=0
while IFS= read -r line; do
  n=$((n + 1))
  case "$line" in \#*) continue ;; esac
  case "$line" in
    *'$el'*' -le '*|*'SECONDS'*' -le '*) ;;
    *) continue ;;
  esac
  rest=${line#* -le }
  bound=${rest%%[!0-9]*}
  case "$bound" in ''|*[!0-9]*) continue ;; esac
  if [ "$bound" -lt 20 ] || [ "$bound" -gt 29 ]; then
    echo "FAIL: tests/test-gh-timeout.sh: a wall-clock bound of $bound s leaves no margin for a loaded runner (needs 20..29, or none): $line"
    fail=1
  fi
done < "$f"
[ "$fail" = 0 ] && echo "ok: test-gh-timeout.sh has no tight wall-clock bound"
exit "$fail"
