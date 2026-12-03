#!/usr/bin/env bash
# tests/test-lintcopy-output.sh - four regression pins of the smoke tests' lint copies and their cost:
# - #217: when the lint fails on the copy of the repository that a smoke test makes, the smoke test must print the lint's
#   FAIL: lines, not only its own failure line. The lint-on-a-copy block of smoke-status.sh and of smoke-release.sh is
#   cut out of the file with awk and run against a stand-in lint that fails with one FAIL: line.
# - #280: tests/test-spec-template.sh runs the whole lint at most once; it runs whole under a bash shim that counts.
# - #293 and #340: a lint copy of tests/smoke-check.sh runs neither the cases of tests/test-ci-parts.sh nor the
#   agreement cases and cost test. Its lint-ok copy is cut out with awk and run once under a cp shim and a bash shim
#   that count; a place count shows that every one of its lint copies runs the section the same way (lint_in), and a
#   control (the same copy without the guard NIGHTMILL_CI_PARTS_RULES_ONLY) shows that the counts see the regression.
# Not a smoke script: run it with `bash tests/test-lintcopy-output.sh`. Needs bash, git, tar, awk and sed.
# Time: no copy of the whole repository; one full lint (inside test-spec-template.sh); one whole nested script
# (test-spec-template.sh, under a bash shim); two cut-out blocks run against a stand-in lint (each tars only the stand-in);
# and two runs of one lint copy of tests/smoke-check.sh (with and without the guard), each one run of the lint section
# on one partial copy of the repository, under a cp shim and a second bash shim. The shims add one more process to every
# call of cp or bash under them. Made faster in iteration 104: the pins run cut-out blocks instead of whole scripts.
# Marked slow (iteration 62).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-test-lintcopy-output.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
unset UPDATE_STATUS_FIXTURES UPDATE_DASHBOARD_FIXTURES UPDATE_PANEL_FIXTURES NIGHTMILL_CHECK_STEPS
bad=0

# Regression test for #217. #217 is about what the smoke script prints when the lint fails on its copy, not about why the
# lint fails, so a stand-in lint does: it prints one passing section, one ok line and one FAIL: line, and exits 1.
standin="$tmp/standin"
mkdir -p "$standin/tests"
cat > "$standin/tests/lint.sh" <<'STANDIN'
#!/usr/bin/env bash
echo "== a section that passes"
echo "ok: a line that is no FAIL line"
echo "FAIL: ./lintcopy-broken.json does not parse"
exit 1
STANDIN

check_script() { # check_script <smoke script name>
  local s=$1 d="$tmp/run-$1" block="$tmp/block-$1.sh"
  mkdir -p "$d"
  # The block: the file's fail() line, and its lint-on-a-copy case from 'echo "== the lint notices' to the first 'fi'.
  awk '/^echo "== the lint notices / && !done { p = 1 } p { print } p && $0 == "fi" { p = 0; done = 1 }' "$here/tests/$s" > "$block.cut"
  if [ ! -s "$block.cut" ] || [ "$(tail -n 1 "$block.cut")" != "fi" ] \
    || ! grep -qF 'the lint fails on an unchanged copy of the repository' "$block.cut"; then
    echo "FAIL: tests/$s has no lint-on-a-copy case (from 'echo \"== the lint notices' to its 'fi'), so this test proves nothing"
    bad=1; return
  fi
  { printf 'set -euo pipefail\nhere=%q\ntmp=%q\n' "$standin" "$d"
    awk '/^fail\(\) / { print; exit }' "$here/tests/$s"
    cat "$block.cut"
    printf 'exit 0\n'; } > "$block"
  local out rc
  set +e
  out=$(cd "$d" && bash "$block" 2>&1); rc=$?
  set -e
  if [ "$rc" = 0 ]; then echo "FAIL: $s passed although the lint fails on its copy"; bad=1; return; fi
  case "$out" in *"the lint fails on an unchanged copy of the repository"*) ;; *)
    echo "FAIL: $s did not reach the lint-on-a-copy case, so this test proves nothing: $out"; bad=1; return ;; esac
  case "$out" in *"FAIL: ./lintcopy-broken.json does not parse"*) ;; *)
    echo "FAIL: $s hides the lint's FAIL lines when the lint fails on its copy: $out"; bad=1 ;; esac
}

check_script smoke-status.sh
check_script smoke-release.sh

