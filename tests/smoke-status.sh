#!/usr/bin/env bash
# tests/smoke-status.sh - status.sh against fixtures: a fake gh answers from tests/fixtures/status/<scenario>/,
# the slot markers are written from markers.txt, and the clock is fixed (NIGHTMILL_NOW = 2026-11-05T12:00:00).
# The exact output is compared with expected*.txt in the scenario folder; UPDATE_STATUS_FIXTURES=1 rewrites them
# (read the diff before committing). Needs bash and awk, no jq, no network.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-status.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# the path as the shell's cd sees it: on macOS $TMPDIR ends in a slash and BSD mktemp keeps the double slash,
# which cd (and so status.sh, which names the record by the project's path) collapses (#464)
tmp=$(cd -- "$tmp" && pwd)
S="$here/scripts/status.sh"
FIX="$here/tests/fixtures/status"
NOW=1793880000
# iteration 98 (#153): the fake gh logs every argument of each call through tests/fake-gh.sh, and the runs of scenario a
# compare that log with $FIX/a/expected-gh.txt (UPDATE_GH_CALLS_FIXTURES=1 rewrites it; read the diff before committing)
export FAKE_GH_LIB="$here/tests/fake-gh.sh"
export GH_LOG="$tmp/gh.log"
export FAKE_GH_TMP="$tmp"
# iteration 141 (#521): the dependency query is answered by tests/fixtures/deps/gh-deps.sh and logged as 'deps <n> ...'
export FAKE_DEPS="$here/tests/fixtures/deps/gh-deps.sh"
unset DEPS_FIX DEPS_MODE DEPS_BOARD DEPS_STATUS_FIELD
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"

fail() { echo "FAIL: $*" >&2; exit 1; }

# The project: one config with four slots, in a throwaway repository.
git init -q -b main "$tmp/work"
cd "$tmp/work"
mkdir -p .claude
cat > .claude/nightmill.json <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "labels": { "epic": "epic" },
  "git": { "baseBranch": "main", "specPrefix": "spec/" },
  "worktrees": { "root": "../wt", "slots": 4 }
}
EOF
# iteration 81 (#328): the text form runs strays.sh; every case but the leftover ones sees a machine with no process of the project
: > "$tmp/procs-empty"
export NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty"
sed '/"worktrees"/d; s/"specPrefix": "spec\/" },/"specPrefix": "spec\/" }/' .claude/nightmill.json > "$tmp/no-slots.json"
cp .claude/nightmill.json "$tmp/with-slots.json"
mkdir "$tmp/plain" && git init -q -b main "$tmp/plain"

# A fake gh: it answers from $GH_FIX, logs every call to $GH_LOG, fails when GH_FAIL is set.
mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"
case "$*" in *blockedBy*) DEPS_LOG=$GH_LOG exec bash "$FAKE_DEPS" "$@" ;; esac
fake_gh_log "$@"
if [ -n "${GH_FAIL:-}" ]; then echo "HTTP 401: bad credentials" >&2; exit 1; fi
# iteration 130 (#446): GH_RATE=<first words> makes the first call that starts with them answer with a rate-limit
# message (once; the marker file is GH_LOG.rated); GH_RATE_FIX=<file> is the answer of api rate_limit, else it fails
if [ -n "${GH_RATE:-}" ] && [ ! -e "$GH_LOG.rated" ]; then
  case "$*" in "$GH_RATE"*) : > "$GH_LOG.rated"; echo "GraphQL: API rate limit already exceeded for user ID 1." >&2; exit 1 ;; esac
fi
if [ "$1 $2" = "api rate_limit" ]; then
  if [ -n "${GH_RATE_FIX:-}" ]; then cat "$GH_RATE_FIX"; exit 0; fi
  echo "HTTP 500: boom" >&2; exit 1
fi
# iteration 100 (#387): GH_FAIL_MERGED fails only the merged listing of retro.sh
case "$*" in *"--state merged"*) if [ -n "${GH_FAIL_MERGED:-}" ]; then echo "HTTP 401: bad credentials" >&2; exit 1; fi ;; esac
case "$1 $2" in
  "project item-list") cat "$GH_FIX/items.json" ;;
  "project view") echo '{"id": "PVT_test", "number": 1}' ;;
  "pr list") cat "$GH_FIX/prs.json" ;;
  "api graphql")
    # iteration 130 (#446): GH_PAGES_DIR=<dir> answers the n-th graphql call with <dir>/page<n>.json
    if [ -n "${GH_PAGES_DIR:-}" ]; then
      pn=$(cat "$GH_LOG.pages" 2>/dev/null || echo 0); pn=$((pn + 1)); echo "$pn" > "$GH_LOG.pages"
      cat "$GH_PAGES_DIR/page$pn.json"
    else
      cat "$GH_FIX/ages.json"
    fi ;;
  *) echo "unexpected gh call: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"

# shellcheck source=../scripts/lib/json.sh
. "$here/scripts/lib/json.sh"
markers() { # markers <scenario>: set the busy slots of the scenario; a line with the four report columns (skill,
  # role, step, reported) is a seven-key marker, a line without them the three-key marker of a take
  rm -rf "$tmp/wt"; mkdir -p "$tmp/wt/.slots"
  # iteration 79 (#203): two more optional columns, issue and kind; a "-" in columns 4 to 7 is empty (read collapses
  # empty columns), so a line with a pair and no report is a take-only marker
  local n branch since skill role step reported issue kind
  while IFS=$'\t' read -r n branch since skill role step reported issue kind; do
    [ -n "$n" ] || continue
    [ "$skill" != - ] || skill=""
    if [ -n "$skill" ]; then
      json_marker_report "$n" "$branch" "$since" "$skill" "$role" "$step" "$reported" "${issue:-}" "${kind:-}" > "$tmp/wt/.slots/slot-$n.json"
    else
      json_marker "$n" "$branch" "$since" "${issue:-}" "${kind:-}" > "$tmp/wt/.slots/slot-$n.json"
    fi
    issue=""; kind=""
  done < "$FIX/$1/markers.txt"
}

# base_sync <dir> (iteration 48): slot.sh reads the config on origin/HEAD, not the working tree's file, so before a run
# origin/HEAD of the test repository is made to hold the working tree's config: a commit of that one file, with no
# remote needed (refs/remotes/origin/main and origin/HEAD are set directly). Without the file nothing changes.
base_sync() {
  local d=$1 blob tree commit
  [ -f "$d/.claude/nightmill.json" ] || return 0
  blob=$(git -C "$d" hash-object -w -- "$d/.claude/nightmill.json")
  tree=$(printf '100644 blob %s\tnightmill.json\n' "$blob" | git -C "$d" mktree)
  tree=$(printf '040000 tree %s\t.claude\n' "$tree" | git -C "$d" mktree)
  commit=$(git -C "$d" -c user.name=t -c user.email=t@example.invalid commit-tree -m base "$tree")
  git -C "$d" update-ref refs/remotes/origin/main "$commit"
  git -C "$d" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}

run_in() { # run_in <dir> <scenario> [args]: the status output, the exit code in $code
  local dir=$1 scn=$2
  shift 2
  base_sync "$dir"
  : > "$tmp/gh.log"
  set +e
  (cd "$dir" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/$scn" GH_LOG="$tmp/gh.log" NIGHTMILL_NOW=$NOW bash "$S" "$@") > "$tmp/out.txt" 2> "$tmp/err.txt"
  code=$?
  set -e
  # iteration 100 (#387): the text form ends with a retro: line (before the check time line); out-full.txt keeps it,
  # out.txt does not, so the cases of the older iterations compare the table as they always did
  cp "$tmp/out.txt" "$tmp/out-full.txt"
  grep -v '^retro: ' "$tmp/out-full.txt" > "$tmp/out.txt" || true
}

expect() { # expect <name> <expected file>: the last output equals the file
  if [ "${UPDATE_STATUS_FIXTURES:-}" = 1 ]; then cp "$tmp/out.txt" "$2"; return 0; fi
  if ! cmp -s "$2" "$tmp/out.txt"; then
    diff "$2" "$tmp/out.txt" >&2 || true
    fail "$1: the output differs from $2"
  fi
}

# SMOKE_STATUS_BAD_RECORD_ONLY (#464, tests/test-status-tmp-slash.sh): only the check-time case 'bad record', which is the
# one that depends on the scratch folder's spelling; the rest of the file does not, and a second full run costs minutes
if [ -n "${SMOKE_STATUS_BAD_RECORD_ONLY:-}" ]; then
  rec="$tmp/work/.git/nightmill-check.tsv"
  stamp=2026-11-07T08:02:07Z
  sed 's/"worktrees": {/"verification": { "checkBudgetSeconds": 120, "stepBudgetSeconds": 60 },\n  "worktrees": {/' "$tmp/with-slots.json" > "$tmp/work/.claude/nightmill.json"
  markers a
  printf '%s\tfull\tpassed\t127\ttwo\n' "$stamp" > "$rec"
  run_in "$tmp/work" a
  want="check time: the record $rec is not readable (budget 2m00s per check, 1m00s per step)"
  [ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time, bad record: want [$want] got [$(tail -n 1 "$tmp/out.txt")]"
  echo "ok: smoke-status.sh (bad record only)"
  exit 0
fi

echo "== the table (full board, two busy slots)"
markers a
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "exit code $code: $(cat "$tmp/err.txt")"
expect "table" "$FIX/a/expected.txt"
fake_gh_expect "table of a" "$FIX/a/expected-gh-text.txt" || exit 1
# the rules, one line each, so that a wrong table is named and not only different
out=$(cat "$tmp/out.txt")
first=$(printf '%s\n' "$out" | sed -n 2p)
case "$first" in " 2  Config validator against the sche...  Spec review"*) ;; *) fail "Spec review is not the first row: $first" ;; esac
case "$(printf '%s\n' "$out" | sed -n 3p)" in " 3  "*"Approved"*) ;; *) fail "Approved is not the second row" ;; esac
for needle in 'Big plan' 'Backlog one' 'Done one' 'A pull request on the board'; do
  case "$out" in *"$needle"*) fail "'$needle' must not be listed" ;; esac
