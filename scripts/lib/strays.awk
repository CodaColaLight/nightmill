# scripts/lib/strays.awk - the rules of scripts/strays.sh (iteration 81, #328; docs/specs/iteration-81-stray-processes.md
# decisions 2, 3 and 7): which process belongs to a run of this project (a candidate), which candidate is a leftover and
# why, the order, the cleaning of the command and both output forms. It only reads.
#
# Input (standard input or the file named): one process per line, tab separated, the form of NIGHTMILL_PROCS_FIXTURE:
#   <pid> <ppid> <start, seconds since 1970> <cpu %> <MB or -> <state> <mark: 1, 0 or -> <cwd> <command>
# (a command holding a tab is joined again). Variables (-v):
#   SELF    the pid of strays.sh (it, its ancestors and its descendants are never looked at)
#   MAIN    the main checkout, symbolic links resolved
#   ROOT    the worktree root, symbolic links resolved; empty without a worktrees section (no slots)
#   SLOTS   a file of slot.sh --status --porcelain (may be empty)
#   LEDGER  the ledger file (may be missing)
#   NOW     the clock, seconds since 1970
#   LIMIT   limits.minutesPerIssue in minutes
#   PORCELAIN 1 for the porcelain form, else the text form
BEGIN {
  FS = "\t"
  FLOOR = 600; GRACE = 60; BUSY = 10
  cc = sprintf("[%c-%c%c]", 1, 31, 127)
  if (SLOTS != "") {
    while ((getline l < SLOTS) > 0) {
      split(l, f, "\t")
      sstate[f[1]] = f[2]; sagent[f[1]] = f[6]; sstep[f[1]] = f[9]
    }
    close(SLOTS)
  }
  nl = 0
  if (LEDGER != "") {
    while ((getline l < LEDGER) > 0) {
      split(l, f, "\t")
      e = epoch(f[2])
      if (e < 0 || f[3] !~ /^[0-9]+$/) continue
      nl++
      lslot[nl] = f[3] + 0; le[nl] = e; lstamp[nl] = f[2]
      lname[nl] = (f[5] != "" ? f[5] : f[1])
    }
    close(LEDGER)
  }
  n = 0
}

# epoch(YYYY-MM-DDTHH:MM:SS[Z]): seconds since 1970 read as UTC, -1 for another form (ledger_epoch of lib/ledger.sh)
function epoch(s,   y, m, d, era, yoe, doy, doe) {
  if (s !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/) return -1
  y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
  if (m <= 2) y--
  era = int(y / 400)
  yoe = y - era * 400
  doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
  doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
  return (era * 146097 + doe - 719468) * 86400 + substr(s, 12, 2) * 3600 + substr(s, 15, 2) * 60 + substr(s, 18, 2)
}

# duration(seconds): 0s, 42s, 1m05s, 39m00s, 1h40m (ledger_duration of lib/ledger.sh)
function duration(t) {
  if (t < 0) t = 0
  if (t < 60) return sprintf("%ds", t)
  if (t < 3600) return sprintf("%dm%02ds", int(t / 60), t % 60)
  return sprintf("%dh%02dm", int(t / 3600), int((t % 3600) / 60))
}

# clean(command): each C0 control character and DEL removed, each run of spaces one space, cut to 80 with "..."
function clean(s) {
  gsub(cc, "", s)
  gsub(/  +/, " ", s)
  sub(/^ /, "", s); sub(/ $/, "", s)
  if (length(s) > 80) s = substr(s, 1, 80) "..."
  return s
}

