# Concord Fleet — Godot 4.7.2 port

A port of the HTML prototype in `../art/` to Godot 4.7.2 (typed GDScript, GL Compatibility renderer, so the
same build runs on PC, Android and the web). Landscape on every platform: the lane runs left (you) to
right (enemy). Phones are locked to landscape (either way round) and default to a larger interface.

## Run it
1. Open this `godot/` folder in Godot 4.7.2 (Import → select `project.godot`). The first open imports fonts and sounds.
2. Press F5.

## Controls
| | Phone | PC |
|---|---|---|
| Pan | drag | WASD / arrows, screen edges, right- or middle-drag |
| Zoom | pinch, + / − | mouse wheel (zooms at the cursor), + / − |
| Stance | Push / Hold / Retreat | 1 / 2 / 3 |
| Build / Research / Warp | buttons | B / R / G |
| Place a structure | drag the ghost, then Build here | the ghost follows the mouse; click to build, right-click or Esc cancels |
| Retool a dock / open research | tap the dock / lab | click the dock / lab |
| Camera to the fighting / home | Front | F / H |
| Pause | II | Esc / P |
| Mute | ♪ | M |

## Layout
```
data/          JSON exported from the prototype (tools/export_data.js) — ships, stations, upgrades, rules
assets/sfx/    WAV takes rendered from the prototype's synth recipes (tools/gen_sfx.py), 2–6 per sound
assets/fonts/  Chakra Petch, IBM Plex Sans, IBM Plex Mono (SIL OFL)
scripts/core/  DB (data + palettes), Settings (user://settings.cfg), Audio (pooled players + randomizers)
scripts/art/   Painter + Art: bakes every hull, turret and rock into one atlas page at startup, plus the nebula
scripts/game/  Ent (data classes), Sim (the battle, a port of game.js), FX (effects, a port of fx.js), World (draw + camera + input)
scripts/ui/    UI (theme), Hud, Minimap, Menus
tests/         headless sim, audio voice, performance and screenshot tests
```

### How it renders
- Hull polygons are painted once into a 4096 atlas (lit gradients, rim light, seams, decals, team paint) with mipmaps. Each ship then draws as one quad plus a quad per turret (barrels recoil separately).
- The world draws in 8 layers, each a single `_draw` pass per frame: backdrop, ground (stations, rocks), smoke/fragments, engine flames (additive), ships, glows (additive), weapons (additive), top (HP bars, placement ghost).
- No per-bullet nodes: projectiles, beams and particles live in plain arrays inside `FX`.

### Data changes
Edit ships or stats in `../art/ships.js` / `../art/game.js`, then run `node tools/export_data.js` from the repo
root. Re-render sounds with `python3 tools/gen_sfx.py` (needs numpy and scipy).

## Tests
```
./dev.sh test audio                                  # voice caps, priority, coalescing, cooldowns
godot --headless --path . tests/sim_test.tscn     # three full 10-minute battles, all difficulties
godot --headless --path . tests/perf.tscn         # ms per simulation step in a busy battle
godot --path . --resolution 1600x900 tests/shot.tscn -- pc      # screenshots to tests/out/
godot --path . --resolution 450x975  tests/shot.tscn -- phone
```

## Export
`export_presets.cfg` has Windows Desktop and Android (arm64) presets. Install the 4.7.2 export templates
(Editor → Manage Export Templates), and for Android set your keystore and package name before exporting.

### Web/mobile rendering safeguards

- Web/mobile uses a lower-density ship/turret/asteroid bake and a half-resolution nebula; mipmaps are skipped for these textures to reduce GPU memory.
- The visual-only particle, flash and debris arrays are capped during long battles. Combat projectiles and callback-driven effects are not discarded by these caps.
- Append `?debug=1` to the published game URL to show an on-screen diagnostics overlay with atlas estimates, renderer-reported texture memory, FPS, ships and effect counts. Remove the query or use `?debug=0` to hide it. The same metrics are printed to the Web console every 15 seconds while the overlay is enabled.
- `RenderingServer` memory reporting is an estimate supplied by the active renderer. It does not reveal the browser's total GPU budget or managed-device policies.
