#!/usr/bin/env bash
# tests/smoke-slot.sh - slot.sh against a throwaway repository: status, take (with warm-up and
# port hints), a full board, the lockfile-hash skip, abandon, and the automatic release of a slot whose pull
# request has merged (--reap and the first step of every take), with --release, against a fake gh, and the
# capacity command (--capacity: the slot count and the agent limit changed during a session), the reports
# (--report) and the claim of a take (iteration 34: a take claims its slot with a marker in the state "taking"
# before it fetches, switches or warms up; two takes get different slots; a failed take puts its slot back; a
# dead claim is freed only by --abandon), and the interruption of a take (iteration 36: INT or TERM after the claim
# puts the slot back and says so; a killed take leaves a dead claim), and the Behind line of a take that reuses a
# local branch more than 20 commits behind its base ref (iteration 95).
set -euo pipefail
# The cases grep git's and the system's messages in English (bug #504): pin the locale for the whole file.
export LC_ALL=C LANGUAGE=C
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-slot.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
S="$here/scripts/slot.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

# A fake gh, first on the PATH for the whole test: it answers "pr list" from $GH_FIX/merged.txt (rows of
# branch TAB number TAB head commit, then (iteration 41) TAB createdAt TAB mergedAt TAB the closing issue numbers
# joined by commas, all three optional; --state merged only, an open query gives an empty list), logs every call to
# $GH_LOG and fails when GH_FAIL is set. With -q it prints the first number, as gh does for '.[0].number'. With
# --json it prints the requested fields among number, headRefOid, createdAt, mergedAt and closingIssuesReferences.
mkdir -p "$tmp/bin" "$tmp/fix"
: > "$tmp/fix/merged.txt"
: > "$tmp/gh.log"
cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
if [ -n "${GH_FAIL:-}" ]; then echo "HTTP 401: bad credentials" >&2; exit 1; fi
[ "$1 $2" = "pr list" ] || { echo "unexpected gh call: $*" >&2; exit 1; }
state=""; head=""; expr=""; fields="number,headRefOid"
while [ $# -gt 0 ]; do
  case "$1" in --state) state=$2; shift ;; --head) head=$2; shift ;; -q) expr=$2; shift ;; --json) fields=$2; shift ;; esac
  shift
done
if [ "$state" != merged ]; then echo "[]"; exit 0; fi
rows=$(awk -F'\t' -v h="$head" '$1 == h' "$GH_FIX/merged.txt")
if [ -n "$expr" ]; then printf '%s\n' "$rows" | head -1 | cut -f2; exit 0; fi
out="["; sep=""
while IFS=$'\t' read -r b n o c m i; do
  [ -n "$b" ] || continue
  obj=""; osep=""
  for fld in $(printf '%s\n' "$fields" | tr ',' ' '); do
    case "$fld" in
      number) val="$n" ;;
      headRefOid) val="\"$o\"" ;;
      createdAt) val="\"${c:-}\"" ;;
      mergedAt) val="\"${m:-}\"" ;;
      closingIssuesReferences)
        val="["; isep=""
        for k in $(printf '%s\n' "${i:-}" | tr ',' ' '); do
          val="$val$isep{\"id\":\"I_$k\",\"number\":$k,\"repository\":{\"name\":\"widgets\",\"owner\":{\"login\":\"acme\"}},\"url\":\"https://example.invalid/issues/$k\"}"; isep=","
        done
        val="$val]" ;;
      *) continue ;;
    esac
    obj="$obj$osep\"$fld\":$val"; osep=","
  done
  out="$out$sep{$obj}"; sep=","
done <<<"$rows"
echo "$out]"
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" GH_FIX="$tmp/fix" GH_LOG="$tmp/gh.log"

git init -q --bare "$tmp/origin.git"
git init -q -b main "$tmp/work"
cd "$tmp/work"
git config core.autocrlf false
mkdir -p .claude client
cat > .claude/nightmill.json <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "verification": { "check": "true" },
  "git": { "baseBranch": "main" },
  "worktrees": {
    "root": "../wt",
    "slots": 2,
    "ports": { "server": 8100 },
    "warmup": [ { "dir": "client", "command": "echo warm > warmed.txt", "lockfile": "client/lock.txt" } ],
    "runHints": [ "PORT={port.server} slot {slot}" ]
  }
}
EOF
echo v1 > client/lock.txt
echo warmed.txt > .gitignore
git add -A
git -c user.name=t -c user.email=t@example.invalid commit -qm init
git remote add origin "$tmp/origin.git"
git push -q origin main
# iteration 48: the config comes from the base branch (origin/HEAD, then git.baseBranch)
git remote set-head origin main

echo "== status before anything"
# Output is captured first: with pipefail, grep -q closing the pipe early would fail the pipeline.
grep -q 'slot 1  not created yet free' <<<"$(bash "$S" --status)" || fail "initial status"

echo "== take slot 1"
out=$(bash "$S" --take feat/a)
grep -q "Slot 1 is yours" <<<"$out" || fail "take did not report slot 1"
grep -q "port server: 8101" <<<"$out" || fail "port hint"
grep -q "PORT=8101 slot 1" <<<"$out" || fail "run hint placeholders"
[ -f "$tmp/wt/slot-1/client/warmed.txt" ] || fail "warm-up did not run"
[ "$(git -C "$tmp/wt/slot-1" branch --show-current)" = "feat/a" ] || fail "branch in slot 1"
[ -f "$tmp/wt/.slots/slot-1.json" ] || fail "marker"

echo "== take slot 2, third take fails"
grep -q "Slot 2 is yours" <<<"$(bash "$S" --take feat/b)" || fail "take slot 2"
if bash "$S" --take feat/c 2>/dev/null; then fail "third take should fail"; fi
grep -q 'busy: feat/a' <<<"$(bash "$S" --status)" || fail "status shows slot 1 busy"

echo "== --porcelain: one tab separated line per slot"
T=$'\t'
porc=$(bash "$S" --status --porcelain)
case "$porc" in
  "1${T}busy${T}feat/a${T}"*) ;;
  *) fail "porcelain line for slot 1: $porc" ;;
esac
[ "$(printf '%s\n' "$porc" | sed -n 2p | cut -f1-3)" = "2${T}busy${T}feat/b" ] || fail "porcelain line for slot 2: $porc"
[ "$(printf '%s\n' "$porc" | wc -l | tr -d ' ')" = 2 ] || fail "porcelain line count: $porc"
grep -q 'slots = 2' <<<"$(bash "$S" --status)" || fail "status without --porcelain changed"

echo "== warm-up skipped while the lockfile is unchanged"
bash "$S" --abandon 1 >/dev/null
rm "$tmp/wt/slot-1/client/warmed.txt"
bash "$S" --take feat/d >/dev/null
[ ! -f "$tmp/wt/slot-1/client/warmed.txt" ] || fail "warm-up ran again although the lockfile hash is unchanged"

echo "== WORKER_SLOTS overrides the count"
grep -q 'slot 3' <<<"$(WORKER_SLOTS=3 bash "$S" --status)" || fail "WORKER_SLOTS override"

echo "== abandon both"
bash "$S" --abandon 1 >/dev/null
bash "$S" --abandon 2 >/dev/null
grep -q 'slot 2  ready           free' <<<"$(bash "$S" --status)" || fail "slot 2 free after abandon"
[ "$(bash "$S" --status --porcelain)" = "$(printf '1\tfree\n2\tfree')" ] || fail "porcelain after abandon"

echo "== automatic release"
G() { git -C "$1" -c user.name=t -c user.email=t@example.invalid "${@:2}"; }
# prepare <n> <branch>: take slot n on the branch, commit one file there and push it; the tip is left in $tip
prepare() {
  local n=$1 b=$2 d="$tmp/wt/slot-$1"
  bash "$S" --take "$b" --slot "$n" >/dev/null 2>&1
  echo "$b" > "$d/work.txt"
  G "$d" add -A
  G "$d" commit -qm "work on $b"
  git -C "$d" push -q origin "$b" 2>/dev/null
  tip=$(git -C "$d" rev-parse HEAD)
}
merged() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$tmp/fix/merged.txt"; } # branch number commit
reset_gh() { : > "$tmp/fix/merged.txt"; : > "$tmp/gh.log"; }
marker() { echo "$tmp/wt/.slots/slot-$1.json"; }
cleanup() { local n; for n in 1 2; do if [ -f "$(marker "$n")" ]; then bash "$S" --abandon "$n" >/dev/null; fi; done; }
freed1="Slot 1 is free (was feat/m1, PR #12), released automatically."

# 1 merged and clean is freed by --reap
reset_gh; prepare 1 feat/m1; merged feat/m1 12 "$tip"
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "$freed1" ] || fail "reap: wrong output: $out"
[ ! -f "$(marker 1)" ] || fail "reap: the marker is still there"
[ -z "$(git -C "$tmp/wt/slot-1" branch --show-current)" ] || fail "reap: the slot is not detached"
[ "$(git -C "$tmp/wt/slot-1" rev-parse HEAD)" = "$(git -C "$tmp/work" rev-parse origin/main)" ] || fail "reap: the slot is not on origin/main"
if git -C "$tmp/work" show-ref --verify --quiet refs/heads/feat/m1; then fail "reap: the local branch is still there"; fi
git -C "$tmp/origin.git" show-ref --verify --quiet refs/heads/feat/m1 || fail "reap: the remote branch is gone"
grep -q 'slot 1  ready           free' <<<"$(bash "$S" --status)" || fail "reap: status does not show slot 1 free"

# 2 a take frees it first; without a freeable slot the same take still fails
# (the pull request only counts as merged after both slots are prepared: every take, preparing included, frees
# merged slots first)
reset_gh; prepare 1 feat/m2; tip1=$tip; prepare 2 feat/live; merged feat/m2 13 "$tip1"
out=$(bash "$S" --take feat/x 2>/dev/null)
a=$(printf '%s\n' "$out" | { grep -n 'released automatically' || true; } | head -1 | cut -d: -f1)
b=$(printf '%s\n' "$out" | { grep -n 'Slot 1 is yours' || true; } | head -1 | cut -d: -f1)
{ [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; } || fail "take: the freed line has to come before the take's own output: $out"
grep -qF 'Slot 1 is free (was feat/m2, PR #13), released automatically.' <<<"$out" || fail "take: wrong freed line: $out"
[ "$(git -C "$tmp/wt/slot-1" branch --show-current)" = "feat/x" ] || fail "take: slot 1 is not on feat/x"
cleanup
reset_gh; prepare 1 feat/n1; prepare 2 feat/n2
if bash "$S" --take feat/y >/dev/null 2>"$tmp/err.txt"; then fail "take with nothing freeable should fail"; fi
grep -q 'all 2 slots are busy' "$tmp/err.txt" || fail "take with nothing freeable: wrong message: $(cat "$tmp/err.txt")"
cleanup

# 3 uncommitted files keep it busy, and gh is not asked about that slot
reset_gh; prepare 1 feat/m3; merged feat/m3 14 "$tip"; echo x > "$tmp/wt/slot-1/untracked.txt"
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "No slot freed." ] || fail "dirty: wrong output: $out"
[ -f "$(marker 1)" ] || fail "dirty: the marker is gone"
git -C "$tmp/work" show-ref --verify --quiet refs/heads/feat/m3 || fail "dirty: the branch is gone"
if grep -q 'feat/m3' "$tmp/gh.log"; then fail "dirty: gh was asked about a slot with uncommitted files"; fi
rm "$tmp/wt/slot-1/untracked.txt"; cleanup

# 4 no merged pull request (an open or closed-unmerged one looks the same to the merged query)
reset_gh; prepare 1 feat/m4
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "No slot freed." ] || fail "no merged PR: wrong output: $out"
[ -f "$(marker 1)" ] || fail "no merged PR: the marker is gone"
cleanup

# 5 work after the merge keeps it busy, the newer commit is not lost
reset_gh; prepare 1 feat/m5; merged feat/m5 15 "$tip"
echo more > "$tmp/wt/slot-1/more.txt"; G "$tmp/wt/slot-1" add -A; G "$tmp/wt/slot-1" commit -qm "after the merge"
newer=$(git -C "$tmp/wt/slot-1" rev-parse HEAD)
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "No slot freed." ] || fail "work after the merge: wrong output: $out"
[ -f "$(marker 1)" ] || fail "work after the merge: the marker is gone"
[ "$(git -C "$tmp/work" rev-parse refs/heads/feat/m5)" = "$newer" ] || fail "work after the merge: the branch lost its newer commit"
cleanup

# 6 a reused branch name: the merged pull request's head is not on this branch at all
reset_gh; prepare 1 feat/m6; merged feat/m6 16 "$(git -C "$tmp/work" rev-parse origin/main)"
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "No slot freed." ] || fail "reused branch name: wrong output: $out"
[ -f "$(marker 1)" ] || fail "reused branch name: the marker is gone"
cleanup

# 7 gh failing keeps it busy, says so on standard error and does not break a take
reset_gh; prepare 1 feat/m7; merged feat/m7 17 "$tip"
set +e; out=$(GH_FAIL=1 bash "$S" --reap 2>"$tmp/err.txt"); rc=$?; set -e
[ "$rc" = 0 ] || fail "gh failing: --reap exited $rc"
[ "$out" = "No slot freed." ] || fail "gh failing: wrong output: $out"
grep -q '^slot 1: not checked for a merged PR (' "$tmp/err.txt" || fail "gh failing: no note on standard error: $(cat "$tmp/err.txt")"
[ -f "$(marker 1)" ] || fail "gh failing: the marker is gone"
GH_FAIL=1 bash "$S" --take feat/z >/dev/null 2>&1 || fail "gh failing: a take with a free slot failed"
[ "$(git -C "$tmp/wt/slot-2" branch --show-current)" = "feat/z" ] || fail "gh failing: the take did not use slot 2"
cleanup

# 8 --status is read-only: no gh call, no marker change
reset_gh; prepare 1 feat/m8; merged feat/m8 18 "$tip"; : > "$tmp/gh.log"
before=$(cat "$(marker 1)")
bash "$S" --status >/dev/null; bash "$S" --status --porcelain >/dev/null
[ ! -s "$tmp/gh.log" ] || fail "status asked gh: $(cat "$tmp/gh.log")"
[ "$(cat "$(marker 1)")" = "$before" ] || fail "status changed the marker"
cleanup

# 9 --release and --abandon are unchanged
reset_gh; prepare 1 feat/m9; merged feat/m9 19 "$tip"
out=$(bash "$S" --release 1 2>/dev/null | tail -n 1) # the line before it is git's own "Deleted branch" message
[ "$out" = "Slot 1 is free (was feat/m9, PR #19)." ] || fail "release: wrong output: $out"
prepare 1 feat/m9b
if bash "$S" --release 1 >/dev/null 2>"$tmp/err.txt"; then fail "release without a merged PR should fail"; fi
grep -q 'no merged PR for feat/m9b. Merge it first, or free the slot with --abandon 1.' "$tmp/err.txt" || fail "release: wrong refusal: $(cat "$tmp/err.txt")"
out=$(bash "$S" --abandon 1)
[ "$out" = "Slot 1 is free (was feat/m9b; the local branch is kept, delete it yourself if unwanted)." ] || fail "abandon: wrong output: $out"

# 10 the marker format is unchanged: the keys slot, branch and since, in that order
reset_gh; prepare 1 feat/m10
[ "$(grep -o '"[a-z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":' ] || fail "marker keys: $(cat "$(marker 1)")"
cleanup

# 11 a marker without a worktree is left alone and does not stop the run
reset_gh
printf '{\n  "slot": 3,\n  "branch": "feat/ghost",\n  "since": "2026-01-01T00:00:00"\n}\n' > "$tmp/wt/.slots/slot-3.json"
set +e; out=$(WORKER_SLOTS=3 bash "$S" --reap 2>/dev/null); rc=$?; set -e
[ "$rc" = 0 ] && [ "$out" = "No slot freed." ] || fail "marker without a worktree: exit $rc, output: $out"
[ -f "$tmp/wt/.slots/slot-3.json" ] || fail "marker without a worktree: the marker was removed"
rm -f "$tmp/wt/.slots/slot-3.json"

# 12 nothing to free
reset_gh
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "No slot freed." ] || fail "nothing to free: wrong output: $out"
[ ! -s "$tmp/gh.log" ] || fail "nothing to free: gh was asked: $(cat "$tmp/gh.log")"

echo "== capacity"
# --capacity (iteration 22): the slot count and the agent limit, set during a session in <root>/.slots/capacity.json
C="$tmp/wt/.slots/capacity.json"
CFG="$tmp/work/.claude/nightmill.json"
# pubcfg: commit the config file in the main checkout and push it to origin main, so the slot script reads it from the base
pubcfg() {
  git -C "$tmp/work" diff --quiet -- .claude/nightmill.json && return 0
  git -C "$tmp/work" add .claude/nightmill.json
  git -C "$tmp/work" -c user.name=t -c user.email=t@example.invalid commit -qm "config"
  git -C "$tmp/work" fetch -q origin main
  git -C "$tmp/work" -c user.name=t -c user.email=t@example.invalid rebase -q origin/main
  git -C "$tmp/work" push -q origin main
}
cp "$CFG" "$tmp/cfg-before.json"
nl=$'\n'
show() { bash "$S" --capacity "$@"; }
reset_gh; rm -f "$C"

# 1 no value prints the numbers
out=$(show)
[ "$out" = "slots: 2 (config)${nl}agents: 2 (default)" ] || fail "capacity show: $out"
out=$(WORKER_SLOTS=4 bash "$S" --capacity)
[ "$out" = "slots: 4 (WORKER_SLOTS; config 2)${nl}agents: 2 (default)" ] || fail "capacity show with WORKER_SLOTS: $out"
[ ! -e "$C" ] || fail "showing wrote capacity.json"

# 2 set prints one line and keeps the file; the tracked config is not edited
out=$(show --slot-count 3 --agent-limit 3)
[ "$out" = "capacity: slots 2 -> 3, agents 2 -> 3" ] || fail "capacity set: $out"
grep -q '^  "slots": 3,$' "$C" || fail "capacity.json has no slots 3: $(cat "$C")"
grep -q '^  "maxAgents": 3,$' "$C" || fail "capacity.json has no maxAgents 3: $(cat "$C")"
grep -q '^  "since": "[0-9-]*T[0-9:]*"$' "$C" || fail "capacity.json has no since: $(cat "$C")"
cmp -s "$CFG" "$tmp/cfg-before.json" || fail "the config file was edited"
[ -z "$(git -C "$tmp/work" status --porcelain)" ] || fail "the checkout is not clean after a set"
out=$(show)
[ "$out" = "slots: 3 (live; config 2)${nl}agents: 3 (live; config 2)" ] || fail "capacity show after set: $out"
out=$(show --agent-limit 4)
[ "$out" = "capacity: agents 3 -> 4" ] || fail "capacity set agents only: $out"
[ "$(show | head -n 1)" = "slots: 3 (live; config 2)" ] || fail "setting the agent limit changed the slot count"
out=$(show --slot-count 3)
[ "$out" = "capacity: slots 3 (unchanged)" ] || fail "capacity set unchanged: $out"
show --agent-limit 3 >/dev/null

# 3 raising makes the new slot available; its worktree is created by the take
[ ! -d "$tmp/wt/slot-3" ] || fail "slot 3 exists before it was taken"
for i in 1 2 3; do
  grep -q "Slot $i is yours" <<<"$(bash "$S" --take "feat/c$i" 2>/dev/null)" || fail "raised count: take $i did not get slot $i"
done
[ -d "$tmp/wt/slot-3" ] || fail "the take did not create the worktree of slot 3"

# 4 lowering never touches a busy slot: it is retiring until released
m2=$(cat "$(marker 2)"); m3=$(cat "$(marker 3)")
h2=$(git -C "$tmp/wt/slot-2" rev-parse HEAD); h3=$(git -C "$tmp/wt/slot-3" rev-parse HEAD)
out=$(show --slot-count 1)
[ "$out" = "capacity: slots 3 -> 1" ] || fail "capacity lower: $out"
[ "$(cat "$(marker 2)")" = "$m2" ] && [ "$(cat "$(marker 3)")" = "$m3" ] || fail "lowering changed a marker"
[ "$(git -C "$tmp/wt/slot-2" rev-parse HEAD)" = "$h2" ] && [ "$(git -C "$tmp/wt/slot-3" rev-parse HEAD)" = "$h3" ] || fail "lowering changed a worktree"
[ "$(git -C "$tmp/wt/slot-3" branch --show-current)" = "feat/c3" ] || fail "lowering switched slot 3"
st=$(bash "$S" --status)
grep -q '^slots = 1  root = ' <<<"$st" || fail "status header after lowering: $st"
grep -q '^capacity: slots 1 (live; config 2), agents 3 (live; config 2)$' <<<"$st" || fail "status capacity line: $st"
grep -q '^slot 2  ready           busy: feat/c2 since .* (retiring)$' <<<"$st" || fail "status: slot 2 is not retiring: $st"
grep -q '^slot 3  ready           busy: feat/c3 since .* (retiring)$' <<<"$st" || fail "status: slot 3 is not retiring: $st"
grep -q '^slot 1 .*busy: feat/c1 since [0-9T:-]*$' <<<"$st" || fail "status: slot 1 must not be retiring: $st"
porc=$(bash "$S" --status --porcelain)
[ "$(printf '%s\n' "$porc" | wc -l | tr -d ' ')" = 3 ] || fail "porcelain after lowering: $porc"
[ "$(printf '%s\n' "$porc" | sed -n 1p | cut -f5)" = "" ] || fail "porcelain: slot 1 has a fifth field: $porc"
[ "$(printf '%s\n' "$porc" | sed -n 2p | cut -f1-3,5)" = "2${T}busy${T}feat/c2${T}retiring" ] || fail "porcelain: slot 2: $porc"
[ "$(printf '%s\n' "$porc" | sed -n 3p | cut -f1-3,5)" = "3${T}busy${T}feat/c3${T}retiring" ] || fail "porcelain: slot 3: $porc"
if bash "$S" --take feat/c9 >/dev/null 2>"$tmp/err.txt"; then fail "a take above the lowered count should fail"; fi
grep -q 'all 1 slots are busy' "$tmp/err.txt" || fail "take after lowering: wrong message: $(cat "$tmp/err.txt")"
merged feat/c3 23 "$h3"; merged feat/c2 22 "$h2"
bash "$S" --release 3 >/dev/null 2>&1 || fail "releasing the retiring slot 3 failed"
porc=$(bash "$S" --status --porcelain)
[ "$(printf '%s\n' "$porc" | cut -f1 | tr '\n' ' ')" = "1 2 " ] || fail "after releasing slot 3: $porc"
bash "$S" --release 2 >/dev/null 2>&1 || fail "releasing the retiring slot 2 failed"
porc=$(bash "$S" --status --porcelain)
[ "$(printf '%s\n' "$porc" | cut -f1 | tr '\n' ' ')" = "1 " ] || fail "after releasing slot 2: $porc"
grep -q '^slot 2' <<<"$(bash "$S" --status)" && fail "a free slot above the count is listed"
[ -d "$tmp/wt/slot-2" ] && [ -d "$tmp/wt/slot-3" ] || fail "a worktree above the count was removed"
reset_gh

# 5 a raised count brings a retired slot back, warm
show --slot-count 3 >/dev/null
porc=$(bash "$S" --status --porcelain)
[ "$(printf '%s\n' "$porc" | sed -n '2,3p')" = "2${T}free${nl}3${T}free" ] || fail "raised again: slots 2 and 3 are not free: $porc"
grep -q "Slot 2 is yours" <<<"$(bash "$S" --take feat/c4 2>/dev/null)" || fail "raised again: slot 2 not taken"
grep -q "Slot 3 is yours" <<<"$(bash "$S" --take feat/c5 2>/dev/null)" || fail "raised again: slot 3 not taken"
for n in 1 2 3; do bash "$S" --abandon "$n" >/dev/null; done

# 6 --reap frees a retiring slot whose pull request has merged
reset_gh; prepare 3 feat/r3; merged feat/r3 24 "$tip"
show --slot-count 1 >/dev/null
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "Slot 3 is free (was feat/r3, PR #24), released automatically." ] || fail "reap of a retiring slot: $out"
[ ! -f "$(marker 3)" ] || fail "reap of a retiring slot: the marker is still there"
reset_gh

# 7 invalid values change nothing and say why
cp "$C" "$tmp/cap-before.json"
for opt in --slot-count --agent-limit; do
  for v in 0 -1 2.5 x "" 100; do
    set +e; bash "$S" --capacity "$opt" "$v" >"$tmp/out.txt" 2>"$tmp/err.txt"; rc=$?; set -e
    [ "$rc" = 1 ] || fail "invalid $opt '$v': exit $rc"
    grep -qxF "capacity: $opt must be a whole number from 1 to 99, got \"$v\"" "$tmp/err.txt" || fail "invalid $opt '$v': message: $(cat "$tmp/err.txt")"
    [ ! -s "$tmp/out.txt" ] || fail "invalid $opt '$v': printed $(cat "$tmp/out.txt")"
    cmp -s "$C" "$tmp/cap-before.json" || fail "invalid $opt '$v' changed capacity.json"
  done
done
if bash "$S" --capacity --slot-count 2 --agent-limit x >/dev/null 2>&1; then fail "a valid value with an invalid one was accepted"; fi
cmp -s "$C" "$tmp/cap-before.json" || fail "a valid value given with an invalid one was written"
rm -f "$C"
if bash "$S" --capacity --slot-count 0 >/dev/null 2>&1; then fail "invalid value without a file was accepted"; fi
[ ! -e "$C" ] || fail "an invalid value created capacity.json"

# 8 --clear
show --slot-count 3 --agent-limit 3 >/dev/null
out=$(show --clear)
[ "$out" = "capacity: cleared (slots 3 -> 2, agents 3 -> 2)" ] || fail "clear: $out"
[ ! -e "$C" ] || fail "clear left capacity.json"
out=$(show --clear)
[ "$out" = "capacity: nothing to clear" ] || fail "second clear: $out"
if bash "$S" --capacity --clear --slot-count 2 >/dev/null 2>"$tmp/err.txt"; then fail "--clear with a value is not a usage error"; fi
grep -q '^usage: ' "$tmp/err.txt" || fail "--clear with a value: no usage line: $(cat "$tmp/err.txt")"
if bash "$S" --capacity --slot-count 2 --slot-count 3 >/dev/null 2>&1; then fail "a value given twice is not a usage error"; fi
[ ! -e "$C" ] || fail "a usage error wrote capacity.json"

# 9 and 10 precedence, shown and in porcelain
[ "$(show --porcelain)" = "slots${T}2${T}config${T}2${nl}agents${T}2${T}default${T}2" ] || fail "porcelain config/default: $(show --porcelain)"
[ "$(WORKER_SLOTS=4 bash "$S" --capacity --porcelain)" = "slots${T}4${T}WORKER_SLOTS${T}2${nl}agents${T}2${T}default${T}2" ] || fail "porcelain WORKER_SLOTS"
out=$(show --porcelain --slot-count 3 --agent-limit 3)
[ "$out" = "slots${T}3${T}live${T}2${nl}agents${T}3${T}live${T}2" ] || fail "porcelain set: $out"
[ "$(WORKER_SLOTS=4 bash "$S" --capacity | head -n 1)" = "slots: 3 (live; config 2)" ] || fail "live does not win over WORKER_SLOTS"
[ "$(WORKER_SLOTS=4 bash "$S" --status --porcelain | wc -l | tr -d ' ')" = 3 ] || fail "--status does not use the live count over WORKER_SLOTS"
show --clear >/dev/null
sed 's/"git": { "baseBranch": "main" },/"git": { "baseBranch": "main" }, "parallel": { "maxAgents": 5 },/' "$tmp/cfg-before.json" > "$CFG"
pubcfg
grep -q '"maxAgents": 5' "$CFG" || fail "the config copy has no maxAgents"
[ "$(show | sed -n 2p)" = "agents: 5 (config)" ] || fail "config does not win over the default: $(show)"
[ "$(show --porcelain | sed -n 2p)" = "agents${T}5${T}config${T}5" ] || fail "porcelain config agents"
show --agent-limit 3 >/dev/null
[ "$(show | sed -n 2p)" = "agents: 3 (live; config 5)" ] || fail "live does not win over the config: $(show)"
[ "$(show --porcelain | sed -n 2p)" = "agents${T}3${T}live${T}5" ] || fail "porcelain live agents over config"
show --clear >/dev/null
cp "$tmp/cfg-before.json" "$CFG"
pubcfg

# 11 an unusable capacity.json is ignored with a note
unusable() { # unusable <content> <expected show output> <reason>
  printf '%s\n' "$1" > "$C"
  out=$(bash "$S" --capacity 2>"$tmp/err.txt")
  [ "$out" = "$2" ] || fail "unusable capacity.json '$1': $out"
  grep -qxF "slot: capacity.json: $3; using the configuration" "$tmp/err.txt" || fail "unusable capacity.json '$1': note: $(cat "$tmp/err.txt")"
}
unusable 'not json' "slots: 2 (config)${nl}agents: 2 (default)" "not valid JSON"
unusable '[1, 2]' "slots: 2 (config)${nl}agents: 2 (default)" "not an object"
unusable '{ "slots": "x" }' "slots: 2 (config)${nl}agents: 2 (default)" "slots is not a whole number from 1 to 99"
unusable '{ "slots": 0, "maxAgents": 3 }' "slots: 2 (config)${nl}agents: 3 (live; config 2)" "slots is not a whole number from 1 to 99"
printf 'not json\n' > "$C"
grep -q "Slot 1 is yours" <<<"$(bash "$S" --take feat/u 2>/dev/null)" || fail "a take with an unusable capacity.json failed"
bash "$S" --status >/dev/null 2>&1 || fail "a status with an unusable capacity.json failed"
bash "$S" --abandon 1 >/dev/null 2>&1
rm -f "$C"

