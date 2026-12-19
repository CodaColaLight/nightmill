#!/usr/bin/env bash
# tests/smoke-verdict.sh - scripts/verdict.sh against a throwaway project with real git (iteration 118, #545;
# docs/specs/iteration-118-checkpoint-lines.md, decisions 1 to 6 and "Tests" steps 1 to 8). The script checks a
# checkpoint commit (--checkpoint), prints the criteria line of a story's branch (--criteria) and the verdict line of a
# bug (--verdict); the guard accepts the line for a full result and refuses every other. The project: a bare origin.git,
# a main checkout with .claude/nightmill.json and one commit pushed, origin/HEAD set, and a slot made with git worktree
# add on the branch feat/118-x. The tester's files are recorded with the real scripts/tester-files.sh. A git shim first
# on the PATH logs each call's arguments and runs the real git; FAKE_GIT_FAIL=<subcommand> makes the first call of that
# subcommand print "fake git: boom" and exit 128. Every call runs between two snapshots of the repository, and nothing
# may differ. A stub gh answers the guard's `pr view` with the printed line. Needs bash and git; no network.
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
VS="$here/scripts/verdict.sh"
TF="$here/scripts/tester-files.sh"
GUARD="$here/scripts/guard.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-verdict.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }
[ -f "$VS" ] || { echo "FAIL: scripts/verdict.sh does not exist"; exit 1; }

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_CEILING_DIRECTORIES="$tmp"
export GIT_AUTHOR_NAME=acme GIT_AUTHOR_EMAIL=dev@acme.example GIT_COMMITTER_NAME=acme GIT_COMMITTER_EMAIL=dev@acme.example
REAL_GIT=$(command -v git)
export REAL_GIT
g() { "$REAL_GIT" "$@"; }
TAB=$'\t'
CR=$'\r'
USAGE='usage: verdict.sh --checkpoint --dir <dir> --issue <n> --iteration <N> --criterion <k> --of <c> --text <text> --base <round base> --result complete|partial | --checkpoints --dir <dir> --issue <n> --iteration <N> --of <c> --base <round base> --result complete|partial|failed | --criteria --dir <dir> --iteration <N> --of <c> [--part <p> --parts <m> --list <k,k,...|none>] [--head <ref>] | --verdict --reproduced yes|no --fixer complete|partial|failed|none --pr opened|none'

# --- the project
origin="$tmp/origin.git"
main="$tmp/main"
slot="$tmp/slot-1"
maingit="$main/.git"
slotgit="$maingit/worktrees/slot-1"
CFG_MAIN='{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 7 }, "git": { "baseBranch": "main" } }'
g init -q --bare -b main "$origin"
g clone -q "$origin" "$main" 2>/dev/null
g -C "$main" checkout -q -b main 2>/dev/null
mkdir -p "$main/src" "$main/tests" "$main/.claude"
printf 'readme\n' > "$main/README"
printf 'x-old\n' > "$main/src/x.sh"
printf 'b-old\n' > "$main/tests/b.test.sh"
printf '%s\n' "$CFG_MAIN" > "$main/.claude/nightmill.json"
g -C "$main" add -A
g -C "$main" commit -q -m "base"
g -C "$main" push -q origin main 2>/dev/null
g -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
BASE=$(g -C "$main" rev-parse HEAD)
g -C "$main" worktree add -q -b feat/118-x "$slot" main
mkdir -p "$tmp/outside"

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

# --- snapshots (step 7: a call changes nothing)
snapdir="$tmp/snap"
mkdir -p "$snapdir"
files_of() { # files_of <dir>: the cksum of every file of a working tree, but .git
  (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done)
}
snap() { # snap <name>
  local n=$1 d
  g -C "$main" for-each-ref --format='%(refname) %(objectname)' > "$snapdir/$n.refs"
  g -C "$main" stash list > "$snapdir/$n.stash"
  g -C "$main" status --porcelain --untracked-files=all > "$snapdir/$n.st_main"
  g -C "$slot" status --porcelain --untracked-files=all > "$snapdir/$n.st_slot"
  { [ -f "$maingit/index" ] && cksum "$maingit/index"; } > "$snapdir/$n.idx_main" 2>/dev/null
  { [ -f "$slotgit/index" ] && cksum "$slotgit/index"; } > "$snapdir/$n.idx_slot" 2>/dev/null
  files_of "$main" > "$snapdir/$n.f_main"
  files_of "$slot" > "$snapdir/$n.f_slot"
  { for d in "$maingit/nightmill" "$slotgit/nightmill"; do
      [ -d "$d" ] && (cd "$d" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done)
    done; } > "$snapdir/$n.records" 2>/dev/null
  return 0
}
verify_snap() {
  local s
  for s in refs stash st_main st_slot idx_main idx_slot f_main f_slot records; do
    cmp -s "$snapdir/before.$s" "$snapdir/after.$s" || fail_ "$LABEL: $s changed, and this call may change nothing"
  done
}
verify_log() {
  local line rest sub allowed=" rev-parse symbolic-ref show log status for-each-ref "
  [ -f "$LOG" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    # base_config (scripts/lib/baseconfig.sh) reads the configuration with a git show inside the folder, without -C
    case "$line" in "show origin/"*) continue ;; esac
    case "$line" in "-C "*) ;; *) fail_ "$LABEL: a git call without -C: $line"; continue ;; esac
    rest=${line#-C * }
    while :; do
      case "$rest" in
        "-c "*) rest=${rest#-c * } ;;
        *) break ;;
      esac
    done
    sub=${rest%% *}
    case "$allowed" in
      *" $sub "*) ;;
      *) fail_ "$LABEL: a git command it must not run: $line" ;;
    esac
  done < "$LOG"
}

