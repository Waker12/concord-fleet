extends FleetTestBase
## Combat movement regression: class handling, advancing under fire, firing envelopes, separation,
## stability and siege / outnumbered doctrine.

const LIGHT_LINE := ["wasp", "wasp", "lancer", "aegis", "hornet", "hornet"]
const MIXED := ["vanguard", "vanguard", "falchion", "falchion", "prism", "aegis", "lancer", "wasp", "paladin"]

func _ready() -> void:
	_class_handling()
	_advance_and_envelopes()
	_no_orbit()
	_siege_approach()
	_outnumbered_holds()
	finish("fleet_movement_test")

func _class_handling() -> void:
	# identical open-space order: lighter hulls accelerate and turn faster than heavier ones.
	var stats := {}
	for sid in ["wasp", "vanguard", "paladin", "heimdall"]:
		var sim := bare()
		var u: Ent.Unit = ships(sim, "blue", [sid], Vector2(DB.CX, DB.H * 0.8))[0]
		sim.ships.set_goal(u, Vector2(DB.CX + 700.0, DB.H * 0.8 - 400.0))
		u.rot = PI    # facing away: forces a turn
		var turned := -1.0
		var peak_w := 0.0
		var prev_rot := u.rot
		var v_at_3 := 0.0
		var cruise_t := -1.0
		var cruise_v: float = float(u.def.sp) * 1.15 * u.sp_k * 0.8
		for i in 900:
			sim.update(1.0 / 30.0)
			peak_w = maxf(peak_w, absf(angle_difference(prev_rot, u.rot)) * 30.0)
			prev_rot = u.rot
			if turned < 0.0 and absf(angle_difference(u.rot, (u.goal - u.pos).angle() + PI / 2.0)) < 0.15:
				turned = float(i) / 30.0
			if i == 89:
				v_at_3 = u.vel.length()
			if cruise_t < 0.0 and u.vel.length() >= cruise_v:
				cruise_t = float(i) / 30.0
		stats[sid] = {"cruise_t": cruise_t if cruise_t >= 0.0 else 99.0, "turn_t": turned if turned >= 0.0 else 99.0, "peak_w": peak_w, "v3": v_at_3}
	print("class handling: ", stats)
	check("class handling: turn time light < medium < large < capital",
		stats.wasp.turn_t < stats.vanguard.turn_t and stats.vanguard.turn_t < stats.paladin.turn_t and stats.paladin.turn_t < stats.heimdall.turn_t)
	check("class handling: peak angular rate falls with hull class",
		stats.wasp.peak_w > stats.vanguard.peak_w and stats.vanguard.peak_w > stats.heimdall.peak_w)
	check("class handling: capital is deliberate (peak turn rate under 0.5 rad/s)", stats.heimdall.peak_w < 0.5,
		"%.2f" % stats.heimdall.peak_w)
	check("class handling: time-to-cruise rises with hull size",
		stats.wasp.cruise_t < stats.vanguard.cruise_t and stats.vanguard.cruise_t < stats.paladin.cruise_t and stats.paladin.cruise_t < stats.heimdall.cruise_t,
		"%.1f %.1f %.1f %.1f" % [stats.wasp.cruise_t, stats.vanguard.cruise_t, stats.paladin.cruise_t, stats.heimdall.cruise_t])
	check("class handling: lights reach cruise sooner than capitals", stats.wasp.v3 > stats.heimdall.v3)

