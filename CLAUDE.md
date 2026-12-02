# Concord Fleet — space tug-of-war RTS

Mobile-first (now also PC) 2D space tug-of-war RTS: StarCraft Nexus Wars structure with
Battlevoid: Harbinger-style ship-to-ship combat. A finished HTML5 canvas prototype lives in
`art/`; a playable **Godot 4.7.2 port** lives in `godot/` (landscape on phone and PC).

**Start with `HANDOVER.md`** (current state, Ziva MCP tooling, gotchas, roadmap).
Load the `space-tow-rts` skill for house rules, plus the godot-* / game-* skills in
`.claude/skills/` for technique. **Always research first** (web) before designing new content.

## Prototype files (`art/`) — the source of truth
| File | What it holds |
|---|---|
| `play.html` + `play.js` | Playable test: start menu, Easy/Normal/Hard, pause, sound, scale-to-fit |
| `index.html` + `sheets.js` | Art bible: ship sheet, stations, effects tiles, map kit, UI kit |
| `ships.js` | `window.CF`: 24 SHIPS, STATIONS, UPGRADES. Hulls are polygon "parts" |
| `render.js` | `window.R2`: hull baking (lighting, seams, rim light, shadow), `drawShip`, `drawTurret` |
| `fx.js` | `class FX`: bolts, slugs, plasma, zap, stream, lance beam, wave, hammer, driver, storm, nova, missiles, shells, impacts, shield hits, deaths, warp-in |
| `sfx.js` | WebAudio synth SFX with random variation + reverb |
| `game.js` | `createGame(root,{diff})`: stats `U`, costs, AI, formations, steering, targeting, placement, research, warp, HUD |

To view locally: open `art/play.html` through any static server (e.g. `npx serve art`).
Note: `play.html` has no `<html>/<head>` (it was published as an artifact); wrap it or open
`index.html` for the art bible.

### Ship data format (nose points -y, units = px at scale 1)
`P(color,poly)`, `M` mirror, `R` rect, `MR` mirrored rect, `C` circle, `sym(halfPoly)`.
Color keys: H/D/P/V hull tones, T team color, glow keys (W, glass, mtip, wave, ion, ...).
Turrets `T(type,x,y,r,wt)`: battery, quad, artillery, pod, ion, cannon, lance, rail, laser,
flak, pd, prism, heal, dish. Engines `[x,y,w]`. `salvo` = missile/drone launch points.

## Design decisions the user has made (don't regress)
- Ships are firm: no knockback, no sprite squish. Inertia movement; turrets aim, hulls don't.
- Formations with gaps, no stacking, back rows still fire; support stays backline; smart
  fallback/repair; outgunned fleets hold.
- Subtle but readable, punchy hits scaled by caliber. Slower projectiles, slower reloads with
  same DPS. Orange kinetic rounds. Missiles leave orange tracers, not smoke. No over-flashy FX.
- Heavier guns: bigger turret sprites, charge-up, deeper sounds. Varied sounds per shot.
- Weapon variety: laser turrets = instant pulse beams; laser batteries = wobbling plasma;
  Paladin broadside = autocannon tracer streams; kinetic batteries = orange slugs.
- Capitals rare and awe-inspiring; no warning banners. HP bars only when damaged.
- Construction shows hologram assembly; warp-ins are slow and dramatic.
- Carriers have side hangars with ray shields (no runways).
- Experimentals each have a unique charged special: Heimdall positron = destructive laser
  beam (2.6 s charge, 2.4 s burn, sweeps); Minotaur hammer cannon; Tyrant mass driver;
  Dominion ion storm; Halo nova.
- Pop-culture-inspired ships are original designs: Minotaur (Terran battlecruiser archetype:
  hammer head, angular layered body), Dominion (wedge destroyer), Heimdall (R-Type box-girder
  battleship, rocket pods along its ribbed hull, bow aperture). Never copy exact designs or
  use trademark names.
- Research replaces flagship abilities; upgrades physically change sprites.
- Win condition: destroy the enemy flagship AND all enemy structures. Siege ships (Bombard, Breacher, Anvil)
  do bonus damage to buildings, outrange them, and are slow and weak against ships.
- Warp Relay only drops Wraiths; experimentals are built at the Experimental Gantry (one alive per team).

