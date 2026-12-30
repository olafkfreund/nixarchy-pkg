---
title: Getting started
---

# Getting started

There are two ways nixarchy ends up on a machine, and they are different
enough to matter here. Find yours first.

## Which one do you have?

```bash
nixarchy channel
```

If that command exists, nixarchy is installed. Now: did you install NixOS
*from the nixarchy ISO*, or did you already have a NixOS configuration and
add nixarchy to it as a flake input?

**Most people are the second one.** If your `flake.nix` has a line like

```nix
nixarchy.url = "github:olafkfreund/nixarchy";
```

in a flake you wrote yourself, that is you.

Both work. The difference shows up in exactly one place —
[what this manages and what it leaves alone](how-it-works) — and it is worth
reading before you wonder where your packages went.

## Install the plugin

nixarchy installs it for you and turns it on at your first login. If it is off:

```bash
omarchy plugin enable nixarchy.pkg
```

To use a newer version than the one your nixarchy pins:

```nix
# flake.nix
inputs.nixarchy-pkg = {
  url = "github:olafkfreund/nixarchy-pkg";
  inputs.nixpkgs.follows = "nixpkgs";
};

# your Home Manager configuration
programs.nixarchy.plugins."nixarchy.pkg".src =
  inputs.nixarchy-pkg.packages.${pkgs.stdenv.hostPlatform.system}.default;
```

The name must be `"nixarchy.pkg"`: under any other name nixarchy's own pinned
version can win without a message.

Then rebuild.

## Give it a key

A new nixarchy install binds `SUPER+ALT+N`. An older one may have no key for it;
then pick a chord that is free —
`omarchy menu keybindings --print` lists what is taken, and `SUPER+SHIFT+N`
is a common clash with nvim.

```lua
-- ~/.config/hypr/bindings.lua
o.bind("SUPER + ALT + N", "nixarchy packages",
       "nixarchy-plugin nixarchy.pkg")
```

With the plugin turned off, the key shows a notification saying so and
how to turn it on, instead of doing nothing.

There is also a menu row. `share/omarchy-menu.jsonc` in the repository has
two rows to paste into `~/.config/omarchy/extensions/omarchy-menu.jsonc` —
one under **System**, one under **Learn** for the key sheet. Nothing writes
that file for you; nixarchy leaves it alone on purpose, and
`nixarchy doctor` fails a run that finds it symlinked or unwritable.

## The whole loop, in under a minute

<video src="../img/tour.webm" autoplay loop muted playsinline width="720" style="max-width: 100%; height: auto"
       aria-label="The Find tab, an app above its package, a warning before a risky package, a package queued, an option form, and what a flake offers">
  <img src="../img/tour.gif" width="720"
       alt="The Find tab, an app above its package, a warning before a risky package, a package queued, an option form, and what a flake offers">
</video>

Nothing in that recording was installed. A package was queued, the footer
counted it, and `a` asked before doing anything — that is where it stopped.
The rebuild is the next keystroke and a deliberate one.

## Install one package

Open it. `SUPER+ALT+N`, or the menu row.

1. Type `ripgrep`. The menu opens on **Find**, ready for it.
2. Press `↓` until the cursor is on `ripgrep` under **Packages**.
3. Press `RETURN`.

Nothing has been installed. Look at the bottom of the card: it now says
**1 change queued**, and there is a number in your bar. What happened is
that one line was written into `~/.config/nixarchy/apps.nix`:

```nix
ripgrep  #@pkg ripgrep
```

That is the whole of it. A file you own, one line, with a marker saying who
wrote it.

4. Press `a`, and `a` again. This works from the list, so press `↓` first if
   the cursor is still in the search field. The first press reads the queue ("reading the
   queue…") and then says what will happen -- "a again to rebuild: 1 change"
   -- and any other key cancels it.

Now it builds. The card fills with the build log — this is `nixarchy-apply`,
and it will ask for a password through your polkit agent. When it finishes,
`rg` is on your PATH and the bar is clear.

That is the loop. Everything else in this manual is a variation on it.

## If you have no polkit agent

Use `SHIFT+A` instead of `a`. It runs the same apply in a real terminal,
where a password prompt or a question can be answered. Once an apply is
running, `SHIFT+A` waits its turn: it is refused until that apply ends.
[Applying changes](applying) has the detail.
