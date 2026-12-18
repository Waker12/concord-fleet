# Session R7: Run balance

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 1.7, 3 and 4.4 only (rg first).
Implement milestone R7: numbers only (data/*.json and the run constants). Run a headless AI-vs-AI batch and record battle length per node type, win rate per opening, damage per credit per hull and per specialization. Flag any unit or specialization >25% above its tier's cost-efficiency. Record the results in DEVELOPMENT_HISTORY.md.
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