# T <label> <args...>: runs the script under the shim between two snapshots; sets code, out, err. STDIN names the file
# it reads (default /dev/null)
STDIN=""
T() {
  LABEL=$1
  shift
  : > "$LOG"
  rm -f "$FAKE_GIT_MARK"
  snap before
  GIT_LOG="$LOG" PATH="$tmp/bin:$PATH" bash "$VS" "$@" > "$tmp/o" 2> "$tmp/e" < "${STDIN:-/dev/null}"
  code=$?
  snap after
  out=$(cat "$tmp/o")
  err=$(cat "$tmp/e")
  verify_snap
  verify_log
}
LINES="$tmp/lines"
: > "$LINES"
ck() { # ck <expected exit> <expected standard output>: the whole standard output, one final line feed, nothing on standard error
  [ "$code" = "$1" ] || fail_ "$LABEL: exit $code, expected $1 (stdout: $out; stderr: $err)"
  printf '%s\n' "$2" > "$tmp/exp"
  cmp -s "$tmp/o" "$tmp/exp" || fail_ "$LABEL: standard output was [$out], expected [$2]"
  [ -z "$err" ] || fail_ "$LABEL: standard error is not empty: $err"
  return 0
}
ckl() { # ckl <line>: exit 0 and that line, which goes to the guard's step
  ck 0 "$1"
  [ "$code" != 0 ] || printf '%s\n' "$out" >> "$LINES"
}
ck_usage() { # exit 2, the usage line on standard error, nothing on standard output, no git call
  [ "$code" = 2 ] || fail_ "$LABEL: exit $code, expected 2"
  [ ! -s "$tmp/o" ] || fail_ "$LABEL: standard output is not empty: $out"
  [ "$err" = "$USAGE" ] || fail_ "$LABEL: standard error was [$err], expected the usage line"
  [ ! -s "$LOG" ] || fail_ "$LABEL: git ran: $(cat "$LOG")"
}
ck_nolog() { [ ! -s "$LOG" ] || fail_ "$LABEL: git ran: $(cat "$LOG")"; }

# --- the world
reset_state() {
  g -C "$slot" switch -q feat/118-x 2>/dev/null
  g -C "$slot" reset -q --hard "$BASE"
  g -C "$slot" clean -fdxq
  g -C "$slot" branch -D side > /dev/null 2>&1
  g -C "$main" update-ref -d refs/remotes/origin/feat/118-x 2>/dev/null
  g -C "$origin" update-ref -d refs/heads/feat/118-x 2>/dev/null
  rm -rf "$slotgit/nightmill" "$maingit/nightmill"
  return 0
}
fresh() { # fresh: the slot at the base, two tester files (one new, one edited) recorded at round 0 and left uncommitted
  reset_state
  mkdir -p "$slot/tests"
  printf 'a1\n' > "$slot/tests/a.test.sh"
  printf 'b-new\n' > "$slot/tests/b.test.sh"
  bash "$TF" --record --dir "$slot" --issue 45 --round 0 -- tests/a.test.sh tests/b.test.sh > /dev/null 2>&1 || fail_ "setup: --record failed"
}
mkc() { g -C "$slot" commit -q --allow-empty --cleanup=verbatim -m "$1"; }
head_hash() { g -C "$slot" rev-parse HEAD; }
M2="Iteration 118: criterion 2 of 3: Adds the line (#45)"
N2="Iteration 118: criterion 2 of 3 not met: Adds the line (#45)"
crit() { # crit <k> <c> <met|not>: a checkpoint subject of iteration 118
  if [ "$3" = met ]; then mkc "Iteration 118: criterion $1 of $2: Does $1 (#45)"; else mkc "Iteration 118: criterion $1 of $2 not met: Does $1 (#45)"; fi
}

