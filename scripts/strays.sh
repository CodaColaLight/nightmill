#!/usr/bin/env bash
# scripts/strays.sh - the processes an earlier run of this project left behind (nightmill). The rules and the texts are in
# docs/specs/iteration-81-stray-processes.md (iteration 81, #328).
#
#   strays.sh [--porcelain]
#   strays.sh -h | --help      print the usage line on standard output and exit 0
#
# A candidate is a process whose working directory is a slot worktree <worktrees.root>/slot-<n> (or below it), or the
# main checkout (or below it) when a session started it: a Claude Code process among its ancestors, or orphaned (its
# parent pid 1, or a parent named systemd, init or launchd) with CLAUDECODE=1 in its own environment. Never the script,
# its ancestors or descendants, a Claude Code process or a zombie. A candidate at least 600 s old is a leftover when the
# first of these holds: its slot is free, not listed or its take died (no-slot); the slot's ledger has a line more than
# 60 s after its start (outlived-step); it uses at least 10% of a core with no Claude Code ancestor and, in a slot, the
# slot's agent is not running and its step is not taking (no-run); it is older than limits.minutesPerIssue (too-long).
# Processor use is measured over 1 s (two reads), memory is the resident size in MB.
#
# Output: one 'stray: process <pid>, <slot n | no slot>, running <age>, CPU <c>%, memory <m> MB, <reason>: <command>'
# per leftover and a closing line, or 'stray: none (<k> processes of this project looked at)'. --porcelain:
# 'checked TAB <k>', then per leftover 'stray TAB pid TAB slot TAB age s TAB cpu TAB MB or - TAB reason key TAB command'.
# When the system cannot give the data: 'stray: not checked: unavailable (<reason>)' ('unavailable TAB <reason>').
# Readers: Linux and Git Bash read /proc, macOS ps and lsof (unavailable when ps -E shows no environment, not even
# this script's own); another system is unavailable.
# It only reads: it stops, signals or renices nothing, and calls only slot.sh --status --porcelain (with worktrees).
# NIGHTMILL_PROCS_FIXTURE names a file of process records read instead of the system (the tests); NIGHTMILL_CLOCK_FILE
# fixes the clock (lib/ledger.sh).
# Exit code 0 listed (some or none), 1 unavailable, 2 a usage error, no checkout, no or invalid config, a failed slot
# script or an unusable fixture.
set -euo pipefail
usage_text="usage: strays.sh [--porcelain]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }
porcelain=0
case $# in
  0) ;;
  1) [ "$1" = --porcelain ] || usage; porcelain=1 ;;
  *) usage ;;
esac

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"

gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "stray: run strays.sh from inside a checkout of the project" >&2; exit 2; }
main=$(dirname "$gitdir")
cfg="$main/.claude/nightmill.json"
[ -f "$cfg" ] || { echo "stray: no $cfg (run /nightmill:init)" >&2; exit 2; }
json_load "$cfg" || exit 2
main_p=$(cd "$main" && pwd -P)

limit=180
if [ "$(json_kind limits.minutesPerIssue 2>/dev/null || true)" = number ]; then
  v=$(json_get limits.minutesPerIssue)
  if [[ "$v" =~ ^[1-9][0-9]{0,4}$ ]] && [ "$v" -le 10080 ]; then limit=$v; fi
fi

root_p=""
if json_has worktrees; then
  root_rel=$(json_get worktrees.root); root_rel=${root_rel:-"../$(basename "$main")-wt"}
  root_p=$(cd "$main/$root_rel" 2>/dev/null && pwd -P) || root_p=""
fi

sys=$(uname -s 2>/dev/null || echo unknown)
gitbash=0
case "$sys" in MINGW*|MSYS*|CYGWIN*) gitbash=1 ;; esac

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-strays.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
procs="$tmp/procs.tsv"
why=""

