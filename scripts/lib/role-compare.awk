# scripts/lib/role-compare.awk - the work of scripts/models.sh --compare (use it together with json.awk):
#   RC_FILE=comparison.tsv RC_SCHEMA=schema.json RC_CHECK=0|1 LC_ALL=C awk -f json.awk -f role-compare.awk
# Reads the recorded comparison of the role defaults (docs/comparisons/role-defaults.tsv: comment lines, the header,
# then one row per role, trial, arm and issue) and prints the arms of every trial with their result, the default model
# and effort each role gets from it with the reason, and the pairing line. With RC_CHECK=1 it also compares every
# role's schema default with the default the comparison gives, on standard error. The format, the rule "no worse",
# the choice of the default and the texts are in docs/specs/iteration-123-role-defaults-follow-measurements.md
# (decisions 2, 4, 5, 6 and 7). Only reads; reads no config (a project's setting has no part in the defaults).
# Exit code 0, 1 when RC_CHECK=1 and a role differs or a reviewer's default ranks below a producer it reviews, 2 (message on standard error, nothing on standard output) when
# the schema cannot be read or a line of the file is malformed.
# Only POSIX awk: no gensub, no length(array), no regex intervals.

function rcfail(l, reason) {
  print "models.sh: " rcname " line " l ": " reason > "/dev/stderr"
  rcexit = 2
  exit 2
}

# a child of a node, 0 when the node itself is 0
function rch(id, key) {
  if (!id) return 0
  return json_child(id, key)
}

function rcnum(x) { return sprintf("%.0f", x) }

# the rank of a model in the schema's default ranking (a model not in it ranks above every one that is)
function rcrank(m) { return (m in vrank) ? vrank[m] : 1000 }

# validates the fields f[1..9] of line l, or exits 2
function rcfields(l,   r) {
  if (!(f[1] in ri)) rcfail(l, "bad role")
  if (f[2] !~ /^[a-z0-9][a-z0-9-]*$/ || length(f[2]) > 40) rcfail(l, "bad trial")
  if (f[3] != "base" && f[3] != "candidate") rcfail(l, "bad arm")
  if (f[4] !~ /^(haiku|sonnet|opus|fable)$/) rcfail(l, "bad model")
  if (f[5] !~ /^(-|low|medium|high|xhigh|max)$/) rcfail(l, "bad effort")
  if (f[6] !~ /^[1-9][0-9]*$/ || length(f[6]) > 9) rcfail(l, "bad issue")
  if (f[7] != "?" && (f[7] !~ /^[0-9]+$/ || length(f[7]) > 15)) rcfail(l, "bad tokens")
  r = f[1]
  if (r in hasrounds) { if (f[8] !~ /^[0-9]+$/ || length(f[8]) > 4) rcfail(l, "bad fixRounds") }
  else if (f[8] != "-") rcfail(l, "bad fixRounds")
  if (f[9] != "full" && f[9] != "partial" && f[9] != "none") rcfail(l, "bad verdict")
}

# the numbers of arm a over the issues it shares with arm b (b = 0: over its own issues), in sn (count), stok
# (tokens/issue, unrounded, or "?"), sfr (sum of fixRounds or "-"), svd ("<full>/<partial>/<none>") and the shared
# issues in sis[1..sn]
function rcstats(a, b,   k, i, tn, tc, fs, vf, vp, vn) {
  sn = 0; tn = 0; tc = 0; fs = 0; vf = 0; vp = 0; vn = 0
  for (k = 1; k <= ani[a]; k++) {
    i = ais[a, k]
    if (b && !((b, i) in atok)) continue
    sn++; sis[sn] = i
    if (atok[a, i] != "?" && (!b || atok[b, i] != "?")) { tn += atok[a, i]; tc++ }
    if (afr[a, i] != "-") fs += afr[a, i]
    if (avd[a, i] == "full") vf++
    else if (avd[a, i] == "partial") vp++
    else vn++
  }
  stok = tc ? tn / tc : "?"
  sfr = (arole[a] in hasrounds) ? rcnum(fs) : "-"
  svd = vf "/" vp "/" vn
}

