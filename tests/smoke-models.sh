#!/usr/bin/env bash
# tests/smoke-models.sh - scripts/models.sh: the table of every agent role, its model, where the model comes from,
# its rank and whether its pairing holds. The defaults are printed and named, a reviewer below its producer and a
# model that is not in the ranking are flagged, tester and worker never are, an invalid ranking is reported, usage
# errors exit 2, nothing is changed, the verdict agrees with validate-config, and the default config is found from a
# subfolder and from a second worktree. Needs bash, awk and git, no jq.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-models.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
M="$here/scripts/models.sh"
V="$here/scripts/validate-config.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

ex=$(cat "$here/templates/nightmill.example.json")
bare='{"github":{"owner":"o","repo":"r","projectNumber":1},"maintainer":{"name":"M"},"verification":{"check":"true"}}'

# edit <text> <old> <new>: replace a piece of the text; the piece has to exist
edit() {
  case "$1" in *"$2"*) ;; *) fail "fixture: '$2' is not in the example" ;; esac
  printf '%s' "${1/"$2"/$3}"
}

declare -A DOES=(
  [specWriter]='writes the spec of a Ready story'
  [specReviewer]='reviews specWriter'
  [tester]='writes the failing tests before the code'
  [implementer]='writes the code of an Approved story'
  [codeReviewer]='reviews implementer and fixer'
  [fixer]='fixes a bug'
  [worker]='does mechanical, fully specified jobs'
  [retrospective]='reviews the code or the CI time'
  [session]='runs the steps of a driver run'
)

