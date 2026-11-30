class_name Menus
extends Control
## Overlay screens: loading, start, pause, settings and game over.

signal start_game(difficulty: String)
signal resume
signal restart
signal to_menu

var panel: PanelContainer
var box: VBoxContainer
var _screen := ""
var _back := ""

func _ready() -> void:
	UI.init()
	theme = UI.theme
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim = ColorRect.new()
	dim.color = Color(0.016, 0.024, 0.043, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.name = "Dim"
	add_child(dim)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.94), UI.LINE, 18))
	center.add_child(panel)
	var margin = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	box = UI.vbox(12)
	margin.add_child(box)
	center.name = "Center"
	get_viewport().size_changed.connect(_fit)
	_fit.call_deferred()

func _fit() -> void:
	var vs := get_viewport_rect().size
	# re-snap to the full screen on every resize (browser windows resize after startup)
	for c in [self, $Dim, $Center]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.custom_minimum_size.x = minf(460.0, vs.x - 24.0)

func _clear() -> void:
	for c in box.get_children():
		c.queue_free()
	visible = true
	_fit()

func _title(eyebrow: String, title: String) -> void:
	box.add_child(UI.label(eyebrow, 11, UI.ACCENT, UI.mono))
	box.add_child(UI.label(title, 34, UI.FG, UI.display_bold))

