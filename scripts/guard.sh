#!/usr/bin/env bash
# scripts/guard.sh - the PreToolUse guard hook (bash; iteration 47, #110). hooks/hooks.json runs it before every Bash
# and PowerShell tool call. It refuses, with exit code 2 and one line on stderr, what the workflow skill's hard rules
# forbid and a deny rule cannot recognise:
#   - a board status edit to Ready or Approved (gh project item-edit with that option id, or the GraphQL mutation
#     updateProjectV2ItemFieldValue naming it); the option ids are read at run time with gh project field-list,
#     only for a command that edits a status, and a status edit is refused when they cannot be read
#   - every merge that is not gh pr merge ... --auto, gh pr merge with --admin, and a merge through gh api
#   - (iteration 102, #167) an auto-merge (gh pr merge ... --auto) of a pull request whose body carries a verdict line
#     that is not full: a line beginning Verdict: other than Verdict: reproduced yes, fixed verified, or a line
#     beginning Criteria met: whose two numbers differ or that names criteria not met; the body is read with
#     gh pr view, and an auto-merge whose body cannot be read is refused; a body with neither line is let through
#   - a force push and a push to git.baseBranch in every git form, git -C <slot path> push included
#   - (iteration 50, #253) a remote branch delete (git push --delete, -d, --prune, --mirror or an empty source :<ref>),
#     a forced local branch delete (git branch -D, or --delete with --force), and a GraphQL mutation (gh api graphql)
#     with a top-level field outside the six the skills need, or a query sent from a file (--input, query=@<file>)
#   - (iteration 85, #254) the same commands wrapped in sh -c, bash -c, zsh -c, dash -c or eval, whose command string
#     is judged as a command of its own; a command whose program is a variable or a substitution ($G, "$G", $(...),
#     `...`) when the whole command names gh, git or a word of a merge, a push, a delete or a status edit; and a
#     command with more than 64 nested commands
# Everything else: exit 0 and no output, so the normal permission flow decides. Off (exit 0) where the project has no
# .claude/nightmill.json (checked before the event is read), and for another tool or an empty command.
# The command is split into segments at && || ; | & and newlines outside quotes and each segment into words; a
# command substitution $(...) or `...` is judged as a command of its own. The body of a here-document (<<DELIM)
# keeps that reading only: no wrapper, no unreadable program and no nesting limit there. No other shell parsing.
# A failure of the guard itself (the event cannot be read, the rules do not run to the end, an unplanned exit,
# caught by the EXIT trap) refuses a command that runs gh, git or a shell, read by a rough reading in bash alone,
# and lets every other command through. The event is read from a temporary file (mawk 1.3.4 crashed on /dev/stdin).
# guard.sh --self-test runs the guard on two events and prints guard: works, guard: fails closed: <reason> or
# guard: does not work: <what happened>. The rules are in docs/specs/iteration-47-enforce-hard-rules.md
# (decision 5), docs/specs/iteration-50-refuse-other-deletes.md (decisions 3 to 5) and
# docs/specs/iteration-85-guard-hidden-commands.md.
#   CLAUDE_PROJECT_DIR   the project root (set by Claude Code); the current directory when unset
#   CLAUDE_PLUGIN_ROOT   the plugin folder (set by Claude Code); read only to recognise /init's self-test call
# Needs bash and awk, no jq (lib/json.sh reads the event and the config); gh only for a status edit and an auto-merge,
# at most one call per command, so the guard ends within the hook's 30-second timeout. A command that would need a
# second call (two auto-merges, or an auto-merge and a status edit) is refused before it. The gh call goes through scripts/lib/gh.sh with the limit github.ghTimeoutSeconds, capped at 20 s so the guard ends
# well within the hook's 30-second timeout (iteration 90); a call that times out refuses the status edit (or the
# auto-merge) with the line 'no answer from gh project field-list within <N> s (github.ghTimeoutSeconds)' (or
# gh pr view) as the reason. A bad value gives no note.
set -uo pipefail

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$here/lib/json.sh"
. "$here/lib/gh.sh"

planned=0; ev=""; ev_read=0; evf=""; cmd=""; cmd_ok=0; tool=""; btool=""; bcmd=""; jd=""
F1="the event could not be read"

# done_ <code>: a planned exit
done_() { planned=1; exit "$1"; }
refuse() { printf '%s\n' "$1" >&3; done_ 2; }

