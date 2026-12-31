#!/usr/bin/env bash
# scripts/event.sh - the event record of a run (nightmill, iteration 157, #735): appends one event, as
# schema/events.json describes it, to <worktrees.root>/.slots/events.tsv and its ledger form to ledger.tsv beside it,
# and reads the record back. The rules are in docs/specs/iteration-157-event-record.md (decisions 1 to 4 and 6).
#
#   event.sh --append <kind> --slots <folder> [--run <id>] [--issue <n>] [--stamp <stamp>] [<name>=<value>]...
#       Each <name>=<value> (split at the first =) sets one named field of the kind; a field not given is empty.
#       The run: --run, else NIGHTMILL_RUN, else interactive (an id matches ^[A-Za-z0-9][A-Za-z0-9._:@-]{0,79}$ and
#       does not start with v1-). The issue: --issue, else the kind's issue field when it holds exactly one number.
#       The stamp: --stamp, else the clock of lib/ledger.sh (NIGHTMILL_CLOCK_FILE moves it).
#       Exit 2 and one line 'event: <reason>' on standard error, nothing written: a kind or name the schema does not
#       know, a name given twice, a value that breaks its type, a bad --issue, --run, NIGHTMILL_RUN or --stamp, no
#       --slots. Exit 1 and 'event: the record was not written (<why>)': no such folder (never created here), or a
#       write that still fails after 21 tries 0.25 s apart (a failed events.tsv write skips ledger.tsv). Else exit 0.
#       Nothing on standard output.
#   event.sh --read --slots <folder> [--form events|ledger]
#       Pairs each event of events.tsv with its twin line of ledger.tsv (the same text, one trailing carriage return
#       removed) and prints, in ledger.tsv's order, each paired line's event and each unpaired line (read as an event
#       of version 1, run v1-<line number>), then the events left unpaired. --form events (the default): lines of 14
#       fields, a count of skipped malformed lines per file on standard error. --form ledger: lines of ledger.tsv (an
#       unpaired line exactly as it is; a last line without a line feed printed as it is, last), nothing on standard
#       error. Exit 0, also when both files are missing; exit 2 'event: cannot read <path>'.
#   event.sh -h | --help       print the usage line on standard output and exit 0
#
# Bash 3.2 and Git Bash: awk without GNU extensions under LC_ALL=C, the schema read with lib/json.sh (no jq).
# companion/events.py does the same for the companion, from the same schema file.
set -uo pipefail
export LC_ALL=C
usage_text="usage: event.sh --append <kind> --slots <folder> [--run <id>] [--issue <n>] [--stamp <stamp>] [<name>=<value>]... | --read --slots <folder> [--form events|ledger]"
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }
refuse() { echo "event: $*" >&2; exit 2; }

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
schema="$here/../schema/events.json"

re_stamp='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
re_run='^[A-Za-z0-9][A-Za-z0-9._:@-]{0,79}$'
re_issue='^[1-9][0-9]{0,8}$'
re_whole='^[0-9]{1,15}$'
re_list='^[0-9]{1,15}(,[0-9]{1,15})*$'

