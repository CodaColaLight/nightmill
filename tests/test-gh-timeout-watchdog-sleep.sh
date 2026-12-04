#!/usr/bin/env bash
# Bug #473: gh_call (scripts/lib/gh.sh) must not leave a sleep behind when gh answers at once. On Git Bash the TERM that
# gh_call sends to its watchdog (or the watchdog's kill of its sleep) is sometimes lost, so a `sleep $GH_SECONDS` (up to
# 600 s) outlives the call. Here the loss is made certain: a stand-in `sleep` first on PATH ignores TERM (an ignored
# signal stays ignored across exec) and then execs the real sleep, so the watchdog's kill cannot stop it. gh_call is
# called with a gh that lives 1.5 s, exits 0 and GH_SECONDS=600. No sleep the watchdog started may still be alive after 5 s:
# a watchdog whose sleeps are bounded (about 1 s a step) is done in time; a `sleep 600` is not.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nm-gh-wd.XXXXXX") || exit 1
fail=0
bad() { echo "FAIL: $*"; fail=1; }
real_sleep=$(command -v sleep)
pids="$tmp/pids"
: > "$pids"
alive() {
  kill -0 "$1" 2>/dev/null || return 1
  # a zombie is dead for this purpose
  if [ -r "/proc/$1/stat" ]; then
    case "$(sed 's/^.*) //' "/proc/$1/stat" 2>/dev/null)" in Z*) return 1 ;; esac
  fi
  return 0
}
cleanup() {
  local p
  while read -r p _; do
    [ -z "$p" ] || kill -9 "$p" 2>/dev/null || true
  done < "$pids"
  rm -rf "$tmp"
}
trap cleanup EXIT

mkdir -p "$tmp/bin"
cat > "$tmp/bin/sleep" <<EOS
#!/usr/bin/env bash
trap '' TERM
echo "\$\$ \$*" >> "$pids"
exec "$real_sleep" "\$@"
EOS
# gh lives about 1.5 s: the watchdog starts (and the stand-in records) its first sleep before gh is gone, and the stand-in
# has long ignored TERM when gh_call's TERM arrives. A gh that exits at once could end before any sleep was started.
cat > "$tmp/bin/gh" <<EOS
#!/usr/bin/env bash
"$real_sleep" 1.5
exit 0
EOS
chmod +x "$tmp/bin/sleep" "$tmp/bin/gh"

# shellcheck disable=SC1091
. "$root/scripts/lib/gh.sh"
PATH="$tmp/bin:$PATH"
GH_SECONDS=600
rc=0
gh_call pr list || rc=$?
[ "$rc" = 0 ] || bad "gh_call returned $rc for a gh that exits 0"

# a run that recorded no sleep proves nothing (the old `sleep $GH_SECONDS` code would pass it): it fails
[ -s "$pids" ] || bad "no sleep of the watchdog was recorded while gh was running, so the test checked nothing"

# poll up to 5 s for every recorded sleep to end
left=""
t=0
while [ "$t" -lt 50 ]; do
  left=""
  while read -r p a; do
    [ -z "$p" ] || ! alive "$p" || left="$left $p(sleep $a)"
  done < "$pids"
  [ -z "$left" ] && break
  "$real_sleep" 0.1
  t=$((t + 1))
done
[ -z "$left" ] || bad "a sleep started by the watchdog is still running 5 s after gh_call returned:$left"

[ "$fail" = 0 ] || exit 1
echo "OK: gh_call leaves no sleep behind when gh answers, even if the watchdog's kill is lost"
