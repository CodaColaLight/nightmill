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
[ "$el" -le 4 ] || bad "1: a hanging gh took $el s"
err_is "$line1" || bad "1: standard error is not exactly the time line: $(cat "$tmp/err")"

# 2. Hang that ignores TERM
fakegh "trap '' TERM
while :; do sleep 1; done"
timed gh_call pr list
[ "$rc" = 124 ] || bad "2: a gh that ignores TERM returned $rc, not 124"
[ "$el" -le 5 ] || bad "2: a gh that ignores TERM took $el s"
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

# 4. Early failures are not timeouts
for spec in "exit 1|1" "sleep 0.5; exit 3|3" "exit 143|143"; do
  fakegh "${spec%%|*}"
  timed gh_call pr list
  [ "$rc" = "${spec##*|}" ] || bad "4: '${spec%%|*}' returned $rc, not ${spec##*|}"
  [ "$el" -le 1 ] || bad "4: '${spec%%|*}' took $el s"
  case "$(cat "$tmp/err")" in *"no answer"*) bad "4: '${spec%%|*}' wrote the time line" ;; esac
done

# 5. Inside $(...)
fakegh "$hang"
t0=$SECONDS
x=$(gh_call pr list 2>/dev/null) || c=$?
[ "${c:-0}" = 124 ] || bad "5: gh_call inside \$(...) returned ${c:-0}, not 124"
[ $((SECONDS - t0)) -le 4 ] || bad "5: gh_call inside \$(...) took $((SECONDS - t0)) s"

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
t0=$SECONDS
( cd "$W" && NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty" bash "$root/scripts/status.sh" ) > "$tmp/out" 2> "$tmp/err"
rc=$?
[ "$rc" = 2 ] || bad "7: status.sh exited $rc, not 2"
[ $((SECONDS - t0)) -le 6 ] || bad "7: status.sh took $((SECONDS - t0)) s"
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
t0=$SECONDS
CLAUDE_PROJECT_DIR="$tmp/proj" bash "$root/scripts/guard.sh" <<< "$ev" > "$tmp/out" 2> "$tmp/err"
rc=$?
[ "$rc" = 2 ] || bad "8: the guard exited $rc, not 2"
[ $((SECONDS - t0)) -le 6 ] || bad "8: the guard took $((SECONDS - t0)) s"
grep -qF 'no answer from gh project field-list within 1 s (github.ghTimeoutSeconds)' "$tmp/err" \
  || bad "8: the guard's refusal does not hold the time line: $(cat "$tmp/err")"

# 9. No sleep is left
cat > "$tmp/fake/sleep" <<EOF
#!/usr/bin/env bash
echo \$\$ >> "$tmp/sleeps"
exec "$real_sleep" "\$@"
EOF
chmod +x "$tmp/fake/sleep"
: > "$tmp/sleeps"
OLDPATH=$PATH
PATH="$tmp/fake:$PATH"
fakegh 'exit 0'
GH_SECONDS=600
for _ in 1 2 3 4 5 6 7 8 9 10; do gh_call pr list || bad "9: a gh that exits 0 returned non-zero"; done
fakegh "$hang"
GH_SECONDS=1
timed gh_call pr list
[ "$rc" = 124 ] || bad "9: the repeat of case 1 returned $rc"
"$real_sleep" 1
while read -r p; do
  [ -n "$p" ] || continue
  if kill -0 "$p" 2>/dev/null; then bad "9: a sleep (pid $p) is still running"; kill "$p" 2>/dev/null; fi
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
caller() { local rc=7 wrc=8 gp=9 wp=10 c=0; gh_call pr list 2> /dev/null || c=$?; echo "$rc $wrc $gp $wp"; }
fakegh 'exit 0'
GH_SECONDS=1
got=$(set -e; caller)
[ "$got" = "7 8 9 10" ] || bad "11: after a gh that exits 0 the caller's variables are [$got]"
fakegh "$hang"
got=$(set -e; caller)
[ "$got" = "7 8 9 10" ] || bad "11: after a timeout the caller's variables are [$got]"

[ "$fail" = 0 ] || exit 1
echo "OK: the gh time limit"
