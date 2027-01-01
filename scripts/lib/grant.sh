#!/usr/bin/env bash
# scripts/lib/grant.sh - the stop record and the grant of one more run (nightmill, iteration 148, #528): which issue is
# stopped and why, and whether it has a grant, from the lines stop, stop-end, grant, grant-use and grant-end of
# <worktrees.root>/.slots/ledger.tsv. The rules are decisions 1 and 2 of docs/specs/iteration-148-one-more-run-grant.md.
# Source it after lib/ledger.sh:  . "$(dirname "$0")/lib/grant.sh"
# Used by gate.sh, pick.sh, resume.sh and drive.sh. No script writes a grant line: only the maintainer grants a run.
#
#   grant_read RECORD ISSUE     what the record says of the issue, in these variables (all empty without a record):
#     STOP_NOW   1 when the issue is stopped: a stop line and no later stop-end, take, grant-use or step line of the
#                issue but the steps stopped, handed-over and done
#     STOP_AT STOP_TEXT         its last stop line: the time and the reason
#     GRANT_STATE               open: the grant answers the last stop line and is not used; in-use: its grant-use line
#                               has no later stop, run or grant-end line of the issue; used: an earlier run used it
#     GRANT_AT GRANT_WHO GRANT_WORD   that grant: its time, who granted it, the word of the stop it answers
#     GRANT_USED_AT             the time of its grant-use line ("" for an open one)
#     GRANT_LAST_AT             the latest time of the grant-use line and of every later line of the issue
#     GRANT_CRASH               how the granted run crashed (exit <code>, no-result or signal): field 7 of the run line
#                               that ended the use, when it is the issue's last one and no stop or grant-end came later
#   grant_list RECORD           the issues with an open grant, the oldest grant first, one per line
#   grant_append RECORD KIND FIELD3 FIELD4 WORD TEXT ISSUE   one line of 11 fields, stamped now, appended through
#                               scripts/event.sh (iteration 157: its event goes to events.tsv beside RECORD, with the run
#                               GRANT_RUN when set, else NIGHTMILL_RUN or interactive); return 1 with the reason in
#                               GRANT_WHY when it could not be written
#   grant_text                  standard input as the text of a stop line: on one line, without tabs and other control
#                               characters, at most 200 characters
# Portability: bash 3.2 and Git Bash; awk without GNU extensions, run with LC_ALL=C.