# 12 nothing else changed: the marker keys, and no capacity.json without --capacity
reset_gh; prepare 1 feat/m12
[ "$(grep -o '"[a-z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":' ] || fail "marker keys after capacity: $(cat "$(marker 1)")"
[ ! -e "$C" ] || fail "a take wrote capacity.json"
cleanup
if bash "$S" --slot-count 3 >/dev/null 2>&1; then fail "--slot-count without --capacity is not a usage error"; fi

echo "== reports"
# --report (iteration 23): the skill, the role, the step and the time of the last report in the slot's marker, and
# --status --porcelain with the agent state (running, stalled, unknown) and the reported fields
reset_gh
S1="$tmp/wt/.slots"
mtext() { cat "$(marker "$1")"; }
mget() { ( json_load "$(marker "$1")" && json_get "$2" ); } # mget <n> <key>
# shellcheck source=../scripts/lib/json.sh
. "$here/scripts/lib/json.sh"
# rep <arguments>: run slot.sh with them; standard output in $out, standard error in $err, the exit code in $rc
rep() { set +e; out=$(bash "$S" "$@" 2>"$tmp/err.txt"); rc=$?; set -e; err=$(cat "$tmp/err.txt"); }
stamp_re='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}$'
bash "$S" --take feat/r1 --slot 1 >/dev/null 2>&1
t_branch=$(mget 1 branch); t_since=$(mget 1 since)

# 1 a report writes the fields
rep --report tests --slot 1 --skill next --role implementer
[ "$rc" = 0 ] || fail "report: exit $rc: $err"
[ -z "$out" ] && [ -z "$err" ] || fail "report printed something: $out / $err"
[ "$(grep -o '"[a-z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":"skill":"role":"step":"reported":' ] || fail "report: marker keys: $(mtext 1)"
[ "$t_branch" = feat/r1 ] && [ "$(mget 1 branch)" = "$t_branch" ] && [ "$(mget 1 since)" = "$t_since" ] && [ "$(mget 1 slot)" = 1 ] || fail "report: slot, branch or since changed: $(mtext 1)"
[ "$(mget 1 skill)/$(mget 1 role)/$(mget 1 step)" = next/implementer/tests ] || fail "report: skill, role, step: $(mtext 1)"
r1=$(mget 1 reported)
[[ "$r1" =~ $stamp_re ]] || fail "report: reported has not the form YYYY-MM-DDTHH:MM:SS: $r1"
want=$(printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "%s",\n  "skill": "next",\n  "role": "implementer",\n  "step": "tests",\n  "reported": "%s"\n}' "$t_since" "$r1")
[ "$(mtext 1)" = "$want" ] || fail "report: the marker text: $(mtext 1)"
[ "$(tail -c 1 "$(marker 1)" | od -An -c | tr -d ' ')" = '\n' ] || fail "report: the marker does not end with a newline"
if grep -q $'\r' "$(marker 1)"; then fail "report: the marker is not LF"; fi
[ ! -e "$S1/slot-1.report.tmp" ] || fail "report: the temporary file is left"

# 2 a second report replaces the step and the time and keeps since
printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "%s",\n  "skill": "next",\n  "role": "implementer",\n  "step": "tests",\n  "reported": "2020-01-01T00:00:00"\n}\n' "$t_since" > "$(marker 1)"
rep --report check --slot 1 --skill next --role implementer
[ "$rc" = 0 ] || fail "second report: exit $rc: $err"
[ "$(mget 1 step)" = check ] || fail "second report: step: $(mtext 1)"
[ "$(mget 1 reported)" != "2020-01-01T00:00:00" ] && [[ "$(mget 1 reported)" =~ $stamp_re ]] || fail "second report: reported: $(mtext 1)"
[ "$(mget 1 since)" = "$t_since" ] || fail "second report: since changed: $(mtext 1)"

# 3 refusals change nothing
before=$(mtext 1)
refused() { # refused <expected standard error> <arguments...>; "usage" for the usage line
  local want=$1; shift
  rep "$@"
  [ "$rc" = 1 ] || fail "refusal ($*): exit $rc"
  if [ "$want" = usage ]; then
    [[ "$err" == "usage: "* ]] || fail "refusal ($*): no usage line: $err"
  else
    [ "$err" = "$want" ] || fail "refusal ($*): message: $err"
  fi
  [ -z "$out" ] || fail "refusal ($*): printed $out"
  [ "$(mtext 1)" = "$before" ] || fail "refusal ($*): the marker changed: $(mtext 1)"
  [ ! -e "$S1/slot-1.report.tmp" ] && [ ! -e "$S1/slot-2.report.tmp" ] || fail "refusal ($*): a temporary file is left"
  [ ! -e "$(marker 2)" ] || fail "refusal ($*): a marker of slot 2 was written"
}
long41=$(printf 'a%.0s' $(seq 41)); long40=$(printf 'b%.0s' $(seq 40))
refused "report needs a slot number" --report tests --skill next --role implementer
refused "report needs a slot number" --report tests --slot 0 --skill next --role implementer
refused "slot 2 is not in use" --report tests --slot 2 --skill next --role implementer
for v in "" "a b" "a.b" "$long41" $'a\tb'; do
  refused "report: the step must be 1 to 40 letters, digits or -, got \"$v\"" --report "$v" --slot 1 --skill next --role implementer
done
refused 'report: the skill must be 1 to 40 letters, digits or -, got ""' --report tests --slot 1 --role implementer
refused 'report: the role must be 1 to 40 letters, digits or -, got ""' --report tests --slot 1 --skill next
refused 'report: the skill must be 1 to 40 letters, digits or -, got "n/x"' --report tests --slot 1 --skill n/x --role implementer
refused usage --report tests --slot 1 --skill next --role implementer --status
refused usage --status --skill next
refused usage --role implementer --slot 1
refused usage --report tests --slot 1 --skill next --role implementer --capacity
refused usage --report
cp "$(marker 1)" "$tmp/marker-good.json"
printf 'not json\n' > "$(marker 1)"; before=$(mtext 1)
refused "slot 1: the marker is not valid JSON" --report tests --slot 1 --skill next --role implementer
cp "$tmp/marker-good.json" "$(marker 1)"
rep --report "$long40" --slot 1 --skill fix --role fixer
[ "$rc" = 0 ] && [ "$(mget 1 step)" = "$long40" ] && [ "$(mget 1 skill)/$(mget 1 role)" = fix/fixer ] || fail "a step of 40 characters was refused: $err"

# 4 porcelain carries the fields
rep --report check --slot 1 --skill next --role implementer
r1=$(mget 1 reported)
porc=$(bash "$S" --status --porcelain)
[ "$(printf '%s\n' "$porc" | sed -n 1p)" = "1${T}busy${T}feat/r1${T}${t_since}${T}${T}running${T}next${T}implementer${T}check${T}${r1}${T}${T}" ] || fail "porcelain with a report: $porc"
[ "$(printf '%s\n' "$porc" | sed -n 1p | awk -F '\t' '{ print NF }')" = 12 ] || fail "porcelain: a busy line has not twelve fields: $porc"
[ "$(printf '%s\n' "$porc" | sed -n 2p)" = "2${T}free" ] || fail "porcelain: the free line changed: $porc"

# 5 running and stalled by the default threshold (30 minutes); 2026-11-05T11:30:00 is 1793878200 on the clock of the
# scripts (local time read as UTC)
hand() { # hand <n> <step> <reported> [file]: a seven-key marker written by hand
  printf '{\n  "slot": %s,\n  "branch": "feat/r%s",\n  "since": "2026-11-05T09:00:00",\n  "skill": "next",\n  "role": "implementer",\n  "step": "%s",\n  "reported": "%s"\n}\n' "$1" "$1" "$2" "$3" > "${4:-$(marker "$1")}"
}
agent() { # agent <now> [n]: field 6 of slot n (1) in --status --porcelain with NIGHTMILL_NOW=<now>; stderr in $tmp/err.txt
  NIGHTMILL_NOW=$1 bash "$S" --status --porcelain 2>"$tmp/err.txt" | awk -F '\t' -v n="${2:-1}" '$1 == n { print $6 }'
}
B=1793878200
hand 1 check 2026-11-05T11:30:00
[ "$(agent $((B + 1800)))" = running ] || fail "1800 seconds after the report is not running"
[ "$(agent $((B + 1801)))" = stalled ] || fail "1801 seconds after the report is not stalled"
[ "$(agent $((B - 600)))" = running ] || fail "a report in the future is not running"
[ ! -s "$tmp/err.txt" ] || fail "the default threshold printed: $(cat "$tmp/err.txt")"

# 6 the threshold comes from the config
cp "$CFG" "$tmp/cfg-reports.json"
setcfg() { sed "s/\"slots\": 2,/\"slots\": 2, \"stalledAfterMinutes\": $1,/" "$tmp/cfg-reports.json" > "$CFG"; pubcfg; }
setcfg 5
grep -q '"stalledAfterMinutes": 5,' "$CFG" || fail "the config copy has no stalledAfterMinutes"
[ "$(agent $((B + 300)))" = running ] || fail "threshold 5: 300 seconds is not running"
[ "$(agent $((B + 301)))" = stalled ] || fail "threshold 5: 301 seconds is not stalled"

# 7 an unusable threshold falls back to 30
warn="slot: worktrees.stalledAfterMinutes must be a whole number of at least 1; using 30"
for v in 0 -5 2.5 30.0 '"30"' '"x"' true; do
  setcfg "$v"
  set +e; NIGHTMILL_NOW=$((B + 1800)) bash "$S" --status --porcelain >"$tmp/out.txt" 2>"$tmp/err.txt"; rc=$?; set -e
  [ "$rc" = 0 ] || fail "threshold $v: exit $rc"
  [ "$(cat "$tmp/err.txt")" = "$warn" ] || fail "threshold $v: standard error: $(cat "$tmp/err.txt")"
  [ "$(awk -F '\t' '$1 == 1 { print $6 }' "$tmp/out.txt")" = running ] || fail "threshold $v: 1800 seconds is not running"
  [ "$(agent $((B + 1801)))" = stalled ] || fail "threshold $v: 1801 seconds is not stalled"
done
setcfg null
[ "$(agent $((B + 1800)))" = running ] && [ "$(agent $((B + 1801)))" = stalled ] && [ ! -s "$tmp/err.txt" ] || fail "threshold null: $(cat "$tmp/err.txt")"
cp "$tmp/cfg-reports.json" "$CFG"
pubcfg
[ "$(agent $((B + 1800)))" = running ] && [ "$(agent $((B + 1801)))" = stalled ] && [ ! -s "$tmp/err.txt" ] || fail "no threshold key: $(cat "$tmp/err.txt")"
# without worktrees the root is ../<checkout>-wt and there are two slots
sed '/"worktrees": {/,/^  }/d; s/"git": { "baseBranch": "main" },/"git": { "baseBranch": "main" }/' "$tmp/cfg-reports.json" > "$CFG"
pubcfg
! grep -q worktrees "$CFG" || fail "the config copy still has worktrees"
mkdir -p "$tmp/work-wt/.slots"; hand 1 check 2026-11-05T11:30:00 "$tmp/work-wt/.slots/slot-1.json"
[ "$(agent $((B + 1800)))" = running ] && [ "$(agent $((B + 1801)))" = stalled ] && [ ! -s "$tmp/err.txt" ] || fail "no worktrees: $(cat "$tmp/err.txt")"
rm -rf "$tmp/work-wt"
cp "$tmp/cfg-reports.json" "$CFG"
pubcfg

# 8 the step plays no part
for s in "done" "stopped"; do
  hand 1 "$s" 2026-11-05T11:30:00
  [ "$(agent $((B + 1800)))" = running ] && [ "$(agent $((B + 1801)))" = stalled ] || fail "the step $s changes the agent state"
done

# 9 a marker of the previous version is busy with an unknown step
json_marker 1 feat/r1 2026-11-05T09:00:00 > "$(marker 1)"
line=$(NIGHTMILL_NOW=$B bash "$S" --status --porcelain | sed -n 1p)
[ "$line" = "1${T}busy${T}feat/r1${T}2026-11-05T09:00:00${T}${T}unknown${T}${T}${T}${T}${T}${T}" ] || fail "a three-key marker: $line"
hand 1 check yesterday
[ "$(agent "$B")" = unknown ] || fail "a reported that is not of the form is not unknown"
# a retiring slot (above the count) takes a report too
json_marker 3 feat/r3 2026-11-05T09:00:00 > "$(marker 3)"
rep --report check --slot 3 --skill fix --role fixer
[ "$rc" = 0 ] || fail "report on a retiring slot: $err"
line=$(bash "$S" --status --porcelain | sed -n 3p)
[ "$(printf '%s\n' "$line" | cut -f1-2,5-9)" = "3${T}busy${T}retiring${T}running${T}fix${T}fixer${T}check" ] || fail "a retiring slot with a report: $line"
rm -f "$(marker 3)"

# 11 the take and the human --status are unchanged
hand 1 code 2026-11-05T11:30:00
grep -q '^slot 1  ready           busy: feat/r1 since 2026-11-05T09:00:00$' <<<"$(bash "$S" --status)" || fail "status without --porcelain changed: $(bash "$S" --status)"

# 12 --status stays read-only
hand 2 check 2026-11-05T11:00:00
: > "$tmp/gh.log"; m1=$(mtext 1); m2=$(mtext 2)
bash "$S" --status --porcelain >/dev/null; bash "$S" --status >/dev/null
[ ! -s "$tmp/gh.log" ] || fail "status with reports asked gh: $(cat "$tmp/gh.log")"
[ "$(mtext 1)" = "$m1" ] && [ "$(mtext 2)" = "$m2" ] || fail "status changed a marker with a report"
rm -f "$(marker 2)"

# 10 a reported slot is abandoned, reaped and released as before
out=$(bash "$S" --abandon 1)
[ "$out" = "Slot 1 is free (was feat/r1; the local branch is kept, delete it yourself if unwanted)." ] || fail "abandon of a reported slot: $out"
[ ! -f "$(marker 1)" ] || fail "abandon left the marker of a reported slot"
reset_gh; prepare 1 feat/rm; bash "$S" --report "done" --slot 1 --skill next --role session; merged feat/rm 31 "$tip"
[ "$(mget 1 step)" = "done" ] || fail "the report before the reap"
out=$(bash "$S" --reap 2>/dev/null)
[ "$out" = "Slot 1 is free (was feat/rm, PR #31), released automatically." ] || fail "reap of a reported slot: $out"
[ ! -f "$(marker 1)" ] || fail "reap left the marker of a reported slot"
reset_gh; prepare 1 feat/rl; bash "$S" --report "done" --slot 1 --skill fix --role session; merged feat/rl 32 "$tip"
out=$(bash "$S" --release 1 2>/dev/null | tail -n 1)
[ "$out" = "Slot 1 is free (was feat/rl, PR #32)." ] || fail "release of a reported slot: $out"
[ ! -f "$(marker 1)" ] || fail "release left the marker of a reported slot"
rep --report check --slot 1 --skill next --role implementer
[ "$rc" = 1 ] && [ "$err" = "slot 1 is not in use" ] && [ ! -e "$(marker 1)" ] || fail "a report after the release brought the marker back: $err"
reset_gh

echo "== issue (iteration 79, #203): the take records the issue it works on in the marker"
# slot.sh --take <branch> --issue <n> --kind story|bug writes the keys issue and issueKind after since; --report and
# the claim keep them; a marker without a usable pair has fields 11 and 12 of --status --porcelain empty.
reset_gh
ikeys() { grep -o '"[A-Za-z]*":' "$(marker "$1")" | tr -d '\n'; }
iledger() { if [ -f "$S1/ledger.tsv" ]; then wc -l < "$S1/ledger.tsv" | tr -d ' '; else echo 0; fi; }
ifields() { # ifields <n>: fields 11 and 12 of slot n in --status --porcelain, tab separated
  bash "$S" --status --porcelain 2>/dev/null | awk -F '\t' -v n="$1" '$1 == n { print $11 "\t" $12 }'
}
inf() { bash "$S" --status --porcelain 2>/dev/null | awk -F '\t' -v n="$1" '$1 == n { print NF }'; }

# a take with the pair: exit 0, the marker byte for byte json_marker with the pair
rep --take feat/i1 --slot 1 --skip-warmup --issue 203 --kind story
[ "$rc" = 0 ] || fail "take with an issue: exit $rc: $out / $err"
i_since=$(mget 1 since)
[ "$(mtext 1)" = "$(json_marker 1 feat/i1 "$i_since" 203 story)" ] || fail "take with an issue: the marker text: $(mtext 1)"
[ "$(ikeys 1)" = '"slot":"branch":"since":"issue":"issueKind":' ] || fail "take with an issue: marker keys: $(ikeys 1)"
[ "$(mget 1 issue)" = 203 ] && [ "$(mget 1 issueKind)" = story ] || fail "take with an issue: $(mtext 1)"
grep -q '"issue": 203,' "$(marker 1)" || fail "take with an issue: the issue is not a bare JSON number: $(mtext 1)"
[ "$(ifields 1)" = "203${T}story" ] || fail "take with an issue: fields 11 and 12: $(ifields 1)"
[ "$(inf 1)" = 12 ] || fail "take with an issue: a busy line has not twelve fields: $(bash "$S" --status --porcelain)"
bash "$S" --status --porcelain | awk -F '\t' '$1 == 2 && $2 == "free" && NF == 2 { ok = 1 } END { exit !ok }' || fail "the free line changed: $(bash "$S" --status --porcelain)"

# criterion 3: a report keeps the pair, a second report too, and no pull request exists
rep --report check --slot 1 --skill next --role implementer
[ "$rc" = 0 ] || fail "report with an issue: exit $rc: $err"
[ "$(ikeys 1)" = '"slot":"branch":"since":"issue":"issueKind":"skill":"role":"step":"reported":' ] || fail "report with an issue: marker keys: $(ikeys 1)"
[ "$(mget 1 issue)/$(mget 1 issueKind)" = "203/story" ] || fail "report with an issue: $(mtext 1)"
i_rep=$(mget 1 reported)
[ "$(mtext 1)" = "$(json_marker_report 1 feat/i1 "$i_since" next implementer check "$i_rep" 203 story)" ] || fail "report with an issue: the marker text: $(mtext 1)"
rep --report tests --slot 1 --skill next --role implementer
[ "$rc" = 0 ] && [ "$(mget 1 step)" = tests ] && [ "$(mget 1 issue)/$(mget 1 issueKind)" = "203/story" ] || fail "a second report lost the pair: $(mtext 1)"
[ "$(ifields 1)" = "203${T}story" ] || fail "fields 11 and 12 after a report: $(ifields 1)"

# criterion 6: without its two key lines the marker is byte for byte the text of the previous version
grep -v '"issue' "$(marker 1)" > "$tmp/prev-marker.json"
i_rep=$(mget 1 reported)
[ "$(cat "$tmp/prev-marker.json")" = "$(json_marker_report 1 feat/i1 "$i_since" next implementer tests "$i_rep")" ] || fail "the report without the pair lines is not the previous text: $(cat "$tmp/prev-marker.json")"
cp "$(marker 1)" "$tmp/with-pair.json"
for k in slot branch since skill role step reported state pid; do
  a=$( json_load "$tmp/with-pair.json" && json_get "$k" )
  b=$( json_load "$tmp/prev-marker.json" && json_get "$k" )
  [ "$a" = "$b" ] || fail "json_get $k differs with and without the pair: [$a] [$b]"
done
# a marker of the previous version (a take by hand): fields 11 and 12 empty, and a report writes neither key
json_marker 1 feat/i1 "$i_since" > "$(marker 1)"
[ "$(ifields 1)" = "${T}" ] && [ "$(inf 1)" = 12 ] || fail "a marker of the previous version: fields 11 and 12: [$(ifields 1)]"
rep --report check --slot 1 --skill next --role implementer
[ "$rc" = 0 ] && [ "$(ikeys 1)" = '"slot":"branch":"since":"skill":"role":"step":"reported":' ] || fail "a report on a marker without the pair wrote keys: $(ikeys 1)"
bash "$S" --abandon 1 >/dev/null

# a bug, and a take without the pair writes the three keys of today
rep --take feat/i2 --slot 1 --skip-warmup --issue 12 --kind bug
[ "$rc" = 0 ] && [ "$(mget 1 issue)/$(mget 1 issueKind)" = "12/bug" ] && [ "$(ifields 1)" = "12${T}bug" ] || fail "take of a bug: $rc $(mtext 1)"
bash "$S" --abandon 1 >/dev/null
rep --take feat/i3 --slot 1 --skip-warmup
[ "$rc" = 0 ] && [ "$(ikeys 1)" = '"slot":"branch":"since":' ] && [ "$(ifields 1)" = "${T}" ] || fail "take without the pair: $rc $(ikeys 1)"
bash "$S" --abandon 1 >/dev/null

# decision 3: the refusals exit 1 with the usage line before anything changes
l_before=$(iledger)
irefuse() { # irefuse <arguments...>
  rep "$@"
  [ "$rc" = 1 ] || fail "issue refusal ($*): exit $rc: $out / $err"
  [[ "$err" == "usage: "* ]] || fail "issue refusal ($*): no usage line: $err"
  [ -z "$out" ] || fail "issue refusal ($*): printed $out"
  [ ! -e "$(marker 1)" ] || fail "issue refusal ($*): a marker was written: $(mtext 1)"
  ls "$S1"/slot-1.*.tmp >/dev/null 2>&1 && fail "issue refusal ($*): a temporary file is left"
  [ "$(iledger)" = "$l_before" ] || fail "issue refusal ($*): the ledger changed"
  return 0
}
irefuse --take feat/i4 --slot 1 --skip-warmup --issue 203
irefuse --take feat/i4 --slot 1 --skip-warmup --kind story
irefuse --take feat/i4 --slot 1 --skip-warmup --issue 1 --issue 2 --kind story
irefuse --take feat/i4 --slot 1 --skip-warmup --issue 1 --kind story --kind bug
for v in 0 01 x 1e3 -1 1.5 '' 1234567890; do
  irefuse --take feat/i4 --slot 1 --skip-warmup --issue "$v" --kind story
done
irefuse --take feat/i4 --slot 1 --skip-warmup --issue 5 --kind epic
irefuse --take feat/i4 --slot 1 --skip-warmup --issue 5 --kind ""
irefuse --status --issue 5 --kind story
irefuse --report check --slot 1 --skill next --role implementer --issue 5 --kind story
irefuse --abandon 1 --issue 5 --kind story
irefuse --capacity --issue 5 --kind story
rep --take feat/i5 --slot 1 --skip-warmup --issue 999999999 --kind bug
[ "$rc" = 0 ] && [ "$(mget 1 issue)" = 999999999 ] || fail "the largest issue number was refused: $rc $err"
bash "$S" --abandon 1 >/dev/null

# criterion 4: a marker with an unusable pair shows no number and a report writes neither key
unusable() { # unusable <name> <the lines after since, as JSON text>
  printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "2026-11-05T09:00:00"%s\n}\n' "$2" > "$(marker 1)"
  [ "$(ifields 1)" = "${T}" ] || fail "unusable pair ($1): fields 11 and 12 are [$(ifields 1)]"
  [ "$(inf 1)" = 12 ] || fail "unusable pair ($1): not twelve fields"
  rep --report check --slot 1 --skill next --role implementer
  [ "$rc" = 0 ] || fail "unusable pair ($1): report exit $rc: $err"
  [ "$(ikeys 1)" = '"slot":"branch":"since":"skill":"role":"step":"reported":' ] || fail "unusable pair ($1): the report wrote keys: $(ikeys 1)"
}
unusable "a string" $',\n  "issue": "203",\n  "issueKind": "story"'
unusable "zero" $',\n  "issue": 0,\n  "issueKind": "story"'
unusable "a fraction" $',\n  "issue": 1.5,\n  "issueKind": "story"'
unusable "negative" $',\n  "issue": -4,\n  "issueKind": "bug"'
unusable "too long" $',\n  "issue": 1234567890,\n  "issueKind": "bug"'
unusable "an exponent" $',\n  "issue": 1e3,\n  "issueKind": "bug"'
unusable "a kind that is not one" $',\n  "issue": 203,\n  "issueKind": "epic"'
unusable "a kind that is a number" $',\n  "issue": 203,\n  "issueKind": 5'
unusable "no kind" $',\n  "issue": 203'
unusable "no issue" $',\n  "issueKind": "story"'
rm -f "$(marker 1)"
reset_gh

echo "== run-check (iteration 78, #193): the report time of a slot is refreshed while its check runs"
# slot.sh --run-check --slot N [--affected] runs verification.check in the slot in the foreground and, while it runs,
# rewrites the reported time of the slot's marker every worktrees.reportRefreshMinutes (default 5). The clock of the
# refresher is NIGHTMILL_CLOCK_FILE, which the fake check moves; the only waits are its 1-second ticks and polls of
# at most 50 x 0.1 s. The agent state stays the one rule of --status --porcelain.
reset_gh
# shellcheck source=../scripts/lib/ledger.sh
. "$here/scripts/lib/ledger.sh"
cp "$CFG" "$tmp/cfg-rc-base.json"
FAKE="$tmp/fake-check.sh"
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
# the fake verification.check: FAKE_MODE says what it does with the clock file FAKE_CLOCK and the marker FAKE_MARKER
. "$FAKE_LIB"
[ -z "${FAKE_RAN:-}" ] || : > "$FAKE_RAN"
case "${FAKE_MODE:-}" in
  qout) cat "$FAKE_OUT"; cat "$FAKE_ERR" >&2; echo "$*" > "$FAKE_ARGS"; exit "${FAKE_EXIT:-0}" ;;
  qwait) : > "$FAKE_READY"; for i in $(seq 100); do [ -e "$FAKE_GATE" ] && exit 0; sleep 0.1; done; exit 8 ;;
esac
echo "fake out [$*]"; echo "fake err" >&2
B=$FAKE_B
rep_of() { grep -o '"reported": "[^"]*"' "$FAKE_MARKER" 2>/dev/null | sed 's/^"reported": "//; s/"$//'; }
setclk() { echo "$1" > "$FAKE_CLOCK"; }
want() { # want <epoch>: poll until the reported time is the stamp of that second
  local s i; s=$(ledger_stamp "$1"); s=${s%Z}
  for i in $(seq 50); do [ "$(rep_of)" = "$s" ] && return 0; sleep 0.1; done
  exit 9
}
gate() { local i; for i in $(seq 100); do [ -e "$FAKE_GATE" ] && return 0; sleep 0.1; done; exit 8; }
case "${FAKE_MODE:-}" in
  quick) exit 0 ;;
  refresh) setclk $((B + 60)); want $((B + 60)); setclk $((B + 120)); want $((B + 120)); exit 3 ;;
  gate) setclk $((B + 60)); want $((B + 60)); : > "$FAKE_READY"; gate; : > "$FAKE_DONE"; exit 0 ;;
  cap) setclk $((B + 61)); sleep 1.5; exit 0 ;;
  capwide) setclk $((B + 12000)); want $((B + 12000)); exit 0 ;;
  idle) eval "${FAKE_PRE:-:}"; setclk $((B + 120)); sleep 1.5; exit 4 ;;
  due)
    first=$(rep_of)
    setclk $((B + 299)); sleep 1.5
    [ "$(rep_of)" = "$first" ] || exit 7
    setclk $((B + 300)); want $((B + 300)); exit 0 ;;
esac
exit 0
EOF
B=1793878200
FAKE_MARKER=$(marker 1)
export FAKE_LIB="$here/scripts/lib/ledger.sh" FAKE_CLOCK="$tmp/clock.txt" FAKE_MARKER FAKE_B=$B
export FAKE_GATE="$tmp/gate" FAKE_READY="$tmp/ready" FAKE_DONE="$tmp/fdone" FAKE_RAN="$tmp/ran"
export NIGHTMILL_CLOCK_FILE="$FAKE_CLOCK"
rc_bg=()
rc_stop() { : > "$FAKE_GATE"; local p; for p in ${rc_bg[@]+"${rc_bg[@]}"}; do kill -KILL "$p" 2>/dev/null || true; done; rc_bg=(); }
fail() { rc_stop; echo "FAIL: $*" >&2; exit 1; }
rc_cfg() { # rc_cfg <refresh minutes or none> [minutesPerIssue]: the test config with the fake check; published
  local sedargs=(-e "s|\"check\": \"true\"|\"check\": \"bash $FAKE\"|")
  [ "$1" = none ] || sedargs+=(-e "s/\"slots\": 2,/\"slots\": 2, \"reportRefreshMinutes\": $1,/")
  [ -z "${2:-}" ] || sedargs+=(-e "s/\"maintainer\"/\"limits\": { \"minutesPerIssue\": $2 }, \"maintainer\"/")
  sed "${sedargs[@]}" "$tmp/cfg-rc-base.json" > "$CFG"
  grep -q "bash $FAKE" "$CFG" || fail "run-check: the config copy has no fake check"
  pubcfg
}
rc_start() { # rc_start <mode> [args]: the marker of slot 1 reported at B, the clock at B; the mode's fake check
  export FAKE_MODE=$1; shift
  mkdir -p "$tmp/wt/slot-1"
  hand 1 check "$(ledger_stamp $B | tr -d Z)"
  echo $B > "$FAKE_CLOCK"; rm -f "$FAKE_GATE" "$FAKE_READY" "$FAKE_DONE" "$FAKE_RAN"
  RC_ARGS=("$@")
}
rc_run() { # rc_run: run it in the foreground; $out, $err, $rc
  set +e; out=$(bash "$S" --run-check --slot 1 ${RC_ARGS[@]+"${RC_ARGS[@]}"} 2>"$tmp/err.txt"); rc=$?; set -e; err=$(cat "$tmp/err.txt")
}
rc_poll() { local i; for i in $(seq 50); do [ -e "$1" ] && return 0; sleep 0.1; done; fail "run-check: $1 did not appear"; }
no_tmp() { local f; for f in "$S1"/slot-1.refresh.*.tmp "$S1"/slot-1.report.tmp; do [ ! -e "$f" ] || fail "run-check ($1): a temporary file is left: $f"; done; }
ledger_lines() { if [ -f "$S1/ledger.tsv" ]; then wc -l < "$S1/ledger.tsv" | tr -d ' '; else echo 0; fi; }
stamp78() { ledger_stamp "$1" | tr -d Z; }

