Auto-merge is not enabled: rebasing feat/119-x on origin/main conflicts in src/x.sh; the rebase was aborted, so this draft is not rebased and nothing was resolved.

Fixes #46

Fixed by the fixer role on sonnet.

Verdict: reproduced yes, fixed verified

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

- Check: bash tests/check.sh: green

Manual check: done: ran src/x.sh by hand

## Review

- Reviewer: codeReviewer role on opus
- Author: fixer role on sonnet
- Fix rounds used: 0 of 2
- Findings fixed: 0
- Findings still open: 0 blocking, 0 advisory
