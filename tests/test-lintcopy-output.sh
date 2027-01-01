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
# Time: no copy of the whole repository and no full lint; section runs on small copies (four cut-out blocks, three modes
# each, under a bash shim); one whole nested script (test-spec-template.sh, under a bash shim);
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

# Regression test for #217 and #631: the lint-on-a-copy cases of the smoke tests run only the lint section they test, on a
# copy that holds only the files that section reads, and each still fails when its section stops noticing the defect.
# A shim named bash, first on the PATH, logs every call of tests/lint.sh (its arguments and the files under the directory
# it runs in, sorted) and acts by NM_MODE: real passes the call to the real bash, pass prints a passing stand-in lint,
# fail prints a failing stand-in lint (one FAIL: line, exit 1). Every other call goes to the real bash.
real_bash=$(command -v bash)
modeshim="$tmp/modeshim"; mkdir -p "$modeshim"
cat > "$modeshim/bash" <<'SHIM'
#!@REAL@
case "${1:-}" in
  tests/lint.sh|*/tests/lint.sh)
    n=$(ls "@LOGDIR@" | wc -l | tr -d ' ')
    { echo "${*:2}"; find . -type f | sort; } > "@LOGDIR@/call-$n"
    case "${NM_MODE:-real}" in
      pass) echo "== stand-in"; echo "LINT OK"; exit 0 ;;
      fail) echo "== a section that passes"; echo "ok: a line that is no FAIL line"
            echo "FAIL: ./lintcopy-broken.json does not parse"; exit 1 ;;
    esac ;;
esac
exec "@REAL@" "$@"
SHIM

# run_block <smoke script> <title after 'the lint notices '> <mode>: cuts the case out of the script (from its echo line
# to the next line that starts with echo "), runs it with here = the real checkout; sets blk_out, blk_rc and blk_log.
run_block() {
  local s=$1 title=$2 mode=$3 d
  d="$tmp/run-$s-$mode-$RANDOM"
  blk_cut=/dev/null
  mkdir -p "$d"; blk_log="$d/log"; mkdir -p "$blk_log"
  sed -e "s|@REAL@|$real_bash|g" -e "s|@LOGDIR@|$blk_log|g" "$modeshim/bash" > "$d/bash"
  mkdir -p "$d/bin"; mv "$d/bash" "$d/bin/bash"; chmod +x "$d/bin/bash"
  awk -v t="echo \"== the lint notices $title\"" '$0 == t && !done { p = 1; print; next } p && /^echo "/ { p = 0; done = 1 } p { print }' "$here/tests/$s" > "$d/block.cut"
  if [ ! -s "$d/block.cut" ] || ! grep -qF 'the lint fails on an unchanged copy of the repository' "$d/block.cut"; then
    blk_rc=99; blk_out="FAIL: tests/$s has no lint-on-a-copy case '$title' holding 'the lint fails on an unchanged copy of the repository', so this test proves nothing"
    return
  fi
  blk_cut="$d/block.cut"
  { printf 'set -euo pipefail\nhere=%q\ntmp=%q\n' "$here" "$d/work"
    awk '/^fail\(\) / { print; exit }' "$here/tests/$s"
    cat "$d/block.cut"
    printf 'exit 0\n'; } > "$d/block.sh"
  mkdir -p "$d/work"
  set +e
  blk_out=$(cd "$d/work" && NM_MODE=$mode PATH="$d/bin:$PATH" bash "$d/block.sh" 2>&1); blk_rc=$?
  set -e
}
files_of() { # files_of <file>...: the sorted list of ./-paths
  printf './%s\n' "$@" | sort
}
check_block() { # check_block <script> <title> <name> <files of the copy...>
  local s=$1 title=$2 name=$3; shift 3
  local want; want=$(files_of "$@")
  run_block "$s" "$title" real
  if [ "$blk_rc" != 0 ]; then echo "FAIL: $name ($s): the case fails on the real lint (exit $blk_rc): $(printf '%s\n' "$blk_out" | tail -n 5)"; bad=1
  else
    local calls; calls=$(ls "$blk_log" | wc -l | tr -d ' ')
    if [ "$calls" -lt 2 ]; then echo "FAIL: $name ($s): $calls logged calls of tests/lint.sh, 2 expected (unchanged and broken copy)"; bad=1; fi
    local f
    for f in "$blk_log"/call-*; do
      [ -e "$f" ] || continue
      if [ -z "$(head -n 1 "$f")" ]; then echo "FAIL: $name ($s): a call of tests/lint.sh runs the whole lint (no section flag)"; bad=1; fi
      if [ "$(tail -n +2 "$f")" != "$want" ]; then
        echo "FAIL: $name ($s): the copy holds other files than the section reads: $(tail -n +2 "$f" | tr '\n' ' ')(wanted: $(printf '%s' "$want" | tr '\n' ' '))"; bad=1
      fi
    done
  fi
  run_block "$s" "$title" pass
  if [ "$blk_rc" = 0 ]; then echo "FAIL: $name ($s): the case passes although the section notices nothing (a lint that always passes)"; bad=1; fi
  run_block "$s" "$title" fail
  if [ "$blk_rc" = 0 ]; then echo "FAIL: $name ($s): the case passes although the lint fails on its unchanged copy"; bad=1
  else
    case "$blk_out" in *"the lint fails on an unchanged copy of the repository"*) ;; *)
      echo "FAIL: $name ($s): the case did not report 'the lint fails on an unchanged copy of the repository': $blk_out"; bad=1 ;; esac
    case "$blk_out" in *"FAIL: ./lintcopy-broken.json does not parse"*) ;; *)
      echo "FAIL: $name ($s): the case hides the lint's FAIL lines when the lint fails on its copy: $blk_out"; bad=1 ;; esac
  fi
  if grep -qE '(^|[^a-z])tar( |$)|cp -R|cp -r' "$blk_cut"; then echo "FAIL: $name ($s): the case copies the repository with tar or cp -R"; bad=1; fi
}

