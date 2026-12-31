#!/usr/bin/env bash
# Tests for #149 (iteration 99): /next makes a story one acceptance criterion at a time. A fresh implementer per
# criterion commits it on a green check with a message that names it, the session pushes the branch after each
# checkpoint, six checkpoints in one run end in a clean stop, and step 5 merges the base into a branch already pushed.
# A text test: it checks commands, lines another step parses and the order of the parts, not the prose around them.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0
W=skills/workflow/SKILL.md
N=skills/next/SKILL.md
I=skills/init/SKILL.md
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
lacks() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: text is empty"; return; }
  case "$t" in *"$s"*) bad "$label: has: $s" ;; esac
}
# hasany <label> <text> <alternative>...: at least one alternative is in the text
hasany() {
  local label=$1 t=$2 s; shift 2
  for s in "$@"; do
    case "$t" in *"$s"*) return 0 ;; esac
  done
  bad "$label: none of: $*"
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

next=$(join "$(cat "$N" 2>/dev/null)")
resume_sh=$(join "$(cat scripts/resume.sh 2>/dev/null)")  # iteration 116 (#543): where a run resumes is decided by scripts/resume.sh
# iteration 112 (#539): "The tester's files" is one file both skills read; the text only /next has is the file with the
# role implementer applied (the alternatives of the other role dropped)
next_shared=$(join "$(bash tests/shared-step.sh skills/shared/testers-files.md implementer 2>/dev/null)")
init=$(join "$(cat "$I" 2>/dev/null)")
readme=$(join "$(cat "$R" 2>/dev/null)")
work=$(join "$(cat "$W" 2>/dev/null)")
cp_raw=$(region "$N" '## The checkpoints' '## The tester')
cp=$(join "$cp_raw")
# iteration 121 (#548): the criterion paragraph and the implementer's prompt are templates; the skill names them
tc=$(join "$(cat templates/prompts/tail-criterion.md 2>/dev/null)")
ni=$(join "$(cat templates/prompts/next-implementer.md 2>/dev/null)")

# next step 5: from '## 2. Implement the approved story', the first '5. ' line to the line before the first '6. ' line
s5=''
on=0 inreg=0
if [ -f "$N" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '## 2. Implement the approved story') inreg=1; continue ;;
    esac
    [ "$inreg" = 1 ] || continue
    case "$line" in
      '5. '*) on=1 ;;
      '6. '*) [ "$on" = 1 ] && break ;;
    esac
    [ "$on" = 1 ] && s5+="$line"$'\n'
  done < "$N"
fi
s5=$(join "$s5")

echo "== a checkpoint per criterion"
has "tail-criterion" "$tc" 'This launch makes criterion {k} of {c} and no other'
has "next" "$next" '--tail tail-criterion'
has "next" "$next" 'Tests not yet in a checkpoint of #<issue>'
has "next" "$next" 'scripts/slot.sh" --run-check --slot <n>'
has "next" "$next" 'git -C <slot path> push -u origin <branch>'
has "tail-criterion" "$tc" 'run neither this stash push nor the pop below'
has "next's tester's files" "$next_shared" 'The code review runs after the result of the last criterion launch'
has "next's tester's files" "$next_shared" 'is not one of these rounds'
has "checkpoints section" "$cp" '--tail tail-criterion'
before "paragraph before the gate" "$cp" '--tail tail-criterion' 'point 5'
before "gate before the push" "$cp" 'point 5' 'git -C <slot path> push -u origin <branch>'
has "do this step 3 keeps the shared prompt" "$ni" 'a message that names the story'

echo "== stash entries are compared by their whole message"
# The stash is shared by all worktrees: an entry of #1 must never be taken for one of #12.
hasany "whole message compared" "$cp" 'whole message' 'message in full' 'equal to' 'equals' 'exactly the message' 'string equality'
hasany "stash list is not matched by substring" "$cp $tc" 'never a substring' 'not a substring' 'not by substring' 'not by a substring' 'no substring' 'ends with the message' 'end of the line'
lacks "no bare grep of the stash message" "$cp" 'grep "Tests not yet in a checkpoint of #<issue>"'
lacks "no bare grep -F of the stash message" "$cp" "grep -F 'Tests not yet in a checkpoint of #<issue>'"
hasany "recovery stashes only when no entry exists" "$next" 'only when no entry' 'only if no entry' 'only when there is no entry' 'second entry' 'no second entry'

