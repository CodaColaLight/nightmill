#!/usr/bin/env bash
# tests/smoke-render.sh - render-templates.sh against a throwaway project: placeholders filled,
# areas, labels and invariants quoted (also with , : # and "), non-ASCII text intact, the no-invariants
# case drops the checkbox block, existing forms kept without --force.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R="$here/scripts/render-templates.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nightmill-smoke-render.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
mkdir -p "$tmp/.claude"

cat > "$tmp/.claude/nightmill.json" <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["core", "ui"],
  "invariants": ["Fog of war — nothing unseen is sent", "Quote \"this\" and `that`"],
  "labels": { "story": "feature" },
  "verification": { "check": "make check", "manualCheckText": "Open the app and click around" }
}
EOF

echo "== render"
bash "$R" --project "$tmp" >/dev/null
story="$tmp/.github/ISSUE_TEMPLATE/story.yml"
grep -qF 'options: ["core", "ui"]' "$story" || fail "areas not filled or not quoted"
grep -qF 'labels: ["feature", "needs-spec"]' "$story" || fail "labels not filled"
grep -qF -- '- label: "Fog of war — nothing unseen is sent"' "$story" || fail "non-ASCII invariant damaged or unquoted"
grep -qF -- '- label: "Quote \"this\" and `that`"' "$story" || fail "quotes not escaped"
! grep -q '{{' "$story" || fail "placeholder left"
! grep -q 'INVARIANTS_BEGIN' "$story" || fail "marker left"
grep -qF '`make check` green' "$story" || fail "check command not filled"
grep -qF 'Open the app and click around' "$story" || fail "manual check not filled"
grep -q 'Invariants the fix must respect' "$tmp/.github/ISSUE_TEMPLATE/bug.yml" || fail "bug form lost its invariants"
[ -f "$tmp/.github/ISSUE_TEMPLATE/config.yml" ] || fail "config.yml missing"

echo "== kept without --force"
echo "hand edited" > "$tmp/.github/ISSUE_TEMPLATE/epic.yml"
out=$(bash "$R" --project "$tmp")
grep -q 'kept .*epic.yml' <<<"$out" || fail "hand-edited form was not reported as kept: $out"
grep -q 'hand edited' "$tmp/.github/ISSUE_TEMPLATE/epic.yml" || fail "hand-edited form overwritten"
bash "$R" --project "$tmp" --force >/dev/null
! grep -q 'hand edited' "$tmp/.github/ISSUE_TEMPLATE/epic.yml" || fail "--force did not overwrite"

echo "== other forms in the folder are left alone"
echo "mine" > "$tmp/.github/ISSUE_TEMPLATE/nightmill-bug.yml"
bash "$R" --project "$tmp" --force >/dev/null
grep -qx 'mine' "$tmp/.github/ISSUE_TEMPLATE/nightmill-bug.yml" || fail "render-templates touched a form it does not own"
for f in epic story bug config; do [ -f "$tmp/.github/ISSUE_TEMPLATE/$f.yml" ] || fail "$f.yml was not written"; done

echo "== no invariants drops the block"
grep -v '"invariants"' "$tmp/.claude/nightmill.json" > "$tmp/cfg2.json" && mv "$tmp/cfg2.json" "$tmp/.claude/nightmill.json"
bash "$R" --project "$tmp" --force >/dev/null
! grep -q 'invariants' "$story" || fail "checkbox block not dropped"
! grep -q '{{' "$story" || fail "placeholder left after drop"

echo "== areas and labels with , : # and \" are quoted and escaped (bug #135)"
cat > "$tmp/.claude/nightmill.json" <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a, b", "c: d", "#e", "f \"g\""],
  "labels": { "story": "s: \"x\"", "bug": "b #1, y", "epic": "e, \"z\"" }
}
EOF
bash "$R" --project "$tmp" --force >/dev/null
d="$tmp/.github/ISSUE_TEMPLATE"
for f in story bug; do
  grep -qF 'options: ["a, b", "c: d", "#e", "f \"g\""]' "$d/$f.yml" || fail "$f.yml areas not quoted: $(grep 'options:' "$d/$f.yml")"
done
grep -qxF 'labels: ["s: \"x\"", "needs-spec"]' "$d/story.yml" || fail "story labels not quoted: $(grep '^labels:' "$d/story.yml")"
grep -qxF 'labels: ["b #1, y"]' "$d/bug.yml" || fail "bug label not quoted: $(grep '^labels:' "$d/bug.yml")"
grep -qxF 'labels: ["e, \"z\""]' "$d/epic.yml" || fail "epic label not quoted: $(grep '^labels:' "$d/epic.yml")"

