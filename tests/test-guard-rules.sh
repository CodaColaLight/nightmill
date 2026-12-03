#!/usr/bin/env bash
# Tests for #110 (iteration 47): the deny rules /init writes and the PreToolUse guard hook. Checked: the hook wiring
# and the guard script's refusal lines (code); the 23 Bash(...) rules of the Deny rules bullet of skills/init/SKILL.md,
# their count and fixed prefixes; the keys, files and commands the skills name for them; the runs of the rules and of
# the guard against every command and graphql fence the skills write; no skill joins gh pr merge with --admin; the
# README's rules, key, files, heading (linked as #the-deny-rules-and-the-guard) and the issues/253) link. The
# sentences, the step headings and the State values of the README rows are the reviewers' (iteration 76). Text is
# joined before it is searched.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fail=0

flat() { tr '\n' ' ' < "$1" | sed -E 's/ +/ /g'; }
bad() { echo "FAIL: $*"; fail=1; }

# need <file> <text>...: each text must be in the joined file
need() {
  local f=$1 text flatf; shift
  if [ ! -f "$f" ]; then bad "$f does not exist"; return; fi
  flatf=$(flat "$f")
  for text in "$@"; do
    case "${flatf}" in
      *"${text}"*) ;;
      *) bad "$f lacks: ${text}" ;;
    esac
  done
}

I=skills/init/SKILL.md
H=hooks/hooks.json

echo "== the hook is wired"
need "$H" '"PreToolUse"' '"matcher": "Bash|PowerShell"' 'bash \"${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh\"'
if grep -F 'scripts/guard.sh' "$H" | grep -F 'exit 0' >/dev/null; then bad "$H: the guard command ends in exit 0, which hides exit code 2"; fi
need "$H" '"SessionStart"' 'session-start.sh' './panel.tsx'

echo "== the guard scripts"
s=scripts/guard.sh
need "$s" \
  'nightmill guard: refused: a merge without --auto.' \
  'nightmill guard: refused: gh pr merge with --admin.' \
  'nightmill guard: refused: a merge through gh api.' \
  'nightmill guard: refused: a force push.' \
  'nightmill guard: refused: a push to ' \
  'nightmill guard: refused: setting ' \
  'nightmill guard: refused: a status edit, because the ' \
  'field-list' \
  'nightmill guard: refused: deleting a remote branch.' \
  'nightmill guard: refused: a forced branch delete.' \
  'nightmill guard: refused: the GraphQL mutation ' \
  'nightmill guard: refused: a GraphQL query the guard cannot read' \
  'addSubIssue' 'createProjectV2View' 'enablePullRequestAutoMerge' \
  'updateProjectV2Field' 'updateProjectV2ItemFieldValue' 'updateProjectV2View' \
  'nightmill guard: refused: a command whose program is a variable or a substitution' \
  'nightmill guard: refused: a command with more than 64 nested commands' \
  'nightmill guard: refused: auto-merge of a pull request whose verdict is ' \
  "nightmill guard: refused: auto-merge, because the pull request's body could not be read" \
  'nightmill guard: refused: a command with two auto-merges, or an auto-merge and a status edit' \
  'nightmill guard: refused: the guard failed (' \
  '--self-test' 'guard: works'

echo "== init: the Deny rules bullet"
RULES=(
  'Bash(gh pr merge *--admin*)'
  'Bash(gh issue delete *)'
  'Bash(gh project delete *)'
  'Bash(gh repo delete *)'
  'Bash(gh api *-X DELETE*)'
  'Bash(gh api *-XDELETE*)'
  'Bash(gh api *--method DELETE*)'
  'Bash(gh api *--method=DELETE*)'
  'Bash(git push --force*)'
  'Bash(git push * --force*)'
  'Bash(git push -f*)'
  'Bash(git push * -f*)'
  'Bash(git push * +*)'
  'Bash(git push * <B>)'
  'Bash(git push * <B> *)'
  'Bash(git push *:<B>)'
  'Bash(git push *:<B> *)'
  'Bash(git push *:refs/heads/<B>*)'
  'Bash(gh project item-delete *)'
  'Bash(gh project field-delete *)'
  'Bash(gh label delete *)'
  'Bash(gh release delete *)'
  'Bash(gh release delete-asset *)'
)
bullet=""
if [ -f "$I" ]; then
  bullet=$(awk '/^- \*\*Deny rules\*\*/ {on=1; print; next} on && /^(- |#)/ {exit} on {print}' "$I" | tr '\n' ' ' | sed -E 's/ +/ /g')
