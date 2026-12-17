#!/usr/bin/env bash
# Tests for #145 (iteration 46): after enabling auto-merge, /next, /fix and /spec watch the pull request's
# checks and fix a red one within review.maxFixRounds. Only the contracts are checked: the config keys and their
# schema values, the commands and their flags, the commands that must not appear, the prefixes other lines parse
# (`Check fix round `, `Checks of PR #<pr> are red`, `Checks of PR #<pr> are not watched`) and the step names passed to
# --report; the sentences of the watch, its warnings and hand-over reasons are the reviewers' (iteration 76). Text is
# joined (newlines to spaces, runs of spaces made one) before it is searched.
# Iteration 115 (#542, decisions 4 and 9): the session makes one watch call, scripts/watch-checks.sh, where it watched by
# itself; the section "the watch call" below pins the contract (the command and its flags, the exit codes the skill
# names, the shell tool's timeout, where `gh pr checks` and the log's `gh api` may still be named, and that no skill has
# the session report `watch-checks` itself). The behaviour of the script is tests/smoke-watch-checks.sh. Each of those
# checks has a break case: the same checks run on a copy of skills/ with one thing broken must fail.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0

flat() { tr '\n' ' ' < "$1" | sed -E 's/ +/ /g'; }

# need <file> <text>...: each text must be in the joined file
need() {
  local f=$1 text flatf; shift
  flatf=$(flat "$f")
  for text in "$@"; do
    case "${flatf}" in
      *"${text}"*) ;;
      *) echo "FAIL: ${f} does not say the watch item: ${text}"; fail=1 ;;
    esac
  done
}

# iteration 120 (#547, decision 9): a line that left the skill is a record of scripts/lib/lines.txt; the skill names its key
need_rec() { # need_rec <key> <text>...: the record of the key holds each text
  local k=$1 rec text; shift
  rec=$(bash scripts/line.sh --list 2> /dev/null | awk -F'\t' -v k="$k" '$1 == k { print $2 }')
  for text in "$@"; do
    case "$rec" in *"$text"*) ;; *) echo "FAIL: the record $k of scripts/lib/lines.txt does not say the watch item: $text"; fail=1 ;; esac
  done
}

W=skills/workflow/ci.md
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
S=skills/spec/SKILL.md

echo "== a red pull request is fixed within bounds"

# The keys, the commands and the parsed lines of the workflow skill
need "$W" \
  'review.watchChecksMinutes' 'review.maxFixRounds' 'worktrees.stalledAfterMinutes' \
  'gh pr checks <pr> --watch --fail-fast --interval 30' \
  'gh pr checks <pr> --json name,bucket,link,workflow' \
  'actions/jobs/<job>/logs' \
  '--allow-escape-sequences' \
  'startswith("Check fix round ")' \
  '--add-label blocked' \
  'line.sh workflow.checks-red-handover' \
  'line.sh workflow.checks-not-watched-handover'
need_rec workflow.checks-red-handover 'Checks of PR #{pr} are red'
need_rec workflow.checks-not-watched-handover 'Checks of PR #{pr} are not watched'
need_rec workflow.check-fix-round-comment 'Check fix round '

# The step names passed to --report and the comment prefix of a round
need "$N" '| `session` | `watch-checks` |' 'check-fix-<k>' 'check-review-<k>' 'handed-over' 'line.sh next.check-fix-round-comment-implementer'
need "$F" '| `session` | `watch-checks` |' 'check-fix-<k>' 'check-review-<k>' 'handed-over' 'line.sh fix.check-fix-round-comment-fixer'
need "$S" 'line.sh spec.check-fix-round-comment-specwriter' '"docs: iteration <N> spec (#<issue>), check fix round <k>"'
need_rec next.check-fix-round-comment-implementer 'Check fix round '
need_rec fix.check-fix-round-comment-fixer 'Check fix round '
need_rec spec.check-fix-round-comment-specwriter 'Check fix round '

