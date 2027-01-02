# nixarchy.pkg for AI agents

A package manager panel for [nixarchy](https://github.com/olafkfreund/nixarchy) (Omarchy on NixOS). It searches nixpkgs, turns apps and services on, sets NixOS options and applies the result.

Two parts:

- **The panel** (QML), which a person drives with the keyboard.
- **The adapter**, `bin/nixarchy-pkg`, which does all the work and prints JSON. This is the part you use.

There is no background service. Pick your task: [install](#install), [configure](#configure), [use](#use) or [change the code](#change-the-code). The full manual is in `docs/manual/`.

## Rules

1. **Do not apply unless the person asked for it.** `apply` rebuilds and switches the whole system. Everything before it only edits files.
2. **Read `ok`, not the exit status.** Refusals exit 0 with `{"ok": false, "error": "..."}`.
3. **Use the adapter to change marked lines** (`#@pkg`, `#@opt`, `#@flake-input`). Their format is exact, and a hand edit can break removal.
4. **Do not restart the desktop shell** (`omarchy-restart-shell`) unless the person agrees. It is their live session.

## Install

**Check first. Current nixarchy already installs this plugin and turns it on at first login.**

```bash
nixarchy-plugin --enabled nixarchy.pkg && echo "installed and on"
readlink ~/.config/omarchy/plugins/nixarchy.pkg   # the version in use
```

| What you find | What to do |
| --- | --- |
| Installed and on | Nothing. |
| Installed but off | `omarchy plugin enable nixarchy.pkg` |
| nixarchy, but no plugin | Update nixarchy, and check that `programs.nixarchy.defaultPlugins.pkg` is not `false`. |
| No nixarchy | Install nixarchy first. The plugin needs its commands and cannot work alone. |

To use a newer version than the one nixarchy pins, add the input to `flake.nix`:

```nix
inputs.nixarchy-pkg = {
  url = "github:olafkfreund/nixarchy-pkg";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

Then, in the Home Manager configuration, with `inputs` and `pkgs` in scope:

```nix
programs.nixarchy.plugins."nixarchy.pkg".src =
  inputs.nixarchy-pkg.packages.${pkgs.stdenv.hostPlatform.system}.default;
```

The name must be `"nixarchy.pkg"`. With any other name nixarchy declares the plugin twice, and its own pinned version can win without a message.

Rebuild the way that machine is normally rebuilt. If the plugin was never on, enable it with the command in the table. A running shell may keep the old panel until the next login.

## Configure

| Setting | Where |
| --- | --- |
| The system flake | `NIXARCHY_FLAKE`, default `/etc/nixos`. The desktop session needs it too, not only a terminal: set `programs.nixarchy.flake`. |
| Key | New nixarchy installs bind `SUPER+ALT+N`. Otherwise add the line below. |
| Omarchy menu rows | Paste from `share/omarchy-menu.jsonc` into `~/.config/omarchy/extensions/omarchy-menu.jsonc`. |
| Do not install it | `programs.nixarchy.defaultPlugins.pkg = false;` |

```lua
-- ~/.config/hypr/bindings.lua; see taken keys with: omarchy menu keybindings --print
o.bind("SUPER + ALT + N", "Packages", "nixarchy-plugin nixarchy.pkg")
```

Search needs an index and a list of options. The panel makes both by itself when it opens, if 6 GiB of memory is free. For use without the panel, make them once. Neither needs root:

```bash
P=~/.config/omarchy/plugins/nixarchy.pkg/bin/nixarchy-pkg
$P reindex           # builds the search index, about a minute
$P options refresh   # reads the options of the person's own flake; needed for user scope
```

### Files it writes

| File | Holds |
| --- | --- |
| `~/.config/nixarchy/apps.nix` | apps, packages and system options |
| `~/.config/nixarchy/services.nix` | services |
| `~/.config/nixarchy/home.nix` | packages and options added with `--scope user` |
| `flake.nix`, `flake.lock` of the system flake | flake inputs, only through `flake add`, `update` and `remove` |

`apply` copies the selection into the system flake. Never edit that copy: the next apply overwrites it or stops.

## Use

The adapter is not on `PATH`. The examples use the `P` set above.

### Choose the right kind

Take the first that fits:

1. **App or service** in the catalogue: brings its module and defaults.
2. **Option**: one NixOS setting, such as `programs.git.enable`.
3. **Package**: only the program.
4. **Flake input**: software that is not in nixpkgs.

```bash
$P state | jq -r '.apps[], .services[] | select(.settings | not) | "\(.enabled)\t\(.id)"'
$P search --per-kind 5 -- firefox | jq '.rows'
```

In search results, read `flags` before you add a package:

- `curated:<id>`: this package is in Apps. Use `toggle app <id>` instead.
- `broken`, `insecure`, `unfree`: tell the person first. The panel asks twice about broken and insecure packages; the adapter does not.
- If `indexStale` is `true`, missing flags prove nothing. Run `reindex`.

### Queue, check, apply

```bash
$P toggle app signal                               # flips it: read state first
$P pkg add ripgrep                                 # or: pkg remove ripgrep
$P opt describe services.openssh.ports             # type, default, limits
$P opt set services.openssh.ports '[ 2222 ]'       # value is a Nix expression
$P opt replace services.openssh.ports '[ 22 ]'     # when it is already set
$P opt remove services.openssh.ports
# replace and remove take --expect <line>: nothing changes if the marked line differs

$P pending | jq '{total, changes, files}'          # what apply would change
$P check   | jq '{verdict, summary, reason}'       # evaluates a private copy
```

Show the person `pending` and the `check` verdict, then ask. After a yes:

```bash
$P apply    # the last line is {"nixarchyPkgApply": {"ok", "exit", "message"}}
```

- `evaluates` means that the configuration evaluates, not that it builds.
- `apply` asks for the password through polkit, so somebody must be at the desktop. It can take long, so do not kill it.
- To undo something queued, run the opposite command. To undo an apply, use a NixOS rollback.

### All commands

| Command | Does | Writes |
| --- | --- | --- |
| `state` | catalogue, selection, inputs, index status | no |
| `search [--kind pkg\|opt\|app] [--limit N] -- <query>` | ranked rows of one kind, or all | no |
| `search --per-kind N -- <query>` | best N options and best N packages | no |
| `opt describe <path>` | type, default, example, limits | no |
| `pending`, `check [--dry-run]` | what would change, and whether it evaluates | no |
| `flake show <ref>`, `flake list` | what a flake offers; the declared inputs | no |
| `toggle app\|service <id>` | turn on or off | selection |
| `pkg add\|remove <attr>` | `add` also takes `--stable` or `--unstable` | selection |
| `opt set\|replace\|remove <path> [value]` | one marked option line; `replace` and `remove` take `--expect <line>` | selection |
| `draft new <url>`, `draft undraft <name>` | package software nixpkgs lacks | selection |
| `flake add [--no-follows] [--no-flake] <name> <ref>` | declare and lock an input | system flake |
| `flake update\|remove <name>` | `remove` takes only inputs added here | system flake |
| `recover [--discard]` | undo, or keep, an interrupted write | selection or flake |
| `options refresh`, `reindex` | rebuild caches; `reindex` does both | cache |
| `apply [--pin <part>=<sha256>]` | **rebuild and switch** | **the system** |

`pkg` and `opt` take `--scope user` for the person's own Home Manager. If `state` has `userScope.available: false`, its `reason` says why.

Which JSON fields are stable: `docs/manual/from-a-terminal.md`.

### When it refuses

| `error` says | Do |
| --- | --- |
| no search index yet | `reindex` |
| an earlier write was interrupted | Show the person the named files. Then `recover` puts them back, or `recover --discard` keeps them. |
| another write or an apply is running | Wait and try again. Do not remove lock files. |
| is already in … remove it first | `opt replace` |
| changed since it was read, or is no longer there | Read the file again, show the person the line as it is now, and ask before retrying. |
| is still referred to at … | Remove that use of the input first. |

If the panel shows "queue unknown", run `pending` to see why. The panel starts with five tabs; `F4` shows Options, Drafts and Flakes. If the Flakes tab finds no flake, check `flakeDir` and `flakeFound` in `state`. More cases: `docs/manual/troubleshooting.md`.

## Change the code

| Path | Holds |
| --- | --- |
| `bin/nixarchy-pkg` | the adapter: commands, locking, backup and undo |
| `lib/flake.sh` | its `flake` commands, sourced by the adapter |
| `PkgModel.qml`, `Rows.js` | the panel's state; the rows of each tab |
| `Menu.qml`, `Card.qml` | window and keys; layout |
| `OptionForm.qml`, `OptionValues.js` | the option form; text to Nix and back |
| `Panel.qml` | the bar widget |
| `bin/nixarchy-pkg-keys` | the key sheet |
| `tests/` | `adapter.sh`, and one `tst_*.qml` per part |
| `plan/`, `spec/`, `intent/` | the approved design of each change |

```bash
nix develop                    # linters and language servers
nix flake check                # everything CI checks, in a sandbox
bash tests/adapter.sh          # the adapter, on throwaway configs; a few minutes
omarchy plugin validate "$(nix build --no-link --print-out-paths)"
```

- **New file:** add it to the package in `flake.nix`, and to the checks there that name files one by one.
- **New or changed key:** update the footer, `bin/nixarchy-pkg-keys` and `docs/manual/the-menu.md`.
- **JSON:** build it with `jq`, never `printf`. One object per command, exit 0.
- **Writes:** go through `begin_write`, `guard` and `committed`, so an interrupted write can be undone. Never `mv` onto a person's file.
- **Do not reimplement nixarchy's writers** (`nixarchy-pkg-add`, `nixarchy-apply` and the rest). Call them.
- **No symlinks in the plugin:** the validator refuses them.
- **QML:** colours and font sizes come from the theme (`Color.*`, `Style.font.*`). A check refuses literals.
- **Bug fix:** start with a test that fails.
- **Try the panel in a virtual machine**, not on the person's desktop.
