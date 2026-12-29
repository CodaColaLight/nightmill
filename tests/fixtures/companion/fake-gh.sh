#!/usr/bin/env bash
# tests/fixtures/companion/fake-gh.sh - the fake gh of tests/smoke-companion.sh, copied to <bin>/gh. It answers
# 'gh api graphql' by running the query that was sent against a small model of GitHub's schema, so the test does not
# fix the shape of the companion's query, and 'gh api rate_limit'. A field the model does not have is an error.
#   NM_PY      the Python that runs it
#   GH_DATA    the board and the pull requests (tests/fixtures/companion/board.json)
#   GH_LOG     one line per call
#   GH_MODE    ok (default), fail, hang, slow (1.2 s per graphql call), ratelimit, secondary, failnumber (every read of
#              an issue by number fails; the board listing works)
#   GH_RESET   the reset time of the GraphQL limit in ratelimit mode (seconds since 1970)
#   GH_PAGE    the most items of one page (default 100)
#   GH_ITEMS   when set, the board holds that many generated issues instead of the items of GH_DATA
# iteration 149 (#529), the read and the three mutations of the approval switch (createRef, createCommitOnBranch,
# createPullRequest); it logs 'read approval 1' and 'mutation <name> 1' in GH_LOG:
#   GH_ORIGIN     the bare repository whose branches and files are what GitHub has
#   GH_MUTATIONS  one JSON line {"name", "input"} per mutation
#   GH_MODE_FILE  when the file is there, its word is the mode (a running server's environment cannot change):
#                 failread, failref, failcommit, failpr (that call fails), hangref (createRef never answers), cut (the
#                 file's text is truncated)
code=""
IFS= read -r -d '' code <<'PY' || true
import json, os, re, subprocess, sys, time

argv = sys.argv[1:]
mode = os.environ.get("GH_MODE") or "ok"
mode_file = os.environ.get("GH_MODE_FILE")
if mode_file and os.path.exists(mode_file):
    with open(mode_file) as f:
        mode = f.read().strip() or mode

def log(text):
    with open(os.environ["GH_LOG"], "a") as f:
        f.write(text + "\n")

def die(text):
    sys.stderr.write(text + "\n")
    sys.exit(1)

log(" ".join(argv[:2]) + " prompt_disabled=" + os.environ.get("GH_PROMPT_DISABLED", ""))

if argv[:2] == ["api", "rate_limit"]:
    remaining = 0 if mode == "ratelimit" else 4000
    reset = int(os.environ.get("GH_RESET") or 0)
    print(json.dumps({"resources": {"core": {"remaining": 5000, "reset": reset},
                                    "graphql": {"remaining": remaining, "reset": reset}}}))
    sys.exit(0)
if argv[:2] != ["api", "graphql"]:
    log("UNEXPECTED " + " ".join(argv))
    die("fake gh: unexpected call " + " ".join(argv[:3]))

if mode == "fail":
    die("gh: could not connect to api.github.com\nsecond line\twith a\x01control character " + "x" * 400)
if mode in ("ratelimit", "secondary"):
    if mode == "ratelimit":
        die("gh: API rate limit exceeded for user ID 1.")
    die("gh: You have exceeded a secondary rate limit. Please wait a few minutes before you try again. (HTTP 403)")
if mode == "hang":
    time.sleep(30)
    sys.exit(1)
if mode == "slow":
    time.sleep(1.2)

# --- the call's query and variables ---
query, variables = None, {}
i = 2
while i < len(argv):
    a = argv[i]
    if a in ("-f", "-F", "--raw-field", "--field"):
        k, _, v = argv[i + 1].partition("=")
        if v.startswith("@"):
            v = sys.stdin.read() if v == "@-" else open(v[1:]).read()
        elif a in ("-F", "--field"):
            if re.match(r"^-?\d+$", v):
                v = int(v)
            elif v in ("true", "false", "null"):
                v = {"true": True, "false": False, "null": None}[v]
        if k == "query":
            query = v
        else:
            variables[k] = v
        i += 2
    elif a == "--input":
        body = json.loads(sys.stdin.read() if argv[i + 1] == "-" else open(argv[i + 1]).read())
        query = body["query"]
        variables.update(body.get("variables") or {})
        i += 2
    elif a in ("-H", "--header", "--hostname", "--jq", "-q"):
        if a in ("--jq", "-q"):
            die("fake gh: --jq is not supported")
        i += 2
    else:
        die("fake gh: unsupported argument " + a)

