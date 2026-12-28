"""companion/tasks.py - what the page shows, from the rows of the database and the configuration, without HTML: which
issues wait for others, which are tasks (iteration 145, #525, decisions 7 to 10) and where the graph's nodes stand
(decision 11)."""
import json

import sync

# the order of the table of /nightmill:status (scripts/status.sh)
STATUSES = (("specReview", "Spec review"), ("approved", "Approved"), ("inProgress", "In progress"), ("review", "Review"),
            ("spec", "Spec"), ("ready", "Ready"), ("backlog", "Backlog"), ("done", "Done"))
GRID = 4  # how many issues without an arrow stand in one row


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
    """What one request of the page reads: items (number, title, status, labels) of the board's issues, and issues, the
    rows of that table. copied is False when no sync has copied the dependencies yet (decision 3)."""

    def __init__(self, config, items, issues):
        self.statuses = {key: sync.text_of(config, "board.statuses." + key, name) for key, name in STATUSES}
        epic = sync.text_of(config, "labels.epic", "epic")
        self.epics = {number for number, _, _, labels in items if epic in json.loads(labels)}
        self.items = items
        self.issues = {row[0]: Issue(row, self.statuses["done"], row[0] in self.epics) for row in issues}
        self.copied = bool(self.issues) or not items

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

    def tasks(self):
        """The tasks in the order of the table: number, title, status and marks (decisions 8 to 10)."""
        order = list(self.statuses.values())
        no_task = (self.statuses["backlog"], self.statuses["done"])
        waiting = [self.statuses[key] for key in ("ready", "specReview", "approved")]
        found = []
        for number, title, status, _ in self.items:
            if number in self.epics or status in no_task or (self.copied and number not in self.issues):
                continue
            waits = self.waits_for(number) if status in waiting else None
            place = order.index(status) if status in order else len(order)
            found.append((place, number, title, status, [waits] if waits else []))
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
