Closes #46

Written by the implementer role on sonnet.

Criteria met: 2 of 2 in part 2 of 2

## How verified

Tests written first by the tester role on opus, failing before the code:
- 3. Names the key -> test_names_key (tests/b.test.sh)
- 4. Closes the file -> test_closes_file (tests/b.test.sh)
- Implementer, criterion 3: complete: Names the key in src/y.sh
- Implementer, criterion 4: complete: Closes the file in src/y.sh
- Implementer's tests: tests/a.test.sh and tests/b.test.sh pass
- Check: bash tests/check.sh: green

Manual check: done: ran the flag by hand

## Review

- Reviewer: codeReviewer role on opus
- Author: implementer role on sonnet
- Fix rounds used: 0 of 2
- Findings fixed: 0
- Findings still open: 0 blocking, 1 advisory

- advisory a.sh:3 the name is long
