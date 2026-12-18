class_name Deployment
extends RefCounted
## Deployment and Transit Controller. Owns every ship's entry into, and exit from, a tactical sector:
## reservation of arrival positions, staggered class-scaled arrival schedules, the pending-arrival
## ledger, idempotent reconciliation with campaign fleets, interrupted / failed arrivals and warp-out.
##
## Lifecycle of an arrival (all of it deterministic given the sim's seeded RNG):
##   arrive() -> every position is chosen AND reserved before any effect starts
##            -> staggered timers run (light ships are fast, capitals slow)
##            -> the ship materialises on its reserved position and joins its fleet lane
## Reservations are released on materialisation, cancellation or failure. A ship can never be
## spawned twice for the same campaign fleet: reconcile() counts live + pending hulls first.

const ARRIVE_T := {"light": 1.2, "medium": 1.8, "large": 3.0, "capital": 4.5}
const STAGGER_S := 0.2
const RESERVE_GAP := 18.0
const RETRY_S := 1.0
const FAIL_AFTER_S := 20.0
const SEARCH_RINGS := 24

class Arrival:
	var uid := 0
	var group := 0
	var team := "blue"
	var ship: Dictionary = {}
	var pos := Vector2.INF            # reserved position (INF while waiting for room)
	var rot := 0.0
	var t := 0.0                      # seconds until materialisation
	var delay := 0.0                  # scheduled arrival offset from the group start
	var cls := "medium"
	var tag := -1
	var lane := Vector2.ZERO
	var fp: Dictionary = {}
	var rad := 20.0
	var wing := false
	var wslot := -1
	var captain := false
	var waited := 0.0
	var started := false              # arrival effect running
	var fixed := false                # explicit position (wingmen / captain): never re-planned

class Group:
	var id := 0
	var team := "blue"
	var tag := -1
	var fleet_id := -1
	var remaining := 0
	var hold := 0.0
	var instant := false
	var tutorial_siege := false
	var green := false
	var announce := true
	var started_t := 0.0

var sim
var arrivals: Array = []
var groups: Dictionary = {}
var departed: Array = []             # ships that left of their own accord: {team,id,dmg,ace,vessel_name,fleet_tag}
var failed: Array = []               # arrivals that could not be placed: {team, ship, tag}
var _next_uid := 1
var _next_group := 1
var _wing_reserved := {}

func _init(s) -> void:
	sim = s

# ------------------------------------------------------------------ queries / ledger
func pending_for_tag(tag: int) -> Array:
	var out: Array = []
	for a in arrivals:
		if a.tag == tag:
			out.append(a.ship)
	return out

func pending_ships(team: String) -> Array:
	var out: Array = []
	for a in arrivals:
		if a.team == team:
			out.append(a)
	return out

func has_pending(team: String) -> bool:
	for a in arrivals:
		if a.team == team:
			return true
	return false

func pending_count_for(tag: int, ship_id: String) -> int:
	var n := 0
	for a in arrivals:
		if a.tag == tag and str(a.ship.get("id", "")) == ship_id:
			n += 1
	return n

func reserved_positions() -> Array:
	var out: Array = []
	for a in arrivals:
		if a.pos != Vector2.INF:
			out.append([a.pos, a.rad])
	return out

# ------------------------------------------------------------------ planning
## Where a group of this team enters, given the tactical situation. Deterministic via sim.rng.
func entry_point(team: String, mode: String) -> Vector2:
	var fw: float = sim.fwd_of(team)
	var foe: String = sim.other(team)
	var mine: float = sim.fleets.team_front_y(team)
	var theirs: float = sim.fleets.team_front_y(foe)
	var r: RandomNumberGenerator = sim.rng
	var c: Vector2
	match mode:
		"midst":
			c = Vector2(DB.CX + r.randf_range(-0.3, 0.3) * DB.W, sim.front + r.randf_range(-80.0, 80.0))
		"flank":
			var side := 1.0 if r.randf() < 0.5 else -1.0
			c = Vector2(DB.CX + side * DB.W * r.randf_range(0.3, 0.4), theirs + r.randf_range(-120.0, 120.0))
		"behind":
			c = Vector2(DB.CX + r.randf_range(-0.3, 0.3) * DB.W, theirs - sim.fwd_of(foe) * r.randf_range(150.0, 260.0))
		"edge":
			c = Vector2(DB.CX + r.randf_range(-0.2, 0.2) * DB.W, DB.H - 110.0 if fw < 0.0 else 110.0)
		_:
			c = Vector2(DB.CX + r.randf_range(-0.15, 0.15) * DB.W, mine - fw * 70.0)
	c.y = clampf(c.y, 70.0, DB.H - 70.0)
	return c

