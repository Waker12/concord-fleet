class_name BattleFleets
extends RefCounted
## Battle Fleet Controller. Owns fleet-level intent and formation geometry for every computer-
## controlled side in one tactical sector:
##   * which ships form a fleet, and each ship's persistent lane (slot) inside it;
##   * the fleet anchor: THE one position a formation advances, held or withdraws with;
##   * the fleet objective, stand-off distance, advance vector and hold / withdraw policy;
##   * tactical wings: a wide fleet fighting two separated hostile groups splits into two fleets,
##     each with its own anchor and objective.
## Each tick it writes one goal per member (`Unit.goal`). ShipControl is the only system that
## turns a goal into movement. Nothing else writes a fleet anchor (`Fleet.anchor`).

enum Mode { FORMING, ADVANCING, ENGAGING, HOLDING, GUARDING, WITHDRAWING }
const MODE_NAMES := ["forming", "advancing", "engaging", "holding", "guarding", "withdrawing"]

const OUTGUNNED_HOLD_RATIO := 0.70       # hold if our available force is below 70% of hostile force
const OUTGUNNED_RESUME_RATIO := 0.80     # require an 80% ratio to resume, preventing stance flicker
const REFRESH_S := 0.5
const HOLD_RATIO_RESPONSE := 0.4 # filter sudden frontline-power jumps from staged arrivals
const SPLIT_GAP := 320.0                 # hostile groups must be this far apart across the line
const SPLIT_MIN_MEMBERS := 8
const WING_MIN_MEMBERS := 3
const MERGE_IDLE_S := 8.0
const SPLIT_COOLDOWN_S := 30.0

class Fleet:
	var id := 0
	var team := "blue"
	var tag := -1                 # campaign fleet id (-1: skirmish / scripted group)
	var kind := "line"            # line | captain_wing
	var parent := -1              # wing of this fleet (-1: not a wing)
	var members: Array = []
	var anchor := Vector2.ZERO
	var vel := Vector2.ZERO
	var heading := Vector2.UP
	var mode: int = Mode.FORMING
	var form_t := 0.0
	var objective: Ent.Body = null
	var obj_kind := ""            # ship | structure | none
	var refresh_t := 0.0
	var siege_count := 0
	var engage_dist := 240.0      # stand-off the rear-most shooters need
	var siege_dist := 240.0       # stand-off from a structure that lets the rear-most siege hull reach it
	var cruise := 12.0            # advance speed the slowest cohesive hull can sustain
	var accel := 4.0
	var half_width := 100.0
	var depth := 0.0
	var leash_k := 1.0
	var free := true
	var vacancies: Array = []     # lanes freed by dead / withdrawn ships, reused by reinforcements
	var split_cd := 0.0
	var idle_t := 0.0
	var pending_arrivals := 0     # hulls reserved by Deployment that have not materialised yet
	var anchor_writes := 0        # per-tick counter: must never exceed 1 (single anchor owner)
	var contacts := 0

	func forming() -> bool:
		return mode == Mode.FORMING

	func withdrawing() -> bool:
		return mode == Mode.WITHDRAWING

	func free_engage() -> bool:
		return free

	func moving() -> bool:
		return vel.length_squared() > 4.0

	func front_distance(p: Vector2) -> float:
		return anchor.distance_to(p)

var sim
var fleets: Dictionary = {}
var main_ids := {}
var _next_id := 1
var hold := {"blue": false, "red": false}
var _hold_t := 0.0
var _hold_ratio := {"blue": 1.0, "red": 1.0}
var _hold_ratio_ready := {"blue": false, "red": false}
var _dead_ids: Array = []

func _init(s) -> void:
	sim = s

# ------------------------------------------------------------------ membership
func create(team: String, anchor: Vector2, heading := Vector2.INF, tag := -1, parent := -1) -> Fleet:
	var f := Fleet.new()
	f.id = _next_id
	_next_id += 1
	f.team = team
	f.tag = tag
	f.parent = parent
	f.anchor = anchor
	f.heading = _default_heading(team) if heading == Vector2.INF else heading.normalized()
	fleets[f.id] = f
	return f

func _default_heading(team: String) -> Vector2:
	return Vector2(0.0, sim.fwd_of(team))

