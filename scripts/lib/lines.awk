# scripts/lib/lines.awk - the computation of scripts/line.sh (iteration 120, #547;
# docs/specs/iteration-120-fixed-lines-one-place.md, decisions 2 to 5 and 10). POSIX awk: no gensub, no asort, no
# length(array); a value is put in with index and substr, never with sub or gsub, so & and \ stay as written.
# Environment: NM_LINE_MODE (check, list or print), NM_LINE_FILE (the path of lines.txt), NM_LINE_N (the number of
# arguments) and per argument i NM_LINE_T<i> (k a key, v a value), NM_LINE_A<i> (the key or the name) and NM_LINE_V<i>
# (the value).

function isname(s) { return (s ~ /^[a-z][a-z0-9]*(-[a-z0-9]+)*$/ && length(s) <= 24) }
function iskey(s) { return (s ~ /^(workflow|next|fix|spec|shared)\.[a-z0-9]+(-[a-z0-9]+)*$/ && length(s) <= 48) }

# closing(t, i): t has "{" at i; the position of its matching "}", or 0
function closing(t, i,   d, n, c) {
  d = 0; n = length(t)
  for (; i <= n; i++) {
    c = substr(t, i, 1)
    if (c == "{") d++
    else if (c == "}") { d--; if (d == 0) return i }
  }
  return 0
}

# splitalts(rest, A): the alternatives of a choice, split at the "|" outside braces; returns their number
function splitalts(rest, A,   n, d, k, c, cur) {
  n = 0; d = 0; cur = ""
  for (k = 1; k <= length(rest); k++) {
    c = substr(rest, k, 1)
    if (c == "{") d++
    else if (c == "}") d--
    if (c == "|" && d == 0) { A[++n] = cur; cur = "" } else cur = cur c
  }
  A[++n] = cur
  return n
}

# the word and the text of an alternative (split at its first "=")
function altword(a,   e) { e = index(a, "="); return (e > 0) ? substr(a, 1, e - 1) : a }
function alttext(a,   e) { e = index(a, "="); return (e > 0) ? substr(a, e + 1) : "" }

# --- the check (decisions 2 to 4) ---

function setkind(name, k) {
  if (name in KIND) {
    if (KIND[name] == k) return (k == "c") ? "the choice " name " appears twice" : ""
    return name " is two of a placeholder, a choice and a line"
  }
  KIND[name] = k
  return ""
}

# checktext(t, outer): the first fault of a text, or ""; outer is the choice the text is an alternative of
function checktext(t, outer,   i, n, c, j, err) {
  n = length(t)
  for (i = 1; i <= n; i++) {
    c = substr(t, i, 1)
    if (c == "}") return "a } without a {"
    if (c == "{") {
      j = closing(t, i)
      if (j == 0) return "a placeholder is not closed"
      err = checkph(substr(t, i + 1, j - i - 1), outer)
      if (err != "") return err
      i = j
    }
  }
  return ""
}

function checkph(inner, outer,   p, name, rest, A, na, k, w, seen, err) {
  p = index(inner, ":")
  if (p == 0) {
    if (!isname(inner)) return "the placeholder " inner " is not of the form"
    return setkind(inner, "p")
  }
  name = substr(inner, 1, p - 1); rest = substr(inner, p + 1)
  if (!isname(name)) return "the placeholder " name " is not of the form"
  if (index(rest, "=") == 0) {
    if (rest != "line") return "the placeholder " name " has the mark " rest ", not line"
    return setkind(name, "l")
  }
  if (outer != "") return "the choice " outer " holds a choice"
  err = setkind(name, "c")
  if (err != "") return err
  na = splitalts(rest, A)
  if (na < 2 || na > 9) return "the choice " name " has " na " alternatives, not 2 to 9"
  for (k = 1; k <= na; k++) {
    w = altword(A[k])
    if (!isname(w)) return "the word " w " of the choice " name " is not of the form"
    if (w in seen) return "the choice " name " has the word " w " twice"
    seen[w] = 1
  }
  for (k = 1; k <= na; k++) {
    err = checktext(alttext(A[k]), name)
    if (err != "") return err
  }
  return ""
}

# checkrecord(l): the first fault of a record line, or ""; sets RKEY and RTEXT
function checkrecord(l, i,   t, err) {
  t = index(l, "\t")
  if (t == 0) return "not \"<key><TAB><text>\""
  RKEY = substr(l, 1, t - 1); RTEXT = substr(l, t + 1)
  if (RTEXT == "" || index(RTEXT, "\t") > 0) return "not \"<key><TAB><text>\""
  if (!iskey(RKEY)) return "the key " RKEY " is not of the form"
  if (RKEY in LINEOF) return "the key " RKEY " is also on line " LINEOF[RKEY]
  if (substr(RTEXT, 1, 1) == " " || substr(RTEXT, length(RTEXT), 1) == " ") return "the text begins or ends with a space"
  split("", KIND)
  err = checktext(RTEXT, "")
  return err
}

# --- printing ---

# names(t): every placeholder name of a text, the alternatives' too, into HAS
function names(t,   i, n, j, inner, p, name, rest, A, na, k) {
  n = length(t)
  for (i = 1; i <= n; i++) {
    if (substr(t, i, 1) != "{") continue
    j = closing(t, i); inner = substr(t, i + 1, j - i - 1)
    p = index(inner, ":")
    if (p == 0) { HAS[inner] = 1; i = j; continue }
    name = substr(inner, 1, p - 1); rest = substr(inner, p + 1)
    HAS[name] = 1
    if (index(rest, "=") > 0) {
      na = splitalts(rest, A)
      for (k = 1; k <= na; k++) names(alttext(A[k]))
    }
    i = j
  }
}