# jdecode <JSON string body>: the text with \" \\ \/ \n \r \t decoded, into jd
jdecode() {
  local s=$1 bs='\'
  s=${s//"$bs$bs"/$'\001'}
  s=${s//"$bs\""/"\""}
  s=${s//"$bs/"/"/"}
  s=${s//"${bs}n"/$'\n'}
  s=${s//"${bs}r"/$'\r'}
  s=${s//"${bs}t"/$'\t'}
  s=${s//$'\001'/"$bs"}
  jd=$s
}

# bash_only: the tool name and the command of the event text, read with bash regular expressions, into btool and
# bcmd; returns 1 when no Bash or PowerShell tool name or no command is found
bash_only() {
  local re
  btool=""; bcmd=""
  re='"tool_name"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  [[ $ev =~ $re ]] || return 1
  jdecode "${BASH_REMATCH[1]}"; btool=$jd
  case "$btool" in Bash|PowerShell) ;; *) return 1 ;; esac
  re='"command"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  [[ $ev =~ $re ]] || return 1
  jdecode "${BASH_REMATCH[1]}"; bcmd=$jd
  [ -n "$bcmd" ]
}

# is_self_test <command>: the command is exactly bash "<this guard>" --self-test (iteration 85, decision 4 step 2)
is_self_test() {
  local s=$1 w="" q="" ch i p dir
  local -a words=()
  s=${s#"${s%%[![:blank:]]*}"}; s=${s%"${s##*[![:blank:]]}"}
  case "$s" in bash[[:blank:]]*--self-test) ;; *) return 1 ;; esac
  for ((i = 0; i < ${#s}; i++)); do
    ch=${s:i:1}
    if [ -n "$q" ]; then w+=$ch; [ "$ch" = "$q" ] && q=""; continue; fi
    case "$ch" in
      \"|\') q=$ch; w+=$ch ;;
      ' '|$'\t') [ -z "$w" ] || words+=("$w"); w="" ;;
      *) w+=$ch ;;
    esac
  done
  [ -z "$w" ] || words+=("$w")
  [ "${#words[@]}" = 3 ] && [ "${words[0]}" = bash ] && [ "${words[2]}" = --self-test ] || return 1
  p=${words[1]}; p=${p//\"/}; p=${p//\'/}
  if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then
    case "$p" in
      '${CLAUDE_PLUGIN_ROOT}'*) p=$CLAUDE_PLUGIN_ROOT${p#'${CLAUDE_PLUGIN_ROOT}'} ;;
      '$CLAUDE_PLUGIN_ROOT'*) p=$CLAUDE_PLUGIN_ROOT${p#'$CLAUDE_PLUGIN_ROOT'} ;;
    esac
  fi
  case "$p" in [A-Za-z]:[\\/]*) p=${p//\\//} ;; esac
  for ch in '$' '`' '\' ';' '&' '|' '<' '>' '(' ')' '{' '}' '*' '?' '[' '~' $'\n' $'\r'; do
    case "$p" in *"$ch"*) return 1 ;; esac
  done
  [ "${p##*/}" = guard.sh ] || return 1
  case "$p" in */*) dir=${p%/*} ;; *) return 1 ;; esac
  [ -n "$dir" ] || dir=/
  dir=$(CDPATH='' cd -- "$dir" 2> /dev/null && pwd) || return 1
  [ "$dir" = "$here" ]
}

# rough_hit <command>: a first word of the rough reading is gh, git, a shell or eval
rough_hit() {
  local s=$1 line w ch nl=$'\n'
  for ch in ';' '&' '|' '(' ')' '{' '}' '`' $'\r'; do s=${s//"$ch"/$nl}; done
  while :; do
    line=${s%%"$nl"*}
    line=${line#"${line%%[![:blank:]]*}"}
    while [[ $line =~ ^[A-Za-z_][A-Za-z0-9_]*=[^[:blank:]]*[[:blank:]]* ]]; do line=${line:${#BASH_REMATCH[0]}}; done
    w=${line%%[[:blank:]]*}
    w=${w//\"/}; w=${w//\'/}; w=${w//\\/}
    w=${w%.exe}; w=${w##*/}
    case "$w" in gh|git|sh|bash|zsh|dash|eval) return 0 ;; esac
    case "$s" in *"$nl"*) s=${s#*"$nl"} ;; *) break ;; esac
  done
  return 1
}

# fail_closed <reason>: the guard failed; refuse a command that runs gh, git or a shell, let the rest through
fail_closed() {
  local c
  planned=1
  if [ "$cmd_ok" = 1 ]; then
    c=$cmd
  else
    if [ "$ev_read" != 1 ]; then IFS= read -r -d '' ev || :; ev_read=1; fi
    bash_only || exit 0
    c=$bcmd
  fi
  is_self_test "$c" && exit 0
  rough_hit "$c" || exit 0
  printf '%s\n' "nightmill guard: refused: the guard failed ($1), so a command that runs gh, git or a shell is not let through. Report it; never run it another way." >&3
  exit 2
}

on_exit() {
  local rc=$?
  [ -z "$evf" ] || rm -f "$evf" "$evf.gh"
  [ "$planned" = 1 ] && return
  fail_closed "it stopped with exit $rc"
}

# self_test: run this guard on a merge without --auto and on git status in a temporary project
self_test() {
  local d me rc1 rc2 e1 e2 o2 reason
  me="$here/${BASH_SOURCE[0]##*/}"
  d=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-guard-test.XXXXXX" 2> /dev/null) && [ -d "$d" ] \
    || { echo "guard: does not work: no temporary folder"; exit 1; }
  if ! { mkdir -p "$d/.claude" && printf '%s\n' '{"github":{"owner":"o","projectNumber":1}}' > "$d/.claude/nightmill.json"; } 2> /dev/null; then
    rm -rf "$d"; echo "guard: does not work: no temporary folder"; exit 1
  fi
  CLAUDE_PROJECT_DIR=$d bash "$me" <<< '{"tool_name":"Bash","tool_input":{"command":"gh pr merge 1 --squash"}}' > /dev/null 2> "$d/e1"
  rc1=$?
  CLAUDE_PROJECT_DIR=$d bash "$me" <<< '{"tool_name":"Bash","tool_input":{"command":"git status"}}' > "$d/o2" 2> "$d/e2"
  rc2=$?
  e1=$(< "$d/e1"); e2=$(< "$d/e2"); o2=$(< "$d/o2")
  rm -rf "$d"
  if [ "$rc1" = 2 ]; then
    case "${e1%%$'\n'*}" in "nightmill guard: refused: a merge without --auto."*)
      if [ "$rc2" = 0 ] && [ -z "$e2$o2" ]; then echo "guard: works"; exit 0; fi
      echo "guard: does not work: exit $rc2 for git status"; exit 1 ;;
    esac
    case "$e1" in *"nightmill guard: refused: the guard failed ("*)
      reason=${e1#*"nightmill guard: refused: the guard failed ("}; reason=${reason%%"), so a command"*}
      echo "guard: fails closed: $reason"; exit 1 ;;
    esac
  fi
  echo "guard: does not work: exit $rc1 for gh pr merge 1 --squash"; exit 1
}

if [ "$#" = 1 ] && [ "$1" = --self-test ]; then self_test; fi

root=${CLAUDE_PROJECT_DIR:-$PWD}
cfg="$root/.claude/nightmill.json"
[ -f "$cfg" ] || exit 0

# from here on stderr is quiet (bash's own error line of an unplanned stop included); a refusal goes to fd 3
exec 3>&2 2> /dev/null
trap on_exit EXIT
IFS= read -r -d '' ev || :
ev_read=1
evf=$(mktemp "${TMPDIR:-/tmp}/nightmill-guard.XXXXXX" 2> /dev/null) || { evf=""; fail_closed "$F1"; }
printf '%s' "$ev" 2> /dev/null > "$evf" || fail_closed "$F1"
json_load "$evf" 2> /dev/null || fail_closed "$F1"
tool=$(json_get tool_name)
cmd=$(json_get tool_input.command)
case "$tool" in
  Bash|PowerShell) if [ -z "$cmd" ]; then bash_only && fail_closed "$F1"; done_ 0; fi ;;
  "") bash_only && fail_closed "$F1"; done_ 0 ;;
  *) done_ 0 ;;
