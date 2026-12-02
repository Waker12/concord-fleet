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
	archive._select_ship("bastion")
	archive._set_variant("bastion+bastion_photon")
	await get_tree().process_frame
	if archive._selected_variant != "bastion+bastion_photon":
		_fail("Refit selection did not update the displayed hull.")
		return
	archive.close()
	if archive.visible:
		_fail("Bestiary did not close.")
		return

	print("[BESTIARY_UI] PASS: 42 hulls, refits, menu entry points, open/close.")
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
