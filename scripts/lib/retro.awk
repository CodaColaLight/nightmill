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
#
# Part 2 (retro.sh --file, decisions 8 to 10):
#   RT_MODE=form     input: the findings file. RT_AREAS: the entries of areas, one per line (empty: not set). Prints
#                    "error TAB <why>" for a form error, "none" for no findings, else per finding the lines
#                    F TAB <n>, R TAB <reason or empty>, T TAB <title>, A TAB <area>, X TAB <context>, G TAB <goal>,
#                    then C TAB <criterion> and E TAB <evidence> each (decision 9 without the evidence and the limit,
#                    which retro.sh checks)
#   RT_MODE=keys     RT_TITLE: prints the search words of /story (the first 8 key words, each as written and in its
#                    other form, joined with " OR "); empty when the title has no key word
#   RT_MODE=similar  input: the flattened gh issue list; RT_TITLE and RT_KEPT (the titles kept earlier in the run, one
#                    per line). Prints "count TAB <issues>", then "issue TAB <n> TAB <title>" for the first similar
#                    issue in /story's order, else "finding TAB <title>" for a similar earlier finding, else nothing
# RT_MODE=board      input: the flattened gh project item-list; RT_KEY: board.statusField lower-cased. Prints
#                    "<number> TAB <status>" per issue item (an empty status: no status)

function isstamp(x) { return x ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ }
function cistamp(x) { return isstamp(x) && x != "0001-01-01T00:00:00Z" }
# a check ran when both stamps are valid and it completed later than it started (iteration 128)
function ran(i, j) { return cistamp(est[i, j]) && cistamp(ect[i, j]) && epoch(ect[i, j]) > epoch(est[i, j]) }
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

# --- part 2: the key words and the Similar rule of /story step 1 (skills/story/SKILL.md) ---
# the 53 stop words, in the skill's order (the case "stop words agree" of tests/smoke-retro.sh compares them)
function stopinit(    n, w, i) {
  n = split("a an the and or but of to in on at by for from with without into onto is are was were be been it its this that these those as not no when then than if so do does can has have one all every any before after story bug epic idea", w, " ")
  for (i = 1; i <= n; i++) stop[w[i]] = 1
}
# unprefix: a leading "[...] " removed
function unprefix(t,    p) {
  if (substr(t, 1, 1) == "[" && (p = index(t, "] ")) > 0) t = substr(t, p + 2)
  return t
}
# plain: the text reduced up to the split (the Same title rule): prefix removed, lower-cased, non-letters and
# non-digits as spaces, spaces collapsed
function plain(t) {
  t = tolower(unprefix(t)); gsub(/[^a-z0-9]/, " ", t); gsub(/  +/, " ", t); sub(/^ /, "", t); sub(/ $/, "", t)
  return t
}
# keywords: the key words of t as written, in order, into kw[1..n]; returns n
function keywords(t, kw,    w, c, i, n, dup) {
  c = split(plain(t), w, " "); n = 0
  for (i = 1; i <= c; i++) {
    if (length(w[i]) < 2 || (w[i] in stop) || (w[i] in dup)) continue
    dup[w[i]] = 1; kw[++n] = w[i]
  }
  return n
}
# srule: the s rule (a word longer than 3 characters that ends in s but not ss loses the s)
function srule(w) { return (length(w) > 3 && w ~ /s$/ && w !~ /ss$/) ? substr(w, 1, length(w) - 1) : w }
# normset: the key words of t after the s rule, as set[word]; returns how many distinct
function normset(t, set,    kw, n, i, k, s) {
  n = keywords(t, kw); k = 0
  for (i = 1; i <= n; i++) { s = srule(kw[i]); if (!(s in set)) { set[s] = 1; k++ } }
  return k
}
# shared: the number of key words of t in the set
function shared(t, set,    o, n, x, k) {
  n = normset(t, o); k = 0
  for (x in o) if (x in set) k++
  return k
}
# decode a string value of lib/json.awk's flat records (\\ \n \t \r); newlines and tabs become spaces
function undo(s,    out, i, c, d) {
  if (index(s, "\\") == 0) return s
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\" && i < length(s)) {
      d = substr(s, ++i, 1)
      out = out (d == "\\" ? "\\" : " ")
    } else out = out c
  }
  return out
}
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
# chars: the length in characters of a UTF-8 text (continuation bytes not counted)
function chars(s) { gsub(/[\200-\277]/, "", s); return length(s) }
function formerr(why) { print "error\t" why; formfail = 1; exit 0 }
function out1(k, v) { gsub(/\t/, " ", v); print k "\t" v }

