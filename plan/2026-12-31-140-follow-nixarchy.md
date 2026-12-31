---
status: approved
issue: 140
tiers:
  1: "standard — one validation rule and two copied fixtures, with tests"
reviewers:
  - codex (plan) # default plan reviewer
  - codex (diff) # Claude implements, so another provider reviews
files:
  - bin/nixarchy-pkg
  - tests/adapter.sh
  - tests/fixtures/apply-1820.sh
  - tests/fixtures/templates/apps-template.nix
  - plan/2026-12-31-140-follow-nixarchy.md
dependencies: []
---

# Plan: follow nixarchy's templates and user names

## Why

Two fixtures are copies of nixarchy files, and nixarchy d03c703 has newer ones. One difference is more than a fixture: `nixarchy-apply` accepts every user name NixOS accepts since ac643655 (nixarchy#2220), such as `Olaf` or `jan.k`, while the adapter still refuses them in `options refresh` and `check` with "invalid user name".

## Proposed outcome

- **O1.** The adapter accepts exactly the user names `nixarchy-apply` accepts since ac643655.
- **O2.** On a machine with nixarchy d03c703, `bash tests/adapter.sh` has no failure.

## Design

`USER_RE` in `bin/nixarchy-pkg` becomes a function `valid_user` with nixarchy's own rule and its `LC_ALL=C`, used at both places. The rule allows only letters, digits, `_`, `.` and `-`, so a name still cannot carry anything into the Nix text it is written to. A trailing `$` is refused now, as nixarchy does. On a machine with an older nixarchy, whose apply still takes such a name, that person loses `options refresh` and `check` until nixarchy is updated; NixOS desktops do not have such login names, so no second rule is kept for them.

`apps-template.nix` and the `home_decide` block in `apply-1820.sh` are copied again from the installed nixarchy; the comment in the latter names the commit.

Rejected: dropping the comparison with the installed nixarchy. It found this.

Risk: a machine with an older nixarchy sees the two comparisons fail, as this one did in the other direction. Only developers run them.

## Done when

| Outcome | Proven by | When |
|---|---|---|
| O1 Same user names | new tests: `Olaf`, `jan.k`, `_x`, `9lives` accepted; empty, `a b`, `a"b`, `-x`, `ø`, `x$` refused; `check` renders `home-manager.users."jan.k"` as one quoted name, and an owner `.Jan` who is not the caller | pre-merge |
| O2 No failure | `bash tests/adapter.sh` on this machine | pre-merge |

## Steps

1. `tests/adapter.sh`: tests for the rule through `options refresh` with a fake `id`, seen failing first; the two tests that expect `svc$` to work become a refusal, and their coverage of a quoted name moves to `jan.k`; then `bin/nixarchy-pkg` (line 79 and both uses) and the two fixtures. → verify by `NIXARCHY_PKG_TEST_OFFLINE=1 bash tests/adapter.sh` and `nix build .#checks.x86_64-linux.shellcheck .#checks.x86_64-linux.adapter`
   Deps: none
   Traps: copy the fixture blocks from the installed files, do not type them; `/etc/nixarchy` is absent in CI.
   Skills: none

## Post-merge

None.

## Tests

As in step 1.

## Rollback

Revert the merge commit.

## Deviations

None.

## Evidence

- 1 red: `bash tests/adapter.sh` with the old rule and the new tests → 11 fail: four accepted names, `ø` and `x$`, the quoted name and the owner `.Jan`
- 1: `nix build .#checks.x86_64-linux.{shellcheck,adapter}` → both pass
- O1: the same tests with the new rule → pass
- O2: `bash tests/adapter.sh` on this machine, online → all passed

## Review triage

- codex-plan r1: 2 findings
- codex-plan r1 F1 [blocker] two existing tests require the opposite for `svc$` => fixed (plan/2026-12-31-140-follow-nixarchy.md)
- codex-plan r1 F2 the consequence for an older nixarchy is not stated => fixed (plan/2026-12-31-140-follow-nixarchy.md)
- codex-diff r1: 2 findings
- codex-diff r1 F1 O2 was recorded from an offline run => fixed (plan/2026-12-31-140-follow-nixarchy.md)
- codex-diff r1 F2 the fake id calls itself for any other argument => fixed (tests/adapter.sh)
