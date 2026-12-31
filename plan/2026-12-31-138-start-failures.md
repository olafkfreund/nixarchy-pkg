---
status: approved
issue: 138
spec: spec/2026-12-31-138-start-failures.md
coders:
  1: codex # independent of #140 and self-checking; small tricky logic goes to Codex
tiers:
  1: "heavy — ordering of asynchronous completions, and the apply"
  2: "standard — a headless check against the real Quickshell, run by the manager"
reviewers:
  - codex (plan) # default plan reviewer
  - claude (diff) # Codex implements step 1
files:
  - PkgModel.qml
  - tests/qml/tst_pkgmodel.qml
  - tests/qml/tst_optionform.qml
  - tests/qml/tst_menu.qml
  - tests/qml/tst_card.qml
  - tests/qml/imports/Quickshell/Io/Process.qml
  - intent/2026-12-31-138-start-failures.md
  - spec/2026-12-31-138-start-failures.md
  - plan/2026-12-31-138-start-failures.md
dependencies: []
---

# Plan: a process that cannot start never blocks the panel

Covers #138 and #139. Built on #118 (`WriteProcess`).

A failed start sends only `runningChanged` to false: no stream end, no `exited`. A process that did start always sends `exited` before it.

- An inline `component AdapterProcess: Process` for `_reader`, `_pending`, `_optionsRefresh`, `_reindexer`, `_check`, `_inspector` and `_apply`, with `launch(args)` (raises `run`, clears `startSeen`, sets the command, starts), `onStarted` setting `startSeen`, and `startFailed()`, sent one turn (`Qt.callLater`) after `running` is false without `startSeen`, if `run` is unchanged. Not the exit: a read started from inside the previous answer's handler would inherit the previous exit.
- The present handlers for answers and exits stay. Each process adds a `startFailed` handler:
  - `_reader`: absorbed, report only if no message is on screen, run a waiting read
  - `_pending`: `_absorbPending` with the text as its error
  - `_optionsRefresh`: the failed refresh path with the text
  - `_reindexer`: `reindexing = false`, report
  - `_check`: what its exit does, deferred apply included; a check that was not cancelled gets the result "unknown" with the text
  - `_inspector`: a current inspection ends and reports the text; one that was given up stays silent
  - `_apply`: what its exit does without a record, plus a log line with the text
- The text: "the adapter could not be started".
- Both write outcome handlers call `refresh()` when there is no answer, and the failure stays on screen: a status read never replaces an urgent message, but still takes over the data (#139).

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Seven processes recover from a failed start | one test per process: failed start, message, then the same action answers; a failed read that was started by the previous answer; the headless run | pre-merge |
| O2 An unanswered write reads the files again | a test for both writers: after the refresh has answered with its own message, the new data is there and the failure still shown | pre-merge |
| O3 Everything else as before | the existing tests, not weakened | pre-merge |

## Steps

1. `PkgModel.qml` and the tests: tests first, see them fail, then the component and the handlers. → verify by `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint` and `bash tests/qml-load.sh`
   Deps: none
   Traps: `_searcher`, `_writer` and `_optWriter` keep their own rules apart from the refresh; `_apply` must not end while a record can still arrive; the stub needs `started`, sent when `running` becomes true unless the test said the next start fails; `_applyTerm` starts a terminal and is left out; a process may be started again from inside a handler.
   Skills: none
2. Headless run of the real Quickshell with an adapter that does not exist, then with one that answers, for all seven; a read that answers with a second one waiting that cannot start, then a third; and an unanswered write. Scratch script, not committed. → verify by the text of each failure and the result of each second try
   Deps: 1
   Traps: `QT_QPA_PLATFORM=offscreen`, own `XDG_*`, a fake adapter, never the live shell and never a real apply.
   Skills: none

## Post-merge

None. The change reaches the desktop with the next nixarchy pin.

## Tests

`nix flake check` and `bash tests/qml-load.sh` pass.

## Rollback

Revert the merge commit.

## Deviations

- A status read keeps a write's or an apply's failure on screen, as planned, but may replace or clear an error that a read itself reported. The plan protected every urgent message, so "the adapter could not be started" stayed after the adapter worked again (found by the diff review).
- A write whose answer cannot be read also makes the panel read the files again. The plan named only a missing answer.

## Evidence

- 1 red: `nix build path:<first version with the later tests>#checks.x86_64-linux.qml-tests` → 3 failed: a read's error not cleared, not replaced, and no refresh after an unreadable write answer
- 1 red: the same build with only the option form's suite and the old model → 2 failed, the two option write tests
- 1 red: `nix build path:<old PkgModel.qml with the new tests>#checks.x86_64-linux.qml-tests` → 11 failed, one or more per process
- 1: `nix build .#checks.x86_64-linux.{qml-tests,qml-lint,no-hardcoded-colours,no-text-multiplier,entry-points}` → all pass
- 1: `bash tests/qml-load.sh` → PASS: plugin QML compiles
- 2 red: `run2.sh <old PkgModel.qml> seven.qml` with the real Quickshell, headless → after the failed starts and with a working adapter, the queue, the options, the rebuild, the check and the apply stay blocked
- 2: `run2.sh <this branch> seven.qml` with the real Quickshell, headless → every failure says "the adapter could not be started", every second try answers; a waiting read that cannot start is followed by a third that answers
- O1: the `*_failed_start*` tests and the headless run → pass
- O2: `test_unanswered_write_refreshes_state_and_keeps_error`, `test_unanswered_option_write_refreshes_state_and_keeps_error` and the headless run (exit 3) → new data, failure still shown
- O3: the existing tests, unchanged → pass

## Review triage

- codex-plan r1: 3 findings
- codex-plan r1 F1 [blocker] a waiting read started from an answer inherits the previous exit => fixed (spec/2026-12-31-138-start-failures.md)
- codex-plan r1 F2 [blocker] the answer to the refresh can replace the write's failure => fixed (spec/2026-12-31-138-start-failures.md)
- codex-plan r1 F3 the flake view would report another text than O1 asks => fixed (spec/2026-12-31-138-start-failures.md)
- claude-diff r1: 5 findings
- claude-diff r1 F1 an error from a read outlives that read's recovery and hides newer messages => fixed (PkgModel.qml)
- claude-diff r1 F2 a write with an unreadable answer does not read the files again => fixed (PkgModel.qml)
- claude-diff r1 F3 launch() on a running apply could report a false failed start => rejected: the record is the adapter's last output and a new apply needs a fresh queue read and two presses; the older exit path has the same limit
- claude-diff r1 F4 the abandoned inspection test passes without the change => rejected: it guards the new handler and is not counted as a red test
- claude-diff r1 F5 the option form's description read has the same gap => rejected: outside #138, reported to the owner