# mkargs <mode> <default pairs array name> <override pairs...>: builds ARGS; a value @drop leaves the flag out
CP_DEF=(--dir "$slot" --issue 45 --iteration 118 --criterion 2 --of 3 --text "Adds the line" --base "$BASE" --result complete)
CR_DEF=(--dir "$slot" --iteration 118 --of 3)
mkargs() { # mkargs <mode> <defaults...> -- <overrides...>
  local mode=$1 i j f v
  shift
  local -a DEF=() OVR=()
  while [ "$1" != -- ]; do DEF+=("$1"); shift; done
  shift
  OVR=("$@")
  ARGS=("$mode")
  i=0
  while [ "$i" -lt "${#DEF[@]}" ]; do
    f=${DEF[$i]}; v=${DEF[$((i + 1))]}
    j=0
    while [ "$j" -lt "${#OVR[@]}" ]; do
      [ "${OVR[$j]}" != "$f" ] || v=${OVR[$((j + 1))]}
      j=$((j + 2))
    done
    [ "$v" = @drop ] || ARGS+=("$f" "$v")
    i=$((i + 2))
  done
  j=0
  while [ "$j" -lt "${#OVR[@]}" ]; do
    f=${OVR[$j]}
    i=0; found=0
    while [ "$i" -lt "${#DEF[@]}" ]; do [ "${DEF[$i]}" != "$f" ] || found=1; i=$((i + 2)); done
    [ "$found" = 1 ] || [ "${OVR[$((j + 1))]}" = @drop ] || ARGS+=("$f" "${OVR[$((j + 1))]}")
    j=$((j + 2))
  done
}
cpcall() { # cpcall <label> [flag value]...: the --checkpoint call, the defaults overridden
  local label=$1
  shift
  mkargs --checkpoint "${CP_DEF[@]}" -- "$@"
  T "$label" "${ARGS[@]}"
}
crcall() { # crcall <label> [flag value]...: the --criteria call
  local label=$1
  shift
  mkargs --criteria "${CR_DEF[@]}" -- "$@"
  T "$label" "${ARGS[@]}"
}
failtxt() { # failtxt <kind> <detail>: the two lines of a failed checkpoint
  printf 'fail%s%s\nStopped: the implementer returned failed: its commits are not the checkpoint of criterion 2: %s' "$TAB" "$1" "$2"
}

# ---------------------------------------------------------------------------------------------------------------
echo "== 1: help and usage errors"
reset_state
T "help first" -h
ck 0 "$USAGE"; ck_nolog
T "--help first" --help
ck 0 "$USAGE"; ck_nolog
T "help last" --verdict --reproduced yes --fixer complete --pr opened -h
ck 0 "$USAGE"; ck_nolog
T "--help last" --checkpoint --dir "$slot" --help
ck 0 "$USAGE"; ck_nolog
T "no mode" --dir "$slot" --iteration 118 --of 3
ck_usage
T "two modes" --criteria --verdict --dir "$slot" --iteration 118 --of 3
ck_usage
cpcall "dir relative" --dir tests
ck_usage
cpcall "issue 0" --issue 0
ck_usage
cpcall "iteration 0" --iteration 0
ck_usage
cpcall "criterion above of" --criterion 4 --of 3
ck_usage
cpcall "criterion 0" --criterion 0
ck_usage
cpcall "of 0" --of 0
ck_usage
cpcall "base abc" --base abc
ck_usage
cpcall "base of 41 digits" --base "${BASE}0"
ck_usage
cpcall "result failed" --result failed
ck_usage
cpcall "text with #" --text "Adds #5"
ck_usage
cpcall "text with colon" --text "Adds: the line"
ck_usage
cpcall "text with two spaces" --text "Adds  the line"
ck_usage
cpcall "text with a trailing space" --text "Adds the line "
ck_usage
cpcall "text with a leading space" --text " Adds the line"
ck_usage
cpcall "text of 61 characters" --text "$(printf 'a%.0s' $(seq 1 61))"
ck_usage
cpcall "text empty" --text ""
ck_usage
cpcall "text with a quote mark" --text 'Adds "the" line'
ck_usage
crcall "part without list" --part 2
ck_usage
crcall "part and parts without list" --part 2 --parts 3
ck_usage
crcall "list without part" --list 1,2
ck_usage
crcall "parts 1" --part 1 --parts 1 --list 1
ck_usage
crcall "part above parts" --part 3 --parts 2 --list 1
ck_usage
crcall "part 0" --part 0 --parts 2 --list 1
ck_usage
crcall "list with a repeat" --part 2 --parts 3 --list 1,1
ck_usage
crcall "list above of" --part 2 --parts 3 --list 4
ck_usage
crcall "list with a space" --part 2 --parts 3 --list "1, 2"
ck_usage
crcall "head main" --head main
ck_usage
crcall "head with a leading dash" --head refs/remotes/origin/-x
ck_usage
T "reproduced maybe" --verdict --reproduced maybe --fixer complete --pr opened
ck_usage
T "fixer other" --verdict --reproduced yes --fixer great --pr opened
ck_usage
T "pr other" --verdict --reproduced yes --fixer complete --pr merged
ck_usage
T "verdict with a flag of another mode" --verdict --reproduced yes --fixer complete --pr opened --dir "$slot"
ck_usage
cpcall "checkpoint with a flag of another mode" --head HEAD
ck_usage
crcall "criteria with a flag of another mode" --result complete
ck_usage
T "flag twice" --verdict --reproduced yes --reproduced no --fixer complete --pr opened
ck_usage
T "flag twice, dir" --criteria --dir "$slot" --dir "$slot" --iteration 118 --of 3
ck_usage
T "flag without value (next word is a flag)" --verdict --reproduced yes --fixer --pr opened
ck_usage
T "flag without value (last word)" --criteria --dir "$slot" --iteration 118 --of
ck_usage
T "unknown word" --verdict --reproduced yes --fixer complete --pr opened bogus
ck_usage
T "unknown flag" --verdict --reproduced yes --fixer complete --pr opened --bogus 1
ck_usage

