class_name ShipControl
extends RefCounted
## The ONLY system that moves a hull. A ship's owner (its battle fleet, the player, or a director
## script) writes `goal`; ShipControl turns that into a behaviour state and flies the hull with
## class-dependent thrust, braking and turn rates. Nothing else writes `pos`, `vel` or `rot` of a
## fighting ship (departures are handled by Deployment, which owns ships with `leave_t >= 0`).
##
## Weight is physical, not cosmetic: every class has its own forward / reverse / lateral thrust
## limits and angular acceleration, so a light hull can strafe and snap around while a capital
## builds speed and swings its bows slowly.

enum State { IDLE, ARRIVING, FORMING, ADVANCING, ENGAGING, ATTACKING_STRUCTURE, SCREENING, INTERCEPTING,
	STRAFING, REGROUPING, RETREATING, WITHDRAWING, PLAYER, SCRIPTED }

const STATE_NAMES := ["idle", "arriving", "forming up", "advancing", "engaging", "attacking structure", "screening",
	"intercepting", "strafing", "regrouping", "retreating", "withdrawing", "player", "scripted"]

## Handling by class. `acc_k` scales the hull's engine acceleration into usable thrust, `brake_k` is
## the braking authority relative to that thrust, `lat` the sideways thrust fraction, `ang` angular
## acceleration (rad/s^2), `turn` the top turn rate, `leash` how far a hull may leave its lane to
## pursue a target, `tau` its thrust response time (heavier hulls respond more slowly).
const PROFILE := {
	"light": {"acc_k": 1.0, "brake_k": 1.1, "lat": 0.65, "ang": 5.5, "turn": 1.9, "leash": 340.0, "tau": 0.35},
	"medium": {"acc_k": 0.7, "brake_k": 0.9, "lat": 0.28, "ang": 1.9, "turn": 0.95, "leash": 230.0, "tau": 0.55},
	"large": {"acc_k": 0.45, "brake_k": 0.7, "lat": 0.10, "ang": 0.75, "turn": 0.36, "leash": 140.0, "tau": 0.9},
	"capital": {"acc_k": 0.30, "brake_k": 0.55, "lat": 0.05, "ang": 0.30, "turn": 0.22, "leash": 80.0, "tau": 1.3},
}
const CELL := 256.0
const AVOID_GAP := 16.0

var sim
var _grid := {}
var _cell_pool: Array = []
var tick_count := 0

func _init(s) -> void:
	sim = s

## Extra weight inside a class: hulls longer than the 60 px medium reference build speed, brake, turn
## and strafe progressively worse (sqrt of length ratio). Hulls at or under the reference keep the
## class profile unchanged, so lights stay snappy and capitals feel heaviest.
const MASS_REF_LEN := 60.0
static func mass_k(u: Ent.Unit) -> float:
	return maxf(1.0, sqrt(u.length / MASS_REF_LEN))

static func profile_of(u: Ent.Unit) -> Dictionary:
	return PROFILE[DB.ship_class(u.ship)]

# ------------------------------------------------------------------ ownership API
## A script (director brain) takes ownership of this hull's goal. Fleets release the ship.
func set_goal(u: Ent.Unit, p: Vector2) -> void:
	if not u.scripted:
		u.scripted = true
		sim.fleets.release(u)
	u.goal = p
	u.has_goal = true

# ------------------------------------------------------------------ per-tick broadphase
func begin_tick() -> void:
	tick_count += 1
	for k in _grid:
		var cell: Array = _grid[k]
		cell.clear()
		_cell_pool.append(cell)
	_grid.clear()
	for u in sim.units:
		if not u.alive or u.leave_t >= 0.0:
			continue
		var key := Vector2i(int(floor(u.pos.x / CELL)), int(floor(u.pos.y / CELL)))
		var cell2: Array
		if _grid.has(key):
			cell2 = _grid[key]
		else:
			cell2 = _cell_pool.pop_back() if not _cell_pool.is_empty() else []
			_grid[key] = cell2
		cell2.append(u)

