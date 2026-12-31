---
status: approved
issue: 118
spec: spec/2026-12-31-118-one-write-outcome.md
coders:
  1: codex # independent of the other two issues and self-checking; small tricky logic goes to Codex
tiers:
  1: "heavy — ordering of asynchronous completions"
  2: "standard — a headless check against the real Quickshell, run by the manager"
reviewers:
  - codex (plan) # default plan reviewer
  - claude (diff) # Codex implements step 1, so another provider reviews
files:
  - PkgModel.qml
  - tests/qml/tst_pkgmodel.qml
  - tests/qml/tst_optionform.qml
  - tests/qml/tst_menu.qml
  - tests/qml/tst_card.qml
  - tests/qml/imports/Quickshell/Io/Process.qml
  - intent/2026-12-31-118-one-write-outcome.md
  - spec/2026-12-31-118-one-write-outcome.md
  - plan/2026-12-31-118-one-write-outcome.md
dependencies: []
---

# Plan: one outcome per write

The panel runs one write at a time and clears `busy` on the answer or on the exit, whichever comes first. An adapter that cannot be started sends neither, so the panel stays blocked for good.

Decisions from the spec:

- An inline `component WriteProcess: Process` in `PkgModel.qml` serves `_writer` and `_optWriter`. Per request it keeps `answer`, `exitCode`, `ended`, `settled` and a `request` number, and sends `outcome(answer, exitCode)` once.
- Starting a request resets this state before `running` becomes true.
- The answer and the exit are only stored. `runningChanged` to false marks the end: with an answer the outcome is sent now, without one through `Qt.callLater` if `request` is unchanged and still unsettled. An answer after the end but before that call settles it.
- An answer after the request settled without one only calls `refresh()`.
- A blank answer is no answer.
- `busy` is cleared in the outcome handler and nowhere else, before anything that may start a write. The option handler copies its path and scope first, because a `busyChanged` listener may start the next option write at once.
- `writeOption()` refuses while `busy` or `applying`, before it changes any state, and returns whether it started.
- Texts: "the adapter could not be started" without an exit code, else "the adapter ended without answering (exit N)"; both end with "; nothing is known to be written".
- Real order in the locked Quickshell: `running` reads false, then `streamFinished`, `exited`, `runningChanged`; a failed start sends only `runningChanged`.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 One answer, one outcome, in both orders | new tests in `tst_pkgmodel.qml` for both writers: answer first; end first with the answer before the delayed call; answer after it, which gives one failure, one refresh and no second outcome | pre-merge |
| O2 No answer or no start: one failure, panel usable | new tests for both writers; step 2 against the real Quickshell | pre-merge |
| O3 Nothing starts early, nothing old ends a newer write | new tests: a write, `apply()` and `applyInTerminal()` refused until settled; `writeOption()` refused while either writer runs, and the first still ends with its own result; an option write started from `busyChanged` with another path stays busy, and each reports its own path, scope and result | pre-merge |

## Steps

1. `PkgModel.qml` (`_writer`, `writeOption`, `_optWriter`, `write`): write the tests first and see them fail, then add `WriteProcess` and use it for both. Keep the option answer handling (null, `ok: false`, success with `refresh()`) and `_absorb(text, true)` as they are, moved into the outcome handlers. Update the comments that describe the old rule. In the `Process` stub, add helpers for the real sequence and a failed start; existing tests that set `busy` by hand go through `write` or `writeOption`. → verify by `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint`
   Deps: none
   Traps: colours and sizes come from the theme; no new file; a test that is changed must still prove what it proved; do not touch `_reader`, `_searcher`, `_check` or `_apply`.
   Skills: none
2. Headless run of the real Quickshell with this `PkgModel.qml`: an adapter that answers, one that exits silently, one that does not exist, then a normal write again. Scratch script, not committed. → verify by the exact text of each result (the answer; exit code 3; could not be started), one outcome each, `busy` false after each, and the last write accepted
   Deps: 1
   Traps: `QT_QPA_PLATFORM=offscreen`, own `XDG_*` and never the live shell.
   Skills: none

## Post-merge

None. The change reaches the desktop with the next nixarchy pin.

## Tests

`nix flake check` and `bash tests/qml-load.sh` pass.

## Rollback

Revert the merge commit.

## Deviations

None. The general writer now also reports a silent exit with code 0; before, it said "could not read the adapter".

## Evidence

- 1 red: `nix build path:<old PkgModel.qml with the new tests>#checks.x86_64-linux.qml-tests` → 15 failed, among them the failed start with `busy` still true
- 1: `nix build .#checks.x86_64-linux.{qml-tests,qml-lint,no-hardcoded-colours,no-text-multiplier,entry-points}` → all pass
- 1: `bash tests/qml-load.sh` → PASS: plugin QML compiles
- 2 red: `run.sh <old PkgModel.qml>` with the real Quickshell, headless → after the adapter that does not exist, `busy=true` and every later write refused
- 2: `run.sh <this branch>` with the real Quickshell, headless → "written", "ended without answering (exit 3)", "could not be started", then "written" again, for both writers; one outcome per option write, `busy=false` after each
- O1: `test_write_outcome` (answer first, end first, late answer; both writers) → pass
- O2: `test_write_outcome` (silent, blank, failed start; both writers) and the headless run → pass
- O3: `test_write_outcome`, `test_option_write_restarted_from_busy_changed`, `test_write_refused_while_applying` → pass

## Review triage

- codex-plan r1: 3 findings
- codex-plan r1 F1 [blocker] O1 promises more than the design delivers for an answer after the cutoff => fixed (intent/2026-12-31-118-one-write-outcome.md)
- codex-plan r1 F2 [blocker] an option write started while busy clears can receive the previous result => fixed (spec/2026-12-31-118-one-write-outcome.md)
- codex-plan r1 F3 writeOption() does not refuse an overlapping write => fixed (spec/2026-12-31-118-one-write-outcome.md)
- claude-diff r1: 2 findings
- claude-diff r1 F1 a write that ends without an answer does not refresh the panel => rejected: as before this change and outside the approved spec, which refreshes only for a late answer
- claude-diff r1 F2 a flake add without an answer leaves pendingDeclare set => rejected: as before this change; the reviewer found no wrong result from it, and the next write clears or replaces it
