# Iteration 158: /init proposes sandbox settings, secret-read deny rules and a narrower token

Status: delivered in iteration 158 (#169)

Story #169, epic #163. `/init` gets two new plan lines and one new report line. **Secret reads** adds four `Read(...)`
deny rules for the `gh` configuration folder and `.env` files to the shared `.claude/settings.json`. **Sandbox** turns on
Claude Code's sandbox in the personal `.claude/settings.local.json`, with a network allowlist of the git host and the
package registries the repository uses, no way out of the sandbox for a command, and `gh`, the git network commands and
nightmill's scripts left outside it. The report's new `Token:` line says which kind of token the login uses, what it
reaches, and which token would reach only this repository and its board. The README's table "What is enforced" gets three
rows saying what these hold and what they do not. Taking the token away from the check is iteration 156's runner (#734)
and is not repeated here. Changes `skills/init/SKILL.md`, `README.md`, `tests/lint.sh` and `CHANGELOG.md`.

## Story trigger and manual check

Story trigger: none.

- *A change to the status flow or who sets a status*: no.
- *A new, renamed or removed config key*: no. The hosts, the excluded commands and the rules are detected or fixed by
  `/init` and written to Claude Code's settings files, not to `.claude/nightmill.json`; the schema, the example and the
  README's configuration table do not change.
- *A change to the slot marker format*: no.

The manual check of `verification.manualCheckPaths` (`skills`, `agents`, `hooks`) applies: `skills/init/SKILL.md`
changes. Nothing under `agents` or `hooks` changes. Its steps are under "Tests".

**Shells.** No script changes: `/init` reads with `gh`, `git` and `command -v` and writes the settings files with its
own tools, as for its other settings lines. No smoke step is added or changed. The new lint section is bash, as
`tests/lint.sh` is.

## Facts this rests on

Read on commit 114d739, with Claude Code 2.1.333 and gh 2.106.0 on Linux. Each finding still holds.

- **The sandbox settings of Claude Code 2.1.333**, read from the descriptions of its settings schema (in its binary; no
  session was run with them):
  - `sandbox.enabled` (default `false`): run Bash commands inside the sandbox. A `true` in project settings
    (`.claude/settings.json`, `.claude/settings.local.json`) applies, unless managed settings or a `--settings` file
    forbid unsandboxed commands.
  - `sandbox.allowUnsandboxedCommands` (default `true`): with `false` the `dangerouslyDisableSandbox` parameter is
    ignored and every command runs sandboxed; a `false` in project settings applies.
  - `sandbox.network.allowedDomains`: the domains sandboxed commands reach without a prompt, `*.example.com` allowed,
    merged with `WebFetch(domain:…)` allow rules and across settings files. `sandbox.network.strictAllowlist` (deny
    instead of prompt) is honoured only from user, managed or `--settings` settings, not from a project's files.
  - `sandbox.filesystem.denyRead` is merged with the paths of `Read(…)` deny rules; `sandbox.filesystem.allowWrite` with
    the paths of `Edit(…)` allow rules.
  - `sandbox.excludedCommands`: command patterns (Bash permission-rule syntax) that run outside the sandbox when every
    part of the call matches; a call with a `cd`, a command substitution or a redirect other than `2>&1` stays
    sandboxed whatever the entries. "A convenience, not a security boundary": excluded commands still go through the
    permission flow.
  - `sandbox.failIfUnavailable` (default `false`): when the sandbox cannot start (missing dependencies, unsupported
    platform) a warning is shown and commands run unsandboxed.
  - On native Windows sandboxed commands are refused until `sandbox.windows.backend` is set, and that key is read only
    from user, managed or `--settings` settings. So a project that turns the sandbox on for a Windows machine stops every
    Bash command there.
  - On Linux the sandbox uses bubblewrap (`bwrap`) and `socat`; Unix sockets cannot be allowed by path there
    (`allowUnixSockets` is macOS only).
  - `sandbox.credentials.envVars` (deny or mask an environment variable) exists; it is not used here (Not done).
- **Headless runs** are started with `--permission-mode manual` (README, Running unattended; `scripts/drive.sh`): a call
  no rule allows is denied, not asked. So a host off the allowlist, which prompts in a session, is denied in such a run.
- **`gh auth status --active`** prints, per host, `Logged in to <host> account <login> (<source>)`, `Token: <prefix>`
  followed by asterisks (gh masks the rest; `--show-token` would print it), and `Token scopes: '<scope>', …` for a
  classic or OAuth token. `<source>` is `keyring`, `GH_TOKEN`, `GITHUB_TOKEN` or the configuration file. Its `--json`
  form has `tokenSource` and `scopes` but not the prefix. On this machine: `gho_`, from the keyring.
- **Where the token is.** With `keyring` the token is not in `~/.config/gh/hosts.yml`, and a sandboxed command on Linux
  cannot open the keyring's socket. With the file source it is in `hosts.yml` (on Windows under
  `%AppData%\GitHub CLI`). With `GH_TOKEN` or `GITHUB_TOKEN` it is in the environment of every command.
