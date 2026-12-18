#!/usr/bin/env bash
# tests/test-fixed-lines.sh - the fixed lines come from one place (iteration 120, #547, part 2;
# docs/specs/iteration-120-fixed-lines-one-place.md, decisions 6 and 8). Called from tests/lint.sh, section
# "fixed lines come from one place".
#   tests/test-fixed-lines.sh [<root>]   # root: the checkout to read (default: this one)
# The eight rules on the root (spans are the texts between two backticks on one line of a Markdown file, fence lines the
# lines between two lines that begin with three backticks; the skeleton of a text has each outermost <...> (in a skill)
# or {...} (in scripts/lib/lines.txt) replaced by <> and runs of spaces made one; the fixed length of a key is the length
# of its skeleton without the <>):
#   1. scripts/line.sh --check exits 0.
#   2. Every key of the file is named as "line.sh <key>" in a Markdown file of skills/workflow, next, fix, spec, shared.
#   3. Every "line.sh <key>" named in a skills/*/*.md is a key of the file.
#   4. In a span or fence line that begins "line.sh <key>", every <name>= is a placeholder of the key, every plain or line
#      placeholder outside a choice and every choice of the key is named, and a line placeholder is given a <...>.
#   5. No span or fence line of the five folders has a skeleton that holds the skeleton of a key of fixed length 20 or more.
#   6. No span or fence line of the five folders begins "Stopped: " or "Stopped by a " and goes on past those words, unless
#      its skeleton is the start of a key's skeleton or it is the fallback span "Stopped: line.sh could not run: <...>".
#   7. Every "from" file of tests/fixtures/lines/today.txt names "line.sh <key>" of its case.
#   8. Every skills/*/SKILL.md that names "line.sh ", "skills/workflow/" or "skills/shared/" carries the Fixed lines sentence.
# Then it copies skills/, scripts/ and the fixture to a temporary folder and breaks each rule there once (each break must
# make the script exit 1 with the rule's line), and checks that three kinds of span pass. Exit 1 on any failure, else 0
# with the line "OK: ...". Needs bash, awk, grep, sed, find. NIGHTMILL_FIXED_LINES_CASES=0 skips the break cases.
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
self="$here/tests/test-fixed-lines.sh"
root=${1:-$here}
root=$(cd "$root" && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-fixed-lines.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)
TAB=$'\t'

