Fixtures for tests/smoke-pick.sh (iteration 114, #541; docs/specs/iteration-114-one-command-pick.md, "Tests").
board*.json: the answers of the fake gh to gh project item-list --format json (FAKE_BOARD): board.json (the main
  board), board-tie.json, board-unranked.json, board-one.json, board-readyonly.json, board-empty.json and
  board-control.json (titles and a status with control characters, decision 7). The test project is acme/widgets.
The dependency fixtures are written by the test itself and answered by tests/fixtures/deps/gh-deps.sh (iteration 141).
epic-paused.json: the answer to the gate's parent query: epic #5 with the label paused.
expected-*.txt: the gh calls of a case, one line per call (tests/fake-gh.sh form).
