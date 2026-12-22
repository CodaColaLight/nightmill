#!/usr/bin/env bash
# tests/test-smoke-tester-files-spelling.sh - bug 635: in Git Bash on Windows git prints the slot's worktree as
# C:/Users/.../Temp/..., while the shell spells the same folder /c/Users/.../Temp/...; tester-files.sh prints the record's
# path as git does, and tests/smoke-tester-files.sh built the expected line from $tmp, the shell's spelling. The test makes
# the same shape here: a git on PATH that spells the temporary folder through a symbolic link in what it prints (the
# worktree list and rev-parse), and runs smoke-tester-files.sh, which must pass. SMOKE_TESTER_FILES_FILE points it at another copy.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
file=${SMOKE_TESTER_FILES_FILE:-$here/tests/smoke-tester-files.sh}
d=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-tester-files-spelling.XXXXXX") || exit 1
trap 'rm -rf "$d"' EXIT
d=$(cd -- "$d" && pwd -P)
mkdir "$d/real" "$d/bin"
ln -s "$d/real" "$d/link" 2>/dev/null && [ -L "$d/link" ] || { echo "skip: no symbolic links here"; exit 0; }
real_git=$(command -v git)
# the other spelling: git's output of worktree and rev-parse says $d/link where the shell says $d/real
cat > "$d/bin/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
  *" worktree "* | *" rev-parse "*)
    out=\$("$real_git" "\$@"); rc=\$?
    [ -z "\$out" ] || printf '%s\n' "\$out" | sed "s|$d/real|$d/link|g"
    exit \$rc ;;
esac
exec "$real_git" "\$@"
EOF
chmod +x "$d/bin/git"

out=$(TMPDIR="$d/real" PATH="$d/bin:$PATH" bash "$file" 2>&1)
case $out in
  *"smoke-tester-files: ok"*) ;;
  *)
    echo "FAIL: smoke-tester-files.sh fails when git spells the slot folder otherwise than the shell: $(printf '%s\n' "$out" | grep -a 'FAIL' | head -1 | cut -c1-400)"
    exit 1 ;;
esac
echo "OK: smoke-tester-files.sh compares the record path in git's spelling"
