#!/usr/bin/env bash
# tests/smoke-pr-body.sh - scripts/pr-body.sh against a throwaway project with real git (iteration 119, #546;
# docs/specs/iteration-119-pr-body-command.md, decisions 1 to 13 and "Tests" steps 1 to 8). The script keeps a results
# file for a run of /next or /fix (--start, --add) and builds the pull request body from it (--build): today's sections
# and lines, the Criteria met or Verdict line printed by verdict.sh, the Review section, the closing keyword the rules
# allow; a missing result is named and no body is written. The expected bodies are fixtures written by hand from the
# rules (tests/fixtures/pr-body/<case>.entries and <case>.md), never taken from the script's output. The project: a bare
# origin.git, a main checkout with .claude/nightmill.json and one commit pushed, origin/HEAD set, and a slot made with
# git worktree add on the branch feat/119-x. The tester's files are recorded with the real scripts/tester-files.sh. A
# git shim first on the PATH logs each call's arguments and runs the real git (FAKE_GIT_FAIL=<subcommand> makes the first
# call of that subcommand print "fake git: boom" and exit 128); a gh shim logs its calls, and there must be none. Every
# call runs between two snapshots of the repository. Needs bash and git; no network.
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PB="$here/scripts/pr-body.sh"
TF="$here/scripts/tester-files.sh"
GUARD="$here/scripts/guard.sh"
FX="$here/tests/fixtures/pr-body"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-pr-body.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }
[ -f "$PB" ] || { echo "FAIL: scripts/pr-body.sh does not exist"; exit 1; }

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_CEILING_DIRECTORIES="$tmp"
export GIT_AUTHOR_NAME=acme GIT_AUTHOR_EMAIL=dev@acme.example GIT_COMMITTER_NAME=acme GIT_COMMITTER_EMAIL=dev@acme.example
REAL_GIT=$(command -v git)
export REAL_GIT
g() { "$REAL_GIT" "$@"; }
TAB=$'\t'
CR=$'\r'
NL=$'\n'
# the usage line is what -h prints
USAGE=$(bash "$PB" -h)
case "$USAGE" in
  'usage: pr-body.sh --start --dir <dir> --issue <n> --skill '*'--add --dir <dir> --issue <n>'*'--build --dir <dir> --issue <n>'*) ;;
  *) echo "FAIL: the usage line is [$USAGE]"; exit 1 ;;
esac

# --- the project
origin="$tmp/origin.git"
main="$tmp/main"
slot="$tmp/slot-1"
maingit="$main/.git"
slotgit="$maingit/worktrees/slot-1"
CFG_MAIN='{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 7 }, "git": { "baseBranch": "main", "mergeFlags": "--auto --squash" }, "review": { "maxFixRounds": 2 } }'
CFG_LAUNCH='{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 7 }, "git": { "baseBranch": "main", "mergeFlags": "--auto --squash" }, "review": { "maxFixRounds": 2 }, "roles": { "implementer": { "model": "opus", "criteriaPerLaunch": 2 } } }'
CFG_LAUNCH9='{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 7 }, "git": { "baseBranch": "main", "mergeFlags": "--auto --squash" }, "review": { "maxFixRounds": 2 }, "roles": { "implementer": { "criteriaPerLaunch": 9 } } }'
CFG_BUDGET='{ "github": { "owner": "acme", "repo": "widgets", "projectNumber": 7 }, "git": { "baseBranch": "main", "mergeFlags": "--auto --squash" }, "review": { "maxFixRounds": 2 }, "verification": { "stepBudgetSeconds": 120 } }'
g init -q --bare -b main "$origin"
g clone -q "$origin" "$main" 2>/dev/null
g -C "$main" checkout -q -b main 2>/dev/null
mkdir -p "$main/src" "$main/.claude"
printf 'readme\n' > "$main/README"
printf 'x-old\n' > "$main/src/x.sh"
printf '%s\n' "$CFG_MAIN" > "$main/.claude/nightmill.json"
g -C "$main" add -A
g -C "$main" commit -q -m "base"
g -C "$main" push -q origin main 2>/dev/null
g -C "$main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
BASE=$(g -C "$main" rev-parse HEAD)
g -C "$main" worktree add -q -b feat/119-x "$slot" main
mkdir -p "$tmp/outside" "$tmp/work" "$tmp/bodies"
NMD=$(g -C "$slot" rev-parse --path-format=absolute --git-path nightmill)
RESULTS="$NMD/pr-results-46.txt"
BODY="$NMD/pr-body-46.md"

# --- the shims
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
# gh: with FAKE_BODY it answers "pr view" with that file as the pull request's body (iteration 150), else it fails
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${GH_LOG:-/dev/null}"
if [ -z "${FAKE_BODY:-}" ] || [ "${1:-} ${2:-}" != "pr view" ]; then echo "fake gh: boom" >&2; exit 1; fi
for a in "$@"; do
  case $a in --jq|--jq=*|-q) cat "$FAKE_BODY"; exit 0 ;; esac
done
TAB=$(printf '\t')
CR=$(printf '\r')
sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e "s/$TAB/\\\\t/g" -e "s/$CR/\\\\r/g" "$FAKE_BODY" |
  awk 'BEGIN { printf "{\"body\":\"" } NR > 1 { printf "\\n" } { printf "%s", $0 } END { printf "\"}\n" }'
EOF
chmod +x "$tmp/bin/git" "$tmp/bin/gh"
LOG="$tmp/git.log"
GHLOG="$tmp/gh.log"
: > "$GHLOG"
export FAKE_GIT_MARK="$tmp/fake-git.mark" GH_LOG="$GHLOG"

# --- snapshots (a call changes nothing but the results and the body file)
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
  files_of "$tmp/work" > "$snapdir/$n.f_work"
  { for d in "$maingit/nightmill" "$slotgit/nightmill"; do
      [ -d "$d" ] && (cd "$d" && find . -type f ! -name 'pr-results-*' ! -name 'pr-body-*' | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done)
    done; } > "$snapdir/$n.records" 2>/dev/null
  return 0
}
verify_snap() {
  local s
  for s in refs stash st_main st_slot idx_main idx_slot f_main f_slot f_work records; do
    cmp -s "$snapdir/before.$s" "$snapdir/after.$s" || fail_ "$LABEL: $s changed, and this call may change only the results and the body file"
  done
}
verify_log() { # the script reads: it runs none of these git commands (decision 12)
  local line rest sub
  [ -f "$LOG" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    rest=$line
    case "$rest" in "-C "*) rest=${rest#-C * } ;; esac
    while :; do
      case "$rest" in
        "-c "*) rest=${rest#-c * } ;;
        *) break ;;
      esac
    done
    sub=${rest%% *}
    case "$sub" in
      push|fetch|commit|add|stash|reset|switch|checkout|merge|rebase|pull)
        fail_ "$LABEL: a git command it must not run: $line" ;;
      hash-object)
        case " $rest " in *" -w "*|*" --write "*) fail_ "$LABEL: a git command it must not run: $line" ;; esac ;;
    esac
  done < "$LOG"
}

