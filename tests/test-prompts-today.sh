#!/usr/bin/env bash
# tests/test-prompts-today.sh - every template renders the prompt the skill gave (iteration 121, #548, part 1;
# docs/specs/iteration-121-role-prompt-files.md, decisions 1 to 3, 12 and 14, and "Tests"). tests/fixtures/prompts/ holds
# one case per template of templates/prompts/: <name>.case and <name>.want, written from the skills of skills/next,
# skills/fix, skills/spec and skills/shared at the from commit, before any template existed. A .case is, in order:
#   template <name>
#   from <path>              per file that carries the text at the from commit; for a shared file (skills/shared/) the
#                            next line is `role implementer` or `role fixer`
#   text <a fixed piece>     one or more: a piece of the block as that file carries it, line breaks as spaces, in the
#                            prompt's order
#   value <name> <line>      per entry, facts included, in the order passed (`value <name>` alone is an empty line; a
#                            name given again adds a line to its value)
# The .want is the prompt the skill gave with the values put in by hand. For each case the test runs
# scripts/prompt.sh --render <name> with the case's values on standard input and compares standard output with .want, byte
# for byte; checks that .want, joined, holds every text in order; and that every text is in a from file at the from commit
# F (git merge-base HEAD origin/<git.baseBranch>), joined (a shared file after tests/shared-step.sh applied its role).
# Every ```markdown block of the four folders at F has a case whose text holds the block's first fixed piece. Once a
# file of the four folders at F names prompt.sh (pull request 2 merged) nothing is left to compare with. In a temporary
# repository with its own bare origin it runs itself on a base branch that carries the text, one that changed a word, one
# with a block added, one whose skills name prompt.sh and a clone with no origin; with a case's want changed by one byte
# each of them fails.
#   tests/test-prompts-today.sh [--root <repository>]     --root is for the test's own temporary repositories
# bash 3.2 and Git Bash: no associative arrays, no mapfile, no ${x,,}; [[ =~ ]] only with the pattern in a variable.
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
self="$here/tests/test-prompts-today.sh"
root=$here
nested=0
if [ "${1:-}" = --root ]; then
  [ $# -eq 2 ] || { echo "usage: tests/test-prompts-today.sh [--root <repository>]" >&2; exit 2; }
  root=$2
  nested=1
elif [ $# -gt 0 ]; then
  echo "usage: tests/test-prompts-today.sh [--root <repository>]" >&2
  exit 2
fi
PROMPT="$root/scripts/prompt.sh"
FX="$root/tests/fixtures/prompts"
FOLDERS="skills/next skills/fix skills/spec skills/shared"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-prompts-today.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd -- "$tmp" && pwd -P)
TAB=$'\t'

fails=0
fail_() { echo "FAIL: $*"; fails=$((fails + 1)); }

[ -d "$FX" ] || { echo "FAIL: tests/fixtures/prompts does not exist"; exit 1; }
[ -f "$PROMPT" ] || { echo "FAIL: scripts/prompt.sh does not exist"; exit 1; }

name_re='^[a-z][a-z0-9]*(-[a-z0-9]+)*$'

flat() { tr '\n' ' ' | sed 's/  */ /g'; }

# --- the cases: <name>.case with <name>.want
: > "$tmp/cnames"
for cf in "$FX"/*.case; do
  [ -f "$cf" ] || continue
  b=$(basename "$cf" .case)
  printf '%s\n' "$b" >> "$tmp/cnames"
done
for wf in "$FX"/*.want; do
  [ -f "$wf" ] || continue
  b=$(basename "$wf" .want)
  [ -f "$FX/$b.case" ] || fail_ "$b: tests/fixtures/prompts/$b.want has no .case"
done
LC_ALL=C sort -u "$tmp/cnames" -o "$tmp/cnames"
ncases=$(wc -l < "$tmp/cnames" | tr -d ' ')
[ "$ncases" -gt 0 ] || { fail_ "tests/fixtures/prompts holds no case"; exit 1; }

# load_case <name>: c_template, c_froms (path), c_roles (role of the same index or empty), c_texts, and the entries file
load_case() {
  local n=$1 l
  c_bad=""; c_template=""; c_froms=(); c_roles=(); c_texts=()
  : > "$tmp/entries.$n"
  while IFS= read -r l || [ -n "$l" ]; do
    l=${l%$'\r'}
    case $l in
      "") ;;
      "#"*) ;;
      "template "*) c_template=${l#template } ;;
      "from "*) c_froms+=("${l#from }"); c_roles+=("") ;;
      "role "*)
        if [ ${#c_froms[@]} -eq 0 ]; then c_bad="a role line before any from line"
        else c_roles[$((${#c_froms[@]} - 1))]=${l#role }; fi ;;
      "text "*) c_texts+=("${l#text }") ;;
      "value "*) printf '%s\n' "${l#value }" >> "$tmp/entries.$n" ;;
      *) c_bad="the line \"$l\" is none of template, from, role, text, value" ;;
    esac
  done < "$FX/$n.case"
  [ -n "$c_template" ] || c_bad="${c_bad:-the case has no template line}"
  [ "$c_template" = "$n" ] || c_bad="${c_bad:-the case names the template $c_template, not $n}"
  [ ${#c_froms[@]} -ge 1 ] || c_bad="${c_bad:-the case has no from line}"
  [ ${#c_texts[@]} -ge 1 ] || c_bad="${c_bad:-the case has no text line}"
  [ -f "$FX/$n.want" ] || c_bad="${c_bad:-the case has no $n.want}"
  return 0
}

# in_order <flat want file> <texts file>: every line of the texts file is in the flat want, each after the one before
cat > "$tmp/inorder.awk" <<'EOF'
FNR == NR { w = w $0; next }
{
  rest = substr(w, pos + 1)
  ix = index(rest, $0)
  if (ix == 0) { print $0; bad = 1; exit 1 }
  pos = pos + ix - 1 + length($0)
}
END { exit bad ? 1 : 0 }
EOF

# --- criterion 1: every template has a case and every case's template exists
if bash "$PROMPT" --list > "$tmp/list.txt" 2> "$tmp/list.err"; then
  awk -F'\t' '{ print $1 }' "$tmp/list.txt" | LC_ALL=C sort -u > "$tmp/tnames"
  while IFS= read -r k; do fail_ "$k: the template has no case in tests/fixtures/prompts"; done < <(LC_ALL=C comm -23 "$tmp/tnames" "$tmp/cnames")
  while IFS= read -r k; do fail_ "$k: the case's template is not in templates/prompts"; done < <(LC_ALL=C comm -13 "$tmp/tnames" "$tmp/cnames")
else
  fail_ "prompt.sh --list failed: $(head -n 1 "$tmp/list.err")"
fi

# --- each case: the rendering against .want, and .want against the texts
while IFS= read -r n; do
  load_case "$n"
  if [ -n "$c_bad" ]; then fail_ "$n.case: $c_bad"; continue; fi
  if ! [[ $n =~ $name_re ]]; then fail_ "$n.case: the name is not of the form"; continue; fi
  bash "$PROMPT" --render "$n" < "$tmp/entries.$n" > "$tmp/out.$n" 2> "$tmp/err.$n"
  rc=$?
  if [ "$rc" != 0 ]; then
    fail_ "$n: prompt.sh --render exited $rc: $(head -n 1 "$tmp/out.$n")$(head -n 1 "$tmp/err.$n")"
  elif ! cmp -s "$tmp/out.$n" "$FX/$n.want"; then
    ln=$(cmp "$tmp/out.$n" "$FX/$n.want" 2>/dev/null | sed -n 's/.* line \([0-9][0-9]*\).*/\1/p')
    got=$(sed -n "${ln:-1}p" "$tmp/out.$n")
    want=$(sed -n "${ln:-1}p" "$FX/$n.want")
    fail_ "$n: the rendering differs from $n.want at line ${ln:-1}: got \"${got:0:120}\", the prompt of today has \"${want:0:120}\""
  fi
  # .want, joined, holds every text in order
  flat < "$FX/$n.want" > "$tmp/want.flat"
  : > "$tmp/texts.$n"
  for tx in "${c_texts[@]}"; do printf '%s\n' "$tx" | sed 's/  */ /g' >> "$tmp/texts.$n"; done
  if ! miss=$(awk -f "$tmp/inorder.awk" "$tmp/want.flat" "$tmp/texts.$n"); then
    fail_ "$n: $n.want does not hold the text \"${miss:0:100}\" in order"
  fi
done < "$tmp/cnames"

# --- the from commit F: the texts against the skills at F
base=main
if [ -f "$root/.claude/nightmill.json" ]; then
  . "$here/scripts/lib/json.sh"
  if json_load "$root/.claude/nightmill.json" >/dev/null 2>&1 && json_has git.baseBranch; then
    base=$(json_get git.baseBranch); [ -n "$base" ] || base=main
  fi
fi
F=""
if git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
  F=$(git -C "$root" merge-base HEAD "origin/$base" 2>/dev/null) || F=""
fi
if [ -z "$F" ]; then
  echo "(no merge base with origin/$base: from-check skipped)"
else
  Fs=$(git -C "$root" rev-parse --short "$F")
  md_files=$(git -C "$root" ls-tree -r --name-only "$F" -- $FOLDERS 2>/dev/null | grep '\.md$' || true)
  carries=0
  for p in $md_files; do
    shown=$(git -C "$root" show "$F:$p" 2>/dev/null || true)
    case $shown in *'prompt.sh'*) carries=1; break ;; esac
  done
  if [ "$carries" = 1 ]; then
    echo "(from-check done: the skills at $Fs name the templates)"
  else
    mkdir -p "$tmp/flat"
    : > "$tmp/flat/index"
    flat_of() { # <path> <role or empty>: prints the number of the flat file of that path (and role), made once
      local p=$1 r=$2 num
      num=$(awk -F'\t' -v p="$p" -v r="$r" '$1 == p && $2 == r { print $3; exit }' "$tmp/flat/index")
      if [ -z "$num" ]; then
        num=$(($(wc -l < "$tmp/flat/index") + 1))
        if ! git -C "$root" show "$F:$p" > "$tmp/flat/$num.raw" 2>/dev/null; then
          printf '%s\t%s\t%s\n' "$p" "$r" "gone" >> "$tmp/flat/index"
          echo gone
          return 0
        fi
        if [ -n "$r" ]; then
          bash "$root/tests/shared-step.sh" "$tmp/flat/$num.raw" "$r" 2>/dev/null | flat > "$tmp/flat/$num.txt"
        else
          flat < "$tmp/flat/$num.raw" > "$tmp/flat/$num.txt"
        fi
        printf '%s\t%s\t%s\n' "$p" "$r" "$num" >> "$tmp/flat/index"
      fi
      echo "$num"
    }
    in_file() { # <flat number> <needle>
      NEEDLE=$2 awk 'BEGIN { n = ENVIRON["NEEDLE"] } { if (index($0, n) > 0) found = 1 } END { exit found ? 0 : 1 }' "$tmp/flat/$1.txt"
    }
    while IFS= read -r n; do
      load_case "$n"
      [ -z "$c_bad" ] || continue
      nums=()
      i=0
      for p in "${c_froms[@]}"; do
        num=$(flat_of "$p" "${c_roles[$i]}")
        if [ "$num" = gone ]; then fail_ "$n: $p does not exist at $Fs"; else nums+=("$num"); fi
        i=$((i + 1))
      done
      [ ${#nums[@]} -gt 0 ] || continue
      for tx in "${c_texts[@]}"; do
        ftext=$(printf '%s' "$tx" | sed 's/  */ /g')
        hit=0
        for num in "${nums[@]}"; do in_file "$num" "$ftext" && { hit=1; break; }; done
        if [ "$hit" = 0 ]; then
          for p in "${c_froms[@]}"; do fail_ "$n: the text is not in $p at $Fs: ${ftext:0:80}"; done
        fi
      done
    done < "$tmp/cnames"

    # every ```markdown block of the four folders at F has a case whose text holds the block's first fixed piece
    : > "$tmp/alltexts"
    while IFS= read -r n; do
      load_case "$n"
      for tx in ${c_texts[@]+"${c_texts[@]}"}; do printf '%s\n' "$tx"; done
    done < "$tmp/cnames" | sed 's/  */ /g' | tr '\n' '\001' > "$tmp/alltexts"
    for p in $md_files; do
      git -C "$root" show "$F:$p" | tr -d '\r' | awk -v file="$p" '
        function piece(s,   i, a, b) {
          sub(/^[ \t]+/, "", s)
          a = index(s, "<"); b = index(s, "[[")
          if (a == 0 || (b > 0 && b < a)) a = b
          if (a > 0) s = substr(s, 1, a - 1)
          sub(/[ \t]+$/, "", s)
          return s
        }
        want { print file "\t" fenceline "\t" piece($0); want = 0; next }
        /^[ ]*```markdown[ \t]*$/ { want = 1; fenceline = NR }' >> "$tmp/blocks.tsv"
    done
    if [ -f "$tmp/blocks.tsv" ]; then
      while IFS="$TAB" read -r bfile bline bpiece; do
        [ -n "$bfile" ] || continue
        if [ -z "$bpiece" ]; then continue; fi
        if ! NEEDLE=$bpiece awk 'BEGIN { n = ENVIRON["NEEDLE"] } { if (index($0, n) > 0) found = 1 } END { exit found ? 0 : 1 }' "$tmp/alltexts"; then
          fail_ "$bfile:$bline: the prompt has no template"
        fi
      done < "$tmp/blocks.tsv"
    fi
  fi
fi

# --- the from commit in temporary repositories (decision 14: the templates are proved equal to the blocks before a run depends on them)
if [ "$nested" = 0 ]; then
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_CEILING_DIRECTORIES="$tmp"
  export GIT_AUTHOR_NAME=acme GIT_AUTHOR_EMAIL=dev@acme.example GIT_COMMITTER_NAME=acme GIT_COMMITTER_EMAIL=dev@acme.example
  D_BLOCK='Demo of story #<issue>: the check is <check>.'
  # make_repo <name> <remote yes|no>: a repository with the plugin's scripts, a crafted template demo, one skill that
  # carries its block, the case of demo, and one commit (pushed to a bare origin)
  make_repo() {
    local d="$tmp/r/$1"
    mkdir -p "$d"
    if [ "$2" = yes ]; then
      git init -q --bare -b main "$tmp/r/$1.origin.git"
      git clone -q "$tmp/r/$1.origin.git" "$d" 2>/dev/null
    else
      git init -q -b main "$d"
    fi
    git -C "$d" checkout -q -B main 2>/dev/null
    cp -R "$here/scripts" "$d/scripts"
    mkdir -p "$d/skills/next" "$d/tests/fixtures/prompts" "$d/templates/prompts"
    cp "$here/tests/shared-step.sh" "$d/tests/shared-step.sh"
    printf 'Demo of story #{issue}: the check is {check}.\n' > "$d/templates/prompts/demo.md"
    printf '## Demo\n\nThe prompt:\n\n```markdown\n%s\n```\n' "$D_BLOCK" > "$d/skills/next/SKILL.md"
    printf 'template demo\nfrom skills/next/SKILL.md\ntext Demo of story #\ntext : the check is\nvalue issue 12\nvalue check bash tests/check.sh\n' > "$d/tests/fixtures/prompts/demo.case"
    printf 'Demo of story #12: the check is bash tests/check.sh.\n' > "$d/tests/fixtures/prompts/demo.want"
    git -C "$d" add -A
    git -C "$d" commit -q -m base
    if [ "$2" = yes ]; then git -C "$d" push -q origin main 2>/dev/null; fi
    printf '%s\n' "$d"
  }
  run_in() { # <repo>: sets nested_out and nested_rc
    nested_out=$(bash "$self" --root "$1" 2>&1)
    nested_rc=$?
  }
  expect_pass() { # <label> <repo> <string the output must hold>
    run_in "$2"
    nested_fails=$(grep '^FAIL' <<<"$nested_out" || true)
    if [ "$nested_rc" != 0 ] || [ -n "$nested_fails" ]; then
      fail_ "from commit, $1: expected a pass, got exit $nested_rc: $(printf '%s\n' "$nested_out" | head -n 3 | tr '\n' ' ')"
    elif [ -n "${3:-}" ] && ! grep -qF -- "$3" <<<"$nested_out"; then
      fail_ "from commit, $1: the output lacks \"$3\": $(printf '%s\n' "$nested_out" | head -n 3 | tr '\n' ' ')"
    fi
  }
  expect_fail() { # <label> <repo> <string a FAIL line must hold>
    run_in "$2"
    if [ "$nested_rc" = 0 ] || ! grep -qF -- "$3" <<<"$(grep '^FAIL' <<<"$nested_out")"; then
      fail_ "from commit, $1: expected a FAIL with \"$3\", got exit $nested_rc: $(printf '%s\n' "$nested_out" | head -n 3 | tr '\n' ' ')"
    fi
  }
  want_fails() { # <label> <repo>: with the want changed by one byte the rendering check fails
    sed '1s/$/x/' "$2/tests/fixtures/prompts/demo.want" > "$2/tests/fixtures/prompts/demo.new" && mv "$2/tests/fixtures/prompts/demo.new" "$2/tests/fixtures/prompts/demo.want"
    expect_fail "$1, a want changed by one byte" "$2" "demo: the rendering differs from demo.want"
    git -C "$2" checkout -q -- tests/fixtures/prompts/demo.want
  }

  # a base branch whose skill carries the case's text: a pass
  r1=$(make_repo carries yes)
  expect_pass "a base branch whose skill carries the text" "$r1" "test-prompts-today: ok"
  want_fails "a base branch whose skill carries the text" "$r1"

  # a further commit on the base branch that changes one word of the block, merged into the branch under test
  r2=$(make_repo word yes)
  git -C "$r2" checkout -q -b feat/x
  printf 'x\n' > "$r2/note.txt"; git -C "$r2" add -A; git -C "$r2" commit -q -m "feat commit"
  git -C "$r2" checkout -q main
  sed 's/Demo of story/Demo of bug/' "$r2/skills/next/SKILL.md" > "$r2/skills/next/SKILL.new" && mv "$r2/skills/next/SKILL.new" "$r2/skills/next/SKILL.md"
  git -C "$r2" commit -q -am "base: one word changed"; git -C "$r2" push -q origin main 2>/dev/null
  git -C "$r2" checkout -q feat/x; git -C "$r2" merge -q --no-edit main 2>/dev/null
  expect_fail "a word changed on the base branch" "$r2" "FAIL: demo: the text is not in skills/next/SKILL.md at "
  want_fails "a word changed on the base branch" "$r2"

  # a new block on the base branch
  r3=$(make_repo block yes)
  git -C "$r3" checkout -q -b feat/x
  printf 'x\n' > "$r3/note.txt"; git -C "$r3" add -A; git -C "$r3" commit -q -m "feat commit"
  git -C "$r3" checkout -q main
  printf '\nAnother prompt:\n\n```markdown\nSomething new for <who>.\n```\n' >> "$r3/skills/next/SKILL.md"
  git -C "$r3" commit -q -am "base: a block added"; git -C "$r3" push -q origin main 2>/dev/null
  git -C "$r3" checkout -q feat/x; git -C "$r3" merge -q --no-edit main 2>/dev/null
  expect_fail "a block added on the base branch" "$r3" "FAIL: skills/next/SKILL.md:11: the prompt has no template"
  want_fails "a block added on the base branch" "$r3"

  # a base branch whose skill names prompt.sh: nothing is left to compare with
  r4=$(make_repo names yes)
  printf '## Demo\n\nMake the prompt call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/prompt.sh" --template demo`.\n' > "$r4/skills/next/SKILL.md"
  git -C "$r4" commit -q -am "base: the skill names the command"; git -C "$r4" push -q origin main 2>/dev/null
  expect_pass "a base branch whose skills name prompt.sh" "$r4" "(from-check done: the skills at "
  want_fails "a base branch whose skills name prompt.sh" "$r4"

  # a clone with no origin
  r5=$(make_repo noorigin no)
  expect_pass "a clone with no origin" "$r5" "(no merge base with origin/main: from-check skipped)"
  want_fails "a clone with no origin" "$r5"
fi

if [ "$fails" = 0 ]; then
  echo "test-prompts-today: ok ($ncases cases)"
  exit 0
fi
echo "test-prompts-today: $fails failure(s)"
exit 1