func fleet_of(u: Ent.Unit) -> Fleet:
	return fleets.get(u.fleet_id) if u.fleet_id >= 0 else null

func fleet_for_tag(team: String, tag: int) -> Fleet:
	if tag < 0:
		return null
	for f in fleets.values():
		if f.team == team and f.tag == tag and f.parent < 0 and f.kind == "line":
			return f
	return null

## A friendly, already-assembled line fleet whose anchor is close to `p` (reinforcements join it).
func nearby_fleet(team: String, p: Vector2, radius: float) -> Fleet:
	var best: Fleet = null
	var best_d := radius
	for f in fleets.values():
		if f.team == team and f.kind == "line" and f.parent < 0 and not f.members.is_empty() and f.mode != Mode.WITHDRAWING:
			var d: float = f.anchor.distance_to(p)
			if d < best_d:
				best_d = d
				best = f
	return best

func team_fleets(team: String) -> Array:
	var out: Array = []
	for f in fleets.values():
		if f.team == team:
			out.append(f)
	return out

func main_fleet(team: String) -> Fleet:
	if main_ids.has(team) and fleets.has(main_ids[team]):
		return fleets[main_ids[team]]
	var lp: Dictionary = DB.LINES.get(team, DB.LINES.blue)
	var f := create(team, Vector2(DB.CX, float(lp.start)))
	main_ids[team] = f.id
	return f

## The persistent wing of the player's captain (flies with it; anchor follows the captain).
func wing_fleet() -> Fleet:
	for f in fleets.values():
		if f.kind == "captain_wing":
			return f
	var wf := create("blue", sim.captain.pos if sim.captain != null else Vector2(DB.CX, DB.H * 0.7))
	wf.kind = "captain_wing"
	wf.leash_k = 2.4
	wf.mode = Mode.ADVANCING
	return wf

## Lanes for `items` (footprints) joining fleet `f`: reuse freed lanes first, then pack behind the last row.
func plan_lanes(f: Fleet, items: Array) -> Array:
	var lanes: Array = []
	lanes.resize(items.size())
	var rest: Array = []
	var rest_idx: Array = []
	var used: Array = []
	for i in items.size():
		var best := -1
		var best_slack := INF
		for k in f.vacancies.size():
			if used.has(k):
				continue
			var slack: float = float(f.vacancies[k].clear) - float(items[i].clear)
			if slack >= -2.0 and slack < best_slack:
				best_slack = slack
				best = k
		if best >= 0:
			used.append(best)
			lanes[i] = f.vacancies[best].lane
		else:
			rest.append(items[i])
			rest_idx.append(i)
	if not rest.is_empty():
		var packed: Array = FleetGeometry.pack(rest, f.depth if not f.members.is_empty() else 0.0)
		for j in rest_idx.size():
			lanes[rest_idx[j]] = packed[j]
	return lanes

func claim_vacancies(f: Fleet, lanes: Array) -> void:
	for lane in lanes:
		for k in f.vacancies.size():
			if f.vacancies[k].lane.is_equal_approx(lane):
				f.vacancies.remove_at(k)
				break

## Add ships to a fleet. Lanes default to the planned ones; pass explicit lanes to keep a drop position.
func join(f: Fleet, units: Array, lanes: Array = []) -> void:
	var items: Array = []
	for u in units:
		items.append(FleetGeometry.footprint_of_unit(u))
	if lanes.is_empty():
		lanes = plan_lanes(f, items)
	claim_vacancies(f, lanes)
	for i in units.size():
		var u: Ent.Unit = units[i]
		if u.fleet_id >= 0 and u.fleet_id != f.id:
			release(u)
		if not f.members.has(u):
			f.members.append(u)
		u.fleet_id = f.id
		u.scripted = false
		u.lane = lanes[i]
		var wp: Vector2 = FleetGeometry.to_world(f.anchor, f.heading, u.lane)
		u.goal = wp
		u.has_goal = true
		f.depth = maxf(f.depth, u.lane.y + u.length * 0.5 + FleetGeometry.gap_of(DB.ship_class(u.ship)))
	f.refresh_t = 0.0