SENTENCE='**Fixed lines.** `line.sh <key> <name>=<value>...` stands for `bash "${CLAUDE_PLUGIN_ROOT}/scripts/line.sh" <key> '"'"'<name>=<value>'"'"'...` (each argument in single quotes, a `'"'"'` in a value written `'"'"'\'"'"''"'"'`): print, post or pass on the lines it prints unchanged, byte for byte. When it exits other than 0, stop with the line it printed, or, when it printed none, with `Stopped: line.sh could not run: <the first line of its answer, or "exit <c>">`, as for the skill'"'"'s other `Stopped:` lines.'

flatten() { tr '\n' ' ' | sed -E 's/ +/ /g'; }

# --- awk programs, written to files once
cat > "$tmp/skel.awk" <<'EOF'
# skel(s, open, close): each outermost open...close becomes "<>", runs of spaces become one
function skel(s, o, c,    out, d, i, ch, start) {
  out = ""; d = 0
  for (i = 1; i <= length(s); i++) {
    ch = substr(s, i, 1)
    if (ch == o) { if (d == 0) start = i; d++; continue }
    if (ch == c && d > 0) { d--; if (d == 0) out = out "<>"; continue }
    if (d == 0) out = out ch
  }
  if (d > 0) out = out substr(s, start)
  gsub(/ +/, " ", out)
  return out
}
EOF
cat > "$tmp/keyinfo.awk" <<'EOF'
# input: <key> TAB <text> per record (line.sh --list). output:
#   K TAB key TAB skeleton TAB fixedlength      P TAB key TAB name TAB type TAB firstword      T TAB key TAB text with <x>
BEGIN { FS = "\t" }
function handle(key, inner,    p, name, rest, type, fw) {
  p = index(inner, ":")
  fw = ""
  if (p == 0) { name = inner; type = "plain" }
  else {
    name = substr(inner, 1, p - 1); rest = substr(inner, p + 1)
    if (rest == "line") type = "line"
    else { type = "choice"; fw = substr(rest, 1, index(rest, "=") - 1) }
  }
  if (!((key, name) in seen)) { seen[key, name] = 1; print "P\t" key "\t" name "\t" type "\t" fw }
}
{
  key = $1; text = substr($0, length($1) + 2)
  out = ""; plain = ""; d = 0; n = 0; inner = ""
  for (i = 1; i <= length(text); i++) {
    c = substr(text, i, 1)
    if (c == "{") { if (d > 0) inner = inner c; else inner = ""; d++; continue }
    if (c == "}" && d > 0) {
      d--
      if (d > 0) inner = inner c
      else { handle(key, inner); out = out "<>"; plain = plain "<x>"; n++ }
      continue
    }
    if (d == 0) { out = out c; plain = plain c } else inner = inner c
  }
  gsub(/ +/, " ", out)
  print "K\t" key "\t" out "\t" (length(out) - 2 * n)
  print "T\t" key "\t" plain
}
EOF
cat > "$tmp/spans.awk" <<'EOF'
# the spans and fence lines of the Markdown files given: <file> TAB <line> TAB <text>
function rel(f) { return substr(f, length(root) + 2) }
FNR == 1 { fence = 0 }
{ sub(/\r$/, "") }
/^[ \t]*```/ { fence = !fence; next }
fence { t = $0; sub(/^[ \t]+/, "", t); if (t != "") print rel(FILENAME) "\t" FNR "\t" t; next }
{
  n = split($0, parts, "`")
  for (i = 2; i < n; i += 2) print rel(FILENAME) "\t" FNR "\t" parts[i]
}
EOF
cat > "$tmp/refs.awk" <<'EOF'
# rule 4: the spans that begin "line.sh <key>" (input 1: the P lines of keyinfo, input 2: the spans)
BEGIN { FS = "\t" }
FNR == NR {
  if ($1 == "P") { known[$2, $3] = $4; names[$2] = names[$2] " " $3; nm[$2]++; order[$2, nm[$2]] = $3 }
  if ($1 == "K") iskey[$2] = 1
  next
}
{
  file = $1; ln = $2; text = $3
  if (text !~ /^line\.sh [a-z]/) next
  sk = skel(text, "<", ">")
  nt = split(sk, tok, " ")
  key = tok[2]
  if (!(key in iskey)) next
  delete got
  for (i = 3; i <= nt; i++) {
    if (tok[i] ~ /^[a-z][a-z0-9]*(-[a-z0-9]+)*=/) {
      name = substr(tok[i], 1, index(tok[i], "=") - 1)
      val = substr(tok[i], index(tok[i], "=") + 1)
      if (!((key, name) in known)) { print "FAIL: " file ":" ln ": line.sh " key ": " name " is not a placeholder of it"; continue }
      got[name] = 1
      if (known[key, name] == "line" && val !~ /^<>/) print "FAIL: " file ":" ln ": line.sh " key ": " name " is a line: name the printed line as <...>"
    }
  }
  for (j = 1; j <= nm[key]; j++) {
    name = order[key, j]
    if (!(name in got)) print "FAIL: " file ":" ln ": line.sh " key ": lacks " name
  }
}
EOF
cat > "$tmp/copies.awk" <<'EOF'
# rules 5 and 6 (input 1: the K lines of keyinfo, input 2: the spans of the five folders)
BEGIN { FS = "\t"; fallback = skel("Stopped: line.sh could not run: <the first line of its answer, or \"exit <c>\">", "<", ">") }
FNR == NR { if ($1 == "K") { nk++; kk[nk] = $2; ks[nk] = $3; kl[nk] = $4 }; next }
{
  file = $1; ln = $2; text = $3
  if (text ~ /^line\.sh /) next
  sk = skel(text, "<", ">")
  for (i = 1; i <= nk; i++) if (kl[i] >= 20 && index(sk, ks[i]) > 0) { print "FAIL: " file ":" ln ": writes the line of " kk[i] "; name the key"; break }
  rest = ""
  if (text ~ /^Stopped: /) rest = substr(text, 10)
  else if (text ~ /^Stopped by a /) rest = substr(text, 14)
  else next
  if (rest == "") next
  if (sk == fallback) next
  ok = 0
  for (i = 1; i <= nk; i++) if (index(ks[i], sk) == 1) { ok = 1; break }
  if (!ok) print "FAIL: " file ":" ln ": a fixed line written in a skill: " substr(text, 1, 80)
}
EOF
cat "$tmp/skel.awk" > "$tmp/refs_full.awk"; cat "$tmp/refs.awk" >> "$tmp/refs_full.awk"
cat "$tmp/skel.awk" > "$tmp/copies_full.awk"; cat "$tmp/copies.awk" >> "$tmp/copies_full.awk"

