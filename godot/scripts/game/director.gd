class_name Director
extends RefCounted
## Tactical battle controller. Strategic campaign fleets and reinforcements are supplied by Campaign,
## move across the star map, and enter battles only when they reach this node. This controller owns
## local ship behaviour, hazards, morale, chatter and cinematic presentation. Random tactical arrivals
## remain available only to standalone skirmishes and explicit authored encounters.

const PIRATE_SHIPS := ["gnat", "gnat", "jackal", "magpie", "torch"]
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
var tmr := {}               # per-pirate ability timers by unit id
var convoy: Array = []      # escort mission freighters
var squad_t := {"blue": 35.0, "red": 35.0}
var squads := {"blue": 0, "red": 0}
var phase := 0              # 0 early, 1 mid, 2 late: the war escalates
var siege_t := 20.0
var siege_side := "red"
var chat_t := 8.0
var mcv_here := false       # a Concordia task group reached its destination here: it deploys when the sector is clear
var mcv_t := 2.0

func _init(s, hz := "") -> void:
	sim = s
	hazard = hz
	next_t = float(sim.cfg.get("director_delay", 30.0))
	if hazard == "mines":
		for i in 12:
			var p := Vector2(sim.rng.randf_range(50.0, DB.W - 50.0), sim.rng.randf_range(DB.H * 0.3, DB.H * 0.7))
			sim.mines.append({"pos": p, "team": "pirate", "life": 9999.0, "arm": 0.0, "ph": sim.rng.randf() * 6.0, "dmg": 110.0, "owner": null})
	if hazard == "nebula":
		sim.range_k = 0.82

var talk_t := 0.0          # war-chatter cooldown
var taunt_t := 25.0        # next enemy taunt at an allied officer
var assist_t := {"blue": 40.0, "red": 30.0}
var hurt_said := false
var war_t := 0.0           # a war zone: distant battle flashes beyond the lane
var big_t := -999.0   # last siege fleet / clash (they need room to breathe)
const COMMANDER_RANKS := ["Commodore", "Admiral", "Fleet Marshal", "Vice Admiral"]

func quiet_for() -> float:
	return sim.t - last_event

func _mark() -> void:
	last_event = sim.t

func announce_campaign_engagement(kind: String, blue_points: int, red_points: int) -> void:
	if not sim.cfg.get("strategic_campaign", false) or kind == "none":
		return
	if kind == "clash":
		big_t = sim.t
		sim.cinematic.emit(Vector2(DB.CX, DB.H * 0.5))
		sim.announce.emit("MAJOR FLEET CLASH · %d VS %d FP" % [blue_points, red_points], Color("#ffc861"))
	else:
		sim.announce.emit("PATROL SKIRMISH · %d VS %d FP" % [blue_points, red_points], Color("#8fc9df"))

func activate_derelict(wreck: Dictionary) -> bool:
	if wreck.get("investigated", false):
		return false
	var ship_id: String = ["paladin", "bastion"][sim.rng.randi() % 2]
	var spawned: Array = sim.spawn("red", ship_id, wreck.pos, PI)
	if spawned.is_empty():
		push_error("Could not activate dormant derelict at %s." % str(wreck.pos))
		return false
	wreck["investigated"] = true
	wreck["t"] = 0.1
	var unit: Ent.Unit = spawned[0]
	unit.ace = "Derelict Warden"
	unit.hp = unit.maxhp * 0.48
	unit.sh = 0.0
	unit.tgt = sim.captain
	sim.ships.set_goal(unit, sim.captain.pos if sim.captain != null else wreck.pos + Vector2(-180.0, 0.0))
	sim.cinematic.emit(wreck.pos)
	sim.announce.emit("DERELICT REACTOR IGNITION · HOSTILE CAPITAL ONLINE", Color("#d8323c"))
	sim.comms.emit("derelict_activated", "red", ship_id, {"ace": unit.ace})
	Audio.play("klaxon")
	Audio.play("warp_heavy")
	return true

func update(dt: float) -> void:
	_war_chatter(dt)
	_assist(dt)
	_war_ambience(dt)
	_hazards(dt)
	_morale()
	_pirates(dt)
	_convoy()
	_dock_squads(dt)
	_siege_waves(dt)
	_chatter(dt)
	_old_ai()
	_colony()
	if mcv_here:
		mcv_t -= dt
		if mcv_t <= 0.0:
			mcv_t = 2.0
			for u in sim.units:
				if u.alive and u.team == "blue" and u.ship == "concordia" and u.fleet_tag >= 0 and sim.can_deploy() == "":
					sim.deploy_mcv(u)
					mcv_here = false
					break
	if sim.cfg.get("strategic_campaign", false):
		return
	if ambush_t > 0.0:
		ambush_t -= dt
		if ambush_t <= 0.0:
			_ambush()
	next_t -= dt
	if next_t > 0.0 or sim.t < 15.0:
		return
	next_t = [sim.rng.randf_range(45.0, 70.0), sim.rng.randf_range(32.0, 48.0), sim.rng.randf_range(24.0, 38.0)][phase]
	_event()