# the result of candidate c against base b (decision 4), in cres; cn its shared issues, ctok its tokens/issue
function rcresult(c, b,   k, i, worse, sc, sb, x, j, t) {
  if (!b) { rcstats(c, 0); cn = 0; ctok = "?"; cfr = sfr; cvd = svd; cres = "too little data (0 issues)"; return }
  rcstats(c, b)
  cn = sn; ctok = stok; cfr = sfr; cvd = svd
  if (sn < 5) { cres = "too little data (" sn " issues)"; return }
  # the shared issues where the candidate's verdict is below the base's, ascending
  nw = 0
  for (k = 1; k <= sn; k++) {
    i = sis[k]
    if (vorder[avd[c, i]] < vorder[avd[b, i]]) { nw++; wl[nw] = i + 0 }
  }
  if (nw > 0) {
    for (x = 2; x <= nw; x++) { t = wl[x]; j = x - 1; while (j >= 1 && wl[j] > t) { wl[j + 1] = wl[j]; j-- } wl[j + 1] = t }
    cres = "worse: verdict on #" wl[1]
    for (x = 2; x <= nw; x++) cres = cres ", #" wl[x]
    return
  }
  if (arole[c] in hasrounds) {
    sc = 0; sb = 0
    for (k = 1; k <= sn; k++) { i = sis[k]; sc += afr[c, i]; sb += afr[b, i] }
    if (sc > sb) { cres = "worse: fix rounds " rcnum(sc) " against " rcnum(sb); return }
  }
  cres = "no worse"
}

# does arm x (tokens tx) take the place of the best arm so far (tokens tb)? fewer tokens, a number over "?"
function rcfewer(tx, tb) {
  if (tx == "?") return 0
  if (tb == "?") return 1
  return (tx + 0 < tb + 0)
}

# the default of role r by decision 5, among only the arms of its last trial whose model ranks at least minr (0: every
# arm), in dm[r], de[r] and dwhy[r]; returns 0 when no arm of the trial is left (then dm, de and dwhy are not set);
# with minr, below names the producers the first choice ranks below, for the pairing's part of the reason
function rcpick(r, minr, below,   t, rt, b, best, besttok, bestrank, nnw, nx, j, c, cr) {
  t = rlast[r]; rt = r SUBSEP t
  b = (rt in tbid) ? tbid[rt] : 0
  if (b && rcrank(amodel[b]) < minr) b = 0
  best = b; besttok = b ? btok[rt] : "?"; bestrank = b ? rcrank(amodel[b]) : 0
  nnw = 0; nx = 0
  for (j = 1; j <= tna[rt]; j++) {
    c = tcand[rt, j]
    if (cresult[c] != "no worse") continue
    cr = rcrank(amodel[c])
    if (cr < minr) { if (!nx) nx = cshared[c]; continue }
    nnw++
    if (!best || cr < bestrank || (cr == bestrank && rcfewer(ctoks[c], besttok))) { best = c; bestrank = cr; besttok = ctoks[c] }
  }
  if (!best) {
    if (minr) return 0
    dm[r] = sdm[r]; de[r] = sde[r]; dwhy[r] = "kept in " t ": no candidate is no worse on 5 issues or more"
    return 1
  }
  dm[r] = amodel[best]; de[r] = aeff[best]
  if (best == b) {
    # a no-worse candidate left out only by the pairing: say so, not that no candidate was no worse
    if (nnw == 0 && nx) { dwhy[r] = "kept in " t ": a candidate was no worse on " nx " issues, but it would rank below " below " (the reviewer pairing)"; return 1 }
    if (nnw == 0) dwhy[r] = "kept in " t ": no candidate is no worse on 5 issues or more"
    else dwhy[r] = "kept in " t ": the base has the fewest tokens of its rank"
  } else dwhy[r] = "changed in " t ": no worse than " amodel[tbid[rt]] " " aeff[tbid[rt]] " on " cshared[best] " issues"
  if (minr) dwhy[r] = dwhy[r] " (the pairing with " below ")"
  return 1
}

