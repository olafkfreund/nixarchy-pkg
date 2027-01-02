---
status: approved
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
- **O4.** A failed or skipped automatic rebuild is not repeated until an index came out fresh, an apply succeeded or the shell started again.
- **O5.** A search never reads a half-written index.

## Design

Measured on 2027-01-02, into a throwaway cache on a busy machine: 73 s, 99 s of CPU, 4.9 GiB peak in one process, a 61 MB index.

**Adapter.** `reindex --auto` rebuilds the index only. It differs from `reindex` in three ways:

- It does not read the options. The panel already has its own process for that, so the two never compete for the options lock.
- It runs the builder under `nice -n 19`, inside the present `setsid timeout`.
- It first reads `MemAvailable`. Under 6291456 kB (6 GiB) it does not run the builder and answers `ok: false`, the index facts and the reason. An unreadable value counts as enough: it must not switch the feature off. Tests point `NIXARCHY_PKG_MEMINFO` at a file of their own.

Both forms give the builder a private `TMPDIR` inside the cache directory, removed on exit. The builder writes a temporary file and moves it onto the index. From `/tmp` that is often a copy between file systems, which a search can read half-way; inside the cache directory it is one rename.

**Panel.** One function, `_background()`, decides what to start. It runs after a state answer and after a rebuild, an options refresh or an apply has ended, which means both its answer and its exit (or a failed start).

- It does nothing while an apply, a rebuild or an options refresh runs.
- Index stale or missing and not tried yet (`_indexAuto`): start `reindex --auto`.
- Otherwise, options due and not tried yet: start the options refresh, as today. New: options that were never read from the flake (`optionsSource` is `system`) are due too when a flake was found. That is the second setup step a new user has to know today.
- A rebuild that ends is followed by a state read, and only that read says whether the index is fresh. So an answer about the system before an apply cannot hide that the index is stale after it.
- `_indexAuto` is cleared when a state read says fresh, and when an apply succeeds. A rebuild that an apply made obsolete is therefore done again, and a plain failure is not.
- The refresh after an apply, which starts at once today, goes through `_background()` too: index first, then options.

An automatic rebuild never writes the message line, because that would replace an error or cancel an armed second press. Its progress, refusal and failure go into the footer's index line. `r` keeps its messages and its present behaviour, also during an apply.

When a rebuild ends, Find searches again, as now. If there was no index when it started, Options and Selection search again too, through the queue that `runSearch()` has for a search still under way. With a stale index they do not, because a new answer moves their cursor to the top.

**Texts** while a rebuild runs: the footer's index line is "rebuilding the search index…", and after a refusal or failure the reason with the key; the warning line says "Warnings may be missing: the search index is being rebuilt."; a search without an index says "building the search index -- results appear when it is done". The footer shows "working…" only for a write, no longer for a rebuild.

Rejected:

- Rebuilding at login or with a systemd timer: 5 GiB at every login after an update, also for people who do not open the panel.
- A lock against two rebuilds at once. `nixarchy search` in a terminal builds the index without this adapter, so a lock here would not stop it. Two rebuilds publish the same index, each with one rename. What remains is memory: both can pass the check before either has grown.
- Downloading a prebuilt index: a server to run, and it cannot know the person's own nixpkgs.

Risks: an evaluation that grows past 6 GiB, and a battery that pays for about 100 s of CPU after an update.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 A missing or stale index is rebuilt without a key | model tests; step 5 in a virtual machine, with no index and with a stale one | pre-merge |
| O2 The panel stays usable and its texts are right | card and menu tests; a screenshot from step 5 | pre-merge |
| O3 Too little memory: no rebuild, a reason, and `r` still works | adapter tests at 6291456 kB, one less, and an unreadable file; `reindex` below the limit still runs the builder | pre-merge |
| O4 No repeat after a failure, a new try after a fresh index or an apply | model tests, with the apply ending before and after the rebuild | pre-merge |
| O5 No half-written index | adapter test, for both forms: the builder's temporary file has the index directory's device number | pre-merge |

## Steps

1. `tests/adapter.sh` (about 1971), then `bin/nixarchy-pkg` `cmd_reindex` (2343), its usage line and the comment at 31: tests first, see them fail, then `--auto`, `nice`, the memory check and `TMPDIR`. An unknown argument is refused. → verify by `bash tests/adapter.sh` and `shellcheck`
   Deps: none
   Traps: JSON through `jq`; one object, exit 0 on a refusal; keep `setsid` and `CHILD`, so an interrupted rebuild still dies with the adapter; a timeout (124, 137) must still be recognised through `nice`; run those stub cases through `--auto` as well, and check that a cancelled one leaves no process and no directory.
   Skills: none
2. `tests/qml/tst_pkgmodel.qml`, then `PkgModel.qml` (`_reindexer` 531, `_optionsAutoRefresh` 565, `_finishOptionsRefresh` 583, `_absorb` 604-667, `_settleSearch` 882, `reindex` 1284, `_apply` 1340): tests first. Cases: stale, missing, fresh; busy with an apply, an options refresh or a rebuild; failed once, then fresh, then stale again; an apply that succeeds during a rebuild, in both orders; options never read, with and without a flake; an error and an armed second press on screen while a rebuild succeeds, is refused or cannot start; a search on Options and on Selection answered before and after the rebuild. → verify by `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint`
   Deps: 1
   Traps: exit and answer come in either order; the model is a singleton that outlives the window, so the flag lasts as long as the shell; existing tests, and `test_successful_apply_refreshes_options`, absorb stale states and must not start a process by accident.
   Skills: none
