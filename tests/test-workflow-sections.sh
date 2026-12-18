#!/usr/bin/env bash
# tests/test-workflow-sections.sh - story #538 (iteration 111): the workflow skill keeps the status flow, the hard rules
# and what lives where, and each other section is a file beside it; an index in SKILL.md names each file; every skill
# that cites a section names its file in a **Workflow sections** paragraph, and every cited section exists.
#
#   bash tests/test-workflow-sections.sh [<root>]
#       the structure checks of decision 7 on <root> (default: the repository), then the same checks on throwaway
#       copies with one break each, and the move proof on a temporary git repository.
#   bash tests/test-workflow-sections.sh --moved-from <commit> --edits <file> [<root>]
#       the proof of decision 6: for the eleven skills that change, the non-blank lines of every skills/<s>/*.md at
#       <commit>, minus the '-' lines and plus the '+' lines of <s> in <file> (one per line as
#       <skill><TAB><-|+><TAB><line>), are the non-blank lines of skills/<s>/*.md of <root>, each counted with its
#       repetitions. Prints MOVE OK or MOVE FAILED (exit 0 or 1); a commit not in the clone exits 2.
#
# Text is joined (newlines to spaces, runs of spaces made one) before a sentence is read. Line lists are compared with
# LC_ALL=C sort and comm. Runs in bash 3.2: no associative array, no mapfile or readarray, no ${x,,} or ${x^^}.
# A heading in a FAIL line is written without its "## ".
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# the nine section files of decision 1: file|heading (the first line of the file without "## "), in the order of the index
LIST='stories-and-bugs.md|Stories and bugs
picking.md|Picking an issue
done.md|Definition of done
verify.md|Verify before every commit
roles.md|Agent roles and models
findings.md|Findings and fix rounds
asking.md|Asking the maintainer
parallel.md|Parallel work
ci.md|CI and merging'
KEPT='What lives where|The status flow (fixed)|The section files|Hard rules'
MOVESKILLS='workflow next fix spec bug story retro triage check control init'
BT='`'
VAR='${CLAUDE_PLUGIN_ROOT}'
WF=skills/workflow
PARA='**Workflow sections.** The rules this skill cites from the `workflow` skill are in its section files. Read each with the Read tool once per run, at the point named here and not earlier; a run that never reaches a point does not read its file, and a run resumed at a later step reads, before that step, each file whose point lies before it:'

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-workflow-sections.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset NIGHTMILL_CHECK_STEPS

