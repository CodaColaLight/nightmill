#!/usr/bin/env bash
# tests/smoke-guard.sh - scripts/guard.sh (the PreToolUse guard hook, iteration 47, #110): refuses a board status
# edit to Ready or Approved, any merge without --auto, --admin, a force push and a push to the base branch; exit 2
# and one line on stderr for a refusal, exit 0 and no output for everything else. A stub gh is first on the PATH.
# Needs no jq and no network.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
G="$here/scripts/guard.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-guard.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$G" ] || fail "scripts/guard.sh does not exist"

mkdir -p "$tmp/bin" "$tmp/proj/.claude" "$tmp/trunk/.claude" "$tmp/bare" "$tmp/slow/.claude"
cat > "$tmp/proj/.claude/nightmill.json" <<'JSON'
{ "github": { "owner": "o", "projectNumber": 7 } }
JSON
cat > "$tmp/slow/.claude/nightmill.json" <<'JSON'
{ "github": { "owner": "o", "projectNumber": 7, "ghTimeoutSeconds": 1 } }
JSON
cat > "$tmp/trunk/.claude/nightmill.json" <<'JSON'
{ "github": { "owner": "o", "projectNumber": 7 }, "git": { "baseBranch": "trunk" } }
JSON
cat > "$tmp/bin/gh" <<STUB
#!/usr/bin/env bash
echo "\$*" >> "$tmp/gh.log"
if [ "\${1:-}" = project ] && [ "\${2:-}" = field-list ]; then
  [ -e "$tmp/gh.fail" ] && { echo "stub failure" >&2; exit 1; }
  printf 'Ready\tRID1\n'
  printf 'Approved\tAID2\n'
  exit 0
fi
if [ "\${1:-}" = pr ] && [ "\${2:-}" = view ]; then
  [ -e "$tmp/body.fail" ] && { echo "stub failure" >&2; exit 1; }
  [ -e "$tmp/body.slow" ] && sleep 5 > /dev/null 2>&1
  [ -f "$tmp/body" ] && cat "$tmp/body"
  exit 0
fi
exit 0
STUB
chmod +x "$tmp/bin/gh"
: > "$tmp/gh.log"

# jstr <text>: the text as a JSON string body (backslash, quote, newline, tab)
jstr() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

# run_guard <project dir> <stdin text>: sets code and err
run_guard() {
  local errf="$tmp/err.txt"
  CLAUDE_PROJECT_DIR=$1 PATH="$tmp/bin:$PATH" bash "$G" <<< "$2" > "$tmp/out.txt" 2> "$errf"
  code=$?
  err=$(cat "$errf")
  out=$(cat "$tmp/out.txt")
}

# check <name> <tool> <command> <exit code> [stderr text] (project dir: $proj)
proj="$tmp/proj"
check() {
  local ev
  ev='{"tool_name":"'$2'","tool_input":{"command":"'$(jstr "$3")'"},"cwd":"'$tmp'"}'
  run_guard "$proj" "$ev"
  [ "$code" = "$4" ] || fail "$1: expected exit $4, got $code (stderr: $err)"
  if [ "$4" = 0 ]; then
    [ -z "$err" ] || fail "$1: expected no stderr, got: $err"
    [ -z "$out" ] || fail "$1: expected no output, got: $out"
  else
    case "$err" in "nightmill guard: refused: "*) ;; *) fail "$1: not a guard line: $err";; esac
    [ "$(printf '%s\n' "$err" | grep -c .)" = 1 ] || fail "$1: expected one stderr line, got: $err"
    [ -z "${5:-}" ] || case "$err" in *"$5"*) ;; *) fail "$1: stderr lacks '$5': $err";; esac
  fi
}
B() { check "$1" Bash "$2" "$3" "${4:-}"; }

NOAUTO="a merge without --auto."
echo "== a merge needs --auto"
B "merge auto" 'gh pr merge 5 --auto --squash' 0
B "merge squash" 'gh pr merge 5 --squash' 2 "$NOAUTO"
B "merge bare" 'gh pr merge 5' 2 "$NOAUTO"
B "merge with -R" 'gh -R o/r pr merge 5 --squash' 2 "$NOAUTO"
B "disable auto" 'gh pr merge 5 --disable-auto' 0
B "rest merge" 'gh api -X PUT repos/o/r/pulls/5/merge' 2 "a merge through gh api."
B "graphql merge" 'gh api graphql -f query='"'"'mutation { mergePullRequest(input: {pullRequestId: "x"}) { clientMutationId } }'"'" 2 "a merge through gh api."
B "graphql auto merge" 'gh api graphql -f query='"'"'mutation { enablePullRequestAutoMerge(input: {pullRequestId: "x"}) { clientMutationId } }'"'" 0
B "merge after status" 'git status && gh pr merge 5 --squash' 2 "$NOAUTO"
B "commit message names a merge" 'git commit -m "gh pr merge 5 --squash"' 0

echo "== quotes"
B "double quoted semicolon" 'git commit -m "x; gh pr merge 5 --squash"' 0
B "single quoted operators" "git commit -m 'a && gh pr merge 5 | b'" 0
B "escaped quote" 'git commit -m "a \" ; gh pr merge 5"' 0
B "merge then quoted semicolon" 'gh pr merge 5 --squash; echo "a;b"' 2 "$NOAUTO"
B "command substitution" 'echo "$(gh pr merge 5 --squash)"' 2 "$NOAUTO"
check "powershell tool, quoted merge" PowerShell 'git commit -m "x; gh pr merge 5"' 0