# the variables of grant_read are read by the scripts that source this file
# shellcheck disable=SC2034
grant_read() {
  local out=""
  if [ -f "$1" ] && [ -r "$1" ]; then
    # whose a take or step line is: iteration 143 decision 9 (read_takes of companion/tasks.py; a change to one is a
    # change to the other): a line that names no issue belongs to every issue its take's lines name
    out=$(LC_ALL=C awk -F '\t' -v n="$2" '
      function names(list,    a, c, i) { c = split(list, a, ","); for (i = 1; i <= c; i++) if (a[i] == n) return 1; return 0 }
      function show(s) { gsub(/[\001-\037\177]/, "", s); return s }
      # own: the line at NR is of the issue; owner > 0: only when that take is
      function own(kind, owner) { m++; mk[m] = kind; mt[m] = $2; mo[m] = owner; mr[m] = NR }
      { sub(/\r$/, "") }
      NF != 11 || $2 !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ { next }
      $1 == "take" || $1 == "step" || $1 == "free" {
        s = $3
        if ($1 == "take" || ($1 == "step" && !cur[s])) cur[s] = ++takes
        t = cur[s]
        if (t && $1 != "take" && names($11)) mine[t] = 1
        kind = $1
        if (kind == "step" && ($5 == "stopped" || $5 == "handed-over" || $5 == "done")) kind = "rest"
        if ($1 == "step" && $11 != "") { if ($11 == n) own(kind, 0) }
        else if (t) own(kind, t)
        if ($1 == "free") cur[s] = 0
        next
      }
      $1 == "launch" { if (cur[$4] && $10 == n) mine[cur[$4]] = 1; if ($10 == n) own("launch", 0); next }
      $1 == "tokens" { if (names($5)) own("tokens", 0); next }
      $1 == "run" { if (names($6)) { own("run", 0); run = NR; ended = $7 }; next }
      $11 != n { next }
      $1 == "stop" { own("stop", 0); stop = NR; sat = $2; stext = $7; next }
      $1 == "stop-end" || $1 == "grant-end" { own($1, 0); next }
      $1 == "grant" { g++; gr[g] = NR; ga[g] = $2; gw[g] = $3; gs[g] = $4; gc[g] = $5; next }
      $1 == "grant-use" { own("grant-use", 0); use = NR; uat = $2; ug = $4; next }
      END {
        now = stop ? 1 : ""
        for (i = 1; i <= m; i++) if (mr[i] > stop && (!mo[i] || mine[mo[i]]) &&
          (mk[i] == "stop-end" || mk[i] == "take" || mk[i] == "grant-use" || mk[i] == "step")) now = ""
        for (i = 1; i <= g; i++) if (stop && gr[i] > stop && gs[i] == sat && gr[i] > use) { pick = i; state = "open"; break }
        if (!pick && use) {
          state = "in-use"
          for (i = 1; i <= g; i++) if (gr[i] < use && ga[i] == ug) pick = i
          last = uat
          for (i = 1; i <= m; i++) {
            if (mr[i] <= use || (mo[i] && !mine[mo[i]])) continue
            if (mt[i] > last) last = mt[i]
            if (mk[i] != "stop" && mk[i] != "run" && mk[i] != "grant-end") continue
            if (state == "in-use") { state = "used"; if (mk[i] == "run" && mr[i] == run) crash = ended }
            if (mk[i] != "run") crash = ""
          }
          if (crash !~ /^(exit .*|no-result|signal)$/) crash = ""
        }
        S = "\037"
        print now S sat S show(stext) S state S (pick ? ga[pick] : ug) S show(gw[pick]) S show(gc[pick]) S (state == "open" ? "" : uat) S last S show(crash)
      }' "$1" 2>/dev/null) || out=""
  fi
  IFS=$'\037' read -r STOP_NOW STOP_AT STOP_TEXT GRANT_STATE GRANT_AT GRANT_WHO GRANT_WORD GRANT_USED_AT GRANT_LAST_AT GRANT_CRASH <<<"$out"
  [ -z "$GRANT_STATE" ] || [ -n "$GRANT_WHO" ] || GRANT_WHO=unknown
  return 0
}

grant_list() {
  [ -f "$1" ] && [ -r "$1" ] || return 0
  LC_ALL=C awk -F '\t' '
    { sub(/\r$/, "") }
    NF != 11 || $11 !~ /^[1-9][0-9]*$/ { next }
    $1 == "stop" { sat[$11] = $2; open[$11] = "" }
    $1 == "grant" && open[$11] == "" && sat[$11] != "" && $4 == sat[$11] { open[$11] = $2; at[$11] = NR }
    $1 == "grant-use" { open[$11] = ""; sat[$11] = "" }
    END { for (n in open) if (open[n] != "") print open[n] "\t" at[n] "\t" n }' "$1" 2>/dev/null |
    LC_ALL=C sort -t "$(printf '\t')" -k 1,1 -k 2,2n | cut -f 3
}

GRANT_WHY=""
grant_append() {
  local names nm args=() v i=0 ev_run=()
  GRANT_WHY=""
  ledger_clock
  case $2 in
    stop) names="stepStart slot word text issue" ;;
    stop-end) names="- stopAt - - issue" ;;
    grant) names="who stopAt word - issue" ;;
    grant-use) names="stepStart grantAt - - issue" ;;
    grant-end) names="- grantAt - - issue" ;;
    *) GRANT_WHY="unknown kind '$2'"; return 1 ;;
  esac
  for nm in $names; do
    i=$((i + 1))
    case $i in 1) v=$3 ;; 2) v=$4 ;; 3) v=$5 ;; 4) v=$6 ;; *) v=$7 ;; esac
    [ "$nm" = - ] || args+=("$nm=$v")
  done
  [ -z "${GRANT_RUN:-}" ] || ev_run=(--run "$GRANT_RUN")
  # ledger_s is set by ledger_clock (lib/ledger.sh)
  # shellcheck disable=SC2154
  event_append "$2" --slots "$(dirname "$1")" --stamp "$(ledger_stamp "$ledger_s")" ${ev_run[@]+"${ev_run[@]}"} "${args[@]}" && return 0
  GRANT_WHY=$EVENT_WHY
  return 1
}

# byte by byte, the sets as strings of octal escapes, as in pick.sh; a character is counted at its first byte
grant_text() {
  tr -d '\000\r' | LC_ALL=C awk '
    BEGIN { for (i = 1; i < 32; i++) c0 = c0 sprintf("%c", i)
            c0 = c0 "\177"
            c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237"
            more = c1 "\240\241\242\243\244\245\246\247\250\251\252\253\254\255\256\257\260\261\262\263\264\265\266\267\270\271\272\273\274\275\276\277" }
    full { next }
    {
      if (NR > 1 && out != "") { if (chars == 200) { full = 1; next }; out = out " "; chars++ }
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (index(c0, c) > 0) continue
        if (c == "\302" && i < n && index(c1, substr($0, i + 1, 1)) > 0) { i++; continue }
        if (index(more, c) == 0) { if (chars == 200) { full = 1; break }; chars++ }
        out = out c
      }
    }
    END { sub(/ +$/, "", out); print out }'
}
