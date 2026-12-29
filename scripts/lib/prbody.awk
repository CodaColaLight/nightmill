# scripts/lib/prbody.awk - the computation of scripts/pr-body.sh (nightmill, iteration 119, #546). The rules are in
# docs/specs/iteration-119-pr-body-command.md, decisions 3 to 10; the implementer's launches in
# docs/specs/iteration-122-fewer-implementer-launches.md, decision 7. POSIX awk, run with LC_ALL=C.
#
#   MODE=add    the results file, then the entries (control characters but a tab already removed): the new results
#               file on standard output, or the stop line of decision 3 and exit 2
#   MODE=check  the results file: the facts the script needs ("fact<TAB><name><TAB><value>" lines), or the stop line
#               of decision 10 and exit 3
#   MODE=body   the results file: the body (decisions 4 to 9) on standard output
#   MODE=findings  the body of an open pull request: the facts and the open blocking lines of --findings, or the stop line
#               and exit 3 (docs/specs/iteration-150-one-more-run-rounds.md, decision 5)
#   MODE=granted   the round's entries, then the body of the open pull request: the new body, or the stop line and exit 3
#               (a round the body cannot take) or 2 (an entry of no known key or form)
#
# Variables (-v): ISSUE, SKILL (next|fix), BRANCH, N, C, P, M, LIST (the fields of line 1, "-" when absent), MAXR
# (review.maxFixRounds), MERGEFLAGS, BUDGET (the step budget's text, "" when no budget is set), LINE2 (the criteria or
# verdict line), DIFF (a file with the test's diff), DIFFPATHS (its paths, comma-separated), GPL (the most criteria per
# launch of the implementer, 1 to 6). MODE=findings and MODE=granted use ISSUE, PR (the pull request) and, for the second,
# SKILL (next|fix|spec).

function is_once(k) {
  return k ~ /^(title|model-tester|model-implementer|model-fixer|model-reviewer|implementer-tests|check|cause|fix|reproduced|fixer-result|lane|fast-test|dispute-set-aside|dispute-committed|resumed|manual|maintainer-asked|draft|note)$/
}
function is_many(k) {
  return k ~ /^(tester-criteria|tester-failing|implementer-criterion|implementer-test|new-check-step|fast-test-file|round|sent|review|answer|revised|unmet|dispute|withheld|resumed-test|resumed-stash|implementer-launch)$/
}
function is_k0(s) { return s ~ /^(0|[1-9]|[1-9][0-9]|[1-9][0-9][0-9])$/ }
function is_k1(s) { return s ~ /^([1-9]|[1-9][0-9]|[1-9][0-9][0-9])$/ }
function is_finding(s) { return s ~ /^- (blocking|advisory) [^ ]+:([0-9]+|-) ./ }
# first word and the rest of a value "<k> <rest>"; sets W1 and WR, returns 0 without a space
function split1(s,   i) {
  i = index(s, " ")
  if (i == 0) { W1 = s; WR = ""; return 0 }
  W1 = substr(s, 1, i - 1); WR = substr(s, i + 1); return 1
}
# the form of one entry's value (decision 3)
function valid(k, v) {
  if (v == "") return 0
  if (k == "round") return is_k1(v)
  if (k == "sent") { if (!split1(v)) return 0; return is_k1(W1) && is_finding(WR) }
  if (k == "review") {
    if (!split1(v) || !is_k0(W1) || WR == "") return 0
    if (substr(WR, 1, 2) == "- ") return is_finding(WR)
    return 1
  }
  if (k == "answer" || k == "revised") { if (!split1(v)) return 0; return is_k0(W1) && WR != "" }
  if (k == "implementer-criterion" || k == "implementer-test") return v ~ /^[1-9][0-9]?[0-9]?[0-9]? /
  if (k == "implementer-launch") return v == "none" || v ~ /^fix [1-9][0-9]?[0-9]?$/ || v ~ /^[1-9][0-9]?[0-9]?[0-9]?(,[1-9][0-9]?[0-9]?[0-9]?)*$/
  if (k == "reproduced") return v ~ /^(yes|no)$/
  if (k == "fixer-result") return v ~ /^(complete|partial|failed)$/
  if (k == "resumed") return v == "review" || v ~ /^[1-9][0-9]?[0-9]?[0-9]?$/
  if (k == "manual") return v ~ /^(done|not-needed|not-done) ./
  if (k == "withheld") return index(v, "Auto-merge is not enabled: ") == 1
  if (k == "draft") return index(v, "Auto-merge is not enabled: rebasing ") == 1
  if (k == "maintainer-asked") return v == "yes"
  if (k == "note") return v ~ /^The rest is filed as #[1-9][0-9]* \(.+\), a new story under the same epic\.$/
  if (k == "lane") {
    if (v == "Lane: fast (review.fastLane): one fixer wrote the regression test and the fix; no tester and no code review.") return 1
    if (v == "Lane: long: review.fastLane is not valid.") return 1
    if (v ~ /^Lane: long: priority .+ is not in review\.fastLane\.priorities\.$/) return 1
    if (v ~ /^Lane: long: left the fast lane: .+\. Its work is in the stash entry "Fast lane attempt for #[1-9][0-9]*: .+"\.$/) return 1
    if (v ~ /^Lane: long: left the fast lane: .+\. It left no work\.$/) return 1
    return 0
  }
  return 1
}

