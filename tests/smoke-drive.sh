#!/usr/bin/env bash
# tests/smoke-drive.sh - scripts/drive.sh against a fake claude, a fake gh and throwaway slots (iteration 52, #164;
# docs/specs/iteration-52-unattended-driver.md, "Tests"; iteration 53, #165, docs/specs/iteration-53-run-limits.md: the
# flags, the run ledger, the pause flag and the limits). Needs bash and awk, no network.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
D="$here/scripts/drive.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-drive.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp/runs"
mkdir -p "$TMPDIR" "$tmp/bin"
fx="$here/tests/fixtures/drive"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$D" ] || fail "scripts/drive.sh does not exist"

# --- the fake gh ---
# iteration 141 (#521): the dependency query is answered by tests/fixtures/deps/gh-deps.sh, without dependencies unless
# a case sets DEPS_FIX; the card of an issue of kind board is its status on $BOARD
export FAKE_DEPS="$here/tests/fixtures/deps/gh-deps.sh"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
all="$*"
echo "${all//$'\n'/ }" >> "${GH_LOG:-/dev/null}"
case "$*" in *blockedBy*) DEPS_BOARD=${BOARD:-} exec bash "$FAKE_DEPS" "$@" ;; esac
case "${1:-} ${2:-}" in
  "auth status")
    if [ -n "${GH_AUTH_FAIL:-}" ]; then echo "fake gh: not logged in" >&2; exit 1; fi
    exit 0 ;;
  "project item-list")
    # one failed board read after a step that ran the action boardfail (iteration 136)
    if [ -f "${BOARDFAIL:-/nonexistent}" ]; then rm -f "$BOARDFAIL"; echo "fake gh: no board" >&2; exit 1; fi
    awk -F'\t' 'BEGIN { printf "{\"items\": ["; n = 0 }
      { if (n++) printf ","
        printf "{\"id\":\"PVTI_%s\",\"content\":{\"number\":%s,\"title\":\"%s\",\"type\":\"Issue\"},\"labels\":[\"%s\"],\"status\":\"%s\"", $1, $1, $5, $4, $2
        if ($3 != "") printf ",\"priority\":\"%s\"", $3
        printf ",\"title\":\"%s\"}", $5 }
      END { print "], \"totalCount\": " n "}" }' "$BOARD"
    exit 0 ;;
  "pr list")
    # a row: number, state, closing issue (0 for none), then optionally the head commit, the head branch and the title
    if [ -n "${GH_PR_FAIL:-}" ]; then echo "fake gh: pr list refused" >&2; exit 1; fi
    awk -F'\t' 'BEGIN { printf "["; n = 0 }
      { if (n++) printf ","
        printf "{\"number\":%s,\"state\":\"%s\",\"headRefName\":\"%s\",\"title\":\"%s\"", $1, $2, ($5 != "" ? $5 : "b" $1), $6
        if ($4 != "") printf ",\"headRefOid\":\"%s\"", $4
        printf ",\"closingIssuesReferences\":[%s]}", ($3 != "0" ? "{\"number\":" $3 "}" : "") }
      END { print "]" }' "$PRS"
    exit 0 ;;
  "issue comment")
    if [ -n "${GH_COMMENT_FAIL:-}" ]; then echo "fake gh: comment refused" >&2; exit 1; fi
    prev=""
    for a in "$@"; do
      if [ "$prev" = "--body-file" ]; then cp "$a" "$COMMENT"; cp "$a" "$COMMENT.${3:-0}"; fi
      prev=$a
    done
    exit 0 ;;
  "issue edit")
    if [ -n "${GH_EDIT_FAIL:-}" ]; then echo "fake gh: edit refused" >&2; exit 1; fi
    exit 0 ;;
  "issue view")
    case "$*" in
      *assignees*)
        case " ${GH_VIEW_FAIL:-} " in *" $3 "*) echo "fake gh: view refused" >&2; exit 1 ;; esac
        if [ -f "${ISSUES:-/nonexistent}/$3.json" ]; then cat "$ISSUES/$3.json"; else echo '{"assignees":[],"updatedAt":"2020-01-01T00:00:00Z"}'; fi
        exit 0 ;;
    esac
    if [ -f "${ISSUE_COMMENTS:-/nonexistent}" ]; then cat "$ISSUE_COMMENTS"; else echo '{"comments":[]}'; fi
    exit 0 ;;
  "api user") echo agent; exit 0 ;;
  "api graphql")
    # the history of the run (iteration 54, #166): its board query holds repositoryOwner; the board is empty, or the
    # call fails with a message that names a path (HIST_GH_FAIL)
    case "$*" in
      *repositoryOwner*)
        if [ -n "${HIST_GH_FAIL:-}" ]; then echo "fake gh: cannot read /nowhere/board-cache/page.json" >&2; exit 1; fi
        echo '{"data":{"repositoryOwner":{"projectV2":{"items":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}'
        exit 0 ;;
    esac
    if [ -n "${EPIC_FOR:-}" ] && case "$*" in *"issue(number: $EPIC_FOR)"*) true ;; *) false ;; esac; then
      cat "$EPIC_FILE"
    else
      echo '{"data":{"repository":{"issue":{"parent":null}}}}'
    fi
    exit 0 ;;
esac
echo "fake gh: unexpected call" >&2
exit 1
GH
# --- the fake claude: one line of $SCRIPT per step; actions separated by spaces ---
#   status:N:Name  pr:P:STATE:N  stop  clock:+S  bg  hang  exit:C  stopped:Text_with_underscores  cost:X  turns:T  long
#   dur:MS  subtype:S (the result's subtype, default success)  pause (commit limits.paused true and push it from the main checkout)
#   usage:I:O:R:W (the result's usage object: input, output, cache read, cache creation)  model:NAME:I:O:R:W (one entry of modelUsage,
#   repeatable, NAME written into the JSON key as given)  badusage (usage with a string and a fraction)  manymodels:N (N entries of
#   modelUsage, m1 to mN)  nojson (standard output is not JSON)
#   modelerrstderr (an is_error result without the selected-model text, which is on standard error instead, exit 1)
#   commit:<branch> (one commit on that branch, the main checkout not switched)  branch:<branch> (a branch at main)
#   merged:<branch> (someone else's commit on origin's base branch, and a local branch at it)  boardfail (the next board read fails)
#   claim:N and gend:N (the grant-use or grant-end line of issue N in $LEDGER, iteration 148)
#   modelerr (an is_error result that says the selected model cannot be used, exit 1)  rolestop (an is_error result with the Stopped: line of a role whose model cannot be used, exit 1)
#   every call with --model <m> has the entry <m> (1:1:1:1) at the head of modelUsage; every call is written to $ARGV_LOG
cat > "$tmp/bin/claude" <<'CL'
#!/usr/bin/env bash
echo "$*" >> "$CLAUDE_LOG"
# the exact argument vector (iteration 108, #535): the count, then each argument, 037 separated
{ printf '%s' "$#"; for a in "$@"; do printf '\037%s' "$a"; done; printf '\n'; } >> "$ARGV_LOG"
model_arg=""; prev=""
for a in "$@"; do [ "$prev" != "--model" ] || model_arg=$a; prev=$a; done
echo "left=${NIGHTMILL_ISSUES_LEFT:-} started=${NIGHTMILL_RUN_STARTED:-}" >> "$ENV_LOG"
echo "${NIGHTMILL_RUN-unset}" >> "$ENV_LOG.run"
k=0
[ -f "$STEPFILE" ] && k=$(cat "$STEPFILE")
k=$((k + 1))
echo "$k" > "$STEPFILE"
line=$(sed -n "${k}p" "$SCRIPT")
cost=0.10; turns=3; code=0; stopped=""; long=""; dur=1500; subtype=success
usage_json=""; models_json=""; nojson=""; fakeerr=""; fakestderr=""
# a call with --model reports it in modelUsage, before the entries of model: actions
[ -z "$model_arg" ] || models_json="\"$model_arg\":{\"inputTokens\":1,\"outputTokens\":1,\"cacheReadInputTokens\":1,\"cacheCreationInputTokens\":1,\"costUSD\":0.01}"
for a in $line; do
  case "$a" in
    status:*) IFS=: read -r _ n s <<<"$a"; awk -F'\t' -v OFS='\t' -v n="$n" -v s="${s//_/ }" '$1 == n { $2 = s } { print }' "$BOARD" > "$BOARD.new"; mv "$BOARD.new" "$BOARD" ;;
    pr:*) IFS=: read -r _ p st n <<<"$a"; printf '%s\t%s\t%s\n' "$p" "$st" "$n" >> "$PRS" ;;
    stop) touch "$STOPFILE" ;;
    clock:*) v=$(cat "$NIGHTMILL_CLOCK_FILE"); echo $((v + ${a#clock:+})) > "$NIGHTMILL_CLOCK_FILE" ;;
    bg) sleep 300 >/dev/null 2>&1 & echo $! > "$BGPID" ;;
    hang) echo $$ > "$STEPPID"; sleep 60 & echo $! > "$BGPID"; wait ;;
    exit:*) code=${a#exit:} ;;
    stopped:*) stopped=${a#stopped:}; stopped=${stopped//_/ } ;;
    cost:*) cost=${a#cost:} ;;
    turns:*) turns=${a#turns:} ;;
    long) long=1 ;;
    dur:*) dur=${a#dur:} ;;
    subtype:*) subtype=${a#subtype:} ;;
    usage:*) IFS=: read -r _ ui uo ur uw <<<"$a"
      usage_json=",\"usage\":{\"input_tokens\":$ui,\"output_tokens\":$uo,\"cache_creation_input_tokens\":$uw,\"cache_read_input_tokens\":$ur}" ;;
    badusage) usage_json=',"usage":{"input_tokens":"12","output_tokens":1.5}' ;;
    model:*) IFS=: read -r _ mn mi mo mr mw <<<"$a"
      models_json="$models_json${models_json:+,}\"$mn\":{\"inputTokens\":$mi,\"outputTokens\":$mo,\"cacheReadInputTokens\":$mr,\"cacheCreationInputTokens\":$mw,\"costUSD\":0.01}" ;;
    manymodels:*) for ((mk = 1; mk <= ${a#manymodels:}; mk++)); do
        models_json="$models_json${models_json:+,}\"m$mk\":{\"inputTokens\":$mk,\"outputTokens\":1,\"cacheReadInputTokens\":2,\"cacheCreationInputTokens\":3,\"costUSD\":0.01}"
      done ;;
    nojson) nojson=1 ;;
    commit:*) cb=${a#commit:}
      par=$(git -C "$MAIN" rev-parse -q --verify "refs/heads/$cb" || git -C "$MAIN" rev-parse main)
      sha=$(git -C "$MAIN" commit-tree "$par^{tree}" -p "$par" -m work)
      git -C "$MAIN" update-ref "refs/heads/$cb" "$sha" ;;
    branch:*) git -C "$MAIN" branch "${a#branch:}" main ;;
    merged:*) par=$(git -C "$MAIN" rev-parse origin/main)
      sha=$(git -C "$MAIN" commit-tree "$par^{tree}" -p "$par" -m theirs)
      git -C "$MAIN" push -q origin "$sha:refs/heads/main"
      git -C "$MAIN" branch "${a#merged:}" "$sha" ;;
    # iteration 148 (#528): what a session writes into the record: the claim of a granted run, and its end
    claim:* | gend:*) gn=${a#*:}; gk=grant-use; [ "${a%%:*}" = claim ] || gk=grant-end
      gt=$(awk -F'\t' -v n="$gn" '$1 == "grant" && $11 == n { t = $2 } END { print t }' "$LEDGER")
      printf '%s\t2027-01-15T08:00:00Z\t\t%s\t\t\t\t\t\t\t%s\n' "$gk" "$gt" "$gn" >> "$LEDGER" ;;
    boardfail) touch "$BOARDFAIL" ;;
    modelerr) fakeerr="There's an issue with the selected model ($model_arg). It may not exist or you may not have access to it. Run /model to pick a different model."; code=1 ;;
    modelerrstderr) fakeerr="Execution error"; fakestderr="There's an issue with the selected model ($model_arg). It may not exist or you may not have access to it. Run /model to pick a different model."; code=1 ;;
    rolestop) fakeerr="Stopped: the tester role cannot run on haiku: There's an issue with the selected model (haiku). It may not exist or you may not have access to it. Nothing was started on another model."; code=1 ;;
    pause)
      awk '{ l[NR] = $0 } END { for (i = 1; i < NR; i++) print l[i]; print "  ,\"limits\": { \"paused\": true }"; print l[NR] }' "$MAIN/.claude/nightmill.json" > "$MAIN/.claude/nightmill.json.new"
      mv "$MAIN/.claude/nightmill.json.new" "$MAIN/.claude/nightmill.json"
      git -C "$MAIN" commit -q -am "pause" && git -C "$MAIN" push -q origin main ;;
  esac
