#!/usr/bin/env bash
# tests/test-lines-today.sh - every fixed line prints as the skill gave it (iteration 120, #547, part 1;
# docs/specs/iteration-120-fixed-lines-one-place.md, decisions 1 to 7 and "Tests"). tests/fixtures/lines/today.txt holds one
# case per key of scripts/lib/lines.txt and one more per further choice word, written from the skills of
# skills/workflow, next, fix, spec and shared at the from commit, before lines.txt existed. For each case the test runs
# scripts/line.sh <key> <args> and compares standard output with the case's want and one line feed, byte for byte; it
# checks want against the case's text and parts (fixed pieces cut at the outermost <...> groups), and the text and parts
# against the case's from files at the from commit F (git merge-base HEAD origin/<git.baseBranch>). While the skills at F
# carry the lines, every span of the five folders at F that begins "Stopped: " or "Stopped by a " is accounted for by a
# case, or by a script that prints it. In a temporary repository with its own bare origin it runs itself on a base
# branch that carries the text, one that changed a word, one with a stop added, one whose skills name line.sh, and a
# clone with no origin; with a case's want changed by one byte each of them fails.
#   tests/test-lines-today.sh [--root <repository>]     --root is for the test's own temporary repositories
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}; [[ =~ ]] only with the pattern in a variable.
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
self="$here/tests/test-lines-today.sh"
root=$here
nested=0
if [ "${1:-}" = --root ]; then
  [ $# -eq 2 ] || { echo "usage: tests/test-lines-today.sh [--root <repository>]" >&2; exit 2; }
  root=$2
  nested=1
elif [ $# -gt 0 ]; then
  echo "usage: tests/test-lines-today.sh [--root <repository>]" >&2
  exit 2
fi
LINE="$root/scripts/line.sh"
TXT="$root/scripts/lib/lines.txt"
FX="$root/tests/fixtures/lines/today.txt"
FOLDERS="skills/workflow skills/next skills/fix skills/spec skills/shared"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-lines-today.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)
TAB=$'\t'

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }

[ -f "$FX" ] || { echo "FAIL: tests/fixtures/lines/today.txt does not exist"; exit 1; }

# --- the cases: one file per case in $tmp/cases, split at the empty lines (lines starting with # are comments)
mkdir -p "$tmp/cases"
awk -v dir="$tmp/cases" '
  { sub(/\r$/, "") }
  /^#/ { next }
  /^[ \t]*$/ { if (open) { close(f); open = 0 }; next }
  { if (!open) { n++; f = sprintf("%s/%04d", dir, n); open = 1 }; print > f }
  END { if (open) close(f) }' "$FX"
ncases=$(ls "$tmp/cases" | wc -l | tr -d ' ')
[ "$ncases" -gt 0 ] || { fail_ "tests/fixtures/lines/today.txt holds no case"; exit 1; }

