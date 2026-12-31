#!/usr/bin/env bash
# Tests for #540 (iteration 113, decision 10): the skills set every board status, and make the report of a launch, with
# one call of scripts/step.sh, and no skill sets a status with the separate gh calls any more. A contract test over the
# commands the skills give (the flags of each call, the exit codes the workflow skill names); the behaviour of the
# script is tests/smoke-step.sh, the behaviour of the skills' calls in a pass is tests/smoke-flow.sh. Each check has a
# break case: the same check run on a copy of skills/ with one thing broken must fail.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
here=$(pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-step-calls.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

# checks <root>: runs every check on the skills of <root>; the FAIL lines go to standard output, the number is returned
errs=0
bad() { echo "FAIL: $1"; errs=$((errs + 1)); }
has() { # has <root> <file> <string>
  local f=$1/$2 t
  [ -f "$f" ] || { bad "$2 does not exist"; return; }
  t=$(join "$(cat "$f")")
  case "$t" in *"$3"*) ;; *) bad "$2: missing: $3" ;; esac
}
lacks_in_dirs() { # lacks_in_dirs <root> <string> <dir>...
  local root=$1 s=$2 d f t
  shift 2
  for d in "$@"; do
    for f in "$root/$d"/*.md; do
      [ -f "$f" ] || continue
      t=$(join "$(cat "$f")")
      case "$t" in *"$s"*) bad "${f#"$root"/}: still names: $s" ;; esac
    done
  done
}

row() { # row <root> <file> <step> <string>: the table row of the step holds the string
  local l
  l=$(grep -F "| $3 |" "$1/$2" 2> /dev/null)
  case "$l" in *"$4"*) ;; *) bad "$2: the table row of $3 lacks: $4" ;; esac
}

checks() {
  local r=$1 s
  errs=0
  # (1) no skill that sets a status sets it with the separate calls
  for s in 'gh project item-edit' 'gh project field-list'; do
    lacks_in_dirs "$r" "$s" skills/spec skills/next skills/fix skills/shared
  done
  # (2) each place of the table of decision 6 has its call, the flags pinned by fragment
  has "$r" skills/spec/SKILL.md 'scripts/step.sh" --issue <n> --status "<board.statuses.spec>"'
  has "$r" skills/spec/SKILL.md 'scripts/step.sh" --issue <n> --slot <s> --status "<board.statuses.specReview>"'
  has "$r" skills/next/SKILL.md 'scripts/step.sh" --issue <n> --status "<board.statuses.inProgress>" --keep "<board.statuses.review>"'
  has "$r" skills/next/SKILL.md '--status "<board.statuses.review>" --again-after 60'
  has "$r" skills/next/parts.md '--status "<board.statuses.inProgress>" --again-after 60'
  has "$r" skills/next/resume.md '--status "<board.statuses.review>" --again-after 60'
  has "$r" skills/next/resume.md '--status "<board.statuses.inProgress>" --again-after 60'
  has "$r" skills/next/resume.md 'scripts/step.sh" --issue <n>'
  has "$r" skills/fix/SKILL.md 'scripts/step.sh" --issue <n> --status "<board.statuses.inProgress>"'
  has "$r" skills/fix/SKILL.md '--slot <s> --status "<board.statuses.review>"'
  has "$r" skills/fix/batch.md '--skill fix --role session --step slot-taken --status "<board.statuses.inProgress>"'
  # (2b) iteration 155 (#275): Spec review is set with the landed check, and a story an earlier version left there goes back
  has "$r" skills/spec/SKILL.md '--status "<board.statuses.specReview>" --pr <pr>'
  has "$r" skills/spec/resume.md 'approval.sh --issue <n> --landed --pr <pr>'
  has "$r" skills/spec/resume.md '--status "<board.statuses.spec>"'
  # (3) "Reporting the steps": the step call for a launch, the manual check, the pull request and the watch calls, and the
  # plain report for every other step
  for f in skills/spec/SKILL.md skills/shared/reporting.md; do
    has "$r" "$f" 'scripts/step.sh" --issue <n> --slot <n>'
    has "$r" "$f" '--step <step>'
    has "$r" "$f" 'slot.sh" --report <step>'
  done
  # (3b) iteration 143: the criterion and the round in the calls, and the tail that carries the round to a fix round
  has "$r" skills/shared/reporting.md '--round check-<k>'
  # the session's flags, read in each role's own text of the shared file: the usage form of the step call names both
  # flags, so it says nothing about which report gets which
  local role f d="$tmp/render"
  mkdir -p "$d"
  for role in implementer fixer; do
    f="reporting.md as $role"
    bash "$here/tests/shared-step.sh" "$r/skills/shared/reporting.md" "$role" > "$d/$f" 2> /dev/null || bad "$f: not rendered"
    has "$d" "$f" 'a `code-review`: `--round` with the number of fix rounds used before it, `0` when none'
    has "$d" "$f" 'a `fix-round-<k>`, `dispute-<k>` or `test-finding-<k>`: `--round <k>`'
    has "$d" "$f" '`--tail tail-round` with the value `round` (`<k>`), only when there is a slot; with `--slot none` it is never added'
  done
  f='reporting.md as implementer'
  has "$d" "$f" 'the `implement` of a launch for one criterion or a group: `--criterion <list>`'
  has "$d" "$f" 'both flags, `--criterion <list> --round <k>`, on each report just before it (`fix-round-<k>` and `implement`)'
  has "$r" skills/next/SKILL.md 'report `implement` before it, with `--criterion <k>`, for a group its numbers joined with `,`'
  has "$r" skills/next/SKILL.md 'in a relaunch also `--round <k>`'
  # tail-round, at every place that adds it, only with a slot
  for f in skills/next/SKILL.md skills/fix/SKILL.md; do
    has "$r" "$f" 'With a slot, every fix round `<k>` of these, of "The code review" and of the extra review round also adds `--tail tail-round` with the value `round` (`<k>`)'
  done
  has "$r" skills/next/SKILL.md '`--tail tail-dispute-answered` and, with a slot, `--tail tail-round`'
  has "$r" skills/next/SKILL.md '`--tail tail-undone` and, with a slot, `--tail tail-round`'
  has "$r" skills/shared/testers-files.md 'only with a slot, `--tail tail-round`, its value `round` `<k>`'
  has "$r" skills/shared/testers-files.md 'only with a slot, `--tail tail-round`, the value `round` `<k>`'
  has "$r" skills/shared/code-review.md 'only with a slot, `--tail tail-round`, the value `round` `<k>`'
  has "$r" skills/shared/extra-round.md 'only with a slot, `--tail tail-round` with the value `round` `<k>`'
  has "$r" skills/spec/SKILL.md 'scripts/slot.sh" --report <step> --slot <n> --skill spec --role <role> --issue <n>'
  has "$r" skills/spec/SKILL.md 'scripts/step.sh" --issue <n> --slot <n> --skill spec --role <role> --step <step> [--round <r>]'
  row "$r" skills/spec/SKILL.md '`fix-round-<k>`' '--round <k>'
  row "$r" skills/spec/SKILL.md '`check-fix-<k>`' '--round check-<k>'
  row "$r" skills/spec/SKILL.md '`check-review-<k>`' '--round check-<k>'
  row "$r" skills/spec/SKILL.md '`spec-review`' '--round'
  has "$r" skills/spec/extra-round.md '--round <k>'
  lacks_in_dirs "$r" '--criterion' skills/spec
  # (4) the workflow skill: the paragraph, its exit codes, the gate points, and "the seven points" in the three skills
  has "$r" skills/workflow/parallel.md '**The step call**'
  has "$r" skills/workflow/parallel.md 'scripts/step.sh" --issue <n> [--slot <s> [--skill <skill> --role <role> --step <step> [--criterion <list>] [--round <r>]]] [--status "<status>" [--keep "<status>" | --again-after <seconds>]]'
  has "$r" skills/workflow/parallel.md '- **0**: go on.'
  has "$r" skills/workflow/parallel.md '- **3**: **A breach** below'
  has "$r" skills/workflow/parallel.md '- **1, 2, 4, 5 or 6**: its line starts with `Stopped: `'
  has "$r" skills/workflow/parallel.md 'A call that cannot run, or a non-zero exit without a `Stopped:` line: as 2'
  has "$r" skills/workflow/parallel.md 'in the step call that reports it'
  has "$r" skills/workflow/parallel.md "that report's step call"
  has "$r" skills/workflow/parallel.md 'in the step call that sets it'
  for f in skills/spec/SKILL.md skills/next/SKILL.md skills/fix/SKILL.md; do
    has "$r" "$f" 'the seven points'
  done
}

echo "== the skills as they are"
out=$(checks "$here")
[ -z "$out" ] || { printf '%s\n' "$out"; echo "test-step-calls: FAIL ($(printf '%s\n' "$out" | wc -l | tr -d ' ') checks)"; real=1; }

# a break case: a copy of skills/ with one change; the checks must fail and name the text
broke() { # broke <label> <expected text of a FAIL line> <file under skills/> <sed script, or "append:<text>">
  local label=$1 want=$2 file=$3 how=$4 d="$tmp/$1" got
  mkdir -p "$d"
  cp -R "$here/skills" "$d/"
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
broke item-edit-back "skills/fix/SKILL.md: still names: gh project item-edit" skills/fix/SKILL.md "append:Then run gh project item-edit --id <item id> to set the status."
broke again-after-gone "skills/next/parts.md: missing: --status \"<board.statuses.inProgress>\" --again-after 60" skills/next/parts.md 's/ --again-after 60//g'
broke step-call-gone "skills/shared/reporting.md: missing: scripts/step.sh\" --issue <n> --slot <n>" skills/shared/reporting.md 's#scripts/step\.sh#scripts/stepx.sh#g'
broke report-without-issue 'skills/spec/SKILL.md: missing: scripts/slot.sh" --report <step> --slot <n> --skill spec --role <role> --issue <n>' skills/spec/SKILL.md 's/(--report <step> --slot <n> --skill spec --role <role>) --issue <n>/\1/g'
broke step-call-without-round 'skills/spec/SKILL.md: missing: scripts/step.sh" --issue <n> --slot <n> --skill spec --role <role> --step <step> [--round <r>]' skills/spec/SKILL.md 's/ \[--round <r>\]//g'
broke spec-with-criterion "skills/spec/SKILL.md: still names: --criterion" skills/spec/SKILL.md "append:Report with --criterion 1."
broke implement-without-criterion 'skills/next/SKILL.md: missing: report `implement` before it, with `--criterion <k>`' skills/next/SKILL.md 's/`--criterion <k>`, for a group/for a group/'
broke relaunch-without-round 'reporting.md as implementer: missing: both flags, `--criterion <list> --round <k>`' skills/shared/reporting.md 's/`--criterion <list> --round <k>`/`--criterion <list>`/'
broke code-review-without-zero 'reporting.md as fixer: missing: a `code-review`' skills/shared/reporting.md 's/, `0` when none//'
broke tail-round-without-slot 'skills/shared/code-review.md: missing: only with a slot, `--tail tail-round`' skills/shared/code-review.md 's/only with a slot, `--tail tail-round`/`--tail tail-round`/'
broke spec-review-without-pr 'skills/spec/SKILL.md: missing: --status "<board.statuses.specReview>" --pr <pr>' skills/spec/SKILL.md 's/ --pr <pr>//g'
broke resume-without-landed-call 'skills/spec/resume.md: missing: approval.sh --issue <n> --landed --pr <pr>' skills/spec/resume.md 's/--landed --pr <pr>/--by-rule/g'

if [ "$real" = 0 ]; then
  echo "test-step-calls: ok"
else
  exit 1
fi
