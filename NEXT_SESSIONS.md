# Concord Fleet — Session Handover & Plan (2026-12-06)

## Objectives
Ship a finished, stable Concord Fleet on **Web, Android and Windows**:
1. Matches always reach a decisive end (no stalls), with a fair comeback curve.
2. AI that reads well: formations, wings, siege, hold doctrine, dramatic warp-ins.
3. Complete campaign + prologue, saves that never break.
4. Verified on real devices (touch feel, audio mix, phone performance).
5. Low-cost development: one milestone per session, one PR each.

## Where we stand
- `main` = `98defb9`. It contains the AI and warp rewrite (PR 104) and the ChatGPT Heimdall supercapital with its positron cannon (PR 105).
- Open branch `claude/sleepy-cannon-cns5pq` (`304c645` + this file) adds the `token-saver` skill and the usage rules in `CLAUDE.md`. **Merge it first.**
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

## Session plan (in order) — each prompt also has its own file in `sessions/`

### 0. Merge usage rules (5 min)
> Merge branch `claude/sleepy-cannon-cns5pq` into main via a PR (token-saver skill, CLAUDE.md usage rules, NEXT_SESSIONS.md). Docs only; no tests.

### 1. Roadmap audit (docs only, cheap)
> Compare the HANDOVER.md roadmap (items 1–7) and NEXT_SESSIONS.md against the code with `rg` only. Mark each item done / partial / missing with file references. Update NEXT_SESSIONS.md. No code changes, no tests.

### 2. Music
> Add a Music bus with menu, battle and capital-arrival tracks plus crossfades. I'll supply tracks or approve sources.

### 3. Device verification (you)
Play on your phone and PC; note touch feel, audio levels, FPS and bugs. Then a session to fix the list.

### 4. Release pass
> Full QA, bench, Web, Android and Windows exports; update DEVELOPMENT_HISTORY.md and HANDOVER.md; tag a release.

## Roguelite run layer (design: `docs/RUN_DESIGN.md`, 2026-12-18)
A new **Run** mode: Slay-the-Spire-style star map, Concordia-only battle starts, Prospector mining economy
(cheap home fields, rich contested mid-lane fields), salvage shop, roster cap 6, per-hull specializations,
doctrines, meta unlocks and Alert Levels. Campaign and prologue are untouched. One milestone per session;
each prompt is in `sessions/1x-run-*.md`.

| # | Session file | Milestone | Suite |
|---|---|---|---|
| R1 | `sessions/10-run-r1-mining-economy.md` | Concordia-only start, Prospector cost/cap, fields, miner threat | `test combat` + new `mining_test` |
| R2 | `sessions/11-run-r2-ai-opening.md` | AI spends credits; Greed / Standard / Raid / Punish openings | `test combat` + `mining_test` |
| R3 | `sessions/12-run-r3-run-map.md` | Run map generator, RunState, Run menu entry | new `run_map_test` |
| R4 | `sessions/13-run-r4-node-configs.md` | Elite/Boss/modifier battle configs, results to RunState | `test combat`, `test strategic` |
| R5 | `sessions/14-run-r5-shop-builds.md` | Drydock shop, roster, specializations, doctrines | `test refit`, `test bestiary`, new `run_shop_test` |
| R6 | `sessions/15-run-r6-meta-saves.md` | Run/meta saves, Command Archive, Alert Levels | `test campaign`, new `run_save_test` |
| R7 | `sessions/16-run-r7-balance.md` | Balance batch | AI-vs-AI headless batch |

Open questions before R1 (answer in the PR): concede rule, floors per act (7 or 5), and whether plain
Skirmish adopts the Concordia-only opening.

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Use a cheaper model for 0, 1 and 4.
- Sprites: Claude writes ChatGPT prompts and never draws them.
