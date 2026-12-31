# Iteration 156: the check, the warm-up and the tests run through a runner that holds no token

Status: delivered in iteration 156 (#734)

Story #734, epic #733. A new script, `scripts/run.sh`, runs one command line in one checkout through the runner the
configuration names (new keys under `runner`) and returns the command's output and exit code. The first runner, the
local container runner, starts the command in a Docker or Podman container that sees only the checkout, gets no
credential and reaches only the hosts of `runner.hosts`. With a runner configured, `slot.sh` sends the check (full,
affected, quiet, docs pass) and the warm-up through it, `new-worktree.sh` the warm-up, and the role prompts the quick
check, the check without slots and every other test command; without one, every command and every prompt is the one of
today. Changes `scripts/run.sh` (new), `scripts/lib/runner-container.sh` (new), `templates/runner/proxy.Dockerfile`
(new), `scripts/slot.sh`, `scripts/new-worktree.sh`, `scripts/prompt.sh`, nine main templates and two tails of
`templates/prompts/`, `skills/workflow/SKILL.md`, `skills/check/SKILL.md`, `skills/init/SKILL.md`,
`schema/nightmill.schema.json`, `templates/nightmill.example.json`, `README.md`, `CHANGELOG.md` and the tests named under
"Files touched".

## Story trigger and manual check

Story trigger: a new, renamed or removed config key.

- *A change to the status flow or who sets a status*: no.
- *A new, renamed or removed config key*: yes, four new keys, `runner.kind`, `runner.tool`, `runner.image` and
  `runner.hosts` (decision 1). Nothing is renamed or removed. The previous version ignores them (its validator warns
  about the unknown key `runner`, and fails only under `--strict`), so it runs every command on the host: see "Risks".
- *A change to the slot marker format*: no. The markers, the claim and the ledger are as they are.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) applies: three files under `skills`
change (decisions 11 and 12). Nothing under `agents` or `hooks` changes. Its steps are under "Tests".

**Shells.** Bash only (decision record 0004): `run.sh` and its library are bash, run in bash on Linux and macOS and in
Git Bash on Windows, and get their smoke steps in `tests/smoke-run.sh`; `slot.sh` keeps its steps in
`tests/smoke-slot.sh`. Paths handed to a container tool and `MSYS_NO_PATHCONV` can break Git Bash, and the scripts must
hold for bash 3.2, so `gh workflow run ci.yml --ref <branch>` is run by hand before each merge. In Git Bash a slot's
`.git` file names a Windows path (`gitdir: C:/...`) that git in a Linux container cannot resolve; the container never
reads that file, because the runner lays its own `.git` over it (decision 4), so git behaves the same in the container on
all three systems. The one file in another
form, `templates/runner/proxy.Dockerfile`, is a container build file, not a script; rule 4 of
`tests/test-no-powershell.sh` does not count it (no script extension, no `#!` line), and no change to that rule is made.

## Facts this rests on

Read on commit c441496. Each finding still holds.

- `slot.sh --run-check` runs `verification.check` of the base branch's configuration with `bash -c` in the slot, with
  `--affected`, `--quiet` (output to `<root>/.slots/slot-N.check.log`, then `lib/check-quiet.awk`) and `--docs-since`
  (which sets `NIGHTMILL_CHECK_PATHS` to `<root>/.slots/slot-N.docs-paths`, outside the slot). The take's `warmup`
  function and `new-worktree.sh` run each `worktrees.warmup[].command` with `bash -c` in the worktree or its `dir`.
- The quick check is never run by `slot.sh`: the prompts write it `cd {dir} && {check} --quick`, and without slots the
  check `cd {dir} && {check}`, in the six tester templates, `next-implementer`, `fix-fixer`, `fix-fast-lane`,
  `tail-criteria` and `tail-criterion`. The prompt language allows one choice per line and no choice inside a choice.
  `tests/test-prompts-today.sh` holds the prompts of today byte for byte.
- The skills run the check outside a slot themselves: `/nightmill:check` at the repository root, `/next`, `/fix` and the
  resume rows without slots, as `<verification.check>` (or with ` --affected`).
- `tests/check.sh` writes its time record to `<git common dir>/nightmill-check.tsv` (through a temporary file in that
  folder and `mv`), or to the file `NIGHTMILL_CHECK_RECORD` names; `status.sh --budget` reads it for the `Budget`
  question of `/spec` and `/next`. Its affected mode reads `git merge-base origin/<base> HEAD`.
- A slot's `.git` is a file naming `<git common dir>/worktrees/slot-N`, outside the slot. The git common dir holds
  `config` (where a credential helper or a URL with a token can live), `hooks/` (run by later git commands on the host)
  and `nightmill/` (prompts, notes, ledger).
- The run permissions of `/init` grant 17 scripts by name (`D`), so a script outside the list prompts.
- README, "What is enforced": "The check, warm-ups and tests run in a sandbox without the token and with a network
  allowlist | not enforced yet | #169".
- Decision record 0013 names `Runner` among the engine's interfaces, its local implementation "`slot.sh`, `room.sh`,
  `git -C <slot>`; the runner of #734 once built". This spec builds that runner's command part and nothing of the engine.

## Decisions

