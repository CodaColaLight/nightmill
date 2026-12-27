#!/usr/bin/env bash
# Tests for #541 (iteration 114, decisions 9 and 10): the skills pick and claim their issue with one call of
# scripts/pick.sh each and no skill lists the board or assigns itself with its own gh commands any more; the driver
# picks with the same script. A contract test over the commands the skills give (the flags of each call, the exit codes
# the workflow skill names); the behaviour of the script is tests/smoke-pick.sh, the behaviour of the skills' calls in a
# pass is tests/smoke-flow.sh, the driver's picks are tests/smoke-drive.sh. Each check has a break case: the same check
# run on a copy of skills/ and scripts/drive.sh with one thing broken must fail.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
here=$(pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-pick-calls.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

errs=0
bad() { echo "FAIL: $1"; errs=$((errs + 1)); }
text_of() { # text_of <root> <file>: the joined text, empty for a missing file
  [ -f "$1/$2" ] || return 0
  join "$(cat "$1/$2")"
}
has() { # has <root> <file> <string>
  local f=$1/$2 t
  [ -f "$f" ] || { bad "$2 does not exist"; return; }
  t=$(join "$(cat "$f")")
  case "$t" in *"$3"*) ;; *) bad "$2: missing: $3" ;; esac
}
lacks() { # lacks <root> <file> <string>
  local f=$1/$2 t
  [ -f "$f" ] || { bad "$2 does not exist"; return; }
  t=$(join "$(cat "$f")")
  case "$t" in *"$3"*) bad "$2: still names: $3" ;; esac
}
offset() { # offset <text> <string>: the position of the first occurrence, nothing when there is none
  local t=$1 s=$2 head
  case "$t" in *"$s"*) ;; *) return 0 ;; esac
  head=${t%%"$s"*}
  printf '%s' "${#head}"
}
before() { # before <label> <text> <a> <b>: a stands before b
  local label=$1 t=$2 a=$3 b=$4 oa ob
  oa=$(offset "$t" "$a"); ob=$(offset "$t" "$b")
  [ -n "$oa" ] || { bad "$label: missing: $a"; return; }
  [ -n "$ob" ] || { bad "$label: missing: $b"; return; }
  [ "$oa" -lt "$ob" ] || bad "$label: '$a' is not before '$b'"
}
tail_from() { # tail_from <text> <string>: the text from the first occurrence of the string on
  case "$1" in *"$2"*) printf '%s' "$2${1#*"$2"}" ;; esac
}

checks() {
  local r=$1 f t seg budget
  errs=0
  # (1) no skill lists the board or assigns itself with its own commands
  for f in skills/spec/SKILL.md skills/next/SKILL.md skills/fix/SKILL.md skills/fix/batch.md skills/workflow/picking.md; do
    lacks "$r" "$f" 'gh project item-list <project>'
    lacks "$r" "$f" '--add-assignee @me'
  done
  # (2) each skill holds its pick call, and the four skill files the claim call
  has "$r" skills/spec/SKILL.md 'scripts/pick.sh" --skill spec'
  has "$r" skills/next/SKILL.md 'scripts/pick.sh" --skill next'
  has "$r" skills/fix/SKILL.md 'scripts/pick.sh" --skill fix'
  has "$r" skills/fix/batch.md 'scripts/pick.sh" --skill fix --all'
  for f in skills/spec/SKILL.md skills/next/SKILL.md skills/fix/SKILL.md skills/fix/batch.md; do
    has "$r" "$f" 'scripts/pick.sh" --claim --issue <n> --expected "'
  done
  # (3) picking.md: the paragraph, its exit codes and the order of the gate's point 2
  t=$(text_of "$r" skills/workflow/picking.md)
  has "$r" skills/workflow/picking.md '**The pick call**'
  seg=$(tail_from "$t" '**The pick call**')
  for f in '- **0**' '- **8**' '- **6**' '- **5**' '- **1, 2 or 4**' '**3**'; do
    case "$seg" in *"$f"*) ;; *) bad "skills/workflow/picking.md: The pick call lacks the exit code $f" ;; esac
  done
  case "$seg" in *'the claim call'*) ;; *) bad "skills/workflow/picking.md: The pick call lacks the claim call" ;; esac
  case "$seg" in *'--claim --issue <n> --expected'*) ;; *) bad "skills/workflow/picking.md: The pick call lacks the claim command" ;; esac
  case "$seg" in *'**7** or **2**'*) ;; *) bad "skills/workflow/picking.md: The claim call lacks the exit codes 7 and 2" ;; esac
  case "$seg" in *'**5**: the refusal'*) ;; *) bad "skills/workflow/picking.md: The claim call lacks the exit code 5 (the refusal)" ;; esac
  case "$seg" in *'[--no-gate]'*) ;; *) bad "skills/workflow/picking.md: The pick call lacks [--no-gate]" ;; esac
  case "$seg" in *': OVER BUDGET'*) ;; *) bad "skills/workflow/picking.md: The pick call lacks : OVER BUDGET" ;; esac
  seg=${seg#*'- **0**'}
  seg=${seg%%'- **8**'*}
  case "$seg" in
    *"print the picking line, then run the gate's point 2"*) ;;
    *) bad "skills/workflow/picking.md: the bullet of exit 0 lacks: print the picking line, then run the gate's point 2" ;;
  esac
  before "skills/workflow/picking.md: the bullet of exit 0" "$seg" 'Budget' "print the picking line, then run the gate's point 2"
  # iteration 141 (#521): picking.md names the one form of a dependency the pick reads
  has "$r" skills/workflow/picking.md 'Depends on: #<n>'
  # (3b) /spec and /next: --no-gate in the pick call, and the gate's point 2 after the Budget dialog
  for f in skills/spec/SKILL.md skills/next/SKILL.md; do
    t=$(text_of "$r" "$f")
    seg=$(tail_from "$t" 'scripts/pick.sh" --skill')
    seg=${seg:0:300}  # the pick call itself, not the text after it
    case "$seg" in
      *'--no-gate'*) ;;
      *) bad "$f: the pick call lacks --no-gate" ;;
    esac
    budget=$(tail_from "$t" '**The time budget of the check**')
    case "$budget" in
      *"Print the picking line, then run the gate's point 2"*) ;;
      *) bad "$f: The time budget of the check lacks: Print the picking line, then run the gate's point 2"; continue ;;
    esac
    before "$f: the budget" "$budget" 'Dialog `Budget`' "Print the picking line, then run the gate's point 2"
  done
  # (4) the driver picks with the script, and keeps no copy of the rules
  has "$r" scripts/drive.sh 'pick.sh" --skill next --from'
  has "$r" scripts/drive.sh 'pick.sh" --skill fix --all --from'
  lacks "$r" scripts/drive.sh 'PICK_PRIOS'
}