# ------------------------------------------------------------------ behaviour state
## Decide this hull's explicit state and the point it should fly to. Returns the destination.
func plan(u: Ent.Unit, tg, dt: float) -> Vector2:
	var f = sim.fleets.fleet_of(u)
	var prof: Dictionary = profile_of(u)
	if u.warp_t > 0.0:
		u.ctl = State.ARRIVING
		return u.pos
	if u.captain:
		u.ctl = State.PLAYER
		return u.goal if u.has_goal else u.pos
	if u.scripted or f == null:
		u.ctl = State.SCRIPTED if u.has_goal else State.IDLE
		return u.goal if u.has_goal else u.pos
	var lane_pt: Vector2 = u.goal if u.has_goal else u.pos
	var d_lane: float = u.pos.distance_to(lane_pt)
	if f.withdrawing():
		u.ctl = State.RETREATING if sim.stance == "retreat" else State.WITHDRAWING
		return lane_pt
	if u.regroup:
		u.ctl = State.REGROUPING
		return lane_pt
	if f.forming():
		u.ctl = State.FORMING
		return lane_pt
	var siege_ship: bool = u.def.has("siege_weapon") or int(u.def.get("siege", 0)) > 0
	# a siege hull drives to its structural firing envelope and stays there
	if siege_ship:
		var objective: Ent.Body = u.obj
		if objective != null and objective.alive:
			u.ctl = State.ATTACKING_STRUCTURE
			return _siege_point(u, objective, lane_pt, f)
		if tg != null and tg.alive and (tg.kind == Ent.STATION or tg.kind == Ent.FLAG):
			u.ctl = State.ATTACKING_STRUCTURE
			return _siege_point(u, tg, lane_pt, f)
	if tg == null or not tg.alive or not f.free_engage():
		u.ctl = State.FORMING if d_lane > _tolerance(u, f) * 2.2 else (State.ADVANCING if f.moving() else State.ENGAGING)
		return lane_pt
	var siege_present: bool = f.siege_count > 0
	var leash: float = float(prof.leash) * f.leash_k
	if u.role == "front" and siege_present and not (tg.kind == Ent.STATION or tg.kind == Ent.FLAG):
		# screens protect the siege line: hold the lane unless a hostile is already on top of it
		leash = minf(leash, 120.0)
		u.ctl = State.INTERCEPTING if tg.pos.distance_to(lane_pt) < float(u.def.rng) * 0.7 else State.SCREENING
		if u.ctl == State.SCREENING:
			return lane_pt
	else:
		u.ctl = State.ENGAGING
	# attack run: advance the lane point toward the target's firing envelope, within the leash
	var radial: Vector2 = lane_pt - tg.pos
	var dist: float = radial.length()
	if dist < 1.0:
		radial = Vector2.UP
		dist = 1.0
	radial /= dist
	var want: float = _firing_range(u, tg)
	var adv: float = clampf(dist - want, 0.0, leash)
	var dest: Vector2 = lane_pt - radial * adv
	# light hulls commit to one side of the target for the whole run, then fly a deliberate pass
	if u.size == "s" and tg is Ent.Unit:
		if u.run_side == 0.0:
			u.run_side = -1.0 if (u.id + tg.id) % 2 == 0 else 1.0
		var tangent := Vector2(radial.y, -radial.x)
		dest += tangent * u.run_side * 70.0
		u.ctl = State.STRAFING
	return dest

## Where a siege hull holds: on the approach axis, at 80% of its reach, never ahead of its screen.
func _siege_point(u: Ent.Unit, objective: Ent.Body, lane_pt: Vector2, f) -> Vector2:
	var melee: bool = int(u.def.get("melee", 0)) > 0
	var axis: Vector2 = lane_pt - objective.pos
	if axis.length_squared() < 4.0:
		axis = Vector2(0.0, -sim.fwd_of(u.team))
	var lane_dist: float = axis.length()
	axis = axis.normalized()
	var stand: float = (objective.rad + u.rad + 6.0) if melee else float(u.def.rng) * 0.8
	if not melee:
		stand = maxf(stand, f.front_distance(objective.pos) + 70.0)
	if lane_dist <= stand and not melee:
		return lane_pt
	return objective.pos + axis * stand

func _firing_range(u: Ent.Unit, tg) -> float:
	var min_range: float = tg.rad + u.rad + 28.0
	var k: float = 0.84 if int(u.def.get("siege", 0)) > 0 else 0.72
	return clampf(float(u.def.rng) * k, min_range, maxf(min_range, float(u.def.rng) - 12.0))

func _tolerance(u: Ent.Unit, f) -> float:
	return 40.0 + u.rad * 0.6

