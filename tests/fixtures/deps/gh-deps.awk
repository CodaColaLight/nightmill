# tests/fixtures/deps/gh-deps.awk - a small GraphQL answerer for the dependency query (see gh-deps.sh).

function tokenize(s,   i, n, c, t) {
  n = length(s); i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (c ~ /[A-Za-z_0-9]/) {
      t = ""
      while (i <= n && substr(s, i, 1) ~ /[A-Za-z_0-9]/) { t = t substr(s, i, 1); i++ }
      tok[++nt] = t; continue
    }
    if (c == "\"") {
      t = ""; i++
      while (i <= n && substr(s, i, 1) != "\"") { if (substr(s, i, 1) == "\\") i++; t = t substr(s, i, 1); i++ }
      i++; tok[++nt] = "\"" t; continue
    }
    if (c == "#") { while (i <= n && substr(s, i, 1) != "\n") i++; continue }
    if (substr(s, i, 3) == "...") { tok[++nt] = "..."; i += 3; continue }
    if (c == "$") {
      t = ""; i++
      while (i <= n && substr(s, i, 1) ~ /[A-Za-z_0-9]/) { t = t substr(s, i, 1); i++ }
      tok[++nt] = "$" t; continue
    }
    if (index("{}():![]=@", c) > 0) tok[++nt] = c
    i++
  }
}
function skip_balanced(open, close_,   d) {
  d = 0
  do { if (tok[p] == open) d++; else if (tok[p] == close_) d--; p++ } while (d > 0 && p <= nt)
}
function value_of(t) {
  if (substr(t, 1, 1) == "$") return var[substr(t, 2)]
  if (substr(t, 1, 1) == "\"") return substr(t, 2)
  return t
}
function skip_directives() { while (tok[p] == "@") { p += 2; if (tok[p] == "(") skip_balanced("(", ")") } }
function selset(   id, node, name, a) {
  id = ++nsets; kids[id] = ""
  p++
  while (p <= nt && tok[p] != "}") {
    node = ++nnodes
    if (tok[p] == "...") {
      p++
      if (tok[p] == "on" || tok[p] == "{" || tok[p] == "@") {
        if (tok[p] == "on") p += 2
        skip_directives()
        kind[node] = "inline"; sub_[node] = selset()
      } else { kind[node] = "spread"; nname[node] = tok[p]; p++; skip_directives() }
    } else {
      kind[node] = "field"; name = tok[p]; p++
      key[node] = name
      if (tok[p] == ":") { p++; name = tok[p]; p++ }
      nname[node] = name; sub_[node] = 0
      if (tok[p] == "(") {
        p++
        while (p <= nt && tok[p] != ")") {
          a = tok[p]; p += 2
          if (tok[p] == "[") skip_balanced("[", "]")
          else if (tok[p] == "{") skip_balanced("{", "}")
          else { arg[node, a] = value_of(tok[p]); p++ }
        }
        p++
      }
      skip_directives()
      if (tok[p] == "{") sub_[node] = selset()
    }
    kids[id] = kids[id] " " node
  }
  p++
  return id
}
function document(   name) {
  p = 1
  while (p <= nt) {
    if (tok[p] == "fragment") { name = tok[p + 1]; p += 4; skip_directives(); frag[name] = selset() }
    else if (tok[p] == "{") root = selset()
    else if (tok[p] == "(") skip_balanced("(", ")")
    else p++
  }
}

function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
function str(s) { RT = "scalar"; RV = "\"" esc(s) "\"" }
function raw(s) { RT = "scalar"; RV = s }
function nul() { RT = "null"; RV = "" }
function obj(o) { RT = "obj"; RV = o }
function list(l) { RT = "list"; RV = l }

function known(n) { return (n in state) }
function cards_of(n) {
  if (known(n)) return cards[n] == "-" ? "" : cards[n]
  return "board"
}
function deps_of(n) { return (known(n) && blocked[n] != "-") ? blocked[n] : "" }

