#!/usr/bin/env bash
# tests/test-spec-review-meaning.sh - the documents say the same about Spec review (iteration 155, #275;
# docs/specs/iteration-155-spec-review-landed.md, decisions 1, 10 and 11, "Tests"). Spec review means: the spec pull
# request is merged into the base branch and its checks passed. The README, the workflow skill, the spec skill, the
# companion's page and decision record 0014 carry that phrase; none of the old meanings is left in them or in the two
# further files of the spec skill; the workflow skill's "The approval" and "Approved by rule" paragraphs name it and
# the skill of /next calls approval.sh --landed. Grep only, no gh.
#   tests/test-spec-review-meaning.sh [<root>]   # root: the checkout to read (default: this one)
# The break cases at the end run the checks on a copy of those files with one thing changed; they must fail and name
# the file. Text is joined (newlines to spaces, runs of spaces made one, a Python string split across lines made one).
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
root=${1:-$here}
phrase='spec pull request is merged into the base branch and its checks passed'
files="README.md skills/workflow/SKILL.md skills/spec/SKILL.md skills/spec/resume.md skills/spec/extra-round.md skills/next/SKILL.md companion/page.py docs/decisions/0014-spec-review-means-the-spec-landed.md docs/decisions/0007-approved-is-read-from-the-board-status-change.md"

# joined <file>: the text of the file on one line
joined() { tr '\n' ' ' < "$1" | sed -E -e 's/" *"//g' -e "s/' *'//g" -e 's/ +/ /g'; }

# checks <root>: every check; the FAIL lines go to standard output, the number of them is the exit code (capped)
checks() {
  local r=$1 f t l p n=0 old
  bad() { echo "FAIL: $1"; n=$((n + 1)); }
  # 1. the phrase in five files; in the table row of Spec review of the README and the workflow skill
  for f in README.md skills/workflow/SKILL.md skills/spec/SKILL.md companion/page.py docs/decisions/0014-spec-review-means-the-spec-landed.md; do
    if [ ! -f "$r/$f" ]; then bad "$f does not exist"; continue; fi
    t=$(joined "$r/$f")
    case "$t" in *"$phrase"*) ;; *) bad "$f: missing: $phrase" ;; esac
  done
  for f in README.md skills/workflow/SKILL.md; do
    [ -f "$r/$f" ] || continue
    l=$(grep -F '| Spec review |' "$r/$f" | head -n 1)
    case "$l" in *"$phrase"*) ;; *) bad "$f: the table row that starts '| Spec review |' lacks: $phrase" ;; esac
  done
  # 2. no old meaning, in those files and in the two further files of the spec skill
  for f in README.md skills/workflow/SKILL.md skills/spec/SKILL.md skills/spec/resume.md skills/spec/extra-round.md companion/page.py docs/decisions/0014-spec-review-means-the-spec-landed.md; do
    [ -f "$r/$f" ] || continue
    t=$(joined "$r/$f")
    for old in 'merged as a docs PR' 'when the spec PR is open' 'The spec is written and merged' 'stays Spec review' 'still goes to Spec review'; do
      case "$t" in *"$old"*) bad "$f: still says: $old" ;; esac
    done
  done
  # 3. the paragraphs of the workflow skill and the call of /next
  if [ -f "$r/skills/workflow/SKILL.md" ]; then
    for p in '**The approval.**' '**Approved by rule.**'; do
      t=$(awk -v s="$p" 'index($0, s) == 1 { on = 1 } on && $0 == "" { exit } on { print }' "$r/skills/workflow/SKILL.md" | tr '\n' ' ' | sed -E 's/ +/ /g')
      case "$t" in "") bad "skills/workflow/SKILL.md: no paragraph starts $p" ;; *"$phrase"*) ;; *) bad "skills/workflow/SKILL.md: the paragraph $p lacks: $phrase" ;; esac
    done
  fi
  if [ -f "$r/skills/next/SKILL.md" ]; then
    t=$(joined "$r/skills/next/SKILL.md")
    case "$t" in *'approval.sh --issue <n> --landed'*) ;; *) bad "skills/next/SKILL.md: missing: approval.sh --issue <n> --landed" ;; esac
  fi
  # 5. the decision record
  f=docs/decisions/0014-spec-review-means-the-spec-landed.md
  if [ -f "$r/$f" ]; then
    for l in 'Date:' 'Status:' 'Amends:'; do
      grep -q "^$l" "$r/$f" || bad "$f: no line starts $l"
    done
    grep -q '0007' "$r/$f" || bad "$f: does not name 0007"
    grep -q '^Status:.*amended by 0014' "$r/docs/decisions/0007-approved-is-read-from-the-board-status-change.md" 2> /dev/null \
      || bad "docs/decisions/0007-approved-is-read-from-the-board-status-change.md: the Status line does not say it is amended by 0014"
  fi
  return "$n"
}

out=$(checks "$root")
rc=$?
if [ -n "$out" ]; then printf '%s\n' "$out"; fi
[ "$rc" = 0 ] || { echo "test-spec-review-meaning: FAIL ($rc checks)"; exit 1; }

# the break cases only run on the checkout itself, once it is right
[ "$root" = "$here" ] || { echo "test-spec-review-meaning: ok"; exit 0; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-spec-review-meaning.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
real=0
# broke <label> <file> <sed script>: a copy of the files with one change; this script on it must fail and name the file
broke() {
  local label=$1 file=$2 how=$3 d="$tmp/$1" f got
  for f in $files; do mkdir -p "$d/$(dirname "$f")"; cp "$here/$f" "$d/$f"; done
  sed -E "$how" "$d/$file" > "$d/new" && mv "$d/new" "$d/$file"
  if cmp -s "$here/$file" "$d/$file"; then echo "FAIL: break case $label: the change did not apply"; real=1; return; fi
  got=$(bash "$here/tests/test-spec-review-meaning.sh" "$d" 2>&1)
  case "$got" in
    *"FAIL: $file"*) ;;
    *) echo "FAIL: break case $label: the test did not fail naming $file: [$got]"; real=1 ;;
  esac
}
broke readme-row README.md '/^\| Spec review \|/ s/spec pull request is merged into the base branch and its checks passed/spec is merged as a docs PR/'
broke workflow-row skills/workflow/SKILL.md '/^\| Spec review \|/ s/its checks passed/it is open/'
broke spec-skill skills/spec/SKILL.md 's/spec pull request is merged into the base branch and its checks passed/spec pull request is open/g'
broke page companion/page.py 's/spec pull request is merged into the base branch and its checks passed/spec pull request is open/g'
broke record docs/decisions/0014-spec-review-means-the-spec-landed.md 's/spec pull request is merged into the base branch and its checks passed/spec is written/g'
broke resume-old-words skills/spec/resume.md '$ s/$/ The status stays Spec review./'
broke next-without-landed skills/next/SKILL.md 's/--landed/--by-rule/g'
[ "$real" = 0 ] || exit 1
echo "test-spec-review-meaning: ok"