function rcrow(role, trial, arm, m, e, n, tok, fr, vd, res) {
  printf "%-14s %-13s %-10s %-7s %-7s %6s %13s %10s  %-8s  %s\n", role, trial, arm, m, e, n, tok, fr, vd, res
}

BEGIN {
  rcfile = ENVIRON["RC_FILE"]; rcname = rcfile
  sfile = ENVIRON["RC_SCHEMA"]
  rccheck = (ENVIRON["RC_CHECK"] == "1")
  rcexit = 0

  nroles = split("specWriter specReviewer tester implementer codeReviewer fixer worker retrospective", roles, " ")
  for (i = 1; i <= nroles; i++) ri[roles[i]] = i
  hasrounds["specWriter"] = 1; hasrounds["tester"] = 1; hasrounds["implementer"] = 1; hasrounds["fixer"] = 1
  vorder["none"] = 1; vorder["partial"] = 2; vorder["full"] = 3

  stext = json_read(sfile)
  if (!jread_ok) { print "models.sh: cannot read schema: " sfile > "/dev/stderr"; rcexit = 2; exit 2 }
  sroot = json_parse(stext)
  if (!sroot) { print "models.sh: " sfile ": " jerr > "/dev/stderr"; rcexit = 2; exit 2 }
  sprops = rch(rch(sroot, "properties"), "roles")
  sprops = rch(sprops, "properties")
  for (i = 1; i <= nroles; i++) {
    r = roles[i]
    n = rch(rch(rch(rch(sprops, r), "properties"), "model"), "default")
    sdm[r] = (n && jk[n] == "string" && jv[n] != "") ? jv[n] : "-"
    n = rch(rch(rch(rch(sprops, r), "properties"), "effort"), "default")
    sde[r] = (n && jk[n] == "string" && jv[n] != "") ? jv[n] : "-"
  }
  rk = rch(rch(rch(rch(rch(sroot, "properties"), "models"), "properties"), "ranking"), "default")
  if (rk && jk[rk] == "array") {
    for (i = 1; i <= jn[rk]; i++) {
      item = jc[rk, i]
      if (jk[item] != "string") continue
      n = split(jv[item], parts, "=")
      for (j = 1; j <= n; j++) if (parts[j] != "" && !(parts[j] in vrank)) vrank[parts[j]] = i
    }
  }

  # the file: every line checked before anything is printed
  header = "role\ttrial\tarm\tmodel\teffort\tissue\ttokens\tfixRounds\tverdict"
  l = 0; hdr = 0; nrows = 0; ntrials = 0; narms = 0
  while ((rc = (getline line < rcfile)) > 0) {
    l++
    sub(/\r$/, "", line)
    if (line == "" || substr(line, 1, 1) == "#") continue
    if (!hdr) { if (line != header) rcfail(1, "no header"); hdr = 1; continue }
    if (split(line, f, "\t") != 9) rcfail(l, "not 9 fields")
    rcfields(l)
    r = f[1]; t = f[2]; m = f[4]; e = f[5]; is = f[6]
    if ((r, t, m, e, is) in seen) rcfail(l, "repeated row")
    rt = r SUBSEP t
    me = m SUBSEP e
    if (f[3] == "base") {
      if ((rt in tbase) && tbase[rt] != me) rcfail(l, "two base arms in " t)
      if ((rt, me) in akind && akind[rt, me] == "candidate") rcfail(l, "candidate equals the base in " t)
    } else if ((rt in tbase) && tbase[rt] == me) rcfail(l, "candidate equals the base in " t)
    seen[r, t, m, e, is] = 1
    nrows++
    if (!(rt in tidx)) {
      ntrials++; tidx[rt] = ntrials
      rnt[r]++; rtr[r, rnt[r]] = t
      tna[rt] = 0
    }
    if (!((rt, me) in aid)) {
      narms++; a = narms; aid[rt, me] = a
      arole[a] = r; amodel[a] = m; aeff[a] = e; ani[a] = 0
      akind[rt, me] = f[3]
      if (f[3] == "candidate") { tna[rt]++; tcand[rt, tna[rt]] = a }
    }
    a = aid[rt, me]
    if (f[3] == "base") { tbase[rt] = me; tbid[rt] = a }
    ani[a]++; ais[a, ani[a]] = is
    atok[a, is] = f[7]; afr[a, is] = f[8]; avd[a, is] = f[9]
    rlast[r] = t
  }
  close(rcfile)
  if (rc < 0) { print "models.sh: cannot read comparison: " rcname > "/dev/stderr"; rcexit = 2; exit 2 }
  if (!hdr) rcfail(1, "no header")

  print "comparison: " rcname ", " nrows " rows, " ntrials " trials"
  if (nrows > 0) rcrow("role", "trial", "arm", "model", "effort", "issues", "tokens/issue", "fixRounds", "verdicts", "result")
  for (i = 1; i <= nroles; i++) {
    r = roles[i]
    for (k = 1; k <= rnt[r]; k++) {
      t = rtr[r, k]; rt = r SUBSEP t
      b = (rt in tbid) ? tbid[rt] : 0
      if (b) {
        rcstats(b, 0)
        btok[rt] = stok
        rcrow(r, t, "base", amodel[b], aeff[b], sn, (stok == "?" ? "?" : rcnum(int(stok + 0.5))), sfr, svd, "base")
      }
      for (j = 1; j <= tna[rt]; j++) {
        c = tcand[rt, j]
        rcresult(c, b)
        cresult[c] = cres; ctoks[c] = ctok; cshared[c] = cn
        rcrow(r, t, "candidate", amodel[c], aeff[c], cn, (ctok == "?" ? "?" : rcnum(int(ctok + 0.5))), cfr, cvd, cres)
      }
    }
  }

  # the default of every role (decision 5): the last trial of the role decides
  # first every role on its own (the producers' defaults are final here), then the reviewers under the pairing
  # (decision 6): only the arms whose model ranks at least as high as every producer the reviewer reviews
  for (i = 1; i <= nroles; i++) {
    r = roles[i]
    if (!(r in rlast)) { dm[r] = sdm[r]; de[r] = sde[r]; dwhy[r] = "not compared yet"; continue }
    rcpick(r, 0)
  }
  prods["specReviewer"] = "specWriter"; prods["codeReviewer"] = "implementer fixer"
  nbroken = 0
  for (i = 1; i <= nroles; i++) {
    r = roles[i]
    if (!(r in prods)) continue
    np = split(prods[r], pl, " ")
    minr = 0
    for (j = 1; j <= np; j++) if (rcrank(dm[pl[j]]) > minr) minr = rcrank(dm[pl[j]])
    if (rcrank(dm[r]) >= minr) continue
    # decision 5's first choice ranks below a producer: the producers it ranks below, for the suffix or the line
    below = ""
    for (j = 1; j <= np; j++) if (rcrank(dm[r]) < rcrank(dm[pl[j]])) below = below (below == "" ? "" : ", ") pl[j]
    if (!((r in rlast) && rcpick(r, minr, below))) { nbroken++; broken[nbroken] = r " below " below }
  }

  print ""
  print "defaults:"
  for (i = 1; i <= nroles; i++) { r = roles[i]; printf "%-14s %-7s %-7s %s\n", r, dm[r], de[r], dwhy[r] }
  if (nbroken == 0) print "pairings: ok"
  for (k = 1; k <= nbroken; k++) print "pairings: " broken[k]
  if (rccheck && nbroken > 0) rcexit = 1

  if (rccheck) {
    for (i = 1; i <= nroles; i++) {
      r = roles[i]
      if (dm[r] != sdm[r] || de[r] != sde[r]) {
        print "models.sh: roles." r ": the schema default is " sdm[r] " " sde[r] ", the comparison gives " dm[r] " " de[r] > "/dev/stderr"
        rcexit = 1
      }
    }
  }
  exit rcexit
}
