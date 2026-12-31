---
status: approved
issue: 133
tiers:
  1: "standard — the recorder is rewritten to drive a virtual machine, checked by a dry run and shellcheck"
  2: "light — pictures and a video from the virtual machine, no code"
  3: "light — text corrections in the manual, README and showcase, with the link check"
  4: "light — one post, with text approved here"
reviewers:
  - codex (plan) # agent-team default plan reviewer
  - codex (diff) # Claude implements every step, so another provider reviews
files:
  - tools/record-tour.sh
  - docs/img/*
  - docs/index.md
  - docs/llms.txt
  - docs/manual/*.md
  - assets/showcase/README.md
  - README.md
  - plan/2026-12-30-133-showcase-refresh.md
dependencies: []
---

# Plan: a showcase that shows the panel as it is, and a news post

## Why

The panel opens on Find since #129. Fifteen pictures were taken again that day. The tour video, its GIF and poster, the two option form pictures and the bar widget are from September: they show no Find, no Queue tab and an old footer. `tools/record-tour.sh` can only record on a live desktop, where it restarts the shell. The work of #119 to #131 has not been announced anywhere.

## Proposed outcome

- **O1.** The tour starts on Find and shows, in order: an app above its package, the explanation before a risky pick, a change queued, the option form, a flake inspected, and the apply prompt. It is shorter than 60 seconds.
- **O2.** The option form and bar pictures show the current panel, in the same theme as the others; the forms also in the same size.
- **O3.** The tour and all pictures except the bar widget are made by one script in a virtual machine. The script never touches the live desktop.
- **O4.** The manual, README and showcase describe what the panel does today.
- **O5.** The news post is on the nixarchy discussions page, once users can get the update.

## Design

**The recorder.** `tools/record-tour.sh VM` drives a running `nixarchy-desktop` virtual machine through `nixarchy vm exec`: `wtype` presses the keys, and `grim` takes one picture after each key or typed letter. `ffmpeg` joins the pictures, each with its own duration, into `tour.webm`, `tour.gif` and `tour-poster.png`. The same scene list gives the stills. This way of taking pictures worked in #125 and #128. The code that records the live screen, restarts the shell and finds an empty workspace is deleted.

- The script refuses a name that is not a running virtual machine, and it runs nothing on the host except `nixarchy vm exec` and `ffmpeg`.
- It never confirms an apply: the last scene presses `a` once, waits for "a again to rebuild", and presses Esc. The old `--apply-shots` list, whose second `a` switches the system, is deleted.
- Before the first key it checks inside the guest that the plugin is the build under test, the index is fresh, `search` finds `google-chrome` with its app link and one package marked insecure or broken, and `opt describe` answers for the options shown. If one fails it stops and says which.
- `--stills` lists every numbered picture except `11-bar-widget.png`, and a dry run must produce exactly that list.
- The guest is made for this and removed afterwards. It has no list of NixOS options and no index, so the setup of #128 is repeated before the run: a `nixarchy-search` copy that names the host's `options.json` in the shared store, then `reindex`.
- The bar widget is one small picture, cut from a full screenshot of the same guest.

**The text.** Every manual page is read next to the running panel in the guest, and only what is wrong is changed. "Older shots of a real machine" leaves the showcase.

**The post.** It goes in the *Announcements* category, like the earlier hand-written news. Its pictures link to this repository at the merge commit, so a later retake does not change the post. It is posted when the pin is on nixarchy's `main` and `edge`, because until then nobody can get what it describes.

**Rejected**

- Recording video in the guest: it draws in software and drops frames; a picture per key is sharp and repeatable.
- A "What's new" page in the manual: the post is the news, and a second copy goes stale.
- A new version number: it would need another pin bump for documentation only.

## The post

Title: **The package panel now finds everything in one place**

> The package panel (**Install ▸ Packages**, or **Super+Alt+N** on newer installs) has a new first tab, explains risky picks before it adds them, and searches about twice as fast.
>
> *(picture: 18-find-app.png)*
>
> ## New
>
> **Find: type once, see everything.** You no longer need to know whether something is an app, a service, an option or a package. Find shows the matches from all four, always in that order. If a package also has an app entry, the app comes with it, marked **recommended**, because the app brings its module and defaults.
>
> **Risky picks explain themselves first.** For a package that nixpkgs marks broken or insecure, the first Return says why and the second adds it to your queue. For a package that already has an app entry, the second Return takes you to the app instead.
>
> *(picture: tour.gif)*
>
> **The footer shows the keys that work right now**, on every tab. The option form says which file it will write to.
>
> **Search is about twice as fast.** On a test index of 137,000 packages and options, one search went from 1.0 to 0.4 seconds.
>
> ## Fixed
>
> - Editing a list option no longer drops blank items.
> - Removing a flake input is refused while a `.nix` file in your system flake still names it.
> - Left and Right in the search field no longer change tab.
> - A finished change is no longer reported as failed when your configuration is large.
>
> ## Good to know
>
> - The panel opens on Find with the cursor in the search field. **Tab** takes you to Apps, where it used to open.
> - Find shows at most 20 options and 20 packages. For a broad word such as `git`, type more, or use the Selection tab for packages and the Options tab for options.
>
> ## Getting it
>
> Update nixarchy and rebuild as usual. The panel is on by default. If it still looks the same, log out and back in.
>
> Press **?** in the panel for every key; the [manual](https://olafkfreund.github.io/nixarchy-pkg/manual/) explains the rest. For AI agents there is now an [AGENTS.md](https://github.com/olafkfreund/nixarchy-pkg/blob/main/AGENTS.md). If something is wrong or missing, reply here or [open an issue](https://github.com/olafkfreund/nixarchy-pkg/issues).

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Tour | one frame per scene, looked at; `ffprobe` gives a length under 60 s | pre-merge |
| O2 Pictures | the new pictures, looked at; the form pictures are 921 by 624 like the others | pre-merge |
| O3 One script | a `--stills` run in the guest writes exactly the numbered pictures in `docs/img` except the bar picture, and a tour run writes the three tour files; `grep` finds no `hyprctl`, `ydotool` or shell restart in it; it exits with an error for an unknown virtual machine | pre-merge |
| O4 Text | a check of every Markdown link and picture and every HTML `src`, `href` and `poster` in the README, showcase, home page and manual finds no missing file; a list of corrected statements in Evidence | pre-merge |
| O5 Post | the link to the post, and its pictures load | post-merge |

## Steps

1. `tools/record-tour.sh`: replace the live-desktop half as described, with the scenes of O1 → verify by `shellcheck`, a run without encoding, and the unknown-machine error
   Deps: none
   Traps: restart the guest's shell after swapping the plugin, or the old model stays loaded. The panel ignores keys for up to a minute after the first letter while icons load: warm it up first. Never touch the live shell.
   Skills: nixarchy-vm:microvm-sandbox
2. `docs/img/`: `tour.webm`, `tour.gif`, `tour-poster.png`, `08-`, `09-` and `11-`; take any other picture again only if it differs from the panel → verify by looking at each
   Deps: 1
   Traps: the pictures must not show anything of the host. Remove the virtual machine afterwards.
   Skills: nixarchy-vm:microvm-sandbox
3. `docs/index.md`, `docs/llms.txt`, `docs/manual/*.md`, `README.md`, `assets/showcase/README.md`: correct what is wrong, the tour's description and picture sizes included → verify by the link check and `nix flake check`
   Deps: 2
   Traps: a key change also belongs in `bin/nixarchy-pkg-keys`; no key changes here.
   Skills: none
4. After the merge: the news post → verify by opening it
   Deps: 3, and nixarchy's pin on `main` and `edge`
   Traps: a post is public and is emailed to followers at once. Post it once, with the approved text.
   Skills: none

## Post-merge

1. For step 4, check that nixarchy's `main` and `edge` both pin nixarchy-pkg at a291ec5 or later, then post the text above in Announcements with the two pictures, and open the post to see that they load.

## Tests

`shellcheck tools/record-tour.sh`, the link check, `nix flake check`.

## Rollback

Revert the merge. The post can be edited, or deleted by the owner.

## Deviations

- O3's `grep` was meant to prove that the script cannot touch the live desktop. The script does contain `hyprctl` (is the panel open?) and a shell restart (to load the plugin), but both run inside the virtual machine, through `guest`.
- The modes are words, `stills` and `tour`, not `--stills`.
- `09-` shows `programs.git.config`. `services.tailscale.extraUpFlags`, used at first, now has a list form, so it no longer shows the text box.
- `setup` also keeps the guest awake. After some idle minutes it turned its screen off and locked, and the keys went to the lock screen.
- All numbered pictures were taken again, not only the ones that differ, so that one run made the whole set. The bar picture was cut by hand from the same virtual machine at double scale.

## Evidence

- 1: `shellcheck tools/record-tour.sh` → clean
- 1: `tools/record-tour.sh nope stills` → "no running virtual machine called 'nope'", exit 1
- 1 red: a take before the panel was warmed up and the script waited after each key → typed text missing in the Find, risky, queued and flake scenes
- 1: a machine with a shared folder, one from another template, and a locked guest → each refused, exit 1
- 1: a scene with an unknown key → stops, exit 1
- 1: `setup`, `tour` and `stills` with the final script in a restarted guest → all exit 0, the same scenes and pictures as the committed ones
- 2: `tools/record-tour.sh pkg133 stills` → 17 stills; looked at on a contact sheet
- 2: `tools/record-tour.sh pkg133 tour` → 53.24 s; looked at on a contact sheet
- 3: link check of Markdown links and HTML `src`, `href`, `poster` → 111 targets, 0 broken
- 3: `nix flake check` → all checks passed
- O1: `ffprobe docs/img/tour.webm` → 920x624, 53.24 s; Find with Chrome above its package, the warning on cypress, lazygit queued, the option form, a flake inspected, the apply prompt, in that order
- O2: `magick identify docs/img/0[89]-*.png` → 921x624; the bar picture is 440x112 and shows the badge
- O3: `tools/record-tour.sh pkg133 stills` → every numbered picture except `11-`; the tour run writes `tour.webm`, `tour.gif` and `tour-poster.png`; for `grep`, see Deviations
- O4: link check → 0 broken. Corrected statements:
  - counts: packages 115,000, options 26,000, over 2,000 `services.*.enable`, more than 60 apps
  - the line a pick writes is in the details, not on the row; an option row shows its description, not its type
  - `RETURN` also turns an app on; `■` also marks a package already in the selection
  - the bar icon is a parcel, not a snowflake; the tab is Selection, not Packages
  - `home.nix` is one of the files, and declaring a flake input is a second write the plugin makes itself
  - `search --kind app` exists; a stale index can hide warnings
  - the pictures come from a virtual machine, and the tour starts on Find; its sizes and descriptions
## Review triage

- codex-plan r1: 5 findings
- codex-plan r1 F1 the check could pass without the script making every still, and the old list applies for real => fixed (plan/2026-12-30-133-showcase-refresh.md)
- codex-plan r1 F2 the guest needs options, an index and flags that nothing checked first => fixed (plan/2026-12-30-133-showcase-refresh.md)
- codex-plan r1 F3 three statements in the post were not exact => fixed (plan/2026-12-30-133-showcase-refresh.md)
- codex-plan r1 F4 the search advice could send users to the wrong tab => fixed (plan/2026-12-30-133-showcase-refresh.md)
- codex-plan r1 F5 the link check did not cover the home page video and showcase => fixed (plan/2026-12-30-133-showcase-refresh.md)
- codex-diff r1: 7 findings
- codex-diff r1 F1 [blocker] setup could write to a host folder shared with the guest => fixed (tools/record-tour.sh)
- codex-diff r1 F2 a failed key or wait did not stop a scene => fixed (tools/record-tour.sh)
- codex-diff r1 F3 the check accepted a warning on another row than the one the scene picks => fixed (tools/record-tour.sh)
- codex-diff r1 F4 the tour left the apply prompt armed => fixed (tools/record-tour.sh)
- codex-diff r1 F5 home.nix was described as a NixOS module => fixed (docs/manual/how-it-works.md)
- codex-diff r1 F6 updating and removing an input are direct writes too => fixed (docs/manual/how-it-works.md)
- codex-diff r1 F7 the wider video could overflow a narrow page => fixed (docs/manual/getting-started.md)
