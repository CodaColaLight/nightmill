# shellcheck shell=bash disable=SC2154
# tests/companion-grant-2.part.sh - the cases of criterion 2 of iteration 148 (#528;
# docs/specs/iteration-148-one-more-run-grant.md): the button grants one run for that issue only and changes no limit.
# tests/smoke-companion.sh sources it, after its helpers of the grants; it does not run on its own.

echo "== grant, click: one grant line for that issue with who and when, and nothing else changes"
new_server grant148-click
click_rows
value=$(grant_value 31 "grant, click") || exit 1
[ "$value" = "31 $(stamp $((T0 - 3600)))" ] || fail "grant, click: the button's value is '$value'"
record=$(cat "$slots/ledger.tsv")
config_sum=$(cksum < "$main/.claude/nightmill.json")
head_before=$(git -C "$main" for-each-ref; git -C "$main" status --porcelain)
: > "$GH_LOG"
grant_click "$value" "grant, click"
[ "$(tr -d '\r' < "$slots/ledger.tsv")" = "$record
$(grant_line t "$(stamp $((T0 - 3600)))" cost 31)" ] || fail "grant, click: the record is not the old one and one grant line:
$(cat "$slots/ledger.tsv")"
[ "$(cksum < "$main/.claude/nightmill.json")" = "$config_sum" ] || fail "grant, click: the configuration changed"
[ "$(git -C "$main" for-each-ref; git -C "$main" status --porcelain)" = "$head_before" ] ||
  fail "grant, click: the checkout or its refs changed"
[ ! -s "$GH_LOG" ] || fail "grant, click: gh was called: $(cat "$GH_LOG")"
[ "$(grant_list "$slots/ledger.tsv")" = 31 ] ||
  fail "grant, click: the scripts see the open grants '$(grant_list "$slots/ledger.tsv")', 31 expected"
[ "$(q "SELECT count(*) FROM record WHERE kind = 'grant'")" = 1 ] || fail "grant, click: the copy has no grant line at once"
newest "grant: #31 gets one more run" "grant, click"
gpage "grant, click: the page at once" <<'PY'
need(not is_error("grant: #31 gets one more run"), "a grant is marked as an error")
no_button(31)
button_at(32, -3500)
want(31, "cost", "$26.00 of $25.00")
PY
record=$(cat "$slots/ledger.tsv")
grant_click "$value" "grant, the same click twice"
[ "$(cat "$slots/ledger.tsv")" = "$record" ] || fail "grant, the same click twice: the record changed"
newest "grant: refused: #31 already has one more run" "grant, the same click twice"
gpage "grant, the same click twice" <<'PY'
need(is_error("grant: refused: #31 already has one more run"), "a refusal is not marked as an error")
PY

echo "== grant, click: two at once give one line and one refusal"
new_server grant148-twice
click_rows
value=$(grant_value 31 "grant, two at once") || exit 1
py - "$PORT" "$(grant_body "$value")" > "$tmp/twice" <<'PY'
import http.client, sys, threading
port, body = int(sys.argv[1]), sys.argv[2]
barrier, got = threading.Barrier(2), []

def post():
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=60)
    barrier.wait()
    c.request("POST", "/grant", body, {"Origin": "http://127.0.0.1:%d" % port,
                                       "Content-Type": "application/x-www-form-urlencoded"})
    got.append(c.getresponse().status)

threads = [threading.Thread(target=post) for _ in range(2)]
for t in threads:
    t.start()
for t in threads:
    t.join()
print(" ".join(str(s) for s in got))
PY
[ "$(tr -d '\r' < "$tmp/twice")" = "303 303" ] || fail "grant, two at once: the answers are $(cat "$tmp/twice")"
[ "$(grant_lines)" = "$(grant_line t "$(stamp $((T0 - 3600)))" cost 31)" ] ||
  fail "grant, two at once: the grant lines: $(grant_lines)"
load "grant, two at once"
qpage "grant, two at once" <<'PY'
need(sorted(results()) == ["grant: #31 gets one more run", "grant: refused: #31 already has one more run"],
     "the results are %s" % results())
PY