## Heading a new group should face: toward the nearest hostile structure or ship from its entry point.
func entry_heading(team: String, at: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for e in sim.units:
		if e.alive and sim.hostile(team, e.team) and e.team != "civ":
			var d: float = at.distance_squared_to(e.pos)
			if d < best_d:
				best_d = d
				best = e.pos
	for s in sim.stations:
		if s.alive and sim.hostile(team, s.team) and s.team != "civ":
			var d2: float = at.distance_squared_to(s.pos)
			if d2 < best_d * 0.6:
				best_d = d2
				best = s.pos
	var ef = sim.flag[sim.other(team)]
	if ef.alive and at.distance_squared_to(ef.pos) < best_d * 0.6:
		best = ef.pos
	if best == Vector2.INF or best.distance_to(at) < 80.0:
		return Vector2(0.0, sim.fwd_of(team))
	return (best - at).normalized()

## Find a position near `p` where a hull of `rad` fits: inside the arena, clear of structures, flagships,
## live ships and every other reservation. Returns Vector2.INF when the sector is too crowded.
func find_clear(p: Vector2, rad: float, gap: float, ignore_uid := -1, ignore_unit = null) -> Vector2:
	var m: float = rad + 18.0
	for ring in range(0, SEARCH_RINGS):
		var samples := 1 if ring == 0 else 16
		for k in samples:
			var a: float = TAU * (float(k) + (float(ring) * 0.37)) / 16.0
			var off := Vector2.ZERO if ring == 0 else Vector2(cos(a), sin(a)) * float(ring) * (rad + 46.0)
			var cand := Vector2(clampf(p.x + off.x, m, DB.W - m), clampf(p.y + off.y, m, DB.H - m))
			if _fits(cand, rad, gap, ignore_uid, ignore_unit):
				return cand
	return Vector2.INF

func _fits(cand: Vector2, rad: float, gap: float, ignore_uid: int, ignore_unit) -> bool:
	for st in sim.stations:
		if st.alive:
			var c: float = sim.footprint(st.sid) + rad + 48.0
			if st.pos.distance_squared_to(cand) < c * c:
				return false
	for tm in ["blue", "red"]:
		var fl: Ent.Flag = sim.flag[tm]
		if fl.alive:
			var c2: float = fl.rad + rad + 48.0
			if fl.pos.distance_squared_to(cand) < c2 * c2:
				return false
	for u in sim.units:
		if u.alive and u != ignore_unit and u.leave_t < 0.0:
			var c3: float = u.rad + rad + gap
			if u.pos.distance_squared_to(cand) < c3 * c3:
				return false
	for a in arrivals:
		if a.uid != ignore_uid and a.pos != Vector2.INF:
			var c4: float = a.rad + rad + gap
			if a.pos.distance_squared_to(cand) < c4 * c4:
				return false
	return true

# ------------------------------------------------------------------ arrive
## Deploy `ships` ([{id, dmg, ace, vessel_name, squad?}]) for `team`. Options:
##   at: Vector2   centre of the group (default: chosen from `mode`)
##   mode: "line"|"midst"|"flank"|"behind"|"edge"      entry direction when `at` is absent
##   tag: int      campaign fleet id: ships join the fleet already holding that tag
##   join: "main"  join the team's skirmish fleet instead of forming a new one
##   instant: bool the fleet is already in place when the battle opens (short arrival effect only)
##   stagger: float seconds between arrivals    hold: float seconds the finished fleet forms up
##   wing: bool    wingmen of the player's captain      tutorial_siege: bool    announce: bool
## Returns {group, count, center, mode, units} (units only for instant arrivals).
func arrive(team: String, ships: Array, opts: Dictionary = {}) -> Dictionary:
	var flat: Array = []
	for it in ships:
		if it.has("squad"):
			for s in it.squad:
				flat.append(s)
		else:
			flat.append(it)
	flat = flat.filter(func(s): return DB.U.has(str(s.get("id", ""))))
	var result := {"group": -1, "fleet": -1, "count": 0, "center": Vector2.INF, "mode": str(opts.get("mode", "line")), "units": []}
	if flat.is_empty():
		return result
	var tag: int = int(opts.get("tag", -1))
	var wing: bool = bool(opts.get("wing", false))
	var scripted: bool = bool(opts.get("scripted", false))   # director-brain hulls (pirates, Old Ones): no battle fleet
	var instant: bool = bool(opts.get("instant", false))
	var mode: String = str(opts.get("mode", "line"))
	var g := Group.new()
	g.id = _next_group
	_next_group += 1
	g.team = team
	g.tag = tag
	g.hold = float(opts.get("hold", 0.0))
	g.instant = instant
	g.tutorial_siege = bool(opts.get("tutorial_siege", false))
	g.green = bool(opts.get("green", false))
	g.announce = bool(opts.get("announce", not instant))
	g.started_t = sim.t
	groups[g.id] = g
	var items: Array = []
	for s in flat:
		var fp := FleetGeometry.footprint_of(str(s.id))
		items.append(fp)
	# ---- the fleet these ships join
	var fleet: BattleFleets.Fleet = null
	var center: Vector2 = opts.get("at", Vector2.INF)
	if scripted:
		fleet = null
	elif wing:
		fleet = sim.fleets.wing_fleet()
	elif int(opts.get("fleet", -1)) >= 0 and sim.fleets.fleets.has(int(opts.fleet)):
		fleet = sim.fleets.fleets[int(opts.fleet)]
	elif tag >= 0:
		fleet = sim.fleets.fleet_for_tag(team, tag)
	elif str(opts.get("join", "")) == "main":
		fleet = sim.fleets.main_fleet(team)
	if center == Vector2.INF:
		center = fleet.anchor if fleet != null and not fleet.members.is_empty() else entry_point(team, mode)
	if fleet == null and not wing and not scripted and tag < 0:
		# untagged groups that land beside an assembled fleet join it; a campaign fleet always keeps its own identity
		fleet = sim.fleets.nearby_fleet(team, center, 260.0)
	var heading: Vector2 = opts.get("heading", entry_heading(team, center))
	if fleet == null and not scripted:
		fleet = sim.fleets.create(team, center, heading, tag)
		fleet.free = true
		if instant:
			fleet.vel = heading * fleet.cruise   # a fleet that drops out of the tunnel keeps moving: no stop-and-restart
	var lanes: Array = sim.fleets.plan_lanes(fleet, items) if fleet != null else FleetGeometry.pack(items)
	if wing:
		lanes.clear()
	g.fleet_id = fleet.id if fleet != null else -1
	if fleet != null:
		heading = fleet.heading
	# keep the whole formation inside the arena
	var anchor: Vector2 = center
	if fleet != null and not fleet.members.is_empty() and not wing:
		anchor = fleet.anchor
	elif not wing:
		anchor = _fit_anchor(center, heading, items, lanes)
		if fleet != null:
			fleet.anchor = anchor
	# ---- plan + reserve every position before any effect begins
	var order: Array = range(flat.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var ra: int = FleetGeometry.ROLE_ROW.get(str(items[a].role), 1) + (3 if bool(items[a].siege) else 0)
		var rb: int = FleetGeometry.ROLE_ROW.get(str(items[b].role), 1) + (3 if bool(items[b].siege) else 0)
		return ra < rb if ra != rb else a < b)
	var rank := 0
	var stagger: float = float(opts.get("stagger", STAGGER_S))
	var started := 0
	for idx in order:
		var ship: Dictionary = flat[idx]
		var a := Arrival.new()
		a.uid = _next_uid
		_next_uid += 1
		a.group = g.id
		a.team = team
		a.ship = ship
		a.tag = tag
		a.fp = items[idx]
		a.rad = float(a.fp.rad) + 6.0
		a.cls = str(a.fp.cls)
		a.wing = wing
		a.rot = float(opts.rot) if opts.has("rot") else atan2(heading.x, -heading.y)
		a.delay = 0.0 if instant else float(rank) * stagger
		a.t = 0.0 if instant else float(ARRIVE_T[a.cls]) + a.delay
		var desired: Vector2
		if wing:
			a.wslot = int(ship.get("slot", -1))
			if a.wslot < 0 or _wing_reserved.has(a.wslot) or _wing_slot_taken(a.wslot):
				a.wslot = _free_wing_slot()
			if a.wslot >= 0:
				_wing_reserved[a.wslot] = a.uid
			var origin: Vector2 = opts.get("at", Vector2.INF)
			desired = sim.wing_pos(a.wslot) if origin == Vector2.INF else origin + sim.wing_offset(a.wslot)
			a.fixed = true
		else:
			a.lane = lanes[idx]
			desired = FleetGeometry.to_world(anchor, heading, a.lane)
		var gap: float = FleetGeometry.gap_of(a.cls) * 0.5 + RESERVE_GAP
		var p: Vector2 = find_clear(desired, a.rad, gap)
		a.pos = p
		arrivals.append(a)
		g.remaining += 1
		if p != Vector2.INF:
			if not wing:
				a.lane = FleetGeometry.to_lane(anchor, heading, p)
			started += 1
		rank += 1
	if fleet != null:
		fleet.pending_arrivals += g.remaining
	result.group = g.id
	result["fleet"] = g.fleet_id
	result.count = flat.size()
	result.center = center
	# ---- start the effects only now that everything is reserved
	for a in arrivals:
		if a.group == g.id and a.pos != Vector2.INF:
			_start_effect(a, g)
	if g.announce:
		_announce_group(g, flat, center, team)
	if instant:
		var made: Array = []
		for a in arrivals.duplicate():
			if a.group == g.id and a.pos != Vector2.INF:
				made.append_array(_materialize(a))
		result.units = made
	return result

func _wing_slot_taken(k: int) -> bool:
	for x in sim.units:
		if x.alive and x.wing and x.wslot == k:
			return true
	return false

func _free_wing_slot() -> int:
	for k in sim.WING_MAX:
		if not _wing_reserved.has(k) and not _wing_slot_taken(k):
			return k
	return -1

## Shift an anchor so every lane of a planned formation stays inside the arena.
func _fit_anchor(anchor: Vector2, heading: Vector2, items: Array, lanes: Array) -> Vector2:
	var a: Vector2 = anchor
	for pass_i in 2:
		var shift := Vector2.ZERO
		for i in lanes.size():
			var p: Vector2 = FleetGeometry.to_world(a, heading, lanes[i])
			var m: float = float(items[i].rad) + 24.0
			if p.x < m:
				shift.x = maxf(shift.x, m - p.x)
			elif p.x > DB.W - m:
				shift.x = minf(shift.x, DB.W - m - p.x)
			if p.y < m:
				shift.y = maxf(shift.y, m - p.y)
			elif p.y > DB.H - m:
				shift.y = minf(shift.y, DB.H - m - p.y)
		a += shift
	return a

func _start_effect(a: Arrival, g: Group) -> void:
	if a.started:
		return
	a.started = true
	var length: float = float(a.fp.length)
	if sim.vis(a.pos):
		sim.fx.warp_in(a.pos, a.rot, length, DB.TEAMS[a.team].e, maxf(0.3, a.t) if not g.instant else float(ARRIVE_T[a.cls]))

func _announce_group(g: Group, flat: Array, center: Vector2, team: String) -> void:
	var col: Color = DB.TEAMS[team].e
	var big := 0
	for s in flat:
		big = maxi(big, {"light": 0, "medium": 1, "large": 2, "capital": 3}[DB.ship_class(str(s.id))])
	sim.fx.snd("horn_ally" if team == "blue" else "horn_foe", center)
	if team == "blue":
		Audio.play("alert")
	else:
		Audio.play("klaxon")
	if big >= 2:
		Audio.play("warp_in")
		sim.cinematic.emit(center)
	sim.callout(center, col)

# ------------------------------------------------------------------ tick
func update(dt: float) -> void:
	if arrivals.is_empty():
		return
	var ready: Array = []
	for a in arrivals:
		if a.pos == Vector2.INF:
			# waiting for room: retry periodically; give up (ledgered, never lost) after FAIL_AFTER_S
			a.waited += dt
			if fmod(a.waited, RETRY_S) < dt:
				var g: Group = groups.get(a.group)
				var f: BattleFleets.Fleet = sim.fleets.fleets.get(g.fleet_id) if g != null else null
				var want: Vector2 = FleetGeometry.to_world(f.anchor, f.heading, a.lane) if f != null and not a.wing else sim.wing_pos(maxi(0, a.wslot))
				var gap: float = FleetGeometry.gap_of(a.cls) * 0.5 + RESERVE_GAP
				var p: Vector2 = find_clear(want, a.rad, gap, a.uid)
				if p != Vector2.INF:
					a.pos = p
					if f != null and not a.wing:
						a.lane = FleetGeometry.to_lane(f.anchor, f.heading, p)
					a.t = float(ARRIVE_T[a.cls])
					_start_effect(a, g)
			if a.waited > FAIL_AFTER_S and a.pos == Vector2.INF:
				ready.append(a)
			continue
		a.t -= dt
		if a.t <= 0.0:
			ready.append(a)
	for g2 in groups.values():
		if g2.remaining > 0 and g2.fleet_id >= 0 and sim.fleets.fleets.has(g2.fleet_id):
			var ff: BattleFleets.Fleet = sim.fleets.fleets[g2.fleet_id]
			if ff.kind == "line":
				ff.form_t = maxf(ff.form_t, 0.4)
	for a in ready:
		if a.pos == Vector2.INF:
			_fail(a)
		else:
			_materialize(a)

func _fail(a: Arrival) -> void:
	failed.append({"team": a.team, "ship": a.ship, "tag": a.tag})
	_retire(a)

func _retire(a: Arrival) -> void:
	arrivals.erase(a)
	if a.wslot >= 0 and _wing_reserved.get(a.wslot, -1) == a.uid:
		_wing_reserved.erase(a.wslot)
	var g: Group = groups.get(a.group)
	if g != null:
		g.remaining -= 1
		var f: BattleFleets.Fleet = sim.fleets.fleets.get(g.fleet_id)
		if f != null:
			f.pending_arrivals = maxi(0, f.pending_arrivals - 1)
		if g.remaining <= 0:
			if f != null and g.hold > 0.0:
				f.form_t = maxf(f.form_t, g.hold)
			groups.erase(g.id)

## Turn a due arrival into a real hull on its reserved position.
func _materialize(a: Arrival) -> Array:
	if a.captain:
		sim.spawn_captain(a.pos)
		if sim.captain != null:
			sim.captain.vel = Vector2(0, -90)
			sim.captain.th = 2.2
			sim.fx.flash(a.pos, 16, Color("#8fb8ff"), 0.35)
		_retire(a)
		return [sim.captain] if sim.captain != null else []
	var g: Group = groups.get(a.group)
	var team: String = a.team
	var ship: Dictionary = a.ship
	var sid: String = str(ship.id)
	var us: Array = sim.spawn(team, sid, a.pos, a.rot)
	var f: BattleFleets.Fleet = sim.fleets.fleets.get(g.fleet_id) if g != null else null
	var instant: bool = g != null and g.instant
	for u in us:
		u.hp = maxf(u.maxhp * 0.1, u.maxhp - float(ship.get("dmg", 0.0)))
		u.fleet_tag = a.tag
		u.tutorial_siege = g != null and g.tutorial_siege
		_apply_identity(u, ship)
		u.vel = Vector2.ZERO
		if instant:
			# drops out of the tunnel along its arrival heading at the fleet's own cruise speed
			var exit_v: float = clampf(f.cruise * 1.5, 8.0, 40.0) if f != null else 40.0
			u.vel = Vector2(sin(a.rot), -cos(a.rot)) * exit_v
			u.warp_t = 1.2
			u.arrive = 1.0
		if a.wing:
			u.wing = true
			u.wslot = a.wslot
			if ship.has("off"):
				u.woff = Vector2(float(ship.off[0]), float(ship.off[1]))
		if g != null and g.green and Art.has("ship:%s:green" % u.ship):
			u.key = "ship:%s:green" % u.ship   # computer-controlled allied task groups carry green accents
		if f == null:
			u.scripted = true   # a director brain owns this hull's goal
			u.goal = u.pos
			u.has_goal = true
		else:
			if a.wing:
				sim.fleets.join(f, [u], [Vector2.ZERO])
			else:
				var lane: Vector2 = FleetGeometry.to_lane(f.anchor, f.heading, u.pos)
				sim.fleets.join(f, [u], [lane])
		_arrival_effects(u, a.cls, team, instant)
	_retire(a)
	return us

func _apply_identity(u: Ent.Unit, ship: Dictionary) -> void:
	var sid: String = u.ship
	if ship.has("hpk"):
		u.hp = u.maxhp * float(ship.hpk)
	if u.team != "blue" and u.team != "red":
		if str(ship.get("ace", "")) != "":
			u.ace = str(ship.ace)
		return
	var ace: String = str(ship.get("ace", ""))
	var vessel: String = str(ship.get("vessel_name", ""))
	# Vessel and commander identities are independent; named hulls start at medium class.
	if not sim.named_hull_allowed(sid):
		ace = ""
		vessel = ""
	if vessel == "" and sim.named_hull_allowed(sid) and sim.rng.randf() < 0.035:
		vessel = sim.roll_named_vessel_name()
	if vessel != "":
		sim.make_named_vessel(u, vessel)
	if ace != "":
		sim.make_ace(u, ace)
	elif u.team == "red" and sim.campaign and sim.named_hull_allowed(sid) and sim.rng.randf() < 0.06:
		sim.make_ace(u, Sim.ACE_NAMES[sim.rng.randi() % Sim.ACE_NAMES.size()])

## Arrival presentation scales with the hull class (small ships: a flash; capitals: shock, boom, banner).
func _arrival_effects(u: Ent.Unit, cls: String, team: String, instant: bool) -> void:
	var col: Color = DB.TEAMS[team].e
	if cls == "large" or cls == "capital":
		if team != "civ" and team != "old" and sim.rng.randf() < 0.75 and not instant:
			sim.comms.emit("big_arrive_ally" if team == "blue" else "big_arrive_enemy", "blue" if team == "blue" else team, u.ship,
				{"ship": DB.ships[u.ship].name, "name": u.ace if u.ace != "" else DB.ships[u.ship].name, "pos": u.pos})
	if instant:
		return
	var side: String = "ALLIED" if team == "blue" else "ENEMY"
	var nm: String = (u.vessel_name if u.vessel_name != "" else DB.ships[u.ship].name).to_upper()
	var acol: Color = Color("#1fd4c8") if team == "blue" else Color("#d8323c")
	match cls:
		"light":
			sim.fx.flash(u.pos, 8, col, 0.2)
		"medium":
			sim.fx.flash(u.pos, 12, col, 0.3)
			sim.fx.ring(u.pos, u.rad, u.rad * 3.0, col, 0.4, 1.4)
		"large":
			sim.fx.flash(u.pos, 22, col, 0.4)
			sim.fx.ring(u.pos, u.rad, u.rad * 4.5, col, 0.6, 2.4)
			sim.fx.snd("warp_boom", u.pos)
			Audio.play("warp_heavy")
			if sim.vis(u.pos):
				sim.fx.kick(6)
			sim.announce.emit("%s %s HAS ARRIVED" % [side, nm], acol)
		"capital":
			sim.fx.flash(u.pos, 40, Color.WHITE, 0.5)
			sim.fx.ring(u.pos, u.rad, u.rad * 7.0, col, 0.9, 3.0)
			sim.fx.ring(u.pos, u.rad, u.rad * 4.0, Color.WHITE, 0.6, 2.0)
			sim.fx.snd("warp_boom", u.pos)
			Audio.play("warp_heavy")
			sim.fx.kick(12)
			sim.slowmo.emit()
			sim.announce.emit("%s CAPITAL SHIP %s HAS ARRIVED" % [side, nm], acol)

# ------------------------------------------------------------------ Warp Relay
## Warp Relay deployment (skirmish): the ordered hulls drop in as new rows behind the team's own line.
## Returns the centre of the drop.
func relay_warp(team: String, id: String) -> Vector2:
	if not DB.U.has(id):
		return Vector2.INF
	var order: Dictionary = DB.warp_of(id)
	var def: Dictionary = DB.U[id]
	var fleet: BattleFleets.Fleet = sim.fleets.main_fleet(team)
	if fleet.members.is_empty() and fleet.pending_arrivals <= 0:
		var fl: Ent.Flag = sim.flag[team]
		if fl.alive:
			fleet.anchor = fl.pos + Vector2(0.0, sim.fwd_of(team) * 140.0)
	# Most hulls do not have a dedicated WARP entry; they deploy as a single ship. Only authored orders
	# override count and cooldown.
	var items: Array = []
	for i in maxi(1, int(order.get("n", 1))):
		items.append({"id": id})
	var gap_back: float = 120.0 if def.get("cap", 0) else 80.0
	var centre: Vector2 = FleetGeometry.to_world(fleet.anchor, fleet.heading, Vector2(0.0, fleet.depth + gap_back))
	arrive(team, items, {"join": "main", "stagger": 0.12})
	if def.get("exp", 0):
		sim.pending[team] = true
		sim.fx.at(2.6, func(): sim.pending[team] = false)
	if not order.is_empty():
		sim.wcd[team][id] = float(order.get("cd", 0.0))
	return centre

# ------------------------------------------------------------------ the player's captain
## Your captain drops out of hyperspace at `at`; wingmen follow around it (called by campaign jumps).
func arrive_captain(at: Vector2, wing: Array) -> void:
	var col := Color("#8fb8ff")
	var cl: float = (DB.ships.falchion.bounds.bot - DB.ships.falchion.bounds.top) * 1.2
	sim.fx.warp_in(at, 0.0, cl, col, 1.8)
	sim.fx.snd("horn_ally", at)
	var cap_arrival := Arrival.new()
	cap_arrival.uid = _next_uid
	_next_uid += 1
	cap_arrival.group = -1
	cap_arrival.team = "blue"
	cap_arrival.captain = true
	cap_arrival.pos = at
	cap_arrival.rad = 40.0
	cap_arrival.t = 1.8
	cap_arrival.cls = "medium"
	cap_arrival.fixed = true
	cap_arrival.ship = {"id": "falchion"}
	cap_arrival.started = true
	arrivals.append(cap_arrival)
	for i in wing.size():
		var ship: Dictionary = wing[i]
		if not DB.U.has(str(ship.get("id", ""))):
			continue
		var s2: Dictionary = ship.duplicate(true)
		if not s2.has("slot"):
			s2["slot"] = i
		var r := arrive("blue", [s2], {"wing": true, "at": at, "stagger": 0.0, "announce": false})
		# wingmen follow the captain, each 0.35 s behind the last
		for a in arrivals:
			if a.group == int(r.group):
				a.t += 0.4 + float(i) * 0.35

# ------------------------------------------------------------------ cancel / reconcile
func cancel_tag(tag: int) -> Array:
	var out: Array = []
	for a in arrivals.duplicate():
		if a.tag == tag:
			out.append(a.ship)
			_retire(a)
	return out

func cancel_group(group_id: int) -> void:
	for a in arrivals.duplicate():
		if a.group == group_id:
			_retire(a)

## Keep only pending arrivals whose campaign fleet is still local.
func cancel_unless_local(local_tags: Array) -> void:
	for a in arrivals.duplicate():
		if a.tag >= 0 and not local_tags.has(a.tag):
			_retire(a)

## Idempotent reconciliation of one campaign fleet with this sector. Counts the hulls that are
## already live or pending per ship id, deploys only the missing ones and withdraws surplus
## live hulls. Calling it twice in a row (or across a turn transition) changes nothing.
func reconcile(team: String, tag: int, ships: Array, opts: Dictionary = {}) -> Dictionary:
	var want := {}
	for s in ships:
		var id := str(s.get("id", s) if s is Dictionary else s)
		want[id] = int(want.get(id, 0)) + 1
	var have := {}
	var live_by: Dictionary = {}
	for u in sim.units:
		if u.alive and u.leave_t < 0.0 and not u.captain and not u.wing and u.fleet_tag == tag and u.team == team:
			have[u.ship] = int(have.get(u.ship, 0)) + 1
			if not live_by.has(u.ship):
				live_by[u.ship] = []
			live_by[u.ship].append(u)
	for a in arrivals:
		if a.tag == tag:
			var pid: String = str(a.ship.get("id", ""))
			have[pid] = int(have.get(pid, 0)) + 1
	var add: Array = []
	var withdrawn := 0
	for sid in want.keys():
		for i in maxi(0, int(want[sid]) - int(have.get(sid, 0))):
			add.append({"id": sid, "dmg": 0.0})
	for sid in have.keys():
		var surplus: int = int(have[sid]) - int(want.get(sid, 0))
		# cancel pending arrivals first, then withdraw live hulls
		for a in arrivals.duplicate():
			if surplus <= 0:
				break
			if a.tag == tag and str(a.ship.get("id", "")) == sid:
				_retire(a)
				surplus -= 1
		var live: Array = live_by.get(sid, [])
		var k := 0
		while surplus > 0 and k < live.size():
			withdraw(live[k], "dismissed")
			withdrawn += 1
			surplus -= 1
			k += 1
	var arrived := 0
	if not add.is_empty():
		var cb: Callable = opts.get("arrive", Callable())
		if cb.is_valid():
			cb.call(add)
			arrived = add.size()
		else:
			var o: Dictionary = opts.duplicate()
			o["tag"] = tag
			var r := arrive(team, add, o)
			arrived = int(r.count)
	return {"arrived": arrived, "withdrawn": withdrawn}

## Idempotent reconciliation of the player's wingmen (live + pending hulls are both counted).
func reconcile_wing(wing: Array) -> Dictionary:
	var want := {}
	for s in wing:
		want[str(s.id)] = int(want.get(str(s.id), 0)) + 1
	var have := {}
	var live_by := {}
	for u in sim.units:
		if u.alive and u.leave_t < 0.0 and u.wing and not u.captain and u.team == "blue":
			have[u.ship] = int(have.get(u.ship, 0)) + 1
			if not live_by.has(u.ship):
				live_by[u.ship] = []
			live_by[u.ship].append(u)
	for a in arrivals:
		if a.wing:
			var pid: String = str(a.ship.get("id", ""))
			have[pid] = int(have.get(pid, 0)) + 1
	var add: Array = []
	for sid in want.keys():
		for i in maxi(0, int(want[sid]) - int(have.get(sid, 0))):
			add.append({"id": sid, "dmg": 0.0})
	var withdrawn := 0
	for sid in have.keys():
		var surplus: int = int(have[sid]) - int(want.get(sid, 0))
		for a in arrivals.duplicate():
			if surplus <= 0:
				break
			if a.wing and str(a.ship.get("id", "")) == sid:
				_retire(a)
				surplus -= 1
		var live: Array = live_by.get(sid, [])
		var k := 0
		while surplus > 0 and k < live.size():
			withdraw(live[k], "dismissed")
			withdrawn += 1
			surplus -= 1
			k += 1
	if not add.is_empty():
		arrive("blue", add, {"wing": true, "stagger": 0.0, "announce": false})
	return {"arrived": add.size(), "withdrawn": withdrawn}

## Pending arrivals and failed placements as campaign entries: they must survive a write-back.
func ledger_entries() -> Array:
	var out: Array = []
	for a in arrivals:
		if a.captain:
			continue
		out.append({"team": a.team, "tag": a.tag, "wing": a.wing, "slot": a.wslot, "ship": a.ship})
	for f in failed:
		out.append({"team": f.team, "tag": f.tag, "wing": false, "slot": -1, "ship": f.ship})
	return out

## Seeded campaign entry point for a fleet: defenders form up at their own structures, everyone else
## enters from their side of the arena, spread by fleet id so two fleets never share a drop point.
func campaign_entry(node_id: int, fleet_id: int, team: String, arrive_hint := Vector2.INF) -> Vector2:
	var r := RandomNumberGenerator.new()
	r.seed = (node_id + 1) * 65537 + fleet_id * 8191 + (173 if team == "blue" else 379)
	var fw: float = sim.fwd_of(team)
	var own := Vector2.ZERO
	var n := 0
	for st in sim.stations:
		if st.alive and st.team == team:
			own += st.pos
			n += 1
	if sim.flag[team].alive:
		own += sim.flag[team].pos
		n += 1
	var c: Vector2
	if n > 0:
		own /= float(n)
		c = own + Vector2(r.randf_range(-120.0, 120.0), fw * 190.0)
	else:
		c = Vector2(DB.CX + r.randf_range(-0.28, 0.28) * DB.W, DB.H * (0.72 if fw < 0.0 else 0.28))
	if arrive_hint != Vector2.INF and c.distance_to(arrive_hint) < 340.0:
		c += (c - arrive_hint).normalized() * 340.0
	c.x = clampf(c.x, 120.0, DB.W - 120.0)
	c.y = clampf(c.y, 120.0, DB.H - 120.0)
	return c

# ------------------------------------------------------------------ extraction

# ------------------------------------------------------------------ extraction
## A hull leaves the sector under its own jump drive. `reason`: "retreat" (ledgered, it regroups in a
## neighbouring sector with its damage), "dismissed" (the campaign moved its fleet) or "jump".
func withdraw(u: Ent.Unit, reason := "jump") -> void:
	if u.leave_t >= 0.0 or not u.alive:
		return
	u.leave_t = 0.0   # the jump drive spools: the ship surges forward and stretches before it vanishes
	sim.fleets.release(u)
	if reason == "retreat":
		departed.append({"team": u.team, "id": u.ship, "dmg": (float(DB.U.get(u.ship, {}).get("hp", 300)) + float(DB.U.get(u.ship, {}).get("sh", 0))) * (1.0 - u.hp / maxf(1.0, u.maxhp)),
			"ace": u.ace, "vessel_name": u.vessel_name, "fleet_tag": u.fleet_tag})
	if sim.vis(u.pos):
		sim.fx.snd("warp_in", u.pos)

## Per-tick motion of a departing hull (it is skipped by ShipControl, so this is its only writer).
func depart_tick(u: Ent.Unit, dt: float) -> void:
	u.leave_t += dt
	var fv := Vector2(sin(u.rot), -cos(u.rot))
	u.vel += fv * (220.0 + u.leave_t * 900.0) * dt
	u.pos += u.vel * dt
	if u.leave_t < 0.7:
		return
	var col: Color = DB.TEAMS.get(u.team, DB.TEAMS.blue).e
	if sim.vis(u.pos):
		sim.fx.zap(u.pos - fv * u.length, u.pos + fv * (380.0 + u.length * 2.5), col, 3.0 + u.rad * 0.1)
		sim.fx.zap(u.pos - fv * u.length * 0.5, u.pos + fv * (220.0 + u.length), Color.WHITE, 1.6)
		sim.fx.flash(u.pos, 14.0 + u.rad * 0.5, Color.WHITE, 0.3)
		sim.fx.flash(u.pos, 22.0 + u.rad * 0.7, col, 0.45)
		sim.fx.ring(u.pos, u.rad, u.rad * 3.2, col, 0.5, 1.8)
		sim.fx.snd("warp_boom" if u.size == "l" else "launch_ship", u.pos)
		if u.size == "l":
			sim.fx.kick(4)
	u.alive = false
	sim._cache.clear()
