# shellcheck shell=bash
# tests/fake-gh.sh - the shared logger of a fake gh (iteration 98, #153). Sourced, never run; no step of its own.
# A test exports FAKE_GH_LIB="$here/tests/fake-gh.sh" and GH_LOG, and its fake gh begins with
#   . "$FAKE_GH_LIB"; fake_gh_log "$@"
#
# fake_gh_log <arg>... (decision 1): appends one line per call to $GH_LOG, nothing when GH_LOG is unset or empty. The
# program name is left out; the arguments are written in order, one space between them. An argument is bare when it
# is not empty and holds none of space, TAB, LF, CR, \ and "; every other argument (the empty one too) is quoted:
# " then the argument with \ -> \\, " -> \", TAB -> \t, LF -> \n, CR -> \r, then ". A call with no arguments is an
# empty line. Pure parameter expansion and printf '%s\n' (no printf %q, no other process), so bash 3.2 to 5 agree.
#
# fake_gh_expect <name> <expected file> (decision 2): reads $GH_LOG (a missing log counts as empty), replaces every
# occurrence of $FAKE_GH_TMP (when set and not empty) with <tmp>, and compares the result byte for byte with the file
# (cmp -s). On a mismatch: plain diff on standard error, then "FAIL: <name>: the gh calls differ from <file>", return 1.
# A missing file: "FAIL: <name>: <file> does not exist (UPDATE_GH_CALLS_FIXTURES=1 writes it)", return 1. With
# UPDATE_GH_CALLS_FIXTURES=1 it writes the result to the file, prints "updated <file>" on standard error, returns 0.
# The caller writes: fake_gh_expect ... || exit 1

fake_gh_log() {
  [ -n "${GH_LOG:-}" ] || return 0
  local line="" sep="" a q
  local tab=$'\t' lf=$'\n' cr=$'\r'
  for a in "$@"; do
    case "$a" in
      "" | *" "* | *"$tab"* | *"$lf"* | *"$cr"* | *\\* | *\"*)
        q=${a//\\/\\\\}
        q=${q//\"/\\\"}
        q=${q//$tab/\\t}
        q=${q//$lf/\\n}
        q=${q//$cr/\\r}
        a="\"$q\""
        ;;
    esac
    line="$line$sep$a"
    sep=" "
  done
  printf '%s\n' "$line" >> "$GH_LOG"
}

fake_gh_expect() {
  local name=$1 want=$2 got="" actual
  if [ -n "${GH_LOG:-}" ] && [ -f "$GH_LOG" ]; then
    # read every byte, the last LF included: append a sentinel and strip it again
    got=$(cat "$GH_LOG"; printf x)
    got=${got%x}
  fi
  if [ -n "${FAKE_GH_TMP:-}" ]; then
    got=${got//"$FAKE_GH_TMP"/<tmp>}
  fi
  if [ "${UPDATE_GH_CALLS_FIXTURES:-}" = 1 ]; then
    printf '%s' "$got" > "$want"
    echo "updated $want" >&2
    return 0
  fi
  if [ ! -f "$want" ]; then
    echo "FAIL: $name: $want does not exist (UPDATE_GH_CALLS_FIXTURES=1 writes it)" >&2
    return 1
  fi
  actual=$(mktemp "${TMPDIR:-/tmp}/nightmill-fake-gh.XXXXXX") || return 1
  printf '%s' "$got" > "$actual"
  if cmp -s "$want" "$actual"; then
    rm -f "$actual"
    return 0
  fi
  diff "$want" "$actual" >&2
  echo "FAIL: $name: the gh calls differ from $want" >&2
  rm -f "$actual"
  return 1
}
