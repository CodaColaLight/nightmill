#!/usr/bin/env bash
# tests/smoke-validate.sh - scripts/validate-config.sh: the example is clean, every kind of mistake is reported
# on the line that names the key, unknown keys are warnings (errors with --strict), findings print sorted, enum
# and closed objects work with a schema of their own, usage errors exit 2, this repository's own config passes,
# and the lint notices a schema keyword the validator does not support.
# Needs bash and awk, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-validate.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
V="$here/scripts/validate-config.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

ex=$(cat "$here/templates/nightmill.example.json")

# edit <text> <old> <new>: replace a piece of the text; the piece has to exist
edit() {
  case "$1" in *"$2"*) ;; *) fail "fixture: '$2' is not in the example" ;; esac
  printf '%s' "${1/"$2"/$3}"
}

i=0
# check <name> <config text> <expected exit code> <extra args, space separated or empty> <expected lines...>
check() {
  local name=$1 text=$2 code=$3 extra=$4; shift 4
  i=$((i + 1))
  local f="$tmp/case$i.json" out rc
  printf '%s\n' "$text" > "$f"
  set +e
  # shellcheck disable=SC2086
  out=$(bash "$V" $extra "$f" 2>&1)
  rc=$?
  set -e
  [ "$rc" = "$code" ] || fail "$name: expected exit code $code, got $rc: $out"
  local l
  for l in "$@"; do
    printf '%s\n' "$out" | grep -xF -- "$l" >/dev/null || fail "$name: missing the line '$l' in: $out"
  done
}

echo "== the example is clean"
check "example" "$ex" 0 "" "0 errors, 0 warnings"
check "example strict" "$ex" 0 "--strict" "0 errors, 0 warnings"

echo "== iterations.standardsDir (iteration 152, #173)"
SD='"standardsDir": "docs/standards"'
check "another standards folder" "$(edit "$ex" "$SD" '"standardsDir": "team/rules"')" 0 "--strict" "0 errors, 0 warnings"
check "an empty standards folder" "$(edit "$ex" "$SD" '"standardsDir": ""')" 0 "--strict" "0 errors, 0 warnings"
check "a standards folder that is a number" "$(edit "$ex" "$SD" '"standardsDir": 3')" 1 "" "error: iterations.standardsDir: expected string, got integer"

echo "== the companion's keys"
companion_cfg() { printf '{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"},"companion":%s}' "$1"; }
check "companion keys" "$(companion_cfg '{"database":".git/nightmill/state.db","syncSeconds":300}')" 0 "--strict" "0 errors, 0 warnings"
check "companion syncSeconds 59" "$(companion_cfg '{"syncSeconds":59}')" 1 "" "error: companion.syncSeconds: must be at least 60, got 59" "1 error, 0 warnings"
check "companion syncSeconds a string" "$(companion_cfg '{"syncSeconds":"300"}')" 1 "" "error: companion.syncSeconds: expected integer, got string" "1 error, 0 warnings"
check "companion database a number" "$(companion_cfg '{"database":3}')" 1 "" "error: companion.database: expected string, got integer" "1 error, 0 warnings"

echo "== errors name the key"
check "owner missing" "$(edit "$ex" '"owner": "acme", ' '')" 1 "" "error: github.owner: required key is missing" "1 error, 0 warnings"
check "slots a string" "$(edit "$ex" '"slots": 2' '"slots": "two"')" 1 "" "error: worktrees.slots: expected integer, got string"
check "project number 0" "$(edit "$ex" '"projectNumber": 1' '"projectNumber": 0')" 1 "" "error: github.projectNumber: must be at least 1, got 0"
check "areas empty" "$(edit "$ex" '"areas": ["core", "api", "ui", "infra", "docs"]' '"areas": []')" 1 "" "error: areas: needs at least 1 items, got 0"
check "areas item a number" "$(edit "$ex" '["core", "api", ' '["core", 3, ')" 1 "" "error: areas[1]: expected string, got integer"
check "port a string" "$(edit "$ex" '"server": 8100' '"server": "x"')" 1 "" "error: worktrees.ports.server: expected integer, got string"
check "maintainer missing" "$(edit "$ex" '"maintainer": { "name": "Alex" },' '')" 1 "" "error: maintainer: required key is missing"
check "check a boolean" "$(edit "$ex" '"check": "bash scripts/check.sh"' '"check": true')" 1 "" "error: verification.check: expected string, got boolean"
check "root an array" "[1]" 1 "" "error: .: expected object, got array"
check "trailing comma" '{"a": 1,}' 1 "" "error: .: not valid JSON" "1 error, 0 warnings"

