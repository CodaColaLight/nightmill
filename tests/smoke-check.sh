#!/usr/bin/env bash
# tests/smoke-check.sh - the parallel check and its quick mode (iteration 42): tests/check.sh against fixture steps
# (NIGHTMILL_CHECK_STEPS, lines <name> TAB <command> [TAB <kind> [TAB <reason>]]), the order and the verdict, the
# limit of 1, the start order of the steps marked first, the group of the claude steps, the quick mode, --only and the usage errors, the limit from the config, two checks at once, and the
# lint section that keeps the check's step list and CI in step. NIGHTMILL_CLOCK_FILE holds one fixed time, so every
# duration is 0s. Needs bash, git and awk, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-check.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset UPDATE_STATUS_FIXTURES UPDATE_DASHBOARD_FIXTURES UPDATE_PANEL_FIXTURES NIGHTMILL_CHECK_STEPS
echo 1794038400 > "$tmp/clock"
export NIGHTMILL_CLOCK_FILE="$tmp/clock"
USAGE='usage: tests/check.sh [--quick | --only <step|@group>[,...] | --affected [--within <step|@group>[,...]]] [--jobs <1-16>] [--summary <file>] [--quiet]'

fail() { echo "FAIL: $*" >&2; exit 1; }
# barrier <file-test>: a loop of at most 300 tries, 0.1 s apart, then exit 9
barrier() { printf 'i=0; until %s; do i=$((i+1)); [ $i -gt 300 ] && exit 9; sleep 0.1; done' "$1"; }
# nrepo: a copy of tests/check.sh and scripts/lib/ with a configuration of its own that has no platform key, so the cases
# below do not read this repository's own .claude/nightmill.json (its verification.platform may be windows, unix, all or absent)
nrepo="$tmp/nrepo"
mkdir -p "$nrepo/tests" "$nrepo/scripts" "$nrepo/.claude"
cp "$here/tests/check.sh" "$nrepo/tests/"
cp -R "$here/scripts/lib" "$nrepo/scripts/lib"
echo '{ "verification": { "check": "true" } }' > "$nrepo/.claude/nightmill.json"
# run_check <steps-file> <args...>: out, err, rc of tests/check.sh in nrepo
run_check() {
  local steps=$1; shift
  set +e
  out=$(NIGHTMILL_CHECK_STEPS="$steps" bash "$nrepo/tests/check.sh" "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
}
has_line() { grep -qxF -- "$2" <<<"$1"; }
# the processors, read as the check reads them
procs=""
procs=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || true)
case "$procs" in ''|*[!0-9]*) procs="" ;; esac
[ -z "$procs" ] || [ "$procs" -ge 1 ] || procs=""
# expect_header <limit> <why>: the full header after the cap
expect_header() {
  local l=$1 why=$2
  if [ -n "$procs" ] && [ "$l" -gt "$procs" ]; then l=$procs; why="$why, capped at $procs processors"; fi
  echo "check: full, $l at a time ($why)"
}

echo "== order and verdict"
steps="$tmp/steps1.txt"
{
  printf 'one\t%s; echo "out of one"\n' "$(barrier "[ -f '$tmp/two.done' ]")"
  printf 'two\techo "out of two"; touch "%s/two.done"\n' "$tmp"
  printf 'three\techo "out of three"; exit 1\n'
  printf 'four\ttrue\tbash\tfour cannot run here\n'
} > "$steps"
run_check "$steps" --jobs 3
[ "$rc" = 1 ] || fail "order: exit $rc: $out"
[ "$(head -n 1 <<<"$out")" = "check: full, 3 at a time (--jobs 3)" ] || fail "order: the header: $out"
got=$(printf '%s\n' "$out" | awk '/^== one$/ { p = 1 } p && NF { print } /^-- three:/ { p = 0 }')
want=$(printf '%s\n' '== one' 'out of one' '-- one: ok (0s)' '== two' 'out of two' '-- two: ok (0s)' '== three' 'out of three' '-- three: FAILED (0s)')
[ "$got" = "$want" ] || fail "order: the sections are not whole and in list order; got: [$got] wanted: [$want]"
names=$(printf '%s\n' "$out" | awk '/^Times:$/ { p = 1 } p && NF { print $1 } /^  total / { p = 0 }' | grep -xE 'Times:|one|two|three|total' | tr '\n' ' ')
[ "$names" = "Times: one two three total " ] || fail "order: the Times block: [$names] in: $out"
has_line "$out" 'SKIPPED: four cannot run here' || fail "order: no SKIPPED line for four: $out"
has_line "$out" 'CHECK FAILED: three' || fail "order: no CHECK FAILED: three: $out"
if grep -q 'ALL CHECKS PASSED' <<<"$out"; then fail "order: a failing check passed: $out"; fi

echo "== the limit of 1"
log="$tmp/limit.log"
mk_abc() { # mk_abc <a's wait>
  {
    printf 'a\techo "start a" >> "%s"; echo "out of a"; %s echo "end a" >> "%s"\n' "$log" "$1" "$log"
    printf 'b\techo "start b" >> "%s"; echo "b line 1"; echo "b line 2"; echo "end b" >> "%s"\n' "$log" "$log"
    printf 'c\techo "start c" >> "%s"; echo "out of c"; echo "end c" >> "%s"\n' "$log" "$log"
  } > "$tmp/abc.txt"
}
mk_abc ""
: > "$log"
run_check "$tmp/abc.txt" --jobs 1
[ "$rc" = 0 ] || fail "limit 1: exit $rc: $out"
[ "$(tr '\n' ',' < "$log")" = "start a,end a,start b,end b,start c,end c," ] || fail "limit 1: the steps did not run one after another: $(tr '\n' ',' < "$log")"
[ "$(tail -n 1 <<<"$out")" = "ALL CHECKS PASSED" ] || fail "limit 1: the last line: $out"
out1=$out
mk_abc "$(barrier "grep -q 'start c' '$log'");"
: > "$log"
run_check "$tmp/abc.txt" --jobs 3
[ "$rc" = 0 ] || fail "limit 3: exit $rc: $out"
ic=$(grep -n '^start c$' "$log" | head -n 1 | cut -d: -f1); ia=$(grep -n '^end a$' "$log" | head -n 1 | cut -d: -f1)
{ [ -n "$ic" ] && [ -n "$ia" ] && [ "$ic" -lt "$ia" ]; } || fail "limit 3: c did not start before a ended: $(tr '\n' ',' < "$log")"
[ "$(tail -n +2 <<<"$out")" = "$(tail -n +2 <<<"$out1")" ] || fail "limit 3: the output differs from --jobs 1 beyond the header: [$out] vs [$out1]"

echo "== the start order: first"
# a step marked first starts before the others (iteration 42, decision 1); with one lane the marks are ignored
slog="$tmp/start.log"
mk_first() { # mk_first <file> <a's wait>
  {
    printf 'a\techo "start a" >> "%s"; %s echo "out of a"\n' "$slog" "$2"
    printf 'b\techo "start b" >> "%s"; echo "out of b"\n' "$slog"
    printf 'c\techo "start c" >> "%s"; echo "out of c"\tbash\t\tfirst\n' "$slog"
  } > "$1"
}
mk_first "$tmp/first.txt" "$(barrier "grep -q 'start c' '$slog'");"
: > "$slog"
run_check "$tmp/first.txt" --jobs 2
[ "$rc" = 0 ] || fail "first, --jobs 2: exit $rc: $out $err"
ic=$(grep -n '^start c$' "$slog" | head -n 1 | cut -d: -f1); ib=$(grep -n '^start b$' "$slog" | head -n 1 | cut -d: -f1)
{ [ -n "$ic" ] && [ -n "$ib" ] && [ "$ic" -lt "$ib" ]; } || fail "first, --jobs 2: c did not start before b: $(tr '\n' ',' < "$slog")"
[ "$(printf '%s\n' "$out" | grep -E '^-- [abc]: ' | sed -E 's/^-- ([abc]):.*/\1/' | tr '\n' ' ')" = "a b c " ] || fail "first, --jobs 2: result lines not in list order: $out"
mk_first "$tmp/first1.txt" ""
: > "$slog"
run_check "$tmp/first1.txt" --jobs 1
[ "$rc" = 0 ] || fail "first, --jobs 1: exit $rc: $out $err"
[ "$(tr '\n' ',' < "$slog")" = "start a,start b,start c," ] || fail "first, --jobs 1: the mark was not ignored: $(tr '\n' ',' < "$slog")"
[ "$(printf '%s\n' "$out" | grep -E '^-- [abc]: ' | sed -E 's/^-- ([abc]):.*/\1/' | tr '\n' ' ')" = "a b c " ] || fail "first, --jobs 1: result lines not in list order: $out"

echo "== the claude steps form one ordered group"
glog="$tmp/group.log"
{
  printf 'x\techo "start x" >> "%s"; %s; echo "out of x"; echo "end x" >> "%s"\tclaude\n' "$glog" "$(barrier "grep -q 'end z' '$glog'")" "$glog"
  printf 'y\techo "start y" >> "%s"; echo "out of y"; echo "end y" >> "%s"\tclaude\n' "$glog" "$glog"
  printf 'z\techo "start z" >> "%s"; echo "out of z"; echo "end z" >> "%s"\n' "$glog" "$glog"
} > "$tmp/group.txt"
: > "$glog"
run_check "$tmp/group.txt" --jobs 3
[ "$rc" = 0 ] || fail "group: exit $rc: $out $err"
ix=$(grep -n '^end x$' "$glog" | head -n 1 | cut -d: -f1); iy=$(grep -n '^start y$' "$glog" | head -n 1 | cut -d: -f1)
{ [ -n "$ix" ] && [ -n "$iy" ] && [ "$ix" -lt "$iy" ]; } || fail "group: the second claude step started before the first ended: $(tr '\n' ',' < "$glog")"
[ "$(printf '%s\n' "$out" | grep -E '^-- [xyz]: ' | sed -E 's/^-- ([xyz]):.*/\1/' | tr '\n' ' ')" = "x y z " ] || fail "group: result lines not in list order: $out"

echo "== quick"
qlog="$tmp/quick.log"
mk_quick() { # mk_quick <command of b>
  {
    printf 'l\techo l >> "%s"\tlint\n' "$qlog"
    printf 'b\techo b >> "%s"; %s\tbash\n' "$qlog" "$1"
    printf 'c\techo c >> "%s"\tclaude\n' "$qlog"
  } > "$tmp/quick.txt"
}
mk_quick "true"
: > "$qlog"
run_check "$tmp/quick.txt" --quick
[ "$rc" = 0 ] || fail "quick: exit $rc: $out"
[ "$(sort "$qlog" | tr '\n' ',')" = "b,l," ] || fail "quick: the steps that ran: $(sort "$qlog" | tr '\n' ',')"
head -n 1 <<<"$out" | grep -E '^check: QUICK, [0-9]+ at a time \(.+\): the lint and the bash smoke tests only; the full check does not run$' >/dev/null || fail "quick: the first line: $out"
[ "$(tail -n 1 <<<"$out")" = "QUICK CHECK PASSED (the lint and the bash smoke tests only; the full check has not run)" ] || fail "quick: the last line: $out"
if grep -q 'ALL CHECKS PASSED' <<<"$out"; then fail "quick: printed ALL CHECKS PASSED: $out"; fi
if grep -q '^SKIPPED:' <<<"$out"; then fail "quick: printed a SKIPPED line: $out"; fi
mk_quick "exit 1"
: > "$qlog"
run_check "$tmp/quick.txt" --quick
[ "$rc" = 1 ] || fail "quick failing: exit $rc: $out"
[ "$(tail -n 1 <<<"$out")" = "QUICK CHECK FAILED: b (the full check has not run)" ] || fail "quick failing: the last line: $out"
if grep -q '^CHECK FAILED: ' <<<"$out"; then fail "quick failing: a line starts with CHECK FAILED: $out"; fi
if grep -q 'ALL CHECKS PASSED' <<<"$out"; then fail "quick failing: printed ALL CHECKS PASSED: $out"; fi

echo "== only and usage"
mk_quick "true"
: > "$qlog"
run_check "$tmp/quick.txt" --only b,l --jobs 1
[ "$rc" = 0 ] || fail "only: exit $rc: $out"
[ "$(tr '\n' ',' < "$qlog")" = "l,b," ] || fail "only: the steps did not run in list order: $(tr '\n' ',' < "$qlog")"
[ "$(head -n 1 <<<"$out" | cut -c1-16)" = "check: only l,b," ] || fail "only: the header: $out"
[ "$(tail -n 1 <<<"$out")" = "SELECTED CHECKS PASSED (2 of 3 steps; the full check has not run)" ] || fail "only: the last line: $out"
usage_case() { # usage_case <args...>
  : > "$qlog"
  run_check "$tmp/quick.txt" "$@"
  [ "$rc" = 2 ] || fail "usage ($*): exit $rc: $out"
  grep -qxF -- "$USAGE" <<<"$err" || fail "usage ($*): no usage line on standard error: $err"
  [ ! -s "$qlog" ] || fail "usage ($*): a step ran"
}
usage_case --only nope
grep -qxF 'check: no step named nope' <<<"$err" || fail "usage: no 'no step named nope' line: $err"
usage_case --quick --only b
usage_case --jobs 0
usage_case --jobs 17
usage_case --jobs x
usage_case --jobs
usage_case --powershell pwsh
usage_case --quick --quick
usage_case extra

