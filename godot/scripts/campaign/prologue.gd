class_name Prologue
extends RefCounted
## Deterministic opening scenario, isolated from the generated Campaign lifecycle.

enum Stage { REFIT, ACCEPT_MISSION, OUTBOUND, RELAY_INTERACTION, RETURN_HOME, PATROL, FALSE_ALARM, SIEGE, EVACUATION, COMPLETE }
var home := Vector2.ZERO
var relay := Vector2.ZERO
const NEMESIS := "Admiral Kessa Vorn"
const BASTION_COMMANDER := "Commodore Arlen Voss"
const HEIMDALL_COMMANDER := "Admiral Vael Draven"
var stage: Stage = Stage.REFIT
var sim: Sim
var hud: Hud
var stage_t := 0.0
var siege_t := 0.0
var marker_t := 0.0
var finished := false
var _disposed := false
var _siege_wave_two := false
var _siege_charge_said := false
var _siege_critical_said := false
var _base_fall_said := false
var _siege_reinforce_at := 40.0
var _tutorial_blue_structures_initial := 0
var _emergency_allies_called := false
var _heimdall_reinforcement_called := false
var _tutorial_siege_line_ids: Array[int] = []

func create_sim(difficulty: String) -> Sim:
	var cfg := {"blue_flag": true, "red_flag": false, "tutorial": true,
		"red": [], "blue": [{"id": "heavydock"}, {"id": "miningdock"}, {"id": "lab"}, {"id": "defense"}, {"id": "torpedo"}, {"id": "raytower"}],
		"lane": DB.H0, "width": DB.H0, "disable_director": true, "tutorial_aggressive": true, "eng": {}}
	var battle := Sim.new(difficulty, true, cfg)
	battle.stance = "hold"
	battle.wing_free = false
	battle.F.blue.ay = DB.H * 0.68
	var opening_allies := battle.spawn_group("blue", [{"id": "vanguard"}, {"id": "aegis"}], DB.H * 0.68, false, true)
	_set_tutorial_roles(battle, opening_allies)
	return battle


## The Aegis is the forward screen; the heavier Vanguard follows immediately behind it.
func _set_tutorial_roles(battle: Sim, group: Array) -> void:
	for ally in group:
		if ally.ship == "aegis":
			ally.role = "front"
		elif ally.ship == "vanguard":
			ally.role = "mid"
	battle.formation("blue", 0.0)

func begin(battle: Sim, interface: Hud) -> void:
	sim = battle
	hud = interface
	home = sim.flag.blue.pos
	_tutorial_blue_structures_initial = sim.stations.filter(func(st): return st.team == "blue" and st.alive).size()
	relay = sim.relays.back().pos if not sim.relays.is_empty() else Vector2(DB.CX + 150.0, DB.H * 0.52)
	if sim.captain != null:
		var captain := sim.captain
		var warp_duration: float = Sim.WARP_T[DB.ship_class(captain.ship)]
		captain.arrive = 1.0
		captain.warp_t = warp_duration
		sim.fx.warp_in(captain.pos, captain.rot, captain.length, DB.TEAMS.blue.e, warp_duration)
		hud.world.focus_brief(captain.pos, warp_duration + 0.8)
	hud.comms_box.say("opening_station", "home", "")
	hud.banner("PROLOGUE · EARTH STATION", Color("#1fd4c8"), 5.0)
	_instruction("ENGINEERING · REFIT BAY", "Before departure, fit the supplied Kinetic Battery to your Falcon's first weapon hardpoint.", [["Fit Kinetic Battery", _perform_refit]])