echo "== control characters are escaped as json_quote does, not written raw (bug #227)"
cat > "$tmp/.claude/nightmill.json" <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a\nb\tc\u0001d"],
  "invariants": ["a\nb\tc\u0001d"],
  "labels": { "story": "a\nb\tc\u0001d" }
}
EOF
bash "$R" --project "$tmp" --force >/dev/null
for f in story bug; do
  grep -qF 'options: ["a\nb\tc\u0001d"]' "$d/$f.yml" || fail "$f.yml area with control characters not escaped: $(grep 'options:' "$d/$f.yml" | od -c | head -3)"
  grep -qxF '        - label: "a\nb\tc\u0001d"' "$d/$f.yml" || fail "$f.yml invariant with control characters not escaped"
done
grep -qxF 'labels: ["a\nb\tc\u0001d", "needs-spec"]' "$d/story.yml" || fail "story label with control characters not escaped"
# no raw control character other than the newline that ends a line may reach a form
if LC_ALL=C grep -q "$(printf '[\001-\010\013-\037]')" "$d/story.yml" "$d/bug.yml" "$d/epic.yml"; then fail "a raw control character was written into a form"; fi

echo "== every other escape matches json_quote byte for byte: CR, BS, FF, VT, 0x1f, and DEL ' < > & raw (bug #227)"
cat > "$tmp/.claude/nightmill.json" <<'EOF'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["x\r\b\f\u000b\u001f\u007f'<>&\\y"],
  "invariants": ["x\r\b\f\u000b\u001f\u007f'<>&\\y"],
  "labels": { "story": "x\r\b\f\u000b\u001f\u007f'<>&\\y" }
}
EOF
bash "$R" --project "$tmp" --force >/dev/null
# json_quote writes \r \b \f, \u000b and \u001f (lower-case, four wide), and leaves DEL ' < > & raw
exp=$(printf '"x\\r\\b\\f\\u000b\\u001f\177'"'"'<>&\\\\y"')
for f in story bug; do
  grep -qF "options: [$exp]" "$d/$f.yml" || fail "$f.yml area is not quoted as json_quote does: $(grep 'options:' "$d/$f.yml" | od -c | head -4)"
  grep -qxF "        - label: $exp" "$d/$f.yml" || fail "$f.yml invariant is not quoted as json_quote does"
done
grep -qxF "labels: [$exp, \"needs-spec\"]" "$d/story.yml" || fail "story label is not quoted as json_quote does"
if LC_ALL=C grep -q "$(printf '[\001-\010\013-\037]')" "$d/story.yml" "$d/bug.yml" "$d/epic.yml"; then fail "a raw control character was written into a form"; fi

echo "== twins (#329): an empty label or manualCheckText takes the default"
cat > "$tmp/.claude/nightmill.json" <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a"],
  "labels": { "epic": "", "story": "", "bug": "", "needsSpec": "" },
  "verification": { "check": "x", "manualCheckText": "" }
}
EOF2
bash "$R" --project "$tmp" --force >/dev/null
d="$tmp/.github/ISSUE_TEMPLATE"
[ "$(sed -n 4p "$d/epic.yml")" = 'labels: ["epic"]' ] || fail "epic.yml line 4 is not the default label: $(sed -n 4p "$d/epic.yml")"
[ "$(sed -n 4p "$d/story.yml")" = 'labels: ["story", "needs-spec"]' ] || fail "story.yml line 4 is not the default labels: $(sed -n 4p "$d/story.yml")"
[ "$(sed -n 4p "$d/bug.yml")" = 'labels: ["bug"]' ] || fail "bug.yml line 4 is not the default label: $(sed -n 4p "$d/bug.yml")"
grep -qxF '        - Manual check as the story describes' "$d/story.yml" || fail "story.yml has no default manual check line"
! grep -qxF '        - ' "$d/story.yml" || fail "story.yml has an empty manual check line"

echo "== twins (#329): invariants: only non-empty strings, newlines kept"
cat > "$tmp/.claude/nightmill.json" <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a"],
  "invariants": ["one\ntwo", "ends\n", null, "", 5, true, {"k": "v"}, ["x"], "  last  "]
}
EOF2
bash "$R" --project "$tmp" --force >/dev/null
exp=$(printf '%s\n' '        - label: "one\ntwo"' '          required: false' '        - label: "ends\n"' '          required: false' '        - label: "  last  "' '          required: false')
for f in story bug; do
  got=$(grep -E '^( {8}- label: | {10}required: false$)' "$d/$f.yml" || true)
  [ "$got" = "$exp" ] || fail "$f.yml invariants are not the six expected lines: $got"