mode=""; kind=""; slots=""; have_slots=""; run=""; have_run=""; issue=""; have_issue=""; stamp=""; have_stamp=""
form=""; pairs=()
while [ $# -gt 0 ]; do
  case $1 in
    --append) { [ -z "$mode" ] && [ $# -ge 2 ]; } || usage; mode=append; kind=$2; shift 2 ;;
    --read) [ -z "$mode" ] || usage; mode="read"; shift ;;
    --slots) { [ -z "$have_slots" ] && [ $# -ge 2 ]; } || usage; slots=$2; have_slots=1; shift 2 ;;
    --run) { [ -z "$have_run" ] && [ $# -ge 2 ]; } || usage; run=$2; have_run=1; shift 2 ;;
    --issue) { [ -z "$have_issue" ] && [ $# -ge 2 ]; } || usage; issue=$2; have_issue=1; shift 2 ;;
    --stamp) { [ -z "$have_stamp" ] && [ $# -ge 2 ]; } || usage; stamp=$2; have_stamp=1; shift 2 ;;
    --form) { [ -z "$form" ] && [ $# -ge 2 ]; } || usage
      case $2 in events|ledger) form=$2 ;; *) usage ;; esac; shift 2 ;;
    --*) usage ;;
    *=*) pairs+=("$1"); shift ;;
    *) usage ;;
  esac
done
[ -n "$mode" ] || usage

# the schema as one table, its fields separated by the unit separator (\037, so that empty fields stay): kind, issue
# field, i (0 to 8), name, type, words (space separated); a null entry has an empty name
json_load "$schema" > /dev/null 2>&1 || refuse "cannot read the schema $schema"
[ "$(json_get version)" = 2 ] || refuse "the schema $schema is not of version 2"
table=$(printf '%s\n' "$JSON_FLAT" | awk -F '\t' '
  index($1, "kinds.") == 1 {
    rest = substr($1, 7)
    if (rest !~ /^[^.\[]+\./) next
    k = rest; sub(/\..*$/, "", k); rest = substr(rest, length(k) + 2)
    if (!(k in seen)) { seen[k] = 1; order[++nk] = k }
    if (rest == "issue") { iss[k] = ($2 == "string") ? $3 : ""; next }
    if (rest ~ /^fields\[[0-8]\]$/) { i = substr(rest, 8, 1); kd[k, i] = $2; next }
    if (rest ~ /^fields\[[0-8]\]\.name$/) { nm[k, substr(rest, 8, 1)] = $3; next }
    if (rest ~ /^fields\[[0-8]\]\.type$/) { ty[k, substr(rest, 8, 1)] = $3; next }
    if (rest ~ /^fields\[[0-8]\]\.words\[[0-9]+\]$/) { i = substr(rest, 8, 1); w[k, i] = w[k, i] (w[k, i] == "" ? "" : " ") $3 }
  }
  END {
    for (j = 1; j <= nk; j++) {
      k = order[j]
      for (i = 0; i < 9; i++) {
        if (kd[k, i] == "object") printf "%s\037%s\037%d\037%s\037%s\037%s\n", k, iss[k], i, nm[k, i], ty[k, i], w[k, i]
        else printf "%s\037%s\037%d\037\037\037\n", k, iss[k], i
      }
    }
  }')

if [ "$mode" = read ]; then
  { [ -z "$kind$have_run$have_issue$have_stamp" ] && [ ${#pairs[@]} -eq 0 ]; } || usage
  [ -n "$have_slots" ] || usage
  [ -n "$slots" ] || refuse "no --slots folder given"
  form=${form:-events}
  efile="$slots/events.tsv"; lfile="$slots/ledger.tsv"
  e_in=""; l_in=""; l_nolf=0
  for f in "$efile" "$lfile"; do
    if [ -e "$f" ] || [ -L "$f" ]; then
      { [ -f "$f" ] && [ -r "$f" ]; } || refuse "cannot read $f"
    fi
  done
  [ -f "$efile" ] && e_in=$efile
  if [ -f "$lfile" ]; then
    l_in=$lfile
    if [ -s "$lfile" ] && [ -n "$(tail -c 1 "$lfile")" ]; then
      l_nolf=$(( $(wc -l < "$lfile" | tr -d ' ') + 1 ))
    fi
  fi
  # the kinds and the position (3 to 11) of each kind's issue field, 0 for none
  kinds=$(printf '%s\n' "$table" | awk -F '\037' '
    $1 != "" && !($1 in pos) { pos[$1] = 0; order[++n] = $1 }
    $2 != "" && $4 == $2 { pos[$1] = $3 + 3 }
    END { for (j = 1; j <= n; j++) printf "%s %d\n", order[j], pos[order[j]] }')
  EV_KINDS=$kinds EV_E=$e_in EV_L=$l_in EV_NOLF=$l_nolf EV_FORM=$form EV_EPATH=$efile EV_LPATH=$lfile awk '
    function isstamp(s) { return s ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ }
    function isrun(s) { return length(s) <= 80 && s ~ /^[A-Za-z0-9][A-Za-z0-9._:@-]*$/ && substr(s, 1, 3) != "v1-" }
    function isissue(s) { return length(s) <= 9 && s ~ /^[1-9][0-9]*$/ }
    # one unpaired line of ledger.tsv: its text as it is (raw) and without one trailing carriage return (t), number n
    function v1(raw, t, n,   a, m, i, out, iv) {
      if (form == "ledger") { printf "%s\n", raw; return }
      m = split(t, a, "\t")
      if (m != 11 || !isstamp(a[2]) || !(a[1] in ipos)) { lskip++; return }
      iv = (ipos[a[1]] > 0 && isissue(a[ipos[a[1]]])) ? a[ipos[a[1]]] : ""
      out = "1\t" a[1] "\t" a[2] "\tv1-" n "\t" iv
      for (i = 3; i <= 11; i++) out = out "\t" a[i]
      printf "%s\n", out
    }
    function emit(j) { if (form == "ledger") printf "%s\n", lform[j]; else printf "%s\n", ev[j] }
    BEGIN {
      form = ENVIRON["EV_FORM"]; nolf = ENVIRON["EV_NOLF"] + 0
      nk = split(ENVIRON["EV_KINDS"], kl, "\n")
      for (i = 1; i <= nk; i++) { split(kl[i], kp, " "); if (kp[1] != "") ipos[kp[1]] = kp[2] + 0 }
      ne = 0; eskip = 0; lskip = 0
      f = ENVIRON["EV_E"]
      if (f != "") {
        while ((getline line < f) > 0) {
          m = split(line, a, "\t")
          if (m != 14 || a[1] != "2" || !(a[2] in ipos) || !isstamp(a[3]) || !isrun(a[4]) || (a[5] != "" && !isissue(a[5]))) { eskip++; continue }
          ne++; ev[ne] = line
          lf = a[2] "\t" a[3]
          for (i = 6; i <= 14; i++) lf = lf "\t" a[i]
          lform[ne] = lf
          cnt[lf]++; q[lf, cnt[lf]] = ne
        }
        close(f)
      }
      f = ENVIRON["EV_L"]
      n = 0; held = 0
      if (f != "") {
        while ((getline line < f) > 0) {
          n++
          if (n == nolf) { held = 1; heldline = line; continue }
          t = line; sub(/\r$/, "", t)
          if (ptr[t] < cnt[t]) { ptr[t]++; j = q[t, ptr[t]]; paired[j] = 1; emit(j) }
          else v1(line, t, n)
        }
        close(f)
      }
      for (j = 1; j <= ne; j++) if (!(j in paired)) emit(j)
      if (held) {
        if (form == "ledger") printf "%s", heldline
        else { t = heldline; sub(/\r$/, "", t); v1(heldline, t, nolf) }
      }
      if (form == "events") {
        if (lskip > 0) printf "event: skipped %d malformed lines of %s\n", lskip, ENVIRON["EV_LPATH"] > "/dev/stderr"
        if (eskip > 0) printf "event: skipped %d malformed lines of %s\n", eskip, ENVIRON["EV_EPATH"] > "/dev/stderr"
      }
    }'
  exit 0
fi

# --- append ------------------------------------------------------------------------------------------------------------
[ -z "$form" ] || usage
krows=$(printf '%s\n' "$table" | EV_K=$kind awk -F '\037' '$1 == ENVIRON["EV_K"]')
[ -n "$krows" ] || refuse "unknown kind '$kind'"
names=(); types=(); words=(); vals=(); given=(); issue_field=""
while IFS=$'\037' read -r _k iss i nm ty ws; do
  issue_field=$iss
  names[i]=$nm; types[i]=$ty; words[i]=$ws; vals[i]=""; given[i]=""
done <<< "$krows"

for p in ${pairs[@]+"${pairs[@]}"}; do
  nm=${p%%=*}; v=${p#*=}
  pos=""
  for i in 0 1 2 3 4 5 6 7 8; do
    if [ -n "${names[i]}" ] && [ "${names[i]}" = "$nm" ]; then pos=$i; break; fi
  done
  [ -n "$pos" ] || refuse "'$nm' is not a field of $kind"
  [ -z "${given[pos]}" ] || refuse "'$nm' is given twice"
  case $v in *[[:cntrl:]]*) refuse "the value of '$nm' holds a control character" ;; esac
  if [ -n "$v" ]; then
    case ${types[pos]} in
      whole) [[ $v =~ $re_whole ]] || refuse "the value of '$nm' is not a whole number of 1 to 15 digits" ;;
      list) [[ $v =~ $re_list ]] || refuse "the value of '$nm' is not a list of whole numbers" ;;
      stamp) [[ $v =~ $re_stamp ]] || refuse "the value of '$nm' is not a stamp YYYY-MM-DDTHH:MM:SSZ" ;;
      word) case " ${words[pos]} " in *" $v "*) ;; *) refuse "the value of '$nm' is not one of: ${words[pos]}" ;; esac ;;
      text) ;;
      *) refuse "the field '$nm' has the unknown type '${types[pos]}'" ;;
    esac
  fi
  vals[pos]=$v; given[pos]=1