echo "== the push never takes back a pushed commit"
tester_files_sh=$(join "$(cat scripts/tester-files.sh 2>/dev/null)")  # iteration 117 (#544): the guard's git commands are in the script
has "tester-files.sh" "$tester_files_sh" 'merge-base --is-ancestor refs/remotes/origin/'
has "tester-files.sh" "$tester_files_sh" 'undoing the round would take back pushed commits of'
lacks "next" "$next" 'nothing was pushed yet'
lacks "next's tester's files" "$next_shared" 'nothing was pushed yet'

echo "== step 5 merges a pushed branch"
has "step 5" "$s5" 'rev-parse -q --verify refs/remotes/origin/<branch>'
has "step 5" "$s5" 'git -C <slot path> merge --no-edit origin/<git.baseBranch>'
has "step 5" "$s5" 'git -C <slot path> merge --abort'
has "step 5" "$s5" 'git -C <slot path> commit --no-edit'
before "rebase stays before the merge" "$s5" 'git -C <slot path> rebase origin/' 'git -C <slot path> merge --no-edit origin/<git.baseBranch>'
has "workflow rebase conflict" "$(join "$(region skills/workflow/ci.md '**A rebase conflict.**' '**Watching the checks.**')")" 'merge --abort'
for rule in 'Bash(git merge --no-edit origin/<B>)' 'Bash(git merge --abort)' 'Bash(git stash pop *)' \
  'Bash(git -C <S> merge --no-edit origin/<B>)' 'Bash(git -C <S> merge --abort)'; do
  has "init" "$init" "$rule"
done
has "init" "$init" '38 + 20 × worktrees.slots'
has "readme" "$readme" '38 + 20 × worktrees.slots'
lacks "init" "$init" '36 + 20 × worktrees.slots'
lacks "readme" "$readme" '36 + 20 × worktrees.slots'
lacks "init" "$init" '35 + 20 × worktrees.slots'
lacks "readme" "$readme" '35 + 20 × worktrees.slots'
lacks "init" "$init" '34 + 20 × worktrees.slots'
lacks "readme" "$readme" '34 + 20 × worktrees.slots'
lacks "init" "$init" '33 + 20 × worktrees.slots'
lacks "readme" "$readme" '33 + 20 × worktrees.slots'
lacks "init" "$init" '31 + 25 × worktrees.slots'
lacks "readme" "$readme" '31 + 25 × worktrees.slots'
lacks "init" "$init" '30 + 25 × worktrees.slots'
lacks "readme" "$readme" '30 + 25 × worktrees.slots'
lacks "init" "$init" '29 + 25 × worktrees.slots'
lacks "readme" "$readme" '29 + 25 × worktrees.slots'
lacks "init" "$init" '26 + 25 × worktrees.slots'
lacks "readme" "$readme" '26 + 25 × worktrees.slots'
has "next" "$next" 'Never merge a pull request any other way than'
has "workflow" "$work" 'Never merge a pull request any other way than'
has "next" "$next" 'merges no pull request'
has "workflow" "$work" 'merges no pull request'

echo "== no force"
lacks "next" "$next" '--force'
lacks "next" "$next" 'push -f'
lacks "next" "$next" '--amend'

