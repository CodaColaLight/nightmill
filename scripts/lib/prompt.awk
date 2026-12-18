# scripts/lib/prompt.awk - the rendering of scripts/prompt.sh (iteration 121, #548;
# docs/specs/iteration-121-role-prompt-files.md, decisions 2, 5, 7 and 8). POSIX awk: no gensub, no asort, no
# length(array); a value is put in with index and substr, never with sub or gsub, so &, \ and { in a value stay as
# written and are never read again.
# Environment: NM_PROMPT_MODE (check, list or render) and NM_PROMPT_FILES (the template paths, one per line; for render
# the main template first, then its tails in the order they are written). render reads the entries on standard input
# (`<name> <value>` or `<name>` alone, one per line; a name given again adds a line to its value), then, when
# NM_PROMPT_FACTFILE names a file, the facts the command read, in the same form. NM_PROMPT_FACTNAMES (the names of the
# facts, each between spaces) makes an entry of standard input for one of them a fault.
# Exit: 0 done; 1 check found a fault (one line per fault); 2 an entry whose name is not of the form (the caller prints
# the usage line); 4 a value missing, an entry no template uses, an entry for a fact, a value not of its form or not one
# of its choice's words; 5 a template that cannot be read or is not well formed. On a failure only its one line is
# printed, on standard output.

function isname(s) { return (s ~ /^[a-z][a-z0-9]*(-[a-z0-9]+)*$/ && length(s) <= 24) }
function isword(s) { return (s ~ /^[a-z0-9][a-z0-9-]*$/) }
function shown(p,   k) { k = p; while (index(k, "/") > 0) k = substr(k, index(k, "/") + 1); return "templates/prompts/" k }
function tname(p,   k) { k = p; while (index(k, "/") > 0) k = substr(k, index(k, "/") + 1); return substr(k, 1, length(k) - 3) }
function cut(s) { return (length(s) > 40) ? substr(s, 1, 40) : s }

# closing(t, i): t has "{" at i; the position of its matching "}", or 0 ("{{" inside braces is one "{" of the text)
function closing(t, i,   d, n, c) {
  d = 0; n = length(t)
  for (; i <= n; i++) {
    c = substr(t, i, 1)
    if (c == "{") {
      if (d > 0 && substr(t, i + 1, 1) == "{") { i++; continue }
      d++
    } else if (c == "}") { d--; if (d == 0) return i }
  }
  return 0
}

# splitalts(rest, A): the alternatives of a choice, split at the "|" outside braces; returns their number
function splitalts(rest, A,   n, d, k, c, cur) {
  n = 0; d = 0; cur = ""
  for (k = 1; k <= length(rest); k++) {
    c = substr(rest, k, 1)
    if (c == "{" && substr(rest, k + 1, 1) == "{") { cur = cur "{{"; k++; continue }
    if (c == "{") d++
    else if (c == "}") d--
    if (c == "|" && d == 0) { A[++n] = cur; cur = "" } else cur = cur c
  }
  A[++n] = cur
  return n
}

# use(name): a name of the current file, in the order of first use (per file and over the call)
function use(nm) {
  if (!((FI, nm) in FSEEN)) { FSEEN[FI, nm] = 1; FNAMES[FI] = FNAMES[FI] (FNAMES[FI] == "" ? "" : ",") nm }
  if (!(nm in USED)) { USED[nm] = 1; NU++; UORD[NU] = nm }
}

# marks(s): the marks at the start of a line ({?name}, {!name}, {*name}); sets MK_N, MK_T[], MK_NAME[] and MK_ERR,
# returns the rest of the line
function marks(s,   c2, j, nm) {
  MK_N = 0; MK_ERR = ""
  while (substr(s, 1, 1) == "{") {
    c2 = substr(s, 2, 1)
    if (c2 != "?" && c2 != "!" && c2 != "*") break
    j = index(s, "}")
    if (j == 0) break
    nm = substr(s, 3, j - 3)
    if (nm == "" || substr(nm, 1, 1) == ":") break
    if (!isname(nm)) { MK_ERR = "the mark {" c2 nm "} names no placeholder of the form"; return s }
    MK_N++; MK_T[MK_N] = c2; MK_NAME[MK_N] = nm
    s = substr(s, j + 1)
  }
  return s
}

# chk(s, star, level, staralt): "" or the first fault of the text s (decision 2); records the names it uses
function chk(s, star, level, staralt,   i, n, c, j, f) {
  n = length(s); i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (c == "{") {
      if (substr(s, i + 1, 1) == "{") { i += 2; continue }
      j = closing(s, i)
      if (j == 0) return "a { that is not closed (write {{ for a {)"
      f = chkph(substr(s, i + 1, j - i - 1), star, level, staralt)
      if (f != "") return f
      i = j + 1
      continue
    }
    if (c == "}") {
      if (substr(s, i + 1, 1) == "}") { i += 2; continue }
      return "a } that closes nothing (write }} for a })"
    }
    i++
  }
  return ""
}