echo "== the limit from the config"
repo="$tmp/repo"
mkdir -p "$repo/tests" "$repo/scripts" "$repo/.claude"
cp "$here/tests/check.sh" "$repo/tests/"
cp -R "$here/scripts/lib" "$repo/scripts/lib"
printf 'only\ttrue\n' > "$tmp/one-step.txt"
cfg_header() { # cfg_header <json for verification> [env...]: the header and the note of the check in $repo
  printf '{ "verification": { "check": "true"%s } }\n' "$1" > "$repo/.claude/nightmill.json"
  set +e
  out=$(NIGHTMILL_CHECK_STEPS="$tmp/one-step.txt" bash "$repo/tests/check.sh" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  [ "$rc" = 0 ] || fail "config ($1): exit $rc: $out $err"
}
NOTE='check: verification.checkJobs must be a whole number from 1 to 16; using 4'
cfg_header ', "checkJobs": 2'
[ "$(head -n 1 <<<"$out")" = "$(expect_header 2 'verification.checkJobs 2')" ] || fail "config 2: the header: $out"
cfg_header ', "checkJobs": 99'
[ "$(head -n 1 <<<"$out")" = "$(expect_header 4 'default 4')" ] || fail "config 99: the header: $out"
grep -qxF "$NOTE" <<<"$err" || fail "config 99: no note: $err"
cfg_header ', "checkJobs": "x"'
[ "$(head -n 1 <<<"$out")" = "$(expect_header 4 'default 4')" ] || fail "config x: the header: $out"
grep -qxF "$NOTE" <<<"$err" || fail "config x: no note: $err"
cfg_header ''
[ "$(head -n 1 <<<"$out")" = "$(expect_header 4 'default 4')" ] || fail "config none: the header: $out"
if grep -qF "$NOTE" <<<"$err"; then fail "config none: a note for a missing key: $err"; fi
printf '{ "verification": { "check": "true", "checkJobs": 2 } }\n' > "$repo/.claude/nightmill.json"
out=$(UPDATE_PANEL_FIXTURES=1 NIGHTMILL_CHECK_STEPS="$tmp/one-step.txt" bash "$repo/tests/check.sh" --jobs 3 2>/dev/null) || fail "config UPDATE: exit $?"
[ "$(head -n 1 <<<"$out")" = "check: full, 1 at a time (UPDATE_PANEL_FIXTURES is set)" ] || fail "config UPDATE: the header: $out"

echo "== verification.platform is not read"
# verification.platform (iteration 56; iteration 65; not read since iteration 68): whatever the key holds, nothing is
# skipped for it, nothing is printed for it, and every step runs. Three fixture steps l (lint), b (bash), c (claude),
# each appending its name to one log; a fixture line of kind ps is an unknown kind.
plog="$tmp/platform.log"
{
  printf 'l\techo l >> "%s"\tlint\n' "$plog"
  printf 'b\techo b >> "%s"\tbash\n' "$plog"
  printf 'c\techo c >> "%s"\tclaude\n' "$plog"
} > "$tmp/plat.txt"
plat_run() { # plat_run <platform as JSON, or - for no key>: out, err, rc of the check in $repo; the log in $plat_log
  local val=$1; shift
  if [ "$val" = - ]; then printf '{ "verification": { "check": "true" } }\n' > "$repo/.claude/nightmill.json"
  else printf '{ "verification": { "check": "true", "platform": %s } }\n' "$val" > "$repo/.claude/nightmill.json"; fi
  : > "$plog"
  set +e
  out=$(NIGHTMILL_CHECK_STEPS="$tmp/plat.txt" bash "$repo/tests/check.sh" --jobs 1 "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  plat_log=$(tr '\n' ',' < "$plog")
}
for plat in '"windows"' '"unix"' '"all"' - '"linux"' 3; do
  plat_run "$plat"
  [ "$rc" = 0 ] || fail "platform $plat: exit $rc: $out $err"
  [ "$plat_log" = "l,b,c," ] || fail "platform $plat: the steps that ran: $plat_log"
  if grep -q '^SKIPPED:' <<<"$out"; then fail "platform $plat: a SKIPPED line: $out"; fi
  [ -z "$err" ] || fail "platform $plat: standard error is not empty: $err"
  [ "$(tail -n 1 <<<"$out")" = "ALL CHECKS PASSED" ] || fail "platform $plat: the last line: $out"
done
# the kind ps is gone: a fixture line of that kind is refused, as any unknown kind is
printf 'l\techo l >> "%s"\tlint\np\techo p >> "%s"\tps\n' "$plog" "$plog" > "$tmp/plat-ps.txt"
: > "$plog"
set +e
out=$(NIGHTMILL_CHECK_STEPS="$tmp/plat-ps.txt" bash "$repo/tests/check.sh" --jobs 1 2>"$tmp/err.txt"); rc=$?
set -e
err=$(cat "$tmp/err.txt")
[ "$rc" = 2 ] || fail "kind ps: exit $rc, wanted 2: $out $err"
grep -qxF "check: $tmp/plat-ps.txt: unknown kind ps" <<<"$err" || fail "kind ps: no 'unknown kind ps' line on standard error: $err"
[ ! -s "$plog" ] || fail "kind ps: a step ran"

echo "== affected"
# --affected (iteration 59): the lint plus the steps the changed paths map to. Six fixture steps l (lint), b1 b2 (bash), p1 p2 (bash),
# c (claude), each appending its name to one log. The map (NIGHTMILL_CHECK_MAP) and the paths (NIGHTMILL_CHECK_PATHS) are fixture files.
alog="$tmp/affected.log"
aff_map="$tmp/aff.map"
printf '%s\n' 'map scripts/foo.* b1,p1' 'map templates/t.md b2' 'map tests/fixtures/p2/* p2' 'shared scripts/lib/*' 'lintonly docs/*' > "$aff_map"
mk_aff() { # mk_aff <reason of b1> <reason of p1> <tail of b1's command> [<tail of b2's command>]: the six steps in $tmp/aff-steps.txt
  {
    printf 'l\techo l >> "%s"\tlint\n' "$alog"
    printf 'b1\techo b1 >> "%s"%s\tbash\t%s\n' "$alog" "$3" "$1"
    printf 'b2\techo b2 >> "%s"%s\tbash\n' "$alog" "${4:-}"
    printf 'p1\techo p1 >> "%s"\tbash\t%s\n' "$alog" "$2"
    printf 'p2\techo p2 >> "%s"\tbash\n' "$alog"
    printf 'c\techo c >> "%s"\tclaude\n' "$alog"
  } > "$tmp/aff-steps.txt"
}
aff_cfg() { # aff_cfg: the configuration of $repo, with no platform key
  printf '{ "verification": { "check": "true" } }\n' > "$repo/.claude/nightmill.json"
}
aff_run() { # aff_run <the changed paths, one per line> <args...>: out, err, rc of tests/check.sh --affected in $repo; the log in $aff_log
  local paths=$1; shift
  printf '%s' "$paths" > "$tmp/aff.paths"
  : > "$alog"
  set +e
  out=$(NIGHTMILL_CHECK_STEPS="$tmp/aff-steps.txt" NIGHTMILL_CHECK_MAP="$aff_map" NIGHTMILL_CHECK_PATHS="$tmp/aff.paths" bash "$repo/tests/check.sh" --affected --jobs 1 "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  aff_log=$(tr '\n' ',' < "$alog")
}
aff_first() { echo "check: AFFECTED, 1 at a time (--jobs 1): $1 of 6 steps, changed paths: $2 (against NIGHTMILL_CHECK_PATHS); the full check does not run"; }
mk_aff "" "" ""
aff_cfg
# the steps the paths map to, in list order, and the lines around them
aff_run $'templates/t.md\ntests/p2\n'
[ "$rc" = 0 ] || fail "affected: exit $rc: $out $err"
[ "$aff_log" = "l,b2,p2," ] || fail "affected: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 3 2)" ] || fail "affected: the first line: $out"
has_line "$out" 'affected: templates/t.md -> b2' || fail "affected: no 'templates/t.md -> b2' line: $out"
has_line "$out" 'affected: tests/p2 -> p2' || fail "affected: no 'tests/p2 -> p2' line: $out"
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK PASSED (3 of 6 steps, changed paths: 2; the full check has not run)" ] || fail "affected: the last line: $out"
if grep -q 'ALL CHECKS PASSED' <<<"$out"; then fail "affected: printed ALL CHECKS PASSED: $out"; fi
# no changed path: the lint alone
aff_run ''
[ "$rc" = 0 ] || fail "affected, no path: exit $rc: $out $err"
[ "$aff_log" = "l," ] || fail "affected, no path: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 1 0)" ] || fail "affected, no path: the first line: $out"
# docs: the lint alone
aff_run $'docs/specs/x.md\n'
[ "$rc" = 0 ] || fail "affected, docs: exit $rc: $out $err"
[ "$aff_log" = "l," ] || fail "affected, docs: the steps that ran: $aff_log"
has_line "$out" 'affected: docs/specs/x.md -> the lint only' || fail "affected, docs: no 'the lint only' line: $out"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 1 1)" ] || fail "affected, docs: the first line: $out"
# a shared file and an unknown path: the full check
for p in 'scripts/lib/x.sh|scripts/lib/x.sh is shared by many steps' 'other/thing|other/thing is in no line of the map'; do
  aff_run "${p%%|*}"$'\n'
  [ "$rc" = 0 ] || fail "affected, ${p%%|*}: exit $rc: $out $err"
  [ "$(head -n 1 <<<"$out")" = "check: AFFECTED: ${p##*|}; running the full check" ] || fail "affected, ${p%%|*}: the first line: $out"
  [ "$(sed -n 2p <<<"$out")" = "check: full, 1 at a time (--jobs 1)" ] || fail "affected, ${p%%|*}: the second line: $out"
  [ "$aff_log" = "l,b1,b2,p1,p2,c," ] || fail "affected, ${p%%|*}: the steps that ran: $aff_log"
  [ "$(tail -n 1 <<<"$out")" = "ALL CHECKS PASSED" ] || fail "affected, ${p%%|*}: the last line: $out"
done
# what the machine cannot run is listed as skipped
mk_aff "" "no tool here" ""
aff_run $'scripts/foo.sh\n'
[ "$rc" = 0 ] || fail "affected, p1 with a reason: exit $rc: $out $err"
[ "$aff_log" = "l,b1," ] || fail "affected, p1 with a reason: the steps that ran: $aff_log"
has_line "$out" 'SKIPPED: no tool here' || fail "affected, p1 with a reason: no SKIPPED line: $out"
mk_aff "" "" ""
# a shared file with a changed script: the full check, every step
aff_run $'scripts/lib/x.sh\nscripts/foo.sh\n'
[ "$rc" = 0 ] || fail "affected, shared and script: exit $rc: $out $err"
[ "$aff_log" = "l,b1,b2,p1,p2,c," ] || fail "affected, shared and script: the steps that ran: $aff_log"
if grep -q '^SKIPPED:' <<<"$out"; then fail "affected, shared and script: a SKIPPED line: $out"; fi
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: scripts/lib/x.sh is shared by many steps; running the full check" ] || fail "affected, shared and script: the first line: $out"
# a failing step: the last line and the exit code say it was not the full check
mk_aff "" "" "; exit 1"
aff_run $'scripts/foo.sh\n'
[ "$rc" = 1 ] || fail "affected failing: exit $rc: $out"
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK FAILED: b1 (the full check has not run)" ] || fail "affected failing: the last line: $out"
if grep -q 'ALL CHECKS PASSED' <<<"$out"; then fail "affected failing: printed ALL CHECKS PASSED: $out"; fi
if grep -q '^CHECK FAILED: ' <<<"$out"; then fail "affected failing: a line starts with CHECK FAILED: $out"; fi
mk_aff "" "" ""
# the changed paths from git: committed, unstaged and untracked, against origin/main
g="$tmp/gitrepo"
mkdir -p "$g/tests" "$g/scripts" "$g/.claude" "$g/templates"
cp "$here/tests/check.sh" "$g/tests/"
cp -R "$here/scripts/lib" "$g/scripts/lib"
echo '{ "verification": { "check": "true" } }' > "$g/.claude/nightmill.json"
echo one > "$g/scripts/foo.sh"; echo one > "$g/templates/t.md"
gitg() { git -C "$g" -c user.email=t@example.com -c user.name=t "$@"; }
git init -q --bare "$tmp/origin.git"
git init -q "$g"
git -C "$g" symbolic-ref HEAD refs/heads/main
gitg add -A; gitg commit -q -m base
gitg remote add origin "$tmp/origin.git"
gitg push -q origin main
gitg checkout -q -b feature
echo two > "$g/templates/t.md"; gitg add -A; gitg commit -q -m "change a template"
echo two >> "$g/scripts/foo.sh"
mkdir -p "$g/docs"; echo new > "$g/docs/n.md"
git_aff() { # git_aff <args...>: out, err, rc of the check in $g, without NIGHTMILL_CHECK_PATHS; the log in $aff_log
  : > "$alog"
  set +e
  out=$(cd "$g" && NIGHTMILL_CHECK_STEPS="$tmp/aff-steps.txt" NIGHTMILL_CHECK_MAP="$aff_map" bash tests/check.sh --affected --jobs 1 "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  aff_log=$(tr '\n' ',' < "$alog")
}
git_aff
[ "$rc" = 0 ] || fail "affected, git: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED, 1 at a time (--jobs 1): 4 of 6 steps, changed paths: 3 (against origin/main); the full check does not run" ] || fail "affected, git: the first line: $out"
[ "$(grep '^affected:' <<<"$out" | tr '\n' '|')" = "affected: docs/n.md -> the lint only|affected: scripts/foo.sh -> b1,p1|affected: templates/t.md -> b2|" ] || fail "affected, git: the affected lines: $out"
# --within (iteration 60) with the paths from git: the steps of the list that the changed paths select
git_aff --within b1,b2
[ "$rc" = 0 ] || fail "affected within, git: exit $rc: $out $err"
[ "$aff_log" = "b1,b2," ] || fail "affected within, git: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED, 1 at a time (--jobs 1): 2 of 2 steps, changed paths: 3 (against origin/main); the full check does not run" ] || fail "affected within, git: the first line: $out"
[ "$(grep '^affected:' <<<"$out" | tr '\n' '|')" = "affected: docs/n.md -> none of the --within steps|affected: scripts/foo.sh -> b1|affected: templates/t.md -> b2|" ] || fail "affected within, git: the affected lines: $out"
# a base branch with no origin/<branch>: the paths are unknown, so the full check
echo '{ "verification": { "check": "true" }, "git": { "baseBranch": "trunk" } }' > "$g/.claude/nightmill.json"
git_aff
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: the changed paths are unknown (no merge base with origin/trunk); running the full check" ] || fail "affected, no merge base: the first line: $out $err"
# with --within the unknown paths run every step of the list, as --only would
git_aff --within b2,p2
[ "$rc" = 0 ] || fail "affected within, no merge base: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: the changed paths are unknown (no merge base with origin/trunk); running every --within step" ] || fail "affected within, no merge base: the first line: $out $err"
[ "$(sed -n 2p <<<"$out")" = "check: only b2,p2, 1 at a time (--jobs 1)" ] || fail "affected within, no merge base: the second line: $out"
[ "$aff_log" = "b2,p2," ] || fail "affected within, no merge base: the steps that ran: $aff_log"

