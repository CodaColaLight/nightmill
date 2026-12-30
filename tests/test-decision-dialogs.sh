#!/usr/bin/env bash
# Tests for #561 (iteration 106): a question a skill asks the maintainer is a dialog (the harness's AskUserQuestion)
# with its options and their trade-offs. The skills are conversations, so only the contracts in the text are pinned:
# the section "Asking the maintainer" of the workflow skill, the allowed-tools line of the seven asking skills, the
# Dialog blocks of decision 4 (one "Dialog `<header>`: <question>" line, then 1 to 3 "- option" lines with Costs: and
# Typed:), the lines of today that must stay, and the lines that must be gone. Text is joined (newlines to spaces, runs
# of spaces made one) before it is searched; the blocks are read line by line. How the dialogs look and read is the
# manual check's. Usage: bash tests/test-decision-dialogs.sh [repository path]
set -uo pipefail
cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" || exit 1
fail=0

flat() { tr '\n' ' ' | sed -E 's/ +/ /g'; }
# iteration 120 (#547, decision 9): a line that left the skill is a record of scripts/lib/lines.txt; the skill names its key
rec() { bash scripts/line.sh --list 2> /dev/null | awk -F'\t' -v k="$1" '$1 == k { print $2 }'; }

need_in() {
  local label=$1 flatf=$2 text; shift 2
  for text in "$@"; do
    case "${flatf}" in
      *"${text}"*) ;;
      *) echo "FAIL: ${label} does not say the dialog item: ${text}"; fail=1 ;;
    esac
  done
}
need() { local f=$1; shift; if [ ! -f "$f" ]; then echo "FAIL: $f is missing"; fail=1; return; fi; need_in "$f" "$(flat < "$f")" "$@"; }
gone() {
  local f=$1 text flatf; shift
  [ -f "$f" ] || { echo "FAIL: $f is missing"; fail=1; return; }
  flatf=$(flat < "$f")
  for text in "$@"; do
    case "${flatf}" in
      *"${text}"*) echo "FAIL: ${f} still says: ${text}"; fail=1 ;;
    esac
  done
}
# section <file> <heading>: the text of a "## " section, up to the next "## " heading
section() { awk -v h="$2" '$0 == h { on = 1; next } /^## / { if (on) exit } on { print }' "$1"; }
need_sec() {
  local f=$1 heading=$2 sec text; shift 2
  sec=$(section "$f" "$heading" | flat)
  if [ -z "$sec" ]; then echo "FAIL: $f has no section: $heading"; fail=1; return; fi
  for text in "$@"; do
    case "${sec}" in
      *"${text}"*) ;;
      *) echo "FAIL: $f, section '$heading', does not say the dialog item: ${text}"; fail=1 ;;
    esac
  done
}

WA=skills/workflow/asking.md
WP=skills/workflow/picking.md
WF=skills/workflow/findings.md
S=skills/spec/SKILL.md
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
STORY=skills/story/SKILL.md
BUG=skills/bug/SKILL.md
RETRO=skills/retro/SKILL.md
INIT=skills/init/SKILL.md
ASK="$STORY $BUG $RETRO $INIT $S $N $F"
SEC='## Asking the maintainer'

echo "== every question is a dialog with the harness's question tool"
need_sec "$WA" "$SEC" 'AskUserQuestion' 'at most 4 questions in one call' "at most 3 options of the skill's own" \
  'line.sh workflow.more-options'
need_in "record workflow.more-options" "$(rec workflow.more-options)" 'More options than a dialog holds ({k}): answer in the chat.'
for f in $ASK; do
  line=$(grep -m1 '^allowed-tools:' "$f" 2>/dev/null || true)
  case "$line" in
    *', AskUserQuestion, Bash(printenv NIGHTMILL_RUN_STARTED)') ;;
    *) echo "FAIL: $f: allowed-tools does not end with: , AskUserQuestion, Bash(printenv NIGHTMILL_RUN_STARTED)" ;  fail=1 ;;
  esac
done
for name in workflow check triage status models control; do
  f=skills/$name/SKILL.md
  [ -f "$f" ] || continue
  tools_line=$(grep -m1 '^allowed-tools:' "$f" 2>/dev/null || true)
  case "$tools_line" in
    *AskUserQuestion*) echo "FAIL: $f asks nothing but names AskUserQuestion in allowed-tools"; fail=1 ;;
  esac
