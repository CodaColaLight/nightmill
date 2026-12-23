#!/usr/bin/env bash
# tests/smoke-tester-files.sh - scripts/tester-files.sh against a throwaway project with real git (iteration 117, #544;
# docs/specs/iteration-117-tester-files.md, decisions 1 to 6 and 10, and "Tests" steps 1 to 9). The script records the
# tester's files of a checkout and their content (--record), says which changed since (--check), restores the changed
# ones and nothing else (--restore) and reads the record back (--list). The project: a bare origin.git, a main checkout
# with one commit pushed, and a slot made with git worktree add on the branch feat/12-x. A git shim first on the PATH
# logs each call's arguments and runs the real git; FAKE_GIT_FAIL=<subcommand> makes the first call of that subcommand
# print "fake git: boom" and exit 128. Every call of the script runs between two snapshots of the repository (refs,
# stash, worktrees, status, indexes, every file of both working trees, the .slots folder, the records), and only what
# the call may change is allowed to differ. Needs bash and git; no network.
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TF="$here/scripts/tester-files.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-tester-files.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }
[ -f "$TF" ] || { echo "FAIL: scripts/tester-files.sh does not exist"; exit 1; }

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
export GIT_AUTHOR_NAME=acme GIT_AUTHOR_EMAIL=dev@acme.example GIT_COMMITTER_NAME=acme GIT_COMMITTER_EMAIL=dev@acme.example
REAL_GIT=$(command -v git)
export REAL_GIT
g() { "$REAL_GIT" "$@"; }
TAB=$'\t'
USAGE='usage: tester-files.sh --record --dir <dir> --issue <n> --round <k> [-- <path>...] | --check --dir <dir> --issue <n> | --restore --dir <dir> --issue <n> --base <round base> --producer implementer|fixer | --list --dir <dir> --issue <n>'

# --- the project
origin="$tmp/origin.git"
main="$tmp/main"
slot="$tmp/slot-1"
maingit="$main/.git"
slotgit="$maingit/worktrees/slot-1"
g init -q --bare -b main "$origin"
g clone -q "$origin" "$main" 2>/dev/null
g -C "$main" checkout -q -b main 2>/dev/null
mkdir -p "$main/src" "$main/tests"
printf 'readme\n' > "$main/README"
printf 'x-old\n' > "$main/src/x.sh"
printf 'b-old\n' > "$main/tests/b.test.sh"
g -C "$main" add -A
g -C "$main" commit -q -m "base"
g -C "$main" push -q origin main 2>/dev/null
BASE=$(g -C "$main" rev-parse HEAD)
g -C "$main" worktree add -q -b feat/12-x "$slot" main
mkdir -p "$tmp/.slots"
printf '{"issue":12}\n' > "$tmp/.slots/slot-1.json"

# --- the git shim
mkdir -p "$tmp/bin"
cat > "$tmp/bin/git" <<'EOF'
#!/bin/sh
[ -z "${GIT_LOG:-}" ] || printf '%s\n' "$*" >> "$GIT_LOG"
if [ -n "${FAKE_GIT_FAIL:-}" ]; then
  if [ "$1" = "-C" ]; then sub=$3; else sub=$1; fi
  if [ "$sub" = "$FAKE_GIT_FAIL" ] && [ ! -e "$FAKE_GIT_MARK" ]; then
    : > "$FAKE_GIT_MARK"
    echo "fake git: boom" >&2
    exit 128
  fi
fi
exec "$REAL_GIT" "$@"
EOF
chmod +x "$tmp/bin/git"
LOG="$tmp/git.log"
export FAKE_GIT_MARK="$tmp/fake-git.mark"

