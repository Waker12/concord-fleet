class_name Director
extends RefCounted
## Battle director for campaign sectors: "controlled chaos". It watches how hot the fight is and spends
## surprises when the battle allows it (never piling a new threat on a side that is already losing):
## scavenger pirates (hostile to everyone), a derelict warship waking up, an enemy defector, an enemy capital
## arriving, fighter squadrons clashing mid-lane. It also runs the sector hazard (solar flares, asteroid
## storms, gravity wells, ion storms, nebula haze, old minefields) and morale (a broken fleet warps out).

const PIRATE_SHIPS := ["wasp", "lancer", "falchion", "hornet", "vanguard"]
const HAZARD_NAMES := {"flare": "Solar flares", "rocks": "Asteroid storm", "gravity": "Gravity well", "ion": "Ion storms",
	"nebula": "Nebula haze", "mines": "Old minefield"}

var sim
var hazard := ""
var next_t := 30.0          # seconds until the director considers its next surprise
var last_event := -99.0     # sim time of the last surprise (live reinforcements also check this)
var routed := {"blue": false, "red": false}
var peak := {"blue": 0.0, "red": 0.0}
# hazard state
var flare_t := 24.0
var flare_y := -1.0         # sweeping band position (-1 = none)
var flare_hit := {}
var ion_t := 18.0
var ion_on := 0.0           # seconds of storm left
var rocks: Array = []       # {pos, vel, r, rot, vr}
var rock_t := 3.0
var ambush_t := -1.0        # arrival ambush countdown (-1 = none)

func _init(s, hz := "") -> void:
	sim = s
	hazard = hz
	if hazard == "mines":
		for i in 12:
			var p := Vector2(randf_range(50.0, DB.W - 50.0), randf_range(DB.H * 0.3, DB.H * 0.7))
			sim.mines.append({"pos": p, "team": "pirate", "life": 9999.0, "arm": 0.0, "ph": randf() * 6.0, "dmg": 110.0, "owner": null})
	if hazard == "nebula":
		sim.range_k = 0.82

func quiet_for() -> float:
	return sim.t - last_event

func _mark() -> void:
	last_event = sim.t

func update(dt: float) -> void:
	_hazards(dt)
	_morale()
	_pirates()
	if ambush_t > 0.0:
		ambush_t -= dt
		if ambush_t <= 0.0:
			_ambush()
	next_t -= dt
	if next_t > 0.0 or sim.t < 15.0:
		return
	next_t = randf_range(40.0, 70.0)
	_event()

# ------------------------------------------------------------------ surprises
func _event() -> void:
	var reds: Array = sim.units.filter(func(u): return u.alive and u.team == "red")
	var blue_p: float = sim.power("blue")
	var red_p: float = sim.power("red")
	var ratio: float = blue_p / maxf(1.0, red_p)
	if not reds.is_empty() and ratio < 0.55:
		next_t = 12.0   # the player is already in trouble: hold the next surprise back
		return
	var opts: Array = []
	opts.append(["pirates", 2.0 if reds.is_empty() else 1.0])
	opts.append(["derelict", 0.7])
	if reds.filter(func(u): return u.size == "m" and not u.captain).size() >= 3 and ratio > 0.8:
		opts.append(["defector", 1.2])
	if not reds.is_empty() and ratio > 1.4:
		opts.append(["capital", 0.6])
	if not reds.is_empty() and sim.heat > 120.0:
		opts.append(["dogfight", 1.2])
	var tot := 0.0
	for o in opts:
		tot += o[1]
	var r := randf() * tot
	for o in opts:
		r -= o[1]
		if r <= 0.0:
			call("_ev_" + o[0])
			_mark()
			return