# resolve field node f of object o
function field(o, f,   part, t, n, name, c, m, i, l, e, st, keep, inc) {
  split(o, part, "|"); t = part[1]; name = nname[f]
  if (name == "__typename") { str(t == "Repo" ? "Repository" : (t == "Cards" || t == "Blocked" || t == "Values") ? "Connection" : t == "Card" ? "ProjectV2Item" : t == "Project" ? "ProjectV2" : t == "Status" ? "ProjectV2ItemFieldSingleSelectValue" : t == "Owner" ? "Organization" : t); return }
  if (t == "Root") {
    if (name == "repository") {
      if (arg[f, "owner"] != "acme" || arg[f, "name"] != "widgets") { wrongrepo = 1; nul(); return }
      obj("Repo"); return
    }
    nul(); return
  }
  if (t == "Repo") {
    if (name == "issue" || name == "issueOrPullRequest") {
      n = arg[f, "number"] + 0; asked[n] = 1
      if (known(n) && state[n] == "MISSING") {
        errors = errors (errors == "" ? "" : ",") "{\"type\":\"NOT_FOUND\",\"path\":[\"repository\",\"" key[f] "\"],\"message\":\"Could not resolve to an Issue with the number of " n ".\"}"
        if (lastmissing == "") lastmissing = n
        nul(); return
      }
      obj("Issue|" n "|acme/widgets"); return
    }
    if (name == "nameWithOwner") str("acme/widgets"); else if (name == "name") str("widgets"); else if (name == "owner") obj("Owner"); else nul()
    return
  }
  if (t == "Owner") { if (name == "login") str("acme"); else nul(); return }
  if (t == "OtherRepo") {
    split(part[2], e, "/")
    if (name == "nameWithOwner") str(part[2]); else if (name == "name") str(e[2]); else if (name == "owner") obj("OtherOwner|" e[1]); else nul()
    return
  }
  if (t == "OtherOwner") { if (name == "login") str(part[2]); else nul(); return }
  if (t == "Issue") {
    n = part[2] + 0
    if (name == "number") raw(n)
    else if (name == "repository") { if (part[3] == "acme/widgets") obj("Repo"); else obj("OtherRepo|" part[3]) }
    else if (name == "state") str(known(n) && part[3] == "acme/widgets" ? state[n] : "OPEN")
    else if (name == "stateReason") { if (known(n) && reason[n] != "-") str(reason[n]); else nul() }
    else if (name == "body") { RT = "scalar"; RV = "\"" (known(n) && body[n] != "-" ? body[n] : "") "\"" }
    else if (name == "title") str("Issue " n)
    else if (name == "blockedBy") obj("Blocked|" n "|" arg[f, "first"])
    else if (name == "projectItems") obj("Cards|" n "|" arg[f, "includeArchived"])
    else nul()
    return
  }
  if (t == "Blocked" || t == "Cards" || t == "Values") {
    l = ""; c = 0
    if (t == "Blocked") {
      m = split(deps_of(part[2] + 0), e, ",")
      for (i = 1; i <= m; i++) {
        if (part[3] != "" && c >= part[3] + 0) break
        if (index(e[i], "@") > 0) l = l "\1Issue|" substr(e[i], 1, index(e[i], "@") - 1) "|" substr(e[i], index(e[i], "@") + 1)
        else l = l "\1Issue|" e[i] "|acme/widgets"
        c++
      }
    } else if (t == "Cards") {
      m = split(cards_of(part[2] + 0), e, ",")
      for (i = 1; i <= m; i++) {
        if (part[3] == "false" && index(e[i], "arch:") == 1) continue
        l = l "\1Card|" part[2] "|" e[i]; c++
      }
    } else if (part[2] != "") { l = "\1Status|" part[2]; c = 1 }
    if (name == "nodes") list(substr(l, 2))
    else if (name == "totalCount") raw(c)
    else if (name == "pageInfo") obj("PageInfo")
    else nul()
    return
  }
  if (t == "PageInfo") { if (name == "hasNextPage") raw("false"); else nul(); return }
  if (t == "Card") {
    n = part[2] + 0; st = part[3]; c = "1"
    if (index(st, "arch:") == 1) st = substr(st, 6)
    else if (index(st, "other:") == 1) { st = substr(st, 7); c = "7" }
    else if (st == "board") st = (n in boardst) ? boardst[n] : "Ready"
    else if (st == "@") st = ""
    if (name == "isArchived") raw(index(part[3], "arch:") == 1 ? "true" : "false")
    else if (name == "id") str("PVTI_" n "_" c)
    else if (name == "project") obj("Project|" c)
    else if (name == "fieldValueByName") { if (st != "" && tolower(arg[f, "name"]) == tolower(sfield)) obj("Status|" st); else nul() }
    else if (name == "fieldValues") obj("Values|" st)
    else nul()
    return
  }
  if (t == "Project") {
    if (name == "number") raw(part[2])
    else if (name == "id") str("PVT_" part[2])
    else if (name == "title") str("Project " part[2])
    else if (name == "owner") obj("Owner")
    else nul()
    return
  }
  if (t == "Status") { if (name == "name") str(part[2]); else if (name == "field") obj("Field"); else nul(); return }
  if (t == "Field") { if (name == "name") str(sfield); else nul(); return }
  nul()
}
# collect the fields of the selection sets (fragments opened), the same key once, their sub sets joined
function collect(c, sets,   m, s, i, k, kk, node, j) {
  m = split(sets, s, " ")
  for (i = 1; i <= m; i++) {
    k = split(kids[s[i]], kk, " ")
    for (j = 1; j <= k; j++) {
      node = kk[j]
      if (kind[node] == "inline") collect(c, sub_[node])
      else if (kind[node] == "spread") collect(c, frag[nname[node]])
      else {
        if (!((c, key[node]) in cnode)) { cnode[c, key[node]] = node; corder[c, ++cn[c]] = key[node]; csubs[c, key[node]] = "" }
        if (sub_[node]) csubs[c, key[node]] = csubs[c, key[node]] " " sub_[node]
      }
    }
  }
}
function emit(o, sets,   c, i, k, out, val, items, m, it, j) {
  c = ++ncall; cn[c] = 0
  collect(c, sets)
  out = ""
  for (i = 1; i <= cn[c]; i++) {
    k = corder[c, i]
    field(o, cnode[c, k])
    if (RT == "scalar") val = RV
    else if (RT == "null") val = "null"
    else if (RT == "obj") val = emit(RV, csubs[c, k])
    else {
      m = split(RV, it, "\1"); val = ""
      for (j = 1; j <= m; j++) items[j] = it[j]
      for (j = 1; j <= m; j++) val = val (j > 1 ? "," : "") emit(items[j], csubs[c, k])
      val = "[" val "]"
    }
    out = out (i > 1 ? "," : "") "\"" k "\":" val
  }
  return "{" out "}"
}

