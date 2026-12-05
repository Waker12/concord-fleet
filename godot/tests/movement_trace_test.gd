extends Node
## Frame-by-frame movement regression. Every simulation frame is sampled; periodic traces
## make reversals, stalls, drift and unexpected hull convergence visible in CI logs.

const DT := 1.0 / 30.0
const TRACE_EVERY := 30

var failures := 0

func _ready() -> void:
	_test_combat_approach()
	_test_warped_line_engagement_advance()
	_test_engaged_line_splits_wide_front()
	_test_engaged_line_ignores_distant_contacts()
	_test_siege_approach()
	_test_formation_separation()
	if failures == 0:
		print("[MOVEMENT_TRACE] PASS: all frame-by-frame movement checks.")
		get_tree().quit(0)
	else:
		push_error("[MOVEMENT_TRACE] FAIL: %d movement assertion(s)." % failures)
		get_tree().quit(1)

func _test_combat_approach() -> void:
	var sim := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var attacker: Ent.Unit = sim.spawn("blue", "vanguard", Vector2(DB.CX - 120.0, DB.H * 0.68), 0.0)[0]
	var target: Ent.Unit = sim.spawn("red", "paladin", Vector2(DB.CX, DB.H * 0.68 - 360.0), PI)[0]
	attacker.slot = attacker.pos
	attacker.has_slot = true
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
	var stalled_frames := 0
	var longest_stall := 0
	var current_stall := 0
	var samples: Array[Dictionary] = []

	for frame in 360:
		sim.t += DT
		sim.steer_ship(attacker, DT, target)
		var speed: float = attacker.vel.length()
		var distance: float = attacker.pos.distance_to(target.pos)
		var step: float = attacker.pos.distance_to(previous_pos)
		var turn: float = absf(wrapf(attacker.rot - previous_rot, -PI, PI))
		var progress_regression: float = distance - previous_distance
		min_speed = minf(min_speed, speed)
		max_speed = maxf(max_speed, speed)
		max_step = maxf(max_step, step)
		max_turn_per_frame = maxf(max_turn_per_frame, turn)
		max_lateral_offset = maxf(max_lateral_offset, absf(attacker.pos.x - start_pos.x))
		worst_distance_regression = maxf(worst_distance_regression, progress_regression)
		# Coming to rest at the intended firing envelope is correct ship behaviour,
		# not a stall. Only count near-zero speed while still outside that envelope.
		var firing_envelope: float = attacker.def.rng * 0.72 + attacker.rad + target.rad + 20.0
		if speed < 2.0 and distance > firing_envelope:
			stalled_frames += 1
			current_stall += 1
			longest_stall = maxi(longest_stall, current_stall)
		else:
			current_stall = 0
		var record := {"frame": frame, "pos": attacker.pos, "vel": attacker.vel,
			"speed": speed, "heading": attacker.rot, "turn": turn, "target_distance": distance}
		samples.append(record)
		if frame % TRACE_EVERY == 0 or frame == 359:
			print("[MOVEMENT_TRACE][COMBAT] frame=%03d t=%.2f pos=%s vel=%s speed=%.1f heading=%.3f d_target=%.1f step=%.2f turn=%.4f" % [
				frame, float(frame + 1) * DT, attacker.pos, attacker.vel, speed, attacker.rot, distance, step, turn])
		previous_pos = attacker.pos
		previous_rot = attacker.rot
		previous_distance = distance

	var closed: float = start_distance - attacker.pos.distance_to(target.pos)
	var moved: float = start_pos.distance_to(attacker.pos)
	var approach_ok: bool = closed > 100.0
	var lateral_ok: bool = max_lateral_offset > 4.0 and max_lateral_offset < 120.0
	var turn_ok: bool = max_turn_per_frame < 0.16
	var stall_ok: bool = longest_stall < 15
	var step_ok: bool = max_step < 20.0
	var regression_ok: bool = worst_distance_regression < 18.0
	print("[MOVEMENT_TRACE][COMBAT_SUMMARY] frames=%d closed=%.1f moved=%.1f lateral=%.1f speed=%.1f..%.1f max_step=%.2f max_turn_frame=%.4f worst_range_regression=%.2f stalled_frames=%d longest_stall=%d" % [
		samples.size(), closed, moved, max_lateral_offset, min_speed, max_speed, max_step,
		max_turn_per_frame, worst_distance_regression, stalled_frames, longest_stall])
	_check(approach_ok, "Combatant made sustained forward progress toward its target.")
	_check(lateral_ok, "Combat strafe stayed measurable and bounded.")
	_check(turn_ok, "Combat hull heading remained continuous between adjacent frames.")
	_check(stall_ok, "Combatant avoided prolonged stalls outside its firing envelope.")
	_check(step_ok, "Combatant position changes remained physically bounded per frame.")
	_check(regression_ok, "Combatant avoided excessive one-frame regressions away from its target.")