done

if [ -n "$have_run" ]; then
  { [[ $run =~ $re_run ]] && [ "${run#v1-}" = "$run" ]; } || refuse "the run '$run' is not a run id"
elif [ -n "${NIGHTMILL_RUN:-}" ]; then
  run=$NIGHTMILL_RUN
  { [[ $run =~ $re_run ]] && [ "${run#v1-}" = "$run" ]; } || refuse "NIGHTMILL_RUN '$run' is not a run id"
else
  run=interactive
fi
if [ -n "$have_issue" ]; then
  [[ $issue =~ $re_issue ]] || refuse "the issue '$issue' is not 1 to 999999999"
elif [ -n "$issue_field" ]; then
  for i in 0 1 2 3 4 5 6 7 8; do
    if [ "${names[i]}" = "$issue_field" ]; then
      if [[ ${vals[i]} =~ $re_issue ]]; then issue=${vals[i]}; fi
      break
    fi
  done
fi
if [ -n "$have_stamp" ]; then
  [[ $stamp =~ $re_stamp ]] || refuse "the stamp '$stamp' is not YYYY-MM-DDTHH:MM:SSZ"
fi
[ -n "$have_slots" ] && [ -n "$slots" ] || refuse "no --slots folder given"

if [ ! -d "$slots" ]; then
  echo "event: the record was not written (no folder $slots)" >&2
  exit 1
fi
if [ -z "$have_stamp" ]; then
  ledger_clock
  # ledger_s is set by ledger_clock (lib/ledger.sh)
  # shellcheck disable=SC2154
  stamp=$(ledger_stamp "$ledger_s")
fi

rest=$(IFS=$'\t'; printf '%s' "${vals[*]}")
TAB=$'\t'
eline="2$TAB$kind$TAB$stamp$TAB$run$TAB$issue$TAB$rest"
lline="$kind$TAB$stamp$TAB$rest"

# put LINE PATH: one write of the line, tried again on failure (21 tries in all, 0.25 s apart); the first line of the
# last error in put_err
put() {
  local i=0
  put_err=""
  while :; do
    i=$((i + 1))
    if put_err=$( { printf '%s\n' "$1" >> "$2"; } 2>&1 ); then return 0; fi
    [ "$i" -lt 21 ] || break
    sleep 0.25
  done
  put_err=$(printf '%s\n' "$put_err" | head -n 1)
  return 1
}
put "$eline" "$slots/events.tsv" || { echo "event: the record was not written ($put_err)" >&2; exit 1; }
put "$lline" "$slots/ledger.tsv" || { echo "event: the record was not written ($put_err)" >&2; exit 1; }
exit 0
