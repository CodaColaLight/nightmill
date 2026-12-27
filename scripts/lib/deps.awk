# scripts/lib/deps.awk - the rule of which issues wait for others (iteration 141, #521), for scripts/lib/deps.sh. The
# rule is in docs/specs/iteration-141-issue-dependencies.md, decisions 1 to 5. POSIX awk, run with LC_ALL=C and after
# json.awk (-f json.awk -f deps.awk, JSON_MODE empty). The work is given in the environment:
#
#   DEPS_STEP=parse  DEPS_ANSWER (the file with GitHub's answer), DEPS_ASKED (the numbers asked, blank separated),
#                    DEPS_OWNER, DEPS_PROJECT, DEPS_DONE: prints one record per issue asked; exit 1 when the answer is
#                    not a good one (decision 5)
#   DEPS_STEP=next   DEPS_WALK (the records so far): prints the numbers to read next, in ascending order
#   DEPS_STEP=text   DEPS_WALK, DEPS_GIVEN (the given issues): prints <n> TAB <text> per given issue that waits
#
# A record: <n> TAB <missing | done | open> TAB <the status shown> TAB <its dependencies, ascending, comma separated>

# s without control characters: C0, DEL and the C1 sequences 0xC2 0x80 to 0xC2 0x9F
function plain(s,   out, n, i, c) {
  out = ""; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (index(c0, c) > 0) continue
    if (c == "\302" && i < n && index(c1, substr(s, i + 1, 1)) > 0) { i++; continue }
    out = out c
  }
  return out
}

# the numbers of the array a (1 to n) in ascending order, in place
function ascending(a, n,   i, j, x) {
  for (i = 2; i <= n; i++) {
    x = a[i]
    for (j = i - 1; j >= 1 && a[j] + 0 > x + 0; j--) a[j + 1] = a[j]
    a[j + 1] = x
  }
}

function add_dep(n) { n = n + 0; if (!(n in isdep)) { isdep[n] = 1; dep[++ndep] = n } }

# the length of the run of c at the start of s
function run_of(s, c,   i) { i = 1; while (substr(s, i, 1) == c) i++; return i - 1 }