# T <label> <args...>: runs the script under the shims between two snapshots; sets code, out, err.
# STDIN names the file the script reads (default /dev/null); PB_RUN the script to run (default scripts/pr-body.sh).
STDIN=""
T() {
  LABEL=$1
  shift
  : > "$LOG"
  rm -f "$FAKE_GIT_MARK"
  snap before
  (cd "${PB_CWD:-$tmp/work}" && GIT_LOG="$LOG" PATH="$tmp/bin:$PATH" bash "${PB_RUN:-$PB}" "$@" > "$tmp/o" 2> "$tmp/e" < "${STDIN:-/dev/null}")
  code=$?
  snap after
  out=$(cat "$tmp/o")
  err=$(cat "$tmp/e")
  verify_snap
  verify_log
}
Q() { # Q <args...>: the same without snapshots (setup of a scenario); sets code, out, err
  LABEL=setup
  : > "$LOG"
  rm -f "$FAKE_GIT_MARK"
  (cd "${PB_CWD:-$tmp/work}" && GIT_LOG="$LOG" PATH="$tmp/bin:$PATH" bash "${PB_RUN:-$PB}" "$@" > "$tmp/o" 2> "$tmp/e" < "${STDIN:-/dev/null}")
  code=$?
  out=$(cat "$tmp/o")
  err=$(cat "$tmp/e")
}
ck() { # ck <expected exit> <expected standard output>: the whole standard output, one final line feed, nothing on standard error
  [ "$code" = "$1" ] || fail_ "$LABEL: exit $code, expected $1 (stdout: $out; stderr: $err)"
  printf '%s\n' "$2" > "$tmp/exp"
  cmp -s "$tmp/o" "$tmp/exp" || fail_ "$LABEL: standard output was [$out], expected [$2]"
  [ -z "$err" ] || fail_ "$LABEL: standard error is not empty: $err"
  return 0
}
ck_empty() { # exit 0, nothing on either output
  [ "$code" = 0 ] || fail_ "$LABEL: exit $code, expected 0 (stdout: $out; stderr: $err)"
  [ ! -s "$tmp/o" ] || fail_ "$LABEL: standard output is not empty: $out"
  [ -z "$err" ] || fail_ "$LABEL: standard error is not empty: $err"
  return 0
}
no_pr_files() { # nothing of the script's own is on disk
  local f
  for f in "$NMD"/pr-results-* "$NMD"/pr-body-*; do
    [ ! -e "$f" ] || fail_ "$LABEL: $f exists"
  done
}
ck_usage() { # exit 2, the usage line on standard error, nothing on standard output, no git call, nothing written
  [ "$code" = 2 ] || fail_ "$LABEL: exit $code, expected 2"
  [ ! -s "$tmp/o" ] || fail_ "$LABEL: standard output is not empty: $out"
  [ "$err" = "$USAGE" ] || fail_ "$LABEL: standard error was [$err], expected the usage line"
  [ ! -s "$LOG" ] || fail_ "$LABEL: git ran: $(cat "$LOG")"
  no_pr_files
}
ck_nolog() { [ ! -s "$LOG" ] || fail_ "$LABEL: git ran: $(cat "$LOG")"; }

# --- the world
set_origin_cfg() { # set_origin_cfg <json>: origin/main gets a commit with that configuration; the slot keeps its base
  local blob idx tree c
  blob=$(printf '%s\n' "$1" | g -C "$main" hash-object -w --stdin)
  idx="$tmp/cfg.idx"
  rm -f "$idx"
  GIT_INDEX_FILE=$idx g -C "$main" read-tree "$BASE"
  GIT_INDEX_FILE=$idx g -C "$main" update-index --cacheinfo "100644,$blob,.claude/nightmill.json"
  tree=$(GIT_INDEX_FILE=$idx g -C "$main" write-tree)
  c=$(g -C "$main" commit-tree "$tree" -p "$BASE" -m cfg)
  g -C "$main" update-ref refs/remotes/origin/main "$c"
}
reset_state() {
  g -C "$slot" switch -q feat/119-x 2>/dev/null
  g -C "$slot" reset -q --hard "$BASE"
  g -C "$slot" clean -fdxq
  g -C "$slot" branch -D feat/119-other > /dev/null 2>&1
  g -C "$main" update-ref refs/remotes/origin/main "$BASE"
  rm -rf "$slotgit/nightmill" "$maingit/nightmill" "$tmp/work/x" "$tmp/work/y"
  return 0
}
mkc() { g -C "$slot" commit -q --allow-empty --cleanup=verbatim -m "$1"; }
fresh_next() { # fresh_next <c> <met list> <not met list>: the slot with the checkpoint commits of iteration 119
  local k
  reset_state
  for k in $2; do mkc "Iteration 119: criterion $k of $1: Does $k (#46)"; done
  for k in $3; do mkc "Iteration 119: criterion $k of $1 not met: Does $k (#46)"; done
}
# shellcheck disable=SC2016
write_bug() { printf '%s\n' '#!/usr/bin/env bash' 'count=$(bash src/x.sh)' '[ "$count" = 3 ] || { echo "FAIL: got $count"; exit 1; }' > "$slot/tests/bug.test.sh"; }
# shellcheck disable=SC2016
write_fast() { printf '%s\n' '#!/usr/bin/env bash' 'out=$(bash src/x.sh)' '[ "$out" = ok ] || exit 1' > "$slot/tests/fast.test.sh"; }
write_long() { local i=0; : > "$slot/tests/long.test.sh"; while [ "$i" -lt 55 ]; do i=$((i + 1)); printf 'echo "step %s"\n' "$i" >> "$slot/tests/long.test.sh"; done; }
fresh_fix() { # fresh_fix bug|long|fast: the slot with the tester's file (recorded, bug and long) committed with the fix
  reset_state
  mkdir -p "$slot/tests"
  case "$1" in
    bug) write_bug; bash "$TF" --record --dir "$slot" --issue 46 --round 0 -- tests/bug.test.sh > /dev/null 2>&1 || fail_ "setup: --record failed"; g -C "$slot" add tests/bug.test.sh ;;
    long) write_long; bash "$TF" --record --dir "$slot" --issue 46 --round 0 -- tests/long.test.sh > /dev/null 2>&1 || fail_ "setup: --record failed"; g -C "$slot" add tests/long.test.sh ;;
    fast) write_fast; g -C "$slot" add tests/fast.test.sh ;;
  esac
  g -C "$slot" commit -q -m "Fix the count (#46)"
}

# prep <case>: the slot, the start arguments (SA) and the expected criteria or verdict line (L2) of a fixture case
SA=()
L2=""
prep() {
  case "$1" in
    next-not-met|next-note)
      fresh_next 3 "1 2" "3"; L2="Criteria met: 2 of 3; not met: 3"; SA=(--skill next --iteration 119 --of 3) ;;
    next-part-1-of-2)
      fresh_next 4 "1 2" ""; L2="Criteria met: 2 of 2 in part 1 of 2"; SA=(--skill next --iteration 119 --of 4 --part 1 --parts 2 --list "1,2") ;;
    next-part-2-of-2)
      fresh_next 4 "3 4" ""; L2="Criteria met: 2 of 2 in part 2 of 2"; SA=(--skill next --iteration 119 --of 4 --part 2 --parts 2 --list "3,4") ;;
    next-part-none)
      fresh_next 2 "" ""; L2="Criteria met: 0 of 0 in part 1 of 2"; SA=(--skill next --iteration 119 --of 2 --part 1 --parts 2 --list none) ;;
    next-launches)
      fresh_next 3 "1 2 3" ""; set_origin_cfg "$CFG_LAUNCH"; L2="Criteria met: 3 of 3"; SA=(--skill next --iteration 119 --of 3) ;;
    next-budget)
      fresh_next 3 "1 2 3" ""; set_origin_cfg "$CFG_BUDGET"; L2="Criteria met: 3 of 3"; SA=(--skill next --iteration 119 --of 3) ;;
    next-*)
      fresh_next 3 "1 2 3" ""; L2="Criteria met: 3 of 3"; SA=(--skill next --iteration 119 --of 3) ;;
    fix-long-diff)
      fresh_fix long; L2="Verdict: reproduced yes, fixed verified"; SA=(--skill fix) ;;
    fix-fast-lane)
      fresh_fix fast; L2="Verdict: reproduced yes, fixed verified"; SA=(--skill fix) ;;
    fix-partial-dispute)
      fresh_fix bug; L2="Verdict: reproduced yes, fixed partial"; SA=(--skill fix) ;;
    fix-*)
      fresh_fix bug; L2="Verdict: reproduced yes, fixed verified"; SA=(--skill fix) ;;
    *) fail_ "prep: unknown case $1" ;;
  esac
}
CASES="next-all-met next-not-met next-findings next-extra-round next-blocking-open next-dispute next-manual-not-done next-manual-not-done-trigger next-maintainer-asked next-budget next-part-1-of-2 next-part-2-of-2 next-part-none next-resumed-review next-resumed-review-author next-resumed-criterion next-draft next-launches fix-verified fix-partial-dispute fix-long-diff fix-fast-lane fix-left-lane fix-draft"

