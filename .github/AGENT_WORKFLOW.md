# Concord Fleet agent development workflow

This repository is developed by one integration owner coordinating focused coding and QA agents. Parallel work is encouraged only when file ownership and interfaces are clear.

## Required project context

Before planning or editing, every agent must read `DEVELOPMENT_HISTORY.md`, `HANDOVER.md`, `CLAUDE.md` and `README.md` (in that order), plus this workflow and the task template. The development history is the shared record of how the project reached its current architecture and why major decisions were made. Use it to avoid reintroducing superseded designs or duplicating existing systems.

When a task changes a player-visible system, architecture, platform support, important bug status or agreed design direction, update `DEVELOPMENT_HISTORY.md` in the same PR. Include a dated entry, the implementation status (shipped, partial, pending, or deferred), relevant PR/commit, and actual tests/device checks. Keep proposed work clearly separate from completed work. Also update `HANDOVER.md` with the current operational state. Small refactors or routine test-only changes need not create history entries unless they change a lasting project fact.

## Branch and worktree rules

1. Treat the current integration branch as the base. While PR #13 is open, that is `feature/strategic-war-flow`; after it merges, use `main`.
2. Give every independent task its own branch and worktree: `agent/<area>/<short-task>`.
3. Never have two agents edit the same working tree or the same file at the same time.
4. Open a focused PR back to the integration branch. Do not push directly to the integration branch or merge your own PR.
5. Rebase/update against the latest integration head before handoff. If the base moved, resolve conflicts in your own branch, not by overwriting the integration branch.
6. Do not start parallel work on dependent tasks until the upstream interface or data contract is agreed.

## File ownership lanes

| Lane | Primary ownership | Avoid editing without coordination |
|---|---|---|
| Combat and simulation | `godot/scripts/game/**`, combat-specific tests | Campaign bridge, shared DB, `main.gd` |
| Strategic campaign | `godot/scripts/campaign/**`, campaign/prologue tests | Combat simulation internals, shared DB, `main.gd` |
| UI and presentation | `godot/scripts/ui/**`, UI smoke tests | Simulation state, campaign rules, `main.gd` |
| Art and content data | `art/**`, generated `godot/data/**`, asset tools | Generated data must be regenerated from its source; never hand-edit generated JSON |
| Performance and QA | `godot/tests/**`, `godot/tools/**`, benchmark fixtures | Production gameplay files except for a separately approved fix |
| Integration owner | `godot/scripts/main.gd`, shared interfaces, `godot/scripts/core/db.gd`, project settings, CI workflows | Owns cross-lane changes and resolves integration conflicts |

A lane is an ownership default, not permission to change another lane. If a task needs a shared file, request that change from the integration owner or reserve the file before work begins.

## Task contract

Every task must state:

- **Objective:** the player-visible or technical outcome.
- **Scope:** files and systems the agent may change.
- **Protected invariants:** behaviour, balance, roster, APIs and content that must not regress.
- **Acceptance criteria:** observable conditions that define completion.
- **Verification:** exact automated tests and any required device/visual checks.

Keep the diff narrow. Avoid drive-by refactors, unrelated formatting, and speculative cleanup.

## Handoff requirements

A completed task is not ready for integration until the agent supplies:

1. Branch and commit SHA.
2. Exact changed-file list.
3. Summary of implementation and any changed interfaces/data formats.
4. Tests run, with actual pass/fail results.
5. Known limitations and anything that still requires manual visual/device testing.

The integration owner reviews the diff, checks for overlap with other lanes, runs targeted QA first, then runs the full five-suite QA and Web export before accepting the combined work.

## QA and merge policy

- Use Godot 4.7.2, matching CI.
- Run `./godot/dev.sh check` before targeted tests.
- Run the smallest relevant suite first, then `./godot/dev.sh qa` before integration is considered complete.
- A headless pass does not prove visual correctness, touch usability, audio quality, or real-device performance. Mark those separately.
- Every bug fix should add or update a regression test when practical.
- Never relax a test threshold just to obtain green CI. If a threshold is changed, document why the old assertion was invalid and what meaningful regression bound remains.
- Do not claim a test passed unless its exact run completed successfully on the reported commit.
- Keep generated build output, QA logs and local caches out of commits.

## Parallel execution checklist

Before launching parallel tasks:
- [ ] Tasks touch disjoint files or have explicitly reserved shared interfaces.
- [ ] Each agent has a separate branch/worktree.
- [ ] Dependencies and acceptance criteria are written down.
- [ ] Integration owner is identified.
- [ ] All agents know not to merge or push directly to the integration branch.

After agents finish:
- [ ] Review each diff independently.
- [ ] Integrate one lane at a time.
- [ ] Resolve shared-interface changes centrally.
- [ ] Run targeted tests after each integration.
- [ ] Run full QA and Web export on the combined head.
