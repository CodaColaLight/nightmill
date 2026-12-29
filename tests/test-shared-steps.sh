#!/usr/bin/env bash
# tests/test-shared-steps.sh - story #539 (iteration 112): the steps /next and /fix share are written once, in the five
# files of skills/shared/, with the role (implementer or fixer) as their only variable. Each skill keeps the heading of
# the step with a **Shared step:** sentence that names the file and the point before which a run reads it, and one
# **Shared steps** paragraph that says how a shared file is read in the skill's role.
#
#   bash tests/test-shared-steps.sh [<root>]
#       the checks of decision 7 on <root> (default: the repository), then the same checks on throwaway copies with one
#       break each, and the move proof on a temporary git repository.
#   bash tests/test-shared-steps.sh --moved-from <commit> --edits <file> [<root>]
#       the proof of decision 6: for next and fix, the non-blank lines of the old .md files of skills/<s>/ at <commit>,
#       minus the lines of the four old sections and of the old extra-round.md, minus the '-' lines and plus the '+'
#       lines of <s> in <file> (one per line as <skill><TAB><-|+><TAB><line>), are the non-blank lines of the new .md
#       files of skills/<s>/ of <root>, each counted with its repetitions; and each shared file with a role applied (by
#       tests/shared-step.sh) is, word for word after normalising, the old text it came from. Prints MOVE OK or MOVE
#       FAILED (exit 0 or 1); a commit that is not in the clone is a usage error (exit 2).
#
# Text is joined (newlines to spaces, runs of spaces made one) before a sentence is read. Line lists are compared with
# LC_ALL=C sort and comm. Runs in bash 3.2 and Git Bash: no associative array, no mapfile or readarray, no ${x,,} or
# ${x^^}, awk without GNU extensions.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

BT='`'
VAR='${CLAUDE_PLUGIN_ROOT}'
TAB=$(printf '\t')

# the five shared files of decision 1 and the granted round of iteration 150 (#712), which the resume.md of both skills
# names: file|heading (the first line of the file without "## ")
LIST="reporting.md|Reporting the steps
tester.md|The tester
testers-files.md|The tester's files
code-review.md|The code review
extra-round.md|The extra review round
granted-round.md|The granted round"
# the four headings of the cores that hold a Shared step sentence (the extra review round has its Rare path sentence)
FOUR="reporting.md tester.md testers-files.md code-review.md"
# the point of each sentence of decision 4
point_of() {
  case "$1" in
    reporting.md) printf '%s' 'the first report' ;;
    tester.md) printf '%s' "the agents are counted for the tester's first launch" ;;
    testers-files.md) printf '%s' "the tester's first result is read" ;;
    code-review.md) printf '%s' 'the first undo or dispute of "The tester'"'"'s files" or the pairing check of the code review, whichever comes first' ;;
  esac
}
heading_of() { printf '%s\n' "${SHARED_STEPS_LIST:-$LIST}" | awk -F'|' -v f="$1" '$1 == f { print $2 }'; }
# sentence_of <file>: the Shared step sentence of decision 4 for a shared file, joined
sentence_of() {
  printf '%s' "**Shared step:** read $BT$VAR/skills/shared/$1$BT (\"$(heading_of "$1")\") before $(point_of "$1")."
}
# paragraph_of <role>: the first two sentences of the Shared steps paragraph and the two role fragments of decision 4
PARA_HEAD="**Shared steps.** \"Reporting the steps\", \"The tester\", \"The tester's files\", \"The code review\" and \"The extra review round\" are steps ${BT}/next${BT} and ${BT}/fix${BT} both take, each written once in a file of $BT$VAR/skills/shared/$BT. Under each of the first four headings below, a **Shared step:** sentence names its file and the point before which a run reads it with the Read tool, once per run; the file of the extra review round is named by its **Rare path:** sentence under \"The code review\"."

