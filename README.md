# Concord Fleet

A landscape 2D space RTS campaign for phone and PC, built in **Godot 4.7.2** (typed GDScript). You captain one
ship, build a private fleet, escort Concordia construction ships to claim sectors, and fight through a starmap of
clashes, sieges, war zones, pirates and Old Ones. Ship-to-ship combat is inspired by Battlevoid: Harbinger.

**Play in a browser:** https://waker12.github.io/concord-fleet/ (landscape; tap to start the audio)

## Where to start (people and AI assistants)

1. **`HANDOVER.md`**: current state, every system, gotchas, and a dated changelog. Read this first.
2. **`CLAUDE.md`**: project rules and the design decisions not to regress.
3. **`godot/README.md`**: Godot project layout, controls and tests.

## Run and test

- Open `godot/` in Godot 4.7.2 and press Play, or run `godot --path godot`.
- Tests (keep them passing): `godot --headless --path godot godot/tests/sim_test.tscn`, and likewise
  `campaign_live_test.tscn`, `campaign_test.tscn`, `arsenal_test.tscn`. Each prints `RESULT PASS` or `RESULT FAIL`.
  A parse error in a test makes headless Godot hang instead of failing, so check the log.
- Ship / station / stat data lives in the HTML prototype (`art/ships.js`, `art/game.js`). After editing it run
  `node godot/tools/export_data.js` to regenerate `godot/data/*.json`.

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
