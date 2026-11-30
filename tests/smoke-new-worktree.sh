#!/usr/bin/env bash
# tests/smoke-new-worktree.sh - new-worktree.sh against a throwaway repository: a new branch from origin/<baseBranch>
# (the branch, the folder with every / of the branch turned into -, the start point, the warm-up), --base <ref> and
# --skip-warmup. The script never calls gh; the gh on the PATH is a guard only: it logs the call, fails, and the test
# asserts that the log stays empty after every run.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-new-worktree.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
N="$here/scripts/new-worktree.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

# The guard gh, first on the PATH for the whole test.
mkdir -p "$tmp/bin"
: > "$tmp/gh.log"
cat > "$tmp/bin/gh" <<'EOF2'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
echo "unexpected gh call: $*" >&2
exit 1
EOF2
chmod +x "$tmp/bin/gh"
export GH_LOG="$tmp/gh.log"
export PATH="$tmp/bin:$PATH"

G=(git -c user.name=t -c user.email=t@example.invalid)

git init -q --bare "$tmp/origin.git"
git init -q -b main "$tmp/work"
cd "$tmp/work"
git config core.autocrlf false
mkdir -p .claude client
cat > .claude/nightmill.json <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "verification": { "check": "true" },
  "git": { "baseBranch": "main" },
  "worktrees": {
    "root": "../wt",
    "warmup": [
      { "dir": "client", "command": "echo warm > warmed.txt" }
    ]
  }
}
EOF2
echo x > client/keep.txt
git add -A
"${G[@]}" commit -q -m first
git remote add origin "$tmp/origin.git"
git push -q origin main
# a local branch "side" one commit ahead of main, not pushed
git checkout -q -b side
echo s > side.txt
git add -A
"${G[@]}" commit -q -m side
git checkout -q main
# a local commit on main that is not pushed: origin/main and main differ
echo l > local.txt
git add -A
"${G[@]}" commit -q -m local
cd "$tmp"

out=""; rc=0
# run <args...>: new-worktree.sh in the work checkout; output in $out, exit code in $rc
run() {
  set +e
  out=$(cd "$tmp/work" && bash "$N" "$@" 2>&1)
  rc=$?
  set -e
  [ "$rc" = 0 ] || fail "new-worktree.sh $* exited $rc: $out"
  [ ! -s "$tmp/gh.log" ] || fail "new-worktree.sh $* called gh: $(cat "$tmp/gh.log")"
}

head_of() { git -C "$1" rev-parse HEAD; }

# check_path <branch> <slug>: the folder, the worktree list, the printed path
check_path() {
  local branch=$1 slug=$2 ready n printed
  [ -d "$tmp/wt/$slug" ] || fail "no folder $tmp/wt/$slug"
  grep -qx "branch refs/heads/$branch" <<<"$(git -C "$tmp/work" worktree list --porcelain)" \
    || fail "git worktree list has no branch $branch"
  ready=$(grep '^Worktree ready: ' <<<"$out" || true)
  n=$(grep -c . <<<"$ready" || true)
  [ "$n" = 1 ] || fail "expected one 'Worktree ready:' line, got $n: $out"
  printed=${ready#Worktree ready: }
  case "$printed" in */wt/"$slug") ;; *) fail "printed path '$printed' does not end in /wt/$slug" ;; esac
  [ "$(git -C "$printed" rev-parse --show-toplevel)" = "$(git -C "$tmp/wt/$slug" rev-parse --show-toplevel)" ] \
    || fail "printed path '$printed' is not the folder $tmp/wt/$slug"
  [ "$(git -C "$tmp/wt/$slug" branch --show-current)" = "$branch" ] || fail "the branch of $slug is not $branch"
}

origin_main=$(git -C "$tmp/work" rev-parse origin/main)
local_main=$(git -C "$tmp/work" rev-parse main)
side=$(git -C "$tmp/work" rev-parse side)
[ "$origin_main" != "$local_main" ] || fail "setup: origin/main equals main"
[ "$origin_main" != "$side" ] || fail "setup: origin/main equals side"

echo "== a new branch from origin/main, with the warm-up"
run feat/sub/a
check_path feat/sub/a feat-sub-a
[ "$(head_of "$tmp/wt/feat-sub-a")" = "$origin_main" ] || fail "feat/sub/a does not start at origin/main"
[ "$(head_of "$tmp/wt/feat-sub-a")" != "$local_main" ] || fail "feat/sub/a started at the local main"
if git -C "$tmp/wt/feat-sub-a" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' >/dev/null 2>&1; then
  fail "feat/sub/a has an upstream (--no-track expected)"
fi
[ -f "$tmp/wt/feat-sub-a/client/warmed.txt" ] || fail "the warm-up did not run"
[ "$(tr -d '\r' < "$tmp/wt/feat-sub-a/client/warmed.txt")" = warm ] || fail "warmed.txt does not hold 'warm'"
grep -q 'warm-up in .*/wt/feat-sub-a/client: echo warm > warmed.txt' <<<"$out" || fail "no warm-up line: $out"

echo "== --base starts from that ref"
run feat/based --base side
check_path feat/based feat-based
[ "$(head_of "$tmp/wt/feat-based")" = "$side" ] || fail "feat/based does not start at side"
[ "$(head_of "$tmp/wt/feat-based")" != "$origin_main" ] || fail "feat/based started at origin/main"
[ -f "$tmp/wt/feat-based/side.txt" ] || fail "side.txt is missing in feat-based"

echo "== --skip-warmup skips the warm-up"
run feat/cold --skip-warmup
check_path feat/cold feat-cold
[ "$(head_of "$tmp/wt/feat-cold")" = "$origin_main" ] || fail "feat/cold does not start at origin/main"
[ ! -e "$tmp/wt/feat-cold/client/warmed.txt" ] || fail "--skip-warmup still ran the warm-up"
if grep -q '^warm-up in ' <<<"$out"; then fail "--skip-warmup printed a warm-up line: $out"; fi

echo "== both flags, in the other order"
run feat/both --skip-warmup --base side
check_path feat/both feat-both
[ "$(head_of "$tmp/wt/feat-both")" = "$side" ] || fail "feat/both does not start at side"
[ ! -e "$tmp/wt/feat-both/client/warmed.txt" ] || fail "the warm-up ran with --skip-warmup"
if grep -q '^warm-up in ' <<<"$out"; then fail "a warm-up line was printed with --skip-warmup: $out"; fi

echo "smoke-new-worktree: ok"
