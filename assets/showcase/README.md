# nixarchy.pkg — a tour

Every shot below is the real plugin, driven from the keyboard in a disposable
NixOS virtual machine with a small sample selection.

[![Watch the showcase video](../../docs/img/showcase-poster.png)](https://olafkfreund.github.io/nixarchy-pkg/)

The same tour as a GIF:

![A tour of the panel](../../docs/img/tour.gif)

## Find

The menu opens here, ready to type. One search covers apps, services, options
and packages, in that order.

![Find](../../docs/img/00-find.png)

When a package has a proper app entry, the app comes with it, marked
`recommended`.

![An app above its package](../../docs/img/18-find-app.png)

## Apps

The curated catalogue by category, with each entry's note. `■` is on, `□`
is off, `≡` is a `.settings` attrset — which configures an app rather than
being one, so it has no on/off to offer. The details beside the list show the
line a row writes.

![Apps](../../docs/img/01-apps.png)

## Filtering

`/` on Apps and Services filters what is already listed, instantly, and
keeps the enabled state a search result would not carry.

![Filtering](../../docs/img/02-apps-filter.png)

## Services

The same, for services. Some are nixarchy bundles, some are the real
upstream option — the line in the details says which.

![Services](../../docs/img/03-services.png)

## Selection

The packages nixarchy manages for you. `/` here searches the whole nixpkgs index instead. The placeholder changes
to say so.

![Packages](../../docs/img/04-packages-empty.png)

Ranked by where the query landed — exact name, prefix, anywhere in the
name, then the summary — because a plain substring match over 115,000
packages buries the obvious answer.

![Searching nixpkgs](../../docs/img/06-packages-search.png)

`unfree`, `broken` and `insecure` are flagged before anything is queued, and
`in Apps` says that the app list already covers a name: the app row gets
you the module, policies and defaults, where the bare package gets you a
binary.

![unfree and in Apps](../../docs/img/05-packages-unfree.png)

## Options

Every NixOS option — about 26,000 of them, including over 2,000
`services.*.enable`.
A service that is not in the curated catalogue is just options, and this
is how you reach it.

![Options](../../docs/img/07-options-search.png)

A boolean gets a real switch, and the form says which file it writes to. The type, the documentation and the
default are read from `options.json`.

![A boolean option](../../docs/img/08-option-form-boolean.png)

A type with no one-word answer gets the option's own example to edit,
instead of a widget pretending it can mean it. **An untouched field writes
nothing** — the value shown is the default, and leaving it alone keeps the
default, because a copied-out default is a line that reads as a decision
and is not one.

![A scaffolded option](../../docs/img/09-option-form-scaffold.png)

## Drafts

Software that is in no repository at all: a URL to a release, and the
machine's first attempt at a derivation for it. Empty here, which is what
most machines look like.

![Drafts](../../docs/img/12-drafts.png)

## Flakes

Type a flakeref and `RETURN`: what the flake offers, read before anything
is written or built. Module namespaces `nix flake show` cannot see into are
named as such rather than drawn as empty.

![A flake inspected](../../docs/img/13-flakes.png)

`RETURN` on "declare this as an input" asks for a name, suggested from the
repository. `RETURN` again declares it; `ESC` goes back.

![Naming the input](../../docs/img/14-flake-name-confirm.png)

## Queued

A package added is a line in a file, not a package installed. The footer
says what just changed and how much is waiting.

![A change queued](../../docs/img/17-queued.png)

## Applying

`a` asks first, because this rebuilds the system. `a` again starts it; any
other key cancels.

![The apply prompt](../../docs/img/15-apply-confirm.png)

## Keys

`?` shows the sheet, read from `bin/nixarchy-pkg-keys` — the same script
the Learn menu uses, so there is one list rather than two that drift.

![Keys](../../docs/img/10-keys.png)

## In the bar

A parcel and a count of what is waiting for the next rebuild. A queued
change is otherwise invisible: the file is edited and nothing is built.

![The bar widget](../../docs/img/11-bar-widget.png)
