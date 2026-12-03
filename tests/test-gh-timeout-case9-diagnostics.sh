#!/usr/bin/env bash
# Bug #473: case 9 of tests/test-gh-timeout.sh failed in Git Bash with only "a sleep (pid N) is still running", so the
# log never showed whether the survivor was a stuck wrapper or a slow death. When case 9 finds a recorded sleep that
# is still alive after its poll, the failure output must say what the survivor is: its ps line, its age, and the time
# at which the poll gave up. Here case 9 is run alone (as tests/test-gh-timeout-slow-teardown.sh does) with a sleep
# that really survives, and the output is checked for those three facts. This does not show the flake is fixed (the
# cause is not known); it shows the next failure can be told apart.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
src="$root/tests/test-gh-timeout.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nm-gh-diag.XXXXXX") || exit 1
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
cleanup() {
  local p
  while read -r p; do
    [ -z "$p" ] || kill -9 "$p" 2>/dev/null || true
  done < "$pids"
  rm -rf "$tmp"
}
trap cleanup EXIT

# a sleep that really survives the timeout; its duration (987) marks it in a ps line
mkdir -p "$tmp/stubborn"
cat > "$tmp/stubborn/sleep" <<EOS
#!/usr/bin/env bash
if [ "\$1" = 1 ]; then
  "$real_sleep" 987 > /dev/null 2>&1 < /dev/null &
  echo \$! >> "$pids"
  echo \$! >> "\${PATH%%:*}/../sleeps"
fi
exec "$real_sleep" "\$@"
EOS
chmod +x "$tmp/stubborn/sleep"

PATH="$tmp/stubborn:$PATH" bash "$tmp/case9.sh" > "$tmp/out" 2>&1 < /dev/null
out=$(cat "$tmp/out")
case "$out" in
  *"FAIL: 9: a sleep (pid "*") is still running"*) ;;
  *) bad "case 9 does not fail when a recorded sleep survives the timeout: $out" ;;
esac

# the survivor's ps line: its command, which the pid message alone does not hold
case "$out" in
  *"sleep 987"*) ;;
  *) bad "the failure does not show the ps line of the surviving process (expected 'sleep 987'): $out" ;;
esac
# its age
shopt -s nocasematch
re_age='(age|etime|elapsed|running for|started)'
[[ "$out" =~ $re_age ]] || bad "the failure does not show the age of the surviving process: $out"
# the time at which the poll gave up
re_time='([0-9]{1,2}:[0-9]{2}:[0-9]{2}|gave up|giving up|poll ended|poll stopped)'
[[ "$out" =~ $re_time ]] || bad "the failure does not show when the poll gave up: $out"
shopt -u nocasematch

[ "$fail" = 0 ] || exit 1
echo "OK: case 9 names the surviving sleep (ps line, age, time the poll gave up)"
