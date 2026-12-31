---
status: draft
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

- An inline `component AdapterProcess: Process` for `_reader`, `_pending`, `_optionsRefresh`, `_reindexer`, `_check`, `_inspector` and `_apply`, with `launch(args)` (raises `run`, clears `exitSeen`, sets the command, starts) and `startFailed()`, sent one turn (`Qt.callLater`) after `running` became false, if `run` is unchanged and no exit was seen.
- The present handlers for answers and exits stay. Each process adds a `startFailed` handler, which does nothing if its answer was already absorbed:
  - `_reader`: absorbed, report only if no message is on screen, run a waiting read
  - `_pending`: `_absorbPending` with the text as its error
  - `_optionsRefresh`: the failed refresh path with the text
  - `_reindexer`: `reindexing = false`, report
  - `_check`: what its exit does, deferred apply included; a check that was not cancelled gets the result "unknown" with the text
  - `_inspector`: what its exit does without an answer
  - `_apply`: what its exit does without a record, plus a log line with the text
- The text: "the adapter could not be started".
- Both write outcome handlers call `refresh()` when there is no answer, and the failure stays on screen (#139).

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Seven processes recover from a failed start | one test per process: failed start, message, then the same action answers; the headless run | pre-merge |
| O2 An unanswered write reads the files again | a test for both writers: one refresh, the failure still shown | pre-merge |
| O3 Everything else as before | the existing tests, not weakened | pre-merge |

## Steps

1. `PkgModel.qml` and the tests: tests first, see them fail, then the component and the handlers. → verify by `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint` and `bash tests/qml-load.sh`
   Deps: none
   Traps: `_searcher`, `_writer` and `_optWriter` keep their own rules apart from the refresh; `_apply` must not end while a record can still arrive; `deliver()` in the stub ends a process without `exited`; `_applyTerm` starts a terminal and is left out; a process may be started again from inside a handler.
   Skills: none
2. Headless run of the real Quickshell with an adapter that does not exist, then with one that answers, for all seven, and an unanswered write. Scratch script, not committed. → verify by the text of each failure and the result of each second try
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

None yet.

## Evidence

## Review triage
