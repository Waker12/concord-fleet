class_name Sim
extends RefCounted
## The battle simulation: a direct port of art/game.js (createGame minus rendering and input).
## Ships fly with momentum, turrets aim, formations hold rows by role, the enemy AI retools,
## researches, expands and warps in capitals. Runs on a fixed step from Main._physics_process.

signal intel(text: String)
signal toast(text: String)
signal game_over(winner: String)
signal announce(text: String, col: Color)   # big banner from the battle director
signal slowmo                               # a capital ship died on screen
signal cinematic(pos: Vector2)              # a big moment the camera should look at
signal comms(kind: String, side: String, ship: String, data: Dictionary)
signal assist(team: String)                   # a side that won't retreat calls nearby fleets for help   # someone talks to you (dialogue box)

## Your fleet formation around your ship, in your ship's frame (x right, -y forward): 3 front, 2 flanks, 3 rear.
const WING_SLOTS := [Vector2(-52, -62), Vector2(0, -80), Vector2(52, -62), Vector2(-74, 0), Vector2(74, 0),
	Vector2(-52, 60), Vector2(0, 78), Vector2(52, 60)]
const WING_MAX := 8
## Allied officers who lead squadrons, task groups and battle lines.
const ALLY_NAMES := ["Mira Solenne", "Tobin Hale", "Ayla Brecht", "Corin Vash", "Nadia Quell", "Rhys Calder",
	"Senna Mori", "Jalen Okoro", "Petra Lune", "Idris Kael", "Wren Halloway", "Soren Adeyemi"]
const ALLY_RANKS := ["Captain", "Commander", "Commodore", "Admiral"]

static func ally_name(rank := 0) -> String:
	return "%s %s" % [ALLY_RANKS[clampi(rank, 0, ALLY_RANKS.size() - 1)], ALLY_NAMES[randi() % ALLY_NAMES.size()]]

const ACE_NAMES := ["Vex Marrow", "Ilsa Corvane", "The Gray Widow", "Halden Rook", "Sable Kiru", "Oren Vast",
	"Dagny Thorne", "Mako Ves", "Juno Kade", "Riven Ash", "Teodor Vale", "Kesh Arno"]
## Rare veteran vessels: the hull keeps its class identity while the vessel receives its own proper name.
const NAMED_VESSELS := ["Spirit of Fire", "Light Eater", "The Eternity", "Oath of Dawn",
	"Last Argument", "Starbreaker", "Quiet Resolve", "Pale Sovereign", "Unbroken", "Crown of Ash"]
const DEFENSE_BATTERY_DAMAGE := 150.0
const DEFENSE_BATTERY_COOLDOWN := 7.2
const DEFENSE_BATTERY_SPLASH := 18.0
var director: Director = null      # campaign only: surprises, hazards, morale
var heat := 0.0                    # recent damage dealt (how hot the fight is)
var range_k := 1.0                 # weapon range factor (nebula, ion storm)
var callouts: Array = []           # off-screen arrivals to point at: {pos, col, t}
## The fleet architecture: each controller owns one concern (see game/fleet/).
var rng := RandomNumberGenerator.new()   # seeded: every decision roll of the new controllers uses it
var fleets: BattleFleets                 # formations, anchors, objectives, hold/withdraw policy
var ships: ShipControl                   # the only system that moves a fighting hull
var targeting: Targeting                 # role/range-aware, stable target selection
var deploy: Deployment                   # arrival reservations, warp-in, warp-out, campaign reconcile
var base_ai: BaseAI = null               # skirmish base automation (research, docks, expansion)
static func named_hull_allowed(ship_id: String) -> bool:
	return DB.U.has(ship_id) and DB.ship_class(ship_id) != "light"

var wrecks: Array = []             # hulks of destroyed ships (pirates salvage them): {pos, key, s, rot, t, size}
var pirates_hired := false         # bribed: the clan fights on your side for this battle
var wing_free := true              # wingmen may break formation to engage (Fleet panel toggle)
var maw_killed := false            # a clan hideout's boss went down
var blackboxes := 0                # salvage-mission black boxes picked up this battle
var salvage := 0                   # campaign: salvage from wrecks (modules, upgrades, bribes)
var aces_down: Array = []          # names of aces destroyed this battle (bounty missions)
var rift_closed := false           # the sector's terror rift was destroyed
var old_killed := false            # an Old One died here
var colony_saved := false          # you cleared the raiders off a civilian colony
var convoy_in := 0                 # escort mission: freighters that made it across / were lost
var convoy_lost := 0

const SLOTS := [[66, 1500], [146, 1528], [66, 1585], [146, 1613], [100, 1690], [454, 1500], [374, 1528], [454, 1585], [374, 1613], [420, 1690], [260, 1562], [260, 1428]]
# Campaign bases are local clusters centred at a seeded interior point, never fixed to the two map edges.
const CAMP_CLUSTER_OFFSETS := [Vector2(-140, 0), Vector2(-70, -121), Vector2(70, -121), Vector2(140, 0), Vector2(70, 121), Vector2(-70, 121),
	Vector2(-200, -180), Vector2(0, -240), Vector2(200, -180), Vector2(200, 180), Vector2(0, 240), Vector2(-200, 180)]
const XPAD := 11
const CTRL_FLAG := 360.0
const CTRL_OUTPOST := 190.0
const LIMIT := {"gantry": 1, "capyard": 2, "artillery": 2, "silo": 1, "raytower": 1}
const DIFF := {"easy": {"cap": 6, "warp": 1.5, "res": 1.5, "dmg": 0.85}, "normal": {"cap": 8, "warp": 1.0, "res": 1.0, "dmg": 1.0}, "hard": {"cap": 10, "warp": 0.75, "res": 0.75, "dmg": 1.15}}
const SIZE_ORDER := {"l": 0, "m": 1, "s": 2}
const SIEGE_SLOT_PROFILES := {
	"bombard": {"mount_x": 0.0, "mount_y": -9.0, "length": 19.0, "width": 7.0, "charge": 1.9, "cooldown": 12.0, "min_range": 72.0, "splash": 38.0, "speed": 145.0},
	"breacher": {"mount_x": 0.0, "mount_y": -26.0, "length": 31.0, "width": 7.5, "charge": 2.4, "cooldown": 14.0, "min_range": 82.0, "splash": 24.0, "speed": 205.0},
	"anvil": {"mount_x": 0.0, "mount_y": -40.0, "length": 46.0, "width": 11.0, "charge": 3.4, "cooldown": 17.0, "min_range": 105.0, "splash": 48.0, "speed": 128.0}
}

var fx = FX.new()
var diff: Dictionary
var t = 0.0
var wave = 0
var wave_t = 8.0
var plan_skip = -1
var captain: Ent.Unit = null       # the player's ship (milestone A)
var cap_goal := Vector2.INF        # where the player ordered it to go
var cap_focus = null               # enemy ship or structure the player clicked: fly into range and focus it
var cap_respawn := 0.0
var use_captain := true
var campaign := false              # node battle inside a campaign run (no waves, no base AI, no relays)
var campaign_engagement := "none" # none | skirmish | clash; calculated from strategic forces
var campaign_blue_points := 0
var campaign_red_points := 0
var cfg := {}
var hotloop_profile: Dictionary = {}

func _profile_start() -> int:
	return Time.get_ticks_usec() if bool(cfg.get("profile_hotloops", false)) else 0

func _profile_end(label: String, started_usec: int) -> void:
	if started_usec <= 0:
		return
	var elapsed: int = Time.get_ticks_usec() - started_usec
	var row: Dictionary = hotloop_profile.get(label, {"calls": 0, "total_usec": 0, "max_usec": 0})
	row.calls = int(row.calls) + 1
	row.total_usec = int(row.total_usec) + elapsed
	row.max_usec = maxi(int(row.max_usec), elapsed)
	hotloop_profile[label] = row
const CAMP_SLOTS := [10, 0, 5, 1, 6, 2, 7, 3, 8, 4, 9, 11]            # false for the menu's background battle
var lost_by := ""
var loot: Array = []               # campaign salvage floating in space: {pos, vel, kind, amt, t}
var eng := {}                      # the captain's refit (Engineering state from the campaign)
var found: Array = []              # module ids salvaged this battle (moved to the cargo hold on write-back)
var tech := 0                  # why a side lost: "captain" when the player's ship died
var od_cd := 0.0                   # Overdrive cooldown
const OD_DUR := 6.0
const OD_CD := 30.0
var relays: Array = []             # [{pos, prog -1..1 (red..blue), owner, contested}]
const RELAY_R := 150.0
const RELAY_SPOTS := [[165.0, 900.0], [110.0, 640.0], [410.0, 1160.0]]  # mid-lane, red-side flank, blue-side flank
var credits = 1240.0
var income = 8.0
var stance = "push"
var tier = {"blue": 3, "red": 3}
var ups = {"blue": {"t3": true}, "red": {"t3": true}}
var research: Array = []           # [{team, id, t, dur}]
var cap = {"blue": 8, "red": 8}
var wcd = {"blue": {}, "red": {}}
var pending = {"blue": false, "red": false}
var over = ""
## Release a finished battle. A Sim is RefCounted, and a battle forms reference cycles that keep it alive after
## it is dropped: the director points back at the sim, queued FX callbacks / beams / missile homing capture the
## sim and its ships, ships point at ships (targets, escorts), and signals hold lambdas. Call this when a battle
## is replaced or a test/benchmark is done with it; the sim must not be updated afterwards.
func dispose() -> void:
	if director != null:
		director.sim = null
	fx.clear()
	# Every entity drops its references to other objects (targets, escorts, drone owners, point-defense locks...).
	for group in [units, drones, stations, miners, builders, mines]:
		for e in group:
			_drop_refs(e)
	# Then the sim's own state: per-tick caches, lists of ships, the director, captain, focus, signals.
	_drop_refs(self, ["fx"])
	for sig in get_signal_list():
		for c in get_signal_connection_list(sig.name):
			disconnect(sig.name, c.callable)

## Null an object's script variables that reference other objects or hold callbacks (lambdas capture objects),
## and replace (not mutate, so shared DB data is never touched) containers that hold either, up to 3 levels down.
static func _drop_refs(o: Object, keep: Array = []) -> void:
	for prop in o.get_property_list():
		if not (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) or keep.has(prop.name):
			continue
		var v = o.get(prop.name)
		if v is Object:
			o.set(prop.name, null)
		elif v is Callable:
			o.set(prop.name, Callable())
		elif (v is Array or v is Dictionary) and _holds_refs(v, 3):
			o.set(prop.name, [] if v is Array else {})

static func _holds_refs(c, depth: int) -> bool:
	for x in (c if c is Array else c.values()):
		if x is Object or x is Callable:
			return true
		if depth > 1 and (x is Array or x is Dictionary) and _holds_refs(x, depth - 1):
			return true
	return false

var units: Array = []
var drones: Array = []
var stations: Array = []
var miners: Array = []
var builders: Array = []
var mines: Array = []
var fields: Array = []
var front = 900.0
var next_id = 1
var flag = {}
var intel_note = {"t": -99.0, "txt": ""}
var place: Dictionary = {}         # active placement ghost {id, ship, cost, pos, msg}
var stats = {"kills": 0, "lost": 0, "built": 0}

# ------------------------------------------------------------------ setup
func _init(difficulty := "normal", with_captain := true, config := {}) -> void:
	use_captain = with_captain
	cfg = config
	campaign = bool(config.get("campaign", not config.is_empty()))
	eng = config.get("eng", {})
	for xt in ["pirate", "old", "civ"]:
		ups[xt] = {}
		wcd[xt] = {}
		cap[xt] = 99
		tier[xt] = 3
		pending[xt] = false
	DB.set_lane(float(config.get("lane", DB.H0)), float(config.get("width", DB.H0)))
	if campaign and not bool(cfg.get("tutorial", false)):
		cfg["_cluster_centers"] = _campaign_cluster_centers()
	diff = DIFF.get(difficulty, DIFF.normal)
	cap.red = diff.cap
	rng.seed = int(config.get("seed", 1)) * 2654435761 + 97
	fleets = BattleFleets.new(self)
	ships = ShipControl.new(self)
	targeting = Targeting.new(self)
	deploy = Deployment.new(self)
	if not campaign:
		base_ai = BaseAI.new(self)
	for f in DB.FIELDS:
		var rocks: Array = []
		for r in f.rocks:
			rocks.append({"pos": Vector2(r.x, r.y), "r": r.r, "seed": int(r.seed), "ore": r.ore, "rot": r.rot, "vr": r.vr})
		fields.append({"pos": Vector2(f.x, f.y), "rocks": rocks})
	for team in ["blue", "red"]:
		var fl = Ent.Flag.new()
		fl.kind = Ent.FLAG
		fl.team = team
		fl.pos = Vector2(DB.CX, DB.by(1712.0) if team == "blue" else DB.H - DB.by(1712.0))
		if campaign and not bool(cfg.get("tutorial", false)):
			var cluster_centers: Dictionary = cfg.get("_cluster_centers", {})
			fl.pos = cluster_centers.get(team, Vector2(DB.CX, DB.H * 0.5))
		fl.rot = 0.0 if team == "blue" else PI
		fl.d = DB.stations.citadel
		fl.key = "st:citadel:" + team
		fl.s = 1.5
		fl.hp = 6000.0; fl.maxhp = 6000.0; fl.sh = 2000.0; fl.maxsh = 2000.0; fl.ar = 10.0
		fl.rad = 52.0
		fl.length = 110.0
		fl.setup_turrets(-PI / 2 if team == "blue" else PI / 2)
		flag[team] = fl
		if campaign:
			# a campaign node: only the structures that stand there, flagships only where they exist
			fl.alive = cfg.get(team + "_flag", false)
			if fl.alive:
				fl.hp = fl.maxhp * float(cfg.get(team + "_flag_hp", 1.0))
			var sl: Array = cfg.get(team, [])
			for i in mini(sl.size(), CAMP_SLOTS.size()):
				var st0 := add_station(team, str(i), sl[i].id, _default_ship(sl[i].id), 1.0, slot_pos(team, CAMP_SLOTS[i]))
				st0.hp = st0.maxhp * clampf(float(sl[i].get("frac", 1.0)), 0.05, 1.0)
			continue
		var layout: Array = DB.LAYOUT[team]
		for i in layout.size():
			var l: Array = layout[i]
			add_station(team, str(i), l[0], l[1] if l.size() > 1 else "", 1.0, slot_pos(team, i))
	for st in stations:
		if st.sid == "lightdock" or st.sid == "heavydock":
			st.prog = 1.0
	var pf = Ent.Flag.new()
	pf.kind = Ent.FLAG
	pf.team = "pirate"
	pf.alive = false
	pf.pos = Vector2(DB.CX, -9999.0)
	flag["pirate"] = pf
	var of = Ent.Flag.new()
	of.kind = Ent.FLAG
	of.team = "old"
	of.alive = false
	of.pos = Vector2(DB.CX, -9999.0)
	flag["old"] = of
	var cf = Ent.Flag.new()
	cf.kind = Ent.FLAG
	cf.team = "civ"
	cf.alive = false
	cf.pos = Vector2(DB.CX, -9999.0)
	flag["civ"] = cf
	if use_captain and not cfg.has("arrive"):
		spawn_captain()
	if campaign and not cfg.get("disable_director", false):
		director = Director.new(self, str(cfg.get("hazard", "")))
		director.phase = int(cfg.get("phase", 0))
		if cfg.get("rift", false):
			director.setup_rift()
		if cfg.get("colony", false):
			director.setup_colony(cfg.get("colony_state", {}))
		if cfg.get("hideout", false):
			director.setup_hideout()
		if cfg.get("convoy", false):
			director.setup_convoy()
		for i in int(cfg.get("blackboxes", 0)):
			loot.append({"pos": Vector2(randf_range(60.0, DB.W - 60.0), randf_range(DB.H * 0.25, DB.H * 0.6)), "vel": Vector2.ZERO, "kind": "blackbox", "amt": 0, "t": -999.0})
	for sp in ([] if campaign else RELAY_SPOTS):
		var relay_x: float = DB.CX + (float(sp[0]) - DB.W0 * 0.5) * DB.W / DB.W0
		relays.append({"pos": Vector2(relay_x, sp[1]), "prog": 0.0, "owner": "", "contested": false})
	for team in ["blue", "red"]:
		var dock: Ent.Station = null
		for s in stations:
			if s.team == team and s.sid == "miningdock":
				dock = s
		if dock == null:
			continue
		for j in 2:
			var m = Ent.Miner.new()
			m.kind = Ent.MINER
			m.team = team
			m.dock = dock
			m.field = fields[([3, 0] if team == "blue" else [5, 0])[j]]
			m.ph = j * 0.5
			m.pos = dock.pos
			m.hp = 120.0; m.maxhp = 120.0
			m.rad = 6.0; m.length = 16.0
			m.d = DB.ships.prospector
			m.key = "ship:prospector:" + team
			m.s = 0.7
			miners.append(m)

## Whether any hostile structure (or flagship) still stands against this team (cached per tick).
func has_structures_hostile(team: String) -> bool:
	var key := "h" + team
	if not _cache.has(key):
		var found := false
		for s in stations:
			if s.alive and hostile(team, s.team) and s.team != "civ":
				found = true
				break
		_cache[key] = found or (flag[other(team)].alive and hostile(team, other(team)))
	return _cache[key]

func other(t2: String) -> String:
	return "red" if t2 == "blue" else "blue"

func fwd_of(t2: String) -> float:
	return -1.0 if t2 == "blue" else 1.0

## Prefer clear asteroid pockets while keeping both sides inside the map, away from fixed edges.
func _campaign_site_clearance(p: Vector2) -> float:
	var clearance: float = INF
	for field in DB.FIELDS:
		var field_pos := Vector2(float(field.x), float(field.y))
		var field_radius: float = maxf(35.0, float(field.get("r", 10.0)) * 2.0)
		clearance = minf(clearance, p.distance_to(field_pos) - field_radius)
	return clearance

