#!/usr/bin/env bash
# Tests for #167 (iteration 102): /fix ends with one Verdict line and /next with one Criteria met line, each the last
# line of the final message and in the pull request body, and auto-merge is enabled only for a full verdict. A text
# test: it checks the lines a script or the guard parses and the order of the parts, not the prose around them. Whether
# a session writes the right line is shown only by the manual check; the guard's refusal is pinned by
# tests/smoke-guard.sh and tests/smoke-flow.sh.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
# shellcheck disable=SC2016
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
W=skills/workflow/SKILL.md
CI=skills/workflow/ci.md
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
  [ -n "$t" ] || { bad "$label: text is empty"; return; }
  case "$t" in *"$s"*) ;; *) bad "$label: missing: $s" ;; esac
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

fix=$(join "$(cat "$F" 2>/dev/null)")
next=$(join "$(cat "$N" 2>/dev/null)")
readme=$(join "$(cat "$R" 2>/dev/null)")
fix6=$(join "$(region "$F" '6. **Push, then open a PR.**' '7. **Watch the checks**')")
next7=$(join "$(region "$N" '7. Enable auto-merge' '## Reporting the steps')")
n1=$(join "$(region skills/next/resume.md '| N1 |' '| N2a |')")  # iteration 110 (#537): the table of rows is in a reference file
fixbatch=$(join "$(cat skills/fix/batch.md 2>/dev/null)")
ci=$(join "$(region "$CI" '## CI and merging' '**Watching the checks.**')")
hard=$(join "$(region "$W" '## Hard rules' '## ZZZ-no-such-heading')")

echo "== the verdict of /fix"
has "fix" "$fix" 'Verdict: reproduced yes, fixed verified'
has "fix" "$fix" 'Verdict: reproduced yes, fixed partial'
has "fix" "$fix" 'Verdict: reproduced yes, fixed failed'
has "fix" "$fix" 'Verdict: reproduced no, fixed failed'
has "fix table header" "$fix" "| Reproduction | Fixer's last result | Pull request | Verdict |"
c1='| `Verdict: reproduced yes, fixed verified` |'
c2='| `Verdict: reproduced yes, fixed partial` |'
c3='| `Verdict: reproduced yes, fixed failed` |'
c4='| `Verdict: reproduced no, fixed failed` |'
before "table rows 1 to 2" "$fix" "$c1" "$c2"
before "table rows 2 to 3" "$fix" "$c2" "$c3"
before "table rows 3 to 4" "$fix" "$c3" "$c4"
# the seven verdict cells in order: verified, partial, failed, no, no, verified, no
t=$fix
cells=''
while :; do
  case "$t" in
    *'| `Verdict: '*) ;;
    *) break ;;
  esac
  t=${t#*'| `Verdict: '}
  cell=${t%%'` |'*}
  cells="${cells}[${cell}]"
  t=${t#*'` |'}
done
want='[reproduced yes, fixed verified][reproduced yes, fixed partial][reproduced yes, fixed failed][reproduced no, fixed failed][reproduced no, fixed failed][reproduced yes, fixed verified][reproduced no, fixed failed]'
case "$cells" in
  *"$want"*) ;;
  *) bad "fix table: the seven verdict cells in order are not: $want (found: $cells)" ;;
esac
has "fix" "$fix" 'fixed failed'
has "fix" "$fix" 'whatever the fixer returned'
has "fix" "$fix" 'check fix rounds (step 7) do not change it'
has "fix batch" "$fixbatch" '#<n> Verdict: reproduced <yes | no>, fixed <verified | partial | failed>'
has "fix step 6" "$fix6" 'directly under'
before "fix step 6: the Fixed by line before the verdict line" "$fix6" 'Fixed by the fixer role on <model>.' 'Verdict: reproduced'
has "fix" "$fix" 'its last line is the verdict'

echo "== the criteria line of /next"
has "next" "$next" 'Criteria met: <k> of <n>'
has "next" "$next" 'Criteria met: <k> of <n>; not met: <j>, <j>'
has "next" "$next" 'Criteria met: <k> of <n> in part <p> of <m>'
has "next" "$next" 'Criteria met: 0 of 0 in part <p> of <m>'
has "next" "$next" 'git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>'
has "next" "$next" 'log --reverse --format=%s origin/<git.baseBranch>..HEAD'
has "next" "$next" 'A criterion of the run with no matching subject is not met'
has "next" "$next" 'its last line is the line'

echo "== only a full verdict auto-merges"
fixw='Auto-merge is not enabled: the fix is not verified (see the Verdict line).'
nextw='Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).'
has "fix step 6" "$fix6" "$fixw"
before "fix step 6: the rule before the merge command" "$fix6" "$fixw" 'gh pr merge <pr> <git.mergeFlags>'
has "next step 7" "$next7" "$nextw"
before "next step 7: the rule before the merge command" "$next7" "$nextw" 'gh pr merge <pr> <git.mergeFlags>'
has "next row N1" "$n1" "$nextw"
has "next row N1" "$n1" 'gh pr comment'
has "fix" "$fix" "nightmill guard: refused: "
has "next" "$next" "nightmill guard: refused: "
has "fix guard refusal" "$fix" "Auto-merge is not enabled: <the guard's line"
has "next guard refusal" "$next" "Auto-merge is not enabled: <the guard's line"
has "workflow CI and merging" "$ci" 'its verdict line'
has "workflow hard rules" "$hard" 'whose verdict'
has "readme" "$readme" 'auto-merge of a pull request whose verdict'

[ "${fail}" = 0 ] && echo "VERDICT LINES OK" || { echo "VERDICT LINES FAILED"; exit 1; }