## Re-pack every lane of a fleet from scratch (scripted setups that change roles after deployment).
func repack(f: Fleet) -> void:
	if f == null or f.members.is_empty():
		return
	var items: Array = []
	for u in f.members:
		items.append(FleetGeometry.footprint_of_unit(u))
	var lanes: Array = FleetGeometry.pack(items)
	f.vacancies.clear()
	f.depth = 0.0
	for i in f.members.size():
		var u: Ent.Unit = f.members[i]
		u.lane = lanes[i]
		f.depth = maxf(f.depth, u.lane.y + u.length * 0.5 + FleetGeometry.gap_of(DB.ship_class(u.ship)))
	f.refresh_t = 0.0

func release(u: Ent.Unit) -> void:
	if u.fleet_id < 0:
		return
	var f: Fleet = fleets.get(u.fleet_id)
	u.fleet_id = -1
	if f == null:
		return
	f.members.erase(u)
	if f.kind == "line" and u.alive:
		var fp := FleetGeometry.footprint_of_unit(u)
		f.vacancies.append({"lane": u.lane, "clear": fp.clear})

## Keep a vacant lane's record when a ship dies / leaves (so reinforcements reuse it).
func _vacate(f: Fleet, u: Ent.Unit) -> void:
	var fp := FleetGeometry.footprint_of_unit(u)
	f.vacancies.append({"lane": u.lane, "clear": fp.clear})

## Hysteresis keeps a side from oscillating between attack and hold as damage fluctuates.
static func should_hold(own_power: float, enemy_power: float, already_holding := false) -> bool:
	if enemy_power <= 0.0:
		return false
	var resume_ratio: float = OUTGUNNED_RESUME_RATIO if already_holding else OUTGUNNED_HOLD_RATIO
	return maxf(0.0, own_power) / enemy_power < resume_ratio

func is_holding(team: String) -> bool:
	return bool(hold.get(team, false))

## Mean forward position of a team's line fleets (drives the shared front marker).
func team_front_y(team: String) -> float:
	var sum := 0.0
	var n := 0
	for f in fleets.values():
		if f.team == team and f.kind == "line" and not f.members.is_empty():
			sum += f.anchor.y
			n += 1
	if n == 0:
		return float(DB.LINES.get(team, DB.LINES.blue).start)
	return sum / float(n)

func anchor_writes_max() -> int:
	var m := 0
	for f in fleets.values():
		m = maxi(m, f.anchor_writes)
	return m

# ------------------------------------------------------------------ tick
func update(dt: float) -> void:
	_adopt_orphans()
	_hold_t -= dt
	if _hold_t <= 0.0:
		_hold_t = REFRESH_S
		_refresh_hold()
	_dead_ids.clear()
	for id in fleets.keys():
		var f: Fleet = fleets[id]
		f.anchor_writes = 0
		_prune(f)
		if f.members.is_empty():
			if f.kind != "captain_wing" and f.pending_arrivals <= 0:
				_dead_ids.append(id)
			continue
		if f.kind == "captain_wing":
			_update_wing(f)
		else:
			_update_line(f, dt)
	for id in _dead_ids:
		fleets.erase(id)
		for t in main_ids.keys():
			if main_ids[t] == id:
				main_ids.erase(t)

func _adopt_orphans() -> void:
	for u in sim.units:
		if not u.alive or u.fleet_id >= 0 or u.scripted or u.captain or u.convoy or u.leave_t >= 0.0:
			continue
		if u.team != "blue" and u.team != "red":
			continue
		if u.wing:
			join(wing_fleet(), [u], [Vector2.ZERO])
			continue
		# spawned outside the deployment controller: keep its position as its lane (no snap)
		var f := main_fleet(u.team)
		var lane: Vector2 = FleetGeometry.to_lane(f.anchor, f.heading, u.pos)
		join(f, [u], [lane])

func _prune(f: Fleet) -> void:
	var i := f.members.size() - 1
	while i >= 0:
		var u: Ent.Unit = f.members[i]
		if not u.alive or u.fleet_id != f.id or u.leave_t >= 0.0 or (f.kind == "line" and u.wing):
			if u.alive and u.fleet_id == f.id and u.leave_t >= 0.0:
				u.fleet_id = -1
			if f.kind == "line":
				_vacate(f, u)
			if u.fleet_id == f.id:
				u.fleet_id = -1
			f.members.remove_at(i)
		i -= 1

