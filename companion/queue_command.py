"""companion/queue_command.py - the driver's queue: add, move, remove and list its entries (iteration 144, #524, decisions
1 and 2). Not named queue.py, which would hide Python's own module."""
import os
import sqlite3
import sys

import store
import sync


class Refused(Exception):
    """The call is refused and the queue stays as it was: one line, exit 1."""


def entries(db):
    """The numbers of the queued issues, in order."""
    return [row[0] for row in db.execute("SELECT issue FROM queue ORDER BY position")]


def write(db, issues):
    """Make the queue hold exactly these issues at the positions 1 to k. Call it in a transaction."""
    db.execute("DELETE FROM queue")
    db.executemany("INSERT INTO queue (issue, position) VALUES (?, ?)", [(n, p) for p, n in enumerate(issues, 1)])


def add(db, issue):
    with store.transaction(db):
        issues = entries(db)
        if issue in issues:
            raise Refused("#%d is already in the queue, at position %d" % (issue, issues.index(issue) + 1))
        issues.append(issue)
        write(db, issues)
    return "queue: #%d added at position %d of %d" % (issue, len(issues), len(issues))


def without(issues, issue):
    if issue not in issues:
        raise Refused("#%d is not in the queue" % issue)
    return [n for n in issues if n != issue]


def move(db, issue, position):
    with store.transaction(db):
        issues = entries(db)
        others = without(issues, issue)
        if position > len(issues):
            raise Refused("position %d is not from 1 to %d" % (position, len(issues)))
        write(db, others[:position - 1] + [issue] + others[position - 1:])
    return "queue: #%d moved to position %d of %d" % (issue, position, len(issues))


def remove(db, issue):
    with store.transaction(db):
        others = without(entries(db), issue)
        write(db, others)
    return "queue: #%d removed; %d left" % (issue, len(others))


def show(db):
    """The lines of 'queue list'."""
    # one statement, so that a sync or a change beside it cannot mix two states
    rows = db.execute(
        "SELECT queue.position, queue.issue, items.id, items.title, items.status, items.priority, "
        "(SELECT ok_at FROM sync WHERE source = 'board') FROM queue LEFT JOIN items ON items.id = "
        "(SELECT id FROM items WHERE type = 'Issue' AND number = queue.issue LIMIT 1) ORDER BY queue.position").fetchall()
    if not rows:
        return ["queue: empty"]
    lines = ["queue: %d issues, titles and statuses as of %s" % (len(rows), rows[0][6] or "never")]
    for position, issue, item, title, status, priority, _ in rows:
        if item is None:
            lines.append("%d. #%d: not on the board" % (position, issue))
        else:
            lines.append('%d. #%d "%s": %s, %s' % (position, issue, sync.one_line(title or ""),
                                                   sync.one_line(status or "") or "no status",
                                                   sync.one_line(priority or "") or "no priority"))
    return lines


def run(db, args):
    """The lines a call prints; __main__.py has checked the form of its arguments."""
    word, numbers = args[0], args[1:]
    if word == "list":
        return [str(n) for n in entries(db)] if numbers else show(db)
    return [{"add": add, "move": move, "remove": remove}[word](db, *map(int, numbers))]


def stopped(why, code):
    sys.stderr.write("queue: %s\n" % sync.one_line(str(why)))
    return code


def main(args):
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
    try:
        path = sync.start(create=False)[2]
        # an empty file is one that a first sync is still filling
        if not os.path.exists(path) or os.path.getsize(path) == 0:
            return stopped("there is no database yet; run companion sync first", 2)
        db = store.open_database(path)
    except (sync.Stop, store.CannotOpen, OSError) as e:
        return stopped(e, 2)
    try:
        for line in run(db, args):
            print(line)
    except Refused as e:
        return stopped("refused: %s" % e, 1)
    except sqlite3.Error as e:
        return stopped("failed: %s" % e, 1)
    finally:
        db.close()
    return 0
