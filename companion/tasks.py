"""companion/tasks.py - what the page shows, from the rows of the database and the configuration, without HTML: which
issues wait for others, which are tasks (iteration 145, #525, decisions 7 to 10), which queue each stands in (iteration 149, #529, decisions 2 to 4) and where the graph's nodes stand
(decision 11)."""
import calendar
import json
import re
import time
from collections import namedtuple

import approval
import queue_command
import sync

# the order of the table of /nightmill:status (scripts/status.sh)
STATUSES = (("specReview", "Spec review"), ("approved", "Approved"), ("inProgress", "In progress"), ("review", "Review"),
            ("spec", "Spec"), ("ready", "Ready"), ("backlog", "Backlog"), ("done", "Done"))
GRID = 4  # how many issues without an arrow stand in one row
STAGES = {"spec": ("spec",), "specReview": ("spec",),  # status -> the skills whose steps are its stage (decision 9)
          "inProgress": ("next", "fix"), "review": ("next", "fix")}
LIMIT_WORDS = ("cost", "minutes", "turns")  # the words of a stop by a limit (iteration 148, #528, decision 2)
ROUND_WORDS = ("fix-rounds", "check-rounds", "undone-round")  # those of a stop by used-up rounds (iteration 150, #712)
GRANT_WORDS = LIMIT_WORDS + ROUND_WORDS  # the stops that one more run can answer
WAITS_FOR = {"decision": "a decision", "story": "a story"}  # what a stop by another word waits for, else the maintainer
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


def utc_seconds(text):
    """The seconds since 1970 of YYYY-MM-DDTHH:MM:SSZ, or None."""
    try:
        return calendar.timegm(time.strptime(text, "%Y-%m-%dT%H:%M:%SZ"))
    except ValueError:
        return None


def local_seconds(text):
    """The seconds since 1970 of a marker's time, which is in this machine's zone, or None."""
    try:
        return int(time.mktime(time.strptime(text or "", "%Y-%m-%dT%H:%M:%S")))
    except (ValueError, OverflowError):
        return None


def issue_number(text):
    return int(text) if re.fullmatch(r"[1-9][0-9]*", text) else None


# a step line of the record; line is its place there, issue None when it names none
Step = namedtuple("Step", "line at branch name skill round issue")