## Clearance for the entire local base footprint, not just its centre.
func _campaign_cluster_clearance(center: Vector2, team: String) -> float:
	var clearance: float = INF
	if bool(cfg.get(team + "_flag", false)):
		clearance = _campaign_site_clearance(center) - 52.0  # campaign flagship collision radius
	var structures: Array = cfg.get(team, [])
	for i in mini(structures.size(), CAMP_CLUSTER_OFFSETS.size()):
		var spec: Dictionary = structures[i]
		var sid: String = str(spec.get("id", ""))
		if not DB.stations.has(sid):
			continue
		var bounds: Dictionary = DB.stations[sid].bounds
		var footprint_radius: float = maxf(float(bounds.hw), (float(bounds.bot) - float(bounds.top)) * 0.5) * float(DB.STS.get(sid, 1.0)) + 6.0
		var station_pos: Vector2 = center + CAMP_CLUSTER_OFFSETS[i]
		clearance = minf(clearance, _campaign_site_clearance(station_pos) - footprint_radius)
	return clearance if clearance != INF else _campaign_site_clearance(center)

## Stable per-sector base locations. Opposing bases are selected as a pair so both have clear asteroid approaches.
func _campaign_cluster_centers() -> Dictionary:
	var result: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = (int(cfg.get("node", 0)) + 1) * 104729 + int(DB.W) * 31 + int(DB.H) * 17 + 9187
	var margin: float = maxf(minf(DB.W, DB.H) * 0.24, 260.0)
	var separation: float = minf(DB.W, DB.H) * 0.50
	var blue_present: bool = bool(cfg.get("blue_flag", false)) or not Array(cfg.get("blue", [])).is_empty()
	var red_present: bool = bool(cfg.get("red_flag", false)) or not Array(cfg.get("red", [])).is_empty()
	var sites: Array = []
	# A deterministic lattice guarantees coverage of narrow clear pockets that pure random sampling can miss.
	var grid_steps := 18
	for gx in range(grid_steps):
		for gy in range(grid_steps):
			var site := Vector2(
				lerpf(margin, DB.W - margin, float(gx) / float(grid_steps - 1)),
				lerpf(margin, DB.H - margin, float(gy) / float(grid_steps - 1)))
			sites.append({"pos": site, "blue_clearance": _campaign_cluster_clearance(site, "blue"),
			"red_clearance": _campaign_cluster_clearance(site, "red")})
	for attempt in 256:
		var site := Vector2(rng.randf_range(margin, DB.W - margin), rng.randf_range(margin, DB.H - margin))
		sites.append({"pos": site, "blue_clearance": _campaign_cluster_clearance(site, "blue"),
			"red_clearance": _campaign_cluster_clearance(site, "red")})
	var blue_center := Vector2(DB.CX, DB.H * 0.5)
	var red_center := Vector2(DB.CX, DB.H * 0.5)
	if blue_present and red_present:
		# Optimize the weaker site first: neither side should receive the only good pocket.
		var best_pair_score: float = -INF
		for blue_site in sites:
			for red_site in sites:
				var candidate_blue: Vector2 = blue_site.pos
				var candidate_red: Vector2 = red_site.pos
				var distance: float = candidate_blue.distance_to(candidate_red)
				if distance < separation:
					continue
				var min_clearance: float = minf(float(blue_site.blue_clearance), float(red_site.red_clearance))
				var mean_clearance: float = (float(blue_site.blue_clearance) + float(red_site.red_clearance)) * 0.5
				var score: float = min_clearance + mean_clearance * 0.08 + rng.randf_range(0.0, 12.0)
				if score > best_pair_score:
					best_pair_score = score
					blue_center = candidate_blue
					red_center = candidate_red
		# If a future arena is too constrained, retain the strongest separation available.
		if best_pair_score == -INF:
			var best_distance: float = -INF
			for blue_site in sites:
				for red_site in sites:
					var candidate_blue: Vector2 = blue_site.pos
					var candidate_red: Vector2 = red_site.pos
					var distance: float = candidate_blue.distance_to(candidate_red)
					if distance > best_distance:
						best_distance = distance
						blue_center = candidate_blue
						red_center = candidate_red
	elif blue_present or red_present:
		var best_score: float = -INF
		var selected := Vector2(DB.CX, DB.H * 0.5)
		for site in sites:
			var score: float = float(site.blue_clearance if blue_present else site.red_clearance) + rng.randf_range(0.0, 18.0)
			if score > best_score:
				best_score = score
				selected = site.pos
		if blue_present:
			blue_center = selected
		else:
			red_center = selected
	if blue_present:
		result["blue"] = blue_center
	if red_present:
		result["red"] = red_center
	return result

func slot_pos(team: String, i: int) -> Vector2:
	var s: Array = SLOTS[i]
	if bool(cfg.get("tutorial", false)) and team == "blue":
		# The tutorial is initialized through the campaign station-slot path,
		# whose first six structures use CAMP_SLOTS rather than sequential
		# slot indices. Resolve the structure's authored order before mapping
		# it into the compact Earth Station cluster.
		var tutorial_order: int = CAMP_SLOTS.slice(0, 6).find(i)
		if tutorial_order >= 0:
			# Put the defensive battery forward toward the incoming enemy fleet;
			# production, economy and research structures stay behind it.
			var tutorial_positions := [Vector2(680.0, DB.by(1530.0)), Vector2(900.0, DB.by(1530.0)), Vector2(1120.0, DB.by(1530.0)),
				Vector2(900.0, DB.by(1370.0)), Vector2(790.0, DB.by(1710.0)), Vector2(1010.0, DB.by(1710.0))]
			return tutorial_positions[tutorial_order]
	if campaign and not bool(cfg.get("tutorial", false)):
		var centers: Dictionary = cfg.get("_cluster_centers", {})
		var center: Vector2 = centers.get(team, Vector2(DB.CX, DB.H * 0.5))
		var order: int = CAMP_SLOTS.find(i)
		var offset: Vector2 = CAMP_CLUSTER_OFFSETS[clampi(order, 0, CAMP_CLUSTER_OFFSETS.size() - 1)]
		return center + offset
	var x: float = DB.CX + (float(s[0]) - DB.W0 / 2.0) * DB.W / DB.W0
	var y: float = DB.by(s[1])
	return Vector2(clampf(x, 70.0, DB.W - 70.0), y if team == "blue" else DB.H - y)

func add_station(team: String, slot_id: String, id: String, ship: String, built: float, p: Vector2) -> Ent.Station:
	var st = Ent.Station.new()
	st.kind = Ent.STATION
	st.team = team
	st.slot_id = slot_id
	st.sid = id
	st.ship = ship
	st.pos = p
	st.rot = 0.0 if team == "blue" else PI
	st.d = DB.stations[id]
	st.key = "st:%s:%s" % [id, team]
	st.s = DB.STS.get(id, 1.0)
	st.build = built
	st.prog = randf_range(0.2, 0.6)
	if id == "capyard":
		st.prog = 0.62 if team == "blue" else 0.5
	if id == "gantry":
		st.prog = 0.0
	var hp: Array = DB.STHP.get(id, [600, 200])
	st.hp = hp[0]; st.maxhp = hp[0]; st.sh = hp[1]; st.maxsh = hp[1]
	st.ar = 8.0 if id == "defense" else 5.0
	var b: Dictionary = st.d.bounds
	st.rad = maxf(b.hw, (b.bot - b.top) / 2.0) * st.s
	st.length = (b.bot - b.top) * st.s
	st.cd = randf_range(1, 3)
	st.setup_turrets(-PI / 2 if team == "blue" else PI / 2)
	stations = stations.filter(func(x): return not (x.team == team and x.slot_id == slot_id))
	stations.append(st)
	return st

# ------------------------------------------------------------------ geometry
static func wrapa(a: float) -> float:
	return atan2(sin(a), cos(a))

func l2w(e, lx: float, ly: float) -> Vector2:
	return e.pos + Vector2(lx, ly).rotated(e.rot) * e.s

func tpos(e, i: int) -> Vector2:
	var tt: Dictionary = e.d.turrets[i]
	return l2w(e, tt.x, tt.y)

func muzzle(e, i: int, side := 0.0) -> Vector2:
	var tt: Dictionary = e.d.turrets[i]
	var p = tpos(e, i)
	var a: float = e.angs[i]
	var ln: float = DB.tl_len(tt.type) * tt.r * e.s
	var off: float = side * tt.r * 0.36 * e.s
	return p + Vector2(cos(a), sin(a)) * ln + Vector2(-sin(a), cos(a)) * off

func ell(e) -> Dictionary:
	var b: Dictionary = e.d.bounds
	return {"c": e.pos, "rx": b.hw * e.s * 1.25 + 2.0, "ry": (b.bot - b.top) / 2.0 * e.s * 1.02 + 2.0, "alive": e.alive}

func edge(e, from: Vector2, k := 1.0) -> Vector2:
	var q = ell(e)
	var a = (from - e.pos).angle()
	return e.pos + Vector2(cos(a) * q.rx * k, sin(a) * q.ry * k)

func hit_pt(tg, f: Vector2) -> Vector2:
	if tg.sh > 0 or tg.kind == Ent.FLAG or tg.kind == Ent.STATION or tg.bubble > 0:
		return edge(tg, f)
	return edge(tg, f, 0.5)

var _cache := {}

## Enemy lists are rebuilt once per step (they were the hot path: every ship asked every frame).
func enemies_of(team: String) -> Array:
	var k := "e" + team
	if not _cache.has(k):
		_cache[k] = units.filter(func(u): return u.alive and hostile(team, u.team))
	return _cache[k]

## Stable per-tick team membership. Keep dead entries until the next tick so callers retain
## their original alive checks and iteration order; spawn() invalidates this cache.
func team_units_of(team: String) -> Array:
	var key := "u" + team
	if not _cache.has(key):
		var started_usec: int = _profile_start()
		_cache[key] = units.filter(func(u): return u.team == team)
		_profile_end("team_list_build", started_usec)
	return _cache[key]

## Aura providers are a much smaller subset than all friendly ships. Reuse their ordered list
## for every ship update in this tick; alive/range checks remain live.
func aura_units_of(team: String) -> Array:
	var key := "a" + team
	if not _cache.has(key):
		var started_usec: int = _profile_start()
		_cache[key] = team_units_of(team).filter(func(u): return u.def.get("aura", 0))
		_profile_end("aura_list_build", started_usec)
	return _cache[key]

func hostile(a: String, b: String) -> bool:
	if a == b:
		return false
	if pirates_hired and ((a == "pirate" and b == "blue") or (a == "blue" and b == "pirate")):
		return false
	if (a == "civ" and b == "blue") or (a == "blue" and b == "civ"):
		return false
	return true

func detected(team: String, e) -> bool:
	if flag[team].pos.distance_to(e.pos) < 140:
		return true
	for o in team_units_of(team):
		if o.alive:
			var dd: float = o.pos.distance_to(e.pos)
			# Tutorial escorts share local sensor contacts for ordinary uncloaked hulls.
			if cfg.get("tutorial", false) and team == "blue" and not e.def.get("cloak", 0) and dd < 260.0:
				return true
			if o.def.get("aura", 0) and dd < 200:
				return true
			if dd < (170.0 if o.ship == "aegis" else 60.0):
				return true
	for s in stations:
		if s.team == team and s.sid == "outpost" and s.pos.distance_to(e.pos) < 150:
			return true
	return false

func foes(team: String) -> Array:
	var k := "f" + team
	if not _cache.has(k):
		_cache[k] = enemies_of(team).filter(func(e): return not (e.cl > 0.5) or detected(team, e))
	return _cache[k]

func barrier_hit(w: Ent.Unit, from: Vector2, tg) -> bool:
	var B = l2w(w, 0, -46)
	var fw = Vector2(sin(w.rot), -cos(w.rot))
	var df = (from - B).dot(fw)
	var dt2: float = (tg.pos - B).dot(fw)
	if df < 4 or dt2 > 0 or tg.pos.distance_to(B) > 140:
		return false
	var k = df / (df - dt2)
	var p: Vector2 = from + (tg.pos - from) * k
	var lat = absf((p - B).dot(Vector2(-fw.y, fw.x)))
	if lat > 30.0 * w.s / 0.95:
		return false
	w.bar_hp = p
	return true

## Available frontline strength: damaged ships count at remaining hull/shields, but
## ships still warping in or already withdrawing do not count until they can fight.
func power(team: String) -> float:
	var s := 0.0
	for u in team_units_of(team):
		if u.alive and not u.regroup and u.warp_t <= 0.0 and u.leave_t < 0.0:
			s += maxf(0.0, u.hp) + maxf(0.0, u.sh)
	return s

func softs(team: String) -> Array:
	var out: Array = []
	for m in miners:
		if m.alive and m.team != team:
			out.append(m)
	for b in builders:
		if b.alive and b.team != team:
			out.append(b)
	return out

func nearest(e, list: Array, max_d: float):
	var started_usec: int = _profile_start()
	var result = _nearest_impl(e, list, max_d)
	_profile_end("nearest_scan", started_usec)
	return result

func _nearest_impl(e, list: Array, max_d: float):
	var best = null
	var bd = max_d
	for o in list:
		var d: float = e.pos.distance_to(o.pos)
		if d < bd:
			bd = d
			best = o
	return best

func vis(p: Vector2, m := 60.0) -> bool:
	return fx.visible(p, m)

func hull_for(team: String, ship: String) -> Dictionary:
	return DB.hull_for(ship, ups[team])

## A team's stats for a ship: the base table with its finished research applied (mods + extra weapons).
var _defc := {}
func def_for(team: String, ship: String) -> Dictionary:
	var key := "%s:%s:%d" % [team, ship, ups[team].size()]
	if _defc.has(key):
		return _defc[key]
	var d: Dictionary = DB.U[ship].duplicate(true)
	# Siege ships open fire from farther out than frontline ships; the Anvil gets a
	# dedicated spinal cannon with a 420 px engagement envelope.
	if ship == "anvil":
		d.rng = 420.0
	elif float(d.get("siege", 0.0)) > 0.0:
		d.rng = float(d.rng) * 1.25
	for uid in ups[team].keys():
		var up: Dictionary = DB.upg.get(uid, {})
		if up.get("ship") != ship:
			continue
		var m: Dictionary = up.get("mods", {})
		for k in m.keys():
			match k:
				"cd":
					for w in d.w:
						if w.has("cd"):
							w.cd *= m.cd
				"dmg":
					for w in d.w:
						for f in ["dmg", "dps"]:
							if w.has(f):
								w[f] *= m.dmg
				"heal":
					for w in d.w:
						if w.has("hps"):
							w.hps *= m.heal
				_:
					if d.has(k):
						d[k] = d[k] * m[k]
		for w in up.get("wadd", []):
			d.w.append(w.duplicate(true))
	# Move the primary ranged siege weapon into an independent hull hardpoint.
	if SIEGE_SLOT_PROFILES.has(ship) and not d.w.is_empty():
		var siege_weapon: Dictionary = d.w[0].duplicate(true)
		d.w.remove_at(0)
		siege_weapon["source_turret"] = int(siege_weapon.get("tur", -1))
		siege_weapon.erase("tur")
		siege_weapon["t"] = "siege_cannon"
		siege_weapon["mult"] = float(d.get("siege", 1.0))
		siege_weapon["ch"] = float(SIEGE_SLOT_PROFILES[ship].charge)
		d["siege_weapon"] = siege_weapon
		d["siege_slot"] = SIEGE_SLOT_PROFILES[ship].duplicate(true)
	_defc[key] = d
	return d

func set_def(u: Ent.Unit, nd: Dictionary) -> void:
	u.d = nd
	u.key = "ship:%s:%s" % [nd.id, u.team]
	u.setup_turrets(u.rot - PI / 2)
	var b: Dictionary = nd.bounds
	u.rad = b.hw * u.s
	u.length = (b.bot - b.top) * u.s

func spawn(team: String, ship: String, p: Vector2, rot: float) -> Array:
	var def: Dictionary = def_for(team, ship)
	var n: int = def.get("n", 1)
	var out: Array = []
	for i in n:
		var ox = (i - (n - 1) / 2.0) * 9.0
		var u = Ent.Unit.new()
		u.kind = Ent.UNIT
		u.id = next_id
		next_id += 1
		u.team = team
		u.ship = ship
		u.def = def
		u.role = def.role
		u.size = def.size
		u.pos = p + Vector2(cos(rot), sin(rot)) * ox
		u.rot = rot
		u.s = def.sc
		u.hp = def.hp; u.maxhp = def.hp; u.sh = def.sh; u.maxsh = def.sh
		u.vel = Vector2(sin(rot), -cos(rot)) * def.sp * 0.4
		for w in def.w:
			u.cds.append(w.cd * randf_range(0.4, 0.9) + w.get("off", 0.0))
		u.jitter = randf_range(0, 100)
		u.cl = 1.0 if def.get("cloak", 0) else 0.0
		u.ar = DB.ships[ship].get("ar", 0)
		set_def(u, hull_for(team, ship))
		units.append(u)
		_cache.clear()
		out.append(u)
	return out

