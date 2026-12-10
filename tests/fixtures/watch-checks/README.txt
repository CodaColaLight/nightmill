Fixtures for tests/smoke-watch-checks.sh (iteration 115, #542; docs/specs/iteration-115-watch-checks.md, "Tests").
The test project is acme/widgets, the pull request is #12, the issue #7 and the login agent.
checks-*.json: the answers of the fake gh to gh pr checks <pr> --json name,bucket,link,workflow (FAKE_CHECKS, a list of
  these file names): checks-green.json (two pass, one skipping), checks-one.json (one pass), checks-pending.json (one
  pass, lint and test pending), checks-red.json (pass, then smoke fail with the link of job 123, then build cancel),
  checks-red-other.json (a red check whose link is not an Actions job), checks-control.json (a red check whose name holds
  an escape sequence, a TAB and a C1 character). notjson.txt: an answer that is not a JSON list.
log-long.txt: the job log of FAKE_LOG, 250 numbered lines ("log line NNN"); lines 240 to 244 hold an escape sequence, a
  CR and a TAB; a BEL and a DEL; a C1 character; a 900-byte line with a two-byte character across byte 500; a CR inside.
log-wide.txt: 200 lines of 300 bytes ("wide NNN" and filler); 53 of them fit in 16000 bytes (15953).
expected-red-out.txt: the whole output of the red case with log-long.txt; expected-red-other-out.txt and
  expected-red-lost-out.txt: the output when the link is not an Actions job and when the log call fails or is empty;
  expected-wide-head.txt: the "Log:" line of log-wide.txt; expected-*-calls.txt: the gh calls of a case, one line per
  call (tests/fake-gh.sh form).
epic-paused.json: the answer to the gate's parent query: epic #5 with the label paused.
