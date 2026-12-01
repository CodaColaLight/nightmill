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
pids="$tmp/survivor-pids"
: > "$pids"
# the stand-in that ignores TERM must not outlive this test
cleanup() {
  local p
  while read -r p; do
    [ -z "$p" ] || kill -9 "$p" 2>/dev/null || true
  done < "$pids"
  rm -rf "$tmp"
}
trap cleanup EXIT

mkdir -p "$tmp/slow"
cat > "$tmp/slow/sleep" <<EOS
#!/usr/bin/env bash
# a sleep that dies 1.6 s after TERM, as a slow runner would end it
"$real_sleep" "\$@" &
c=\$!
trap 'kill \$c 2>/dev/null; "$real_sleep" 1.6; exit 143' TERM
wait \$c
EOS
chmod +x "$tmp/slow/sleep"

out=$(PATH="$tmp/slow:$PATH" bash "$tmp/case9.sh" 2>&1)
case "$out" in
  *"FAIL: 9:"*) bad "case 9 fails when a sleep dies 1.6 s late, though none outlives the timeout for long: $out" ;;
  *OK-case-9*) ;;
  *) bad "the extracted case 9 did not run to its end: $out" ;;
esac

# a sleep that really survives the timeout: the timer sleep (1 s) of the hanging call leaves a 120 s sleep behind and
# records its pid in the list that case 9 reads (the first PATH folder of case 9 is its fake sleep folder)
mkdir -p "$tmp/stubborn"
cat > "$tmp/stubborn/sleep" <<EOS
#!/usr/bin/env bash
if [ "\$1" = 1 ]; then
  "$real_sleep" 120 > /dev/null 2>&1 < /dev/null &
  echo \$! >> "$pids"
  echo \$! >> "\${PATH%%:*}/../sleeps"
fi
exec "$real_sleep" "\$@"
EOS
chmod +x "$tmp/stubborn/sleep"

t0=$SECONDS
PATH="$tmp/stubborn:$PATH" bash "$tmp/case9.sh" > "$tmp/stubborn.out" 2>&1 < /dev/null
out=$(cat "$tmp/stubborn.out")
el=$((SECONDS - t0))
case "$out" in
  *"FAIL: 9: a sleep (pid "*") is still running"*) ;;
  *) bad "case 9 does not fail when a recorded sleep survives the timeout: $out" ;;
esac
[ "$el" -le 25 ] || bad "case 9 took ${el}s with a surviving sleep; the wait is not bounded"

[ "$fail" = 0 ] || exit 1
echo "OK: case 9 tolerates a slow teardown and still catches a surviving sleep"
