# Session R3: Run map + run state

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 2.1-2.3 and 5 (R3) only (rg first).
Implement milestone R3: scripts/run/run_state.gd (RunState), scripts/run/run_map.gd (7x5 seeded map, 5 non-crossing paths, all placement rules), scripts/ui/run_map_view.gd (left to right, legend shows the rules), Run entry in menus.gd, run flow in main.gd (battle nodes can be plain skirmishes for now). Import first for new class_name scripts. Add tests/run_map_test (rules over 500 seeds, determinism).
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