# ------------------------------------------------------------------ surprises
func _event() -> void:
	var reds: Array = sim.units.filter(func(u): return u.alive and u.team == "red")
	var blue_p: float = sim.power("blue")
	var red_p: float = sim.power("red")
	var ratio: float = blue_p / maxf(1.0, red_p)
	var opts: Array = []
	if reds.is_empty():
		opts.append(["derelict", 0.6])
		opts.append(["enemy_wave", 1.0])      # quiet sector: something finds you
	elif ratio < 0.6:
		# you're losing: sometimes help arrives, sometimes it doesn't (time to fall back and recoup)
		opts.append(["ally_capital", 1.0])
		opts.append(["ally_squad", 1.2])
		opts.append(["none", 1.4])
	elif ratio > 1.4:
		# you're crushing them: they throw something big at you
		opts.append(["capital", 1.2])
		opts.append(["enemy_wave", 1.0])
		opts.append(["defector", 0.5])
	else:
		opts.append(["enemy_wave", 1.0])
		opts.append(["ally_squad", 0.8])
		opts.append(["dogfight", 0.8 if sim.heat > 120.0 else 0.2])
		if reds.filter(func(u): return u.size == "m").size() >= 3:
			opts.append(["defector", 0.6])
		opts.append(["capital", 0.4])
	# the big set pieces: a named commander's siege fleet, or two armies meeting edge to edge
	# Large set pieces must be earned by an established fight, never injected into
	# an empty opening sector. Let the first patrol-sized contact happen first.
	if not reds.is_empty() and sim.t >= 240.0 and sim.t - big_t > 150.0:
		opts.append(["siege_fleet", 0.25 + 0.25 * phase + (0.4 if ratio > 1.2 else 0.0)])
		opts.append(["clash", 0.3 + 0.2 * phase + (0.3 if reds.size() <= 2 else 0.0)])
		opts.append(["warzone", 0.25 + 0.1 * phase])
	var tot := 0.0
	for o in opts:
		tot += o[1]
	var r: float = sim.rng.randf() * tot
	for o in opts:
		r -= o[1]
		if r <= 0.0:
			if o[0] != "none":
				call("_ev_" + o[0])
				_mark()
			return

## Enemy squad warps in: often into your back line, sometimes straight into the fight.
## A mixed squadron for this phase of the war: small ships, plus heavy ones later on.
func mixed(team: String, n: int) -> Array:
	var small: Array = ["wasp", "lancer", "hornet", "falchion", "aegis"] if team != "blue" else ["lancer", "aegis", "vanguard", "hornet", "falchion"]
	var mid := ["vanguard", "prism", "warden", "falchion", "tempest", "cinder", "pike", "harrier"]
	var big := ["paladin", "bastion", "leviathan", "condor"]
	var caps := ["minotaur", "dominion", "tyrant", "halo", "heimdall"]
	var out: Array = []
	for i in n:
		var pool: Array = mid if sim.rng.randf() < [0.35, 0.5, 0.6][phase] else small
		out.append({"id": pool[sim.rng.randi() % pool.size()]})
	if sim.rng.randf() < [0.3, 0.6, 0.75][phase]:
		out.append({"id": big[sim.rng.randi() % big.size()]})
	if phase >= 1 and sim.rng.randf() < [0.0, 0.2, 0.4][phase]:
		out.append({"id": caps[sim.rng.randi() % caps.size()]})
	return out

## A battle-line army for this phase of the war. Early wars are thin lines of single ships; later wars field
## squads (a medium ship with two light escorts, light trios, heavy pairs), more of them, plus large ships with
## their guard and, late on, capitals. `lead` names the officer on the first large ship.
func army(team: String, lead: String, extra := 0) -> Array:
	var lights: Array = ["wasp", "lancer", "aegis", "hornet"] if team != "blue" else ["lancer", "aegis", "hornet", "wasp"]
	var meds := ["vanguard", "falchion", "tempest", "cinder", "pike", "harrier", "prism", "warden"]
	var bigs := ["paladin", "bastion", "leviathan", "condor"]
	var caps := ["minotaur", "dominion", "tyrant", "halo", "heimdall"]
	var pick := func(a: Array) -> Dictionary: return {"id": a[sim.rng.randi() % a.size()]}
	var out: Array = []
	var n: int = [6, 7, 8][phase] + extra
	for i in n:
		var r: float = sim.rng.randf()
		if phase == 0 and r < 0.55:
			out.append(pick.call(lights if sim.rng.randf() < 0.6 else meds))        # early war: a thin line of single ships
		elif r < 0.45:
			out.append({"squad": [pick.call(meds), pick.call(lights), pick.call(lights)]})   # medium lead + escorts
		elif r < 0.75:
			out.append({"squad": [pick.call(lights), pick.call(lights)] + ([pick.call(lights)] if phase >= 1 else [])})
		else:
			out.append({"squad": [pick.call(meds), pick.call(meds)] + ([{"id": "aegis"}] if phase >= 1 else [])})
	for i in [1, 2, 3][phase]:
		var sq: Array = [{"id": bigs[sim.rng.randi() % bigs.size()]}, {"id": "aegis"}, {"id": "aegis"}]
		if phase >= 2:
			sq.append(pick.call(meds))
		out.append({"squad": sq})
	if phase >= 2 or (phase == 1 and sim.rng.randf() < 0.3):
		out.append({"squad": [{"id": caps[sim.rng.randi() % caps.size()]}, {"id": "aegis"}, {"id": "aegis"}, pick.call(meds)]})
	# the named officer leads from the biggest ship
	for it in out:
		if it.has("squad") and DB.ship_class(it.squad[0].id) != "light" and DB.ship_class(it.squad[0].id) != "medium":
			it.squad[0]["ace"] = lead
			break
	return out

func _ev_enemy_wave() -> void:
	var ships: Array = mixed("red", 3 + phase + sim.rng.randi() % 2)
	var mode: String = ["behind", "behind", "midst", "flank"][sim.rng.randi() % 4]
	sim.deploy.arrive("red", ships, {"mode": mode})
	Audio.play("klaxon")
	sim.comms.emit("ambush" if mode == "behind" else "enemy_reinforce", "red", ships[0].id, {})
	sim.announce.emit({"behind": "WARP SIGNATURES: ENEMIES DROPPING INTO YOUR BACK LINE!", "midst": "WARP SIGNATURES: ENEMIES DROPPING INTO THE FIGHT!", "flank": "WARP SIGNATURES ON THE FLANK!"}[mode], Color("#d8323c"))