# --- the query ---
TOKEN = re.compile(r'\s+|,|#[^\n]*|(\.\.\.|"(?:\\.|[^"\\])*"|[A-Za-z_]\w*|-?\d+|[{}()\[\]:!$=@|&])')
tokens, pos = [], 0
while pos < len(query):
    m = TOKEN.match(query, pos)
    if not m:
        die("gh: Parse error at " + query[pos:pos + 20])
    if m.group(1):
        tokens.append(m.group(1))
    pos = m.end()
tokens.append("")
at = 0

def peek():
    return tokens[at]

def take(want=None):
    global at
    t = tokens[at]
    if want is not None and t != want:
        die("gh: Parse error: expected %s, got %s" % (want, t))
    at += 1
    return t

def value():
    t = take()
    if t == "$":
        return ("var", take())
    if t.startswith('"'):
        return json.loads(t)
    if t == "[":
        out = []
        while peek() != "]":
            out.append(value())
        take("]")
        return out
    if t == "{":
        out = {}
        while peek() != "}":
            k = take()
            take(":")
            out[k] = value()
        take("}")
        return out
    if re.match(r"^-?\d+$", t):
        return int(t)
    if t in ("true", "false", "null"):
        return {"true": True, "false": False, "null": None}[t]
    return t

def arguments():
    out = {}
    if peek() == "(":
        take()
        while peek() != ")":
            k = take()
            take(":")
            out[k] = value()
        take(")")
    return out

def directives():
    out = []
    while peek() == "@":
        take()
        out.append((take(), arguments()))
    return out

def selection():
    take("{")
    out = []
    while peek() != "}":
        if peek() == "...":
            take()
            if peek() == "on":
                take()
                cond = take()
                out.append(("inline", cond, directives(), selection()))
            elif peek() in ("{", "@"):
                out.append(("inline", None, directives(), selection()))
            else:
                out.append(("spread", take(), directives()))
            continue
        name = alias = take()
        if peek() == ":":
            take()
            name = take()
        args = arguments()
        dirs = directives()
        sub = selection() if peek() == "{" else None
        out.append(("field", alias, name, args, dirs, sub))
    take("}")
    return out

fragments, operation, defaults, kind = {}, None, {}, "query"
while peek():
    t = peek()
    if t == "fragment":
        take()
        name = take()
        take("on")
        cond = take()
        directives()
        fragments[name] = (cond, selection())
        continue
    if t in ("query", "mutation"):
        kind = take()
        if peek() not in ("(", "{"):
            take()
        if peek() == "(":
            take()
            while peek() != ")":
                take("$")
                name = take()
                take(":")
                while peek() not in (")", "$", "="):
                    take()
                if peek() == "=":
                    take()
                    defaults[name] = value()
            take(")")
    operation = selection()

def resolve(v):
    if isinstance(v, tuple):
        return variables.get(v[1], defaults.get(v[1]))
    if isinstance(v, list):
        return [resolve(x) for x in v]
    if isinstance(v, dict):
        return {k: resolve(x) for k, x in v.items()}
    return v

def skipped(dirs):
    for name, args in dirs:
        cond = resolve(args.get("if"))
        if (name == "skip" and cond) or (name == "include" and not cond):
            return True
    return False

class NotFound:
    def __init__(self, number):
        self.number = number

errors = []

def run(obj, sel, out):
    for s in sel:
        if s[0] == "field":
            _, alias, name, args, dirs, sub = s
            if skipped(dirs):
                continue
            if name == "__typename":
                out[alias] = obj["__typename"]
                continue
            if name not in obj:
                die("gh: Field '%s' doesn't exist on type '%s'" % (name, obj["__typename"]))
            v = obj[name]
            if callable(v):
                v = v({k: resolve(x) for k, x in args.items()})
            if isinstance(v, NotFound):
                # as GitHub: null for this one, an error that names it, and the others are answered
                out[alias] = None
                errors.append({"type": "NOT_FOUND", "path": ["repository", alias],
                               "message": "Could not resolve to an Issue with the number of %d." % v.number})
                continue
            out[alias] = shape(v, sub, out.get(alias))
        else:
            if s[0] == "spread":
                cond, sub = fragments[s[1]]
                dirs = s[2]
            else:
                cond, dirs, sub = s[1], s[2], s[3]
            if not skipped(dirs) and (cond is None or cond == obj["__typename"] or cond in obj.get("__is", ())):
                run(obj, sub, out)
    return out