# the fragments that the two skills' own steps also say (decision 7, check 6), exactly one line. Iteration 121 (#548,
# decision 13): the prompt blocks of the shared files are the templates of templates/prompts/, so the four fragments that
# were part of a prompt (the data rule, the slot-path rule, "Make them pass ..." and the sentence that introduced the
# block) are gone from skills/shared/ and from this list.
ALLOWED='Then check the room on the machine (**Parallel work** in the `workflow` skill).'

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-shared-steps.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset NIGHTMILL_CHECK_STEPS

# norm: stdin joined and normalised as in decision 6 (\r removed, runs of spaces, tabs and line breaks made one space, a
# space before . , ; : or ) removed, the ends trimmed)
norm() { tr -d '\r' | tr '\n\t' '  ' | sed -E 's/ +/ /g; s/ +([.,;:)])/\1/g; s/^ //; s/ $//'; echo; }
normfile() { norm < "$1"; }

# frags <file>: the fragments of a shared file (check 6): its text without the heading line, joined and normalised, cut at
# every alternative, at every <producer> and after every ". "; the pieces of at least 8 words, one per line
frags() {
  sed '1d' "$1" | norm | awk '{
    s = $0; r = ""
    while ((p = index(s, "[[")) > 0) {
      q = index(substr(s, p), "]]")
      if (q == 0) { r = r substr(s, 1, p - 1) "\001"; s = ""; break }
      r = r substr(s, 1, p - 1) "\001"
      s = substr(s, p + q + 1)
    }
    s = r s
    gsub(/<producer>/, "\001", s)
    gsub(/\. /, ".\001", s)
    n = split(s, part, "\001")
    for (i = 1; i <= n; i++) {
      t = part[i]; sub(/^ +/, "", t); sub(/ +$/, "", t)
      if (split(t, w, " ") >= 8) print t
    }
  }'
}

# outside_words <file>: the numbers of the lines that name the implementer or the fixer outside an alternative, other than in
# the quoted "the implementer"
outside_words() {
  tr -d '\r' < "$1" | awk '{
    line = $0; out = ""
    while (1) {
      if (inalt) { q = index(line, "]]"); if (!q) { line = ""; break }; line = substr(line, q + 2); inalt = 0 }
      else { p = index(line, "[["); if (!p) { out = out line; line = ""; break }; out = out substr(line, 1, p - 1); line = substr(line, p + 2); inalt = 1 }
    }
    gsub(/"the implementer"/, "", out)
    t = tolower(out)
    if (t ~ /(^|[^a-z])(implementer|fixer)/) print NR
  }'
}

# sentences_of <file>: for every "**Shared step:** read" sentence of a .md file, "<heading><tab><sentence>", one per line
# (the sentence joined, from its marker to the first ". " or to the end of the text under its heading; the two fields
# are separated by the first tab: split with ${line%%TAB*}, since read with byte 1 in IFS does not split under bash 3.2)
sentences_of() {
  tr -d '\r' < "$1" | awk '
    function flush(   buf, p, rest, e) {
      buf = text; gsub(/ +/, " ", buf)
      while ((p = index(buf, "**Shared step:** read")) > 0) {
        rest = substr(buf, p)
        e = index(rest, ". ")
        if (e == 0) { sub(/ +$/, "", rest); print cur "\t" rest; break }
        print cur "\t" substr(rest, 1, e)
        buf = substr(rest, e + 2)
      }
      text = ""
    }
    /^## / { flush(); cur = substr($0, 4); next }
    { text = text " " $0 }
    END { flush() }'
}

# the table of decision 4 as a file: heading<TAB>file<TAB>sentence
mkwant() {
  : > "$tmp/want"
  for f in $FOUR; do printf '%s\t%s\t%s\n' "$(heading_of "$f")" "$f" "$(sentence_of "$f")" >> "$tmp/want"; done
}
mkwant

