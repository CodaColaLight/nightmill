#!/usr/bin/env bash
# scripts/notes.sh - the run notes: one short local file that carries what a run learned about the project's tools to
# the next run (nightmill, iteration 137, #170). The rules are in docs/specs/iteration-137-run-notes-file.md
# (decisions 1 to 5).
#
#   notes.sh --read              # print the notes
#   notes.sh --add --issue <n>   # append 1 to 5 texts of standard input, one per line, as dated bullets
#   notes.sh --check             # the lint: is the file within its limit?
#   notes.sh -h | --help         # print the usage line on standard output and exit 0, in any position
#
# The file is notes.file of the base branch's configuration (scripts/lib/baseconfig.sh), default
# .git/nightmill/notes.md, relative to the main checkout, so every slot reads the same file. With "" every mode prints
# off. A bullet is "- <YYYY-MM-DD> #<issue>: <text>" (UTC). The limit is MAX_LINES lines of at most MAX_BYTES bytes.
# Output, tab-separated:
#   --read    notes <lines> <path>, then note <line> for each line that is not empty, control characters removed; over
#             the limit only the newest MAX_LINES lines, without the lines that are too long, and then the over line
#   --add     added <k> <lines> <path>; full <lines> <MAX_LINES> <path> when the file would pass the limit (nothing added)
#   --check   ok <lines> <path>, or over <lines> <lines above MAX_BYTES> <path>
# Exit: 0 done (also --read of a file over the limit); 1 over or full; 2 a usage error or a text that cannot be added;
# 3 a configuration, a path, a read or a write that fails. 2 and 3 print one line, notes: <reason>, on standard error.
# It calls no gh and writes only the notes file (and the folder .git/nightmill, when the first append needs it).
# Portability: bash 3.2 and Git Bash; no associative arrays, no mapfile, no ${x,,}; awk without interval expressions.
set -uo pipefail
LC_ALL=C
export LC_ALL
usage_text='usage: notes.sh --read | --add --issue <n> | --check'
for a in "$@"; do case $a in -h|--help) echo "$usage_text"; exit 0 ;; esac; done

MAX_LINES=60
MAX_BYTES=240
MAX_TEXTS=5
MAX_TEXT_BYTES=200
DEFAULT_FILE=.git/nightmill/notes.md
LF=$'\n'

usage() { echo "notes: $1; $usage_text" >&2; exit 2; }
cannot() { echo "notes: ${1//[[:cntrl:]]/ }" >&2; exit 3; }

mode=""; issue=""
re_issue='^[1-9][0-9]{0,8}$'
while [ $# -gt 0 ]; do
  case "$1" in
    --read|--add|--check)
      [ -z "$mode" ] || usage "more than one mode"
      mode=${1#--} ;;
    --issue)
      [ $# -ge 2 ] && [ -z "$issue" ] && [[ $2 =~ $re_issue ]] || usage "--issue needs one issue number"
      issue=$2
      shift ;;
    *) usage "unknown argument" ;;
  esac
  shift
done
[ -n "$mode" ] || usage "no mode"
if [ "$mode" = add ]; then
  [ -n "$issue" ] || usage "--add needs --issue"
else
  [ -z "$issue" ] || usage "--issue goes with --add only"
fi

here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/json.sh
. "$here/lib/json.sh"
# shellcheck source=scripts/lib/baseconfig.sh
. "$here/lib/baseconfig.sh"
# shellcheck source=scripts/lib/ledger.sh
. "$here/lib/ledger.sh"

# --- the key (decision 1) ---
gitdir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || cannot "run notes.sh from inside a git checkout of the project"
gitdir=$(CDPATH='' cd -P -- "$gitdir" 2>/dev/null && pwd -P) || cannot "the git folder cannot be read"
main=$(dirname "$gitdir")
base_config "$main" || cannot "$base_cfg_stop"
[ -z "$base_cfg_tmp" ] || trap 'rm -f "$base_cfg_tmp"' EXIT
[ -f "$base_cfg_file" ] || cannot "no $base_cfg_file (run /nightmill:init)"
err=$(json_load "$base_cfg_file" 2>&1) || cannot "$err"
json_load "$base_cfg_file"
case "$(json_kind notes.file)" in
  '') value=$DEFAULT_FILE ;;
  string) value=$(json_get notes.file) ;;
  *) cannot "notes.file is not a string in $base_cfg_from" ;;
esac
if [ -z "$value" ]; then echo off; exit 0; fi

# --- the path (decision 2) ---
case "$value" in
  *[[:cntrl:]]*) cannot "notes.file holds a control character" ;;
  /*|\\*|[A-Za-z]:*) cannot "notes.file is an absolute path: $value" ;;
  */) cannot "notes.file names a folder: $value" ;;
