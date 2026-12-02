# scripts/lib/retro.awk - the counts of scripts/retro.sh (iteration 100, #387, docs/specs/iteration-100-retrospective.md
# decisions 2 to 5). POSIX awk, run with LC_ALL=C. Its input is the merged listing of gh pr list, flattened by
# lib/json.awk (path TAB kind TAB value); the rest comes from the environment:
#   RT_MODE    due | ci
#   RT_LEDGER  <worktrees.root>/.slots/ledger.tsv, or empty when there is none (due only)
#   RT_FEAT    git.featurePrefix; RT_FIX git.fixPrefix
# due prints five lines, tab separated:
#   bad TAB <malformed retro lines>
#   cs TAB <the count's since>; cis TAB <the CI window's since>     (each on its own line; empty: the start)
#   stories TAB <stories merged since the count's since>
#   ci TAB <code pull requests with a CI time since the CI since> TAB <the median of the latest 10, empty below 10>
# ci prints the lines of retro.sh --ci.

function isstamp(x) { return x ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ }
function cistamp(x) { return isstamp(x) && x != "0001-01-01T00:00:00Z" }
# epoch: a copy of the one in lib/stages.awk
function epoch(x,    y, m, d, era, yoe, doy, doe) {
  y = substr(x, 1, 4) + 0; m = substr(x, 6, 2) + 0; d = substr(x, 9, 2) + 0
  if (m <= 2) y = y - 1
  era = int((y >= 0 ? y : y - 399) / 400)
  yoe = y - era * 400
  doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
  doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
  return (era * 146097 + doe - 719468) * 86400 + substr(x, 12, 2) * 3600 + substr(x, 15, 2) * 60 + substr(x, 18, 2)
}
# dur: a copy of ledger_duration of lib/ledger.sh
function dur(t) {
  if (t < 0) t = 0
  if (t < 60) return sprintf("%ds", t)
  if (t < 3600) return sprintf("%dm%02ds", int(t / 60), t % 60)
  return sprintf("%dh%02dm", int(t / 3600), int((t % 3600) / 60))
}
function starts(s, p) { return p != "" && substr(s, 1, length(p)) == p }
# median of v[1..n], sorted ascending in place: the middle one, or the mean of the two middle ones rounded down
function median(v, n,    i, j, x) {
  for (i = 2; i <= n; i++) { x = v[i]; for (j = i - 1; j >= 1 && v[j] > x; j--) v[j + 1] = v[j]; v[j + 1] = x }
  if (n % 2) return v[(n + 1) / 2]
  return int((v[n / 2] + v[n / 2 + 1]) / 2)
}
function story(n) { if (n ~ /^[1-9][0-9]*$/) seen[n + 0] = 1 }

BEGIN {
  FS = "\t"
  mode = ENVIRON["RT_MODE"]; feat = ENVIRON["RT_FEAT"]; fix = ENVIRON["RT_FIX"]; led = ENVIRON["RT_LEDGER"]
  bad = 0; cs = ""; cis = ""; np = 0
  # the retro lines of the ledger: the latest started per scope
  if (mode == "due" && led != "") {
    while ((getline line < led) > 0) {
      sub(/\r$/, "", line)
      nf = split(line, r, "\t")
      if (r[1] != "retro") continue
      if (!isstamp(r[2]) || !isstamp(r[3]) || (r[4] != "code" && r[4] != "ci" && r[4] != "both")) { bad++; continue }
      if (r[4] != "ci" && r[3] > cs) cs = r[3]
      if (r[4] != "code" && r[3] > cis) cis = r[3]
    }
    close(led)
  }
}

# the merged listing: [i].<field>
match($1, /^\[[0-9]+\]/) {
  i = substr($1, 2, RLENGTH - 2) + 0; rest = substr($1, RLENGTH + 1)
  if (i + 1 > np) np = i + 1
  if (rest == ".number") num[i] = $3
  else if (rest == ".headRefName") head[i] = $3
  else if (rest == ".mergedAt") merged[i] = $3
  else if (rest ~ /^\.closingIssuesReferences\[[0-9]+\]\.number$/) refs[i] = refs[i] " " $3
  else if (match(rest, /^\.statusCheckRollup\[[0-9]+\]\./)) {
    j = substr(rest, 20, RLENGTH - 21) + 0; f = substr(rest, RLENGTH + 1)
    if (j + 1 > ne[i]) ne[i] = j + 1
    if (f == "name") ename[i, j] = $3
    else if (f == "context" && ename[i, j] == "") ename[i, j] = $3
    else if (f == "startedAt") est[i, j] = $3
    else if (f == "completedAt") ect[i, j] = $3
  }
}