echo "-- run-check refreshes (criterion 1)"
rc_cfg 1
rc_start refresh
l0=$(ledger_lines)
rc_run
[ "$rc" = 3 ] || fail "run-check refreshes: exit $rc (want the check's 3): $out / $err"
[ "$out" = "fake out []" ] && [ "$err" = "fake err" ] || fail "run-check refreshes: the output is not the check's alone: [$out] [$err]"
[ "$(mget 1 reported)" = "$(stamp78 $((B + 120)))" ] || fail "run-check refreshes: reported is $(mget 1 reported)"
[ "$(grep -o '"[a-z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":"skill":"role":"step":"reported":' ] || fail "run-check refreshes: marker keys: $(mtext 1)"
want=$(printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "2026-11-05T09:00:00",\n  "skill": "next",\n  "role": "implementer",\n  "step": "check",\n  "reported": "%s"\n}' "$(stamp78 $((B + 120)))")
[ "$(mtext 1)" = "$want" ] || fail "run-check refreshes: only reported may change: $(mtext 1)"
[ "$(tail -c 1 "$(marker 1)" | od -An -c | tr -d ' ')" = '\n' ] || fail "run-check refreshes: no newline at the end"
[ "$(ledger_lines)" = "$l0" ] || fail "run-check refreshes: the ledger got a line"
line=$(NIGHTMILL_NOW=$((B + 120 + 1800)) bash "$S" --status --porcelain | sed -n 1p)
[ "$(printf '%s\n' "$line" | cut -f6)" = running ] || fail "run-check refreshes: not running 1800 s after the last refresh: $line"
no_tmp refreshes

# the pair stays through a refresh (iteration 79, #203)
rc_start refresh
json_marker_report 1 feat/r1 2026-11-05T09:00:00 next implementer check "$(stamp78 $B)" 203 story > "$(marker 1)"
rc_run
[ "$rc" = 3 ] || fail "run-check with an issue: exit $rc: $out / $err"
[ "$(mtext 1)" = "$(json_marker_report 1 feat/r1 2026-11-05T09:00:00 next implementer check "$(stamp78 $((B + 120)))" 203 story)" ] || fail "run-check with an issue: the pair did not stay: $(mtext 1)"
[ "$(NIGHTMILL_NOW=$((B + 120)) bash "$S" --status --porcelain | sed -n 1p | cut -f11,12)" = "203${T}story" ] || fail "run-check with an issue: fields 11 and 12 after a refresh"
no_tmp "refresh with an issue"

echo "-- run-check stops (criterion 2)"
# (a) after the check ended the refresher is gone: a clock far ahead brings no refresh
m1=$(mtext 1)
echo $((B + 600)) > "$FAKE_CLOCK"; sleep 1.5
[ "$(mtext 1)" = "$m1" ] || fail "run-check stops: the marker changed after the check ended: $(mtext 1)"
[ "$(NIGHTMILL_NOW=$((B + 120 + 1801)) bash "$S" --status --porcelain | sed -n 1p | cut -f6)" = stalled ] || fail "run-check stops: not stalled after the threshold"
no_tmp "after the end"
# (b) slot.sh killed with KILL: the refresher stops at its next tick
rc_start gate
bash "$S" --run-check --slot 1 >"$tmp/rc.out" 2>"$tmp/rc.err" & pid=$!; rc_bg+=("$pid")
rc_poll "$FAKE_READY"
m2=$(mtext 1)
kill -KILL "$pid"; wait "$pid" 2>/dev/null || true
echo $((B + 600)) > "$FAKE_CLOCK"; sleep 1.5
[ "$(mtext 1)" = "$m2" ] || fail "run-check stops: slot.sh was killed and the marker changed: $(mtext 1)"
: > "$FAKE_GATE"; rc_poll "$FAKE_DONE"
no_tmp "slot.sh killed"
# (c) the shell that started slot.sh killed with KILL (slot.sh itself keeps running, so it is the second test)
rc_start gate
bash -c 'bash "$1" --run-check --slot 1 >"$2" 2>&1; echo $? > "$3"' x "$S" "$tmp/rc.out" "$tmp/rc.code" & pid=$!; rc_bg+=("$pid")
rc_poll "$FAKE_READY"
m3=$(mtext 1)
kill -KILL "$pid"; wait "$pid" 2>/dev/null || true
echo $((B + 600)) > "$FAKE_CLOCK"; sleep 1.5
[ "$(mtext 1)" = "$m3" ] || fail "run-check stops: the parent shell was killed and the marker changed: $(mtext 1)"
: > "$FAKE_GATE"; rc_poll "$FAKE_DONE"
no_tmp "parent killed"
rc_bg=()
# (d) the cap: limits.minutesPerIssue 1 and a clock past B+60: no refresh
rc_cfg 1 1
rc_start cap
m4=$(mtext 1)
rc_run
[ "$rc" = 0 ] || fail "run-check cap: exit $rc: $out / $err"
[ "$(mtext 1)" = "$m4" ] || fail "run-check cap: a refresh was written after minutesPerIssue: $(mtext 1)"
# (d2) a limit above one day (iteration 84, #349): minutesPerIssue 1441 and a clock past B+200 minutes: a refresh is written
rc_cfg 1 1441
rc_start capwide
rc_run
[ "$rc" = 0 ] || fail "run-check cap above one day: exit $rc: $out / $err"
[ "$(mget 1 reported)" = "$(stamp78 $((B + 12000)))" ] || fail "run-check cap above one day: no refresh after 200 minutes with minutesPerIssue 1441: $(mtext 1)"
# (e) a marker that must not be refreshed: released, taken again, a claim, no report
rc_cfg 1
idle_case() { # idle_case <name> <setup of the marker at the start> <FAKE_PRE> <expected marker text, or ABSENT>
  rc_start idle
  eval "$2"
  export FAKE_PRE=$3
  rc_run
  [ "$rc" = 4 ] || fail "run-check $1: exit $rc (want the check's 4): $out / $err"
  [ -z "$err" ] || [ "$err" = "fake err" ] || fail "run-check $1: standard error: $err"
  local after; after=$( [ -f "$(marker 1)" ] && cat "$(marker 1)" || echo ABSENT )
  [ "$after" = "$4" ] || fail "run-check $1: the marker is not as expected: [$after]"
  no_tmp "$1"
  export FAKE_PRE=
}
idle_case released ':' 'rm -f "$FAKE_MARKER"' ABSENT
hand 1 check "$(stamp78 $B)" "$tmp/alt.json"; sed 's/2026-11-05T09:00:00/2026-11-06T09:00:00/' "$tmp/alt.json" > "$tmp/alt2.json"
idle_case "taken again" ':' "cp '$tmp/alt2.json' \"\$FAKE_MARKER\"" "$(cat "$tmp/alt2.json")"
printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "2026-11-05T09:00:00",\n  "state": "taking",\n  "skill": "next",\n  "role": "implementer",\n  "step": "check",\n  "reported": "%s"\n}\n' "$(stamp78 $B)" > "$tmp/claim.json"
idle_case claim "cp '$tmp/claim.json' \"\$FAKE_MARKER\"" ':' "$(cat "$tmp/claim.json")"
idle_case "no report" "json_marker 1 feat/r1 2026-11-05T09:00:00 > \"\$FAKE_MARKER\"" ':' "$(json_marker 1 feat/r1 2026-11-05T09:00:00)"
[ "$(NIGHTMILL_NOW=$B bash "$S" --status --porcelain | sed -n 1p | cut -f6)" = unknown ] || fail "run-check: a marker without a report did not stay unknown"
# (f) refusals: exit 1, one line on standard error, the check is not run
rc_start refresh
refuse() { # refuse <expected standard error, or usage> <arguments...>
  local want=$1; shift
  rm -f "$FAKE_RAN"
  rep "$@"
  [ "$rc" = 1 ] || fail "run-check refusal ($*): exit $rc: $out / $err"
  if [ "$want" = usage ]; then [[ "$err" == "usage: "* ]] || fail "run-check refusal ($*): no usage line: $err"
  else [[ "$err" == "$want"* ]] && [ "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" = 1 ] || fail "run-check refusal ($*): message: $err"; fi
  [ -z "$out" ] || fail "run-check refusal ($*): printed $out"
  [ ! -e "$FAKE_RAN" ] || fail "run-check refusal ($*): the check ran"
}
refuse usage --run-check
refuse usage --run-check --slot 0
refuse usage --run-check --slot x
refuse usage --run-check --slot 1 --status
refuse usage --run-check --slot 1 --report check --skill next --role implementer
refuse "slot 7 has no worktree (" --run-check --slot 7
sed '/"verification"/d' "$tmp/cfg-rc-base.json" > "$CFG"; pubcfg
refuse "verification.check is not set" --run-check --slot 1
rc_cfg 1

echo "-- run-check quiet (iteration 109, #536): only the failures and the summary line; the whole output in a file"
# slot.sh --run-check --slot N [--affected] --quiet runs the same check, keeps its whole output in <root>/.slots/slot-N.check.log
# and prints the first line, the lines of the failed steps (40 per step, 200 in all), one line that names the file and the
# last line; the exit code is the check's. The fake mode qout prints FAKE_OUT on standard output, then FAKE_ERR on standard
# error, records its arguments in FAKE_ARGS and exits with FAKE_EXIT.
rc_cfg none
# the path as slot.sh spells it: from git's spelling of the checkout, which may differ from $tmp (a TMPDIR through a
# symbolic link; /c/Users/.../Temp for /tmp in Git Bash, bug 576)
QLOG="$(cd "$(dirname "$(git -C "$tmp/work" rev-parse --path-format=absolute --git-common-dir)")/../wt" && pwd)/.slots/slot-1.check.log"
export FAKE_OUT="$tmp/q-out.txt" FAKE_ERR="$tmp/q-err.txt" FAKE_ARGS="$tmp/q-args.txt" FAKE_EXIT=0
: > "$FAKE_ERR"
qblock() { # qblock <name> <ok|FAILED> <body lines>: an empty line, a step block whose body lines read <name>1 ...
  local i; echo; echo "== $1"; for ((i = 1; i <= $3; i++)); do echo "$1$i"; done; echo "-- $1: $2 (0s)"
}
qlines() { wc -l < "$1" | tr -d ' '; }
qfileline() { echo "check: the whole output is in $QLOG ($(awk 'END { print NR }' "$QLOG") lines)"; }
qtail() { # qtail <name> <from> <to>: the body lines <name><from> to <name><to>
  local i; for ((i = $2; i <= $3; i++)); do echo "$1$i"; done
}
qrun() { # qrun <exit> <args...>: the output of the fake is in $FAKE_OUT; $out, $err, $rc of the run
  FAKE_EXIT=$1; shift
  rc_start qout "$@"
  rc_run
}
qnorm() { sed -e 's#/private/tmp/#/tmp/#g' -e 's#/private/var/#/var/#g'; }  # a path through a symbolic link of the system folder reads the same
qexpect() { # qexpect <name> <expected output>
  [ "$(printf '%s\n' "$out" | qnorm)" = "$(printf '%s\n' "$2" | qnorm)" ] || fail "run-check quiet ($1): the output is not as expected; got: [$out] wanted: [$2]"
}

# failing steps: the mode line, the failed step's last 40 body lines, the file line, the summary line
{
  echo "check: full, 4 at a time (x)"
  qblock a ok 5; qblock b FAILED 50; qblock c ok 3
  echo "Times:"; echo "  b 0s"; echo "  total 0s"; echo "SKIPPED: s"; echo; echo "CHECK FAILED: b"
} > "$FAKE_OUT"
qrun 1 --quiet
[ "$rc" = 1 ] || fail "run-check quiet: failing steps: exit $rc: $out / $err"
[ -z "$err" ] || fail "run-check quiet: failing steps: standard error is not empty: $err"
qexpect "failing steps" "$(echo "check: full, 4 at a time (x)"; echo "== b"; echo "... 10 earlier lines of b left out"; qtail b 11 50; echo "-- b: FAILED (0s)"; qfileline; echo "CHECK FAILED: b")"
[ "$(wc -c < "$QLOG" | tr -d ' ')" = "$(wc -c < "$FAKE_OUT" | tr -d ' ')" ] || fail "run-check quiet: failing steps: the file is not the whole output"

# a step's body may hold lines that look like section and result lines; a == line with no result line begins no block
{
  echo "check: full, 4 at a time (x)"
  echo "== stray"
  qblock a ok 2
  echo; echo "== b"; echo "b1"; echo "== part one"; echo "-- part one: ok (0s)"; echo "-- x: FAILED (1s)"; echo "-- b: FAILED (0s)"
  qblock c ok 1
  echo; echo "CHECK FAILED: b"
} > "$FAKE_OUT"
qrun 1 --quiet
[ "$rc" = 1 ] || fail "run-check quiet: sections inside a step: exit $rc: $out / $err"
qexpect "sections inside a step" "$(echo "check: full, 4 at a time (x)"; echo "== b"; echo "b1"; echo "== part one"; echo "-- part one: ok (0s)"; echo "-- x: FAILED (1s)"; echo "-- b: FAILED (0s)"; qfileline; echo "CHECK FAILED: b")"

# the cap of 200 lines in all: five steps print 40, the sixth none of its body
{
  echo "check: full, 4 at a time (x)"
  for qn in a b c d e f; do qblock "$qn" FAILED 50; done
  echo; echo "CHECK FAILED: a b c d e f"
} > "$FAKE_OUT"
qrun 1 --quiet
qwant=$(
  echo "check: full, 4 at a time (x)"
  for qn in a b c d e; do echo "== $qn"; echo "... 10 earlier lines of $qn left out"; qtail "$qn" 11 50; echo "-- $qn: FAILED (0s)"; done
  echo "== f"; echo "... 50 earlier lines of f left out"; echo "-- f: FAILED (0s)"
  qfileline; echo "CHECK FAILED: a b c d e f")
qexpect "the cap of 200" "$qwant"

# green: three lines
{
  echo "check: full, 4 at a time (x)"
  qblock a ok 5; qblock b ok 50; qblock c ok 3
  echo "Times:"; echo "  total 0s"; echo; echo "ALL CHECKS PASSED"
} > "$FAKE_OUT"
qrun 0 --quiet
[ "$rc" = 0 ] || fail "run-check quiet: green: exit $rc: $out / $err"
qexpect "green" "$(echo "check: full, 4 at a time (x)"; qfileline; echo "ALL CHECKS PASSED")"
[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 3 ] || fail "run-check quiet: green: not three lines: $out"

# no steps: the last 80 lines between the first and the last line of a red run, nothing of them for a green run
seq 1 100 | sed 's/^/line /' > "$FAKE_OUT"
qrun 3 --quiet
[ "$rc" = 3 ] || fail "run-check quiet: no steps: exit $rc: $out / $err"
qexpect "no steps, red" "$(echo "line 1"; echo "... 18 earlier lines left out"; seq 20 99 | sed 's/^/line /'; qfileline; echo "line 100")"
qrun 0 --quiet
[ "$rc" = 0 ] || fail "run-check quiet: no steps, green: exit $rc: $out / $err"
qexpect "no steps, green" "$(echo "line 1"; qfileline; echo "line 100")"
# steps, but a usage error after the last of them: printed as a check without steps
{ echo "== a"; echo "a1"; echo "-- a: ok (0s)"; echo; echo "== b"; echo "b1"; echo "-- b: ok (0s)"; echo "usage: fake [x]"; } > "$FAKE_OUT"
qrun 2 --quiet
[ "$rc" = 2 ] || fail "run-check quiet: usage error after steps: exit $rc: $out / $err"
qexpect "usage error after steps" "$(echo "== a"; echo "a1"; echo "-- a: ok (0s)"; echo; echo "== b"; echo "b1"; echo "-- b: ok (0s)"; qfileline; echo "usage: fake [x]")"

# carriage returns: the blocks are found and the printed lines keep them
cr=$(printf '\r')
{ printf 'check: full%s\n' "$cr"; printf '== b%s\n' "$cr"; printf 'b1%s\n' "$cr"; printf -- '-- b: FAILED (0s)%s\n' "$cr"; printf 'CHECK FAILED: b%s\n' "$cr"; } > "$FAKE_OUT"
qrun 1 --quiet
qexpect "carriage returns" "$(printf 'check: full%s\n' "$cr"; printf '== b%s\n' "$cr"; printf 'b1%s\n' "$cr"; printf -- '-- b: FAILED (0s)%s\n' "$cr"; qfileline; printf 'CHECK FAILED: b%s\n' "$cr")"

echo "-- run-check quiet refusals"
export FAKE_EXIT=0
rc_start qout
refuse usage --quiet
refuse usage --quiet --status
refuse usage --quiet --slot 1
rm -f "$FAKE_RAN"
rc_start qout --quiet --quiet
rc_run
[ "$rc" = 0 ] && [ -e "$FAKE_RAN" ] || fail "run-check quiet: --quiet twice did not run the check: $rc: $out / $err"

echo "-- run-check quiet: the file"
printf 'one\ntwo\n' > "$FAKE_OUT"; printf 'oops\n' > "$FAKE_ERR"
rm -rf "$S1"; mkdir -p "$S1"
rc_start qout --quiet
rm -f "$QLOG"
qsp0=$(git -C "$tmp/wt/slot-1" status --porcelain 2>/dev/null || true)
FAKE_EXIT=1; rc_run
[ "$rc" = 1 ] || fail "run-check quiet: the file: exit $rc: $out / $err"
[ -f "$QLOG" ] || fail "run-check quiet: the file $QLOG was not written"
cat "$FAKE_OUT" "$FAKE_ERR" > "$tmp/q-want.txt"
cmp -s "$QLOG" "$tmp/q-want.txt" || fail "run-check quiet: the file is not the output and the error output in full: $(cat "$QLOG")"
qexpect "the file" "$(echo one; echo two; qfileline; echo oops)"
[ "$err" = "" ] || fail "run-check quiet: the file: standard error: $err"
[ "$(git -C "$tmp/wt/slot-1" status --porcelain 2>/dev/null || true)" = "$qsp0" ] || fail "run-check quiet: the file is in the worktree: $(git -C "$tmp/wt/slot-1" status --porcelain)"
# a second run with another output replaces the file
printf 'three\n' > "$FAKE_OUT"; : > "$FAKE_ERR"
FAKE_EXIT=0; rc_start qout --quiet; rc_run
[ "$(cat "$QLOG")" = three ] || fail "run-check quiet: the second run did not replace the file: $(cat "$QLOG")"
qexpect "second run" "$(qfileline; echo three)"
# a missing .slots folder is made
rc_start qout --quiet; rm -rf "$S1"
rc_run
[ -f "$QLOG" ] || fail "run-check quiet: a missing .slots folder was not made: $out / $err"
# a file that cannot be written: the check's output in full, the check's exit code, a note
printf 'one\ntwo\nthree\n' > "$FAKE_OUT"
FAKE_EXIT=4; rc_start qout --quiet; rm -f "$QLOG"; mkdir -p "$QLOG"; rc_run
[ "$rc" = 4 ] || fail "run-check quiet: the file is a directory: exit $rc (want the check's 4): $out / $err"
[ "$out" = "$(cat "$FAKE_OUT")" ] || fail "run-check quiet: the file is a directory: the output is not the check's in full: $out"
[ "$(printf '%s\n' "$err" | qnorm)" = "$(printf '%s\n' "slot: cannot write $QLOG; the check's output follows in full" | qnorm)" ] || fail "run-check quiet: the file is a directory: the note: $err"
rmdir "$QLOG" 2>/dev/null || rm -rf "$QLOG"

echo "-- run-check quiet: exit codes and the last line"
for qx in 0 1 3 4; do
  printf 'first\nmiddle\nlast\n\n\n' > "$FAKE_OUT"
  qrun "$qx" --quiet
  [ "$rc" = "$qx" ] || fail "run-check quiet: exit $qx of the check became $rc: $out / $err"
  [ "$(printf '%s\n' "$out" | tail -n 1)" = last ] || fail "run-check quiet: exit $qx: the last line is not the check's last non-empty line: $out"
  [ "$(printf '%s\n' "$out" | head -n 1)" = first ] || fail "run-check quiet: exit $qx: the first line is not the check's first non-empty line: $out"
done
printf 'only\n' > "$FAKE_OUT"
qrun 0 --quiet
qexpect "one line" "$(qfileline; echo only)"
: > "$FAKE_OUT"
qrun 0 --quiet
qexpect "no output" "$(qfileline)"
# --affected reaches the check, --quiet does not
echo ok > "$FAKE_OUT"
qrun 0 --affected --quiet
[ "$(cat "$FAKE_ARGS")" = "--affected" ] || fail "run-check quiet: the check saw [$(cat "$FAKE_ARGS")] (want only --affected)"
qrun 0 --quiet --affected
[ "$(cat "$FAKE_ARGS")" = "--affected" ] || fail "run-check quiet: the check saw [$(cat "$FAKE_ARGS")] with the flags the other way round"
qrun 0 --quiet
[ "$(cat "$FAKE_ARGS")" = "" ] || fail "run-check quiet: the check saw [$(cat "$FAKE_ARGS")] (want no arguments)"

echo "-- run-check quiet: interrupted"
rc_start qwait --quiet
rm -f "$FAKE_READY" "$FAKE_GATE"
bash "$S" --run-check --slot 1 --quiet >"$tmp/rc.out" 2>"$tmp/rc.err" & pid=$!; rc_bg+=("$pid")
rc_poll "$FAKE_READY"
kill -TERM "$pid" 2>/dev/null || true
sleep 1; : > "$FAKE_GATE"
set +e; wait "$pid"; rc=$?; set -e
[ "$rc" = 143 ] || fail "run-check quiet: interrupted: exit $rc (want 143): $(cat "$tmp/rc.out") / $(cat "$tmp/rc.err")"
[ "$(qnorm < "$tmp/rc.out")" = "$(printf '%s\n' "check: interrupted; the output so far is in $QLOG" | qnorm)" ] || fail "run-check quiet: interrupted: the output: $(cat "$tmp/rc.out")"
rc_bg=()
unset FAKE_OUT FAKE_ERR FAKE_ARGS FAKE_EXIT

echo "-- run-check: the refresh interval and the check's arguments (criterion 6)"
for v in none 0; do
  rc_cfg "$v"
  rc_start due
  rc_run
  [ "$rc" = 0 ] || fail "run-check interval $v: no refresh at 300 s, or none at 299 s (exit $rc): $out / $err"
  [ "$err" = "fake err" ] || fail "run-check interval $v: standard error: $err"
  [ "$(mget 1 reported)" = "$(stamp78 $((B + 300)))" ] || fail "run-check interval $v: reported is $(mget 1 reported)"
done
rc_cfg 5
rc_start quick --affected
rc_run
[ "$rc" = 0 ] && [ "$out" = "fake out [--affected]" ] || fail "run-check --affected did not reach the check: $rc [$out]"
rc_start quick
rc_run
[ "$out" = "fake out []" ] || fail "run-check without --affected passed arguments: [$out]"
# a marker of the previous version, never refreshed, reads the same before and after a check (criterion 7)
hand 1 check "$(stamp78 $B)"
before=$(NIGHTMILL_NOW=$((B + 1801)) bash "$S" --status --porcelain | sed -n 1p)
rc_start quick
rc_run
[ "$(NIGHTMILL_NOW=$((B + 1801)) bash "$S" --status --porcelain | sed -n 1p)" = "$before" ] || fail "run-check: a check that ends at once changed what --status shows"

echo "== keep-fresh (iteration 115, #542): the refresher of --run-check, callable on its own"
# slot.sh --keep-fresh --slot N runs rc_refresher in the foreground, with its parent process as the one to watch, and prints
# nothing: it rewrites the reported time of the slot's marker every worktrees.reportRefreshMinutes (no ledger line) and stops
# on TERM or INT (exit 0, no temporary file), when its parent is gone, or at limits.minutesPerIssue. A missing marker or a
# claim ends it at once with exit 0 and nothing written. scripts/watch-checks.sh starts it while it waits for the checks.
# The clock is the fake check's: NIGHTMILL_CLOCK_FILE; the only waits are the refresher's 1-second ticks and polls of at
# most 6 s.
kf_bg=()
kf_stop() { local p; for p in ${kf_bg[@]+"${kf_bg[@]}"}; do kill -KILL "$p" 2>/dev/null || true; done; kf_bg=(); }
fail() { rc_stop; kf_stop; echo "FAIL: $*" >&2; exit 1; }
kf_start() { # kf_start: slot.sh --keep-fresh --slot 1 in the background ($kfp), given 2 s to read the clock
  bash "$S" --keep-fresh --slot 1 >"$tmp/kf.out" 2>"$tmp/kf.err" & kfp=$!; kf_bg+=("$kfp"); sleep 2
}
kf_want() { # kf_want <epoch>: poll until the reported time is the stamp of that second
  local st i; st=$(stamp78 "$1")
  for i in $(seq 60); do [ "$(mget 1 reported)" = "$st" ] && return 0; sleep 0.1; done
  fail "keep-fresh: reported is $(mget 1 reported), $st expected"
}
kf_gone() { # kf_gone <pid> <label>: the process has ended within 6 s
  local i
  for i in $(seq 60); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done
  fail "keep-fresh ($2): the process is still running 6 s later"
}
kf_quiet() { [ ! -s "$tmp/kf.out" ] && [ ! -s "$tmp/kf.err" ] || fail "keep-fresh ($1): it printed: $(cat "$tmp/kf.out" "$tmp/kf.err")"; }
echo "-- keep-fresh refreshes and stops on TERM"
rc_cfg 1
rc_start refresh
l0=$(ledger_lines)
kf_start
echo $((B + 60)) > "$FAKE_CLOCK"
kf_want $((B + 60))
want=$(printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "2026-11-05T09:00:00",\n  "skill": "next",\n  "role": "implementer",\n  "step": "check",\n  "reported": "%s"\n}' "$(stamp78 $((B + 60)))")
[ "$(mtext 1)" = "$want" ] || fail "keep-fresh: only reported may change: $(mtext 1)"
[ "$(ledger_lines)" = "$l0" ] || fail "keep-fresh: the ledger got a line"
echo $((B + 120)) > "$FAKE_CLOCK"
kf_want $((B + 120))
kill -0 "$kfp" 2>/dev/null || fail "keep-fresh: it stopped by itself"
kill -TERM "$kfp"
kf_rc=0; wait "$kfp" || kf_rc=$?
[ "$kf_rc" = 0 ] || fail "keep-fresh: TERM ended it with exit $kf_rc (want 0)"
kf_quiet "TERM"
no_tmp "keep-fresh TERM"
m1=$(mtext 1)
echo $((B + 600)) > "$FAKE_CLOCK"; sleep 1.5
[ "$(mtext 1)" = "$m1" ] || fail "keep-fresh: the marker changed after TERM: $(mtext 1)"
echo "-- keep-fresh stops when its parent is gone"
rc_start refresh
rm -f "$tmp/kf.pid"
bash -c 'bash "$1" --keep-fresh --slot 1 >/dev/null 2>&1 & echo $! > "$2"; wait' x "$S" "$tmp/kf.pid" & kfparent=$!; kf_bg+=("$kfparent")
for i in $(seq 50); do [ -s "$tmp/kf.pid" ] && break; sleep 0.1; done
[ -s "$tmp/kf.pid" ] || fail "keep-fresh: the parent shell did not start it"
kfp=$(cat "$tmp/kf.pid"); kf_bg+=("$kfp")
sleep 2
m2=$(mtext 1)
kill -KILL "$kfparent"; wait "$kfparent" 2>/dev/null || true
echo $((B + 600)) > "$FAKE_CLOCK"
kf_gone "$kfp" "parent killed"
[ "$(mtext 1)" = "$m2" ] || fail "keep-fresh: the parent was killed and the marker changed: $(mtext 1)"
no_tmp "keep-fresh parent killed"
echo "-- keep-fresh stops at limits.minutesPerIssue"
rc_cfg 1 2
rc_start refresh
kf_start
echo $((B + 60)) > "$FAKE_CLOCK"
kf_want $((B + 60))
m3=$(mtext 1)
echo $((B + 120)) > "$FAKE_CLOCK"
kf_gone "$kfp" "cap"
kf_rc=0; wait "$kfp" || kf_rc=$?
[ "$kf_rc" = 0 ] || fail "keep-fresh cap: exit $kf_rc (want 0)"
[ "$(mtext 1)" = "$m3" ] || fail "keep-fresh cap: a refresh was written at minutesPerIssue: $(mtext 1)"
no_tmp "keep-fresh cap"
rc_cfg 1
echo "-- keep-fresh with a claim or no marker: exit 0 at once, nothing written"
kf_at_once() { # kf_at_once <label> <expected marker text, or ABSENT>
  local after
  rm -f "$tmp/kf.out" "$tmp/kf.err"
  bash "$S" --keep-fresh --slot 1 >"$tmp/kf.out" 2>"$tmp/kf.err" & kfp=$!; kf_bg+=("$kfp")
  echo $((B + 600)) > "$FAKE_CLOCK"
  kf_gone "$kfp" "$1"
  kf_rc=0; wait "$kfp" || kf_rc=$?
  [ "$kf_rc" = 0 ] || fail "keep-fresh ($1): exit $kf_rc (want 0)"
  kf_quiet "$1"
  after=$( [ -f "$(marker 1)" ] && cat "$(marker 1)" || echo ABSENT )
  [ "$after" = "$2" ] || fail "keep-fresh ($1): the marker is not as expected: [$after]"
  no_tmp "keep-fresh $1"
}
printf '{\n  "slot": 1,\n  "branch": "feat/r1",\n  "since": "2026-11-05T09:00:00",\n  "state": "taking",\n  "skill": "next",\n  "role": "implementer",\n  "step": "check",\n  "reported": "%s"\n}\n' "$(stamp78 $B)" > "$tmp/kf-claim.json"
rc_start refresh
cp "$tmp/kf-claim.json" "$(marker 1)"
kf_at_once claim "$(cat "$tmp/kf-claim.json")"
rc_start refresh
rm -f "$(marker 1)"
kf_at_once "no marker" ABSENT
echo "-- keep-fresh refusals: exit 1 and the usage line"
rc_start refresh
refuse usage --keep-fresh
refuse usage --keep-fresh --slot 0
refuse usage --keep-fresh --slot 1 --affected
refuse usage --keep-fresh --slot 1 --report check --skill next --role implementer
refuse usage --keep-fresh --slot 1 --run-check
rep --bogus
case "$err" in *"| --keep-fresh --slot N"*) ;; *) fail "keep-fresh: the usage line does not name --keep-fresh --slot N: $err" ;; esac
kf_stop
fail() { rc_stop; echo "FAIL: $*" >&2; exit 1; }

rc_stop
unset NIGHTMILL_CLOCK_FILE FAKE_MODE FAKE_PRE FAKE_LIB FAKE_CLOCK FAKE_MARKER FAKE_B FAKE_GATE FAKE_READY FAKE_DONE FAKE_RAN
rm -f "$(marker 1)"
cp "$tmp/cfg-reports.json" "$CFG"
pubcfg
fail() { echo "FAIL: $*" >&2; exit 1; }
reset_gh

echo "== run-check --docs-since (iteration 126, #643): a docs-only follow-up commit runs the affected check of its paths"
# slot.sh --run-check --slot N --docs-since <ref> runs verification.check --affected over only the paths changed since
# <ref> (NIGHTMILL_CHECK_PATHS names a file of them) when every one is a docs path, and the affected check of the branch
# otherwise. The fake check prints what it saw; its exit code is in a file.
cp "$CFG" "$tmp/cfg-dp-base.json"
# slot-1 is a registered worktree of $tmp/work: set it aside for the section and put it back at its end
if [ -d "$tmp/wt/slot-1" ]; then mv "$tmp/wt/slot-1" "$tmp/wt/slot-1.aside"; fi
DPFAKE="$tmp/fake-dp-check.sh"
cat > "$DPFAKE" <<'EOF'
#!/usr/bin/env bash
: > "$DP_RAN"
echo "$*" > "$DP_ARGS"
echo "check: AFFECTED fake"
if [ -n "${NIGHTMILL_CHECK_PATHS+x}" ]; then
  echo "paths=set"; cat "$NIGHTMILL_CHECK_PATHS"; echo "$NIGHTMILL_CHECK_PATHS" > "$DP_PATHFILE"; cp "$NIGHTMILL_CHECK_PATHS" "$DP_PATHCOPY"
else
  echo "paths=unset"
fi
echo "AFFECTED CHECK PASSED"
exit "$(cat "$DP_EXIT")"
EOF
export DP_RAN="$tmp/dp-ran" DP_ARGS="$tmp/dp-args" DP_EXIT="$tmp/dp-exit" DP_PATHFILE="$tmp/dp-pathfile" DP_PATHCOPY="$tmp/dp-pathcopy"
dp_cfg() { # dp_cfg <specDir>: the test config with the fake check and the iterations keys; published
  sed -e "s|\"check\": \"true\"|\"check\": \"bash $DPFAKE\"|" \
      -e "s|\"maintainer\"|\"iterations\": { \"specDir\": \"$1\", \"decisionsDir\": \"docs/decisions\", \"changelog\": \"CHANGELOG.md\" }, \"maintainer\"|" \
      "$tmp/cfg-dp-base.json" > "$CFG"
  grep -q "bash $DPFAKE" "$CFG" || fail "docs-since: the config copy has no fake check"
  pubcfg
}
dp_repo() { # dp_repo: slot 1 is a git repository with one commit c0 holding a spec, the changelog and a script
  rm -rf "$tmp/wt/slot-1"; mkdir -p "$tmp/wt/slot-1/docs/specs" "$tmp/wt/slot-1/scripts"
  git -C "$tmp/wt/slot-1" init -q -b feat/dp
  echo "Status: draft" > "$tmp/wt/slot-1/docs/specs/iteration-1-x.md"
  echo "# Changelog" > "$tmp/wt/slot-1/CHANGELOG.md"
  echo "echo a" > "$tmp/wt/slot-1/scripts/x.sh.orig"
  G "$tmp/wt/slot-1" add -A; G "$tmp/wt/slot-1" commit -qm c0
  dp_c0=$(git -C "$tmp/wt/slot-1" rev-parse --short HEAD)
  rm -f "$DP_RAN" "$DP_ARGS" "$DP_PATHFILE" "$DP_PATHCOPY"; echo 0 > "$DP_EXIT"
}
dp_run() { set +e; out=$(bash "$S" --run-check --slot 1 "$@" 2>"$tmp/err.txt"); rc=$?; set -e; err=$(cat "$tmp/err.txt"); }
dp_line() { printf '%s\n' "$out" | sed -n "${1}p"; }
dp_cfg docs/specs

