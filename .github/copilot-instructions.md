# Copilot instructions for Concord Fleet

## Read before editing
1. Read `README.md`, `HANDOVER.md`, `CLAUDE.md`, `AGENTS.md`, and `.github/AGENT_WORKFLOW.md`.
2. Read the relevant Godot project documentation and existing tests before changing a system.
3. Treat the user's explicit design decisions in `CLAUDE.md` and current implementation in `HANDOVER.md` as constraints, not suggestions.

## Project facts
- Game: Concord Fleet, a landscape 2D space tug-of-war RTS (skirmish vs the AI) for mobile and PC. The old campaign is archived in `archive/campaign/`; do not re-add it to `godot/`.
- Engine: Godot 4.7.2; use typed GDScript and the existing project conventions.
- Main Godot project: `godot/`.
- The original HTML prototype under `art/` remains the source of truth for ship/game data where documented. Regenerate derived data with `node godot/tools/export_data.js`; do not hand-edit generated JSON.
- The browser build is exported with the Godot `Web` preset.
- The game must remain landscape-first and usable on phone and desktop.

## Non-negotiable gameplay invariants
- Do not change the ship roster, internal IDs, hull classes/tiers, faction assignments, weapon loadouts, or recruitment rules unless the task explicitly authorizes it.
- Keep the skirmish loop: 20 s rounds where every dock launches together, a planning card before each launch, one global stance, research refits, Warp Relay reinforcements, and the win condition (enemy flagship and every enemy structure destroyed).
- Preserve the user's established combat style: firm hulls (no knockback/squish), readable restrained effects, slower deliberate projectiles, orange kinetic rounds/tracers, meaningful weapon charge-ups, and distinct experimental specials.
- Siege ships specialize in attacking buildings and remain vulnerable to ships.
- Capitals remain rare and consequential. Do not add warning banners or persistent full-health bars.
- Do not replace existing systems with mock data, placeholder UI, or a parallel implementation when an established system already exists.

## Engineering rules
- Follow `.github/AGENT_WORKFLOW.md` for file ownership, separate branches/worktrees, and handoff.
- Never push directly to `main` or the integration branch. Make a focused branch and PR.
- Keep changes scoped to the assigned task. Do not perform unrelated refactors or mass-format files.
- Inspect call sites and data contracts before changing shared APIs, resources, save formats, or signals.
- Prefer deterministic, seeded tests for simulation logic (`Sim.new(diff, captain, {...})` builds a scenario sandbox).
- Add a regression test for every bug fix when practical. Never weaken a test or threshold merely to make CI green.
- Avoid per-frame allocations, repeated scene-tree searches, unbounded node creation, and expensive work in hot update loops. Reuse existing pooling/batching patterns.
- For mobile/WebGL work, consider fill rate, draw calls, texture memory, shader cost, touch target size, viewport scaling, and browser lifecycle/context loss.
- Do not claim visual, touch, audio, or device-performance validation from headless tests. Clearly identify which checks were automated and which require a real device.

## Required validation
Use the repository's scripts and the exact Godot version used by CI:
- `./godot/dev.sh check`
- The narrowest relevant test, e.g. `./godot/dev.sh test combat`, `deployment`, `formation`, `movement`, `shipmove`, `bestiary` or `audio`
- `./godot/dev.sh qa` before handoff when feasible
- `./godot/dev.sh build web` for Web/export changes
- `./godot/dev.sh bench` for simulation performance changes
- `./godot/dev.sh bench-render` for rendered performance changes; actual phone/browser measurements are still required for device conclusions

If local Godot 4.7.2 or required export templates are unavailable, say so and rely on CI only after the workflow has completed on your exact commit.

## PR handoff format
Include:
1. Objective and implementation summary.
2. Branch and commit SHA.
3. Exact changed-file list.
4. Tests/commands run and actual outcomes.
5. Any changed interfaces, resources, data formats, or balance values.
6. Known limitations and manual visual/device checks still required.

A task is not complete merely because code was written. It is complete when the acceptance criteria are met and the stated verification has actually passed.