# structure <root>: the checks of decision 7, one FAIL line each, on stdout
structure() {
  local root=$1 f h p first g s core out rc line n role t fr sh k
  # 1: the five files
  while IFS='|' read -r f h; do
    p=skills/shared/$f
    if [ ! -f "$root/$p" ]; then echo "FAIL: $p: does not exist"; continue; fi
    first=$(sed -n '1p' "$root/$p" | tr -d '\r')
    [ "$first" = "## $h" ] || echo "FAIL: $p: the first line is not \"## $h\" (it is \"$first\")"
    [ "$first" != '---' ] || echo "FAIL: $p: has a frontmatter"
    if grep -qE '^[[:space:]]*!`' "$root/$p"; then echo "FAIL: $p: has a !\` line"; fi
    if grep -qF '$ARGUMENTS' "$root/$p"; then echo "FAIL: $p: has \$ARGUMENTS"; fi
  done <<EOF
$LIST
EOF
  # 2: a file that is not listed
  for g in "$root"/skills/shared/*; do
    [ -e "$g" ] || continue
    f=${g##*/}
    case "
$(printf '%s\n' "$LIST" | cut -d'|' -f1)
" in *"
$f
"*) ;; *) echo "FAIL: skills/shared/$f is no shared file of decision 1 (iteration 112)" ;; esac
  done
  # 3: the alternatives are well formed (the helper reads both roles), and no role is named outside one
  while IFS='|' read -r f h; do
    p=skills/shared/$f
    [ -f "$root/$p" ] || continue
    for role in implementer fixer; do
      out=$(bash "$here/tests/shared-step.sh" "$root/$p" "$role" 2>&1 >/dev/null); rc=$?
      if [ "$rc" != 0 ]; then
        if [ "$role" = implementer ]; then
          printf '%s\n' "$out" | while IFS= read -r line; do [ -n "$line" ] && echo "FAIL: $p: $line"; done
        fi
        if [ -z "$out" ]; then echo "FAIL: $p: the helper fails for the role $role"; fi
      fi
    done
    outside_words "$root/$p" | while IFS= read -r n; do echo "FAIL: $p: line $n: the implementer or the fixer is named outside an alternative"; done
  done <<EOF