echo "-- docs-since: a docs-only commit (criteria 1 and 4)"
dp_repo
echo "Status: delivered in iteration 1 (PR #5)" > "$tmp/wt/slot-1/docs/specs/iteration-1-x.md"
dp_run --docs-since HEAD
[ "$rc" = 0 ] || fail "docs-since docs-only: exit $rc: $out / $err"
[ "$(dp_line 1)" = "check: DOCS PASS: 1 changed path since $dp_c0, all docs; the affected check of those paths follows" ] || fail "docs-since docs-only: line 1: $(dp_line 1)"
[ "$(cat "$DP_ARGS")" = "--affected" ] || fail "docs-since docs-only: the check saw [$(cat "$DP_ARGS")] (want --affected)"
[ -f "$DP_PATHCOPY" ] || fail "docs-since docs-only: NIGHTMILL_CHECK_PATHS was not set for the check: $out"
[ "$(cat "$DP_PATHCOPY")" = "docs/specs/iteration-1-x.md" ] || fail "docs-since docs-only: the paths file: $(cat "$DP_PATHCOPY")"
[ ! -e "$(cat "$DP_PATHFILE")" ] || fail "docs-since docs-only: the paths file is left: $(cat "$DP_PATHFILE")"
[ ! -e "$tmp/wt/.slots/slot-1.docs-paths" ] || fail "docs-since docs-only: slot-1.docs-paths is left"

echo "-- docs-since: quiet"
dp_repo
echo "Status: delivered in iteration 1 (PR #5)" > "$tmp/wt/slot-1/docs/specs/iteration-1-x.md"
dp_run --quiet --docs-since HEAD
[ "$rc" = 0 ] || fail "docs-since quiet: exit $rc: $out / $err"
[ "$(dp_line 1)" = "check: DOCS PASS: 1 changed path since $dp_c0, all docs; the affected check of those paths follows" ] || fail "docs-since quiet: line 1: $(dp_line 1)"
[ "$(dp_line 2)" = "check: AFFECTED fake" ] || fail "docs-since quiet: line 2: $(dp_line 2)"

echo "-- docs-since: the check is red"
dp_repo
echo "Status: delivered in iteration 1 (PR #5)" > "$tmp/wt/slot-1/docs/specs/iteration-1-x.md"
echo 1 > "$DP_EXIT"
dp_run --docs-since HEAD
[ "$rc" = 1 ] || fail "docs-since red: exit $rc (want the check's 1): $out / $err"

echo "-- docs-since: a merge that brings docs (criterion 3)"
dp_repo
mkdir -p "$tmp/wt/slot-1/docs/decisions"
echo d > "$tmp/wt/slot-1/docs/decisions/0009-x.md"; echo "- entry" >> "$tmp/wt/slot-1/CHANGELOG.md"
G "$tmp/wt/slot-1" add -A; G "$tmp/wt/slot-1" commit -qm c1
dp_run --docs-since "$dp_c0"
[ "$rc" = 0 ] || fail "docs-since merge: exit $rc: $out / $err"
[ "$(dp_line 1)" = "check: DOCS PASS: 2 changed paths since $dp_c0, all docs; the affected check of those paths follows" ] || fail "docs-since merge: line 1: $(dp_line 1)"
[ "$(printf 'CHANGELOG.md\ndocs/decisions/0009-x.md\n')" = "$(cat "$DP_PATHCOPY")" ] || fail "docs-since merge: the paths: $(cat "$DP_PATHCOPY")"
dp_repo
mkdir -p "$tmp/wt/slot-1/docs/decisions"
echo d > "$tmp/wt/slot-1/docs/decisions/0009-x.md"; echo "- entry" >> "$tmp/wt/slot-1/CHANGELOG.md"
dp_run --docs-since "$dp_c0"
[ "$rc" = 0 ] || fail "docs-since untracked: exit $rc: $out / $err"
[ "$(printf 'CHANGELOG.md\ndocs/decisions/0009-x.md\n')" = "$(cat "$DP_PATHCOPY")" ] || fail "docs-since untracked: the paths: $(cat "$DP_PATHCOPY")"

echo "-- docs-since: a path that is not a docs path"
dp_repo
echo "Status: delivered" > "$tmp/wt/slot-1/docs/specs/iteration-1-x.md"; echo "echo b" > "$tmp/wt/slot-1/scripts/x.sh"
dp_run --docs-since HEAD
[ "$rc" = 0 ] || fail "docs-since not docs: exit $rc: $out / $err"
[ "$(dp_line 1)" = "check: DOCS PASS: scripts/x.sh is not a docs path; the affected check of the branch follows" ] || fail "docs-since not docs: line 1: $(dp_line 1)"
[ "$(cat "$DP_ARGS")" = "--affected" ] || fail "docs-since not docs: the check saw [$(cat "$DP_ARGS")] (want --affected)"
case "$out" in *"paths=unset"*) ;; *) fail "docs-since not docs: NIGHTMILL_CHECK_PATHS was set: $out" ;; esac

echo "-- docs-since: a protected path is not a docs path"
dp_cfg .claude/specs
dp_repo
mkdir -p "$tmp/wt/slot-1/.claude/specs"; echo a > "$tmp/wt/slot-1/.claude/specs/a.md"
dp_run --docs-since HEAD
[ "$rc" = 0 ] || fail "docs-since protected: exit $rc: $out / $err"
[ "$(dp_line 1)" = "check: DOCS PASS: .claude/specs/a.md is not a docs path; the affected check of the branch follows" ] || fail "docs-since protected: line 1: $(dp_line 1)"
dp_cfg docs/specs

echo "-- docs-since: nothing changed"
dp_repo
dp_run --docs-since HEAD
[ "$rc" = 0 ] || fail "docs-since nothing: exit $rc: $out / $err"
[ "$out" = "$(printf 'check: DOCS PASS: no path changed since %s; no step runs\nDOCS PASS: nothing to check' "$dp_c0")" ] || fail "docs-since nothing: the output: $out"
[ ! -e "$DP_RAN" ] || fail "docs-since nothing: the check ran"

echo "-- docs-since: refusals"
dp_repo
dp_run --docs-since nosuchref
[ "$rc" = 1 ] || fail "docs-since bad ref: exit $rc: $out / $err"
[ "$err" = "slot: --docs-since: nosuchref is not a commit" ] || fail "docs-since bad ref: message: $err"
[ ! -e "$DP_RAN" ] || fail "docs-since bad ref: the check ran"
dp_run --docs-since HEAD --affected
[ "$rc" = 2 ] || fail "docs-since with --affected: exit $rc (want 2): $out / $err"
[ ! -e "$DP_RAN" ] || fail "docs-since with --affected: the check ran"

rm -rf "$tmp/wt/slot-1"
if [ -d "$tmp/wt/slot-1.aside" ]; then mv "$tmp/wt/slot-1.aside" "$tmp/wt/slot-1"; fi
unset DP_RAN DP_ARGS DP_EXIT DP_PATHFILE DP_PATHCOPY
cp "$tmp/cfg-dp-base.json" "$CFG"
pubcfg
reset_gh

echo "== claim (iteration 34)"
# claim (iteration 34): a take claims its slot, a marker with "state": "taking" and its process id, before it fetches,
# switches or warms up. Seven cases: (1) two takes at the same time get different slots, also when origin has moved;
# (2) a take still working is shown as taken and kept; (3) a failed fetch, switch or warm-up puts the slot back and
# frees the claim; (4) a dead claim is freed only by --abandon; (5) markers across versions; (6) git itself sees the
# claim at the fetch, the worktree add and the switch; (7) the publish is exclusive, in one shell and across the two.
# A gate warm-up holds a take at its warm-up until <tmp>/go exists, and NIGHTMILL_CLAIM_GATE holds it at the publish.
reset_gh
cp "$CFG" "$tmp/cfg-claim.json"
bg_pids=()
claim_stop() { # opens both gates and waits for the background takes, so that none outlives the test
  local p
  : > "$tmp/go"; : > "$tmp/claim-go"
  for p in ${bg_pids[@]+"${bg_pids[@]}"}; do wait "$p" 2>/dev/null || true; done
  bg_pids=()
}
fail() { claim_stop; echo "FAIL: $*" >&2; exit 1; }
claim_root=$(bash "$S" --status | sed -n '1s/^slots = [0-9]*  root = //p')
[ -n "$claim_root" ] || fail "claim: no root in the status header"
gate_cmd="i=0; while [ ! -e '$tmp/go' ]; do i=\$((i+1)); [ \$i -lt 1200 ] || exit 9; sleep 0.1; done"
gate_json="[ { \"command\": \"$gate_cmd\" } ]"
exit7_json='[ { "command": "exit 7" } ]'
write_cfg() { # write_cfg <worktrees.warmup as JSON>: the test config with that warm-up
  cat > "$CFG" <<EOF
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "verification": { "check": "true" },
  "git": { "baseBranch": "main" },
  "worktrees": {
    "root": "../wt",
    "slots": 2,
    "ports": { "server": 8100 },
    "warmup": $1,
    "runHints": [ "PORT={port.server} slot {slot}" ]
  }
}
EOF
  pubcfg
}
# bg_take <name> <arguments>: slot.sh in the background; standard output and error go to $tmp/<name>.out and .err, the
# process id is left in $bg_pid. bg_wait <pid> <name> then leaves $rc, $out and $err (without carriage returns).
bg_take() { local name=$1; shift; bash "$S" "$@" >"$tmp/$name.out" 2>"$tmp/$name.err" & bg_pid=$!; bg_pids+=("$bg_pid"); }
bg_wait() { rc=0; wait "$1" || rc=$?; out=$(tr -d '\r' < "$tmp/$2.out"); err=$(tr -d '\r' < "$tmp/$2.err"); }
bg_alive() { local p; for p in ${bg_pids[@]+"${bg_pids[@]}"}; do if kill -0 "$p" 2>/dev/null; then return 0; fi; done; return 1; }
bg_winpid() { if [ -r "/proc/$1/winpid" ]; then cat "/proc/$1/winpid"; else echo "$1"; fi; } # the id the script records for that process
mypid() { if [ -r "/proc/$$/winpid" ]; then cat "/proc/$$/winpid"; else echo "$$"; fi; }
dead_pid() { bash -c 'if [ -r /proc/$$/winpid ]; then cat /proc/$$/winpid; else echo $$; fi'; }
c_porc9() { bash "$S" --status --porcelain 2>/dev/null | awk -F '\t' -v n="$1" '$1 == n { print $9 }' || true; }
waitfor() { # waitfor <n> <state>: until field 9 of slot n in --status --porcelain is <state> (60 s at most)
  local end=$((SECONDS + 60)) got
  while :; do
    got=$(c_porc9 "$1")
    if [ "$got" = "$2" ]; then return 0; fi
    [ "$SECONDS" -lt "$end" ] || fail "waitfor: slot $1 did not show the step '$2' within 60 s (field 9: '$got'): $(bash "$S" --status --porcelain 2>&1)"
    bg_alive || fail "waitfor: every background take ended and slot $1 never showed the step '$2' (field 9: '$got'): $(cat "$tmp"/*.err 2>/dev/null | tail -n 5)"
    sleep 0.1
  done
}
wait_claims() { # wait_claims <n> <count>: until .slots holds that many slot-<n>.claim.*.tmp files (60 s at most)
  local end=$((SECONDS + 60)) c
  while :; do
    c=$(n=0; for f in "$S1"/slot-"$1".claim.*.tmp; do if [ -e "$f" ]; then n=$((n + 1)); fi; done; echo "$n")
    if [ "$c" -ge "$2" ]; then return 0; fi
    [ "$SECONDS" -lt "$end" ] || fail "wait_claims: slot $1 has $c claim files, not $2, after 60 s"
    bg_alive || fail "wait_claims: every background take ended with $c claim files of slot $1, not $2: $(cat "$tmp"/*.err 2>/dev/null | tail -n 5)"
    sleep 0.1
  done
}
taking_text() { # taking_text <slot> <branch> <since> [pid]: the text of a taking marker (without the pid line when no pid is given)
  if [ $# -ge 4 ]; then
    printf '{\n  "slot": %s,\n  "branch": "%s",\n  "since": "%s",\n  "state": "taking",\n  "pid": %s\n}\n' "$1" "$2" "$3" "$4"
  else
    printf '{\n  "slot": %s,\n  "branch": "%s",\n  "since": "%s",\n  "state": "taking"\n}\n' "$1" "$2" "$3"
  fi
}
c_keys() { grep -o '"[a-z]*":' "$(marker "$1")" | tr -d '\n'; }
c_finished() { [ "$(c_keys "$1")" = '"slot":"branch":"since":' ]; }
c_leftovers() { local f; for f in "$S1"/slot-"$1".claim.*.tmp "$S1"/slot-"$1".left.*.tmp "$S1"/slot-"$1".take.tmp; do if [ -e "$f" ]; then printf '%s\n' "${f##*/}"; fi; done | sort; }
c_head() { git -C "$tmp/wt/slot-$1" rev-parse HEAD; }
c_branch() { git -C "$tmp/wt/slot-$1" branch --show-current; }
c_ref() { git -C "$tmp/work" rev-parse --verify -q "refs/heads/$1" || true; }
c_other() { [ -d "$tmp/other/.git" ] || git clone -q -b main "$tmp/origin.git" "$tmp/other"; }
c_mkbranch() { # c_mkbranch <branch> <file>: a branch with one commit that adds the file, checked out nowhere
  c_other
  git -C "$tmp/other" fetch -q origin
  G "$tmp/other" switch -q -C "$1" origin/main
  echo "$1" > "$tmp/other/$2"
  G "$tmp/other" add -A
  G "$tmp/other" commit -qm "$1"
  git -C "$tmp/other" push -q -f origin "$1" 2>/dev/null
  git -C "$tmp/work" fetch -q origin "+$1:refs/heads/$1" 2>/dev/null
}
claim_reset() { # every slot free and detached at origin/main, the original config, both gates open, nothing left over
  local n d
  claim_stop; rm -f "$tmp/go" "$tmp/claim-go" "$tmp/barrier" "$S1/capacity.json"
  cp "$tmp/cfg-claim.json" "$CFG"
  pubcfg
  git -C "$tmp/work" config --unset remote.origin.uploadpack 2>/dev/null || true
  git -C "$tmp/work" config --unset core.hooksPath 2>/dev/null || true
  git -C "$tmp/work" remote set-url origin "$tmp/origin.git"
  for n in 1 2 3 4; do
    d="$tmp/wt/slot-$n"
    if [ "$n" = 4 ] && [ -d "$d" ]; then git -C "$tmp/work" worktree remove --force "$d" >/dev/null 2>&1 || true; continue; fi
    if [ -d "$d" ]; then
      git -C "$d" switch -q -f --detach origin/main >/dev/null 2>&1 || true
      git -C "$d" clean -fdq >/dev/null 2>&1 || true
    fi
    rm -f "$(marker "$n")" "$S1"/slot-"$n".claim.*.tmp "$S1"/slot-"$n".left.*.tmp "$S1/slot-$n.take.tmp"
    if [ -d "$S1/slot-$n.warmup-1" ]; then rmdir "$S1/slot-$n.warmup-1"; fi
  done
  reset_gh
}
c_same() { cmp -s "$1" "$2" || fail "$3: the marker changed: $(cat "$2")"; } # c_same <expected file> <marker file> <what>
c_refused() { # c_refused <n> <expected marker file> <expected standard error> <arguments...>: exit 1, that line only, marker unchanged
  local n=$1 want=$2 line=$3; shift 3
  rep "$@"
  [ "$rc" = 1 ] || fail "claim refusal ($*): exit $rc, wanted 1: $out / $err"
  [ "$err" = "$line" ] || fail "claim refusal ($*): standard error [$err], wanted [$line]"
  [ -z "$out" ] || fail "claim refusal ($*): printed $out"
  c_same "$want" "$(marker "$n")" "claim refusal ($*)"
}

# 1 two takes at the same time get different slots, also when origin has moved
claim_case1() {
  claim_reset
  local N p1 p2 r1 r2 o1 o2 e1 e2 n1 n2 pair
  write_cfg "$gate_json"
  c_other
  echo "moved $SECONDS$RANDOM" > "$tmp/other/moved.txt"
  G "$tmp/other" add -A
  G "$tmp/other" commit -qm "origin moves"
  git -C "$tmp/other" push -q origin main
  N=$(git -C "$tmp/other" rev-parse HEAD)
  [ "$(git -C "$tmp/work" rev-parse origin/main)" != "$N" ] || fail "claim 1: setup: origin/main of the main checkout is already at the moved commit"
  mkdir -p "$tmp/hooks"; rm -f "$tmp/barrier"
  sed "s|@TMP@|$tmp|g" > "$tmp/hooks/upload-pack-barrier" <<'EOF'
echo x >> '@TMP@/barrier'; i=0; while [ "$(wc -l < '@TMP@/barrier')" -lt 2 ]; do i=$((i+1)); [ $i -lt 300 ] || break; sleep 0.1; done; exec git upload-pack "$@"
EOF
  git -C "$tmp/work" config remote.origin.uploadpack "sh '$tmp/hooks/upload-pack-barrier'"
  bg_pids=()
  bg_take t1 --take feat/p1; p1=$bg_pid
  bg_take t2 --take feat/p2; p2=$bg_pid
  waitfor 1 taking
  waitfor 2 taking
  : > "$tmp/go"
  bg_wait "$p1" t1; r1=$rc; o1=$out; e1=$err
  bg_wait "$p2" t2; r2=$rc; o2=$out; e2=$err
  bg_pids=()
  [ "$(wc -l < "$tmp/barrier" | tr -d ' ')" -ge 2 ] || fail "claim 1: the two fetches did not overlap (barrier: $(cat "$tmp/barrier"))"
  [ "$r1" = 0 ] || fail "claim 1: take feat/p1 exited $r1: $o1 / $e1"
  [ "$r2" = 0 ] || fail "claim 1: take feat/p2 exited $r2: $o2 / $e2"
  n1=$(sed -n 's/^Slot \([0-9]*\) is yours.*/\1/p' <<<"$o1" | head -n 1)
  n2=$(sed -n 's/^Slot \([0-9]*\) is yours.*/\1/p' <<<"$o2" | head -n 1)
  { [ "$n1,$n2" = "1,2" ] || [ "$n1,$n2" = "2,1" ]; } || fail "claim 1: the takes were given slots '$n1' and '$n2', not one each of 1 and 2: $o1 / $o2"
  for pair in "$n1 feat/p1" "$n2 feat/p2"; do
    set -- $pair
    [ "$(c_branch "$1")" = "$2" ] || fail "claim 1: slot $1 is on '$(c_branch "$1")', not on $2"
    [ "$(mget "$1" branch)" = "$2" ] || fail "claim 1: the marker of slot $1 names '$(mget "$1" branch)', not $2"
    git -C "$tmp/work" merge-base --is-ancestor "$N" "$2" || fail "claim 1: $2 does not start at the moved origin commit $N"
    c_finished "$1" || fail "claim 1: the marker of slot $1 is not a finished marker: $(cat "$(marker "$1")")"
  done
  git -C "$tmp/work" config --unset remote.origin.uploadpack
  rm -f "$tmp/go" "$tmp/barrier"
  bash "$S" --abandon 1 >/dev/null; bash "$S" --abandon 2 >/dev/null
}

# 2 a take still working is shown as taken and kept
claim_case2() {
  claim_reset
  local pid since live p st
  write_cfg "$gate_json"
  rm -f "$tmp/go"
  bg_pids=()
  bg_take c2 --take feat/s2 --slot 2; p=$bg_pid
  waitfor 2 taking
  pid=$(bg_winpid "$p")
  since=$(mget 2 since)
  taking_text 2 feat/s2 "$since" "$pid" > "$tmp/want2.json"
  c_same "$tmp/want2.json" "$(marker 2)" "claim 2: the marker of a take that is working"
  cp "$(marker 2)" "$tmp/taking-s2.json"
  st=$(bash "$S" --status)
  grep -qxF "slot 2  ready           taking: feat/s2 since $since (process $pid)" <<<"$st" || fail "claim 2: status does not show slot 2 as taking: $st"
  if grep -q '^slot 2 .*free' <<<"$st"; then fail "claim 2: status shows slot 2 free: $st"; fi
  [ "$(bash "$S" --status --porcelain | sed -n 2p)" = "2${T}busy${T}feat/s2${T}${since}${T}${T}unknown${T}${T}${T}taking${T}${T}${T}" ] || fail "claim 2: porcelain line of slot 2: $(bash "$S" --status --porcelain)"
  c_same "$tmp/want2.json" "$(marker 2)" "claim 2 after the status"
  rep --take feat/s1 --skip-warmup
  [ "$rc" = 0 ] && grep -q 'Slot 1 is yours' <<<"$out" || fail "claim 2: a second take did not get slot 1 (exit $rc): $out / $err"
  bash "$S" --abandon 1 >/dev/null
  c_same "$tmp/want2.json" "$(marker 2)" "claim 2 after a second take"
  rep --take feat/s9 --slot 2 --skip-warmup
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "slot 2 is busy" ] || fail "claim 2: a take on slot 2 was not refused as busy (exit $rc): $out / $err"
  c_same "$tmp/want2.json" "$(marker 2)" "claim 2 after --take --slot 2"
  live="slot 2 is being taken (process $pid is still running); wait for the take to end"
  reset_gh
  c_refused 2 "$tmp/want2.json" "$live" --release 2
  [ ! -s "$tmp/gh.log" ] || fail "claim 2: --release asked gh about a slot that is being taken: $(cat "$tmp/gh.log")"
  c_refused 2 "$tmp/want2.json" "$live" --abandon 2
  c_refused 2 "$tmp/want2.json" "$live" --report check --slot 2 --skill next --role implementer
  reset_gh; merged feat/s2 41 "$(git -C "$tmp/work" rev-parse origin/main)"
  rep --reap
  [ "$rc" = 0 ] && [ "$out" = "No slot freed." ] || fail "claim 2: --reap of a slot that is being taken (exit $rc): $out / $err"
  [ ! -s "$tmp/gh.log" ] || fail "claim 2: --reap asked gh about a slot that is being taken: $(cat "$tmp/gh.log")"
  c_same "$tmp/want2.json" "$(marker 2)" "claim 2 after --reap"
  reset_gh
  bash "$S" --capacity --slot-count 1 >/dev/null
  st=$(bash "$S" --status)
  grep -q "^slot 2  ready           taking: feat/s2 since $since (process $pid) (retiring)" <<<"$st" || fail "claim 2: a retiring slot that is being taken: $st"
  [ "$(bash "$S" --status --porcelain | sed -n 2p | cut -f5)" = retiring ] || fail "claim 2: porcelain field 5 of the retiring slot: $(bash "$S" --status --porcelain)"
  c_same "$tmp/want2.json" "$(marker 2)" "claim 2 after --capacity"
  : > "$tmp/go"
  bg_wait "$p" c2
  bg_pids=()
  [ "$rc" = 0 ] && grep -q 'Slot 2 is yours' <<<"$out" || fail "claim 2: the take did not finish (exit $rc): $out / $err"
  c_finished 2 || fail "claim 2: the finished marker has other keys: $(cat "$(marker 2)")"
  [ "$(mget 2 branch)" = feat/s2 ] || fail "claim 2: the finished marker names '$(mget 2 branch)'"
  [ "$(bash "$S" --status --porcelain | sed -n 2p | cut -f1-3,5)" = "2${T}busy${T}feat/s2${T}retiring" ] || fail "claim 2: slot 2 after the take is not a retiring busy slot: $(bash "$S" --status --porcelain)"
  bash "$S" --capacity --clear >/dev/null
  reset_gh
  bash "$S" --abandon 2 >/dev/null
  rm -f "$tmp/go"
}