func update(dt: float) -> void:
	if _disposed or finished or sim == null:
		return
	stage_t += dt
	marker_t -= dt
	if stage in [Stage.OUTBOUND, Stage.RETURN_HOME] and marker_t <= 0.0:
		marker_t = 3.0
		var target: Vector2 = relay if stage == Stage.OUTBOUND else home
		sim.fx.ring(target, 18.0, 64.0, Color("#1fd4c8"), 0.7, 2.5)
	if sim.captain != null and not sim.captain.alive:
		sim.captain.alive = true
		sim.captain.hp = maxf(1.0, sim.captain.maxhp * 0.2)
		sim.over = ""
		sim.lost_by = ""
	match stage:
		Stage.OUTBOUND:
			if sim.captain != null and sim.captain.pos.distance_to(relay) < 105.0:
				stage = Stage.RELAY_INTERACTION
				_instruction("LUNAR RELAY · INTERACTION", "The beacon is within reach. Recover the navigation core from its signal cache.", [["Recover navigation core", _recover_relay]])
		Stage.RETURN_HOME:
			if sim.captain != null and sim.captain.pos.distance_to(home) < 210.0:
				stage = Stage.PATROL
				stage_t = 0.0
				sim.stance = "push" # allied patrol ships should intercept the contacts, not sit at the base
				hud.world.clear_tutorial_waypoint()
				hud.comms_box.say("opening_return", "home", "")
				hud.comms_box.say("opening_contact", "command", "")
				hud.comms_box.say("opening_patrol", "home", "")
				sim.F.blue.ay = DB.H * 0.67
				var patrol_allies := sim.spawn_group("blue", [{"id": "aegis", "ace": "Commander Mira Solenne"}, {"id": "vanguard"}], DB.H * 0.67, false, true)
				_set_tutorial_roles(sim, patrol_allies)
				_spawn(["wasp", "vanguard", "hornet"], DB.H * 0.31)
				hud.world.focus_brief(Vector2(DB.CX, DB.H * 0.31), 5.5)
				hud.banner("PATROL CONTACT · HOSTILES DROPPING IN", Color("#1fd4c8"), 6.0)
		Stage.PATROL:
			if sim.units.filter(func(u): return u.alive and u.team == "red").is_empty() and sim.pending_warps.filter(func(w): return w.team == "red").is_empty():
				stage = Stage.FALSE_ALARM
				stage_t = 0.0
				hud.comms_box.say("opening_false_alarm", "home", "")
				hud.banner("PATROL CLEARED · ALL CLEAR", Color("#1fd4c8"), 4.0)
		Stage.FALSE_ALARM:
			if stage_t >= 9.0:
				stage = Stage.SIEGE
				stage_t = 0.0
				sim.stance = "push"
				siege_t = 0.0
				hud.comms_box.say("opening_anomaly", "command", "")
				hud.comms_box.say("opening_nemesis", "red", "", {"ace": NEMESIS})
				# The siege fleet is visible on approach. No siege dialogue until it reaches
				# the station and the station is actually destroyed.
				# Kessa commands the heavy Anvil siege hull, not a disposable escort.
				# Hostile siege forces enter from the far map edge, not beside Earth Station.
				# The line's depth places every hull safely inside the upper deployment boundary.
				var first_wave_y: float = 200.0
				var first_siege_line := _spawn(["vanguard", "aegis", "vanguard", "hornet", "lancer", "bombard", "anvil"], first_wave_y, true)
				if first_siege_line >= 0:
					_tutorial_siege_line_ids.append(first_siege_line)
				_focus_siege_arrival(first_wave_y)
		Stage.SIEGE:
			siege_t += dt
			# Emergency support arrives after the base has lost three structures.
			var blue_structures_remaining: int = sim.stations.filter(func(st): return st.team == "blue" and st.alive).size()
			if not _emergency_allies_called and _tutorial_blue_structures_initial - blue_structures_remaining >= 3:
				_emergency_allies_called = true
				var friendly_entry_y: float = DB.H * 0.78
				var support_group: Array = [
					{"id": "falchion"}, {"id": "falchion"},
					{"id": "lancer"}, {"id": "lancer"},
					{"id": "bastion", "ace": BASTION_COMMANDER, "vessel_name": "Resolute"}
				]
				sim.queue_tutorial_warp_group("blue", support_group, friendly_entry_y, 0.42)
				hud.comms_box.say("opening_emergency_allies", "home", "")
				hud.comms_box.say("opening_bastion_arrival", "blue", "bastion", {"ace": BASTION_COMMANDER})
				hud.banner("ALLIED BATTLE GROUP · BASTION CLASS SIGNATURE", Color("#1fd4c8"), 6.0)
			# The counterattack escalates only after both scripted Anvil dreadnoughts are destroyed.
			# Only the two scripted tutorial waves count; fallback Anvils cannot block the trigger.
			var tutorial_anvils: Array = sim.units.filter(func(u): return u.ship == "anvil" and u.team == "red" and _tutorial_siege_line_ids.has(u.line))
			var anvils_destroyed: int = tutorial_anvils.filter(func(u): return not u.alive).size()
			if not _heimdall_reinforcement_called and tutorial_anvils.size() >= 2 and anvils_destroyed >= 2:
				_heimdall_reinforcement_called = true
				var enemy_entry_y: float = DB.H * 0.08
				var hostile_group: Array = [
					{"id": "heimdall", "ace": HEIMDALL_COMMANDER, "vessel_name": "Judgement"},
					{"id": "hive"}, {"id": "hive"}
				]
				sim.queue_tutorial_warp_group("red", hostile_group, enemy_entry_y, 0.5)
				hud.comms_box.say("opening_heimdall_taunt", "red", "heimdall", {"ace": HEIMDALL_COMMANDER, "bastion": BASTION_COMMANDER})
				hud.banner("HOSTILE EXPERIMENTAL SIGNATURE · HEIMDALL + HIVE CARRIERS", Color("#d8323c"), 7.0)
				_focus_siege_arrival(enemy_entry_y)
			var siege_ships: Array = sim.units.filter(func(u): return u.alive and u.team == "red" and u.def.get("siege", 0))
			if not _siege_critical_said and sim.flag.blue.alive and sim.flag.blue.hp <= sim.flag.blue.maxhp * 0.45:
				_siege_critical_said = true
				hud.comms_box.say("opening_station_critical", "home", "")
				hud.banner("EARTH STATION · STRUCTURAL FAILURE", Color("#d8323c"), 6.0)
			if not _siege_charge_said:
				for siege_ship in siege_ships:
					var siege_target = sim._siege_target(siege_ship)
					if siege_target != null and siege_target.team == "blue" and siege_ship.pos.distance_to(siege_target.pos) <= siege_ship.def.rng + 35.0:
						_siege_charge_said = true
						sim.cinematic.emit(siege_target.pos)
						hud.comms_box.say("opening_charge", "home", "")
						break
			if not _siege_wave_two and siege_t >= 22.0:
				_siege_wave_two = true
				hud.comms_box.say("opening_wave_two", "command", "")
				# Reinforcements use the same remote entry edge; never materialise near the base.
				var second_wave_y: float = 200.0
				var second_siege_line := _spawn(["anvil", "bombard", "breacher", "aegis", "vanguard", "lancer", "hornet"], second_wave_y)
				if second_siege_line >= 0:
					_tutorial_siege_line_ids.append(second_siege_line)
				_focus_siege_arrival(second_wave_y)
			elif sim.flag.blue.alive and siege_t >= _siege_reinforce_at and siege_ships.is_empty():
				# Keep the scripted siege moving if the player destroys an entire wave.
				_siege_reinforce_at = siege_t + 18.0
				_spawn(["anvil", "bombard", "breacher"], 200.0)
				_focus_siege_arrival(200.0)
			if not sim.flag.blue.alive:
				stage = Stage.EVACUATION
				stage_t = 0.0
				if not _base_fall_said:
					_base_fall_said = true
					hud.comms_box.say("opening_siege", "home", "")
					for structure in sim.stations.duplicate():
						if structure.team == "blue":
							sim.station_down(structure)
					for ally in sim.units:
						if ally.alive and ally.team == "blue" and not ally.captain:
							sim.warp_out(ally)
					hud.comms_box.say("opening_station_fall", "home", "")
					hud.comms_box.say("opening_evac", "blue", "falchion")
					hud.banner("EARTH STATION DESTROYED · EVACUATE", Color("#d8323c"), 8.0)
		Stage.EVACUATION:
			if stage_t >= 9.0:
				finished = true
				stage = Stage.COMPLETE