echo "== affected: step-list additions to tests/check.sh"
# iteration 125 (#646): a changed tests/check.sh whose only change is added 'add bash' lines inside the step list selects the added steps
gs="$tmp/gitrepo-steps"
mkdir -p "$gs/tests" "$gs/scripts" "$gs/.claude"
cp "$here/tests/check.sh" "$gs/tests/"
cp -R "$here/scripts/lib" "$gs/scripts/lib"
echo '{ "verification": { "check": "true" } }' > "$gs/.claude/nightmill.json"
gits() { git -C "$gs" -c user.email=t@example.com -c user.name=t "$@"; }
git init -q --bare "$tmp/origin-steps.git"
git init -q "$gs"
git -C "$gs" symbolic-ref HEAD refs/heads/main
gits add -A; gits commit -q -m base
gits remote add origin "$tmp/origin-steps.git"
gits push -q origin main
gits checkout -q -b feature
gs_steps="$tmp/aff-steps-new.txt"
{ cat "$tmp/aff-steps.txt"; printf 'test-new.sh\techo test-new.sh >> "%s"\tbash\n' "$alog"; } > "$gs_steps"
gs_map="$tmp/aff-map-new.map"
{ cat "$aff_map"; printf '%s\n' 'shared tests/check.sh' 'map other/* test-new.sh'; } > "$gs_map"
gs_shared="check: AFFECTED: tests/check.sh is shared by many steps; running the full check"
gs_run() { # gs_run <args...>: out, err, rc of the check in $gs, paths from git; the log in $aff_log
  : > "$alog"
  set +e
  out=$(cd "$gs" && NIGHTMILL_CHECK_STEPS="$gs_steps" NIGHTMILL_CHECK_MAP="$gs_map" bash tests/check.sh --affected --jobs 1 "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  aff_log=$(tr '\n' ',' < "$alog")
}
gs_insert() { # gs_insert <line>: the line directly after 'add lint lint' in the working-tree tests/check.sh
  awk -v ins="$1" '{ print } $0 == "add lint lint" { print ins }' "$gs/tests/check.sh" > "$tmp/check-edit.sh"
  cp "$tmp/check-edit.sh" "$gs/tests/check.sh"
}
gs_restore() { gits checkout -q feature; gits reset -q --hard main; git -C "$gs" checkout -q -- tests/check.sh; }
gs_full() { # gs_full <case>: the run is the full check, every one of the seven steps
  [ "$rc" = 0 ] || fail "$1: exit $rc: $out $err"
  [ "$(head -n 1 <<<"$out")" = "$gs_shared" ] || fail "$1: the first line: $out"
  [ "$aff_log" = "l,b1,b2,p1,p2,c,test-new.sh," ] || fail "$1: the steps that ran: $aff_log"
}
# step-list addition, committed
gs_insert 'add bash test-new.sh'
gits add -A; gits commit -q -m "add a step"
gs_run
[ "$rc" = 0 ] || fail "step-list addition: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED, 1 at a time (--jobs 1): 2 of 7 steps, changed paths: 1 (against origin/main); the full check does not run" ] || fail "step-list addition: the first line: $out"
has_line "$out" 'affected: tests/check.sh -> test-new.sh' || fail "step-list addition: no 'tests/check.sh -> test-new.sh' line: $out"
[ "$aff_log" = "l,test-new.sh," ] || fail "step-list addition: the steps that ran: $aff_log"
if grep -q 'is shared by many steps' <<<"$out"; then fail "step-list addition: a shared line: $out"; fi
# step-list addition, within
gs_run --within test-new.sh,b1
[ "$rc" = 0 ] || fail "step-list addition, within: exit $rc: $out $err"
[ "$aff_log" = "test-new.sh," ] || fail "step-list addition, within: the steps that ran: $aff_log"
has_line "$out" 'affected: tests/check.sh -> test-new.sh' || fail "step-list addition, within: no 'tests/check.sh -> test-new.sh' line: $out"
# step-list addition, uncommitted
gs_restore
gs_insert 'add bash test-new.sh'
gs_run
[ "$rc" = 0 ] || fail "step-list addition, uncommitted: exit $rc: $out $err"
[ "$aff_log" = "l,test-new.sh," ] || fail "step-list addition, uncommitted: the steps that ran: $aff_log"
has_line "$out" 'affected: tests/check.sh -> test-new.sh' || fail "step-list addition, uncommitted: no 'tests/check.sh -> test-new.sh' line: $out"
if grep -q 'is shared by many steps' <<<"$out"; then fail "step-list addition, uncommitted: a shared line: $out"; fi
# a change outside the step list: shared
gs_restore
gs_insert 'add bash test-new.sh'
gits add -A; gits commit -q -m "add a step"
echo '# a comment' >> "$gs/tests/check.sh"
gs_run
gs_full "change outside the step list"
# a removed step line: shared
gs_restore
grep -vxF 'add bash smoke-check.sh alone' "$gs/tests/check.sh" > "$tmp/check-edit.sh" || true
cp "$tmp/check-edit.sh" "$gs/tests/check.sh"
gs_run
gs_full "removed step line"
# another line inside the list: shared
gs_restore
gs_insert '# x'
gs_run
gs_full "other line inside the list"
# an added step that is no step of the list: shared
gs_restore
gs_insert 'add bash test-none.sh'
gs_run
gs_full "unknown step"
# a valid step line outside the markers (after '# steps: end', before '# steps: begin'): shared
for gs_where in "after:# steps: end" "before:# steps: begin"; do
  gs_restore
  awk -v ins='add bash test-new.sh' -v pos="${gs_where%%:*}" -v mark="${gs_where#*:}" '
    $0 == mark && pos == "before" { print ins } { print } $0 == mark && pos == "after" { print ins }' "$gs/tests/check.sh" > "$tmp/check-edit.sh"
  cp "$tmp/check-edit.sh" "$gs/tests/check.sh"
  gs_run
  gs_full "valid step line ${gs_where%%:*} the markers"
done
gs_restore
# the paths from a file: git is not called, so tests/check.sh stays shared
printf '%s' $'tests/check.sh\n' > "$tmp/aff.paths"
: > "$alog"
set +e
out=$(NIGHTMILL_CHECK_STEPS="$gs_steps" NIGHTMILL_CHECK_MAP="$gs_map" NIGHTMILL_CHECK_PATHS="$tmp/aff.paths" bash "$repo/tests/check.sh" --affected --jobs 1 2>"$tmp/err.txt"); rc=$?
set -e
err=$(cat "$tmp/err.txt")
[ "$rc" = 0 ] || fail "paths file: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "$gs_shared" ] || fail "paths file: the first line: $out"

# --within (iteration 60): the steps of the list that the changed paths select; the lint only when the list names it
# a changed script and a changed doc against two bash steps: the script's step of the list, no lint
aff_run $'scripts/foo.sh\ndocs/a.md\n' --within b1,b2
[ "$rc" = 0 ] || fail "within: exit $rc: $out $err"
[ "$aff_log" = "b1," ] || fail "within: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 1 2 | sed 's/ of 6 steps/ of 2 steps/')" ] || fail "within: the first line: $out"
[ "$(grep '^affected:' <<<"$out" | tr '\n' '|')" = "affected: docs/a.md -> none of the --within steps|affected: scripts/foo.sh -> b1|" ] || fail "within: the affected lines: $out"
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK PASSED (1 of 2 steps, changed paths: 2; the full check has not run)" ] || fail "within: the last line: $out"
if grep -q 'ALL CHECKS PASSED' <<<"$out"; then fail "within: printed ALL CHECKS PASSED: $out"; fi
# a docs-only change: no step of a test list runs, and the run passes
aff_run $'docs/a.md\n' --within b1,p1
[ "$rc" = 0 ] || fail "within, docs only: exit $rc: $out $err"
[ -z "$aff_log" ] || fail "within, docs only: a step ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED, 1 at a time (--jobs 1): 0 of 2 steps, changed paths: 1 (against NIGHTMILL_CHECK_PATHS); the full check does not run" ] || fail "within, docs only: the first line: $out"
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK PASSED (0 of 2 steps, changed paths: 1; the full check has not run)" ] || fail "within, docs only: the last line: $out"
# the lint runs only when the list names it
aff_run $'docs/a.md\n' --within l,b1
[ "$rc" = 0 ] || fail "within, docs and the lint: exit $rc: $out $err"
[ "$aff_log" = "l," ] || fail "within, docs and the lint: the steps that ran: $aff_log"
# a shared path: every step of the list runs, as --only
aff_run $'scripts/lib/x.sh\n' --within b2,p2
[ "$rc" = 0 ] || fail "within, shared: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: scripts/lib/x.sh is shared by many steps; running every --within step" ] || fail "within, shared: the first line: $out"
[ "$(sed -n 2p <<<"$out")" = "check: only b2,p2, 1 at a time (--jobs 1)" ] || fail "within, shared: the second line: $out"
[ "$aff_log" = "b2,p2," ] || fail "within, shared: the steps that ran: $aff_log"
[ "$(tail -n 1 <<<"$out")" = "SELECTED CHECKS PASSED (2 of 6 steps; the full check has not run)" ] || fail "within, shared: the last line: $out"
# a path in no line of the map: every step of the list runs
aff_run $'other/thing\n' --within b1,b2
[ "$rc" = 0 ] || fail "within, unknown path: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: other/thing is in no line of the map; running every --within step" ] || fail "within, unknown path: the first line: $out"
[ "$aff_log" = "b1,b2," ] || fail "within, unknown path: the steps that ran: $aff_log"
# a failing step of the fallback: the verdict is the one of --only
mk_aff "" "" "" "; exit 1"
aff_run $'scripts/lib/x.sh\n' --within b2,p2
[ "$rc" = 1 ] || fail "within, shared and failing: exit $rc: $out"
[ "$(tail -n 1 <<<"$out")" = "SELECTED CHECKS FAILED: b2 (the full check has not run)" ] || fail "within, shared and failing: the last line: $out"
mk_aff "" "" ""
# the summary: which steps ran, which were left out, and why
sumf="$tmp/aff-summary.md"
line_no() { grep -nxF -- "$1" "$sumf" | head -n 1 | cut -d: -f1; }
rm -f "$sumf"
aff_run $'scripts/foo.sh\ndocs/a.md\n' --within b1,b2 --summary "$sumf"
[ "$rc" = 0 ] || fail "within summary: exit $rc: $out $err"
[ -f "$sumf" ] || fail "within summary: no summary file was written"
w_wall=$(grep -n '^Wall time: ' "$sumf" | head -n 1 | cut -d: -f1)
w_sel=$(line_no 'Selection: --affected against NIGHTMILL_CHECK_PATHS: 1 of 2 steps ran, 1 left out (no changed path selects them).')
w_head=$(line_no '| Changed path | Selects |')
w_r1=$(line_no '| `docs/a.md` | none of the --within steps |')
w_r2=$(line_no '| `scripts/foo.sh` | b1 |')
w_ran=$(line_no 'Ran: `b1`')
w_left=$(line_no 'Left out: `b2`')
w_slow=$(line_no '| Slowest step | Time |')
for v in "$w_wall" "$w_sel" "$w_head" "$w_r1" "$w_r2" "$w_ran" "$w_left" "$w_slow"; do
  [ -n "$v" ] || fail "within summary: a line is missing from the summary: $(cat "$sumf")"
done
[ "$w_wall" -lt "$w_sel" ] && [ "$w_sel" -lt "$w_head" ] && [ "$w_head" -lt "$w_r1" ] && [ "$w_r1" -lt "$w_r2" ] &&
  [ "$w_r2" -lt "$w_ran" ] && [ "$w_ran" -lt "$w_left" ] && [ "$w_left" -lt "$w_slow" ] ||
  fail "within summary: the lines are not in the order wall time, selection, table in path order, ran, left out, slowest steps: $(cat "$sumf")"
# the fallback says why every step of the list ran
rm -f "$sumf"
aff_run $'scripts/lib/x.sh\n' --within b2,p2 --summary "$sumf"
[ "$rc" = 0 ] || fail "within summary, fallback: exit $rc: $out $err"
grep -qxF 'Selection: --affected ran every --within step: scripts/lib/x.sh is shared by many steps.' "$sumf" || fail "within summary, fallback: no Selection line: $(cat "$sumf")"
# more than fifty changed paths: fifty rows, then the count of the rest
many=""; for ((q = 1; q <= 51; q++)); do many="$many$(printf 'docs/p%02d.md' "$q")"$'\n'; done
rm -f "$sumf"
aff_run "$many" --within b1,b2 --summary "$sumf"
[ "$rc" = 0 ] || fail "within summary, 51 paths: exit $rc: $out $err"
[ "$(grep -c '^| `docs/p' "$sumf")" = 50 ] || fail "within summary, 51 paths: not 50 rows: $(cat "$sumf")"
grep -qxF 'And 1 more changed paths (the log lists every one).' "$sumf" || fail "within summary, 51 paths: no 'And 1 more' line: $(cat "$sumf")"
if grep -qF 'docs/p51.md' "$sumf"; then fail "within summary, 51 paths: the 51st path has a row: $(cat "$sumf")"; fi
[ "$(grep -c '^affected: ' <<<"$out")" = 51 ] || fail "within summary, 51 paths: the log does not list every path: $out"
# without --within the section is the one of --affected alone: the wall time, and no selection lines
for p in $'scripts/foo.sh\ndocs/a.md\n' $'scripts/lib/x.sh\n'; do
  rm -f "$sumf"
  aff_run "$p" --summary "$sumf"
  [ "$rc" = 0 ] || fail "plain affected summary (${p%%$'\n'*}): exit $rc: $out $err"
  grep -q '^Wall time: ' "$sumf" || fail "plain affected summary (${p%%$'\n'*}): no Wall time line: $(cat "$sumf")"
  if grep -qE '^(Selection:|\| Changed path|Ran:|Left out:)' "$sumf"; then fail "plain affected summary (${p%%$'\n'*}): a selection line without --within: $(cat "$sumf")"; fi
