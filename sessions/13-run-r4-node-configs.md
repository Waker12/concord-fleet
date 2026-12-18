# Session R4: Battle-node configs

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 2.2, 2.4 and 5 (R4) only (rg first).
Implement milestone R4: scripts/run/run_nodes.gd turns a node into a sim cfg (Elite capital warp-in ~2:30, Boss Gantry + experimental ~3:00, modifiers Rich Belt, Depleted, Nebula, Ion Squall, Pirate Claim, Wreck Field via sim.gd/director.gd) and main.gd writes the result (salvage, Concordia hp) back to RunState. Run test combat, test strategic and run_map_test.
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