done
if [ -n "$fakeerr" ]; then
  [ -z "$fakestderr" ] || echo "$fakestderr" >&2
  extra="$usage_json"
  [ -z "$models_json" ] || extra="$extra,\"modelUsage\":{$models_json}"
  printf '{"type":"result","subtype":"success","is_error":true,"result":"%s","duration_ms":%s,"total_cost_usd":%s,"num_turns":%s%s}\n' "$fakeerr" "$dur" "$cost" "$turns" "$extra"
  exit "$code"
fi
if [ -n "$long" ]; then
  msg=$(head -c 70000 /dev/zero | tr '\0' 'x')
else
  msg="Done with step $k."
  [ -z "$stopped" ] || msg="$msg\\nStopped: $stopped"
  [ -n "$stopped" ] || msg="$msg\\nAll good."
fi
if [ -n "$nojson" ]; then echo "this is not json"; exit "$code"; fi
extra="$usage_json"
[ -z "$models_json" ] || extra="$extra,\"modelUsage\":{$models_json}"
printf '{"type":"result","subtype":"%s","result":"%s","duration_ms":%s,"total_cost_usd":%s,"num_turns":%s%s}\n' "$subtype" "$msg" "$dur" "$cost" "$turns" "$extra"
exit "$code"
CL
chmod +x "$tmp/bin/gh" "$tmp/bin/claude"

# new_case <name> [config members after the github block]: a fresh origin, main checkout and config
case_n=0
new_case() {
  case_n=$((case_n + 1))
  c="$tmp/case$case_n"
  mkdir -p "$c"
  git init -q --bare -b main "$c/origin.git"
  git clone -q "$c/origin.git" "$c/main" 2>/dev/null
  main="$c/main"
  git -C "$main" config user.email t@example.com
  git -C "$main" config user.name t
  git -C "$main" checkout -q -b main 2>/dev/null || true
  mkdir -p "$main/.claude"
  local extra=${1-'"unattended": { "summaryIssue": 9, "maxMinutes": 60 }'}
  local slots=${2:-2} room=${3:-false}
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": %s },\n  "parallel": { "roomCheck": %s }%s\n}\n' "$slots" "$room" "${extra:+,$'\n'  $extra}" > "$main/.claude/nightmill.json"
  git -C "$main" add -A
  git -C "$main" commit -q -m init
  git -C "$main" push -q origin main 2>/dev/null
  git -C "$main" remote set-head origin main >/dev/null 2>&1
  git -C "$main" fetch -q origin
  export BOARD="$c/board.tsv" PRS="$c/prs.tsv" SCRIPT="$c/script.txt" GH_LOG="$c/gh.log" CLAUDE_LOG="$c/claude.log" ARGV_LOG="$c/argv.log"
  export ENV_LOG="$c/env.log" MAIN="$main" EPIC_FILE="$fx/../gate/epic-paused.json" LEDGER="$c/wt/.slots/ledger.tsv"
  export COMMENT="$c/comment.md" STEPFILE="$c/step.n" BGPID="$c/bg.pid" STEPPID="$c/step.pid"
  export NIGHTMILL_CLOCK_FILE="$c/clock" STOPFILE="$main/.git/nightmill-stop"
  export ISSUES="$c/issues" BOARDFAIL="$c/boardfail"
  mkdir -p "$ISSUES"
  : > "$PRS"; : > "$SCRIPT"; echo 1800000000 > "$NIGHTMILL_CLOCK_FILE"
  unset GH_AUTH_FAIL GH_COMMENT_FAIL GH_EDIT_FAIL GH_PR_FAIL GH_VIEW_FAIL EPIC_FOR ISSUE_COMMENTS HIST_GH_FAIL DEPS_FIX DEPS_MODE
}
board() { cp "$fx/$1" "$BOARD"; }
script() { printf '%s\n' "$@" > "$SCRIPT"; }
# drive [script path]: run the driver in the main checkout; out.txt, err.txt, $code
drive() {
  local d=${1:-$D}
  (cd "$main" && PATH="$tmp/bin:$PATH" bash "$d") > "$c/out.txt" 2> "$c/err.txt"
  code=$?
}
calls() { [ -f "$CLAUDE_LOG" ] && wc -l < "$CLAUDE_LOG" | tr -d ' ' || echo 0; }
has() { grep -qF -- "$2" "$1" || fail "$3: '$2' not found in $(basename "$1")"; }
hasnt() { if [ -f "$1" ] && grep -qF -- "$2" "$1"; then fail "$3: '$2' found in $(basename "$1")"; fi; }
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected ($(cat "$c/err.txt" "$c/out.txt" | head -5))"; }
# every gh call is one of the driver's reads and writes (iteration 52 decision 9 and iteration 53 decision 8): the only
# edit is the label blocked; no status, no field, no item
audit() {
  if [ -f "$GH_LOG" ]; then
    while IFS= read -r l; do
      case "$l" in
        "auth status"*|"project item-list"*|"pr list"*|"issue comment"*|"api graphql"*|"api user"*|"issue view"*) ;;
        "issue edit "*) [[ "$l" =~ ^issue\ edit\ [0-9]+\ --add-label\ blocked$ ]] || fail "$1: an issue edit other than the label blocked: $l" ;;
        *) fail "$1: a gh call the driver may not make: $l" ;;
      esac
    done < "$GH_LOG"
  fi
  [ ! -e "$main/.git/nightmill-drive.lock" ] || fail "$1: the lock is left"
}

FLAGS='--permission-mode manual --output-format json --max-turns 200 --max-budget-usd 25.00'
FIX="-p /nightmill:fix all $FLAGS"

# nothing
new_case; board board-nothing.tsv; drive
want_code 0 nothing; [ "$(calls)" = 0 ] || fail "nothing: claude was called"
has "$COMMENT" "Ended: nothing Ready or Approved." nothing
has "$COMMENT" "Ready stories wait for /spec: #31" nothing
audit nothing

# loop
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11 cost:0.50 turns:4 dur:1234" "status:21:Done pr:121:MERGED:21 cost:1.25 turns:5 dur:2345" "status:22:Done pr:122:MERGED:22 cost:1.25 turns:6 dur:3456"
drive
want_code 0 loop
[ "$(sed -n 1p "$CLAUDE_LOG")" = "$FIX" ] || fail "loop: first call: $(sed -n 1p "$CLAUDE_LOG")"
[ "$(sed -n 2p "$CLAUDE_LOG")" = "-p /nightmill:next 21 $FLAGS" ] || fail "loop: second call: $(sed -n 2p "$CLAUDE_LOG")"
[ "$(sed -n 3p "$CLAUDE_LOG")" = "-p /nightmill:next 22 $FLAGS" ] || fail "loop: third call: $(sed -n 3p "$CLAUDE_LOG")"
[ "$(calls)" = 3 ] || fail "loop: $(calls) claude calls, 3 expected"
has "$COMMENT" "| #11 Crash on start | /fix all | Ready | Review | pull request open | #101 |" loop
has "$COMMENT" "| #21 Add export | /next | Approved | Done | merged | #121 |" loop
has "$COMMENT" "| #22 Add import | /next | Approved | Done | merged | #122 |" loop
has "$COMMENT" "Picked 3, merged 2, pull request open 1, blocked 0, not started 0." loop
has "$COMMENT" 'Cost: $3.00 in all' loop
has "$COMMENT" '1. /nightmill:fix all: exit 0, ' loop
has "$COMMENT" '$0.50, 4 turns.' loop
n=$(grep -c '<details><summary>Final message of ' "$COMMENT" || true)
[ "$n" = 3 ] || fail "loop: $n details blocks, 3 expected"
has "$COMMENT" "Processes: none left running." loop
has "$c/out.txt" "drive: summary posted to #9" loop
has "$c/out.txt" "drive: run files in " loop
hasnt "$COMMENT" "$tmp" "loop: the comment names a local path"
audit loop

# blocked
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11" "status:21:In_progress stopped:the_check_is_red" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 blocked
has "$COMMENT" "| #21 Add export | /next | Approved | In progress | blocked: Stopped: the check is red | - |" blocked
[ "$(sed -n 3p "$CLAUDE_LOG")" = "-p /nightmill:next 22 $FLAGS" ] || fail "blocked: #22 was not tried"
audit blocked