done
cat > "$tmp/.claude/nightmill.json" <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a"],
  "invariants": [null, ""]
}
EOF2
bash "$R" --project "$tmp" --force >/dev/null
cp "$d/story.yml" "$tmp/story-nulls.yml"; cp "$d/bug.yml" "$tmp/bug-nulls.yml"
cat > "$tmp/.claude/nightmill.json" <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a"]
}
EOF2
bash "$R" --project "$tmp" --force >/dev/null
cmp -s "$d/story.yml" "$tmp/story-nulls.yml" || fail "story.yml with only null and empty invariants differs from one without invariants"
cmp -s "$d/bug.yml" "$tmp/bug-nulls.yml" || fail "bug.yml with only null and empty invariants differs from one without invariants"

echo "== twins (#329): config keys are matched by their exact spelling"
cat > "$tmp/.claude/nightmill.json" <<'EOF2'
{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["a"],
  "labels": { "Epic": "big", "story": "tale" }
}
EOF2
bash "$R" --project "$tmp" --force >/dev/null
[ "$(sed -n 4p "$d/epic.yml")" = 'labels: ["epic"]' ] || fail "epic.yml read the key Epic: $(sed -n 4p "$d/epic.yml")"
[ "$(sed -n 4p "$d/story.yml")" = 'labels: ["tale", "needs-spec"]' ] || fail "story.yml labels wrong: $(sed -n 4p "$d/story.yml")"

# --- --rules (iteration 138, #172). Each section below has its own project folder.
# only the keys --rules requires, plus the areas the forms need
rules_min='{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Alex" },
  "areas": ["core"],
  "verification": { "check": "make check" }
}'
new_project() { # dir config
  mkdir -p "$1/.claude"; printf '%s\n' "$2" > "$1/.claude/nightmill.json"
}
has() { grep -qF -- "$2" "$1" || fail "$3: not in the rules file: $2"; }
has_line() { grep -qxF -- "$2" "$1" || fail "$3: no such line in the rules file: $2"; }
# status and "Who sets it" of every row of the status table, in file order
status_rows() {
  awk '/^\| Status \| Meaning \| Who sets it \|$/ { t = 1; getline; next }
       t && !/^\|/ { exit }
       t { n = split($0, c, / \| /); s = c[1]; sub(/^\| /, "", s); w = c[n]; sub(/ \|$/, "", w); print s " = " w }' "$1"
}
who_rows() { # the eight status names, in the order of the flow
  printf '%s\n' \
    "$1 = the maintainer, or you for an issue the maintainer asked you to file" \
    "$2 = only the maintainer" \
    "$3 = you, the moment you take the story" \
    "$4 = you, when the spec pull request is open" \
    "$5 = only the maintainer (or nightmill's own approval script, where the project turned that on)" \
    "$6 = you, when you start" \
    "$7 = you, when it opens" \
    "$8 = the merge of that pull request, or the maintainer"
}

echo "== rules, defaults: --rules also writes the statuses, who sets them, the branch and pull request rules"
p="$tmp/rules-defaults"
new_project "$p" "$rules_min"
bash "$R" --project "$p" >/dev/null
got=$(cd "$p" && find . -type f | LC_ALL=C sort | tr '\n' ' ')
[ "$got" = "./.claude/nightmill.json ./.github/ISSUE_TEMPLATE/bug.yml ./.github/ISSUE_TEMPLATE/config.yml ./.github/ISSUE_TEMPLATE/epic.yml ./.github/ISSUE_TEMPLATE/story.yml " ] \
  || fail "without --rules the run did not write exactly the four forms: $got"
