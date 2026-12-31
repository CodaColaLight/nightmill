#!/usr/bin/env bash
# tests/smoke-run.sh - scripts/run.sh (iteration 156, #734): one command line in one checkout through the runner the
# configuration names. The container tool is the fake of tests/fixtures/runner (docker and podman), first on PATH; it
# logs every call and runs the created command without a container. The cases are those of "Tests" in
# docs/specs/iteration-156-token-free-runner.md for the criteria 1, 2, 3 and 6 (the interface, what the container is
# given, the hosts, a runner that cannot start). Needs bash and git, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-run.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
RUN="$here/scripts/run.sh"
FIX="$here/tests/fixtures/runner"

fail() { echo "FAIL: $*" >&2; exit 1; }

# the fake tool first on PATH; $tmp/tools holds the commands run.sh needs and no container tool
mkdir -p "$tmp/bin" "$tmp/tools"
cp "$FIX/docker" "$FIX/podman" "$tmp/bin/"
chmod +x "$tmp/bin/docker" "$tmp/bin/podman"
for c in bash git awk sed grep cat mktemp rm mkdir cp mv date printf env id uname dirname basename sort tr head tail cut \
  kill sleep tee wc ls ln chmod touch find xargs readlink od cksum sha1sum shasum expr test true false tar pwd stat; do
  p=$(command -v "$c" 2>/dev/null || true)
  case $p in /*) ln -sf "$p" "$tmp/tools/$c" ;; esac
done
export FAKE_DOCKER_STATE="$tmp/state" FAKE_DOCKER_LOG="$tmp/log"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
REALPATH=$PATH

# a repository whose base branch (origin/HEAD) holds the configuration
mkrepo() { # mkrepo <dir>
  git init -q -b main "$1"
  git -C "$1" config user.name t; git -C "$1" config user.email t@example.invalid
  mkdir -p "$1/.claude"; echo hello > "$1/file.txt"
}
setcfg() { # setcfg <repo> <runner object, or "">: commit the configuration and make it the base branch
  local r=$1 body=$2
  {
    printf '{"github":{"owner":"acme","repo":"widgets","projectNumber":1},"maintainer":{"name":"Alex"},"verification":{"check":"true"},"git":{"baseBranch":"main"}'
    if [ -n "$body" ]; then printf ',"runner":%s' "$body"; fi
    printf '}\n'
  } > "$r/.claude/nightmill.json"
  git -C "$r" add -A; git -C "$r" commit -q -m "config" --allow-empty
  git -C "$r" update-ref refs/remotes/origin/main HEAD
  git -C "$r" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}
M="$tmp/repo"; mkrepo "$M"; setcfg "$M" ""
mkdir -p "$M/sub"; echo x > "$M/sub/f"; git -C "$M" add -A; git -C "$M" commit -q -m sub
git -C "$M" update-ref refs/remotes/origin/main HEAD
W="$tmp/wt1"; git -C "$M" worktree add -q -b wt1 "$W" HEAD

runner() { # runner <kind> [<hosts json>] [<tool>] [<image>]: commit the runner configuration on the base branch
  local img=${4-img:1}
  setcfg "$M" "{\"kind\":\"$1\",\"tool\":\"${3:-docker}\",\"image\":\"$img\",\"hosts\":${2:-[]}}"
  git -C "$W" merge -q --ff-only main 2>/dev/null || true
}
reset_fake() { rm -rf "$FAKE_DOCKER_STATE" "$FAKE_DOCKER_LOG"; : > "$FAKE_DOCKER_LOG"; unset FAKE_DOCKER_FAIL FAKE_DOCKER_MSG FAKE_DOCKER_NO_IMAGES || true; }

out=""; err=""; rc=0
run() { # run <run.sh args...>: out, err, rc; the fake first on PATH
  set +e
  PATH="$tmp/bin:$REALPATH" bash "$RUN" "$@" > "$tmp/out" 2> "$tmp/err"
  rc=$?
  set -e
  out=$(cat "$tmp/out"); err=$(cat "$tmp/err")
}
log_empty() { [ ! -s "$FAKE_DOCKER_LOG" ] || fail "$1: the container tool was called: $(tr '\n' ' ' < "$FAKE_DOCKER_LOG")"; }

# calls <name>: the arguments of the calls of a subcommand, one call per block (CALL line first)
calls() {
  awk -v want="$1" '
    function flush() { if (n > 0 && (a[1] == want || (a[1] == "container" && a[2] == want) || (a[1] == "network" && "network " a[2] == want))) { print "CALL"; for (i = 1; i <= n; i++) print a[i] } n = 0 }
    /^CALL msys=/ { flush(); next }
    { a[++n] = $0 }
    END { flush() }' "$FAKE_DOCKER_LOG"
}
call_names() { awk '/^CALL msys=/ { getline; print }' "$FAKE_DOCKER_LOG"; }
# create_args <n>: the arguments of the n-th create / run call that is not the proxy's
create_args() { calls create | awk -v want="${1:-1}" '/^CALL$/ { k++; next } k == want { print }'; }
cmd_container() { local d; for d in "$FAKE_DOCKER_STATE"/gone/nightmill-run-* "$FAKE_DOCKER_STATE"/c/nightmill-run-*; do [ -d "$d" ] && { printf '%s\n' "${d##*/}"; return 0; }; done; return 0; }
gone_dir() { printf '%s' "$FAKE_DOCKER_STATE/gone/$(cmd_container)"; }