do_start() { Q --start --dir "$slot" --issue 46 "${SA[@]}"; [ "$code" = 0 ] || fail_ "setup: --start exit $code: $out $err"; }
do_add() { # do_add <entries file>
  STDIN="$1" Q --add --dir "$slot" --issue 46; STDIN=""
  [ "$code" = 0 ] || fail_ "setup: --add exit $code: $out $err"
}
# the results file edits of step 5: the file is plain text, line 1 is the header
res_drop() { awk -v k="$1" 'NR == 1 || index($0, k " ") != 1' "$RESULTS" > "$tmp/r.new" && cat "$tmp/r.new" > "$RESULTS"; }
res_del_line() { grep -vxF -- "$1" "$RESULTS" > "$tmp/r.new"; cat "$tmp/r.new" > "$RESULTS"; }
res_append() { printf '%s\n' "$1" >> "$RESULTS"; }
res_replace() { res_del_line "$1"; res_append "$2"; }
cksum_results() { cksum "$RESULTS"; }

# ---------------------------------------------------------------------------------------------------------------
echo "== 1: help and usage errors"
reset_state
T "help first" -h
ck 0 "$USAGE"; ck_nolog
T "--help first" --help
ck 0 "$USAGE"; ck_nolog
T "help last" --start --dir "$slot" --issue 46 --skill fix -h
ck 0 "$USAGE"; ck_nolog
T "--help last" --build --dir "$slot" --help
ck 0 "$USAGE"; ck_nolog
T "--help in the middle" --add --help --dir "$slot"
ck 0 "$USAGE"; ck_nolog
uc() { local label=$1; shift; T "$label" "$@"; ck_usage; }
uc "no mode" --dir "$slot" --issue 46
uc "two modes" --start --build --dir "$slot" --issue 46 --skill fix
uc "two modes, add and build" --add --build --dir "$slot" --issue 46
uc "dir relative" --build --dir tests --issue 46
uc "dir missing" --build --issue 46
uc "issue missing" --build --dir "$slot"
uc "issue 0" --build --dir "$slot" --issue 0
uc "issue with 10 digits" --build --dir "$slot" --issue 1234567890
uc "issue not a number" --build --dir "$slot" --issue x
uc "skill story" --start --dir "$slot" --issue 46 --skill story
uc "skill missing" --start --dir "$slot" --issue 46
uc "next without of" --start --dir "$slot" --issue 46 --skill next --iteration 119
uc "next without iteration" --start --dir "$slot" --issue 46 --skill next --of 3
uc "iteration 0" --start --dir "$slot" --issue 46 --skill next --iteration 0 --of 3
uc "of 0" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 0
uc "fix with of" --start --dir "$slot" --issue 46 --skill fix --of 3
uc "fix with iteration" --start --dir "$slot" --issue 46 --skill fix --iteration 119
uc "fix with part" --start --dir "$slot" --issue 46 --skill fix --part 1 --parts 2 --list 1
uc "part without list" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 1
uc "part and parts without list" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 1 --parts 2
uc "list without part" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --list 1,2
uc "parts 1" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 1 --parts 1 --list 1
uc "part above parts" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 3 --parts 2 --list 1
uc "list above of" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 1 --parts 2 --list 4
uc "list with a repeat" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 1 --parts 2 --list 1,1
uc "list with a space" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --part 1 --parts 2 --list "1, 2"
uc "add with a flag of start" --add --dir "$slot" --issue 46 --skill next
uc "build with a flag of start" --build --dir "$slot" --issue 46 --of 3
uc "flag twice" --build --dir "$slot" --dir "$slot" --issue 46
uc "flag twice, issue" --build --dir "$slot" --issue 46 --issue 47
uc "flag without value (next word is a flag)" --build --dir --issue 46
uc "flag without value (last word)" --build --dir "$slot" --issue
uc "unknown word" --build --dir "$slot" --issue 46 bogus
uc "unknown flag" --build --dir "$slot" --issue 46 --bogus 1

# ---------------------------------------------------------------------------------------------------------------
echo "== 2: the file"
fresh_next 3 "1 2 3" ""
T "start next" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3
ck 0 "results${TAB}$RESULTS"
[ "$(sed -n '1p' "$RESULTS")" = "nightmill pr results 1${TAB}46${TAB}next${TAB}feat/119-x${TAB}119${TAB}3${TAB}-${TAB}-${TAB}-" ] ||
  fail_ "start next: line 1 of the results file is [$(sed -n '1p' "$RESULTS")]"
[ "$(wc -l < "$RESULTS" | tr -d ' ')" = 1 ] || fail_ "start next: the file holds more than line 1"
T "start next, a part" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 4 --part 1 --parts 2 --list 1,2
ck 0 "results${TAB}$RESULTS"
[ "$(sed -n '1p' "$RESULTS")" = "nightmill pr results 1${TAB}46${TAB}next${TAB}feat/119-x${TAB}119${TAB}4${TAB}1${TAB}2${TAB}1,2" ] ||
  fail_ "start a part: line 1 of the results file is [$(sed -n '1p' "$RESULTS")]"
T "start fix" --start --dir "$slot" --issue 46 --skill fix
ck 0 "results${TAB}$RESULTS"
[ "$(sed -n '1p' "$RESULTS")" = "nightmill pr results 1${TAB}46${TAB}fix${TAB}feat/119-x${TAB}-${TAB}-${TAB}-${TAB}-${TAB}-" ] ||
  fail_ "start fix: line 1 of the results file is [$(sed -n '1p' "$RESULTS")]"

# every key once, once keys last, many keys in order
T "start again" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3
ck 0 "results${TAB}$RESULTS"
STDIN="$FX/next-all-met.entries" T "add the entries of next-all-met" --add --dir "$slot" --issue 46
ck_empty
STDIN="" ; printf 'model-tester haiku\n' > "$tmp/in2"
STDIN="$tmp/in2" T "add a later launch of the tester" --add --dir "$slot" --issue 46
ck_empty
[ "$(grep '^tester-criteria ' "$RESULTS")" = "$(grep '^tester-criteria ' "$FX/next-all-met.entries")" ] ||
  fail_ "the tester-criteria entries are not in the order added"
