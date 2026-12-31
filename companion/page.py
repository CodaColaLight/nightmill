"""companion/page.py - the HTML of the page (iteration 145, #525, decision 5): one document without a script or a link, and
with nothing loaded; its only forms send a change of a queue (iteration 147, #527, decision 5) or lead to the question of the
approval switch and back (iteration 149, #529, decisions 7 and 8), or grant one more run (iteration 148, #528, decision 3);
and the graph, one SVG (iteration 145, decision 11)."""
import html
import re
import time

import approval
import sync
import tasks

REFRESH_SECONDS = 30
STYLE = """
body { font: 15px/1.5 system-ui, sans-serif; margin: 2rem; color: #222; background: #fff; }
.error { color: #b00020; }
table { border-collapse: collapse; }
th, td { border: 1px solid #ccc; padding: .3rem .6rem; text-align: left; vertical-align: top; }
.graph { overflow-x: auto; }
.graph text { font-size: 12px; fill: #222; }
.node { fill: #f4f6f8; stroke: #8a939c; }
.arrow { fill: none; stroke: #555555; stroke-width: 1.5; }
.done { stroke-dasharray: 5 4; }
.circle { stroke: #b00020; }
.head { fill: #555555; }
.circle-head { fill: #b00020; }
"""
NOT_COPIED = "<p>The dependencies were not copied yet; run companion sync.</p>"
QUEUE_COLUMNS = ("Position", "Issue", "Status", "What the driver would do", "Change")
COLUMNS = ("Issue", "Status", "Step", "Slot and agent", "Fix rounds", "Check rounds", "Cost", "Minutes", "Marks",
           "One more run")
TITLE_LENGTH = 28
WIDTH, HEIGHT, GAP_X, GAP_Y, MARGIN = 230, 46, 70, 26, 10  # of the graph's nodes, in pixels


def plain(value):
    """A value without control characters and the marks that change the writing direction."""
    return re.sub(r"[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]", "", str(value))


def text(value):
    """A value as text for HTML and SVG: plain and escaped. Every value from the database, the configuration or an error
    goes through here."""
    return html.escape(plain(value), quote=True)


def shell(body, reloads=True):
    """The whole document around a body that is already HTML."""
    reload = '<meta http-equiv="refresh" content="%d">\n' % REFRESH_SECONDS if reloads else ""
    return ('<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
            '%s<title>nightmill companion</title>\n<style>%s</style>\n</head>\n'
            '<body>\n%s\n</body>\n</html>\n' % (reload, STYLE, body))


def utc(seconds):
    return time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime(seconds))


def age(seconds):
    """A number of seconds in its largest whole unit; 0 for a time in the future."""
    for name, length in (("day", 86400), ("hour", 3600), ("minute", 60), ("second", 1)):
        count = max(0, seconds) // length
        if count or length == 1:
            return "%d %s%s" % (count, name, "" if count == 1 else "s")


def sync_lines(state):
    """When the board and the local files were last copied, and a failure since then (decision 6)."""
    now, parts = sync.now_seconds(), []
    for name, source in (("Board", "board"), ("Slots and record", "local")):
        last = state.syncs[source]
        line = "%s: never synced" % name
        if last.ok is not None:
            line = "%s: last sync %s (%s ago)" % (name, utc(last.ok), age(now - last.ok))
        if last.failed is not None:
            again = ""
            if last.retry is not None and last.retry > now:
                again = "; GitHub is asked again after %s" % utc(last.retry)
            line += '<br>\n<span class="error">The last sync failed at %s: %s%s</span>' % (
                utc(last.failed), text(last.reason), again)
        parts.append("<p>%s</p>" % line)
    return "\n".join(parts)


def approval_part(setting):
    """The setting in force, where it comes from, and the switch, which only opens the question (iteration 149, decisions 1
    and 7)."""
    parts = ["<p>%s<br>\n%s</p>" % tuple(text(line) for line in setting.lines())]
    if setting.changeable:
        parts.append('<form method="get" action="/approval">\n<button>Turn approval %s</button>\n</form>' % setting.other)
    else:
        parts.append("<p>It cannot be changed here: the configuration is not on a base branch.</p>")
    return "\n".join(parts)


