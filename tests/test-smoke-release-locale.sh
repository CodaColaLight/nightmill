#!/usr/bin/env bash
# tests/test-smoke-release-locale.sh - tests/smoke-release.sh gives the same result in a locale that is not C (#503).
# A locale that ignores punctuation when it collates sorts ".claude-plugin/plugin.json" after "CHANGELOG.md", so a
# list that is sorted with the locale's rules and compared byte for byte fails. This does not run the whole smoke
# test (minutes): it takes the one comparison out of the file under test (the `changed=$(git diff --name-only ...)`
# line and the check on the next line) and runs it under de_DE.UTF-8 in a tiny repository whose two branches differ
# in exactly the three files. SMOKE_RELEASE_FILE points at another copy of the file under test (default: the real one).
# Skips (exit 0, "skip:" line) when de_DE.UTF-8 is not installed.
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
target=${SMOKE_RELEASE_FILE:-$here/tests/smoke-release.sh}

locales=$(locale -a 2>/dev/null || true)
loc=""
for cand in de_DE.UTF-8 de_DE.utf8; do
  case "
$locales
" in *"
$cand
"*) loc=$cand; break ;; esac
done
if [ -z "$loc" ]; then
  echo "skip: no de_DE.UTF-8 locale installed; cannot check smoke-release.sh in a non-C locale"
  exit 0
fi

[ -f "$target" ] || { echo "FAIL: $target not found" >&2; exit 1; }
n=$(grep -n 'changed=\$(git diff --name-only' "$target" | head -1 | cut -d: -f1 || true)
[ -n "$n" ] || { echo "FAIL: no 'changed=\$(git diff --name-only ...' line in $target" >&2; exit 1; }
cmp_line=$(sed -n "$((n + 1))p" "$target")
case "$cmp_line" in
  *'"$changed"'*'unexpected files changed'*) ;;
  *) echo "FAIL: the line after 'changed=' in $target is not the comparison of \$changed: $cmp_line" >&2; exit 1 ;;
esac
snippet=$(sed -n "${n},$((n + 1))p" "$target")

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-release-locale.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
(
  cd "$tmp"
  git init -q -b main .
  git config user.email t@example.com
  git config user.name t
  mkdir .claude-plugin
  echo a > .claude-plugin/plugin.json; echo a > CHANGELOG.md; echo a > README.md; echo a > other.txt
  git add -A; git commit -q -m base
  git checkout -q -b release/v0.2.0
  echo b > .claude-plugin/plugin.json; echo b > CHANGELOG.md; echo b > README.md
  git commit -q -a -m release
  git checkout -q main
) >/dev/null

script="fail() { echo \"FAIL: \$*\" >&2; exit 1; }
$snippet"
if (cd "$tmp" && LC_ALL=$loc LANG=$loc bash -c "$script"); then
  echo "OK: the changed-files comparison of smoke-release.sh passes under $loc"
else
  echo "FAIL: smoke-release.sh compares the changed files wrongly under $loc" >&2
  exit 1
fi