# ---------------------------------------------------------------------------------------------------------------
echo "== 2: --checkpoint passes"
fresh; mkc "$M2"
cpcall "met message, tester files left"
ck 0 "pass${TAB}$(head_hash)"
fresh; mkc "$N2"
cpcall "not-met message with partial" --result partial
ck 0 "pass${TAB}$(head_hash)"
fresh
cpcall "partial with no commit" --result partial
ck 0 "pass${TAB}none"
fresh; mkc "Iteration 118: criterion 2 of 3: (no text) (#45)"
cpcall "no text" --text "(no text)"
ck 0 "pass${TAB}$(head_hash)"
t57="$(printf 'a%.0s' $(seq 1 54))..."
fresh; mkc "Iteration 118: criterion 2 of 3: $t57 (#45)"
cpcall "a text of 57 characters with dots" --text "$t57"
ck 0 "pass${TAB}$(head_hash)"
t60=$(printf 'b%.0s' $(seq 1 60))
fresh; mkc "Iteration 118: criterion 2 of 3: $t60 (#45)"
cpcall "a text of 60 characters" --text "$t60"
ck 0 "pass${TAB}$(head_hash)"
t_set="Adds (the) line, v2; a+b=c_d 'e'."
fresh; mkc "Iteration 118: criterion 2 of 3: $t_set (#45)"
cpcall "every allowed punctuation" --text "$t_set"
ck 0 "pass${TAB}$(head_hash)"
fresh; crit 1 3 met; rb=$(head_hash); mkc "$M2"
cpcall "a later round base" --base "$rb"
ck 0 "pass${TAB}$(head_hash)"

# ---------------------------------------------------------------------------------------------------------------
echo "== 3: --checkpoint fails"
s1="Iteration 118: criterion 1 of 3: Does 1 (#45)"
fresh; mkc "$s1"; mkc "$M2"
cpcall "two commits"
ck 1 "$(failtxt commits "$M2; $s1")"
fresh
cpcall "no commit with complete"
ck 1 "$(failtxt commits "no commit")"
fresh; mkc "$s1"; mkc "$N2"
cpcall "two commits with partial" --result partial
ck 1 "$(failtxt commits "$N2; $s1")"
fresh; mkc "$M2"
cpcall "met message with partial" --result partial
ck 1 "$(failtxt message "$M2")"
fresh; mkc "$N2"
cpcall "not-met message with complete"
ck 1 "$(failtxt message "$N2")"
w="Iteration 118: criterion 3 of 3: Adds the line (#45)"
fresh; mkc "$w"
cpcall "the wrong criterion"
ck 1 "$(failtxt message "$w")"
w="Iteration 118: criterion 2 of 4: Adds the line (#45)"
fresh; mkc "$w"
cpcall "the wrong total"
ck 1 "$(failtxt message "$w")"
w="Iteration 118: criterion 2 of 3: Adds the line (#46)"
fresh; mkc "$w"
cpcall "another issue"
ck 1 "$(failtxt message "$w")"
w="Iteration 118: criterion 2 of 3: Adds another line (#45)"
fresh; mkc "$w"
cpcall "another text"
ck 1 "$(failtxt message "$w")"
w="Iteration 117: criterion 2 of 3: Adds the line (#45)"
fresh; mkc "$w"
cpcall "another iteration"
ck 1 "$(failtxt message "$w")"
fresh; mkc "$M2"; printf 'x\n' > "$slot/notes.txt"
cpcall "an untracked file that is not a tester file"
ck 1 "$(failtxt tree "its tree has other files: notes.txt")"
fresh; mkc "$M2"; printf 'readme2\n' > "$slot/README"
cpcall "an edited tracked file"
ck 1 "$(failtxt tree "its tree has other files: README")"
fresh; mkc "$M2"; printf 'readme2\n' > "$slot/README"; printf 'x\n' > "$slot/aaa.txt"
cpcall "two other files, in git's order"
ck 1 "$(failtxt tree "its tree has other files: README, aaa.txt")"
fresh; mkc "$M2"; g -C "$slot" mv src/x.sh src/y.sh
cpcall "a renamed file names both paths"
ck 1 "$(failtxt tree "its tree has other files: src/y.sh, src/x.sh")"
fresh; mkc "$M2"; printf 'x\n' > "$slot/my notes.txt"
cpcall "a path with a space is named as it is"
ck 1 "$(failtxt tree "its tree has other files: my notes.txt")"
fresh; mkc "$M2"; printf 'x\n' > "$slot/tests/c.test.sh"
cpcall "a tester file not in the record"
ck 1 "$(failtxt tree "its tree has other files: tests/c.test.sh")"
fresh; mkc "$s1"; mkc "$M2"; printf 'x\n' > "$slot/notes.txt"
cpcall "rule order: two commits and a dirty tree"
ck 1 "$(failtxt commits "$M2; $s1")"
fresh; mkc "$N2"; printf 'x\n' > "$slot/notes.txt"
cpcall "rule order: a wrong message and a dirty tree"
ck 1 "$(failtxt message "$N2")"
fresh; mkc "Iteration 118: criterion 2 of 3:${TAB}x${CR}y (#45)"
cpcall "a subject with a tab and a CR is printed without them"
ck 1 "$(failtxt message "Iteration 118: criterion 2 of 3:xy (#45)")"

# ---------------------------------------------------------------------------------------------------------------
echo "== 4: --checkpoint errors"
fresh; mkc "Iteration 118: criterion 2 of 3: Adds the line (#46)"
cpcall "no record of the issue" --issue 46
ck 2 "Stopped: verdict.sh could not read $slot: no record of the tester's files of #46. Nothing was changed."
fresh; mkc "$M2"
FAKE_GIT_FAIL=log cpcall "git log fails"
ck 2 "Stopped: verdict.sh could not read $slot: git log failed: fake git: boom. Nothing was changed."
for mode in checkpoint criteria; do
  for d in "$slot/tests" "$tmp/outside" "$tmp/does-not-exist"; do
    if [ "$mode" = checkpoint ]; then cpcall "$mode: dir $d" --dir "$d"; else crcall "$mode: dir $d" --dir "$d"; fi
    ck 2 "Stopped: verdict.sh could not read $d: not the top of a git working tree. Nothing was changed."
    [ "$(grep -c . "$LOG")" = 1 ] || fail_ "$LABEL: the shim's log does not hold one call: $(cat "$LOG")"
    case "$(cat "$LOG")" in *"rev-parse --show-prefix") ;; *) fail_ "$LABEL: the one call is not rev-parse --show-prefix: $(cat "$LOG")" ;; esac
  done
