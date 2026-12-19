#!/usr/bin/env bash
# Tests for #546 (iteration 119, part 2 of 2): the skills write the run's results file with scripts/pr-body.sh --add as
# the run goes and call --build once per body; the pull request body is the file the build wrote, passed to gh with
# --body-file. A text test, as tests/test-verdict-lines.sh is: it checks the calls, the here-document of every --add and
# the step that writes each key, not the prose around them. What a session writes at each step is shown only by the
# manual check; the command itself is tested by tests/smoke-pr-body.sh.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
# shellcheck disable=SC2016
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0

bad() { echo "FAIL: $1"; fail=1; }

join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

lacks() {
  local label=$1 t=$2 s=$3
  [ -n "$t" ] || { bad "$label: text is empty"; return; }
  case "$t" in *"$s"*) bad "$label: must not hold: $s" ;; esac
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

q="<<'NIGHTMILL_RESULTS_EOF'"

# heredocs <text>: the lines inside the quoted here-documents of the pr-body.sh --add calls of the text, indent removed
heredocs() {
  local text=$1 on=0 out='' line t
  [ -n "$text" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    t=${line#"${line%%[![:space:]]*}"}
    if [ "$on" = 1 ]; then
      if [ "$t" = NIGHTMILL_RESULTS_EOF ]; then on=0; else out+="$t"$'\n'; fi
    else
      case "$line" in *'pr-body.sh" --add'*"$q"*) on=1 ;; esac
    fi
  done <<< "$text"
  printf '%s' "$out"
}

# writes <label> <text> <key>...: each key begins a line of an --add here-document in the text
writes() {
  local label=$1 text=$2 key body line found
  shift 2
  body=$(heredocs "$text")
  for key in "$@"; do
    found=0
    while IFS= read -r line || [ -n "$line" ]; do
      line=${line#\`}
      case "$line" in "$key "*|"$key") found=1; break ;; esac
    done <<< "$body"
    [ "$found" = 1 ] || bad "$label: no --add here-document line begins with the key '$key'"
  done
}

N=skills/next/SKILL.md
F=skills/fix/SKILL.md
CI=skills/workflow/ci.md
XR=skills/shared/extra-round.md
TE=skills/shared/tester.md
TF=skills/shared/testers-files.md
CR=skills/shared/code-review.md
RS=skills/next/resume.md
FL=skills/fix/fast-lane.md

for f in "$N" "$F" "$CI" "$XR" "$TE" "$TF" "$CR" "$RS" "$FL"; do
  [ -f "$f" ] || bad "$f does not exist"
done

next=$(join "$(cat "$N" 2>/dev/null)")
fix=$(join "$(cat "$F" 2>/dev/null)")
n22raw=$(region "$N" '2. Before it, check the room' '3. **Have the tests written first')
n4raw=$(region "$N" '4. **Have the change reviewed**' '5. When the implementer')
n5raw=$(region "$N" '5. When the implementer' '6. Open a PR')
n6raw=$(region "$N" '6. Open a PR' '7. Enable auto-merge')
n8raw=$(region "$N" '8. Only for a story of one pull request' '9. **Watch the checks**')
ncpraw=$(region "$N" '## The checkpoints' '## The criteria line')
nirraw=$(region "$N" '3. **Read the result.**' '   - `Result: complete`')
ncpl3raw=$(region "$N" '3. **The checks on a launch' '4. **The gate and the push.**')
fir3raw=$(region "$F" '3. **Read the result.**' '   - `Result: complete`')
f3raw=$(region "$F" '3. **The claim**' '4. **Have the bug reproduced')
f5raw=$(region "$F" '5. **Have the fix reviewed' '6. **Push, then open a PR.**')
f6raw=$(region "$F" '6. **Push, then open a PR.**' '7. **Watch the checks**')
xr3raw=$(region "$XR" '3. **The body.**' '4. **Auto-merge.**')
ci5raw=$(region "$CI" '5. **The draft pull request.**' '6. **The comment**')
n22=$(join "$n22raw"); n6=$(join "$n6raw"); n8=$(join "$n8raw")
f3=$(join "$f3raw"); f6=$(join "$f6raw"); xr3=$(join "$xr3raw"); ci5=$(join "$ci5raw")
rs=$(join "$(cat "$RS" 2>/dev/null)")
fl=$(join "$(cat "$FL" 2>/dev/null)")

echo "== the calls"
has "next step 2.2" "$n22" 'scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill next --iteration <N> --of <c>'
has "next step 6" "$n6" 'scripts/pr-body.sh" --build --dir <slot path> --issue <issue>'
has "next step 6" "$n6" '--body-file <the body path>'
has "next step 6" "$n6" 'gh pr create'
has "fix step 3" "$f3" 'scripts/pr-body.sh" --start --dir <slot path> --issue <issue> --skill fix'
has "fix step 6" "$f6" 'scripts/pr-body.sh" --build --dir <slot path> --issue <issue>'
has "fix step 6" "$f6" '--body-file <the body path>'
has "fix step 6" "$f6" 'gh pr create'
has "extra round step 3" "$xr3" '--build'
has "extra round step 3" "$xr3" 'gh pr edit <pr> --body-file <the body path>'
has "ci.md step 5" "$ci5" '--build'
has "next step 8" "$n8" '--build'
has "next step 8" "$n8" 'gh pr edit <pr> --body-file <the body path>'
has "next step 8" "$n8" 'gh pr comment <pr> --body "<the note line>"'
has "resume.md" "$rs" 'scripts/pr-body.sh" --start'
has "fast-lane.md" "$fl" 'scripts/pr-body.sh" --start'

echo "== every --add reads a quoted here-document"
adds=0
for f in "$N" "$F" "$CI" "$XR" "$TE" "$TF" "$CR" "$RS" "$FL" skills/next/parts.md skills/fix/batch.md; do
  [ -f "$f" ] || continue
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      *'pr-body.sh" --add'*)
        adds=$((adds + 1))
        case "$line" in *"$q"*) ;; *) bad "$f: an --add call without $q: $line" ;; esac ;;
    esac
    case "$line" in
      *'<<NIGHTMILL_RESULTS_EOF'*|*'<<"NIGHTMILL_RESULTS_EOF"'*|*'<<-NIGHTMILL_RESULTS_EOF'*)
        bad "$f: an unquoted terminator: $line" ;;
    esac
  done < "$f"