done
case "$out" in *"not shown: 2 at Backlog, 1 at Done (use --all)"*) ;; *) fail "the 'not shown' line" ;; esac
case "$out" in *"[Story]"*|*"[Bug]"*) fail "a [Story] or [Bug] prefix was not removed" ;; esac
printf '%s\n' "$out" | grep '^ *5  .*stale: Review but the PR is merged$' >/dev/null || fail "Review with a merged PR is not flagged"
printf '%s\n' "$out" | grep '^ *8  .*stale: Spec but no spec PR$' >/dev/null || fail "Spec without a spec PR is not flagged"
printf '%s\n' "$out" | grep '^ *9  .*Spec  .* 40m *$' >/dev/null || fail "a fresh Spec must not be flagged: $(printf '%s\n' "$out" | grep '^ *9 ')"
printf '%s\n' "$out" | grep '^ *6  .*alex  *#34 open, ci pass' >/dev/null || fail "an assignee is not shown, or the PR column is wrong"
printf '%s\n' "$out" | grep '^ *4  .*slot 1  *#33 open, ci fail' >/dev/null || fail "a slot is not shown as the worker"
printf '%s\n' "$out" | grep '^ *14  .*#41 open, ci none' >/dev/null || fail "the open PR must win over the merged one"
printf '%s\n' "$out" | grep '^ *15  .*#42 open, ci fail' >/dev/null || fail "a failing status context is not ci fail"
printf '%s\n' "$out" | grep '^ *16  .*#43 draft' >/dev/null || fail "a draft PR"
printf '%s\n' "$out" | grep '^ *7  .*#35 open, ci pending' >/dev/null || fail "a running check is not ci pending"
printf '%s\n' "$out" | grep '^ *6  .*#34 open' >/dev/null || fail "the implementation PR must be shown at Review, not the spec PR"
printf '%s\n' "$out" | grep '^ *2  .*#31 open, ci pass' >/dev/null || fail "the spec PR must be shown at Spec review"
printf '%s\n' "$out" | grep '^ *10  .* 6d' >/dev/null || fail "an item without a status event takes its creation time"
# oldest first inside Review
order=$(printf '%s\n' "$out" | grep ' Review ' | awk '{ printf "%s ", $1 }')
[ "$order" = "7 5 14 6 17 16 15 " ] || fail "Review is not ordered oldest first: $order"

echo "== --all"
run_in "$tmp/work" a --all
[ "$code" = 0 ] || fail "--all exit code $code"
expect "--all" "$FIX/a/expected-all.txt"
case "$(cat "$tmp/out.txt")" in *"not shown"*) fail "--all must not print 'not shown'" ;; esac
grep -q 'Backlog one' "$tmp/out.txt" && grep -q 'Done one' "$tmp/out.txt" || fail "--all does not list Backlog and Done"

echo "== no slot busy: In progress and Spec flags"
markers b
run_in "$tmp/work" b
[ "$code" = 0 ] || fail "exit code $code"
expect "no busy slot" "$FIX/b/expected.txt"
grep -q '^ *20  .*stale: In progress, no PR and no busy slot$' "$tmp/out.txt" || fail "In progress with no PR and no slot is not flagged"
grep -q '^ *21  .*In progress' "$tmp/out.txt" && ! grep -q '^ *21  .*stale' "$tmp/out.txt" || fail "a fresh In progress must not be flagged"
grep -q '^ *22  .*stale: Review but the PR is closed$' "$tmp/out.txt" || fail "Review with a closed PR is not flagged"
! grep -q '^ *23  .*stale' "$tmp/out.txt" || fail "Spec with a merged spec PR must not be flagged"
grep -q '^ *26  .*stale: Spec but no spec PR$' "$tmp/out.txt" || fail "Spec with only a closed spec PR is not flagged"
! grep -q 'slots: none busy' "$tmp/out.txt" || fail "'slots: none busy' is still printed"
for n in 1 2 3 4; do grep -qx "   $n  free" "$tmp/out.txt" || fail "slot $n is not a free row that ends after free"; done
[ "$(tail -n 1 "$tmp/out.txt")" = "capacity: slots 4 (config), agents 2 (default)" ] || fail "the capacity line is not the last line"

echo "== the capacity line says when live values are in force"
printf '{\n  "slots": 3,\n  "maxAgents": 3,\n  "since": "2026-11-05T11:00:00"\n}\n' > "$tmp/wt/.slots/capacity.json"
run_in "$tmp/work" b
[ "$code" = 0 ] || fail "exit code $code: $(cat "$tmp/err.txt")"
expect "live capacity" "$FIX/b/expected-live.txt"
grep -qx 'capacity: slots 3 (live; config 4), agents 3 (live; config 2)' "$tmp/out.txt" || fail "the live capacity line"
rm -f "$tmp/wt/.slots/capacity.json"

echo "== the same without a worktrees section: no slots part"
cp "$tmp/no-slots.json" "$tmp/work/.claude/nightmill.json"
run_in "$tmp/work" b
expect "no slots configured" "$FIX/b/expected-noslots.txt"
! grep -q 'slots' "$tmp/out.txt" || fail "the slots part must be left out"
! grep -q '^capacity:' "$tmp/out.txt" || fail "no capacity line without a worktrees section"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"

echo "== busy slots and their flags"
markers c
run_in "$tmp/work" c
[ "$code" = 0 ] || fail "exit code $code"
expect "slots" "$FIX/c/expected.txt"
grep -q 'stale: busy, PR merged (slot --release 1)$' "$tmp/out.txt" || fail "a busy slot with a merged PR"
grep -q 'stale: busy, PR closed (slot --abandon 2)$' "$tmp/out.txt" || fail "a busy slot with a closed PR"
grep -q 'feat/stale .*stale: busy, no open PR$' "$tmp/out.txt" || fail "an old busy slot without a PR"
grep -q 'feat/new ' "$tmp/out.txt" && ! grep -q 'feat/new .*stale' "$tmp/out.txt" || fail "a new busy slot without a PR must not be flagged"
# the Slots section (iteration 23): every slot with its agent state, skill, step and the age of the last report
grep -qx 'slot  State  Agent    Branch       Skill             Step   Report  Since  PR          Flag' "$tmp/out.txt" || fail "the header of the Slots section"
grep -q '^   1  busy   stalled  feat/merged  next/session      done       1d ' "$tmp/out.txt" || fail "slot 1: stalled, next/session, done"
grep -q '^   2  busy   unknown  feat/closed  ?                 ?           - ' "$tmp/out.txt" || fail "slot 2: a three-key marker is unknown, ?, -"
grep -q '^   3  busy   stalled  feat/stale   next/implementer  check      2d ' "$tmp/out.txt" || fail "slot 3: stalled"
grep -qx '   4  busy   running  feat/new     fix/fixer         test       5m    10m  -' "$tmp/out.txt" || fail "slot 4: running, a Report of 5m"

echo "== an unusable stalledAfterMinutes: the same table and the slot script's note"
sed 's/"slots": 4 }/"slots": 4, "stalledAfterMinutes": 0 }/' "$tmp/with-slots.json" > "$tmp/work/.claude/nightmill.json"
grep -q '"stalledAfterMinutes": 0' "$tmp/work/.claude/nightmill.json" || fail "the config copy has no stalledAfterMinutes"
run_in "$tmp/work" c
[ "$code" = 0 ] || fail "stalledAfterMinutes 0: exit code $code"
expect "stalledAfterMinutes 0" "$FIX/c/expected.txt"
grep -qx 'slot: worktrees.stalledAfterMinutes must be a whole number of at least 1; using 30' "$tmp/err.txt" || fail "stalledAfterMinutes 0: no note on standard error: $(cat "$tmp/err.txt")"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
run_in "$tmp/work" c
[ ! -s "$tmp/err.txt" ] || fail "status printed on standard error: $(cat "$tmp/err.txt")"

echo "== porcelain"
# status.sh --porcelain (iteration 31): the cells of the text tables, tab separated, one record kind per line
no_cr_one_lf() { # no_cr_one_lf <name>: the last output holds no CR byte and ends with exactly one LF
  if LC_ALL=C grep -q "$(printf '\r')" "$tmp/out.txt"; then fail "$1: a carriage return in the porcelain output"; fi
  [ "$(tail -c 1 "$tmp/out.txt" | od -An -tx1 | tr -d ' \n')" = 0a ] || fail "$1: the porcelain output does not end with LF"
  [ "$(tail -c 2 "$tmp/out.txt" | od -An -tx1 | tr -d ' \n')" != 0a0a ] || fail "$1: the porcelain output ends with an empty line"
}
fields_ok() { # fields_ok <name>: every item line has eight fields and every slot line thirteen (iteration 79)
  awk -F '\t' '($1 == "item" && NF != 8) || ($1 == "slot" && NF != 13) { bad = 1; print "  " $0 } END { exit bad }' "$tmp/out.txt" >&2 \
    || fail "$1: a porcelain line with the wrong number of fields"
}
for scn in a b c; do
  markers "$scn"
  run_in "$tmp/work" "$scn" --porcelain
  [ "$code" = 0 ] || fail "porcelain $scn: exit code $code: $(cat "$tmp/err.txt")"
  expect "porcelain $scn" "$FIX/$scn/expected-porcelain.txt"
  if [ "$scn" = a ]; then fake_gh_expect "porcelain of a" "$FIX/a/expected-gh.txt" || exit 1; fi
  no_cr_one_lf "porcelain $scn"
  fields_ok "porcelain $scn"