done

# slow steps (iteration 62): the sixth field of a fixture line is slow or empty. A selective --affected run, with or without
# --within, leaves a slow step out and lists it; the full check, --only and the fallbacks run it as any step
mk_aff_slow() { # mk_aff_slow <reason of p1>: the six steps of mk_aff, p1 with the sixth field slow
  {
    printf 'l\techo l >> "%s"\tlint\n' "$alog"
    printf 'b1\techo b1 >> "%s"\tbash\n' "$alog"
    printf 'b2\techo b2 >> "%s"\tbash\n' "$alog"
    printf 'p1\techo p1 >> "%s"\tbash\t%s\t\tslow\n' "$alog" "$1"
    printf 'p2\techo p2 >> "%s"\tbash\n' "$alog"
    printf 'c\techo c >> "%s"\tclaude\n' "$alog"
  } > "$tmp/aff-steps.txt"
}
SLOW_LEFT='LEFT OUT: p1 (a slow step; the full check and CI on the base branch run it)'
times_names() { printf '%s\n' "$1" | awk '/^Times:$/ { p = 1 } p && NF { print $1 } /^  total / { p = 0 }'; }
mk_aff_slow ""
aff_run $'scripts/foo.sh\n'
[ "$rc" = 0 ] || fail "slow, affected: exit $rc: $out $err"
[ "$aff_log" = "l,b1," ] || fail "slow, affected: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 2 1)" ] || fail "slow, affected: the first line: $out"
has_line "$out" 'affected: scripts/foo.sh -> b1,p1' || fail "slow, affected: no 'scripts/foo.sh -> b1,p1' line: $out"
has_line "$out" "$SLOW_LEFT" || fail "slow, affected: no LEFT OUT line for p1: $out"
if has_line "$out" '== p1'; then fail "slow, affected: a section for the slow step p1: $out"; fi
if grep -qx p1 <<<"$(times_names "$out")"; then fail "slow, affected: p1 is in the Times block: $out"; fi
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK PASSED (2 of 6 steps, changed paths: 1; the full check has not run)" ] || fail "slow, affected: the last line: $out"
# a slow step that cannot run here is listed as left out, not as skipped
mk_aff_slow "no tool here"
aff_run $'scripts/foo.sh\n'
[ "$rc" = 0 ] || fail "slow, affected, with a reason: exit $rc: $out $err"
has_line "$out" "$SLOW_LEFT" || fail "slow, affected, with a reason: no LEFT OUT line for p1: $out"
if has_line "$out" 'SKIPPED: no tool here'; then fail "slow, affected, with a reason: a SKIPPED line for the slow step: $out"; fi
mk_aff_slow ""
# --within: the slow step of the list is left out, and the summary says so
rm -f "$sumf"
aff_run $'scripts/foo.sh\n' --within b1,p1 --summary "$sumf"
[ "$rc" = 0 ] || fail "slow, within: exit $rc: $out $err"
[ "$aff_log" = "b1," ] || fail "slow, within: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 1 1 | sed 's/ of 6 steps/ of 2 steps/')" ] || fail "slow, within: the first line: $out"
has_line "$out" "$SLOW_LEFT" || fail "slow, within: no LEFT OUT line for p1: $out"
[ -f "$sumf" ] || fail "slow, within: no summary file was written"
grep -qxF 'Selection: --affected against NIGHTMILL_CHECK_PATHS: 1 of 2 steps ran, 1 left out (1 slow, 0 selected by no changed path).' "$sumf" || fail "slow, within: no Selection line: $(cat "$sumf")"
grep -qxF 'Slow steps left out: `p1` (a push to the base branch runs them).' "$sumf" || fail "slow, within: no 'Slow steps left out' line: $(cat "$sumf")"
# the places that still run a slow step
aff_plain() { # aff_plain <args...>: out, err, rc of the check in $repo without --affected, on the six steps; the log in $aff_log
  : > "$alog"
  set +e
  out=$(NIGHTMILL_CHECK_STEPS="$tmp/aff-steps.txt" NIGHTMILL_CHECK_MAP="$aff_map" bash "$repo/tests/check.sh" --jobs 1 "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  aff_log=$(tr '\n' ',' < "$alog")
}
aff_plain --only p1
[ "$rc" = 0 ] || fail "slow, only: exit $rc: $out $err"
[ "$aff_log" = "p1," ] || fail "slow, only: the steps that ran: $aff_log"
if grep -q '^LEFT OUT:' <<<"$out"; then fail "slow, only: a LEFT OUT line: $out"; fi
aff_plain
[ "$rc" = 0 ] || fail "slow, full check: exit $rc: $out $err"
[ "$aff_log" = "l,b1,b2,p1,p2,c," ] || fail "slow, full check: the steps that ran: $aff_log"
if grep -q '^LEFT OUT:' <<<"$out"; then fail "slow, full check: a LEFT OUT line: $out"; fi
[ "$(tail -n 1 <<<"$out")" = "ALL CHECKS PASSED" ] || fail "slow, full check: the last line: $out"
aff_run $'scripts/lib/x.sh\n'
[ "$rc" = 0 ] || fail "slow, fallback: exit $rc: $out $err"
[ "$aff_log" = "l,b1,b2,p1,p2,c," ] || fail "slow, fallback: the steps that ran: $aff_log"
if grep -q '^LEFT OUT:' <<<"$out"; then fail "slow, fallback: a LEFT OUT line: $out"; fi
aff_run $'scripts/lib/x.sh\n' --within b2,p1
[ "$rc" = 0 ] || fail "slow, within fallback: exit $rc: $out $err"
[ "$aff_log" = "b2,p1," ] || fail "slow, within fallback: the steps that ran: $aff_log"
case "$(sed -n 2p <<<"$out")" in "check: only b2,p1, "*) ;; *) fail "slow, within fallback: the second line: $out" ;; esac
if grep -q '^LEFT OUT:' <<<"$out"; then fail "slow, within fallback: a LEFT OUT line: $out"; fi
# the sixth field is slow or empty
printf 'l\techo l >> "%s"\tlint\n' "$alog" > "$tmp/slow-bad.txt"
printf 'p1\techo p1 >> "%s"\tbash\t\t\tfast\n' "$alog" >> "$tmp/slow-bad.txt"
: > "$alog"
run_check "$tmp/slow-bad.txt" --jobs 1
[ "$rc" = 2 ] || fail "slow, bad sixth field: exit $rc, wanted 2: $out"
grep -qxF "check: $tmp/slow-bad.txt: the sixth field is slow or empty, not fast" <<<"$err" || fail "slow, bad sixth field: no 'the sixth field is slow or empty, not fast' line: $err"
[ ! -s "$alog" ] || fail "slow, bad sixth field: a step ran: $(cat "$alog")"
mk_aff "" "" ""

# a step that no map line names (iteration 75): it runs in every selective run that has a changed path, so a new test needs no map line
echo "== affected: a step no map line names"
aff_map_kept="$aff_map"
aff_map="$tmp/aff-unnamed.map"
printf '%s\n' 'map scripts/foo.* b1,p1' 'map templates/t.md b2' 'shared scripts/lib/*' 'lintonly docs/*' > "$aff_map"
aff_run $'scripts/foo.sh\n'
[ "$rc" = 0 ] || fail "unnamed, script: exit $rc: $out $err"
[ "$aff_log" = "l,b1,p1,p2," ] || fail "unnamed, script: the steps that ran: $aff_log"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 4 1)" ] || fail "unnamed, script: the first line: $out"
has_line "$out" 'affected: scripts/foo.sh -> b1,p1,p2' || fail "unnamed, script: no 'scripts/foo.sh -> b1,p1,p2' line: $out"
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK PASSED (4 of 6 steps, changed paths: 1; the full check has not run)" ] || fail "unnamed, script: the last line: $out"
aff_run $'docs/specs/x.md\n'
[ "$rc" = 0 ] || fail "unnamed, docs: exit $rc: $out $err"
[ "$aff_log" = "l,p2," ] || fail "unnamed, docs: the steps that ran: $aff_log"
has_line "$out" 'affected: docs/specs/x.md -> p2' || fail "unnamed, docs: no 'docs/specs/x.md -> p2' line: $out"
aff_run $'tests/p2\n'
[ "$rc" = 0 ] || fail "unnamed, own path: exit $rc: $out $err"
[ "$aff_log" = "l,p2," ] || fail "unnamed, own path: the steps that ran: $aff_log"
# a path in no line of the map still makes the run the full check: the default does not hide an unknown path
aff_run $'other/thing\n'
[ "$rc" = 0 ] || fail "unnamed, unknown path: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: other/thing is in no line of the map; running the full check" ] || fail "unnamed, unknown path: the first line: $out"
[ "$aff_log" = "l,b1,b2,p1,p2,c," ] || fail "unnamed, unknown path: the steps that ran: $aff_log"
aff_run $'scripts/lib/x.sh\n'
[ "$rc" = 0 ] || fail "unnamed, shared: exit $rc: $out $err"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: scripts/lib/x.sh is shared by many steps; running the full check" ] || fail "unnamed, shared: the first line: $out"
[ "$aff_log" = "l,b1,b2,p1,p2,c," ] || fail "unnamed, shared: the steps that ran: $aff_log"
aff_run ''
[ "$rc" = 0 ] || fail "unnamed, no path: exit $rc: $out $err"
[ "$aff_log" = "l," ] || fail "unnamed, no path: the steps that ran: $aff_log"
# --within narrows the unnamed step as any other
aff_run $'scripts/foo.sh\n' --within b1,b2
[ "$rc" = 0 ] || fail "unnamed, within b1,b2: exit $rc: $out $err"
[ "$aff_log" = "b1," ] || fail "unnamed, within b1,b2: the steps that ran: $aff_log"
aff_run $'scripts/foo.sh\n' --within b1,p2
[ "$rc" = 0 ] || fail "unnamed, within b1,p2: exit $rc: $out $err"
[ "$aff_log" = "b1,p2," ] || fail "unnamed, within b1,p2: the steps that ran: $aff_log"
has_line "$out" 'affected: scripts/foo.sh -> b1,p2' || fail "unnamed, within b1,p2: no 'scripts/foo.sh -> b1,p2' line: $out"
# a slow step that no line names is left out of a selective run
printf '%s\n' 'map templates/t.md b2' 'lintonly docs/*' > "$aff_map"
mk_aff_slow ""
aff_run $'templates/t.md\n'
[ "$rc" = 0 ] || fail "unnamed, slow: exit $rc: $out $err"
[ "$aff_log" = "l,b1,b2,p2," ] || fail "unnamed, slow: the steps that ran: $aff_log"
has_line "$out" "$SLOW_LEFT" || fail "unnamed, slow: no LEFT OUT line for p1: $out"
mk_aff "" "" ""
# the superset: naming p2 never adds a run of it, only removes some; the rest of the run stays the same
printf '%s\n' 'map scripts/foo.* b1,p1' 'map templates/t.md b2' 'shared scripts/lib/*' 'lintonly docs/*' > "$tmp/aff-b.map"
printf '%s\n' 'map scripts/foo.* b1,p1' 'map templates/t.md b2' 'map tests/fixtures/p2/* p2' 'shared scripts/lib/*' 'lintonly docs/*' > "$tmp/aff-a.map"
for set in 'scripts/foo.sh' 'templates/t.md' 'docs/specs/x.md' 'tests/p2' 'tests/fixtures/p2/a' 'other/thing' 'scripts/lib/x.sh' 'scripts/foo.sh docs/a.md' ''; do
  paths=''
  if [ -n "$set" ]; then read -ra set_paths <<<"$set"; paths=$(printf '%s\n' "${set_paths[@]}"); fi
  aff_map="$tmp/aff-a.map"; aff_run "$paths"; named_log=$aff_log; named_first=$(head -n 1 <<<"$out")
  aff_map="$tmp/aff-b.map"; aff_run "$paths"; unnamed_log=$aff_log; unnamed_first=$(head -n 1 <<<"$out")
  for st in l b1 b2 p1 p2 c; do
    case ",$named_log" in *",$st,"*) case ",$unnamed_log" in *",$st,"*) ;; *) fail "unnamed, superset ($set): $st ran with p2 named and not without: $named_log / $unnamed_log" ;; esac ;; esac
  done
  if [ "$set" != 'tests/fixtures/p2/a' ]; then
    [ "${named_log//p2,/}" = "${unnamed_log//p2,/}" ] || fail "unnamed, superset ($set): the runs differ beyond p2: $named_log / $unnamed_log"
    case "$named_first|$unnamed_first" in
      "check: AFFECTED, "*"|check: AFFECTED, "*) ;;
      "check: AFFECTED, "*"|"* | *"|check: AFFECTED, "*) fail "unnamed, superset ($set): one run is selective, the other is not: $named_first / $unnamed_first" ;;
      *) [ "$named_first" = "$unnamed_first" ] || fail "unnamed, superset ($set): the first lines differ: $named_first / $unnamed_first" ;;
    esac
  fi
done
aff_map="$aff_map_kept"

