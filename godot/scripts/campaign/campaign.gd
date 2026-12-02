class_name Campaign
extends RefCounted
## Starmap campaign model (milestone B): a seeded node graph from your home (left) to the enemy capital
## (right), turns, allied and enemy fleets that move one node per turn with telegraphed intent,
## shipyards that build ships over several turns, auto-resolved battles and sieges, and the player's own
## captain + private fleet of recruited wingmen. Pure data + rules; drawn by Starmap.

signal logged(text: String)

const TEAM_ALLY := "ally"
const TEAM_ENEMY := "enemy"
var wing_free := false  # wingmen keep formation by default; free engagement is an explicit player choice
var expand_ready := true   # the home station has an expansion (Concordia) mission on its board
var req_turn := {}         # station node -> turn it last sent a requested fleet
const REQUESTS := {
	"attack": {"name": "Strike fleet", "ships": ["vanguard", "falchion", "lancer", "aegis"], "cost": 260, "glyph": "front"},
	"siege": {"name": "Siege fleet", "ships": ["bombard", "bombard", "breacher", "aegis", "vanguard"], "cost": 380, "glyph": "push"},
}
const SUPPORT := [
	{"name": "Light wing", "ships": ["wasp", "wasp", "lancer"], "cost": 120},
	{"name": "Strike group", "ships": ["vanguard", "falchion", "aegis"], "cost": 260},
	{"name": "Heavy support", "ships": ["paladin", "aegis", "aegis"], "cost": 480},
]
## Squadrons bought at allied shipyards and held in reserve until the next jump.
## The reserve force has its own arrival marker and warps in independently of the captain.
const RESERVE_SQUADRONS := [
	{"name": "Light Reserve Squadron", "ships": ["wasp", "wasp", "lancer"], "cost": 120},
	{"name": "Strike Reserve Squadron", "ships": ["vanguard", "falchion", "aegis"], "cost": 260},
	{"name": "Heavy Reserve Squadron", "ships": ["paladin", "aegis", "aegis"], "cost": 480},
]
const TEAM_PIRATE := "pirate"
const TEAM_OLD := "old"
const NEMESIS_NAMES := ["Admiral Kessa Vorn", "Warlord Dren Hollis", "High Marshal Oriel Sax", "The Iron Widow"]
const DOCKS := ["lightdock", "heavydock", "capyard"]
## Campaign docks: a Dock builds light and medium ships, a Large Dock builds large ships.
const DOCK_BUILDS := {
	"heavydock": ["wasp", "lancer", "aegis", "warden", "hornet", "prism", "mender", "falchion", "vanguard", "tempest", "cinder", "pike", "harrier"],
	"lightdock": ["wasp", "lancer", "aegis", "warden", "hornet", "prism", "mender", "falchion", "vanguard"],
	"capyard": ["paladin", "bastion", "leviathan", "hive", "condor"],
}
const CAMP_NAMES := {"torpedo": "Torpedo Bastion", "plasmabat": "Plasma Battery", "silo": "Warhead Silo", "raytower": "Lance Spire", "heavydock": "Dock", "lightdock": "Dock", "capyard": "Large Dock", "lab": "Research Lab", "citadel": "Citadel"}
## structure "hit points" and firepower in auto-resolve
const S_HP := {"flagship": 3000, "capyard": 900, "heavydock": 600, "lightdock": 450, "defense": 700, "artillery": 650,
	"torpedo": 1000, "plasmabat": 1200, "silo": 900, "raytower": 1000,
	"miningdock": 350, "lab": 350, "relay": 400, "outpost": 300, "citadel": 1500}
const S_FIRE := {"torpedo": 140, "plasmabat": 150, "silo": 180, "raytower": 170, "citadel": 150, "flagship": 220, "defense": 120, "artillery": 150, "outpost": 30}
const CAPTAIN_HP := 2400.0
const CAPTAIN_FIRE := 240.0
const ARMADA_EVERY := 5          # turns between enemy armadas (the pressure clock)
const FINAL_PUSH := 21           # from this turn armadas go straight for the other side's core
const KIND_NAMES := {"home": "Home", "capital": "Enemy Capital", "cluster": "Station cluster", "resource": "Resource field",
	"derelict": "Derelict", "hideout": "Clan hideout", "rift": "Terror rift", "corrupted": "Corrupted", "colony": "Civilian colony", "nebula": "Nebula", "empty": "Open space", "outpost": "Outpost"}

var rng := RandomNumberGenerator.new()
var nodes: Array = []            # {id, name, pos, kind, owner, structs:[{id, hp}], links:[], queue:[], ready:[], siege}
var fleets: Array = []           # {id, team, node, ships:[{id, dmg}], path:[], goal, garrison}
var home := 0
var capital := 0
var turn := 1
var credits := 300               # minerals: build structures, recruit and warp in ships
var salvage := 0                 # salvage from wrecks: modules, ship upgrades, bribes
var player := {"node": 0, "hp": CAPTAIN_HP, "wing": []}   # wing: [{id, dmg}]
var reserve_squad: Dictionary = {}  # one purchased squadron staged for the next strategic jump
var log_lines: Array = []
var over := ""                   # "" | "win" | "lose"
var lost_by := ""
var next_fleet := 1
var live := false                # the player's node is played as a real battle (not auto-resolved)
var ups := {"t3": true}
var tech := 0                    # tech points (from salvage crates); spent in Engineering later
var visited := {}
var eng := Engineering.fresh()   # your ship's refit: hull tier, fitted modules, cargo hold
var distress_turn := -1         # one distress call per turn
var missions: Array = []         # active missions (Missions)
var offers := {}                 # base node id -> offered missions
var offer_turn := {}             # base node id -> turn the offers were posted
var aces_killed: Array = []      # names of aces destroyed (bounties)
var armada_skip := 0             # sabotage: armadas that won't sail
var news: Array = []             # [text, colour] banners for the HUD (missions)
var rp := 0                      # research points (mission rewards), spent at an allied Citadel
var last_phase := 0
var nemesis := ""                # name of the enemy commander hunting you ("" until mid game)
var nemesis_dead := false
var rift_opened := false
var rift_plan := -1              # where the next terror rift is forming (warned 2 turns ahead)
var old_spawn_turn := -99
var enemy_ups := {"t3": true}    # the enemy's finished research
var enemy_tech_t := 6            # turns until the enemy finishes its next project (labs speed it up)
var known := {}                  # fog of war: visited sectors and their neighbours          # the player's finished research (carries across nodes)

# ------------------------------------------------------------------ setup
func _init(seed_value := 0) -> void:
	rng.seed = seed_value if seed_value != 0 else Time.get_ticks_usec()
	_generate()
	_log("Turn 1. Your ship waits at %s. Recruit wingmen at allied shipyards and break the enemy capital." % nodes[home].name)

## Complete campaign state, including the RNG stream, for deterministic save/resume.
func to_save_data() -> Dictionary:
	return {
		"wing_free": wing_free, "expand_ready": expand_ready, "req_turn": req_turn.duplicate(true),
		"nodes": nodes.duplicate(true), "fleets": fleets.duplicate(true),
		"home": home, "capital": capital, "turn": turn, "credits": credits, "salvage": salvage,
		"player": player.duplicate(true), "reserve_squad": reserve_squad.duplicate(true), "log_lines": log_lines.duplicate(true), "over": over,
		"lost_by": lost_by, "next_fleet": next_fleet, "live": live, "ups": ups.duplicate(true),
		"tech": tech, "visited": visited.duplicate(true), "eng": eng.duplicate(true),
		"distress_turn": distress_turn, "missions": missions.duplicate(true),
		"offers": offers.duplicate(true), "offer_turn": offer_turn.duplicate(true),
		"aces_killed": aces_killed.duplicate(true), "armada_skip": armada_skip,
		"news": news.duplicate(true), "rp": rp, "last_phase": last_phase,
		"nemesis": nemesis, "nemesis_dead": nemesis_dead, "rift_opened": rift_opened,
		"rift_plan": rift_plan, "old_spawn_turn": old_spawn_turn,
		"enemy_ups": enemy_ups.duplicate(true), "enemy_tech_t": enemy_tech_t,
		"known": known.duplicate(true), "rng_state": rng.state,
	}