done

# ---------------------------------------------------------------------------------------------------------------
echo "== 5: --criteria"
fresh; crit 1 3 met; crit 2 3 met; crit 3 3 met
crcall "three met"
ckl "Criteria met: 3 of 3"
fresh; crit 1 3 met; crit 2 3 not; crit 3 3 met; crit 2 3 met
crcall "criterion 2 not met, then met"
ckl "Criteria met: 3 of 3"
fresh; crit 1 3 met; crit 2 3 met; crit 3 3 met; crit 2 3 not
crcall "criterion 2 met, then not met"
ckl "Criteria met: 2 of 3; not met: 2"
fresh; mkc "Iteration 118: fix round 1: Repairs it (#45)"
g -C "$slot" switch -q -c side; mkc "side work"; g -C "$slot" switch -q feat/118-x; mkc "main work"
g -C "$slot" merge -q --no-ff -m "Merge branch side" side
crcall "no checkpoint, fix-round and merge commits"
ckl "Criteria met: 0 of 3; not met: 1, 2, 3"
fresh; mkc "Iteration 117: criterion 3 of 3: Does 3 (#45)"; crit 1 3 met; crit 2 3 met; crit 5 5 met
crcall "another iteration and a criterion that is not of the run"
ckl "Criteria met: 2 of 3; not met: 3"
fresh; mkc "Iteration 118: criterion 1 of 3: later fix of it (#45) x"; mkc "Iteration 118: criterion 1 of 3 not met: Does 1 (#45)"
crcall "the last subject of a criterion counts"
ckl "Criteria met: 0 of 3; not met: 1, 2, 3"
fresh; crit 1 4 met; crit 3 4 met; crit 4 4 not
crcall "a part, one of two met" --of 4 --part 2 --parts 3 --list 3,4
ckl "Criteria met: 1 of 2 in part 2 of 3; not met: 4"
fresh; crit 1 4 met; crit 3 4 met; crit 4 4 met
crcall "a part, both met" --of 4 --part 2 --parts 3 --list 3,4
ckl "Criteria met: 2 of 2 in part 2 of 3"
fresh; crit 1 4 met; crit 3 4 met
crcall "a part, a criterion with no subject" --of 4 --part 2 --parts 3 --list 3,4
ckl "Criteria met: 1 of 2 in part 2 of 3; not met: 4"
fresh; crit 1 4 met; crit 3 4 met
crcall "a part with the list none" --of 4 --part 2 --parts 3 --list none
ckl "Criteria met: 0 of 0 in part 2 of 3"
# --head: the pushed commits only, read from the main checkout
fresh; crit 1 3 met; crit 2 3 met
g -C "$slot" push -q origin feat/118-x 2>/dev/null || fail_ "setup: push failed"
crit 3 3 met
crcall "the slot's own head, pushed and local commits"
ckl "Criteria met: 3 of 3"
crcall "origin/<branch> from the main checkout" --dir "$main" --head refs/remotes/origin/feat/118-x
ckl "Criteria met: 2 of 3; not met: 3"
# a base branch that is not main: origin/<git.baseBranch> of the configuration on origin/HEAD
fresh
printf '%s\n' '{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 7 }, "git": { "baseBranch": "trunk" } }' > "$slot/.claude/nightmill.json"
g -C "$slot" add .claude/nightmill.json
mkc "Iteration 118: criterion 1 of 3: Does 1 (#45)"
g -C "$slot" push -q origin HEAD:refs/heads/trunk 2>/dev/null || fail_ "setup: push of trunk failed"
g -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk
crit 2 3 met
crcall "git.baseBranch trunk reads origin/trunk"
ckl "Criteria met: 1 of 3; not met: 1, 3"
g -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
g -C "$main" update-ref -d refs/remotes/origin/trunk
g -C "$origin" update-ref -d refs/heads/trunk
reset_state
crit 1 3 met; crit 2 3 met; crit 3 3 met
crcall "origin/main again after trunk"
ckl "Criteria met: 3 of 3"
crcall "a head that does not exist" --head refs/remotes/origin/gone
ck 2 "Stopped: verdict.sh could not read $slot: refs/remotes/origin/gone does not name a commit. Nothing was changed."
g -C "$main" symbolic-ref --delete refs/remotes/origin/HEAD
crcall "origin/HEAD is not set"
ck 2 "Stopped: verdict.sh could not read $slot: origin/HEAD is not set, so the base branch's configuration cannot be found; run git remote set-head origin --auto once. Nothing was changed."
g -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
FAKE_GIT_FAIL=log crcall "git log fails"
case "$code:$out" in
  "2:Stopped: verdict.sh could not read $slot: git log failed: fake git: boom. Nothing was changed.") ;;
  *) fail_ "git log fails: exit $code and [$out], expected the git line" ;;
