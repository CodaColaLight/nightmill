#!/usr/bin/env bash
# tests/test-strays-no-ps-env.sh - bug #588: on macOS 26 'ps -E' prints no environment, so strays.sh could not read the
# CLAUDECODE=1 mark of an orphan in the main checkout and silently reported fewer leftovers. When the mark cannot be read,
# strays.sh must say 'stray: not checked: unavailable (<reason>)' (or read the mark some other way and list the orphan).
# Runs on any system: uname, ps and lsof are stubs on PATH (macOS reading), ps lists processes but never an environment.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-strays-noenv.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

M="$tmp/repo"; B="$tmp/bin"
git init -q -b main "$M"
mkdir -p "$M/.claude" "$B"
cat > "$M/.claude/nightmill.json" <<'JSON'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "verification": { "check": "true" },
  "git": { "baseBranch": "main" },
  "parallel": { "roomCheck": true }
}
JSON

orphan=424242
printf '#!/bin/sh\necho Darwin\n' > "$B/uname"
cat > "$B/ps" <<EOS
#!/bin/sh
# a process list without environments, as 'ps -E' prints on macOS 26: the command only, no CLAUDECODE=1
printf '%s\n' "    1     0 Ss    10-00:00:00   0:05.00  10000 /sbin/launchd"
printf '%s\n' "  $orphan     1 R      01:00:00   1:00:00   2048 bash -c while :; do :; done"
EOS
cat > "$B/lsof" <<EOS
#!/bin/sh
printf 'p1\nn/\np$orphan\nn$M\n'
EOS
chmod +x "$B/uname" "$B/ps" "$B/lsof"

set +e
out=$(cd "$M" && env -u NIGHTMILL_PROCS_FIXTURE PATH="$B:$PATH" bash "$here/scripts/strays.sh" 2> "$tmp/err")
code=$?
set -e

case "$out" in
  "stray: not checked: unavailable ("*")")
    [ "$code" = 1 ] || fail "unavailable answer with exit code $code, expected 1: $out" ;;
  *"stray: process $orphan,"*)
    [ "$code" = 0 ] || fail "orphan listed with exit code $code: $out" ;;
  *) fail "ps gave no environment and the orphan marked CLAUDECODE=1 is neither listed nor reported as unavailable (exit $code): $out $(cat "$tmp/err")" ;;
esac
echo "ok: test-strays-no-ps-env"
