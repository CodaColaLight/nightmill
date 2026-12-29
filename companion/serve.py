"""companion/serve.py - the page's server on the local machine (iteration 145, #525, decisions 1, 3 and 4). A load only
reads: no GitHub call, no file written. A button of the page changes one of the two queues through queue_command.py
(iteration 147, #527, decisions 5 to 7), opens the pull request of the approval switch through approval.py (iteration 149,
#529, decisions 7 to 9), or grants one more run through grant.py (iteration 148, #528, decision 3), and nothing else can be
changed."""
import os
import re
import socketserver
import sqlite3
import sys
import threading
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import approval
import grant
import page
import queue_command
import store
import sync
import tasks

ADDRESS = "127.0.0.1"
HEADERS = (
    ("Cache-Control", "no-store"),
    ("X-Content-Type-Options", "nosniff"),
    ("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'self'; "
                                "frame-ancestors 'none'"),
)
BODY_LIMIT = 1000  # bytes of a form
RESULTS = 5  # how many results of changes are kept
# the whole body of a form the page sends; nothing else reaches a queue. An issue cannot move beside itself.
CHANGE = re.compile(rb"change=((?:add|remove)\+%(n)s|move\+(%(n)s)\+(?:before|after)\+(?!\2\Z)%(n)s)"
                    % {b"n": rb"[1-9][0-9]{0,8}"})
SWITCH = re.compile(rb"approval=(off|on)")
# an issue and the time of its stop, whose colons a browser encodes
GRANT = re.compile(rb"grant=([1-9][0-9]{0,8}\+[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}%3A[0-9]{2}%3A[0-9]{2}Z)")
FORMS = {"/queue": CHANGE, "/spec-queue": CHANGE, "/approval": SWITCH, "/grant": GRANT}  # path -> the body it takes


class NoDatabase(Exception):
    """No sync has made the database yet."""


def open_state():
    """The configuration, where it came from, a read-only connection to the database, its path and the main checkout."""
    config, main_checkout, path, _, source = sync.start(create=False)
    # an empty file is one that a first sync is still filling
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        raise NoDatabase("there is no database yet; run companion sync first")
    return config, source, store.open_read_only(path), path, main_checkout


CANNOT_READ = (sync.Stop, store.CannotOpen, NoDatabase, OSError, sqlite3.Error)


def read_state(config, source, db):
    """What the page shows, read in one transaction."""
    db.execute("BEGIN")
    items = db.execute("SELECT number, title, status, labels, pr_state FROM items WHERE type = 'Issue' "
                       "ORDER BY number").fetchall()
    record = [row[0] for row in db.execute("SELECT text FROM record ORDER BY line")]
    slots = db.execute("SELECT slot, state, branch, issue, skill, role, step, reported FROM slots ORDER BY slot").fetchall()
    syncs = {row[0]: row[1:] for row in db.execute("SELECT source, ok_at, failed_at, reason, retry_at FROM sync")}
    # a database an older version wrote last can be without these three
    tables = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    issues, queues = [], {"queue": [], "spec_queue": []}
    if "issues" in tables:
        issues = db.execute("SELECT number, title, state, card, status, depends_on, paused_epic FROM issues").fetchall()
    for table in queues.keys() & tables:
        queues[table] = [row[0] for row in db.execute("SELECT issue FROM %s ORDER BY position" % table)]
    return tasks.State(config, approval.Setting(config, source), items, issues, record, slots, queues["queue"],
                       queues["spec_queue"], syncs)


def answer(path, results):
    """The status and the document of one request, from one read of the configuration and the database."""
    asks = path == "/approval"
    try:
        config, source, db, _, _ = open_state()
        with closing(db):
            state = read_state(config, source, db)
    except CANNOT_READ as e:
        return 503, page.failure(str(e), reloads=not asks)
    return 200, page.question(state) if asks else page.document(config, state, results)


def grant_run(value):
    """Grant one more run for '<n>+<time of the stop>': the line of the result, and whether it is an error."""
    number, at = value.replace("%3A", ":").split("+")
    issue = int(number)
    try:
        config, source, db, path, main_checkout = open_state()
        with closing(db):
            open_tasks = {task.number for task in read_state(config, source, db).tasks()}
        grant.give(config, main_checkout, issue, at, open_tasks)
    except grant.Refused as e:
        return "grant: refused: %s" % e, True
    except CANNOT_READ + (sync.PartFailed,) as e:
        return "grant: failed: %s" % sync.one_line(str(e)), True
    sync.sync_local(config, main_checkout, path)  # so that the page shows the grant at once
    return "grant: #%d gets one more run" % issue, False


