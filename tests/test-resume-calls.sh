#!/usr/bin/env bash
# Tests for #543 (iteration 116, decisions 9 to 11 and "Tests"): /next and /spec decide where a resumed run goes with one
# call of scripts/resume.sh and no longer carry the tables of rows that decide it, and the script changes nothing. A
# contract test over the commands the skills give (the flags of each call, the exit codes it names, the fetch right
# before it) and the commands the script must never hold; the behaviour of the script is tests/smoke-resume.sh. Each
# check has a break case: the same check run on a copy of skills/ and scripts/resume.sh with one thing broken must fail.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
here=$(pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-resume-calls.XXXXXX")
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
rows_of() { # rows_of <root> <file>: the row ids of the "| Row | Then |" tables, in order, space separated; the number of tables first
  local f=$1/$2 line id tables=0 ids=""
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '| Row | Then |'*) tables=$((tables + 1)) ;;
      '| N'* | '| S'* | '| R'*)
        id=${line#'| '}
        id=${id%% *}
        ids="$ids $id" ;;
    esac
  done < "$f"
  printf '%s%s' "$tables" "$ids"
}

named() { # named <file> <text> <ERE> <what>
  local hit
  hit=$(printf '%s\n' "$2" | grep -cE -- "$3")
  [ "$hit" != 0 ] || bad "$1: missing: $4"
}