rm -rf "$p/.github"
out=$(bash "$R" --project "$p" --rules docs/agents/workflow-rules.md) || fail "--rules failed"
f="$p/docs/agents/workflow-rules.md"
[ -f "$f" ] || fail "--rules wrote no file (or did not create the missing folders)"
grep -qxF "wrote $p/docs/agents/workflow-rules.md" <<<"$out" || fail "the rules file was not reported as written: $out"
for n in epic story bug config; do [ -f "$p/.github/ISSUE_TEMPLATE/$n.yml" ] || fail "--rules run did not write $n.yml"; done
got=$(status_rows "$f")
[ "$got" = "$(who_rows Backlog Ready Spec 'Spec review' Approved 'In progress' Review Done)" ] || fail "status table rows are wrong: $got"
has_line "$f" '| Spec of a story | `spec/<N>-<slug>` |' "defaults"
has_line "$f" '| Implementation of a story | `feat/<N>-<slug>` |' "defaults"
has_line "$f" '| Fix of a bug | `fix/<issue number>-<slug>` |' "defaults"
has_line "$f" '    make check' "defaults"
has_line "$f" '      gh pr merge <number> --auto --squash' "defaults"
has "$f" 'acme/widgets' "defaults"
has "$f" 'project 1 of acme' "defaults"
has "$f" 'Alex' "defaults"
has "$f" 'field "Status"' "defaults"
has "$f" '"Priority"' "defaults"
has "$f" 'Ready > In progress > Review > Done' "defaults"
has "$f" 'label "bug"' "defaults"
has "$f" 'label "epic"' "defaults"
has "$f" 'label "needs-spec"' "defaults"
has "$f" 'from the current `main`' "defaults"
has "$f" '`docs/specs/iteration-<N>-<slug>.md`' "defaults"
has "$f" '`iteration-<N>`' "defaults"
has "$f" '`docs/CHANGELOG.md`' "defaults"
has "$f" 'Manual check as the story describes' "defaults"
# iteration 151 (#719): the delivered status line names the issue, not the pull request
has "$f" 'Status: delivered in iteration <N> (#<issue>)' "delivered status line"
! grep -qF 'Status: delivered in iteration <N> (PR #' "$f" || fail "delivered status line: the rules file still names a pull request number"
! grep -q '{{' "$f" || fail "placeholder left in the rules file"

echo "== rules, configured: every value comes from the config"
p="$tmp/rules-configured"
new_project "$p" '{
  "github": { "owner": "zed-org", "repo": "zed-repo", "projectNumber": 42 },
  "maintainer": { "name": "Robin" },
  "areas": ["core"],
  "verification": { "check": "just verify && just lint | tee \\d.log", "manualCheckText": "Poke the thing" },
  "board": { "statusField": "Stage", "priorityField": "Urgency", "statuses": {
    "backlog": "q-inbox", "ready": "q-go", "spec": "q-draft", "specReview": "q-read",
    "approved": "q-yes", "inProgress": "q-doing", "review": "q-look", "done": "q-shut" } },
  "labels": { "bug": "defect", "epic": "saga", "needsSpec": "wants-spec" },
  "git": { "baseBranch": "trunk", "featurePrefix": "f/", "fixPrefix": "b/", "specPrefix": "s/", "mergeFlags": "--auto --merge" },
  "iterations": { "specDir": "plans", "specPattern": "it-<N>-<slug>.txt", "milestonePattern": "sprint <N>", "changelog": "HISTORY.md" }
}'
bash "$R" --project "$p" --rules rules.md >/dev/null || fail "--rules failed"
f="$p/rules.md"
got=$(status_rows "$f")
[ "$got" = "$(who_rows q-inbox q-go q-draft q-read q-yes q-doing q-look q-shut)" ] || fail "configured status table rows are wrong: $got"
for s in 'zed-org/zed-repo' 'project 42 of zed-org' 'Robin' 'field "Stage"' '"Urgency"' 'q-go > q-doing > q-look > q-shut' \
  'label "defect"' 'label "saga"' 'label "wants-spec"' 'from the current `trunk`' '`plans/it-<N>-<slug>.txt`' \
  '`sprint <N>`' '`HISTORY.md`' 'Poke the thing'; do
  has "$f" "$s" "configured"
done
has_line "$f" '| Spec of a story | `s/<N>-<slug>` |' "configured"
has_line "$f" '| Implementation of a story | `f/<N>-<slug>` |' "configured"
has_line "$f" '| Fix of a bug | `b/<issue number>-<slug>` |' "configured"
has_line "$f" '    just verify && just lint | tee \d.log' "configured"
has_line "$f" '      gh pr merge <number> --auto --merge' "configured"
! grep -qwE 'Backlog|Ready|Spec review|Approved|In progress|Review|Done' "$f" || fail "a default status name is left: $(grep -wE 'Backlog|Ready|Spec review|Approved|In progress|Review|Done' "$f")"
! grep -q '{{' "$f" || fail "placeholder left in the configured rules file"