func _test_siege_approach() -> void:
	var sim := Sim.new("normal")
	var siege: Ent.Unit = sim.spawn("blue", "anvil", Vector2(DB.CX, DB.H * 0.76), 0.0)[0]
	var objective: Ent.Station = sim.stations.filter(func(st): return st.team == "red" and st.sid == "lightdock")[0]
	siege.slot = objective.pos + Vector2(0.0, 500.0)
	siege.has_slot = true
	siege.aim_tgt = objective
	siege.vel = Vector2.ZERO
	var start_distance: float = siege.pos.distance_to(siege.slot)
	var previous_pos: Vector2 = siege.pos
	var previous_rot: float = siege.rot
	var min_speed := INF
	var max_step := 0.0
	var max_turn_per_frame := 0.0
	var max_lateral_speed := 0.0
	var longest_stall := 0
	var current_stall := 0
	var min_objective_gap := INF
	var frames_moving := 0

	for frame in 600:
		sim.steer_ship(siege, DT, objective)
		var speed: float = siege.vel.length()
		var step: float = siege.pos.distance_to(previous_pos)
		var turn: float = absf(wrapf(siege.rot - previous_rot, -PI, PI))
		var lateral_speed: float = absf(siege.vel.x)
		min_speed = minf(min_speed, speed)
		max_step = maxf(max_step, step)
		max_turn_per_frame = maxf(max_turn_per_frame, turn)
		max_lateral_speed = maxf(max_lateral_speed, lateral_speed)
		min_objective_gap = minf(min_objective_gap, siege.pos.distance_to(objective.pos))
		if step > 0.02:
			frames_moving += 1
		if speed < 1.5 and siege.pos.distance_to(siege.slot) > 35.0:
			current_stall += 1
			longest_stall = maxi(longest_stall, current_stall)
		else:
			current_stall = 0
		if frame % TRACE_EVERY == 0 or frame == 599:
			print("[MOVEMENT_TRACE][SIEGE] frame=%03d t=%.2f pos=%s vel=%s speed=%.1f heading=%.3f d_slot=%.1f d_objective=%.1f step=%.2f turn=%.4f" % [
				frame, float(frame + 1) * DT, siege.pos, siege.vel, speed, siege.rot,
				siege.pos.distance_to(siege.slot), siege.pos.distance_to(objective.pos), step, turn])
		previous_pos = siege.pos
		previous_rot = siege.rot

	var final_slot_gap: float = siege.pos.distance_to(siege.slot)
	var closed: float = start_distance - final_slot_gap
	var approach_ok: bool = closed > 80.0
	var stall_ok: bool = longest_stall < 45
	var turn_ok: bool = max_turn_per_frame < 0.12
	var step_ok: bool = max_step < 20.0
	print("[MOVEMENT_TRACE][SIEGE_SUMMARY] frames=600 closed_to_slot=%.1f final_slot_gap=%.1f min_speed=%.1f max_step=%.2f max_turn_frame=%.4f max_lateral_speed=%.1f min_objective_gap=%.1f moving_frames=%d longest_stall=%d" % [
		closed, final_slot_gap, min_speed, max_step, max_turn_per_frame, max_lateral_speed,
		min_objective_gap, frames_moving, longest_stall])
	_check(approach_ok, "Anvil siege hull advanced toward its assigned stand-off slot.")
	_check(stall_ok, "Anvil siege hull avoided prolonged stalls during its approach.")
	_check(turn_ok, "Anvil siege hull heading remained continuous between adjacent frames.")
	_check(step_ok, "Anvil siege hull position changes remained physically bounded per frame.")
	_check(frames_moving > 120, "Anvil siege hull remained in motion during its approach.")

 
