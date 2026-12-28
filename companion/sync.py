"""companion/sync.py - the sync, once or on an interval: the configuration, the local part and the board part (iteration
140, #520)."""
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time

import store

CONFIG = ".claude/nightmill.json"
DATABASE = ".git/nightmill/state.db"  # the default of companion.database, in scripts/drive.sh too
MAX_PAGES = 20
REASON_LENGTH = 300
LOCK_SECONDS = 30  # how long a sync waits for another one to end


class Stop(Exception):
    """The sync cannot start: one line, exit 2."""


class PartFailed(Exception):
    """One part of the sync failed; the other one still runs. retry_at: the time before which it is not tried again."""

    def __init__(self, reason, retry_at=None):
        super().__init__(reason)
        self.retry_at = retry_at


class Waiting(Exception):
    """The board part waits for the end of a rate limit; nothing is recorded."""


def one_line(text):
    """The text as one line without control characters, at most REASON_LENGTH characters."""
    text = re.sub(r"[\x00-\x1f\x7f-\x9f\u2028\u2029]+", " ", text).strip()
    return text[:REASON_LENGTH].rstrip()


def now_seconds():
    """The seconds since 1970, from NIGHTMILL_CLOCK_FILE when a test sets it (scripts/lib/ledger.sh)."""
    seconds = int(time.time())
    clock = os.environ.get("NIGHTMILL_CLOCK_FILE")
    if clock:
        try:
            with open(clock, encoding="ascii") as f:
                line = f.readline().strip()
        except (OSError, ValueError):
            line = ""
        if re.fullmatch(r"[0-9]{1,12}", line):
            seconds = int(line)
        else:
            sys.stderr.write("sync: NIGHTMILL_CLOCK_FILE is not usable; using the system clock\n")
    return seconds


def stamp(seconds):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(seconds))


def now():
    return stamp(now_seconds())


# --- the configuration: the rule of scripts/lib/baseconfig.sh; a change to one is a change to the other ---

def git(folder, *args):
    """The output of a git command as bytes, or None when it fails."""
    try:
        done = subprocess.run(("git",) + args, cwd=folder, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL)
    except OSError:
        raise Stop("git cannot be run")
    return done.stdout if done.returncode == 0 else None


def parse_config(text, where):
    try:
        config = json.loads(text.decode("utf-8-sig"))
    except ValueError as e:
        raise Stop("the configuration %s is not valid JSON: %s" % (where, e))
    if not isinstance(config, dict):
        raise Stop("the configuration %s is not a JSON object" % where)
    return config


def get(config, path, default=None):
    """The value at a dotted path, or the default when it is absent."""
    for name in path.split("."):
        if not isinstance(config, dict) or name not in config:
            return default
        config = config[name]
    return config


def text_of(config, path, default):
    """The string at a dotted path; absent, empty or no string is the default."""
    value = get(config, path)
    return value if isinstance(value, str) and value else default


def base_config(main):
    """The configuration on the base branch, or the working tree's where the rule falls back to it."""
    head = (git(main, "symbolic-ref", "-q", "--short", "refs/remotes/origin/HEAD") or b"").decode().strip()
    if not head:
        if git(main, "for-each-ref", "--count=1", "refs/remotes/origin"):
            raise Stop("origin/HEAD is not set, so the base branch's configuration cannot be found; "
                       "run git remote set-head origin --auto once")
        return working_config(main, "no branch of origin is known")
    shown = git(main, "show", "origin/HEAD:" + CONFIG)
    if shown is None:
        return working_config(main, "origin/HEAD has no " + CONFIG)
    config = parse_config(shown, "on origin/HEAD")
    base = text_of(config, "git.baseBranch", "main")
    if head != "origin/" + base:
        shown = git(main, "show", "origin/%s:%s" % (base, CONFIG))
        if shown is None:
            raise Stop("origin/%s has no %s (git.baseBranch of the configuration on origin/HEAD)" % (base, CONFIG))
        config = parse_config(shown, "on origin/" + base)
    return config


def working_config(main, why):
    sys.stderr.write("nightmill: %s; the configuration is read from the working tree.\n" % why)
    path = os.path.join(main, CONFIG)
    try:
        with open(path, "rb") as f:
            return parse_config(f.read(), path)
    except OSError:
        raise Stop("no %s (run /nightmill:init)" % path)


