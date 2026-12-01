#!/usr/bin/env bash
# scripts/release.sh - cut a release of this repository in two steps. main only takes pull requests, so a
# release is prepared as a pull request and tagged after it has merged.
#
#   scripts/release.sh --version X.Y.Z             prepare: branch release/vX.Y.Z with one commit that bumps
#                                                  .claude-plugin/plugin.json, cuts CHANGELOG.md and updates
#                                                  the README's "Version" line; push it and open the pull request
#   scripts/release.sh --version X.Y.Z --publish   after the merge: tag the release commit vX.Y.Z, push the tag
#                                                  and create the GitHub Release from the changelog section;
#                                                  each step that is already done is skipped, so a run that
#                                                  failed half way is finished by running it again
#   --dry-run     print what would happen, change and push nothing (no fetch: origin/main as last fetched;
#                 gh must be logged in when the real run would need it). When the real run would push (prepare
#                 without --no-pr, every publish), the line before the last says whether the gh account may push
#                 to the GitHub repository of origin's push URL (its viewerPermission, read with one gh api graphql
#                 query; iteration 90): 'push: the gh account <login> may push to <o>/<r> (<PERMISSION>); not
#                 checked: ...', 'push: the gh account <login> may not push to <o>/<r> (<PERMISSION>)' or 'push:
#                 cannot tell whether this account may push to origin (<reason>)'. The exit code stays 0.
#   --no-pr       prepare without pushing or opening the pull request (the branch stays local)
#   --no-release  publish without creating the GitHub Release (the tag is still pushed)
#   -h | --help   print the usage lines on standard output and exit 0
#
# Exit codes: 0 done, 1 refused (one line "refused: <reason>" on stderr), 2 usage error, a missing tool or an
# unexpected error. Needs git, and gh unless --no-pr or --no-release say otherwise. No jq. The repository is
# the one this script lives in.
# Every gh call goes through scripts/lib/gh.sh (iteration 90) with a limit of 60 s (release.sh reads no config, so
# github.ghTimeoutSeconds does not apply): a call that has not answered by then is stopped with 'no answer from gh
# <command> within 60 s (github.ghTimeoutSeconds)'. A timed-out gh auth status or gh release view refuses with that
# line; a timed-out gh release create or gh pr create fails as any failed step (exit 2, a prepare is rolled back).
set -euo pipefail
usage_text='usage: scripts/release.sh --version X.Y.Z [--dry-run] [--no-pr]
       scripts/release.sh --version X.Y.Z --publish [--dry-run] [--no-release]'
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done
unset CDPATH
export GH_PROMPT_DISABLED=1
# shellcheck source=scripts/lib/gh.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/gh.sh"
gh_timeout_set ""

usage() {
  echo "$usage_text" >&2
  exit 2
}

version=""; publish=0; dry=0; nopr=0; norel=0
while [ $# -gt 0 ]; do
  case "$1" in
    --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
    --publish) publish=1; shift ;;
    --dry-run) dry=1; shift ;;
    --no-pr) nopr=1; shift ;;
    --no-release) norel=1; shift ;;
    *) echo "unknown option: $1" >&2; usage ;;
  esac
done
[ -n "$version" ] || usage

