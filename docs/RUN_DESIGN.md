# Concord Fleet: Roguelite Run Layer (design)

Status: design proposal, 18 December 2026. Docs only; no code exists for anything below yet.
Scope: a new **Run** mode wrapped around the standalone skirmish in `godot/`. The starmap
campaign (`scripts/campaign/`) and the prologue are not changed by this design.

All numbers are starting targets for the balance session (milestone R7). Names are original.

---

## 0. Research summary (what we take, what we avoid)

| Reference | What players loved | What players hated / risk | What we take |
|---|---|---|---|
| **Slay the Spire** (branching map) | Readable branching paths; you plan a route by risk (elites, shops, rests) and the map itself is a decision. Fixed rules (boss at the act end, rest site before the boss, no elites early) make every map fair. | Fan guides disagree on exact floor rules, so players have to learn hidden rules from experience. Long single runs. | Layered node graph, fixed placement rules, all of them **shown** in the map legend. Rest-before-boss rule. |
| **Guildrun** (Leyline, Steam demo) | Short ~20-min runs; one currency (Shards) earned between and during fights; shops that sell heroes, items and relics with rerolls; specializations and relics that combine across characters; two acts then Endless with a leaderboard. Demo rated Very Positive; a quarter of demo players passed 10 hours. | Coverage notes the demo is closer to Early Access in size. Little criticism found of the economy itself. | One currency (salvage), shop with rerolls, capped roster, per-unit specializations, relics, 2 acts then Endless, save anytime. |
| **Hades** (boons, Mirror, Heat) | Boons that combine (Duo boons) made runs feel different; Heat lets players pick their own difficulty, and each Heat level re-pays the bounties, so harder runs are rewarded; Mirror perks have a Basic/Alternate choice and a cheap respec. | Players say Hades II's duos/legendaries are rarer and weaker than Hades I's: combos must be reachable. Meta upgrades that only add raw stats can feel like a grind gate. | Doctrines that pair into "combined doctrines"; a ladder that is opt-in and pays per level; meta unlocks that mostly add **options**, with either/or picks and free respec. |
| **StarCraft II / Battle Aces** (openings) | The worker-or-army trade-off is the core early decision; expanding is a big risk because it costs money, army and time to secure; Battle Aces automates workers but keeps "when to expand" and "when to tech" as the decisions. | Too much economy busywork (Battle Aces removed it); over-greed loses to a timing attack; saturation makes extra workers wasted. | Prospectors bought one at a time (worker vs army), a cap and saturation per field, safe low-yield fields at home and rich contested fields mid-lane, automated mining with no micro. |