# Regression test for #280: tests/test-spec-template.sh took 5m16s in CI because its lint cases ran the whole
# tests/lint.sh once per scenario (a filled-in template, three faults, the exempt specs, ...). The cost is counted, not
# timed: a shim named bash, first on the PATH, logs every call of tests/lint.sh with its arguments and passes every
# call, logged or not, to the real bash unchanged. A call without an argument is a full lint run; the test may make at
# most one for all its cases (a call with an argument, or another script, runs only a part). It must still end well.
real_bash=$(command -v bash)
shim="$tmp/shim"; lintlog="$tmp/lint-calls.log"
mkdir -p "$shim"; : > "$lintlog"; : > "$lintlog.out"
cat > "$shim/bash" <<'SHIM'
#!@REAL@
case "${1:-}" in
  tests/lint.sh|*/tests/lint.sh)
    echo "lint.sh ${*:2}" >> "@LOG@"
    if [ "$#" -gt 1 ]; then
      # a call with an argument: keep its stdout in a log too (the status is the real call's), stderr untouched
      "@REAL@" "$@" | tee -a "@LOG@.out"
      exit "${PIPESTATUS[0]}"
    fi ;;
esac
exec "@REAL@" "$@"
SHIM
sed -e "s|@REAL@|$real_bash|g" -e "s|@LOG@|$lintlog|g" "$shim/bash" > "$shim/bash.new" && mv "$shim/bash.new" "$shim/bash"
chmod +x "$shim/bash"
set +e
spec_out=$(cd "$here" && PATH="$shim:$PATH" bash tests/test-spec-template.sh 2>&1); spec_rc=$?
set -e
full_runs=$(awk '$0 == "lint.sh " { n++ } END { print n + 0 }' "$lintlog")
if [ "$spec_rc" != 0 ] || [ "$(printf '%s\n' "$spec_out" | tail -n 1)" != "SPEC TEMPLATE OK" ]; then
  echo "FAIL: tests/test-spec-template.sh did not end with SPEC TEMPLATE OK (exit $spec_rc), so its lint calls prove nothing: $(printf '%s\n' "$spec_out" | tail -n 5)"
  bad=1
fi
if [ "$full_runs" -gt 1 ]; then
  echo "FAIL: tests/test-spec-template.sh runs the whole lint $full_runs times; at most 1 for all its cases (#280)"
  bad=1
fi
# A call with an argument must run only the part it names: no section header but the spec one may appear in its output
# (a lint that ignores --specs and runs every section would print "== forbidden words" and the others).
part_runs=$(awk '$0 != "lint.sh " { n++ } END { print n + 0 }' "$lintlog")
other_sections=$(grep '^== ' "$lintlog.out" | grep -vxF '== specs follow the template' || true)
if [ "$part_runs" -lt 1 ]; then
  echo "FAIL: tests/test-spec-template.sh makes no call of tests/lint.sh with an argument, so the spec cases do not run the spec section alone (#280)"
  bad=1
elif ! grep -qxF '== specs follow the template' "$lintlog.out"; then
  echo "FAIL: no call of tests/lint.sh with an argument ran the spec section (#280)"
  bad=1
fi
if [ -n "$other_sections" ]; then
  echo "FAIL: a call of tests/lint.sh with an argument ran more than the spec section (#280): $(printf '%s\n' "$other_sections" | sort -u | head -n 3 | tr '\n' ';') ...)"
  bad=1
fi
# Regression test for #293: tests/smoke-check.sh ran the lint section "the check runs every smoke script" on about 11
# throwaway copies of the repository, and since iteration 55 that range holds the section "the CI parts are well formed"
# (until iteration 68 "the PowerShell job runs in parts"), which started tests/test-ci-parts.sh with its 18 cases (sed,
# awk and cp, slow under Git Bash) once per copy: the check of the lint copies took 10m22s and bounded part 3 of the
# parts. Regression test for #340: the lint copies of tests/smoke-check.sh (29 of them) ran the agreement cases and the
# agreement cost test each, which the lint step runs once: tests/smoke-check.sh took 20m32s in CI. They check the rules
# only now (NIGHTMILL_CI_PARTS_RULES_ONLY). The cost is counted, not timed. A shim named cp, first on the PATH, logs every
# cp whose destination is the scratch root of a case of tests/test-ci-parts.sh (each case starts with one: cp
# tests/check.sh <tmp>/case-<name>/tests/check.sh); a second shim, named bash, in the same folder, logs every call whose
# first argument ends in tests/test-lint-agreement-cases.sh or tests/test-lint-agreement-cost.sh. Both pass every call to
# the real command unchanged. The lint-ok copy of tests/smoke-check.sh is cut out of the file and run once: each
# lint_break case only edits its copy before it calls lint_in, so its counts are those of every copy (the place count
# pins that lint_in is the only place that runs the section). Bound: 0 case copies and 0 agreement calls. The control is
# the same copy without the guard: it must log the cases and the agreement calls, so the counts can see the regression.
real_cp=$(command -v cp)
cpshim="$tmp/cpshim"; cplog="$tmp/cp-calls.log"; agrlog="$tmp/agreement-calls.log"
mkdir -p "$cpshim"; : > "$cplog"; : > "$agrlog"
cat > "$cpshim/cp" <<SHIM
#!/bin/sh
for a in "\$@"; do
  case "\$a" in */nightmill-ci-parts.*/case-*/tests/check.sh) echo "\$a" >> "$cplog" ;; esac