# --- snapshots
snapdir="$tmp/snap"
mkdir -p "$snapdir"
files_of() { # files_of <dir>: the cksum of every file of a working tree, but .git
  (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done)
}
snap() { # snap <name>
  local n=$1
  g -C "$main" for-each-ref --format='%(refname) %(objectname)' > "$snapdir/$n.refs"
  g -C "$main" stash list > "$snapdir/$n.stash"
  g -C "$main" worktree list --porcelain > "$snapdir/$n.wt"
  g -C "$main" status --porcelain --untracked-files=all > "$snapdir/$n.st_main"
  g -C "$slot" status --porcelain --untracked-files=all > "$snapdir/$n.st_slot"
  { [ -f "$maingit/index" ] && cksum "$maingit/index"; } > "$snapdir/$n.idx_main" 2>/dev/null
  { [ -f "$slotgit/index" ] && cksum "$slotgit/index"; } > "$snapdir/$n.idx_slot" 2>/dev/null
  files_of "$main" > "$snapdir/$n.f_main"
  files_of "$slot" > "$snapdir/$n.f_slot"
  files_of "$tmp/.slots" > "$snapdir/$n.slots"
  { for d in "$maingit/nightmill" "$slotgit/nightmill"; do
      [ -d "$d" ] && (cd "$d" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done | sed "s|\./|$(basename "$(dirname "$d")")/|")
    done; } > "$snapdir/$n.records" 2>/dev/null
  return 0
}
changed_names() { # changed_names <file a> <file b>: the paths whose cksum line differs, one per line
  diff "$1" "$2" | sed -n -E 's/^[<>] [0-9]+ [0-9]+ \.\///p' | LC_ALL=C sort -u
}
KIND=ro      # ro: nothing may change; rec: only the records; restore: HEAD's branch, the slot's index and the restored files
RESTORED=''  # the paths of the restored lines, newline separated
ANY=0        # 1: the slot's files may change anywhere (a restore that stopped half way)
verify_snap() {
  local s same allowed
  for s in refs stash wt st_main st_slot idx_main idx_slot f_main f_slot slots records; do
    cmp -s "$snapdir/before.$s" "$snapdir/after.$s" && continue
    allowed=0
    case "$KIND:$s" in
      rec:records) allowed=1 ;;
      restore:wt|restore:refs|restore:idx_slot|restore:st_slot|restore:f_slot) allowed=1 ;;
    esac
    [ "$allowed" = 1 ] || fail_ "$LABEL: $s changed, and this call may not change it"
  done
  if [ "$KIND" = restore ]; then
    if [ "$ANY" = 0 ]; then
      same=$(changed_names "$snapdir/before.f_slot" "$snapdir/after.f_slot")
      [ "$same" = "$(printf '%s\n' "$RESTORED" | LC_ALL=C sort -u)" ] || fail_ "$LABEL: the files changed were [$same], expected [$RESTORED]"
    fi
    same=$(diff "$snapdir/before.refs" "$snapdir/after.refs" | sed -n -E 's/^[<>] ([^ ]+) .*/\1/p' | LC_ALL=C sort -u)
    case "$same" in ''|refs/heads/feat/12-x) ;; *) fail_ "$LABEL: refs changed other than the branch: $same" ;; esac
  fi
  # no stray temporary file in a record folder
  for d in "$maingit/nightmill" "$slotgit/nightmill"; do
    [ -d "$d" ] || continue
    same=$(cd "$d" && find . -type f ! -name 'tester-files-*.tsv')
    [ -z "$same" ] || fail_ "$LABEL: a stray file in $d: $same"
  done
}
verify_log() { # verify_log <mode>
  local mode=$1 line sub
  [ -f "$LOG" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    case "$line" in "-C "*) ;; *) fail_ "$LABEL: a git call without -C: $line"; continue ;; esac
    sub=$(printf '%s\n' "$line" | awk '{print $3}')
    allowed_subs=" rev-parse symbolic-ref hash-object ls-tree diff cat-file merge-base reset update-index checkout-index "
    case "$allowed_subs" in
      *" $sub "*) ;;
      *) fail_ "$LABEL: a git command it must not run: $line" ;;
    esac
    case "$sub" in
      reset) case "$line" in *--hard*) fail_ "$LABEL: reset --hard: $line" ;; esac ;;
      diff) case "$line" in *--no-index*) ;; *) fail_ "$LABEL: a diff that is not --no-index: $line" ;; esac ;;
      hash-object) case "$line" in *" -w"*) [ "$mode" = --record ] || fail_ "$LABEL: hash-object -w outside --record: $line" ;; esac ;;
    esac
  done < "$LOG"
}

# T <label> <args...>: runs the script under the shim between two snapshots; sets code, out, err
T() {
  LABEL=$1
  shift
  : > "$LOG"
  rm -f "$FAKE_GIT_MARK"
  snap before
  GIT_LOG="$LOG" PATH="$tmp/bin:$PATH" bash "$TF" "$@" > "$tmp/o" 2> "$tmp/e" < /dev/null
  code=$?
  snap after
  out=$(cat "$tmp/o")
  err=$(cat "$tmp/e")
  verify_snap
  verify_log "${1:-}"
  KIND=ro
  RESTORED=''
  ANY=0
}
ck() { # ck <expected exit> <expected standard output>
  [ "$code" = "$1" ] || fail_ "$LABEL: exit $code, expected $1 (stdout: $out; stderr: $err)"
  [ "$out" = "$2" ] || fail_ "$LABEL: standard output was [$out], expected [$2]"
}
ck_usage() { # ck_usage: exit 2, the usage line on standard error, nothing on standard output
  [ "$code" = 2 ] || fail_ "$LABEL: exit $code, expected 2"
  [ -z "$out" ] || fail_ "$LABEL: standard output is not empty: $out"
  [ "$err" = "$USAGE" ] || fail_ "$LABEL: standard error was [$err], expected the usage line"
}
ck_nolog() {
  [ ! -s "$LOG" ] || fail_ "$LABEL: git ran: $(cat "$LOG")"
}

