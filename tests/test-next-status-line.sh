#!/usr/bin/env bash
# Tests for #232 (iteration 86): /next writes the spec's delivered status line only after the pull request exists,
# with its real number, as a second commit pushed without force, before Review and before auto-merge. A text test of
# skills/next/SKILL.md: it checks command strings and the one fixed status line, not the prose around them. Text is
# joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
N=skills/next/SKILL.md

bad() { echo "FAIL: $1"; fail=1; }

# join <text>: newlines to spaces, runs of spaces made one
join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

# Cut the file into its sections.
s5='' s6='' s7='' n1=''
in_region=0 cur=''
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    '## 2. Implement the approved story') in_region=1; cur=''; continue ;;
    '## Reporting the steps') in_region=0; cur='' ;;
  esac
  [ "$in_region" = 1 ] || continue
  case "$line" in
    '5. '*) [ -z "$cur" ] || [ "$cur" = 4 ] && cur=5 ;;
    '6. '*) [ "$cur" = 5 ] && cur=6 ;;
    '7. '*) [ "$cur" = 6 ] && cur=7 ;;
    '8. '*) [ "$cur" = 7 ] && cur=8 ;;
  esac
  case "$cur" in
    5) s5+="$line"$'\n' ;;
    6) s6+="$line"$'\n' ;;
    7) s7+="$line"$'\n' ;;
  esac
done < "$N"
# iteration 110 (#537): row N1 of "Resuming a story" is in skills/next/resume.md
if [ -f skills/next/resume.md ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '| N1 |'*) [ -z "$n1" ] && n1=$line ;;
    esac
  done < skills/next/resume.md
fi
s5=$(join "$s5"); s6=$(join "$s6"); s7=$(join "$s7"); n1=$(join "$n1")
whole=$(join "$(cat "$N")")

[ -n "$s5" ] || bad "step 5 not found in $N"
[ -n "$s6" ] || bad "step 6 not found in $N"
[ -n "$s7" ] || bad "step 7 not found in $N"
[ -n "$n1" ] || bad "row N1 not found in $N"

# offset <text> <string>: prints the offset of the first occurrence, or nothing when it is missing
offset() {
  local t=$1 s=$2 head
  case "$t" in *"$s"*) ;; *) return 0 ;; esac
  head=${t%%"$s"*}
  printf '%s' "${#head}"
}
# offset_last: the offset of the last occurrence
offset_last() {
  local t=$1 s=$2 head
  case "$t" in *"$s"*) ;; *) return 0 ;; esac
  head=${t%"$s"*}
  printf '%s' "${#head}"
}

# before <label> <text> <a> <b>: the first a is before the first b; a missing string fails
before() {
  local label=$1 t=$2 a=$3 b=$4 oa ob
  oa=$(offset "$t" "$a"); ob=$(offset "$t" "$b")
  [ -n "$oa" ] || { bad "$label: missing: $a"; return; }
  [ -n "$ob" ] || { bad "$label: missing: $b"; return; }
  [ "$oa" -lt "$ob" ] || bad "$label: '$a' is not before '$b'"
}

LINE='Status: delivered in iteration <N> (PR #<pr>)'
CHK='--run-check --slot <n>'

echo "== step 5 writes no status line"
case "$s5" in *'Status: delivered in iteration'*) bad "step 5 writes the status line" ;; esac
case "$s5" in *'<the spec>'*) bad "step 5 touches the spec" ;; esac

echo "== step 5 order"
before "step 5 order" "$s5" 'rebase origin/<git.baseBranch>' "$CHK"
before "step 5 order" "$s5" "$CHK" 'commit -m "<message>"'
before "step 5 order" "$s5" 'commit -m "<message>"' 'push -u origin <branch>'
oc=$(offset "$s5" "$CHK"); ol=$(offset_last "$s5" 'add <iterations.changelog>')
if [ -z "$oc" ]; then bad "step 5 order: missing: $CHK"
elif [ -z "$ol" ]; then bad "step 5 order: missing: add <iterations.changelog>"
elif [ "$ol" -le "$oc" ]; then bad "step 5 order: the last 'add <iterations.changelog>' is not after the check"
fi

echo "== step 6 order"
before "step 6 order" "$s6" 'gh pr create' "$LINE"
before "step 6 order" "$s6" "$LINE" "$CHK"
before "step 6 order" "$s6" "$CHK" 'add <the spec>'
before "step 6 order" "$s6" 'add <the spec>' 'commit -m "docs: iteration <N> delivered in PR #<pr> (#<issue>)"'
before "step 6 order" "$s6" 'commit -m "docs: iteration <N> delivered in PR #<pr> (#<issue>)"' 'push -u origin <branch>'