# ------------------------------------------------------------------ damage
func damage(tg, amt: float, type: String, from: Vector2, cal: String = "m", by = null, siege_slot := false, siege_multiplier := 0.0) -> void:
	if by != null and by.team == "red":
		amt *= diff.dmg
	if tg == null or not tg.alive or over != "":
		return
	var ang = (from - tg.pos).angle()
	var show = cal != "" and vis(tg.pos)
	if tg.kind == Ent.UNIT and type != "beam":
		for w in team_units_of(tg.team):
			if w.alive and w.def.get("barrier", 0) and w.bar > 0 and barrier_hit(w, from, tg):
				w.bar -= amt
				w.bar_hit = t
				if vis(w.bar_hp):
					fx.flash(w.bar_hp, 9.0 if cal == "l" else 6.0, DB.WC.shield, 0.18)
					fx.spark(w.bar_hp, 3, DB.WC.shield, 90, 0.3)
				w.bar_fl = 1.0
				if w.bar <= 0:
					w.bar = 0
					w.bar_down = 8.0
					var B = l2w(w, 0, -46)
					fx.shield_break(func(): return {"c": B, "rx": 30.0, "ry": 12.0, "alive": true})
				return
	if by != null and by is Ent.Unit and by.rank > 0:
		amt *= 1.0 + 0.12 * by.rank
	if tg.kind == Ent.STATION or tg.kind == Ent.FLAG:
		amt *= overtime()
	if by != null and by is Ent.Unit and by.def.has("siege"):
		if tg.kind == Ent.STATION or tg.kind == Ent.FLAG:
			var slot_mult: float = siege_multiplier if siege_slot and siege_multiplier > 0.0 else float(by.def.siege)
			amt *= slot_mult if (siege_slot or not by.def.has("siege_weapon")) else DB.FORT
		else:
			amt *= by.def.get("vsShip", 1.0)
	elif by != null and by is Ent.Unit and (tg.kind == Ent.STATION or tg.kind == Ent.FLAG):
		amt *= DB.FORT  # building armor: only siege ships hit bases at full strength
	var m: Array = DB.MULT.get(type, [1, 1])
	tg.last_hit = t
	if cal != "":
		tg.flash = maxf(tg.flash, {"s": 0.12, "m": 0.22, "l": 0.35}[cal])
	if tg.kind == Ent.UNIT:
		for h in team_units_of(tg.team):
			if h.alive and h.def.get("dome", 0) and h.pos.distance_to(tg.pos) < h.def.dome * h.s:
				amt *= 0.6
				break
	if tg.bubble > 0:
		tg.bubble -= amt
		if show:
			fx.shield_hit(func(): var q := ell(tg); q.rx += 3.0; q.ry += 3.0; return q, ang, cal)
		if tg.bubble <= 0:
			tg.bubble = 0
			tg.bubble_t = 0
			fx.shield_break(func(): return ell(tg))
		return
	if tg.sh > 0:
		tg.sh -= amt * m[0] * _wmod.x
		if show:
			fx.shield_hit(func(): return ell(tg), ang, cal)
		if tg.sh <= 0:
			tg.sh = 0
			if tg.kind != Ent.FLAG:
				fx.shield_break(func(): return ell(tg))
	else:
		var ar: float = tg.ar * (0.0 if type == "ap" else (0.25 if type == "kinetic" else 1.0))
		var raw: float = amt * m[1] * _wmod.y
		tg.hp -= maxf(raw * 0.2, raw - ar)
		heat += raw
		if tg.kind == Ent.UNIT and tg.size == "l" and tg.hp > 0.0:
			_damage_state(tg, from)
		if show:
			var p: Vector2 = edge(tg, from, 0.78) + Vector2(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2))
			var deflect: bool = tg.ar >= 4 and raw < tg.ar * 1.5
			fx.impact(p, "s" if deflect else cal, from, type)
			if deflect:
				fx.spark(p, 2, Color("#e8eef5"), 110, 0.2)
	if tg.hp <= 0:
		match tg.kind:
			Ent.FLAG: flag_down(tg)
			Ent.STATION: station_down(tg)
			Ent.MINER:
				tg.alive = false
				tg.dead = 15.0
				fx.death_small(tg.key, tg.d, tg.pos, 0.7, tg.rot)
			Ent.BUILDER:
				tg.alive = false
				fx.death_small(tg.key, tg.d, tg.pos, 1.1, tg.rot)
			_: kill(tg, by)

var deaths: Array = []   # recent losses for the director's war chatter: {team, ship, size, ace, wing, tag, pos, t}
func kill(u: Ent.Unit, by) -> void:
	deaths.append({"team": u.team, "ship": u.ship, "size": u.size, "ace": u.ace, "wing": u.wing, "tag": u.fleet_tag, "pos": u.pos, "t": t, "cap": u.captain, "tutorial_siege": u.tutorial_siege})
	u.alive = false
	u.tgt = null
	u.aim_tgt = null
	if u.size == "s":
		fx.death_small(u.key, u.d, u.pos, u.s, u.rot, u.vel)
	elif u.size == "m":
		fx.death_medium(u.key, u.d, u.pos, u.s, u.rot, u.vel)
	else:
		fx.break_ship(u.key, u.d, u.pos, u.s, u.rot)
	if campaign and u.size != "s":
		wrecks.append({"pos": u.pos, "key": u.key, "s": u.s, "rot": u.rot, "t": 40.0, "size": u.size})
	if u.ace != "" and u.ace != "Derelict":
		aces_down.append(u.ace)
	if u.convoy:
		convoy_lost += 1
	if u.ship == "kraken":
		old_killed = true
		announce.emit("THE OLD ONE FALLS", Color("#d070ff"))
	if u.ship == "maw":
		maw_killed = true
		announce.emit("THE MAW IS DOWN: THE HIDEOUT BREAKS", Color("#2fa86a"))
	if u.size == "l":
		var bp: Vector2 = u.pos
		fx.at(0.75, func(): _reactor_blast(bp))
		if vis(u.pos):
			slowmo.emit()
	if u.ace != "" and campaign:
		var ids: Array = Engineering.MODULES.keys()
		loot.append({"pos": u.pos + Vector2(randf_range(-14, 14), randf_range(-14, 14)), "vel": Vector2(randf_range(-10, 10), randf_range(-10, 10)), "kind": "module", "amt": 0, "mod": ids[randi() % ids.size()], "t": 0.0})
		loot.append({"pos": u.pos, "vel": Vector2.ZERO, "kind": "tech", "amt": 2, "t": 0.0})
		if u.ace != "Derelict":
			announce.emit("ACE DOWN: %s" % u.ace.to_upper(), Color("#ffc861"))
	if u.team != "blue" and campaign:
		_drop_loot(u)
	elif u.team == "red":
		credits += round(DB.COST.get(u.ship, 100) / float(u.def.get("n", 1)) * 0.12)
		stats.kills += 1
	else:
		stats.lost += 1
	if by != null and by is Ent.Unit and by.alive:
		by.xp += {"s": 1, "m": 2, "l": 6}[u.size]
		var r = 3 if by.xp >= 16 else (2 if by.xp >= 8 else (1 if by.xp >= 3 else 0))
		if r > by.rank:
			var gain = 1.0 + 0.1 * r
			var old = 1.0 + 0.1 * by.rank
			by.maxhp = by.maxhp / old * gain
			by.hp = minf(by.maxhp, by.hp + by.maxhp * 0.25)
			by.rank = r
			if vis(by.pos):
				fx.ring(by.pos, by.rad, by.rad * 2.4, Color(1, 0.78, 0.35), 0.6, 1.4)
				fx.text(by.pos - Vector2(0, by.length * 0.5 + 6), ["", "Veteran", "Elite", "Ace"][r], Color("#ffc861"))
				fx.snd("refit", by.pos)

func station_down(st: Ent.Station) -> void:
	if st.sid == "rift":
		rift_closed = true
		announce.emit("TERROR RIFT CLOSED", Color("#2fa86a"))
		fx.ring(st.pos, 20.0, 220.0, Color("#d070ff"), 1.0, 3.0)
	st.alive = false
	fx.death_medium(st.key, st.d, st.pos, st.s, st.rot)
	fx.boom(st.pos, "l")
	stations.erase(st)
	_check_elim(st.team)

## Artillery Platform: siege craft and capitals first, then the nearest ship, between 110 and 440 px.
func _arty_target(st: Ent.Station):
	var best = null
	var bs := 1e9
	for e in foes(st.team):
		var d: float = st.pos.distance_to(e.pos)
		if d > 440.0 or d < 110.0:
			continue
		var sc: float = d - (250.0 if e.def.has("siege") else (120.0 if e.def.get("cap", 0) else 0.0))
		if sc < bs:
			bs = sc
			best = e
	return best

func _platform_shell(st: Ent.Station, tg) -> void:
	fx.charge(st, 0, 0.6, func():
		if not tg.alive:
			return
		var f = muzzle(st, 0)
		var lead: Vector2 = tg.pos + tg.vel * 1.2 + Vector2(randf_range(-10, 10), randf_range(-10, 10))
		fx.shell(f, lead, func(p: Vector2):
			fx.boom(p, "m")
			for e in enemies_of(st.team):
				var dd = e.pos.distance_to(p)
				if dd < 36 + e.rad * 0.5:
					damage(e, 120.0 if dd < 14 + e.rad * 0.5 else 66.0, "kinetic", p, "l", null))
		fx.snd("battery_fire_huge", f))

## Derelict Relays: ships within RELAY_R take one in 16 s (an enemy-held one first reverts to neutral in
## 10 s); both sides present = contested, no progress. Each held relay: +1 fleet cap, +3 credits/s (player).
func relays_held(team: String) -> int:
	return relays.filter(func(r): return r.owner == team).size()

func cap_of(team: String) -> int:
	return cap[team] + relays_held(team)

func _update_relays(dt: float) -> void:
	for r in relays:
		var nb := 0
		var nr := 0
		for u in units:
			if u.alive and not u.def.get("fighter", 0) and u.pos.distance_squared_to(r.pos) < RELAY_R * RELAY_R:
				if u.team == "blue":
					nb += 1
				else:
					nr += 1
		r.contested = nb > 0 and nr > 0
		if r.contested or (nb == 0 and nr == 0):
			continue
		var dir := 1.0 if nb > 0 else -1.0
		var rate := 0.1 if r.prog * dir < 0.0 else 1.0 / 16.0
		r.prog = clampf(r.prog + dir * rate * dt, -1.0, 1.0)
		var was: String = r.owner
		if r.prog >= 1.0:
			r.owner = "blue"
		elif r.prog <= -1.0:
			r.owner = "red"
		elif (was == "blue" and r.prog <= 0.0) or (was == "red" and r.prog >= 0.0):
			r.owner = ""
		if r.owner != was:
			if r.owner == "blue":
				toast.emit("Relay captured: +1 fleet cap, +3 credits/s")
				fx.ring(r.pos, 10, 60, DB.TEAMS.blue.e, 0.8)
			elif r.owner == "red":
				intel_text("The enemy captured a Derelict Relay")
				fx.ring(r.pos, 10, 60, DB.TEAMS.red.e, 0.8)
			elif was == "blue":
				toast.emit("Relay lost")

## Overtime: bases weaken every round past DB.OT_ROUND so a match always ends.
func overtime() -> float:
	if campaign:
		return 1.0
	return 1.0 + DB.OT_STEP * maxf(0.0, wave - DB.OT_ROUND)

## Planning beat: the last DB.PLAN sim-seconds before a round launches (Main slows time while it runs).
func planning() -> bool:
	return over == "" and wave_t <= DB.PLAN

func plan_slow() -> bool:
	return false  # the user chose no slow motion: the card shows while time keeps running

## Ships a team's docks will launch at the next round start, e.g. {"aegis": 2, "lancer": 1}.
func next_wave(team: String) -> Dictionary:
	var out := {}
	for s in stations:
		if s.team == team and s.alive and s.build >= 1 and (s.sid == "lightdock" or s.sid == "heavydock") and DB.U.has(s.ship):
			out[s.ship] = out.get(s.ship, 0) + int(DB.U[s.ship].get("n", 1))
	return out

## A side is beaten only when its flagship and every one of its structures are destroyed.
func structures_left(team: String) -> int:
	return stations.filter(func(s): return s.team == team and s.alive).size()

func _check_elim(team: String) -> void:
	if campaign or over != "" or flag[team].alive or structures_left(team) > 0:
		return
	over = other(team)
	var w: String = over
	fx.at(2.6, func(): game_over.emit(w))

## ---- captain (player ship) ------------------------------------------------------------------
func _captain_def() -> Dictionary:
	var d: Dictionary = def_for("blue", "falchion").duplicate(true)
	d.hp *= 3.5
	d.sh *= 2.5
	d.sp *= 1.4
	d.acc *= 1.6
	d.turn *= 1.5
	d.rng *= 1.1
	d.role = "front"
	return d

func spawn_captain(at := Vector2.INF) -> void:
	var home: Vector2 = Vector2.INF
	if flag.blue.alive:
		home = flag.blue.pos
	else:
		var allied_stations: Array = stations.filter(func(s): return s.alive and s.team == "blue")
		if not allied_stations.is_empty():
			# Use the most central allied station as the local rally point in forward-base sectors.
			allied_stations.sort_custom(func(a, b): return a.pos.distance_squared_to(Vector2(DB.CX, DB.H * 0.5)) < b.pos.distance_squared_to(Vector2(DB.CX, DB.H * 0.5)))
			home = allied_stations[0].pos
	if home == Vector2.INF:
		if not campaign:
			return
		# An open/neutral sector has no friendly installation: start at a safe central rally point.
		home = Vector2(DB.CX, DB.H * 0.5)
	var p: Vector2 = home + Vector2(0, -150)
	if campaign:
		p = _clear_spot(home + Vector2(0, -180)) if at == Vector2.INF else at
	var u: Ent.Unit = spawn("blue", "falchion", p, 0.0)[0]
	u.captain = true
	_apply_captain(u)
	u.hp = u.maxhp
	u.sh = u.maxsh
	if campaign:
		u.hp = u.maxhp * clampf(float(cfg.get("cap_hp", 1.0)), 0.05, 1.0)
		u.arrive = 1.0
		u.warp_t = 1.2
	captain = u
	cap_goal = p
	if vis(p):
		fx.ring(p, 8, 50, Color("#ffc861"), 0.6)

## The first spot near `p` (behind our formation) clear of structures and the flagship.
func _clear_spot(p: Vector2) -> Vector2:
	for off in [Vector2.ZERO, Vector2(-120, 0), Vector2(120, 0), Vector2(0, 70), Vector2(-120, 70), Vector2(120, 70), Vector2(0, -60)]:
		var q: Vector2 = p + off
		var ok: bool = not (flag.blue.alive and flag.blue.pos.distance_to(q) < 110.0)
		for st in stations:
			if st.alive and st.pos.distance_to(q) < footprint(st.sid) + 34.0:
				ok = false
				break
		if ok:
			return q
	return p

## Rebuild the captain from its base stats and the Engineering refit (keeps its hull and shield fraction).
func _apply_captain(u: Ent.Unit) -> void:
	var hf: float = u.hp / maxf(1.0, u.maxhp)
	var sf: float = u.sh / maxf(1.0, u.maxsh)
	var d := _captain_def()
	var hull: Dictionary = hull_for("blue", "falchion").duplicate(true)
	Engineering.apply(d, hull, eng)
	u.def = d
	u.maxhp = d.hp
	u.maxsh = d.sh
	u.hp = d.hp * hf
	u.sh = d.sh * sf
	u.ar = DB.ships.falchion.get("ar", 0) + int(d.get("ar_add", 0))
	u.s = d.sc * 1.15 * (1.0 + 0.04 * (int(d.get("tier", 1)) - 1))
	set_def(u, hull)
	while u.cds.size() < d.w.size():
		u.cds.append(1.0)
	u.cds.resize(d.w.size())

## Engineering changed mid-sector: refit the captain in place.
func refit_captain(e: Dictionary) -> void:
	eng = e
	_defc.clear()
	if captain != null and captain.alive:
		_apply_captain(captain)
		fx.ring(captain.pos, captain.rad, captain.rad * 2.2, Color("#6dff9e"), 0.45, 1.2)
		fx.snd("refit", captain.pos)

func _default_ship(sid: String) -> String:
	var b: Array = DB.stations.get(sid, {}).get("builds", [])
	return b[0] if not b.is_empty() and sid != "gantry" else ""

## First fleet-formation slot not taken by a wingman (-1 when full).
func free_wing_slot() -> int:
	var used := {}
	for x in units:
		if x.alive and x.wing and x.wslot >= 0:
			used[x.wslot] = true
	for k in WING_MAX:
		if not used.has(k):
			return k
	return -1

## World position of a formation slot around your ship.
func wing_offset(k: int) -> Vector2:
	return WING_SLOTS[maxi(0, k) % WING_SLOTS.size()]

## World position of a formation slot around your ship.
func wing_pos(k: int) -> Vector2:
	if captain == null:
		return Vector2(DB.CX, DB.H * 0.7)
	var off: Vector2 = WING_SLOTS[maxi(0, k) % WING_SLOTS.size()]
	return captain.pos + off.rotated(captain.rot)

## A side may build in this sector only around its HQ or a deployed Citadel.
func claimed(team: String) -> bool:
	if flag[team].alive:
		return true
	return stations.any(func(s): return s.alive and s.team == team and s.sid == "citadel")

## Whether your Concordia can deploy here: no enemy structures and no enemy warships in the sector.
func can_deploy() -> String:
	if structures_left("red") > 0 or flag.red.alive:
		return "Enemy structures here: take the sector first"
	if units.any(func(x): return x.alive and x.team == "red"):
		return "Clear the enemy fleet first"
	if claimed("blue"):
		return "This sector is already claimed"
	return ""

## The Concordia unfolds into a Citadel battlestation where it stands: the sector is yours to build in.
func deploy_mcv(u: Ent.Unit) -> bool:
	if can_deploy() != "":
		return false
	var p := Vector2(clampf(u.pos.x, 70.0, DB.W - 70.0), clampf(u.pos.y, DB.H * 0.5, DB.H - 90.0))
	u.alive = false
	_cache.clear()
	add_station("blue", "cit", "citadel", "", 0.0, p)
	fx.warp_in(p, 0.0, 90.0, DB.TEAMS.blue.e, 1.2)
	fx.snd("build", p)
	announce.emit("CONCORDIA DEPLOYS: SECTOR CLAIMED", Color("#1fd4c8"))
	comms.emit("deploy", "home", "concordia", {})
	Audio.play("deploy")
	return true

## Recruit an allied ship already in the sector into your fleet.
func recruit_unit(u: Ent.Unit) -> bool:
	var k := free_wing_slot()
	if k < 0 or u.wing or u.captain or u.convoy or u.team != "blue":
		return false
	u.wing = true
	u.wslot = k
	fx.ring(u.pos, u.rad, u.rad * 2.4, Color("#ffc861"), 0.5, 1.4)
	fx.snd("refit", u.pos)
	return true