done
[ "$adds" -gt 0 ] || bad "no skill calls pr-body.sh --add"

echo "== each key is written at the step that has it"
writes "next step 6" "$n6raw" title maintainer-asked withheld
writes "fix step 6" "$f6raw" maintainer-asked withheld
writes "tester.md" "$(cat "$TE" 2>/dev/null)" model-tester tester-criteria tester-failing
writes "next checkpoints" "$ncpraw" implementer-criterion implementer-test implementer-tests new-check-step
writes "code-review.md" "$(cat "$CR" 2>/dev/null)" review round sent answer model-reviewer
writes "testers-files.md" "$(cat "$TF" 2>/dev/null)" revised
writes "next step 5" "$n5raw" unmet dispute dispute-set-aside dispute-committed
writes "fix step 6" "$f6raw" dispute
writes "resume.md" "$(cat "$RS" 2>/dev/null)" resumed resumed-test resumed-stash
writes "fast-lane.md" "$(cat "$FL" 2>/dev/null)" lane fast-test fast-test-file
writes "fix SKILL.md" "$(cat "$F" 2>/dev/null)" cause fix reproduced fixer-result
# the keys every build requires (decision 10): check and the two models are written where decision 3 puts them
writes "next implementer step 3" "$nirraw" model-implementer check
writes "next checkpoints step 3" "$ncpl3raw" model-implementer check
# iteration 122 (#549, decision 7): every implementer launch before the build adds one implementer-launch line: a criterion
# launch in the call after its verdict exit 0, the none launch and a fix round in "The implementer" step 3, an undone
# launch in one call of its own at rule 4 of "The tester's files"
writes "next checkpoints step 3: the launch" "$ncpl3raw" implementer-launch
writes "next implementer step 3: the launch" "$nirraw" implementer-launch
writes "testers-files.md rule 4: the undone launch" "$(region "$TF" '4. **Undo.**' '5. **A dispute.**')" implementer-launch
writes "fix fixer step 3" "$fir3raw" model-fixer check
writes "next step 4" "$n4raw" manual
writes "fix step 5" "$f5raw" manual
writes "ci.md step 5" "$ci5raw" draft
writes "next step 8" "$n8raw" note

echo "== the moved forms are gone"
lacks "next" "$next" 'Tests written first by the tester role on <model>, failing before the code:'
lacks "next" "$next" '- Disputes still open: <d>'
lacks "fix" "$fix" 'Reproduced first by the tester role on <model>, failing before the fix:'
lacks "resume.md" "$rs" "Resumed by /next at the code review; the earlier run's tester result is not known"
lacks "code-review.md" "$(join "$(cat "$CR" 2>/dev/null)")" 'Build the section that'

echo "== the command only writes its two files"
S=scripts/pr-body.sh
if [ ! -f "$S" ]; then
  bad "scripts/pr-body.sh does not exist"
else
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
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/nm-pr-body-calls.XXXXXX")
  for case_ in 'git push|git -C "$d" push origin x' 'fetch|git -C "$d" fetch origin' 'commit|git -C "$d" commit -m x' \
               'add|git -C "$d" add -A' 'stash|git -C "$d" stash' 'reset|git -C "$d" reset --hard' \
               'switch|git -C "$d" switch x' 'checkout|git -C "$d" checkout x' 'gh|gh pr view 1' 'slot.sh|bash slot.sh --x'; do
    name=${case_%%|*}
    line=${case_#*|}
    case "$name" in gh) re=$re_gh ;; slot.sh) re=$re_slot ;; *) re=$re_git ;; esac
    scan "$S" "$re" && bad "scripts/pr-body.sh holds: $name"
    { cat "$S"; printf '%s\n' "$line"; } > "$tmpd/copy.sh"
    scan "$tmpd/copy.sh" "$re" || bad "break case: the scan does not find '$name' in a copy that has it"
  done
  rm -rf "$tmpd"
fi

[ "${fail}" = 0 ] && echo "PR BODY CALLS OK" || { echo "PR BODY CALLS FAILED"; exit 1; }