echo "== --admin"
B "admin next to auto" 'gh pr merge 5 --auto --admin --squash' 2 "gh pr merge with --admin."

echo "== force push and push to the base branch"
B "force slot form" 'git -C /w/slot-1 push --force origin feat/5-x' 2 "a force push."
B "force short" 'git -C /w/slot-1 push -f origin feat/5-x' 2 "a force push."
B "force cluster" 'git push -uf origin feat/5-x' 2 "a force push."
B "force plus refspec" 'git -C /w/slot-1 push origin +feat/5-x' 2 "a force push."
B "push main" 'git -C /w/slot-1 push origin main' 2 "a push to main."
B "push full ref" 'git -C /w/slot-1 push origin HEAD:refs/heads/main' 2 "a push to main."
B "push with -c" 'git -c x=y push origin HEAD:main' 2 "a push to main."
B "push branch" 'git -C /w/slot-1 push -u origin feat/5-x' 0
B "branch ending in main" 'git push -u origin feat/5-main' 0
B "stash push with free text" 'git -C /w/slot-1 stash push --include-untracked -m "Unmet tests for #5: push main -f +x --force" -- t.sh' 0
B "stash push plain" 'git stash push --include-untracked -m "Tester files for #5: push to main -f" -- t.sh' 0
B "commit with free text" 'git -C /w/slot-1 commit -m "fix push --force to main; gh pr merge 5"' 0
proj="$tmp/trunk"
B "push trunk" 'git push origin trunk' 2 "a push to trunk."
B "push main when trunk is the base" 'git push origin main' 0
proj="$tmp/proj"

echo "== a status edit to Ready or Approved"
EDIT='gh project item-edit --id I --project-id P --field-id F --single-select-option-id'
: > "$tmp/gh.log"
B "item-edit Ready" "$EDIT RID1" 2 "setting Ready on the board."
B "item-edit Approved" "$EDIT AID2" 2 "setting Approved on the board."
B "item-edit Approved with =" 'gh project item-edit --id I --project-id P --field-id F --single-select-option-id=AID2' 2 "setting Approved on the board."
B "item-edit other status" "$EDIT SID3" 0
B "ids that contain an option id" 'gh project item-edit --id XRID1Y --project-id AID2X --single-select-option-id SID3' 0
B "graphql Approved" 'gh api graphql -f query='"'"'mutation {
  updateProjectV2ItemFieldValue(input: {projectId: "P", itemId: "I", fieldId: "F", value: {singleSelectOptionId:
  "AID2"}}) { clientMutationId } }'"'" 2 "setting Approved on the board."
B "graphql other ids" 'gh api graphql -f query='"'"'mutation { updateProjectV2ItemFieldValue(input: {projectId: "P", itemId: "XAID2", fieldId: "F", value: {singleSelectOptionId: "SID3"}}) { clientMutationId } }'"'" 0
: > "$tmp/gh.fail"
B "lookup fails" "$EDIT SID3" 2 "option ids could not be read"
rm -f "$tmp/gh.fail"

echo "== iteration 50: remote branch deletes"
DEL="deleting a remote branch."
B "push --delete" 'git push origin --delete feat/5-x' 2 "$DEL"
B "push --delete slot form" 'git -C /w/slot-1 push --delete origin feat/5-x' 2 "$DEL"
B "push -d" 'git push -d origin feat/5-x' 2 "$DEL"
B "push -ud cluster" 'git push -ud origin feat/5-x' 2 "$DEL"
B "push empty source" 'git push origin :feat/5-x' 2 "$DEL"
B "push empty source full ref, slot form" 'git -C /w/slot-1 push origin :refs/heads/feat/5-x' 2 "$DEL"
B "push empty source main gets the delete line" 'git push origin :main' 2 "$DEL"
B "push --prune" 'git push --prune origin feat/5-x' 2 "$DEL"
B "push --mirror" 'git push --mirror origin' 2 "$DEL"
B "push branch with d in its name" 'git push -u origin feat/5-d' 0
B "push branch to the same name" 'git push -u origin feat/5-x:feat/5-x' 0
B "commit message names a delete" 'git -C /w/slot-1 commit -m "git push --delete origin x; git branch -D x"' 0
B "stash push free text names a delete" 'git -C /w/slot-1 stash push --include-untracked -m "Unmet tests for #5: push --delete :x -D" -- t.sh' 0

echo "== iteration 50: forced local branch deletes"
FBD="a forced branch delete."
B "branch -D" 'git branch -D feat/5-x' 2 "$FBD"
B "branch -D slot form" 'git -C /w/slot-1 branch -D feat/5-x' 2 "$FBD"
B "branch -df" 'git branch -df feat/5-x' 2 "$FBD"
B "branch --delete --force" 'git branch --delete --force feat/5-x' 2 "$FBD"
B "branch -d -f" 'git branch -d -f feat/5-x' 2 "$FBD"
B "branch -d" 'git branch -d feat/5-x' 0
B "branch -m" 'git branch -m feat/5-x feat/5-y' 0
B "branch --no-track" 'git branch --no-track feat/5-x origin/feat/5-x' 0