[ "$(grep -c '^implementer-criterion ' "$RESULTS")" = 3 ] || fail_ "the implementer-criterion entries are not kept"
[ "$(grep '^model-tester ' "$RESULTS" | tail -n 1)" = "model-tester haiku" ] || fail_ "model-tester: the last launch does not stand last"
T "build after a later launch of the tester" --build --dir "$slot" --issue 46
ck 0 "body${TAB}$BODY${NL}line${TAB}Criteria met: 3 of 3"
sed 's/tester role on opus/tester role on haiku/' "$FX/next-all-met.md" > "$tmp/exp.md"
cmp -s "$BODY" "$tmp/exp.md" || fail_ "the last launch of the tester counts: the body differs: $(diff "$tmp/exp.md" "$BODY" | head -n 6)"
# --start replaces the file and removes the body
[ -f "$BODY" ] || fail_ "the build wrote no body file"
T "start removes the body" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3
ck 0 "results${TAB}$RESULTS"
[ ! -e "$BODY" ] || fail_ "--start left the body file of the issue"
[ "$(wc -l < "$RESULTS" | tr -d ' ')" = 1 ] || fail_ "--start left the old entries in the file"
# values are kept as written: no expansion, a tab and a backslash kept, a trailing CR removed
# shellcheck disable=SC2016
V='cause a $(touch x) `touch y` b\c'"${TAB}"'d "q" $HOME'
printf '%s\n' "$V" > "$tmp/in3"
printf 'fix done%s\n' "$CR" >> "$tmp/in3"
STDIN="$tmp/in3" T "a value is kept as written" --add --dir "$slot" --issue 46
ck_empty
grep -qxF -- "$V" "$RESULTS" || fail_ "the value with \$(...), a backtick, a tab and a backslash was not kept as written"
grep -qxF -- 'fix done' "$RESULTS" || fail_ "the trailing CR of an entry was not removed"
[ ! -e "$tmp/work/x" ] && [ ! -e "$slot/x" ] && [ ! -e "$tmp/work/y" ] || fail_ "a value was expanded by the shell: a file x or y appeared"
# a line that breaks the form: the whole call adds nothing
bad_add() { # bad_add <label> <bad line> [<shown line>]
  local shown=${3:-$2} before after
  printf 'check bash tests/check.sh: green\n%s\n' "$2" > "$tmp/in4"
  before=$(cksum_results)
  STDIN="$tmp/in4" T "$1" --add --dir "$slot" --issue 46
  after=$(cksum_results)
  ck 2 "Stopped: pr-body.sh: line 2 of the entries is not \"<key> <value>\" of a known key: \"$shown\". Nothing was added."
  [ "$before" = "$after" ] || fail_ "$1: the call added a line, and it may add nothing"
}
bad_add "unknown key" "bogus x"
bad_add "round x" "round x"
bad_add "round 0" "round 0"
bad_add "reproduced maybe" "reproduced maybe"
bad_add "fixer-result halfway" "fixer-result halfway"
bad_add "withheld without the prefix" "withheld no prefix"
bad_add "manual maybe" "manual maybe it was"
bad_add "a key with no value" "check"
bad_add "a note of another form" "note The rest is filed somewhere."
bad_add "implementer-launch fix x" "implementer-launch fix x"
bad_add "implementer-launch 1,,2" "implementer-launch 1,,2"
bad_add "implementer-launch fix 0" "implementer-launch fix 0"
bad_add "implementer-launch 0" "implementer-launch 0"
bad_add "implementer-launch with a space" "implementer-launch 1, 2"
bad_add "implementer-launch nothing" "implementer-launch fix"
long="bogus $(printf 'a%.0s' $(seq 1 94))"
bad_add "a line cut to 80 characters" "$long" "$(printf '%s' "$long" | cut -c1-80)"
# no results yet, another branch, another issue
reset_state
T "add before start" --add --dir "$slot" --issue 46
ck 4 "Stopped: pr-body.sh: no results of #46 on feat/119-x; the run did not start them. Nothing was changed."
T "build before start" --build --dir "$slot" --issue 46
ck 4 "Stopped: pr-body.sh: no results of #46 on feat/119-x; the run did not start them. Nothing was changed."
Q --start --dir "$slot" --issue 46 --skill fix
T "add for another issue" --add --dir "$slot" --issue 47
ck 4 "Stopped: pr-body.sh: no results of #47 on feat/119-x; the run did not start them. Nothing was changed."
g -C "$slot" switch -q -c feat/119-other
T "add after a switch to another branch" --add --dir "$slot" --issue 46
ck 4 "Stopped: pr-body.sh: no results of #46 on feat/119-other; the run did not start them. Nothing was changed."
T "build after a switch to another branch" --build --dir "$slot" --issue 46
ck 4 "Stopped: pr-body.sh: no results of #46 on feat/119-other; the run did not start them. Nothing was changed."
g -C "$slot" switch -q --detach
T "start on no branch" --start --dir "$slot" --issue 46 --skill fix
case "$code:$out" in
  "2:Stopped: pr-body.sh could not read $slot: "*". Nothing was changed.") ;;
  *) fail_ "start on no branch: exit $code and [$out], expected the could-not-read line" ;;
esac
reset_state

# ---------------------------------------------------------------------------------------------------------------
echo "== 3: today's bodies, as snapshots"
body_of() { # body_of <case>: the case's expected body, built and compared
  local name=$1
  prep "$name"
  T "$name: start" --start --dir "$slot" --issue 46 "${SA[@]}"
  ck 0 "results${TAB}$RESULTS"
  STDIN="$FX/$name.entries" T "$name: add" --add --dir "$slot" --issue 46
  ck_empty
  T "$name: build" --build --dir "$slot" --issue 46
  ck 0 "body${TAB}$BODY${NL}line${TAB}$L2"
  if cmp -s "$BODY" "$FX/$name.md"; then :; else fail_ "$name: the body differs from tests/fixtures/pr-body/$name.md: $(diff "$FX/$name.md" "$BODY" | head -n 12)"; fi
  cp "$BODY" "$tmp/bodies/$name.md"
  printf '%s\n' "$L2" > "$tmp/bodies/$name.line"
  # step 4: the one verdict.sh call's reads
  case "$name" in
    next-*)
      [ "$(grep -c 'log --reverse --format=%s origin/main\.\.HEAD' "$LOG")" = 1 ] ||
        fail_ "$name: the build did not read the commits once for the Criteria met line: $(cat "$LOG")" ;;
    fix-*)
      [ "$(grep -c 'log --reverse --format=%s' "$LOG")" = 0 ] || fail_ "$name: a /fix build read the checkpoint commits" ;;
  esac
}
for c in $CASES; do body_of "$c"; done
# next-note: the entries of next-not-met, built once, then a note entry and a second build
prep next-not-met
T "next-note: start" --start --dir "$slot" --issue 46 "${SA[@]}"
STDIN="$FX/next-not-met.entries" T "next-note: add the entries of next-not-met" --add --dir "$slot" --issue 46
T "next-note: first build" --build --dir "$slot" --issue 46
ck 0 "body${TAB}$BODY${NL}line${TAB}Criteria met: 2 of 3; not met: 3"
cmp -s "$BODY" "$FX/next-not-met.md" || fail_ "next-note: the first body differs from next-not-met.md"
STDIN="$FX/next-note.entries" T "next-note: add the note" --add --dir "$slot" --issue 46
ck_empty
T "next-note: second build" --build --dir "$slot" --issue 46
ck 0 "body${TAB}$BODY${NL}line${TAB}Criteria met: 2 of 3; not met: 3"
cmp -s "$BODY" "$FX/next-note.md" || fail_ "next-note: the body differs from next-note.md: $(diff "$FX/next-note.md" "$BODY" | head -n 12)"
cp "$BODY" "$tmp/bodies/next-note.md"
printf '%s\n' "Criteria met: 2 of 3; not met: 3" > "$tmp/bodies/next-note.line"
# the launches line (iteration 122, #549, decision 7): its words, a resumed run, <g> from the base configuration
LL3='- Implementer launches: 3 (2 for the criteria, at most 2 criteria per launch; 1 in fix rounds)'
launches_of() { # launches_of <label> <case> <configuration or ""> <extra entries file or ""> <the line expected>
  prep "$2"
  [ -z "$3" ] || set_origin_cfg "$3"
  Q --start --dir "$slot" --issue 46 "${SA[@]}"
  do_add "$FX/$2.entries"
  [ -z "$4" ] || do_add "$4"
  T "$1" --build --dir "$slot" --issue 46
  [ "$code" = 0 ] || fail_ "$1: the build exit $code: $out"
  [ "$(grep -c '^- Implementer launches' "$BODY")" = 1 ] || fail_ "$1: the body has $(grep -c '^- Implementer launches' "$BODY") launches lines, expected 1"
  grep -qxF -- "$5" "$BODY" || fail_ "$1: the body lacks the line [$5]: $(grep 'launches' "$BODY")"
}
printf 'resumed 3\n' > "$tmp/resumed.entries"
launches_of "launches, a resumed run" next-launches "" "$tmp/resumed.entries" "${LL3/Implementer launches:/Implementer launches in this run:}"
launches_of "launches, no key in the configuration" next-launches "$CFG_MAIN" "" "${LL3/at most 2/at most 1}"
launches_of "launches, the key 9" next-launches "$CFG_LAUNCH9" "" "${LL3/at most 2/at most 1}"
printf 'implementer-launch none\n' > "$tmp/none.entries"
launches_of "launches, the none launch of a part" next-part-none "" "$tmp/none.entries" "- Implementer launches: 1 (1 for the criteria, at most 1 criteria per launch; 0 in fix rounds)"
for c in $CASES; do
  [ "$c" = next-launches ] && continue
  ! grep -q 'launches' "$FX/$c.md" || fail_ "$c: a body without implementer-launch entries has a launches line"
done

