# Handover: Concord Fleet (skirmish)

Current state for the next session. Long-term history and the reasons behind decisions live in
`DEVELOPMENT_HISTORY.md`; house rules in `CLAUDE.md` and the `space-tow-rts` skill.

## 18 December 2026 — Skirmish-only cleanup

The game is one mode: the tug-of-war **skirmish** against the AI opponent. The solar campaign (galaxy map,
strategic war, missions, saves, prologue, battle director) is archived in `archive/campaign/` (Godot ignores
it; see `archive/README.md`). This pass removed what was left of it from `godot/`:
- `Sim.campaign` is now `Sim.scenario`: the config-driven sandbox the tests build with
  `Sim.new(diff, captain, {...})` (any non-empty config is a scenario unless it passes `"scenario": false`).
  Scenario structures use the skirmish slots; `"aggressive": true` turns off the hold doctrine.
- Gone from the sim: campaign base clusters, `CAMP_SLOTS`, salvage / loot / black boxes, wrecks, the tutorial
  flags and slot layout, campaign ace rolls, Concordia sector claiming, recruit / defect / refit, director
  bookkeeping (convoy, rift, Old One, Maw), the pirate / Old One / civilian teams in the sim, and the
  `assist` signal.
- `Deployment` keeps `arrive`, `reconcile`, `cancel_tag`, `cancel_unless_local`, `withdraw` (tests use them);
  the campaign jump, wing reconcile, ledger write-back and campaign entry points are gone.
- `comms.gd` keeps only the four line sets the sim emits; `portrait.gd` only blue / red faces.

## Where things stand

| Part | State |
|---|---|
| `art/` HTML prototype | Source of truth for data (ships, stats, costs). Portrait; playable via `art/play.html`. |
| `godot/` Godot 4.7.2 port | Playable skirmish: start menu (Easy / Normal / Hard), bestiary, settings, battle, pause, restart. |
| Orientation | Landscape only, on phone and PC. Lane runs left (you) to right (enemy). |
| Web build | Published to GitHub Pages by `.github/workflows/godot-web.yml`. |

### The skirmish loop
- Place stations inside your field of control; docks launch every 20 s round; a planning card shows the
  enemy's next launch. Overtime from round 8.
- Research refits that change sprites; one global stance (Push / Hold / Retreat); Warp Relay drops Wraiths;
  experimentals from the Gantry (one alive per team). Derelict Relays mid-lane add income while held.
- Your captain ship (a Falchion with the `engineering.gd` loadout) flies where you click.
- Win: destroy the enemy flagship and every enemy structure.

## Architecture (Godot)

```
godot/
  project.godot           autoloads DB, Settings, Audio, Art; input map; GL Compatibility renderer
  data/*.json             exported from art/ by tools/export_data.js (exporter currently broken, see below)
  assets/sfx/*.wav        rendered by tools/gen_sfx.py from art/sfx.js recipes
  scenes/main.tscn        one node; scripts/main.gd builds the rest (menu, world, HUD)
  scripts/core/           db.gd, settings.gd, audio.gd (voice budgets), battle_performance.gd
  scripts/art/            painter.gd + art.gd (atlas bake), nebula_painter.gd, planet.gd
  scripts/game/           entities.gd, sim.gd (the battle), fx.gd, world.gd (draw, camera, input),
                          engineering.gd (captain loadout)
  scripts/game/fleet/     base_ai.gd (enemy base automation), battle_fleets.gd (formations, anchors, hold
                          doctrine), ship_control.gd (the only system that moves hulls), targeting.gd,
                          deployment.gd (reserved arrivals, warp-in, warp-out), fleet_geometry.gd
  scripts/ui/             ui.gd (theme), hud.gd, menus.gd, bestiary.gd, comms.gd, portrait.gd, glyph.gd
  tests/                  see godot/TESTING.md
```

- **Simulation:** `Sim.update(dt)` from `Main._physics_process` at 60 Hz; seeded `rng` for every controller
  decision; per-tick caches in `_cache`. `Sim.dispose()` releases a finished battle.
- **Rendering:** one atlas quad per hull plus one per turret; 8 draw layers; effects are plain arrays in `FX`.
- **Art teams:** blue and red in battle. The atlas also bakes `pirate`, `old` and `green` hulls; the
  bestiary shows the pirate and Old One hulls with them. No pirate / Old One unit spawns in a skirmish.

## Tests

`godot/TESTING.md` says which suite matches a change. Before a PR: `./godot/dev.sh check`, the relevant
suites (`combat`, `deployment`, `formation`, `movement`, `shipmove`, `bestiary`, `audio`), then `qa`, `bench`
and `build web` once. On this Windows PC set
`GODOT_BIN="/c/Users/Legion 5/Desktop/Godot_v4.7.2-stable_win64_console.exe"` (no `godot` on PATH).

## Tooling on this PC: Ziva MCP

Ziva (Godot editor plugin + local MCP server `ziva-godot`) can run scenes with real input and screenshot
them. The dock must be signed in or runs fail instantly; `run_scene` times out past ~50 s; most nodes are
built in code, so inspect the running game, not the `.tscn` files. Screenshots go through Ziva's servers.

## GDScript gotchas already hit (don't reintroduce)
- `var x := dict.value` fails to infer; use `var x = …` or an explicit type.
- JSON numbers are floats: `for i in int(w.n)`.
- Don't name helpers after built-ins (`Sim.wrapa()`, not `wrap()`); `Art.is_ready`, not `ready`.
- Entity classes are inner classes: `Ent.Unit`, `Ent.Station`.
- 2D MSAA is unsupported on GL Compatibility.
- Upright world-space text: draw at rotation `cam.rotation` (`World._screen_rot()`).
- Don't regex-rename identifiers like `seed` (`rng.seed` is real).
- A parse error in an autoload doesn't stop a headless run; `sim_test` checks autoloads loaded.
- `tests/art_test.tscn` needs a window (no `--headless`).

## Known issues
| Issue | Impact |
|---|---|
| The skirmish never connects `sim.comms`, `announce`, `slowmo`, `cinematic` or `intel` in `main.gd` (it never did): the comms box, banners and camera glances stay silent | Presentation |
| Matches vs an idle player can stall past 10 min | Core loop |
| Hold-doctrine flicker when reinforcements change the power ratio | AI reads as indecisive |
| `export_data.js` fails on a stale `sower` patch; JSON has drifted from `art/ships.js` | Data changes are risky |
| Android emulator never boots in CI | Launch unverified |
| No music | Polish |
| Touch, audio mix and phone performance unverified on real devices | Release risk |
| Captain / wingmen / named-ace code paths remain in `sim.gd` and `deployment.gd` (skirmish uses the captain; wingmen and aces only through tests) | Possible later trim |

## Working style the user expects
- Research first; give a recommendation, not a survey.
- Show screenshots of visual changes; the user judges by look and feel.
- Effects subtle but readable and punchy; ships firm (no knockback or squish).
- Report honestly what was and wasn't tested. One milestone per session, one PR each.