five_files() { # five_files <root>: the Markdown files of the five folders
  local r=$1 d
  for d in workflow next fix spec shared; do
    [ -d "$r/skills/$d" ] && find "$r/skills/$d" -name '*.md' -type f
  done | LC_ALL=C sort
}
all_skill_md() { [ -d "$1/skills" ] && find "$1/skills" -mindepth 2 -maxdepth 2 -name '*.md' -type f | LC_ALL=C sort; }

# scan <root>: the FAIL lines of the eight rules on stdout
scan() {
  local r=$1 w=$tmp/scan.$$ f rel out rc l key
  mkdir -p "$w"
  # rule 1
  out=$(bash "$r/scripts/line.sh" --check 2>&1); rc=$?
  if [ "$rc" -ne 0 ]; then
    while IFS= read -r l; do echo "FAIL: scripts/lib/lines.txt: $l"; done <<< "$out"
    return 0
  fi
  bash "$r/scripts/line.sh" --list 2> /dev/null | awk -f "$tmp/keyinfo.awk" > "$w/keyinfo"
  five_files "$r" | xargs awk -v root="$r" -f "$tmp/spans.awk" > "$w/spans5" 2> /dev/null
  # rule 2
  while IFS="$TAB" read -r _ key _; do
    [ -n "$key" ] || continue
    five_files "$r" | xargs grep -qE "line\\.sh $(printf '%s' "$key" | sed 's/\./\\./g')([^a-z0-9-]|\$)" 2> /dev/null \
      || echo "FAIL: scripts/lib/lines.txt: the key $key is used by no skill"
  done < <(grep '^K' "$w/keyinfo")
  # rule 3
  all_skill_md "$r" | while IFS= read -r f; do
    rel=${f#"$r"/}
    grep -noE 'line\.sh [a-z]+\.[a-z0-9]+(-[a-z0-9]+)*' "$f" 2> /dev/null | while IFS= read -r l; do
      key=${l#*line.sh }
      grep -q "^K${TAB}$key${TAB}" "$w/keyinfo" || echo "FAIL: $rel:${l%%:*}: line.sh $key: no such key"
    done
  done
  # rule 4
  awk -f "$w/../refs_full.awk" "$w/keyinfo" "$w/spans5" 2> /dev/null
  # rules 5 and 6
  awk -f "$w/../copies_full.awk" "$w/keyinfo" "$w/spans5" 2> /dev/null
  # rule 7
  if [ -f "$r/tests/fixtures/lines/today.txt" ]; then
    awk '/^key /{k=$2} /^from /{print k "\t" $2}' "$r/tests/fixtures/lines/today.txt" | LC_ALL=C sort -u |
      while IFS="$TAB" read -r key f; do
        [ -f "$r/$f" ] || { echo "FAIL: $f: carried $key and does not name it"; continue; }
        grep -qE "line\\.sh $(printf '%s' "$key" | sed 's/\./\\./g')([^a-z0-9-]|\$)" "$r/$f" \
          || echo "FAIL: $f: carried $key and does not name it"
      done
  else
    echo "FAIL: tests/fixtures/lines/today.txt does not exist"
  fi
  # rule 8
  local want have
  want=$(printf '%s' "$SENTENCE" | flatten)
  all_skill_md "$r" | grep '/SKILL\.md$' | while IFS= read -r f; do
    rel=${f#"$r"/}
    grep -qE 'line\.sh |skills/workflow/|skills/shared/' "$f" || continue
    have=$(flatten < "$f")
    case "$have" in *"$want"*) ;; *) echo "FAIL: $rel: lacks the Fixed lines sentence" ;; esac
  done
  rm -rf "$w"
}

if [ -z "${NIGHTMILL_FIXED_LINES_ROOT_ONLY:-}" ] && [ -n "${NIGHTMILL_FIXED_LINES_CASES:-}" ] && [ "$NIGHTMILL_FIXED_LINES_CASES" = 0 ]; then
  cases=0
else
  cases=1
fi

fail=0
out=$(scan "$root")
if [ -n "$out" ]; then printf '%s\n' "$out"; fail=1; fi
if [ "$cases" = 0 ]; then
  [ "$fail" = 0 ] && { echo "OK: the fixed lines come from one place"; exit 0; }
  exit 1
fi

# ---------------------------------------------------------------- the break cases
n=0
mkcopy() { # mkcopy: a copy of skills/, scripts/ and the fixture of the root; prints its path
  n=$((n + 1))
  local c=$tmp/copy$n
  mkdir -p "$c/tests/fixtures"
  cp -R "$root/skills" "$c/skills"
  cp -R "$root/scripts" "$c/scripts"
  [ -d "$root/tests/fixtures/lines" ] && cp -R "$root/tests/fixtures/lines" "$c/tests/fixtures/lines"
  printf '%s' "$c"
}
broken() { # broken <label> <copy> <expected text>: the script run on the copy exits 1 and prints the text
  local label=$1 c=$2 want=$3 o rc
  o=$(NIGHTMILL_FIXED_LINES_CASES=0 bash "$self" "$c" 2>&1); rc=$?
  if [ "$rc" -ne 1 ]; then echo "FAIL: break case '$label': exit $rc, not 1"; fail=1; fi
  case "$o" in *"$want"*) ;; *) echo "FAIL: break case '$label': no line with: $want"; fail=1 ;; esac
}
info() { bash "$1/scripts/line.sh" --list 2> /dev/null | awk -f "$tmp/keyinfo.awk"; }
append() { printf '\nA line of prose with %s in it.\n' "$2" >> "$1"; wc -l < "$1" | tr -d ' '; }
# valid_ref <info file> <key>: a reference for the key that rule 4 accepts
valid_ref() {
  awk -F'\t' -v k="$2" 'BEGIN { r = "line.sh " k } $1 == "P" && $2 == k {
      if ($4 == "plain") r = r " " $3 "=<" $3 ">"; else if ($4 == "line") r = r " " $3 "=<the printed line>"; else r = r " " $3 "=" $5 }
    END { print r }' "$1"
}

