#!/usr/bin/env bash
# tests/test-script-languages.sh - only companion/ may hold a script in another language (iteration 139, #519, decision
# record 0011). Called from tests/lint.sh. It runs tests/test-no-powershell.sh on scratch trees and reads its output
# and exit code. Like that file, it builds every name of a PowerShell file from a variable. Needs bash, git, grep.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-languages.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
bad=0
ext=ps1
ok='OK: no PowerShell script is left or named, and no script outside companion/ is in another language'

miss() { echo "FAIL: script-languages: $*" >&2; bad=1; }
line_of() { echo "FAIL: $1 is a script in another language; every script is bash, and only companion/ may use another one (decision record 0011)"; }
mktree() { # mktree <name>: sets d, a tree with the three PowerShell files that stay
  d="$tmp/$1"
  mkdir -p "$d/tests" "$d/tools" "$d/scripts"
  printf '%s\n' 'param([switch]$Quick)' '& bash "$root/tests/check.sh"' > "$d/tests/check.$ext"
  : > "$d/tools/make-icon.$ext"; : > "$d/tools/make-social-preview.$ext"
}
put() { # put <path in the tree> [<first line, printf escapes read>]
  mkdir -p "$(dirname "$d/$1")"
  printf '%b\n' "${2:-x}" > "$d/$1"
}
run() { out=$(bash "$here/tests/test-no-powershell.sh" "$d" 2>&1); rc=$?; }
refused() { # refused <case> <path>...: exit 1, and each path has its exact line, once
  local c=$1 p n; shift
  [ "$rc" = 1 ] || miss "$c: expected exit 1, got $rc"
  for p in "$@"; do
    n=$(printf '%s\n' "$out" | grep -cxF -- "$(line_of "$p")")
    [ "$n" = 1 ] || miss "$c: $p is refused $n times, expected once"
  done
}
only() { # only <case> <count>: the output holds that many FAIL lines and no more
  local n
  n=$(printf '%s\n' "$out" | grep -c '^FAIL')
  [ "$n" = "$2" ] || miss "$1: expected $2 FAIL lines, got $n: $out"
}

# the companion's folder, the pane and bash scripts are let through
mktree through
put companion/__main__.py
put companion/web/page.js
put companion/web/STYLE.TS
put companion/run '#!/usr/bin/env python3'
put hooks/panel.tsx
put hooks/panel.test.tsx
put scripts/a '#!/usr/bin/env bash'
put scripts/b '#!/bin/bash'
put scripts/c '#!/usr/bin/env bash\r'
put scripts/d '#!/bin/bash\r'
put scripts/e '#!/usr/bin/env -S FOO=1 bash'
put scripts/f.sh '#!/usr/bin/env bash'
run
[ "$rc" = 0 ] && [ "$out" = "$ok" ] || miss "let through: expected exit 0 and only '$ok', got exit $rc: $out"

# every extension of the list, and the places that look like an exception and are none
mktree extensions
paths=()
for e in py pyw js mjs cjs jsx ts mts cts tsx rb pl pm php lua tcl r go rs java kt cs swift bat cmd vbs fish zsh ksh csh; do
  put "scripts/x.$e"; paths+=("scripts/x.$e")
done
put scripts/a.py '#!/usr/bin/env python3'
for p in tools/b.JS docs/c.rb hooks/other.tsx tools/panel.tsx companion.py scripts/companion/a.py companion-old/a.py Companion/b.py; do
  put "$p"; paths+=("$p")
done
paths+=(scripts/a.py)
run
refused extension "${paths[@]}"
only extension "${#paths[@]}"

# a first line that names another interpreter than bash
mktree shebang
put scripts/a '#!/usr/bin/env python3'
put scripts/b '#!/usr/bin/env -S node'
put scripts/c '#!/bin/sh'
put scripts/d '#!/usr/bin/python3\r'
put scripts/e '#!/usr/bin/env -S FOO=1 python3'
put scripts/two\ words '#!/usr/bin/env python3'
run
refused shebang scripts/a scripts/b scripts/c scripts/d scripts/e 'scripts/two words'
only shebang 6

# the rule for PowerShell files holds in the companion's folder too
mktree powershell
put "companion/a.$ext"
run
[ "$rc" = 1 ] || miss "PowerShell in companion/: expected exit 1, got $rc"
printf '%s\n' "$out" | grep -F "FAIL: companion/a.$ext is a PowerShell file" >/dev/null || miss "PowerShell in companion/: rule 1 did not refuse it: $out"
only 'PowerShell in companion/' 1

# a git checkout: untracked files count, ignored ones and tracked files that are gone do not
mktree checkout
git -C "$d" init -q
put .gitignore 'scripts/ignored.py'
put scripts/ignored.py
put scripts/tracked.py
put scripts/gone.py
git -C "$d" add scripts/tracked.py scripts/gone.py
rm "$d/scripts/gone.py"
put scripts/new.py
run
refused checkout scripts/tracked.py scripts/new.py
# like rule 2, the check reads git's list only where git names the root as the shell does (not so in Git Bash)
if [ "$(git -C "$d" rev-parse --show-toplevel)" = "$(cd "$d" && pwd -P)" ]; then
  only checkout 2
fi

if [ "$bad" -ne 0 ]; then exit 1; fi
echo "OK: only companion/ holds a script in another language"