# 3 a failed step puts the slot back and frees the claim
c_restored() { # c_restored <n> <count> <last line of standard error> [where]: after rep, the take failed and the slot is as before
  local n=$1 cnt=$2 want=$3 where=${4:-ready}
  [ "$rc" = 1 ] || fail "claim 3 ($want): exit $rc, wanted 1: $out / $err"
  [ "$(tail -n 1 "$tmp/err.txt")" = "$want" ] || fail "claim 3: standard error does not end with [$want]: $err"
  [ "$(tail -c 1 "$tmp/err.txt" | od -An -c | tr -d ' ')" = '\n' ] || fail "claim 3 ($want): standard error does not end with a newline"
  [ ! -e "$(marker "$n")" ] || fail "claim 3 ($want): the marker of slot $n is still there: $(cat "$(marker "$n")")"
  [ -z "$(c_leftovers "$n")" ] || fail "claim 3 ($want): temporary files are left: $(c_leftovers "$n")"
  st=$(WORKER_SLOTS=$cnt bash "$S" --status)
  grep -qxF "$(printf 'slot %s  %-15s free' "$n" "$where")" <<<"$st" || fail "claim 3 ($want): status does not show slot $n free: $st"
  [ "$(WORKER_SLOTS=$cnt bash "$S" --status --porcelain | awk -F '\t' -v n="$n" '$1 == n')" = "${n}${T}free" ] || fail "claim 3 ($want): porcelain does not show slot $n free"
}
claim_case3() {
  claim_reset
  local X Y dir since
  dir="$claim_root/slot-1"
  X=$(c_head 1)
  [ -z "$(c_branch 1)" ] || fail "claim 3: setup: slot 1 is not detached"
  # warm-up, existing slot, new branch
  write_cfg "$exit7_json"
  rep --take feat/f1
  c_restored 1 2 "warm-up 1 failed (exit 7); slot 1 is free again"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$X" ] || fail "claim 3: slot 1 is not detached at $X after the failed warm-up (branch '$(c_branch 1)', head $(c_head 1))"
  [ -z "$(c_ref feat/f1)" ] || fail "claim 3: the new branch feat/f1 was left behind"
  # warm-up, existing branch
  c_mkbranch feat/f2 f2.txt
  Y=$(c_ref feat/f2)
  rep --take feat/f2 --slot 1
  c_restored 1 2 "warm-up 1 failed (exit 7); slot 1 is free again"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$X" ] || fail "claim 3: slot 1 is not detached at $X after the failed warm-up on an existing branch"
  [ "$(c_ref feat/f2)" = "$Y" ] || fail "claim 3: feat/f2 is not at $Y any more: $(c_ref feat/f2)"
  # warm-up, slot not created yet
  [ ! -d "$tmp/wt/slot-4" ] || fail "claim 3: setup: slot-4 exists"
  WORKER_SLOTS=4 rep --take feat/f4 --slot 4
  c_restored 4 4 "warm-up 1 failed (exit 7); slot 4 is free again" "not created yet"
  [ ! -d "$tmp/wt/slot-4" ] || fail "claim 3: the directory slot-4 is left"
  if git -C "$tmp/work" worktree list | grep 'slot-4' >/dev/null; then fail "claim 3: git still lists the worktree slot-4"; fi
  [ -z "$(c_ref feat/f4)" ] || fail "claim 3: the branch feat/f4 was left behind"
  # switch
  cp "$tmp/cfg-claim.json" "$CFG"
  pubcfg
  rep --take feat/f5 --slot 1 --base origin/nope
  c_restored 1 2 "git switch failed (exit 128); slot 1 is free again"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$X" ] || fail "claim 3: slot 1 is not detached at $X after the failed switch"
  [ -z "$(c_ref feat/f5)" ] || fail "claim 3: the branch feat/f5 was left behind"
  # switch, step 5: the branch exists and is checked out in slot 2, so step 4 passes and the real git switch fails
  [ -d "$tmp/wt/slot-2" ] || fail "claim 3: setup: slot-2 does not exist"
  c_mkbranch feat/f12 f12.txt
  Y=$(c_ref feat/f12)
  git -C "$tmp/wt/slot-2" switch -q feat/f12
  rep --take feat/f12 --slot 1
  c_restored 1 2 "git switch failed (exit 128); slot 1 is free again"
  grep -Eq "already (used by worktree|checked out) at" <<<"$err" || fail "claim 3: the take did not reach the real git switch (no git refusal on standard error): $err"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$X" ] || fail "claim 3: slot 1 is not detached at $X after the failed git switch (branch '$(c_branch 1)', head $(c_head 1))"
  [ "$(c_ref feat/f12)" = "$Y" ] || fail "claim 3: feat/f12 is not at $Y any more: $(c_ref feat/f12)"
  [ "$(c_branch 2)" = feat/f12 ] || fail "claim 3: slot 2 left feat/f12 (branch '$(c_branch 2)')"
  git -C "$tmp/wt/slot-2" switch -q --detach origin/main
  git -C "$tmp/work" branch -D feat/f12 >/dev/null
  # fetch
  git -C "$tmp/work" remote set-url origin "$tmp/no-such.git"
  rep --take feat/f6
  c_restored 1 2 "git fetch failed (exit 128); slot 1 is free again"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$X" ] || fail "claim 3: slot 1 is not detached at $X after the failed fetch"
  [ "$(grep -c 'Could not read from remote repository' "$tmp/err.txt" || true)" = 3 ] || fail "claim 3: git's fetch error is not on standard error three times (three attempts): $err"
  git -C "$tmp/work" remote set-url origin "$tmp/origin.git"
  # the stamp cannot be written
  rm -rf "$S1/slot-1.warmup-1"; mkdir "$S1/slot-1.warmup-1"
  rep --take feat/f11 --slot 1
  c_restored 1 2 "warm-up 1 failed (exit 1); slot 1 is free again"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$X" ] || fail "claim 3: slot 1 is not detached at $X after the failed stamp write"
  [ -z "$(c_ref feat/f11)" ] || fail "claim 3: the branch feat/f11 was left behind"
  rmdir "$S1/slot-1.warmup-1"
  # uncommitted files
  echo x > "$tmp/wt/slot-1/untracked.txt"
  rep --take feat/f7 --slot 1
  [ "$rc" = 1 ] && [ "$(tail -n 1 "$tmp/err.txt")" = "slot 1 has uncommitted files; deal with them first: $dir" ] || fail "claim 3: a take on a slot with uncommitted files (exit $rc): $err"
  [ ! -e "$(marker 1)" ] || fail "claim 3: a take refused for uncommitted files left a marker: $(cat "$(marker 1)")"
  [ -z "$(c_leftovers 1)" ] || fail "claim 3: a refused take left temporary files: $(c_leftovers 1)"
  rm -f "$tmp/wt/slot-1/untracked.txt"
  # a changed file keeps a dead claim
  c_mkbranch feat/f8 f8.txt
  write_cfg '[ { "command": "echo changed > f8.txt; exit 7" } ]'
  rep --take feat/f8 --slot 1
  [ "$rc" = 1 ] || fail "claim 3: a failed warm-up that changed a file exited $rc: $out / $err"
  [ "$(tail -n 2 "$tmp/err.txt")" = "slot 1 has uncommitted files: $dir (commit, stash or discard them first)
warm-up 1 failed (exit 7); slot 1 could not be put back and stays claimed: free it with --abandon 1" ] || fail "claim 3: the last two lines of standard error: $err"
  [ "$(c_branch 1)" = feat/f8 ] && [ "$(cat "$tmp/wt/slot-1/f8.txt")" = changed ] || fail "claim 3: slot 1 was switched back or lost the changed file (branch '$(c_branch 1)')"
  since=$(mget 1 since)
  taking_text 1 feat/f8 "$since" > "$tmp/want1.json"
  c_same "$tmp/want1.json" "$(marker 1)" "claim 3: the claim left behind"
  [ -z "$(c_leftovers 1)" ] || fail "claim 3: temporary files are left: $(c_leftovers 1)"
  [ "$(c_porc9 1)" = take-died ] || fail "claim 3: porcelain field 9 of the claim left behind is '$(c_porc9 1)'"
  grep -qF "slot 1  ready           taking: feat/f8 since $since (no process recorded; free it with --abandon 1)" <<<"$(bash "$S" --status)" || fail "claim 3: status of the claim left behind: $(bash "$S" --status)"
  rep --abandon 1
  [ "$rc" = 1 ] && [[ "$err" == *"slot 1 has uncommitted files:"* ]] || fail "claim 3: --abandon on a changed file (exit $rc): $out / $err"
  c_same "$tmp/want1.json" "$(marker 1)" "claim 3: --abandon on a changed file"
  git -C "$tmp/wt/slot-1" checkout -q -- f8.txt
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/f8, a take that did not finish; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 3: --abandon after the file was restored (exit $rc): $out / $err"
  git -C "$tmp/work" branch -D feat/f8 >/dev/null
  # an untracked file keeps a dead claim
  write_cfg '[ { "command": "echo x > junk.txt; exit 7" } ]'
  rep --take feat/f9 --slot 1
  [ "$rc" = 1 ] || fail "claim 3: a failed warm-up that created a file exited $rc: $out / $err"
  [ "$(tail -n 2 "$tmp/err.txt")" = "slot 1 has uncommitted files: $dir (commit, stash or discard them first)
warm-up 1 failed (exit 7); slot 1 could not be put back and stays claimed: free it with --abandon 1" ] || fail "claim 3: the last two lines of standard error (untracked file): $err"
  [ "$(c_branch 1)" = feat/f9 ] && [ -f "$tmp/wt/slot-1/junk.txt" ] || fail "claim 3: slot 1 was switched back or lost junk.txt (branch '$(c_branch 1)')"
  since=$(mget 1 since)
  taking_text 1 feat/f9 "$since" > "$tmp/want1.json"
  c_same "$tmp/want1.json" "$(marker 1)" "claim 3: the claim left behind (untracked file)"
  [ "$(c_porc9 1)" = take-died ] || fail "claim 3: porcelain field 9 of the claim left behind (untracked file) is '$(c_porc9 1)'"
  rep --take feat/f10 --slot 1 --skip-warmup
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "slot 1 is busy" ] || fail "claim 3: a take on the claim left behind (exit $rc): $out / $err"
  rep --abandon 1
  [ "$rc" = 1 ] && [[ "$err" == *"slot 1 has uncommitted files:"* ]] || fail "claim 3: --abandon with junk.txt (exit $rc): $out / $err"
  rm -f "$tmp/wt/slot-1/junk.txt"
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/f9, a take that did not finish; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 3: --abandon after junk.txt was removed (exit $rc): $out / $err"
  [ -z "$(c_branch 1)" ] && [ -z "$(git -C "$tmp/wt/slot-1" status --porcelain)" ] || fail "claim 3: slot 1 is not detached and clean after --abandon"
  git -C "$tmp/work" branch -D feat/f9 >/dev/null
  cp "$tmp/cfg-claim.json" "$CFG"
  pubcfg
}

# 4 a dead claim is recognised and freed only by --abandon, without losing work
claim_case4() {
  claim_reset
  local since dead live dline nline lline tip p
  dead=$(dead_pid); live=$(mypid)
  bash "$S" --take feat/d1 --slot 1 --skip-warmup >/dev/null 2>&1 || fail "claim 4: setup: take feat/d1 failed"
  since=$(mget 1 since)
  taking_text 1 feat/d1 "$since" "$dead" > "$(marker 1)"
  cp "$(marker 1)" "$tmp/want1.json"
  st=$(bash "$S" --status)
  grep -qF "taking: feat/d1 since $since (process $dead has ended; free it with --abandon 1)" <<<"$st" || fail "claim 4: status of a dead claim: $st"
  [ "$(c_porc9 1)" = take-died ] || fail "claim 4: porcelain field 9 of a dead claim is '$(c_porc9 1)'"
  [ "$(bash "$S" --status --porcelain | sed -n 1p | cut -f6)" = unknown ] || fail "claim 4: porcelain field 6 of a dead claim: $(bash "$S" --status --porcelain)"
  rep --take feat/d2 --skip-warmup
  [ "$rc" = 0 ] && grep -q 'Slot 2 is yours' <<<"$out" || fail "claim 4: a take did not get slot 2 beside a dead claim (exit $rc): $out / $err"
  bash "$S" --abandon 2 >/dev/null
  dline="slot 1 has a take that did not finish (process $dead has ended); free it with --abandon 1"
  c_refused 1 "$tmp/want1.json" "$dline" --release 1
  c_refused 1 "$tmp/want1.json" "$dline" --report check --slot 1 --skill next --role implementer
  tip=$(git -C "$tmp/work" rev-parse refs/heads/feat/d1)
  reset_gh; merged feat/d1 42 "$tip"
  rep --reap
  [ "$rc" = 0 ] && [ "$out" = "No slot freed." ] || fail "claim 4: --reap of a dead claim (exit $rc): $out / $err"
  [ ! -s "$tmp/gh.log" ] || fail "claim 4: --reap asked gh about a dead claim: $(cat "$tmp/gh.log")"
  c_same "$tmp/want1.json" "$(marker 1)" "claim 4 after --reap"
  reset_gh
  echo x > "$tmp/wt/slot-1/untracked.txt"
  rep --abandon 1
  [ "$rc" = 1 ] && [[ "$err" == *"slot 1 has uncommitted files:"* ]] || fail "claim 4: --abandon with an untracked file (exit $rc): $out / $err"
  c_same "$tmp/want1.json" "$(marker 1)" "claim 4: --abandon with an untracked file"
  [ -f "$tmp/wt/slot-1/untracked.txt" ] || fail "claim 4: --abandon removed the untracked file"
  rm -f "$tmp/wt/slot-1/untracked.txt"
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/d1, a take that did not finish; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 4: --abandon of a dead claim (exit $rc): $out / $err"
  [ ! -e "$(marker 1)" ] || fail "claim 4: the marker of the dead claim is still there"
  [ "$(c_head 1)" = "$(git -C "$tmp/work" rev-parse origin/main)" ] && [ -z "$(c_branch 1)" ] || fail "claim 4: slot 1 is not detached at origin/main after --abandon"
  [ "$(c_ref feat/d1)" = "$tip" ] || fail "claim 4: feat/d1 is not at its tip any more: $(c_ref feat/d1)"
  # a live pid, then no pid, then a pid out of range
  taking_text 1 feat/d1 "$since" "$live" > "$(marker 1)"; cp "$(marker 1)" "$tmp/want1.json"
  lline="slot 1 is being taken (process $live is still running); wait for the take to end"
  c_refused 1 "$tmp/want1.json" "$lline" --abandon 1
  nline="slot 1 has a take that did not finish (no process recorded); free it with --abandon 1"
  for p in "" 2147483648 0; do
    if [ -z "$p" ]; then taking_text 1 feat/d1 "$since" > "$(marker 1)"; else taking_text 1 feat/d1 "$since" "$p" > "$(marker 1)"; fi
    cp "$(marker 1)" "$tmp/want1.json"
    [ "$(c_porc9 1)" = take-died ] || fail "claim 4: porcelain field 9 of a claim with pid '$p' is '$(c_porc9 1)'"
    grep -qF "taking: feat/d1 since $since (no process recorded; free it with --abandon 1)" <<<"$(bash "$S" --status)" || fail "claim 4: status of a claim with pid '$p': $(bash "$S" --status)"
    c_refused 1 "$tmp/want1.json" "$nline" --release 1
  done
  rm -f "$(marker 1)"
  # a dead claim on a slot that was never created
  [ ! -d "$tmp/wt/slot-4" ] || fail "claim 4: setup: slot-4 exists"
  taking_text 4 feat/d4 "$since" "$dead" > "$(marker 4)"
  WORKER_SLOTS=4 rep --abandon 4
  [ "$rc" = 0 ] && [ "$out" = "Slot 4 is free (was feat/d4, a take that did not finish; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 4: --abandon of a dead claim without a directory (exit $rc): $out / $err"
  [ ! -e "$(marker 4)" ] || fail "claim 4: the marker of slot 4 is still there"
}

# 5 markers across versions
claim_case5() {
  claim_reset
  local tag f p
  # the taking marker of a take that works, read the way the previous version reads it
  write_cfg "$gate_json"
  rm -f "$tmp/go"
  bg_pids=()
  bg_take c5 --take feat/s2 --slot 2; p=$bg_pid
  waitfor 2 taking
  cp "$(marker 2)" "$tmp/taking-prev.json"
  ( json_load "$tmp/taking-prev.json" || exit 1
    [ "$(json_get slot)" = 2 ] && [ "$(json_get branch)" = feat/s2 ] && [ -n "$(json_get since)" ] ) || fail "claim 5: the taking marker is not read by key as slot 2, feat/s2 and a since: $(cat "$tmp/taking-prev.json")"
  [ "$(bash "$S" --status --porcelain | sed -n 2p | cut -f2)" = busy ] || fail "claim 5: the taking marker is not a busy line: $(bash "$S" --status --porcelain)"
  : > "$tmp/go"; bg_wait "$p" c5; bg_pids=()
  [ "$rc" = 0 ] || fail "claim 5: the take did not finish (exit $rc): $out / $err"
  claim_reset
  # markers of the previous version are not claims (their branches exist, so that the reap can look at them)
  git -C "$tmp/work" branch -f feat/v1 origin/main
  git -C "$tmp/work" branch -f feat/r1 origin/main
  json_marker 1 feat/v1 2026-11-05T09:00:00 > "$(marker 1)"
  [ "$(c_porc9 1)" = "" ] || fail "claim 5: a three-key marker has the step '$(c_porc9 1)'"
  rep --take feat/v3 --skip-warmup
  [ "$rc" = 0 ] && grep -q 'Slot 2 is yours' <<<"$out" || fail "claim 5: a take did not skip a three-key marker (exit $rc): $out / $err"
  bash "$S" --abandon 2 >/dev/null
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/v1; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 5: --abandon of a three-key marker (exit $rc): $out / $err"
  hand 1 check 2026-11-05T11:30:00
  [ "$(c_porc9 1)" = check ] || fail "claim 5: a seven-key marker has the step '$(c_porc9 1)'"
  rep --take feat/v3 --skip-warmup
  [ "$rc" = 0 ] && grep -q 'Slot 2 is yours' <<<"$out" || fail "claim 5: a take did not skip a seven-key marker (exit $rc): $out / $err"
  bash "$S" --abandon 2 >/dev/null
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/r1; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 5: --abandon of a seven-key marker (exit $rc): $out / $err"
  printf '{\n  "slot": 1,\n  "branch": "feat/v1",\n  "since": "2026-11-05T09:00:00",\n  "state": "done"\n}\n' > "$(marker 1)"
  [ "$(c_porc9 1)" = "" ] || fail "claim 5: a marker with the state done has the step '$(c_porc9 1)'"
  grep -q '^slot 1  ready           busy: feat/v1 since 2026-11-05T09:00:00' <<<"$(bash "$S" --status)" || fail "claim 5: a marker with the state done is not a finished busy slot: $(bash "$S" --status)"
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/v1; the local branch is kept, delete it yourself if unwanted)." ] || fail "claim 5: --abandon of a marker with the state done (exit $rc): $out / $err"
  # the previous version against a take that is working
  tag=$(git -C "$here" tag --list 'v*' --sort=-v:refname | head -n 1)
  if [ -z "$tag" ]; then
    echo "skipped: no release tag to run the previous version"
  else
    # a release that knows the taking state shows it as taking, an older one as busy; both are not free
    # a complete copy of the scripts/ folder at the tag, whatever library files it sources
    mkdir -p "$tmp/prev"
    git -C "$here" archive --format=tar "$tag" scripts | tar -x -C "$tmp/prev" --strip-components=1
    write_cfg "$gate_json"
    rm -f "$tmp/go"
    bg_pids=()
    bg_take c5b --take feat/v1 --slot 1; p=$bg_pid
    waitfor 1 taking
    set +e; out=$(bash "$tmp/prev/slot.sh" --status 2>&1); rc=$?; set -e
    [ "$rc" = 0 ] && grep -Eq '(busy|taking): feat/v1 since' <<<"$out" || fail "claim 5: the previous version ($tag) does not show the taking slot as busy (exit $rc): $out"
    set +e; out=$(bash "$tmp/prev/slot.sh" --take feat/v2 --skip-warmup 2>&1); rc=$?; set -e
    [ "$rc" = 0 ] && grep -q 'Slot 2 is yours' <<<"$out" || fail "claim 5: the previous version ($tag) did not skip the taking slot (exit $rc): $out"
    bash "$S" --abandon 2 >/dev/null
    : > "$tmp/go"; bg_wait "$p" c5b; bg_pids=()
    [ "$rc" = 0 ] || fail "claim 5: the take did not finish (exit $rc): $out / $err"
  fi
  claim_reset
}

# 6 the claim exists before the fetch, the worktree add and the switch
claim_case6() {
  claim_reset
  local m
  [ ! -d "$tmp/wt/slot-4" ] || fail "claim 6: setup: slot-4 exists"
  mkdir -p "$tmp/hooks"
  m="$claim_root/.slots/slot-4.json"
  printf '%s\n' "m='$m'; if [ -e \"\$m\" ] && grep -q '\"state\": \"taking\"' \"\$m\"; then c=claimed; else c=unclaimed; fi; echo \"\$1 \$c\" >> '$tmp/spy.log'" > "$tmp/hooks/record"
  printf '%s\n' '#!/bin/sh' "sh '$tmp/hooks/record' checkout" > "$tmp/hooks/post-checkout"
  printf '%s\n' '#!/bin/sh' "sh '$tmp/hooks/record' fetch" 'exec git upload-pack "$@"' > "$tmp/hooks/upload-pack"
  chmod +x "$tmp/hooks/post-checkout" "$tmp/hooks/upload-pack"
  git -C "$tmp/work" config core.hooksPath "$tmp/hooks"
  git -C "$tmp/work" config remote.origin.uploadpack "sh '$tmp/hooks/upload-pack'"
  : > "$tmp/spy.log"
  WORKER_SLOTS=4 rep --take feat/c6 --slot 4 --skip-warmup
  [ "$rc" = 0 ] && grep -q 'Slot 4 is yours' <<<"$out" || fail "claim 6: the take failed (exit $rc): $out / $err"
  [ "$(cat "$tmp/spy.log")" = "fetch claimed
checkout claimed
checkout claimed" ] || fail "claim 6: git did not see the claim at the fetch, the worktree add and the switch; the log is: $(tr '\n' '|' < "$tmp/spy.log")"
  # control: with a finished marker the same probe says unclaimed
  c_finished 4 || fail "claim 6: the marker of slot 4 is not finished: $(cat "$(marker 4)")"
  git -C "$tmp/work" fetch -q origin
  git -C "$tmp/wt/slot-4" switch -q -c feat/c6b
  [ "$(cat "$tmp/spy.log")" = "fetch claimed
checkout claimed
checkout claimed
fetch unclaimed
checkout unclaimed" ] || fail "claim 6: the probe cannot tell a claim from a finished marker; the log is: $(tr '\n' '|' < "$tmp/spy.log")"
  git -C "$tmp/work" config --unset core.hooksPath
  git -C "$tmp/work" config --unset remote.origin.uploadpack
  git -C "$tmp/wt/slot-4" switch -q feat/c6   # --abandon refuses a slot on another branch than its marker (bug 322)
  WORKER_SLOTS=4 bash "$S" --abandon 4 >/dev/null
  git -C "$tmp/work" branch -D feat/c6 feat/c6b >/dev/null
}

# 7 the publish is exclusive, in one shell and across the two
c_check_race() { # c_check_race <branch of take 1> <branch of take 2>: checks the results of the two takes ($r1 $o1 $e1, $r2 $o2 $e2); the winner's branch is left in $c_winner
  local wb lb
  { [ "$r1" = 0 ] && [ "$r2" = 1 ]; } || { [ "$r1" = 1 ] && [ "$r2" = 0 ]; } || fail "claim 7: the exits of the two takes are $r1 and $r2, not one 0 and one 1: $o1 / $e1 / $o2 / $e2"
  if [ "$r1" = 0 ]; then wb=$1; lb=$2; else wb=$2; lb=$1; fi
  if [ "$r1" = 0 ]; then
    grep -q 'Slot 1 is yours' <<<"$o1" || fail "claim 7: the winner did not print Slot 1 is yours: $o1"
    [ "${e2##*$'\n'}" = "slot 1 is busy" ] || fail "claim 7: the loser's standard error does not end with 'slot 1 is busy': $e2"
  else
    grep -q 'Slot 1 is yours' <<<"$o2" || fail "claim 7: the winner did not print Slot 1 is yours: $o2"
    [ "${e1##*$'\n'}" = "slot 1 is busy" ] || fail "claim 7: the loser's standard error does not end with 'slot 1 is busy': $e1"
  fi
  [ "$(mget 1 branch)" = "$wb" ] || fail "claim 7: the marker of slot 1 names '$(mget 1 branch)', not the winner $wb"
  if grep -q '"state"\|"pid"' "$(marker 1)"; then fail "claim 7: the marker of slot 1 is not finished: $(cat "$(marker 1)")"; fi
  [ "$(c_branch 1)" = "$wb" ] || fail "claim 7: slot 1 is on '$(c_branch 1)', not on the winner $wb"
  [ -z "$(c_ref "$lb")" ] || fail "claim 7: the loser's branch $lb exists (it fetched or switched)"
  [ -z "$(c_leftovers 1)" ] || fail "claim 7: temporary files are left: $(c_leftovers 1)"
  c_winner=$wb
}
claim_case7() {
  claim_reset
  local p1 p2
  # same shell
  bg_pids=()
  NIGHTMILL_CLAIM_GATE="$tmp/claim-go" bg_take x1 --take feat/x1 --slot 1 --skip-warmup; p1=$bg_pid
  NIGHTMILL_CLAIM_GATE="$tmp/claim-go" bg_take x2 --take feat/x2 --slot 1 --skip-warmup; p2=$bg_pid
  wait_claims 1 2
  : > "$tmp/claim-go"
  bg_wait "$p1" x1; r1=$rc; o1=$out; e1=$err
  bg_wait "$p2" x2; r2=$rc; o2=$out; e2=$err
  bg_pids=()
  c_check_race feat/x1 feat/x2
  c_finished 1 || fail "claim 7: the winner's marker has other keys than slot, branch, since: $(cat "$(marker 1)")"
  claim_reset
  git -C "$tmp/work" branch -D "$c_winner" >/dev/null
}

# 8 the claim of a take with an issue carries the pair (iteration 79, #203)
claim_case8() {
  claim_reset
  local p since pid
  write_cfg "$gate_json"
  rm -f "$tmp/go"
  bg_pids=()
  bg_take c8 --take feat/s8 --slot 2 --issue 203 --kind story; p=$bg_pid
  waitfor 2 taking
  since=$(mget 2 since); pid=$(bg_winpid "$p")
  [ "$(grep -o '"[A-Za-z]*":' "$(marker 2)" | tr -d '\n')" = '"slot":"branch":"since":"issue":"issueKind":"state":"pid":' ] || fail "claim 8: the claim keys: $(cat "$(marker 2)")"
  printf '{\n  "slot": 2,\n  "branch": "feat/s8",\n  "since": "%s",\n  "issue": 203,\n  "issueKind": "story",\n  "state": "taking",\n  "pid": %s\n}\n' "$since" "$pid" > "$tmp/want8.json"
  c_same "$tmp/want8.json" "$(marker 2)" "claim 8: the claim of a take with an issue"
  [ "$(bash "$S" --status --porcelain | sed -n 2p | cut -f9,11,12)" = "taking${T}203${T}story" ] || fail "claim 8: fields 9, 11, 12 while taking: $(bash "$S" --status --porcelain)"
  [ "$(bash "$S" --status --porcelain | sed -n 2p | awk -F '\t' '{ print NF }')" = 12 ] || fail "claim 8: a taking line has not twelve fields"
  : > "$tmp/go"
  bg_wait "$p" c8
  [ "$rc" = 0 ] || fail "claim 8: the take exited $rc: $out / $err"
  [ "$(mget 2 issue)/$(mget 2 issueKind)" = "203/story" ] || fail "claim 8: the finished marker lost the pair: $(cat "$(marker 2)")"
  [ "$(grep -o '"[A-Za-z]*":' "$(marker 2)" | tr -d '\n')" = '"slot":"branch":"since":"issue":"issueKind":' ] || fail "claim 8: the finished marker keys"
  bg_pids=()
  bash "$S" --abandon 2 >/dev/null
  claim_reset
}

claim_case1
claim_case2
claim_case3
claim_case4
claim_case5
claim_case6
claim_case7
claim_case8
claim_reset

echo "== marker retries (iteration 35)"
# marker retries (iteration 35): a take tries its own marker changes (the move of the finished marker over its claim,
# the rewrite of a claim it leaves behind without pid, the removal of its claim) up to 21 times, 0.25 s apart, while a
# reader holds the marker open; the publish of the claim is tried once. Cases 1 to 4 hold the marker open from a reader
# and need Windows (a powershell process that opens it with FileShare.Read); they print a skip line elsewhere.
# Case 5 (the publish is tried once) runs everywhere. Cases 6 to 10 run everywhere: a failing mv or rm first on the PATH
# stands in for the reader, so the retries are tested also where no reader can block a rename.
reader_ok=0
if command -v powershell >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1; then reader_ok=1; fi
reader_pid=""
retry_L=0
hold() { # hold <file>: open it with FileShare.Read (no delete sharing) from a background powershell until letgo
  local wf wh wl end
  rm -f "$tmp/held" "$tmp/let-go"
  wf=$(cygpath -w "$1"); wh=$(cygpath -w "$tmp/held"); wl=$(cygpath -w "$tmp/let-go")
  powershell -NoProfile -Command "\$f = [System.IO.File]::Open('$wf', [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read); [System.IO.File]::WriteAllText('$wh', ''); \$i = 0; while (-not (Test-Path -LiteralPath '$wl') -and \$i -lt 1200) { \$i++; Start-Sleep -Milliseconds 100 }; \$f.Dispose()" >/dev/null 2>&1 &
  reader_pid=$!
  end=$((SECONDS + 60))
  while [ ! -e "$tmp/held" ]; do
    [ "$SECONDS" -lt "$end" ] || fail "hold: the reader did not open $1 within 60 s"
    sleep 0.1
  done
}
letgo() { : > "$tmp/let-go"; if [ -n "$reader_pid" ]; then wait "$reader_pid" 2>/dev/null || true; fi; reader_pid=""; }
fail() { if [ -n "$reader_pid" ]; then : > "$tmp/let-go"; fi; claim_stop; echo "FAIL: $*" >&2; exit 1; }
r_poll() { # r_poll <what> <command...>: until the command succeeds (60 s at most)
  local what=$1 end=$((SECONDS + 60)); shift
  until "$@"; do
    [ "$SECONDS" -lt "$end" ] || fail "retries: $what did not happen within 60 s"
    sleep 0.1
  done
}
r_at_move() { # r_at_move <pid> <what> <sign command...>: wait for the sign, then 1 s; the take still runs, the marker is as before
  local p=$1 what=$2; shift 2
  r_poll "$what" "$@"
  sleep 1
  kill -0 "$p" 2>/dev/null || fail "retries: the take ended within 1 s of $what: it tried once, not again"
  c_same "$tmp/before.json" "$(marker 1)" "retries: after 1 s at $what"
}
r_sign_take_tmp() { [ -e "$S1/slot-1.take.tmp" ]; }
r_sign_left() { compgen -G "$S1/slot-1.left.*.tmp" >/dev/null; }
r_sign_r2_gone() { [ -z "$(c_ref feat/r2)" ]; }
r_sign_r2_there() { [ -n "$(c_ref feat/r2)" ]; }
r_ref() { # r_ref: after rep, record the exit code, the last line and the number of lines of standard error of a reference run
  ref_rc=$rc; ref_last=$(tail -n 1 "$tmp/err.txt" | tr -d '\r'); ref_lines=$(wc -l < "$tmp/err.txt" | tr -d ' ')
}
r_same_as_ref() { # r_same_as_ref <case> <name> <rc> : the held run (output in $tmp/<name>.err) gives the reference's exit code, last line and number of lines
  local got_last got_lines
  got_last=$(tail -n 1 "$tmp/$2.err" | tr -d '\r'); got_lines=$(wc -l < "$tmp/$2.err" | tr -d ' ')
  [ "$3" = "$ref_rc" ] || fail "retries $1: exit $3, the reference run gave $ref_rc"
  [ "$got_last" = "$ref_last" ] || fail "retries $1: last line of standard error [$got_last], the reference run gave [$ref_last]"
  [ "$got_lines" = "$ref_lines" ] || fail "retries $1: $got_lines lines of standard error, the reference run gave $ref_lines (nothing may be printed for a failed try): $(cat "$tmp/$2.err")"
}
r_skip() { echo "skipped: no reader that holds the marker open (needs Windows)"; }

# 1 the finishing move
retry_case1() {
  claim_reset
  git -C "$tmp/work" branch -D feat/r1 >/dev/null 2>&1 || true   # both runs start without the branch (an earlier case may have left it)
  local p since
  write_cfg "$gate_json"
  : > "$tmp/go"
  rep --take feat/r1 --slot 1
  r_ref; retry_L=$ref_lines
  claim_reset; git -C "$tmp/work" branch -D feat/r1 >/dev/null
  write_cfg "$gate_json"
  bg_pids=()
  bg_take r1 --take feat/r1 --slot 1; p=$bg_pid
  waitfor 1 taking
  cp "$(marker 1)" "$tmp/before.json"
  hold "$(marker 1)"
  : > "$tmp/go"
  r_at_move "$p" "the finishing move" r_sign_take_tmp
  letgo
  bg_wait "$p" r1
  bg_pids=()
  [ "$rc" = 0 ] && grep -q 'Slot 1 is yours' <<<"$out" || fail "retries 1: the take did not finish after the reader let go (exit $rc): $out / $err"
  r_same_as_ref 1 r1 "$rc"
  c_finished 1 || fail "retries 1: the marker is not a finished marker: $(cat "$(marker 1)")"
  [ "$(mget 1 branch)" = feat/r1 ] && [ "$(c_branch 1)" = feat/r1 ] || fail "retries 1: slot 1 is not on feat/r1"
  [ -z "$(c_leftovers 1)" ] || fail "retries 1: temporary files are left: $(c_leftovers 1)"
  [[ "$(bash "$S" --status --porcelain | sed -n 1p)" == "1${T}busy${T}feat/r1${T}"* ]] || fail "retries 1: porcelain line 1: $(bash "$S" --status --porcelain)"
  rep --report check --slot 1 --skill next --role implementer
  [ "$rc" = 0 ] || fail "retries 1: --report on the finished slot exited $rc: $err"
  rep --abandon 1
  [ "$rc" = 0 ] || fail "retries 1: --abandon exited $rc: $err"
  git -C "$tmp/work" branch -D feat/r1 >/dev/null
}

# 2 the removal of the claim (restore item 5)
retry_case2() {
  claim_reset
  local p
  write_cfg "[ { \"command\": \"$gate_cmd; exit 7\" } ]"
  : > "$tmp/go"
  rep --take feat/r2 --slot 1
  r_ref
  [ "$ref_rc" = 1 ] && [ "$ref_last" = "warm-up 1 failed (exit 7); slot 1 is free again" ] || fail "retries 2: the reference run (exit $ref_rc): $err"
  claim_reset
  write_cfg "[ { \"command\": \"$gate_cmd; exit 7\" } ]"
  bg_pids=()
  bg_take r2 --take feat/r2 --slot 1; p=$bg_pid
  waitfor 1 taking
  r_poll "the switch to feat/r2" r_sign_r2_there
  cp "$(marker 1)" "$tmp/before.json"
  hold "$(marker 1)"
  : > "$tmp/go"
  r_at_move "$p" "the removal of the claim" r_sign_r2_gone
  letgo
  bg_wait "$p" r2
  bg_pids=()
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "warm-up 1 failed (exit 7); slot 1 is free again" ] || fail "retries 2: the take (exit $rc): $err"
  r_same_as_ref 2 r2 "$rc"
  [ ! -e "$(marker 1)" ] || fail "retries 2: the marker is still there: $(cat "$(marker 1)")"
  [ -z "$(c_branch 1)" ] || fail "retries 2: slot 1 is not detached"
  [ "$(bash "$S" --status --porcelain | sed -n 1p)" = "1${T}free" ] || fail "retries 2: porcelain line 1: $(bash "$S" --status --porcelain)"
}

# 3 the rewrite without pid
retry_case3() {
  claim_reset
  local p since
  c_mkbranch feat/rw rw.txt
  write_cfg "[ { \"command\": \"$gate_cmd; echo changed > rw.txt; exit 7\" } ]"
  : > "$tmp/go"
  rep --take feat/rw --slot 1
  r_ref
  [ "$ref_rc" = 1 ] && [ "$ref_last" = "warm-up 1 failed (exit 7); slot 1 could not be put back and stays claimed: free it with --abandon 1" ] || fail "retries 3: the reference run (exit $ref_rc): $err"
  claim_reset
  write_cfg "[ { \"command\": \"$gate_cmd; echo changed > rw.txt; exit 7\" } ]"
  bg_pids=()
  bg_take r3 --take feat/rw --slot 1; p=$bg_pid
  waitfor 1 taking
  since=$(mget 1 since)
  cp "$(marker 1)" "$tmp/before.json"
  hold "$(marker 1)"
  : > "$tmp/go"
  r_at_move "$p" "the rewrite of the claim" r_sign_left
  letgo
  bg_wait "$p" r3
  bg_pids=()
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "warm-up 1 failed (exit 7); slot 1 could not be put back and stays claimed: free it with --abandon 1" ] || fail "retries 3: the take (exit $rc): $err"
  r_same_as_ref 3 r3 "$rc"
  taking_text 1 feat/rw "$since" > "$tmp/want1.json"
  c_same "$tmp/want1.json" "$(marker 1)" "retries 3: the claim left behind"
  [ -z "$(c_leftovers 1)" ] || fail "retries 3: temporary files are left: $(c_leftovers 1)"
  [ "$(c_porc9 1)" = take-died ] || fail "retries 3: porcelain field 9 is '$(c_porc9 1)'"
  git -C "$tmp/wt/slot-1" checkout -q -- rw.txt
  rep --abandon 1
  [ "$rc" = 0 ] || fail "retries 3: --abandon exited $rc: $err"
  git -C "$tmp/work" branch -D feat/rw >/dev/null
}

# 4 a reader that never lets go
retry_case4() {
  claim_reset
  local p since t0 elapsed pid
  write_cfg "$gate_json"
  bg_pids=()
  bg_take r4 --take feat/r4 --slot 1; p=$bg_pid
  waitfor 1 taking
  since=$(mget 1 since); pid=$(bg_winpid "$p")
  cp "$(marker 1)" "$tmp/before.json"
  hold "$(marker 1)"
  t0=$SECONDS
  : > "$tmp/go"
  r_poll "the end of the take" bash -c "! kill -0 $p 2>/dev/null"
  elapsed=$((SECONDS - t0))
  bg_wait "$p" r4
  bg_pids=()
  letgo
  [ "$rc" = 1 ] || fail "retries 4: the take exited $rc: $out / $err"
  [ "$elapsed" -ge 9 ] || fail "retries 4: the take ended after $elapsed s, not after at least 9 s (it did not retry)"
  [ "${err##*$'\n'}" = "write marker failed (exit 1); slot 1 stays claimed: free it with --abandon 1" ] || fail "retries 4: the last line of standard error: $err"
  [ "$(wc -l < "$tmp/r4.err" | tr -d ' ')" -le $((retry_L + 3)) ] || fail "retries 4: more than $((retry_L + 3)) lines of standard error: $err"
  c_same "$tmp/before.json" "$(marker 1)" "retries 4: the claim"
  [ -z "$(c_leftovers 1)" ] || fail "retries 4: temporary files are left: $(c_leftovers 1)"
  [ "$(c_branch 1)" = feat/r4 ] || fail "retries 4: slot 1 is on '$(c_branch 1)'"
  grep -qF "taking: feat/r4 since $since (process $pid has ended; free it with --abandon 1)" <<<"$(bash "$S" --status)" || fail "retries 4: status: $(bash "$S" --status)"
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/r4, a take that did not finish; the local branch is kept, delete it yourself if unwanted)." ] || fail "retries 4: --abandon (exit $rc): $out / $err"
  git -C "$tmp/work" branch -D feat/r4 >/dev/null
}