echo "== grant, click: every refusal writes nothing; the record is read, not the copy"
new_server grant148-refused
grant_rows <<'PY'
item(31, "In progress"); item(32, "In progress"); item(33, "In progress"); item(34, "Done"); item(35, "In progress")
stop(-3600, 31, "cost"); stop(-3500, 32, "decision", "findings 2 and 3 need a decision")
stop(-3400, 33, "cost"); grant(-3000, 33, -3400); use(-2000, 33, -3000)
stop(-3300, 34, "cost"); stop(-3200, 99, "cost"); stop(-3100, 35, "cost")
PY
refused_click "31 $(stamp $((T0 - 7200)))" "grant: refused: #31 has gone on since the page was loaded" "grant, an old stop time"
refused_click "32 $(stamp $((T0 - 3500)))" "grant: refused: #32 was not stopped by a limit" "grant, not a limit"
refused_click "33 $(stamp $((T0 - 3400)))" "grant: refused: #33 already has one more run" "grant, a grant in use"
refused_click "34 $(stamp $((T0 - 3300)))" "grant: refused: #34 is not an open task" "grant, an issue at Done"
refused_click "99 $(stamp $((T0 - 3200)))" "grant: refused: #99 is not an open task" "grant, an issue the copy does not have"
# the run went on after the last sync: only ledger.tsv says so
printf 'stop-end\t%s\t\t%s\t\t\t\t\t\t\t35\n' "$(stamp $((T0 - 100)))" "$(stamp $((T0 - 3100)))" >> "$slots/ledger.tsv"
refused_click "35 $(stamp $((T0 - 3100)))" "grant: refused: #35 has gone on since the page was loaded" "grant, no longer stopped"
printf 'stop\t%s\t\t1\tcost\t\tagain\t\t\t\t31\n' "$(stamp $((T0 - 50)))" >> "$slots/ledger.tsv"
refused_click "31 $(stamp $((T0 - 3600)))" "grant: refused: #31 has gone on since the page was loaded" "grant, another stop"
rm -f "$slots/ledger.tsv"
mkdir "$slots/ledger.tsv"
grant_click "31 $(stamp $((T0 - 3600)))" "grant, a record that cannot be read"
load "grant, a record that cannot be read"
qpage "grant, a record that cannot be read" <<'PY'
got = results()[0] if results() else ""
need(re.match(r"grant: failed: .", got), "the newest result is '%s', 'grant: failed: <reason>' expected" % got)
need(is_error(got), "a failure is not marked as an error")
PY
rmdir "$slots/ledger.tsv"

echo "== grant, requests: only the page's own form with its one field reaches a grant"
new_server grant148-requests
click_rows
value=$(grant_value 31 "grant, requests") || exit 1
good=$(grant_body "$value")
record=$(cksum < "$slots/ledger.tsv")
# no_grant <status> <case> <send arguments>...: no_change, and the record unchanged
no_grant() {
  no_change "$@"
  [ "$(cksum < "$slots/ledger.tsv")" = "$record" ] || fail "$2: the record changed: $(cat "$slots/ledger.tsv")"
}
for origin in "-" "null" "http://pages.example.com" "https://127.0.0.1:$PORT" "http://127.0.0.1:1" "http://localhost:$PORT" \
  "http://127.0.0.1:$PORT http://127.0.0.1:$PORT"; do
  no_grant 403 "grant, requests: the Origin '$origin'" POST /grant "$good" "$origin" "127.0.0.1:$PORT"
done
no_grant 403 "grant, requests: a foreign Host with its own Origin" POST /grant "$good" "" "pages.example.com:$PORT"
for body in "grant=31" "grant=31+yesterday" "grant=" "" "${good/grant=31/grant=031}" "${good/grant=31/grant=0}" \
  "$good%0A" "$good&$good" "$good&status=Done" "${good/grant=/change=}" '{"grant": "31"}'; do
  no_grant 400 "grant, requests: the body '$body'" POST /grant "$body"
done
no_grant 400 "grant, requests: JSON" POST /grant '{"grant": "31"}' "" "" "application/json"
no_grant 400 "grant, requests: a form sent as text" POST /grant "$good" "" "" "text/plain"
no_grant 400 "grant, requests: a grant sent to the queue" POST /queue "$good"
no_grant 413 "grant, requests: a body over 1000 bytes" POST /grant "" "" "" "" 1001
no_grant 413 "grant, requests: a length that is no number" POST /grant "" "" "" "" "many"
no_grant 411 "grant, requests: no length" POST /grant "" "" "" "" "-"
status_is 404 "grant, requests: GET of /grant" /grant
status_is 404 "grant, requests: HEAD of /grant" /grant HEAD
[ "$(cksum < "$slots/ledger.tsv")" = "$record" ] || fail "grant, requests: GET changed the record"
