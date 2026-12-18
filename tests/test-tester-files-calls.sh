#!/usr/bin/env bash
# Tests for #544 (iteration 117, decisions 7 to 9 and "Tests"): /next and /fix guard the tester's files with the three
# calls of scripts/tester-files.sh and no longer carry the git plumbing that did it, a resumed /next reads the record
# back with --list, and the script runs no git command that changes more than it should. A contract test over the
# commands the skills give (the flags of each call) and the commands the script must never hold; the behaviour of the
# script is tests/smoke-tester-files.sh. Each check has a break case: the same check run on a copy of skills/, agents/
# and scripts/tester-files.sh with one thing broken must fail.
# Text is joined (newlines to spaces, runs of spaces made one) and matched with case, never with a pipe into grep -q.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
here=$(pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-tester-files-calls.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

join() { printf '%s\n' "$1" | tr '\n' ' ' | sed -E 's/ +/ /g'; }

errs=0
bad() { echo "FAIL: $1"; errs=$((errs + 1)); }
text_of() { # text_of <root> <file>: the joined text, empty for a missing file
  [ -f "$1/$2" ] || return 0
  join "$(cat "$1/$2")"
}
has() { # has <root> <file> <string>
  local f=$1/$2 t
  [ -f "$f" ] || { bad "$2 does not exist"; return; }
  t=$(join "$(cat "$f")")
  case "$t" in *"$3"*) ;; *) bad "$2: missing: $3" ;; esac
}
lacks() { # lacks <root> <file> <string>
  local f=$1/$2 t
  [ -f "$f" ] || { bad "$2 does not exist"; return; }
  t=$(join "$(cat "$f")")
  case "$t" in *"$3"*) bad "$2: still names: $3" ;; esac
}
offset() {
  local t=$1 s=$2 head
  case "$t" in *"$s"*) ;; *) return 0 ;; esac
  head=${t%%"$s"*}
  printf '%s' "${#head}"
}
before() { # before <label> <text> <a> <b>
  local label=$1 t=$2 a=$3 b=$4 oa ob
  oa=$(offset "$t" "$a"); ob=$(offset "$t" "$b")
  [ -n "$oa" ] || { bad "$label: missing: $a"; return; }
  [ -n "$ob" ] || { bad "$label: missing: $b"; return; }
  [ "$oa" -lt "$ob" ] || bad "$label: '$a' is not before '$b'"
}
tail_from() {
  case "$1" in *"$2"*) printf '%s' "$2${1#*"$2"}" ;; esac
}
# the text of rule <n> of "The tester's files": from "<n>. **" to the next rule
rule_of() { # rule_of <root> <n>
  local t seg
  t=$(text_of "$1" skills/shared/testers-files.md)
  seg=$(tail_from "$t" "$2. **")
  case "$2" in
    1) seg=${seg%%" 2. **"*} ;;
    2) seg=${seg%%" 3. **"*} ;;
    3) seg=${seg%%" 4. **"*} ;;
    4) seg=${seg%%" 5. **"*} ;;
  esac
  printf '%s' "$seg"
}