$LIST
EOF
  # 4: what each core says
  for s in next fix; do
    core=skills/$s/SKILL.md
    if [ ! -f "$root/$core" ]; then echo "FAIL: $core does not exist"; continue; fi
    role=implementer; [ "$s" = fix ] && role=fixer
    t=$(tr -d '\r' < "$root/$core" | tr '\n' ' ' | sed -E 's/ +/ /g')
    # 4a: the Shared steps paragraph of the skill's role
    case "$t" in
      *"$PARA_HEAD"*"read $BT<producer>$BT as $BT$role$BT and, of each"*"only the text after $BT$role: $BT;"*) ;;
      *) echo "FAIL: $core lacks the Shared steps paragraph of its role" ;;
    esac
    # 4b and 4c: under each of the four headings
    tr -d '\r' < "$root/$core" | awk -v want="$tmp/want" '
      BEGIN {
        while ((getline l < want) > 0) { nh++; split(l, a, "\t"); h[nh] = a[1]; sf[nh] = a[2]; ss[nh] = a[3] }
        close(want)
      }
      /^## / { cur = substr($0, 4); cnt[cur]++; nl[cur] = 0; next }
      { nl[cur]++; L[cur, nl[cur]] = $0 }
      END {
        for (i = 1; i <= nh; i++) {
          H = h[i]
          if (cnt[H] != 1) { print "4b\t" H "\t" sf[i]; continue }
          acc = ""; state = 0; inrare = 0
          for (k = 1; k <= nl[H]; k++) {
            t = L[H, k]
            if (t ~ /^[[:space:]]*$/) { if (state == 1) state = 3; if (state == 3) break; continue }
            if (state == 0 || state == 1) {
              acc = (acc == "") ? t : acc " " t
              state = 1
              if (acc == ss[i]) { state = 2; continue }
              if (index(ss[i], acc) != 1) { state = 3; break }
              continue
            }
            if (H == "Reporting the steps" && t ~ /^\|/) continue
            if (H == "The code review") {
              if (t ~ /^\*\*Rare path:\*\*/) inrare = 1
              if (inrare) { if (index(t, "does not read it.")) inrare = 0; continue }
            }
            print "4c\t" H "\t" t
          }
          if (state != 2) print "4b\t" H "\t" sf[i]
        }
      }' | while IFS="$TAB" read -r k h line; do
        case "$k" in
          4b) echo "FAIL: $core: \"## $h\" does not begin with the Shared step sentence for skills/shared/$line" ;;
          4c) echo "FAIL: $core: \"## $h\" holds more than its Shared step sentence: $line" ;;
        esac
      done
  done
  # 5: a Shared step sentence in another place
  for g in "$root"/skills/*/*.md; do
    [ -f "$g" ] || continue
    p=${g#"$root"/}
    sentences_of "$g" | while IFS= read -r line; do
      h=${line%%"$TAB"*}; sh=${line#*"$TAB"}
      case "$p" in
        skills/next/SKILL.md|skills/fix/SKILL.md)
          if awk -F'\t' -v h="$h" -v s="$sh" '$1 == h && $3 == s { f = 1 } END { exit f ? 0 : 1 }' "$tmp/want"; then continue; fi ;;
      esac
      echo "FAIL: $p has a Shared step sentence that decision 4 does not place: $sh"
    done
  done
  # 6: a shared step written again
  : > "$tmp/frags"
  while IFS='|' read -r f h; do
    [ -f "$root/skills/shared/$f" ] || continue
    frags "$root/skills/shared/$f" | while IFS= read -r fr; do printf '%s\t%s\n' "$f" "$fr"; done >> "$tmp/frags"
  done <<EOF
$LIST
EOF
  printf '%s\n' "$ALLOWED" > "$tmp/allowed"
  while IFS= read -r line; do
    awk -F'\t' -v s="$line" '$2 == s { f = 1 } END { exit f ? 0 : 1 }' "$tmp/frags" || echo "FAIL: ALLOWED holds \"$line\", which is no fragment of a shared file"
  done < "$tmp/allowed"
  for g in "$root"/skills/next/*.md "$root"/skills/fix/*.md; do
    [ -f "$g" ] || continue
    p=${g#"$root"/}
    normfile "$g" > "$tmp/skilltext"
    awk -F'\t' -v allowed="$tmp/allowed" '
      BEGIN { while ((getline l < allowed) > 0) ok[l] = 1; close(allowed) }
      FILENAME == ARGV[1] { n++; ff[n] = $1; fr[n] = $2; next }
      { for (i = 1; i <= n; i++) if (index($0, fr[i]) > 0 && !(fr[i] in ok)) { if (!((ff[i] SUBSEP fr[i]) in seen)) { seen[ff[i], fr[i]] = 1; print ff[i] "\t" fr[i] } } }
    ' "$tmp/frags" "$tmp/skilltext" | while IFS="$TAB" read -r f fr; do
      echo "FAIL: $p writes again a sentence of skills/shared/$f: \"$fr\""
    done
  done
}

# ---- the move proof (decision 6) -------------------------------------------------------------------------------------
# section_of <heading> < text: the lines of the section, from its heading to the line before the next heading
section_of() { awk -v h="## $1" '$0 == h { on = 1; print; next } on && /^## / { exit } on { print }'; }
# nonblank: stdin without blank lines and \r
nonblank() { tr -d '\r' | grep -v '^[[:space:]]*$' || true; }
# firstdiff <new words> <old words>: the number of the first word that differs, nothing when equal
firstdiff() {
  awk 'FILENAME == ARGV[1] { a[FNR] = $0; na = FNR; next } { b[FNR] = $0; nb = FNR }
    END { n = (na > nb) ? na : nb; for (i = 1; i <= n; i++) if (i > na || i > nb || a[i] != b[i]) { print i; exit } }' "$1" "$2"
}

# moved <commit> <edits> <root>: prints its lines, returns 0
moved() {
  local commit=$1 edits=$2 root=$3 s role w f h n k p list line old minus plus exp act first
  list=${SHARED_STEPS_LIST:-$LIST}
  w=$(mktemp -d "$tmp/move.XXXXXX")
  for s in next fix; do
    role=implementer; [ "$s" = fix ] && role=fixer
    old=$w/$s.old; minus=$w/$s.minus; plus=$w/$s.plus; exp=$w/$s.exp; act=$w/$s.act
    : > "$old.raw"; : > "$minus.raw"
    for p in $(git -C "$root" ls-tree --name-only "$commit" "skills/$s/" | grep '\.md$'); do
      git -C "$root" show "$commit:$p" | nonblank >> "$old.raw"
    done
    git -C "$root" show "$commit:skills/$s/SKILL.md" 2>/dev/null | tr -d '\r' > "$w/$s.core" || true
    while IFS='|' read -r f h; do
      [ -n "$f" ] || continue
      if [ "$f" = extra-round.md ]; then
        git -C "$root" show "$commit:skills/$s/extra-round.md" 2>/dev/null | nonblank >> "$minus.raw" || true
      else
        section_of "$h" < "$w/$s.core" | sed '1d' | nonblank | { if [ "$h" = "Reporting the steps" ]; then grep -v '^|' || true; else cat; fi; } >> "$minus.raw"
      fi
    done <<EOF
$list
EOF
    awk -F'\t' -v s="$s" '$1 == s && $2 == "-" { print $3 }' "$edits" >> "$minus.raw"
    awk -F'\t' -v s="$s" '$1 == s && $2 == "+" { print $3 }' "$edits" | LC_ALL=C sort > "$plus"
    LC_ALL=C sort "$old.raw" > "$old"
    LC_ALL=C sort "$minus.raw" > "$minus"
    LC_ALL=C comm -13 "$old" "$minus" | while IFS= read -r line; do echo "FAIL: $s: edits: a line to take out is not in the old text: $line"; done
    { LC_ALL=C comm -23 "$old" "$minus"; cat "$plus"; } | LC_ALL=C sort > "$exp"
    : > "$act.raw"; k=0
    for p in "$root/skills/$s"/*.md; do
      [ -f "$p" ] || continue
      k=$((k + 1))
      nonblank < "$p" >> "$act.raw"
    done
    LC_ALL=C sort "$act.raw" > "$act"
    n=$(wc -l < "$act" | tr -d ' ')
    echo "moved: $s: $n lines in $k files"
    LC_ALL=C comm -23 "$exp" "$act" | while IFS= read -r line; do echo "FAIL: $s: lost: $line"; done
    LC_ALL=C comm -13 "$exp" "$act" | while IFS= read -r line; do echo "FAIL: $s: added or doubled: $line"; done
    # what moves, word for word
    while IFS='|' read -r f h; do
      [ -n "$f" ] || continue
      if [ -f "$root/skills/shared/$f" ]; then
        bash "$here/tests/shared-step.sh" "$root/skills/shared/$f" "$role" 2> "$w/err" | norm | tr ' ' '\n' | grep -v '^$' > "$w/new.words" || true
        if [ -s "$w/err" ]; then echo "FAIL: skills/shared/$f as $role: $(tr '\n' ' ' < "$w/err")"; continue; fi
      else
        echo "FAIL: skills/shared/$f as $role: does not exist"; continue
      fi
      if [ "$f" = extra-round.md ]; then
        git -C "$root" show "$commit:skills/$s/extra-round.md" 2>/dev/null > "$w/old.text" || : > "$w/old.text"
      else
        section_of "$h" < "$w/$s.core" | { if [ "$h" = "Reporting the steps" ]; then grep -v '^|' || true; else cat; fi; } \
          | { if [ "$h" = "The code review" ]; then awk '/^[[:space:]]*\*\*Rare path:\*\*/ { skip = 1 } !skip { print } skip && /does not read it\./ { skip = 0 }'; else cat; fi; } > "$w/old.text"
      fi
      norm < "$w/old.text" | tr ' ' '\n' | grep -v '^$' > "$w/old.words" || true
      n=$(wc -l < "$w/new.words" | tr -d ' ')
      echo "shared: skills/shared/$f as $role: $n words"
      first=$(firstdiff "$w/new.words" "$w/old.words")
      if [ -n "$first" ]; then
        echo "FAIL: skills/shared/$f as $role differs from \"$h\" of skills/$s at word $first: $(sed -n "${first},$((first + 9))p" "$w/new.words" | tr '\n' ' ')| $(sed -n "${first},$((first + 9))p" "$w/old.words" | tr '\n' ' ')"
      fi
    done <<EOF