esac

# ---------------------------------------------------------------------------------------------------------------
echo "== 6: --verdict"
reset_state
verdict_ok() { # verdict_ok <reproduced> <fixer> <pr> <line>
  T "verdict $1 $2 $3" --verdict --reproduced "$1" --fixer "$2" --pr "$3"
  ckl "$4"
  ck_nolog
}
verdict_bad() { # verdict_bad <reproduced> <fixer> <pr>
  T "verdict $1 $2 $3 cannot occur" --verdict --reproduced "$1" --fixer "$2" --pr "$3"
  ck 2 "Stopped: verdict.sh: the facts \"$1 $2 $3\" cannot occur together. Nothing was printed for the verdict."
  ck_nolog
}
VV='Verdict: reproduced yes, fixed verified'
VP='Verdict: reproduced yes, fixed partial'
VYF='Verdict: reproduced yes, fixed failed'
VNF='Verdict: reproduced no, fixed failed'
verdict_ok yes complete opened "$VV"
verdict_ok yes partial opened "$VP"
verdict_ok yes failed none "$VYF"
verdict_ok yes complete none "$VYF"
verdict_ok yes partial none "$VYF"
verdict_ok yes none none "$VYF"
verdict_ok no none none "$VNF"
verdict_ok no failed none "$VNF"
verdict_bad yes failed opened
verdict_bad yes none opened
verdict_bad no complete opened
verdict_bad no partial opened
verdict_bad no failed opened
verdict_bad no none opened
verdict_bad no complete none
verdict_bad no partial none