func _refresh_hold() -> void:
	for team in ["blue", "red"]:
		if bool(sim.cfg.get("tutorial_aggressive", false)):
			hold[team] = false
			_hold_ratio[team] = 1.0
			_hold_ratio_ready[team] = false
			continue
		var own: float = sim.power(team)
		var foe: float = sim.power(sim.other(team))
		if foe <= 0.0:
			hold[team] = false
			_hold_ratio[team] = 1.0
			_hold_ratio_ready[team] = false
			continue
		var observed_ratio: float = maxf(0.0, own) / foe
		if not bool(_hold_ratio_ready[team]):
			# Preserve the immediate opening decision; smooth only later power swings.
			_hold_ratio[team] = observed_ratio
			_hold_ratio_ready[team] = true
		else:
			_hold_ratio[team] = lerpf(float(_hold_ratio[team]), observed_ratio, HOLD_RATIO_RESPONSE)
		hold[team] = should_hold(float(_hold_ratio[team]), 1.0, bool(hold[team]))

# ------------------------------------------------------------------ the player's wing
func _update_wing(f: Fleet) -> void:
	var c: Ent.Unit = sim.captain
	if c != null and c.alive:
		f.anchor = c.pos
		f.heading = Vector2(sin(c.rot), -cos(c.rot))
		f.anchor_writes += 1
	f.free = sim.wing_free and not hold["blue"]
	f.mode = Mode.ADVANCING
	for u in f.members:
		if c == null or not c.alive:
			u.goal = u.pos
		else:
			var off: Vector2 = u.woff if u.woff != Vector2.INF else sim.wing_offset(u.wslot)
			u.goal = c.pos + off.rotated(c.rot)
		u.has_goal = true
		u.lane = Vector2.ZERO

# ------------------------------------------------------------------ line fleets
func _update_line(f: Fleet, dt: float) -> void:
	f.form_t = maxf(0.0, f.form_t - dt)
	f.split_cd = maxf(0.0, f.split_cd - dt)
	f.refresh_t -= dt
	if f.refresh_t <= 0.0:
		f.refresh_t = REFRESH_S
		_refresh_stats(f)
		_pick_objective(f)
		_maybe_split(f)
		_maybe_merge(f)
		if f.members.is_empty():
			return
	var stance: String = sim.stance if f.team == "blue" else "push"
	var team_hold: bool = bool(hold[f.team])
	var target: Vector2 = f.anchor
	var v_cap: float = f.cruise
	var mode: int = Mode.ADVANCING
	var face: Vector2 = f.heading
	var guard_pt: Vector2 = _guard_point(f)
	if f.form_t > 0.0:
		mode = Mode.FORMING
		target = f.anchor
	elif stance == "retreat" and f.team == "blue":
		mode = Mode.WITHDRAWING
		target = _home_point(f)
		v_cap = f.cruise * 1.25
	elif stance == "hold" or team_hold or _defending(f):
		mode = Mode.GUARDING if guard_pt != Vector2.INF else Mode.HOLDING
		target = guard_pt if guard_pt != Vector2.INF else f.anchor
		if f.objective != null and f.objective.alive:
			face = (f.objective.pos - f.anchor)
	else:
		var obj: Ent.Body = f.objective
		if obj != null and obj.alive:
			var to: Vector2 = obj.pos - f.anchor
			var d: float = to.length()
			var stand: float = (f.siege_dist if f.obj_kind == "structure" and f.siege_count > 0 else f.engage_dist) + (obj.rad * 0.5 if f.obj_kind == "structure" else 0.0)
			face = to
			if d > stand:
				target = obj.pos - to / maxf(d, 1.0) * stand
				mode = Mode.ADVANCING if d > stand + f.engage_dist * 0.6 else Mode.ENGAGING
			else:
				target = f.anchor
				mode = Mode.ENGAGING
		else:
			# nothing to fight: press on toward the far side of the arena
			target = Vector2(f.anchor.x, DB.H * (0.12 if sim.fwd_of(f.team) < 0.0 else 0.88))
	f.mode = mode
	f.free = mode != Mode.WITHDRAWING
	_step_anchor(f, dt, target, v_cap)
	_step_heading(f, dt, face)
	_assign_goals(f)

