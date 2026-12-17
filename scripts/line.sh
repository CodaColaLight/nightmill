#!/usr/bin/env bash
# scripts/line.sh - the fixed lines of /next, /fix, /spec and the workflow rules, from one file (nightmill, iteration
# 120, #547). The rules are in docs/specs/iteration-120-fixed-lines-one-place.md (decisions 2 to 5 and 10).
#
#   line.sh <key> [<name>=<value>]... [<key> [<name>=<value>]...]...   print the line of each key with its values
#   line.sh --check                                                    check scripts/lib/lines.txt
#   line.sh --list                                                     print its records, <key><TAB><text>
#   line.sh -h | --help        # print the usage line on standard output and exit 0, in any position
#
# Exit: 0 printed (or the file is well formed); 1 --check found a fault (one line per fault); 2 a usage error (the usage
# line on standard error); 3 a key that is not in the file; 4 a value missing, a name the key has not, or a choice value
# that is not one of its words; 5 the file is missing, unreadable or not well formed. Every line but the usage error
# goes to standard output; on a failure nothing but its one line is printed.
# It reads only scripts/lib/lines.txt: it writes no file, makes no temporary file and runs no git or gh. The values
# reach awk through the environment and are put in with index and substr (scripts/lib/lines.awk), so no character of a
# value is read again.
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; regular expressions in variables.
set -uo pipefail
LC_ALL=C
export LC_ALL
usage_text='usage: line.sh <key> [<name>=<value>]... [<key> [<name>=<value>]...]... | --check | --list'
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

usage() { echo "$usage_text" >&2; exit 2; }

here=$(dirname "${BASH_SOURCE[0]}")
LINES_FILE="$here/lib/lines.txt"
AWK_FILE="$here/lib/lines.awk"

re_key='^(workflow|next|fix|spec|shared)\.[a-z0-9]+(-[a-z0-9]+)*$'
re_name='^[a-z][a-z0-9]*(-[a-z0-9]+)*$'
LF=$'\n'

[ $# -gt 0 ] || usage
mode=print
case "$1" in
  --check|--list)
    [ $# -eq 1 ] || usage
    mode=${1#--} ;;
esac

n=0
if [ "$mode" = print ]; then
  seen=""
  for a in "$@"; do
    if [[ $a =~ $re_key ]] && [ ${#a} -le 48 ]; then
      n=$((n + 1))
      export "NM_LINE_T$n=k" "NM_LINE_A$n=$a" "NM_LINE_V$n="
      seen=" "
      continue
    fi
    [ "$n" -gt 0 ] || usage
    case $a in *=*) ;; *) usage ;; esac
    name=${a%%=*}
    value=${a#*=}
    { [[ $name =~ $re_name ]] && [ ${#name} -le 24 ]; } || usage
    case $seen in *" $name "*) usage ;; esac
    seen="$seen$name "
    case $value in *"$LF"*) usage ;; esac
    case $value in
      *[[:cntrl:]]*) value=$(printf '%s' "$value" | tr '\t' ' ' | tr -d '\000-\010\013-\037\177') ;;
    esac
    n=$((n + 1))
    export "NM_LINE_T$n=v" "NM_LINE_A$n=$name" "NM_LINE_V$n=$value"
  done
fi

if [ ! -e "$LINES_FILE" ]; then
  echo "Stopped: line.sh could not read $LINES_FILE: it does not exist. Nothing was printed."
  exit 5
fi
if [ ! -r "$LINES_FILE" ] || [ -d "$LINES_FILE" ]; then
  echo "Stopped: line.sh could not read $LINES_FILE: it cannot be read. Nothing was printed."
  exit 5
fi

NM_LINE_MODE=$mode NM_LINE_N=$n NM_LINE_FILE=$LINES_FILE awk -f "$AWK_FILE" < /dev/null
exit $?
