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
	var ui_layer := CanvasLayer.new()
	add_child(ui_layer)
	var hud := Hud.new()
	ui_layer.add_child(hud)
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
	var incompatible_style := mounts[2].get_theme_stylebox("normal") as StyleBoxFlat
	if not mounts[2].tooltip_text.contains("requires a weapon hardpoint") or incompatible_style == null or not incompatible_style.border_color.is_equal_approx(Color(UI.MUTED, 0.55)):
		_fail("Wrong-kind hardpoints did not show a distinct incompatible state and explain the required mount.")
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

	var compact_viewport := SubViewport.new()
	compact_viewport.size = Vector2i(852, 393)
	compact_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_tree().root.add_child(compact_viewport)
	var compact_hud := Hud.new()
	compact_viewport.add_child(compact_hud)
	compact_hud.camp = campaign
	compact_hud.setup(sim, world)
	compact_hud.open_sheet("eng")
	await get_tree().process_frame
	if compact_hud._eng_wide_layout or compact_hud.sheet.size.x > float(compact_viewport.size.x):
		_fail("Compact viewport did not keep the refit sheet within bounds and stack its work panels.")
		return
	compact_hud.free()
	compact_viewport.free()

	hud.free()
	ui_layer.free()
	world.free()
	await get_tree().process_frame
	print("[REFIT_UI] PASS: resulting stats, installed/available labels, 56px hardpoints, compatible/incompatible states, fit feedback and shop purchase.")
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