# tie
new_case; board board-tie.tsv; drive
want_code 0 tie
if [ -f "$CLAUDE_LOG" ] && grep -qF 'nightmill:next' "$CLAUDE_LOG"; then fail "tie: /next was called"; fi
has "$c/out.txt" "a tie of priorities among the Approved stories #21, #23 (High); the maintainer sets one higher" tie
has "$COMMENT" "a tie of priorities among the Approved stories #21, #23 (High); the maintainer sets one higher" tie
audit tie
# iteration 114 (#541): the driver picks with scripts/pick.sh from the board it has read; the tie is its two tie records
rd=$(sed -n 's/^drive: run files in //p' "$c/out.txt" | tail -n 1)
[ -f "$rd/pick-1-next.tsv" ] || fail "tie: pick-1-next.tsv is missing in the run files ($rd)"
[ "$(awk -F'\t' '$1 == "tie"' "$rd/pick-1-next.tsv" | wc -l | tr -d ' ')" = 2 ] || fail "tie: pick-1-next.tsv does not hold two tie records: $(cat "$rd/pick-1-next.tsv")"
[ "$(awk -F'\t' '$1 == "tie" && NF == 5 && $4 == "High" { n++ } END { print n + 0 }' "$rd/pick-1-next.tsv")" = 2 ] || fail "tie: the tie records are not of five fields at High: $(cat "$rd/pick-1-next.tsv")"

# order: the epic and the bug are passed over, the best rank goes first and an unranked priority goes last
new_case; board board-order.tsv
script "status:33:Done pr:133:MERGED:33" "status:31:Done pr:131:MERGED:31" "status:35:Done pr:135:MERGED:35"
drive
want_code 0 order
[ "$(sed -n 1p "$CLAUDE_LOG")" = "-p /nightmill:next 33 $FLAGS" ] || fail "order: first call: $(sed -n 1p "$CLAUDE_LOG")"
[ "$(sed -n 2p "$CLAUDE_LOG")" = "-p /nightmill:next 31 $FLAGS" ] || fail "order: second call: $(sed -n 2p "$CLAUDE_LOG")"
[ "$(sed -n 3p "$CLAUDE_LOG")" = "-p /nightmill:next 35 $FLAGS" ] || fail "order: third call: $(sed -n 3p "$CLAUDE_LOG")"
if grep -qE 'nightmill:next (30|32)( |$)|nightmill:fix' "$CLAUDE_LOG"; then fail "order: the epic or the bug was run: $(cat "$CLAUDE_LOG")"; fi
audit order

# tried once (the breaker's number is raised: its runs change nothing)
new_case '"unattended": { "summaryIssue": 9, "maxMinutes": 60, "maxRunsWithoutProgress": 10 }'; board board-loop.tsv; script "cost:0.10"; drive
want_code 0 "tried once"
n=$(grep -cF 'nightmill:fix all' "$CLAUDE_LOG" || true)
[ "$n" = 1 ] || fail "tried once: /fix all ran $n times"
has "$COMMENT" "nothing new to pick: every Ready bug and Approved story left was tried in this run" "tried once"
has "$COMMENT" "| /fix all | Ready | Ready | not started" "tried once"
audit "tried once"

# time limit
new_case '"unattended": { "summaryIssue": 9, "maxMinutes": 1 }'; board board-loop.tsv; script "clock:+61"; drive
want_code 0 "time limit"; [ "$(calls)" = 1 ] || fail "time limit: $(calls) claude calls, 1 expected"
has "$COMMENT" "the time limit of 1 minutes (unattended.maxMinutes) is reached" "time limit"
audit "time limit"

# kill switch
new_case; board board-loop.tsv; touch "$main/.git/nightmill-stop"; drive
want_code 1 "kill switch"; [ "$(calls)" = 0 ] || fail "kill switch: claude was called"
has "$c/err.txt" "drive: cannot start: the kill switch is set (.git/nightmill-stop)" "kill switch"
has "$COMMENT" "Did not start: " "kill switch"
audit "kill switch"

# kill switch later
new_case; board board-loop.tsv; script "stop"; drive
want_code 0 "kill switch later"; [ "$(calls)" = 1 ] || fail "kill switch later: $(calls) claude calls, 1 expected"
has "$COMMENT" "the kill switch is set (.git/nightmill-stop)" "kill switch later"
rm -f "$main/.git/nightmill-stop"
audit "kill switch later"

# no slot
new_case "" 1; board board-loop.tsv
(cd "$main" && PATH="$tmp/bin:$PATH" GH_LOG=/dev/null bash "$here/scripts/slot.sh" --take feat/held --skip-warmup >/dev/null 2>&1) || fail "no slot: the setup take failed"
drive
want_code 1 "no slot"; [ "$(calls)" = 0 ] || fail "no slot: claude was called"
has "$c/err.txt" "drive: cannot start: no free slot: all 1 slots are busy (1: " "no slot"
audit "no slot"

# no room: a copy of scripts/ whose room.sh exits 3
new_case "" 2 true; board board-loop.tsv
cp -R "$here/scripts" "$c/scripts"
printf '#!/usr/bin/env bash\necho "room: gave up after 1 minutes (stub)"\nexit 3\n' > "$c/scripts/room.sh"
chmod +x "$c/scripts/room.sh"
drive "$c/scripts/drive.sh"
want_code 1 "no room"; [ "$(calls)" = 0 ] || fail "no room: claude was called"
has "$c/err.txt" "drive: cannot start: no room on this machine: " "no room"
audit "no room"

# lock
new_case; board board-loop.tsv
printf '%s\n2026-11-10T00:00:00Z\n' "$$" > "$main/.git/nightmill-drive.lock"
drive
want_code 1 lock; [ "$(calls)" = 0 ] || fail "lock: claude was called"
has "$c/err.txt" "drive: cannot start: another driver runs for this repository (pid $$, since " lock
[ -f "$main/.git/nightmill-drive.lock" ] || fail "lock: the other driver's lock was removed"
rm -f "$main/.git/nightmill-drive.lock"

# stale lock
new_case; board board-nothing.tsv
sleep 0.1 & dead=$!; wait "$dead"
printf '%s\n2026-11-10T00:00:00Z\n' "$dead" > "$main/.git/nightmill-drive.lock"
drive
want_code 0 "stale lock"
has "$c/out.txt" "drive: removed a stale lock of pid $dead" "stale lock"
audit "stale lock"

# bad limit
bad_limit() { # bad_limit <unattended members> <message>
  new_case "\"unattended\": { $1 }"; board board-loop.tsv; drive
  want_code 2 "bad limit ($1)"
  has "$c/err.txt" "$2" "bad limit ($1)"
  [ ! -s "$GH_LOG" ] || fail "bad limit ($1): gh was called"
  [ ! -e "$COMMENT" ] || fail "bad limit ($1): a comment was posted"
}
bad_limit '"maxMinutes": 0' "drive: unattended.maxMinutes must be a whole number from 1 to 1440, got 0"
bad_limit '"maxMinutes": "60"' 'drive: unattended.maxMinutes must be a whole number from 1 to 1440, got "60"'
bad_limit '"summaryIssue": 0' "drive: unattended.summaryIssue must be a whole number of at least 1, got 0"
bad_limit '"maxRunsWithoutProgress": 0' "drive: unattended.maxRunsWithoutProgress must be a whole number from 1 to 100, got 0"
bad_limit '"maxRunsWithoutProgress": 101' "drive: unattended.maxRunsWithoutProgress must be a whole number from 1 to 100, got 101"
bad_limit '"maxRunsWithoutProgress": "3"' 'drive: unattended.maxRunsWithoutProgress must be a whole number from 1 to 100, got "3"'

# dirty
new_case; board board-loop.tsv; : > "$main/stray.txt"; drive
want_code 1 dirty; [ "$(calls)" = 0 ] || fail "dirty: claude was called"
has "$c/err.txt" "drive: cannot start: the main checkout is not on main with a clean tree" dirty

# gh
new_case; board board-loop.tsv; export GH_AUTH_FAIL=1; drive
want_code 1 gh; [ "$(calls)" = 0 ] || fail "gh: claude was called"
has "$c/out.txt" "drive: summary not posted: gh is not signed in" gh
hasnt "$GH_LOG" "issue comment" gh

# claude fails
new_case; board board-loop.tsv; script "exit:3"; drive
want_code 1 "claude fails"
has "$c/out.txt" "claude exited 3 in /nightmill:fix all" "claude fails"
has "$COMMENT" "claude exited 3 in /nightmill:fix all" "claude fails"
audit "claude fails"

# no issue
new_case '"unattended": { "maxMinutes": 60 }'; board board-nothing.tsv; drive
want_code 0 "no issue"
has "$c/out.txt" "drive: summary not posted: unattended.summaryIssue is not set" "no issue"
has "$c/out.txt" "nightmill driver run" "no issue: the summary is on stdout"
hasnt "$GH_LOG" "issue comment" "no issue"

# comment fails
new_case; board board-nothing.tsv; export GH_COMMENT_FAIL=1; drive
want_code 1 "comment fails"
has "$c/out.txt" "drive: summary not posted: fake gh: comment refused" "comment fails"

# left behind
new_case; board board-loop.tsv; script "bg status:11:Review pr:101:OPEN:11"; drive
want_code 0 "left behind"
bgpid=$(cat "$BGPID")
for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$bgpid" 2>/dev/null || break; sleep 0.5; done
if kill -0 "$bgpid" 2>/dev/null; then kill "$bgpid" 2>/dev/null; fail "left behind: the step's background process is still alive"; fi
has "$COMMENT" "Processes: 1 left behind by a step were ended; none left running." "left behind"
audit "left behind"

# signal: TERM to the driver while the step sleeps
new_case; board board-loop.tsv; script "hang"
(cd "$main" && PATH="$tmp/bin:$PATH" exec bash "$D") > "$c/out.txt" 2> "$c/err.txt" &
dpid=$!
for _ in $(seq 1 240); do [ -s "$BGPID" ] && break; sleep 0.25; done   # 60 s: in Git Bash the step starts after ~15 s (#374)
[ -s "$BGPID" ] || { kill "$dpid" 2>/dev/null; fail "signal: the step never started"; }
kill -TERM "$dpid"
wait "$dpid"; code=$?
want_code 143 signal
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do kill -0 "$(cat "$BGPID")" 2>/dev/null || break; sleep 0.5; done
if kill -0 "$(cat "$BGPID")" 2>/dev/null; then kill "$(cat "$BGPID")"; fail "signal: the step's process is still alive"; fi
has "$COMMENT" "Ended: stopped by SIGTERM." signal
audit signal
# the step ended by a signal also gets its run line and an empty usage line (iteration 107, #534, decision 3)
sig_tok=$(awk -F'\t' '$1 == "tokens"' "$LEDGER" 2>/dev/null)
[ "$(printf '%s\n' "$sig_tok" | grep -c .)" = 1 ] || fail "signal: $(printf '%s\n' "$sig_tok" | grep -c .) tokens lines, 1 expected"
[ "$(printf '%s\n' "$sig_tok" | awk -F'\t' '{ print NF "|" $4 "|" $6 "|" $7 "|" $8 $9 $10 $11 }')" = "11|1|usage||" ] || fail "signal: the tokens line is not an empty usage line of step 1: $sig_tok"