# chosen(rest, word): the text of the alternative of word; FOUND tells whether there is one
function chosen(rest, word,   A, na, k) {
  FOUND = 0
  na = splitalts(rest, A)
  for (k = 1; k <= na; k++) if (altword(A[k]) == word) { FOUND = 1; return alttext(A[k]) }
  return ""
}

function words(rest,   A, na, k, s) {
  na = splitalts(rest, A); s = ""
  for (k = 1; k <= na; k++) s = s (k > 1 ? ", " : "") altword(A[k])
  return s
}

function miss(name) { if (!(name in MISSED)) { MISSED[name] = 1; MISS = MISS (MISS == "" ? "" : ", ") name } }

# missing(t): the names of a text with no value, into MISS; the first choice value that is not a word, into BADCHOICE
function missing(t,   i, n, j, inner, p, name, rest, alt) {
  n = length(t)
  for (i = 1; i <= n; i++) {
    if (substr(t, i, 1) != "{") continue
    j = closing(t, i); inner = substr(t, i + 1, j - i - 1)
    p = index(inner, ":")
    if (p == 0) { if (!(inner in VAL)) miss(inner); i = j; continue }
    name = substr(inner, 1, p - 1); rest = substr(inner, p + 1)
    if (index(rest, "=") == 0) {
      if (!(name in VAL) || VAL[name] == "") miss(name)
    } else if (!(name in VAL)) {
      miss(name)
    } else {
      alt = chosen(rest, VAL[name])
      if (FOUND) missing(alt)
      else if (BADCHOICE == "") {
        BADCHOICE = name " is one of " words(rest) ", not \"" substr(VAL[name], 1, 40) "\""
      }
    }
    i = j
  }
}

# render(t): the text with every placeholder replaced by its value
function render(t,   i, n, c, j, inner, p, name, rest, out) {
  out = ""; n = length(t)
  for (i = 1; i <= n; i++) {
    c = substr(t, i, 1)
    if (c != "{") { out = out c; continue }
    j = closing(t, i); inner = substr(t, i + 1, j - i - 1)
    p = index(inner, ":")
    if (p == 0) out = out VAL[inner]
    else {
      name = substr(inner, 1, p - 1); rest = substr(inner, p + 1)
      if (index(rest, "=") == 0) out = out VAL[name]
      else out = out render(chosen(rest, VAL[name]))
    }
    i = j
  }
  return out
}

# fault(key): the first fault of one key of the call (its values are in VAL and GIVEN), or ""; sets CODE
function fault(key,   t, nm, k, g) {
  if (!(key in TEXT)) { CODE = 3; return "no line has the key " key }
  t = TEXT[key]
  MISS = ""; BADCHOICE = ""; split("", MISSED)
  missing(t)
  CODE = 4
  if (MISS != "") return key " lacks " MISS
  split("", HAS)
  names(t)
  g = split(GIVEN, nm, " ")
  for (k = 1; k <= g; k++) if (!(nm[k] in HAS)) return key " has no placeholder " nm[k]
  if (BADCHOICE != "") return key ": " BADCHOICE
  return ""
}

BEGIN {
  mode = ENVIRON["NM_LINE_MODE"]; path = ENVIRON["NM_LINE_FILE"]
  nrec = 0; nfault = 0; i = 0
  while ((r = (getline l < path)) > 0) {
    i++
    sub(/\r$/, "", l)
    if (l == "" || substr(l, 1, 1) == "#") continue
    nrec++
    err = checkrecord(l, i)
    if (err != "") {
      nfault++
      if (nfault == 1) first = "line " i ": " err
      if (mode == "check") print "line.sh: line " i ": " err
      if (!(RKEY in LINEOF) && RKEY != "" && iskey(RKEY)) LINEOF[RKEY] = i
      continue
    }
    LINEOF[RKEY] = i
    TEXT[RKEY] = RTEXT
    ORDER[nrec] = RKEY
  }
  close(path)
  if (r < 0) { print "Stopped: line.sh could not read " path ": it cannot be read. Nothing was printed."; exit 5 }
  if (nrec == 0) {
    nfault = 1; first = "line 0: the file has no line"
    if (mode == "check") print "line.sh: line 0: the file has no line"
  }
  if (mode == "check") exit (nfault > 0) ? 1 : 0
  if (nfault > 0) { print "Stopped: line.sh could not read " path ": " first ". Nothing was printed."; exit 5 }
  if (mode == "list") {
    for (k = 1; k <= nrec; k++) print ORDER[k] "\t" TEXT[ORDER[k]]
    exit 0
  }

  # print: check every key of the call in its order, then print every line or none
  n = ENVIRON["NM_LINE_N"] + 0
  nk = 0
  for (a = 1; a <= n; a++) {
    if (ENVIRON["NM_LINE_T" a] == "k") { nk++; KEYS[nk] = ENVIRON["NM_LINE_A" a]; FIRSTARG[nk] = a + 1 }
  }
  out = ""
  for (q = 1; q <= nk; q++) {
    split("", VAL); GIVEN = ""
    for (a = FIRSTARG[q]; a <= n && ENVIRON["NM_LINE_T" a] == "v"; a++) {
      VAL[ENVIRON["NM_LINE_A" a]] = ENVIRON["NM_LINE_V" a]
      GIVEN = GIVEN " " ENVIRON["NM_LINE_A" a]
    }
    err = fault(KEYS[q])
    if (err != "") { print "Stopped: line.sh: " err ". Nothing was printed."; exit CODE }
    out = out render(TEXT[KEYS[q]]) "\n"
  }
  printf "%s", out
  exit 0
}