# --- the tester's files
PA=tests/a.test.sh PB=tests/b.test.sh PC=tests/run-c.sh PS='tests/with space.test.sh' PD=tests/deep/new/d.test.sh PR=tests/crlf.test.sh
reset_state() {
  g -C "$slot" switch -q feat/12-x 2>/dev/null
  g -C "$slot" reset -q --hard "$BASE"
  g -C "$slot" clean -fdxq
  g -C "$main" update-ref -d refs/remotes/origin/feat/12-x 2>/dev/null
  g -C "$main" stash clear
  g -C "$main" branch -D feat/13-y > /dev/null 2>&1
  rm -rf "$slotgit/nightmill" "$maingit/nightmill"
  return 0
}
write_files() {
  mkdir -p "$slot/tests/deep/new"
  printf 'a1\n' > "$slot/$PA"
  printf 'b-new\n' > "$slot/$PB"
  printf '#!/bin/sh\necho c\n' > "$slot/$PC"
  chmod 755 "$slot/$PC"
  printf 's1\n' > "$slot/$PS"
  printf 'd1\n' > "$slot/$PD"
  printf 'l1\r\nl2\r\n' > "$slot/$PR"
}
rec() { # rec <round> [paths]: a call of --record outside the tests' eyes (the setup of a step)
  local k=$1
  shift
  if [ $# -gt 0 ]; then
    bash "$TF" --record --dir "$slot" --issue 12 --round "$k" -- "$@" > /dev/null 2>&1 || fail_ "setup: --record --round $k failed"
  else
    bash "$TF" --record --dir "$slot" --issue 12 --round "$k" > /dev/null 2>&1 || fail_ "setup: --record --round $k failed"
  fi
}
fresh() { # fresh: the slot at the base, the six tester files written and recorded at round 0
  reset_state
  write_files
  rec 0 "$PA" "$PB" "$PC" "$PS" "$PD" "$PR"
}
blob() { g -C "$slot" hash-object -- "$1"; }
headblob() { g -C "$slot" rev-parse -q --verify "HEAD:$1" 2>/dev/null || printf 'none'; }
recfile="$slotgit/nightmill/tester-files-12.tsv"

# ---------------------------------------------------------------------------------------------------------------
echo "== 1: help and usage errors"
reset_state
T "help first" -h
ck 0 "$USAGE"; ck_nolog
T "--help first" --help
ck 0 "$USAGE"; ck_nolog
T "help last" --check --dir "$slot" --issue 12 -h
ck 0 "$USAGE"; ck_nolog
T "--help last" --restore --dir "$slot" --issue 12 --help
ck 0 "$USAGE"; ck_nolog
T "no mode" --dir "$slot" --issue 12
ck_usage; ck_nolog
T "two modes" --check --list --dir "$slot" --issue 12
ck_usage; ck_nolog
T "dir relative" --check --dir tests --issue 12
ck_usage; ck_nolog
T "dir a subfolder of the slot" --check --dir "$slot/tests" --issue 12
ck_usage
case "$(cat "$LOG")" in *push*|*hash-object*|*reset*) fail_ "dir a subfolder: more than a rev-parse ran: $(cat "$LOG")" ;; esac
T "issue 0" --check --dir "$slot" --issue 0
ck_usage; ck_nolog
T "round 1000" --record --dir "$slot" --issue 12 --round 1000
ck_usage; ck_nolog
T "base abc" --restore --dir "$slot" --issue 12 --base abc --producer fixer
ck_usage; ck_nolog
T "producer tester" --restore --dir "$slot" --issue 12 --base "$BASE" --producer tester
ck_usage; ck_nolog
T "absolute path" --record --dir "$slot" --issue 12 --round 0 -- /abs/x
ck_usage; ck_nolog
T "dotdot path" --record --dir "$slot" --issue 12 --round 0 -- ../x
ck_usage; ck_nolog
T "dot segment path" --record --dir "$slot" --issue 12 --round 0 -- a/./b
ck_usage; ck_nolog
T "tab in path" --record --dir "$slot" --issue 12 --round 0 -- "tests/a${TAB}b"
ck_usage; ck_nolog
T "flag twice" --check --dir "$slot" --dir "$slot" --issue 12
ck_usage; ck_nolog
T "flag without value" --check --issue 12 --dir
ck_usage; ck_nolog
T "unknown word" --check --dir "$slot" --issue 12 bogus
ck_usage; ck_nolog
g -C "$slot" checkout -q --detach
T "detached head" --check --dir "$slot" --issue 12
ck 2 "Stopped: tester-files.sh: $slot is not on a branch. Nothing was changed."
g -C "$slot" switch -q feat/12-x