static func from_save_data(data: Dictionary) -> Campaign:
	var c := Campaign.new(1)
	c.wing_free = bool(data.get("wing_free", false))
	c.expand_ready = bool(data.get("expand_ready", true))
	c.req_turn = data.get("req_turn", {}).duplicate(true)
	c.nodes = data.get("nodes", []).duplicate(true)
	c.fleets = data.get("fleets", []).duplicate(true)
	c.home = int(data.get("home", 0))
	c.capital = int(data.get("capital", 0))
	c.turn = int(data.get("turn", 1))
	c.credits = int(data.get("credits", 300))
	c.salvage = int(data.get("salvage", 0))
	c.player = data.get("player", {"node": c.home, "hp": CAPTAIN_HP, "wing": []}).duplicate(true)
	c.reserve_squad = data.get("reserve_squad", {}).duplicate(true)
	c.log_lines = data.get("log_lines", []).duplicate(true)
	c.over = str(data.get("over", ""))
	c.lost_by = str(data.get("lost_by", ""))
	c.next_fleet = int(data.get("next_fleet", 1))
	c.live = false
	c.ups = data.get("ups", {"t3": true}).duplicate(true)
	c.tech = int(data.get("tech", 0))
	c.visited = data.get("visited", {}).duplicate(true)
	c.eng = data.get("eng", Engineering.fresh()).duplicate(true)
	c.distress_turn = int(data.get("distress_turn", -1))
	c.missions = data.get("missions", []).duplicate(true)
	c.offers = data.get("offers", {}).duplicate(true)
	c.offer_turn = data.get("offer_turn", {}).duplicate(true)
	c.aces_killed = data.get("aces_killed", []).duplicate(true)
	c.armada_skip = int(data.get("armada_skip", 0))
	c.news = data.get("news", []).duplicate(true)
	c.rp = int(data.get("rp", 0))
	c.last_phase = int(data.get("last_phase", 0))
	c.nemesis = str(data.get("nemesis", ""))
	c.nemesis_dead = bool(data.get("nemesis_dead", false))
	c.rift_opened = bool(data.get("rift_opened", false))
	c.rift_plan = int(data.get("rift_plan", -1))
	c.old_spawn_turn = int(data.get("old_spawn_turn", -99))
	c.enemy_ups = data.get("enemy_ups", {"t3": true}).duplicate(true)
	c.enemy_tech_t = int(data.get("enemy_tech_t", 6))
	c.known = data.get("known", {}).duplicate(true)
	c.rng.state = int(data.get("rng_state", c.rng.state))
	return c

func _generate() -> void:
	var cols := [1, 3, 4, 4, 4, 3, 1]
	# real solar-system bodies, ordered outward from Earth (home) to the far edge (enemy capital)
	var pools := [["Earth"], ["Luna", "Mars", "Phobos", "Deimos"], ["Ceres", "Vesta", "Pallas", "Hygiea", "Psyche"],
		["Jupiter", "Io", "Europa", "Ganymede", "Callisto"], ["Saturn", "Titan", "Enceladus", "Rhea", "Iapetus", "Mimas"],
		["Uranus", "Titania", "Oberon", "Miranda", "Neptune", "Triton"], ["Pluto", "Eris", "Sedna", "Makemake"]]
	for pool in pools:
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var tmp = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
	var by_col: Array = []
	for c in cols.size():
		var ids: Array = []
		for k in cols[c]:
			var x := 90.0 + c * (1100.0 / (cols.size() - 1))
			var y: float = 330.0 + (k - (cols[c] - 1) / 2.0) * 150.0 + rng.randf_range(-30, 30)
			if cols[c] > 1:
				x += rng.randf_range(-40, 40)
			var n := {"id": nodes.size(), "name": pools[c][k % pools[c].size()], "pos": Vector2(x, y), "kind": "empty",
				"owner": "neutral", "structs": [], "links": [], "queue": [], "ready": [], "siege": 0, "col": c}
			nodes.append(n)
			ids.append(n.id)
		by_col.append(ids)
	# links: each node to the nearest 1-2 nodes of the next column, plus some vertical links
	for c in by_col.size() - 1:
		for a in by_col[c]:
			var nxt: Array = by_col[c + 1].duplicate()
			nxt.sort_custom(func(p, q): return nodes[a].pos.distance_to(nodes[p].pos) < nodes[a].pos.distance_to(nodes[q].pos))
			_link(a, nxt[0])
			if nxt.size() > 1 and rng.randf() < 0.45:
				_link(a, nxt[1])
		for b in by_col[c + 1]:
			if nodes[b].links.filter(func(l): return nodes[l].col == c).is_empty():
				var prv: Array = by_col[c].duplicate()
				prv.sort_custom(func(p, q): return nodes[b].pos.distance_to(nodes[p].pos) < nodes[b].pos.distance_to(nodes[q].pos))
				_link(b, prv[0])
	for c in by_col.size():
		var col: Array = by_col[c]
		for k in col.size() - 1:
			if rng.randf() < 0.35:
				_link(col[k], col[k + 1])
	home = by_col[0][0]
	capital = by_col[cols.size() - 1][0]
	player.node = home
	# kinds, owners, structures (bases start small)
	_setup(home, "home", TEAM_ALLY, ["heavydock", "miningdock", "defense"])
	_setup(capital, "capital", TEAM_ENEMY, ["flagship", "capyard", "heavydock", "lab", "defense", "artillery"])
	for c in range(1, cols.size() - 1):
		for id in by_col[c]:
			var r := rng.randf()
			# chance a node belongs to the enemy grows toward the capital; bases and outposts are scattered
			var enemy_bias := float(c) / (cols.size() - 1)
			var team := TEAM_ENEMY if rng.randf() < enemy_bias else TEAM_ALLY
			var first: bool = id == by_col[c][0]
			if c == 1 and (first or r < 0.35):
				_setup(id, "cluster", TEAM_ALLY, ["citadel", "heavydock", "defense"] if r < 0.5 else ["citadel", "heavydock", "miningdock"])
			elif c == cols.size() - 2 and (first or r < 0.35):
				_setup(id, "cluster", TEAM_ENEMY, ["citadel", "heavydock", "lab", "artillery"] if r < 0.5 else ["citadel", "heavydock", "defense"])
			elif c == 1 or c == cols.size() - 2:
				_setup(id, ["resource", "empty", "derelict"][rng.randi() % 3], "neutral", [])
			elif r < 0.16:
				_setup(id, "cluster", team, ["citadel", "heavydock", "defense"] if rng.randf() < 0.6 else ["citadel", "heavydock", "defense"])
			elif r < 0.32:
				_setup(id, "outpost", team, ["citadel", "outpost"])
			elif r < 0.7:
				_setup(id, "resource", "neutral", [])
			elif r < 0.88:
				_setup(id, "derelict", "neutral", [])
			elif r < 0.95:
				_setup(id, "nebula", "neutral", [])
			else:
				_setup(id, "empty", "neutral", [])
	# keep bases and outposts apart: in the middle columns, a base linked to another base becomes neutral
	for c in range(2, cols.size() - 2):
		for id in by_col[c]:
			var n: Dictionary = nodes[id]
			if n.owner == "neutral":
				continue
			for l in n.links:
				var m: Dictionary = nodes[l]
				if m.owner != "neutral" and l != home and l != capital:
					_setup(id, ["resource", "empty", "nebula", "derelict"][rng.randi() % 4], "neutral", [])
					break
	for n in nodes:
		n["hazard"] = "" if n.id == home or n.id == capital else _hazard_for(n)
	# two Rust Clan hideouts in open sectors of the middle columns
	var hide: Array = []
	for c in range(2, cols.size() - 2):
		for id in by_col[c]:
			if nodes[id].owner == "neutral":
				hide.append(id)
	hide.shuffle()
	for id in hide.slice(0, 2):
		nodes[id]["hideout"] = true
		nodes[id].kind = "hideout"
	# civilian colonies in a few open sectors: friendly, raided by everyone else
	var col_c: Array = nodes.filter(func(n): return n.owner == "neutral" and not n.get("hideout", false) and n.col >= 1 and n.col <= cols.size() - 2)
	col_c.shuffle()
	for n in col_c.slice(0, 3):
		n["colony"] = true
		n.kind = "colony"
	# enemy patrols hold some open sectors (more of them toward the capital); a few allied pickets too
	var patrol_pool := ["wasp", "lancer", "aegis", "falchion", "hornet", "vanguard"]
	for c in range(2, cols.size() - 1):
		for id in by_col[c]:
			if nodes[id].owner != "neutral":
				continue
			var roll := rng.randf()
			if c >= 3 and roll < 0.05 * c:
				var ps: Array = []
				for i in 2 + rng.randi() % 2:
					ps.append(patrol_pool[rng.randi() % patrol_pool.size()])
				_add_fleet(TEAM_ENEMY, id, ps, true)
			elif c <= 3 and roll > 0.8:
				_add_fleet(TEAM_ALLY, id, ["lancer", "aegis"], true)
	player.wing = [{"id": "lancer", "dmg": 0.0, "slot": 0}, {"id": "aegis", "dmg": 0.0, "slot": 3}]
	# the first expansion waits on the home station's board: the Concordia warps in when you accept it
	# opening fleets: a small allied patrol at home, an enemy raid group near the front
	visited[home] = true
	_reveal()
	_add_fleet(TEAM_ALLY, home, ["lancer", "aegis", "vanguard"], true)
	_add_fleet(TEAM_ENEMY, by_col[cols.size() - 2][0], ["wasp", "lancer", "aegis"], true)
	_add_fleet(TEAM_ENEMY, capital, ["vanguard", "prism", "aegis"], true)

func _link(a: int, b: int) -> void:
	if a == b or nodes[a].links.has(b):
		return
	nodes[a].links.append(b)
	nodes[b].links.append(a)

func _setup(id: int, kind: String, owner: String, structs: Array) -> void:
	var n: Dictionary = nodes[id]
	n.kind = kind
	n.owner = owner
	n.structs = []
	for s in structs:
		n.structs.append({"id": s, "hp": float(S_HP.get(s, 400))})