class Take:
    """One take of a slot. claim: its start; issues: those its lines name; driver: the starts of the driver's steps that
    its launch lines name; last: the time of its last take or step line; end: None while it is open; line: the place of its
    take line in the record, None when it began with a step."""

    def __init__(self, slot, claim, line=None):
        self.slot, self.claim, self.last, self.end, self.line = slot, claim, claim, None, line
        self.issues, self.steps, self.driver = set(), [], []

    def steps_of(self, issue, skills):
        """The lines of these skills that belong to the issue: a line that names none belongs to all of the take."""
        return [step for step in self.steps if step.skill in skills and
                (step.issue == issue or step.issue is None and issue in self.issues)]

    def minutes(self, clock, driver):
        """The working minutes up to its end, or to the clock while it is open: step 6 of scripts/gate.sh (iteration 84,
        decision 2), the same rule; a change to one is a change to the other. driver: the starts of the driver's steps
        for the issue; one after the end does not count."""
        end = clock if self.end is None else self.end
        start = max([self.claim] + [at for at in self.driver + driver if at <= end])
        idle = 0
        for step, after in zip(self.steps, self.steps[1:] + [None]):
            if step.name in ("stopped", "handed-over", "done"):
                until = end if after is None else min(after.at, end)
                idle += max(0, until - max(step.at, start))
        return max(0, (end - start - idle) // 60)


def read_takes(record):
    """The takes of the record in its order: readledger() of scripts/lib/history.awk (iteration 143, decision 9), the same
    rule; a change to one is a change to the other."""
    takes, open_takes = [], {}
    for number, line in enumerate(record):
        fields = line.rstrip("\r").split("\t")
        kind = fields[0]
        if len(fields) != 11 or kind not in ("take", "step", "free", "launch"):
            continue
        at, slot = utc_seconds(fields[1]), fields[3 if kind == "launch" else 2]
        if at is None or not re.fullmatch(r"[0-9]+", slot):
            continue
        slot = int(slot)
        take = open_takes.get(slot)
        if kind == "launch":
            if take:
                take.issues.update({issue_number(fields[9])} - {None})
                take.driver += [start for start in [utc_seconds(fields[2])] if start is not None]
        elif kind == "free":
            if take:
                take.issues.update({issue_number(issue) for issue in fields[10].split(",")} - {None})
                take.end = at
                del open_takes[slot]
        else:
            if kind == "take" or not take:  # a step without a take line starts a take
                if take:  # taken again without a free line
                    take.end = take.last
                claim = utc_seconds(fields[8]) if kind == "take" else None
                take = open_takes[slot] = Take(slot, at if claim is None else claim,
                                               number if kind == "take" else None)
                takes.append(take)
            take.last = at
            if kind == "step":
                issue = issue_number(fields[10])
                take.issues.update({issue} - {None})
                take.steps.append(Step(number, at, fields[3], fields[4], fields[5], fields[8], issue))
    return takes


# the last stop of an issue that is stopped: its time as the record has it, and the word and the text of its reason
Stop = namedtuple("Stop", "at word text")


def issue_line(line):
    """The fields of a line of the record and the issue in its last one, None when it names none or has no usable time."""
    fields = line.rstrip("\r").split("\t")
    usable = len(fields) == 11 and utc_seconds(fields[1]) is not None
    return fields, issue_number(fields[10]) if usable else None


def read_stops(record, takes):
    """issue -> its Stop, for the issues that are stopped (iteration 148, #528, decision 1): grant_read of
    scripts/lib/grant.sh, the same rule; a change to one is a change to the other. takes: those of read_takes."""
    goes_on = {}  # the place of a take or step line -> the issues whose work it continues
    for take in takes:
        if take.line is not None:
            goes_on[take.line] = take.issues
        for step in take.steps:
            if step.name not in ("stopped", "handed-over", "done"):
                goes_on[step.line] = take.issues if step.issue is None else {step.issue}
    stops = {}
    for number, line in enumerate(record):
        for issue in goes_on.get(number, ()):
            stops.pop(issue, None)
        fields, issue = issue_line(line)
        if issue is None:
            continue
        if fields[0] == "stop":
            stops[issue] = Stop(fields[1], fields[4], fields[6])
        elif fields[0] in ("stop-end", "grant-use"):
            stops.pop(issue, None)
    return stops


# the last grant of an issue: its time as the record has it, who granted it, when a run used it (None before that) and its
# state: open, in use, used, or lapsed when a new stop came before a run used it
Grant = namedtuple("Grant", "at who used_at state")


def read_grants(record):
    """issue -> its last Grant, for the issues that were ever granted one more run (iteration 148, decision 1): grant_read of
    scripts/lib/grant.sh, the same rule; a change to one is a change to the other."""
    stopped_at, grants = {}, {}

    def end_use(issue):
        if issue in grants and grants[issue].state == "in use":
            grants[issue] = grants[issue]._replace(state="used")

    for line in record:
        fields, issue = issue_line(line)
        kind = fields[0]
        if kind == "run" and len(fields) == 11:
            for number in {issue_number(n) for n in fields[5].split(",")}:
                end_use(number)
        elif issue is None:
            continue
        elif kind == "stop":
            stopped_at[issue] = fields[1]
            end_use(issue)
            if issue in grants and grants[issue].state == "open":
                grants[issue] = grants[issue]._replace(state="lapsed")
        elif kind == "grant":
            if fields[3] == stopped_at.get(issue) and not has_run(grants.get(issue)):
                grants[issue] = Grant(fields[1], fields[2] or "unknown", None, "open")
        elif kind == "grant-use":
            stopped_at.pop(issue, None)  # its stop is answered
            grant = grants.get(issue)
            if grant is None or grant.state != "open":  # its grant line is not in the record
                grant = Grant(fields[3], "unknown", None, "open")
            grants[issue] = grant._replace(used_at=fields[1], state="in use")
        elif kind == "grant-end":
            end_use(issue)
    return grants


def has_run(grant):
    """Whether a Grant, or None, still gives its issue one more run: it is open or in use."""
    return grant is not None and grant.state in ("open", "in use")


def driver_starts(record):
    """issue -> the starts of the driver's steps that worked on it, from the run lines."""
    starts = {}
    for line in record:
        fields = line.rstrip("\r").split("\t")
        at = utc_seconds(fields[7]) if fields[0] == "run" and len(fields) == 11 else None
        if at is not None:
            for issue in {issue_number(issue) for issue in fields[5].split(",")} - {None}:
                starts.setdefault(issue, []).append(at)
    return starts


def cost_limit(config):
    """limits.costPerIssueUsd by the rule of scripts/gate.sh; None when its value is refused."""
    value = sync.get(config, "limits.costPerIssueUsd", 25)
    return value if type(value) in (int, float) and 0.01 <= value <= 10000 else None


def whole_limit(config, path, low, high, default):
    """A limit that is a whole number in a range; None when its value is refused."""
    value = sync.get(config, path, default)
    return value if type(value) is int and low <= value and (high is None or value <= high) else None


class Slot:
    """A busy slot: what it does and its agent, by the rule of slot.sh --status --porcelain; a change to one is a change to
    the other. clock: the time the agent is judged for, None before the first good sync."""

    def __init__(self, row, clock, stalled_after):
        self.number, state, self.branch, self.issue, skill, role, step, reported = row
        if state == "taking":
            skill = role = reported = None
            step = "taking"
        who = "/".join(part for part in (skill, role) if part)
        self.step = ": ".join(part for part in (who, step) if part) or "-"
        at = local_seconds(reported)
        if at is None or clock is None:
            self.agent = "unknown"
        else:
            self.agent = "running" if clock - at <= stalled_after * 60 else "stalled"


# a row of the task table; slot is a Slot or None, fix, check and minutes are numbers or None for '-'; stop: the Stop that one
# more run can answer, else None; grant: its last Grant, else None
Task = namedtuple("Task", "number title status slot fix check cost minutes marks stop grant")


# a row of a queue; title and status are None when it is not on the board; before: the issues it depends on that stand later;
# passed: /next refuses it, because it passed with approval off (iteration 149, decision 4)
Entry = namedtuple("Entry", "number title status step says before passed")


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


class Sync:
    """One row of the table sync, its times in seconds or None. failed is None when a good sync came after the failure."""

    def __init__(self, ok, failed, reason, retry):
        self.ok, self.failed, self.retry = (utc_seconds(at or "") for at in (ok, failed, retry))
        self.reason = reason or "no reason was recorded"
        if self.failed is not None and self.ok is not None and self.failed <= self.ok:
            self.failed = None


class State:
    """What one request of the page reads: items (number, title, status, labels, the state of the linked pull request) of
    the board's issues, issues, the rows of that table, record, the lines of the record, slots, the rows of Slot, queue
    and spec_queue, the numbers of each in order, setting, the approval.Setting in force, and syncs, source -> its ok_at, failed_at, reason and retry_at. clock is the time of the last good
    sync of the local files, for which minutes and agents are computed (decision 6). copied is False when no
    sync has copied the dependencies yet (decision 3)."""

    def __init__(self, config, setting, items, issues, record, slots, queue, spec_queue, syncs):
        self.config, self.setting = config, setting
        self.statuses = {key: sync.text_of(config, "board.statuses." + key, name) for key, name in STATUSES}
        epic = sync.text_of(config, "labels.epic", "epic")
        self.labels = {number: json.loads(labels) for number, _, _, labels, _ in items}
        self.epics = {number for number, labels in self.labels.items() if epic in labels}
        self.bug = sync.text_of(config, "labels.bug", "bug")
        self.items = items
        self.pulls = {number: pull for number, _, _, _, pull in items}  # the state of the linked pull request, or None
        self.issues = {row[0]: Issue(row, self.statuses["done"], row[0] in self.epics) for row in issues}
        self.copied = bool(self.issues) or not items
        self.paused = sync.get(config, "limits.paused") is True
        self.cost_limit = cost_limit(config)
        self.costs = costs(record)
        self.minutes_limit = whole_limit(config, "limits.minutesPerIssue", 1, 10080, 180)
        self.rounds_limit = whole_limit(config, "review.maxFixRounds", 0, None, 3)
        self.refused = [key for key, limit in (("review.maxFixRounds", self.rounds_limit),
                                               ("limits.costPerIssueUsd", self.cost_limit),
                                               ("limits.minutesPerIssue", self.minutes_limit)) if limit is None]
        self.turns_limit = whole_limit(config, "limits.turnsPerRole.session", 1, 10000, 200)
        # the first limit of a granted run whose value is refused: the gate would start none (iteration 148, decision 3)
        self.run_refused = next((key for key, limit in (("limits.minutesPerIssue", self.minutes_limit),
                                                        ("limits.costPerIssueUsd", self.cost_limit),
                                                        ("limits.turnsPerRole.session", self.turns_limit))
                                 if limit is None), None)
        self.syncs = {source: Sync(*syncs.get(source, (None,) * 4)) for source in ("board", "local")}
        self.clock = self.syncs["local"].ok
        stalled_after = whole_limit(config, "worktrees.stalledAfterMinutes", 1, 999999, 30) or 30
        self.slots = [Slot(row, self.clock, stalled_after) for row in slots]
        self.takes, self.driver = read_takes(record), driver_starts(record)
        self.stops, self.grants = read_stops(record, self.takes), read_grants(record)
        open_takes = {take.slot: take for take in self.takes if take.end is None}
        self.working = {}  # issue -> the first busy slot that works on it (decision 8)
        for slot in self.slots:
            take = open_takes.get(slot.number)
            if take and slot.issue and not take.issues:  # taken, and no line names the issue yet
                take.issues.add(slot.issue)
            for number in [slot.issue] if slot.issue else sorted(take.issues) if take else ():
                self.working.setdefault(number, slot)
        self.place_queued(queue, spec_queue)

    def place_queued(self, queue, spec_queue):
        """Which issues the page shows in which part: a story that waits for approval is in no queue, and one at Done is not
        in the spec queue (iteration 149, decision 4)."""
        # an item without a row in issues is an issue of another repository
        self.on_board = {number: (title, status) for number, title, status, _, _ in self.items
                         if not self.copied or number in self.issues}
        review, done = self.statuses["specReview"], self.statuses["done"]
        self.waiting = [number for number, (_, status) in self.on_board.items()
                        if status == review and self.is_story(number) and self.is_open(number, status)]
        finished = {number for number, (_, status) in self.on_board.items() if status == done and self.is_story(number)}
        self.shown_queue = [n for n in queue if n not in self.waiting]
        self.shown_specs = [n for n in spec_queue if n not in self.waiting and n not in finished]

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

    def why_skipped(self, number, item, for_spec):
        """Why the driver would pass over a queued issue now, or None: the first reason of decision 7, with the words of
        iteration 144, decision 9, and for an entry of the spec queue those of iteration 146, decision 8. item: its title
        and status, None when it is not on the board."""
        if item is None:
            return "is not on the board"
        if number in self.epics:
            return "is an epic"
        bug = self.bug in self.labels[number]
        if bug and for_spec:
            return "is a bug"
        needed = self.statuses["ready" if bug or for_spec else "approved"]
        if item[1] != needed:
            return "is at %s, not %s" % (item[1] or "no status", needed)
        waits = self.waits_for(number)
        if waits:
            return waits
        epic = self.issues[number].paused_epic if number in self.issues else None
        if epic:
            return "not started: paused: epic #%d has the label paused" % epic
        spent = self.over_budget(number)
        grant = self.grants.get(number)
        if spent is not None and not (grant and grant.state == "open"):  # the gate counts nothing while a grant is open
            return ("blocked: limit: #%d has spent $%.2f in headless runs; the limit is $%.2f (limits.costPerIssueUsd)"
                    % (number, spent, self.cost_limit))
        return None

    def is_story(self, number):
        return number in self.labels and queue_command.is_story(self.config, self.labels[number])

    def next_step(self, number, for_spec):
        """What the driver would run for an entry of the joined queue; '-' for one that is no story and no bug."""
        if for_spec:
            return "spec"
        if self.is_story(number):
            return "implementation"
        return "fix" if number in self.labels and number not in self.epics else "-"

    def queued(self, for_spec):
        """The entries of one queue that the page shows in it, in order; no title and no status when the issue is not on the
        board (decision 7)."""
        numbers, found = self.shown_specs if for_spec else self.shown_queue, []
        for number in numbers:
            title, status = self.on_board.get(number, (None, None))
            why = self.why_skipped(number, self.on_board.get(number), for_spec)
            if number in self.working:
                says = "in work in slot %d" % self.working[number].number
            elif why:
                says = "would be skipped: " + why
            else:
                says = "can start" if self.copied else NOT_KNOWN
            found.append(Entry(number, title, status, self.next_step(number, for_spec), says,
                               self.stands_before(number, numbers),
                               not for_spec and not self.setting.off and self.passed_without_approval(number)))
        return found

    def stands_before(self, number, numbers):
        """The issues that a queued one depends on and that stand later in the same queue, not done, in ascending order; none
        for an entry in work or before the dependencies are copied (iteration 147, decision 4)."""
        if number in self.working or number not in self.issues:
            return []
        later = numbers[numbers.index(number) + 1:]
        return sorted(n for n in set(self.issues[number].depends_on)
                      if n in later and not (n in self.issues and self.issues[n].done))

    def passed_without_approval(self, number):
        """Whether it is a story at Approved that passed with approval off, which /next refuses when approval is on."""
        return (self.is_story(number) and approval.LABEL in self.labels[number]
                and self.on_board.get(number, (None, None))[1] == self.statuses["approved"])

    def refused_with_approval(self):
        """Every open issue of that kind: the queued ones in their order, then the others."""
        others = [item[0] for item in self.items if self.is_open(item[0], item[2])]
        numbers = dict.fromkeys(self.shown_queue + self.shown_specs + others)  # each once, in this order
        return [number for number in numbers if self.passed_without_approval(number)]

    def waits_for_approval(self, number):
        """What a story at Spec review waits for (iteration 149, decision 4; iteration 155, decision 9)."""
        if number in self.working:
            return "in work in slot %d" % self.working[number].number
        # iteration 155, decision 9 (docs/decisions/0014): it waits for approval only once its spec pull request is merged
        pull = self.pulls.get(number)
        if not pull:
            return "not ready for approval: no spec pull request was found"
        if pull != "merged":
            return "not ready for approval: its spec pull request is %s, not merged" % pull
        if self.setting.off:
            return "your approval, or /spec %d run again, which lets it pass when every condition holds" % number
        return "your approval"

    def status_place(self, status):
        """The place of a status in the order of the tables; an unknown one and no status come last."""
        order = list(self.statuses.values())
        return order.index(status) if status in order else len(order)

    def is_open(self, number, status):
        """Whether an issue on the board is open; before the dependencies are copied, whether it is not at Done."""
        if not self.copied:
            return status != self.statuses["done"]
        return number in self.issues and self.issues[number].state == "open"

    def why_not_queueable(self, number, status):
        """Why neither queue can take an issue on the board, or None; the page offers both queues, so two reasons are its own
        (iteration 149, decision 6)."""
        if number in self.epics:
            return "#%d is an epic; an epic cannot be queued" % number
        ready, approved = self.statuses["ready"], self.statuses["approved"]
        if self.is_story(number):
            if status in (ready, approved):
                return None
            return ("#%d is a story at %s; a story can be queued at %s for its spec or at %s for its implementation"
                    % (number, status or "no status", ready, approved))
        return queue_command.why_not_startable(self.config, number, status, self.labels[number])

    def not_queued(self):
        """The open issues on the board that stand in no queue and do not wait for approval: number, title, status, whether
        it is for the spec queue, and why it cannot be queued, None when it can; those come first (iteration 147, decision
        3). None instead of a list when no issue is open."""
        open_ones = [item for item in self.items if self.is_open(item[0], item[2])]
        if not open_ones:
            return None
        shown = {*self.shown_queue, *self.shown_specs, *self.waiting}
        found = [(number, title, status, self.is_story(number) and status == self.statuses["ready"],
                  self.why_not_queueable(number, status))
                 for number, title, status, _, _ in open_ones if number not in shown]
        return sorted(found, key=lambda row: (row[4] is not None, self.status_place(row[2]), row[0]))

    def rounds(self, number, skills):
        """The fix rounds and the check rounds of the stage with these skills (decision 9), and whether its last step is the
        hand-over; no fix rounds is None."""
        fix, lines = None, []
        for take in self.takes:
            steps = take.steps_of(number, skills)
            lines += steps
            used = None
            for step in steps:
                found = re.fullmatch(r"(?:fix-round|dispute|test-finding)-([1-9][0-9]*)", step.name)
                if found:
                    used = max(used or 0, int(found.group(1)))
                elif step.name in ("spec-review", "code-review"):
                    used = 0 if step.round == "0" else used or 0
            fix = fix if used is None else used  # the last take with such a line counts
        last = max(lines) if lines else None
        checks = [re.fullmatch(r"check-fix-([1-9][0-9]*)", step.name) for step in lines if step.branch == last.branch]
        return (fix, max((int(check.group(1)) for check in checks if check), default=0),
                last is not None and last.name == "handed-over")

    def minutes(self, number, skills):
        """The working minutes in the open take of the issue, else in its last closed one with a line of the stage; None
        without one (decision 9)."""
        if self.clock is None:
            return None
        takes = [take for take in self.takes if take.end is None and number in take.issues] or \
                [take for take in self.takes if take.end is not None and take.steps_of(number, skills)]
        return takes[-1].minutes(self.clock, self.driver.get(number, [])) if takes else None

    def round_marks(self, fix, check, handed_over):
        """The marks of the rounds, for a stage whose pull request is not merged (decision 10)."""
        limit, found = self.rounds_limit, []
        if limit is None:
            return found
        if fix is not None and fix >= limit:
            found.append("used up: fix rounds, %d of %d (review.maxFixRounds)" % (fix, limit))
        # with no round allowed, 0 of 0 holds from the start: only the hand-over tells that one was needed
        if check is not None and check >= limit and (limit > 0 or handed_over):
            found.append("used up: check rounds, %d of %d (review.maxFixRounds)" % (check, limit))
        return found

    def grantable(self, number):
        """The stop that one more run can answer: by a limit or by used-up rounds, and without a grant open or in use
        (iteration 148, decision 3; iteration 150, decision 2)."""
        stop = self.stops.get(number)
        return stop if stop and stop.word in GRANT_WORDS and not has_run(self.grants.get(number)) else None

    def marks(self, number, status, minutes):
        """The marks of a task other than those of its rounds, each one line (decision 10)."""
        found = []
        spent = self.over_budget(number)
        if spent is not None:
            found.append("used up: budget, $%.2f of $%.2f (limits.costPerIssueUsd)" % (spent, self.cost_limit))
        if minutes is not None and self.minutes_limit is not None and minutes >= self.minutes_limit:
            found.append("used up: time, %d of %d minutes (limits.minutesPerIssue)" % (minutes, self.minutes_limit))
        stop = self.stops.get(number)
        if stop and stop.word in LIMIT_WORDS:
            found.append("stopped by its limit: " + stop.text)
        elif stop and stop.word in ROUND_WORDS:
            found.append("stopped by its rounds: " + stop.text)
        elif stop:
            found.append("waits for %s: %s" % (WAITS_FOR.get(stop.word, "the maintainer"), stop.text))
        elif "blocked" in self.labels[number]:
            found.append("stopped: the label blocked is set; the record does not say why, the issue's comments may")
        waiting = [self.statuses[key] for key in ("ready", "specReview", "approved")]
        waits = self.waits_for(number) if status in waiting else None
        return found + ([waits] if waits else [])

    def is_task(self, number, status):
        """An open issue that is no epic and not at Backlog or Done, or that a busy slot works on (decision 8)."""
        if number in self.epics or self.copied and (number not in self.issues or self.issues[number].state != "open"):
            return False
        return number in self.working or status not in (self.statuses["backlog"], self.statuses["done"])

    def tasks(self):
        """The tasks in the order of the table (decisions 8 to 10)."""
        skills_at = {self.statuses[key]: skills for key, skills in STAGES.items()}
        found = []
        for number, title, status, _, pull in self.items:
            if not self.is_task(number, status):
                continue
            skills = skills_at.get(status, ())
            fix, check, handed_over = self.rounds(number, skills) if skills else (None, None, False)
            minutes = self.minutes(number, skills)
            # the linked pull request is that of the stage: linked_pull() of sync.py takes the spec's at the spec statuses
            marks = [] if pull == "merged" else self.round_marks(fix, check, handed_over)
            marks += self.marks(number, status, minutes)
            found.append(Task(number, title, status, self.working.get(number), fix, check, self.costs.get(number, 0),
                              minutes, marks, self.grantable(number), self.grants.get(number)))
        return sorted(found, key=lambda task: (self.status_place(task.status), task.number))

    def other_slots(self, tasks):
        """The busy slots that no row of these tasks shows (decision 8)."""
        shown = {task.slot.number for task in tasks if task.slot}
        return [slot for slot in self.slots if slot.number not in shown]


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
