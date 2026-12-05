extends FleetTestBase
## Frame-by-frame movement regression. Every simulation frame is sampled; periodic traces make
## reversals, stalls, drift and unexpected hull convergence visible in CI logs. Movement is owned by
## ShipControl (hulls) and BattleFleets (anchors); these traces watch the result, not the internals.
## Wing split / retention traces live in fleet_formation_test.

const DT := 1.0 / 30.0
const TRACE_EVERY := 30
# the dummy target carries absurd hull so it never dies; the outgunned-hold doctrine would otherwise (correctly) make
# the attackers hold, so these traces run with the aggressive flag and measure movement only
const AGGRESSIVE := {"tutorial_aggressive": true}

func _ready() -> void:
	_test_combat_approach("vanguard", false)
	_test_combat_approach("wasp", true)
	_test_siege_approach()
	_test_formation_separation()
	_test_arrived_line_advance()
	finish("movement_trace_test")

func _tough(u: Ent.Unit) -> void:
	u.maxhp = 1.0e7
	u.hp = 1.0e7
	u.warp_t = 0.0

func _dummy_target(sim: Sim, sid: String, at: Vector2) -> Ent.Unit:
	var r: Dictionary = sim.deploy.arrive("red", [{"id": sid, "dmg": 0.0}], {"at": at, "instant": true, "scripted": true, "rot": PI})
	var t: Ent.Unit = r.units[0]
	t.maxhp = 1.0e9
	t.hp = 1.0e9
	t.warp_t = 0.0
	return t

func _test_combat_approach(sid: String, expect_strafe: bool) -> void:
	var sim := bare(AGGRESSIVE)
	var attacker: Ent.Unit = ships(sim, "blue", [sid], Vector2(DB.CX - 120.0, DB.H * 0.68))[0]
	_tough(attacker)
	var target: Ent.Unit = _dummy_target(sim, "paladin", Vector2(DB.CX, DB.H * 0.68 - 360.0))
	var start_pos: Vector2 = attacker.pos
	var start_distance: float = attacker.pos.distance_to(target.pos)
	var previous_pos: Vector2 = attacker.pos
	var previous_rot: float = attacker.rot
	var previous_distance: float = start_distance
	var min_speed := INF
	var max_speed := 0.0
	var max_turn_per_frame := 0.0
	var max_step := 0.0
	var max_lateral_offset := 0.0
	var worst_distance_regression := 0.0
	var longest_stall := 0
	var current_stall := 0
	var frames := 600
	for frame in frames:
		sim.update(DT)
		var speed: float = attacker.vel.length()
		var distance: float = attacker.pos.distance_to(target.pos)
		var step: float = attacker.pos.distance_to(previous_pos)
		var turn: float = absf(wrapf(attacker.rot - previous_rot, -PI, PI))
		min_speed = minf(min_speed, speed)
		max_speed = maxf(max_speed, speed)
		max_step = maxf(max_step, step)
		max_turn_per_frame = maxf(max_turn_per_frame, turn)
		max_lateral_offset = maxf(max_lateral_offset, absf(attacker.pos.x - start_pos.x))
		if frame > 60:
			worst_distance_regression = maxf(worst_distance_regression, distance - previous_distance)
		# Coming to rest at the firing envelope is correct behaviour, not a stall.
		var envelope: float = attacker.def.rng * 0.72 + attacker.rad + target.rad + 20.0
		if speed < 2.0 and distance > envelope:
			current_stall += 1
			longest_stall = maxi(longest_stall, current_stall)
		else:
			current_stall = 0
		if frame % TRACE_EVERY == 0 or frame == frames - 1:
			print("[MOVEMENT_TRACE][COMBAT:%s] frame=%03d pos=%s speed=%.1f heading=%.3f d_target=%.1f state=%s" % [
				sid, frame, str(attacker.pos.round()), speed, attacker.rot, distance, ShipControl.STATE_NAMES[attacker.ctl]])
		previous_pos = attacker.pos
		previous_rot = attacker.rot
		previous_distance = distance
	var closed: float = start_distance - attacker.pos.distance_to(target.pos)
	print("[MOVEMENT_TRACE][COMBAT_SUMMARY:%s] closed=%.1f lateral=%.1f speed=%.1f..%.1f max_step=%.2f max_turn_frame=%.4f worst_regression=%.2f longest_stall=%d" % [
		sid, closed, max_lateral_offset, min_speed, max_speed, max_step, max_turn_per_frame, worst_distance_regression, longest_stall])
	var reach: float = float(attacker.def.rng) * sim.range_k + target.rad
	check("%s closed into weapon range of its target and kept it there" % sid, closed > 30.0 and attacker.pos.distance_to(target.pos) <= reach, "closed %.0f, final %.0f / reach %.0f" % [closed, attacker.pos.distance_to(target.pos), reach])
	check("%s heading stayed continuous between frames" % sid, max_turn_per_frame < 0.16, "%.3f" % max_turn_per_frame)
	check("%s avoided prolonged stalls outside its firing envelope" % sid, longest_stall < 15, str(longest_stall))
	check("%s position changes stayed physically bounded" % sid, max_step < 20.0 * DT * 30.0 / 30.0 + 8.0, "%.1f" % max_step)
	check("%s avoided excessive range regressions" % sid, worst_distance_regression < 18.0, "%.1f" % worst_distance_regression)
	check("%s strafe stayed bounded" % sid, max_lateral_offset < 220.0, "%.0f" % max_lateral_offset)
	if expect_strafe:
		check("%s (light hull) strafes measurably while attacking" % sid, max_lateral_offset > 4.0, "%.1f" % max_lateral_offset)

