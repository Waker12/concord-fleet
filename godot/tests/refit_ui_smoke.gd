extends Node
## Headless smoke test for the captain refit workstation and allied module shop.

var failures := 0

func _ready() -> void:
	var watchdog := get_tree().create_timer(45.0)
	watchdog.timeout.connect(func(): _fail("Refit UI smoke test timed out."))
	await get_tree().process_frame

	var campaign := Campaign.new(1802)
	var sim: Sim = CampaignBridge.make_sim(campaign, "normal")
	var world := World.new()
	add_child(world)
	world.start(sim)
	var hud := Hud.new()
	add_child(hud)
	hud.camp = campaign
	hud.setup(sim, world)
	hud.open_sheet("eng")
	await get_tree().process_frame

	if not _has_label(hud.sheet_rows, "RESULTING SHIP STATS"):
		_fail("Refit did not label the resulting ship stats.")
		return
	if not _has_label(hud.sheet_rows, "INSTALLED EQUIPMENT"):
		_fail("Refit did not identify the installed-equipment section.")
		return
	if not _has_label(hud.sheet_rows, "AVAILABLE EQUIPMENT"):
		_fail("Refit did not identify the available cargo section.")
		return
	if hud.sheet_rows.find_children("*", "ScrollContainer", true, false).size() != 0:
		_fail("Refit introduced nested scroll areas instead of one touch-scroll surface.")
		return
	var close := _find_button(hud, "Close")
	if close == null or close.custom_minimum_size.y < 56.0:
		_fail("Refit close control is below the phone-sized touch target.")
		return

	var mounts := _hardpoint_buttons(hud.sheet_rows)
	if mounts.size() != campaign.eng.w.size() + campaign.eng.u.size():
		_fail("Expected one touch button per active hardpoint, found %d." % mounts.size())
		return
	for mount in mounts:
		if mount.custom_minimum_size.x < 56.0 or mount.custom_minimum_size.y < 56.0:
			_fail("A hardpoint target is smaller than 56 logical pixels.")
			return
	for i in mounts.size():
		for j in range(i + 1, mounts.size()):
			if Rect2(mounts[i].position, mounts[i].size).intersects(Rect2(mounts[j].position, mounts[j].size)):
				_fail("Hardpoint touch targets overlap and can intercept each other's taps.")
				return

	var choose := _find_button(hud.sheet_rows, "Kinetic battery")
	if choose == null:
		_fail("Cargo did not show a named Kinetic battery selection.")
		return
	if choose.custom_minimum_size.y < 72.0:
		_fail("Cargo selection row is below the phone-sized touch target.")
		return
	choose.emit_signal("pressed")
	await get_tree().process_frame
	mounts = _hardpoint_buttons(hud.sheet_rows)
	if not mounts[0].get_meta("compatible") or mounts[2].get_meta("compatible"):
		_fail("Selected weapon did not highlight only compatible hardpoints.")
		return
	mounts[0].emit_signal("pressed")
	await get_tree().process_frame
	if campaign.eng.w[0] != "kinetic" or not campaign.eng.cargo.is_empty():
		_fail("Fitting the selected module did not update the existing refit state.")
		return
	if not hud.toast_l.text.contains("Installed Kinetic battery"):
		_fail("Successful fitting did not show confirmation feedback.")
		return
	if not sim.captain.def.w.any(func(weapon): return weapon.get("mod", "") == "kinetic"):
		_fail("The fitted module was not applied to the captain's current stats.")
		return

	campaign.eng.cargo.append("deathray")
	hud.open_sheet("eng")
	await get_tree().process_frame
	choose = _find_button(hud.sheet_rows, "Death ray")
	if choose == null:
		_fail("Cargo did not show the selected high-tier module by name.")
		return
	choose.emit_signal("pressed")
	await get_tree().process_frame
	mounts = _hardpoint_buttons(hud.sheet_rows)
	if mounts[0].get_meta("compatible"):
		_fail("A Mk 5-only module highlighted a Mk 1 hardpoint as compatible.")
		return
	mounts[0].emit_signal("pressed")
	if hud.fit_pick != 0 or campaign.eng.w[0] != "kinetic":
		_fail("A rejected fit lost its selection or changed the installed loadout.")
		return
	if not hud.toast_l.text.contains("needs a Mk 5 hull"):
		_fail("An incompatible fit did not explain its hull requirement.")
		return

	var node: Dictionary = campaign.nodes[campaign.player.node]
	node.owner = Campaign.TEAM_ALLY
	node.structs.append({"id": "citadel", "hp": 400.0})
	sim.salvage = 1000
	campaign.salvage = 1000
	var salvage_before: int = sim.salvage
	hud.hub_tab = "shop"
	hud.open_sheet("station")
	await get_tree().process_frame
	var purchase := _find_button_by_tooltip(hud.sheet_rows, "Beam laser")
	if purchase == null:
		_fail("Allied module shop did not show a labeled Beam laser purchase.")
		return
	purchase.emit_signal("pressed")
	await get_tree().process_frame
	if campaign.eng.cargo.count("beam") != 1 or sim.salvage != salvage_before - int(Engineering.MODULES.beam.price):
		_fail("Shop purchase did not preserve the current module price or cargo flow (cargo %s, salvage %d -> %d)." % [campaign.eng.cargo, salvage_before, sim.salvage])
		return
	if not hud.toast_l.text.contains("Beam laser in your hold"):
		_fail("Shop purchase did not confirm the item moved to cargo.")
		return

	var ship_preview := hud._ship_icon("falchion", 84.0)
	if ship_preview.custom_minimum_size != Vector2(84.0, 84.0) or ship_preview.tooltip_text != DB.ships.falchion.name:
		_fail("The ship preview did not preserve its requested size and hull label.")
		return
	hud.hub_tab = "fleets"
	sim.credits = 1000
	campaign.credits = 1000
	hud.open_sheet("station")
	await get_tree().process_frame
	var reserve_purchase := _find_button(hud.sheet_rows, "Patrol Wing")
	if reserve_purchase == null or reserve_purchase.disabled:
		_fail("The allied shipyard did not offer an affordable reserve squadron.")
		return
	reserve_purchase.emit_signal("pressed")
	await get_tree().process_frame
	if campaign.reserve_squad.is_empty() or sim.credits != 740:
		_fail("Reserve purchase did not stage its ships and charge the configured credits.")
		return
	var comms_was_enabled: bool = Settings.comms_on
	Settings.comms_on = true
	var allied_task_ships: Array = sim.units.filter(func(unit): return unit.alive and unit.team == "blue" and unit.fleet_tag >= 0)
	if allied_task_ships.is_empty():
		_fail("Campaign did not provide an allied task group for the hail report regression.")
		return
	var hailed_ship: Ent.Unit = allied_task_ships[0]
	var expected_intent := "Holding position"
	for task_group in campaign.fleets:
		if task_group.id == hailed_ship.fleet_tag:
			expected_intent = campaign.intent_text(task_group)
			break
	hud._hail(hailed_ship)
	var hail_report_ok: bool = hud.comms_box.full.contains(expected_intent)
	Settings.comms_on = comms_was_enabled
	if not hail_report_ok:
		_fail("Hailing an allied task group did not return its intent in compact comms.")
		return

	var wreck := {"pos": Vector2(DB.W - 120.0, DB.H * 0.55), "key": "ship:paladin:red", "s": 0.7,
		"rot": PI, "t": 9999.0, "size": "l", "derelict": true, "ship": "paladin"}
	sim.wrecks.append(wreck)
	var interaction := hud.interact_at(wreck.pos)
	if interaction.get("act", "") != "derelict":
		_fail("A dormant capital hulk did not expose a player-led investigation interaction.")
		return
	var derelict_salvage_before := sim.salvage
	var tech_before := sim.tech
	hud._derelict_card(wreck)
	await get_tree().process_frame
	var recover_button := _find_button(hud, "Recover black box")
	if recover_button == null:
		_fail("Derelict investigation did not offer the black-box recovery choice.")
		return
	recover_button.emit_signal("pressed")
	await get_tree().process_frame
	if sim.salvage != derelict_salvage_before + 35 or sim.tech != tech_before + 3 or not campaign.nodes[campaign.player.node].get("derelict_cleared", false):
		_fail("Black-box recovery did not persist its campaign rewards and cleared state.")
		return
	var reboot_wreck := {"pos": Vector2(DB.W - 140.0, DB.H * 0.45), "key": "ship:paladin:red", "s": 0.7,
		"rot": PI, "t": 9999.0, "size": "l", "derelict": true, "ship": "paladin"}
	sim.wrecks.append(reboot_wreck)
	hud._derelict_card(reboot_wreck)
	await get_tree().process_frame
	var reboot_button := _find_button(hud, "Reboot reactor")
	if reboot_button == null:
		_fail("Derelict investigation did not offer the explicit reactor reboot.")
		return
	reboot_button.emit_signal("pressed")
	await get_tree().process_frame
	if not sim.units.any(func(unit): return unit.team == "pirate" and unit.ace == "Derelict"):
		_fail("The derelict reactor did not wake a hostile capital after the player's choice.")
		return

	hud.free()
	world.free()
	await get_tree().process_frame
	print("[REFIT_UI] PASS: refit stats/hardpoints, turret-complete previews, shop and reserve purchases, player-led derelict salvage/reboot.")
	get_tree().quit(0)

func _hardpoint_buttons(node: Node) -> Array[Button]:
	var found: Array[Button] = []
	for child in node.get_children():
		if child is Button and child.has_meta("compatible"):
			found.append(child as Button)
		found.append_array(_hardpoint_buttons(child))
	return found

func _find_button(node: Node, text_part: String) -> Button:
	if node is Button and (node as Button).text.contains(text_part):
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text_part)
		if found != null:
			return found
	return null

func _find_button_by_tooltip(node: Node, text_part: String) -> Button:
	if node is Button and (node as Button).tooltip_text.contains(text_part):
		return node as Button
	for child in node.get_children():
		var found := _find_button_by_tooltip(child, text_part)
		if found != null:
			return found
	return null

func _has_label(node: Node, text_part: String) -> bool:
	if node is Label and (node as Label).text.contains(text_part):
		return true
	for child in node.get_children():
		if _has_label(child, text_part):
			return true
	return false

func _fail(message: String) -> void:
	failures += 1
	push_error("[REFIT_UI] " + message)
	get_tree().quit(1)