echo "== worktrees.reportRefreshMinutes (iteration 78, #193)"
# a whole number of at least 1 is accepted (and known: no unknown-key warning even with --strict); 0, -1, 1.5 and a
# string are errors naming the key; the key may be absent; the example config carries the default 5
grep -q '"reportRefreshMinutes": 5' <<<"$ex" || fail "the example config has no \"reportRefreshMinutes\": 5"
for v in 1 5 30; do
  check "reportRefreshMinutes $v" "$(edit "$ex" '"stalledAfterMinutes": 30,' "\"stalledAfterMinutes\": 30, \"reportRefreshMinutes\": $v,")" 0 "--strict" "0 errors, 0 warnings"
done
for v in 0 -1 1.5 '"5"'; do
  printf '%s\n' "$(edit "$ex" '"stalledAfterMinutes": 30,' "\"stalledAfterMinutes\": 30, \"reportRefreshMinutes\": $v,")" > "$tmp/refresh.json"
  set +e; out=$(bash "$V" "$tmp/refresh.json" 2>&1); rc=$?; set -e
  [ "$rc" = 1 ] || fail "reportRefreshMinutes $v: expected exit code 1, got $rc: $out"
  grep -qE '^error: worktrees\.reportRefreshMinutes: ' <<<"$out" || fail "reportRefreshMinutes $v: no error naming worktrees.reportRefreshMinutes: $out"
done
printf '%s\n' "$(grep -v '"reportRefreshMinutes"' <<<"$ex")" > "$tmp/refresh-absent.json"
set +e; out=$(bash "$V" "$tmp/refresh-absent.json" 2>&1); rc=$?; set -e
[ "$rc" = 0 ] || fail "reportRefreshMinutes absent: exit code $rc: $out"

echo "== limits.minutesPerIssue above one day (iteration 84, #349)"
check "minutesPerIssue 5000" "$(edit "$ex" '"minutesPerIssue": 180' '"minutesPerIssue": 5000')" 0 "" "0 errors, 0 warnings"
check "minutesPerIssue 0" "$(edit "$ex" '"minutesPerIssue": 180' '"minutesPerIssue": 0')" 1 "" "error: limits.minutesPerIssue: must be at least 1, got 0"

echo "== an integer is accepted only in digits (bug 136)"
# 2.0 and 1e0 are whole numbers but not integers in canonical form: slot.sh cannot count with them
for v in 2.0 2.00 1e0 1E+0 2e0; do
  printf '%s\n' "$(edit "$ex" '"slots": 2' "\"slots\": $v")" > "$tmp/int-slots.json"
  set +e; out=$(bash "$V" "$tmp/int-slots.json" 2>&1); rc=$?; set -e
  [ "$rc" = 1 ] || fail "slots $v: expected exit code 1, got $rc: $out"
  grep -qE '^error: worktrees\.slots: ' <<<"$out" || fail "slots $v: no error naming worktrees.slots: $out"
  grep -qxF "1 error, 0 warnings" <<<"$out" || fail "slots $v: wrong summary: $out"
done
for v in 8100.0 8e3; do
  printf '%s\n' "$(edit "$ex" '"server": 8100' "\"server\": $v")" > "$tmp/int-port.json"
  set +e; out=$(bash "$V" "$tmp/int-port.json" 2>&1); rc=$?; set -e
  [ "$rc" = 1 ] || fail "port $v: expected exit code 1, got $rc: $out"
  grep -qE '^error: worktrees\.ports\.server: ' <<<"$out" || fail "port $v: no error naming worktrees.ports.server: $out"