esac
cmd_ok=1

# json_get (lib/json.sh) reads JSON_FLAT; json_load empties it on failure, so a config that is not valid JSON
# gives the defaults below, not the event.
json_load "$cfg" 2>/dev/null || :
gh_timeout_set "$(json_get github.ghTimeoutSeconds)" 20 2> /dev/null
owner=$(json_get github.owner)
number=$(json_get github.projectNumber)
repo=$(json_get github.repo)
field=$(json_get board.statusField Status)
ready=$(json_text board.statuses.ready Ready)
approved=$(json_text board.statuses.approved Approved)
base=$(json_get git.baseBranch main)
[ -n "$base" ] || base=main

# The verdicts, one line per judged segment, in order: R<TAB><kind> (refused), I<TAB><option id> (an item-edit),
# Q<TAB><segment text> (a GraphQL status edit), M<TAB><field> (a GraphQL mutation not on the allow list),
# P<TAB><selector><TAB><repo> (an auto-merge whose body is read; either may be empty), and E<TAB>end as the last line.
# Tabs and newlines inside a word or text become spaces.
verdicts=$(G_CMD=$cmd G_PS=$([ "$tool" = PowerShell ] && echo 1 || echo 0) G_BASE=$base LC_ALL=C awk '
function clean(x) { gsub(/[\t\n\r]/, " ", x); return x }
function ends(w, suf) { return length(w) >= length(suf) && substr(w, length(w) - length(suf) + 1) == suf }
function word_end() { if (inword) { nw++; W[nw] = cur }; cur = ""; inword = 0 }
function seg_end() { word_end(); if (nw > 0) judge(); nw = 0; segtext = ""; segpos = 0 }
function enqueue(t, e, b) { nq++; QUEUE[nq] = t; QESC[nq] = e; QBODY[nq] = b }
# take_bodies: the here-document bodies of the operators PD[1..np] (PS[k]: <<-), from the line after position i;
# marks their characters in INB and returns the position of the last character of the last delimiter line
function take_bodies(s, i, n,   k, p, le, line) {
  p = i + 1
  for (k = 1; k <= np; k++) {
    while (p <= n) {
      le = index(substr(s, p), "\n"); le = (le == 0) ? n + 1 : p + le - 1
      line = substr(s, p, le - p)
      if (PS[k]) sub(/^\t+/, "", line)
      if (line == PD[k]) { p = le + 1; break }
      for (; p <= le && p <= n; p++) INB[p] = 1
    }
  }
  np = 0
  return p - 1
}
# find_bodies: the here-document bodies of s (iteration 85, H1 to H6), marked in INB by position
function find_bodies(s, esc,   n, i, c, d, q, pd, bd, sd, j, e, dl, raw, dq, strip) {
  split("", INB); n = length(s); q = ""; pd = 0; bd = 0; sd = 0; np = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1); d = substr(s, i + 1, 1)
    if (q == "\047") { if (c == "\047") q = ""; continue }
    if (c == esc) { i++; continue }
    if ((c == "$" && d == "(") || (c == "`" && esc != "`")) { i = (c == "`") ? sub_close(s, i + 1, n, "`") : sub_close(s, i + 2, n, ")"); continue }
    if (q == "\"") { if (c == "\"") q = ""; continue }
    if (c == "\047" || c == "\"") { q = c; continue }
    if (c == "\n") { if (np > 0) i = take_bodies(s, i, n); continue }
    if (c == "#" && (i == 1 || index(" \t;&|()\n", substr(s, i - 1, 1)))) {
      while (i < n && substr(s, i + 1, 1) != "\n") i++
      continue
    }
    if (c == "(") { pd++; continue }
    if (c == ")") { pd--; continue }
    if (c == "{") { bd++; continue }
    if (c == "}") { bd--; continue }
    if (c == "$" && d == "[") { sd++; i++; continue }
    if (c == "]" && sd > 0) { sd--; continue }
    if (c != "<" || d != "<") continue
    if (substr(s, i + 2, 1) == "<") { i += 2; continue }
    j = i + 2; strip = 0
    if (substr(s, j, 1) == "-") { strip = 1; j++ }
    if (pd != 0 || bd != 0 || sd != 0) { i = j - 1; continue }
    while (j <= n && (substr(s, j, 1) == " " || substr(s, j, 1) == "\t")) j++
    dl = ""; raw = ""; dq = ""
    for (; j <= n; j++) {
      e = substr(s, j, 1)
      if (dq == "\047") { raw = raw e; if (e == "\047") dq = ""; else dl = dl e; continue }
      if (dq == "\"") { raw = raw e; if (e == "\"") dq = ""; else if (e == esc) { j++; raw = raw substr(s, j, 1); dl = dl substr(s, j, 1) } else dl = dl e; continue }
      if (e == "\047" || e == "\"") { raw = raw e; dq = e; continue }
      if (e == esc) { j++; raw = raw e substr(s, j, 1); dl = dl substr(s, j, 1); continue }
      if (index(" \t\n;&|<>()", e)) break
      raw = raw e; dl = dl e
    }
    if (dq != "" || dl == "" || index(raw, "$") || index(raw, "`")) { i = j - 1; continue }
    np++; PD[np] = dl; PS[np] = strip; i = j - 1
  }
}
# the end of the command substitution that starts after position p of s (the position of its closing character)
function sub_close(s, p, n, closer,   j, ch, q, depth) {
  q = ""; depth = 1
  for (j = p; j <= n; j++) {
    ch = substr(s, j, 1)
    if (closer == "`") { if (ch == "`") return j; continue }
    if (q != "") { if (ch == q) q = ""; continue }
    if (ch == "\047" || ch == "\"") { q = ch; continue }
    if (ch == "(") depth++
    else if (ch == ")") { depth--; if (depth == 0) return j }
  }
  return n + 1
}
# scan <text> <escape character> <1 for a body text>: split the text into segments and judge each
function scan(s, esc, tbody,   n, i, c, d, q, j) {
  find_bodies(s, esc)
  n = length(s); q = ""; nw = 0; cur = ""; inword = 0; segtext = ""; segpos = 0; textbody = tbody
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1); d = substr(s, i + 1, 1)
    if (segpos == 0 && q == "" && !index(" \t\r\n;|&", c)) segpos = i
    if (q == "\047") { segtext = segtext c; if (c == "\047") q = ""; else cur = cur c; continue }
    if (c == esc) { segtext = segtext c d; cur = cur d; inword = 1; i++; continue }
    if ((c == "$" && d == "(") || (c == "`" && esc != "`")) {
      j = (c == "`") ? sub_close(s, i + 1, n, "`") : sub_close(s, i + 2, n, ")")
      enqueue((c == "`") ? substr(s, i + 1, j - i - 1) : substr(s, i + 2, j - i - 2), esc, textbody || (segpos in INB))
      segtext = segtext substr(s, i, j - i + 1); cur = cur substr(s, i, j - i + 1); inword = 1; i = j; continue
    }
    if (q == "\"") { segtext = segtext c; if (c == "\"") q = ""; else cur = cur c; continue }
    if (c == "\047" || c == "\"") { segtext = segtext c; q = c; inword = 1; continue }
    if (c == ";" || c == "|" || c == "&" || c == "\n") { seg_end(); continue }
    segtext = segtext c
    if (c == " " || c == "\t" || c == "\r") { word_end(); continue }
    cur = cur c; inword = 1
  }
  seg_end()
}
function verdict(kind, val) { print kind "\t" clean(val); judged = 1 }
function judge(   k, first, body) {
  k = 1
  while (k <= nw && W[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) k++
  if (k > nw) return
  first = W[k]
  body = textbody || (segpos in INB)
  if (!body && (index(first, "$") || index(first, "`"))) { if (TOKHIT) verdict("R", "unr"); return }
  if (first == "gh" || first ~ /\/gh$/ || first == "gh.exe") judge_gh(k)
  else if (first == "git" || first ~ /\/git$/ || first == "git.exe") judge_git(k)
  else if (body) return
  else if (first ~ /^(sh|bash|zsh|dash)$/ || first ~ /\/(sh|bash|zsh|dash)$/ || first == "sh.exe" || first == "bash.exe") judge_shell(k)
  else if (first == "eval") judge_eval(k)
}
# judge_shell: a shell whose options set c; its command string is judged as a command of its own (iteration 85, 1)
function judge_shell(k,   m, w, c) {
  c = 0
  for (m = k + 1; m <= nw; m++) {
    w = W[m]
    if (w == "--") { m++; break }
    if (substr(w, 1, 2) == "--") { if (w == "--rcfile" || w == "--init-file") m++; continue }
    if (length(w) >= 2 && (substr(w, 1, 1) == "-" || substr(w, 1, 1) == "+")) {
      if (index(w, "c")) c = 1
      if (index(w, "o") || index(w, "O")) m++
      continue
    }
    break
  }
  if (c && m <= nw) enqueue(W[m], "\\", 0)
}
# judge_eval: the words after eval (a first -- dropped), joined with one space, as a command of its own
function judge_eval(k,   m, t) {
  m = k + 1
  if (m <= nw && W[m] == "--") m++
  t = ""
  for (; m <= nw; m++) t = (t == "") ? W[m] : t " " W[m]
  if (t != "") enqueue(t, "\\", 0)
}
# gql_bad <document>: the first top-level field of a mutation in the GraphQL document that is not on the allow list,
# or "". Strings and comments are skipped, names inside parentheses (arguments, variables) and nested selections are
# not looked at; the first name of a definition at brace depth 0 is its keyword (a later one its name, which may be
# a keyword too), a name at depth 1 a top-level field; a definition without a keyword is a query.
function gql_bad(s,   n, i, j, c, p, b, inmut, st, nm) {
  n = length(s); p = 0; b = 0; inmut = 0; st = 1
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\"") {
      for (i++; i <= n; i++) { c = substr(s, i, 1); if (c == "\\") { i++; continue }; if (c == "\"") break }
      continue
    }
    if (c == "#") { while (i <= n && substr(s, i, 1) != "\n") i++; continue }
    if (c == "(") { p++; continue }
    if (c == ")") { if (p > 0) p--; continue }
    if (p > 0) continue
    if (c == "{") { if (b == 0 && st) inmut = 0; st = 0; b++; continue }
    if (c == "}") { if (b > 0) b--; if (b == 0) st = 1; continue }
    if (c !~ /[_A-Za-z]/) continue
    j = i
    while (j < n && substr(s, j + 1, 1) ~ /[_0-9A-Za-z]/) j++
    nm = substr(s, i, j - i + 1); i = j
    if (b == 0) {
      if (st) inmut = (nm == "mutation")
      st = 0
    } else if (b == 1 && inmut && !(nm in ALLOW)) return nm
  }
  return ""
}
function judge_gh(k,   m, w, merge, api, gql, auto, admin, disable, rest, edit, opt, doc, isdoc, bad, mi, sel, rp) {
  merge = 0; api = 0; gql = 0; auto = 0; admin = 0; disable = 0; rest = 0; edit = 0; opt = ""; mi = 0; rp = ""
  for (m = k + 1; m <= nw; m++) {
    w = W[m]
    if (w == "pr" && m < nw && W[m + 1] == "merge") { merge = 1; if (!mi) mi = m + 1 }
    if ((w == "-R" || w == "--repo") && m < nw) rp = W[m + 1]
    else if (substr(w, 1, 7) == "--repo=") rp = substr(w, 8)
    if (w == "project" && m < nw && W[m + 1] == "item-edit") edit = 1
    if (w == "api") api = 1
    if (w == "graphql") gql = 1
    if (w == "--auto") auto = 1
    if (w == "--admin" || substr(w, 1, 8) == "--admin=") admin = 1
    if (w == "--disable-auto") disable = 1
    if (w ~ /pulls\/[0-9]+\/merge/) rest = 1
    if (w == "--single-select-option-id" && m < nw) opt = W[m + 1]
    else if (substr(w, 1, 26) == "--single-select-option-id=") opt = substr(w, 27)
  }
  if (merge && !disable) {
    if (admin) { verdict("R", "admin"); return }
    if (!auto) { verdict("R", "auto"); return }
    # the selector: the first word after merge that is not an option or the value of one (iteration 102, decision 8)
    sel = ""
    for (m = mi + 1; m <= nw; m++) {
      w = W[m]
      if (w == "-b" || w == "--body" || w == "-F" || w == "--body-file" || w == "-t" || w == "--subject" || w == "-A" || w == "--author-email" || w == "--match-head-commit" || w == "-R" || w == "--repo") { m++; continue }
      if (substr(w, 1, 1) == "-") continue
      sel = w; break
    }
    print "P\t" clean(sel) "\t" clean(rp); judged = 1
    return
  }
  if (api && rest) { verdict("R", "api"); return }
  if (api && gql && index(segtext, "mergePullRequest")) { verdict("R", "api"); return }
  if (api && gql) {
    for (m = k + 1; m <= nw; m++) {
      w = W[m]
      if (w == "--input" || substr(w, 1, 8) == "--input=") { verdict("R", "unread"); return }
      doc = ""; isdoc = 1
      if (substr(w, 1, 6) == "query=") doc = substr(w, 7)
      else if (substr(w, 1, 8) == "-fquery=" || substr(w, 1, 8) == "-Fquery=") doc = substr(w, 9)
      else if (substr(w, 1, 18) == "--raw-field=query=") doc = substr(w, 19)
      else if (substr(w, 1, 14) == "--field=query=") doc = substr(w, 15)
      else isdoc = 0
      if (!isdoc) continue
      if (substr(doc, 1, 1) == "@") { verdict("R", "unread"); return }
      bad = gql_bad(doc)
      if (bad != "") { verdict("M", bad); return }
    }
  }
  if (edit) { verdict("I", opt); return }
  if (api && gql && index(segtext, "updateProjectV2ItemFieldValue")) verdict("Q", segtext)
}
function judge_git(k,   m, w, sc, skip, b, del, frc) {
  b = ENVIRON["G_BASE"]; sc = 0
  for (m = k + 1; m <= nw; m++) {
    w = W[m]
    if (w == "-C" || w == "-c" || w == "--git-dir" || w == "--work-tree") { m++; continue }
    if (substr(w, 1, 1) == "-") continue
    sc = m; break
  }
  if (!sc) return
  if (W[sc] == "branch") {
    del = 0; frc = 0
    for (m = sc + 1; m <= nw; m++) {
      w = W[m]
      if (w ~ /^-[A-Za-z]*D[A-Za-z]*$/) { verdict("R", "fbd"); return }
      if (w == "--delete" || w ~ /^-[A-Za-z]*d[A-Za-z]*$/) del = 1
      if (w == "--force" || w ~ /^-[A-Za-z]*f[A-Za-z]*$/) frc = 1
    }
    if (del && frc) verdict("R", "fbd")
    return
  }
  if (W[sc] != "push") return
  for (m = sc + 1; m <= nw; m++) {
    w = W[m]
    if (substr(w, 1, 7) == "--force" || w ~ /^-[A-Za-z]*f[A-Za-z]*$/ || substr(w, 1, 1) == "+") { verdict("R", "force"); return }
  }
  skip = 0
  for (m = sc + 1; m <= nw; m++) {
    w = W[m]
    if (skip) { skip = 0; continue }
    if (w == "-o" || w == "--push-option" || w == "--repo" || w == "--receive-pack" || w == "--exec") { skip = 1; continue }
    if (w == "--delete" || w == "--prune" || w == "--mirror" || w ~ /^-[A-Za-z]*d[A-Za-z]*$/) { verdict("R", "delete"); return }
    if (substr(w, 1, 1) == ":" && length(w) > 1) { verdict("R", "delete"); return }
  }
  skip = 0
  for (m = sc + 1; m <= nw; m++) {
    w = W[m]
    if (skip) { skip = 0; continue }
    if (w == "-o" || w == "--push-option" || w == "--repo" || w == "--receive-pack" || w == "--exec") { skip = 1; continue }
    if (substr(w, 1, 1) == "-") continue
    if (w == b || ends(w, ":" b) || ends(w, "refs/heads/" b)) { verdict("R", "base"); return }
  }
}
BEGIN {
  # the GraphQL mutations the skills send (iteration 50, decision 5); every other one is refused
  split("addSubIssue createProjectV2View enablePullRequestAutoMerge updateProjectV2Field updateProjectV2ItemFieldValue updateProjectV2View", AL, " ")
  for (ai in AL) ALLOW[AL[ai]] = 1
  # the tokens that make a command with an unreadable program refused (iteration 85, decision 2)
  split("gh git merge mergePullRequest push delete item-delete field-delete delete-asset DELETE --delete -D item-edit updateProjectV2ItemFieldValue graphql", TL, " ")
  for (ai in TL) TOK[TL[ai]] = 1
  tc = ENVIRON["G_CMD"]; gsub(/[^A-Za-z0-9_-]+/, " ", tc); nt = split(tc, TS, " ")
  TOKHIT = 0
  for (ai = 1; ai <= nt; ai++) if (TS[ai] in TOK) TOKHIT = 1
  nq = 0; nn = 0; nb = 0
  scan(ENVIRON["G_CMD"], (ENVIRON["G_PS"] == "1") ? "`" : "\\", 0)
  # at most 64 inner texts are judged; a 65th that is not a body text refuses the command, a 65th body text is skipped
  for (qi = 1; qi <= nq; qi++) {
    if (QBODY[qi]) { if (++nb > 64) continue }
    else if (++nn > 64) { verdict("R", "nest"); break }
    scan(QUEUE[qi], QESC[qi], QBODY[qi])
  }
  print "E\tend"
}')
rc=$?
[ "$rc" = 0 ] && [ "${verdicts##*$'\n'}" = $'E\tend' ] || fail_closed "its rules did not run to the end"