# load_case <file>: c_key, c_text, c_want, c_froms, c_parts, c_args, c_bad
load_case() {
  c_key=""; c_text=""; c_want=""; c_froms=(); c_parts=(); c_args=(); c_bad=""
  local l nk=0 nt=0 nw=0
  while IFS= read -r l || [ -n "$l" ]; do
    l=${l%$'\r'}
    case $l in
      "key "*) c_key=${l#key }; nk=$((nk + 1)) ;;
      "from "*) c_froms+=("${l#from }") ;;
      "text "*) c_text=${l#text }; nt=$((nt + 1)) ;;
      "part "*) c_parts+=("${l#part }") ;;
      "arg "*) c_args+=("${l#arg }") ;;
      "want "*) c_want=${l#want }; nw=$((nw + 1)) ;;
      *) c_bad="the line \"$l\" is none of key, from, text, part, arg, want" ;;
    esac
  done < "$1"
  [ "$nk" = 1 ] || c_bad="${c_bad:-the case has $nk key lines, not 1}"
  [ "$nt" = 1 ] || c_bad="${c_bad:-the case has $nt text lines, not 1}"
  [ "$nw" = 1 ] || c_bad="${c_bad:-the case has $nw want lines, not 1}"
  [ ${#c_froms[@]} -ge 1 ] || c_bad="${c_bad:-the case has no from line}"
  return 0
}

key_re='^(workflow|next|fix|spec|shared)\.[a-z0-9]+(-[a-z0-9]+)*$'
name_re='^[a-z][a-z0-9]*(-[a-z0-9]+)*$'

# pieces.awk: the fixed pieces of a text, cut at its outermost <...> groups, checked against a want (ENVIRON T and W;
# MODE full: want begins with the first piece, ends with the last and holds the others in order; MODE inorder: the
# non-empty pieces in order). Prints a reason and exits 1 on a miss.
cat > "$tmp/pieces.awk" <<'EOF'
BEGIN {
  t = ENVIRON["T"]; w = ENVIRON["W"]; mode = ENVIRON["MODE"]
  np = 0; d = 0; cur = ""
  for (i = 1; i <= length(t); i++) {
    c = substr(t, i, 1)
    if (c == "<") { if (d == 0) { p[++np] = cur; cur = "" }; d++ }
    else if (c == ">" && d > 0) { d-- }
    else if (d == 0) cur = cur c
  }
  p[++np] = cur
  pos = 1
  if (mode == "full") {
    if (substr(w, 1, length(p[1])) != p[1]) { print "want does not begin with \"" p[1] "\""; exit 1 }
    pos = length(p[1]) + 1
    last = p[np]
    if (np > 1) {
      lp = length(w) - length(last) + 1
      if (lp < pos || substr(w, lp) != last) { print "want does not end with \"" last "\""; exit 1 }
    }
    for (k = 2; k < np; k++) {
      if (p[k] == "") continue
      rest = substr(w, pos)
      ix = index(rest, p[k])
      if (ix == 0) { print "want lacks \"" p[k] "\" after position " pos; exit 1 }
      pos = pos + ix - 1 + length(p[k])
    }
    if (np > 1 && pos > length(w) - length(last) + 1) { print "want is too short for its pieces"; exit 1 }
    if (np == 1 && w != p[1]) { print "want differs from the text, which has no placeholder"; exit 1 }
  } else {
    for (k = 1; k <= np; k++) {
      if (p[k] == "") continue
      rest = substr(w, pos)
      ix = index(rest, p[k])
      if (ix == 0) { print "want lacks \"" p[k] "\" after position " pos; exit 1 }
      pos = pos + ix - 1 + length(p[k])
    }
  }
  exit 0
}
EOF
pieces_check() { # <mode> <text> <want>
  MODE=$1 T=$2 W=$3 awk -f "$tmp/pieces.awk"
}

# --- fixture sanity and the per-case files
: > "$tmp/ckeys.raw"; : > "$tmp/carg"
for cf in "$tmp/cases"/*; do
  load_case "$cf"
  id=$(basename "$cf")
  if [ -n "$c_bad" ]; then fail_ "today.txt case $id: $c_bad"; continue; fi
  if ! [[ $c_key =~ $key_re ]] || [ ${#c_key} -gt 48 ]; then fail_ "today.txt case $id: the key $c_key is not of the form"; fi
  printf '%s\n' "$c_key" >> "$tmp/ckeys.raw"
  for a in ${c_args[@]+"${c_args[@]}"}; do
    case $a in
      *=*) nm=${a%%=*}
        if ! [[ $nm =~ $name_re ]] || [ ${#nm} -gt 24 ]; then fail_ "$c_key: the arg name $nm is not of the form"; fi
        printf '%s\t%s\n' "$c_key" "$a" >> "$tmp/carg" ;;
      *) fail_ "$c_key: the arg \"$a\" is not name=value" ;;
    esac
  done
  # every case of a tail word has its part (decision 7)
  for a in ${c_args[@]+"${c_args[@]}"}; do
    case $a in tail=*) [ ${#c_parts[@]} -ge 1 ] || fail_ "$c_key: the case of the tail ${a#tail=} has no part" ;; esac
  done
  # want against text and parts: the fixed pieces (decision 7)
  if ! r=$(pieces_check full "$c_text" "$c_want"); then fail_ "$c_key: the want does not fit the text: $r"; fi
  for pt in ${c_parts[@]+"${c_parts[@]}"}; do
    if ! r=$(pieces_check inorder "$pt" "$c_want"); then fail_ "$c_key: the want does not hold the part \"$pt\": $r"; fi
  done
done
LC_ALL=C sort -u "$tmp/ckeys.raw" > "$tmp/ckeys"

# --- the command and the file (criteria 1 and 2 of the story rest on them; this test needs them)
have_line=1
if [ ! -f "$LINE" ]; then
  fail_ "scripts/line.sh does not exist"
  have_line=0
fi
if [ ! -f "$TXT" ]; then
  fail_ "scripts/lib/lines.txt does not exist"
  have_line=0
fi

if [ "$have_line" = 1 ]; then
  # criterion 1: the file is well formed, every key has a case and every case's key is in the file
  if ! chk_out=$(bash "$LINE" --check 2>&1); then
    while IFS= read -r l; do fail_ "scripts/lib/lines.txt: $l"; done <<< "$chk_out"
  elif [ -n "$chk_out" ]; then
    fail_ "line.sh --check printed text and exited 0: $chk_out"
  fi
  if bash "$LINE" --list > "$tmp/list.txt" 2> "$tmp/list.err"; then
    awk -F'\t' '{ print $1 }' "$tmp/list.txt" | LC_ALL=C sort -u > "$tmp/lkeys"
    while IFS= read -r k; do fail_ "$k: the key has no case in today.txt"; done < <(LC_ALL=C comm -23 "$tmp/lkeys" "$tmp/ckeys")
    while IFS= read -r k; do fail_ "$k: the case's key is not in scripts/lib/lines.txt"; done < <(LC_ALL=C comm -13 "$tmp/lkeys" "$tmp/ckeys")
    # every choice word has a case: the choice name and its words, read from the records' texts
    awk -F'\t' '
      function handle(key, inner,   p, name, rest, k, c, d, alt, eq) {
        p = index(inner, ":")
        if (p == 0) return
        name = substr(inner, 1, p - 1); rest = substr(inner, p + 1)
        if (rest == "line") return
        d = 0; alt = ""
        for (k = 1; k <= length(rest) + 1; k++) {
          c = (k <= length(rest)) ? substr(rest, k, 1) : "|"
          if (c == "{") d++
          if (c == "}") d--
          if (c == "|" && d == 0) {
            eq = index(alt, "=")
            if (eq > 0) print key "\t" name "\t" substr(alt, 1, eq - 1)
            alt = ""
          } else alt = alt c
        }
      }
      { key = $1; s = substr($0, length($1) + 2); n = length(s)
        for (i = 1; i <= n; i++) {
          if (substr(s, i, 1) == "{") {
            d = 1; j = i + 1
            while (j <= n && d > 0) { c2 = substr(s, j, 1); if (c2 == "{") d++; else if (c2 == "}") d--; j++ }
            handle(key, substr(s, i + 1, j - i - 2))
            i = j - 1
          }
        }
      }' "$tmp/list.txt" > "$tmp/choices.tsv"
    while IFS="$TAB" read -r k nm w; do
      [ -n "$k" ] || continue
      grep -Fxq -- "$k$TAB$nm=$w" "$tmp/carg" || fail_ "$k: no case for the word $w of the choice $nm"
    done < "$tmp/choices.tsv"
  else
    fail_ "line.sh --list failed: $(head -n 1 "$tmp/list.err")"
  fi
fi

# --- criterion 4: the output of each case against its want
if [ "$have_line" = 1 ]; then
  for cf in "$tmp/cases"/*; do
    load_case "$cf"
    [ -z "$c_bad" ] || continue
    printf '%s\n' "$c_want" > "$tmp/want.txt"
    bash "$LINE" "$c_key" ${c_args[@]+"${c_args[@]}"} > "$tmp/out.txt" 2> "$tmp/err.txt" < /dev/null
    rc=$?
    if [ "$rc" != 0 ]; then
      fail_ "$c_key: line.sh exited $rc: $(head -n 1 "$tmp/out.txt")$(head -n 1 "$tmp/err.txt")"
    elif ! cmp -s "$tmp/out.txt" "$tmp/want.txt"; then
      got=$(head -n 1 "$tmp/out.txt")
      fail_ "$c_key: line.sh printed \"${got:0:200}\", not the line of today \"${c_want:0:200}\""
    fi
  done
fi

# --- the from commit F: the text, the parts and the stops against the skills at F
base=main
if [ -f "$root/.claude/nightmill.json" ]; then
  . "$here/scripts/lib/json.sh"
  if json_load "$root/.claude/nightmill.json" >/dev/null 2>&1 && json_has git.baseBranch; then
    base=$(json_get git.baseBranch); [ -n "$base" ] || base=main
  fi
fi
F=""
if git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
  F=$(git -C "$root" merge-base HEAD "origin/$base" 2>/dev/null) || F=""
fi
if [ -z "$F" ]; then
  echo "(no merge base with origin/$base: from-check skipped)"
else
  Fs=$(git -C "$root" rev-parse --short "$F")
  md_files=$(git -C "$root" ls-tree -r --name-only "$F" -- $FOLDERS 2>/dev/null | grep '\.md$' || true)
  carries=0
  for p in $md_files; do
    shown=$(git -C "$root" show "$F:$p" 2>/dev/null || true)
    case $shown in *'line.sh '*) carries=1; break ;; esac
  done
  if [ "$carries" = 1 ]; then
    echo "(from-check done: the skills at $Fs name the keys)"
  else
    # flatten the five folders' files at F once per file (line breaks as spaces, runs of spaces as one)
    mkdir -p "$tmp/flat"
    fi_=0
    for p in $md_files; do
      fi_=$((fi_ + 1))
      printf '%s\n' "$p" > "$tmp/flat/$fi_.name"
      git -C "$root" show "$F:$p" | tr '\n' ' ' | sed 's/  */ /g' > "$tmp/flat/$fi_.txt"
    done
    flat_of() { # <path>: prints the flat file's number, or nothing
      local f
      for f in "$tmp/flat"/*.name; do
        if [ "$(cat "$f")" = "$1" ]; then basename "$f" .name; return 0; fi
      done
      return 1
    }
    in_file() { # <flat number> <needle>
      NEEDLE=$2 awk 'BEGIN { n = ENVIRON["NEEDLE"] } { if (index($0, n) > 0) found = 1 } END { exit found ? 0 : 1 }' "$tmp/flat/$1.txt"
    }
    for cf in "$tmp/cases"/*; do
      load_case "$cf"
      [ -z "$c_bad" ] || continue
      nums=()
      for p in "${c_froms[@]}"; do
        if n=$(flat_of "$p"); then nums+=("$n"); else fail_ "$c_key: $p does not exist at $Fs"; fi
      done
      [ ${#nums[@]} -gt 0 ] || continue
      ftext=$(printf '%s' "$c_text" | sed 's/  */ /g')
      hit=0
      for n in "${nums[@]}"; do in_file "$n" "$ftext" && { hit=1; break; }; done
      if [ "$hit" = 0 ]; then
        for p in "${c_froms[@]}"; do fail_ "$c_key: the text is not in $p at $Fs"; done
      fi
      for pt in ${c_parts[@]+"${c_parts[@]}"}; do
        fpt=$(printf '%s' "$pt" | sed 's/  */ /g')
        hit=0
        for n in "${nums[@]}"; do in_file "$n" "$fpt" && { hit=1; break; }; done
        if [ "$hit" = 0 ]; then
          for p in "${c_froms[@]}"; do fail_ "$c_key: the part is not in $p at $Fs"; done
        fi
      done
    done

    # the stops of F are accounted for: a span that begins "Stopped: " or "Stopped by a " and goes on has a case whose
    # text it equals or starts (an ellipsis at its end stands for the rest), or a script prints it
    : > "$tmp/texts.txt"
    for cf in "$tmp/cases"/*; do
      load_case "$cf"
      [ -z "$c_bad" ] || continue
      printf '%s\n' "$c_text" >> "$tmp/texts.txt"
    done
    : > "$tmp/spans.tsv"
    for p in $md_files; do
      git -C "$root" show "$F:$p" | awk -v file="$p" '
        function emit(sp) {
          if (sp ~ /^Stopped: [^ ]/ || sp ~ /^Stopped by a [^ ]/) print file "\t" sp
        }
        { l = $0; sub(/\r$/, "", l) }
        l ~ /^```/ { fence = !fence; next }
        fence { t = l; sub(/^[ \t]+/, "", t); emit(t); next }
        { while ((i = index(l, "`")) > 0) {
            r = substr(l, i + 1); j = index(r, "`")
            if (j == 0) break
            emit(substr(r, 1, j - 1)); l = substr(r, j + 1)
          } }' >> "$tmp/spans.tsv"
    done
    awk -F'\t' '!seen[$2]++' "$tmp/spans.tsv" > "$tmp/spans.uniq"
    cat > "$tmp/accounted.awk" <<'EOF'
function skel(s,   i, c, d, o) {
  d = 0; o = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "<") { if (d == 0) o = o "<>"; d++ }
    else if (c == ">" && d > 0) d--
    else if (d == 0) o = o c
  }
  gsub(/  +/, " ", o)
  return o
}
# wprefix: is p the start of (or equal to) a string the skeleton t stands for, each <> being one or more characters
function wprefix(p, t,   np, arr, k, piece, pos, wl, seg, L, ok) {
  np = split(t, arr, "<>")
  piece = arr[1]
  if (length(p) <= length(piece)) return (substr(piece, 1, length(p)) == p)
  if (substr(p, 1, length(piece)) != piece) return 0
  pos = length(piece)
  for (k = 2; k <= np; k++) {
    piece = arr[k]
    L = length(p) - pos
    if (L <= 0) return 1
    ok = 0
    for (wl = 1; wl <= L; wl++) {
      seg = substr(p, pos + wl + 1)
      if (seg == "") return 1
      if (length(seg) <= length(piece) && substr(piece, 1, length(seg)) == seg) return 1
      if (substr(seg, 1, length(piece)) == piece) { pos = pos + wl + length(piece); ok = 1; break }
    }
    if (!ok) return 0
  }
  return 1
}
FNR == NR { tsk[++nt] = skel($0); next }
{
  file = $1; sp = substr($0, length($1) + 2)
  k = skel(sp)
  if (k ~ /\.\.\.$/) { sub(/\.\.\.$/, "", k); sub(/ +$/, "", k) }
  ok = 0
  for (i = 1; i <= nt; i++) if (wprefix(k, tsk[i])) { ok = 1; break }
  if (!ok) {
    head = sp; q = index(head, "<"); if (q > 0) head = substr(head, 1, q - 1)
    head = substr(head, 1, 40)
    pf = skel(sp); gsub(/<>/, "%s", pf); pf = substr(pf, 1, 40)
    print file "\t" sp "\t" head "\t" pf
  }
}
EOF
    awk -F'\t' -f "$tmp/accounted.awk" "$tmp/texts.txt" "$tmp/spans.uniq" > "$tmp/unresolved.tsv"
    while IFS="$TAB" read -r ufile usp uhead upf; do
      [ -n "$ufile" ] || continue
      if [ ${#uhead} -ge 16 ] && git -C "$root" grep -qF -e "$uhead" "$F" -- scripts 2>/dev/null; then continue; fi
      if [ -n "$upf" ] && git -C "$root" grep -qF -e "$upf" "$F" -- scripts 2>/dev/null; then continue; fi
      fail_ "$ufile: the stop ${usp:0:100} has no key"
    done < "$tmp/unresolved.tsv"
  fi
fi

# --- the from commit in temporary repositories (criterion 4 at each pull request's base)
if [ "$nested" = 0 ] && [ -f "$LINE" ] && [ -f "$TXT" ]; then
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_CEILING_DIRECTORIES="$tmp"
  export GIT_AUTHOR_NAME=acme GIT_AUTHOR_EMAIL=dev@acme.example GIT_COMMITTER_NAME=acme GIT_COMMITTER_EMAIL=dev@acme.example
  D_TEXT='Stopped: demo of #<issue> failed: <the reason>. Nothing was changed.'
  D_WANT='Stopped: demo of #12 failed: the check is red. Nothing was changed.'
  # make_repo <name> <remote yes|no>: a repository with the plugin's scripts, a crafted lines.txt with the key
  # next.demo, one skill that carries its text, the fixture of that key, and one commit (pushed to a bare origin)
  make_repo() {
    local d="$tmp/r/$1"
    mkdir -p "$d"
    if [ "$2" = yes ]; then
      git init -q --bare -b main "$tmp/r/$1.origin.git"
      git clone -q "$tmp/r/$1.origin.git" "$d" 2>/dev/null
    else
      git init -q -b main "$d"
    fi
    git -C "$d" checkout -q -B main 2>/dev/null
    cp -R "$here/scripts" "$d/scripts"
    printf '# demo lines\nnext.demo\tStopped: demo of #{issue} failed: {reason}. Nothing was changed.\n' > "$d/scripts/lib/lines.txt"
    mkdir -p "$d/skills/next" "$d/tests/fixtures/lines"
    printf '## Demo\n\nStop with `%s` and end the run.\n' "$D_TEXT" > "$d/skills/next/SKILL.md"
    printf 'key next.demo\nfrom skills/next/SKILL.md\ntext %s\narg issue=12\narg reason=the check is red\nwant %s\n' "$D_TEXT" "$D_WANT" > "$d/tests/fixtures/lines/today.txt"
    git -C "$d" add -A
    git -C "$d" commit -q -m base
    if [ "$2" = yes ]; then git -C "$d" push -q origin main 2>/dev/null; fi
    printf '%s\n' "$d"
  }
  run_in() { # <repo>: sets nested_out and nested_rc
    nested_out=$(bash "$self" --root "$1" 2>&1)
    nested_rc=$?
  }
  expect_pass() { # <label> <repo> <string the output must hold>
    run_in "$2"
    nested_fails=$(grep '^FAIL' <<<"$nested_out" || true)
    if [ "$nested_rc" != 0 ] || [ -n "$nested_fails" ]; then
      fail_ "from commit, $1: expected a pass, got exit $nested_rc: $(printf '%s\n' "$nested_out" | head -n 3 | tr '\n' ' ')"
    elif [ -n "${3:-}" ] && ! grep -qF -- "$3" <<<"$nested_out"; then
      fail_ "from commit, $1: the output lacks \"$3\": $(printf '%s\n' "$nested_out" | head -n 3 | tr '\n' ' ')"
    fi
  }
  expect_fail() { # <label> <repo> <string a FAIL line must hold>
    run_in "$2"
    if [ "$nested_rc" = 0 ] || ! grep -qF -- "$3" <<<"$(grep '^FAIL' <<<"$nested_out")"; then
      fail_ "from commit, $1: expected a FAIL with \"$3\", got exit $nested_rc: $(printf '%s\n' "$nested_out" | head -n 3 | tr '\n' ' ')"
    fi
  }
  changed_want() { # <repo>: one byte more on the case's want
    sed 's/^want \(.*\)$/want \1x/' "$1/tests/fixtures/lines/today.txt" > "$1/tests/fixtures/lines/today.new" && mv "$1/tests/fixtures/lines/today.new" "$1/tests/fixtures/lines/today.txt"
  }
  want_fails() { # <label> <repo>: with the want changed by a byte the output check fails
    changed_want "$2"
    expect_fail "$1, a want changed by one byte" "$2" "next.demo: line.sh printed"
    git -C "$2" checkout -q -- tests/fixtures/lines/today.txt
  }

  # a base branch whose skill carries the case's text: a pass
  r1=$(make_repo carries yes)
  expect_pass "a base branch whose skill carries the text" "$r1" "test-lines-today: ok"
  want_fails "a base branch whose skill carries the text" "$r1"

  # a further commit on the base branch that changes one word, merged into the branch under test
  r2=$(make_repo word yes)
  git -C "$r2" checkout -q -b feat/x
  printf 'x\n' > "$r2/note.txt"; git -C "$r2" add -A; git -C "$r2" commit -q -m "feat commit"
  git -C "$r2" checkout -q main
  sed 's/demo of/demo for/' "$r2/skills/next/SKILL.md" > "$r2/skills/next/SKILL.new" && mv "$r2/skills/next/SKILL.new" "$r2/skills/next/SKILL.md"
  git -C "$r2" commit -q -am "base: one word changed"; git -C "$r2" push -q origin main 2>/dev/null
  git -C "$r2" checkout -q feat/x; git -C "$r2" merge -q --no-edit main 2>/dev/null
  expect_fail "a word changed on the base branch" "$r2" "FAIL: next.demo: the text is not in skills/next/SKILL.md at "
  want_fails "a word changed on the base branch" "$r2"

  # a stop added on the base branch
  r3=$(make_repo stop yes)
  git -C "$r3" checkout -q -b feat/x
  printf 'x\n' > "$r3/note.txt"; git -C "$r3" add -A; git -C "$r3" commit -q -m "feat commit"
  git -C "$r3" checkout -q main
  printf '\nThen print `Stopped: something new happened.` and stop.\n' >> "$r3/skills/next/SKILL.md"
  git -C "$r3" commit -q -am "base: a stop added"; git -C "$r3" push -q origin main 2>/dev/null
  git -C "$r3" checkout -q feat/x; git -C "$r3" merge -q --no-edit main 2>/dev/null
  expect_fail "a stop added on the base branch" "$r3" "FAIL: skills/next/SKILL.md: the stop Stopped: something new happened. has no key"
  want_fails "a stop added on the base branch" "$r3"

  # a base branch whose skill names line.sh: nothing is left to compare with
  r4=$(make_repo names yes)
  printf '\nPrint `line.sh next.demo issue=<n> reason=<why>`.\n' >> "$r4/skills/next/SKILL.md"
  sed 's/^Stop with .*$/Stop and end the run./' "$r4/skills/next/SKILL.md" > "$r4/skills/next/SKILL.new" && mv "$r4/skills/next/SKILL.new" "$r4/skills/next/SKILL.md"
  git -C "$r4" commit -q -am "base: the skill names the key"; git -C "$r4" push -q origin main 2>/dev/null
  expect_pass "a base branch whose skills name line.sh" "$r4" "(from-check done: the skills at "
  want_fails "a base branch whose skills name line.sh" "$r4"

  # a clone with no origin
  r5=$(make_repo noorigin no)
  expect_pass "a clone with no origin" "$r5" "(no merge base with origin/main: from-check skipped)"
  want_fails "a clone with no origin" "$r5"
fi

if [ "$fails" = 0 ]; then
  echo "test-lines-today: ok ($ncases cases)"
  exit 0
fi
echo "test-lines-today: $fails failure(s)"
exit 1