# the body ends with one line feed, holds no CR and no trailing space
for f in "$tmp"/bodies/*.md; do
  [ "$(tail -c 1 "$f" | od -An -c | tr -d ' ')" = '\n' ] || fail_ "$(basename "$f"): the body does not end with a line feed"
  [ "$(tail -n 1 "$f")" != "" ] || fail_ "$(basename "$f"): the body ends with an empty line"
  ! grep -q "$CR" "$f" || fail_ "$(basename "$f"): the body holds a CR"
  ! grep -q ' $' "$f" || fail_ "$(basename "$f"): the body holds a trailing space"
done

# ---------------------------------------------------------------------------------------------------------------
echo "== 4: the lines come from verdict.sh"
prep fix-verified
sed 's/^fixer-result complete$/fixer-result failed/' "$FX/fix-verified.entries" > "$tmp/failed.entries"
T "fix: start" --start --dir "$slot" --issue 46 "${SA[@]}"
STDIN="$tmp/failed.entries" T "fix: add a failed fixer" --add --dir "$slot" --issue 46
T "fix: the fixer failed" --build --dir "$slot" --issue 46
ck 2 'Stopped: verdict.sh: the facts "yes failed opened" cannot occur together. Nothing was printed for the verdict.'
[ ! -e "$BODY" ] || fail_ "fix: a failed fixer left a body file"
# a copy of the plugin's scripts where verdict.sh prints a marker: the body carries it
mkdir -p "$tmp/plug"
cp -R "$here/scripts" "$tmp/plug/scripts"
cat > "$tmp/plug/scripts/verdict.sh" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --criteria) echo "Criteria met: MARKER of 3" ;;
  --verdict) echo "Verdict: MARKER" ;;
  *) exit 2 ;;
esac
EOF
marker_case() { # marker_case <case> <marker line>
  prep "$1"
  T "marker $1: start" --start --dir "$slot" --issue 46 "${SA[@]}"
  STDIN="$FX/$1.entries" T "marker $1: add" --add --dir "$slot" --issue 46
  PB_RUN="$tmp/plug/scripts/pr-body.sh" T "marker $1: build" --build --dir "$slot" --issue 46
  ck 0 "body${TAB}$BODY${NL}line${TAB}$2"
  grep -qxF -- "$2" "$BODY" || fail_ "marker $1: the body does not carry the line verdict.sh printed"
}
marker_case next-all-met "Criteria met: MARKER of 3"
marker_case fix-verified "Verdict: MARKER"

# ---------------------------------------------------------------------------------------------------------------
echo "== 5: a missing result"
check_lack() { # check_lack <label> <keys, comma-separated>: the build of the edited file stops with that line
  T "$1" --build --dir "$slot" --issue 46
  ck 3 "Stopped: pr-body.sh: the results of #46 lack $2. No body was written."
  [ ! -e "$BODY" ] || fail_ "$1: a body file exists, and a missing result writes none"
}
scenario() { # scenario <case>: start, add, build; the body file exists afterwards
  prep "$1"
  Q --start --dir "$slot" --issue 46 "${SA[@]}"
  do_add "$FX/$1.entries"
  Q --build --dir "$slot" --issue 46
  [ "$code" = 0 ] || fail_ "setup $1: the first build exit $code: $out"
  [ -f "$BODY" ] || fail_ "setup $1: the first build wrote no body file"
}
lack_each() { # lack_each <case> <keys...>
  local name=$1 key
  shift
  for key in "$@"; do
    scenario "$name"
    res_drop "$key"
    check_lack "$name without $key" "$key"
  done
}
lack_each next-all-met model-tester model-implementer model-reviewer tester-criteria implementer-criterion check manual review
lack_each next-not-met implementer-test
lack_each next-part-1-of-2 title
lack_each next-resumed-review model-reviewer check manual review
lack_each fix-verified model-tester model-fixer model-reviewer tester-criteria tester-failing cause fix check manual reproduced fixer-result review
lack_each fix-fast-lane model-fixer fast-test fast-test-file cause fix check manual reproduced fixer-result
# two keys are both named, in the table's order
scenario next-all-met
res_drop manual; res_drop model-tester
check_lack "next-all-met without manual and model-tester" "model-tester, manual"
scenario next-all-met
res_drop review; res_drop check
check_lack "next-all-met without review and check" "check, review"
scenario fix-verified
res_drop fix; res_drop check
check_lack "fix-verified without fix and check" "check, fix"

check_incomplete() { # check_incomplete <label> <what>
  T "$1" --build --dir "$slot" --issue 46
  ck 3 "Stopped: pr-body.sh: the results of #46 are not complete: $2. No body was written."
  [ ! -e "$BODY" ] || fail_ "$1: a body file exists, and a malformed result writes none"
}
scenario fix-fast-lane
res_append "review 0 Review: no findings"
check_incomplete "the fast lane has a review entry" "the fast lane has a review entry"
scenario fix-fast-lane
res_append "model-tester opus"
check_incomplete "the fast lane has a model-tester entry" "the fast lane has a model-tester entry"
scenario next-findings
res_append "round 4"
check_incomplete "round past the extra round" "round 4 is past the extra round, round 3"
scenario next-all-met
res_append "sent 2 - blocking a.sh:3 the loop stops one short"
check_incomplete "sent without its round" "sent 2 has no round 2"
scenario next-all-met
res_append "answer 1 test_a still fails for the right reason"
check_incomplete "answer without its round" "answer 1 has no round 1"
scenario next-all-met
res_del_line "review 0 Advisory: 0"
check_incomplete "a review without its Advisory line" "review 0 has no Advisory: line"
scenario next-all-met
res_del_line "review 0 Blocking: 0"
check_incomplete "a review without its Blocking line" "review 0 has no Blocking: line"
scenario next-all-met
res_replace "review 0 Blocking: 0" "review 0 Blocking: 1"
check_incomplete "Blocking count that is not its lines" "review 0 says Blocking: 1 and has 0 blocking lines"
scenario next-findings
res_replace "review 2 Advisory: 1" "review 2 Advisory: 2"
check_incomplete "Advisory count that is not its lines" "review 2 says Advisory: 2 and has 1 advisory lines"
scenario next-all-met
res_append "tester-criteria 4. Closes the file -> test_closes_file (tests/b.test.sh)"
check_incomplete "a fourth tester-criteria line" "tester-criteria has 4 lines, expected 3"
scenario next-all-met
res_del_line "tester-criteria 2. Reads the file -> test_reads_file (tests/a.test.sh)"
res_del_line "tester-criteria 3. Names the key -> test_names_key (tests/b.test.sh)"
res_append "tester-criteria 3. Reads the file -> test_reads_file (tests/a.test.sh)"
res_append "tester-criteria 2. Names the key -> test_names_key (tests/b.test.sh)"
check_incomplete "tester-criteria out of order" 'tester-criteria line 2 does not begin "2. "'
scenario fix-verified
res_append "tester-criteria 2. Another -> test_other (tests/bug.test.sh)"
check_incomplete "fix: a second tester-criteria line" "tester-criteria has 2 lines, expected 1"
# the order of the checks
scenario next-all-met
res_drop check
res_replace "review 0 Blocking: 0" "review 0 Blocking: 1"
check_lack "a missing result is checked first" "check"
scenario next-all-met
res_append "sent 2 - blocking a.sh:3 the loop stops one short"
res_replace "review 0 Blocking: 0" "review 0 Blocking: 1"
check_incomplete "the sent check comes before the review check" "sent 2 has no round 2"

# ---------------------------------------------------------------------------------------------------------------
echo "== 6: the closing keyword"
for f in "$tmp"/bodies/*.md; do
  n=$(basename "$f" .md)
  [ "$(grep -cE '^(Closes|Fixes|Part of) #' "$f")" = 1 ] || fail_ "$n: the body has $(grep -cE '^(Closes|Fixes|Part of) #' "$f") closing or part lines, expected 1"
  want='Closes #46'
  case "$n" in
    next-part-1-of-2) want='Part of #46 (part 1 of 2).' ;;
    next-part-none) want='Part of #46 (part 1 of 2).' ;;
    fix-*) want='Fixes #46' ;;
  esac
  [ "$(grep -E '^(Closes|Fixes|Part of) #' "$f")" = "$want" ] || fail_ "$n: the closing line is [$(grep -E '^(Closes|Fixes|Part of) #' "$f")], expected [$want]"
done
bash "$here/scripts/parts.sh" --scan --issue 46 --pr "$tmp/bodies/next-part-1-of-2.md" > "$tmp/scan.out" 2>&1 || fail_ "parts.sh --scan finds a closing keyword in the body of part 1: $(cat "$tmp/scan.out")"
# a part that is not the last is scanned: a finding, the title and a commit message each give exit 1, the hit and no body
part1_variant() { # part1_variant <label> <entries file> <expected out, @H@ for the commit's short hash> [<commit message>]
  local h exp=${3:-}
  prep next-part-1-of-2
  if [ -n "${4:-}" ]; then
    mkc "$4"
    h=$(g -C "$slot" rev-parse --short=7 HEAD)
    exp=${exp//@H@/$h}
  fi
  Q --start --dir "$slot" --issue 46 "${SA[@]}"
  do_add "$2"
  T "$1" --build --dir "$slot" --issue 46
  ck 1 "$exp"
  [ ! -e "$BODY" ] || fail_ "$1: a body file exists, and a scan hit writes none"
}
ln=$(grep -nxF -- '- advisory a.sh:3 the name is long' "$FX/next-part-1-of-2.md" | head -n 1 | cut -d: -f1)
sed 's/the name is long/this closes #46/' "$FX/next-part-1-of-2.entries" > "$tmp/p1-finding.entries"
part1_variant "part 1: a finding that closes the issue" "$tmp/p1-finding.entries" "parts: closing keyword in the body, line $ln: \"closes #46\""
sed 's/^title .*/title Part 1 of 2: fixes #46/' "$FX/next-part-1-of-2.entries" > "$tmp/p1-title.entries"
part1_variant "part 1: a title that closes the issue" "$tmp/p1-title.entries" 'parts: closing keyword in the title: "fixes #46"'
part1_variant "part 1: a commit message that closes the issue" "$FX/next-part-1-of-2.entries" 'parts: closing keyword in commit @H@, line 1: "Resolves #46"' "Resolves #46"
# the last part is not scanned: the same finding is written
prep next-part-2-of-2
sed 's/the name is long/this closes #46/' "$FX/next-part-2-of-2.entries" > "$tmp/p2-finding.entries"
Q --start --dir "$slot" --issue 46 "${SA[@]}"
do_add "$tmp/p2-finding.entries"
T "part 2: the same finding is written" --build --dir "$slot" --issue 46
ck 0 "body${TAB}$BODY${NL}line${TAB}Criteria met: 2 of 2 in part 2 of 2"
grep -qxF -- '- advisory a.sh:3 this closes #46' "$BODY" || fail_ "part 2: the finding was not written"
# a story of one pull request and a bug are not scanned
prep next-all-met
sed 's/^review 0 Review: no findings$/review 0 Review: findings/; s/^review 0 Advisory: 0$/review 0 Advisory: 1/' "$FX/next-all-met.entries" > "$tmp/one.entries"
printf 'review 0 - advisory a.sh:3 this closes #46\n' >> "$tmp/one.entries"
Q --start --dir "$slot" --issue 46 "${SA[@]}"
do_add "$tmp/one.entries"
T "a story of one pull request is not scanned" --build --dir "$slot" --issue 46
ck 0 "body${TAB}$BODY${NL}line${TAB}Criteria met: 3 of 3"

