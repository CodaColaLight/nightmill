"""companion/tasks.py - what the page shows, from the rows of the database and the configuration, without HTML: which
issues wait for others, which are tasks (iteration 145, #525, decisions 7 to 10) and where the graph's nodes stand
(decision 11)."""
import json
import re

import sync

# the order of the table of /nightmill:status (scripts/status.sh)
STATUSES = (("specReview", "Spec review"), ("approved", "Approved"), ("inProgress", "In progress"), ("review", "Review"),
            ("spec", "Spec"), ("ready", "Ready"), ("backlog", "Backlog"), ("done", "Done"))
GRID = 4  # how many issues without an arrow stand in one row
NOT_KNOWN = "not known: the dependencies were not copied yet"


def costs(record):
    """issue -> what its headless runs have spent, over the whole record: step 5 of scripts/gate.sh, the same rule; a
    change to one is a change to the other."""
    spent = {}
    for line in record:
        fields = line.split("\t")
        if fields[0] != "run" or len(fields) < 10 or not fields[5]:
            continue
        issues = fields[5].split(",")
        cost = re.match(r"[0-9]*\.?[0-9]+([eE][-+]?[0-9]+)?", fields[9])
        for issue in {n for n in issues if re.fullmatch(r"[1-9][0-9]*", n)}:
            spent[int(issue)] = spent.get(int(issue), 0) + float(cost.group() if cost else 0) / len(issues)
    return {issue: round(cost, 6) for issue, cost in spent.items()}


def open_takes(record):
    """slot -> the issues of its open take, for a slot whose marker names none: readledger() of scripts/lib/history.awk
    (iteration 143, decision 9), the same rule; a change to one is a change to the other."""
    takes = {}
    for line in record:
        fields = line.rstrip("\r").split("\t")
        kind = fields[0]
        if len(fields) != 11 or kind not in ("take", "step", "free", "launch"):
            continue
        slot = fields[3 if kind == "launch" else 2]
        if not re.fullmatch(r"[0-9]+", slot):
            continue
        slot = int(slot)
        if kind == "take":
            takes[slot] = set()
        elif kind == "free":
            takes.pop(slot, None)
        elif kind == "step" or slot in takes:  # a step without a take line starts a take, a launch does not
            issue = fields[9 if kind == "launch" else 10]
            takes.setdefault(slot, set()).update([int(issue)] if re.fullmatch(r"[1-9][0-9]*", issue) else [])
    return takes


def cost_limit(config):
    """limits.costPerIssueUsd by the rule of scripts/gate.sh; None when its value is refused."""
    value = sync.get(config, "limits.costPerIssueUsd", 25)
    return value if type(value) in (int, float) and 0.01 <= value <= 10000 else None


class Issue:
    """One row of the table issues. epic comes from the labels of its row in items."""

    def __init__(self, row, done, epic):
        self.number, self.title, self.state, self.card, self.status, depends_on, self.paused_epic = row
        self.depends_on = json.loads(depends_on)
        self.done = sync.is_done(self.state, self.card, self.status, done)
        self.epic = epic
        if self.state == "missing":
            self.shown = "no such issue"
        else:
            self.shown = (self.status or "no status") if self.card == "board" else "not on the board"


