# Session R2: Enemy AI opening

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 1.6-1.7 and 5 (R2) only (rg first).
Implement milestone R2: base_ai.gd spends credits through a shared sim.gd spend function and picks Greed / Standard / Raid / Punish openings by difficulty with the seeded RNG, plus intel lines. Add headless AI-vs-AI cases to mining_test: battle length 5-8 min, every opening wins sometimes. Run test combat + mining_test only.
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
