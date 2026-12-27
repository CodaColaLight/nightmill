#!/usr/bin/env bash
# Iteration 90 (#324), part 2: scripts/lib/gh.sh ends a gh call that has not answered within the limit
# (github.ghTimeoutSeconds), writes one line that names the call and returns 124. Pure bash: sleep, kill, wait.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
lib="$root/scripts/lib/gh.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nm-gh-timeout.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }

[ -f "$lib" ] || { echo "FAIL: scripts/lib/gh.sh does not exist"; exit 1; }
# shellcheck source=../scripts/lib/gh.sh
. "$lib" || { echo "FAIL: scripts/lib/gh.sh cannot be sourced"; exit 1; }

real_sleep=$(command -v sleep)
mkdir -p "$tmp/bin" "$tmp/fake"
export PATH="$tmp/bin:$PATH"

# fakegh <body...>: the fake gh runs the given shell text
fakegh() { printf '#!/usr/bin/env bash\n%s\n' "$1" > "$tmp/bin/gh"; chmod +x "$tmp/bin/gh"; }
hang='exec sleep 30'
line1="no answer from gh pr list within 1 s (github.ghTimeoutSeconds)"
# Bug #510: no case bounds the wall clock tightly, a loaded runner is slow. A script ended at its limit shows it in its
# exit code and its time line ("within 1 s"); where only the clock can show that the call did not wait for the 30 s
# hang (or for a 600 s limit), the bound is 20 s.

# timed <command...>: runs it with stderr in $tmp/err, sets rc and el (whole seconds)
timed() {
  local t0=$SECONDS
  "$@" 2> "$tmp/err"
  rc=$?
  el=$((SECONDS - t0))
}
err_is() { [ "$(cat "$tmp/err")" = "$1" ]; }

# 1. Hang
fakegh "$hang"
GH_SECONDS=1
timed gh_call pr list
[ "$rc" = 124 ] || bad "1: a hanging gh returned $rc, not 124"
[ "$el" -le 20 ] || bad "1: a hanging gh took $el s"
err_is "$line1" || bad "1: standard error is not exactly the time line: $(cat "$tmp/err")"

# 2. Hang that ignores TERM
fakegh "trap '' TERM
while :; do sleep 1; done"
timed gh_call pr list
[ "$rc" = 124 ] || bad "2: a gh that ignores TERM returned $rc, not 124"
[ "$el" -le 20 ] || bad "2: a gh that ignores TERM took $el s"
err_is "$line1" || bad "2: standard error is not exactly the time line: $(cat "$tmp/err")"
# the same, bare, as the last command of a set -e script
printf '. "$1"; GH_SECONDS=1; gh_call pr list\n' > "$tmp/bare.sh"
timed bash -euo pipefail "$tmp/bare.sh" "$lib"
[ "$rc" = 124 ] || bad "2: the bare call exited $rc, not 124"
err_is "$line1" || bad "2: the bare call: standard error is not exactly the time line: $(cat "$tmp/err")"

# 3. Answers
fakegh 'echo out; echo err >&2; exit 3'
timed gh_call pr list > "$tmp/out"
[ "$rc" = 3 ] || bad "3: exit code $rc, not 3"
[ "$(cat "$tmp/out")" = out ] || bad "3: standard output is not passed through"
err_is err || bad "3: standard error is not passed through unchanged: $(cat "$tmp/err")"
fakegh 'echo out; exit 0'
timed gh_call pr list > "$tmp/out"
[ "$rc" = 0 ] || bad "3: exit code $rc, not 0"
[ ! -s "$tmp/err" ] || bad "3: a success wrote on standard error: $(cat "$tmp/err")"

# 4. Early failures are not timeouts: under a 600 s limit, a return within 20 s shows the call did not wait for it
GH_SECONDS=600
for spec in "exit 1|1" "sleep 0.5; exit 3|3" "exit 143|143"; do
  fakegh "${spec%%|*}"
  timed gh_call pr list
  [ "$rc" = "${spec##*|}" ] || bad "4: '${spec%%|*}' returned $rc, not ${spec##*|}"
  [ "$el" -le 20 ] || bad "4: '${spec%%|*}' took $el s"
  case "$(cat "$tmp/err")" in *"no answer"*) bad "4: '${spec%%|*}' wrote the time line" ;; esac
done
GH_SECONDS=1

