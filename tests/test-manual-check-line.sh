#!/usr/bin/env bash
# Tests for #147 (iteration 87): a manual check the session cannot perform is reported as not done, with the
# maintainer's merge command when nothing else withholds auto-merge. A text test of the three skills: it checks the
# fixed lines and key words the spec names. Text is joined (newlines to spaces, runs of spaces made one) and matched
# with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
WD=skills/workflow/done.md
WC=skills/workflow/ci.md

bad() { echo "FAIL: $1"; fail=1; }

join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

# steps <file> <region start line or ''> <wanted steps, e.g. "4 6 7">: sets s_<n> variables
steps() {
  local file=$1 start=$2 want=$3 line in_region=0 cur=0 n acc
  [ -z "$start" ] && in_region=1
  for n in $want; do printf -v "s_$n" '%s' ''; done
  while IFS= read -r line || [ -n "$line" ]; do
    if [ -n "$start" ] && [ "$line" = "$start" ]; then in_region=1; continue; fi
    [ "$line" = '## Reporting the steps' ] && in_region=0
    [ "$in_region" = 1 ] || continue
    case "$line" in
      [0-9]'. '*) n=${line%%.*}; [ "$n" -eq $((cur + 1)) ] && cur=$n ;;
    esac
    case " $want " in
      *" $cur "*) acc="s_$cur"; printf -v "$acc" '%s' "${!acc}$line"$'\n' ;;
    esac
  done < "$file"
  for n in $want; do acc="s_$n"; printf -v "$acc" '%s' "$(join "${!acc}")"; done
}

section() {
  local file=$1 head=$2 line on=0 out=''
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$on" = 1 ]; then case "$line" in '## '*) break ;; esac; fi
    [ "$line" = "$head" ] && on=1
    [ "$on" = 1 ] && out+="$line"$'\n'
  done < "$file"
  join "$out"
}

steps "$N" '## 2. Implement the approved story' '4 6 7'
# shellcheck disable=SC2154 # s_<n> are set by steps() through printf -v
n4=$s_4 n6=$s_6 n7=$s_7
steps "$F" '' '5 6'
# shellcheck disable=SC2154 # s_<n> are set by steps() through printf -v
f5=$s_5 f6=$s_6
dod=$(section "$WD" '## Definition of done')
ci=$(section "$WC" '## CI and merging')

[ -n "$n4" ] || bad "/next step 4 not found"
[ -n "$n6" ] || bad "/next step 6 not found"
[ -n "$n7" ] || bad "/next step 7 not found"
[ -n "$f5" ] || bad "/fix step 5 not found"
[ -n "$f6" ] || bad "/fix step 6 not found"
[ -n "$dod" ] || bad "workflow Definition of done not found"
[ -n "$ci" ] || bad "workflow CI and merging not found"

# has <label> <text> <string>
has() { case "$2" in *"$3"*) ;; *) bad "$1: missing: $3" ;; esac; }
hasnot() { case "$2" in *"$3"*) bad "$1: must not contain: $3" ;; esac; }

NOTDONE='Manual check: not done: '
AUTO='Auto-merge is not enabled: the manual check is not done (see How verified).'
MERGE='Merge after the manual check: gh pr merge <branch> <git.mergeFlags>'
WRONG='Merge after the manual check: gh pr merge <pr>'

echo "== next not done line"
has "next step 6" "$n6" "$NOTDONE"
has "next step 4" "$n4" 'Definition of done'

# iteration 120 (#547, decision 9): the withheld line is built by scripts/pr-body.sh (scripts/lib/prbody.awk), so the skill
# does not need to quote it: the script holds the line and the skill names the call that builds it
echo "== the withheld line is the script's"
has "scripts/lib/prbody.awk" "$(join "$(cat scripts/lib/prbody.awk)")" "$AUTO"
has "next step 7" "$n7" 'scripts/pr-body.sh'

echo "== fix not done line"
has "fix step 6" "$f6" "$NOTDONE"
has "fix step 6" "$f6" 'scripts/pr-body.sh'
has "fix step 5" "$f5" 'Definition of done'

echo "== workflow rule"
has "Definition of done" "$dod" 'Manual check: not done'
has "CI and merging" "$ci" 'Manual check: not done: <why>'

echo "== merge command"
has "next step 6" "$n6" "$MERGE"
has "fix step 6" "$f6" "$MERGE"
has "CI and merging" "$ci" "$MERGE"
hasnot "next step 6" "$n6" "$WRONG"
hasnot "fix step 6" "$f6" "$WRONG"
hasnot "CI and merging" "$ci" "$WRONG"

echo "== merge line only reason"
for p in "next step 6|$n6" "fix step 6|$f6" "CI and merging|$ci"; do
  has "${p%%|*}" "${p#*|}" 'only reason auto-merge is withheld'
  has "${p%%|*}" "${p#*|}" 'the maintainer asked to review it'
done

echo "== request sources"
has "next step 6" "$n6" "this run's prompt"
has "next step 6" "$n6" "comments of the maintainer's login"
has "fix step 6" "$f6" "this run's prompt only"
has "CI and merging" "$ci" "this run's prompt"

echo "== no manualCheckCommand"
for f in schema/nightmill.schema.json templates/nightmill.example.json README.md "$N" "$F" skills/workflow/*.md; do
  [ -f "$f" ] || { bad "no manualCheckCommand: $f missing"; continue; }
  hasnot "$f" "$(join "$(cat "$f")")" 'manualCheckCommand'
done

if [ "$fail" = 0 ]; then echo OK; exit 0; fi
exit 1
