"""companion/queue_command.py - the driver's queue and the spec queue: add, move, remove and list their entries (iteration
144, #524, and iteration 146, #526, decisions 1 to 3 of each), and move a story from one to the other when its status
changed (iteration 149, #529, decisions 4 and 5). Not named queue.py, which would hide Python's own module."""
import json
import os
import sqlite3
import sys
from collections import namedtuple

import store
import sync


class Refused(Exception):
    """The call is refused and the queue stays as it was: one line, exit 1."""


class Failed(Exception):
    """The board could not be read, so nothing is queued: one line, exit 1."""


# command: the word of the call, which starts every line; table: its table; name: what an error calls it; refuse: the check
# of what can be queued
Queue = namedtuple("Queue", "command table name refuse")


def entries(db, queue):
    """The numbers of the queued issues, in order."""
    return [row[0] for row in db.execute("SELECT issue FROM %s ORDER BY position" % queue.table)]


def write(db, queue, issues):
    """Make the queue hold exactly these issues at the positions 1 to k. Call it in a transaction."""
    db.execute("DELETE FROM %s" % queue.table)
    db.executemany("INSERT INTO %s (issue, position) VALUES (?, ?)" % queue.table,
                   [(n, p) for p, n in enumerate(issues, 1)])


def refuse_queued(queue, issues, issue):
    if issue in issues:
        raise Refused("#%d is already in %s, at position %d" % (issue, queue.name, issues.index(issue) + 1))


def on_board(db, issue):
    """The status and the labels of an issue on the board."""
    row = db.execute("SELECT status, labels FROM items WHERE type = 'Issue' AND number = ?", (issue,)).fetchone()
    if row is None:
        raise Refused("#%d is not an issue on the board" % issue)
    return row[0], json.loads(row[1])


def is_story(config, labels):
    """Whether an issue with these labels is a story: neither a bug nor an epic."""
    return not {sync.text_of(config, "labels.bug", "bug"), sync.text_of(config, "labels.epic", "epic")} & set(labels)


def why_not_startable(config, issue, status, labels):
    """Why an issue on the board cannot be queued, or None, for the command and the page: only a story at Approved or a bug
    at Ready can be; which label makes what is the rule of scripts/pick.sh."""
    ready = sync.text_of(config, "board.statuses.ready", "Ready")
    approved = sync.text_of(config, "board.statuses.approved", "Approved")
    if sync.text_of(config, "labels.epic", "epic") in labels:
        return "#%d is an epic; only a story at %s or a bug at %s can be queued" % (issue, approved, ready)
    kind, needed = ("bug", ready) if sync.text_of(config, "labels.bug", "bug") in labels else ("story", approved)
    if status != needed:
        return "#%d is a %s at %s; a %s can be queued only at %s" % (issue, kind, status or "no status", kind, needed)
    return None


def refuse_not_startable(db, config, issue):
    why = why_not_startable(config, issue, *on_board(db, issue))
    if why:
        raise Refused(why)


def refuse_not_specable(db, config, issue):
    """Only a story at Ready can be queued for its spec."""
    status, labels = on_board(db, issue)
    ready = sync.text_of(config, "board.statuses.ready", "Ready")
    for key, default, kind in (("labels.epic", "epic", "an epic"), ("labels.bug", "bug", "a bug")):
        if sync.text_of(config, key, default) in labels:
            raise Refused("#%d is %s; only a story at %s can be queued for its spec" % (issue, kind, ready))
    if status != ready:
        raise Refused("#%d is a story at %s; a story can be queued for its spec only at %s" % (issue, status or "no status",
                                                                                               ready))


QUEUES = {queue.command: queue for queue in (
    Queue("queue", "queue", "the queue", refuse_not_startable),
    Queue("spec-queue", "spec_queue", "the spec queue", refuse_not_specable),
)}


def follow_statuses(db, config):
    """Move each queued story that its status puts into the other queue to the end of that one; one that is there already
    only leaves the wrong one. Every other entry stays. Call it in the transaction that writes the statuses."""
    def named(*keys):
        return [sync.text_of(config, "board.statuses." + key, name) for key, name in keys]

    before_spec = named(("ready", "Ready"), ("spec", "Spec"))
    after_approval = named(("approved", "Approved"), ("inProgress", "In progress"), ("review", "Review"))
    rows = db.execute("SELECT number, status, labels FROM items WHERE type = 'Issue' AND number IN "
                      "(SELECT number FROM issues)")
    status = {number: status for number, status, labels in rows if is_story(config, json.loads(labels))}
    queue, specs = entries(db, QUEUES["queue"]), entries(db, QUEUES["spec-queue"])
    back = [n for n in queue if status.get(n) in before_spec]
    on = [n for n in specs if status.get(n) in after_approval]
    if back or on:
        write(db, QUEUES["queue"], [n for n in queue if n not in back] + [n for n in on if n not in queue])
        write(db, QUEUES["spec-queue"], [n for n in specs if n not in on] + [n for n in back if n not in specs])