# ---------------------------------------------------------------------------------------------------------------
echo "== 7: the guard's answer to each body"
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
for f in "$tmp"/bodies/*.md; do
  n=$(basename "$f" .md)
  line=$(cat "$tmp/bodies/$n.line")
  seen=$((seen + 1))
  cp "$f" "$tmp/gh-body"
  CLAUDE_PROJECT_DIR="$main" PATH="$tmp/gbin:$PATH" bash "$GUARD" <<< "$EVENT" > "$tmp/go" 2> "$tmp/ge"
  gcode=$?
  gerr=$(cat "$tmp/ge")
  if is_full "$line"; then
    full=$((full + 1))
    [ "$gcode" = 0 ] || fail_ "guard: the body of $n with [$line] is a full result and was refused: $gerr"
  else
    refused=$((refused + 1))
    [ "$gcode" = 2 ] || fail_ "guard: the body of $n with [$line] is not a full result and gave exit $gcode"
    case "$gerr" in
      *"auto-merge of a pull request whose verdict is \"$line\""*) ;;
      *) fail_ "guard: the refusal for $n does not name the line [$line]: $gerr" ;;
    esac
  fi
done
[ "$seen" -ge 24 ] || fail_ "guard: only $seen bodies were tried"
[ "$full" -ge 15 ] || fail_ "guard: only $full full bodies were tried"
[ "$refused" -ge 2 ] || fail_ "guard: only $refused bodies that are not full were tried"

# ---------------------------------------------------------------------------------------------------------------
echo "== 8: errors, and what it changes"
reset_state
T "dir is a subfolder" --build --dir "$slot/src" --issue 46
ck 2 "Stopped: pr-body.sh could not read $slot/src: not the top of a git working tree. Nothing was changed."
T "dir outside a repository" --build --dir "$tmp/outside" --issue 46
ck 2 "Stopped: pr-body.sh could not read $tmp/outside: not the top of a git working tree. Nothing was changed."
T "dir missing" --build --dir "$tmp/nope" --issue 46
ck 2 "Stopped: pr-body.sh could not read $tmp/nope: not the top of a git working tree. Nothing was changed."
T "start in a subfolder" --start --dir "$slot/src" --issue 46 --skill fix
ck 2 "Stopped: pr-body.sh could not read $slot/src: not the top of a git working tree. Nothing was changed."
prep fix-verified
Q --start --dir "$slot" --issue 46 "${SA[@]}"
do_add "$FX/fix-verified.entries"
export FAKE_GIT_FAIL=diff
T "git diff fails" --build --dir "$slot" --issue 46
unset FAKE_GIT_FAIL
ck 2 "Stopped: pr-body.sh could not read $slot: git diff failed: fake git: boom. Nothing was changed."
[ ! -s "$GHLOG" ] || fail_ "the script ran gh: $(cat "$GHLOG")"

# ---------------------------------------------------------------------------------------------------------------
echo "== 9: --again keeps the results of the stopped run (iteration 148, #528, decision 9)"
case "$USAGE" in *--again*) ;; *) fail_ "again: the usage line does not name --again: $USAGE" ;; esac
reset_state
Q --start --dir "$slot" --issue 46 --skill fix
cat > "$tmp/kept" <<'EOF'
model-tester sonnet
tester-criteria 1. Counts three -> counts three (tests/bug.test.sh)
tester-failing counts three: fails: got 2
model-fixer opus
cause the loop stops one short
fix the loop runs to the end
check bash tests/check.sh: green
reproduced yes
fixer-result complete
lane Lane: long: review.fastLane is not valid.
fast-test counts three: fails before, passes after
fast-test-file tests/bug.test.sh
EOF
cat > "$tmp/dropped" <<'EOF'
model-reviewer opus
round 1
sent 1 - blocking a.sh:3 the loop stops one short
review 0 Review: findings
review 0 - blocking a.sh:3 the loop stops one short
answer 1 counts three still fails for the right reason
dispute counts three: the fixture is wrong
dispute-set-aside counts three
dispute-committed counts three
manual done it was run by hand
withheld Auto-merge is not enabled: it touches the guard.
draft Auto-merge is not enabled: rebasing feat/119-x on origin/main conflicts in a.sh
note The rest is filed as #9 (the rest), a new story under the same epic.
EOF
do_add "$tmp/kept"
do_add "$tmp/dropped"
head1=$(sed -n '1p' "$RESULTS")
T "start --again" --start --dir "$slot" --issue 46 --skill fix --again
ck 0 "results${TAB}$RESULTS"
[ "$(sed -n '1p' "$RESULTS")" = "$head1" ] || fail_ "--again changed line 1: [$(sed -n '1p' "$RESULTS")]"
while IFS= read -r l; do
  grep -qxF -- "$l" "$RESULTS" || fail_ "--again dropped [$l]"
done < "$tmp/kept"
while IFS= read -r l; do
  ! grep -qxF -- "$l" "$RESULTS" || fail_ "--again kept [$l]"
done < "$tmp/dropped"
reset_state
uc "--again with --skill next" --start --dir "$slot" --issue 46 --skill next --iteration 119 --of 3 --again
uc "--again with --add" --add --dir "$slot" --issue 46 --again
uc "--again with --build" --build --dir "$slot" --issue 46 --again

# ---------------------------------------------------------------------------------------------------------------
echo "== 10: --findings reads the open findings of an open pull request (iteration 150, #712, decision 5)"
# the body of the pull request is what the fake gh answers; the call has no --dir and runs in the main checkout
findings() { # findings <label> <body file>
  : > "$GHLOG"
  FAKE_BODY="$2" PB_CWD="$main" T "$1" --findings --issue 46 --pr 55
  grep -q '^pr view 55' "$GHLOG" || fail_ "$1: the body was not read with gh pr view 55: $(cat "$GHLOG")"
}
# head_of <round> <granted> <blocking> <disputes> <stands> <verdict>: the six fact lines
head_of() {
  printf 'round\t%s\ngranted\t%s\nblocking\t%s\ndisputes\t%s\nstands\t%s\nverdict\t%s' "$1" "$2" "$3" "$4" "$5" "$6"
}
OPEN_A='- blocking a.sh:3 the loop stops one short'
OPEN_B='- blocking b.sh:7 the guard is skipped'
reset_state
findings "findings of /next" "$FX/granted-next-before.md"
ck 0 "$(head_of 3 0 2 0 no none)${NL}$OPEN_A${NL}$OPEN_B"
findings "findings of /fix, partial" "$FX/granted-fix-before.md"
ck 0 "$(head_of 3 0 1 0 no 'Verdict: reproduced yes, fixed partial')${NL}$OPEN_A"
findings "findings of /fix, verified" "$FX/fix-verified.md"
ck 0 "$(head_of 1 0 0 0 no 'Verdict: reproduced yes, fixed verified')"
findings "findings of /spec" "$FX/granted-spec-before.md"
ck 0 "$(head_of 3 0 1 0 no none)${NL}- blocking docs/specs/iteration-119-x.md:9 the exit code is not named"
findings "findings after two fix rounds" "$FX/next-findings.md"
ck 0 "$(head_of 3 0 0 0 no none)"
findings "findings after an extra round" "$FX/next-extra-round.md"
ck 0 "$(head_of 4 0 0 0 no none)"
findings "findings after a granted round" "$FX/granted-next-repeated.md"
ck 0 "$(head_of 4 1 2 0 no none)${NL}- blocking a.sh:5 the loop stops one short${NL}- blocking d.sh:2 the path is not quoted"
findings "findings after two granted rounds" "$FX/granted-next-second.md"
ck 0 "$(head_of 5 2 0 0 no none)"
findings "findings without a Review section (the fast lane)" "$FX/fix-fast-lane.md"
ck 0 "$(head_of 1 0 0 0 no 'Verdict: reproduced yes, fixed verified')"
sed "s/\$/$CR/" "$FX/granted-next-before.md" > "$tmp/crlf.md"
findings "findings of a body with CRLF" "$tmp/crlf.md"
ck 0 "$(head_of 3 0 2 0 no none)${NL}$OPEN_A${NL}$OPEN_B"
awk '{ print } /^- Check: / { print "- tester'"'"'s answer to the code review in fix round 1: test_adds_flag (tests/a.test.sh): stands: the spec names the flag" }' \
  "$FX/granted-next-before.md" > "$tmp/stands.md"
findings "findings of a body with a tester's stands:" "$tmp/stands.md"
ck 0 "$(head_of 3 0 2 0 yes none)${NL}$OPEN_A${NL}$OPEN_B"
findings "findings of a body with open disputes" "$FX/next-dispute.md"
[ "$code" = 0 ] || fail_ "findings, disputes: exit $code: $out $err"
grep -qxF "disputes${TAB}2" "$tmp/o" || fail_ "findings, disputes: no line disputes<TAB>2: $out"
grep -qxF "blocking${TAB}0" "$tmp/o" || fail_ "findings, disputes: no line blocking<TAB>0: $out"
refused() { # refused <label> <body file>: exit 3
  findings "$1" "$2"
  [ "$code" = 3 ] || fail_ "$1: exit $code, expected 3 (stdout: $out; stderr: $err)"
}
{ cat "$FX/granted-next-before.md"; printf '\n'; sed -n '/^## Review$/,$p' "$FX/granted-next-before.md"; } > "$tmp/bad.md"
refused "findings: two Review sections" "$tmp/bad.md"
grep -v '^- Findings still open: ' "$FX/granted-next-before.md" > "$tmp/bad.md"
refused "findings: no count line" "$tmp/bad.md"
sed 's/^- Findings still open: 2 blocking/- Findings still open: 3 blocking/' "$FX/granted-next-before.md" > "$tmp/bad.md"
refused "findings: a count that differs from its lines" "$tmp/bad.md"
awk '{ print } /^Verdict: / { print }' "$FX/granted-fix-before.md" > "$tmp/bad.md"
refused "findings: two verdict lines" "$tmp/bad.md"
sed 's/^Verdict: reproduced yes, fixed partial$/Verdict: reproduced yes, fixed failed/' "$FX/granted-fix-before.md" > "$tmp/bad.md"
refused "findings: a verdict an open pull request cannot have" "$tmp/bad.md"
findings "findings: gh fails" ""
[ "$code" = 2 ] || fail_ "findings, gh fails: exit $code, expected 2 (stdout: $out; stderr: $err)"

# ---------------------------------------------------------------------------------------------------------------
echo "== 11: --granted-round writes the new body of the pull request (iteration 150, #712, decision 5)"
# granted <label> <skill> <body before> <entries file>: the call, with that body on the pull request
granted() {
  : > "$GHLOG"
  STDIN="$4" FAKE_BODY="$3" T "$1" --granted-round --dir "$slot" --issue 46 --skill "$2" --pr 55
  STDIN=""
}
new_body() { # new_body <label> <skill> <body before> <entries file> <body expected>
  reset_state
  granted "$1" "$2" "$3" "$4"
  [ "$code" = 0 ] || fail_ "$1: exit $code (stdout: $out; stderr: $err)"
  case "$out" in *"$BODY"*) ;; *) fail_ "$1: the path of the body file is not printed: $out" ;; esac
  cmp -s "$BODY" "$5" || fail_ "$1: the body differs: $(diff "$5" "$BODY" 2>&1 | head -n 12)"
}
ent() { printf '%s\n' "$@" > "$tmp/round.entries"; }
SENT_A="sent 3 $OPEN_A"
SENT_B="sent 3 $OPEN_B"
CLEAN1=("review 3 Review: findings" "review 3 Blocking: 0" "review 3 Advisory: 1" "review 3 - advisory c.sh:1 the name is long")
MODELS=("model-producer sonnet" "model-reviewer opus")
CHECK="check bash tests/check.sh: green"
ent "round 3" "$SENT_A" "$SENT_B" "${CLEAN1[@]}" "$CHECK" "${MODELS[@]}" "line Criteria met: 3 of 3"
cp "$tmp/round.entries" "$tmp/clean.entries"
new_body "granted round, all findings fixed" next "$FX/granted-next-before.md" "$tmp/clean.entries" "$FX/granted-next-fixed.md"
ent "round 3" "$SENT_A" "$SENT_B" "review 3 Review: findings" "review 3 Blocking: 2" "review 3 Advisory: 0" \
  "review 3 - blocking a.sh:5 the loop stops one short" "review 3 - blocking d.sh:2 the path is not quoted" \
  "$CHECK" "${MODELS[@]}" "line Criteria met: 3 of 3"
new_body "granted round, one repeated and one new" next "$FX/granted-next-before.md" "$tmp/round.entries" "$FX/granted-next-repeated.md"
ent "round 4" "sent 4 - blocking a.sh:5 the loop stops one short" "sent 4 - blocking d.sh:2 the path is not quoted" \
  "review 4 Review: no findings" "review 4 Blocking: 0" "review 4 Advisory: 0" "check bash tests/check.sh: green again" \
  "model-producer opus" "model-reviewer opus" "line Criteria met: 3 of 3"
new_body "a second granted round" next "$FX/granted-next-repeated.md" "$tmp/round.entries" "$FX/granted-next-second.md"
# after an extra round the granted line follows the extra line, and the round is 4
with_extra() { awk '{ print } /^- Fix rounds used: / { print "- Extra rounds used: 1 of 1, accepted by the maintainer" }' "$1"; }
with_extra "$FX/granted-next-before.md" > "$tmp/before.md"
with_extra "$FX/granted-next-fixed.md" > "$tmp/want.md"
sed 's/^sent 3 /sent 4 /; s/^review 3 /review 4 /; s/^round 3$/round 4/' "$tmp/clean.entries" > "$tmp/round.entries"
new_body "granted round after an extra round" next "$tmp/before.md" "$tmp/round.entries" "$tmp/want.md"
# the criteria line: one that becomes full, one that does not
CL='Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).'
not_full() { sed 's/^Criteria met: 3 of 3$/Criteria met: 2 of 3; not met: 3/' "$1"; }
not_full "$FX/granted-next-before.md" | awk -v l="$CL" '/^Auto-merge is not enabled: blocking/ { print l } { print }' > "$tmp/before.md"
new_body "a criteria line that becomes full" next "$tmp/before.md" "$tmp/clean.entries" "$FX/granted-next-fixed.md"
not_full "$FX/granted-next-fixed.md" | awk -v l="$CL" '/^Auto-merge is not enabled: git/ { print l } { print }' > "$tmp/want.md"
sed 's/^line Criteria met: 3 of 3$/line Criteria met: 2 of 3; not met: 3/' "$tmp/clean.entries" > "$tmp/round.entries"
new_body "a criteria line that stays not full" next "$tmp/before.md" "$tmp/round.entries" "$tmp/want.md"
# the verdict line of /fix
ent "round 3" "$SENT_A" "review 3 Review: no findings" "review 3 Blocking: 0" "review 3 Advisory: 0" "$CHECK" "${MODELS[@]}" \
  "line Verdict: reproduced yes, fixed verified"
cp "$tmp/round.entries" "$tmp/fix.entries"
new_body "a verdict line that becomes full" fix "$FX/granted-fix-before.md" "$tmp/fix.entries" "$FX/granted-fix-verified.md"
sed 's/^line Verdict: .*/line Verdict: reproduced yes, fixed partial/' "$tmp/fix.entries" > "$tmp/round.entries"
new_body "a verdict line that stays partial" fix "$FX/granted-fix-before.md" "$tmp/round.entries" "$FX/granted-fix-partial.md"
ent "round 3" "sent 3 - blocking docs/specs/iteration-119-x.md:9 the exit code is not named" "review 3 Review: findings" \
  "review 3 Blocking: 0" "review 3 Advisory: 1" "review 3 - advisory docs/specs/iteration-119-x.md:12 the title is long" \
  "model-producer opus" "model-reviewer opus"