# the dependencies of a body: the lines "Depends on: #<n>[, #<n>]..." outside a fenced code block (decision 1)
function read_body(body,   nl, l, i, s, k, part, j, ok, fence, flen, c, len) {
  nl = split(body, l, "\n"); fence = ""
  for (i = 1; i <= nl; i++) {
    s = l[i]; sub(/[ \t\r]+$/, "", s)
    k = s; sub(/^ ? ? ?/, "", k); c = substr(k, 1, 1)
    len = (c == "`" || c == "~") ? run_of(k, c) : 0
    if (fence != "") {
      if (c == fence && len >= flen && len == length(k)) fence = ""
      continue
    }
    if (len >= 3 && !(c == "`" && index(substr(k, len + 1), "`") > 0)) { fence = c; flen = len; continue }
    if (index(s, "Depends on: ") != 1) continue
    k = split(substr(s, 13), part, ", "); ok = (k > 0)
    for (j = 1; j <= k; j++) if (part[j] !~ /^#[1-9][0-9]*$/ || length(part[j]) > 10) ok = 0
    if (ok) for (j = 1; j <= k; j++) add_dep(substr(part[j], 2))
  }
}

# the value of a string or number node, else ""
function val(id) { return (id && (jk[id] == "string" || jk[id] == "number" || jk[id] == "boolean")) ? jv[id] : "" }
# the array "nodes" of the member key of an object, or 0
function nodes_of(id, key,   x) {
  x = json_child(id, key)
  if (x) x = json_child(x, "nodes")
  return (x && jk[x] == "array") ? x : 0
}

# print the record of issue n from its node; 0 when the node lacks a part the rule needs
function record(n, id, repo,   blocked, cards, body, i, x, y, card, archived, status, completed, kind, shown, list) {
  body = json_child(id, "body"); blocked = nodes_of(id, "blockedBy"); cards = nodes_of(id, "projectItems")
  if (!body || jk[body] != "string" || !blocked || !cards || val(json_child(id, "state")) == "") return 0
  split("", isdep); split("", dep); ndep = 0
  read_body(jv[body])
  for (i = 1; i <= jn[blocked]; i++) {
    x = jc[blocked, i]
    if (jk[x] != "object") continue
    y = json_child(x, "repository")
    if (y && tolower(val(json_child(y, "nameWithOwner"))) == repo) add_dep(val(json_child(x, "number")))
  }
  card = 0; archived = 0; status = ""
  for (i = 1; i <= jn[cards]; i++) {
    x = jc[cards, i]
    if (jk[x] != "object") continue
    y = json_child(x, "project")
    if (!y || val(json_child(y, "number")) != ENVIRON["DEPS_PROJECT"]) continue
    if (tolower(val(json_child(json_child(y, "owner"), "login"))) != tolower(ENVIRON["DEPS_OWNER"])) continue
    card = 1; archived = (val(json_child(x, "isArchived")) == "true")
    y = json_child(x, "fieldValueByName")
    status = y ? plain(val(json_child(y, "name"))) : ""
    break
  }
  completed = (val(json_child(id, "state")) == "CLOSED" && val(json_child(id, "stateReason")) == "COMPLETED")
  kind = "open"
  if (card && status != "" && status == ENVIRON["DEPS_DONE"]) kind = "done"
  else if ((!card || archived) && completed) kind = "done"
  if (!card || archived) shown = "not on the board"
  else shown = (status == "") ? "no status" : status
  ascending(dep, ndep); list = ""
  for (i = 1; i <= ndep; i++) list = list (i > 1 ? "," : "") dep[i]
  print n "\t" kind "\t" shown "\t" list
  return 1
}

# the answer of one call (decision 5): the repository is there and every error is NOT_FOUND for an issue asked
function parse(   root, data, rp, errs, i, x, path, n, a, m, asked, gone, repo, key) {
  m = split(ENVIRON["DEPS_ASKED"], a, " ")
  for (i = 1; i <= m; i++) asked["i" a[i]] = 1
  root = json_parse(json_read(ENVIRON["DEPS_ANSWER"]))
  if (!root || jk[root] != "object") return 0
  data = json_child(root, "data")
  rp = (data && jk[data] == "object") ? json_child(data, "repository") : 0
  if (!rp || jk[rp] != "object") return 0
  repo = tolower(val(json_child(rp, "nameWithOwner")))
  if (repo == "") return 0
  errs = json_child(root, "errors")
  if (errs && jk[errs] != "array") return 0
  for (i = 1; errs && i <= jn[errs]; i++) {
    x = jc[errs, i]
    if (jk[x] != "object" || val(json_child(x, "type")) != "NOT_FOUND") return 0
    path = json_child(x, "path")
    if (!path || jk[path] != "array" || jn[path] != 2 || val(jc[path, 1]) != "repository") return 0
    key = val(jc[path, 2])
    if (!(key in asked)) return 0
    gone[key] = 1
  }
  for (i = 1; i <= m; i++) {
    n = a[i]; x = json_child(rp, "i" n)
    if (x && jk[x] == "object") { if (!record(n, x, repo)) return 0 }
    else if (("i" n) in gone) print n "\tmissing\tno such issue\t"
    else return 0
  }
  return 1
}

function read_walk(   line, f, n) {
  while ((getline line < ENVIRON["DEPS_WALK"]) > 0) {
    split(line, f, "\t"); n = f[1] + 0
    kind[n] = f[2]; shown[n] = f[3]; deps[n] = f[4]; read_[++nread] = n
  }
}

# the shortest path from s back to s over open issues, the lowest numbers first, or "" (decision 4)
function circle(s,   queue, head, tail, prev, x, a, m, i, out) {
  if (kind[s] != "open") return ""
  queue[1] = s; head = 1; tail = 1
  while (head <= tail) {
    x = queue[head++]
    m = split(deps[x], a, ",")
    for (i = 1; i <= m; i++) {
      if (a[i] + 0 == s) {
        out = "#" s
        while (x != s) { out = "#" x " > " out; x = prev[x] }
        return "#" s " > " out
      }
      if (kind[a[i] + 0] != "open" || ((a[i] + 0) in prev)) continue
      prev[a[i] + 0] = x; queue[++tail] = a[i] + 0
    }
  }
  return ""
}

BEGIN {
  c0 = "\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177"
  c1 = "\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237"
  step = ENVIRON["DEPS_STEP"]
  if (step == "parse") exit (parse() ? 0 : 1)
  read_walk()
  if (step == "next") {
    # a given issue is followed whatever it is; any other one only when it is open
    ng = split(ENVIRON["DEPS_GIVEN"], g, " "); for (i = 1; i <= ng; i++) given[g[i] + 0] = 1
    for (i = 1; i <= nread; i++) {
      n = read_[i]
      if (kind[n] != "open" && !(n in given)) continue
      m = split(deps[n], a, ",")
      for (j = 1; j <= m; j++) if (!((a[j] + 0) in kind) && !((a[j] + 0) in want)) { want[a[j] + 0] = 1; w[++nw] = a[j] + 0 }
    }
    ascending(w, nw)
    for (i = 1; i <= nw; i++) print w[i]
  } else if (step == "text") {
    ng = split(ENVIRON["DEPS_GIVEN"], g, " ")
    for (i = 1; i <= ng; i++) {
      n = g[i] + 0; t = ""
      m = split(deps[n], a, ",")
      for (j = 1; j <= m; j++) if (kind[a[j] + 0] != "done") t = t (t == "" ? "" : ", ") "#" a[j] " (" shown[a[j] + 0] ")"
      if (t == "") continue
      c = circle(n)
      print n "\t#" n " waits for " t (c == "" ? "" : "; circle of dependencies: " c)
    }
  }
}
