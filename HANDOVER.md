# Handover:

## 5 December 2026 — Phone pixel-ratio cap merged and deployed

- PR #99 merged into main as daf47b45dda943cb1d9f6c59fdb772859eff0283. Production workflow 47499535200 completed successfully, including Web export, all QA suites, benchmark and GitHub Pages publish.
- Production should now expose window.__cfPixelRatioCap after a full reload. Physical iPhone 15 and vivo V27 validation is still outstanding.
- docs/PHONE_PLAYTEST_CHECKLIST.md was updated to reflect the merged/deployed state. Its ratio examples remain simulated UA checks, not device measurements.



# 5 December 2026 — Phone playtest checklist added

- Added docs/PHONE_PLAYTEST_CHECKLIST.md for manual production testing on iPhone 15 Safari and vivo V27 Chrome.
- Covers loading, WebGL context-loss capture, the window.__cfPixelRatioCap console check, touch controls, tactical pause, combat movement, tactical wings, audio listening and performance.
- PR #99 (perf/mobile-pixel-ratio-cap) was open when this checklist was prepared; the production build on current main may therefore return undefined for window.__cfPixelRatioCap until that PR is merged and deployed.
- No physical-device, visual, touch, audio or device-performance verification was performed as part of writing this checklist.

 Concord Fleet (for the local Claude Code session)

## 5 December 2026 — Heimdall supercapital hull and positron upgrade (PR #105 open)

- Branch: `chatgpt/heimdall-concept-model`; PR #105 remains open and unmerged.
- Source of truth: `art/ships.js` and `art/game.js`; Godot runtime mirrors are `godot/data/ships.json` and `godot/data/game.json`.
- Hull: 58.02 half-width versus Dominion 66 (87.9%); 173.2 length; single recessed spinal muzzle; 131 detail parts, four engines, twelve weapon mounts and twelve missile launch points. Side structures/hardpoints are widened around the retained central spine.
- Positron: 1,800 base damage, 24s cooldown, 2.6s charge, 2.4s sweep, 18-unit visual width, 12-unit damage corridor and 440 range; wave damage profile. Armor and the 0.6 structure modifier still apply. The deliberate charge keeps the attack telegraphed.
- Sweep interpolates the previous-to-current beam angle between 60ms damage slices; structures and flagships are included from a private target list. FX includes progressive charge illumination/arcs, a layered energy beam, bounded particles, per-target impact throttling and interruption cleanup.
- Regression coverage added in `godot/tests/sim_test.gd` and `godot/tests/bestiary_ui_smoke.gd`: capital, three large hulls in a sweep, clustered formation, lost target/owner cleanup and hull scale.
- Verification on PR head 053e0a5: all nine Godot/Web QA jobs passed, Web export and visual gallery passed. Combat regression: 2,080 health+shield damage vs Dominion; 3,466 damage across three large ships; 3/3 large targets hit and 3/3 clustered targets hit; target/owner interruption cleanup passed.
- Performance: 64-unit p95 9.975ms / p99 10.403ms / max 11.319ms, zero frames over 16.67ms; 48-unit AI p95 10.037ms / max 14.013ms, zero over 16.67ms. CI benchmark PASS.
- Current PR visual gallery: `ship_sheet_allships.png` and `ship_sheet_combatfx.png`; the latter shows the charge effect on an actual Heimdall hull, beam and impact VFX. This is a deterministic renderer/effects sheet, not a recorded live battle sweep video.
- The combat QA process prints RESULT PASS but still reports ObjectDB/resource teardown warnings at exit; retain this as a cleanup warning for review.
- Final gates at time of writing: Android APK export/signing passed; emulator installation/launch still running. Web export passed; full Playwright browser playthrough still running. Wait for those outcomes and review the screenshots before merge. Do not merge PR #105.
- Nominal base payload/cooldown increased from 520/17s (30.6/s) to 1,800/24s (75/s), 2.45x before armor/sweep/target modifiers. This is per-target beam payload; clustered coverage increases total fleet damage, so review against other supercapital weapons during playtest.

## 5 December 2026 — AI and warp system rewrite (PR pending)
Legacy tactical AI, strategic AI and warp code were replaced by four controllers: `StrategicAI` (campaign), `BattleFleets` (formations/anchors/wings, sole writer of fleet anchors and `Unit.goal`), `ShipControl` + `Targeting` (sole mover of fighting hulls), `Deployment` (reserved, staggered arrivals; warp-out ledger). See the 2026-12-05 entry in `DEVELOPMENT_HISTORY.md` for the removed API list and disclosed threshold changes. Entry points: `sim.fleets`, `sim.ships`, `sim.targeting`, `sim.deploy`, `sim.base_ai`. Director hulls that must not join a fleet use `sim.ships.set_goal(u, pos)`. New suites: `./godot/dev.sh test movement|shipmove|formation|deployment|strategicai` (all included in `qa`). Gotcha: new `class_name` scripts need `godot --headless --path godot --import` before tests see them; bare test sims with a non-empty config run as campaign (no BaseAI) and default to a 520 px wide arena (pass `width`).

## 5 December 2026 — Current support-engineering handover

- Production baseline is main commit `daf47b45dda943cb1d9f6c59fdb772859eff0283`. PR #95 (tactical battle-line wings), #98 (finished-battle disposal) and #99 (mobile pixel-ratio cap) are merged; PR #99 production workflow 47499535200 passed. Physical iPhone 15/vivo V27 validation remains outstanding.
- PR #101 adds `docs/PHONE_PLAYTEST_CHECKLIST.md` for the requested iPhone 15 Safari and vivo V27 Chrome playtest. Documentation only; no phone, touch, visual, audio or device-performance checks were performed.
- PR #102 contains audio voice limits/coalescing and the new headless regression. The dedicated test and the CI-run `./godot/dev.sh check` + `./godot/dev.sh qa` passed after CI grants the non-executable script its execute bit. No local execution or human listening/device audio check is claimed. Headless audio teardown still logs 93 ObjectDB and 20 resource references at exit; these warnings are recorded, not suppressed.
- Branch `agent/art/ship-readability-proposals` adds `docs/SHIP_READABILITY_PROPOSALS.md`, a no-code polygon proposal for the Light/Medium/Large/Capital classes under issues #37/#38 consolidated into #57. No `art/ships.js` or generated data is changed; no before/after rendering has been validated.
- All three PRs are independent and remain subject to Claude's integration review. Do not merge from the support-engineering role.



## 5 December 2026 — Audio voice management verified on CI (PR #102)