## Godot port (`godot/`) — status
Playable port exists: see `godot/README.md` for layout, controls and tests. The HTML prototype stays the
data source (`node godot/tools/export_data.js`, `python3 godot/tools/gen_sfx.py`). Before changing Godot
code, run `godot --headless --path godot godot/tests/sim_test.tscn` and keep it passing.
Known gaps: matches against an idle player can stall past 10 min (same as the prototype); hull lighting is
vertex-gradient (no per-pixel normal maps); no music yet; no save/replay.

## Campaign strategic-war rules (user decisions, 2026-12-02)
- Strategic fleets travel only along connected starmap nodes, one campaign turn at a time. Enemy invasions must be telegraphed: show the assembling fleet, destination and plotted route before departure. Never spawn campaign fleets randomly because the player waits in a sector.
- Keep tactical combat separate: tactical warp-ins are visual arrivals for fleets already ordered to respond; size-class signatures must warn the player before hostile reinforcements arrive.
- Distress signals can be answered by both sides. Preserve at least one ship in a defended garrison; responders become strategic fleets and travel node-by-node. Notify the player when allied fleets answer and when hostile forces intercept the signal.
- A jumpable sector preview must show known fleet sensor contacts even if the sector itself remains unexplored. Do not reveal unknown structures/ownership just to show contacts.
- Campaign battles must not use the skirmish director's random reinforcement/clash spawning. Keep the skirmish mode intact. Wingmen default to holding formation; free engagement is an explicit player choice.
- Keep campaign simulation and browser playthrough CI green. Record changes in HANDOVER.md; don't merge/deploy feature PRs without user approval.

## Godot port goals
- Godot 4.7.2, typed GDScript, data as custom `Resource`s (.tres) generated from `ships.js`.
- Fixed-step sim in `_physics_process`, render separately; pooled projectiles/FX; bake hull
  polygons to textures (or Polygon2D) per team; MultiMesh/batched draws for bullets.
- Audio: `AudioStreamRandomizer`, buses (SFX, Weapons, UI, Music) with reverb; sound weight
  follows caliber.
- **Landscape only, on phone and PC** (one layout; lane runs left to right), mouse edge-pan, wheel zoom,
  hotkeys (stances, build, research, warp, pause), settings (resolution, volume, fullscreen).
- Export presets: Windows desktop + Android. Headless tests with `godot --headless`.

## Fleet composition doctrine (user decision, 2026-12-02)
- Fleet points: Light 1, Medium 3, Large 9, Capital 15. Classification bands: Light Patrol 1–6; Patrol Squad 7–14; Small Fleet 15–29; Medium Fleet 30–49; Large Fleet 50–79; Extremely Large Fleet 80+.
- Generate fleets from doctrine templates with controlled variation, not arbitrary random ship lists. Use Campaign.generate_doctrine_fleet() and Campaign.fleet_classification()/fleet_points() as the shared source of truth.
- Capital ships normally deploy with at least two escorts; large ships with at least one. Preserve command hull + escorts when splitting garrisons or sending border detachments. Do not strand a capital or large ship.
- Starmap fleet rosters and reinforcement warnings display the point classification. Keep tactical warp signatures (SMALL/MEDIUM/LARGE/CAPITAL-SCALE) as a separate hull/formation warning.
- Tactical reinforcement generation must append escorts to large/capital hulls. Keep sub-formations coherent on warp-in; use battle-line wedge squads for set-piece formations. Combat formations are adaptive; strategic travel remains node-to-node, one campaign turn at a time.
- Tests must verify every classification band and escort minimums, in addition to existing campaign movement, sensor-contact and distress-response tests.


## Campaign clash integration (user decision, 2026-12-02)
- Major tactical/strategic fleet clashes require at least 15 FP on BOTH sides (Small Fleet threshold). Allied FP includes player ship + wing + allied fleets in the node; enemy FP includes enemy fleets. Structures do not count toward fleet thresholds.
- Below threshold, classify opposing forces as a patrol skirmish; ordinary combat and structure sieges remain possible. One-sided sectors are not clashes.
- Use Campaign.engagement_type() as the shared source of truth. CampaignBridge computes actual node force totals and stores them on Sim. Main delegates presentation to Director.
- The campaign clash presentation must use existing strategic fleets already present in the node and their existing formations. Never invoke the random army() generator or spawn/teleport replacement fleets for campaign clashes. Skirmishes and major clashes are presentation classes, not permission to create extra units.
- Preserve the existing adaptive battle formations and node-to-node strategic movement.