# No skill forces a merge
for f in skills/*/*.md; do
  flatf=$(flat "$f")
  case "${flatf}" in
    *"gh pr merge --admin"*) echo "FAIL: ${f} forces a merge"; fail=1 ;;
  esac
done

# The key (criterion 1)
case "$(flat schema/nightmill.schema.json)" in
  *'"watchChecksMinutes": { "type": "integer", "minimum": 1, "default": 30,'*) ;;
  *) echo "FAIL: schema/nightmill.schema.json does not carry the key review.watchChecksMinutes"; fail=1 ;;
esac
case "$(flat templates/nightmill.example.json)" in
  *'"watchChecksMinutes": 30'*) ;;
  *) echo "FAIL: templates/nightmill.example.json does not carry the key review.watchChecksMinutes"; fail=1 ;;
esac
case "$(flat README.md)" in
  *'| `review.watchChecksMinutes` |'*) ;;
  *) echo "FAIL: README.md does not carry the key review.watchChecksMinutes"; fail=1 ;;
esac

# The command forms: every command has a run permission already
for f in skills/*/*.md; do
  flatf=$(flat "$f")
  for text in 'gh run view' '--log-failed' '`sleep ' 'git -C <checkout>'; do
    case "${flatf}" in
      *"${text}"*) echo "FAIL: ${f} runs a command that has no run permission: ${text}"; fail=1 ;;
    esac
  done
done
need "$W" 'git -C <slot path> push -u origin <branch>' 'git push -u origin <branch>'

