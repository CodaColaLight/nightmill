#!/usr/bin/env bash
# tests/test-wc-padding.sh - tests/test-lib-low-defects.sh passes where `wc -c` pads its count (BSD wc, macOS) (#466).
# A stand-in wc first on the PATH pads the number to 8 columns, as BSD wc does.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-wc-pad.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
real_wc=$(command -v wc)
mkdir "$tmp/bin"
cat > "$tmp/bin/wc" <<WC
#!/usr/bin/env bash
n=\$("$real_wc" "\$@")
printf '%8s\n' "\$n"
WC
chmod +x "$tmp/bin/wc"

echo "== the stand-in wc pads like BSD wc"
[ "$(echo abc | PATH="$tmp/bin:$PATH" wc -c)" = "       4" ] || { echo "FAIL: stand-in wc does not pad" >&2; exit 1; }

echo "== test-lib-low-defects.sh passes with a padding wc"
if out=$(PATH="$tmp/bin:$PATH" bash "$here/tests/test-lib-low-defects.sh" 2>&1); then
  echo "ok"
else
  echo "$out" >&2
  echo "FAIL: test-lib-low-defects.sh fails when wc -c pads its count" >&2
  exit 1
fi