# first word's basename, without .exe
function name_of(c,   w) {
  w = c; sub(/ .*/, "", w); sub(/.*\//, "", w); sub(/\.[Ee][Xx][Ee]$/, "", w)
  return w
}

function is_claude(i) { return name_of(cmd[i]) == "claude" || index(cmd[i], "claude-code") > 0 }

# under(path, dir): path is dir or below it
function under(p, d) { return d != "" && (p == d || substr(p, 1, length(d) + 1) == d "/") }

{
  c = $9
  for (j = 10; j <= NF; j++) c = c "\t" $j
  n++
  pid[n] = $1 + 0; ppid[n] = $2 + 0; start[n] = $3 + 0; cpu[n] = $4 + 0; mb[n] = $5; state[n] = $6
  mark[n] = $7; cwd[n] = $8; cmd[n] = c
  row[$1 + 0] = n
}

END {
  # strays.sh and its ancestors
  p = SELF + 0; steps = 0
  while (p > 0 && !(p in anc) && steps < 4096) { anc[p] = 1; if (!(p in row)) break; p = ppid[row[p]]; steps++ }
  k = 0; m = 0
  for (i = 1; i <= n; i++) {
    # 1. the place
    place = ""
    if (ROOT != "" && substr(cwd[i], 1, length(ROOT) + 6) == ROOT "/slot-") {
      rest = substr(cwd[i], length(ROOT) + 7)
      sn = rest; sub(/\/.*/, "", sn)
      if (sn ~ /^[1-9][0-9]?[0-9]?$/) place = sn
    }
    if (place == "" && under(cwd[i], MAIN)) place = "M"
    if (place == "") continue
    # 2. not the script, an ancestor or a descendant of it
    if (pid[i] in anc) continue
    desc = 0; claude_anc = 0; p = ppid[i]; steps = 0
    while (p > 0 && steps < 4096) {
      if (p == SELF + 0) { desc = 1; break }
      if (!(p in row)) break
      if (is_claude(row[p])) claude_anc = 1
      if (ppid[row[p]] == p) break
      p = ppid[row[p]]; steps++
    }
    if (desc) continue
    # 3. not a Claude Code process; 4. not a zombie
    if (is_claude(i)) continue
    if (substr(state[i], 1, 1) == "Z") continue
    # 5. in the main checkout only on evidence that a run started it
    # Orphaned: its parent is pid 1 or named systemd, init or launchd, or it reaches such a parent through ancestors
    # that are in the checkout too (a background list "( cd ... && cmd & )" leaves its own orphaned subshell between)
    if (place == "M" && !claude_anc) {
      if (mark[i] != "1") continue
      orphan = 0; q = i; steps = 0
      while (steps < 4096) {
        pp = ppid[q]
        if (pp == 1) { orphan = 1; break }
        if (!(pp in row)) break
        pn = name_of(cmd[row[pp]])
        if (pn == "systemd" || pn == "init" || pn == "launchd") { orphan = 1; break }
        if (!under(cwd[row[pp]], MAIN) || row[pp] == q) break
        q = row[pp]; steps++
      }
      if (!orphan) continue
    }
    k++
    age = NOW - start[i]
    if (age < FLOOR) continue
    key = ""; text = ""
    if (place != "M") {
      if (!(place in sstate) || sstate[place] == "free") { key = "no-slot"; text = "slot " place " is free" }
      else if (sstep[place] == "take-died") { key = "no-slot"; text = "slot " place "'s take died" }
      if (key == "") {
        best = 0
        for (j = 1; j <= nl; j++)
          if (lslot[j] == place + 0 && le[j] > start[i] + GRACE && (best == 0 || le[j] >= le[best])) best = j
        if (best) { key = "outlived-step"; text = "outlived its step (slot " place " recorded " lname[best] " at " lstamp[best] ")" }
      }
    }
    if (key == "" && cpu[i] >= BUSY && !claude_anc && \
        (place == "M" || (sagent[place] != "running" && sstep[place] != "taking"))) {
      key = "no-run"; text = "busy with no run behind it"
    }
    if (key == "" && age > LIMIT * 60) { key = "too-long"; text = "running longer than limits.minutesPerIssue (" LIMIT " min)" }
    if (key == "") continue
    m++
    o_pid[m] = pid[i]; o_slot[m] = (place == "M" ? "" : place); o_age[m] = age; o_cpu[m] = cpu[i]
    o_mb[m] = (mb[i] ~ /^[0-9]+$/ ? mb[i] : "-"); o_key[m] = key; o_text[m] = text; o_cmd[m] = clean(cmd[i])
    ord[m] = m
  }
  # processor use, highest first, then age, oldest first, then pid
  for (a = 2; a <= m; a++) {
    v = ord[a]; b = a - 1
    while (b >= 1 && before(v, ord[b])) { ord[b + 1] = ord[b]; b-- }
    ord[b + 1] = v
  }
  if (PORCELAIN == 1) {
    printf "checked\t%d\n", k
    for (a = 1; a <= m; a++) {
      x = ord[a]
      printf "stray\t%d\t%s\t%d\t%d\t%s\t%s\t%s\n", o_pid[x], o_slot[x], o_age[x], o_cpu[x], o_mb[x], o_key[x], o_cmd[x]
    }
  } else if (m == 0) {
    printf "stray: none (%d processes of this project looked at)\n", k
  } else {
    for (a = 1; a <= m; a++) {
      x = ord[a]
      printf "stray: process %d, %s, running %s, CPU %d%%, %s, %s: %s\n", o_pid[x], \
        (o_slot[x] == "" ? "no slot" : "slot " o_slot[x]), duration(o_age[x]), o_cpu[x], \
        (o_mb[x] == "-" ? "memory unknown" : "memory " o_mb[x] " MB"), o_text[x], o_cmd[x]
    }
    printf "stray: %d leftover; nothing was stopped (the maintainer decides)\n", m
  }
}

function before(u, w) {
  if (o_cpu[u] != o_cpu[w]) return o_cpu[u] > o_cpu[w]
  if (o_age[u] != o_age[w]) return o_age[u] > o_age[w]
  return o_pid[u] < o_pid[w]
}
