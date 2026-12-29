#!/usr/bin/env bash
# tests/smoke-resume.sh - scripts/resume.sh against throwaway projects and a fake gh (iteration 116, #543;
# docs/specs/iteration-116-resume-command.md, decisions 1 to 8 and "Tests"). The script says where a run of /next or
# /spec resumes: from the story's pull requests, branch, slot, tree, commits, stash and spec file it prints the resume
# line, today's refusal or a state the table does not know, the rows that decided, the facts of the next step and the
# evidence it read. It changes nothing: every call below is run between two snapshots of the repository, its slots and
# the temporary folder, and the gh, git and slot.sh calls of the script are logged and checked. Needs bash, git, awk;
# no network. Every gh call goes through tests/fake-gh.sh. Fixtures: tests/fixtures/resume/.
# bash 3.2 and Git Bash: no associative arrays, no printf %q, no ${x,,}, no mapfile.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
RESUME="$here/scripts/resume.sh"
fx="$here/tests/fixtures/resume"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-resume.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)
unset NIGHTMILL_RUN_STARTED NIGHTMILL_ISSUES_LEFT NIGHTMILL_CLOCK_FILE WORKER_SLOTS CLAUDE_PLUGIN_ROOT
export FAKE_GH_LIB="$here/tests/fake-gh.sh"
# shellcheck source=fake-gh.sh
. "$FAKE_GH_LIB"
# shellcheck source=../scripts/lib/json.sh
. "$here/scripts/lib/json.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
[ -f "$RESUME" ] || fail "scripts/resume.sh does not exist"

REAL_GIT=$(command -v git)
g() { "$REAL_GIT" "$@"; }
TAB=$'\t'
NOW=1794312000 # 2026-11-10T12:00:00
STALE=2026-11-08T09:14:02
RECENT=2026-11-10T11:50:00

# the script under test runs from a copy of scripts/ whose slot.sh logs its call and runs the real one
spy="$tmp/spy"
cp -R "$here/scripts" "$spy"
cat > "$spy/slot.sh" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "\$SLOT_LOG"
GIT_LOG="\${SLOT_GIT_LOG:-/dev/null}" exec bash "$here/scripts/slot.sh" "\$@"
EOF
mkdir -p "$tmp/bin"
# the git shim: logs the arguments of each call and runs the real git
cat > "$tmp/bin/git" <<EOF
#!/bin/sh
[ -z "\${GIT_LOG:-}" ] || printf '%s\n' "\$*" >> "\$GIT_LOG"
exec "$REAL_GIT" "\$@"
EOF
# the fake gh. Knobs: FAKE_PRS (file: the answer of pr list), FAKE_ISSUE (file: the answer of issue view),
# FAKE_FAIL=<pr|issue> (that call fails with "fake gh: boom"), FAKE_SLEEP=<s> (every call sleeps first)
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
. "$FAKE_GH_LIB"; fake_gh_log "$@"
if [ -n "${FAKE_SLEEP:-}" ]; then exec sleep "$FAKE_SLEEP"; fi
if [ -n "${FAKE_FAIL:-}" ] && [ "${1:-}" = "$FAKE_FAIL" ]; then echo "fake gh: boom" >&2; exit 1; fi
case "${1:-} ${2:-}" in
  "pr list") cat "$FAKE_PRS" ;;
  "issue view") cat "$FAKE_ISSUE" ;;
  *) echo "unexpected gh call: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$tmp/bin/gh" "$tmp/bin/git" "$spy/slot.sh"

# ---------------------------------------------------------------- the worlds
# mkworld <name> <slots|noslots> [ghTimeoutSeconds]: a bare origin and a main checkout with the configuration committed,
# pushed and set as origin/HEAD. The world is reset between cases (reset_world); use <name> switches to it.
mkworld() {
  local name=$1 mode=$2 to=${3:-} wt="" gh
  local w="$tmp/$name"
  mkdir -p "$w/tmp"
  g init -q --bare -b main "$w/origin.git"
  g init -q -b main "$w/main"
  g -C "$w/main" config user.email test@example.invalid
  g -C "$w/main" config user.name test
  g -C "$w/main" config commit.gpgsign false
  g -C "$w/main" remote add origin "$w/origin.git"
  gh='"github": { "owner": "acme", "repo": "widgets", "projectNumber": 1'
  [ -z "$to" ] || gh="$gh, \"ghTimeoutSeconds\": $to"
  gh="$gh }"
  [ "$mode" != slots ] || wt=',
  "worktrees": { "root": "../wt", "slots": 2 }'
  mkdir -p "$w/main/.claude"
  printf '{\n  %s,\n  "maintainer": { "name": "Alex" },\n  "verification": { "check": "true" }%s\n}\n' "$gh" "$wt" > "$w/main/.claude/nightmill.json"
  printf '# widgets\n' > "$w/main/README.md"
  g -C "$w/main" add -A
  g -C "$w/main" commit -q -m "config"
  g -C "$w/main" push -q origin main 2> /dev/null
  g -C "$w/main" fetch -q origin
  g -C "$w/main" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}
# use <name> <slots|noslots>: the world the next cases run in
use() {
  W="$tmp/$1"; main="$W/main"; origin="$W/origin.git"; root="$W/wt"; mode=$2
  c="$W"
  GH_LOG="$W/gh.log"; GIT_LOG="$W/git.log"; SLOT_LOG="$W/slot.log"; SLOT_GIT_LOG="$W/slot-git.log"
  FAKE_PRS="$W/prs.json"; FAKE_ISSUE="$W/issue.json"
  export GH_LOG GIT_LOG SLOT_LOG SLOT_GIT_LOG FAKE_PRS FAKE_ISSUE
  reset_world
}
reset_world() {
  local d b
  for d in "$root"/slot-* "$W"/extra*; do
    [ -d "$d" ] && g -C "$main" worktree remove --force "$d" 2> /dev/null
  done
  g -C "$main" worktree prune
  g -C "$main" checkout -q -f main
  g -C "$main" clean -fdq
  g -C "$main" reset -q --hard origin/main
  for b in $(g -C "$main" for-each-ref --format='%(refname:short)' refs/heads); do
    [ "$b" = main ] || g -C "$main" branch -q -D "$b"
  done
  for b in $(g -C "$origin" for-each-ref --format='%(refname)' refs/heads); do
    [ "$b" = refs/heads/main ] || g -C "$origin" update-ref -d "$b"
  done
  g -C "$main" fetch -q --prune origin
  g -C "$main" stash clear
  rm -rf "$root" "$W/tmp" "$W"/extra*
  mkdir -p "$W/tmp"
  PRS=""
  printf '[]\n' > "$FAKE_PRS"
  issue_set OPEN none
  SPEC="$fx/iteration-12-one-part.md"; CRIT=4
  unset FAKE_FAIL FAKE_SLEEP
}