## Defender: a campaign garrison on its own ground, or a fleet with nothing worth pursuing, waits at its guard point.
func _defending(f: Fleet) -> bool:
	if not sim.campaign or bool(sim.cfg.get("tutorial_aggressive", false)):
		return false
	if sim.structures_left(f.team) <= 0 and not sim.flag[f.team].alive:
		return false
	return sim.structures_left(sim.other(f.team)) == 0 and not sim.flag[sim.other(f.team)].alive

func _guard_point(f: Fleet) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for s in sim.stations:
		if s.alive and s.team == f.team:
			sum += s.pos
			n += 1
	if sim.flag[f.team].alive:
		sum += sim.flag[f.team].pos
		n += 1
	if n == 0:
		if sim.campaign:
			return Vector2.INF
		return Vector2(DB.CX, float(DB.LINES[f.team].hold))
	var centre: Vector2 = sum / float(n)
	var dir: Vector2 = Vector2(0.0, sim.fwd_of(f.team))
	if f.objective != null and f.objective.alive:
		dir = (f.objective.pos - centre).normalized()
	return Vector2(clampf(centre.x + dir.x * 150.0, 80.0, DB.W - 80.0), clampf(centre.y + dir.y * 150.0, 80.0, DB.H - 80.0))

func _home_point(f: Fleet) -> Vector2:
	if sim.flag[f.team].alive:
		return sim.flag[f.team].pos + Vector2(0.0, sim.fwd_of(f.team) * 110.0)
	var sum := Vector2.ZERO
	var n := 0
	for s in sim.stations:
		if s.alive and s.team == f.team:
			sum += s.pos
			n += 1
	if n > 0:
		return sum / float(n)
	return Vector2(f.anchor.x, DB.H - 100.0 if sim.fwd_of(f.team) < 0.0 else 100.0)

func _refresh_stats(f: Fleet) -> void:
	var slow := INF
	var acc_min := INF
	var shooters: Array = []
	var siege := 0
	var siege_stand := INF
	var far_x := 0.0
	var lag := 0
	var n := f.members.size()
	for u in f.members:
		var prof: Dictionary = ShipControl.profile_of(u)
		var v: float = float(u.def.sp) * 1.15 * u.sp_k * (0.6 if u.slow_t > 0.0 else 1.0)
		var d_goal: float = u.pos.distance_to(u.goal) if u.has_goal else 0.0
		var straggler: bool = d_goal > 360.0
		if not straggler:
			slow = minf(slow, v)
		if d_goal > 90.0 + u.rad:
			lag += 1
		acc_min = minf(acc_min, float(u.def.acc) * float(prof.acc_k))
		far_x = maxf(far_x, absf(u.lane.x) + u.rad)
		var is_siege: bool = u.def.has("siege_weapon") or int(u.def.get("siege", 0)) > 0
		if is_siege:
			siege += 1
			siege_stand = minf(siege_stand, float(u.def.rng) * sim.range_k * 0.82 - u.lane.y)
		elif int(u.def.get("melee", 0)) == 0 and float(u.def.rng) >= 90.0 and not (not u.def.w.is_empty() and u.def.w[0].t == "heal"):
			shooters.append(float(u.def.rng) * 0.82 - u.lane.y)
	if slow == INF:
		slow = 12.0
	f.siege_count = siege
	f.siege_dist = clampf(siege_stand, 60.0, 420.0) if siege > 0 else f.engage_dist
	f.half_width = maxf(60.0, far_x)
	f.accel = maxf(0.6, acc_min * 0.6)
	# the fleet does not wait for a distant minority: only a majority of laggards slows the anchor
	var wait: float = 1.0 if float(lag) / maxf(1.0, float(n)) <= 0.34 else 0.4
	# battle tempo matches the original design: the line marches at its slowest hull's speed, held to 12-18 px/s
	f.cruise = clampf(slow * 0.9, 12.0, 18.0) * wait
	if shooters.is_empty():
		f.engage_dist = 200.0
	else:
		shooters.sort()
		f.engage_dist = clampf(float(shooters[int(floor(float(shooters.size() - 1) * 0.25))]), 120.0, 480.0)