# read_fixture: the records of NIGHTMILL_PROCS_FIXTURE, checked (exit 2 on a bad file), or an unavailable line
read_fixture() {
  local f=$NIGHTMILL_PROCS_FIXTURE res
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then echo "stray: cannot read NIGHTMILL_PROCS_FIXTURE: $f" >&2; exit 2; fi
  res=$(LC_ALL=C awk -F '\t' -v out="$procs" '
    { sub(/\r$/, "") }
    /^#/ || $0 == "" { next }
    $1 == "unavailable" && NF >= 2 && !seen { r = $2; for (i = 3; i <= NF; i++) r = r "\t" $i; print "U\t" r; done = 1; exit }
    NF < 9 || $1 !~ /^[0-9]+$/ || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/ || $4 !~ /^[0-9]+$/ || \
      ($5 !~ /^[0-9]+$/ && $5 != "-") || $6 == "" || ($7 != "1" && $7 != "0" && $7 != "-") || $8 == "" {
      print "B\t" NR; done = 1; exit
    }
    { seen = 1; print > out }
    END { if (!done) print "K" }' "$f") || { echo "stray: cannot read NIGHTMILL_PROCS_FIXTURE: $f" >&2; exit 2; }
  : >> "$procs"
  case "$res" in
    U*) why=${res#U$'\t'}; return 1 ;;
    B*) echo "stray: NIGHTMILL_PROCS_FIXTURE line ${res#B$'\t'} is not a process record" >&2; exit 2 ;;
  esac
  return 0
}

