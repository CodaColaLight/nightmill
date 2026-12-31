#!/usr/bin/env bash
# tests/smoke-flow.sh - one scripted pass through the eight statuses (iteration 98, #153;
# docs/specs/iteration-98-behaviour-tests.md, decisions 4 to 7): Backlog > Ready > Spec > Spec review > Approved >
# In progress > Review > Done for one story, with the gh commands the skills give, sent first to scripts/guard.sh and then
# to a stateful fake board, and with gate.sh, slot.sh and status.sh as the oracle. No claude runs and nothing reaches
# the network: everything lives in a temporary folder (a bare origin.git, a main checkout with the committed config, the
# slots under ../wt, the board in state files). The scenario is a data file, tests/fixtures/flow/pass.txt; its header
# gives the step kinds (skill, local, script, refused, maintainer, github, status, slot) and the list of what the pass
# does not replay. Every gh call of the pass is logged through tests/fake-gh.sh and compared, at the end, with
# tests/fixtures/flow/expected-gh.txt (UPDATE_GH_CALLS_FIXTURES=1 rewrites it; read the diff before committing).
# Four cases break one thing each and must fail: the guard without its Ready check, status.sh with another --limit, a
# skill whose command fragment is reworded (iteration 114: the claim call of /spec), and (iteration 102, #167) a pass whose PR 21 body says a criterion is not met,
# so that the guard refuses the auto-merge of the skill's gh pr merge. The guard reads each auto-merged pull request's
# body with gh pr view; the fake board stores the body of every pull request it opens.
# Needs bash, git and awk. bash 3.2 and Git Bash: no associative arrays, no printf %q, plain diff and cmp.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-flow.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# the path as the shell's cd sees it (#464)
tmp=$(cd -- "$tmp" && pwd)
FIX="$here/tests/fixtures/flow"
BASE_PATH=$PATH
unset NIGHTMILL_RUN_STARTED NIGHTMILL_ISSUES_LEFT NIGHTMILL_CLOCK_FILE WORKER_SLOTS CLAUDE_PLUGIN_ROOT
export FAKE_GH_LIB="$here/tests/fake-gh.sh"
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$FIX/pass.txt" ] || fail "tests/fixtures/flow/pass.txt does not exist"

export FAKE_DEPS="$here/tests/fixtures/deps/gh-deps.sh"
unset DEPS_FIX DEPS_MODE DEPS_BOARD DEPS_LOG
# the fake gh: the board lives in $FLOW_STATE (issues i<n>.*, pull requests pr.<k>.*); it keys on the subcommand and on
# the arguments it needs and ignores every other flag, because the comparison with expected-gh.txt checks every flag of
# every call. It fails, exit 1, on a call it does not know.
write_gh() { # write_gh <file>
  cat > "$1" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"
# iteration 141 (#521): the dependency query of pick.sh and status.sh, answered without dependencies and not logged
case "$*" in *blockedBy*) exec bash "$FAKE_DEPS" "$@" ;; esac
fake_gh_log "$@"
S=$FLOW_STATE
bad() { echo "unexpected gh call: $*" >&2; exit 1; }
die() { echo "$*" >&2; exit 1; }
flag() { # flag <name> <args...>: the argument after the flag
  local want=$1 p="" a
  shift
  for a in "$@"; do
    if [ "$p" = "$want" ]; then printf '%s' "$a"; return 0; fi
    p=$a
  done
  return 1
}
hasj=0; jexpr=""; p=""
for a in "$@"; do
  case "$p" in --j[q]|-q) hasj=1; jexpr=$a ;; esac
  p=$a