# the usage errors
usage_case --affected --quick
usage_case --affected --only b
usage_case --affected --affected
usage_case --within b
usage_case --quick --within b
usage_case --only b --within b
usage_case --affected --within b --within c
usage_case --affected --within ''
usage_case --affected --within
usage_case --affected --within nope
grep -qxF 'check: no step named nope' <<<"$err" || fail "usage: no 'no step named nope' line for --within: $err"

echo "== groups"
# iteration 70: @with-jq, @without-jq and @gitbash-<k> are expanded by the check from the CI marks of the step list (the
# seventh field of a fixture line: a subset of jq nogitbash alone). Seven steps: a (lint), b (jq), c (alone), d (no mark),
# e (nogitbash), f (alone), g (no mark); each appends its name to one log.
glog="$tmp/groups.log"
mk_groups() { # mk_groups <file> <marks of b> <marks of c> <marks of e>: the seven steps
  {
    printf 'a\techo a >> "%s"\tlint\n' "$glog"
    printf 'b\techo b >> "%s"\tbash\t\t\t\t%s\n' "$glog" "$2"
    printf 'c\techo c >> "%s"\tbash\t\t\t\t%s\n' "$glog" "$3"
    printf 'd\techo d >> "%s"\tbash\n' "$glog"
    printf 'e\techo e >> "%s"\tbash\t\t\t\t%s\n' "$glog" "$4"
    printf 'f\techo f >> "%s"\tbash\t\t\t\talone\n' "$glog"
    printf 'g\techo g >> "%s"\tbash\n' "$glog"
  } > "$1"
}
grp_run() { # grp_run <steps file> <args...>: out, err, rc of the check on the fixture, one step at a time; the log in grp_log
  local f=$1; shift
  : > "$glog"
  set +e
  out=$(NIGHTMILL_CHECK_STEPS="$f" bash "$nrepo/tests/check.sh" --jobs 1 "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  grp_log=$(tr '\n' ',' < "$glog")
}
grp_ok() { # grp_ok <wanted log> <args...>: the check passes and runs exactly the wanted steps
  local want=$1; shift
  grp_run "$tmp/groups.txt" "$@"
  [ "$rc" = 0 ] || fail "groups ($*): exit $rc: $out $err"
  [ "$grp_log" = "$want" ] || fail "groups ($*): the steps that ran: [$grp_log], wanted [$want]"
}
mk_groups "$tmp/groups.txt" jq alone nogitbash
grp_ok "b," --only @with-jq
grp_ok "c,d,e,f,g," --only @without-jq
grp_ok "c," --only @gitbash-1
grp_ok "f," --only @gitbash-2
grp_ok "b,d,g," --only @gitbash-3
grp_ok "c,d," --only @gitbash-1,d
# a name given in a group and in the list counts once, and the steps run in list order
grp_ok "b,d,g," --only g,@gitbash-3,b
# the header names the expanded steps
grp_run "$tmp/groups.txt" --only @gitbash-3
case "$(head -n 1 <<<"$out")" in "check: only b,d,g, "*) ;; *) fail "groups: the header does not name the expanded steps: $out" ;; esac
# --within takes groups too, in the fallback of --affected as well
printf '%s\n' 'map x/d d' 'map x/other b,c,e,f,g' 'shared scripts/lib/*' > "$tmp/groups.map"
printf 'x/d\n' > "$tmp/groups.paths"
: > "$glog"
set +e
out=$(NIGHTMILL_CHECK_STEPS="$tmp/groups.txt" NIGHTMILL_CHECK_MAP="$tmp/groups.map" NIGHTMILL_CHECK_PATHS="$tmp/groups.paths" bash "$nrepo/tests/check.sh" --affected --within @gitbash-3 --jobs 1 2>"$tmp/err.txt"); rc=$?
set -e
err=$(cat "$tmp/err.txt")
[ "$rc" = 0 ] || fail "groups, --affected --within @gitbash-3: exit $rc: $out $err"
[ "$(tr '\n' ',' < "$glog")" = "d," ] || fail "groups, --affected --within @gitbash-3: the steps that ran: $(tr '\n' ',' < "$glog")"
# the errors: exit code 2, the message and the usage line, and no step runs
grp_err() { # grp_err <message> <args...>
  local msg=$1; shift
  grp_run "$tmp/groups.txt" "$@"
  [ "$rc" = 2 ] || fail "groups ($*): exit $rc, wanted 2: $out $err"
  grep -qxF -- "$msg" <<<"$err" || fail "groups ($*): no '$msg' line: $err"
  grep -qxF -- "$USAGE" <<<"$err" || fail "groups ($*): no usage line: $err"
  [ -z "$grp_log" ] || fail "groups ($*): a step ran: $grp_log"
}
grp_err 'check: no Git Bash part 4 (the step list makes 3)' --only @gitbash-4
grp_err 'check: no group named @nope' --only @nope
grp_err 'check: no group named @gitbash-0' --only @gitbash-0
grp_err 'check: no group named @gitbash-x' --only @gitbash-x
grp_err 'check: no Git Bash part 4 (the step list makes 3)' --affected --within @gitbash-4
# a group with no step
mk_groups "$tmp/groups-nojq.txt" "" alone nogitbash
grp_run "$tmp/groups-nojq.txt" --only @with-jq
[ "$rc" = 2 ] || fail "groups, no jq step: exit $rc, wanted 2: $out $err"
grep -qxF 'check: the group @with-jq has no step' <<<"$err" || fail "groups, no jq step: no 'the group @with-jq has no step' line: $err"
# the seventh field: a subset of jq nogitbash alone, in that order, on bash lines
badmarks() { # badmarks <name> <marks> <kind>: the fixture line of b has these marks
  {
    printf 'a\ttrue\tlint\n'
    printf 'b\ttrue\t%s\t\t\t\t%s\n' "$3" "$2"
  } > "$tmp/groups-$1.txt"
  grp_run "$tmp/groups-$1.txt" --only b
  [ "$rc" = 2 ] || fail "groups, marks '$2' on a $3 line: exit $rc, wanted 2: $out $err"
}
badmarks both "nogitbash alone" bash
badmarks order "alone jq" bash
badmarks lintmark "jq" lint
badmarks unknown "fast" bash
grep -qF 'the seventh field is a subset of jq nogitbash alone, in that order, not fast' <<<"$err" || fail "groups, unknown mark: no 'the seventh field is a subset' line: $err"
# on the real list: twelve parts
run_real() { # run_real <args...>: out, err, rc of the real tests/check.sh
  set +e
  out=$(bash "$here/tests/check.sh" "$@" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
}
run_real --only @gitbash-13
[ "$rc" = 2 ] || fail "groups, real list: --only @gitbash-13 exit $rc, wanted 2: $out $err"
grep -qxF 'check: no Git Bash part 13 (the step list makes 12)' <<<"$err" || fail "groups, real list: no 'no Git Bash part 13 (the step list makes 12)' line: $err"

echo "== jq is hidden from the bash steps that are not marked jq"
# iteration 134 (#161): the stand-in tests/fixtures/no-jq/jq comes first on the PATH of every bash step without the mark
# jq, fixture steps included; lint, claude and marked steps keep their PATH. The outer check hides jq from this script
# the same way, so its folder is taken out of the PATH before the inner check runs.
[ -x "$here/tests/fixtures/no-jq/jq" ] || fail "no-jq: tests/fixtures/no-jq/jq is not executable"
mkdir -p "$nrepo/tests/fixtures/no-jq"
cp -p "$here/tests/fixtures/no-jq/jq" "$nrepo/tests/fixtures/no-jq/jq"
NOJQ_TEXT='jq: hidden by tests/check.sh: only a step marked jq may use jq'
nojq_path=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v '/tests/fixtures/no-jq$' | tr '\n' ':')
nojq_path=${nojq_path%:}
{
  printf 'u\tjq -n 1 2>&1; echo "jq exit $?"\tbash\n'
  printf 'm\techo "marked: jq at $(command -v jq || echo nowhere)"\tbash\t\t\t\tjq\n'
  printf 'l\techo "lint: jq at $(command -v jq || echo nowhere)"\tlint\n'
  printf 'c\techo "claude: jq at $(command -v jq || echo nowhere)"\tclaude\n'
} > "$tmp/nojq.txt"
for nj in 1 2; do
  set +e
  out=$(PATH="$nojq_path" NIGHTMILL_CHECK_STEPS="$tmp/nojq.txt" bash "$nrepo/tests/check.sh" --jobs "$nj" 2>"$tmp/err.txt"); rc=$?
  set -e
  err=$(cat "$tmp/err.txt")
  [ "$rc" = 0 ] || fail "no-jq, --jobs $nj: exit $rc: $out $err"
  has_line "$out" 'jq exit 127' || fail "no-jq, --jobs $nj: jq in a step without a mark did not exit 127: $out"
  has_line "$out" "$NOJQ_TEXT" || fail "no-jq, --jobs $nj: no '$NOJQ_TEXT' line: $out"
  for who in marked lint claude; do
    line=$(grep "^$who: jq at " <<<"$out" || true)
    [ -n "$line" ] || fail "no-jq, --jobs $nj: the $who step printed nothing: $out"
    case $line in *tests/fixtures/no-jq*) fail "no-jq, --jobs $nj: the $who step sees the stand-in: $line" ;; esac
  done
done
rm -rf "$nrepo/tests/fixtures"

echo "== two checks at once"
mkdir -p "$tmp/tmpshared"
for r in A B; do
  o=B; [ "$r" = B ] && o=A
  {
    printf 'run\techo "run %s"; touch "%s/started%s"; %s\n' "$r" "$tmp" "$r" "$(barrier "[ -f '$tmp/started$o' ]")"
    printf 'render\tbash "%s/tests/smoke-render.sh"\n' "$here"
    printf 'hook\tbash "%s/tests/smoke-hook.sh"\n' "$here"
  } > "$tmp/two$r.txt"
done
for r in A B; do
  ( TMPDIR="$tmp/tmpshared" NIGHTMILL_CHECK_STEPS="$tmp/two$r.txt" bash "$nrepo/tests/check.sh" --jobs 2 > "$tmp/out$r.txt" 2>&1; echo $? > "$tmp/rc$r.txt" ) &
done
wait
for r in A B; do
  o=B; [ "$r" = B ] && o=A
  rcr=$(cat "$tmp/rc$r.txt"); outr=$(cat "$tmp/out$r.txt")
  [ "$rcr" = 0 ] || fail "two checks: run $r exit $rcr: $outr"
  has_line "$outr" 'ALL CHECKS PASSED' || fail "two checks: run $r did not pass: $outr"
  has_line "$outr" "run $r" || fail "two checks: run $r lacks its own line: $outr"
  if grep -qxF "run $o" <<<"$outr"; then fail "two checks: run $r holds the line of run $o: $outr"; fi
  [ "$(printf '%s\n' "$outr" | grep -E '^-- (run|render|hook): ' | sed -E 's/^-- ([a-z]+):.*/\1/' | tr '\n' ' ')" = "run render hook " ] || fail "two checks: run $r sections not in list order: $outr"
done
[ -z "$(ls -A "$tmp/tmpshared")" ] || fail "two checks: the shared TMPDIR is not empty after both runs: $(ls -A "$tmp/tmpshared")"

