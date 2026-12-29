"""companion/approval.py - whether the approval of specs is on, and the pull request that changes it (iteration 149, #529,
decisions 1, 9 and 10; docs/decisions/0012). Nothing here merges, fetches or writes a local file: the maintainer's merge
is what changes the setting."""
import base64
import json
import re
import time
from collections import namedtuple

import store
import sync

KEY = "approval.required"
LABEL = "approval-off"  # what scripts/approval.sh puts on a story that passed with approval off
UNSAFE = "%s on %s cannot be edited safely; change approval.required by hand"
MISSING = object()

READ = """
query($owner: String!, $repo: String!, $ref: String!, $path: String!) {
  repository(owner: $owner, name: $repo) {
    id
    ref(qualifiedName: $ref) { target { oid ... on Commit { file(path: $path) { object {
      ... on Blob { text isTruncated byteSize }
    } } } } }
    pullRequests(first: 100, states: [OPEN]) { nodes { number url headRefName isCrossRepository } }
  }
}
"""
CREATE_REF = """
mutation($input: CreateRefInput!) { createRef(input: $input) { ref { name } } }
"""
CREATE_COMMIT = """
mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid } } }
"""
CREATE_PULL = """
mutation($input: CreatePullRequestInput!) { createPullRequest(input: $input) { pullRequest { number url } } }
"""
BODY = """This sets `approval.required` to `%s` in `%s`.

%s

nightmill's decision record 0012 (the approval of specs can be turned off) has the rule: only the maintainer turns the approval
of specs off or on, by merging this change into the base branch.

The page of nightmill's companion opened this pull request when its switch was used. Only the maintainer merges it, and
auto-merge is not enabled on it.
"""
EFFECT = {
    "off": "With `false`, a story whose spec meets the conditions of that record is implemented without the maintainer's "
           "approval; every other one still waits for it. The repository needs the label `approval-off`.",
    "on": "With `true`, the maintainer approves each spec, except those that `approval.byRule` passes when it is on.",
}


class Refused(Exception):
    """The setting is not changed, and nothing was written."""


def word(off):
    return "off" if off else "on"


def is_off(config):
    """Off only for the boolean false: the rule of scripts/approval.sh, which reads the base branch too; a change to one
    is a change to the other."""
    return sync.get(config, KEY) is False


class Setting:
    """The setting in force. source: a sync.Source; approval is on when the configuration is not the base branch's."""

    def __init__(self, config, source):
        self.source = source
        self.changeable = source.why is None
        self.off = self.changeable and is_off(config)
        self.other = word(not self.off)
        # approval.sh reads the rule from the base branch only too
        self.by_rule = self.changeable and sync.get(config, "approval.byRule.enabled") is True
        self.value = sync.get(config, KEY, MISSING)

    def lines(self):
        """What is in force, and where it comes from."""
        if self.off:
            first = "Off: a story whose spec meets the conditions passes without you; every other one waits for you."
        elif self.by_rule:
            first = "On: you approve each spec, except those that approval.byRule passes."
        else:
            first = "On: you approve each spec."
        if not self.changeable:
            return first, "From the working tree, because %s: there approval is always on." % self.source.why
        if self.value is MISSING:
            says = "absent, and the default is true."
        elif isinstance(self.value, bool):
            says = "%s." % json.dumps(self.value)
        else:
            says = "%s, which is not the boolean false." % json.dumps(self.value, ensure_ascii=False)
        return first, "From %s on origin/%s, commit %s, as last fetched: %s is %s" % (
            sync.CONFIG, self.source.base, self.source.commit[:7], KEY, says)


# --- the edit (decision 10) ---

def skip_space(text, at):
    return re.compile(r"[ \t\r\n]*").match(text, at).end()


def members(text, at):
    """(name, start of the value, its end) of each member of the object that starts at a place of a valid JSON text."""
    decoder, found = json.JSONDecoder(), []
    at = skip_space(text, at + 1)
    while text[at] != "}":
        name, at = decoder.raw_decode(text, at)
        start = skip_space(text, skip_space(text, at) + 1)  # after the colon
        _, end = decoder.raw_decode(text, start)
        found.append((name, start, end))
        at = skip_space(text, end)
        if text[at] == ",":
            at = skip_space(text, at + 1)
    return found


def edited(text, value):
    """The text of a configuration with approval.required set to a boolean and no other character changed, or None when that
    cannot be done safely."""
    said = json.dumps(value)
    try:
        wanted = json.loads(text)
        if not isinstance(wanted, dict) or not isinstance(wanted.setdefault("approval", {}), dict):
            return None
        wanted["approval"]["required"] = value
        root = text.index("{")
        approval = [start for name, start, _ in members(text, root) if name == "approval"]
        if len(approval) > 1:
            return None
        if not approval:
            eol = "\r\n" if "\r\n" in text else "\n"
            line = '%s  "approval": { "required": %s },' % (eol, said)
            alone = re.match(r"[ \t]*\r?\n", text[root + 1:])  # the rest already starts on a new line
            new = text[:root + 1] + line + ("" if alone else eol) + text[root + 1:]
        else:
            inside = members(text, approval[0])
            required = [(start, end) for name, start, end in inside if name == "required"]
            if len(required) > 1:
                return None
            if required:
                start, end = required[0]
                new = text[:start] + said + text[end:]
            elif inside:
                first = skip_space(text, approval[0] + 1)
                space = text[approval[0] + 1:first] or " "
                new = '%s"required": %s,%s%s' % (text[:first], said, space, text[first:])
            else:
                rest = text[approval[0] + 1:]
                new = '%s "required": %s%s%s' % (text[:approval[0] + 1], said, " " if rest[0] == "}" else "", rest)
        # as text, because 1 and true are equal in Python
        same = json.dumps(json.loads(new), sort_keys=True) == json.dumps(wanted, sort_keys=True)
    except (ValueError, RecursionError):
        return None
    return new if same else None