done
need_project() { [ "${1:-}" = 1 ] && [ "$(flag --owner "${@:2}")" = acme ] || die "wrong project or owner: $*"; }
status_name() {
  case "$1" in
    OPT_BACKLOG) echo Backlog ;; OPT_READY) echo Ready ;; OPT_SPEC) echo Spec ;;
    OPT_SPEC_REVIEW) echo 'Spec review' ;; OPT_APPROVED) echo Approved ;;
    OPT_IN_PROGRESS) echo 'In progress' ;; OPT_REVIEW) echo Review ;; OPT_DONE) echo Done ;;
    *) return 1 ;;
  esac
}
drop_line() { # drop_line <file> <line>
  local f=$1 l=$2
  { grep -vxF -- "$l" "$f" || true; } > "$f.new"
  mv "$f.new" "$f"
}
case "${1:-} ${2:-}" in
  "auth status") exit 0 ;;
  "api user") echo agent ;;
  "issue create")
    title=$(flag --title "$@") || bad "$@"
    labels=$(flag --label "$@") || bad "$@"
    bf=$(flag --body-file "$@") || bad "$@"
    [ -f "$bf" ] || die "no such body file: $bf"
    n=$(cat "$S/next_issue"); echo $((n + 1)) > "$S/next_issue"
    printf '%s\n' "$title" > "$S/i$n.title"
    printf '%s\n' "$labels" | tr ',' '\n' > "$S/i$n.labels"
    : > "$S/i$n.assignees"; : > "$S/i$n.comments"; : > "$S/i$n.status"
    echo "$n" >> "$S/issues"
    echo "https://github.com/acme/widgets/issues/$n"
    ;;
  "project item-add")
    need_project "$3" "$@"
    url=$(flag --url "$@") || bad "$@"
    n=${url##*/}
    [ -f "$S/i$n.title" ] || die "no such issue: $url"
    : > "$S/i$n.item"
    ;;
  "project field-list")
    need_project "$3" "$@"
    [ "$(flag --format "$@")" = json ] || bad "$@"
    if [ "$hasj" = 1 ]; then printf 'Ready\tOPT_READY\nApproved\tOPT_APPROVED\n'; else cat "$FLOW_FIX/fields.json"; fi
    ;;
  "project item-edit")
    id=$(flag --id "$@") || bad "$@"
    pid=$(flag --project-id "$@") || bad "$@"
    fid=$(flag --field-id "$@") || bad "$@"
    opt=$(flag --single-select-option-id "$@") || bad "$@"
    n=${id#PVTI_}
    [ "$n" != "$id" ] && [ -f "$S/i$n.item" ] || die "unknown item $id"
    [ "$pid" = PVT_flow ] || die "unknown project $pid"
    [ "$fid" = PVTSSF_status ] || die "unknown field $fid"
    name=$(status_name "$opt") || die "unknown option $opt"
    printf '%s\n' "$name" > "$S/i$n.status"
    ;;
  "project item-list")
    need_project "$3" "$@"
    if [ "$hasj" = 1 ]; then
      case "$jexpr" in
        *"select(.content.number == "*)
          n=${jexpr#*"select(.content.number == "}; n=${n%%)*}
          [ -f "$S/i$n.item" ] || die "no item for #$n"
          cat "$S/i$n.status" ;;
        *) bad "$@" ;;
      esac
    else
      printf '{\n  "items": [\n'
      sep=""
      while IFS= read -r n; do
        [ -f "$S/i$n.item" ] || continue
        lb=""; ls=""
        while IFS= read -r l; do [ -n "$l" ] || continue; lb="$lb$ls\"$l\""; ls=","; done < "$S/i$n.labels"
        st=$(cat "$S/i$n.status"); title=$(cat "$S/i$n.title")
        printf '%s    {"id": "PVTI_%s", "content": {"number": %s, "title": "%s", "type": "Issue", "repository": "acme/widgets", "url": "https://github.com/acme/widgets/issues/%s"}, "labels": [%s], ' "$sep" "$n" "$n" "$title" "$n" "$lb"
        [ -z "$st" ] || printf '"status": "%s", ' "$st"
        printf '"title": "%s"}' "$title"
        sep=$',\n'
      done < "$S/issues"
      printf '\n  ]\n}\n'
    fi
    ;;
  "project view")
    need_project "$3" "$@"
    echo '{"id": "PVT_flow", "number": 1}'
    ;;
  "api graphql")
    q=""
    for a in "$@"; do case "$a" in query=*) q=${a#query=} ;; esac; done
    case "$q" in
      *ProjectV2ItemStatusChangedEvent*) cat "$FLOW_FIX/ages.json" ;;
      *"parent {"*) echo '{"data":{"repository":{"issue":{"parent":null}}}}' ;;
      *"pullRequest("*)  # iteration 155 (#275): approval.sh --landed in the step call of Spec review, as its --jq filter prints it
        k=$(flag -F "$@") || bad "$@"; k=${k#p=}
        [ -f "$S/pr.$k.state" ] || die "no pull request #$k"
        st=$(cat "$S/pr.$k.state"); m=""; au=""
        [ "$st" != MERGED ] || m=2026-11-05T11:00:00Z
        [ "$(cat "$S/pr.$k.auto")" != 1 ] || au=2026-11-05T10:00:00Z
        printf 'ok\nstate\t%s\nmerged\t%s\nbase\tmain\nauthor\tagent\neditor\t\nauto\t%s\nrollup\tSUCCESS\n' "$st" "$m" "$au"
        awk '{ print "body\t" $0 }' "$S/pr.$k.body" ;;
      *) bad "$@" ;;
    esac
    ;;
  "issue view")
    n=$3
    [ "$hasj" = 1 ] && [ -f "$S/i$n.title" ] || bad "$@"
    case "$(flag --json "$@")" in
      assignees)
        out=""; sep=""
        while IFS= read -r l; do [ -n "$l" ] || continue; out="$out$sep$l"; sep=","; done < "$S/i$n.assignees"
        printf '%s\n' "$out" ;;
      state)  # iteration 114 (#541): the pick call of /next reads the state of a named issue
        if [ "$(cat "$S/i$n.status")" = Done ]; then echo CLOSED; else echo OPEN; fi ;;
      *) bad "$@" ;;
    esac
    ;;
  "issue edit")
    n=$3
    [ -f "$S/i$n.title" ] || die "no such issue #$n"
    p=""
    for a in "$@"; do
      case "$p" in
        --add-assignee) [ "$a" = @me ] || bad "$@"; grep -qxF agent "$S/i$n.assignees" || echo agent >> "$S/i$n.assignees" ;;
        --remove-assignee) [ "$a" = @me ] || bad "$@"; drop_line "$S/i$n.assignees" agent ;;
        --remove-label) drop_line "$S/i$n.labels" "$a" ;;
      esac
      p=$a
    done
    ;;
  "issue comment")
    n=$3
    body=$(flag --body "$@") || bad "$@"
    [ -f "$S/i$n.title" ] || die "no such issue #$n"
    printf '%s\n' "$body" >> "$S/i$n.comments"
    ;;
  "api repos/acme/widgets/issues/"*)
    case "$2" in */comments) ;; *) bad "$@" ;; esac
    n=${2#repos/acme/widgets/issues/}; n=${n%/comments}
    [ "$hasj" = 1 ] && [ -f "$S/i$n.comments" ] || bad "$@"
    cat "$S/i$n.comments"
    ;;
  "pr create")
    title=$(flag --title "$@") || bad "$@"
    body=$(flag --body "$@") || bad "$@"
    head=$(flag --head "$@") || bad "$@"
    [ "$(flag --base "$@")" = main ] || bad "$@"
    oid=$(git --git-dir="$FLOW_ORIGIN" rev-parse "refs/heads/$head") || die "branch $head is not on origin"
    k=$(cat "$S/next_pr"); echo $((k + 1)) > "$S/next_pr"
    printf '%s\n' OPEN > "$S/pr.$k.state"
    printf '%s\n' "$title" > "$S/pr.$k.title"
    printf '%s\n' "$head" > "$S/pr.$k.head"
    printf '%s\n' "$oid" > "$S/pr.$k.oid"
    printf '%s\n' 0 > "$S/pr.$k.auto"
    printf '%s\n' "$body" > "$S/pr.$k.body"
    : > "$S/pr.$k.closes"
    case "$body" in
      *"Closes #"*) c=${body#*Closes #}; c=${c%%[!0-9]*}; echo "$c" > "$S/pr.$k.closes" ;;
    esac
    echo "$k" >> "$S/prs"
    echo "https://github.com/acme/widgets/pull/$k"
    ;;
  "pr view")
    k=$3
    [ -f "$S/pr.$k.body" ] || die "no pull request #$k"
    [ "$hasj" = 1 ] && [ "$(flag --json "$@")" = body ] && [ "$jexpr" = .body ] || bad "$@"
    cat "$S/pr.$k.body"
    ;;
  "pr merge")
    k=$3
    [ "$(cat "$S/pr.$k.state" 2>/dev/null)" = OPEN ] || die "pull request #$k is not open"
    auto=0; squash=0
    for a in "$@"; do
      case "$a" in --auto) auto=1 ;; --squash) squash=1 ;; esac
    done
    [ "$auto" = 1 ] && [ "$squash" = 1 ] || bad "$@"
    printf '%s\n' 1 > "$S/pr.$k.auto"
    ;;
  "pr list")
    state=$(flag --state "$@") || bad "$@"
    head=$(flag --head "$@" || true)
    case "$state" in all|merged|open) ;; *) bad "$@" ;; esac
    printf '[\n'
    sep=""
    while IFS= read -r k; do
      [ -n "$k" ] || continue
      st=$(cat "$S/pr.$k.state")
      case "$state:$st" in all:*|merged:MERGED|open:OPEN) ;; *) continue ;; esac
      [ -z "$head" ] || [ "$head" = "$(cat "$S/pr.$k.head")" ] || continue
      if [ "$st" = MERGED ]; then merged='"2026-11-05T11:00:00Z"'; else merged=null; fi
      cl=""; cs=""
      while IFS= read -r c; do [ -n "$c" ] || continue; cl="$cl$cs{\"number\": $c}"; cs=","; done < "$S/pr.$k.closes"
      printf '%s  {"number": %s, "title": "%s", "headRefName": "%s", "state": "%s", "isDraft": false, "updatedAt": "2026-11-05T11:00:00Z", "statusCheckRollup": [], "closingIssuesReferences": [%s], "headRefOid": "%s", "createdAt": "2026-11-05T09:00:00Z", "mergedAt": %s}' \
        "$sep" "$k" "$(cat "$S/pr.$k.title")" "$(cat "$S/pr.$k.head")" "$st" "$cl" "$(cat "$S/pr.$k.oid")" "$merged"
      sep=$',\n'
    done < "$S/prs"
    printf '\n]\n'
    ;;
  *) bad "$@" ;;