done
markers a
run_in "$tmp/work" a --porcelain
grep -qxF "$(printf 'slot\t3\tfree\t\t\t\t\t\t\t\t\t\t')" "$tmp/out.txt" || fail "porcelain: a free slot is not slot, 3, free and ten empty fields"
grep -q "$(printf '^item\t2\t')" "$tmp/out.txt" || fail "porcelain: no item 2 line"
grep "$(printf '^item\t2\t')" "$tmp/out.txt" | grep "$(printf '\t')Config validator against the schema, run by init and the lint\$" >/dev/null \
  || fail "porcelain: the title of item 2 is not whole: $(grep "$(printf '^item\t2\t')" "$tmp/out.txt")"
echo "== porcelain without worktrees"
markers b
cp "$tmp/no-slots.json" "$tmp/work/.claude/nightmill.json"
run_in "$tmp/work" b --porcelain
[ "$code" = 0 ] || fail "porcelain without worktrees: exit code $code"
if grep -qE '^(slot|capacity)' "$tmp/out.txt"; then fail "porcelain without worktrees prints a slot or capacity line"; fi
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
echo "== porcelain --all"
markers a
run_in "$tmp/work" a --all --porcelain
[ "$code" = 0 ] || fail "porcelain --all: exit code $code"
grep -q "$(printf '^item\t[0-9]*\tBacklog\t')" "$tmp/out.txt" && grep -q "$(printf '^item\t[0-9]*\tDone\t')" "$tmp/out.txt" || fail "porcelain --all does not list Backlog and Done"
if grep -q 'not shown' "$tmp/out.txt"; then fail "porcelain --all prints 'not shown'"; fi
fields_ok "porcelain --all"
echo "== porcelain with a failing gh"
set +e
base_sync "$tmp/work"
(cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/a" GH_LOG="$tmp/gh.log" GH_FAIL=1 NIGHTMILL_NOW=$NOW bash "$S" --porcelain) > "$tmp/out.txt" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 2 ] && grep -q 'bad credentials' "$tmp/err.txt" || fail "porcelain with a failing gh must exit 2 with its message: $code $(cat "$tmp/err.txt")"
[ ! -s "$tmp/out.txt" ] || fail "porcelain with a failing gh printed on standard output: $(cat "$tmp/out.txt")"
markers c
run_in "$tmp/work" c

echo "== reads only"
# iteration 134 (#161): the exact calls, so any other call fails, whatever its name
fake_gh_expect "text of c" "$FIX/c/expected-gh-text.txt" || exit 1

echo "== errors"
run_in "$tmp/work" a --nope
[ "$code" = 2 ] || fail "an unknown option must exit 2, got $code"
run_in "$tmp/plain" a
[ "$code" = 2 ] && grep -q 'nightmill.json' "$tmp/err.txt" || fail "no config must exit 2 and name the file: $(cat "$tmp/err.txt")"
set +e
base_sync "$tmp/work"
(cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/a" GH_LOG="$tmp/gh.log" GH_FAIL=1 NIGHTMILL_NOW=$NOW bash "$S") > "$tmp/out.txt" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 2 ] && grep -q 'bad credentials' "$tmp/err.txt" || fail "a failing gh must exit 2 with its message: $code $(cat "$tmp/err.txt")"

echo "== json"
# status.sh --json (iteration 54, #166): the cells of the text tables as one JSON object on one line, the same cells as
# --porcelain; the expected files are tests/fixtures/status/<scenario>/expected.json (d: a title with a quote, a
# backslash, a letter outside ASCII and a tab; it has no porcelain file, its cells are compared with a live --porcelain)
# shellcheck source=../scripts/lib/json.sh
. "$here/scripts/lib/json.sh"
cells_match() { # cells_match <name> <json file> <porcelain file>: the items and slots of the JSON hold the cells of the porcelain, in order
  local name=$1 jf=$2 pf=$3 i n key col want got
  json_load "$jf" || fail "$name: cannot load the JSON"
  n=$(awk -F '\t' '$1 == "item" { c++ } END { print c + 0 }' "$pf")
  [ "$(json_len items)" = "$n" ] || fail "$name: $(json_len items) items in the JSON, $n in the porcelain"
  for ((i = 0; i < n; i++)); do
    for pair in number:2 status:3 who:4 pr:5 age:6 flag:7 title:8; do
      key=${pair%%:*}; col=${pair##*:}
      want=$(awk -F '\t' -v i="$i" -v c="$col" '$1 == "item" { if (k++ == i) { print $c; exit } }' "$pf")
      got=$(json_get "items[$i].$key")
      [ "$got" = "$want" ] || fail "$name: item $i $key is [$got] in the JSON and [$want] in the porcelain"
    done
  done
  n=$(awk -F '\t' '$1 == "slot" { c++ } END { print c + 0 }' "$pf")
  if [ "$n" = 0 ]; then
    [ "$(json_len slots)" = 0 ] || fail "$name: slots in the JSON, none in the porcelain"
  else
    [ "$(json_len slots)" = "$n" ] || fail "$name: $(json_len slots) slots in the JSON, $n in the porcelain"
  fi
  for ((i = 0; i < n; i++)); do
    for pair in slot:2 state:3 agent:4 branch:5 skill:6 step:7 report:8 since:9 pr:10 flag:11; do
      key=${pair%%:*}; col=${pair##*:}
      want=$(awk -F '\t' -v i="$i" -v c="$col" '$1 == "slot" { if (k++ == i) { print $c; exit } }' "$pf")
      got=$(json_get "slots[$i].$key")
      [ "$got" = "$want" ] || fail "$name: slot $i $key is [$got] in the JSON and [$want] in the porcelain"
    done
  done
  want=$(awk -F '\t' '$1 == "capacity" { print $2 }' "$pf")
  [ "$(json_get capacity)" = "$want" ] || fail "$name: capacity is [$(json_get capacity)] in the JSON and [$want] in the porcelain"
}
for scn in a b c d; do
  markers "$scn"
  run_in "$tmp/work" "$scn" --json
  [ "$code" = 0 ] || fail "json $scn: exit code $code: $(cat "$tmp/err.txt")"
  expect "json $scn" "$FIX/$scn/expected.json"
  if [ "$scn" = a ]; then fake_gh_expect "json of a" "$FIX/a/expected-gh.txt" || exit 1; fi
  no_cr_one_lf "json $scn"
  [ "$(wc -l < "$tmp/out.txt" | tr -d ' ')" = 1 ] || fail "json $scn: the output is not one line"
  json_check "$tmp/out.txt" || fail "json $scn: the output is not valid JSON"
  [ ! -s "$tmp/err.txt" ] || fail "json $scn: status printed on standard error: $(cat "$tmp/err.txt")"
  cp "$tmp/out.txt" "$tmp/json.out"
  if [ -f "$FIX/$scn/expected-porcelain.txt" ]; then
    cells_match "json $scn" "$tmp/json.out" "$FIX/$scn/expected-porcelain.txt"
  else
    run_in "$tmp/work" "$scn" --porcelain
    cp "$tmp/out.txt" "$tmp/porcelain.out"
    cells_match "json $scn" "$tmp/json.out" "$tmp/porcelain.out"
  fi
done
echo "== json --all"
markers a
run_in "$tmp/work" a --all --json
[ "$code" = 0 ] || fail "json --all: exit code $code: $(cat "$tmp/err.txt")"
no_cr_one_lf "json --all"
json_check "$tmp/out.txt" || fail "json --all: the output is not valid JSON"
grep -q '"status":"Backlog"' "$tmp/out.txt" && grep -q '"status":"Done"' "$tmp/out.txt" || fail "json --all does not list Backlog and Done"
if grep -q 'not shown' "$tmp/out.txt"; then fail "json --all prints 'not shown'"; fi
cp "$tmp/out.txt" "$tmp/json.out"
run_in "$tmp/work" a --all --porcelain
cp "$tmp/out.txt" "$tmp/porcelain.out"
cells_match "json --all" "$tmp/json.out" "$tmp/porcelain.out"
# without --all the Backlog and Done items are not there
run_in "$tmp/work" a --json
if grep -q '"status":"Backlog"\|"status":"Done"' "$tmp/out.txt"; then fail "json: the Backlog or Done items are listed without --all"; fi
echo "== json: the title of scenario d is escaped"
markers d
run_in "$tmp/work" d --json
grep -qF 'Say \"hi\" at C:\\dir café end' "$tmp/out.txt" || fail "json d: the title is not Say \\\"hi\\\" at C:\\\\dir café end: $(cat "$tmp/out.txt")"
grep -q "$(printf 'caf\303\251 end')" "$tmp/out.txt" || fail "json d: the letter is not written as its UTF-8 bytes"
if LC_ALL=C grep -q "[$(printf '\001-\037\177')]" "$tmp/out.txt"; then fail "json d: a control byte in the output"; fi
echo "== json without worktrees: slots and capacity are null"
cp "$tmp/no-slots.json" "$tmp/work/.claude/nightmill.json"
markers b
run_in "$tmp/work" b --json
[ "$code" = 0 ] || fail "json without worktrees: exit code $code"
case "$(cat "$tmp/out.txt")" in *'"slots":null,"capacity":null}') ;; *) fail "json without worktrees: slots and capacity are not null: $(tail -c 120 "$tmp/out.txt")" ;; esac
json_check "$tmp/out.txt" || fail "json without worktrees: the output is not valid JSON"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
echo "== json: usage and a failing gh"
markers a
for args in "--porcelain --json" "--json --porcelain" "--all --porcelain --json"; do
  # shellcheck disable=SC2086
  run_in "$tmp/work" a $args
  [ "$code" = 2 ] || fail "$args: exit code $code, 2 expected"
  grep -qxF 'usage: status.sh [--all] [--porcelain | --json] | --budget' "$tmp/err.txt" || fail "$args: no usage line: $(cat "$tmp/err.txt")"
  [ ! -s "$tmp/out.txt" ] || fail "$args: printed on standard output: $(cat "$tmp/out.txt")"
done
run_in "$tmp/work" a --nope
[ "$code" = 2 ] && grep -qxF 'usage: status.sh [--all] [--porcelain | --json] | --budget' "$tmp/err.txt" || fail "--nope: the usage line names --json: $(cat "$tmp/err.txt")"
set +e
base_sync "$tmp/work"
(cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/a" GH_LOG="$tmp/gh.log" GH_FAIL=1 NIGHTMILL_NOW=$NOW bash "$S" --json) > "$tmp/out.txt" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 2 ] && grep -q 'bad credentials' "$tmp/err.txt" || fail "json with a failing gh must exit 2 with its message: $code $(cat "$tmp/err.txt")"
[ ! -s "$tmp/out.txt" ] || fail "json with a failing gh printed on standard output: $(cat "$tmp/out.txt")"
# --json makes exactly the calls of --porcelain: no other one
run_in "$tmp/work" a --json
fake_gh_expect "json, the calls" "$FIX/a/expected-gh.txt" || exit 1
echo "== the text form and the porcelain form are unchanged"
for scn in a b c; do
  markers "$scn"
  run_in "$tmp/work" "$scn"
  expect "text $scn" "$FIX/$scn/expected.txt"
  run_in "$tmp/work" "$scn" --porcelain
  expect "porcelain $scn" "$FIX/$scn/expected-porcelain.txt"
done

echo "== waits for (iteration 141, #521): the Flag cell of an item that has not started"
markers a
DEPS_FIX="$tmp/deps.tsv"; export DEPS_FIX
dep() { printf '%s\tOPEN\t-\t%s\t%s\t-\n' "$1" "$2" "$3" >> "$DEPS_FIX"; }
: > "$DEPS_FIX"
dep 2 'Spec review' 'Depends on: #90'
dep 3 Approved 'Depends on: #90'
dep 10 Ready 'Depends on: #90, #91'
dep 11 Backlog 'Depends on: #90'
dep 12 Backlog 'Depends on: #12, #99'
dep 4 'In progress' 'Depends on: #90'
dep 90 'In progress' -
printf '99\tMISSING\t-\t-\t-\t-\n' >> "$DEPS_FIX"
flag_of() { awk -F '\t' -v n="$1" '$1 == "item" && $2 == n { print $7 }' "$tmp/out.txt"; }
want_flag() { [ "$(flag_of "$1")" = "$2" ] || fail "waits for: the flag of #$1 is [$(flag_of "$1")], [$2] expected"; }
run_in "$tmp/work" a --porcelain
[ "$code" = 0 ] || fail "waits for, porcelain: exit code $code: $(cat "$tmp/err.txt")"
want_flag 2 'waits for #90 (In progress)'
want_flag 3 'waits for #90 (In progress)'
want_flag 10 'waits for #90 (In progress), #91 (Ready)'
want_flag 4 ''
awk -F '\t' '$1 == "item" && NF != 8 { bad = 1 } END { exit bad }' "$tmp/out.txt" || fail "waits for: an item record has not eight fields"
[ "$(grep -c '^deps 2 3 10$' "$tmp/gh.log")" = 1 ] || fail "waits for: not one dependency call for #2, #3 and #10: $(cat "$tmp/gh.log")"
cp "$tmp/out.txt" "$tmp/porcelain.out"
run_in "$tmp/work" a --json
[ "$code" = 0 ] || fail "waits for, json: exit code $code: $(cat "$tmp/err.txt")"
cells_match "waits for, json" "$tmp/out.txt" "$tmp/porcelain.out"
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "waits for, table: exit code $code: $(cat "$tmp/err.txt")"
for n in 2 3; do
  grep -q "^ *$n  .*  waits for #90 (In progress)\$" "$tmp/out.txt" || fail "waits for: the table row of #$n has no flag: $(grep "^ *$n " "$tmp/out.txt")"
done
grep -q '^ *10  .*Ready.*  waits for #90 (In progress), #91 (Ready)$' "$tmp/out.txt" || fail "waits for: the table row of #10: $(grep '^ *10 ' "$tmp/out.txt")"
if grep -q '^ *4  .*waits for' "$tmp/out.txt"; then fail "waits for: an item at In progress shows a flag"; fi
run_in "$tmp/work" a --all --porcelain
[ "$code" = 0 ] || fail "waits for, --all: exit code $code: $(cat "$tmp/err.txt")"
want_flag 11 'waits for #90 (In progress)'
want_flag 12 'waits for #12 (Backlog), #99 (no such issue); circle of dependencies: #12 > #12'
echo "== waits for: a failed read and a rate limit end the script"
DEPS_MODE=fail; export DEPS_MODE
run_in "$tmp/work" a
[ "$code" = 2 ] && grep -q 'fake gh: boom' "$tmp/err.txt" || fail "waits for, failed read: exit $code: $(cat "$tmp/err.txt")"
[ ! -s "$tmp/out.txt" ] || fail "waits for, failed read: printed on standard output: $(cat "$tmp/out.txt")"
DEPS_MODE=rate
printf '{"resources":{"core":{"limit":5000,"remaining":4000,"reset":%s},"graphql":{"limit":5000,"remaining":0,"reset":%s}}}\n' $((NOW + 720)) $((NOW + 720)) > "$tmp/deps-rl.json"
GH_RATE_FIX="$tmp/deps-rl.json"; export GH_RATE_FIX
run_in "$tmp/work" a --porcelain
[ "$code" = 2 ] && grep -q 'GitHub rate limit exceeded (the GraphQL limit); it resets at ' "$tmp/err.txt" || fail "waits for, rate limit: exit $code: $(cat "$tmp/err.txt")"
[ "$(grep -c '^api rate_limit' "$tmp/gh.log")" = 1 ] || fail "waits for, rate limit: not one call of api rate_limit: $(cat "$tmp/gh.log")"
unset GH_RATE_FIX DEPS_MODE DEPS_FIX

echo "== the check time line"
# The record is a file in the git common dir of the main checkout (nightmill-check.tsv, written by tests/check.sh); the
# budgets come from verification in the configuration.
rec="$tmp/work/.git/nightmill-check.tsv"
# tb_cfg <verification members>: the configuration with slots and a verification object
tb_cfg() {
  sed "s/\"worktrees\": {/\"verification\": { $1 },\n  \"worktrees\": {/" "$tmp/with-slots.json" > "$tmp/work/.claude/nightmill.json"
}
stamp=2026-11-07T08:02:07Z
printf '%s\tfull\tpassed\t127\ttwo\t75\n' "$stamp" > "$rec"
markers a
# no budget key: the text form is the expected output, with a record present
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "check time, no keys: exit code $code: $(cat "$tmp/err.txt")"
expect "check time, no keys" "$FIX/a/expected.txt"
tb_cfg '"checkBudgetSeconds": 0, "stepBudgetSeconds": 0'
run_in "$tmp/work" a
expect "check time, both keys 0" "$FIX/a/expected.txt"
# budgets 120 and 60: the last line is the record against them
tb_cfg '"checkBudgetSeconds": 120, "stepBudgetSeconds": 60'
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "check time over: exit code $code: $(cat "$tmp/err.txt")"
want="check time: last full check $stamp (passed) took 2m07s (budget 2m00s); slowest step two 1m15s (budget 1m00s): OVER BUDGET"
[ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time over: the last line: [$(tail -n 1 "$tmp/out.txt")]"
[ "$(sed '$d' "$tmp/out.txt")" = "$(cat "$FIX/a/expected.txt")" ] || fail "check time over: the lines before the last one changed"
# --porcelain and --json do not change
run_in "$tmp/work" a --porcelain
expect "check time, porcelain" "$FIX/a/expected-porcelain.txt"
run_in "$tmp/work" a --json
expect "check time, json" "$FIX/a/expected.json"
# budgets above the record
tb_cfg '"checkBudgetSeconds": 200, "stepBudgetSeconds": 100'
run_in "$tmp/work" a
want="check time: last full check $stamp (passed) took 2m07s (budget 3m20s); slowest step two 1m15s (budget 1m40s): within budget"
[ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time within: the last line: [$(tail -n 1 "$tmp/out.txt")]"
# the check budget only: no step budget; the step alone can make it over
tb_cfg '"checkBudgetSeconds": 120'
run_in "$tmp/work" a
want="check time: last full check $stamp (passed) took 2m07s (budget 2m00s); slowest step two 1m15s (budget none): OVER BUDGET"
[ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time, check budget only: the last line: [$(tail -n 1 "$tmp/out.txt")]"
tb_cfg '"stepBudgetSeconds": 60'
run_in "$tmp/work" a
want="check time: last full check $stamp (passed) took 2m07s (budget none); slowest step two 1m15s (budget 1m00s): OVER BUDGET"
[ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time, step budget only: the last line: [$(tail -n 1 "$tmp/out.txt")]"
# no record
rm -f "$rec"
tb_cfg '"checkBudgetSeconds": 120, "stepBudgetSeconds": 60'
run_in "$tmp/work" a
want='check time: no check recorded yet (budget 2m00s per check, 1m00s per step)'
[ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time, no record: the last line: [$(tail -n 1 "$tmp/out.txt")]"
# a record of five fields is not readable
printf '%s\tfull\tpassed\t127\ttwo\n' "$stamp" > "$rec"
run_in "$tmp/work" a
want="check time: the record $rec is not readable (budget 2m00s per check, 1m00s per step)"
[ "$(tail -n 1 "$tmp/out.txt")" = "$want" ] || fail "check time, bad record: want [$want] got [$(tail -n 1 "$tmp/out.txt")]"

echo "== status.sh --budget"
printf '%s\tfull\tpassed\t127\ttwo\t75\n' "$stamp" > "$rec"
want="check time: last full check $stamp (passed) took 2m07s (budget 2m00s); slowest step two 1m15s (budget 1m00s): OVER BUDGET"
run_in "$tmp/work" a --budget
[ "$code" = 0 ] || fail "--budget: exit code $code: $(cat "$tmp/err.txt")"
[ "$(cat "$tmp/out.txt")" = "$want" ] || fail "--budget: the output is not the one line: $(cat "$tmp/out.txt")"
[ ! -s "$tmp/gh.log" ] || fail "--budget called gh: $(cat "$tmp/gh.log")"
# it needs no gh: a gh that fails does not stop it
set +e
(cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/a" GH_LOG="$tmp/gh.log" GH_FAIL=1 NIGHTMILL_NOW=$NOW bash "$S" --budget) > "$tmp/out.txt" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 0 ] && [ "$(cat "$tmp/out.txt")" = "$want" ] || fail "--budget with a failing gh: exit $code: $(cat "$tmp/out.txt") $(cat "$tmp/err.txt")"
# without a budget
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
run_in "$tmp/work" a --budget
[ "$code" = 0 ] || fail "--budget without a budget: exit code $code"
[ "$(cat "$tmp/out.txt")" = 'check time: no budget set' ] || fail "--budget without a budget: $(cat "$tmp/out.txt")"
# any other option is a usage error
for args in "--budget --all" "--all --budget" "--budget --json" "--budget --porcelain"; do
  # shellcheck disable=SC2086
  run_in "$tmp/work" a $args
  [ "$code" = 2 ] || fail "$args: exit code $code, 2 expected"
  grep -qxF 'usage: status.sh [--all] [--porcelain | --json] | --budget' "$tmp/err.txt" || fail "$args: no usage line: $(cat "$tmp/err.txt")"
  [ ! -s "$tmp/out.txt" ] || fail "$args: printed on standard output: $(cat "$tmp/out.txt")"
done
rm -f "$rec"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"

echo "== twins (#329): an empty status name or epic label takes the default"
cat > "$tmp/work/.claude/nightmill.json" <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "labels": { "epic": "" },
  "board": { "statuses": { "review": "", "inProgress": "" } },
  "git": { "baseBranch": "main", "specPrefix": "spec/" },
  "worktrees": { "root": "../wt", "slots": 4 }
}
EOF2
markers a
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "empty status names: exit code $code: $(cat "$tmp/err.txt")"
expect "empty status names and epic label" "$FIX/a/expected.txt"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"

echo "== twins (#329): a since that is not a time"
markers e
for form in "" --porcelain --json; do
  run_in "$tmp/work" e $form
  [ "$code" = 0 ] || fail "since not a time ($form): exit code $code: $(cat "$tmp/err.txt")"
  case "$form" in
    "") expect "since not a time" "$FIX/e/expected.txt" ;;
    --porcelain) expect "since not a time (porcelain)" "$FIX/e/expected-porcelain.txt" ;;
    --json) expect "since not a time (json)" "$FIX/e/expected.json" ;;
  esac
  [ ! -s "$tmp/err.txt" ] || fail "since not a time ($form): status printed on standard error: $(cat "$tmp/err.txt")"
done

echo "== twins (#329): a marker that is not a JSON object"
markers c
printf '{ "slot": 2, "branch": ' > "$tmp/wt/.slots/slot-2.json"
run_in "$tmp/work" c --porcelain
[ "$code" = 0 ] || fail "marker not a JSON object: exit code $code: $(cat "$tmp/err.txt")"
want2=$(printf 'slot\t2\tbusy\tunknown\t\t?\t?\t-\t?\t-\tstale: busy, since unreadable\t\t')
grep -qxF "$want2" "$tmp/out.txt" || fail "marker not a JSON object: the record of slot 2 is not as expected: $(grep "$(printf '^slot\t2\t')" "$tmp/out.txt")"
for n in 1 3 4; do
  want=$(grep "$(printf '^slot\t%s\t' "$n")" "$FIX/c/expected-porcelain.txt")
  grep -qxF "$want" "$tmp/out.txt" || fail "marker not a JSON object: the record of slot $n changed: $(grep "$(printf '^slot\t%s\t' "$n")" "$tmp/out.txt")"
done
grep -qxF 'slot 2: the marker is not a JSON object' "$tmp/err.txt" || fail "marker not a JSON object: no note on standard error: $(cat "$tmp/err.txt")"

echo "== iteration 78 (#193): stale: busy, no open PR needs an agent that is not running"
# scenario f: five slots, since 4 h ago (past the 2-hour grace), no pull request on 1 to 3 (agents running, stalled,
# unknown), a merged one on slot 4 and a closed one on slot 5 (both running)
sed 's/"slots": 4/"slots": 5/' "$tmp/with-slots.json" > "$tmp/work/.claude/nightmill.json"
markers f
for form in "" --porcelain --json; do
  run_in "$tmp/work" f $form
  [ "$code" = 0 ] || fail "scenario f ($form): exit code $code: $(cat "$tmp/err.txt")"
  case "$form" in
    "") expect "scenario f" "$FIX/f/expected.txt" ;;
    --porcelain) expect "scenario f (porcelain)" "$FIX/f/expected-porcelain.txt" ;;
    --json) expect "scenario f (json)" "$FIX/f/expected.json" ;;
  esac
  [ ! -s "$tmp/err.txt" ] || fail "scenario f ($form): status printed on standard error: $(cat "$tmp/err.txt")"
done
# a running slot is not flagged, a stalled and an unknown one are; the merged and closed flags do not depend on the agent
run_in "$tmp/work" f --porcelain
[ "$(awk -F '\t' '$1 == "slot" && $2 == 1 { print $4 "|" $11 }' "$tmp/out.txt")" = "running|" ] || fail "scenario f: a running slot is flagged or not running"
[ "$(awk -F '\t' '$1 == "slot" && ($2 == 2 || $2 == 3) { print $4 "|" $11 }' "$tmp/out.txt" | tr '\n' ' ')" = "stalled|stale: busy, no open PR unknown|stale: busy, no open PR " ] || fail "scenario f: stalled and unknown slots are not flagged"
grep -q 'running.*PR merged' "$tmp/out.txt" && grep -q 'running.*PR closed' "$tmp/out.txt" || fail "scenario f: the merged and closed flags of running slots"
cp "$tmp/out.txt" "$tmp/f-status.out"
# the agent field is the one slot.sh --status --porcelain computes (one rule for every view)
set +e
(cd "$tmp/work" && NIGHTMILL_NOW=$NOW bash "$here/scripts/slot.sh" --status --porcelain) > "$tmp/f-slot.out" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 0 ] || fail "scenario f: slot.sh --status --porcelain exit code $code: $(cat "$tmp/err.txt")"
for n in 1 2 3 4 5; do
  a=$(awk -F '\t' -v n="$n" '$1 == n { print $6 }' "$tmp/f-slot.out")
  b=$(awk -F '\t' -v n="$n" '$1 == "slot" && $2 == n { print $4 }' "$tmp/f-status.out")
  [ -n "$a" ] && [ "$a" = "$b" ] || fail "scenario f: slot $n is [$a] in slot.sh and [$b] in status.sh"
done
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"

echo "== iteration 79 (#203): the issue each busy slot works on, in the porcelain and the JSON"
# scenario g: slot 1 a reported story (203), slot 2 a take-only bug (12), slot 3 no pair, slot 4 an unusable pair (0, story)
markers g
for form in "" --porcelain --json; do
  run_in "$tmp/work" g $form
  [ "$code" = 0 ] || fail "scenario g ($form): exit code $code: $(cat "$tmp/err.txt")"
  case "$form" in
    "") expect "scenario g" "$FIX/g/expected.txt" ;;
    --porcelain) expect "scenario g (porcelain)" "$FIX/g/expected-porcelain.txt" ;;
    --json) expect "scenario g (json)" "$FIX/g/expected.json" ;;
  esac
  [ ! -s "$tmp/err.txt" ] || fail "scenario g ($form): status printed on standard error: $(cat "$tmp/err.txt")"