func _advance_and_envelopes() -> void:
	var sim := bare()
	var blue: Array = ships(sim, "blue", MIXED, Vector2(DB.CX, DB.H * 0.84), 1)
	var red: Array = ships(sim, "red", MIXED, Vector2(DB.CX, DB.H * 0.16), 2)
	var in_range := {}          # unit id -> seconds with a foe inside weapon reach
	var fired_while_moving := 0
	var stall_s := {}           # unit id -> seconds stationary beyond reach with a live target
	var worst_overlap_s := 0.0
	var overlap_s := 0.0
	var minute := 0
	var drift_total := 0.0
	for i in 30 * 150:
		sim.update(1.0 / 30.0)
		if i % 3 != 0 or blue.all(func(u): return not u.alive):
			continue
		for u in blue:
			if not u.alive:
				continue
			var reach: float = float(u.def.rng) * sim.range_k
			var tg: Ent.Body = u.tgt
			if tg != null and tg.alive and u.pos.distance_to(tg.pos) <= reach:
				in_range[u.id] = float(in_range.get(u.id, 0.0)) + 0.1
				if u.vel.length() > 6.0 and u.ctl in [ShipControl.State.ADVANCING, ShipControl.State.ENGAGING]:
					fired_while_moving += 1
			elif u.vel.length() < 1.5 and not sim.fleets.is_holding("blue") and u.ctl == ShipControl.State.ADVANCING:
				stall_s[u.id] = float(stall_s.get(u.id, 0.0)) + 0.1
		if overlaps(sim, 0.55) > 0:
			overlap_s += 0.1
			worst_overlap_s = maxf(worst_overlap_s, overlap_s)
		else:
			overlap_s = 0.0
	var survivors: Array = blue
	var reached := 0
	for u in survivors:
		if float(in_range.get(u.id, 0.0)) >= 3.0:
			reached += 1
	var worst_stall := 0.0
	for k in stall_s:
		worst_stall = maxf(worst_stall, stall_s[k])
	check("combat movement: ships keep moving while their weapons are engaged", fired_while_moving > 20, str(fired_while_moving))
	check("combat movement: rear ships reach their firing envelopes (>=85% of the fleet fired from range)",
		survivors.size() > 0 and float(reached) / float(survivors.size()) >= 0.85, "%d/%d" % [reached, survivors.size()])
	check("combat movement: no ship sits stationary outside its envelope for 6 s", worst_stall < 6.0, "%.1f" % worst_stall)
	check("combat movement: friendly hulls never stay overlapped for 2 s", worst_overlap_s < 2.0, "%.1f" % worst_overlap_s)

func _no_orbit() -> void:
	# one ship against one fixed target: it settles at its envelope instead of circling forever.
	var sim := bare()
	var target: Ent.Unit = ships(sim, "red", ["bastion"], Vector2(DB.CX, DB.H * 0.3))[0]
	target.maxhp = 1.0e9
	target.hp = 1.0e9
	var u: Ent.Unit = ships(sim, "blue", ["vanguard"], Vector2(DB.CX + 300.0, DB.H * 0.55))[0]
	var swept := 0.0
	var prev: float = (u.pos - target.pos).angle()
	for i in 30 * 80:
		sim.update(1.0 / 30.0)
		var a: float = (u.pos - target.pos).angle()
		if i > 30 * 20:
			swept += absf(angle_difference(prev, a))
		prev = a
	check("no endless orbiting: a lone ship sweeps under one full circle in 60 s", swept < TAU, "%.2f rad" % swept)

func _siege_approach() -> void:
	var sim := bare({"blue_flag": false, "red_flag": true})
	var sig: Ent.Unit = ships(sim, "blue", ["bombard"], Vector2(DB.CX, DB.H * 0.8))[0]
	var escorts: Array = ships(sim, "blue", ["vanguard", "vanguard", "aegis"], Vector2(DB.CX, DB.H * 0.88))
	var st: Ent.Body = sim.targeting._objective_structure(sig)
	run(sim, 150.0)
	var d: float = sig.pos.distance_to(st.pos) if st != null and st.alive else 0.0
	var rng: float = float(sig.def.rng) * sim.range_k
	check("siege: the siege hull closes on the structure envelope", st == null or not st.alive or d <= rng * 1.1, "%.0f / %.0f" % [d, rng])
	var screened := escorts.filter(func(u): return u.alive and u.pos.distance_to(sig.pos) < 520.0).size()
	check("siege: screens stay with the siege hull", not sig.alive or screened >= 2, str(screened))

func _outnumbered_holds() -> void:
	var sim := bare()
	var weak: Array = ships(sim, "blue", ["vanguard", "vanguard"], Vector2(DB.CX, DB.H * 0.82), 1)
	ships(sim, "red", ["vanguard", "vanguard", "vanguard", "falchion", "falchion", "prism", "bastion", "paladin"], Vector2(DB.CX, DB.H * 0.2), 2)
	run(sim, 20.0)
	check("outnumbered: the weaker fleet holds", sim.fleets.is_holding("blue"))
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(weak[0])
	var a0: Vector2 = f.anchor
	run(sim, 20.0)
	check("outnumbered: a holding fleet does not drift forward", f.anchor.distance_to(a0) < 40.0, "%.0f" % f.anchor.distance_to(a0))
	# when the enemy comes into reach the holders still fire
	var shooter: Ent.Unit = weak[0]
	var foe: Ent.Unit = ships(sim, "red", ["wasp"], shooter.pos + Vector2(0, -200.0))[0]
	var shots_before: int = sim.shots_by.get("total", 0) if sim.shots_by.has("total") else 0
	var hp0: float = foe.hp + foe.sh
	run(sim, 8.0)
	check("outnumbered: holders still fire at targets in reach", foe.hp + foe.sh < hp0 or not foe.alive)
