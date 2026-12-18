# Archive

Code that is no longer part of the game but is kept for reference. Godot ignores this folder
(`.gdignore`), so nothing here is imported, parsed or exported.

## `campaign/` — the solar campaign (removed Dec 2026)

The game now focuses on the skirmish tug-of-war mode. Everything below was moved out of `godot/`:

| Archived | What it was |
|---|---|
| `godot/scripts/campaign/` | Galaxy/solar map (`starmap.gd`), hyperspace transit, strategic turn state (`campaign.gd`), strategic AI, missions, campaign↔battle bridge, Earth prologue/tutorial |
| `godot/scripts/core/save_manager.gd` | Campaign save slots, autosave and checkpoints (was an autoload) |
| `godot/scripts/game/director.gd` | Campaign battle director: hazards, pirates, Old Ones, convoys, derelicts, war chatter |
| `godot/tests/` | campaign, live strategic war, strategic AI, prologue, refit UI and arsenal tests |
| `godot/docs/OPENING_CAMPAIGN.md` | Opening campaign design |
| `godot/original_shared/` | Snapshots of shared files (`main.gd`, `hud.gd`, `menus.gd`, `sim.gd`, `world.gd`, fleet scripts, `project.godot`, `dev.sh`, `TESTING.md`) **as they were with the campaign wired in**, for anyone restoring it |

Still in the game and used by skirmish: `godot/scripts/game/engineering.gd` (the captain's loadout) and the
captain / wingmen code in `sim.gd`. The sim's config-driven sandbox (formerly `Sim.campaign`, the "node battle"
mode) is now `Sim.scenario` and only the tests use it. A follow-up cleanup (18 Dec 2026) removed the remaining
campaign leftovers from `godot/` (salvage, loot, tutorial flags, campaign base clusters, pirate / Old One /
civilian sim teams, campaign deployment entry points, unused comms lines); the snapshots in
`original_shared/` still show them.

To restore the campaign, start from `original_shared/` and move the scripts back; git history has the
exact last working state (the commit before "Archive the solar campaign").
