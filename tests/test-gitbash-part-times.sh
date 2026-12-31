#!/usr/bin/env bash
# Regression test for #636: no Git Bash part of CI may add up to more than its 75-minute limit. The split into parts is
# computed by tests/check.sh itself (--only @gitbash-<k> on a fixture step list built from the real `add bash` lines, so
# the marks are the real ones and each step only logs its name). The weights are the step times of run 51030186806
# (job "Git Bash smoke part 7 of 7", release PR #629), in seconds, and since bug #641 those of run 51168653365 (job
# "Git Bash smoke part 9 of 9") for the steps it timed that the first did not; test-smoke-tester-files-spelling.sh has
# no recorded time yet and is estimated at 8 minutes, as it runs smoke-tester-files.sh again. A step in the list
# 'untimed' counts as 0 (it is short, or it runs in a part of its own); a step in neither list fails the test (bug
# #641: a new step must not hide as 0). The limit keeps a margin of 3 minutes under the job's 75. No wall clock.
#   tests/test-gitbash-part-times.sh [<root>]
set -u
export LC_ALL=C
root=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
limit=$((72 * 60)) # the job limit of 75 minutes, less a margin of 3
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-gb-times.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
log="$tmp/log"

# the steps that count as 0, one or more per line
untimed='smoke-approval.sh smoke-check.sh smoke-control.sh smoke-dashboard.sh smoke-event.sh smoke-gate.sh smoke-guard.sh smoke-history.sh
smoke-hook.sh smoke-json.sh smoke-line.sh smoke-load.sh smoke-models.sh smoke-new-worktree.sh smoke-notes.sh smoke-panel.sh
smoke-parts.sh smoke-pick.sh smoke-release.sh smoke-render.sh smoke-retro.sh smoke-room.sh smoke-runner-container.sh smoke-slot.sh
smoke-stages.sh smoke-status.sh smoke-step.sh smoke-strays.sh smoke-template-board.sh smoke-validate.sh
smoke-watch-checks.sh test-approval.sh test-baseconfig-pathconv.sh test-board-listing.sh test-bug-skill.sh
test-changelog-refs.sh test-checkpoints.sh test-ci-parts-sed-portable.sh test-ci-summary.sh test-claim.sh
test-decision-dialogs.sh test-evals.sh test-fake-gh.sh test-fix-pick.sh test-gh-bounded.sh
test-gh-timeout-case9-diagnostics.sh test-gh-timeout-slack.sh test-gh-timeout-slow-teardown.sh
test-gh-timeout-watchdog-sleep.sh test-gh-timeout.sh test-gitbash-part-estimates.sh test-gitbash-part-times.sh
test-gitbash-step-times-one-file.sh
test-guard-rules.sh test-json-bom.sh test-json-speed.sh test-lib-load.sh test-lib-low-defects.sh test-lines-today.sh
test-lint-first-match-pipe.sh test-lint-pipefail.sh test-lint-strict.sh test-lint-words.sh test-manual-check-line.sh
test-mktemp-template.sh test-next-status-line.sh test-pick-calls.sh test-pr-body-calls.sh test-prompt-calls.sh
test-prompt-templates.sh test-prompts-today.sh test-rebase-conflict.sh test-release-low-defects.sh
test-release-resume.sh test-render-quoting.sh test-restricted-path-git.sh test-resume-stuck.sh
test-role-defaults-lint.sh test-schema-described.sh test-script-help.sh test-script-modes.sh test-sed-portable.sh
test-shared-steps-sentences.sh test-skill-config-fallback.sh test-slot-behind.sh test-slot-issue-claim.sh
test-slot-low-defects.sh test-slot-number.sh test-smoke-release-locale.sh test-smoke-resume-slot-spelling.sh
test-smoke-slot-locale.sh test-smoke-slot-private-var-spelling.sh test-smoke-slot-tmp-spelling.sh
test-spec-114-status.sh test-spec-review-meaning.sh test-spec-size-bash32.sh test-spec-template.sh test-status-controls.sh
test-status-tmp-slash.sh test-step-calls.sh test-story-dedup.sh test-strays-no-ps-env.sh test-tester-files-calls.sh
test-triage-skill.sh test-verdict-lines.sh test-watch-checks.sh test-wc-padding.sh test-worker-merge.sh'
inlist() { # inlist <name> <list>: the name is a word of the list
  case " $(echo $2) " in *" $1 "*) return 0 ;; esac
  return 1
}