- **The skills and the sandbox.** The skills run `gh` for every board, issue and pull request step, `git push` and
  `git fetch` over the network, and nightmill's scripts (`bash "<P>/scripts/<name>.sh" …`), which call `gh` and `git`
  themselves and, through `slot.sh --run-check` and the take, the check and the warm-up. A sandboxed `gh` cannot read
  its token (the rules of this spec deny the file; the keyring's socket is closed). Writes in the slots are allowed to
  sandboxed commands by the Run permissions' rule C (`Edit(//<R>/slot-*/**)`), merged into the sandbox's write paths;
  the git data of a slot lives in the main checkout's `.git`, inside the project folder.
- README, "Token scopes" and "Running as a separate login": a classic token is required for a repository or board
  owned by a user account (a fine-grained token cannot reach a board owned by a user account, nor a repository where
  its login is an outside collaborator); a fine-grained token may be used for an organization's repository and board.
- README, "What is enforced": the row "The check, warm-ups and tests run in a sandbox without the token and with a
  network allowlist" names `scripts/run.sh` with #734 and #169; `tests/lint.sh` pins that row.
- **Not verified** (the issue's agent notes): whether the sandbox settings hold in a headless run and for a subagent's
  Bash call, and whether `sandbox.excludedCommands` still takes a command out of the sandbox when
  `allowUnsandboxedCommands` is `false`. This spec writer could not start a Claude Code session. The manual check
  (steps 5 to 8) records what a run shows.

## Decisions

1. **Two lines, two files.** **Secret reads** goes into the shared `.claude/settings.json`, like **Deny rules**: it only
   takes access away, holds no machine path (`~` is each user's home), and every collaborator's Read tool should be
   kept from the token. **Sandbox** goes into the personal `.claude/settings.local.json`, like **Run permissions**: it
   changes how every Bash command of whoever runs the project works, needs tools on that machine and names the slot
   root's rules, so it is the choice of whoever runs it.

2. **Secret reads: the rules.** Four rules, appended to `permissions.deny` in this order:
   `Read(~/.config/gh/**)`, `Read(~/AppData/Roaming/GitHub CLI/**)`, `Read(**/.env)`, `Read(**/.env.*)`.
   They keep the Read tool, and sandboxed commands where **Sandbox** holds, from the `gh` configuration folder on
   Linux and macOS, the one on Windows, and every `.env` and `.env.<anything>` file in the project. A `Read(…)` deny
   rule is what the criterion's "deny rule" means: Claude Code merges its path into `sandbox.filesystem.denyRead`, so no
   second list is written.
   - **Detect.** A rule is present when it is in `permissions.deny` of `.claude/settings.json` or of
     `.claude/settings.local.json` (string equality). **exists** when all four are present, else **create** (no
     `settings.json`) or **change** (only the missing rules are appended).
   - **Show the exact text** in the plan message with the other settings texts (the whole file when it is missing, else
     the diff), and above it one sentence: these rules keep the Read tool, and commands inside Claude Code's sandbox,
     from the `gh` configuration and `.env` files; a command outside the sandbox still reads them, and a token in
     `GH_TOKEN` or `GITHUB_TOKEN` is not a file.
   - **Apply** with the other settings changes, after **Deny rules** and before **Edit permission**, merging without
     removing or reordering an entry. Read back; a missing rule is **failed**, naming the first one.
   - **Declined.** `settings.json` gets none; the report says
     `Secret reads: declined (the Read tool and every command can read the gh configuration and .env files)`.
   - **Report row**, one of: `added to .claude/settings.json (<k> rules)`, `exists`, `declined (...)`,
     `failed: <reason>`.

3. **Sandbox: when it is offered.** By the platform Claude Code runs on (detected as for `verification.platform`):
   - **macOS** (`darwin`): offered.
   - **Linux** (`linux`, WSL included): offered when `command -v bwrap` and `command -v socat` both succeed. Otherwise
     the line is **by hand**: `install bubblewrap and socat, then run /nightmill:init again`, nothing is written, and
     the report lists it under "Still to do by hand:". The sandbox would otherwise start without them as unsandboxed
     commands with a warning (Facts), which looks like protection and is none.
   - **Windows** (`win32`, Git Bash, MSYS, Cygwin): not offered. The line reads
     `not offered: on native Windows the sandbox refuses every command until sandbox.windows.backend is set in your user settings`;
     it counts as **exists** in step 4 (nothing to apply), the report repeats the text, and it is not added to "Still
     to do by hand:".
   - **Depends on Run permissions.** The slots are writable to sandboxed commands only through the Run permissions'
     rule C (Facts). So when the **Run permissions** line is declined in step 4 or is **failed** (the unmatchable
     root), the Sandbox line is not applied and its report row is `declined (needs the Run permissions line)`, or
     `failed: needs the Run permissions line`. A Run permissions line that is **exists** satisfies it.

4. **Sandbox: the settings.** Merged into `.claude/settings.local.json` (the file created as `{}` when missing),
   without removing or reordering an entry:
   - `sandbox.enabled`: `true`.
   - `sandbox.allowUnsandboxedCommands`: `false`, so the model cannot ask to run a command outside the sandbox. Without
     it the allowlist and the read rules hold only until a call passes `dangerouslyDisableSandbox`, which the check's
     allow rule would let through.
   - `sandbox.network.allowedDomains`: the hosts of decision 5, appended in that order.
   - `sandbox.excludedCommands`, appended in this order: `gh *`, `git push *`, `git fetch *`, `git pull *`,
     `git -C * push *`, `git -C * fetch *`, `git -C * pull *`, `bash "<P>/scripts/*"` (`<P>` as in **Run permissions**).
     These need the token or reach GitHub's API; a sandboxed `gh` cannot read its token (Facts). Each still goes
     through the permission flow. What this leaves outside the sandbox is said in the plan and the README (decision 8).
   - Nothing else: no `autoAllowBashIfSandboxed` (commands keep their allow rules and prompts), no `failIfUnavailable`
     (decision 3 checks the tools instead, and a `true` would stop Claude Code from starting on a machine where the
     tools are later removed), no `strictAllowlist` (ignored in project files; Facts), no `filesystem.allowWrite` (the
     project folder and the slots' rule C cover what the skills write).
   - **Detect.** The effective value of a scalar is the one of `.claude/settings.local.json` when set there, else the one
     of `.claude/settings.json`. A host or a pattern is present when it is in the list of either file (string equality).
     **exists** when `enabled` is `true`, `allowUnsandboxedCommands` is `false`, and every host and every pattern is
     present. Otherwise **create** (no local file) or **change** (only what is missing or different is written; a
     scalar set otherwise is shown as changed).
   - **Show the exact text** in the plan message with the other settings texts: for a missing file the whole file (2-space
     indentation, LF), for a present file the diff. Above it these sentences, filled in: `Sandbox: Bash commands run in
     Claude Code's sandbox and reach only <hosts>; a command outside the list prompts in a session and is denied in a
     headless run. Outside the sandbox, still with the login's token and the whole network: gh, git push, fetch and
     pull, and nightmill's scripts, so the check and the warm-up that slot.sh runs (iteration 156's runner covers those
     with runner.kind container). The Edit, Write and WebFetch tools are not sandboxed.`
   - **Apply** with the other settings changes, last (after **Run permissions**). Read back; a read-back that lacks a
     value is **failed**, naming the first missing one.
   - **Declined.** Neither settings file gets any of these entries; the report says
     `Sandbox: declined (commands reach the whole network and every file the login can read)`.
   - **Report row**, one of: `added to .claude/settings.local.json (<h> hosts, <e> excluded commands)`, `exists`,
     `not offered: ...`, `by hand: ...`, `declined (...)`, `failed: <reason>`. After an add the report says that the
     excluded script pattern follows the plugin version and `/init` is run again after an upgrade, as for the Run
     permissions.

5. **The allowlist.** In this order, a host already listed earlier skipped:
   1. **The git host**: the host of `git remote get-url origin` (`https://<host>/…`, `ssh://[<user>@]<host>[:<port>]/…`
      or `<user>@<host>:…`), without user and port. No `origin` or no host read: no entry, and the plan line says
      `no git host (origin not read)`.
   2. **The package registries**, one group per file found at the repository root (tracked or not):

      | File at the root | Hosts |
      |---|---|
      | `package.json`, `package-lock.json`, `npm-shrinkwrap.json`, `pnpm-lock.yaml` | `registry.npmjs.org` |
      | `yarn.lock` | `registry.yarnpkg.com`, `registry.npmjs.org` |
      | `pyproject.toml`, `requirements.txt`, `Pipfile`, `poetry.lock`, `uv.lock` | `pypi.org`, `files.pythonhosted.org` |
      | `Cargo.toml` | `crates.io`, `index.crates.io`, `static.crates.io` |
      | `go.mod` | `proxy.golang.org`, `sum.golang.org` |
      | `Gemfile` | `rubygems.org` |
      | `pom.xml` | `repo.maven.apache.org` |
      | `build.gradle`, `build.gradle.kts` | `repo.maven.apache.org`, `plugins.gradle.org` |
      | `composer.json` | `repo.packagist.org` |
      | a `*.csproj` or `*.sln` | `api.nuget.org` |

      None found: the git host only, and the plan says `no package registry detected; add one to sandbox.network.allowedDomains by hand`.
   A private registry, a mirror or a registry named in a tool's own configuration is not detected (Not done); the plan
   sentence of decision 4 names the hosts, so the maintainer sees what is missing.

6. **The token line.** Step 1 reads, with no question and no plan line: the owner's type,
   `gh api repos/<owner>/<repo> --jq .owner.type` (`User` or `Organization`), and the login's token,
   `gh auth status --active --hostname <git host, else github.com>` (text form). From the latter: `<source>` from the
   `Logged in to … (<source>)` line, `<prefix>` the text of the `Token:` line up to the first `*`, `<scopes>` the
   `Token scopes:` line's list, or `none listed`. `--show-token` is never used, and nothing but the prefix of the token
   is printed or kept.
   The report prints, directly after the `Agent login:` line (so that line is no longer the last; the `Token:` line is),
   `Token: <kind> from <source>, scopes <scopes>. <reach> <advice>`, with
   - `<kind>` by `<prefix>`: `ghp_` `a classic token`; `gho_` `an OAuth token of gh's browser sign-in`; `github_pat_`
     `a fine-grained token`; `ghs_` `an App installation token`; `ghu_` `an App user token`; anything else
     `a token of unknown kind`.
   - `<reach>`: for `ghp_`, `gho_`, `ghu_` and unknown: `It reaches every repository and board its login can reach.`;
     for `github_pat_`: `It reaches the repositories chosen when it was made; that list cannot be read here.`; for
     `ghs_`: `It reaches its App installation's repositories; the skills stop at gh api user with it.`
   - `<advice>` by the owner's type:
     - `Organization`, a fine-grained token: `Check that only <o>/<r> is selected (README: Running as a separate login).`
     - `Organization`, any other: `Recommended: a fine-grained token with only <o>/<r> selected and the permissions in README: Running as a separate login; its Organization: Projects permission covers every board of <o> the login can open.`
     - `User`: `Recommended: the classic token of a machine user invited to <o>/<r> only and given Write on its board only: a classic token reaches what its login reaches, and a fine-grained token cannot reach a board owned by a user account (README: Running as a separate login).`
     - not read: `Recommended: a token that reaches only <o>/<r> and its board; the owner's type could not be read (<the first line of gh's message>), see README: Running as a separate login.`
   - When `<source>` is `GH_TOKEN` or `GITHUB_TOKEN`, appended: ` A token in GH_TOKEN or GITHUB_TOKEN is in every command's environment, inside the sandbox too; a token in gh's keyring is not (README: Running as a separate login).`
   - When `gh auth status` fails or prints no `Token:` line: `Token: could not be read (<the first line of gh's message>). <advice>`.
   No text of this line, nor any step it adds, names `gh auth login`, `gh auth refresh`, `gh auth switch` or
   `gh auth setup-git`: the skill stays read-only and points to the README for them (iteration 96, decision 9;
   `tests/test-security-model.sh` check 8).
   Like the `Agent login:` line it is a recommendation, not a setup step: it is not added to "Still to do by hand:",
   and `/init` never creates, changes or switches a token.

7. **Idempotence and a second run.** Both lines follow the rules every settings line follows: a second run after an
   apply finds them **exists** and applies nothing; after a decline it finds them as they are on disk and proposes the
   same missing entries again (the report says `declined` only in the run where they were declined). A declined line
   writes nothing to either settings file, and a declined **Secret reads** line does not stop **Sandbox** (the sandbox
   then denies nothing to read; the plan sentence of **Secret reads** says so).

8. **The README.** The table "What is enforced" keeps the row of iteration 156 as it is and gets three rows after it,
   with the texts under "Files touched". The Install paragraph that lists what `/init` writes names the secret-read deny
   rules in `.claude/settings.json` and the sandbox settings in `.claude/settings.local.json`.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `/init` proposes sandbox settings as plan lines the maintainer approves: a network allowlist (the git host and the package registry) and a deny rule for reading the `gh` configuration folder and `.env` files | Decisions 1 to 5 |
| 2 | It recommends a token that reaches the one repository and its board, and its report says which token the login uses | Decision 6 |
| 3 | A declined line changes nothing, and a second run reports the lines as they are | Decisions 2, 4 (Declined, Detect), 3 (dependency), 7 |
| 4 | The README's table "What is enforced" says what these settings hold and what they do not | Decision 8, "Files touched" |

## Tests

All in `tests/lint.sh`, a new section `== init proposes the sandbox, the secret reads and the token line (#169)`, which
adds no step to `tests/check.sh` (the check is over its budget).

- Criterion 1: `skills/init/SKILL.md` holds the plan lines `**Secret reads**` and `**Sandbox**`; the four rules of
  decision 2 in their order; `sandbox.enabled`, `allowUnsandboxedCommands`, `sandbox.network.allowedDomains`,
  `sandbox.excludedCommands`; the eight patterns of decision 4; `git remote get-url origin`; every host of the table of
  decision 5; `bwrap`, `socat` and `sandbox.windows.backend`; and in `## 5. Apply` the settings order with the secret
  reads after the deny rules and the sandbox after the run permissions. The Sandbox bullet names
  `autoAllowBashIfSandboxed`, `failIfUnavailable` and `strictAllowlist` only in its sentence that starts `Nothing else`.
- Criterion 2: the skill holds `gh auth status --active`, `.owner.type`, the six prefixes of decision 6, each with its
  `<kind>` text on the same line, `Token: could not be read`; it does not hold `--show-token`; in `## 6. Report`
  `Token: ` comes after `Agent login: `. The recommendation is pinned by its contract, not by a word: `## 6. Report`
  holds, each as one line and word for word, the four `<advice>` texts of decision 6 with `<o>/<r>` as written there
  (`Check that only <o>/<r> is selected`, `Recommended: a fine-grained token with only <o>/<r> selected`,
  `Recommended: the classic token of a machine user invited to <o>/<r> only and given Write on its board only`,
  `Recommended: a token that reaches only <o>/<r> and its board; the owner's type could not be read`), and the line of
  each names its case: `Organization` with `fine-grained` for the first, `Organization` for the second, `User` for the
  third, `not read` for the fourth. The `User` line also holds `cannot reach a board owned by a user account`, so the
  advice for a user-owned board can never become a fine-grained token.
- Criterion 3: the skill holds `Secret reads: declined (`, `Sandbox: declined (`, `declined (needs the Run permissions line)`,
  and the Detect rules name both settings files for both lines.
- Criterion 4: the README's table "What is enforced" holds the three rows of "Files touched" by their first cell, each
  row naming `issues/169`; the sandbox row names `sandbox.excludedCommands`, `native Windows`, `headless` and
  `subagent`; the secret-reads row names `GH_TOKEN`; the token row starts its state with `not enforced`. The row of
  iteration 156 still passes its existing check.
- What only the manual check shows: that `/init` detects the right hosts and platform, writes the texts it shows, that
  the settings hold in a session, in a headless run and for a subagent, and that a run still works with them.

**The manual check**, with `claude --plugin-dir <this checkout>`, on Linux with `bwrap` and `socat` (and, when a Mac is
at hand, once on macOS), in a scratch project with a `package.json` and a GitHub `origin`, nightmill set up by an earlier
version:

1. Run `/nightmill:init`. The plan shows **Secret reads** (change, four rules) and **Sandbox** (change) with the texts
   of decisions 2 and 4; the allowlist is `github.com`, `registry.npmjs.org`. Answer "apply all". Read both settings
   files: they hold what the plan showed, every earlier entry unchanged. The report has both rows and the `Token:` line
   after `Agent login:`, naming the kind and source `gh auth status` shows, and its `<advice>` is the one decision 6
   gives for the type `gh api repos/<owner>/<repo> --jq .owner.type` prints for the scratch repository (for `User`: the
   machine user's classic token, never a fine-grained token). Run it once more in a scratch repository of the other
   owner type (an organization's when the first was a user's, or the reverse) and check its advice the same way; when
   no repository of that type is at hand, say so in the pull request description.
2. Run `/nightmill:init` again: both lines are **exists**, nothing is asked ("already set up") and nothing changes.
3. Remove the two lines' entries by hand, run it again and skip **Secret reads** and **Sandbox**: both settings files
   are byte for byte as before the run; the report says `declined` for each. Run it once more: the two lines are proposed
   again as **change**.
4. Skip **Run permissions** only (on a project that lacks them): the Sandbox row says
   `declined (needs the Run permissions line)` and the local file has no `sandbox` key.
5. In a new interactive session of the scratch project: `cat ~/.config/gh/hosts.yml` (or any file under it) and
   `cat .env` are refused; `curl -sI https://registry.npmjs.org` answers, `curl -sI https://example.com` prompts;
   `gh issue list` works; `git push` of a branch works. Record whether excluded commands leave the sandbox with
   `allowUnsandboxedCommands` `false`.
6. Run `claude -p "/nightmill:status" --permission-mode manual`, and `claude -p` with a prompt that runs
   `curl -sI https://example.com` and `cat ~/.config/gh/hosts.yml`: record whether both are refused in the headless run.
7. Run `/nightmill:next` on an Approved story of the scratch project with slots (headless, as README: Running unattended
   says): record whether the tester's and the implementer's quick check ran sandboxed (a subagent's Bash call), and
   that the run reaches its pull request.
8. Put what steps 5 to 7 showed in the pull request description. Where a step shows a setting holds, the README rows'
   "not shown yet" part for it is removed in the same pull request; where it does not hold, the row says so.

## Files touched

- `skills/init/SKILL.md`: step 1's table gets the rows for the git host, the registry files, the owner's type, the token
  (`gh auth status --active`) and `bwrap`/`socat` on Linux (decisions 3, 5, 6); step 3 gets the bullets **Secret reads**
  (after **Deny rules**) and **Sandbox** (after **Run permissions**) (decisions 2 to 5); step 4 names their texts among
  those shown; step 5's settings order becomes "the permissions, the deny rules, the secret reads, the edit permission,
  the run permissions, then the sandbox"; step 6 gets the `Token:` line after the `Agent login:` line and the Sandbox
  row's by-hand case (decision 6).
- `README.md`: the Install paragraph (decision 8); three rows in "What is enforced", after the row of iteration 156:
  - `| Commands reach only the git host and the package registries | enforced by Claude Code's sandbox (sandbox.network.allowedDomains) where /init's Sandbox line was applied, on macOS and on Linux with bubblewrap and socat; not on native Windows (Git Bash included); not for sandbox.excludedCommands (gh, git push, fetch and pull, and nightmill's scripts, so not for the check and the warm-up that slot.sh runs), nor for the Edit, Write and WebFetch tools; a host off the list prompts in a session and is denied in a headless run in Manual mode; not shown yet in a headless run or for a subagent's call | [#169](https://github.com/CodaColaLight/nightmill/issues/169) |`
  - `| The gh configuration folder and .env files cannot be read | enforced by /init's Secret reads deny rules for the Read tool, and for commands inside the sandbox where the Sandbox line holds; a command outside the sandbox still reads them; a token in GH_TOKEN or GITHUB_TOKEN is in every command's environment | [#169](https://github.com/CodaColaLight/nightmill/issues/169) |`
  - `| The token reaches only this repository and its board | not enforced: /init recommends such a token and reports the kind the login uses; a classic or OAuth token reaches every repository its login can | [#169](https://github.com/CodaColaLight/nightmill/issues/169) |`
  (the setting and file names in code spans as the table's other rows write them).
- `tests/lint.sh`: the section of "Tests".
- `CHANGELOG.md`, under `Unreleased`:

  `- Iteration 158 (#169): /init proposes two more settings lines: Secret reads, four Read deny rules for the gh configuration folder and .env files in .claude/settings.json, and Sandbox, Claude Code's sandbox in .claude/settings.local.json with a network allowlist of the git host and the detected package registries, no unsandboxed commands, and gh, the git network commands and nightmill's scripts excluded (macOS, and Linux with bubblewrap and socat; not offered on Windows). Its report names the kind and source of the login's token and recommends one that reaches only the repository and its board. The README's "What is enforced" says what these hold and what they do not.`

## Risks

- *The sandbox breaks a run.* A command the skills run that is neither excluded nor content with the project folder,
  the slots and the allowlist fails inside the sandbox: a `gh` call inside a `$(…)` or with a redirect stays sandboxed
  and cannot read its token; a check that downloads from a host off the list fails; a tool that writes to a cache
  under the home folder is refused. Limited by the line being personal and declinable, by the manual check's run of
  `/next` (step 7), and by `/init` again removing nothing: the maintainer takes `sandbox.enabled` out by hand.
- *Excluded commands are a way out.* `gh *` and `bash "<P>/scripts/*"` run outside the sandbox with the token, and a
  command of that form that a test plants is matched as well, subject to its allow rules. The README row says so; the
  runner of iteration 156 is what takes the token from the check.
- *`Read(**/.env.*)` also hides `.env.example`* and similar templates from the Read tool and sandboxed commands. A
  project that needs them removes that rule by hand.
- *Not verified behaviour* (Facts): the headless run, the subagent's call and the excluded commands with
  `allowUnsandboxedCommands` `false`. The README rows say "not shown yet" until the manual check shows it.
- *Claude Code changes the settings.* The keys are those of 2.1.333; a later version that renames one makes the line
  write a key it ignores. The plan shows the exact text, and the manual check reads the result.

## Size estimate

M: about 190 changed lines: 110 in `skills/init/SKILL.md`, 15 in `README.md`, 60 in `tests/lint.sh`, 1 in
`CHANGELOG.md`.

## Not done

- A container or any other runner (#734), and a GitHub App (#737).
- `sandbox.credentials.envVars`, which could hide `GH_TOKEN` and `GITHUB_TOKEN` from sandboxed commands; the report
  only warns about a token in the environment.
- `sandbox.network.strictAllowlist`, which a project's files cannot set; a maintainer who wants a refusal instead of a
  prompt in sessions sets it in the user settings.
- The sandbox on native Windows (`sandbox.windows.backend` is a user setting), and installing bubblewrap or socat.
- Private registries, mirrors, a registry named in `.npmrc` or another tool's configuration, a `GH_CONFIG_DIR` or
  `XDG_CONFIG_HOME` other than the default, and registries of files below the repository root.
- Creating, narrowing or switching a token, or reading which repositories a fine-grained token covers.
- A new config key: nothing of this is in `.claude/nightmill.json`.
- Any change to the guard, the deny rules of iteration 47, the run permissions, or the row of iteration 156.

## Left

- The issue asks the spec to record which settings hold in a headless run and for a subagent's call. This spec writer
  could not start a session, so it records only what the settings schema of Claude Code 2.1.333 says; the manual check
  (steps 5 to 8) records what a run shows, and the README rows keep "not shown yet" until then.
- The excluded commands (decision 4) keep the skills working but take `gh` and nightmill's scripts, and with them the
  check and the warm-up run by `slot.sh`, out of the sandbox. Whether that trade is wanted, or the Sandbox line should be
  proposed only together with `runner.kind` `container`, is for the maintainer.
- Whether the Sandbox line should stay on by "apply all" (this spec: yes, like every other line) or be offered only on
  request, given Risks' first item, is for the maintainer.
