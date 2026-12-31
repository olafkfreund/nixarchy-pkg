---
status: approved
issue: 118
intent: intent/2026-12-31-118-one-write-outcome.md
---

# Spec: one outcome per write

## Design

An inline component in `PkgModel.qml`, `component WriteProcess: Process`, used by `_writer` and `_optWriter`. It keeps the state of one request: `answer` (null until read), `exitCode` (null until known), `ended`, `settled`, and a `request` number. It has one function to start a request and one signal, `outcome(var answer, var exitCode)`, sent once per request.

Rules:

1. Starting a request resets the state and raises `request` before `running` becomes true, because a failed start may report at once.
2. The answer arriving only stores the text. The exit arriving only stores the code.
3. `runningChanged` to false means the process has ended. With an answer stored, the outcome is sent now. Without one, it is sent through `Qt.callLater`, and only if `request` is still the same and nothing settled it.
4. An answer that arrives after the end and before that delayed call settles the request with the answer.
5. An answer that arrives after the request was settled without one, and before a newer request started, is not a second outcome. It only calls `refresh()`, so the panel shows what is on disk. One that arrives while a newer request runs cannot be told from that request's answer. Quickshell finishes a process's stream before it lets the same `Process` start again, so this does not occur.

An empty or blank answer counts as no answer.

`busy` is cleared in the outcome handler and nowhere else, before the handler does anything that may start another write. Clearing it can itself start one, through a `busyChanged` listener, so the option handler copies its path and scope before it clears `busy` and reports with the copies.

`writeOption()` refuses while `busy` or `applying` is set, before it touches the state of the running request, and returns whether it started, like `write()`. Today only the form checks, so another caller could overwrite the running request's path.

What the person reads without an answer: "the adapter could not be started" when there is no exit code, otherwise "the adapter ended without answering (exit N)"; both continue with "; nothing is known to be written", as today.

`apply()` and `applyInTerminal()` already refuse while `busy` is set and need no change.

Quickshell facts this rests on, from `src/io/process.cpp` of the locked version: `onFinished` clears the process, then sends `streamFinished`, `exited`, `runningChanged`; `onErrorOccurred` for a failed start sends only `runningChanged`.

## Alternatives rejected

- **Clear `busy` on `runningChanged` alone.** Fixes the failed start but still reports a failure before a late answer.
- **A time limit on writes.** A slow `flake add` is not a failure, and killing a writer is what the adapter's recovery exists for.
- **Fix the two writers separately.** Two copies of the ordering rules is how they came to differ.

## Risks

- A write that never clears `busy`. Covered by the failed start, silent exit and both-orders tests, and by a run against the real Quickshell.
- Existing tests that set `busy` by hand and expect it to clear at once need the real sequence instead. What they prove must stay.

## Verification

- O1: tests for both writers that count outcomes: answer then end; end then answer before the delayed call; answer after the delayed call, which gives one failure, one refresh and no second outcome. A real Quickshell run.
- O2: tests for exit without answer, blank answer and `runningChanged` alone, for both writers; a real Quickshell run with a command that does not exist.
- O3: tests that a write and both apply routes are refused until the process ended and the answer is read; a write started from an outcome handler or from `busyChanged` is not released by the old request, and two option writes with different paths each report their own path, scope and result; `writeOption()` called while either writer runs is refused and the first request still ends with its own result.