weight() {
  case $1 in
    smoke-companion.sh) echo $((2 * 60)) ;; # an estimate (iteration 140), no recorded time yet
    smoke-run.sh) echo $((2 * 60)) ;; # an estimate (iteration 156): 8 seconds on Linux, no recorded Git Bash time yet
    smoke-drive.sh) echo $((42 * 60 + 38)) ;;
    smoke-drive-stuck.sh) echo $((13 * 60)) ;;
    test-gh-call-keeps-caller-tmp.sh) echo $((17 * 60 + 55)) ;;
    smoke-pr-body.sh) echo $((16 * 60 + 30)) ;;
    test-fixed-lines.sh) echo $((11 * 60 + 16)) ;;
    smoke-prompt.sh) echo $((10 * 60 + 33)) ;;
    test-smoke-slot-interruption.sh) echo $((12 * 60 + 28)) ;;
    smoke-flow.sh) echo $((8 * 60 + 59)) ;;
    smoke-verdict.sh) echo $((8 * 60 + 18)) ;;
    smoke-tester-files.sh) echo $((7 * 60 + 50)) ;;
    smoke-resume.sh) echo $((3 * 60 + 38)) ;;
    test-resume-calls.sh) echo $((4 * 60)) ;;
    test-smoke-tester-files-spelling.sh) echo $((8 * 60)) ;;
    *) if inlist "$1" "$untimed"; then echo 0; else echo -; fi ;;
  esac
}

# the fixture: every real `add bash` line, with its marks, as a step that logs its name
awk '/^# steps: begin/ { on = 1; next } /^# steps: end/ { on = 0 } on && $1 == "add" && $2 == "bash" { print }' \
  "$root/tests/check.sh" | while read -r _ _ name marks; do
  first=""; slow=""; ci=""
  for m in $marks; do
    case $m in
      first) first=first ;;
      slow) slow=slow ;;
      jq|nogitbash|alone) ci="$ci${ci:+ }$m" ;;
    esac
  done
  printf '%s\techo %s >> "%s"\tbash\t\t%s\t%s\t%s\n' "$name" "$name" "$log" "$first" "$slow" "$ci"
done > "$tmp/steps.txt"
[ -s "$tmp/steps.txt" ] || { echo "FAIL: no bash step read from $root/tests/check.sh"; exit 1; }

fail=0
k=1
while :; do
  : > "$log"
  NIGHTMILL_CHECK_STEPS="$tmp/steps.txt" bash "$root/tests/check.sh" --jobs 1 --only "@gitbash-$k" >"$tmp/out" 2>"$tmp/err"
  rc=$?
  if [ "$rc" != 0 ]; then
    grep -q 'no Git Bash part' "$tmp/err" && break
    echo "FAIL: part $k: check.sh exit $rc: $(cat "$tmp/err")"; fail=1; break
  fi
  total=0; n=0
  while IFS= read -r s; do
    w=$(weight "$s")
    if [ "$w" = - ]; then
      echo "FAIL: $s has no recorded time: add its time from a Git Bash run (or an estimate) to weight(), or its name to untimed"
      fail=1; w=0
    fi
    total=$((total + w)); n=$((n + 1))
  done < "$log"
  if [ "$total" -gt "$limit" ]; then
    echo "FAIL: Git Bash part $k ($n steps) adds up to $((total / 60))m$((total % 60))s, over the limit of $((limit / 60)) minutes"
    fail=1
  fi
  k=$((k + 1))
  [ "$k" -le 100 ] || break
done
[ "$fail" = 0 ] || exit 1
echo "OK: every Git Bash part adds up to at most $((limit / 60)) minutes"
