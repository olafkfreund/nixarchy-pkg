---
status: approved
issue: 115
spec: spec/2026-12-02-115-panel-workflows.md
coders:
  1: claude # Adapter and fixture changes can run in a separate worktree.
  2: codex # Manager owns the model interfaces used by the panel.
  3: codex # Manager integrates panel state, key handling and geometry.
  4: agy # The option form and its fixture are independent of the other edits.
  5: codex # Manager verifies the documentation against the integrated controls.
tiers:
  1: "heavy — Home Manager preflight must agree with the apply contract across versions"
  2: "heavy — async replies and confirmations gate real configuration writes"
  3: "standard — new controls, focus and geometry with offscreen checks"
  4: "light — editor visibility and shortcut copy share one predicate"
  5: "light — document and verify the keys and messages that shipped"
reviewers:
  - claude # Review the draft plan and the model, UI and documentation diff.
  - codex # Independently review the adapter step implemented by Claude.
files:
  - bin/nixarchy-pkg
  - PkgModel.qml
  - Panel.qml
  - Menu.qml
  - Card.qml
  - OptionForm.qml
  - bin/nixarchy-pkg-keys
  - docs/manual/applying.md
  - docs/manual/packages.md
  - docs/manual/options.md
  - docs/manual/the-menu.md
  - docs/manual/the-bar.md
  - tests/adapter.sh
  - tests/qml/tst_pkgmodel.qml
  - tests/qml/tst_menu.qml
  - tests/qml/tst_card.qml
  - tests/qml/tst_panel.qml
  - tests/qml/tst_optionform.qml
  - plan/2026-12-02-115-panel-workflows.md
dependencies: []
---

# Plan for reliable package panel workflows

Keep direct keyboard actions, the selection-before-apply flow, existing write
boundaries and nixarchy compatibility. Make results, preflight and build
status trustworthy at the point where the user chooses an action. The line
numbers below refer to the pre-implementation sources at 45e1972. Locate the
named functions and controls if line numbers move.

## Steps

1. **Make pending and Check agree about Home Manager.** In
   `bin/nixarchy-pkg:1955` (`snapshot_selection`), `:1987` (`home_applies`),
   `:2089` (`cmd_pending`) and `:2479` (`cmd_check`), interpret the captured
   plan with one helper. A structured error or explicit refusal is
   `blocked`. An unusable plan is `unknown` if plan support is advertised,
   or if a blind/older apply has local `home.nix`. Emit
   `homeIssue: {status, reason}` or null in the pending answer and keep
   `ok`, `total`, files, change rows, pins and fingerprint compatible.
   Count actual changes only. Preserve system rows even when home is blocked
   or unknown. Check uses the same reason and maps status to its existing
   verdicts. Claim, copy, keep, legacy, and no home support retain current
   behavior. In `tests/adapter.sh:2978` (`scene103`), add cases for refusal,
   structured owner error, unusable answers with and without local home,
   blind with and without local home, valid claim/copy/keep, legacy and
   no support. Include a real system diff in one blocked case. Assert actual
   counts, unchanged fingerprints/pins where appropriate and one plan call
   in pending. Run the adapter check. Use temporary fixtures and the
   existing plan snapshot. This step does not add calls or alter the apply
   command. Leave the missing-template handling in Check where it is.

2. **Make model state safe for search, Queue, and build controls.** In
   `PkgModel.qml:400` (`setTab`), `:437` (`_searcher`) and `:752`
   (`setQuery` and `runSearch`), tie replies to the trimmed query and active
   tab generation. Clear rows on generation change and expose distinct
   search loading and error state for Card. Record the generation and a
   request identity at launch. The stdout completion and exit handlers
   settle each request once. Defer the exit fallback with `Qt.callLater`
   and check the captured identity before touching state. Release the
   search process for rerun on both paths. If it exits without an answer,
   clear current loading and expose the error. Retain the existing
   debounce and one process. Ignore obsolete rows,
   errors and associated search metadata, including when the user has
   cleared and re-entered the same query. A refresh of the same question
   can leave its rows visible. The empty array is the common activation
   guard for keyboard and pointer.
   In `:353` (`disarm`) and `:861` (`addFromOtherChannel`), enforce a
   five-second confirmation for the same row, with a cancellation method
   the menu can invoke for other keys. If a refresh changes the selected
   row, disarm. Coordinate event routing with step 3.
   In `:233` (`queueRows`) and `:608` (`_absorbPending`), expose
   `homeIssue` from step 1 and add a visible blocked or incomplete row
   without hiding other changes. Refuse to arm either apply route on such
   a read. Disarm if a fresh read discovers an issue. Later a clear read
   permits arming. Preserve the existing fingerprint and pins and the
   started-apply guard. Mark confirmation and failure messages for Card
   without inferring severity from their strings.
   In `:129` (log visibility), `:1127` (log lifecycle) and `:1236`
   (`detachFromLog`), expose reattach and a persistent running/finished
   outcome for in-panel builds, including an exit without a result. A new
   in-panel build replaces prior log and result. Label the saved result
   as the last in-panel build, so it remains identifiable after a terminal
   apply. Terminal launch and execution are unchanged.
   Add focused cases in `tests/qml/tst_pkgmodel.qml:87` and near the search,
   pending and apply suites. Simulate a query change before Return, cross-tab
   replies, query reuse, stdout before exit, exit before stdout, and a dead
   process with no output followed by a successful new query. Exercise a
   failed search versus no results, a same-question refresh, confirmation
   expiry and selection change, both apply kinds with either home issue
   (including a blind backend with local home.nix), a blocker appearing
   after arming and recovery. Run the QML check.