done
run_in "$tmp/work" g --porcelain
fields_ok "porcelain g"
[ "$(awk -F '\t' '$1 == "slot" { print $2 ":" $12 ":" $13 }' "$tmp/out.txt" | tr '\n' ' ')" = "1:203:story 2:12:bug 3:: 4:: " ] || fail "scenario g: cells 11 and 12 are not 203 story, 12 bug, empty, empty: $(grep '^slot' "$tmp/out.txt")"
run_in "$tmp/work" g --json
grep -qF '"issue":"203","issueKind":"story"' "$tmp/out.txt" && grep -qF '"issue":"12","issueKind":"bug"' "$tmp/out.txt" || fail "scenario g: the JSON has no issue keys: $(cat "$tmp/out.txt")"
# the marker with an unusable pair is as written: a JSON number outside the range, with the kind
grep -q '"issue": 0,' "$tmp/wt/.slots/slot-4.json" || fail "scenario g: the marker of slot 4 does not hold issue 0: $(cat "$tmp/wt/.slots/slot-4.json")"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"

echo "== iteration 82 (#368): an issue closed after an earlier part of its story is flagged"
# scenario split: #21 at Done with part 1 of 2 merged (flagged, shown without --all), #22 at Done with both parts
# merged (no flag, hidden without --all), #20 In progress with a part merged (no flag)
markers split
flag21='stale: closed after part 1 of 2 (gh issue reopen 21)'
for form in "" --all --porcelain --json; do
  run_in "$tmp/work" split $form
  [ "$code" = 0 ] || fail "scenario split ($form): exit code $code: $(cat "$tmp/err.txt")"
  case "$form" in
    "") expect "scenario split" "$FIX/split/expected.txt" ;;
    --all) expect "scenario split (--all)" "$FIX/split/expected-all.txt" ;;
    --porcelain) expect "scenario split (porcelain)" "$FIX/split/expected-porcelain.txt" ;;
    --json) expect "scenario split (json)" "$FIX/split/expected.json" ;;
  esac
  [ ! -s "$tmp/err.txt" ] || fail "scenario split ($form): status printed on standard error: $(cat "$tmp/err.txt")"