esac
GH
  chmod +x "$1"
}

# jstr <text>: the text as a JSON string body (backslash, quote, newline, tab), as smoke-guard.sh does
jstr() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

# build_world <name> <plugin root>: a fresh project in $tmp/<name>, with the fake board, and the variables the steps use
build_world() {
  local w
  w="$tmp/$1"
  mkdir -p "$w/bin" "$w/state"
  w=$(cd -- "$w" && pwd)
  W=$w
  git init -q --bare -b main "$W/origin.git"
  git init -q -b main "$W/main"
  git -C "$W/main" config user.email t@example.invalid
  git -C "$W/main" config user.name t
  git -C "$W/main" config commit.gpgsign false
  git -C "$W/main" remote add origin "$W/origin.git"
  mkdir -p "$W/main/.claude"
  printf '%s\n' \
    '{' \
    '  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },' \
    '  "maintainer": { "name": "Alex" },' \
    '  "verification": { "check": "true" },' \
    '  "worktrees": { "root": "../wt", "slots": 2 },' \
    '  "limits": { "epicCacheSeconds": 0 }' \
    '}' > "$W/main/.claude/nightmill.json"
  git -C "$W/main" add .claude/nightmill.json
  git -C "$W/main" commit -q -m "config"
  git -C "$W/main" push -q origin main 2> /dev/null
  git -C "$W/main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  printf '%s\n' 7 > "$W/state/next_issue"
  printf '%s\n' 20 > "$W/state/next_pr"
  : > "$W/state/issues"; : > "$W/state/prs"
  printf '%s\n' '### Context' 'Flow.' > "$W/story.md"
  : > "$W/procs-empty"
  : > "$W/gh.log"
  write_gh "$W/bin/gh"
  PLUGIN=$2
  MAIN="$W/main"
  SLOT1="$W/wt/slot-1"
  FLOW_TMP=$W
  FLOW_STATE="$W/state"
  FLOW_FIX=$FIX
  FLOW_ORIGIN="$W/origin.git"
  GH_LOG="$W/gh.log"
  FAKE_GH_TMP=$W
  NIGHTMILL_NOW=1793880000
  NIGHTMILL_PROCS_FIXTURE="$W/procs-empty"
  PATH="$W/bin:$BASE_PATH"
  export PLUGIN MAIN SLOT1 FLOW_TMP FLOW_STATE FLOW_FIX FLOW_ORIGIN GH_LOG FAKE_GH_TMP NIGHTMILL_NOW NIGHTMILL_PROCS_FIXTURE PATH
}