BEGIN {
  fix = ENVIRON["DEPS_FIX"]; bf = ENVIRON["DEPS_BOARD"]; mode = ENVIRON["DEPS_MODE"]; log_ = ENVIRON["DEPS_LOG"]
  sfield = ENVIRON["DEPS_STATUS_FIELD"]; if (sfield == "") sfield = "Status"
  if (fix != "") while ((getline line < fix) > 0) {
    split(line, col, "\t")
    n = col[1] + 0
    state[n] = col[2]; reason[n] = col[3]; cards[n] = col[4]; body[n] = col[5]; blocked[n] = col[6]
  }
  if (bf != "") while ((getline line < bf) > 0) { split(line, col, "\t"); boardst[col[1] + 0] = col[2] }
  m = split(ENVIRON["VARS"], vl, "\n")
  for (i = 1; i <= m; i++) if (index(vl[i], "=") > 0) var[substr(vl[i], 1, index(vl[i], "=") - 1)] = substr(vl[i], index(vl[i], "=") + 1)
  tokenize(ENVIRON["Q"])
  document()
  data = emit("Root", root)
  if (log_ != "") {
    l = "deps"
    max = 0
    for (n in asked) if (n + 0 > max) max = n + 0
    for (i = 1; i <= max; i++) if (i in asked) l = l " " i
    print l >> log_
    close(log_)
  }
  err = "cat 1>&2"
  if (mode == "slow") exit 9
  if (mode == "fail") { print "fake gh: boom" | err; exit 1 }
  if (mode == "rate") { print "GraphQL: API rate limit already exceeded for user ID 1." | err; exit 1 }
  if (mode == "internal") {
    print "{\"data\":" data ",\"errors\":[{\"type\":\"INTERNAL\",\"message\":\"Something went wrong\"}]}"
    print "gh: Something went wrong" | err; exit 1
  }
  if (mode == "norepo" || wrongrepo) {
    print "{\"data\":{\"repository\":null},\"errors\":[{\"type\":\"NOT_FOUND\",\"path\":[\"repository\"],\"message\":\"Could not resolve to a Repository\"}]}"
    print "gh: Could not resolve to a Repository" | err; exit 1
  }
  if (errors != "") {
    print "{\"data\":" data ",\"errors\":[" errors "]}"
    print "gh: Could not resolve to an Issue with the number of " lastmissing "." | err
    exit 1
  }
  print "{\"data\":" data "}"
}