# long
new_case; board board-loop.tsv; script "long status:11:Review pr:101:OPEN:11"; drive
want_code 0 long
sz=$(wc -c < "$COMMENT" | tr -d ' ')
[ "$sz" -le 60000 ] || fail "long: the comment has $sz characters, 60000 at most"
has "$COMMENT" "[cut: " long

# ---------- iteration 53 (#165): the flags, the run ledger, the pause flag and the limits ----------

# run_lines: the run lines of the ledger of this case
run_lines() { awk -F'\t' '$1 == "run"' "$LEDGER" 2>/dev/null; }
# field <line> <n>
field() { printf '%s\n' "$1" | awk -F'\t' -v n="$2" '{ print $n }'; }
# loop_flags: the loop of iteration 52 (bug #11, stories #21, #22) with the numbers of each step
loop_script() { script "status:11:Review pr:101:OPEN:11 cost:0.50 turns:4 dur:1234" "status:21:Done pr:121:MERGED:21 cost:1.25 turns:5 dur:2345" "status:22:Done pr:122:MERGED:22 cost:1.25 turns:6 dur:3456"; }

# flags
new_case; board board-loop.tsv; loop_script; drive
want_code 0 flags
[ "$(sed -n 1p "$CLAUDE_LOG")" = "-p /nightmill:fix all $FLAGS" ] || fail "flags: first call: $(sed -n 1p "$CLAUDE_LOG")"
[ "$(sed -n 2p "$CLAUDE_LOG")" = "-p /nightmill:next 21 $FLAGS" ] || fail "flags: second call: $(sed -n 2p "$CLAUDE_LOG")"
[ "$(sed -n 3p "$CLAUDE_LOG")" = "-p /nightmill:next 22 $FLAGS" ] || fail "flags: third call: $(sed -n 3p "$CLAUDE_LOG")"
[ "$(sed -n 1p "$ENV_LOG" | sed 's/ started=.*//')" = "left=10" ] || fail "flags: step 1 left: $(sed -n 1p "$ENV_LOG")"
[ "$(sed -n 2p "$ENV_LOG" | sed 's/ started=.*//')" = "left=9" ] || fail "flags: step 2 left: $(sed -n 2p "$ENV_LOG")"
[ "$(sed -n 3p "$ENV_LOG" | sed 's/ started=.*//')" = "left=8" ] || fail "flags: step 3 left: $(sed -n 3p "$ENV_LOG")"
while IFS= read -r l; do
  case "$l" in *" started=") fail "flags: NIGHTMILL_RUN_STARTED not set: $l" ;; esac
  v=${l##*started=}
  case "$v" in ''|*[!0-9]*) fail "flags: NIGHTMILL_RUN_STARTED is not seconds: $l" ;; esac
done < "$ENV_LOG"
audit flags

# ledger
new_case; board board-loop.tsv; loop_script; drive
want_code 0 ledger
[ -f "$LEDGER" ] || fail "ledger: $LEDGER was not written"
[ "$(run_lines | wc -l | tr -d ' ')" = 3 ] || fail "ledger: $(run_lines | wc -l | tr -d ' ') run lines, 3 expected"
n=1
for want in "1|/nightmill:fix all|11|1234|0.5|4" "2|/nightmill:next 21|21|2345|1.25|5" "3|/nightmill:next 22|22|3456|1.25|6"; do
  l=$(run_lines | sed -n "${n}p")
  [ "$(printf '%s\n' "$l" | awk -F'\t' '{ print NF }')" = 11 ] || fail "ledger: line $n has not 11 fields: $l"
  IFS='|' read -r w4 w5 w6 w9 w10 w11 <<<"$want"
  [ "$(field "$l" 4)" = "$w4" ] || fail "ledger: line $n field 4: $(field "$l" 4), $w4 expected"
  [ "$(field "$l" 5)" = "$w5" ] || fail "ledger: line $n field 5: $(field "$l" 5), $w5 expected"
  [ "$(field "$l" 6)" = "$w6" ] || fail "ledger: line $n field 6: $(field "$l" 6), $w6 expected"
  [ "$(field "$l" 7)" = ok ] || fail "ledger: line $n field 7: $(field "$l" 7), ok expected"
  [ "$(field "$l" 9)" = "$w9" ] || fail "ledger: line $n field 9: $(field "$l" 9), $w9 expected"
  awk -v a="$(field "$l" 10)" -v b="$w10" 'BEGIN { exit !(a != "" && a + 0 == b + 0) }' || fail "ledger: line $n field 10: $(field "$l" 10), $w10 expected"
  [ "$(field "$l" 11)" = "$w11" ] || fail "ledger: line $n field 11: $(field "$l" 11), $w11 expected"
  for f in 2 3 8; do
    [[ "$(field "$l" $f)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail "ledger: line $n field $f is not a UTC stamp: $(field "$l" $f)"
  done
  n=$((n + 1))
done
[ "$(run_lines | awk -F'\t' '{ print $3 }' | sort -u | wc -l | tr -d ' ')" = 1 ] || fail "ledger: field 3 differs between the lines of one driver run"
audit ledger

# ledger when claude fails: a line is written for the failed step too
new_case; board board-loop.tsv; script "exit:3"; drive
want_code 1 "ledger on failure"
[ "$(run_lines | wc -l | tr -d ' ')" = 1 ] || fail "ledger on failure: $(run_lines | wc -l | tr -d ' ') run lines, 1 expected"
[ "$(field "$(run_lines)" 7)" = "exit 3" ] || fail "ledger on failure: field 7 is $(field "$(run_lines)" 7), 'exit 3' expected"

# paused: the first step commits and pushes the pause
new_case; board board-loop.tsv; script "pause"; drive
want_code 0 paused
[ "$(calls)" = 1 ] || fail "paused: $(calls) claude calls, 1 expected"
has "$COMMENT" "paused: limits.paused is true on origin/HEAD:.claude/nightmill.json" paused
audit paused

# paused at start
new_case '"unattended": { "summaryIssue": 9, "maxMinutes": 60 }, "limits": { "paused": true }'; board board-loop.tsv; drive
want_code 1 "paused at start"; [ "$(calls)" = 0 ] || fail "paused at start: claude was called"
has "$c/err.txt" "drive: cannot start: paused: " "paused at start"
audit "paused at start"

# issue limit
new_case '"unattended": { "summaryIssue": 9, "maxMinutes": 60 }, "limits": { "issuesPerRun": 2 }'; board board-loop.tsv; loop_script; drive
want_code 0 "issue limit"; [ "$(calls)" = 2 ] || fail "issue limit: $(calls) claude calls, 2 expected"
has "$COMMENT" "the issue limit of 2 per run (limits.issuesPerRun) is reached" "issue limit"
audit "issue limit"

# breach_case <name> <step 2 tokens>: a breach of #21 ends one issue and not the run
breach_check() { # breach_check <name> <reason start> <ledger ended>
  want_code 0 "$1"
  has "$COMMENT.21" "Stopped by a limit: $2" "$1"
  has "$GH_LOG" "issue edit 21 --add-label blocked" "$1"
  has "$COMMENT" "| #21 Add export | /next | Approved | In progress | blocked: $2" "$1"
  [ "$(sed -n 3p "$CLAUDE_LOG")" = "-p /nightmill:next 22 $FLAGS" ] || fail "$1: #22 was not tried"
  hasnt "$COMMENT" "claude exited" "$1"
  [ "$(field "$(run_lines | sed -n 2p)" 7)" = "$3" ] || fail "$1: ledger field 7 of step 2 is $(field "$(run_lines | sed -n 2p)" 7), $3 expected"
  audit "$1"
}
for ec in 0 1; do
  new_case; board board-loop.tsv
  script "status:11:Review pr:101:OPEN:11" "status:21:In_progress subtype:error_max_turns exit:$ec" "status:22:Done pr:122:MERGED:22"
  drive
  breach_check "max turns (exit $ec)" "the headless run reached its turn limit of 200" max-turns
  has "$COMMENT" "(limits.turnsPerRole.session" "max turns (exit $ec)"
  has "$COMMENT" "2. /nightmill:next 21: exit $ec, " "max turns (exit $ec): the step line shows the exit code"
  has "$COMMENT" "Picked 3, merged 1, pull request open 1, blocked 1" "max turns (exit $ec)"
done

# budget
for ec in 0 1; do
  new_case; board board-loop.tsv
  script "status:11:Review pr:101:OPEN:11" "status:21:In_progress subtype:error_max_budget_usd exit:$ec" "status:22:Done pr:122:MERGED:22"
  drive
  breach_check "budget (exit $ec)" 'the headless run reached its budget of $25.00' max-budget
  has "$COMMENT" "(limits.costPerIssueUsd" "budget (exit $ec)"
done

# limit at Review: a step ended by a limit labels an item that is at Review too
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11 subtype:error_max_budget_usd exit:1" "status:21:Review pr:121:OPEN:21 subtype:error_max_turns exit:1" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "limit at Review"
has "$COMMENT.11" "Stopped by a limit: the headless run reached its budget of" "limit at Review"
has "$GH_LOG" "issue edit 11 --add-label blocked" "limit at Review"
has "$COMMENT.21" "Stopped by a limit: the headless run reached its turn limit of 200" "limit at Review"
has "$GH_LOG" "issue edit 21 --add-label blocked" "limit at Review"
has "$COMMENT" "| #11 Crash on start | /fix all | Ready | Review | blocked: " "limit at Review"
has "$COMMENT" "| #21 Add export | /next | Approved | Review | blocked: " "limit at Review"
audit "limit at Review"

# spent: the ledger already holds $25.00 for #21 (20.00, and half of 10.00)
spent_ledger() {
  mkdir -p "$c/wt/.slots"
  printf 'run\t2026-11-09T06:30:00Z\t2026-11-09T06:00:00Z\t1\t/nightmill:next 21\t21\tok\t2026-11-09T06:00:10Z\t1800000\t20.00\t30\n' > "$LEDGER"
  printf 'run\t2026-11-09T06:50:00Z\t2026-11-09T06:00:00Z\t2\t/nightmill:fix all\t21,22\tok\t2026-11-09T06:31:00Z\t1200000\t10.00\t45\n' >> "$LEDGER"
}
new_case; board board-loop.tsv; spent_ledger
script "status:11:Review pr:101:OPEN:11" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 spent
if grep -qF 'nightmill:next 21' "$CLAUDE_LOG"; then fail "spent: /next 21 was called"; fi
has "$COMMENT.21" 'Stopped by a limit: #21 has spent $25.00' spent
has "$GH_LOG" "issue edit 21 --add-label blocked" spent
has "$COMMENT" '| blocked: limit: #21 has spent $25.00' spent
# #22 had $5.00 of the shared run: its budget is what is left of the 25.00
[ "$(sed -n 2p "$CLAUDE_LOG")" = "-p /nightmill:next 22 --permission-mode manual --output-format json --max-turns 200 --max-budget-usd 20.00" ] || fail "spent: the call of #22: $(sed -n 2p "$CLAUDE_LOG")"
audit spent

# comment once
new_case; board board-loop.tsv; spent_ledger
printf '{"comments":[{"author":{"login":"agent"},"body":"Stopped by a limit: #21 has spent $25.00 in headless runs; the limit is $25.00 (limits.costPerIssueUsd). Labelled blocked; the board status (Approved) and the work (nothing) are left as they are for the maintainer."}]}\n' > "$c/comments.json"
export ISSUE_COMMENTS="$c/comments.json"
script "status:11:Review pr:101:OPEN:11" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "comment once"
[ ! -e "$COMMENT.21" ] || fail "comment once: a second comment was posted on #21"
has "$GH_LOG" "issue edit 21 --add-label blocked" "comment once"
audit "comment once"

# epic paused
new_case; board board-loop.tsv; export EPIC_FOR=21
script "status:11:Review pr:101:OPEN:11" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "epic paused"
if grep -qF 'nightmill:next 21' "$CLAUDE_LOG"; then fail "epic paused: /next 21 was called"; fi
[ ! -e "$COMMENT.21" ] || fail "epic paused: a comment was posted on #21"
hasnt "$GH_LOG" "issue edit" "epic paused"
has "$COMMENT" "not started: paused: epic #5 has the label paused" "epic paused"
audit "epic paused"
unset EPIC_FOR

# ---------- iteration 54 (#166): the summary carries the history of the run ----------

# hist_block <comment file>: the lines of the fenced text block that follows the heading of the history item
hist_block() { awk '/^History of this run \(scripts\/history\.sh --run /{ h = 1; next } h && /^```text$/ { b = 1; next } b && /^```$/ { exit } b { print }' "$1"; }
# in_order <file> <name> <text>...: the first lines that start with each text are in this order
in_order() {
  local f=$1 what=$2 prev=0 t n
  shift 2
  for t in "$@"; do
    n=$(grep -n -m1 -- "$t" "$f" | cut -d: -f1)
    [ -n "$n" ] || fail "$what: no line matches $t in $(basename "$f")"
    [ "$n" -gt "$prev" ] || fail "$what: the line of $t (line $n) is not after the previous one (line $prev)"
    prev=$n
  done
}
run_dir() { sed -n 's/^drive: run files in //p' "$c/out.txt" | tail -n 1; }

# history
new_case; board board-loop.tsv; loop_script; drive
want_code 0 history
stamp=$(field "$(run_lines | sed -n 1p)" 3)
[[ "$stamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail "history: the run's start stamp is [$stamp]"
has "$COMMENT" "History of this run (scripts/history.sh --run $stamp):" history
block=$(hist_block "$COMMENT")
case "$(printf '%s\n' "$block" | sed -n 1p)" in "history "*"driver run $stamp"*) ;; *) fail "history: the first line of the block is [$(printf '%s\n' "$block" | sed -n 1p)]" ;; esac
# after the Cost line and before the first details block; between the step lines and the line on what the driver did not run
in_order "$COMMENT" history '^Cost: ' '^History of this run (scripts/history.sh --run ' '^Not run by the driver' '<details>'
# the same numbers as the Cost line
has "$COMMENT" 'Cost: $3.00 in all' history
case "$block" in *'cost: $3.00 in 3 headless runs'*) ;; *) fail "history: the block has no 'cost: \$3.00 in 3 headless runs': $block" ;; esac
# the block is history.txt as printed (no note to shorten here); history.err is kept beside it
rd=$(run_dir)
[ -n "$rd" ] && [ -f "$rd/history.txt" ] && [ -f "$rd/history.err" ] || fail "history: history.txt or history.err is missing in the run files ($rd)"
[ "$block" = "$(cat "$rd/history.txt")" ] || fail "history: the block is not history.txt: [$block] and [$(cat "$rd/history.txt")]"
[ "$(sed -n 1p "$rd/history.txt" | cut -d' ' -f1)" = history ] || fail "history: history.txt does not start with history"
hasnt "$COMMENT" "$tmp" "history: the comment names a local path"
audit history

