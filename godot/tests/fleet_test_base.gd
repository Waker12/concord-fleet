class_name FleetTestBase
extends Node
## Shared helpers for the fleet / deployment / strategic regression suites.

var fails := 0
var checks := 0

func bare(extra := {}) -> Sim:
	var cfg := {"blue_flag": false, "red_flag": false, "blue": [], "red": [], "lane": DB.H0, "width": DB.W0,
		"disable_director": true, "eng": {}, "seed": 7}
	cfg.merge(extra, true)
	return Sim.new("normal", false, cfg)

func check(name: String, ok: bool, detail := "") -> void:
	checks += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", name, ("  [" + detail + "]") if detail != "" else ""])
	if not ok:
		fails += 1

func run(sim: Sim, seconds: float, step := 1.0 / 30.0) -> void:
	var n := int(seconds / step)
	for i in n:
		sim.update(step)

func finish(suite: String) -> void:
	print("%s: %d checks, %d failed" % [suite, checks, fails])
	print("RESULT " + ("PASS" if fails == 0 else "FAIL"))
	get_tree().quit(0 if fails == 0 else 1)

func live(sim: Sim, team: String) -> Array:
	return sim.units.filter(func(u): return u.alive and u.team == team and u.leave_t < 0.0)

func ships(sim: Sim, team: String, ids: Array, center: Vector2, tag := -1, instant := true) -> Array:
	var list: Array = ids.map(func(i): return {"id": i, "dmg": 0.0})
	var r: Dictionary = sim.deploy.arrive(team, list, {"at": center, "instant": instant, "tag": tag})
	return r.units

## Largest count of friendly hull pairs closer than `frac` of their radii, sampled once.
func overlaps(sim: Sim, frac := 0.55) -> int:
	var n := 0
	var us: Array = sim.units.filter(func(u): return u.alive and u.leave_t < 0.0 and u.warp_t <= 0.0 and not u.captain)
	for i in us.size():
		for j in range(i + 1, us.size()):
			var a: Ent.Unit = us[i]
			var b: Ent.Unit = us[j]
			if a.team == b.team and a.pos.distance_to(b.pos) < (a.rad + b.rad) * frac:
				n += 1
	return n
