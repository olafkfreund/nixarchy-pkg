---
status: approved
issue: 115
author: olafkfreund
---

# Intent for reliable package panel workflows

## Problem

The panel can act on a result from an earlier search, and the Queue can
report zero changes when Home Manager would refuse to apply or its plan is
unavailable. An unrelated key leaves an other-channel confirmation armed.
After detaching from a build, the panel gives users no way back to its log.
Generic shortcuts and a misleading multiline submit hint make routine
actions hard to discover. At narrow widths, tabs overflow and details
disappear.

## Proposed outcome

- Only results for the current search and tab accept actions. Loading is
  distinct from an empty result.
- Queue and apply confirmation explain Home Manager blockers and uncertainty.
- Other-channel adds require a deliberate second press. An unrelated key
  cancels the confirmation.
- Users can resume watching a build and read its final result.
- The panel shows shortcuts for the current action and scope. Confirmations
  and errors are easy to see.
- Option forms advertise the submit key that works in their editor.
- Every tab and selected row's details are reachable at narrow widths and
  with the keyboard.

## Affected users and systems

People using the Omarchy package panel on nixarchy, including people who use
Home Manager, keyboard navigation, display scaling, or smaller displays.
The panel, bar badge, adapter, and their regression checks are in scope.

## Constraints

Keep the queue-before-apply workflow, the existing configuration write
boundaries, and compatibility with supported nixarchy versions. Preserve the
theme and the keyboard-first interaction. Verify the fixes with temporary
fixtures and the repository's checks.

## Open questions

None.
