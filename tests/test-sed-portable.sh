#!/usr/bin/env bash
# Regression test for bug #463: tests/test-ci-parts.sh case 'gbif' fails on macOS because BSD sed rejects
# its range-and-append script. In a double-quoted bash string a backslash before a newline is a line
# continuation: bash drops both, so `a\` + newline + text reaches sed as the one-line `a text`, which GNU sed
# accepts and BSD sed refuses ("command a expects \ followed by text"). A sed append, insert or change
# command whose `\` is the last character of a line that opens a double-quoted string is therefore not portable;
# the script must be single-quoted (or the newline written another way).
# Exit 1 on any failure, else 0 with the line "OK: the sed scripts are portable". Needs bash and awk.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
f="$root/tests/test-ci-parts.sh"
fail=0
[ -f "$f" ] || { echo "FAIL: $f is missing"; exit 1; }
bad=$(awk '
  { line = $0; q = gsub(/"/, "\"", line) }
  q % 2 == 1 && $0 ~ /[\/}; ][aic]\\$/ && $0 ~ /"[^"]*[aic]\\$/ { printf "%d: %s\n", NR, $0 }
' "$f")
if [ -n "$bad" ]; then
  echo "FAIL: a sed a, i or c command ends its line with a backslash inside a double-quoted string (bash joins the lines, BSD sed rejects the one-line form):"
  echo "$bad"
  fail=1
fi
[ "$fail" = 0 ] && echo "OK: the sed scripts are portable"
exit "$fail"