# uptime_cs: the first field of /proc/uptime in hundredths of a second
uptime_cs() {
  local u a b
  read -r u _ < /proc/uptime || return 1
  a=${u%%.*}; b=${u#*.}; [ "$b" != "$u" ] || b=0
  b="${b}00"; b=${b:0:2}
  [[ "$a" =~ ^[0-9]+$ ]] && [[ "$b" =~ ^[0-9]+$ ]] || return 1
  echo $((10#$a * 100 + 10#$b))
}

# read_proc: Linux and Git Bash, from /proc
read_proc() {
  local btime="" a b tck up1 up2 dwall f line p rest t c start w cmd rss k e=""
  local -a t1=() ppid_of=() name_of=() cmd_of=() cwd_of=() st_of=() cpu_of=() start_of=() pids=()
  [ -r /proc/self/stat ] || { why="/proc cannot be read"; return 1; }
  while read -r a b _; do if [ "$a" = btime ]; then btime=$b; fi; done < /proc/stat 2>/dev/null || true
  [[ "$btime" =~ ^[0-9]+$ ]] || { why="/proc cannot be read"; return 1; }
  tck=$(getconf CLK_TCK 2>/dev/null) || tck=100
  [[ "$tck" =~ ^[1-9][0-9]*$ ]] || tck=100
  up1=$(uptime_cs) || { why="/proc cannot be read"; return 1; }
  for f in /proc/[0-9]*/stat; do
    { read -r line < "$f"; } 2>/dev/null || continue
    p=${line%% *}; rest=${line##*) }
    # shellcheck disable=SC2086
    set -- $rest
    [ $# -ge 20 ] || continue
    t1[p]=$(( ${12} + ${13} ))
  done
  sleep 1
  up2=$(uptime_cs) || { why="/proc cannot be read"; return 1; }
  dwall=$((up2 - up1)); [ "$dwall" -gt 0 ] || dwall=100
  for f in /proc/[0-9]*/stat; do
    { read -r line < "$f"; } 2>/dev/null || continue
    p=${line%% *}; rest=${line##*) }
    [ -n "${t1[p]+x}" ] || continue
    # shellcheck disable=SC2086
    set -- $rest
    [ $# -ge 20 ] || continue
    t=$(( ${12} + ${13} - t1[p] )); [ "$t" -ge 0 ] || t=0
    c=$(( (t * 20000 + tck * dwall) / (2 * tck * dwall) ))
    start=$(( btime + ${20} / tck ))
    w=${line#*(}; w=${w%) *}
    pids+=("$p"); ppid_of[p]=$2; st_of[p]=$1; cpu_of[p]=$c; start_of[p]=$start; name_of[p]=$w
    cmd=""
    { while IFS= read -r -d '' w || [ -n "$w" ]; do cmd="$cmd${cmd:+ }$w"; w=""; done < "/proc/$p/cmdline"; } 2>/dev/null || true
    cmd=${cmd//[[:cntrl:]]/}
    [ -n "$cmd" ] || cmd="[${name_of[p]//[[:cntrl:]]/}]"
    cmd_of[p]=$cmd
  done
  # the working directories, in one call (a directory that cannot be read is left out)
  while IFS=$'\t' read -r f w; do
    p=${f#/proc/}; p=${p%/cwd}
    [[ "$p" =~ ^[0-9]+$ ]] && [ -n "$w" ] && cwd_of[p]=$w
  done < <(find /proc/[0-9]*/cwd -maxdepth 0 -printf '%p\t%l\n' 2>/dev/null || true)
  for p in "${pids[@]}"; do
    w=${cwd_of[p]:-}; rss="-"; k="-"
    case "$w" in
      "$main_p"|"$main_p"/*|"$root_p"/slot-*)
        if [ -n "$w" ]; then
          { while read -r a b _; do if [ "$a" = VmRSS: ]; then rss=$b; fi; done < "/proc/$p/status"; } 2>/dev/null || true
          if [[ "$rss" =~ ^[0-9]+$ ]]; then rss=$(( (rss * 1024 + 500000) / 1000000 )); else rss="-"; fi
          case "$w" in
            "$main_p"|"$main_p"/*)
              # the Claude Code mark (whether it counts is the rule's, lib/strays.awk: only for an orphan)
              if { : < "/proc/$p/environ"; } 2>/dev/null; then
                k=0
                { while IFS= read -r -d '' e || [ -n "$e" ]; do
                    if [ "$e" = CLAUDECODE=1 ]; then k=1; break; fi
                    e=""
                  done < "/proc/$p/environ"; } 2>/dev/null || true
              fi ;;
          esac
        fi ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$p" "${ppid_of[p]}" "${start_of[p]}" "${cpu_of[p]}" "$rss" \
      "${st_of[p]}" "$k" "${w//[[:cntrl:]]/}" "${cmd_of[p]}"
  done > "$procs"
  return 0
}

# read_ps: macOS, from ps (twice, 1 s apart), lsof (the working directories) and ps -E (the mark)
read_ps() {
  local now
  ps -A -o pid= -o ppid= -o state= -o etime= -o time= -o rss= -o command= > "$tmp/ps1" 2>/dev/null || true
  sleep 1
  ps -A -ww -o pid= -o ppid= -o state= -o etime= -o time= -o rss= -o command= > "$tmp/ps2" 2>/dev/null || true
  now=$(date +%s)
  [ -s "$tmp/ps1" ] && [ -s "$tmp/ps2" ] || { why="ps gave no process list"; return 1; }
  : > "$tmp/cwd"
  if command -v lsof >/dev/null 2>&1; then lsof -a -d cwd -F pn > "$tmp/cwd" 2>/dev/null || true; fi
  [ -s "$tmp/cwd" ] || { why="lsof gave no working directories"; return 1; }
  ps -E -ww -A -o pid= -o command= > "$tmp/env" 2>/dev/null || : > "$tmp/env"
  # the probe: this script's own environment (it has PATH); when ps -E does not show it, no mark can be read
  LC_ALL=C awk -v me="$$" '{ sub(/^ +/, "") } $1 == me { for (i = 2; i <= NF; i++) if ($i ~ /^PATH=/) f = 1 } END { exit !f }' \
    "$tmp/env" || { why="ps -E shows no process environment, so the CLAUDECODE=1 mark cannot be read"; return 1; }
  LC_ALL=C awk -v now="$now" -v P1="$tmp/ps1" -v CW="$tmp/cwd" -v EN="$tmp/env" '
    function secs(s,   d, n, i, a, t) {
      d = 0; if (index(s, "-")) { d = substr(s, 1, index(s, "-") - 1) + 0; s = substr(s, index(s, "-") + 1) }
      n = split(s, a, ":"); t = 0
      for (i = 1; i <= n; i++) t = t * 60 + a[i]
      return d * 86400 + t
    }
    function parse(l, r,   x) {
      sub(/^ +/, "", l)
      x = split(l, r, " ")
      r["cmd"] = l
      for (x = 1; x <= 6; x++) sub(/^[^ ]+ +/, "", r["cmd"])
    }
    BEGIN {
      while ((getline l < P1) > 0) { parse(l, r); t1[r[1]] = secs(r[5]) }
      while ((getline l < CW) > 0) {
        if (substr(l, 1, 1) == "p") cur = substr(l, 2)
        else if (substr(l, 1, 1) == "n" && cur != "") cwd[cur] = substr(l, 2)
      }
      while ((getline l < EN) > 0) {
        sub(/^ +/, "", l); x = split(l, w, " ")
        mk[w[1]] = 0
        for (i = 2; i <= x; i++) if (w[i] == "CLAUDECODE=1") mk[w[1]] = 1
      }
    }
    {
      parse($0, r)
      if (!(r[1] in t1)) next
      c = int((secs(r[5]) - t1[r[1]]) * 100 + 0.5); if (c < 0) c = 0
      mb = (r[6] ~ /^[0-9]+$/ ? int((r[6] * 1024 + 500000) / 1000000) : "-")
      m = (r[1] in mk ? mk[r[1]] : "-")
      cm = r["cmd"]; gsub(/\t/, " ", cm)
      printf "%s\t%s\t%d\t%d\t%s\t%s\t%s\t%s\t%s\n", r[1], r[2], now - secs(r[4]), c, mb, substr(r[3], 1, 1), m, cwd[r[1]], cm
    }' "$tmp/ps2" > "$procs"
  return 0
}

rc=0
if [ -n "${NIGHTMILL_PROCS_FIXTURE:-}" ]; then
  read_fixture || rc=1
else
  case "$sys" in
    Linux|MINGW*|MSYS*|CYGWIN*) read_proc || rc=1 ;;
    Darwin) read_ps || rc=1 ;;
    *) why="no reading for this system ($sys)"; rc=1 ;;
  esac
fi

if [ "$porcelain" = 0 ] && [ "$gitbash" = 1 ]; then
  echo "stray: note: Git Bash shows only processes it started, and a process started by Claude Code shows the parent 1"
fi
if [ "$rc" = 1 ]; then
  if [ "$porcelain" = 1 ]; then printf 'unavailable\t%s\n' "$why"; else echo "stray: not checked: unavailable ($why)"; fi
  exit 1
fi

: > "$tmp/slots.tsv"
if json_has worktrees; then
  bash "$here/slot.sh" --status --porcelain > "$tmp/slots.tsv" 2> "$tmp/err" || {
    echo "stray: slot.sh failed: $(tr '\n' ' ' < "$tmp/err" | sed 's/ *$//')" >&2; exit 2
  }
fi
ledger=""
if [ -n "$root_p" ] && [ -f "$root_p/.slots/ledger.tsv" ]; then ledger="$root_p/.slots/ledger.tsv"; fi

ledger_clock
# shellcheck disable=SC2154
LC_ALL=C awk -v SELF="$$" -v MAIN="$main_p" -v ROOT="$root_p" -v SLOTS="$tmp/slots.tsv" -v LEDGER="$ledger" \
  -v NOW="$ledger_s" -v LIMIT="$limit" -v PORCELAIN="$porcelain" -f "$here/lib/strays.awk" "$procs"