func _text(t: String, font_size := 14, col := UI.MUTED) -> Label:
	var l = UI.label(t, font_size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l

func show_loading() -> void:
	_screen = "loading"
	_clear()
	_title("CONCORD FLEET", "Assembling fleet")
	_text("Baking hulls, turrets and the battlefield…")

func show_start() -> void:
	_screen = "start"
	_clear()
	_title("SPACE TUG-OF-WAR", "Concord Fleet")
	_text("Build stations that launch ships every round. Your fleet flies the lane on its own and fights the enemy's. To win, destroy the enemy flagship and every enemy structure; siege ships hit bases hardest.")
	var tips = [
		"You captain one ship: click or tap empty space to move it; it fires on its own at anything in range. If it is destroyed, the run is over. Ally command runs your base.",
		"Build: place docks, labs, outposts and defenses anywhere inside your field of control.",
		"Tap or click a dock to switch the ship it builds. Read the intel line to counter the enemy.",
		"Push / Hold / Retreat sets the whole fleet's stance.",
		"Research refits ships with new parts. Hold Derelict Relays in the lane for extra fleet cap and income.",
	]
	if Settings.is_desktop():
		tips.append("PC: click to move your ship, Q Overdrive, Space recentres. WASD / edges / right-drag pan, wheel zooms. 1/2/3 stance, B build, R research, G warp, Esc pause.")
	else:
		tips.append("Drag to pan, pinch to zoom, tap the minimap to jump.")
	for t in tips:
		_text("•  " + t, 13, UI.FG)
	box.add_child(UI.label("DIFFICULTY", 11, UI.MUTED, UI.mono))
	var row = UI.hbox(6)
	var group = ButtonGroup.new()
	for d in [["easy", "Easy", "Smaller enemy fleet"], ["normal", "Normal", "Even fight"], ["hard", "Hard", "Bigger, faster AI"]]:
		var b = UI.button("%s\n%s" % [d[1], d[2]], func(): Settings.difficulty = d[0]; Settings.save(), 56)
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_size_override("font_size", 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", UI.box(Color(UI.ACCENT, 0.14), UI.ACCENT, 10))
		b.add_theme_color_override("font_pressed_color", UI.FG)
		b.button_pressed = Settings.difficulty == d[0]
		row.add_child(b)
	box.add_child(row)
	var camp_b = UI.accent_button("Campaign (starmap prototype)", func(): get_tree().change_scene_to_file("res://scenes/starmap.tscn"))
	box.add_child(camp_b)
	var go = UI.button("Skirmish battle", func(): start_game.emit(Settings.difficulty))
	box.add_child(go)
	var row2 = UI.hbox(8)
	var s = UI.button("Settings", func(): show_settings("start"))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(s)
	if Settings.is_desktop() and not OS.has_feature("web"):
		var q = UI.button("Quit", func(): get_tree().quit())
		q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(q)
	box.add_child(row2)
	go.grab_focus.call_deferred()

func show_pause(info: String) -> void:
	_screen = "pause"
	_clear()
	_title("BATTLE PAUSED", "Paused")
	_text(info)
	var r = UI.accent_button("Resume", func(): resume.emit())
	box.add_child(r)
	var row = UI.hbox(8)
	for spec in [["Settings", func(): show_settings("pause")], ["Restart", func(): restart.emit()], ["Main menu", func(): to_menu.emit()]]:
		var b = UI.button(spec[0], spec[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	box.add_child(row)
	r.grab_focus.call_deferred()

func show_over(win: bool, info: String) -> void:
	_screen = "over"
	_clear()
	_title("BATTLE OVER", "Victory" if win else "Defeat")
	var l = _text(info, 15, UI.FG)
	l.add_theme_color_override("font_color", UI.HEAL if win else UI.RED)
	var b = UI.accent_button("Play again", func(): restart.emit())
	box.add_child(b)
	box.add_child(UI.button("Main menu", func(): to_menu.emit()))
	b.grab_focus.call_deferred()

func show_settings(back: String) -> void:
	_back = back
	_screen = "settings"
	_clear()
	_title("OPTIONS", "Settings")
	for spec in [["Master volume", "master"], ["Effects", "sfx"], ["Ambience", "ambience"], ["Interface", "ui"]]:
		var row = UI.hbox(10)
		var l = UI.label(spec[0], 14)
		l.custom_minimum_size.x = 140
		row.add_child(l)
		var s = HSlider.new()
		s.min_value = 0
		s.max_value = 1
		s.step = 0.05
		s.value = Settings.get(spec[1])
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size.y = 28
		s.value_changed.connect(func(v): Settings.set(spec[1], v); Settings.apply())
		row.add_child(s)
		box.add_child(row)
	var checks = [["Screen shake", "screen_shake"]]
	if Settings.is_desktop():
		checks += [["Fullscreen", "fullscreen"], ["V-Sync", "vsync"], ["Edge panning", "edge_pan"]]
	checks.append(["Show FPS", "show_fps"])
	for spec in checks:
		var c = CheckButton.new()
		c.text = spec[0]
		c.button_pressed = Settings.get(spec[1])
		c.toggled.connect(func(v): Settings.set(spec[1], v); Settings.apply())
		box.add_child(c)
	if Settings.is_desktop():
		var row = UI.hbox(10)
		var l = UI.label("Window size", 14)
		l.custom_minimum_size.x = 140
		row.add_child(l)
		var o = OptionButton.new()
		for r in Settings.RESOLUTIONS:
			o.add_item("%d × %d" % [r.x, r.y])
		o.selected = Settings.resolution
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.item_selected.connect(func(i): Settings.resolution = i; Settings.apply())
		row.add_child(o)
		box.add_child(row)
	var row2 = UI.hbox(10)
	var l2 = UI.label("Interface size", 14)
	l2.custom_minimum_size.x = 140
	row2.add_child(l2)
	var s2 = HSlider.new()
	s2.min_value = 0.8
	s2.max_value = 1.4
	s2.step = 0.05
	s2.value = Settings.ui_scale
	s2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s2.drag_ended.connect(func(_c): Settings.ui_scale = s2.value; Settings.apply())
	row2.add_child(s2)
	box.add_child(row2)
	var done = UI.accent_button("Done", func():
		Settings.save()
		if _back == "pause":
			resume.emit()
		else:
			show_start())
	box.add_child(done)
	done.grab_focus.call_deferred()

func screen() -> String:
	return _screen if visible else ""