func _add_fleet(team: String, node: int, ships: Array, garrison := false) -> Dictionary:
	var f := {"id": next_fleet, "team": team, "node": node, "ships": [], "path": [], "goal": -1, "garrison": garrison}
	next_fleet += 1
	for s in ships:
		f.ships.append({"id": s, "dmg": 0.0})
	fleets.append(f)
	return f

# Fleet doctrine: points classify the force; templates determine believable composition.
const LIGHT_HULLS := ["wasp", "lancer", "aegis", "warden"]
const MEDIUM_HULLS := ["vanguard", "falchion", "tempest", "cinder", "pike", "harrier", "prism", "warden"]
const LARGE_HULLS := ["paladin", "bastion", "leviathan", "condor", "hive"]
const CAPITAL_HULLS := ["minotaur", "dominion", "tyrant", "halo", "heimdall"]
const FLEET_TIERS := {
	"Light Patrol": Vector2i(1, 6),
	"Patrol Squad": Vector2i(7, 14),
	"Small Fleet": Vector2i(15, 29),
	"Medium Fleet": Vector2i(30, 49),
	"Large Fleet": Vector2i(50, 79),
	"Extremely Large Fleet": Vector2i(80, 9999),
}

func fleet_points(ships: Array) -> int:
	var points := 0
	for ship in ships:
		var sid: String = str(ship.get("id", "")) if ship is Dictionary else str(ship)
		if not DB.U.has(sid):
			continue
		match DB.ship_class(sid):
			"light": points += 1
			"medium": points += 3
			"large": points += 9
			"capital": points += 15
	return points

func fleet_classification(ships: Array) -> String:
	var points := fleet_points(ships)
	for tier in FLEET_TIERS:
		var bounds: Vector2i = FLEET_TIERS[tier]
		if points >= bounds.x and points <= bounds.y:
			return tier
	return "Unclassified"

## A full campaign clash needs a Small Fleet (15 FP) or larger on BOTH sides.
## Smaller contacts still fight as patrol skirmishes; they do not get a major-clash set piece.
const MAJOR_CLASH_MIN_FP := 15

func engagement_type(ally_ships: Array, enemy_ships: Array) -> String:
	if ally_ships.is_empty() or enemy_ships.is_empty():
		return "none"
	if fleet_points(ally_ships) >= MAJOR_CLASH_MIN_FP and fleet_points(enemy_ships) >= MAJOR_CLASH_MIN_FP:
		return "clash"
	return "skirmish"

func _pick_hull(pool: Array) -> String:
	return str(pool[rng.randi_range(0, pool.size() - 1)])

