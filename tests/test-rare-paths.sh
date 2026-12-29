#!/usr/bin/env bash
# tests/test-rare-paths.sh - story #537 (iteration 110): /next, /fix and /spec keep the steps of their rare paths in
# reference files beside SKILL.md, each named by a **Rare path:** sentence of its core, and a run reads a file only
# when it takes that path.
#
#   bash tests/test-rare-paths.sh [<root>]
#       the structure checks of decision 9 on <root> (default: the repository), then the same checks on throwaway
#       copies with one break each, and the move proof on a temporary git repository.
#   bash tests/test-rare-paths.sh --moved-from <commit> --edits <file> [<root>]
#       the proof of decision 7: for next, fix and spec, the non-blank lines of skills/<s>/SKILL.md at <commit>, minus
#       the '-' lines and plus the '+' lines of <s> in <file> (one per line as <skill><TAB><-|+><TAB><line>), are the
#       non-blank lines of skills/<s>/*.md of <root>, each counted with its repetitions. Prints MOVE OK or MOVE FAILED.
#
# Text is joined (newlines to spaces, runs of spaces made one) before a sentence is read. Line lists are compared with
# LC_ALL=C sort and comm. Runs in bash 3.2: no associative array, no mapfile or readarray, no ${x,,} or ${x^^}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# the reference files of decision 1 of iteration 110, in the folder of their skill: skill|file|heading (the first line of the
# file without "## "). Iteration 112 (#539): the extra review round of /next and /fix is one file in another folder
# (SHARED_REF), a reference file of both.
LIST='next|resume.md|Resuming a story
next|parts.md|A story in several pull requests
fix|fast-lane.md|The fast lane
fix|batch.md|Batch mode: `/fix all`
fix|resume.md|Resuming a bug
spec|resume.md|Resuming a story
spec|extra-round.md|The extra review round
spec|granted-round.md|The granted round'
SHARED_REF='skills/shared/extra-round.md|The extra review round'
SHARED_SKILLS=' next fix '
SKILLS='next fix spec'
BT='`'
VAR='${CLAUDE_PLUGIN_ROOT}'
MARK='**Rare path:** '
END='does not read it.'
PARA1='The steps of rare paths are in reference files beside this one: each is named by a **Rare path:** sentence where its path begins, and a run reads it only when it takes that path.'
# iteration 112 (#539): in /next and /fix the paragraph's first sentence names the shared file of the extra review round
PARA1_SHARED='The steps of rare paths are in reference files beside this one or, for the extra review round, in `skills/shared/extra-round.md` (see **Shared steps** below): each is named by a **Rare path:** sentence where its path begins, and a run reads it only when it takes that path.'

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-rare-paths.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset NIGHTMILL_CHECK_STEPS

flat() { tr '\n' ' ' < "$1" | sed -E 's/ +/ /g'; }

# files_of <skill>: the file names of the list that belong to <skill>
files_of() { printf '%s\n' "$LIST" | awk -F'|' -v s="$1" '$1 == s { print $2 }'; }
heading_of() { printf '%s\n' "$LIST" | awk -F'|' -v s="$1" -v f="$2" '$1 == s && $2 == f { print $3 }'; }
# paths_of <skill>: the paths of the reference files <skill> names, one per line (the shared one for /next and /fix)
paths_of() {
  files_of "$1" | sed "s#^#skills/$1/#"
  case "$SHARED_SKILLS" in *" $1 "*) printf '%s\n' "${SHARED_REF%%|*}" ;; esac
}
# ref_shape <root> <path> <heading>: checks 1 and 3 on one reference file
ref_shape() {
  local root=$1 p=$2 h=$3 first
  if [ ! -f "$root/$p" ]; then echo "FAIL: $p does not exist"; return; fi
  first=$(sed -n '1p' "$root/$p" | tr -d '\r')
  [ "$first" = "## $h" ] || echo "FAIL: $p: the first line is not \"## $h\" (it is \"$first\")"
  [ "$first" != '---' ] || echo "FAIL: $p: has a frontmatter"
  if grep -qE '^[[:space:]]*!`' "$root/$p"; then echo "FAIL: $p: has a !\` line"; fi
  if grep -qF '$ARGUMENTS' "$root/$p"; then echo "FAIL: $p: has \$ARGUMENTS"; fi
}