1. **The keys.** A new object `runner`, read from the base branch's configuration (`lib/baseconfig.sh`), like every key
   the scripts read:
   - `runner.kind`, string, enum `none`, `container`, default `none`: which runner runs the commands. `none` is no runner.
   - `runner.tool`, string, enum `docker`, `podman`, default `docker`: the container tool of the `container` runner.
   - `runner.image`, string, default `""`: the image the command runs in; it must hold `bash` and every tool the check
     and the warm-up need. Empty with `kind` `container` is a runner that cannot start (decision 8).
   - `runner.hosts`, array of strings, default `[]`: the hosts the command may reach. Each entry is a host name of at
     least two labels (`registry.npmjs.org`) or one with a leading `*.`, which means every name below it and not the
     name itself; schema pattern
     `^(\*\.)?[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$`. Empty: no
     network at all.

   No key names a slot, a skill or Claude Code. `/init` proposes none of them (Not done).

2. **The interface.** `scripts/run.sh --dir <checkout> [--cd <relative dir>]
   [--in <NAME>=<file>]... [--out <NAME>=<file>]... -- <word>...`. The words after `--`, joined with single spaces, are
   the command line, run with `bash -c` in `<checkout>`, or in `<checkout>/<relative dir>` with `--cd`. `<checkout>` must be
   an absolute path (starting with `/`; in Git Bash also `C:/` or `C:\`); a relative one is a usage error (below). An
   absolute path that is missing or not inside a git checkout is a runner that cannot start, for every kind (decision
   8). Every `NAME` must match `^NIGHTMILL_[A-Z0-9_]+$`, so no credential's name
   passes. `--in` hands the command the content of one file: the variable
   `NAME` names a file holding a copy of it, which the command may read; a change to the copy does not reach `<file>`.
   `--out` lets the command write one file: the variable `NAME` names a file that starts as a copy of `<file>` (absent
   when `<file>` does not exist), and when the command leaves a file there, the runner copies it to a temporary file in
   `<file>`'s folder after the run and moves it over `<file>`. Neither option gives the command a path of the host:
   with the `none` runner `NAME` is `<file>` itself (the command already runs on the host), with the `container` runner
   a path inside the container (decision 4). Anything else, and no word after `--`, is a usage error: the usage line on
   standard error, exit 2, nothing started. The command's standard output goes to standard output and its standard
   error to standard error, unchanged and unmixed. `run.sh` adds no line of its own to a run that started, except, when
   an `--out` copy fails, `runner: <NAME> could not be copied back (<the first line of the message>)` on standard error,
   which changes no exit code. Its exit code is the command's. `run.sh -h` prints the usage line. Slot numbers, issues
   and skills do not appear: the caller hands in a folder and a command line.

3. **The runners.** `run.sh` reads `runner.kind` from the base-branch configuration of the repository `<checkout>`
   belongs to. `none`: it runs `bash -c` in the folder with its own environment, which is what the callers do today.
   `container`: it runs the command through `scripts/lib/runner-container.sh` (decisions 4 to 7). A kind this version
   does not know cannot start (decision 8). A second runner is one more value of `runner.kind` and one more file
   `scripts/lib/runner-<kind>.sh` that keeps the contract of decision 13.

4. **What the container sees.** The checkout is the only host folder the container sees. The checkout means its
   working tree and its own git data: the commits reachable from its `HEAD`, its branches, its remote-tracking branches
   and its tags, its index and its `HEAD`. The container runner creates one container from `runner.image` with:
   - the checkout mounted read-write at its own absolute path (in Git Bash its bash path, `/c/...`), as the working
     directory;
   - when the checkout's `.git` is a file (a slot or any linked worktree): over it, read-only, a one-line file the runner
     writes, `gitdir: /nightmill-run/git`, so git in the container never reads the host's file and its path (a host
     path outside the checkout, in Git Bash a Windows path `C:/...` that a Linux git reads as a relative path);
   - when the checkout's `.git` is a folder (a main checkout): over it a tmpfs (mode 1777), so neither the host's
     configuration nor its hooks reach the container; the prelude of decision 6 fills it from `/nightmill-run/git`;
   - `/tmp` as a tmpfs (mode 1777), `HOME=/tmp/home`;
   - nothing else from the host: no git common dir, no home folder, no `gh` configuration, no SSH or Docker socket, and
     no host path for an `--in` or `--out` file.

   **The copy.** Before the container starts, the runner fills a temporary folder `<T>` on the host and copies it into
   the container with `<tool> cp -a <T>/. <container>:/nightmill-run` (decision 6). It is a copy into the container's own
   file system, not a mount, and is gone when the container is removed. `<T>` holds:
   - `git/`: the checkout's git data, made by `git -C <checkout> bundle create <T>/repo.bundle HEAD --branches --remotes
     --tags`, `git init -q --bare [--object-format=<the host's extensions.objectFormat>] <T>/git`,
     `git -C <T>/git fetch -q <T>/repo.bundle '+refs/*:refs/*'` (the bundle is then deleted); its `HEAD` written as the
     checkout's (`ref: refs/heads/<branch>`, or the commit when detached); its `index` a copy of the checkout's
     (`git -C <checkout> rev-parse --path-format=absolute --git-path index`) when it exists;
   - `git/config`, written by the runner, replacing the one `git init` made: `core.repositoryformatversion` as on the
     host, `core.bare false`, `core.worktree <the checkout's path in the container>`; the effective value on the host
     (`git -C <checkout> config --get`, every scope) of each of `core.autocrlf`, `core.eol`, `core.safecrlf`,
     `core.filemode`, `core.symlinks`, `core.ignorecase` and `core.precomposeunicode` that is set, so a working tree
     written by Git for Windows (whose system configuration sets `core.autocrlf true`) reads the same in the container;
     the repository's `extensions` except `worktreeConfig`; and for each remote its `url` with any `user[:password]@`
     removed and its `fetch` lines. No other key: no `credential`, `http`, `url.*.insteadOf`, `include`,
     `core.hooksPath`, `core.fsmonitor`, `core.sshCommand` or `core.askPass`;
   - `in/<NAME>`: a copy of each `--in` file; `out/<NAME>`: a copy of each `--out` file that exists, and the folder
     `out/` with mode 1777. The variable `NAME` is `/nightmill-run/in/<NAME>` or `/nightmill-run/out/<NAME>`.

   The container's git data is writable and is discarded with it: a ref, a hook or a configuration a command writes
   there never reaches the host. A checkout's own history is the only git data the copy carries; a test that makes its
   own repository elsewhere (under `/tmp`) is not affected, because no `GIT_DIR` or `GIT_WORK_TREE` is set.

   The environment is only: `HOME`, `GIT_CONFIG_COUNT=1`, `GIT_CONFIG_KEY_0=safe.directory`, `GIT_CONFIG_VALUE_0=*` (the
   mounted checkout's owner differs from the container's user on macOS and Windows), `LANG`, `LC_ALL`, `TZ` and `TERM`
   when they are set on the host, the `--in` and `--out` variables, and the proxy variables of decision 5.
   `PATH` is the image's. Every other variable of the host, `GH_TOKEN`, `GITHUB_TOKEN`, `GH_CONFIG_DIR`,
   `SSH_AUTH_SOCK`, `ANTHROPIC_API_KEY` among them, is absent because only those named are passed (the tool's own `--env NAME=value` on
   its command line, never `--env-file` and never a bare `--env NAME`).

   Further flags: `--cap-drop ALL`, `--security-opt no-new-privileges`, `--init`, the labels of decision 7. On Linux and
   macOS with `docker`, `--user <id -u>:<id -g>`; with `podman`, `--userns keep-id`; in Git Bash neither (the tool's VM
   maps the owner). In Git Bash (`uname -s` starts with `MINGW` or `MSYS`) every tool call runs with
   `MSYS_NO_PATHCONV=1`, a mount's or a copy's host side is `cygpath -w <path>` and every path inside the container,
   the checkout's included, is the bash path (`/c/...`).

5. **The hosts.** With `runner.hosts` empty the container gets `--network none`. Otherwise the runner makes an internal
   network (`<tool> network create --internal`, no route out) and starts a proxy container on that network and on the
   tool's default network; the command's container joins only the internal one and gets `HTTP_PROXY`, `HTTPS_PROXY`,
   `http_proxy` and `https_proxy` set to `http://<proxy name>:8888`, and `NO_PROXY` and `no_proxy` set to
   `localhost,127.0.0.1`. The proxy is tinyproxy with `FilterDefaultDeny Yes`, `FilterExtended Yes`, `FilterURLs No`,
   `ConnectPort 443`, and a filter file with one line per entry: `^<name>$` for a name, `\.<name>$` for `*.<name>`, each
   `.` of the name written `\.`. So a listed host is reached over HTTP on any port and over HTTPS (CONNECT) on 443; every
   other host, every other protocol (SSH, raw TCP, DNS to the outside) is refused. The proxy image is
   `nightmill-proxy:<the plugin's version>`, built from `templates/runner/proxy.Dockerfile` (`FROM alpine:3.20.3`,
   `RUN apk add --no-cache tinyproxy`, tinyproxy in the foreground) the first time it is missing; its configuration and
   filter files are written to a temporary folder and mounted read-only. The proxy gets no mount of the checkout and no
   variable of the host.

6. **The run.** In this order: the checks of decision 8; the leftovers of decision 7 removed; the image present (pulled
   by the tool when missing); `<T>` filled (decision 4); with hosts, the proxy image present, the network and the proxy
   started; `<tool> create`, its command `bash -c '<prelude>' nightmill-run <dir in the container> <command line>`;
   `<tool> cp -a <T>/. <container>:/nightmill-run`; `<tool> start --attach` (no terminal, so the two streams stay apart);
   the exit code read with `<tool> inspect --format '{{.State.ExitCode}}'`; each `--out` file the command left copied
   out with `<tool> cp <container>:/nightmill-run/out/<NAME> <temporary file>` and moved over its `<file>`. The prelude
   is a fixed text of `runner-container.sh`: in a main checkout it runs `cp -a /nightmill-run/git/. <checkout>/.git/`,
   and when that fails it prints `runner: cannot start: the git data could not be placed (<first line>)` on standard
   error and exits 125; then it runs `cd "$1" && exec bash -c "$2"`. Every failure up to and including a container that
   did not start (`.State.StartedAt` is the zero time) is a runner that cannot start; once the command started, its exit
   code is the command's, whatever it is. At the end, on success, failure, `INT` or `TERM`, the container, the proxy and the network are
   removed (`rm -f`, `network rm`) and the temporary folder deleted; `INT` gives exit 130 and `TERM` 143, after
   `<tool> kill` of a running container. A run has no time limit of its own, as the check has none today.

7. **Leftovers.** Every container and network the runner makes carries the labels `nightmill.runner=1` and
   `nightmill.pid=<the pid of run.sh>`, and a name `nightmill-run-<pid>-<4 random hex digits>` (the proxy
   `nightmill-proxy-<pid>-<same digits>`). Before it creates anything, the runner removes every container and network
   with `nightmill.runner=1` whose `nightmill.pid` is not a live process (`kill -0`), as a killed run leaves them. A
   removal that fails is ignored.

8. **A runner that cannot start.** It prints exactly one line on standard error, starts no command, and exits 125:
   `runner: cannot start: <reason>`, with `<reason>` one of
   - `runner.kind <value> is not a runner this version knows`
   - `runner.tool <tool> is not installed` (not found on `PATH`)
   - `<tool> does not answer (<the first line of its message>)` (`<tool> version` fails)
   - `runner.image is not set`
   - `runner.hosts entry <entry> is not a host name` (the pattern of decision 1, checked again at run time)
   - `<checkout> is not a checkout` (the absolute folder is missing, or `git -C <checkout> rev-parse --show-toplevel`
     fails; a relative `--dir` never gets here, it is the usage error of decision 2 with exit 2)
   - `the git data could not be copied (<first line>)` (a step of `<T>` on the host fails, or `<tool> cp` into the
     container fails)
   - `the git data could not be placed (<first line>)` (the prelude, from inside the container)
   - `the image <image> could not be pulled (<first line>)`
   - `the proxy image could not be built (<first line>)`
   - `the network could not be made (<first line>)`
   - `the container could not be created or started (<first line>)` (a mount the tool refuses, an image without
     `bash`).

   A command that itself exits 125 prints no such line; the callers tell the two apart by the line, never by the code
   alone. `run.sh` checks the checkout before it reads `runner.kind`, because it reads the configuration from the
   checkout's repository; so `<checkout> is not a checkout` applies to every kind, `none` and an unknown kind included,
   with the same line and exit 125. With `runner.kind` `none` no other reason applies.

9. **`slot.sh`.** It reads `runner.kind` once with the configuration. With `none` every path is the one of today, byte
   for byte, and `run.sh` is not called. With `container`:
   - `--run-check` (with `--affected`, `--quiet` and `--docs-since` as today) runs
     `bash "<scripts>/run.sh" --dir <slot> -- <the check command>` where it ran `bash -c "<the check command>"`; the
     refresher, the quiet file and its awk, and the exit code are as today. The docs pass adds
     `--in NIGHTMILL_CHECK_PATHS=<root>/.slots/slot-N.docs-paths`.
   - The time record: every run adds `--out NIGHTMILL_CHECK_RECORD=<git common dir>/nightmill-check.tsv`, so the check
     in the container reads the record and appends to its copy, and `run.sh` moves the result over the host's file
     after the run (decision 2). A copy that fails prints the `run.sh` line of decision 2 and changes no exit code.
   - With `--quiet`, when the run exits 125 and the first line of the quiet file starts with `runner: cannot start:`,
     only that line is printed, not the awk's lines.
   - The take's warm-up runs each command as `bash "<scripts>/run.sh" --dir <slot> [--cd <dir>] -- <command>`. The
     lockfile hash and the stamp stay on the host. A failure is a failed warm-up as today: the runner's line (when it
     could not start), then `warm-up <i> failed (exit <c>)`, and the take puts the slot back.

10. **`new-worktree.sh`** runs each warm-up command through `run.sh` in the same way with `runner.kind` `container`, and
    as today with `none`.

11. **The prompts.** `prompt.sh` reads three new facts itself (an entry for one on standard input exits 4, as for every
    fact):
    - `check-here`: with `none`, `cd <dir> && <check>`; with `container`, `bash "<root>/scripts/run.sh" --dir <dir> -- <check>`;
    - `quick-check`: the same with ` --quick` appended;
    - `runner`: with `none`, `none`; with `container`, `bash "<root>/scripts/run.sh" --dir <dir> --`.

    In the six tester templates, `next-implementer`, `fix-fixer` and `fix-fast-lane`, the text `cd {dir} && {check} --quick`
    becomes `{quick-check}`; in those templates and in `tail-criteria` and `tail-criterion` the `slot:none` alternative
    `cd {dir} && {check}` becomes `{check-here}`. Those nine main templates get, as the last item of the project's testing
    rules (or, where a template has no such list, directly after its quick check sentence), two lines:

    ```
    {?runner}- every other command that runs the project's code or tests (one test, a script, a build): `{runner} <the command>`; never run one directly
    {?runner}- when a command run through the runner, the check and the quick check included, prints a line that starts with `runner: cannot start:`: stop; do not run it again, change nothing for it, commit nothing, and end with `Result: failed` and that line under Left
    ```

    With `none` the two lines are dropped and the other two facts equal the text they replace, so every prompt is byte for byte
    the one of today. With slots the check itself stays `slot.sh --run-check`, which sends it through the runner
    (decision 9).

12. **The skills.** `skills/workflow/SKILL.md`, where it defines the check, the quick check and the affected check, gets
    one sentence: with `runner.kind` `container` in the configuration, every run of the check, the quick check or the
    affected check that is not `slot.sh --run-check`, and every other command of a session that runs the project's code
    or tests, is written `bash "${CLAUDE_PLUGIN_ROOT}/scripts/run.sh" --dir <the absolute path of the checkout> -- <the command>`.
    A second sentence there says how a step stops on the runner's line: when a check or command the session runs itself
    (at the root, or `/next`, `/fix` and their resume rows without slots) prints a line that starts with
    `runner: cannot start:`, the step is not attempted again, nothing is changed, and the skill stops with that line, as
    for a check that could not run; when a role's result (tester, implementer, fixer, fast lane) holds such a line, the
    session reads it as that role's `Result: failed`, whatever its `Result:` says: no pull request is opened, the role's
    failed line of today is printed with that `Left` (`next.implementer-failed`, `fix.fixer-failed` and the tester's
    failed launch), the status stays In progress, the slot stays taken, and no other agent is started on the issue in
    this run. These two sentences cover `/nightmill:check` at the root and the steps of `/next`, `/fix` and their resume
    rows, with and without slots, so those files do not change. `skills/check/SKILL.md` names the form for its quick check in a slot and at the root, and
    adds to its environmental failures: a line that starts with `runner: cannot start:` is an environmental failure; the
    check is not attempted again, nothing is changed, and the skill stops and reports that line, as for a check that
    could not run. `skills/init/SKILL.md` adds `run` to the scripts of `D` (18 rules; the count `38 + 20 × worktrees.slots`,
    78 for 2 slots, 118 for 4; "the eighteen scripts"), so a run through the runner does not prompt.

13. **The contract of a runner**, in the README section "The runner" under "What a second runner has to implement":
    - *In:* an absolute checkout path, a relative folder in it, a command line, the hosts of `runner.hosts`, and the contents of files to read (`--in`) and to write back (`--out`), by the arguments
      of decision 2.
    - *Out:* the command's standard output and standard error, apart and unchanged, its exit code, and each `--out`
      file the command left.
    - *Must:* run the command line with `bash -c` in that folder; give it no credential of the machine or of the login
      (no token, no `gh` or git credential, no SSH agent) and no file but the checkout: its working tree and a
      throwaway copy of its own git data with the configuration reduced as in decision 4, never the host's git
      directory or `.git` file; hand `--in` and `--out` contents in as copies, never as host paths; let it reach only
      the listed hosts, and nothing with none listed; leave nothing running after it ends.
    - *When it cannot:* one line `runner: cannot start: <reason>` on standard error, no command started, exit 125.
    - *How it is chosen:* a value of `runner.kind` and a file `scripts/lib/runner-<kind>.sh`. A runner on another machine
      may copy the checkout there and back instead of mounting it.

14. **`room.sh` does not change.** The container's processes run under the container tool, whose processes and VM the
    machine's load and free memory already count, so the room check measures them as it measures a check on the host
    today. No container is a stray process of `strays.sh`; decision 7 removes the leftovers.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | One command runs a given command in a given checkout through the runner the configuration names, and returns its exit code and its output | Decisions 1, 2, 3, 6 |
| 2 | The local container runner gives that command no GitHub token, no `gh` configuration and no file outside the checkout | Decisions 2 (`--in`, `--out` as copies), 4, 6, 9 |
| 3 | The command reaches only the hosts the configuration lists | Decisions 1 and 5 |
| 4 | The full, the affected and the quick check, the warm-up and the test commands of the roles go through it when a runner is configured | Decisions 9, 10, 11, 12 |
| 5 | Without a configured runner every command runs as it does today | Decisions 3, 9, 10, 11 (`none` paths) |
| 6 | A runner that cannot start says so in one line, and the step stops as for a check that could not run | Decisions 8, 9, 11 (the roles' stop line), 12 (the sessions' stop) |
| 7 | The README says what a second runner has to implement | Decision 13 |

## Tests

A fake container tool, `tests/fixtures/runner/docker` (bash; also linked as `podman`), put first on `PATH`: it appends its
arguments, one per line, to a log, answers `version`, `image inspect`, `network`, `inspect` and `rm` as the real tool
would, keeps what `cp` copies into a container in a folder of its state that stands for `/nightmill-run` (and copies
out of it), and for `start --attach` runs the created command with `env -i` and only the `--env` entries (a value
starting with `/nightmill-run` pointed at that folder), in its working directory, so output and exit code pass through. A variable makes a chosen subcommand fail with a chosen message.

- Criterion 1 (`tests/smoke-run.sh`):
  - *none*: `run.sh --dir <repo> -- 'echo out; echo err >&2; exit 7'` prints `out` on standard output, `err` on standard
    error, exits 7, and the fake's log is empty; `--cd sub` runs in `<repo>/sub`.
  - *container*: the same call through the fake gives the same streams and exit 7; the log shows `create`, then
    `start --attach`, then `inspect`, then the removals, and the image of `runner.image`.
  - *usage*: no `--`, a relative `--dir`, `--in GH_TOKEN=<file>`, `--in lower=<file>` and
    `--env NIGHTMILL_X=1` (no such option) each exit 2 with the usage line, and the
    log is empty.
  - *base branch*: `runner.kind` `container` committed on a branch but `none` on the base: the run does not call the
    fake.
- Criterion 2 (`tests/smoke-run.sh`, with `GH_TOKEN`, `GITHUB_TOKEN`, `GH_CONFIG_DIR`, `SSH_AUTH_SOCK` and a `HOME`
  holding `.config/gh/hosts.yml` set for `run.sh`):
  - the `create` arguments carry no `--env-file`, no bare `--env NAME`, and `--env` only for the names of decision 4;
    none of the four values occurs anywhere in the log; the command prints its environment through the fake, and none
    of them is in it;
  - the mounts are exactly: the checkout read-write, `/tmp`, and, in a linked worktree, the one-line file over `.git`
    holding `gitdir: /nightmill-run/git`, in a main checkout the tmpfs over `.git`; no mount's source is the git common
    dir, the host's `HOME` or an `--in` or `--out` file; one `cp -a` copies the staging folder to `/nightmill-run`;
  - the staging folder's `git/config` for a repository whose config has a `credential` section, an `http.extraheader`,
    an `insteadOf`, a `core.hooksPath` and the remote URL `https://user:secret@example.com/r.git` holds `core.bare
    false`, `core.worktree`, the remote `https://example.com/r.git` and its `fetch`, and none of `secret`,
    `credential`, `extraheader`, `insteadOf` or `hooksPath`; with `GIT_CONFIG_GLOBAL` naming a file that sets
    `core.autocrlf true`, the config holds `autocrlf = true`; its `HEAD` names the checkout's branch, its `index`
    equals the checkout's;
  - with a fake `uname` printing `MINGW64_NT-10.0` and a fake `cygpath` first on `PATH`, every mount's and copy's host
    side is the `cygpath -w` form, every path inside the container the bash form, and each tool call has
    `MSYS_NO_PATHCONV=1`;
  - `--in NIGHTMILL_X=<file>` gives the command `NIGHTMILL_X=/nightmill-run/in/NIGHTMILL_X` and a copy in the staging
    folder; `--out NIGHTMILL_Y=<file>`: what the command writes there replaces `<file>` after the run, and a failing
    copy out prints the one line of decision 2 and keeps the exit code; with the `none` runner the variables are the
    host paths;
  - `--cap-drop ALL`, `--security-opt no-new-privileges` and the labels of decision 7 are present.
  - `tests/smoke-runner-container.sh` (a step of `tests/check.sh` that is listed as skipped where `docker version` fails,
    marked slow; CI runs it on Ubuntu): with a real tool and `alpine:3.20.3` plus `git` as the image, in a linked worktree
    of a test repository whose config holds a credential helper, a command that prints `env`, reads
    `$HOME/.config/gh/hosts.yml`, the host's real path of that file, the git common dir's `config` and a file the test
    made outside the checkout: no token in the output, each read fails; `git log -1`, `git status --porcelain` and
    `git merge-base origin/main HEAD` print what they print on the host; `git config --get credential.helper` prints
    nothing; a commit and a hook written in the container are not in the host's repository afterwards; a file written
    in the checkout is there afterwards, owned by the user; the same in a main checkout. The worktree's `.git` file is
    never read in the container, which is the path Git Bash takes.
- Criterion 3:
  - `tests/smoke-run.sh`: hosts `[]` give `--network none` and no proxy; hosts `["a.example.com", "*.b.example.com"]`
    give a `network create --internal`, a proxy container, a filter file of exactly `^a\.example\.com$` and
    `\.b\.example\.com$`, and `HTTPS_PROXY` in the command's environment; the entry `a b` stops with the line of
    decision 8.
  - `tests/smoke-validate.sh`: the example with the keys is clean under `--strict`; `runner.kind` `vm`, `runner.tool`
    `lxc` and the host `-x.com` are errors.
  - `tests/smoke-runner-container.sh`: with hosts `[]`, `wget -T 5 http://example.com` fails; with hosts
    `["a.example.com"]`, a request for `example.com` through the proxy is refused (tinyproxy's 403) and a connection to
    `1.1.1.1:53` fails.
- Criterion 4:
  - `tests/smoke-slot.sh`, with `runner.kind` `container` and the fake: `--run-check`, `--affected`, `--quiet` and
    `--docs-since` each call the fake once with the check command; the docs pass adds `--in NIGHTMILL_CHECK_PATHS=...`;
    a take runs each warm-up command through the fake, with `--cd` for a `dir`; the time record the command writes to
    `$NIGHTMILL_CHECK_RECORD` replaces `nightmill-check.tsv` in the git common dir.
  - `tests/smoke-new-worktree.sh`: the warm-up goes through the fake.
  - `tests/smoke-prompt.sh`: with `container`, every template of decision 11 renders `{quick-check}`, `{check-here}` and
    the `runner` line in the `run.sh` form; an entry for any of the three facts exits 4.
  - `tests/lint.sh`: the workflow skill holds the sentence of decision 12 with `scripts/run.sh`; the init section finds
    `run` among the `D` scripts and the counts 18, 78 and 118.
- Criterion 5:
  - `tests/test-prompts-today.sh`: the cases of `tests/fixtures/prompts/` get `value runner none` and the two other facts
    in today's form, and their `.want` files stay as they are.
  - `tests/smoke-slot.sh` and `tests/smoke-new-worktree.sh` run their existing steps with the fake first on `PATH` and
    `runner.kind` absent, then `none`: every step passes unchanged and the fake's log stays empty.
- Criterion 6:
  - `tests/smoke-run.sh`: each reason of decision 8 that the fake can bring about (the tool missing from `PATH`, `version`
    failing, no image, a failed pull, a failed build, a failed network, a failed create) prints exactly one line on
    standard error, nothing on standard output, exits 125, starts no command, and leaves no container in the fake's
    state; a command that exits 125 itself prints no `runner:` line. A `--dir` that is absolute but missing, and one
    that is a folder outside any git repository, each print `runner: cannot start: <dir> is not a checkout`, exit 125
    and start nothing (no configuration is read, so the kind does not matter; the fake's log stays empty), while a relative
    `--dir` stays the usage error with exit 2 (criterion 1).
  - `tests/smoke-slot.sh`: with the tool missing, `--run-check --quiet` prints the one line and exits 125; a take with a
    warm-up prints the line, `warm-up 1 failed (exit 125)`, and the slot is free again.
  - `tests/smoke-prompt.sh`: with `container`, each of the nine main templates of decision 11 renders the stop line
    (`runner: cannot start:`, `Result: failed`); with `none` no rendered prompt holds `runner: cannot start:`.
  - `tests/lint.sh`: `skills/check/SKILL.md` holds `runner: cannot start:` as an environmental failure;
    `skills/workflow/SKILL.md` holds the second sentence of decision 12, with `runner: cannot start:` and `Result: failed`.
  - The manual check, steps 3 and 4: the stop of `/nightmill:check` at the root and of `/next` with a role in a slot.
- Criterion 7: `tests/lint.sh` finds in the README the section "The runner", its part "What a second runner has to
  implement" naming `runner: cannot start:` and exit 125, the row `runner` of the configuration table, and the new text of the row of
  "What is enforced" that "Files touched" gives, with #734. The manual check, step 6, reads the part against decision 13.

**The manual check**, in a scratch project on a machine with Docker, with `claude --plugin-dir <this checkout>`:

1. Add a test that prints `env` and runs `cat ~/.config/gh/hosts.yml; gh auth status`. With `runner.kind` `none`, run
   `/nightmill:check`: the output shows the token or the `gh` login.
2. Set `runner.kind` `container`, an image with `bash` and the project's tools, and merge it to the base branch. Run
   `/nightmill:check`, then `/next` on a story in a slot: the same test shows no token, no `gh` configuration, and `gh`
   fails or is missing. Add a host to `runner.hosts`, and a test that fetches it and one that fetches another host: the
   first passes, the second is refused.
3. Stop the Docker daemon and run `/nightmill:check`: one `runner: cannot start:` line, no fix attempt, and the skill
   stops and reports it.
4. With the daemon still stopped, run `/next` on an Approved story with slots: the tester's check (or, when it got
   past, the implementer's) prints the runner's line; the role ends with `Result: failed` and that line under Left, and
   the session opens no pull request, prints the role's failed line with that line, leaves the status at In progress
   and starts no other agent on the story.
5. Read the tester's and the implementer's prompt files: the quick check and the test command line name `run.sh`, and
   the stop line of decision 11 is there.
6. Read the README section "The runner" and its part "What a second runner has to implement" as someone who would
   write a second runner: it names every point of decision 13 (in, out, must, when it cannot, how it is chosen), and
   nothing in it needs a slot, a skill or Claude Code.

## Files touched

- `scripts/run.sh` (new): the interface of decision 2, the dispatch of decision 3, the `none` runner, decision 8's
  checks that do not depend on the runner.
- `scripts/lib/runner-container.sh` (new): decisions 4 to 8 for `docker` and `podman`.
- `templates/runner/proxy.Dockerfile` (new): the proxy image of decision 5.
- `scripts/slot.sh`: decision 9; its header documents it.
- `scripts/new-worktree.sh`: decision 10.
- `scripts/prompt.sh`: the facts of decision 11; its header names them.
- `templates/prompts/`: `next-tester.md`, `next-tester-dispute.md`, `next-tester-findings.md`, `fix-tester.md`,
  `fix-tester-dispute.md`, `fix-tester-findings.md`, `next-implementer.md`, `fix-fixer.md`, `fix-fast-lane.md`,
  `tail-criteria.md`, `tail-criterion.md` (decision 11).
- `skills/workflow/SKILL.md`, `skills/check/SKILL.md`, `skills/init/SKILL.md`: decision 12.
- `schema/nightmill.schema.json`: the object `runner` and its four keys with descriptions and defaults (decision 1).
- `templates/nightmill.example.json`: `"runner": { "kind": "none", "tool": "docker", "image": "", "hosts": [] }`.
- `README.md`: a row `runner` in the configuration table; a section "The runner" (what it is, the keys, what the
  container sees and reaches, what a machine without the tool does: with `none` nothing is needed, with `container` the
  check stops with the runner's line) with the part "What a second runner has to implement" (decision 13); the row of
  "What is enforced" becomes "enforced by `scripts/run.sh` when `runner.kind` is `container`: the check, the affected,
  quiet and docs check and the warm-up through `slot.sh`; the quick check and the roles' other test commands only by the
  prompts' and the skills' text; no mechanism stops a command run directly" with #734 beside #169; the run permissions
  text names 18 scripts.
- `tests/smoke-run.sh` (new), `tests/smoke-runner-container.sh` (new), `tests/fixtures/runner/docker` and `podman`
  (new), `tests/smoke-slot.sh`, `tests/smoke-new-worktree.sh`, `tests/smoke-prompt.sh`, `tests/test-prompts-today.sh` and
  its fixtures' value files, `tests/smoke-validate.sh`, `tests/lint.sh` (and any test that pins the 17 script rules or
  their count), `tests/check.sh` (the two new steps, the container step slow and skipped without a working tool).
- `CHANGELOG.md`, under `Unreleased`:

  `- Iteration 156 (#734): with runner.kind container (new keys runner.kind, runner.tool, runner.image, runner.hosts), the check, the warm-up and the roles' test commands run through scripts/run.sh in a Docker or Podman container that sees only the checkout (with a throwaway copy of its git data), gets no token, no gh configuration and no other variable of the machine, and reaches only the hosts of runner.hosts through a filtering proxy; a runner that cannot start prints one runner: cannot start: line and the step stops. Without a runner every command and prompt is unchanged. The README says what a second runner has to implement.`

## Pull requests

1. `scripts/run.sh`, the container runner, the proxy image, the keys, the README section and its contract (criteria 1, 2, 3, 7)
2. `slot.sh`, `new-worktree.sh`, the prompts, the skills and `/init` send the commands through it; closes the issue (criteria 4, 5, 6)

## Risks

- *An older plugin version ignores the keys* and runs every command on the host without saying so. Limited by the
  validator's warning about `runner` and by projects pinning by version; the README section says the keys need this
  version.
- *A role runs a test directly* instead of through `run.sh`. The prompts and the skills say not to, but no guard
  refuses it, and the README row says so. Left for a later story.
- *The checkout is writable.* A command can leave a file that a later command on the host runs, for example a script
  that a session runs. The git data in the container is a copy, so no hook, ref or configuration can be planted in the
  host's repository; the rest is the code review's and the check's.
- *The copy of the git data costs time*: each run bundles and copies the checkout's whole history (a few seconds for a
  repository of nightmill's size, more for a large one). A shallower copy would break `git merge-base` in the
  affected check.
- *A daemon that hangs* hangs the check, as a hanging check does today; `INT` and `TERM` remove what was made.
- *First runs are slower*: a pull of the image and a build of the proxy image (once per plugin version); each run with
  hosts starts a proxy and a network (a few seconds). The check's budget may need to grow for a project that turns the
  runner on.
- *macOS and Windows* need the tool's file sharing to cover the checkout; a refused mount is a runner that cannot start,
  with the tool's own first line.
- *The real-container smoke step* adds CI time on Ubuntu while the check is over its budget; it is marked slow and
  skipped where no tool runs.

## Size estimate

L: about 1265 changed lines: 140 in `scripts/run.sh`, 320 in `scripts/lib/runner-container.sh`, 6 in the Dockerfile, 55
in `scripts/slot.sh`, 15 in `scripts/new-worktree.sh`, 25 in `scripts/prompt.sh`, 35 in the templates, 25 in the three
skills, 25 in the schema and the example, 90 in the README, 340 in `tests/smoke-run.sh` and the fake, 100 in
`tests/smoke-runner-container.sh`, and about 110 in the other tests.

## Not done

- A runner on another machine, and running a role's model call in the runner (#554): the contract of decision 13 is
  written so they can follow.
- The settings `/init` proposes (#169), and an `/init` question for the runner keys; a project sets them by hand.
- A guard rule that refuses a test command run outside the runner.
- Commands that are not the check, the warm-up or a role's test command: `git`, `gh` and nightmill's own scripts run on
  the host as today.
- A time limit for a run, a memory or CPU limit for the container, and a cache shared between runs (`HOME` is empty at
  each run).
- An image built by nightmill for the project: `runner.image` is the project's choice.
- Any change to `room.sh` or `strays.sh` (decision 14).

## Left

- The issue names the test commands of the roles; this spec sends them through the runner by the prompts' and the
  skills' text, not by a mechanism (Risks). Whether a guard rule should enforce it is for the maintainer.
- The container tool (Docker or Podman, Docker the default), the proxy (tinyproxy in an image built from Alpine) and that
  a machine without the tool stops the step rather than falling back to the host are this spec's choices (decisions 1, 5
  and 8); the issue left them to the spec.