func _offer_mission() -> void:
	stage = Stage.ACCEPT_MISSION
	hud.comms_box.say("opening_mission", "home", "", {"node": "Lunar Relay"})
	_instruction("EARTH COMMAND · NEW ASSIGNMENT", "Accept the routine retrieval: travel to the Lunar Relay, recover its navigation core, and return to Earth Station.", [["Accept mission", _accept_mission]])

func _perform_refit() -> void:
	hud.get_tree().paused = false
	var refit := Engineering.fresh()
	var result := Engineering.fit_at(refit, 0, "w", 0)
	if result == "":
		sim.refit_captain(refit)
		hud.comms_box.say("opening_refit", "command", "")
		_offer_mission()
	else:
		hud.show_toast(result)

func _recover_relay() -> void:
	hud.get_tree().paused = false
	hud.comms_box.say("opening_objective", "home", "")
	stage = Stage.RETURN_HOME
	stage_t = 0.0
	hud.world.set_tutorial_waypoint(home, "EARTH STATION · RETURN", "home")
	hud.banner("RETURN TO EARTH STATION · CLICK IN SPACE TO SET COURSE", Color("#1fd4c8"), 7.0)
	_instruction("RETURN FLIGHT · NAVIGATION", "Follow the gold waypoint back to Earth Station. Click open space to plot a course; your ship turns before it accelerates.", [["Understood · return", _resume_flight]])

