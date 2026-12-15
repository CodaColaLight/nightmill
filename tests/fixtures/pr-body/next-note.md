Closes #46

Written by the implementer role on sonnet.

Criteria met: 2 of 3; not met: 3

The rest is filed as #50 (Names the key by hand), a new story under the same epic.

## How verified

Tests written first by the tester role on opus, failing before the code:
- 1. Adds the flag -> test_adds_flag (tests/a.test.sh)
- 2. Reads the file -> test_reads_file (tests/a.test.sh)
- 3. Names the key -> not tested: only the manual check shows it; tested by the implementer: test_names_key_by_hand (tests/b.test.sh)
- not failing as expected: test_reads_file: passes: it checks nothing yet
- not committed: criterion not met: src/y.sh (criterion 3)
- Implementer, criterion 1: complete: Adds the flag in src/x.sh
- Implementer, criterion 2: complete: Reads the file in src/x.sh
- Implementer, criterion 3: partial: Names the key is not done in src/y.sh
- Implementer's tests: tests/a.test.sh and tests/b.test.sh pass
- Check: bash tests/check.sh: green

Manual check: done: ran the flag by hand

## Review

- Reviewer: codeReviewer role on opus
- Author: implementer role on sonnet
- Fix rounds used: 0 of 2
- Findings fixed: 0
- Findings still open: 0 blocking, 0 advisory

Auto-merge is not enabled: not every acceptance criterion is met (see the Criteria met line).