## A named enemy ace: tougher, veteran rank, gold name tag; it drops a bounty when destroyed.
func make_ace(u: Ent.Unit, nm: String) -> void:
	u.ace = nm
	if u.team == "red":
		comms.emit("ace", "red", u.ship, {"ace": nm})
	elif u.team == "blue" and not u.captain:
		comms.emit("ally_ace", "blue", u.ship, {"ace": nm})
	var f: float = u.hp / maxf(1.0, u.maxhp)
	u.maxhp *= 1.6
	u.hp = u.maxhp * f
	u.maxsh *= 1.4
	u.sh = u.maxsh
	u.rank = 3

func roll_named_vessel_name() -> String:
	var unused: Array = NAMED_VESSELS.filter(func(nm: String):
		return not units.any(func(existing: Ent.Unit): return existing.alive and existing.vessel_name == nm)
	)
	var pool: Array = unused if not unused.is_empty() else NAMED_VESSELS
	return str(pool[randi() % pool.size()])

## Named vessels are rare, individually identified veterans of an existing hull class.
## Their bonus is local to this unit; it never changes the shared ship database or every hull of that type.
func make_named_vessel(u: Ent.Unit, nm: String) -> void:
	if nm == "" or u.vessel_name != "" or not named_hull_allowed(u.ship):
		return
	u.vessel_name = nm
	u.def = u.def.duplicate(true)
	u.def.hp = float(u.def.get("hp", u.maxhp)) * 1.35
	u.def.sh = float(u.def.get("sh", u.maxsh)) * 1.25
	# Named vessels also project a local allied combat-buff aura, as in the original veteran-hull design.
	u.def.aura = maxf(float(u.def.get("aura", 0.0)), 180.0)
	u.maxhp *= 1.35
	u.hp *= 1.35
	u.maxsh *= 1.25
	u.sh *= 1.25
	for weapon in u.def.get("w", []):
		for stat_key in ["dmg", "dps"]:
			if weapon.has(stat_key): weapon[stat_key] = float(weapon[stat_key]) * 1.2
	u.rank = maxi(u.rank, 3)

## An enemy ship switches sides and joins your private fleet.
func defect(u: Ent.Unit) -> void:
	u.team = "blue"
	u.wing = true
	u.rot = wrapf(u.rot + PI, -PI, PI)
	u.def = def_for("blue", u.ship)
	set_def(u, hull_for("blue", u.ship))
	u.tgt = null
	u.has_goal = false
	fleets.release(u)
	_cache.clear()
	fx.ring(u.pos, u.rad, u.rad * 2.6, DB.TEAMS.blue.e, 0.6, 1.6)
	fx.snd("refit", u.pos)

## Point at an arrival the camera may not see.
func callout(p: Vector2, col: Color) -> void:
	callouts.append({"pos": p, "col": col, "t": 4.0})

func _say(u: Ent.Unit, txt: String) -> void:
	if vis(u.pos):
		fx.text(u.pos - Vector2(0, u.length * 0.5 + 8.0), txt, Color("#ffb060"))

## Capitals break down as they take damage: fires, then a turret or the engines, then the bridge.
func _damage_state(u: Ent.Unit, from: Vector2 = Vector2.INF) -> void:
	var hf: float = u.hp / maxf(1.0, u.maxhp)
	var want := 3 if hf < 0.2 else (2 if hf < 0.4 else (1 if hf < 0.6 else 0))
	while u.dstate < want:
		u.dstate += 1
		if u.dstate == 1:
			_say(u, "FIRES")
		elif u.dstate == 2:
			var ws: Array = []
			for i in u.def.w.size():
				if u.def.w[i].has("tur") and not u.wdis.has(i):
					ws.append(i)
			if ws.size() > 1 and randf() < 0.55:
				var k: int = ws[randi() % ws.size()]
				u.wdis.append(k)
				var tp: Vector2 = tpos(u, int(u.def.w[k].tur))
				fx.boom(tp, "m")
				_say(u, "TURRET DOWN")
			else:
				u.sp_k = 0.55
				fx.spark(u.pos, 10, Color("#ffb060"), 160, 0.5)
				_say(u, "ENGINES HIT")
		elif u.dstate == 3:
			u.stun_t = maxf(u.stun_t, 2.5)
			var bridge_local := Vector2.ZERO
			match u.ship:
				"heimdall": bridge_local = Vector2(0.0, -87.0)
				"tyrant": bridge_local = Vector2(0.0, -74.0)
				"minotaur": bridge_local = Vector2(0.0, -59.0)
				"leviathan": bridge_local = Vector2(0.0, -58.2)
				_: bridge_local = Vector2(0.0, u.d.bounds.top + 8.0)
			var bridge_world: Vector2 = l2w(u, bridge_local.x, bridge_local.y)
			fx.bridge_hit(bridge_world, from)
			fx.kick(3.2)
			_say(u, "BRIDGE HIT")

## A capital's reactor goes up a moment after it dies: it hurts everything close by, any side (chain reactions).
func _reactor_blast(p: Vector2) -> void:
	if over != "":
		return
	fx.ring(p, 10, 130, Color(1.0, 0.78, 0.45), 0.6, 2.2)
	for o in units.duplicate():
		if not o.alive:
			continue
		var d: float = o.pos.distance_to(p)
		if d < 120.0 + o.rad:
			damage(o, 150.0 * clampf(1.0 - d / 160.0, 0.25, 1.0), "kinetic", p, "l")

## Wrecks leave salvage: a scrap crate (credits) and sometimes a tech crate (tech points).
func _drop_loot(u: Ent.Unit) -> void:
	var scrap: int = maxi(10, roundi(DB.COST.get(u.ship, 100) / float(u.def.get("n", 1)) * 0.25))
	loot.append({"pos": u.pos, "vel": u.vel * 0.3 + Vector2(randf_range(-8, 8), randf_range(-8, 8)), "kind": "scrap", "amt": scrap, "t": 0.0})
	var chance: float = {"s": 0.12, "m": 0.35, "l": 1.0}[u.size]
	if randf() < chance:
		loot.append({"pos": u.pos + Vector2(randf_range(-10, 10), randf_range(-10, 10)), "vel": u.vel * 0.3, "kind": "tech", "amt": 2 if u.size == "l" else 1, "t": 0.0})
	if campaign and randf() < {"s": 0.03, "m": 0.1, "l": 0.35}[u.size]:
		var ids: Array = Engineering.MODULES.keys()
		loot.append({"pos": u.pos + Vector2(randf_range(-12, 12), randf_range(-12, 12)), "vel": u.vel * 0.3, "kind": "module", "amt": 0, "mod": ids[randi() % ids.size()], "t": 0.0})

## Vacuum all remaining pickups after the enemy sector is fully cleared.
func vacuum_loot() -> Dictionary:
	var total := {"scrap": 0, "tech": 0, "modules": 0, "blackboxes": 0}
	for item in loot:
		match str(item.get("kind", "")):
			"scrap":
				var scrap_amount := int(item.get("amt", 0))
				salvage += scrap_amount
				total.scrap += scrap_amount
			"tech":
				var tech_amount := int(item.get("amt", 0))
				tech += tech_amount
				total.tech += tech_amount
			"module":
				if Engineering.MODULES.has(item.get("mod", "")):
					found.append(item.mod)
					total.modules += 1
			"blackbox":
				blackboxes += 1
				total.blackboxes += 1
	loot.clear()
	return total

## Your captain and wingmen pick up salvage by flying near it (it drifts toward them when close).
func _update_loot(dt: float) -> void:
	var grabbers: Array = units.filter(func(x): return x.alive and (x.captain or x.wing))
	for l in loot:
		l.t += dt
		l.vel *= pow(0.4, dt)
		for g in grabbers:
			var d: float = g.pos.distance_to(l.pos)
			if d < 90.0:
				l.vel += (g.pos - l.pos).normalized() * 140.0 * dt
			if d < g.rad + 12.0:
				l.t = 999.0
				if l.kind == "scrap":
					salvage += l.amt
					fx.text(l.pos, "+%d salvage" % l.amt, Color("#c9d2dc"))
				elif l.kind == "blackbox":
					blackboxes += 1
					fx.text(l.pos, "+ black box", Color("#ffe27a"))
				elif l.kind == "module":
					found.append(l.mod)
					fx.text(l.pos, "+ " + str(Engineering.MODULES[l.mod].name), Color("#ffe27a"))
				else:
					tech += l.amt
					fx.text(l.pos, "+%d tech" % l.amt, Color("#6dff9e"))
				fx.snd("pop", l.pos)
				l["picked"] = true
				break
		l.pos += l.vel * dt
	loot = loot.filter(func(l): return not l.get("picked", false) and (campaign or l.t < 45.0))
	# Keep normal combat pickups available during the fight. Once every hostile ship and
	# enemy structure is gone, automatically recover whatever remains in the sector.
	if campaign and not loot.is_empty() and structures_left("red") == 0 and not flag.red.alive and enemies_of("blue").is_empty() and not deploy.arrivals.any(func(a): return hostile("blue", a.team)):
		var recovered: Dictionary = vacuum_loot()
		var parts: Array[String] = []
		if recovered.scrap > 0:
			parts.append("%d salvage" % recovered.scrap)
		if recovered.tech > 0:
			parts.append("%d tech" % recovered.tech)
		if recovered.modules > 0:
			parts.append("%d module%s" % [recovered.modules, "" if recovered.modules == 1 else "s"])
		if recovered.blackboxes > 0:
			parts.append("%d black box%s" % [recovered.blackboxes, "" if recovered.blackboxes == 1 else "es"])
		if not parts.is_empty():
			announce.emit("SECTOR CLEAR · AUTO-RECOVERED " + " · ".join(parts), Color("#1fd4c8"))

## Player order: fly here (weapons keep firing at anything in range).
func order_move(p: Vector2) -> void:
	if captain != null and captain.alive:
		cap_focus = null
		cap_goal = Vector2(clampf(p.x, 16.0, DB.W - 16.0), clampf(p.y, 16.0, DB.H - 16.0))

## Player order: attack this enemy (your ship closes to weapon range and focuses it).
func order_attack(e) -> void:
	if captain != null and captain.alive and e != null and e.alive:
		cap_focus = e
		fx.ring(e.pos, 10, 30, Color("#ff5d4d"), 0.4)

## The enemy (ship, structure or flagship) under a world point, if any.
func enemy_at(p: Vector2):
	for u in units:
		if u.alive and u.team == "red" and u.pos.distance_to(p) < maxf(14.0, u.rad + 6.0):
			return u
	for st in stations:
		if st.alive and st.team == "red" and st.pos.distance_to(p) < footprint(st.sid):
			return st
	if flag.red.alive and flag.red.pos.distance_to(p) < 60.0:
		return flag.red
	return null

## Overdrive: faster fire and a shield surge for a few seconds.
func overdrive() -> bool:
	if captain == null or not captain.alive or od_cd > 0.0:
		return false
	captain.od_t = OD_DUR
	captain.sh = minf(captain.maxsh, captain.sh + captain.maxsh * 0.5)
	od_cd = OD_CD
	fx.ring(captain.pos, captain.rad, captain.rad * 2.6, Color("#ffc861"), 0.5, 1.4)
	fx.snd("refit", captain.pos)
	return true

func _update_captain(dt: float) -> void:
	od_cd = maxf(0.0, od_cd - dt)
	# repair drones patch the hull once you're out of fire
	if captain != null and captain.alive and captain.def.get("rep", 0.0) > 0.0 and t - captain.last_hit > 4.0:
		captain.hp = minf(captain.maxhp, captain.hp + captain.maxhp * float(captain.def.rep) * dt)
	# permadeath: losing your ship ends the run
	if captain != null and captain.alive and cap_focus != null:
		if not cap_focus.alive:
			cap_focus = null
		else:
			var d: float = captain.pos.distance_to(cap_focus.pos)
			var want: float = captain.def.rng * 0.8
			if d > captain.def.rng * 0.92:
				cap_goal = cap_focus.pos + (captain.pos - cap_focus.pos).normalized() * want
	if captain == null or captain.alive or over != "":
		return
	over = "red"
	lost_by = "captain"
	toast.emit("Your ship is destroyed. The run is over.")
	fx.at(2.6, func(): game_over.emit("red"))

func flag_down(f: Ent.Flag) -> void:
	f.alive = false
	fx.break_ship(f.key, f.d, f.pos, f.s, f.rot)
	var key: String = f.key
	var d: Dictionary = f.d
	var p = f.pos
	var s = f.s
	var r = f.rot
	fx.at(0.7, func(): fx.break_ship(key, d, p + Vector2(0, -30), s * 0.8, r + 0.3))
	if campaign:
		toast.emit("Enemy flagship destroyed!" if f.team == "red" else "The allied flagship is lost!")
		return
	if f.team == "red":
		toast.emit("Enemy flagship destroyed! Level their remaining structures to win")
	else:
		toast.emit("Flagship lost! Your structures are all that stand")
	_check_elim(f.team)

# ------------------------------------------------------------------ weapons
func aimed_at_hull(u, tg, tol: float) -> bool:
	return absf(wrapa((tg.pos - u.pos).angle() - (u.rot - PI / 2))) <= tol

func fire_battery(e, i: int, tg, dmg: float, laser: String = "", splash := 0.0, sides := [-1.0, 1.0]) -> void:
	fx.snd("battery_charge_laser" if laser != "" else "battery_charge", tpos(e, i))
	fx.charge(e, i, 0.45 if laser != "" else 0.6, func():
		for k in sides.size():
			var side: float = sides[k]
			fx.at(k * (0.1 if sides.size() > 2 else 0.16), func():
				if not e.alive:
					return
				e.ts[i].b = k
				e.ts[i].r = 1.0
				e.ts[i].f = 1.0
				var f = muzzle(e, i, side)
				var to: Vector2 = hit_pt(tg, f) if tg.alive else tg.pos
				var on_hit = func():
					damage(tg, dmg, "laser" if laser != "" else "kinetic", f, "m" if laser != "" else "l", e)
					if laser == "ion" and tg.alive and tg is Ent.Unit:
						tg.stun_t = 2.4
						fx.snd("ion", to)
					if splash > 0:
						for o in enemies_of(e.team):
							if o != tg and o.pos.distance_to(to) < splash:
								damage(o, dmg * 0.45, "kinetic", to, "s", e)
				if laser == "laser":
					fx.plasma(f, to, {"sp": 210.0, "w": 2.4, "col": DB.WC.laser, "on_hit": on_hit})
				elif laser == "ion":
					fx.slug(f, to, {"col": DB.WC.ion, "sp": 240.0, "w": 2.2, "len": 16.0, "on_hit": on_hit})
				else:
					fx.slug(f, to, {"col": DB.WC.kinetic, "sp": 200.0, "w": 2.4, "len": 12.0, "on_hit": on_hit})
				var w = clampf(dmg / 45.0, 0.8, 2.4)
				if laser != "":
					fx.snd("battery_fire_laser", f)
				else:
					fx.snd("battery_fire_huge" if w > 1.9 else ("battery_fire_heavy" if w > 1.15 else "battery_fire"), f)
					if vis(f):
						fx.kick(0.5)))

## Weapon damage with that weapon's upgrade bonuses (hk: vs hull, sk: vs shields).
var _wmod := Vector2.ONE
func damage_w(w: Dictionary, tg, amt: float, type: String, from: Vector2, cal: String = "m", by = null, siege_slot := false) -> void:
	_wmod = Vector2(float(w.get("sk", 1.0)), float(w.get("hk", 1.0)))
	var slot_mult: float = float(w.get("mult", by.def.get("siege", 1.0))) if siege_slot and by is Ent.Unit else 0.0
	var structural_before: float = float(tg.hp) + float(tg.sh) if siege_slot and tg != null and (tg.kind == Ent.STATION or tg.kind == Ent.FLAG) else 0.0
	damage(tg, amt, type, from, cal, by, siege_slot, slot_mult)
	if structural_before > 0.0:
		var applied: float = maxf(0.0, structural_before - float(tg.hp) - float(tg.sh))
		shots_by["siege_cannon_structural_damage"] = float(shots_by.get("siege_cannon_structural_damage", 0.0)) + applied
	_wmod = Vector2.ONE

## Weapons that fire on their own from weapon stations.
const STATION_W := {
	"torpedo": {"t": "photon", "tur": 0, "cd": 9.0, "dmg": 260, "aoe": 42.0, "sz": 1.6, "sp": 85.0, "rng": 380.0},
	"plasmabat": {"t": "megaplasma", "tur": 0, "cd": 7.5, "dmg": 190, "ch": 1.2, "bw": 9.0, "aoe": 24.0, "rng": 300.0},
	"silo": {"t": "nuke", "tur": 0, "cd": 32.0, "dmg": 420, "aoe": 95.0, "rng": 540.0},
	"raytower": {"t": "deathray", "tur": 0, "cd": 12.0, "dps": 70, "dur": 2.2, "ch": 1.6, "bw": 5.0, "rng": 320.0},
}

