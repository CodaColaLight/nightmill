#!/usr/bin/env bash
# tests/test-smoke-slot-locale.sh - tests/smoke-slot.sh pins the locale of the git it runs (#504): claim 3 counts git's
# English fetch error, which git prints in the user's language unless the file sets LC_ALL itself.
# Runs only the prologue of the file (everything before its first here= line) under de_DE.UTF-8, then git ls-remote of
# a missing path in that same shell, and requires the English text. SMOKE_SLOT_FILE points it at another copy of the file.
# Skips with a "skip:" line and exit 0 when that locale is not installed or git prints the error in English under it
# with no pin (then the test proves nothing).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

file=${SMOKE_SLOT_FILE:-tests/smoke-slot.sh}
loc=
avail=$(locale -a 2>/dev/null || true)
for l in de_DE.UTF-8 de_DE.utf8; do
  case $'\n'"$avail"$'\n' in
    *$'\n'"$l"$'\n'*) loc=$l; break ;;
  esac
done
[ -n "$loc" ] || { echo "skip: the locale de_DE.UTF-8 is not installed"; exit 0; }

d=$(mktemp -d "${TMPDIR:-/tmp}/locale.XXXXXX") || exit 1
trap 'rm -rf "$d"' EXIT
want='Could not read from remote repository'

# Without a pin: git must print German here, or the test proves nothing.
plain=$(LC_ALL=$loc LANG=$loc LANGUAGE=de git ls-remote "$d/no-such.git" 2>&1 || true)
case $plain in
  *"$want"*) echo "skip: git prints its messages in English under $loc"; exit 0 ;;
esac

prologue=$(awk '/^here=/ { exit } { print }' "$file")
[ -n "$prologue" ] || { echo "FAIL: no prologue (no here= line) in $file"; exit 1; }

msg=$(LC_ALL=$loc LANG=$loc LANGUAGE=de bash -c "$prologue"$'\n''git ls-remote "$1" 2>&1 || true' bash "$d/no-such.git")
case $msg in
  *"$want"*) echo "OK: $file pins git's messages to English under $loc" ;;
  *) echo "FAIL: under $loc git still prints its fetch error in the user's language after the prologue of $file: $msg"; exit 1 ;;
esac
