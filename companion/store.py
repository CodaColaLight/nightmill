"""companion/store.py - the local database: its path, its tables, the locks and the writes (iteration 140, decisions 3, 6
and 9), the tables of the driver's queue (iteration 144, decision 1) and of the spec queue (iteration 146, decision 1),
and the one of the issues and what they depend on (iteration 145, decision 2)."""
import json
import os
import re
import sqlite3
import time
from contextlib import contextmanager
from pathlib import Path

try:
    import fcntl
except ImportError:  # Windows
    fcntl = None
    import msvcrt

VERSION = 1  # PRAGMA user_version

# table -> its columns; the first is the key
TABLES = {
    "items": ("id TEXT PRIMARY KEY", "type TEXT", "number INTEGER", "title TEXT", "url TEXT", "status TEXT",
              "priority TEXT", "area TEXT", "labels TEXT", "pr_number INTEGER", "pr_state TEXT", "pr_url TEXT"),
    "record": ("line INTEGER PRIMARY KEY", "kind TEXT", "at TEXT", "text TEXT"),
    "slots": ("slot INTEGER PRIMARY KEY", "state TEXT", "pid INTEGER", "branch TEXT", "since TEXT", "issue INTEGER",
              "issue_kind TEXT", "skill TEXT", "role TEXT", "step TEXT", "reported TEXT", "marker TEXT"),
    "sync": ("source TEXT PRIMARY KEY", "ok_at TEXT", "failed_at TEXT", "reason TEXT", "retry_at TEXT"),
}
# the tables that came later: a database of version 1 can be without them, and open_database adds them
ADDED = {
    # a sync only moves an entry from one of these two to the other (iteration 149, decision 4)
    "queue": ("issue INTEGER PRIMARY KEY", "position INTEGER NOT NULL"),
    "spec_queue": ("issue INTEGER PRIMARY KEY", "position INTEGER NOT NULL"),
    "issues": ("number INTEGER PRIMARY KEY", "title TEXT", "state TEXT", "card TEXT", "status TEXT", "depends_on TEXT",
               "paused_epic INTEGER"),
}


class CannotOpen(Exception):
    """The database cannot be used; the file was left as it is."""


class Locked(Exception):
    """Another process holds the lock."""


def try_lock(f):
    try:
        if fcntl:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        else:
            f.seek(0)
            msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
    except (BlockingIOError, PermissionError):
        return False
    except OSError as e:
        raise CannotOpen("%s cannot be locked: %s" % (f.name, e.strerror))
    return True


@contextmanager
def lock(path, seconds=0):
    """Hold the system lock on a file, after a wait of at most that many seconds. The system frees it when the process
    ends, however it ends; the file stays."""
    try:
        f = open(path, "ab")
    except OSError as e:
        raise CannotOpen("%s cannot be opened: %s" % (path, e.strerror))
    with f:
        deadline = time.monotonic() + seconds
        while not try_lock(f):
            if time.monotonic() >= deadline:
                raise Locked(path)
            time.sleep(0.2)
        yield


def inside(path, folder):
    return os.path.normcase(path).startswith(os.path.normcase(folder) + os.sep)


def database_path(value, main, gitdir, ignored, create=True):
    """The path companion.database names, relative to the main checkout, by the rule of notes.file (scripts/notes.sh).
    ignored tells whether git ignores a path of the checkout. Only the folder nightmill of the common git folder is
    created when it is missing, and only with create."""
    def refuse(why):
        raise CannotOpen("companion.database %s: %s" % (why, value))

    if not isinstance(value, str):
        raise CannotOpen("companion.database is not a string: %s" % json.dumps(value))
    if re.search(r"[\x00-\x1f\x7f\ud800-\udfff]", value):
        raise CannotOpen("companion.database holds a character a path cannot have")
    if re.match(r"[/\\]|[A-Za-z]:", value):
        refuse("is an absolute path")
    if value.endswith("/"):
        refuse("names a folder")
    folder, name = os.path.split(os.path.join(main, value))
    folder = os.path.realpath(folder)
    own = os.path.join(gitdir, "nightmill")
    missing = not os.path.isdir(folder)
    if missing and (os.path.normcase(folder) != os.path.normcase(own) or os.path.lexists(folder)):
        refuse("is in a folder that does not exist")
    path = os.path.join(folder, name)
    if os.path.islink(path):
        refuse("is a symbolic link")
    if os.path.exists(path) and not os.path.isfile(path):
        refuse("is not a regular file")
    if inside(path, gitdir):
        if not inside(path, own):
            refuse("is in the git folder but not under .git/nightmill")
    elif inside(path, main) and not ignored(os.path.relpath(path, main)):
        refuse("is in the checkout and git does not ignore it")
    if missing and create:
        try:
            os.makedirs(folder, exist_ok=True)
        except OSError as e:
            raise CannotOpen("the folder %s of companion.database cannot be made: %s" % (folder, e.strerror))
    return path