# ---------------------------------------------------------------------------------------------------------------
echo "== --checkpoints (iteration 122, #549, decision 4)"
# the group on standard input, one "<k> <text>" line per criterion; the subjects of <round base>..HEAD oldest first
GRP="$tmp/group"
group() { printf '%s\n' "$@" > "$GRP"; } # group <line>...: the group's lines
G3=("1 Does 1" "2 Does 2" "3 Does 3")
CPS_DEF=(--dir "$slot" --issue 45 --iteration 118 --of 3 --base "$BASE" --result complete)
cpscall() { # cpscall <label> [flag value]...: the --checkpoints call, the group of $GRP on standard input
  local label=$1
  shift
  mkargs --checkpoints "${CPS_DEF[@]}" -- "$@"
  STDIN="$GRP" T "$label" "${ARGS[@]}"
}
s_of() { if [ "$3" = met ]; then printf 'Iteration 118: criterion %s of %s: Does %s (#45)' "$1" "$2" "$1"; else printf 'Iteration 118: criterion %s of %s not met: Does %s (#45)' "$1" "$2" "$1"; fi; }
failtxts() { # failtxts <kind> <criteria> <detail>: the two lines of failed checkpoints
  printf 'fail%s%s\nStopped: the implementer returned failed: its commits are not the checkpoints of criteria %s: %s' "$TAB" "$1" "$2" "$3"
}
# passes
group "${G3[@]}"
fresh; crit 1 3 met; crit 2 3 met; crit 3 3 met
cpscall "complete, the met messages of 1, 2 and 3 in order"
ck 0 "pass${TAB}1,2,3${TAB}$(head_hash)"
fresh; crit 1 3 met; crit 3 3 not
cpscall "partial, 1 met and 3 not met" --result partial
ck 0 "pass${TAB}1,3${TAB}$(head_hash)"
fresh
cpscall "partial with no commit" --result partial
ck 0 "pass${TAB}none${TAB}none"
fresh; crit 1 3 met; printf 'x\n' > "$slot/notes.txt"; printf 'readme2\n' > "$slot/README"
cpscall "failed with 1 and a dirty tree" --result failed
ck 0 "pass${TAB}1${TAB}$(head_hash)"
fresh
cpscall "failed with no commit" --result failed
ck 0 "pass${TAB}none${TAB}none"
fresh; crit 2 3 met; rb=$(head_hash); crit 3 3 met
group "1 Does 1" "3 Does 3"
cpscall "a later round base, a group with a gap" --base "$rb" --result partial
ck 0 "pass${TAB}3${TAB}$(head_hash)"
# failures
group "${G3[@]}"
fresh; crit 1 3 met; crit 2 3 met
cpscall "complete with only 1 and 2"
ck 1 "$(failtxts commits "1, 2, 3" "$(s_of 1 3 met); $(s_of 2 3 met)")"
group "1 Does 1" "2 Does 2"
fresh; crit 2 3 met; crit 1 3 met
cpscall "2 before 1"
ck 1 "$(failtxts commits "1, 2" "$(s_of 2 3 met); $(s_of 1 3 met)")"
group "${G3[@]}"
fresh; crit 1 3 met; crit 2 3 met; crit 2 3 met
cpscall "a repeated 2"
ck 1 "$(failtxts commits "1, 2, 3" "$(s_of 1 3 met); $(s_of 2 3 met); $(s_of 2 3 met)")"
fresh; crit 2 3 met; crit 2 3 not
cpscall "partial with 2 met, then 2 not met" --result partial
ck 1 "$(failtxts commits "1, 2, 3" "$(s_of 2 3 met); $(s_of 2 3 not)")"
fresh; crit 1 3 met; crit 2 3 not; crit 3 3 met
cpscall "complete with a not-met message"
ck 1 "$(failtxts commits "1, 2, 3" "$(s_of 1 3 met); $(s_of 2 3 not); $(s_of 3 3 met)")"
fresh
cpscall "complete with no commit"
ck 1 "$(failtxts commits "1, 2, 3" "no commit")"
fresh; crit 1 3 met; mkc "Some other work (#45)"; crit 3 3 met
cpscall "a foreign subject"
ck 1 "$(failtxts message "1, 2, 3" "$(s_of 1 3 met); Some other work (#45); $(s_of 3 3 met)")"
fresh; mkc "Iteration 118: criterion 2 of 3: Does another thing (#45)"
cpscall "partial, a subject with another text" --result partial
ck 1 "$(failtxts message "1, 2, 3" "Iteration 118: criterion 2 of 3: Does another thing (#45)")"
group "1 Does 1" "2 Does 2"
fresh; crit 1 3 met; crit 3 3 met
cpscall "a subject of a criterion outside the group" --result partial
ck 1 "$(failtxts message "1, 2" "$(s_of 1 3 met); $(s_of 3 3 met)")"
group "${G3[@]}"
fresh; crit 1 3 met; crit 2 3 met; crit 3 3 met; printf 'x\n' > "$slot/notes.txt"
cpscall "a file that is not a tester file left in the tree"
ck 1 "$(failtxts tree "1, 2, 3" "its tree has other files: notes.txt")"
fresh; crit 1 3 met; printf 'readme2\n' > "$slot/README"
cpscall "partial, an edited tracked file" --result partial
ck 1 "$(failtxts tree "1, 2, 3" "its tree has other files: README")"
fresh; crit 1 3 met; mkc "Iteration 118: criterion 2 of 3:${TAB}x${CR}y (#45)"
cpscall "a subject with a tab and a CR is printed without them" --result partial
ck 1 "$(failtxts message "1, 2, 3" "$(s_of 1 3 met); Iteration 118: criterion 2 of 3:xy (#45)")"
fresh; crit 2 3 met; crit 1 3 met; printf 'x\n' > "$slot/notes.txt"
cpscall "rule order: an order fault and a dirty tree" --result partial
ck 1 "$(failtxts commits "1, 2, 3" "$(s_of 2 3 met); $(s_of 1 3 met)")"
# usage errors: nothing on standard output, no git call
fresh
cpsu() { local label=$1; shift; cpscall "$label" "$@"; ck_usage; }
group "1 Does 1"
cpsu "a group of one line"
group "2 Does 2" "1 Does 1"
cpsu "a group not ascending"
group "1 Does 1" "1 Does 1"
cpsu "a group with a repeat"
group "1 Does 1" "2 Does 2" "3 Does 3" "4 Does 4" "5 Does 5" "6 Does 6" "7 Does 7"
cpsu "a group of 7 lines" --of 7
group "1 Does 1" '2 Does "2"'
cpsu "a text with a quote mark"
group "1 Does 1" "2 Does  2"
cpsu "a text with two spaces"
group "1 Does 1" "2"
cpsu "a line without a text"
group "1 Does 1" "4 Does 4"
cpsu "a criterion above of"
group "1 Does 1" "0 Does 0"
cpsu "a criterion 0"
group "1 Does 1" "" "2 Does 2"
cpsu "an empty line"
: > "$GRP"
cpsu "no group"
group "${G3[@]}"
cpsu "--criterion given" --criterion 2
cpsu "--text given" --text "Does 1"
cpsu "--head given" --head HEAD
cpsu "--result missing" --result @drop
cpsu "--base missing" --base @drop
cpsu "--of missing" --of @drop
cpsu "--result other" --result finished
T "checkpoint and checkpoints" --checkpoint --checkpoints --dir "$slot"
ck_usage
# errors
group "1 Does 1" "2 Does 2"
fresh; crit 1 3 met
cpscall "no record of the issue" --issue 46 --result partial
ck 2 "Stopped: verdict.sh could not read $slot: no record of the tester's files of #46. Nothing was changed."
cpscall "dir outside a repository" --dir "$tmp/outside"
ck 2 "Stopped: verdict.sh could not read $tmp/outside: not the top of a git working tree. Nothing was changed."
STDIN=""

# criterion 3 (iteration 122, #549, decision 6): the checkpoints of one group launch are read by --criteria as today
echo "== --criteria reads the checkpoints of a group launch"
group "${G3[@]}"
fresh; crit 1 3 met; crit 2 3 met; crit 3 3 not
cpscall "a group launch, 1 and 2 met and 3 not met, is a partial launch" --result partial
ck 0 "pass${TAB}1,2,3${TAB}$(head_hash)"
crcall "criteria line of one group's commit sequence"
ckl "Criteria met: 2 of 3; not met: 3"
fresh; crit 1 3 met; crit 2 3 met
cpscall "a group launch that stopped after 2" --result failed
ck 0 "pass${TAB}1,2${TAB}$(head_hash)"
crcall "criteria line of a group launch that stopped after its second commit"
ckl "Criteria met: 2 of 3; not met: 3"
STDIN=""

# ---------------------------------------------------------------------------------------------------------------
echo "== 7: it changes nothing (every call above ran between two snapshots and under the log's rule)"
nlines=$(grep -c . "$LINES")
[ "$nlines" -ge 20 ] || fail_ "the steps 5 and 6 printed $nlines lines, expected at least 20"

# ---------------------------------------------------------------------------------------------------------------
echo "== 8: the guard's answer to each line"
mkdir -p "$tmp/gbin"
cat > "$tmp/gbin/gh" <<STUB
#!/usr/bin/env bash
if [ "\${1:-}" = pr ] && [ "\${2:-}" = view ]; then
  printf 'Closes #7\n'
  cat "$tmp/gh-body"
  exit 0
fi
exit 0
STUB
chmod +x "$tmp/gbin/gh"
EVENT='{"tool_name":"Bash","tool_input":{"command":"gh pr merge 5 --auto --squash"},"cwd":"'"$main"'"}'
is_full() { # is_full <line>: the lines a full result prints
  local l=$1 re='^Criteria met: ([0-9]+) of ([0-9]+)( in part [1-9] of [1-9])?$'
  [ "$l" = 'Verdict: reproduced yes, fixed verified' ] && return 0
  if [[ $l =~ $re ]]; then
    [ "$((10#${BASH_REMATCH[1]}))" = "$((10#${BASH_REMATCH[2]}))" ] && return 0
  fi
  return 1
}
seen=0 full=0 refused=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  seen=$((seen + 1))
  printf '%s\n' "$line" > "$tmp/gh-body"
  CLAUDE_PROJECT_DIR="$main" PATH="$tmp/gbin:$PATH" bash "$GUARD" <<< "$EVENT" > "$tmp/go" 2> "$tmp/ge"
  gcode=$?
  gerr=$(cat "$tmp/ge")
  if is_full "$line"; then
    full=$((full + 1))
    [ "$gcode" = 0 ] || fail_ "guard: the line [$line] is a full result and was refused: $gerr"
  else
    refused=$((refused + 1))
    [ "$gcode" = 2 ] || fail_ "guard: the line [$line] is not a full result and gave exit $gcode"
    case "$gerr" in
      *"auto-merge of a pull request whose verdict is \"$line\""*) ;;
      *) fail_ "guard: the refusal of [$line] does not name the line: $gerr" ;;
    esac
  fi
done < "$LINES"
[ "$full" -ge 3 ] || fail_ "guard: only $full full lines were tried"
[ "$refused" -ge 6 ] || fail_ "guard: only $refused lines that are not full were tried"

if [ "$fails" -gt 0 ]; then
  echo "smoke-verdict: $fails failure(s)"
  exit 1
fi
echo "smoke-verdict: ok"