var shots_by := {}   # weapon type -> rounds fired (tests and balance)
func fire_weapon(u, w: Dictionary, tg) -> float:   # u: a ship, or a weapon station
	shots_by[w.t] = int(shots_by.get(w.t, 0)) + 1
	# multishot: the same weapon fires extra rounds right after the first
	if int(w.get("ms", 0)) > 0 and not w.get("_echo", false):
		var echo: Dictionary = w.duplicate()
		echo["_echo"] = true
		for i in int(w.ms):
			fx.at(0.3 * (i + 1), func():
				if u.alive and tg != null and tg.alive:
					fire_weapon(u, echo, tg))
	var tt: Dictionary = u.d.turrets[w.tur] if w.has("tur") and int(w.tur) < u.d.turrets.size() else {}
	var up: Dictionary = ups[u.team]
	match w.t:
		"gun":
			var tur: int = w.tur
			match tt.type:
				"quad":
					fire_battery(u, tur, tg, w.dmg * 0.6, "", w.get("splash", 12.0), [-1.6, -0.55, 0.55, 1.6])
					return w.cd
				"ion":
					fire_battery(u, tur, tg, w.dmg, "ion", 0.0)
					return w.cd
				"pod":
					u.ts[tur].f = 1.0
					for i in 4:
						fx.at(i * 0.15, func():
							if not u.alive:
								return
							var last = [tg.pos]
							var goal = func():
								if tg.alive:
									last[0] = tg.pos
								return last[0]
							fx.missile(muzzle(u, tur), Vector2(randf_range(-40, 40), randf_range(-40, 40)), goal, {"team": u.team, "sp": 100.0, "turn": 2.4, "hit_r": 9.0,
								"on_hit": func(qp: Vector2):
									fx.boom(qp, "s")
									damage_w(w, tg, 24, "missile", qp, "m", u)}))
					return w.cd
				"battery":
					var wt: String = tt.get("wt", "")
					fire_battery(u, tur, tg, maxf(28.0, w.dmg) if wt == "laser" else w.dmg, wt, 0.0 if wt != "" else w.get("splash", 0.0))
					return maxf(5.0, w.cd) if wt == "laser" else w.cd
			# plain laser turrets: instant pulse beams
			var f = muzzle(u, tur)
			var to = hit_pt(tg, f)
			u.ts[tur].r = 1.0
			u.ts[tur].f = 1.0
			fx.zap(f, to, DB.WC.laser, 1.3)
			fx.at(0.02, func():
				if tg.alive:
					damage_w(w, tg, w.dmg, "laser", f, "m", u)
					fx.flash(to, 3, DB.WC.laser, 0.08))
			fx.snd("laser", f)
			return w.cd
		"cannon":
			var tur: int = w.tur
			var capd: bool = u.ship == "lancer" and up.has("lancer_cap")
			u.shots += 1
			var sabot: bool = (capd and u.shots % 3 == 0) or w.get("pierce", false)
			fx.snd("battery_charge", tpos(u, tur))
			fx.charge(u, tur, w.ch, func():
				if not tg.alive:
					return
				var f = muzzle(u, tur)
				var to = hit_pt(tg, f)
				if sabot:
					fx.rail_shot(f, to, {"w": 3.4, "kick": 0.8, "over": 260.0})
					var a = (to - f).angle()
					var dir = Vector2(cos(a), sin(a))
					for e in enemies_of(u.team):
						var vv: Vector2 = e.pos - f
						var al = vv.dot(dir)
						var pp = absf(vv.cross(dir))
						if al > 0 and al < 480 and pp < 14:
							damage_w(w, e, w.dmg, "ap", f, "l", u)
				else:
					fx.slug(f, to, {"col": DB.WC.kinetic, "sp": 240.0, "w": 2.8, "len": 14.0, "mr": 6.0, "on_hit": func(): damage_w(w, tg, w.dmg, "ap", f, "l", u)})
					fx.snd("battery_fire_heavy", f)
					if vis(f):
						fx.kick(0.3))
			return w.cd * 0.6 if capd else w.cd
		"flak":
			var tur: int = w.tur
			u.ts[tur].r = 1.0
			fx.flak(muzzle(u, tur), tg.pos, func(p: Vector2):
				for e in enemies_of(u.team):
					if e.pos.distance_to(p) < 24:
						damage_w(w, e, w.dmg * 3.0 if e.ship == "wasp" else w.dmg, "flak", p, "", u)
				for d in drones:
					if d.team != u.team and d.pos.distance_to(p) < 24:
						d.alive = false)
			return w.cd
		"missiles":
			var cl: bool = u.ship == "hornet" and up.has("hornet_cluster")
			var pts: Array = u.d.salvo[0].pts.duplicate()
			if cl:
				pts += [[12, -6.5], [-12, -6.5], [12, -1], [-12, -1]]
			var n: int = w.n + (2 if cl else 0)
			for i in n:
				fx.at(i * 0.22, func():
					if not u.alive:
						return
					var p: Array = pts[i % pts.size()]
					var f = l2w(u, p[0], p[1])
					var dir = signf(p[0])
					var last = [tg.pos]
					var goal = func():
						if tg.alive:
							last[0] = tg.pos
						return last[0]
					var vel = Vector2(dir * randf_range(35, 55) * cos(u.rot), dir * randf_range(35, 55) * sin(u.rot)) if dir != 0 else Vector2(sin(u.rot) * 60 + randf_range(-30, 30), -cos(u.rot) * 60 + randf_range(-30, 30))
					fx.missile(f, vel, goal, {"team": u.team, "sp": 90.0, "turn": 2.0, "hit_r": 55.0 if cl else 9.0, "on_hit": func(qp: Vector2):
						if not cl:
							fx.boom(qp, "s")
							damage_w(w, tg, w.dmg, "missile", qp, "m", u)
							return
						fx.flash(qp, 5, DB.WC.missile, 0.15)
						fx.snd("pop", qp)
						var gq: Vector2 = goal.call()
						for j in 3:
							var a = (gq - qp).angle() + (j - 1) * 0.7
							fx.missile(qp, Vector2(cos(a), sin(a)) * 80.0, goal, {"team": u.team, "sp": 120.0, "turn": 3.5, "hit_r": 8.0, "on_hit": func(z: Vector2):
								fx.boom(z, "s")
								damage_w(w, tg, w.dmg * 0.5, "missile", z, "", u)})}))
			return w.cd
		"beam":
			var tur: int = w.tur
			var ref: bool = up.has("prism_refract")
			fx.charge(u, tur, w.ch, func():
				if not tg.alive:
					return
				var f = func(): return muzzle(u, tur)
				var tick = [0]
				fx.beam(f, func(): return hit_pt(tg, f.call()) if tg.alive else f.call(), w.dur, {"col": DB.WC.beam, "on_tick": func():
					if u.alive and tg.alive:
						tick[0] += 1
						damage_w(w, tg, w.dps * 0.06, "beam", f.call(), "" if tick[0] % 4 else "s", u)})
				if ref:
					var t2 = null
					var bd = 1e9
					for e in enemies_of(u.team):
						var dd = e.pos.distance_to(u.pos)
						if e != tg and dd < u.def.rng + 30 and dd < bd:
							bd = dd
							t2 = e
					if t2 != null:
						var src = func(): return l2w(u, -16.2 if (t2.pos.x < u.pos.x) == (u.team == "blue") else 16.2, 2.6)
						fx.beam(src, func(): return hit_pt(t2, src.call()) if t2.alive else src.call(), w.dur * 0.85, {"col": DB.WC.beam, "w": 1.8, "on_tick": func():
							if u.alive and t2.alive:
								damage_w(w, t2, w.dps * 0.5 * 0.06, "beam", src.call(), "", u)}))
			return w.cd
		"orb":
			return 1.0
		"drill":  # breaching drill: grinds a structure at point-blank range
			if u.pos.distance_to(tg.pos) > u.rad + tg.rad + 14.0:
				return 0.2
			var hp2: Vector2 = hit_pt(tg, u.pos)
			damage_w(w, tg, w.dps * w.cd, "kinetic", u.pos, "" if randf() < 0.6 else "m", u)
			if vis(hp2):
				fx.spark(hp2, 4, Color("#ffd28a"), 120, 0.3)
				fx.flash(hp2, 5, Color("#ffb04a"), 0.12)
				if randf() < 0.25:
					fx.snd("clunk", hp2)
			return w.cd
		"megaplasma":  # charges, then hurls one huge plasma bolt
			var tur: int = w.tur
			fx.snd("battery_charge", tpos(u, tur))
			fx.charge(u, tur, w.ch, func():
				if not tg.alive:
					return
				var f = muzzle(u, tur)
				var to = hit_pt(tg, f)
				var bw: float = float(w.get("bw", 7.0))
				fx.slug(f, to, {"col": DB.WC.plasma, "sp": 130.0 - bw * 2.0, "w": bw, "len": 12.0 + bw, "mr": bw * 1.4, "on_hit": func():
					damage_w(w, tg, w.dmg, "plasma", f, "l", u)
					fx.boom(to, "l")
					fx.flash(to, 10.0 + bw * 1.6, DB.WC.plasma, 0.3)
					var pa: float = float(w.get("aoe", 0.0))
					if pa > 0.0:
						fx.ring(to, 6.0, pa, DB.WC.plasma, 0.35, 2.0)
						if u.def.get("siege", 0):
							# Siege plasma is a building breaker, never an anti-ship splash weapon.
							for building in stations:
								if building.team != u.team and building.alive and building != tg and building.pos.distance_to(to) < pa + building.rad:
									damage_w(w, building, w.dmg * 0.4, "plasma", to, "m", u)
							var enemy_flag: Ent.Flag = flag[other(u.team)]
							if enemy_flag.alive and enemy_flag != tg and enemy_flag.pos.distance_to(to) < pa + enemy_flag.rad:
								damage_w(w, enemy_flag, w.dmg * 0.4, "plasma", to, "m", u)
						else:
							for e in enemies_of(u.team):
								if e != tg and e.pos.distance_to(to) < pa + e.rad:
									damage_w(w, e, w.dmg * 0.4, "plasma", to, "m", u)})
				fx.snd("plasma", f))
			return w.cd
		"leech":  # pirate clamp: drains the target's shields and patches the Gnat
			if tg == null or not (tg is Ent.Unit) or u.pos.distance_to(tg.pos) > 90.0 + tg.rad:
				return 0.5
			for i in int(float(w.dur) / 0.25):
				fx.at(i * 0.25, func():
					if not u.alive or not tg.alive:
						return
					var take: float = minf(tg.sh, float(w.dps) * 0.25)
					tg.sh -= take
					u.sh = minf(u.maxsh, u.sh + take)
					u.hp = minf(u.maxhp, u.hp + take * 0.5)
					if vis(u.pos):
						fx.zap(tg.pos, u.pos, DB.WC.shield, 1.0))
			return w.cd
		"harpoon":  # tethers a ship and slows it while the pack piles on
			if tg == null or not (tg is Ent.Unit) or tg.size == "l" or u.pos.distance_to(tg.pos) > u.def.rng:
				return 1.0
			tg.slow_t = maxf(tg.slow_t, float(w.dur))
			var hd: Vector2 = l2w(u, 0, -30)
			fx.beam(func(): return l2w(u, 0, -30) if u.alive else hd, func(): return tg.pos, float(w.dur), {"col": DB.WC.kinetic, "w": 1.2, "kind": "rail"})
			fx.snd("clunk", hd)
			return w.cd
		"flamer":  # short plasma cone: burns the target and anything right next to it
			if tg == null or u.pos.distance_to(tg.pos) > u.def.rng + 10.0:
				return 0.4
			var f0: Vector2 = l2w(u, 0, -34)
			if vis(u.pos):
				for k in 3:
					fx.plasma(f0, tg.pos + Vector2(randf_range(-14, 14), randf_range(-14, 14)), {"col": DB.WC.plasma, "w": 2.2, "sp": 260.0})
			for e in foes(u.team):
				if e.pos.distance_to(tg.pos) < 26.0 + e.rad:
					damage_w(w, e, float(w.dmg), "plasma", f0, "s", u)
					e.fire_t = 3.0
			if tg is Ent.Station or tg is Ent.Flag:
				damage_w(w, tg, float(w.dmg), "plasma", f0, "s", u)
			return w.cd
		"lash":  # Old One tentacle: a heavy close-range strike, double against structures
			if tg == null or u.pos.distance_to(tg.pos) > u.def.rng + 30.0:
				return 0.5
			var mult: float = 2.0 if (tg is Ent.Station or tg is Ent.Flag) else 1.0
			fx.zap(u.pos, tg.pos, Color("#c060ff"), 3.4)
			fx.zap(u.pos + Vector2(randf_range(-20, 20), 10), tg.pos, Color("#e6b3ff"), 1.4)
			damage_w(w, tg, float(w.dmg) * mult, "beam", u.pos, "l", u)
			fx.snd("hit_l", tg.pos)
			return w.cd
		"corrupt":  # corruption pulse: shields gone and damage to everything nearby, structures worst
			var hit: Array = foes(u.team).filter(func(e): return e.pos.distance_to(u.pos) < float(w.rad))
			var sts: Array = stations.filter(func(s): return s.alive and hostile(u.team, s.team) and s.pos.distance_to(u.pos) < float(w.rad))
			if hit.is_empty() and sts.is_empty():
				return 1.0
			fx.ring(u.pos, 30.0, float(w.rad), Color("#b040ff"), 0.9, 3.0)
			fx.snd("wave_fire", u.pos)
			for e in hit:
				e.sh = 0.0
				damage_w(w, e, float(w.dmg), "wave", u.pos, "m", u)
			for s in sts:
				damage_w(w, s, float(w.dmg) * 2.0, "wave", u.pos, "m", u)
			return w.cd
		"magnet":  # the Maw's core: a pulse that strips every shield around it
			var near: Array = foes(u.team).filter(func(e): return e.pos.distance_to(u.pos) < float(w.rad))
			if near.is_empty():
				return 1.0
			fx.ring(u.pos, 20.0, float(w.rad), DB.WC.wave, 0.8, 3.0)
			fx.snd("wave", u.pos)
			for e in near:
				e.sh = 0.0
				e.last_hit = t
				fx.flash(e.pos, 8, DB.WC.wave, 0.2)
			return w.cd
		"lasbeam":  # laser cannon: a continuous cyan beam held on the target for a moment
			var tur: int = w.tur
			fx.charge(u, tur, w.get("ch", 0.3), func():
				if not tg.alive:
					return
				var f = func(): return muzzle(u, tur)
				var tick = [0]
				fx.beam(f, func(): return hit_pt(tg, f.call()) if tg.alive else f.call(), w.dur, {"col": DB.WC.laser, "w": 2.0, "on_tick": func():
					if u.alive and tg.alive:
						tick[0] += 1
						damage_w(w, tg, w.dps * 0.06, "laser", f.call(), "" if tick[0] % 4 else "s", u)})
				fx.snd("laser", f.call()))
			return w.cd
		"nuke":  # warhead missile: slow and shootable by point defense; the blast wrecks everything nearby
			var nf: Vector2 = l2w(u, w.at[0], w.at[1]) if w.has("at") else muzzle(u, int(w.get("tur", 0)))
			var nlast = [tg.pos]
			var ngoal = func():
				if tg.alive:
					nlast[0] = tg.pos
				return nlast[0]
			fx.snd("launch_ship", nf)
			fx.missile(nf, Vector2(sin(u.rot), -cos(u.rot)) * 30.0, ngoal, {"team": u.team, "sp": 70.0, "turn": 1.2, "hit_r": 14.0, "life": 14.0, "sz": 2.2,
				"on_hit": func(qp: Vector2):
					var rr: float = float(w.get("aoe", 90.0))
					fx.boom(qp, "l")
					fx.flash(qp, rr * 0.8, Color("#ffd9a0"), 0.6)
					fx.ring(qp, 10.0, rr, Color("#ffb04a"), 0.8, 3.0)
					fx.ring(qp, 4.0, rr * 0.6, Color("#fff2d0"), 0.5, 2.0)
					fx.kick(4.0)
					fx.snd("warp_boom", qp)
					for e in enemies_of(u.team):
						var dd: float = e.pos.distance_to(qp)
						if dd < rr + e.rad:
							damage_w(w, e, w.dmg * (1.0 - 0.6 * clampf(dd / rr, 0.0, 1.0)), "missile", qp, "l", u)
					for s2 in stations:
						if s2.alive and hostile(u.team, s2.team) and s2.pos.distance_to(qp) < rr + 20.0:
							damage_w(w, s2, w.dmg * 0.7, "missile", qp, "l", u)})
			return w.cd
		"deathray":  # charged magenta death ray: a thick beam held on the target, burning shields and hull
			var tur: int = w.tur
			fx.snd("hammer_charge", tpos(u, tur))
			fx.charge(u, tur, w.get("ch", 1.5), func():
				if not tg.alive:
					return
				var f = func(): return muzzle(u, tur)
				var tick = [0]
				fx.beam(f, func(): return hit_pt(tg, f.call()) if tg.alive else f.call(), w.dur, {"col": DB.WC.beam, "w": float(w.get("bw", 5.0)), "on_tick": func():
					if u.alive and tg.alive:
						tick[0] += 1
						damage_w(w, tg, w.dps * 0.06, "beam", f.call(), "" if tick[0] % 3 else "m", u)})
				fx.kick(1.5)
				fx.snd("beam_long", f.call()))
			return w.cd
		"photon":  # homing energy torpedo from a hull tube; point defense can shoot it down
			var f = l2w(u, w.at[0], w.at[1]) if w.has("at") else muzzle(u, int(w.get("tur", 0)))
			var pz: float = float(w.get("sz", 1.0))
			var paoe: float = float(w.get("aoe", 26.0))
			var last = [tg.pos]
			var goal = func():
				if tg.alive:
					last[0] = tg.pos
				return last[0]
			fx.missile(f, Vector2(sin(u.rot), -cos(u.rot)) * 40.0, goal, {"team": u.team, "sp": float(w.get("sp", 95.0)), "turn": 1.4, "hit_r": 10.0 * pz, "life": 9.0, "photon": true, "tough": true, "col": DB.WC.photon, "sz": pz,
				"on_hit": func(qp: Vector2):
					fx.boom(qp, "l" if pz > 1.2 else "m")
					fx.flash(qp, 12.0 * pz, DB.WC.photon, 0.3)
					if pz > 1.2:
						fx.ring(qp, 6.0, paoe, DB.WC.photon, 0.4, 2.0)
						fx.kick(1.2 * pz)
					damage_w(w, tg, w.dmg, "plasma", qp, "l", u)
					for e in enemies_of(u.team):
						if e != tg and e.pos.distance_to(qp) < paoe + e.rad * 0.5:
							damage_w(w, e, w.dmg * 0.35, "plasma", qp, "m", u)})
			fx.snd("plasma", f)
			return w.cd
		"bombers":  # a wing of bombers that hunt big ships
			var bpts: Array = u.d.salvo[0].pts
			for i in int(w.n):
				fx.at(i * 0.3, func():
					if not u.alive:
						return
					var p: Array = bpts[i % bpts.size()]
					var f2 = l2w(u, p[0], p[1])
					fx.flash(f2, 4, DB.TEAMS[u.team].e, 0.25)
					var d = Ent.Drone.new()
					d.team = u.team
					d.owner = u
					d.pos = f2
					d.vel = Vector2(cos(u.rot), sin(u.rot)) * signf(p[0]) * 40.0
					d.bomber = true
					d.dmg = w.dmg
					drones.append(d))
			fx.snd("launch_ship", u.pos)
			return w.cd
		"torp":
			if not aimed_at_hull(u, tg, 0.35):
				return 0.3
			if u.cl > 0.5:
				fx.snd("decloak", u.pos)
			u.dec_t = 3.6
			fx.at(0.55, func():
				for k in 2:
					var sd = [-1, 1][k]
					fx.at(k * 0.28, func():
						if not u.alive or not tg.alive:
							return
						var f = l2w(u, sd * 2, -18)
						var to = hit_pt(tg, f)
						fx.slug(f, to, {"col": DB.WC.plasma, "sp": 150.0, "w": 3.2, "len": 10.0, "mr": 6.0, "on_hit": func():
							damage_w(w, tg, w.dmg, "plasma", f, "l", u)
							fx.flash(to, 10, DB.WC.plasma, 0.25)})
						fx.snd("plasma", f)))
			return w.cd
		"hammer":
			u.aim_tgt = tg
			if not aimed_at_hull(u, tg, 0.2):
				return 0.5
			var nose = func(): return l2w(u, 0, -64)
			fx.charges.append({"get_pos": nose, "life": w.ch, "max": w.ch, "col": DB.WC.hammer, "r": 12.0, "grow": true})
			fx.snd("hammer_charge", u.pos)
			fx.at(w.ch, func():
				u.aim_tgt = null
				if not u.alive:
					return
				var f: Vector2 = nose.call()
				var t2 = tg if tg.alive else nearest(u, foes(u.team), u.def.rng)
				if t2 == null:
					return
				var to = hit_pt(t2, f)
				fx.hammer_shot(f, to, func():
					damage_w(w, t2, w.dmg, "ap", f, "l", u)
					fx.boom(to, "m")
					fx.ring(to, 6, 50, Color(1, 0.75, 0.43), 0.6, 2)
					fx.kick(3))
				fx.snd("hammer_fire", f)
				fx.kick(2.5))
			return w.cd
		"positron":
			u.aim_tgt = tg
			if not aimed_at_hull(u, tg, 0.16):
				return 0.5
			var nose = func(): return l2w(u, 0, -88)
			var charge_time: float = float(w.get("ch", 2.6))
			var dur: float = float(w.get("dur", 2.4))
			var ln: float = float(w.get("length", 440.0))
			var beam_width: float = float(w.get("bw", 18.0))
			var hit_width: float = float(w.get("hitw", 12.0))
			fx.charges.append({
				"get_pos": nose,
				"dir_get": func(): return Vector2(sin(u.rot), -cos(u.rot)) if u.alive else Vector2.UP,
				"life": charge_time, "max": charge_time, "col": Color("#a9cfff"),
				"alive": func(): return u.alive and tg != null and tg.alive,
				"r": 12.0, "grow": true, "style": "positron"
			})
			fx.snd("wave_charge", u.pos)
			# A second, heavier reactor harmonic near full charge sells the energy build-up.
			fx.at(charge_time * 0.68, func():
				if u.alive and tg != null and tg.alive:
					fx.snd("hammer_charge", nose.call(), 1.0))
			fx.at(charge_time, func():
				if not u.alive or tg == null or not tg.alive:
					u.aim_tgt = null
					return
				fx.kick(4.0)
				var n := [0]
				var previous_angle := [u.rot - PI / 2.0]
				var impact_last: Dictionary = {}
				var positron_beam_alive := func(): return u.alive
				var positron_tick := func(f: Vector2, a: float):
					if not u.alive:
						return
					n[0] += 1
					if tg.alive:
						u.aim_tgt = tg
					# Sweep sampling spans the full angle travelled since the previous
					# fixed 60ms damage tick, preventing fast-turn/frame-rate gaps.
					var angle_delta: float = wrapf(a - float(previous_angle[0]), -PI, PI)
					var angle_steps: int = clampi(int(ceil(absf(angle_delta) / 0.035)), 1, 6)
					# Work on a private list: enemies_of() returns the per-tick cached array.
					# Appending structures to it would duplicate them on every beam tick.
					var targets: Array = enemies_of(u.team).duplicate()
					for s in stations:
						if hostile(u.team, s.team) and s.alive:
							targets.append(s)
					var enemy_flag = flag[other(u.team)]
					if enemy_flag.alive:
						targets.append(enemy_flag)
					for e in targets:
						if not e.alive:
							continue
						var vv: Vector2 = e.pos - f
						var radius: float = float(e.rad)
						var max_reach: float = ln + radius + hit_width
						if vv.length_squared() > max_reach * max_reach:
							continue
						var beam_hit := false
						for sample_index in range(angle_steps + 1):
							var sample_angle: float = float(previous_angle[0]) + angle_delta * float(sample_index) / float(angle_steps)
							var sample_dir := Vector2(cos(sample_angle), sin(sample_angle))
							var along: float = vv.dot(sample_dir)
							var across: float = absf(vv.cross(sample_dir))
							if along > -radius and along < ln + radius and across < radius + hit_width:
								beam_hit = true
								break
						if not beam_hit:
							continue
						var structure_mult: float = 0.6 if e.kind == Ent.FLAG or e.kind == Ent.STATION else 1.0
						damage_w(w, e, float(w.dmg) * 0.06 / dur * structure_mult, str(w.get("dtype", "wave")), f, "m" if n[0] % 5 == 0 else "", u)
						# Impact flashes are throttled per target; damage remains continuous.
						var impact_key: int = e.get_instance_id()
						var last_impact: float = float(impact_last.get(impact_key, -999.0))
						if fx.t - last_impact >= 0.18:
							impact_last[impact_key] = fx.t
							fx.positron_impact(e.pos, f)
					previous_angle[0] = a
				fx.lance(
					func(): return nose.call() if u.alive else u.pos,
					func(): return u.rot - PI / 2.0,
					ln, dur,
					{
						"style": "positron", "w": beam_width, "col": Color("#a9cfff"),
						"alive": positron_beam_alive,
						"on_tick": positron_tick
					}
				)
				fx.at(dur, func(): u.aim_tgt = null)
			)
			return w.cd
		"driver", "storm":
			u.aim_tgt = tg
			if not aimed_at_hull(u, tg, 0.18):
				return 0.5
			var is_driver: bool = w.t == "driver"
			var nose = func(): return l2w(u, 0, -80 if is_driver else -90)
			fx.charges.append({"get_pos": nose, "life": w.ch, "max": w.ch, "col": DB.WC.spinal if is_driver else DB.WC.ion, "r": 13.0, "grow": true})
			fx.snd("hammer_charge" if is_driver else "wave_charge", u.pos)
			fx.at(w.ch, func():
				u.aim_tgt = null
				if not u.alive:
					return
				var f: Vector2 = nose.call()
				var a = u.rot - PI / 2
				if is_driver:
					var hit = {}
					fx.driver(f, a, func(p: Dictionary, _dt: float):
						for e in enemies_of(u.team):
							if not hit.has(e) and e.pos.distance_to(p.p) < e.rad + 8:
								hit[e] = true
								damage_w(w, e, w.dmg, "ap", p.p - p.v * 0.05, "l", u))
				else:
					fx.storm(f, a, func(p: Dictionary, dt2: float):
						p.zap -= dt2
						if p.zap > 0:
							return
						p.zap = 0.28
						var near = enemies_of(u.team).filter(func(e): return e.pos.distance_to(p.p) < 90).slice(0, 3)
						for e in near:
							fx.lightning([p.p, e.pos], DB.WC.ion, 0.25)
							damage_w(w, e, w.dmg, "laser", p.p, "m", u)
							if e.alive:
								e.stun_t = maxf(e.stun_t, 1.6)
						for d in drones:
							if d.team != u.team and d.pos.distance_to(p.p) < 60:
								d.alive = false
						if near.size() > 0:
							fx.snd("ion", p.p),
						func(p: Dictionary):
							fx.nova(p.p, 90, Color8(110, 150, 255), 0.6, func(nv: Dictionary):
								for e in enemies_of(u.team):
									if not nv.hit.has(e) and e.pos.distance_to(nv.p) < nv.r + e.rad * 0.5:
										nv.hit[e] = true
										damage_w(w, e, 90, "laser", nv.p, "m", u)
										if e.alive:
											e.stun_t = 3.0)))
			return w.cd
		"nova":
			if tg.pos.distance_to(u.pos) > 180:
				return 1.0
			fx.charges.append({"get_pos": func(): return u.pos, "life": w.ch, "max": w.ch, "col": DB.WC.shield, "r": 16.0, "grow": true})
			fx.snd("wave_charge", u.pos)
			fx.at(w.ch, func():
				if not u.alive:
					return
				fx.nova(u.pos, 190, DB.WC.shield, 1.2, func(nv: Dictionary):
					for e in units:
						if not e.alive or nv.hit.has(e):
							continue
						if e.pos.distance_to(nv.p) < nv.r + e.rad * 0.5:
							nv.hit[e] = true
							if e.team != u.team:
								damage_w(w, e, w.dmg, "beam", nv.p, "m", u)
							elif e != u:
								e.sh = minf(e.maxsh, e.sh + 150.0)))
			return w.cd
		"pulse":
			if not aimed_at_hull(u, tg, 0.3):
				return 0.3
			for k in int(w.n):
				fx.at(k * 0.14, func():
					if not u.alive or not tg.alive:
						return
					var f = l2w(u, 2.5 if k % 2 else -2.5, -5)
					fx.bolt(f, hit_pt(tg, f), {"col": DB.WC.pulse, "sp": 280.0, "len": 8.0, "w": 1.6, "on_hit": func(): damage_w(w, tg, w.dmg, "laser", f, "s", u)})
					fx.snd("pew", f))
			return w.cd
		"chain":
			var hit: Array = [tg]
			var cur = tg
			for j in range(1, int(w.jumps)):
				var nx = null
				var bd = 90.0
				for e in enemies_of(u.team):
					if not hit.has(e) and e.pos.distance_to(cur.pos) < bd:
						bd = e.pos.distance_to(cur.pos)
						nx = e
				if nx == null:
					break
				hit.append(nx)
				cur = nx
			var src = func(): return l2w(u, 0, -25)
			fx.charges.append({"get_pos": src, "life": 0.3, "max": 0.3, "col": DB.WC.ion, "r": 5.0})
			fx.at(0.3, func():
				if not u.alive:
					return
				var chain: Array = [src.call()]
				for e in hit:
					if e.alive:
						chain.append(e.pos)
				fx.lightning(chain, DB.WC.ion, 0.35)
				for j in hit.size():
					var e = hit[j]
					if e.alive:
						damage_w(w, e, w.dmg * (0.7 if j else 1.0), "laser", hit[j - 1].pos if j else src.call(), "m", u)
				for d in drones:
					if d.team != u.team and d.alive:
						for p in chain:
							if d.pos.distance_to(p) < 45:
								d.alive = false
								fx.flash(d.pos, 4, DB.WC.ion, 0.2)
								break
				fx.snd("ion", u.pos))
			return w.cd
		"mines":
			var fw = fwd_of(u.team)
			for i in int(w.n):
				fx.at(i * 0.3, func():
					if not u.alive:
						return
					var f = l2w(u, 0, 8)
					var to = Vector2(clampf(u.pos.x + randf_range(-60, 60), 20, DB.W - 20), u.pos.y + fw * randf_range(80, 140))
					fx.bolt(f, to, {"col": Color("#ff7050"), "sp": 120.0, "ball": true, "mr": 4.0, "on_hit": func():
						var mn = Ent.Mine.new()
						mn.team = u.team
						mn.owner = u
						mn.pos = to
						mn.dmg = w.dmg
						mn.ph = randf_range(0, 6)
						mines.append(mn)
						var mine_list = mines.filter(func(x): return x.owner == u)
						if mine_list.size() > 9:
							mines.erase(mine_list[0])})
					fx.snd("clunk", f))
			return w.cd
		"arty":
			var tur: int = w.tur
			if tg.pos.distance_to(u.pos) < u.def.get("minr", 0):
				return 1.0
			fx.charge(u, tur, w.ch, func():
				if not tg.alive:
					return
				var f = muzzle(u, tur)
				var lead: Vector2 = tg.pos + tg.vel * 1.2 + Vector2(randf_range(-10, 10), randf_range(-10, 10))
				fx.shell(f, lead, func(p: Vector2):
					fx.boom(p, "m")
					for e in enemies_of(u.team):
						var dd = e.pos.distance_to(p)
						if dd < 34 + e.rad * 0.5:
							damage_w(w, e, w.dmg if dd < 14 + e.rad * 0.5 else w.dmg * 0.55, "kinetic", p, "l", u)
					for st in stations.duplicate():
						if st.team != u.team and st.pos.distance_to(p) < 40:
							damage_w(w, st, w.dmg * (1.0 if st == tg else 0.6), "kinetic", p, "m", u)
					if tg.kind == Ent.FLAG and tg.alive and tg.pos.distance_to(p) < 60:
						damage_w(w, tg, w.dmg, "kinetic", p, "l", u))
				fx.snd("battery_fire_huge", f))
			return w.cd
		"broadside":
			var n = 0
			var turs: Array = w.turs
			for j in turs.size():
				var ti: int = turs[j]
				var p = tpos(u, ti)
				var ang = absf(wrapa((tg.pos - p).angle() - u.angs[ti]))
				if ang < 0.4 and not u.ts[ti].busy:
					n += 1
					fx.at(j * 0.09, func():
						if not u.alive or not tg.alive:
							return
						u.ts[ti].f = 1.0
						u.ts[ti].r = 1.0
						fx.stream(func(): return muzzle(u, ti, 1.0 if j % 2 else -1.0), func(): return hit_pt(tg, tpos(u, ti)) if tg.alive else tg.pos, 5, DB.WC.tracer, func(_p: Vector2):
							if tg.alive:
								damage_w(w, tg, w.dmg / 5.0 * 1.2, "kinetic", tpos(u, ti), "s", u))
						fx.snd("pd", tpos(u, ti), 6.0))
			return w.cd if n > 0 else 0.5
		"helix", "tempest":
			var P: Dictionary = {"helix": {"y": -80, "c1": Color8(255, 196, 110), "c2": Color8(255, 240, 205), "w": 12.0, "sp": 175.0, "col": DB.WC.spinal, "life": 2.6},
				"tempest": {"y": -86, "c1": Color8(100, 140, 255), "c2": Color8(210, 225, 255), "w": 17.0, "sp": 140.0, "col": DB.WC.ion, "life": 3.0}}[w.t]
			u.aim_tgt = tg
			if not aimed_at_hull(u, tg, 0.16):
				return 0.5
			var nose = func(): return l2w(u, 0, P.y)
			fx.charges.append({"get_pos": nose, "life": w.ch, "max": w.ch, "col": P.col, "r": P.w * 0.9, "grow": true})
			fx.snd("wave_charge", u.pos)
			fx.at(w.ch, func():
				u.aim_tgt = null
				if not u.alive:
					return
				var hit = {}
				fx.wave(nose.call(), u.rot - PI / 2, {"sp": P.sp, "life": P.life, "w": P.w, "c1": P.c1, "c2": P.c2, "trail": 26, "kick": 2.5, "on_tick": func(wv: Dictionary):
					for e in enemies_of(u.team):
						if not hit.has(e) and e.pos.distance_to(wv.p) < e.rad + P.w:
							hit[e] = true
							damage_w(w, e, w.dmg, "laser" if w.t == "tempest" else "wave", wv.p - wv.v * 0.05, "l", u)
							if w.t == "tempest" and e.alive:
								e.stun_t = 3.0}))
			return w.cd
		"drones":
			var pts: Array = u.d.salvo[0].pts
			var n: int = w.n + (2 if up.has("hive_hangar") else 0)
			var extra = [[21, 31], [-21, 31]]
			for i in n:
				fx.at(i * 0.25, func():
					if not u.alive:
						return
					var p: Array = pts[i] if i < pts.size() else (extra[i - pts.size()] if i - pts.size() < extra.size() else pts[i % pts.size()])
					var f = l2w(u, p[0], p[1])
					fx.flash(f, 4, DB.WC.shield, 0.25)
					var d = Ent.Drone.new()
					d.team = u.team
					d.owner = u
					d.pos = f
					d.vel = Vector2(cos(u.rot), sin(u.rot)) * signf(p[0]) * 45.0
					d.oa = randf_range(0, 6)
					d.cd = randf_range(0.3, 0.6)
					drones.append(d)
					fx.snd("clunk", f))
			return w.cd
		"hangar":
			if drones.filter(func(d): return d.owner == u).size() >= 8:
				return 4.0
			for i in 4:
				fx.at(i * 0.25, func():
					if not u.alive:
						return
					var p = l2w(u, 6 if i % 2 else -6, -1)
					fx.flash(p, 4, DB.WC.shield, 0.25)
					var d = Ent.Drone.new()
					d.team = u.team
					d.owner = u
					d.pos = p
					d.vel = Vector2(40 if i % 2 else -40, 0)
					d.oa = randf_range(0, 6)
					d.cd = randf_range(0.3, 0.6)
					drones.append(d)
					fx.snd("clunk", p))
			return w.cd
	return w.get("cd", 2.0)