# a key no skill uses
c=$(mkcopy); printf 'workflow.never-used-key\tNothing is said here.\n' >> "$c/scripts/lib/lines.txt"
broken "a key no skill uses" "$c" "FAIL: scripts/lib/lines.txt: the key workflow.never-used-key is used by no skill"

# a key that is not in the file
c=$(mkcopy); append "$c/skills/next/SKILL.md" '`line.sh next.nope`' > /dev/null
broken "an unknown key" "$c" "line.sh next.nope: no such key"

# a reference that drops a value, one that writes a line placeholder as text, and the valid one they come from
c=$(mkcopy); info "$c" > "$tmp/info$n"
k=$(awk -F'\t' '$1 == "P" && $2 ~ /^next\./ && $4 == "plain" { print $2; exit }' "$tmp/info$n")
if [ -z "$k" ]; then
  echo "FAIL: scripts/lib/lines.txt has no key of next with a plain placeholder, the break case 'a dropped value' has nothing to break"; fail=1
else
  ref=$(valid_ref "$tmp/info$n" "$k")
  ln=$(append "$c/skills/next/SKILL.md" "\`$ref\`")
  o=$(NIGHTMILL_FIXED_LINES_CASES=0 bash "$self" "$c" 2>&1)
  case "$o" in *"skills/next/SKILL.md:$ln: "*) echo "FAIL: a valid reference is refused: $ref"; printf '%s\n' "$o" | grep "SKILL.md:$ln: "; fail=1 ;; esac
  name=$(awk -F'\t' -v k="$k" '$1 == "P" && $2 == k && $4 == "plain" { print $3; exit }' "$tmp/info$n")
  c=$(mkcopy)
  short=$(printf '%s' "$ref" | sed -E "s/ $name=<$name>//")
  append "$c/skills/next/SKILL.md" "\`$short\`" > /dev/null
  broken "a dropped value" "$c" "line.sh $k: lacks $name"