function chkph(p, star, level, staralt,   c1, k, nm, body, A, na, a, w, t, seenw, f) {
  if (p == "*") {
    if (!star && !staralt) return "{*} outside a line per value and a * alternative"
    return ""
  }
  c1 = substr(p, 1, 1)
  if (substr(p, 1, 2) == "*:") {
    if (!star) return "{*:...} outside a line per value"
    nm = ""; body = substr(p, 3)
  } else if (c1 == "?" || c1 == "!" || c1 == "*") {
    return "the mark {" p "} is not at the start of the line"
  } else {
    k = index(p, ":")
    if (k == 0) {
      if (!isname(p)) return "{" p "} is not a placeholder"
      use(p)
      return ""
    }
    nm = substr(p, 1, k - 1); body = substr(p, k + 1)
    if (!isname(nm)) return "{" nm ":...} names no placeholder of the form"
  }
  if (level > 0) return "a choice inside a choice"
  LINECH++
  if (LINECH > 1) return "a second choice on the line"
  if (nm != "") use(nm)
  na = splitalts(body, A)
  if (na < 2 || na > 9) return "a choice of " (nm == "" ? "the first word" : nm) " with " na " alternatives, not 2 to 9"
  seenw = SUBSEP
  for (a = 1; a <= na; a++) {
    k = index(A[a], "=")
    if (k == 0) return "an alternative without a word and =: \"" cut(A[a]) "\""
    w = substr(A[a], 1, k - 1); t = substr(A[a], k + 1)
    if (w == "*") { if (a != na) return "the alternative * is not the last" }
    else if (!isword(w)) return "the word \"" cut(w) "\" of a choice is not of the form"
    if (index(seenw, SUBSEP w SUBSEP) > 0) return "the word " w " twice in a choice"
    seenw = seenw w SUBSEP
    f = chk(t, star, 1, w == "*")
    if (f != "") return f
  }
  return ""
}

# readfile(i): reads template i into LN[i], LL[i, k]; checks every line; sets FAULTS and the first fault
function readfile(i, path,   line, r, n, rest, f, k, star) {
  FI = i; FNAMES[i] = ""; n = 0
  while ((r = (getline line < path)) > 0) {
    n++
    if (substr(line, length(line), 1) == "\r") line = substr(line, 1, length(line) - 1)
    LL[i, n] = line
    rest = marks(line)
    f = MK_ERR
    if (f == "") {
      star = 0
      for (k = 1; k <= MK_N; k++) {
        use(MK_NAME[k])
        if (MK_T[k] == "*") { if (star) f = "two marks {*...} on one line"; star = 1 }
      }
      LINECH = 0
      if (f == "") f = chk(rest, star, 0, 0)
    }
    if (f != "") fault(path, n, f)
  }
  close(path)
  LN[i] = n
  if (r < 0) { CANT[i] = 1; fault(path, 0, "it cannot be read") }
  else if (n == 0) fault(path, 1, "the template is empty")
}

function fault(path, n, what) {
  NF_++
  if (MODE == "check") {
    if (n > 0) print "prompt.sh: " shown(path) ":" n ": " what
    else print "prompt.sh: " shown(path) ": " what
  }
  if (FIRSTF == "") {
    if (n > 0) FIRSTF = "Stopped: prompt.sh could not read " shown(path) ": line " n ": " what ". Nothing was written."
    else FIRSTF = "Stopped: prompt.sh could not read " shown(path) ": " what ". Nothing was written."
  }
}

# --- the rendering ---

# rline(s, sv, sw): the text s with its placeholders filled; {*} is sv, a choice {*:...} is on the word sw
function rline(s, sv, sw,   out, i, n, c, j, k) {
  out = ""; n = length(s); i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (c == "{") {
      if (substr(s, i + 1, 1) == "{") { out = out "{"; i += 2; continue }
      j = closing(s, i)
      out = out rph(substr(s, i + 1, j - i - 1), sv, sw)
      if (RERR != "") return ""
      i = j + 1
      continue
    }
    if (c == "}") { out = out "}"; i += 2; continue }
    k = i
    while (k <= n) {
      c = substr(s, k, 1)
      if (c == "{" || c == "}") break
      k++
    }
    out = out substr(s, i, k - i)
    i = k
  }
  return out
}

function rph(p, sv, sw,   k, nm, val, body, A, na, a, e, w, words) {
  if (p == "*") return sv
  if (substr(p, 1, 2) == "*:") { nm = ""; val = sw; body = substr(p, 3) }
  else {
    k = index(p, ":")
    if (k == 0) return V[p]
    nm = substr(p, 1, k - 1); val = V[nm]; body = substr(p, k + 1)
  }
  na = splitalts(body, A)
  words = ""
  for (a = 1; a <= na; a++) {
    e = index(A[a], "=")
    w = substr(A[a], 1, e - 1)
    if (w == val && w != "*") return rline(substr(A[a], e + 1), sv, sw)
    if (w == "*") return rline(substr(A[a], e + 1), val, sw)
    words = words (words == "" ? "" : ", ") w
  }
  RERR = "Stopped: prompt.sh: " TPL ": " (nm == "" ? "the first word" : nm) " is one of " words ", not \"" cut(val) "\". Nothing was written."
  return ""
}

