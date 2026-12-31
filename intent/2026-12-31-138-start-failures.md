---
status: approved
issue: 138
author: olafkfreund
---

# Intent: a process that cannot start never blocks the panel

## Problem

When a process cannot be started, Quickshell sends neither an answer nor an exit, only `runningChanged`. The status read, the queue read, the options read, the index rebuild, the check, the flake view and the apply all wait for an answer or an exit. One failed start leaves the first three marked as running for good, so later refreshes never happen; the others leave "working…", "looking at…" or "apply running" on screen, and the last one blocks every write (#138).

A write that ends without an answer leaves the panel showing what it knew before, although a file may have changed (#139).

## Proposed outcome

- **O1.** After a failed start of any of these seven processes, the panel says that the adapter could not be started, and the same action works again as soon as the adapter can start.
- **O2.** After a write that ends without an answer, the panel reads the files again and still shows the failure.
- **O3.** What the panel does with an answer, a silent exit, a cancelled check or a late answer stays as it is.

## Affected users and systems

Everyone who uses the panel. Only `PkgModel.qml` and its tests.

## Constraints

- An unknown apply is never shown as a success or as a failure.
- No live test in the person's shell.

## Open questions

None.