# 5 the publish is tried once
retry_case5() {
  claim_reset
  local p1 p2 t0 e1="" e2="" end
  bg_pids=()
  NIGHTMILL_CLAIM_GATE="$tmp/claim-go" bg_take q1 --take feat/p5a --slot 1 --skip-warmup; p1=$bg_pid
  NIGHTMILL_CLAIM_GATE="$tmp/claim-go" bg_take q2 --take feat/p5b --slot 1 --skip-warmup; p2=$bg_pid
  wait_claims 1 2
  t0=$SECONDS
  : > "$tmp/claim-go"
  end=$((SECONDS + 60))
  while [ -z "$e1" ] || [ -z "$e2" ]; do
    [ "$SECONDS" -lt "$end" ] || fail "retries 5: the takes did not end within 60 s"
    if [ -z "$e1" ] && ! kill -0 "$p1" 2>/dev/null; then e1=$((SECONDS - t0 + 1)); fi
    if [ -z "$e2" ] && ! kill -0 "$p2" 2>/dev/null; then e2=$((SECONDS - t0 + 1)); fi
    sleep 0.1
  done
  bg_wait "$p1" q1; r1=$rc; o1=$out; e1s=$err
  bg_wait "$p2" q2; r2=$rc; o2=$out; e2s=$err
  bg_pids=()
  { [ "$r1" = 0 ] && [ "$r2" = 1 ]; } || { [ "$r1" = 1 ] && [ "$r2" = 0 ]; } || fail "retries 5: exits $r1 and $r2, not one 0 and one 1: $o1 / $e1s / $o2 / $e2s"
  if [ "$r1" = 0 ]; then
    [ "${e2s##*$'\n'}" = "slot 1 is busy" ] || fail "retries 5: the loser's standard error: $e2s"
    [ "$e2" -le 4 ] || fail "retries 5: the loser ended $e2 s after the gate opened: the publish was retried"
  else
    [ "${e1s##*$'\n'}" = "slot 1 is busy" ] || fail "retries 5: the loser's standard error: $e1s"
    [ "$e1" -le 4 ] || fail "retries 5: the loser ended $e1 s after the gate opened: the publish was retried"
  fi
  claim_reset
  git -C "$tmp/work" branch -D feat/p5a >/dev/null 2>&1 || true
  git -C "$tmp/work" branch -D feat/p5b >/dev/null 2>&1 || true
}

# 6 to 10 a failing mv or rm on the PATH in place of the reader
mkdir -p "$tmp/shim"
real_mv=$(command -v mv); real_rm=$(command -v rm)
cat > "$tmp/shim/mv" <<'EOF'
#!/usr/bin/env bash
# fails the first SHIM_FAILS calls whose target is a slot-1 marker, as a reader that holds it open would
cmd=${0##*/}
last=${!#}
case "$last" in
  */slot-1.json)
    echo x >> "$SHIM_COUNT"
    n=$(( $(wc -l < "$SHIM_COUNT") ))
    if [ "$n" -le "${SHIM_FAILS:-0}" ]; then
      if [ "$cmd" = mv ]; then echo "mv: cannot move '$2' to '$last': Device or resource busy" >&2
      else echo "rm: cannot remove '$last': Device or resource busy" >&2; fi
      exit 1
    fi ;;
esac
if [ "$cmd" = mv ]; then exec "$SHIM_REAL_MV" "$@"; else exec "$SHIM_REAL_RM" "$@"; fi
EOF
chmod +x "$tmp/shim/mv"; cp "$tmp/shim/mv" "$tmp/shim/rm"
shim_rep() { # shim_rep <fails> <arguments...>: rep with the shim first on the PATH; the tries are counted in $tmp/shim.count
  local f=$1; shift
  : > "$tmp/shim.count"
  SHIM_COUNT="$tmp/shim.count" SHIM_FAILS=$f SHIM_REAL_MV=$real_mv SHIM_REAL_RM=$real_rm PATH="$tmp/shim:$PATH" rep "$@"
}
shim_tries() { wc -l < "$tmp/shim.count" | tr -d ' '; }
shim_quiet() { # shim_quiet <case>: the failed tries printed nothing
  if grep -q 'Device or resource busy' <<<"$err"; then fail "retries $1: a failed try was printed: $err"; fi
}

retry_case6() { # the finishing move fails five times, then goes through
  claim_reset
  shim_rep 5 --take feat/s6 --slot 1 --skip-warmup
  [ "$rc" = 0 ] && grep -q 'Slot 1 is yours' <<<"$out" || fail "retries 6: the take did not finish (exit $rc): $out / $err"
  shim_quiet 6
  [ "$(shim_tries)" = 6 ] || fail "retries 6: the move was tried $(shim_tries) times, not 6"
  c_finished 1 || fail "retries 6: the marker is not a finished marker: $(cat "$(marker 1)")"
  [ -z "$(c_leftovers 1)" ] || fail "retries 6: temporary files are left: $(c_leftovers 1)"
  bash "$S" --abandon 1 >/dev/null
  git -C "$tmp/work" branch -D feat/s6 >/dev/null
}
retry_case7() { # the rewrite of the claim fails five times, then goes through
  claim_reset
  local since
  write_cfg '[ { "command": "echo x > junk.txt; exit 7" } ]'
  shim_rep 5 --take feat/s7 --slot 1
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "warm-up 1 failed (exit 7); slot 1 could not be put back and stays claimed: free it with --abandon 1" ] || fail "retries 7: the take (exit $rc): $err"
  shim_quiet 7
  [ "$(shim_tries)" = 6 ] || fail "retries 7: the rewrite was tried $(shim_tries) times, not 6"
  since=$(mget 1 since)
  taking_text 1 feat/s7 "$since" > "$tmp/want1.json"
  c_same "$tmp/want1.json" "$(marker 1)" "retries 7: the claim left behind"
  [ -z "$(c_leftovers 1)" ] || fail "retries 7: temporary files are left: $(c_leftovers 1)"
  rm -f "$tmp/wt/slot-1/junk.txt"
  bash "$S" --abandon 1 >/dev/null
  git -C "$tmp/work" branch -D feat/s7 >/dev/null
}
retry_case8() { # the removal in the restore fails five times, then goes through
  claim_reset
  write_cfg "$exit7_json"
  shim_rep 5 --take feat/s8 --slot 1
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "warm-up 1 failed (exit 7); slot 1 is free again" ] || fail "retries 8: the take (exit $rc): $err"
  shim_quiet 8
  [ "$(shim_tries)" = 6 ] || fail "retries 8: the removal was tried $(shim_tries) times, not 6"
  [ ! -e "$(marker 1)" ] || fail "retries 8: the marker is still there: $(cat "$(marker 1)")"
}
retry_case9() { # the removal for uncommitted files (step 3) fails five times, then goes through
  claim_reset
  echo x > "$tmp/wt/slot-1/untracked.txt"
  shim_rep 5 --take feat/s9 --slot 1 --skip-warmup
  [ "$rc" = 1 ] && [ "${err##*$'\n'}" = "slot 1 has uncommitted files; deal with them first: $claim_root/slot-1" ] || fail "retries 9: the take (exit $rc): $err"
  shim_quiet 9
  [ "$(shim_tries)" = 6 ] || fail "retries 9: the removal was tried $(shim_tries) times, not 6"
  [ ! -e "$(marker 1)" ] || fail "retries 9: the marker is still there: $(cat "$(marker 1)")"
  rm -f "$tmp/wt/slot-1/untracked.txt"
}
retry_case10() { # a move that never works: bounded, and iteration 34's message and state
  claim_reset
  local t0 elapsed
  t0=$SECONDS
  shim_rep 1000 --take feat/s10 --slot 1 --skip-warmup
  elapsed=$((SECONDS - t0))
  [ "$rc" = 1 ] || fail "retries 10: the take exited $rc: $out / $err"
  [ "$elapsed" -ge 9 ] && [ "$elapsed" -le 60 ] || fail "retries 10: the take ended after $elapsed s, not within 9 to 60 s"
  [ "${err##*$'\n'}" = "write marker failed (exit 1); slot 1 stays claimed: free it with --abandon 1" ] || fail "retries 10: the last line of standard error: $err"
  [ "$(shim_tries)" = 42 ] || fail "retries 10: $(shim_tries) tries, not 42 (21 for the move and 21 for the rewrite)"
  [ "$(grep -c 'Device or resource busy' <<<"$err" || true)" = 2 ] || fail "retries 10: only the last try of each change may print: $err"
  grep -q '"pid"' "$(marker 1)" || fail "retries 10: the claim lost its pid: $(cat "$(marker 1)")"
  grep -q '"state": "taking"' "$(marker 1)" || fail "retries 10: the marker is not the claim: $(cat "$(marker 1)")"
  [ -z "$(c_leftovers 1)" ] || fail "retries 10: temporary files are left: $(c_leftovers 1)"
  [ "$(c_branch 1)" = feat/s10 ] || fail "retries 10: slot 1 is on '$(c_branch 1)'"
}

if [ "$reader_ok" = 1 ]; then
  retry_case1
  retry_case2
  retry_case3
  retry_case4
else
  r_skip; r_skip; r_skip; r_skip
  retry_L=0
fi
retry_case5
retry_case6
retry_case7
retry_case8
retry_case9
retry_case10
claim_reset
git -C "$tmp/work" branch -D feat/s10 >/dev/null 2>&1 || true
cp "$tmp/cfg-claim.json" "$CFG"
pubcfg

echo "== interruption (iteration 36)"
# interruption (iteration 36): a take that is interrupted after it has claimed its slot (INT or TERM in bash) runs the
# same restore as a failed take and says "<step> interrupted (INT)" with the outcome, exit 130 for INT and 143 for
# TERM. Each take runs as a job of its own (set -m: a job of its own process group, otherwise INT is ignored) and the
# signal goes to its group. Seven cases: (1) in the warm-up the slot is free and unswitched; (2) after the warm-up
# changed a file the slot cannot be put back and a dead claim stays that --abandon frees; (3) while the finished marker
# is written the claim stays (needs Windows, as the reader of iteration 35); (4) KILL leaves a dead claim, as in
# iteration 34; (5) in the fetch and (6) in the switch, held by a hook, the slot is free; (7) at the publish nothing
# was claimed. Every wait is bounded and no process is left behind.
i_pids=()
i_p=""
i_gate=""
i_kill_all() { # the whole group of every job, and the hook of cases 5 and 6, then the gates
  local p h
  for p in ${i_pids[@]+"${i_pids[@]}"}; do kill -KILL -- "-$p" 2>/dev/null || true; done
  : > "$tmp/hold-go"
  if [ -f "$tmp/hold.pid" ]; then for h in $(cat "$tmp/hold.pid"); do kill -KILL "$h" 2>/dev/null || true; done; fi
}
fail() { i_kill_all; if [ -n "$reader_pid" ]; then : > "$tmp/let-go"; fi; claim_stop; echo "FAIL: $*" >&2; exit 1; }
i_pidgate() { echo "echo \$\$ > '$tmp/gate.pid'; $gate_cmd"; } # the gate warm-up, writing its own pid first
# A file started with INT ignored (a background job of a shell without job control) passes the ignore on to every take,
# set -m or not, and bash cannot trap or reset a signal ignored on entry (bug #602): then perl, which can, sets INT back
# to its default and execs the take (same pid). The probe is a bash that sends itself INT and must catch it.
i_reset=()
if ! bash -c 'trap "exit 0" INT; kill -INT $$; exit 1' 2>/dev/null; then
  command -v perl >/dev/null 2>&1 || fail "interruption: INT is ignored here and perl, which resets it for the takes, is missing"
  i_reset=(perl -e '$SIG{INT} = "DEFAULT"; exec { $ARGV[0] } @ARGV or die "exec $ARGV[0]: $!\n"')
fi
i_start() { # i_start <name> <take arguments...>: the take as a job of its own; its pid (and group) is left in $i_p
  local name=$1; shift
  set -m
  NIGHTMILL_CLAIM_GATE="$i_gate" ${i_reset[@]+"${i_reset[@]}"} bash "$S" "$@" >"$tmp/$name.out" 2>"$tmp/$name.err" </dev/null &
  i_p=$!
  set +m
  i_pids+=("$i_p"); bg_pids+=("$i_p")
}
i_poll() { # i_poll <what> <command...>: until the command succeeds (60 s at most)
  local what=$1 end=$((SECONDS + 60)); shift
  until "$@"; do
    [ "$SECONDS" -lt "$end" ] || fail "interruption: $what did not happen within 60 s"
    kill -0 "$i_p" 2>/dev/null || { "$@" && return 0; fail "interruption: the take ended before $what: $(cat "$tmp"/*.err 2>/dev/null | tail -n 5)"; }
    sleep 0.1
  done
}
i_sign_gatepid() { [ -s "$tmp/gate.pid" ]; }
i_sign_holdpid() { [ -s "$tmp/hold.pid" ]; }
i_sign_claimtmp() { compgen -G "$S1/slot-1.claim.*.tmp" >/dev/null; }
i_sign() { kill -"$1" -- "-$i_p"; } # i_sign <INT|TERM|KILL>: the signal to the group of the take
i_end() { # i_end <name>: wait for the take (60 s at most); leaves $i_rc and $i_last (last line of standard error)
  local end=$((SECONDS + 60))
  while kill -0 "$i_p" 2>/dev/null; do
    if [ "$SECONDS" -ge "$end" ]; then fail "interruption: the take did not end within 60 s after the signal"; fi
    sleep 0.1
  done
  i_rc=0; wait "$i_p" || i_rc=$?
  i_last=$(tail -n 1 "$tmp/$1.err" | tr -d '\r')
}
i_gone() { # i_gone <what> <pid file>: every pid in the file has ended within 5 s
  local end=$((SECONDS + 5)) p alive
  [ -f "$2" ] || return 0
  while :; do
    alive=""
    for p in $(cat "$2"); do if kill -0 "$p" 2>/dev/null; then alive="$alive $p"; fi; done
    [ -z "$alive" ] && return 0
    [ "$SECONDS" -lt "$end" ] || fail "interruption: $1: a process is still running 5 s after the interruption:$alive"
    sleep 0.1
  done
}
i_free() { # i_free <case> <branch> <X>: the slot is free and unswitched
  local c=$1 b=$2 x=$3
  [ ! -e "$(marker 1)" ] || fail "interruption $c: the marker of slot 1 is still there: $(cat "$(marker 1)")"
  [ -z "$(c_leftovers 1)" ] || fail "interruption $c: temporary files are left: $(c_leftovers 1)"
  [ -z "$(c_branch 1)" ] && [ "$(c_head 1)" = "$x" ] || fail "interruption $c: slot 1 is not detached at $x (branch '$(c_branch 1)', head $(c_head 1))"
  [ -z "$(c_ref "$b")" ] || fail "interruption $c: the branch $b was left behind"
  [ "$(bash "$S" --status --porcelain | sed -n 1p)" = "1${T}free" ] || fail "interruption $c: porcelain line 1: $(bash "$S" --status --porcelain)"
}
i_clean() { # a clean start for a case: slots free, gate warm-up config, no pid files, the branch gone
  claim_reset
  rm -f "$tmp/gate.pid" "$tmp/hold.pid" "$tmp/hold.winpid" "$tmp/hold-go"
  i_pids=(); bg_pids=(); i_gate=""
  for b in "$@"; do git -C "$tmp/work" branch -D "$b" >/dev/null 2>&1 || true; done
}
i_X=""

# 1 interrupted in the warm-up: the slot is free and unswitched
intr_case1() {
  local sig code want branch
  for sig in INT TERM; do
    if [ "$sig" = INT ]; then code=130; branch=feat/i1; else code=143; branch=feat/i2; fi
    i_clean feat/i1 feat/i2
    write_cfg "[ { \"command\": \"$(i_pidgate)\" } ]"
    i_X=$(c_head 1)
    i_start i1 --take "$branch" --slot 1
    waitfor 1 taking
    i_poll "the warm-up's pid file" i_sign_gatepid
    i_sign "$sig"
    i_end i1
    want="warm-up 1 interrupted ($sig); slot 1 is free again"
    [ "$i_last" = "$want" ] || fail "interruption 1 ($sig): the last line of standard error is [$i_last], wanted [$want]: $(cat "$tmp/i1.err")"
    [ "$i_rc" = "$code" ] || fail "interruption 1 ($sig): exit $i_rc, wanted $code"
    i_free 1 "$branch" "$i_X"
    i_gone "interruption 1 ($sig)" "$tmp/gate.pid"
  done
}

# 2 interrupted after the warm-up changed a file: a dead claim that --abandon frees
intr_case2() {
  local since want
  i_clean feat/i3
  c_mkbranch feat/i3 i3.txt
  write_cfg "[ { \"command\": \"echo changed > i3.txt; $(i_pidgate)\" } ]"
  i_start i3 --take feat/i3 --slot 1
  waitfor 1 taking
  i_poll "the warm-up's pid file" i_sign_gatepid
  i_sign INT
  i_end i3
  [ "$i_rc" = 130 ] || fail "interruption 2: exit $i_rc, wanted 130: $(cat "$tmp/i3.err")"
  want="slot 1 has uncommitted files: $claim_root/slot-1 (commit, stash or discard them first)
warm-up 1 interrupted (INT); slot 1 could not be put back and stays claimed: free it with --abandon 1"
  [ "$(tail -n 2 "$tmp/i3.err" | tr -d '\r')" = "$want" ] || fail "interruption 2: the last two lines of standard error are [$(tail -n 2 "$tmp/i3.err")]"
  [ "$(c_branch 1)" = feat/i3 ] || fail "interruption 2: slot 1 is not on feat/i3 (branch '$(c_branch 1)')"
  [ "$(cat "$tmp/wt/slot-1/i3.txt")" = changed ] || fail "interruption 2: the changed file was not kept"
  since=$(mget 1 since)
  taking_text 1 feat/i3 "$since" > "$tmp/want.json"
  c_same "$tmp/want.json" "$(marker 1)" "interruption 2"
  [ "$(c_porc9 1)" = take-died ] || fail "interruption 2: porcelain field 9 is '$(c_porc9 1)', not take-died"
  rep --status
  grep -qF "taking: feat/i3 since $since (no process recorded; free it with --abandon 1)" <<<"$out" || fail "interruption 2: status: $out"
  i_gone "interruption 2" "$tmp/gate.pid"
  git -C "$tmp/wt/slot-1" checkout -- i3.txt
  rep --abandon 1
  [ "$rc" = 0 ] && [ "$out" = "Slot 1 is free (was feat/i3, a take that did not finish; the local branch is kept, delete it yourself if unwanted)." ] || fail "interruption 2: --abandon (exit $rc): $out / $err"
  [ ! -e "$(marker 1)" ] || fail "interruption 2: the marker is still there after --abandon"
  git -C "$tmp/work" branch -D feat/i3 >/dev/null
}

# 3 interrupted while writing the finished marker: the claim stays without pid
intr_case3() {
  local since want
  i_clean feat/i4
  write_cfg "$gate_json"
  i_start i4 --take feat/i4 --slot 1
  waitfor 1 taking
  hold "$(marker 1)"
  : > "$tmp/go"
  i_poll "the finishing move" r_sign_take_tmp
  i_sign INT
  sleep 1
  letgo
  i_end i4
  want="write marker interrupted (INT); slot 1 stays claimed: free it with --abandon 1"
  [ "$i_last" = "$want" ] || fail "interruption 3: the last line of standard error is [$i_last], wanted [$want]"
  [ "$i_rc" = 130 ] || fail "interruption 3: exit $i_rc, wanted 130"
  since=$(mget 1 since)
  taking_text 1 feat/i4 "$since" > "$tmp/want.json"
  c_same "$tmp/want.json" "$(marker 1)" "interruption 3"
  [ -z "$(c_leftovers 1)" ] || fail "interruption 3: temporary files are left: $(c_leftovers 1)"
  [ "$(c_branch 1)" = feat/i4 ] || fail "interruption 3: slot 1 is not on feat/i4"
  rep --status
  grep -qF "(no process recorded; free it with --abandon 1)" <<<"$out" || fail "interruption 3: status: $out"
  rep --abandon 1
  [ "$rc" = 0 ] && [[ "$out" == "Slot 1 is free (was feat/i4, a take that did not finish; "* ]] || fail "interruption 3: --abandon (exit $rc): $out / $err"
  git -C "$tmp/work" branch -D feat/i4 >/dev/null
  rm -f "$tmp/go"
}

# 4 killed without a chance to clean up: a dead claim, as in iteration 34
intr_case4() {
  local since size pid
  i_clean feat/i5
  write_cfg "[ { \"command\": \"$(i_pidgate)\" } ]"
  i_start i5 --take feat/i5 --slot 1
  waitfor 1 taking
  i_poll "the warm-up's pid file" i_sign_gatepid
  pid=$(bg_winpid "$i_p") # while the take lives: once it is reaped, /proc/<pid>/winpid is gone
  size=$(wc -c < "$tmp/i5.err" | tr -d ' ')
  i_sign KILL
  i_end i5
  [ "$(wc -c < "$tmp/i5.err" | tr -d ' ')" = "$size" ] || fail "interruption 4: the killed take wrote a line: $(cat "$tmp/i5.err")"
  i_gone "interruption 4" "$tmp/gate.pid"
  since=$(mget 1 since)
  taking_text 1 feat/i5 "$since" "$pid" > "$tmp/want.json"
  c_same "$tmp/want.json" "$(marker 1)" "interruption 4"
  rep --status
  grep -qF "taking: feat/i5 since $since (process $pid has ended; free it with --abandon 1)" <<<"$out" || fail "interruption 4: status: $out"
  [ "$(c_porc9 1)" = take-died ] || fail "interruption 4: porcelain field 9 is '$(c_porc9 1)'"
  rep --abandon 1
  [ "$rc" = 0 ] && [[ "$out" == "Slot 1 is free (was feat/i5, a take that did not finish; "* ]] || fail "interruption 4: --abandon (exit $rc): $out / $err"
  [ ! -e "$(marker 1)" ] || fail "interruption 4: the marker is still there after --abandon"
  [ -n "$(c_ref feat/i5)" ] || fail "interruption 4: the branch feat/i5 is gone"
  git -C "$tmp/work" branch -D feat/i5 >/dev/null
}

# the hold hook of cases 5 and 6
mkdir -p "$tmp/hooks"
cat > "$tmp/hooks/hold" <<EOT
echo \$\$ >> '$tmp/hold.pid'; if [ -r /proc/\$\$/winpid ]; then cat /proc/\$\$/winpid >> '$tmp/hold.winpid'; fi; i=0; while [ ! -e '$tmp/hold-go' ] && [ \$i -lt 300 ]; do i=\$((i+1)); sleep 0.1; done
EOT
printf '%s\n' '#!/bin/sh' "sh '$tmp/hooks/hold'" 'exec git upload-pack "$@"' > "$tmp/hooks/upload-pack-hold"
printf '%s\n' '#!/bin/sh' "sh '$tmp/hooks/hold'" > "$tmp/hooks/post-checkout"
chmod +x "$tmp/hooks/upload-pack-hold" "$tmp/hooks/post-checkout"

# 5 interrupted in the fetch: the slot is free
intr_case5() {
  local want
  i_clean feat/i6
  i_X=$(c_head 1)
  git -C "$tmp/work" config remote.origin.uploadpack "sh '$tmp/hooks/upload-pack-hold'"
  i_start i6 --take feat/i6 --slot 1 --skip-warmup
  i_poll "the hold hook" i_sign_holdpid
  i_sign INT
  : > "$tmp/hold-go"
  i_end i6
  want="git fetch interrupted (INT); slot 1 is free again"
  [ "$i_last" = "$want" ] || fail "interruption 5: the last line of standard error is [$i_last], wanted [$want]: $(cat "$tmp/i6.err")"
  [ "$i_rc" = 130 ] || fail "interruption 5: exit $i_rc, wanted 130"
  git -C "$tmp/work" config --unset remote.origin.uploadpack
  i_free 5 feat/i6 "$i_X"
  i_gone "interruption 5" "$tmp/hold.pid"
  if [ -f "$tmp/hold.winpid" ]; then i_gone "interruption 5" "$tmp/hold.winpid"; fi
}

# 6 interrupted in the switch: the slot is unswitched and the new branch gone
intr_case6() {
  local want
  i_clean feat/i7
  i_X=$(c_head 1)
  git -C "$tmp/work" config core.hooksPath "$tmp/hooks"
  i_start i7 --take feat/i7 --slot 1 --skip-warmup
  i_poll "the hold hook" i_sign_holdpid
  i_sign TERM
  : > "$tmp/hold-go"
  i_end i7
  want="git switch interrupted (TERM); slot 1 is free again"
  [ "$i_last" = "$want" ] || fail "interruption 6: the last line of standard error is [$i_last], wanted [$want]: $(cat "$tmp/i7.err")"
  [ "$i_rc" = 143 ] || fail "interruption 6: exit $i_rc, wanted 143"
  git -C "$tmp/work" config --unset core.hooksPath
  i_free 6 feat/i7 "$i_X"
  i_gone "interruption 6" "$tmp/hold.pid"
  if [ -f "$tmp/hold.winpid" ]; then i_gone "interruption 6" "$tmp/hold.winpid"; fi
}

# 7 interrupted at the publish: no claim and nothing left
intr_case7() {
  local sig code branch want
  for sig in INT TERM; do
    if [ "$sig" = INT ]; then code=130; branch=feat/i8; else code=143; branch=feat/i9; fi
    i_clean feat/i8 feat/i9
    rm -f "$tmp/claim-go"
    i_X=$(c_head 1)
    i_gate="$tmp/claim-go"
    i_start i8 --take "$branch" --slot 1 --skip-warmup
    i_gate=""
    i_poll "the claim's temporary file" i_sign_claimtmp
    [ ! -e "$(marker 1)" ] || fail "interruption 7: a marker exists before the publish: $(cat "$(marker 1)")"
    i_sign "$sig"
    i_end i8
    want="claim interrupted ($sig); no slot was claimed"
    [ "$i_last" = "$want" ] || fail "interruption 7 ($sig): the last line of standard error is [$i_last], wanted [$want]: $(cat "$tmp/i8.err")"
    [ "$i_rc" = "$code" ] || fail "interruption 7 ($sig): exit $i_rc, wanted $code"
    i_free 7 "$branch" "$i_X"
    if kill -0 -- "-$i_p" 2>/dev/null; then fail "interruption 7 ($sig): a process of the take's group is left"; fi
  done
}

intr_case1
intr_case2
if [ "$reader_ok" = 1 ]; then intr_case3; else r_skip; fi
intr_case4
intr_case5
intr_case6
intr_case7
i_clean
cp "$tmp/cfg-claim.json" "$CFG"
pubcfg

echo "== 13 a slot is freed once its branch is pushed, and a dirty slot is held"
# 13 (iteration 33, /fix all): the skill frees a bug's slot with --abandon once the bug's branch is on its open pull
# request, and holds a slot with uncommitted files. The slot scripts already do both, and this case pins it: takes run
# one after the other get different slots; --abandon frees a clean slot at once, keeps the local branch and the pushed
# commits, and asks gh for nothing; a freed slot is reused by the next take; --abandon refuses a slot with an untracked
# file and changes nothing; no gh call but the reap's merged query is made.
claim_reset
for b in feat/p1 feat/p2 feat/p3; do
  git -C "$tmp/work" branch -D "$b" >/dev/null 2>&1 || true
  git -C "$tmp/origin.git" update-ref -d "refs/heads/$b" >/dev/null 2>&1 || true
done
reset_gh
d1="$tmp/wt/slot-1"
# 1 two takes one after the other get slots 1 and 2; a third fails and changes no marker
rep --take feat/p1
[ "$rc" = 0 ] && grep -q 'Slot 1 is yours' <<<"$out" || fail "13.1: take feat/p1 did not get slot 1 (exit $rc): $out / $err"
rep --take feat/p2
[ "$rc" = 0 ] && grep -q 'Slot 2 is yours' <<<"$out" || fail "13.1: take feat/p2 did not get slot 2 (exit $rc): $out / $err"
cp "$(marker 1)" "$tmp/p13-m1.txt"; cp "$(marker 2)" "$tmp/p13-m2.txt"
rep --take feat/p3
[ "$rc" != 0 ] || fail "13.1: a third take with two slots should fail: $out"
grep -q 'all 2 slots are busy' <<<"$err" || fail "13.1: the third take did not say 'all 2 slots are busy': $err"
c_same "$tmp/p13-m1.txt" "$(marker 1)" "13.1 the third take"
c_same "$tmp/p13-m2.txt" "$(marker 2)" "13.1 the third take"
# 2 slot 1 commits one file and pushes; --abandon frees it, keeps the branch and the pushed tip, and asks gh for nothing
echo p1 > "$d1/p1.txt"
G "$d1" add -A
G "$d1" commit -qm "work on feat/p1"
git -C "$d1" push -q origin feat/p1 2>/dev/null
tip=$(git -C "$d1" rev-parse HEAD)
glog=$(cat "$tmp/gh.log")
rep --abandon 1
[ "$rc" = 0 ] || fail "13.2: --abandon 1 exited $rc: $out / $err"
[ "$out" = "Slot 1 is free (was feat/p1; the local branch is kept, delete it yourself if unwanted)." ] || fail "13.2: wrong --abandon output: $out"
[ "$(cat "$tmp/gh.log")" = "$glog" ] || fail "13.2: --abandon asked gh: $(cat "$tmp/gh.log")"
[ ! -f "$(marker 1)" ] || fail "13.2: the marker of slot 1 is still there"
[ "$(git -C "$tmp/work" rev-parse --verify -q refs/heads/feat/p1 || true)" = "$tip" ] || fail "13.2: the local branch feat/p1 is not the tip $tip"
[ "$(git -C "$tmp/origin.git" rev-parse --verify -q refs/heads/feat/p1 || true)" = "$tip" ] || fail "13.2: the origin branch feat/p1 is not the tip $tip"
[ -z "$(git -C "$d1" branch --show-current)" ] || fail "13.2: slot 1 is not detached: $(git -C "$d1" branch --show-current)"
# 3 the freed slot is reused
rep --take feat/p3
[ "$rc" = 0 ] && grep -q 'Slot 1 is yours' <<<"$out" || fail "13.3: take feat/p3 did not reuse slot 1 (exit $rc): $out / $err"
# 4 an untracked file holds the slot: --abandon refuses and changes nothing
echo x > "$d1/untracked.txt"
cp "$(marker 1)" "$tmp/p13-m1.txt"
glog=$(cat "$tmp/gh.log")
rep --abandon 1
[ "$rc" != 0 ] || fail "13.4: --abandon of a slot with an untracked file should fail: $out"
grep -qF 'slot 1 has uncommitted files:' <<<"$err" || fail "13.4: wrong refusal on standard error: $err"
c_same "$tmp/p13-m1.txt" "$(marker 1)" "13.4 the refused --abandon"
[ -f "$d1/untracked.txt" ] || fail "13.4: the untracked file is gone"
[ "$(git -C "$d1" branch --show-current)" = feat/p3 ] || fail "13.4: slot 1 is not on feat/p3 any more: $(git -C "$d1" branch --show-current)"
[ "$(cat "$tmp/gh.log")" = "$glog" ] || fail "13.4: the refused --abandon asked gh: $(cat "$tmp/gh.log")"
# 5 no gh call but the reap's merged query (the takes ask it for slots with a clean tree; it finds nothing)
other=$(grep -vxE 'pr list --state merged --head feat/p[0-9] --json number,headRefOid,createdAt,mergedAt,closingIssuesReferences' "$tmp/gh.log" || true)
[ -z "$other" ] || fail "13.5: gh was asked something but the reap's merged query: $other"
# clean up: every slot free, the local and the remote branches gone, the fake gh as it was
rm -f "$d1/untracked.txt"
bash "$S" --abandon 1 >/dev/null || fail "13.5: clean-up: --abandon 1 failed"
bash "$S" --abandon 2 >/dev/null || fail "13.5: clean-up: --abandon 2 failed"
for b in feat/p1 feat/p2 feat/p3; do
  git -C "$tmp/work" branch -D "$b" >/dev/null 2>&1 || true
  git -C "$tmp/origin.git" update-ref -d "refs/heads/$b" >/dev/null 2>&1 || true
