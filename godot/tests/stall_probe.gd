extends Node
## Diagnostic: logs where both fleets' lines sit, fleet strength and structures over a 10-minute battle.
## godot --headless --path . tests/stall_probe.tscn [-- easy|normal|hard]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var diff: String = args[0] if args.size() > 0 else "normal"
	var sim := Sim.new(diff)
	var dt := 1.0 / 30.0
	print("diff=%s  blue lines: start %d hold %d siege %d | red siege %d | blue flag y %d, red flag y %d" % [diff, DB.LINES.blue.start, DB.LINES.blue.hold, DB.LINES.blue.siege, DB.LINES.red.siege, sim.flag.blue.pos.y, sim.flag.red.pos.y])
	for step in 30 * 1200:
		if sim.over != "":
			print("MATCH OVER t=%d winner=%s" % [sim.t, sim.over])
			break
		sim.update(dt)
		if step % (30 * 30) == 0:
			var nb := sim.units.filter(func(u): return u.team == "blue").size()
			var nr := sim.units.filter(func(u): return u.team == "red").size()
			print("t=%3d  blueLine=%4d redLine=%4d front=%4d  power b/r=%5d/%5d  ships b/r=%d/%d  out b/r=%s/%s  mom b/r=%.2f/%.2f  structs b/r=%d/%d" % [
				sim.t, sim.F.blue.ay, sim.F.red.ay, sim.front, sim.power("blue"), sim.power("red"), nb, nr,
				sim.F.blue.out, sim.F.red.out, sim.F.blue.momentum, sim.F.red.momentum, sim.structures_left("blue"), sim.structures_left("red")])
	var comp := {}
	for u in sim.units:
		if u.team == "red":
			comp[u.ship] = comp.get(u.ship, 0) + 1
	print("red fleet at end: ", comp, "  winner=", sim.over)
	get_tree().quit()