echo "== summary"
# --summary <file> appends the wall time and the five slowest steps (iteration 55, decision 6). The clock is moved by the steps.
sclock="$tmp/sclock"
mk_sum() { # mk_sum: six steps a to f, each advancing the clock by 5, 30, 1, 30, 12, 7 seconds; e exits 1
  local name sec extra
  : > "$tmp/sum-steps.txt"
  for pair in a:5 b:30 c:1 d:30 e:12 f:7; do
    name=${pair%%:*}; sec=${pair##*:}; extra=""
    [ "$name" != e ] || extra="; exit 1"
    printf '%s\tc=$(cat "%s"); echo $((c+%s)) > "%s"%s\n' "$name" "$sclock" "$sec" "$sclock" "$extra" >> "$tmp/sum-steps.txt"
  done
}
mk_sum
echo 1794038400 > "$sclock"
saved_clock=$NIGHTMILL_CLOCK_FILE
export NIGHTMILL_CLOCK_FILE="$sclock"
run_check "$tmp/sum-steps.txt" --jobs 1
plain_out=$out; plain_rc=$rc
echo 1794038400 > "$sclock"
rm -f "$tmp/summary.md"
run_check "$tmp/sum-steps.txt" --jobs 1 --summary "$tmp/summary.md"
[ "$rc" = 1 ] || fail "summary: exit $rc, wanted 1 (e fails): $out"
[ "$plain_rc" = 1 ] || fail "summary: the run without --summary exited $plain_rc"
[ "$out" = "$plain_out" ] || fail "summary: the standard output differs from a run without --summary: [$out] vs [$plain_out]"
[ -f "$tmp/summary.md" ] || fail "summary: no summary file was written"
want=$(printf '%s\n' '### tests/check.sh' '' 'Wall time: 1m25s for 6 steps, 1 at a time: FAILED' '' '| Slowest step | Time |' '|---|---|' \
  '| `b` | 30s |' '| `d` | 30s |' '| `e` | 12s |' '| `f` | 7s |' '| `a` | 5s |' '')
got=$(cat "$tmp/summary.md"; printf x)
[ "$got" = "$want"$'\n\n'x ] || fail "summary: the summary file is not as wanted; got: [${got%x}] wanted: [$want]"
# the summary comes before the verdict line, and the verdict is unchanged
[ "$(tail -n 1 <<<"$out")" = "CHECK FAILED: e" ] || fail "summary: the last line: $out"
# a passing run appends a second section: the file is appended to, not replaced
printf 'x\ttrue\ny\ttrue\n' > "$tmp/sum2.txt"
rm -f "$tmp/summary2.md"
run_check "$tmp/sum2.txt" --jobs 1 --summary "$tmp/summary2.md"
[ "$rc" = 0 ] || fail "summary twice: exit $rc: $out"
run_check "$tmp/sum2.txt" --jobs 1 --summary "$tmp/summary2.md"
[ "$rc" = 0 ] || fail "summary twice: the second run exit $rc: $out"
[ "$(grep -c '^### tests/check.sh$' "$tmp/summary2.md")" = 2 ] || fail "summary twice: not two sections: $(cat "$tmp/summary2.md")"
[ "$(grep -c '^Wall time: 0s for 2 steps, 1 at a time: passed$' "$tmp/summary2.md")" = 2 ] || fail "summary twice: the wall time lines: $(cat "$tmp/summary2.md")"
# usage errors
for sargs in "--summary $tmp/s1.md --summary $tmp/s2.md" "--summary"; do
  # shellcheck disable=SC2086
  run_check "$tmp/sum2.txt" $sargs
  [ "$rc" = 2 ] || fail "summary usage ($sargs): exit $rc: $out"
  grep -qxF -- "$USAGE" <<<"$err" || fail "summary usage ($sargs): no usage line: $err"
done
run_check "$tmp/sum2.txt" --summary ""
[ "$rc" = 2 ] || fail "summary usage (empty value): exit $rc: $out"
grep -qxF -- "$USAGE" <<<"$err" || fail "summary usage (empty value): no usage line: $err"
# a file that cannot be written: the note, and the exit code of the steps
mkdir -p "$tmp/sumdir"
echo 1794038400 > "$sclock"
run_check "$tmp/sum-steps.txt" --jobs 1 --summary "$tmp/sumdir"
[ "$rc" = 1 ] || fail "summary to a directory: exit $rc, wanted 1: $out"
grep -qxF "check: cannot write the summary to $tmp/sumdir" <<<"$err" || fail "summary to a directory: no 'cannot write' line: $err"
[ "$(tail -n 1 <<<"$out")" = "CHECK FAILED: e" ] || fail "summary to a directory: the last line: $out"
export NIGHTMILL_CLOCK_FILE=$saved_clock

echo "== the slowest steps of the real list start first"
# The real step list of tests/check.sh (between '# steps: begin' and '# steps: end'): the steps measured slowest in CI
# (issue 279) carry the 'first' mark. Only these are pinned; more steps may be marked later.
real_list=$(awk '/^# steps: begin$/{on=1;next} /^# steps: end$/{on=0} on' "$here/tests/check.sh")
# the CI marks (iteration 70) follow 'first' and 'slow' on a line, so the lines are matched whole
for want in "bash smoke-slot.sh first alone" "bash test-spec-template.sh first"; do
  has_line "$real_list" "add $want" || fail "slowest steps: 'add $want' is not in the step list of tests/check.sh"
done
# the slow steps are marked in the step list itself (iteration 62, decision 4), and the step runs in no Git Bash part (iteration 70)
want="bash test-lintcopy-output.sh slow nogitbash"
has_line "$real_list" "add $want" || fail "slow steps: 'add $want' is not in the step list of tests/check.sh"

echo "== the time budget"
# Fixture steps move the fixture clock: one +12 s, two +75 s, three +40 s (total 127 s), run one at a time. The budget keys
# are written into the configuration of nrepo; NIGHTMILL_CHECK_RECORD (test only) names the file of the time record.
tb_clock() { printf '%s' "echo \$(( \$(cat '$tmp/clock') + $1 )) > '$tmp/clock'"; }
tb_steps="$tmp/tb-steps.txt"
{
  printf 'one\t%s\n' "$(tb_clock 12)"
  printf 'two\t%s\n' "$(tb_clock 75)"
  printf 'three\t%s\n' "$(tb_clock 40)"
} > "$tb_steps"
tb_fail="$tmp/tb-fail.txt"
{
  printf 'one\t%s\n' "$(tb_clock 12)"
  printf 'two\t%s; exit 1\n' "$(tb_clock 75)"
  printf 'three\t%s\n' "$(tb_clock 40)"
} > "$tb_fail"
tb_kinds="$tmp/tb-kinds.txt"
{
  printf 'one\t%s\tlint\n' "$(tb_clock 12)"
  printf 'two\t%s\tbash\n' "$(tb_clock 75)"
  printf 'three\t%s\tclaude\n' "$(tb_clock 40)"
} > "$tb_kinds"
tb_rec="$tmp/tb-record.tsv"
# tb_config <check budget json|-> <step budget json|->: the configuration of nrepo; - leaves the key out
tb_config() {
  local a="" b=""
  [ "$1" = - ] || a=", \"checkBudgetSeconds\": $1"
  [ "$2" = - ] || b=", \"stepBudgetSeconds\": $2"
  echo "{ \"verification\": { \"check\": \"true\"$a$b } }" > "$nrepo/.claude/nightmill.json"
}
# tb_run <steps-file> <args...>: out, err, rc with the clock reset and a fresh record file name
tb_run() {
  local steps=$1; shift
  echo 1794038400 > "$tmp/clock"
  rm -f "$tb_rec"
  NIGHTMILL_CHECK_RECORD="$tb_rec" run_check "$steps" "$@"
}
# tb_after_total: the line that comes directly after the total line of the Times block
tb_after_total() { printf '%s\n' "$out" | awk 'p { print; exit } /^  total / { p = 1 }'; }
tb_count() { printf '%s\n' "$out" | grep -c '^check: OVER BUDGET' || true; }

# no keys: no line and no record; both keys 0 gives the very same output
tb_config - -
tb_run "$tb_steps" --jobs 1
[ "$rc" = 0 ] || fail "budget, no keys: exit $rc: $out"
[ "$(tb_count)" = 0 ] || fail "budget, no keys: an OVER BUDGET line: $out"
[ ! -e "$tb_rec" ] || fail "budget, no keys: a record was written: $(cat "$tb_rec")"
out_nokeys=$out
tb_config 0 0
tb_run "$tb_steps" --jobs 1
[ "$out" = "$out_nokeys" ] || fail "budget, both keys 0: the output differs from the run without the keys: $out"
[ ! -e "$tb_rec" ] || fail "budget, both keys 0: a record was written: $(cat "$tb_rec")"

# the run is over: the line comes directly after the total line, and the check still passes
tb_config 120 -
tb_run "$tb_steps" --jobs 1
[ "$rc" = 0 ] || fail "budget, run over: exit $rc: $out"
[ "$(tb_after_total)" = 'check: OVER BUDGET: the check took 2m07s (budget 2m00s)' ] || fail "budget, run over: the line after the total line: [$(tb_after_total)] in: $out"
[ "$(tb_count)" = 1 ] || fail "budget, run over: not exactly one OVER BUDGET line: $out"
grep -qxF 'ALL CHECKS PASSED' <<<"$out" || fail "budget, run over: no ALL CHECKS PASSED: $out"
# the time record of that run: six fields, full, passed, 127 s, the slowest step, the stamp of the last clock value
[ -f "$tb_rec" ] || fail "budget, record: no record file after a full run with a budget"
[ "$(wc -l < "$tb_rec" | tr -d ' ')" = 1 ] || fail "budget, record: not one line: $(cat "$tb_rec")"
want=$(printf '2026-11-07T08:02:07Z\tfull\tpassed\t127\ttwo\t75')
[ "$(cat "$tb_rec")" = "$want" ] || fail "budget, record: got [$(cat "$tb_rec")] wanted [$want]"

# a step over its budget is named
tb_config - 60
tb_run "$tb_steps" --jobs 1
[ "$rc" = 0 ] || fail "budget, step over: exit $rc: $out"
[ "$(tb_after_total)" = 'check: OVER BUDGET: two took 1m15s (budget 1m00s)' ] || fail "budget, step over: the line: [$(tb_after_total)] in: $out"
# both budgets: one line with the check and then every step over, in list order
tb_config 120 30
tb_run "$tb_steps" --jobs 1
[ "$rc" = 0 ] || fail "budget, both: exit $rc: $out"
want='check: OVER BUDGET: the check took 2m07s (budget 2m00s); two took 1m15s (budget 30s); three took 40s (budget 30s)'
[ "$(tb_after_total)" = "$want" ] || fail "budget, both: the line: [$(tb_after_total)] in: $out"
[ "$(tb_count)" = 1 ] || fail "budget, both: not exactly one OVER BUDGET line: $out"
# a failing step: the same line, the exit code of the failure, and a record that says failed
tb_run "$tb_fail" --jobs 1
[ "$rc" = 1 ] || fail "budget, failing: exit $rc: $out"
[ "$(tb_after_total)" = "$want" ] || fail "budget, failing: the line: [$(tb_after_total)] in: $out"
grep -qxF 'CHECK FAILED: two' <<<"$out" || fail "budget, failing: no CHECK FAILED: two: $out"
want_rec=$(printf '2026-11-07T08:02:07Z\tfull\tfailed\t127\ttwo\t75')
[ "$(cat "$tb_rec" 2>/dev/null)" = "$want_rec" ] || fail "budget, failing record: got [$(cat "$tb_rec" 2>/dev/null)] wanted [$want_rec]"
# budgets above the times: no line
tb_config 200 100
tb_run "$tb_steps" --jobs 1
[ "$rc" = 0 ] || fail "budget, within: exit $rc: $out"
[ "$(tb_count)" = 0 ] || fail "budget, within: an OVER BUDGET line: $out"
# a time exactly at the budget is not over it
tb_config 127 75
tb_run "$tb_steps" --jobs 1
[ "$(tb_count)" = 0 ] || fail "budget, at the budget: an OVER BUDGET line: $out"

# the quick mode and --only name the steps only, and write no record
tb_config 30 60
tb_run "$tb_kinds" --quick --jobs 1
[ "$rc" = 0 ] || fail "budget, quick: exit $rc: $out"
[ "$(tb_after_total)" = 'check: OVER BUDGET: two took 1m15s (budget 1m00s)' ] || fail "budget, quick: the line: [$(tb_after_total)] in: $out"
[ ! -e "$tb_rec" ] || fail "budget, quick: a record was written: $(cat "$tb_rec")"
tb_run "$tb_steps" --only one,two --jobs 1
[ "$rc" = 0 ] || fail "budget, only: exit $rc: $out"
[ "$(tb_after_total)" = 'check: OVER BUDGET: two took 1m15s (budget 1m00s)' ] || fail "budget, only: the line: [$(tb_after_total)] in: $out"
[ ! -e "$tb_rec" ] || fail "budget, only: a record was written: $(cat "$tb_rec")"

# a value that is not a whole number from 0 to 86400 is no budget, with one note
for bad in '"x"' 86401; do
  tb_config "$bad" -
  tb_run "$tb_steps" --jobs 1
  [ "$rc" = 0 ] || fail "budget, bad value $bad: exit $rc: $out"
  [ "$(tb_count)" = 0 ] || fail "budget, bad value $bad: an OVER BUDGET line: $out"
  [ "$(grep -cxF 'check: verification.checkBudgetSeconds must be a whole number from 0 to 86400; no budget' <<<"$err")" = 1 ] || fail "budget, bad value $bad: the note on standard error: [$err]"
done

# with NIGHTMILL_CHECK_RECORD unset nothing is written; a record that cannot be written gives a note and changes nothing else
tb_config 120 -
echo 1794038400 > "$tmp/clock"
set +e
out=$(env -u NIGHTMILL_CHECK_RECORD NIGHTMILL_CHECK_STEPS="$tb_steps" bash "$nrepo/tests/check.sh" --jobs 1 2>"$tmp/err.txt"); rc=$?
set -e
[ "$rc" = 0 ] || fail "budget, no record variable: exit $rc: $out"
[ "$(tb_count)" = 1 ] || fail "budget, no record variable: the line is gone: $out"
[ ! -s "$tmp/err.txt" ] || fail "budget, no record variable: a note on standard error: $(cat "$tmp/err.txt")"
[ ! -e "$tb_rec" ] || fail "budget, no record variable: a record appeared"
echo 1794038400 > "$tmp/clock"
set +e
out=$(NIGHTMILL_CHECK_RECORD="$tmp/no-such-folder/record.tsv" NIGHTMILL_CHECK_STEPS="$tb_steps" bash "$nrepo/tests/check.sh" --jobs 1 2>"$tmp/err.txt"); rc=$?
set -e
[ "$rc" = 0 ] || fail "budget, unwritable record: exit $rc: $out"
grep -q '^check: the time record was not written (.' "$tmp/err.txt" || fail "budget, unwritable record: no note on standard error: $(cat "$tmp/err.txt")"
[ "$(tb_after_total)" = 'check: OVER BUDGET: the check took 2m07s (budget 2m00s)' ] || fail "budget, unwritable record: the line: $out"
echo '{ "verification": { "check": "true" } }' > "$nrepo/.claude/nightmill.json"
echo 1794038400 > "$tmp/clock"

echo "== quiet"
# --quiet (iteration 109, #536): the check's mode line, one line per failed step and its summary line; the exit code, the
# first line and the last line are those of the run without --quiet.
qsteps="$tmp/quiet-steps.txt"
{
  printf 'a\techo "out of a"\n'
  printf 'b\techo "out of b"; echo "more of b"; exit 1\n'
  printf 'c\techo "out of c"\n'
  printf 'd\texit 1\n'
  printf 's\ttrue\tbash\ts cannot run here\n'
} > "$qsteps"
qgreen="$tmp/quiet-green.txt"
{
  printf 'a\techo "out of a"\n'
  printf 'c\techo "out of c"\n'
} > "$qgreen"

echo "-- quiet: one line per failed step"
for qj in 1 4; do
  run_check "$qsteps" --jobs "$qj"
  qmode=$(head -n 1 <<<"$out")
  run_check "$qsteps" --jobs "$qj" --quiet
  [ "$rc" = 1 ] || fail "quiet, --jobs $qj: exit $rc: $out"
  qwant=$(printf '%s\n' "$qmode" '-- b: FAILED (0s)' '-- d: FAILED (0s)' 'CHECK FAILED: b d')
  [ "$out" = "$qwant" ] || fail "quiet, --jobs $qj: the output is not the mode line, one line per failed step and the summary; got: [$out] wanted: [$qwant]"
done
run_check "$qgreen" --jobs 1
qmode=$(head -n 1 <<<"$out")
run_check "$qgreen" --jobs 1 --quiet
[ "$rc" = 0 ] || fail "quiet green: exit $rc: $out"
[ "$out" = "$(printf '%s\n' "$qmode" 'ALL CHECKS PASSED')" ] || fail "quiet green: not the mode line and ALL CHECKS PASSED: [$out]"
# --affected prints no selection line
mk_aff "" "" ""
aff_run $'templates/t.md\ntests/p2\n' --quiet
[ "$rc" = 0 ] || fail "quiet affected: exit $rc: $out $err"
if grep -q '^affected: ' <<<"$out"; then fail "quiet affected: a selection line is printed: $out"; fi
[ "$(wc -l <<<"$out" | tr -d ' ')" = 2 ] || fail "quiet affected: not two lines: $out"
[ "$(head -n 1 <<<"$out")" = "$(aff_first 3 2)" ] || fail "quiet affected: the first line: $out"
[ "$(tail -n 1 <<<"$out")" = "AFFECTED CHECK PASSED (3 of 6 steps, changed paths: 2; the full check has not run)" ] || fail "quiet affected: the last line: $out"
# --summary writes the same file as without --quiet
rm -f "$tmp/qsum1.md" "$tmp/qsum2.md"
run_check "$qsteps" --jobs 1 --summary "$tmp/qsum1.md"
run_check "$qsteps" --jobs 1 --summary "$tmp/qsum2.md" --quiet
[ -s "$tmp/qsum1.md" ] && [ -s "$tmp/qsum2.md" ] || fail "quiet summary: a summary file is empty or missing"
[ "$(cat "$tmp/qsum1.md")" = "$(cat "$tmp/qsum2.md")" ] || fail "quiet summary: the --summary file differs with --quiet"
# --quiet twice is a usage error
: > "$qlog"
run_check "$qsteps" --quiet --quiet
[ "$rc" = 2 ] || fail "quiet twice: exit $rc: $out"
grep -qxF -- "$USAGE" <<<"$err" || fail "quiet twice: no new usage line on standard error: $err"
case "$USAGE" in *'[--quiet]') ;; *) fail "quiet: the USAGE of this script does not end with [--quiet]" ;; esac