def sync_seconds(config):
    """The seconds between two syncs of the watch."""
    value = get(config, "companion.syncSeconds", 300)
    if type(value) is not int or not 60 <= value <= 3600:
        raise Stop("companion.syncSeconds must be a whole number from 60 to 3600, got %s" % json.dumps(value))
    return value


def gh_seconds(config):
    value = get(config, "github.ghTimeoutSeconds")
    if type(value) is int and 1 <= value <= 600:
        return value
    if value is not None:
        sys.stderr.write("sync: github.ghTimeoutSeconds must be a whole number from 1 to 600; 60 is used\n")
    return 60


# --- the local part (decision 4): it only reads the files, and makes no GitHub call ---

def read_file(path):
    """The bytes of a file, or None when it does not exist."""
    try:
        with open(path, "rb") as f:
            return f.read()
    except FileNotFoundError:
        return None
    except OSError as e:
        raise PartFailed("%s cannot be read: %s" % (path, e.strerror))


def record_rows(data):
    """A row for every complete line of ledger.tsv; a last line without a line feed waits for the next sync."""
    rows = []
    for number, line in enumerate(data.split(b"\n")[:-1], 1):
        text = line.decode("utf-8", "replace")
        fields = text.split("\t")
        rows.append((number, fields[0] or None, (fields[1] or None) if len(fields) > 1 else None, text))
    return rows


def slot_row(slot, data):
    """The row of one marker, in the column order of store.TABLES. One that is not a JSON object is a busy slot too, as
    in slot.sh, and has only its text."""
    text = data.decode("utf-8", "replace")
    try:
        marker = json.loads(text)
    except (ValueError, RecursionError):
        marker = None
    if not isinstance(marker, dict):
        marker = {}

    def field(name):
        value = marker.get(name)
        # an escaped half of a surrogate pair is valid JSON, but no text that SQLite can store
        return value.encode("utf-8", "replace").decode("utf-8") if isinstance(value, str) and value else None

    pid = marker.get("pid")
    if type(pid) is not int or not 0 < pid < 2 ** 63:
        pid = None
    # the pair counts only when both are usable: the rule of marker_fields in scripts/slot.sh
    issue, issue_kind = marker.get("issue"), marker.get("issueKind")
    if type(issue) is not int or not 1 <= issue <= 999999999 or issue_kind not in ("story", "bug"):
        issue = issue_kind = None
    return (slot, field("state"), pid, field("branch"), field("since"), issue, issue_kind, field("skill"),
            field("role"), field("step"), field("reported"), text)


def local_part(config, main, db):
    root = text_of(config, "worktrees.root", "../%s-wt" % os.path.basename(main))
    folder = os.path.join(main, root, ".slots")
    try:
        names = os.listdir(folder)
    except FileNotFoundError:
        names = []
    except OSError as e:
        raise PartFailed("%s cannot be read: %s" % (folder, e.strerror))
    record = record_rows(read_file(os.path.join(folder, "ledger.tsv")) or b"")
    slots = []
    for name in names:
        match = re.fullmatch(r"slot-([1-9][0-9]{0,8})\.json", name)
        data = read_file(os.path.join(folder, name)) if match else None
        if data is not None:  # None: the slot was released after the folder was listed
            slots.append(slot_row(int(match.group(1)), data))
    with store.transaction(db):
        store.replace_rows(db, "record", record)
        store.replace_rows(db, "slots", slots)
        store.record_success(db, "local", now())
    return "%d record lines, %d busy slots" % (len(record), len(slots))


# --- the board part (decision 5) ---