3. **Wire the visible panel and the keyboard.** In `Menu.qml:166` and
   `:193` (geometry and key handler), use more screen width on narrow
   outputs. Add F2 Details using the existing scrollable details overlay
   and F3 View log using the existing log. Also expose these actions to the
   pointer and return keyboard focus to the list when a pointer control
   takes it. Pass the function keys through the search field without
   losing focus on ordinary text keys. Keep the existing modal precedence
   for forms and help. Escape still detaches from a running build and
   the reattach action remains visible after reopening. Reuse the log
   buffer and its scroll policy. Only a fresh, matching Shift+Return may
   activate the armed channel write. Ignore repeats and bare modifiers,
   and cancel on other keys or a pointer selection change. Preserve
   ordinary navigation and writes.
   In `Card.qml:69`, `:103`, `:398` and `:480` (preview, tabs, empty
   state, footer), keep the side preview when it fits and reuse the
   same content in Details at any width. Make the tabs horizontally
   navigable when needed and scroll the active tab into view without
   taking keyboard focus from the list.
   Show Searching, failure and no results distinctly. Show contextual
   system and user queue actions, user-scope availability with the reason
   or ownership note, and Check hints on Queue. Make confirmations use
   the primary foreground and errors and blockers use the theme's urgent
   color. Show Queue and build status even if an action hint wraps.
   In `Panel.qml:47`, `:95` and `:148`, render blocked and incomplete
   Home Manager states distinctly from an empty queue without changing
   the actual change count. Restore regular badge and tooltip behavior
   after a later normal answer. Clear stale Home Manager state on each
   failed or malformed answer and show the existing generic queue error.
   Extend `tests/qml/tst_menu.qml:77`, `tst_card.qml:884` and
   `tst_panel.qml:32`. Cover immediate Return with stale rows, unrelated
   key and pointer selection events that cancel confirmation, and a
   synthetic repeat event sent to the same handler if QtTest cannot generate
   auto-repeat. Cover log reattach and completion
   via key and pointer, both Queue states, scope and Queue hints, message
   contrast, and the 720-logical-pixel case with the final tab visible
   and long Details scrollable by keyboard. Run the QML check. Preserve
   shell style tokens and the normal wide layout.

4. **Align multiline controls and help.** In `OptionForm.qml:905` and
   `:996`, use the same predicate for the visible multiline editor and the
   help text for list, multiline string and forced or ordinary scaffold.
   Wrap the hint. Retain Return as a newline and Ctrl+Return as submit in
   the multiline editor, and keep single-line and choice controls unchanged.
   In `tests/qml/tst_optionform.qml:376`, verify the displayed labels and
   actual submission keys for multiline and single-line controls. Run the
   QML check. Preserve untouched-value and remove confirmation behavior.

5. **Document the verified workflow.** In `bin/nixarchy-pkg-keys:47` and
   the Apply and Options sections, add F2/F3 and explain build-log
   reopening. Update `docs/manual/applying.md`,
   `docs/manual/packages.md`, `docs/manual/options.md`,
   `docs/manual/the-menu.md` and `docs/manual/the-bar.md` at their relevant
   workflow sections with
   the implemented hints, shortcuts and Home Manager blocker behavior.
   For older nixarchy that cannot report a plan, explain that both panel
   apply routes are unavailable while the queue is incomplete and describe
   updating nixarchy or running nixarchy-apply directly in a terminal.
   Run `bin/nixarchy-pkg-keys --print` and compare the new manual and keys
   against the UI. Diff check and validate with the commands below.

Run step 1, the manager's model edits in step 2, and step 4 in parallel on
isolated linked worktrees when both guarded providers are available. Give
the workers only their assigned files. Integrate the adapter before
running the Queue tests, integrate the form before the full QML check, and
finish steps 3 and 5 in order. Handoff routes through Agent MCP. agy
requires an enabled target and the owner-run guard probe. If that route
remains unavailable, record the reason in the PR and have the manager
finish step 4. The manager integrates, verifies, commits and opens the
PR with all three artifacts and `Closes #115`.

## Tests

- `nix build --no-link .#checks.x86_64-linux.adapter` and
  `nix build --no-link .#checks.x86_64-linux.qml-tests` pass. The concrete
  behaviors are listed above, with no use of live selection files.
- `git diff --check` and `nix flake check` pass.
- `nix build --no-link --print-out-paths .#default`, then
  `omarchy plugin validate "<printed-store-path>"` succeeds. Report
  separately whether live Hyprland, layer-shell focus and polkit were
  exercised.

## Rollback

Revert the implementation commits on the task branch. The pending JSON
addition is optional from the UI's perspective and requires no migration.
Selection files, flake state, and the apply pin format need no rollback
when reverting the code.

## Deviations

- Step 2 settles search on stdout completion or a deferred stopped signal.
  A headless probe of Quickshell showed that a failed process launch emits
  the stopped signal without an exit callback. The tests cover that case.

- Step 3 was integrated with upstream #114. The existing singleton keeps
  the log across menu teardown. The regression case now destroys the menu
  and opens a new view on the same model.

- Step 1 also fails the preflight read if its private Home Manager snapshot
  cannot be read or does not contain a single plan object. This keeps an
  internal snapshot failure from being mistaken for a valid keep action.

- Steps 2 and 5 give Apply a separate 15-second queue-read timeout. The
  five-second confirmation window is unchanged. A single five-second timer
  could expire while the adapter still waited for its ten-second Home
  Manager probe, before it could report that the queue was incomplete.