func _test_siege_approach() -> void:
	var sim := Sim.new("normal", false, {"blue_flag": false, "red_flag": true, "blue": [], "red": [], "lane": DB.H0, "width": 1800.0,
		"disable_director": true, "eng": {}, "seed": 11})
	var flag_pos: Vector2 = sim.flag.red.pos
	var inward: Vector2 = (Vector2(DB.CX, DB.H * 0.5) - flag_pos).normalized()
	var siege: Ent.Unit = ships(sim, "blue", ["anvil"], flag_pos + inward * 900.0)[0]
	_tough(siege)
	var objective: Ent.Body = sim.targeting._objective_structure(siege)
	var start_distance: float = siege.pos.distance_to(objective.pos)
	var previous_pos: Vector2 = siege.pos
	var previous_rot: float = siege.rot
	var max_step := 0.0
	var max_turn_per_frame := 0.0
	var longest_stall := 0
	var current_stall := 0
	var frames_moving := 0
	var rng: float = float(siege.def.rng) * sim.range_k
	for frame in 900:
		sim.update(DT)
		var speed: float = siege.vel.length()
		var step: float = siege.pos.distance_to(previous_pos)
		max_step = maxf(max_step, step)
		max_turn_per_frame = maxf(max_turn_per_frame, absf(wrapf(siege.rot - previous_rot, -PI, PI)))
		if step > 0.02:
			frames_moving += 1
		if speed < 1.5 and siege.pos.distance_to(objective.pos) > rng * 1.05:
			current_stall += 1
			longest_stall = maxi(longest_stall, current_stall)
		else:
			current_stall = 0
		if frame % TRACE_EVERY == 0 or frame == 899:
			print("[MOVEMENT_TRACE][SIEGE] frame=%03d pos=%s speed=%.1f heading=%.3f d_objective=%.1f state=%s" % [
				frame, str(siege.pos.round()), speed, siege.rot, siege.pos.distance_to(objective.pos), ShipControl.STATE_NAMES[siege.ctl]])
		previous_pos = siege.pos
		previous_rot = siege.rot
	var closed: float = start_distance - siege.pos.distance_to(objective.pos)
	check("Anvil siege hull advanced toward its structural envelope", closed > 120.0, "%.0f" % closed)
	check("Anvil siege hull avoided prolonged stalls during its approach", longest_stall < 45, str(longest_stall))
	check("Anvil siege hull heading stayed continuous", max_turn_per_frame < 0.12, "%.3f" % max_turn_per_frame)
	check("Anvil siege hull position changes stayed physically bounded", max_step < 20.0, "%.1f" % max_step)
	check("Anvil siege hull remained in motion during its approach", frames_moving > 300, str(frames_moving))

func _test_formation_separation() -> void:
	var sim := bare(AGGRESSIVE)
	var us: Array = ships(sim, "blue", ["vanguard", "vanguard", "vanguard", "vanguard", "vanguard"], Vector2(DB.CX, DB.H * 0.68), 3)
	for u in us:
		_tough(u)
	_dummy_target(sim, "paladin", Vector2(DB.CX, DB.H * 0.68 - 360.0))
	var min_gap := INF
	var min_ratio := INF
	var overlap_frames := 0
	for frame in 600:
		sim.update(DT)
		for i in us.size():
			for j in range(i + 1, us.size()):
				var gap: float = us[i].pos.distance_to(us[j].pos)
				var envelope: float = us[i].rad + us[j].rad
				min_gap = minf(min_gap, gap)
				min_ratio = minf(min_ratio, gap / maxf(1.0, envelope))
				if gap < envelope * 0.8:
					overlap_frames += 1
		if frame % (TRACE_EVERY * 2) == 0:
			print("[MOVEMENT_TRACE][FORMATION] frame=%03d min_pair_gap=%.1f overlap_frames=%d" % [frame, min_gap, overlap_frames])
	check("Combat formation never packs hulls inside 80% of their envelopes", overlap_frames == 0, "%d frames, min ratio %.2f" % [overlap_frames, min_ratio])

func _test_arrived_line_advance() -> void:
	var sim := bare(AGGRESSIVE)
	var anchor_y: float = DB.H * 0.68
	var us: Array = ships(sim, "blue", ["vanguard", "vanguard", "vanguard", "vanguard"], Vector2(DB.CX, anchor_y), 7)
	for u in us:
		_tough(u)
	var f: BattleFleets.Fleet = sim.fleets.fleet_of(us[0])
	var target: Ent.Unit = _dummy_target(sim, "paladin", Vector2(DB.CX + 24.0, anchor_y - 520.0))
	var start_anchor: Vector2 = f.anchor
	for frame in 600:
		sim.update(DT)
	var moved_anchor: float = f.anchor.distance_to(start_anchor)
	var in_range: int = us.filter(func(u): return u.alive and u.pos.distance_to(target.pos) <= u.def.rng * sim.range_k + target.rad).size()
	print("[MOVEMENT_TRACE][ARRIVED_LINE] anchor_advance=%.1f ships_in_weapon_range=%d/%d" % [moved_anchor, in_range, us.size()])
	check("An arrived battle line advances toward its objective", moved_anchor > 100.0, "%.0f" % moved_anchor)
	check("Several ships of the line independently reach weapon range", in_range >= 3, "%d" % in_range)