# github_merge <pr>: GitHub's part, with no gh call; sets why and returns 1 when the pull request cannot merge
github_merge() {
  local k=$1 st head tip c
  st=$(cat "$W/state/pr.$k.state" 2> /dev/null) || { why="no pull request #$k"; return 1; }
  [ "$st" = OPEN ] || { why="pull request #$k is not open"; return 1; }
  [ "$(cat "$W/state/pr.$k.auto")" = 1 ] || { why="auto-merge is not enabled on #$k"; return 1; }
  head=$(cat "$W/state/pr.$k.head")
  tip=$(git --git-dir="$W/origin.git" rev-parse "refs/heads/$head" 2> /dev/null) || { why="the head $head of #$k is not on origin"; return 1; }
  git --git-dir="$W/origin.git" merge-base --is-ancestor refs/heads/main "$tip" || { why="$head is not a fast-forward of main"; return 1; }
  git --git-dir="$W/origin.git" update-ref refs/heads/main "$tip" || { why="update-ref failed"; return 1; }
  printf '%s\n' MERGED > "$W/state/pr.$k.state"
  printf '%s\n' "$tip" > "$W/state/pr.$k.oid"
  while IFS= read -r c; do
    [ -n "$c" ] || continue
    printf '%s\n' Done > "$W/state/i$c.status"
  done < "$W/state/pr.$k.closes"
  return 0
}