echo "== rules, values in the table: pipes escaped, control characters become spaces, empty takes the default"
p="$tmp/rules-values"
new_project "$p" '{
  "github": { "owner": "acme", "repo": "widgets", "projectNumber": 1 },
  "maintainer": { "name": "Al\nex|B" },
  "areas": ["core"],
  "verification": { "check": "make\tcheck", "manualCheckText": "" },
  "board": { "statuses": { "backlog": "", "ready": "A|B" } }
}'
bash "$R" --project "$p" --rules rules.md >/dev/null || fail "--rules failed"
f="$p/rules.md"
got=$(status_rows "$f")
[ "$got" = "$(who_rows Backlog 'A\|B' Spec 'Spec review' Approved 'In progress' Review Done)" ] || fail "status rows with a pipe and an empty name are wrong: $got"
has "$f" 'Al ex\|B' "maintainer name with a line feed and a pipe"
has_line "$f" '    make check' "check command with a tab"
has "$f" 'Manual check as the story describes' "empty manual check text"

echo "== rules, existing file: kept without --force, overwritten with it"
p="$tmp/rules-existing"
new_project "$p" "$rules_min"
bash "$R" --project "$p" --rules AGENTS.md >/dev/null || fail "--rules failed"
cp "$p/AGENTS.md" "$tmp/rules-rendered.md"
out=$(bash "$R" --project "$p" --rules AGENTS.md)
! grep -q 'kept' <<<"$out" || fail "an unchanged rules file was reported as kept: $out"
awk '{ printf "%s\r\n", $0 }' "$tmp/rules-rendered.md" > "$p/AGENTS.md"
out=$(bash "$R" --project "$p" --rules AGENTS.md)
! grep -q 'kept' <<<"$out" || fail "a rules file with CRLF line ends was reported as kept: $out"
echo "hand edited" > "$p/AGENTS.md"
out=$(bash "$R" --project "$p" --rules AGENTS.md) || fail "a kept rules file did not exit 0"
grep -q '^kept (.*AGENTS\.md' <<<"$out" || fail "the edited rules file is not on the kept line: $out"
[ "$(cat "$p/AGENTS.md")" = "hand edited" ] || fail "the edited rules file was overwritten without --force"
out=$(bash "$R" --project "$p" --force --rules AGENTS.md)
cmp -s "$p/AGENTS.md" "$tmp/rules-rendered.md" || fail "--force did not overwrite the rules file"
grep -qxF "wrote $p/AGENTS.md" <<<"$out" || fail "the overwritten rules file was not reported as written: $out"

# a refused run: exit 1, one line on standard error, nothing written in or beside the project
refused() { # base-dir what args...
  local base=$1 what=$2 before after rc=0; shift 2
  before=$(find "$base" | LC_ALL=C sort)
  bash "$R" --project "$base/project" "$@" >/dev/null 2>"$tmp/rules-err" || rc=$?
  [ "$rc" = 1 ] || fail "$what: exit $rc, not 1"
  [ "$(wc -l < "$tmp/rules-err" | tr -d ' ')" = 1 ] || fail "$what: not one line on standard error: $(cat "$tmp/rules-err")"
  after=$(find "$base" | LC_ALL=C sort)
  [ "$after" = "$before" ] || fail "$what: something was written: $after"
}

echo "== rules, refused paths"
base="$tmp/rules-badpath"
new_project "$base/project" "$rules_min"
# the control: the same project takes a good path, so the refusals below are about the path
bash "$R" --project "$base/project" --rules ok..name.md >/dev/null || fail "--rules refused a good path"
[ -f "$base/project/ok..name.md" ] || fail "--rules wrote no file for a good path"
rm -rf "$base/project/ok..name.md" "$base/project/.github"
mkdir "$base/project/docs"
refused "$base" "missing value" --rules
refused "$base" "empty value" --rules ""
for bad in "$base/absolute.md" 'newdir/' '../outside.md' 'docs/../inside.md' 'docs/..' 'docs'; do
  refused "$base" "path $bad" --rules "$bad"
done

echo "== rules, refused without a required key, the first missing one named"
i=0
missing_key() { # key config
  i=$((i + 1)); local base="$tmp/rules-nokey$i"
  new_project "$base/project" "$2"
  refused "$base" "missing $1" --rules rules.md
  [ "$(tr -d '\r' < "$tmp/rules-err")" = "nightmill.json needs $1 for --rules" ] || fail "missing $1: wrong message: $(cat "$tmp/rules-err")"
}
missing_key github.owner "${rules_min/\"owner\": \"acme\", /}"
missing_key github.repo "${rules_min/\"repo\": \"widgets\"/\"repo\": \"\"}"
missing_key github.projectNumber "${rules_min/, \"projectNumber\": 1/}"
missing_key maintainer.name "${rules_min/\"name\": \"Alex\"/}"
missing_key verification.check "${rules_min/\"check\": \"make check\"/\"check\": \"\"}"
missing_key github.repo '{ "github": { "owner": "acme" }, "areas": ["core"] }'

echo "RENDER OK"