Sources:
- Slay the Spire: [wiki: Rest Sites](https://slaythespire.wiki.gg/wiki/Rest_Sites), [wiki: Bosses](https://slaythespire.wiki.gg/wiki/Bosses), [wiki: Mechanics](https://slaythespire.wiki.gg/wiki/Mechanics), [Map generation guide (KosGames)](https://kosgames.com/slay-the-spire-map-generation-guide-26769/), [map and nodes summary](https://saschb2b.github.io/game-mechanics/games/slay-the-spire/map-and-nodes), [ludo.guide: map generation and branching](https://www.ludo.guide/guide/slay-the-spire/pathing-risk-assessment/map-generation-and-branching)
- Guildrun: [Steam: Guildrun Demo](https://store.steampowered.com/app/4425970/Guildrun_Demo/), [Kotaku](https://kotaku.com/guildrun-free-demo-steam-slay-the-spire-roguelite-leyline-2000721483), [Mobalytics demo showcase](https://mobalytics.gg/news/guides/guildrun-demo-showcase), [Game Developer press release](https://www.gamedeveloper.com/press-release/indie-studio-leyline-announces-new-strategy-game-guildrun-), [VidaExtra](https://www.vidaextra.com/estrategia/uno-cada-cuatro-jugadores-demo-guildrun-llevan-10-horas-clave-esta-tener-mentalidad-vendedor-enciclopedias)
- Hades: [Kotaku: Hades endgame](https://kotaku.com/everything-you-need-to-know-about-hades-endgame-1845239105), [RPG Site: Pact of Punishment](https://rpgsite.net/feature/10287-hades-pact-of-punishment-heat-modifiers-and-how-to-maximize-your-rewards), [Prima: Mirror of Night](https://primagames.com/gaming/hades-guide-mirror-of-night-upgrades-fated-list-of-prophecies), [Steam discussion on Hades II duos](https://steamcommunity.com/app/1145350/discussions/0/4336483289190913128), [VideoGamer: boons in Hades 2](https://www.videogamer.com/news/boons-are-the-only-thing-holding-hades-2-back)
- RTS openings: [Game Developer: balance of power in RTS](https://www.gamedeveloper.com/design/the-balance-of-power-progression-and-equilibrium-in-real-time-strategy-games), [Blizzard: Know when to secure your expansion](https://news.blizzard.com/en-us/blizzard/21965468/midgame-moves-know-when-to-secure-your-expansion), [Ten Ton Hammer: SC2 economy basics](https://www.tentonhammer.com/guides/starcraft-ii-new-economy-features-and-basics), [Game Developer: speed bumps in RTS economies](https://www.gamedeveloper.com/game-platforms/the-importance-and-challenge-of-speed-bumps-in-rts-economies), [PC Gamer: Battle Aces hands-on](https://www.pcgamer.com/games/rts/battle-aces-deckbuilding-rts-hands-on-preview/), [GamesBeat: Battle Aces gameplay](https://gamesbeat.com/uncapped-games-shows-off-gameplay-for-battle-aces-rts/)

Caveats: exact Slay the Spire floor rules differ between fan guides, so we use only the rules the
wiki confirms plus our own. I found no first-party Battle Aces numbers for worker caps.

---

## 1. The battle opening

### 1.1 Where the code is today (read for this design)
- `sim.gd` `_init`: each side gets an `Ent.Flag` (a Citadel station, 6000 hull / 2000 shield, 10 armor)
  at `DB.by(1712)` (blue) / `DB.H - DB.by(1712)` (red), then every entry of `DB.LAYOUT[team]`
  (blue: 2 Light Docks, Mining Dock, Lab; red: the same plus a Defense Platform), docks pre-finished.
  Two Prospectors per side are created if a Mining Dock exists.
- Credits start at 1240; `income` is 8/s passive, +3/s per Warp Relay held and per finished Outpost (blue).
- `_update_miners`: a Prospector follows a fixed 28.6 s cycle (`t * 0.035`), pays +30 on return
  (~1.05 credits/s each), cannot be targeted in practice, and **respawns** after death if its dock stands.
- `DB.FIELDS` (authored for a 520 x 1800 portrait lane, shown landscape): a 5-rock field at the
  lane centre (260, 900), two 3-rock flank fields at (44, 900) and (476, 900), and two 3-rock fields
  per side at y 1330 (blue) / 470 (red).
- Field of control: `CTRL_FLAG` 360 around the flagship, `CTRL_OUTPOST` 190 per finished Outpost
  (`field_circles`, `in_field`). The y-1330 fields are ~410 px from the blue flagship: just **outside** it.
- `base_ai.gd`: a timed build order (`BUILD_PLAN`), research every 30-42 s, Outposts every 40-55 s,
  relay Wraiths from 125 s, Artillery after 200 s, Gantry after 150 s. It never spends credits.
- Overtime: `DB.OT_ROUND` 8 with 20 s rounds, so bases start to weaken at 2:40.

### 1.2 Concordia-only start
A run battle sets `cfg.opening = "concordia"` (skirmish and campaign keep today's start unless chosen).

- Each side starts with only its **Concordia**: the static command ship in today's `Ent.Flag` / Citadel
  role, at the same position, same 360 field of control, same win rule (destroy the Concordia **and** every
  structure). No `DB.LAYOUT` stations, no ships, no Prospectors.
- Start credits **300**. Passive income **2/s** (the Concordia's trickle), so a player who never mines
  still gets a slow economy and a match can't hard-lock. Relays +2/s each; Outposts give no income.
- The Concordia keeps its own defensive turrets so a 0:30 rush can't kill a side that has built nothing.
- Naming: the campaign already has a deployable "Concordia" that unpacks into a Citadel. In a run the
  pre-placed flagship *is* the Concordia; reuse its sprite key `st:citadel:*` until a new sprite is supplied
  (ChatGPT prompt, never drawn by Claude).

### 1.3 Buying Prospectors
- Bought **from the Concordia itself** (a "Prospector" tile at the top of the build sheet in `hud.gd`), one
  at a time; each launches from the Concordia after a 4 s assembly hologram.
- A **Mining Dock** is optional. It is a forward drop-off point (Prospectors deliver to the nearest friendly
  Concordia or Mining Dock) and raises the cap. It must be placed inside the field of control, like any station.
- **Cost curve:** `cost(n) = 50 + 25 * n`, where `n` = Prospectors currently alive. 1st 50, 2nd 75,
  3rd 100 ... 8th 225, 10th 275. Losing one makes the next cheaper again, so a raid hurts tempo, not forever.
- **Cap:** 4 at the start, +2 per finished Mining Dock (max 2 docks), +2 from the "Fleet Tenders" doctrine.
  Hard ceiling 10.
- Prospectors no longer respawn for free. Dead is dead; you rebuy.

### 1.4 Fields and yields
Move the home fields inside the Concordia's field of control (re-author `DB.FIELDS` for run battles only,
as a separate `FIELDS_RUN` set so campaign data is untouched). Distances are from that side's Concordia.

| Field | Where | Count | Ore per field | Carry per trip | Full-rate miners | Role |
|---|---|---|---|---|---|---|
| Home (safe) | ~270 px, inside the 360 field | 2 per side | 1,500 | 20 | 2 each | Low yield, always safe |
| Flank (rich) | ~810 px, lane edges at mid-lane | 2 shared | 2,500 | 45 | 3 each | Contested, exposed |
| Core (rich) | ~810 px, lane centre | 1 shared | 4,000 | 45 | 3 | Contested, where fleets clash |

Prospector: speed 60 px/s, 6 s mining per trip, 160 hull, 2 armor, no weapons. A 3rd miner on a home field
(or 4th on a rich field) works at half rate (saturation), so greed beyond the home fields needs the middle.

Approximate income per Prospector:
- Home field to Concordia: 9 s travel + 6 s mining = 15 s per 20 credits, **1.3/s**.
- Rich field to Concordia: 27 s + 6 s = 33 s per 45 credits, **1.4/s** (barely better: long and exposed).
- Rich field to a forward Mining Dock (~250 px away): 8 s + 6 s = 14 s per 45 credits, **3.2/s**.

So the real expansion is: Outpost (250) toward mid-lane, then a Mining Dock (150) at its edge, which
doubles a rich-field miner's yield. A forward dock sits about 530 px from the Concordia (360 + one Outpost
radius 190), ~250-300 px from the core field. That is StarCraft's "take the contested base" decision.

Totals per side: home fields 3,000 ore (about 4.5 min with 4 miners), so a side that never expands runs dry
by ~5:00 and lives on the 2/s trickle. Rich fields hold 9,000 ore shared.

### 1.5 Threat and defence of miners
- Prospectors are real targets. Ship targeting (`targeting.gd`) treats them as low priority, except for
  **raider** roles (Wasp, Hornet and the light Wraith) which prefer them when within 200 px.
- **Auto-recall:** a Prospector flees to the nearest drop-off if a hostile ship is within 160 px of it or of
  its field, and waits 8 s after the field is clear. Cargo is kept. No micro needed (Battle Aces lesson).
- Defence options, all existing: a Defense Platform next to the field; the global stance (Hold keeps the
  fleet at the rally line, which can be set mid-lane to cover the core field); Point-defense ships; and the
  forward Outpost itself. Doctrines add more (section 3.4).
- Killing an enemy Prospector pays the killer 25 credits; that makes raiding a real option.

### 1.6 Enemy AI opening (`fleet/base_ai.gd`)
The AI must now **spend credits** like the player (one shared spend function in `sim.gd`), instead of the
timed free `BUILD_PLAN`. Each difficulty picks one opening with the seeded RNG; the intel line announces it
once scouted ("Enemy is fast-expanding" / "Enemy dock online early").

| Opening | Steps | Easy | Normal | Hard |
|---|---|---|---|---|
| **Greed** | 4 Prospectors, Outpost at ~1:00, forward Mining Dock at ~1:40, docks after | 60% | 35% | 30% |
| **Standard** | 2 Prospectors, Light Dock, 2 more Prospectors, Outpost at ~2:00 | 40% | 45% | 30% |
| **Raid** | 1 Prospector, Light Dock (Wasps) at 0:20, raid miners at ~1:20, then Standard | 0% | 20% | 25% |
| **Punish** (Hard only) | Starts Standard; if the player has 3+ more Prospectors than the AI at 1:30, switches to Raid timing on the core field | - | - | 15% |

Difficulty also sets the AI's Prospector cap (Easy 5, Normal 7, Hard 9), and Easy delays its first
Outpost by 30 s. Damage multipliers in `Sim.DIFF` stay as they are.

### 1.7 Timings (target 5-8 min, median ~6:30)
| Time | Expected state |
|---|---|
| 0:00-0:45 | 2-3 Prospectors each, first dock placed |
| 0:45-1:30 | First ships launch (rounds 3-4). Raid openings hit miners. |
| 1:30-3:00 | Outposts toward mid-lane, first forward Mining Dock; fights over the core field |
| 3:00-4:30 | Lab research, Heavy Docks / Capital Yard; elites' capitals arrive (section 2) |
| 4:30-6:30 | Siege ships, Gantry, experimental on boss nodes; home fields running dry |
| 5:00+ | Overtime: in run battles `OT_ROUND` moves from 8 to **15** (5:00), +20% per round as now |

Matches still need the idle-player stall check (known gap): with a 2/s trickle and overtime at 5:00 a passive
player should lose by ~7:30.

---

## 2. The run

### 2.1 Shape
- **Act 1** (Outer Belt) and **Act 2** (Core Reaches), then optional **Endless** (Deep Drift) with a
  per-run score, like Guildrun's two acts then Endless.
- Each act: **7 floors**, floor 7 is the boss. About 5 battles per act, so a 2-act run is ~10 battles,
  ~60-70 min at 6:30 each. That is longer than Guildrun's ~20 min, because RTS battles are longer than
  autobattles; save-anytime (section 4) makes it phone-friendly. A **Short Run** option (Act 1 only, 6 floors)
  gives a ~30-min run.

### 2.2 Node types
| Node | Icon | What happens |
|---|---|---|
| **Skirmish** | crossed blades | Standard battle node (section 1). Reward: salvage + pick 1 of 3 hull licenses or specializations. |
| **Elite** | crown | The enemy fields a **capital** (Leviathan, Paladin, Condor, Bastion or Hive): its Capital Yard is pre-placed and the capital warps in dramatically at ~2:30. Reward: salvage x1.6 + one doctrine (pick 1 of 2). |
| **Signal** | antenna | Event card with 2-3 choices (derelict to salvage, pirates offering a hull, ore survey, a damaged allied Prospector convoy). Text-only, no battle unless a choice says so. |
| **Drydock** | wrench in hex | Shop (section 3.2). |
| **Repair Bay** | plus in ring | Pick one: repair the Concordia +35% hull, **or** refit (move a specialization between hulls / respec one hull for free). |
| **Salvage Drift** | open crate | Free doctrine (pick 1 of 3) or 120 salvage. Rare. |
| **Boss** | skull-star | The enemy has a pre-built **Experimental Gantry**; its experimental (Tyrant, Halo, Minotaur, Dominion or Heimdall) warps in at ~3:00, guaranteed, with its signature charged special. Act 2's boss gets two capitals plus the experimental. Reward: salvage x2.2, rare doctrine, full Concordia repair of 50%. |

### 2.3 Map generation (Slay the Spire style, laid out left to right)
- Grid: 7 floors (columns, left to right, matching the landscape lane) x 5 rows.
- Draw **5 paths** from random start rows on floor 1, each stepping to the same or an adjacent row per floor;
  paths may merge but never cross an existing edge (StS's no-crossing rule). All merge into the boss on floor 7.
- Seeded by the run seed (`RandomNumberGenerator` state saved exactly, as the campaign does).

**Placement rules** (all shown in the map legend, so nothing is hidden):
1. Floor 1: always Skirmish.
2. Floor 6 (before the boss): always Repair Bay.
3. No Elite before floor 3. No Drydock on floor 1-2.
4. Elite, Drydock and Repair Bay never twice in a row on one path.
5. Each act has at least 2 Drydocks and 1 Elite, and every path can reach at least 1 Drydock.
6. Node weights for the free floors: Skirmish 45%, Signal 20%, Elite 12%, Drydock 12%, Repair Bay 6%, Salvage Drift 5%.
7. Re-roll the act if a rule fails after placement (cheap; maps are small).

### 2.4 Node modifiers
Battle nodes may carry one modifier, shown on the node before you choose (0 on floor 1; ~35% of battle
nodes later; Elites and Bosses always have one in Act 2).

| Modifier | Effect | Read |
|---|---|---|
| **Rich Belt** | Rich fields +50% ore and a 3rd flank field; salvage +15% | Greed pays |
| **Depleted** | Home fields at 40% ore; passive trickle 3/s | Must expand or starve |
| **Nebula** | Sensors cut: the enemy launch preview card is hidden; long-range weapons -15% range | Plays blind, favours brawlers |
| **Ion Squall** | Shields regenerate 50% slower for both sides | Kinetic and missiles shine |
| **Pirate Claim** | Neutral `pirate` raiders spawn at the core field at 2:00 and 4:00 and attack anyone's miners there | Middle is dangerous for both |
| **Wreck Field** | Hulks in the lane; destroyed hulks drop 40-credit scrap that Prospectors can collect | Bonus income in the middle |

The `pirate` team and the `Director` hazards already exist for the campaign; reuse them.

---

## 3. Builds and economy

### 3.1 Salvage (the one run currency)
- Earned per battle: `60 + 10 * floor`, +5 per own Prospector alive at the end, +10% if no structure was lost,
  x1.6 Elite, x2.2 Boss, +bonus from modifiers. Also from Signals and Salvage Drifts.
- Spent only at Drydocks and on Signal choices. In-battle credits never carry over.

### 3.2 Drydock (shop)
- Stock: 3 hull licenses, 2 specializations, 2 doctrines, 1 service (Concordia repair 25% for 60, or
  +1 roster slot for 120, once per run).
- Prices: license 50-140 by tier (T1 50, T2 90, T3 140); specialization 70; doctrine 100 (rare 160).
- **Reroll** stock: 15 salvage, +10 per reroll at the same shop (Guildrun-style "hunt" with a rising cost).
- One stock item may be locked (kept for the next Drydock).

### 3.3 Roster (hull licenses) and specializations
- **Roster** = the hulls you may build this run. It replaces the full build list during runs. Prospectors,
  stations and Warp Relay Wraiths are always available.
- Start: 3 licenses (Lancer, Aegis, Wasp). **Cap 6** (+1 from the Drydock service). At the cap, buying a
  new license means dismissing one (its specialization is lost).
- Capitals and experimentals are not licenses: a Capital Yard may build any capital once you own a
  **Capital Charter** doctrine, and the Gantry unlocks in Act 2 (one alive per team, as now).
- **Specialization:** each hull may take **one** of 2-3 passive refits. It is permanent for the run and
  **changes the sprite**, using the same refit pipeline as research upgrades (`refit` assets). In-battle
  research still exists and resets every battle. Examples (final list in R5):

| Hull | Option A | Option B |
|---|---|---|
| Lancer | **Long Coil**: +20% range, longer rail barrel | **Twin Feed**: fires two slugs at 60% damage each, twin muzzles |
| Aegis | **Bulwark Plating**: +30% armor, -10% speed, thicker side plates | **Overcharge Emitter**: shield +40%, regen delay 2.5 s, extra emitter dish |
| Wasp | **Ore Hunter**: +60% damage vs Prospectors and drones, nose spikes | **Escort Wing**: stays within 150 px of friendly miners, +20% fire rate there |
| Prism | **Split Lens**: beam hits a second target for 40% | **Focus Array**: +25% damage to capitals |
| Bombard | **Bunker Breaker**: +25% structure damage | **Extended Mortar**: +60 range, -15% fire rate |

Every specialization must keep a clear "beats / loses to" and update the counter table.

### 3.4 Doctrines (relics)
Fleet-wide passives; no flagship abilities. Max 8 held. Three families; two specific doctrines from
different families form a **combined doctrine** (Hades duo) when both are held, shown in the shop as
"pairs with ...". Combined doctrines must be reachable in a normal run (Hades II lesson): each Drydock offers
at least one doctrine that pairs with one you hold, if any exists.

**Mining**
- **Deep Core Drills**: Prospector carry +30%.
- **Hardened Haulers**: Prospector hull +75%, armor +3.
- **Fleet Tenders**: Prospector cap +2.
- **Ore Brokers**: Prospector cost curve `+15` per miner instead of `+25`.
- **Survey Charts**: battle starts with 1 free Prospector; rich fields show their ore.
- **Forward Refinery**: Mining Dock costs 75 and builds 50% faster.
- **Salvage Rights**: +40 credits per enemy Prospector killed (instead of 25), +3 salvage each.

**Line**
- **Drilled Crews**: all ships +8% fire rate.
- **Layered Shields**: shield regen delay 4 s -> 3 s.
- **Capital Charter**: Capital Yard may build any capital; capitals cost -10%.
- **Siege Doctrine**: siege ships +15% speed.

**Logistics**
- **Quick Assembly**: stations build 25% faster.
- **Jump Discipline**: Warp Relay cooldown -20%.
- **Wide Command**: Outpost control radius 190 -> 230.

**Combined (examples)**
- Deep Core Drills + Drilled Crews = **Ore-Fed Batteries**: +1% damage per 500 ore mined this battle (max +10%).
- Hardened Haulers + Layered Shields = **Hauler Shields**: Prospectors get a 60-point shield.
- Forward Refinery + Wide Command = **Frontier Works**: a forward Mining Dock also counts as an Outpost.

### 3.5 Reward after a battle
Salvage, then a 1-of-3 pick (license or specialization), with a "skip for +25 salvage" option.

---

## 4. Persistence

### 4.1 Between battles (inside a run)
| Carries | Rule |
|---|---|
| Concordia hull | Damage carries as a fraction; shields always reset. Repair: +10% after each won battle, Repair Bay +35%, Drydock service, Boss +50%. |
| Roster, specializations, doctrines, salvage | Yes. |
| Ships, stations, Prospectors, in-battle research, credits | No. Every battle starts Concordia-only. |
| Losing a battle | The run ends (your Concordia and every structure destroyed). A battle you are losing can be **conceded** after 3:00 for a smaller loss: the run continues, Concordia keeps 15% hull, no salvage. One concession per act. |

### 4.2 Run save
- Save anytime: on the run map the state saves on every change (autosave), and **Suspend Run** in the pause
  menu writes the map state. Reuse `core/save_manager.gd` (Variant serialization, exact RNG state) with a new
  `run_` slot family and its own format version.
- v1: suspending during a battle restarts that battle from its start on resume (same seed, same enemy opening).
  A true mid-battle snapshot is a later stretch goal (the campaign already writes tactical state back, so it is
  possible but costly).

### 4.3 Meta unlocks (Command Archive)
- Currency: **Archive Data**, earned per run by floors cleared, elites, bosses and ladder level. Spent at the
  Command Archive between runs.
- Mostly **options, not power** (avoid a stat grind):
  - New hulls into the license pool (start pool: T1 + some T2; unlock the rest).
  - New doctrines and specializations into the pools.
  - Starting kits: pick 1 of 3 at run start (e.g. "Prospector Guild": Survey Charts; "Picket Line": an extra
    Aegis license; "Charter Fleet": 100 salvage).
  - Small either/or perks (Hades Mirror style, Basic/Alternate, free respec between runs), e.g. +100 start
    credits **or** +1 Prospector cap; +20 salvage on Elites **or** +1 reroll per Drydock free.
- Unlocks are permanent and per profile; stored in a separate `meta` save.

### 4.4 Difficulty ladder (Alert Levels)
Opt-in, like Hades' Heat. Alert 0 is the base. Clearing a run at level N unlocks N+1, and each level pays
bonus Archive Data the first time (Heat bounty). Levels stack:

1. Enemy starts with 1 free Prospector.
2. Elite capitals arrive 30 s earlier.
3. Drydock prices +15%.
4. Repair after a won battle +5% instead of +10%.
5. Enemy AI uses Hard openings.
6. Bosses add a capital escort.
7. Rich fields start at 75% ore.
8. Every Act 2 battle node has a modifier.
9. Enemy Prospector cap +2; enemy refits one hull per act (gets a specialization).
10. Overtime starts at round 13 instead of 15.

Endless difficulty grows per loop on top of the chosen Alert level.

---

## 5. Session plan (one milestone per PR)

Each session: start a new session, load `token-saver` and `space-tow-rts`, run only the named suite while
iterating, then `check` + the named suite before the PR. New `class_name` scripts need
`godot --headless --path godot --import` first. Keep `sim_test.tscn` passing.

| # | Milestone | Files touched | Tests |
|---|---|---|---|
| **R1** | Concordia-only start + mining economy + fields | `scripts/game/sim.gd` (`_init` opening branch, `_update_miners` as a state machine: travel/mine/return/flee, cost curve, cap, kill bounty, no respawn, `OT_ROUND` override), `scripts/game/entities.gd` (`Ent.Miner` fields), `scripts/core/db.gd` + `data/game.json` (`FIELDS_RUN`), `scripts/game/fleet/targeting.gd` (miners as targets, raider preference), `scripts/ui/hud.gd` (Prospector tile with cost/cap) | `test combat`; new `tests/mining_test` (cost curve, cap, saturation, recall, depletion, no respawn) |
| **R2** | Enemy AI opening | `scripts/game/fleet/base_ai.gd` (spends credits, openings table, Punish switch, intel lines), `sim.gd` (shared spend function) | `test combat`; extend `mining_test` with AI-vs-AI headless matches: length 5-8 min, each opening wins sometimes |
| **R3** | Run map + run state | new `scripts/run/run_state.gd` (`class_name RunState`: seed, act, floor, salvage, roster, doctrines, Concordia hp), `scripts/run/run_map.gd` (generator + placement rules), `scripts/ui/run_map_view.gd`, `scripts/ui/menus.gd` (Run entry), `scripts/main.gd` (run flow) | new `tests/run_map_test` (every rule over 500 seeds, determinism) |
| **R4** | Battle-node configs | `scripts/run/run_nodes.gd` (node to `cfg`: Elite capital, Boss experimental, modifiers), `sim.gd` / `scripts/game/director.gd` (Rich Belt, Depleted, Nebula, Ion Squall, Pirate Claim, Wreck Field), `main.gd` (battle result back to `RunState`) | `test combat`, `test strategic`; run_map_test grows a node-config case |
| **R5** | Shop, roster, specializations, doctrines | `scripts/run/shop.gd`, `scripts/run/doctrines.gd`, `data/run_specs.json` (+ refit art keys), `scripts/ui/hud.gd` (build sheet limited to roster), `scripts/ui/drydock_view.gd`, `scripts/art/painter.gd` (spec refits) | `test refit`, `test bestiary`; new `tests/run_shop_test` (prices, reroll curve, roster cap, combined doctrines) |
| **R6** | Meta progression + saves | `scripts/core/save_manager.gd` (`run_` and `meta` slots, version), `scripts/run/meta.gd`, `scripts/ui/menus.gd` (Command Archive, Alert Level picker, Suspend Run) | `test campaign` (save regressions); new `tests/run_save_test` (round-trip, RNG state exact) |
| **R7** | Balance | numbers only, in `data/*.json` and the constants above | AI-vs-AI headless batch: battle length per node type, win rate per opening, damage per credit per hull and per specialization; record in `DEVELOPMENT_HISTORY.md` |

Each milestone is separable: R1-R2 also improve plain skirmish (behind `cfg.opening`), R3-R4 give a playable
run with no shop, R5-R6 complete it.

### Open questions for the user
1. Concede rule (4.1): keep it, or is every loss a run end?
2. Run length: 7 floors per act (~60-70 min for two acts) or 5 floors (~45 min)?
3. Should plain Skirmish switch to the Concordia-only opening once R2 is balanced?
