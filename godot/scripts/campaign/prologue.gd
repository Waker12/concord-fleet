class_name Prologue
extends RefCounted
## Deterministic opening scenario, isolated from the generated Campaign lifecycle.

enum Stage { OUTBOUND, RETURN_HOME, PATROL, FALSE_ALARM, SIEGE, EVACUATION, COMPLETE }
var home := Vector2.ZERO
var relay := Vector2.ZERO
const NEMESIS := "Admiral Kessa Vorn"
var stage: Stage = Stage.OUTBOUND
var sim: Sim
var hud: Hud
var stage_t := 0.0
var siege_t := 0.0
var finished := false
var _disposed := false
var _siege_wave_two := false

func create_sim(difficulty: String) -> Sim:
	var cfg := {"blue_flag": true, "blue": [{"id": "citadel", "frac": 1.0}], "red_flag": false,
		"red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}}
	var battle := Sim.new(difficulty, true, cfg)
	battle.stance = "hold"
	battle.spawn_group("blue", [{"id": "vanguard"}, {"id": "aegis"}], DB.H * 0.68, false, true)
	return battle

func begin(battle: Sim, interface: Hud) -> void:
	sim = battle
	hud = interface
	home = Vector2(DB.CX, DB.by(1712.0))
	relay = Vector2(DB.CX + 230.0, DB.H * 0.52)
	hud.comms_box.say("opening_station", "home", "")
	hud.comms_box.say("opening_refit", "command", "")
	hud.comms_box.say("opening_mission", "home", "", {"node": "Lunar Relay"})
	hud.banner("PROLOGUE · EARTH STATION", Color("#1fd4c8"), 5.0)
	hud.show_toast("Move to the marked relay, recover the core, then return to Earth Station.")

func update(dt: float) -> void:
	if _disposed or finished or sim == null:
		return
	stage_t += dt
	if sim.captain != null and not sim.captain.alive:
		sim.captain.alive = true
		sim.captain.hp = maxf(1.0, sim.captain.maxhp * 0.2)
		sim.over = ""
		sim.lost_by = ""
	match stage:
		Stage.OUTBOUND:
			if sim.captain != null and sim.captain.pos.distance_to(relay) < 105.0:
				stage = Stage.RETURN_HOME
				stage_t = 0.0
				hud.comms_box.say("opening_objective", "home", "")
				hud.banner("NAVIGATION CORE RECOVERED · RETURN TO EARTH", Color("#1fd4c8"), 5.0)
		Stage.RETURN_HOME:
			if sim.captain != null and sim.captain.pos.distance_to(home) < 210.0:
				stage = Stage.PATROL
				stage_t = 0.0
				hud.comms_box.say("opening_return", "home", "")
				hud.comms_box.say("opening_contact", "command", "")
				_spawn(["wasp", "vanguard", "hornet"], DB.H * 0.31)
		Stage.PATROL:
			if sim.units.filter(func(u): return u.alive and u.team == "red").is_empty():
				stage = Stage.FALSE_ALARM
				stage_t = 0.0
				hud.comms_box.say("opening_false_alarm", "home", "")
				hud.banner("PATROL CLEARED · ALL CLEAR", Color("#1fd4c8"), 4.0)
		Stage.FALSE_ALARM:
			if stage_t >= 5.0:
				stage = Stage.SIEGE
				stage_t = 0.0
				siege_t = 0.0
				hud.comms_box.say("opening_anomaly", "command", "")
				hud.comms_box.say("opening_nemesis", "red", "", {"ace": NEMESIS})
				hud.comms_box.say("opening_siege", "home", "")
				_spawn(["vanguard", "aegis", "bombard", "breacher"], DB.H * 0.24, true)
		Stage.SIEGE:
			siege_t += dt
			if not _siege_wave_two and siege_t >= 17.0:
				_siege_wave_two = true
				_spawn(["anvil", "bombard", "breacher", "aegis"], DB.H * 0.16)
				hud.comms_box.say("opening_charge", "home", "")
			if siege_t >= 42.0 or not sim.flag.blue.alive:
				stage = Stage.EVACUATION
				stage_t = 0.0
				if sim.flag.blue.alive:
					sim.flag_down(sim.flag.blue)
				hud.comms_box.say("opening_station_fall", "home", "")
				hud.comms_box.say("opening_evac", "blue", "falchion")
				hud.banner("EARTH STATION DESTROYED · EVACUATE", Color("#d8323c"), 8.0)
		Stage.EVACUATION:
			if stage_t >= 9.0:
				finished = true
				stage = Stage.COMPLETE

func _spawn(ids: Array, y: float, name_nemesis := false) -> void:
	var ships: Array = []
	for sid in ids:
		if DB.U.has(sid):
			ships.append({"id": sid})
	if name_nemesis and not ships.is_empty():
		ships[ships.size() - 1]["ace"] = NEMESIS
	if not ships.is_empty():
		sim.spawn_group("red", ships, y, false, true)

func dispose() -> void:
	_disposed = true
	sim = null
	hud = null
