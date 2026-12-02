class_name Bestiary
extends Control
## In-game ship archive. Reads live DB definitions and draws the actual baked Godot hulls.

signal closed

const PREVIEW_SCRIPT = preload("res://scripts/ui/bestiary_preview.gd")
const PIRATE_IDS := ["gnat", "jackal", "magpie", "torch", "scrapmother", "maw"]
const OLD_IDS := ["kraken", "brood"]
const SUPPORT_IDS := ["prospector", "builder", "fighter", "bombercraft"]
const TIER_ORDER := {"T1": 0, "T2": 1, "T3": 2, "EXP": 3, "CMD": 4, "X": 5, "O": 6, "P": 7}

var _base_ids: Array[String] = []
var _visible_ids: Array[String] = []
var _selected_id := "wasp"
var _selected_variant := ""
var _team_color := "blue"
var _search: LineEdit
var _filter: OptionButton
var _count_label: Label
var _roster: VBoxContainer
var _detail: VBoxContainer
var _preview_canvas: Control
var _preview: Node2D
var _current_preview_id := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UI.init()
	theme = UI.theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_collect_ships()
	_build()

func open() -> void:
	visible = true
	_refresh_roster()
	if not _base_ids.is_empty():
		_search.grab_focus.call_deferred()

func close() -> void:
	visible = false
	closed.emit()

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and (key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_BACK):
		close()
		get_viewport().set_input_as_handled()