check_block smoke-validate.sh 'a schema keyword the validator does not support' schema-keyword-case \
  tests/lint.sh schema/nightmill.schema.json scripts/lib/json.awk
check_block smoke-validate.sh 'a role the workflow skill does not name' role-case \
  tests/lint.sh skills/workflow/roles.md agents/worker.md schema/nightmill.schema.json scripts/lib/json.sh scripts/lib/json.awk
check_block smoke-release.sh 'versions that disagree' versions-case \
  tests/lint.sh .claude-plugin/plugin.json CHANGELOG.md README.md
check_block smoke-status.sh 'a status script that changes the board' status-script-case \
  tests/lint.sh skills/status/SKILL.md scripts/status.sh scripts/lib/status.awk tests/smoke-status.sh README.md

# No smoke script or spec test copies the repository with tar any more (#631).
for f in smoke-validate.sh smoke-release.sh smoke-status.sh test-spec-template.sh; do
  if grep -qF 'tar -cf' "$here/tests/$f"; then echo "FAIL: tests/$f still copies the repository with tar -cf (#631)"; bad=1; fi
done

# Criterion 1 of #631: tests/lint.sh runs the sections it is told to, once each, in the full run's order.
sc="$tmp/sections"
mk() { # mk <dir> <file>...: a copy that holds only these files of the checkout
  local d=$1 f; shift
  for f in "$@"; do mkdir -p "$d/$(dirname "$f")"; cp "$here/$f" "$d/$f"; done
}
mk "$sc/ka" tests/lint.sh schema/nightmill.schema.json scripts/lib/json.awk scripts/lib/json.sh skills/workflow/roles.md agents/worker.md
mk "$sc/rel" tests/lint.sh .claude-plugin/plugin.json CHANGELOG.md README.md
mk "$sc/st" tests/lint.sh skills/status/SKILL.md scripts/status.sh scripts/lib/status.awk tests/smoke-status.sh README.md
mk "$sc/bare" tests/lint.sh
run_flags() { # run_flags <dir> <flag>...: stdout in flag_out, exit status in flag_rc
  local d=$1; shift
  set +e
  flag_out=$(cd "$d" && bash tests/lint.sh "$@" 2>/dev/null); flag_rc=$?
  set -e
}
expect_headers() { # expect_headers <name> <dir> <headers, | separated> <flag>...
  local name=$1 d=$2 want=$3; shift 3
  run_flags "$d" "$@"
  local got; got=$(printf '%s\n' "$flag_out" | grep '^== ' | tr '\n' '|')
  if [ "$flag_rc" != 0 ] || [ "$got" != "$want" ] || [ "$(printf '%s\n' "$flag_out" | tail -n 1)" != "LINT OK" ]; then
    echo "FAIL: lint $name: exit $flag_rc, headers '$got' (wanted '$want'), last line '$(printf '%s\n' "$flag_out" | tail -n 1)'"; bad=1
  fi
}
H_SK='== schema keywords are supported|'; H_AR='== agent roles are defined in the workflow skill|'
expect_headers "--agent-roles --schema-keywords" "$sc/ka" "$H_SK$H_AR" --agent-roles --schema-keywords
expect_headers "--schema-keywords --agent-roles" "$sc/ka" "$H_SK$H_AR" --schema-keywords --agent-roles
expect_headers "--agent-roles --agent-roles" "$sc/ka" "$H_AR" --agent-roles --agent-roles
expect_headers "--schema-keywords" "$sc/ka" "$H_SK" --schema-keywords
expect_headers "--agent-roles" "$sc/ka" "$H_AR" --agent-roles
expect_headers "--release-metadata" "$sc/rel" '== release metadata agrees|' --release-metadata
expect_headers "--status-wired" "$sc/st" '== status is wired|' --status-wired
run_flags "$sc/bare" --no-such-section
usage='usage: bash tests/lint.sh [--specs] [--words] [--release-metadata] [--schema-keywords] [--schema] [--role-defaults] [--agent-roles] [--status-wired] [--skills] [--event-record]'
set +e; flag_err=$(cd "$sc/bare" && bash tests/lint.sh --no-such-section 2>&1 >/dev/null); set -e
if [ "$flag_rc" != 2 ] || [ -n "$flag_out" ] || [ "$flag_err" != "$usage" ]; then
  echo "FAIL: lint --no-such-section: exit $flag_rc (wanted 2), stdout '$flag_out' (wanted none), stderr '$flag_err' (wanted the usage line)"; bad=1
