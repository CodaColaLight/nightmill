#!/usr/bin/env bash
# Regression for #272: /nightmill:bug files a bug from a short description (spec iteration 103). Only contracts are
# checked: the skill's name, the form it reads, the search command and its flags, the answers the skill compares the
# maintainer's reply with, the create and board commands, the one status it names, and the README and workflow rows.
# What the draft says and the order of the questions are the reviewers' and the manual check's (iterations 73 and 76).
set -u
cd "$(dirname "$0")/.." || exit 1
f=skills/bug/SKILL.md
fail=0
if [ ! -f "${f}" ]; then echo "FAIL: ${f} not found"; exit 1; fi
text=$(tr '\n' ' ' <"${f}")

need() { # need <label> <fixed string>
  case "${text}" in
    *"$2"*) ;;
    *) echo "FAIL: ${f} lacks: $2 ($1)"; fail=1 ;;
  esac
}
refuse() { # refuse <label> <fixed string>
  case "${text}" in
    *"$2"*) echo "FAIL: ${f} holds: $2 ($1)"; fail=1 ;;
  esac
}

# criterion 1: the skill and the form it fills
case "$(sed -n '2,/^---$/p' "${f}")" in
  *"name: bug"*) ;;
  *) echo "FAIL: ${f} frontmatter lacks name: bug"; fail=1 ;;
esac
need form '.github/ISSUE_TEMPLATE/bug.yml'

# criterion 2: the search of /story, all states, no label filter, before the create
need search 'gh issue list --state all --search'
need search 'in:title'
need search '--limit 100'
need search '--json number,title,state,stateReason,labels,url'
cmd=""
case "${text}" in
  *"--state all --search"*)
    before=${text%%--state all --search*}
    after=${text#*--state all --search}
    cmd="${before##*\`}--state all --search${after%%\`*}" ;;
esac
if [ -z "${cmd}" ]; then
  echo "FAIL: ${f} has no backticked command with --state all --search"; fail=1
else
  case "${cmd}" in *--label*) echo "FAIL: the search command filters on a label"; fail=1 ;; esac
  case "${cmd}" in *"--state open"*) echo "FAIL: the search command searches open issues only"; fail=1 ;; esac
fi
need answers '`file anyway`'
need answers '`use #<n>`'
need answers '`do not file`'
s=$(grep -n -m1 -e '--state all --search' "${f}" || true)
c=$(grep -n -m1 -e 'gh issue create' "${f}" || true)
if [ -z "${s}" ] || [ -z "${c}" ]; then
  echo "FAIL: ${f} lacks the search line or the gh issue create line"; fail=1
elif [ "${s%%:*}" -ge "${c%%:*}" ]; then
  echo "FAIL: ${f} searches (line ${s%%:*}) only after gh issue create (line ${c%%:*})"; fail=1
fi

# criterion 3: the acceptance question's answers
need accept '`file`'
need accept '`do not file`'

# criterion 4: labels, board, read back
need create '--label <labels.bug>,<labels.areaPrefix><area>,<labels.priorityPrefix><prio>'
need board 'gh project item-add'
need board 'gh project item-edit'
need board 'board.areaField'
need board 'board.priorityField'
need readback "gh api graphql -f query='query("
rest=${text}
while :; do
  case "${rest}" in
    *"gh issue create"*) ;;
    *) break ;;
  esac
  rest=${rest#*gh issue create}
  seg=${rest%%\`*}
  case "${seg}" in *labels.story*) echo "FAIL: gh issue create names labels.story"; fail=1 ;; esac
  case "${seg}" in *labels.needsSpec*) echo "FAIL: gh issue create names labels.needsSpec"; fail=1 ;; esac
done

# criterion 5: Backlog only; a story is the maintainer's to decide; no GraphQL mutation
need status 'board.statuses.backlog'
refuse status 'board.statuses.ready'
refuse status 'board.statuses.approved'
need story '`file as bug`'
rest=${text}
while :; do
  case "${rest}" in
    *"gh api graphql"*) ;;
    *) break ;;
  esac
  rest=${rest#*gh api graphql}
  seg=${rest%%\`*}
  case "${seg}" in *mutation*) echo "FAIL: a gh api graphql command names a mutation"; fail=1 ;; esac
done

# criterion 6: the README row and the workflow skill's Backlog row
if ! grep -q -e '^| `/nightmill:bug' README.md; then
  echo "FAIL: README.md has no table row beginning | \`/nightmill:bug"; fail=1
fi
b=$(grep -m1 -e '^| Backlog |' skills/workflow/SKILL.md || true)
case "${b}" in
  *"/nightmill:bug"*) ;;
  *) echo "FAIL: the Backlog row of skills/workflow/SKILL.md lacks /nightmill:bug"; fail=1 ;;
esac

[ "${fail}" = 0 ] && echo "ok: /nightmill:bug files a bug from the form, searches first and sets only Backlog"
exit "${fail}"