# 5. Inside $(...)
fakegh "$hang"
t0=$SECONDS
x=$(gh_call pr list 2>/dev/null) || c=$?
[ -z "$x" ] || bad "5: gh_call inside \$(...) wrote on standard output: $x"
[ "${c:-0}" = 124 ] || bad "5: gh_call inside \$(...) returned ${c:-0}, not 124"
[ $((SECONDS - t0)) -le 20 ] || bad "5: gh_call inside \$(...) took $((SECONDS - t0)) s"

# 6. gh_timeout_set
note() { echo "test-gh-timeout.sh: github.ghTimeoutSeconds must be a whole number from 1 to 600; 60 is used"; }
for spec in "|60|" "1|1|" "600|600|" "0|60|n" "601|60|n" "060|60|n" "1.5|60|n" "x|60|n" "-5|60|n" "600 20|20|" "5 20|5|"; do
  IFS='|' read -r in want isbad <<< "$spec"
  read -ra av <<< "$in"
  [ "${#av[@]}" -gt 0 ] || av=("")
  got=$(unset GH_SECONDS; gh_timeout_set "${av[@]}" 2> "$tmp/note"; echo "$GH_SECONDS")
  [ "$got" = "$want" ] || bad "6: gh_timeout_set '$in' gave $got, not $want"
  if [ -n "$isbad" ]; then
    [ "$(cat "$tmp/note")" = "$(note)" ] || bad "6: gh_timeout_set '$in': the note is [$(cat "$tmp/note")]"
  else
    [ ! -s "$tmp/note" ] || bad "6: gh_timeout_set '$in' wrote a note: $(cat "$tmp/note")"
  fi
done