func pd_update(e, dt: float) -> void:
	var tl: Array = e.d.get("turrets", [])
	for i in tl.size():
		if tl[i].type != "pd":
			continue
		var p = tpos(e, i)
		var best = null
		var bd = 130.0
		for m in fx.missiles:
			if m.team == e.team or m.dead or m.photon:  # photon torpedoes are energy: point defense can't stop them
				continue
			var d: float = m.p.distance_to(p)
			if d < bd:
				bd = d
				best = m
		for dr in drones:
			if dr.team == e.team or not dr.alive:
				continue
			var d: float = dr.pos.distance_to(p)
			if d < bd:
				bd = d
				best = dr
		if best == null:
			# nothing to intercept: point defense chips at enemy ships that come close
			var bu: float = 110.0
			for o in foes(e.team):
				var d2: float = o.pos.distance_to(p)
				if d2 < bu + o.rad * 0.5:
					bu = d2
					best = o
		e.pd_t[i] = best
		e.pdcd[i] -= dt
		if best == null or e.pdcd[i] > 0:
			continue
		var bp: Vector2 = best.p if best is Dictionary else best.pos
		var bv: Vector2 = best.v if best is Dictionary else best.vel
		if absf(wrapa((bp - p).angle() - e.angs[i])) < 0.3:
			e.pdcd[i] = 0.12
			var tgt = best
			if tgt is Ent.Unit:
				e.pdcd[i] = 0.22
				fx.bolt(muzzle(e, i), bp + bv * 0.2, {"col": DB.WC.pd, "sp": 420.0, "len": 4.0, "w": 1.0, "muzzle": false, "on_hit": func():
					if tgt.alive:
						damage(tgt, 4.0, "flak", tgt.pos, "s", e if e is Ent.Unit else null)})
				fx.snd("pd", p)
				continue
			fx.bolt(muzzle(e, i), bp + bv * 0.25, {"col": DB.WC.pd, "sp": 420.0, "len": 4.0, "w": 1.0, "muzzle": false, "on_hit": func():
				# photon torpedoes and bombers are armored: point defense needs many more hits
				var tough: bool = tgt.get("tough", false) if tgt is Dictionary else tgt.bomber
				if randf() < (0.025 if tough else 0.28):
					if tgt is Dictionary:
						tgt.dead = true
					else:
						tgt.alive = false
					var tp: Vector2 = tgt.p if tgt is Dictionary else tgt.pos
					fx.flash(tp, 5, Color("#ffd27a"), 0.16)
					fx.spark(tp, 4, DB.WC.pd, 90, 0.35)
					fx.snd("pop", tp)})
			fx.snd("pd", p)