echo "== iteration 50: GraphQL mutations"
MUT="the GraphQL mutation"
# GQ <name> <document> <exit code> [stderr text]: the document sent as gh api graphql -f query='<doc>'
GQ() { B "$1" "gh api graphql -f query='$2'" "$3" "${4:-}"; }
DELISSUE='mutation { deleteIssue(input: {issueId: "x"}) { clientMutationId } }'
GQ "delete issue" "$DELISSUE" 2 "$MUT deleteIssue"
GQ "delete board item" 'mutation { deleteProjectV2Item(input: {projectId: "P", itemId: "I"}) { deletedItemId } }' 2 "$MUT deleteProjectV2Item"
GQ "delete board workflow" 'mutation { deleteProjectV2Workflow(input: {workflowId: "W"}) { deletedWorkflowId } }' 2 "$MUT deleteProjectV2Workflow"
GQ "clear field value" 'mutation { clearProjectV2ItemFieldValue(input: {projectId: "P", itemId: "I", fieldId: "F"}) { clientMutationId } }' 2 "$MUT clearProjectV2ItemFieldValue"
GQ "named mutation update repository" 'mutation Named { updateRepository(input: {repositoryId: "R", hasIssuesEnabled: false}) { clientMutationId } }' 2 "$MUT updateRepository"
GQ "allowed then refused field" 'mutation { addSubIssue(input: {issueId: "a", subIssueId: "b"}) { issue { number } } deleteIssue(input: {issueId: "x"}) { clientMutationId } }' 2 "$MUT deleteIssue"
GQ "aliased delete" 'mutation { a: deleteIssue(input: {issueId: "x"}) { clientMutationId } }' 2 "$MUT"
GQ "query then mutation" 'query { viewer { login } } mutation { deleteIssue(input: {issueId: "x"}) { clientMutationId } }' 2 "$MUT deleteIssue"
B "query as one quoted word" "gh api graphql -f 'query=$DELISSUE'" 2 "$MUT deleteIssue"
B "raw-field with equals" "gh api graphql --raw-field=query='$DELISSUE'" 2 "$MUT deleteIssue"
check "powershell tool, delete issue" PowerShell "gh api graphql -f query='$DELISSUE'" 2 "$MUT deleteIssue"
B "graphql --input" 'gh api graphql --input m.json' 2 "a GraphQL query the guard cannot read"
B "graphql query from a file" 'gh api graphql -F query=@m.graphql' 2 "a GraphQL query the guard cannot read"
B "graphql Approved still has the status line" 'gh api graphql -f query='"'"'mutation { updateProjectV2ItemFieldValue(input: {projectId: "P", itemId: "I", fieldId: "F", value: {singleSelectOptionId: "AID2"}}) { clientMutationId } }'"'" 2 "setting Approved on the board."

echo "== iteration 50: the mutations the skills send pass"
: > "$tmp/gh.log"
GQ "init update field options" 'mutation { updateProjectV2Field(input: {fieldId: "F", singleSelectOptions: [{name: "Backlog", color: GRAY, description: "Filed, not reviewed"}, {name: "Ready", color: GREEN, description: "Acceptance criteria reviewed; an agent may start (maintainer only)"}]}) { projectV2Field { ... on ProjectV2SingleSelectField { id } } } }' 0
GQ "init create view" 'mutation { createProjectV2View(input: {projectId: "P", name: "Board", layout: BOARD_LAYOUT, configuration: { visibleFieldIds: ["T", "P", "A"] }}) { projectV2View { id number layout verticalGroupByFields(first: 1) { nodes { ... on ProjectV2SingleSelectField { name } } } } } }' 0
GQ "init update view" 'mutation { updateProjectV2View(input: { viewId: "V", filter: "-label:epic,bug" }) { projectV2View { id } } }' 0
B "story add sub issue" "gh api graphql -f query='mutation(\$p:ID!,\$c:ID!){ addSubIssue(input:{issueId:\$p, subIssueId:\$c}){ issue { number } } }' -f p=I_1 -f c=I_1" 0
B "next last edited query" "gh api graphql -f query='query { repository(owner: \"o\", name: \"r\") { issue(number: 5) { lastEditedAt } } }'" 0
B "next approval timeline read" "gh api repos/o/r/issues/5/timeline --paginate --jq '.[] | select((.event == \"labeled\" or .event == \"unlabeled\") and .label.name == \"approved\") | [.event, .actor.login, .created_at] | @tsv'" 0
B "next approval reviews read" "gh api repos/o/r/pulls/6/reviews --paginate --jq '.[] | select(.state == \"APPROVED\" or .state == \"CHANGES_REQUESTED\" or .state == \"DISMISSED\") | [.user.login, .state, .submitted_at] | @tsv'" 0
B "next approval permission read" "gh api repos/o/r/collaborators/someone/permission --jq .permission" 0
B "next approval board script" 'bash "/p/scripts/approval.sh" --issue 5' 0
GQ "mutation word inside a string" 'query { search(query: "mutation { deleteIssue }", type: ISSUE, first: 1) { issueCount } }' 0
[ ! -s "$tmp/gh.log" ] || fail "the skills' own mutations: the guard called gh: $(cat "$tmp/gh.log")"