# 7. End to end with status.sh
W="$tmp/work"
git init -q -b main "$W"
mkdir -p "$W/.claude"
cat > "$W/.claude/nightmill.json" <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1, "ghTimeoutSeconds": 1 },
  "maintainer": { "name": "Alex" },
  "labels": { "epic": "epic" },
  "git": { "baseBranch": "main", "specPrefix": "spec/" },
  "worktrees": { "root": "../wt", "slots": 2 }
}
EOF
fakegh 'if [ "${1:-} ${2:-}" = "project item-list" ]; then exec sleep 30; fi
echo "{}"'
: > "$tmp/procs-empty"
( cd "$W" && NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty" bash "$root/scripts/status.sh" ) > "$tmp/out" 2> "$tmp/err"
rc=$?
[ "$rc" = 2 ] || bad "7: status.sh exited $rc, not 2"
grep -qF 'gh project item-list failed: no answer from gh project item-list within 1 s (github.ghTimeoutSeconds)' "$tmp/err" \
  || bad "7: status.sh did not name the call: $(cat "$tmp/err")"

# 8. The guard
mkdir -p "$tmp/proj/.claude"
cat > "$tmp/proj/.claude/nightmill.json" <<'EOF'
{ "github": { "owner": "o", "projectNumber": 7, "ghTimeoutSeconds": 1 } }
EOF
fakegh 'if [ "${1:-} ${2:-}" = "project field-list" ]; then exec sleep 30; fi
exit 0'
ev='{"tool_name":"Bash","tool_input":{"command":"gh project item-edit --id I --project-id P --field-id F --single-select-option-id RID1"},"cwd":"'"$tmp"'"}'
CLAUDE_PROJECT_DIR="$tmp/proj" bash "$root/scripts/guard.sh" <<< "$ev" > "$tmp/out" 2> "$tmp/err"
rc=$?
[ "$rc" = 2 ] || bad "8: the guard exited $rc, not 2"
grep -qF 'no answer from gh project field-list within 1 s (github.ghTimeoutSeconds)' "$tmp/err" \
  || bad "8: the guard's refusal does not hold the time line: $(cat "$tmp/err")"

# 9. No sleep is left
# stamp: the wall-clock time, HH:MM:SS.mmm where the platform gives milliseconds (bash 5's EPOCHREALTIME, GNU date's
# %N; macOS date prints a literal N there and bash 3.2 has no EPOCHREALTIME), else HH:MM:SS; never fails
stamp() {
  local t="" s f
  if [ -n "${EPOCHREALTIME:-}" ]; then
    s=${EPOCHREALTIME%[.,]*}; f=${EPOCHREALTIME#*[.,]}
    t=$(printf '%(%T)T' "$s" 2>/dev/null) || t=""
    case "$t" in [0-9][0-9]:[0-9][0-9]:[0-9][0-9]) t="$t.${f:0:3}" ;; *) t="" ;; esac
  fi
  if [ -z "$t" ]; then
    t=$(date +%T.%N 2>/dev/null) || t=""
    case "$t" in
      [0-9][0-9]:[0-9][0-9]:[0-9][0-9].[0-9][0-9][0-9]*) t=${t:0:12} ;;
      *) t=$(date +%T 2>/dev/null) || t="" ;;
    esac
  fi
  printf '%s' "${t:-?}"
}
# the recording sleep: its pid in $tmp/sleeps (what the poll reads) and, for a failure line (#473), one line in
# $tmp/sleeps.log: pid, parent pid, time, arguments and the parent's command line; a failed lookup changes nothing
cat > "$tmp/fake/sleep" <<EOF
#!/usr/bin/env bash
echo \$\$ >> "$tmp/sleeps"
$(declare -f stamp)
{
  at=\$(stamp)
  pc=\$(ps -p "\$PPID" -o command= 2>/dev/null) || pc=""
  [ -n "\$pc" ] || pc=\$(ps -p "\$PPID" 2>/dev/null | tail -n 1) || pc=""
  [ -n "\$pc" ] || pc=\$(ps -ef 2>/dev/null | awk -v p="\$PPID" '\$2 == p') || pc=""
  pc=\${pc//\$'\\n'/ | }
  printf 'pid=%s ppid=%s at=%s args=[%s] parent=[%s]\\n' "\$\$" "\$PPID" "\$at" "\$*" "\${pc:-?}" >> "$tmp/sleeps.log"
} 2>/dev/null
exec "$real_sleep" "\$@"
EOF
chmod +x "$tmp/fake/sleep"
: > "$tmp/sleeps"
: > "$tmp/sleeps.log"
OLDPATH=$PATH
PATH="$tmp/fake:$PATH"
fakegh 'exit 0'
GH_SECONDS=600
for _ in 1 2 3 4 5 6 7 8 9 10; do gh_call pr list || bad "9: a gh that exits 0 returned non-zero"; done
fakegh "$hang"
GH_SECONDS=1
call0=$(stamp)
timed gh_call pr list
call1=$(stamp)
[ "$rc" = 124 ] || bad "9: the repeat of case 1 returned $rc"
# a killed process can stay visible a while (macOS, Git Bash): wait up to 5 s for the recorded sleeps to end
for _ in $(seq 1 25); do
  left=0
  while read -r p; do [ -n "$p" ] && kill -0 "$p" 2>/dev/null && left=1; done < "$tmp/sleeps"
  [ "$left" = 0 ] && break
  "$real_sleep" 0.2
done
gave=$(date +%T)
while read -r p; do
  [ -n "$p" ] || continue
  if kill -0 "$p" 2>/dev/null; then
    # what the survivor is (#473): a stuck wrapper or a slow death; Git Bash's ps knows no -o (it shows STIME instead)
    psl=$(ps -p "$p" -o pid=,etime=,command= 2>/dev/null) || psl=""
    [ -n "$psl" ] || psl=$(ps -p "$p" 2>/dev/null) || psl=""
    [ -n "$psl" ] || psl=$(ps -ef 2>/dev/null | awk -v p="$p" '$2 == p') || psl=""
    psl=${psl//$'\n'/ | }
    # who started it and when, against the hanging call's start and return; what else is still alive: the recorded
    # pids, the survivor's children and this shell's children
    rl=$(grep "^pid=$p " "$tmp/sleeps.log" 2>/dev/null) || rl=""
    rl=${rl//$'\n'/ | }
    ps -ef > "$tmp/ps-ef" 2>/dev/null || : > "$tmp/ps-ef"
    al=$(awk -v p="$p" -v me="$$" -v f="$tmp/sleeps" '
      BEGIN { while ((getline l < f) > 0) if (l != "") rec[l] = 1 }
      NR > 1 && (($2 in rec) || $3 == p || $3 == me) && !($3 == me && ($NF == "-ef" || $NF ~ /(^|\/)ps$/))' \
      "$tmp/ps-ef" 2>/dev/null) || al=""
    al=${al//$'\n'/ | }
    bad "9: a sleep (pid $p) is still running; ps (pid, age as etime, command): ${psl:-none}; the poll gave up at $gave, now $(date +%T); recorded: ${rl:-none}; the hanging gh_call started $call0, returned $call1; alive (recorded, its children, the test's children): ${al:-none}"
    kill "$p" 2>/dev/null
  fi
done < "$tmp/sleeps"
PATH=$OLDPATH

# 10. The flag check follows every sleep (code reading)
cnt=0
while IFS= read -r l; do
  ln=${l%%:*}; txt=${l#*:}
  cnt=$((cnt + 1))
  case "$txt" in
    *'s=$!; [ "$stop" = 0 ] || { kill "$s" 2>/dev/null || true; exit "$fired"; }'*) ;;
    *) bad "10: scripts/lib/gh.sh:$ln: s=\$! is not followed by the flag check" ;;
  esac
done < <(grep -nF 's=$!' "$lib")
[ "$cnt" = 2 ] || bad "10: scripts/lib/gh.sh has $cnt lines with s=\$!, not 2"
seen0=0; n=0; trapline=0
while IFS= read -r l; do
  n=$((n + 1))
  t=${l%"${l##*[![:space:]]}"}
  case "$t" in
    *"trap '"*"' TERM")
      trapline=$((trapline + 1))
      pre=${l%%trap \'[!\']*}
      if [ "$pre" = "$l" ]; then bad "10: scripts/lib/gh.sh:$n: the TERM trap is not found"; continue; fi
      if [ "$seen0" = 0 ]; then case "$pre" in *"stop=0"*) ;; *) bad "10: scripts/lib/gh.sh:$n: stop=0 is not set before the TERM trap" ;; esac; fi
      post=${l#"$pre"}
      case "$post" in
        *'[ -z "$s" ]'*) b4=${post%%'[ -z "$s" ]'*}; case "$b4" in *"stop=1"*) ;; *) bad "10: scripts/lib/gh.sh:$n: stop=1 does not come before [ -z \"\$s\" ] in the TERM trap" ;; esac ;;
        *) bad "10: scripts/lib/gh.sh:$n: the TERM trap has no [ -z \"\$s\" ]" ;;
      esac ;;
  esac
  case "$l" in *"stop=0"*) seen0=1 ;; esac