$list
EOF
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
  if [ -z "$commit" ] || [ -z "$edits" ]; then echo "usage: test-shared-steps.sh --moved-from <commit> --edits <file> [<root>]" >&2; exit 2; fi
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

# ---- the shared files and the sentences of the root -----------------------------------------------------------------
echo "== each shared step is one file with the role as its only variable, and each skill names it"
base=$(structure "$root")
if [ -n "$base" ]; then printf '%s\n' "$base"; bad=1; fi

# ---- break cases on copies -------------------------------------------------------------------------------------------
echo "== each break is found"
n=0
check_break() { # check_break <label> <expected text of a FAIL line>...: the copy is in $copy, edited by the caller
  local label=$1 out e; shift
  out=$(structure "$copy")
  for e in "$@"; do
    case "$base" in *"$e"*) continue ;; esac  # the root fails that way itself: shown above
    case "$out" in *"$e"*) ;; *) fail "break case '$label': no line with: $e" ;; esac
  done
}
new_copy() { n=$((n + 1)); copy=$tmp/copy$n; mkdir -p "$copy"; cp -R "$root/skills" "$copy/skills"; }
# insert_before_next_heading <file> <heading line> <text file>: the text goes at the end of the section
insert_at_end() {
  awk -v h="$2" -v tf="$3" '
    function put(   l) { while ((getline l < tf) > 0) print l; close(tf) }
    $0 == h { on = 1; print; next }
    on && /^## / { put(); print ""; on = 0 }
    { print }
    END { if (on) put() }' "$1" > "$1.new" && mv "$1.new" "$1"
}