func _ev_pirates() -> void:
	var side := 1.0 if randf() < 0.5 else -1.0
	var c := Vector2(DB.CX + side * DB.W * 0.42, randf_range(DB.H * 0.35, DB.H * 0.65))
	var n := 3 + randi() % 2
	for i in n:
		var sid: String = PIRATE_SHIPS[randi() % PIRATE_SHIPS.size()]
		var p := c + Vector2(-side * (i % 2) * 30.0, (i - n / 2.0) * 36.0)
		_spawn_pirate(sid, p, 1.0)
	sim.callout(c, DB.TEAMS.pirate.e)
	sim.announce.emit("SCAVENGERS WARP IN: THEY ATTACK EVERYONE", DB.TEAMS.pirate.t)

func _ev_derelict() -> void:
	var p := Vector2(randf_range(90.0, DB.W - 90.0), sim.front + randf_range(-160.0, 160.0))
	var sid: String = ["paladin", "bastion"][randi() % 2]
	var u: Ent.Unit = _spawn_pirate(sid, p, 0.45)
	if u != null:
		u.ace = "Derelict"
		u.sp_k = 0.0
	sim.callout(p, DB.TEAMS.pirate.e)
	sim.announce.emit("DERELICT WARSHIP REACTIVATES!", DB.TEAMS.pirate.t)

func _ev_defector() -> void:
	var cands: Array = sim.units.filter(func(x): return x.alive and x.team == "red" and x.size == "m" and x.ace == "")
	if cands.is_empty():
		return
	var u: Ent.Unit = cands[randi() % cands.size()]
	sim.defect(u)
	sim.announce.emit("ENEMY %s DEFECTS TO YOUR FLEET!" % DB.ships[u.ship].name.to_upper(), Color("#1fd4c8"))

func _ev_capital() -> void:
	var mode: String = sim.warp_group("red", [{"id": ["leviathan", "paladin", "bastion"][randi() % 3]}, {"id": "aegis"}], "flank")
	sim.announce.emit("ENEMY CAPITAL SHIP INBOUND%s!" % (" ON THE FLANK" if mode == "flank" else ""), Color("#d8323c"))

func _ev_dogfight() -> void:
	sim.warp_group("blue", [{"id": "wasp"}, {"id": "wasp"}, {"id": "wasp"}], "midst")
	sim.warp_group("red", [{"id": "wasp"}, {"id": "wasp"}, {"id": "wasp"}], "midst")
	sim.announce.emit("FIGHTER SQUADRONS ENGAGE", Color("#ffc861"))

## Arrival ambush: shortly after you drop in, an enemy group warps in behind you.
func schedule_ambush(delay := 4.0) -> void:
	ambush_t = delay

func _ambush() -> void:
	var ships: Array = []
	for i in 3:
		ships.append({"id": ["wasp", "lancer", "vanguard", "hornet", "falchion"][randi() % 5]})
	sim.warp_group("red", ships, "behind")
	sim.announce.emit("AMBUSH! ENEMIES WARP IN BEHIND YOU", Color("#d8323c"))
	_mark()

func _spawn_pirate(sid: String, p: Vector2, hpk: float) -> Ent.Unit:
	var us: Array = sim.spawn("pirate", sid, p, PI / 2.0 if p.x < DB.CX else -PI / 2.0)
	if us.is_empty():
		return null
	var u: Ent.Unit = us[0]
	u.hp = u.maxhp * hpk
	u.arrive = 1.0
	u.warp_t = 1.2
	sim.fx.warp_in(p, u.rot, u.length, DB.TEAMS.pirate.e, 1.0)
	return u

## Pirates hunt whatever is closest (either side) and scoop up salvage crates before you can.
func _pirates() -> void:
	for u in sim.units:
		if not u.alive or u.team != "pirate":
			continue
		u.has_slot = true
		if u.sp_k <= 0.0:
			u.slot = u.pos
			continue
		var best = null
		var bd := 1e9
		for e in sim.units:
			if e.alive and e.team != "pirate":
				var d: float = e.pos.distance_to(u.pos)
				if d < bd:
					bd = d
					best = e
		for l in sim.loot:
			if l.pos.distance_to(u.pos) < 24.0:
				l.t = 999.0
		if best != null:
			u.slot = best.pos + (u.pos - best.pos).normalized() * u.def.rng * 0.7
		else:
			u.slot = u.pos