done
printf '%s\n' "$(edit "$ex" '"projectNumber": 1' '"projectNumber": 1.0')" > "$tmp/int-pn.json"
set +e; out=$(bash "$V" "$tmp/int-pn.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "projectNumber 1.0: expected exit code 1, got $rc: $out"
grep -qE '^error: github\.projectNumber: ' <<<"$out" || fail "projectNumber 1.0: no error naming github.projectNumber: $out"
# a negative integer in digits is an integer: slots fails the minimum, a port has no minimum
check "slots -1" "$(edit "$ex" '"slots": 2' '"slots": -1')" 1 "" "error: worktrees.slots: must be at least 1, got -1" "1 error, 0 warnings"
check "port -1" "$(edit "$ex" '"server": 8100' '"server": -1')" 0 "" "0 errors, 0 warnings"
# a whole number in 29 or more digits has no maximum to fail and is an integer; the same number written 1e29 is not,
# also when both are in one config
check "port in 29 digits" "$(edit "$ex" '"server": 8100' '"server": 12345678901234567890123456789')" 0 "" "0 errors, 0 warnings"
check "port in 30 digits" "$(edit "$ex" '"server": 8100' '"server": 100000000000000000000000000000')" 0 "" "0 errors, 0 warnings"
printf '%s\n' "$(edit "$(edit "$ex" '"server": 8100' '"server": 100000000000000000000000000000')" '"client": 5200' '"client": 1e29')" > "$tmp/int-big.json"
set +e; out=$(bash "$V" "$tmp/int-big.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "1e29 beside 30 digits: expected exit code 1, got $rc: $out"
grep -qE '^error: worktrees\.ports\.client: ' <<<"$out" || fail "1e29 beside 30 digits: no error naming worktrees.ports.client: $out"
if grep -qE '^error: worktrees\.ports\.server: ' <<<"$out"; then fail "30 digits beside 1e29: the digits were reported: $out"; fi
grep -qxF "1 error, 0 warnings" <<<"$out" || fail "1e29 beside 30 digits: wrong summary: $out"
# digits stay valid
check "slots 3" "$(edit "$ex" '"slots": 2' '"slots": 3')" 0 "" "0 errors, 0 warnings"
check "slots 10" "$(edit "$ex" '"slots": 2' '"slots": 10')" 0 "" "0 errors, 0 warnings"

echo "== several findings print sorted, the summary counts them"
multi=$(edit "$(edit "$(edit "$ex" '"owner": "acme", ' '')" '"slots": 2' '"slots": "two"')" '"github": {' '"worktree": 1, "github": {')
printf '%s\n' "$multi" > "$tmp/multi.json"
set +e; out=$(bash "$V" "$tmp/multi.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "several findings: expected exit code 1, got $rc"
want=$'error: github.owner: required key is missing\nwarning: worktree: unknown key (did you mean "worktrees"?)\nerror: worktrees.slots: expected integer, got string\n2 errors, 1 warning'
got=$(printf '%s\n' "$out" | tail -n +2)
[ "$got" = "$want" ] || fail "several findings: wrong lines or order. Got:
$got
Wanted:
$want"

echo "== unknown keys are warnings"
typo=$(edit "$ex" '"github": {' '"worktree": 2, "github": {')
check "typo" "$typo" 0 "" 'warning: worktree: unknown key (did you mean "worktrees"?)' "0 errors, 1 warning"
check "typo strict" "$typo" 1 "--strict" 'warning: worktree: unknown key (did you mean "worktrees"?)'
check "unknown nested key" "$(edit "$ex" '"owner": "acme",' '"owner": "acme", "org": "x",')" 0 "" "warning: github.org: unknown key"

echo "== roles, models and review"
check "new keys clean" "$ex" 0 "" "0 errors, 0 warnings"
check "new keys clean strict" "$ex" 0 "--strict" "0 errors, 0 warnings"
check "no new keys" '{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"}}' 0 "" "0 errors, 0 warnings"
check "model not a string" "$(edit "$ex" '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }' '"implementer": { "model": 3, "effort": "", "criteriaPerLaunch": 1 }')" 1 "" "error: roles.implementer.model: expected string, got integer"
roles_open='"roles": {'; models_open='"models"'
case "$ex" in *"$roles_open"*) ;; *) fail "fixture: the roles block is not in the example" ;; esac
roles_before=${ex%%"$roles_open"*}; models_after=${ex#*"$models_open"}
roles_arr="${roles_before}\"roles\": [],"$'\n  '"${models_open}${models_after}"
check "roles not an object" "$roles_arr" 1 "" "error: roles: expected object, got array"
check "ranking not an array" "$(edit "$ex" '"ranking": ["haiku", "sonnet", "opus", "fable"]' '"ranking": "opus"')" 1 "" "error: models.ranking: expected array, got string"
check "ranking empty" "$(edit "$ex" '"ranking": ["haiku", "sonnet", "opus", "fable"]' '"ranking": []')" 1 "" "error: models.ranking: needs at least 1 items, got 0"
check "ranking entry not a string" "$(edit "$ex" '"ranking": ["haiku", "sonnet", ' '"ranking": ["haiku", 3, ')" 1 "" "error: models.ranking[1]: expected string, got integer"
check "fix rounds negative" "$(edit "$ex" '"maxFixRounds": 3' '"maxFixRounds": -1')" 1 "" "error: review.maxFixRounds: must be at least 0, got -1"
check "fix rounds a string" "$(edit "$ex" '"maxFixRounds": 3' '"maxFixRounds": "two"')" 1 "" "error: review.maxFixRounds: expected integer, got string"
check "zero fix rounds" "$(edit "$ex" '"maxFixRounds": 3' '"maxFixRounds": 0')" 0 "" "0 errors, 0 warnings"
check "two fix rounds" "$(edit "$ex" '"maxFixRounds": 3' '"maxFixRounds": 2')" 0 "" "0 errors, 0 warnings"
rolecase=$(edit "$ex" '"codeReviewer"' '"codereviewer"')
check "role key wrong case" "$rolecase" 0 "" 'warning: roles.codereviewer: unknown key (did you mean "codeReviewer"?)'
check "role key wrong case strict" "$rolecase" 1 "--strict" 'warning: roles.codereviewer: unknown key (did you mean "codeReviewer"?)'
check "unknown key in a role" "$(edit "$ex" '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }' '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1, "thinking": "high" }')" 0 "" "warning: roles.implementer.thinking: unknown key"
# the Agent tool takes only the aliases, so a full model id in a role is an error the validator reports
printf '%s\n' "$(edit "$ex" '"codeReviewer": { "model": "opus", "effort": "" }' '"codeReviewer": { "model": "claude-opus-5-5", "effort": "" }')" > "$tmp/fullid.json"
set +e; out=$(bash "$V" "$tmp/fullid.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "a full model id in a role: expected exit code 1, got $rc: $out"
printf '%s\n' "$out" | grep -E '^error: roles\.codeReviewer\.model:' >/dev/null || fail "a full model id in a role: no error on roles.codeReviewer.model in: $out"
for alias in sonnet opus haiku fable; do
  check "alias $alias in a role" "$(edit "$ex" '"tester": { "model": "sonnet", "effort": "" }' "\"tester\": { \"model\": \"$alias\", \"effort\": \"\" }")" 0 "" "0 errors, 0 warnings"
done

echo "== the reviewer pairing"
SW='"specWriter": { "model": "opus", "effort": "" }'; SR='"specReviewer": { "model": "opus", "effort": "" }'
CR='"codeReviewer": { "model": "opus", "effort": "" }'; RK='"ranking": ["haiku", "sonnet", "opus", "fable"]'
bare='{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"}'
check "reviewer stronger" "$(edit "$ex" "$SW" '"specWriter": { "model": "sonnet", "effort": "" }')" 0 "" "0 errors, 0 warnings"
check "code reviewer stronger" "$(edit "$ex" "$CR" '"codeReviewer": { "model": "fable", "effort": "" }')" 0 "" "0 errors, 0 warnings"
same=$(edit "$(edit "$ex" "$RK" '"ranking": ["haiku", "sonnet=opus", "fable"]')" "$SR" '"specReviewer": { "model": "sonnet", "effort": "" }')
check "same level in one entry" "$same" 0 "" "0 errors, 0 warnings"
check "spec reviewer below spec writer" "$(edit "$ex" "$SR" '"specReviewer": { "model": "sonnet", "effort": "" }')" 1 "" \
  'error: roles.specReviewer.model: specReviewer on "sonnet" ranks below specWriter on "opus"' "1 error, 0 warnings"
# two errors on one path sort by their text: fixer before implementer
printf '%s\n' "$(edit "$ex" "$CR" '"codeReviewer": { "model": "haiku", "effort": "" }')" > "$tmp/pair2.json"
set +e; out=$(bash "$V" "$tmp/pair2.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "code reviewer below two producers: expected exit code 1, got $rc"
want=$'error: roles.codeReviewer.model: codeReviewer on "haiku" ranks below fixer on "opus"\nerror: roles.codeReviewer.model: codeReviewer on "haiku" ranks below implementer on "opus"\n2 errors, 0 warnings'
got=$(printf '%s\n' "$out" | tail -n +2)
[ "$got" = "$want" ] || fail "code reviewer below two producers: wrong lines or order. Got:
$got
Wanted:
$want"
nosonnet='"ranking": ["haiku", "opus", "fable"]'
unr=$(edit "$(edit "$ex" "$RK" "$nosonnet")" "$SR" '"specReviewer": { "model": "sonnet", "effort": "" }')
check "unranked reviewer" "$unr" 0 "" 'warning: roles.specReviewer.model: model "sonnet" is not in models.ranking, so specReviewer cannot be compared' "0 errors, 1 warning"
check "unranked reviewer strict" "$unr" 1 "--strict" 'warning: roles.specReviewer.model: model "sonnet" is not in models.ranking, so specReviewer cannot be compared'
check "unranked producer" "$(edit "$(edit "$ex" "$RK" "$nosonnet")" '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }' '"implementer": { "model": "sonnet", "effort": "", "criteriaPerLaunch": 1 }')" 0 "" \
  'warning: roles.implementer.model: model "sonnet" is not in models.ranking, so implementer cannot be compared' "0 errors, 1 warning"
check "tester and worker are not compared" "$(edit "$(edit "$ex" "$RK" '"ranking": ["sonnet", "opus", "fable"]')" '"tester": { "model": "sonnet", "effort": "" }' '"tester": { "model": "haiku", "effort": "" }')" 0 "" "0 errors, 0 warnings"
check "defaults fill a missing role" "$bare"',"roles":{"specReviewer":{"model":"sonnet"}}}' 1 "" \
  'error: roles.specReviewer.model: specReviewer on "sonnet" ranks below specWriter on "opus"' "1 error, 0 warnings"
check "an empty model takes the default" "$(edit "$ex" "$SR" '"specReviewer": { "model": "", "effort": "" }')" 0 "" "0 errors, 0 warnings"
check "the keys are absent" "$bare}" 0 "" "0 errors, 0 warnings"
printf '%s\n' "$(edit "$ex" "$RK" '"ranking": ["haiku", "fable"]')" > "$tmp/norank.json"
set +e; out=$(bash "$V" "$tmp/norank.json" 2>&1); rc=$?; set -e
[ "$rc" = 0 ] || fail "a ranking without the default models: expected exit code 0, got $rc"
want=$'warning: roles.codeReviewer.model: model "opus" is not in models.ranking, so codeReviewer cannot be compared\nwarning: roles.fixer.model: model "opus" is not in models.ranking, so fixer cannot be compared\nwarning: roles.implementer.model: model "opus" is not in models.ranking, so implementer cannot be compared\nwarning: roles.specReviewer.model: model "opus" is not in models.ranking, so specReviewer cannot be compared\nwarning: roles.specWriter.model: model "opus" is not in models.ranking, so specWriter cannot be compared\n0 errors, 5 warnings'
got=$(printf '%s\n' "$out" | tail -n +2)
[ "$got" = "$want" ] || fail "a ranking without the default models: wrong lines or order. Got:
$got
Wanted:
$want"
check "a bad ranking gives only its own error" "$(edit "$ex" "$RK" '"ranking": "opus"')" 1 "" "error: models.ranking: expected array, got string" "1 error, 0 warnings"

echo "== the effort of a role (iteration 77)"
T='"tester": { "model": "sonnet", "effort": "" }'
for lv in low medium high xhigh max; do
  check "effort $lv in a role" "$(edit "$ex" "$T" "\"tester\": { \"model\": \"sonnet\", \"effort\": \"$lv\" }")" 0 "" "0 errors, 0 warnings"
done
check "effort strict" "$(edit "$ex" "$T" '"tester": { "model": "sonnet", "effort": "max" }')" 0 "--strict" "0 errors, 0 warnings"
check "an empty effort is not set" "$ex" 0 "" "0 errors, 0 warnings"
EP='error: roles.%s.effort: must match the pattern ^(low|medium|high|xhigh|max)?$, got "%s"'
# shellcheck disable=SC2059
check "effort outside the set" "$(edit "$ex" '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }' '"implementer": { "model": "opus", "effort": "huge", "criteriaPerLaunch": 1 }')" 1 "" "$(printf "$EP" implementer huge)" "1 error, 0 warnings"
# shellcheck disable=SC2059
check "effort in another case" "$(edit "$ex" "$CR" '"codeReviewer": { "model": "opus", "effort": "High" }')" 1 "" "$(printf "$EP" codeReviewer High)"
# shellcheck disable=SC2059
check "effort with a trailing space" "$(edit "$ex" "$T" '"tester": { "model": "sonnet", "effort": "high " }')" 1 "" "$(printf "$EP" tester 'high ')"
check "effort not a string" "$(edit "$ex" '"worker": { "model": "haiku", "effort": "" }' '"worker": { "model": "haiku", "effort": 3 }')" 1 "" "error: roles.worker.effort: expected string, got integer"
check "effort is not compared" "$(edit "$(edit "$ex" "$SW" '"specWriter": { "model": "opus", "effort": "max" }')" "$SR" '"specReviewer": { "model": "opus", "effort": "low" }')" 0 "" "0 errors, 0 warnings"
check "a weak model with a high effort still ranks below" "$(edit "$ex" "$CR" '"codeReviewer": { "model": "haiku", "effort": "max" }')" 1 "" \
  'error: roles.codeReviewer.model: codeReviewer on "haiku" ranks below fixer on "opus"' 'error: roles.codeReviewer.model: codeReviewer on "haiku" ranks below implementer on "opus"'

echo "== the criteria per implementer launch (iteration 122, #549)"
IM='"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }'
for v in 1 3 6; do
  check "criteriaPerLaunch $v" "$(edit "$ex" "$IM" "\"implementer\": { \"model\": \"opus\", \"effort\": \"\", \"criteriaPerLaunch\": $v }")" 0 "--strict" "0 errors, 0 warnings"
done
check "criteriaPerLaunch 0" "$(edit "$ex" "$IM" '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 0 }')" 1 "" \
  "error: roles.implementer.criteriaPerLaunch: must be at least 1, got 0"
check "criteriaPerLaunch absent" "$(edit "$ex" "$IM" '"implementer": { "model": "opus", "effort": "" }')" 0 "--strict" "0 errors, 0 warnings"

echo "== the session of the driver (iteration 108, #535)"
# with_session <session object text>: the example with its unattended line replaced, whether or not the example holds a session
with_session() { printf '%s\n' "$ex" | sed "s/^  \"unattended\": .*\$/  \"unattended\": { \"maxMinutes\": 240, \"session\": $1 },/"; }
for sess in '{ "model": "sonnet", "effort": "low" }' '{ "model": "claude-opus-5-5", "effort": "max" }' '{ "model": "", "effort": "" }'; do
  check "session model and effort valid ($sess)" "$(with_session "$sess")" 0 "" "0 errors, 0 warnings"
done
check "session model not a model" "$(with_session '{ "model": "Sonnet" }')" 1 "" \
  'error: unattended.session.model: must match the pattern ^(sonnet|opus|haiku|fable|claude-.*)?$, got "Sonnet"'
check "session effort outside the set" "$(with_session '{ "effort": "huge" }')" 1 "" \
  'error: unattended.session.effort: must match the pattern ^(low|medium|high|xhigh|max)?$, got "huge"'
check "session effort not a string" "$(with_session '{ "effort": 3 }')" 1 "" "error: unattended.session.effort: expected string, got integer"

echo "== the notes file (iteration 137, #170)"
# notes.file is a known string, also empty (the notes are off); a number is an error that names the key
notes_cfg() { printf '{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"},"notes":{"file":%s}}' "$1"; }
for v in '".git/nightmill/notes.md"' '""'; do
  check "notes.file $v" "$(notes_cfg "$v")" 0 "--strict" "0 errors, 0 warnings"
done
check "notes.file a number" "$(notes_cfg 3)" 1 "" "error: notes.file: expected string, got integer" "1 error, 0 warnings"

echo "== approval.required (iteration 142, #522)"
approval_cfg() { printf '{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"},"approval":{"required":%s}}' "$1"; }
for v in false true; do
  check "approval.required $v" "$(approval_cfg "$v")" 0 "--strict" "0 errors, 0 warnings"
done
check "approval.required a string" "$(approval_cfg '"no"')" 1 "" "error: approval.required: expected boolean, got string" "1 error, 0 warnings"

echo "== enum and closed objects, with a schema of their own"
mini="$tmp/mini.schema.json"
printf '%s\n' '{"type":"object","additionalProperties":false,"required":["mode"],"properties":{"mode":{"type":"string","enum":["fast","slow"]}}}' > "$mini"
printf '%s\n' '{"mode":"medium","extra":1}' > "$tmp/mini.json"
set +e; out=$(bash "$V" --schema "$mini" "$tmp/mini.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "enum: expected exit code 1, got $rc"
for l in 'error: extra: unknown key is not allowed' 'error: mode: must be one of: fast, slow, got "medium"' '2 errors, 0 warnings'; do
  printf '%s\n' "$out" | grep -xF -- "$l" >/dev/null || fail "enum: missing the line '$l' in: $out"
done
printf '%s\n' '{"mode":"fast"}' > "$tmp/mini.json"
bash "$V" --schema "$mini" "$tmp/mini.json" >/dev/null || fail "enum: a valid value was refused"

echo "== verification.platform is windows, unix or all"
# the key is in the schema (iteration 56): a known value is clean even with --strict, any other value is an enum error on the key
plat_cfg() { printf '{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true","platform":%s}}' "$1"; }
for plat in windows unix all; do
  check "platform $plat" "$(plat_cfg "\"$plat\"")" 0 "--strict" "0 errors, 0 warnings"
done
check "platform linux" "$(plat_cfg '"linux"')" 1 "" 'error: verification.platform: must be one of: all, windows, unix, got "linux"' "1 error, 0 warnings"
check "platform a number" "$(plat_cfg 3)" 1 "" "error: verification.platform: expected string, got integer"

echo "== git.mergeFlags must contain --auto and never --admin"
MF='"mergeFlags": "--auto --squash"'
check "merge flags without auto" "$(edit "$ex" "$MF" '"mergeFlags": "--squash"')" 1 "" \
  'error: git.mergeFlags: must match the pattern ^(.* )?--auto( .*)?$, got "--squash"'
check "merge flags with admin" "$(edit "$ex" "$MF" '"mergeFlags": "--auto --admin --squash"')" 1 "" \
  'error: git.mergeFlags: must not match the pattern ^(.* )?--admin(( |=).*)?$, got "--auto --admin --squash"'
check "merge flags admin and no auto" "$(edit "$ex" "$MF" '"mergeFlags": "--admin --squash"')" 1 "" \
  'error: git.mergeFlags: must match the pattern ^(.* )?--auto( .*)?$, got "--admin --squash"' \
  'error: git.mergeFlags: must not match the pattern ^(.* )?--admin(( |=).*)?$, got "--admin --squash"' "2 errors, 0 warnings"
check "merge flags in the other order" "$(edit "$ex" "$MF" '"mergeFlags": "--squash --auto"')" 0 "" "0 errors, 0 warnings"
check "merge flags with a longer word" "$(edit "$ex" "$MF" '"mergeFlags": "--auto --administrator"')" 0 "" "0 errors, 0 warnings"
check "merge flags admin with a value" "$(edit "$ex" "$MF" '"mergeFlags": "--admin=true --auto"')" 1 "" \
  'error: git.mergeFlags: must not match the pattern ^(.* )?--admin(( |=).*)?$, got "--admin=true --auto"'
check "merge flags an integer" "$(edit "$ex" "$MF" '"mergeFlags": 3')" 1 "" "error: git.mergeFlags: expected string, got integer" "1 error, 0 warnings"

echo "== pattern and not, with a schema of their own"
pat="$tmp/pat.schema.json"
printf '%s\n' '{"type":"object","properties":{"a":{"type":"string","pattern":"^a"},"b":{"type":"string","not":{"pattern":"b$"}}}}' > "$pat"
printf '%s\n' '{"a":"b","b":"ab"}' > "$tmp/pat.json"
set +e; out=$(bash "$V" --schema "$pat" "$tmp/pat.json" 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "pattern: expected exit code 1, got $rc: $out"
for l in 'error: a: must match the pattern ^a, got "b"' 'error: b: must not match the pattern b$, got "ab"' '2 errors, 0 warnings'; do
  printf '%s\n' "$out" | grep -xF -- "$l" >/dev/null || fail "pattern: missing the line '$l' in: $out"
done
printf '%s\n' '{"a":"ab","b":"ba"}' > "$tmp/pat.json"
bash "$V" --schema "$pat" "$tmp/pat.json" >/dev/null || fail "pattern: valid values were refused"

echo "== --base reads the configuration on origin/HEAD"
bgit() { git -C "$tmp/brepo" -c user.name=t -c user.email=t@example.invalid "$@"; }
git init -q --bare "$tmp/borigin.git"
git init -q -b main "$tmp/brepo"
mkdir -p "$tmp/brepo/.claude"
printf '%s\n' "$(edit "$ex" "$MF" '"mergeFlags": "--squash"')" > "$tmp/brepo/.claude/nightmill.json"
bgit add -A; bgit commit -qm base
bgit remote add origin "$tmp/borigin.git"; bgit push -q origin main
bgit remote set-head origin main
printf '%s\n' "$ex" > "$tmp/brepo/.claude/nightmill.json"
set +e; out=$(cd "$tmp/brepo" && bash "$V" --base 2>&1); rc=$?; set -e
[ "$rc" = 1 ] || fail "--base: expected exit code 1, got $rc: $out"
printf '%s\n' "$out" | grep -F 'validating origin/HEAD:.claude/nightmill.json against ' >/dev/null || fail "--base: no header naming origin/HEAD: $out"
printf '%s\n' "$out" | grep -xF 'error: git.mergeFlags: must match the pattern ^(.* )?--auto( .*)?$, got "--squash"' >/dev/null || fail "--base: the base config was not read: $out"
set +e; out=$(cd "$tmp/brepo" && bash "$V" .claude/nightmill.json 2>&1); rc=$?; set -e
[ "$rc" = 0 ] || fail "the file argument reads the working tree: expected exit code 0, got $rc: $out"
set +e; out=$(cd "$tmp/brepo" && bash "$V" --base .claude/nightmill.json 2>&1); rc=$?; set -e
[ "$rc" = 2 ] || fail "--base with a file: expected exit code 2, got $rc: $out"
git -C "$tmp/brepo" remote set-head origin --delete >/dev/null
set +e; out=$(cd "$tmp/brepo" && bash "$V" --base 2>&1); rc=$?; set -e
[ "$rc" = 2 ] || fail "--base without origin/HEAD: expected exit code 2, got $rc: $out"
case "$out" in *"run git remote set-head origin --auto once"*) ;; *) fail "--base without origin/HEAD: no set-head line: $out" ;; esac