# history no path
new_case; board board-loop.tsv; loop_script
cp -R "$here/scripts" "$c/scripts"
printf '#!/usr/bin/env bash\nrm -f "%s"\nexec bash "%s/history.sh" "$@"\n' "$LEDGER" "$here/scripts" > "$c/scripts/history.sh"
chmod +x "$c/scripts/history.sh"
export HIST_GH_FAIL=1
drive "$c/scripts/drive.sh"
unset HIST_GH_FAIL
want_code 0 "history no path"
grep -qxF 'note: no record yet' "$COMMENT" || fail "history no path: the block has no line 'note: no record yet'"
grep -qxF 'note: the board was not read (the reason is in history.txt in the run files)' "$COMMENT" || fail "history no path: the block has no shortened board note"
hasnt "$COMMENT" "$tmp" "history no path: the comment names a local path (the run files, the checkout or the ledger)"
hasnt "$COMMENT" "nowhere" "history no path: the comment holds text of the fake gh"
hasnt "$COMMENT" "fake gh: cannot read" "history no path: the comment holds the stderr of the fake gh"
rd=$(run_dir)
[ -f "$rd/history.txt" ] || fail "history no path: history.txt is missing in the run files ($rd)"
grep -qE '^note: no record yet: .*ledger\.tsv$' "$rd/history.txt" || fail "history no path: history.txt does not keep the note as printed: $(cat "$rd/history.txt")"
grep -qxF 'note: the board was not read: fake gh: cannot read /nowhere/board-cache/page.json' "$rd/history.txt" || fail "history no path: history.txt does not keep the board note as printed: $(cat "$rd/history.txt")"
audit "history no path"

# history fails: a copy of scripts/ whose history.sh prints boom on standard error and exits 1
new_case; board board-loop.tsv; loop_script
cp -R "$here/scripts" "$c/scripts"
printf '#!/usr/bin/env bash\necho boom >&2\nexit 1\n' > "$c/scripts/history.sh"
chmod +x "$c/scripts/history.sh"
drive "$c/scripts/drive.sh"
want_code 0 "history fails"
has "$COMMENT" "History: not computed: boom." "history fails"
hasnt "$COMMENT" "History of this run" "history fails"
in_order "$COMMENT" "history fails" '^Cost: ' '^History: not computed: boom\.$' '^Not run by the driver' '<details>'
# every other line as in the loop case
[ "$(sed -n 1p "$CLAUDE_LOG")" = "$FIX" ] && [ "$(calls)" = 3 ] || fail "history fails: the calls are not those of the loop"
has "$COMMENT" "| #11 Crash on start | /fix all | Ready | Review | pull request open | #101 |" "history fails"
has "$COMMENT" "| #21 Add export | /next | Approved | Done | merged | #121 |" "history fails"
has "$COMMENT" "| #22 Add import | /next | Approved | Done | merged | #122 |" "history fails"
has "$COMMENT" "Picked 3, merged 2, pull request open 1, blocked 0, not started 0." "history fails"
has "$COMMENT" 'Cost: $3.00 in all' "history fails"
n=$(grep -c '<details><summary>Final message of ' "$COMMENT" || true)
[ "$n" = 3 ] || fail "history fails: $n details blocks, 3 expected"
has "$COMMENT" "Processes: none left running." "history fails"
has "$c/out.txt" "drive: summary posted to #9" "history fails"
audit "history fails"

# ---------- iteration 100 (#387): a due retrospective is in the summary, the driver never runs it ----------

# How a retrospective becomes due here (the spec leaves it open): the fake gh answers `pr list` from $PRS with heads
# b<n> and no mergedAt or statusCheckRollup, so it carries no story and no CI time. The scenarios therefore lower
# retro.afterStories and put one `free` line of a merged feature branch (field 10 mergedAt, field 11 the issue) into
# the ledger the case already has ($LEDGER); the fake gh is not extended.
retro_case() { # retro_case <retro members> <ledger: story|none>: the loop case with a retro configuration
  new_case "\"unattended\": { \"summaryIssue\": 9, \"maxMinutes\": 60 }, \"retro\": { $1 }"
  board board-loop.tsv; loop_script
  if [ "$2" = story ]; then
    mkdir -p "$c/wt/.slots"
    printf 'free\t2026-11-12T00:00:00Z\t1\tfeat/301-story\treleased\t\t\t91\t2026-11-11T00:00:00Z\t2026-11-12T00:00:00Z\t301\n' > "$LEDGER"
  fi
  drive
}
START='the start (no retrospective recorded)'

# retro due
retro_case '"afterStories": 1, "ciMinutes": 0' story
want_code 0 "retro due"
has "$COMMENT" "Retrospective: due: 1 stories merged since $START (retro.afterStories is 1). The driver does not run it; /nightmill:retro runs it in a session with the maintainer." "retro due"
in_order "$COMMENT" "retro due" '^Not run by the driver' '^Retrospective: ' '<details>'
# the driver's picking and its exit code are those of the loop: no prompt names retro, only /fix all and /next <n>
[ "$(calls)" = 3 ] || fail "retro due: $(calls) claude calls, 3 expected"
hasnt "$CLAUDE_LOG" retro "retro due"
while IFS= read -r l; do
  case "$l" in "-p /nightmill:fix all "*|"-p /nightmill:next "[0-9]*) ;; *) fail "retro due: a prompt the driver may not start: $l" ;; esac
done < "$CLAUDE_LOG"
has "$c/out.txt" "drive: summary posted to #9" "retro due"
audit "retro due"

# retro not due
retro_case '"afterStories": 5, "ciMinutes": 15' story
want_code 0 "retro not due"
has "$COMMENT" "Retrospective: not due: 1 of 5 stories merged since $START; median CI time not measured: 0 of 10 code pull requests with a CI time since $START." "retro not due"
hasnt "$COMMENT" "The driver does not run it" "retro not due"
hasnt "$CLAUDE_LOG" retro "retro not due"
audit "retro not due"

# retro off
retro_case '"afterStories": 0, "ciMinutes": 0' none
want_code 0 "retro off"
has "$COMMENT" "Retrospective: off (retro.afterStories and retro.ciMinutes are 0)." "retro off"
audit "retro off"

# retro not checked: the reason once, the run's exit code unchanged
retro_case '"afterStories": -1, "ciMinutes": 15' none
want_code 0 "retro not checked"
has "$COMMENT" "Retrospective: not checked: retro.afterStories must be a whole number from 0 to 1000, got -1." "retro not checked"
hasnt "$COMMENT" "cannot check" "retro not checked"
[ "$(calls)" = 3 ] || fail "retro not checked: the loop did not run: $(calls) claude calls"
audit "retro not checked"

