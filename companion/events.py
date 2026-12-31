"""companion/events.py - the event record of a run for the companion (iteration 157, #735, decisions 1 to 6): the rules
of scripts/event.sh, from the same schema file (schema/events.json), since the companion cannot start a shell script
(Windows Python). append() writes one event to <folder>/events.tsv and its ledger form to <folder>/ledger.tsv; read()
gives the entries event.sh --read prints, in the same order and with the same text. A change to one is a change to the
other; tests/smoke-event.sh (events agree) compares them byte for byte."""
import json
import os
import re
import time

SCHEMA = os.path.join(os.path.dirname(os.path.abspath(__file__)), os.pardir, "schema", "events.json")
VERSION = "2"
TRIES = 21  # one write and its retries, 0.25 s apart, as event.sh
PAUSE = 0.25

STAMP = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")
RUN = re.compile(r"[A-Za-z0-9][A-Za-z0-9._:@-]{0,79}")
ISSUE = re.compile(r"[1-9][0-9]{0,8}")
WHOLE = re.compile(r"[0-9]{1,15}")
LIST = re.compile(r"[0-9]{1,15}(,[0-9]{1,15})*")
CONTROL = re.compile(r"[\x00-\x1f\x7f]")

_kinds = None


def _refuse(reason):
    import grant  # late: grant appends through this module
    raise grant.Refused(reason)


def kinds():
    """The kinds of the schema: {kind: (issue field name or None, [9 entries: None or dict])}."""
    global _kinds
    if _kinds is None:
        with open(SCHEMA, encoding="utf-8") as f:
            schema = json.load(f)
        if str(schema.get("version")) != VERSION:
            raise ValueError("the schema %s is not of version %s" % (SCHEMA, VERSION))
        _kinds = {k: (v.get("issue"), list(v["fields"])) for k, v in schema["kinds"].items()}
    return _kinds


def _is_run(run):
    return isinstance(run, str) and RUN.fullmatch(run) is not None and not run.startswith("v1-")


def _is_issue(text):
    return ISSUE.fullmatch(text) is not None


def _check(entry, name, value):
    if CONTROL.search(value):
        _refuse("the value of '%s' holds a control character" % name)
    if value == "":
        return
    kind = entry["type"]
    if kind == "whole" and not WHOLE.fullmatch(value):
        _refuse("the value of '%s' is not a whole number of 1 to 15 digits" % name)
    if kind == "list" and not LIST.fullmatch(value):
        _refuse("the value of '%s' is not a list of whole numbers" % name)
    if kind == "stamp" and not STAMP.fullmatch(value):
        _refuse("the value of '%s' is not a stamp YYYY-MM-DDTHH:MM:SSZ" % name)
    if kind == "word" and value not in entry.get("words", ()):
        _refuse("the value of '%s' is not one of: %s" % (name, " ".join(entry.get("words", ()))))
    if kind not in ("whole", "list", "stamp", "word", "text"):
        _refuse("the field '%s' has the unknown type '%s'" % (name, kind))


def _now():
    import sync  # late: only when no stamp is given
    return sync.now()


def _put(path, line):
    """One write of the line, tried again on failure; a last line without a line feed does not swallow it."""
    for i in range(TRIES):
        try:
            start = b""
            try:
                with open(path, "rb") as f:
                    f.seek(0, os.SEEK_END)
                    if f.tell() > 0:
                        f.seek(-1, os.SEEK_END)
                        start = b"" if f.read(1) == b"\n" else b"\n"
            except FileNotFoundError:
                pass
            with open(path, "ab") as f:
                f.write(start + line.encode("utf-8", "surrogateescape") + b"\n")
            return
        except OSError:
            if i == TRIES - 1:
                raise
            time.sleep(PAUSE)