# word_in <text> <id>: the id occurs in the text as a whole word (no letter, digit, _ or - right before or after it)
word_in() {
  local t=$1 id=$2 b a
  [ -n "$id" ] || return 1
  while :; do
    case "$t" in *"$id"*) ;; *) return 1 ;; esac
    b=${t%%"$id"*}; a=${t#*"$id"}
    case "$b" in *[A-Za-z0-9_-]) ;; *) case "$a" in [A-Za-z0-9_-]*) ;; *) return 0 ;; esac ;; esac
    t="x$a"
  done
}

# lookup: the option ids of Ready and Approved into rid and aid, once; sets why and returns 1 when they cannot be read
looked=0; lookup_ok=0; rid=""; aid=""; why=""
lookup() {
  local expr out name id
  if [ "$looked" = 1 ]; then [ "$lookup_ok" = 1 ]; return; fi
  looked=1
  if [ -z "$owner" ] || [ -z "$number" ]; then why="github.owner or github.projectNumber is missing"; return 1; fi
  expr='.fields[] | select(.name == '$(json_quote "$field")') | .options[]? | select(.name == '$(json_quote "$ready")' or .name == '$(json_quote "$approved")') | "\(.name)\t\(.id)"'
  # -q is the short form of gh's jq flag
  local grc=0
  out=$(gh_call project field-list "$number" --owner "$owner" --format json -q "$expr" 2> "$evf.gh") || grc=$?
  if [ "$grc" = 124 ]; then
    why=$(tail -n 1 "$evf.gh" 2> /dev/null | tr -d '\r'); return 1
  elif [ "$grc" != 0 ]; then
    why="gh project field-list failed"; return 1
  fi
  while IFS=$'\t' read -r name id; do
    id=${id%$'\r'}
    [ "$name" = "$ready" ] && rid=$id
    [ "$name" = "$approved" ] && aid=$id
  done <<< "$out"
  if [ -z "$rid$aid" ]; then why="gh printed neither id"; return 1; fi
  lookup_ok=1
}