## Friendly reinforcements: a squad, or a large or capital ship dropping in to turn the tide.
func _ev_ally_squad() -> void:
	var ships: Array = mixed("blue", 3 + phase)
	if sim.rng.randf() < 0.5:
		ships[0]["ace"] = Sim.ally_name(0)   # a named squadron leader
	var mode: String = ["midst", "line", "flank"][sim.rng.randi() % 3]
	sim.deploy.arrive("blue", ships, {"mode": mode})
	sim.comms.emit("ally_warp", "blue", ships[0].id, {})
	sim.announce.emit("FRIENDLY WARP SIGNATURES: SQUADRON INBOUND", Color("#1fd4c8"))

func _ev_ally_capital() -> void:
	var big: String = ["paladin", "bastion", "leviathan", "hive"][sim.rng.randi() % 4] if sim.rng.randf() < 0.8 else ["minotaur", "halo", "dominion"][sim.rng.randi() % 3]
	sim.deploy.arrive("blue", [{"id": big, "ace": Sim.ally_name(2 if DB.ship_class(big) == "capital" else 1)}, {"id": "aegis"}], {"mode": ["midst", "line"][sim.rng.randi() % 2]})
	sim.announce.emit("FRIENDLY CAPITAL SIGNATURE: %s INBOUND" % DB.ships[big].name.to_upper(), Color("#1fd4c8"))
	sim.comms.emit("ally_capital", "blue", big, {"ship": DB.ships[big].name})
	Audio.play("warp_heavy")

## Mid and late game sieges: squadrons keep warping in for both sides, big and small together.
func _siege_waves(dt: float) -> void:
	if sim.cfg.get("strategic_campaign", false):
		return
	if phase < 1:
		return
	var structs: bool = sim.stations.any(func(st): return st.alive and (st.team == "blue" or st.team == "red")) or sim.flag.blue.alive or sim.flag.red.alive
	var both: bool = sim.units.any(func(u): return u.alive and u.team == "red") and sim.units.any(func(u): return u.alive and u.team == "blue" and not u.captain)
	if not structs or not both:
		return
	siege_t -= dt
	if siege_t > 0.0:
		return
	siege_t = sim.rng.randf_range(18.0, 26.0) / phase
	siege_side = "blue" if siege_side == "red" else "red"
	var ships := mixed(siege_side, 2 + phase)
	var mode: String = ["line", "midst", "flank", "behind"][sim.rng.randi() % 4]
	sim.deploy.arrive(siege_side, ships, {"mode": mode})
	sim.announce.emit(("ALLIED SIEGE WAVE INBOUND" if siege_side == "blue" else "ENEMY SIEGE WAVE INBOUND"), Color("#1fd4c8") if siege_side == "blue" else Color("#d8323c"))
	sim.comms.emit("ally_warp" if siege_side == "blue" else "enemy_reinforce", siege_side, ships[0].id, {})

## Battle chatter in heavy fights (mid and late game).
func _chatter(dt: float) -> void:
	if phase < 1 or sim.heat < 60.0:
		return
	chat_t -= dt
	if chat_t > 0.0:
		return
	chat_t = sim.rng.randf_range(6.0, 10.0)
	var side: String = "blue" if sim.rng.randf() < 0.6 else "red"
	var us: Array = sim.units.filter(func(u): return u.alive and u.team == side and not u.captain)
	if not us.is_empty():
		sim.comms.emit("chatter_ally" if side == "blue" else "chatter_enemy", side, us[sim.rng.randi() % us.size()].ship, {})

## A civilian colony: habitats and a mining station with a couple of freighters. Friendly to you, prey to the rest.
var colony_threat := false
func setup_colony(state: Dictionary = {}) -> void:
	if state.get("persisted", false):
		colony_threat = bool(state.get("threat", false))
		sim.colony_saved = bool(state.get("saved", false))
		for item in state.get("stations", []):
			var st: Ent.Station = sim.add_station("civ", str(item.get("slot", "hab")), str(item.get("sid", "outpost")), "", 1.0, item.get("pos", Vector2(DB.CX, DB.H * 0.5)))
			st.hp = st.maxhp * clampf(float(item.get("hp", 1.0)), 0.0, 1.0)
		for item in state.get("units", []):
			var spawned: Array = sim.spawn("civ", str(item.get("id", "mender")), item.get("pos", Vector2(DB.CX, DB.H * 0.5)), float(item.get("rot", 0.0)))
			for u in spawned:
				u.hp = u.maxhp * clampf(float(item.get("hp", 1.0)), 0.0, 1.0)
				u.sh = u.maxsh * clampf(float(item.get("sh", 1.0)), 0.0, 1.0)
		return
	var c := Vector2(DB.CX + sim.rng.randf_range(-0.2, 0.2) * DB.W, DB.H * 0.5)
	sim.add_station("civ", "hab1", "outpost", "", 1.0, c + Vector2(-90, -40))
	sim.add_station("civ", "hab2", "outpost", "", 1.0, c + Vector2(90, 30))
	sim.add_station("civ", "mine", "miningdock", "", 1.0, c + Vector2(0, 90))
	for i in 2:
		var us: Array = sim.spawn("civ", "mender", c + Vector2((i - 0.5) * 120.0, -110.0), 0.0)
		for u in us:
			sim.ships.set_goal(u, u.pos)