echo "== iteration 85: shell and eval wrappers"
B "bash -c merge" "bash -c 'gh pr merge 5 --squash'" 2 "$NOAUTO"
B "sh -c force push" 'sh -c "git push --force origin feat/5-x"' 2 "a force push."
B "zsh -c push main" "zsh -c 'git push origin main'" 2 "a push to main."
B "dash -c forced branch delete" "dash -c 'git branch -D feat/5-x'" 2 "$FBD"
B "/bin/sh -c" "/bin/sh -c 'gh pr merge 5'" 2 "$NOAUTO"
B "bash.exe -c" "bash.exe -c 'gh pr merge 5'" 2 "$NOAUTO"
B "bash -lc" "bash -lc 'cd /w/slot-1 && gh pr merge 5 --squash'" 2 "$NOAUTO"
B "bash -o pipefail -c" "bash -o pipefail -c 'gh pr merge 5'" 2 "$NOAUTO"
B "bash --norc -c" "bash --norc -c 'gh pr merge 5'" 2 "$NOAUTO"
B "bash -c --" "bash -c -- 'gh pr merge 5'" 2 "$NOAUTO"
B "assignment before bash -c" "X=1 bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "eval quoted" "eval 'gh pr merge 5 --squash'" 2 "$NOAUTO"
B "eval words" 'eval gh pr merge 5' 2 "$NOAUTO"
B "eval push to main" 'eval "git push origin HEAD:main"' 2 "a push to main."
B "nested bash -c" "bash -c \"bash -c 'gh pr merge 5'\"" 2 "$NOAUTO"
B "bash -c with joined quotes" "bash -c 'gh pr merge 5 '\"--squash\"" 2 "$NOAUTO"
B "bash -c with a substitution" "bash -c 'echo \"\$(gh pr merge 5)\"'" 2 "$NOAUTO"
B "bash -c status edit" 'bash -c "gh project item-edit --id I --project-id P --field-id F --single-select-option-id RID1"' 2 "setting Ready on the board."
B "bash -c graphql delete" "bash -c \"gh api graphql -f query='mutation { deleteIssue(input: {issueId: \\\"x\\\"}) { clientMutationId } }'\"" 2 "$MUT deleteIssue"
check "powershell tool, bash -c merge" PowerShell "bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "bash -c merge with --auto" "bash -c 'gh pr merge 5 --auto --squash'" 0
B "bash -c commit message" "bash -c 'git commit -m \"push --force main\"'" 0
B "bash script is no wrapper" 'bash "/p/scripts/slot.sh" --take feat/5-x --issue 5 --kind story' 0
B "-c after a script is its argument" "bash /p/s.sh -c 'gh pr merge 5'" 0
B "bash tests/check.sh" 'bash tests/check.sh' 0
B "bash -c with no string" 'bash -c' 0
B "eval with no words" 'eval' 0

echo "== iteration 85: nesting has a limit"
nest() { local s='echo x' i; for ((i = 0; i < $1; i++)); do s="echo \$($s)"; done; printf '%s' "$s"; }
B "65 nested substitutions" "$(nest 65)" 2 "more than 64 nested commands"
B "64 nested substitutions" "$(nest 64)" 0

echo "== iteration 85: a program the guard cannot read"
UNR="a command whose program is a variable or a substitution"
B "variable program merge" 'G=gh; $G pr merge 5 --squash' 2 "$UNR"
B "quoted variable program" '"$G" pr merge 5' 2 "$UNR"
B "braced variable program with gh in the command" 'G=gh; ${G} pr view 5' 2 "$UNR"
B "substitution program" '$(echo gh) pr merge 5' 2 "$UNR"
B "backtick program" '`echo gh` pr merge 5' 2 "$UNR"
B "ansi-c quoted program" "\$'gh' pr merge 5" 2 "$UNR"
B "variable program, rest merge" '$G api -X PUT repos/o/r/pulls/5/merge' 2 "$UNR"
B "variable program, force push" '$G push --force origin x' 2 "$UNR"
B "variable program, delete" '$G issue delete 5' 2 "$UNR"
B "variable program, branch -D" '$G branch -D x' 2 "$UNR"
B "variable program, item-edit" '$G project item-edit --id I' 2 "$UNR"
B "variable program, graphql" '$G api graphql -f query=x' 2 "$UNR"
B "program set in another segment" "G='gh pr merge 5'; \$G" 2 "$UNR"
B "variable program inside bash -c" "bash -c '\$G pr merge 5'" 2 "$UNR"
B "eval of a variable" "CMD='git push --force'; eval \"\$CMD\"" 2 "$UNR"
B "variable program, no token" '${G} pr view 5' 0
B "ARGUMENTS alone" '$ARGUMENTS' 0
B "quoted variable --version" '"$f" --version' 0
B "plugin root script" '${CLAUDE_PLUGIN_ROOT}/scripts/slot.sh --status' 0
B "TMPDIR script" '$TMPDIR/x.sh run' 0
B "rm of a variable" 'rm -rf "$d"' 0