# expected=1 marks an exit the script chose (refused, usage, missing tool); any other non-zero exit is an
# unexpected error: on_exit removes the temporary files, rolls back a prepare that has started and exits 2.
expected=0; phase=""; tmpfiles=()
# the names newtmp sets with printf -v, assigned here so shellcheck sees them (SC2154)
tmpc=""; notes=""; tmpf=""; body=""; gherr=""
refuse() { echo "refused: $*" >&2; expected=1; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "missing tool: $1" >&2; expected=1; exit 2; }; }
rollback() {
  git reset -q --hard HEAD >/dev/null 2>&1 || true
  git switch -q main >/dev/null 2>&1 || true
  git branch -D "$rbranch" >/dev/null 2>&1 || true
  if [ "$phase" = pushed ]; then git push -q origin --delete "$rbranch" >/dev/null 2>&1 || true; fi
}
on_exit() {
  local rc=$?
  [ ${#tmpfiles[@]} = 0 ] || rm -f "${tmpfiles[@]}"
  [ "$rc" != 0 ] || return 0
  [ -z "$phase" ] || rollback
  if [ "$expected" = 0 ]; then
    echo "error: a step failed (exit code $rc)${phase:+; release/v$version was rolled back}" >&2
    exit 2
  fi
}
trap on_exit EXIT
# newtmp VAR: a new temporary file in VAR, removed by on_exit
newtmp() { local f; f=$(mktemp "${TMPDIR:-/tmp}/nightmill-release.XXXXXX"); tmpfiles+=("$f"); printf -v "$1" '%s' "$f"; }

[[ $version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] \
  || refuse "version must be X.Y.Z with digits only and no leading zeros, got '$version'"
need git
ghneeded=1
if [ "$publish" = 1 ]; then [ "$norel" = 0 ] || ghneeded=0; else [ "$nopr" = 0 ] || ghneeded=0; fi
if [ "$ghneeded" = 1 ]; then
  need gh
  if [ "$dry" = 1 ]; then
    newtmp gherr; grc=0
    gh_call auth status > /dev/null 2> "$gherr" || grc=$?
    [ "$grc" != 124 ] || refuse "$(tail -n 1 "$gherr" | tr -d '\r')"
    [ "$grc" = 0 ] || refuse "gh is not logged in (gh auth login)"
  fi
fi

root=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
git rev-parse --git-dir >/dev/null 2>&1 || refuse "$root is not a git repository"

PJ=.claude-plugin/plugin.json
tag="v$version"
rbranch="release/v$version"

# --- helpers ---------------------------------------------------------------------------------------------

# gshow: git show with Git Bash's path conversion off. Without it "origin/main:.claude-plugin/plugin.json" is
# taken for a list of Windows paths.
gshow() { MSYS_NO_PATHCONV=1 git show "$@"; }

# json_version: reads plugin.json on stdin, prints its version when there is exactly one version line.
json_version() {
  local l n
  l=$(grep -E '^[[:space:]]*"version":[[:space:]]*"[0-9]+\.[0-9]+\.[0-9]+"[[:space:]]*,?[[:space:]]*$' || true)
  [ -n "$l" ] || return 1
  n=$(printf '%s\n' "$l" | wc -l | tr -d ' ')
  [ "$n" = 1 ] || return 1
  printf '%s\n' "$l" | sed -E 's/.*"([0-9]+\.[0-9]+\.[0-9]+)".*/\1/'
}

# gt A B: true when version A is greater than version B (number by number)
gt() {
  local IFS=.
  local -a a b
  read -r -a a <<<"$1"
  read -r -a b <<<"$2"
  local i
  for i in 0 1 2; do
    [ $((10#${a[i]})) -gt $((10#${b[i]})) ] && return 0
    [ $((10#${a[i]})) -lt $((10#${b[i]})) ] && return 1
  done
  return 1
}

# unreleased_state FILE: ok, empty (nothing under the heading) or missing (no heading)
unreleased_state() {
  awk '
    /^## Unreleased[[:space:]]*$/ { found = 1; inside = 1; next }
    inside && /^## / { exit }
    inside && /[^[:space:]]/ { content = 1 }
    END { if (!found) print "missing"; else if (!content) print "empty"; else print "ok" }' "$1"
}

# section VERSION FILE: the body of the changelog section for VERSION, without leading or trailing blank lines
section() {
  awk -v v="$1" '
    /^## / { if (p) exit; if (index($0, "## " v " (") == 1) { p = 1; next } }
    p { lines[++n] = $0 }
    END {
      s = 1; while (s <= n && lines[s] ~ /^[[:space:]]*$/) s++
      e = n; while (e >= s && lines[e] ~ /^[[:space:]]*$/) e--
      for (i = s; i <= e; i++) print lines[i]
    }' "$2"
}

tag_exists() {
  git rev-parse -q --verify "refs/tags/$tag" >/dev/null 2>&1 && return 0
  [ -n "$(git ls-remote --tags origin "refs/tags/$tag" 2>/dev/null)" ]
}

# remote_tag_commit: sets rtag to the commit the tag points at on origin (peeled), empty when origin has no
# such tag. It sets a variable rather than printing: a refuse inside $(...) would only leave the subshell.
remote_tag_commit() {
  local l
  l=$(git ls-remote --tags origin "refs/tags/$tag" "refs/tags/$tag^{}") || refuse "cannot list the tags on origin"
  rtag=$(printf '%s\n' "$l" | awk -v r="refs/tags/$tag^{}" '$2 == r { print $1 }')
  [ -n "$rtag" ] || rtag=$(printf '%s\n' "$l" | awk -v r="refs/tags/$tag" '$2 == r { print $1 }')
}

# push_line: the dry run's line on whether the gh account may push to the repository origin pushes to (decision 8
# of iteration 90). Information only: it never refuses, and it reads the JSON answer with grep and sed (no jq).
push_line() {
  local url repo o r err out prc first login perm
  url=$(git remote get-url --push origin 2>/dev/null || true)
  repo=""
  case "$url" in
    https://github.com/*) repo=${url#https://github.com/} ;;
    git@github.com:*) repo=${url#git@github.com:} ;;
    ssh://git@github.com/*) repo=${url#ssh://git@github.com/} ;;
  esac
  repo=${repo%.git}
  if ! [[ $repo =~ ^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)$ ]]; then
    echo "push: cannot tell whether this account may push to origin (origin is not a GitHub repository)"; return 0
  fi
  o=${BASH_REMATCH[1]}; r=${BASH_REMATCH[2]}
  if ! command -v gh >/dev/null 2>&1; then
    echo "push: cannot tell whether this account may push to origin (gh is not installed)"; return 0
  fi
  newtmp err; newtmp out
  if [ "$ghneeded" = 0 ]; then
    prc=0; gh_call auth status > /dev/null 2> "$err" || prc=$?
    if [ "$prc" = 124 ]; then
      echo "push: cannot tell whether this account may push to origin ($(tail -n 1 "$err" | tr -d '\r'))"; return 0
    elif [ "$prc" != 0 ]; then
      echo "push: cannot tell whether this account may push to origin (gh is not logged in)"; return 0
    fi
  fi
  prc=0
  # shellcheck disable=SC2016  # $o and $r are GraphQL variables, not shell ones
  gh_call api graphql -f query='query($o: String!, $r: String!) { viewer { login } repository(owner: $o, name: $r) { viewerPermission } }' \
    -f o="$o" -f r="$r" > "$out" 2> "$err" || prc=$?
  if [ "$prc" = 124 ]; then
    echo "push: cannot tell whether this account may push to origin ($(tail -n 1 "$err" | tr -d '\r'))"; return 0
  elif [ "$prc" != 0 ]; then
    first=$(head -n 1 "$err" | tr -d '\r')
    echo "push: cannot tell whether this account may push to origin (gh api graphql failed: ${first:-exit code $prc})"; return 0
  fi
  login=$(tr -d '\r\n' < "$out" | grep -oE '"login"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n 1 | sed -E 's/.*"([^"]*)"$/\1/' || true)
  perm=$(tr -d '\r\n' < "$out" | grep -oE '"viewerPermission"[[:space:]]*:[[:space:]]*"[A-Z]+"' | head -n 1 | sed -E 's/.*"([A-Z]+)"$/\1/' || true)
  case "$perm" in
    ADMIN|MAINTAIN|WRITE)
      echo "push: the gh account $login may push to $o/$r ($perm); not checked: the credentials git uses for origin, and the repository's rulesets" ;;
    TRIAGE|READ)
      echo "push: the gh account $login may not push to $o/$r ($perm)" ;;
    *) echo "push: cannot tell whether this account may push to origin (gh gave no permission)" ;;
  esac
}

# --- checks both modes make --------------------------------------------------------------------------------

[ -z "$(git status --porcelain)" ] || refuse "working tree has uncommitted changes"
[ "$dry" = 1 ] || git fetch -q --no-tags origin main || refuse "cannot fetch origin"

# --- publish ---------------------------------------------------------------------------------------------

if [ "$publish" = 1 ]; then
  ohold=$(gshow "origin/main:$PJ" 2>/dev/null | json_version || true)
  [ "$ohold" = "$version" ] || refuse "origin/main does not hold version $version in $PJ (is the release pull request merged?)"
  gshow origin/main:CHANGELOG.md | awk -v v="$version" 'index($0, "## " v " (") == 1 { f = 1 } END { exit !f }' \
    || refuse "CHANGELOG.md on origin/main has no heading for $version"
  gshow origin/main:README.md | awk -v v="$version" 'index($0, "Version " v ".") == 1 { f = 1 } END { exit !f }' \
    || refuse "README.md on origin/main has no 'Version $version.' line"

  # the oldest commit on origin/main's first-parent history that holds this version: the merge of the
  # release pull request, not whatever main has become since
  cand=""
  for c in $(git rev-list --first-parent origin/main); do
    v=$(gshow "$c:$PJ" 2>/dev/null | json_version || true)
    if [ "$v" = "$version" ]; then cand=$c; else break; fi
  done
  [ -n "$cand" ] || refuse "no commit on origin/main holds version $version"

  # every step is skipped when it is already done, so a run that failed half way can be run again; only a
  # tag at another commit is refused
  ltag=$(git rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null || true)
  rtag=""; remote_tag_commit
  [ -z "$ltag" ] || [ "$ltag" = "$cand" ] || refuse "tag $tag already exists at another commit ($(git rev-parse --short "$ltag"), not $(git rev-parse --short "$cand"))"
  [ -z "$rtag" ] || [ "$rtag" = "$cand" ] || refuse "tag $tag already exists on origin at another commit (${rtag:0:7}, not $(git rev-parse --short "$cand"))"

  if [ "$dry" = 1 ]; then
    push_line
    echo "would tag $(git log -1 --format='%h %s' "$cand") as $tag, push the tag and create the GitHub Release (steps already done are skipped)"
    exit 0
  fi
  if [ -z "$ltag" ] && [ -z "$rtag" ]; then
    git tag -a "$tag" -m "nightmill $version" "$cand"
  fi
  if [ -z "$rtag" ]; then
    git push -q origin "refs/tags/$tag"
    echo "tagged $tag at $(git rev-parse --short "$cand")"
  else
    echo "tag $tag is already on origin at $(git rev-parse --short "$cand")"
  fi
  vrc=1
  if [ "$norel" = 0 ]; then
    newtmp gherr; vrc=0
    gh_call release view "$tag" > /dev/null 2> "$gherr" || vrc=$?
    [ "$vrc" != 124 ] || refuse "$(tail -n 1 "$gherr" | tr -d '\r')"
  fi
  if [ "$norel" = 0 ] && [ "$vrc" = 0 ]; then
    echo "the GitHub Release $tag already exists"
  elif [ "$norel" = 0 ]; then
    newtmp tmpc; newtmp notes
    gshow origin/main:CHANGELOG.md > "$tmpc"
    section "$version" "$tmpc" > "$notes"
    gh_call release create "$tag" --title "nightmill $version" --notes-file "$notes" --verify-tag --latest
  fi
  exit 0
fi

# --- prepare ---------------------------------------------------------------------------------------------

branch=$(git branch --show-current)
[ "$branch" = main ] || refuse "not on main (on '${branch:-a detached HEAD}')"
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || refuse "main is not equal to origin/main (pull or push first)"

cur=$(json_version < "$PJ" || true)
[ -n "$cur" ] || refuse "$PJ does not have exactly one version line"
gt "$version" "$cur" || refuse "version $version is not greater than the current $cur"

state=$(unreleased_state CHANGELOG.md)
[ "$state" != missing ] || refuse "CHANGELOG.md has no '## Unreleased' heading"
[ "$state" != empty ] || refuse "the Unreleased section of CHANGELOG.md is empty"
n_readme=$(grep -cE '^Version [0-9]+\.[0-9]+\.[0-9]+\.' README.md || true)
[ "$n_readme" = 1 ] || refuse "README.md does not have exactly one line starting with 'Version X.Y.Z.'"

tag_exists && refuse "tag $tag already exists"
if git show-ref --verify -q "refs/heads/$rbranch" || [ -n "$(git ls-remote --heads origin "$rbranch" 2>/dev/null)" ]; then
  refuse "branch $rbranch already exists"
fi

date=$(date -u +%F)
echo "release $cur -> $version ($date)"
echo "  $PJ: version $cur -> $version"
echo "  CHANGELOG.md: the Unreleased entries move under '## $version ($date)'"
echo "  README.md: 'Version $cur.' -> 'Version $version.'"
echo "  branch $rbranch, one commit 'Release $version', pull request 'Release $version'"
if [ "$dry" = 1 ]; then
  [ "$nopr" = 1 ] || push_line
  echo "(dry run: nothing was changed)"
  exit 0
fi

newtmp tmpf
git switch -q -c "$rbranch"
phase=branch

sed -E "s/^([[:space:]]*\"version\":[[:space:]]*\")[0-9]+\.[0-9]+\.[0-9]+(\")/\1$version\2/" "$PJ" > "$tmpf"
cat "$tmpf" > "$PJ"
# The line ends (iteration 57, #329): every line ends with CRLF when the file holds a CRLF, else
# with LF, the two new lines included; the file ends with a line end exactly when it did before. BINMODE=3 keeps
# gawk on Windows from dropping the CR on input (other awks ignore it).
lastnl=1; if [ -s CHANGELOG.md ] && [ -n "$(tail -c 1 CHANGELOG.md)" ]; then lastnl=0; fi
LC_ALL=C awk -v BINMODE=3 -v v="$version" -v d="$date" -v lastnl="$lastnl" '
  { n++; line[n] = $0 }
  END {
    crlf = 0
    for (i = 1; i <= n; i++) if ((i < n || lastnl) && line[i] ~ /\r$/) crlf = 1
    eol = crlf ? "\r\n" : "\n"
    m = 0
    for (i = 1; i <= n; i++) {
      s = line[i]; if (i < n || lastnl) sub(/\r$/, "", s)
      out[++m] = s
      if (s ~ /^## Unreleased[[:space:]]*$/ && !done) { out[++m] = ""; out[++m] = "## " v " (" d ")"; done = 1 }
    }
    for (i = 1; i <= m; i++) printf "%s%s", out[i], ((i < m || lastnl) ? eol : "")
  }' CHANGELOG.md > "$tmpf"
cat "$tmpf" > CHANGELOG.md
sed -E "s/^Version [0-9]+\.[0-9]+\.[0-9]+\./Version $version./" README.md > "$tmpf"
cat "$tmpf" > README.md

git add "$PJ" CHANGELOG.md README.md
git commit -q -m "Release $version"

if [ "$nopr" = 1 ]; then
  git switch -q main
  phase=""
  echo "prepared branch $rbranch (not pushed: --no-pr)"
  exit 0
fi

newtmp body
{
  section "$version" CHANGELOG.md
  echo
  echo "After this merges, run \`scripts/release.sh --version $version --publish\` to tag it and create the GitHub Release."
} > "$body"
git push -q -u origin "$rbranch"
phase=pushed
gh_call pr create --base main --head "$rbranch" --title "Release $version" --body-file "$body"
phase=""
git switch -q main