func _colony() -> void:
	if colony_threat and not sim.colony_saved:
		var hostiles: bool = sim.units.any(func(u): return u.alive and (u.team == "red" or u.team == "pirate" or u.team == "old"))
		var alive: bool = sim.stations.any(func(st): return st.alive and st.team == "civ")
		if not hostiles and alive:
			sim.colony_saved = true
			sim.announce.emit("COLONY DEFENDED", Color("#2fa86a"))
			Audio.play("mission_ok")
	elif sim.stations.any(func(st): return st.alive and st.team == "civ") and sim.units.any(func(u): return u.alive and (u.team == "red" or u.team == "pirate" or u.team == "old")):
		colony_threat = true

## The terror rift of this sector: a structure of the Old Ones.
func setup_rift() -> void:
	sim.add_station("old", "rift", "rift", "", 1.0, Vector2(DB.CX + sim.rng.randf_range(-80, 80), DB.H * 0.28))

## An Old One drifts in out of the dark.
func spawn_old(ships: Array, fleet_tag := -1) -> void:
	var p := Vector2(DB.CX + sim.rng.randf_range(-0.3, 0.3) * DB.W, DB.H * sim.rng.randf_range(0.2, 0.4))
	sim.cinematic.emit(p)
	sim.deploy.arrive("old", ships, {"at": p, "scripted": true, "tag": fleet_tag, "rot": PI, "stagger": 0.0, "announce": false})
	sim.callout(Vector2(DB.CX, DB.H * 0.2), DB.TEAMS.old.e)
	sim.announce.emit("AN OLD ONE IS IN THE SECTOR", Color("#d070ff"))
	sim.comms.emit("old_one", "old", "kraken", {})
	Audio.play("klaxon")
	Audio.play("old_roar")

## Old Ones go for structures first (any side), then whatever is closest.
func _old_ai() -> void:
	for u in sim.units:
		if not u.alive or u.team != "old":
			continue
		var best = null
		var bd := 1e9
		for st in sim.stations:
			if st.alive and st.team != "old" and st.pos.distance_to(u.pos) < bd:
				bd = st.pos.distance_to(u.pos)
				best = st
		for f in [sim.flag.blue, sim.flag.red]:
			if f.alive and f.pos.distance_to(u.pos) < bd:
				bd = f.pos.distance_to(u.pos)
				best = f
		if best == null:
			for e in sim.foes("old"):
				if e.pos.distance_to(u.pos) < bd:
					bd = e.pos.distance_to(u.pos)
					best = e
		sim.ships.set_goal(u, u.pos if best == null else best.pos + (u.pos - best.pos).normalized() * u.def.rng * 0.6)
		if best != null and (best is Ent.Station or best is Ent.Flag) and u.pos.distance_to(best.pos) < u.def.rng + 40.0:
			u.aim_tgt = best

## A side's shipyards in this sector send a squad every so often while there's fighting (defenders' reserves).
func _dock_squads(dt: float) -> void:
	if sim.cfg.get("strategic_campaign", false):
		return
	for team in ["blue", "red"]:
		squad_t[team] -= dt
		if squad_t[team] > 0.0:
			continue
		squad_t[team] = sim.rng.randf_range(45.0, 60.0)
		var builds: Array = []
		for st in sim.stations:
			if st.alive and st.team == team and st.build >= 1.0 and ["lightdock", "heavydock", "capyard"].has(st.sid):
				for b in Campaign.DOCK_BUILDS.get(st.sid, []):
					if DB.U.has(b):
						builds.append(b)
		var foe: String = "red" if team == "blue" else "blue"
		var under_attack: bool = sim.units.any(func(u): return u.alive and u.team == foe)
		if builds.is_empty() or not under_attack or squads[team] >= 3:
			continue
		squads[team] += 1
		var ships: Array = []
		for i in 2:
			ships.append({"id": builds[sim.rng.randi() % builds.size()]})
		sim.deploy.arrive(team, ships, {"mode": "line"})
		sim.comms.emit("ally_warp" if team == "blue" else "enemy_reinforce", team, ships[0].id, {})
		sim.announce.emit("SHIPYARD SQUAD LAUNCHES" if team == "blue" else "ENEMY SHIPYARD SENDS REINFORCEMENTS", Color("#1fd4c8") if team == "blue" else Color("#d8323c"))

func _ev_pirates() -> void:
	var side := 1.0 if sim.rng.randf() < 0.5 else -1.0
	var c := Vector2(DB.CX + side * DB.W * 0.42, sim.rng.randf_range(DB.H * 0.35, DB.H * 0.65))
	var n: int = 3 + sim.rng.randi() % 2
	for i in n:
		var sid: String = PIRATE_SHIPS[sim.rng.randi() % PIRATE_SHIPS.size()]
		var p := c + Vector2(-side * (i % 2) * 30.0, (i - n / 2.0) * 36.0)
		_spawn_pirate(sid, p, 1.0)
	if sim.rng.randf() < 0.25:
		_spawn_pirate("scrapmother", c + Vector2(side * 30.0, 0.0), 1.0)
	sim.callout(c, DB.TEAMS.pirate.e)
	sim.announce.emit("SCAVENGERS WARP IN: THEY ATTACK EVERYONE", DB.TEAMS.pirate.t)