fi
if [ -z "$bullet" ]; then
  bad "$I has no '- **Deny rules**' bullet"
else
  for r in "${RULES[@]}"; do
    case "$bullet" in *"$r"*) ;; *) bad "$I: the Deny rules bullet lacks the rule $r" ;; esac
  done
  case "$bullet" in *'Bash(git -C'*) bad "$I: the Deny rules bullet holds a rule with git -C" ;; esac
fi
need "$I" 'permissions.deny' '.claude/settings.json' "gh api graphql -f query='mutation { ... }'"
need skills/spec/SKILL.md 'git branch -d <branch>'

echo "== the rules have a fixed prefix"
for r in "${RULES[@]}"; do
  body=${r#Bash(}
  ok=0
  for p in 'gh pr merge ' 'gh issue delete ' 'gh project delete ' 'gh repo delete ' 'gh api ' 'git push ' \
    'gh project item-delete ' 'gh project field-delete ' 'gh label delete ' 'gh release delete ' 'gh release delete-asset '; do
    case "$body" in "$p"*) ok=1 ;; esac
  done
  [ "$ok" = 1 ] || bad "tests/test-guard-rules.sh: the deny rule $r has no fixed prefix"
done

echo "== no rule matches a command the skills write"
# split_cmds: one span per line on stdin; prints its subcommands at && || ; | outside quotes
split_cmds() {
  awk '{
    s = $0; n = length(s); cur = ""; q = ""
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); d = substr(s, i + 1, 1)
      if (q != "") { cur = cur c; if (c == q) q = ""; continue }
      if (c == "\"" || c == "\047") { q = c; cur = cur c; continue }
      if ((c == "&" && d == "&") || (c == "|" && d == "|")) { print cur; cur = ""; i++; continue }
      if (c == ";" || c == "|") { print cur; cur = ""; continue }
      cur = cur c
    }
    print cur
  }'
}
FREE='x push main -f +x --force :main :refs/heads/main --admin -X DELETE --method DELETE --delete -d -D --prune --mirror :x x'
# fill <branch>: the placeholders of one command line on stdin
fill() {
  sed -E \
    -e 's#<(slot path|slot|absolute slot path)>#/w/slot-1#g' \
    -e "s#<git\\.[A-Za-z]*Prefix><N>-<slug>#$1#g" \
    -e "s#<branch>#$1#g" \
    -e 's#<git\.mergeFlags>#--auto --squash#g' \
    -e 's#<git\.baseBranch>#main#g' \
    -e 's#<(pr|n|N|issue|k|job)>#5#g' \
    -e 's#<owner>#o#g; s#<repo>#r#g; s#<login>#u#g' \
    -e 's#<[A-Za-z. ]*id>#I_1#g' \
    -e "s#<[^>]*>#$FREE#g"
}
matches() { # matches <command> <rule body without Bash( and ) >
  local pat=$2
  # shellcheck disable=SC2053
  [[ "$1" == $pat ]]
}
# the rules in force: the bullet's own, with main for <B>
live=()
if [ -n "$bullet" ]; then
  while IFS= read -r r; do live+=("${r//<B>/main}"); done < <(printf '%s\n' "$bullet" | grep -o 'Bash([^)]*)')