# a shared file removed (1)
new_copy
rm -f "$copy/skills/shared/testers-files.md"
check_break "a shared file removed" 'FAIL: skills/shared/testers-files.md: does not exist'

# a new file in skills/shared (2)
new_copy
mkdir -p "$copy/skills/shared"
printf '## An orphan\n' > "$copy/skills/shared/orphan.md"
check_break "an orphan" 'FAIL: skills/shared/orphan.md is no shared file of decision 1 (iteration 112)'

# an unclosed alternative (3)
new_copy
if [ -f "$copy/skills/shared/code-review.md" ]; then
  printf '\n[[implementer: x\n' >> "$copy/skills/shared/code-review.md"
  ln=$(grep -nF '[[implementer: x' "$copy/skills/shared/code-review.md" | tail -1 | cut -d: -f1)
else
  ln=0
fi
check_break "an unclosed alternative" "FAIL: skills/shared/code-review.md: line $ln: "

# a role named outside an alternative (3)
new_copy
if [ -f "$copy/skills/shared/tester.md" ]; then
  printf '\nThe fixer writes it.\n' >> "$copy/skills/shared/tester.md"
  ln=$(grep -nF 'The fixer writes it.' "$copy/skills/shared/tester.md" | tail -1 | cut -d: -f1)
else
  ln=0
fi
check_break "a role named outside an alternative" "FAIL: skills/shared/tester.md: line $ln: "

# the sentence of "The tester" removed from /fix (4b)
new_copy
awk '
  /^\*\*Shared step:\*\* read `\$\{CLAUDE_PLUGIN_ROOT\}\/skills\/shared\/tester\.md`/ { skip = 1 }
  skip { if ($0 ~ /\.$/) skip = 0; next }
  { print }' "$copy/skills/fix/SKILL.md" > "$copy/x" && mv "$copy/x" "$copy/skills/fix/SKILL.md"
check_break "a Shared step sentence removed" 'FAIL: skills/fix/SKILL.md: "## The tester" does not begin with the Shared step sentence for skills/shared/tester.md'