echo "== criterion 1: the none runner runs the command on the host"
reset_fake; runner none
run --dir "$M" -- 'echo out; echo err >&2; exit 7'
[ "$rc" = 7 ] || fail "none: exit code $rc, expected 7"
[ "$out" = out ] || fail "none: standard output was '$out'"
[ "$err" = err ] || fail "none: standard error was '$err'"
log_empty "none"
run --dir "$M" --cd sub -- 'pwd'
[ "$out" = "$M/sub" ] || fail "none --cd: ran in '$out'"
run --dir "$M" -- echo a b
[ "$out" = "a b" ] || fail "none: the words are joined with single spaces: '$out'"

echo "== criterion 1: the container runner passes streams and exit code through"
reset_fake; runner container
run --dir "$M" -- 'echo out; echo err >&2; exit 7'
[ "$rc" = 7 ] || fail "container: exit code $rc, expected 7: $err"
[ "$out" = out ] || fail "container: standard output was '$out'"
[ "$err" = err ] || fail "container: standard error was '$err'"
names=$(call_names | tr '\n' ' ')
case $names in *create*start*inspect*rm*) ;; *) fail "container: the calls were '$names', expected create, start, inspect, rm in that order" ;; esac
_o=$(create_args 1); grep -qxF img:1 <<<"$_o" || fail "container: the create call does not name the image of runner.image"
_o=$(calls start); grep -qx -e '--attach' -e '-a' <<<"$_o" || fail "container: start is not called with --attach"
reset_fake; runner container
run --dir "$M" --cd sub -- 'pwd'
[ "$out" = "$M/sub" ] || fail "container --cd: ran in '$out'"
reset_fake; runner container
run --dir "$M" -- 'exit 0'
[ "$rc" = 0 ] || fail "container: exit 0 gave $rc: $err"

echo "== criterion 1: usage errors exit 2 and start nothing"
reset_fake; runner container
echo secret > "$tmp/f"
for args in "--dir $M" "--dir $M --" "--dir rel -- true" "--dir $M --in GH_TOKEN=$tmp/f -- true" "--dir $M --in lower=$tmp/f -- true" "--dir $M --env NIGHTMILL_X=1 -- true" "-- true" "--dir $M --out GITHUB_TOKEN=$tmp/f -- true"; do
  # shellcheck disable=SC2086
  run $args
  [ "$rc" = 2 ] || fail "usage '$args': exit code $rc, expected 2"
  [ -z "$out" ] || fail "usage '$args': standard output was '$out'"
  grep -qiE 'usage.*--dir' <<<"$err" || fail "usage '$args': no usage line: $err"
  log_empty "usage '$args'"
done
run -h
[ "$rc" = 0 ] || fail "run.sh -h exits $rc"
grep -qiE 'usage.*--dir' <<<"$out$err" || fail "run.sh -h prints no usage line"

