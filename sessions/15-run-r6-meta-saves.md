# Session R6: Meta progression + saves

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 4 and 5 (R6) only (rg first).
Implement milestone R6: run_ and meta save slots in save_manager.gd (own format version, exact RNG), autosave on the run map, Suspend Run, Command Archive unlocks (options, either/or perks, free respec), Alert Levels 1-10 with first-clear bounties. Files: core/save_manager.gd, scripts/run/meta.gd, ui/menus.gd. Run test campaign and a new run_save_test.
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