esac
folder=$(dirname -- "$main/$value")
name=${value##*/}
new_folder=""
if [ -d "$folder" ]; then
  folder=$(CDPATH='' cd -P -- "$folder" 2>/dev/null && pwd -P) || cannot "the folder of notes.file cannot be read: $value"
else
  # only .git/nightmill may be missing: the first append makes it
  parent=$(CDPATH='' cd -P -- "$(dirname -- "$folder")" 2>/dev/null && pwd -P) || parent=""
  if [ "$parent" = "$gitdir" ] && [ "${folder##*/}" = nightmill ] && [ ! -e "$folder" ] && [ ! -L "$folder" ]; then
    folder="$gitdir/nightmill"
    new_folder=1
  else
    cannot "the folder of notes.file does not exist: $value"
  fi
fi
file="${folder%/}/$name"
[ ! -L "$file" ] || cannot "notes.file is a symbolic link: $value"
if [ -e "$file" ] && [ ! -f "$file" ]; then cannot "notes.file is not a regular file: $value"; fi
case "$file" in
  "$gitdir"/nightmill/*) ;;
  "$gitdir"/*) cannot "notes.file is in the git folder but not under .git/nightmill: $value" ;;
  "$main"/*)
    git -C "$main" check-ignore -q -- "${file#"$main"/}" 2>/dev/null ||
      cannot "notes.file is in the checkout and git does not ignore it: $value" ;;
esac

# --- the limit (decisions 3 and 5): lines is the count of all lines, long the count of those above MAX_BYTES ---
lines=0; long=0
if [ -e "$file" ]; then
  counted=$(awk -v max="$MAX_BYTES" '{ sub(/\r$/, "") } length($0) > max { long++ } END { print NR + 0, long + 0 }' < "$file" 2>/dev/null) ||
    cannot "the notes file cannot be read: $file"
  lines=${counted% *}; long=${counted#* }
fi
# within <lines>: a file of that many lines, with the long lines it has, is within the limit
within() { [ "$1" -le "$MAX_LINES" ] && [ "$long" -eq 0 ]; }
over_line() { printf 'over\t%s\t%s\t%s\n' "$lines" "$long" "$file"; }

case "$mode" in
  check)
    if within "$lines"; then printf 'ok\t%s\t%s\n' "$lines" "$file"; exit 0; fi
    over_line
    exit 1 ;;
  read)
    printf 'notes\t%s\t%s\n' "$lines" "$file"
    [ "$lines" -gt 0 ] || exit 0
    awk -v from="$((lines - MAX_LINES))" -v max="$MAX_BYTES" '
      { sub(/\r$/, "") }
      NR <= from || length($0) > max { next }
      { gsub(/[\001-\037\177]/, "") }
      $0 != "" { print "note\t" $0 }' < "$file" 2>/dev/null || cannot "the notes file cannot be read: $file"
    within "$lines" || over_line
    exit 0 ;;
esac

# --- --add (decision 4) ---
# the texts, cleaned: control characters and surrounding blanks removed; or the reason they cannot be added
texts=$(tr -d '\000' | awk -v most="$MAX_TEXTS" -v max="$MAX_TEXT_BYTES" '
  { gsub(/[\001-\037\177]/, ""); sub(/^ +/, ""); sub(/ +$/, "") }
  NR > most { bad = "more than " most " texts"; exit }
  $0 == "" { bad = "text " NR " is empty"; exit }
  length($0) > max { bad = "text " NR " has more than " max " bytes"; exit }
  { print }
  END {
    if (bad == "" && NR == 0) bad = "no text on standard input"
    if (bad != "") { print "!" bad; exit 1 }
  }')
rc=$?
[ "$rc" -eq 0 ] || usage "${texts##*!}"

ledger_clock
stamp=$(ledger_stamp "$ledger_s")
# the bullets of the texts that the file does not have yet after a date and an issue
[ -e "$file" ] && old=$file || old=/dev/null
bullets=$(NOTES_TEXTS=$texts awk -v lead="- ${stamp%%T*} #$issue: " '
  { gsub(/[\001-\037\177]/, "") }
  match($0, /^- [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] #[0-9]+: /) { have[substr($0, RLENGTH + 1)] = 1 }
  END {
    n = split(ENVIRON["NOTES_TEXTS"], t, "\n")
    for (i = 1; i <= n; i++) if (!(t[i] in have)) { have[t[i]] = 1; print lead t[i] }
  }' < "$old" 2>/dev/null) || cannot "the notes file cannot be read: $file"

k=0
if [ -n "$bullets" ]; then
  k=$(printf '%s\n' "$bullets" | awk 'END { print NR }')
  if ! within "$((lines + k))"; then
    printf 'full\t%s\t%s\t%s\n' "$lines" "$MAX_LINES" "$file"
    exit 1
  fi
  if [ -n "$new_folder" ]; then mkdir -p -- "$folder" 2>/dev/null || cannot "the folder cannot be made: $folder"; fi
  # a last line without its line feed is ended first, in the same write
  lead=""
  if [ -s "$file" ] && [ "$(tail -c 1 "$file" | tr '\n' 'n'; echo .)" != n. ]; then lead=$LF; fi
  { printf '%s%s\n' "$lead" "$bullets" >> "$file"; } 2>/dev/null || cannot "the notes file cannot be written: $file"
fi
printf 'added\t%s\t%s\t%s\n' "$k" "$((lines + k))" "$file"