echo "== the skills and the driver as they are"
out=$(checks "$here")
[ -z "$out" ] || { printf '%s\n' "$out"; echo "test-pick-calls: FAIL ($(printf '%s\n' "$out" | wc -l | tr -d ' ') checks)"; real=1; }

# a break case: a copy of skills/ and scripts/drive.sh with one change; the checks must fail and name the text
broke() { # broke <label> <expected text of a FAIL line> <file> <sed script, or "append:<text>">
  local label=$1 want=$2 file=$3 how=$4 d="$tmp/$1" got
  mkdir -p "$d/scripts"
  cp -R "$here/skills" "$d/"
  cp "$here/scripts/drive.sh" "$d/scripts/"
  case "$how" in
    append:*) printf '\n%s\n' "${how#append:}" >> "$d/$file" ;;
    *) sed -E "$how" "$d/$file" > "$d/new" && mv "$d/new" "$d/$file" ;;
  esac
  if cmp -s "$here/$file" "$d/$file"; then echo "FAIL: break case $label: the change did not apply"; real=1; return; fi
  got=$(checks "$d")
  case "$got" in
    *"$want"*) ;;
    *) echo "FAIL: break case $label: the checks did not fail with '$want': [$got]"; real=1 ;;
  esac
}
real=${real:-0}
echo "== break cases"
broke listing-back "skills/next/SKILL.md: still names: gh project item-list <project>" skills/next/SKILL.md "append:List the board with gh project item-list <project> --owner <owner> --limit 200."
broke assign-back "skills/fix/batch.md: still names: --add-assignee @me" skills/fix/batch.md "append:Then run gh issue edit <n> --add-assignee @me."
broke assign-back-picking "skills/workflow/picking.md: still names: --add-assignee @me" skills/workflow/picking.md "append:Run gh issue edit <n> --add-assignee @me."
broke pick-call-gone "skills/spec/SKILL.md: missing: scripts/pick.sh\" --skill spec" skills/spec/SKILL.md 's#scripts/pick\.sh" --skill spec#scripts/pickx.sh" --skill spec#g'
broke claim-call-gone "skills/fix/SKILL.md: missing: scripts/pick.sh\" --claim --issue <n> --expected \"" skills/fix/SKILL.md 's#scripts/pick\.sh" --claim#scripts/pickx.sh" --claim#g'
broke fix-all-gone "skills/fix/batch.md: missing: scripts/pick.sh\" --skill fix --all" skills/fix/batch.md 's#--skill fix --all#--skill fix --every#g'
broke paragraph-gone "skills/workflow/picking.md: missing: **The pick call**" skills/workflow/picking.md 's#\*\*The pick call\*\*#**The call**#g'
broke exit-code-gone "skills/workflow/picking.md: The pick call lacks the exit code - **6**" skills/workflow/picking.md 's#- \*\*6\*\*#- **66**#g'
broke no-gate-flag-gone "skills/workflow/picking.md: The pick call lacks [--no-gate]" skills/workflow/picking.md 's#\[--no-gate\]#[--nogate]#g'
broke gate-order "skills/workflow/picking.md: the bullet of exit 0 lacks: print the picking line, then run the gate's point 2" skills/workflow/picking.md "s#print the picking line, then run the gate's point 2#run the gate's point 2, then print the picking line#g"
broke dependency-form "skills/workflow/picking.md: missing: Depends on: #<n>" skills/workflow/picking.md 's/Depends on: #<n>/Needs #<n>/g'
broke no-gate-spec "skills/spec/SKILL.md: the pick call lacks --no-gate" skills/spec/SKILL.md 's#--no-gate#--nogate#g'
broke budget-gate-next "skills/next/SKILL.md: The time budget of the check lacks: Print the picking line, then run the gate's point 2" skills/next/SKILL.md "s#Print the picking line, then run the gate's point 2#Print the line#g"
broke driver-fix-all "scripts/drive.sh: missing: pick.sh\" --skill fix --all --from" scripts/drive.sh 's#pick\.sh" --skill fix --all --from#pickx.sh" --skill fix --all --from#g'
broke driver-next "scripts/drive.sh: missing: pick.sh\" --skill next --from" scripts/drive.sh 's#pick\.sh" --skill next --from#pickx.sh" --skill next --from#g'
broke driver-awk "scripts/drive.sh: still names: PICK_PRIOS" scripts/drive.sh "append:PICK_PRIOS=\$prios"

if [ "$real" = 0 ]; then
  echo "test-pick-calls: ok"
else
  exit 1
fi
