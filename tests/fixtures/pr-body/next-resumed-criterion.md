Closes #46

Written by the implementer role on sonnet, criteria before 3 in an earlier run that stopped at a checkpoint.

Criteria met: 3 of 3

## How verified

Resumed by /next at criterion 3 of 3; the earlier run's tester result is not known. Tests on the branch:
- tests/a.test.sh
- tests/b.test.sh
- Implementer, criterion 3: complete: Names the key in src/y.sh
- Implementer's tests: tests/b.test.sh passes
- Check: bash tests/check.sh: green

Manual check: done: ran the flag by hand

## Review

- Reviewer: codeReviewer role on opus
- Author: implementer role on sonnet
- Fix rounds used: 0 of 2
- Findings fixed: 0
- Findings still open: 0 blocking, 0 advisory