## A raid that travelled here on the starmap: it drops out of warp at one edge of the lane.
func spawn_pirate_fleet(ships: Array, fleet_tag := -1) -> void:
	var side := 1.0 if sim.rng.randf() < 0.5 else -1.0
	var c := Vector2(DB.CX + side * DB.W * sim.rng.randf_range(0.3, 0.42), sim.rng.randf_range(DB.H * 0.3, DB.H * 0.65))
	sim.cinematic.emit(c)
	# raiders already in the sector are present at once (their saved hull damage is applied on materialising)
	sim.deploy.arrive("pirate", ships, {"at": c, "instant": true, "scripted": true, "tag": fleet_tag, "rot": PI / 2.0 if c.x < DB.CX else -PI / 2.0,
		"stagger": 0.0, "announce": false})
	sim.callout(c, DB.TEAMS.pirate.e)
	sim.announce.emit("RUST CLAN RAIDERS IN THE SECTOR", DB.TEAMS.pirate.t)
	sim.comms.emit("pirate", "pirate", str(ships[0].id) if not ships.is_empty() else "gnat", {})
	Audio.play("raid_horn")

func _ev_derelict() -> void:
	var p := Vector2(sim.rng.randf_range(90.0, DB.W - 90.0), sim.front + sim.rng.randf_range(-160.0, 160.0))
	var sid: String = ["paladin", "bastion"][sim.rng.randi() % 2]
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
	var u: Ent.Unit = cands[sim.rng.randi() % cands.size()]
	sim.defect(u)
	sim.comms.emit("defector", "blue", u.ship, {})
	sim.announce.emit("ENEMY %s DEFECTS TO YOUR FLEET!" % DB.ships[u.ship].name.to_upper(), Color("#1fd4c8"))

func _ev_capital() -> void:
	var cap_id: String = ["leviathan", "paladin", "bastion"][sim.rng.randi() % 3]
	var mode: String = str(sim.deploy.arrive("red", [{"id": cap_id}, {"id": "aegis"}], {"mode": "flank"}).mode)
	sim.comms.emit("enemy_capital", "red", cap_id, {})
	Audio.play("klaxon")
	Audio.play("warp_heavy")
	sim.announce.emit("LARGE ENEMY WARP SIGNATURE%s!" % (" ON THE FLANK" if mode == "flank" else ""), Color("#d8323c"))

## A huge siege fleet warps in at the enemy's map edge in back-to-back waves, led by a named commander.
func _ev_siege_fleet() -> void:
	big_t = sim.t
	var nm: String = "%s %s" % [COMMANDER_RANKS[sim.rng.randi() % COMMANDER_RANKS.size()], Sim.ACE_NAMES[sim.rng.randi() % Sim.ACE_NAMES.size()]]
	var flag_id: String = ["leviathan", "paladin", "bastion"][sim.rng.randi() % 3] if phase < 2 or sim.rng.randf() < 0.6 else ["minotaur", "dominion", "tyrant"][sim.rng.randi() % 3]
	Audio.play("klaxon")
	Audio.play("warp_heavy")
	sim.announce.emit("MASSIVE WARP SIGNATURE AT THE MAP EDGE: %s'S SIEGE FLEET" % nm.to_upper(), Color("#d8323c"))
	# one battle line: the commander's flagship and guard first, siege waves fill in the rows behind
	var first: Dictionary = sim.deploy.arrive("red", [{"squad": [{"id": flag_id, "ace": nm}, {"id": "aegis"}, {"id": "aegis"}, {"id": "vanguard"}]},
		{"squad": [{"id": "pike"}, {"id": "lancer"}, {"id": "lancer"}]}, {"squad": [{"id": "vanguard"}, {"id": "wasp"}, {"id": "wasp"}]}],
		{"mode": "edge", "hold": 20.0})
	var lid: int = int(first.fleet)
	sim.comms.emit("enemy_capital", "red", flag_id, {})
	# waves 2 and 3: siege ships and escorts, back to back
	var siege := ["bombard", "breacher", "bombard"] + (["anvil"] if phase >= 1 else [])
	for k in 2:
		var kk: int = k
		sim.fx.at(7.0 + 7.0 * k, func():
			if sim.over != "":
				return
			var wave: Array = []
			for i in 2 + kk + phase:
				wave.append({"squad": [{"id": siege[sim.rng.randi() % siege.size()]}, {"id": siege[sim.rng.randi() % siege.size()]}, {"id": "aegis"}]})
			wave.append({"squad": [{"id": "falchion"}, {"id": "lancer"}, {"id": "lancer"}]})
			sim.deploy.arrive("red", wave, {"fleet": lid})
			Audio.play("klaxon")
			sim.announce.emit("SIEGE WAVE %d WARPING IN BEHIND %s" % [kk + 2, nm.to_upper()], Color("#d8323c")))

func _army_ship_count(items: Array) -> int:
	var total := 0
	for item in items:
		total += item.squad.size() if item.has("squad") else 1
	return total

## Clash: a big allied army and a bigger enemy one warp in at opposite edges, form up, then charge each other.
## Your fleet can tip the scales.
func _ev_clash() -> void:
	big_t = sim.t
	var blue_army: Array = army("blue", Sim.ally_name(2 + (1 if phase >= 2 else 0)))
	var red_army: Array = army("red", "%s %s" % [COMMANDER_RANKS[sim.rng.randi() % COMMANDER_RANKS.size()], Sim.ACE_NAMES[sim.rng.randi() % Sim.ACE_NAMES.size()]], 2)
	# Squad composition varies; enforce the intended numerical advantage after generation.
	while _army_ship_count(red_army) <= _army_ship_count(blue_army):
		red_army.append({"squad": [{"id": "vanguard"}, {"id": "aegis"}]})
	var hold := 14.0
	# two battle lines spanning the lane, edge to edge
	sim.deploy.arrive("blue", blue_army, {"mode": "edge", "hold": hold})
	sim.deploy.arrive("red", red_army, {"mode": "edge", "hold": hold})
	Audio.play("warp_heavy")
	Audio.play("alert")
	sim.cinematic.emit(Vector2(DB.CX, DB.H * 0.5))
	sim.announce.emit("TWO FLEETS FORMING UP AT OPPOSITE EDGES: CLASH IMMINENT", Color("#ffc861"))
	sim.comms.emit("ally_warp", "blue", "vanguard", {})
	sim.fx.at(hold * 0.55, func():
		if sim.over == "":
			sim.comms.emit("enemy_taunt", "red", "vanguard", {}))
	sim.fx.at(hold + 1.0, func():
		if sim.over != "":
			return
		Audio.play("klaxon")
		sim.announce.emit("CLASH! THE LINES ADVANCE: JOIN THE FIGHT AND TIP THE SCALES", Color("#ffc861")))