checks() {
  local r=$1 f t seg w
  errs=0
  # (1) the shared file holds the three calls; rule 2 stays one rev-parse; rule 4 keeps the counting
  f=skills/shared/testers-files.md
  has "$r" "$f" 'scripts/tester-files.sh" --record --dir <dir> --issue <issue> --round 0 -- <tester files>'
  has "$r" "$f" 'scripts/tester-files.sh" --check --dir <dir> --issue <issue>'
  has "$r" "$f" 'scripts/tester-files.sh" --restore --dir <dir> --issue <issue> --base <round base> --producer <producer>'
  seg=$(rule_of "$r" 2)
  case "$seg" in *'git -C <slot> rev-parse HEAD'*) ;; *) bad "$f: rule 2 does not hold git -C <slot> rev-parse HEAD" ;; esac
  seg=$(rule_of "$r" 4)
  [ -n "$seg" ] || bad "$f: no rule 4"
  case "$seg" in *'The round is then failed: it counts as one fix round'*) ;; *) bad "$f: rule 4 is not followed by: The round is then failed: it counts as one fix round" ;; esac
  # iteration 121 (#548): the relaunch paragraph is the template tail-undone; rule 4 names it
  case "$seg" in *'tail-undone'*) ;; *) bad "$f: rule 4 does not name the tail: tail-undone" ;; esac
  # (2) no skill or agent carries the plumbing or the old placeholders
  for w in 'hash-object' 'update-index' 'checkout-index' 'diff --no-index' 'git -C <slot> ls-tree' \
           'reset -q -- <path>' '<tester blobs>' '<tester originals>'; do
    for f in $(cd "$r" && find skills agents -type f -name '*.md' | sort); do
      t=$(text_of "$r" "$f")
      case "$t" in *"$w"*) bad "$f: still names: $w" ;; esac
    done
  done
  # (3) a resumed run reads the record back
  f=skills/next/resume.md
  has "$r" "$f" "**The tester's files in a resumed run**"
  has "$r" "$f" 'tester-files.sh" --list --dir'
  t=$(text_of "$r" "$f")
  seg=$(tail_from "$t" "**The tester's files in a resumed run**")
  case "$seg" in *'- **0**'*) ;; *) bad "$f: the resumed run has no bullet 0" ;; esac
  case "$seg" in *'- **3**'*) ;; *) bad "$f: the resumed run has no bullet 3" ;; esac
  case "$seg" in *'--round 0'*) ;; *) bad "$f: the resumed run does not record with --round 0" ;; esac
  case "$t" in *'changed after the earlier run recorded them'*) bad "$f: still names the line: changed after the earlier run recorded them" ;; esac
  # (4) the tester step and the code review name the record
  f=skills/shared/tester.md
  t=$(text_of "$r" "$f")
  case "$t" in *'rule 1 of "The tester'*) ;; *) bad "$f: step 3 does not record by rule 1 of \"The tester's files\"" ;; esac
  f=skills/shared/code-review.md
  t=$(text_of "$r" "$f")
  case "$t" in *'tester-files.sh --list --dir <dir> --issue <issue>'*) ;; *) bad "$f: step 3 does not take the tester's part from --list" ;; esac
  case "$t" in *'recorded by rule 1 with `--round <k>`'*) ;; *) bad "$f: step 4 does not record by rule 1 with --round <k>" ;; esac
  case "$t" in *'the session remembers the round of each of its launches that revised the file'*) bad "$f: still names the session's memory of the rounds" ;; esac
  # (5) the script holds no command that changes what it should not
  f=scripts/tester-files.sh
  [ -f "$r/$f" ] || { bad "$f does not exist"; return; }
  t=$(text_of "$r" "$f")
  for w in 'fetch' ' add ' 'stash' 'switch' 'checkout ' 'clean' 'reset --hard' 'gh ' 'slot.sh'; do
    case "$t" in *"$w"*) bad "$f: names a command it must not run: $w" ;; esac
  done
  # git push and git commit as commands (with or without -C <dir>); the word in the pushed-commits sentence is not one
  for w in push commit; do
    re="(^|[^[:alnum:]_-])git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+$w([[:space:]]|\$)"
    if [[ "$t" =~ $re ]]; then
      bad "$f: names a command it must not run: git $w"
    fi
  done
}

checks "$here"
if [ "$errs" -ne 0 ]; then
  echo "test-tester-files-calls: $errs failure(s)"
  exit 1
fi

# --- break cases: each must make the checks fail on a copy
copy_root() { # copy_root <name>: a copy of skills/, agents/ and the script in $tmp/<name>
  local d=$tmp/$1
  mkdir -p "$d/scripts"
  cp -R "$here/skills" "$here/agents" "$d/"
  cp "$here/scripts/tester-files.sh" "$d/scripts/"
  printf '%s' "$d"
}
expect_fail() { # expect_fail <name> <edit command run in the copy's root>
  local d out
  d=$(copy_root "$1")
  (cd "$d" && eval "$2") || { bad "break case $1: the edit failed"; return; }
  out=$(checks "$d" 2>&1; echo "errs=$errs")
  case "$out" in *'FAIL:'*) ;; *) bad "break case $1: the checks did not fail" ;; esac
}
sedi() { sed -E "$1" "$2" > "$2.new" && mv "$2.new" "$2"; }

expect_fail no-check-call "sedi 's/--check --dir <dir> --issue <issue>/--chk/' skills/shared/testers-files.md"
expect_fail plumbing-back "printf '\n\`git hash-object -w -- <path>\`\n' >> skills/shared/tester.md"
expect_fail blobs-back "printf '\n<tester blobs>\n' >> skills/next/SKILL.md"
expect_fail old-line-back "printf '\nchanged after the earlier run recorded them\n' >> skills/next/resume.md"
expect_fail script-pushes "printf '\ngit -C \"\$d\" push origin\n' >> scripts/tester-files.sh"
expect_fail script-hard-reset "printf '\ngit -C \"\$d\" reset --hard\n' >> scripts/tester-files.sh"

if [ "$errs" -ne 0 ]; then
  echo "test-tester-files-calls: $errs failure(s)"
  exit 1
fi
echo "test-tester-files-calls: ok"
