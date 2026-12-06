## Agent roles and models

Seven roles do the work of a story. Each runs as a subagent on the model the configuration gives it
(`roles.<role>.model`); the model of the session that orchestrates does not decide who writes or who reviews.

| Role | Does | Produces | Reviewed by |
|---|---|---|---|
| `specWriter` | writes the spec of a Ready story | the spec file | `specReviewer` |
| `specReviewer` | reviews a spec before it goes to Spec review | findings on the spec | the maintainer |
| `tester` | writes the failing tests from the approved spec, before the implementer, and a bug's regression test from the report, before the fixer | the tests | `codeReviewer`, with the change |
| `implementer` | writes the code of an Approved story | the change | `codeReviewer` |
| `codeReviewer` | reviews the change before the pull request opens | findings on the change | the maintainer |
| `fixer` | fixes a bug | the fix and its regression test | `codeReviewer` (not in the fast lane of /fix) |
| `worker` | does a mechanical, fully specified job | the job's result, read back by the caller | the caller |

A reviewer ranks at least as high as each role it reviews: `specReviewer` over `specWriter`, `codeReviewer` over
`implementer` and `fixer`. `models.ranking` holds the order.

An eighth role, `retrospective`, is no part of a story: it reviews the code or the CI time for `/retro` and reports
findings, read-only (`agents/retrospective.md`, tools `Read, Grep, Glob`). It is reviewed by the maintainer (the stories
`retro.sh --file` files from its findings go through `/spec`) and is not compared with any role.

**Which model.** The model of a role R is `roles.R.model` when the configuration has it as a non-empty string;
otherwise the `default` of `properties.roles.properties.R.properties.model` in
`${CLAUDE_PLUGIN_ROOT}/schema/nightmill.schema.json`. Pass it explicitly as the `model` of the Agent call on every
launch of a role; a model is never inherited from the session, and a launch without one would run on it. A role
is never launched as a fork: a fork runs on the session's model whatever is passed. The `worker` agent follows
the same rule; the `model:` in `agents/worker.md` is only the default for a project without configuration and
equals the schema default.

**Which effort.** The effort of a role R is `roles.R.effort` of the configuration when it is present and not the
empty string; otherwise the role has no effort set. When it is set, pass it explicitly as the `effort` of the
Agent call on every launch of the role, beside its `model`, in every skill and in every round. When it is not set,
the Agent call has no `effort`. A skill never passes the session's effort, the effort of another role, or an effort
the configuration does not set, and it never changes the effort between the launches of one role. When the value
is not one of `low`, `medium`, `high`, `xhigh`, `max`, or the launch is refused because of it, stop. Print
`Stopped: the <role> role cannot run at effort <effort>: <the reason>. Nothing was started at another effort.`
and handle it as a model that cannot be used: nothing further changes, and the line says what already did. The
maintainer fixes `roles.<role>.effort`. Effort is not compared between a reviewer and the role it reviews.

**When the model cannot be used** (the launch is refused, the model is unknown, or this account cannot run it),
stop. Print `Stopped: the <role> role cannot run on <model>: <the reason>. Nothing was started on another model.`
and change nothing further; a status or file already changed stays, and the line says which. The maintainer fixes
`roles.<role>.model`. A skill never falls back to another model, not to the session's, not to a model of the same
level, not to the `worker`, because a reviewer must not drop below its producer unnoticed.

Work the session does itself is not a role. A role's work goes to a subagent only where a skill's own steps say so.

