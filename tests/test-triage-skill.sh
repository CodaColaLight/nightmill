#!/usr/bin/env bash
# Regression for #175: /nightmill:triage comments one recommendation on each Backlog item and changes nothing else
# (spec iteration 105). Only contracts are checked: the frontmatter fields Claude Code reads, the config keys, the
# files, the gh commands with their flags (the one write is a comment; the marker check parses the marker), and the
# commands the text must not hold. Sentences, kind names and the order of the steps are the reviewers' and the manual
# check's (iterations 73 and 76).
set -u
cd "$(dirname "$0")/.." || exit 1
f=skills/triage/SKILL.md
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

# criterion 1: the skill, who starts it, the keys, the forms, the commands, the gate
fm=$(sed -n '2,/^---$/p' "${f}")
case "${fm}" in *"name: triage"*) ;; *) echo "FAIL: ${f} frontmatter lacks name: triage"; fail=1 ;; esac
case "${fm}" in
  *"disable-model-invocation: true"*) ;;
  *) echo "FAIL: ${f} frontmatter lacks disable-model-invocation: true"; fail=1 ;;
esac
need key 'board.statuses.backlog'
need key 'board.statuses.ready'
need key 'labels.epic'
need form '.github/ISSUE_TEMPLATE/story.yml'
need form '.github/ISSUE_TEMPLATE/bug.yml'
need write 'gh issue comment <n> --body-file -'
need search 'gh issue list --state all --search'
need search 'in:title'
need search '--limit 100'
need search '--json number,title,state,stateReason,labels,url'
need read 'gh issue view <n> --json number,title,state,labels,body,url,comments'
need gate 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh" --started'

# criterion 2: no command that changes a status, a label or an issue
for w in 'gh issue edit' 'gh issue close' 'gh issue reopen' 'item-edit' 'item-add' 'item-archive' \
         '--add-label' '--remove-label' 'gh label' 'mutation'; do
  refuse readonly "$w"
done
# every backticked span that begins with gh begins with one of the six allowed forms
bad=$(printf '%s' "${text}" | awk '{
  n = split($0, parts, "`")
  for (i = 2; i <= n; i += 2) {
    s = parts[i]
    if (s !~ /^gh /) continue
    if (s ~ /^gh api user/ || s ~ /^gh project item-list/ || s ~ /^gh api repos\/<owner>\/<repo>\/issues\/<n>\/comments/ ||
        s ~ /^gh issue view/ || s ~ /^gh issue list/ || s ~ /^gh issue comment/) continue
    print s
  }
}')
if [ -n "${bad}" ]; then
  echo "FAIL: ${f} has a gh command outside the allowed forms: ${bad}"; fail=1
fi

# criterion 3: the marker and the command that parses it, and the login it works as
need marker "gh api repos/<owner>/<repo>/issues/<n>/comments --paginate --jq '.[] | select(.user.login == \"<login>\") | select(.body | startswith(\"Triage recommendation: \")) | .id'"
need login 'gh api user --jq .login'
# the marker the check parses is the text the comment body begins with: the first line of the body template, inside
# the heredoc that `gh issue comment` reads, starts with the string the check passes to startswith(...)
marker=$(sed -n 's/.*startswith("\([^"]*\)").*/\1/p' "${f}" | head -n 1)
if [ -z "${marker}" ]; then
  echo "FAIL: ${f} has no startswith(\"...\") marker in the marker check"; fail=1
else
  first=$(awk '
    /gh issue comment <n> --body-file - <<.NIGHTMILL_TRIAGE_EOF./ { seen = 1; next }
    seen && /^```/ { if (inblock) exit; inblock = 1; next }
    seen && inblock { print; exit }' "${f}")
  case "${first}" in
    "${marker}"*) ;;
    *) echo "FAIL: ${f}: the comment body template begins with '${first}', not with the marker '${marker}'"; fail=1 ;;
  esac
fi

[ "${fail}" = 0 ] && echo "ok: /nightmill:triage comments a marked recommendation and holds no command that changes the board"
exit "${fail}"
