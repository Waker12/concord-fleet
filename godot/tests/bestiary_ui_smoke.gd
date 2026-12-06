extends Node
## Headless UI smoke test for the in-game ship archive and both menu entry points.

func _ready() -> void:
	var main_script = load("res://scripts/main.gd")
	var menus_script = load("res://scripts/ui/menus.gd")
	if main_script == null or menus_script == null:
		_fail("Could not load the main or menu script.")
		return

	var watchdog := get_tree().create_timer(90.0)
	watchdog.timeout.connect(func(): _fail("Smoke test timed out."))
	print("[BESTIARY_UI] checking menu entry points...")

	var menu := Menus.new()
	add_child(menu)
	await get_tree().process_frame
	var requests := {"count": 0}
	menu.open_bestiary.connect(func(): requests.count += 1)

	menu.show_start()
	var start_button := _find_button(menu, "Ship bestiary")
	if start_button == null:
		_fail("Main menu does not contain the Ship bestiary button.")
		return
	start_button.emit_signal("pressed")
	if requests.count != 1:
		_fail("Main menu bestiary button did not emit its request.")
		return

	print("[BESTIARY_UI] main menu action passed.")
	menu.show_pause("Smoke test · round 1")
	var pause_button := _find_button(menu, "Ship bestiary")
	if pause_button == null:
		_fail("Pause menu does not contain the Ship bestiary button.")
		return
	pause_button.emit_signal("pressed")
	if requests.count != 2:
		_fail("Pause menu bestiary button did not emit its request.")
		return

	print("[BESTIARY_UI] pause menu action passed.")
	var archive := Bestiary.new()
	add_child(archive)
	await get_tree().process_frame
	archive.open()
	await get_tree().process_frame
	print("[BESTIARY_UI] archive opened with %d hulls." % archive._base_ids.size())
	if not archive.visible:
		_fail("Bestiary did not open.")
		return
	if archive._base_ids.size() != 42:
		_fail("Expected 42 base hulls, found %d." % archive._base_ids.size())
		return
	if not archive._variants_for("bastion").has("bastion+bastion_photon"):
		_fail("Bastion refit variants were not discovered.")
		return
	if archive._class_filter.item_count != 5 or archive._faction_filter.item_count != 5:
		_fail("The current class and faction filters were not built.")
		return
	if DB.ship_class("heimdall") != "capital" or DB.ship_class("tyrant") != "capital" or DB.ship_class("minotaur") != "capital":
		_fail("Experimental hulls were not assigned to the current Capital class.")
		return
	if DB.ship_class("leviathan") != "large":
		_fail("Leviathan did not retain its current Large class.")
		return
	for station_id in ["lightdock", "heavydock", "capyard"]:
		var station: Dictionary = DB.stations.get(station_id, {})
		if not station.has("chase"):
			_fail("Living station chase-light data missing for " + station_id)
			return
	for ship_id in ["heimdall", "tyrant", "minotaur", "leviathan"]:
		if DB.ships[ship_id].parts.size() < 40:
			_fail("Hero hull geometry did not load for " + ship_id)
			return
	var heimdall: Dictionary = DB.ships["heimdall"]
	var heimdall_bounds: Dictionary = heimdall.bounds
	var dominion_bounds: Dictionary = DB.ships["dominion"].bounds
	var heimdall_width_ratio: float = float(heimdall_bounds.hw) / maxf(1.0, float(dominion_bounds.hw))
	var heimdall_length: float = float(heimdall_bounds.bot) - float(heimdall_bounds.top)
	var dominion_length: float = float(dominion_bounds.bot) - float(dominion_bounds.top)
	var heimdall_length_ratio: float = heimdall_length / maxf(1.0, dominion_length)
	if heimdall_width_ratio < 0.85 or heimdall_width_ratio > 0.90 or float(heimdall_bounds.top) > -87.5 or float(heimdall_bounds.bot) < 84.5:
		_fail("Heimdall must be 85–90% of Dominion's width while retaining its long-spine silhouette.")
		return
	if heimdall_length_ratio < 0.97 or heimdall_length_ratio > 1.03:
		_fail("Heimdall length must remain approximately equal to Dominion.")
		return
	if heimdall.parts.size() < 130 or heimdall.engines.size() != 4 or heimdall.turrets.size() != 12:
		_fail("Heimdall concept geometry, propulsion pods or weapon hardpoints are incomplete.")
		return
	var bow_emitters: Array = []
	var white_cores := 0
	for part in heimdall.parts:
		if str(part.get("c", "")) == "wave" and part.has("circ"):
			bow_emitters.append(part)
		if str(part.get("c", "")) == "W" and part.has("circ"):
			white_cores += 1
	if bow_emitters.size() != 1 or white_cores < 1:
		_fail("Heimdall bow must have one recessed positron muzzle and a bright focal core.")
		return
	var muzzle: Dictionary = bow_emitters[0]
	var muzzle_center: Array = muzzle.circ
	if absf(float(muzzle_center[0])) > 0.1 or float(muzzle_center[1]) > -82.0 or float(muzzle_center[2]) < 2.3:
		_fail("Heimdall positron muzzle is off-center or too small to read at battle scale.")
		return
	if heimdall.salvo.is_empty() or heimdall.salvo[0].get("pts", []).size() != 12:
		_fail("Heimdall hull must retain all twelve paired rocket launch points.")
		return
	if DB.ships["tyrant"].turrets.size() != 4:
		_fail("Tyrant's existing four flak turret mounts changed count.")
		return
	var tyrant_mounts: Array = DB.ships["tyrant"].turrets
	if tyrant_mounts[0].x != 19.5 or tyrant_mounts[1].x != -19.5 or tyrant_mounts[2].y != 12 or tyrant_mounts[3].y != 12:
		_fail("Tyrant flak positions or their existing index order were not preserved.")
		return
	archive._class_filter.select(4)
	archive._refresh_roster()
	if not archive._visible_ids.has("heimdall") or not archive._visible_ids.has("minotaur") or archive._visible_ids.has("leviathan"):
		_fail("Capital class filter returned the wrong hulls.")
		return
	archive._class_filter.select(3)
	archive._refresh_roster()
	if not archive._visible_ids.has("leviathan") or archive._visible_ids.has("heimdall"):
		_fail("Large class filter returned the wrong hulls.")
		return
	archive._class_filter.select(0)
	archive._refresh_roster()
	archive._select_ship("bastion")
	if not archive._dossier_panel.visible:
		_fail("Selecting a hull did not open its dossier modal.")
		return
	var first_id := archive._selected_id
	archive._next_ship()
	if archive._selected_id == first_id:
		_fail("Dossier Next navigation did not change ships.")
		return
	archive._previous_ship()
	if archive._selected_id != first_id:
		_fail("Dossier Previous navigation did not restore the prior ship.")
		return
	archive._set_variant("bastion+bastion_photon")
	await get_tree().process_frame
	if archive._selected_variant != "bastion+bastion_photon":
		_fail("Refit selection did not update the displayed hull.")
		return
	archive.close()
	if archive._dossier_panel.visible:
		_fail("Closing the archive left the dossier visible.")
		return
	if archive.visible:
		_fail("Bestiary did not close.")
		return

	var bestiary_source := FileAccess.get_file_as_string("res://scripts/ui/bestiary.gd")
	if bestiary_source.contains("TIER_ORDER") or bestiary_source.contains('d.get("tier"'):
		_fail("The current bestiary still depends on the retired tier system.")
		return
	print("[BESTIARY_UI] PASS: 42 hulls, current classes, four hero designs, class/faction filters, dossier navigation, refits and menus.")
	get_tree().quit(0)

func _find_button(node: Node, label_text: String) -> Button:
	if node is Button and (node as Button).text == label_text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, label_text)
		if found != null:
			return found
	return null

func _fail(message: String) -> void:
	push_error("[BESTIARY_UI] " + message)
	get_tree().quit(1)