echo "== iteration 85: here-document bodies"
NL=$'\n'
PRBODY='`scripts/guard.sh` reads the event from a file.'"$NL"'$G pr merge 5 is refused now.'"$NL"'bash -c '"'gh pr merge 5'"' is read now.'"$NL"'eval '"'git push --force'"' too.'
B "pr create body" "gh pr create --title \"x\" --body-file - <<'NIGHTMILL_PR_EOF'$NL$PRBODY${NL}NIGHTMILL_PR_EOF" 0
B "parts scan body" "bash \"/p/scripts/parts.sh\" --scan --issue 5 --pr - --commits /w/slot-1 origin/main..HEAD <<'NIGHTMILL_PR_EOF'$NL$PRBODY${NL}NIGHTMILL_PR_EOF" 0
many=''; for ((i = 0; i < 65; i++)); do many="$many"'`x`'"$NL"; done
B "65 backticked body lines" "cat <<'EOF'$NL${many}EOF" 0
B "indented delimiter with <<-" "cat <<-EOF$NL"'$G pr merge 5'"$NL"$'\tEOF' 0
B "body line merge is still refused" "cat <<'EOF'${NL}gh pr merge 5${NL}EOF" 2 "$NOAUTO"
B "operator line is no body" "\$G pr merge 5 --body-file - <<'EOF'${NL}x${NL}EOF" 2 "$UNR"
B "after the delimiter no body" "cat <<'EOF'${NL}x${NL}EOF${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "genuine data body" "cat <<'EOF'${NL}"'`echo gh` pr merge 5 and `x` are data.'"${NL}EOF" 0
B "comment before << is no operator" "true # <<X${NL}bash -c 'gh pr merge 5 --squash'" 2 "$NOAUTO"
B "comment before << unreadable" "true # <<X${NL}"'$G pr merge 5' 2 "$UNR"
B "arithmetic << is no operator" "(( a << 2 ))${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "substituted arithmetic << is no operator" "echo \$(( a << 2 ))${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "escaped << is no operator" "echo \\<<X${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "quoted << is no operator" "echo \"<<X\"${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "<< without delimiter" "cat <<${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"
B "<< on a body line" "cat <<'EOF'${NL}x <<Y${NL}EOF${NL}bash -c 'gh pr merge 5'" 2 "$NOAUTO"

echo "== iteration 85: the guard fails closed"
# fcheck <name> <tool> <command> <exit code> [stderr text]: the guard $fguard, $fbin first on the PATH
fbin="$tmp/crash"; fguard="$G"; fproj="$tmp/proj"; fplug=""
mkdir -p "$fbin"
printf '#!/bin/sh\nexit 139\n' > "$fbin/awk"; chmod +x "$fbin/awk"
frun() { # frun <event text>: sets code, err and out
  local errf="$tmp/ferr.txt" penv=()
  [ -z "$fplug" ] || penv=(CLAUDE_PLUGIN_ROOT="$fplug")
  env CLAUDE_PROJECT_DIR="$fproj" PATH="$fbin:$tmp/bin:$PATH" ${penv[@]+"${penv[@]}"} bash "$fguard" <<< "$1" > "$tmp/fout.txt" 2> "$errf"
  code=$?; err=$(cat "$errf"); out=$(cat "$tmp/fout.txt")
}
fcheck() {
  frun '{"tool_name":"'"$2"'","tool_input":{"command":"'"$(jstr "$3")"'"},"cwd":"'"$tmp"'"}'
  [ "$code" = "$4" ] || fail "$1: expected exit $4, got $code (stderr: $err)"
  if [ "$4" = 0 ]; then
    [ -z "$err$out" ] || fail "$1: expected no output, got: $err$out"
  else
    case "$err" in *"nightmill guard: refused: "*) ;; *) fail "$1: not a guard line: $err";; esac
    [ -z "${5:-}" ] || case "$err" in *"$5"*) ;; *) fail "$1: stderr lacks '$5': $err";; esac
  fi
}
FC="the guard failed"
FR="the guard failed (the event could not be read)"
fcheck "crash: gh" Bash 'gh pr view 5' 2 "$FR"
fcheck "crash: git" Bash 'git status' 2 "$FC"
fcheck "crash: cd then gh" Bash 'cd /w && gh pr view 5' 2 "$FC"
fcheck "crash: assignment then git" Bash 'X=1 git status' 2 "$FC"
fcheck "crash: path to git" Bash '/usr/bin/git status' 2 "$FC"
fcheck "crash: plugin script" Bash 'bash "/p/scripts/slot.sh" --status' 2 "$FC"
fcheck "crash: eval" Bash 'eval ls' 2 "$FC"
fcheck "crash: ls" Bash 'ls -la' 0
fcheck "crash: echo gh" Bash 'echo "gh"' 0
fcheck "crash: other tool" Edit 'gh pr merge 5' 0
frun 'this is not json'
{ [ "$code" = 0 ] && [ -z "$err$out" ]; } || fail "crash: not json: expected exit 0 and no output, got $code: $err$out"
fproj="$tmp/bare"; fcheck "crash: no config" Bash 'gh pr merge 5' 0; fproj="$tmp/proj"
fcheck "crash: self-test call" Bash "bash \"$here/scripts/guard.sh\" --self-test" 0
fplug="$here"
fcheck "crash: self-test call with the plugin root" Bash 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh" --self-test' 0
fplug=""
mkdir -p "$tmp/other/scripts"; cp "$G" "$tmp/other/scripts/guard.sh"
fcheck "crash: self-test of another copy" Bash "bash \"$tmp/other/scripts/guard.sh\" --self-test" 2 "$FC"
fcheck "crash: self-test then merge" Bash "bash \"$here/scripts/guard.sh\" --self-test; gh pr merge 5" 2 "$FC"
fcheck "crash: self-test with an assignment" Bash "X=1 bash \"$here/scripts/guard.sh\" --self-test" 2 "$FC"
fcheck "crash: self-test with a fourth word" Bash "bash \"$here/scripts/guard.sh\" --self-test x" 2 "$FC"
fcheck "crash: self-test with a backslash" Bash "bash \"$here/scripts\\guard.sh\" --self-test" 2 "$FC"
fcheck "crash: self-test of a drive path elsewhere" Bash 'bash "C:\nightmill-none\scripts\guard.sh" --self-test' 2 "$FC"
if command -v cygpath > /dev/null 2>&1; then
  hw=$(cygpath -w "$here"); hm=$(cygpath -m "$here")
  fcheck "crash: self-test, C:\\ path" Bash "bash \"$hw\\scripts\\guard.sh\" --self-test" 0
  fcheck "crash: self-test, C:/ path" Bash "bash \"$hm/scripts/guard.sh\" --self-test" 0
  fcheck "crash: self-test, mixed path" Bash "bash \"$hw/scripts/guard.sh\" --self-test" 0
  fplug="$hw"
  fcheck "crash: self-test, plugin root as C:\\" Bash 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/guard.sh" --self-test' 0
  fplug=""
  fcheck "crash: self-test, ; in a Windows path" Bash "bash \"$hw\\scripts\\guard.sh;x\" --self-test" 2 "$FC"