func _test_formation_separation() -> void:
	var sim := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var ships: Array[Ent.Unit] = []
	for i in 5:
		var ship: Ent.Unit = sim.spawn("blue", "vanguard", Vector2(DB.CX - 240.0 + float(i) * 120.0, DB.H * 0.68), 0.0)[0]
		ship.slot = ship.pos
		ship.has_slot = true
		ships.append(ship)
	var target: Ent.Unit = sim.spawn("red", "paladin", Vector2(DB.CX, DB.H * 0.68 - 360.0), PI)[0]
	var min_gap := INF
	var overlap_frames := 0
	var min_envelope_ratio := INF
	for frame in 360:
		sim.t += DT
		for ship in ships:
			sim.steer_ship(ship, DT, target)
		var frame_gap := INF
		for i in ships.size():
			for j in range(i + 1, ships.size()):
				var gap: float = ships[i].pos.distance_to(ships[j].pos)
				frame_gap = minf(frame_gap, gap)
				min_gap = minf(min_gap, gap)
				var envelope: float = ships[i].rad + ships[j].rad
				min_envelope_ratio = minf(min_envelope_ratio, gap / maxf(1.0, envelope))
				if gap < envelope + 8.0:
					overlap_frames += 1
		if frame % TRACE_EVERY == 0 or frame == 359:
			print("[MOVEMENT_TRACE][FORMATION] frame=%03d min_pair_gap=%.1f overlap_pairs=%d" % [
				frame, frame_gap, overlap_frames])
	print("[MOVEMENT_TRACE][FORMATION_SUMMARY] frames=360 ships=%d min_pair_gap=%.1f min_hull_envelope_ratio=%.2f overlap_frames=%d" % [
		ships.size(), min_gap, min_envelope_ratio, overlap_frames])
	_check(overlap_frames == 0, "Combat formation maintained at least 8 px clearance beyond each hull envelope.")

func _test_warped_line_engagement_advance() -> void:
	var sim := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var anchor_y: float = DB.H * 0.68
	var line_id: int = sim.new_line("blue", 0.0, 0.0, anchor_y, DB.CX)
	var line_units: Array[Ent.Unit] = []
	for i in 4:
		var off := Vector2(float(i % 2) * 92.0 - 46.0, float(i / 2) * 76.0)
		var ship: Ent.Unit = sim.spawn("blue", "vanguard", Vector2(DB.CX + off.x, anchor_y + off.y), 0.0)[0]
		ship.line = line_id
		ship.line_off = off
		ship.slot = ship.pos
		ship.has_slot = true
		sim.lines[line_id].units.append(ship)
		line_units.append(ship)
	var target: Ent.Unit = sim.spawn("red", "paladin", Vector2(DB.CX + 24.0, anchor_y - 220.0), PI)[0]
	var moved_anchor := 0.0
	for frame in 300:
		sim.t += DT
		sim._update_lines(DT)
		for ship in line_units:
			if not ship.alive:
				continue
			ship.slot = Vector2(float(sim.lines[line_id].x) + ship.line_off.x,
				float(sim.lines[line_id].y) - sim.fwd_of(ship.team) * ship.line_off.y)
			ship.has_slot = true
			sim.steer_ship(ship, DT, target)
		moved_anchor = absf(float(sim.lines[line_id].y) - anchor_y)
	var in_range: int = line_units.filter(func(ship):
		return ship.alive and ship.pos.distance_to(target.pos) <= ship.def.rng + target.rad
	).size()
	print("[MOVEMENT_TRACE][WARP_LINE] anchor_advance=%.1f ships_in_weapon_range=%d/%d" % [
		moved_anchor, in_range, line_units.size()])
	_check(moved_anchor > 25.0, "Warped battle line continues advancing after first contact.")
	_check(in_range >= 3, "Multiple ships in the deployed line independently close into weapon range.")