# a line added under "The tester's files" of /next (4c)
new_copy
printf 'Count the agents first.\n' > "$tmp/added.txt"
insert_at_end "$copy/skills/next/SKILL.md" "## The tester's files" "$tmp/added.txt"
check_break "a line under a shared heading" 'FAIL: skills/next/SKILL.md: "## The tester'"'"'s files" holds more than its Shared step sentence: Count the agents first.'

# the role of the paragraph of /fix changed (4a)
new_copy
sed -E 's/read `<producer>` as `fixer`/read `<producer>` as `implementer`/; s/only the text after `fixer: `/only the text after `implementer: `/' \
  "$copy/skills/fix/SKILL.md" > "$copy/x" && mv "$copy/x" "$copy/skills/fix/SKILL.md"
check_break "the role of the paragraph" 'FAIL: skills/fix/SKILL.md lacks the Shared steps paragraph of its role'

# a Shared step sentence in /spec (5)
new_copy
printf '\n%s\n' "$(sentence_of reporting.md)" >> "$copy/skills/spec/SKILL.md"
check_break "a sentence in another skill" "FAIL: skills/spec/SKILL.md has a Shared step sentence that decision 4 does not place: **Shared step:** read $BT$VAR/skills/shared/reporting.md"

# rule 1 of "The tester's files" written in the /next core (6): built from the shared file, so it cannot go stale
new_copy
: > "$tmp/added.txt"
if [ -f "$copy/skills/shared/testers-files.md" ]; then
  bash "$here/tests/shared-step.sh" "$copy/skills/shared/testers-files.md" implementer 2>/dev/null \
    | awk '/^1\. / { on = 1 } /^2\. / { on = 0 } on { print }' > "$tmp/added.txt"
fi
if [ -s "$tmp/added.txt" ]; then
  insert_at_end "$copy/skills/next/SKILL.md" '## The implementer' "$tmp/added.txt"
  check_break "a rule of a shared step in a core" 'FAIL: skills/next/SKILL.md writes again a sentence of skills/shared/testers-files.md: "'
else
  fail "break case 'a rule of a shared step in a core': rule 1 of skills/shared/testers-files.md is not there to copy"
fi

# a sentence of the code review written in skills/fix/batch.md (6)
new_copy
: > "$tmp/added.txt"
if [ -f "$copy/skills/shared/code-review.md" ]; then
  bash "$here/tests/shared-step.sh" "$copy/skills/shared/code-review.md" fixer 2>/dev/null | norm \
    | awk '{ p = index($0, "These diffs are given in full"); if (p) { r = substr($0, p); e = index(r, ". "); print (e ? substr(r, 1, e) : r) } }' > "$tmp/added.txt"
fi
if [ -s "$tmp/added.txt" ]; then
  printf '\n' >> "$copy/skills/fix/batch.md"
  cat "$tmp/added.txt" >> "$copy/skills/fix/batch.md"
  check_break "a sentence of a shared step in a reference file" 'FAIL: skills/fix/batch.md writes again a sentence of skills/shared/code-review.md: "'
else
  fail "break case 'a sentence of a shared step in a reference file': the sentence \"These diffs are given in full\" is not in skills/shared/code-review.md"
fi