else
  echo "SKIP: no cygpath (not Git Bash)"
fi
# input that is not valid JSON, with the real awk
fbin="$tmp/realbin"; mkdir -p "$fbin"
frun '{"tool_name":"Bash","tool_input":{"command":"gh pr merge 5"'
[ "$code" = 2 ] || fail "cut-off event with gh: expected exit 2, got $code ($err)"
case "$err" in *"$FR"*) ;; *) fail "cut-off event with gh: stderr lacks '$FR': $err";; esac
frun '{"tool_name":"Bash","tool_input":{"command":"ls"'
{ [ "$code" = 0 ] && [ -z "$err$out" ]; } || fail "cut-off event with ls: expected exit 0 and no output, got $code: $err$out"
# F2: the rules do not run to the end
realawk=$(command -v awk)
fbin="$tmp/f2"; mkdir -p "$fbin"
cat > "$fbin/awk" <<AWK
#!/bin/sh
case "\$*" in *judge_gh*) exit 139;; esac
exec "$realawk" "\$@"
AWK
chmod +x "$fbin/awk"
fcheck "rules crash: gh" Bash 'gh pr view 5' 2 "its rules did not run to the end"
fcheck "rules crash: ls" Bash 'ls' 0
# F3: an unplanned stop of the script
mkdir -p "$tmp/f3/scripts"; cp -R "$here/scripts/lib" "$tmp/f3/scripts/lib"
sed '/^trap .*EXIT/a\
: "$no_such_variable"' "$G" > "$tmp/f3/scripts/guard.sh"
fbin="$tmp/realbin"; fguard="$tmp/f3/scripts/guard.sh"
fcheck "unplanned stop: gh" Bash 'gh pr view 5' 2 "the guard failed (it stopped with exit 1)"
fcheck "unplanned stop: ls" Bash 'ls' 0
fguard="$G"
# decision 5: the event is read from a file, so mawk's crash on /dev/stdin does not matter
if command -v mawk > /dev/null 2>&1; then
  fbin="$tmp/mawkbin"; mkdir -p "$fbin"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v mawk)" > "$fbin/awk"; chmod +x "$fbin/awk"
  fcheck "mawk: merge" Bash 'gh pr merge 5 --squash' 2 "$NOAUTO"
  fcheck "mawk: force push" Bash 'git push --force origin x' 2 "a force push."
  fcheck "mawk: gh pr view" Bash 'gh pr view 5' 0
else
  echo "SKIP: no mawk on this machine"
fi

echo "== iteration 85: --self-test"
st=$(bash "$G" --self-test < /dev/null 2>&1); code=$?
{ [ "$st" = "guard: works" ] && [ "$code" = 0 ]; } || fail "--self-test: expected 'guard: works' and exit 0, got $code: $st"
st=$(PATH="$tmp/crash:$PATH" bash "$G" --self-test < /dev/null 2>&1); code=$?
{ [ "$st" = "guard: fails closed: the event could not be read" ] && [ "$code" = 1 ]; } || fail "--self-test with a crashing awk: got $code: $st"
mkdir -p "$tmp/st/scripts"; cp -R "$here/scripts/lib" "$tmp/st/scripts/lib"
{ head -n 1 "$G"; echo 'if [ "${1:-}" != --self-test ]; then cat > /dev/null; exit 0; fi'; tail -n +2 "$G"; } > "$tmp/st/scripts/guard.sh"
st=$(bash "$tmp/st/scripts/guard.sh" --self-test < /dev/null 2>&1); code=$?
case "$st" in "guard: does not work: exit 0 for gh pr merge 1 --squash"*) ;; *) fail "--self-test with a guard that lets a merge through: got: $st";; esac
[ "$code" = 1 ] || fail "--self-test with a guard that lets a merge through: expected exit 1, got $code"

