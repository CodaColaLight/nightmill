#!/usr/bin/env bash
# shellcheck disable=SC2154
# scripts/lib/runner-container.sh - the container runner of scripts/run.sh (nightmill, iteration 156, #734): the
# command line runs in a Docker or Podman container that sees only the checkout (and a throwaway copy of its git
# data), gets no credential of the machine and reaches only the hosts of runner.hosts. The rules are decisions 4 to 8
# of docs/specs/iteration-156-token-free-runner.md. Sourced by run.sh, which sets:
#   dir cdrel cmdline              the checkout (absolute), the folder in it, the command line
#   in_names in_files              the --in pairs; out_names out_files the --out pairs
#   rk_tool rk_image rk_hosts      runner.tool, runner.image, runner.hosts (one entry per line, rk_nhosts entries)
#   RUN_DIR                        the folder of run.sh
# and calls runner_container_run, whose return value is the exit code of run.sh. A runner that cannot start prints one
# line "runner: cannot start: <reason>" and returns 125 (it exits 125 itself, through the EXIT trap's clean-up).
#
# Every container and network carries the labels nightmill.runner=1 and nightmill.pid=<pid of run.sh>, and a name
# nightmill-run-<pid>-<hex>, nightmill-proxy-<pid>-<hex>, nightmill-net-<pid>-<hex> or (podman)
# nightmill-out-<pid>-<hex>; a run removes those of a pid
# that is no longer alive before it makes anything (decision 7).
# Portability: bash 3.2 and Git Bash (MSYS_NO_PATHCONV=1 on every tool call, cygpath -w for every host side).

RC_MARK='nightmill-run: the command starts'
RC_HOST_RE='^(\*\.)?[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$'
# The prelude (decision 6): in a main checkout the tmpfs over .git is filled from the copy; then the command runs.
# The tmpfs is the only .git folder that is empty, so a folder that already holds git data is never written.
# (one line: a container tool's argument stays one argument in every log and on every system)
# shellcheck disable=SC2016
RC_PRELUDE='printf "%s\n" "nightmill-run: the command starts" >&2; if [ -d .git ] && [ -z "$(ls -A .git 2>/dev/null)" ]; then if ! m=$(cp -a /nightmill-run/git/. .git/ 2>&1); then printf "runner: cannot start: the git data could not be placed (%s)\n" "$(printf "%s\n" "$m" | head -n 1)" >&2; exit 125; fi; fi; cd "$1" && exec bash -c "$2"'

rc_gb=0; rc_name=""; rc_proxy=""; rc_net=""; rc_out=""; rc_tmp=""; rc_running=0

rc_tool() { if [ "$rc_gb" = 1 ]; then MSYS_NO_PATHCONV=1 "$rk_tool" "$@"; else "$rk_tool" "$@"; fi; }
# rc_host <path>: the host side of a mount or a copy
rc_host() { if [ "$rc_gb" = 1 ]; then cygpath -w "$1"; else printf '%s\n' "$1"; fi; }
# rc_first <text> <code>: the first line of a message, or "exit <code>" when there is none
rc_first() { local l=${1%%$'\n'*}; l=${l%$'\r'}; [ -n "$l" ] || l="exit $2"; printf '%s' "$l"; }
rc_cannot() { printf 'runner: cannot start: %s\n' "${1//$'\n'/ }" >&2; exit 125; }

rc_cleanup() {
  [ -z "$rc_name" ] || rc_tool rm -f "$rc_name" >/dev/null 2>&1 || true
  [ -z "$rc_proxy" ] || rc_tool rm -f "$rc_proxy" >/dev/null 2>&1 || true
  [ -z "$rc_net" ] || rc_tool network rm "$rc_net" >/dev/null 2>&1 || true
  [ -z "$rc_out" ] || rc_tool network rm "$rc_out" >/dev/null 2>&1 || true
  [ -z "$rc_tmp" ] || rm -rf "$rc_tmp"
  rc_name=""; rc_proxy=""; rc_net=""; rc_out=""; rc_tmp=""
}
rc_signal() {
  if [ "$rc_running" = 1 ] && [ -n "$rc_name" ]; then rc_tool kill "$rc_name" >/dev/null 2>&1 || true; fi
  exit "$1"
}