cp "$tmp/round.entries" "$tmp/spec.entries"
new_body "granted round of /spec, no How verified line" spec "$FX/granted-spec-before.md" "$tmp/spec.entries" "$FX/granted-spec-after.md"
# a round without a producer: the tester answered every finding stands:
ANSWER='test_adds_flag (tests/a.test.sh): stands: the spec names the flag'
no_producer() { # no_producer <skill> <producer> <entries file> <body before> <body of the round with a producer>
  local label="granted round without a producer, /$1" l1 l2 n1 n2 nm
  grep -vE '^(model-producer|check) ' "$3" > "$tmp/round.entries"
  printf 'answer 3 %s\n' "$ANSWER" >> "$tmp/round.entries"
  reset_state
  granted "$label" "$1" "$4" "$tmp/round.entries"
  [ "$code" = 0 ] || { fail_ "$label: exit $code (stdout: $out; stderr: $err)"; return 0; }
  l1="- Granted round 1: check: not run: no $2 ran in this round"
  l2="- tester's answer to the code review in fix round 3: $ANSWER"
  n1=$(grep -nxF -- "$l1" "$BODY" | cut -d: -f1)
  n2=$(grep -nxF -- "$l2" "$BODY" | cut -d: -f1)
  nm=$(grep -n '^Manual check: ' "$BODY" | cut -d: -f1)
  [ -n "$n1" ] && [ "$n1" -lt "$nm" ] || fail_ "$label: no line [$l1] before the manual check"
  [ -n "$n2" ] && [ "$n2" -lt "$nm" ] || fail_ "$label: no line [$l2] before the manual check"
  grep -vxF -e "$l1" -e "$l2" "$BODY" > "$tmp/got.md"
  grep -v '^- Granted round 1: check: ' "$5" |
    sed "s/the last by the $2 role on sonnet,/the last with the tester's answers only,/" > "$tmp/want.md"
  cmp -s "$tmp/got.md" "$tmp/want.md" || fail_ "$label: the rest of the body differs: $(diff "$tmp/want.md" "$tmp/got.md" | head -n 12)"
}
no_producer next implementer "$tmp/clean.entries" "$FX/granted-next-before.md" "$FX/granted-next-fixed.md"
grep -v '^line ' "$tmp/fix.entries" > "$tmp/fix-np.entries"
echo "line Verdict: reproduced yes, fixed verified" >> "$tmp/fix-np.entries"
no_producer fix fixer "$tmp/fix-np.entries" "$FX/granted-fix-before.md" "$FX/granted-fix-verified.md"
# calls that are refused: exit 3, the body file is left
bad_round() { # bad_round <label> <skill> <body before> <entries file>
  reset_state
  mkdir -p "$NMD"
  echo "left alone" > "$BODY"
  granted "$1" "$2" "$3" "$4"
  [ "$code" = 3 ] || fail_ "$1: exit $code, expected 3 (stdout: $out; stderr: $err)"
  [ "$(cat "$BODY")" = "left alone" ] || fail_ "$1: the body file was changed"
}
bad_round "the same round twice" next "$FX/granted-next-fixed.md" "$tmp/clean.entries"
grep -v '^review ' "$tmp/clean.entries" > "$tmp/bad.entries"
bad_round "no review entry" next "$FX/granted-next-before.md" "$tmp/bad.entries"
grep -v '^model-producer ' "$tmp/clean.entries" > "$tmp/bad.entries"
printf 'answer 3 %s\n' "$ANSWER" >> "$tmp/bad.entries"
bad_round "no model-producer, but a check" next "$FX/granted-next-before.md" "$tmp/bad.entries"
grep -v '^check ' "$tmp/clean.entries" > "$tmp/bad.entries"
bad_round "a model-producer, but no check" next "$FX/granted-next-before.md" "$tmp/bad.entries"
grep -vE '^(model-producer|check) ' "$tmp/clean.entries" > "$tmp/bad.entries"
bad_round "no producer and no answer" next "$FX/granted-next-before.md" "$tmp/bad.entries"
printf 'answer 3 test_adds_flag (tests/a.test.sh): revised: the flag is named\n' >> "$tmp/bad.entries"
bad_round "no producer, an answer that is not stands:" next "$FX/granted-next-before.md" "$tmp/bad.entries"
{ cat "$tmp/spec.entries"; echo "$CHECK"; } > "$tmp/bad.entries"
bad_round "/spec with a check" spec "$FX/granted-spec-before.md" "$tmp/bad.entries"
{ cat "$tmp/spec.entries"; printf 'answer 3 %s\n' "$ANSWER"; } > "$tmp/bad.entries"
bad_round "/spec with an answer" spec "$FX/granted-spec-before.md" "$tmp/bad.entries"
grep -v '^model-producer ' "$tmp/spec.entries" > "$tmp/bad.entries"
bad_round "/spec without a producer" spec "$FX/granted-spec-before.md" "$tmp/bad.entries"

if [ "$fails" -gt 0 ]; then
  echo "smoke-pr-body: $fails failure(s)"
  exit 1
fi
echo "smoke-pr-body: ok"