def add(db, queue, config, path, issue):
    refuse_queued(queue, entries(db, queue), issue)  # before the board is read, which costs a GitHub call
    problem = sync.sync_board(config, path, db)
    if problem:
        raise Failed("the board could not be read: %s" % problem)
    with store.transaction(db):
        issues = entries(db, queue)
        refuse_queued(queue, issues, issue)
        queue.refuse(db, config, issue)
        issues.append(issue)
        write(db, queue, issues)
    return "%s: #%d added at position %d of %d" % (queue.command, issue, len(issues), len(issues))


def without(queue, issues, issue):
    if issue not in issues:
        raise Refused("#%d is not in %s" % (issue, queue.name))
    return [n for n in issues if n != issue]


def move(db, queue, issue, position):
    with store.transaction(db):
        issues = entries(db, queue)
        others = without(queue, issues, issue)
        if position > len(issues):
            raise Refused("position %d is not from 1 to %d" % (position, len(issues)))
        write(db, queue, others[:position - 1] + [issue] + others[position - 1:])
    return "%s: #%d moved to position %d of %d" % (queue.command, issue, position, len(issues))


def move_beside(db, queue, issue, side, neighbour):
    """Move an entry directly before or after another one, for the page: a page older than the queue names the neighbour it
    showed, not a position (iteration 147, decision 2)."""
    with store.transaction(db):
        others = without(queue, entries(db, queue), issue)
        without(queue, others, neighbour)
        place = others.index(neighbour) + (side == "after")
        issues = others[:place] + [issue] + others[place:]
        write(db, queue, issues)
    return "%s: #%d moved to position %d of %d" % (queue.command, issue, place + 1, len(issues))


def remove(db, queue, issue):
    with store.transaction(db):
        others = without(queue, entries(db, queue), issue)
        write(db, queue, others)
    return removed(queue, issue, others)


def removed(queue, issue, others):
    return "%s: #%d removed; %d left" % (queue.command, issue, len(others))


def pass_on(db, queue, issue):
    """Take a story out of the spec queue and put it at the end of the driver's queue, for the driver; one that is there
    already is only taken out (iteration 149, decision 5)."""
    with store.transaction(db):
        others = without(queue, entries(db, queue), issue)
        issues = entries(db, QUEUES["queue"])
        write(db, queue, others)
        if issue in issues:
            return removed(queue, issue, others)
        issues.append(issue)
        write(db, QUEUES["queue"], issues)
    return "%s: #%d passed on to the queue at position %d of %d" % (queue.command, issue, len(issues), len(issues))


def show(db, queue):
    """The lines of 'list'."""
    # one statement, so that a sync or a change beside it cannot mix two states
    rows = db.execute(
        "SELECT q.position, q.issue, items.id, items.title, items.status, items.priority, "
        "(SELECT ok_at FROM sync WHERE source = 'board') FROM %s q LEFT JOIN items ON items.id = "
        "(SELECT id FROM items WHERE type = 'Issue' AND number = q.issue LIMIT 1) ORDER BY q.position"
        % queue.table).fetchall()
    if not rows:
        return ["%s: empty" % queue.command]
    lines = ["%s: %d issues, titles and statuses as of %s" % (queue.command, len(rows), rows[0][6] or "never")]
    for position, issue, item, title, status, priority, _ in rows:
        if item is None:
            lines.append("%d. #%d: not on the board" % (position, issue))
        else:
            lines.append('%d. #%d "%s": %s, %s' % (position, issue, sync.one_line(title or ""),
                                                   sync.one_line(status or "") or "no status",
                                                   sync.one_line(priority or "") or "no priority"))
    return lines


def run(db, queue, config, path, args):
    """The lines a call prints; __main__.py, or serve.py for the page, has checked the form of its arguments. Only the page
    calls 'move <n> before|after <m>'."""
    word, numbers = args[0], args[1:]
    if word == "list":
        return [str(n) for n in entries(db, queue)] if numbers else show(db, queue)
    if word == "add":
        return [add(db, queue, config, path, int(numbers[0]))]
    if word == "move" and len(numbers) == 3:
        return [move_beside(db, queue, int(numbers[0]), numbers[1], int(numbers[2]))]
    return [{"move": move, "remove": remove, "pass": pass_on}[word](db, queue, *map(int, numbers))]


def call(command, args):
    """The exit code of a call and its lines, without printing them; with a code other than 0 the one line is the error."""
    queue = QUEUES[command]

    def stopped(why, code):
        return code, ["%s: %s" % (queue.command, sync.one_line(str(why)))]

    try:
        config, _, path, _, _ = sync.start(create=False)
        # an empty file is one that a first sync is still filling
        if not os.path.exists(path) or os.path.getsize(path) == 0:
            return stopped("there is no database yet; run companion sync first", 2)
        db = store.open_database(path)
    except (sync.Stop, store.CannotOpen, OSError) as e:
        return stopped(e, 2)
    try:
        return 0, run(db, queue, config, path, args)
    except Refused as e:
        return stopped("refused: %s" % e, 1)
    except (Failed, sqlite3.Error) as e:
        return stopped("failed: %s" % e, 1)
    finally:
        db.close()


def main(command, args):
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
    code, lines = call(command, args)
    for line in lines:
        print(line, file=sys.stderr if code else sys.stdout)
    return code