done < "$lib"
[ "$trapline" -ge 1 ] || bad "10: scripts/lib/gh.sh has no TERM trap line"

# 11. The caller's variables survive
caller() { local rc=7 wrc=8 gp=9 wp=10; gh_call pr list 2> /dev/null || :; echo "$rc $wrc $gp $wp"; }
fakegh 'exit 0'
GH_SECONDS=1
got=$(set -e; caller)
[ "$got" = "7 8 9 10" ] || bad "11: after a gh that exits 0 the caller's variables are [$got]"
fakegh "$hang"
got=$(set -e; caller)
[ "$got" = "7 8 9 10" ] || bad "11: after a timeout the caller's variables are [$got]"

# ---- the other scripts: a timed-out call shows its time line (spec decision 4) ----
# hanggh <hang spec>: a fake gh in $tmp/hbin that hangs on "$1 $2" = $GH_HANG, logs every call, answers the rest
hbin="$tmp/hbin"; mkdir -p "$hbin"
export FAKE_DEPS="$root/tests/fixtures/deps/gh-deps.sh"
unset DEPS_FIX DEPS_MODE DEPS_BOARD DEPS_LOG
cat > "$hbin/gh" <<'EOF2'
#!/usr/bin/env bash
echo "$*" >> "${GH_LOG:-/dev/null}"
if [ "${1:-} ${2:-}" = "${GH_HANG:-none}" ]; then exec sleep 30; fi
# iteration 141 (#521): the dependency query of the driver's pick, answered without dependencies
case "$*" in *blockedBy*) exec bash "$FAKE_DEPS" "$@" ;; esac
case "${1:-} ${2:-}" in
  "project view") echo '{}' ;;
  "project field-list") echo '{"fields":[]}' ;;
  "project item-list")
    awk -F'\t' 'BEGIN { printf "{\"items\": ["; n = 0 }
      { if (n++) printf ","
        printf "{\"id\":\"PVTI_%s\",\"content\":{\"number\":%s,\"title\":\"%s\",\"type\":\"Issue\"},\"labels\":[\"%s\"],\"status\":\"%s\"", $1, $1, $5, $4, $2
        if ($3 != "") printf ",\"priority\":\"%s\"", $3
        printf ",\"title\":\"%s\"}", $5 }
      END { print "], \"totalCount\": " n "}" }' "$BOARD" ;;
  "api graphql")
    case "$*" in
      *repositoryOwner*) echo '{"data":{"repositoryOwner":{"projectV2":{"items":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}' ;;
      *) echo '{"data":{"repository":{"issue":{"parent":null}}}}' ;;
    esac ;;
  "pr list") echo '[]' ;;
  "api user") echo agent ;;
  "issue view") echo '{"comments":[]}' ;;
  "release view") [ -f "${GH_STATE:-/nonexistent}" ] ;;
  "release create") touch "$GH_STATE" ;;
  *) exit 0 ;;