QUERY = """
query($owner: String!, $repo: String!, $number: Int!, $after: String, $first: Boolean!,
      $status: String!, $priority: String!, $area: String!) {
  repositoryOwner(login: $owner) { ... on ProjectV2Owner { projectV2(number: $number) {
    field(name: $status) @include(if: $first) { ... on ProjectV2SingleSelectField { id } }
    items(first: 100, after: $after) {
      pageInfo { hasNextPage endCursor }
      nodes {
        id isArchived
        status: fieldValueByName(name: $status) { ...option }
        priority: fieldValueByName(name: $priority) { ...option }
        area: fieldValueByName(name: $area) { ...option }
        content {
          __typename
          ... on DraftIssue { title }
          ... on Issue { number title url labels(first: 100) { nodes { name } } }
          ... on PullRequest { number title url labels(first: 100) { nodes { name } } }
        }
      }
    }
  } } }
  repository(owner: $owner, name: $repo) @include(if: $first) {
    pullRequests(first: 100, orderBy: {field: CREATED_AT, direction: DESC}) {
      nodes {
        number title url state isDraft headRefName updatedAt
        closingIssuesReferences(first: 100) { nodes { number } }
      }
    }
  }
}
fragment option on ProjectV2ItemFieldSingleSelectValue { name }
"""


def end_process(process):
    """End a gh that has not answered. On Windows gh may be a .cmd, whose children have to go too."""
    if os.name == "nt":
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(process.pid)], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        process.terminate()
    try:
        process.wait(2)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