## You drop into a war already raging: two battle lines locked together mid-sector, distant fighting beyond the
## lane, and Fleet Command glad to see you. You're one more ship in someone else's battle.
func _ev_warzone() -> void:
	big_t = sim.t
	war_t = 120.0
	var mid: float = DB.H * 0.5
	var ba: Array = army("blue", Sim.ally_name(2))
	var ra: Array = army("red", "%s %s" % [COMMANDER_RANKS[sim.rng.randi() % COMMANDER_RANKS.size()], Sim.ACE_NAMES[sim.rng.randi() % Sim.ACE_NAMES.size()]], 1)
	sim.deploy.arrive("blue", ba, {"at": Vector2(DB.CX, mid + 150.0), "instant": true})
	sim.deploy.arrive("red", ra, {"at": Vector2(DB.CX, mid - 150.0), "instant": true})
	# both sides are already bloodied
	for u in sim.units:
		if u.fleet_id >= 0 and u.alive:
			u.hp *= sim.rng.randf_range(0.55, 0.95)
			u.sh *= sim.rng.randf_range(0.0, 0.6)
	sim.cinematic.emit(Vector2(DB.CX, mid))
	Audio.play("klaxon")
	sim.announce.emit("YOU'VE DROPPED INTO A WAR ZONE", Color("#ffc861"))
	sim.comms.emit("warzone", "command", "", {"pos": Vector2(DB.CX, mid + 150.0)})

## Distant fighting beyond the lane while a war zone burns: flashes, tracers and dying ships out in the dark.
func _war_ambience(dt: float) -> void:
	if war_t <= 0.0:
		return
	war_t -= dt
	if sim.rng.randf() > dt * 3.0:
		return
	var side := -1.0 if sim.rng.randf() < 0.5 else 1.0
	var x: float = DB.CX + side * (DB.W * 0.5 + sim.rng.randf_range(60.0, 260.0))
	var y: float = sim.rng.randf_range(DB.H * 0.15, DB.H * 0.85)
	var p := Vector2(x, y)
	match sim.rng.randi() % 3:
		0:
			sim.fx.boom(p, ["s", "m", "l"][sim.rng.randi() % 3])
		1:
			var q: Vector2 = p + Vector2(sim.rng.randf_range(-40.0, 40.0), sim.rng.randf_range(-160.0, 160.0))
			sim.fx.slug(p, q, {"col": DB.WC.kinetic if sim.rng.randf() < 0.6 else DB.WC.laser, "sp": 260.0, "w": 1.6, "len": 10.0, "mr": 3.0, "on_hit": func(): sim.fx.flash(q, 5, DB.WC.kinetic, 0.1)})
		_:
			sim.fx.flash(p, sim.rng.randf_range(10.0, 30.0), Color("#ffd9a0"), 0.25)

## War chatter from what actually happens: losses, kills, aces, squadrons wiped out, your ship in trouble,
## and enemy commanders taunting your officers by name.
func _war_chatter(dt: float) -> void:
	talk_t -= dt
	taunt_t -= dt
	var ds: Array = sim.deaths
	sim.deaths = []
	var now: float = sim.t
	_recent = _recent.filter(func(d): return now - d.t < 8.0)
	for d in ds:
		_recent.append(d)
		if talk_t > 0.0 or d.cap:
			continue
		var nm: String = DB.ships[d.ship].name if DB.ships.has(d.ship) else d.ship
		if d.team == "blue":
			var burst: int = _recent.filter(func(x): return x.team == "blue").size()
			if d.ace != "":
				_say("loss_ace", "command", d.ship, {"name": d.ace, "pos": d.pos})
			elif d.wing:
				_say("loss_wing", "command", d.ship, {"ship": nm, "pos": d.pos})
			elif burst >= 3:
				_say("loss_squad", "command", d.ship, {})
				_recent = _recent.filter(func(x): return x.team != "blue")
			elif d.size == "l":
				_say("loss_big", "command", d.ship, {"ship": nm, "pos": d.pos})
			elif sim.rng.randf() < 0.3:
				_say("loss_ship", "blue", d.ship, {"ship": nm, "pilot": true})
		elif d.team == "red":
			var rburst: int = _recent.filter(func(x): return x.team == "red").size()
			if d.ace != "":
				_say("kill_ace", "blue", d.ship, {"name": d.ace, "pilot": true, "pos": d.pos})
			elif rburst >= 3:
				_say("kill_squad", "command", d.ship, {})
				_recent = _recent.filter(func(x): return x.team != "red")
			elif d.size == "l":
				_say("kill_big", "blue", d.ship, {"ship": nm, "pilot": true, "pos": d.pos})
	var cap = sim.captain
	if cap != null and cap.alive and not hurt_said and cap.hp < cap.maxhp * 0.35 and talk_t <= 0.0:
		hurt_said = true
		_say("captain_hurt", "command", "", {})
	if cap != null and cap.alive and cap.hp > cap.maxhp * 0.7:
		hurt_said = false
	# enemy commanders taunt your officers, and sometimes get an answer
	if taunt_t <= 0.0 and talk_t <= 0.0:
		taunt_t = sim.rng.randf_range(28.0, 45.0)
		var officers: Array = sim.units.filter(func(u): return u.alive and u.team == "blue" and u.ace != "" and not u.captain)
		var reds: Array = sim.units.filter(func(u): return u.alive and u.team == "red")
		if not officers.is_empty() and not reds.is_empty():
			var o = officers[sim.rng.randi() % officers.size()]
			var r = reds.filter(func(x): return x.ace != "")
			var speaker = r[0] if not r.is_empty() else reds[sim.rng.randi() % reds.size()]
			_say("taunt_ally", "red", speaker.ship, {"name": o.ace, "ace": speaker.ace} if speaker.ace != "" else {"name": o.ace})
			if sim.rng.randf() < 0.6:
				var oo = o
				sim.fx.at(3.0, func():
					if oo.alive:
						sim.comms.emit("retort_ally", "blue", oo.ship, {"ace": oo.ace, "pos": oo.pos}))

