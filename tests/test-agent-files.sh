#!/usr/bin/env bash
# tests/test-agent-files.sh - the rule of iteration 25, widened by iteration 100 (#387, decision 13): only the worker,
# the two reviewers, the tester and the retrospective have an agent file, because each needs a tool list that keeps it
# read-only or narrow, which a prompt in a skill cannot enforce; the implementer's and the fixer's prompts are in the
# skills. Any other agents/*.md fails.
#   tests/test-agent-files.sh [<root>]      # exit 0 when every file is allowed, 1 otherwise
set -uo pipefail
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
bad=0
for a in "$root"/agents/*.md; do
  [ -e "$a" ] || continue
  rel=agents/${a##*/}
  case "$rel" in
    agents/worker.md|agents/code-reviewer.md|agents/spec-reviewer.md|agents/tester.md|agents/retrospective.md) ;;
    *) echo "FAIL: $rel: only the worker, the two reviewers, the tester and the retrospective have an agent file (the implementer's and the fixer's prompts are in the skills)"; bad=1 ;;
  esac
done
exit "$bad"