def gh_api(what, deadline, seconds, body=None):
    """The exit code, the output and the error text of 'gh api <what>'. The body goes through standard input, so no
    shell on the way can change it."""
    program = shutil.which("gh")
    if not program:
        raise PartFailed("gh is not installed or not on the PATH")
    # files, not pipes: a child that outlives gh cannot keep the sync waiting for the end of a pipe
    with tempfile.TemporaryFile() as sent, tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        sent.write(body or b"")
        sent.seek(0)
        try:
            process = subprocess.Popen([program, "api", what] + (["--input", "-"] if body else []), stdin=sent,
                                       stdout=out, stderr=err, env=dict(os.environ, GH_PROMPT_DISABLED="1"))
        except OSError as e:
            raise PartFailed("gh cannot be run: %s" % e.strerror)
        try:
            code = process.wait(max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            raise PartFailed("no answer from gh api %s within %d s (github.ghTimeoutSeconds)" % (what, seconds))
        finally:
            if process.poll() is None:
                end_process(process)
        out.seek(0)
        err.seek(0)
        return code, out.read(), err.read().decode("utf-8", "replace")


def rate_limited(error):
    """Whether gh's error text is a rate limit: the rule of gh_rate_limited in scripts/lib/gh.sh; a change to one is a
    change to the other."""
    lines = error.lower().split("\n")
    return any("http 429" in line or ("rate limit" in line and "exceeded" in line) for line in lines)


def rate_limit_failure(seconds):
    """The failure of a rate limit, with its kind and its reset from one call of gh api rate_limit: the rules of
    gh_rate_line in scripts/lib/gh.sh; a change to one is a change to the other."""
    try:
        code, out, _ = gh_api("rate_limit", time.monotonic() + seconds, seconds)
        answer = json.loads(out.decode("utf-8")) if code == 0 else None
    except (PartFailed, ValueError):
        answer = None

    def whole(path):
        value = get(answer, "resources." + path)
        return value if type(value) is int and 0 <= value < 10 ** 12 else None

    kind, reset = "the reset time could not be read; 60 s assumed", None
    graphql_left, core_left = whole("graphql.remaining"), whole("core.remaining")
    if graphql_left is not None and core_left is not None:
        if graphql_left == 0:
            name, reset = "the GraphQL limit", whole("graphql.reset")
        elif core_left == 0:
            name, reset = "the REST limit", whole("core.reset")
        else:
            kind = "a secondary limit; GitHub names no time, 60 s assumed"
        if reset is not None:
            kind = name
    at = now_seconds()
    if reset is None or reset <= at:
        reset = at + 60
    retry_at = stamp(reset)
    return PartFailed("GitHub rate limit exceeded (%s); it resets at %s" % (kind, retry_at), retry_at)


def graphql(variables, deadline, seconds):
    """The data of one GraphQL request."""
    body = json.dumps({"query": QUERY, "variables": variables}).encode()
    code, out, error = gh_api("graphql", deadline, seconds, body)
    if code != 0:
        if rate_limited(error):
            raise rate_limit_failure(seconds)
        raise PartFailed(one_line(error) or "gh api graphql failed")
    try:
        data = json.loads(out.decode("utf-8"))["data"]
    except (ValueError, KeyError, TypeError):
        data = None
    if not isinstance(data, dict):
        raise PartFailed("gh api graphql gave no data")
    return data


def pull_state(pull):
    if pull["state"] in ("MERGED", "CLOSED"):
        return pull["state"].lower()
    return "draft" if pull["isDraft"] else "open"


def linked_pull(number, want_spec, spec_prefix, pulls):
    """The pull request /status shows for the issue: pick() and score() of scripts/lib/status.awk, the same rule; a
    change to one is a change to the other."""
    best = best_score = None
    for pull in pulls:
        closes = any(issue["number"] == number for issue in pull["closingIssuesReferences"]["nodes"] if issue)
        if not closes and "(#%d)" % number not in pull["title"]:
            continue
        if (spec_prefix != "" and pull["headRefName"].startswith(spec_prefix)) != want_spec:
            continue
        rank = {"open": 3, "draft": 3, "merged": 2, "closed": 1}[pull_state(pull)]
        score = (rank, pull["updatedAt"])
        if best is None or score > best_score:
            best, best_score = pull, score
    return best


def item_row(node, config, pulls):
    """The row of one project item, in the column order of store.TABLES."""
    content = node["content"]
    kind = content["__typename"]
    number = content.get("number")
    status, priority, area = ((node[name] or {}).get("name") for name in ("status", "priority", "area"))
    labels = sorted(label["name"] for label in content.get("labels", {}).get("nodes", []) if label)
    pull = None
    if kind == "Issue":
        spec_statuses = (text_of(config, "board.statuses.spec", "Spec"),
                         text_of(config, "board.statuses.specReview", "Spec review"))
        pull = linked_pull(number, status in spec_statuses, get(config, "git.specPrefix", "spec/"), pulls)
    link = (pull["number"], pull_state(pull), pull["url"]) if pull else (None, None, None)
    return (node["id"], kind, number, content["title"], content.get("url"), status, priority, area,
            json.dumps(labels, ensure_ascii=False)) + link


def read_board(config):
    """The rows of every item of the board that is not archived."""
    seconds = gh_seconds(config)
    deadline = time.monotonic() + seconds  # one limit for all calls of the sync
    status_field = text_of(config, "board.statusField", "Status")
    variables = {
        "owner": config["github"]["owner"], "repo": config["github"]["repo"],
        "number": config["github"]["projectNumber"], "after": None, "first": True, "status": status_field,
        "priority": text_of(config, "board.priorityField", "Priority"),
        "area": text_of(config, "board.areaField", "Area"),
    }
    nodes, pulls = [], []
    for page in range(1, MAX_PAGES + 1):
        data = graphql(variables, deadline, seconds)
        project = (data.get("repositoryOwner") or {}).get("projectV2")
        if not project:
            raise PartFailed("gh api graphql gave no board items")
        if page == 1:
            if not project["field"]:
                raise PartFailed("the board has no single select field %s (board.statusField)" % status_field)
            if not data["repository"]:
                raise PartFailed("gh api graphql gave no pull requests")
            pulls = [pull for pull in data["repository"]["pullRequests"]["nodes"] if pull]
        nodes += project["items"]["nodes"]
        info = project["items"]["pageInfo"]
        if not info["hasNextPage"]:
            # an item whose content the account may not see has none, and so nothing to copy
            return [item_row(node, config, pulls) for node in nodes
                    if node and node["content"] and not node["isArchived"]]
        variables.update(after=info["endCursor"], first=False)
    raise PartFailed("the board has more than %d items; a list that is cut is not stored" % (MAX_PAGES * 100))


def board_part(config, db):
    reason, retry_at = store.waiting(db, "board")
    if retry_at and now() < retry_at:  # both have the form of stamp(), so the order of the text is the order in time
        raise Waiting(reason)
    rows = read_board(config)
    with store.transaction(db):
        store.replace_rows(db, "items", rows)
        store.record_success(db, "board", now())
    return "%d items" % len(rows)


# --- the command ---

def start(create=True):
    """The configuration, the main checkout, the database's path and the seconds between two syncs. Without create
    nothing is made on the disk."""
    gitdir = git(None, "rev-parse", "--path-format=absolute", "--git-common-dir")
    if gitdir is None:
        raise Stop("run it from inside a git checkout of the project")
    gitdir = os.path.realpath(os.fsdecode(gitdir).rstrip("\r\n"))
    main_checkout = os.path.dirname(gitdir)
    config = base_config(main_checkout)
    number = get(config, "github.projectNumber")
    if not (text_of(config, "github.owner", "") and text_of(config, "github.repo", "") and type(number) is int):
        raise Stop("github.owner, github.repo and github.projectNumber are needed in the configuration")
    seconds = sync_seconds(config)  # before the path, which may create a folder
    value = get(config, "companion.database", "")
    path = store.database_path(DATABASE if value == "" else value, main_checkout, gitdir,
                               lambda name: git(main_checkout, "check-ignore", "-q", "--", name) is not None, create)
    return config, main_checkout, path, seconds


def run_part(db, source, part):
    """Run one part and record its failure. None and what it copied, or "waiting" or "failed" and the reason."""
    try:
        return None, part()
    except Waiting as e:
        return "waiting", str(e)
    except Exception as e:  # an error nobody foresaw is recorded too, and does not end the other part or the watch
        known = isinstance(e, (PartFailed, sqlite3.Error))
        reason = one_line(str(e) if known else "unexpected %s: %s" % (type(e).__name__, e))
        try:
            with store.transaction(db):
                store.record_failure(db, source, now(), reason, getattr(e, "retry_at", None))
        except sqlite3.Error as error:
            sys.stderr.write("sync: the failure was not recorded: %s\n" % one_line(str(error)))
        return "failed", reason


def sync_parts(config, main_checkout, db):
    """Both parts; one that fails or waits does not stop the other. 0 when both succeeded, else 1."""
    code = 0
    parts = (("local", lambda: local_part(config, main_checkout, db)), ("board", lambda: board_part(config, db)))
    for source, part in parts:
        problem, text = run_part(db, source, part)
        print("%s: %s%s" % (source, problem + ": " if problem else "", text), flush=True)
        if problem:
            code = 1
    return code


def sync_board(config, path, db):
    """The board part alone, under the sync lock and without output. None, or the reason why it was not read."""
    try:
        with store.lock(path + ".sync-lock", LOCK_SECONDS):
            problem, text = run_part(db, "board", lambda: board_part(config, db))
    except store.Locked:
        return "another sync is running"
    except store.CannotOpen as e:
        return str(e)
    return text if problem else None


def stopped(why, code):
    sys.stderr.write("sync: %s\n" % one_line(str(why)))
    return code


def sync_once(config, main_checkout, path):
    """One sync under the sync lock, which also covers the creation of the database; its exit code."""
    try:
        with store.lock(path + ".sync-lock", LOCK_SECONDS):
            db = store.open_database(path)
            try:
                return sync_parts(config, main_checkout, db)
            finally:
                db.close()
    except store.Locked:
        return stopped("another sync is running", 1)
    except store.CannotOpen as e:
        return stopped(e, 2)


def watch(config, main_checkout, path, seconds):
    """One sync at once, then one every so many seconds after the end of the last, until Ctrl-C. Only a first sync that
    cannot start ends it. For the tests only, NIGHTMILL_SYNC_WAITS=<k> prints the waits and ends after the k-th."""
    waits = os.environ.get("NIGHTMILL_SYNC_WAITS", "")
    left = int(waits) if re.fullmatch(r"[1-9][0-9]{0,3}", waits) else None
    code = sync_once(config, main_checkout, path)
    if code == 2:
        return code
    while True:
        if left is None:
            time.sleep(seconds)
        else:
            print("sync: the next sync is in %d s" % seconds, flush=True)
            left -= 1
            if left == 0:
                return 0
        sync_once(config, main_checkout, path)


def main(watching=False):
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
    try:
        config, main_checkout, path, seconds = start()
        if not watching:
            return sync_once(config, main_checkout, path)
        with store.lock(path + ".watch-lock"):  # held between the syncs too, so that a second watch ends at once
            return watch(config, main_checkout, path, seconds)
    except store.Locked:
        return stopped("another sync --watch is running", 1)
    except (Stop, store.CannotOpen) as e:
        return stopped(e, 2)