# ---- the move proof on a temporary git repository -------------------------------------------------------------------
echo "== the proof of a move catches a lost line and a changed word"
repo=$tmp/repo
mkdir -p "$repo/skills/next" "$repo/skills/fix" "$repo/skills/shared"
git -C "$repo" init -q . 2>/dev/null
gc() { git -C "$repo" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false "$@"; }
printf '# Next\n\n## One\none line\n\n## The tester\nThe implementer writes tests for the spec.\nUse the criteria to decide.\n\n## Three\nthird\nlast' > "$repo/skills/next/SKILL.md"
printf '# Fix\n\n## One\nfix one\n\n## The tester\nThe fixer writes tests for the bug report.\nUse the bug report to decide.\n\n## Three\nfix three\n' > "$repo/skills/fix/SKILL.md"
gc add -A >/dev/null 2>&1
gc commit -q -m base >/dev/null 2>&1
old=$(git -C "$repo" rev-parse HEAD 2>/dev/null)
sentence='**Shared step:** read x.'
printf 'next\t+\t%s\nfix\t+\t%s\n' "$sentence" "$sentence" > "$tmp/edits.txt"
mkmove() { # the moved state in the working tree of the repository
  printf '# Next\n\n## One\none line\n\n## The tester\n%s\n\n## Three\nthird\nlast' "$sentence" > "$repo/skills/next/SKILL.md"
  printf '# Fix\n\n## One\nfix one\n\n## The tester\n%s\n\n## Three\nfix three\n' "$sentence" > "$repo/skills/fix/SKILL.md"
  printf '## The tester\nThe <producer> writes tests for [[implementer: the spec || fixer: the bug report]].\nUse the [[implementer: criteria || fixer: bug report]] to decide.\n' > "$repo/skills/shared/tester.md"
}
export SHARED_STEPS_LIST='tester.md|The tester'
mkmove
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'MOVE OK'*) ;; *) fail "the move proof does not print MOVE OK on a correct move: $out" ;; esac
case "$out" in *'moved: next: '*' lines in 1 files'*) ;; *) fail "the move proof does not print 'moved: next: <n> lines in 1 files': $out" ;; esac
case "$out" in *'shared: skills/shared/tester.md as fixer: '*' words'*) ;; *) fail "the move proof does not print 'shared: skills/shared/tester.md as fixer: <n> words': $out" ;; esac
mkmove
printf '# Next\n\n## One\none line\n\n## The tester\n%s\n\n## Three\nlast' "$sentence" > "$repo/skills/next/SKILL.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: next: lost: third'*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'lost:' for a dropped line of a core: $out" ;; esac
mkmove
printf '# Next\n\n## One\none line\none line\n\n## The tester\n%s\n\n## Three\nthird\nlast' "$sentence" > "$repo/skills/next/SKILL.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: next: added or doubled: one line'*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'added or doubled:' for a doubled line: $out" ;; esac
mkmove
printf '## The tester\nThe <producer> writes tests for [[implementer: the specs || fixer: the bug report]].\nUse the [[implementer: criteria || fixer: bug report]] to decide.\n' > "$repo/skills/shared/tester.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: skills/shared/tester.md as implementer differs from "The tester" of skills/next at word '*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'differs' for a changed word of an alternative: $out" ;; esac
out=$(bash "$here/tests/test-shared-steps.sh" --moved-from 0000000000000000000000000000000000000000 --edits "$tmp/edits.txt" "$repo" 2>&1); rc=$?
[ "$rc" = 2 ] || fail "the move proof exits $rc, not 2, for a commit that is not in the clone"
unset SHARED_STEPS_LIST

# ---- the helper ------------------------------------------------------------------------------------------------------
echo "== the helper applies a role"
printf '## T\nThe <producer> writes [[implementer: the spec || fixer: the bug report]] and\n[[implementer: || fixer: a regression]] test.\n' > "$tmp/h.md"
out=$(bash "$here/tests/shared-step.sh" "$tmp/h.md" implementer 2>&1); rc=$?
[ "$rc" = 0 ] && [ "$out" = "## T
The implementer writes the spec and
 test." ] || fail "tests/shared-step.sh does not apply the role implementer (exit $rc): $out"
out=$(bash "$here/tests/shared-step.sh" "$tmp/h.md" fixer 2>&1); rc=$?
[ "$rc" = 0 ] && [ "$out" = "## T
The fixer writes the bug report and
a regression test." ] || fail "tests/shared-step.sh does not apply the role fixer (exit $rc): $out"
bash "$here/tests/shared-step.sh" "$tmp/h.md" reviewer >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] || fail "tests/shared-step.sh exits $rc, not 2, for another role"
printf 'a [[implementer: b\n' > "$tmp/h2.md"
bash "$here/tests/shared-step.sh" "$tmp/h2.md" fixer >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] || fail "tests/shared-step.sh exits $rc, not 2, for an unclosed alternative"

if [ "$bad" = 0 ]; then echo "SHARED STEPS OK"; exit 0; fi
echo "SHARED STEPS FAILED"
exit 1
