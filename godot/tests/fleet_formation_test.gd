extends FleetTestBase
## Battle-fleet controller regression: slot stability, reinforcement integration, independent fleets,
## wing split / retention, cleanup and the single-anchor-owner rule.

const TEN := ["vanguard", "vanguard", "vanguard", "falchion", "falchion", "prism", "aegis", "aegis", "lancer", "wasp"]

func _ready() -> void:
	_slots_and_anchor()
	_reinforcements()
	_hold_doctrine_stability()
	_independent_fleets()
	_wings()
	_cleanup()
	_degenerate()
	finish("fleet_formation_test")

func _scripted_foes(sim: Sim, ids: Array, at: Vector2) -> Array:
	var list: Array = ids.map(func(i): return {"id": i, "dmg": 0.0})
	return sim.deploy.arrive("red", list, {"at": at, "instant": true, "scripted": true}).units

func _slots_and_anchor() -> void:
	var sim := bare()
	var us: Array = ships(sim, "blue", TEN, Vector2(DB.CX, DB.H * 0.85), 5)
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(us[0])
	var lanes0 := {}
	for u in us:
		lanes0[u.id] = u.lane
	var max_writes := 0
	var fid: int = f.id
	for i in 30 * 40:
		sim.update(1.0 / 30.0)
		max_writes = maxi(max_writes, sim.fleets.anchor_writes_max())
	var stable := true
	for u in us:
		if u.fleet_id != fid or u.lane != lanes0[u.id]:
			stable = false
	check("formation: every ship keeps the same slot and fleet while advancing", stable)
	check("formation: exactly one writer moves each anchor per tick", max_writes <= 1, str(max_writes))
	var lanes: Array = us.map(func(u): return u.lane)
	var distinct := true
	for i in lanes.size():
		for j in range(i + 1, lanes.size()):
			if lanes[i].distance_to(lanes[j]) < 20.0:
				distinct = false
	check("formation: no two ships share a slot", distinct)

func _reinforcements() -> void:
	var sim := bare()
	var us: Array = ships(sim, "blue", TEN.slice(0, 6), Vector2(DB.CX, DB.H * 0.85), 9)
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(us[0])
	run(sim, 10.0)
	var extra: Array = sim.deploy.arrive("blue", [{"id": "vanguard", "dmg": 0.0}, {"id": "falchion", "dmg": 0.0}], {"tag": 9, "instant": true, "at": f.anchor + Vector2(0, 220.0)}).units
	run(sim, 3.0)
	var joined: bool = extra.all(func(u): return u.fleet_id == f.id)
	check("reinforcement: arrivals with the same campaign tag join the existing fleet", joined and sim.fleets.team_fleets("blue").size() == 1,
		"%d fleets" % sim.fleets.team_fleets("blue").size())
	var lanes_ok := true
	for a in f.members:
		for b in f.members:
			if a != b and a.lane.distance_to(b.lane) < 20.0:
				lanes_ok = false
	check("reinforcement: the new ships took free lanes (no duplicated slots)", lanes_ok)
	run(sim, 40.0)
	var spread: float = 0.0
	for a in f.members:
		for b in f.members:
			if a != b and a.pos.distance_to(b.pos) < (a.rad + b.rad) * 0.55:
				spread += 1.0
	check("reinforcement: the merged group stays collision-free", spread == 0.0)

