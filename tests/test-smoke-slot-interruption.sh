#!/usr/bin/env bash
# tests/test-smoke-slot-interruption.sh - the interruption section of tests/smoke-slot.sh passes when the file runs as a
# background job (bug #602). tests/check.sh runs every test as a background job, and a shell that starts a job without job
# control makes the job ignore INT; a take started under that (set -m or not) then has to still end after the INT sent to
# its group. On macOS (bash 3.2) the take did not end: "the take did not end within 60 s after the signal".
# Builds a copy of the file that keeps the set-up (the prologue, the reports and the claim helpers), skips the run-check
# and keep-fresh sections and the claim and retry cases, runs the interruption case 1 (INT and TERM in the warm-up) and
# stops before the next section; runs the copy in the background and requires exit 0. SMOKE_SLOT_FILE points it at
# another copy of the file.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
repo=$(pwd)

file=${SMOKE_SLOT_FILE:-tests/smoke-slot.sh}
d=$(mktemp -d "${TMPDIR:-/tmp}/intr-bg.XXXXXX") || exit 1
trap 'rm -rf "$d"' EXIT

awk -v repo="$repo" '
  /^echo "== 13 a slot is freed/ { exit }
  /^here=/ { print "here=\"" repo "\""; next }
  /^echo "== run-check/ { skip = 1 }
  /^echo "== claim \(iteration 34\)"/ { skip = 0 }
  skip { next }
  /^(claim|retry)_case[0-9]+$/ { next }
  /^intr_case[2-7]$/ { next }
  /^if \[ "\$reader_ok" = 1 \]; then intr_case3/ { next }
  { print }
' "$file" > "$d/copy.sh"
grep -q '^intr_case1$' "$d/copy.sh" || { echo "FAIL: no intr_case1 call in $file"; exit 1; }
grep -q '^echo "== interruption' "$d/copy.sh" || { echo "FAIL: no interruption section in $file"; exit 1; }

# As a background job of this shell: no job control here, so the job starts with INT ignored, as under tests/check.sh.
bash "$d/copy.sh" >"$d/out" 2>"$d/err" </dev/null &
pid=$!
rc=0
wait "$pid" || rc=$?
if [ "$rc" != 0 ]; then
  echo "FAIL: the interruption section failed as a background job (exit $rc): $(grep -v '^HEAD is' "$d/err" | tail -n 5)"
  exit 1
fi
grep -q '^== interruption' "$d/out" || { echo "FAIL: the copy never reached the interruption section"; exit 1; }
echo "OK: the interruption section passes as a background job"