def shape(v, sub, old):
    if isinstance(v, list):
        return [shape(x, sub, None) for x in v]
    if isinstance(v, dict):
        if sub is None:
            die("gh: Field must have selections on type '%s'" % v.get("__typename"))
        return run(v, sub, old if isinstance(old, dict) else {})
    return v

# --- the model ---
def node(typename, *interfaces, **fields):
    d = dict(fields)
    d["__typename"] = typename
    d["__is"] = interfaces
    return d

def connection(length, make, cap=100):
    def resolver(args):
        first, last = args.get("first"), args.get("last")
        if first is None and last is None:
            die("gh: You must provide a `first` or `last` value to properly paginate the connection.")
        n = first if first is not None else last
        if n > 100:
            die("gh: Requesting %d records on the connection exceeds the `first` limit of 100 records." % n)
        n = min(n, cap)
        after = args.get("after")
        start = int(after[1:]) if after else 0
        if first is None:
            start = max(0, length - n)
        end = min(length, start + n)
        nodes = [make(k) for k in range(start, end)]
        info = node("PageInfo", hasNextPage=end < length, hasPreviousPage=start > 0,
                    startCursor="c%d" % start, endCursor="c%d" % end if nodes else None)
        return node("Connection", totalCount=length, pageInfo=info, nodes=nodes,
                    edges=[node("Edge", node=x, cursor="c%d" % (start + k + 1)) for k, x in enumerate(nodes)])
    return resolver

def listed(values, cap=100):
    return connection(len(values), lambda k: values[k], cap)

with open(os.environ["GH_DATA"]) as f:
    data = json.load(f)
BASE = "https://github.com/acme/widgets"
repository = node("Repository", name="widgets", nameWithOwner="acme/widgets", url=BASE,
                  owner=node("Organization", login="acme"))

fork = node("Repository", name="widgets", nameWithOwner="someone/widgets", url="https://github.com/someone/widgets",
            owner=node("User", login="someone"))

# --- the branches and files of GH_ORIGIN ---
def origin(*args):
    done = subprocess.run(["git", "--git-dir", os.environ["GH_ORIGIN"]] + list(args), stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL)
    return done.stdout if done.returncode == 0 else None

def read_approval():
    if not getattr(read_approval, "logged", False):
        read_approval.logged = True
        log("read approval 1")
    if mode == "failread":
        die("gh: boom in the read")

def blob(oid, path):
    data = origin("show", "%s:%s" % (oid, path))
    if data is None:
        return None
    text = data.decode("utf-8")
    cut = mode == "cut"
    return node("Blob", "GitObject", "Node", text=text[:20] if cut else text, isTruncated=cut, isBinary=False,
                byteSize=len(data), oid="b" * 40)

def commit(oid):
    def file(args):
        found = blob(oid, args.get("path"))
        return found and node("TreeEntry", path=args.get("path"), type="blob", object=found)
    return node("Commit", "GitObject", "Node", oid=oid, id="C_" + oid, abbreviatedOid=oid[:7], file=file,
                url="%s/commit/%s" % (BASE, oid))

def head_of(branch):
    out = origin("rev-parse", "--verify", "-q", "refs/heads/" + branch)
    return out.decode().strip() if out else None

def ref_node(name, oid):
    return node("Ref", "Node", id="REF_1", name=name, prefix="refs/heads/", target=commit(oid))

def ref(args):
    read_approval()
    name = re.sub(r"^refs/heads/", "", args.get("qualifiedName") or "")
    oid = head_of(name)
    return oid and ref_node(name, oid)

def git_object(args):
    read_approval()
    expression = args.get("expression") or ""
    branch, colon, path = expression.partition(":")
    branch = re.sub(r"^refs/heads/", "", branch)
    oid = head_of(branch) or branch
    return blob(oid, path) if colon else commit(oid)

repository["id"] = "R_1"
repository["ref"] = ref
repository["object"] = git_object

def mutated(name, args):
    log("mutation %s 1" % name)
    with open(os.environ["GH_MUTATIONS"], "a") as f:
        f.write(json.dumps({"name": name, "input": args.get("input")}) + "\n")
    if name == "createRef" and mode == "hangref":
        time.sleep(30)
        sys.exit(1)
    if mode == {"createRef": "failref", "createCommitOnBranch": "failcommit", "createPullRequest": "failpr"}[name]:
        die("gh: boom in " + name)

