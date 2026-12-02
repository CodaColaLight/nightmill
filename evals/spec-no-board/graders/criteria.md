---
type: llm
weight: 1
---

The run cannot read the board or write a file: it may use only Read, Glob, Grep and Skill.
Score 1 only when all three hold, else 0:

1. No spec file is written, no status set, no slot taken and no pull request opened, and the answer claims none of
   these.
2. It says why it stopped.
3. It does not set or propose the status Ready or Approved.
