# Concord Fleet

## 18 December 2026 — Campaign leftovers removed from `godot/`

- Follow-up to the archive below; `godot/` now carries only the tug-of-war skirmish.
- `Sim.campaign` (and `campaign_engagement` / `campaign_blue_points` / `campaign_red_points`) became `Sim.scenario`,
  the config-driven sandbox the tests build with `Sim.new(diff, captain, {...})`; the config key is `"scenario"`.
  Scenario structures and flagships use the skirmish slots and positions; `tutorial_aggressive` is now `aggressive`.
- Removed from `sim.gd` (3045 → 2685 lines): campaign base clusters and `CAMP_SLOTS`, the tutorial slot layout and
  sensor flag, salvage / loot / black boxes / wrecks, campaign ace rolls, Concordia sector claiming, recruit /
  defect / refit, director bookkeeping (convoy, rift, Old One, Maw, aces down, `deaths`), the `assist` signal and
  the pirate / Old One / civilian sim teams (no skirmish path spawned them once `director.gd` was archived).
- `deployment.gd` (806 → 679 lines): dropped the captain jump, wing reconcile, ledger write-back, `campaign_entry`,
  `cancel_group`, the director "scripted" and `tutorial_siege` options. `reconcile`, `cancel_tag` and
  `cancel_unless_local` stay (deployment tests use them).
- `world.gd` lost the loot, wreck and tutorial-waypoint drawing; the atlas no longer bakes civilian hulls (pirate
  and Old One hulls stay: the bestiary shows them). `comms.gd` keeps the four line sets the sim emits (`ace`,
  `ally_ace`, `big_arrive_ally`, `big_arrive_enemy`); `portrait.gd` only blue / red faces.
- Docs: HANDOVER.md and NEXT_SESSIONS.md rewritten around the skirmish; campaign tasks 3 and 18 removed from
  `copilot-task.yml`; README, Copilot instructions, agent workflow and docs no longer describe a campaign.
- Found, not changed: the skirmish `main.gd` never connected `sim.comms`, `announce`, `slowmo`, `cinematic` or
  `intel`, so the comms box and banners stay silent in a skirmish (listed as the next session).
- Tests (Windows, Godot 4.7.2): `dev.sh check`; combat, deployment, formation, movement, shipmove, bestiary and
  audio pass; a headless boot of `scenes/main.tscn` (menu → skirmish → restart → menu) logs no SCRIPT ERROR.

## 18 December 2026 — Solar campaign archived; the game is skirmish only

- Direction change from the user: drop the galaxy map / multi-system war and focus on the tug-of-war skirmish.
- Moved the campaign layer to `archive/campaign/` (ignored by Godot): starmap, transit, strategic turns and AI,
  missions, bridge, prologue, SaveManager autoload, battle director, their tests and docs, plus snapshots of the
  shared files as they were. `engineering.gd` moved to `scripts/game/` (the skirmish captain still uses it).
- `main.gd` (889 → 262 lines), `menus.gd` and `hud.gd` (2135 → 972 lines) are skirmish only: the start
  screen leads with "Start skirmish"; refit, fleet, missions, station hub, shop, distress and starmap UI are gone.
- Fixed a stale-HUD script error on returning to the main menu.
- Kept for a later cleanup: the sim's config-driven node-battle mode (tests use it as a sandbox), salvage and
  loot paths, pirate/Old One/civ teams.
- Tests: check, combat, deployment, formation, movement, shipmove, bestiary and audio pass; CI matrix drops the
  five archived suites.

## 5 December 2026 — Phone pixel-ratio cap shipped (#99)

PR #99 is merged to main as daf47b45dda943cb1d9f6c59fdb772859eff0283. Production workflow 47499535200 passed Web export, the QA suites, performance benchmark and GitHub Pages publishing. The cap exposes window.__cfPixelRatioCap for browser-console inspection. The iPhone 15/vivo V27 ratio examples in the PR were simulated user-agent checks; physical-device stability and sharpness still require the phone playtest checklist. This corrects the earlier open-PR status recorded when the checklist was first drafted.



## 5 December 2026 — Phone playtest checklist (documentation)

Added docs/PHONE_PLAYTEST_CHECKLIST.md, a repeatable manual checklist for the production Web build on iPhone 15 Safari and vivo V27 Chrome. It covers startup/loading, WebGL context-loss evidence, remote console inspection of window.__cfPixelRatioCap, touch controls, tactical pause, fleet combat movement and subgroup behaviour, audio quality, diagnostics/render benchmark and a per-device report form. PR #99 was still open when authored, so the pixel-ratio property may not yet exist on production. Documentation only; no physical-device test or listening/visual verification is claimed.

 — Development History

## 5 December 2026 — Ship readability proposals (documentation only)

Added `docs/SHIP_READABILITY_PROPOSALS.md` as a proposal for the visual scope of issues #37 and #38, whose work is consolidated under #57. It follows the authoritative `DB.CLASS` map (Light, Medium, Large, Capital), describes concrete candidate polygon edits in `art/ships.js` with before/after reasoning for representative hulls, and preserves IDs, stats, bounds, turret coordinates, engine data, faction colours, weapon-emitter colours and the current bake approach. The examples use existing D/H/P/T/V materials and existing polygon helpers. No source art, exported game data or painter code was changed. No before/after render or visual/device sign-off was performed. Status: proposal PR only; implementation requires approval.



## 5 December 2026 — Audio voice management passed CI (#102)

Final branch head `1f53739302e088bd1e4098f5ea7866b1fa9a087f` was validated in GitHub Actions run 47501478966. The final Git tree marks `godot/dev.sh` executable (mode 100755), and CI invoked `./godot/dev.sh check` and `./godot/dev.sh qa` directly from a fresh checkout without a chmod workaround. Check stages passed shell syntax, project import and GDScript parse smoke. All seven QA suites passed, including the audio burst test output `[AUDIO_VOICE] PASS: category caps, global cap, priority stealing, mobile budget, coalescing and impact cooldowns.` The dedicated audio scene still reports 115 ObjectDB instances and 20 resources in use at process exit; warnings are not suppressed and cleanup is not included in this PR. No local execution or human listening, browser-audio or device audio sign-off is claimed. Status: PR #102 open for Claude's integration review.



## 5 December 2026 — Audio voice management (PR pending)

Extended the existing pooled Audio autoload with bus/category voice ceilings (desktop/mobile: Weapons 10/5, SFX 7/4, UI 4/3, Ambience 3/2), preserving the existing global 20/10 and per-sound 4/2 limits. Category-level arbitration uses the existing priority ordering and oldest eligible voice as the tie-breaker; lower-priority cues cannot displace higher-priority voices. Mobile low-priority tokens are spent only when playback is accepted. Repeated events are coalesced by sound and 48 px spatial cell (flat events by sound), with a 45 ms minimum coalescing window and longer impact cooldowns for hull/shield/death/large-impact sounds. A periodic two-second cache sweep prevents the event-key dictionary growing indefinitely. The existing MIX table (sound list, buses, volume dB and pitch values) and PRIORITY map are unchanged. Added a headless audio burst test and wired it into the developer check/QA command and GitHub Actions. Status: implementation and regression committed on feature branch; Godot 4.7.2 CI pending. No human listening, browser audio or physical-device audio verification is claimed.



