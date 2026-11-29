extends Node
## Measures simulation cost per fixed step during a busy battle (headless, no rendering).
func _ready() -> void:
	var sim := Sim.new("hard")
	for i in 30 * 100: sim.update(1.0 / 60.0 * 2.0)
	sim.credits = 20000
	sim.spawn("blue", "heimdall", sim.flag.blue.pos + Vector2(0, -320), 0.0)  # experimentals come from the Gantry now
	var worst := 0
	var total := 0
	var n := 60 * 60
	var peak := 0
	for i in n:
		var t0 := Time.get_ticks_usec()
		sim.update(1.0 / 60.0)
		var d := Time.get_ticks_usec() - t0
		total += d
		worst = maxi(worst, d)
		peak = maxi(peak, sim.units.size() + sim.drones.size())
	print("avg %.2f ms/step, worst %.2f ms, peak units+drones %d, fx bolts %d parts %d" % [total / 1000.0 / n, worst / 1000.0, peak, sim.fx.bolts.size(), sim.fx.parts.size()])
	get_tree().quit()