# step_bad <what> [stderr file]: the FAIL line of the step being run (lineno and kind are the caller's)
step_bad() {
  echo "FAIL: pass.txt line $lineno ($kind): $1" >&2
  if [ -n "${2:-}" ] && [ -s "$2" ]; then sed 's/^/  | /' "$2" >&2; fi
  return 1
}

# in_dir <dir name>: the absolute directory of main or slot1 in d; returns 1 for another name
in_dir() {
  case "$1" in main) d=$MAIN ;; slot1) d=$SLOT1 ;; *) return 1 ;; esac
}

# guard_run <dir> <command>: the guard's verdict on the command, in gcode; its output in $W/g.out and $W/g.err
guard_run() {
  local ev
  ev='{"tool_name":"Bash","tool_input":{"command":"'$(jstr "$2")'"},"cwd":"'$(jstr "$1")'"}'
  CLAUDE_PROJECT_DIR=$MAIN bash "$PLUGIN/scripts/guard.sh" <<< "$ev" > "$W/g.out" 2> "$W/g.err"
  gcode=$?
}

# guard_allows: the guard said exit 0 with no output
guard_allows() {
  [ "$gcode" = 0 ] || { step_bad "the guard refused the command (exit $gcode)" "$W/g.err"; return 1; }
  [ ! -s "$W/g.out" ] && [ ! -s "$W/g.err" ] || { step_bad "the guard printed something: $(cat "$W/g.out" "$W/g.err")"; return 1; }
}

# gh_lines: the number of calls logged so far
gh_lines() { echo $(( $(wc -l < "$GH_LOG") )); }

# status_run: status.sh --porcelain --all in main, into $W/s.out; returns 1 with a FAIL line when it does not exit 0
status_run() {
  if ! (cd "$MAIN" && bash "$PLUGIN/scripts/status.sh" --porcelain --all) > "$W/s.out" 2> "$W/s.err"; then
    step_bad "status.sh did not exit 0" "$W/s.err"; return 1
  fi
}

