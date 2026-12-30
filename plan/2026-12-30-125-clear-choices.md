---
status: approved
issue: 125
tiers:
  1: "standard — a second key press before a write, with model and key tests"
  2: "standard — what a row shows, with offscreen tests"
  3: "standard — footer and form texts per tab, with offscreen tests"
  4: "light — manual, README and key sheet text"
  5: "light — a look in a virtual machine, no code"
reviewers:
  - codex (plan) # agent-team default plan reviewer
  - codex (diff) # Claude implements every step, so another provider reviews
files:
  - PkgModel.qml
  - Card.qml
  - Menu.qml
  - OptionForm.qml
  - bin/nixarchy-pkg-keys
  - README.md
  - docs/manual/packages.md
  - docs/manual/apps-and-services.md
  - docs/manual/the-menu.md
  - docs/manual/options.md
  - docs/index.md
  - docs/manual/from-a-terminal.md
  - docs/img/*
  - assets/showcase/*
  - tests/qml/tst_pkgmodel.qml
  - tests/qml/tst_card.qml
  - tests/qml/tst_menu.qml
  - tests/qml/tst_optionform.qml
  - plan/2026-12-30-125-clear-choices.md
dependencies: []
---

# Plan: explain risky picks and show the real keys

Item 4 of the approved roadmap. The branch starts from `perf/123-faster-search` (PR #124). Merge #124 first.

## Why

The panel knows when a pick is probably wrong, but says so in a dim tag and then does it anyway. And on most tabs you have to open the key sheet to learn what a key does.

## Proposed outcome

- **O1.** In the panel, adding a search result marked broken or insecure takes two presses, and the first says why. For a package that is already an app, the first press says so and the second opens that app in Apps.
- **O2.** A package you already selected shows `■` in search.
- **O3.** The footer names the keys that work on the current row, on every tab, and only those.
- **O4.** The option form says which scope and file it writes.
- **O5.** `unfree` looks the same in Apps, Services and search. A package that is also an app says "in Apps" in the accent colour.
- **O6.** On Flakes, notes are dim and "declare this as an input" stands out.
- **O7.** With a stale index, package search says that warnings may be missing and how to rebuild.

## Design

**Two presses.** `armedChannel` already does this for Shift+Return, so the new guard works the same way: the first press remembers the package *and the scope*, a second press on the same package and scope adds it, and moving, typing, another key or a timeout cancels. The timeout becomes 10 seconds for both, because there is a sentence to read. A held key never confirms. Messages:

| Row | Message |
|---|---|
| already an app | "Chrome is in Apps, with its module and defaults. RETURN again shows it there." |
| broken | "NAME is marked broken in nixpkgs, so the build will probably fail. RETURN again adds it anyway." |
| insecure | "NAME has known security problems, and Nix refuses it by default. RETURN again adds it anyway." |

nixarchy's writer always refuses the bare package of an app, in every scope and channel, so the second press opens Apps filtered to that app and writes nothing. That holds for Return, Space, a click, Ctrl+Return and Shift+Return, and no other reason is shown.

A row that is both broken and insecure gives both reasons in one message. For the user scope the message names CTRL+RETURN. `unfree` stays one press: it is common, and the nixarchy writer already handles it. The guard covers Return, Space, Ctrl+Return and a click. Shift+Return keeps its own two presses, because the marks are not known for the other channel. The three confirmations never count for each other: a press on another route starts again. If a write is still running, the second press says so and stays armed. The terminal command `nixarchy-pkg pkg add` stays one step, and the manual will say so. The app's name comes from the loaded Apps list; if it is not there, the message uses the id.

**Row marks.** `■` when the attribute is in the selection in any scope. The `user` tag stays the way to tell scopes apart on the Selection tab.

**Tags.** In Apps and Services, a note that starts with `unfree` becomes the tag, and the rest of the note stays as text. `curated:chrome` is drawn as "in Apps".

**Footer**, in the existing `contextHint`. Return works whether or not the search field has the keyboard, so the hint names Return. Keys marked * work only when the list has the keyboard, so they show only then. `Menu.qml` tells the card which one has it. No row means no row hint.

| Row | Hint |
|---|---|
| App or service | Return Turn on / Return Turn off |
| Settings row in Apps or Services | none; the row already says where to edit |
| Selection | Return Remove |
| Package search | today's text, plus "Shift+Return From stable (separate download)", naming the other channel, only when it is known |
| Package search, already an app | Return Show in Apps |
| Option search | Return Edit |
| Option in the selection | Return Edit, Space* Remove |
| Any user row while the user scope is unavailable | none; the reason is already shown |
| Draft | Return Mark as reviewed (this runs `draft undraft`; it does not delete) |
| Flakes, a reference typed and not inspected | Return Inspect, whatever row is selected |
| Flakes, declared input | Return Inspect if it can be inspected; Space* Remove if this tool declared it; U* Update if it is locked and follows nothing |
| Flakes, module, package or overlay | Return Show how to use |
| Flakes, "declare this" row | Return Name it |
| Flakes, while naming | none; the row already names its keys |
| Queue | today's text (C*, Shift+C*), plus Return Open file if the row has a file, else Return Show details if it has any |

**Option text:** the summary and the preview drop markup such as `{command}`, as the form already does.

Already done, so not in this plan: raw Nix is no longer drawn in the Apps and Services rows. The details pane still shows it, on purpose, because it is the line that gets written.

Rejected: a dialog for the second press. It would need its own focus handling, and the panel already teaches "press again" in three places.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Two presses | tst_pkgmodel.qml: for each mark, one press writes nothing and the message has the reason, the app name or id, and the right key; the second press sends the exact command, or for an app opens it in Apps and sends nothing. Another package, scope or route, a timeout and new results start again. `unfree` alone takes one press. A busy writer gives a message. tst_menu.qml: real Return, Space, Ctrl+Return, a click, and a held key | pre-merge |
| O2 Selected mark | tst_card.qml, selected in system, in user, and not selected | pre-merge |
| O3 Real keys | tst_card.qml: every table row above, with the field and with the list having the keyboard, checked as the whole text so an extra key fails. tst_menu.qml: pressing each named key sends the command the hint promises | pre-merge |
| O4 Form scope | tst_optionform.qml, the visible text on an unset option, in both scopes | pre-merge |
| O5 Tags | tst_card.qml, drawn text and colour: unfree note with and without more text, and "in Apps"; an option with `{command}` in its text | pre-merge |
| O6 Flakes colours | tst_card.qml, drawn colour of note and declare rows, selected and not | pre-merge |
| O7 Stale index | tst_card.qml: the warning shows only when stale, and next to the user scope text. tst_menu.qml: the keys it names start a rebuild | pre-merge |
| All, on a real screen | screenshots from a nixarchy virtual machine, one light and one dark theme, normal and large text | pre-merge |

## Steps

Write each test first and see it fail.

1. `PkgModel.qml` `activate()`, `addInUserScope()`, `disarm()` and `_absorb()`; `Menu.qml:257` and the Return and Space cases: the two-press guard → verify by `tst_pkgmodel.qml` and `tst_menu.qml`
   Deps: none
   Traps: `activate()` calls `disarm()` first, which would cancel the guard it is about to check. The menu cancels an armed channel on any other key, so the confirming key must be let through. `disarmChannel()` clears the message; two guards must never be armed at once. A click goes through the same path as Return. While a write runs, the second press must not be lost silently.
   Skills: none
2. `Card.qml` `tagsOf`, the state glyph, `rowColor`, `previewText` and the summary text → verify by `tst_card.qml`
   Deps: none
   Traps: the tag Repeater shadows `modelData`. The summary width counts gaps by whether tags are visible (#45). Search rows have no `attr`, selection rows have no `name`. The selected row draws its name in its own colour, not `rowColor`. A warning colour must not be the only sign: the tag text stays.
   Skills: none
3. `Card.qml` `contextHint` and `scopeStatus`; `OptionForm.qml` below the path → verify by `tst_card.qml`, `tst_menu.qml` and `tst_optionform.qml`
   Deps: 1, 2
   Traps: `r` rebuilds the index only when the field does not have the keyboard, so the stale text must say how to leave it. The footer wraps; check it at the narrow width the tests already use. Hints must follow the guards in `inspectRow()`, `armFlake()` and `queueRows()`, not repeat them loosely.
   Skills: none
4. `bin/nixarchy-pkg-keys`, `README.md`, `docs/manual/{packages,apps-and-services,the-menu,options,from-a-terminal}.md`, `docs/index.md`, `assets/showcase/README.md` → verify by `bin/nixarchy-pkg-keys --print` and reading
   Deps: 1, 2, 3
   Traps: the manual quotes `curated: <name>`, which changes to "in Apps".
   Skills: none
5. Run the built plugin in a disposable virtual machine from the `nixarchy-desktop` template (this machine has `/dev/kvm`) and look at every tab with the keyboard only. Replace images 05 and 06 in `docs/img/` and `assets/showcase/` → verify by one screenshot per tab for each theme and text size, listed in Evidence
   Deps: 1, 2, 3
   Traps: never restart or change the live shell. If the virtual machine cannot run the desktop, say so and leave the screenshots to the owner; do not call this step done.
   Skills: nixarchy-vm:microvm-sandbox

## Tests

- `nix flake check`, `nix build .#default` and `omarchy plugin validate ./result` pass.
- `bin/nixarchy-pkg` does not change, so the adapter suite only runs in the flake check.

## Rollback

Revert the PR. No file format or stored state changes.

## Deviations

- Step 1: QtTest cannot send a repeated key, so the held-key rule is a small function in `PkgModel.qml`, tested in `tst_pkgmodel.qml` instead of `tst_menu.qml`.
- Step 1: the second press also stops counting when another message replaces the reason.
- Step 3: with a reference typed on Flakes, the hint also names Space and U for the selected input, because both still work.
- Step 3: Queue hides its check keys while a check or an apply runs.
- Step 1: the virtual machine showed that nixarchy's writer refuses the bare package of an app. The owner approved showing the app instead, and the approval commit changed the plan.

## Evidence

- 1: `tst_pkgmodel.qml, tst_menu.qml` → 106 and 59 pass; the new cases failed before the change
- 2: `tst_card.qml` → 88 pass; the new cases failed before the change
- 3: `tst_card.qml, tst_menu.qml, tst_optionform.qml` → 88, 59 and 68 pass; the new cases failed before the change
- 4: `bin/nixarchy-pkg-keys --print` → shows the two-press rule and ten seconds
- 5: `every tab in a nixarchy-desktop virtual machine, keyboard only` → Flexoki Light and Gruvbox, text size 12 and 16, 32 screenshots, nothing overlaps; images 05 and 06 replaced
- O1: `google-chrome and cypress in the virtual machine` → Chrome explains, then opens in Apps with nothing written; cypress explains, and its second press is tested in `tst_menu.qml`
- O2: `search vlc in the virtual machine` → `■` on the selected vlc only
- O3: `tst_card.qml, tst_menu.qml` → every row of the hint table, and each named key pressed
- O4: `tst_optionform.qml` → both scopes; seen for the system scope in the virtual machine
- O5: `tst_card.qml` → pass; seen in the virtual machine
- O6: `tst_card.qml` → pass; the declare row seen in the virtual machine
- O7: `tst_card.qml, tst_menu.qml` → pass; not seen in the virtual machine, whose index was fresh

## Review triage

- codex-plan r1: 7 findings
- codex-plan r1 F1 the Drafts hint says remove, but the key promotes the draft => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-plan r1 F2 the footer table ignores which part has the keyboard and rows where a key does nothing => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-plan r1 F3 Flakes and Queue rows need separate hints => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-plan r1 F4 the two-press guard needs a clear boundary and tests across the add routes => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-plan r1 F5 several visual checks could pass with a wrong screen => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-plan r1 F6 the showcase README and its images are missing from files => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-plan r1 F7 the virtual machine step names no route => fixed (plan/2026-12-30-125-clear-choices.md)
- codex-diff r1: 5 findings
- codex-diff r1 F1 the manual says the same key, but Return, Space and a click share one confirmation => fixed (docs/manual/packages.md)
- codex-diff r1 F2 caret keys in the search field do not cancel a first press => fixed (Menu.qml)
- codex-diff r1 F3 a typed flake reference hides Space and U, which still work => fixed (Card.qml)
- codex-diff r1 F4 Queue names its check keys while a check runs => fixed (Card.qml)
- codex-diff r1 F5 the Queue keys are not pressed in a test => fixed (tests/qml/tst_menu.qml)
