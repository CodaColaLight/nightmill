"""companion/grant.py - one more run for a task that a limit or its used-up rounds stopped (iteration 148, #528,
decision 3; iteration 150, #712): the check against the slots' record itself, not its copy, and the one event it
appends there (companion/events.py: events.tsv and its ledger.tsv line). It changes no limit, no label and no status."""
import os
import re

import events
import sync
import tasks

WHO_LENGTH = 100


class Refused(Exception):
    """No run is granted and the record stays as it was."""


def who(main):
    """The git user.name of the main checkout, fit for a field of the record. It is a record and no proof: the page has no
    login."""
    name = (sync.git(main, "config", "user.name") or b"").decode("utf-8", "replace")
    name = re.sub(r"[\r\n\u2028\u2029]+", " ", name.strip())
    return re.sub(r"[\x00-\x1f\x7f-\x9f]", "", name)[:WHO_LENGTH].strip() or "unknown"


def give(config, main, issue, stopped_at, open_tasks):
    """Append the grant that answers the stop of an issue at that time, or raise Refused, sync.PartFailed or OSError.
    open_tasks: the numbers of the tasks in the copy. Call it for one request at a time."""
    path = os.path.join(sync.slots_folder(config, main), "ledger.tsv")
    data = sync.read_file(path) or b""
    record = [row[-1] for row in sync.record_rows(data)]
    if tasks.has_run(tasks.read_grants(record).get(issue)):
        raise Refused("#%d already has one more run" % issue)
    stop = tasks.read_stops(record, tasks.read_takes(record)).get(issue)
    if stop is None or stop.at != stopped_at:
        raise Refused("#%d has gone on since the page was loaded" % issue)
    if stop.word not in tasks.GRANT_WORDS:
        raise Refused("#%d was not stopped by a limit" % issue)
    if issue not in open_tasks:
        raise Refused("#%d is not an open task" % issue)
    # through the event record (iteration 157, #735, decision 5): events.tsv and the same ledger.tsv line as before, the
    # run "page"; events.append keeps a last line that was cut short from swallowing this one, in both files
    events.append(os.path.dirname(path), "grant", {"who": who(main), "stopAt": stop.at, "word": stop.word,
                                                   "issue": str(issue)}, "page", issue)
