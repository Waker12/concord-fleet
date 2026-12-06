extends Node
## Diagnostic: logs where both battle fleets sit, fleet strength and structures over a 10-minute battle.
## godot --headless --path . tests/stall_probe.tscn [-- easy|normal|hard]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var diff: String = args[0] if args.size() > 0 else "normal"
	var sim := Sim.new(diff)
	var dt := 1.0 / 30.0
	print("diff=%s  blue flag y %d, red flag y %d" % [diff, sim.flag.blue.pos.y, sim.flag.red.pos.y])
	for step in 30 * 1200:
		if sim.over != "":
			print("MATCH OVER t=%d winner=%s" % [sim.t, sim.over])
			break
		sim.update(dt)
		if step % (30 * 30) == 0:
			var nb := sim.units.filter(func(u): return u.team == "blue").size()
			var nr := sim.units.filter(func(u): return u.team == "red").size()
			print("t=%3d  blueFront=%4d redFront=%4d  power b/r=%5d/%5d  ships b/r=%d/%d  fleets b/r=%d/%d  hold b/r=%s/%s  structs b/r=%d/%d" % [
				sim.t, sim.fleets.team_front_y("blue"), sim.fleets.team_front_y("red"), sim.power("blue"), sim.power("red"), nb, nr,
				sim.fleets.team_fleets("blue").size(), sim.fleets.team_fleets("red").size(),
				sim.fleets.is_holding("blue"), sim.fleets.is_holding("red"), sim.structures_left("blue"), sim.structures_left("red")])
	var comp := {}
	for u in sim.units:
		if u.team == "red":
			comp[u.ship] = comp.get(u.ship, 0) + 1
	print("red fleet at end: ", comp, "  winner=", sim.over)
	get_tree().quit()
