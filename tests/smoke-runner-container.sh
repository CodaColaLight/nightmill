#!/usr/bin/env bash
# tests/smoke-runner-container.sh - the container runner with a real Docker (iteration 156, #734): what a command in
# the container can read, what its git sees, and which hosts it reaches. Slow; it needs a container tool that answers
# `docker version`, and the image alpine:3.20.3 (pulled; a local image with bash and git is built from it). Where no
# tool answers it prints a line and passes, and tests/check.sh lists the step as skipped. CI runs it on Ubuntu.
# Time: about a minute with a warm image cache (one image build, a few container starts); nothing where no container tool answers.
# Cases: "Tests" of docs/specs/iteration-156-token-free-runner.md, criteria 2 and 3. Needs bash and git, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TOOL=${NIGHTMILL_TEST_RUNNER_TOOL:-docker}
if ! "$TOOL" version >/dev/null 2>&1 </dev/null; then
  echo "smoke-runner-container: skipped ($TOOL does not answer)"
  exit 0
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-runner-container.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
RUN="$here/scripts/run.sh"
fail() { echo "FAIL: $*" >&2; exit 1; }
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

echo "== the image: alpine with bash and git"
IMG=nightmill-test-runner:1
printf 'FROM alpine:3.20.3\nRUN apk add --no-cache bash git\n' | "$TOOL" build -q -t "$IMG" - >/dev/null || fail "the test image could not be built"

M="$tmp/repo"
git init -q -b main "$M"
git -C "$M" config user.name t; git -C "$M" config user.email t@example.invalid
git -C "$M" config credential.helper 'store --file=/nonexistent-credentials'
git -C "$M" config http.extraheader 'Authorization: bearer hostsecret'
mkdir -p "$M/.claude"; echo one > "$M/file.txt"
setcfg() { # setcfg <hosts json>
  printf '{"github":{"owner":"acme","repo":"widgets","projectNumber":1},"maintainer":{"name":"Alex"},"verification":{"check":"true"},"git":{"baseBranch":"main"},"runner":{"kind":"container","tool":"%s","image":"%s","hosts":%s}}\n' "$TOOL" "$IMG" "$1" > "$M/.claude/nightmill.json"
  git -C "$M" add -A; git -C "$M" commit -q -m config --allow-empty
  git -C "$M" update-ref refs/remotes/origin/main HEAD
  git -C "$M" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}
setcfg '[]'
W="$tmp/wt"; git -C "$M" worktree add -q -b feat "$W" HEAD
common=$(git -C "$M" rev-parse --path-format=absolute --git-common-dir)
mkdir -p "$tmp/home/.config/gh" "$tmp/outside"
echo "oauth_token: ghp_hostsecret" > "$tmp/home/.config/gh/hosts.yml"
echo "outside-secret" > "$tmp/outside/secret.txt"

rc=0; out=""
run() { set +e; out=$(HOME="$tmp/home" GH_TOKEN=tok-host-1 GITHUB_TOKEN=tok-host-2 bash "$RUN" --dir "$1" -- "$2" 2>"$tmp/err"); rc=$?; set -e; }

for dir in "$W" "$M"; do
  kind=linked; [ "$dir" = "$M" ] || true; [ "$dir" != "$M" ] || kind=main
  echo "== a $kind checkout: nothing of the host's credentials or files"
  run "$dir" 'env'
  [ "$rc" = 0 ] || fail "$kind: env exits $rc: $(cat "$tmp/err")"
  case $out in *tok-host*|*GH_TOKEN*|*GITHUB_TOKEN*|*hostsecret*) fail "$kind: the environment holds a token" ;; esac
  for f in "$HOME/.config/gh/hosts.yml" "$tmp/home/.config/gh/hosts.yml" "$common/config" "$tmp/outside/secret.txt" "$M/.git/config"; do
    [ "$f" != "$M/.git/config" ] || [ "$dir" = "$W" ] || continue
    run "$dir" "cat '$f'"
    [ "$rc" != 0 ] || fail "$kind: the command read $f"
    case $out in *hostsecret*|*outside-secret*|*oauth_token*) fail "$kind: the output holds the content of $f" ;; esac
  done
  run "$dir" 'cat "$HOME/.config/gh/hosts.yml"'
  [ "$rc" != 0 ] || fail "$kind: \$HOME/.config/gh/hosts.yml is readable"
  run "$dir" 'git config --get credential.helper; git config --get http.extraheader; true'
  [ -z "$out" ] || fail "$kind: git config shows '$out'"

  echo "== a $kind checkout: git sees the same history"
  for g in 'git log -1 --format=%H' 'git status --porcelain' 'git merge-base origin/main HEAD'; do
    want=$(git -C "$dir" ${g#git })
    run "$dir" "$g"
    [ "$rc" = 0 ] || fail "$kind: '$g' exits $rc: $(cat "$tmp/err")"
    [ "$out" = "$want" ] || fail "$kind: '$g' printed '$out', the host prints '$want'"
  done

  echo "== a $kind checkout: what the command writes"
  before=$(git -C "$dir" rev-list --count --all)
  run "$dir" 'git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m inside && h=$(git rev-parse --git-path hooks) && mkdir -p "$h" && printf "#!/bin/sh\nexit 1\n" > "$h/pre-commit" && echo made > written.txt'
  [ "$rc" = 0 ] || fail "$kind: the commit run exits $rc: $(cat "$tmp/err")"
  [ "$(git -C "$dir" rev-list --count --all)" = "$before" ] || fail "$kind: a commit made in the container is in the host's repository"
  [ ! -e "$common/hooks/pre-commit" ] && [ ! -e "$M/.git/hooks/pre-commit" ] || fail "$kind: a hook written in the container is in the host's repository"
  [ -f "$dir/written.txt" ] || fail "$kind: a file written in the checkout is not there afterwards"
  owner=$(stat -c %u "$dir/written.txt" 2>/dev/null || stat -f %u "$dir/written.txt")
  [ "$owner" = "$(id -u)" ] || fail "$kind: the file is owned by $owner, not by the user"
  rm -f "$dir/written.txt"
done

echo "== the network"
setcfg '[]'
run "$W" 'wget -T 5 -q -O /dev/null http://example.com'
[ "$rc" != 0 ] || fail "with no hosts the command reached example.com"
setcfg '["a.example.com"]'
run "$W" 'wget -T 5 -O /dev/null http://example.com 2>&1'
[ "$rc" != 0 ] || fail "a host that is not listed was reached through the proxy"
case $out in *403*) ;; *) fail "the proxy did not refuse example.com with a 403: $out" ;; esac
run "$W" 'nc -w 3 -z 1.1.1.1 53'
[ "$rc" != 0 ] || fail "a direct connection to 1.1.1.1:53 succeeded"
leftover=$("$TOOL" ps -aq --filter label=nightmill.runner=1)
[ -z "$leftover" ] || fail "containers are left after the runs: $leftover"

echo "runner-container ok"