echo "== usage errors exit 2"
set +e; err=$(bash "$V" "$tmp/does-not-exist.json" 2>&1 >/dev/null); rc=$?; set -e
[ "$rc" = 2 ] || fail "missing file: expected exit code 2, got $rc"
case "$err" in *"does-not-exist.json"*) ;; *) fail "missing file: the message does not name the path: $err" ;; esac
set +e; bash "$V" --no-such-option "$tmp/case1.json" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" = 2 ] || fail "unknown option: expected exit code 2, got $rc"

echo "== this repository's own config passes with --strict"
bash "$V" --strict "$here/.claude/nightmill.json" >/dev/null || fail "the repository's own config does not validate"

echo "== the lint notices a schema keyword the validator does not support"
# Only the section runs (--schema-keywords), on a copy that holds only what it reads (#631). On a failure of the
# unchanged copy the lint's FAIL: lines (else its whole output) follow, so a CI log names the rule (#217).
cp_dir="$tmp/repocopy"
for f in tests/lint.sh schema/nightmill.schema.json scripts/lib/json.awk; do
  mkdir -p "$cp_dir/$(dirname "$f")"; cp "$here/$f" "$cp_dir/$f"
done
if ! out=$(cd "$cp_dir" && bash tests/lint.sh --schema-keywords 2>&1); then
  fail "the lint fails on an unchanged copy of the repository
