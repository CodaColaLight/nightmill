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

# a sleep that really survives the timeout; its duration (987) tells it from other sleeps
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

# What follows "still running" on the FAIL line. Git Bash's ps has no -o and shows the program path without arguments
# (/usr/bin/sleep), so the survivor is recognised by its pid and the program name, never by the argument 987.
line=$(printf '%s\n' "$out" | grep -F 'FAIL: 9: a sleep (pid ' | head -1)
rest=${line#*still running}
re_pid='\(pid ([0-9]+)\)'
pid=""
[[ "$line" =~ $re_pid ]] && pid=${BASH_REMATCH[1]}
if [ -z "$pid" ]; then
  bad "the FAIL line carries no survivor pid: $out"
else
  # the ps line of the survivor: its pid again, then at least one more field (age or start time), then the program
  re_ps="(^|[^0-9])${pid}[[:space:]]+[^[:space:]]+.*sleep"
  [[ "$rest" =~ $re_ps ]] || bad "the failure does not show a ps line of the surviving process (pid $pid, a field, sleep): $out"
fi
# the time at which the poll gave up and the time now: two clock values
re_clock='[0-9]{1,2}:[0-9]{2}:[0-9]{2}'
n=0
tail_=$rest
while [[ "$tail_" =~ $re_clock ]]; do
  n=$((n + 1))
  tail_=${tail_#*"${BASH_REMATCH[0]}"}
done
[ "$n" -ge 2 ] || bad "the failure shows $n clock values, expected the time the poll gave up and the time now: $out"

[ "$fail" = 0 ] || exit 1
echo "OK: case 9 names the surviving sleep (ps line, age, time the poll gave up)"