def append(folder, kind, fields, run, issue, stamp=None):
    """Append one event (decisions 2 to 4). fields: {name: value} of the kind; run: an id, or None for NIGHTMILL_RUN or
    interactive; issue: a number or None for the kind's issue field. Raises grant.Refused for an event the schema does
    not know (nothing written), OSError for no folder or a write that still fails (a failed events.tsv write skips
    ledger.tsv)."""
    known = kinds()
    if kind not in known:
        _refuse("unknown kind '%s'" % kind)
    issue_field, entries = known[kind]
    values = [""] * 9
    for name, value in fields.items():
        pos = next((i for i, e in enumerate(entries) if e is not None and e.get("name") == name), None)
        if pos is None:
            _refuse("'%s' is not a field of %s" % (name, kind))
        if not isinstance(value, str):
            _refuse("the value of '%s' is not text" % name)
        _check(entries[pos], name, value)
        values[pos] = value
    if run is None:
        run = os.environ.get("NIGHTMILL_RUN") or "interactive"
        if not _is_run(run):
            _refuse("NIGHTMILL_RUN '%s' is not a run id" % run)
    elif not _is_run(run):
        _refuse("the run '%s' is not a run id" % run)
    if issue is not None:
        if isinstance(issue, bool) or not isinstance(issue, int) or not 1 <= issue <= 999999999:
            _refuse("the issue '%s' is not 1 to 999999999" % (issue,))
        issue = str(issue)
    else:
        issue = ""
        if issue_field:
            for i, e in enumerate(entries):
                if e is not None and e.get("name") == issue_field:
                    if _is_issue(values[i]):
                        issue = values[i]
                    break
    if stamp is not None and (not isinstance(stamp, str) or not STAMP.fullmatch(stamp)):
        _refuse("the stamp '%s' is not YYYY-MM-DDTHH:MM:SSZ" % (stamp,))
    if not folder:
        _refuse("no folder given")
    if not os.path.isdir(folder):
        raise FileNotFoundError("the record was not written (no folder %s)" % folder)
    if stamp is None:
        stamp = _now()
    rest = "\t".join(values)
    _put(os.path.join(folder, "events.tsv"), "\t".join((VERSION, kind, stamp, run, issue, rest)))
    _put(os.path.join(folder, "ledger.tsv"), "\t".join((kind, stamp, rest)))


def _lines(path):
    """The lines of a file (decoded so that they encode back to the same bytes) and whether the last one has no line
    feed; a missing file has none."""
    try:
        with open(path, "rb") as f:
            data = f.read()
    except FileNotFoundError:
        return [], False
    parts = data.split(b"\n")
    nolf = parts[-1] != b""
    if not nolf:
        parts = parts[:-1]
    return [p.decode("utf-8", "surrogateescape") for p in parts], nolf


def read(folder, form="events"):
    """The entries of event.sh --read --slots FOLDER --form FORM (decision 6), each a line ending in a line feed but a
    last ledger.tsv line without one in the ledger form. Raises OSError for a file that exists and cannot be read."""
    if form not in ("events", "ledger"):
        raise ValueError("form is events or ledger")
    known = kinds()
    ipos = {}
    for k, (issue_field, entries) in known.items():
        ipos[k] = 0
        for i, e in enumerate(entries):
            if issue_field and e is not None and e.get("name") == issue_field:
                ipos[k] = i + 3
    events, forms, queue = [], [], {}
    elines, _ = _lines(os.path.join(folder, "events.tsv"))
    for line in elines:
        a = line.split("\t")
        if (len(a) != 14 or a[0] != VERSION or a[1] not in known or not STAMP.fullmatch(a[2]) or not _is_run(a[3])
                or (a[4] != "" and not _is_issue(a[4]))):
            continue
        lf = "\t".join([a[1], a[2]] + a[5:14])
        queue.setdefault(lf, []).append(len(events))
        events.append(line)
        forms.append(lf)
    out, paired = [], set()

    def emit(j):
        out.append((forms[j] if form == "ledger" else events[j]) + "\n")

    def v1(raw, text, number, end="\n"):
        if form == "ledger":
            out.append(raw + end)
            return
        a = text.split("\t")
        if len(a) != 11 or not STAMP.fullmatch(a[1]) or a[0] not in known:
            return
        p = ipos[a[0]]
        issue = a[p - 1] if p and _is_issue(a[p - 1]) else ""
        out.append("\t".join(["1", a[0], a[1], "v1-%d" % number, issue] + a[2:11]) + "\n")

    llines, nolf = _lines(os.path.join(folder, "ledger.tsv"))
    held = llines.pop() if nolf else None
    used = {}
    for number, line in enumerate(llines, 1):
        text = line[:-1] if line.endswith("\r") else line
        k = used.get(text, 0)
        if k < len(queue.get(text, ())):
            used[text] = k + 1
            j = queue[text][k]
            paired.add(j)
            emit(j)
        else:
            v1(line, text, number)
    for j in range(len(events)):
        if j not in paired:
            emit(j)
    if held is not None:
        text = held[:-1] if held.endswith("\r") else held
        v1(held, text, len(llines) + 1, end="")
    return out
