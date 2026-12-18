# Session R1: Concordia-only start + mining economy

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 1.1-1.5 and 5 (R1) only (rg first).
Implement milestone R1 behind cfg.opening = "concordia": Concordia-only start (300 credits, 2/s trickle), Prospectors bought from the Concordia with cost 50+25n and cap 4 (+2 per Mining Dock), FIELDS_RUN (home fields inside the 360 field, rich flank/core fields), _update_miners as a travel/mine/return/flee state machine with saturation, depletion, no free respawn, 25-credit kill bounty, raider targeting preference, OT_ROUND 15 in run battles. Files: sim.gd, entities.gd, db.gd, data/game.json, fleet/targeting.gd, hud.gd. Add tests/mining_test; run test combat + mining_test only.
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
