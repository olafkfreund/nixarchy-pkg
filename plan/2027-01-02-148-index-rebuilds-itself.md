---
status: draft
issue: 148
tiers:
  1: "standard — new branch in one command, with regression tests"
  2: "standard — new local logic in the panel's model, with regression tests"
  3: "light — three texts in one file, with existing and new checks"
  4: "light — documentation"
  5: "light — a check in a virtual machine, no committed code"
reviewers:
  - codex (plan) # default plan reviewer
  - codex (diff) # Claude implements, so another provider reviews
files:
  - bin/nixarchy-pkg
  - bin/nixarchy-pkg-keys
  - PkgModel.qml
  - Card.qml
  - tests/adapter.sh
  - tests/qml/tst_pkgmodel.qml
  - tests/qml/tst_card.qml
  - tests/qml/tst_menu.qml
  - docs/manual/*.md
  - AGENTS.md
  - README.md
  - plan/2027-01-02-148-index-rebuilds-itself.md
dependencies: []
---

# Plan: the search index rebuilds itself

## Why

Search needs an index that a person has to build with `r` or `reindex`. After each nixpkgs update it is stale until somebody presses `r`, and warnings (broken, insecure, unfree) can be missing until then. On a new installation there is none, and package search answers only with an error.

Stale options are already read again in the background when the panel opens (`_optionsAutoRefresh` in `PkgModel.qml`). The index is not.

## Proposed outcome

- **O1.** Opening the panel with a missing or stale index starts one rebuild in the background, and so does the state read after an apply. Nobody presses a key.
- **O2.** During the rebuild the panel can be used as usual: the footer keeps its keys, writes work, and the texts say that the index is being rebuilt instead of asking for `r`.
- **O3.** With less than 6 GiB of memory available, the automatic rebuild does not start and the panel says so. `r` still rebuilds.
- **O4.** A failed or skipped automatic rebuild is not repeated until an index came out fresh or the shell started again.
- **O5.** A search never reads a half-written index.

## Design

Measured on 2027-01-02, into a throwaway cache on a busy machine: 73 s, 99 s of CPU, 4.9 GiB peak in one process, a 61 MB index.

**Adapter.** `reindex --auto` is `reindex` with two differences:

- It runs the index builder under `nice -n 19`.
- It first reads `MemAvailable`. Under 6 GiB it does not run the builder. It answers `ok: false`, the index facts and an `error` that names the reason and the key. The options are read all the same, because the panel already does that today without asking.

An unreadable `MemAvailable` counts as enough: it must not switch the feature off. Tests point `NIXARCHY_PKG_MEMINFO` at a file of their own.

Both forms set `TMPDIR` for the builder to the adapter's own work directory, in the state directory. The builder writes a temporary file and moves it onto the index. From `/tmp` that is often a copy between file systems, which a search can read half-way. Today that is rare; with automatic rebuilds people will be searching at that moment. If a person keeps state and cache on different file systems, it remains a copy, as today.

**Panel.** After a state answer, `_indexAutoRebuild()` starts `reindex --auto` when the index is stale or missing and none of these holds: it already tried (`_indexAuto`), a rebuild runs, an apply runs, an options refresh runs. `_indexAuto` is cleared when an answer says that the index is fresh.

- `reindex` reads the options too, and the two share a lock that refuses a second reader. So when a rebuild starts, the automatic options refresh does not. When an options refresh is in the way, the rebuild starts after it ends.
- After an apply the options are then read twice. Accepted: it is in the background, and the second read belongs to the rebuild.
- The automatic options refresh also runs when the options were never read from the flake (`optionsSource` is `system`) and a flake was found. That is the second setup step a new user has to know today.
- When a rebuild ends, Find searches again, as now. Options and Selection search again only when they show an error, because a new answer moves their cursor to the top.

**Texts** while a rebuild runs: the footer's index line is "rebuilding the search index…"; the warning line says "Warnings may be missing: the search index is being rebuilt."; a search without an index says "building the search index -- results appear when it is done". The footer shows "working…" only for a write, no longer for a rebuild.

Rejected:

- Rebuilding at login or with a systemd timer: 5 GiB at every login after an update, also for people who do not open the panel.
- A lock against two rebuilds at once (the panel and a terminal). Both write the same index, and each publishes it in one move. The cost is memory; the check above covers the panel's side.
- Downloading a prebuilt index: a server to run, and it cannot know the person's own nixpkgs.

Risks: an evaluation that grows past 6 GiB, and a battery that pays for about 100 s of CPU after an update.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 A missing or stale index is rebuilt without a key | model tests; step 5 in a virtual machine, with no index and with a stale one | pre-merge |
| O2 The panel stays usable and its texts are right | card and menu tests; a screenshot from step 5 | pre-merge |
| O3 Too little memory: no rebuild, a reason, and `r` still works | adapter tests with 5 GiB, 7 GiB and an unreadable file | pre-merge |
| O4 No repeat after a failure, a new try after a fresh index | model tests | pre-merge |
| O5 No half-written index | adapter test: the builder's `TMPDIR` is in the state directory | pre-merge |

## Steps

1. `tests/adapter.sh` (about 1971), then `bin/nixarchy-pkg` `cmd_reindex` (2343), its usage line and the comment at 31: tests first, see them fail, then `--auto`, `nice`, the memory check and `TMPDIR`. An unknown argument is refused. → verify by `bash tests/adapter.sh` and `shellcheck`
   Deps: none
   Traps: JSON through `jq`; one object, exit 0 on a refusal; keep `setsid` and `CHILD`, so an interrupted rebuild still dies with the adapter; a timeout (124, 137) must still be recognised through `nice`.
   Skills: none
2. `tests/qml/tst_pkgmodel.qml`, then `PkgModel.qml` (`_reindexer` 531, `_optionsAutoRefresh` 565, `_finishOptionsRefresh` 583, `_absorb` 604-667, `_settleSearch` 882, `reindex` 1284): tests first. Cases: stale, missing, fresh; busy with apply, options refresh or rebuild; failed once, then a fresh index, then stale again; options never read, with and without a flake. → verify by `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint`
   Deps: 1
   Traps: exit and answer come in either order; the model is a singleton that outlives the window, so the flag lasts as long as the shell; existing tests absorb stale states and must not start a process by accident.
   Skills: none
3. `Card.qml` (149, the footer's `indexAge` and `hints`) and `indexLine` in `PkgModel.qml`, with tests in `tst_card.qml` and `tst_menu.qml`. → verify by the same checks
   Deps: 2
   Traps: the spinner (`waiting`) keeps running during a rebuild; colours and sizes only from the theme.
   Skills: none
4. `docs/manual/` (`packages.md`, `options.md`, `troubleshooting.md`, `from-a-terminal.md`), `AGENTS.md`, `README.md` if it names the steps, `bin/nixarchy-pkg-keys`: the two setup steps become optional for the panel and stay for terminal use; document `--auto`; 45 seconds becomes "a minute or more". → verify by `nix flake check` and the local link check
   Deps: 3
   Traps: the key sheet has its own test.
   Skills: none
5. In a disposable `nixarchy-desktop` virtual machine: remove the index, open the panel, touch no key, see the index come out fresh; make the stamp old and open again; take a screenshot during a rebuild; then with too little memory. → verify by `state` before and after, and the pictures
   Deps: 3
   Traps: never the live shell; give the guest at least 8 GiB, for the 6 GiB rule; remove only the VM made here.
   Skills: microvm-sandbox

## Post-merge

1. Bump the plugin in nixarchy. It reaches the desktops with its `edge` branch. Needs the owner's yes.

## Tests

`nix flake check`, `bash tests/adapter.sh`, `omarchy plugin validate "$(nix build --no-link --print-out-paths)"` pass.

## Rollback

Revert the merge commit. The index and its stamp keep their format, so nothing has to be cleaned up.

## Deviations

None yet.

## Evidence

None yet.

## Review triage

None yet.