status_refuse() {
  refuse "nightmill guard: refused: setting $1 on the board. Only the maintainer sets $ready and $approved."
}
# calls: the gh calls this run has made; at most one per command (iteration 102, decision 8)
calls=0
two_refuse() {
  refuse "nightmill guard: refused: a command with two auto-merges, or an auto-merge and a status edit, which the guard cannot check within the hook's time limit. Run each as its own command."
}
# need_call: refuse when the one gh call of this command is already used, else count it
need_call() {
  [ "$calls" -lt 1 ] || two_refuse
  calls=$((calls + 1))
}

# body_check <selector> <repo>: read the pull request's body and refuse an auto-merge whose verdict line is not full
body_check() {
  local sel=$1 rp=$2 grc=0 out line r
  local -a args=(pr view)
  [ -z "$sel" ] || args+=("$sel")
  [ -z "$rp" ] || args+=(--repo "$rp")
  args+=(--json body -q .body)
  out=$(gh_call "${args[@]}" 2> "$evf.gh") || grc=$?
  if [ "$grc" = 124 ]; then
    r=$(tail -n 1 "$evf.gh" 2> /dev/null | tr -d '\r')
    refuse "nightmill guard: refused: auto-merge, because the pull request's body could not be read ($r). Read it and try again."
  elif [ "$grc" != 0 ]; then
    refuse "nightmill guard: refused: auto-merge, because the pull request's body could not be read (gh pr view failed). Read it and try again."
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case "$line" in
      'Verdict: '*)
        [ "$line" = 'Verdict: reproduced yes, fixed verified' ] && continue ;;
      'Criteria met: '*)
        if [[ $line =~ ^Criteria\ met:\ ([0-9]+)\ of\ ([0-9]+)(\ in\ part\ [1-9]\ of\ [1-9])?$ ]] \
          && [ "$((10#${BASH_REMATCH[1]}))" = "$((10#${BASH_REMATCH[2]}))" ]; then continue; fi ;;
      *) continue ;;
    esac
    refuse "nightmill guard: refused: auto-merge of a pull request whose verdict is \"$line\". Only a fix verified or every criterion met is auto-merged; the maintainer merges it."
  done <<< "$out"
}