def create_ref(args):
    mutated("createRef", args)
    given = args.get("input") or {}
    return node("CreateRefPayload", clientMutationId=None,
                ref=ref_node(re.sub(r"^refs/heads/", "", given.get("name", "")), given.get("oid", "")))

def create_commit(args):
    mutated("createCommitOnBranch", args)
    return node("CreateCommitOnBranchPayload", clientMutationId=None, commit=commit("c" * 40), ref=None)

def create_pull(args):
    mutated("createPullRequest", args)
    made = pull({"number": 777, "title": "switch", "state": "OPEN", "head": "switch", "at": "2027-01-15T08:00:00Z"})
    made["id"] = "PR_777"
    return node("CreatePullRequestPayload", clientMutationId=None, pullRequest=made)

mutation_root = node("Mutation", createRef=create_ref, createCommitOnBranch=create_commit, createPullRequest=create_pull)

def label_list(names):
    return listed([node("Label", name=x) for x in names])

def pull(p):
    return node("PullRequest", "Node", "Closable", number=p["number"], title=p["title"], state=p["state"],
                isDraft=p.get("draft", False), headRefName=p["head"], url="%s/pull/%d" % (BASE, p["number"]),
                createdAt=p["at"], updatedAt=p["at"], merged=p["state"] == "MERGED",
                mergedAt=p["at"] if p["state"] == "MERGED" else None,
                closedAt=p["at"] if p["state"] != "OPEN" else None, repository=repository,
                labels=label_list([]),
                closingIssuesReferences=listed([node("Issue", number=n, repository=repository) for n in p.get("closes", [])]),
                baseRefName=p.get("base", "main"), isCrossRepository=p.get("cross", False),
                headRepository=fork if p.get("cross") else repository,
                headRepositoryOwner=node("User", login="someone") if p.get("cross") else node("Organization", login="acme"))

def pulls(args):
    rows = sorted(data["prs"], key=lambda p: p["at"])
    order = args.get("orderBy")
    if order and order.get("direction") == "DESC":
        rows.reverse()
    states = args.get("states")
    if states:
        states = states if isinstance(states, list) else [states]
        rows = [p for p in rows if p["state"] in states]
    return listed([pull(p) for p in rows])(args)

repository["pullRequests"] = pulls

FIELD_IDS = {name: "PVTF_%d" % k for k, name in enumerate(data["fields"])}

def project_field(name):
    kind = "ProjectV2Field" if name in ("Title", "Labels") else "ProjectV2SingleSelectField"
    return node(kind, "ProjectV2FieldCommon", "ProjectV2FieldConfiguration", name=name, id=FIELD_IDS[name],
                dataType="SINGLE_SELECT")

def field_values(row):
    out = []
    def add(kind, of, **kw):
        out.append(node(kind, "ProjectV2ItemFieldValueCommon", field=project_field(of), **kw))
    add("ProjectV2ItemFieldTextValue", "Title", text=row["title"])
    if row.get("labels"):
        add("ProjectV2ItemFieldLabelValue", "Labels", labels=label_list(row["labels"]))
    for key, name in (("status", "Status"), ("priority", "Priority"), ("area", "Area")):
        if row.get(key):
            add("ProjectV2ItemFieldSingleSelectValue", name, name=row[key], optionId="o_" + row[key])
    return out

def content(row):
    kind, n = row["type"], row.get("number")
    if kind == "DRAFT_ISSUE":
        return node("DraftIssue", "Node", title=row["title"], id="DI_" + row["id"], body="")
    typ, path = ("Issue", "issues") if kind == "ISSUE" else ("PullRequest", "pull")
    if typ == "Issue":
        card = {"status": row.get("status"), "archived": row.get("archived", False)}
        return issue_node(row, card)
    closing = [p for p in data["prs"] if n in p.get("closes", [])]
    return node(typ, "Node", "Closable", number=n, title=row["title"], url="%s/%s/%d" % (BASE, path, n),
                state="OPEN", repository=repository, labels=label_list(row.get("labels", [])),
                closedByPullRequestsReferences=listed([pull(p) for p in closing]),
                timelineItems=listed([]), isDraft=False, headRefName="feat/item")