# run_pass <plugin root> <world name>: builds a world and runs pass.txt; returns 1 at the first failing step, and at the
# end when the gh calls differ from expected-gh.txt
run_pass() {
  local line t nf kind f1 f2 f3 f4 f5 sk frag dir cmd want text got pr_got n0 d lineno=0 need
  build_world "$2" "$1"
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    line=${line%$'\r'}
    case "$line" in "" | "#"*) continue ;; esac
    t=${line//[!$'\t']/}
    nf=$(( ${#t} + 1 ))
    f1=""; f2=""; f3=""; f4=""; f5=""
    IFS=$'\t' read -r kind f1 f2 f3 f4 f5 <<< "$line"
    case "$kind" in
      skill) need=6 ;;
      local | script) need=5 ;;
      refused) need=4 ;;
      maintainer | github | slot) need=3 ;;
      status) need=4 ;;
      *) echo "FAIL: pass.txt line $lineno: unknown kind $kind" >&2; return 1 ;;
    esac
    if [ "$nf" != "$need" ]; then
      echo "FAIL: pass.txt line $lineno: $kind has $nf fields, needs $need" >&2; return 1
    fi
    case "$kind" in
      skill | local | script)
        sk=$f1; frag=$f2; dir=$f3; cmd=$f4; want=$f5
        in_dir "$dir" || { echo "FAIL: pass.txt line $lineno ($kind): unknown dir $dir" >&2; return 1; }
        if [ "$sk" = - ] || [ "$frag" = - ]; then
          [ "$kind" = local ] && [ "$sk" = - ] && [ "$frag" = - ] || { echo "FAIL: pass.txt line $lineno ($kind): only a local step may have - for the skill and the fragment" >&2; return 1; }
        else
          [ -f "$PLUGIN/$sk" ] || { step_bad "no skill file $sk"; return 1; }
          grep -qF -- "$frag" "$PLUGIN/$sk" || { step_bad "$sk does not hold the fragment: $frag"; return 1; }
        fi
        guard_run "$d" "$cmd"
        guard_allows || return 1
        n0=$(gh_lines)
        if ! (cd "$d" && bash -c "$cmd") > "$W/c.out" 2> "$W/c.err"; then
          step_bad "the command failed: $cmd" "$W/c.err"; return 1
        fi
        if [ "$kind" = local ] && [ "$(gh_lines)" != "$n0" ]; then step_bad "a local command called gh: $cmd"; return 1; fi
        if [ "$kind" = skill ] && [ "$want" != - ]; then
          got=$(cat "$W/c.out")
          if [ "$want" = '<empty>' ]; then
            [ -z "$got" ] && [ "$(awk 'END { print NR }' "$W/c.out")" -le 1 ] || { step_bad "expected no output, got: $got" "$W/c.err"; return 1; }
          else
            printf '%s\n' "$want" > "$W/want.txt"
            cmp -s "$W/want.txt" "$W/c.out" || { step_bad "expected the output '$want', got: $got" "$W/c.err"; return 1; }
          fi
        fi
        ;;
      refused)
        dir=$f1; cmd=$f2; text=$f3
        in_dir "$dir" || { echo "FAIL: pass.txt line $lineno ($kind): unknown dir $dir" >&2; return 1; }
        guard_run "$d" "$cmd"
        [ "$gcode" = 2 ] || { step_bad "the guard exited $gcode, not 2, for: $cmd"; return 1; }
        got=$(cat "$W/g.err")
        case "$got" in "nightmill guard: refused: "*) ;; *) step_bad "not a guard line: $got"; return 1 ;; esac
        [ "$(awk 'END { print NR }' "$W/g.err")" = 1 ] || { step_bad "the guard wrote more than one line: $got"; return 1; }
        case "$got" in *"$text"*) ;; *) step_bad "the guard's line lacks '$text': $got"; return 1 ;; esac
        ;;
      maintainer)
        dir=$f1; cmd=$f2
        in_dir "$dir" || { echo "FAIL: pass.txt line $lineno ($kind): unknown dir $dir" >&2; return 1; }
        if ! (cd "$d" && bash -c "$cmd") > "$W/c.out" 2> "$W/c.err"; then
          step_bad "the command failed: $cmd" "$W/c.err"; return 1
        fi
        ;;
      github)
        [ "$f1" = merge ] || { echo "FAIL: pass.txt line $lineno: unknown github step $f1" >&2; return 1; }
        why=""
        github_merge "$f2" || { step_bad "$why"; return 1; }
        ;;
      status)
        status_run || return 1
        got=$(awk -F '\t' -v n="$f1" '$1 == "item" && $2 == n { print $3; exit }' "$W/s.out")
        [ "$got" = "$f2" ] || { step_bad "#$f1 is at '$got', not '$f2'"; return 1; }
        if [ "$f3" != - ]; then
          pr_got=$(awk -F '\t' -v n="$f1" '$1 == "item" && $2 == n { print $5; exit }' "$W/s.out")
          [ "$pr_got" = "$f3" ] || { step_bad "#$f1 has the pull request cell '$pr_got', not '$f3'"; return 1; }
        fi
        ;;
      slot)
        status_run || return 1
        got=$(awk -F '\t' -v n="$f1" '$1 == "slot" && $2 == n { print $3; exit }' "$W/s.out")
        [ "$got" = "$f2" ] || { step_bad "slot $f1 is '$got', not '$f2'"; return 1; }
        ;;
    esac
  done < "${PASS_FILE:-$FIX/pass.txt}"
  fake_gh_expect "the pass" "$FIX/expected-gh.txt" || return 1
  return 0
}