echo "== the verdict before an auto-merge"
# body_is <text>: what gh pr view prints for the pull request (printf '%b' keeps escapes such as \r and \n)
body_is() { rm -f "$tmp/body"; [ -z "${1:-}" ] || printf '%b\n' "$1" > "$tmp/body"; }
rm -f "$tmp/body" "$tmp/body.fail" "$tmp/body.slow"
MERGE='gh pr merge 5 --auto --squash'
VERIFIED='Verdict: reproduced yes, fixed verified'
REFV="auto-merge of a pull request whose verdict is"
TWO="two auto-merges, or an auto-merge and a status edit"
nviews() { grep -c '^pr view' "$tmp/gh.log" || true; }
nfl() { grep -c '^project field-list' "$tmp/gh.log" || true; }
V() { # V <name> <body> <command> <exit code> [stderr text]
  body_is "$2"; : > "$tmp/gh.log"
  B "$1" "$3" "$4" "${5:-}"
}
V "verdict verified" "$VERIFIED" "$MERGE" 0
V "verdict partial" 'Verdict: reproduced yes, fixed partial' "$MERGE" 2 "$REFV \"Verdict: reproduced yes, fixed partial\"."
V "verdict failed" 'Verdict: reproduced yes, fixed failed' "$MERGE" 2 "$REFV \"Verdict: reproduced yes, fixed failed\"."
V "verdict not reproduced" 'Verdict: reproduced no, fixed failed' "$MERGE" 2 "$REFV \"Verdict: reproduced no, fixed failed\"."
V "verdict verified with a trailing CR" "Closes #5\\r\\n$VERIFIED\\r" "$MERGE" 0
V "two verdict lines, one partial" "$VERIFIED\\nVerdict: reproduced yes, fixed partial" "$MERGE" 2 "fixed partial"
V "criteria all met" 'Criteria met: 3 of 3' "$MERGE" 0
V "criteria not all met" 'Criteria met: 2 of 3; not met: 3' "$MERGE" 2 "$REFV \"Criteria met: 2 of 3; not met: 3\"."
V "criteria of a part, all met" 'Criteria met: 2 of 2 in part 1 of 3' "$MERGE" 0
V "criteria of an empty part" 'Criteria met: 0 of 0 in part 2 of 3' "$MERGE" 0
V "criteria of a part, one not met" 'Criteria met: 1 of 2 in part 1 of 2; not met: 2' "$MERGE" 2 "$REFV"
V "a body with neither line" 'Closes #5\nWritten by the implementer role on a model.' "$MERGE" 0
body_is "$VERIFIED"; : > "$tmp/gh.log"; : > "$tmp/body.fail"
B "pr view fails" "$MERGE" 2 "could not be read"
rm -f "$tmp/body.fail"
V "disable auto reads nothing" 'Verdict: reproduced yes, fixed partial' 'gh pr merge 5 --disable-auto' 0
[ "$(nviews)" = 0 ] || fail "disable auto: the guard read the body: $(cat "$tmp/gh.log")"
V "merge without auto reads nothing" 'Verdict: reproduced yes, fixed partial' 'gh pr merge 5 --squash' 2 "$NOAUTO"
[ "$(nviews)" = 0 ] || fail "merge without auto: the guard read the body: $(cat "$tmp/gh.log")"
V "-R is passed on" "$VERIFIED" 'gh -R o/r pr merge 5 --auto --squash' 0
grep -qxF 'pr view 5 --repo o/r --json body -q .body' "$tmp/gh.log" || fail "-R: the call is not 'pr view 5 --repo o/r --json body -q .body': $(cat "$tmp/gh.log")"
V "verdict partial inside bash -c" 'Verdict: reproduced yes, fixed partial' "bash -c 'gh pr merge 5 --auto --squash'" 2 "$REFV"
body_is 'Verdict: reproduced yes, fixed partial'
check "verdict partial, powershell tool" PowerShell "$MERGE" 2 "$REFV"
V "two auto-merges" "$VERIFIED" "$MERGE && gh pr merge 6 --auto --squash" 2 "$TWO"
[ "$(nviews)" = 1 ] || fail "two auto-merges: expected one pr view, got $(nviews): $(cat "$tmp/gh.log")"
grep -qxF 'pr view 5 --json body -q .body' "$tmp/gh.log" || fail "two auto-merges: the one read is not that of 5: $(cat "$tmp/gh.log")"
V "status edit then auto-merge" "$VERIFIED" "$EDIT SID3 && $MERGE" 2 "$TWO"
{ [ "$(nfl)" = 1 ] && [ "$(nviews)" = 0 ]; } || fail "status edit then auto-merge: expected one field-list and no pr view: $(cat "$tmp/gh.log")"
V "auto-merge then status edit" "$VERIFIED" "$MERGE && $EDIT SID3" 2 "$TWO"
{ [ "$(nfl)" = 0 ] && [ "$(nviews)" = 1 ]; } || fail "auto-merge then status edit: expected one pr view and no field-list: $(cat "$tmp/gh.log")"
V "two status edits make one lookup" "$VERIFIED" "$EDIT SID3 && $EDIT SID3" 0
[ "$(nfl)" = 1 ] || fail "two status edits: expected one field-list, got $(nfl): $(cat "$tmp/gh.log")"
proj="$tmp/slow"
body_is "$VERIFIED"; : > "$tmp/gh.log"; : > "$tmp/body.slow"
t0=$SECONDS
B "a slow pr view is ended at the limit" "$MERGE && gh pr merge 6 --auto --squash" 2 "no answer from gh pr view within 1 s"
t1=$SECONDS
rm -f "$tmp/body.slow"; proj="$tmp/proj"
sleep 1
[ "$(nviews)" = 1 ] || fail "slow pr view: expected one pr view, got $(nviews): $(cat "$tmp/gh.log")"
[ $((t1 - t0)) -lt 5 ] || fail "slow pr view: the guard took $((t1 - t0)) s, not less than 5"
body_is ""