func _resume_flight() -> void:
	hud.get_tree().paused = false

func _accept_mission() -> void:
	hud.get_tree().paused = false
	stage = Stage.OUTBOUND
	stage_t = 0.0
	hud.show_toast("Mission accepted · Lunar Relay")
	hud.world.set_tutorial_waypoint(relay, "LUNAR RELAY · NAVIGATION CORE", "relay")
	hud.banner("REACH THE LUNAR RELAY · CLICK IN SPACE TO SET COURSE", Color("#1fd4c8"), 7.0)
	_instruction("FLIGHT CONTROLS · PLOT A COURSE", "Click open space to set your destination. The Falcon must turn to face its course before accelerating. Follow the cyan Lunar Relay waypoint.", [["Understood · begin flight", _resume_flight]])

## Instruction cards stay available while the battle simulation continues underneath.
func _instruction(title: String, body: String, options: Array) -> void:
	hud.show_event(title, body, options)


## Stage the camera on the remote hostile entry edge so the player sees the fleet arrive.
## A small zoom-in gives the camera room to pan while its map-edge clamp remains active.
func _focus_siege_arrival(y: float) -> void:
	if hud == null or hud.world == null:
		return
	hud.world.zoom_k = maxf(hud.world.zoom_k, 1.25)
	hud.world._apply_zoom()
	# Focus on the nearest legal camera centre at the map edge. Asking the camera
	# to reach the off-map-centre spawn coordinate would fight the edge clamp.
	var half_view: Vector2 = hud.world._half_view()
	var focus_point := Vector2(
		clampf(DB.CX, half_view.x, DB.W - half_view.x),
		clampf(y - 32.0, half_view.y, DB.H - half_view.y)
	)
	hud.world.focus_brief(focus_point, 8.0)

func _spawn(ids: Array, y: float, name_nemesis := false) -> int:
	var ships: Array = []
	for sid in ids:
		if DB.U.has(sid):
			ships.append({"id": sid})
	if name_nemesis and not ships.is_empty():
		ships[ships.size() - 1]["ace"] = NEMESIS
		ships[ships.size() - 1]["vessel_name"] = "The Eternity"
	if ships.is_empty():
		return -1
	# Tutorial waves arrive in one ordered battle line. This prevents each warp-in
	# from reshuffling ships that already arrived into a different slot.
	var size_rank := {"light": 0, "medium": 1, "large": 2, "capital": 3}
	ships.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_rank: int = int(size_rank.get(DB.ship_class(str(a.get("id", ""))), 3))
		var b_rank: int = int(size_rank.get(DB.ship_class(str(b.get("id", ""))), 3))
		return a_rank < b_rank
	)
	var red_active: bool = sim.units.any(func(u): return u.alive and u.team == "red")
	var red_warping: bool = sim.pending_warps.any(func(w): return w.team == "red")
	var spawn_y: float = y
	if not red_active and not red_warping:
		sim.F.red.ay = spawn_y
	var line_id: int = sim.new_line("red", 0.0, float(ships.size()) * 72.0, spawn_y)
	sim.warp_line(line_id, ships)
	return line_id

func dispose() -> void:
	_disposed = true
	sim = null
	hud = null
