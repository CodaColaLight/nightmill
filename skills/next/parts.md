## A story in several pull requests

A spec may list the pull requests of its story under `## Pull requests` (**Stories and bugs** in the `workflow`
skill); `scripts/parts.sh --spec` of step 2.1 reads it as `parts <m>` and one `part TAB <k> TAB <list> TAB <what>` per part.
Without the section the story is one pull request and nothing here applies.

- **A part pull request** of issue `<n>` is one whose title matches
  `^Iteration [0-9]+, part [1-9] of [1-9]: .+ \(#<n>\)$`; its `<k>` and `<m>` are read from the title. The part this
  run makes is the smallest `<k>` from 1 to `<m>` that has no merged part pull request (the implementation pull
  requests of "Resuming a story"); a fresh run from Approved makes part 1. Its branch is
  `<git.featurePrefix><N>-p<k>-<slug>` (the same `<slug>` for every part) and its title
  `Iteration <N>, part <k> of <m>: <what> (#<issue>)`, `<what>` from the part line. The part line `<m>` is the
  **last part**, the one that closes the issue.
- **The prompts** of the tester, the implementer and the code reviewer take as "the acceptance criteria" only those of
  the part's `<list>`, verbatim, and add the line
  `This run makes part <k> of <m> of the story: <what>. The other parts are not yours.` The result blocks have one
  `Criteria` line per criterion of the part. A part whose list is `none` launches no tester; the implementer's prompt
  then has the paragraph "The tester could test no acceptance criterion and wrote no test." as today.
- **The pull request of a part that is not the last** (step 6) has the part title and, where the body of a story of
  one pull request has `Closes #<issue>`, the line `Part of #<issue> (part <k> of <m>).`; the lines under it are as
  today. Its title, body and commit messages hold no closing keyword (close, closes, closed, fix, fixes, fixed,
  resolve, resolves, resolved) next to the issue number: GitHub would close the issue at the merge.
- **The scan**, for a part that is not the last, after the push of step 5 and before `gh pr create`, is the build's:
  `pr-body.sh --build` of step 6 runs `parts.sh --scan` on the `title` entry, the body it built and the commits
  `origin/<git.baseBranch>..HEAD` before it writes the body, and its exit 1 prints the scan's hit lines and writes no
  body. A reused open part pull request (row N1) and the commits of a check fix round are scanned by the session. For
  N1 it writes no file (no `mktemp`, nothing under `$TMPDIR` or outside the project directory); it runs one command with
  a quoted here-document holding the title on its first line and the body after it:

  ```
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/parts.sh" --scan --issue <issue> --pr - --commits <slot path> origin/<git.baseBranch>..HEAD <<'NIGHTMILL_PR_EOF'
  <title>
  <body>
  NIGHTMILL_PR_EOF
  ```

  (without slots the checkout's absolute path for `<slot path>`). A body with a line equal to `NIGHTMILL_PR_EOF` stops
  the run as exit 2 below (`the body has a line NIGHTMILL_PR_EOF`). The reused open part pull request is scanned before
  step 7, its title and body read by `gh pr view <pr> --json title,body` and passed this way. Exit 1 of the scan, or of
  the build, stops the run with the first hit line's `<where>` and `<text>`:
  `Stopped: part <k> of <m> of #<issue> must not close it, but <where> says "<text>". <Nothing was opened | Auto-merge was not enabled>; the status of #<issue> is In progress and the slot is taken.`
  (`Nothing was opened` before `gh pr create`, `Auto-merge was not enabled` for a reused one; report `stopped`). Exit 2
  of the scan stops with
  `Stopped: the closing keywords of part <k> of <m> could not be checked: <its standard error on one line>. <Nothing was opened | Auto-merge was not enabled>; the status of #<issue> is In progress and the slot is taken.`
  The last part is not scanned. A check fix round of a part that is not the last scans its commits before its push
  (step 9).
- **The status of a part that is not the last.** After its pull request opens, the status stays In progress: read it
  back, and again after a minute; when it reads anything else (board automation), set In progress and read it back,
  with one step call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/step.sh" --issue <n> --slot <s> --status "<board.statuses.inProgress>" --again-after 60`
  (without slots no `--slot`).
  Review is not set. Step 7 (auto-merge, with its rules and its two checks) and step 9 (the watch) run as for any pull
  request. Step 5 writes the CHANGELOG entry by its rule (only when none for iteration N exists); step 6 changes the
  spec's status line only in the last part. Step 8 applies only to the last part: a partial earlier part is not
  auto-merged (step 7), files no new story (the later parts deliver the rest of the open issue), and its final message
  says `Part <k> of <m> of #<issue> is partial; the maintainer decides before the next part.`
- **The last part** is opened exactly as a story of one pull request: its part title, `Closes #<issue>`, and it sets
  Review. A partial last part is handled by step 8 as today.
- **Closed too early.** Named by number, before the status refusals of step 1, read the issue's state
  (`gh issue view <n> --json state --jq .state`) and its merged part pull requests:
  `gh pr list --state merged --search "<n> in:title" --limit 50 --json number,title` with its own `--jq` for the part
  title. The issue is closed too early when its state is `CLOSED`, at least one part pull request has merged and none
  whose `<k>` equals its `<m>` has. Then stop, changing nothing (`<k>`, `<m>` and `<pr>` of the merged part with the
  highest `<k>`):
  `#<n> is closed, but only part <k> of <m> has merged (PR #<pr>); the rest of the story is not done. Fix: gh issue reopen <n>, then /next <n>. Nothing was changed.`
  `/next` never reopens the issue, sets a status or takes a slot itself; when the board item was archived, the
  maintainer restores it on the board first. Any other closed issue is handled as today. An issue still open but at
  Done (board automation), with a merged part and the last part not merged, is not refused by the Done line: it goes
  to row N2a, which sets In progress and reads it back before the next part, or to row N1 when a part pull request is
  open.