echo "== criterion 1: the base branch's configuration governs"
reset_fake; runner none
printf '{"runner":{"kind":"container","image":"img:1"}}\n' > "$M/.claude/nightmill.json"
run --dir "$M" -- 'echo hi'
[ "$out" = hi ] || fail "base branch: '$out'"
log_empty "base branch (a working tree's kind container)"
git -C "$M" checkout -q -- .claude/nightmill.json

echo "== criterion 2: no token, no variable of the host, no host mount"
reset_fake; runner container
mkdir -p "$tmp/home/.config/gh"; echo "oauth_token: ghp_hostsyml" > "$tmp/home/.config/gh/hosts.yml"
export GH_TOKEN=tok-gh-1 GITHUB_TOKEN=tok-github-2 GH_CONFIG_DIR="$tmp/home/.config/gh" SSH_AUTH_SOCK="$tmp/agent.sock" ANTHROPIC_API_KEY=key-3
set +e
HOME="$tmp/home" PATH="$tmp/bin:$REALPATH" bash "$RUN" --dir "$W" -- 'env' > "$tmp/out" 2> "$tmp/err"
rc=$?
set -e
[ "$rc" = 0 ] || fail "env run: exit $rc: $(cat "$tmp/err")"
for v in tok-gh-1 tok-github-2 key-3 "$tmp/agent.sock" ghp_hostsyml; do
  grep -qF -- "$v" "$tmp/out" && fail "the command's environment holds '$v'"
  grep -qF -- "$v" "$FAKE_DOCKER_LOG" && fail "the tool was called with '$v'"
done
for nm in GH_TOKEN GITHUB_TOKEN GH_CONFIG_DIR SSH_AUTH_SOCK ANTHROPIC_API_KEY; do
  grep -q "^$nm=" "$tmp/out" && fail "the command's environment holds $nm"
done
grep -qxF "HOME=/tmp/home" "$tmp/out" || fail "HOME is not /tmp/home in the command's environment"
grep -qxF "GIT_CONFIG_KEY_0=safe.directory" "$tmp/out" || fail "GIT_CONFIG_KEY_0 is not set"
unset GH_TOKEN GITHUB_TOKEN GH_CONFIG_DIR SSH_AUTH_SOCK ANTHROPIC_API_KEY
create_args 1 > "$tmp/create"
grep -qx -e '--env-file' -e '--env-file=.*' "$tmp/create" && fail "create uses --env-file"
allowed='^(HOME|GIT_CONFIG_COUNT|GIT_CONFIG_KEY_0|GIT_CONFIG_VALUE_0|LANG|LC_ALL|TZ|TERM|HTTP_PROXY|HTTPS_PROXY|http_proxy|https_proxy|NO_PROXY|no_proxy|NIGHTMILL_[A-Z0-9_]+)='
nenv=0
while IFS= read -r l; do
  case $l in
    --env|-e) IFS= read -r v; ;;
    --env=*) v=${l#*=} ;;
    *) continue ;;
  esac
  nenv=$((nenv + 1))
  [[ $v =~ $allowed ]] || fail "create passes --env '$v', which decision 4 does not allow"
done < "$tmp/create"
[ "$nenv" -ge 4 ] || fail "create passes only $nenv --env entries"
for a in '--cap-drop' ALL '--security-opt' no-new-privileges '--init' 'nightmill.runner=1'; do
  grep -qxF -- "$a" "$tmp/create" || fail "create lacks '$a'"
done
grep -qE '^nightmill\.pid=[0-9]+$' "$tmp/create" || fail "create lacks the label nightmill.pid=<pid>"
name=$(awk '$0 == "--name" { getline; print; exit }' "$tmp/create")
[[ $name =~ ^nightmill-run-([0-9]+)-[0-9a-f]{4}$ ]] || fail "the container's name is '$name'"
grep -qxF "nightmill.pid=${BASH_REMATCH[1]}" "$tmp/create" || fail "the pid label differs from the pid in the name"
# the user: docker maps the owner, podman keeps the id
grep -qxF "$(id -u):$(id -g)" "$tmp/create" || fail "docker create has no --user $(id -u):$(id -g)"