esac
EOF2
chmod +x "$hbin/gh"
rm -f "$tmp/bin/gh"
hline() { echo "no answer from gh $1 within ${2:-1} s (github.ghTimeoutSeconds)"; }
export GH_LOG="$tmp/h.log"

# 12. template-board.sh
TR="$tmp/tbroot"
mkdir -p "$TR/scripts" "$TR/schema" "$TR/templates"
cp -R "$root/scripts/." "$TR/scripts/"
cp "$root/schema/nightmill.schema.json" "$TR/schema/"
echo '{ "owner": "acme", "number": 1 }' > "$TR/templates/board-template.json"
echo '{ "github": { "ghTimeoutSeconds": 1 } }' > "$tmp/tb-config.json"
tb() { # tb <hang spec>: sets rc, out, err
  rm -f "$GH_LOG"
  GH_HANG=$1 PATH="$hbin:$PATH" bash "$TR/scripts/template-board.sh" --config "$tmp/tb-config.json" > "$tmp/out" 2> "$tmp/err"
  rc=$?
}
tb "auth status"
[ "$rc" = 2 ] || bad "12: a timed-out gh auth status exited $rc, not 2"
[ "$(cat "$tmp/err")" = "template-board.sh: $(hline 'auth status')" ] || bad "12: gh auth status: standard error is [$(cat "$tmp/err")]"
case "$(cat "$tmp/err")" in *"not logged in"*) bad "12: a timed-out gh auth status is reported as not logged in" ;; esac
for c in "project view" "project field-list"; do
  tb "$c"
  [ "$rc" = 0 ] || bad "12: a timed-out gh $c exited $rc, not 0"
  [ "$(cat "$tmp/out")" = "template: not usable: not reachable ($(hline "$c"))" ] || bad "12: gh $c: the line is [$(cat "$tmp/out")]"
done

# 13. drive.sh
DR="$tmp/drive"
mkdir -p "$DR/bin"
cat > "$DR/bin/claude" <<'EOF2'
#!/usr/bin/env bash
printf '{"type":"result","subtype":"error_max_turns","result":"stopped","duration_ms":10,"total_cost_usd":0.1,"num_turns":3}\n'
exit 1
EOF2
chmod +x "$DR/bin/claude"
dr_n=0
dr() { # dr <hang spec>: a fresh repository and a run with the one gh call hanging; sets rc, out, err
  dr_n=$((dr_n + 1)); local c="$DR/c$dr_n"
  mkdir -p "$c"
  git init -q --bare -b main "$c/origin.git"
  git clone -q "$c/origin.git" "$c/main" 2>/dev/null
  git -C "$c/main" config user.email t@example.com; git -C "$c/main" config user.name t
  git -C "$c/main" checkout -q -b main 2>/dev/null || true
  mkdir -p "$c/main/.claude"
  printf '{\n  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1, "ghTimeoutSeconds": 1 },\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" },\n  "worktrees": { "root": "../wt", "slots": 2 },\n  "parallel": { "roomCheck": false },\n  "unattended": { "summaryIssue": 9, "maxMinutes": 60, "maxRunsWithoutProgress": 10 }\n}\n' > "$c/main/.claude/nightmill.json"
  git -C "$c/main" add -A; git -C "$c/main" commit -q -m init
  git -C "$c/main" push -q origin main 2>/dev/null
  git -C "$c/main" remote set-head origin main >/dev/null 2>&1
  git -C "$c/main" fetch -q origin
  cp "$root/tests/fixtures/drive/board-loop.tsv" "$c/board.tsv"
  mkdir -p "$c/tmp"
  ( cd "$c/main" && TMPDIR="$c/tmp" BOARD="$c/board.tsv" GH_LOG="$c/gh.log" GH_HANG=$1 PATH="$DR/bin:$hbin:$PATH" bash "$root/scripts/drive.sh" ) > "$c/out.txt" 2> "$c/err.txt"
  rc=$?
  dout="$c/out.txt"; derr="$c/err.txt"; dgh="$c/gh.log"
}
dr "auth status"
[ "$rc" = 1 ] || bad "13: a timed-out gh auth status: drive.sh exited $rc, not 1"
grep -qF "drive: cannot start: $(hline 'auth status')" "$derr" || bad "13: gh auth status: the reason is not the time line: $(cat "$derr")"
if grep -qF "gh is not signed in" "$derr" "$dout"; then bad "13: a timed-out gh auth status is reported as not signed in"; fi
# the steps (a fake claude that ends every step on a limit) run, then the summary and the breach calls
dr "pr list"
[ "$rc" = 0 ] || bad "13: a timed-out gh pr list: drive.sh exited $rc, not 0: $(cat "$derr")"
grep -qxF "drive: $(hline 'pr list')" "$derr" || bad "13: gh pr list: standard error has no 'drive: <time line>': $(cat "$derr")"
grep -qF "issue comment 9" "$dgh" || bad "13: gh pr list: the summary was not posted after the timeout"
dr "api user"
[ "$rc" = 0 ] || bad "13: a timed-out gh api user: drive.sh exited $rc, not 0: $(cat "$derr")"
grep -qxF "drive: $(hline 'api user')" "$derr" || bad "13: gh api user: standard error has no 'drive: <time line>': $(cat "$derr")"
grep -qF "issue edit" "$dgh" || bad "13: gh api user: the label call was not made after the timeout"
dr "issue view"
[ "$rc" = 0 ] || bad "13: a timed-out gh issue view: drive.sh exited $rc, not 0: $(cat "$derr")"
grep -qxF "drive: $(hline 'issue view')" "$derr" || bad "13: gh issue view: standard error has no 'drive: <time line>': $(cat "$derr")"
grep -qF "issue edit" "$dgh" || bad "13: gh issue view: the label call was not made after the timeout"