def table_names(db, path):
    """The tables of an opened database; one that is not the companion's is closed and refused."""
    try:
        version = db.execute("PRAGMA user_version").fetchone()[0]
        names = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    except sqlite3.Error as e:
        db.close()
        raise CannotOpen("%s cannot be used as the companion's database: %s" % (path, e))
    if version != VERSION or not names.issuperset(TABLES):
        db.close()
        raise CannotOpen("%s is not a companion database of version %d; it was left as it is" % (path, VERSION))
    return names


def open_read_only(path):
    """A connection that cannot write and never creates the file (iteration 145, decision 3). A table a newer version
    added can be missing."""
    try:
        db = sqlite3.connect(Path(path).as_uri() + "?mode=ro", uri=True, isolation_level=None)
    except sqlite3.Error as e:
        raise CannotOpen("%s cannot be opened: %s" % (path, e))
    table_names(db, path)
    return db


def open_database(path):
    """A connection to the database, created when the file is missing or empty. Another file is left alone.
    An older database gets the tables of ADDED it does not have."""
    try:
        new = not os.path.exists(path) or os.path.getsize(path) == 0
        db = sqlite3.connect(path, isolation_level=None)
    except (OSError, sqlite3.Error) as e:
        raise CannotOpen("%s cannot be opened: %s" % (path, e))
    try:
        if new:
            with transaction(db):
                for table, columns in list(TABLES.items()) + list(ADDED.items()):
                    db.execute("CREATE TABLE %s (%s)" % (table, ", ".join(columns)))
                db.execute("PRAGMA user_version = %d" % VERSION)
            return db
    except sqlite3.Error as e:
        db.close()
        raise CannotOpen("%s cannot be used as the companion's database: %s" % (path, e))
    names = table_names(db, path)
    for table in ADDED.keys() - names:
        try:
            db.execute("CREATE TABLE IF NOT EXISTS %s (%s)" % (table, ", ".join(ADDED[table])))
        except sqlite3.Error as e:
            db.close()
            raise CannotOpen("%s cannot get the table %s: %s" % (path, table, e))
    return db


@contextmanager
def transaction(db):
    db.execute("BEGIN IMMEDIATE")
    try:
        yield
        db.execute("COMMIT")  # in the try: a reader can keep it from the lock, and the transaction would stay open
    except BaseException:
        if db.in_transaction:  # SQLite ends it by itself after some errors
            db.execute("ROLLBACK")
        raise


def replace_rows(db, table, rows):
    """Make the table hold exactly these rows (tuples in column order) and write only what differs. Call it in a
    transaction."""
    names = [column.split()[0] for column in TABLES.get(table) or ADDED[table]]
    key = names[0]
    old = {row[0]: row for row in db.execute("SELECT %s FROM %s" % (", ".join(names), table))}
    new = {row[0]: row for row in rows}
    for k in old.keys() - new.keys():
        db.execute("DELETE FROM %s WHERE %s = ?" % (table, key), (k,))
    for k, row in new.items():
        if k not in old:
            db.execute("INSERT INTO %s VALUES (%s)" % (table, ", ".join("?" * len(names))), row)
        elif old[k] != row:
            sets = ", ".join("%s = ?" % name for name in names[1:])
            db.execute("UPDATE %s SET %s WHERE %s = ?" % (table, sets, key), row[1:] + (k,))


def record_success(db, source, at):
    db.execute("INSERT INTO sync (source, ok_at) VALUES (?, ?) "
               "ON CONFLICT (source) DO UPDATE SET ok_at = excluded.ok_at, retry_at = NULL", (source, at))


def record_failure(db, source, at, reason, retry_at=None):
    """The time and the reason of the last failure, and when a rate limit ends; the last success stays."""
    db.execute("INSERT INTO sync (source, failed_at, reason, retry_at) VALUES (?, ?, ?, ?) "
               "ON CONFLICT (source) DO UPDATE SET failed_at = excluded.failed_at, reason = excluded.reason, "
               "retry_at = excluded.retry_at", (source, at, reason, retry_at))


def waiting(db, source):
    """The reason and the retry_at of a source; (None, None) when it has no row yet."""
    return db.execute("SELECT reason, retry_at FROM sync WHERE source = ?", (source,)).fetchone() or (None, None)