echo "== no force"
for s in '--force' '--force-with-lease' 'push -f' '--amend'; do
  case "$whole" in *"$s"*) bad "no force: $N contains $s" ;; esac
done

echo "== auto-merge after the line"
case "$s5" in *'gh pr merge'*) bad "auto-merge: gh pr merge is in step 5" ;; esac
# Step 6 may name the maintainer's merge line of a manual check that is not done (#147); it enables nothing.
s6_rest=${s6//'Merge after the manual check: gh pr merge <branch> <git.mergeFlags>'/}
case "$s6_rest" in *'gh pr merge'*) bad "auto-merge: gh pr merge is in step 6" ;; esac
case "$s7" in *'gh pr merge'*) ;; *) bad "auto-merge: gh pr merge is not in step 7" ;; esac
before "auto-merge: row N1" "$n1" "$LINE" 'step 7 only when'

echo "== report step"
case "$whole" in *'`session` | `status-line`'*) ;; *) bad "report step: no row with \`session\` | \`status-line\`" ;; esac

echo "== the docs pass (iteration 126)"
DOCS6='scripts/slot.sh" --run-check --slot <n> --quiet --docs-since HEAD'
DOCS5='--run-check --slot <n> --quiet --docs-since <pre>'
before "docs pass: step 6" "$s6" "$LINE" "$DOCS6"
before "docs pass: step 6" "$s6" "$DOCS6" 'add <the spec>'
case "$s6" in *'--run-check --slot <n> --affected --quiet'*) bad "docs pass: step 6 still runs the affected check of the branch" ;; esac
before "docs pass: step 5" "$s5" 'rev-parse HEAD' 'rebase origin/<git.baseBranch>'
case "$s5" in *"$DOCS5"*) ;; *) bad "docs pass: step 5 does not name: $DOCS5" ;; esac
V=skills/workflow/verify.md
if [ -f "$V" ]; then
  vtext=$(join "$(cat "$V")")
  for want in 'check: DOCS PASS:' 'DOCS PASS: nothing to check'; do
    case "$vtext" in *"$want"*) ;; *) bad "docs pass: $V does not name: $want" ;; esac
  done
else
  bad "docs pass: $V not found"
fi

echo "== the CHANGELOG entry and delivery docs come before the one check (iteration 126)"
before "delivery docs" "$s5" 'entry for iteration N' "$DOCS5"
for want in 'a row in the README' 'a spec index'; do
  before "delivery docs: $want" "$s5" "$want" "$DOCS5"
  before "delivery docs: $want" "$s5" "$want" 'git -C <slot path> commit -m "<message>"'
done
for want in 'never in a commit of its own' 'the only docs commit after the pull request opens'; do
  case "$s5" in *"$want"*) ;; *) bad "delivery docs: step 5 does not name: $want" ;; esac
done

echo "== one check and one commit per step (iteration 126)"
# count <text> <string>: the number of non-overlapping occurrences
count() {
  local t=$1 s=$2 n=0
  while case "$t" in *"$s"*) true ;; *) false ;; esac; do
    t=${t#*"$s"}; n=$((n + 1))
  done
  printf '%s' "$n"
}
C5='git -C <slot path> commit -m "<message>"'
n=$(count "$s5" "$C5")
[ "$n" = 1 ] || bad "one commit: step 5 has $n commands '$C5', not 1"
n=$(count "$s5" 'commit -m "')
[ "$n" = 1 ] || bad "one commit: step 5 has $n 'commit -m' commands, not 1"
n=$(count "$s5" "$DOCS5")
[ "$n" = 1 ] || bad "one check: step 5 has $n docs passes '$DOCS5', not 1"
if case "$s5" in *"$C5"*) true ;; *) false ;; esac; then
  after5=${s5##*"$C5"}
  case "$after5" in *'--run-check'*) bad "one check: step 5 runs a check after its commit" ;; esac
fi
C6='git -C <slot path> commit -m "docs: iteration <N> delivered in PR #<pr> (#<issue>)"'
n=$(count "$s6" "$C6")
[ "$n" = 1 ] || bad "one commit: step 6 has $n docs commits, not 1"
n=$(count "$s6" 'commit -m "')
[ "$n" = 1 ] || bad "one commit: step 6 has $n 'commit -m' commands, not 1"
n=$(count "$s6" "$DOCS6")
[ "$n" = 1 ] || bad "one check: step 6 has $n docs passes, not 1"
n=$(count "$s6" 'git -C <slot path> add ')
[ "$n" = 1 ] || bad "one commit: step 6 stages $n times, not 1"

if [ "$fail" = 0 ]; then echo OK; exit 0; fi
exit 1