# ---------------------------------------------------------------- building a case
# mkbranch <name> <both|local|origin> [<subject> | @<path>|<subject>]...: the branch from main, one commit per argument,
# oldest first; "@path|subject" commits the file path with that subject
mkbranch() {
  local b=$1 where=$2 s p
  shift 2
  g -C "$main" checkout -q -b "$b" main
  for s in "$@"; do
    case "$s" in
      @*) p=${s#@}; p=${p%%|*}
        mkdir -p "$main/$(dirname "$p")"
        printf '%s\n' "${s#*|}" >> "$main/$p"
        g -C "$main" add "$p"
        g -C "$main" commit -q -m "${s#*|}" ;;
      *) g -C "$main" commit -q --allow-empty -m "$s" ;;
    esac
  done
  [ "$where" = local ] || g -C "$main" push -q origin "$b" 2> /dev/null
  g -C "$main" checkout -q main
  [ "$where" != origin ] || g -C "$main" branch -q -D "$b"
  g -C "$main" fetch -q origin
}
# take_pid: the pid a real take records (slot.sh my_pid): the Windows id in Git Bash, else $$
take_pid() { if [ -r "/proc/$$/winpid" ]; then cat "/proc/$$/winpid"; else printf '%s' "$$"; fi; }
# taking_diag <want>: when the first line is not <want>, the marker's pid, its liveness as slot.sh pid_alive sees it and
# whether /proc/$$/winpid exists, on standard error before the FAIL line (#638)
taking_diag() {
  local p alive=dead win=no
  [ "$(sed -n 1p "$c/out.txt")" = "$1" ] && return 0
  p=$(sed -n 's/^ *"pid": *\([0-9]*\).*/\1/p' "$root/.slots/slot-1.json")
  [ -r "/proc/$$/winpid" ] && win=yes
  if [ "$win" = yes ]; then /usr/bin/kill -0 -W "$p" > /dev/null 2>&1 && alive=live
  elif [ -d /proc/self ]; then [ -d "/proc/$p" ] && alive=live
  elif command -v ps > /dev/null 2>&1; then ps -p "$p" > /dev/null 2>&1 && alive=live
  else alive=live; fi
  echo "diagnostics: marker pid [${p}], pid_alive: $alive, /proc/$$/winpid readable: $win, \$\$=$$" >&2
}
# mkslot <n> <branch> <stalled|running|unknown|taking|take-died> [step]: the worktree of slot n on the branch (WT=<other
# branch> or WT=DETACH for another one) and its marker
mkslot() {
  local n=$1 b=$2 st=$3 step=${4:-code-review} on=${WT:-$2}
  mkdir -p "$root/.slots"
  if [ "$on" = DETACH ]; then
    g -C "$main" worktree add -q --detach "$root/slot-$n" main
  else
    g -C "$main" worktree add -q "$root/slot-$n" "$on"
  fi
  case "$st" in
    stalled) json_marker_report "$n" "$b" 2026-11-08T08:00:00 next implementer "$step" "$STALE" ;;
    running) json_marker_report "$n" "$b" 2026-11-10T11:00:00 next implementer "$step" "$RECENT" ;;
    unknown) json_marker "$n" "$b" 2026-11-08T08:00:00 ;;
    taking) json_marker_taking "$n" "$b" 2026-11-10T11:55:00 "$(take_pid)" ;;
    take-died) json_marker_taking "$n" "$b" 2026-11-10T11:55:00 "" ;;
  esac > "$root/.slots/slot-$n.json"
}
# mkstash <message>: a stash entry made in the main checkout
mkstash() {
  printf 'x\n' >> "$main/README.md"
  g -C "$main" stash push -q -m "$1"
}
# pr_add <number> <OPEN|MERGED|CLOSED> <head> <title> <closes, comma separated or empty> [<body>] [on]; pr_flush writes
# the list the fake gh answers
PRS=""
pr_add() {
  local closes="" n am=null
  for n in ${5//,/ }; do closes="$closes${closes:+,}{\"number\":$n}"; done
  [ "${7:-off}" != on ] || am='{"enabledBy":{"login":"agent"}}'
  PRS="$PRS${PRS:+,}{\"number\":$1,\"state\":\"$2\",\"title\":\"$4\",\"headRefName\":\"$3\",\"body\":\"${6:-}\",\"autoMergeRequest\":$am,\"closingIssuesReferences\":[$closes]}"
}
# spr <number> <state> <head> [<body>]: a spec pull request (no closing references: /spec does not ask for them)
spr() {
  PRS="$PRS${PRS:+,}{\"number\":$1,\"state\":\"$2\",\"title\":\"Spec for the demo\",\"headRefName\":\"$3\",\"body\":\"${4:-Spec for #7.\\n\\nThe spec.}\",\"autoMergeRequest\":null}"
}
pr_flush() { printf '[%s]\n' "$PRS" > "$FAKE_PRS"; PRS=""; }
# issue_set <state> <milestone title or none>
issue_set() {
  if [ "$2" = none ]; then printf '{"state":"%s","milestone":null}\n' "$1" > "$FAKE_ISSUE"
  else printf '{"state":"%s","milestone":{"number":3,"title":"%s"}}\n' "$1" "$2" > "$FAKE_ISSUE"; fi
}
CL="Iteration 12: demo (#7)"
P1="Iteration 12, part 1 of 3: the groundwork (#7)"
P2="Iteration 12, part 2 of 3: the script and its tests (#7)"
P3="Iteration 12, part 3 of 3: the skills use it (#7)"
B=feat/12-demo
SB=spec/12-demo
CK2="Iteration 12: criterion 2 of 4: the second criterion"

# ---------------------------------------------------------------- the snapshot and the checks of every call
snap() {
  local d f
  {
    g -C "$main" for-each-ref
    g -C "$main" stash list
    g -C "$main" worktree list --porcelain
    g --no-optional-locks -C "$main" status --porcelain --untracked-files=all
    for d in "$root"/slot-*; do
      [ -d "$d" ] && { echo "tree $d"; g --no-optional-locks -C "$d" status --porcelain --untracked-files=all; }
    done
    cksum "$main/.git/index" 2> /dev/null
    for f in "$main"/.git/worktrees/*/index; do [ -f "$f" ] && cksum "$f"; done
    for f in "$root"/.slots/*; do [ -f "$f" ] && cksum "$f"; done
    echo "tmp"; ls -A "$W/tmp"
  } 2>&1
}
# gitcmd <line of the shim's log>: the subcommand, with the global options and -C <dir> taken off
gitcmd() {
  local a w
  set -f
  set -- $1
  set +f
  while [ "$#" -gt 0 ]; do
    case "$1" in
      -C) shift 2 ;;
      --no-optional-locks) shift ;;
      *) break ;;
    esac
  done
  a=${1:-}; w=${2:-}
  case "$a" in
    for-each-ref | log | rev-parse | symbolic-ref | ls-tree | show) return 0 ;;
    stash) [ "$w" = list ] ;;
    worktree) [ "$w" = list ] ;;
    status) case " $* " in *" --porcelain "*) return 0 ;; *) return 1 ;; esac ;;
    *) return 1 ;;
  esac
}
code=0; out=""; err=""
# run <args>...: resume.sh from $RUNDIR (default the main checkout); $out, $err, $code; the files $c/out.txt, $c/err.txt
run() {
  local line n=0 before after
  : > "$GH_LOG"; : > "$GIT_LOG"; : > "$SLOT_LOG"; : > "$SLOT_GIT_LOG"
  before=$(snap)
  (cd "${RUNDIR:-$main}" && TMPDIR="$W/tmp" PATH="$tmp/bin:$PATH" NIGHTMILL_NOW=$NOW bash "$spy/resume.sh" "$@") > "$c/out.txt" 2> "$c/err.txt" < /dev/null
  code=$?
  out=$(cat "$c/out.txt"); err=$(cat "$c/err.txt")
  after=$(snap)
  [ "$before" = "$after" ] || fail "[$*]: the call changed something:
$(diff <(printf '%s\n' "$before") <(printf '%s\n' "$after"))"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    n=$((n + 1))
    case "$line" in
      "pr list "* | "issue view "*) ;;
      *) fail "[$*]: a gh call that is neither pr list nor issue view: $line" ;;
    esac
    case "$line" in *--j""q* | *" -q "*) fail "[$*]: gh is asked to filter with a gh filter flag: $line" ;; esac
  done < "$GH_LOG"
  [ "$n" -le 2 ] || fail "[$*]: more than two gh calls: $(cat "$GH_LOG")"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    gitcmd "$line" || fail "[$*]: a git call outside the read-only list: git $line"
  done < "$GIT_LOG"
  if [ -s "$SLOT_LOG" ] && [ "$(sort -u "$SLOT_LOG")" != "--status --porcelain" ]; then
    fail "[$*]: slot.sh called other than with --status --porcelain: $(cat "$SLOT_LOG")"
  fi
  if tr -d '\t\n' < "$c/out.txt" | LC_ALL=C grep -q '[[:cntrl:]]'; then fail "[$*]: the output holds a control character"; fi
  case "$code" in
    0 | 5 | 6) structure "$*" ;;
  esac
}
# structure: line 1, then the row lines, then the fact lines, then the evidence lines
structure() {
  awk -F '\t' -v label="$1" '
    NR == 1 { if ($1 == "row" || $1 == "evidence") { print "FAIL: " label ": the first line is not the resume line, a refusal or a stop"; bad = 1 }; next }
    $1 == "row" { if (stage > 0) { print "FAIL: " label ": a row line after a fact or an evidence line"; bad = 1 }; next }
    $1 == "evidence" { stage = 2; next }
    { if (stage > 1) { print "FAIL: " label ": a fact line after an evidence line: " $0; bad = 1 }; stage = 1 }
    END { exit bad }' "$c/out.txt" >&2 || exit 1
}
nx() { # nx <status>: /next 7 at that status with SPEC and CRIT
  run --skill next --issue 7 --status "$1" --spec "$SPEC" --criteria "$CRIT"
}
sp() { run --skill spec --issue 7 --status "$1"; }

# ---------------------------------------------------------------- assertions
want_code() { [ "$code" = "$1" ] || fail "$2: exit $code, $1 expected (out: $out; err: $err)"; }
want_first() { # want_first <case> <line>: the first line of standard output
  local first
  first=$(sed -n 1p "$c/out.txt")
  [ "$first" = "$2" ] || fail "$1: the first line is [$first], [$2] expected"
}
want_rows() {
  local label=$1 got want=""
  shift
  got=$(awk -F '\t' '$1 == "row" { printf "%s ", $2 }' "$c/out.txt")
  while [ "$#" -gt 0 ]; do want="$want$1 "; shift; done
  [ "$got" = "$want" ] || fail "$label: the rows are [$got], [$want] expected"
}
has_line() { grep -qxF -- "$2" "$c/out.txt" || fail "$1: no line [$2] in: $out"; }
# gitpath <dir>: the worktree folder as git spells it, the way resume.sh prints it (C:/Users/... in Git Bash, where the
# shell spells it /c/Users/...; bug 632)
gitpath() { g -C "$1" rev-parse --show-toplevel; }
lacks_line() { if grep -qxF -- "$2" "$c/out.txt"; then fail "$1: the line [$2] is there"; fi; }
no_facts() { # no fact line on a refusal: only the first line, the rows and the evidence
  if awk -F '\t' 'NR > 1 && $1 != "row" && $1 != "evidence" { found = 1 } END { exit !found }' "$c/out.txt"; then
    fail "$1: a fact line on a refusal: $out"
  fi
}
want_quiet() { [ -z "$err" ] || fail "$1: standard error is not empty: $err"; }
want_nothing_ran() { # no git, gh or slot.sh call
  [ ! -s "$GH_LOG" ] || fail "$1: gh was called: $(cat "$GH_LOG")"
  [ ! -s "$GIT_LOG" ] || fail "$1: git was called: $(cat "$GIT_LOG")"
  [ ! -s "$SLOT_LOG" ] || fail "$1: slot.sh was called: $(cat "$SLOT_LOG")"
}
# want_evidence <case> <file>: the lines of the file (shell patterns) are among the evidence lines, in that order
want_evidence() {
  local label=$1 f=$2 pat line pos=0 total found
  grep "^evidence${TAB}" "$c/out.txt" > "$c/ev.txt" || true
  total=$(wc -l < "$c/ev.txt" | tr -d ' ')
  while IFS= read -r pat || [ -n "$pat" ]; do
    found=0
    while [ "$pos" -lt "$total" ]; do
      pos=$((pos + 1))
      line=$(sed -n "${pos}p" "$c/ev.txt")
      # shellcheck disable=SC2254
      case "$line" in $pat) found=1; break ;; esac
    done
    [ "$found" = 1 ] || fail "$label: no evidence line like [$pat] in this order; the evidence: $(tr '\n' '|' < "$c/ev.txt")"
  done < "$f"
}
resumes() { # resumes <case> <first line> <rows...>: exit 0, the line and the rows
  local label=$1 line=$2
  shift 2
  want_code 0 "$label"; want_first "$label" "$line"; want_rows "$label" "$@"
}
refuses() { # refuses <case> <exit> <first line> <rows...>
  local label=$1 ex=$2 line=$3
  shift 3
  want_code "$ex" "$label"; want_first "$label" "$line"; want_rows "$label" "$@"; no_facts "$label"
}
stops() { # stops <case> <first line>: exit 2 and its line
  want_code 2 "$1"; want_first "$1" "$2"
}
unknown() { # unknown <case> <skill> <i> <what>
  local label=$1 skill=$2 i=$3 what=$4
  refuses "$label" 6 "Stopped: #7 is in a state the resume table of /$skill does not know: $what. Nothing was changed; the maintainer decides." "U$i"
  grep -q "^evidence${TAB}status${TAB}" "$c/out.txt" || fail "$label: no evidence line"
}

mkworld A slots
mkworld B noslots
mkworld T slots 1

use A slots
# the usage line: what -h prints; it names the three calls (iteration 148, #528, decision 9 adds --skill fix)
USAGE=$(bash "$RESUME" -h)
case "$USAGE" in
  'usage: resume.sh '*'--skill next --issue <n> --status <status> --spec <file> --criteria <c>'*) ;;
  *) fail "the usage line does not name the /next call: $USAGE" ;;
esac
case "$USAGE" in *fix*'--issue <n> --status <status>'*) ;; *) fail "the usage line does not name --skill fix: $USAGE" ;; esac

echo "== -h and --help"
for a in -h --help; do
  run "$a"
  want_code 0 "$a"; want_first "$a" "$USAGE"; want_quiet "$a"; want_nothing_ran "$a"
  [ "$(wc -l < "$c/out.txt" | tr -d ' ')" = 1 ] || fail "$a: more than the usage line: $out"
done
run --skill next --issue 7 --help
want_code 0 "help last"; want_first "help last" "$USAGE"; want_nothing_ran "help last"
run --bogus -h
want_code 0 "help after a bad flag"; want_first "help after a bad flag" "$USAGE"; want_nothing_ran "help after a bad flag"

echo "== usage errors"
usage_case() { # usage_case <label> <args>...
  local label=$1
  shift
  run "$@"
  want_code 2 "usage: $label"
  [ ! -s "$c/out.txt" ] || fail "usage: $label: standard output is not empty: $out"
  [ "$err" = "$USAGE" ] || fail "usage: $label: standard error is [$err], the usage line expected"
  want_nothing_ran "usage: $label"
}
N=(--skill next --issue 7 --status "In progress" --spec "$fx/iteration-12-one-part.md" --criteria 4)
usage_case "nothing at all"
usage_case "no --skill" --issue 7 --status "In progress"
usage_case "--skill story" --skill story --issue 7 --status "In progress"
usage_case "fix with --spec" --skill fix --issue 7 --status "In progress" --spec x
usage_case "fix with --criteria" --skill fix --issue 7 --status "In progress" --criteria 3
usage_case "no --issue" --skill spec --status Spec
usage_case "no --status" --skill spec --issue 7
usage_case "--issue 0" --skill spec --issue 0 --status Spec
usage_case "--issue text" --skill spec --issue x --status Spec
usage_case "--issue too long" --skill spec --issue 1234567890 --status Spec
usage_case "next without --spec" --skill next --issue 7 --status "In progress" --criteria 4
usage_case "next without --criteria" --skill next --issue 7 --status "In progress" --spec "$fx/iteration-12-one-part.md"
usage_case "spec with --spec" --skill spec --issue 7 --status Spec --spec x
usage_case "spec with --criteria" --skill spec --issue 7 --status Spec --criteria 3
usage_case "--criteria 0" --skill next --issue 7 --status "In progress" --spec "$fx/iteration-12-one-part.md" --criteria 0
usage_case "--criteria too long" --skill next --issue 7 --status "In progress" --spec "$fx/iteration-12-one-part.md" --criteria 12345
usage_case "--issue twice" "${N[@]}" --issue 8
usage_case "--status twice" "${N[@]}" --status Review
usage_case "--skill twice" "${N[@]}" --skill next
usage_case "unknown flag" "${N[@]}" --bogus
usage_case "unknown word" "${N[@]}" extra
usage_case "--issue without its value" --skill spec --status Spec --issue
usage_case "--status empty" --skill spec --issue 7 --status ""
usage_case "--status too long" --skill spec --issue 7 --status "$(printf 'x%.0s' $(seq 1 61))"
usage_case "--status with a control character" --skill spec --issue 7 --status "a${TAB}b"

echo "== a status the skill does not resume at, a spec that names no iteration"
nx Approved
stops "next at Approved" "Stopped: resume.sh --skill next resumes a story at In progress, Review or Done, not at Approved. Nothing was changed."
nx "in progress"
stops "next, the status is compared exactly" "Stopped: resume.sh --skill next resumes a story at In progress, Review or Done, not at in progress. Nothing was changed."
sp Ready
stops "spec at Ready" "Stopped: resume.sh --skill spec resumes a story at Spec or Spec review, not at Ready. Nothing was changed."
SPEC="$fx/notes.md"
nx "In progress"
stops "a spec named notes.md" "Stopped: the spec $fx/notes.md does not name an iteration by iterations.specPattern (iteration-<N>-<slug>.md). Nothing was changed."
SPEC="$tmp/missing/iteration-12-gone.md"
nx "In progress"
stops "a spec that cannot be read" "Stopped: the spec $tmp/missing/iteration-12-gone.md does not name an iteration by iterations.specPattern (iteration-<N>-<slug>.md). Nothing was changed."

echo "== /next, one pull request: N1, N2, N3, N4, N10"
reset_world
mkbranch "$B" both
mkslot 1 "$B" stalled
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7"; pr_flush
nx Review
resumes "N1 at Review" "Resuming #7 at Review: branch $B, slot 1 (stalled, last report $STALE), pull request #21 open." N1
has_line "N1" "iteration${TAB}12"
has_line "N1" "branch${TAB}$B${TAB}local"
has_line "N1" "slot${TAB}1${TAB}$(gitpath "$root/slot-1")${TAB}stalled${TAB}code-review${TAB}$STALE"
has_line "N1" "pr${TAB}21${TAB}open${TAB}closing${TAB}off${TAB}not withheld"
has_line "N1" "part${TAB}-"
has_line "N1" "criterion${TAB}-"
grep -q '^pr list ' "$GH_LOG" || fail "N1: no pr list call: $(cat "$GH_LOG")"
case "$(cat "$GH_LOG")" in
  *'--search "7 in:body"'*'--limit 50'*'--json number,state,title,headRefName,body,autoMergeRequest,closingIssuesReferences'*) ;;
  *) fail "N1: the gh pr list call is not the one of decision 2: $(cat "$GH_LOG")" ;;
esac
# the same at In progress; the pull request's branch is the branch whatever its name
nx "In progress"
resumes "N1 at In progress" "Resuming #7 at Review: branch $B, slot 1 (stalled, last report $STALE), pull request #21 open." N1
# auto-merge withheld and on
reset_world
mkbranch "$B" both
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7\\n\\nAuto-merge is not enabled: the PR touches the guard."; pr_flush
nx Review
resumes "N1 withheld" "Resuming #7 at Review: branch $B, pull request #21 open." N1
has_line "N1 withheld" "pr${TAB}21${TAB}open${TAB}closing${TAB}off${TAB}withheld"
has_line "N1 withheld" "slot${TAB}none"
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7" on; pr_flush
nx Review
has_line "N1 auto-merge on" "pr${TAB}21${TAB}open${TAB}closing${TAB}on${TAB}not withheld"
# a pull request of another issue is not the story's
pr_add 20 OPEN feat/9-other "Iteration 9: other (#70)" 70 "Closes #70"; pr_add 21 OPEN "$B" "$CL" 7 "Closes #7 and mentions #70"; pr_flush
nx Review
resumes "N1 beside another issue's pull request" "Resuming #7 at Review: branch $B, pull request #21 open." N1
# the branch only on origin
reset_world
mkbranch "$B" origin
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7"; pr_flush
nx Review
resumes "N1 branch only on origin" "Resuming #7 at Review: branch $B, only on origin, pull request #21 open." N1
has_line "N1 origin" "branch${TAB}$B${TAB}origin"
# N2: merged
reset_world
mkbranch "$B" both
pr_add 21 MERGED "$B" "$CL" 7 "Closes #7"; pr_flush
nx "In progress"
refuses "N2" 5 "#7: its pull request #21 has merged; its Closes sets Done. Nothing was changed." N2
# N3: closed without a merge, the highest number
pr_add 21 CLOSED "$B" "$CL" 7 "Closes #7"; pr_add 24 CLOSED feat/12-demo2 "$CL" 7 "Closes #7"; pr_flush
nx "In progress"
refuses "N3" 5 "#7: its pull request #24 was closed without a merge; the maintainer decides. Nothing was changed." N3
# N4: at Review with no open pull request
reset_world
mkbranch "$B" both
nx Review
refuses "N4" 5 "#7 is at Review, but no pull request of it is open; the maintainer decides. Nothing was changed." N4
# N10: nothing at all
reset_world
nx "In progress"
refuses "N10" 5 "#7 is at In progress, but no branch feat/12-*, no slot and no pull request of it exists; nothing to continue. The maintainer moves it back to Approved." N10

echo "== /next, a story in three parts"
reset_three() { reset_world; SPEC="$fx/iteration-12-three-parts.md"; }
reset_three
mkbranch feat/12-p2-demo both
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_add 22 OPEN feat/12-p2-demo "$P2" "" "Part of #7"; pr_flush
nx "In progress"
resumes "the open part" "Resuming #7 at part 2 of 3: branch feat/12-p2-demo, pull request #22 open." N1
has_line "the open part" "part${TAB}2${TAB}3"
has_line "the open part" "pr${TAB}22${TAB}open${TAB}part${TAB}off${TAB}not withheld"
# the last part's pull request closes
reset_three
mkbranch feat/12-p3-demo both
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_add 22 MERGED feat/12-p2-demo "$P2" "" "Part of #7"
pr_add 23 OPEN feat/12-p3-demo "$P3" 7 "Closes #7"; pr_flush
nx Review
want_code 0 "the open last part"; want_rows "the open last part" N1
has_line "the open last part" "pr${TAB}23${TAB}open${TAB}closing${TAB}off${TAB}not withheld"
# N2a without a branch of part 2: the take of step 2.2
reset_three
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_flush
nx "In progress"
resumes "N2a without a branch" "Resuming #7 at part 2 of 3: part 1 merged (PR #21), no pull request." N2a
has_line "N2a without a branch" "branch${TAB}none"
has_line "N2a without a branch" "part${TAB}2${TAB}3"
grep -q '^issue view 7 --json state,milestone' "$GH_LOG" || fail "N2a: no issue view call: $(cat "$GH_LOG")"
nx Done
resumes "N2a at Done" "Resuming #7 at part 2 of 3: part 1 merged (PR #21), no pull request." N2a
# N2a with a branch of part 2 and no slot
mkbranch feat/12-p2-demo both
nx "In progress"
resumes "N2a with a branch" "Resuming #7 at part 2 of 3: branch feat/12-p2-demo, part 1 merged (PR #21), no pull request." N2a N6 N8
has_line "N2a with a branch" "slot${TAB}none"
has_line "N2a with a branch" "part${TAB}2${TAB}3"
# part 3 merged above part 2
reset_three
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_add 23 MERGED feat/12-p3-demo "$P3" 7 "Closes #7"; pr_flush
nx "In progress"
refuses "N2a, part 3 merged above part 2" 5 "#7: part 3 of 3 has merged (PR #23) but part 2 has not; the maintainer decides. Nothing was changed." N2a
# part 2 closed only: N3 with that part's pull request
reset_three
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_add 22 CLOSED feat/12-p2-demo "$P2" "" "Part of #7"; pr_flush
nx "In progress"
refuses "part 2 closed" 5 "#7: its pull request #22 was closed without a merge; the maintainer decides. Nothing was changed." N3
# every part merged: N2
reset_three
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_add 22 MERGED feat/12-p2-demo "$P2" "" "Part of #7"; pr_add 23 MERGED feat/12-p3-demo "$P3" 7 "Closes #7"; pr_flush
nx "In progress"
refuses "the merged last part" 5 "#7: its pull request #23 has merged; its Closes sets Done. Nothing was changed." N2
# two branches of part 2
reset_three
mkbranch feat/12-p2-demo both
mkbranch feat/12-p2-other local
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_flush
nx "In progress"
refuses "two branches of part 2" 5 "#7 has more than one branch of part 2 of iteration 12: feat/12-p2-demo, feat/12-p2-other; the maintainer keeps one. Nothing was changed." branches
SPEC="$fx/iteration-12-one-part.md"

echo "== a run visibly at work is never joined; the other agent states are resumed"
for st in taking take-died running; do
  reset_world
  mkbranch "$B" both "work"
  mkslot 1 "$B" "$st"
  case "$st" in
    taking) want="#7: slot 1 ($B) is being taken; another run is working on it. Nothing was changed." ;;
    take-died) want="#7: slot 1 ($B) holds a take that did not finish; free it with slot --abandon 1 and run /next 7 again. Nothing was changed." ;;
    running) want="#7: slot 1 ($B) is running (last report $RECENT, step code-review); another run is working on it. Nothing was changed." ;;
  esac
  nx "In progress"
  [ "$st" != taking ] || taking_diag "$want"
  refuses "slot $st" 5 "$want" at-work
done
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" running "done"
nx "In progress"
refuses "running with the step done" 5 "#7: slot 1 ($B) is running (last report $RECENT, step done); another run is working on it. Nothing was changed." at-work
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" stalled "done"
nx "In progress"
resumes "stalled with the step done" "Resuming #7 at the code review: branch $B, slot 1 (stalled, last report $STALE), no pull request." N6 N9
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" running
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7"; pr_flush
nx Review
refuses "N1 with its branch's slot running" 5 "#7: slot 1 ($B) is running (last report $RECENT, step code-review); another run is working on it. Nothing was changed." at-work
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" unknown
nx "In progress"
resumes "an unknown agent" "Resuming #7 at the code review: branch $B, slot 1 (unknown, no report), no pull request." N6 N9
has_line "an unknown agent" "slot${TAB}1${TAB}$(gitpath "$root/slot-1")${TAB}unknown${TAB}-${TAB}-"
reset_world
mkbranch "$B" origin "work"
nx "In progress"
resumes "a branch only on origin" "Resuming #7 at the code review: branch $B, only on origin, no pull request." N6 N9
has_line "a branch only on origin" "branch${TAB}$B${TAB}origin"
has_line "a branch only on origin" "slot${TAB}none"
use B noslots
mkbranch "$B" both "work"
nx "In progress"
resumes "without slots" "Resuming #7 at the code review: branch $B, no pull request." N6 N9
has_line "without slots" "slot${TAB}no slots"
want_nothing_slot() { [ ! -s "$SLOT_LOG" ] || fail "$1: slot.sh was called: $(cat "$SLOT_LOG")"; }
want_nothing_slot "without slots"
use A slots

echo "== N7: a held slot with uncommitted files"
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" stalled
for i in 01 02 03 04 05 06 07 08 09 10 11 12; do printf 'x\n' > "$root/slot-1/f$i.txt"; done
nx "In progress"
want_code 5 "N7"
want_first "N7" "Stopped: slot 1 ($B) of #7 has uncommitted files from an earlier run: f01.txt, f02.txt, f03.txt, f04.txt, f05.txt, f06.txt, f07.txt, f08.txt, f09.txt, f10.txt, and 2 more. Nothing else was changed; commit, stash or discard them and run /next 7 again."
grep -q '^row'"${TAB}"'N7$' "$c/out.txt" || fail "N7: no row N7: $out"
no_facts "N7"
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" stalled
printf 'x\n' > "$root/slot-1/only.txt"
nx "In progress"
want_code 5 "N7, one file"
want_first "N7, one file" "Stopped: slot 1 ($B) of #7 has uncommitted files from an earlier run: only.txt. Nothing else was changed; commit, stash or discard them and run /next 7 again."

echo "== N8: no commit on the branch"
reset_world
mkbranch "$B" both
nx "In progress"
resumes "N8" "Resuming #7 at the tester: branch $B, no pull request." N6 N8
has_line "N8" "stash${TAB}0"
has_line "N8" "criterion${TAB}-"
mkstash "Tests not yet in a checkpoint of #7"
nx "In progress"
refuses "N8 with a stash entry" 5 "#7 has a stash entry \"Tests not yet in a checkpoint of #7\" but no commit on its branch; the maintainer pops or drops it. Nothing was changed." N8
reset_world
mkbranch "$B" both
mkstash "Tests not yet in a checkpoint of #70"
nx "In progress"
resumes "N8 with the stash entry of another issue" "Resuming #7 at the tester: branch $B, no pull request." N6 N8
has_line "N8 with another issue's stash" "stash${TAB}0"

echo "== N9: where the checkpoints stand"
reset_world
mkbranch "$B" both "work"
nx "In progress"
resumes "N9 without a checkpoint" "Resuming #7 at the code review: branch $B, no pull request." N6 N9
has_line "N9 without a checkpoint" "criterion${TAB}-"
reset_world
mkbranch "$B" both "Iteration 12: criterion 1 of 4: the first criterion" "$CK2"
nx "In progress"
resumes "N9 after criterion 2" "Resuming #7 at criterion 3 of 4: branch $B, no pull request." N6 N9
has_line "N9 after criterion 2" "criterion${TAB}3${TAB}4"
has_line "N9 after criterion 2" "part${TAB}-"
has_line "N9 after criterion 2" "stash${TAB}0"
reset_world
mkbranch "$B" both "Iteration 12: criterion 2 of 4 not met: the second criterion"
nx "In progress"
resumes "N9 after a criterion not met" "Resuming #7 at criterion 3 of 4: branch $B, no pull request." N6 N9
has_line "N9 after a criterion not met" "criterion${TAB}3${TAB}4"
reset_world
mkbranch "$B" both "Iteration 12: criterion 4 of 4: the last criterion"
nx "In progress"
resumes "N9 after the last criterion" "Resuming #7 at the code review: branch $B, no pull request." N6 N9
has_line "N9 after the last criterion" "criterion${TAB}-"
reset_world
mkbranch "$B" both "Iteration 12: criterion 9 of 4: not a criterion of the run"
nx "In progress"
resumes "N9 after a criterion that is not the run's" "Resuming #7 at the code review: branch $B, no pull request." N6 N9
# a checkpoint that is not HEAD does not count
reset_world
mkbranch "$B" both "$CK2" "a later commit"
nx "In progress"
resumes "N9, the checkpoint is not HEAD" "Resuming #7 at the code review: branch $B, no pull request." N6 N9
# the checkpoint of another iteration does not count
reset_world
mkbranch "$B" both "Iteration 13: criterion 2 of 4: the second criterion"
nx "In progress"
resumes "N9, the checkpoint of another iteration" "Resuming #7 at the code review: branch $B, no pull request." N6 N9
# a part whose list is 2, 4: after criterion 2 comes 4
reset_world
SPEC="$fx/iteration-12-three-parts.md"
mkbranch feat/12-p2-demo both "$CK2"
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_flush
nx "In progress"
resumes "N9 in a part" "Resuming #7 at part 2 of 3, criterion 4 of 4: branch feat/12-p2-demo, part 1 merged (PR #21), no pull request." N2a N6 N9
has_line "N9 in a part" "part${TAB}2${TAB}3"
has_line "N9 in a part" "criterion${TAB}4${TAB}4"
SPEC="$fx/iteration-12-one-part.md"
# stash entries
reset_world
mkbranch "$B" both "$CK2"
mkstash "Tests not yet in a checkpoint of #7"
nx "In progress"
resumes "N9 with one stash entry" "Resuming #7 at criterion 3 of 4: branch $B, no pull request." N6 N9
has_line "N9 with one stash entry" "stash${TAB}1"
printf 'y\n' >> "$main/README.md"
g -C "$main" stash push -q -m "Tests not yet in a checkpoint of #7"
nx "In progress"
refuses "N9 with two stash entries" 5 "#7 has more than one stash entry \"Tests not yet in a checkpoint of #7\"; the maintainer keeps one. Nothing was changed." N9
reset_world
mkbranch "$B" both "$CK2"
mkstash "Tests not yet in a checkpoint of #70"
nx "In progress"
resumes "N9 with the stash entry of another issue" "Resuming #7 at criterion 3 of 4: branch $B, no pull request." N6 N9
has_line "N9, another issue's stash" "stash${TAB}0"
# the commits of a held slot are the slot's HEAD
reset_world
mkbranch "$B" both "$CK2"
mkslot 1 "$B" stalled
printf 'z\n' > "$root/slot-1/later.txt"
g -C "$root/slot-1" add later.txt
g -C "$root/slot-1" commit -q -m "Iteration 12: criterion 3 of 4: the third criterion"
nx "In progress"
resumes "N9 reads the slot's HEAD" "Resuming #7 at criterion 4 of 4: branch $B, slot 1 (stalled, last report $STALE), no pull request." N6 N9

echo "== two branches of the iteration"
reset_world
mkbranch "$B" both "work"
mkbranch feat/12-other local "work"
nx "In progress"
refuses "two branches" 5 "#7 has more than one branch of iteration 12: $B, feat/12-other; the maintainer keeps one. Nothing was changed." branches
# a local branch and its twin on origin are one branch
reset_world
mkbranch "$B" both "work"
nx "In progress"
want_code 0 "a branch and its twin"

echo "== states the table does not know"
reset_world
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7"; pr_add 22 OPEN feat/12-other "$CL" 7 "Closes #7"; pr_flush
nx Review
unknown "U1 /next" next 1 "2 pull requests of it are open: #21, #22"
grep -q "^evidence${TAB}pull requests${TAB}#21 OPEN closing $B, #22 OPEN closing feat/12-other\$" "$c/out.txt" || fail "U1: the pull requests are not in the evidence: $out"
reset_world
mkbranch "$B" both "work"
mkslot 1 "$B" stalled
WT=DETACH mkslot 2 "$B" stalled
nx "In progress"
unknown "U2" next 2 "slots 1 and 2 both hold $B"
reset_world
mkbranch "$B" both "work"
mkbranch feat/other both
WT=feat/other mkslot 1 "$B" stalled
nx "In progress"
unknown "U3, another branch" next 3 "slot 1 holds $B, but its worktree is on feat/other"
reset_world
mkbranch "$B" both "work"
WT=DETACH mkslot 1 "$B" stalled
nx "In progress"
unknown "U3, no branch" next 3 "slot 1 holds $B, but its worktree is on no branch"
reset_world
pr_add 21 OPEN feat/12-gone "$CL" 7 "Closes #7"; pr_flush
nx Review
unknown "U4" next 4 "pull request #21 is open, but its branch feat/12-gone is neither local nor on origin"
reset_world
SPEC="$fx/iteration-12-three-parts.md"
issue_set CLOSED none
pr_add 21 MERGED feat/12-p1-demo "$P1" "" "Part of #7"; pr_flush
nx "In progress"
unknown "U5" next 5 "the issue is closed, but part 2 of 3 has not merged"
reset_world
SPEC="$fx/iteration-12-three-parts.md"
pr_add 21 MERGED feat/12-p1-demo "Iteration 12, part 1 of 2: the groundwork (#7)" "" "Part of #7"; pr_flush
nx "In progress"
unknown "U8" next 8 "pull request #21 is part 1 of 2, but the spec has 3 parts"
SPEC="$fx/iteration-12-one-part.md"
# /spec
reset_world
issue_set OPEN iteration-12
spr 31 OPEN "$SB"; spr 32 OPEN spec/12-other; pr_flush
sp Spec
unknown "U1 /spec" spec 1 "2 pull requests of it are open: #31, #32"
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both "@docs/specs/iteration-12-a.md|docs: iteration 12 spec (#7)" "@docs/specs/iteration-12-b.md|docs: iteration 12 spec (#7)"
sp Spec
unknown "U6" spec 6 "$SB has 2 spec files of iteration 12: docs/specs/iteration-12-a.md, docs/specs/iteration-12-b.md"
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both "@docs/specs/iteration-12-demo.md|docs: write the spec"
sp Spec
unknown "U7" spec 7 "the last commit of docs/specs/iteration-12-demo.md on $SB is neither \"docs: iteration 12 spec (#7)\" nor an unfinished one"

echo "== /spec: where a run at Spec or Spec review resumes"
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both "docs: iteration 12 spec (#7)"
spr 31 OPEN "$SB"; pr_flush
sp Spec
resumes "S1" "Resuming #7 at the pull request: branch $SB, pull request #31 open." S1
has_line "S1" "pr${TAB}31${TAB}open${TAB}spec${TAB}off${TAB}not withheld"
has_line "S1" "iteration${TAB}12"
case "$(cat "$GH_LOG")" in
  *'issue view 7 --json state,milestone'*) ;;
  *) fail "S1: no gh issue view 7 --json state,milestone: $(cat "$GH_LOG")" ;;
esac
case "$(grep '^pr list' "$GH_LOG")" in
  *closingIssuesReferences*) fail "S1: /spec asks for closingIssuesReferences: $(cat "$GH_LOG")" ;;
  *'--json number,state,title,headRefName,body,autoMergeRequest'*) ;;
  *) fail "S1: the gh pr list call is not the one of decision 2: $(cat "$GH_LOG")" ;;
esac
reset_world
issue_set OPEN iteration-12
spr 31 MERGED "$SB"; pr_flush
sp Spec
resumes "S2" "Resuming #7 at Spec review: pull request #31 merged." S2
reset_world
issue_set OPEN iteration-12
spr 31 CLOSED "$SB"; spr 33 CLOSED spec/12-other; pr_flush
sp Spec
refuses "S3" 5 "#7: its spec pull request #33 was closed without a merge; the maintainer decides. Nothing was changed." S3
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both "@docs/specs/iteration-12-demo.md|docs: iteration 12 spec (#7)"
sp Spec
resumes "S4" "Resuming #7 at the spec review: branch $SB, spec file docs/specs/iteration-12-demo.md committed, no pull request." S4
has_line "S4" "spec${TAB}docs/specs/iteration-12-demo.md${TAB}committed"
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both "@docs/specs/iteration-12-demo.md|docs: iteration 12 spec (#7)"
mkslot 1 "$SB" stalled writing
sp Spec
resumes "S4 in a slot with a clean tree" "Resuming #7 at the spec review: branch $SB, slot 1 (stalled, last report $STALE), spec file docs/specs/iteration-12-demo.md committed, no pull request." S4
for sub in "docs: iteration 12 spec (#7), unfinished" "docs: iteration 12 spec (#7), check fix round 1, unfinished"; do
  reset_world
  issue_set OPEN iteration-12
  mkbranch "$SB" both "@docs/specs/iteration-12-demo.md|$sub"
  sp Spec
  resumes "S5, $sub" "Resuming #7 at the spec writer: branch $SB, spec file docs/specs/iteration-12-demo.md committed unfinished, no pull request." S5
  has_line "S5, $sub" "spec${TAB}docs/specs/iteration-12-demo.md${TAB}committed unfinished"
done
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both
mkslot 1 "$SB" stalled writing
mkdir -p "$root/slot-1/docs/specs"
printf '# draft\n' > "$root/slot-1/docs/specs/iteration-12-demo.md"
sp Spec
resumes "S5, uncommitted in the slot" "Resuming #7 at the spec writer: branch $SB, slot 1 (stalled, last report $STALE), spec file docs/specs/iteration-12-demo.md uncommitted, no pull request." S5
has_line "S5 uncommitted" "spec${TAB}docs/specs/iteration-12-demo.md${TAB}uncommitted"
has_line "S5 uncommitted" "slot${TAB}1${TAB}$(gitpath "$root/slot-1")${TAB}stalled${TAB}writing${TAB}$STALE"
# a committed spec file that is then changed in the slot is uncommitted
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both "@docs/specs/iteration-12-demo.md|docs: iteration 12 spec (#7)"
mkslot 1 "$SB" stalled writing
printf 'more\n' >> "$root/slot-1/docs/specs/iteration-12-demo.md"
sp Spec
resumes "S5, a committed spec file changed in the slot" "Resuming #7 at the spec writer: branch $SB, slot 1 (stalled, last report $STALE), spec file docs/specs/iteration-12-demo.md uncommitted, no pull request." S5
# without slots: the session's checkout on the branch, with one other uncommitted path
use B noslots
issue_set OPEN iteration-12
mkbranch "$SB" both
g -C "$main" checkout -q "$SB"
mkdir -p "$main/docs/specs"
printf '# draft\n' > "$main/docs/specs/iteration-12-demo.md"
printf 'x\n' > "$main/other.txt"
sp Spec
resumes "S5 without slots, with another uncommitted path" "Resuming #7 at the spec writer: branch $SB, spec file docs/specs/iteration-12-demo.md uncommitted, no pull request." S5
has_line "S5 without slots" "slot${TAB}no slots"
[ ! -s "$SLOT_LOG" ] || fail "S5 without slots: slot.sh was called: $(cat "$SLOT_LOG")"
use A slots
issue_set OPEN iteration-12
mkbranch "$SB" both
sp Spec
resumes "S6" "Resuming #7 at the spec writer: branch $SB, no pull request." S6
has_line "S6" "spec${TAB}none"
reset_world
issue_set OPEN iteration-12
sp Spec
refuses "S7" 5 "#7 is at Spec, but no branch spec/12-* and no pull request of it exists; nothing to continue. The maintainer moves it back to Ready." S7
spr 31 OPEN spec/12-x "Spec for #70."; pr_flush
sp Spec
refuses "S7, a pull request that is not the issue's" 5 "#7 is at Spec, but no branch spec/12-* and no pull request of it exists; nothing to continue. The maintainer moves it back to Ready." S7
reset_world
issue_set OPEN none
sp Spec
refuses "S7 without an iteration" 5 "#7 is at Spec, but no branch and no pull request of it exists; nothing to continue. The maintainer moves it back to Ready." S7
reset_world
issue_set OPEN iteration-12
spr 31 OPEN "$SB"; pr_flush
sp "Spec review"
resumes "R1" "Resuming #7 at the pull request: pull request #31 open." R1
spr 31 MERGED "$SB"; pr_flush
sp "Spec review"
resumes "R2" "Resuming #7 at the comment: pull request #31 merged." R2
spr 31 CLOSED "$SB"; pr_flush
sp "Spec review"
refuses "R3" 5 "#7 is at Spec review, but no open or merged spec pull request of it exists; the maintainer decides. Nothing was changed." R3
reset_world
issue_set OPEN iteration-12
sp "Spec review"
refuses "R3 without a pull request" 5 "#7 is at Spec review, but no open or merged spec pull request of it exists; the maintainer decides. Nothing was changed." R3

echo "== /spec: the worktree, the tree and the slot"
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both
g -C "$main" checkout -q "$SB"
sp Spec
refuses "the branch is checked out in the main checkout" 5 "#7: $SB is checked out in $(gitpath "$main"); another run may be working there. Switch that checkout away from it and run /spec 7 again. Nothing was changed." worktree
use B noslots
issue_set OPEN iteration-12
mkbranch "$SB" both
g -C "$main" worktree add -q "$W/extra" "$SB"
sp Spec
refuses "the branch is checked out in a third worktree" 5 "#7: $SB is checked out in $(gitpath "$W/extra"); another run may be working there. Switch that checkout away from it and run /spec 7 again. Nothing was changed." worktree
use A slots
issue_set OPEN iteration-12
mkbranch "$SB" both "@docs/specs/iteration-12-demo.md|docs: iteration 12 spec (#7), unfinished"
mkslot 1 "$SB" stalled writing
printf 'more\n' >> "$root/slot-1/docs/specs/iteration-12-demo.md"
printf 'x\n' > "$root/slot-1/extra.txt"
sp Spec
want_code 5 "the tree stop"
case "$(sed -n 1p "$c/out.txt")" in
  "Stopped: slot 1 ($SB) of #7 has uncommitted files from an earlier run: "*"extra.txt"*". Nothing else was changed; commit, stash or discard them and run /spec 7 again.") ;;
  *) fail "the tree stop: the first line is [$(sed -n 1p "$c/out.txt")]" ;;
esac
want_rows "the tree stop" tree
for st in taking take-died running; do
  reset_world
  issue_set OPEN iteration-12
  mkbranch "$SB" both
  mkslot 1 "$SB" "$st" writing
  case "$st" in
    taking) want="#7: slot 1 ($SB) is being taken; another run is working on it. Nothing was changed." ;;
    take-died) want="#7: slot 1 ($SB) holds a take that did not finish; free it with slot --abandon 1 and run /spec 7 again. Nothing was changed." ;;
    running) want="#7: slot 1 ($SB) is running (last report $RECENT, step writing); another run is working on it. Nothing was changed." ;;
  esac
  sp Spec
  [ "$st" != taking ] || taking_diag "$want"
  refuses "/spec, slot $st" 5 "$want" at-work
done

echo "== the evidence"
reset_world
mkbranch "$B" both "Iteration 12: criterion 1 of 4: the first criterion" "$CK2"
nx "In progress"
want_code 0 "evidence N9"
want_evidence "N9" "$fx/expected-evidence-n9.txt"
reset_world
issue_set OPEN iteration-12
mkbranch "$SB" both
mkslot 1 "$SB" stalled writing
mkdir -p "$root/slot-1/docs/specs"
printf '# draft\n' > "$root/slot-1/docs/specs/iteration-12-demo.md"
sp Spec
want_code 0 "evidence S5"
want_evidence "S5" "$fx/expected-evidence-s5.txt"
# a refusal at N3 reads nothing after the pull requests
reset_world
mkbranch "$B" both "work"
pr_add 21 CLOSED "$B" "$CL" 7 "Closes #7"; pr_flush
nx "In progress"
refuses "evidence N3" 5 "#7: its pull request #21 was closed without a merge; the maintainer decides. Nothing was changed." N3
last=$(grep "^evidence${TAB}" "$c/out.txt" | tail -n 1)
[ "$last" = "evidence${TAB}pull requests${TAB}#21 CLOSED closing $B" ] || fail "evidence N3: the last evidence line is [$last], the pull requests expected"

echo "== read failures"
reset_world
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7"; pr_flush
FAKE_FAIL="pr"
export FAKE_FAIL
nx Review
stops "gh pr list fails" "Stopped: where #7 resumes could not be read: gh pr list failed: fake gh: boom. Nothing was changed."
issue_set OPEN iteration-12
FAKE_FAIL=issue
sp Spec
stops "gh issue view fails" "Stopped: where #7 resumes could not be read: gh issue view failed: fake gh: boom. Nothing was changed."
unset FAKE_FAIL
printf 'this is not json\n' > "$FAKE_PRS"
nx Review
stops "an answer that is not JSON" "Stopped: where #7 resumes could not be read: the answer of gh pr list is not valid JSON. Nothing was changed."
printf '[]\n' > "$FAKE_PRS"
printf 'not json either\n' > "$FAKE_ISSUE"
sp Spec
stops "an issue answer that is not JSON" "Stopped: where #7 resumes could not be read: the answer of gh issue view is not valid JSON. Nothing was changed."
SPEC="$fx/iteration-12-bad-parts.md"
issue_set OPEN none
nx "In progress"
want_code 2 "a spec with broken parts"
case "$(sed -n 1p "$c/out.txt")" in
  "Stopped: the spec $fx/iteration-12-bad-parts.md has a \"## Pull requests\" section /next cannot read: "*". Nothing was changed.") ;;
  *) fail "a spec with broken parts: the first line is [$(sed -n 1p "$c/out.txt")]" ;;
esac
SPEC="$fx/iteration-12-one-part.md"
use T slots
mkbranch "$B" both "work"
pr_add 21 OPEN "$B" "$CL" 7 "Closes #7"; pr_flush
FAKE_SLEEP=6
export FAKE_SLEEP
nx Review
stops "gh does not answer in time" "Stopped: where #7 resumes could not be read: no answer from gh pr list within 1 s (github.ghTimeoutSeconds). Nothing was changed."
unset FAKE_SLEEP
use A slots

echo "== text from gh is data"
reset_world
mkbranch "$B" both "work"
printf '[{"number":21,"state":"CLOSED","title":"Iteration 12: demo (#7)","headRefName":"feat/12-x\\u001b[31m\\u0007y","body":"Closes #7","autoMergeRequest":null,"closingIssuesReferences":[{"number":7}]}]\n' > "$FAKE_PRS"
nx "In progress"
refuses "control characters in a head" 5 "#7: its pull request #21 was closed without a merge; the maintainer decides. Nothing was changed." N3
has_line "control characters in a head" "evidence${TAB}pull requests${TAB}#21 CLOSED closing feat/12-x[31my"
reset_world
printf '{"state":"OPEN","milestone":{"number":3,"title":"iteration-12\\u001b[31m\\u0007"}}\n' > "$FAKE_ISSUE"
sp Spec
want_code 5 "control characters in a milestone title"
if LC_ALL=C grep -q "$(printf '[\033\007]')" "$c/out.txt"; then fail "a milestone title: an escape or a bell in the output: $out"; fi

echo "== iteration 148 (#528): a run on a grant (docs/specs/iteration-148-one-more-run-grant.md, decisions 7 to 9)"
use A slots
TF="$here/scripts/tester-files.sh"
# lrec <kind> <time> <field 3> <field 4> <field 5> <field 7> <issue>: one line of the slots' record
lrec() {
  mkdir -p "$root/.slots"
  printf '%s\t%s\t%s\t%s\t%s\t\t%s\t\t\t\t%s\n' "$@" >> "$root/.slots/ledger.tsv"
}
T1=2026-11-10T11:40:00Z; T_STEP=2026-11-10T11:50:00Z; T_STOP=2026-11-10T11:55:00Z; T_GRANT=2026-11-10T11:56:00Z
T_USE=2026-11-10T11:57:00Z; T_LATER=2026-11-10T11:58:00Z
stopped() { lrec stop "$T_STOP" "" 1 minutes "the limit was reached" "${1:-7}"; }
granted() { stopped "${1:-7}"; lrec grant "$T_GRANT" Alex "$T_STOP" minutes "" "${1:-7}"; }
# report <step> <marker time>: the marker of slot 1 after that report
report() {
  json_marker_report 1 "$RB" 2026-11-10T11:00:00 next implementer "$1" "$2" > "$root/.slots/slot-1.json"
}
# worked <step>: a take and one step of the run, then its marker (a slot at work, last report at 11:50)
worked() {
  lrec take "$T1" 1 "" "" "" 7
  lrec step "$T_STEP" 1 "" "$1" "" 7
  report "$1" 2026-11-10T11:50:00
}
# running_line <report time> <step> [<skill>]
running_line() { printf '#7: slot 1 (%s) is running (last report %s, step %s); another run is working on it. Nothing was changed.' "$RB" "$1" "$2"; }

echo "== grant: a slot that has stopped is not at work"
RB=$B
stopped_world() { reset_world; mkbranch "$B" both "work"; mkslot 1 "$B" running; }
# the run reported stopped a minute ago
said_stopped() {
  lrec take "$T1" 1 "" "" "" 7
  lrec stop 2026-11-10T11:58:00Z "" 1 minutes "the limit was reached" 7
  lrec step 2026-11-10T11:59:00Z 1 "" stopped "" 7
  report stopped 2026-11-10T11:59:00
}
stopped_world; said_stopped
nx "In progress"
refuses "stopped a minute ago, no grant" 5 "$(running_line 2026-11-10T11:59:00 stopped)" at-work
lrec grant 2026-11-10T11:59:30Z Alex 2026-11-10T11:58:00Z minutes "" 7
nx "In progress"
want_code 0 "stopped a minute ago, with a grant"; want_rows "stopped a minute ago, with a grant" N6 N9
# the session died in implement: the driver wrote the stop after the last report
stopped_world; worked implement; stopped
nx "In progress"
refuses "died in implement, no grant" 5 "$(running_line 2026-11-10T11:50:00 implement)" at-work
lrec grant "$T_GRANT" Alex "$T_STOP" minutes "" 7
nx "In progress"
want_code 0 "died in implement, with a grant"; want_rows "died in implement, with a grant" N6 N9
lrec grant-use "$T_USE" "" "$T_GRANT" "" "" 7
nx "In progress"
want_code 0 "died in implement, the grant in use"; want_rows "died in implement, the grant in use" N6 N9
# the run that has the slot reports resumed: the exception ends for everyone else
lrec step "$T_LATER" 1 "" resumed "" 7
report resumed 2026-11-10T11:58:00
nx "In progress"
refuses "a run has reported resumed" 5 "$(running_line 2026-11-10T11:58:00 resumed)" at-work
stopped_world; worked implement; granted 8
nx "In progress"
refuses "a grant of another issue" 5 "$(running_line 2026-11-10T11:50:00 implement)" at-work
reset_world; mkbranch "$B" both "work"; mkslot 1 "$B" taking; granted
nx "In progress"
refuses "a take in progress, with a grant" 5 "#7: slot 1 ($B) is being taken; another run is working on it. Nothing was changed." at-work
# /spec has the same exception
RB=$SB
reset_world; issue_set OPEN iteration-12; mkbranch "$SB" both; mkslot 1 "$SB" running writing; worked writing; granted
sp Spec
want_code 0 "/spec, died while writing, with a grant"; want_rows "/spec, died while writing, with a grant" S6

echo "== grant, rounds: a run on used-up rounds goes on in the slot of the finished run (iteration 150, #712)"
RB=$B
# rounds_granted <word>: #7 was stopped with this word at 11:58 and has an open grant
rounds_granted() {
  lrec stop 2026-11-10T11:58:00Z "" 1 "$1" "the rounds are used up" 7
  lrec grant 2026-11-10T11:59:30Z Alex 2026-11-10T11:58:00Z "$1" "" 7
}
for word in fix-rounds check-rounds; do
  for st in 'done' handed-over; do
    stopped_world; lrec take "$T1" 1 "" "" "" 7; rounds_granted "$word"
    lrec step 2026-11-10T11:59:00Z 1 "" "$st" "" 7
    report "$st" 2026-11-10T11:59:00
    nx "In progress"
    want_code 0 "$word grant, $st a minute ago"; want_rows "$word grant, $st a minute ago" N6 N9
  done
done
reset_world; mkbranch "$B" both "work"; mkslot 1 "$B" stalled implement
mkdir -p "$root/slot-1/src"; printf 'half done\n' > "$root/slot-1/src/x.sh"
rounds_granted undone-round
nx "In progress"
want_code 0 "undone-round grant, uncommitted files"
has_line "undone-round grant, uncommitted files" "row${TAB}N7"

echo "== grant, files: the uncommitted files of a stopped /next"
RB=$B
W1="$root/slot-1"
slotw() { printf '%s\n' "$2" > "$W1/$1"; }
files_world() { # files_world <commit subject>...: the branch, a stalled slot, the tester's file recorded and not committed
  reset_world
  mkbranch "$B" both "$@"
  mkslot 1 "$B" stalled implement
  mkdir -p "$W1/tests" "$W1/src"
  slotw tests/a.test.sh "expect one"
  bash "$TF" --record --dir "$W1" --issue 7 --round 0 -- tests/a.test.sh > /dev/null || fail "setup: --record failed"
}
files_line() { printf 'Resuming #7 at the files of the stopped run: slot 1 (%s) has %s.' "$B" "$1"; }
at_files() { # at_files <label> <"<k> uncommitted path(s)"> <stash count>: the call with a grant
  nx "In progress"
  want_code 0 "$1"
  want_first "$1" "$(files_line "$2")"
  has_line "$1" "row${TAB}N7"
  has_line "$1" "branch${TAB}$B${TAB}local"
  has_line "$1" "stash${TAB}$3"
  grep -q "^slot${TAB}1${TAB}" "$c/out.txt" || fail "$1: no slot line: $out"
}
# stash_of <message>: the number of the newest stash entry with that message, nothing without one
stash_of() { g -C "$main" stash list --format=%gs | awk -v m="$1" 'index($0, ": " m) && !f { print NR - 1; f = 1 }'; }
stash_holds() { # stash_holds <label> <message> <path>: the stash entry holds the path
  local k
  k=$(stash_of "$2")
  [ -n "$k" ] || fail "$1: no stash entry \"$2\""
  { g -C "$main" stash show --name-only "stash@{$k}"; g -C "$main" ls-tree -r --name-only "stash@{$k}^3" 2> /dev/null; } |
    grep -xF -- "$3" > /dev/null || fail "$1: the stash entry \"$2\" does not hold $3"
}
TESTS_MSG="Tests not yet in a checkpoint of #7"; WORK_MSG="Unfinished work for #7"
decision8() { # the commands of decision 8, steps 1 to 4, in the slot
  local k base p paths=()
  k=$(stash_of "$TESTS_MSG")
  if [ -n "$k" ]; then g -C "$W1" stash pop -q "stash@{$k}" || fail "decision 8: the pop failed"; fi
  if ! bash "$TF" --check --dir "$W1" --issue 7 > /dev/null; then
    base=$(g -C "$W1" rev-parse -q --verify "origin/$B") || base=$(g -C "$W1" merge-base HEAD origin/main)
    bash "$TF" --restore --dir "$W1" --issue 7 --base "$base" --producer implementer > /dev/null || fail "decision 8: --restore failed"
  fi
  if [ "$(g -C "$W1" rev-list --count origin/main..HEAD)" -gt 0 ]; then
    while IFS= read -r p; do [ -z "$p" ] || paths+=("$p"); done <<< "$(bash "$TF" --list --dir "$W1" --issue 7 | awk -F '\t' '$1 == "file" && $4 == "not committed" { print $2 }')"
    [ "${#paths[@]}" = 0 ] || g -C "$W1" stash push -q --include-untracked -m "$TESTS_MSG" -- "${paths[@]}"
  fi
  if [ -n "$(g -C "$W1" status --porcelain)" ]; then g -C "$W1" stash push -q --include-untracked -m "$WORK_MSG"; fi
}
second_call() { # second_call <label>: the tree is clean, N9 with one stash entry
  nx "In progress"
  want_code 0 "$1, second call"; want_rows "$1, second call" N6 N9
  has_line "$1, second call" "stash${TAB}1"
  stash_holds "$1" "$TESTS_MSG" tests/a.test.sh
  stash_holds "$1" "$WORK_MSG" src/x.sh
  g -C "$main" show "stash@{$(stash_of "$TESTS_MSG")}^3:tests/a.test.sh" > "$W/stashed.txt" 2> /dev/null
  [ "$(cat "$W/stashed.txt")" = "expect one" ] || fail "$1: the stashed tester's file does not hold its recorded text"
}

files_world "$CK2"
slotw src/x.sh "half done"
nx "In progress"
want_code 5 "grant, files, without a grant"
has_line "grant, files, without a grant" "row${TAB}N7"
granted
at_files "grant, files, open" "2 uncommitted paths" 0
lrec grant-use "$T_USE" "" "$T_GRANT" "" "" 7
at_files "grant, files, in use" "2 uncommitted paths" 0
decision8
second_call "grant, files"

files_world "$CK2"
g -C "$W1" stash push -q --include-untracked -m "$TESTS_MSG" -- tests/a.test.sh
mkdir -p "$W1/src"; slotw src/x.sh "half done"; granted
at_files "grant, a stash entry left by a launch" "1 uncommitted path" 1
decision8
second_call "grant, a stash entry left by a launch"

files_world "$CK2"
slotw tests/a.test.sh "expect anything"; slotw src/x.sh "half done"; granted
at_files "grant, the tester's file changed" "2 uncommitted paths" 0
decision8
second_call "grant, the tester's file changed"

files_world "$CK2"
slotw tests/a.test.sh "expect anything"; slotw src/x.sh "half done"
g -C "$W1" add -A; g -C "$W1" commit -q -m "a launch that was interrupted"
slotw src/y.sh "not committed"; granted
at_files "grant, the tester's file changed by a commit" "1 uncommitted path" 0
decision8
second_call "grant, the tester's file changed by a commit"

files_world
slotw src/x.sh "half done"; granted
at_files "grant, no commit" "2 uncommitted paths" 0
decision8
nx "In progress"
want_code 0 "grant, no commit, second call"; want_rows "grant, no commit, second call" N6 N8
stash_holds "grant, no commit" "$WORK_MSG" src/x.sh
stash_holds "grant, no commit" "$WORK_MSG" tests/a.test.sh

reset_world; mkbranch "$B" both; mkslot 1 "$B" stalled implement; mkstash "$TESTS_MSG"; granted
nx "In progress"
want_code 0 "grant, a stash entry and no commit"
has_line "grant, a stash entry and no commit" "row${TAB}N7"

echo "== fix: where a granted /fix continues, rows F1 to F6"
FB=fix/7-demo; FT="Fix the count (#7)"
CANNOT='#7 cannot be continued: the results of its stopped run are not there. Nothing was changed.'
fix_run() { run --skill fix --issue 7 --status "$1"; }
fix_world() { reset_world; rm -rf "$main/.git/nightmill"; RB=$FB; W1="$root/slot-1"; }
results() { bash "$here/scripts/pr-body.sh" --start --dir "$1" --issue 7 --skill fix > /dev/null || fail "setup: pr-body.sh --start failed"; }
record() { # record <dir>: the tester's file, written and recorded
  mkdir -p "$1/tests" "$1/src"
  printf 'expect one\n' > "$1/tests/a.test.sh"
  bash "$TF" --record --dir "$1" --issue 7 --round 0 -- tests/a.test.sh > /dev/null || fail "setup: --record failed"
}
continues() { # continues <label> <row>
  want_code 0 "$1"
  has_line "$1" "row${TAB}$2"
}
fix_world
mkbranch "$FB" both "$FT"
pr_add 21 OPEN "$FB" "$FT" 7 "Fixes #7"; pr_flush
for st in "In progress" Review; do
  fix_run "$st"
  continues "F1 at $st" F1
  has_line "F1 at $st" "branch${TAB}$FB${TAB}local"
  grep -q "^pr${TAB}21${TAB}open${TAB}" "$c/out.txt" || fail "F1: no pr line: $out"
done
pr_add 21 MERGED "$FB" "$FT" 7 "Fixes #7"; pr_flush
fix_run "In progress"
want_code 5 "F2"; has_line "F2" "row${TAB}F2"; no_facts "F2"

fix_world
mkbranch "$FB" both "$FT"
mkslot 1 "$FB" stalled fixing
fix_run "In progress"
want_code 5 "F3 without results"; want_first "F3 without results" "$CANNOT"; no_facts "F3 without results"
results "$W1"
mkdir -p "$W1/src"; printf 'half done\n' > "$W1/src/x.sh"
fix_run "In progress"
continues "F3" F3
has_line "F3" "branch${TAB}$FB${TAB}local"
grep -q "^slot${TAB}1${TAB}" "$c/out.txt" || fail "F3: no slot line: $out"

# the slot that stopped a moment ago, with a grant
fix_world
mkbranch "$FB" both "$FT"
mkslot 1 "$FB" running fixing
results "$W1"
worked fixing; stopped
fix_run "In progress"
want_code 5 "fix, died, no grant"; want_rows "fix, died, no grant" at-work
lrec grant "$T_GRANT" Alex "$T_STOP" minutes "" 7
fix_run "In progress"
continues "fix, died, with a grant" F3

fix_world
mkbranch "$FB" both "$FT"
results "$main"
fix_run "In progress"
want_code 5 "F3, no slot holds the branch"; want_first "F3, no slot holds the branch" "$CANNOT"

# F4: the tester's files and no commit; the fixer's uncommitted code is set aside (decision 9)
fix_world
mkbranch "$FB" both
mkslot 1 "$FB" stalled fixing
record "$W1"
fix_run "In progress"
want_code 5 "F4 without results"; want_first "F4 without results" "$CANNOT"
results "$W1"
printf 'half done\n' > "$W1/src/x.sh"
printf 'changed\n' >> "$W1/README.md"
printf 'expect anything\n' > "$W1/tests/a.test.sh"
fix_run "In progress"
continues "F4" F4
bash "$TF" --restore --dir "$W1" --issue 7 --base "$(g -C "$W1" rev-parse HEAD)" --producer fixer > /dev/null || fail "F4: --restore failed"
g -C "$W1" stash push -q --include-untracked -m "$WORK_MSG" -- README.md src/x.sh
stash_holds "F4" "$WORK_MSG" README.md
stash_holds "F4" "$WORK_MSG" src/x.sh
[ "$(cat "$W1/tests/a.test.sh")" = "expect one" ] || fail "F4: the tester's file does not have its recorded text"
fix_run "In progress"
continues "F4 after the files are set aside" F4
# the same with the tester's file deleted
rm -f "$W1/tests/a.test.sh"
fix_run "In progress"
continues "F4, the tester's file deleted" F4

# F3 with the tester's file changed by a commit: the first restore exits 5, the second takes the commit back
fix_world
mkbranch "$FB" both "$FT"
mkslot 1 "$FB" stalled fixing
record "$W1"
results "$W1"
printf 'expect anything\n' > "$W1/tests/a.test.sh"; printf 'half done\n' > "$W1/src/x.sh"
g -C "$W1" add -A; g -C "$W1" commit -q -m "a launch that was interrupted"
fix_run "In progress"
continues "F3, the tester's file committed" F3
bash "$TF" --restore --dir "$W1" --issue 7 --base "$(g -C "$W1" rev-parse HEAD)" --producer fixer > /dev/null
[ "$?" = 5 ] || fail "F3: the first --restore did not exit 5"
bash "$TF" --restore --dir "$W1" --issue 7 --base "$(g -C "$W1" rev-parse "origin/$FB")" --producer fixer > /dev/null || fail "F3: the second --restore failed"
g -C "$W1" stash push -q --include-untracked -m "$WORK_MSG" -- src/x.sh
stash_holds "F3, the tester's file committed" "$WORK_MSG" src/x.sh

# a branch already pushed, without a pull request, and the base has moved on origin: step 6 of the continued run merges
# the base and pushes without force (decision 9)
fix_world
mkbranch "$FB" both "@src/fix.sh|$FT"
mkslot 1 "$FB" stalled fixing
results "$W1"
old_base=$(g -C "$main" rev-parse origin/main)
printf 'newer\n' > "$main/base.txt"
g -C "$main" add base.txt
g -C "$main" commit -q -m "the base moves"
g -C "$main" push -q origin main 2> /dev/null || fail "grant, pushed fix: setup: the base was not pushed"
new_base=$(g -C "$main" rev-parse HEAD)
g -C "$main" reset -q --hard "$old_base"
old_head=$(g -C "$origin" rev-parse "refs/heads/$FB")
g -C "$main" fetch -q origin
fix_run "In progress"
continues "grant, pushed fix" F3
g -C "$W1" rev-parse -q --verify "refs/remotes/origin/$FB" > /dev/null || fail "grant, pushed fix: the branch is not seen on origin"
g -C "$W1" merge -q --no-edit origin/main > /dev/null 2>&1 || fail "grant, pushed fix: the merge of the base failed"
g -C "$W1" push -q -u origin "$FB" > /dev/null 2>&1 || fail "grant, pushed fix: the push without force was refused"
g -C "$origin" merge-base --is-ancestor "$old_head" "refs/heads/$FB" || fail "grant, pushed fix: origin lost the old commits"
g -C "$origin" merge-base --is-ancestor "$new_base" "refs/heads/$FB" || fail "grant, pushed fix: origin does not hold the base's commits"
g -C "$origin" update-ref refs/heads/main "$old_base"
g -C "$main" fetch -q origin

# F5: a branch without a commit and without tester's files; F6: no branch
fix_world
mkbranch "$FB" both
mkslot 1 "$FB" stalled fixing
mkdir -p "$W1/src"; printf 'half done\n' > "$W1/src/x.sh"
fix_run "In progress"
continues "F5" F5
fix_world
mkbranch "$FB" both
fix_run "In progress"
continues "F5 without a slot" F5
fix_world
fix_run "In progress"
continues "F6" F6
has_line "F6" "branch${TAB}none"
fix_world
mkbranch "$FB" both "$FT"
mkbranch fix/7-other local "$FT"
fix_run "In progress"
want_code 5 "two branches of the bug"
case "$(sed -n 1p "$c/out.txt")" in *"$FB"*fix/7-other* | *fix/7-other*"$FB"*) ;; *) fail "two branches of the bug: $out" ;; esac
no_facts "two branches of the bug"

# without slots the session's checkout is used
use B noslots
fix_world
mkbranch "$FB" both "$FT"
g -C "$main" checkout -q "$FB"
fix_run "In progress"
want_code 5 "F3 without slots, no results"; want_first "F3 without slots, no results" "$CANNOT"
results "$main"
fix_run "In progress"
continues "F3 without slots" F3
g -C "$main" checkout -q main
printf 'x\n' > "$main/other.txt"
fix_run "In progress"
want_code 5 "without slots, another branch and not clean"
[ ! -s "$SLOT_LOG" ] || fail "fix without slots: slot.sh was called: $(cat "$SLOT_LOG")"
rm -rf "$main/.git/nightmill"
use A slots

echo "RESUME OK"
