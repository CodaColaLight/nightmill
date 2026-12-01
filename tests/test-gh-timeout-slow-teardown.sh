#!/usr/bin/env bash
# Bug #465: case 9 of tests/test-gh-timeout.sh ("no sleep is left") waits a fixed 1 s after the timeout and then
# fails on any recorded sleep that is still alive. On macOS and in Git Bash a process dies a little later than on
# Linux, so the case fails although no sleep outlives the timeout for long. Here case 9 is run alone (the preamble of
# the test file and the block between its "# 9." and "# 10." marks) with a sleep that takes 1.6 s to die after TERM.
# A case 9 that waits for the sleeps to end (with a bound) passes; the 1 s fixed wait fails.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
src="$root/tests/test-gh-timeout.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nm-gh-slow.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }

start=$(grep -n '^# 9\. ' "$src" | head -1 | cut -d: -f1)
stop=$(grep -n '^# 10\. ' "$src" | head -1 | cut -d: -f1)
pre=$(grep -n '^# 1\. ' "$src" | head -1 | cut -d: -f1)
{ [ -n "$start" ] && [ -n "$stop" ] && [ -n "$pre" ]; } || { echo "FAIL: cannot find case 9 in tests/test-gh-timeout.sh"; exit 1; }
{
  sed -n "1,$((pre - 1))p" "$src" | sed "s|\$(dirname \"\$0\")/\.\.|$root|"
  echo 'timed() { local t0=$SECONDS; "$@" 2> "$tmp/err"; rc=$?; el=$((SECONDS - t0)); }'
  sed -n "${start},$((stop - 1))p" "$src"
  echo '[ "$fail" = 0 ] || exit 1'
  echo 'echo OK-case-9'
} > "$tmp/case9.sh"

real_sleep=$(command -v sleep)
mkdir -p "$tmp/slow"
cat > "$tmp/slow/sleep" <<EOS
#!/usr/bin/env bash
# a sleep that dies 1.6 s after TERM, as a slow runner would end it
trap '"$real_sleep" 1.6; exit 143' TERM
"$real_sleep" "\$@" &
wait \$!
EOS
chmod +x "$tmp/slow/sleep"

out=$(PATH="$tmp/slow:$PATH" bash "$tmp/case9.sh" 2>&1)
case "$out" in
  *"FAIL: 9:"*) bad "case 9 fails when a sleep dies 1.6 s late, though none outlives the timeout for long: $out" ;;
  *OK-case-9*) ;;
  *) bad "the extracted case 9 did not run to its end: $out" ;;
esac

[ "$fail" = 0 ] || exit 1
echo "OK: case 9 tolerates a slow teardown"
