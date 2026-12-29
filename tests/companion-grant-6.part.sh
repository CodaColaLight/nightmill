# shellcheck shell=bash disable=SC2154
# tests/companion-grant-6.part.sh - the cases of criterion 6 of iteration 148 (#528;
# docs/specs/iteration-148-one-more-run-grant.md): a task stopped for another reason has no button and names what it waits for.
# tests/smoke-companion.sh sources it, after its helpers of the grants; it does not run on its own.

echo "== no button: a stop for another reason names what the task waits for, and a click made up for it is refused"
new_server grant148-nobutton
grant_rows <<'PY'
item(51, "In progress", labels=("story", "blocked")); item(52, "Review", labels=("bug", "blocked"))
item(53, "Review", pr="open"); item(54, "Review", pr="open"); item(55, "In progress", labels=("story", "blocked"))
stop(-3600, 51, "decision", "findings 2 and 3 need a decision")
stop(-3500, 52, "story", "the fix needs a new config key")
stop(-3400, 53, "other", "blocking review findings are open on PR #12")
stop(-3300, 54, "other", "the check is still red after 3 check fix rounds on PR #13")
PY
load "no button"
gpage "no button" <<'PY'
WANT = {51: "waits for a decision: findings 2 and 3 need a decision", 52: "waits for a story: the fix needs a new config key",
        53: "waits for the maintainer: blocking review findings are open on PR #12",
        54: "waits for the maintainer: the check is still red after 3 check fix rounds on PR #13", 55: LABEL_WITHOUT_RECORD}
need(not all_buttons(), "a button for a task that was not stopped by a limit")
for n, mark in WANT.items():
    need(mark in tasks()[n]["marks"], "#%d: %s, '%s' expected" % (n, tasks()[n]["marks"], mark))
    need(not any(m.startswith("stopped by its limit:") for m in tasks()[n]["marks"]), "#%d: %s" % (n, tasks()[n]["marks"]))
    no_button(n)
for n in (51, 52, 53, 54):
    need(LABEL_WITHOUT_RECORD not in tasks()[n]["marks"], "#%d has a recorded stop: %s" % (n, tasks()[n]["marks"]))
PY
for made in "51 -3600" "52 -3500" "53 -3400" "54 -3300"; do
  n=${made% *}
  refused_click "$n $(stamp $((T0 + ${made#* })))" "grant: refused: #$n was not stopped by a limit" "no button, a made up click for #$n"
done
refused_click "55 $(stamp $((T0 - 3000)))" "grant: refused: #55 has gone on since the page was loaded" "no button, the label alone"
