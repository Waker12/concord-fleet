# Concord Fleet — Session Plan (2026-12-18)

## Objectives
Ship a finished, stable Concord Fleet **skirmish** on **Web, Android and Windows**:
1. Matches always reach a decisive end (no stalls), with a fair comeback curve.
2. AI that reads well: formations, wings, siege, hold doctrine, dramatic warp-ins.
3. Verified on real devices (touch feel, audio mix, phone performance).
4. Low-cost development: one milestone per session, one PR each.

The solar campaign is archived (`archive/campaign/`, see `archive/README.md`); it is not on the plan.

## Where we stand
- The game is skirmish only. `godot/` no longer carries campaign code: the sim's sandbox mode is
  `Sim.scenario` (tests only), salvage / loot / tutorial / director leftovers are gone (18 Dec 2026).
- CI runs the QA suites (combat, movement, shipmove, formation, deployment, bestiary, audio), the Web export,
  the benchmark and GitHub Pages publishing.

## Known issues (open)
See the table in `HANDOVER.md`. The main ones: the skirmish never shows comms lines, banners or camera
glances (signals unconnected); matches vs an idle player can stall; hold-doctrine flicker; broken
`export_data.js`; Android emulator in CI; no music; no real-device verification.

## Session plan (in order) — each prompt also has its own file in `sessions/`

### 1. Skirmish feedback wiring
> Connect the sim's comms / announce / slowmo / cinematic signals in the skirmish `main.gd`, tuned so they
> don't spam. See `sessions/01-skirmish-feedback.md`.

### 2. Music
> Add a Music bus with menu, battle and capital-arrival tracks plus crossfades. I'll supply tracks or approve sources.

### 3. Device verification (you)
Play on your phone and PC; note touch feel, audio levels, FPS and bugs. Then a session to fix the list.

### 4. Release pass
> Full QA, bench, Web, Android and Windows exports; update DEVELOPMENT_HISTORY.md and HANDOVER.md; tag a release.

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Use a cheaper model for 1 and 4.
- Sprites: Claude writes ChatGPT prompts and never draws them.
