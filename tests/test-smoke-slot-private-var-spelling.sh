#!/usr/bin/env bash
# tests/test-smoke-slot-private-var-spelling.sh - bug 578: on macOS the temporary folder is /var/folders/... for the shell
# and /private/var/folders/... for git (/var is a link to private/var). Since #577 smoke-slot.sh builds QLOG from git's
# spelling, and its case "run-check quiet: the file is a directory" compared slot.sh's note (read through qnorm) with
# $QLOG unnormalised. This test makes the same shape on Linux: <d>/var is a link to <d>/private/var and TMPDIR is spelled
# through <d>/var, so git's spelling holds /private/var/ and the shell's holds /var/. No "run-check quiet" case may fail.
# SMOKE_SLOT_FILE points it at another copy of the file.
set -uo pipefail
# The /private/var spelling is a macOS one, and the whole smoke-slot.sh takes 17 minutes in Git Bash: skip it there.
case $(uname -s) in MINGW*|MSYS*|CYGWIN*) echo "skip: the /private/var spelling is a macOS one; not run in Git Bash"; exit 0 ;; esac
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
file=${SMOKE_SLOT_FILE:-$here/tests/smoke-slot.sh}
d=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-private-var.XXXXXX") || exit 1
trap 'rm -rf "$d"' EXIT
mkdir -p "$d/private/var/T"
ln -s private/var "$d/var" 2>/dev/null || { echo "skip: no symbolic links here"; exit 0; }

out=$(TMPDIR="$d/var/T" bash "$file" 2>&1) || true
case $out in
  *"FAIL: run-check quiet"*)
    echo "FAIL: smoke-slot.sh run-check quiet fails when git spells the temporary folder /private/var/: $(printf '%s\n' "$out" | grep -a 'FAIL: run-check quiet' | head -1 | cut -c1-300)"
    exit 1 ;;
esac
echo "OK: run-check quiet compares the log path the same when it is spelled /private/var/"
