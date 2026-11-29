#!/usr/bin/env bash
# tests/test-slot-issue-claim.sh - iteration 79 (#203): a take with --issue N --kind story|bug whose slot cannot be
# put back leaves its claim (without the pid) with the issue pair, so the slot shows the issue while it is take-died.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-slotissue.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
S="$here/scripts/slot.sh"
T=$'\t'
. "$here/scripts/lib/json.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

# a fake gh: no pull request has merged
mkdir -p "$tmp/bin"
printf '#!/usr/bin/env bash\necho "[]"\n' > "$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

git init -q --bare "$tmp/origin.git"
git init -q -b main "$tmp/work"
cd "$tmp/work"
git config core.autocrlf false
mkdir -p .claude
cat > .claude/nightmill.json <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "verification": { "check": "true" },
  "git": { "baseBranch": "main" },
  "worktrees": { "root": "../wt", "slots": 2, "warmup": [ { "command": "echo x > junk.txt; exit 7" } ] }
}
EOF2
git add -A
git -c user.name=t -c user.email=t@example.invalid commit -qm init
git remote add origin "$tmp/origin.git"
git push -q origin main
git remote set-head origin main

mk="$tmp/wt/.slots/slot-1.json"
rep() { set +e; out=$(bash "$S" "$@" 2>"$tmp/err.txt"); rc=$?; set -e; err=$(cat "$tmp/err.txt"); }

# the slot's worktree exists first, so the failed take switches it back instead of removing it
rep --take feat/first --slot 1 --skip-warmup
[ "$rc" = 0 ] || fail "the first take exited $rc: $err"
rep --abandon 1
[ "$rc" = 0 ] || fail "the abandon exited $rc: $err"

echo "== a claim left behind keeps the issue pair"
rep --take feat/left --slot 1 --issue 203 --kind story
[ "$rc" = 1 ] || fail "the take with a failing warm-up exited $rc: $out / $err"
[ "${err##*$'\n'}" = "warm-up 1 failed (exit 7); slot 1 could not be put back and stays claimed: free it with --abandon 1" ] || fail "the last line of standard error: $err"
[ -f "$mk" ] || fail "no claim was left behind"
since=$( json_load "$mk" && json_get since )
want=$(json_marker_taking 1 feat/left "$since" "" 203 story)
[ "$(cat "$mk")" = "$want" ] || fail "the claim left behind is not the claim without pid with the pair: $(cat "$mk")"
line=$(bash "$S" --status --porcelain | sed -n 1p)
[ "$(printf '%s\n' "$line" | cut -f9,11,12)" = "take-died${T}203${T}story" ] || fail "fields 9, 11 and 12 of the claim left behind: $line"
[ "$(printf '%s\n' "$line" | awk -F '\t' '{ print NF }')" = 12 ] || fail "the line of the claim left behind has not twelve fields: $line"
rm -f "$tmp/wt/slot-1/junk.txt"
rep --abandon 1
[ "$rc" = 0 ] || fail "the abandon of the claim left behind exited $rc: $err"

echo "== a claim left behind without the pair has none"
rep --take feat/left2 --slot 1
[ "$rc" = 1 ] || fail "the take without the pair exited $rc: $err"
since=$( json_load "$mk" && json_get since )
[ "$(cat "$mk")" = "$(json_marker_taking 1 feat/left2 "$since")" ] || fail "the claim left behind without the pair: $(cat "$mk")"
[ "$(bash "$S" --status --porcelain | sed -n 1p | cut -f11,12)" = "${T}" ] || fail "fields 11 and 12 of a claim left behind without the pair are not empty"
echo "ok"