# --- reading the results file ---
function take(line,   i, k, v) {
  i = index(line, " ")
  if (i == 0) return
  k = substr(line, 1, i - 1); v = substr(line, i + 1)
  if (is_once(k)) { one[k] = v; has[k] = 1 }
  else if (is_many(k)) { n = ++cnt[k]; val[k, n] = v; has[k] = 1 }
}
function get(k) { return (k in one) ? one[k] : "" }

MODE == "findings" { sub(/\r$/, ""); B[++nb] = $0; next }
MODE == "granted" && FILENAME == ARGV[1] {
  sub(/\r$/, "")
  if ($0 == "" || stopped) next
  i = index($0, " ")
  k = (i > 0) ? substr($0, 1, i - 1) : $0
  v = (i > 0) ? substr($0, i + 1) : ""
  if (!is_granted(k) || !valid_granted(k, v)) {
    printf "Stopped: pr-body.sh: line %d of the entries is not \"<key> <value>\" of a key of a granted round: \"%s\". No body was written.\n", FNR, substr($0, 1, 80)
    stopped = 2
    next
  }
  if (k == "round" || k == "check" || k == "line" || k ~ /^model-/) { one[k] = v; has[k] = 1; times[k]++ }
  else take($0)
  next
}
MODE == "granted" { sub(/\r$/, ""); B[++nb] = $0; next }

MODE == "add" && FNR == NR { old[++nold] = $0; next }
MODE == "add" {
  line = $0
  if (line == "") next
  i = index(line, " ")
  k = (i > 0) ? substr(line, 1, i - 1) : line
  v = (i > 0) ? substr(line, i + 1) : ""
  if (i == 0 || !(is_once(k) || is_many(k)) || !valid(k, v)) {
    printf "Stopped: pr-body.sh: line %d of the entries is not \"<key> <value>\" of a known key: \"%s\". Nothing was added.\n", FNR, substr(line, 1, 80)
    bad = 1
    exit 2
  }
  new[++nnew] = line; newkey[nnew] = k
  if (is_once(k)) { lastonce[k] = nnew }
  next
}
MODE != "add" { if (FNR > 1) take($0); next }

END {
  if (MODE == "add") { if (!bad) add_out(); exit bad ? 2 : 0 }
  if (MODE == "findings") { if (!stopped) findings(); exit stopped ? 3 : 0 }
  if (MODE == "granted") { if (!stopped) granted(); exit stopped ? (stopped == 2 ? 2 : 3) : 0 }
  setup()
  if (MODE == "check") { check(); exit stopped ? 3 : 0 }
  body()
}

function add_out(   i, k, j) {
  print old[1]
  for (i = 2; i <= nold; i++) {
    j = index(old[i], " ")
    k = (j > 0) ? substr(old[i], 1, j - 1) : old[i]
    if (is_once(k) && (k in lastonce)) continue
    print old[i]
  }
  for (i = 1; i <= nnew; i++) {
    if (is_once(newkey[i]) && lastonce[newkey[i]] != i) continue
    print new[i]
  }
}

# --- the run (line 1), the reviews, the rounds ---
function setup(   i, a, nlist, k, kk, line) {
  maxr = MAXR + 0
  extra = maxr + 1
  # the run's criteria, ascending
  nrun = 0
  if (SKILL == "next") {
    if (P != "-") {
      if (LIST != "none") {
        nlist = split(LIST, a, ",")
        for (k = 1; k <= C + 0; k++) for (i = 1; i <= nlist; i++) if (a[i] + 0 == k) { run[++nrun] = k; inrun[k] = 1 }
      }
    } else {
      for (k = 1; k <= C + 0; k++) { run[++nrun] = k; inrun[k] = 1 }
    }
  }
  resumed = get("resumed")
  fresh = (resumed == "")
  fast = (SKILL == "fix" && index(get("lane"), "Lane: fast") == 1)
  # the implementer's lines, last per <k>
  for (i = 1; i <= cnt["implementer-criterion"]; i++) { split1(val["implementer-criterion", i]); icrit[W1 + 0] = WR }
  for (i = 1; i <= cnt["implementer-test"]; i++) { split1(val["implementer-test", i]); itest[W1 + 0] = WR }
  # the reviews: their <k> ascending
  nrev = 0
  for (i = 1; i <= cnt["review"]; i++) {
    split1(val["review", i]); kk = W1 + 0; line = WR
    if (!(kk in revseen)) { revseen[kk] = 1; revk[++nrev] = kk }
    rn = ++revcnt[kk]; revline[kk, rn] = line
  }
  sortn(revk, nrev)
  lastrev = (nrev > 0) ? revk[nrev] : -1
  # the rounds
  for (i = 1; i <= cnt["round"]; i++) roundseen[val["round", i] + 0] = 1
}
function sortn(arr, n,   i, j, t) {
  for (i = 2; i <= n; i++) { t = arr[i]; for (j = i - 1; j >= 1 && arr[j] > t; j--) arr[j + 1] = arr[j]; arr[j + 1] = t }
}
# the counts of review <k>: HB, HA (1 when its Blocking: or Advisory: line is there), RB, RA (their values, a number
# written in decimal), NB, NA (the finding lines)
function revcounts(kk,   i, l) {
  HB = 0; HA = 0; RB = ""; RA = ""; NB = 0; NA = 0
  for (i = 1; i <= revcnt[kk]; i++) {
    l = revline[kk, i]
    if (index(l, "Blocking: ") == 1 && !HB) { HB = 1; RB = decimal(substr(l, 11)) }
    else if (index(l, "Advisory: ") == 1 && !HA) { HA = 1; RA = decimal(substr(l, 11)) }
    else if (index(l, "- blocking ") == 1) NB++
    else if (index(l, "- advisory ") == 1) NA++
  }
}
# decimal <s>: a count of digits without its leading zeros, any other text as written
function decimal(s) { return s ~ /^[0-9]+$/ ? (s + 0) "" : s }
function notested(line,   i) {
  i = index(line, "-> ")
  return i > 0 && index(substr(line, i + 3), "not tested") == 1
}
function lead(line) { return line ~ /^[1-9][0-9]*\. / ? substr(line, 1, index(line, ".") - 1) + 0 : -1 }

