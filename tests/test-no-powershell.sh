#!/usr/bin/env bash
# tests/test-no-powershell.sh - no PowerShell script is left, and none is named (iteration 68, #365, decision record
# 0004 step 4). Called from tests/lint.sh.
#   tests/test-no-powershell.sh [<root>]   # root: the checkout to read (default: this one)
# Rule 3: tests/check.ps1 exists, runs tests/check.sh, has no -PowerShell or --powershell option.
# Rule 1: the only PowerShell files are the three on the list below. Rule 2: no text file outside docs/ and
# CHANGELOG.md names another one. The cases at the end run rules 1 to 3 on scratch trees; they build every name of a
# PowerShell file from a variable, so this file names none.
# Rule 4 (iteration 139, #519, decision record 0011): no file outside companion/ is a script in another language, by its
# extension or its first line; hooks/panel.tsx and hooks/panel.test.tsx, which Claude Code runs, are exempt. Its cases
# are in tests/test-script-languages.sh.
# Exit 1 on any failure, else 0 with the line "OK: no PowerShell script is left or named, and no script outside
# companion/ is in another language". Needs bash, find, grep, sed.
set -euo pipefail
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}

ext=ps1

# other_language <root>: reads paths below <root>, one per line, and prints the FAIL line of rule 4 for each one that is a
# script in another language. Only builtins, no process per file: that is slow in Git Bash. A file that is gone is skipped.
other_language() ( # a subshell, so that the options below end with it
  set -f              # the first line is split into words, never expanded
  shopt -s nocasematch # for the extensions; [ ] still compares the exact case
  while IFS= read -r p; do
    [ -f "$1/$p" ] && [ -r "$1/$p" ] || continue
    found=0
    case "$p" in
      *.py | *.pyw | *.js | *.mjs | *.cjs | *.jsx | *.ts | *.mts | *.cts | *.tsx | *.rb | *.pl | *.pm | *.php | *.lua | \
        *.tcl | *.r | *.go | *.rs | *.java | *.kt | *.cs | *.swift | *.bat | *.cmd | *.vbs | *.fish | *.zsh | *.ksh | *.csh)
        found=1 ;;
      *)
        line=
        IFS= read -r line < "$1/$p" || true # false on a last line without a newline
        case "$line" in '#!'*) ;; *) continue ;; esac
        line=${line%$'\r'}
        read -r -a words <<< "${line#??}" || true
        interp=${words[0]:-}
        if [ "${interp##*/}" = env ]; then
          interp=
          for w in "${words[@]:1}"; do
            case "$w" in -* | *=*) ;; *) interp=$w; break ;; esac
          done
        fi
        [ "${interp##*/}" = bash ] || found=1 ;;
    esac
    [ "$found" = 0 ] ||
      echo "FAIL: $p is a script in another language; every script is bash, and only companion/ may use another one (decision record 0011)"
  done
)

# scan <root>: the FAIL lines of all rules on stdout
scan() {
  local r=$1 f p files
  while IFS= read -r f; do
    p=${f#"$r"/}
    case "$p" in
      "tests/check.$ext" | "tools/make-icon.$ext" | "tools/make-social-preview.$ext") continue ;;
    esac
    echo "FAIL: $p is a PowerShell file; only tests/check.$ext, tools/make-icon.$ext and tools/make-social-preview.$ext are left (decision record 0004)"
  done < <(find "$r" \( -name .git -o -path "$r/tmp" \) -prune -o -type f \
    \( -iname "*.$ext" -o -iname '*.psm1' -o -iname '*.psd1' \) -print | LC_ALL=C sort)
  # rule 3: tests/check.ps1 stays, as a wrapper that runs tests/check.sh and has no PowerShell option of its own
  if [ ! -f "$r/tests/check.$ext" ]; then
    echo "FAIL: tests/check.$ext is missing; it stays as a wrapper for tests/check.sh (#365)"
  else
    grep -q 'check\.sh' "$r/tests/check.$ext" || echo "FAIL: tests/check.$ext does not run tests/check.sh (#365)"
    if grep -qiE -e '[-$]PowerShell|--powershell' "$r/tests/check.$ext"; then
      echo "FAIL: tests/check.$ext still has a PowerShell option (#365)"
    fi
  fi
  # the files of rules 2 and 4 (quotePath: a name that is not ASCII is listed as it is, not quoted)
  if [ "$(git -C "$r" rev-parse --show-toplevel 2>/dev/null || true)" = "$(cd "$r" && pwd -P)" ]; then
    files=$(git -C "$r" -c core.quotePath=false ls-files -co --exclude-standard)
  else
    files=$(find "$r" \( -name .git -o -path "$r/tmp" \) -prune -o -type f ! -name '*.log' ! -name .DS_Store \
      ! -path "$r/.claude/settings.local.json" ! -path "$r/tests/forbidden-words.local.txt" -print | sed "s#^$r/##")
  fi
  # rule 4: a script in another language; companion/ in this exact case and the two files of the pane are exempt
  printf '%s\n' "$files" | { grep -v -e '^companion/' -e '^hooks/panel\.tsx$' -e '^hooks/panel\.test\.tsx$' -e '^$' || true; } |
    other_language "$r"
  # rule 2: one grep over every text file outside docs/, CHANGELOG.md and the three files of rule 1
  files=$(printf '%s\n' "$files" | grep -v -e '^docs/' -e '^CHANGELOG\.md$' -e "^tests/check\\.$ext\$" \
    -e "^tools/make-icon\\.$ext\$" -e "^tools/make-social-preview\\.$ext\$" -e '^$' || true)
  [ -n "$files" ] || return 0
  (cd "$r" && printf '%s\n' "$files" | tr '\n' '\0' | xargs -0 grep -HInoE "[A-Za-z0-9_-]+\\.$ext" 2>/dev/null || true) |
    awk -F: -v ext="$ext" '{
      path = $1; n = $2; name = $3
      for (i = 4; i <= NF; i++) name = name ":" $i
      if (name == "check." ext || name == "make-icon." ext || name == "make-social-preview." ext) next
      print "FAIL: " path ":" n " names " name ", which is gone (#365)"
    }'
}