class State:
    """What one request of the page reads: items (number, title, status, labels) of the board's issues, issues, the rows
    of that table, record, the lines of the record, slots (slot, issue) and queue, the numbers in order. copied is False
    when no sync has copied the dependencies yet (decision 3)."""

    def __init__(self, config, items, issues, record, slots, queue):
        self.statuses = {key: sync.text_of(config, "board.statuses." + key, name) for key, name in STATUSES}
        epic = sync.text_of(config, "labels.epic", "epic")
        self.labels = {number: json.loads(labels) for number, _, _, labels in items}
        self.epics = {number for number, labels in self.labels.items() if epic in labels}
        self.bug = sync.text_of(config, "labels.bug", "bug")
        self.items = items
        self.issues = {row[0]: Issue(row, self.statuses["done"], row[0] in self.epics) for row in issues}
        self.copied = bool(self.issues) or not items
        self.paused = sync.get(config, "limits.paused") is True
        self.cost_limit = cost_limit(config)
        self.costs = costs(record)
        self.queue = queue
        self.working, takes = {}, open_takes(record)  # issue -> the first busy slot that works on it (decision 8)
        for slot, issue in slots:
            for number in [issue] if issue else takes.get(slot, ()):
                self.working.setdefault(number, slot)

    def followed(self, number):
        """The dependencies of an open issue that are open too: the steps on which a circle can run."""
        if self.issues[number].done:
            return []
        return [n for n in self.issues[number].depends_on if n in self.issues and not self.issues[n].done]

    def circle(self, start):
        """The shortest path from an issue back to it, the lowest numbers first, or None: circle() of
        scripts/lib/deps.awk, the same rule; a change to one is a change to the other."""
        queue, before = [start], {}
        for number in queue:
            for n in self.followed(number):
                if n == start:
                    path = [start]
                    while number != start:
                        path.insert(0, number)
                        number = before[number]
                    return [start] + path
                if n not in before:
                    before[n] = number
                    queue.append(n)
        return None

    def waits_for(self, number):
        """'waits for #<a> (<status>), ...', or None: the text of iteration 141, decisions 3 and 4, which deps_read of
        scripts/lib/deps.sh gives; a change to one is a change to the other."""
        issue = self.issues.get(number)
        open_ones = [n for n in issue.depends_on if n not in self.issues or not self.issues[n].done] if issue else []
        if not open_ones:
            return None
        text = "waits for " + ", ".join(
            "#%d (%s)" % (n, self.issues[n].shown if n in self.issues else "not known") for n in open_ones)
        circle = self.circle(number)
        return text + ("; circle of dependencies: " + path_text(circle) if circle else "")

    def over_budget(self, number):
        """What the issue has spent when that is the limit or more, else None."""
        spent = self.costs.get(number, 0)
        return spent if self.cost_limit is not None and spent >= self.cost_limit - 1e-7 else None

    def why_skipped(self, number, item):
        """Why the driver would pass over a queued issue now, or None: the first reason of decision 7, with the words of
        iteration 144, decision 9. item: its title and status, None when it is not on the board."""
        if item is None:
            return "is not on the board"
        if number in self.epics:
            return "is an epic"
        needed = self.statuses["ready" if self.bug in self.labels[number] else "approved"]
        if item[1] != needed:
            return "is at %s, not %s" % (item[1] or "no status", needed)
        waits = self.waits_for(number)
        if waits:
            return waits
        epic = self.issues[number].paused_epic if number in self.issues else None
        if epic:
            return "not started: paused: epic #%d has the label paused" % epic
        spent = self.over_budget(number)
        if spent is not None:
            return ("blocked: limit: #%d has spent $%.2f in headless runs; the limit is $%.2f (limits.costPerIssueUsd)"
                    % (number, spent, self.cost_limit))
        return None

    def queued(self):
        """The queue in order: number, title, status and what would happen to the entry; no title and no status when the
        issue is not on the board (decision 7)."""
        # an item without a row in issues is an issue of another repository
        items = {number: (title, status) for number, title, status, _ in self.items
                 if not self.copied or number in self.issues}
        found = []
        for number in self.queue:
            item = items.get(number)
            why = self.why_skipped(number, item)
            if number in self.working:
                says = "in work in slot %d" % self.working[number]
            elif why:
                says = "would be skipped: " + why
            else:
                says = "can start" if self.copied else NOT_KNOWN
            found.append((number,) + (item or (None, None)) + (says,))
        return found

    def marks(self, number, status):
        """The marks of a task, each one line (decision 10)."""
        found = []
        spent = self.over_budget(number)
        if spent is not None:
            found.append("used up: budget, $%.2f of $%.2f (limits.costPerIssueUsd)" % (spent, self.cost_limit))
        if "blocked" in self.labels[number]:
            found.append("stopped: the label blocked is set")
        waiting = [self.statuses[key] for key in ("ready", "specReview", "approved")]
        waits = self.waits_for(number) if status in waiting else None
        return found + ([waits] if waits else [])

    def tasks(self):
        """The tasks in the order of the table: number, title, status and marks (decisions 8 to 10)."""
        order = list(self.statuses.values())
        no_task = (self.statuses["backlog"], self.statuses["done"])
        found = []
        for number, title, status, _ in self.items:
            if number in self.epics or status in no_task or (self.copied and number not in self.issues):
                continue
            place = order.index(status) if status in order else len(order)
            found.append((place, number, title, status, self.marks(number, status)))
        return [task[1:] for task in sorted(found, key=lambda task: task[:2])]