func _hold_doctrine_stability() -> void:
	var sim := bare()
	var own: Array = ships(sim, "blue", ["vanguard"], Vector2(DB.CX, DB.H * 0.85), 61)
	var foe: Array = ships(sim, "red", ["vanguard"], Vector2(DB.CX, DB.H * 0.15), 61)
	own[0].hp = 69.0
	own[0].sh = 0.0
	foe[0].hp = 100.0
	foe[0].sh = 0.0
	sim.fleets._refresh_hold()
	check("hold doctrine: enters hold below the 70% threshold", sim.fleets.is_holding("blue"))

	# Staged arrivals move the observed ratio above and below both hysteresis
	# thresholds. Short-lived jumps must not repeatedly change the doctrine.
	var blue_wave_1: Array = ships(sim, "blue", ["vanguard"], Vector2(DB.CX - 120.0, DB.H * 0.85), 61)
	blue_wave_1[0].hp = 12.0
	blue_wave_1[0].sh = 0.0
	sim.fleets._refresh_hold()
	var red_wave_1: Array = ships(sim, "red", ["vanguard"], Vector2(DB.CX + 120.0, DB.H * 0.15), 61)
	red_wave_1[0].hp = 19.0
	red_wave_1[0].sh = 0.0
	sim.fleets._refresh_hold()
	var blue_wave_2: Array = ships(sim, "blue", ["vanguard"], Vector2(DB.CX - 160.0, DB.H * 0.85), 61)
	blue_wave_2[0].hp = 17.0
	blue_wave_2[0].sh = 0.0
	sim.fleets._refresh_hold()
	var red_wave_2: Array = ships(sim, "red", ["vanguard"], Vector2(DB.CX + 160.0, DB.H * 0.15), 61)
	red_wave_2[0].hp = 23.0
	red_wave_2[0].sh = 0.0
	sim.fleets._refresh_hold()
	check("hold doctrine: staged arrivals around the threshold do not release hold", sim.fleets.is_holding("blue"))

	var blue_breakthrough: Array = ships(sim, "blue", ["vanguard"], Vector2(DB.CX - 200.0, DB.H * 0.85), 61)
	blue_breakthrough[0].hp = 60.0
	blue_breakthrough[0].sh = 0.0
	for i in 4:
		sim.fleets._refresh_hold()
	check("hold doctrine: a sustained reinforcement advantage releases hold", not sim.fleets.is_holding("blue"))

	var red_pulse: Array = ships(sim, "red", ["vanguard"], Vector2(DB.CX + 200.0, DB.H * 0.15), 61)
	red_pulse[0].hp = 100.0
	red_pulse[0].sh = 0.0
	sim.fleets._refresh_hold()
	check("hold doctrine: one temporary outnumbered sample does not re-enter hold", not sim.fleets.is_holding("blue"))
	red_pulse[0].warp_t = 1.0
	sim.fleets._refresh_hold()
	check("hold doctrine: recovering frontline power does not flicker doctrine", not sim.fleets.is_holding("blue"))

	blue_breakthrough[0].warp_t = 1.0
	for i in 8:
		sim.fleets._refresh_hold()
	check("hold doctrine: sustained outnumbered strength re-enters hold", sim.fleets.is_holding("blue"))


func _independent_fleets() -> void:
	var sim := bare()
	var a: Array = ships(sim, "blue", TEN.slice(0, 4), Vector2(DB.CX - 450.0, DB.H * 0.85), 11)
	var b: Array = ships(sim, "blue", TEN.slice(4, 8), Vector2(DB.CX + 450.0, DB.H * 0.85), 12)
	var fa: BattleFleets.Fleet = sim.fleets.fleet_of(a[0])
	var fb: BattleFleets.Fleet = sim.fleets.fleet_of(b[0])
	run(sim, 20.0)
	check("independent fleets: different campaign ids make different fleets", fa != fb and fa.tag == 11 and fb.tag == 12)
	check("independent fleets: members never migrate between fleets", a.all(func(u): return u.fleet_id == fa.id) and b.all(func(u): return u.fleet_id == fb.id))