fi
k=$(awk -F'\t' '$1 == "P" && $4 == "line" { print $2; exit }' "$tmp/info$n")
if [ -z "$k" ]; then
  echo "FAIL: scripts/lib/lines.txt has no key with a line placeholder, the break case 'a line written as text' has nothing to break"; fail=1
else
  name=$(awk -F'\t' -v k="$k" '$1 == "P" && $2 == k && $4 == "line" { print $3; exit }' "$tmp/info$n")
  ref=$(valid_ref "$tmp/info$n" "$k" | sed -E "s/ $name=<the printed line>/ $name=written words/")
  c=$(mkcopy)
  append "$c/skills/spec/SKILL.md" "\`$ref\`" > /dev/null
  broken "a line placeholder given written text" "$c" "line.sh $k: $name is a line: name the printed line as <...>"
fi

# the text of a key of fixed length 20 or more in a span of skills/fix/SKILL.md
k=""
while IFS= read -r key; do
  t=$(awk -F'\t' -v k="$key" '$1 == "T" && $2 == k { print $3 }' "$tmp/info$n")
  case "$t" in
    Stopped*) continue ;;
    *'`'*) continue ;;
  esac
  k=$key
  break
done < <(awk -F'\t' '$1 == "K" && $4 >= 20 { print $2 }' "$tmp/info$n")
if [ -z "$k" ]; then
  echo "FAIL: scripts/lib/lines.txt has no key of fixed length 20 or more without a stop, the break case 'a copy' has nothing to break"; fail=1
else
  t=$(awk -F'\t' -v k="$k" '$1 == "T" && $2 == k { print $3 }' "$tmp/info$n")
  c=$(mkcopy)
  append "$c/skills/fix/SKILL.md" "\`$t\`" > /dev/null
  broken "the text of a long key in a span" "$c" "writes the line of $k; name the key"
fi

# a stop written in a skill
c=$(mkcopy); append "$c/skills/spec/SKILL.md" '`Stopped: something new happened.`' > /dev/null
broken "a stop written in a skill" "$c" "a fixed line written in a skill: Stopped: something new happened."

# a reference removed from a from file
k=$(awk '/^key /{print $2; exit}' "$root/tests/fixtures/lines/today.txt")
f=$(awk '/^from /{print $2; exit}' "$root/tests/fixtures/lines/today.txt")
if [ -n "$k" ] && [ -n "$f" ] && [ -f "$root/$f" ]; then
  c=$(mkcopy)
  esc=$(printf '%s' "$k" | sed 's/\./\\./g')
  sed -E "s/line\\.sh $esc([^a-z0-9-]|\$)/its line\\1/g" "$c/$f" > "$c/$f.new" && mv "$c/$f.new" "$c/$f"
  broken "a reference removed from a file that carried the line" "$c" "FAIL: $f: carried $k and does not name it"
else
  echo "FAIL: tests/fixtures/lines/today.txt has no case with a from file"; fail=1
fi

# the sentence removed from skills/bug/SKILL.md
c=$(mkcopy)
flat=$(flatten < "$c/skills/bug/SKILL.md")
want=$(printf '%s' "$SENTENCE" | flatten)
printf '%s\n' "${flat/"$want"/}" > "$c/skills/bug/SKILL.md"
broken "the Fixed lines sentence removed" "$c" "FAIL: skills/bug/SKILL.md: lacks the Fixed lines sentence"

# three spans that pass
c=$(mkcopy)
ln=$(append "$c/skills/spec/SKILL.md" '`Stopped by a limit: `, `Stopped: ` and `Stopped: line.sh could not run: <the first line of its answer, or "exit <c>">`')
o=$(NIGHTMILL_FIXED_LINES_CASES=0 bash "$self" "$c" 2>&1)
case "$o" in *"skills/spec/SKILL.md:$ln: "*) echo "FAIL: a span that is the start of a line, the fallback span or a bare Stopped: is refused"; printf '%s\n' "$o" | grep "SKILL.md:$ln: "; fail=1 ;; esac

if [ "$fail" = 0 ]; then echo "OK: the fixed lines come from one place"; else exit 1; fi
