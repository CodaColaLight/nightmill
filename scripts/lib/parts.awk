# scripts/lib/parts.awk - the computation of scripts/parts.sh (iteration 82, #368). POSIX awk, run with LC_ALL=C.
# Variables: MODE (spec or scan).
#   MODE=spec reads a spec on its input and prints "parts <m>" and one "part TAB <k> TAB <list> TAB <what>" per part,
#     or one line "error TAB <reason>" and exits 1 (decisions 1 and 2 of docs/specs/iteration-82-split-story-prs.md).
#     CRITERIA, when not empty, is the count of the issue's acceptance criteria.
#   MODE=scan reads a stream of texts: "text TAB <where-prefix>" starts a text ("the title", "the body" or
#     "commit <hash>"), every "line TAB <text>" is its next line. It prints one "parts: closing keyword in <where>:
#     "<text>"" per hit and exits 1, or exits 0 without output (decision 4). ISSUE is the issue number.

# ---- spec ----
function spec_line(line,   k, rest, i, what, list) {
  if (line !~ /^[1-9]\. /) return 0
  k = substr(line, 1, 1) + 0
  rest = substr(line, 4)
  i = index(rest, " (criteria ")
  if (i < 2) return 0
  what = substr(rest, 1, i - 1)
  list = substr(rest, i + 11)
  if (what !~ /[^ \t]/ || index(what, "(criteria ") > 0) return 0
  if (list !~ /\)$/) return 0
  list = substr(list, 1, length(list) - 1)
  if (list != "none" && list !~ /^[1-9][0-9]*(, [1-9][0-9]*)*$/) return 0
  np++
  pk[np] = k; plist[np] = list; pwhat[np] = what
  return 1
}

function spec_end(   i, j, n, a, c, seen) {
  if (heads > 1) { print "error\tthe heading \"## Pull requests\" appears more than once"; exit 1 }
  if (heads == 0) { print "parts 1"; exit 0 }
  if (bad) { print "error\tline " bad " is not \"<k>. <what> (criteria <list>)\""; exit 1 }
  if (np == 0) { print "error\tthe section has no part line"; exit 1 }
  if (np < 2 || np > 9) { print "error\tit has " np " parts, not 2 to 9"; exit 1 }
  for (i = 1; i <= np; i++) if (pk[i] != i) { print "error\tthe parts are not numbered 1 to " np " in order"; exit 1 }
  if (CRITERIA != "") {
    c = CRITERIA + 0
    for (i = 1; i <= np; i++) {
      if (plist[i] == "none") continue
      n = split(plist[i], a, ", ")
      for (j = 1; j <= n; j++) {
        if (a[j] + 0 > c) { print "error\tcriterion " a[j] " is above the " c " criteria of the issue"; exit 1 }
        seen[a[j] + 0]++
      }
    }
    for (i = 1; i <= c; i++) {
      if (seen[i] + 0 == 0) { print "error\tcriterion " i " is in no part"; exit 1 }
      if (seen[i] > 1) { print "error\tcriterion " i " is in more than one part"; exit 1 }
    }
  }
  print "parts " np
  for (i = 1; i <= np; i++) print "part\t" pk[i] "\t" plist[i] "\t" pwhat[i]
  exit 0
}

# ---- scan ----
# the hit text as printed: tabs as spaces, other control characters removed, cut to 80 characters
function shown(s) {
  gsub(/\t/, " ", s)
  gsub(/[\001-\037\177]/, "", s)
  if (length(s) > 80) s = substr(s, 1, 77) "..."
  return s
}

# the length of a reference to ISSUE at the start of s (lower case), or 0
function ref(s,   n, t) {
  if (!match(s, /^(#|gh-|[a-z0-9._-]+\/[a-z0-9._-]+#|https?:\/\/github\.com\/[a-z0-9._-]+\/[a-z0-9._-]+\/issues\/)/)) return 0
  n = RLENGTH
  t = substr(s, n + 1)
  if (substr(t, 1, length(ISSUE)) != ISSUE) return 0
  if (substr(t, length(ISSUE) + 1, 1) ~ /[0-9]/) return 0
  return n + length(ISSUE)
}

function scan_text(   i, line, low, p, len, prev, kw, after, sep, gap, r, txt, nxt, nlow, lead) {
  for (i = 1; i <= nl; i++) {
    line = L[i]; low = tolower(line); len = length(low)
    for (p = 1; p <= len; p++) {
      prev = (p == 1) ? "" : substr(low, p - 1, 1)
      if (prev ~ /[a-z0-9_]/) continue
      if (!match(substr(low, p), /^(close[sd]?|fix(es|ed)?|resolve[sd]?)/)) continue
      kw = RLENGTH
      after = substr(low, p + kw)
      sep = 0
      if (substr(after, 1, 1) == ":") sep = 1
      after = substr(after, sep + 1)
      txt = ""
      gap = 0
      if (match(after, /^[ \t]+/)) gap = RLENGTH
      if (gap > 0 && (r = ref(substr(after, gap + 1))) > 0) {
        txt = substr(line, p, kw + sep + gap + r)
      } else if (after ~ /^[ \t]*$/ && i < nl) {
        nxt = L[i + 1]; nlow = tolower(nxt)
        lead = 0
        if (match(nlow, /^[ \t]+/)) lead = RLENGTH
        if ((r = ref(substr(nlow, lead + 1))) > 0) txt = substr(line, p) " " substr(nxt, 1, lead + r)
      }
      if (txt == "") continue
      hits++
      print "parts: closing keyword in " where (where == "the title" ? "" : ", line " i) ": \"" shown(txt) "\""
    }
  }
}

function flush() {
  if (where != "") scan_text()
  nl = 0; delete L
}

MODE == "spec" {
  line = $0
  if (fence != "") {
    if (substr(line, 1, 3) == fence) fence = ""
    next
  }
  if (substr(line, 1, 3) == "```" || substr(line, 1, 3) == "~~~") { fence = substr(line, 1, 3); next }
  if (line == "## Pull requests") { heads++; insec = 1; next }
  if (line ~ /^#{1,2} /) { insec = 0; next }
  if (!insec || line ~ /^[ \t]*$/) next
  if (!spec_line(line) && !bad) bad = NR
  next
}

MODE == "scan" {
  i = index($0, "\t")
  kind = substr($0, 1, i - 1)
  if (kind == "text") { flush(); where = substr($0, i + 1); next }
  L[++nl] = substr($0, i + 1)
  next
}

END {
  if (MODE == "spec") spec_end()
  flush()
  exit (hits > 0 ? 1 : 0)
}