done
run_in "$tmp/work" split
out=$(cat "$tmp/out.txt")
[ "$(printf '%s\n' "$out" | awk -v f="$flag21" 'index($0, f) && $1 == 21 { n++ } END { print n + 0 }')" = 1 ] || fail "scenario split: item 21 has no flag '$flag21': $out"
case "$out" in *'Both parts merged'*) fail "scenario split: item 22 (both parts merged) is shown without --all: $out" ;; esac
case "$out" in *'not shown: 1 at Done (use --all)'*) ;; *) fail "scenario split: the 'not shown' line must count only item 22: $out" ;; esac
case "$out" in *'not shown: 2 at Done'*) fail "scenario split: the flagged Done item is counted as hidden: $out" ;; esac
run_in "$tmp/work" split --all
[ "$(grep -cF 'stale: closed after part' "$tmp/out.txt")" = 1 ] || fail "scenario split --all: only item 21 carries the flag: $(cat "$tmp/out.txt")"
run_in "$tmp/work" split --porcelain
[ "$(awk -F '\t' '$1 == "item" && $2 == 21 { print $7 }' "$tmp/out.txt")" = "$flag21" ] || fail "scenario split: field 7 of the item record of 21 is not the flag: $(cat "$tmp/out.txt")"
[ "$(awk -F '\t' '$1 == "item" && $2 == 22' "$tmp/out.txt" | wc -l | tr -d ' ')" = 0 ] || fail "scenario split: item 22 is in the porcelain without --all"
fields_ok "porcelain split"
run_in "$tmp/work" split --json
grep -qF "\"flag\":\"$flag21\"" "$tmp/out.txt" || fail "scenario split: the JSON of item 21 has no flag: $(cat "$tmp/out.txt")"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"

