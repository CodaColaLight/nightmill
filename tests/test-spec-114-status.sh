#!/usr/bin/env bash
# tests/test-spec-114-status.sh - regression test for #594: iteration 114 was delivered in PR #593, but line 3 of its
# spec still said `Status: draft, awaiting approval (#541)`. Line 3 reads the delivered form the other delivered specs
# use.
#   tests/test-spec-114-status.sh [<root>]
set -uo pipefail
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
spec="$root/docs/specs/iteration-114-one-command-pick.md"
want='Status: delivered in iteration 114 (PR #593)'

if [ ! -f "$spec" ]; then
  echo "FAIL: $spec is missing"; exit 1
fi
got=$(sed -n 3p "$spec" | tr -d '\r')
if [ "$got" != "$want" ]; then
  echo "FAIL: line 3 of docs/specs/iteration-114-one-command-pick.md is '$got', expected '$want'"; exit 1
fi
echo "ok: line 3 of the spec of iteration 114 says delivered in PR #593"
