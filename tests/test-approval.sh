#!/usr/bin/env bash
# Tests for #177 (iteration 97): /next starts only on an approval recorded by an admin of the repository, as the
# label approved or an approving review of the spec pull request. A text test: commands, line starts, names and
# order, not the prose. Text is joined (newlines to spaces, runs of spaces made one) and matched with case.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
W=skills/workflow/SKILL.md
S=skills/spec/SKILL.md
N=skills/next/SKILL.md
I=skills/init/SKILL.md
R=README.md
D=docs/decisions/0006-an-approval-is-recorded-by-an-admin.md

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
# iteration 120 (#547, decision 9): a line that left the skill is a record of scripts/lib/lines.txt; the skill names its key
rec() { bash scripts/line.sh --list 2> /dev/null | awk -F'\t' -v k="$1" '$1 == k { print $2 }'; }
lacks() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: section is empty"; return; }
  case "$t" in *"$s"*) bad "$label: has: $s" ;; esac
}
count_at_least() {
  local label=$1 t=$2 s=$3 want=$4 rest c=0
  rest=$t
  while :; do
    case "$rest" in *"$s"*) c=$((c + 1)); rest=${rest#*"$s"} ;; *) break ;; esac
  done
  [ "$c" -ge "$want" ] || bad "$label: '$s' stands $c times, not at least $want"
}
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

wall=$(join "$(cat "$W")")
nall=$(join "$(cat "$N")")
sall=$(join "$(cat "$S")")
iall=$(join "$(cat "$I")")
rall=$(join "$(cat "$R")")
npick=$(join "$(region "$N" '## 1. Pick the issue' '## 2. Implement the approved story')")
napproval=$(join "$(region "$N" '- **The approval**' '- ')")
srow=$(join "$(region "$W" '| Approved |' '| In progress')")
sstep6=$(join "$(region "$S" '6. **' '7. **')")
HARD='Never add the label `approved` and never submit an approving review.'

echo "== criterion 1: the record"
has "workflow" "$wall" '**The approval.**'
has "workflow" "$wall" '`approved`'
has "workflow" "$wall" '/collaborators/<login>/permission'
has "workflow" "$wall" 'docs/decisions/0006'
has "workflow row" "$srow" '**only the maintainer**'
has "workflow hard rule" "$wall" "$HARD"
has "workflow hard rule kept" "$wall" 'Never set Ready or Approved.'
has "next hard rule" "$nall" "$HARD"
has "spec" "$sall" '`approved`'
has "spec" "$sall" 'line.sh spec.comment-waiting'
has "spec comment record" "$(rec spec.comment-waiting)" 'Waiting for approval.'
[ -n "$sstep6" ] && has "spec step 6" "$sstep6" '`approved`'
has "init label row" "$iall" '| `approved` | `1A7F37` |'
if [ -f "$D" ]; then
  has "decision" "$(join "$(cat "$D")")" 'Status: accepted'
else
  bad "decision record $D does not exist"
