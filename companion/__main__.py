"""companion/__main__.py - the optional companion of nightmill (decision record 0011, iteration 140, #520).

  python3 "<plugin>/companion" sync      copy the board's items, the slots' record and the slot markers into the
                                         project's local database, once
  python3 "<plugin>/companion" sync --watch   the same at once and then every companion.syncSeconds seconds, until Ctrl-C
  python3 "<plugin>/companion" queue add <n> | move <n> <p> | remove <n> | list [--porcelain]
                                         change or print the order in which the driver takes the issues (iteration 144)
  python3 "<plugin>/companion" spec-queue add <n> | move <n> <p> | remove <n> | list [--porcelain]
                                         the same for the Ready stories whose spec the driver writes (iteration 146)
  python3 "<plugin>/companion" spec-queue pass <n>   move a story whose spec is approved to the end of the other queue; the
                                         driver calls it (iteration 149)
  python3 "<plugin>/companion" serve     serve a page on 127.0.0.1 and print its address, until Ctrl-C (iteration
                                         145); its buttons change the two queues (iterations 147 and 149) or grant a task that a
                                         limit stopped one more run (iteration 148), and its switch opens a pull request that turns
                                         the approval of specs off or on (iteration 149)
  python3 "<plugin>/companion" -h        print the usage

Run it from any checkout or worktree of the project. The first sync creates the database. No skill, hook or script needs
it. The rules are in docs/specs/iteration-140-local-state-database.md, docs/specs/iteration-144-driver-queue.md,
docs/specs/iteration-145-web-status-page.md, docs/specs/iteration-146-driver-spec-queue.md,
docs/specs/iteration-147-web-queue-ordering.md, docs/specs/iteration-148-one-more-run-grant.md and
docs/specs/iteration-149-two-queues.md.
Exit: 0 every part succeeded, 1 a part failed or a queue was not changed, 2 it could not start, 130 after Ctrl-C.
"""
# This file runs before the version check, so it keeps to syntax every Python 3 reads.
import os
import re
import sys

USAGE = ("usage: companion sync [--watch] | queue add <n> | queue move <n> <p> | queue remove <n> | "
         "queue list [--porcelain] | spec-queue <the same as queue> | spec-queue pass <n> | serve | -h | --help")
NUMBERS = {"add": 1, "move": 2, "remove": 1, "pass": 1}  # how many numbers follow each word of queue and spec-queue


def drop_own_cache():
    """No __pycache__ in the plugin's folder: Python has cached this file before its first line runs."""
    sys.dont_write_bytecode = True
    cached = getattr(__spec__, "cached", None)
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "__pycache__")
    if not cached or os.path.dirname(os.path.abspath(cached)) != folder:
        return
    try:
        os.remove(cached)
        os.rmdir(folder)
    except OSError:  # it was not written, or the folder holds something else
        pass


def is_queue_call(args):
    if len(args) < 2 or args[0] not in ("queue", "spec-queue"):
        return False
    word, rest = args[1], args[2:]
    if word == "pass" and args[0] != "spec-queue":
        return False
    if word == "list":
        return rest in ([], ["--porcelain"])
    return len(rest) == NUMBERS.get(word) and all(re.match(r"[1-9][0-9]{0,8}\Z", n) for n in rest)


def main(args):
    if "-h" in args or "--help" in args:
        print(USAGE)
        return 0
    if args not in (["sync"], ["sync", "--watch"], ["serve"]) and not is_queue_call(args):
        sys.stderr.write(USAGE + "\n")
        return 2
    if sys.version_info[:2] < (3, 9):
        sys.stderr.write("companion: Python 3.9 or later is needed, this is %d.%d\n" % sys.version_info[:2])
        return 2
    try:
        import sqlite3  # noqa: F401
    except ImportError:
        sys.stderr.write("companion: this Python has no sqlite3 module\n")
        return 2
    import queue_command
    import sync
    try:
        if args[0] in ("queue", "spec-queue"):
            return queue_command.main(args[0], args[1:])
        if args[0] == "serve":
            import serve
            return serve.main()
        return sync.main(watching="--watch" in args)
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    drop_own_cache()
    sys.exit(main(sys.argv[1:]))