# ---------------------------------------------------------------------------------------------------------------
echo "== 2: --record --round 0"
reset_state
write_files
KIND=rec
T "record round 0" --record --dir "$slot" --issue 12 --round 0 -- "$PA" "$PB" "$PC" "$PS" "$PD" "$PR"
ck 0 "recorded${TAB}6${TAB}6"
[ -f "$recfile" ] || fail_ "the record is not at the git-path of the slot: $recfile"
case "$recfile" in "$slot"/*|"$tmp/.slots"/*) fail_ "the record is under the slot's working tree or .slots" ;; esac
expect="nightmill tester files 1${TAB}12${TAB}feat/12-x"
for p in "$PA" "$PB" "$PC" "$PS" "$PD" "$PR"; do
  b=$(blob "$p")
  h=$(headblob "$p")
  m=100644
  # run-c.sh was made with chmod 755: its mode is what git reports for it (100755, but 100644 in a checkout that
  # keeps no executable bit, Git Bash on Windows, #638), from the source tester-files.sh reads
  if [ "$p" = "$PC" ]; then
    if [ "$h" = none ]; then m=$(g -C "$slot" diff --no-index -- /dev/null "$p" | sed -n 's/^new file mode //p')
    else m=$(g -C "$slot" ls-tree HEAD -- "$p" | cut -d' ' -f1); fi
  fi
  expect="$expect"$'\n'"$p${TAB}$b${TAB}$h${TAB}$m${TAB}$b${TAB}0${TAB}-"
  g -C "$slot" cat-file -e "$b" 2>/dev/null || fail_ "the blob of $p is not in the object store"
done
[ "$(cat "$recfile" 2>/dev/null)" = "$expect" ] || fail_ "the record's lines are not the expected ones: $(cat "$recfile" 2>/dev/null); expected: $expect"
[ "$(headblob "$PB")" != none ] || fail_ "fixture: b is not on HEAD"
# a checkout that keeps no executable bit (Git Bash on Windows): the record holds the mode git reports for the file
# as it is, 100644 here, never 100755 assumed from the fact that the test ran chmod +x
chmod 644 "$slot/$PC"
KIND=rec
T "record round 0, no executable bit" --record --dir "$slot" --issue 12 --round 0 -- "$PC"
ck 0 "recorded${TAB}1${TAB}1"
cline=$(grep -F "$PC" "$recfile")
cmode=$(g -C "$slot" diff --no-index -- /dev/null "$PC" | sed -n 's/^new file mode //p')
[ -n "$cmode" ] || cmode=100644
[ "$cline" = "$PC${TAB}$(blob "$PC")${TAB}none${TAB}$cmode${TAB}$(blob "$PC")${TAB}0${TAB}-" ] || fail_ "a file without the executable bit is not recorded with the mode git reports ($cmode): $cline"
case "$cmode" in 100644) ;; *) fail_ "fixture: git reports $cmode for a file with mode 644" ;; esac
chmod 755 "$slot/$PC"
# a missing path: exit 4, the old record unchanged
before_sum=$(cksum "$recfile")
T "record a missing path" --record --dir "$slot" --issue 12 --round 0 -- "$PA" tests/gone.test.sh
ck 4 "Stopped: the tester returned failed: it deleted tests/gone.test.sh"
[ "$(cksum "$recfile")" = "$before_sum" ] || fail_ "a missing path changed the old record"
# a round 0 with no path: a record with no file line
KIND=rec
T "record round 0, no path" --record --dir "$slot" --issue 12 --round 0
ck 0 "recorded${TAB}0${TAB}0"
[ "$(cat "$recfile")" = "nightmill tester files 1${TAB}12${TAB}feat/12-x" ] || fail_ "a record with no file holds more than its first line: $(cat "$recfile")"
# a second round 0 replaces the record
KIND=rec
T "record round 0 replaces" --record --dir "$slot" --issue 12 --round 0 -- "$PA" "$PB"
ck 0 "recorded${TAB}2${TAB}2"
[ "$(wc -l < "$recfile" | tr -d ' ')" = 3 ] || fail_ "the second round 0 did not replace the record: $(cat "$recfile")"
# a path given twice counts once
KIND=rec
T "record a path twice" --record --dir "$slot" --issue 12 --round 0 -- "$PA" "$PA"
ck 0 "recorded${TAB}1${TAB}1"

# ---------------------------------------------------------------------------------------------------------------
echo "== 3: --record --round k"
reset_state
write_files
T "round 1 without a record" --record --dir "$slot" --issue 12 --round 1 -- "$PA"
ck 3 "no record of #12 on feat/12-x in $slot"
fresh
b_orig=$(blob "$PB")
printf 'b-rev\n' > "$slot/$PB"
printf 'e1\n' > "$slot/tests/e.test.sh"
b_rev=$(blob "$PB")
e_blob=$(blob tests/e.test.sh)
KIND=rec
T "record round 2" --record --dir "$slot" --issue 12 --round 2 -- "$PB" tests/e.test.sh
ck 0 "recorded${TAB}2${TAB}7"
bline=$(grep -F "$PB" "$recfile")
[ "$bline" = "$PB${TAB}$b_rev${TAB}$(headblob "$PB")${TAB}100644${TAB}$b_orig${TAB}0${TAB}2" ] || fail_ "b's line after round 2 is wrong: $bline"
eline=$(tail -n 1 "$recfile")
[ "$eline" = "tests/e.test.sh${TAB}$e_blob${TAB}none${TAB}100644${TAB}$e_blob${TAB}2${TAB}-" ] || fail_ "e's line after round 2 is wrong: $eline"
[ "$(wc -l < "$recfile" | tr -d ' ')" = 8 ] || fail_ "the record does not hold its first line and seven files"
KIND=rec
T "record round 3, b unchanged" --record --dir "$slot" --issue 12 --round 3 -- "$PB"
ck 0 "recorded${TAB}1${TAB}7"
[ "$(grep -F "$PB" "$recfile" | awk -F'\t' '{print $7}')" = 2 ] || fail_ "an unchanged b appended a round: $(grep -F "$PB" "$recfile")"
printf 'b-rev2\n' > "$slot/$PB"
KIND=rec
T "record round 4, b revised again" --record --dir "$slot" --issue 12 --round 4 -- "$PB"
ck 0 "recorded${TAB}1${TAB}7"
[ "$(grep -F "$PB" "$recfile" | awk -F'\t' '{print $7}')" = 2,4 ] || fail_ "b's revised rounds are not 2,4: $(grep -F "$PB" "$recfile")"
[ "$(grep -F "$PB" "$recfile" | awk -F'\t' '{print $5}')" = "$b_orig" ] || fail_ "b lost its original blob"
rm -f "$slot/tests/e.test.sh"
T "record round 5, a missing file" --record --dir "$slot" --issue 12 --round 5 -- tests/e.test.sh
ck 4 "Stopped: the tester returned failed: it deleted tests/e.test.sh"

# ---------------------------------------------------------------------------------------------------------------
echo "== 4: --check"
fresh
T "check, unchanged" --check --dir "$slot" --issue 12
ck 0 ""
[ -z "$err" ] || fail_ "check, unchanged: standard error is not empty: $err"
[ ! -s "$tmp/o" ] || fail_ "check, unchanged: standard output is not empty"
# b committed as the tester wrote it
fresh
g -C "$slot" add "$PB"
g -C "$slot" commit -q -m "tester's b"
T "check, b committed as written" --check --dir "$slot" --issue 12
ck 0 ""
# the CRLF file committed and checked out again (core.autocrlf is set for this fixture only)
g -C "$main" config core.autocrlf true
fresh
g -C "$slot" add "$PR"
g -C "$slot" commit -q -m "tester's crlf"
rm -f "$slot/$PR"
g -C "$slot" checkout -q HEAD -- "$PR"
T "check, crlf checked out again" --check --dir "$slot" --issue 12
ck 0 ""
g -C "$main" config core.autocrlf false
# a record with no file
reset_state
rec 0
T "check, a record with no file" --check --dir "$slot" --issue 12
ck 0 ""
# a edited
fresh
printf 'a-edit\n' > "$slot/$PA"
T "check, a edited" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PA${TAB}edited"
# a deleted
fresh
rm -f "$slot/$PA"
T "check, a deleted" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PA${TAB}missing"
# a replaced by a folder
fresh
rm -f "$slot/$PA"
mkdir "$slot/$PA"
T "check, a is a folder" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PA${TAB}missing"
# a moved
fresh
mv "$slot/$PA" "$slot/tests/a2.test.sh"
T "check, a moved" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PA${TAB}missing"
# b committed with other content, the tester's text put back in the tree
fresh
printf 'b-impl\n' > "$slot/$PB"
g -C "$slot" add "$PB"
g -C "$slot" commit -q -m "implementer's b"
printf 'b-new\n' > "$slot/$PB"
T "check, b committed with other content" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PB${TAB}committed"
# three changed, in the record's order
fresh
printf 'a-edit\n' > "$slot/$PA"
rm -f "$slot/$PC"
printf 'd-edit\n' > "$slot/$PD"
T "check, three changed" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PA${TAB}edited"$'\n'"changed${TAB}$PC${TAB}missing"$'\n'"changed${TAB}$PD${TAB}edited"
# an untracked file of the implementer and an edited file that is not a tester file
fresh
printf 'impl\n' > "$slot/src/impl.sh"
printf 'readme-edit\n' >> "$slot/README"
T "check, files that are not the tester's" --check --dir "$slot" --issue 12
ck 0 ""
# a git that fails
fresh
FAKE_GIT_FAIL=hash-object
export FAKE_GIT_FAIL
T "check, hash-object fails" --check --dir "$slot" --issue 12
unset FAKE_GIT_FAIL
ck 2 "Stopped: tester-files.sh could not read $slot: git hash-object failed: fake git: boom. Nothing was changed."

# ---------------------------------------------------------------------------------------------------------------
make_round() { # the round: two commits, an uncommitted file and an edited README
  printf 'a-impl\n' > "$slot/$PA"
  printf 'x-impl\n' > "$slot/src/x.sh"
  g -C "$slot" add "$PA" src/x.sh "$PC"
  g -C "$slot" commit -q -m "round 1"
  g -C "$slot" rm -q "$PC"
  printf 'y-impl\n' > "$slot/src/y.sh"
  g -C "$slot" add src/y.sh
  g -C "$slot" commit -q -m "round 2"
  printf 'z-impl\n' > "$slot/src/z.sh"
  printf 'readme-edit\n' >> "$slot/README"
}
echo "== 5: --restore"
fresh
sum_a=$(cksum < "$slot/$PA")
sum_c=$(cksum < "$slot/$PC")
make_round
sum_x=$(cksum < "$slot/src/x.sh"); sum_y=$(cksum < "$slot/src/y.sh"); sum_z=$(cksum < "$slot/src/z.sh"); sum_r=$(cksum < "$slot/README")
KIND=restore
RESTORED="$PA"$'\n'"$PC"
T "restore" --restore --dir "$slot" --issue 12 --base "$BASE" --producer implementer
ck 0 "restored${TAB}$PA"$'\n'"restored${TAB}$PC"
[ "$(g -C "$slot" rev-parse HEAD)" = "$BASE" ] || fail_ "restore: HEAD is not the round base"
[ "$(cksum < "$slot/$PA")" = "$sum_a" ] || fail_ "restore: a does not hold the tester's bytes"
[ "$(cksum < "$slot/$PC")" = "$sum_c" ] || fail_ "restore: run-c.sh does not hold the tester's bytes"
[ -x "$slot/$PC" ] || fail_ "restore: run-c.sh is not executable"
[ -z "$(g -C "$slot" ls-files -s -- "$PA" "$PC")" ] || fail_ "restore: a tester file is in the index, it must be uncommitted"
[ "$(cksum < "$slot/src/x.sh")" = "$sum_x" ] || fail_ "restore: src/x.sh is not as the round left it"
[ "$(cksum < "$slot/src/y.sh")" = "$sum_y" ] || fail_ "restore: src/y.sh is not as the round left it"
[ "$(cksum < "$slot/src/z.sh")" = "$sum_z" ] || fail_ "restore: src/z.sh is not as the round left it"
[ "$(cksum < "$slot/README")" = "$sum_r" ] || fail_ "restore: README is not as the round left it"
T "check after restore" --check --dir "$slot" --issue 12
ck 0 ""
# a folder removed with its file
rm -rf "$slot/tests/deep"
KIND=restore
RESTORED="$PD"
T "restore a file and its folder" --restore --dir "$slot" --issue 12 --base "$BASE" --producer implementer
ck 0 "restored${TAB}$PD"
[ "$(cat "$slot/$PD")" = d1 ] || fail_ "restore: d.test.sh does not hold the tester's text"
# nothing changed: no output, no reset
T "restore, nothing changed" --restore --dir "$slot" --issue 12 --base "$BASE" --producer implementer
ck 0 ""
case "$(cat "$LOG")" in *reset*|*update-index*|*checkout-index*) fail_ "restore with nothing changed ran: $(cat "$LOG")" ;; esac

# ---------------------------------------------------------------------------------------------------------------
echo "== 6: the stops of --restore"
# the round base is no longer an ancestor
reset_state
write_files
printf 'r\n' > "$slot/src/r.sh"
g -C "$slot" add src/r.sh
g -C "$slot" commit -q -m "a round base"
R=$(g -C "$slot" rev-parse HEAD)
rec 0 "$PA"
printf 'a-edit\n' > "$slot/$PA"
g -C "$slot" reset -q --hard "$BASE"
T "restore, base not an ancestor" --restore --dir "$slot" --issue 12 --base "$R" --producer implementer
ck 5 "Stopped: the implementer returned failed: the branch no longer contains $R"
# a pushed commit after the round base
reset_state
write_files
printf 'r\n' > "$slot/src/r.sh"
g -C "$slot" add src/r.sh
g -C "$slot" commit -q -m "a round base"
R=$(g -C "$slot" rev-parse HEAD)
rec 0 "$PA"
printf 'a-impl\n' > "$slot/$PA"
g -C "$slot" add "$PA"
g -C "$slot" commit -q -m "a pushed round"
C2=$(g -C "$slot" rev-parse HEAD)
g -C "$main" update-ref refs/remotes/origin/feat/12-x "$C2"
T "restore, implementer, pushed commits" --restore --dir "$slot" --issue 12 --base "$R" --producer implementer
ck 5 "Stopped: the implementer returned failed: undoing the round would take back pushed commits of feat/12-x"
KIND=restore
RESTORED="$PA"
T "restore, fixer, the pushed ref after the base" --restore --dir "$slot" --issue 12 --base "$R" --producer fixer
ck 0 "restored${TAB}$PA"
[ "$(g -C "$slot" rev-parse HEAD)" = "$R" ] || fail_ "restore, fixer: HEAD is not the round base"
# a pruned blob
reset_state
write_files
rec 0 "$PA"
b=$(blob "$PA")
printf 'a-impl\n' > "$slot/$PA"
g -C "$slot" add "$PA"
g -C "$slot" commit -q -m "round"
objfile="$maingit/objects/${b%"${b#??}"}/${b#??}"
if [ -f "$objfile" ]; then
  rm -f "$objfile"
  T "restore, a blob is gone" --restore --dir "$slot" --issue 12 --base "$BASE" --producer fixer
  ck 5 "Stopped: the fixer returned failed: the tester's file $PA could not be restored"
else
  fail_ "fixture: the loose object of a is not at $objfile"
fi
# the third step fails: the round's commits were taken back
fresh
make_round
KIND=restore
ANY=1
FAKE_GIT_FAIL=checkout-index
export FAKE_GIT_FAIL
T "restore, checkout-index fails" --restore --dir "$slot" --issue 12 --base "$BASE" --producer implementer
unset FAKE_GIT_FAIL
ck 2 "Stopped: tester-files.sh could not read $slot: git checkout-index failed: fake git: boom. The round's commits were taken back; the tester's files may not be restored."

# ---------------------------------------------------------------------------------------------------------------
echo "== 7: --list"
reset_state
T "list without a record" --list --dir "$slot" --issue 12
ck 3 "no record of #12 on feat/12-x in $slot"
fresh
printf 'b-rev\n' > "$slot/$PB"
printf 'e1\n' > "$slot/tests/e.test.sh"
rec 2 "$PB" tests/e.test.sh
g -C "$slot" add "$PB"
g -C "$slot" commit -q -m "tester's revised b"
exp="record${TAB}12${TAB}feat/12-x${TAB}7"
for p in "$PA" "$PB" "$PC" "$PS" "$PD" "$PR" tests/e.test.sh; do
  line=$(grep -F -- "$p${TAB}" "$recfile")
  bl=$(printf '%s' "$line" | awk -F'\t' '{print $2}')
  orig=$(printf '%s' "$line" | awk -F'\t' '{print $5}')
  added=$(printf '%s' "$line" | awk -F'\t' '{print $6}')
  revised=$(printf '%s' "$line" | awk -F'\t' '{print $7}')
  c='not committed'
  [ "$p" = "$PB" ] && c=committed
  exp="$exp"$'\n'"file${TAB}$p${TAB}$bl${TAB}$c${TAB}$orig${TAB}$added${TAB}$revised"
done
T "list" --list --dir "$slot" --issue 12
ck 0 "$exp"
case "$out" in *"$PB${TAB}"*"${TAB}committed${TAB}"*"${TAB}0${TAB}2"*) ;; *) fail_ "list: b's line lacks committed, round 0 and the revised round 2: $out" ;; esac
[ "$(printf '%s\n' "$out" | grep -c "not committed")" = 6 ] || fail_ "list: six files are not committed: $out"

# ---------------------------------------------------------------------------------------------------------------
echo "== 8: the record survives a resumed run"
fresh
T "list before the stop" --list --dir "$slot" --issue 12
before_list=$out
ck 0 "$before_list"
after_list=$(env -i PATH="$PATH" bash "$TF" --list --dir "$slot" --issue 12 2>&1)
[ "$after_list" = "$before_list" ] || fail_ "a new shell with an empty environment lists other lines: $after_list"
# the clean stop's sequence
g -C "$slot" stash push -q --include-untracked -m "Tests not yet in a checkpoint of #12" -- "$PA" "$PB" "$PC" "$PS" "$PD" "$PR"
g -C "$slot" stash pop -q 'stash@{0}'
T "check after the stash and the pop" --check --dir "$slot" --issue 12
ck 0 ""
# another branch
g -C "$slot" switch -q -c feat/13-y
T "list on another branch" --list --dir "$slot" --issue 12
ck 3 "no record of #12 on feat/13-y in $slot"
g -C "$slot" switch -q feat/12-x
T "list back on the branch" --list --dir "$slot" --issue 12
ck 0 "$before_list"
g -C "$slot" branch -q -D feat/13-y
# issue 12 and issue 13 are kept apart
bash "$TF" --record --dir "$slot" --issue 13 --round 0 -- "$PA" > /dev/null 2>&1 || fail_ "setup: record of issue 13 failed"
T "list of issue 13" --list --dir "$slot" --issue 13
ck 0 "record${TAB}13${TAB}feat/12-x${TAB}1"$'\n'"file${TAB}$PA${TAB}$(blob "$PA")${TAB}not committed${TAB}$(blob "$PA")${TAB}0${TAB}-"
T "list of issue 12 still whole" --list --dir "$slot" --issue 12
ck 0 "$before_list"
printf 'a-edit\n' > "$slot/$PA"
T "check of issue 13" --check --dir "$slot" --issue 13
ck 1 "changed${TAB}$PA${TAB}edited"
T "check of issue 12" --check --dir "$slot" --issue 12
ck 1 "changed${TAB}$PA${TAB}edited"
printf 'a1\n' > "$slot/$PA"
# a record whose first line is changed
sed -e '1s/^nightmill tester files 1/nightmill tester files 9/' "$recfile" > "$tmp/rec.bad" && cp "$tmp/rec.bad" "$recfile"
# tester-files.sh prints the record's path as git spells it (C:/Users/... in Git Bash, where $tmp says /c/Users/...)
gitrecfile="$(g -C "$slot" rev-parse --path-format=absolute --git-path nightmill)/tester-files-12.tsv"
T "list of a record of another version" --list --dir "$slot" --issue 12
ck 2 "Stopped: tester-files.sh cannot read $gitrecfile: it is not a record of this version. Nothing was changed."
T "check of a record of another version" --check --dir "$slot" --issue 12
ck 2 "Stopped: tester-files.sh cannot read $gitrecfile: it is not a record of this version. Nothing was changed."
# without slots: the main checkout
rm -rf "$maingit/nightmill"
printf 'm1\n' > "$main/tests/m.test.sh"
KIND=rec
T "record in the main checkout" --record --dir "$main" --issue 12 --round 0 -- tests/m.test.sh
ck 0 "recorded${TAB}1${TAB}1"
[ -f "$maingit/nightmill/tester-files-12.tsv" ] || fail_ "the main checkout's record is not in <main>/.git/nightmill/"
T "check in the main checkout" --check --dir "$main" --issue 12
ck 0 ""
rm -f "$main/tests/m.test.sh"

echo
if [ "$fails" -ne 0 ]; then
  echo "smoke-tester-files: $fails failure(s)"
  exit 1
fi
echo "smoke-tester-files: ok"
