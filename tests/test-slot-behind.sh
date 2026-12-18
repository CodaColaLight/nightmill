#!/usr/bin/env bash
# Tests for #325 (iteration 95): the skills that take a slot pass the take's `Behind: ` line on. A text test: it checks
# the line the skills name and the rule's parts (a repeat in the session's output, the line in the prompt of every
# role), not the prose around them. Text is joined (newlines to spaces, runs of spaces made one) and matched with
# case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
W=skills/workflow/parallel.md
N=skills/next/SKILL.md
F=skills/fix/SKILL.md
P=skills/spec/SKILL.md

bad() { echo "FAIL: $1"; fail=1; }
join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }
has() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: text is empty"; return; }
  case "$t" in *"$s"*) ;; *) bad "$label: missing: $s" ;; esac
}

# region <file> <start-prefix> <end-prefix>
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

parallel=$(join "$(cat "$W" 2>/dev/null)")
has "workflow Parallel work: the line" "$parallel" 'Behind: '
has "workflow Parallel work: after the take's own line" "$parallel" 'is yours'
has "workflow Parallel work: repeated in the session's output" "$parallel" 'unchanged'
# iteration 121 (#548): the line is the behind value of every prompt call
has "workflow Parallel work: goes into the prompt of every role" "$parallel" 'value of every prompt call'
has "workflow Parallel work: a later take replaces it" "$parallel" 'later take'

has "next names the Behind line" "$(join "$(cat "$N" 2>/dev/null)")" 'Behind: '
has "fix names the Behind line" "$(join "$(cat "$F" 2>/dev/null)")" 'Behind: '
has "spec names the Behind line" "$(join "$(cat "$P" 2>/dev/null)")" 'Behind: '
# iteration 121 (#548): the writer's prompt is the template templates/prompts/spec-writer.md
has "spec writer prompt keeps the conditional up-to-date clause" "$(join "$(cat templates/prompts/spec-writer.md 2>/dev/null)")" 'up to date with {base}'

if [ "$fail" = 0 ]; then echo "OK: test-slot-behind"; fi
exit "$fail"