def queue_rows(state, for_spec, joined=False, first=1):
    """The rows of one queue, each with what would happen to the entry (iteration 145, decision 7), a warning when it stands
    before one it depends on, and its buttons (iteration 147, decisions 2 and 4). joined: they are a part of the one table,
    whose form posts to the driver's queue; first: the position of the first."""
    entries = state.queued(for_spec)
    path = "/spec-queue" if for_spec and joined else None
    where = " in the spec queue" if for_spec else " in the queue"
    rows = []
    for at, entry in enumerate(entries):
        number, says = entry.number, text(entry.says)
        if entry.before:
            says += '<br>\n<span class="error">Warning: it stands before %s, which it depends on.</span>' % numbers(entry.before)
        if entry.passed:
            says += "<br>\nIt passed with approval off; /next refuses it unless you set %s again after that." % text(
                state.statuses["approved"])
        buttons = []
        if at > 0:
            buttons.append(button("Up", "move %d before %d" % (number, entries[at - 1].number),
                                  "Move #%d up%s" % (number, where), path))
        if at < len(entries) - 1:
            buttons.append(button("Down", "move %d after %d" % (number, entries[at + 1].number),
                                  "Move #%d down%s" % (number, where), path))
        buttons.append(button("Remove", "remove %d" % number,
                              "Remove #%d from the %s" % (number, "spec queue" if for_spec else "queue"), path))
        rows.append((first + at, "#%d %s" % (number, text(entry.title or "")),
                     "-" if entry.title is None else text(entry.status or "no status"))
                    + ((entry.step,) if joined else ()) + (says, " ".join(buttons)))
    return rows


def queue_table(state, for_spec, empty):
    rows = queue_rows(state, for_spec)
    if not rows:
        return "<p>%s</p>" % empty
    return form(table(QUEUE_COLUMNS, rows), "/spec-queue" if for_spec else "/queue")


# iteration 155, decision 9: the meaning of Spec review (docs/decisions/0014), under the heading Waiting for approval
SPEC_REVIEW_MEANS = ("A story waits here for your approval once its "
                     "spec pull request is merged into the base branch and its checks passed (decision 0014).")


def waiting_list(state):
    """The stories at Spec review (iteration 149, decision 4)."""
    if not state.waiting:
        return "<p>No story waits for approval.</p>"
    return table(("Issue", "What it waits for"),
                 [("#%d %s" % (number, text(state.on_board[number][0])), text(state.waits_for_approval(number)))
                  for number in state.waiting])


def queue_parts(state):
    """With approval on the spec queue, the stories that wait for approval and the implementation queue; with approval off
    one queue, in the order in which the driver takes its entries (iteration 149, decisions 2 and 3)."""
    parts = []
    if state.paused:
        parts.append("<p>The project is paused (limits.paused): the driver starts nothing.</p>")
    waiting = ["<h2>Waiting for approval</h2>", waiting_list(state), "<p>%s</p>" % text(SPEC_REVIEW_MEANS)]
    if not state.setting.off:
        return parts + ["<h2>Spec queue</h2>",
                        queue_table(state, True, "The spec queue is empty; the driver writes no spec.")] + waiting + [
            "<h2>Implementation queue</h2>",
            queue_table(state, False, "The implementation queue is empty; the driver picks by priority."),
            "<p>The driver takes the first issue of the implementation queue that can start, and a story of the spec queue only "
            "when there is none.</p>"]
    rows = queue_rows(state, False, joined=True)
    rows += queue_rows(state, True, joined=True, first=len(rows) + 1)
    parts.append("<h2>Queue</h2>")
    if rows:
        parts += [form(table(QUEUE_COLUMNS[:3] + ("Next step",) + QUEUE_COLUMNS[3:], rows), "/queue"),
                  "<p>An issue that can be implemented stands before a story whose spec is not written.</p>"]
    else:
        parts.append("<p>The queue is empty; the driver writes no spec and picks by priority.</p>")
    return parts + (waiting if state.waiting else [])


def not_queued_list(state):
    """The other open issues, each with its button or with why it cannot be queued (iteration 147, decision 3)."""
    found = state.not_queued()
    if found is None:
        return "<p>No issue is open.</p>"
    if not found:
        return "<p>Every open issue on the board is in the queue.</p>"
    rows = []
    for number, title, status, for_spec, why in found:
        name = "Add #%d to the %s" % (number, "spec queue" if for_spec else "implementation queue")
        rows.append(("#%d %s" % (number, text(title)), text(status or "no status"),
                     text(why) if why else form(button("Add", "add %d" % number, name),
                                                "/spec-queue" if for_spec else "/queue")))
    return (table(("Issue", "Status", "Change"), rows) +
            "\n<p>This is as of the last sync of the board. Add reads the board from GitHub again.</p>")