# sentences <file>: every **Rare path:** sentence of the file, joined, one per line, without the marker and without
# the closing "does not read it."
sentences() {
  local t rest s
  t=$(flat "$1")
  while :; do
    case "$t" in *"$MARK"*) ;; *) break ;; esac
    rest=${t#*"$MARK"}
    s=${rest%%"$END"*}
    printf '%s\n' "$s"
    case "$rest" in *"$END"*) t=${rest#*"$END"} ;; *) t='' ;; esac
  done
}

# plain <file>: the joined text with every **Rare path:** sentence taken out
plain() {
  local t rest out=''
  t=$(flat "$1")
  while :; do
    case "$t" in *"$MARK"*) ;; *) break ;; esac
    out="$out${t%%"$MARK"*}"
    rest=${t#*"$MARK"}
    case "$rest" in *"$END"*) t=${rest#*"$END"} ;; *) t='' ;; esac
  done
  printf '%s%s\n' "$out" "$t"
}

# structure <root>: the checks of decision 9, one FAIL line each, on stdout
structure() {
  local root=$1 s f h p first line t sent after rem sh pt named ref n k other g
  # 1 and 3: the files exist and have the shape of a reference file
  for s in $SKILLS; do
    for f in $(files_of "$s"); do
      ref_shape "$root" "skills/$s/$f" "$(heading_of "$s" "$f")"
    done
    # 2: an orphan
    for g in "$root/skills/$s"/*; do
      [ -e "$g" ] || continue
      f=${g##*/}
      [ "$f" != SKILL.md ] || continue
      case "
$(files_of "$s")
" in *"
$f
"*) ;; *) echo "FAIL: skills/$s/$f is no reference file of decision 1 (iteration 110)" ;; esac
    done
  done
  # 1 and 3 on the shared reference file, once (iteration 112)
  ref_shape "$root" "${SHARED_REF%%|*}" "${SHARED_REF#*|}"
  # 4, 5, 7 and 9: what each core says
  for s in $SKILLS; do
    core=skills/$s/SKILL.md
    if [ ! -f "$root/$core" ]; then echo "FAIL: $core does not exist"; continue; fi
    named='|'
    while IFS= read -r sent; do
      [ -n "$sent" ] || continue
      case "$sent" in
        *" read $BT$VAR/skills/"*) ;;
        *) echo "FAIL: $core has a **Rare path:** sentence that is not in the form of decision 4 (no 'read \`\${CLAUDE_PLUGIN_ROOT}/skills/...\`'): $sent"; continue ;;
      esac
      after=${sent#*" read $BT$VAR/"}
      pt=${after%%"$BT"*}
      rem=${after#*"$BT"}
      case "$rem" in
        ' ("'*'") before '*) ;;
        *) echo "FAIL: $core: the **Rare path:** sentence for $pt lacks (\"<heading>\") before <point>: $sent"; continue ;;
      esac
      sh=${rem#' ("'}
      sh=${sh%%'") before '*}
      ref=${rem#*'") before '}
      case "$ref" in '; a run that'*|'') echo "FAIL: $core: the **Rare path:** sentence for $pt has no point after \"before\": $sent" ;; esac
      case "$sent" in
        *'; a run that does not take that path ') ;;
        *) echo "FAIL: $core: the **Rare path:** sentence for $pt does not end \"; a run that does not take that path does not read it.\"" ;;
      esac
      case "
$(paths_of "$s")
" in
        *"