class Handler(BaseHTTPRequestHandler):
    timeout = 30  # a browser opens connections it does not use

    def own_host(self):
        """The Host of the request when it is this server's own, else None: a web site could point its own name at this
        machine and read the page."""
        host = self.headers.get("Host", "").strip().lower()
        return host if host in ["%s:%d" % (name, self.server.server_port) for name in (ADDRESS, "localhost")] else None

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if self.own_host() is None:
            self.send_error(403)
        elif path not in ("/", "/approval"):
            self.send_error(404)
        else:
            status, text = answer(path, self.server.results())
            body = text.encode("utf-8", "replace")
            self.send_response(status)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)

    do_HEAD = do_GET  # a method without a function here is 501, from the base class

    def do_POST(self):
        lengths = self.headers.get_all("Content-Length", [])
        length = int(lengths[0]) if len(lengths) == 1 and re.fullmatch(r"[0-9]{1,4}", lengths[0].strip()) else None
        fits = length is not None and length <= BODY_LIMIT
        # read before any answer, so that the browser gets an error instead of a closed connection
        body = self.rfile.read(length) if fits else b""
        host, path = self.own_host(), self.path.split("?", 1)[0]
        change = FORMS[path].fullmatch(body) if path in FORMS else None
        # a web site open in the browser can send a form here, but only with its own address as the Origin
        if host is None or self.headers.get_all("Origin", []) != ["http://" + host]:
            self.send_error(403)
        elif path not in FORMS:
            self.send_error(405 if path == "/" else 404)
        elif not fits:
            self.send_error(413 if lengths else 411)
        elif (self.headers.get_content_type() != "application/x-www-form-urlencoded" or len(body) != length
              or not change):  # a body that was cut short could name another issue
            self.send_error(400)
        else:
            value = change.group(1).decode("ascii")
            if path == "/approval":
                with self.server.approval_lock:  # so that a second click finds the pull request of the first
                    self.server.keep(*approval.change(value))
            elif path == "/grant":
                with self.server.grant_lock:  # so that a second click finds the grant of the first
                    self.server.keep(*grant_run(value))
            else:
                code, lines = queue_command.call(path[1:], value.split("+"))
                self.server.keep(lines[0], code != 0)
            self.send_response(303)  # to the page, so that a reload does not send the change again
            self.send_header("Location", "/")
            self.send_header("Content-Length", "0")
            self.end_headers()

    def end_headers(self):
        for name, value in HEADERS:  # here, so that the errors of the base class have them too
            self.send_header(name, value)
        super().end_headers()

    def log_message(self, *args):
        pass


class Server(ThreadingHTTPServer):
    def __init__(self, *args):
        self.kept, self.kept_lock = [], threading.Lock()  # each request has its own thread
        self.approval_lock, self.grant_lock = threading.Lock(), threading.Lock()
        super().__init__(*args)

    def keep(self, line, failed):
        """Keep the result of a change for the page, as long as the server runs."""
        with self.kept_lock:
            self.kept = [(sync.now_seconds(), line, failed)] + self.kept[:RESULTS - 1]

    def results(self):
        """The last results, newest first."""
        with self.kept_lock:
            return self.kept

    def server_bind(self):
        # not the one of HTTPServer, which asks the name service for this machine's name
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]

    def handle_error(self, request, client_address):
        if not isinstance(sys.exc_info()[1], ConnectionError):  # the browser went away
            super().handle_error(request, client_address)


def stopped(why):
    sys.stderr.write("serve: %s\n" % sync.one_line(str(why)))
    return 2


def main():
    """Serve the page until Ctrl-C, which __main__.py turns into exit 130."""
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
    try:
        open_state()[2].close()
    except CANNOT_READ as e:
        return stopped(e)
    try:
        server = Server((ADDRESS, 0), Handler)  # port 0: the system gives a free one
    except OSError as e:
        return stopped("cannot listen on %s: %s" % (ADDRESS, e.strerror or e))
    with server:
        print("companion: the page is at http://%s:%d/; stop with Ctrl-C" % (ADDRESS, server.server_port), flush=True)
        server.serve_forever()
    return 0
