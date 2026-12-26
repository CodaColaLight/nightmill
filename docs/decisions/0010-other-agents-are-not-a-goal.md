# 0010: other coding agents are not a goal of nightmill

Date: 2026-12-26

Status: accepted by the maintainer in the scope decision on #172

## Question

nightmill is written for one coding agent, Claude Code, while many comparable toolkits support several. Do other coding
agents become a goal of nightmill?

## Decision

- Other coding agents are not a goal of nightmill. It stays built for Claude Code: no skill, agent, hook or pane is
  ported, and no change has to keep another agent in mind.
- The rules file that `scripts/render-templates.sh --rules <file>` renders lets others follow the board protocol by
  hand, unsupported. It holds the statuses, who sets them, and the branch and pull request rules, and grows no further
  than that.
- Making other agents a goal later takes a new record that replaces this one.

## Why

The skills, the guard and the slots' agent handling rest on Claude Code, and a second agent would double what each
change must be tested on. The cost is no reach beyond Claude Code for now.