# table <role|model|from|rank|check[|effort]>...: the expected table, with the padding worked out here (an oracle written
# apart from the script): every column but the last as wide as its widest cell, two spaces between, no trailing space
table() {
  local r role model from rank check effort w1=4 w2=4 w3=5 w4=4 w5=4 w6=6 rows=("$@") has_session=
  # the session row (iteration 108, #535) is the last row; without one given, the session has no model and no effort
  for r in "$@"; do case "$r" in session\|*) has_session=1 ;; esac; done
  [ -n "$has_session" ] || rows+=('session|-|-|-|-')
  set -- "${rows[@]}"
  for r in "$@"; do
    IFS='|' read -r role model from rank check effort <<<"$r"; effort=${effort:-not set}
    (( ${#role} > w1 )) && w1=${#role}
    (( ${#DOES[$role]} > w2 )) && w2=${#DOES[$role]}
    (( ${#model} > w3 )) && w3=${#model}
    (( ${#from} > w4 )) && w4=${#from}
    (( ${#effort} > w6 )) && w6=${#effort}
    (( ${#rank} > w5 )) && w5=${#rank}
  done
  printf '%-*s  %-*s  %-*s  %-*s  %-*s  %-*s  %s\n' "$w1" role "$w2" does "$w3" model "$w4" from "$w6" effort "$w5" rank check | sed 's/ *$//'
  for r in "$@"; do
    IFS='|' read -r role model from rank check effort <<<"$r"; effort=${effort:-not set}
    printf '%-*s  %-*s  %-*s  %-*s  %-*s  %-*s  %s\n' "$w1" "$role" "$w2" "${DOES[$role]}" "$w3" "$model" "$w4" "$from" "$w6" "$effort" "$w5" "$rank" "$check" | sed 's/ *$//'
  done
}

i=0
# run <name> <config text> <expected output>: exit 0 and the whole output equal to the expected text
run() {
  local name=$1 text=$2 want=$3 f out rc
  i=$((i + 1))
  f="$tmp/case$i.json"
  printf '%s\n' "$text" > "$f"
  set +e; out=$(bash "$M" --config "$f" 2>&1); rc=$?; set -e
  [ "$rc" = 0 ] || fail "$name: expected exit code 0, got $rc: $out"
  [ "$out" = "$want" ] || fail "$name: wrong output. Got:
$out
Wanted:
$want"
}

DEF_ROWS=(
  'specWriter|opus|default|3|-' 'specReviewer|opus|default|3|ok' 'tester|sonnet|default|2|-'
  'implementer|opus|default|3|-' 'codeReviewer|opus|default|3|ok' 'fixer|opus|default|3|-' 'worker|haiku|default|1|-' 'retrospective|opus|default|3|-'
)
CFG_ROWS=(
  'specWriter|opus|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-'
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-'
)
RK_CFG='ranking: haiku < sonnet < opus < fable (config)'
SW='"specWriter": { "model": "opus", "effort": "" }'; SR='"specReviewer": { "model": "opus", "effort": "" }'
CR='"codeReviewer": { "model": "opus", "effort": "" }'; RK='"ranking": ["haiku", "sonnet", "opus", "fable"]'

echo "== no keys prints the defaults and says so"
want1=$(cat <<'EOF'
role           does                                      model   from     effort   rank  check
specWriter     writes the spec of a Ready story          opus    default  not set  3     -
specReviewer   reviews specWriter                        opus    default  not set  3     ok
tester         writes the failing tests before the code  sonnet  default  not set  2     -
implementer    writes the code of an Approved story      opus    default  not set  3     -
codeReviewer   reviews implementer and fixer             opus    default  not set  3     ok
fixer          fixes a bug                               opus    default  not set  3     -
worker         does mechanical, fully specified jobs     haiku   default  not set  1     -
retrospective  reviews the code or the CI time           opus    default  not set  3     -
session        runs the steps of a driver run            -       -        not set  -     -

ranking: haiku < sonnet < opus < fable (default)
pairings: ok
No role model and no ranking in the config: these are the defaults of the schema.
EOF
)
run "no keys" "$bare" "$want1"
[ "$(table "${DEF_ROWS[@]}")"$'\n\nranking: haiku < sonnet < opus < fable (default)\npairings: ok\nNo role model and no ranking in the config: these are the defaults of the schema.' = "$want1" ] || fail "fixture: the oracle table differs from the literal example"

echo "== a fully configured config"
run "example" "$ex" "$(table "${CFG_ROWS[@]}")"$'\n\n'"$RK_CFG"$'\npairings: ok'

echo "== a reviewer below its producer is flagged"
want3=$(cat <<'EOF'
role           does                                      model   from     effort   rank  check
specWriter     writes the spec of a Ready story          opus    config   not set  3     -
specReviewer   reviews specWriter                        sonnet  config   not set  2     BELOW specWriter
tester         writes the failing tests before the code  sonnet  default  not set  2     -
implementer    writes the code of an Approved story      opus    default  not set  3     -
codeReviewer   reviews implementer and fixer             opus    default  not set  3     ok
fixer          fixes a bug                               opus    default  not set  3     -
worker         does mechanical, fully specified jobs     haiku   default  not set  1     -
retrospective  reviews the code or the CI time           opus    default  not set  3     -
session        runs the steps of a driver run            -       -        not set  -     -

ranking: haiku < sonnet < opus < fable (default)
pairings: 1 below, 0 not ranked
EOF
)
case3="$bare"; case3=${case3%\}}',"roles":{"specWriter":{"model":"opus"},"specReviewer":{"model":"sonnet"}}}'
run "spec reviewer below" "$case3" "$want3"

echo "== the code reviewer below both producers"
case4=$(edit "$ex" "$CR" '"codeReviewer": { "model": "haiku", "effort": "" }')
run "code reviewer below" "$case4" "$(table 'specWriter|opus|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|haiku|config|1|BELOW implementer, fixer' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: 2 below, 0 not ranked'

echo "== a model that is not in the ranking is flagged"
case5a=$(edit "$ex" "$SR" '"specReviewer": { "model": "mystery", "effort": "" }')
run "unranked reviewer" "$case5a" "$(table 'specWriter|opus|config|3|-' 'specReviewer|mystery|config|-|NOT RANKED' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: 0 below, 1 not ranked'
case5b=$(edit "$ex" '"implementer": { "model": "opus", "effort": "", "criteriaPerLaunch": 1 }' '"implementer": { "model": "mystery", "effort": "", "criteriaPerLaunch": 1 }')
run "unranked producer" "$case5b" "$(table 'specWriter|opus|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-' \
  'implementer|mystery|config|-|NOT RANKED' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: 0 below, 1 not ranked'

echo "== tester and worker are never flagged"
run "tester and worker" "$(edit "$(edit "$ex" '"tester": { "model": "sonnet", "effort": "" }' '"tester": { "model": "haiku", "effort": "" }')" '"worker": { "model": "haiku", "effort": "" }' '"worker": { "model": "mystery", "effort": "" }')" \
  "$(table 'specWriter|opus|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|haiku|config|1|-' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|mystery|config|-|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: ok'

echo "== same level in one ranking entry"
same=$(edit "$(edit "$ex" "$RK" '"ranking": ["haiku", "sonnet", "opus=claude-opus-5-5", "fable"]')" "$SW" '"specWriter": { "model": "claude-opus-5-5", "effort": "" }')
run "same level" "$same" "$(table 'specWriter|claude-opus-5-5|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\nranking: haiku < sonnet < opus=claude-opus-5-5 < fable (config)\npairings: ok'

echo "== an empty model takes the default"
run "empty model" "$(edit "$ex" "$SR" '"specReviewer": { "model": "", "effort": "" }')" "$(table 'specWriter|opus|config|3|-' 'specReviewer|opus|default|3|ok' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: ok'

echo "== an invalid ranking"
run "invalid ranking" "$(edit "$ex" "$RK" '"ranking": "opus"')" "$(table 'specWriter|opus|config|-|-' 'specReviewer|opus|config|-|-' 'tester|sonnet|config|-|-' \
  'implementer|opus|config|-|-' 'codeReviewer|opus|config|-|-' 'fixer|opus|config|-|-' 'worker|haiku|config|-|-' 'retrospective|opus|config|-|-')"$'\n\nranking: invalid (needs a non-empty list; run validate-config)\npairings: not checked'

echo "== the effort of a role (iteration 77)"
# the effort column: <value> (config) when the key is a non-empty string, invalid (config) when it is not a string, not set otherwise
T='"tester": { "model": "sonnet", "effort": "" }'
run "effort from the config" "$(edit "$(edit "$ex" "$SW" '"specWriter": { "model": "opus", "effort": "high" }')" "$T" '"tester": { "model": "sonnet", "effort": "low" }')" \
  "$(table 'specWriter|opus|config|3|-|high (config)' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-|low (config)' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: ok'
run "effort not valid" "$(edit "$(edit "$ex" '"fixer": { "model": "opus", "effort": "" }' '"fixer": { "model": "opus", "effort": "huge" }')" '"worker": { "model": "haiku", "effort": "" }' '"worker": { "model": "haiku", "effort": 3 }')" \
  "$(table 'specWriter|opus|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-|huge (config)' 'worker|haiku|config|1|-|invalid (config)' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: ok'
only=${bare%\}}',"roles":{"tester":{"effort":"max"}}}'
out_only=$(printf '%s\n' "$only" > "$tmp/only.json"; bash "$M" --config "$tmp/only.json")
printf '%s\n' "$out_only" | grep -E '^tester +writes the failing tests before the code +sonnet +default +max \(config\) +2 +-$' >/dev/null || fail "effort only: the tester row is wrong in: $out_only"
grep -qxF 'No role model and no ranking in the config: these are the defaults of the schema.' <<<"$out_only" || fail "effort only: the defaults line is missing in: $out_only"
run "effort is not compared (same model)" "$(edit "$(edit "$ex" "$SW" '"specWriter": { "model": "opus", "effort": "max" }')" "$SR" '"specReviewer": { "model": "opus", "effort": "low" }')" \
  "$(table 'specWriter|opus|config|3|-|max (config)' 'specReviewer|opus|config|3|ok|low (config)' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|opus|config|3|ok' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: ok'
run "effort does not save a weak reviewer" "$(edit "$ex" "$CR" '"codeReviewer": { "model": "haiku", "effort": "max" }')" \
  "$(table 'specWriter|opus|config|3|-' 'specReviewer|opus|config|3|ok' 'tester|sonnet|config|2|-' \
  'implementer|opus|config|3|-' 'codeReviewer|haiku|config|1|BELOW implementer, fixer|max (config)' 'fixer|opus|config|3|-' 'worker|haiku|config|1|-' 'retrospective|opus|config|3|-')"$'\n\n'"$RK_CFG"$'\npairings: 2 below, 0 not ranked'

echo "== the session of the driver, the last row (iteration 108, #535)"
# unattended.session.model and .effort: the model with config when it is a non-empty string, - and - otherwise; the effort
# by the rule of the roles; the rank of the model; the check always -; never paired, never counted
with_session() { printf '%s\n' "$ex" | sed "s/^  \"unattended\": .*\$/  \"unattended\": { \"maxMinutes\": 240, \"session\": $1 },/"; }
run "session from the config" "$(with_session '{ "model": "sonnet", "effort": "low" }')" "$(table "${CFG_ROWS[@]}" 'session|sonnet|config|2|-|low (config)')"$'\n\n'"$RK_CFG"$'\npairings: ok'
run "session full name ranked" "$(edit "$(with_session '{ "model": "claude-opus-5-5", "effort": "" }')" "$RK" '"ranking": ["haiku", "sonnet", "opus=claude-opus-5-5", "fable"]')" \
  "$(table "${CFG_ROWS[@]}" 'session|claude-opus-5-5|config|3|-')"$'\n\nranking: haiku < sonnet < opus=claude-opus-5-5 < fable (config)\npairings: ok'
run "session not ranked" "$(with_session '{ "model": "claude-x-1", "effort": "" }')" "$(table "${CFG_ROWS[@]}" 'session|claude-x-1|config|-|-')"$'\n\n'"$RK_CFG"$'\npairings: ok'
allhaiku=${bare%\}}',"roles":{"specWriter":{"model":"haiku"},"specReviewer":{"model":"haiku"},"tester":{"model":"haiku"},"implementer":{"model":"haiku"},"codeReviewer":{"model":"haiku"},"fixer":{"model":"haiku"},"worker":{"model":"haiku"},"retrospective":{"model":"haiku"}},"unattended":{"session":{"model":"fable"}}}'
run "session does not pair" "$allhaiku" "$(table 'specWriter|haiku|config|1|-' 'specReviewer|haiku|config|1|ok' 'tester|haiku|config|1|-' 'implementer|haiku|config|1|-' \
  'codeReviewer|haiku|config|1|ok' 'fixer|haiku|config|1|-' 'worker|haiku|config|1|-' 'retrospective|haiku|config|1|-' 'session|fable|config|4|-')"$'\n\nranking: haiku < sonnet < opus < fable (default)\npairings: ok'
run "session invalid" "$(with_session '{ "model": 3, "effort": "huge" }')" "$(table "${CFG_ROWS[@]}" 'session|-|-|-|-|huge (config)')"$'\n\n'"$RK_CFG"$'\npairings: ok'
only_s=${bare%\}}',"unattended":{"session":{"model":"sonnet","effort":"low"}}}'
run "session only" "$only_s" "$(table "${DEF_ROWS[@]}" 'session|sonnet|config|2|-|low (config)')"$'\n\nranking: haiku < sonnet < opus < fable (default)\npairings: ok\nNo role model and no ranking in the config: these are the defaults of the schema.'

echo "== usage errors exit 2"
set +e; err=$(bash "$M" --config "$tmp/does-not-exist.json" 2>&1 >/dev/null); rc=$?; set -e
[ "$rc" = 2 ] || fail "missing config: expected exit code 2, got $rc"
case "$err" in *"does-not-exist.json"*) ;; *) fail "missing config: the message does not name the path: $err" ;; esac
printf '%s\n' '{"a": 1,}' > "$tmp/bad.json"
set +e; bash "$M" --config "$tmp/bad.json" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" = 2 ] || fail "invalid JSON: expected exit code 2, got $rc"
printf '%s\n' '[1]' > "$tmp/arr.json"
set +e; bash "$M" --config "$tmp/arr.json" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" = 2 ] || fail "a config that is not an object: expected exit code 2, got $rc"
set +e; bash "$M" --no-such-option >/dev/null 2>&1; rc=$?; set -e
[ "$rc" = 2 ] || fail "unknown option: expected exit code 2, got $rc"

echo "== it changes nothing"
ro="$tmp/ro"; mkdir -p "$ro"
printf '%s\n' "$ex" > "$ro/nightmill.json"
before_cfg=$(cat "$ro/nightmill.json"); before_ls=$(ls -la "$ro" | sed 1d | awk '{ print $1, $5, $9 }')
bash "$M" --config "$ro/nightmill.json" >/dev/null
[ "$(cat "$ro/nightmill.json")" = "$before_cfg" ] || fail "the config changed"
[ "$(ls -la "$ro" | sed 1d | awk '{ print $1, $5, $9 }')" = "$before_ls" ] || fail "the folder changed"

echo "== it agrees with validate-config"
# the number of errors the validator gives for the pairing rule is B and the number of warnings is U (a role model
# that is not an alias is an error of its own, which the table does not count)
agree() {
  local name=$1 text=$2 f="$tmp/agree.json" out summary b u e w
  printf '%s\n' "$text" > "$f"
  out=$(bash "$M" --config "$f")
  summary=$(printf '%s\n' "$out" | grep '^pairings: ')
  b=0; u=0
  case "$summary" in
    "pairings: ok"|"pairings: not checked") ;;
    *) b=${summary#pairings: }; b=${b%% below*}; u=${summary#*below, }; u=${u%% not ranked*} ;;
  esac
  set +e; vout=$(bash "$V" "$f" 2>&1); set -e
  e=$(printf '%s\n' "$vout" | grep -c '^error: .* ranks below ' || true)
  w=$(printf '%s\n' "$vout" | grep -c '^warning: ' || true)
  [ "$e" = "$b" ] || fail "$name: the table counts $b below, the validator $e errors: $vout"
  [ "$w" = "$u" ] || fail "$name: the table counts $u not ranked, the validator $w warnings: $vout"
}
agree "example" "$ex"
agree "spec reviewer below" "$case3"
agree "code reviewer below" "$case4"
agree "unranked reviewer" "$case5a"
agree "unranked producer" "$case5b"
agree "same level" "$same"

echo "== it finds the config from a subfolder and from a second worktree"
repo="$tmp/repo"
git init -q -b main "$repo"
git -C "$repo" config core.autocrlf false
mkdir -p "$repo/.claude" "$repo/sub"
printf '%s\n' "$case3" > "$repo/.claude/nightmill.json"
echo x > "$repo/sub/x.txt"
( cd "$repo" && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm init && git worktree add -q "$tmp/repo-wt2" -b other )
for d in "$repo/sub" "$tmp/repo-wt2"; do
  out=$(cd "$d" && bash "$M")
  [ "$out" = "$want3" ] || fail "from $d: wrong output. Got:
$out"
done

# ---- iteration 123, part 1 (#550): scripts/models.sh --compare <file> [--check] [--schema <path>] ----
# The recorded comparison of the default model and effort of each role (docs/comparisons/role-defaults.tsv) and the rule that
# turns it into defaults: "no worse" on at least 5 shared issues, the lowest rank, then the fewest tokens, the last trial of
# a role decides, a reviewer never below a producer it reviews. The cases run the script on the fixtures under
# tests/fixtures/models/compare/ (a .tsv input, its .want standard output, and fixture schemas, so that a later change of
# a default in the real schema does not move them). The outputs are written out by hand in the .want files, with the
# printf formats of the spec (decision 7).
CMP="$here/tests/fixtures/models/compare"
USAGE_LINE='usage: models.sh [--config path] [--schema path] | --compare <file> [--check] [--schema path]'

# cmp <args...>: run models.sh in the fixture folder; sets cout (stdout), cerr (stderr) and crc (exit code)
cmp() {
  set +e; cout=$(cd "$CMP" && bash "$M" "$@" 2>"$tmp/cmp.err"); crc=$?; set -e
  cerr=$(cat "$tmp/cmp.err")
}
# same_text <name> <got> <want>
same_text() { [ "$2" = "$3" ] || fail "$1: wrong output. Got:
$2
Wanted:
$3"; }
# compare_case <name>: --compare <name>.tsv prints <name>.want and exits 0
compare_case() {
  cmp --compare "$1.tsv"
  [ "$crc" = 0 ] || fail "$1: expected exit code 0, got $crc: $cerr"
  same_text "$1" "$cout" "$(cat "$CMP/$1.want")"
  [ -z "$cerr" ] || fail "$1: nothing is expected on stderr, got: $cerr"
}

echo "== --compare: an empty comparison gives eight 'not compared yet' defaults (criterion 2)"
compare_case empty
mkdir -p "$tmp/nogit"; cp "$CMP/empty.tsv" "$tmp/nogit/empty.tsv"
set +e; ngout=$(cd "$tmp/nogit" && bash "$M" --compare empty.tsv 2>&1); ngrc=$?; set -e
[ "$ngrc" = 0 ] || fail "--compare outside a checkout: expected exit code 0, got $ngrc: $ngout"
same_text "--compare outside a checkout" "$ngout" "$(cat "$CMP/empty.want")"

echo "== --compare: a malformed line exits 2 with its line and reason, and prints nothing on stdout"
# bad <fixture> <line> <reason>
bad() {
  cmp --compare "$1"
  [ "$crc" = 2 ] || fail "$1: expected exit code 2, got $crc (stdout: $cout)"
  [ -z "$cout" ] || fail "$1: nothing is expected on stdout, got: $cout"
  same_text "$1 (stderr)" "$cerr" "models.sh: $1 line $2: $3"
}
bad bad-fields.tsv 2 'not 9 fields'
bad bad-role.tsv 2 'bad role'
bad bad-trial.tsv 2 'bad trial'
bad bad-arm.tsv 2 'bad arm'
bad bad-model.tsv 2 'bad model'
bad bad-effort.tsv 2 'bad effort'
bad bad-issue.tsv 2 'bad issue'
bad bad-tokens.tsv 2 'bad tokens'
bad bad-rounds-dash.tsv 2 'bad fixRounds'
bad bad-rounds-number.tsv 2 'bad fixRounds'
bad bad-verdict.tsv 2 'bad verdict'
bad bad-repeated.tsv 3 'repeated row'
bad bad-two-base.tsv 3 'two base arms in t-m'
bad bad-candidate-equals-base.tsv 3 'candidate equals the base in t-m'
bad bad-nohdr.tsv 1 'no header'
# a carriage return at the end of a line is removed, not malformed
printf 'role\ttrial\tarm\tmodel\teffort\tissue\ttokens\tfixRounds\tverdict\r\nimplementer\tt-crlf\tbase\topus\t-\t541\t100\t1\tfull\r\n' > "$tmp/crlf.tsv"
set +e; crout=$(cd "$tmp" && bash "$M" --compare crlf.tsv 2>&1); crrc=$?; set -e
[ "$crrc" = 0 ] || fail "a file with CRLF line ends: expected exit code 0, got $crrc: $crout"
same_text "a file with CRLF line ends (first line)" "$(printf '%s\n' "$crout" | sed -n 1p)" 'comparison: crlf.tsv, 1 rows, 1 trials'

echo "== --compare: a candidate with the same results on 5 issues is no worse and gives the default"
compare_case nowors
cmp --compare nowors.tsv --check --schema schema-defaults.json
[ "$crc" = 1 ] || fail "nowors --check against a schema that keeps opus: expected exit code 1, got $crc"
same_text "nowors --check (stderr)" "$cerr" 'models.sh: roles.implementer: the schema default is opus -, the comparison gives sonnet -'
cmp --compare nowors.tsv --check --schema schema-implementer-sonnet.json
[ "$crc" = 0 ] || fail "nowors --check against a schema that has sonnet: expected exit code 0, got $crc: $cerr"
cmp --compare empty.tsv --check --schema schema-defaults.json
[ "$crc" = 0 ] || fail "empty --check against the defaults: expected exit code 0, got $crc: $cerr"

echo "== --compare: 4 shared issues are too little data and the default stays"
compare_case four
cmp --compare four.tsv --check --schema schema-defaults.json
[ "$crc" = 0 ] || fail "four --check: the default stays, expected exit code 0, got $crc: $cerr"

echo "== --compare: a lower verdict on one issue makes a candidate worse, and the issues are named in ascending order"
compare_case worse-verdict

echo "== --compare: more fix rounds over the shared issues make a candidate worse"
compare_case worse-rounds

echo "== --compare: among the arms that are no worse, the fewest tokens of the lowest rank decide"
compare_case tokens
compare_case tokens-base
cmp --compare tokens.tsv --check --schema schema-defaults.json
[ "$crc" = 1 ] || fail "tokens --check: expected exit code 1, got $crc"
same_text "tokens --check (stderr)" "$cerr" 'models.sh: roles.implementer: the schema default is opus -, the comparison gives opus low'
cmp --compare tokens-base.tsv --check --schema schema-defaults.json
[ "$crc" = 0 ] || fail "tokens-base --check: the base stays, expected exit code 0, got $crc: $cerr"
# every token '?': a value not given is never counted, the base wins (the reason text is not fixed by the spec)
cmp --compare tokens-unknown.tsv
[ "$crc" = 0 ] || fail "tokens-unknown: expected exit code 0, got $crc: $cerr"
nlines=$(wc -l < "$CMP/tokens-unknown.want" | tr -d ' ')
same_text "tokens-unknown (arm rows)" "$(printf '%s\n' "$cout" | sed -n "1,${nlines}p")" "$(cat "$CMP/tokens-unknown.want")"
grep -Eq '^implementer +opus +- +kept in t-tokq: ' <<<"$cout" || fail "tokens-unknown: the implementer default is not the base 'opus -' with a 'kept in t-tokq' reason in: $cout"

echo "== --compare: only the last trial of a role decides"
compare_case last-trial

echo "== --compare: a reviewer never ranks below a producer it reviews (criterion 3)"
# pair-held: codeReviewer's candidate sonnet is no worse, but implementer and fixer stay opus, so the default stays opus
cmp --compare pair-held.tsv
[ "$crc" = 0 ] || fail "pair-held: expected exit code 0, got $crc: $cerr"
grep -Eq '^codeReviewer +opus +- +kept in t-cr: .* \(the reviewer pairing\)$' <<<"$cout" \
  || fail "pair-held: the codeReviewer default is not 'opus -' with the suffix ' (the reviewer pairing)' in: $cout"
same_text "pair-held (every other line)" "$(printf '%s\n' "$cout" | grep -Ev '^codeReviewer +opus +- +kept in ')" "$(cat "$CMP/pair-held.want")"
cmp --compare pair-held.tsv --check --schema schema-defaults.json
[ "$crc" = 0 ] || fail "pair-held --check: the default stays and the pairing holds, expected exit code 0, got $crc: $cerr"
# pair-held: the reason says what happened, not that no candidate was no worse (#625)
grep -Eq '^codeReviewer +opus +- +kept in t-cr: a candidate was no worse on 5 issues, but it would rank below implementer, fixer \(the reviewer pairing\)$' <<<"$cout" \
  || fail "pair-held: the codeReviewer reason does not say a candidate was no worse on 5 issues but the pairing excluded it, in: $cout"
grep -q 'no candidate is no worse' <<<"$(grep '^codeReviewer ' <<<"$cout")" \
  && fail "pair-held: the codeReviewer reason says no candidate is no worse, which is false: $cout"
# a broken pairing alone fails --check (the schema equals the comparison, so no default differs)
cmp --compare empty.tsv --check --schema schema-pair-schema-broken.json
[ "$crc" = 1 ] || fail "a broken pairing in the schema alone: --check expected exit code 1, got $crc"
grep -qx 'pairings: codeReviewer below implementer' <<<"$cout" || fail "a broken pairing in the schema alone: no pairings line in: $cout"
grep -q 'the schema default is' <<<"$cerr" && fail "a broken pairing in the schema alone: no default differs, got: $cerr"
# pair-both: implementer, fixer and codeReviewer all go to sonnet together
compare_case pair-both
cmp --compare pair-both.tsv --check --schema schema-pair-both.json
[ "$crc" = 0 ] || fail "pair-both --check against the schema with the three sonnet: expected exit code 0, got $crc: $cerr"
cmp --compare pair-both.tsv --check --schema schema-defaults.json
[ "$crc" = 1 ] || fail "pair-both --check against the schema that keeps opus: expected exit code 1, got $crc"
same_text "pair-both --check (stderr)" "$cerr" 'models.sh: roles.implementer: the schema default is opus -, the comparison gives sonnet -
models.sh: roles.codeReviewer: the schema default is opus -, the comparison gives sonnet -
models.sh: roles.fixer: the schema default is opus -, the comparison gives sonnet -'
# pair-broken: every codeReviewer arm is sonnet while implementer stays opus: named, and --check fails
cmp --compare pair-broken.tsv
[ "$crc" = 0 ] || fail "pair-broken without --check: expected exit code 0, got $crc: $cerr"
grep -qx 'pairings: codeReviewer below implementer' <<<"$cout" || fail "pair-broken: no line 'pairings: codeReviewer below implementer' in: $cout"
cmp --compare pair-broken.tsv --check --schema schema-defaults.json
[ "$crc" = 1 ] || fail "pair-broken --check: expected exit code 1, got $crc"
# the validator finds no pairing finding against the schema of the checkout when a config sets no role
printf '%s\n' "$bare" > "$tmp/norole.json"
set +e; nrout=$(bash "$V" "$tmp/norole.json" 2>&1); set -e
grep -q 'ranks below ' <<<"$nrout" && fail "validate-config: a config with no roles has a pairing finding against the defaults: $nrout"

echo "== --compare: usage errors exit 2 with the usage line"
usage_case() { # usage_case <name> <args...>
  local n=$1; shift
  cmp "$@"
  [ "$crc" = 2 ] || fail "$n: expected exit code 2, got $crc"
  grep -qxF "$USAGE_LINE" <<<"$cerr" || fail "$n: the usage line is not on stderr: $cerr"
  [ -z "$cout" ] || fail "$n: nothing is expected on stdout, got: $cout"
}
printf '%s\n' "$bare" > "$tmp/uc.json"
usage_case "--compare with --config" --compare empty.tsv --config "$tmp/uc.json"
usage_case "--config with --compare" --config "$tmp/uc.json" --compare empty.tsv
usage_case "--check without --compare" --check
usage_case "--compare twice" --compare empty.tsv --compare nowors.tsv
usage_case "--check twice" --compare empty.tsv --check --check
cmp --compare no-such-file.tsv
[ "$crc" = 2 ] || fail "a missing comparison: expected exit code 2, got $crc"
same_text "a missing comparison (stderr)" "$cerr" 'models.sh: cannot read comparison: no-such-file.tsv'

echo "== --compare reads no config and writes nothing; a project's own role model still wins (criterion 5)"
proj="$tmp/proj"; mkdir -p "$proj/.claude"; git init -q -b main "$proj"
printf '%s\n' "$(edit "$ex" "$SW" '"specWriter": { "model": "haiku", "effort": "low" }')" > "$proj/.claude/nightmill.json"
cp "$CMP/nowors.tsv" "$proj/nowors.tsv"
mkdir -p "$tmp/noproj"; cp "$CMP/nowors.tsv" "$tmp/noproj/nowors.tsv"
cfg_before=$(cksum < "$proj/.claude/nightmill.json"); st_before=$(git -C "$proj" status --porcelain)
set +e; pout=$(cd "$proj" && bash "$M" --compare nowors.tsv 2>&1); prc=$?; set -e
[ "$prc" = 0 ] || fail "--compare in a project with a config: expected exit code 0, got $prc: $pout"
[ "$(cksum < "$proj/.claude/nightmill.json")" = "$cfg_before" ] || fail "--compare changed the project's config"
[ "$(git -C "$proj" status --porcelain)" = "$st_before" ] || fail "--compare changed the checkout (git status --porcelain)"
set +e; nout=$(cd "$tmp/noproj" && bash "$M" --compare nowors.tsv 2>&1); set -e
same_text "--compare with a project's config" "$pout" "$nout"
same_text "--compare in a project (against the .want)" "$pout" "$(cat "$CMP/nowors.want")"
cfg_before=$(cksum < "$proj/.claude/nightmill.json")
(cd "$proj" && bash "$M" --compare nowors.tsv --check >/dev/null 2>&1) || true
[ "$(cksum < "$proj/.claude/nightmill.json")" = "$cfg_before" ] || fail "--compare --check changed the project's config"
[ "$(git -C "$proj" status --porcelain)" = "$st_before" ] || fail "--compare --check changed the checkout"
# the table of the project: its own model wins over a changed default of the schema
printf '%s\n' "${bare%\}}"',"roles":{"implementer":{"model":"opus"}}}' > "$tmp/own.json"
own=$(bash "$M" --config "$tmp/own.json" --schema "$CMP/schema-implementer-sonnet.json")
grep -Eq '^implementer +writes the code of an Approved story +opus +config +' <<<"$own" || fail "a project's own model does not win over a changed default: $own"
printf '%s\n' "$bare" > "$tmp/nown.json"
none=$(bash "$M" --config "$tmp/nown.json" --schema "$CMP/schema-implementer-sonnet.json")
grep -Eq '^implementer +writes the code of an Approved story +sonnet +default +' <<<"$none" || fail "a role with no setting does not take the changed default: $none"

echo "MODELS OK"
