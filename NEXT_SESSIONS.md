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

## Known issues (open)
| Issue | Impact |
|---|---|
| Hold-doctrine flicker when reinforcements change the power ratio | AI looks indecisive |
| `export_data.js` fails on a stale `sower` patch; generated JSON has drifted from `art/ships.js` | Data changes are risky |
| Android emulator never boots in CI | Launch not verified |
| Matches vs an idle player can stall past 10 min | Core loop |
| ObjectDB/resource warnings at test exit | Possible leaks |
| No music | Polish |
| Touch, audio and performance unverified on real devices | Release risk |

## Session plan (in order) — paste one prompt per new session

### 0. Merge usage rules (5 min)
> Merge branch `claude/sleepy-cannon-cns5pq` into main via a PR (token-saver skill, CLAUDE.md usage rules, NEXT_SESSIONS.md). Docs only; no tests.

### 1. Roadmap audit (docs only, cheap)
> Compare the HANDOVER.md roadmap (items 1–7) and NEXT_SESSIONS.md against the code with `rg` only. Mark each item done / partial / missing with file references. Update NEXT_SESSIONS.md. No code changes, no tests.

### 2. Hold-flicker fix
> Fix hold-doctrine flicker in `godot/scripts/game/fleet/battle_fleets.gd` (`should_hold`, `_refresh_hold`, `is_holding`) when arrivals shift power near the threshold. Keep the hysteresis design; don't weaken the doctrine. Add a regression to `fleet_formation_test` with reinforcements arriving around the threshold. Run only `test formation` and `test shipmove`.

### 3. Repair the data exporter
> `node godot/tools/export_data.js` fails on a stale `sower` geometry patch in `art/ships.js`. Fix it, regenerate, then show me a per-ship summary of the JSON drift (ships, upgrades, game) BEFORE committing. Don't change stats without my approval. Run `test combat` and `test bestiary`.

### 4. Android emulator CI
> `.github/workflows/android-apk.yml` exports and signs the APK, but the emulator times out (`emulator-5554 not found`). Make boot, install and launch actually run on GitHub (e.g. KVM, API level, arch). PR builds must not publish releases. Report export / boot / install / launch / crash separately.

### 5. Match pacing (design) — strongest model
> Research how Nexus Wars, Mechabellum and Battlevoid end matches, then propose 2–3 options for ending stalls (waves + flagship damage, etc.) with numbers. Design doc only; I'll pick one.

### 6. Match pacing (implementation)
> Implement the chosen anti-stall design from NEXT_SESSIONS.md in Godot. Add a sim test proving an idle-player match ends within N minutes. Run `test combat` and `test strategic`.

### 7. Mid-lane objectives
> Add capturable mid-lane objectives (roadmap #2): income or bonus while held, visible capture state. Research first. Run `test combat`.

### 8. Unit roles on cards
> Show role tags and "beats / loses to" on build and retool cards (roadmap #5). UI only. Run `test bestiary` and `test refit`.

### 9. Shutdown warnings
> Investigate the ObjectDB/resource warnings at test exit. Find what our code retains (callbacks, cycles); fix ours, document engine-level ones. Don't suppress diagnostics.

### 10. Music
> Add a Music bus with menu, battle and capital-arrival tracks plus crossfades. I'll supply tracks or approve sources.

### 11. Device verification (you)
Play on your phone and PC; note touch feel, audio levels, FPS and bugs. Then a session to fix the list.

### 12. Release pass
> Full QA, bench, Web, Android and Windows exports; update DEVELOPMENT_HISTORY.md and HANDOVER.md; tag a release.

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Use a cheaper model for 0–4 and 9; the strongest for 5–8.
- Sprites: Claude writes ChatGPT prompts and never draws them.
