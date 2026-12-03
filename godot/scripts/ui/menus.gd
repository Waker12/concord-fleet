class_name Menus
extends Control
## Overlay screens: loading, start, pause, settings and game over.

signal start_game(difficulty: String)
signal start_campaign
signal skip_tutorial
signal resume
signal restart
signal to_menu
signal open_bestiary
signal continue_campaign
signal save_slot(slot: String)
signal load_slot(slot: String)
signal save_checkpoint
signal load_checkpoint(index: int)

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
	if has_node("Dim"):
		$Dim.color = Color(0.016, 0.024, 0.043, 0.78)
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.94), UI.LINE, 18))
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
	$Dim.color = Color(0.016, 0.024, 0.043, 0.45)
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.02, 0.03, 0.05, 0.72), Color(UI.ACCENT, 0.35), 18))
	box.add_child(UI.label("A SOLAR CAMPAIGN", 11, UI.ACCENT, UI.mono))
	box.add_child(UI.label("Concord Fleet", 44, UI.FG, UI.display_bold))
	_text("Captain one ship. Lead your fleet from Earth to the edge of the solar system.", 14, UI.MUTED)
	# how it plays, at a glance
	var tips := UI.vbox(6)
	for t in [["ship", Color("#ffc861"), "Click to fly; click enemies to attack, allies to recruit"],
			["build", UI.BLUE_L, "Escort Concordias to claim sectors as Citadels"],
			["fleet", Color("#ffe27a"), "Warp ships into your formation; take missions for rewards"]]:
		var h := UI.hbox(10)
		h.add_child(Glyph.make(t[0], t[1], 22))
		h.add_child(UI.label(t[2], 13, UI.FG))
		tips.add_child(h)
	box.add_child(tips)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	box.add_child(sp)
	# difficulty: a compact segmented picker
	var row = UI.hbox(0)
	var group = ButtonGroup.new()
	for d in [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]]:
		var b = UI.button(d[1], func(): Settings.difficulty = d[0]; Settings.save(), 38)
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_size_override("font_size", 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.03), UI.LINE, 6))
		b.add_theme_stylebox_override("pressed", UI.box(Color(UI.ACCENT, 0.18), UI.ACCENT, 6))
		b.add_theme_color_override("font_pressed_color", UI.FG)
		b.button_pressed = Settings.difficulty == d[0]
		row.add_child(b)
	box.add_child(row)
	if SaveManager.has_autosave():
		var cont := UI.accent_button("Continue campaign", func(): continue_campaign.emit())
		cont.custom_minimum_size.y = 48
		box.add_child(cont)
	var camp_b = UI.accent_button("Begin story prologue", func(): start_campaign.emit())
	camp_b.custom_minimum_size.y = 56
	camp_b.add_theme_font_size_override("font_size", 20)
	box.add_child(camp_b)
	var skip_b = UI.button("Skip tutorial · start standard campaign", func(): skip_tutorial.emit(), 42)
	skip_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(skip_b)
	var row2 = UI.hbox(8)
	var go = UI.button("Skirmish", func(): start_game.emit(Settings.difficulty))
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(go)
	var s2 = UI.button("Settings", func(): show_settings("start"))
	s2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(s2)
	var codex = UI.button("Ship bestiary", func(): open_bestiary.emit())
	codex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(codex)
	if Settings.is_desktop() and not OS.has_feature("web"):
		var q = UI.button("Quit", func(): get_tree().quit())
		q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(q)
	box.add_child(row2)
	camp_b.grab_focus.call_deferred()

func show_pause(info: String, tutorial_active := false, campaign_active := false) -> void:
	_screen = "pause"
	_clear()
	_title("BATTLE PAUSED", "Paused")
	_text(info)
	var r = UI.accent_button("Resume", func(): resume.emit())
	box.add_child(r)
	if campaign_active:
		var saves := UI.hbox(6)
		for spec in [["Save", func(): show_save_load("save")], ["Load", func(): show_save_load("load")],
				["Checkpoint", func(): save_checkpoint.emit()]]:
			var b := UI.button(spec[0], spec[1])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			saves.add_child(b)
		box.add_child(saves)
		box.add_child(UI.button("Restore checkpoint", func(): show_checkpoint_load()))
	if tutorial_active:
		var skip = UI.button("Skip tutorial · start standard campaign", func(): skip_tutorial.emit(), 42)
		box.add_child(skip)
	var codex = UI.button("Ship bestiary", func(): open_bestiary.emit(), 42)
	box.add_child(codex)
	var row = UI.hbox(8)
	for spec in [["Settings", func(): show_settings("pause")], ["Restart", func(): restart.emit()], ["Main menu", func(): to_menu.emit()]]:
		var b = UI.button(spec[0], spec[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	box.add_child(row)
	r.grab_focus.call_deferred()

func show_save_load(mode: String) -> void:
	var saving := mode == "save"
	_screen = "save_load"
	_clear()
	_title("CAMPAIGN DATA", "Save campaign" if saving else "Load campaign")
	_text("Three manual slots are kept separately from automatic checkpoints.")
	var slots := SaveManager.MANUAL_SLOTS.duplicate()
	if not saving:
		slots.push_front("autosave")
	for slot in slots:
		var info: Dictionary = SaveManager.slot_info(slot)
		var row := UI.hbox(8)
		var detail := UI.vbox(2)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := "AUTOSAVE" if slot == "autosave" else "SLOT %d" % (SaveManager.MANUAL_SLOTS.find(slot) + 1)
		detail.add_child(UI.label("%s · %s" % [label, str(info.label)], 13, UI.FG))
		if info.exists:
			detail.add_child(UI.label(str(info.detail), 10, UI.MUTED))
		row.add_child(detail)
		var action := UI.button("Save" if saving else "Load", func():
			if saving:
				save_slot.emit(slot)
			else:
				load_slot.emit(slot))
		action.disabled = not saving and not info.exists
		row.add_child(action)
		box.add_child(row)
	box.add_child(UI.button("Back", func(): show_pause("Campaign paused", false, true)))

func show_checkpoint_load() -> void:
	_screen = "checkpoints"
	_clear()
	_title("RECOVERY", "Restore checkpoint")
	_text("Automatic checkpoints are created on sector arrival and after each strategic turn.")
	for i in SaveManager.CHECKPOINT_SLOTS.size():
		var slot: String = SaveManager.CHECKPOINT_SLOTS[i]
		var info: Dictionary = SaveManager.slot_info(slot)
		var row := UI.hbox(8)
		var detail := UI.vbox(2)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.add_child(UI.label("CHECKPOINT %d · %s" % [i + 1, str(info.label)], 13, UI.FG))
		if info.exists:
			detail.add_child(UI.label(str(info.detail), 10, UI.MUTED))
		row.add_child(detail)
		var restore := UI.button("Restore", func(): load_checkpoint.emit(i))
		restore.disabled = not info.exists
		row.add_child(restore)
		box.add_child(row)
	box.add_child(UI.button("Back", func(): show_pause("Campaign paused", false, true)))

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
	checks.append(["Cinematic camera pans", "cam_pans"])
	checks.append(["Comms dialogue", "comms_on"])
	checks.append(["Battle chatter", "chatter"])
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