## Composition templates keep capital ships protected and large hulls escorted.
## Templates are deliberately bounded to the point range of their named classification.
func generate_doctrine_fleet(tier: String) -> Array:
	var ships: Array = []
	match tier:
		"Light Patrol":
			if rng.randf() < 0.35:
				ships = [_pick_hull(MEDIUM_HULLS)]
				for i in rng.randi_range(1, 3): ships.append(_pick_hull(LIGHT_HULLS))
			else:
				for i in rng.randi_range(1, 4): ships.append(_pick_hull(LIGHT_HULLS))
		"Patrol Squad":
			if rng.randf() < 0.5:
				ships = [_pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in rng.randi_range(1, 2): ships.append(_pick_hull(LIGHT_HULLS))
			else:
				for i in 3: ships.append(_pick_hull(MEDIUM_HULLS))
				for i in 2: ships.append(_pick_hull(LIGHT_HULLS))
		"Small Fleet":
			var small_pattern := rng.randi_range(0, 2)
			if small_pattern == 0:
				ships = [_pick_hull(CAPITAL_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in 2: ships.append(_pick_hull(LIGHT_HULLS))
			elif small_pattern == 1:
				ships = [_pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in rng.randi_range(0, 5): ships.append(_pick_hull(LIGHT_HULLS))
			else:
				ships = [_pick_hull(LARGE_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(MEDIUM_HULLS)]
		"Medium Fleet":
			var medium_pattern := rng.randi_range(0, 2)
			if medium_pattern == 0:
				ships = [_pick_hull(CAPITAL_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in 4: ships.append(_pick_hull(LIGHT_HULLS))
			elif medium_pattern == 1:
				ships = [_pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in 3: ships.append(_pick_hull(LIGHT_HULLS))
			else:
				# Capital command ship, two large escorts, medium escorts for each large, light screen.
				ships = [_pick_hull(CAPITAL_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in 2: ships.append(_pick_hull(LIGHT_HULLS))
		"Large Fleet":
			if rng.randf() < 0.5:
				ships = [_pick_hull(CAPITAL_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS),
					_pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in 2: ships.append(_pick_hull(LIGHT_HULLS))
			else:
				ships = [_pick_hull(CAPITAL_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS),
					_pick_hull(CAPITAL_HULLS), _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS)]
				for i in 4: ships.append(_pick_hull(LIGHT_HULLS))
		"Extremely Large Fleet":
			for i in 3:
				ships.append(_pick_hull(CAPITAL_HULLS))
				ships.append(_pick_hull(LARGE_HULLS))
				ships.append(_pick_hull(MEDIUM_HULLS))
			for i in 6: ships.append(_pick_hull(LIGHT_HULLS))
		_:
			ships = [_pick_hull(LIGHT_HULLS)]
	return ships

## Keep a command hull and its minimum escort together when splitting a garrison.
func garrison_core_size(ships: Array) -> int:
	if ships.is_empty():
		return 0
	var lead: String = str(ships[0].get("id", "")) if ships[0] is Dictionary else str(ships[0])
	match (DB.ship_class(lead) if DB.U.has(lead) else "light"):
		"capital": return mini(3, ships.size())
		"large": return mini(2, ships.size())
		_: return 1

# ------------------------------------------------------------------ ship data helpers
static func ship_hp(id: String) -> float:
	var u: Dictionary = DB.U.get(id, {})
	return float(u.get("hp", 300)) + float(u.get("sh", 0))

static func ship_fire(id: String) -> float:
	return float(DB.COST.get(id, 150)) * 0.35

## Turns a shipyard needs, by class: light 1, medium 2, large 3, capital 6.
static func build_turns(id: String) -> int:
	return {"light": 1, "medium": 2, "large": 3, "capital": 6}[DB.ship_class(id)]

func fleet_power(f: Dictionary) -> float:
	var p := 0.0
	for s in f.ships:
		p += ship_fire(s.id)
	return p

## Battle size: sectors with structures are full siege lanes; open space with only fleets is a small arena.
const LANE_SIEGE := 1440.0
const LANE_ARENA := 1050.0
func lane_w(id: int) -> float:
	return 1150.0 if not nodes[id].structs.is_empty() else 1000.0

func lane(id: int) -> float:
	return LANE_SIEGE if not nodes[id].structs.is_empty() else LANE_ARENA

## Structures at a node that belong to `team` (a node can hold a forward base of the other side).
func side_structs(n: Dictionary, team: String) -> Array:
	return n.structs.filter(func(s): return s.get("team", n.owner) == team)

## Enemy ships known at a node (a red node can be a patrol in open space, not only a base).
func hostile_at(id: int) -> int:
	var c := 0
	for f in ships_at(TEAM_ENEMY, id):
		c += f.ships.size()
	return c

## Distress call from your sector: allied fleets in neighbouring sectors jump in to help (garrisons
## leave one ship behind), but enemy fleets next door may pick up the signal and come too.
## Returns {"ally": [ship lists], "enemy": [ship lists]}, or {} if already used this turn.
func distress() -> Dictionary:
	if distress_turn == turn:
		return {}
	distress_turn = turn
	var here: int = player.node
	var ordered := 0
	var enemy_ordered := 0
	var nearby_fleets: Array = fleets.duplicate()
	for l in nodes[here].links:
		for f in nearby_fleets:
			if f.node != l or f.ships.is_empty():
				continue
			if f.team == TEAM_ALLY and f.path.is_empty():
				# Keep at least one ship defending a friendly garrison.
				if f.garrison and nodes[l].owner == TEAM_ALLY and not side_structs(nodes[l], TEAM_ALLY).is_empty():
					if f.ships.size() < 2:
						continue
					var allied_held := garrison_core_size(f.ships)
					if f.ships.size() <= allied_held:
						continue
					var response := _add_fleet(TEAM_ALLY, l, [])
					response.ships = f.ships.slice(allied_held)
					f.ships = f.ships.slice(0, allied_held)
					_send(response, here)
				else:
					_send(f, here)
				ordered += 1
			elif f.team == TEAM_ENEMY:
				# Hostile forces can intercept the distress traffic too. Roaming fleets
				# are more likely to respond than a defended base garrison.
				var chance := 0.35 if f.garrison else 0.60
				if rng.randf() >= chance:
					continue
				if f.garrison and nodes[l].owner == TEAM_ENEMY and not side_structs(nodes[l], TEAM_ENEMY).is_empty():
					if f.ships.size() < 2:
						continue
					var hostile_held := garrison_core_size(f.ships)
					if f.ships.size() <= hostile_held:
						continue
					var hostile_response := _add_fleet(TEAM_ENEMY, l, [])
					hostile_response.ships = f.ships.slice(hostile_held)
					f.ships = f.ships.slice(0, hostile_held)
					_send(hostile_response, here)
				else:
					_send(f, here)
				enemy_ordered += 1
	if ordered > 0:
		_log("Distress call from %s: %d allied fleet%s ordered to move here. They will arrive by node on the next campaign turn." % [nodes[here].name, ordered, "" if ordered == 1 else "s"])
	else:
		_log("Distress call from %s: no allied fleets are close enough to respond." % nodes[here].name)
	if enemy_ordered > 0:
		_log("Hostile forces intercepted the distress signal: %d enemy fleet%s now moving toward %s." % [enemy_ordered, "" if enemy_ordered == 1 else "s", nodes[here].name])
	# Both responses remain strategic fleets and advance one connected node per turn.
	return {"ally": [], "enemy": [], "ordered": ordered, "ordered_enemy": enemy_ordered}

## During a live battle a fleet next door may jump in on its own (enemies hunting you, allies helping).
## Moves one fleet to your sector and returns its ships, or [].
func pull_neighbor(team: String) -> Array:
	var here: int = player.node
	var cands: Array = []
	for l in nodes[here].links:
		for f in ships_at(team, l):
			# a base's only garrison stays home
			if f.garrison and not side_structs(nodes[l], team).is_empty() and f.ships.size() < 3:
				continue
			cands.append(f)
	if cands.is_empty():
		return []
	var f: Dictionary = cands[rng.randi() % cands.size()]
	var g := _add_fleet(team, here, [])
	g.ships = f.ships
	f.ships = []
	fleets = fleets.filter(func(x): return not x.ships.is_empty())
	_log("%s fleet (%d ships) jumps into %s from next door." % ["An allied" if team == TEAM_ALLY else "An enemy", g.ships.size(), nodes[here].name])
	return g.ships

## Sector hazard by where the sector is in the solar system (and its kind).
func _hazard_for(n: Dictionary) -> String:
	var nm: String = n.name
	var r := rng.randf()
	if n.kind == "nebula":
		return "nebula"
	if n.kind == "derelict" and r < 0.6:
		return "mines"
	if ["Earth", "Luna", "Mars", "Phobos", "Deimos"].has(nm):
		return "flare" if r < 0.4 else ""
	if ["Ceres", "Vesta", "Pallas", "Hygiea", "Psyche"].has(nm):
		return "rocks" if r < 0.6 else ""
	if ["Jupiter", "Saturn", "Uranus", "Neptune"].has(nm):
		return "gravity" if r < 0.7 else ("ion" if r < 0.85 else "")
	if ["Titania", "Oberon", "Miranda", "Triton"].has(nm):
		return "ion" if r < 0.5 else ""
	if ["Io", "Europa", "Ganymede", "Callisto", "Titan", "Enceladus", "Rhea", "Iapetus", "Mimas"].has(nm):
		return ["rocks", "ion", "", ""][rng.randi() % 4]
	return "ion" if r < 0.25 else ""

## Allied bases sell modules and reserve squadrons.
func shop_here() -> bool:
	return not side_structs(nodes[player.node], TEAM_ALLY).is_empty()

func has_shipyard(node_id: int, team := TEAM_ALLY) -> bool:
	if node_id < 0 or node_id >= nodes.size():
		return false
	return side_structs(nodes[node_id], team).any(func(st): return DOCKS.has(st.id))

func node_name(id: int) -> String:
	return nodes[id].name

func ships_at(team: String, node: int) -> Array:
	return fleets.filter(func(f): return f.team == team and f.node == node and not f.ships.is_empty())

func dock_builds(n: Dictionary) -> Array:
	var out: Array = []
	for st in side_structs(n, n.owner):
		if DOCKS.has(st.id):
			for b in DOCK_BUILDS.get(st.id, []):
				if DB.U.has(b) and not out.has(b) and not DB.U[b].get("exp", 0):
					out.append(b)
	return out

func _log(t: String) -> void:
	log_lines.append(t)
	if log_lines.size() > 40:
		log_lines.pop_front()
	logged.emit(t)

func _path(from: int, to: int) -> Array:
	# BFS shortest path; returns nodes after `from` up to `to` (empty if unreachable)
	var prev := {from: -1}
	var q := [from]
	while not q.is_empty():
		var c: int = q.pop_front()
		if c == to:
			break
		for l in nodes[c].links:
			if not prev.has(l):
				prev[l] = c
				q.append(l)
	if not prev.has(to):
		return []
	var path: Array = []
	var c2: int = to
	while c2 != from:
		path.push_front(c2)
		c2 = prev[c2]
	return path

# ------------------------------------------------------------------ player actions
func _reveal() -> void:
	for id in visited.keys():
		known[id] = true
		for l in nodes[id].links:
			known[l] = true

## Historical discoveries are stored separately from live tactical sensor coverage.
## Contact counts for the selected sector. The UI should only expose these for jumpable sectors
## when normal fog-of-war intel has not revealed the node yet.
func sensor_contacts(id: int) -> Dictionary:
	var contacts := {"ally": 0, "enemy": 0}
	for team in [TEAM_ALLY, TEAM_ENEMY]:
		for f in ships_at(team, id):
			contacts[team] += f.ships.size()
	return contacts

func is_known(id: int) -> bool:
	# Historical discovery is retained for campaign logic and mission progression.
	if id < 0 or id >= nodes.size():
		return false
	if known.has(id) or nodes[id].owner == TEAM_ALLY:
		return true
	for f in fleets:
		if f.team != TEAM_ENEMY or int(f.get("goal", -1)) < 0:
			continue
		if nodes[int(f.goal)].owner == TEAM_ALLY and (id == f.node or id == f.goal or f.path.has(id)):
			return true
	return false

## Current tactical sensor coverage: the player and every allied fleet/base provide one node of range.
## Historical visits and enemy strategic routes never override this live visibility boundary.
func is_visible(id: int) -> bool:
	if id < 0 or id >= nodes.size():
		return false
	var sources := {}
	sources[int(player.node)] = true
	for n in nodes:
		if n.owner == TEAM_ALLY or not side_structs(n, TEAM_ALLY).is_empty():
			sources[int(n.id)] = true
	for f in fleets:
		if f.team == TEAM_ALLY and not f.ships.is_empty():
			sources[int(f.node)] = true
	for source in sources.keys():
		if int(source) == id or nodes[int(source)].links.has(id):
			return true
	return false

## Purchase one reserve squadron at an allied station with a functioning shipyard.
func buy_reserve_squad(index: int) -> String:
	if index < 0 or index >= RESERVE_SQUADRONS.size():
		return "Unknown reserve squadron"
	if not has_shipyard(player.node, TEAM_ALLY):
		return "An allied shipyard is required"
	if not reserve_squad.is_empty():
		return "A reserve squadron is already staged"
	var spec: Dictionary = RESERVE_SQUADRONS[index]
	if credits < int(spec.cost):
		return "Not enough credits"
	credits -= int(spec.cost)
	reserve_squad = {"name": spec.name, "ships": spec.ships.duplicate(true), "bought_at": player.node}
	_log("%s purchased at %s. Assign its arrival point on the starmap before your next jump." % [spec.name, nodes[player.node].name])
	return ""

## Convert the staged reserve into a strategic allied fleet at the destination.
## It is added after jump-turn resolution so it cannot move before its planned arrival.
func deploy_reserve_squad(node_id: int, at: Vector2) -> void:
	if reserve_squad.is_empty() or node_id < 0 or node_id >= nodes.size():
		return
	var f := _add_fleet(TEAM_ALLY, node_id, reserve_squad.ships)
	f["reserve_deploy"] = true
	f["reserve_drop_at"] = at
	f.garrison = false
	_log("%s deployed with your arrival at %s." % [str(reserve_squad.get("name", "Reserve squadron")), nodes[node_id].name])
	reserve_squad = {}

## You can jump one sector (1 turn) or two sectors away (2 turns).
func can_jump(to: int) -> bool:
	return over == "" and to != player.node and jump_turns(to) <= 2

func jump_turns(to: int) -> int:
	var d := _path(player.node, to).size()
	return d if d > 0 else 99

func jump(to: int) -> void:
	if not can_jump(to):
		return
	var hops := jump_turns(to)
	player.node = to
	visited[to] = true
	_reveal()
	_log("You jump to %s%s." % [nodes[to].name, " (2 turns in hyperspace)" if hops == 2 else ""])
	end_turn()
	if hops == 2 and over == "":
		end_turn()

func wait() -> void:
	if over == "":
		_log("You hold position at %s." % nodes[player.node].name)
		end_turn()

## Recruit a wingman at an allied shipyard where you are: costs credits, takes build_turns turns.
func recruit(ship: String) -> String:
	var n: Dictionary = nodes[player.node]
	if n.owner != TEAM_ALLY or not dock_builds(n).has(ship):
		return "No allied shipyard here builds that"
	if n.queue.any(func(q): return q.for == "player"):
		return "This shipyard is already building a ship for you"
	var cost: int = DB.COST.get(ship, 150)
	if credits < cost:
		return "Not enough credits"
	credits -= cost
	n.queue.push_front({"ship": ship, "left": build_turns(ship), "for": "player"})
	_log("Ordered a %s at %s: ready in %d turn%s." % [DB.ships[ship].name, n.name, build_turns(ship), "" if build_turns(ship) == 1 else "s"])
	return ""

## Build a structure at a node you hold (the ally AI then uses it).
func build(sid: String) -> String:
	var n: Dictionary = nodes[player.node]
	if n.owner != TEAM_ALLY:
		return "You can only build at allied nodes"
	if n.structs.size() >= 6:
		return "No room for more structures here"
	var cost: int = int(DB.COST.get(sid, 250)) if typeof(DB.COST.get(sid, 250)) != TYPE_STRING else 250
	if credits < cost:
		return "Not enough credits"
	credits -= cost
	n.structs.append({"id": sid, "hp": float(S_HP.get(sid, 400))})
	_log("Built a %s at %s." % [DB.stations[sid].name, n.name])
	return ""

# ------------------------------------------------------------------ turn resolution
func end_turn() -> void:
	if over != "":
		return
	_ai_orders()
	_nemesis()
	_old_ones_orders()
	_hunt()
	_pirate_raids()
	_mcvs()
	_grow_bases()
	_enemy_research()
	_reinforce_borders()
	_move_fleets()
	_battles()
	_pirate_fights()
	_old_ones_siege()
	_production()
	_economy()
	_check_end()
	Missions.tick(self)
	turn += 1
	if phase() != last_phase:
		last_phase = phase()
		news.append([["", "THE WAR ESCALATES: HEAVIER SHIPS JOIN THE FIGHT", "ALL-OUT WAR: CAPITAL SHIPS ON BOTH SIDES"][last_phase], Color("#ffc861")])
		_log(["", "Mid game: the war escalates.", "Late game: all-out war."][last_phase])
	if over == "" and (turn % ARMADA_EVERY) == ARMADA_EVERY - 1:
		_log("Warning: an enemy armada musters at the capital. It sails next turn.")
	if over == "" and turn == FINAL_PUSH - 1:
		_log("Both sides prepare a final push: from next turn, armadas strike the enemy core directly.")

func _ai_orders() -> void:
	# garrisons strong enough go on the attack: enemies hit the nearest allied node, allies besiege the
	# nearest enemy node. An armada leaves the capital every ARMADA_EVERY turns.
	if turn % ARMADA_EVERY == 0 and nodes[capital].owner == TEAM_ENEMY and armada_skip > 0:
		armada_skip -= 1
		_log("Sabotage holds the enemy armada at the capital this time.")
	elif turn % ARMADA_EVERY == 0 and nodes[capital].owner == TEAM_ENEMY:
		var enemy_tier := "Small Fleet" if turn < 10 else ("Medium Fleet" if turn < 18 else ("Large Fleet" if turn < 26 else "Extremely Large Fleet"))
		var ships: Array = generate_doctrine_fleet(enemy_tier)
		var a := _add_fleet(TEAM_ENEMY, capital, ships)
		var late := turn >= FINAL_PUSH
		var target := home if late else _nearest(capital, TEAM_ALLY)
		if target >= 0:
			a.goal = target
			# Plot the full route immediately so allied sensors can reveal the invasion corridor.
			a.path = _path(capital, target)
			a["muster_until"] = turn + 1
			known[capital] = true
			_log("Enemy %s assembling at %s: %d ships / %d FP. Sensors track its route toward %s; departure in one turn." % [enemy_tier.to_lower(), nodes[capital].name, ships.size(), fleet_points(ships), nodes[target].name])
			news.append(["%s MUSTERING AT %s · %d FP" % [enemy_tier.to_upper(), nodes[capital].name.to_upper(), fleet_points(ships)], Color("#d8323c")])
	# allied counter-offensive, a little smaller than the enemy armada, so both sides keep pressing
	if turn % ARMADA_EVERY == 3 and nodes[home].owner == TEAM_ALLY:
		var allied_tier := "Patrol Squad" if turn < 8 else ("Small Fleet" if turn < 15 else ("Medium Fleet" if turn < 23 else "Large Fleet"))
		var aships: Array = generate_doctrine_fleet(allied_tier)
		var tgt := capital if turn >= FINAL_PUSH else _nearest(home, TEAM_ENEMY)
		if tgt >= 0:
			var af := _add_fleet(TEAM_ALLY, home, aships)
			_send(af, tgt)
			_log("An allied %s (%d ships / %d FP) launches from home toward %s." % [allied_tier.to_lower(), aships.size(), fleet_points(aships), nodes[tgt].name])
	for f in fleets:
		if not f.garrison or f.ships.size() < 4:
			continue
		var foe := TEAM_ALLY if f.team == TEAM_ENEMY else TEAM_ENEMY
		var target := _nearest(f.node, foe)
		if target < 0:
			continue
		var held := garrison_core_size(f.ships)
		if f.ships.size() <= held + 1:
			continue
		var keep: Array = f.ships.slice(0, held)
		var go := _add_fleet(f.team, f.node, [])
		go.ships = f.ships.slice(held)
		f.ships = keep
		_send(go, target)
		if f.team == TEAM_ALLY:
			_log("Allied fleet (%d ships) sets out to besiege %s." % [go.ships.size(), nodes[target].name])
		else:
			_log("Enemy fleet (%d ships) moves on %s." % [go.ships.size(), nodes[target].name])

## Concordia MCVs: how sectors are conquered. Each side's core turns one out every 8 turns; the enemy sends
## its own to the nearest open sector with an escort, the alliance's waits at home for you to escort it
## (or, after three idle turns, sets out on its own). An MCV that reaches an open sector unopposed deploys.
func _mcvs() -> void:
	if turn % 8 == 5 and nodes[capital].owner == TEAM_ENEMY:
		var t := _open_sector(capital)
		if t >= 0:
			var e := _add_fleet(TEAM_ENEMY, capital, ["concordia", "vanguard", "lancer"])
			e["mcv"] = true
			_send(e, t)
			_log("An enemy construction ship sets out to claim %s." % nodes[t].name)
	for f in fleets:
		if not f.get("mcv", false) or f.ships.is_empty():
			continue
		if f.team == TEAM_ALLY and f.path.is_empty() and f.node == home:
			f["idle"] = int(f.get("idle", 0)) + 1
			if f.idle >= 3:
				var t2 := _open_sector(home)
				if t2 >= 0:
					_send(f, t2)
					_log("The waiting Concordia sets out for %s on its own." % nodes[t2].name)
		if not f.path.is_empty() or (live and f.node == player.node):
			continue
		var n: Dictionary = nodes[f.node]
		var foe := TEAM_ALLY if f.team == TEAM_ENEMY else TEAM_ENEMY
		if n.owner == "neutral" and not n.get("hideout", false) and ships_at(foe, n.id).is_empty() and ships_at(TEAM_PIRATE, n.id).is_empty():
			_deploy(f, n)

func _open_sector(from: int) -> int:
	var best := -1
	var bl := 99
	for n in nodes:
		if n.owner != "neutral" or n.get("hideout", false):
			continue
		var d := _path(from, n.id).size()
		if d > 0 and d < bl:
			bl = d
			best = n.id
	return best

func _deploy(f: Dictionary, n: Dictionary) -> void:
	for s in f.ships:
		if s.id == "concordia":
			f.ships.erase(s)
			break
	f.erase("mcv")
	f.garrison = true
	n.owner = f.team
	n.structs = [{"id": "citadel", "hp": float(S_HP.citadel)}]
	if n.kind == "empty" or n.kind == "derelict":
		n.kind = "outpost"
	_log("%s Citadel deployed at %s." % ["An allied" if f.team == TEAM_ALLY else "An enemy", n.name])
	if f.team == TEAM_ALLY:
		expansion_done()

## Every allied expansion frees the yards at home to send out the next Concordia with its escort.
func expansion_done() -> void:
	if nodes[home].owner != TEAM_ALLY:
		return
	expand_ready = true
	offers.erase(home)   # repost the board so the next expansion shows up
	_log("Expansion secured. A new Concordia is ready: take the expansion mission at %s's station." % nodes[home].name)
	news.append(["NEW EXPANSION MISSION AT %s" % nodes[home].name.to_upper(), Color("#5be08a")])

## Select an allied commander not already assigned to a fleet in this campaign.
func _unique_ally_name(rank := "Captain") -> String:
	var used := {}
	for f in fleets:
		for ship in f.ships:
			var existing: String = str(ship.get("ace", ""))
			for candidate in Sim.ALLY_NAMES:
				if existing.ends_with(candidate):
					used[candidate] = true
	for ship in player.get("wing", []):
		var wing_existing: String = str(ship.get("ace", ""))
		for candidate in Sim.ALLY_NAMES:
			if wing_existing.ends_with(candidate):
				used[candidate] = true
	var available: Array = Sim.ALLY_NAMES.filter(func(candidate): return not used.has(candidate))
	if available.is_empty():
		available = Sim.ALLY_NAMES
	return "%s %s" % [rank, available[rng.randi() % available.size()]]

## Launch the Concordia task group for an accepted expansion mission.
func launch_concordia(target: int) -> Dictionary:
	var tg := _add_fleet(TEAM_ALLY, home, ["concordia", "aegis", "lancer", "vanguard"])
	tg["mcv"] = true
	tg.ships[0]["ace"] = _unique_ally_name("Commander")
	_send(tg, target)
	expand_ready = false
	_log("The Concordia task group launches from %s for %s." % [nodes[home].name, nodes[target].name])
	return tg

## Targets a station can send a requested fleet at: known enemy bases (siege) or enemy fleets (attack), nearest first.
func request_targets(from: int, kind: String) -> Array:
	var out: Array = []
	for n in nodes:
		if not is_visible(n.id) or n.id == from:
			continue
		var ok: bool = (n.owner == TEAM_ENEMY and not side_structs(n, TEAM_ENEMY).is_empty()) if kind == "siege" else not ships_at(TEAM_ENEMY, n.id).is_empty()
		var d := _path(from, n.id).size()
		if ok and d > 0 and d <= 5:
			out.append([d, n.id])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.slice(0, 3).map(func(x): return x[1])

func request_cooldown(from: int) -> int:
	return maxi(0, 4 - (turn - int(req_turn.get(from, -99))))

## Send a strike or siege fleet from an allied station. Paid in salvage by the caller.
func request_fleet(from: int, kind: String, target: int) -> Dictionary:
	var f := _add_fleet(TEAM_ALLY, from, REQUESTS[kind].ships)
	f["req"] = kind
	f.ships[0]["ace"] = _unique_ally_name("Captain")
	f.goal = target
	_send(f, target)
	req_turn[from] = turn
	_log("%s launched from %s against %s." % [REQUESTS[kind].name, nodes[from].name, nodes[target].name])
	return f

## Paid warp-in support: an allied fleet created in your sector (it fights here, then acts on its own).
func request_support(i: int) -> Dictionary:
	var f := _add_fleet(TEAM_ALLY, player.node, SUPPORT[i].ships)
	f["support"] = true
	if i >= 1:
		f.ships[0]["ace"] = _unique_ally_name("Captain")
	return f

## The enemy researches on its own; each lab it holds speeds that up. Sabotage missions set it back.
func _enemy_research() -> void:
	var labs := 0
	for n in nodes:
		labs += side_structs(n, TEAM_ENEMY).filter(func(s): return s.id == "lab").size()
	enemy_tech_t -= 1 + mini(2, int(labs / 2.0))
	if enemy_tech_t > 0:
		return
	enemy_tech_t = 7
	var opts: Array = DB.upgrades.filter(func(u): return u.id != "t3" and not enemy_ups.has(u.id))
	if opts.is_empty():
		return
	var up: Dictionary = opts[rng.randi() % opts.size()]
	enemy_ups[up.id] = true
	_log("Enemy research complete: %s." % up.name)
	news.append(["ENEMY RESEARCH: %s" % str(up.name).to_upper(), Color("#d8323c")])

## Research you buy at an allied Citadel with research points (from missions). Applies to you and your allies.
static func rp_cost(id: String) -> int:
	var u: Dictionary = DB.upg.get(id, {})
	var c: int = int(u.get("cost", 200))
	return 1 if c < 200 else (2 if c < 300 else 3)

func research(id: String) -> String:
	if ups.has(id):
		return "Already researched"
	var cost := rp_cost(id)
	if rp < cost:
		return "Need %d research points" % cost
	rp -= cost
	ups[id] = true
	_log("Research complete: %s." % DB.upg[id].name)
	return ""

## Both sides build up their claimed sectors over time (a structure every 3 turns while there's room).
func _grow_bases() -> void:
	if turn % 3 != 0:
		return
	for n in nodes:
		if n.owner == "neutral" or (live and n.id == player.node) or n.siege > 0:
			continue
		var own: Array = side_structs(n, n.owner)
		if own.size() >= 5 or not own.any(func(s): return s.id == "citadel" or s.id == "flagship") and n.kind != "home":
			continue
		var opts: Array = ["defense", "heavydock", "capyard"] if n.owner == TEAM_ALLY else ["defense", "heavydock", "capyard", "artillery", "lab"]
		if not own.any(func(s): return DOCKS.has(s.id)):
			opts = ["heavydock"]
		var sid: String = opts[rng.randi() % opts.size()]
		n.structs.append({"id": sid, "hp": float(S_HP.get(sid, 400))})

## A fleet's intent in a few words: deploying, sieging, attacking, reinforcing, hunting, holding.
func intent(f: Dictionary) -> String:
	if int(f.get("muster_until", -1)) >= turn:
		return "muster"
	if f.get("mcv", false):
		return "deploy" if f.path.is_empty() else "escort"
	if f.get("nemesis", false):
		return "hunt"
	if f.path.is_empty():
		return "hold"
	var g: Dictionary = nodes[f.goal] if f.get("goal", -1) >= 0 else nodes[f.path[-1]]
	var foe := TEAM_ENEMY if f.team == TEAM_ALLY else TEAM_ALLY
	if g.owner == foe and not g.structs.is_empty():
		return "siege"
	if not ships_at(foe, g.id).is_empty():
		return "attack"
	return "reinforce" if g.owner == f.team else "move"

func intent_text(f: Dictionary) -> String:
	var goal: int = f.goal if f.get("goal", -1) >= 0 else (f.path[-1] if not f.path.is_empty() else f.node)
	var nm: String = nodes[goal].name
	var turns: int = f.path.size()
	match intent(f):
		"muster": return "Assembling at %s for an advance toward %s (departs next turn)" % [nodes[f.node].name, nm]
		"deploy": return "Deploying a Citadel at %s" % nodes[f.node].name
		"escort": return "Taking the Concordia to %s (%d turn%s)" % [nm, turns, "" if turns == 1 else "s"]
		"siege": return "Besieging %s (%d turn%s away)" % [nm, turns, "" if turns == 1 else "s"]
		"attack": return "Attacking the fleet at %s" % nm
		"reinforce": return "Reinforcing %s" % nm
		"hunt": return "Hunting you"
		"move": return "Moving to %s" % nm
	return "Holding at %s" % nodes[f.node].name

## 0 early, 1 mid, 2 late: the director and the waves scale with it.
func phase() -> int:
	return 0 if turn < 6 else (1 if turn < 14 else 2)

## Mid game: an enemy commander on a capital ship starts hunting you, sector by sector.
func _nemesis() -> void:
	if nemesis == "" and turn >= 10 and nodes[capital].owner == TEAM_ENEMY:
		nemesis = NEMESIS_NAMES[rng.randi() % NEMESIS_NAMES.size()]
		var nemesis_group := ["dominion", _pick_hull(LARGE_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(MEDIUM_HULLS), _pick_hull(LIGHT_HULLS), _pick_hull(LIGHT_HULLS)]
		var f := _add_fleet(TEAM_ENEMY, capital, nemesis_group)
		f.ships[0]["ace"] = nemesis
		f["nemesis"] = true
		news.append(["NEMESIS: %s IS HUNTING YOU" % nemesis.to_upper(), Color("#d8323c")])
		_log("%s leaves the capital to hunt you down." % nemesis)
	if nemesis != "" and not nemesis_dead and aces_killed.has(nemesis):
		nemesis_dead = true
		salvage += 300
		tech += 3
		news.append(["NEMESIS DESTROYED: %s" % nemesis.to_upper(), Color("#2fa86a")])
	for f in fleets:
		if f.get("nemesis", false) and f.node != player.node:
			f.path = _path(f.node, player.node)
			f.goal = player.node
			f.garrison = false

func nemesis_fleet():
	for f in fleets:
		if f.get("nemesis", false) and not f.ships.is_empty():
			return f
	return null

## Old Ones: a terror rift opens in mid game; every 8 turns an Old One crawls out (one at a time) and drifts
## to the nearest sector with structures, friend or foe, to tear it apart.
func _old_ones_orders() -> void:
	var maxc: int = 0
	for n in nodes:
		maxc = maxi(maxc, n.col)
	if not rift_opened and rift_plan < 0 and turn >= 10:
		# rifts tear open mostly in the middle of the system
		var cands: Array = nodes.filter(func(n): return n.owner == "neutral" and not n.get("hideout", false) and not n.get("colony", false) and n.id != home and n.id != capital and n.col >= 2 and n.col <= maxc - 2)
		if cands.is_empty():
			cands = nodes.filter(func(n): return n.owner == "neutral" and n.id != home and n.id != capital)
		if not cands.is_empty():
			rift_plan = cands[rng.randi() % cands.size()].id
			known[rift_plan] = true
			news.append(["TERROR RIFT FORMING AT %s: OPENS IN 2 TURNS" % nodes[rift_plan].name.to_upper(), Color("#d070ff")])
			_log("Sensors detect a terror rift forming at %s." % nodes[rift_plan].name)
	if not rift_opened and rift_plan >= 0 and turn >= 12:
		if true:
			var rn: Dictionary = nodes[rift_plan]
			rift_opened = true
			rn["rift"] = true
			rn.kind = "rift"
			known[rn.id] = true
			news.append(["TERROR RIFT OPENED AT %s" % rn.name.to_upper(), Color("#d070ff")])
			_log("A terror rift tears open at %s." % rn.name)
			var m := Missions.make(self, "rift", rn.id)
			if not m.is_empty():
				missions.append(m)
	var rift := -1
	for n in nodes:
		if n.get("rift", false):
			rift = n.id
	if rift >= 0 and ships_at(TEAM_OLD, -1).is_empty() and fleets.filter(func(f): return f.team == TEAM_OLD).is_empty() and turn - old_spawn_turn >= 8:
		old_spawn_turn = turn
		_add_fleet(TEAM_OLD, rift, ["kraken"])
		news.append(["AN OLD ONE EMERGES FROM THE RIFT", Color("#d070ff")])
		_log("An Old One crawls out of the rift at %s." % nodes[rift].name)
	for f in fleets:
		if f.team != TEAM_OLD or f.ships.is_empty():
			continue
		var here: Dictionary = nodes[f.node]
		if not here.structs.is_empty() and not here.get("rift", false):
			f.path = []
			continue
		if f.path.is_empty():
			var best := -1
			var bl := 99
			for n in nodes:
				if n.structs.is_empty() or n.get("rift", false) or n.id == home or n.id == capital:
					continue
				var dd := _path(f.node, n.id).size()
				if dd > 0 and dd < bl:
					bl = dd
					best = n.id
			if best >= 0:
				f.goal = best
				f.path = _path(f.node, best)
				if f.get("warned", -1) != best:
					f["warned"] = best
					news.append(["OLD ONE WILL STRIKE %s IN %d TURN%s" % [nodes[best].name.to_upper(), f.path.size(), "" if f.path.size() == 1 else "S"], Color("#d070ff")])
					_log("The Old One turns toward %s; it arrives in %d turns." % [nodes[best].name, f.path.size()])

func _old_ones_siege() -> void:
	for f in fleets.duplicate():
		if f.team != TEAM_OLD or f.ships.is_empty() or (live and f.node == player.node):
			continue
		var n: Dictionary = nodes[f.node]
		if n.structs.is_empty() or n.id == home or n.id == capital:
			continue
		for s in n.structs:
			s.hp -= 900.0 / n.structs.size()
		n.structs = n.structs.filter(func(s): return s.hp > 0.0)
		n.siege = 2
		for side in [TEAM_ALLY, TEAM_ENEMY, TEAM_PIRATE]:
			var sf: Array = ships_at(side, n.id)
			if sf.is_empty():
				continue
			_deal(_side_fire([f], []) * 0.5, sf, [], false, [])
			_deal(_side_fire(sf, []), [f], [], false, [])
		if n.structs.is_empty():
			n.owner = "neutral"
			n.kind = "corrupted"
			n.queue = []
			news.append(["%s HAS BEEN CORRUPTED BY AN OLD ONE" % n.name.to_upper(), Color("#d070ff")])
			_log("%s is torn apart and corrupted by an Old One." % n.name)
	fleets = fleets.filter(func(f): return not f.ships.is_empty())

## Hunting: idle fleets that spot a foe within two jumps go after it (the enemy also hunts your ship).
func _hunt() -> void:
	for f in fleets:
		if f.ships.is_empty() or f.team == TEAM_PIRATE or f.team == TEAM_OLD or f.has("rescue") or f.has("nemesis") or not f.path.is_empty():
			continue
		var here: Dictionary = nodes[f.node]
		if f.garrison and here.owner == f.team and not side_structs(here, f.team).is_empty():
			continue   # base garrisons stay home
		var foe := TEAM_ALLY if f.team == TEAM_ENEMY else TEAM_ENEMY
		var best := -1
		var bd := 3
		for n in nodes:
			var seen: bool = not ships_at(foe, n.id).is_empty() or (f.team == TEAM_ENEMY and player.node == n.id)
			if not seen or n.id == f.node:
				continue
			var d := _path(f.node, n.id).size()
			if d > 0 and d < bd:
				bd = d
				best = n.id
		if best >= 0:
			_send(f, best)

## Rust Clans: every few turns each hideout sends a raid that travels the map; raiders that found nothing
## head back home.
func _pirate_raids() -> void:
	for n in nodes:
		if not n.get("hideout", false) or (turn % 5) != 2:
			continue
		var cands: Array = []
		for m in nodes:
			var d := _path(n.id, m.id).size()
			if d >= 1 and d <= 3 and m.id != capital and m.id != home:
				cands.append(m.id)
		if cands.is_empty():
			continue
		var ships: Array = ["gnat", "gnat", "jackal", ["magpie", "torch"][rng.randi() % 2]]
		if rng.randf() < 0.3:
			ships.append("scrapmother")
		var f := _add_fleet(TEAM_PIRATE, n.id, ships)
		var tgt: int = cands[rng.randi() % cands.size()]
		_send(f, tgt)
		_log("A Rust Clan raid (%d ships) leaves %s for %s." % [ships.size(), n.name, nodes[tgt].name])
	for f in fleets:
		if f.team != TEAM_PIRATE or not f.path.is_empty() or nodes[f.node].get("hideout", false):
			continue
		f["wait"] = int(f.get("wait", 0)) + 1
		if f.wait >= 2:
			var back := -1
			var bl := 99
			for n in nodes:
				if n.get("hideout", false):
					var d := _path(f.node, n.id).size()
					if d > 0 and d < bl:
						bl = d
						back = n.id
			if back >= 0:
				_send(f, back)
				f.wait = 0

## Pirates fight whoever they find (both sides), a couple of exchanges per turn.
func _pirate_fights() -> void:
	for n in nodes:
		if live and n.id == player.node:
			continue
		for side in [TEAM_ALLY, TEAM_ENEMY]:
			var pf: Array = ships_at(TEAM_PIRATE, n.id)
			if pf.is_empty():
				break
			var sf: Array = ships_at(side, n.id)
			var st: Array = side_structs(n, side)
			if sf.is_empty() and st.is_empty():
				continue
			for r in 2:
				var a := _side_fire(pf, [])
				var b := _side_fire(sf, st)
				if a <= 0.0 or b <= 0.0:
					break
				_deal(b * rng.randf_range(0.85, 1.15), pf, [], false, [])
				_deal(a * rng.randf_range(0.85, 1.15), sf, st, false, [])
			n.structs = n.structs.filter(func(s): return s.hp > 0.0)
			n.siege = 2

## Border reinforcement: each side finds its most threatened node (an enemy fleet headed there, or bordering
## enemy ground) and every other turn fortifies it with a defense platform and sends spare garrison ships.
func _reinforce_borders() -> void:
	for team in [TEAM_ALLY, TEAM_ENEMY]:
		var foe := TEAM_ENEMY if team == TEAM_ALLY else TEAM_ALLY
		var best := -1
		var bs := 0.0
		for n in nodes:
			if n.owner != team:
				continue
			var threat := 0.0
			for f in fleets:
				if f.team == foe and (f.goal == n.id or (not f.path.is_empty() and f.path[0] == n.id)):
					threat += fleet_power(f) * 2.0
			if threat > bs:
				bs = threat
				best = n.id
		if best < 0:
			continue
		var b: Dictionary = nodes[best]
		if turn % 3 == 0 and b.structs.size() < 4:
			b.structs.append({"id": "defense", "hp": float(S_HP.defense)})
			if team == TEAM_ALLY:
				_log("Allies fortify %s with a defense platform." % b.name)
		# spare garrison ships from safe nodes move to the threatened border
		for f in fleets:
			if f.team != team or not f.garrison or f.node == best or f.ships.size() < 3:
				continue
			var safe := true
			for l in nodes[f.node].links:
				if nodes[l].owner == foe:
					safe = false
			if not safe:
				continue
			var held := garrison_core_size(f.ships)
			if f.ships.size() <= held + 1:
				continue
			var go := _add_fleet(team, f.node, [])
			go.ships = f.ships.slice(held)
			f.ships = f.ships.slice(0, held)
			_send(go, best)
			if team == TEAM_ALLY:
				_log("Allied reinforcements (%d ships) head for %s." % [go.ships.size(), b.name])
			break

func _nearest(from: int, owner: String) -> int:
	var best := -1
	var bl := 999
	for n in nodes:
		if n.owner == owner and n.id != from:
			var p := _path(from, n.id)
			if not p.is_empty() and p.size() < bl:
				bl = p.size()
				best = n.id
	return best

func _send(f: Dictionary, target: int) -> void:
	f.goal = target
	f.path = _path(f.node, target)
	f.garrison = false

func _move_fleets() -> void:
	for f in fleets:
		if f.garrison:
			continue
		# Mustering fleets are visible on the starmap before they begin their node-to-node march.
		var muster_until: int = int(f.get("muster_until", -1))
		if muster_until > turn:
			continue
		if muster_until >= 0:
			if f.path.is_empty() and int(f.get("goal", -1)) >= 0:
				f.path = _path(f.node, f.goal)
			# Clear the muster state even when its route was precomputed during assembly.
			f.erase("muster_until")
		if f.path.is_empty():
			continue
		# a fleet besieging a node stays until it falls
		var here: Dictionary = nodes[f.node]
		var foe := TEAM_ALLY if f.team == TEAM_ENEMY else TEAM_ENEMY
		if here.owner == foe and not here.structs.is_empty():
			continue
		f.node = f.path.pop_front()
	# fleets that reached their goal and took it become its garrison
	for f in fleets:
		# A task force assembling at its origin is not a garrison; keep it eligible to depart.
		if not f.garrison and int(f.get("muster_until", -1)) < 0 and f.path.is_empty() and nodes[f.node].owner == f.team and not f.get("mcv", false):
			f.garrison = true
	# merge garrisons of the same team on the same node
	for f in fleets:
		if f.ships.is_empty() or not f.garrison or f.get("mcv", false):
			continue
		for g in fleets:
			if g != f and g.garrison and not g.get("mcv", false) and g.team == f.team and g.node == f.node and not g.ships.is_empty():
				f.ships.append_array(g.ships)
				g.ships = []
	fleets = fleets.filter(func(f): return not f.ships.is_empty())

func _battles() -> void:
	for n in nodes:
		n.siege = maxi(0, n.siege - 1)
		if live and n.id == player.node:
			continue
		var ally_f: Array = ships_at(TEAM_ALLY, n.id)
		var enemy_f: Array = ships_at(TEAM_ENEMY, n.id)
		var you: bool = player.node == n.id
		var ally_here: bool = not ally_f.is_empty() or you or not side_structs(n, TEAM_ALLY).is_empty()
		var enemy_here: bool = not enemy_f.is_empty() or not side_structs(n, TEAM_ENEMY).is_empty()
		if not (ally_here and enemy_here):
			continue
		if ally_f.is_empty() and not you and enemy_f.is_empty():
			continue   # structures alone don't fight structures
		_fight(n, ally_f, enemy_f, you)

## Three exchange rounds per turn: a strong base can hold out for several turns (a siege).
func _fight(n: Dictionary, ally_f: Array, enemy_f: Array, you: bool) -> void:
	var a_st: Array = side_structs(n, TEAM_ALLY)
	var e_st: Array = side_structs(n, TEAM_ENEMY)
	var killed_value := 0.0
	var lost: Array = []
	for round_i in 3:
		var a_fire := _side_fire(ally_f, a_st) + (CAPTAIN_FIRE + _wing_fire() if you else 0.0)
		var e_fire := _side_fire(enemy_f, e_st)
		if a_fire <= 0.0 or e_fire <= 0.0:
			break
		killed_value += _deal(e_fire * rng.randf_range(0.85, 1.15), enemy_f, e_st, false, [])
		_deal(a_fire * rng.randf_range(0.85, 1.15), ally_f, a_st, you, lost)
		if over != "":
			return
	n.structs = n.structs.filter(func(s): return s.hp > 0.0)
	n.siege = 2
	var tag := " (you fought here)" if you else ""
	if not a_st.is_empty() or not e_st.is_empty():
		_log("Siege at %s%s: %d structure%s standing." % [n.name, tag, n.structs.size(), "" if n.structs.size() == 1 else "s"])
	else:
		var ally_ships: Array = []
		var enemy_ships: Array = []
		for fleet in ally_f: ally_ships.append_array(fleet.ships)
		for fleet in enemy_f: enemy_ships.append_array(fleet.ships)
		if engagement_type(ally_ships, enemy_ships) == "clash":
			_log("Major fleet clash at %s%s · %d vs %d FP." % [n.name, tag, fleet_points(ally_ships), fleet_points(enemy_ships)])
		else:
			_log("Patrol skirmish at %s%s · %d vs %d FP." % [n.name, tag, fleet_points(ally_ships), fleet_points(enemy_ships)])
	if you and killed_value > 0.0:
		var got := int(killed_value * 0.25)
		salvage += got
		_log("Salvage recovered: +%d." % got)
	for w in lost:
		_log("Your %s was destroyed." % DB.ships[w].name)
	# a node whose owner's structures are gone changes hands (a forward base of the other side takes over)
	var rest: Array = side_structs(n, TEAM_ENEMY if n.owner == TEAM_ALLY else TEAM_ALLY)
	if n.owner != "neutral" and side_structs(n, n.owner).is_empty() and not rest.is_empty():
		n.owner = TEAM_ENEMY if n.owner == TEAM_ALLY else TEAM_ALLY
		n.queue = []
		for s in n.structs:
			s.erase("team")
		_log("%s falls to the %s." % [n.name, "enemy" if n.owner == TEAM_ENEMY else "alliance"])
	elif n.structs.is_empty() and n.owner != "neutral":
		var winner := TEAM_ENEMY if n.owner == TEAM_ALLY else TEAM_ALLY
		var has_winner: bool = (not ships_at(winner, n.id).is_empty()) or (winner == TEAM_ALLY and you)
		if has_winner:
			n.owner = winner
			n.queue = []
			_log("%s falls to the %s." % [n.name, "enemy" if winner == TEAM_ENEMY else "alliance"])
	elif n.structs.is_empty() and n.owner == "neutral":
		pass

func _side_fire(fs: Array, structs: Array) -> float:
	var p := 0.0
	for f in fs:
		p += fleet_power(f)
	for s in structs:
		p += S_FIRE.get(s.id, 20)
	return p

func _wing_fire() -> float:
	var p := 0.0
	for w in player.wing:
		p += ship_fire(w.id)
	return p

## Spread `amount` damage over a side: ships first (and the player's ship + wingmen if present), then structures.
## Returns the value (cost) of ships destroyed.
func _deal(amount: float, fs: Array, structs: Array, you: bool, lost: Array) -> float:
	var targets: Array = []
	for f in fs:
		for s in f.ships:
			targets.append({"f": f, "s": s})
	if you:
		targets.append({"captain": true})
		for w in player.wing:
			targets.append({"wing": w})
	var value := 0.0
	if not targets.is_empty():
		var share: float = amount / targets.size()
		for t in targets:
			if t.has("captain"):
				player.hp -= share * 0.5  # the captain's ship is heavily armored
				if player.hp <= 0.0:
					player.hp = 0.0
					over = "lose"
					lost_by = "captain"
					_log("Your ship is destroyed. The run is over.")
					return value
			elif t.has("wing"):
				t.wing.dmg += share
				if t.wing.dmg >= ship_hp(t.wing.id):
					player.wing.erase(t.wing)
					lost.append(t.wing.id)
			else:
				t.s.dmg += share
				if t.s.dmg >= ship_hp(t.s.id):
					t.f.ships.erase(t.s)
					value += DB.COST.get(t.s.id, 150)
		fleets = fleets.filter(func(f): return not f.ships.is_empty())
		return value
	# no ships left: the structures take it
	for s in structs.duplicate():
		if amount <= 0.0:
			break
		var take: float = minf(amount, s.hp)
		s.hp -= take
		amount -= take
		if s.hp <= 0.0:
			structs.erase(s)
	return value

func _production() -> void:
	for n in nodes:
		if n.owner == "neutral":
			continue
		var builds := dock_builds(n)
		if builds.is_empty():
			n.queue = []
			continue
		if n.queue.is_empty() and n.siege == 0:
			# the side's AI keeps its shipyard busy
			var pick: String = builds[rng.randi() % builds.size()]
			n.queue.append({"ship": pick, "left": build_turns(pick), "for": n.owner})
		if n.queue.is_empty():
			continue
		var q: Dictionary = n.queue[0]
		q.left -= 1
		if q.left > 0:
			continue
		n.queue.pop_front()
		if q.for == "player":
			if player.node == n.id:
				player.wing.append({"id": q.ship, "dmg": 0.0})
				_log("Your new %s joins your fleet at %s." % [DB.ships[q.ship].name, n.name])
			else:
				n.ready.append(q.ship)
				_log("Your %s is ready at %s. Go there to pick it up." % [DB.ships[q.ship].name, n.name])
		else:
			var g: Array = fleets.filter(func(f): return f.team == n.owner and f.node == n.id and f.garrison)
			if g.is_empty():
				_add_fleet(n.owner, n.id, [q.ship], true)
			else:
				g[0].ships.append({"id": q.ship, "dmg": 0.0})

func _economy() -> void:
	var n: Dictionary = nodes[player.node]
	# pick up finished wingmen
	if not n.ready.is_empty() and n.owner == TEAM_ALLY:
		for s in n.ready:
			player.wing.append({"id": s, "dmg": 0.0})
			_log("You pick up your %s at %s." % [DB.ships[s].name, n.name])
		n.ready = []
	var income := 40
	for m in nodes:
		if side_structs(m, TEAM_ALLY).any(func(s): return s.id == "miningdock"):
			income += 30
		if m.owner == TEAM_ALLY and m.kind == "resource":
			income += 30
	credits += income
	# repair at an allied node that saw no fighting this turn
	if n.owner == TEAM_ALLY and n.siege == 0:
		player.hp = minf(CAPTAIN_HP, player.hp + CAPTAIN_HP * 0.25)
		for w in player.wing:
			w.dmg = maxf(0.0, w.dmg - ship_hp(w.id) * 0.3)

func _check_end() -> void:
	if over != "":
		return
	if nodes[capital].owner != TEAM_ENEMY or nodes[capital].structs.is_empty():
		over = "win"
		_log("The enemy capital is broken. Victory!")
	elif nodes[home].owner != TEAM_ALLY:
		over = "lose"
		lost_by = "home"
		_log("Your home has fallen. The run is over.")