var _recent: Array = []

func _say(kind: String, side: String, ship: String, data: Dictionary) -> void:
	talk_t = 4.0
	sim.comms.emit(kind, side, ship, data)

## A side that's losing but won't retreat calls nearby fleets for help (the campaign answers, or nobody does).
func _assist(dt: float) -> void:
	for team in ["blue", "red"]:
		assist_t[team] -= dt
		if assist_t[team] > 0.0:
			continue
		assist_t[team] = 8.0
		var mine: float = sim.power(team)
		var theirs: float = sim.power("red" if team == "blue" else "blue")
		var n_ships: int = sim.units.filter(func(u): return u.alive and u.team == team and not u.captain).size()
		if n_ships < 2 or theirs < 1.0 or mine / theirs > 0.6:
			continue
		if team == "blue" and sim.stance == "retreat":
			continue
		assist_t[team] = 75.0
		var lead = sim.units.filter(func(u): return u.alive and u.team == team and u.ace != "")
		var nm: String = lead[0].ace if not lead.is_empty() else ("Fleet Command" if team == "blue" else "Enemy command")
		_say("assist_call_ally" if team == "blue" else "assist_call_enemy", "command" if team == "blue" else "red",
			lead[0].ship if not lead.is_empty() else "", {"name": nm, "node": "this sector"})
		var tm: String = team
		sim.fx.at(6.0, func():
			if sim.over == "":
				sim.assist.emit(tm))

func _ev_dogfight() -> void:
	sim.deploy.arrive("blue", [{"id": "wasp"}, {"id": "wasp"}, {"id": "wasp"}], {"mode": "midst"})
	sim.deploy.arrive("red", [{"id": "wasp"}, {"id": "wasp"}, {"id": "wasp"}], {"mode": "midst"})
	sim.announce.emit("FIGHTER SQUADRONS ENGAGE", Color("#ffc861"))
	sim.comms.emit("ally_warp", "blue", "wasp", {})

## Arrival ambush: shortly after you drop in, an enemy group warps in behind you.
func schedule_ambush(delay := 4.0) -> void:
	ambush_t = delay

func _ambush() -> void:
	var ships: Array = []
	for i in 3:
		ships.append({"id": ["wasp", "lancer", "vanguard", "hornet", "falchion"][sim.rng.randi() % 5]})
	sim.deploy.arrive("red", ships, {"mode": "behind"})
	Audio.play("klaxon")
	sim.comms.emit("ambush", "red", ships[0].id, {})
	sim.announce.emit("AMBUSH! WARP SIGNATURES BEHIND YOU", Color("#d8323c"))
	_mark()

func _spawn_pirate(sid: String, p: Vector2, hpk: float, rot := INF) -> Ent.Unit:
	var heading_rot: float = (PI / 2.0 if p.x < DB.CX else -PI / 2.0) if rot == INF else rot
	var r: Dictionary = sim.deploy.arrive("pirate", [{"id": sid, "hpk": hpk}], {"at": p, "instant": true, "scripted": true, "rot": heading_rot})
	return r.units[0] if not r.units.is_empty() else null

## A clan hideout: the Maw and its guard wait at the far end of the sector.
func setup_hideout() -> void:
	var c := Vector2(DB.CX, 230.0)
	var maw: Ent.Unit = _spawn_pirate("maw", c, 1.0, PI)
	if maw != null:
		maw.ace = "The Maw"
	sim.comms.emit("maw", "pirate", "maw", {})
	Audio.play("raid_horn")
	for i in 4:
		_spawn_pirate(["torch", "gnat", "jackal", "gnat"][i], c + Vector2((i - 1.5) * 70.0, 130.0), 1.0, PI)

## Escort mission: three freighters try to cross the sector to the far end.
func setup_convoy() -> void:
	for i in 3:
		var us: Array = sim.spawn("blue", "mender", Vector2(DB.CX + (i - 1) * 60.0, DB.H - 150.0 - i * 30.0), 0.0)
		var u: Ent.Unit = us[0]
		u.convoy = true
		u.sp_k = 0.6
		for k in u.def.w.size():
			u.wdis.append(k)
		convoy.append(u)
	schedule_ambush(9.0)
	sim.announce.emit("CONVOY RUNNING: GET THEM ACROSS", Color("#1fd4c8"))
	sim.comms.emit("convoy", "blue", "mender", {})

func _convoy() -> void:
	for u in convoy:
		if not u.alive:
			continue
		sim.ships.set_goal(u, Vector2(u.pos.x, u.pos.y - 80.0))
		if u.pos.y < 110.0:
			sim.convoy_in += 1
			sim.deploy.withdraw(u)
			sim.announce.emit("FREIGHTER MADE IT ACROSS", Color("#2fa86a"))
	convoy = convoy.filter(func(x): return x.alive)