echo "== leftover processes (iteration 81, #328)"
# one leftover in the free slot 3 of scenario a: a line after the capacity line, the text form only
echo "$NOW" > "$tmp/clock"
wt_p=$(cd "$tmp/wt" && pwd -P)
mkdir -p "$wt_p/slot-3"
printf '4242\t1\t%s\t0\t12\tS\t0\t%s\tsleep 99999\n' "$((NOW - 7200))" "$wt_p/slot-3" > "$tmp/procs-one"
leftover_line="leftover: process 4242, slot 3, running 2h00m, CPU 0%, memory 12 MB, slot 3 is free: sleep 99999"
markers a
mkdir -p "$tmp/wt/slot-3"
export NIGHTMILL_CLOCK_FILE="$tmp/clock"
export NIGHTMILL_PROCS_FIXTURE="$tmp/procs-one"
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "leftover: exit code $code: $(cat "$tmp/err.txt")"
[ "$(tail -n 1 "$tmp/out.txt")" = "$leftover_line" ] || fail "leftover: not the last line: $(tail -n 3 "$tmp/out.txt")"
[ "$(tail -n 2 "$tmp/out.txt" | head -n 1)" = "capacity: slots 4 (config), agents 2 (default)" ] || fail "leftover: the line does not follow the capacity line"
[ "$(sed '$d' "$tmp/out.txt")" = "$(cat "$FIX/a/expected.txt")" ] || fail "leftover: the rest of the table changed"
[ ! -s "$tmp/err.txt" ] || fail "leftover: standard error: $(cat "$tmp/err.txt")"
run_in "$tmp/work" a --porcelain
[ "$code" = 0 ] || fail "leftover, porcelain: exit code $code"
expect "leftover, porcelain" "$FIX/a/expected-porcelain.txt"
run_in "$tmp/work" a --json
[ "$code" = 0 ] || fail "leftover, json: exit code $code"
expect "leftover, json" "$FIX/a/expected.json"
# with a check budget the check time line stays the last line, after the leftover line
sed 's/"maintainer": { "name": "Alex" },/"maintainer": { "name": "Alex" },\n  "verification": { "stepBudgetSeconds": 60 },/' "$tmp/with-slots.json" > "$tmp/work/.claude/nightmill.json"
grep -q stepBudgetSeconds "$tmp/work/.claude/nightmill.json" || fail "leftover: the config copy has no budget"
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "leftover, budget: exit code $code: $(cat "$tmp/err.txt")"
case "$(tail -n 1 "$tmp/out.txt")" in "check time:"*) ;; *) fail "leftover, budget: the check time line is not last: $(tail -n 3 "$tmp/out.txt")" ;; esac
[ "$(tail -n 2 "$tmp/out.txt" | head -n 1)" = "$leftover_line" ] || fail "leftover, budget: the leftover line is not before the check time line"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
printf 'unavailable\tno process list here\n' > "$tmp/procs-unavailable"
export NIGHTMILL_PROCS_FIXTURE="$tmp/procs-unavailable"
run_in "$tmp/work" a
[ "$code" = 0 ] || fail "leftover unavailable: exit code $code"
[ "$(tail -n 1 "$tmp/out.txt")" = "leftover: not checked: unavailable (no process list here)" ] || fail "leftover unavailable: $(tail -n 2 "$tmp/out.txt")"
export NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty"
unset NIGHTMILL_CLOCK_FILE
run_in "$tmp/work" a
[ "$(cat "$tmp/out.txt")" = "$(cat "$FIX/a/expected.txt")" ] || fail "an empty process list changed the table"