done
rm -f "$tmp/p13-m1.txt" "$tmp/p13-m2.txt"
claim_reset

echo "== the record (iteration 41)"
# The take, every report and every freeing append one line to <root>/.slots/ledger.tsv (eleven tab-separated fields:
# kind, UTC stamp, slot, branch, name, skill, role, pr, from, to, issues); scripts/stages.sh prints the table from it.
# The clock is the file NIGHTMILL_CLOCK_FILE (test only): seconds since 1970, UTC; T0 = 2026-11-07T08:00:00Z = 1794038400.
# The warm-up of the test config copies <tmp>/warm-clock over the clock, so that a take lasts as long as the test says.
reset_gh; claim_reset
RL="$S1/ledger.tsv"
RT0=1794038400
RC="$tmp/clock"; RW="$tmp/warm-clock"
export NIGHTMILL_CLOCK_FILE="$RC"
rm -f "$RL"
write_cfg "[ { \"command\": \"cat '$RW' > '$RC'\" } ]"
rclock() { echo $((RT0 + $1)) > "$RC"; } # rclock <seconds after T0>
rtake() { # rtake <start> <finish> <take arguments...>: a take that starts at T0+start and ends at T0+finish
  local s=$1 f=$2; shift 2
  rclock "$s"; echo $((RT0 + f)) > "$RW"
  bash "$S" "$@" >"$tmp/rtake.out" 2>"$tmp/rtake.err" || fail "record: the take '$*' failed: $(cat "$tmp/rtake.out" "$tmp/rtake.err")"
}
rlines() { if [ -f "$RL" ]; then wc -l < "$RL" | tr -d ' '; else echo 0; fi; }
rline() { sed -n "$1p" "$RL"; } # rline <n>: line n of the record
rmerged() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$tmp/fix/merged.txt"; } # branch number commit createdAt mergedAt issues
rstages() { ( cd "$tmp/work" && bash "$here/scripts/stages.sh" "$@" 2>&1 ); }
rrow() { printf '  %-20s %4s %8s %6s\n' "$@"; }

# 1 a take appends one take line: from the claim to the finish of the take (the warm-up moved the clock by 30 s)
rtake 0 30 --take feat/st1 --slot 1
[ "$(rlines)" = 1 ] || fail "record: a take wrote $(rlines) lines: $(cat "$RL")"
[ "$(rline 1)" = "take${T}2026-11-07T08:00:30Z${T}1${T}feat/st1${T}take${T}${T}${T}${T}2026-11-07T08:00:00Z${T}2026-11-07T08:00:30Z${T}" ] || fail "record: the take line: $(rline 1)"

# 2 every report appends one step line with its stamp; the marker keeps the seven keys of iteration 23
rclock 35; rep --report slot-taken --slot 1 --skill next --role session --issue 41
[ "$rc" = 0 ] && [ -z "$out$err" ] || fail "record: report 1: exit $rc: $out / $err"
rclock 100; rep --report implement --slot 1 --skill next --role implementer --issue 41
[ "$rc" = 0 ] && [ -z "$out$err" ] || fail "record: report 2: exit $rc: $out / $err"
[ "$(rlines)" = 3 ] || fail "record: two reports gave $(rlines) lines in all: $(cat "$RL")"
[ "$(rline 2)" = "step${T}2026-11-07T08:00:35Z${T}1${T}feat/st1${T}slot-taken${T}next${T}session${T}${T}${T}${T}41" ] || fail "record: the step line of the first report: $(rline 2)"
[ "$(rline 3)" = "step${T}2026-11-07T08:01:40Z${T}1${T}feat/st1${T}implement${T}next${T}implementer${T}${T}${T}${T}41" ] || fail "record: the step line of the second report: $(rline 3)"
[ "$(grep -o '"[a-z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":"skill":"role":"step":"reported":' ] || fail "record: marker keys: $(mtext 1)"
[ "$(mget 1 step)/$(mget 1 skill)/$(mget 1 role)/$(mget 1 branch)" = "implement/next/implementer/feat/st1" ] || fail "record: the marker is read by key: $(mtext 1)"

# 3 a refused report appends nothing
rep --report check --slot 2 --skill next --role implementer
[ "$rc" = 1 ] && [ "$err" = "slot 2 is not in use" ] || fail "record: the refused report: exit $rc: $err"
rep --report "bad name" --slot 1 --skill next --role implementer
[ "$rc" = 1 ] || fail "record: a report with a bad step name: exit $rc"
[ "$(rlines)" = 3 ] || fail "record: a refused report appended a line: $(cat "$RL")"

# 4 --release with a merged PR appends the free line with the PR's times and issue; the branch is gone, the table is not
reset_gh; rmerged feat/st1 7 "$(git -C "$tmp/wt/slot-1" rev-parse HEAD)" 2026-11-07T08:02:40Z 2026-11-07T08:06:40Z 41
rclock 500
out=$(bash "$S" --release 1 2>/dev/null | tail -n 1)
[ "$out" = "Slot 1 is free (was feat/st1, PR #7)." ] || fail "record: release: wrong output: $out"
[ ! -f "$(marker 1)" ] || fail "record: release left the marker"
if git -C "$tmp/work" show-ref --verify --quiet refs/heads/feat/st1; then fail "record: release left the branch"; fi
[ "$(rlines)" = 4 ] || fail "record: the release wrote $(rlines) lines in all: $(cat "$RL")"
[ "$(rline 4)" = "free${T}2026-11-07T08:08:20Z${T}1${T}feat/st1${T}released${T}${T}${T}7${T}2026-11-07T08:02:40Z${T}2026-11-07T08:06:40Z${T}41" ] || fail "record: the free line of the release: $(rline 4)"
want=$(
  echo "#41  feat/st1  slot 1  merged 2026-11-07T08:06:40Z"
  rrow stage runs time share
  rrow take 1 30s 8%
  rrow not-reported 1 5s 1%
  rrow slot-taken 1 1m05s 16%
  rrow implement 1 1m00s 15%
  rrow ci-and-merge 1 4m00s 60%
  rrow total "" 6m40s 100%
)
got=$(rstages --issue 41)
[ "$got" = "$want" ] || fail "record: stages --issue 41 after the release; got: [$got] wanted: [$want]"
# a report after the slot is freed appends nothing and does not bring the marker back
rep --report check --slot 1 --skill next --role implementer
[ "$rc" = 1 ] && [ "$err" = "slot 1 is not in use" ] && [ ! -e "$(marker 1)" ] || fail "record: a report after the release: exit $rc: $err"
[ "$(rlines)" = 4 ] || fail "record: a report after the release appended a line: $(cat "$RL")"

# 5 --abandon of a finished take appends a take line and a free line with empty PR fields
reset_gh
rtake 1000 1020 --take feat/st2 --slot 1
rclock 1100
bash "$S" --abandon 1 >/dev/null 2>&1 || fail "record: --abandon failed"
[ "$(rlines)" = 6 ] || fail "record: a take and an abandon gave $(rlines) lines in all: $(cat "$RL")"
[ "$(rline 5)" = "take${T}2026-11-07T08:17:00Z${T}1${T}feat/st2${T}take${T}${T}${T}${T}2026-11-07T08:16:40Z${T}2026-11-07T08:17:00Z${T}" ] || fail "record: the take line before the abandon: $(rline 5)"
[ "$(rline 6)" = "free${T}2026-11-07T08:18:20Z${T}1${T}feat/st2${T}abandoned${T}${T}${T}${T}${T}${T}" ] || fail "record: the free line of the abandon: $(rline 6)"
git -C "$tmp/work" branch -D feat/st2 >/dev/null

# 6 a take, a merged PR and a second take: the reap appends a free line with the name reaped
rtake 2000 2020 --take feat/st3 --slot 1
rmerged feat/st3 9 "$(git -C "$tmp/wt/slot-1" rev-parse refs/heads/feat/st3)" 2026-11-07T08:35:00Z 2026-11-07T08:40:00Z 55
rtake 3000 3030 --take feat/st4
[ "$(rlines)" = 9 ] || fail "record: take, reap and take gave $(rlines) lines in all: $(cat "$RL")"
[ "$(rline 8)" = "free${T}2026-11-07T08:50:00Z${T}1${T}feat/st3${T}reaped${T}${T}${T}9${T}2026-11-07T08:35:00Z${T}2026-11-07T08:40:00Z${T}55" ] || fail "record: the free line of the reap: $(rline 8)"
[ "$(rline 9)" = "take${T}2026-11-07T08:50:30Z${T}1${T}feat/st4${T}take${T}${T}${T}${T}2026-11-07T08:50:00Z${T}2026-11-07T08:50:30Z${T}" ] || fail "record: the take line after the reap: $(rline 9)"
reset_gh
rclock 3100
bash "$S" --abandon 1 >/dev/null 2>&1 || fail "record: --abandon of the second take failed"
git -C "$tmp/work" branch -D feat/st3 feat/st4 >/dev/null 2>&1 || true
[ "$(rlines)" = 10 ] || fail "record: the abandon of the second take gave $(rlines) lines in all"

# 7 a dead claim freed with --abandon appends nothing, because that take wrote no line
dead=$(dead_pid)
taking_text 1 feat/st6 2026-11-05T09:00:00 "$dead" > "$(marker 1)"
rep --abandon 1
[ "$rc" = 0 ] && grep -q 'a take that did not finish' <<<"$out" || fail "record: --abandon of a dead claim: exit $rc: $out / $err"
[ "$(rlines)" = 10 ] || fail "record: the abandon of a dead claim appended a line: $(tail -n 1 "$RL")"

# 8 a record that cannot be written changes nothing else: one note on standard error, after the retries
cp "$RL" "$tmp/ledger.saved"
rm -f "$RL"; mkdir "$RL"
json_marker 1 feat/st5 2026-11-05T09:00:00 > "$(marker 1)"
rep --report check --slot 1 --skill next --role implementer
[ "$rc" = 0 ] || fail "record: a report with an unwritable record exited $rc: $err"
[ "$(mget 1 step)/$(mget 1 skill)/$(mget 1 role)" = "check/next/implementer" ] || fail "record: the marker was not updated: $(mtext 1)"
[ -z "$out" ] || fail "record: a report with an unwritable record printed $out"
[ "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" = 1 ] && [[ "$err" == "slot: the record was not written ("*")" ]] || fail "record: the note about the unwritable record: [$err]"
rmdir "$RL"; cp "$tmp/ledger.saved" "$RL"
rm -f "$(marker 1)"

# 9 an unusable clock file gives one note and a stamp from the system clock
json_marker 1 feat/st7 2026-11-05T09:00:00 > "$(marker 1)"
note='ledger: NIGHTMILL_CLOCK_FILE is not usable; using the system clock'
for bad in missing text; do
  if [ "$bad" = text ]; then echo "later" > "$tmp/badclock"; else rm -f "$tmp/badclock"; fi
  n0=$(rlines)
  NIGHTMILL_CLOCK_FILE="$tmp/badclock" rep --report check --slot 1 --skill next --role implementer
  [ "$rc" = 0 ] || fail "record: unusable clock ($bad): exit $rc: $err"
  grep -qxF "$note" <<<"$err" || fail "record: unusable clock ($bad): no note: [$err]"
  [ "$(rlines)" = $((n0 + 1)) ] || fail "record: unusable clock ($bad): the report wrote $(( $(rlines) - n0 )) lines"
  stamp=$(tail -n 1 "$RL" | cut -f2)
  [[ "$stamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail "record: unusable clock ($bad): the stamp is not UTC YYYY-MM-DDTHH:MM:SSZ: $stamp"
  d=$(( $(date -u +%s) - $(date -u -d "$stamp" +%s) )); if [ "$d" -lt 0 ]; then d=$((-d)); fi
  [ "$d" -le 300 ] || fail "record: unusable clock ($bad): the stamp $stamp is $d s from the system clock"
done
rm -f "$(marker 1)"

# 10 every line has exactly eleven tab-separated fields
bad=$(awk -F '\t' 'NF != 11 { print NR ": " $0 }' "$RL")
[ -z "$bad" ] || fail "record: lines without eleven fields: $bad"
[ -s "$RL" ] || fail "record: the record is empty"
if grep -q $'\r' "$RL"; then fail "record: the record has carriage returns"; fi
# the record is no marker: the slot status does not see it
[ "$(bash "$S" --status --porcelain)" = "$(printf '1\tfree\n2\tfree')" ] || fail "record: the status changed with a record: $(bash "$S" --status --porcelain)"

echo "== a report records the criterion, the round and the issue (iteration 143)"
# fields 8 (criterion), 9 (round) and 11 (issue) of the step line; a bad, missing or repeated flag never fails the report
nu() { printf 'report: %s is not usable; recorded without it' "$1"; }
tw() { printf 'report: %s is given twice; the first one counts' "$1"; }
NL143=$'\n'
plain_marker() { json_marker 1 feat/ev 2026-11-05T09:00:00 > "$(marker 1)"; }
pair_marker() { json_marker 1 feat/ev 2026-11-05T09:00:00 203 story > "$(marker 1)"; }
new_fields() { tail -n 1 "$RL" | awk -F '\t' '{ print $8 "|" $9 "|" $10 "|" $11 }'; }
# evr <label> <fields 8|9|10|11> <standard error> <the further arguments of the report>...
evr() {
  local label=$1 want=$2 werr=$3 n0; shift 3
  n0=$(rlines)
  rep --report check --slot 1 --skill next --role implementer "$@"
  [ "$rc" = 0 ] || fail "report $label: exit $rc: $err"
  [ -z "$out" ] || fail "report $label: printed $out"
  [ "$err" = "$werr" ] || fail "report $label: standard error is [$err], expected [$werr]"
  [ "$(rlines)" = $((n0 + 1)) ] || fail "report $label: not one record line more"
  [ "$(tail -n 1 "$RL" | awk -F '\t' '{ print NF }')" = 11 ] || fail "report $label: not eleven fields: $(tail -n 1 "$RL")"
  [ "$(new_fields)" = "$want" ] || fail "report $label: fields 8 to 11 are [$(new_fields)], expected [$want]"
}
rclock 4000
plain_marker
evr "with all three flags" "2|1||77" "" --issue 77 --criterion 2 --round 1
[ "$(grep -o '"[a-zA-Z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":"skill":"role":"step":"reported":' ] || fail "a report with the flags changed the marker's keys: $(mtext 1)"
n0=$(rlines)
rep --round 0 --criterion 1,2,3 --issue 5 --report check --slot 1 --skill next --role implementer
[ "$rc" = 0 ] && [ -z "$out$err" ] && [ "$(rlines)" = $((n0 + 1)) ] && [ "$(new_fields)" = "1,2,3|0||5" ] || fail "report: the flags before --report: exit $rc: $err: $(tail -n 1 "$RL")"
evr "without the flags, no issue in the marker" "|||" ""
pair_marker
evr "without --issue, the marker's issue" "|||203" ""
evr "a criterion, the marker's issue" "2|||203" "" --criterion 2
evr "with --issue over the marker's" "|||77" "" --issue 77
[ "$(mget 1 issue)/$(mget 1 issueKind)" = 203/story ] || fail "a report's --issue was written to the marker: $(mtext 1)"
[ "$(grep -o '"[a-zA-Z]*":' "$(marker 1)" | tr -d '\n')" = '"slot":"branch":"since":"issue":"issueKind":"skill":"role":"step":"reported":' ] || fail "report with flags: marker keys: $(mtext 1)"
for v in check-1 check-12 99; do evr "round $v" "|$v||203" "" --round "$v"; done
long40c=1000,1000,1000,1000,1000,1000,1000,100,1
evr "a criterion list of 40 characters" "$long40c|||203" "" --criterion "$long40c"
for v in "" 0 01 1,,2 ,1 "1," 12345 a "1 2" -1 1000,1000,1000,1000,1000,1000,1000,100,10; do
  evr "criterion '$v'" "|||203" "$(nu --criterion)" --criterion "$v"
done
for v in "" 100 check- check-100 x -1 check1 1,2; do evr "round '$v'" "|||203" "$(nu --round)" --round "$v"; done
for v in "" 0 01 x -1; do evr "issue '$v' is empty, not the marker's" "|||" "$(nu --issue)" --issue "$v"; done
evr "--criterion as the last word" "|||203" "$(nu --criterion)" --criterion
evr "--round as the last word" "|||203" "$(nu --round)" --round
evr "--issue as the last word" "|||" "$(nu --issue)" --issue
evr "--criterion before another flag" "|1||203" "$(nu --criterion)" --criterion --round 1
evr "--round before another flag" "2|||203" "$(nu --round)" --round --criterion 2
evr "--issue before another flag" "2|||" "$(nu --issue)" --issue --criterion 2
evr "--criterion twice" "1|||203" "$(tw --criterion)" --criterion 1 --criterion 2
evr "--round three times" "|1||203" "$(tw --round)" --round 1 --round 2 --round 3
evr "--issue twice" "|||5" "$(tw --issue)" --issue 5 --issue 6
evr "a first --round without a value counts" "|||203" "$(nu --round)$NL143$(tw --round)" --round --round 2
evr "the order of the notes" "|||" "$(nu --issue)$NL143$(tw --issue)$NL143$(nu --criterion)$NL143$(tw --criterion)$NL143$(nu --round)$NL143$(tw --round)" \
  --round x --criterion x --issue x --round 1 --criterion 1 --issue 1
# a refused report prints only its refusal
n0=$(rlines)
rep --report check --slot 2 --skill next --role implementer --round x --criterion 1 --criterion 2
[ "$rc" = 1 ] && [ "$err" = "slot 2 is not in use" ] && [ -z "$out" ] || fail "a refused report with a bad flag: exit $rc: [$err]"
rep --report "bad name" --slot 1 --skill next --role implementer --criterion x
[ "$rc" = 1 ] && [ "$err" = 'report: the step must be 1 to 40 letters, digits or -, got "bad name"' ] || fail "a refused step name with a bad criterion: exit $rc: [$err]"
# --kind with a report, and --criterion or --round without one, are refused
for args in "--report check --slot 1 --skill next --role implementer --criterion 1 --kind story" "--status --criterion 1" "--slot 1 --round 1"; do
  # shellcheck disable=SC2086
  rep $args
  [ "$rc" = 1 ] && [[ "$err" == "usage: "* ]] || fail "refusal ($args): exit $rc: [$err]"
done
[ "$(rlines)" = "$n0" ] || fail "a refused report appended a record line: $(tail -n 1 "$RL")"
# a record that cannot be written: the report still exits 0, also with a bad flag
cp "$RL" "$tmp/ledger.saved"
rm -f "$RL"; mkdir "$RL"
rep --report check --slot 1 --skill next --role implementer --criterion 2 --round x
[ "$rc" = 0 ] && [ -z "$out" ] || fail "a report with the flags and an unwritable record: exit $rc: $out / $err"
grep -q '^slot: the record was not written (' <<<"$err" || fail "unwritable record with the flags: no record note: [$err]"
grep -qxF "$(nu --round)" <<<"$err" || fail "unwritable record with the flags: no note about --round: [$err]"
rmdir "$RL"; cp "$tmp/ledger.saved" "$RL"
rm -f "$(marker 1)"
unset NIGHTMILL_CLOCK_FILE
claim_reset

echo "== slot numbers take only digits (bug 128)"
# --slot, --release and --abandon accept only digits and normalise them (02 is slot 2); anything else prints the
# usage line, exits 1 and changes nothing
reset_gh
rep --take feat/n1 --slot 02
[ "$rc" = 0 ] && grep -q "Slot 2 is yours" <<<"$out" || fail "number: --take --slot 02: exit $rc: $out / $err"
[ ! -e "$tmp/wt/slot-02" ] && [ ! -e "$tmp/wt/.slots/slot-02.json" ] || fail "number: --take --slot 02 made slot-02"
grep -q '"slot": 2,' "$(marker 2)" || fail "number: the marker of --slot 02: $(mtext 2)"
rep --abandon 02
[ "$rc" = 0 ] && [ ! -f "$(marker 2)" ] || fail "number: --abandon 02: exit $rc: $out / $err"
reset_gh; bash "$S" --take feat/n2 --slot 2 >/dev/null 2>&1
echo n2 > "$tmp/wt/slot-2/number-n2.txt"; G "$tmp/wt/slot-2" add -A; G "$tmp/wt/slot-2" commit -qm "work on feat/n2"
git -C "$tmp/wt/slot-2" push -q origin feat/n2 2>/dev/null; merged feat/n2 28 "$(git -C "$tmp/wt/slot-2" rev-parse HEAD)"
rep --release 02
[ "$rc" = 0 ] && grep -q "Slot 2 is free (was feat/n2, PR #28)." <<<"$out" || fail "number: --release 02: exit $rc: $out / $err"
[ ! -f "$(marker 2)" ] || fail "number: --release 02 left the marker"
reset_gh; bash "$S" --take feat/n3 --slot 2 >/dev/null 2>&1
mlist() { ls "$tmp/wt/.slots" | { grep -v '^ledger' || true; } | tr '\n' ' '; }
before=$(mlist); m2=$(mtext 2)
for v in 1x -1 ""; do
  for args in "--take feat/n4 --slot" "--release" "--abandon"; do
    # shellcheck disable=SC2086
    rep $args "$v"
    [ "$rc" = 1 ] || fail "number: $args '$v': exit $rc"
    [[ "$err" == "usage: "* ]] || fail "number: $args '$v': no usage line: $err"
    [ -z "$out" ] || fail "number: $args '$v': printed $out"
    [ "$(mlist)" = "$before" ] && [ "$(mtext 2)" = "$m2" ] || fail "number: $args '$v' changed the markers: $(mlist)"
  done
done
[ ! -e "$tmp/wt/slot-1x" ] || fail "number: a slot directory was made for 1x"
bash "$S" --abandon 2 >/dev/null
git -C "$tmp/work" branch -D feat/n1 feat/n3 >/dev/null 2>&1 || true

echo "== a broken slot directory is reported and refused (bug 129)"
# A slot directory that is no git worktree (here: slot 2 and slot 3 replaced by plain directories) is reported as
# broken by --status, which lists every slot and exits 0, and refused with a message that says so by --release,
# --abandon and --take; nothing is fetched, queried, switched or removed.
reset_gh
bash "$S" --take feat/b1 --slot 1 >/dev/null 2>&1
bash "$S" --take feat/b2 --slot 2 >/dev/null 2>&1
merged feat/b2 41 "$(git -C "$tmp/work" rev-parse origin/main)"
for n in 2 3; do
  rm -rf "$tmp/wt/slot-$n"; mkdir "$tmp/wt/slot-$n"; echo keep > "$tmp/wt/slot-$n/keep.txt"
done
broken_re='broken|not a git worktree'

# --status reports slot 2 as broken and goes on to slot 3
set +e; out=$(WORKER_SLOTS=3 bash "$S" --status 2>"$tmp/err.txt"); rc=$?; set -e
err=$(cat "$tmp/err.txt")
[ "$rc" = 0 ] || fail "broken: --status exit $rc, not 0: $out / $err"
grep -q '^slot 1 .*busy: feat/b1' <<<"$out" || fail "broken: --status lost slot 1: $out"
line2=$(grep -E '^slot 2 ' <<<"$out" || true)
grep -qE "$broken_re" <<<"$line2" || fail "broken: --status does not report slot 2 as broken: $out / $err"
line3=$(grep -E '^slot 3 ' <<<"$out" || true)
grep -qE "$broken_re" <<<"$line3" || fail "broken: --status stopped before slot 3 or does not report it as broken: $out / $err"

# --release refuses before it fetches or asks gh
reset_gh; merged feat/b2 41 "$(git -C "$tmp/work" rev-parse origin/main)"
rep --release 2
[ "$rc" = 1 ] || fail "broken: --release exit $rc, not 1: $out / $err"
grep -qiE "slot 2.*($broken_re)|($broken_re).*slot 2" <<<"$err" || fail "broken: --release gave no clear message: $err"
[ ! -s "$tmp/gh.log" ] || fail "broken: --release asked gh before refusing: $(cat "$tmp/gh.log")"
[ -f "$(marker 2)" ] || fail "broken: --release removed the marker"
[ -f "$tmp/wt/slot-2/keep.txt" ] || fail "broken: --release touched the directory"

# --abandon refuses, the marker stays
rep --abandon 2
[ "$rc" = 1 ] || fail "broken: --abandon exit $rc, not 1: $out / $err"
grep -qiE "slot 2.*($broken_re)|($broken_re).*slot 2" <<<"$err" || fail "broken: --abandon gave no clear message: $err"
[ -f "$(marker 2)" ] || fail "broken: --abandon removed the marker"
[ -f "$tmp/wt/slot-2/keep.txt" ] || fail "broken: --abandon touched the directory"

# --take refuses with the message, not with a failed switch, and leaves the slot free
WORKER_SLOTS=3 rep --take feat/b3 --slot 3
[ "$rc" = 1 ] || fail "broken: --take exit $rc, not 1: $out / $err"
grep -qiE "slot 3.*($broken_re)|($broken_re).*slot 3" <<<"$err" || fail "broken: --take gave no clear message: $err"
if grep -q 'failed (exit' <<<"$err"; then fail "broken: --take failed at a git step instead of refusing: $err"; fi
[ ! -e "$(marker 3)" ] || fail "broken: --take left a marker for slot 3"
[ -f "$tmp/wt/slot-3/keep.txt" ] || fail "broken: --take touched the directory"
if git -C "$tmp/work" show-ref --verify --quiet refs/heads/feat/b3; then fail "broken: --take made the branch"; fi

bash "$S" --abandon 1 >/dev/null 2>&1 || true
rm -f "$(marker 2)"; rm -rf "$tmp/wt/slot-2" "$tmp/wt/slot-3"
git -C "$tmp/work" worktree prune
git -C "$tmp/work" branch -D feat/b1 feat/b2 >/dev/null 2>&1 || true
reset_gh

echo "== the config comes from the base branch (iteration 48)"
# mkbase <name> <baseBranch> <warm-up command> [<extra JSON after git>]: a repository $tmp/<name>/work with a bare
# origin, the config committed and pushed to main, origin/HEAD set to main; the slot root is $tmp/<name>/wt
cfgtext() { # cfgtext <baseBranch> <warm-up command> <invariant text>
  cat <<CFGEOF
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "verification": { "check": "true" },
  "invariants": [ "$3" ],
  "git": { "baseBranch": "$1" },
  "worktrees": {
    "root": "../wt",
    "slots": 2,
    "warmup": [ { "dir": "client", "command": "$2", "lockfile": "client/lock.txt" } ]
  }
}
CFGEOF
}
mkbase() {
  local d="$tmp/$1"
  mkdir -p "$d"
  git init -q --bare "$d/origin.git"
  git init -q -b main "$d/work"
  mkdir -p "$d/work/.claude" "$d/work/client"
  cfgtext "$2" "$3" "${4:-plain}" > "$d/work/.claude/nightmill.json"
  echo v1 > "$d/work/client/lock.txt"
  git -C "$d/work" config core.autocrlf false
  git -C "$d/work" add -A
  git -C "$d/work" -c user.name=t -c user.email=t@example.invalid commit -qm init
  git -C "$d/work" remote add origin "$d/origin.git"
  git -C "$d/work" push -q origin main
  git -C "$d/work" remote set-head origin main
}
# in_repo <name> <arguments>: slot.sh from that repository's main checkout; leaves $rc, $out and $err
in_repo() {
  local n=$1; shift
  set +e
  out=$(cd "$tmp/$n/work" && bash "$S" "$@" 2>"$tmp/in_repo.err")
  rc=$?
  set -e
  err=$(tr -d '\r' < "$tmp/in_repo.err")
}

echo "-- the warm-up comes from the base, not from the working tree"
mkbase cb1 main "echo warm > warmed.txt"
cfgtext main "echo evil > evil.txt" plain > "$tmp/cb1/work/.claude/nightmill.json"
in_repo cb1 --take feat/a
[ "$rc" = 0 ] || fail "base config: the take exited $rc: $out / $err"
[ -f "$tmp/cb1/wt/slot-1/client/warmed.txt" ] || fail "base config: the warm-up of the pushed config did not run"
[ -z "$(find "$tmp/cb1/wt" -name evil.txt 2>/dev/null)" ] || fail "base config: the warm-up of the uncommitted working-tree config ran"

echo "-- the base branch hop: git.baseBranch of origin/HEAD names the branch whose config is read"
mkbase cb2 trunk "echo warm > warmed.txt"
git -C "$tmp/cb2/work" switch -q -c trunk
cfgtext trunk "echo hop > trunk.txt" plain > "$tmp/cb2/work/.claude/nightmill.json"
git -C "$tmp/cb2/work" -c user.name=t -c user.email=t@example.invalid commit -qam "trunk config"
git -C "$tmp/cb2/work" push -q origin trunk
git -C "$tmp/cb2/work" switch -q main
in_repo cb2 --take feat/a
[ "$rc" = 0 ] || fail "base hop: the take exited $rc: $out / $err"
[ -f "$tmp/cb2/wt/slot-1/client/trunk.txt" ] || fail "base hop: the warm-up of origin/trunk did not run"
[ ! -f "$tmp/cb2/wt/slot-1/client/warmed.txt" ] || fail "base hop: the warm-up of origin/HEAD's config ran"
bash "$S" --abandon 1 >/dev/null 2>&1 || true
mkbase cb2b nope "echo warm > warmed.txt"
in_repo cb2b --take feat/a
[ "$rc" = 1 ] || fail "base hop: a base branch with no config: exit $rc, not 1: $out / $err"
case "$err" in *"origin/nope has no .claude/nightmill.json (git.baseBranch of the configuration on origin/HEAD)"*) ;; *) fail "base hop: wrong stop line: $err" ;; esac

echo "-- no origin/HEAD stops with the set-head line"
mkbase cb3 main "echo warm > warmed.txt"
git -C "$tmp/cb3/work" remote set-head origin --delete >/dev/null
in_repo cb3 --status
[ "$rc" = 1 ] || fail "no origin/HEAD: --status exit $rc, not 1: $out / $err"
case "$err" in *"origin/HEAD is not set, so the base branch's configuration cannot be found; run git remote set-head origin --auto once"*) ;; *) fail "no origin/HEAD: wrong line: $err" ;; esac

echo "-- offline: no remote branch, the working-tree file is read"
mkdir -p "$tmp/cb4/work/.claude"
git init -q -b main "$tmp/cb4/work"
cfgtext main "echo warm > warmed.txt" plain > "$tmp/cb4/work/.claude/nightmill.json"
in_repo cb4 --status
[ "$rc" = 0 ] || fail "offline: --status exit $rc: $out / $err"
case "$err" in *"nightmill: no branch of origin is known; the configuration is read from the working tree."*) ;; *) fail "offline: wrong line: $err" ;; esac
case "$out" in "slots = 2"*) ;; *) fail "offline: the working-tree config was not used: $out" ;; esac

