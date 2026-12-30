---
status: draft
issue: 123
tiers:
  1: "standard — two small edits on the search path, with regression tests"
  2: "standard — remembers a lookup inside one command, with a regression test"
reviewers:
  - codex (plan) # agent-team default plan reviewer
  - codex (diff) # Claude implements every step, so another provider reviews
files:
  - bin/nixarchy-pkg
  - tests/adapter.sh
  - plan/2026-12-30-123-faster-search.md
dependencies: []
---

# Plan: make search faster

Item 3 of the approved roadmap. The branch starts from `chore/120-lint-and-ci` (PR #122), because both change `tests/adapter.sh`. Merge #122 first.

## Why

Search runs while you type, so a second per answer is felt on every pause.

## Proposed outcome

- **O1.** A search on a 137,000-row index takes at most half the time it takes today, on the same machine.
- **O2.** The same search gives the same rows. Only rows that tie on match and name length may change order.
- **O3.** One command looks up the options cache once, so `state` and search both lose that repeated work.

## Design

Measured on this machine under load, with an isolated config, a synthetic index and a synthetic options cache. Each figure is the middle of ten runs, rounded:

| Command | Today | Step 1 | Steps 1 and 2 |
|---|---|---|---|
| `search firefox` | 0.99 s | 0.50 s | 0.42 s |
| `search name1` (many hits) | 1.37 s | 0.63 s | 0.55 s |
| `state` | 0.35 s | 0.35 s | 0.27 s |

- **Step 1:** run only the search's `awk` and `sort` with `LC_ALL=C`. They then compare bytes instead of using the user's language rules.
- **Step 2:** `options_resolve` returns at once when it already ran in this process. No command changes the options cache and then reads it again in the same process: `reindex` refreshes through a separate process.

What changes for the user: only the letters A to Z ignore case in a search. An accented letter matches only as typed. Nixpkgs names are ASCII, so this affects descriptions only.

Rejected:
- **Sorting without the final tie-break** (in the roadmap as "sort rank and row number"): no measurable gain, and it changed which rows made the first 50.
- **A time limit in the test suite** (in the roadmap): a limit loose enough for a busy machine would also pass today's code. The tests check the cause instead: the locale each tool gets, and the number of lookups.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Search takes half the time | ten alternating runs of the old and new adapter on the 137,000-row index, middle values compared | pre-merge |
| O2 Same rows | old and new row lists compared for `firefox`, `name1`, `lib python`, `git` and `a`, and a test for an accented word typed exactly | pre-merge |
| O3 One lookup | tests/adapter.sh, a count of lookups for `search` and `state` | pre-merge |

## Steps

Write each test first and see it fail.

1. `bin/nixarchy-pkg:691,711` `cmd_search`: set `LC_ALL=C` on the `awk` and the `sort` → verify by `bash tests/adapter.sh` (search section) with recording stand-ins for both tools, then the O1 and O2 comparisons
   Deps: none
   Traps: set it on those two commands only; `jq` and the messages keep the user's locale. The stand-ins must call the real tools, and record only the search's own calls.
   Skills: none
2. `bin/nixarchy-pkg:2394` `options_resolve`: return at once when this process already resolved it → verify by `bash tests/adapter.sh` (options section), counting lookups
   Deps: none
   Traps: a `$(...)` call cannot pass its result back, so only a lookup in the main process is remembered. Set the flag before the early returns, or a missing cache is looked up again each time. Do not trust a flag inherited from the environment.
   Skills: none

## Tests

- `nix flake check` and `nix build .#default` pass.
- `bash tests/adapter.sh` on this machine loses no passing check; only the known `home_decide` drift fails.

## Rollback

Revert the PR. No file format or stored state changes.

## Deviations

None yet.

## Evidence

None yet.

## Review triage

None yet.