func _test_engaged_line_splits_wide_front() -> void:
	var sim := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var anchor_y: float = DB.H * 0.68
	var line_id: int = sim.new_line("blue", 0.0, 0.0, anchor_y, DB.CX)
	for i in 8:
		var x: float = DB.CX + (float(i) - 3.5) * 90.0
		var ship: Ent.Unit = sim.spawn("blue", "vanguard", Vector2(x, anchor_y), 0.0)[0]
		ship.line = line_id
		ship.line_off = Vector2(x - DB.CX, 0.0)
		ship.slot = ship.pos
		ship.has_slot = true
		sim.lines[line_id].units.append(ship)
	var fw: float = sim.fwd_of("blue")
	sim.spawn("red", "paladin", Vector2(DB.CX - 240.0, anchor_y + fw * 100.0), PI)
	sim.spawn("red", "paladin", Vector2(DB.CX + 240.0, anchor_y + fw * 100.0), PI)
	sim._update_lines(DT)
	var live_lines: Array = sim.lines.keys()
	var group_sizes: Array[int] = []
	for id in live_lines:
		group_sizes.append(sim.lines[id].units.size())
	group_sizes.sort()
	print("[MOVEMENT_TRACE][SUBGROUP] lines=%d group_sizes=%s" % [live_lines.size(), group_sizes])
	_check(live_lines.size() == 2, "A wide engaged line facing separated hostile contacts split into two tactical wings.")
	_check(group_sizes.size() == 2 and group_sizes[0] >= 4 and group_sizes[1] >= 4,
		"Both tactical wings retained at least four ships.")
	for id in live_lines:
		for ship in sim.lines[id].units:
			_check(ship.line == int(id), "Every split ship retained exactly one owning battle line.")

## Regression (PR #95 review): a line engaged with one nearby group must not split because some other hostile
## sits far away across the sector. Only contacts inside the line's engagement envelope may widen its front.
func _test_engaged_line_ignores_distant_contacts() -> void:
	var sim := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var anchor_y: float = DB.H * 0.68
	var line_id: int = sim.new_line("blue", 0.0, 0.0, anchor_y, DB.CX)
	for i in 8:
		var x: float = DB.CX + (float(i) - 3.5) * 50.0
		var ship: Ent.Unit = sim.spawn("blue", "vanguard", Vector2(x, anchor_y), 0.0)[0]
		ship.line = line_id
		ship.line_off = Vector2(x - DB.CX, 0.0)
		ship.slot = ship.pos
		ship.has_slot = true
		sim.lines[line_id].units.append(ship)
	var fw: float = sim.fwd_of("blue")
	var near: Ent.Unit = sim.spawn("red", "paladin", Vector2(80.0, anchor_y + fw * 120.0), PI)[0]
	var far: Ent.Unit = sim.spawn("red", "wasp", Vector2(DB.W - 30.0, DB.H * 0.05), PI)[0]
	sim._update_lines(DT)
	var anchor := Vector2(DB.CX, anchor_y)
	print("[MOVEMENT_TRACE][SUBGROUP_DISTANT] lines=%d near=%.0f far=%.0f lateral_spread=%.0f" % [sim.lines.size(),
		anchor.distance_to(near.pos), anchor.distance_to(far.pos), absf(far.pos.x - near.pos.x)])
	_check(absf(far.pos.x - near.pos.x) >= 320.0, "Probe places the two contacts far enough apart to have triggered the old global-spread split.")
	_check(sim.lines.size() == 1, "A line engaged with one nearby group ignores a distant hostile when deciding to split.")

func _check(condition: bool, message: String) -> void:
	if condition:
		print("[MOVEMENT_TRACE] PASS: " + message)
	else:
		failures += 1
		push_error("[MOVEMENT_TRACE] " + message)