func aim_turrets(e, tg, dt: float) -> void:
	var tl: Array = e.d.get("turrets", [])
	for i in tl.size():
		var tt: Dictionary = tl[i]
		if tt.type == "dish":
			e.angs[i] += dt * 1.3
			continue
		var p = tpos(e, i)
		var aim = null
		if tg != null:
			aim = tg.pos
		if tt.type == "pd" and e.pd_t[i] != null:
			var pt = e.pd_t[i]
			aim = pt.p if pt is Dictionary else pt.pos
		var want: float = (aim - p).angle() if aim != null else e.rot - PI / 2
		var df = wrapa(want - e.angs[i])
		var r: float = DB.tl_rate(tt.type) * dt
		e.angs[i] += clampf(df, -r, r)

func aimed(e, i: int, tg) -> bool:
	return absf(wrapa((tg.pos - tpos(e, i)).angle() - e.angs[i])) < 0.18

# ------------------------------------------------------------------ warp reinforcements
func exp_alive(team: String) -> bool:
	if pending[team]:
		return true
	for u in units:
		if u.team == team and u.def.get("exp", 0):
			return true
	return false

func relay_of(team: String) -> bool:
	for s in stations:
		if s.team == team and s.sid == "relay" and s.build >= 1:
			return true
	return false

func fleet_count(team: String) -> int:
	var n = 0
	for u in units:
		if u.team == team and not u.def.get("cap", 0) and not u.captain and not u.wing:
			n += 1
	return n

func warp_state(team: String, o: Dictionary) -> String:
	if not relay_of(team):
		return "Build a Warp Relay"
	if wcd[team].get(o.id, 0.0) > 0:
		return "Recharging %ds" % ceili(wcd[team][o.id])
	var def: Dictionary = DB.U[o.id]
	if not def.get("cap", 0) and not def.get("exp", 0) and fleet_count(team) + int(o.n) > cap_of(team):
		return "Fleet full"
	return ""

# ------------------------------------------------------------------ field of control & placement
func field_circles(team: String, extra: Array = []) -> Array:
	var c: Array = []
	var f: Ent.Flag = flag[team]
	if f.alive:
		c.append([f.pos, CTRL_FLAG])
	for s in stations:
		if s.team == team and s.sid == "outpost" and s.build >= 1 and s.alive:
			c.append([s.pos, CTRL_OUTPOST])
	if not extra.is_empty():
		c.append(extra)
	return c

func in_field(team: String, p: Vector2, m := 0.0) -> bool:
	if campaign and team == "blue":
		return p.y > DB.H * 0.45 + m   # in a campaign node you may build anywhere on your half
	for c in field_circles(team):
		if p.distance_to(c[0]) <= c[1] - m:
			return true
	return false

func footprint(id: String) -> float:
	var b: Dictionary = DB.stations[id].bounds
	return maxf(b.hw, (b.bot - b.top) / 2.0) * DB.STS.get(id, 1.0) + 6.0

func can_place(team: String, id: String, p: Vector2) -> String:
	var fp = footprint(id)
	if p.x < fp or p.x > DB.W - fp or p.y < fp or p.y > DB.H - fp:
		return "Too close to the edge of the map"
	if campaign and team == "blue" and not claimed("blue"):
		return "No Citadel here: deploy a Concordia to claim this sector"
	if not in_field(team, p, minf(fp * 0.5, 30.0)):
		return "Outside your field of control"
	if LIMIT.has(id):
		var n = 0
		for s in stations:
			if s.team == team and s.sid == id:
				n += 1
		if n >= LIMIT[id]:
			return "Limit reached (%d)" % LIMIT[id]
	for u in units:
		if u.team != team and u.pos.distance_to(p) < 150:
			return "Enemy ships too close"
	var f: Ent.Flag = flag[team]
	if f.alive and f.pos.distance_to(p) < fp + 62:
		return "No space: too close to the flagship"
	for s in stations:
		if s.alive and s.pos.distance_to(p) < fp + footprint(s.sid) - 4:
			return "No space: overlaps another structure"
	for b in builders:
		if b.team == team and b.has_target and b.target.distance_to(p) < fp + footprint("outpost"):
			return "No space: a Constructor is already headed there"
	for fl in fields:
		for r in fl.rocks:
			if r.pos.distance_to(p) < fp + r.r:
				return "No space: asteroids in the way"
	return ""

## A good starting spot for the placement ghost near `start`.
func find_spot(team: String, id: String, start: Vector2) -> Vector2:
	var r = 0.0
	while r <= 420.0:
		var n = maxi(1, int(r / 6.0))
		for k in n:
			var a = float(k) / n * TAU - PI / 2
			var p = start + Vector2(cos(a), sin(a)) * r
			if can_place(team, id, p) == "":
				return p
		r += 18.0
	return start

func send_builder(team: String, p: Vector2) -> void:
	var f: Ent.Flag = flag[team]
	var b = Ent.Builder.new()
	b.kind = Ent.BUILDER
	b.team = team
	b.target = p
	b.pos = f.pos + Vector2(randf_range(-20, 20), -50 if team == "blue" else 50)
	b.rot = 0.0 if team == "blue" else PI
	b.hp = 160.0; b.maxhp = 160.0
	b.rad = 7.0; b.length = 22.0
	b.d = DB.ships.builder
	b.key = "ship:builder:" + team
	b.s = 1.1
	builders.append(b)

func update_builders(dt: float) -> void:
	for b in builders:
		if not b.alive:
			continue
		b.flash = maxf(0.0, b.flash - dt * 5.0)
		if b.st == "go":
			var p: Vector2 = b.target + Vector2(0, 14 if b.team == "blue" else -14)
			var dv: Vector2 = p - b.pos
			var d = dv.length()
			b.vel += (dv / maxf(d, 0.001) * 36.0 - b.vel) * minf(1.0, dt * 1.5)
			b.pos += b.vel * dt
			b.rot += clampf(wrapa(atan2(b.vel.x, -b.vel.y) - b.rot), -2 * dt, 2 * dt)
			if d < 16:
				b.st = "build"
				b.vel = Vector2.ZERO
				b.stn = add_station(b.team, "o%d" % next_id, "outpost", "", 0.0, b.target)
				next_id += 1
		elif b.st == "build":
			b.t += dt
			if b.stn == null or not stations.has(b.stn):
				b.alive = false
				continue
			if vis(b.pos) and randf() < dt * 5:
				fx.spark(l2w(b, 0, -10), 2, Color("#ffe2b0"), 60, 0.25)
			if b.stn.build >= 1:
				b.st = "home"
				b.has_target = false
		if b.st == "home":
			var f: Ent.Flag = flag[b.team]
			var hv: Vector2 = f.pos - b.pos
			var hd = hv.length()
			b.vel += (hv / maxf(hd, 0.001) * 40.0 - b.vel) * minf(1.0, dt * 1.5)
			b.pos += b.vel * dt
			b.rot += clampf(wrapa(atan2(b.vel.x, -b.vel.y) - b.rot), -2 * dt, 2 * dt)
			if hd < 40:
				b.alive = false
	builders = builders.filter(func(b): return b.alive)

# ------------------------------------------------------------------ research
func labs(team: String) -> int:
	var n = 0
	for s in stations:
		if s.team == team and s.sid == "lab" and s.build >= 1:
			n += 1
	return n

func researching(team: String) -> Array:
	return research.filter(func(r): return r.team == team)

func can_research(team: String, id: String) -> bool:
	var u: Dictionary = DB.upg.get(id, {})
	if u.is_empty() or ups[team].has(id):
		return false
	for r in research:
		if r.team == team and r.id == id:
			return false
	if id == "t3":
		return false   # no tiers any more
	return researching(team).size() < labs(team)

func start_research(team: String, id: String) -> void:
	research.append({"team": team, "id": id, "t": 0.0, "dur": float(DB.upg[id].time)})

func finish_research(r: Dictionary) -> void:
	ups[r.team][r.id] = true
	_cache.clear()
	if r.id == "t3":
		tier[r.team] = 3
		return
	if r.id == "logistics":
		cap[r.team] += 3
		return
	for u in units:
		if u.team == r.team and u.ship == DB.upg[r.id].ship and not u.captain:
			var old: Dictionary = u.def
			var nd := def_for(u.team, u.ship)
			u.def = nd
			var fh: float = u.hp / maxf(1.0, u.maxhp)
			u.maxhp = u.maxhp * nd.hp / old.hp
			u.hp = u.maxhp * fh
			while u.cds.size() < nd.w.size():
				u.cds.append(nd.w[u.cds.size()].cd * 0.5)
			set_def(u, hull_for(u.team, u.ship))
			if vis(u.pos):
				fx.refit(u.pos, u.rad * 1.4)
	if r.team == "blue":
		toast.emit("Research complete: " + DB.upg[r.id].name)

# ------------------------------------------------------------------ production
func cap_alive(team: String, ship: String) -> bool:
	for u in units:
		if u.team == team and u.ship == ship:
			return true
	return false

func launch_from(st: Ent.Station) -> void:
	var def: Dictionary = DB.U[st.ship]
	var bay: Array = st.d.get("bay", [0, 0])
	var p = l2w(st, bay[0], bay[1])
	var us = spawn(st.team, st.ship, p, st.rot)
	if vis(p):
		fx.flash(p, 14.0 if def.get("cap", 0) else 7.0, DB.TEAMS[st.team].e, 0.25)
		fx.snd("launch_ship", p)
	if def.get("cap", 0):
		fx.ring(p, 10, 90, DB.TEAMS[st.team].e, 1.1, 1.6)
		fx.snd("horn_ally" if st.team == "blue" else "horn_foe", p)
		for u in us:
			u.th = 0.6
	fleets.join(fleets.main_fleet(st.team), us)
	if st.team == "blue":
		stats.built += us.size()

# ------------------------------------------------------------------ update
func update(dt: float) -> void:
	BattlePerf.begin_step(dt)
	if over != "":
		fx.update(dt)
		for u in units:
			u.pos += u.vel * dt
		return
	t += dt
	_cache.clear()
	if not campaign:
		credits += income * dt
	for tm in ["blue", "red"]:
		for k in wcd[tm].keys():
			wcd[tm][k] -= dt
	if base_ai != null:
		var base_ai_started_usec: int = _profile_start()
		base_ai.update(dt)
		_profile_end("base_ai", base_ai_started_usec)
	_update_captain(dt)
	heat *= pow(0.75, dt)
	for w in wrecks:
		w.t -= dt
	wrecks = wrecks.filter(func(w): return w.t > 0.0)
	for c in callouts:
		c.t -= dt
	callouts = callouts.filter(func(c): return c.t > 0.0)
	if director != null:
		director.update(dt)
	deploy.update(dt)
	for r in research:
		r.t += dt
	for r in research.filter(func(x): return x.t >= x.dur):
		finish_research(r)
	research = research.filter(func(x): return x.t < x.dur)
	# production
	wave_t -= dt
	var wave_now = wave_t <= 0
	if wave_now:
		wave_t = DB.WAVE
		wave += 1
	for st in stations:
		if st.build < 1:
			st.build = minf(1.0, st.build + dt / 3.0)
			if vis(st.pos) and randf() < dt * 6:
				fx.spark(st.pos + Vector2(randf_range(-12, 12), randf_range(-12, 12)), 2, Color("#ffe2b0"), 70, 0.3)
			if st.build >= 1:
				fx.ring(st.pos, 4, 30, DB.TEAMS[st.team].e, 0.4)
				fx.snd("build", st.pos)
			continue
		st.tick_turrets(dt)
		if campaign or st.ship == "" or not DB.U.has(st.ship):
			continue  # campaign shipyards build on turns, not in real time
		var def: Dictionary = DB.U[st.ship]
		if def.get("cap", 0):
			var free: bool = (not exp_alive(st.team)) if def.get("exp", 0) else not cap_alive(st.team, st.ship)
			if free:
				st.prog = minf(1.0, st.prog + dt / (90.0 if st.sid == "gantry" else DB.CAP_BUILD))
				if st.prog >= 1:
					st.prog = 0
					launch_from(st)
		else:
			st.prog = minf(1.0, st.prog + dt / (DB.WAVE * 0.85))
			if wave_now and st.prog >= 1 and fleet_count(st.team) < cap_of(st.team):
				st.prog = 0
				launch_from(st)
	var fleet_started_usec: int = _profile_start()
	fleets.update(dt)
	_profile_end("fleet_control", fleet_started_usec)
	ships.begin_tick()
	for u in units:
		if u.alive:
			_update_unit(u, dt)
	units = units.filter(func(u): return u.alive)
	_update_drones(dt)
	for team in ["blue", "red"]:
		var f: Ent.Flag = flag[team]
		if not f.alive:
			continue
		f.flash = maxf(0.0, f.flash - dt * 5)
		if f.sh < f.maxsh and t - f.last_hit > 6:
			f.sh = minf(f.maxsh, f.sh + 40 * dt)
		f.tick_turrets(dt)
		var tg = nearest(f, foes(team), 300)
		pd_update(f, dt)
		aim_turrets(f, tg, dt)
		for i in 2:
			f.cds[i] -= dt
			if f.cds[i] <= 0 and tg != null and aimed(f, i, tg) and not f.ts[i].busy:
				f.cds[i] = 7.8
				fire_battery(f, i, tg, 60, "", 16)
	for st in stations.duplicate():
		st.flash = maxf(0.0, st.flash - dt * 5)
		if st.sh < st.maxsh and t - st.last_hit > 6:
			st.sh = minf(st.maxsh, st.sh + 20 * dt)
		if st.build < 1:
			continue
		if st.sid == "lab":
			st.angs[0] += dt * 1.3
			continue
		if st.sid == "artillery":
			var atg = _arty_target(st)
			pd_update(st, dt)
			aim_turrets(st, atg, dt)
			st.cd -= dt
			if atg != null and st.cd <= 0 and aimed(st, 0, atg) and not st.ts[0].busy:
				st.cd = 7.5
				_platform_shell(st, atg)
			continue
		if STATION_W.has(st.sid):
			var sw: Dictionary = STATION_W[st.sid]
			var stg = nearest(st, foes(st.team), sw.rng)
			pd_update(st, dt)
			aim_turrets(st, stg, dt)
			st.cd -= dt
			if stg != null and st.cd <= 0 and not st.ts[0].busy:
				st.cd = fire_weapon(st, sw, stg)
			continue
		if st.sid != "defense" and st.sid != "citadel":
			if st.sid == "outpost":
				pd_update(st, dt)
			continue
		var tg = nearest(st, foes(st.team), 260)
		if tg == null:
			tg = nearest(st, softs(st.team), 260)
		pd_update(st, dt)
		aim_turrets(st, tg, dt)
		st.cd -= dt
		if tg != null and st.cd <= 0 and aimed(st, 0, tg) and not st.ts[0].busy:
			if st.sid == "defense":
				st.cd = DEFENSE_BATTERY_COOLDOWN
				fire_battery(st, 0, tg, DEFENSE_BATTERY_DAMAGE, "", DEFENSE_BATTERY_SPLASH)
			else:
				st.cd = 8.4
				fire_battery(st, 0, tg, 60.0, "", 14.0)
	update_builders(dt)
	if campaign:
		_update_loot(dt)
	_update_mines(dt)
	_update_relays(dt)
	income = 8.0 + 3.0 * relays_held("blue")
	for s in stations:
		if s.team == "blue" and s.sid == "outpost" and s.build >= 1:
			income += 3.0
	_update_miners(dt)
	fx.update(dt)
	for f in fields:
		for r in f.rocks:
			r.rot += r.vr * dt
	front += ((fleets.team_front_y("blue") + fleets.team_front_y("red")) / 2.0 - front) * minf(1.0, dt * 0.8)
	# A distant horn plays the first time an enemy capital enters view; the continuous hum is disabled.
	for u in units:
		if u.team == "red" and u.def.get("cap", 0) and vis(u.pos, 0) and not u.seen:
			u.seen = true
			fx.snd("horn_foe", u.pos)

func _siege_muzzle(u: Ent.Unit) -> Vector2:
	var profile: Dictionary = SIEGE_SLOT_PROFILES.get(u.ship, {})
	var mount := Vector2(float(profile.get("mount_x", 0.0)), float(profile.get("mount_y", -20.0)))
	return u.pos + mount.rotated(u.rot) * u.s + Vector2(sin(u.rot), -cos(u.rot)) * float(profile.get("length", 20.0)) * u.s

