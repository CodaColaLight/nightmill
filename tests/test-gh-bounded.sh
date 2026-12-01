#!/usr/bin/env bash
# Iteration 90 (#324), part 2, decision 4: every gh call of a script goes through gh_call (scripts/lib/gh.sh).
# One awk program reads a file character by character, builds for each line its code text (quoted, commented and
# here-document characters left out) and reports a line whose code text calls gh api|auth|issue|pr|project|
# release|repo directly. The program is tested on canned lines first, then run on every script.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nm-gh-bounded.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }

cat > "$tmp/rule.awk" <<'AWK'
function push(t, n) { sp++; ty[sp] = t; cnt[sp] = n }
BEGIN { sp = 1; ty[1] = "C"; cnt[1] = 0; hq = 0; active = 0; hcur = 0 }
{
  line = $0
  if (active) {
    cmp = line
    sub(/\r$/, "", cmp)
    if (hdash[hcur]) sub(/^\t+/, "", cmp)
    if (cmp == hw[hcur]) {
      hcur++
      if (hcur > hq) { active = 0; hq = 0; hcur = 0 }
    }
    next
  }
  n = length(line)
  code = ""
  i = 1
  while (i <= n) {
    c = substr(line, i, 1)
    nx = substr(line, i + 1, 1)
    pc = (i > 1) ? substr(line, i - 1, 1) : ""
    t = ty[sp]
    if (t == "S") { if (c == "'") sp--; i++; continue }
    if (t == "D") {
      if (c == "\\") { i += 2; continue }
      if (c == "'") sp--
      i++; continue
    }
    if (t == "B") {
      if (c == "{") cnt[sp]++
      else if (c == "}") { cnt[sp]--; if (cnt[sp] == 0) sp-- }
      i++; continue
    }
    if (t == "Q") {
      if (c == "\\") { i += 2; continue }
      if (c == "\"") { sp--; i++; continue }
      if (c == "$" && nx == "(") { code = code "$("; push("F", 1); i += 2; continue }
      if (c == "$" && nx == "{") { push("B", 1); i += 2; continue }
      if (c == "`") { code = code c; push("K", 0); i++; continue }
      i++; continue
    }
    # code: C, F (inside $( opened in double quotes) or K (inside a backquote opened in double quotes)
    if (c == "#" && (i == 1 || pc == " " || pc == "\t" || pc == ";" || pc == "(")) break
    if (c == "\\") { code = code substr(line, i, 2); i += 2; continue }
    if (c == "'") { push("S", 0); i++; continue }
    if (c == "$" && nx == "'") { push("D", 0); i += 2; continue }
    if (c == "\"") { push("Q", 0); i++; continue }
    if (c == "$" && nx == "{") { push("B", 1); i += 2; continue }
    if (c == "$" && nx == "(") { code = code "$("; if (t == "F") cnt[sp]++; i += 2; continue }
    if (c == "(" && t == "F") cnt[sp]++
    if (c == ")" && t == "F") { cnt[sp]--; if (cnt[sp] == 0) { sp--; i++; continue } }
    if (c == "`") {
      if (t == "K") { sp--; i++; continue }
      code = code c; i++; continue
    }
    if (c == "<" && nx == "<") {
      if (substr(line, i + 2, 1) == "<") { code = code "<<<"; i += 3; continue }
      j = i + 2
      dash = 0
      if (substr(line, j, 1) == "-") { dash = 1; j++ }
      while (substr(line, j, 1) == " " || substr(line, j, 1) == "\t") j++
      q = substr(line, j, 1)
      w = ""
      if (q == "'" || q == "\"") {
        j++
        while (j <= n && substr(line, j, 1) != q) { w = w substr(line, j, 1); j++ }
      } else {
        if (q == "\\") j++
        while (j <= n && substr(line, j, 1) ~ /[A-Za-z0-9_]/) { w = w substr(line, j, 1); j++ }
        if (w !~ /^[A-Za-z_]/) w = ""
      }
      if (w != "") { hq++; hw[hq] = w; hdash[hq] = dash }
      code = code substr(line, i, 2); i += 2
      if (dash) { code = code "-"; i++ }
      continue
    }
    code = code c
    i++
  }
  if (code ~ /(^|[^A-Za-z0-9_])gh[ \t]+(api|auth|issue|pr|project|release|repo)([^A-Za-z0-9_-]|$)/) print FNR "\t" line
  if (!active && hq > 0) { active = 1; hcur = 1 }
}
AWK

# 1. The rule on canned lines: exactly the six bad lines are reported.
cat > "$tmp/cases.sh" <<'CASES'
gh pr list # bad
echo "gh pr list" # ok
x=$(gh api user) # bad
echo 'gh pr list' # ok
# a comment that names gh auth status
echo hi # a trailing comment that names gh auth status
y="$(gh pr view 1)" # bad
v=${v:-gh api graphql} # ok
z="`gh issue view 2`" # bad
gh_call pr list # ok
command -v gh # ok
w="a $(echo "$(gh repo view)")" # bad
cat <<EOF # ok
gh pr create
EOF
b=$#; gh release view # bad
awk '
  /x/ { print "gh pr list" }
  gh pr list
' file # ok
echo $'a\'gh pr list' # ok
CASES
want=$(grep -n '# bad$' "$tmp/cases.sh" | cut -d: -f1 | tr '\n' ' ')
got=$(awk -f "$tmp/rule.awk" "$tmp/cases.sh" | cut -f1 | tr '\n' ' ')
[ "$(printf '%s' "$want" | wc -w | tr -d ' ')" = 6 ] || bad "the canned cases do not hold six bad lines"
[ "$got" = "$want" ] || bad "the rule reports lines [$got], expected [$want]"

# 2. The tree: no script calls gh outside gh_call.
n=0
for f in "$root"/scripts/*.sh "$root"/scripts/lib/*.sh; do
  [ -f "$f" ] || continue
  [ "$f" = "$root/scripts/lib/gh.sh" ] && continue
  rel=${f#"$root"/}
  while IFS=$'\t' read -r ln text; do
    [ -n "$ln" ] || continue
    bad "$rel:$ln: a gh call that does not go through gh_call: $text"
    n=$((n + 1))
  done < <(awk -f "$tmp/rule.awk" "$f")
done

[ "$fail" = 0 ] || exit 1
echo "OK: every gh call goes through gh_call"
