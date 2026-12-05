# Concord Fleet

A landscape 2D space RTS campaign for phone and PC, built in **Godot 4.7.2** (typed GDScript). You captain one
ship, build a private fleet, escort Concordia construction ships to claim sectors, and fight through a starmap of
clashes, sieges, war zones, pirates and Old Ones. Ship-to-ship combat is inspired by Battlevoid: Harbinger.

**Play in a browser:** https://waker12.github.io/concord-fleet/ (landscape; tap to start the audio)

## Where to start (people and AI assistants)

1. **`DEVELOPMENT_HISTORY.md`**: full project history, major milestones, architecture evolution and current design direction. Read this first.
2. **`HANDOVER.md`**: current implementation state, gotchas and dated changelog.
3. **`CLAUDE.md`**: project rules and design decisions not to regress.
4. **`godot/README.md`**: Godot project layout, controls and tests.

All coding and QA agents must read `DEVELOPMENT_HISTORY.md` before starting. Update it in the same PR whenever meaningful project history changes; see `AGENTS.md` and `.github/AGENT_WORKFLOW.md`.

## Contributing and parallel development

See [the agent workflow](.github/AGENT_WORKFLOW.md) and [task template](.github/AGENT_TASK_TEMPLATE.md) before splitting work across coding agents. ChatGPT's role and current priorities are in [docs/CHATGPT_JOB_DESCRIPTION.md](docs/CHATGPT_JOB_DESCRIPTION.md). Keep tasks on separate branches/worktrees with explicit file ownership.

## Run and test

- Open `godot/` in Godot 4.7.2 and press Play, or run `godot --path godot`.
- Use the local developer toolkit (Godot 4.7.2 required):
  - `./godot/dev.sh check` — import resources and catch GDScript parse errors.
  - `./godot/dev.sh test combat` — run only combat regression.
  - `./godot/dev.sh test campaign` — run campaign progression tests.
  - `./godot/dev.sh test strategic` — run live campaign and strategic-war tests.
  - `./godot/dev.sh test prologue` — run the complete prologue flow test.
  - `./godot/dev.sh test bestiary` — run Bestiary UI and roster smoke tests.
  - `./godot/dev.sh test audio` — audio voice limits, priority stealing, coalescing and impact cooldown regression.
  - `./godot/dev.sh test all` — checks plus all seven QA suites.
  - `./godot/dev.sh qa` — same complete QA suite, with concise failure diagnostics.
  - `./godot/dev.sh bench` — headless 6/16/24-ship-per-side simulation benchmark; measures simulation CPU time only.
  - `./godot/dev.sh bench-render` — visible rendered stress test at 12/32/48 ships with real ship artwork and impact VFX; records frame-time percentiles, draw calls, render objects and available texture/video memory monitors to JSON. For the exported Web build, append `?renderbench=1` to the game URL; tap the Download JSON Report button when the run completes to save the report. Run on the target phone/browser for representative results; do not use headless mode for device-performance conclusions.
  - `./godot/dev.sh build web` — export the Web preset to `godot/build/web/`.
- Set `GODOT_BIN=/path/to/godot` if the executable is not on PATH. Set `QA_LOG_DIR=/path/to/logs` to change where timestamped test logs are written.
- The original individual test scenes remain runnable directly with Godot. A parse error in a test may otherwise be difficult to spot in long headless logs; the toolkit highlights script errors, assertions and the final log tail.
- Ship / station / stat data lives in the HTML prototype (`art/ships.js`, `art/game.js`). After editing it run `node godot/tools/export_data.js` to regenerate `godot/data/*.json`.

## Adding your own assets (sprites, SFX, VFX)

- **Sound effects:** `godot/assets/sfx/<name>_<n>.wav`. Every sound has variations `_0`, `_1`, `_2`, ... that are
  picked at random; names and mix levels are in `MIX` in `godot/scripts/core/audio.gd`. Replace a file with your own
  WAV of the same name to reskin a sound, or add a new name to `MIX`. `godot/tools/gen_sfx.py` regenerates the
  synthesized defaults, so re-running it overwrites your files.
- **Ship and station sprites:** hulls are not image files; they are polygon data in `art/ships.js`, baked into
  textures at startup by `godot/scripts/art/art.gd` + `painter.gd` (lighting, plating, team colors). To use painted
  sprites instead, give a ship a texture in `Art` (keys look like `ship:<id>:<team>`; see `Art.draw` / `Art.icon`)
  and keep the nose pointing up (-y) at the same size as the polygon hull.
- **VFX:** drawn in code in `godot/scripts/game/fx.gd` (bolts, beams, missiles, explosions, warp-ins). Weapon colors
  are fixed by damage type (`DB.WC` in `godot/scripts/core/db.gd`).
- **Comms portraits:** generated faces in `godot/scripts/ui/portrait.gd`; drop
  `user://portraits/<speaker_name>.png` to override one.

## Web build

Export the "Web" preset to `godot/build/web/` (git-ignored). The GitHub Pages site serves that build from the
`gh-pages` branch. `godot/tools/pack_web.py` makes the compressed single-page version used for claude.ai hosting.
