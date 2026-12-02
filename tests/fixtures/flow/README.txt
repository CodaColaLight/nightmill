Fixtures for tests/smoke-flow.sh (iteration 98, #153; docs/specs/iteration-98-behaviour-tests.md, decisions 4 to 7).
pass.txt: the scenario, one step per line (kinds in its header): the gh commands of /story, /spec and /next, the
  guard's verdicts, the plugin scripts and the maintainer's own steps, Backlog to Done for issue 7. Its header also
  lists what the pass does not replay.
expected-gh.txt: every call the fake gh received during the pass, one line per call (tests/fake-gh.sh form, the
  temporary folder shown as <tmp>). UPDATE_GH_CALLS_FIXTURES=1 bash tests/smoke-flow.sh rewrites it; read the diff
  before committing.
fields.json: the answer of the fake board to gh project field-list: the Status field with its eight options.
ages.json: the answer to status.sh's GraphQL query: issue 7, its last status change at 2026-11-05T10:00:00Z.