fi
[ "${#live[@]}" = 23 ] || bad "$I: the Deny rules bullet holds ${#live[@]} Bash(...) rules, not 23"
unbody() { local x=${1#Bash(}; printf '%s' "${x%)}"; }
# the matcher's own check
matches 'git push --force origin x' "$(unbody 'Bash(git push --force*)')" || bad "tests/test-guard-rules.sh: the deny-rule matcher is wrong"
if matches 'git -C /w/slot-1 stash push -m "x push main -f"' "$(unbody 'Bash(git push * main)')"; then
  bad "tests/test-guard-rules.sh: the deny-rule matcher is wrong"
fi
spans=$(for f in skills/*/SKILL.md agents/*.md; do
  grep -o '`[^`]*`' "$f" | sed -E 's/^`//; s/`$//' | grep -E '^(git|gh) ' | sed "s#^#$f	#"
done)
if [ "${#live[@]}" -gt 0 ]; then
  for br in spec/47-x feat/47-x fix/12-x; do
    while IFS=$'\t' read -r file span; do
      [ -n "$span" ] || continue
      while IFS= read -r sub; do
        sub=$(printf '%s' "$sub" | sed -E 's/^ +//; s/ +$//')
        [ -n "$sub" ] || continue
        for r in "${live[@]}"; do
          if matches "$sub" "$(unbody "$r")"; then bad "$file: $sub matches the deny rule $r"; fi
        done
      done < <(printf '%s\n' "$span" | fill "$br" | split_cmds)
    done <<< "$spans"
  done
fi

echo "== no guard refusal matches a command the skills write"
gtmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-guard-rules.XXXXXX")
trap 'rm -rf "$gtmp"' EXIT
mkdir -p "$gtmp/bin" "$gtmp/proj/.claude"
cat > "$gtmp/proj/.claude/nightmill.json" <<'JSON'
{ "github": { "owner": "o", "projectNumber": 7 } }
JSON
cat > "$gtmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
if [ "${1:-}" = project ] && [ "${2:-}" = field-list ]; then
  printf 'Ready\tRID1\n'
  printf 'Approved\tAID2\n'
fi
exit 0
STUB
chmod +x "$gtmp/bin/gh"
# gjesc <text>: the text as a JSON string body
gjesc() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\t'/\\t}
  printf '%s' "$s"
}
# grun <command>: runs the guard on a Bash event; sets gcode and gerr
grun() {
  local ev
  ev='{"tool_name":"Bash","tool_input":{"command":"'$(gjesc "$1")'"},"cwd":"'$gtmp'"}'
  gerr=$(CLAUDE_PROJECT_DIR="$gtmp/proj" PATH="$gtmp/bin:$PATH" bash scripts/guard.sh <<< "$ev" 2>&1 >/dev/null)
  gcode=$?
}
grun 'git branch -D x'
[ "$gcode" = 2 ] || bad "tests/test-guard-rules.sh: the guard harness is wrong"
grun 'git branch -d x'
[ "$gcode" = 0 ] || bad "tests/test-guard-rules.sh: the guard harness is wrong"
grun "bash -c 'git branch -D x'"
[ "$gcode" = 2 ] || bad "tests/test-guard-rules.sh: the guard harness is wrong (a wrapped forced delete must be refused)"
grun 'bash "x/scripts/slot.sh" --status'
[ "$gcode" = 0 ] || bad "tests/test-guard-rules.sh: the guard harness is wrong (a script call must pass)"
fences=$(cat skills/*/SKILL.md | grep -c '```graphql' || true)
[ "${fences:-0}" -gt 0 ] || bad "skills/*/SKILL.md: no graphql fence found"
while IFS=$'\t' read -r file span; do
  [ -n "$span" ] || continue
  [ "$span" != 'gh pr merge' ] || continue
  [ "$span" != 'git branch -D' ] || continue
  grun "$(printf '%s' "$span" | fill feat/47-x)"
  [ "$gcode" = 0 ] || bad "$file: $span is refused by the guard: $gerr"
done <<< "$spans"
# the spans whose first word is a shell or eval, or that start with $ or "$ (iteration 85)
spans2=$(for f in skills/*/SKILL.md agents/*.md; do
  grep -o '`[^`]*`' "$f" | sed -E 's/^`//; s/`$//' | grep -E '^(bash|sh|zsh|dash|eval) |^"?\$' | sed "s#^#$f	#"
done)
nbash=0
while IFS=$'\t' read -r file span; do
  [ -n "$span" ] || continue
  case "$span" in bash\ *) nbash=$((nbash + 1)) ;; esac
  grun "$(printf '%s' "$span" | fill feat/47-x)"
  [ "$gcode" = 0 ] || bad "$file: $span is refused by the guard: $gerr"
done <<< "$spans2"
[ "$nbash" -gt 0 ] || bad "skills/*/SKILL.md: no bash span found"
# the fenced command blocks: one command each, here-document bodies included
BODY4='`scripts/guard.sh` reads the event from a file.'$'\n''$G pr merge 5 is refused now.'$'\n'"bash -c 'gh pr merge 5' is read now."$'\n'"eval 'git push --force' too."
nfence=0
for f in skills/*/SKILL.md agents/*.md; do
  blocks=$(awk '
    /^ *```/ && !on { on = 1; ind = match($0, /[^ ]/) - 1; ln = NR; blk = ""; first = 1; ok = 0
      info = $0; sub(/^ *```/, "", info); sub(/ +$/, "", info); want = (info == "" || info == "sh" || info == "bash" || info == "shell"); next }
    on && /^ *```/ { if (ok) print ln "\t" blk; on = 0; ok = 0; next }
    on && want {
      l = substr($0, ind + 1)
      if (first) { t = l; sub(/^ +/, "", t); ok = (t ~ /^(bash|sh|git|gh|eval) /); first = 0; blk = l }
      else blk = blk "\001" l
    }
  ' "$f")
  [ -n "$blocks" ] || continue
  while IFS=$'\t' read -r ln blk; do
    [ -n "$blk" ] || continue
    nfence=$((nfence + 1))
    cmdtext=$(printf '%s' "$blk" | tr '\001' '\n' | fill feat/47-x)
    grun "$cmdtext"
    [ "$gcode" = 0 ] || bad "$f:$ln: the fenced command is refused by the guard: $gerr"
    case "$blk" in *'<<'*)
      c2=$(printf '%s' "$blk" | tr '\001' '\n')
      c2=${c2//'<title>'/'Iteration 85, part 1 of 2: x (#5)'}
      c2=${c2//'<body>'/$BODY4}
      grun "$(printf '%s' "$c2" | fill feat/47-x)"
      [ "$gcode" = 0 ] || bad "$f:$ln: the fenced command with a pull request body is refused by the guard: $gerr"
    ;; esac
  done <<< "$blocks"
done
[ "$nfence" -gt 0 ] || bad "skills/*/SKILL.md: no fenced command found"
# the prose command of skills/next/SKILL.md that has no fence
pr="gh pr create --title \"Iteration 85, part 1 of 2: x (#5)\" --body-file - <<'NIGHTMILL_PR_EOF'"$'\n'"Iteration 85, part 1 of 2: x (#5)"$'\n'"$BODY4"$'\n'"NIGHTMILL_PR_EOF"
grun "$pr"
[ "$gcode" = 0 ] || bad "skills/next/SKILL.md: the gh pr create command with a body is refused by the guard: $gerr"
for f in skills/*/SKILL.md; do
  docs=$(awk '
    /^ *```graphql/ { on = 1; next }
    on && /^ *```/ { if (d != "") print d; d = ""; on = 0; next }
    on { if ($0 ~ /^ *mutation/) { if (d != "") print d; d = $0 } else if (d != "") d = d "\001" $0 }
  ' "$f")
  [ -n "$docs" ] || continue
  while IFS= read -r doc; do
    [ -n "$doc" ] || continue
    doc=$(printf '%s' "$doc" | fill feat/47-x | tr '\001' '\n')
    grun "gh api graphql -f query='$doc'"
    [ "$gcode" = 0 ] || bad "$f: $doc is refused by the guard: $gerr"
  done <<< "$docs"
done

echo "== init reports whether the guard runs"
need "$I" 'scripts/guard.sh" --self-test' 'Guard hook: fails closed on this machine (' '/init stopped before any change' \
  'Guard hook: does not run on this machine (' 'Guard hook: refuses a status edit to'
if [ -f "$I" ]; then
  st=$(grep -n 'scripts/guard.sh" --self-test' "$I" | head -n 1 | cut -d: -f1)
  det=$(grep -n '^## 1\. Detect' "$I" | head -n 1 | cut -d: -f1)
  nxt=$(awk -v d="${det:-0}" 'NR > d && /`gh / { print NR; exit }' "$I")
  if [ -z "$st" ] || [ -z "$det" ] || [ "$st" -le "$det" ] || { [ -n "$nxt" ] && [ "$st" -ge "$nxt" ]; }; then
    bad "skills/init/SKILL.md: the self-test is not the first call of ## 1. Detect"
  fi
fi

echo "== no skill joins gh pr merge with --admin"
for f in skills/*/SKILL.md; do
  case "$(flat "$f")" in *'gh pr merge --admin'*) bad "$f holds the joined text gh pr merge --admin" ;; esac
done

echo "== the README"
need README.md '### The deny rules and the guard' 'permissions.deny' 'scripts/guard.sh' '0002' 'issues/253)'
need README.md '--self-test' 'Where the guard cannot help' 'issues/254)' 'Git for Windows'
for r in "${RULES[@]}"; do
  case "$r" in *'<B>'*) continue ;; esac
  need README.md "$r"
done

[ "$fail" = 0 ] && echo "GUARD RULES OK"
exit "$fail"
