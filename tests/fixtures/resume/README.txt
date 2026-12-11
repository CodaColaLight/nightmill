Fixtures for tests/smoke-resume.sh (iteration 116, #543; docs/specs/iteration-116-resume-command.md, "Tests").
The test project is acme/widgets, the agent login is agent, iteration 12, issue 7. The pull request lists, the issues
and the slots are made by the test itself (a fake gh answers FAKE_PRS and FAKE_ISSUE); this folder holds the specs the
script reads and the shape of the evidence of two whole runs.
iteration-12-one-part.md: a spec without a "## Pull requests" section (parts 1).
iteration-12-three-parts.md: a story in three parts of four criteria (part 2 holds criteria 2 and 4).
iteration-12-bad-parts.md: a "## Pull requests" section that breaks a rule of parts.sh (parts not numbered 1 to m).
notes.md: a file whose name does not match iterations.specPattern.
expected-evidence-*.txt: the evidence lines (TAB separated) of a run, in the order read; a line is a shell pattern
  (* matches anything); a run may print more evidence lines than these, but these in this order.
