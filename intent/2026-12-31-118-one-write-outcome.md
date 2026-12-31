---
status: approved
issue: 118
author: olafkfreund
---

# Intent: every write in the panel ends once, with its own answer

## Problem

The panel sends one write at a time and refuses the next one while `busy` is set. `busy` is cleared by whichever comes first, the adapter's answer or its exit, and the two writers (`_writer`, `_optWriter`) each do this in their own way.

- An adapter that cannot be started sends neither. `busy` then stays set, and the panel refuses every later write and every apply until the shell restarts.
- If the exit is seen first, a second write or an apply may start before the first answer is read, and an option write reports a failure just before its success.
- An old exit can release a newer write.

The Quickshell version in use sends the answer, the exit and `runningChanged` in that order, in one go, so the second and third case need another version or a write started from inside an answer's handler. The first case can happen today.

## Proposed outcome

- **O1.** A write that has an answer reports exactly that answer once, whether the answer or the exit comes first. An answer that comes only after the write was already reported as failed is not reported again; the panel then reads the files afresh.
- **O2.** A write whose adapter dies without an answer, or cannot be started, reports one failure and leaves the panel usable.
- **O3.** No second write and no apply starts before the first write has ended and its answer is read, and nothing left over from an old write ends a newer one.

## Affected users and systems

Everyone who uses the panel. Only `PkgModel.qml` and its tests; the adapter does not change.

## Constraints

- An unknown result is never shown as a success, and never as "nothing was written".
- Live tests run in a virtual machine or headless, not in the person's shell.

## Open questions

None.
