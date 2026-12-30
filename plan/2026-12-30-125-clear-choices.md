---
status: draft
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
  - docs/img/*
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

- **O1.** Adding a package that is broken, insecure or already an app takes two presses. The first says why in one sentence and names the better choice when there is one.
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
| already an app | "Google Chrome is in Apps, with its module and defaults. RETURN again adds only the bare package." |
| broken | "NAME is marked broken in nixpkgs, so the build will probably fail. RETURN again adds it anyway." |
| insecure | "NAME has known security problems, and Nix refuses it by default. RETURN again adds it anyway." |

A row with several reasons gives all of them in one message. For the user scope the message names CTRL+RETURN. `unfree` stays one press: it is common, and the nixarchy writer already handles it. The app's name comes from the loaded Apps list; if it is not there, the message uses the id.

**Row marks.** `■` when the attribute is in the selection in any scope. The `user` tag stays the way to tell scopes apart on the Selection tab.

**Tags.** In Apps and Services, a note that starts with `unfree` becomes the tag, and the rest of the note stays as text. `curated:chrome` is drawn as "in Apps".

**Footer**, in the existing `contextHint`:

| Tab | Hint |
|---|---|
| Apps, Services | Space Turn on / Space Turn off; nothing on a settings row |
| Selection | Space Remove |
| Package search | today's text, plus "Shift+Return From stable (separate download)", naming the other channel, only when it is known |
| Options | Return Edit; plus Space Remove on a set option outside search |
| Drafts | Space Remove |
| Flakes | Return Inspect, Space Remove (own inputs only), U Update; Return Declare on that row |
| Queue | today's text, plus Return Open file or Return Show change |

**Option text:** the summary and the preview drop markup such as `{command}`, as the form already does.

Already done, so not in this plan: raw Nix is no longer drawn in the Apps and Services rows. The details pane still shows it, on purpose, because it is the line that gets written.

Rejected: a dialog for the second press. It would need its own focus handling, and the panel already teaches "press again" in three places.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Two presses | tst_pkgmodel.qml: one press writes nothing for each reason; same package and scope adds; other package, other scope, timeout or new results do not. tst_menu.qml: real Return, Ctrl+Return and Space presses, a click, and a held key | pre-merge |
| O2 Selected mark | tst_card.qml, selected in system, in user, and not selected | pre-merge |
| O3 Real keys | tst_card.qml, the hint for each row kind; tst_menu.qml, each named key does what the hint says | pre-merge |
| O4 Form scope | tst_optionform.qml, both scopes | pre-merge |
| O5 Tags | tst_card.qml, unfree note with and without more text, and "in Apps" | pre-merge |
| O6 Flakes colours | tst_card.qml, note and declare rows | pre-merge |
| O7 Stale index | tst_card.qml, stale and fresh | pre-merge |
| All, on a real screen | screenshots from a nixarchy virtual machine, one light and one dark theme, normal and large text | pre-merge |

## Steps

Write each test first and see it fail.

1. `PkgModel.qml` `activate()`, `addInUserScope()`, `disarm()` and `_absorb()`; `Menu.qml:257` and the Return and Space cases: the two-press guard → verify by `tst_pkgmodel.qml` and `tst_menu.qml`
   Deps: none
   Traps: `activate()` calls `disarm()` first, which would cancel the guard it is about to check. The menu cancels an armed channel on any other key, so the confirming key must be let through. `disarmChannel()` clears the message; two guards must never be armed at once. A click goes through the same path as Return. While a write runs, the second press must not be lost silently.
   Skills: none
2. `Card.qml` `tagsOf`, the state glyph, `rowColor`, `previewText` and the summary text → verify by `tst_card.qml`
   Deps: none
   Traps: the tag Repeater shadows `modelData`. The summary width counts gaps by whether tags are visible (#45). Search rows have no `attr`, selection rows have no `name`. A warning colour must not be the only sign: the tag text stays.
   Skills: none
3. `Card.qml` `contextHint` and `scopeStatus`; `OptionForm.qml` below the path → verify by `tst_card.qml`, `tst_menu.qml` and `tst_optionform.qml`
   Deps: 1, 2
   Traps: `r` rebuilds the index only when the field does not have the keyboard, so the stale text must say how to leave it. The footer wraps; check it at the narrow width the tests already use. In option search, Space types a space and removes nothing.
   Skills: none
4. `bin/nixarchy-pkg-keys`, `README.md`, `docs/manual/{packages,apps-and-services,the-menu,options}.md`, `docs/index.md` → verify by `bin/nixarchy-pkg-keys --print` and reading
   Deps: 1, 2, 3
   Traps: the manual quotes `curated: <name>`, which changes to "in Apps".
   Skills: none
5. Run the built plugin in a disposable nixarchy virtual machine and look at every tab with the keyboard only. Replace the manual's screenshots of package search → verify by the images
   Deps: 1, 2, 3
   Traps: never restart or change the live shell. If the virtual machine cannot run the desktop, say so and leave the screenshots to the owner; do not call this step done.
   Skills: microvm-sandbox

## Tests

- `nix flake check`, `nix build .#default` and `omarchy plugin validate ./result` pass.
- `bin/nixarchy-pkg` does not change, so the adapter suite only runs in the flake check.

## Rollback

Revert the PR. No file format or stored state changes.

## Deviations

None yet.

## Evidence

None yet.

## Review triage

None yet.