func _update_siege_slot(u: Ent.Unit, tg, dt: float) -> void:
	var w: Dictionary = u.def.get("siege_weapon", {})
	if w.is_empty():
		return
	var profile: Dictionary = SIEGE_SLOT_PROFILES.get(u.ship, {})
	u.siege_recoil = maxf(0.0, u.siege_recoil - dt * 2.4)
	if u.siege_busy:
		if u.siege_target == null or not u.siege_target.alive:
			u.siege_busy = false
			u.siege_charge = 0.0
			u.siege_target = null
			return
		u.siege_charge = minf(1.0, u.siege_charge + dt / maxf(0.2, float(profile.charge)))
		if u.siege_charge >= 1.0:
			var target = u.siege_target
			var from: Vector2 = _siege_muzzle(u)
			var to: Vector2 = hit_pt(target, from)
			var slot_weapon: Dictionary = w
			var radius: float = float(profile.splash)
			fx.siege_slug(from, to, {"sp": float(profile.speed), "w": float(profile.width) * 0.72,
				"len": float(profile.length) * 0.68, "on_hit": func(point: Vector2):
					fx.boom(point, "l")
					fx.ring(point, 10.0, radius, DB.WC.hammer, 0.65, 2.2)
					if target.alive:
						damage_w(slot_weapon, target, float(slot_weapon.dmg), "kinetic", from, "l", u, true)
					for structure in stations:
						if structure.alive and hostile(u.team, structure.team) and structure != target and structure.pos.distance_to(point) < radius + structure.rad:
							damage_w(slot_weapon, structure, float(slot_weapon.dmg) * 0.45, "kinetic", from, "m", u, true)
					var enemy_flag: Ent.Flag = flag[other(u.team)]
					if enemy_flag.alive and enemy_flag != target and enemy_flag.pos.distance_to(point) < radius + enemy_flag.rad:
						damage_w(slot_weapon, enemy_flag, float(slot_weapon.dmg) * 0.45, "kinetic", from, "m", u, true)
					# The dedicated siege cannon's blast is structural when aimed at a
					# base; it only damages ships with its reduced anti-ship multiplier
					# when the cannon itself is engaging a ship target.
					if target is Ent.Unit:
						for enemy in enemies_of(u.team):
							if enemy != target and enemy.pos.distance_to(point) < radius + enemy.rad:
								damage_w(slot_weapon, enemy, float(slot_weapon.dmg) * 0.35, "kinetic", from, "m", u, true)})
			fx.kick(3.5)
			fx.snd("battery_fire_huge", from)
			shots_by["siege_cannon"] = int(shots_by.get("siege_cannon", 0)) + 1
			if target.kind == Ent.STATION or target.kind == Ent.FLAG:
				shots_by["siege_cannon_structure"] = int(shots_by.get("siege_cannon_structure", 0)) + 1
			u.siege_busy = false
			u.siege_charge = 0.0
			u.siege_cd = float(profile.cooldown)
			u.siege_recoil = 1.0
			u.siege_target = null
		return
	u.siege_cd = maxf(0.0, u.siege_cd - dt * (1.25 if u.buff else 1.0) * (1.7 if u.od_t > 0.0 else 1.0))
	if u.siege_cd > 0.0 or tg == null or not tg.alive:
		return
	var distance: float = u.pos.distance_to(tg.pos)
	if distance > float(u.def.rng) + 24.0 or distance < float(profile.min_range):
		return
	u.aim_tgt = tg
	if not aimed_at_hull(u, tg, 0.32):
		return
	u.siege_target = tg
	u.siege_busy = true
	u.siege_charge = 0.0
	var muzzle: Vector2 = _siege_muzzle(u)
	# Keep the wind-up understated: the barrel glow carries the cue without a bright ring/flash.
	fx.snd("battery_charge", muzzle, 0.32)

func _update_unit(u: Ent.Unit, dt: float) -> void:
	var started_usec: int = _profile_start()
	_update_unit_impl(u, dt)
	_profile_end("unit_update", started_usec)
	return

func _update_unit_impl(u: Ent.Unit, dt: float) -> void:
	if u.leave_t >= 0.0:
		deploy.depart_tick(u, dt)
		return
	var def = u.def
	u.tick_turrets(dt)
	u.flash = maxf(0.0, u.flash - dt * 7.0)
	if u.sh < u.maxsh and t - u.last_hit > 4:
		u.sh = minf(u.maxsh, u.sh + u.maxsh * 0.1 * dt)
	if u.bubble_t > 0:
		u.bubble_t -= dt
		if u.bubble_t <= 0:
			u.bubble = 0
	if u.team == "blue" and stance == "retreat" and absf(u.pos.y - flag.blue.pos.y) < 260:
		u.hp = minf(u.maxhp, u.hp + u.maxhp * 0.02 * dt)
	if u.warp_t > 0:
		u.warp_t -= dt
		u.vel *= pow(0.12, dt)
	if u.arrive > 0:
		u.arrive = maxf(0.0, u.arrive - dt * 1.1)
	if u.stun_t > 0:
		u.stun_t -= dt
	if u.slow_t > 0.0:
		u.slow_t -= dt
	if u.fire_t > 0.0:
		u.fire_t -= dt
		u.hp -= 6.0 * dt
		if u.hp <= 0.0:
			kill(u, null)
			return
	if def.get("cloak", 0):
		u.dec_t -= dt
		var want_c = 0.0 if u.dec_t > 0 else 1.0
		if want_c > 0 and u.was_dec:
			u.was_dec = false
			fx.snd("cloak", u.pos)
		if want_c == 0:
			u.was_dec = true
		u.cl += (want_c - u.cl) * minf(1.0, dt * 3.0)
	# the hull's explicit health state (damaged ships fall back behind the line to repair, then rejoin)
	ships.update_health(u, dt)
	if u.captain:
		u.od_t = maxf(0.0, u.od_t - dt)
		u.goal = cap_goal if cap_goal != Vector2.INF else u.pos
		u.has_goal = true
	elif u.wing and u.wslot < 0:
		u.wslot = free_wing_slot()
	var tg = targeting.select(u, dt)
	var siege_tg = null
	if def.has("siege_weapon"):
		siege_tg = targeting.cannon_target(u)
		if siege_tg != null and siege_tg.alive:
			u.aim_tgt = siege_tg   # the fixed spinal alignment stays on the structural objective
	if u.captain and cap_focus != null and cap_focus.alive and u.pos.distance_to(cap_focus.pos) < def.rng + 30.0:
		tg = cap_focus   # the player's focus-fire order
	ships.update_ship(u, dt, tg)
	if def.get("pd", 0) and not (u.stun_t > 0):
		pd_update(u, dt)
	var heal_t = null
	if not def.w.is_empty() and def.w[0].t == "heal":
		var best_f = 2.0
		for a in team_units_of(u.team):
			if a.alive and a != u and a.pos.distance_to(u.pos) < def.rng and a.hp < a.maxhp and a.hp / a.maxhp < best_f:
				best_f = a.hp / a.maxhp
				heal_t = a
	aim_turrets(u, heal_t if heal_t != null else tg, dt)
	# The dedicated spinal slot keeps its structural target while conventional mounts track ships.
	if def.has("siege_weapon"):
		_update_siege_slot(u, siege_tg if siege_tg != null else targeting.cannon_target(u), dt)
	u.buff = false
	for h in aura_units_of(u.team):
		if h != u and h.alive and h.pos.distance_to(u.pos) < h.def.aura:
			u.buff = true
			break
	if def.get("barrier", 0):
		if u.bar < 0:
			u.bar = def.barrier
		if u.bar_down > 0:
			u.bar_down -= dt
			if u.bar_down <= 0:
				u.bar = def.barrier * 0.5
		elif u.bar < def.barrier and t - u.bar_hit > 3:
			u.bar = minf(def.barrier, u.bar + 35 * dt)
		u.bar_fl = maxf(0.0, u.bar_fl - dt * 4)
	if not (u.stun_t > 0):
		for i in def.w.size():
			if u.wdis.has(i):
				continue   # knocked out
			var w: Dictionary = def.w[i]
			u.cds[i] -= dt * (1.25 if u.buff else 1.0) * (1.7 if u.od_t > 0.0 else 1.0)
			if u.cds[i] > 0:
				continue
			if w.t == "heal":
				if heal_t != null and aimed(u, 0, heal_t):
					u.cds[i] = w.cd
					var ht = heal_t
					fx.beam(func(): return muzzle(u, 0), func(): return ht.pos, w.dur, {"kind": "heal", "col": DB.WC.heal, "w": 2.0, "on_tick": func():
						if ht.alive:
							ht.hp = minf(ht.maxhp, ht.hp + w.hps * 0.06)})
				continue
			if tg == null:
				continue
			if w.has("tur") and not aimed(u, w.tur, tg):
				continue
			if w.has("tur") and u.ts[w.tur].busy:
				continue
			u.cds[i] = fire_weapon(u, w, tg) * randf_range(0.92, 1.08)
	if u.ship == "aegis" and ups[u.team].has("aegis_bulwark"):
		u.bwcd -= dt
		if u.bwcd <= 0:
			var a = null
			for o in team_units_of(u.team):
				if o.alive and o != u and not o.def.get("fighter", 0) and o.pos.distance_to(u.pos) < 130 and o.sh < o.maxsh * 0.5 and o.bubble <= 0:
					a = o
					break
			if a != null:
				u.bwcd = 12.0
				a.bubble = 120.0
				a.bubble_t = 6.0
				fx.bubble(func(): return ell(a), 6.0)
				fx.beam(func(): return l2w(u, 0, 14), func(): return a.pos, 0.4, {"kind": "heal", "col": DB.WC.shield, "w": 1.4})
			else:
				u.bwcd = 1.0

func _update_drones(dt: float) -> void:
	for d in drones:
		d.t += dt
		if not d.owner.alive and d.st != "out":
			d.alive = false
		if d.bomber:
			_bomber(d, dt)
			continue
		var tg = null
		var bd = 240.0
		for e in foes(d.team):
			var ed: float = e.pos.distance_to(d.pos)
			if ed < bd:
				bd = ed
				tg = e
		var goal = Vector2.INF
		if d.st == "out":
			if tg == null:
				d.st = "back"
			else:
				goal = tg.pos
				if d.pos.distance_to(tg.pos) < tg.rad + 30:
					d.st = "orb"
		if d.st == "orb":
			if tg == null or d.t > 8:
				d.st = "back"
			else:
				d.oa += dt * 1.2
				var R: float = tg.rad + 22.0
				goal = tg.pos + Vector2(cos(d.oa) * R, sin(d.oa) * R * 0.75)
				d.cd -= dt
				if d.cd <= 0:
					d.cd = 0.85
					var to = hit_pt(tg, d.pos)
					var from = d.pos
					var tgt = tg
					var owner = d.owner
					fx.bolt(from, to, {"col": DB.WC.pulse, "sp": 240.0, "len": 5.0, "w": 1.1, "muzzle": false, "on_hit": func(): damage(tgt, 10, "laser", from, "s", owner)})
					fx.snd("drone", from)
		if d.st == "back":
			goal = d.owner.pos
			if d.pos.distance_to(d.owner.pos) < 12:
				d.alive = false
				fx.flash(d.pos, 3, DB.WC.shield, 0.2)
		if goal == Vector2.INF:
			goal = d.owner.pos
		var dv = goal - d.pos
		var dd = maxf(dv.length(), 0.001)
		var sp = 70.0 if d.st == "orb" else 65.0
		d.vel += (dv / dd * sp - d.vel) * minf(1.0, 3.0 * dt)
		d.pos += d.vel * dt
	drones = drones.filter(func(d): return d.alive)

## Bombers ignore small craft: they dive on the nearest capital (then destroyer), drop one heavy payload
## and fly home to rearm. Slow enough that flak and point defense get their shots.
func _bomber(d: Ent.Drone, dt: float) -> void:
	var tg = null
	if d.st == "out":
		var best := 1e9
		for e in foes(d.team):
			if e.size == "s":
				continue
			var dd: float = e.pos.distance_to(d.pos)
			var sc: float = dd - (200.0 if e.size == "l" else 0.0)
			if dd < 360.0 and sc < best:
				best = sc
				tg = e
		if tg == null or d.t > 14.0:
			d.st = "back"
			tg = null
		elif d.pos.distance_to(tg.pos) < tg.rad + 34.0:
			# bomb release just outside the hull: the payload falls the last stretch on its own
			var tgt = tg
			var owner = d.owner
			var dmg: float = d.dmg
			var from: Vector2 = d.pos
			fx.slug(from, hit_pt(tgt, from), {"col": DB.WC.missile, "sp": 140.0, "w": 2.6, "len": 7.0, "mr": 3.0, "on_hit": func():
				if tgt.alive:
					damage(tgt, dmg, "missile", from, "l", owner)
					fx.boom(hit_pt(tgt, from), "m")})
			fx.snd("launch", from)
			d.st = "back"
			tg = null
	var goal: Vector2 = tg.pos if tg != null else d.owner.pos
	if d.st == "back" and d.pos.distance_to(d.owner.pos) < 14.0:
		d.alive = false
		fx.flash(d.pos, 3, DB.TEAMS[d.team].e, 0.2)
	var dv: Vector2 = goal - d.pos
	var dl := maxf(dv.length(), 0.001)
	d.vel += (dv / dl * 52.0 - d.vel) * minf(1.0, 2.2 * dt)
	d.pos += d.vel * dt

func _update_mines(dt: float) -> void:
	for m in mines:
		m.life -= dt
		m.arm -= dt
		m.ph += dt * 4
		if m.arm > 0:
			continue
		for e in units:
			if e.alive and hostile(m.team, e.team) and not e.def.get("fighter", 0) and e.pos.distance_to(m.pos) < 18 + e.rad * 0.6:
				m.life = 0
				fx.boom(m.pos, "m")
				fx.ring(m.pos, 4, 36, Color(1, 0.55, 0.35), 0.4, 1.4)
				for o in enemies_of(m.team):
					var dd: float = o.pos.distance_to(m.pos)
					if dd < 30 + o.rad * 0.5:
						damage(o, m.dmg if dd < 14 + o.rad * 0.5 else m.dmg * 0.5, "missile", m.pos, "l", m.owner)
				break
	mines = mines.filter(func(m): return m.life > 0)

func _update_miners(dt: float) -> void:
	for m in miners:
		if not m.alive:
			m.dead -= dt
			if m.dead <= 0 and stations.has(m.dock):
				m.alive = true
				m.hp = m.maxhp
				m.ph = -t * 0.035
				m.last = 0
			continue
		m.flash = maxf(0.0, m.flash - dt * 5)
		var cyc = fposmod(t * 0.035 + m.ph, 1.0)
		var dock: Vector2 = m.dock.pos
		var fp: Vector2 = m.field.pos
		var tgt = fp + Vector2(12 if m.team == "blue" else -12, 16 if m.team == "blue" else -16)
		if cyc < m.last and m.team == "blue":
			credits += 30
			if vis(dock):
				fx.text(dock - Vector2(0, 24), "+30", DB.WC.ore)
		m.last = cyc
		var p: Vector2
		var rot: float
		if cyc < 0.4:
			var k = cyc / 0.4
			var e = k * k * (3 - 2 * k)
			p = dock.lerp(tgt, e)
			rot = atan2(tgt.x - dock.x, -(tgt.y - dock.y))
			m.mining = false
		elif cyc < 0.6:
			p = tgt
			rot = atan2(fp.x - p.x, -(fp.y - p.y))
			if not m.mining:
				m.mining = true
				if vis(p):
					fx.beam(func(): return l2w(m, 0, -12), func(): return fp, 3.5, {"kind": "mine", "col": DB.WC.ore, "w": 1.4})
		else:
			var k = (cyc - 0.6) / 0.4
			var e = k * k * (3 - 2 * k)
			p = tgt.lerp(dock, e)
			rot = atan2(dock.x - tgt.x, -(dock.y - tgt.y))
			m.mining = false
		m.pos = p
		var dr = wrapa(rot - m.rot)
		m.vel.x += (clampf(dr * 2, -2, 2) - m.vel.x) * minf(1.0, dt * 3)   # vel.x doubles as angular velocity
		m.rot += m.vel.x * dt

func intel_text(txt: String) -> void:
	intel_note = {"t": t, "txt": txt}
	intel.emit(txt)

func intel_line() -> String:
	if t - intel_note.t < 8:
		return intel_note.txt
	if campaign:
		return ""
	if not flag.red.alive:
		return "Enemy flagship down · %d enemy structures left" % structures_left("red")
	if not flag.blue.alive:
		return "Your flagship is lost · %d of your structures left" % structures_left("blue")
	if fleets.is_holding("blue") and stance == "push":
		return "Outgunned: fleet holding for reinforcements"
	return ""

# ------------------------------------------------------------------ player commands
func try_build(id: String, ship: String, cost: int, p: Vector2) -> String:
	var msg = can_place("blue", id, p)
	if msg != "":
		return msg
	if credits < cost:
		return "Not enough credits"
	credits -= cost
	if id == "outpost":
		send_builder("blue", p)
	else:
		add_station("blue", "b%d" % next_id, id, ship, 0.0, p)
		next_id += 1
	return ""

func retool(st: Ent.Station, ship: String) -> bool:
	if credits < 60 or st.ship == ship:
		return false
	credits -= 60
	st.ship = ship
	st.prog = 0
	fx.refit(st.pos, 26)
	return true

func buy_research(id: String) -> bool:
	if not can_research("blue", id) or credits < DB.upg[id].cost:
		return false
	credits -= DB.upg[id].cost
	start_research("blue", id)
	return true

func buy_warp(id: String) -> Vector2:
	var o = DB.warp_of(id)
	if o.is_empty():
		return Vector2.INF
	if warp_state("blue", o) != "" or credits < o.cost:
		return Vector2.INF
	credits -= o.cost
	return deploy.relay_warp("blue", id)
