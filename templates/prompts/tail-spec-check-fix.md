The spec file exists; change only what the failing check needs.
The pull request #{pr} is open and its check {check-name} ({workflow}) is red (check fix round {k} of
{max-rounds}). The end of its job's log (at most 200 lines):
{log}
Fix the cause in the spec file and run the check; do not commit, the session commits. The local check may skip the
step that failed in CI (it runs what the machine can run); say so under Left when it did. If the failure is not
caused by this change (the base branch, the CI runner, a flaky check), change nothing and return `failed` with the
reason under Left.