echo "-- quiet: the same verdict"
qsame() { # qsame <name> <the args of both runs>: the exit code, the first and the last line of the run with --quiet are those of the run without
  local name=$1; shift
  run_check "$qsteps" "$@"
  local rc0=$rc out0=$out
  run_check "$qsteps" "$@" --quiet
  [ "$rc" = "$rc0" ] || fail "quiet same ($name): exit $rc, without --quiet $rc0: $out"
  [ "$(head -n 1 <<<"$out")" = "$(head -n 1 <<<"$out0")" ] || fail "quiet same ($name): the first line: [$(head -n 1 <<<"$out")] vs [$(head -n 1 <<<"$out0")]"
  [ "$(tail -n 1 <<<"$out")" = "$(tail -n 1 <<<"$out0")" ] || fail "quiet same ($name): the last line: [$(tail -n 1 <<<"$out")] vs [$(tail -n 1 <<<"$out0")]"
}
qsame "full failing, 1 job" --jobs 1
qsame "full failing, 4 jobs" --jobs 4
qsame "only, failing" --only b,c
qsame "only, green" --only a,c
mk_quick "true"
qq="$tmp/quick.txt"
run_check "$qq" --quick
q0rc=$rc; q0=$out
run_check "$qq" --quick --quiet
[ "$rc" = "$q0rc" ] && [ "$(head -n 1 <<<"$out")" = "$(head -n 1 <<<"$q0")" ] && [ "$(tail -n 1 <<<"$out")" = "$(tail -n 1 <<<"$q0")" ] || fail "quiet same (quick, green): [$out] vs [$q0]"
mk_quick "exit 1"
run_check "$qq" --quick
q0rc=$rc; q0=$out
run_check "$qq" --quick --quiet
[ "$rc" = 1 ] && [ "$rc" = "$q0rc" ] && [ "$(head -n 1 <<<"$out")" = "$(head -n 1 <<<"$q0")" ] && [ "$(tail -n 1 <<<"$out")" = "$(tail -n 1 <<<"$q0")" ] || fail "quiet same (quick, failing): [$out] vs [$q0]"
# a green run with every step ok
run_check "$qgreen" --jobs 4
q0rc=$rc; q0=$out
run_check "$qgreen" --jobs 4 --quiet
[ "$rc" = 0 ] && [ "$rc" = "$q0rc" ] && [ "$(tail -n 1 <<<"$out")" = "ALL CHECKS PASSED" ] && [ "$(head -n 1 <<<"$out")" = "$(head -n 1 <<<"$q0")" ] || fail "quiet same (full green): [$out] vs [$q0]"
# --affected, with a selection and with a fallback
mk_aff "" "" ""
aff_run $'templates/t.md\ntests/p2\n'
q0rc=$rc; q0=$out
aff_run $'templates/t.md\ntests/p2\n' --quiet
[ "$rc" = "$q0rc" ] && [ "$(head -n 1 <<<"$out")" = "$(head -n 1 <<<"$q0")" ] && [ "$(tail -n 1 <<<"$out")" = "$(tail -n 1 <<<"$q0")" ] || fail "quiet same (affected): [$out] vs [$q0]"
aff_run $'scripts/lib/x.sh\n'
q0rc=$rc; q0=$out
aff_run $'scripts/lib/x.sh\n' --quiet
[ "$rc" = "$q0rc" ] && [ "$(head -n 1 <<<"$out")" = "$(head -n 1 <<<"$q0")" ] && [ "$(tail -n 1 <<<"$out")" = "$(tail -n 1 <<<"$q0")" ] || fail "quiet same (affected fallback): [$out] vs [$q0]"
[ "$(head -n 1 <<<"$out")" = "check: AFFECTED: scripts/lib/x.sh is shared by many steps; running the full check" ] || fail "quiet same (affected fallback): the fallback line is not first: $out"
[ "$(sed -n 2p <<<"$out")" != "" ] && grep -q '^check: full, ' <<<"$(sed -n 2p <<<"$out")" || fail "quiet same (affected fallback): the mode line does not follow the fallback line: $out"

