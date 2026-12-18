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

lacks() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: text is empty"; return; }
  case "$t" in *"$s"*) bad "$label: must not hold: $s" ;; esac
}

# iteration 120 (#547, decision 9): a line that left the skill is a record of scripts/lib/lines.txt; the skill names its key
rec() { bash scripts/line.sh --list 2> /dev/null | awk -F'\t' -v k="$1" '$1 == k { print $2 }'; }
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
fixverdict=$(join "$(region "$F" '## The verdict' "## The tester's files")")
fixwhere=$(join "$(region "$F" '**Where it goes.**' "## The tester's files")")
nextwhere=$(join "$(region "$N" '**Where it goes.**' "## The tester's files")")
nextcheckpoints=$(join "$(region "$N" '## The checkpoints' '## The criteria line')")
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
# iteration 118 (#545): the line is printed by scripts/verdict.sh and copied unchanged
has "fix" "$fix" 'scripts/verdict.sh" --verdict --reproduced <yes | no> --fixer <complete | partial | failed | none> --pr <opened | none>'
has "fix step 6" "$fix6" 'unchanged'
lacks "fix the verdict" "$fixverdict" 'It is called once for each body built'
has "fix the verdict" "$fixverdict" 'builds each body with the line'
has "fix the verdict" "$fixverdict" 'verdict.sh --verdict ... --pr opened'
has "fix the verdict" "$fixverdict" 'In the extra review round the call is made again at its step 3'
has "fix the verdict" "$fixverdict" 'the round does not finish'
has "fix the verdict" "$fixverdict" 'The body is not rewritten, so it keeps the line it had'
has "fix where it goes" "$fixwhere" 'cannot run before the pull request opens'
has "fix where it goes" "$fixwhere" 'line is followed, as today, by'
has "fix where it goes" "$fixwhere" "when the session accepted the tester's or the fast lane's agent's"

echo "== the criteria line of /next"
has "next" "$next" 'Criteria met: <k> of <n>'
has "next" "$next" 'Criteria met: <k> of <n>; not met: <j>, <j>'
has "next" "$next" 'Criteria met: <k> of <n> in part <p> of <m>'
has "next" "$next" 'Criteria met: 0 of 0 in part <p> of <m>'
has "next" "$next" 'scripts/verdict.sh" --criteria --dir <slot path> --iteration <N> --of <c>'
has "next" "$next" '--head refs/remotes/origin/<branch>'
has "next" "$next" '^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: '
has "next row N1" "$n1" 'verdict.sh --criteria --dir <main checkout> --head refs/remotes/origin/<branch>'
lacks "next row N1" "$n1" 'git log --reverse --format=%s origin/<git.baseBranch>..origin/<branch>'
has "next where it goes" "$nextwhere" 'cannot run before the pull request opens'
has "next where it goes" "$nextwhere" 'line is followed, as today, by the line derived by the session from'
has "next where it goes" "$nextwhere" 'git -C <slot path> log --reverse --format=%s origin/<git.baseBranch>..HEAD'
has "next" "$next" 'its last line is the line'

echo "== the checkpoint is checked by the command"
has "next checkpoints" "$nextcheckpoints" 'scripts/verdict.sh" --checkpoint --dir <slot path> --issue <issue> --iteration <N> --criterion <k> --of <c> --text "<text>" --base <round base> --result <complete | partial>'
has "next checkpoints" "$nextcheckpoints" 'pass<TAB>none'
lacks "next checkpoints" "$nextcheckpoints" 'log --format=%s <round base>..HEAD'

echo "== the command only reads"
V=scripts/verdict.sh
if [ ! -f "$V" ]; then
  bad "scripts/verdict.sh does not exist"
else
  # a call of git with one of the changing subcommands, a call of gh, a mention of slot.sh; a comment line is skipped
  # (the words alone would also match the message "does not name a commit")
  re_git='(^|[^A-Za-z_-])git( +-C +[^ ]+)? +(push|fetch|commit|add|stash|reset|switch|checkout)( |$)'
  re_gh='(^|[ ;|&("])gh( |$)'
  re_slot='slot\.sh'
  scan() { # scan <file> <pattern>: the pattern matches a line that is not a comment
    local f=$1 re=$2 line
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in [[:space:]]*'#'*|'#'*) continue ;; esac
      [[ $line =~ $re ]] && return 0
    done < "$f"
    return 1
  }
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/nm-verdict-lines.XXXXXX")
  for case_ in 'git push|git -C "$d" push origin x' 'fetch|git -C "$d" fetch origin' 'commit|git -C "$d" commit -m x' \
               'add|git -C "$d" add -A' 'stash|git -C "$d" stash' 'reset|git -C "$d" reset --hard' \
               'switch|git -C "$d" switch x' 'checkout|git -C "$d" checkout x' 'gh|gh pr view 1' 'slot.sh|bash slot.sh --x'; do
    name=${case_%%|*}
    line=${case_#*|}
    case "$name" in gh) re=$re_gh ;; slot.sh) re=$re_slot ;; *) re=$re_git ;; esac
    scan "$V" "$re" && bad "scripts/verdict.sh holds: $name"
    # the break case: the same scan finds the call in a copy that has it
    { cat "$V"; printf '%s\n' "$line"; } > "$tmpd/copy.sh"
    scan "$tmpd/copy.sh" "$re" || bad "break case: the scan does not find '$name' in a copy that has it"
  done
  rm -rf "$tmpd"
fi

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
has "fix guard refusal" "$fix" 'line.sh workflow.withheld-guard'
has "next guard refusal" "$next" 'line.sh workflow.withheld-guard'
has "guard refusal record" "$(rec workflow.withheld-guard)" 'Auto-merge is not enabled: {guard}'
has "workflow CI and merging" "$ci" 'its verdict line'
has "workflow hard rules" "$hard" 'whose verdict'
has "readme" "$readme" 'auto-merge of a pull request whose verdict'

[ "${fail}" = 0 ] && echo "VERDICT LINES OK" || { echo "VERDICT LINES FAILED"; exit 1; }