# --- the pull request (decision 9) ---

Remote = namedtuple("Remote", "repository head text pulls")  # what GitHub has; text is None when the file cannot be used


class Change:
    """One change of the setting on GitHub. branch: set as soon as GitHub may have it."""

    def __init__(self, config, base, to):
        self.owner, self.repo = config["github"]["owner"], config["github"]["repo"]
        self.base, self.to, self.branch = base, to, None
        self.seconds = sync.gh_seconds(config)
        self.deadline = time.monotonic() + self.seconds  # one limit for all calls

    def ask(self, query, variables):
        return sync.graphql(variables, self.deadline, self.seconds, query)[0]

    def read(self):
        data = self.ask(READ, {"owner": self.owner, "repo": self.repo, "ref": "refs/heads/" + self.base,
                               "path": sync.CONFIG})
        repository = data.get("repository")
        target = sync.get(repository, "ref.target")
        if not target:
            raise sync.PartFailed("GitHub has no branch %s" % self.base)
        blob = sync.get(target, "file.object") or {}
        text = blob.get("text")
        # a text of another length is not the file: GitHub replaced bytes that are not UTF-8
        if text is not None and (blob["isTruncated"] or len(text.encode("utf-8", "replace")) != blob["byteSize"]):
            text = None
        return Remote(repository["id"], target["oid"], text, [p for p in repository["pullRequests"]["nodes"] if p])

    def new_text(self, remote):
        """The file's new text, or Refused."""
        unsafe = Refused(UNSAFE % (sync.CONFIG, self.base))
        try:
            config = json.loads(remote.text) if remote.text is not None else None
        except (ValueError, RecursionError):
            config = None
        if not isinstance(config, dict):
            raise unsafe
        if word(is_off(config)) == self.to:
            raise Refused("it is already %s on %s; run git fetch origin" % (self.to, self.base))
        for pull in remote.pulls:
            if not pull["isCrossRepository"] and pull["headRefName"].startswith("chore/approval-%s-" % self.to):
                raise Refused("pull request #%d already does this: %s" % (pull["number"], pull["url"]))
        text = edited(remote.text, self.to == "on")
        if text is None:
            raise unsafe
        return text

    def write(self, remote, text):
        """The three writes, each only after the one before; the pull request."""
        value = "true" if self.to == "on" else "false"
        title = "Turn the approval of specs %s (%s %s)" % (self.to, KEY, value)
        branch = "chore/approval-%s-%s" % (self.to, time.strftime("%Y%m%d-%H%M%S", time.gmtime(sync.now_seconds())))
        try:
            self.ask(CREATE_REF, {"input": {"repositoryId": remote.repository, "name": "refs/heads/" + branch,
                                            "oid": remote.head}})
        except sync.NoAnswer:
            self.branch = branch  # GitHub may have made it
            raise
        self.branch = branch
        self.ask(CREATE_COMMIT, {"input": {
            "branch": {"repositoryNameWithOwner": "%s/%s" % (self.owner, self.repo), "branchName": branch},
            "expectedHeadOid": remote.head,
            "message": {"headline": title},
            "fileChanges": {"additions": [{"path": sync.CONFIG,
                                           "contents": base64.b64encode(text.encode("utf-8")).decode("ascii")}]}}})
        made = self.ask(CREATE_PULL, {"input": {
            "repositoryId": remote.repository, "baseRefName": self.base, "headRefName": branch, "title": title,
            "body": BODY % (value, sync.CONFIG, EFFECT[self.to])}})
        return made["createPullRequest"]["pullRequest"]

    def run(self):
        remote = self.read()
        return self.write(remote, self.new_text(remote))


def change(to):
    """Open the pull request that turns the approval of specs 'off' or 'on': the line of the result, and whether it is an
    error."""
    work = None
    try:
        config, _, _, _, source = sync.start(create=False)
        if source.why is not None:
            raise Refused("the configuration is not on a base branch: %s" % source.why)
        work = Change(config, source.base, to)
        pull = work.run()
    except Refused as e:
        return "approval: refused: %s" % e, True
    except Exception as e:  # one nobody foresaw too: a branch that GitHub has by now must be named
        known = isinstance(e, (sync.Stop, sync.PartFailed, store.CannotOpen, OSError))
        reason = sync.one_line(str(e) if known else "unexpected %s: %s" % (type(e).__name__, e))
        branch = work.branch if work else None
        return "approval: failed: %s; %s" % (
            reason, "look on GitHub for the branch %s" % branch if branch else "nothing was changed"), True
    return "approval: pull request #%d turns it %s when you merge it: %s; then run git fetch origin" % (
        pull["number"], to, pull["url"]), False
