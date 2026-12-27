"""companion/__main__.py - the optional companion of nightmill (decision record 0011, iteration 140, #520).

  python3 "<plugin>/companion" sync      copy the board's items, the slots' record and the slot markers into the
                                         project's local database, once
  python3 "<plugin>/companion" sync --watch   the same at once and then every companion.syncSeconds seconds, until Ctrl-C
  python3 "<plugin>/companion" -h        print the usage

Run it from any checkout or worktree of the project. The first sync creates the database. No skill, hook or script needs
it. The rules are in docs/specs/iteration-140-local-state-database.md. Exit: 0 every part succeeded, 1 a part failed,
2 it could not start, 130 after Ctrl-C.
"""
# This file runs before the version check, so it keeps to syntax every Python 3 reads.
import os
import sys

USAGE = "usage: companion sync [--watch] | -h | --help"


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


def main(args):
    if "-h" in args or "--help" in args:
        print(USAGE)
        return 0
    if args not in (["sync"], ["sync", "--watch"]):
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
    import sync
    try:
        return sync.main(watching="--watch" in args)
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    drop_own_cache()
    sys.exit(main(sys.argv[1:]))