# --- decision 10 ---
function need(k) { if (!(k in has)) { if (!(k in missing)) { missing[k] = 1; nmiss++ } } }
function stop(what) {
  printf "Stopped: pr-body.sh: the results of #%s are not complete: %s. No body was written.\n", ISSUE, what
  stopped = 1
}
function check(   i, k, order, no, names, kk, line, n) {
  nmiss = 0
  if (SKILL == "next") {
    if (P != "-" && P + 0 < M + 0) need("title")
    if (resumed == "review") {
      need("model-reviewer"); need("check"); need("manual")
    } else {
      need("model-implementer"); need("model-reviewer"); need("check"); need("manual")
      if (fresh && nrun > 0) {
        need("model-tester"); need("tester-criteria")
        for (i = 1; i <= cnt["tester-criteria"]; i++) {
          line = val["tester-criteria", i]
          kk = lead(line)
          if (notested(line) && !(kk in itest)) { missing["implementer-test"] = 1; nmiss++ }
        }
      }
      for (i = 1; i <= nrun; i++) {
        if (!fresh && run[i] < resumed + 0) continue
        if (!(run[i] in icrit)) { if (!("implementer-criterion" in missing)) { missing["implementer-criterion"] = 1; nmiss++ } }
      }
    }
    if (!(0 in revseen)) { if (!("review" in missing)) { missing["review"] = 1; nmiss++ } }
  } else if (fast) {
    need("lane"); need("model-fixer"); need("fast-test"); need("fast-test-file"); need("cause"); need("fix")
    need("check"); need("manual"); need("reproduced"); need("fixer-result")
  } else {
    need("model-tester"); need("model-fixer"); need("model-reviewer"); need("tester-criteria"); need("tester-failing")
    need("cause"); need("fix"); need("check"); need("manual"); need("reproduced"); need("fixer-result")
    if (!(0 in revseen)) { if (!("review" in missing)) { missing["review"] = 1; nmiss++ } }
  }
  if (nmiss > 0) {
    no = split("title model-tester model-implementer model-fixer model-reviewer tester-criteria tester-failing implementer-criterion implementer-test implementer-launch implementer-tests check new-check-step cause fix reproduced fixer-result lane fast-test fast-test-file round sent review answer revised unmet dispute dispute-set-aside dispute-committed resumed resumed-test resumed-stash manual maintainer-asked withheld draft note", order, " ")
    names = ""
    for (i = 1; i <= no; i++) if (order[i] in missing) names = names (names == "" ? "" : ", ") order[i]
    printf "Stopped: pr-body.sh: the results of #%s lack %s. No body was written.\n", ISSUE, names
    stopped = 1
    return
  }
  # 1. the fast lane
  if (fast) {
    n = split("review round sent dispute model-tester tester-criteria tester-failing", order, " ")
    for (i = 1; i <= n; i++) if (order[i] in has) { stop("the fast lane has a " order[i] " entry"); return }
  }
  # 2. a round past the extra round
  for (i = 1; i <= cnt["round"]; i++)
    if (val["round", i] + 0 > extra) { stop("round " (val["round", i] + 0) " is past the extra round, round " extra); return }
  # 3, 4. sent and answer without their round
  for (i = 1; i <= cnt["sent"]; i++) {
    split1(val["sent", i]); kk = W1 + 0
    if (!(kk in roundseen)) { stop("sent " kk " has no round " kk); return }
  }
  for (i = 1; i <= cnt["answer"]; i++) {
    split1(val["answer", i]); kk = W1 + 0
    if (!(kk in roundseen)) { stop("answer " kk " has no round " kk); return }
  }
  # 5 to 8. the reviews, from the lowest <k>
  for (i = 1; i <= nrev; i++) {
    kk = revk[i]
    revcounts(kk)
    if (!HB) { stop("review " kk " has no Blocking: line"); return }
    if (!HA) { stop("review " kk " has no Advisory: line"); return }
    if (RB != NB "") { stop("review " kk " says Blocking: " RB " and has " NB " blocking lines"); return }
    if (RA != NA "") { stop("review " kk " says Advisory: " RA " and has " NA " advisory lines"); return }
  }
  # 9, 10. the tester's Criteria lines
  if (SKILL == "next" && fresh && cnt["tester-criteria"] > 0) {
    if (cnt["tester-criteria"] != nrun) { stop("tester-criteria has " cnt["tester-criteria"] " lines, expected " nrun); return }
    for (i = 1; i <= nrun; i++)
      if (index(val["tester-criteria", i], run[i] ". ") != 1) { stop("tester-criteria line " i " does not begin \"" run[i] ". \""); return }
  }
  if (SKILL == "fix" && !fast && cnt["tester-criteria"] > 1) { stop("tester-criteria has " cnt["tester-criteria"] " lines, expected 1"); return }
  # the facts the script needs
  printf "fact\tfast\t%s\n", fast ? "yes" : "no"
  printf "fact\treproduced\t%s\n", get("reproduced")
  printf "fact\tfixer-result\t%s\n", get("fixer-result")
  printf "fact\ttitle\t%s\n", get("title")
  for (i = 1; i <= cnt["fast-test-file"]; i++) printf "fact\tfast-test-file\t%s\n", val["fast-test-file", i]
}

