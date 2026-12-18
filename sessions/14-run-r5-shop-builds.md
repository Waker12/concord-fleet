# Session R5: Shop, roster, specializations, doctrines

Start a **new** Claude Code session and paste the prompt below. Design: `docs/RUN_DESIGN.md`.

## Prompt

```
Load the token-saver and space-tow-rts skills. Read docs/RUN_DESIGN.md sections 3 and 5 (R5) only (rg first).
Implement milestone R5: Drydock shop with prices, rising reroll cost and lock; roster cap 6 limiting the build sheet; per-hull specializations (data/run_specs.json) that refit the sprite through the existing refit pipeline; doctrines incl. mining ones and combined doctrines; post-battle 1-of-3 reward. Files: scripts/run/shop.gd, doctrines.gd, ui/drydock_view.gd, hud.gd, art/painter.gd. Run test refit, test bestiary and a new run_shop_test.
Keep CLAUDE.md design decisions. One PR; add a DEVELOPMENT_HISTORY.md entry.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Sprites: Claude writes ChatGPT prompts and never draws them.