def result_list(results):
    """What the last changes gave, newest first: a time, the line of the command and whether it is an error (iteration 147,
    decision 6)."""
    if not results:
        return []
    lines = ["<li%s>%s %s</li>" % (' class="error"' if failed else "", utc(at), text(line)) for at, line, failed in results]
    return ["<h3>Changes made on this page</h3>", "<ul>\n%s\n</ul>" % "\n".join(lines)]


def button(label, change, name, path=None):
    """A button that sends this change, to a path of its own when it is not the one of its form; name says what it does to a
    reader who does not see its row."""
    return '<button name="change" value="%s" aria-label="%s"%s>%s</button>' % (
        change, name, ' formaction="%s"' % path if path else "", label)


def form(body, path):
    return '<form method="post" action="%s">\n%s\n</form>' % (path, body)


def numbers(issues):
    """'#<a>, #<b>', or 'none'."""
    return ", ".join("#%d" % n for n in issues) or "none"


def table(columns, rows):
    """A table of cells that are already HTML."""
    head = "".join("<th>%s</th>" % name for name in columns)
    body = "\n".join("<tr>%s</tr>" % "".join("<td>%s</td>" % cell for cell in row) for row in rows)
    return "<table>\n<thead><tr>%s</tr></thead>\n<tbody>\n%s\n</tbody>\n</table>" % (head, body)


def used(value, limit, form="%d"):
    """'<used> of <limit>': '-' without a value, '?' for a limit whose value is refused."""
    return "-" if value is None else "%s of %s" % (form % value, "?" if limit is None else form % limit)


def moment(at):
    """A time of the record as the page writes its times; what is no time stays as it is."""
    seconds = tasks.utc_seconds(at)
    return text(at) if seconds is None else utc(seconds)


def grant_text(grant):
    """Who granted the last one more run of a task, when, and what became of it (iteration 148, decision 4)."""
    given = "by %s at %s" % (text(grant.who), moment(grant.at))
    if grant.state == "open":
        return "granted %s; not started yet" % given
    if grant.state == "in use":
        return "runs on a grant %s, since %s" % (given, moment(grant.used_at))
    return "last grant: %s, %s" % (given, "used at " + moment(grant.used_at) if grant.state == "used" else "not used")


# what a run on a grant does, by the word of the stop it answers (iteration 150, #712, decision 2); a limit's word has no text
ROUND_TEXTS = {
    "fix-rounds": "one fix round on the open findings and a review of the change; ",
    "check-rounds": "one check fix round on the red check and a review of it; ",
    "undone-round": "the work goes on from its last commit, with its fix rounds counted from zero; ",
}


def one_more_run(state, task):
    """The button for one more run and what that run may use, for a task stopped by a limit (iteration 148, decision 3) or by
    its used-up rounds (iteration 150, decision 2), and below it the last grant."""
    parts = []
    if task.stop and state.run_refused:
        parts.append("<div>no run can start: %s is not usable</div>" % state.run_refused)
    elif task.stop:
        grant = '<button name="grant" value="%d %s" aria-label="Grant #%d one more run">Grant</button>' % (
            task.number, text(task.stop.at), task.number)
        parts += [form(grant, "/grant"),
                  "<div>One more run: %s%d minutes; when the driver runs it, also $%.2f and %d turns.</div>" % (
                      ROUND_TEXTS.get(task.stop.word, ""), state.minutes_limit, state.cost_limit, state.turns_limit)]
    if task.grant:
        parts.append("<div>%s</div>" % grant_text(task.grant))
    return "\n".join(parts)