## Damaged hulls fall back behind the line to repair, then rejoin (an explicit REGROUPING state).
func update_health(u: Ent.Unit, dt: float) -> void:
	if u.captain or u.wing:
		u.regroup = false
		return
	var hf: float = u.hp / maxf(1.0, u.maxhp)
	var th: float = 0.2 if u.def.get("cap", 0) else 0.3
	if not u.regroup and hf < th and sim.t - u.last_hit < 6.0:
		u.regroup = true
	if u.regroup and hf > 0.6:
		u.regroup = false
	if u.regroup and sim.t - u.last_hit > 4.0:
		u.hp = minf(u.maxhp, u.hp + u.maxhp * 0.025 * dt)

# ------------------------------------------------------------------ flight
func fly(u: Ent.Unit, dt: float, dest: Vector2, tg) -> void:
	var def: Dictionary = u.def
	var prof: Dictionary = profile_of(u)
	var mk: float = mass_k(u)
	var acc: float = float(def.acc) * float(prof.acc_k) / mk
	var max_v: float = float(def.sp) * 1.15 * u.sp_k * (0.6 if u.slow_t > 0.0 else 1.0)
	if sim.stance == "retreat" and u.team == "blue" and not u.captain:
		max_v *= 1.25
	var dv: Vector2 = dest - u.pos
	var d: float = dv.length()
	var aim_t = u.aim_tgt if u.aim_tgt != null else (tg if (int(def.get("aimHull", 0)) > 0 or def.has("siege_weapon")) and tg != null else null)
	# ---- desired velocity: head for the point, brake with the class's real braking authority
	var brake_decel: float = maxf(0.5, acc * float(prof.brake_k))
	var hold_r := 6.0
	var v_brake: float = sqrt(maxf(0.0, 2.0 * brake_decel * maxf(0.0, d - hold_r)))
	var v_des := Vector2.ZERO
	if d > 0.5:
		v_des = dv / d * minf(max_v, v_brake)
	v_des += _avoid(u, max_v)
	# ---- heading
	var fwd_h: float = 0.0 if u.team == "blue" else PI
	var fh = sim.fleets.fleet_of(u)
	if fh != null:
		fwd_h = atan2(fh.heading.x, -fh.heading.y)
	var want_rot: float
	var siege_in_range: bool = def.has("siege_weapon") and aim_t != null and aim_t.alive and u.pos.distance_to(aim_t.pos) <= float(def.rng) + 24.0
	var strafing: bool = u.ctl == State.STRAFING and tg != null and tg.alive
	if siege_in_range or (aim_t != null and aim_t.alive and (strafing or d < 40.0)):
		want_rot = atan2(aim_t.pos.x - u.pos.x, -(aim_t.pos.y - u.pos.y))
	elif strafing:
		want_rot = atan2(tg.pos.x - u.pos.x, -(tg.pos.y - u.pos.y))
	elif d > 40.0:
		want_rot = atan2(dv.x, -dv.y)
	else:
		want_rot = fwd_h
	var turn_max: float = minf(float(def.turn), float(prof.turn) / mk) * (1.4 if u.captain else 1.0)
	var err: float = Sim.wrapa(want_rot - u.rot)
	var ang_acc: float = float(prof.ang) / mk * (1.4 if u.captain else 1.0)
	# proportional-derivative heading control with a hard angular acceleration limit
	var av_goal: float = 0.0
	if absf(err) > 0.02:
		var brake_ang: float = sqrt(2.0 * ang_acc * 0.8 * absf(err))
		av_goal = signf(err) * minf(turn_max, brake_ang)
	u.av += clampf(av_goal - u.av, -ang_acc * dt, ang_acc * dt)
	u.rot += u.av * dt
	u.bank = clampf(u.av / maxf(0.01, turn_max), -1.0, 1.0)
	# ---- thrust, limited per axis: forward / reverse / lateral
	var fv := Vector2(sin(u.rot), -cos(u.rot))
	var lv := Vector2(cos(u.rot), sin(u.rot))
	var tau: float = float(prof.tau) * mk
	var need: Vector2 = (v_des - u.vel) / tau
	var a_f: float = clampf(need.dot(fv), -brake_decel, acc)
	# a hull pointing well away from its path cannot use its main engines usefully
	if a_f > 0.0 and v_des.length_squared() > 1.0:
		a_f *= clampf(0.25 + 0.75 * maxf(0.0, fv.dot(v_des.normalized())), 0.0, 1.0)
	var a_l: float = clampf(need.dot(lv), -acc * float(prof.lat), acc * float(prof.lat))
	u.vel += (fv * a_f + lv * a_l) * dt
	var sp: float = u.vel.length()
	if sp > max_v and u.warp_t <= 0.0:
		u.vel *= max_v / sp
	u.pos += u.vel * dt
	# arena edge: keep the hull inside without bouncing (outward velocity is absorbed)
	var m: float = 12.0 + u.rad * 0.3
	if u.pos.x < m:
		u.pos.x = m
		u.vel.x = maxf(0.0, u.vel.x)
	elif u.pos.x > DB.W - m:
		u.pos.x = DB.W - m
		u.vel.x = minf(0.0, u.vel.x)
	if u.pos.y < m:
		u.pos.y = m
		u.vel.y = maxf(0.0, u.vel.y)
	elif u.pos.y > DB.H - m:
		u.pos.y = DB.H - m
		u.vel.y = minf(0.0, u.vel.y)
	u.th += ((0.25 + 0.75 * maxf(0.0, a_f) / maxf(0.1, acc)) - u.th) * minf(1.0, dt * 3.0)