## Choose and keep the fleet objective. Ships first (close hostile contact), then structures, then
## the nearest hostile anywhere. Hysteresis keeps the objective stable.
func _pick_objective(f: Fleet) -> void:
	var reach: float = maxf(f.engage_dist * 1.7, 380.0)
	if f.siege_count > 0:
		f.contacts = 0
		for e in sim.foes(f.team):
			if f.anchor.distance_squared_to(e.pos) < reach * reach:
				f.contacts += 1
		if _pick_structure(f):
			return   # a fleet with siege hulls drives to the structural envelope; its screens fight ships on the way
	var keep: Ent.Body = f.objective
	if keep != null and (not keep.alive or f.anchor.distance_to(keep.pos) > reach * 1.5):
		keep = null
	var best: Ent.Body = null
	var best_d := INF
	var contacts := 0
	for e in sim.foes(f.team):
		var d: float = f.anchor.distance_to(e.pos)
		if d < reach:
			contacts += 1
		if d < best_d and (d < reach or keep == null):
			best_d = d
			best = e
	f.contacts = contacts
	if best != null and best_d < reach:
		if keep != null and f.obj_kind == "ship" and keep.pos.distance_to(f.anchor) <= best_d * 1.25 + 40.0:
			best = keep
		f.objective = best
		f.obj_kind = "ship"
		return
	if keep != null and f.obj_kind == "structure":
		f.objective = keep
		return
	if _pick_structure(f):
		return
	if best != null:
		f.objective = best
		f.obj_kind = "ship"
		return
	f.objective = null
	f.obj_kind = "none"

## The nearest hostile structure (or flagship) becomes the fleet objective. False when none stands.
func _pick_structure(f: Fleet) -> bool:
	var keep: Ent.Body = f.objective
	if keep != null and f.obj_kind == "structure" and keep.alive:
		return true
	var sbest: Ent.Body = null
	var sd := INF
	for s in sim.stations:
		if s.alive and sim.hostile(f.team, s.team) and s.team != "civ":
			var d2: float = f.anchor.distance_to(s.pos)
			if d2 < sd:
				sd = d2
				sbest = s
	var ef: Ent.Flag = sim.flag[sim.other(f.team)]
	if ef.alive and sim.hostile(f.team, ef.team) and f.anchor.distance_to(ef.pos) < sd:
		sbest = ef
	if sbest == null:
		return false
	f.objective = sbest
	f.obj_kind = "structure"
	return true

# ------------------------------------------------------------------ the anchor (single writer)
func _step_anchor(f: Fleet, dt: float, target: Vector2, v_cap: float) -> void:
	var to: Vector2 = target - f.anchor
	var d: float = to.length()
	var v_des := Vector2.ZERO
	if d > 1.0:
		v_des = to / d * minf(v_cap, sqrt(2.0 * f.accel * maxf(0.0, d - 2.0)))
	var dv: Vector2 = v_des - f.vel
	var lim: float = f.accel * dt
	if dv.length() > lim:
		dv = dv.normalized() * lim
	f.vel += dv
	f.anchor += f.vel * dt
	f.anchor.x = clampf(f.anchor.x, 20.0, DB.W - 20.0)
	f.anchor.y = clampf(f.anchor.y, 20.0, DB.H - 20.0)
	f.anchor_writes += 1

## The formation swings toward its objective no faster than its slowest outer hull can follow.
func _step_heading(f: Fleet, dt: float, face: Vector2) -> void:
	if face.length_squared() < 4.0:
		return
	var want: float = atan2(face.y, face.x)
	var cur: float = atan2(f.heading.y, f.heading.x)
	var err: float = wrapf(want - cur, -PI, PI)
	var w_max: float = clampf(0.5 * f.cruise / maxf(120.0, f.half_width), 0.02, 0.35)
	var step: float = clampf(err * 0.8, -w_max, w_max) * dt
	f.heading = Vector2.from_angle(cur + step)

func _assign_goals(f: Fleet) -> void:
	var fall_back: float = 240.0
	for u in f.members:
		var lane: Vector2 = u.lane
		if u.regroup:
			lane = Vector2(lane.x, lane.y + fall_back + u.length)
		var p: Vector2 = FleetGeometry.to_world(f.anchor, f.heading, lane)
		u.goal = Vector2(clampf(p.x, 24.0, DB.W - 24.0), clampf(p.y, 24.0, DB.H - 24.0))
		u.has_goal = true

