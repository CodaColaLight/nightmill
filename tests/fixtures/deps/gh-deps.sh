# shellcheck shell=bash
# tests/fixtures/deps/gh-deps.sh - the answer of a fake gh to the dependency query (iteration 141, #521): the gh api
# graphql call whose query names blockedBy. A fake gh hands the call over with: exec bash "$FAKE_DEPS" "$@".
# gh-deps.awk reads the query as it is written (aliases, fragments, variables) and answers each field from the fixture,
# so no test depends on the wording of the query; only the repository is asked with issue(number: <n>).
#
#   DEPS_FIX           the fixture, one issue per line, six tab-separated columns:
#                        number, state (OPEN, CLOSED, MISSING), stateReason (COMPLETED, NOT_PLANNED, -), cards, body,
#                        blockedBy
#                      cards, comma separated: <status> (the card on project 1), arch:<status> (archived), other:<status>
#                      (a card on project 7), @ (a card without status), board (the status in DEPS_BOARD), - (none).
#                      body: the inside of a JSON string (\n, \r, \" written as such), or -. blockedBy, comma separated:
#                      <n> or <n>@<owner>/<repo>, or -. An issue that is not listed is open, at Ready (with DEPS_BOARD:
#                      at its status there) and depends on nothing.
#   DEPS_BOARD         a board TSV of the driver tests (number, status, ...): the status of a card of kind board
#   DEPS_STATUS_FIELD  the name of the status field (default Status)
#   DEPS_MODE          fail, slow, rate, internal, norepo: the call fails in that way
#   DEPS_LOG           gets one line per call, 'deps <n> <n> ...', the numbers asked in ascending order
here=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
q=""
vars=""
prev=""
for a in "$@"; do
  case "$prev" in
    -f | -F | --field | --raw-field)
      case "$a" in
        query=*) q=${a#query=} ;;
        *=*) vars="$vars$a"$'\n' ;;
      esac ;;
  esac
  prev=$a
done
Q=$q VARS=$vars LC_ALL=C awk -f "$here/gh-deps.awk" < /dev/null
rc=$?
[ "$rc" != 9 ] || exec sleep 5
exit "$rc"