$pt
"*) ;;
        *) echo "FAIL: $core names $pt in a **Rare path:** sentence, which is not one of its reference files"; continue ;;
      esac
      named="$named$pt|"
      if [ -f "$root/$pt" ]; then
        line=$(sed -n '1p' "$root/$pt" | tr -d '\r')
        [ "$line" = "## $sh" ] || echo "FAIL: $core names $pt as \"$sh\", but its first line is \"$line\""
      fi
    done < <(sentences "$root/$core")
    for f in $(paths_of "$s"); do
      case "$named" in *"|$f|"*) ;; *) echo "FAIL: $f is named by no **Rare path:** sentence of $core" ;; esac
    done
    # 7: a core names a reference file only inside a sentence
    t=$(plain "$root/$core")
    for f in $(files_of "$s"); do
      case "$t" in *"$f"*) echo "FAIL: $core names skills/$s/$f outside a **Rare path:** sentence" ;; esac
    done
    # iteration 112: the shared file's path may stand in the paragraph on reference files and in a sentence only
    case "$SHARED_SKILLS" in
      *" $s "*)
        t=${t//"${PARA1_SHARED%%"$MARK"*}"/}  # the part of the paragraph before its **Rare path:** marker
        case "$t" in *"${SHARED_REF%%|*}"*) echo "FAIL: $core names ${SHARED_REF%%|*} outside a **Rare path:** sentence" ;; esac ;;
    esac
    # 9: the paragraph on reference files (iteration 112: /next and /fix name the shared file of the extra round in it)
    want9=$PARA1
    case "$SHARED_SKILLS" in *" $s "*) want9=$PARA1_SHARED ;; esac
    case "$(flat "$root/$core")" in *"$want9"*) ;; *) echo "FAIL: $core lacks the paragraph on reference files" ;; esac
  done
  # 6: a path of a skill file that does not exist
  for g in "$root"/skills/*/*.md; do
    [ -f "$g" ] || continue
    p=${g#"$root"/}
    for other in $(grep -oE '\$\{CLAUDE_PLUGIN_ROOT\}/skills/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.md' "$g" | sort -u); do
      other=${other#"$VAR"/}
      [ -f "$root/$other" ] || echo "FAIL: $p names $other, which does not exist"
    done
  done
  # 8: a heading in more than one file of a skill
  for s in $SKILLS; do
    for g in "$root/skills/$s"/*.md; do
      [ -f "$g" ] && tr -d '\r' < "$g" | grep -E '^## '
    done | LC_ALL=C sort -u > "$tmp/headings"
    while IFS= read -r h; do
      k=0
      for g in "$root/skills/$s"/*.md; do
        [ -f "$g" ] || continue
        tr -d '\r' < "$g" > "$tmp/nocr"
        if grep -Fxq -- "$h" "$tmp/nocr"; then k=$((k + 1)); fi
      done
      [ "$k" -le 1 ] || echo "FAIL: the heading \"${h#"## "}\" is in $k files of skills/$s"
    done < "$tmp/headings"
  done
}

# moved <commit> <edits> <root>: the proof of decision 7; prints its lines, returns 0 (MOVE OK) or 1
moved() {
  local commit=$1 edits=$2 root=$3 s w f n k old minus plus exp act
  w=$(mktemp -d "$tmp/move.XXXXXX")
  for s in $SKILLS; do
    old=$w/$s.old; minus=$w/$s.minus; plus=$w/$s.plus; exp=$w/$s.exp; act=$w/$s.act
    git -C "$root" show "$commit:skills/$s/SKILL.md" | tr -d '\r' | grep -v '^[[:space:]]*$' | LC_ALL=C sort > "$old" || true
    awk -F'\t' -v s="$s" '$1 == s && $2 == "-" { print $3 }' "$edits" | LC_ALL=C sort > "$minus"
    awk -F'\t' -v s="$s" '$1 == s && $2 == "+" { print $3 }' "$edits" | LC_ALL=C sort > "$plus"
    LC_ALL=C comm -13 "$old" "$minus" | while IFS= read -r l; do echo "FAIL: $s: edits: a '-' line is not in the old text: $l"; done
    { LC_ALL=C comm -23 "$old" "$minus"; cat "$plus"; } | LC_ALL=C sort > "$exp"
    n=0; k=0
    : > "$act.raw"
    for f in "$root/skills/$s"/*.md; do
      [ -f "$f" ] || continue
      k=$((k + 1))
      { tr -d '\r' < "$f"; printf '\n'; } | grep -v '^[[:space:]]*$' >> "$act.raw" || true
    done
    LC_ALL=C sort "$act.raw" > "$act"
    n=$(wc -l < "$act" | tr -d ' ')
    echo "moved: $s: $n lines in $k files"
    LC_ALL=C comm -23 "$exp" "$act" | while IFS= read -r l; do echo "FAIL: $s: lost: $l"; done
    LC_ALL=C comm -13 "$exp" "$act" | while IFS= read -r l; do echo "FAIL: $s: added or doubled: $l"; done
  done
  return 0
}

# run_moved <commit> <edits> <root>: prints the proof and MOVE OK or MOVE FAILED, returns 0 or 1
run_moved() {
  local out
  out=$(moved "$1" "$2" "$3")
  printf '%s\n' "$out"
  case "$out" in *'FAIL: '*) echo "MOVE FAILED"; return 1 ;; esac
  echo "MOVE OK"
}

# ---- the moved-from mode --------------------------------------------------------------------------------------------
if [ "${1:-}" = '--moved-from' ] || [ "${1:-}" = '--edits' ]; then
  commit=''; edits=''; root=''
  while [ $# -gt 0 ]; do
    case "$1" in
      --moved-from) commit=${2:-}; shift 2 || shift ;;
      --edits) edits=${2:-}; shift 2 || shift ;;
      *) root=$1; shift ;;
    esac
  done
  root=${root:-$here}
  if [ -z "$commit" ] || [ -z "$edits" ]; then echo "usage: test-rare-paths.sh --moved-from <commit> --edits <file> [<root>]" >&2; exit 2; fi
  if [ ! -f "$edits" ]; then echo "usage: the edits file $edits does not exist" >&2; exit 2; fi
  if ! git -C "$root" cat-file -e "$commit^{commit}" 2>/dev/null; then
    echo "usage: the commit $commit is not in the clone of $root" >&2; exit 2
  fi
  run_moved "$commit" "$edits" "$root" && exit 0
  exit 1
fi

root=${1:-$here}
bad=0
fail() { echo "FAIL: $*"; bad=1; }

# ---- the structure of the root --------------------------------------------------------------------------------------
echo "== the reference files, the sentences that name them and the paragraph that says how they are read"
base=$(structure "$root")
if [ -n "$base" ]; then printf '%s\n' "$base"; bad=1; fi

# ---- break cases on copies -------------------------------------------------------------------------------------------
echo "== each break of the structure is found"
n=0
# break_case <label> <expected text of a FAIL line>...: the copy is in $copy, edited by the caller
check_break() {
  local label=$1 out e; shift
  out=$(structure "$copy")
  for e in "$@"; do
    case "$base" in *"$e"*) continue ;; esac  # the root fails that way itself: shown above
    case "$out" in *"$e"*) ;; *) fail "break case '$label': no line with: $e" ;; esac
  done
}
new_copy() { n=$((n + 1)); copy=$tmp/copy$n; mkdir -p "$copy"; cp -R "$root/skills" "$copy/skills"; }

# a sentence removed from the /next core (4)
new_copy
awk '
  /^[[:space:]]*\*\*Rare path:\*\*/ && !buf { buf = 1; blk = "" }
  buf { blk = blk $0 "\n"; if ($0 ~ /does not read it\./) { if (blk !~ /skills\/shared\/extra-round\.md/) printf "%s", blk; buf = 0; blk = "" } ; next }
  { print }' "$copy/skills/next/SKILL.md" > "$copy/x" && mv "$copy/x" "$copy/skills/next/SKILL.md"