func _collect_ships() -> void:
	_base_ids.clear()
	for key in DB.ships.keys():
		var id := str(key)
		var d: Dictionary = DB.ships[id]
		if not d.has("base"):
			_base_ids.append(id)
	_base_ids.sort_custom(func(a: String, b: String) -> bool:
		var da: Dictionary = DB.ships[a]
		var db: Dictionary = DB.ships[b]
		var ta: int = int(TIER_ORDER.get(str(da.get("tier", "")), 99))
		var tb: int = int(TIER_ORDER.get(str(db.get("tier", "")), 99))
		if ta != tb:
			return ta < tb
		return str(da.get("name", a)) < str(db.get("name", b))
	)

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.016, 0.028, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 16
	frame.offset_top = 14
	frame.offset_right = -16
	frame.offset_bottom = -14
	frame.add_theme_stylebox_override("panel", UI.box(Color("#0b1420"), Color("#40566d"), 14))
	add_child(frame)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	frame.add_child(margin)

	var root := UI.vbox(10)
	margin.add_child(root)

	var header := UI.hbox(12)
	var title_box := UI.vbox(1)
	title_box.add_child(UI.label("CONCORD FLEET  /  INTELLIGENCE ARCHIVE", 10, UI.ACCENT, UI.mono))
	title_box.add_child(UI.label("SHIP BESTIARY", 30, UI.FG, UI.display_bold))
	header.add_child(title_box)
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var close_button := UI.button("CLOSE  ×", close, 38)
	close_button.add_theme_color_override("font_color", UI.ACCENT)
	header.add_child(close_button)
	root.add_child(header)

	var toolbar := UI.hbox(8)
	_search = LineEdit.new()
	_search.placeholder_text = "Search hull name, ID or role..."
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(260, 38)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_value: String): _refresh_roster())
	toolbar.add_child(_search)

	_filter = OptionButton.new()
	for label in ["All hulls", "Concord fleet", "Rust Clans", "Old Ones", "Utility & carrier craft"]:
		_filter.add_item(label)
	_filter.select(0)
	_filter.custom_minimum_size = Vector2(190, 38)
	_filter.item_selected.connect(func(_index: int): _refresh_roster())
	toolbar.add_child(_filter)

	_count_label = UI.label("%d HULLS" % _base_ids.size(), 10, UI.MUTED, UI.mono)
	_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toolbar.add_child(_count_label)
	root.add_child(toolbar)

	var content := UI.hbox(10)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(content)

	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(280, 0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", UI.box(Color("#101c29"), UI.LINE, 10))
	content.add_child(list_panel)

	var list_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		list_margin.add_theme_constant_override("margin_" + side, 8)
	list_panel.add_child(list_margin)
	var list_box := UI.vbox(6)
	list_margin.add_child(list_box)
	var list_header := UI.label("REGISTERED HULLS", 10, UI.MUTED, UI.mono)
	list_box.add_child(list_header)
	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_box.add_child(list_scroll)
	_roster = UI.vbox(4)
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(_roster)

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", UI.box(Color("#101c29"), UI.LINE, 10))
	content.add_child(detail_panel)

	var detail_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		detail_margin.add_theme_constant_override("margin_" + side, 12)
	detail_panel.add_child(detail_margin)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_margin.add_child(detail_scroll)
	_detail = UI.vbox(10)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(_detail)

func _refresh_roster() -> void:
	_visible_ids.clear()
	var query := _search.text.strip_edges().to_lower()
	var filter_index := _filter.selected
	for id in _base_ids:
		var d: Dictionary = DB.ships[id]
		var category := _category(id)
		var haystack := "%s %s %s %s %s" % [
			id, str(d.get("name", "")), str(d.get("cls", "")), str(d.get("role", "")), str(d.get("look", ""))
		]
		var filter_ok := filter_index == 0
		match filter_index:
			1: filter_ok = not PIRATE_IDS.has(id) and not OLD_IDS.has(id) and not SUPPORT_IDS.has(id)
			2: filter_ok = category == "RUST CLANS"
			3: filter_ok = category == "OLD ONES"
			4: filter_ok = SUPPORT_IDS.has(id)
		if filter_ok and (query == "" or haystack.to_lower().contains(query)):
			_visible_ids.append(id)

	for child in _roster.get_children():
		_roster.remove_child(child)
		child.queue_free()

	_count_label.text = "%d / %d HULLS" % [_visible_ids.size(), _base_ids.size()]
	if _visible_ids.is_empty():
		_roster.add_child(UI.label("NO HULLS MATCH THIS SEARCH.", 11, UI.MUTED, UI.mono))
	else:
		for id in _visible_ids:
			_roster.add_child(_roster_button(id))

	if not _visible_ids.has(_selected_id):
		_selected_id = _visible_ids[0] if not _visible_ids.is_empty() else ""
		_selected_variant = ""
	_render_detail()

func _roster_button(id: String) -> Button:
	var d: Dictionary = DB.ships[id]
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("ship_id", id)
	b.add_theme_stylebox_override("normal", UI.box(Color("#0a1119"), UI.ACCENT if id == _selected_id else Color("#243749"), 7))
	b.add_theme_stylebox_override("hover", UI.box(Color("#172636"), Color("#52718b"), 7))
	b.add_theme_stylebox_override("pressed", UI.box(Color(0.15, 0.22, 0.3), UI.ACCENT, 7))
	b.add_theme_stylebox_override("focus", UI.box(Color("#111c28"), UI.ACCENT, 7))
	var row := UI.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = Art.icon("ship:%s:%s" % [id, _ship_team(id)])
	pic.custom_minimum_size = Vector2(54, 48)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	var copy := UI.vbox(1)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := UI.label(str(d.get("name", id)), 14, UI.FG, UI.display_bold)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(name_label)
	copy.add_child(UI.label("%s  ·  %s" % [str(d.get("tier", "—")), str(d.get("cls", "UNCLASSIFIED"))], 9, UI.MUTED, UI.mono))
	b.add_child(row)
	b.pressed.connect(func(): _select_ship(id))
	return b

func _select_ship(id: String) -> void:
	_selected_id = id
	_selected_variant = ""
	_refresh_roster()

func _render_detail() -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	if _selected_id == "" or not DB.ships.has(_selected_id):
		_detail.add_child(UI.label("Select a hull to inspect its archive record.", 13, UI.MUTED))
		return

	var display_id := _selected_variant if _selected_variant != "" else _selected_id
	var d: Dictionary = DB.ships[display_id]
	var unit: Dictionary = DB.U.get(_selected_id, {})
	var category := _category(_selected_id)

	var top := UI.hbox(14)
	var art_panel := PanelContainer.new()
	art_panel.custom_minimum_size = Vector2(320, 240)
	art_panel.add_theme_stylebox_override("panel", UI.box(Color("#070d14"), Color("#30475c"), 8))
	top.add_child(art_panel)
	_preview_canvas = Control.new()
	_preview_canvas.custom_minimum_size = Vector2(304, 224)
	_preview_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_canvas.clip_contents = true
	art_panel.add_child(_preview_canvas)
	_preview = PREVIEW_SCRIPT.new()
	_preview_canvas.add_child(_preview)
	_preview_canvas.resized.connect(_fit_preview)
	_current_preview_id = display_id
	_fit_preview()

	var identity := UI.vbox(6)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_child(UI.label(str(d.get("name", display_id)), 28, UI.FG, UI.display_bold))
	identity.add_child(UI.label("%s  ·  %s  ·  %s" % [
		str(d.get("tier", "—")), str(d.get("cls", DB.hull_name(_selected_id))), category
	], 10, UI.ACCENT, UI.mono))
	var role := UI.label(str(d.get("role", "No role description is recorded.")), 13, UI.FG)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	identity.add_child(role)
	if d.has("built"):
		identity.add_child(UI.label("BUILT AT  ·  %s" % str(d.built), 10, UI.MUTED, UI.mono))
	var team_row := UI.hbox(6)
	team_row.add_child(UI.label("HULL PALETTE", 9, UI.MUTED, UI.mono))
	if not PIRATE_IDS.has(_selected_id) and not OLD_IDS.has(_selected_id):
		var blue := UI.button("BLUE", func(): _set_team("blue"), 32)
		var red := UI.button("RED", func(): _set_team("red"), 32)
		blue.toggle_mode = true
		red.toggle_mode = true
		var group := ButtonGroup.new()
		blue.button_group = group
		red.button_group = group
		blue.button_pressed = _team_color == "blue"
		red.button_pressed = _team_color == "red"
		team_row.add_child(blue)
		team_row.add_child(red)
	else:
		team_row.add_child(UI.label("FACTION STANDARD", 9, UI.MUTED, UI.mono))
	identity.add_child(team_row)
	top.add_child(identity)
	_detail.add_child(top)

	var stats := GridContainer.new()
	stats.columns = 5
	stats.add_theme_constant_override("h_separation", 8)
	stats.add_theme_constant_override("v_separation", 6)
	var hp := int(unit.get("hp", d.get("hu", 0)))
	var shields := int(unit.get("sh", d.get("sh", 0)))
	var armor := int(d.get("ar", 0))
	var speed := str(d.get("spd", "—"))
	var range_name := str(d.get("rng", "—"))
	if not unit.is_empty():
		range_name += "  ·  %d" % int(unit.get("rng", 0))
	for metric in [
		["HULL", str(hp), UI.HEAL],
		["SHIELDS", str(shields), UI.SHIELD],
		["ARMOR", str(armor), UI.MUTED],
		["SPEED", speed, UI.FG],
		["RANGE", range_name, UI.ACCENT]
	]:
		stats.add_child(_metric(str(metric[0]), str(metric[1]), metric[2]))
	_detail.add_child(stats)

	var variants := _variants_for(_selected_id)
	if not variants.is_empty():
		var refit_card := _section("HULL REFITS", "SELECT AN UNLOCKABLE UPGRADE VARIANT")
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		var base_button := UI.button("BASE HULL", func(): _set_variant(""), 34)
		base_button.toggle_mode = true
		base_button.button_pressed = _selected_variant == ""
		flow.add_child(base_button)
		for variant_id in variants:
			var up_id := variant_id.get_slice("+", 1)
			var up: Dictionary = DB.upg.get(up_id, {})
			var label := str(up.get("name", up_id))
			var b := UI.button(label, func(): _set_variant(variant_id), 34)
			b.toggle_mode = true
			b.button_pressed = _selected_variant == variant_id
			flow.add_child(b)
		refit_card.add_child(flow)
		_detail.add_child(refit_card)

	var description := str(d.get("look", ""))
	if description != "":
		_detail.add_child(_section_text("HULL DESIGN", description))
	var weapons := _weapon_lines(d, unit)
	_detail.add_child(_section_lines("WEAPONS & COMBAT TRIGGERS", weapons))
	var systems := _system_lines(unit)
	if not systems.is_empty():
		_detail.add_child(_section_lines("SPECIAL SYSTEMS", systems))
	var behaviour := _behaviour_lines(_selected_id, unit)
	_detail.add_child(_section_lines("COMBAT BEHAVIOUR", behaviour))
	var matchup_lines: Array[String] = []
	if str(d.get("beats", "")) != "":
		matchup_lines.append("Designed to pressure: " + str(d.beats))
	if str(d.get("loses", "")) != "":
		matchup_lines.append("Vulnerable to: " + str(d.loses))
	if not matchup_lines.is_empty():
		matchup_lines.append("These are hull design notes, not a hard-coded counter system.")
		_detail.add_child(_section_lines("DESIGN MATCHUPS", matchup_lines))

	var refit_desc := ""
	if _selected_variant != "":
		var up_id := _selected_variant.get_slice("+", 1)
		var up: Dictionary = DB.upg.get(up_id, {})
		refit_desc = str(up.get("desc", ""))
		if refit_desc != "":
			_detail.add_child(_section_text("REFIT EFFECT", refit_desc))

func _fit_preview() -> void:
	if _preview_canvas == null or _preview == null or _current_preview_id == "" or not DB.ships.has(_current_preview_id):
		return
	var d: Dictionary = DB.ships[_current_preview_id]
	var bounds: Dictionary = d.get("bounds", {})
	var hull_width := float(bounds.get("hw", 20.0)) * 2.0 + 18.0
	var hull_height := float(bounds.get("bot", 30.0)) - float(bounds.get("top", -30.0)) + 18.0
	var fit_x := maxf(80.0, _preview_canvas.size.x - 34.0)
	var fit_y := maxf(80.0, _preview_canvas.size.y - 34.0)
	var scale_value := minf(fit_x / hull_width, fit_y / hull_height)
	scale_value = clampf(scale_value, 0.5, 3.0)
	_preview.position = _preview_canvas.size * 0.5
	_preview.configure(_current_preview_id, _ship_team(_selected_id), scale_value)

func _set_team(team: String) -> void:
	_team_color = team
	_refresh_roster()

func _set_variant(id: String) -> void:
	_selected_variant = id
	_render_detail()
	_refresh_roster_selection()

func _refresh_roster_selection() -> void:
	for i in _roster.get_children():
		if i is Button:
			var b := i as Button
			b.add_theme_stylebox_override("normal", UI.box(Color("#0a1119"), UI.ACCENT if str(b.get_meta("ship_id", "")) == _selected_id else Color("#243749"), 7))

func _variants_for(id: String) -> Array[String]:
	var result: Array[String] = []
	for up in DB.upgrades:
		if str(up.get("ship", "")) == id:
			var variant_id := id + "+" + str(up.get("id", ""))
			if DB.ships.has(variant_id):
				result.append(variant_id)
	return result

func _metric(label_text: String, value: String, color: Color) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#0b1520"), Color("#263b4e"), 7))
	var v := UI.vbox(1)
	v.add_child(UI.label(label_text, 9, UI.MUTED, UI.mono))
	var value_label := UI.label(value, 15, color, UI.display_bold)
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(value_label)
	card.add_child(v)
	return card

func _section(title: String, subtitle: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#0b1520"), Color("#263b4e"), 7))
	var body := UI.vbox(6)
	body.add_theme_constant_override("separation", 6)
	card.add_child(body)
	body.add_child(UI.label(title, 10, UI.ACCENT, UI.mono))
	if subtitle != "":
		body.add_child(UI.label(subtitle, 9, UI.MUTED, UI.mono))
	card.set_meta("content", body)
	return card

func _section_text(title: String, body_text: String) -> PanelContainer:
	var card := _section(title, "")
	var body := card.get_meta("content") as VBoxContainer
	var l := UI.label(body_text, 12, UI.FG)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)
	return card

func _section_lines(title: String, lines: Array[String]) -> PanelContainer:
	var card := _section(title, "")
	var body := card.get_meta("content") as VBoxContainer
	if lines.is_empty():
		body.add_child(UI.label("No separate records are defined.", 12, UI.MUTED))
	else:
		for line in lines:
			var l := UI.label("• " + line, 12, UI.FG)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(l)
	return card

func _weapon_lines(d: Dictionary, unit: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for weapon in d.get("wpn", []):
		if weapon is Array and weapon.size() >= 2:
			lines.append("%s  ·  %s damage system" % [str(weapon[0]), str(weapon[1]).to_upper()])
	if lines.is_empty():
		for weapon in unit.get("w", []):
			lines.append(_weapon_name(str(weapon.get("t", "weapon"))))
	for weapon in unit.get("w", []):
		var details: Array[String] = []
		if weapon.has("dmg"):
			details.append("%d damage" % int(weapon.dmg))
		if weapon.has("dps"):
			details.append("%s DPS" % str(weapon.dps))
		if weapon.has("cd"):
			details.append("%.1f s cooldown" % float(weapon.cd))
		if weapon.has("dur"):
			details.append("%.1f s duration" % float(weapon.dur))
		if weapon.has("n"):
			details.append("%d projectiles" % int(weapon.n))
		if weapon.has("rad"):
			details.append("%d px radius" % int(weapon.rad))
		if not details.is_empty():
			lines.append("%s trigger: %s" % [_weapon_name(str(weapon.get("t", "weapon"))), ", ".join(details)])
	if unit.is_empty() and lines.is_empty():
		lines.append("No combat armament is recorded for this utility hull.")
	return lines

func _weapon_name(kind: String) -> String:
	return {
		"gun": "Gun battery", "pulse": "Pulse cannon", "cannon": "Heavy cannon",
		"flak": "Flak battery", "missiles": "Missile salvo", "photon": "Photon torpedo",
		"laser": "Laser turret", "beam": "Beam emitter", "lasbeam": "Sustained beam",
		"heal": "Repair beam", "drones": "Drone wing", "bombers": "Bomber wing",
		"arty": "Artillery", "plasma": "Plasma projector", "rail": "Rail driver",
		"spinal": "Spinal cannon", "leech": "Leech beam", "harpoon": "Harpoon",
		"magnet": "Magnetic field", "lash": "Energy lash", "corrupt": "Corruption pulse",
		"flamer": "Flamethrower", "drill": "Breaching drill", "mine": "Mining laser",
		"broadside": "Broadside battery", "nova": "Nova weapon", "storm": "Storm weapon",
		"hammer": "Hammer cannon", "tether": "Tether emitter", "driver": "Mass driver"
	}.get(kind, kind.capitalize())

func _system_lines(unit: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if unit.get("pd", 0) > 0:
		lines.append("Point defence network · automatically intercepts incoming missiles and drones.")
	if unit.get("barrier", 0) > 0:
		lines.append("Directional barrier · %d strength." % int(unit.barrier))
	if unit.get("dome", 0) > 0:
		lines.append("Shield dome · %d px radius." % int(unit.dome))
	if unit.get("aura", 0) > 0:
		lines.append("Command aura · %d px radius." % int(unit.aura))
	if unit.get("cloak", 0) > 0:
		lines.append("Cloaking system · reduces visibility until detected or decloaked.")
	if unit.get("siege", 0) > 0:
		lines.append("Siege targeting · prioritises structures and flagships.")
	if unit.get("prefCap", 0) > 0:
		lines.append("Target scoring favours capital-class ships.")
	if unit.get("aimHull", 0) > 0:
		lines.append("Hull-seeking aim logic.")
	if unit.get("scavenge", 0) > 0:
		lines.append("Wreck scavenging.")
	if unit.get("weld", 0) > 0:
		lines.append("Field welders repair allied hulls.")
	if unit.get("rush", 0) > 0:
		lines.append("Afterburner rush during attack runs.")
	if unit.get("grinder", 0) > 0:
		lines.append("Hull grinder system.")
	if unit.get("horn", 0) > 0:
		lines.append("Disruption horn.")
	return lines

func _behaviour_lines(id: String, unit: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if unit.is_empty():
		lines.append("Utility craft; no standard combat movement or target-selection profile is registered.")
		return lines
	var role_name: String = str({"front": "Front line", "mid": "Midline / escort", "back": "Rear line / support"}.get(str(unit.get("role", "")), "Standard formation"))
	lines.append("Formation role: %s. Uses the shared fleet steering and movement controller." % role_name)
	if unit.get("siege", 0) > 0:
		lines.append("Targeting: structure-first siege selection; hostile ships are deprioritised.")
	elif unit.get("prefCap", 0) > 0:
		lines.append("Targeting: capital-class targets receive explicit priority.")
	elif PIRATE_IDS.has(id):
		lines.append("Targeting: Rust Clans faction routine, with faction-specific target scoring.")
	elif OLD_IDS.has(id):
		lines.append("Targeting: Old One routine, prioritising structures and flagships before nearby ships.")
	else:
		lines.append("Targeting: shared selector scores visible hostiles using range and remaining hull / shields.")
	return lines

func _category(id: String) -> String:
	if PIRATE_IDS.has(id):
		return "RUST CLANS"
	if OLD_IDS.has(id):
		return "OLD ONES"
	if SUPPORT_IDS.has(id):
		return "SUPPORT CRAFT"
	return "CONCORD FLEET"

func _ship_team(id: String) -> String:
	if PIRATE_IDS.has(id):
		return "pirate"
	if OLD_IDS.has(id):
		return "old"
	return _team_color