done
exec "$real_cp" "\$@"
SHIM
chmod +x "$cpshim/cp"
cat > "$cpshim/bash" <<SHIM
#!/bin/sh
case "\${1:-}" in
  *tests/test-lint-agreement-cases.sh|*tests/test-lint-agreement-cost.sh) echo "\$1" >> "$agrlog" ;;
esac
exec "$real_bash" "\$@"
SHIM
chmod +x "$cpshim/bash"

places=$(grep -cF 'bash "$tmp/run-section.sh"' "$here/tests/smoke-check.sh" || true)
if [ "$places" != 1 ]; then
  echo "FAIL: tests/smoke-check.sh runs the lint section in $places places; 1 expected (lint_in), so one lint copy does not stand for all"
  bad=1
fi
ckblock="$tmp/block-smoke-check.cut"
awk '$0 == "echo \"== the lint: the check runs every smoke script\"" && !done { p = 1 } p { print } p && $0 == "rm -rf \"$tmp/lint-ok\"" { p = 0; done = 1 }' "$here/tests/smoke-check.sh" > "$ckblock"
nocopy="FAIL: tests/smoke-check.sh has no lint copy (from 'echo \"== the lint: the check runs every smoke script\"' to 'rm -rf \"\$tmp/lint-ok\"'), so this test proves nothing"
if [ ! -s "$ckblock" ] || [ "$(tail -n 1 "$ckblock")" != 'rm -rf "$tmp/lint-ok"' ] \
  || ! grep -qF 'lint_in()' "$ckblock" || ! grep -qF 'mkcopy()' "$ckblock"; then
  echo "$nocopy"
  bad=1
else
  # A copy without the guard is still run: it is the regression of #293 and #340, and the bounds below name it.
  if ! grep -qF 'export NIGHTMILL_CI_PARTS_RULES_ONLY=1' "$ckblock"; then echo "$nocopy"; bad=1; fi
  # The control's block: the same, with the guard taken out of the prelude that lint_in writes.
  awk '{ s = "export NIGHTMILL_CI_PARTS_RULES_ONLY=1\\n"; while ((i = index($0, s)) > 0) $0 = substr($0, 1, i - 1) substr($0, i + length(s)); print }' "$ckblock" > "$ckblock.control"
  run_copy() { # run_copy <block file> <name>: output and exit code of the lint copy, in copy_out and copy_rc
    local d="$tmp/$2"
    mkdir -p "$d"
    { printf 'set -euo pipefail\nhere=%q\ntmp=%q\n' "$here" "$d"
      awk '/^fail\(\) / { print; exit }' "$here/tests/smoke-check.sh"
      cat "$1"
      printf 'exit 0\n'; } > "$d.sh"
    set +e
    copy_out=$(cd "$here" && PATH="$cpshim:$PATH" bash "$d.sh" 2>&1); copy_rc=$?
    set -e
    rm -rf "$d"
  }
  run_copy "$ckblock" copy
  if [ "$copy_rc" != 0 ]; then
    echo "FAIL: the lint copy of tests/smoke-check.sh failed (exit $copy_rc), so its counts prove nothing: $(printf '%s\n' "$copy_out" | tail -n 5)"
    bad=1
  fi
  case_copies=$(wc -l < "$cplog" | tr -d ' ')
  agr_calls=$(wc -l < "$agrlog" | tr -d ' ')
  if [ "$case_copies" != 0 ]; then
    echo "FAIL: a lint copy of tests/smoke-check.sh runs the cases of tests/test-ci-parts.sh ($case_copies case copies); 0 expected (they run once, in the lint, #293)"
    bad=1
  fi
  if [ "$agr_calls" != 0 ]; then
    echo "FAIL: a lint copy of tests/smoke-check.sh starts the agreement cases or cost test $agr_calls times; 0 expected (the lint runs them once, #340)"
    bad=1
  fi
  if cmp -s "$ckblock" "$ckblock.control"; then
    echo "FAIL: the control could not remove NIGHTMILL_CI_PARTS_RULES_ONLY from lint_in, so the counts prove nothing"
    bad=1
  else
    : > "$cplog"; : > "$agrlog"
    run_copy "$ckblock.control" control
    ctl_copies=$(wc -l < "$cplog" | tr -d ' ')
    ctl_calls=$(wc -l < "$agrlog" | tr -d ' ')
    if [ "$ctl_copies" -lt 5 ] || [ "$ctl_calls" -lt 1 ]; then
      echo "FAIL: the lint copy without NIGHTMILL_CI_PARTS_RULES_ONLY logged $ctl_copies case copies and $ctl_calls agreement calls, so the counts prove nothing"
      bad=1
    fi
  fi
fi
[ "$bad" = 0 ] || exit 1
echo "LINTCOPY OUTPUT OK"
