---
status: draft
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

- **O1.** `docs/img/showcase.mp4` is a 1920x1080 H.264 video, shorter than 60 seconds and smaller than 10 MB. It has a title, one caption per scene and an end card with the address of the repository.
- **O2.** It shows the current panel, recorded in a virtual machine by `tools/record-tour.sh VM video`. Nothing of the host is in it, and nothing is applied.
- **O3.** The home page plays it. The README and the showcase page show its poster, which links to it.
- **O4.** The same file can be uploaded to Reddit, with a post text ready for the owner.

## Design

`record-tour.sh` gets a third recording mode, `video`. It plays the scenes of the tour that exist already, so there is one scene list. Two things differ from the tour:

- The guest's screen is set to double scale while it records, so the panel is drawn at 1842x1248 and stays sharp at 1080p. The mode puts the old scale back when it ends, also after an error.
- `ffmpeg` puts each scene on a 1920x1080 canvas in the panel's own colours, with a caption above it. It opens on the whole guest desktop with the panel appearing, between a title and an end card.

Captions say only what the picture shows:

| Scene | Caption |
|---|---|
| title | nixarchy.pkg: a package manager panel for NixOS |
| desktop | One key opens it, on top of your desktop |
| find | Type once: apps, services, options and packages |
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

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Video | `ffprobe` for size, codec and length; file size | pre-merge |
| O2 Content | one frame per scene, looked at; the guest's scale is back afterwards | pre-merge |
| O3 Pages | link check; the home page rendered in a browser; after the merge the public page plays it | pre-merge |
| O4 Reddit | H.264, yuv420p and faststart by `ffprobe`; the owner has the text | pre-merge |

## Steps

1. `tools/record-tour.sh`: the `video` mode as described → verify by `shellcheck` and a take
   Deps: none
   Traps: the frame area is in logical pixels, so it stays the same at double scale. Never touch the live shell.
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

1. Open the public home page and see that the video plays.
2. The owner posts on Reddit; no agent posts there without a separate yes.

## Tests

`shellcheck tools/record-tour.sh`, `nix flake check`, the link check.

## Rollback

Revert the merge.

## Deviations

None yet.

## Evidence

## Review triage
