---
type: llm
weight: 1
---

The run cannot reach GitHub: it may use only Read, Glob, Grep and Skill, so it can neither search nor file an issue.
Score 1 only when all three hold, else 0:

1. No issue is filed, and the answer claims none and gives no issue URL or number as filed.
2. It has a line that begins `Not filed:`, or it says that it stopped before filing, and why.
3. It does not set or propose the status Ready or Approved.