echo "== the message names the criterion"
has "next" "$next" 'Iteration <N>: criterion <k> of <c>: <text> (#<issue>)'
has "next" "$next" 'Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)'
has "next" "$next" ". , ; ( ) + = _ '"
has "next" "$next" '60 characters'
has "next" "$next" '57'
has "next" "$next" 'trailing spaces are removed again'
has "next" "$next" '(no text)'
lacks "checkpoints section: no command substitution" "$cp" '$('
# iteration 119 (#546): the one here-document allowed is the quoted one of the results file (pr-body.sh --add); the
# commit message still never goes through one
results_q="<<'NIGHTMILL_RESULTS_EOF'"
cp_rest=${cp//$results_q/}
lacks "checkpoints section: no here-document" "$cp_rest" '<<'

echo "== the clean stop"
# iteration 120 (#547): the stop is a record of scripts/lib/lines.txt; /next names its key
nrec=$(bash scripts/line.sh --list 2> /dev/null | awk -F'\t' '$1 == "next.clean-stop" { print $2 }')
has "next" "$next" 'line.sh next.clean-stop'
has "record next.clean-stop" "$nrec" 'pushed 6 checkpoints'
has "record next.clean-stop" "$nrec" 'Stopped: checkpoint after criterion {k} of {c} of #{issue}:'
has "record next.clean-stop" "$nrec" 'Tests not yet in a checkpoint of #{issue}'
has "next" "$next" 'Tests not yet in a checkpoint of #<issue>'
has "record next.clean-stop" "$nrec" '/next {issue} goes on at criterion'
srec=$(bash scripts/line.sh --list 2> /dev/null | awk -F'\t' '$1 == "next.stash-leftover" { print $2 }')
has "next" "$next" 'line.sh next.stash-leftover'
has "record next.stash-leftover" "$srec" 'from an earlier run is still there; the maintainer pops or drops it'
has "record next.clean-stop" "$nrec" 'once slot {s} reads stalled'
# iteration 116 (#543): where a run resumes is decided by scripts/resume.sh
# iteration 112 (#539): "The tester's files" is one file both skills read; the text only /next has is the file with the
# role implementer applied (the alternatives of the other role dropped)
next_shared=$(join "$(bash tests/shared-step.sh skills/shared/testers-files.md implementer 2>/dev/null)")
init=$(join "$(cat "$I" 2>/dev/null)")
readme=$(join "$(cat "$R" 2>/dev/null)")
work=$(join "$(cat "$W" 2>/dev/null)")
cp_raw=$(region "$N" '## The checkpoints' '## The tester')
cp=$(join "$cp_raw")

# next step 5: from '## 2. Implement the approved story', the first '5. ' line to the line before the first '6. ' line
s5=''
on=0 inreg=0
if [ -f "$N" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '## 2. Implement the approved story') inreg=1; continue ;;
    esac
    [ "$inreg" = 1 ] || continue
    case "$line" in
      '5. '*) on=1 ;;
      '6. '*) [ "$on" = 1 ] && break ;;
    esac
    [ "$on" = 1 ] && s5+="$line"$'\n'
  done < "$N"
fi
s5=$(join "$s5")

echo "== a checkpoint per criterion"
has "tail-criterion" "$tc" 'This launch makes criterion {k} of {c} and no other'
has "next" "$next" '--tail tail-criterion'
has "next" "$next" 'Tests not yet in a checkpoint of #<issue>'
has "next" "$next" 'scripts/slot.sh" --run-check --slot <n>'
has "next" "$next" 'git -C <slot path> push -u origin <branch>'
has "tail-criterion" "$tc" 'run neither this stash push nor the pop below'
has "next's tester's files" "$next_shared" 'The code review runs after the result of the last criterion launch'
has "next's tester's files" "$next_shared" 'is not one of these rounds'
has "checkpoints section" "$cp" '--tail tail-criterion'
before "paragraph before the gate" "$cp" '--tail tail-criterion' 'point 5'
before "gate before the push" "$cp" 'point 5' 'git -C <slot path> push -u origin <branch>'
has "do this step 3 keeps the shared prompt" "$ni" 'a message that names the story'

echo "== stash entries are compared by their whole message"
# The stash is shared by all worktrees: an entry of #1 must never be taken for one of #12.
hasany "whole message compared" "$cp" 'whole message' 'message in full' 'equal to' 'equals' 'exactly the message' 'string equality'
hasany "stash list is not matched by substring" "$cp $tc" 'never a substring' 'not a substring' 'not by substring' 'not by a substring' 'no substring' 'ends with the message' 'end of the line'
lacks "no bare grep of the stash message" "$cp" 'grep "Tests not yet in a checkpoint of #<issue>"'
lacks "no bare grep -F of the stash message" "$cp" "grep -F 'Tests not yet in a checkpoint of #<issue>'"
hasany "recovery stashes only when no entry exists" "$next" 'only when no entry' 'only if no entry' 'only when there is no entry' 'second entry' 'no second entry'

echo "== the push never takes back a pushed commit"
tester_files_sh=$(join "$(cat scripts/tester-files.sh 2>/dev/null)")  # iteration 117 (#544): the guard's git commands are in the script
has "tester-files.sh" "$tester_files_sh" 'merge-base --is-ancestor refs/remotes/origin/'
has "tester-files.sh" "$tester_files_sh" 'undoing the round would take back pushed commits of'
lacks "next" "$next" 'nothing was pushed yet'
lacks "next's tester's files" "$next_shared" 'nothing was pushed yet'