# --- the body (decisions 4 to 9) ---
function block(text) { if (text == "") return; out = out (out == "" ? "" : "\n\n") text }
function addl(s, line) { return s (s == "" ? "" : "\n") line }
function body(   b, i, line, kk, mt, lines, withheld, nwh, manual, mk, mtext, merge, a, x, y) {
  out = ""
  # the withheld lines of decision 9, the manual one marked
  nwh = 0; manualwh = 0
  if (SKILL == "next") {
    if (!full_criteria(LINE2)) wh[++nwh] = "Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line)."
  } else if (LINE2 != "Verdict: reproduced yes, fixed verified") {
    wh[++nwh] = "Auto-merge is not enabled: the fix is not verified (see the Verdict line)."
  }
  if (!fast && lastrev >= 0) { revcounts(lastrev); if (NB > 0) wh[++nwh] = "Auto-merge is not enabled: blocking review findings are still open (see Review)." }
  if (!fast && cnt["dispute"] > 0) wh[++nwh] = "Auto-merge is not enabled: a dispute over the tester's tests is still open (see Disputed tests)."
  manual = get("manual")
  split1(manual); mk = W1; mtext = WR
  if (mk == "not-done") { wh[++nwh] = "Auto-merge is not enabled: the manual check is not done (see How verified)."; manualwh = 1 }
  for (i = 1; i <= cnt["withheld"]; i++) wh[++nwh] = val["withheld", i]
  merge = (mk == "not-done" && nwh == manualwh && !("maintainer-asked" in has))

  block(get("draft"))
  if (SKILL == "next") {
    if (P != "-" && P + 0 < M + 0) block("Part of #" ISSUE " (part " P " of " M ").")
    else block("Closes #" ISSUE)
    if (resumed == "review") {
      b = "Written by the implementer role in an earlier run that did not finish; resumed by /next at the code review."
      if ("model-implementer" in has) b = b "\nFix rounds by the implementer role on " get("model-implementer") "."
      block(b)
    } else if (resumed != "") {
      block("Written by the implementer role on " get("model-implementer") ", criteria before " resumed " in an earlier run that stopped at a checkpoint.")
    } else {
      block("Written by the implementer role on " get("model-implementer") ".")
    }
    block(LINE2)
    block(get("note"))
    block("## How verified")
    b = ""
    if (fresh && nrun > 0) {
      b = "Tests written first by the tester role on " get("model-tester") ", failing before the code:"
      for (i = 1; i <= cnt["tester-criteria"]; i++) {
        line = val["tester-criteria", i]
        kk = lead(line)
        if (notested(line)) line = line "; tested by the implementer: " itest[kk]
        b = addl(b, "- " line)
      }
    } else if (!fresh) {
      if (resumed == "review") b = "Resumed by /next at the code review; the earlier run's tester result is not known. Tests on the branch:"
      else b = "Resumed by /next at criterion " resumed " of " C "; the earlier run's tester result is not known. Tests on the branch:"
      for (i = 1; i <= cnt["resumed-test"]; i++) b = addl(b, "- " val["resumed-test", i])
    }
    for (i = 1; i <= cnt["tester-failing"]; i++) {
      line = val["tester-failing", i]
      if (index(line, ": fails: ") == 0 || index(line, ": fails for another reason: ") > 0 || index(line, ": passes: ") > 0)
        b = addl(b, "- not failing as expected: " line)
    }
    for (i = 1; i <= cnt["unmet"]; i++) {
      line = val["unmet", i]
      x = line; y = ""
      if (match(line, / [^ ]+$/)) { x = substr(line, 1, RSTART - 1); y = substr(line, RSTART + 1) }
      b = addl(b, "- not committed: criterion not met: " x " (criterion " y ")")
    }
    b = derived(b)
    for (i = 1; i <= nrun; i++) if (run[i] in icrit) b = addl(b, "- Implementer, criterion " run[i] ": " icrit[run[i]])
    b = launches(b)
    if ("implementer-tests" in has) b = addl(b, "- Implementer's tests: " get("implementer-tests"))
    b = addl(b, "- Check: " get("check"))
    if (BUDGET != "") {
      for (i = 1; i <= cnt["new-check-step"]; i++) {
        line = val["new-check-step", i]
        x = line; y = ""
        if (match(line, / [^ ]+$/)) { x = substr(line, 1, RSTART - 1); y = substr(line, RSTART + 1) }
        b = addl(b, "- New check step " x ": " y " (step budget " BUDGET ")")
      }
    }
    for (i = 1; i <= cnt["resumed-stash"]; i++) b = addl(b, "- set aside by an earlier run: stash \"" val["resumed-stash", i] "\"")
    block(b)
  } else {
    block("Fixes #" ISSUE)
    block("Fixed by the fixer role on " get("model-fixer") ".")
    block(get("lane"))
    block(LINE2)
    block("## Cause"); block(get("cause"))
    block("## Fix"); block(get("fix"))
    block("## How verified")
    if (fast) {
      block("Reproduced first by the fixer role on " get("model-fixer") " in the fast lane, failing before the fix:\n- " get("fast-test"))
    } else {
      b = "Reproduced first by the tester role on " get("model-tester") ", failing before the fix:"
      for (i = 1; i <= cnt["tester-criteria"]; i++) b = addl(b, "- " val["tester-criteria", i])
      for (i = 1; i <= cnt["tester-failing"]; i++) b = addl(b, "- " val["tester-failing", i])
      block(b)
    }
    block(diffblock())
    b = derived("")
    b = addl(b, "- Check: " get("check"))
    block(b)
  }
  # the manual check
  if (mk == "done") b = "Manual check: done: " mtext
  else if (mk == "not-needed") b = "Manual check: not needed: " mtext
  else {
    b = "Manual check: not done: " mtext
    if (merge) b = b "\nMerge after the manual check: gh pr merge " BRANCH " " MERGEFLAGS
  }
  block(b)
  if (!fast) { review(); disputes() }
  b = ""
  for (i = 1; i <= nwh; i++) b = addl(b, wh[i])
  block(b)
  printf "%s\n", out
}
# the implementer's launches (iteration 122, decision 7): one line, only with an implementer-launch entry
function launches(b,   i, a, f) {
  if (cnt["implementer-launch"] == 0) return b
  a = 0; f = 0
  for (i = 1; i <= cnt["implementer-launch"]; i++) {
    if (index(val["implementer-launch", i], "fix ") == 1) f++; else a++
  }
  return addl(b, "- Implementer launches" (fresh ? "" : " in this run") ": " (a + f) " (" a " for the criteria, at most " GPL " criteria per launch; " f " in fix rounds)")
}
# the lines derived from the tester's answers (both skills)
function derived(b,   i) {
  for (i = 1; i <= cnt["revised"]; i++) { split1(val["revised", i]); b = addl(b, "- revised by the tester after a dispute in fix round " W1 ": " WR) }
  for (i = 1; i <= cnt["answer"]; i++) { split1(val["answer", i]); b = addl(b, "- tester's answer to the code review in fix round " W1 ": " WR) }
  return b
}
# a Criteria met line of <n> of <n>, with or without the part's words, no "; not met:"
function full_criteria(l,   x, y, r) {
  if (l !~ /^Criteria met: [0-9]+ of [0-9]+( in part [1-9] of [1-9])?$/) return 0
  r = substr(l, 15)
  x = substr(r, 1, index(r, " ") - 1) + 0
  r = substr(r, index(r, " of ") + 4)
  y = (index(r, " ") > 0 ? substr(r, 1, index(r, " ") - 1) : r) + 0
  return x == y
}
function diffblock(   n, l, t, ok) {
  n = 0; t = ""
  while ((ok = (getline l < DIFF)) > 0) { n++; t = t "\n" l }
  close(DIFF)
  if (n > 60) {
    t = DIFFPATHS; gsub(/,/, ", ", t)
    return "The test's diff is longer than 60 lines: see " t " in the change."
  }
  return "```diff" t "\n```"
}
function review(   b, i, kk, loc, file, text, key, nf, f, j, t, fixed, opened, last, p) {
  b = "- Reviewer: codeReviewer role on " get("model-reviewer")
  if (SKILL == "next") {
    if ("model-implementer" in has) b = addl(b, "- Author: implementer role on " get("model-implementer"))
    else b = addl(b, "- Author: implementer role on not known (resumed run)")
  } else {
    b = addl(b, "- Author: fixer role on " get("model-fixer"))
  }
  r = 0
  for (kk = 1; kk <= maxr; kk++) if (kk in roundseen) r++
  b = addl(b, "- Fix rounds used: " r " of " maxr)
  if (extra in roundseen) b = addl(b, "- Extra rounds used: 1 of 1, accepted by the maintainer")
  # the last review's blocking findings, by file and text
  if (lastrev >= 0) {
    revcounts(lastrev)
    for (i = 1; i <= revcnt[lastrev]; i++) {
      t = revline[lastrev, i]
      if (index(t, "- blocking ") == 1) openkey[fkey(substr(t, 12))] = 1
    }
  }
  # the fixed findings: each file and text once, with its last round
  nf = 0
  for (i = 1; i <= cnt["sent"]; i++) {
    split1(val["sent", i]); kk = W1 + 0; t = substr(WR, 3)
    key = fkey(substr(WR, 12))
    if (key in openkey) continue
    if (!(key in fidx)) fidx[key] = ++nf
    j = fidx[key]; fk[j] = kk; ft[j] = t; fpos[j] = i
  }
  b = addl(b, "- Findings fixed: " nf)
  b = addl(b, "- Findings still open: " (lastrev >= 0 ? NB : 0) " blocking, " (lastrev >= 0 ? NA : 0) " advisory")
  block("## Review")
  block(b)
  fixed = ""
  for (kk = 1; kk <= extra; kk++) {
    for (p = 1; p <= cnt["sent"]; p++)
      for (j = 1; j <= nf; j++)
        if (fk[j] == kk && fpos[j] == p) fixed = addl(fixed, (kk == extra ? "fixed in the extra round: " : "fixed in round " kk ": ") ft[j])
  }
  block(fixed)
  opened = ""
  if (lastrev >= 0)
    for (i = 1; i <= revcnt[lastrev]; i++) {
      t = revline[lastrev, i]
      if (index(t, "- blocking ") == 1 || index(t, "- advisory ") == 1) opened = addl(opened, t)
    }
  block(opened)
}
# fkey <location and text>: the file (before the last ":" of the location) and the text
function fkey(s,   i, loc, rest, file) {
  i = index(s, " ")
  loc = (i > 0) ? substr(s, 1, i - 1) : s
  rest = (i > 0) ? substr(s, i + 1) : ""
  file = loc
  if (match(loc, /:[^:]*$/)) file = substr(loc, 1, RSTART - 1)
  return file "\t" rest
}
function disputes(   b, i) {
  if (cnt["dispute"] == 0) return
  block("## Disputed tests")
  b = "- Disputes still open: " cnt["dispute"]
  for (i = 1; i <= cnt["dispute"]; i++) b = addl(b, "- disputed " val["dispute", i])
  if ("dispute-set-aside" in has) b = addl(b, "- set aside, not committed: " get("dispute-set-aside"))
  if ("dispute-committed" in has) b = addl(b, "- committed as it was, disputed: " get("dispute-committed"))
  block(b)
}

