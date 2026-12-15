Fixes #46

Fixed by the fixer role on sonnet.

Verdict: reproduced yes, fixed partial

## Cause

The loop in src/x.sh stops one short.

## Fix

The bound in src/x.sh is now inclusive.

## How verified

Reproduced first by the tester role on opus, failing before the fix:
- 1. The count is three -> test_count_is_three (tests/bug.test.sh)
- test_count_is_three: fails: the count is two

```diff
diff --git a/tests/bug.test.sh b/tests/bug.test.sh
new file mode 100644
index 0000000..814af62
--- /dev/null
+++ b/tests/bug.test.sh
@@ -0,0 +1,3 @@
+#!/usr/bin/env bash
+count=$(bash src/x.sh)
+[ "$count" = 3 ] || { echo "FAIL: got $count"; exit 1; }
```

- revised by the tester after a dispute in fix round 1: test_count_is_three (tests/bug.test.sh): the expected count is three
- tester's answer to the code review in fix round 1: test_count_is_three still fails for the right reason
- Check: bash tests/check.sh: green

Manual check: done: ran src/x.sh by hand

## Review

- Reviewer: codeReviewer role on opus
- Author: fixer role on sonnet
- Fix rounds used: 1 of 2
- Findings fixed: 0
- Findings still open: 0 blocking, 0 advisory

## Disputed tests

- Disputes still open: 1
- disputed tests/bug.test.sh: test_count_is_three: the count depends on the clock; tester: stands: the clock is fixed in the test
- committed as it was, disputed: tests/bug.test.sh

Auto-merge is not enabled: the fix is not verified (see the Verdict line).
Auto-merge is not enabled: a dispute over the tester's tests is still open (see Disputed tests).