def path_text(path):
    return " > ".join("#%d" % n for n in path)


class Graph:
    """The nodes and the arrows: the open issues on the board and what they depend on, followed over open issues. places:
    number -> column and row; an arrow (a, b) goes from an issue to the one that waits for it; in_circle: the arrows
    that lie on a circle; circles: the path of each."""

    def __init__(self, state):
        self.issues = state.issues
        self.numbers = [n for n in sorted(state.issues) if state.issues[n].card == "board" and not state.issues[n].done]
        seen = set(self.numbers)
        for number in self.numbers:  # it grows while it is walked
            new = [n for n in self.needs(number) if n not in seen]
            seen.update(new)
            self.numbers += new
        self.numbers.sort()
        self.arrows = sorted((a, b) for b in self.numbers for a in self.needs(b))
        self.find_circles(state)
        self.place()

    def needs(self, number):
        issue = self.issues[number]
        return [] if issue.done else [n for n in issue.depends_on if n in self.issues]

    def find_circles(self, state):
        paths = {}
        for number in self.numbers:
            path = state.circle(number)
            if path:
                ring = path[:-1]
                low = ring.index(min(ring))
                ring = ring[low:] + ring[:low]  # the same circle, whichever issue it was found from
                paths[tuple(ring)] = ring + ring[:1]
        self.circles = [paths[ring] for ring in sorted(paths)]
        reach = {}
        for number in {n for path in self.circles for n in path}:
            reach[number], walk = {number}, [number]
            for n in walk:
                new = [k for k in state.followed(n) if k not in reach[number]]
                reach[number].update(new)
                walk += new
        self.in_circle = {(a, b) for a, b in self.arrows if b in reach.get(a, ())}

    def columns(self):
        """number -> its column, and the arrows that close a circle, which do not count for it."""
        column, closing, on_path = {}, set(), set()
        for start in self.numbers:
            stack = [] if start in column else [(start, iter(self.needs(start)))]
            on_path.update(number for number, _ in stack)
            while stack:  # no recursion: a chain can be longer than Python allows
                number, left = stack[-1]
                n = next(left, None)
                if n is None:
                    stack.pop()
                    on_path.discard(number)
                    column[number] = max((column[k] + 1 for k in self.needs(number) if (k, number) not in closing),
                                         default=0)
                elif n in on_path:
                    closing.add((n, number))
                elif n not in column:
                    stack.append((n, iter(self.needs(n))))
                    on_path.add(n)
        return column, closing

    def place(self):
        joined = {n for arrow in self.arrows for n in arrow}
        column, closing = self.columns()
        self.places, height = {}, 0
        for c in range(max((column[n] for n in joined), default=-1) + 1):
            def mean_row(number):
                rows = [self.places[n][1] for n in self.needs(number) if (n, number) not in closing]
                return sum(rows) / len(rows) if rows else 0

            members = sorted((n for n in joined if column[n] == c), key=lambda n: (mean_row(n), n))
            self.places.update((n, (c, row)) for row, n in enumerate(members))
            height = max(height, len(members))
        alone = [n for n in self.numbers if n not in joined]
        self.places.update((n, (i % GRID, height + i // GRID)) for i, n in enumerate(alone))
