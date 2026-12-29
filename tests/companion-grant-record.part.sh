# shellcheck shell=bash disable=SC2154
# tests/companion-grant-record.part.sh - more cases of criterion 2 of iteration 148 (#528;
# docs/specs/iteration-148-one-more-run-grant.md): what a click finds in the record. tests/smoke-companion.sh sources it, after
# its helpers of the grants; it does not run on its own.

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