func _wings() -> void:
	# genuinely separated hostile objectives split the fleet into wings with their own anchors
	var wide := {"width": 1800.0}
	var sim := bare(wide)
	var us: Array = ships(sim, "blue", TEN, Vector2(DB.CX, DB.H * 0.85), 3)
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(us[0])
	_scripted_foes(sim, ["vanguard"], Vector2(DB.CX - 190.0, DB.H * 0.6))
	_scripted_foes(sim, ["vanguard"], Vector2(DB.CX + 190.0, DB.H * 0.6))
	var split_at := -1.0
	var changes := 0
	var last_n := 1
	var crossed := false
	for i in 30 * 80:
		sim.update(1.0 / 30.0)
		var n: int = sim.fleets.team_fleets("blue").size()
		if n != last_n:
			changes += 1
			last_n = n
			if n > 1 and split_at < 0.0:
				split_at = float(i) / 30.0
		var fl: Array = sim.fleets.team_fleets("blue")
		if fl.size() == 2:
			var r := Vector2(-f.heading.y, f.heading.x)
			var lat0: float = fl[0].anchor.dot(r)
			var lat1: float = fl[1].anchor.dot(r)
			if absf(lat0 - lat1) < 40.0 and i > 30 * 30:
				crossed = true
	check("wings: separated hostile groups split the fleet", split_at > 0.0 or sim.fleets.team_fleets("blue").size() > 1)
	check("wings: no repeated fragment / merge churn", changes <= 3, str(changes))
	check("wings: the wings do not cross", not crossed)
	# a single compact hostile group never splits it
	var sim2 := bare(wide)
	var u2: Array = ships(sim2, "blue", TEN, Vector2(DB.CX, DB.H * 0.85), 3)
	_scripted_foes(sim2, ["vanguard", "aegis", "vanguard", "aegis"], Vector2(DB.CX, DB.H * 0.52))
	var ever_split := false
	for i in 30 * 50:
		sim2.update(1.0 / 30.0)
		if sim2.fleets.team_fleets("blue").size() > 1:
			ever_split = true
	check("wings: one hostile cluster never splits the fleet", not ever_split)
	# distant, laterally separated contacts do not split it either
	var sim3 := bare(wide)
	ships(sim3, "blue", TEN, Vector2(DB.CX, DB.H * 0.9), 3)
	_scripted_foes(sim3, ["vanguard", "aegis"], Vector2(DB.CX - 260.0, DB.H * 0.08))
	_scripted_foes(sim3, ["vanguard", "aegis"], Vector2(DB.CX + 260.0, DB.H * 0.08))
	var far_split := false
	for i in 30 * 12:
		sim3.update(1.0 / 30.0)
		if sim3.fleets.team_fleets("blue").size() > 1:
			far_split = true
	check("wings: distant contacts do not trigger a split", not far_split)

func _cleanup() -> void:
	var sim := bare()
	var us: Array = ships(sim, "blue", TEN, Vector2(DB.CX, DB.H * 0.85), 4)
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(us[0])
	run(sim, 5.0)
	var dead: Ent.Unit = us[2]
	dead.hp = 0.0
	sim.damage(dead, 99999.0, "kinetic", dead.pos, "m", null)
	var gone: Ent.Unit = us[3]
	sim.deploy.withdraw(gone, "retreat")
	run(sim, 12.0)
	var clean: bool = f.members.all(func(u): return u.alive and u.leave_t < 0.0 and u.fleet_id == f.id)
	check("cleanup: dead and withdrawn ships leave no references in the fleet", clean and not f.members.has(dead) and not f.members.has(gone))
	check("cleanup: freed lanes are recorded for reinforcements", f.vacancies.size() >= 1, str(f.vacancies.size()))
	for u in us:
		if u.alive:
			u.hp = 0.0
			sim.damage(u, 99999.0, "kinetic", u.pos, "m", null)
	run(sim, 3.0)
	check("cleanup: an emptied fleet is removed", sim.fleets.fleet_for_tag("blue", 4) == null)

func _degenerate() -> void:
	var sim := bare()
	check("degenerate: no fleets in an empty sim", sim.fleets.team_fleets("blue").is_empty() and sim.fleets.team_fleets("red").is_empty())
	run(sim, 2.0)
	var solo: Ent.Unit = ships(sim, "blue", ["paladin"], Vector2(DB.CX, DB.H * 0.8), 6)[0]
	run(sim, 20.0)
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(solo)
	check("degenerate: a single ship is a valid persistent fleet", f != null and f.members.size() == 1 and solo.pos.y < DB.H * 0.8)