echo "== the lint: the check runs every smoke script"
# The section of tests/lint.sh is run alone on scratch copies of the files it reads, each broken once.
sec="$tmp/lint-section.sh"
awk '/^echo "== the check runs every smoke script"/ { p = 1 } /^echo "== text from issues is data"/ { p = 0 } p' "$here/tests/lint.sh" > "$sec"
[ -s "$sec" ] || fail "lint: tests/lint.sh has no section '== the check runs every smoke script'"
# iteration 134 (#161): the section loads JSON with lint_load, one line at the top of tests/lint.sh, outside the section
lint_load_def=$(grep '^lint_load() ' "$here/tests/lint.sh" || true)
[ -n "$lint_load_def" ] || fail "lint: tests/lint.sh has no line that starts with 'lint_load() '"
mkcopy() { # mkcopy <dir>: the files the section reads (every script in tests/, so a step that is not a smoke-* file exists)
  local d=$1
  mkdir -p "$d/tests" "$d/.github/workflows" "$d/schema" "$d/templates" "$d/scripts"
  cp "$here"/tests/*.sh "$d/tests/"
  cp "$here/.github/workflows/ci.yml" "$d/.github/workflows/"
  cp "$here/schema/nightmill.schema.json" "$d/schema/"
  cp "$here/templates/nightmill.example.json" "$d/templates/"
  cp "$here"/scripts/*.sh "$d/scripts/"
  cp -R "$here/scripts/lib" "$d/scripts/lib"
  cp "$here/README.md" "$here/CONTRIBUTING.md" "$here/CHANGELOG.md" "$d/"
  cp -R "$here/skills" "$d/skills"
  cp -R "$here/agents" "$d/agents"
}
lint_in() { # lint_in <dir>: output and exit code of the section in <dir>
  # NIGHTMILL_CI_PARTS_RULES_ONLY: the copy checks the rules of tests/test-ci-parts.sh, its cases run once in the lint (#293)
  { printf 'set -euo pipefail\ncd "%s"\nfail=0\nexport NIGHTMILL_CI_PARTS_RULES_ONLY=1\n. scripts/lib/json.sh\n%s\n' "$1" "$lint_load_def"; cat "$sec"; printf 'exit $fail\n'; } > "$tmp/run-section.sh"
  set +e; out=$(bash "$tmp/run-section.sh" 2>&1); rc=$?; set -e
}
lint_break() { # lint_break <name> <file> <sed expression> <expected text>
  local d="$tmp/lint-$1"
  mkcopy "$d"
  sed -e "$3" "$d/$2" > "$d/$2.new"; mv "$d/$2.new" "$d/$2"
  lint_in "$d"
  [ "$rc" != 0 ] || fail "lint $1: passed on a broken copy: $out"
  grep -qF -- "$4" <<<"$out" || fail "lint $1: no '$4' in: $out"
  rm -rf "$d"
}
mkcopy "$tmp/lint-ok"
lint_in "$tmp/lint-ok"
[ "$rc" = 0 ] || fail "lint: the section fails on the repository as it is: $out"
if grep -q 'FAIL' <<<"$out"; then fail "lint: FAIL on the repository as it is: $out"; fi
rm -rf "$tmp/lint-ok"
# a smoke script named only in a map line is still not a step: the step-list rule is the one check (iteration 132)
lint_break missing tests/check.sh '/^add bash smoke-load\.sh$/d' 'FAIL: tests/check.sh does not run tests/smoke-load.sh'
# iteration 132: no one-line grep for a smoke script's name anywhere in tests/check.sh is left in tests/lint.sh
n=$(grep -cE "grep -qF -?-? ?'?smoke-[a-z-]+'? tests/check.sh" "$here/tests/lint.sh" || true)
[ "$n" = 0 ] || fail "lint: tests/lint.sh still has $n one-line greps for a smoke script's name in tests/check.sh"
n=$(grep -cF "w='smoke-stages.sh'" "$here/tests/lint.sh" || true)
[ "$n" = 0 ] || fail "lint: tests/lint.sh still keeps the name smoke-stages.sh in a variable to grep tests/check.sh"
lint_break twice tests/check.sh '/^add bash smoke-hook\.sh/p' 'FAIL: tests/check.sh runs tests/smoke-hook.sh more than once'
lint_break nofile tests/check.sh 's/^# steps: end/add bash smoke-nope.sh\
# steps: end/' 'FAIL: tests/check.sh runs tests/smoke-nope.sh, which does not exist'
lint_break twopassed tests/check.sh '$a\
echo "ALL CHECKS PASSED"' 'FAIL: tests/check.sh prints ALL CHECKS PASSED in more than one place'
lint_break cidirect .github/workflows/ci.yml '$a\
\      - run: bash tests/smoke-render.sh' 'FAIL: .github/workflows/ci.yml runs tests/smoke-render.sh outside tests/check.sh'
# iteration 70: CI names groups, never a step; the bash job's two lines; the step list is in name order and carries its marks
lint_break cistepname .github/workflows/ci.yml 's/\$CHECK_SELECT @with-jq$/$CHECK_SELECT smoke-json.sh/' 'FAIL: .github/workflows/ci.yml names the step smoke-json.sh'
lint_break cistepcomment .github/workflows/ci.yml '$a\
# smoke-hook.sh' 'names the step smoke-hook.sh'
lint_break cigroups .github/workflows/ci.yml 's/@with-jq$/@X/; s/@without-jq$/@with-jq/; s/@X$/@without-jq/' 'the bash smoke job does not run tests/check.sh --summary "$GITHUB_STEP_SUMMARY" $CHECK_SELECT @with-jq, then @without-jq after it hides jq'
lint_break steporder tests/check.sh '/^add bash smoke-check\.sh alone$/d; s/^# steps: end$/add bash smoke-check.sh alone\
# steps: end/' 'the bash steps of the step list are not in name order: smoke-check.sh comes after test-worker-merge.sh'
lint_break testtwice tests/check.sh '/^add bash test-json-bom\.sh$/p' 'runs tests/test-json-bom.sh more than once'
d="$tmp/lint-testnowhere"
mkcopy "$d"
: > "$d/tests/test-zz-nowhere.sh"
lint_in "$d"
[ "$rc" != 0 ] || fail "lint testnowhere: passed on a copy with a test file that runs nowhere: $out"
grep -qF -- 'FAIL: tests/test-zz-nowhere.sh runs nowhere' <<<"$out" || fail "lint testnowhere: no 'FAIL: tests/test-zz-nowhere.sh runs nowhere' in: $out"
rm -rf "$d"
lint_break marklint tests/check.sh 's/^add lint lint$/add lint lint jq/' "the step list between '# steps: begin' and '# steps: end' is missing or malformed"
lint_break markboth tests/check.sh 's/^add bash smoke-check\.sh alone$/add bash smoke-check.sh nogitbash alone/' "the step list between '# steps: begin' and '# steps: end' is missing or malformed"
lint_break cirename .github/workflows/ci.yml 's/name: bash scripts smoke tests/name: bash scripts smoke/' 'the required job bash scripts smoke tests is missing'
lint_break cibegins .github/workflows/ci.yml 's/name: claude plugin validate (not blocking)/name: bash scripts smoke tests (1)/' "FAIL: .github/workflows/ci.yml: the job name 'bash scripts smoke tests (1)' begins with the required name 'bash scripts smoke tests'"
# CI selects the steps a pull request affects, and every required job runs on every event (iteration 60, decision 8)
lint_break cienv .github/workflows/ci.yml $'/CHECK_SELECT:/s/\'--only\'/\'--quick\'/' 'FAIL: .github/workflows/ci.yml: the env block is not exactly the line'
lint_break cipaths .github/workflows/ci.yml $'/^  pull_request:$/a\\\n\\    paths-ignore: [\'docs/**\']' "FAIL: .github/workflows/ci.yml: the 'on:' block is not exactly push to main, pull_request, the weekly schedule and workflow_dispatch"
lint_break ciif .github/workflows/ci.yml $'/^    name: Lint (generic, JSON, skills, shell)$/a\\\n\\    if: github.event_name == \'push\'' "job lint has an 'if:'"
lint_break cievalsif .github/workflows/ci.yml $'/^  evals:$/,/^  [A-Za-z]/{s/^    if: .*$/    if: github.event_name == \'pull_request\'/;}' "job evals has an 'if:'"
lint_break cidepth .github/workflows/ci.yml '/^  smoke-bash:$/,/^  smoke-gitbash-part:$/{/fetch-depth: 0/d;}' 'job smoke-bash does not check out with fetch-depth: 0'
# the lint job's three lines are pinned (iteration 88, decision 11)
lint_break wordsmissinggone .github/workflows/ci.yml '/^ *FORBIDDEN_WORDS_MISSING:/d' "FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line 'FORBIDDEN_WORDS_MISSING:"
lint_break wordsmissingtypo .github/workflows/ci.yml $'/FORBIDDEN_WORDS_MISSING:/s/\'fail\'/\'fial\'/' "FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line 'FORBIDDEN_WORDS_MISSING:"
lint_break wordscommitsgone .github/workflows/ci.yml '/^ *FORBIDDEN_WORDS_COMMITS:/d' "FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line 'FORBIDDEN_WORDS_COMMITS:"
lint_break wordscommitstypo .github/workflows/ci.yml '/FORBIDDEN_WORDS_COMMITS:/s/base\.sha/base.ref/' "FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line 'FORBIDDEN_WORDS_COMMITS:"
lint_break lintdepthgone .github/workflows/ci.yml '/^  lint:$/,/^  smoke-bash:$/{/fetch-depth: 0/d;}' "FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line 'fetch-depth: 0'"
lint_break lintdepthtypo .github/workflows/ci.yml '/^  lint:$/,/^  smoke-bash:$/{s/fetch-depth: 0/fetch-depth: 1/;}' "FAIL: .github/workflows/ci.yml: the job lint does not hold exactly once the line 'fetch-depth: 0'"
lint_break wordsoutside .github/workflows/ci.yml $'/^  smoke-bash:$/a\\\n\\          FORBIDDEN_WORDS_MISSING: warn' 'FAIL: .github/workflows/ci.yml: FORBIDDEN_WORDS_MISSING or FORBIDDEN_WORDS_COMMITS occurs outside its line in the job lint'
# verification.platform is wired in the schema, the example, the README, the init skill and the check (iteration 56, decision 10)
lint_break platformschema schema/nightmill.schema.json 's/"platform"/"platformx"/g' 'FAIL: schema: verification.platform is not a string'
lint_break platformexample templates/nightmill.example.json 's/"platform": "all"/"platform": "unix"/' 'FAIL: templates/nightmill.example.json does not mention verification.platform all'
lint_break platformreadme README.md 's/verification\.platform/verification-platform/g' 'FAIL: README.md does not mention verification.platform'
lint_break platforminit skills/init/SKILL.md 's/verification\.platform/verification-platform/g' 'FAIL: skills/init/SKILL.md does not mention verification.platform'
lint_break platformcheck tests/check.sh 's/verification\.platform/verification-platform/g' 'FAIL: tests/check.sh does not mention verification.platform'
# the map of tests/check.sh (iteration 59, decision 7; iteration 75): every script is in it, and every step the default does not place
# (iteration 75: a bash step that no line names is selected by the default, so a new test needs no map line)
d="$tmp/lint-mapnew"
mkcopy "$d"
printf '#!/usr/bin/env bash\nset -euo pipefail\nexit 0\n' > "$d/tests/test-zz-new.sh"
sed -e 's/^# steps: end$/add bash test-zz-new.sh\
# steps: end/' "$d/tests/check.sh" > "$d/tests/check.sh.new"; mv "$d/tests/check.sh.new" "$d/tests/check.sh"
lint_in "$d"
[ "$rc" = 0 ] || fail "lint mapnew: failed on a new test with its step line and no map line: $out"
if grep -q 'FAIL' <<<"$out"; then fail "lint mapnew: FAIL on a new test with its step line and no map line: $out"; fi
cmp -s "$here/tests/lint.sh" "$d/tests/lint.sh" || fail "lint mapnew: tests/lint.sh changed"
diff_out=$(diff "$here/tests/check.sh" "$d/tests/check.sh" || true)
[ "$(grep -c '^>' <<<"$diff_out")" = 1 ] || fail "lint mapnew: tests/check.sh does not differ by exactly one added line: $diff_out"
if grep -q '^<' <<<"$diff_out"; then fail "lint mapnew: a line of tests/check.sh was removed or changed: $diff_out"; fi
grep -qxF '> add bash test-zz-new.sh' <<<"$diff_out" || fail "lint mapnew: the added line is not the step line: $diff_out"
rm -rf "$d"
d="$tmp/lint-mapunnamed"
mkcopy "$d"
sed -e '/^map [^ ]* smoke-hook\.sh$/d; /^map /{s/,smoke-hook\.sh,/,/; s/,smoke-hook\.sh$//; s/ smoke-hook\.sh,/ /;}' "$d/tests/check.sh" > "$d/tests/check.sh.new"; mv "$d/tests/check.sh.new" "$d/tests/check.sh"
lint_in "$d"
[ "$rc" = 0 ] || fail "lint mapunnamed: failed on a bash step that no map line names: $out"
if grep -q 'FAIL' <<<"$out"; then fail "lint mapunnamed: FAIL on a bash step that no map line names: $out"; fi
rm -rf "$d"
# a claude step has no default: the lint asks a map line of it
lint_break mapclaude tests/check.sh '/^map /s/,claude plugin test//g' 'no path maps to the step claude plugin test'
d="$tmp/lint-mapscript"
mkcopy "$d"
: > "$d/scripts/zz-new.sh"
lint_in "$d"
[ "$rc" != 0 ] || fail "lint mapscript: passed on a broken copy: $out"
grep -qF -- 'scripts/zz-new.sh maps to no step' <<<"$out" || fail "lint mapscript: no 'scripts/zz-new.sh maps to no step' in: $out"
rm -rf "$d"
# bug #379: a directory of fixtures under tests/fixtures/ that no map line names makes --affected run the full check, so
# the lint fails on it and names the path (the repository as it is, with its map lines, passes: the case above)
d="$tmp/lint-mapfixture"
mkcopy "$d"
mkdir -p "$d/tests/fixtures/zz-new-case"
: > "$d/tests/fixtures/zz-new-case/x"
lint_in "$d"
[ "$rc" != 0 ] || fail "lint mapfixture: passed on a copy with tests/fixtures/zz-new-case/x in no line of the map: $out"
grep -E '^FAIL: .*tests/fixtures/zz-new-case' <<<"$out" >/dev/null || fail "lint mapfixture: no FAIL line naming tests/fixtures/zz-new-case in: $out"
rm -rf "$d"
lint_break mapname tests/check.sh 's/^# affects: end$/map README.md smoke-nope.sh\
# affects: end/' 'the map names smoke-nope.sh, which is not a step'
lint_break mapshared tests/check.sh '/^shared scripts\/lib\/\*$/d' 'the map does not have the line shared scripts/lib/*'
lint_break cimapci tests/check.sh '/^shared \.github\/workflows\/\*$/d' 'the map does not have the line shared .github/workflows/*'
lint_break mapskill skills/check/SKILL.md 's/check: AFFECTED/check: AFFECTEX/g' 'skills/check/SKILL.md does not mention check: AFFECTED'
# the slow mark (iteration 62, decision 8): its format, the set of slow steps, the '# Time: ' notes and the release line of the map
lint_break slowformat tests/check.sh 's/^add bash test-lintcopy-output\.sh slow nogitbash$/add bash test-lintcopy-output.sh nogitbash slow/' "the step list between '# steps: begin' and '# steps: end' is missing or malformed"
lint_break slowset tests/check.sh 's/^\(add bash test-lintcopy-output\.sh\) slow nogitbash$/\1 nogitbash/' 'the steps marked slow are not exactly the slow steps'
lint_break slownote tests/test-lintcopy-output.sh '/^# Time: /d' "tests/test-lintcopy-output.sh has no '# Time: ' note in its header"
lint_break mapplugin tests/check.sh '/^shared \.claude-plugin\/plugin\.json$/d' 'the map does not have the line shared .claude-plugin/plugin.json'

# the skills, the agents and the README name the .sh form only (#364): the section of tests/lint.sh, each rule broken once
lint_break shskill skills/status/SKILL.md 's#bash "\${CLAUDE_PLUGIN_ROOT}/scripts/status.sh"#powershell -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_PLUGIN_ROOT}/scripts/status.sh"#' 'names the PowerShell form of a script'
lint_break shflag skills/workflow/parallel.md 's/--capacity --porcelain/-Capacity -Porcelain/' 'names the PowerShell form of a script (-Capacity'
lint_break shreadme README.md 's#bash scripts/load.sh \[--porcelain\]#bash scripts/load.sh -Porcelain#' 'README.md:'
grep -qF 'names the PowerShell form of a script' <<<"$out" || fail "lint shreadme: no 'names the PowerShell form of a script' in: $out"
# the init section: init writes no PowerShell allow rule (#364)
sec="$tmp/lint-init-section.sh"
awk '/^echo "== init installs the run permissions"/ { p = 1 } /^echo "== \/next and \/fix hand the coding to a subagent"/ { p = 0 } p' "$here/tests/lint.sh" > "$sec"
[ -s "$sec" ] || fail "lint: tests/lint.sh has no section '== init installs the run permissions'"
lint_break initps skills/init/SKILL.md 's#`Bash(bash "<P>/scripts/<name>.sh" \*)`\.#&\n    `Bash(powershell -NoProfile -ExecutionPolicy Bypass -File "<P>/scripts/<name>.sh" *)`#' 'writes a PowerShell allow rule'

# event record lint (iteration 157, #735, part 2, decision 8): `bash tests/lint.sh --event-record` on a small copy of the
# repository, each way to write the record other than scripts/event.sh added once
erc() { # erc <dir>: a small copy of the files the section reads
  local d=$1
  mkdir -p "$d/tests" "$d/scripts" "$d/hooks" "$d/companion"
  cp "$here/tests/lint.sh" "$d/tests/"
  cp -R "$here/scripts/lib" "$d/scripts/lib"
  cp "$here"/scripts/*.sh "$d/scripts/"
  cp "$here"/hooks/*.sh "$d/hooks/" 2>/dev/null || true
  cp "$here"/companion/*.py "$d/companion/"
}
er_run() { # er_run <dir>: $out and $rc of the section alone
  set +e; out=$(cd "$1" && bash tests/lint.sh --event-record 2>&1); rc=$?; set -e
}
er_bad() { # er_bad <name> <file> <line...>: a copy with that file holding the lines; the lint fails and names the file and its line
  local d="$tmp/er-$1" f=$2
  erc "$d"; shift 2
  mkdir -p "$(dirname "$d/$f")"
  { case "$f" in *.py) ;; *) printf '#!/usr/bin/env bash\n' ;; esac; printf '%s\n' "$@"; } > "$d/$f"
  er_run "$d"
  [ "$rc" != 0 ] || fail "event record lint $1: passed on a copy with $f writing the record another way: $out"
  grep -qF -- "$f" <<<"$out" || fail "event record lint $1: the output does not name $f: $out"
  grep -qF 'LINT FAILED' <<<"$out" || fail "event record lint $1: no LINT FAILED in: $out"
  rm -rf "$d"
}
d="$tmp/er-ok"
erc "$d"
er_run "$d"
[ "$rc" = 0 ] || fail "event record lint: fails on the repository as it is: $out"
grep -qF 'LINT OK' <<<"$out" || fail "event record lint: no LINT OK on the repository as it is: $out"
grep -qF 'the event record is the one way to write' <<<"$out" || fail "event record lint: the section is not run by --event-record: $out"
# the forms that pass: a comment, an argument that only starts like the variable, a redirection to something else
printf '%s\n' '#!/usr/bin/env bash' '# appends to <worktrees.root>/.slots/ledger.tsv (ledger_append)' \
  'f "$ledger_s" >/dev/null 2>&1' "printf '%s\n' \"\$x\" > \"\$ct\"" > "$d/scripts/zz-ok.sh"
er_run "$d"
[ "$rc" = 0 ] || fail "event record lint: a comment, \"\$ledger_s\" >/dev/null 2>&1 and > \"\$ct\" fail: $out"
rm -rf "$d"
er_bad redirect scripts/zz-bad.sh 'root=/x' 'printf "%s\n" "$l" >> "$root/.slots/ledger.tsv"'
er_bad redirect-var scripts/zz-bad.sh 'ledger=/x/y' 'printf "%s\n" "$l" > "$ledger"'
er_bad redirect-events scripts/zz-bad.sh 'printf "%s\n" "$l" >>"$slots/events.tsv"'
er_bad append scripts/zz-bad.sh 'ledger_append "$f" take "$stamp"'
er_bad hook hooks/zz-bad.sh 'ledger_append "$f" take "$stamp"'
er_bad python companion/zz-bad.py 'import os' 'def w(f):' '    with open(os.path.join(f, "events.tsv"), "ab") as h:' '        h.write(b"x")'
# the lint names the line of the call
d="$tmp/er-line"
erc "$d"
printf '%s\n' '#!/usr/bin/env bash' 'x=1' 'ledger_append "$f" take' > "$d/scripts/zz-bad.sh"
er_run "$d"
grep -qE 'scripts/zz-bad\.sh:3' <<<"$out" || fail "event record lint: the output does not name scripts/zz-bad.sh:3: $out"
rm -rf "$d"
# scripts/event.sh itself may write the record; the tree holds no other caller of ledger_append
if grep -nE '(^|[^A-Za-z0-9_])ledger_append([^A-Za-z0-9_]|$)' "$here"/scripts/*.sh "$here"/scripts/lib/*.sh | grep -v '^[^:]*:[0-9]*:[[:space:]]*#' | grep -v 'scripts/event.sh'; then
  fail "event record lint: a script still calls or defines ledger_append"
fi

echo "smoke-check: ok"