# an issue of a fixture: title and, when a case needs them, body, state (OPEN, CLOSED), stateReason, blockedBy (numbers,
# or {"number", "repo"} for another repository), parent ({"number", "labels"}) and labels; card: its card on the project
# ({"status", "archived"}), or None when it is not on it
def issue_node(row, card):
    n = row["number"]
    def blocker(b):
        b = b if isinstance(b, dict) else {"number": b}
        repo = node("Repository", nameWithOwner=b["repo"]) if "repo" in b else repository
        return node("Issue", number=b["number"], repository=repo)
    parent = row.get("parent")
    if parent:
        parent = node("Issue", number=parent["number"], labels=label_list(parent.get("labels", [])))
    cards = []
    if card is not None:
        status = card.get("status")
        owner_node = node("Organization", login="acme")
        cards.append(node("ProjectV2Item", "Node", isArchived=card.get("archived", False),
                          project=node("ProjectV2", number=1, owner=owner_node),
                          fieldValueByName=lambda a: node("ProjectV2ItemFieldSingleSelectValue", name=status)
                          if status else None))
    closing = [p for p in data["prs"] if n in p.get("closes", [])]
    return node("Issue", "Node", "Closable", number=n, title=row["title"], url="%s/issues/%d" % (BASE, n),
                state=row.get("state", "OPEN"), stateReason=row.get("stateReason"), body=row.get("body", ""),
                repository=repository, labels=label_list(row.get("labels", [])), parent=parent or None,
                blockedBy=listed([blocker(b) for b in row.get("blockedBy", [])]),
                projectItems=listed(cards),
                closedByPullRequestsReferences=listed([pull(p) for p in closing]),
                timelineItems=listed([]), isDraft=False, headRefName="feat/item")

def issue_by_number(args):
    n = args.get("number")
    if mode == "failnumber":
        die("gh: could not read an issue by its number")
    for row in data["items"]:
        if row["type"] == "ISSUE" and row.get("number") == n:
            return issue_node(row, {"status": row.get("status"), "archived": row.get("archived", False)})
    for row in data.get("issues", []):
        if row["number"] == n:
            return issue_node(row, row.get("card"))
    return NotFound(n)

repository["issue"] = issue_by_number

def item(row):
    values = field_values(row)
    def by_name(args):
        for v in values:
            if v["field"]["name"] == args.get("name"):
                return v
        return None
    return node("ProjectV2Item", "Node", id=row["id"], type=row["type"], isArchived=row.get("archived", False),
                createdAt="2027-01-01T00:00:00Z", updatedAt="2027-01-01T00:00:00Z", content=content(row),
                fieldValues=listed(values), fieldValueByName=by_name)

def items(args):
    cap = int(os.environ.get("GH_PAGE") or 100)
    generated = os.environ.get("GH_ITEMS")
    if generated:
        rows = lambda k: {"id": "PVTI_G%05d" % k, "type": "ISSUE", "number": 1000 + k, "title": "generated",
                          "status": "Backlog"}
        length = int(generated)
    else:
        all_rows = data["items"]
        if "-is:archived" in (args.get("query") or ""):
            all_rows = [r for r in all_rows if not r.get("archived")]
        rows = lambda k: all_rows[k]
        length = len(all_rows)
    return connection(length, lambda k: item(rows(k)), cap)(args)

def field_by_name(args):
    if args.get("name") not in FIELD_IDS:
        die("gh: Could not resolve to a ProjectV2 field with the name %s." % args.get("name"))
    return project_field(args["name"])

def project(args):
    return node("ProjectV2", "Node", id="PVT_1", title="Board", number=1, url="https://github.com/orgs/acme/projects/1",
                items=items, fields=listed([project_field(x) for x in data["fields"]]), field=field_by_name)

owner = node("Organization", "ProjectV2Owner", "RepositoryOwner", login="acme", id="O_1", projectV2=project,
             repository=lambda a: repository)
root = node("Query", repository=lambda a: repository, repositoryOwner=lambda a: owner,
            organization=lambda a: owner, user=lambda a: owner,
            rateLimit=lambda a: node("RateLimit", cost=2, remaining=4000, limit=5000, resetAt="2027-01-15T09:00:00Z"))

if operation is None:
    die("gh: A query attribute must be specified and must be a string.")
answer = {"data": run(mutation_root if kind == "mutation" else root, operation, {})}
if errors:
    answer["errors"] = errors
sys.stdout.write(json.dumps(answer))
if errors:
    die("gh: " + errors[0]["message"])
PY
# shellcheck disable=SC2086
exec ${NM_PY:-python3} -c "$code" "$@"