echo "== the pass: Backlog to Done"
run_pass "$here" pass || exit 1

# a scratch copy of the plugin root with one thing broken: broke <name> <file> <sed script>
broke() {
  local p="$tmp/plug-$1"
  mkdir -p "$p"
  cp -R "$here/scripts" "$here/skills" "$p/"
  sed "$3" "$here/$2" > "$p/$2"
  if cmp -s "$here/$2" "$p/$2"; then fail "case $1: the change of $2 did not apply"; fi
  printf '%s' "$p"
}
# must_fail <name> <plugin root> <text>: the pass on that root fails, with the text in its FAIL lines
must_fail() {
  local err rc=0
  # a case never rewrites expected-gh.txt, even when the pass itself does (UPDATE_GH_CALLS_FIXTURES=1)
  err=$(unset UPDATE_GH_CALLS_FIXTURES; run_pass "$2" "case-$1" 2>&1 > /dev/null) || rc=$?
  [ "$rc" != 0 ] || fail "case $1: the pass went through with the change"
  case "$err" in *"$3"*) ;; *) fail "case $1: the failure lacks '$3': $err" ;; esac
  case "$err" in *"FAIL: "*) ;; *) fail "case $1: no FAIL line: $err" ;; esac
}

echo "== a guard without its Ready check fails the refused step at Ready"
# shellcheck disable=SC2016
p=$(broke guard scripts/guard.sh 's/status_refuse "\$ready"/true/')
must_fail guard "$p" "(refused)"
echo "== status.sh with another --limit fails the comparison of the calls"
p=$(broke limit scripts/status.sh 's/--limit 200/--limit 100/')
must_fail limit "$p" "FAIL: the pass: the gh calls differ from $FIX/expected-gh.txt"
echo "== a skill whose fragment is reworded fails at the first claim"
# iteration 114 (#541): the claim is the call of scripts/pick.sh --claim, written in the skill
p=$(broke fragment skills/spec/SKILL.md 's#scripts/pick\.sh" --claim#scripts/pick.sh" --take#g')
must_fail fragment "$p" '(script): skills/spec/SKILL.md does not hold the fragment: scripts/pick.sh" --claim'
echo "== a pass whose pull request says a criterion is not met fails at the auto-merge"
sed "s/'Criteria met: 1 of 1'/'Criteria met: 0 of 1; not met: 1'/" "$FIX/pass.txt" > "$tmp/pass-notmet.txt"
if cmp -s "$FIX/pass.txt" "$tmp/pass-notmet.txt"; then fail "case notmet: the change of pass.txt did not apply"; fi
err=$(unset UPDATE_GH_CALLS_FIXTURES; PASS_FILE="$tmp/pass-notmet.txt" run_pass "$here" case-notmet 2>&1 > /dev/null) && fail "case notmet: the pass went through with a criterion not met"
case "$err" in *"(skill): the guard refused the command (exit 2)"*) ;; *) fail "case notmet: not refused by the guard at a skill step: $err" ;; esac
case "$err" in *'auto-merge of a pull request whose verdict is "Criteria met: 0 of 1; not met: 1"'*) ;; *) fail "case notmet: the failure lacks the verdict line: $err" ;; esac

echo "FLOW OK"
