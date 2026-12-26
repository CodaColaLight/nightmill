#!/usr/bin/env bash
# Tests for #146 (iteration 91): a rebase conflict outside the changelog aborts the rebase, pushes the branch as it
# was, opens a draft pull request that withholds auto-merge, comments the files and labels the issue blocked. A text
# test: it checks commands and the lines another step parses, not the prose around them. Text is joined (newlines to
# spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
W=skills/workflow/ci.md
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
I=skills/init/SKILL.md
R=README.md

bad() { echo "FAIL: $1"; fail=1; }

join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

offset() {
  local t=$1 s=$2 head
  case "$t" in *"$s"*) ;; *) return 0 ;; esac
  head=${t%%"$s"*}
  printf '%s' "${#head}"
}

before() {
  local label=$1 t=$2 a=$3 b=$4 oa ob
  oa=$(offset "$t" "$a"); ob=$(offset "$t" "$b")
  [ -n "$oa" ] || { bad "$label: missing: $a"; return; }
  [ -n "$ob" ] || { bad "$label: missing: $b"; return; }
  [ "$oa" -lt "$ob" ] || bad "$label: '$a' is not before '$b'"
}

# iteration 120 (#547, decision 9): a line that left the skill is a record of scripts/lib/lines.txt; the skill names its key
rec() { bash scripts/line.sh --list 2> /dev/null | awk -F'\t' -v k="$1" '$1 == k { print $2 }'; }
has() {
  local label=$1 t=$2 s=$3
  case "$t" in *"$s"*) ;; *) bad "$label: missing: $s" ;; esac
}
lacks() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: section is empty"; return; }
  case "$t" in *"$s"*) bad "$label: has: $s" ;; esac
}

# region <file> <start-prefix> <end-prefix>: lines from the first start line to the line before the next end line
region() {
  local file=$1 start=$2 end=$3 on=0 out='' line
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$on" = 0 ]; then
      case "$line" in "$start"*) on=1 ;; esac
    else
      case "$line" in "$end"*) break ;; esac
    fi
    [ "$on" = 1 ] && out+="$line"$'\n'
  done < "$file"
  printf '%s' "$out"
}

rule_raw=$(region "$W" '**A rebase conflict.**' '**Watching the checks.**')
rule=$(join "$rule_raw")
ci=$(join "$(region "$W" '## CI and merging' '**Watching the checks.**')")

# next step 5: from '## 2. Implement the approved story', the first '5. ' line to the line before the first '6. ' line
s5=''
on=0 inreg=0
if [ -f "$N" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '## 2. Implement the approved story') inreg=1; continue ;;
    esac
    [ "$inreg" = 1 ] || continue
    if [ "$on" = 0 ]; then
      case "$line" in '5. '*) on=1 ;; esac
    else
      case "$line" in '6. '*) break ;; esac
    fi
    [ "$on" = 1 ] && s5+="$line"$'\n'
  done < "$N"
fi
s5=$(join "$s5")
f6=$(join "$(region "$F" '6. **Push, then open a PR.**' '7. ')")
# iteration 110 (#537): row N1 of "Resuming a story" is in skills/next/resume.md
n1=''
if [ -f skills/next/resume.md ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in '| N1 |'*) n1=$(join "$line"); break ;; esac
  done < skills/next/resume.md
fi

echo "== rule order"
before "rule order 1" "$rule" 'diff --name-only --diff-filter=U' 'rebase --abort'
before "rule order 2" "$rule" 'rebase --abort' 'push -u origin <branch>'
before "rule order 3" "$rule" 'push -u origin <branch>' 'gh pr create --draft'

echo "== next names the rule"
has "next" "$s5" '**A rebase conflict**'
has "next" "$s5" 'git -C <slot path> rebase --abort'
has "next changelog rule stays" "$s5" 'add <iterations.changelog>'

echo "== fix names the rule"
has "fix" "$f6" '**A rebase conflict**'
has "fix" "$f6" 'git -C <slot path> rebase --abort'
lacks "fix" "$f6" 'add <the files>'

echo "== abort allowed"
init=$(join "$(cat "$I")"); readme=$(join "$(cat "$R")")
has "init" "$init" 'Bash(git rebase --abort)'
has "init" "$init" 'Bash(git -C <S> rebase --abort)'
has "init" "$init" '37 + 20 × worktrees.slots'
has "readme" "$readme" '37 + 20 × worktrees.slots'
lacks "init" "$init" '36 + 20 × worktrees.slots'
lacks "readme" "$readme" '36 + 20 × worktrees.slots'
lacks "init" "$init" '35 + 20 × worktrees.slots'
lacks "readme" "$readme" '35 + 20 × worktrees.slots'
lacks "init" "$init" '34 + 20 × worktrees.slots'
lacks "readme" "$readme" '34 + 20 × worktrees.slots'
lacks "init" "$init" '33 + 20 × worktrees.slots'
lacks "readme" "$readme" '33 + 20 × worktrees.slots'
lacks "init" "$init" '31 + 25 × worktrees.slots'
lacks "readme" "$readme" '31 + 25 × worktrees.slots'
lacks "init" "$init" '30 + 25 × worktrees.slots'
lacks "init" "$init" '29 + 25 × worktrees.slots'
lacks "init" "$init" '26 + 25 × worktrees.slots'
lacks "readme" "$readme" '26 + 25 × worktrees.slots'
case "$readme" in *'22 + 22 × worktrees.slots'*) bad "readme still has 22 + 22 × worktrees.slots" ;; esac

echo "== comment and label"
has "comment" "$rule" 'line.sh workflow.rebase-conflict-comment'
has "comment record" "$(rec workflow.rebase-conflict-comment)" 'Stopped by a rebase conflict: rebasing {branch} on origin/{base} conflicts in {files}.'
has "comment" "$rule" 'gh issue comment <issue> --body-file -'
has "label" "$rule" 'gh issue edit <issue> --add-label blocked'
before "comment before label" "$rule" 'gh issue comment <issue> --body-file -' 'gh issue edit <issue> --add-label blocked'

echo "== auto-merge withheld"
has "withheld" "$rule" 'line.sh workflow.rebase-conflict-draft'
has "withheld record" "$(rec workflow.rebase-conflict-draft)" 'Auto-merge is not enabled: rebasing {branch} on origin/{base} conflicts in {files};'
has "withheld" "$rule" 'No auto-merge step runs for the draft'
if [ -z "$rule_raw" ]; then
  bad "no gh pr merge: the rule section is empty"
else
  while IFS= read -r line; do
    case "$line" in *"gh pr merge"*) bad "the rule instructs gh pr merge: $line" ;; esac
  done <<< "$rule_raw"
fi
has "ci list" "$ci" 'is a draft after a rebase conflict'
has "N1 rule stays" "$n1" 'does not have `Auto-merge is not enabled`'

if [ "$fail" = 0 ]; then echo OK; else exit 1; fi