$(printf '%s\n' "$out" | grep 'FAIL:' || printf '%s\n' "$out")"
fi
awk '/^  "title":/ && !d { print "  \"format\": \"x\","; d = 1 } { print }' "$cp_dir/schema/nightmill.schema.json" > "$tmp/s.tmp"
mv "$tmp/s.tmp" "$cp_dir/schema/nightmill.schema.json"
set +e
out=$(cd "$cp_dir" && bash tests/lint.sh --schema-keywords 2>&1); rc=$?
set -e
[ "$rc" = 1 ] || fail "the lint did not fail with exit 1 on a schema with a format keyword (exit $rc): $out"
case "
$out
" in *"
== schema keywords are supported
"*) ;; *) fail "the lint did not run its schema keyword section: $out" ;; esac
case "
$out
" in *'
FAIL: schema/nightmill.schema.json uses "format", which scripts/validate-config.* does not support
'*) ;; *) fail "the lint did not name the keyword: $out" ;; esac

echo "== the lint notices a role the workflow skill does not name"
# Only the section runs (--agent-roles), on a copy that holds only what it reads (#631).
cp_dir2="$tmp/repocopy2"
for f in tests/lint.sh skills/workflow/roles.md agents/worker.md schema/nightmill.schema.json scripts/lib/json.sh scripts/lib/json.awk; do
  mkdir -p "$cp_dir2/$(dirname "$f")"; cp "$here/$f" "$cp_dir2/$f"