- Final tested feature head: `1f53739302e088bd1e4098f5ea7866b1fa9a087f` (branch `agent/audio/voice-management`, PR #102). The workflow merged-checkout SHA was `79719e3b54725ca51191518cf4bd61a82cea0f91` (PR head merged with the stated main base for CI only).
- Confirmed in Git tree: `godot/dev.sh` mode is `100755`; no CI chmod workaround is used. A fresh checkout can invoke `./godot/dev.sh` directly.
- GitHub Actions job `Run local developer check and full QA` (job 145616289911, workflow run 47501478966) executed the exact commands `./godot/dev.sh check` and `./godot/dev.sh qa` under Godot 4.7.2. Check substeps passed: shell script syntax, project resource import and GDScript parse smoke. QA ended with `ALL CONCORD FLEET QA CHECKS PASSED`; all seven suites passed.
- Dedicated `QA · Audio voice management regression` job 145616289925 passed with: `[AUDIO_VOICE] PASS: category caps, global cap, priority stealing, mobile budget, coalescing and impact cooldowns.`
- The wider run also passed the simulation benchmark, Web export and the existing campaign, movement, prologue, refit and Bestiary regression jobs. PR preview/browser workflow completion is checked separately; no production deployment is expected from a PR.
- **Known headless teardown warnings remain:** the audio-only test process reported 115 ObjectDB instances and 20 resources still in use at exit. These warnings were not hidden or fixed by this task. Other QA scenes also report their existing shutdown warnings. Record them separately for an Audio/autoload lifecycle investigation.
- Local execution was not performed in this workspace. The commands were run on the GitHub Actions Ubuntu 24.04 runner with Godot 4.7.2. No human listening, browser audio, touch, visual or physical-device audio validation was performed.



## 5 December 2026 — Audio voice management (PR under review)

- Branch: agent/audio/voice-management. The current pass extends the existing pooled Audio autoload with explicit bus/category voice ceilings (Weapons 10/5, SFX 7/4, UI 4/3, Ambience 3/2 for desktop/mobile), while preserving the existing global 20/10 limits and per-sound 4/2 limits.
- Category and global victim selection are priority-aware: the weakest/oldest eligible voice can be displaced, but a lower-priority event cannot evict a higher-priority voice. Mobile low-priority tokens are now spent only after a voice is successfully acquired.
- Repeated events are coalesced by sound plus 48 px spatial cell (flat/UI events by sound), with a short event window and longer per-cell cooldowns for hull/shield impacts. The event timestamp cache is pruned periodically.
- The existing MIX table (buses, dB levels and pitch variation) and PRIORITY map are unchanged. New headless audio regression covers all four categories, desktop/mobile caps, mixed global ceilings, priority stealing, duplicate-event coalescing, impact cooldowns and mobile chatter tokens.
- The audio test is wired into ./godot/dev.sh test audio and the seven-suite ./godot/dev.sh qa path. GitHub Actions adds the audio scene and a toolkit job that runs the requested check and full QA commands.
- Status: implementation and test are committed on the feature branch; verification is pending the Godot 4.7.2 workflow. No human audio listening or physical-device audio validation is claimed.



## 4 December 2026 — Large-battle simulation hot-loop pass (#36, PR pending)

Baseline captured on main commit `2756715b4bb5fbccc85a6e53854cb4aa83c0e12b`, Godot 4.7.2 CI benchmark: p95 was 1.179 ms (12 ships), 3.154 ms (32 ships), and 5.262 ms (48 ships). At 48 ships, formation assignment averaged 236.7 µs/call, target acquisition 8.30 µs/call, steering 10.96 µs/call, and inclusive unit update 72.42 µs/call. The prior fixture omitted strategic AI because it used a campaign-only workload.

The focused pass adds per-tick team/aura membership caches, replaces repeated full-roster scans in support/sensor/formation paths, partitions formation roles in one pass, avoids square roots for range/clearance rejection, and adds a normal-skirmish AI profile plus a 64-ship profile. Decision cadence, fixed-step simulation, target scoring, formation ordering, weapon events, ship counts and deterministic RNG are retained. Status: PR #75 and PR #76 are merged on main. The original PR #76 head passed Godot 4.7.2 simulation/campaign/combat/Web and browser-playthrough checks; PR #75 passed its own validation. GitHub did not start a fresh workflow for the API-authored reconciliation commits, so run full QA and browser playthrough on current main before release. No device-FPS claim is made.

## 3 December 2026 — Seamless map and cohesive fleet movement (PR #62 open)

Branch `agent/gameplay/seamless-map-cohesive-fleets` removes the tactical cyan perimeter, sets the camera scale from the larger viewport-to-map ratio and prevents zooming out past the map footprint. Ship-to-ship avoidance and hull-separation impulses are removed; ships can overlap and pass through each other. Ordinary ships stay in formation slots while the shared fleet line advances; individual target orbits and idle patrol oscillation are removed. Tutorial escorts stay with the captain and tutorial hostile waves use ordered battle lines that hold formation while firing. Regression checks now cover map-contained zoom, shared slot translation, and collision-free pass-through. PR #62 is open; CI and visual/device checks are pending.

## 3 December 2026 — Symmetric outgunned hold doctrine (PR pending)

Branch `agent/symmetric-outgunned-reinforcement-doctrine` adds the same automatic force assessment for blue and red: hold when available combat-ready frontline strength falls below 70% of hostile strength; resume advancing at 80% to prevent threshold flicker. The assessment excludes ships still warping in, withdrawing, or falling back for repair. Outgunned ships hold formation and continue firing at enemies already in weapon range, but do not pursue out of formation; wing escorts remain with their captain and siege hulls wait behind the line. The former red-campaign-attacker exemption is removed. Reinforcements are supplied by existing production/strategic support systems and count after warp-in completes. \n## 3 December 2026 — Defense / named-vessel / tutorial siege pass (pending CI)

Branch `agent/defense-platforms-named-ships-tutorial-siege` builds on merged PR #49. Implemented: defense platform heavy battery changed from 60 damage / 8.4 s to 150 damage / 6.0 s with 20 px splash; tutorial base now includes light dock, mining dock, lab, defense platform and capital yard; allied tutorial patrol switches to Push at contact and remains aggressive through the siege; the named Anvil variant **The Eternity** is distinct from commander **Admiral Kessa Vorn**; rare campaign buffer variants also include **Light Eater** (Breacher), **Spirit of Fire** (Bastion), **Worldbreaker** (Leviathan), **Oathkeeper** (Bombard) and **The Long Watch** (Condor), each with its own separately assigned commander; named vessels have a 180 px allied fire-rate aura plus 30% hull / 20% shield bonuses, and the inspect card displays both identities separately. Prologue flow tests were extended. Status: implementation committed to branch; no test result or build should be considered verified until CI completes.


Read this, then `CLAUDE.md` (design decisions you must not regress) and `godot/README.md` (layout, controls,
tests). Load the `space-tow-rts` skill for house rules and the `godot-*` / `game-*` skills for technique.
Always research (web) before designing new content: the user asked for this explicitly.

## Where things stand

**Tutorial presentation work in progress:** A focused review branch is updating the opening sequence with a player warp-in, non-pausing bottom-screen typewriter comms, formation-based staged enemy arrivals, sharper turret rendering, corrected waypoint pointers, and stronger ship-class warp effects. Treat this as pending until its checks and browser preview pass.

| Part | State |
|---|---|
| `art/` HTML prototype | Complete and the **source of truth for data** (ships, stats, costs). Still portrait. Playable via `art/play.html` (published artifact). |
| `godot/` Godot 4.7.2 port | **Playable.** Full port of the prototype: 24 ships + 7 refit variants, 9 stations, formations, inertia steering, AI, free placement, research refits, warp-ins, 5 experimental specials, win/lose, Easy/Normal/Hard, menus, settings. |
| Orientation | **Landscape only, on phone and PC** (user's decision). Lane runs left (you) → right (enemy). Android locked to sensor-landscape, UI 20% larger on phones. |
| Tests | Headless sim test passes on all difficulties (3 × 10-min battles, no script errors). Screenshots verified at 1600×900 and 1170×540. |
| Not yet verified | Real mouse/touch input, audio playback, real GPU performance, Windows/Android export. **Do these first with Ziva.** |

The port was built and tested in a cloud Linux container (headless Godot + Xvfb software rendering), so
this is the first time it runs on the user's real machine.

## Tooling on this PC: Ziva MCP

The user installed **Ziva** (Godot editor plugin + local MCP server). It gives you Godot tools from Claude
Code: inspect the scene tree, edit nodes and scripts, read Godot's errors, and **run a scene with keyboard
and mouse input and get a screenshot of the running game**.

Setup (user does this once): open `godot/project.godot` in Godot 4.7.2 → sign in to Ziva's dock (free
Hobby plan is fine) → Settings → Models & Providers → *Ziva as an MCP server* shows Running → *Install for
Claude Code* (adds `ziva-godot`, user scope). In Claude Code run `/mcp` and confirm `ziva-godot` is connected.

Rules for using it:
- Ziva's run and screenshot tools need the dock **signed in**; signed-out runs are reported as failures
  before the game starts (a known Ziva bug). If a run fails instantly, ask the user to check the sign-in.
- Drive the work from Claude Code; don't let Ziva's own chat edit files at the same time.
- Ziva snapshots files only for its own edits. Use git for yours: `git init` and commit before big changes
  if the folder isn't a repo yet (ask the user before the first commit).
- Screenshots go through Ziva's servers. Don't put anything private in the game window.
- Most nodes in this project are **created in code** (see Architecture), so the editor scene tree is
  nearly empty. Inspect the running game, not the `.tscn` files.
- `run_scene` times out on runs much over ~50 s, and `speed: true` replays the run a second time
  (so halve the length when profiling). Split long playtests into several runs.
- `target` clicks on a button scrolled out of view inside a ScrollContainer land on the world behind
  it. Page the list first (click the scrollbar track; there is no wheel input), then click by x,y.
- Station buttons in the Build sheet read "Build\n<cost>"; Lab and Outpost both read "Build\n250".

## Verified on the user's PC (Windows 10, RTX 2060, 2026-11-29)
Sim test passes (~90 s). Real-input playtest: start, build a lab, stances 1/2/3, warp sheet, zoom
+/−, WASD pan, Front/Home, pause menu, research sheet — all inputs reach the game, ~140 fps, no
runtime errors. Not yet exercised: mouse-wheel zoom, right/middle-drag pan, edge pan, audio levels
(no ears on it), Windows/Android export.

## Architecture (Godot)

```
godot/
  project.godot           autoloads DB, Settings, Audio, Art; input map; GL Compatibility renderer
  data/*.json             exported from art/ by tools/export_data.js; never hand-edit
  assets/sfx/*.wav        154 takes rendered by tools/gen_sfx.py from art/sfx.js recipes
  scenes/main.tscn        one node; everything else is built in code by scripts/main.gd
  scripts/core/           db.gd (data + palettes + turret constants), settings.gd, audio.gd
  scripts/art/            painter.gd + art.gd: bake all hulls/turrets/rocks into one 4096 atlas at startup;
                          nebula_painter.gd
  scripts/game/           entities.gd (class Ent: Body/Unit/Station/Flag/Miner/Builder/Drone/Mine),
                          sim.gd (the battle; port of art/game.js), fx.gd (effects; port of art/fx.js),
                          world.gd (8 draw layers, rotated Camera2D, all battlefield input)
  scripts/ui/             ui.gd (theme), hud.gd, minimap.gd, menus.gd
  tests/                  sim_test, perf, shot (screenshots), art_test
```

- **Rendering:** each ship = one atlas quad + one quad per turret (barrels recoil separately). Layers:
  bg, ground, under (smoke/fragments), engines (additive), ships, glow (additive), over (weapons, additive),
  top (HP bars, ghost). Effects are plain arrays in `FX`, never nodes.
- **Simulation:** `Sim.update(dt)` from `Main._physics_process` at 60 Hz. ~1.7 ms/step in a busy battle
  (server CPU). Enemy/foe lists are cached once per step (`_cache`); spawning clears it.
- **Data flow:** edit `art/ships.js` / `art/game.js` → `node godot/tools/export_data.js` from the repo root.
  Sounds: `python3 godot/tools/gen_sfx.py` (numpy + scipy).

## GDScript gotchas already hit (don't reintroduce)
- `var x := dict.value` fails to infer; use `var x = …` or an explicit type. (Most locals are untyped for this reason.)
- JSON numbers are floats: `for i in int(w.n)`, not `for i in w.n`.
- Don't name helpers after built-ins: `wrap()` clashed, so the angle helper is `Sim.wrapa()`.
- Entity classes are inner classes: write `Ent.Unit`, `Ent.Station`, etc. in type hints.
- Member named `ready` clashes with `Node.ready` (Art uses `is_ready`).
- 2D MSAA is unsupported on GL Compatibility; don't rely on it.
- Multi-line lambdas inside calls: count closing `)` carefully (`fx.at(t, func(): … ))`).
- Upright text/icons in world space: draw at rotation `cam.rotation` (World `_screen_rot()`), not
  `-cam.rotation` — that drew rank text upside down and HP bars filling backwards.
- Don't regex-rename identifiers like `seed`: `rng.seed` is a real property (rocks vanished once).
- A parse error in an autoload doesn't stop a headless run; `sim_test` now checks autoloads loaded.
- `tests/art_test.tscn` needs a window (`--resolution 1800x700`, no `--headless`), or it hangs.

## Tests (keep passing)
```
godot --headless --path godot godot/tests/sim_test.tscn     # must print RESULT PASS
godot --headless --path godot godot/tests/perf.tscn         # report ms/step if you touch the sim
godot --path godot --resolution 1600x900 godot/tests/shot.tscn -- pc   # screenshots → godot/tests/out/
```
With Ziva you can also run `scenes/main.tscn` directly and playtest with real input.

## Known issues
1. **Matches stall:** against an idle player a match runs past 10 minutes without either flagship dying
   (same as the prototype). A "momentum" rule was added (a clearly stronger fleet keeps pushing), which moves
   the front but doesn't end games. The roadmap's items 1–2 fix this properly.
2. Hull lighting is a per-vertex gradient (no normal maps). Good enough; revisit only if the user asks.
3. No music yet (ambience bus has the capital-ship presence hum only).
4. Unverified on real hardware: input feel, audio mix levels, phone performance, exports.
5. The HTML prototype is still portrait; the user hasn't asked to change it.

## DIRECTION CHANGE (user, 2026-11-30): "Battlevoid: Harbinger 2.0"
Decided:
- The player is a captain of one upgradeable ship (tap/click to move, weapons auto-fire in range, like
  Battlevoid). Recruit wingmen. An ally AI runs the base, structures and an allied flagship.
- Starmap of sectors/nodes with turns: fleets (ally and enemy) move node to node; structure clusters are
  scattered, some under siege (help them), some ally fleets besiege enemy nodes (assist). Gather resources,
  build buildings the ally AI uses (they enable ally ship production and warp-in reinforcements to the
  player; buildings don't produce ships themselves). Enemy flagship/main station at the map edge = goal.
- Run structure: roguelite runs (60-90 min) with meta-progression: unlockable ship classes, perks, abilities.
- The current battle mode stays as a quick-play skirmish only if it costs no extra space or performance.
Proposed milestones (not yet approved in detail): A captain ship in today's battle → B starmap prototype
(10-15 nodes, turns, fleets with telegraphed intent, auto-resolve) → C link node battles (defend, siege,
assist, intercept) → D salvage, hardpoints, modules, wingmen → E ally buildings (shipyard, relay
reinforcements, repair, sensors) → F capital assault, pressure clock, difficulty → G content and polish.

## To-do (as of 2026-11-29)
Waiting on the user:
- New ships: concept hulls for Harrier, Snare, Rapier, Salvo exist in `art/ships.js` (`concept:1`, no dock,
  no stats yet) waiting for the user's review of designs/attacks/specials. Cruisers: Berth or Heavy Dock?
Decided: slow-mo planning beat (default); ships that break through stay and attack structures; git repo
created (branch main); Minotaur neck dots stay; no general building armor.

Next work, in order: roadmap item 1 (wave rounds; break-through ships now hit structures, not just the
flagship) → new ships → roadmap 2–7.

Win condition + siege (done 2026-11-29): `Sim._check_elim` ends the match only when a side's flagship and every
structure are gone; `damage()` applies `def.siege` vs stations/flags and `def.vsShip` vs ships; siege ships pick
targets with `_siege_target`; pushing fleets advance to 170 px short of the nearest enemy structure
(`_closest_struct_y`); arty now damages its target structure at full strength and can hit flagships; the AI
fields a Bombard after 140 s and stops rebuilding once its flagship dies. The HTML prototype has the new
ships' data but not these rules. Sim test checks the win condition and the siege multiplier.
Roadmap item 1, rounds (done 2026-11-29, Godot only; the HTML prototype still runs 18 s waves):
- (Revised same day at the user's request: 20 s rounds, no slow motion, building armor — see below.)
- `DB.WAVE` = 30 s rounds; every dock launches together at the round start; starting docks are ready, so
  round 1 launches at 8 s (fixes the empty first wave).
- Planning beat: the last `DB.PLAN` = 1.25 sim-seconds before a launch run at 25% speed (≈5 s real), with a
  card listing the enemy's next launch, what each enemy ship loses to, and yours. Space / "Launch now" skips
  (`Sim.plan_skip`); Settings → "Planning beat" turns it off. Headless sims are not slowed.
- Pushing: an engaged fleet advances when ≥1.15× stronger (push 0.3–0.8, was ≥1.4× and 0.15–0.45);
  pulling back is never blocked; an *outgunned* fleet whose line the enemy has passed falls back behind it.
- Ships shoot a structure that is closer than their ship target (ships at a base hit the base).
- Overtime: from round `DB.OT_ROUND` = 8, structures and flagships take +`OT_STEP` = 20% damage per round
  (shown next to the round number).
- AI keeps up to two siege docks (Bombard, then Breacher) after 140 s and never retools them away.
- Measured with `tests/stall_probe.tscn -- <diff>` (AI vs an idle player, until the match ends):
  Easy 14:03, Normal 16:35, Hard 7:54. Before: no structure fell in 10 min on any difficulty.
  Sim test (scripted player): Normal now ends at 9:45; Easy and Hard still run past 10 min.
- Not done from the item: a "round winner" comeback bonus; tune Normal/Easy pace once a human plays.

Revision (user: "no slow", "ships build way slower", "yes" to building armor):
- `DB.WAVE` = 20 s; planning card shows for the last `DB.PLAN` = 5 s at normal speed (no slow-mo, no skip).
- Building armor `DB.FORT` = 0.5: non-siege ship damage to structures and flagships is halved; siege ships
  are exempt (their `siege` multiplier applies instead).
- New station **Artillery Platform** (300 cr, max 2, `Sim.LIMIT`): triple-barrel artillery, 110–440 px,
  prefers siege ships then capitals, 120/66 splash every 7.5 s, PD mount. The AI builds one after 200 s.
- Idle-player match length now: Easy 8:12, Normal 13:03, Hard 9:35.

Roadmap item 2, Derelict Relays (done 2026-11-29, Godot only):
- Three neutral relays (`Sim.RELAY_SPOTS`): mid-lane (165,900), red-side flank (110,640), blue-side flank
  (410,1160). Ships (not fighters) within 150 px capture one in 16 s; an enemy-held one first reverts to
  neutral in 10 s; both sides present = contested, no progress. Not targetable, not part of the win condition.
- Each held relay: +1 fleet cap (`Sim.cap_of`, both sides) and +3 credits/s for the player.
- Drawn in `World._draw_ground` (capture zone, progress arc, contested pulse, owner beacon), minimap rings,
  HUD "Relays n/3" chip, toasts/intel on capture and loss. Art: station `derelict` (`nobuild:1`, hidden from
  the Build sheet). Sim test checks capture, +1 cap and revert.
- Idle-player match length with relays: Easy 10:26, Normal 11:24, Hard 11:05.

Web build (HTML playtest): export templates 4.7.2 (web + windows only) installed in
%APPDATA%/Godot/export_templates/4.7.2.stable. Preset "Web" (no threads, so any static server works;
`addons/*` excluded). Export: `godot --headless --path godot --export-release "Web" build/web/index.html`,
serve: `python -m http.server 8061 -d godot/build/web`, open http://localhost:8061. Verified in a browser:
no console errors. Fixed for the web: menu and HUD now re-snap to the full screen on resize.

Bugs / polish seen on real hardware:
- Build sheet needs scrolling at 720p to reach Lab / Relay / Outpost.
- Warp refuses with "Fleet full" and the sheet stays open; easy to miss why.
- Placement ghost's default spot sits tight against the Capital Yard / flagship bow.
- Tests leak ObjectDB instances at exit (harmless noise).
- `art/render.js` (HTML prototype) lacks the new painter shading; hull shapes are shared.

Not yet verified: mouse-wheel zoom, right/middle-drag and edge pan, audio mix, phone performance,
Windows and Android exports.

## Sprite revamp (done 2026-11-29)
Rules from research (Endless Sky / Starsector dev notes): silhouette first (no plain boxes, no dead-straight
outlines, use notches and negative space), a dark lower hull with lighter top decks stacked over it, detail
clustered around functional areas with calm plating between, big readable engine nacelles, portholes in rows
for scale, one asymmetric touch (mast, dish) on capitals.
- Painter (Godot only; `art/render.js` not updated): raised parts cast a short down-right shadow clipped to the
  hull, a light/dark bevel on every part, exhaust soot ahead of engines, fewer random decals, portholes in rows,
  slightly deeper `H` palette.
- Redone in `art/ships.js`: Bastion, Minotaur, Heimdall, Dominion, Tyrant, Halo, Hive, Paladin, Leviathan,
  Concordia (flagship), Warden, Aegis, Hornet, Sower; Vanguard got a canopy. Turret order kept everywhere;
  special-weapon muzzles unchanged. Left as they were (already read well): Wasp, Lancer, Prism, Wraith, Mender,
  Arc, Herald, Prospector, Builder. Stations: Light Dock (open bay slot, clamp arms, tanks, control tower),
  Heavy Dock (crane, pylons, bridge), Capital Yard (off-centre tower, weld cranes, tanks), Defense Platform
  (front armor); Gantry, Mining Dock, Lab, Relay, Outpost only got the new shading. Preview: `-- <name> @stations`.
- Turrets (painter `_turret`): overhead-light shading (lit flat roof, darker sloped sides, centered barrel
  highlight) so lighting is right at every heading; a distinct housing per type (battery wedge mantlet + ammo
  bustle, quad cheeks, artillery fume extractors, cannon angled turret, rail twin rails + glow gap, lance hex +
  focus rings, laser lensed dome, flak drum magazines, pd rotary cluster); hatches, vents, muzzle brakes, bores.
  Barrel lengths still match `DB.TL`. Preview: `ship_sheet.tscn -- <name> @turrets`.
- Hull plating: `_plating` draws an inset armor seam following each big deck's outline plus a few tinted panels.
- Readability kit: `BR(x,y,w,h)` in ships.js = bridge block with a lit windscreen (use on every crewed hull);
  the painter adds a recessed ring mount under every turret and baked engine bells with glowing throats;
  `World._flames` draws a white core, team plume, faint trail and halo, with an idle glow at zero thrust.
- Check hulls with `godot --path godot --resolution 1800x1000 res://tests/ship_sheet.tscn -- <name> id1 id2 ...`
  (big view + in-game size) → `godot/tests/out/ship_sheet_<name>.png`.

## Warp and experimentals (changed 2026-11-29, user's call: warp-in experimentals were unbalanced)
Warp Relay only drops Wraith pairs now. Heimdall (1800), Minotaur (2000) and Dominion (3000) are built at
the Experimental Gantry with Tyrant and Halo (90 s build, one experimental alive per team). Jump Drive
research is gone. The AI's Gantry picks one of the five at random. Changed in `art/` and the port.

## Roadmap (agreed direction, in this order)
Research-backed notes from Mechabellum, Battlevoid: Harbinger and Battlevoid: Sector Siege. Keep what
players loved and avoid their faults: power-creep unlocks, slow pacing, unfair random starts, repetitive
missions and clunky small-screen UI.

1. **Wave rounds + flagship damage.** A short planning beat between waves that shows what the enemy fields
   next, so you can retool, research or reposition. Ships that push all the way through damage the enemy
   flagship. Gives matches a clock and a comeback curve, and fixes the stall.
2. **Capturable mid-lane objectives** (derelict station/relay) that give income or a bonus while held.
3. **Salvage + flagship hardpoints** (Battlevoid): wrecks drop salvage that miners or Constructors tow home;
   it buys weapon modules for 4–6 visible flagship hardpoints (battery, flak, beam, missile pod, ion).
4. **Dock module slots:** sidegrades with trade-offs (armor, shield booster, range, cheap rebuilds), not power creep.
5. **Visible unit roles:** screen / screen-clear / carry tags and "beats / loses to" on build and retool cards.
6. **Sector campaign map** (Sector Siege): a small graph of 5–10-minute battles, each changing one rule
   (nebula weakens shields, asteroid-heavy lane, convoy escort, capture a derelict capital); captured
   systems grant perks.
7. Later: choose-one reinforcement cards every few waves, an after-wave damage breakdown, a ×1/×2 speed
   toggle that doesn't reset in combat, limited scouting, directional shields for capitals only.

Prototype core-loop changes (1–2) in whichever version is quicker to tune (HTML or Godot); the user is now
working in Godot, so prefer Godot unless they ask otherwise.

## Working style the user expects
- Research first; give a recommendation, not a survey.
- Show visuals (screenshots) of changes; the user judges by look and feel.
- Effects: subtle but readable, punchy, never over-flashy. Ships firm (no knockback or squish).
- Report honestly what was and wasn't tested.


## Siege rework (2026-11-30)
Siege ships (`def.siege`) ignore enemy ships completely (`_siege_target` only). They leave the formation rows
and take a firing spot from `_siege_slot`: in range of the nearest enemy structure but never ahead of their own
front line (melee ones may go 230 px past it to reach a base), and with nothing in reach they wait just behind
the front, exposed. They are distinct from artillery (Leviathan, Artillery Platform), which shoot ships.
- Auger (T2, 230): melee breaching drill, armored. Bombard (T2): mega plasma bolt. Breacher (T3): heavy mass
  driver. Anvil (capital): siege gun + 2 focus lasers. Sim test checks each type hurts a structure and never a
  ship. Idle-player match length: Easy 8:04, Normal 12:50, Hard 7:35.
New attacks (2026-11-30): photon torpedoes (energy, PD can't stop them), beam lasers (`lasbeam`), Condor
bombers (anti-capital, armored vs PD), 10 more research refits with `mods` / `wadd` in upgrades.

## Milestone A: captain's ship (done 2026-11-30)
- `Sim.captain`: the player's ship, a boosted Falchion hull (`_captain_def`: 3.5x hull, 2.5x shield, faster,
  +10% range). Click / tap empty space = `order_move` (docks and labs still open their sheets); weapons auto-fire
  at anything in range. Not in the formation, not counted against the fleet cap, keeps its own stats on research.
- Overdrive (Q / HUD button): 6 s of 1.7x fire rate + 50% shield surge, 30 s cooldown.
- **Permadeath** (user decision): if the captain dies the run ends in defeat (`Sim.lost_by = "captain"`).
  The menu's background battle runs without a captain (`Sim.new(diff, false)`).
- Camera follows the captain; any manual pan pauses it 3.5 s; Space recentres. Gold ring + dashed order line.
- Ally AI (`_ally_ai`) runs the player's research and dock retooling for free, mirroring the enemy AI; the player
  keeps Build and Warp. HUD chip "Your ship n%".
- Escorts: each siege ship gets 1-2 sticky escorts (`_assign_escorts`) placed ahead-left / ahead-right toward
  the enemy, at most half the fleet.
- Bombers release their payload from a short stand-off (more reliable vs point defense).
- Sim test now compile-checks every game script (a HUD parse error once slipped past the headless sims).
Next: milestone B (starmap prototype). Open question for the user: which hull classes to unlock in the
roguelite, and what perks/abilities.

## Battle-layer changes (2026-11-30)
- Ships stand firm: no idle bobbing, forward creep capped at 14 px, station-keeping damps drift at the slot.
- Research is the player's again (ally AI only retools docks). Both sides start with a small base; the enemy
  grows one structure about every 55 s from `Sim.AI_PLAN`.

## Milestone B: starmap prototype (done 2026-11-30)
`scripts/campaign/campaign.gd` (class `Campaign`, pure rules) + `scripts/campaign/starmap.gd` / `scenes/starmap.tscn`
(view). Start menu: "Campaign (starmap prototype)"; "Skirmish battle" is the old mode.
- Seeded 15-node graph in 7 columns: your Home (left), the enemy Capital (right, flagship + 5 structures).
  Allied and enemy station clusters and outposts are scattered through the middle (enemy odds rise toward
  the capital), plus resource, derelict, nebula and empty nodes.
- One jump or hold = one turn. Then: AI orders → border reinforcement → fleets move one node → battles →
  production → economy. Fleets show their next move as arrows.
- Production by turns (`build_turns`): T1 1, T2 2, T3 3, capital 4, experimental 6. AI shipyards build into
  garrisons; you recruit wingmen at allied shipyards (credits); ships finished while you're away wait there.
- AI: garrisons of 4+ send all but one ship to the nearest enemy node; enemy armada every 7 turns (grows);
  allied task force every 7 turns (offset); from turn 21 both strike the other's core. Each side fortifies
  the node an enemy fleet is heading for (defense platform every 3 turns, max 4) and pulls spare ships from
  safe garrisons to it.
- Battles auto-resolve (3 exchange rounds per turn, so strong bases hold for several turns = sieges).
  Captain: 2400 hull, armored (half damage), repairs 25%/turn at a quiet allied node; permadeath. Wingmen
  repair 30%/turn there; lost wingmen are gone. Salvage = 25% of enemy ship value when you fought.
- Win: capital levelled. Lose: home falls or captain dies.
- `tests/campaign_test.tscn`: 30 seeded runs with a scripted captain; current 10 wins / 13 losses /
  7 unfinished at 80 turns, average 65 turns. Too long; tune once a human has played (target 30–45).
Next: milestone C, entering a node starts a real battle (defend, siege, assist, intercept) instead of auto-resolve.

## Campaign restructure, Battlevoid-style loop (done 2026-11-30)
Researched Battlevoid: Harbinger (store gallery + Steam page): the starmap is an overlay opened from the battle
(STARMAP tab, Wait / Legend / Close); every jump drops you into a real-time battle in that node; reinforcements
and upgrades are bought inside the node; each jump is a turn for the galaxy; hostile fleets move with arrows.
Now in the game:
- Start menu "Campaign" starts a run at your home node, played live (`CampaignBridge.make_sim`): the node's real
  structures, flagships only where they exist (yours at home, the enemy's at the capital), allied and enemy
  fleets there, your captain and wingmen. `Sim.campaign` mode: no timed waves (shipyards build on turns),
  no base AI, no relays/overtime, build anywhere on your half (not at enemy-held nodes).
- In the node: Build, Research, Recruit (HUD button or click an allied dock: queues a wingman in that shipyard,
  1/2/3/4/6 turns by strength). Wingmen fly in formation around the captain (`Unit.wing`).
- Starmap overlay (`StarmapView`, Tab or the Starmap button; pauses the battle): teal hex grid, dotted lanes,
  node pads, fleets with next-move arrows, sieges. Warp to a neighbour = 1 turn: the battle state is written
  back (`write_back`: survivors with damage, structures, ownership, credits, research), the galaxy advances
  (your departed node auto-resolves; your new node is skipped because you play it live: `Campaign.live`), and
  the new node's battle is built. Wait = 1 turn in place; `sync` warps in finished ships and arriving fleets
  and removes ones that left, without reloading.
- Win: level the capital live (or via the campaign). Lose: captain dies (permadeath) or home falls.
- Skirmish (old mode) unchanged; the standalone starmap scene was removed.
- Tests: `campaign_live_test.tscn` (real node battles, recruit + wait, 4 warps, 3 seeds), plus sim_test and
  campaign_test. Hotkeys: Tab starmap (M stays mute).
Next: node variety (siege / defend / assist / intercept framing, missions like Battlevoid's), Engineering
(ship upgrades with salvage), pacing pass after the user plays.

## Battlevoid: Harbinger reference (watched on YouTube 2026-11-30: gameplay review aFKv7mQmPdQ and a
## mid-campaign let's-play ZpgkEA5Nggc; frames only, no audio)
- Run start: pick a command ship (hull / shield / speed / thrusters bars, e.g. "Light Assault Carrier") and a
  galaxy with a map preview.
- Battle HUD: STARMAP / ENGINEERING / FORMATION tabs top-left; pause / play / fast-forward top-right; two
  currencies (green tech points, grey scrap); a card per ship of yours on the left (hull bar, fighter count);
  red banners: "HOSTILE SHIP PRESENT!", "DESTROY SHIP!", "SECTOR CLEARED!", "JUMPING TO SECTOR: YJ-4346".
- Jumping is not instant: you pick a sector, the jump drive charges while the fight continues, then a
  hyperspace streak transit, then you drop into the new sector.
- Destroyed ships leave floating loot (scrap and green items) that your ships fly over to collect.
- Engineering: your hull shown as a grid of hex hardpoint slots; a Cargo Hold of found modules (turrets,
  items) and a jettison slot; drag modules onto slots; each turret has a stat panel (range, hull damage,
  shield damage, recharge, accuracy, burst) and 4-5 upgrade tiers bought with tech points.
- Battlestations (allied stations in a sector) have a shop: "Build new facility" (Bolter 200, Laser 250,
  Gatling 350, Shield Boost 350 scrap) and a Reinforcement panel of ships to add to your fleet.
- Starmap: fog of war (only explored and adjacent sectors visible, dark elsewhere), node colours (red hostile,
  gold neutral/resources, green missions, blue allied, grey empty/visited), hostile fleets with red arrows,
  a sector minimap, Jump / Legend / Missions / Close. Missions: deliver item, escort, eliminate, for rewards.

## Sol names, jump drive, fog of war, salvage (done 2026-11-30)
- Sector names are real solar-system bodies by distance: Earth (home); Luna/Mars/Phobos/Deimos; the asteroid
  belt (Ceres, Vesta, Pallas, Hygiea, Psyche); Jupiter and moons; Saturn and moons; Uranus/Neptune and moons;
  the enemy capital is one of Pluto, Eris, Sedna, Makemake.
- Jump drive: out of combat (no enemy ships, captain not hit for 6 s; `Main.in_combat`) the jump is instant;
  in combat choosing a sector charges the drive for `Main.JUMP_CHARGE` = 8 s while the battle
  continues (banner + cancellable countdown button), then a hyperspace transit (`TransitView`, 1.8 s), then
  you drop in. Banners: HOSTILE FLEET PRESENT!, ENEMY STRUCTURES IN SECTOR, ARRIVED: X, SECTOR CLEARED!.
- Fog of war: `Campaign.is_known` = visited sectors, their neighbours, and allied-held sectors. Unknown
  sectors draw as dark "?" markers with no fleets or details; the enemy capital's position is marked.
  Starmap keys: N cycles jumpable sectors, Enter charges the jump.
- Salvage: in campaign battles destroyed enemies drop a scrap crate (25% of their cost) and sometimes a tech
  crate (small 12%, medium 35%, capital 100%; 1-2 tech). Your captain and wingmen collect them by flying close
  (crates drift toward you within 90 px; they vanish after 45 s). Two currencies: scrap (credits) and tech
  (HUD chip; carried by the campaign). Tech has no use yet: Engineering is next.

## Choose your arrival point + fleet warp-in (done 2026-11-30)
- Starmap side panel has a sector minimap (`StarmapView.SectorPick`): what is known about the selected sector
  (structures, flagships, fleets by side) and a gold ARRIVAL marker; click to place it (default: your end).
- Jumping now carries the point (`Main.jump_at` → `CampaignBridge.make_sim(..., arrive)` → `Sim.warp_fleet_in`):
  the camera opens on it, a hyperspace tunnel forms, the captain drops out after 1.8 s, then each wingman,
  0.35 s apart, in formation around it. HUD shows "warping in" until then. Run start (home) does not warp.
- Arriving deep in a sector is a real choice: you can drop in behind the enemy line next to their structures.

## Sector backdrops + solar-system starmap + sparser map (done 2026-11-30)
- `scripts/art/planet.gd` (`PlanetPainter`): procedural bodies for 31 real names (Earth … Makemake) with styles
  (earth, mars, rock, jupiter bands, saturn rings, ice giants, io, europa cracks, haze, ice, pluto), lit from a
  given direction with a curved terminator. Used by both the battle backdrop and the starmap. `tests/planet_sheet.tscn`
  shows them all.
- `World.set_backdrop(name)`: each sector shows its own body at the lane edge (parallax, drawn upright through the
  rotated camera), a zone tint (inner, belt, Jupiter, Saturn, ice giants, Kuiper) and a sun glow that fades with
  distance. The nebula no longer has filament blotches or a baked planet, and is stretched past the lane (no edge).
- Starmap: the Sun glows off the left edge, an orbit arc runs through each column, the asteroid belt is dotted,
  the hex grid is fainter, and each node is its planet (owner ring around it).
- Map: 20 sectors in columns [1,3,4,4,4,3,1]. One or two bases per border column, middle columns mostly neutral
  (16% cluster, 16% outpost), and a middle base linked to another base becomes neutral, so there is open space
  between bases. campaign_test: 11 W / 17 L / 2 unfinished, avg 40 turns.

## Sector sizes, build anywhere, patrols, distress, formation warp-ins (done 2026-11-30)
- Lane length is per battle: `DB.H` is now a var set by `DB.set_lane(h)` (called from `Sim._init` with
  `cfg.lane`; skirmish stays 1800). Fleet lines (`DB.LINES`) and asteroid fields scale with it; base slots and
  flagships keep their distance from their own end via `DB.by(y)` (y measured from the blue end of the full lane).
  `Campaign.lane(id)`: sectors with structures are siege lanes (1440, -20%), open space is an arena (1050).
- Build anywhere: the "can't build at an enemy-held node" gate is gone. Mixed sectors keep a forward base:
  struct entries can carry `team`; use `Campaign.side_structs(n, team)` (fights, docks, mining, sync). If the
  owner's structures fall and the other side's remain, the sector flips to them.
- Red nodes are not always bases: enemy patrols (2-3 ships, garrison) sit in some open sectors (more toward the
  capital), plus a few allied pickets near home. Starmap shows them red with a PATROL tag (`Campaign.hostile_at`).
- Distress call (E / HUD button, once per turn, `Campaign.distress()` + `Main._distress()`): allied fleets in
  neighbouring sectors jump in (allied base garrisons leave one ship); each enemy fleet next door may hear it
  (35% garrison, 60% roaming) and jump in too.
- Every non-wing arrival (`Sim.spawn_group`) is placed straight onto its formation slot (`_place_in_formation`).
- Starmap arrival point is stored as a fraction of the target lane (`StarmapView.arrive_world()`).
- Tests: campaign_live_test adds lane and distress checks. campaign_test 12 W / 17 L / 1 unfinished, avg 40.5 turns.

## Engineering: refit your ship (done 2026-11-30)
- `scripts/campaign/engineering.gd` (class `Engineering`): 10 modules (weapons: kinetic battery, beam laser,
  photon launcher, flak, missile pod; utility: shield booster, armor plating, repair drones, point defense, jump
  capacitor), hardpoints `W_POINTS`/`U_POINTS` on the captain hull, hull tiers 1-5 paid in tech (2/4/6/9;
  +12% hull and shield each, +1 weapon slot at T3, +1 utility at T5, slightly bigger frame), cargo hold 3+tier.
  State lives in `Campaign.eng` ({tier, w, u, cargo}); start: empty slots, a kinetic battery in the hold.
- `Engineering.apply(def, hull, eng)` adds real turrets/launch tubes, so fitted weapons show on the sprite.
  `Sim._apply_captain` / `Sim.refit_captain(eng)` rebuild the captain in place (keeps hull/shield fraction).
- Modules come from salvage (3% small, 10% medium, 35% capital wrecks; `Sim.found` -> hold on write-back, sold
  for half if the hold is full) and the shop at any sector with allied structures (`Campaign.shop_here`).
- HUD "Refit" (K): icon-first sheet. Stat chips (hull, shield, armor, range, DPS per damage type with turret
  icons), hull tier tile + upgrade tile, slot tiles (click to unfit), cargo tiles (click to fit, $ to sell),
  shop tiles with prices. Names, descriptions and the fit preview are in tooltips. Refit is locked in combat.
- The captain now spawns at the first clear spot just behind the allied formation (`Sim._clear_spot`).
- campaign_live_test: engineering check. The auto-resolve still uses a flat CAPTAIN_FIRE (refit not counted).

## Icon-first HUD, click-to-interact, chaotic warp-ins (done 2026-11-30)
- `scripts/ui/glyph.gd` (class `Glyph`): drawn vector icons (front, boost, warp, refit, distress, recruit,
  starmap, research, build, push/hold/retreat, scrap, tech, fleet, ship, relay). `Hud._icon_btn` = glyph button
  with a tiny caption (hotkey on PC or a live value: cooldown, "sent", "2 ready"); names live in tooltips.
- Top chips use glyphs (no words). Build/Research/Warp/Recruit sheets are tile grids (icon + price/state).
  Starmap side panel: structure icons, fleet rows (glyph + count + ship icons + next hop), resources as glyphs.
- Battlevoid-style interaction (`Hud.interact_at`): click your ship = Refit, an allied dock = Recruit (campaign)
  / Retool (skirmish), a lab = Research, any other allied structure or your flagship = Refit shop, an enemy =
  attack (`Sim.order_attack` / `cap_focus`: your ship closes to 80% range and focuses it; clicking space
  clears it). PC hover shows a ring + one-word hint (`World.hover`).
- Campaign bottom bar is just Build (left) and Overdrive, Distress, Starmap (right). Stances, Front, Warp,
  Research and Recruit buttons only show in skirmish (hotkeys still work). The orange front line is hidden in
  the campaign.
- `Sim.warp_group(team, ships, mode)`: mid-battle arrivals drop by situation: own line when losing, otherwise
  midst / flank / behind the enemy line. Used by distress, Wait arrivals and live reinforcements
  (`Main._live_reinforcements`: every ~40 s of combat, enemies next door 35%, allies 20%, via
  `Campaign.pull_neighbor`). Banner names the drop ("ENEMY REINFORCEMENTS ON THE FLANK!").
- campaign_live_test adds drop and focus checks.

## Controlled chaos: battle director, hazards, aces, breaking capitals, events (done 2026-11-30)
- `scripts/game/director.gd` (class `Director`, campaign sims only; `Sim.director`): every 40-70 s (first after
  ~30 s) it may throw a surprise, weighted by the situation and held back while you're losing (blue/red power
  < 0.55): scavenger pirates (3-4 ships, third faction `"pirate"`, hostile to everyone, steal salvage), a
  derelict warship waking up (immobile pirate Paladin/Bastion at 45% hull), an enemy defector (joins your wing),
  an enemy capital on a flank, fighter squadrons (3 wasps per side in the midst). `quiet_for()` stops
  `Main._live_reinforcements` stacking on top. Arrival ambush: `schedule_ambush()` (15% on quiet arrivals).
- Pirate faction: `DB.TEAMS.pirate` (yellow-green), hulls baked for wasp/lancer/falchion/hornet/vanguard/
  paladin/bastion + all turrets; `Sim._init` adds safe pirate entries (ups, F, cap, tier, wcd, a dead flag).
  Pirates are never written back to the campaign.
- Sector hazards (`Campaign._hazard_for`, node `hazard`, shown on the starmap and as a banner on arrival):
  flare (inner planets: a band sweeps the lane every ~30 s, strips shields, -4% hull), rocks (belt: asteroids
  cross the lane and hit ships), gravity (gas giants: drift toward the planet side), ion (ice giants: 6 s
  storms, shields 0, range x0.78), nebula (range x0.82, purple haze), mines (derelict sectors: 12 old mines).
- Aces: 6% of enemy medium/large spawns get a name (`Sim.ACE_NAMES`), x1.6 hull, x1.4 shield, rank 3, gold
  tag. Killing one drops a module and 2 tech ("ACE DOWN"). Aces that survive or flee stay in their campaign
  fleet (`ace` key on ship entries) and come back.
- Capitals (size l) break down: <60% fires (drawn), <40% a turret knocked out (`wdis`) or engines hit
  (`sp_k` 0.55), <20% bridge hit (2.5 s stun). On death a reactor blast 0.75 s later hurts everything within
  ~120 px, any side (chain reactions), plus a 0.5 s slow-motion beat if it was on screen (`Sim.slowmo`).
- Morale: a side that drops below 35% of its peak power and 40% of the enemy's warps out (`Sim.flee`); the
  ships regroup in a neighbouring sector (`fled` -> write-back), aces included.
- Starmap event cards (`Hud.show_event`, `Main._sector_event`, 30% on quiet arrivals): distress beacon
  (rescue a wingman or a trap ambush), free trader (discount module, tech for scrap), anomaly (+2 tech or hull
  damage), defector (wingman, or a saboteur that explodes).
- Off-screen arrivals get an arrow at the screen edge (`Sim.callouts`). Debug builds: F9 = director acts now,
  F4 = cycle the sector hazard.
- Not done: wrecks that block shots (wreck pieces are visual only), broadside duels, fighters streaking past the
  camera. Tests: campaign_live_test director/morale/hazard checks; campaign_test 10 W / 18 L / 2 unfinished.

## Ship classes replace tiers; no hard counters (done 2026-11-30)
- `DB.CLASS` / `DB.ship_class(id)` / `DB.class_name_of(id)`: light (wasp, lancer, aegis, warden, wraith), medium
  (hornet, prism, mender, falchion, vanguard, herald, auger, bombard, breacher), large (bastion, hive, leviathan,
  paladin, anvil, condor), capital = the experimentals. Shipyard turns by class: 1/2/3/6.
- Removed: the T1/T2/T3 tiers (the "t3" research is hidden and can't be researched, research tier locks, HUD T3
  chip), the hard-counter target bias in `Sim.pick_target`, and "loses to" hints. Damage types stay.
- The captain's Engineering levels read "Mk I-V". `art/ships.js` still carries the old tier fields.
- campaign_test now 7 W / 19 L / 4 unfinished (large ships build in 3 turns instead of 4).
- Pending user review: Rust Clans pirate ships (Gnat, Jackal, Magpie, Torch, Scrap Mother, The Maw; bribe,
  hideouts) and the mission list (escort, hold the line, bounty, sabotage, rescue, recon, clan war, salvage).

## Rust Clans pirate faction + missions (done 2026-11-30)
- Six original pirate hulls in `art/ships.js` (+ stats in `art/game.js` U/COST, exported): gnat (light, scrap gun
  + `leech` shield drain), jackal (light, gun + `harpoon` tether: target `slow_t`, speed x0.6), magpie (medium,
  cutting laser, `scavenge`: eats wrecks/crates, +15% hull, +1 rank each), torch (medium, `flamer` plasma cone:
  burns `fire_t`, 6 hp/s; `rush`: dives support ships), scrapmother (large, drones + flak, `weld` heals pirates
  2%/s, drops junk mines every 8 s), maw (capital clan boss: `magnet` pulse strips all shields in 240 px,
  `grinder` eats a wreck to heal 20% every 15 s, `horn` calls 3 raiders every 40 s). Pirate hulls bake only in
  the pirate palette (`DB.SHADE_PIRATE`: rust and gunmetal); `tests/ship_sheet.tscn -- pirates gnat ...`.
- Wrecks: medium/large ships leave a dark hulk for 40 s (`Sim.wrecks`), salvaged by Magpies and the Maw.
- Bribe: click a pirate ship -> card: pay 40 scrap per pirate (+300 with the Maw) and `Sim.pirates_hired` makes
  them friendly to you (`Sim.hostile(a, b)` now decides who fights whom), or order an attack.
- Hideouts: 2 neutral middle sectors (`kind` "hideout", `hideout` flag, yellow-green ring on the starmap). In
  battle the Maw and four raiders wait at the far end (`Director.setup_hideout`); killing the Maw breaks it.
- Missions (`scripts/campaign/missions.gd`, class `Missions`): click an allied non-dock structure for the board
  (2 offers per base, refreshed every 6 turns, max 3 active). Types: escort (3 freighters cross the sector, need
  2; `Director.setup_convoy`, `Unit.convoy`), hold the line (an enemy fleet is sent; hold N turns -> new
  shipyard), bounty (named ace fleet; `Sim.aces_down` -> `camp.aces_killed`; reward the ace's Vanguard),
  sabotage (wipe a dock -> `camp.armada_skip`), rescue (reach a damaged Paladin -> it joins your wing), recon
  (visit 3 fogged sectors -> capital revealed), clan war (break a hideout), salvage (3 black-box crates).
  `Missions.tick` each turn, `Missions.check` after battles and once a second live (`CampaignBridge.live_update`);
  banners via `camp.news`. Starmap: gold diamonds on targets, active list in the side panel.
- Tests: campaign_live_test pirate + mission checks. campaign_test 7 W / 19 L / 4 unfinished (bot ignores missions).

## Big gameplay pass (done 2026-11-30)
- Recruiting: click an allied ship in the sector -> it joins your fleet at once (half its cost in minerals;
  Concordia free). Fleet panel (V / fleet button / click a dock): 8 formation slots around your ship
  (`Sim.WING_SLOTS`, `Unit.wslot`, saved as `slot` on wing entries); tap an empty slot, pick a ship (front slots
  take front-line hulls, flanks mid, rear back-line) and it warps in for minerals.
- Currencies: minerals (`credits`, mining) for recruits and warp-ins; salvage (`salvage`, wreck crates) for
  modules, bribes, traders, mission cash; tech for hull Mk; research points (`camp.rp`) from missions.
- Concordia = MCV. You start with one (escorted by an Aegis and a Lancer) and the "Escort the Concordia"
  mission. Click it -> Deploy (`Sim.deploy_mcv`, blocked while enemies or enemy structures are in the sector)
  -> a Citadel battlestation (new station `citadel`; HQs are drawn as Citadels too) claims the sector.
  Allied home makes a new escorted Concordia every 8 turns (sets out alone after 3 idle turns); the enemy
  capital sends escorted MCVs to open sectors (`Campaign._mcvs/_deploy/_open_sector`). Bases grow a
  structure every 3 turns (`_grow_bases`). You cannot build or research in the campaign (Build and lab hidden).
- Docks in the campaign: Dock (`heavydock`, light/medium) and Large Dock (`capyard`, large); `DOCK_BUILDS`,
  `CAMP_NAMES`. Missions reward docks (escort: Dock; hold the line: Large Dock) and research points.
- Research: click an allied Citadel/HQ -> spend RP on upgrades for you and allies (`Campaign.research`,
  `rp_cost`). The enemy researches every ~7 turns, faster with labs (`_enemy_research`, `enemy_ups`, sent to
  battles as `ups.red`); "Raid research lab" missions destroy a lab and push it back 5 turns.
- AI: idle fleets hunt foes within 2 jumps (`_hunt`); attackers in live battles don't hold back; defenders
  guard their structures (`Sim._guard_y`); docks warp in squads during fights (`Director._dock_squads`).
- Pirates travel: hideouts launch raids every 5 turns that move on the starmap (`TEAM_PIRATE` fleets,
  `_pirate_raids`, `_pirate_fights`) and enter battles from a lane edge; no more random pirate warp-ins.
- Director pacing beats: losing -> allied squad or a friendly large/capital ship (or nothing: time to fall
  back); winning big -> enemy capital or a wave; quiet -> an enemy wave or a derelict. Enemy waves drop into
  your back line or straight into the fight.
- Warp-ins by class (`Sim.warp_group` -> `pending_warps` -> `_update_warps`): warning banner + sound first,
  tunnel 1.2/1.8/3.0/4.5 s (light/medium/large/capital), arrival flash/ring/shake/boom scaled by class, large
  and capital arrivals announced. Ships still in the tunnel are written back to the campaign.
- Comms dialogue box (`scripts/ui/comms.gd`): portrait, speaker, typed line, queued; taunts, aces, ambushes,
  allied arrivals, sieges calling for help, pirates, the Maw, deploys, MCVs.
- New SFX (tools/gen_sfx.py): klaxon, raid_horn, warp_heavy, comms, deploy, mission_ok, mission_fail, alert.
- Art: pirates redesigned as converted civilian/industrial hulls (racing skiff, cargo shuttle, salvage tug,
  mining cutter, container freighter-carrier, ore hauler); fighters and bombers have real hulls
  (`fighter`, `bombercraft`); every ship shows scorch below 66% hull and breaches/fires below 33%.
- No orange ring around your ship; refit any time; new start menu.
- Tests: all three pass. campaign_test 8 W / 20 L / 2 unfinished (bot ignores missions, MCVs and research).

## Menu and UI polish (done 2026-11-30)
- Banners now time out every frame (they used to linger ~10x too long: the timer only ran on the 0.1 s tick)
  and fade; default 2.4 s.
- Tapping/clicking the world while a menu sheet is open just closes the sheet.
- Research (click an allied Citadel/HQ) is a readable list: picture, name, which ship and class (or
  fleet-wide), what it does, whether the enemy has it, and a Research button with the RP cost.
- Ship cards (`Hud._ship_card`): picture, name, class and role, flavour text, hull/shields/armor/speed/range
  and armaments coloured by damage type, with an action button. Used by the Fleet panel (tap a slot, tap a
  hull -> its card at the top -> "Warp in") and by recruiting (click an allied ship -> its card -> "Recruit").

## Escalation, siege waves, Nemesis, Old Ones (done 2026-11-30)
- Phases (`Campaign.phase()`): early < turn 8, mid < 18, late after; banner + sound on change; sent to battles
  as `cfg.phase` -> `Director.phase`. Director events come faster each phase; `Director.mixed(team, n)` builds
  squadrons that add large ships from mid game and capitals in late game.
- Mid/late sieges (`Director._siege_waves`): while both sides fight in a sector with structures, squadrons warp
  in every ~9-26 s alternating sides, big and small together. Battle chatter (`_chatter`, comms kinds
  `chatter_ally`/`chatter_enemy`, never crowds out real messages).
- Nemesis (`Campaign._nemesis`): from turn 10 an enemy commander (named ace on a Dominion + escorts) leaves the
  capital and moves toward your sector every turn; NEMESIS marker on the starmap (visible through fog), banner,
  comms and klaxon; killing it pays 300 salvage + 3 tech.
- Old Ones (team `old`, purple palette `SHADE_OLD`): at turn 12 a Terror Rift opens in an open sector (starmap
  marker + "Close the terror rift" mission). Every 8 turns (one at a time) a Void Kraken (`kraken`: tentacle
  `lash` x2 vs structures, `corrupt` pulse, brood drones) crawls out and drifts to the nearest sector with
  structures (never the two capitals), tears them down (900/turn) and leaves it "corrupted". In battle it goes
  for structures first (`Director._old_ai`); rift sectors have a `rift` station; destroying it closes the rift.
- New SFX `old_roar`. Tests: campaign_live_test escalation and Old One checks; campaign_test 4 W / 19 L / 7 unf.

## Square sectors, camera pans, colonies, bigger small ships (done 2026-11-30)
- Map width is per battle too (`DB.W`/`DB.CX` are vars; `DB.set_lane(h, w)`); campaign sectors are near-square
  (`Campaign.lane_w`: 1150 with structures, 1000 open; skirmish keeps 520). Base slots spread with the width and
  get a node-seeded offset (`Sim.slot_pos`); warp-ins, pirate raids and Old Ones pick random spots across the map.
  Zoom-out limit `DB.ZMIN` 0.5; the minimap follows the map's shape.
- Cinematic camera (`World.cine`, `Sim.cinematic`): pans to large/capital warp-ins, pirate raids and Old Ones
  (at most once per 8 s), then returns to your ship.
- Settings: "Cinematic camera pans", "Comms dialogue", "Battle chatter" (`Settings.cam_pans/comms_on/chatter`).
- Civilian colonies (team `civ`, 3 open sectors, "COLONY" on the starmap): habitats, a mining station and two
  freighters, friendly to you and prey for enemies, pirates and Old Ones. Click a colony structure: trade 60
  salvage for 120 minerals, or a volunteer ship once per turn when it's safe. Driving raiders off a threatened
  colony pays 150 salvage and 1 RP.
- Lancer redesigned (broad armored gunboat, side sponsons); Wasp, Aegis and Lancer scaled up so no small ship is
  under ~half a Falchion's footprint.
- campaign_test 3 W / 25 L / 2 unfinished (bot only).

## Warnings, two-turn jumps, hyperspace transit, living sprites (done 2026-11-30)
- Terror rifts form mostly in the middle columns and are announced 2 turns early (`Campaign.rift_plan`, turn
  10; opens turn 12). An Old One's next target is announced with the turns until it strikes (`warned`).
- Jumps reach sectors two away (`Campaign.jump_turns`, 2 turns; dashed teal ring on the starmap, button says
  the turns). `TransitView` shows your fleet (your ship + wingmen in formation) flying right through a
  hyperspace tunnel, longer for 2-turn jumps, white flash on drop-out.
- Void Kraken: mantle-only sprite without plating (painter skips panel lines for team `old`); eight live
  tentacles drawn in `World._tentacles` (travelling sway, glowing tips) and pulsing eyes.
- Structures breathe (`World._station_life`): Citadel rotating ring + pulsing core, swirling rift, pulsing
  dock bays and habitat lights, blinking marker lights from each station's `lights`.
- Debug builds: F6 spawns an Old One in the current sector.

## Handling, task groups, stations, hardpoints, formations (done 2026-11-30)
- Ship handling (`Sim.steer_ship`): hulls point where they go and hold heading when stopped (only `aimHull`
  ships swing to aim), turn rate capped by size (small 1.5, medium 0.75, large 0.3 rad/s; your ship x1.4) and
  needs way on; a keel term bleeds off sideways drift.
- Concordia task groups (allied fleets with `mcv`: Concordia + escorts) travel on their own; the run starts
  with one heading for the first open sector (the escort mission). In battle they keep their identity
  (`Unit.fleet_tag`, write-back keeps the group) and deploy automatically once their destination is clear
  (`Director.mcv_here`). Your fleet starts with a Lancer and an Aegis.
- Only stations are interactive in the campaign: click an allied Citadel or your HQ for the station hub
  (`Hud._build_station`: Missions / Shop / Research tabs). Docks and other structures do nothing.
- Refit is a bottom-bar button (K). Refit shows your ship with hardpoint buttons (`Hud.HardpointView`): tap
  a cargo module, then a highlighted hardpoint (`Engineering.fit_at`, swaps if occupied); tap a fitted
  hardpoint to unfit. Shop purchases go to the hold.
- Long press (hold 0.45 s) on any ship or structure: details card (`World.long_pressed`, `Hud.on_long`).
- Fleet panel: drag wingmen around your ship (`Hud.FormationView`, `Unit.woff`, saved as `off`); tap a "+" to
  warp a ship into that spot. Your fleet drops in from jumps holding its formation.
- Warp-ins are laid out by ship size in rows and nudged clear of ships already there; every ship leaving a
  sector (routs, Wait departures, convoys) warps out visibly (`Sim.warp_out`).

## Fixes and fleet selector (done 2026-11-30)
- Fixed: station hub crashed on mission rewards whose label wasn't mapped ("tech_delay" etc.).
- Station hub has a Defenses tab: order a Defense Platform or Artillery Platform (minerals), placed
  automatically near the station (max 4 of each per sector), built with the hologram assembly.
- Point defense fires at enemy ships within ~110 px when there's nothing to intercept (4 damage per bolt).
- Allied task-group ships (Concordia + escort, `fleet_tag >= 0`) are tinted light green and can't be
  recruited; standing-by allied ships stay blue and recruitable.
- Fleet panel: tap any empty spot around your ship (or a "+") -> selector with Light / Medium / Large tabs;
  the new ship warps into exactly that spot (`pick_off`).
- Class insignia glyphs (`rank_light` 1 chevron, `rank_medium` 2, `rank_large` 3, `rank_capital` star):
  on the class tabs, every selector tile and every ship card.

### Hull types, warp-out, allied task groups (2026-11-30)
- `DB.HULL` gives every ship a hull type + weight (`DB.hull_name`, e.g. "Heavy frigate"); `Glyph` draws `hull_<type>_<1..3>` icons
  (one silhouette per type, tier 1 outline / 2 filled / 3 armored + gold edge). Cards and fleet tiles use them.
- Warp-out: `Sim.warp_out` sets `leave_t`; the ship surges 0.7 s with ghost trails, then flashes out. Used by flee/retreat/chase.
- Allied task groups (fleet_tag units) bake as team `green`: grey hull with green accents (`DB.TASK_SHIPS`), no world tint.
  Tap one to hail it: it states its intent (`Campaign.intent` / `intent_text`). The starmap labels allied fleets
  DEPLOYING / CONCORDIA / SIEGE / ATTACK / REINFORCE / MOVING.
- Wingmen break formation (`Sim.wing_free`, Fleet panel toggle, kept on `Campaign.wing_free`): they chase foes near
  themselves or within 300 px of you (priority to your attackers when you were hit < 4 s ago), never further than 520 px from you.

### Devices, web hosting, station requests (2026-11-30)
- Screen fit: `Settings.auto_scale()` (laptop 1.0; phones ~1.45 from the short side in CSS px / dp) times the UI-size
  slider sets `content_scale_size`. `Settings.safe_insets()` pads the HUD for notches (native: display safe area;
  web: `window.cfSafe()` from the hosting page). Minimap width and the side sheet adapt to short screens; the
  starmap (1280x720 layout) scales down to fit. `CF_UI_AUTO=1.47` emulates a phone; `tests/device_shot.tscn` saves
  battle / fleet / station / requests / warp-in / map shots per device.
- Web hosting: export "Web", then `python godot/tools/pack_web.py` -> `build/webpub` (gzipped engine/pack as .wasm,
  fetch shim, inlined index.js), published as a private claude.ai artifact (https://claude.ai/artifact/D64Dh9EBdLPnSMYMJEAtNq).
- Expansion: no Concordia at start. The home station's board posts "Expansion: escort the Concordia"; accepting
  launches the task group (`Campaign.launch_concordia`) and warps it in live if you're home. A successful deploy (or a
  lost / expired one) reposts it (`expand_ready`).
- New Citadels post "Build <structure>" (`construct`) missions: guard the sector 2 turns with no enemy ships -> the
  structure is added. Accepting may draw a raid.
- Station Fleets tab: strike fleet (vs enemy fleets) / siege fleet (vs enemy bases), salvage, one per 4 turns per station.
- E opens Warp-in support: free distress call + paid squads (light / strike / heavy) that warp in as a green task
  group (`warp_group(..., tag)`), 45 s cooldown. Requested and support fleets keep green accents (fleet_tag).
- Aegis scale .92 -> 1.22.

### Arsenal: tiered weapons, weapon upgrades, new medium hulls and weapon stations (2026-11-30)
- Weapon families (Engineering modules; heavier ones need a bigger hull Mk): photon torpedo / medium (Mk2) / heavy
  (Mk3); plasma cannon / heavy (Mk3) / mega (Mk4); rail slug launcher / heavy piercing (Mk3); missile pod / heavy
  rack (Mk2) / warhead nuke (Mk4, area blast, PD can shoot it down); death ray (Mk5, thick magenta beam).
- Every fitted weapon takes 5 upgrade tracks (tech): multishot (+1 shot, max 2), reload (-12%/lv), range (+10%/lv,
  ship-wide max), hull damage (+20%/lv), shield damage (+20%/lv). `Engineering.UPG`, stored in `eng.up[id]`.
  Sim: `damage_w(w, ...)` applies a weapon's hk/sk; every damage call in `fire_weapon` goes through it; `w.ms` echoes
  the shot. Weapon params: photon `aoe/sz/sp`, megaplasma `bw/aoe`, cannon `pierce`, new types `nuke`, `deathray`.
- Medium hulls (Heavy Dock): Tempest (2x medium photon), Cinder (heavy plasma), Pike (piercing heavy rail),
  Harrier (6-cell missile racks). In director pools and allied task groups.
- Weapon stations (station Defenses tab, construction missions, `Sim.STATION_W`): Torpedo Bastion, Plasma Battery,
  Warhead Silo (max 1), Lance Spire death ray (max 1).
- `tests/arsenal_test.tscn` checks every new weapon type fires (`sim.shots_by`) and refit gating/upgrades apply.
- Scratchpad gotcha: never name an edit script `types.py` (it shadows Python's stdlib `types` via `import re`).

### Director set pieces: siege fleets and clashes (2026-11-30)
- `Director._ev_siege_fleet`: a named commander ("Commodore/Admiral/... <ace name>", an ace) warps in at the enemy's
  map edge with a large flagship and guard, then two more siege waves (Bombards/Breachers/Anvils + escorts) 7 s apart.
- `Director._ev_clash`: a big allied army and a slightly bigger enemy one warp in at opposite edges (`warp_group` mode
  "edge"), hold for 14 s (`Unit.hold_t/hold_p`, set from a ship dict's "hold"), then advance into each other.
- Both join the director's event pool once 150 s have passed since the last set piece (`big_t`); weights grow with phase.
  Debug keys: F7 siege fleet, F8 clash. Banners widen to fit long text.

### Battle lines, named allies, HUD trims (2026-11-30)
- Battle lines (`Sim.new_line` / `warp_line` / `_update_lines`, `Unit.line/line_off`): set-piece fleets warp in spread
  across the lane's full width in rows (large/capital ships at the back), hold, then advance as one at the slowest
  ship's pace (12-18 px/s), stop when the enemy is in range, wait for stragglers, and dissolve on reaching the far
  side. The clash is two lines edge to edge; the siege fleet is one line whose later waves fill the rear rows.
- Named allies: `Sim.ALLY_NAMES/ALLY_RANKS/ally_name()`. Allied capitals, half of allied squads, clash flagships,
  Concordia task groups, requested fleets and strike/heavy support squads are led by named officers (aces, blue name
  tags, "ally_ace" comms; hails use their name).
- HUD: the fleet-cap chip is hidden; the minimap toggles with the MAP side button or N (`Settings.minimap_on`, saved).
- Test gotcha: a parse error in a test script makes headless Godot sit idle instead of failing; check the log.

### A living war: war zones, war chatter, faces, assistance, relief, tactical pause (2026-11-30)
- War zone (`Director._ev_warzone`): you drop into a battle already raging, two bloodied battle lines locked
  mid-sector (`warp_line(..., instant)`), distant fighting beyond the lane (`_war_ambience`). On arrival in besieged
  sectors, often in enemy sectors (20%), sometimes anywhere (12%); also in the set-piece pool.
- War chatter (`Director._war_chatter`, fed by `Sim.deaths`): ship / large ship / ace / wingman / squadron losses
  (Fleet Command), big kills and enemy aces (named pilots), your hull critical, enemy commanders taunting your
  officers by name (with retorts). Large/capital arrivals boast (allies confident, enemies arrogant).
- Calls for help (`Director._assist` -> `Sim.assist` -> `main._assist`): a side at < 0.6 power that isn't retreating
  calls nearby campaign fleets (`pull_neighbor`); they warp in, or nobody comes.
- Relief (`main._relief`): when your sector is quiet and an allied sector within 2 jumps is under siege, most of the
  local allied squadron warps out and joins the defence there (campaign fleet at that node).
- Comms faces (`scripts/ui/portrait.gd`): pixel faces generated from the speaker's name (officers, helmeted pilots,
  enemy commanders, pirates, an eye for Old Ones); `user://portraits/<name>.png` overrides. The camera glances at
  speakers with a position (12 s cooldown, respects camera-pan setting).
- Tactical pause: II / Space freezes the battle; tap a ship for its details. Long-press details removed. MENU button
  (or Esc) opens the game menu. The attack hover is now a quiet corner bracket with no label.
- Bigger ships sooner: campaign phases at turns 6 / 14; director squads mix in medium/large ships from the start.
- Hulls never sit on structures (slots move to the footprint edge, ships are pushed out).

### Squad battle lines; phone loader fix (2026-12-01)
- `Director.army(team, lead, extra)`: phase-aware armies for clashes, war zones and siege fleets. Early war: thin
  lines of single ships; later: squads (medium + 2 lights, light trios, heavy pairs), large ships with their guard,
  late capitals. `Sim.warp_line` takes ship dicts or {"squad": [...]} items; squads fly as a wedge (`SQUAD_OFF`) in
  one place in the line; rows are packed by width.
- Web: "Maximum call stack size exceeded" reported on a phone. The page no longer replaces window.fetch: pack_web.py
  patches Godot's `loadFetch` to call `cfFetch` (which unpacks engine.wasm / pack.wasm with its own native fetch).
  If it persists on iPhone it is likely WebKit's WebAssembly stack limit (see WebKit bugs 201028 / 284752).

### Mobile battle rendering performance (2026-12-02)
- Baseline on Godot 4.7.2 GL Compatibility with Mesa llvmpipe/Xvfb: the rendered 12/32/48-ship profiles
  reported 530–1,377 average canvas draw calls, 3.8k–10.4k render objects, and CPU/GPU render time rising to
  about 36 ms in the heavy profile. This is a software-rendered Linux measurement, not phone/WebGL performance.
- Three-run median rendered p95 frame times (12/32/48 starting ships) were 34.72/55.30/67.07 ms before and
  35.42/54.59/68.30 ms after; median average draw calls were 538/1,047/1,346 before and 540/1,040/1,366
  after. These do not show a consistent frame-time or draw-call improvement on llvmpipe. In the 48-ship
  profile, the benchmark observed ~218 spark segments rendered through ~1.5 multiline batches per frame.
- The headless simulation benchmark's heavy-profile p95 moved from 4.121 to 4.072 ms (12 ships: 0.981→0.977;
  32 ships: 2.498→2.471). Treat these small CPU changes as directional only; the fixed-step workload varies
  as combat progresses. Three transient-array replacements per FX update were removed by in-place compaction.
- `FX.draw_over` now batches adjacent spark trails using reusable packed arrays and `draw_multiline_colors`;
  line endpoints, width, tint, alpha and additive layer are preserved. Other effect ordering and feedback are
  unchanged. `FX.update` compacts active waves, specials and novas in-place instead of allocating replacement
  arrays on every physics tick. Combat QA checks that expiry compaction preserves live effects and callbacks.
  The render benchmark reports starting/ending ship counts, peak active FX, spark segments/batches, and fails
  if the profiles no longer combine spark segments into fewer draw operations.
- No gameplay, roster, weapon, campaign, or balance data changed. Real phone/browser measurements remain required.

### Fleet refit UI polish (2026-12-02)
- Refit now labels installed equipment, available cargo and resulting stats separately; cargo selection previews stay visible with module names, descriptions and stat effects.
- Hardpoint hit targets are 56 logical pixels, selected modules highlight only compatible mounts, and successful fit/swap/unfit actions show a confirmation toast. Failed tier checks keep the module selected.
- Removed nested cargo scrolling in favor of the sheet's single scroll surface. Refit panels stack on compact viewports and return to a two-column workstation on wide viewports.
- Allied station module offers show names, category, tier, effect, description and salvage price without relying on hover tooltips. Purchase rules and equipment data remain unchanged.
- Added `./godot/dev.sh test refit`; its headless UI smoke test covers fit state, compatibility, confirmation, and the station-shop cargo flow. Xvfb screenshots were inspected at 1280×720, scaled 852×393 landscape, and compact 720×360 (stacked layout); actual-device touch/scroll feel, safe-area behavior and desktop mouse interaction remain manual checks.

### Strategic campaign integration from PR #3 (2026-12-03)
- Ported only missing behavior onto current main; the source PR was compared semantically, not merged. Main's existing strategic fleet movement, telegraphed armadas, campaign/skirmish separation, Android rendering settings, current six-suite QA matrix, adaptive/performance safeguards and recent refit layout remain in place. The Web workflow and browser harness were not changed.
- Campaign fleets now use doctrine-based point values and named force classifications. Both sides need at least 15 fleet points for a major-clash announcement; smaller forces remain patrol skirmishes. Doctrine templates and garrison splits retain minimum escorts for large hulls and capitals.
- Current sensors cover the player, allied stations and fleets plus one connected hop. Unknown sectors expose only fleet contact counts; historical discovery does not grant live coverage. Mission target names remain hidden outside known sectors.
- Reserve squadrons can be bought for credits only at an allied shipyard. One reserve can be staged at a time; it persists with campaign state and deploys as a tagged strategic fleet at its separately chosen map marker.
- Dormant capital hulks stay inert until explicitly investigated. Comms and arrival warnings identify contacts, and the reactor option activates a damaged hostile capital. Warp/recruit/fleet tiles now show compact hull-and-hardpoint previews; existing detailed refit UI remains intact.
- Distress calls no longer warp neighbor fleets directly into the live battle. Eligible nearby forces receive a one-hop strategic order, are telegraphed, and join only after the next strategic turn.
- Campaign saves use three manual slots, an autosave and three rolling checkpoints. Autosaves run during active campaign battles; start, sector-arrival, strategic-turn and menu transitions checkpoint. Tactical write-back precedes saves, campaign `RandomNumberGenerator.state` is serialized exactly, and loading reconstructs a non-live battle from the restored campaign state.
- Regression coverage was added for doctrine points/classification/escort cores, live sensors, reserve purchase/deployment, save/load and checkpoint rotation, campaign encounter classification, derelict activation/comms, and strategic distress arrival. Godot 4.7.2 headless QA does not validate the visual/touch/audio experience; manual save/reload, small-screen layout, real-device touch/audio, browser and device-performance checks remain outstanding.

### Ship movement, warp effects and siege presentation (2026-12-03)
- Ships retain their existing velocity through U-turns; heading changes no longer zero forward momentum. Formation slots are wider and a post-movement hull separation correction prevents units passing through one another.
- Ordinary scripted/spawned arrivals now call the class-scaled hyperspace tunnel effect used by reinforcements.
- Siege ships use 1.25× weapon range, allowing them to open fire earlier. The pulsing expanding siege muzzle rings were removed; the regular capital-style turret charge glow remains.
- The prologue siege now fields a larger escort force intended to beat the local guard squadron while the player can still intervene.
- Comms lines are assigned to the label immediately so pause state cannot leave an empty dialogue box.
- Automated QA and rendered playtesting have not yet run on this branch.


### 3 December — Fleet defense and audio follow-up

- Campaign garrisons retain a three-ship core before detachments form roaming fleets, helping prevent enemy bases from being left thinly defended.
- Disabled the continuous capital-ship presence hum. Combat, weapon, and event audio remain available.
- These additions are on PR #43 and still need CI and gameplay review.


### 3 December — Persistent sector battles

- Campaign re-entry now carries forward untagged pirate/event casualties and damage. Pirate nests do not recreate their initial guards after the sector has been written back.
- Colony civilian ships and stations persist their surviving state, positions and damage across warp-outs and re-entry.
- Siege ships no longer select civilian stations as structure targets.
- PR #43 includes these changes; automated checks and gameplay review remain pending.


### WebGL startup optimization follow-up (2026-12-03)
- PR #43 now lazily creates each sound's randomized stream on its first playback instead of loading every sound variant during the Audio autoload's `_ready()`. The unused capital-presence hum is no longer loaded.
- The first broad-garrison implementation caused the seeded campaign run test to exceed its unresolved-run threshold. It is being narrowed so enemy garrisons retain a three-ship core while allied light and medium detachments keep the prior one-ship core.
- The tutorial siege assertion now expects its reinforced seven-ship first wave.
- The Web export currently measures 39,514,754 bytes for `index.wasm` and 20,470,364 bytes for `index.pck` before GitHub Pages gzip. The action artifact ZIP was 29,866,803 bytes. These are from the PR #42 export; the browser-compressed transfer size and actual player-observed startup time have not been measured.
- Latest completed workflow before these refinements failed the campaign progression threshold and the outdated prologue count assertion. Current run: https://github.com/Waker12/concord-fleet/actions/runs/47023595965. Browser playtest, bundle-size comparison and startup timing remain required before claiming the optimization is complete.


## WebGL startup follow-up — 3 December 2026

- PR #43 is the active integration branch. Its last fully green head before atlas tuning was `6c822d349885d82a7f7d48a6f1309a38db13c4df`; all nine build/QA/preview jobs passed. PR #3 remains closed; no changes have been merged to `main`.
- Browser observation on the PR #43 preview: after the Godot splash, “Assembling fleet” lasted about 40 seconds before the start menu appeared. This is one desktop browser run; do not generalize to phones.
- Web/mobile atlas densities are now 1.8 hull / 5.0 turret / 1.2 rock (desktop unchanged), and the bake logs elapsed time. This change is pending CI and visual checks.
- Prior export at the green head: WASM 39,514,754 bytes, PCK 20,367,124 bytes, compressed workflow artifact 29,790,429 bytes. These file sizes do not establish actual network transfer or the new export size.
- GitHub Pages preview deploy can lag the workflow’s “Publish PR preview” job: the artifact was present on `gh-pages`, but the URL returned 404 until GitHub’s separate Pages deployment finished. Recheck the final PR preview after the deployment action.
- Remaining verification: final PR CI; compare new `[CF_ART] ... bake_ms` with baseline; visually inspect hull/rock sharpness; play the tutorial and confirm comms text; test mobile startup and memory. Browser movement/warp/combat visuals are not fully validated by headless QA.


## Latest browser validation — 3 December 2026

- The PR #43 preview initially showed an empty Earth Command box in an already-open tab. Reloading that cached tab fetched the newly published build; the opening dialogue text then rendered and remained visible while the prologue instruction paused the game.
- The comms panel now reserves 94 logical pixels of height; its text label has a 30-pixel minimum height and top alignment. The prologue flow test now guards both layout sizes. This test-only follow-up is on head `e72afbe96779f03ed412b3b825b2da3b43ddb462` and needs its own CI pass; the preceding code head `872cb75cbeab56bcfd3449a6a8b03d042dee821f` passed all nine jobs.
- Current preview runtime log on the tuned code head: art bake 6,306.9 ms; atlas estimate 11.9 MB, down from 14.6 MB. Desktop atlas settings are unchanged.
- Export at the same code head: WASM 39,514,754 bytes; PCK 20,367,620 bytes; workflow artifact ZIP 29,791,037 bytes. These do not establish actual compressed network transfer. Atlas tuning speeds the post-export bake/memory use, not those file sizes; actual network-size optimization remains open.
- PR #3 is closed without merge; PR #43 remains open against main. No production deploy or merge has been performed.

- Godot's Web export documentation lists GitHub Pages as providing gzip compression for WebAssembly and pack files. The repo's separate gzip-and-fetch shim is intended for hosts without server compression, so it is not applied to this Pages deployment. The browser's exact transferred byte counts are not available from the current in-app inspection surface.


## Current fleet-movement pass (2026-12-03)
- Main remains `b80375277372a016bdb76c2afcf35cecda9f5a63` (PR #44 merged). PR #3 is closed without merge; PR #43 was merged, followed by PR #44.
- PR #45, branch `agent/fleet/formation-movement-polish`, contains ship-turning thrust, low-speed patrol drift, wider class-aware fleet and siege spacing, compact centered warp squads, hidden hull layers until warp completion, larger desktop comms, and removal of map veterancy/name labels. Turrets remain on the crisp nearest-filter rendering layer.
- Automated verification passed on gameplay code head `dc780c6cacfc40c44924deb74fa080d26dd44bc2`: six QA suites, Web export and performance benchmark. The prologue regression also confirms that patrol warp-ins are delayed until completion and that the three ships remain at least 82 px apart.
- The preview files were published under `previews/pr-45` on `gh-pages`, but the first browser request still showed GitHub Pages 404. Retry the preview URL and visually inspect the tutorial opening, patrol/siege formation, desktop comms and turret sharpness before marking the visual pass done. Production main is not updated by PR #45 yet.


## Combat movement follow-up (2026-12-03)
- PR #46 now targets `main` and contains the PR #45 movement/formation changes plus the combat follow-up as one integration diff. PR #45 is therefore a stacked predecessor; avoid merging it separately if #46 is accepted.
- Attack lanes are anchored to each ship's assigned slot relative to its target (not the ship's continuously changing position), preventing the destination itself from orbiting as the ship approaches.
- Hull avoidance begins before contact. Deep-overlap recovery restores full class-aware clearance, uses mass-weighted positional correction, and removes inward relative velocity without elastic rebound.
- `godot/tests/sim_test.gd` covers target approach/firing-lane clearance and verifies collision resolution restores the full required gap without inward closing velocity.
- Current code head before this handover update: `d37855f419c3a85839fa84ff483c61a8ceb6bbdd`. Full six-suite Godot QA, Web export, benchmark, preview deployment and visual review remain pending. Do not merge until checks and visual review are complete.


### Follow-up: preserve tactical orders (2026-12-03)
- Added `_uses_combat_approach()` to ensure target pursuit does not override line/hold orders, fall-back, wing formation lock, flagship control or blue retreat stance.
- Extended `sim_test.gd` with a 20-second firing-station drift check and explicit tactical-order precedence assertions. Full clearance/inelastic collision and target-approach tests remain in place.
- A prior head passed six Godot suites, Web export, performance benchmark and Android export; browser playthrough was still running. These results do not certify the updated head. Re-run all workflows against the latest PR head before merging.


### Crossing-traffic regression (2026-12-03)
- `godot/tests/sim_test.gd` now drives two allied Vanguard hulls toward swapped crossing slots for 10 seconds and checks the pre-resolver minimum gap, so predictive avoidance itself is tested rather than relying only on overlap recovery.
- Re-run all workflows against the newest branch head; prior results do not validate this additional regression.


### Predictive passing lanes and braking refinement (2026-12-03)
- Replaced proximity-only separation with closest-approach prediction (1.8 s horizon), deterministic side-passing steering, and earlier braking. Cruise thrust is now suppressed when avoidance is active or stopping distance is near; station-keeping brakes inside the destination envelope.
- Combat regression now gives the attack run 20 seconds to reach weapon range, then measures a separate 20-second hold. Crossing traffic is checked before collision correction. Latest head still requires full CI and browser validation.


### Per-tick avoidance optimization (2026-12-03)
- Consolidated predictive collision avoidance from one O(n²) scan per ship into one pairwise pass per simulation tick, stored on `Ent.Unit`. The traffic regression now calls `_prepare_avoidance()` once per tick and verifies pre-resolver clearance.
- Skip a ship's active target pair while a safe combat approach is assigned, avoiding unnecessary detours around the intended firing target. A distance/reach broad phase reduces work on distant pairs.
- Prior browser QA passed with no JS/network errors, but its SwiftShader 48-ship sample reported 27.94 ms average Sim.update. Validate the optimized head with fresh full CI and browser render evidence before merge.


### Tactical subgroup split: engagement-envelope contacts only (2026-12-05, PR #95)
- `_split_engaged_line(id, rng)` now counts only hostile ships/stations ahead of the line anchor and within `max(rng * 1.35, 180)` when measuring the 320 px front spread. Previously every hostile in the sector counted, so one distant contact could split a line engaged with a single group.
- New regression `_test_engaged_line_ignores_distant_contacts()` (movement trace suite). Visual review of split wings in a real battle is still needed.


### Release finished battles: `Sim.dispose()` (2026-12-05)
- Root cause of the benchmark shutdown leaks (PR #97): RefCounted cycles kept every finished battle alive (director <-> sim, FX callbacks capturing the sim, ships/drones referencing each other, per-tick caches). `Sim.dispose()` breaks them; `main._release_sim()` calls it before any new battle replaces the old one; `tests/perf.gd` disposes each scenario.
- Evidence: per discarded battle 12-58 objects -> 0; verbose benchmark exit 1,196 -> 184 leaked instances (remaining: audio streams + one-time static caches at engine teardown). Regression in `sim_test.gd` (two disposed campaign battles must leave 0 objects, after a warm-up battle for lazy caches).
- A disposed sim must not be updated again. Anything new that stores Callables or Object references on the sim or entities is covered generically by `_drop_refs`.

### Web: cap phone pixel ratio at 2 (2026-12-05)
- `godot/export_presets.cfg` `html/head_include` overrides `window.devicePixelRatio` to at most 2 on phones/tablets before Godot starts; desktops unchanged. Reason: user-reported "WebGL context lost" on iPhone 15 / vivo V27; the canvas rendered at full DPR 3. Check `window.__cfPixelRatioCap` in a phone's console to confirm it applied. Physical-device confirmation still needed.


### Heimdall supercapital follow-through (2026-12-05, PR #105)
- Hull width is 87.9% of Dominion while length remains approximately equal; the single recessed positron muzzle and all twelve weapon/missile positions are retained.
- Positron is now 1,800 base / 24s cooldown with a 2.6s charge, 2.4s sweep and broader beam/damage corridor. FX and regression tests were extended for sweep coverage and cleanup.
- Final QA/platform verification and fresh in-game visual sign-off remain mandatory. The PR is not to be merged before those checks.