check_break "a sentence removed" 'skills/shared/extra-round.md is named by no **Rare path:** sentence of skills/next/SKILL.md'

# a new file in a skill folder (2)
new_copy
printf '## An orphan\n' > "$copy/skills/fix/orphan.md"
check_break "an orphan" 'FAIL: skills/fix/orphan.md is no reference file of decision 1 (iteration 110)'

# the heading of a reference file changed (3 and 4)
new_copy
if [ -f "$copy/skills/spec/extra-round.md" ]; then
  { printf '## The extra review rounds\n'; sed '1d' "$copy/skills/spec/extra-round.md"; } > "$copy/x" && mv "$copy/x" "$copy/skills/spec/extra-round.md"
else
  printf '## The extra review rounds\n' > "$copy/skills/spec/extra-round.md"
fi
check_break "a heading changed" 'FAIL: skills/spec/extra-round.md: the first line is not "## The extra review round"' \
  'skills/spec/SKILL.md names skills/spec/extra-round.md as "The extra review round", but its first line is "## The extra review rounds"'

# a sentence that names a file that does not exist (5 and 6)
new_copy
printf '\n**Rare path:** when never, read `${CLAUDE_PLUGIN_ROOT}/skills/spec/missing.md` ("Missing") before step 1; a run that does not take that path does not read it.\n' >> "$copy/skills/spec/SKILL.md"
check_break "a file that does not exist" \
  'FAIL: skills/spec/SKILL.md names skills/spec/missing.md in a **Rare path:** sentence, which is not one of its reference files' \
  'FAIL: skills/spec/SKILL.md names skills/spec/missing.md, which does not exist'

