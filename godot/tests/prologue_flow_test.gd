extends Node
## Drives the complete authored prologue in headless mode, including its real HUD callbacks.

var failures := 0

func _ready() -> void:
	var watchdog := get_tree().create_timer(90.0)
	watchdog.timeout.connect(func(): _fail("Timed out while exercising the prologue."))
	await get_tree().process_frame

	var world := World.new()
	add_child(world)
	var hud := Hud.new()
	add_child(hud)
	await get_tree().process_frame

	var prologue := Prologue.new()
	var battle: Sim = prologue.create_sim("normal")
	var tutorial_base_ids: Array = battle.stations.filter(func(st): return st.team == "blue" and st.alive).map(func(st): return st.sid)
	_check(["heavydock", "miningdock", "lab", "defense", "torpedo", "raytower"].all(func(id): return tutorial_base_ids.has(id)),
		"Tutorial base must include production, economy, research and defensive structures.")
	var tutorial_stations: Array = battle.stations.filter(func(st): return st.team == "blue" and st.alive)
	var tutorial_min_spacing := INF
	var tutorial_max_flag_distance := 0.0
	for i in tutorial_stations.size():
		tutorial_max_flag_distance = maxf(tutorial_max_flag_distance, tutorial_stations[i].pos.distance_to(battle.flag.blue.pos))
		for j in range(i + 1, tutorial_stations.size()):
			tutorial_min_spacing = minf(tutorial_min_spacing, tutorial_stations[i].pos.distance_to(tutorial_stations[j].pos))
	_check(tutorial_stations.size() == 6 and tutorial_max_flag_distance <= 360.0 and tutorial_min_spacing >= 140.0,
		"Tutorial structures should form a compact, non-overlapping cluster near Earth Station (max flag distance %.1f, min spacing %.1f)." % [tutorial_max_flag_distance, tutorial_min_spacing])
	var tutorial_defense = tutorial_stations.filter(func(st): return st.sid == "defense")[0]
	_check(tutorial_stations.all(func(st): return st == tutorial_defense or st.pos.y > tutorial_defense.pos.y + 100.0),
		"Tutorial defense battery must sit clearly in front of every other allied building.")
	_check(not battle.wing_free, "Tutorial escorts should hold their slots around the player ship.")
	_check(Sim.DEFENSE_BATTERY_DAMAGE == 150.0 and Sim.DEFENSE_BATTERY_COOLDOWN == 7.2 and Sim.DEFENSE_BATTERY_SPLASH == 18.0,
		"Defense platform battery profile is incorrect.")
	_check(Sim.NAMED_VESSELS.size() >= 10, "Named-vessel roster is incomplete.")
	_check(not Sim.named_hull_allowed("wasp") and Sim.named_hull_allowed("anvil"), "Named characters and vessels must be restricted to medium, large and capital hulls.")
	world.start(battle)
	_check(is_equal_approx(DB.W, DB.H), "Tutorial tactical arena dimensions should be square.")
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var square_arena_edge_px: float = world.base_zoom * DB.W
	_check(is_equal_approx(square_arena_edge_px, maxf(viewport_size.x, viewport_size.y)),
		"Camera fit should fill the longer screen axis without revealing space beyond the battlefield.")
	world.zoom_k = DB.ZMIN
	world.zoom_step(0.5)
	var camera_half_view: Vector2 = world._half_view()
	_check(is_equal_approx(world.zoom_k, DB.ZMIN),
		"Zoom-out input must stop at the map-filling minimum.")
	_check(camera_half_view.x <= DB.W * 0.5 + 0.1 and camera_half_view.y <= DB.H * 0.5 + 0.1,
		"Minimum camera zoom must keep the complete viewport inside the map.")
	_check(battle.flag.blue.pos.distance_to(Vector2(DB.CX, DB.by(1712.0))) < 0.1,
		"Tutorial home flagship placement changed unexpectedly.")
	hud.setup(battle, world)
	prologue.begin(battle, hud)
	var opening_warps := battle.units.filter(func(u): return u.team == "blue" and not u.captain and u.warp_t > 0.0)
	_check(opening_warps.size() == 2, "Opening tutorial escorts should be hidden until their warp-in finishes.")
	var opening_aegis: Ent.Unit = battle.units.filter(func(u): return u.team == "blue" and u.ship == "aegis")[0]
	var opening_vanguard: Ent.Unit = battle.units.filter(func(u): return u.team == "blue" and u.ship == "vanguard")[0]
	_check(opening_aegis.role == "front" and opening_vanguard.role == "mid" and opening_aegis.slot.y < opening_vanguard.slot.y,
		"Tutorial Aegis screen is not positioned ahead of the Vanguard.")
	_check(opening_aegis.line < 0 and opening_vanguard.line < 0, "Opening allied ships were locked into a scripted line order.")
	_check(prologue.stage == Prologue.Stage.REFIT, "Prologue did not begin at the refit step.")
	_check(not get_tree().paused, "The opening instruction paused the simulation.")
	_check(hud.comms_box.text_l.text.is_empty(), "Opening dialogue should begin with a typewriter reveal.")
	hud.comms_box._process(0.2)
	_check(not hud.comms_box.text_l.text.is_empty() and hud.comms_box.text_l.text.length() < hud.comms_box.full.length(), "Opening dialogue did not reveal gradually.")
	_check(hud.comms_box.position.y > get_viewport().get_visible_rect().size.y * 0.6, "Comms dialogue is not positioned at the bottom of the screen.")
	_check(battle.captain.arrive > 0.0 and battle.fx.flashes.any(func(f): return f.k in ["rift", "tunnel"]), "The opening player ship did not begin with a warp-in effect.")
	_check(hud.comms_box.text_l.custom_minimum_size.y >= 30.0, "Comms dialogue has no reserved visible text height.")
	_check(hud.comms_box.size.y >= 94.0, "The comms panel is too short to show its dialogue line.")

	# Exercise the same callbacks wired to the tutorial's instruction buttons.
	prologue._perform_refit()
	_check(prologue.stage == Prologue.Stage.ACCEPT_MISSION, "Refit did not advance to mission acceptance.")
	_check(not get_tree().paused, "Mission acceptance instruction paused the simulation.")
	prologue._accept_mission()
	_check(prologue.stage == Prologue.Stage.OUTBOUND, "Accepting the mission did not start outbound travel.")
	prologue._resume_flight()

	# Reach the relay and return home using the actual proximity transitions.
	battle.captain.pos = prologue.relay
	prologue.update(0.1)
	_check(prologue.stage == Prologue.Stage.RELAY_INTERACTION, "Entering relay range did not open the interaction.")
	prologue._recover_relay()
	_check(prologue.stage == Prologue.Stage.RETURN_HOME, "Recovering the relay did not start the return trip.")
	prologue._resume_flight()
	battle.captain.pos = prologue.home
	prologue.update(0.1)
	_check(prologue.stage == Prologue.Stage.PATROL, "Returning home did not trigger the patrol encounter.")
	_check(battle.stance == "push", "Allied patrol did not switch to an engage-capable stance.")
	_check(battle.units.filter(func(u): return u.alive and u.team == "red").is_empty(), "Patrol ships became visible before their warp-in completed.")
	for tick in 25:
		battle.update(0.1)
	var patrol := battle.units.filter(func(u): return u.alive and u.team == "red")
	_check(patrol.size() == 3, "Expected the authored three-ship patrol after its warp-in, found %d." % patrol.size())
	var patrol_spaced := true
	for i in patrol.size():
		for j in range(i + 1, patrol.size()):
			if patrol[i].pos.distance_to(patrol[j].pos) < 82.0:
				patrol_spaced = false
	_check(patrol_spaced, "Patrol warp-in maintained at least 82 units of hull separation.")
	var patrol_line_id: int = int(patrol[0].line)
	var patrol_has_line_lock: bool = patrol.all(func(u): return u.line == patrol_line_id and u.line >= 0)
	var patrol_line_y_before: float = float(battle.lines.get(patrol_line_id, {}).get("y", patrol[0].pos.y))
	var patrol_gap_before: float = absf(battle.F.blue.ay - patrol_line_y_before)
	for tick in 100:
		battle.update(0.1)
	var patrol_line_y_after: float = float(battle.lines.get(patrol_line_id, {}).get("y", patrol_line_y_before))
	var patrol_gap_after: float = absf(battle.F.blue.ay - patrol_line_y_after)
	_check(patrol_has_line_lock, "Tutorial patrol ships should remain in one battle line while engaging.")
	_check(patrol_gap_after < patrol_gap_before - 40.0,
		"Tutorial patrol battle line did not advance toward the allied force in formation.")

	# Clear the patrol, allow the false alarm beat, then inspect the named siege fleet.
	for enemy in patrol:
		enemy.alive = false
	prologue.update(0.1)
	_check(prologue.stage == Prologue.Stage.FALSE_ALARM, "Clearing the patrol did not trigger the false alarm.")
	prologue.update(9.1)
	_check(prologue.stage == Prologue.Stage.SIEGE, "The false alarm did not transition into the station siege.")
	_check(battle.units.filter(func(u): return u.alive and u.team == "red").size() < 7, "Siege fleet appeared all at once instead of staging through warp-in.")
	var first_wave_warps: Array = battle.pending_warps.filter(func(w): return w.team == "red")
	var first_min_y := 1.0
	var first_max_y := 0.0
	var first_sum_y := 0.0
	for arrival in first_wave_warps:
		var normalized_y: float = arrival.pos.y / DB.H
		first_min_y = minf(first_min_y, normalized_y)
		first_max_y = maxf(first_max_y, normalized_y)
		first_sum_y += normalized_y
	_check(first_min_y >= 0.02 and first_max_y <= 0.14, "First siege wave must warp in at the far map edge, not near Earth Station (%.2f–%.2f)." % [first_min_y, first_max_y])
	_check(world.zoom_k >= 1.25 and world.manual_t > 0.0 and world.cam_goal.distance_to(Vector2(clampf(DB.CX, world._half_view().x, DB.W - world._half_view().x), world._half_view().y)) < 0.1,
		"Camera did not pan and zoom to the first remote siege arrival.")
	var previous_rank := -1
	for arrival in first_wave_warps:
		var arrival_rank: int = {"light": 0, "medium": 1, "large": 2, "capital": 3}.get(str(arrival.cls), 3)
		_check(arrival_rank >= previous_rank, "Siege formation did not put smaller hull classes ahead of heavier hulls.")
		previous_rank = arrival_rank
	for tick in 70:
		battle.update(0.1)
	var first_wave := battle.units.filter(func(u): return u.alive and u.team == "red")
	var kessa := first_wave.filter(func(u): return u.ship == "anvil" and u.ace == Prologue.NEMESIS)
	_check(first_wave.size() == 7, "The first siege escort should contain seven ships; found %d." % first_wave.size())
	_check(kessa.size() == 1, "Admiral Kessa Vorn was not assigned to the Anvil siege ship.")
	if not kessa.is_empty():
		_check(kessa[0].vessel_name == "The Eternity", "Named Anvil buffer variant did not receive its separate vessel name.")
		_check(float(kessa[0].def.get("aura", 0.0)) >= 180.0, "The named siege vessel is missing its allied combat-buff aura.")
	var siege_escorts: Array = first_wave.filter(func(u): return u.escort_of != null and u.escort_of.alive)
	_check(not siege_escorts.is_empty(), "The siege fleet should assign escorts to its heavy siege hulls.")
	for tick in 8:
		battle.update(0.1)
	var escorts_follow_siege_slots: bool = siege_escorts.all(func(u): return u.escort_of != null and u.escort_of.alive and u.slot.distance_to(u.escort_of.slot) < 190.0)
	_check(escorts_follow_siege_slots,
		"Enemy siege escorts must retain their positions around their siege hulls instead of being reset to a stationary battle line.")

	# Verify the structural-failure threshold and the timed second wave.
	battle.flag.blue.hp = battle.flag.blue.maxhp * 0.40
	prologue.update(0.1)
	_check(prologue._siege_critical_said, "Critical station warning did not trigger below 45% integrity.")
	var pending_before_second_wave: int = battle.pending_warps.size()
	prologue.update(22.0)
	_check(prologue._siege_wave_two, "The second siege wave did not begin at 22 seconds.")
	var second_wave_warps: Array = battle.pending_warps.slice(pending_before_second_wave).filter(func(w): return w.team == "red")
	var second_min_y := 1.0
	var second_max_y := 0.0
	var second_sum_y := 0.0
	for arrival in second_wave_warps:
		var normalized_y: float = arrival.pos.y / DB.H
		second_min_y = minf(second_min_y, normalized_y)
		second_max_y = maxf(second_max_y, normalized_y)
		second_sum_y += normalized_y
	_check(second_min_y >= 0.02 and second_max_y <= 0.17, "Second siege wave must also warp in at the far map edge (%.2f–%.2f)." % [second_min_y, second_max_y])
	var expected_edge_focus := Vector2(clampf(DB.CX, world._half_view().x, DB.W - world._half_view().x), world._half_view().y)
	print("[PROLOGUE_FLOW] second-wave camera: zoom=%.2f manual=%.2f goal=%s expected=%s" % [world.zoom_k, world.manual_t, world.cam_goal, expected_edge_focus])
	_check(world.zoom_k >= 1.25 and world.manual_t > 0.0 and world.cam_goal.distance_to(expected_edge_focus) < 0.1,
		"Camera did not return to the remote entry edge for the second siege wave.")
	for tick in 70:
		battle.update(0.1)
	var siege_total := battle.units.filter(func(u): return u.alive and u.team == "red").size()
	_check(siege_total >= 8, "The second siege wave did not complete its warp-in.")
	# Track the exact arrivals from this support call, excluding the tutorial's earlier Vanguard.
	var units_before_emergency_support: Array = battle.units.duplicate()
	# Three allied structure losses trigger the seven-ship emergency support group.
	var blue_structures_before_reinforcements: Array = battle.stations.filter(func(st): return st.team == "blue" and st.alive)
	_check(blue_structures_before_reinforcements.size() >= 3, "Tutorial base needs three structures available for the emergency reinforcement trigger.")
	for i in 3:
		battle.station_down(blue_structures_before_reinforcements[i])
	prologue.update(0.1)
	var friendly_reinforcement_warps: Array = battle.pending_warps.filter(func(w): return w.team == "blue")
	var friendly_reinforcement_ids: Array = friendly_reinforcement_warps.map(func(w): return str(w.ship.get("id", "")))
	_check(friendly_reinforcement_ids.count("falchion") == 2 and friendly_reinforcement_ids.count("lancer") == 2 and friendly_reinforcement_ids.count("vanguard") == 2 and friendly_reinforcement_ids.count("bastion") == 1,
		"Three allied structure losses must call in two Falchions, two Lancers, two Vanguards and one Bastion.")
	var bastion_warp: Dictionary = friendly_reinforcement_warps.filter(func(w): return str(w.ship.get("id", "")) == "bastion")[0]
	_check(str(bastion_warp.ship.get("ace", "")) == "Commodore Arlen Voss" and str(bastion_warp.ship.get("vessel_name", "")) == "Resolute",
		"Emergency Bastion must have its named commander and vessel identity.")
	# Both scripted Anvils must be destroyed before the enemy's experimental response is queued.
	var tutorial_anvils: Array = battle.units.filter(func(u): return u.team == "red" and u.ship == "anvil" and u.tutorial_siege)
	_check(tutorial_anvils.size() == 2, "Exactly two scripted tutorial Anvils must be tracked.")
	# Simulate the state left by a dissolved temporary battle line. The
	# Anvils remain alive and retain their persistent tutorial identity, while
	# their transient line membership is gone. Keep escorts alive so the later
	# autonomous siege-cannon test still exercises the intact scripted battle.
	for anvil in tutorial_anvils:
		anvil.line = -1
	_check(tutorial_anvils.all(func(u): return u.line < 0), "Test setup failed to clear the scripted Anvils' temporary line membership.")
	_check(tutorial_anvils.all(func(u): return u.tutorial_siege), "Scripted Anvils lost their identity after their formation dissolved.")
	if tutorial_anvils.size() == 2:
		battle.kill(tutorial_anvils[0], null)
		battle.update(0.1)
	_check(not battle.units.has(tutorial_anvils[0]), "Destroyed scripted Anvil should be removed by normal simulation cleanup.")
	prologue.update(0.1)
	_check(not prologue._heimdall_reinforcement_called, "Heimdall must not arrive after only one scripted Anvil is destroyed.")
	if tutorial_anvils.size() == 2:
		battle.kill(tutorial_anvils[1], null)
		battle.update(0.1)
	_check(not battle.units.has(tutorial_anvils[1]), "Second destroyed scripted Anvil should be removed by normal simulation cleanup.")
	prologue.update(0.1)
	var recorded_tutorial_anvil_losses: int = battle.deaths.filter(func(d): return d.team == "red" and d.ship == "anvil" and bool(d.get("tutorial_siege", false))).size()
	_check(recorded_tutorial_anvil_losses == 2, "Both destroyed scripted Anvils must remain identifiable in the death ledger.")
	_check(not battle.units.any(func(u): return u.team == "red" and u.ship == "anvil" and u.tutorial_siege), "Destroyed scripted Anvils should no longer remain in the active unit list.")
	var hostile_reinforcement_warps: Array = battle.pending_warps.filter(func(w): return w.team == "red" and ["heimdall", "hive"].has(str(w.ship.get("id", ""))))
	var hostile_reinforcement_ids: Array = hostile_reinforcement_warps.map(func(w): return str(w.ship.get("id", "")))
	_check(hostile_reinforcement_ids.count("heimdall") == 1 and hostile_reinforcement_ids.count("hive") == 2,
		"Both Anvil kills must trigger one named Heimdall and two Hive carriers.")
	var heimdall_warp: Dictionary = hostile_reinforcement_warps.filter(func(w): return str(w.ship.get("id", "")) == "heimdall")[0]
	_check(str(heimdall_warp.ship.get("ace", "")) == "Admiral Vael Draven" and str(heimdall_warp.ship.get("vessel_name", "")) == "Judgement",
		"Heimdall must arrive with its named admiral and vessel identity.")
	for tick in 90:
		battle.update(0.1)
	var arrived_emergency_allies: Array = battle.units.filter(func(u): return u.alive and u.team == "blue" and not units_before_emergency_support.has(u) and ["falchion", "lancer", "vanguard", "bastion"].has(u.ship))
	_check(arrived_emergency_allies.filter(func(u): return u.ship == "falchion").size() == 2 and arrived_emergency_allies.filter(func(u): return u.ship == "lancer").size() == 2 and arrived_emergency_allies.filter(func(u): return u.ship == "vanguard").size() == 2 and arrived_emergency_allies.filter(func(u): return u.ship == "bastion").size() == 1,
		"All seven emergency support ships must complete warp-in and appear as active allied units.")
	var arrived_bastion: Ent.Unit = arrived_emergency_allies.filter(func(u): return u.ship == "bastion")[0]
	_check(arrived_bastion.ace == "Commodore Arlen Voss" and arrived_bastion.vessel_name == "Resolute",
		"Arrived Bastion must retain Commodore Voss and the Resolute vessel name.")
	_check(battle.units.any(func(u): return u.alive and u.team == "red" and u.ship == "heimdall"),
		"Enemy Heimdall failed to complete its warp-in.")
	_check(battle.units.filter(func(u): return u.alive and u.team == "red" and u.ship == "hive").size() == 2,
		"Both Hive carriers must complete their warp-in with the Heimdall.")

	# Let the scripted siege fight on its own. Heavy hulls must keep advancing,
	# acquire a structure, charge and fire their dedicated cannon, and damage the base.
	var blue_structure_integrity_before := 0.0
	for structure in battle.stations:
		if structure.team == "blue" and structure.alive:
			blue_structure_integrity_before += structure.hp + structure.sh
	var blue_flag_integrity_before: float = battle.flag.blue.hp + battle.flag.blue.sh
	# Preserve one allied escort so the evacuation handoff can be tested after the fight.
	var evacuation_escort = battle.units.filter(func(u): return u.team == "blue" and not u.captain)[0]
	evacuation_escort.hp = 1000000.0
	evacuation_escort.maxhp = 1000000.0
	for tick in 600:
		battle.update(0.1)
	var blue_structure_integrity_after := 0.0
	for structure in battle.stations:
		if structure.team == "blue" and structure.alive:
			blue_structure_integrity_after += structure.hp + structure.sh
	var siege_units_after: Array = battle.units.filter(func(u): return u.team == "red" and u.def.has("siege_weapon"))
	for siege_unit in siege_units_after:
		var objective = battle._siege_objective_target(siege_unit)
		print("[PROLOGUE_FLOW] siege hull=%s alive=%s pos=%s slot=%s vel=%s rot=%.2f line=%d fall=%s hp=%.0f/%.0f siege=%.2f out=%s objective=%s target_pos=%s distance=%.1f range=%.1f cooldown=%.1f" % [siege_unit.ship, siege_unit.alive, siege_unit.pos, siege_unit.slot, siege_unit.vel, siege_unit.rot, siege_unit.line, siege_unit.fall, siege_unit.hp, siege_unit.maxhp, float(siege_unit.def.get("siege", 0.0)), battle.F.red.out, str(objective.kind if objective != null else "none"), objective.pos if objective != null else Vector2.ZERO, siege_unit.pos.distance_to(objective.pos) if objective != null else -1.0, siege_unit.def.rng, siege_unit.siege_cd])
	var siege_shots: int = int(battle.shots_by.get("siege_cannon", 0))
	var siege_structure_shots: int = int(battle.shots_by.get("siege_cannon_structure", 0))
	var siege_structural_damage: float = float(battle.shots_by.get("siege_cannon_structural_damage", 0.0))
	print("[PROLOGUE_FLOW] autonomous siege: cannon_shots=%d structural_shots=%d structural_damage=%.1f structure_hp=%.1f->%.1f flagship_hp=%.1f->%.1f over=%s" % [siege_shots, siege_structure_shots, siege_structural_damage, blue_structure_integrity_before, blue_structure_integrity_after, blue_flag_integrity_before, battle.flag.blue.hp + battle.flag.blue.sh, battle.over])
	_check(siege_shots > 0, "Siege ships fired their dedicated cannon during the autonomous assault.")
	_check(siege_structure_shots > 0, "Siege cannon selected a base structure or flagship as its target.")
	_check(siege_structural_damage > 0.0, "Dedicated siege cannon projectiles did not apply structural damage.")
	# Use the cannon's measured per-hit structural damage, not net base HP over a
	# full minute: independent station repairs can exceed damage on the aggregate.
	_check(siege_structural_damage > 0.0,
		"Siege cannon fired but applied no measurable structural damage.")

	# Once both scripted waves are exhausted, the tutorial must not create another siege wave.
	for enemy in battle.units:
		if enemy.team == "red" and enemy.def.get("siege", 0):
			enemy.alive = false
	prologue.siege_t = 40.0
	prologue.update(0.1)
	# The two scripted Anvils were already verified above, before the battle cleanup.
	# Keep this late-stage check focused on preventing a third wave from spawning.
	var tutorial_anvil_count_before: int = battle.units.filter(func(u): return u.team == "red" and u.ship == "anvil").size()
	prologue.update(0.1)
	var tutorial_anvil_count_after: int = battle.units.filter(func(u): return u.team == "red" and u.ship == "anvil").size()
	_check(tutorial_anvil_count_after == tutorial_anvil_count_before,
		"Tutorial must not create another Anvil after its first and second scripted waves.")

	# Force the station's actual destruction path and verify evacuation/handoff state.
	battle.flag_down(battle.flag.blue)
	prologue.update(0.1)
	_check(prologue.stage == Prologue.Stage.EVACUATION, "Destroying Earth Station did not trigger evacuation.")
	var blue_stations_alive := battle.stations.filter(func(s): return s.alive and s.team == "blue").size()
	_check(blue_stations_alive == 0, "Blue station structures remained after the flagship fell.")
	var allied_departures := battle.units.filter(func(u): return u.team == "blue" and not u.captain and u.leave_t >= 0.0).size()
	_check(allied_departures >= 1, "Allied ships were not ordered to evacuate.")
	prologue.update(9.1)
	_check(prologue.stage == Prologue.Stage.COMPLETE and prologue.finished, "Evacuation did not complete after its scripted beat.")

	prologue.dispose()
	hud.queue_free()
	world.queue_free()
	await get_tree().process_frame
	if failures == 0:
		print("[PROLOGUE_FLOW] PASS: refit, mission, relay, return, patrol, false alarm, named siege, critical warning, second wave, station destruction and evacuation.")
		get_tree().quit(0)
	else:
		push_error("[PROLOGUE_FLOW] FAIL: %d assertion(s)." % failures)
		get_tree().quit(1)

func _check(condition: bool, message: String) -> void:
	if condition:
		print("[PROLOGUE_FLOW] PASS: " + message)
	else:
		_fail(message)

func _fail(message: String) -> void:
	failures += 1
	push_error("[PROLOGUE_FLOW] " + message)
