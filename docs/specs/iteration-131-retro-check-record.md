# Iteration 131: the retrospective agent file describes the local check record as `tests/check.sh` writes it

Status: draft, awaiting approval (#649)

Story #649 of epic #645 (the findings of the retrospective started 2026-12-23T20:05:23Z). The `ci` scope of
`agents/retrospective.md` says the local check record holds "one line per step of the check, with its time", but
`tests/check.sh` (`write_record`) replaces the record with one line of six tab-separated fields, of which only the
slowest step is a step. This iteration rewrites that parenthesis in `agents/retrospective.md` to name the six fields as
the header of `tests/check.sh` names them and adds a `CHANGELOG.md` bullet. No script and no test changes.

## Story trigger and manual check

Story trigger: none. The change is not one of `escalation.storyTriggers`: no status or who sets it changes, no config
key is added, renamed or removed, and the slot marker format does not change.

The manual check applies: `agents/retrospective.md` is under `agents`, one of `verification.manualCheckPaths`. No
script changes, so no smoke step is added.

## Facts this rests on

Read on commit `5ec3825` (main):

- `agents/retrospective.md:23`: "the local check record (one line per step of the check, with its time)".
- `tests/check.sh:69-70` (header): a full or `--affected` run that was not interrupted "writes one line, <stamp> TAB
  <mode> TAB <passed|failed> TAB <total seconds> TAB <slowest step> TAB <its seconds>, to <git common
  dir>/nightmill-check.tsv".
- `tests/check.sh:782-803` (`write_record`): one `printf` of six fields to a temporary file, then `mv -f` over the
  record, so the record always holds exactly one line, that of the last full or `--affected` run.
- `skills/retro/SKILL.md:118` names the record `<git common dir>/nightmill-check.tsv` and says it may be missing; it
  does not describe its lines and needs no change. `README.md:885` only names "the local check record"; no change.

The finding still holds.

## Decisions

1. **The new text.** In the `ci` bullet of `agents/retrospective.md`, the parenthesis "(one line per step of the check,
   with its time)" becomes: "(one line, replaced by each full or `--affected` run of `tests/check.sh`: `<stamp>`,
   `<mode>`, `<passed|failed>`, `<total seconds>`, `<slowest step>` and `<its seconds>`, separated by tabs; it holds no
   other step's time)". The rest of the bullet is unchanged. Reason: it names what is in the file and what is not, so
   the agent looks for the other steps' times in the CI data and the check script rather than in the record.
2. **The field names in backticks**, each exactly as in the header of `tests/check.sh` (angle brackets included); the
   header's `<total seconds>` is wrapped across `tests/check.sh:69-70`, and the agent file writes it on one line.
3. **No new automated test.** The sentence is agent prose that no script or skill parses, not a contract; a lint that
   greps it would pin wording (iteration 73 decision 5, iteration 76 decision 5), and the issue asks for none. The
   criterion is shown by the diff, the review against this spec, a green check and the manual check.

## Criteria and rules

| # | Acceptance criterion | Rule (decision or section) |
|---|---|---|
| 1 | `agents/retrospective.md` no longer says `one line per step of the check`, and it names the fields `<stamp>`, `<mode>`, `<passed|failed>`, `<total seconds>`, `<slowest step>` and `<its seconds>` as in the header of `tests/check.sh` | Decisions 1, 2 and 3 |

## Tests

- No new automated test (decision 3). `bash tests/check.sh` stays green.
- Criterion 1, by the reviewer against the diff: `grep -F 'one line per step of the check' agents/retrospective.md`
  finds nothing, and the `ci` bullet holds each of `` `<stamp>` ``, `` `<mode>` ``, `` `<passed|failed>` ``,
  `` `<total seconds>` ``, `` `<slowest step>` `` and `` `<its seconds>` `` in that order, as in decision 1.
- What only the manual check shows: that a `ci` retrospective reads the record as one line and takes the other steps'
  times from the CI data and the check script.
- Manual check: in a real project with `claude --plugin-dir <this checkout>`, run a full `bash tests/check.sh` once so
  the record exists, then `/nightmill:retro` with scope `ci`; watch the agent read
  `<git common dir>/nightmill-check.tsv` and confirm its findings cite no per-step time from the record other than
  the slowest step.

## Files touched

- `agents/retrospective.md`: the parenthesis of the `ci` bullet (decision 1), one to three lines rewrapped.
- `CHANGELOG.md`: under `Unreleased`, the bullet:
  `- Iteration 131 (#649): agents/retrospective.md describes the local check record as tests/check.sh writes it: one line, replaced by each full or --affected run, with <stamp>, <mode>, <passed|failed>, <total seconds>, <slowest step> and <its seconds>, and no other step's time.`
- `docs/specs/iteration-131-retro-check-record.md`: this spec.

## Risks

- Without a test, a later change of the record's fields in `tests/check.sh` can leave the agent file behind again.
  Accepted: the next `ci` retrospective would find it, as it found this one.
- Wording only; no behaviour of a script changes, so no run can break.

## Size estimate

S: about 3 lines in `agents/retrospective.md` and 1 in `CHANGELOG.md`; about 4 changed lines besides the spec.

## Not done

- `tests/check.sh` keeps writing one line, replaced on each run; it does not start writing one line per step.
- `skills/retro/SKILL.md`, `README.md`, `scripts/status.sh` and `tests/lint.sh` do not change; no test is added.
- The check's time budget (the check over its budget at this story's pick) is not addressed.
