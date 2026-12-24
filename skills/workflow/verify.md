## Verify before every commit

Run the check (`/nightmill:check`) before every commit. Never commit red. If CI is red where the local
run was green, fix the local loop, not just the test. The check in a slot runs with `--quiet` (the check
skill): its file is read only for a failure.

While code is being written and before the work is done, an agent may run the quick check instead, as often as it
likes, to see where it stands. The quick check never stands for the check: the check or the affected check runs before
every commit, before every pull request and in every fix round, and a `Check:` line reports the last line of the check
or of the affected check, never the quick check's.
A run counts as a quick check only when its first line starts with `check: QUICK`; when it does not (a check without
a quick mode), the agent stops using it for the rest of its task and runs the check instead.

Before a commit and in every fix round (a review's fix round, a check fix round, an extra round), the affected check
may stand for the check. It runs the tests of what the branch changed against `origin/<git.baseBranch>`. Its last line
`AFFECTED CHECK PASSED` is a green check for that commit, and a `Check:` line may report it. When its first line
starts with `check: AFFECTED:`, it ran the full check, and its last line is the full check's. The full check still
runs before a release, and CI runs every test on the base branch. A run counts as an affected check only when its
first line starts with `check: AFFECTED`. When it does not (a check without the mode), the agent runs the check
instead for the rest of its task.

Before a commit that follows a green commit of the same run, and before the pull request as `/next` step 5 says, the
docs pass may stand for the check: `slot.sh --run-check --slot <n> --quiet --docs-since <ref>` runs the affected check
of only the paths changed since `<ref>` when each is a docs path (the changelog, a file under the spec or decisions
folder, `README.md`; never under `.claude/` or `.github/`), and the affected check of the branch otherwise. It counts as
green when its last line is `AFFECTED CHECK PASSED` (or a passed full check's line, when the affected check ran the
full check) or, for an unchanged tree, `DOCS PASS: nothing to check`. It counts as a docs pass only when its first line
starts with `check: DOCS PASS:` and, except for the unchanged tree, its second line starts with `check: AFFECTED`; when
not (a check command without the affected mode), the agent runs the check instead, as for the affected check. A
`Check:` line may report its last line. The full check still runs before a release, and CI runs every test.