# --- the body of an open pull request (iteration 150, #712, decision 5) ---
function is_granted(k) { return k ~ /^(round|sent|answer|review|check|model-producer|model-reviewer|line)$/ }
function valid_granted(k, v) {
  if (v == "") return 0
  if (k == "sent") return valid(k, v) && split1(v) && index(WR, "- blocking ") == 1
  if (k == "line") {
    if (index(v, "Verdict: ") == 1) return is_verdict(v)
    return v ~ /^Criteria met: [0-9]+ of [0-9]+( in part [1-9] of [1-9])?(; not met: [0-9]+(, [0-9]+)*)?$/
  }
  if (k ~ /^model-/ || k == "check") return 1
  return valid(k, v)
}
function is_verdict(l) { return l == "Verdict: reproduced yes, fixed verified" || l == "Verdict: reproduced yes, fixed partial" }
# an Answers line of the tester, "<test name> (<file>): stands: <why>"; the first of the two words decides
function is_stands(s,   i, j) {
  i = index(s, "): stands: "); j = index(s, "): revised: ")
  return i > 0 && (j == 0 || i < j)
}
function is_fixed(l) { return l ~ /^fixed in (round [0-9]+|the extra round|granted round [0-9]+): blocking / }
function is_open(l) { return index(l, "- blocking ") == 1 || index(l, "- advisory ") == 1 }
function is_withheld(l) { return index(l, "Auto-merge is not enabled: ") == 1 }
function refuse(what) {
  if (!stopped) printf "Stopped: pr-body.sh: the body of PR #%s cannot be used for a granted round of #%s: %s. No body was written.\n", PR, ISSUE, what
  stopped = 1
}
# number <line> <prefix> <rest>: the number between the prefix and a text that begins with <rest>, -1 in any other form
function number(l, prefix, rest,   s, d) {
  s = substr(l, length(prefix) + 1)
  if (!match(s, /^[0-9]+/) || RLENGTH > 6) return -1
  d = substr(s, 1, RLENGTH) + 0
  s = substr(s, RLENGTH + 1)
  return (rest == "" ? s == "" : index(s, rest) == 1) ? d : -1
}
# scan: what the body says: rs and re (the lines of "## Review" and of its end, 0 without one), usedr, usedx and usedg (the
# fix, extra and granted rounds), nblock (its open blocking lines), ndisp, stands, vline
function scan(   i, l, sec, in_disp, nfx, nadv, cf, co, ca) {
  rs = 0; re = 0; usedr = 0; usedx = 0; usedg = 0; nblock = 0; ndisp = 0; stands = 0; vline = ""
  nfx = 0; nadv = 0; cf = -1; co = -1; ca = -1; sec = 0; in_disp = 0
  for (i = 1; i <= nb; i++) {
    l = B[i]
    if (index(l, "Verdict: ") == 1) {
      if (vline != "") { refuse("it has more than one line that begins \"Verdict: \""); return }
      if (!is_verdict(l)) { refuse("its verdict line is not one of an open pull request"); return }
      vline = l
    }
    if (index(l, "- tester's answer to the code review in fix round ") == 1 && is_stands(l)) stands = 1
    if (l == "## Review") {
      if (rs) { refuse("it has the section \"## Review\" twice"); return }
      rs = i; sec = 1; in_disp = 0; continue
    }
    if (l ~ /^## /) { if (sec) { re = i - 1; sec = 0 }; in_disp = (l == "## Disputed tests"); continue }
    if (in_disp && index(l, "- disputed ") == 1) ndisp++
    if (!sec) continue
    if (is_withheld(l)) { re = i - 1; sec = 0; continue }
    if (is_open(l)) { if (index(l, "- blocking ") == 1) { nblock++; openl[nblock] = l } else nadv++ }
    else if (is_fixed(l)) nfx++
    else if (index(l, "- Fix rounds used: ") == 1) { seen["r"]++; usedr = number(l, "- Fix rounds used: ", " of ") }
    else if (index(l, "- Extra rounds used: ") == 1) { seen["x"]++; usedx = number(l, "- Extra rounds used: ", " of 1") }
    else if (index(l, "- Granted rounds used: ") == 1) { seen["g"]++; usedg = number(l, "- Granted rounds used: ", ", ") }
    else if (index(l, "- Findings fixed: ") == 1) { seen["f"]++; cf = number(l, "- Findings fixed: ", "") }
    else if (index(l, "- Findings still open: ") == 1) {
      seen["o"]++
      co = number(l, "- Findings still open: ", " blocking, ")
      if (co >= 0) ca = number(l, "- Findings still open: " substr(l, 24, index(substr(l, 24), " ") - 1) " blocking, ", " advisory")
    }
  }
  if (!rs) return
  if (sec) re = nb
  if (seen["r"] != 1 || seen["f"] != 1 || seen["o"] != 1 || seen["x"] > 1 || seen["g"] > 1) refuse("its section \"## Review\" does not have each count line once")
  else if (usedr < 0 || usedx < 0 || usedg < 0 || cf < 0 || co < 0 || ca < 0) refuse("a count line of its section \"## Review\" has another form")
  else if (cf != nfx) refuse("it says Findings fixed: " cf " and has " nfx " fixed lines")
  else if (co != nblock) refuse("it says " co " blocking and has " nblock " blocking lines")
  else if (ca != nadv) refuse("it says " ca " advisory and has " nadv " advisory lines")
}
function findings(   i) {
  scan()
  if (stopped) return
  printf "round\t%d\ngranted\t%d\nblocking\t%d\ndisputes\t%d\nstands\t%s\nverdict\t%s\n", usedr + usedx + usedg + 1, usedg, nblock, ndisp, (stands ? "yes" : "no"), (vline == "" ? "none" : vline)
  for (i = 1; i <= nblock; i++) print openl[i]
}
function unfit(what) { printf "Stopped: pr-body.sh: the granted round of #%s: %s. No body was written.\n", ISSUE, what; stopped = 1 }
# check_granted: the entries fit the skill, the body and each other
function check_granted(   i, k, kk, n, w, name) {
  kk = usedr + usedx + usedg + 1
  if (!rs) { refuse("it has no section \"## Review\""); return }
  if (get("round") == "") { unfit("the entries have no round"); return }
  for (k in times) if (times[k] > 1) { unfit("the entries have more than one " k); return }
  if (get("round") + 0 != kk) { unfit("round " get("round") " is not the next one of PR #" PR ", round " kk); return }
  n = split("sent answer review", name, " ")
  for (w = 1; w <= n; w++)
    for (i = 1; i <= cnt[name[w]]; i++) {
      split1(val[name[w], i])
      if (W1 + 0 != kk) { unfit(name[w] " " W1 " is not of round " kk); return }
    }
  if (cnt["review"] == 0) { unfit("the entries have no review"); return }
  if (!("model-reviewer" in has)) { unfit("the entries have no model-reviewer"); return }
  for (i = 1; i <= cnt["review"]; i++) { split1(val["review", i]); revline[kk, ++revcnt[kk]] = WR }
  revcounts(kk)
  if (!HB || !HA) { unfit("the review has no " (HB ? "Advisory: " : "Blocking: ") "line"); return }
  if (RB != NB "" || RA != NA "") { unfit("the review's counts differ from its finding lines"); return }
  if (SKILL == "spec") {
    if ("check" in has || cnt["answer"] > 0 || "line" in has) { unfit("a round of /spec has no check, no answer and no line"); return }
    if (!("model-producer" in has)) unfit("the entries have no model-producer")
    return
  }
  if (("model-producer" in has) != ("check" in has)) { unfit("model-producer and check come together"); return }
  if (!("model-producer" in has)) {
    if (cnt["answer"] == 0) { unfit("the entries have no model-producer and no answer"); return }
    for (i = 1; i <= cnt["answer"]; i++) if (!is_stands(val["answer", i])) { unfit("the entries have no model-producer, and an answer is not stands:"); return }
  }
  if (index(get("line"), SKILL == "next" ? "Criteria met: " : "Verdict: ") != 1) unfit("the entries have no " (SKILL == "next" ? "criteria" : "verdict") " line")
}
function put(l) { O[++no] = l }
function gap() { if (no > 0 && O[no] != "") put("") }
function granted(   i, j, l, kk, g, producer, reviewer, gl, hv, at, last, nl, start, key, nfix, first, para, head, done, group, full, own, t) {
  scan()
  if (stopped) return
  check_granted()
  if (stopped) return
  kk = usedr + usedx + usedg + 1; g = usedg + 1
  producer = (SKILL == "next") ? "implementer" : (SKILL == "fix") ? "fixer" : "specWriter"
  reviewer = (SKILL == "spec") ? "specReviewer" : "codeReviewer"
  # the lines before the section: the given line in the place of the old one, the round's lines before the manual check
  if (SKILL != "spec") {
    start = (SKILL == "next") ? "Criteria met: " : "Verdict: "
    for (i = 1; i < rs; i++) {
      if (index(B[i], start) == 1) { at = i; nl++ }
      if (B[i] == "## How verified" && !hv) hv = i
      if (hv && !last && index(B[i], "Manual check: ") == 1) last = i
    }
    if (nl != 1) { refuse("it does not have one line that begins \"" start "\""); return }
    if (!hv) { refuse("it has no section \"## How verified\""); return }
    if (!last) for (last = hv + 1; last < rs && B[last] !~ /^## /; last++) ;
    for (last--; last > hv && B[last] == ""; last--) ;
    B[at] = get("line")
  }
  for (i = 1; i <= rs; i++) {
    put(B[i])
    if (SKILL == "spec" || i != last) continue
    if (index(B[i], "- ") != 1) put("")
    put("- Granted round " g ": check: " ("check" in has ? get("check") : "not run: no " producer " ran in this round"))
    for (j = 1; j <= cnt["answer"]; j++) { split1(val["answer", j]); put("- tester's answer to the code review in fix round " kk ": " WR) }
  }
  # the findings: fixed are the sent ones that the review does not repeat with the same file and text
  for (i = 1; i <= revcnt[kk]; i++) if (index(revline[kk, i], "- blocking ") == 1) openkey[fkey(substr(revline[kk, i], 12))] = 1
  nfix = 0
  for (i = rs + 1; i <= re; i++) if (is_fixed(B[i])) fixedl[++nfix] = B[i]
  for (i = 1; i <= cnt["sent"]; i++) {
    split1(val["sent", i]); key = fkey(substr(WR, 12))
    if (key in openkey || key in fidx) continue
    fidx[key] = 1
    fixedl[++nfix] = "fixed in granted round " g ": " substr(WR, 3)
  }
  gl = "- Granted rounds used: " g ", each granted by the maintainer; the last " \
    ("model-producer" in has ? "by the " producer " role on " get("model-producer") : "with the tester's answers only") \
    ", reviewed by the " reviewer " role on " get("model-reviewer")
  # the section: its paragraphs without the finding lines; the finding lines follow the paragraph with the counts
  gap()
  head = 0; done = 0
  for (i = rs + 1; i <= re + 1; i++) {
    l = (i <= re) ? B[i] : ""
    if (l == "") {
      if (head && !done) { section_findings(kk, nfix); done = 1 }
      gap()
      continue
    }
    if (is_open(l) || is_fixed(l) || index(l, "- Granted rounds used: ") == 1) continue
    if (index(l, "- Findings fixed: ") == 1) l = "- Findings fixed: " nfix
    if (index(l, "- Findings still open: ") == 1) { l = "- Findings still open: " NB " blocking, " NA " advisory"; head = 1 }
    put(l)
    if (index(l, usedx > 0 ? "- Extra rounds used: " : "- Fix rounds used: ") == 1) put(gl)
  }
  # the lines that withhold auto-merge: the one on the criteria or the verdict and the one on the findings as they are now
  own["c"] = "Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line)."
  own["v"] = "Auto-merge is not enabled: the fix is not verified (see the Verdict line)."
  own["b"] = "Auto-merge is not enabled: blocking review findings are still open (see Review)."
  nl = 0
  full = (SKILL == "spec") || (SKILL == "next" ? full_criteria(get("line")) : get("line") == "Verdict: reproduced yes, fixed verified")
  if (!full) group[++nl] = own[SKILL == "next" ? "c" : "v"]
  if (NB > 0) group[++nl] = own["b"]
  for (i = re + 1; i <= nb; i++)
    if (is_withheld(B[i]) && B[i] != own["c"] && B[i] != own["v"] && B[i] != own["b"]) group[++nl] = B[i]
  done = 0
  for (i = re + 1; i <= nb; i++) {
    if (B[i] == "") { gap(); continue }
    if (!is_withheld(B[i])) { put(B[i]); continue }
    if (!done) { for (j = 1; j <= nl; j++) put(group[j]); done = 1 }
  }
  if (!done && nl > 0) { gap(); for (j = 1; j <= nl; j++) put(group[j]) }
  while (no > 0 && O[no] == "") no--
  for (i = 1; i <= no; i++) print O[i]
}
function section_findings(kk, nfix,   i) {
  if (nfix > 0) gap()
  for (i = 1; i <= nfix; i++) put(fixedl[i])
  if (NB + NA > 0) gap()
  for (i = 1; i <= revcnt[kk]; i++) if (is_open(revline[kk, i])) put(revline[kk, i])
}