done
for f in $STORY $BUG $RETRO $INIT $S $N; do
  if ! grep -qE '^[[:space:]]*Dialog `' "$f"; then echo "FAIL: $f has no Dialog line"; fail=1; fi
done
need "$F" 'Asking the maintainer' 'the `Tie` dialog of the workflow skill'
gone "$F" 'ask the maintainer on a tie'
need "$WP" 'Dialog `Tie`: Which of the <k> tied issues'
for f in skills/workflow/*.md; do gone "$f" 'On a tie ask the maintainer which'; done
need "$STORY" 'Dialog `Duplicate`:'
need "$BUG" 'Dialog `Duplicate`:' 'Dialog `Story or bug`:' 'Dialog `Bug draft`:'
need "$RETRO" 'Dialog `Scope`: Which retrospective?'
need "$S" 'Dialog `Budget`:'
need "$N" 'Dialog `Budget`:'
need "$INIT" 'Dialog `Plan`:'
need "$WF" 'Dialog `Extra round`:' 'Dialog `Finding <i>`:'

echo "== the blocks: costs, 1 to 3 options, a header of at most 12 characters, the recommendation, no merge"
for f in skills/*/*.md; do  # iteration 110 (#537): the reference files too
  out=$(awk -v f="$f" '
    function close_block() {
      if (inb && (n < 1 || n > 3)) print "FAIL: " f ": the Dialog line \"" hdr "\" is followed by " n " option lines, not 1 to 3"
      inb = 0
    }
    /^[[:space:]]*Dialog `/ {
      close_block()
      line = $0; sub(/^[[:space:]]*Dialog `/, "", line)
      hdr = line; sub(/`.*/, "", hdr)
      if (length(hdr) > 12) print "FAIL: " f ": the header \"" hdr "\" has more than 12 characters"
      inb = 1; n = 0; next
    }
    /^[[:space:]]*- option `/ {
      n++
      line = $0; sub(/^[[:space:]]*- option `/, "", line)
      label = line; sub(/`.*/, "", label)
      rest = line; sub(/^[^`]*`/, "", rest)
      if (index($0, " Costs: ") == 0) print "FAIL: " f ": the option \"" label "\" has no \" Costs: \""
      if (index($0, "Typed: `") == 0) print "FAIL: " f ": the option \"" label "\" has no \"Typed: `\""
      if (!inb) print "FAIL: " f ": the option \"" label "\" is under no Dialog line"
      if (index(rest, "(Recommended)") > 0) print "FAIL: " f ": the option \"" label "\" has the mark outside its label"
      if (index(label, "(Recommended)") > 0 && n != 1) print "FAIL: " f ": the option \"" label "\" is marked recommended but is not the first"
      ll = tolower(label)
      if (ll ~ /merge|ready|approve|admin/) print "FAIL: " f ": the option label \"" label "\" names merge, ready, approve or admin"
      d = $0; gsub(/auto-merge/, "", d); gsub(/not a merge/, "", d)
      if (index(d, "merge") > 0) print "FAIL: " f ": the option \"" label "\" leads to a merge"
      next
    }
    { close_block() }
    END { close_block() }
  ' "$f")
  if [ -n "$out" ]; then printf '%s\n' "$out"; fail=1; fi
done
need_sec "$WA" "$SEC" 'is the first line and its label ends ` (Recommended)`'
# every skill that asks has at least one option line to read (a Dialog line with none is caught above)
for f in $STORY $BUG $RETRO $INIT $S $N; do
  grep -qE '^[[:space:]]*- option `' "$f" || { echo "FAIL: $f has no option line"; fail=1; }
done

echo "== decisions open at the same point are shown together, one dialog per decision"
need_sec "$WA" "$SEC" 'Each decision is one question of the call' 'Decisions open at the same point'
need "$WF" 'all in one call, more than 4 in calls of 4'
need "$BUG" 'Dialog `Area`: Which area?' 'Dialog `Priority`: Which priority?' 'one call of two dialogs'
gone "$BUG" 'Which area? Answer one of:' 'Which priority? Answer one of:'

echo "== the chat is one more option and the typed answers of today still work"
need_sec "$WA" "$SEC" 'Answer in the chat' 'Answer with the number or the label, or as before:'

echo "== a finding that needs a decision is asked and the run goes on with the answer"
need "$WF" 'Decided by the maintainer: <label>: <description>' 'the answers are its acceptance' \
  'line.sh workflow.no-extra-round-decisions'
need_in "record workflow.no-extra-round-decisions" "$(rec workflow.no-extra-round-decisions)" \
  'No extra round: PR #{pr} stays as it was opened, with auto-merge off; the decisions are recorded on it.'
for f in skills/spec/extra-round.md skills/shared/extra-round.md; do need "$f" 'Decided by the maintainer:'; done  # iteration 110 (#537)

echo "== the decision, its options and the answer are recorded"
need_sec "$WA" "$SEC" 'Decision record (/nightmill:<skill>, <the point>)' 'gh pr comment <pr> --body-file' \
  'gh issue comment <n> --body-file' 'line.sh workflow.not-recorded' \
  'line.sh workflow.decision-record-not-posted'
need_in "record workflow.not-recorded" "$(rec workflow.not-recorded)" 'Not recorded on GitHub: this run works on no issue or pull request.'
need_in "record workflow.decision-record-not-posted" "$(rec workflow.decision-record-not-posted)" 'The decision record could not be posted:'
for f in $STORY $BUG $RETRO; do need "$f" 'Decision record'; done

echo "== when no person can answer, the run behaves as today"
need_sec "$WA" "$SEC" 'printenv NIGHTMILL_RUN_STARTED' 'a `claude -p` run outside the driver' \
  'never in place of a `Not filed: no one to answer ...` line'
need "$S" 'line.sh workflow.going-on-without-asking'
need "$N" 'line.sh workflow.going-on-without-asking'
need "$WA" 'line.sh workflow.going-on-without-asking'
need_in "record workflow.going-on-without-asking" "$(rec workflow.going-on-without-asking)" 'Going on without asking: no one can answer in a driver step (#{n}).'
need "$STORY" 'a headless run such as' \
  'Not filed: no one to answer whether #<n> is the same story. Run /story in a session with the maintainer.'
need "$BUG" 'a headless run such as' \
  'Not filed: no one to answer whether #<n> is the same bug. Run /nightmill:bug in a session with the maintainer.' \
  'Not filed: no one to accept the draft. Run /nightmill:bug in a session with the maintainer.'
need skills/fix/batch.md 'proposes no extra round'  # iteration 110 (#537): batch mode is a reference file
need "$WF" 'Decision needed:' 'Answer `extra round` to run it now'

echo "== no option sets Ready or Approved or merges what the rules withhold"
need_sec "$WA" "$SEC" 'No option leads to setting Ready or Approved'
need "$WF" 'a revision is the next step, not a merge' 'waits for a decision, not a merge'

echo "== where the harness has no dialog the question is printed as numbered lines"
need_sec "$WA" "$SEC" 'Question: <the question>' '1. <label>: <description>' \
  '<k>. Answer in the chat: say it in your own words.'

echo "== every question of decision 12 is a dialog, the recommendation is where the spec puts it"
need "$INIT" 'Dialog `Setting`: Keep <the proposed value> for <key>?'
need "$INIT" 'Dialog `Standards`: Draft a standards file for each area from the code?'
need "$STORY" 'Dialog `Epic`: Which epic does this story belong to?' 'Dialog `New epic`: Create the epic' \
  'Dialog `Story draft`: File this story as drafted?'
gone "$STORY" 'Show the draft to the maintainer and adjust'
# the first option line after a Dialog line: first_opt <file> <header>
first_opt() { awk -v h="Dialog \`$2\`" 'index($0, h) { on = 1; next } on && /^[[:space:]]*- option `/ { print; exit }' "$1"; }
for pair in "$INIT:Setting:Keep (Recommended)" "$INIT:Plan:Apply all (Recommended)" "$INIT:Standards:Draft them (Recommended)" "$WF:Extra round:Extra round (Recommended)"; do
  f=${pair%%:*}; rest=${pair#*:}; hdr=${rest%%:*}; want=${rest#*:}
  case "$(first_opt "$f" "$hdr")" in
    *"- option \`${want}\`"*) ;;
    *) echo "FAIL: $f: the first option of Dialog \`${hdr}\` is not \`${want}\`"; fail=1 ;;
  esac
done
# no recommendation where the skill has none: Duplicate (story, bug), Story or bug, Scope carry no mark
for f in $STORY $BUG $RETRO; do gone "$f" '(Recommended)'; done

if [ "$fail" -ne 0 ]; then exit 1; fi
echo "OK"
