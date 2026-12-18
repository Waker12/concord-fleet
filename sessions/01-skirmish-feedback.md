# Session 1: Skirmish feedback wiring

Start a **new** Claude Code session and paste the prompt below.

## Prompt

```
In godot/scripts/main.gd `_on_start`, the skirmish only connects `sim.game_over`. Connect the sim's
`comms` (to hud.comms_box.say), `announce` (hud.banner), `slowmo` and `cinematic` (world.cine) the way the
archived campaign did (archive/campaign/godot/original_shared/scripts/main.gd). Check each one reads well
in a skirmish (no spam on every capital arrival; settings toggles respected). No balance or combat changes.
Test: ./godot/dev.sh check, test bestiary, and a headless boot of the main scene; screenshots of a banner
and a comms line.
```