echo "== everything else"
: > "$tmp/gh.log"
B "no status edit" 'gh pr view 5' 0
[ ! -s "$tmp/gh.log" ] || fail "gh pr view: the guard called gh: $(cat "$tmp/gh.log")"
check "other tool" Edit 'gh pr merge 5 --squash' 0
check "powershell tool, merge" PowerShell 'gh pr merge 5 --squash' 2 "$NOAUTO"
run_guard "$proj" 'this is not json'
[ "$code" = 0 ] || fail "invalid JSON: expected exit 0, got $code"
[ -z "$err$out" ] || fail "invalid JSON: expected no output, got: $err$out"
run_guard "$tmp/bare" '{"tool_name":"Bash","tool_input":{"command":"gh pr merge 5 --admin"}}'
[ "$code" = 0 ] || fail "no nightmill.json: expected exit 0, got $code"
[ -z "$err$out" ] || fail "no nightmill.json: expected no output, got: $err$out"

echo "== iteration 129: with approval.byRule on, the guard refuses every other way to set Approved as before"
mkdir -p "$tmp/rule/.claude"
cat > "$tmp/rule/.claude/nightmill.json" <<'JSON'
{ "github": { "owner": "o", "projectNumber": 7 }, "approval": { "byRule": { "enabled": true, "priorities": ["Low"], "areas": ["docs"] } } }
JSON
proj="$tmp/rule"
: > "$tmp/gh.log"
B "rule on: item-edit Approved" "$EDIT AID2" 2 "setting Approved on the board."
B "rule on: item-edit Approved with =" 'gh project item-edit --id I --project-id P --field-id F --single-select-option-id=AID2' 2 "setting Approved on the board."
B "rule on: item-edit Ready" "$EDIT RID1" 2 "setting Ready on the board."
B "rule on: graphql Approved" 'gh api graphql -f query='"'"'mutation { updateProjectV2ItemFieldValue(input: {projectId: "P", itemId: "I", fieldId: "F", value: {singleSelectOptionId: "AID2"}}) { clientMutationId } }'"'" 2 "setting Approved on the board."
B "rule on: item-edit other status" "$EDIT SID3" 0
B "spec approval by rule" 'bash "/p/scripts/approval.sh" --issue 5 --by-rule' 0
proj="$tmp/proj"

echo "== iteration 142: with approval.required false, the guard refuses every status edit to Approved and Ready as before"
mkdir -p "$tmp/off/.claude"
cat > "$tmp/off/.claude/nightmill.json" <<'JSON'
{ "github": { "owner": "o", "projectNumber": 7 }, "approval": { "required": false } }
JSON
proj="$tmp/off"
: > "$tmp/gh.log"
B "approval off: item-edit Approved" "$EDIT AID2" 2 "setting Approved on the board."
B "approval off: item-edit Ready" "$EDIT RID1" 2 "setting Ready on the board."
B "approval off: graphql Approved" 'gh api graphql -f query='"'"'mutation { updateProjectV2ItemFieldValue(input: {projectId: "P", itemId: "I", fieldId: "F", value: {singleSelectOptionId: "AID2"}}) { clientMutationId } }'"'" 2 "setting Approved on the board."
B "approval off: graphql Ready" 'gh api graphql -f query='"'"'mutation { updateProjectV2ItemFieldValue(input: {projectId: "P", itemId: "I", fieldId: "F", value: {singleSelectOptionId: "RID1"}}) { clientMutationId } }'"'" 2 "setting Ready on the board."
B "approval off: spec passes" 'bash "/p/scripts/approval.sh" --issue 5 --by-rule' 0
B "approval off: next's check" 'bash "/p/scripts/approval.sh" --issue 5 --marked' 0
proj="$tmp/proj"

echo "== the command hooks/hooks.json wires"
cmd=$(grep '"command":' "$here/hooks/hooks.json" | grep 'guard.sh' | sed 's/^[^:]*: *"//; s/",* *$//; s/\\"/"/g')
[ -n "$cmd" ] || fail "hooks/hooks.json wires no guard.sh command"
cmd=${cmd//'${CLAUDE_PLUGIN_ROOT}'/$here}
ev='{"tool_name":"Bash","tool_input":{"command":"gh pr merge 5 --squash"},"cwd":"'$tmp'"}'
CLAUDE_PROJECT_DIR="$tmp/proj" PATH="$tmp/bin:$PATH" bash -c "$cmd" <<< "$ev" > /dev/null 2> "$tmp/err.txt"
code=$?
[ "$code" = 2 ] || fail "hooks.json command: expected exit 2, got $code"

echo "GUARD OK"
