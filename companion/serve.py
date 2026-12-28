"""companion/serve.py - the page's server on the local machine (iteration 145, #525, decisions 1, 3 and 4). It only reads:
no GitHub call, no file written."""
import os
import socketserver
import sqlite3
import sys
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import page
import store
import sync
import tasks

ADDRESS = "127.0.0.1"
HEADERS = (
    ("Cache-Control", "no-store"),
    ("X-Content-Type-Options", "nosniff"),
    ("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; "
                                "frame-ancestors 'none'"),
)


class NoDatabase(Exception):
    """No sync has made the database yet."""


def open_state():
    """The configuration and a read-only connection to the database."""
    config, _, path, _ = sync.start(create=False)
    # an empty file is one that a first sync is still filling
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        raise NoDatabase("there is no database yet; run companion sync first")
    return config, store.open_read_only(path)


CANNOT_READ = (sync.Stop, store.CannotOpen, NoDatabase, OSError, sqlite3.Error)


def read_state(config, db):
    """What the page shows, read in one transaction."""
    db.execute("BEGIN")
    items = db.execute("SELECT number, title, status, labels, pr_state FROM items WHERE type = 'Issue' "
                       "ORDER BY number").fetchall()
    record = [row[0] for row in db.execute("SELECT text FROM record ORDER BY line")]
    slots = db.execute("SELECT slot, state, branch, issue, skill, role, step, reported FROM slots ORDER BY slot").fetchall()
    syncs = {row[0]: row[1:] for row in db.execute("SELECT source, ok_at, failed_at, reason, retry_at FROM sync")}
    # a database an older version wrote last can be without these two
    tables = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    issues, queue = [], []
    if "issues" in tables:
        issues = db.execute("SELECT number, title, state, card, status, depends_on, paused_epic FROM issues").fetchall()
    if "queue" in tables:
        queue = [row[0] for row in db.execute("SELECT issue FROM queue ORDER BY position")]
    return tasks.State(config, items, issues, record, slots, queue, syncs)


def answer():
    """The status and the document of one request, from one read of the configuration and the database."""
    try:
        config, db = open_state()
        with closing(db):
            state = read_state(config, db)
    except CANNOT_READ as e:
        return 503, page.failure(str(e))
    return 200, page.document(config, state)


class Handler(BaseHTTPRequestHandler):
    timeout = 30  # a browser opens connections it does not use

    def do_GET(self):
        # a web site could point its own name at this machine and read the page
        hosts = ["%s:%d" % (name, self.server.server_port) for name in (ADDRESS, "localhost")]
        if self.headers.get("Host", "").strip().lower() not in hosts:
            self.send_error(403)
        elif self.path.split("?", 1)[0] != "/":
            self.send_error(404)
        else:
            status, text = answer()
            body = text.encode("utf-8", "replace")
            self.send_response(status)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)

    do_HEAD = do_GET  # another method is 501, from the base class

    def end_headers(self):
        for name, value in HEADERS:  # here, so that the errors of the base class have them too
            self.send_header(name, value)
        super().end_headers()

    def log_message(self, *args):
        pass


class Server(ThreadingHTTPServer):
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
        open_state()[1].close()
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