# form: the findings block of decision 8 and the checks of decision 9 that need no file system
function form(    st, i, k, v, hdr, want, nf, state, p, rest, spans, reason, c, cnt) {
  st = 0
  for (i = nl; i >= 1; i--) if (substr(fl[i], 1, 7) == "Retro: ") { st = i; break }
  if (!st) formerr("no line starts with \"Retro: \"")
  hdr = trim(fl[st])
  if (hdr != "Retro: findings" && hdr != "Retro: no findings") formerr("line " st " is \"" hdr "\", not \"Retro: findings\" or \"Retro: no findings\"")
  want = -1; nf = 0; state = ""
  for (i = st + 1; i <= nl; i++) {
    if (fl[i] ~ /^[ \t]*$/) continue
    p = index(fl[i], ":")
    k = p ? substr(fl[i], 1, p - 1) : ""
    v = p ? trim(substr(fl[i], p + 1)) : ""
    if (want < 0) {
      if (k != "Findings" || v !~ /^(0|[1-9][0-9]*)$/) formerr("line " i " is not \"Findings: <n>\"")
      want = v + 0
      continue
    }
    if (hdr == "Retro: no findings") formerr("line " i ": nothing may follow \"Retro: no findings\"")
    if (k == "Finding" && (state == "" || state == "Evidence")) { nf++; title[nf] = v; ncr[nf] = 0; nev[nf] = 0 }
    else if (k == "Area" && state == "Finding") farea[nf] = v
    else if (k == "Context" && state == "Area") fctx[nf] = v
    else if (k == "Goal" && state == "Context") fgoal[nf] = v
    else if (k == "Criterion" && (state == "Goal" || state == "Criterion")) { if (v != "") crit[nf, ++ncr[nf]] = v }
    else if (k == "Evidence" && (state == "Criterion" || state == "Evidence")) ev[nf, ++nev[nf]] = v
    else if (k ~ /^(Finding|Area|Context|Goal|Criterion|Evidence)$/) formerr("line " i ": " k ": out of order" (state == "" ? "" : " after " state ":"))
    else formerr("line " i " is not a line of the form: " fl[i])
    state = k
  }
  if (want < 0) formerr("no \"Findings: <n>\" line")
  if (hdr == "Retro: no findings") {
    if (want != 0) formerr("\"Retro: no findings\" with \"Findings: " want "\"")
    print "none"
    return
  }
  if (nf == 0) formerr("\"Retro: findings\" without a finding")
  if (state != "Evidence") formerr("finding " nf " ends without an Evidence: line")
  if (nf != want) formerr("\"Findings: " want "\" but " nf " findings")
  for (i = 1; i <= nf; i++) {
    reason = ""
    c = chars(title[i])
    if (c < 1 || c > 100) reason = "the title is empty or longer than 100 characters"
    # whatever areas says, the area goes into the --label list, which gh splits on commas
    else if (farea[i] == "") reason = "area is empty"
    else if (farea[i] ~ /[,\001-\037\177]/) reason = "area " farea[i] " holds a comma or a control character"
    else if (nareas && !(farea[i] in area_ok)) reason = "area " farea[i] " is not one of areas"
    else if (fctx[i] == "") reason = "no context"
    else if (fgoal[i] == "") reason = "no goal"
    else if (ncr[i] == 0) reason = "no acceptance criterion"
    else {
      for (k = 1; k <= ncr[i] && reason == ""; k++) {
        rest = crit[i, k]; spans = 0
        while (match(rest, /`[^`]+`/)) { spans++; rest = substr(rest, 1, RSTART - 1) " " substr(rest, RSTART + RLENGTH) }
        if (!spans) reason = "a criterion names nothing testable: " crit[i, k]
        else if (rest ~ /[0-9]/) reason = "a number in a criterion: " crit[i, k]
      }
    }
    out1("F", i); out1("R", reason); out1("T", title[i]); out1("A", farea[i]); out1("X", fctx[i]); out1("G", fgoal[i])
    for (k = 1; k <= ncr[i]; k++) out1("C", crit[i, k])
    for (k = 1; k <= nev[i]; k++) out1("E", ev[i, k])
  }
}

# similar: the first similar issue of the search in /story's order, else a similar finding kept earlier in the run
function similar(    t, idea, n, need, i, best, bs, bsame, same, s, nk, kept, k, ks) {
  t = ENVIRON["RT_TITLE"]
  print "count\t" cnt + 0
  n = normset(t, idea)
  need = int((n + 1) / 2); if (need < 2) need = 2
  best = -1
  for (i = 0; i < ni; i++) {
    same = (plain(ititle[i]) == plain(t))
    s = shared(ititle[i], idea)
    if (!same && s < need) continue
    if (best < 0 || same > bsame || (same == bsame && (s > bs || (s == bs && \
      ((istate[i] == "OPEN") > (istate[best] == "OPEN") || \
       ((istate[i] == "OPEN") == (istate[best] == "OPEN") && inum[i] > inum[best])))))) {
      best = i; bs = s; bsame = same
    }
  }
  if (best >= 0) { t = ititle[best]; gsub(/\t/, " ", t); print "issue\t" inum[best] "\t" t; return }
  nk = split(ENVIRON["RT_KEPT"], kept, "\n")
  for (k = 1; k <= nk; k++) {
    if (kept[k] == "") continue
    if (plain(kept[k]) == plain(t) || shared(kept[k], idea) >= need) { out1("finding", kept[k]); return }
  }
}

BEGIN {
  FS = "\t"
  mode = ENVIRON["RT_MODE"]; feat = ENVIRON["RT_FEAT"]; fix = ENVIRON["RT_FIX"]; led = ENVIRON["RT_LEDGER"]
  if (mode == "keys") {
    stopinit()
    n = keywords(ENVIRON["RT_TITLE"], kw); q = ""
    for (i = 1; i <= n && i <= 8; i++) {
      s = srule(kw[i]); o = (s != kw[i]) ? s : kw[i] "s"
      q = q (i > 1 ? " OR " : "") kw[i] " OR " o
    }
    print q
    exit 0
  }
  if (mode == "form") {
    na = split(ENVIRON["RT_AREAS"], al, "\n")
    for (i = 1; i <= na; i++) if (al[i] != "") { area_ok[al[i]] = 1; nareas++ }
    nl = 0
  }
  if (mode == "similar") stopinit()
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

# --- part 2 inputs ---
mode == "form" { l = $0; sub(/\r$/, "", l); fl[++nl] = l; next }
mode == "similar" {
  if ($1 == "" && $2 == "array") cnt = $3 + 0
  else if (match($1, /^\[[0-9]+\]\./)) {
    i = substr($1, 2, RLENGTH - 3) + 0; f = substr($1, RLENGTH + 1)
    if (i + 1 > ni) ni = i + 1
    if (f == "number") inum[i] = $3 + 0
    else if (f == "title") ititle[i] = undo($3)
    else if (f == "state") istate[i] = $3
  }
  next
}
mode == "board" {
  if (match($1, /^items\[[0-9]+\]\./)) {
    i = substr($1, 7, RLENGTH - 8) + 0; f = substr($1, RLENGTH + 1)
    if (i + 1 > ni) ni = i + 1
    if (f == "content.number") bnum[i] = $3
    else if (f == "content.type") btype[i] = $3
    else if (f == ENVIRON["RT_KEY"] && $2 == "string") bst[i] = undo($3)
  }
  next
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
  if (mode == "keys" || formfail) exit 0
  if (mode == "form") { form(); exit 0 }
  if (mode == "similar") { similar(); exit 0 }
  if (mode == "board") {
    for (i = 0; i < ni; i++) if (bnum[i] ~ /^[1-9][0-9]*$/ && (btype[i] == "" || btype[i] == "Issue")) print bnum[i] "\t" bst[i]
    exit 0
  }
  # the CI time of each code pull request
  nc = 0
  for (i = 0; i < np; i++) {
    if (!isstamp(merged[i]) || !(starts(head[i], feat) || starts(head[i], fix))) continue
    # iteration 128: the busy time, the union of the intervals of the checks that ran (completedAt later than
    # startedAt); an idle gap counts zero, overlapping checks count once, a skipped check is left out
    nv = 0
    for (j = 0; j < ne[i]; j++) {
      if (!ran(i, j)) continue
      a = epoch(est[i, j]); b = epoch(ect[i, j])
      # insertion sort by start
      for (q = nv; q >= 1 && va[q] > a; q--) { va[q + 1] = va[q]; vb[q + 1] = vb[q] }
      va[q + 1] = a; vb[q + 1] = b; nv++
    }
    if (nv == 0) continue
    t = 0; lo = va[1]; hi = vb[1]
    for (q = 2; q <= nv; q++) {
      if (va[q] <= hi) { if (vb[q] > hi) hi = vb[q]; continue }
      t += hi - lo; lo = va[q]; hi = vb[q]
    }
    t += hi - lo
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
        if (!ran(i, j)) continue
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