# No comment while the checks still run
for f in skills/*/*.md; do
  flatf=$(flat "$f")
  text='--body "Checks of PR #<pr> were still running'
  case "${flatf}" in
    *"${text}"*) echo "FAIL: ${f} comments where no rule asks for it"; fail=1 ;;
  esac
done

echo "== the watch call: the skills call scripts/watch-checks.sh where they watched by themselves (criterion 5)"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-watch-checks.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
here=$(pwd)

# wc_checks <root>: the checks of the watch call on the skills of <root>; the FAIL lines go to standard output
wc_checks() {
  local r=$1 f t flatf
  wc_has() { # wc_has <file> <text>
    local ff=$r/$1
    [ -f "$ff" ] || { echo "FAIL: $1 does not exist"; return; }
    case "$(flat "$ff")" in *"$2"*) ;; *) echo "FAIL: $1: missing: $2" ;; esac
  }
  # ci.md: the paragraph, the command with its flags, the shell tool's timeout and the exit codes it acts on
  wc_has skills/workflow/ci.md '**The watch call**'
  wc_has skills/workflow/ci.md 'scripts/watch-checks.sh" --pr <pr> --issue <n> --skill'
  wc_has skills/workflow/ci.md '600000'
  for t in '- **0**' '- **5**' '- **6**' '- **7**' '- **8**' '- **9** or **10**'; do
    wc_has skills/workflow/ci.md "$t"
  done
  # the three skills make the watch call, each with its own --skill
  wc_has skills/next/SKILL.md 'scripts/watch-checks.sh" --pr <pr> --issue <issue> --skill next'
  wc_has skills/fix/SKILL.md 'scripts/watch-checks.sh" --pr <pr> --issue <issue> --skill fix'
  wc_has skills/spec/SKILL.md 'scripts/watch-checks.sh" --pr <pr> --issue <issue> --skill spec'
  # the gate's point 5 names the script for a watch call
  wc_has skills/workflow/parallel.md 'scripts/watch-checks.sh'
  # the commands of the watch run inside the script: no other skill file names them
  for f in "$r"/skills/*/*.md; do
    case "${f#"$r"/}" in skills/workflow/ci.md) continue ;; esac
    flatf=$(flat "$f")
    for t in 'gh pr checks' 'actions/jobs/'; do
      case "$flatf" in *"$t"*) echo "FAIL: ${f#"$r"/}: names $t, which only the watch call runs" ;; esac
    done
  done
  # no skill tells the session to report watch-checks itself (the watch call makes the step call)
  for f in "$r"/skills/*/*.md; do
    flatf=$(flat "$f")
    for t in 'of each watch call is the step call' 'the pull request or a watch call, or sets a status' '`pull-request`, `watch-checks`' 'report it before each watch call'; do
      case "$flatf" in *"$t"*) echo "FAIL: ${f#"$r"/}: still has the session report watch-checks: $t" ;; esac
    done
  done
  wc_has skills/shared/reporting.md 'the watch call makes it itself'
  wc_has skills/spec/SKILL.md 'the watch call makes it itself'
}

out=$(wc_checks "$here")
if [ -n "$out" ]; then printf '%s\n' "$out"; fail=1; fi

# a break case: a copy of skills/ with one change; the checks must fail and name the text
wc_broke() { # wc_broke <label> <expected text of a FAIL line> <file under skills/> <sed script, or "append:<text>">
  local label=$1 want=$2 file=$3 how=$4 d="$tmp/$1" got
  mkdir -p "$d"
  cp -R "$here/skills" "$d/"
  case "$how" in
    append:*) printf '\n%s\n' "${how#append:}" >> "$d/$file" ;;
    *) sed -E "$how" "$d/$file" > "$d/new" && mv "$d/new" "$d/$file" ;;
  esac
  if cmp -s "$here/$file" "$d/$file"; then echo "FAIL: break case $label: the change did not apply"; fail=1; return; fi
  got=$(wc_checks "$d")
  case "$got" in
    *"$want"*) ;;
    *) echo "FAIL: break case $label: the checks did not fail with '$want': [$got]"; fail=1 ;;
  esac
}
echo "== the watch call: break cases"
wc_broke exit-six-gone "skills/workflow/ci.md: missing: - **6**" skills/workflow/ci.md 's/- \*\*6\*\*/- **66**/g'
wc_broke exit-nine-gone "skills/workflow/ci.md: missing: - **9** or **10**" skills/workflow/ci.md 's/- \*\*9\*\* or \*\*10\*\*/- **9**/g'
wc_broke timeout-gone "skills/workflow/ci.md: missing: 600000" skills/workflow/ci.md 's/600000/60000/g'
wc_broke call-gone-in-ci "skills/workflow/ci.md: missing: scripts/watch-checks.sh\" --pr <pr> --issue <n> --skill" skills/workflow/ci.md 's#scripts/watch-checks\.sh#scripts/other.sh#g'
wc_broke call-gone-in-next "skills/next/SKILL.md: missing: scripts/watch-checks.sh\" --pr <pr> --issue <issue> --skill next" skills/next/SKILL.md 's#scripts/watch-checks\.sh#scripts/other.sh#g'
wc_broke call-gone-in-fix "skills/fix/SKILL.md: missing: scripts/watch-checks.sh\" --pr <pr> --issue <issue> --skill fix" skills/fix/SKILL.md 's#scripts/watch-checks\.sh#scripts/other.sh#g'
wc_broke call-gone-in-spec "skills/spec/SKILL.md: missing: scripts/watch-checks.sh\" --pr <pr> --issue <issue> --skill spec" skills/spec/SKILL.md 's#scripts/watch-checks\.sh#scripts/other.sh#g'
wc_broke parallel-point-five "skills/workflow/parallel.md: missing: scripts/watch-checks.sh" skills/workflow/parallel.md 's#scripts/watch-checks\.sh#scripts/other.sh#g'
wc_broke checks-in-a-skill "skills/fix/SKILL.md: names gh pr checks" skills/fix/SKILL.md 'append:Then run gh pr checks <pr> --watch yourself.'
wc_broke log-in-a-skill "skills/next/SKILL.md: names actions/jobs/" skills/next/SKILL.md 'append:Then fetch repos/<owner>/<repo>/actions/jobs/<job>/logs yourself.'
wc_broke report-by-session "skills/shared/reporting.md: still has the session report watch-checks: of each watch call is the step call" skills/shared/reporting.md 'append:A report just before a launch of each watch call is the step call.'
wc_broke gate-sentence-back "still has the session report watch-checks: the pull request or a watch call, or sets a status" skills/next/SKILL.md 'append:(where it reports a launch, the manual check, the pull request or a watch call, or sets a status)'
wc_broke point-five-report "still has the session report watch-checks: \`pull-request\`, \`watch-checks\`" skills/workflow/parallel.md 'append:(where the session reports a step there (`pull-request`, `watch-checks`), the gate is that report'"'"'s step call;)'
wc_broke report-before-watch "still has the session report watch-checks: report it before each watch call" skills/spec/SKILL.md 'append:(report it before each watch call)'
wc_broke makes-it-itself-gone "skills/shared/reporting.md: missing: the watch call makes it itself" skills/shared/reporting.md 's/the watch call makes it itself/the session makes it/g'

[ "${fail}" = 0 ] && echo "WATCH CHECKS OK" || { echo "WATCH CHECKS FAILED"; exit 1; }
