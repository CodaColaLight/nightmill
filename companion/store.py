"""companion/store.py - the local database: its path, its tables and the writes (iteration 140, decisions 3 and 6)."""
import os
import sqlite3
from contextlib import contextmanager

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


class CannotOpen(Exception):
    """The database cannot be used; the file was left as it is."""


def database_path(gitdir):
    """The database's path; the folder nightmill of the common git folder is created when it is missing."""
    folder = os.path.join(gitdir, "nightmill")
    try:
        os.makedirs(folder, exist_ok=True)
    except OSError as e:
        raise CannotOpen("the folder %s cannot be made: %s" % (folder, e.strerror))
    return os.path.join(folder, "state.db")


def open_database(path):
    """A connection to the database, created when the file is missing or empty. Another file is left alone."""
    try:
        new = not os.path.exists(path) or os.path.getsize(path) == 0
        db = sqlite3.connect(path, isolation_level=None)
    except (OSError, sqlite3.Error) as e:
        raise CannotOpen("%s cannot be opened: %s" % (path, e))
    try:
        if new:
            with transaction(db):
                for table, columns in TABLES.items():
                    db.execute("CREATE TABLE %s (%s)" % (table, ", ".join(columns)))
                db.execute("PRAGMA user_version = %d" % VERSION)
            return db
        version = db.execute("PRAGMA user_version").fetchone()[0]
        names = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    except sqlite3.Error as e:
        db.close()
        raise CannotOpen("%s cannot be used as the companion's database: %s" % (path, e))
    if version != VERSION or not names.issuperset(TABLES):
        db.close()
        raise CannotOpen("%s is not a companion database of version %d; it was left as it is" % (path, VERSION))
    return db


@contextmanager
def transaction(db):
    db.execute("BEGIN IMMEDIATE")
    try:
        yield
    except BaseException:
        db.execute("ROLLBACK")
        raise
    db.execute("COMMIT")


def replace_rows(db, table, rows):
    """Make the table hold exactly these rows (tuples in column order) and write only what differs. Call it in a
    transaction."""
    names = [column.split()[0] for column in TABLES[table]]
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


def record_failure(db, source, at, reason):
    """The time and the reason of the last failure; the last success stays."""
    db.execute("INSERT INTO sync (source, failed_at, reason) VALUES (?, ?, ?) "
               "ON CONFLICT (source) DO UPDATE SET failed_at = excluded.failed_at, reason = excluded.reason",
               (source, at, reason))