checks() {
  local r=$1 f t seg n s
  errs=0
  # (1) each resume file holds The resume call: the command, the four exit codes, the fetch right before it
  for s in next spec; do
    f=skills/$s/resume.md
    has "$r" "$f" '**The resume call**'
    has "$r" "$f" "scripts/resume.sh\" --skill $s --issue <n> --status \""
    t=$(text_of "$r" "$f")
    seg=$(tail_from "$t" '**The resume call**')
    for n in '- **0**' '- **5**' '- **6**' '- **2**'; do
      case "$seg" in *"$n"*) ;; *) bad "$f: The resume call lacks the exit code $n" ;; esac
    done
    before "$f: the fetch comes before the call" "$seg" 'git fetch origin' "scripts/resume.sh\" --skill $s"
  done
  has "$r" skills/next/resume.md '--spec <the spec> --criteria <c>'
  # (2) neither resume file carries the tables, the listings or the refusals of today
  for f in skills/next/resume.md skills/spec/resume.md; do
    for n in '| Found | Resumes at |' 'git for-each-ref' 'closingIssuesReferences' '--status --porcelain' 'Resuming #<n> at' \
      'has more than one branch of' 'was closed without a merge' 'but no commit on its branch' \
      'has more than one stash entry' 'nothing to continue'; do
      lacks "$r" "$f" "$n"
    done
  done
  # (3) the tables of rows: exactly the rows that act, in order
  t=$(rows_of "$r" skills/next/resume.md)
  # N7 is a row that acts in a run on a grant (iteration 148)
  case "$t" in
    "1 N1 N2a N6 N8 N9" | "1 N1 N2a N6 N7 N8 N9") ;;
    *) bad "skills/next/resume.md: the tables are [$t], [1 N1 N2a N6 N8 N9], with or without N7 after N6, expected (the number of '| Row | Then |' tables, then the rows)" ;;
  esac
  t=$(rows_of "$r" skills/spec/resume.md)
  [ "$t" = "2 S1 S2 S4 S5 S6 R1 R2" ] || bad "skills/spec/resume.md: the tables are [$t], [2 S1 S2 S4 S5 S6 R1 R2] expected (the number of '| Row | Then |' tables, then the rows)"
  # (4) the step-1 bullets and picking rule 4 name the call
  t=$(text_of "$r" skills/next/SKILL.md)
  seg=$(tail_from "$t" 'At In progress or Review')
  seg=${seg:0:900}
  case "$seg" in *'**The resume call**'*) ;; *) bad "skills/next/SKILL.md: the step-1 bullet 'At In progress or Review' does not name **The resume call**" ;; esac
  t=$(text_of "$r" skills/spec/SKILL.md)
  seg=$(tail_from "$t" 'At Spec or Spec review')
  seg=${seg:0:900}
  case "$seg" in *'**The resume call**'*) ;; *) bad "skills/spec/SKILL.md: the step-1 bullet 'At Spec or Spec review' does not name **The resume call**" ;; esac
  has "$r" skills/workflow/picking.md 'scripts/resume.sh'
  # (6) iteration 148 (#528): a granted /fix continues by skills/fix/resume.md; /fix and /next set files aside with
  # tester-files.sh. Only commands, flags and row ids.
  f=skills/fix/resume.md
  if [ ! -f "$r/$f" ]; then
    bad "$f does not exist"
  else
    t=$(text_of "$r" "$f")
    named "$f" "$t" 'resume\.sh"? --skill fix --issue <n> --status ' 'resume.sh --skill fix --issue <n> --status <status>'
    for n in F1 F2 F3 F4 F5 F6; do
      grep -q "^| $n " "$r/$f" || bad "$f: no table row $n"
    done
    named "$f" "$t" 'pr-body\.sh"? --start [^`]*--again' 'pr-body.sh --start with --again'
    printf '%s\n' "$t" | grep -oE 'pr-body\.sh"? --start [^`]*' > "$tmp/starts.txt"
    grep -qv -- '--again' "$tmp/starts.txt" || bad "$f: missing: pr-body.sh --start without --again"
    named "$f" "$t" 'merge --no-edit origin/<git\.baseBranch>' 'merge --no-edit origin/<git.baseBranch>'
    for n in --check --restore --list; do
      named "$f" "$t" "tester-files\\.sh\"? $n" "tester-files.sh $n"
    done
  fi
  t=$(text_of "$r" skills/next/SKILL.md)' '$(text_of "$r" skills/next/resume.md)
  for n in --check --restore --list; do
    named "skills/next" "$t" "tester-files\\.sh\"? $n" "tester-files.sh $n"
  done
  # (5) the script changes nothing: it holds no command that fetches, switches, branches, pops, commits, pushes, posts,
  # edits, takes, reports, reaps, releases or abandons a slot, or runs the gate or a step call. The refusal line that
  # tells the maintainer to free a slot with "slot --abandon <s>" is text, not a call.
  f=scripts/resume.sh
  if [ ! -f "$r/$f" ]; then
    bad "$f does not exist"
  else
    # the text is joined and the phrase removed by sed once, then searched by grep -F in a file (a substitution or a case
    # over the 35 KB text is minutes in bash 3.2 with a UTF-8 locale)
    join "$(cat "$r/$f")" | sed 's/slot --abandon//g' > "$tmp/script-text.txt"
    for n in 'git fetch' 'git switch' 'git branch ' 'stash pop' 'stash push' 'git commit' 'git push' 'pr create' 'pr edit' \
      'pr comment' 'pr merge' 'issue edit' 'issue comment' '--take' '--report' '--reap' '--release' '--abandon' 'step.sh' 'gate.sh'; do
      if grep -qF -- "$n" "$tmp/script-text.txt"; then bad "$f: names: $n"; fi
    done
  fi
}

echo "== the skills and the script as they are"
out=$(checks "$here")
[ -z "$out" ] || { printf '%s\n' "$out"; echo "test-resume-calls: FAIL ($(printf '%s\n' "$out" | wc -l | tr -d ' ') checks)"; real=1; }