echo "== step 5 merges a pushed branch"
has "step 5" "$s5" 'rev-parse -q --verify refs/remotes/origin/<branch>'
has "step 5" "$s5" 'git -C <slot path> merge --no-edit origin/<git.baseBranch>'
has "step 5" "$s5" 'git -C <slot path> merge --abort'
has "step 5" "$s5" 'git -C <slot path> commit --no-edit'
before "rebase stays before the merge" "$s5" 'git -C <slot path> rebase origin/' 'git -C <slot path> merge --no-edit origin/<git.baseBranch>'
has "workflow rebase conflict" "$(join "$(region skills/workflow/ci.md '**A rebase conflict.**' '**Watching the checks.**')")" 'merge --abort'
for rule in 'Bash(git merge --no-edit origin/<B>)' 'Bash(git merge --abort)' 'Bash(git stash pop *)' \
  'Bash(git -C <S> merge --no-edit origin/<B>)' 'Bash(git -C <S> merge --abort)'; do
  has "init" "$init" "$rule"
done
has "init" "$init" '38 + 20 × worktrees.slots'
has "readme" "$readme" '38 + 20 × worktrees.slots'
lacks "init" "$init" '36 + 20 × worktrees.slots'
lacks "readme" "$readme" '36 + 20 × worktrees.slots'
lacks "init" "$init" '35 + 20 × worktrees.slots'
lacks "readme" "$readme" '35 + 20 × worktrees.slots'
lacks "init" "$init" '34 + 20 × worktrees.slots'
lacks "readme" "$readme" '34 + 20 × worktrees.slots'
lacks "init" "$init" '33 + 20 × worktrees.slots'
lacks "readme" "$readme" '33 + 20 × worktrees.slots'
lacks "init" "$init" '31 + 25 × worktrees.slots'
lacks "readme" "$readme" '31 + 25 × worktrees.slots'
lacks "init" "$init" '30 + 25 × worktrees.slots'
lacks "readme" "$readme" '30 + 25 × worktrees.slots'
lacks "init" "$init" '29 + 25 × worktrees.slots'
lacks "readme" "$readme" '29 + 25 × worktrees.slots'
lacks "init" "$init" '26 + 25 × worktrees.slots'
lacks "readme" "$readme" '26 + 25 × worktrees.slots'
has "next" "$next" 'Never merge a pull request any other way than'
has "workflow" "$work" 'Never merge a pull request any other way than'
has "next" "$next" 'merges no pull request'
has "workflow" "$work" 'merges no pull request'

echo "== no force"
lacks "next" "$next" '--force'
lacks "next" "$next" 'push -f'
lacks "next" "$next" '--amend'