# a start summary (the driver did not start) has no retrospective line
new_case; board board-nothing.tsv
export GH_AUTH_FAIL=1
drive
unset GH_AUTH_FAIL
has "$c/out.txt" "Did not start" "start summary"
hasnt "$c/out.txt" "Retrospective:" "start summary has no retrospective line"

# ---------- iteration 107 (#534): every step records the tokens its headless run reports ----------
tokens_lines() { awk -F'\t' '$1 == "tokens"' "$LEDGER" 2>/dev/null; }
# step_tokens <k>: the tokens lines of step k
step_tokens() { awk -F'\t' -v k="$1" '$1 == "tokens" && $4 == k' "$LEDGER" 2>/dev/null; }
# kinds: the kinds run and tokens of the ledger, in order, on one line
kinds() { awk -F'\t' '$1 == "run" || $1 == "tokens" { printf "%s ", $1 }' "$LEDGER" 2>/dev/null; }
nfields() { printf '%s\n' "$1" | awk -F'\t' '{ print NF }'; }

# tokens: a /next step with a usage and two models
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11" \
  "status:21:Done pr:121:MERGED:21 usage:100:20:3000:400 model:m-a:100:20:3000:400 model:m-b.1[x]:50:5:0:60" \
  "status:22:Done pr:122:MERGED:22"
drive
want_code 0 tokens
[ "$(kinds)" = "run tokens run tokens tokens tokens run tokens " ] || fail "tokens: the run and tokens lines are in the order: $(kinds)"
run2=$(run_lines | sed -n 2p)
t=$(step_tokens 2)
[ "$(printf '%s\n' "$t" | grep -c .)" = 3 ] || fail "tokens: step 2 has $(printf '%s\n' "$t" | grep -c .) tokens lines, 3 expected"
n=1
for want in "usage||100|20|3000|400" "model|m-a|100|20|3000|400" "model|m-b.1[x]|50|5|0|60"; do
  l=$(printf '%s\n' "$t" | sed -n "${n}p")
  [ "$(nfields "$l")" = 11 ] || fail "tokens: line $n has not 11 fields: $l"
  [ "$(field "$l" 1)" = tokens ] || fail "tokens: line $n kind"
  [ "$(field "$l" 2)" = "$(field "$run2" 2)" ] || fail "tokens: line $n field 2 is not the stamp of the run line"
  [ "$(field "$l" 3)" = "$(field "$run2" 3)" ] || fail "tokens: line $n field 3 is not the start of the driver run"
  [ "$(field "$l" 4)" = "$(field "$run2" 4)" ] || fail "tokens: line $n field 4 is not the step"
  [ "$(field "$l" 5)" = "$(field "$run2" 6)" ] || fail "tokens: line $n field 5 is not the issues of the run line"
  got=$(printf '%s\n' "$l" | awk -F'\t' '{ print $6 "|" $7 "|" $8 "|" $9 "|" $10 "|" $11 }')
  [ "$got" = "$want" ] || fail "tokens: line $n fields 6 to 11: $got, $want expected"
  n=$((n + 1))
done
# the steps without a usage get one usage line with empty numbers and no model line
for k in 1 3; do
  t=$(step_tokens $k)
  [ "$(printf '%s\n' "$t" | grep -c .)" = 1 ] || fail "tokens: step $k has $(printf '%s\n' "$t" | grep -c .) tokens lines, 1 expected"
  [ "$(nfields "$t")" = 11 ] || fail "tokens: step $k line has not 11 fields"
  [ "$(printf '%s\n' "$t" | awk -F'\t' '{ print $6 "|" $7 "|" $8 $9 $10 $11 }')" = "usage||" ] || fail "tokens: step $k is not an empty usage line: $t"
done
audit tokens

