---
status: approved
issue: 138
intent: intent/2026-12-31-138-start-failures.md
---

# Spec: one way to notice a failed start

## Design

An inline component in `PkgModel.qml`, `component AdapterProcess: Process`, for `_reader`, `_pending`, `_optionsRefresh`, `_reindexer`, `_check`, `_inspector` and `_apply`:

- `launch(args)` raises a `run` number, clears `startSeen`, sets the command and starts.
- `onStarted` in the component sets `startSeen`. Quickshell sends `started` only for a process that did start.
- When `running` is false and `startSeen` is not set, it waits one turn (`Qt.callLater`), and if `run` is unchanged, it sends `startFailed()`.

The exit cannot serve as the sign. A read may start the next one from inside its answer's handler, and Quickshell sends the first one's `exited` after that, so it would count for the second. Each process keeps its present handlers for answers and exits and adds one for `startFailed`:

| Process | On `startFailed` |
|---|---|
| `_reader` | mark the read as absorbed, report, run a waiting read |
| `_pending` | the path of an unreadable answer (`_absorbPending`), with the text below as its error |
| `_optionsRefresh` | the path of a failed refresh, with the text below as its error |
| `_reindexer` | `reindexing = false`, report |
| `_check` | what its exit does (including a deferred apply), and for a check that was not cancelled the result "unknown" with the text below |
| `_inspector` | a current inspection ends (`inspecting = false`) and reports the text below; one that was given up stays silent |
| `_apply` | what its exit does without a record: outcome "unknown", and a log line with the text below |

The text is "the adapter could not be started". `_reader` and `_reindexer` show it through `reportError`; `_reader` only when no other message is on screen, because it also runs behind other actions.

The test stub sends `started` when `running` becomes true, except after a test has said that the next start fails.

For #139, both outcome handlers of the write component call `refresh()` when there is no answer, before they report the failure. A write whose adapter could not be started changed nothing, but the refresh is harmless there, because a failed read no longer blocks the next one.

The failure must outlast the answer to that refresh: `state` may carry a message of its own, for example about an unreadable file, and it arrives later. So a status read never replaces an urgent message; it still takes over the data. An urgent message goes away the way it does today, with the person's next action.

## Alternatives rejected

- **Use the write component for all of them.** Its rule, one outcome after answer and end, would change when reads and the check show their result, for no gain.
- **A time limit per process.** An index rebuild takes minutes; a failed start is known at once.
- **Seven separate fixes.** That is how they came to differ.

## Risks

- A waiting read that fails again and again. Each waiting read runs once; nothing repeats by itself.
- An apply that started but is shown as unknown. `startFailed` cannot be sent for a process that started, and a finished record wins as today.

## Verification

- O1: one test per process: a failed start, then the same action again with an answer. The real Quickshell, headless, with an adapter that does not exist and then one that does; and one read that answers with a second one waiting, which fails to start, and a third that answers.
- O2: a test for both writers that delivers the refresh's answer, with a message of its own, and then finds the new data and the write's failure; the same headless run.
- O3: the existing tests, unchanged.
