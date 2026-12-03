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
	world.start(battle)
	hud.setup(battle, world)
	prologue.begin(battle, hud)
	_check(prologue.stage == Prologue.Stage.REFIT, "Prologue did not begin at the refit step.")
	_check(get_tree().paused, "The opening instruction did not pause the simulation.")
	_check(not hud.comms_box.text_l.text.strip_edges().is_empty(), "The opening command text is blank while the instruction pauses gameplay.")
	_check(hud.comms_box.text_l.custom_minimum_size.y >= 30.0, "Comms dialogue has no reserved visible text height.")
	_check(hud.comms_box.size.y >= 94.0, "The comms panel is too short to show its dialogue line.")

	# Exercise the same callbacks wired to the tutorial's instruction buttons.
	prologue._perform_refit()
	_check(prologue.stage == Prologue.Stage.ACCEPT_MISSION, "Refit did not advance to mission acceptance.")
	_check(get_tree().paused, "Mission acceptance instruction did not pause the simulation.")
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
	var patrol := battle.units.filter(func(u): return u.alive and u.team == "red")
	_check(patrol.size() == 3, "Expected the authored three-ship patrol, found %d." % patrol.size())

	# Clear the patrol, allow the false alarm beat, then inspect the named siege fleet.
	for enemy in patrol:
		enemy.alive = false
	prologue.update(0.1)
	_check(prologue.stage == Prologue.Stage.FALSE_ALARM, "Clearing the patrol did not trigger the false alarm.")
	prologue.update(9.1)
	_check(prologue.stage == Prologue.Stage.SIEGE, "The false alarm did not transition into the station siege.")
	var first_wave := battle.units.filter(func(u): return u.alive and u.team == "red")
	var kessa := first_wave.filter(func(u): return u.ship == "anvil" and u.ace == Prologue.NEMESIS)
	_check(first_wave.size() == 7, "The first siege escort should contain seven ships; found %d." % first_wave.size())
	_check(kessa.size() == 1, "Admiral Kessa Vorn was not assigned to the Anvil siege ship.")

	# Verify the structural-failure threshold and the timed second wave.
	battle.flag.blue.hp = battle.flag.blue.maxhp * 0.40
	prologue.update(0.1)
	_check(prologue._siege_critical_said, "Critical station warning did not trigger below 45% integrity.")
	prologue.update(22.0)
	var siege_total := battle.units.filter(func(u): return u.alive and u.team == "red").size()
	_check(prologue._siege_wave_two and siege_total >= 8, "The second siege wave did not arrive at 22 seconds.")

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
