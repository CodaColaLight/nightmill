#!/usr/bin/env bash
# Tests for #176 (iteration 92): an agent claims its issue before it changes anything. A text test: it checks the
# commands, the comment line, the starts of the stop lines and the bold names other text refers to, not the prose.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
W=skills/workflow/picking.md
S=skills/spec/SKILL.md
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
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

has() {
  local label=$1 t=$2 s=$3
  case "$t" in *"$s"*) ;; *) bad "$label: missing: $s" ;; esac
}
lacks() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: section is empty"; return; }
  case "$t" in *"$s"*) bad "$label: has: $s" ;; esac
}
# count_of <label> <text> <string> <n>: the string stands exactly n times
count_of() {
  local label=$1 t=$2 s=$3 want=$4 rest c=0
  rest=$t
  while :; do
    case "$rest" in *"$s"*) c=$((c + 1)); rest=${rest#*"$s"} ;; *) break ;; esac
  done
  [ "$c" = "$want" ] || bad "$label: '$s' stands $c times, not $want"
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

rule=$(join "$(region "$W" '5. **The claim**' "With nothing at the skill's status")")
picking=$(join "$(cat "$W")")
# iteration 110 (#537): "Resuming a story" of /spec and batch mode of /fix are reference files
spick=$(join "$(region "$S" '## 1. Pick the issue' '## The spec writer')")
sresume=$(join "$(cat skills/spec/resume.md 2>/dev/null)")
swriter=$(join "$(region "$S" '1. **The slot, or the branch.**' '2. **Count.**')")
npick=$(join "$(region "$N" '## 1. Pick the issue' '3. **Have the tests written first')")
fstep3=$(join "$(region "$F" '3. **' '4. **Have the bug reproduced')")
fstart=$(join "$(region skills/fix/batch.md '  3. **A start**' '  4. **The board again**')")
fall=$(join "$(cat skills/fix/batch.md 2>/dev/null)")

echo "== rule 5 names the claim call and its four steps"
# iteration 114 (#541): the commands and the stop lines of steps 1 to 4 are scripts/pick.sh --claim, tested by
# tests/smoke-pick.sh (the claim); the rule keeps the call and the bold names other text refers to
has "rule" "$rule" 'the claim call'
has "rule" "$rule" '**The check before'
has "rule" "$rule" '**The assignment'
has "rule" "$rule" '**The re-read'
has "rule" "$rule" '**The decision'
before "rule order 1" "$rule" '**The check before' '**The assignment'
before "rule order 2" "$rule" '**The assignment' '**The re-read'
before "rule order 3" "$rule" '**The re-read' '**The decision'
lacks "rule" "$rule" 'gh issue edit <n> --add-assignee @me'
lacks "rule" "$rule" 'gh api user --j'""'q .login'

echo "== first change"
has "rule 3" "$picking" 'The first change is **The claim** (rule 5).'
before "spec" "$spick" '**The claim**' 'Set the status to **Spec**'
before "next" "$npick" '**The claim**' 'Set the status to **In progress**'
before "fix step 3" "$fstep3" '**The claim**' 'Set the status to In progress'
before "fix start" "$fstart" '**The claim**' '--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug'

echo "== nothing to do"
has "spec bullet" "$spick" 'when R1 or R2 finds nothing to do ("Resuming a story"), no claim is made, and only a leftover assignment of `<login>` is removed.'
before "spec bullet after claim" "$spick" '**The claim**' 'when R1 or R2 finds nothing to do ("Resuming a story")'
has "resume" "$sresume" 'and change nothing else: no **The claim** runs and no claim comment is posted.'
has "resume" "$sresume" 'gh issue edit <n> --remove-assignee <login>'
has "resume" "$sresume" 'is not an assignee, nothing is changed.'
has "resume" "$sresume" 'The run ends there without step 6.'
before "resume order 1" "$sresume" 'line.sh spec.every-step-done' 'and change nothing else: no **The claim** runs'
before "resume order 2" "$sresume" 'and change nothing else: no **The claim** runs' '--remove-assignee <login>'
lacks "resume guard" "$sresume" '--add-assignee'
# iteration 150 (#712, decision 1): with the companion's database, R1 looks for open findings on the pull request, and
# claims and records them, before it says that every step is done
has "resume order 3" "$sresume" 'companion.database'
before "resume order 4" "$sresume" 'pr-body.sh --findings' 'line.sh spec.every-step-done'

echo "== a named issue that waits for another one is refused with the same line (#521, iteration 141, decision 7)"
# the script's refusal is tests/smoke-pick.sh (held, named); here each skill names it among the lines it prints and stops on
fstep1=$(join "$(region "$F" '1. **Pick the issue**' '2. **Decide whether')")
for t in "spec|$spick" "next|$npick" "fix|$fstep1"; do
  has "${t%%|*} waits" "${t#*|}" 'Named by number, it is refused with the same line on standard output'
  before "${t%%|*} waits" "${t#*|}" '`Not started: #<n> waits for ...`' 'Named by number, it is refused'
done
has "picking exit 5" "$picking" '**5**: nothing to work on, a refusal of the named issue, or only issues that wait for others'

echo "== comment"
has "comment" "$rule" 'gh issue comment <n> --body "<the line>"'
has "comment" "$rule" 'line.sh workflow.claim-comment session=<session> s=<s> branch=<branch>'
# iteration 120 (#547, decision 9): the claim line is the record workflow.claim-comment of scripts/lib/lines.txt
has "comment record" "$(bash scripts/line.sh --list 2> /dev/null | awk -F'\t' '$1 == "workflow.claim-comment" { print $2 }')" 'claimed by {session} in slot {s} on {branch}'
has "comment" "$rule" 'select(.user.login == "<login>") | .body'
has "comment" "$rule" 'is not one word of only hex digits and hyphens'
count_of "session id" "$rule" '${CLAUDE_SESSION_ID}' 1
before "comment order" "$rule" 'the claim call' 'gh issue comment <n>'

echo "== comment placed"
before "spec writer" "$swriter" 'Slot <n> is yours' '**the claim comment**'
before "next" "$npick" '--take <git.featurePrefix><N>-<slug> --issue <n> --kind story' '**the claim comment**'
before "fix step 3" "$fstep3" '--take <git.fixPrefix><number>-<slug> --issue <number> --kind bug' '**the claim comment**'
before "fix start 1" "$fstart" 'Slot <n> is yours' '**the claim comment**'
before "fix start 2" "$fstart" '**the claim comment**' 'set In progress'
lacks "fix start" "$fstart" 'once the claim protocol exists'

echo "== refusal"
has "fix all" "$fall" '| skipped | - | - | assigned to <logins> | - |'
has "fix all" "$fall" '| skipped | - | - | claim failed: '

echo "== release"
has "spec release" "$spick" 'gh issue edit <issue> --remove-assignee @me'
has "fix all release" "$fall" '--remove-assignee @me'
lacks "next keeps" "$npick" '--remove-assignee'

echo "== docs"
readme=$(join "$(cat "$R")")
fixall=$(join "$(cat "$F")")
lacks "readme" "$readme" 'because no claim exists yet'
has "readme link stays" "$readme" '[#176](https://github.com/CodaColaLight/nightmill/issues/176)'
lacks "fix hard rule" "$fixall" 'or edit an issue. Never set Ready'

if [ "$fail" = 0 ]; then echo OK; else exit 1; fi