# rc_leftovers: remove the containers and networks of runs whose pid is not alive (decision 7); failures are ignored
rc_leftovers() {
  local n pid re='^nightmill-[a-z]+-([0-9]+)-[0-9a-f]{4}$'
  while IFS= read -r n; do
    n=${n%$'\r'}
    [[ $n =~ $re ]] || continue
    pid=${BASH_REMATCH[1]}
    kill -0 "$pid" 2>/dev/null && continue
    rc_tool rm -f "$n" >/dev/null 2>&1 || true
  done < <(rc_tool ps -a --filter label=nightmill.runner=1 --format '{{.Names}}' 2>/dev/null)
  while IFS= read -r n; do
    n=${n%$'\r'}
    [[ $n =~ $re ]] || continue
    pid=${BASH_REMATCH[1]}
    kill -0 "$pid" 2>/dev/null && continue
    rc_tool network rm "$n" >/dev/null 2>&1 || true
  done < <(rc_tool network ls --filter label=nightmill.runner=1 --format '{{.Name}}' 2>/dev/null)
}

# rc_stage <T> <checkout path in the container>: the git data, the --in and --out copies (decision 4)
rc_stage() {
  local t=$1 cpath=$2 msg fmt v k r url fetch head idx i
  msg=$(git -C "$dir" bundle create "$t/repo.bundle" HEAD --branches --remotes --tags 2>&1) || { printf '%s' "$msg"; return 1; }
  fmt=$(git -C "$dir" config --get extensions.objectFormat 2>/dev/null) || fmt=""
  if [ -n "$fmt" ]; then
    msg=$(git init -q --bare "--object-format=$fmt" "$t/git" 2>&1) || { printf '%s' "$msg"; return 1; }
  else
    msg=$(git init -q --bare "$t/git" 2>&1) || { printf '%s' "$msg"; return 1; }
  fi
  rm -rf "$t/git/hooks"
  msg=$( (cd "$t/git" && MSYS_NO_PATHCONV=1 git fetch -q ../repo.bundle '+refs/*:refs/*' HEAD) 2>&1) || { printf '%s' "$msg"; return 1; }
  rm -f "$t/repo.bundle" "$t/git/FETCH_HEAD"
  if head=$(git -C "$dir" symbolic-ref -q HEAD 2>/dev/null); then
    printf 'ref: %s\n' "$head" > "$t/git/HEAD"
  else
    head=$(git -C "$dir" rev-parse HEAD 2>&1) || { printf '%s' "$head"; return 1; }
    printf '%s\n' "$head" > "$t/git/HEAD"
  fi
  idx=$(git -C "$dir" rev-parse --path-format=absolute --git-path index 2>/dev/null) || idx=""
  if [ -n "$idx" ] && [ -f "$idx" ]; then cp "$idx" "$t/git/index" || { printf 'the index could not be copied'; return 1; }; fi
  # the configuration: only the keys of decision 4
  rm -f "$t/git/config"; : > "$t/git/config"
  rc_cfg() { msg=$(git config -f "$t/git/config" "$@" 2>&1) || { printf '%s' "$msg"; return 1; }; }
  v=$(git -C "$dir" config --get core.repositoryformatversion 2>/dev/null) || v=0
  rc_cfg core.repositoryformatversion "${v:-0}" || return 1
  rc_cfg core.bare false || return 1
  rc_cfg core.worktree "$cpath" || return 1
  for k in autocrlf eol safecrlf filemode symlinks ignorecase precomposeunicode; do
    v=$(git -C "$dir" config --get "core.$k" 2>/dev/null) || continue
    rc_cfg "core.$k" "$v" || return 1
  done
  while IFS= read -r i; do
    [ -n "$i" ] || continue
    k=${i%% *}; v=${i#* }; [ "$k" != "$i" ] || v=""
    case $k in extensions.worktreeconfig) continue ;; esac
    rc_cfg "$k" "$v" || return 1
  done < <(git -C "$dir" config --local --get-regexp '^extensions\.' 2>/dev/null)
  while IFS= read -r r; do
    [ -n "$r" ] || continue
    url=$(git -C "$dir" config --get "remote.$r.url" 2>/dev/null) || url=""
    if [ -n "$url" ]; then
      if [[ $url =~ ^([A-Za-z][A-Za-z0-9+.-]*://)[^/]*@(.*)$ ]]; then url="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
      elif [[ $url =~ ^[^/:@]+@([^/:]+:.*)$ ]]; then url=${BASH_REMATCH[1]}
      fi
      rc_cfg "remote.$r.url" "$url" || return 1
    fi
    while IFS= read -r fetch; do
      [ -n "$fetch" ] || continue
      rc_cfg --add "remote.$r.fetch" "$fetch" || return 1
    done < <(git -C "$dir" config --get-all "remote.$r.fetch" 2>/dev/null)
  done < <(git -C "$dir" remote 2>/dev/null)
  # the copies of --in and --out
  mkdir -p "$t/in" "$t/out" || { printf 'the folders in and out could not be made'; return 1; }
  chmod 1777 "$t/out" 2>/dev/null || true
  i=0
  while [ "$i" -lt ${#in_names[@]} ]; do
    if [ -f "${in_files[i]}" ]; then cp "${in_files[i]}" "$t/in/${in_names[i]}" || { printf '%s could not be copied' "${in_names[i]}"; return 1; }; fi
    i=$((i + 1))
  done
  i=0
  while [ "$i" -lt ${#out_names[@]} ]; do
    if [ -f "${out_files[i]}" ]; then cp "${out_files[i]}" "$t/out/${out_names[i]}" || { printf '%s could not be copied' "${out_names[i]}"; return 1; }; fi
    chmod 666 "$t/out/${out_names[i]}" 2>/dev/null || true
    i=$((i + 1))
  done
  chmod -R a+rX "$t" 2>/dev/null || true
  return 0
}

# rc_proxy_files <folder>: tinyproxy's configuration and the filter of runner.hosts (decision 5)
rc_proxy_files() {
  local d=$1 h n
  {
    printf 'Port 8888\nTimeout 600\nLogLevel Warning\nMaxClients 100\n'
    printf 'FilterDefaultDeny Yes\nFilterExtended Yes\nFilterURLs No\nFilter "/etc/nightmill-proxy/filter"\nConnectPort 443\n'
  } > "$d/tinyproxy.conf" || return 1
  : > "$d/filter" || return 1
  while IFS= read -r h; do
    case $h in
      '*.'*) n=${h#\*.}; printf '\\.%s$\n' "${n//./\\.}" ;;
      *) printf '^%s$\n' "${h//./\\.}" ;;
    esac
  done <<< "${rk_hosts%$'\n'}" >> "$d/filter" || return 1
  chmod 755 "$d"; chmod 644 "$d/tinyproxy.conf" "$d/filter"
}

runner_container_run() {
  local h msg rc hex cpath pver pimage t mounts envs user net started code i tmpf out_ok line
  case $(uname -s 2>/dev/null) in MINGW*|MSYS*) rc_gb=1 ;; esac

  # the checks of decision 8
  case $rk_tool in docker|podman) ;; *) rc_cannot "runner.tool $rk_tool is not a container tool this version knows" ;; esac
  command -v "$rk_tool" >/dev/null 2>&1 || rc_cannot "runner.tool $rk_tool is not installed"
  rc=0; msg=$(rc_tool version 2>&1 >/dev/null </dev/null) || rc=$?
  [ "$rc" = 0 ] || rc_cannot "$rk_tool does not answer ($(rc_first "$msg" "$rc"))"
  [ -n "$rk_image" ] || rc_cannot "runner.image is not set"
  if [ "$rk_nhosts" -gt 0 ]; then
    while IFS= read -r h; do
      [[ $h =~ $RC_HOST_RE ]] || rc_cannot "runner.hosts entry $h is not a host name"
    done <<< "${rk_hosts%$'\n'}"
  fi

  trap 'rc_cleanup' EXIT
  trap 'rc_signal 130' INT
  trap 'rc_signal 143' TERM

  rc_leftovers

  # the image
  if ! rc_tool image inspect "$rk_image" >/dev/null 2>&1 </dev/null; then
    rc=0; msg=$(rc_tool pull "$rk_image" 2>&1 >/dev/null </dev/null) || rc=$?
    [ "$rc" = 0 ] || rc_cannot "the image $rk_image could not be pulled ($(rc_first "$msg" "$rc"))"
  fi

  hex=$(printf '%04x' $(( (RANDOM * 2 + RANDOM) % 65536 )))
  rc_name="nightmill-run-$$-$hex"
  cpath=$dir
  if [ "$rc_gb" = 1 ]; then
    case $cpath in [A-Za-z]:*) cpath=$(cygpath -u "$cpath") ;; esac
  fi
  cpath=${cpath%/}
  [ -n "$cpath" ] || cpath=/

  rc_tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-run.XXXXXX") || { rc_name=""; rc_cannot "the git data could not be copied (cannot make a temporary folder)"; }
  t="$rc_tmp/stage"
  mkdir -p "$t" "$rc_tmp/dotgit" || rc_cannot "the git data could not be copied (cannot make a temporary folder)"
  chmod 755 "$rc_tmp" "$t" 2>/dev/null || true
  rc=0; msg=$(rc_stage "$t" "$cpath") || rc=$?
  [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the git data could not be copied ($(rc_first "$msg" "$rc"))"; }

  # the hosts: the proxy image, the internal network and the proxy (decision 5)
  if [ "$rk_nhosts" -gt 0 ]; then
    pver=$(sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$RUN_DIR/../.claude-plugin/plugin.json" 2>/dev/null | head -n 1)
    pimage="nightmill-proxy:${pver:-0}"
    if ! rc_tool image inspect "$pimage" >/dev/null 2>&1 </dev/null; then
      rc=0
      msg=$(rc_tool build -q -t "$pimage" -f "$(rc_host "$RUN_DIR/../templates/runner/proxy.Dockerfile")" "$(rc_host "$RUN_DIR/../templates/runner")" 2>&1 >/dev/null </dev/null) || rc=$?
      [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the proxy image could not be built ($(rc_first "$msg" "$rc"))"; }
    fi
    mkdir -p "$rc_tmp/proxy" && rc_proxy_files "$rc_tmp/proxy" || { rc_name=""; rc_cannot "the proxy could not be configured"; }
    rc=0; msg=$(rc_tool network create --internal --label nightmill.runner=1 --label "nightmill.pid=$$" "nightmill-net-$$-$hex" 2>&1 >/dev/null </dev/null) || rc=$?
    [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the network could not be made ($(rc_first "$msg" "$rc"))"; }
    rc_net="nightmill-net-$$-$hex"
    rc_proxy="nightmill-proxy-$$-$hex"
    # The proxy's way out. Docker: its default network, bridge. Podman: its default network, podman, has no DNS, and
    # once the proxy joins the internal network its only resolver is that network's aardvark-dns, which answers no
    # name outside it unless the container is also on a network with DNS that is not internal; so the proxy gets such
    # a network of its own, which reaches out like the default one.
    local defnet=bridge
    if [ "$rk_tool" = podman ]; then
      rc=0; msg=$(rc_tool network create --label nightmill.runner=1 --label "nightmill.pid=$$" "nightmill-out-$$-$hex" 2>&1 >/dev/null </dev/null) || rc=$?
      [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the network could not be made ($(rc_first "$msg" "$rc"))"; }
      rc_out="nightmill-out-$$-$hex"
      defnet=$rc_out
    fi
    rc=0
    msg=$(rc_tool create --name "$rc_proxy" --label nightmill.runner=1 --label "nightmill.pid=$$" \
      --cap-drop ALL --security-opt no-new-privileges --user 65534:65534 --network "$defnet" \
      --mount "type=bind,src=$(rc_host "$rc_tmp/proxy"),dst=/etc/nightmill-proxy,readonly" "$pimage" 2>&1 >/dev/null </dev/null) || rc=$?
    [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the container could not be created or started ($(rc_first "$msg" "$rc"))"; }
    rc=0; msg=$(rc_tool network connect "$rc_net" "$rc_proxy" 2>&1 >/dev/null </dev/null) || rc=$?
    [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the network could not be made ($(rc_first "$msg" "$rc"))"; }
    rc=0; msg=$(rc_tool start "$rc_proxy" 2>&1 >/dev/null </dev/null) || rc=$?
    [ "$rc" = 0 ] || { rc_name=""; rc_cannot "the container could not be created or started ($(rc_first "$msg" "$rc"))"; }
    net=$rc_net
  else
    net=none
  fi

  # the command's container (decision 4)
  # Podman copies what lies under a tmpfs into it (tmpcopyup) unless told not to: over .git that would hand the
  # container the host's git directory, its configuration and credentials included. Docker never copies up and does
  # not know the option.
  local tmpfs_opt=""
  [ "$rk_tool" != podman ] || tmpfs_opt=",notmpcopyup"
  mounts=(--mount "type=bind,src=$(rc_host "$dir"),dst=$cpath")
  if [ -f "$dir/.git" ]; then
    printf 'gitdir: /nightmill-run/git\n' > "$rc_tmp/dotgit/git" && chmod 644 "$rc_tmp/dotgit/git"
    mounts+=(--mount "type=bind,src=$(rc_host "$rc_tmp/dotgit/git"),dst=$cpath/.git,readonly")
  elif [ -d "$dir/.git" ]; then
    mounts+=(--mount "type=tmpfs,dst=$cpath/.git,tmpfs-mode=1777$tmpfs_opt")
  fi
  mounts+=(--mount "type=tmpfs,dst=/tmp,tmpfs-mode=1777$tmpfs_opt")
  envs=(--env HOME=/tmp/home --env GIT_CONFIG_COUNT=1 --env GIT_CONFIG_KEY_0=safe.directory --env 'GIT_CONFIG_VALUE_0=*')
  [ -z "${LANG+x}" ] || envs+=(--env "LANG=$LANG")
  [ -z "${LC_ALL+x}" ] || envs+=(--env "LC_ALL=$LC_ALL")
  [ -z "${TZ+x}" ] || envs+=(--env "TZ=$TZ")
  [ -z "${TERM+x}" ] || envs+=(--env "TERM=$TERM")
  i=0
  while [ "$i" -lt ${#in_names[@]} ]; do envs+=(--env "${in_names[i]}=/nightmill-run/in/${in_names[i]}"); i=$((i + 1)); done
  i=0
  while [ "$i" -lt ${#out_names[@]} ]; do envs+=(--env "${out_names[i]}=/nightmill-run/out/${out_names[i]}"); i=$((i + 1)); done
  if [ "$net" != none ]; then
    for v in HTTP_PROXY HTTPS_PROXY http_proxy https_proxy; do envs+=(--env "$v=http://$rc_proxy:8888"); done
    envs+=(--env "NO_PROXY=localhost,127.0.0.1" --env "no_proxy=localhost,127.0.0.1")
  fi
  user=()
  if [ "$rc_gb" != 1 ]; then
    if [ "$rk_tool" = podman ]; then user=(--userns keep-id); else user=(--user "$(id -u):$(id -g)"); fi
  fi
  local target=$cpath
  [ -z "$cdrel" ] || target="$cpath/$cdrel"
  rc=0
  msg=$(rc_tool create --name "$rc_name" --label nightmill.runner=1 --label "nightmill.pid=$$" \
    --cap-drop ALL --security-opt no-new-privileges --init ${user[@]+"${user[@]}"} --network "$net" \
    --workdir "$cpath" "${mounts[@]}" "${envs[@]}" \
    "$rk_image" bash -c "$RC_PRELUDE" nightmill-run "$target" "$cmdline" 2>&1 >/dev/null </dev/null) || rc=$?
  if [ "$rc" != 0 ]; then
    rc_name=""
    rc_cannot "the container could not be created or started ($(rc_first "$msg" "$rc"))"
  fi
  rc=0; msg=$(rc_tool cp -a "$(rc_host "$t")$( [ "$rc_gb" = 1 ] && printf '\\.' || printf '/.')" "$rc_name:/nightmill-run" 2>&1 >/dev/null </dev/null) || rc=$?
  [ "$rc" = 0 ] || rc_cannot "the git data could not be copied ($(rc_first "$msg" "$rc"))"

  # the run: standard error passes a filter that drops the tool's own lines before the prelude's mark
  : > "$rc_tmp/started"; rm -f "$rc_tmp/started"
  rc_filter() {
    local l buf=""
    while IFS= read -r l; do
      if [ "$l" = "$RC_MARK" ]; then : > "$rc_tmp/started"; exec cat; fi
      buf="$buf$l"$'\n'
    done
    printf '%s' "$buf" > "$rc_tmp/start.err"
  }
  rc_running=1
  { rc_tool start --attach "$rc_name" 2>&1 1>&3 3>&- </dev/null | rc_filter >&2; } 3>&1 &
  wait $! 2>/dev/null
  rc_running=0
  rc=0; line=$(rc_tool inspect --format '{{.State.ExitCode}} {{.State.StartedAt}}' "$rc_name" 2>&1 </dev/null) || rc=$?
  line=${line%$'\r'}
  code=${line%% *}; started=${line#* }
  if [ "$rc" != 0 ] || [ ! -e "$rc_tmp/started" ] || case $started in 0001-01-01*) true ;; *) false ;; esac || ! [[ $code =~ ^[0-9]+$ ]]; then
    msg=$(cat "$rc_tmp/start.err" 2>/dev/null)
    [ -n "$msg" ] || [ "$rc" = 0 ] || msg=$line
    rc_cannot "the container could not be created or started ($(rc_first "$msg" "${code:-1}"))"
  fi

  # the --out files the command left
  i=0
  while [ "$i" -lt ${#out_names[@]} ]; do
    tmpf=$(mktemp "$(dirname "${out_files[i]}")/.nightmill-run-out.XXXXXX" 2>&1) || {
      printf 'runner: %s could not be copied back (%s)\n' "${out_names[i]}" "$(rc_first "$tmpf" 1)" >&2; i=$((i + 1)); continue; }
    out_ok=0
    rc=0; msg=$(rc_tool cp "$rc_name:/nightmill-run/out/${out_names[i]}" "$(rc_host "$tmpf")" 2>&1 </dev/null) || rc=$?
    if [ "$rc" = 0 ]; then
      msg=$(mv -f "$tmpf" "${out_files[i]}" 2>&1) && out_ok=1
      [ "$out_ok" = 1 ] || printf 'runner: %s could not be copied back (%s)\n' "${out_names[i]}" "$(rc_first "$msg" 1)" >&2
    else
      case $msg in
        *"Could not find the file"*|*"could not find the file"*|*"No such file"*|*"no such file"*|*"does not exist"*) ;;
        *) printf 'runner: %s could not be copied back (%s)\n' "${out_names[i]}" "$(rc_first "$msg" "$rc")" >&2 ;;
      esac
    fi
    rm -f "$tmpf"
    i=$((i + 1))
  done
  return "$code"
}
