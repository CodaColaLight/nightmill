# scripts/lib/check-quiet.awk - the quiet form of slot.sh --run-check --quiet (iteration 109, #536).
#   awk -v file=<the file's path> -v code=<the check's exit code> -f check-quiet.awk <the file>
# Reads the whole output of the check and prints: its first line that is not empty; for a check with steps (blocks
# '== <name>' ... '-- <name>: ok|FAILED (<d>)', found from the top) each block that ends in FAILED with at most 40 lines
# of its body (200 in all, a '... <k> earlier lines of <name> left out' line where lines are left out); for a check
# without steps (or exit code not 0 and no block that ends in FAILED) and a non-zero exit code, the lines between the
# first and the last line (the last 80, after a '... <k> earlier lines left out' line); then the line
# 'check: the whole output is in <file> (<n> lines)' and the last line that is not empty. Lines are matched with their
# trailing carriage return cut and printed as the file has them. No line but the first starts with 'check: QUICK' or
# 'check: AFFECTED' (such a line between them is left out). POSIX awk only (BSD awk, mawk, gawk).
{ L[NR] = $0 }
function key(s) { sub(/\r$/, "", s); return s }
function shown(i) { return i != first && i != last && K[i] !~ /^check: (QUICK|AFFECTED)/ }
END {
  n = NR
  first = 0; last = 0
  for (i = 1; i <= n; i++) {
    K[i] = key(L[i])
    if (K[i] != "") { if (first == 0) first = i; last = i }
  }
  fline = "check: the whole output is in " file " (" n " lines)"
  if (first == 0) { print fline; exit 0 }
  if (first == last) { print fline; print L[first]; exit 0 }
  # backwards: for each '== <name>' line the nearest later result line of the same name (nx), 0 when none
  for (i = n; i >= 1; i--) {
    nx[i] = 0
    if (substr(K[i], 1, 3) == "== ") {
      nm = substr(K[i], 4)
      if (nm in pos) nx[i] = pos[nm]
    } else if (substr(K[i], 1, 3) == "-- " && match(K[i], /: (ok|FAILED) \([^)]*\)$/)) {
      nm = substr(K[i], 4, RSTART - 4)
      pos[nm] = i
      st[i] = (substr(K[i], RSTART + 2, 2) == "ok") ? "ok" : "FAILED"
    }
  }
  # forwards: the blocks, each from its '==' line to its result line, the search going on after its end
  nb = 0; nf = 0
  i = 1
  while (i <= n) {
    if (nx[i] > 0) {
      nb++; bs[nb] = i; be[nb] = nx[i]; bn[nb] = substr(K[i], 4)
      if (st[nx[i]] == "FAILED") nf++
      i = nx[i] + 1
    } else i++
  }
  print L[first]
  if (nb > 0 && nf > 0) {
    left = 200
    for (b = 1; b <= nb; b++) {
      if (st[be[b]] != "FAILED") continue
      if (shown(bs[b])) print L[bs[b]]
      m = 0
      for (i = bs[b] + 1; i < be[b]; i++) if (K[i] != "" && shown(i)) body[++m] = i
      may = (left < 40) ? left : 40
      from = 1
      if (m > may) { print "... " (m - may) " earlier lines of " bn[b] " left out"; from = m - may + 1 }
      for (j = from; j <= m; j++) print L[body[j]]
      left -= m - from + 1
      if (shown(be[b])) print L[be[b]]
    }
  } else if (code != 0) {
    m = 0
    for (i = first + 1; i < last; i++) if (shown(i)) body[++m] = i
    from = 1
    if (m > 80) { print "... " (m - 80) " earlier lines left out"; from = m - 80 + 1 }
    for (j = from; j <= m; j++) print L[body[j]]
  }
  print fline
  print L[last]
}
