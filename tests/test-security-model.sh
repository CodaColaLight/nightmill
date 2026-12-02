#!/usr/bin/env bash
# tests/test-security-model.sh - the README's "Security model" (iteration 39, #159) names the rules, keys, scopes and
# files it is about, links the issues it cites in one form, and SECURITY.md links to it. Only the contracts are checked
# (a permission rule, a key, a flag, a token scope, a file name, a link); the sentences, the headings and their order are
# the manual check's (iteration 73).
# Iteration 96 (#178): checks 7 and 8, the section "Running as a separate login" and /init's login line.
#   tests/test-security-model.sh [<root>]   # root: the checkout to read (default: this one)
set -euo pipefail
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
bad=0
fail() { echo "FAIL: $*" >&2; bad=1; }
readme="$root/README.md"
secmd="$root/SECURITY.md"
[ -f "$readme" ] || { echo "FAIL: README.md missing" >&2; exit 1; }

# contains <flat text> <needle>
contains() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }
flat=$(tr '\n' ' ' < "$readme" | sed -E 's/ +/ /g')

repo=$(grep -oE '/plugin marketplace add [A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+' "$readme" | head -1 | sed 's|.* ||')
[ -n "$repo" ] || fail "README.md: no /plugin marketplace add line"

# 1. the allow rules of /init's Permissions bullet appear in backticks in the README
bullet=$(awk '/^- \*\*Permissions\*\*:/ { s = 1; print; next } s && /^- \*\*/ { exit } s { print }' "$root/skills/init/SKILL.md" | tr '\n' ' ' | sed -E 's/ +/ /g')
rules=$(printf '%s' "$bullet" | grep -oE '`Bash\([^`]*\)`' | grep -v '<' || true)
[ -n "$rules" ] || fail "skills/init/SKILL.md: no Bash(...) rule found in the Permissions bullet"
while IFS= read -r r; do
  [ -n "$r" ] || continue
  contains "$flat" "$r" || fail "README.md does not list $r"
done <<EOF2
$rules
EOF2
contains "$flat" '`Edit(**)`' || fail "README.md does not list \`Edit(**)\`"
contains "$flat" '`Bash(<' || fail "README.md does not list the check's rule \`Bash(<...>)\`"

# 2. the links to the permission subsections, the keys, flags and files the model is about
for a in '(#the-run-permissions)' '(#the-edit-permission)' '(#the-deny-rules-and-the-guard)' 'permissions.deny' 'scripts/guard.sh' \
  '--admin' '--auto' 'bypassPermissions' 'worktrees.warmup'; do
  contains "$flat" "$a" || fail "README.md does not contain $a"
done

# 3. the token scopes and the command that removes one
for w in '`repo`' '`read:org`' '`gist`' '`project`' '`workflow`' '--remove-scopes workflow'; do
  contains "$flat" "$w" || fail "README.md does not contain $w"
done

# 4. every issue link has the same number twice and the right URL
links=$(printf '%s' "$flat" | grep -oE '\[#[0-9]+\]\([^)]*\)' || true)
while IFS= read -r l; do
  [ -n "$l" ] || continue
  a=${l#\[#}; a=${a%%\]*}
  want="[#$a](https://github.com/$repo/issues/$a)"
  [ "$l" = "$want" ] || fail "README.md: link $l should be $want"
done <<EOF4
$links
EOF4
# 5. the issues the security model cites are linked
for n in 108 110 111 127 134 142 154 160 162 164 165 169 176 177 178 213 253 254; do
  contains "$flat" "[#$n](https://github.com/$repo/issues/$n)" || fail "README.md does not link #$n"
done

# 6. SECURITY.md links to the section
if [ -f "$secmd" ]; then
  grep -qF 'README.md#security-model' "$secmd" || fail "SECURITY.md does not contain README.md#security-model"
else
  fail "SECURITY.md missing"
fi

# 7. the README section "Running as a separate login" (iteration 96, #178)
h_sec=$(grep -nxF '## Security model' "$readme" | head -1 | cut -d: -f1 || true)
h_new=$(grep -nxF '## Running as a separate login' "$readme" | head -1 | cut -d: -f1 || true)
h_cfg=$(grep -nxF '## Configuration' "$readme" | head -1 | cut -d: -f1 || true)
if [ -z "$h_new" ]; then
  fail "README.md: no line '## Running as a separate login'"
else
  { [ -n "$h_sec" ] && [ "$h_new" -gt "$h_sec" ]; } || fail "README.md: '## Running as a separate login' is not after '## Security model'"
  { [ -n "$h_cfg" ] && [ "$h_new" -lt "$h_cfg" ]; } || fail "README.md: '## Running as a separate login' is not before '## Configuration'"
  sect=$(awk -v n="$h_new" 'NR == n { s = 1; print; next } s && /^## / { exit } s { print }' "$readme" | tr '\n' ' ' | sed -E 's/ +/ /g')
  for w in 'gh api user --j''q .login' 'gh auth login --with-token' 'gh auth switch' 'gh auth setup-git' '.permissions.admin' \
    'CODEOWNERS' 'Waiting for approval.' 'Contents' 'Issues' 'Pull requests' 'Actions' 'Commit statuses' 'Metadata' 'Projects'; do
    contains "$sect" "$w" || fail "README.md: the section 'Running as a separate login' does not contain $w"
  done
fi
n=$(printf '%s' "$flat" | grep -oF '(#running-as-a-separate-login)' | wc -l | tr -d ' ' || true)
[ "$n" -ge 2 ] || fail "README.md contains (#running-as-a-separate-login) $n times, want at least 2"

# 8. /init reads the login the CLI runs as, reports it, and runs nothing that changes it
init="$root/skills/init/SKILL.md"
if [ -f "$init" ]; then
  initflat=$(tr '\n' ' ' < "$init" | sed -E 's/ +/ /g')
  for w in 'gh api user --j''q .login' '--j''q .permissions.admin' 'Agent login: ' '#running-as-a-separate-login'; do
    contains "$initflat" "$w" || fail "skills/init/SKILL.md does not contain $w"
  done
  for w in '/collaborators' '/rulesets' 'gh auth login' 'gh auth refresh' 'gh auth switch' 'gh auth setup-git'; do
    contains "$initflat" "$w" && fail "skills/init/SKILL.md contains $w"
  done
  rep=$(awk '/^## 6\. Report/ { s = 1; next } s && /^## / { exit } s { print }' "$init")
  m=$(printf '%s\n' "$rep" | grep -nF 'git.mergeFlags is "' | head -1 | cut -d: -f1 || true)
  a=$(printf '%s\n' "$rep" | grep -nF 'Agent login: ' | head -1 | cut -d: -f1 || true)
  if [ -z "$m" ] || [ -z "$a" ] || [ "$m" -ge "$a" ]; then
    fail "skills/init/SKILL.md: in '## 6. Report', 'git.mergeFlags is \"' must come before 'Agent login: '"
  fi
else
  fail "skills/init/SKILL.md missing"
fi

[ "$bad" = 0 ] && echo "ok: the security model is documented"
exit "$bad"
