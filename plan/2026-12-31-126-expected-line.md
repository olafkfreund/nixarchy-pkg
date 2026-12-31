---
status: approved
issue: 126
coders:
  1: claude # independent of the other two issues, with its own check
tiers:
  1: "standard — one comparison inside the lock the writer already holds, with tests first; locking and undo do not change"
reviewers:
  - codex (plan) # default plan reviewer
  - codex (diff) # Claude implements, so another provider reviews
files:
  - bin/nixarchy-pkg
  - tests/adapter.sh
  - docs/manual/from-a-terminal.md
  - AGENTS.md
  - plan/2026-12-31-126-expected-line.md
dependencies: []
---

# Plan: an optional expected line for `opt replace` and `opt remove`

## Why

`opt replace` and `opt remove` find a line by its marker and change whatever is there. A caller that showed the person an older version of that line cannot say so, and a newer edit is lost without a message. nixarchy-microvm compares the line itself just before the call, which leaves a gap that only the writer can close, because it holds the lock.

## Proposed outcome

- **O1.** With `--expect <line>`, `opt replace` and `opt remove` change nothing when the marked line differs from `<line>` or is gone, and say that the line changed.
- **O2.** With a matching line they work as they do without the option.
- **O3.** Without the option nothing changes.
- **O4.** The usage texts of both commands name the option, so a caller can detect it.

## Design

`--expect <line>` or `--expect=<line>`, accepted by `opt replace` and `opt remove` anywhere among their arguments. `opt set` refuses it, because ignoring a protection somebody asked for is worse than an error.

- **What is compared:** the whole physical line, byte for byte, leading spaces included, without its line ending. The line is the first one that ends in `#@opt <path>`: the one `opt replace` rewrites and nixarchy's `nixarchy-opt-remove` deletes. A commented scaffold line counts as a line too.
- **Where:** after `begin_write`, so under the lock, and before `guard`, so a refusal has nothing to undo.
- **The answer:** `{"ok": false, "error": "the line for <path> in <file> changed since it was read. Nothing was changed."}`. If the marked line is gone, the text says that it is no longer there.
- **Exit status stays 0.** The issue asks for a non-zero exit. Every answer of this adapter is one JSON object with exit 0, callers are told to read `ok`, and the tests assert it. One case that differs would break that rule for everybody. A test asserts the status itself.
- `opt remove` with `--expect` takes exactly one path, because one line cannot describe several, and refuses a path that `valid_path` refuses: the remover reads backslashes in a path as escapes, so it could delete another line than the one compared. Without the option both stay as they are.
- `--expect` without a value is an error. An empty value is allowed and never matches.
- The usage line of `opt replace` keeps its beginning, `usage: nixarchy-pkg opt replace <path> <nix-value>`: nixarchy-microvm looks for `usage: nixarchy-pkg opt replace` to detect the command.

Rejected: a checksum of the file, which would refuse after an unrelated edit; comparing only the value, which needs a second reading of the line and misses a comment somebody added.

Risk: a person who edits the file by hand does not take the lock, so an edit in the instant between the comparison and the write can still be lost. The gap shrinks from the caller's round trip to that instant.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 A changed or missing line stops the write | new tests for both commands and both scopes: `ok` false, text, exit 0, file byte for byte the same, no write left open; for both commands, a line that changes while the command waits for the lock is refused and the newer line stays | pre-merge |
| O2 A matching line goes through | new tests, with a line that holds quotes, a backslash and `$`; and a scaffold line | pre-merge |
| O3 Without the option as before | the existing tests, unchanged | pre-merge |
| O4 Usage names the option | new tests for `opt replace` and `opt remove` without arguments | pre-merge |

## Steps

1. `tests/adapter.sh` ("opt replace" section and a new one for `opt remove`): write the tests, see them fail. The waiting test holds the shared lock with the suite's lock-holder fixture and uses its remover stub, so it runs in CI too. A path with a backslash is refused with `--expect` and both candidate lines stay. Then `bin/nixarchy-pkg` (`cmd_opt`, `cmd_opt_replace`, the header comment): parse the option once, and one helper that reads the first marked line and refuses. Read the marker the way `has_opt` does, as a string through the environment and never as a pattern. `docs/manual/from-a-terminal.md` and `AGENTS.md`: the option in the command tables, one example in the manual, and one row in the "When it refuses" table. → verify by the new section, then `bash tests/adapter.sh` in parallel parts, `shellcheck`
   Deps: none
   Traps: build JSON with `jq`; `die` never inside `$(...)`; under `pipefail` a reader that finds nothing must not end the script; tests that need `nixarchy-opt-remove` use the existing `wcheck`, since CI has no nixarchy writers; `opt remove` may take several paths today and must keep doing so without the option.
   Skills: none

## Post-merge

None here. nixarchy-microvm can use the option once nixarchy pins this version.

## Tests

`bash tests/adapter.sh` has one known failure on this machine ("fixture's home_decide block equals the installed apply's"); everything else passes. `nix flake check` passes.

## Rollback

Revert the merge commit.

## Deviations

- All new tests are in one section after the user-scope fixtures, which they need, instead of in the "opt replace" section.
- The section has its own remover stub, because the suite's stub knows only `--home`.
- The suite ran in one piece, not in parallel parts.

## Evidence

- 1 red: `bash tests/adapter.sh` with the old adapter and the new tests → 33 of the new tests fail
- 1: `NIXARCHY_PKG_TEST_OFFLINE=1 bash tests/adapter.sh` → only the two fixture comparisons with this machine's installed nixarchy fail, and they fail the same way with the old adapter
- 1: `nix build .#checks.x86_64-linux.{shellcheck,adapter}` → both pass
- O1: section "opt --expect (#126)" → changed, empty and missing line refused in both scopes, exit 0, file unchanged; a line changed during the wait for the lock is refused by both commands
- O1: the suite against a copy with the comparison before the lock → the four waiting tests fail
- O2: the same section → a line with a quote, a backslash and `$`, and a scaffold line, go through; nixarchy's real remover deletes the compared line
- O3: the existing sections, unchanged → pass
- O4: the same section → both usage texts name `--expect <line>`

## Review triage

- codex-plan r1: 3 findings
- codex-plan r1 F1 [blocker] with a backslash in the path, the guard and the remover can pick different lines => fixed (plan/2026-12-31-126-expected-line.md)
- codex-plan r1 F2 [blocker] the tests would pass with the comparison outside the lock => fixed (plan/2026-12-31-126-expected-line.md)
- codex-plan r1 F3 the exit status needs a decision and a test => fixed (plan/2026-12-31-126-expected-line.md)
- codex-diff r1: 3 findings
- codex-diff r1 F1 a NUL byte added to the line is dropped before the comparison => fixed (bin/nixarchy-pkg)
- codex-diff r1 F2 guarded replace gives another message when the whole file is gone => fixed (bin/nixarchy-pkg)
- codex-diff r1 F3 the lock test could pass with the comparison outside the lock on a slow machine => fixed (tests/adapter.sh)