## Save/load and checkpoint invariants
- Campaign saves use SaveManager, not settings.cfg. Preserve all campaign state and RandomNumberGenerator.state in the serializer when adding new persistent Campaign fields.
- Keep three manual slots, an autosave, and three rolling checkpoints. Autosave at sector arrival, after strategic turns/jumps, on app background, and before leaving to the menu.
- Before manual saves or background checkpoints, call CampaignBridge.write_back so tactical ship / structure damage and surviving forces are captured. A loaded campaign rebuilds the current sector's tactical Sim from that strategic state; do not attempt to serialize live Nodes / physics objects.
- Do not overwrite production or merge PR #3 without explicit user approval.


## Derelict and radio invariants
- Derelict warships remain dormant contacts. Only an explicit player interaction can reboot one into a hostile capital; allies, timers and random event selection must never activate the ship.
- A derelict campaign node exposes one dormant hulk interaction, with a safe scan/salvage choice or a risky reactor reboot. Do not stack a generic arrival event on top of it.
- Keep dialogue cards compact and responsive. Anonymous chatter must not receive random pseudo-names; use persistent officer names only. Keep ambient chatter sparse and avoid duplicate active commander names.


## Derelict, comms, ship previews and refit polish (2026-12-02)
- Derelict capital contacts are passive scene objects. A player must explicitly tap and choose a recovery or reactor-reboot option; no ally AI or timer can activate the hulk.
- Derelict recovery now offers distinct black-box and weapons-stripping rewards, alongside the risky manual reactor reboot.
- Warp-in ship tiles use a composite preview that draws the hull and its turret hardpoints, avoiding empty socket/hole previews.
- Weapon refit upgrades use weapon-system icons and readable full labels instead of two-letter abbreviations.
- Multishot repeats are delayed until the original weapon's charge cycle has cleared; the campaign test verifies the refit reaches the live weapon definition.
- Hail/comms panels use a compact responsive width and shorter message duration. Ambient chatter is less frequent and never queues behind an active message.


## Limited sensor coverage and reserve squadron deployment (2026-12-02)
- Starmap visibility is live and local: the player's node plus one connected node around the player, allied-owned bases, allied forward structures and allied fleets. Historical visits and enemy muster routes do not override the live sensor boundary.
- Outside coverage, nodes remain unidentified and their features, ownership, fleets, structures and route details are hidden. Tactical node previews show the detected entity positions as abstract markers only, never exact ship rosters.
- Station fleet hub adds credit-purchased Patrol, Strike and Heavy reserve squadrons. Only one reserve squadron can be staged at a time, and an allied shipyard is required.
- The starmap preview shows two separate arrival markers. The gold marker places the captain and wing; the green marker places the reserve squadron. The green marker can be repositioned by enabling Move reserve marker and tapping the preview.
- On the next jump, the staged reserve becomes an allied fleet at the destination and warps in at the selected position. It then persists through the normal campaign write-back and save system.
- Campaign tests cover one-hop sensor coverage, allied sensor sources, reserve purchase, save persistence and conversion to a deployed fleet. Device QA is still required for touch placement and combat arrival presentation.


## One-hop sensor coverage and reserve squadron deployment (2026-12-02)

- Strategic visibility is live sensor coverage only: the player, allied fleets, and allied-held/station nodes reveal their own node plus directly connected nodes. Coverage does not chain, and historical discoveries do not reveal distant sectors.
- The selected-node tactical preview draws generic allied/enemy/pirate/Old One fleet markers, structures, the player wing, and both arrival markers only when the selected node is inside current sensor coverage. Out-of-range previews show no entity positions.
- Allied stations with a functioning shipyard expose the Fleets tab's reserve squadron shop. Reserve options: Light (120 credits), Strike (260), Heavy (480). Only one reserve squadron can be staged at a time.
- The captain fleet and reserve squadron have independent arrival markers on the tactical preview. Place the green reserve marker, then warp; the reserve arrives at its selected coordinate through the separate warp-group path.
- Campaign tests cover one-hop visibility, non-chaining sensor coverage, shipyard purchase restrictions, credit deduction, save persistence, and reserve deployment coordinates.
