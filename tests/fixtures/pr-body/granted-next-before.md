Closes #46

Written by the implementer role on sonnet.

Criteria met: 3 of 3

## How verified

Tests written first by the tester role on opus, failing before the code:
- 1. Adds the flag -> test_adds_flag (tests/a.test.sh)
- 2. Reads the file -> test_reads_file (tests/a.test.sh)
- 3. Names the key -> test_names_key (tests/b.test.sh)
- Implementer, criterion 1: complete: Adds the flag in src/x.sh
- Implementer, criterion 2: complete: Reads the file in src/x.sh
- Implementer, criterion 3: complete: Names the key in src/y.sh
- Implementer's tests: tests/a.test.sh and tests/b.test.sh pass
- Check: bash tests/check.sh: green

Manual check: done: ran the flag by hand

## Review

- Reviewer: codeReviewer role on opus
- Author: implementer role on sonnet
- Fix rounds used: 2 of 2
- Findings fixed: 1
- Findings still open: 2 blocking, 1 advisory

fixed in round 1: blocking b.sh:9 the key is not quoted

- blocking a.sh:3 the loop stops one short
- blocking b.sh:7 the guard is skipped
- advisory c.sh:1 the name is long

Auto-merge is not enabled: blocking review findings are still open (see Review).
Auto-merge is not enabled: git.mergeFlags is "--squash"; it must contain --auto and never --admin.
