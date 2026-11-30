---
name: space-tow-rts
description: >
  House rules for this project: a mobile-first 2D space tug-of-war RTS (Nexus Wars / Castle Fight
  structure, Battlevoid Harbinger-style ship combat), prototyped in HTML5 canvas and ported to
  Godot 4. Use for any work on ships, weapons, stations, waves, formations, stances, mining,
  economy, AI opponent, VFX, SFX, balance or the Godot port. Defer to game-feel, audio-design,
  game-ai, tower-defense (wave/economy curves) and the godot-* skills for technique.
---

# Space tug-of-war RTS (Concord Fleet)

Source of truth: the HTML prototype in `art/` (see CLAUDE.md). `art/ships.js` holds every hull,
turret, engine and station as data; `art/game.js` holds stats (`U`), costs, AI and rules;
`art/fx.js` and `art/sfx.js` hold every effect and sound. `fleet-codex.html` is an older roster
page and is out of date.

## Core loop (do not drift from it)

- Players never control units. They place **stations freely inside their field of control**
  (flagship radius 360 + 190 per finished Outpost; Constructor ships fly out to build Outposts
  and can be shot down). Invalid spots show "Can't build here: ...".
- Each dock builds one chosen ship per wave; docks can be retooled. Ships fly up/down one
  portrait lane and fight automatically. Fleet cap 8 (+3 Logistics).
- Decisions: what to build, research (labs; every upgrade physically refits the sprite),
  one global stance (Push / Hold / Retreat), and Warp Relay reinforcements (Jump Drive).
  No flagship abilities.
- Tiers T1 / T2 / T3 + Experimentals (Gantry; one alive per team): Tyrant (mass driver),
  Halo (nova), Minotaur (hammer cannon), Dominion (ion storm), Heimdall (positron beam).
- Win by destroying the enemy flagship AND every enemy structure (stations, outposts). Losing the
  flagship alone doesn't end a match, but removes its field of control (only Outposts still grant one).
- Siege ships ignore enemy ships and only attack structures/flagships (~3x damage); they sit just behind
  their own front line, exposed. Types: Auger (melee drill), Bombard (mega plasma), Breacher (mass driver),
  Anvil (siege gun + focus lasers). Distinct from artillery (Leviathan, Artillery Platform) that shoots ships.
  Every other ship does half damage to structures and flagships (building armor).
- 20 s rounds: all docks launch together; a planning card shows the enemy's next launch for the last 5 s
  (no slow motion). Overtime from round 8: structures take +20% damage per round.
- Artillery Platform: long-range defensive station that counters siege ships (max 2).

## Combat model

- Layers in order: **Shield -> Armor -> Hull**. Shields regen after 4 s without damage.
  Armor is flat reduction per hit.
- Damage types: Laser (shield 150%, armor 50%), Kinetic (shield 50%, ignores 75% armor),
  Missile (hull 150%, interceptable by PD), Flak/PD (x3 vs fighters, drones, missiles).
- Turrets are child entities that rotate at a per-type rate and pick their own targets
  (PD prefers missiles/drones). Fixed-mount weapons (Lancer rail, spinals) need facing.
- Every ship must have a clear "beats / loses to". Update the counter table when adding units.

## Formations and stances

- Formation rows by role (front / mid / back), spaced by ship length with gaps; no stacking,
  no collisions; back rows still fire. Support ships stay backline. Damaged ships fall back to
  repair; an outgunned fleet holds instead of suiciding.
- Ships fly with inertia (strong main thrust, weak retro/lateral), never spin in place.
  Turrets aim; hulls don't need to face targets (except spinal/special weapons).
- The group moves at its slowest member's speed. Ships leave their slot only to engage targets
  within their own range, then return. Hold gathers at a rally line; Retreat repairs 2%/s
  near the flagship.

## Visual and audio rules

- **Weapon colors are fixed by damage type, never by team**: laser cyan #6ee7ff, kinetic
  #ff7a2e (orange), missile #ff9a3c, flak #b9c0ca, PD #ffc861, beam #ff5ad1, repair #6dff9e,
  spinal #ffe08a. Team color (#4fb3ff / #ff5d4d) only on hull accents and engine glow.
- Readable, punchy, not flashy: rail lines 0.2 s, explosions <= 0.45 s, screen shake only for
  heavy guns, no bloom, no smoke that hides ships. Shield hits ripple on the shield edge;
  hull hits spark.
- One silhouette per class (dart, needle, dome, box, crystal, outrigger, plate, deck, spine,
  ring). Check new ships at thumbnail size against the lineup.
- Sound weight follows size: small guns high and short, capital guns low and long. The
  prototype synthesizes SFX with WebAudio; Godot uses sample files on separate buses.

## Prototype architecture (keep it Godot-portable)

- Vanilla JS + canvas, no frameworks. Single page is fine for the prototype.
- **Fixed-timestep simulation (e.g. 30 Hz) separate from rendering**, seeded RNG, no
  `Math.random()` in sim code, so the sim stays deterministic for future multiplayer.
- All ships, weapons, stations and tiers as **data** (JSON). Ships are polygon part lists
  (`{c, p}` / `{c, circ}` / `{c, ring}`), turrets `{type, x, y, r}`, engines `[x, y, w]`,
  nose pointing -y.
- Mobile first: portrait, tap targets >= 44 px, no precision drag during combat, audio
  started from a user tap, cap DPR at 2, entity pools instead of per-frame allocation.

## Godot mapping

| Prototype | Godot 4 |
|---|---|
| ship / weapon / station JSON entry | `ShipData`, `WeaponData`, `StationData` custom `Resource` (.tres) |
| ship polygon parts | `Polygon2D` children (or baked sprite) under a `Ship` scene |
| turret entry | `Turret` scene (Node2D) with its own targeting script |
| fixed-step sim update | `_physics_process` |
| render / effects | `_process`, `GPUParticles2D`, `Line2D` for beams and rails |
| WebAudio SFX | `AudioStreamPlayer2D` on SFX bus, pooled |
| events (hit, killed, wave_spawned) | signals |

When porting, follow `godot-resources`, `godot-nodes-scenes` and `godot-signals-groups`, and
verify with `godot-gdscript-headless-testing`.

## Balance workflow

- Change numbers in data only. After a balance change, run AI-vs-AI matches headless and
  record: match length, win rate per opening, and each unit's damage dealt per credit.
- A unit with no loss condition, or one whose cost-efficiency is >25% above its tier, is a bug.
