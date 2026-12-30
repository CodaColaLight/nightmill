# 0011: the optional companion in companion/ may use Python 3 and SQLite

Date: 2026-12-27

Status: accepted by the maintainer's approval of the spec of iteration 139 (#519)

Amends: 0004, for the folder companion/ only

Amended by: 0013, for the engine in engine/, which needs Python 3.9 once it is on; the companion stays optional

## Decision

- **The runtime** is Python 3, version 3.9 or later, with its standard library only. The web server is its
  `http.server` module. No package is installed.
- **The database engine** is SQLite, through Python's `sqlite3` module.
- **The folder** is `companion/` at the top of the repository. Python is allowed there and nowhere else.
- The page the companion serves may hold HTML, CSS and JavaScript that run in the browser, with no build step and
  nothing loaded from another host.
- A second language, a package or a second folder takes a new record.

## Why

A page that takes input and a database need a server and an engine, which bash and the POSIX tools do not have. Python
brings both in one install with no packages. SQLite is one local file with no server of its own. Version 3.9 is the
oldest because it is the one found on macOS when this was decided.

`http.server` is not made for production. It is enough here only because the companion serves one person on their own
machine: it listens on the loopback address alone.

Node with its built-in SQLite module was the other choice. It needs a recent Node, and that module is newer and less
settled.

## The plugin never needs it

No skill, hook or script needs the companion, its database or Python to run. A script may use the companion only as an
extra: when the project has none, Python is missing or the call fails, the script does what it does without it, with
the same exit code. The scripts stay bash, and the files they write (`ledger.tsv`, the slot markers) stay the record;
the database is a copy or an addition.

## How it is installed and started

It comes with the plugin, in the plugin's folder; there is no second download. The user adds Python 3.9 or later. Git
for Windows does not bring Python, so on Windows it is an extra install. `/nightmill:init` neither installs nor asks
for it.

The maintainer starts it by hand: `python3 "<plugin>/companion" <command>`, on Windows
`py -3 "<plugin>/companion" <command>` (a folder with a `__main__.py`). The stories that build it name the commands. No
skill, hook or script starts it for the first time. Without Python 3.9 or the `sqlite3` module it ends with one line
that says what is missing.

## A project without it sees no change

The files come with the plugin, so a project has the companion once its maintainer has started it there, which creates
its database (#520 names the path). Without that database no script calls the companion, and the project sees no new
prompt, permission rule, process, file or line of output.

## What of 0004 this changes

0004 chose bash only and turned down a second runtime because every user would have to install it. This record adds a
runtime for those who choose the companion and for nobody else. Every other rule of 0004 stands: all scripts are bash,
and no PowerShell file is added, in `companion/` either.
