#!/usr/bin/env bash
# tests/test-smoke-slot-tmp-spelling.sh - bug 576: in Git Bash on Windows the temporary folder is spelled /tmp/... by the
# shell and /c/Users/.../Temp/... by slot.sh, and the section "run-check quiet" of tests/smoke-slot.sh compared the two
# spellings of the same file as different. On Linux the same difference is a TMPDIR that is a symbolic link: the test
# builds the log path from $tmp, slot.sh prints the folder it reaches. The test runs smoke-slot.sh with such a TMPDIR and
# requires that no "run-check quiet" case fails. SMOKE_SLOT_FILE points it at another copy of the file.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
file=${SMOKE_SLOT_FILE:-$here/tests/smoke-slot.sh}
d=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-tmp-spelling.XXXXXX") || exit 1
trap 'rm -rf "$d"' EXIT
mkdir "$d/real"
ln -s "$d/real" "$d/link" 2>/dev/null || { echo "skip: no symbolic links here"; exit 0; }

out=$(TMPDIR="$d/link" bash "$file" 2>&1) || true
case $out in
  *"FAIL: run-check quiet"*)
    echo "FAIL: smoke-slot.sh run-check quiet fails when the temporary folder is spelled through a link: $(printf '%s\n' "$out" | grep -a 'FAIL: run-check quiet' | head -1 | cut -c1-300)"
    exit 1 ;;
esac
echo "OK: run-check quiet reads the log path the same under a linked TMPDIR"
