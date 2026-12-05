# Which test to run (keep usage low)

Iterate with the one suite that matches your change; run `qa`, `bench` and `build web` once at the end.
Output is quiet by default (PASS/FAIL plus diagnostics; full log path printed on failure). `QA_VERBOSE=1` streams everything.

| Changed | Run |
|---|---|
| Ship steering, targeting (`ship_control.gd`, `targeting.gd`) | `./godot/dev.sh test shipmove`, `test movement` |
| Formations, anchors, wings (`battle_fleets.gd`) | `test formation` |
| Arrivals, warp-out, bridge (`deployment.gd`, `bridge.gd`) | `test deployment` |
| Campaign AI (`strategic_ai.gd`, `campaign.gd`) | `test strategicai`, `test campaign` |
| Sim, weapons, structures | `test combat` |
| Live campaign / prologue | `test strategic`, `test prologue` |
| UI | `test bestiary`, `test refit` |
| Before PR | `check`, `qa`, `bench`, `build web` |

New `class_name` scripts need `godot --headless --path godot --import` first.
Export templates for `build web` live in `~/.local/share/godot/export_templates/4.7.2.stable/`.