END {
  # the CI time of each code pull request
  nc = 0
  for (i = 0; i < np; i++) {
    if (!isstamp(merged[i]) || !(starts(head[i], feat) || starts(head[i], fix))) continue
    lo = ""; hi = ""
    for (j = 0; j < ne[i]; j++) {
      if (!cistamp(est[i, j]) || !cistamp(ect[i, j])) continue
      a = epoch(est[i, j]); b = epoch(ect[i, j])
      if (lo == "" || a < lo) lo = a
      if (hi == "" || b > hi) hi = b
    }
    if (lo == "") continue
    t = hi - lo; if (t < 0) t = 0
    # insert, newest merge first (the larger number first on a tie)
    for (k = nc; k >= 1 && (merged[ord[k]] < merged[i] || (merged[ord[k]] == merged[i] && num[ord[k]] + 0 < num[i] + 0)); k--) ord[k + 1] = ord[k]
    ord[k + 1] = i; nc++
    ci[i] = t
  }

  if (mode == "ci") {
    m = 0
    for (k = 1; k <= nc && k <= 10; k++) {
      i = ord[k]; m++; vals[m] = ci[i]
      # the checks, longest first (stable)
      nk = 0
      for (j = 0; j < ne[i]; j++) {
        if (!cistamp(est[i, j]) || !cistamp(ect[i, j])) continue
        d = epoch(ect[i, j]) - epoch(est[i, j])
        for (q = nk; q >= 1 && cd[q] < d; q--) { cd[q + 1] = cd[q]; cn[q + 1] = cn[q] }
        cd[q + 1] = d; cn[q + 1] = (ename[i, j] != "" ? ename[i, j] : "?"); nk++
      }
      s = ""
      for (q = 1; q <= nk; q++) s = s (q > 1 ? ", " : "") cn[q] " " dur(cd[q])
      print "ci: #" num[i] " " head[i] " merged " merged[i] ": " dur(ci[i]) " (" s ")"
    }
    if (m == 0) print "ci: no code pull request with a CI time"
    else print "ci: median " dur(median(vals, m)) " of " m " code pull requests"
    exit 0
  }

  # the stories: the listing's story pull requests and the ledger's free lines of merged feature branches
  for (i = 0; i < np; i++) {
    if (!starts(head[i], feat) || !isstamp(merged[i]) || merged[i] <= cs) continue
    c = split(refs[i], rr, " ")
    for (k = 1; k <= c; k++) story(rr[k])
  }
  if (led != "") {
    while ((getline line < led) > 0) {
      sub(/\r$/, "", line)
      nf = split(line, r, "\t")
      if (r[1] != "free" || (r[5] != "released" && r[5] != "reaped") || !starts(r[4], feat)) continue
      if (!isstamp(r[10]) || r[10] <= cs) continue
      c = split(r[11], rr, ",")
      for (k = 1; k <= c; k++) story(rr[k])
    }
    close(led)
  }
  ns = 0
  for (x in seen) ns++

  # the CI window: the latest 10 code pull requests merged after the CI since
  m = 0
  for (k = 1; k <= nc && m < 10; k++) {
    i = ord[k]
    if (merged[i] <= cis) continue
    m++; vals[m] = ci[i]
  }
  # j counts every code pull request with a CI time since the CI since, not only the latest 10
  j = 0
  for (k = 1; k <= nc; k++) if (merged[ord[k]] > cis) j++
  med = (m >= 10) ? median(vals, m) : ""
  print "bad\t" bad
  print "cs\t" cs
  print "cis\t" cis
  print "stories\t" ns
  print "ci\t" j "\t" med
}
