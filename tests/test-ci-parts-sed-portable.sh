#!/usr/bin/env bash
# Regression test for #505: a sed script in tests/test-ci-parts.sh must not close a { } group on the
# line that ends a backslash-newline replacement ("...text/}'"). BSD sed (macOS) reads that differently
# from GNU sed and applies nothing, so the lint fails on macOS only. Put the "}" on its own line, or
# build the changed file with awk (ci_awk), as the cases evgone and evtwo do.
set -u
export LC_ALL=C
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
file="$here/test-ci-parts.sh"

bad=$(awk '
  prev ~ /\\$/ && index($0, "/}\047") { printf "line %d: %s\n", NR, $0 }
  { prev = $0 }
' "$file")

if [ -n "$bad" ]; then
  echo "FAIL: a sed script in tests/test-ci-parts.sh closes a { } group after a backslash-newline replacement on the same line (BSD sed does not apply it):"
  echo "$bad"
  exit 1
fi
echo "ok: no sed script in tests/test-ci-parts.sh closes a { } group on a continuation line"