echo "== the retro line (iteration 100, #387)"
# The text form runs retro.sh after the leftover lines and before the check time line; --porcelain, --json and
# --budget do not run it. Scenario retro: a board and a spec pull request only, so that the ledger decides.
# rt_cfg <retro members> [verification members]: the configuration with slots, a retro object and maybe a verification
rt_cfg() {
  local v=""
  [ -z "${2:-}" ] || v="\"verification\": { $2 },\\n  "
  sed "s/\"worktrees\": {/${v}\"retro\": { $1 },\n  \"worktrees\": {/" "$tmp/with-slots.json" > "$tmp/work/.claude/nightmill.json"
}
retro_line_of() { grep '^retro: ' "$tmp/out-full.txt" || true; }
START='the start (no retrospective recorded)'
rm -f "$rec"
markers retro
rt_cfg '"afterStories": 10, "ciMinutes": 15'
run_in "$tmp/work" retro
[ "$code" = 0 ] || fail "retro line: exit code $code: $(cat "$tmp/err.txt")"
want="retro: not due: 0 of 10 stories merged since $START; median CI time not measured: 0 of 10 code pull requests with a CI time since $START"
[ "$(retro_line_of)" = "$want" ] || fail "retro line: want [$want] got [$(retro_line_of)]"
[ "$(tail -n 1 "$tmp/out-full.txt")" = "$want" ] || fail "retro line: without a check budget it is the last line: $(tail -n 2 "$tmp/out-full.txt")"
[ "$(tail -n 2 "$tmp/out-full.txt" | head -n 1)" = "capacity: slots 4 (config), agents 2 (default)" ] || fail "retro line: it does not follow the capacity line"
grep -q -- '--state merged --base main --limit 100 --json number,headRefName,mergedAt,closingIssuesReferences,statusCheckRollup' "$tmp/gh.log" || fail "retro line: no merged listing in the gh calls: $(cat "$tmp/gh.log")"
fake_gh_expect "retro line, the calls" "$FIX/a/expected-gh-text.txt" || exit 1
# directly before the check time line
rt_cfg '"afterStories": 10, "ciMinutes": 15' '"checkBudgetSeconds": 120'
run_in "$tmp/work" retro
case "$(tail -n 1 "$tmp/out-full.txt")" in "check time:"*) ;; *) fail "retro line: the check time line is not last: $(tail -n 2 "$tmp/out-full.txt")" ;; esac
[ "$(tail -n 2 "$tmp/out-full.txt" | head -n 1)" = "$want" ] || fail "retro line: it is not directly before the check time line: $(tail -n 3 "$tmp/out-full.txt")"
# after the leftover lines
echo "$NOW" > "$tmp/clock"
mkdir -p "$tmp/wt/slot-3"
export NIGHTMILL_CLOCK_FILE="$tmp/clock"
export NIGHTMILL_PROCS_FIXTURE="$tmp/procs-one"
run_in "$tmp/work" retro
export NIGHTMILL_PROCS_FIXTURE="$tmp/procs-empty"
unset NIGHTMILL_CLOCK_FILE
[ "$(tail -n 3 "$tmp/out-full.txt" | head -n 1)" = "$leftover_line" ] || fail "retro line: it is not after the leftover line: $(tail -n 4 "$tmp/out-full.txt")"
[ "$(tail -n 2 "$tmp/out-full.txt" | head -n 1)" = "$want" ] || fail "retro line: it is not between the leftover line and the check time line"
# due: one story in the slots' record, afterStories 1, the CI trigger off
markers retro
printf 'free\t2026-11-05T11:00:00Z\t1\tfeat/9-story\treleased\t\t\t77\t2026-11-05T10:00:00Z\t2026-11-05T10:30:00Z\t9\n' > "$tmp/wt/.slots/ledger.tsv"
rt_cfg '"afterStories": 1, "ciMinutes": 0'
run_in "$tmp/work" retro
[ "$code" = 0 ] || fail "retro due: exit code $code (a due retrospective does not change the exit code): $(cat "$tmp/err.txt")"
want="retro: due: 1 stories merged since $START (retro.afterStories is 1)"
[ "$(retro_line_of)" = "$want" ] || fail "retro due: want [$want] got [$(retro_line_of)]"
# a record newer than the merge covers it
printf 'retro\t2026-11-05T12:00:00Z\t2026-11-05T11:00:00Z\tcode\t\t0\t\t\t\t\t\n' >> "$tmp/wt/.slots/ledger.tsv"
run_in "$tmp/work" retro
want="retro: not due: 0 of 1 stories merged since 2026-11-05T11:00:00Z; CI time off (retro.ciMinutes is 0)"
[ "$(retro_line_of)" = "$want" ] || fail "retro covered: want [$want] got [$(retro_line_of)]"
# both triggers off: the off line and no merged listing
rt_cfg '"afterStories": 0, "ciMinutes": 0'
run_in "$tmp/work" retro
[ "$(retro_line_of)" = "retro: off (retro.afterStories and retro.ciMinutes are 0)" ] || fail "retro off: got [$(retro_line_of)]"
if grep -q -- '--state merged' "$tmp/gh.log"; then fail "retro off: gh was asked for the merged listing"; fi
# --json, --porcelain and --budget show no retro line and make no merged listing
rt_cfg '"afterStories": 10, "ciMinutes": 15' '"checkBudgetSeconds": 120'
for form in --json --porcelain; do
  run_in "$tmp/work" retro $form
  [ -z "$(retro_line_of)" ] || fail "retro: $form has a retro line"
  if grep -q 'retro' "$tmp/out-full.txt"; then fail "retro: $form mentions retro: $(cat "$tmp/out-full.txt")"; fi
  if grep -q -- '--state merged' "$tmp/gh.log"; then fail "retro: $form asked for the merged listing"; fi
done
run_in "$tmp/work" retro --budget
[ -z "$(retro_line_of)" ] && [ ! -s "$tmp/gh.log" ] || fail "retro: --budget ran retro.sh"
# a retro.sh that cannot check: not checked, with its reason once, and the exit code stays 0
markers retro
rt_cfg '"afterStories": 10, "ciMinutes": 15' '"checkBudgetSeconds": 120'
run_in "$tmp/work" retro
cp "$tmp/out.txt" "$tmp/retro-ok.txt"
export GH_FAIL_MERGED=1
run_in "$tmp/work" retro
unset GH_FAIL_MERGED
[ "$code" = 0 ] || fail "retro not checked: the exit code is $code, 0 expected: $(cat "$tmp/err.txt")"
line=$(retro_line_of)
case "$line" in "retro: not checked: "?*) ;; *) fail "retro not checked: [$line]" ;; esac
case "$line" in *"cannot check"*) fail "retro not checked: the reason repeats retro: cannot check: [$line]" ;; esac
[ "$(grep -c '^retro: ' "$tmp/out-full.txt")" = 1 ] || fail "retro not checked: more than one retro line"
[ "$(tail -n 2 "$tmp/out-full.txt" | head -n 1)" = "$line" ] || fail "retro not checked: the line is not before the check time line"
[ "$(cat "$tmp/out.txt")" = "$(cat "$tmp/retro-ok.txt")" ] || fail "retro not checked: the table changed"
# a bad retro value: the reason without the cannot-check prefix
rt_cfg '"afterStories": -1, "ciMinutes": 15'
run_in "$tmp/work" retro
[ "$code" = 0 ] || fail "retro bad value: exit code $code"
[ "$(retro_line_of)" = "retro: not checked: retro.afterStories must be a whole number from 0 to 1000, got -1" ] || fail "retro bad value: [$(retro_line_of)]"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
rm -rf "$tmp/wt/slot-3"

echo "== rate limit (iteration 130, #446)"
cp "$tmp/with-slots.json" "$tmp/work/.claude/nightmill.json"
markers a
rl_json() { # rl_json <file> <graphql remaining> <graphql reset> <core remaining>
  printf '{"resources":{"core":{"limit":5000,"remaining":%s,"reset":%s,"used":1},"graphql":{"limit":5000,"remaining":%s,"reset":%s,"used":1}}}\n' "$4" "$3" "$2" "$3" > "$1"
}
rl_run() { # rl_run <form> <GH_RATE> <fix file or empty>: out.txt, err.txt, $code, the first two words of every call in rl.calls
  local form=$1 rate=$2 fix=$3 args=()
  case "$form" in text) ;; *) args=("--$form") ;; esac
  base_sync "$tmp/work"
  rm -f "$tmp/gh.log" "$tmp/gh.log.rated"; : > "$tmp/gh.log"
  set +e
  (cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/a" GH_LOG="$tmp/gh.log" GH_RATE="$rate" GH_RATE_FIX="$fix" NIGHTMILL_NOW=$NOW bash "$S" ${args[@]+"${args[@]}"}) > "$tmp/out.txt" 2> "$tmp/err.txt"
  code=$?
  set -e
  # "project view" is left out: part 2 of the story drops that call, and this section is about what comes after a limit
  awk '{ print $1, $2 }' "$tmp/gh.log" | grep -v '^project view$' > "$tmp/rl.calls" || true
}
rl_want() { # rl_want <case> <stderr line> <calls...>
  local what=$1 line=$2 calls
  shift 2
  [ "$code" = 2 ] || fail "$what: exit $code, 2 expected: $(cat "$tmp/err.txt")"
  [ ! -s "$tmp/out.txt" ] || fail "$what: standard output is not empty: $(cat "$tmp/out.txt")"
  [ "$(cat "$tmp/err.txt")" = "$line" ] || fail "$what: standard error is [$(cat "$tmp/err.txt")], [$line] expected"
  calls=$(printf '%s\n' "$@")
  [ "$(cat "$tmp/rl.calls")" = "$calls" ] || fail "$what: the calls are [$(tr '\n' ';' < "$tmp/rl.calls")], [$(printf '%s;' "$@")] expected"
}
for form in porcelain json text; do
  rl_json "$tmp/rl.json" 0 1793880720 4000
  rl_run "$form" 'api graphql' "$tmp/rl.json"
  rl_want "graphql limit ($form)" "status.sh: gh api graphql: GitHub rate limit exceeded (the GraphQL limit); it resets at 2026-11-05T12:12:00Z, in 12 min" \
    "project item-list" "pr list" "api graphql" "api rate_limit"
  rl_json "$tmp/rl.json" 4000 1793880720 4000
  rl_run "$form" 'project item-list' "$tmp/rl.json"
  rl_want "secondary limit ($form)" "status.sh: gh project item-list: GitHub rate limit exceeded (a secondary limit; GitHub names no time, 60 s assumed); it resets at 2026-11-05T12:01:00Z, in 1 min" \
    "project item-list" "api rate_limit"
  rl_json "$tmp/rl.json" 4000 1793880180 0
  rl_run "$form" 'pr list' "$tmp/rl.json"
  rl_want "rest limit ($form)" "status.sh: gh pr list: GitHub rate limit exceeded (the REST limit); it resets at 2026-11-05T12:03:00Z, in 3 min" \
    "project item-list" "pr list" "api rate_limit"
  rl_run "$form" 'project item-list' ""
  rl_want "no rate_limit answer ($form)" "status.sh: gh project item-list: GitHub rate limit exceeded (the reset time could not be read; 60 s assumed); it resets at 2026-11-05T12:01:00Z, in 1 min" \
    "project item-list" "api rate_limit"
  rl_json "$tmp/rl.json" 0 1793879000 4000
  rl_run "$form" 'project item-list' "$tmp/rl.json"
  rl_want "reset before now ($form)" "status.sh: gh project item-list: GitHub rate limit exceeded (the GraphQL limit); it resets at 2026-11-05T12:01:00Z, in 1 min" \
    "project item-list" "api rate_limit"
  # a failure that is not a limit keeps today's line and asks nothing more
  pargs=(); case "$form" in text) ;; *) pargs=("--$form") ;; esac
  base_sync "$tmp/work"; : > "$tmp/gh.log"
  set +e
  (cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$FIX/a" GH_LOG="$tmp/gh.log" GH_FAIL=1 NIGHTMILL_NOW=$NOW bash "$S" ${pargs[@]+"${pargs[@]}"}) > "$tmp/out.txt" 2> "$tmp/err.txt"
  code=$?
  set -e
  [ "$code" = 2 ] || fail "plain failure ($form): exit $code"
  grep -q '^status.sh: gh project item-list failed: HTTP 401' "$tmp/err.txt" || fail "plain failure ($form): today's line is gone: $(cat "$tmp/err.txt")"
  ! grep -q 'rate_limit' "$tmp/gh.log" || fail "plain failure ($form): api rate_limit was called"
done

echo "== fewer calls (iteration 130, #446): the board is found by owner and number, with no gh project view"
for form in porcelain json text; do
  fargs=(); case "$form" in text) ;; *) fargs=("--$form") ;; esac
  markers a
  run_in "$tmp/work" a ${fargs[@]+"${fargs[@]}"}
  [ "$code" = 0 ] || fail "fewer calls ($form): exit code $code: $(cat "$tmp/err.txt")"
  if grep -q '^project view' "$tmp/gh.log"; then fail "fewer calls ($form): gh project view was called: $(cat "$tmp/gh.log")"; fi
  want=4; [ "$form" != text ] || want=5 # iteration 141 (#521): one of them is the dependency query
  [ "$(wc -l < "$tmp/gh.log" | tr -d ' ')" = "$want" ] || fail "fewer calls ($form): $(wc -l < "$tmp/gh.log" | tr -d ' ') calls, $want expected: $(cat "$tmp/gh.log")"
  [ "$(grep -c '^deps 2 3 10$' "$tmp/gh.log")" = 1 ] || fail "fewer calls ($form): not one dependency call for #2, #3 and #10: $(cat "$tmp/gh.log")"
  grep -q '^api graphql .* -f o=acme -F n=1$' "$tmp/gh.log" || fail "fewer calls ($form): the page query is not called with -f o=acme -F n=1: $(cat "$tmp/gh.log")"