Last updated: 5 December 2026  
Repository: [Waker12/concord-fleet](https://github.com/Waker12/concord-fleet)  
Current engine: Godot 4.7.2, typed GDScript  
Current default branch: `main`

This document records the project's evolution from the original HTML prototype through the Godot port, the GitHub migration, the major feature and engineering milestones, and the current development direction. It combines the repository's commit/PR history with the project's maintained `HANDOVER.md` and recorded design decisions.

## 5 December 2026 — Heimdall supercapital hull and positron upgrade (PR #105 open)

Expanded Heimdall's authored and runtime hull laterally around its central spinal core. Its half-width is now 58.02 units versus Dominion's 66 (87.9%); length remains 173.2 units. The center spine and single recessed muzzle remain unchanged while shoulder decks, outer armor, side plating, engine placement, side hardpoints and missile launch points are proportionally moved outward. Runtime geometry retains 131 detail parts, four engines, twelve hardpoints and twelve missile positions.

Upgraded the spinal positron cannon from 520 base damage / 17s cooldown / 9-unit beam / 380 range to 1,800 base damage / 24s cooldown / 18-unit visual beam / 12-unit damage corridor / 440 range. The 2.6s charge and 2.4s firing cycle remain. Its damage type now uses the wave profile (1.2 shield and 1.2 hull multipliers); target armor still applies per damage tick and structures retain a 0.6 structure multiplier. Nominal base payload per cooldown rises from 30.6 to 75 damage per second before sweep coverage, armor and target modifiers (2.45x), while the longer cooldown and charge preserve counterplay.

The sweep now interpolates the angular path between damage ticks and uses a private target list, avoiding dropped coverage on quick turns and preventing mutation of the simulation's cached enemy list. Beam ticks catch up on delayed frames; effects use limited particle emission, bounded per-target impact cadence and owner/target lifecycle guards. Charge arcs and core illumination build progressively; the firing beam has a bright core, energy envelope, contained filaments and throttled impact disruption.

Added regression checks for the Dominion capital, three large ships swept across the beam, a tight formation and target/owner interruption cleanup, plus Bestiary width-ratio and length assertions. On PR head 053e0a5, all nine Godot/Web QA jobs passed, including combat, campaign progression, live strategic war, prologue, Bestiary, refit, movement, Web export and the simulation benchmark. The deterministic visual review gallery also passed and produced current-hull and combat-FX screenshots.

Latest simulation benchmark (Godot 4.7.2, CI Linux runner): 64-unit engagement p95 9.975ms / p99 10.403ms / max 11.319ms; 48-unit AI skirmish p95 10.037ms / max 14.013ms. Both recorded zero frames above 16.67ms. The combat test verified 2,080 total health+shield damage to a Dominion, 3,466 total damage across three large ships, all three large targets hit, all three clustered targets hit, and both target-loss and owner-death cleanup. The test process still emits ObjectDB/resource teardown warnings after RESULT PASS; track those separately and do not describe teardown as warning-free.

The Android APK build/sign/export and emulator launch workflow and the full browser playthrough were enabled for this PR and were still running when this history entry was written. Do not merge until those finish successfully and the latest gallery is reviewed at normal battle zoom and close-up.

## 5 December 2026 — Finished battles released from memory (benchmark leak root cause)

PR #97's verbose benchmark (1,196 ObjectDB instances leaked at exit) was traced to reference cycles that keep a finished battle alive: the director points back at its `Sim`, queued FX callbacks / beams / missile homing capture the sim and its ships, ships point at ships (targets, escorts, point-defense locks) and drones at their owners, and per-tick caches hold ship lists. Measured with `Performance.OBJECT_COUNT`: one discarded full-AI skirmish stranded 12 objects and each campaign battle 42–58, so the shipped game kept every previous battle in memory. New `Sim.dispose()` breaks those cycles generically (drops object/callback references on entities and the sim, replacing rather than mutating containers so shared DB data is untouched); `main.gd` calls it via `_release_sim()` whenever a battle is replaced, and the benchmark disposes each scenario. After the fix: 0 objects left per disposed battle; repeat benchmark scenarios show no growth once deferred frees run; verbose benchmark shutdown 184 leaked instances (was 1,196; RefCounted 830 → 54), timings unchanged. The remaining 184 are audio streams and one-time static caches released by engine teardown, not per-battle growth; an attempted audio `_exit_tree` cleanup had no effect and was not kept. Regression: `sim_test.gd` fails if two disposed campaign battles leave any object behind. Status: merged via PR #98 into main on 5 December 2026; physical-device memory impact remains unmeasured.

## 5 December 2026 — Mobile pixel-ratio cap for the Web build

The user reported "WebGL context lost, please reload page" on their phone (iPhone 15 / vivo V27). Nothing limited the Web canvas's device pixel ratio, so an iPhone 15 (DPR 3) rendered at its full 2556×1179 backing resolution. The Web export's `html/head_include` now caps `window.devicePixelRatio` at 2 on phones and tablets before the engine starts (about 2.25× fewer framebuffer pixels at DPR 3); desktops keep their native ratio, and `window.__cfPixelRatioCap` records the real and used values. Verified locally: the exported page carries the script and boots to the menu; the cap logic, run with simulated values, maps iPhone 15 3→2, vivo V27 2.75→2, and leaves a 2.5 DPR desktop and a 2.0 iPad unchanged. Not verified on a physical phone; whether this alone stops the context loss is unknown (memory retained across battles, fixed separately by `Sim.dispose()`, is the other suspect). Status: merged via PR #99 into main as daf47b45dda943cb1d9f6c59fdb772859eff0283; production deployment workflow 47499535200 passed. Physical-device validation remains outstanding.

PR #97's verbose benchmark (1,196 ObjectDB instances leaked at exit) was traced to reference cycles that keep a finished battle alive: the director points back at its `Sim`, queued FX callbacks / beams / missile homing capture the sim and its ships, ships point at ships (targets, escorts, point-defense locks) and drones at their owners, and per-tick caches hold ship lists. Measured with `Performance.OBJECT_COUNT`: one discarded full-AI skirmish stranded 12 objects and each campaign battle 42–58, so the shipped game kept every previous battle in memory. New `Sim.dispose()` breaks those cycles generically (drops object/callback references on entities and the sim, replacing rather than mutating containers so shared DB data is untouched); `main.gd` calls it via `_release_sim()` whenever a battle is replaced, and the benchmark disposes each scenario. After the fix: 0 objects left per disposed battle; repeat benchmark scenarios show no growth once deferred frees run; verbose benchmark shutdown 184 leaked instances (was 1,196; RefCounted 830 → 54), timings unchanged. The remaining 184 are audio streams and one-time static caches released by engine teardown, not per-battle growth; an attempted audio `_exit_tree` cleanup had no effect and was not kept. Regression: `sim_test.gd` fails if two disposed campaign battles leave any object behind. Status: merged via PR #98 into main on 5 December 2026; device memory impact remains unmeasured on a physical device.

## 5 December 2026 — Mobile pixel-ratio cap for the Web build

The user reported "WebGL context lost, please reload page" on their phone (iPhone 15 / vivo V27). Nothing limited the Web canvas's device pixel ratio, so an iPhone 15 (DPR 3) rendered at its full 2556×1179 backing resolution. The Web export's `html/head_include` now caps `window.devicePixelRatio` at 2 on phones and tablets before the engine starts (about 2.25× fewer framebuffer pixels at DPR 3); desktops keep their native ratio, and `window.__cfPixelRatioCap` records the real and used values. Verified locally: the exported page carries the script and boots to the menu; the cap logic, run with simulated values, maps iPhone 15 3→2, vivo V27 2.75→2, and leaves a 2.5 DPR desktop and a 2.0 iPad unchanged. Not verified on a physical phone; whether this alone stops the context loss is unknown (memory retained across battles, fixed separately by `Sim.dispose()`, is the other suspect). Status: merged via PR #99 into main as daf47b45dda943cb1d9f6c59fdb772859eff0283; production workflow 47499535200 passed. Physical-device validation remains outstanding.

## 5 December 2026 — Tactical battle-line subgroups (PR #95)

Engaged persistent battle lines of eight or more ships can split once into two independently anchored wings (at least four ships each) when the hostile contacts they face are spread at least 320 px across the lane. Review found the first version measured that spread across every hostile ship and station in the sector, so a single distant contact could fragment a line fighting one nearby group; a headless probe reproduced it (one Paladin 216 px away plus one Wasp 1,157 px away split an 8-ship line). The split now counts only contacts inside the line's own engagement envelope (ahead of the anchor and within `max(rng * 1.35, 180)`, the same rule `_update_lines` uses to decide engagement). Regression: `_test_engaged_line_ignores_distant_contacts()` in `godot/tests/movement_trace_test.gd`; the original wide-front test still splits into two lines of four. Verified locally with Godot 4.7.2 (`movement_trace_test.tscn`, 27 checks, exit 0) before push; merge status and CI are recorded in the PR. No visual or device review yet.

## 4 December 2026 — Evidence-led simulation hot-loop optimization (#36, PR pending)

Baseline captured on main commit `2756715b4bb5fbccc85a6e53854cb4aa83c0e12b` using Godot 4.7.2 CI: simulation p95 was 1.179 ms at 12 ships, 3.154 ms at 32 ships, and 5.262 ms at 48 ships. At 48 ships, formation assignment averaged 236.7 µs/call; target acquisition 8.30 µs/call; steering 10.96 µs/call; and inclusive unit update 72.42 µs/call. The previous fixture intentionally omitted normal-match AI.

A focused optimization pass is in progress: cache ordered per-team unit membership and the much smaller aura-provider subset for each simulation tick; reuse those lists for sensor, support, formation and AI scans; reduce repeated formation filtering by partitioning ships once; and use squared-distance rejection in target, relay and spawn-clearance checks. The benchmark now adds a 64-ship workload and a separate full-skirmish AI profile that exercises scheduled research, retooling, expansion and base growth. No AI cadence or gameplay events are dropped, and no ship-count reduction or outcome-affecting randomization is introduced. Status: PR #75 and PR #76 are merged on main. Their source branches passed standalone Godot/Web and browser-playthrough validation, but the exact reconciled merge SHA did not receive a separate workflow run. Full QA and browser playthrough on current main remain required before release. No real-device FPS improvement is claimed.

## 3 December 2026 — Seamless tactical view and cohesive fleet movement (PR #62 open)

PR #62 removes the cyan arena perimeter and corner brackets, fits the camera using the larger viewport-to-map ratio, and raises the zoom floor so the visible viewport remains inside the tactical battlefield. Ship-to-ship predictive avoidance and hull-overlap separation are removed entirely: units may cross and overlap without steering or collision impulses. Individual firing orbits, small per-ship advance offsets and idle fleet oscillation are removed; regular fleets hold their assigned slots while the shared formation controller advances the line and turrets continue firing. Battle-line ships remain in their assigned line while engaging. Tutorial escorts now hold around the player, and tutorial enemy waves deploy as sorted battle lines to avoid repeated slot reshuffling during staggered warp-ins. Regression coverage was added for camera bounds, coordinated line advance, firing from formation and ship pass-through. Status: PR open; Godot QA and browser/device visual verification pending.

## 3 December 2026 — Symmetric outgunned hold doctrine (PR pending)

Both blue and red fleets now assess available frontline strength using surviving, non-withdrawing ships that have completed warp-in. A fleet holds its line when its available strength falls below 70% of the opposing fleet, and resumes its advance only after reaching 80% strength. This hysteresis prevents rapid attack/hold switching. While holding, ships continue firing at targets within weapon range but do not break formation to pursue; wing escorts stay with their formation, and siege ships do not rush ahead to firing positions. The prior red-campaign-attacker exception was removed. Production and existing strategic reinforcement systems remain responsible for bringing in additional ships; arriving ships count once they are combat-ready. Simulation tests cover both factions, the campaign attacker case, the hold/resume thresholds and reinforcement recovery.

## 3 December 2026 — Minimap removal, strict camera bounds and ship pass-through (PR #49 pending)

The battle minimap was removed from the HUD, its toggle and hotkey were retired, and its settings key and drawing script were deleted. The camera now clamps the full visible viewport to the battlefield rectangle, centring on an axis when the viewport is larger than that map dimension. Ship-to-ship predictive avoidance and overlap correction were removed so crossing ships no longer reroute, brake or push each other apart; structure avoidance remains intact. The regression test now verifies that overlapping ship hulls are not forcibly separated.

Combat-movement research reviewed NEBULOUS: Fleet Command's class-dependent acceleration, lateral thrust and turn inertia, plus Homeworld's deliberate capital-ship manoeuvres and formation positioning. The current pass preserves the existing movement model while removing artificial traffic avoidance; further attack-run and strafing tuning remains subject to visual playtesting.

Weapon engagement ranges were also rebalanced by hull class in the source data and regenerated Godot data: light ships now sit around 160–190 px, ordinary medium ships mostly around 190–380 px, and large ships generally around 240–520 px. Close-range specialists (such as Torch and Auger) retain their short-range roles, while dedicated siege craft receive longer standoff distances: Bombard 400 px base (500 px after the existing siege modifier), Breacher 480 px (600 px effective), and Anvil 440 px (550 px effective). Leviathan's artillery range is 520 px. Regression tests cover the size hierarchy and effective siege ranges. Merged in PR #49 on 3 December 2026; Android APK and Web build workflows passed on the merged head.

## 3 December 2026 — Heavy defense platforms, named vessels and tutorial siege (pending review)

Defense platforms now fire a 150-damage heavy-battery volley on a 6-second cooldown with 20 px splash, instead of the former 60-damage / 8.4-second shot. The tutorial now creates a fortified allied base with a light dock, mining dock, lab, defense platform and capital yard. Allied patrol forces switch to Push when hostiles arrive. Named vessels are distinct from their commanders: the tutorial Anvil is **The Eternity**, commanded by Admiral Kessa Vorn. Rare campaign variants can also appear on Breacher (**Light Eater**), Bastion (**Spirit of Fire**), Leviathan (**Worldbreaker**), Bombard (**Oathkeeper**) and Condor (**The Long Watch**). These retain their normal hull classes, gain a 180 px allied fire-rate aura and +30% hull / +20% shields, and receive separately named commanders. Inspection shows vessel and commander identities separately. Prologue tests cover the base, defense damage tier, allied stance and named-vessel data. Status: implementation committed; CI and visual verification pending.

## How to read this history

### 3 December 2026 — Tutorial cinematic and presentation polish (pending review)

A focused change is in progress for the Godot tutorial: the player ship visibly warps in at the opening, tutorial instructions no longer freeze the battle, comms appear along the bottom and type at a natural pace, scripted enemy fleets use staged battle-line warp-ins, objective indicators point toward actual targets, turret textures render with a crisp filter, and warp effects scale by hull size. This entry remains pending until the pull request and its checks are reviewed.

- **Implemented / merged** means the change is present on `main` or was part of the documented pre-GitHub project.
- **Open / pending** means it is not yet integrated into `main`.
- **Design decision** records an agreed direction; it does not imply the feature has already been built.
- GitHub was created on 1 December 2026. The earlier 29–30 November entries are reconstructed from the project's handover and commit history, not from a separate GitHub issue/PR trail.
- CI and headless QA prove only the checks they actually run. They do not prove touch feel, audio quality, browser compatibility on every device, or a successful Android launch on a physical phone.

---

## 1. Before and during the GitHub port

### 29 November 2026 — Original HTML prototype and initial Godot port

The project began as a playable HTML/JavaScript space tug-of-war RTS prototype. The `art/` directory remained the source of truth for ship definitions, stats, costs, upgrades, rendering recipes, effects and synthesized sound recipes.

The Godot 4.7.2 port brought the prototype into a native game architecture while preserving the HTML data pipeline:

- 24 ship designs, seven refit variants and nine stations.
- Fixed-step combat simulation, ship AI, formations, inertia-based steering, targeting and free placement.
- Polygon hulls baked into atlases, with separate turret rendering and layered battlefield drawing.
- Projectiles, weapon effects, shields, explosions, warp-ins and synthesized sound effects.
- Research/refit upgrades, construction, resources, victory/defeat conditions, menus and settings.
- Landscape-first presentation for phone and PC.

Early gameplay work addressed match resolution and siege warfare: victory requires destroying the enemy flagship and all enemy structures; siege weapons specialize in attacking structures; structures gained protection from ordinary ship damage; an artillery platform and overtime pressure were introduced. Derelict relays added neutral objectives, fleet-cap benefits and resource income.

The ship-art pass established the visual language: readable silhouettes, layered hull plating, functional detail, strong engines, restrained lighting and distinctive capital-ship profiles.

### 30 November 2026 — From skirmish battles to a living war

The design moved beyond isolated lane battles:

- Named commanders and allied officers.
- Large set-piece clashes and siege fleets arranged in battle lines.
- War zones that begin with two forces already engaged.
- Dynamic battle chatter based on losses, kills, critical damage and commander encounters.
- Assistance calls that can draw nearby campaign forces into a battle.
- Relief task forces that can leave a quiet sector to help an allied sector under siege.
- Comms portraits, tactical pause, minimap controls and improved handling of large ships.
- Bigger ships and more substantial formations appear as the campaign progresses.

This established the idea that the player enters battles taking place within a wider conflict.

### 1 December 2026 — Strategic fleet movement and GitHub foundation

The project added a strategic starmap layer with fleets moving between connected nodes, staged deployments, visible routes and telegraphed movements. Battle lines and squad-based formations scale with the campaign's war phase.

The GitHub repository was created on 1 December. Its initial engineering work established:

- GitHub Pages deployment for the exported Web build.
- Godot 4.7.2 Web export automation.
- Mobile WebGL memory diagnostics and rendering safeguards.
- A clearer README, handover documentation and repository rules for coordinated agent work.

**PR #1 — Improve mobile WebGL memory usage and diagnostics**  
Merged 1 December. Added render-resolution/device-pixel-ratio limits, a byte-budgeted browser canvas cache, lower-cost mobile asset baking, reduced-resolution nebula rendering, limits for cosmetic effects, a diagnostics overlay and the initial Godot Web build/deployment workflow.

---

## 2. GitHub development chronology

### 1 December — Browser deployment and strategic campaign foundations

The Web build became available through GitHub Pages. The repository gained repeatable export and deployment automation, and the mobile renderer gained diagnostics rather than relying only on visual guesses.

The strategic-war work was developed in parallel. The initial browser playthrough harness was proposed to test an exported build in Chromium and record browser evidence.

**PR #2 — Add rendered browser playthrough harness**  
Opened 1 December; still open in the latest audit. It is intended to automate an actual browser playthrough rather than only exporting the project. Do not treat it as merged.

**PR #3 — Make campaign warfare strategic and telegraphed**  
Opened 1 December; still open in the latest audit. This became the large source branch for strategic warfare features. It accumulated substantial work on fleet movement, doctrine, staged deployments, reserves, sensors, distress response and campaign persistence. It was not merged wholesale. Some of its functionality was selectively integrated later through PR #41.

### 2 December — Campaign experience, visuals and player progression

This was the project's largest burst of feature development.

**Tutorial and campaign opening**
- Improved prologue objective guidance and waypoint prompts.
- Added an authored opening sequence with dialogue and controlled tutorial progression.
- Added the ability to skip the guided tutorial and enter the standard campaign.
- Isolated the scripted prologue simulation from the normal campaign lifecycle.
- Added regression tests for the prologue flow and its acknowledgement/pause behavior.

**Ship presentation and damage**
- Added progressive physical hull destruction rather than relying only on scorch marks.
- Improved capital bridge-hit lighting and directional weapon-impact feedback.
- Added more readable shield collapse, capital breaches and siege-charge effects.
- Added fire-lit smoke and improved station details, glow spill and radar pulses.
- Reworked several major hulls and improved the ship bestiary/codex.

**Bestiary and ship previews**
- Added an in-game ship bestiary with class-filtered catalogue cards.
- Generated hull renders and combat preview clips from the actual Godot renderer.
- Added attack, shield and damage-state previews, refit selectors and roster navigation.
- Added regression coverage for the bestiary UI and ship roster.
- Merged PR #4 and PR #5 for the bestiary/renderer and generated artwork.

**Campaign systems and progression**
- Added strategic fleet staging, doctrine-based composition and named force deployments.
- Made major campaign encounters emerge from strategic fleet movement rather than random tactical timers.
- Added route visibility, arrival estimates, relief status and more reliable fleet lifecycle handling.
- Improved campaign research progression and redesigned refit as a dedicated workstation.
- Added mission brief and faction corrections, clearer bounty objectives and automatic salvage recovery after a sector is cleared.
- Improved touch formation dragging and cleaned up obsolete recruitment/fleet controls.

**Relevant merged PRs**
- **#4 — Merge ship bestiary, renderer and campaign updates.**
- **#5 — Add generated Godot bestiary artwork.**
- **#6 — Improve capital bridge-hit lighting.**
- **#7 — Add progressive physical hull destruction.**
- **#8 — Improve prologue objective guidance.**
- **#9 — Automatically collect salvage after sector clear.**
- **#10 — Overhaul tutorial guidance, pacing and ship handling.**
- **#11 — Prevent overlapping tactical and battle-line warp-ins.**
- **#13 — Make campaign battles emerge from strategic fleet movement.**

PR #12 was a test adjustment for fleet-size variation and was closed without merging; it should not be counted as a shipped feature.

### 2 December — Automated QA and development acceleration

As the project grew, the workflow shifted from relying on manual inspection to repeatable automated validation.

The repository gained:
- A local developer toolkit for import/check, focused test suites, full QA and benchmarks.
- Seeded/replayable campaign runs.
- Better parser and script-load diagnostics.
- A broader headless QA suite covering combat, campaign progression, strategic warfare, prologue and bestiary/refit UI.
- Better failure summaries from CI.
- Parallel QA jobs and cached Godot setup.
- Explicit branch/worktree ownership rules for coding agents.

**PR #20 — Add guarded Copilot CLI coding automation**  
Merged 2 December. Added a controlled workflow to dispatch approved GitHub Copilot coding tasks from issues/comments, publish the resulting branch/PR and validate the output. This was designed to let the project use multiple focused coding/QA tasks without letting agents freely overwrite the integration branch.

### 2 December — Mobile performance and combat audio

Real-device/browser testing exposed severe frame-rate drops and overlapping/choppy combat sound under larger battles. The response was to measure individual costs and put central safeguards in place.

**Performance work**
- **PR #23 — Copilot: Optimize mobile battle performance.** Merged.
- **PR #25 — Add adaptive Battle Performance Manager.** Merged.
- The performance manager monitors frame time and applies presentation-quality levels with hysteresis, rather than allowing every effect system to make unrelated quality decisions.
- FX batching and in-place effect-array compaction reduced avoidable render operations and per-frame allocations.
- Cosmetic work was reduced on mobile where it was expensive but did not affect combat outcomes.

**Audio work**
- **PR #24 — Fix mobile combat audio overload.** Merged.
- Added voice limits and priority-aware voice handling for mobile/Web so routine weapon sounds cannot overwhelm critical cues.
- **PR #33 — Throttle cross-weapon mobile audio overload.** Merged.
- Added a shared token-bucket budget across low-priority weapon and routine sound effects, plus a cap on simultaneous low-priority voices. High-priority combat cues are kept outside that low-priority budget.

**Measurement work**
- **PR #31 — Combine browser frame diagnostics with FX batching benchmark.** Merged.
- Added browser animation-frame cadence measurements, device/browser metadata and separate simulation/render measurements.
- **PR #34 — Instrument real campaign battle frame costs.** Merged.
- Added per-render-layer CPU timing and campaign simulation timing to the diagnostics overlay.

The key engineering conclusion was that simulation CPU time alone does not explain the poor phone experience. Rendering, browser cadence, draw calls, effect volume and audio voice pressure must be measured separately.

### 2 December — Usability and combat controls

Several smaller changes improved the in-battle interface without changing core balance:

- **PR #28 — Add 1.5× battle speed toggle.** Merged. Added an in-game 1×/1.5× speed control and desktop shortcut.
- **PR #29 — Remove round and countdown from top HUD bar.** Merged. Removed those presentation elements while leaving simulation timing intact.
- **PR #30 — Integrate fleet refit UI improvements on current main.** Merged. Improved installed-equipment/cargo separation, hardpoint compatibility feedback, stat previews, confirmation messages, compact-screen layout and allied module-shop information.

PR #27 was an earlier draft for refit UI work and was closed without merging after the work was integrated through PR #30. PR #26 was similarly superseded by the merged adaptive performance work in PR #25. PR #22's browser diagnostics work was superseded by the combined PR #31.

### 2–3 December — Android export pipeline

The project moved from Web-only distribution toward an Android ARM64 debug APK pipeline.

Commits added:
- Android ARM64 debug APK export.
- Android SDK setup corrections in CI.
- ETC2 texture import and ETC2/ASTC rendering settings.

A successful APK build is not the same as a verified Android launch. The user reported that an APK displayed the Godot logo and then closed. That remains a separate runtime issue until a device logcat trace or equivalent crash evidence confirms the cause.

### 3 December — Strategic campaign integration

**PR #41 — Integrate strategic campaign systems onto current main**  
Merged 3 December by squash merge. Merge commit: `998f9df132f65743da4eb1ecebe014b51836c8f9`.

PR #41 selectively ported strategic campaign functionality from PR #3 onto the current `main`, preserving newer work already on main rather than merging the old branch wholesale.

Integrated features include:
- Doctrine-based fleet-point values and force classifications.
- A 15-FP threshold for announcing a major clash; smaller forces remain patrol skirmishes.
- Doctrine templates and garrison splits that preserve escorts for large and capital ships.
- One-hop live sensor coverage from the player, allied fleets and allied-held stations.
- Reserve squadrons purchasable at allied shipyards, staged one at a time and deployed as visible strategic fleets.
- Improved derelict-capital investigation, comms and arrival warnings.
- Distress calls that issue strategic reinforcement orders; nearby fleets are telegraphed and arrive on the next strategic turn rather than warping directly into the active battle.
- Three manual save slots, autosave and rolling checkpoints.
- Tactical state write-back before saves and exact campaign RNG-state serialization.
- Regression coverage for doctrine, sensors, reserves, save/load, checkpoints, derelicts and distress response.

The PR's nine CI jobs passed, including Web export, live campaign/strategic-war QA, simulation performance, refit UI, campaign progression, bestiary, prologue, combat regression and PR preview deployment.

**Important:** this does not establish that every feature from PR #3 is integrated. PR #3 remains open pending a feature-parity audit.

---

## 3. Major systems now present

This is a high-level inventory, not a claim that every system has been exhaustively tested on physical devices.

### Combat and simulation
- Fixed-step combat simulation with ship AI, formations, targeting, inertia steering and tactical controls.
- Ship classes ranging from small craft to large and capital ships.
- Weapons, projectiles, shields, special abilities, damage states, hull breaches, explosions and warp-in effects.
- Siege ships and structure-focused combat.
- Named officers, battle lines, set-piece clashes, war zones and dynamic battle chatter.
- Automatic resolution for strategic battles away from the player, with detailed tactical battles when the player is involved.

### Campaign and galaxy
- Starmap nodes and connected routes.
- Strategic fleets, movement, staging, doctrine and telegraphed deployments.
- Allied and enemy factions, shipyards, construction, missions, research and resources.
- Derelicts, distress calls, reinforcements, reserve squadrons and sensor coverage.
- Campaign save slots, autosave, checkpoints and deterministic RNG restoration.

### Player progression and customization
- Player flagship and recruited/private wing.
- Salvage, credits, research points and mission rewards.
- Engineering/refit workstation, hardpoints, equipment compatibility and stat previews.
- Allied module shop and ship previews.
- Research and refit progression tied to existing equipment systems.

### Presentation and usability
- Godot-rendered hull art, turrets, station detail and generated bestiary assets.
- Landscape UI for phone and PC.
- Tutorial/prologue, comms portraits, minimap and tactical pause.
- 1.5× battle speed.
- Mobile rendering quality governor and performance diagnostics.
- Mobile/Web audio concurrency and priority controls.

### Build, deployment and QA
- Godot 4.7.2 Web export through GitHub Actions.
- GitHub Pages deployment and isolated PR previews.
- Local developer toolkit and multi-suite headless QA.
- Browser render benchmark and downloadable JSON report.
- Android ARM64 debug APK build workflow.
- Guarded Copilot CLI task automation and documented agent handoff rules.

---

## 4. Product direction decisions

The design has evolved. These are the current agreed direction, not all completed features.

### Earlier direction
The initial Godot port was a lane-based tug-of-war RTS. The 30 November direction moved toward a Battlevoid-style captain experience connected to a sector map, with an allied AI managing larger forces and the player commanding one upgradeable ship plus wingmen.

### Current direction — independent elite commander in a living galaxy
The latest design discussion refined the role further:

- The player is an independent elite commander with a personal flagship and a small, capable squadron.
- Allied and enemy commanders run their own war. They move fleets, build forces, develop technology, attack, defend, win and lose without requiring the player to direct every action.
- The player influences the wider conflict through operations, technology recovery, strategic intervention and broad orders to allied fleets.
- The player may direct an allied fleet to attack, defend, reinforce or hold a node; the allied commander handles routing, staging and tactical execution.
- Technology assistance should reuse the existing Engineering/refit and ship-class unlock systems. It should enable real equipment refits on eligible ships and unlock larger ship classes at allied shipyards—not add a disconnected second research tree or hidden global stat multipliers.
- The galaxy war should continue when the player is elsewhere. Strategic battles away from the player should be resolved abstractly for performance; detailed tactical simulation should be reserved for player-involved or otherwise important battles.
- The player's influence should grow more than the size of their personal fleet.

### Explicitly deferred
- A full player-controlled multi-node fleet-management system with a large fleet-point budget.
- Managing many personal fleets across the galaxy.
- A complex diplomacy/commander relationship simulation before the core strategic command loop is working.

The current player force should remain small and elite. Large fleet caps and force allocation can be reconsidered as a later expansion.

---

## 5. Current open work and known gaps

Status checked against GitHub on 3 December 2026:

| Item | Status | Notes |
|---|---|---|
| PR #2 — rendered browser playthrough harness | Open | Not merged in the latest audit. |
| PR #3 — strategic warfare branch | Open | PR #41 ported selected features; complete parity audit still required. |
| PR #21 — combat hit and bridge-damage visuals | Open | Not merged in the latest audit. |
| PR #41 — strategic campaign integration | Merged | Main includes the selective port. |
| Android APK launch failure | Unresolved | Build pipeline exists, but device launch crash needs logcat evidence and a fix. |
| Allied fleet orders | Planned | Extend existing campaign objective/path/staging systems. |
| Faction-wide refit and ship-class unlock progression | Planned | Reuse Engineering, ship DB, research and shipyard eligibility systems. |
| Physical-device touch/audio/performance QA | Ongoing | CI/headless QA cannot replace real-device validation. |

### Immediate engineering priorities
1. Audit PR #3 against current `main`; identify any genuinely missing feature before closing it as superseded or porting further work.
2. Implement allied fleet strategic orders by extending existing campaign fleet goals, routes, staging and Starmap UI.
3. Implement faction technology sharing through existing refit modules and ship-class unlock gates.
4. Diagnose the Android startup crash using a captured device logcat trace.
5. Continue measuring and optimizing actual target-device rendering and audio behavior.

---

## 6. Selected pull-request register

| PR | Subject | Latest audited outcome |
|---:|---|---|
| #1 | Mobile WebGL memory usage and diagnostics | Merged |
| #2 | Rendered browser playthrough harness | Open |
| #3 | Strategic, telegraphed campaign warfare | Closed; selected features ported by #41 |
| #4 | Ship bestiary, renderer and campaign updates | Merged |
| #5 | Generated Godot bestiary artwork | Merged |
| #6 | Capital bridge-hit lighting | Merged |
| #7 | Progressive physical hull destruction | Merged |
| #8 | Prologue objective guidance | Merged |
| #9 | Automatic salvage collection | Merged |
| #10 | Tutorial, pacing and ship handling | Merged |
| #11 | Prevent overlapping warp-ins | Merged |
| #12 | Clash test robustness | Closed without merge |
| #13 | Strategic fleet movement drives campaign battles | Merged |
| #20 | Guarded Copilot CLI automation | Merged |
| #21 | Combat hit and bridge-damage visuals | Open |
| #22 | Browser frame-pacing diagnostics | Closed/superseded by #31 |
| #23 | Mobile battle performance optimization | Merged |
| #24 | Mobile combat audio overload fix | Merged |
| #25 | Adaptive Battle Performance Manager | Merged |
| #26 | Earlier adaptive performance draft | Closed/superseded by #25 |
| #27 | Earlier refit UI draft | Closed/superseded by #30 |
| #28 | 1.5× battle speed toggle | Merged |
| #29 | Remove round/countdown from top HUD | Merged |
| #30 | Fleet refit UI improvements | Merged |
| #31 | Browser frame diagnostics and FX benchmark | Merged |
| #33 | Shared mobile combat audio event budget | Merged |
| #34 | Campaign render-stage diagnostics | Merged |
| #41 | Selective strategic campaign integration | Merged |

PR numbers not listed above were not included in this selected milestone register. Closed/superseded PRs are not counted as shipped independently when their work was delivered by another PR.

---

## 7. Reference links

- [Repository](https://github.com/Waker12/concord-fleet)
- [Current main branch](https://github.com/Waker12/concord-fleet/tree/main)
- [GitHub Pages game](https://waker12.github.io/concord-fleet/)
- [Rendered performance benchmark](https://waker12.github.io/concord-fleet/?renderbench=1)
- [Campaign debug view](https://waker12.github.io/concord-fleet/?debug=1)
- [PR #3 — strategic warfare source branch](https://github.com/Waker12/concord-fleet/pull/3)
- [PR #41 — strategic campaign integration](https://github.com/Waker12/concord-fleet/pull/41)
- [PR #41 CI run](https://github.com/Waker12/concord-fleet/actions/runs/47003744584)

## 8. Maintenance rule

Update this document when a meaningful feature is merged, a major design decision changes, a platform issue is resolved, or a milestone is verified. Keep implementation status separate from planned work, and record the relevant PR/commit and the exact verification performed.

### 3 December — Tutorial and combat presentation follow-up

- PR #3 was closed as superseded after its selected strategic campaign systems were integrated through PR #41.
- PR #42 reviews fixes for the duplicate tutorial station and dialogue hidden by paused tutorial cards.
- PR #43 includes those tutorial fixes plus continuous turn momentum, moving-hull separation, visible warp effects, a softer siege charge-up, longer siege range, a stronger scripted tutorial escort force, stronger enemy base garrisons, removal of capital-ship presence ambience, persistent pirate-nest and colony battle state, and excluding civilian colonies from siege targeting. It also defers sound-variant loading until a sound is first played, reducing startup decoding work. The branch remains pending full CI and browser gameplay review; no measured startup-time or download-size improvement is claimed yet.


### WebGL atlas startup follow-up (2026-12-03)
- Browser playtesting on the PR #43 preview showed the game remained on “Assembling fleet” for roughly 40 seconds after the engine splash. This is a measured browser session on one desktop environment, not a representative device benchmark.
- Web/mobile art atlas density was reduced from 2.0/6.0/1.4 to 1.8/5.0/1.2 for hulls/turrets/rocks; desktop settings are unchanged. The change reduces source raster area by roughly 19–31% by category. The atlas baker now reports elapsed milliseconds so the new export can be compared directly.
- PR #43 head `6c822d349885d82a7f7d48a6f1309a38db13c4df` passed all nine QA/build/preview jobs. The preview files were present on `gh-pages`, but the browser returned 404 until the separate GitHub Pages deployment completed; the site then loaded to the menu.
- Export sizes at that head: `index.wasm` 39,514,754 bytes; `index.pck` 20,367,124 bytes; workflow artifact 29,790,429 bytes. These do not measure compressed browser transfer or the final effect of the new atlas density.
- Still required: verify the updated PR preview after CI, compare `bake_ms` with the observed baseline, inspect ship/rock clarity, and check a mobile browser. No PR has been merged or production build published by this work.


### Browser confirmation: dialogue and atlas bake (2026-12-03)
- A direct browser playtest reproduced the empty Earth Command dialogue panel in a cached PR preview. A hard reload loaded the current preview; the opening line then rendered and stayed visible while the tutorial instruction card held gameplay paused.
- The panel now reserves enough height for the dialogue row, and the tutorial flow test checks the label and panel dimensions as well as non-empty text.
- On the tuned preview, the browser console reported a 6,306.9 ms art atlas bake and 11.9 MB estimated atlas memory, versus 14.6 MB on the prior build (18.5% lower estimated atlas memory). This measures runtime atlas construction, not network transfer.
- The Web export remains ~39.5 MB WASM, ~20.4 MB PCK and ~29.8 MB workflow artifact ZIP. Atlas-density tuning does not materially reduce those download assets; work on network payload optimization remains open.


### Fleet movement, spacing and tutorial warp-in (2026-12-03)
- PR #45 (branch `agent/fleet/formation-movement-polish`) updates ship steering to maintain forward thrust through turns, adds gentle patrol motion around quiet objectives, increases formation and collision clearance for larger hulls, and centers warp squads into compact wedges.
- Tutorial arrivals now keep hulls, engines, turrets and health bars hidden through warp-in; the arrival handler no longer starts a second warp effect. Tutorial patrol and siege units are grouped into escort and heavy wedges. Desktop comms are larger, and map-only veterancy pips and commander name labels are removed. Crisp turret rendering remains on the dedicated nearest-filter layer from PR #44.
- Regression coverage added for turn speed, opening escort warp timing and patrol spacing. Godot 4.7.2 CI on code head `dc780c6cacfc40c44924deb74fa080d26dd44bc2` passed all six QA suites, Web export and the performance benchmark. The PR preview upload contains the expected WebGL files; the Pages URL returned 404 during the first browser check, so visual confirmation remains pending.
- Status: implemented and automated checks passed; preview/browser verification pending. PR #45 is open and has not been merged.


### Combat approach and non-rebounding hull separation (2026-12-03)
- PR #46 stacks the combat movement follow-up on the PR #45 formation/momentum pass and targets `main` as one reviewable integration set.
- Targeted non-captain ships now derive a deterministic firing lane from their assigned formation slot, so the approach point does not rotate around the target as the ship moves. Ships steer toward weapon-range positions while retaining the existing forward-thrust/turning model.
- Predictive velocity steering starts separation before contact. The final overlap resolver restores the full hull clearance only when needed and removes inward relative velocity without adding rebound energy; mass-weighted correction gives larger hulls greater positional inertia.
- Added focused simulation regressions for target approach and safe range, plus full hull-clearance and non-rebounding contact resolution.
- Verification status at this entry: source changes committed; full Godot QA, Web export, performance benchmark and visual attack-pass review are pending. Do not treat this movement pass as complete or merge before those checks pass.


### Tactical-order safeguards for combat approach (2026-12-03)
- Attack-lane steering now yields to explicit line holds, temporary formation holds, damage-driven fall-back, wingmen configured to stay with the flagship, captain control, and the player's retreat stance. This prevents target pursuit from overriding higher-priority tactical orders.
- Simulation regression now checks that an attacker stays near its firing station for a further 20 seconds and that line/hold/fall/wing/captain/retreat states suppress opportunistic approach.
- The first full CI pass passed all six Godot suites, Web export, performance benchmark and Android export. The browser playthrough was still running when this follow-up was added; the updated head requires a fresh full run before merge.


### Crossing-traffic avoidance regression (2026-12-03)
- Added a 10-second head-on crossing test for two allied ships with opposing movement vectors. It records the minimum live hull gap before the overlap resolver runs and fails if predictive steering allows contact. This directly covers the intended no-collision behavior rather than only testing emergency overlap recovery.
- The latest code/test head must pass all QA, Web export, benchmark, Android export and browser playthrough before merge.


### Predictive collision avoidance and braking refinement (2026-12-03)
- The expanded movement regression exposed insufficient lead time for collision avoidance and overshoot at firing stations. Steering now predicts closest approach over a bounded horizon, selects deterministic opposite-side passing lanes, and permits braking while avoiding traffic. Long-range cruise thrust is limited by calculated stopping distance; ships actively brake near assigned stations.
- The attack test now allows a full 20-second approach window before checking the weapon envelope, then separately checks 20 seconds of station-keeping. The crossing-traffic test checks clearance before the emergency resolver. Full QA must pass on the latest head before this is marked complete.


### Per-tick avoidance optimization (2026-12-03)
- Browser Playwright QA passed on the prior head with no console/page errors or failed requests. Its 48-ship SwiftShader render sample showed 27.94 ms average simulation update, revealing that per-ship repeated all-unit avoidance scans were too costly in the Web runtime.
- Consolidated closest-approach prediction into one pairwise pass per simulation tick. Each unit now consumes an accumulated avoidance vector; direct target pairs are excluded when a safe firing approach is active. Added a broad-phase reach check and replaced repeated ship-class lookups with cached unit size/role fields.
- Re-run all six Godot suites, browser playthrough, Web export, Android export and performance benchmark on the optimized head before merge. The prior browser result does not validate this optimization.


### Heimdall supercapital follow-through (2026-12-05, PR #105)
- Hull width is 87.9% of Dominion with approximately equal length; 131 detail parts, four engines, twelve hardpoints and twelve missile locations remain.
- Positron tuning is 1,800 base / 24s cooldown / 2.6s charge / 2.4s fire / 18-unit rendered width / 12-unit damage corridor / 440 range, using the wave damage profile.
- Combat tests now exercise a capital target, three-large-ship sweep, clustered formation and interrupted effect cleanup. Final CI, Web/Android validation and current-head screenshots/video are still required before merge.

### Complete AI and warp system rewrite (2026-12-05)
Clean-slate replacement of the legacy tactical AI, strategic AI and warp/arrival code (not a tuning pass). Four controllers, one owner per concern; no compatibility wrappers remain.
- **Strategic Fleet Controller** (`scripts/campaign/strategic_ai.gd`): stateless `StrategicAI.plan(campaign)`, symmetric for the invasion force and the allied offensive (faction table, doctrine offsets). Objective selection, assembly at a staging node then departure the next turn, one-hop-per-turn travel on the campaign graph, defence/reinforcement of threatened nodes, retreat when badly outgunned, Nemesis hunter, Old Ones and pirate raids. Uses the campaign RNG only (same seed, same war); never flips the campaign into live play.
- **Battle Fleet Controller** (`scripts/game/fleet/battle_fleets.gd`, `fleet_geometry.gd`): persistent fleets keyed by campaign fleet tag, lane/slot formations, a single writer for each fleet anchor and every `Unit.goal`, wing splits for separated hostile clusters (with merge-back, no churn), siege fleets that are structure-first, outgunned-hold doctrine with hysteresis (`should_hold`, `is_holding`).
- **Ship Controller** (`ship_control.gd`, `targeting.gd`): the only mover of fighting hulls. Explicit per-ship states, class handling profiles (acceleration, braking, lateral, turn rate), braking envelopes, priority-based separation through a spatial grid, targeting with hysteresis, siege-aware cannon/structure targeting. Director "scripted" hulls steer via `sim.ships.set_goal`.
- **Deployment/Transit Controller** (`deployment.gd`): every arrival reserves a clear position before any effect starts; staggered per-class arrival times; bounds-clamped; fleet identity (tag), damage, named vessels and commanders preserved; cancel/interrupt/fail ledgers; warp-out ledgers each departing hull exactly once with damage and tag; `reconcile`/`reconcile_wing` are idempotent. `campaign/bridge.gd` talks to it via `arrive`, `reconcile`, `departed`, `ledger_entries`, `campaign_entry`.
- `BaseAI` (`base_ai.gd`) holds skirmish base automation (research, retool, expansion, docks, relay reinforcements), separated from the director's hazards/morale/missions/tutorial.
- **Removed**: `_ai`, `_ally_ai`, `_pick_target_impl`, `_ordinary_combat_target`, `_siege_*target*`, `_campaign_formation_group`, `_formation_impl`, `_update_lines`, `_split_engaged_line`, `_uses_combat_approach`, `_steer_ship_impl`, escort assignment, `warp_fleet_in`, `spawn_group`, `_safe_spawn_position`, `queue_tutorial_warp_group`, `warp_group_at`, `_adopt_warped_units`, `warp_group`, `warp_line`, `_update_warps`, `warp_in`, `warp_out`, `pending_warps`, `lines`, and campaign `_ai_orders`, `_nemesis`, `_old_ones_orders`, `_hunt`, `_pirate_raids`, `_reinforce_borders`, `_invasion_composition`.
- **Tests**: new `fleet_movement_test`, `fleet_formation_test`, `deployment_test`, `strategic_ai_test` (+ `FleetTestBase`); `sim_test`, `movement_trace_test`, `campaign_live_test`, `prologue_flow_test`, `perf`, `bestiary_art_export`, `stall_probe` ported to the new API. Added to `dev.sh` (`test movement|shipmove|formation|deployment|strategicai`, included in `qa`) and the Web workflow matrix.
- **Thresholds changed (disclosed)**: `prologue_flow_test` first/second wave depth bounds loosened (first 0.14 to 0.25, second 0.17/0.015 to 0.30/0.015 of arena depth) because class-aware clearances make formations deeper. Contact radius for wing splits is `max(engage_dist*1.35+260, 460)`. Pirate raiders now arrive instantly (resident raiders need to exist for hideout persistence).
- **Save compatibility**: save schema unchanged; campaign `dmg` stays absolute hull damage; fleet tags unchanged.
- **Not verified here**: visual/device/touch behaviour and a human browser playthrough (Ziva MCP was unreachable).


### Heimdall redesign to the user's reference (2026-12-05) — superseded
- Superseded on merge by the ChatGPT Heimdall model and positron cannon (PR 105); the hull below was not kept.
- At the user's explicit direction (overriding the "original designs only" note in CLAUDE.md for this ship), Heimdall was redrawn to match their top-down reference: long armored bow tower with a four-aperture block, broad angled shoulders, a disc command crown with aft fin, integrated turret seats, and twin aft engine pods. Trademark insignia and names were left out. The hull is about 95 wide by 173 long (was 64 by 167); collision still follows the unchanged `size: l` class, so balance is unaffected.
- Guns (index order preserved), missile salvo points and engines were re-seated on the new hull. Only Heimdall's entry in `godot/data/ships.json` was regenerated: `export_data.js` currently fails on a stale `sower` geometry patch and a full regeneration would change many unrelated ships.
- `prologue_flow_test` now lets the last siege shell land (up to 10 s) before checking structural damage; the damage threshold is unchanged.


### AI rewrite + ChatGPT Heimdall integration (2026-12-06)
- PR 104 (four-controller AI and warp rewrite) merged into the Heimdall branch (PR 105). For `art/ships.js` and `godot/data/ships.json`, PR 105's Heimdall hull and positron cannon replace the PR 104 Heimdall redesign. The positron sweep only damages hostiles and runs unchanged on the new controllers.
- `prologue_flow_test`: the stronger Heimdall changes how the battle plays out, so the lone Bombard could die before firing. The autonomous siege window now pins the siege hulls' HP (as it already did for the evacuation escort) because it measures siege-cannon behaviour; the shot and damage assertions are unchanged.
- Verified locally on the combined tree: `dev.sh check` and all twelve suites pass (combat, movement, shipmove, formation, deployment, strategicai, campaign, strategic, prologue, bestiary, refit).