flat() { tr -d '\r' < "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }
files_list() { printf '%s\n' "$LIST" | awk -F'|' '{ print $1 }'; }
heading_of() { printf '%s\n' "$LIST" | awk -F'|' -v f="$1" '$1 == f { print $2 }'; }

# headings_of <file>: the "## " lines outside a code fence (a fence closes with at least as many backticks as it opened)
headings_of() {
  tr -d '\r' < "$1" | awk '
    { s = $0; sub(/^ +/, "", s)
      if (s ~ /^```/) {
        run = 0; while (substr(s, run + 1, 1) == "`") run++
        rest = substr(s, run + 1)
        if (!inf) { inf = 1; flen = run } else if (run >= flen && rest ~ /^ *$/) { inf = 0 }
        next
      }
      if (!inf && $0 ~ /^## /) print }'
}

# opens <file> <name>: a line of the file starts (after spaces and an optional "- " or "<digits>. ") with **<name>** or **<name>.**
# awk reads to the end: an early exit would close the pipe on tr, and with pipefail tr's SIGPIPE on a file larger than
# the pipe buffer would make a found name fail under load
opens() {
  tr -d '\r' < "$1" | N=$2 awk 'f { next } { sub(/^[[:space:]]*(- |[0-9]+\. )?/, ""); n = ENVIRON["N"]
    if (index($0, "**" n "**") == 1 || index($0, "**" n ".**") == 1) f = 1 } END { exit f ? 0 : 1 }'
}

# cites_of <file>: every name the file cites of the workflow skill, one per line (the citation pattern of the spec)
cites_of() {
  flat "$1" \
    | grep -oE "\*\*[^*]+\*\*( (in|of|and) \*\*[^*]+\*\*)*( in the| of the| \(the| \() ?${BT}?workflow${BT} skill|\"[^\"]+\" of the ${BT}workflow${BT} skill" \
    | grep -oE '\*\*[^*]+\*\*|"[^"]+"' | sed -E 's/^\*\*(.*)\*\*$/\1/; s/^"(.*)"$/\1/' || true
}

# index_rows <SKILL.md>: the rows of the table under "## The section files" as file<TAB>section<TAB>names<TAB>text<TAB>row;
# a row that has not four cells gives a line "BAD<TAB><row>"
index_rows() {
  tr -d '\r' < "$1" | awk -F'|' '
    /^## / { in_ix = ($0 == "## The section files"); next }
    in_ix && /^\|/ {
      row = $0
      if (NF != 6) { printf "BAD\t%s\n", row; next }
      for (i = 2; i <= 5; i++) { c[i] = $i; gsub(/^ +| +$/, "", c[i]) }
      if (c[2] == "File" || c[2] ~ /^-+$/) next
      printf "%s\t%s\t%s\t%s\t%s\n", c[2], c[3], c[4], c[5], row
    }'
}

# block_of <SKILL.md>: the lines of the **Workflow sections** paragraph (up to the next blank line)
block_of() {
  tr -d '\r' < "$1" | awk '/^\*\*Workflow sections\.\*\*/ { on = 1 } on && /^[[:space:]]*$/ { on = 0 } on { print }'
}

# structure <root>: the checks of decision 7, one FAIL line each, on stdout
structure() {
  local root=$1 f h p first g s k name want fname row rowfile rowh names rtext n core dir cnt base
  local first_row=$tmp/first_row

  # 1: the nine files, each with its heading and no frontmatter, no !` line, no $ARGUMENTS
  while IFS='|' read -r f h; do
    p=$WF/$f
    if [ ! -f "$root/$p" ]; then echo "FAIL: $p: does not exist"; continue; fi
    first=$(sed -n '1p' "$root/$p" | tr -d '\r')
    [ "$first" = "## $h" ] || echo "FAIL: $p: the first line is not \"## $h\" (it is \"$first\")"
    [ "$first" != '---' ] || echo "FAIL: $p: has a frontmatter"
    if grep -qE '^[[:space:]]*!`' "$root/$p"; then echo "FAIL: $p: has a !\` line"; fi
    if grep -qF '$ARGUMENTS' "$root/$p"; then echo "FAIL: $p: has \$ARGUMENTS"; fi
  done <<EOF
$LIST
EOF

  # 2: a file in skills/workflow that is neither SKILL.md nor listed
  for g in "$root/$WF"/*; do
    [ -e "$g" ] || continue
    f=${g##*/}
    [ "$f" != SKILL.md ] || continue
    case "
$(files_list)
" in *"
$f
"*) ;; *) echo "FAIL: $WF/$f is no section file of decision 1 (iteration 111)" ;; esac
  done

  # 3: the headings of SKILL.md
  core=$WF/SKILL.md
  if [ ! -f "$root/$core" ]; then echo "FAIL: $core does not exist"; return 0; fi
  headings_of "$root/$core" | sed 's/^## //' > "$tmp/skill_headings"
  have=$(awk '{ printf "%s\"%s\"", (NR > 1 ? ", " : ""), $0 }' "$tmp/skill_headings")
  want=$(printf '%s\n' "$KEPT" | awk -F'|' '{ for (i = 1; i <= NF; i++) printf "%s\"%s\"", (i > 1 ? ", " : ""), $i }')
  [ "$have" = "$want" ] || echo "FAIL: $core has the headings $have (not $want)"

  # 4: the index, one row per file, in the list's order, with the file's heading
  index_rows "$root/$core" > "$tmp/rows"
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    case "$row" in BAD"	"*) echo "FAIL: $core: the index has a row that is not of the form | <file> | <heading> | <names or -> | <text> |: ${row#BAD	}" ;; esac
  done < "$tmp/rows"
  : > "$tmp/order"
  while IFS='|' read -r f h; do
    p=$WF/$f
    cnt=$(awk -F'\t' -v p="$p" '$1 == "`'"$VAR"'/" p "`" { n++ } END { print n + 0 }' "$tmp/rows")
    if [ "$cnt" = 0 ]; then echo "FAIL: $core: the index has no row for $p"; continue; fi
    if [ "$cnt" -gt 1 ]; then echo "FAIL: $core: the index names twice $p"; continue; fi
    awk -F'\t' -v p="$p" '$1 == "`'"$VAR"'/" p "`" { print }' "$tmp/rows" > "$first_row"
    IFS=$'\t' read -r rowfile rowh names rtext < "$first_row"
    echo "$f" >> "$tmp/order"
    [ "$rowh" = "$h" ] || echo "FAIL: $core: the index names as \"$rowh\" $p"
    grep -qE '^(-|"[^"]+"(, "[^"]+")*)$' <<<"$names" \
      || echo "FAIL: $core: the index row of $p has names that are not \"a\", \"b\" or -"
    [ -n "$rtext" ] || echo "FAIL: $core: the index row of $p has no text in its last cell"
  done <<EOF
$LIST
EOF
  # rows for files that are not listed, and the order of the rows
  while IFS=$'\t' read -r rowfile rest; do
    [ -n "$rowfile" ] && [ "$rowfile" != BAD ] || continue
    fname=${rowfile#'`'"$VAR/$WF/"}; fname=${fname%'`'}
    case "
$(files_list)
" in *"
$fname
"*) ;; *) echo "FAIL: $core: the index has a row for $rowfile, which is no section file" ;; esac
  done < "$tmp/rows"
  awk -F'\t' '$1 != "BAD" { print $1 }' "$tmp/rows" | sed -e 's#^`.*/skills/workflow/##' -e 's#`$##' \
    | awk 'NR == FNR { want[++nw] = $0; next } { have[++nh] = $0 } END {
        # the listed files that occur, in the order they occur, must be in the list order
        j = 0; for (i = 1; i <= nh; i++) { for (k = 1; k <= nw; k++) if (want[k] == have[i]) { if (k < j) bad = 1; j = k } }
        exit bad ? 1 : 0 }' <(files_list) - \
    || echo "FAIL: $core: the index is not in the order of the files of decision 1"

  # 5: every name of a row opens a paragraph of its file; no name is in two rows
  : > "$tmp/names"
  while IFS=$'\t' read -r rowfile rowh names rtext; do
    [ "$rowfile" != BAD ] || continue
    fname=${rowfile#'`'"$VAR/$WF/"}; fname=${fname%'`'}
    printf '%s\n' "$names" | grep -oE '"[^"]+"' | sed -E 's/^"(.*)"$/\1/' | LC_ALL=C sort -u | while IFS= read -r name; do
      printf '%s\t%s\n' "$name" "$fname"
      if [ -f "$root/$WF/$fname" ] && ! opens "$root/$WF/$fname" "$name"; then
        echo "FAIL: the index names \"$name\" for $WF/$fname, which does not open a paragraph there" >&2
      fi
    done >> "$tmp/names" 2>&1
  done < "$tmp/rows"
  grep -E '^FAIL: ' "$tmp/names" || true
  grep -vE '^FAIL: ' "$tmp/names" > "$tmp/names.ok" || true
  cut -f1 "$tmp/names.ok" | LC_ALL=C sort | uniq -d | while IFS= read -r name; do
    echo "FAIL: the index names \"$name\" in two rows"
  done

  # 6: a heading in two files of skills/workflow
  for g in "$root/$WF"/*.md; do
    [ -f "$g" ] && headings_of "$g" | LC_ALL=C sort -u
  done | LC_ALL=C sort | uniq -c | while read -r k h; do
    [ "$k" -le 1 ] || echo "FAIL: the heading \"${h#"## "}\" is in $k files of $WF"
  done

  # 7: every cited name is a section or a paragraph of the workflow skill
  { sed 's/^## //' "$tmp/skill_headings"; files_list | while IFS= read -r f; do heading_of "$f"; done; } > "$tmp/known_headings"
  cut -f1 "$tmp/names.ok" > "$tmp/known_names"
  for g in "$root"/skills/*/*.md; do
    [ -f "$g" ] || continue
    p=${g#"$root"/}
    case "$p" in "$WF"/*) continue ;; esac
    cites_of "$g" | LC_ALL=C sort -u | while IFS= read -r name; do
      if grep -Fxq -- "$name" "$tmp/known_headings"; then continue; fi
      if grep -Fxq -- "$name" "$tmp/known_names"; then continue; fi
      if opens "$root/$core" "$name"; then continue; fi
      echo "FAIL: $p cites \"$name\" of the workflow skill, which is no section or paragraph of it"
    done
  done

  # 8: a skill that cites a section file names an item for it in its **Workflow sections** paragraph
  for dir in "$root"/skills/*/; do
    s=$(basename "$dir")
    [ "$s" != workflow ] || continue
    [ -f "$dir/SKILL.md" ] || continue  # iteration 112 (#539): a folder of skills/ without SKILL.md (shared) is no skill
    : > "$tmp/cited"
    {
      for g in "$dir"*.md; do
        [ -f "$g" ] || continue
        cites_of "$g"
      done
      # iteration 112 (#539): what the shared files cite counts as cited by /next and by /fix
      case "$s" in
        next|fix) for g in "$root"/skills/shared/*.md; do [ -f "$g" ] || continue; cites_of "$g"; done ;;
      esac
    } | LC_ALL=C sort -u > "$tmp/cited_names"
    while IFS= read -r name; do
      [ -n "$name" ] || continue
      fname=$(printf '%s\n' "$LIST" | awk -F'|' -v h="$name" '$2 == h { print $1; exit }')
      if [ -z "$fname" ]; then fname=$(awk -F'\t' -v n="$name" '$1 == n { print $2; exit }' "$tmp/names.ok"); fi
      [ -n "$fname" ] || continue
      awk -F'\t' -v f="$fname" '$1 == f { found = 1 } END { exit found ? 0 : 1 }' "$tmp/cited" || printf '%s\t%s\n' "$fname" "$name" >> "$tmp/cited"
    done < "$tmp/cited_names"
    # the items of the paragraph
    : > "$tmp/items"
    if [ -f "$dir/SKILL.md" ]; then
      block_of "$dir/SKILL.md" > "$tmp/block"
      if [ -s "$tmp/block" ]; then
        case "$(tr '\n' ' ' < "$tmp/block" | sed -E 's/ +/ /g')" in
          "$PARA"*) grep -E '^[[:space:]]*- `\$\{CLAUDE_PLUGIN_ROOT\}/skills/workflow/[^`]+`' "$tmp/block" \
              | sed -E 's#^[[:space:]]*- `\$\{CLAUDE_PLUGIN_ROOT\}/skills/workflow/([^`]+)`.*#\1#' > "$tmp/items" ;;
        esac
      fi
    fi
    while IFS=$'\t' read -r fname name; do
      [ -n "$fname" ] || continue
      grep -Fxq -- "$fname" "$tmp/items" || echo "FAIL: skills/$s cites \"$name\" ($WF/$fname), but skills/$s/SKILL.md names no item for it"
    done < "$tmp/cited"
  done

  # 9: the items: a listed file, its heading, once per file, in a SKILL.md of a skill
  for g in "$root"/skills/*/*.md; do
    [ -f "$g" ] || continue
    p=${g#"$root"/}
    tr -d '\r' < "$g" | grep -E '^[[:space:]]*- `\$\{CLAUDE_PLUGIN_ROOT\}/skills/workflow/' > "$tmp/item_lines" || true
    [ -s "$tmp/item_lines" ] || continue
    : > "$tmp/item_files"
    while IFS= read -r line; do
      line=${line#"${line%%[![:space:]]*}"}
      rest=${line#*"$VAR/$WF/"}
      f=${rest%%"$BT"*}
      after=${rest#*"$BT"}
      echo "$f" >> "$tmp/item_files"
      case "$p" in
        skills/workflow/*) echo "FAIL: $p: the item for $WF/$f is outside the SKILL.md of a skill"; continue ;;
        skills/*/SKILL.md) ;;
        *) echo "FAIL: $p: the item for $WF/$f is outside the SKILL.md of a skill"; continue ;;
      esac
      h=$(heading_of "$f")
      if [ -z "$h" ]; then echo "FAIL: $p: the item for $WF/$f names a file that is not a section file"; continue; fi
      pre=' ("'; mid='"): before '
      case "$after" in
        "$pre"*"$mid"?*.)
          got=${after#"$pre"}; got=${got%%"$mid"*}
          [ "$got" = "$h" ] || echo "FAIL: $p: the item for $WF/$f names it as \"$got\", not \"$h\"" ;;
        *) echo "FAIL: $p: the item for $WF/$f is not in the form (\"$h\"): before <point>." ;;
      esac
    done < "$tmp/item_lines"
    LC_ALL=C sort "$tmp/item_files" | uniq -d | while IFS= read -r f; do
      echo "FAIL: $p: the item for $WF/$f is in two items of one paragraph"
    done
  done
}

# moved <commit> <edits> <root>: the proof of decision 6; prints its lines
moved() {
  local commit=$1 edits=$2 root=$3 s w f n k old minus plus exp act paths p
  w=$(mktemp -d "$tmp/move.XXXXXX")
  for s in $MOVESKILLS; do
    old=$w/$s.old; minus=$w/$s.minus; plus=$w/$s.plus; exp=$w/$s.exp; act=$w/$s.act
    : > "$old.raw"
    paths=$(git -C "$root" ls-tree --name-only "$commit" "skills/$s/" 2>/dev/null | grep '\.md$' || true)
    for p in $paths; do
      { git -C "$root" show "$commit:$p" | tr -d '\r'; printf '\n'; } | grep -v '^[[:space:]]*$' >> "$old.raw" || true
    done
    LC_ALL=C sort "$old.raw" > "$old"
    awk -F'\t' -v s="$s" '$1 == s && $2 == "-" { print $3 }' "$edits" | tr -d '\r' | LC_ALL=C sort > "$minus"
    awk -F'\t' -v s="$s" '$1 == s && $2 == "+" { print $3 }' "$edits" | tr -d '\r' | LC_ALL=C sort > "$plus"
    LC_ALL=C comm -13 "$old" "$minus" | while IFS= read -r l; do echo "FAIL: $s: edits: a '-' line is not in the old text: $l"; done
    { LC_ALL=C comm -23 "$old" "$minus"; cat "$plus"; } | LC_ALL=C sort > "$exp"
    k=0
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
  if [ -z "$commit" ] || [ -z "$edits" ]; then echo "usage: test-workflow-sections.sh --moved-from <commit> --edits <file> [<root>]" >&2; exit 2; fi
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
echo "== the section files, the index that names them and the paragraphs that say when a run reads them"
base=$(structure "$root")
if [ -n "$base" ]; then printf '%s\n' "$base"; bad=1; fi

# ---- break cases on copies -------------------------------------------------------------------------------------------
echo "== each break of the structure is found"
n=0
# check_break <label> <expected text of a FAIL line>...: the copy is in $copy, edited by the caller
check_break() {
  local label=$1 out e; shift
  out=$(structure "$copy")
  for e in "$@"; do
    case "$base" in *"$e"*) continue ;; esac  # the root fails that way itself: shown above
    case "$out" in *"$e"*) ;; *) fail "break case '$label': no line with: $e" ;; esac
  done
}
new_copy() { n=$((n + 1)); copy=$tmp/copy$n; mkdir -p "$copy"; cp -R "$root/skills" "$copy/skills"; }
# edit <file> <sed expression>: edits a file of the copy in place (portable)
edit() { [ -f "$1" ] || return 0; sed -e "$2" "$1" > "$tmp/edit.x" && mv "$tmp/edit.x" "$1"; }

# a section file removed, with its row (1 and 4)
new_copy
rm -f "$copy/$WF/done.md"
{ grep -vF "$WF/done.md\` |" "$copy/$WF/SKILL.md" || true; } > "$tmp/x" && mv "$tmp/x" "$copy/$WF/SKILL.md"
check_break "a file removed" "FAIL: $WF/done.md: does not exist" "FAIL: $WF/SKILL.md: the index has no row for $WF/done.md"

# a new file in skills/workflow (2)
new_copy
printf '## An orphan\n' > "$copy/$WF/orphan.md"
check_break "an orphan" "FAIL: $WF/orphan.md is no section file of decision 1 (iteration 111)"

# a heading moved back into SKILL.md (3 and 6)
new_copy
printf '\n## Picking an issue\n' >> "$copy/$WF/SKILL.md"
check_break "a heading back in SKILL.md" "FAIL: $WF/SKILL.md has the headings" 'FAIL: the heading "Picking an issue" is in 2 files of skills/workflow'

# the heading of a section file changed, in the file, in its row and in an item (1, 4 and 9)
new_copy
edit "$copy/$WF/verify.md" '1s/.*/## Verify before each commit/'
edit "$copy/$WF/SKILL.md" 's/| Verify before every commit |/| Verify before each commit |/'
edit "$copy/skills/next/SKILL.md" 's/("Verify before every commit")/("Verify before each commit")/'
check_break "a heading changed" \
  "FAIL: $WF/verify.md: the first line is not \"## Verify before every commit\" (it is \"## Verify before each commit\")" \
  "FAIL: $WF/SKILL.md: the index names as \"Verify before each commit\" $WF/verify.md" \
  "FAIL: skills/next/SKILL.md: the item for $WF/verify.md names it as \"Verify before each commit\", not \"Verify before every commit\""

# a name of the index that opens no paragraph (5)
new_copy
edit "$copy/$WF/SKILL.md" 's/"A breach"/"A broach"/'
check_break "a name that opens no paragraph" "FAIL: the index names \"A broach\" for $WF/parallel.md, which does not open a paragraph there"

# a name in two rows (5)
new_copy
edit "$copy/$WF/SKILL.md" 's/"A breach"/"The claim"/'
check_break "a name in two rows" 'FAIL: the index names "The claim" in two rows'

# a citation of a section that does not exist (7)
new_copy
printf '\nThe wait is in **Watching the clocks** in the `workflow` skill.\n' >> "$copy/skills/fix/SKILL.md"
check_break "a cited section that does not exist" 'FAIL: skills/fix/SKILL.md cites "Watching the clocks" of the workflow skill, which is no section or paragraph of it'

# an item removed from a paragraph (8)
new_copy
{ grep -vF "$WF/roles.md\` (" "$copy/skills/spec/SKILL.md" || true; } > "$tmp/x" && mv "$tmp/x" "$copy/skills/spec/SKILL.md"
check_break "an item removed" "($WF/roles.md), but skills/spec/SKILL.md names no item for it"

# the paragraph removed from a skill (8)
new_copy
awk '/^\*\*Workflow sections\.\*\*/ { skip = 1 } skip && /^[[:space:]]*$/ { skip = 0; next } !skip { print }' \
  "$copy/skills/bug/SKILL.md" > "$tmp/x" && mv "$tmp/x" "$copy/skills/bug/SKILL.md"
check_break "the paragraph removed" "($WF/asking.md), but skills/bug/SKILL.md names no item for it"

# an item for a file that does not exist (9)
new_copy
awk '{ print } /^- `\$\{CLAUDE_PLUGIN_ROOT\}\/skills\/workflow\/parallel\.md`/ { print "- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/missing.md` (\"Missing\"): before the first gate call." }' \
  "$copy/skills/check/SKILL.md" > "$tmp/x" && mv "$tmp/x" "$copy/skills/check/SKILL.md"
check_break "an item for a missing file" "FAIL: skills/check/SKILL.md: the item for $WF/missing.md names a file that is not a section file"

# the same file in two items (9)
new_copy
awk '{ print } /^- `\$\{CLAUDE_PLUGIN_ROOT\}\/skills\/workflow\/parallel\.md`/ { print }' "$copy/skills/control/SKILL.md" > "$tmp/x" && mv "$tmp/x" "$copy/skills/control/SKILL.md"
check_break "a file in two items" "FAIL: skills/control/SKILL.md: the item for $WF/parallel.md is in two items of one paragraph"

# an item in a reference file (9)
new_copy
printf '\n- `${CLAUDE_PLUGIN_ROOT}/skills/workflow/ci.md` ("CI and merging"): before step 5.\n' >> "$copy/skills/next/parts.md"
check_break "an item outside a SKILL.md" "FAIL: skills/next/parts.md: the item for $WF/ci.md is outside the SKILL.md of a skill"

# a frontmatter on a section file (1)
new_copy
if [ -f "$copy/$WF/ci.md" ]; then
  { printf -- '---\nname: ci\n---\n'; cat "$copy/$WF/ci.md"; } > "$tmp/x" && mv "$tmp/x" "$copy/$WF/ci.md"
else
  printf -- '---\nname: ci\n---\n' > "$copy/$WF/ci.md"
fi
check_break "a frontmatter" "FAIL: $WF/ci.md: has a frontmatter"

# ---- the move proof on a temporary git repository -------------------------------------------------------------------
echo "== the line-by-line proof of a move catches a lost and a doubled line"
repo=$tmp/repo
mkdir -p "$repo/skills/workflow" "$repo/skills/next"
git -C "$repo" init -q . 2>/dev/null
gc() { git -C "$repo" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false "$@"; }
printf -- '---\ndescription: old\n---\n\n## Keep\nkept line\n\n## Move\nmoved one\nmoved two\nmoved two\n\n## Hard rules\nlast rule' > "$repo/skills/workflow/SKILL.md"
printf '# Next\n\nfirst line\nsecond line' > "$repo/skills/next/SKILL.md"
printf 'cited in **Move** of the `workflow` skill\n' > "$repo/skills/next/parts.md"
gc add -A >/dev/null 2>&1
gc commit -q -m base >/dev/null 2>&1
old=$(git -C "$repo" rev-parse HEAD 2>/dev/null)
printf 'workflow\t-\tdescription: old\nworkflow\t+\tdescription: new\nworkflow\t+\t## The section files\n' > "$tmp/edits.txt"
printf 'next\t+\tthird line\n' >> "$tmp/edits.txt"
mkmove() { # mkmove: the moved state in the repo's working tree
  printf -- '---\ndescription: new\n---\n\n## Keep\nkept line\n\n## The section files\n\n## Hard rules\nlast rule' > "$repo/skills/workflow/SKILL.md"
  printf '## Move\nmoved one\nmoved two\nmoved two\n\n' > "$repo/skills/workflow/move.md"
  printf '# Next\n\nfirst line\nsecond line\nthird line\n' > "$repo/skills/next/SKILL.md"
}
mkmove
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'MOVE OK'*) ;; *) fail "the move proof does not print MOVE OK on a correct move: $out" ;; esac
case "$out" in *'moved: workflow: '*' lines in 2 files'*) ;; *) fail "the move proof does not print 'moved: workflow: <n> lines in 2 files': $out" ;; esac
case "$out" in *'moved: next: '*' lines in 2 files'*) ;; *) fail "the move proof does not print 'moved: next: <n> lines in 2 files': $out" ;; esac
mkmove
printf '## Move\nmoved one\nmoved two\n\n' > "$repo/skills/workflow/move.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: workflow: lost: moved two'*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'lost:' for a dropped line: $out" ;; esac
mkmove
printf '## Move\nmoved one\nmoved two\nmoved two\nmoved one\n\n' > "$repo/skills/workflow/move.md"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *'FAIL: workflow: added or doubled: moved one'*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'added or doubled:' for a doubled line: $out" ;; esac
mkmove
printf 'next\t-\tnot in the old text\n' >> "$tmp/edits.txt"
out=$(run_moved "$old" "$tmp/edits.txt" "$repo")
case "$out" in *"FAIL: next: edits: a '-' line is not in the old text: not in the old text"*'MOVE FAILED'*) ;; *) fail "the move proof does not print 'edits:' for a '-' line that is not in the old text: $out" ;; esac
out=$(bash "$here/tests/test-workflow-sections.sh" --moved-from 0000000000000000000000000000000000000000 --edits "$tmp/edits.txt" "$repo" 2>&1); rc=$?
[ "$rc" = 2 ] || fail "the move proof exits $rc, not 2, for a commit that is not in the clone"

if [ "$bad" = 0 ]; then echo "WORKFLOW SECTIONS OK"; exit 0; fi
echo "WORKFLOW SECTIONS FAILED"
exit 1