# 14. release.sh: it reads no config, its limit is 60 s; a fake sleep turns each 1 s step of the watchdog into 0.01 s
cat > "$hbin/sleep" <<EOF2
#!/usr/bin/env bash
[ "\${1:-}" = 1 ] && set -- 0.01
exec "$real_sleep" "\$@"
EOF2
chmod +x "$hbin/sleep"
RN=0
rsetup() { # a merged release 0.2.0 on main with origin; sets W, O
  RN=$((RN + 1)); O="$tmp/rorigin$RN.git"; W="$tmp/rwork$RN"
  git init -q --bare -b main "$O"; git init -q -b main "$W"
  (
    cd "$W"
    git config user.name t; git config user.email t@example.invalid; git config core.autocrlf false
    mkdir -p .claude-plugin scripts/lib
    printf '{\n  "name": "demo",\n  "version": "0.2.0",\n  "description": "A demo"\n}\n' > .claude-plugin/plugin.json
    printf '# Changelog\n\n## Unreleased\n\n- A new thing.\n\n## 0.2.0 (2026-11-03)\n\n- A thing.\n' > CHANGELOG.md
    printf '# Demo\n\nVersion 0.2.0. Apache License 2.0.\n' > README.md
    cp "$root/scripts/release.sh" scripts/release.sh; cp "$root/scripts/lib/gh.sh" scripts/lib/gh.sh
    git add -A; git commit -q -m "Release 0.2.0"
    git remote add origin "$O"
    git push -q origin HEAD:refs/heads/main
  )
}
rel() { # rel <hang spec> <args>: sets rc, out, el
  local h=$1; shift
  rm -f "$GH_LOG" "$tmp/gh.state"
  t0=$SECONDS
  out=$(cd "$W" && GH_STATE="$tmp/gh.state" GH_HANG=$h PATH="$hbin:$PATH" bash scripts/release.sh --version "$VER" "$@" 2>&1)
  rc=$?
  el=$((SECONDS - t0))
}
rsetup; VER=0.3.0
rel "auth status" --dry-run
[ "$rc" = 1 ] || bad "14: a timed-out gh auth status (dry run) exited $rc, not 1: $out"
[ "$el" -le 20 ] || bad "14: release.sh took $el s on a hanging gh auth status (its 60 s limit, not the fake sleep's 60 steps of 0.01 s)"
[ "$out" = "refused: $(hline 'auth status' 60)" ] || bad "14: gh auth status: the output is [$out]"
rsetup; VER=0.2.0
rel "release view" --publish
[ "$rc" = 1 ] || bad "14: a timed-out gh release view exited $rc, not 1: $out"
case "$out" in *"refused: $(hline 'release view' 60)") ;; *) bad "14: gh release view: the output has no 'refused: <time line>': $out" ;; esac
if grep -qF "release create" "$GH_LOG"; then bad "14: gh release create was called after a timed-out gh release view"; fi

[ "$fail" = 0 ] || exit 1
echo "OK: the gh time limit"