# ------------------------------------------------------------------ tactical wings
## A wide, engaged fleet facing two genuinely separated hostile groups splits into two wings (left and
## right of its own axis, so wings never cross). Contacts that are far from the fleet are ignored.
func _maybe_split(f: Fleet) -> void:
	if f.parent >= 0 or f.split_cd > 0.0 or f.members.size() < SPLIT_MIN_MEMBERS:
		return
	if f.mode != Mode.ENGAGING and f.mode != Mode.ADVANCING:
		return
	# contacts count only once they are about to be engaged: well inside the fleet's reach plus its own width
	var reach: float = maxf(f.engage_dist * 1.35 + 260.0, 460.0)
	var right := Vector2(-f.heading.y, f.heading.x)
	var lats: Array = []
	for e in sim.foes(f.team):
		var rel: Vector2 = e.pos - f.anchor
		if rel.dot(f.heading) < -40.0 or rel.length() > reach:
			continue
		lats.append(rel.dot(right))
	for s in sim.stations:
		if s.alive and sim.hostile(f.team, s.team) and s.team != "civ":
			var rel2: Vector2 = s.pos - f.anchor
			if rel2.dot(f.heading) > -40.0 and rel2.length() <= reach:
				lats.append(rel2.dot(right))
	if lats.size() < 2:
		return
	lats.sort()
	var gap_at := -1
	var best_gap := 0.0
	for i in range(1, lats.size()):
		var g: float = float(lats[i]) - float(lats[i - 1])
		if g > best_gap:
			best_gap = g
			gap_at = i
	if best_gap < SPLIT_GAP:
		return
	var split_lat: float = (float(lats[gap_at]) + float(lats[gap_at - 1])) * 0.5
	var left: Array = []
	var right_m: Array = []
	for u in f.members:
		var lat_u: float = (u.pos - f.anchor).dot(right)
		(left if lat_u < split_lat else right_m).append(u)
	if left.size() < WING_MIN_MEMBERS or right_m.size() < WING_MIN_MEMBERS:
		return
	var wing := create(f.team, _front_centre(right_m, f), f.heading, f.tag, f.id)
	wing.vel = f.vel
	wing.free = true
	wing.split_cd = SPLIT_COOLDOWN_S
	f.split_cd = SPLIT_COOLDOWN_S
	for u in right_m:
		f.members.erase(u)
		wing.members.append(u)
		u.fleet_id = wing.id
		u.lane = FleetGeometry.to_lane(wing.anchor, wing.heading, u.pos)   # keep the real position: no reshuffle
		wing.depth = maxf(wing.depth, u.lane.y + u.length * 0.5 + 40.0)
	# the remaining wing re-bases its anchor on its own members, keeping every ship where it is
	var new_anchor := _front_centre(left, f)
	for u in left:
		u.lane = FleetGeometry.to_lane(new_anchor, f.heading, u.pos)
	f.anchor = new_anchor
	f.anchor_writes += 1
	f.objective = null
	wing.refresh_t = 0.0
	f.refresh_t = 0.0

func _front_centre(members: Array, f: Fleet) -> Vector2:
	var c := Vector2.ZERO
	var front := -INF
	for u in members:
		c += u.pos
		front = maxf(front, (u.pos - f.anchor).dot(f.heading))
	c /= float(members.size())
	var base: Vector2 = f.anchor + f.heading * front
	var right := Vector2(-f.heading.y, f.heading.x)
	return base + right * (c - base).dot(right)

## Wings rejoin their parent once nothing hostile is near either of them.
func _maybe_merge(f: Fleet) -> void:
	if f.parent < 0:
		return
	var parent: Fleet = fleets.get(f.parent)
	if parent == null:
		f.parent = -1
		return
	if f.contacts > 0 or parent.contacts > 0:
		f.idle_t = 0.0
		return
	f.idle_t += REFRESH_S
	if f.idle_t < MERGE_IDLE_S or f.split_cd > 0.0 or f.anchor.distance_to(parent.anchor) > 520.0:
		return
	for u in f.members.duplicate():
		f.members.erase(u)
		parent.members.append(u)
		u.fleet_id = parent.id
		u.lane = FleetGeometry.to_lane(parent.anchor, parent.heading, u.pos)
		parent.depth = maxf(parent.depth, u.lane.y + u.length * 0.5 + 40.0)
	parent.split_cd = SPLIT_COOLDOWN_S