echo "== criterion 2: the mounts of a linked worktree and of a main checkout"
g=$(gone_dir)
sort "$g/mounts" | grep -v '^$' > "$tmp/mounts"
[ "$(wc -l < "$tmp/mounts" | tr -d ' ')" = 3 ] || fail "a linked worktree has other than 3 mounts: $(cat "$tmp/mounts")"
grep -qxF "bind|$W|$W|rw" "$tmp/mounts" || fail "no read-write mount of the checkout at its own path: $(cat "$tmp/mounts")"
grep -qE '^tmpfs\|[^|]*\|/tmp\|' "$tmp/mounts" || fail "no tmpfs on /tmp: $(cat "$tmp/mounts")"
grep -qE "^bind\|[^|]+\|$W/\.git\|ro$" "$tmp/mounts" || fail "no read-only file over the checkout's .git: $(cat "$tmp/mounts")"
f=$(ls "$g"/mnt/*/* 2>/dev/null | head -1)
[ "$(cat "$f")" = "gitdir: /nightmill-run/git" ] || fail "the file over .git holds '$(cat "$f" 2>/dev/null)'"
common=$(git -C "$W" rev-parse --path-format=absolute --git-common-dir)
for bad in "$common" "$tmp/home" "$HOME"; do
  _o=$(grep -F "|$bad|" "$tmp/mounts" || true); [ -n "$_o" ] && grep -qv "^bind|$W|" <<<"$_o" && fail "a mount's source is $bad"
done
cp_calls=$(calls cp)
[ "$(grep -c '^CALL$' <<<"$cp_calls")" = 1 ] || fail "expected one cp call: $cp_calls"
grep -qxF -e '-a' <<<"$cp_calls" || fail "cp is not called with -a"
grep -qE '/\.$' <<<"$cp_calls" || fail "cp does not copy the staging folder's content (<T>/.)"
grep -qE ':/nightmill-run$' <<<"$cp_calls" || fail "cp does not copy to <container>:/nightmill-run"

reset_fake; runner container
run --dir "$M" -- 'true'
g=$(gone_dir)
grep -qE "^tmpfs\|[^|]*\|$M/\.git\|" "$g/mounts" || fail "a main checkout has no tmpfs over .git: $(cat "$g/mounts")"
grep -qxF "bind|$M|$M|rw" "$g/mounts" || fail "a main checkout is not mounted read-write"
[ "$(grep -c . "$g/mounts")" = 3 ] || fail "a main checkout has other than 3 mounts: $(cat "$g/mounts")"

echo "== criterion 2: the throwaway copy of the git data"
reset_fake
M2="$tmp/repo2"; mkrepo "$M2"
git -C "$M2" config credential.helper 'store --file=/x'
git -C "$M2" config http.extraheader 'Authorization: bearer secret'
git -C "$M2" config 'url.https://other.example/.insteadOf' 'https://example.com/'
git -C "$M2" config core.hooksPath /nonexistent
git -C "$M2" remote add origin 'https://user:secret@example.com/r.git'
git -C "$M2" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
printf '[core]\n\tautocrlf = true\n' > "$tmp/gitglobal"
{
  printf '{"github":{"owner":"acme","repo":"widgets","projectNumber":1},"maintainer":{"name":"Alex"},"verification":{"check":"true"},"git":{"baseBranch":"main"},"runner":{"kind":"container","tool":"docker","image":"img:1","hosts":[]}}\n'
} > "$M2/.claude/nightmill.json"
git -C "$M2" -c core.hooksPath=/dev/null add -A; git -C "$M2" -c core.hooksPath=/dev/null commit -q -m cfg
git -C "$M2" update-ref refs/remotes/origin/main HEAD
git -C "$M2" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
W2="$tmp/wt2"; git -C "$M2" -c core.hooksPath=/dev/null worktree add -q -b wt2 "$W2" HEAD
set +e
GIT_CONFIG_GLOBAL="$tmp/gitglobal" PATH="$tmp/bin:$REALPATH" bash "$RUN" --dir "$W2" -- 'true' > "$tmp/out" 2> "$tmp/err"
rc=$?
set -e
[ "$rc" = 0 ] || fail "git data run: exit $rc: $(cat "$tmp/err")"
st="$FAKE_DOCKER_STATE/staged"
[ -f "$st/git/config" ] || fail "the staging folder has no git/config"
for w in bare worktree 'https://example.com/r.git' 'refs/heads/\*:refs/remotes/origin/\*'; do
  grep -qE "$w" "$st/git/config" || fail "git/config lacks '$w': $(cat "$st/git/config")"
done
grep -qE 'bare *= *false' "$st/git/config" || fail "git/config does not say bare = false"
grep -qE "worktree *= *$W2" "$st/git/config" || fail "git/config does not name the checkout as core.worktree"
grep -qE 'autocrlf *= *true' "$st/git/config" || fail "git/config does not carry the host's core.autocrlf"
grep -qiE 'secret|credential|extraheader|insteadOf|hooksPath' "$st/git/config" && fail "git/config holds a credential or a redirect: $(cat "$st/git/config")"
[ "$(cat "$st/git/HEAD")" = "ref: refs/heads/wt2" ] || fail "git/HEAD is '$(cat "$st/git/HEAD")'"
cmp -s "$st/git/index" "$(git -C "$W2" rev-parse --path-format=absolute --git-path index)" || fail "git/index differs from the checkout's index"
[ -z "$(git -C "$st/git" --git-dir="$st/git" log -1 --format=%H wt2 2>/dev/null)" ] && fail "the copied git data has no commit on the branch"

echo "== criterion 2: a Git Bash machine (fake uname and cygpath)"
reset_fake; runner container
mkdir -p "$tmp/gb"
printf '#!/bin/sh\necho MINGW64_NT-10.0\n' > "$tmp/gb/uname"
cat > "$tmp/gb/cygpath" <<'GB'
#!/bin/sh
mode=$1; p=$2
case $mode in -w) printf 'C:\\fake%s\n' "$(printf '%s' "$p" | tr / '\\')" ;; -m) printf 'C:/fake%s\n' "$p" ;; *) printf '%s\n' "$p" ;; esac
GB
chmod +x "$tmp/gb/uname" "$tmp/gb/cygpath"
set +e
PATH="$tmp/gb:$tmp/bin:$REALPATH" bash "$RUN" --dir "$W" -- 'echo gb' > "$tmp/out" 2> "$tmp/err"
rc=$?
set -e
[ "$rc" = 0 ] && [ "$(cat "$tmp/out")" = gb ] || fail "git bash run: exit $rc: $(cat "$tmp/err")"
win=$(printf 'C:\\fake%s' "$(printf '%s' "$W" | tr / '\\')")
grep -qF -- "$win" "$FAKE_DOCKER_LOG" || fail "no mount's host side is the cygpath -w form $win"
g=$(gone_dir)
grep -qxF "bind|$win|$W|rw" "$g/mounts" || fail "the checkout is not mounted from its Windows form to its bash path: $(cat "$g/mounts")"
grep -qx -e '--user' "$FAKE_DOCKER_LOG" && fail "a Git Bash run passes --user"
grep -qx -e '--userns' "$FAKE_DOCKER_LOG" && fail "a Git Bash run passes --userns"
[ "$(grep -c '^CALL msys=' "$FAKE_DOCKER_LOG")" = "$(grep -c '^CALL msys=1$' "$FAKE_DOCKER_LOG")" ] || fail "a tool call lacks MSYS_NO_PATHCONV=1"

echo "== criterion 2: podman keeps the user id"
reset_fake; runner container '[]' podman
run --dir "$M" -- 'true'
[ "$rc" = 0 ] || fail "podman run: exit $rc: $err"
_o=$(create_args 1); grep -qxF -e '--userns' <<<"$_o" || fail "podman create has no --userns"
_o=$(create_args 1); grep -qxF keep-id <<<"$_o" || fail "podman create has no keep-id"

echo "== criterion 2: --in and --out hand the command copies"
reset_fake; runner container
printf 'hostcontent' > "$tmp/infile"; printf 'old' > "$tmp/outfile"
run --dir "$M" --in NIGHTMILL_X="$tmp/infile" --out NIGHTMILL_Y="$tmp/outfile" -- 'cat "$NIGHTMILL_X"; echo " more" >> "$NIGHTMILL_X"; echo new > "$NIGHTMILL_Y"'
[ "$rc" = 0 ] || fail "in/out: exit $rc: $err"
[ "$out" = "hostcontent" ] || fail "the command did not read its --in copy: '$out'"
[ "$(cat "$tmp/infile")" = hostcontent ] || fail "a change to the --in copy reached the host file"
[ "$(cat "$tmp/outfile")" = new ] || fail "what the command wrote to --out did not replace the file: '$(cat "$tmp/outfile")'"
_o=$(create_args 1); grep -qxF 'NIGHTMILL_X=/nightmill-run/in/NIGHTMILL_X' <<<"$_o" || fail "the --in variable is not /nightmill-run/in/NIGHTMILL_X"
_o=$(create_args 1); grep -qxF 'NIGHTMILL_Y=/nightmill-run/out/NIGHTMILL_Y' <<<"$_o" || fail "the --out variable is not /nightmill-run/out/NIGHTMILL_Y"
[ "$(cat "$FAKE_DOCKER_STATE/staged/in/NIGHTMILL_X")" = hostcontent ] || fail "the staging folder has no copy of the --in file"
grep -qF -- "$tmp/infile" "$tmp/create" && fail "a host path of the --in file reached the create call"
grep -qF -- "$tmp/infile" <(create_args 1) && fail "a host path of the --in file is in the create call"
grep -qF -- "$tmp/outfile" <(create_args 1) && fail "a host path of the --out file is in the create call"
# a failing copy back keeps the exit code and says so in one line
reset_fake; runner container; printf 'old' > "$tmp/outfile"
export FAKE_DOCKER_FAIL=cp-out FAKE_DOCKER_MSG="copy broke"
run --dir "$M" --out NIGHTMILL_Y="$tmp/outfile" -- 'echo new > "$NIGHTMILL_Y"; exit 3'
[ "$rc" = 3 ] || fail "failing copy back: exit code $rc, expected the command's 3"
[ "$err" = "runner: NIGHTMILL_Y could not be copied back (copy broke)" ] || fail "failing copy back: standard error was '$err'"
[ "$(cat "$tmp/outfile")" = old ] || fail "a failed copy back changed the file"
unset FAKE_DOCKER_FAIL FAKE_DOCKER_MSG
# the none runner: the variables are the host paths
reset_fake; runner none
run --dir "$M" --in NIGHTMILL_X="$tmp/infile" --out NIGHTMILL_Y="$tmp/outfile" -- 'printf "%s %s" "$NIGHTMILL_X" "$NIGHTMILL_Y"'
[ "$out" = "$tmp/infile $tmp/outfile" ] || fail "none: the variables are '$out'"

echo "== criterion 2: leftovers of a killed run are removed, live ones are not"
reset_fake; runner container
(sleep 0) & dead=$!; wait "$dead" || true
mkdir -p "$FAKE_DOCKER_STATE/c/nightmill-run-$dead-abcd" "$FAKE_DOCKER_STATE/c/nightmill-run-$$-beef" "$FAKE_DOCKER_STATE/n/nightmill-net-$dead-abcd"
printf 'nightmill.runner=1\nnightmill.pid=%s\n' "$dead" > "$FAKE_DOCKER_STATE/c/nightmill-run-$dead-abcd/labels"
printf 'nightmill.runner=1\nnightmill.pid=%s\n' "$$" > "$FAKE_DOCKER_STATE/c/nightmill-run-$$-beef/labels"
printf 'nightmill.runner=1\nnightmill.pid=%s\n' "$dead" > "$FAKE_DOCKER_STATE/n/nightmill-net-$dead-abcd/labels"
run --dir "$M" -- 'true'
[ ! -d "$FAKE_DOCKER_STATE/c/nightmill-run-$dead-abcd" ] || fail "the container of a dead run is still there"
[ ! -d "$FAKE_DOCKER_STATE/n/nightmill-net-$dead-abcd" ] || fail "the network of a dead run is still there"
[ -d "$FAKE_DOCKER_STATE/c/nightmill-run-$$-beef" ] || fail "the container of a live run was removed"

echo "== criterion 3: the hosts"
reset_fake; runner container '[]'
run --dir "$M" -- 'true'
create_args 1 > "$tmp/create"
_o=$(awk '$0 == "--network" { getline; print }' "$tmp/create"); grep -qxF none <<<"$_o" || fail "hosts [] do not give --network none"
[ -z "$(calls 'network create')" ] || fail "hosts [] made a network"
[ "$(calls create | grep -c '^CALL$')" = 1 ] || fail "hosts [] started more than one container"
reset_fake; runner container '["a.example.com","*.b.example.com"]'
run --dir "$M" -- 'true'
[ "$rc" = 0 ] || fail "hosts run: exit $rc: $err"
_o=$(calls 'network create'); grep -qxF -e '--internal' <<<"$_o" || fail "no internal network was made"
[ "$(calls create | grep -c '^CALL$')" = 2 ] || fail "expected the command's container and a proxy: $(call_names | tr '\n' ' ')"
ncmd=$(cmd_container); px=""; for d in "$FAKE_DOCKER_STATE"/gone/nightmill-proxy-*; do [ -d "$d" ] && px=${d##*/}; done
[ -n "$px" ] || fail "no proxy container named nightmill-proxy-<pid>-<digits>"
want=$(printf '%s\n%s\n' '^a\.example\.com$' '\.b\.example\.com$')
found=""
for f in "$FAKE_DOCKER_STATE/gone/$px"/mnt/*/*; do
  [ -f "$f" ] && [ "$(cat "$f")" = "$want" ] && found=$f
done
[ -n "$found" ] || fail "no mounted filter file of exactly the two lines (^a\\.example\\.com\$ and \\.b\\.example\\.com\$)"
grep -qE '^HTTPS_PROXY=http://nightmill-proxy-[0-9]+-[0-9a-f]{4}:8888$' "$FAKE_DOCKER_STATE/gone/$ncmd/env" || fail "the command has no HTTPS_PROXY to the proxy: $(cat "$FAKE_DOCKER_STATE/gone/$ncmd/env")"
net=$(tr -d '\n' < "$FAKE_DOCKER_STATE/gone/$ncmd/network")
case $net in none|bridge|host|"") fail "the command's container is on the network '$net', not the internal one" ;; esac
if grep -qF "$M" "$FAKE_DOCKER_STATE/gone/$px/mounts"; then fail "the proxy mounts the checkout"; fi
reset_fake; runner container '["a b"]'
run --dir "$M" -- 'true'
[ "$rc" = 125 ] && [ "$err" = "runner: cannot start: runner.hosts entry a b is not a host name" ] || fail "host 'a b': exit $rc, '$err'"

echo "== criterion 6: a runner that cannot start says so in one line and starts nothing"
expect_cannot() { # expect_cannot <name> <the reason, or a prefix ending in "(">
  local name=$1 want=$2
  [ "$rc" = 125 ] || fail "$name: exit code $rc, expected 125 (err: $err)"
  [ -z "$out" ] || fail "$name: standard output was '$out'"
  [ "$(printf '%s' "$err" | grep -c '')" = 1 ] || fail "$name: standard error is not one line: $err"
  case $err in "runner: cannot start: $want"*) ;; *) fail "$name: standard error was '$err', expected 'runner: cannot start: $want...'" ;; esac
  [ ! -e "$tmp/started" ] || fail "$name: the command was started"
  [ -z "$(ls "$FAKE_DOCKER_STATE/c" 2>/dev/null)" ] || fail "$name: a container is left: $(ls "$FAKE_DOCKER_STATE/c")"
}
go() { rm -f "$tmp/started"; run --dir "$M" -- "touch $tmp/started"; }

reset_fake; runner container
set +e; PATH="$tmp/tools" bash "$RUN" --dir "$M" -- "touch $tmp/started" > "$tmp/out" 2> "$tmp/err"; rc=$?; set -e
out=$(cat "$tmp/out"); err=$(cat "$tmp/err"); rm -f "$tmp/started"
expect_cannot "tool missing" "runner.tool docker is not installed"
reset_fake; runner container; export FAKE_DOCKER_FAIL=version FAKE_DOCKER_MSG="daemon is down"; go
expect_cannot "version fails" "docker does not answer (daemon is down)"
reset_fake; runner container '[]' docker ""; go
expect_cannot "no image" "runner.image is not set"
reset_fake; runner vm; go
expect_cannot "unknown kind" "runner.kind vm is not a runner this version knows"
reset_fake; runner container; export FAKE_DOCKER_NO_IMAGES=1 FAKE_DOCKER_FAIL=pull FAKE_DOCKER_MSG="pull denied"; go
expect_cannot "pull fails" "the image img:1 could not be pulled (pull denied)"
reset_fake; runner container '["a.example.com"]'; export FAKE_DOCKER_NO_IMAGES=1 FAKE_DOCKER_FAIL=build FAKE_DOCKER_MSG="build broke"; go
expect_cannot "build fails" "the proxy image could not be built (build broke)"
reset_fake; runner container '["a.example.com"]'; export FAKE_DOCKER_FAIL="network create" FAKE_DOCKER_MSG="net broke"; go
expect_cannot "network fails" "the network could not be made (net broke)"
reset_fake; runner container; export FAKE_DOCKER_FAIL=create FAKE_DOCKER_MSG="create broke"; go
expect_cannot "create fails" "the container could not be created or started (create broke)"
reset_fake; runner container; export FAKE_DOCKER_FAIL=cp-in FAKE_DOCKER_MSG="cp broke"; go
expect_cannot "copy in fails" "the git data could not be copied (cp broke)"
unset FAKE_DOCKER_FAIL FAKE_DOCKER_MSG FAKE_DOCKER_NO_IMAGES
# a checkout that is not one, for every kind, before any configuration is read
for kind in none container vm; do
  reset_fake; runner "$kind"
  rm -f "$tmp/started"; run --dir "$tmp/missing" -- "touch $tmp/started"
  [ "$rc" = 125 ] && [ "$err" = "runner: cannot start: $tmp/missing is not a checkout" ] || fail "missing dir ($kind): exit $rc, '$err'"
  mkdir -p "$tmp/plain"; run --dir "$tmp/plain" -- "touch $tmp/started"
  [ "$rc" = 125 ] && [ "$err" = "runner: cannot start: $tmp/plain is not a checkout" ] || fail "plain dir ($kind): exit $rc, '$err'"
  [ ! -e "$tmp/started" ] || fail "a command was started in a folder that is not a checkout ($kind)"
  log_empty "not a checkout ($kind)"
done
# a command that exits 125 itself prints no runner line
reset_fake; runner container
run --dir "$M" -- 'exit 125'
[ "$rc" = 125 ] || fail "exit 125 of the command gave $rc"
[ -z "$err" ] || fail "a command that exits 125 itself got a line: $err"

# new-worktree.sh takes runner.kind from the base branch's configuration (decision 1), not from the working tree's
# file: the base branch says container, the main checkout's uncommitted file says none, and the warm-up still goes
# through the container tool
echo "== new-worktree.sh: runner.kind of the base branch, not of the working tree"
NW="$tmp/nw"
git init -q --bare "$NW.origin.git"
git init -q -b main "$NW"
git -C "$NW" config core.autocrlf false
mkdir -p "$NW/.claude" "$NW/client"; echo x > "$NW/client/keep.txt"
nwcfg() { # nwcfg <runner kind>
  printf '{"github":{"owner":"acme","repo":"widgets","projectNumber":1},"maintainer":{"name":"Alex"},"verification":{"check":"true"},"git":{"baseBranch":"main"},"worktrees":{"root":"../nw-wt","warmup":[{"dir":"client","command":"echo warm > warmed.txt"}]},"runner":{"kind":"%s","tool":"docker","image":"img:1","hosts":[]}}\n' "$1" > "$NW/.claude/nightmill.json"
}
nwcfg container
git -C "$NW" add -A; git -C "$NW" -c user.name=t -c user.email=t@example.invalid commit -q -m first
git -C "$NW" remote add origin "$NW.origin.git"
git -C "$NW" push -q origin main
git -C "$NW" remote set-head origin main
nwcfg none
reset_fake
set +e
out=$(cd "$NW" && PATH="$tmp/bin:$REALPATH" bash "$here/scripts/new-worktree.sh" feat/base 2>&1)
rc=$?
set -e
[ "$rc" = 0 ] || fail "new-worktree base branch: exited $rc: $out"
grep -qxF 'echo warm > warmed.txt' "$FAKE_DOCKER_LOG" || fail "new-worktree base branch: the warm-up did not go through the container tool (the working tree's kind none was read): $out"
[ -f "$tmp/nw-wt/feat-base/client/warmed.txt" ] || fail "new-worktree base branch: the warm-up did not run: $out"

echo "run.sh ok"