fi
# With no flag the lint runs every section, not the flag dispatch: on a copy that holds only tests/lint.sh the full run
# stops early (a section fails on its missing files), but it must get as far as the inline sections after the first
# functions, in the full run's order: forbidden words first, then json, and the release metadata after the contributor
# files. A lint whose dispatch block runs with no flag (selecting nothing or everything at once) prints only the
# function sections, or only LINT OK, and fails here.
run_flags "$sc/bare"
bare_heads=$(printf '%s\n' "$flag_out" | { grep '^== ' || true; } | tr '\n' '|')
case "$bare_heads" in
  '== forbidden words|== json|'*'== contributor files are wired|== release metadata agrees|'*) ;;
  *) echo "FAIL: lint with no flag does not run the full run's sections in order (headers '$bare_heads'; wanted forbidden words, json, ..., contributor files are wired, release metadata agrees)"; bad=1 ;;
esac
case "$(printf '%s\n' "$flag_out" | tail -n 1)" in
  "LINT OK") echo "FAIL: lint with no flag on a copy that holds only tests/lint.sh prints LINT OK: it ran no real section"; bad=1 ;;
esac
# The full run calls every section function once, by a line that is only its name (the dispatch block does not count).
for fn in lint_specs lint_words lint_release_metadata lint_schema_keywords lint_schema lint_role_defaults lint_agent_roles lint_status_wired lint_skills; do
  c=$(grep -cx "$fn" "$here/tests/lint.sh" || true)
  if [ "$c" != 1 ]; then echo "FAIL: tests/lint.sh calls $fn in the full run $c times by a line of its own; 1 expected"; bad=1; fi
done
# Criterion 6 of #631: the Lint job and the check run the whole lint.
if ! grep -qxF '    lint) bash tests/lint.sh ;;' "$here/tests/check.sh"; then echo "FAIL: tests/check.sh does not run the whole lint in its lint step"; bad=1; fi
c=$(grep -cx '      - run: bash tests/lint.sh' "$here/.github/workflows/ci.yml" || true)
if [ "$c" != 2 ]; then echo "FAIL: .github/workflows/ci.yml runs the whole lint $c times; 2 expected (the Lint job and the macOS job)"; bad=1; fi

# Regression test for #280: tests/test-spec-template.sh took 5m16s in CI because its lint cases ran the whole
# tests/lint.sh once per scenario (a filled-in template, three faults, the exempt specs, ...). The cost is counted, not
# timed: a shim named bash, first on the PATH, logs every call of tests/lint.sh with its arguments and passes every
# call, logged or not, to the real bash unchanged. A call without an argument is a full lint run; the test may make at
# most one for all its cases (a call with an argument, or another script, runs only a part). It must still end well.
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
if [ "$full_runs" -gt 0 ]; then
  echo "FAIL: tests/test-spec-template.sh runs the whole lint $full_runs times; 0 for all its cases (#280, #631)"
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
