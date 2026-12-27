The pull request #{pr} is open and its check {check-name} ({workflow}) is red (check fix round {k} of
{max-rounds}). The end of its job's log (at most 200 lines):
{log}
Fix the cause in this change, run the check, commit. The local check may skip the step that failed in CI (it runs
what the machine can run); say so under Left when it did. If the failure is not caused by this change (the base
branch, the CI runner, a flaky check), change nothing and return `failed` with the reason under Left.
{?slot}Add `--round check-{k}` to every report of this launch.