done
# three pages of the board: 2 calls, one per page and the dependency query
mkdir "$tmp/pages3"
cp "$FIX/a/items.json" "$FIX/a/prs.json" "$tmp/pages3/"
page_json() { # page_json <n> <hasNextPage> <cursor>
  printf '{"data":{"repositoryOwner":{"projectV2":{"items":{"pageInfo":{"hasNextPage":%s,"endCursor":"%s"},"nodes":[{"createdAt":"2026-10-01T09:00:00Z","content":{"number":%s,"timelineItems":{"nodes":[]}}}]}}}}}\n' "$2" "$3" "$1"
}
page_json 1 true c1 > "$tmp/pages3/page1.json"; page_json 2 true c2 > "$tmp/pages3/page2.json"; page_json 3 false c3 > "$tmp/pages3/page3.json"
rm -f "$tmp/gh.log.pages"; : > "$tmp/gh.log"; base_sync "$tmp/work"
set +e
(cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$tmp/pages3" GH_PAGES_DIR="$tmp/pages3" GH_LOG="$tmp/gh.log" NIGHTMILL_NOW=$NOW bash "$S" --porcelain) > "$tmp/out.txt" 2> "$tmp/err.txt"
code=$?
set -e
[ "$code" = 0 ] || fail "three pages: exit code $code: $(cat "$tmp/err.txt")"
[ "$(wc -l < "$tmp/gh.log" | tr -d ' ')" = 6 ] || fail "three pages: not 2 + 3 + 1 calls: $(cat "$tmp/gh.log")"
[ "$(grep -c '^deps 2 3 10$' "$tmp/gh.log")" = 1 ] || fail "three pages: not one dependency call for #2, #3 and #10: $(cat "$tmp/gh.log")"
[ "$(grep -c '^api graphql ' "$tmp/gh.log")" = 3 ] || fail "three pages: not three page queries: $(cat "$tmp/gh.log")"
[ "$(grep -c -- '-f after=c1' "$tmp/gh.log")" = 1 ] && [ "$(grep -c -- '-f after=c2' "$tmp/gh.log")" = 1 ] || fail "three pages: the cursors are not passed: $(cat "$tmp/gh.log")"
if grep -q '^project view' "$tmp/gh.log"; then fail "three pages: gh project view was called"; fi
# an owner without that project: no items object
mkdir "$tmp/noboard"
cp "$FIX/a/items.json" "$FIX/a/prs.json" "$tmp/noboard/"
printf '{"data":{"repositoryOwner":{"projectV2":null}}}\n' > "$tmp/noboard/ages.json"
for form in porcelain json text; do
  fargs=(); case "$form" in text) ;; *) fargs=("--$form") ;; esac
  run_in "$tmp/work" a ${fargs[@]+"${fargs[@]}"}
  base_sync "$tmp/work"; : > "$tmp/gh.log"
  set +e
  (cd "$tmp/work" && PATH="$tmp/bin:$PATH" GH_FIX="$tmp/noboard" GH_LOG="$tmp/gh.log" NIGHTMILL_NOW=$NOW bash "$S" ${fargs[@]+"${fargs[@]}"}) > "$tmp/out.txt" 2> "$tmp/err.txt"
  code=$?
  set -e
  [ "$code" = 2 ] || fail "no board ($form): exit code $code"
  [ "$(cat "$tmp/err.txt")" = "status.sh: gh api graphql did not give the items of project 1 of acme" ] || fail "no board ($form): standard error is [$(cat "$tmp/err.txt")]"
  [ ! -s "$tmp/out.txt" ] || fail "no board ($form): standard output is not empty"
done
markers a

echo "== the ages of a second page reach the output (iteration 134, #161)"
# fixtures/status/a-pages: the nodes of a/ages.json, items 1 to 9 on page 1 and the rest on page 2
markers a
rm -f "$tmp/gh.log.pages"
export GH_PAGES_DIR="$FIX/a-pages"
run_in "$tmp/work" a --porcelain
unset GH_PAGES_DIR
[ "$code" = 0 ] || fail "two pages: exit code $code: $(cat "$tmp/err.txt")"
expect "two pages" "$FIX/a/expected-porcelain.txt"
[ "$(wc -l < "$tmp/gh.log" | tr -d ' ')" = 5 ] || fail "two pages: not 5 gh calls: $(cat "$tmp/gh.log")"
[ "$(grep -c '^deps 2 3 10$' "$tmp/gh.log")" = 1 ] || fail "two pages: not one dependency call for #2, #3 and #10: $(cat "$tmp/gh.log")"
# the control: page 1 alone gives another output, so the second page is what the comparison above needs
mkdir "$tmp/one-page"
sed 's/"hasNextPage":true/"hasNextPage":false/' "$FIX/a-pages/page1.json" > "$tmp/one-page/page1.json"
rm -f "$tmp/gh.log.pages"
export GH_PAGES_DIR="$tmp/one-page"
run_in "$tmp/work" a --porcelain
unset GH_PAGES_DIR
[ "$code" = 0 ] || fail "page 1 alone: exit code $code: $(cat "$tmp/err.txt")"
if cmp -s "$FIX/a/expected-porcelain.txt" "$tmp/out.txt"; then fail "page 1 alone gives the output of both pages, so the two-page case proves nothing"; fi
markers a

echo "== the lint notices a status script that changes the board"
# Only the section runs (--status-wired), on a copy that holds only what it reads (#631). On a failure of the
# unchanged copy the lint's FAIL: lines (else its whole output) follow, so a CI log names the rule (#217).
cp_dir="$tmp/repocopy"
for f in tests/lint.sh skills/status/SKILL.md scripts/status.sh scripts/lib/status.awk tests/smoke-status.sh README.md; do
  mkdir -p "$cp_dir/$(dirname "$f")"; cp "$here/$f" "$cp_dir/$f"
done
if ! out=$(cd "$cp_dir" && bash tests/lint.sh --status-wired 2>&1); then
  fail "the lint fails on an unchanged copy of the repository
$(printf '%s\n' "$out" | grep 'FAIL:' || printf '%s\n' "$out")"
fi
printf '
gh project item-edit --id x
' >> "$cp_dir/scripts/status.sh"
# Only an exit of 1 with the section's header and its FAIL: line counts as the section noticing the defect (#631).
set +e
out=$(cd "$cp_dir" && bash tests/lint.sh --status-wired 2>&1); rc=$?
set -e
[ "$rc" = 1 ] || fail "the lint did not fail with exit 1 on a status script with gh project item-edit (exit $rc): $out"
case "
$out
" in *"
== status is wired
"*) ;; *) fail "the lint did not run its status section: $out" ;; esac
case "
$out
" in *"
FAIL: scripts/status.sh changes something; /status only reads
"*) ;; *) fail "the lint did not name the script: $out" ;; esac

echo "STATUS OK"