# rfile(i): the rendering of template i, without its trailing line feeds
function rfile(i,   out, n, line, rest, k, keep, star, VL, nv, v, sp, w, r) {
  out = ""
  for (n = 1; n <= LN[i]; n++) {
    line = LL[i, n]
    rest = marks(line)
    keep = 1; star = ""
    for (k = 1; k <= MK_N; k++) {
      if (MK_T[k] == "?" && V[MK_NAME[k]] == "none") keep = 0
      if (MK_T[k] == "!" && V[MK_NAME[k]] != "none") keep = 0
      if (MK_T[k] == "*") star = MK_NAME[k]
    }
    if (!keep) continue
    if (star != "") {
      if (V[star] == "none") continue
      nv = split(V[star], VL, "\n")
      for (v = 1; v <= nv; v++) {
        sp = index(VL[v], " ")
        if (sp > 0) { w = substr(VL[v], 1, sp - 1); r = substr(VL[v], sp + 1) } else { w = VL[v]; r = "" }
        out = out rline(rest, r, w) "\n"
        if (RERR != "") return ""
      }
      continue
    }
    out = out rline(rest, "", "") "\n"
    if (RERR != "") return ""
  }
  while (substr(out, length(out), 1) == "\n") out = substr(out, 1, length(out) - 1)
  return out
}

function entry(l, fact,   sp, nm, v) {
  if (substr(l, length(l), 1) == "\r") l = substr(l, 1, length(l) - 1)
  sp = index(l, " ")
  if (sp > 0) { nm = substr(l, 1, sp - 1); v = substr(l, sp + 1) } else { nm = l; v = "" }
  if (!isname(nm)) { BADENTRY = 1; return }
  if (!fact && FACTERR == "" && index(FACTNAMES, " " nm " ") > 0) FACTERR = nm
  if (nm in GIVEN) V[nm] = V[nm] "\n" v
  else { GIVEN[nm] = 1; V[nm] = v; NE++; EORD[NE] = nm }
}

BEGIN {
  MODE = ENVIRON["NM_PROMPT_MODE"]
  FACTNAMES = ENVIRON["NM_PROMPT_FACTNAMES"]
  NFILES = split(ENVIRON["NM_PROMPT_FILES"], FILES, "\n")
  if (MODE == "check" || MODE == "list") {
    for (i = 1; i <= NFILES; i++) readfile(i, FILES[i])
    if (MODE == "list") {
      for (i = 1; i <= NFILES; i++) {
        nm = tname(FILES[i])
        print nm "\t" (substr(nm, 1, 5) == "tail-" ? "tail" : "main") "\t" FNAMES[i]
      }
      exit 0
    }
    exit (NF_ > 0) ? 1 : 0
  }
}

MODE == "render" || MODE == "pre" { entry($0, 0) }

END {
  if (MODE != "render" && MODE != "pre") exit
  if (BADENTRY) exit 2
  fl = ENVIRON["NM_PROMPT_FACTFILE"]
  if (fl != "") {
    while ((r = (getline l < fl)) > 0) entry(l, 1)
    close(fl)
    if (BADENTRY) exit 2
  }
  TPL = tname(FILES[1])
  for (i = 1; i <= NFILES; i++) readfile(i, FILES[i])
  if (FIRSTF != "") { print FIRSTF; exit 5 }
  miss = ""
  for (k = 1; k <= NU; k++) if (!(UORD[k] in GIVEN) && !(MODE == "pre" && index(FACTNAMES, " " UORD[k] " ") > 0)) miss = miss (miss == "" ? "" : ", ") UORD[k]
  if (miss != "") { print "Stopped: prompt.sh: " TPL " lacks " miss ". Nothing was written."; exit 4 }
  for (k = 1; k <= NE; k++) if (!(EORD[k] in USED)) {
    print "Stopped: prompt.sh: " TPL " has no placeholder " EORD[k] ". Nothing was written."; exit 4
  }
  if (FACTERR != "") { print "Stopped: prompt.sh: " FACTERR " is read by the command, not passed. Nothing was written."; exit 4 }
  if ("range" in USED && V["range"] !~ /^[A-Za-z0-9._\/@^~-]+$/) {
    print "Stopped: prompt.sh: " TPL ": range is not of its form: \"" cut(V["range"]) "\". Nothing was written."; exit 4
  }
  if ("finding-paths" in USED && V["finding-paths"] != "none") {
    nv = split(V["finding-paths"], VL, "\n")
    for (v = 1; v <= nv; v++) if (VL[v] !~ /^(exists|absent|other) [^ ]/) {
      print "Stopped: prompt.sh: " TPL ": finding-paths is not of its form: \"" cut(VL[v]) "\". Nothing was written."; exit 4
    }
  }
  if (MODE == "pre") {
    for (k = 1; k <= NU; k++) if (index(FACTNAMES, " " UORD[k] " ") > 0) print UORD[k]
    exit 0
  }
  out = ""
  for (i = 1; i <= NFILES; i++) {
    t = rfile(i)
    if (RERR != "") { print RERR; exit 4 }
    out = out (i > 1 ? "\n\n" : "") t
  }
  printf "%s\n", out
}