# a break case: a copy of skills/ and scripts/resume.sh with one change; the checks must fail and name the text
broke() { # broke <label> <expected text of a FAIL line> <file> <sed script, or "append:<text>">
  local label=$1 want=$2 file=$3 how=$4 d="$tmp/$1" got
  mkdir -p "$d/scripts"
  cp -R "$here/skills" "$d/"
  if [ -f "$here/scripts/resume.sh" ]; then cp "$here/scripts/resume.sh" "$d/scripts/"; fi
  case "$how" in
    append:*) printf '\n%s\n' "${how#append:}" >> "$d/$file" ;;
    *) sed -E "$how" "$d/$file" > "$d/new" && mv "$d/new" "$d/$file" ;;
  esac
  if [ -f "$here/$file" ] && cmp -s "$here/$file" "$d/$file"; then echo "FAIL: break case $label: the change did not apply"; real=1; return; fi
  got=$(checks "$d")
  case "$got" in
    *"$want"*) ;;
    *) echo "FAIL: break case $label: the checks did not fail with '$want': [$got]"; real=1 ;;
  esac
}
real=${real:-0}
echo "== break cases"
broke call-gone-next "skills/next/resume.md: missing: **The resume call**" skills/next/resume.md 's#\*\*The resume call\*\*#**The call**#g'
broke call-gone-spec "skills/spec/resume.md: missing: scripts/resume.sh\" --skill spec --issue <n> --status \"" skills/spec/resume.md 's#scripts/resume\.sh" --skill spec#scripts/resumex.sh" --skill spec#g'
broke exit-code-gone "skills/next/resume.md: The resume call lacks the exit code - **6**" skills/next/resume.md 's#- \*\*6\*\*#- **66**#g'
broke fetch-gone "skills/spec/resume.md: the fetch comes before the call: missing: git fetch origin" skills/spec/resume.md 's#git fetch origin#git fetch#g'
broke listing-back "skills/next/resume.md: still names: git for-each-ref" skills/next/resume.md "append:List the branches with git for-each-ref refs/heads."
broke table-back "skills/spec/resume.md: still names: | Found | Resumes at |" skills/spec/resume.md "append:| Found | Resumes at |"
broke refusal-back "skills/next/resume.md: still names: has more than one stash entry" skills/next/resume.md "append:#<n> has more than one stash entry."
broke row-added "skills/next/resume.md: the tables are" skills/next/resume.md "append:| N7 | the slot's tree not clean | refused |"
broke row-gone "skills/spec/resume.md: the tables are" skills/spec/resume.md 's#^\| S2 \|#| S2x |#'
broke bullet-next "skills/next/SKILL.md: the step-1 bullet" skills/next/SKILL.md 's#\*\*The resume call\*\*#The resume paragraph#g'
broke bullet-spec "skills/spec/SKILL.md: the step-1 bullet" skills/spec/SKILL.md 's#\*\*The resume call\*\*#The resume paragraph#g'
broke picking-rule "skills/workflow/picking.md: missing: scripts/resume.sh" skills/workflow/picking.md 's#scripts/resume\.sh#the resume script#g'
# the script holds none of these: <text appended to a copy of the script>|<the name the check gives it>
while IFS='|' read -r w key; do
  broke "script-holds-$(printf '%s' "$w" | tr -c 'A-Za-z0-9\n' '-')" "scripts/resume.sh: names: $key" scripts/resume.sh "append:$w"
done <<'LIST'
git fetch origin|git fetch
git switch main|git switch
git branch -D x|git branch 
git stash pop|stash pop
git stash push|stash push
git commit -m x|git commit
git push origin x|git push
gh pr create|pr create
gh pr edit 1|pr edit
gh pr comment 1|pr comment
gh pr merge 1|pr merge
gh issue edit 1|issue edit
gh issue comment 1|issue comment
bash slot.sh --take x|--take
bash slot.sh --report x|--report
bash slot.sh --reap|--reap
bash slot.sh --release 1|--release
bash slot.sh --abandon 1|--abandon
bash step.sh --issue 1|step.sh
bash gate.sh --issue 1|gate.sh
LIST

if [ "$real" = 0 ]; then
  echo "test-resume-calls: ok"
else
  exit 1
fi
