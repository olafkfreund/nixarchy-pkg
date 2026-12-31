---
status: approved
issue: 145
tiers:
  1: "standard — a new mode in the recorder, checked by shellcheck, ffprobe and frames looked at"
  2: "light — run the script and commit its two files"
  3: "light — markup and text on three pages, with the link check"
reviewers:
  - codex (plan) # agent-team default plan reviewer
  - codex (diff) # Claude implements every step, so another provider reviews
files:
  - tools/record-tour.sh
  - docs/img/showcase.mp4
  - docs/img/showcase-poster.png
  - docs/index.md
  - README.md
  - assets/showcase/README.md
  - plan/2026-12-31-145-showcase-video.md
dependencies: []
---

# Plan: a captioned showcase video

## Why

The tour is silent, 920x624 and has no captions, so it makes sense only next to the manual. Reddit needs an H.264 MP4 that explains itself with the sound off.

## Proposed outcome

- **O1.** `docs/img/showcase.mp4` is a 1920x1080 H.264 video, shorter than 70 seconds and smaller than 10 MB. It has a title, one caption per scene and an end card with the address of the repository.
- **O2.** It shows the current panel, recorded in a virtual machine by `tools/record-tour.sh VM video`. Nothing of the host is in it, and nothing is applied.
- **O3.** The home page plays it. The README and the showcase page show its poster, which links to it.
- **O4.** The same file can be uploaded to Reddit, and this plan holds a post text ready for the owner.

## Design

`record-tour.sh` gets a third recording mode, `video`. It plays the scenes of the tour that exist already, so there is one scene list. Two things differ from the tour:

- While it records, the guest's screen is 3840x2160 at scale 3 instead of 1280x800 at scale 1. The desktop is then a true 16:9 picture and the panel is 2766x1686 pixels (measured: `179,79 922x562` in logical pixels). That leaves room to zoom in without blur. The mode puts the old size and scale back when it ends, also after an error.
- `ffmpeg` puts each scene on a 1920x1080 canvas, over the guest's blurred wallpaper, with a caption above it. The last hold of a scene zooms in slowly on the part the caption is about, so it can be read on a phone. The video opens with a title card, then the whole guest desktop, closed and with the panel open, and closes with an end card.

Captions say only what the picture shows:

| Scene | Caption |
|---|---|
| title | nixarchy.pkg: a package manager panel for NixOS |
| desktop | It opens on top of your desktop |
| find | Type once. The recommended way comes first |
| risky | It explains a risky pick before it adds it |
| queued | Picks are queued. Nothing is built yet |
| form | Set NixOS options in a form |
| flake | See what a flake offers before you add it |
| apply | Apply when you are ready |
| end | github.com/olafkfreund/nixarchy-pkg |

There is no sound: Reddit and the home page both start muted, and music needs a licence.

**Rejected**

- Screen capture in the guest: it draws in software and drops frames (see plan 133).
- Replacing the tour: the manual uses it at its small size, without captions, next to its own text.
- A video tag in the README: GitHub does not play a file from the repository there. A poster that links to it works.

**Risk:** the scenes press Return on a row by its place. `ready` already checks that before a take.

## The Reddit text

For the owner to post, as a native video upload. Title: **I made a keyboard-driven package manager panel for NixOS (Omarchy/Quickshell)**

> Installing something on NixOS starts with a question: is it a package, a `programs.x.enable` option, or a service? This panel searches all of them at once and puts the recommended way first.
>
> - Type once: apps, services, NixOS options and packages in one list
> - It explains broken and insecure packages before it adds them
> - Options get a form built from their declared type
> - For software outside nixpkgs, it shows what a flake offers before you add it as an input
> - Picks are queued in plain Nix files. Nothing is built until you apply, and an apply is a normal generation, so it rolls back
>
> It is a plugin for nixarchy (Omarchy on NixOS) and does not work without it. The video was recorded in a virtual machine.
>
> Code: https://github.com/olafkfreund/nixarchy-pkg
> Manual: https://olafkfreund.github.io/nixarchy-pkg/manual/
>
> Feedback is welcome, above all on what it should explain better.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Video | `ffprobe` for size, codec and length; file size | pre-merge |
| O2 Content | one frame per scene, looked at; the guest's scale is back afterwards | pre-merge |
| O3 Pages | link check; the home page rendered locally in a browser plays it, and both poster links lead to it | pre-merge |
| O4 Reddit | H.264 and yuv420p by `ffprobe`; the `moov` atom comes before `mdat`; the text is in this plan | pre-merge |