def task_table(state):
    """The tasks, and below them the busy slots that work on none (decisions 8 to 10)."""
    parts, found = [], state.tasks()
    if state.refused:
        parts.append('<p class="error">Not a value the limit can have, so nothing is measured against it: %s</p>'
                     % text(", ".join(state.refused)))
    rows = []
    for task in found:
        slot = task.slot
        rows.append(("#%d %s" % (task.number, text(task.title)), text(task.status or "no status"),
                     text(slot.step) if slot else "-", "slot %d, %s" % (slot.number, slot.agent) if slot else "-",
                     used(task.fix, state.rounds_limit), used(task.check, state.rounds_limit),
                     used(task.cost, state.cost_limit, "$%.2f"), used(task.minutes, state.minutes_limit),
                     "".join("<div>%s</div>" % text(mark) for mark in task.marks),
                     one_more_run(state, task)))
    parts.append(table(COLUMNS, rows))
    if state.clock is None:
        parts.append("<p>The slots and the record were never synced, so no minutes and no agent state are known.</p>")
    else:
        parts.append("<p>The minutes and the agent states are those of %s, the last good sync of the slots and the "
                     "record.</p>" % utc(state.clock))
    others = [("slot %d" % slot.number, text(slot.branch or "-"), text(slot.step), slot.agent)
              for slot in state.other_slots(found)]
    if others:
        parts += ["<h3>Busy slots without a task</h3>", table(("Slot", "Branch", "Step", "Agent"), others)]
    return "\n".join(parts)


def corner(place):
    """The upper left corner of the node at a column and a row."""
    column, row = place
    return MARGIN + column * (WIDTH + GAP_X), MARGIN + row * (HEIGHT + GAP_Y)


def node(issue, place):
    x, y = corner(place)
    title = plain(issue.title or issue.shown)
    short = title if len(title) <= TITLE_LENGTH else title[:TITLE_LENGTH - 1] + "\u2026"
    words = "#%d%s \u00b7 %s" % (issue.number, " \u00b7 epic" if issue.epic else "", issue.shown)
    return ('<g><title>%s</title><rect class="node" x="%d" y="%d" width="%d" height="%d" rx="5"/>'
            '<text x="%d" y="%d">%s</text><text x="%d" y="%d">%s</text></g>'
            % (text(title), x, y, WIDTH, HEIGHT, x + 10, y + 19, text(words), x + 10, y + 36, text(short)))


def arrow(start, end, done, circle):
    """The arrow between the nodes at two places: from the right edge of the first to the left edge of the second, and the
    other way round when it closes a circle and so goes back."""
    (x1, y1), (x2, y2) = corner(start), corner(end)
    bow = 0
    if start == end:  # an issue that depends on itself: a loop below its node
        points = (x1 + 60, y1 + HEIGHT, x1 + 60, y1 + HEIGHT + 24, x1 + 30, y1 + HEIGHT + 24, x1 + 30, y1 + HEIGHT)
    else:
        if start[0] < end[0]:
            x1, y1, y2, bend = x1 + WIDTH, y1 + 18, y2 + 18, GAP_X // 2
        else:
            x2, y1, y2, bend = x2 + WIDTH, y1 + 34, y2 + 34, -GAP_X // 2
        if start[1] == end[1] and abs(start[0] - end[0]) > 1:  # below the nodes between them, not behind them
            bow = HEIGHT + GAP_Y
        points = (x1, y1, x1 + bend, y1 + bow, x2 - bend, y2 + bow, x2, y2)
    return ('<path class="arrow%s%s" marker-end="url(#%s)" d="M %d %d C %d %d, %d %d, %d %d"/>'
            % ((" done" if done else "", " circle" if circle else "", "circle-head" if circle else "head") + points))


def graph(state):
    drawn = tasks.Graph(state)
    if not drawn.numbers:
        return "<p>No issue is open.</p>"
    corners = [corner(place) for place in drawn.places.values()]
    width = max(x for x, _ in corners) + WIDTH + MARGIN
    height = max(y for _, y in corners) + HEIGHT + GAP_Y + MARGIN
    parts = ['<div class="graph">', '<svg width="%d" height="%d">' % (width, height), "<defs>"]
    parts += ['<marker id="%s" viewBox="0 0 8 8" refX="8" refY="4" markerWidth="8" markerHeight="8" orient="auto" '
              'markerUnits="userSpaceOnUse"><path class="%s" d="M 0 0 L 8 4 L 0 8 z"/></marker>' % (name, name)
              for name in ("head", "circle-head")]
    parts.append("</defs>")
    parts += [arrow(drawn.places[a], drawn.places[b], drawn.issues[a].done, (a, b) in drawn.in_circle)
              for a, b in drawn.arrows]
    parts += [node(drawn.issues[n], drawn.places[n]) for n in drawn.numbers]
    parts += ["</svg>", "</div>"]
    parts += ['<p class="error">Circle of dependencies: %s</p>' % text(tasks.path_text(path)) for path in drawn.circles]
    return "\n".join(parts)