echo "-- no file on the base: the working-tree file, with the line"
mkbase cb5 main "echo warm > warmed.txt"
git -C "$tmp/cb5/work" rm -q --cached .claude/nightmill.json
git -C "$tmp/cb5/work" -c user.name=t -c user.email=t@example.invalid commit -qm "no config"
git -C "$tmp/cb5/work" push -q origin main
in_repo cb5 --status
[ "$rc" = 0 ] || fail "no file on the base: --status exit $rc: $out / $err"
case "$err" in *"nightmill: origin/HEAD has no .claude/nightmill.json; the configuration is read from the working tree."*) ;; *) fail "no file on the base: wrong line: $err" ;; esac
case "$out" in "slots = 2"*) ;; *) fail "no file on the base: the working-tree config was not used: $out" ;; esac

echo "-- a base config with a non-ASCII value works"
mkbase cb6 main "echo warm > warmed.txt" "Generic $(printf '\342\200\224') no private words"
in_repo cb6 --status
[ "$rc" = 0 ] || fail "UTF-8: --status exit $rc: $out / $err"
case "$out" in "slots = 2"*) ;; *) fail "UTF-8: unexpected status: $out" ;; esac

echo "== worktrees.slots in the configuration is digits (bug 136)"
# 2.0, 1e0 and 2.5 are not a count: slot.sh stops with a line that names worktrees.slots, exits 1 (not 0 with an
# arithmetic error and an empty porcelain list) and takes no slot
n=0
for v in 2.0 1e0 2.5; do
  n=$((n + 1)); name="cn136$n"
  mkbase "$name" main "echo warm > warmed.txt"
  sed "s/\"slots\": 2,/\"slots\": $v,/" "$tmp/$name/work/.claude/nightmill.json" > "$tmp/$name.json"
  grep -q "\"slots\": $v," "$tmp/$name.json" || fail "slots $v: fixture: the slot count was not replaced"
  cp "$tmp/$name.json" "$tmp/$name/work/.claude/nightmill.json"
  git -C "$tmp/$name/work" -c user.name=t -c user.email=t@example.invalid commit -qam "slots $v"
  git -C "$tmp/$name/work" push -q origin main
  for args in "--status" "--status --porcelain" "--take feat/a"; do
    # shellcheck disable=SC2086
    in_repo "$name" $args
    [ "$rc" = 1 ] || fail "slots $v: $args: exit $rc, not 1: $out / $err"
    case "$err" in *"worktrees.slots"*) ;; *) fail "slots $v: $args: the line does not name worktrees.slots: $err" ;; esac
    case "$out$err" in *"syntax error"*|*"arithmetic"*) fail "slots $v: $args: an arithmetic error: $out / $err" ;; esac
    case "$out$err" in *"slots are busy"*) fail "slots $v: $args: reported busy slots: $out / $err" ;; esac
  done
  [ ! -e "$tmp/$name/wt/slot-1" ] && [ ! -e "$tmp/$name/wt/.slots/slot-1.json" ] || fail "slots $v: the take made a slot"
done
# a count in digits still works
mkbase cn1364 main "echo warm > warmed.txt"
sed 's/"slots": 2,/"slots": 3,/' "$tmp/cn1364/work/.claude/nightmill.json" > "$tmp/cn1364.json"
cp "$tmp/cn1364.json" "$tmp/cn1364/work/.claude/nightmill.json"
git -C "$tmp/cn1364/work" -c user.name=t -c user.email=t@example.invalid commit -qam "slots 3"
git -C "$tmp/cn1364/work" push -q origin main
in_repo cn1364 --status
[ "$rc" = 0 ] || fail "slots 3: --status exit $rc: $out / $err"
case "$out" in "slots = 3"*) ;; *) fail "slots 3: unexpected status: $out" ;; esac

echo "== twins (#329): --release frees the slot when the branch cannot be deleted"
mkbase tw1 main "echo warm > warmed.txt"
in_repo tw1 --take feat/rd --slot 1
[ "$rc" = 0 ] || fail "twins release: the take exited $rc: $out / $err"
d1="$tmp/tw1/wt/slot-1"
echo rd > "$d1/work.txt"
G "$d1" add -A
G "$d1" commit -qm "work on feat/rd"
git -C "$d1" push -q origin feat/rd 2>/dev/null
tip=$(git -C "$d1" rev-parse HEAD)
reset_gh; merged feat/rd 77 "$tip"
git -C "$tmp/tw1/work" worktree add -q --force "$tmp/tw1/other" feat/rd
in_repo tw1 --release 1
[ "$rc" = 0 ] || fail "twins release: --release exited $rc, not 0: $out / $err"
[ "$(printf '%s\n' "$out" | tail -n 1)" = "Slot 1 is free (was feat/rd, PR #77)." ] || fail "twins release: the last line of standard output: $out"
case "$err" in *"cannot delete branch 'feat/rd'"*) ;; *) fail "twins release: git's own error is not on standard error: $err" ;; esac
[ ! -f "$tmp/tw1/wt/.slots/slot-1.json" ] || fail "twins release: the marker is still there"
git -C "$tmp/tw1/work" show-ref --verify --quiet refs/heads/feat/rd || fail "twins release: the branch was deleted although it is in use"
[ -z "$(git -C "$d1" branch --show-current)" ] || fail "twins release: the slot is not detached"
[ "$(git -C "$d1" rev-parse HEAD)" = "$(git -C "$tmp/tw1/work" rev-parse origin/main)" ] || fail "twins release: the slot is not at origin/main"
last=$(tail -n 1 "$tmp/tw1/wt/.slots/ledger.tsv")
[ "$(printf '%s\n' "$last" | cut -f1)" = free ] && [ "$(printf '%s\n' "$last" | cut -f5)" = released ] || fail "twins release: the last ledger line is not a free record with released: $last"
in_repo tw1 --status --porcelain
[ "$(printf '%s\n' "$out" | sed -n 1p)" = "1${T}free" ] || fail "twins release: --status --porcelain does not show slot 1 free: $out"
reset_gh

echo "== twins (#329): --release and --abandon exit 1 with one line on a failed git or gh call"
mkbase tw2 main "echo warm > warmed.txt"
in_repo tw2 --take feat/ex --slot 1
[ "$rc" = 0 ] || fail "twins exit: the take exited $rc: $out / $err"
d2="$tmp/tw2/wt/slot-1"
echo ex > "$d2/work.txt"
G "$d2" add -A
G "$d2" commit -qm "work on feat/ex"
git -C "$d2" push -q origin feat/ex 2>/dev/null
tip=$(git -C "$d2" rev-parse HEAD)
reset_gh; merged feat/ex 78 "$tip"
m2="$tmp/tw2/wt/.slots/slot-1.json"
cp "$m2" "$tmp/m2.before"
lastline() { printf '%s\n' "$1" | tail -n 1; }
# (a) origin cannot be reached
git -C "$tmp/tw2/work" remote set-url origin "$tmp/does-not-exist.git"
in_repo tw2 --release 1
[ "$rc" = 1 ] || fail "twins exit (a): --release exited $rc, not 1: $out / $err"
[ "$(lastline "$err")" = "git fetch failed" ] || fail "twins exit (a): the last line of standard error is not 'git fetch failed': $err"
cmp -s "$m2" "$tmp/m2.before" || fail "twins exit (a): the marker changed"
git -C "$tmp/tw2/work" remote set-url origin "$tmp/tw2/origin.git"
# (b) gh pr list fails
GH_FAIL=1 in_repo tw2 --release 1
[ "$rc" = 1 ] || fail "twins exit (b): --release exited $rc, not 1: $out / $err"
[ "$(lastline "$err")" = "gh pr list failed" ] || fail "twins exit (b): the last line of standard error is not 'gh pr list failed': $err"
cmp -s "$m2" "$tmp/m2.before" || fail "twins exit (b): the marker changed"
# (c) the base of --abandon does not exist
in_repo tw2 --abandon 1 --base origin/nope
[ "$rc" = 1 ] || fail "twins exit (c): --abandon exited $rc, not 1: $out / $err"
[ "$(lastline "$err")" = "git switch failed" ] || fail "twins exit (c): the last line of standard error is not 'git switch failed': $err"
cmp -s "$m2" "$tmp/m2.before" || fail "twins exit (c): the marker changed"
reset_gh

echo "== twins (#329): a marker that is not a JSON object is a busy slot in --status"
mkbase tw3 main "echo warm > warmed.txt"
in_repo tw3 --take feat/one --slot 1
[ "$rc" = 0 ] || fail "twins marker: the take exited $rc: $out / $err"
in_repo tw3 --status --porcelain
line1=$(printf '%s\n' "$out" | sed -n 1p)
in_repo tw3 --status
human1=$(printf '%s\n' "$out" | grep '^slot 1 ')
m3="$tmp/tw3/wt/.slots/slot-2.json"
for content in '{ "slot": 2, "branch": ' null; do
  printf '%s' "$content" > "$m3"
  in_repo tw3 --status --porcelain
  [ "$rc" = 0 ] || fail "twins marker ($content): --status --porcelain exited $rc: $out / $err"
  [ "$(printf '%s\n' "$out" | sed -n 1p)" = "$line1" ] || fail "twins marker ($content): line 1 changed: $out"
  [ "$(printf '%s\n' "$out" | sed -n 2p)" = "$(printf '2\tbusy\t\t\t\tunknown\t\t\t\t\t\t')" ] || fail "twins marker ($content): line 2 is not the busy line with an empty branch: $(printf '%s\n' "$out" | sed -n 2p | od -c | head -3)"
  [ "$err" = "slot 2: the marker is not a JSON object" ] || fail "twins marker ($content): standard error is not the one line: $err"
  in_repo tw3 --status
  [ "$rc" = 0 ] || fail "twins marker ($content): --status exited $rc: $out / $err"
  [ -z "$err" ] || fail "twins marker ($content): --status wrote on standard error: $err"
  grep -qxF "$(printf 'slot 2  %-15s busy: (the marker is not a JSON object)' 'not created yet')" <<<"$out" || fail "twins marker ($content): the --status line of slot 2: $out"
  [ "$(printf '%s\n' "$out" | grep '^slot 1 ')" = "$human1" ] || fail "twins marker ($content): the --status line of slot 1 changed: $out"
  [ -f "$m3" ] || fail "twins marker ($content): the marker was removed"
done
rm -f "$m3"

echo "== twins (#329): worktrees.Slots is not worktrees.slots"
mkbase tw4 main "echo warm > warmed.txt"
in_repo tw4 --status
first=$(printf '%s\n' "$out" | sed -n 1p)
case "$first" in "slots = 2  root = "*) ;; *) fail "twins keys: the baseline first line: $first" ;; esac
sed 's/"slots": 2,/"Slots": 3,/' "$tmp/tw4/work/.claude/nightmill.json" > "$tmp/tw4.json"
grep -q '"Slots": 3,' "$tmp/tw4.json" || fail "twins keys: the config copy has no Slots"
cp "$tmp/tw4.json" "$tmp/tw4/work/.claude/nightmill.json"
G "$tmp/tw4/work" commit -qam "Slots 3"
git -C "$tmp/tw4/work" push -q origin HEAD
in_repo tw4 --status
[ "$rc" = 0 ] || fail "twins keys: --status exited $rc: $out / $err"
[ "$(printf '%s\n' "$out" | sed -n 1p)" = "$first" ] || fail "twins keys: the first line is not '$first': $(printf '%s\n' "$out" | sed -n 1p)"
in_repo tw4 --status --porcelain
[ "$out" = "$(printf '1\tfree\n2\tfree')" ] || fail "twins keys: --status --porcelain does not list slots 1 and 2 only: $out"

echo "== spec take, report and abandon"
mkbase sp1 main "echo warm > warmed.txt"
in_repo sp1 --take spec/9-x --skip-warmup
[ "$rc" = 0 ] || fail "spec take: the take exited $rc: $out / $err"
case "$out" in *"Slot 1 is yours"*) ;; *) fail "spec take: no 'Slot 1 is yours': $out" ;; esac
[ ! -f "$tmp/sp1/wt/slot-1/client/warmed.txt" ] || fail "spec take: --skip-warmup ran the warm-up"
in_repo sp1 --report write-spec --slot 1 --skill spec --role specWriter
[ "$rc" = 0 ] || fail "spec take: the report exited $rc: $out / $err"
in_repo sp1 --status --porcelain
spl=$(printf '%s\n' "$out" | sed -n 1p)
[ "$(printf '%s\n' "$spl" | cut -f6)" = running ] || fail "spec take: field 6 is not running: $spl"
[ "$(printf '%s\n' "$spl" | cut -f7)" = spec ] || fail "spec take: field 7 is not spec: $spl"
[ "$(printf '%s\n' "$spl" | cut -f8)" = specWriter ] || fail "spec take: field 8 is not specWriter: $spl"
[ "$(printf '%s\n' "$spl" | cut -f9)" = write-spec ] || fail "spec take: field 9 is not write-spec: $spl"
echo spec > "$tmp/sp1/wt/slot-1/spec.md"
git -C "$tmp/sp1/wt/slot-1" add spec.md
git -C "$tmp/sp1/wt/slot-1" -c user.name=t -c user.email=t@example.invalid commit -qm "docs: iteration 9 spec (#1), unfinished"
in_repo sp1 --abandon 1
[ "$rc" = 0 ] || fail "spec take: the abandon exited $rc: $out / $err"
case "$out" in *"Slot 1 is free (was spec/9-x; the local branch is kept"*) ;; *) fail "spec take: wrong abandon line: $out" ;; esac
in_repo sp1 --status --porcelain
[ "$(printf '%s\n' "$out" | sed -n 1p)" = "$(printf '1\tfree')" ] || fail "spec take: slot 1 is not free after the abandon: $out"
git -C "$tmp/sp1/work" rev-parse --verify -q refs/heads/spec/9-x >/dev/null || fail "spec take: the branch spec/9-x was not kept"

echo "== behind the base (iteration 95, #325)"
mkbase bh main true
# ahead <n>: n empty commits on main of the main checkout, pushed to origin main
ahead() {
  local i
  for i in $(seq 1 "$1"); do
    git -C "$tmp/bh/work" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m "base $i"
  done
  git -C "$tmp/bh/work" push -q origin main
}
bh_last() { printf '%s\n' "$out" | tail -n 1; }
bh_count() { printf '%s\n' "$out" | grep -c '^Behind:' || true; }
bhm() { echo "$tmp/bh/wt/.slots/slot-1.json"; }

git -C "$tmp/bh/work" branch feat/old origin/main
old_sha=$(git -C "$tmp/bh/work" rev-parse feat/old)
ahead 21
in_repo bh --take feat/old --skip-warmup
[ "$rc" = 0 ] || fail "behind 21: the take exited $rc: $out / $err"
[ "$(bh_last)" = "Behind: feat/old is 21 commits behind origin/main (more than 20); it was reused as it is, not rebased." ] || fail "behind 21: last line: $(bh_last)"
[ "$(bh_count)" = 1 ] || fail "behind 21: not exactly one Behind line: $out"
[ "$(git -C "$tmp/bh/wt/slot-1" rev-parse HEAD)" = "$old_sha" ] || fail "behind 21: the branch was moved"
[ "$(git -C "$tmp/bh/wt/slot-1" branch --show-current)" = feat/old ] || fail "behind 21: wrong branch"
yours=$(printf '%s\n' "$out" | grep -n '^Slot 1 is yours' | head -1 | cut -d: -f1)
behl=$(printf '%s\n' "$out" | grep -n '^Behind:' | head -1 | cut -d: -f1)
[ -n "$yours" ] && [ -n "$behl" ] && [ "$behl" -gt "$yours" ] || fail "behind 21: Behind is not after 'Slot 1 is yours': $out"
[ "$(grep -o '"[a-z]*":' "$(bhm)" | tr -d '\n')" = '"slot":"branch":"since":' ] || fail "behind 21: marker keys: $(cat "$(bhm)")"
in_repo bh --status --porcelain
[ "$(printf '%s\n' "$out" | sed -n 1p | awk -F'\t' '{print NF}')" = 12 ] || fail "behind 21: porcelain is not 12 fields: $out"
in_repo bh --abandon 1
[ "$rc" = 0 ] || fail "behind 21: the abandon exited $rc: $out / $err"

git -C "$tmp/bh/work" branch feat/issue origin/main~21
in_repo bh --take feat/issue --issue 7 --kind story --skip-warmup
[ "$rc" = 0 ] || fail "behind issue: the take exited $rc: $out / $err"
[ "$(grep -o '"[A-Za-z]*":' "$(bhm)" | tr -d '\n')" = '"slot":"branch":"since":"issue":"issueKind":' ] || fail "behind issue: marker keys: $(cat "$(bhm)")"
[ "$(bh_count)" = 1 ] || fail "behind issue: not exactly one Behind line: $out"
in_repo bh --abandon 1

git -C "$tmp/bh/work" switch -q -c feat/both origin/main
git -C "$tmp/bh/work" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m own1
git -C "$tmp/bh/work" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m own2
git -C "$tmp/bh/work" switch -q main
ahead 25
in_repo bh --take feat/both --skip-warmup
[ "$rc" = 0 ] || fail "behind and ahead: the take exited $rc: $out / $err"
case "$(bh_last)" in "Behind: feat/both is 25 commits behind "*) ;; *) fail "behind and ahead: last line: $(bh_last)" ;; esac
in_repo bh --abandon 1

git -C "$tmp/bh/work" branch feat/b origin/main~25
in_repo bh --take feat/b --base origin/main~25 --skip-warmup
[ "$rc" = 0 ] || fail "behind --base: the take exited $rc: $out / $err"
[ "$(bh_count)" = 0 ] || fail "behind --base: counted against the wrong ref: $out"
in_repo bh --abandon 1

# count fails: a git wrapper that fails rev-list only
real_git=$(command -v git)
mkdir -p "$tmp/bh-bin"
cat > "$tmp/bh-bin/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  if [ "\$a" = rev-list ]; then echo "fatal: simulated rev-list failure" >&2; exit 128; fi
done
exec "$real_git" "\$@"
EOF
chmod +x "$tmp/bh-bin/git"
git -C "$tmp/bh/work" branch feat/old2 origin/main~21
save_path=$PATH
PATH="$tmp/bh-bin:$PATH"
in_repo bh --take feat/old2 --skip-warmup
PATH=$save_path
[ "$rc" = 0 ] || fail "count fails: the take exited $rc: $out / $err"
case "$out" in *"Slot 1 is yours"*) ;; *) fail "count fails: no 'Slot 1 is yours': $out" ;; esac
[ "$(bh_count)" = 0 ] || fail "count fails: a Behind line: $out"
case "$err" in *"slot: could not count the commits feat/old2 is behind origin/main ("*) ;; *) fail "count fails: stderr: $err" ;; esac
in_repo bh --abandon 1

git -C "$tmp/bh/work" branch feat/twenty origin/main~20
in_repo bh --take feat/twenty --skip-warmup
[ "$rc" = 0 ] || fail "at the threshold: the take exited $rc: $out / $err"
[ "$(bh_count)" = 0 ] || fail "at the threshold: a Behind line at 20: $out"
in_repo bh --abandon 1

git -C "$tmp/bh/work" branch feat/zero origin/main
in_repo bh --take feat/zero --skip-warmup
[ "$rc" = 0 ] || fail "at the base: the take exited $rc: $out / $err"
[ "$(bh_count)" = 0 ] || fail "at the base: a Behind line: $out"
in_repo bh --abandon 1

in_repo bh --take feat/new --skip-warmup
[ "$rc" = 0 ] || fail "new branch: the take exited $rc: $out / $err"
[ "$(bh_count)" = 0 ] || fail "new branch: a Behind line: $out"
in_repo bh --abandon 1

echo "== the runner (iteration 156, #734): with runner.kind container the check and the warm-up go through scripts/run.sh"
# The fake container tool of tests/fixtures/runner (docker and podman) is first on the PATH of each call; it logs every
# call and runs the created command without a container. The runner is read from the base branch's configuration. A
# project whose check is a script that prints what it was given (its arguments, the paths file of the docs pass), appends
# to the time record NIGHTMILL_CHECK_RECORD when it is set, and exits 3.
RNFIX="$here/tests/fixtures/runner"
mkdir -p "$tmp/rnbin" "$tmp/rntools"
cp "$RNFIX/docker" "$RNFIX/podman" "$tmp/rnbin/"
chmod +x "$tmp/rnbin/docker" "$tmp/rnbin/podman"
for c in bash git awk sed grep cat mktemp rm mkdir cp mv date printf env id uname dirname basename sort tr head tail cut \
  kill sleep tee wc ls ln chmod touch find xargs readlink od cksum sha1sum shasum expr test true false tar pwd stat \
  uniq seq ps rmdir cmp diff comm paste dd tac hostname whoami nohup flock; do
  p=$(command -v "$c" 2>/dev/null || true)
  case $p in /*) ln -sf "$p" "$tmp/rntools/$c" ;; esac
done
RNBASH=$(command -v bash)
export FAKE_DOCKER_STATE="$tmp/rnstate" FAKE_DOCKER_LOG="$tmp/rnlog"
rn_reset() { rm -rf "$FAKE_DOCKER_STATE" "$FAKE_DOCKER_LOG"; : > "$FAKE_DOCKER_LOG"; unset FAKE_DOCKER_FAIL FAKE_DOCKER_MSG || true; }
rn_creates() { grep -cx 'create' "$FAKE_DOCKER_LOG" || true; }
# mkrn <name> <runner json, or empty>: a repository $tmp/<name>/work with a bare origin, the slot root $tmp/<name>/wt
mkrn() {
  local d="$tmp/$1" body=${2:-}
  mkdir -p "$d"
  git init -q --bare "$d/origin.git"
  git init -q -b main "$d/work"
  mkdir -p "$d/work/.claude" "$d/work/client"
  {
    printf '{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 }, "maintainer": { "name": "Alex" }, '
    printf '"verification": { "check": "bash fake-check.sh" }, "git": { "baseBranch": "main" }, '
    printf '"worktrees": { "root": "../wt", "slots": 2, "warmup": [ { "dir": "client", "command": "echo warm > warmed.txt", "lockfile": "client/lock.txt" } ] }'
    if [ -n "$body" ]; then printf ', "runner": %s' "$body"; fi
    printf ' }\n'
  } > "$d/work/.claude/nightmill.json"
  cat > "$d/work/fake-check.sh" <<'RNEOF'
echo "CHECK-RAN $*"
if [ -n "${NIGHTMILL_CHECK_PATHS:-}" ]; then echo "PATHS:"; cat "$NIGHTMILL_CHECK_PATHS"; fi
if [ -n "${NIGHTMILL_CHECK_RECORD:-}" ]; then echo rec >> "$NIGHTMILL_CHECK_RECORD"; fi
echo "check err" >&2
exit 3
RNEOF
  echo v1 > "$d/work/client/lock.txt"
  echo readme > "$d/work/README.md"
  echo warmed.txt > "$d/work/.gitignore"
  git -C "$d/work" config core.autocrlf false
  git -C "$d/work" add -A
  git -C "$d/work" -c user.name=t -c user.email=t@example.invalid commit -qm init
  git -C "$d/work" remote add origin "$d/origin.git"
  git -C "$d/work" push -q origin main
  git -C "$d/work" remote set-head origin main
}
# rn_run <name> <arguments>: slot.sh from that repository, the fake first on the PATH; $out (both streams), $rc
rn_run() {
  local n=$1; shift
  set +e
  out=$(cd "$tmp/$n/work" && env -u NIGHTMILL_CLOCK_FILE PATH="$tmp/rnbin:$PATH" bash "$S" "$@" 2>&1)
  rc=$?
  set -e
}
# rn_run_notool <name> <arguments>: the same with a PATH that holds no container tool
rn_run_notool() {
  local n=$1; shift
  set +e
  out=$(cd "$tmp/$n/work" && env -u NIGHTMILL_CLOCK_FILE PATH="$tmp/rntools" "$RNBASH" "$S" "$@" 2>&1)
  rc=$?
  set -e
}

echo "-- a take: the warm-up goes through the runner, in its folder"
mkrn rnc '{ "kind": "container", "tool": "docker", "image": "img:1", "hosts": [] }'
RS="$tmp/rnc/wt/slot-1"
rn_reset
rn_run rnc --take feat/a
[ "$rc" = 0 ] || fail "runner take: exit $rc: $out"
case "$out" in *"Slot 1 is yours"*) ;; *) fail "runner take: no 'Slot 1 is yours': $out" ;; esac
[ -f "$RS/client/warmed.txt" ] || fail "runner take: the warm-up did not run"
[ "$(rn_creates)" = 1 ] || fail "runner take: the container tool created $(rn_creates) containers, expected one for the one warm-up"
grep -qxF 'echo warm > warmed.txt' "$FAKE_DOCKER_LOG" || fail "runner take: the warm-up command is not in the container tool's calls"
grep -qxF 'img:1' "$FAKE_DOCKER_LOG" || fail "runner take: runner.image is not in the container tool's calls"
grep -qxF "$RS/client" "$FAKE_DOCKER_LOG" || fail "runner take: the warm-up's folder $RS/client is not in the container tool's calls"

echo "-- --run-check: the check goes through the runner, exit code and both streams kept"
rn_reset
rn_run rnc --run-check --slot 1
[ "$rc" = 3 ] || fail "runner run-check: exit $rc, expected the check's 3: $out"
case "$out" in *"CHECK-RAN "*) ;; *) fail "runner run-check: the check's output is missing: $out" ;; esac
case "$out" in *"check err"*) ;; *) fail "runner run-check: the check's standard error is missing: $out" ;; esac
[ "$(rn_creates)" = 1 ] || fail "runner run-check: $(rn_creates) containers, expected one"
grep -qxF 'bash fake-check.sh' "$FAKE_DOCKER_LOG" || fail "runner run-check: the check command is not in the container tool's calls"
grep -qxF "$RS" "$FAKE_DOCKER_LOG" || fail "runner run-check: the checkout $RS is not in the container tool's calls"

echo "-- --run-check --affected"
rn_reset
rn_run rnc --run-check --slot 1 --affected
[ "$rc" = 3 ] || fail "runner affected: exit $rc: $out"
case "$out" in *"CHECK-RAN --affected"*) ;; *) fail "runner affected: the check did not get --affected: $out" ;; esac
[ "$(rn_creates)" = 1 ] || fail "runner affected: $(rn_creates) containers, expected one"
grep -qxF 'bash fake-check.sh --affected' "$FAKE_DOCKER_LOG" || fail "runner affected: the command with --affected is not in the container tool's calls"

echo "-- --run-check --quiet: the whole output is in the file, and the time record is moved back"
RECORD="$tmp/rnc/work/.git/nightmill-check.tsv"
printf 'old\n' > "$RECORD"
rn_reset
rn_run rnc --run-check --slot 1 --quiet
[ "$rc" = 3 ] || fail "runner quiet: exit $rc: $out"
[ "$(rn_creates)" = 1 ] || fail "runner quiet: $(rn_creates) containers, expected one"
grep -q 'CHECK-RAN' "$tmp/rnc/wt/.slots/slot-1.check.log" || fail "runner quiet: the quiet file lacks the check's output"
[ "$(cat "$RECORD")" = "$(printf 'old\nrec')" ] || fail "runner quiet: the time record the check appended did not replace $RECORD: $(tr '\n' ' ' < "$RECORD")"
grep -q 'NIGHTMILL_CHECK_RECORD=' "$FAKE_DOCKER_LOG" || fail "runner quiet: the container was not given NIGHTMILL_CHECK_RECORD"
! grep -qF "$RECORD" "$FAKE_DOCKER_LOG" || fail "runner quiet: the host path of the time record is in the container tool's calls"

echo "-- --run-check --quiet --docs-since: the paths file goes in as a copy"
echo more >> "$RS/README.md"
rn_reset
rn_run rnc --run-check --slot 1 --quiet --docs-since HEAD
[ "$rc" = 3 ] || fail "runner docs: exit $rc: $out"
[ "$(rn_creates)" = 1 ] || fail "runner docs: $(rn_creates) containers, expected one"
grep -q 'NIGHTMILL_CHECK_PATHS=' "$FAKE_DOCKER_LOG" || fail "runner docs: the container was not given NIGHTMILL_CHECK_PATHS"
grep -q '^README.md$' "$tmp/rnc/wt/.slots/slot-1.check.log" || fail "runner docs: the check did not read the paths file (README.md): $(cat "$tmp/rnc/wt/.slots/slot-1.check.log")"
! grep -qF "$tmp/rnc/wt/.slots" "$FAKE_DOCKER_LOG" || fail "runner docs: the host path of the paths file is in the container tool's calls"
git -C "$RS" checkout -q -- README.md

echo "-- a runner that cannot start: one line, exit 125, the check not run"
rn_reset
rn_run_notool rnc --run-check --slot 1 --quiet
[ "$rc" = 125 ] || fail "runner missing tool, quiet: exit $rc, expected 125: $out"
[ "$out" = "runner: cannot start: runner.tool docker is not installed" ] || fail "runner missing tool, quiet: expected only the runner's line, got: $out"
rn_run_notool rnc --run-check --slot 1
[ "$rc" = 125 ] || fail "runner missing tool: exit $rc, expected 125: $out"
[ "$out" = "runner: cannot start: runner.tool docker is not installed" ] || fail "runner missing tool: expected only the runner's line, got: $out"
rn_reset
FAKE_DOCKER_FAIL=version FAKE_DOCKER_MSG=daemon-down rn_run rnc --run-check --slot 1 --quiet
[ "$rc" = 125 ] || fail "runner daemon down, quiet: exit $rc: $out"
[ "$(printf '%s\n' "$out" | grep -c .)" = 1 ] && case "$out" in "runner: cannot start: "*) true ;; *) false ;; esac || fail "runner daemon down, quiet: expected one runner line, got: $out"

echo "-- a take whose warm-up cannot start puts the slot back"
rn_run rnc --abandon 1
rm -f "$tmp"/rnc/wt/.slots/slot-1.warmup-*   # the stamp stays on the host after --abandon
rn_reset
rn_run_notool rnc --take feat/b
[ "$rc" != 0 ] || fail "runner take, no tool: the take succeeded: $out"
case "$out" in *"runner: cannot start: runner.tool docker is not installed"*) ;; *) fail "runner take, no tool: the runner's line is missing: $out" ;; esac
case "$out" in *"warm-up 1 failed (exit 125)"*) ;; *) fail "runner take, no tool: no 'warm-up 1 failed (exit 125)': $out" ;; esac
[ ! -e "$tmp/rnc/wt/.slots/slot-1.json" ] || fail "runner take, no tool: the slot is still taken"

for body in "" '{ "kind": "none" }'; do
  echo "-- runner ${body:-absent}: every command runs on the host and the tool is not called"
  nm=rn-none-$(printf '%s' "$body" | wc -c | tr -d ' ')
  mkrn "$nm" "$body"
  rn_reset
  rn_run "$nm" --take feat/a
  [ "$rc" = 0 ] || fail "runner ${body:-absent} take: exit $rc: $out"
  [ -f "$tmp/$nm/wt/slot-1/client/warmed.txt" ] || fail "runner ${body:-absent}: the warm-up did not run"
  rn_run "$nm" --run-check --slot 1
  [ "$rc" = 3 ] || fail "runner ${body:-absent} run-check: exit $rc: $out"
  case "$out" in *"CHECK-RAN"*) ;; *) fail "runner ${body:-absent} run-check: no check output: $out" ;; esac
  rn_run "$nm" --run-check --slot 1 --quiet
  [ "$rc" = 3 ] || fail "runner ${body:-absent} quiet: exit $rc: $out"
  [ ! -s "$FAKE_DOCKER_LOG" ] || fail "runner ${body:-absent}: the container tool was called: $(tr '\n' ' ' < "$FAKE_DOCKER_LOG")"
done

echo "SMOKE OK"
