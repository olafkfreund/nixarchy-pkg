---
status: draft
issue: 138
intent: intent/2026-12-31-138-start-failures.md
---

# Spec: one way to notice a failed start

## Design

An inline component in `PkgModel.qml`, `component AdapterProcess: Process`, for `_reader`, `_pending`, `_optionsRefresh`, `_reindexer`, `_check`, `_inspector` and `_apply`:

- `launch(args)` raises a `run` number, clears `exitSeen`, sets the command and starts.
- `onExited` in the component sets `exitSeen`.
- When `running` becomes false without `exitSeen`, it waits one turn (`Qt.callLater`), and if `run` is unchanged and still no exit was seen, it sends `startFailed()`.

In Quickshell every process that did start sends `exited` before `runningChanged`, so `startFailed` means what it says. Each process keeps its present handlers for answers and exits and adds one for `startFailed`:

| Process | On `startFailed` |
|---|---|
| `_reader` | mark the read as absorbed, report, run a waiting read |
| `_pending` | the path of an unreadable answer (`_absorbPending`), with the text below as its error |
| `_optionsRefresh` | the path of a failed refresh, with the text below as its error |
| `_reindexer` | `reindexing = false`, report |
| `_check` | what its exit does (including a deferred apply), and for a check that was not cancelled the result "unknown" with the text below |
| `_inspector` | what its exit does when no answer came |
| `_apply` | what its exit does without a record: outcome "unknown", and a log line with the text below |

The text is "the adapter could not be started". `_reader` and `_reindexer` show it through `reportError`; `_reader` only when no other message is on screen, because it also runs behind other actions.

A handler must tolerate that an answer was already absorbed: `startFailed` after an absorbed answer does nothing. In Quickshell this cannot happen; in the test stub, `deliver()` ends a process without an exit.

For #139, both outcome handlers of the write component call `refresh()` when there is no answer, before they report the failure. A write whose adapter could not be started changed nothing, but the refresh is harmless there, because a failed read no longer blocks the next one. The message of the write stays on screen.

## Alternatives rejected

- **Use the write component for all of them.** Its rule, one outcome after answer and end, would change when reads and the check show their result, for no gain.
- **A time limit per process.** An index rebuild takes minutes; a failed start is known at once.
- **Seven separate fixes.** That is how they came to differ.

## Risks

- A waiting read that fails again and again. Each waiting read runs once; nothing repeats by itself.
- An apply that started but is shown as unknown. `startFailed` cannot be sent once `exited` or a started process was seen, and a finished record wins as today.

## Verification

- O1: one test per process: a failed start, then the same action again with an answer. The real Quickshell, headless, with an adapter that does not exist and then one that does.
- O2: a test for both writers that counts the refresh and compares the message; the same headless run.
- O3: the existing tests, unchanged.
