---
status: approved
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
- **O2.** A search finds the same matches, best match and shortest name first, as today. Rows that tie on both may change order, and so which of them make the limit.
- **O3.** `search` and `state` each look up the options cache once.

## Design

Measured on this machine under load, with an isolated config, a synthetic index and a synthetic options cache. Each figure is the middle of ten runs, rounded:

| Command | Today | Step 1 | Steps 1 and 2 |
|---|---|---|---|
| `search firefox` | 0.99 s | 0.50 s | 0.42 s |
| `search name1` (many hits) | 1.37 s | 0.63 s | 0.55 s |
| `state` | 0.35 s | 0.35 s | 0.27 s |

- **Step 1:** run only the search's `awk` and `sort` with `LC_ALL=C`. They then compare bytes instead of using the user's language rules.
- **Step 2:** `options_resolve` returns at once when it already ran in this process. `reindex` refreshes the cache through a separate process, so no command reads it, changes it and reads it again.
- **If a refresh runs at the same moment**, the answer describes the cache found at the first lookup. That is what the comment above `options_resolve` already asks for: one answer never mixes two. A second refresh can still delete that cache during a read, as it can today; this plan does not change that.

What changes for the user:
- Ties are ordered by byte value, so capitals come before small letters. With more tied rows than the limit, a few different ones can show.
- Only the letters A to Z ignore case. An accented letter matches only as typed, and counts as two when names are ordered by length. Package names are ASCII; an option name from your own flake might not be.

Rejected:
- **Sorting without the final tie-break** (in the roadmap as "sort rank and row number"): no measurable gain, and it changed which rows made the first 50.
- **A time limit in the test suite** (in the roadmap): a limit loose enough for a busy machine would also pass today's code. The tests check the cause instead: the locale each tool gets, and the number of lookups.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Search takes half the time | after both steps, ten alternating runs of the adapter at the approval commit and the new one, middle values compared; the evidence gives the index recipe, locale and queries | pre-merge |
| O2 Same matches | without a limit, the old and new sets of rows are equal and their match and length order is equal, for `firefox`, `name1`, `lib python`, `git` and `a`; tests for the tie order at the limit and for an accented word, as typed and in the other case | pre-merge |
| O3 One lookup | tests/adapter.sh counts the cache lookups of `search` and `state`: 3 to 1 with user scope available, 2 to 1 without a cache | pre-merge |

## Steps

Write each test first and see it fail.

1. `bin/nixarchy-pkg:691,711` `cmd_search`: set `LC_ALL=C` on the `awk` and the `sort` → verify by `bash tests/adapter.sh` (search section) with recording stand-ins for both tools, then the O1 and O2 comparisons
   Deps: none
   Traps: set it on those two commands only; `jq` and the messages keep the user's locale. The stand-ins must call the real tools, and record only the search's own calls. Unset `LC_ALL` first, or a machine that already uses `C` passes without the fix.
   Skills: none
2. `bin/nixarchy-pkg:2394` `options_resolve`: return at once when this process already resolved it → verify by `bash tests/adapter.sh` (options section), counting lookups
   Deps: none
   Traps: a `$(...)` call cannot pass its result back, so only a lookup in the main process is remembered. Set the flag before the early returns, or a missing cache is looked up again each time. Do not trust a flag inherited from the environment: set it empty at the top, and test that. Count the `readlink` of the options link, with the Home Manager fixture from the user scope section; with user scope unavailable, today's code already looks up less often. `opt describe`, `opt set` and `opt replace` still look up more than once; that is outside this plan.
   Skills: none

## Tests

- `nix flake check` and `nix build .#default` pass.
- `bash tests/adapter.sh` on this machine loses no passing check; only the known `home_decide` drift fails.

## Rollback

Revert the PR. No file format or stored state changes.

## Deviations

None yet.

## Evidence

- 1 red: `bash tests/adapter.sh` → FAIL search compares bytes; FAIL capitals come first among ties; FAIL and not in the other case
- 1: `bash tests/adapter.sh` → all three pass
- 2 red: `bash tests/adapter.sh` → FAIL for all four lookup counts; the fifth was added after review
- 2: `bash tests/adapter.sh` → all five pass
- O1: ten alternating runs, old (approval commit) and new, on the index the plan's table used → `firefox` 1.00 s to 0.42 s, `name1` 1.37 s to 0.55 s
- O1, denser index: five alternating runs where about 30,000 rows match → 0.92 s to 0.48 s and 0.93 s to 0.48 s, which is just over half
- O2: `search --limit 200000` with old and new on the denser index → equal rows and equal match and length order for all five queries, 9,164 to 126,279 rows each. On the plan's index three of the five queries match nothing, so it could not prove this
- O3: `bash tests/adapter.sh` → 1 lookup for `search`, `state` and a missing cache; `state` 0.35 s to 0.28 s
- All: `bash tests/adapter.sh` on this machine in six parallel parts → 1056 pass, none lost, only the known home_decide drift fails
- All: `nix flake check`, `omarchy plugin validate` → exit 0

How it was measured: LANG=en_GB.UTF-8, LC_ALL unset, load about 20. Both indexes have 114,166 package and 22,834 option rows. The options cache holds the same number of option rows with `system` as sixth field, in `rows.tsv`; its `meta.json` names this flake, host and user, with Home Manager on and a stamp that does not match.

The index the plan's table used comes from this command, which reproduces it byte for byte (`firefox` matches nothing, `name1` matches 48,111 rows):

```bash
awk 'BEGIN { for (i = 0; i < 137000; i++) printf "%s\tpkgset%d.name%d\tA program that does thing number %d for people\t\tNIXPKGS pkg%d\\nversion:  1.%d\\nlonger text about this package to fill the row\t1.%d\n", (i % 6 ? "pkg" : "opt"), i % 400, i, i, i, i % 90, i % 90 }' >index.tsv
```

The denser one builds names from one to four of 31 words, among them firefox, git, lib and python, and six-word descriptions, with random seed 123.

## Review triage

- codex-plan r1: 5 findings
- codex-plan r1 F1 [blocker] byte order changes which tied rows survive the limit => fixed (plan/2026-12-30-123-faster-search.md)
- codex-plan r1 F2 byte length changes the order of accented names, and the accent test passes today => fixed (plan/2026-12-30-123-faster-search.md)
- codex-plan r1 F3 "one command" promises more than the change delivers => fixed (plan/2026-12-30-123-faster-search.md)
- codex-plan r1 F4 the lookup count can pass on today's code => fixed (plan/2026-12-30-123-faster-search.md)
- codex-plan r1 F5 a refresh during a command is not covered => fixed (plan/2026-12-30-123-faster-search.md)
- codex-diff r1: 2 findings
- codex-diff r1 F1 the recipe of the first benchmark index is missing => fixed (plan/2026-12-30-123-faster-search.md)
- codex-diff r1 F2 the missing-cache lookup is tested for state only => fixed (tests/adapter.sh)
