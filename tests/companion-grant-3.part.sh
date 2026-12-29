# shellcheck shell=bash disable=SC2154
# tests/companion-grant-3.part.sh - the cases of criterion 3 of iteration 148 (#528;
# docs/specs/iteration-148-one-more-run-grant.md): the grant is recorded with who and when, and the page shows it.
# tests/smoke-companion.sh sources it, after its helpers of the grants; it does not run on its own.

echo "== grant, shown: right after the click, the page says who granted the run and when"
new_server grant148-shown
click_rows
value=$(grant_value 31 "grant, shown after a click") || exit 1
grant_click "$value" "grant, shown after a click"
load "grant, shown after a click"
gpage "grant, shown after a click" <<'PY'
need(re.fullmatch("granted by t at %s; not started yet" % when(0), said(31)), "#31: " + said(31))
PY

echo "== grant, who: the user.name of the main checkout as text, at most 100 characters, else unknown"
new_server grant148-who
click_rows
value=$(grant_value 31 "grant, who") || exit 1
git -C "$main" config user.name "$(printf 'A <b>\tx\342\200\256y')"
grant_click "$value" "grant, who with marks"
git -C "$main" config user.name t
[ "$(grant_lines)" = "$(grant_line "$(printf 'A <b>x\342\200\256y')" "$(stamp $((T0 - 3600)))" cost 31)" ] ||
  fail "grant, who with marks: the grant line: $(grant_lines)"
load "grant, who with marks"
gpage "grant, who with marks" <<'PY'
need(re.fullmatch("granted by A <b>xy at %s; not started yet" % when(0), said(31)), "#31: " + said(31))
need(not any(n.tag == "b" for n in root.walk()) and "\u202e" not in source, "the name is not shown as text")
PY
click_rows
value=$(grant_value 31 "grant, a long name") || exit 1
long=$(printf 'n%.0s' $(seq 1 150))
git -C "$main" config user.name "$long"
grant_click "$value" "grant, a long name"
git -C "$main" config user.name t
[ "$(grant_lines)" = "$(grant_line "${long:0:100}" "$(stamp $((T0 - 3600)))" cost 31)" ] ||
  fail "grant, a long name: the grant line: $(grant_lines)"
: > "$tmp/no.gitconfig"
git -C "$main" config --unset user.name
export GIT_CONFIG_GLOBAL="$tmp/no.gitconfig" GIT_CONFIG_NOSYSTEM=1
new_server grant148-unknown
click_rows
value=$(grant_value 31 "grant, no user.name") || exit 1
grant_click "$value" "grant, no user.name"
unset GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
git -C "$main" config user.name t
[ "$(grant_lines)" = "$(grant_line unknown "$(stamp $((T0 - 3600)))" cost 31)" ] ||
  fail "grant, no user.name: the grant line: $(grant_lines)"

echo "== grant, shown: open, in use, used and lapsed, with who and when"
grant_rows <<'PY'
for n in range(41, 49):
    item(n, "In progress")
stop(-3600, 41, "cost"); grant(-3000, 41, -3600)
stop(-3600, 42, "cost"); grant(-3000, 42, -3600, who="Kim"); use(-1800, 42, -3000)
stop(-3600, 43, "cost"); grant(-3000, 43, -3600); use(-1800, 43, -3000); stop(-600, 43, "cost")
stop(-3600, 44, "cost"); grant(-3000, 44, -3600); stop(-600, 44, "cost")
stop(-3600, 45, "cost"); grant(-3000, 45, -3600); use(-1800, 45, -3000); grant_end(-600, 45, -3000)
stop(-3600, 46, "cost"); grant(-3000, 46, -3600); use(-1800, 46, -3000); run(-600, "46", "1.00")
stop(-3600, 47, "cost"); grant(-3000, 47, -3600); use(-1800, 47, -3000); stop(-600, 47, "decision", "which way")
stop(-3600, 48, "cost")
PY
load "grant, shown"
gpage "grant, shown" <<'PY'
def whole(n, pattern):
    need(re.fullmatch(pattern, said(n)), "#%d: '%s', '%s' expected" % (n, said(n), pattern))

whole(41, "granted by Alex at %s; not started yet" % when(-3000))
whole(42, "runs on a grant by Kim at %s, since %s" % (when(-3000), when(-1800)))
USED = "last grant: by Alex at %s, used at %s" % (when(-3000), when(-1800))
button_at(43, -600)
need(re.search(USED, said(43)), "#43: " + said(43))
button_at(44, -600)
need(re.search("last grant: by Alex at %s, not used" % when(-3000), said(44)), "#44: " + said(44))
for n in (45, 46, 47):
    no_button(n)
    whole(n, USED)
for n in (41, 42):
    no_button(n)
button_at(48, -3600)
need("last grant" not in said(48) and "granted by" not in said(48), "#48 never had a grant: " + said(48))
PY

echo "== grant, queue: an entry with an open grant is not skipped for its cost"
grant_rows <<'PY'
item(31, "Approved"); item(32, "Approved")
run(-4000, "31", "26.00"); run(-3900, "32", "26.00")
stop(-3600, 31, "cost"); stop(-3500, 32, "cost"); grant(-3000, 31, -3600)
queue(31, 32)
PY
load "grant, queue"
gpage "grant, queue" <<'PY'
says = dict((n, flat(row[3])) for n, row in numbered(QUEUE))
need("blocked: limit: #32 has spent" in says.get(32, ""), "#32, without a grant: %s" % says)
need(says.get(31) == "can start", "#31, with an open grant: %s" % says)
PY