fi
for f in skills/*/*.md agents/*.md; do
  [ -f "$f" ] || continue
  t=$(join "$(cat "$f")")
  lacks "$f" "$t" '--add-label approved'
done
has "readme label" "$rall" 'gh label create approved'
has "readme issue edit" "$rall" 'gh issue edit <n> --add-label approved'
row=$(grep -F '`/next` checks who set Approved' "$R" || true)
[ -n "$row" ] || bad "readme: row '/next checks who set Approved' missing"
case "$row" in *"not enforced yet"*) bad "readme row still says: not enforced yet" ;; esac

echo "== criterion 2: reads and order"
has "next timeline" "$npick" '/issues/<n>/timeline --paginate'
has "next label name" "$npick" '.label.name == "approved"'
has "next reviews" "$npick" '/pulls/<pr>/reviews --paginate'
has "next permission" "$npick" '/collaborators/<login>/permission --jq .permission'
has "next login pattern" "$npick" '^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$'
has "only admin counts" "$napproval" '`admin`: the approval is found,'
has "removed label counts" "$napproval" '.event == "unlabeled"'
has "last line counts" "$napproval" 'the last line counts'
before "edit check first" "$npick" 'lastEditedAt' '**The approval**'
before "approval before claim" "$npick" '**The approval**' '**The claim**'

echo "== criterion 3: the lines"
has "found line" "$npick" 'line.sh next.approval-found-record'
has "someone else line" "$npick" 'line.sh next.approval-not-admin'
has "missing line" "$npick" 'line.sh next.approval-missing'
has "unreadable line" "$npick" 'line.sh next.approval-unreadable'
has "found line record" "$(rec next.approval-found-record)" 'Approval of #{n}: '
has "someone else line record" "$(rec next.approval-not-admin)" 'Stopped: the approval of #{n} was not made by an admin of '
has "missing line record" "$(rec next.approval-missing)" 'Stopped: #{n} is at Approved, but no approval is recorded: '
has "unreadable line record" "$(rec next.approval-unreadable)" 'Stopped: the approval of #{n} could not be read: '
S='Nothing was changed; the status stays Approved.'
has "someone else line unchanged" "$(rec next.approval-not-admin)" "{found}. $S"
has "missing line unchanged" "$(rec next.approval-missing)" "the spec comment names none)}. $S"
has "unreadable line unchanged" "$(rec next.approval-unreadable)" "{message}. $S"

echo "== iteration 101: the board route"
# Iteration 101 (#490). This section reads /spec through sall, never through $S (line 118 above reassigns S to a
# line ending). The pins of /next's bullet use lowercase 'exit 0' (and 'An exit 0 never counts without'): spec rule 2
# words it so after its last fix, although the spec's Tests section wrote 'Exit 0'; the pin and the rule agree.
# Rule 2 also says "the five lines of rule 3" where rule 3 defines four (found, refused, fallback, role unreadable):
# the four are pinned.
D7=docs/decisions/0007-approved-is-read-from-the-board-status-change.md
AP=scripts/approval.sh
B1='scripts/approval.sh" --issue <n>'
has "next board step" "$napproval" "$B1"
before "board read before the label read" "$napproval" "$B1" '/issues/<n>/timeline --paginate'
# the lines of approval.sh (found, refused, role unreadable) are no longer quoted in the skill: it names the call and the
# script holds them (pinned below); the session's own fallback and failure lines are records of the file
for t in 'exit 0' 'Exit 1 or 4' 'Exit 3' 'docs/decisions/0007' \
  'exactly one line' 'refusal text' 'An exit 0 never counts without' 'approval.sh printed no result' \
  'line.sh next.approval-board-ended' 'line.sh next.approval-board-not-run' 'line.sh next.approval-script-failed'; do
  has "next approval bullet" "$napproval" "$t"
done
has "board fallback record" "$(rec next.approval-board-ended)" "The board's status change of #{n} to "
has "board fallback record" "$(rec next.approval-board-ended)" 'checking the label and the review instead.'
has "board fallback record" "$(rec next.approval-board-not-run)" 'approval.sh did not run: '
has "board fallback record" "$(rec next.approval-board-not-run)" "The board's status change of #{n} to "
has "failed record" "$(rec next.approval-script-failed)" 'Stopped: approval.sh failed: '
lacks "next approval bullet" "$napproval" 'no exit code at all'
has "next found line (177)" "$npick" 'line.sh next.approval-found-record'
has "next someone else line (177)" "$npick" 'line.sh next.approval-not-admin'
has "next missing line (177)" "$npick" 'line.sh next.approval-missing'
has "next unreadable line (177)" "$npick" 'line.sh next.approval-unreadable'

if [ -f "$AP" ]; then
  at=$(join "$(cat "$AP")")
  for t in 'PROJECT_V2_ITEM_STATUS_CHANGED_EVENT' 'timelineItems(last: 100' 'wasAutomated' 'gh_call api graphql' \
    '/collaborators/' '^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$' \
    'Approval of #' ': set to ' 'Stopped: #' ' was set to ' "The board's status change of #" \
    'Stopped: the approval of #' 'the role of '; do
    has "approval.sh" "$at" "$t"
  done
else
  bad "$AP does not exist"
fi

has "workflow board route" "$wall" 'scripts/approval.sh'
has "workflow 0007" "$wall" 'docs/decisions/0007'
has "workflow keeps 0006" "$wall" 'docs/decisions/0006'
has "workflow row" "$srow" '**only the maintainer**'

has "readme script" "$rall" 'scripts/approval.sh'
has "readme 0007" "$rall" 'docs/decisions/0007'
has "readme issue" "$rall" 'issues/490'
has "readme re-running" "$rall" 'prompts in an interactive session'
row=$(grep -F '`/next` checks who set Approved' "$R" || true)
[ -n "$row" ] || bad "readme: row '/next checks who set Approved' missing"
has "readme row" "$row" 'status-change event'
has "readme row" "$row" 'issues/177'

has "spec step" "$sall" 'Setting Approved on the board is enough'
has "init label row" "$iall" '| `approved` | `1A7F37` | Fallback approval record'
lacks "spec text" "$sall" '/next checks that an admin added it'
lacks "init text" "$iall" '/next checks that an admin added it'

if [ -f "$D7" ]; then
  d7=$(join "$(cat "$D7")")
  for t in 'Status: accepted' 'Supersedes:' '0006' 'one login'; do has "decision 0007" "$d7" "$t"; done
else
  bad "decision record $D7 does not exist"
fi
if [ -f "$D" ]; then
  d6=$(join "$(cat "$D")")
  has "decision 0006" "$d6" 'superseded by 0007'
  has "decision 0006" "$d6" 'Status: accepted'
fi

echo "== iteration 129: approved by rule (#653)"
# Text pins of contracts only: config keys, files, lines a script or the lint parses. The behaviour is in smoke-approval.sh.
# shellcheck source=scripts/lib/json.sh
. scripts/lib/json.sh
BR=properties.approval.properties.byRule
if json_load schema/nightmill.schema.json; then
  [ "$(json_get $BR.properties.enabled.type)" = boolean ] || bad "schema: approval.byRule.enabled is not a boolean"
  [ "$(json_kind $BR.properties.enabled.default)" = boolean ] && [ "$(json_get $BR.properties.enabled.default)" = false ] || bad "schema: approval.byRule.enabled default is not false"
  for k in priorities areas; do
    [ "$(json_get $BR.properties.$k.type)" = array ] || bad "schema: approval.byRule.$k is not an array"
    [ "$(json_kind $BR.properties.$k.default)" = array ] && [ "$(json_len $BR.properties.$k.default)" = 0 ] || bad "schema: approval.byRule.$k default is not []"
    [ -n "$(json_get $BR.properties.$k.description)" ] || bad "schema: approval.byRule.$k has no description"
  done
  [ -n "$(json_get $BR.properties.enabled.description)" ] || bad "schema: approval.byRule.enabled has no description"
else
  bad "schema does not load"
fi
if json_load templates/nightmill.example.json; then
  json_has approval.byRule.enabled || bad "example: approval.byRule.enabled is missing"
fi
has "readme row" "$rall" '| `approval.byRule` |'
has "readme decision" "$rall" 'docs/decisions/0009'
has "readme issue" "$rall" 'issues/653'
D9=$(ls docs/decisions/0009-*.md 2> /dev/null | head -1)
if [ -n "$D9" ]; then
  d9=$(join "$(cat "$D9")")
  for t in 'Status: accepted' 'Amends:' 'Story trigger: none.' 'one login' 'approval.byRule' '--by-rule'; do has "decision 0009" "$d9" "$t"; done
  [ "$(wc -l < "$D9" | tr -d ' ')" -le 40 ] || bad "decision 0009 is longer than 40 lines"
else
  bad "docs/decisions/0009-*.md does not exist"
fi
for f in docs/decisions/0006-*.md docs/decisions/0007-*.md; do
  has "$f" "$(join "$(cat "$f")")" 'amended by 0009'
done
has "workflow row" "$srow" '**only the maintainer**'
has "workflow row by rule" "$srow" '--by-rule'
has "workflow hard rule" "$wall" 'Approved by rule: '
has "workflow 0009" "$wall" 'docs/decisions/0009'
has "spec step 6 call" "$sstep6" 'approval.sh" --issue <n> --by-rule'
has "spec step 6 key" "$sstep6" 'approval.byRule.enabled'
has "next approval" "$napproval" 'The rule approval.byRule does not hold: '
has "spec template" "$(join "$(cat templates/spec.md)")" 'Story trigger: none.'
has "spec reviewer" "$(join "$(cat agents/spec-reviewer.md)")" 'Story trigger: none.'
if [ -f "$AP" ]; then
  at=$(join "$(cat "$AP")")
  has "approval.sh usage" "$at" 'usage: approval.sh --issue <n> [--by-rule | --marked]'
  for t in 'api user' 'projectItems' '/comments' 'pullRequest(' 'application/vnd.github.raw+json' 'field-list' 'item-edit'; do
    has "approval.sh calls" "$at" "$t"
  done
fi

echo "== iteration 142: approval off (#522)"
# Text pins of contracts only: config keys, commands, a label, files, lines a script parses. The behaviour is in smoke-approval.sh.
RQ=properties.approval.properties.required
if json_load schema/nightmill.schema.json; then
  [ "$(json_get $RQ.type)" = boolean ] || bad "schema: approval.required is not a boolean"
  [ "$(json_kind $RQ.default)" = boolean ] && [ "$(json_get $RQ.default)" = true ] || bad "schema: approval.required default is not true"
  [ -n "$(json_get $RQ.description)" ] || bad "schema: approval.required has no description"
  case "$(json_get properties.board.properties.statuses.properties.approved.description)" in
    *approval.required*) ;; *) bad "schema: the description of board.statuses.approved does not name approval.required" ;; esac
fi
if json_load templates/nightmill.example.json; then
  [ "$(json_kind approval.required)" = boolean ] && [ "$(json_get approval.required)" = true ] || bad "example: approval.required is not true"
fi
has "readme row" "$rall" '| `approval.required` |'
has "readme label" "$rall" 'approval-off'
has "readme decision" "$rall" 'docs/decisions/0012'
D12=docs/decisions/0012-the-approval-of-specs-can-be-turned-off.md
if [ -f "$D12" ]; then
  d12=$(join "$(cat "$D12")")
  for t in 'Status: accepted' 'Amends:' 'approval.required' '--by-rule' 'approval-off' 'Ready'; do has "decision 0012" "$d12" "$t"; done
  [ "$(wc -l < "$D12" | tr -d ' ')" -le 45 ] || bad "decision 0012 is longer than 45 lines"
else
  bad "$D12 does not exist"
fi
for f in docs/decisions/0006-*.md docs/decisions/0007-*.md docs/decisions/0009-*.md; do
  has "$f" "$(join "$(cat "$f")")" 'amended by 0012'
done
has "workflow key" "$wall" 'approval.required'
has "workflow 0012" "$wall" 'docs/decisions/0012'
has "workflow comment start" "$wall" 'Passed with approval off: '
has "workflow label" "$wall" '`approval-off`'
has "workflow row" "$srow" 'approval.required'
has "spec step 6 key" "$sstep6" 'approval.required'
has "spec resume key" "$(join "$(cat skills/spec/resume.md)")" 'approval.required'
has "next flag" "$napproval" '--marked'
has "next label" "$napproval" 'approval-off'
has "next removes the label" "$nall" 'gh issue edit <n> --remove-label approval-off'
has "next removal line" "$nall" 'line.sh next.approval-label-not-removed'
has "init label row" "$iall" '| `approval-off` | `BFD4F2` |'

if [ "$fail" = 0 ]; then echo OK; else exit 1; fi
