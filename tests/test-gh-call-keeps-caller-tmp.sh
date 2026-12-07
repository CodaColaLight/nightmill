#!/usr/bin/env bash
# Bug #531: status.sh failed now and then in the Linux smoke job because its temporary folder (made with mktemp -d, removed
# by its EXIT trap) was gone mid-run. gh_call (scripts/lib/gh.sh) starts a watchdog subshell and kills it as soon as gh
# has answered; a caller's EXIT trap must never run in that subshell, so the caller's folder stays until the caller ends.
# The test calls gh_call many times with a gh that answers at once (the watchdog is killed right after it starts, the
# window of the race) under the same kind of trap as status.sh, and checks the folder after every call.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-gh-call-tmp.XXXXXX")
trap 'rm -rf "$out"' EXIT
cat > "$out/probe.sh" <<'PROBE'
set -u
. "$1/scripts/lib/gh.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-status.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
gh() { :; }
i=0
while [ "$i" -lt "$2" ]; do
  i=$((i + 1))
  gh_call project view || true
  [ -d "$tmp" ] || { echo "temporary folder $tmp gone after gh_call number $i"; exit 3; }
done
echo "kept through $2 calls"
PROBE
rounds=0
while [ "$rounds" -lt 6 ]; do
  rounds=$((rounds + 1))
  msg=$(bash "$out/probe.sh" "$root" 3000 2>&1) || { echo "FAIL: round $rounds: $msg"; exit 1; }
done
echo "ok"