bad=0
out=$(scan "$root")
if [ -n "$out" ]; then printf '%s\n' "$out" >&2; bad=1; fi

# The cases, on scratch trees.
work=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-nops.XXXXXX")
trap 'rm -rf "$work"' EXIT
n=0
mktree() { # sets $d: a tree with the three files that stay
  n=$((n + 1)); d="$work/c$n"
  mkdir -p "$d/tests" "$d/tools" "$d/scripts" "$d/docs"
  printf '%s\n' 'param([switch]$Quick)' '& bash "$root/tests/check.sh"' > "$d/tests/check.$ext"; : > "$d/tools/make-icon.$ext"; : > "$d/tools/make-social-preview.$ext"
}
expect() { # <case> <text, empty for no output>
  local got
  got=$(scan "$d" 2>&1) || true
  if [ -z "$2" ]; then
    [ -z "$got" ] || { echo "FAIL: no-powershell case $1: expected no output, got: $got" >&2; bad=1; }
  else
    case "$got" in
      *"$2"*) ;;
      *) echo "FAIL: no-powershell case $1: expected '$2', got: $got" >&2; bad=1 ;;
    esac
  fi
}
mktree; expect three ''
mktree; : > "$d/scripts/a.$ext"; expect 'rule 1 file' "FAIL: scripts/a.$ext is a PowerShell file; only tests/check.$ext, tools/make-icon.$ext and tools/make-social-preview.$ext are left (decision record 0004)"
mktree; mkdir -p "$d/tools/x" "$d/scripts/lib"; : > "$d/tools/x/Y.PS1"; : > "$d/scripts/lib/m.psm1"
expect 'rule 1 case' "FAIL: tools/x/Y.PS1 is a PowerShell file"
expect 'rule 1 psm1' "FAIL: scripts/lib/m.psm1 is a PowerShell file"
mktree; printf 'a\nrun slot.%s now\n' "$ext" > "$d/README.md"; expect 'rule 2 script' "FAIL: README.md:2 names slot.$ext, which is gone (#365)"
mktree; printf 'run tests/smoke-a.%s\n' "$ext" > "$d/README.md"; expect 'rule 2 test' "FAIL: README.md:1 names smoke-a.$ext, which is gone (#365)"
mktree; printf 'tests/check.%s tools/make-icon.%s *.%s tools/make-social-preview.%s\n' "$ext" "$ext" "$ext" "$ext" > "$d/README.md"; expect 'rule 2 kept names' ''
mktree; printf 'slot.%s\n' "$ext" > "$d/docs/a.md"; printf 'slot.%s\n' "$ext" > "$d/CHANGELOG.md"; expect 'rule 2 docs and changelog' ''
mktree; mkdir -p "$d/.claude" "$d/tmp"; printf 'slot.%s\n' "$ext" > "$d/.claude/settings.local.json"
printf 'slot.%s\n' "$ext" > "$d/tmp/x.txt"; printf 'slot.%s\n' "$ext" > "$d/a.log"; expect 'rule 2 ignored files' ''
mktree; rm "$d/tests/check.$ext"; expect 'rule 3 wrapper deleted' "FAIL: tests/check.$ext is missing"
mktree; printf 'param([switch]$PowerShell)\n& bash tests/check.sh\n' > "$d/tests/check.$ext"; expect 'rule 3 option left' "FAIL: tests/check.$ext still has a PowerShell option"
mktree; printf 'a="--powershell"\n& bash tests/check.sh\n' > "$d/tests/check.$ext"; expect 'rule 3 long option left' "still has a PowerShell option"
mktree; printf 'param([switch]$Quick)\n' > "$d/tests/check.$ext"; expect 'rule 3 no bash call' "FAIL: tests/check.$ext does not run tests/check.sh"

if [ "$bad" -ne 0 ]; then exit 1; fi
echo "OK: no PowerShell script is left or named, and no script outside companion/ is in another language"