# run id (iteration 157, #735, decision 4): every step's claude -p gets NIGHTMILL_RUN=drive-<start stamp of the driver run>-<k>, and the
# step's run and tokens events in events.tsv name the same run
new_case; board board-loop.tsv; loop_script; drive
want_code 0 "run id"
EVENTS="$c/wt/.slots/events.tsv"
[ -s "$EVENTS" ] || fail "run id: $EVENTS was not written"
dstamp=$(field "$(run_lines | sed -n 1p)" 3)
[[ "$dstamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail "run id: the driver's start is not a stamp: $dstamp"
[ "$(wc -l < "$ENV_LOG.run" | tr -d ' ')" = 3 ] || fail "run id: $(wc -l < "$ENV_LOG.run" | tr -d ' ') steps logged: $(cat "$ENV_LOG.run")"
for k in 1 2 3; do
  [ "$(sed -n "${k}p" "$ENV_LOG.run")" = "drive-$dstamp-$k" ] || fail "run id: step $k ran with NIGHTMILL_RUN=$(sed -n "${k}p" "$ENV_LOG.run"), drive-$dstamp-$k expected"
  got=$(awk -F'\t' -v k="$k" '($2 == "run" || $2 == "tokens") && $7 == k { print $2 "|" $4 }' "$EVENTS" | sort -u | tr '\n' ' ')
  [ "$got" = "run|drive-$dstamp-$k tokens|drive-$dstamp-$k " ] || fail "run id: the run and tokens events of step $k are '$got'"
done
[ "$(awk -F'\t' '($2 == "run" || $2 == "tokens") && $4 !~ /^drive-/' "$EVENTS" | wc -l | tr -d ' ')" = 0 ] || fail "run id: a run or tokens event does not name a driver step"
audit "run id"

# no usage: the default result gives one usage line with empty numbers and no model line
new_case; board board-loop.tsv; loop_script; drive
want_code 0 "no usage"
[ "$(kinds)" = "run tokens run tokens run tokens " ] || fail "no usage: the run and tokens lines are in the order: $(kinds)"
[ "$(tokens_lines | awk -F'\t' '$6 != "usage" || $8 $9 $10 $11 != ""' | wc -l | tr -d ' ')" = 0 ] || fail "no usage: a line is not an empty usage line"

# bad values: a string of digits and a fraction are empty, an absent number is empty
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11 badusage" "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "bad values"
t=$(step_tokens 1)
[ "$(printf '%s\n' "$t" | grep -c .)" = 1 ] || fail "bad values: $(printf '%s\n' "$t" | grep -c .) tokens lines for step 1, 1 expected"
[ "$(printf '%s\n' "$t" | awk -F'\t' '{ print NF "|" $6 "|" $8 "|" $9 "|" $10 "|" $11 }')" = "11|usage||||" ] || fail "bad values: fields 8 to 11 are not all empty: $t"

# no result: standard output is not JSON, the run line says no-result and one empty usage line follows it
new_case; board board-loop.tsv
script "nojson" "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"
drive
[ "$(field "$(run_lines | sed -n 1p)" 7)" = no-result ] || fail "no result: field 7 of the run line is $(field "$(run_lines | sed -n 1p)" 7)"
t=$(step_tokens 1)
[ "$(printf '%s\n' "$t" | grep -c .)" = 1 ] || fail "no result: $(printf '%s\n' "$t" | grep -c .) tokens lines for step 1, 1 expected"
[ "$(printf '%s\n' "$t" | awk -F'\t' '{ print NF "|" $6 "|" $7 "|" $8 $9 $10 $11 }')" = "11|usage||" ] || fail "no result: not an empty usage line: $t"
[ "$(kinds | cut -c1-21)" = "run tokens run tokens" ] || fail "no result: the tokens line does not follow the run line: $(kinds)"

# fix all: field 5 is the issues of the run line
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11 usage:1:2:3:4 model:m-a:1:2:3:4" "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "fix all tokens"
l=$(step_tokens 1 | sed -n 1p)
[ "$(field "$(run_lines | sed -n 1p)" 6)" = 11 ] || fail "fix all tokens: the run line has issues $(field "$(run_lines | sed -n 1p)" 6)"
[ "$(field "$l" 5)" = 11 ] || fail "fix all tokens: field 5 is $(field "$l" 5), 11 expected"

# 21 models: 20 model lines and the note
new_case; board board-loop.tsv
script "status:11:Review pr:101:OPEN:11 usage:1:2:3:4 manymodels:21" "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "21 models"
[ "$(step_tokens 1 | awk -F'\t' '$6 == "model"' | wc -l | tr -d ' ')" = 20 ] || fail "21 models: $(step_tokens 1 | awk -F'\t' '$6 == "model"' | wc -l | tr -d ' ') model lines, 20 expected"
[ "$(step_tokens 1 | awk -F'\t' '$6 == "usage"' | wc -l | tr -d ' ')" = 1 ] || fail "21 models: not one usage line"
has "$c/err.txt" "drive: step 1 reported more than 20 models; the first 20 are recorded" "21 models"
[ "$(step_tokens 1 | awk -F'\t' '$6 == "model" && $7 == "m1"' | wc -l | tr -d ' ')" = 1 ] || fail "21 models: the first model is not recorded"
[ "$(step_tokens 1 | awk -F'\t' '$6 == "model" && $7 == "m21"' | wc -l | tr -d ' ')" = 0 ] || fail "21 models: the 21st model is recorded"

# escaped name: a tab and a backslash in the name are recorded without the name, the note is printed once
new_case; board board-loop.tsv
script 'status:11:Review pr:101:OPEN:11 usage:1:2:3:4 model:a\tb:1:2:3:4 model:c\\d:5:6:7:8' "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"
drive
want_code 0 "escaped name"
t=$(step_tokens 1 | awk -F'\t' '$6 == "model"')
[ "$(printf '%s\n' "$t" | grep -c .)" = 2 ] || fail "escaped name: $(printf '%s\n' "$t" | grep -c .) model lines, 2 expected"
[ "$(printf '%s\n' "$t" | awk -F'\t' '{ print NF "|" $7 "|" $8 "|" $9 "|" $10 "|" $11 }' | paste -sd, -)" = "11||1|2|3|4,11||5|6|7|8" ] || fail "escaped name: $t"
n=$(grep -cF "drive: step 1 reported a model name with a backslash, tab or line break; it is recorded without its name" "$c/err.txt" || true)
[ "$n" = 1 ] || fail "escaped name: the note is printed $n times, once expected"

# record not writable: the ledger is a folder; the run ends as with a writable record, the token note once per step
rec_script() { script "status:11:Review pr:101:OPEN:11 usage:1:2:3:4 model:m-a:1:2:3:4 model:m-b:5:6:7:8" "status:21:Done pr:121:MERGED:21" "status:22:Done pr:122:MERGED:22"; }
rows_of() { grep -E '^\| #|^[0-9]+\. /nightmill' "$COMMENT"; }
new_case; board board-loop.tsv; rec_script; drive
want_code 0 "record writable"
ok_code=$code; ok_rows=$(rows_of)
new_case; board board-loop.tsv; rec_script
mkdir -p "$LEDGER"
drive
[ "$code" = "$ok_code" ] || fail "record not writable: exit $code, $ok_code expected"
[ "$(rows_of)" = "$ok_rows" ] || fail "record not writable: the summary rows differ from the run with a writable record"
n=$(grep -cF "drive: the token record was not written (" "$c/err.txt" || true)
[ "$n" = 3 ] || fail "record not writable: the note is printed $n times, once per step (3) expected"
audit "record not writable"

# ---------- iteration 108 (#535): the headless session runs on the model and effort that unattended.session names ----------

# av <prompt> [extra args]: the expected line of $ARGV_LOG: the count, then each argument, 037 separated
av() {
  local args=(-p "$1" --permission-mode manual --output-format json --max-turns 200 --max-budget-usd 25.00); shift
  args+=("$@")
  printf '%s' "${#args[@]}"; for a in "${args[@]}"; do printf '\037%s' "$a"; done; printf '\n'
}
# loop_argv <extra args>: the three calls of loop_script (the /fix all step and the two /next steps)
loop_argv() { av "/nightmill:fix all" "$@"; av "/nightmill:next 21" "$@"; av "/nightmill:next 22" "$@"; }
# argv_is <name> <extra args>: the argument vector of every call of the loop is the ten arguments of today and the extra ones
argv_is() {
  local name=$1; shift
  [ "$(cat "$ARGV_LOG")" = "$(loop_argv "$@")" ] || fail "$name: the argument vectors differ. Got:
$(tr '\037' ' ' < "$ARGV_LOG")
Wanted:
$(loop_argv "$@" | tr '\037' ' ')"
  ! grep -qF -- '--fallback-model' "$ARGV_LOG" || fail "$name: a call has --fallback-model"
}
# after_cost <file>: the line right after the Cost: line
after_cost() { awk 'f { print; exit } /^Cost: / { f = 1 }' "$1"; }
SESS_BASE='"summaryIssue": 9, "maxMinutes": 60'

# session model on every step
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"sonnet\", \"effort\": \"low\" } }"; board board-loop.tsv; loop_script; drive
want_code 0 "session model on every step"
argv_is "session model on every step" --model sonnet --effort low
run_dir=$(sed -n 's/^drive: run files in //p' "$c/out.txt")
for k in 1 2 3; do
  has "$run_dir/step-$k.json" '"modelUsage":{"sonnet":' "session model on every step: step $k"
  [ "$(step_tokens $k | awk -F'\t' '$6 == "model" && $7 == "sonnet"' | wc -l | tr -d ' ')" = 1 ] || fail "session model on every step: step $k has no tokens line of the model sonnet"
done
[ "$(after_cost "$COMMENT")" = 'Session: every step was started with --model sonnet --effort low (unattended.session).' ] || fail "session model on every step: the line after Cost: is '$(after_cost "$COMMENT")'"
audit "session model on every step"

# session model only, session effort only
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"opus\" } }"; board board-loop.tsv; loop_script; drive
want_code 0 "session model only"
argv_is "session model only" --model opus
[ "$(after_cost "$COMMENT")" = 'Session: every step was started with --model opus (unattended.session); effort not set.' ] || fail "session model only: the line after Cost: is '$(after_cost "$COMMENT")'"
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"effort\": \"high\" } }"; board board-loop.tsv; loop_script; drive
want_code 0 "session effort only"
argv_is "session effort only" --effort high
[ "$(after_cost "$COMMENT")" = "Session: every step was started with --effort high (unattended.session); model not set (Claude Code's default)." ] || fail "session effort only: the line after Cost: is '$(after_cost "$COMMENT")'"

# full model name
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"claude-opus-5-5\" } }"; board board-loop.tsv; loop_script; drive
want_code 0 "full model name"
argv_is "full model name" --model claude-opus-5-5
has "$COMMENT" 'Session: every step was started with --model claude-opus-5-5 (unattended.session); effort not set.' "full model name"

# no step, no session line
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"sonnet\", \"effort\": \"low\" } }"; board board-nothing.tsv; drive
want_code 0 "no step, no session line"
has "$COMMENT" "Ended: nothing Ready or Approved." "no step, no session line"
[ "$(calls)" = 0 ] || fail "no step, no session line: claude was called"
[ ! -s "$ARGV_LOG" ] || fail "no step, no session line: the argument log is not empty"
hasnt "$COMMENT" "Session:" "no step, no session line"

# session bad value: exit 2, no gh call, no comment, no claude call
session_bad() { # session_bad <unattended members> <message>
  bad_limit "$1" "$2"
  [ "$(calls)" = 0 ] || fail "session bad value ($1): claude was called"
}
MODEL_MSG='): not sonnet, opus, haiku, fable or a full model name starting with claude-. Nothing was started on another model.'
EFFORT_MSG='): not one of low, medium, high, xhigh, max. Nothing was started at another effort.'
session_bad '"session": { "model": "Sonnet" }' "drive: the session cannot run on \"Sonnet\" (unattended.session.model$MODEL_MSG"
session_bad '"session": { "model": "claude- x" }' "drive: the session cannot run on \"claude- x\" (unattended.session.model$MODEL_MSG"
session_bad '"session": { "model": "claude-" }' "drive: the session cannot run on \"claude-\" (unattended.session.model$MODEL_MSG"
session_bad '"session": { "model": 3 }' "drive: the session cannot run on 3 (unattended.session.model$MODEL_MSG"
session_bad '"session": { "effort": "huge" }' "drive: the session cannot run at effort \"huge\" (unattended.session.effort$EFFORT_MSG"
session_bad '"session": { "effort": null }' "drive: the session cannot run at effort null (unattended.session.effort$EFFORT_MSG"
session_bad '"session": "sonnet"' 'drive: unattended.session must be an object, got "sonnet"'

# session model refused: Claude Code cannot use the model; the run ends after that step, nothing is started on another model
REFUSED="There's an issue with the selected model (sonnet). It may not exist or you may not have access to it. Run /model to pick a different model."
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"sonnet\" } }"; board board-loop.tsv; script "modelerr" "status:21:Done pr:121:MERGED:21"; drive
want_code 1 "session model refused"
[ "$(calls)" = 1 ] || fail "session model refused: $(calls) claude calls, 1 expected"
grep -qxF "drive: ended: the session cannot run on sonnet (unattended.session.model): $REFUSED Nothing was started on another model" "$c/out.txt" || fail "session model refused: the stop line is wrong: $(grep 'drive: ended' "$c/out.txt")"
grep -qF "Ended: the session cannot run on sonnet (unattended.session.model): $REFUSED Nothing was started on another model." "$COMMENT" || fail "session model refused: the head of the summary is wrong"
hasnt "$COMMENT" "model.." "session model refused"
[ "$(run_lines | wc -l | tr -d ' ')" = 1 ] || fail "session model refused: the ledger has no run line of the step"
[ -n "$(step_tokens 1)" ] || fail "session model refused: the ledger has no tokens line of the step"
while IFS= read -r l; do
  case "$l" in *--model*) ;; *) fail "session model refused: a call without --model: $l" ;; esac
  case "$l" in *--fallback-model*) fail "session model refused: a call with --fallback-model: $l" ;; esac
done < "$ARGV_LOG"
audit "session model refused"

# refused with exit 0: Claude Code can exit 0 with is_error true (decision 6 B), the stop does not depend on the exit code
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"sonnet\" } }"; board board-loop.tsv; script "modelerr exit:0" "status:21:Done pr:121:MERGED:21"; drive
want_code 1 "session model refused with exit 0"
[ "$(calls)" = 1 ] || fail "session model refused with exit 0: $(calls) claude calls, 1 expected"
grep -qxF "drive: ended: the session cannot run on sonnet (unattended.session.model): $REFUSED Nothing was started on another model" "$c/out.txt" || fail "session model refused with exit 0: the stop line is wrong: $(grep 'drive: ended' "$c/out.txt")"

# refused, the text only on standard error: the driver reads step-<k>.err as well as the result
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"sonnet\" } }"; board board-loop.tsv; script "modelerrstderr" "status:21:Done pr:121:MERGED:21"; drive
want_code 1 "session model refused on stderr"
[ "$(calls)" = 1 ] || fail "session model refused on stderr: $(calls) claude calls, 1 expected"
grep -qxF "drive: ended: the session cannot run on sonnet (unattended.session.model): $REFUSED Nothing was started on another model" "$c/out.txt" || fail "session model refused on stderr: the stop line is wrong: $(grep 'drive: ended' "$c/out.txt")"
hasnt "$c/out.txt" "claude exited" "session model refused on stderr"

# refused only with the key: without it the step's refusal is today's claude exited line
new_case; board board-loop.tsv; script "modelerr" "status:21:Done pr:121:MERGED:21"; drive
want_code 1 "refused only with the key"
[ "$(calls)" = 1 ] || fail "refused only with the key: $(calls) claude calls, 1 expected"
has "$c/out.txt" "drive: ended: claude exited 1 in /nightmill:fix all" "refused only with the key"
has "$COMMENT" "claude exited 1 in /nightmill:fix all" "refused only with the key"
hasnt "$c/out.txt" "the session cannot run on" "refused only with the key"
hasnt "$COMMENT" "the session cannot run on" "refused only with the key"

# a role's refusal is not the session's
new_case "\"unattended\": { $SESS_BASE, \"session\": { \"model\": \"sonnet\" } }"; board board-loop.tsv; script "rolestop"; drive
want_code 1 "a role's refusal is not the session's"
has "$c/out.txt" "drive: ended: claude exited 1 in /nightmill:fix all" "a role's refusal is not the session's"
hasnt "$c/out.txt" "the session cannot run on" "a role's refusal is not the session's"
hasnt "$COMMENT" "the session cannot run on" "a role's refusal is not the session's"

# no session key: every call is the ten arguments of today
new_case; board board-loop.tsv; loop_script; drive
want_code 0 "no session key"
argv_is "no session key"
[ "$(sed -n 2p "$ARGV_LOG")" = "$(printf '10\037-p\037/nightmill:next 21\037--permission-mode\037manual\037--output-format\037json\037--max-turns\037200\037--max-budget-usd\03725.00')" ] || fail "no session key: the first /next call is not the ten arguments of today"
hasnt "$COMMENT" "Session:" "no session key"

# empty session key: the same vectors and no Session: line
for s in '{ "model": "", "effort": "" }' '{}'; do
  new_case "\"unattended\": { $SESS_BASE, \"session\": $s }"; board board-loop.tsv; loop_script; drive
  want_code 0 "empty session key $s"
  argv_is "empty session key $s"
  hasnt "$COMMENT" "Session:" "empty session key $s"
done

# ---------- iteration 140 (#520): the driver syncs the companion once after every step ----------