# a heading in two files of a skill (8)
new_copy
printf '\n## Batch mode: `/fix all`\n' >> "$copy/skills/fix/SKILL.md"
check_break "a heading in two files" 'FAIL: the heading "Batch mode: `/fix all`" is in 2 files of skills/fix'

# a reference file named in a plain sentence of the core (7)
new_copy
printf '\nThe steps of a story in several pull requests are in parts.md.\n' >> "$copy/skills/next/SKILL.md"
check_break "a file named outside a sentence" 'FAIL: skills/next/SKILL.md names skills/next/parts.md outside a **Rare path:** sentence'

# a frontmatter on a reference file (3)
new_copy
if [ -f "$copy/skills/next/resume.md" ]; then
  { printf -- '---\nname: resume\n---\n'; cat "$copy/skills/next/resume.md"; } > "$copy/x" && mv "$copy/x" "$copy/skills/next/resume.md"
else
  printf -- '---\nname: resume\n---\n' > "$copy/skills/next/resume.md"
fi
check_break "a frontmatter" 'FAIL: skills/next/resume.md: has a frontmatter'

# the paragraph on reference files removed from the /spec core (9)
new_copy
awk '/^The steps of rare paths are in reference files beside this one/ { skip = 1 } skip && /^[[:space:]]*$/ { skip = 0; next } !skip { print }' \
  "$copy/skills/spec/SKILL.md" > "$copy/x" && mv "$copy/x" "$copy/skills/spec/SKILL.md"
check_break "the paragraph removed" 'FAIL: skills/spec/SKILL.md lacks the paragraph on reference files'

# ---- the move proof on a temporary git repository -------------------------------------------------------------------
echo "== the line-by-line proof of a move catches a lost and a doubled line"
repo=$tmp/repo
mkdir -p "$repo/skills/next" "$repo/skills/fix" "$repo/skills/spec"
git -C "$repo" init -q . 2>/dev/null
gc() { git -C "$repo" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false "$@"; }
printf '# Fake\n\n## One\nfirst line\nsecond line\n\n## Rare\nrare one\nrare two\nrare two\n\n## Three\nthird line\nlast line' > "$repo/skills/next/SKILL.md"
printf '# Fix\n\n## One\nfix one\n' > "$repo/skills/fix/SKILL.md"
printf '# Spec\n\n## One\nspec one\n' > "$repo/skills/spec/SKILL.md"
gc add -A >/dev/null 2>&1
gc commit -q -m base >/dev/null 2>&1
old=$(git -C "$repo" rev-parse HEAD 2>/dev/null)
sentence='**Rare path:** when needed, read `${CLAUDE_PLUGIN_ROOT}/skills/next/rare.md` ("Rare") before the first step; a run that does not take that path does not read it.'
printf 'next\t+\t%s\n' "$sentence" > "$tmp/edits.txt"
printf 'next\t-\tsecond line\nnext\t+\tsecond line, reworded\n' >> "$tmp/edits.txt"
mkmove() { # mkmove: the moved state in the repo's working tree
  printf '# Fake\n\n## One\nfirst line\nsecond line, reworded\n%s\n\n## Three\nthird line\nlast line' "$sentence" > "$repo/skills/next/SKILL.md"
  printf '## Rare\nrare one\nrare two\nrare two\n\n' > "$repo/skills/next/rare.md"
}
mkmove
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'MOVE OK'*) ;; *) fail "the move proof does not print MOVE OK on a correct move: $out" ;; esac
case "$out" in *'moved: next: '*' lines in 2 files'*) ;; *) fail "the move proof does not print 'moved: next: <n> lines in 2 files': $out" ;; esac
mkmove
printf '## Rare\nrare one\nrare two\n\n' > "$repo/skills/next/rare.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: next: lost: rare two'*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'lost:' for a dropped line: $out" ;; esac
mkmove
printf '## Rare\nrare one\nrare two\nrare two\nrare one\n\n' > "$repo/skills/next/rare.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: next: added or doubled: rare one'*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'added or doubled:' for a doubled line: $out" ;; esac
out=$(bash "$here/tests/test-rare-paths.sh" --moved-from 0000000000000000000000000000000000000000 --edits "$tmp/edits.txt" "$repo" 2>&1); rc=$?
[ "$rc" = 2 ] || fail "the move proof exits $rc, not 2, for a commit that is not in the clone"

if [ "$bad" = 0 ]; then echo "RARE PATHS OK"; exit 0; fi
echo "RARE PATHS FAILED"
exit 1
