---
status: approved
issue: 115
intent: intent/2026-12-02-115-panel-workflows.md
---

# Spec for reliable package panel workflows

## Design

### Search and confirmation

- Give index searches a generation tied to the active tab and trimmed query.
  Invalidate visible rows on a changed query or tab, including clearing and
  re-entering the same query while an old process is in flight. Retain the
  existing debounce and single search process. Only the current generation
  can publish rows or a search error. A refresh of the same question may
  keep its current rows while it runs.
- While a new question is unresolved, show “Searching…” and leave no row to
  activate with Return, its scope or channel variants, Space, or a click.
  An empty response and a failed search get distinct messages.
- Use the model's existing disarm path for other-channel confirmation. Only
  a fresh Shift+Return on the same row can confirm. A different key or row
  cancels. Ignore modifier-only events and auto-repeat. Expire the prompt
  after five seconds, like Apply.

### Queue and Home Manager

- Use the Home Manager plan already captured in the selection snapshot.
  Share the interpretation of a refusal, structured error, and unavailable
  plan with Check. Send the result alongside the existing pending data.
  Keep the count for actual changes, and retain readable system changes
  alongside a Home Manager blocker or uncertainty.
- Show refused and unknown plans as distinct Queue states. The card footer
  and bar badge must distinguish them from an empty queue. Known refusals
  block confirmation. An unknown plan makes the queue incomplete and also
  prevents the panel from confirming an apply from that read. The message
  explains why and allows a fresh read after recovery. A newly discovered
  blocker clears an existing confirmation. The actual apply command remains
  responsible for its own validation.
- Preserve normal counts and Apply behavior for supported claim, copy and
  keep actions, legacy mode, and machines with no Home Manager part.
  Preserve the existing exception for older nixarchy with no plan verb
  and no local home.nix. Continue using the existing selection pins and
  fingerprint to detect changes.

### Panel interaction

- Keep Escape as detach while the build log is open. Add a visible “View
  log” action, reachable by key and pointer, for an in-panel build in
  progress or with a result to read. Show the running or completion state
  after detaching and reopening the panel. Reuse the existing log and its
  scroll behavior. Starting another in-panel build replaces the previous
  result. Terminal apply retains its existing terminal workflow.
- Use contextual hints near the current action. Package results show which
  key queues for the system and which queues for the user, when available.
  Surface the user-scope reason when unavailable and retain the ownership
  note when applicable. Queue shows its check shortcut. Use the primary
  foreground for confirmations and the theme's urgent color for blockers
  and errors. Keep secondary copy visually quiet.
- Use the same condition for the visible multiline editor and its shortcut
  hint. Return inserts a line and Ctrl+Return queues a list, multiline
  string, or scaffold. Single-line and choice editors keep their existing
  behavior. Wrap the instructions at the card width.
- Give the panel more available width on narrow outputs and make the tabs
  navigable if the tab strip still exceeds the available width. Keep the
  active tab in view with keyboard navigation. Reuse the scrollable details
  overlay to show the selected row's available preview from the keyboard at
  any width. Keep the existing side preview where it fits. Put the new keys
  in the key sheet and update the relevant manual entries.

## Alternatives rejected

- Faster debounce alone leaves a window in which a previous result can be
  acted on. Binding replies to the question fixes the race.
- Counting a Home Manager blocker as a queued edit obscures the distinction
  between a change and a failed or incomplete preflight.
- Turning every row into a dialog adds a step to the keyboard workflow.
  Contextual hints and an explicit details action preserve direct actions.

## Risks

Search generation checks must account for process completion order, query
reuse, and tab changes. Queue changes must preserve the behavior of older
nixarchy versions and distinguish a valid keep action from a refusal or
unavailable plan. Log and details controls must respect text editor focus and
must preserve the build when the user closes the panel.

## Verification

- Offscreen QML cases exercise immediate Return after changing a query,
  out-of-order replies across tabs, query reuse, failed and empty searches,
  and other-channel cancellation and repeat handling.
- Adapter fixtures distinguish claim, copy, keep, refused plans, structured
  errors, unavailable plans, and older compatibility modes. Assert the
  existing one-plan-read behavior. QML fixtures assert Queue, bar and
  confirmation state for blocked and incomplete reads.
- Offscreen QML cases cover log detach, reopen, reattach and final result,
  actual multiline key behavior and its hint, scope and Queue hints, and
  reaching the final tab and reading a long details view at 720 logical
  pixels.
- Run the x86_64 flake checks, build the plugin, and run the Omarchy plugin
  validator. Report separately whether a live compositor check was run.