lookup_refuse() {
  refuse "nightmill guard: refused: a status edit, because the $ready and $approved option ids could not be read ($why). Read the board and try again; never set $ready or $approved."
}

while IFS= read -r vline; do
  kind=${vline%%$'\t'*}; val=${vline#*$'\t'}
  case "$kind" in
    R)
      case "$val" in
        auto) refuse "nightmill guard: refused: a merge without --auto. Merge only with gh pr merge <pr> <git.mergeFlags>; git.mergeFlags must contain --auto." ;;
        admin) refuse "nightmill guard: refused: gh pr merge with --admin. Never merge past the checks." ;;
        api) refuse "nightmill guard: refused: a merge through gh api. Merge only with gh pr merge <pr> <git.mergeFlags>." ;;
        force) refuse "nightmill guard: refused: a force push. Push only with git push -u origin <branch>, never forced." ;;
        base) refuse "nightmill guard: refused: a push to $base. Never push to the base branch." ;;
        delete) refuse "nightmill guard: refused: deleting a remote branch. Push only with git push -u origin <branch>; never --delete, --prune, --mirror or an empty source." ;;
        fbd) refuse "nightmill guard: refused: a forced branch delete. Delete only a merged branch, with git branch -d <branch>." ;;
        unread) refuse "nightmill guard: refused: a GraphQL query the guard cannot read (--input or query=@<file>). Send it inline, as gh api graphql -f query='...'." ;;
        unr) refuse "nightmill guard: refused: a command whose program is a variable or a substitution, in a command that could merge, push, delete or edit a status. Write the program by name (gh, git)." ;;
        nest) refuse "nightmill guard: refused: a command with more than 64 nested commands, which the guard does not read to the end. Split it into shorter commands." ;;
      esac ;;
    M) refuse "nightmill guard: refused: the GraphQL mutation $val, which no skill sends." ;;
    P)
      need_call
      if [ -z "$repo" ] || [ -z "$owner" ]; then dr=""; else dr="$owner/$repo"; fi
      prp=${val#*$'\t'}
      body_check "${val%%$'\t'*}" "${prp:-$dr}" ;;
    I)
      [ "$looked" = 1 ] || need_call
      lookup || lookup_refuse
      if [ -n "$val" ] && [ "$val" = "$rid" ]; then status_refuse "$ready"; fi
      if [ -n "$val" ] && [ "$val" = "$aid" ]; then status_refuse "$approved"; fi ;;
    Q)
      [ "$looked" = 1 ] || need_call
      lookup || lookup_refuse
      if word_in "$val" "$rid"; then status_refuse "$ready"; fi
      if word_in "$val" "$aid"; then status_refuse "$approved"; fi ;;
  esac
done <<< "$verdicts"
done_ 0