# ------------------------------------------------------------------ morale: a broken fleet warps out
func _morale() -> void:
	for team in ["red", "blue"]:
		var p: float = sim.power(team)
		peak[team] = maxf(peak[team], p)
		if routed[team] or sim.t < 20.0 or peak[team] < 250.0:
			continue
		var foe: String = "blue" if team == "red" else "red"
		if p < peak[team] * 0.35 and p < sim.power(foe) * 0.4:
			var flee: Array = sim.units.filter(func(u): return u.alive and u.team == team and not u.captain and not u.wing)
			if flee.is_empty():
				continue
			routed[team] = true
			for u in flee:
				sim.flee(u)
			sim.announce.emit("ENEMY FLEET ROUTED: WARPING OUT" if team == "red" else "ALLIED SHIPS FALL BACK", Color("#2fa86a") if team == "red" else Color("#8a94a3"))

# ------------------------------------------------------------------ sector hazards
func _hazards(dt: float) -> void:
	match hazard:
		"flare": _flare(dt)
		"rocks": _rocks(dt)
		"gravity":
			for u in sim.units:
				if u.alive and u.sp_k > 0.0:
					u.vel.x += 7.0 * dt   # the giant's pull toward the planet side of the lane
		"ion": _ion(dt)
	for r in rocks:
		r.pos += r.vel * dt
		r.rot += r.vr * dt
	rocks = rocks.filter(func(r): return r.pos.x > -80.0 and r.pos.x < DB.W + 80.0 and r.hp > 0.0)

func _flare(dt: float) -> void:
	if flare_y < 0.0:
		var before := flare_t
		flare_t -= dt
		if before > 3.0 and flare_t <= 3.0:
			sim.announce.emit("SOLAR FLARE INBOUND", Color("#ff9a3c"))
		if flare_t <= 0.0:
			flare_y = DB.H + 60.0
			flare_hit = {}
		return
	flare_y -= DB.H / 3.2 * dt
	for u in sim.units:
		if u.alive and not flare_hit.has(u.id) and absf(u.pos.y - flare_y) < 34.0:
			flare_hit[u.id] = true
			u.sh = 0.0
			u.hp = maxf(1.0, u.hp - u.maxhp * 0.04)
			u.last_hit = sim.t
	if flare_y < -60.0:
		flare_y = -1.0
		flare_t = randf_range(26.0, 34.0)

func _rocks(dt: float) -> void:
	rock_t -= dt
	if rock_t <= 0.0:
		rock_t = randf_range(3.0, 6.0)
		var from_left := randf() < 0.5
		var fl: Dictionary = DB.FIELDS[randi() % DB.FIELDS.size()]
		var src: Dictionary = fl.rocks[randi() % fl.rocks.size()]
		var rr: float = float(src.r)
		rocks.append({"pos": Vector2(-40.0 if from_left else DB.W + 40.0, randf_range(120.0, DB.H - 120.0)),
			"vel": Vector2(randf_range(45.0, 80.0) * (1.0 if from_left else -1.0), randf_range(-12.0, 12.0)),
			"r": rr, "rot": randf() * TAU, "vr": randf_range(-1.5, 1.5), "hp": 1.0, "seed": int(src.seed)})
	for r in rocks:
		for u in sim.units:
			if u.alive and u.pos.distance_to(r.pos) < u.rad * 0.8 + r.r:
				sim.damage(u, 25.0 + r.r * 3.0, "kinetic", r.pos, "m")
				sim.fx.boom(r.pos, "s")
				r.hp = 0.0
				break

func _ion(dt: float) -> void:
	if ion_on > 0.0:
		ion_on -= dt
		sim.range_k = 0.78
		for u in sim.units:
			if u.alive:
				u.sh = 0.0
		if ion_on <= 0.0:
			sim.range_k = 1.0
			ion_t = randf_range(20.0, 28.0)
		return
	ion_t -= dt
	if ion_t <= 0.0:
		ion_on = 6.0
		sim.announce.emit("ION STORM: SHIELDS DOWN", Color("#8f9bff"))
