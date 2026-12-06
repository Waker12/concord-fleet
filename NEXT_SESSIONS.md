# Concord Fleet — Session Handover & Plan (2026-12-06)

## Objectives
Ship a finished, stable Concord Fleet on **Web, Android and Windows**:
1. Matches always reach a decisive end (no stalls), with a fair comeback curve.
2. AI that reads well: formations, wings, siege, hold doctrine, dramatic warp-ins.
3. Complete campaign + prologue, saves that never break.
4. Verified on real devices (touch feel, audio mix, phone performance).
5. Low-cost development: one milestone per session, one PR each.

## Where we stand
- `main` = `a3b56db` (PR 106 merged). It contains the AI and warp rewrite (PR 104), the Heimdall supercapital (PR 105), the `token-saver` skill and the `CLAUDE.md` usage rules.
- CI on the last merged commit: all 11 QA suites, the Web export, the benchmark, the visual gallery and the browser playthrough pass. The Android emulator step fails (infrastructure, see below).

## What worked
- **Four-controller AI:** `StrategicAI` (campaign), `BattleFleets` (formations, anchors, wings), `ShipControl` + `Targeting` (movement), `Deployment` (reserved arrivals, warp-out ledger). Old AI and warp code is fully removed, with new tests for each controller.
- **Heimdall:** new hull, 1,800-damage positron sweep, effects and audio.
- **Usage tooling:** quiet `dev.sh`, `godot/TESTING.md` (which suite to run), the `token-saver` skill.
- **Process:** a targeted suite while iterating, full QA once, merge via PR.

## What didn't work / lessons
- One giant brief per session burned a lot of usage (several context compactions). Split work.
- Tests passed that assumed exact battle timing; they broke when unrelated balance changed (prologue siege check). Prefer pinning setup over timing luck.
- A YAML typo in the CI file silently stopped PR 104's CI from running for a day. Check that CI actually ran, not just that nothing failed.
- The Gemini/ChatGPT image references were close to a trademarked design; keep new ships original.
- The data exporter (`export_data.js`) is broken, so ship data had to be spliced by hand.

## Known issues (open, not scheduled)
| Issue | Impact |
|---|---|
| Hold-doctrine flicker when reinforcements change the power ratio | AI looks indecisive |
| `export_data.js` fails on a stale `sower` patch; generated JSON has drifted from `art/ships.js` | Data changes are risky |
| Android emulator never boots in CI | Launch not verified |
| Matches vs an idle player can stall past 10 min | Core loop |
| ObjectDB/resource warnings at test exit | Possible leaks |
| No music | Polish |
| Touch, audio and performance unverified on real devices | Release risk |

## Roadmap audit (2026-12-06, `rg` only, no tests run)
Status of HANDOVER.md roadmap items 1–7 against `godot/` code. "Done" means present in code; balance and feel are unverified.

| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | Wave rounds + flagship damage | **Done** (Godot only; HTML prototype still uses 18 s waves) | Planning beat: `sim.planning()` and `DB.PLAN` (`godot/scripts/game/sim.gd:947`), card with enemy and own next launch (`godot/scripts/ui/hud.gd:1915-1934`, toggle `Settings.plan_beat`). Overtime: `DB.OT_ROUND`/`OT_STEP` (`godot/scripts/core/db.gd:10-11`), `Sim.overtime()` multiplies damage to stations and flagships (`sim.gd:941-945`, `sim.gd:743-744`). Not found: a distinct "break-through damages the flagship" rule; ships hit flagships through normal targeting. |
| 2 | Capturable mid-lane objectives | **Done** | Derelict Relays: `Sim.relays`, capture, contest, `relays_held()` gives +1 fleet cap and +3 credits/s (`sim.gd:118`, `sim.gd:283`, `sim.gd:900-902`); drawn in `godot/scripts/game/world.gd:848`. |
| 3 | Salvage + flagship hardpoints | **Partial** | Salvage and weapon/utility modules exist in the campaign layer: `Sim.salvage`, `camp.salvage` (`godot/scripts/campaign/campaign.gd:59`), Engineering refit with hardpoints and cargo (`godot/scripts/campaign/engineering.gd`, `godot/scripts/ui/hud.gd:289`, `hud.gd:1359-1491`), salvaged modules to cargo (`godot/scripts/campaign/bridge.gd:122-127`). Missing: in skirmish/tug-of-war matches, wrecks do not drop salvage that miners or Constructors tow home, and the flagship has no 4–6 hardpoints bought with it. This is the captain's ship, not the flagship. |
| 4 | Dock module slots (sidegrades) | **Missing** | No dock-level module code. `rg` finds only adaptive retooling in `godot/scripts/game/fleet/base_ai.gd:70-117` and the retool dock UI (`hud.gd:61`). Ship-level modules are item 3, not this. |
| 5 | Visible unit roles ("beats / loses to") | **Partial** | Role text and class on build/retool cards (`hud.gd:604`, `hud.gd:633`, `hud.gd:747`, `hud.gd:858`); `beats` appears in the bestiary (`godot/scripts/ui/bestiary.gd:440`, one entry in `godot/data/ships.json`). Missing: screen / screen-clear / carry tags and "beats / loses to" on build and retool cards. Design now says "no hard counters" (HANDOVER.md "Ship classes replace tiers"), so decide whether this item is still wanted. |
| 6 | Sector campaign map | **Done** (differs from the original sketch) | Seeded starmap node graph (`godot/scripts/campaign/campaign.gd:3`, `starmap.gd`), nebula/derelict/colony/outpost node kinds (`campaign.gd:50`, `:225-237`), missions (`godot/scripts/campaign/missions.gd`), `StrategicAI` (`godot/scripts/campaign/strategic_ai.gd`), prologue, saves. Not found: per-battle rule changes such as "nebula weakens shields" (only a nebula node kind and backdrop at `campaign.gd:604`), convoy escort or perks for captured systems; check by playing. |
| 7 | Later items | **Mostly missing** | Battle speed toggle 1×/1.5× exists (`godot/scripts/main.gd:40`, `hud.gd:261-263`; whether it resets in combat is unverified). Not found: reinforcement cards, after-wave damage breakdown, limited scouting, directional capital shields. |

### Other objectives checked
- **Idle-player stalls (objective 1):** only the diagnostic `godot/tests/stall_probe.tscn` and overtime exist. HANDOVER.md:189 has measured lengths. Overtime is the only mechanism that forces an end; nothing was run to confirm it.
- **Music (objective 4 / session 2):** `rg -i music` over `godot/` finds no `.gd`, `.tres` or `project.godot` hits, so there is no Music bus or tracks. Session 2 is fully open.
- **Hold-doctrine flicker:** `godot/scripts/game/fleet/targeting.gd:7` uses hysteresis for target choice, but no hold-doctrine hysteresis was found. The issue is still open.

### What this changes in the plan
- Item 1 and 2 of the roadmap are done; do not schedule them again.
- Real gaps: roadmap 3 (match-time salvage and flagship hardpoints), 4, 5 (if still wanted), the per-battle rules of 6, and 7.
- Next cheap code wins, after music: hold-doctrine hysteresis, then roadmap 5 role tags.

## Session plan (in order) — each prompt also has its own file in `sessions/`

### 0. Merge usage rules (done: PR 106)
> Merge branch `claude/sleepy-cannon-cns5pq` into main via a PR (token-saver skill, CLAUDE.md usage rules, NEXT_SESSIONS.md). Docs only; no tests.

### 1. Roadmap audit (done 2026-12-06, see above)
> Compare the HANDOVER.md roadmap (items 1–7) and NEXT_SESSIONS.md against the code with `rg` only. Mark each item done / partial / missing with file references. Update NEXT_SESSIONS.md. No code changes, no tests.

### 2. Music
> Add a Music bus with menu, battle and capital-arrival tracks plus crossfades. I'll supply tracks or approve sources.

### 3. Device verification (you)
Play on your phone and PC; note touch feel, audio levels, FPS and bugs. Then a session to fix the list.

### 4. Release pass
> Full QA, bench, Web, Android and Windows exports; update DEVELOPMENT_HISTORY.md and HANDOVER.md; tag a release.

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Use a cheaper model for 0, 1 and 4.
- Sprites: Claude writes ChatGPT prompts and never draws them.
