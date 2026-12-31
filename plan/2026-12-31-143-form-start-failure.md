---
status: approved
issue: 143
tiers:
  1: "standard — small new logic in one file, with regression tests"
  2: "light — a scratch check, no committed code"
reviewers:
  - codex (plan) # default plan reviewer
  - codex (diff) # Claude implements, so another provider reviews
files:
  - OptionForm.qml
  - tests/qml/tst_optionform.qml
  - plan/2026-12-31-143-form-start-failure.md
dependencies: []
---

# Plan: the option form says when the adapter cannot start

## Why

The form reads an option's description with its own process and recovers only in `onExited`. A process that cannot start sends no `exited`, only `runningChanged` to false. The form then shows neither the option nor a reason, and after a `<name>` was chosen it ignores Return for good.

## Proposed outcome

- **O1.** When the adapter cannot start, the form says "the adapter could not be started; that option could not be read", for a first read and for the read after a `<name>` was chosen.
- **O2.** Opening an option after that works as before, and every other failure keeps its present text.

## Design

The `describe` process in `OptionForm.qml` remembers that it started (`onStarted`), and forgets it when `running` becomes false. If `running` becomes false without a start, it runs the check that `onExited` has today, one turn later, with the new text. The check moves into one function that both use.

Rejected: using `AdapterProcess` from `PkgModel.qml`. It is an inline component of that file, and moving it to its own file is a larger change than this one.

Risk: a process that did start must never report a failed start. Quickshell sends `started` for each of those before it ends.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 The form says that the adapter could not be started | two tests, first read and concrete read; a headless run of the real Quickshell | pre-merge |
| O2 A second try works, other failures as before | the same tests open the option again; the existing tests, with the exact text of an exit without an answer and of an unreadable answer | pre-merge |

## Steps

1. `tests/qml/tst_optionform.qml`, then `OptionForm.qml` (`describe`, about line 71): tests first, see them fail, then the change. → verify by `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint` and `bash tests/qml-load.sh`
   Deps: none
   Traps: exit and answer come in either order in the stub; a closed form must stay silent.
   Skills: none
2. Headless run of the real Quickshell, scratch script, not committed: create the form, point `model.script` at a missing file, call `begin`, read the error; then a working adapter and `begin` again; then a concrete read that cannot start. → verify by the exact text and the option of the second try
   Deps: 1
   Traps: `QT_QPA_PLATFORM=offscreen`, own `XDG_*`, never the live shell.
   Skills: none

## Post-merge

None. The change reaches the desktop with a nixarchy pin.

## Tests

`nix flake check` and `bash tests/qml-load.sh` pass.

## Rollback

Revert the merge commit.

## Deviations

None yet.

## Evidence

- 1 red: `nix build path:<old OptionForm.qml with the new tests>#checks.x86_64-linux.qml-tests` → 2 failed: the first read and the concrete read that cannot start
- 1: `nix build .#checks.x86_64-linux.{qml-tests,qml-lint,no-hardcoded-colours,no-text-multiplier,entry-points}` → all pass
- 1: `bash tests/qml-load.sh` → PASS: plugin QML compiles
- 2 red: the same headless script with the old form → no error text; the concrete read stays waiting
- 2: real Quickshell, headless, with the installed shell's modules → both reads say "the adapter could not be started; that option could not be read"; the second try shows the option
- O1: both new tests and the headless run → pass
- O2: the second try in both, and the existing tests with exact error texts → pass

## Review triage

- codex-plan r1: 2 findings
- codex-plan r1 F1 [blocker] the existing tests accept any error text => fixed (plan/2026-12-31-143-form-start-failure.md)
- codex-plan r1 F2 [blocker] no step runs the promised headless check => fixed (plan/2026-12-31-143-form-start-failure.md)
- codex-diff r1: 1 finding
- codex-diff r1 F1 the concrete test does not open the option again => fixed (tests/qml/tst_optionform.qml)
