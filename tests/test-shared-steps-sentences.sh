#!/usr/bin/env bash
# tests/test-shared-steps-sentences.sh - bug #587: the Shared step sentence that tests/test-shared-steps.sh (check 5)
# reports for a skill that may not hold one must be printed whole, not empty. Under bash 3.2 (macOS) a read with the
# byte 1 in IFS lost the separator, so the sentence came out empty.
#   bash tests/test-shared-steps-sentences.sh
# Runs the test on a throwaway root with one Shared step sentence in skills/spec/SKILL.md and reads the FAIL line of check 5.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-sentences.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
root=$tmp/root
mkdir -p "$root/skills/spec"
printf '# Spec\n\n## Elsewhere\n\n**Shared step:** read `${CLAUDE_PLUGIN_ROOT}/skills/shared/reporting.md` ("Reporting the steps") before the first report. Then more text.\n' > "$root/skills/spec/SKILL.md"
bad=0
fail() { echo "FAIL: $*"; bad=1; }

out=$(bash "$here/tests/test-shared-steps.sh" "$root" 2>&1)
want='FAIL: skills/spec/SKILL.md has a Shared step sentence that decision 4 does not place: **Shared step:** read `${CLAUDE_PLUGIN_ROOT}/skills/shared/reporting.md` ("Reporting the steps") before the first report.'
line=$(printf '%s\n' "$out" | grep -F 'skills/spec/SKILL.md has a Shared step sentence' | head -1)
if [ -z "$line" ]; then
  fail "no line names the Shared step sentence of skills/spec/SKILL.md"
elif [ "$line" != "$want" ]; then
  fail "the sentence is not printed whole: got [$line]"
fi

if [ "$bad" = 0 ]; then echo "SHARED STEPS SENTENCES OK"; exit 0; fi
echo "SHARED STEPS SENTENCES FAILED"
exit 1