WORDS = """<h2>What the words mean</h2>
<p>The queues are judged as of the last sync. Whether the driver already tried an entry in its current run is not known
here.</p>
<p>The status of a story puts it in its place: before its spec in the spec queue, at the spec's review with the stories that
wait for approval, and after that in the implementation queue. While approval is off the two queues are shown as one. A sync
moves an entry whose status changed to the end of the other queue.</p>
<p>A button of a queue changes that queue and nothing else: no status, no label and no issue. The driver reads the queues at
its next pick, so a change never interrupts a step.</p>
<p>The switch asks first and then opens a pull request on GitHub. The setting changes when you merge it and this checkout has
fetched the base branch, not before.</p>
<p>The fix and check rounds are those of the stage the task is at, and the minutes are the working time in its current or last
take of a slot. Only headless runs of the driver report a cost. An agent is stalled when its last report is older than
worktrees.stalledAfterMinutes, and unknown without a report.</p>
<p>A limit is used up when the number used has reached it. That alone does not stop a task: with its rounds used up it can
still finish when its last review or check is clean, and with its time used up when the limits are not checked again. The
label blocked tells that it was stopped.</p>
<p>An arrow goes from an issue to the one that depends on it. It is solid while the first is open and dashed when it is done;
an arrow of a circle is red, and the circle is named under the graph.</p>"""


def document(config, state, results=()):
    github = config["github"]
    said = [] if state.copied else [NOT_COPIED]
    parts = ["<h1>%s/%s</h1>" % (text(github["owner"]), text(github["repo"]))]
    parts += ["<h2>Last sync</h2>", sync_lines(state), "<h2>Approval of specs</h2>", approval_part(state.setting)]
    parts += result_list(results) + said + queue_parts(state)
    parts += ["<h2>Not in the queue</h2>", not_queued_list(state)]
    parts += ["<h2>Tasks</h2>"] + said + [task_table(state)]
    parts += ["<h2>Dependencies</h2>"] + (said or [graph(state)]) + [WORDS]
    return shell("\n".join(parts))


def question(state):
    """What the switch will change, and whether to do it (iteration 149, decision 8). It does not reload itself."""
    setting = state.setting
    if not setting.changeable:
        return shell("<h1>Approval of specs</h1>\n%s" % approval_part(setting), reloads=False)
    queue, specs, waiting = numbers(state.shown_queue), numbers(state.shown_specs), numbers(state.waiting)
    approved, base = state.statuses["approved"], setting.source.base
    if setting.off:
        lines = ["The queue is separated by status. Spec queue: %s. Waiting for approval: %s. Implementation queue: %s."
                 % (specs, waiting, queue),
                 "At %s with the label %s: %s. /next refuses each of them unless you set %s again."
                 % (approved, approval.LABEL, numbers(state.refused_with_approval()), approved)]
    else:
        lines = ["The two queues become one: %s, then %s." % (queue, specs),
                 "A story whose spec meets the conditions is then implemented without your approval, and no person reads that "
                 "spec.",
                 "Waiting for approval now: %s. They go on waiting; /spec <n> run again lets one pass when every condition "
                 "holds." % waiting,
                 "The repository needs the label %s; without it every story still waits for you." % approval.LABEL]
    lines.insert(0, "This opens a pull request that sets %s to %s in %s on %s. Nothing changes until you merge it and this "
                    "checkout has fetched %s. It is never merged by itself."
                 % (approval.KEY, "true" if setting.off else "false", sync.CONFIG, base, base))
    synced = state.syncs["board"].ok
    lines.append("The board was never synced." if synced is None
                 else "This is as of the last sync of the board, %s." % utc(synced))
    parts = ["<h1>Turn the approval of specs %s?</h1>" % setting.other] + ["<p>%s</p>" % text(line) for line in lines]
    parts += [form('<button name="approval" value="%s">Open the pull request</button>' % setting.other, "/approval"),
              '<form method="get" action="/">\n<button>Cancel</button>\n</form>']
    return shell("\n".join(parts), reloads=False)


def failure(reason, reloads=True):
    """The page when the configuration or the database cannot be read."""
    return shell('<h1>The page cannot be shown</h1>\n<p class="error">%s</p>' % text(reason), reloads)