# ------------------------------------------------------------------ separation
## Priority-based local avoidance. The lighter (or, when equal, the later) hull yields; heavier
## hulls hold their line. The push is a smooth velocity bias, never a hard stop, so ships do not
## brake, bounce or flip heading because a neighbour drifts by.
func _avoid(u: Ent.Unit, max_v: float) -> Vector2:
	var push := Vector2.ZERO
	var cx: int = int(floor(u.pos.x / CELL))
	var cy: int = int(floor(u.pos.y / CELL))
	var my_rank: int = _rank(u)
	for ox in range(-1, 2):
		for oy in range(-1, 2):
			var cell = _grid.get(Vector2i(cx + ox, cy + oy))
			if cell == null:
				continue
			for o in cell:
				if o == u or o.team != u.team:
					continue
				var off: Vector2 = u.pos - o.pos
				var dist: float = off.length()
				if dist < 0.5:
					off = Vector2(1.0, 0.0) if u.id > o.id else Vector2(-1.0, 0.0)
					dist = 0.5
				var dir: Vector2 = off / dist
				var need: float = FleetGeometry.reach(u.rad, u.length, u.rot, -dir) + FleetGeometry.reach(o.rad, o.length, o.rot, dir) + AVOID_GAP
				var zone: float = need * 1.35
				if dist >= zone:
					continue
				var their_rank: int = _rank(o)
				var share: float = 0.0
				if my_rank < their_rank:
					share = 1.0
				elif my_rank == their_rank:
					share = 0.5 if u.id > o.id else 0.0
				if share <= 0.0:
					continue
				var pen: float = clampf((zone - dist) / (zone - need * 0.7), 0.0, 1.6)
				push += dir * pen * share * max_v * 0.55
	for s in sim.stations:
		if not s.alive:
			continue
		var off2: Vector2 = u.pos - s.pos
		var fr: float = sim.footprint(s.sid) * 0.85 + u.rad * 0.5 + 10.0
		var dist2: float = off2.length()
		if dist2 < fr * 1.3 and dist2 > 0.01:
			push += off2 / dist2 * clampf((fr * 1.3 - dist2) / (fr * 0.6), 0.0, 1.6) * max_v * 0.6
	var lim: float = max_v * 0.7
	if push.length() > lim:
		push = push.normalized() * lim
	return push

## Yield order: lower rank yields. Larger classes outrank smaller ones.
func _rank(u: Ent.Unit) -> int:
	if u.captain:
		return 4
	match DB.ship_class(u.ship):
		"capital": return 3
		"large": return 2
		"medium": return 1
	return 0

## One full control tick for a hull whose behaviour is flown (not departing, not scripted away).
func update_ship(u: Ent.Unit, dt: float, tg) -> void:
	var dest: Vector2 = plan(u, tg, dt)
	dest.x = clampf(dest.x, 24.0, DB.W - 24.0)
	dest.y = clampf(dest.y, 24.0, DB.H - 24.0)
	dest = _clear_of_structures(u, dest)
	fly(u, dt, dest, tg)

func _clear_of_structures(u: Ent.Unit, p: Vector2) -> Vector2:
	for s in sim.stations:
		if s.alive:
			var fr: float = sim.footprint(s.sid) + u.rad * 0.7
			var off: Vector2 = p - s.pos
			if off.length_squared() < fr * fr:
				p = s.pos + (off.normalized() if off.length() > 0.5 else Vector2(0.0, -sim.fwd_of(u.team))) * fr
	return p