# A fake python3, python and py in $tmp/pybin: a call of 'companion sync' is logged with what the ledger and the summary
# comment were at that moment; every other call (the driver's look for a usable Python) goes to the real one.
# FAKE_PY_UNUSABLE lists the names that are no usable Python; FAKE_SYNC: ok, fail or slow.
realpy=""
for p in python3 python; do
  if "$p" -c 'import sys, sqlite3; sys.exit(0 if sys.version_info[:2] >= (3, 9) else 1)' >/dev/null 2>&1; then
    realpy=$("$p" -c 'import sys; print(sys.executable)' | tr -d '\r'); break
  fi
done
mkdir -p "$tmp/pybin"
cat > "$tmp/pybin/python3" <<'PYF'
#!/usr/bin/env bash
name=$(basename "$0")
dir="" sync=""
for a in "$@"; do
  case "$a" in *companion|*companion/) dir=1 ;; sync) sync=1 ;; esac
done
# the driver's read of the queue (iteration 144) and of the spec queue (iteration 146): both empty, and no look for Python
case " $* " in *companion*" queue list "*|*companion*" spec-queue list "*) [ -z "$dir" ] || exit 0 ;; esac
if [ -n "$dir" ] && [ -n "$sync" ]; then
  k=$(($(cat "$PY_LOG.n" 2>/dev/null || echo 0) + 1)); echo "$k" > "$PY_LOG.n"
  cp "$LEDGER" "$PY_LOG.ledger.$k" 2>/dev/null
  posted=no; [ ! -e "$COMMENT" ] || posted=yes
  echo "sync by=$name posted=$posted args=$*" >> "$PY_LOG"
  case "${FAKE_SYNC:-ok}" in
    fail) echo "local: 1 record lines, 0 busy slots"; echo "board: failed: fake board down"; exit 1 ;;
    slow) if [ "$k" = 1 ]; then : > "$PY_LOG.slow"; sleep 4; fi ;;
  esac
  echo "local: 1 record lines, 0 busy slots"
  echo "board: 4 items"
  exit 0
fi
echo "probe by=$name" >> "$PY_LOG"
case " ${FAKE_PY_UNUSABLE:-} " in *" $name "*) exit 1 ;; esac
[ -n "$REALPY" ] || exit 1
[ "${1:-}" != -3 ] || shift
exec "$REALPY" "$@"
PYF
cp "$tmp/pybin/python3" "$tmp/pybin/python"
cp "$tmp/pybin/python3" "$tmp/pybin/py"
chmod +x "$tmp/pybin/python3" "$tmp/pybin/python" "$tmp/pybin/py"
export REALPY="$realpy"

# py_case [config members] [database path below the case's folder]: a new case with the fake Python on the PATH
py_case() {
  if [ $# -gt 0 ]; then new_case "$1"; else new_case; fi
  export PY_LOG="$c/py.log"; : > "$PY_LOG"
  unset FAKE_SYNC FAKE_PY_UNUSABLE
  board board-loop.tsv
  if [ $# -gt 1 ]; then
    if [ -n "$2" ]; then mkdir -p "$(dirname "$c/$2")"; : > "$c/$2"; fi
  else mkdir -p "$main/.git/nightmill"; : > "$main/.git/nightmill/state.db"; fi
}
py_drive() { local old=$PATH; PATH="$tmp/pybin:$PATH"; drive; PATH=$old; }
syncs() { grep -c '^sync ' "$PY_LOG" || true; }
probes() { grep -c '^probe ' "$PY_LOG" || true; }
# synced_runs <k>: the run lines the ledger held when sync k ran
synced_runs() { awk -F'\t' '$1 == "run"' "$PY_LOG.ledger.$1" 2>/dev/null | wc -l | tr -d ' '; }
not_synced() { grep -c '^drive: the companion was not synced: ' "$c/err.txt" || true; }
TWO='"unattended": { "summaryIssue": 9, "maxMinutes": 60 }, "limits": { "issuesPerRun": 2 }'
two_script() { script "status:11:Review pr:101:OPEN:11" "status:21:Done pr:121:MERGED:21"; }

# companion without a database: no Python is looked for and no line is printed
py_case '"unattended": { "summaryIssue": 9, "maxMinutes": 60 }' ""; loop_script; py_drive
want_code 0 "companion without a database"
[ ! -s "$PY_LOG" ] || fail "companion without a database: Python was called: $(cat "$PY_LOG")"
[ "$(not_synced)" = 0 ] || fail "companion without a database: a line about the companion"
hasnt "$c/out.txt" "companion" "companion without a database"
[ ! -e "$main/.git/nightmill/state.db" ] || fail "companion without a database: the driver created it"

# no usable Python: one line per step, the same exit code and summary
py_case "$TWO"; two_script
export FAKE_PY_UNUSABLE="python3 python py"
py_drive
want_code 0 "companion without Python"; [ "$(calls)" = 2 ] || fail "companion without Python: $(calls) claude calls, 2 expected"
[ "$(syncs)" = 0 ] || fail "companion without Python: a sync ran"
[ "$(not_synced)" = 2 ] || fail "companion without Python: $(not_synced) lines, one per step (2) expected: $(cat "$c/err.txt")"
has "$COMMENT" "Picked 2, merged 1, pull request open 1, blocked 0, not started 0." "companion without Python"
audit "companion without Python"

if [ -z "$realpy" ]; then
  [ -z "${CI:-}" ] || fail "companion: no Python 3.9 or later with sqlite3"
  echo "SKIPPED: the companion cases of smoke-drive.sh (no Python 3.9 or later with sqlite3)"
else
  # companion: two steps, two syncs, each with that step's run line written; the output in the run's folder
  py_case "$TWO"; two_script; py_drive
  want_code 0 companion; [ "$(calls)" = 2 ] || fail "companion: $(calls) claude calls, 2 expected"
  [ "$(syncs)" = 2 ] || fail "companion: $(syncs) syncs, 2 expected"
  [ "$(synced_runs 1)" = 1 ] && [ "$(synced_runs 2)" = 2 ] || fail "companion: the syncs ran with $(synced_runs 1) and $(synced_runs 2) run lines, 1 and 2 expected"
  rd=$(sed -n 's/^drive: run files in //p' "$c/out.txt")
  for k in 1 2; do
    [ -f "$rd/sync-$k.txt" ] || fail "companion: $rd/sync-$k.txt is missing"
    has "$rd/sync-$k.txt" "board: 4 items" "companion: sync-$k.txt"
  done
  [ "$(not_synced)" = 0 ] || fail "companion: a failure line after a good sync: $(cat "$c/err.txt")"
  audit companion
  two_probes=$(probes)
  py_case; script "exit:3"; py_drive
  want_code 1 "companion, a failing step"
  [ "$(syncs)" = 1 ] || fail "companion, a failing step: $(syncs) syncs, 1 expected"
  [ "$(synced_runs 1)" = 1 ] || fail "companion, a failing step: the sync ran before the step's run line"
  [ "$(probes)" = "$two_probes" ] || fail "companion: Python is looked for $two_probes times in a run of two steps and $(probes) times in a run of one, once per run expected"
  audit "companion, a failing step"

  # companion: a configured database
  py_case '"unattended": { "summaryIssue": 9, "maxMinutes": 60 }, "companion": { "database": "../other.db" }' other.db; script "exit:3"; py_drive
  [ "$(syncs)" = 1 ] || fail "companion, a configured database: $(syncs) syncs, 1 expected"

  # companion: the first usable Python
  py_case; script "exit:3"; export FAKE_PY_UNUSABLE="python3"; py_drive
  [ "$(syncs)" = 1 ] && grep -q '^sync by=python ' "$PY_LOG" || fail "companion, python3 unusable: the sync did not run with python: $(cat "$PY_LOG")"

  # companion: a sync that fails changes nothing but for one line per step
  py_case "$TWO"; two_script; export FAKE_SYNC=fail; py_drive
  want_code 0 "companion, a failing sync"; [ "$(calls)" = 2 ] || fail "companion, a failing sync: $(calls) claude calls, 2 expected"
  [ "$(grep -cxF 'drive: the companion was not synced: board: failed: fake board down' "$c/err.txt")" = 2 ] ||
    fail "companion, a failing sync: the line is not printed once per step: $(cat "$c/err.txt")"
  has "$COMMENT" "Picked 2, merged 1, pull request open 1, blocked 0, not started 0." "companion, a failing sync"
  hasnt "$COMMENT" "companion" "companion, a failing sync"
  audit "companion, a failing sync"

  # companion signal: TERM during a step: one sync, after the summary was posted, with the step's signal run line
  py_case; script "hang"
  (cd "$main" && PATH="$tmp/pybin:$tmp/bin:$PATH" exec bash "$D") > "$c/out.txt" 2> "$c/err.txt" &
  dpid=$!
  for _ in $(seq 1 240); do [ -s "$BGPID" ] && break; sleep 0.25; done
  [ -s "$BGPID" ] || { kill "$dpid" 2>/dev/null; fail "companion signal: the step never started"; }
  kill -TERM "$dpid"
  wait "$dpid"; code=$?
  kill "$(cat "$BGPID")" 2>/dev/null
  want_code 143 "companion signal"
  [ "$(syncs)" = 1 ] || fail "companion signal: $(syncs) syncs, 1 expected"
  grep -q '^sync .*posted=yes ' "$PY_LOG" || fail "companion signal: the sync ran before the summary was posted: $(cat "$PY_LOG")"
  [ "$(awk -F'\t' '$1 == "run" { print $7 }' "$PY_LOG.ledger.1")" = signal ] || fail "companion signal: the sync ran without the step's signal run line"
  audit "companion signal"

  # companion signal between the step and the end of its sync: the sync runs again on the signal path
  py_case; script "status:11:Review pr:101:OPEN:11"; export FAKE_SYNC=slow
  (cd "$main" && PATH="$tmp/pybin:$tmp/bin:$PATH" exec bash "$D") > "$c/out.txt" 2> "$c/err.txt" &
  dpid=$!
  for _ in $(seq 1 240); do [ -e "$PY_LOG.slow" ] && break; sleep 0.25; done
  [ -e "$PY_LOG.slow" ] || { kill "$dpid" 2>/dev/null; fail "companion signal in the sync: no sync started after the step"; }
  kill -TERM "$dpid"
  wait "$dpid"; code=$?
  want_code 143 "companion signal in the sync"
  [ "$(syncs)" = 2 ] || fail "companion signal in the sync: $(syncs) syncs, 2 expected"
  grep '^sync ' "$PY_LOG" | tail -n 1 | grep 'posted=yes ' >/dev/null || fail "companion signal in the sync: no sync after the summary: $(cat "$PY_LOG")"
  audit "companion signal in the sync"
fi

echo "smoke-drive.sh: ok"