## Steps

1. `tools/record-tour.sh`: the `video` mode as described → verify by `shellcheck` and a take
   Deps: none
   Traps: the frame area is in logical pixels and moves with the size of the screen. Never touch the live shell.
   Skills: nixarchy-vm:microvm-sandbox
2. `docs/img/showcase.mp4`, `docs/img/showcase-poster.png`: made by step 1 → verify by looking at one frame per scene
   Deps: 1
   Traps: remove the virtual machine afterwards
   Skills: none
3. `docs/index.md`, `README.md`, `assets/showcase/README.md`: show it → verify by the link check and a rendered page
   Deps: 2
   Traps: the home page's video needs its size set, or the page jumps while it loads
   Skills: none

## Post-merge

1. Open the public home page and see that the video plays (the public half of O3).
2. The owner posts on Reddit; no agent posts there without a separate yes.

## Tests

`shellcheck tools/record-tour.sh`, `nix flake check`, the link check.

## Rollback

Revert the merge.

## Deviations

- The guest's key repeat is off while it records. At 3840x2160 it draws so slowly that held keys repeated ("goooogllle"). The old value is put back with the old screen.
- Two waits in the shared scene list are longer (`queued`, `apply`), so that the queue count has caught up. The tour uses the same list.
- The risky scene zooms to 1.08 only: more cuts off the end of the warning.

## Evidence

- 1: `shellcheck tools/record-tour.sh` → no findings
- 1: `record-tour.sh pkgvideo video` with an unknown key in the first scene → exit 1, no files left, the guest back at 1280x800 scale 1 and key repeat 40
- 2: `tools/record-tour.sh pkgvideo video` → exit 0, 60.2 s, the guest back at 1280x800 scale 1 and key repeat 40
- 2: docs/img/showcase.mp4
- 2: docs/img/showcase-poster.png
- 3: `link check on docs/index.md, README.md and assets/showcase/README.md` → 47 local targets, 0 missing
- O1: `ffprobe docs/img/showcase.mp4` → h264, 1920x1080, 30 fps, 60.23 s, 4,966,309 bytes
- O2: `a frame every 2 seconds, looked at` → title, seven scenes and end card, each with its caption; nothing of the host; the apply is only asked for
- O3: `jekyll build, then the home page in headless Chromium` → plays: 11.0 s played after 11 s, 946x532, no error
- O4: `ffprobe -v trace docs/img/showcase.mp4` → yuv420p, and the order is ftyp, moov, mdat

## Review triage

- codex-plan r1: 4 findings
- codex-plan r1 F1 [blocker] the crop is only right for a 1280x800 screen => fixed (plan/2026-12-31-145-showcase-video.md)
- codex-plan r1 F2 [blocker] the Find caption named services, which that search does not show => fixed (plan/2026-12-31-145-showcase-video.md)
- codex-plan r1 F3 [blocker] public playback was listed as a check before the merge => fixed (plan/2026-12-31-145-showcase-video.md)
- codex-plan r1 F4 no step made the Reddit text, and faststart had no real check => fixed (plan/2026-12-31-145-showcase-video.md)
- codex-diff r1: 8 findings
- codex-diff r1 F1 [blocker] the screen's scale was compared as text => fixed (tools/record-tour.sh)
- codex-diff r1 F2 the old screen and key repeat were assumed, not read => fixed (tools/record-tour.sh)
- codex-diff r1 F3 a failed restore skipped the clean-up => fixed (tools/record-tour.sh)
- codex-diff r1 F4 encoders could outlive a failed take => fixed (tools/record-tour.sh)
- codex-diff r1 F5 nothing checked that the panel had closed => fixed (tools/record-tour.sh)
- codex-diff r1 F6 the desktop scene had no caption => fixed (tools/record-tour.sh)
- codex-diff r1 F7 the post said that the search covers flakes => fixed (plan/2026-12-31-145-showcase-video.md)
- codex-diff r1 F8 the post said that everything waits for an apply => fixed (plan/2026-12-31-145-showcase-video.md)
