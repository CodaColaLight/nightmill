# shellcheck shell=bash disable=SC2154
# tests/companion-grant-record.part.sh - more cases of criteria 2 and 3 of iteration 148 (#528;
# docs/specs/iteration-148-one-more-run-grant.md): what a click finds in the record, and which grant the page
# names. tests/smoke-companion.sh sources it, after its helpers of the grants; it does not run on its own.

echo "== grant, record: a last line that was cut short does not swallow the grant"
new_server grant148-record
click_rows
printf 'step\t2027-01-15' >> "$slots/ledger.tsv"
grant_click "31 $(stamp $((T0 - 3600)))" "grant, a cut line"
[ "$(grant_lines)" = "$(grant_line t "$(stamp $((T0 - 3600)))" cost 31)" ] ||
  fail "grant, a cut line: the record: $(cat "$slots/ledger.tsv")"
newest "grant: #31 gets one more run" "grant, a cut line"

echo "== grant, record: an open grant stays the answer when the work went on, and a used or lapsed one does not count"
grant_rows <<'PY'
for n in (31, 32, 33):
    item(n, "In progress")
stop(-3600, 31, "cost"); grant(-3000, 31, -3600)
take(-1800, 1, "feat/31"); step(-1790, 1, "feat/31", "implement", "next", "", 31)
stop(-3600, 32, "cost"); grant(-3000, 32, -3600); stop(-600, 32, "minutes")
stop(-3600, 33, "cost"); grant(-3000, 33, -3600); use(-1800, 33, -3000); run(-900, "33", "1.00"); stop(-600, 33, "turns")
PY
refused_click "31 $(stamp $((T0 - 3600)))" "grant: refused: #31 already has one more run" "grant, open and gone on"
for n in 32 33; do
  grant_click "$n $(stamp $((T0 - 600)))" "grant, a new stop of #$n"
  newest "grant: #$n gets one more run" "grant, a new stop of #$n"
done

echo "== grant, record: the page names the last of several grants, also where a refused limit takes the button away"
grant_rows <<'PY'
def used(at, n, granted):  # as pick.sh writes it, with the time of the grant in field 4
    line("grant-use", utc(at), "", utc(granted), "", "", "", "", "", "", n)

for n in (31, 32, 33, 34, 35):
    item(n, "In progress")
stop(-3600, 31, "cost"); grant(-3500, 31, -3600, who="Kim"); used(-3400, 31, -3500); stop(-3000, 31, "cost")
grant(-2900, 31, -3000, who="Alex"); grant(-2800, 31, -3000, who="Lee"); used(-2700, 31, -2900); stop(-600, 31, "cost")
stop(-3600, 32, "cost"); grant(-3500, 32, -3600, who="Kim"); stop(-3000, 32, "cost"); grant(-2900, 32, -3000, who="")
# a grant that answers no stop is none
stop(-3600, 33, "cost"); grant(-3500, 33, -3700)
stop(-3600, 34, "turns"); grant(-3500, 34, -3600, "turns", who="Kim"); used(-3400, 34, -3500)
# the grant line itself is missing
used(-3400, 35, -3500)
PY
cfg '"limits": { "minutesPerIssue": 0 }'
load "grant, several"
gpage "grant, several" <<'PY'
NONE = "no run can start: limits.minutesPerIssue is not usable"
need(re.fullmatch("%s ?last grant: by Alex at %s, used at %s" % (re.escape(NONE), when(-2900), when(-2700)), said(31)),
     "#31: " + said(31))
need(re.fullmatch("granted by unknown at %s; not started yet" % when(-2900), said(32)), "#32: " + said(32))
need(said(33) == NONE, "#33: " + said(33))
for n, who in ((34, "Kim"), (35, "unknown")):
    need(re.fullmatch("runs on a grant by %s at %s, since %s" % (who, when(-3500), when(-3400)), said(n)), "#%d: %s" % (n, said(n)))
PY
cfg
