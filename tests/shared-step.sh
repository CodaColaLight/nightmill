#!/usr/bin/env bash
# tests/shared-step.sh - helper of story #539 (iteration 112): print a shared step (a file of skills/shared/) with the
# role applied.
#
#   bash tests/shared-step.sh <file> implementer|fixer
#
# Every <producer> becomes the role's name, and every alternative [[implementer: <A> || fixer: <B>]] becomes <A> for the
# role implementer and <B> for the role fixer; the line breaks outside the alternatives stay, those inside the chosen
# side stay too. Exit 2, with a line "line <n>: <what is wrong>" on stderr per fault and nothing on stdout, on a
# malformed alternative (a [[ not followed by implementer:, no || fixer:, two ||, no ]], a nested [[, a ]] or || outside
# an alternative), on another role and on a file that is not there.
#
# Runs in bash 3.2 and Git Bash: awk without GNU extensions, no mapfile or readarray.
set -uo pipefail

file=${1:-}
role=${2:-}
case "$role" in
  implementer|fixer) ;;
  *) echo "usage: shared-step.sh <file> implementer|fixer (not: ${role:-nothing})" >&2; exit 2 ;;
esac
if [ ! -f "$file" ]; then echo "usage: shared-step.sh: $file does not exist" >&2; exit 2; fi

tr -d '\r' < "$file" | awk -v role="$role" '
function err(n, m) { nerr++; print "line " n ": " m | "cat 1>&2" }
function emit(t) { if (st == 0) out = out t; else if (st == 1) a = a t; else b = b t }
BEGIN { st = 0; need = 0; skipnl = 0; out = ""; a = ""; b = ""; nerr = 0 }
{
  n = NR
  line = $0
  while (length(line) > 0 || need == 1) {
    if (need == 1) {
      # just after "||": " fixer:" (the separator may be a line break)
      if (line == "") break
      if (substr(line, 1, 1) == " ") line = substr(line, 2)
      if (substr(line, 1, 6) != "fixer:") { err(n, "no || fixer: in the alternative that began on line " ln); need = 0; st = 2; continue }
      line = substr(line, 7)
      need = 0
      st = 2
      if (line == "") skipnl = 1
      else if (substr(line, 1, 1) == " ") line = substr(line, 2)
      continue
    }
    p1 = index(line, "[["); p2 = index(line, "]]"); p3 = index(line, "||")
    p = 0; k = ""
    if (p1 && (!p || p1 < p)) { p = p1; k = "open" }
    if (p2 && (!p || p2 < p)) { p = p2; k = "close" }
    if (p3 && (!p || p3 < p)) { p = p3; k = "bar" }
    if (!p) { emit(line); line = ""; break }
    emit(substr(line, 1, p - 1))
    line = substr(line, p + 2)
    if (k == "open") {
      if (st != 0) { err(n, "a [[ inside the alternative that began on line " ln) }
      else if (substr(line, 1, 12) != "implementer:") { err(n, "a [[ that is not followed by implementer:") }
      else {
        line = substr(line, 13)
        if (substr(line, 1, 1) == " ") line = substr(line, 2)
        st = 1; ln = n; a = ""; b = ""
      }
    } else if (k == "bar") {
      if (st == 0) err(n, "a || outside an alternative")
      else if (st == 2) err(n, "a second || in the alternative that began on line " ln)
      else {
        c = substr(a, length(a))
        if (c == " " || c == "\n") a = substr(a, 1, length(a) - 1)
        need = 1
      }
    } else {
      if (st == 0) err(n, "a ]] outside an alternative")
      else if (st == 1) { err(n, "no || fixer: before the ]] of the alternative that began on line " ln); st = 0 }
      else { out = out ((role == "implementer") ? a : b); st = 0 }
    }
  }
  if (skipnl) skipnl = 0
  else if (st == 1 && need == 1) { }
  else emit("\n")
}
END {
  if (st != 0) err(ln, "no ]] closes the alternative that began on line " ln)
  close("cat 1>&2")
  if (nerr > 0) exit 2
  gsub(/<producer>/, role, out)
  printf "%s", out
}'
exit $?