echo "== the message names the criterion"
has "next" "$next" 'Iteration <N>: criterion <k> of <c>: <text> (#<issue>)'
has "next" "$next" 'Iteration <N>: criterion <k> of <c> not met: <text> (#<issue>)'
has "next" "$next" ". , ; ( ) + = _ '"
has "next" "$next" '60 characters'
has "next" "$next" '57'
has "next" "$next" 'trailing spaces are removed again'
has "next" "$next" '(no text)'
lacks "checkpoints section: no command substitution" "$cp" '$('
# iteration 119 (#546): the one here-document allowed is the quoted one of the results file (pr-body.sh --add); the
# commit message still never goes through one
results_q="<<'NIGHTMILL_RESULTS_EOF'"
cp_rest=${cp//$results_q/}
lacks "checkpoints section: no here-document" "$cp_rest" '<<'

echo "== the clean stop"
# iteration 116 (#543): the resume lines are checked by tests/smoke-resume.sh (step 7); the stash refusal is a line of the script
has "scripts/resume.sh" "$resume_sh" 'but no commit on its branch; the maintainer pops or drops it'
has "scripts/resume.sh" "$resume_sh" 'Tests not yet in a checkpoint of #'
has "next" "$next" '^Iteration <N>: criterion ([1-9][0-9]*) of ([1-9][0-9]*)( not met)?: '
has "next" "$next" 'log --reverse --format=%s origin/<git.baseBranch>..HEAD'

# iteration 122 (#549, part 2): roles.implementer.criteriaPerLaunch groups the run's criteria into launches
echo "== the key"
tmp122=$(mktemp -d "${TMPDIR:-/tmp}/nm-checkpoints.XXXXXX") || exit 1
trap 'rm -rf "$tmp122"' EXIT
. scripts/lib/json.sh
kp=properties.roles.properties.implementer.properties.criteriaPerLaunch
if json_load schema/nightmill.schema.json; then
  [ "$(json_get $kp.type)" = integer ] || bad "schema: criteriaPerLaunch is not an integer"
  [ "$(json_get $kp.minimum)" = 1 ] || bad "schema: criteriaPerLaunch minimum is not 1"
  [ "$(json_get $kp.maximum)" = 6 ] || bad "schema: criteriaPerLaunch maximum is not 6"
  [ "$(json_get $kp.default)" = 1 ] || bad "schema: criteriaPerLaunch default is not 1"
  [ -n "$(json_get $kp.description)" ] || bad "schema: criteriaPerLaunch has no description"
else
  bad "schema/nightmill.schema.json is not valid JSON"
fi
if json_load templates/nightmill.example.json; then
  [ "$(json_get roles.implementer.criteriaPerLaunch)" = 1 ] || bad "example config: roles.implementer.criteriaPerLaunch is not 1"
else
  bad "templates/nightmill.example.json is not valid JSON"
fi
has "readme" "$readme" 'roles.implementer.criteriaPerLaunch'
has "readme" "$readme" 'one launch per criterion or, with `roles.implementer.criteriaPerLaunch`, per group of criteria'
has "next" "$next" 'roles.implementer.criteriaPerLaunch'
has "next" "$next" 'min(g, 6 − p, r)'
has "next" "$next" '--tail tail-criteria'
has "next" "$next" 'verdict.sh" --checkpoints'
has "checkpoints section" "$cp" '--tail tail-criteria'
has "checkpoints section" "$cp" 'verdict.sh" --checkpoints'
has "checkpoints section" "$cp" 'A crash or a full context loses at most one launch of work'
lacks "checkpoints section" "$cp" 'loses at most one criterion of work'
has "next's tester's files" "$next_shared" 'A relaunch of a criterion or a group after an undo or a dispute'
has "next's tester's files" "$next_shared" 'its checkpoints'
lacks "next's tester's files" "$next_shared" "that criterion's checkpoint"
# the validator accepts the key at the values of its range and refuses one below it (--strict makes an unknown key an error)
for v in 1 3 6; do
  sed 's/"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }/"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": '"$v"' }/' \
    templates/nightmill.example.json > "$tmp122/cfg$v.json"
  bash scripts/validate-config.sh --strict "$tmp122/cfg$v.json" > "$tmp122/out$v" 2>&1 \
    || bad "validate-config --strict refuses criteriaPerLaunch $v: $(tail -n 2 "$tmp122/out$v" | tr '\n' ' ')"
done
sed 's/"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }/"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 0 }/' \
  templates/nightmill.example.json > "$tmp122/cfg0.json"
if bash scripts/validate-config.sh "$tmp122/cfg0.json" > "$tmp122/out0" 2>&1; then
  bad "validate-config accepts criteriaPerLaunch 0"
elif ! grep -q 'criteriaPerLaunch' "$tmp122/out0"; then
  bad "validate-config refuses criteriaPerLaunch 0 without naming the key"
fi
bash scripts/validate-config.sh templates/nightmill.example.json > "$tmp122/outex" 2>&1 || bad "validate-config refuses the example config"

echo "== a stop part way"
has "checkpoints section" "$cp" '--result failed'
has "checkpoints section" "$cp" 'line.sh next.checkpoints-kept'
before "kept line before the failed line" "$cp" 'line.sh next.checkpoints-kept' 'line.sh next.implementer-failed'
has "implementer step 3" "$next" "commit nothing; a group launch's checkpoints are pushed as"
lacks "implementer step 3" "$next" 'commit and push nothing'
krec=$(bash scripts/line.sh --list 2> /dev/null | awk -F'\t' '$1 == "next.checkpoints-kept" { print $2 }')
has "record next.checkpoints-kept" "$krec" 'Criteria {list} of #{issue} were committed as checkpoints before the implementer stopped; {branch} is pushed at {hash}.'

[ "${fail}" = 0 ] && echo "CHECKPOINTS OK" || { echo "CHECKPOINTS FAILED"; exit 1; }
