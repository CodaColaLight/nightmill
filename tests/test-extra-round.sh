#!/usr/bin/env bash
# Tests for #332 (iteration 58): when the review rounds are used up and every open blocking finding names a concrete
# fix, /spec, /next and /fix propose one extra review round; review.maxFixRounds defaults to 3. Only the contracts are
# checked: the key and its default in the schema, the example and the README, the answer the skills read, the step
# name they report, the commands they run and the line /next and /spec read back; the wording of the proposal and the
# rule is the manual check's (iteration 73). Text is joined (newlines to spaces, runs of spaces made one) before it is
# searched. Usage: bash tests/test-extra-round.sh [repository path]
set -uo pipefail
cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" || exit 1
fail=0

flat() { tr '\n' ' ' | sed -E 's/ +/ /g'; }

# need <label> <joined text> <text>...
need_in() {
  local label=$1 flatf=$2 text; shift 2
  for text in "$@"; do
    case "${flatf}" in
      *"${text}"*) ;;
      *) echo "FAIL: ${label} does not say the extra round item: ${text}"; fail=1 ;;
    esac
  done
}
# iteration 120 (#547, decision 9): a line that left the skill is a record of scripts/lib/lines.txt; the skill names its key
rec() { bash scripts/line.sh --list 2> /dev/null | awk -F'\t' -v k="$1" '$1 == k { print $2 }'; }
need() { local f=$1; shift; need_in "$f" "$(flat < "$f")" "$@"; }
gone() {
  local f=$1 text flatf; shift
  flatf=$(flat < "$f")
  for text in "$@"; do
    case "${flatf}" in
      *"${text}"*) echo "FAIL: ${f} still says: ${text}"; fail=1 ;;
    esac
  done
}

W=skills/workflow/findings.md
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
S=skills/spec/SKILL.md

echo "== an extra review round is proposed"

# the maintainer's answer the skills read
need "$W" '`extra round`'
for f in "$S" "$N" "$F"; do need "$f" 'review.maxFixRounds'; done
# the commands and the step name of the extra round
need skills/spec/extra-round.md 'git commit -m "docs: iteration <N> spec (#<issue>), extra review round"'
# /spec looks for the comment with this prefix when it resumes
need skills/spec/extra-round.md 'line.sh spec.extra-round-comment-clean' 'line.sh spec.extra-round-comment-open' 'line.sh spec.extra-round-comment-withheld'
for k in spec.extra-round-comment-clean spec.extra-round-comment-open spec.extra-round-comment-withheld; do
  need_in "record $k" "$(rec $k)" 'Extra review round on PR #{pr}:'
done
need skills/shared/extra-round.md 'gh pr edit <pr> --body-file'  # iteration 112 (#539): one file for /next and /fix
need "$N" 'fix-round-<k>'
need "$F" 'fix-round-<k>'
# a pull request whose findings are still open keeps a line the skills read back when they resume
for f in "$W" "$N" "$F"; do
  need "$f" 'Auto-merge is not enabled:'
done

# the default is 3 and every place that pins it agrees
need README.md '`review.maxFixRounds` (default 3)'
case "$(flat < schema/nightmill.schema.json)" in
  *'"maxFixRounds": { "type": "integer", "minimum": 0, "default": 3,'*) ;;
  *) echo "FAIL: schema/nightmill.schema.json does not give review.maxFixRounds the default 3"; fail=1 ;;
esac
need templates/nightmill.example.json '"maxFixRounds": 3'
gone templates/nightmill.example.json '"maxFixRounds": 2'

# iteration 150 (#712): the granted round of a run on a fix-rounds grant, and how it goes with the extra round
# holds <file> <extended regex> <what>: a command the skill runs, in a call of the script by its path or its name
holds() {
  if [ ! -f "$1" ]; then echo "FAIL: $1 does not exist ($3)"; fail=1; return 0; fi
  grep -qE -- "$2" <<< "$(flat < "$1")" || { echo "FAIL: $1 does not hold $3"; fail=1; }
}
for f in skills/shared/granted-round.md skills/spec/granted-round.md; do
  holds "$f" 'pr-body\.sh"? --findings' 'pr-body.sh --findings'
  holds "$f" 'pr-body\.sh"? --granted-round' 'pr-body.sh --granted-round'
  holds "$f" 'gh pr edit <pr> --body-file' 'gh pr edit <pr> --body-file'
  holds "$f" 'fix-round-<k>' 'the step fix-round-<k>'
done
for pair in next=shared/granted-round.md fix=shared/granted-round.md spec=spec/granted-round.md; do
  grep -qF -- "${pair#*=}" <<< "$(cat "skills/${pair%=*}"/*.md)" ||
    { echo "FAIL: skills/${pair%=*} does not name ${pair#*=}"; fail=1; }
done
# the new fixed lines: no extra round after a granted run, the comment of /spec, the round that did not finish
for f in skills/shared/extra-round.md skills/spec/extra-round.md; do need "$f" 'workflow.no-extra-round-granted'; done
[ "$(rec workflow.no-extra-round-granted)" = 'No extra round: a granted run has worked on PR #{pr} since.' ] ||
  { echo "FAIL: the record workflow.no-extra-round-granted is not 'No extra round: a granted run has worked on PR #{pr} since.'"; fail=1; }
records=$(bash scripts/line.sh --list 2> /dev/null | cut -f 2)
n=$(printf '%s\n' "${records}" | grep -cE '^Granted review round \{[a-z-]+\} on PR #\{pr\}:')
[ "$n" -ge 3 ] || { echo "FAIL: ${n} records begin 'Granted review round <g> on PR #<pr>:', the three comments of /spec expected"; fail=1; }
grep -qE '^The granted round did not finish: \{' <<< "${records}" ||
  { echo "FAIL: no record begins 'The granted round did not finish: <reason>'"; fail=1; }

[ "${fail}" = 0 ] && echo "EXTRA ROUND OK" || { echo "EXTRA ROUND FAILED"; exit 1; }