func _t(u: Ent.Unit, key: String) -> float:
	return float(tmr.get("%d:%s" % [u.id, key], 0.0))

func _set_t(u: Ent.Unit, key: String, v: float) -> void:
	tmr["%d:%s" % [u.id, key]] = v

## Pirate brains: hunt the nearest ship of any side, scavenge wrecks, dive the back line, weld, mine, call raids.
func _pirates(dt: float) -> void:
	for u in sim.units:
		if not u.alive or u.team != "pirate":
			continue
		var d: Dictionary = u.def
		for k in ["horn", "mine", "grind"]:
			_set_t(u, k, _t(u, k) - dt)
		for l in sim.loot:
			if l.kind != "blackbox" and l.pos.distance_to(u.pos) < 24.0:
				l.t = 999.0
		if d.get("weld", 0):
			for o in sim.units:
				if o.alive and o.team == "pirate" and o != u and o.pos.distance_to(u.pos) < 150.0:
					o.hp = minf(o.maxhp, o.hp + o.maxhp * 0.02 * dt)
			if _t(u, "mine") <= 0.0:
				_set_t(u, "mine", 8.0)
				sim.mines.append({"pos": u.pos + Vector2(sim.rng.randf_range(-20, 20), sim.rng.randf_range(-20, 20)), "team": "pirate", "life": 60.0, "arm": 1.5, "ph": 0.0, "dmg": 90.0, "owner": u})
		if d.get("horn", 0) and _t(u, "horn") <= 0.0:
			_set_t(u, "horn", 40.0)
			# In a campaign the horn is a strategic call for pirate ships, never a local
			# tactical spawn. The pirate faction's map fleet supplies the actual reinforcements.
			if sim.t > 5.0 and not sim.cfg.get("strategic_campaign", false):
				for i in 3:
					_spawn_pirate(["gnat", "gnat", "jackal"][i], u.pos + Vector2((i - 1) * 50.0, 110.0), 1.0, u.rot)
				sim.announce.emit("CLAN HORN: MORE RAIDERS", DB.TEAMS.pirate.t)
				Audio.play("raid_horn")
		if u.sp_k <= 0.0:
			sim.ships.set_goal(u, u.pos)
			continue
		# salvage first: the Magpie claws wrecks, the Maw grinds them to heal
		var eat_r := 260.0 if d.get("scavenge", 0) else (140.0 if d.get("grinder", 0) else 0.0)
		if eat_r > 0.0 and (d.get("scavenge", 0) or _t(u, "grind") <= 0.0):
			var wk = null
			var wd := eat_r
			for w in sim.wrecks:
				var dd: float = w.pos.distance_to(u.pos)
				if dd < wd:
					wd = dd
					wk = w
			if wk != null:
				sim.ships.set_goal(u, wk.pos)
				if wd < (30.0 if d.get("scavenge", 0) else 80.0):
					wk.t = 0.0
					sim.fx.spark(wk.pos, 12, Color("#ffb060"), 160, 0.5)
					if d.get("scavenge", 0):
						u.hp = minf(u.maxhp, u.hp + u.maxhp * 0.15)
						u.rank = mini(3, u.rank + 1)
					else:
						u.hp = minf(u.maxhp, u.hp + u.maxhp * 0.2)
						_set_t(u, "grind", 15.0)
						sim.announce.emit("THE MAW GRINDS A WRECK", DB.TEAMS.pirate.t)
				continue
		var best = null
		var bd := 1e9
		for e in sim.foes("pirate"):
			var dd: float = e.pos.distance_to(u.pos)
			if d.get("rush", 0) and (e.role == "back" or e.role == "mid"):
				dd *= 0.4   # the Torch dives at support ships
			if dd < bd:
				bd = dd
				best = e
		if best != null:
			var keep: float = 55.0 if u.ship == "gnat" else d.rng * 0.7
			sim.ships.set_goal(u, best.pos + (u.pos - best.pos).normalized() * keep)
		else:
			sim.ships.set_goal(u, u.pos)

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
			if team == "red":
				sim.comms.emit("routed", "red", flee[0].ship, {})
			for u in flee:
				sim.deploy.withdraw(u, "retreat")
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
		flare_t = sim.rng.randf_range(26.0, 34.0)

func _rocks(dt: float) -> void:
	rock_t -= dt
	if rock_t <= 0.0:
		rock_t = sim.rng.randf_range(3.0, 6.0)
		var from_left: bool = sim.rng.randf() < 0.5
		var fl: Dictionary = DB.FIELDS[sim.rng.randi() % DB.FIELDS.size()]
		var src: Dictionary = fl.rocks[sim.rng.randi() % fl.rocks.size()]
		var rr: float = float(src.r)
		rocks.append({"pos": Vector2(-40.0 if from_left else DB.W + 40.0, sim.rng.randf_range(120.0, DB.H - 120.0)),
			"vel": Vector2(sim.rng.randf_range(45.0, 80.0) * (1.0 if from_left else -1.0), sim.rng.randf_range(-12.0, 12.0)),
			"r": rr, "rot": sim.rng.randf() * TAU, "vr": sim.rng.randf_range(-1.5, 1.5), "hp": 1.0, "seed": int(src.seed)})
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
			ion_t = sim.rng.randf_range(20.0, 28.0)
		return
	ion_t -= dt
	if ion_t <= 0.0:
		ion_on = 6.0
		sim.announce.emit("ION STORM: SHIELDS DOWN", Color("#8f9bff"))