done
if ! out=$(cd "$cp_dir2" && bash tests/lint.sh --agent-roles 2>&1); then
  fail "the lint fails on an unchanged copy of the repository
$(printf '%s\n' "$out" | grep 'FAIL:' || printf '%s\n' "$out")"
fi
sed 's/fixer/fix-er/g' "$cp_dir2/skills/workflow/roles.md" > "$tmp/w.tmp" && mv "$tmp/w.tmp" "$cp_dir2/skills/workflow/roles.md"
set +e
out=$(cd "$cp_dir2" && bash tests/lint.sh --agent-roles 2>&1); rc=$?
set -e
[ "$rc" = 1 ] || fail "the lint did not fail with exit 1 on a workflow skill without the fixer role (exit $rc): $out"
case "
$out
" in *"
== agent roles are defined in the workflow skill
"*) ;; *) fail "the lint did not run its agent role section: $out" ;; esac
case "
$out
" in *"
FAIL: skills/workflow/roles.md does not name the role fixer
"*) ;; *) fail "the lint did not name the role: $out" ;; esac

echo "== the runner keys (iteration 156, #734)"
grep -q '"runner"' <<<"$ex" || fail "the example config has no \"runner\" object"
check "example with the runner keys" "$ex" 0 "--strict" "0 errors, 0 warnings"
runner_cfg() { printf '{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"},"runner":%s}' "$1"; }
check "runner keys" "$(runner_cfg '{"kind":"container","tool":"podman","image":"alpine:3.20.3","hosts":["registry.npmjs.org","*.example.com"]}')" 0 "--strict" "0 errors, 0 warnings"
check "runner none, nothing else" "$(runner_cfg '{"kind":"none"}')" 0 "--strict" "0 errors, 0 warnings"
check "runner kind vm" "$(runner_cfg '{"kind":"vm"}')" 1 "" 'error: runner.kind: must be one of: none, container, got "vm"' "1 error, 0 warnings"
check "runner tool lxc" "$(runner_cfg '{"tool":"lxc"}')" 1 "" 'error: runner.tool: must be one of: docker, podman, got "lxc"' "1 error, 0 warnings"
check "runner image a number" "$(runner_cfg '{"image":3}')" 1 "" "error: runner.image: expected string, got integer"
check "runner hosts a string" "$(runner_cfg '{"hosts":"a.example.com"}')" 1 "" "error: runner.hosts: expected array, got string"
for h in '-x.com' 'a b' 'localhost' 'a..com' '*.com.' '**.example.com' 'x.com/path' ''; do
  printf '%s\n' "$(runner_cfg "{\"hosts\":[\"$h\"]}")" > "$tmp/runner-host.json"
  set +e; out=$(bash "$V" "$tmp/runner-host.json" 2>&1); rc=$?; set -e
  [ "$rc" = 1 ] || fail "runner host '$h': expected exit code 1, got $rc: $out"
  case $out in *"error: runner.hosts[0]"*) ;; *) fail "runner host '$h': no error names runner.hosts[0]: $out" ;; esac
done

echo "VALIDATE OK"
