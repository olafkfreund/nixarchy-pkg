---
title: The menu
---

# The menu

One card, five tabs, a list, and the workflow status at the bottom. Everything in this
manual happens on this surface, so it is worth thirty seconds.

![The menu, on the Find tab](../img/00-find.png)

## The tabs

`TAB` and `SHIFT+TAB` work everywhere. In the list, `h` and `l` or `←` and
`→` do the same.

The menu starts with five tabs: **Find**, **Apps**, **Services**, **Selection**
and **Queue**. `F4`, or a click on **More F4** behind them, shows **Options**,
**Drafts** and **Flakes** too, and hides them again. Your choice is remembered.

| Tab | What it lists |
| --- | --- |
| **Find** | What matches your text, from the next four. At most 20 options and 20 packages, best first, so type more to narrow a long list |
| **Apps** | The curated catalogue — things nixarchy knows how to install properly |
| **Services** | The same, for daemons |
| **Selection** | The packages nixarchy manages for you, and `/` searches all of nixpkgs |
| **Options** (`F4`) | Every NixOS option there is, and the ones you have set |
| **Drafts** (`F4`) | Software nixpkgs does not carry |
| **Flakes** (`F4`) | What a flakeref of its own carries — type one, `RETURN` lists it |
| **Queue** | What the next apply will copy, and whether it evaluates — see [Applying](applying) |

**Selection** shows how many packages are in your selection, whatever the
search shows. **Queue** shows the queued change count, `!` when Home
Manager blocks apply, and `?` when the queue is incomplete or unreadable.
On narrow displays, the tab strip scrolls to the tab reached by keyboard.

## The list

`j`/`k` or `↑`/`↓`. `PAGE UP`/`PAGE DOWN` for ten at a time, `HOME` for the
top. Hovering highlights a row or tab. Press `F2` or click **Details**
to open available details for the selected row, then use the arrows or
Page Up and Page Down to read them.

The box at the left of each row is the state, and it is one of these:

| | |
| --- | --- |
| `■` | on, or a package that is already in your selection |
| `□` | off |
| `·` | not a thing with two states — a package, a draft, a search result |
| `≡` | a `.settings` attrset, which *configures* an app rather than being one |

That last one catches people. `firefox` is an app you turn on;
`firefox.settings` is the attrset that configures it. Pressing `SPACE` on it
would ask a writer to enable something that is not an app, so the panel
answers the question itself instead of letting the writer refuse.

## Finding things

The menu opens on **Find**, ready to type. You do not have to know whether
something is an app, a service, an option or a package. The groups are always
in this order, and it is the order to choose in:

1. **Apps** and **Services** are set up for you, with their module and
   defaults.
2. **Options** are single NixOS settings.
3. **Packages** are just the program.

`recommended` marks an app when one of its packages matches. The app is listed
even when its own name does not match what you typed. Each row does what it
does on its own tab. Options and packages arrive a moment after the apps, and
the row you selected stays selected.

![Google Chrome: the app is recommended above the bare package](../img/18-find-app.png)

While you type, letters go into the field. Press `↓` to move to the list, where
keys such as `a` and `?` work.

On the other tabs `/` focuses the search box. What it does depends on the tab,
and the placeholder says which:

- On **Apps** and **Services** it *filters what is already listed*. The
  catalogue is a few dozen rows and you can see all of them, so filtering
  keeps the on/off state that a search result would not carry.
- On **Selection** and **Options** it *searches the whole index* — about
  115,000 packages and 26,000 options. That is a different operation, and it
  replaces the list rather than narrowing it.

`ESCAPE` steps back one thing at a time: first it clears the search, then it
closes the menu. It does not do both at once, because doing both loses a
query you just typed. On Find the field keeps the keyboard, ready for the next
search.

## The footer

The left one is the queue: **nothing queued**, or **3 changes queued**, and
**· never applied** if this machine has not run an apply yet. While the queue
is being read it says **reading queue…**; if it cannot be read it says
**queue unknown --** and why. Home Manager issues appear as **Apply
blocked** or **Queue incomplete**. The footer names the keys that do
something on the current row, for example **Return Turn on** or **Return Edit
Space Remove**, and offers **View log** when an in-panel build is running
or has a result.

Above it, when there is something to say, is whatever the writer last told
you. That is where a refusal appears — an unfree package under a policy that
forbids it, a name nixpkgs does not carry, a licence comment that was
scaffolded for you. It is worth reading; it is the only place the machine
answers back.

While the panel is working (a write, inspecting a flake, a check), a short
line moves along the rule above the footer; with animations off
(`omarchy toggle animations`), the rule lights up instead.

## The keys

`?` shows every key, read from `bin/nixarchy-pkg-keys` — the same script the
Learn menu row runs, so there is one list rather than two that drift apart.

This manual deliberately does not reprint that list. It explains what the
keys are *for*; the sheet is on screen at the moment you want to know which
one.
