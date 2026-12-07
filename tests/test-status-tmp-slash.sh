#!/usr/bin/env bash
# tests/test-status-tmp-slash.sh - bug #464: on macOS $TMPDIR ends in a slash and BSD mktemp keeps the double
# slash (T//nightmill-...). status.sh names the check record by the path the shell reports after cd, which has
# the double slash collapsed, so the smoke case 'check time, bad record' must build its expected line from the
# collapsed path too. This runs tests/smoke-status.sh with a stand-in mktemp first on the PATH that keeps the
# double slash like BSD mktemp, and expects it to pass. Only the case 'bad record' runs (SMOKE_STATUS_BAD_RECORD_ONLY): the
# other cases do not depend on the folder's spelling, and the whole file takes minutes. SMOKE_STATUS overrides the smoke file to run (a copy
# placed in tests/, since it finds its fixtures from its own folder).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
smoke="${SMOKE_STATUS:-$here/tests/smoke-status.sh}"
base=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-slash.XXXXXX")
trap 'rm -rf "$base"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

real=$(command -v mktemp)
mkdir "$base/bin" "$base/tmpdir"
cat > "$base/bin/mktemp" <<EOF
#!/usr/bin/env bash
# stand-in for BSD mktemp -d TEMPLATE: the folder is made, its name printed with a double slash before the last part
[ "\$1" = -d ] && [ "\$#" = 2 ] || exec "$real" "\$@"
made=\$("$real" -d "\$2")
printf '%s//%s\n' "\$(dirname "\$made")" "\$(basename "\$made")"
EOF
chmod +x "$base/bin/mktemp"

out=$(SMOKE_STATUS_BAD_RECORD_ONLY=1 PATH="$base/bin:$PATH" TMPDIR="$base/tmpdir/" bash "$smoke" 2>&1) \
  || fail "smoke-status.sh fails when the scratch folder path has a double slash: $(printf '%s\n' "$out" | tail -n 3)"
echo "ok: test-status-tmp-slash.sh"