3. `Card.qml` (149, the footer's `indexAge` and `hints`) and `indexLine` in `PkgModel.qml`, with tests in `tst_card.qml` and `tst_menu.qml`. → verify by the same checks
   Deps: 2
   Traps: the spinner (`waiting`) keeps running during a rebuild; colours and sizes only from the theme.
   Skills: none
4. `docs/manual/` (`packages.md`, `options.md`, `troubleshooting.md`, `from-a-terminal.md`), `AGENTS.md`, `README.md` if it names the steps, `bin/nixarchy-pkg-keys`: the two setup steps become optional for the panel and stay for terminal use; document `--auto`; 45 seconds becomes "a minute or more". → verify by `nix flake check` and the local link check
   Deps: 3
   Traps: the key sheet has its own test.
   Skills: none
5. In a disposable `nixarchy-desktop` virtual machine: remove the index, open the panel, touch no key, see the index come out fresh; change one line of the stamp, see `state` say stale, open again and see fresh; during a rebuild queue a package and take a screenshot; then with too little memory. → verify by `state` before and after, and the pictures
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

- Step 2: after a rebuild that worked, Options and Selection search again too, also when the index was only stale. The plan left their rows alone to spare the cursor, but those rows carry the old index's warnings while the line that says so disappears (diff review F1). The cursor now stays on its package instead.
- Step 2: a refused or failed automatic rebuild does not search again, and a confirmation stays only while its package and its warning are unchanged (F2).

## Evidence

- 1 red: `tests/adapter.sh, section "reindex --auto", old adapter` → 8 FAIL
- 1: `bash tests/adapter.sh` → all passed
- 2 red: `qml-tests, old model` → the new model tests FAIL
- 2: `nix build .#checks.x86_64-linux.qml-tests` → tst_pkgmodel 167 passed, 0 failed
- 3: `nix build .#checks.x86_64-linux.qml-tests .#checks.x86_64-linux.qml-lint` → tst_card 97 and tst_menu 100 passed, lint exit 0
- 4: `nix flake check` → exit 0
- 5: `state in the virtual machine, before and after` → see O1 to O4
- O1: `panel opened with no index, no key pressed` → missing, then fresh; a search typed meanwhile showed its rows by itself
- O1: `stamp changed, panel opened, no key pressed` → stale, then fresh, by nice -n 19 nixarchy-search --reindex
- O2: `pkg add ripgrep during the rebuild` → ok; the footer kept its keys and said "building the search index…"
- O3: `panel opened with 5 GiB reported` → no builder; package search gave the reason and the key; `r` rebuilt to fresh
- O4: `panel opened again with 7 GiB reported` → no builder after the refusal
- O5: `tests/adapter.sh, device of the builder's temporary file` → same as the index, for both forms
- O5: `ls of the cache and state directories afterwards` → no working directory left

The sample flake in the virtual machine defines no host, so the options read failed there as it should. An options read that succeeds after a rebuild was tested on the model only.

## Review triage

- codex-plan r1: 8 findings
- codex-plan r1 F1 [blocker] `TMPDIR` in the state directory can be another file system than the cache => fixed (plan/2027-01-02-148-index-rebuilds-itself.md)
- codex-plan r1 F2 An apply during a rebuild can use up the only try, or show an old "fresh" => fixed (plan/2027-01-02-148-index-rebuilds-itself.md)
- codex-plan r1 F3 An automatic rebuild can erase an error or an armed second press => fixed (plan/2027-01-02-148-index-rebuilds-itself.md)
- codex-plan r1 F4 Options and Selection can miss the search after the first index => fixed (plan/2027-01-02-148-index-rebuilds-itself.md)
- codex-plan r1 F5 Rebuild and options refresh compete for the options lock => fixed (plan/2027-01-02-148-index-rebuilds-itself.md)
- codex-plan r1 F6 A lock should keep two builders apart => rejected: a terminal search builds without this adapter; the limit and its tests are now exact
- codex-plan r1 F7 The virtual machine check must change the stamp's contents => fixed (plan/2027-01-02-148-index-rebuilds-itself.md)
- codex-plan r1 F8 Step 2 is concurrency, so heavy => rejected: no new lock or shared file; it orders events in one thread, each order has a test, and a mistake costs a cache that can be rebuilt. The owner decides with the approval
- codex-diff r1: 4 findings
- codex-diff r1 F1 [blocker] Rows on screen keep the old index's warnings after a rebuild => fixed (PkgModel.qml)
- codex-diff r1 F2 The search after a rebuild cancels a confirmation that still holds => fixed (PkgModel.qml)
- codex-diff r1 F3 An apply that ends without a result leaves the waiting rebuild undone => fixed (PkgModel.qml)
- codex-diff r1 F4 A rebuild that ends without an answer and exit 0 gives no reason => fixed (PkgModel.qml)
