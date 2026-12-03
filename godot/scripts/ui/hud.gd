class_name Hud
extends Control
## The battle HUD, landscape on every platform: stance and actions along the bottom, sheets open
## as a right-hand panel, the minimap runs horizontally like the rotated lane. Hotkey hints show
## on PC only.

signal pause_pressed
signal speed_pressed
signal starmap_pressed
signal cancel_jump
signal distress_pressed
signal menu_pressed

var sim: Sim
var camp: Campaign = null
var starmap_b: Button
var distress_b: Button
var eng_b: Button
var fleet_b: Button
var comms_box: Comms
var mm_w := 300.0   # minimap width (smaller on phones)
var map_b: Button

func toggle_minimap() -> void:
	Settings.minimap_on = not Settings.minimap_on
	Settings.save()
	Audio.ui("tap")
var support_ready_t := 0.0   # sim time when the next paid warp-in squad may jump
var pick_class := "light"          # fleet panel: class tab of the ship selector
var front_b: Button
var tech_chip: PanelContainer
var tech_l: Label
var salv_l: Label
var salv_chip: PanelContainer
var banner_p: PanelContainer
var banner_l: Label
var _banner_t := 0.0
var jump_b: Button
var world: World
var desktop = true

var top: HBoxContainer
var credits_l: Label
var income_l: Label
var fleet_l: Label
var relay_l: Label
var ship_l: Label
var od_b: Button
var tier_l: Label
var lab_l: Label
var lab_bar: ProgressBar
var intel_l: Label
var minimap: Minimap
var side: VBoxContainer
var sound_b: Button
var speed_b: Button
var bottom: HBoxContainer
var stance_b = {}
var warp_b: Button
var research_b: Button
var build_b: Button
var placebar: HBoxContainer
var place_l: Label
var toast_l: Label
var sheet: PanelContainer
var sheet_title: Label
var sheet_note: Label
var sheet_rows: VBoxContainer
var sheet_kind = ""
var retool_dock: Ent.Station
var _toast_t = 0.0
var plan_card: PanelContainer
var plan_title: Label
var plan_body: Label
var _tick = 0.0

func _ready() -> void:
	UI.init()
	theme = UI.theme
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	desktop = Settings.is_desktop()
	_build()
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()

func setup(s: Sim, w: World) -> void:
	sim = s
	world = w
	minimap.sim = s
	minimap.world = w
	sim.toast.connect(show_toast)
	close_sheet()
	_set_stance_buttons()
	_layout()

# ------------------------------------------------------------------ construction
func _chip() -> PanelContainer:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.LINE, 10))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _bar(col: Color) -> ProgressBar:
	var b = ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 3)
	b.max_value = 1.0
	b.step = 0.0
	b.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 2, 0))
	var fill = UI.box(col, Color(0, 0, 0, 0), 2, 0)
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	b.add_theme_stylebox_override("fill", fill)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

## Icon button: a drawn glyph with a tiny caption (hotkey on PC, or a live value). Name in the tooltip.
func _icon_btn(glyph: String, col: Color, tip: String, cb: Callable, w := 54.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(w, 46)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", UI.box(UI.PANEL, Color(col, 0.35), 10))
	b.add_theme_stylebox_override("hover", UI.box(Color(0.08, 0.11, 0.16, 0.95), Color(col, 0.8), 10))
	b.add_theme_stylebox_override("pressed", UI.box(Color(col, 0.85), Color(col, 1.0), 10))
	b.add_theme_stylebox_override("hover_pressed", UI.box(Color(col, 0.85), Color(col, 1.0), 10))
	b.add_theme_stylebox_override("disabled", UI.box(Color(0.03, 0.04, 0.06, 0.8), Color(col, 0.12), 10))
	b.pressed.connect(cb)
	var g := Glyph.make(glyph, col)
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	g.offset_top = 4
	g.offset_bottom = -13
	b.add_child(g)
	b.set_meta("glyph", g)
	var cap := UI.label("", 10, Color(col, 0.9), UI.mono)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_top = -14
	cap.offset_bottom = -1
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	b.set_meta("cap", cap)
	return b

static func _cap(b: Button, txt: String) -> void:
	(b.get_meta("cap") as Label).text = txt
	b.modulate.a = 0.45 if b.disabled else 1.0

func _build() -> void:
	# top bar
	top = UI.hbox(6)
	add_child(top)
	var c1 = _chip()
	var h1 = UI.hbox(6)
	h1.add_child(Glyph.make("ore", UI.ORE, 18))
	credits_l = UI.label("1,240", 17, UI.FG, UI.mono)
	h1.add_child(credits_l)
	income_l = UI.label("+8/s", 11, UI.MUTED, UI.mono)
	income_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h1.add_child(income_l)
	c1.add_child(h1)
	c1.tooltip_text = "Minerals (mined from asteroids): structures, recruits, warp-ins"
	c1.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(c1)
	salv_chip = _chip()
	salv_chip.mouse_filter = Control.MOUSE_FILTER_PASS
	var hsv := UI.hbox(6)
	hsv.add_child(Glyph.make("scrap", Color("#c9d2dc"), 18))
	salv_l = UI.label("0", 17, UI.FG, UI.mono)
	hsv.add_child(salv_l)
	salv_chip.add_child(hsv)
	salv_chip.tooltip_text = "Salvage from wrecks: modules and ship upgrades"
	top.add_child(salv_chip)
	tech_chip = _chip()
	tech_chip.mouse_filter = Control.MOUSE_FILTER_PASS
	var ht = UI.hbox(6)
	ht.add_child(Glyph.make("tech", Color("#6dff9e"), 18))
	tech_l = UI.label("0", 17, UI.FG, UI.mono)
	ht.add_child(tech_l)
	tech_chip.add_child(ht)
	tech_chip.tooltip_text = "Tech: hull Mk upgrades and hardpoints"
	top.add_child(tech_chip)
	var c2 = _chip()
	c2.mouse_filter = Control.MOUSE_FILTER_PASS
	var h2 = UI.hbox(6)
	h2.add_child(Glyph.make("fleet", UI.BLUE_L, 18))
	fleet_l = UI.label("0/8", 15, UI.FG, UI.mono)
	h2.add_child(fleet_l)
	c2.add_child(h2)
	c2.tooltip_text = "Ships in your fleet / fleet cap"
	top.add_child(c2)
	c2.visible = false   # no fleet-cap readout in the campaign HUD
	var c5 = _chip()
	c5.mouse_filter = Control.MOUSE_FILTER_PASS
	var h5 = UI.hbox(6)
	h5.add_child(Glyph.make("ship", Color("#ffc861"), 18))
	ship_l = UI.label("100%", 15, UI.FG, UI.mono)
	h5.add_child(ship_l)
	c5.add_child(h5)
	c5.tooltip_text = "Your ship's hull. Click / tap empty space to move it; it fires on its own."
	top.add_child(c5)
	var c4 = _chip()
	c4.mouse_filter = Control.MOUSE_FILTER_PASS
	var h4 = UI.hbox(6)
	h4.add_child(Glyph.make("relay", UI.SHIELD, 18))
	relay_l = UI.label("0/3", 15, UI.FG, UI.mono)
	h4.add_child(relay_l)
	c4.add_child(h4)
	c4.tooltip_text = "Derelict Relays you hold: each gives +1 fleet cap and +3 credits/s"
	top.add_child(c4)
	var sp = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	var sp2 = Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp2)
	var c3 = _chip()
	var v3 = UI.vbox(2)
	var h3 = UI.hbox(6)
	tier_l = UI.label("T3", 15, UI.FG, UI.mono)
	lab_l = UI.label("Lab idle", 11, UI.MUTED, UI.mono)
	lab_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h3.add_child(tier_l)
	h3.add_child(lab_l)
	v3.add_child(h3)
	lab_bar = _bar(UI.SHIELD)
	v3.add_child(lab_bar)
	c3.add_child(v3)
	top.add_child(c3)
	# big status banner (Battlevoid style): HOSTILE FLEET PRESENT!, SECTOR CLEARED!, jump drive
	banner_p = PanelContainer.new()
	banner_l = UI.label("", 20, Color.WHITE, UI.display_bold)
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_p.add_child(banner_l)
	banner_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_p.visible = false
	add_child(banner_p)
	jump_b = UI.button("", func(): cancel_jump.emit(), 40)
	jump_b.add_theme_color_override("font_color", Color("#1fd4c8"))
	jump_b.visible = false
	add_child(jump_b)
	# planning card: shown during the slow-mo beat before each round launches
	plan_card = PanelContainer.new()
	plan_card.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.92), UI.ACCENT, 12))
	var pv = UI.vbox(6)
	plan_title = UI.label("", 16, UI.FG, UI.display_bold)
	pv.add_child(plan_title)
	plan_body = UI.label("", 12, UI.FG)
	plan_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(plan_body)
	plan_card.add_child(pv)
	plan_card.visible = false
	add_child(plan_card)
	# intel line
	intel_l = UI.label("Next enemy wave: assembling", 11, UI.MUTED, UI.mono)
	intel_l.clip_text = true
	intel_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intel_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(intel_l)
	# minimap
	minimap = Minimap.new()
	add_child(minimap)
	# side buttons
	side = UI.vbox(4)
	add_child(side)
	for spec in [["+", func(): world.zoom_step(1.3), "Zoom in (+ / wheel)"], ["−", func(): world.zoom_step(1 / 1.3), "Zoom out (− / wheel)"], ["II", func(): pause_pressed.emit(), "Pause the battle (Space): tap ships for details. Menu: Esc"]]:
		var b = UI.button(spec[0], spec[1], 36)
		b.custom_minimum_size.x = 44
		b.tooltip_text = spec[2]
		b.add_theme_font_size_override("font_size", 18)
		side.add_child(b)
	speed_b = UI.button("1×", func(): speed_pressed.emit(), 36)
	speed_b.custom_minimum_size.x = 44
	speed_b.tooltip_text = "Battle speed: 1× / 1.5× (T)"
	speed_b.add_theme_font_size_override("font_size", 13)
	side.add_child(speed_b)
	var menu_b := UI.button("MENU", func(): menu_pressed.emit(), 36)
	menu_b.custom_minimum_size.x = 44
	menu_b.add_theme_font_size_override("font_size", 10)
	menu_b.tooltip_text = "Game menu: settings, save, quit (Esc)"
	side.add_child(menu_b)
	map_b = UI.button("MAP", toggle_minimap, 36)
	map_b.custom_minimum_size.x = 44
	map_b.add_theme_font_size_override("font_size", 11)
	map_b.tooltip_text = "Minimap on / off (N)"
	side.add_child(map_b)
	sound_b = UI.button("♪", _toggle_sound, 36)
	sound_b.custom_minimum_size.x = 44
	sound_b.tooltip_text = "Sound on / off (M)"
	side.add_child(sound_b)
	# bottom bar
	bottom = UI.hbox(6)
	add_child(bottom)
	var stance_box = UI.hbox(0)
	for s in ["push", "hold", "retreat"]:
		var b := _icon_btn(s, UI.BLUE_L, {"push": "Push: advance on the enemy (1)", "hold": "Hold the line (2)", "retreat": "Retreat and repair (3)"}[s], _set_stance.bind(s), 50)
		b.toggle_mode = true
		stance_b[s] = b
		stance_box.add_child(b)
	bottom.add_child(stance_box)
	var sp3 = Control.new()
	sp3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(sp3)
	front_b = _icon_btn("front", UI.ACCENT, "Camera to the fighting (F)", func(): world.focus_front(); Audio.ui("tap"))
	bottom.add_child(front_b)
	od_b = _icon_btn("boost", Color("#ffc861"), "Overdrive: fire 70% faster, shield surge for 6 s (Q)", func(): use_overdrive())
	bottom.add_child(od_b)
	warp_b = _icon_btn("warp", Color("#8fb8ff"), "Warp in reinforcements (G)", func(): open_sheet("warp"))
	bottom.add_child(warp_b)
	eng_b = _icon_btn("refit", UI.HEAL, "Refit: hull Mk, hardpoints, cargo, shop (K)", func(): toggle_sheet("eng"))
	bottom.add_child(eng_b)
	fleet_b = _icon_btn("fleet", Color("#ffc861"), "Fleet formation: buy ships to warp into a slot (V)", func(): toggle_sheet("fleet"))
	bottom.add_child(fleet_b)
	distress_b = _icon_btn("distress", Color("#ff8a5c"), "Warp-in support: distress call or paid squads (E)", func(): open_sheet("warpin") if camp != null else distress_pressed.emit())
	bottom.add_child(distress_b)
	starmap_b = _icon_btn("starmap", Color("#1fd4c8"), "Starmap: warp or wait = 1 turn (Tab)", func(): starmap_pressed.emit())
	bottom.add_child(starmap_b)
	research_b = _icon_btn("research", UI.SHIELD, "Research (R)", func(): open_sheet("research"))
	bottom.add_child(research_b)
	build_b = _icon_btn("build", UI.BLUE_L, "Build a station (B)", func(): open_sheet("build"))
	add_child(build_b)
	comms_box = Comms.new()
	add_child(comms_box)
	# placement bar
	placebar = UI.hbox(8)
	var cancel := UI.button("Cancel", cancel_place, 44)
	cancel.custom_minimum_size.x = 90
	placebar.add_child(cancel)
	place_l = UI.label("Ready to build", 13)
	place_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place_l.clip_text = true
	place_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place_l.custom_minimum_size.x = 40
	placebar.add_child(place_l)
	var ok = UI.accent_button("Build here", confirm_place, 44)
	ok.custom_minimum_size.x = 120
	ok.add_theme_font_size_override("font_size", 15)
	placebar.add_child(ok)
	placebar.visible = false
	add_child(placebar)
	# toast
	toast_l = UI.label("", 14, UI.FG, UI.display)
	toast_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_l.add_theme_stylebox_override("normal", UI.box(Color(0.03, 0.04, 0.06, 0.92), Color(UI.ACCENT, 0.5), 10))
	toast_l.visible = false
	add_child(toast_l)
	# sheet
	sheet = PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", UI.box(Color(0.035, 0.05, 0.075, 0.97), UI.LINE, 16))
	var sv = UI.vbox(8)
	var head = UI.hbox(8)
	sheet_title = UI.label("Build station", 18, UI.FG, UI.display)
	sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sheet_title)
	head.add_child(UI.button("Close", close_sheet, 56))
	sv.add_child(head)
	sheet_note = UI.label("", 12, UI.MUTED)
	sheet_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(sheet_note)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet_rows = UI.vbox(8)
	sheet_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sheet_rows)
	sv.add_child(scroll)
	sheet.add_child(sv)
	sheet.visible = false
	add_child(sheet)

func _layout() -> void:
	var vs = get_viewport_rect().size
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# keep clear of notches and camera cut-outs (native phones)
	var ins: Rect2 = Settings.safe_insets(vs)
	offset_left = ins.position.x
	offset_top = ins.position.y
	offset_right = -ins.size.x
	offset_bottom = -ins.size.y
	vs -= Vector2(ins.position.x + ins.size.x, ins.position.y + ins.size.y)
	var m = 10.0
	top.position = Vector2(m, m)
	top.size = Vector2(vs.x - m * 2, 0)
	intel_l.position = Vector2(m, 62)
	intel_l.size = Vector2(vs.x * 0.5, 18)
	mm_w = clampf(vs.x * 0.24, 180.0, 300.0)
	minimap.position = Vector2(vs.x - mm_w - m, 60)
	minimap.size = Vector2(mm_w, 64)
	minimap.landscape = true
	side.position = Vector2(vs.x - 44 - m, 132)
	bottom.position = Vector2(m, vs.y - 44 - m)
	bottom.size = Vector2(vs.x - m * 2, 44)
	build_b.position = Vector2(m, vs.y - 44 - m - 50)
	comms_box.position = Vector2(m, 88)
	var comms_w := minf(380.0, maxf(220.0, vs.x * 0.46))
	comms_box.custom_minimum_size = Vector2(comms_w, 0)
	comms_box.size = Vector2(comms_w, 76.0)
	comms_box.clip_contents = true
	placebar.position = Vector2(m, vs.y - 52 - m)
	placebar.size = Vector2(vs.x - m * 2, 52)
	placebar.custom_minimum_size = placebar.size
	plan_card.custom_minimum_size = Vector2(minf(470.0, vs.x - 40.0), 0)
	plan_card.size = Vector2(minf(470.0, vs.x - 40.0), 0)
	plan_card.position = Vector2((vs.x - plan_card.size.x) / 2.0, 96)
	banner_p.position = Vector2(vs.x * 0.5 - 230, 68)
	banner_p.size = Vector2(460, 0)
	banner_p.custom_minimum_size = Vector2(460, 0)
	jump_b.position = Vector2(vs.x * 0.5 - 170, vs.y - 112)
	jump_b.size = Vector2(340, 40)
	toast_l.position = Vector2(vs.x * 0.15, vs.y * 0.42)
	toast_l.size = Vector2(vs.x * 0.7, 0)
	if sheet_kind == "eng":
		# Refit is a dedicated workstation, not the narrow contextual side sheet.
		sheet.position = Vector2(m, 58.0)
		sheet.size = Vector2(vs.x - m * 2.0, vs.y - 70.0)
	else:
		var w = minf(440.0, maxf(vs.x * 0.42, 400.0))
		var sy: float = 132.0 if vs.y >= 640.0 else 62.0
		sheet.position = Vector2(vs.x - w - m, sy)
		sheet.size = Vector2(w - 54, vs.y - sy - 64)
	if sheet.visible and sheet_kind == "eng" and _refit_wide_layout() != _eng_wide_layout:
		for child in sheet_rows.get_children():
			child.queue_free()
		_build_eng()
	for s in stance_b:
		_cap(stance_b[s], {"push": "1", "hold": "2", "retreat": "3"}[s] if desktop else "")

func _refit_wide_layout() -> bool:
	var viewport := get_viewport_rect().size
	var insets: Rect2 = Settings.safe_insets(viewport)
	return viewport.x - insets.position.x - insets.size.x >= 980.0

# ------------------------------------------------------------------ actions
func _set_stance(s: String) -> void:
	if sim == null:
		return
	sim.stance = s
	_set_stance_buttons()
	Audio.ui("tap")

func set_stance(s: String) -> void:
	_set_stance(s)

func _set_stance_buttons() -> void:
	for k in stance_b:
		stance_b[k].set_pressed_no_signal(sim != null and sim.stance == k)
		var g: Glyph = stance_b[k].get_meta("glyph")
		g.col = Color("#04121f") if stance_b[k].button_pressed else UI.BLUE_L
		g.queue_redraw()

func set_speed_label(speed: float) -> void:
	if speed_b != null:
		speed_b.text = "1.5×" if speed > 1.0 else "1×"

func _toggle_sound() -> void:
	Audio.enabled = not Audio.enabled
	if not Audio.enabled:
		Audio.stop_all()
	sound_b.modulate = Color.WHITE if Audio.enabled else Color(1, 1, 1, 0.4)

func banner(text: String, col: Color, dur := 2.4) -> void:
	banner_l.text = text
	# long callouts (named commanders, clashes) widen the banner instead of spilling out of it
	var tw: float = UI.display_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 48.0
	var bw: float = clampf(tw, 460.0, size.x - 40.0)
	banner_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if tw > size.x - 40.0 else TextServer.AUTOWRAP_OFF
	banner_p.custom_minimum_size = Vector2(bw, 0)
	banner_p.size = Vector2(bw, 0)
	banner_p.position.x = size.x * 0.5 - bw * 0.5
	banner_p.add_theme_stylebox_override("panel", UI.box(Color(col, 0.85), col.lightened(0.2), 4))
	banner_p.visible = true
	banner_p.modulate.a = 1.0
	_banner_t = dur

## Jump drive countdown (t < 0 hides it). Click to cancel.
func set_jump(t: float, dest: String) -> void:
	jump_b.visible = t >= 0.0
	if t >= 0.0:
		jump_b.text = "Jump to %s in %.1f s · cancel" % [dest, maxf(0.0, t)]

var ev_card: PanelContainer
## A choice card (starmap events): title, a line of text, and option buttons [[label, Callable], ...].
func show_event(title: String, body: String, opts: Array) -> void:
	if ev_card != null:
		ev_card.queue_free()
	ev_card = PanelContainer.new()
	ev_card.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.96), Color("#1fd4c8"), 12))
	var v := UI.vbox(10)
	v.add_child(UI.label(title, 18, UI.FG, UI.display_bold))
	var bl := UI.label(body, 12, UI.MUTED)
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.max_lines_visible = 3
	bl.clip_text = true
	bl.custom_minimum_size.y = 42
	v.add_child(bl)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	for o in opts:
		var cb: Callable = o[1]
		var btn := UI.button(str(o[0]), func():
			if ev_card != null:
				ev_card.queue_free()
				ev_card = null
			Audio.ui("tap")
			cb.call(), 40)
		row.add_child(btn)
	v.add_child(row)
	ev_card.add_child(v)
	add_child(ev_card)
	var vs := get_viewport_rect().size
	var card_w: float = minf(500.0, vs.x - 40.0)
	ev_card.custom_minimum_size = Vector2(card_w, 0)
	ev_card.size = Vector2(card_w, 0)
	ev_card.position = Vector2((vs.x - card_w) / 2.0, maxf(76.0, vs.y * 0.16))

func show_toast(msg: String) -> void:
	toast_l.text = msg
	toast_l.visible = true
	_toast_t = 1.9

func close_sheet() -> void:
	sheet.visible = false
	sheet_kind = ""

func toggle_sheet(kind: String) -> void:
	if sheet.visible and sheet_kind == kind:
		close_sheet()
	else:
		open_sheet(kind)

func open_sheet(kind: String) -> void:
	if sim == null or sim.over != "":
		return
	Audio.ui("tap")
	sheet_kind = kind
	for c in sheet_rows.get_children():
		c.queue_free()
	match kind:
		"build":
			sheet_title.text = "Build"
			sheet_note.text = ""
			if camp != null and not sim.claimed("blue"):
				sheet_note.text = "No Citadel in this sector. Escort a Concordia here and deploy it to claim it."
				sheet.visible = true
				return
			var bf := _flow()
			for id in DB.stations.keys():
				var d: Dictionary = DB.stations[id]
				if d.get("nobuild", 0):
					continue
				var list: Array = d.get("builds", [])
				var opts: Array = []
				if list.is_empty() or ["miningdock", "relay", "outpost"].has(id):
					opts.append(["Build", id, ""])
				else:
					for sid in list:
						opts.append([DB.ships[sid].name, id, sid])
				for o in opts:
					var cost: int = DB.COST.get(o[2] if o[2] != "" else o[1], 0)
					var tip: String = d.name + (" (builds %s)" % o[0] if o[2] != "" else "") + (" · max %d" % Sim.LIMIT[id] if Sim.LIMIT.has(id) else "")
					var key: String = "ship:%s:blue" % o[2] if o[2] != "" else "st:%s:blue" % id
					var t := _tile(Art.icon(key), "%d" % cost, tip, begin_place.bind(o[1], o[2], cost), UI.BLUE_L)
					var b: Button = t.get_child(0)
					b.set_meta("cost", cost)
					b.set_meta("station", o[1])
					if o[2] != "":
						var st_ic := TextureRect.new()
						st_ic.texture = Art.icon("st:%s:blue" % id)
						st_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
						st_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
						st_ic.custom_minimum_size = Vector2(22, 22)
						st_ic.position = Vector2(2, 2)
						st_ic.size = Vector2(22, 22)
						st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
						b.add_child(st_ic)
					bf.add_child(t)
		"research":
			sheet_title.text = "Research"
			sheet_note.text = ""
			var rf := _flow()
			for u in DB.upgrades.filter(func(x): return x.id != "t3"):
				var key = "st:capyard:blue"
				if u.ship != null:
					key = "ship:%s+%s:blue" % [u.ship, u.id]
				elif u.id == "logistics":
					key = "st:miningdock:blue"
				var tip: String = u.name + (" · " + DB.ships[u.ship].name if u.ship != null else "") + ": " + u.desc + " (%d, %ds)" % [u.cost, u.time]
				var uid: String = u.id
				var do_res := func():
					if sim.buy_research(uid):
						Audio.ui("build")
					_refresh_sheet()
				var t := _tile(Art.icon(key), "%d" % u.cost, tip, do_res, UI.SHIELD)
				var b: Button = t.get_child(0)
				b.set_meta("research", u.id)
				b.set_meta("cost_txt", "%d" % u.cost)
				t.get_child(1).name = "rstate_" + u.id
				rf.add_child(t)
		"warp":
			sheet_title.text = "Warp in"
			sheet_note.text = ""
			var wf := _flow()
			for o in DB.WARP:
				var do_warp := func():
					var p = sim.buy_warp(o.id)
					if p != Vector2.INF:
						close_sheet()
						world.focus(p)
				var nm: String = DB.ships[o.id].name + (" ×%d" % o.n if o.n > 1 else "")
				var t := _tile(null, "%d" % o.cost, "%s: %s (%d, cooldown %ds)" % [nm, _warp_text(o), o.cost, o.cd], do_warp, Color("#8fb8ff"), false, "", "", str(o.id))
				var b: Button = t.get_child(0)
				b.set_meta("warp", o.id)
				t.get_child(1).name = "wstate_" + o.id
				wf.add_child(t)
		"recruit":
			var n: Dictionary = camp.nodes[camp.player.node]
			sheet_title.text = "Recruit at " + n.name
			var q: Array = n.queue.filter(func(x): return x.for == "player")
			sheet_note.text = ("In the yard: %s · %d turn%s" % [DB.ships[q[0].ship].name, q[0].left, "" if q[0].left == 1 else "s"]) if not q.is_empty() else ""
			var builds: Array = camp.dock_builds(n) if n.owner == "ally" else []
			if builds.is_empty():
				sheet_note.text = "No allied shipyard here"
			var cf2 := _flow()
			for sid in builds:
				var cost: int = DB.COST.get(sid, 150)
				var turns: int = Campaign.build_turns(sid)
				var do_rec := func():
					camp.credits = int(sim.credits)
					var msg: String = camp.recruit(sid)
					sim.credits = camp.credits
					if msg != "":
						show_toast(msg)
						Audio.ui("error")
					else:
						Audio.ui("build")
						open_sheet("recruit")
				var tip2: String = "%s · %s: %s (%d scrap, %d turn%s)" % [DB.ships[sid].name, DB.class_name_of(sid), DB.ships[sid].get("role", ""), cost, turns, "" if turns == 1 else "s"]
				var t := _tile(null, "%d·%dt" % [cost, turns], tip2, do_rec, Color("#ffc861"), not q.is_empty() or sim.credits < cost, "", "", sid)
				cf2.add_child(t)
		"eng":
			_build_eng()
		"missions":
			_build_missions()
		"fleet":
			_build_fleet()
		"tech":
			_build_tech()
		"station":
			_build_station()
		"warpin":
			_build_warpin()
		"inspect":
			_build_inspect()
		"retool":
			sheet_title.text = "Retool " + retool_dock.d.name
			sheet_note.text = "Switch what this dock builds for 60 credits. The ship in the bay is scrapped and a new one starts."
			for sid in retool_dock.d.get("builds", []):
				var cur: bool = sid == retool_dock.ship
				var b = _row_button("Current" if cur else "Retool\n60", func():
					if sim.retool(retool_dock, sid):
						Audio.ui("build")
						close_sheet()
					else:
						Audio.ui("error"))
				b.disabled = cur
				_row("ship:%s:blue" % sim.hull_for("blue", sid).id, DB.ships[sid].name + "  ·  " + DB.class_name_of(sid), DB.ships[sid].get("role", ""), [b])
	sheet.visible = true
	_layout()
	_refresh_sheet()

# ------------------------------------------------------------------ engineering (icons first, text in tooltips)
const DT_ICON := {"kinetic": "tur:battery:top:blue", "laser": "tur:laser:top:blue", "photon": "tur:ion:top:blue",
	"flak": "tur:flak:top:blue", "missile": "tur:pod:top:blue", "beam": "tur:prism:top:blue"}
const DT_COL := {"plasma": Color("#b38cff"), "kinetic": Color("#ff7a2e"), "laser": Color("#6ee7ff"), "photon": Color("#ff6a3d"), "flak": Color("#b9c0ca"),
	"missile": Color("#ff9a3c"), "beam": Color("#ff5ad1")}

## Research at an allied Citadel: spend research points (mission rewards) on refits for you and your allies.
func _build_tech() -> void:
	sheet_title.text = "Research"
	_build_tech_list()

func _build_tech_list() -> void:
	var known: int = camp.enemy_ups.size() - 1
	sheet_note.text = "%d research points · upgrades unlock new ship systems and fleet capabilities. The enemy has %d upgrades; its next one lands in about %d turns." % [camp.rp, known, maxi(1, camp.enemy_tech_t)]
	var branches := ["Fleet Command", "Ordnance", "Fire Control", "Defensive Systems", "Mobility"]
	for branch in branches:
		var rows: Array = DB.upgrades.filter(func(x): return x.id != "t3" and str(x.get("branch", "Other")) == branch)
		if rows.is_empty():
			continue
		sheet_rows.add_child(UI.label(branch.to_upper(), 11, UI.ACCENT, UI.mono))
		for u in rows:
			var key = "st:capyard:blue"
			if u.ship != null:
				key = "ship:%s+%s:blue" % [u.ship, u.id]
			elif u.id == "logistics":
				key = "st:miningdock:blue"
			var have: bool = camp.ups.has(u.id)
			var missing: Array = []
			for requirement in u.get("requires", []):
				if not camp.ups.has(str(requirement)):
					missing.append(str(DB.upg.get(str(requirement), {}).get("name", requirement)))
			var cost := Campaign.rp_cost(u.id)
			var uid: String = u.id
			var buy := func():
				var msg: String = camp.research(uid)
				if msg != "":
					show_toast(msg)
					Audio.ui("error")
					return
				sim.finish_research({"team": "blue", "id": uid})
				Audio.play("mission_ok")
				banner("RESEARCH COMPLETE: " + str(DB.upg[uid].name).to_upper(), UI.HEAL)
				open_sheet("tech")
			var who: String = ("%s · %s" % [DB.ships[u.ship].name, DB.class_name_of(u.ship)]) if u.ship != null else "Fleet-wide"
			var tags: Array = [who]
			if camp.enemy_ups.has(u.id):
				tags.append("enemy researched")
			var button: Button
			if have:
				button = UI.button("Researched", func(): pass, 40)
				button.disabled = true
			elif not missing.is_empty():
				button = UI.button("Locked", func(): pass, 40)
				button.disabled = true
				tags.append("Requires " + ", ".join(missing))
			else:
				button = UI.button("Research\n%d RP" % cost, buy, 48)
				button.disabled = camp.rp < cost
			button.custom_minimum_size.x = 96
			button.add_theme_font_size_override("font_size", 12)
			_row(key, str(u.name), " · ".join(tags) + "\n" + str(u.desc), [button])

func _build_tech_icons() -> void:
	var known: int = camp.enemy_ups.size() - 1
	sheet_note.text = "%d research points · enemy has %d upgrades, next in ~%d turns" % [camp.rp, known, maxi(1, camp.enemy_tech_t)]
	var f := _flow()
	for u in DB.upgrades.filter(func(x): return x.id != "t3"):
		var key = "st:capyard:blue"
		if u.ship != null:
			key = "ship:%s+%s:blue" % [u.ship, u.id]
		elif u.id == "logistics":
			key = "st:miningdock:blue"
		var have: bool = camp.ups.has(u.id)
		var cost := Campaign.rp_cost(u.id)
		var uid: String = u.id
		var buy := func():
			var msg: String = camp.research(uid)
			if msg != "":
				show_toast(msg)
				Audio.ui("error")
				return
			sim.finish_research({"team": "blue", "id": uid})
			Audio.play("mission_ok")
			open_sheet("tech")
		var enemy_has: bool = camp.enemy_ups.has(u.id)
		var tip: String = "%s%s: %s%s" % [u.name, (" · " + DB.ships[u.ship].name) if u.ship != null else "", u.desc, " (the enemy has this)" if enemy_has else ""]
		f.add_child(_tile(Art.icon(key), "done" if have else "%d RP" % cost, tip, buy, UI.HEAL if have else (UI.RED if enemy_has else UI.SHIELD), have or camp.rp < cost))

## A ship's card: picture, name and class, flavour, armaments and stats, plus an action button.
func _ship_card(sid: String, action: String, cb: Callable, can: bool, note: String) -> Control:
	var d: Dictionary = DB.ships[sid]
	var u: Dictionary = DB.U.get(sid, {})
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color(0.05, 0.07, 0.1, 0.95), Color(UI.BLUE_L, 0.4), 10))
	var v := UI.vbox(8)
	var head_row := UI.hbox(12)
	var pic := TextureRect.new()
	pic.texture = Art.icon("ship:%s:blue" % sid)
	pic.custom_minimum_size = Vector2(84, 84)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head_row.add_child(pic)
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm_row := UI.hbox(6)
	nm_row.add_child(Glyph.make(DB.hull_icon(sid), Color("#ffd27a"), 28))
	nm_row.add_child(UI.label(str(d.name), 20, UI.FG, UI.display_bold))
	tv.add_child(nm_row)
	tv.add_child(UI.label("%s · %s class" % [DB.hull_name(sid), DB.class_name_of(sid)], 12, UI.ACCENT, UI.mono))
	var fl := UI.label(str(d.get("role", "")), 12, UI.MUTED)
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(fl)
	head_row.add_child(tv)
	v.add_child(head_row)
	# stats
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	for st in [["HULL", str(int(u.get("hp", d.get("hu", 0)))), UI.HEAL], ["SHIELDS", str(int(u.get("sh", d.get("sh", 0)))), UI.SHIELD],
			["ARMOR", str(int(d.get("ar", 0))), UI.MUTED], ["SPEED", str(d.get("spd", "")), UI.FG], ["RANGE", "%s (%d)" % [str(d.get("rng", "")), int(u.get("rng", 0))], UI.ACCENT]]:
		var c := UI.vbox(0)
		c.add_child(UI.label(st[0], 10, UI.MUTED, UI.mono))
		c.add_child(UI.label(st[1], 14, st[2], UI.mono))
		grid.add_child(c)
	v.add_child(grid)
	# armaments, coloured by damage type
	v.add_child(UI.label("ARMAMENTS", 10, UI.MUTED, UI.mono))
	for w in d.get("wpn", []):
		var h := UI.hbox(6)
		var dot := ColorRect.new()
		dot.color = DB.WC.get(str(w[1]), UI.FG)
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(dot)
		h.add_child(UI.label("%s  ·  %s" % [str(w[0]), str(w[1])], 13, UI.FG))
		v.add_child(h)
	if note != "":
		v.add_child(UI.label(note, 12, UI.ORE, UI.mono))
	var b := UI.accent_button(action, cb)
	b.disabled = not can
	v.add_child(b)
	card.add_child(v)
	sheet_rows.add_child(card)
	return card

## Ships of a class you can warp in (no capitals, Concordias or pirate hulls).
func _class_ships(cl: String) -> Array:
	var out: Array = []
	for sid in DB.CLASS.keys():
		if DB.CLASS[sid] == cl and sid != "concordia" and DB.U.has(sid) and DB.COST.has(sid) and DB.ships.get(sid, {}).get("tier", "") != "P" and DB.ships.get(sid, {}).get("tier", "") != "O":
			out.append(sid)
	out.sort_custom(func(x, y): return DB.COST[x] < DB.COST[y])
	return out

func warp_cost(sid: String) -> int:
	return int(DB.COST.get(sid, 150))

func _reinforce_ship(ship_id: String, cost: int) -> void:
	if sim.credits < cost:
		show_toast("Not enough minerals (%d)" % cost)
		Audio.ui("error")
		return
	if sim.captain == null or not sim.captain.alive:
		return
	var slot: int = sim.free_wing_slot()
	if slot < 0:
		show_toast("Your formation is full")
		return
	var entry := {"id": ship_id, "dmg": 0.0, "slot": slot}
	var spawn_at: Vector2 = sim.wing_pos(slot)
	sim.credits -= cost
	if camp != null:
		camp.credits = int(sim.credits)
		camp.player.wing.append(entry)
	var created: Array = sim.spawn_group("blue", [entry], spawn_at.y, true, true)
	for unit in created:
		unit.pos = spawn_at
		sim.fx.warp_in(spawn_at, unit.rot, unit.length, DB.TEAMS.blue.e, 1.0)
	Audio.ui("build")
	open_sheet("fleet")

func _build_fleet() -> void:
	sheet_title.text = "Fleet"
	var wings: Array = sim.units.filter(func(u): return u.alive and u.wing)
	var free_slots: int = maxi(0, Sim.WING_MAX - wings.size())
	sheet_note.text = "%d/%d wingmen · %d reinforcement slots available. Drag ships in the formation to reposition them." % [wings.size(), Sim.WING_MAX, free_slots]
	var mode_b := UI.button("Wingmen: " + ("engage freely" if sim.wing_free else "hold formation"), func():
		sim.wing_free = not sim.wing_free
		if camp != null:
			camp.wing_free = sim.wing_free
		open_sheet("fleet"), 36)
	mode_b.tooltip_text = "Engage freely: wingmen break formation to attack threats and defend you. Hold: they keep their positions."
	sheet_rows.add_child(mode_b)
	var formation := FormationView.new()
	formation.setup(self)
	sheet_rows.add_child(formation)
	_head("REINFORCE FLEET")
	var tabs := UI.hbox(6)
	for cl in ["light", "medium", "large"]:
		var selected_class: String = cl
		var tab := UI.button(DB.CLASS_NAME[cl], func():
			pick_class = selected_class
			open_sheet("fleet"), 36)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_stylebox_override("normal", UI.box(Color(UI.ACCENT, 0.18) if pick_class == cl else Color(1, 1, 1, 0.03), UI.ACCENT if pick_class == cl else UI.LINE, 6))
		tabs.add_child(tab)
	sheet_rows.add_child(tabs)
	if free_slots <= 0:
		sheet_rows.add_child(UI.label("Formation full · lose or dismiss a wingman before reinforcing.", 12, UI.MUTED))
		return
	for sid in _class_ships(pick_class):
		var cost: int = warp_cost(sid)
		var ship_id: String = sid
		var row := UI.hbox(8)
		var picture := ShipIcon.new()
		picture.setup(sid, 54.0)
		row.add_child(picture)
		var info := UI.vbox(1)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label(DB.ships[sid].name, 14, UI.FG, UI.display_bold))
		info.add_child(UI.label("%s · %s" % [DB.class_name_of(sid), str(DB.ships[sid].get("role", ""))], 11, UI.MUTED))
		row.add_child(info)
		var reinforce := UI.button("Reinforce\n%d" % cost, _reinforce_ship.bind(ship_id, cost), 42)
		reinforce.disabled = sim.credits < cost
		row.add_child(reinforce)
		sheet_rows.add_child(row)

## An accepted expansion launches its Concordia task group; if you're at home it warps in right here.
func _launch_live(m: Dictionary) -> void:
	if m.kind != "deploy" or not m.has("fleet"):
		return
	for f in camp.fleets:
		if f.id == m.fleet and f.node == camp.player.node:
			sim.warp_group("blue", f.ships, "line", f.id)
			banner("CONCORDIA TASK GROUP WARPING IN", Color("#5be08a"))
			comms_box.say("ally_warp", "blue", "concordia")
			return

## Hail an allied task group: they tell you what they're doing.
func _hail(u: Ent.Unit) -> void:
	var f = null
	for x in camp.fleets:
		if x.id == u.fleet_tag:
			f = x
	var what: String = camp.intent_text(f) if f != null else "Holding position"
	var line: String = what + ". "
	if f != null and f.get("mcv", false):
		line += "Keep the sector clear and we'll unfold the Citadel." if f.path.is_empty() else "Stay close, captain. We can't take a fight alone."
	else:
		line += "Good to have you with us."
	comms_box.say("ally_warp", "blue", u.ship, {"ace": u.ace} if u.ace != "" else {})
	show_event(u.ace if u.ace != "" else "Allied task group", line, [["Understood", func(): pass]])

## A civilian colony: trade, or ask for a volunteer ship (once per visit, only when it's safe).
var volunteer_turn := -1
func _colony_card() -> void:
	var n: Dictionary = camp.nodes[camp.player.node]
	var trade := func():
		if sim.salvage < 60:
			show_toast("Not enough salvage")
			return
		sim.salvage -= 60
		camp.salvage = sim.salvage
		sim.credits += 120
		camp.credits = int(sim.credits)
		banner("TRADED: +120 MINERALS", DB.TEAMS.civ.t)
	var ask := func():
		var unsafe: bool = sim.units.any(func(u): return u.alive and (u.team == "red" or u.team == "pirate" or u.team == "old"))
		if unsafe or volunteer_turn == camp.turn:
			show_toast("They won't send anyone while raiders are here" if unsafe else "No more volunteers this turn")
			return
		volunteer_turn = camp.turn
		var sid: String = ["lancer", "aegis", "wasp"][randi() % 3]
		camp.player.wing.append({"id": sid, "dmg": 0.0})
		if sim.captain != null:
			sim.spawn_group("blue", [{"id": sid, "dmg": 0.0}], sim.captain.pos.y, true, true)
		banner("COLONY VOLUNTEER: %s JOINS YOU" % DB.ships[sid].name.to_upper(), DB.TEAMS.civ.t)
	show_event("Colony of %s" % n.name, "Civilian habitats and miners. Raiders, pirates and Old Ones prey on them; keep them safe and they'll help you.",
		[["Trade 60 salvage for 120 minerals", trade], ["Ask for a volunteer", ask], ["Leave", func(): pass]])

## Rust Clan: pay them to fight for you this battle, or order an attack.
func _bribe_card(u: Ent.Unit) -> void:
	var n := 0
	var boss := false
	for x in sim.units:
		if x.alive and x.team == "pirate":
			n += 1
			boss = boss or x.ship == "maw"
	var price: int = 40 * n + (300 if boss else 0)
	var pay := func():
		if sim.salvage < price:
			show_toast("Not enough salvage")
			return
		sim.salvage -= price
		camp.salvage = sim.salvage
		sim.pirates_hired = true
		sim._cache.clear()
		comms_box.say("pirate_paid", "pirate", u.ship)
		banner("THE CLAN FIGHTS FOR YOU", DB.TEAMS.pirate.t)
	var hit := func(): sim.order_attack(u)
	show_event("Rust Clan", "Scavengers hail you. Pay %d salvage and they turn on the enemy for the rest of this battle." % price,
		[["Pay %d" % price, pay], ["Attack them", hit], ["Ignore", func(): pass]])

func _derelict_card(wreck: Dictionary) -> void:
	if wreck.get("investigated", false):
		return
	var recover := func(salvage_gain: int, tech_gain: int, message: String):
		if wreck.get("investigated", false):
			return
		wreck["investigated"] = true
		wreck["t"] = 0.1
		sim.salvage += salvage_gain
		sim.tech += tech_gain
		if camp != null:
			camp.salvage = sim.salvage
			camp.tech = sim.tech
			camp.nodes[camp.player.node]["derelict_cleared"] = true
			camp._log(message)
		banner("DERELICT STRIPPED · +%d SALVAGE · +%d TECH" % [salvage_gain, tech_gain], Color("#d2a66b"))
	var blackbox := func(): recover.call(35, 3, "Recovered the derelict's encrypted black box and reactor telemetry.")
	var strip := func(): recover.call(110, 0, "Stripped intact weapons, armor and power couplings from a derelict capital.")
	var reboot := func():
		if wreck.get("investigated", false):
			return
		if sim.director == null or not sim.director.activate_derelict(wreck):
			show_toast("The derelict reactor could not be restarted")
			return
		if camp != null:
			camp.nodes[camp.player.node]["derelict_cleared"] = true
			camp._log("The player authorized a derelict reactor reboot. A damaged hostile capital came online.")
	show_event("Dormant battleship", "A dead capital hull is drifting with its reactor cold. Recover its black box, strip valuable systems, or risk a manual reboot. Nothing happens until you choose.",
		[["Recover black box · +3 tech", blackbox], ["Strip weapons · +110 salvage", strip], ["Reboot reactor", reboot], ["Leave it", func(): pass]])

func _mission_row(m: Dictionary, btns: Array, active: bool) -> void:
	var row := UI.hbox(10)
	var g := Glyph.make(Missions.KINDS[m.kind].glyph, Color("#ffe27a") if active else UI.FG, 28)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(g)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.label(str(m.title), 14, UI.FG, UI.display))
	var brief := UI.label(str(m.get("brief", "")), 11, UI.FG)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(brief)
	var bits: Array = [camp.nodes[m.target].name, "%dt" % m.turns]
	if m.need > 1:
		bits.append("%d/%d" % [m.got, m.need])
	var r: Dictionary = m.reward
	if r.scrap > 0:
		bits.append("+%d salvage" % r.scrap)
	if r.tech > 0:
		bits.append("+%d tech" % r.tech)
	if r.module != "":
		bits.append(Engineering.MODULES[r.module].name)
	if r.ship != "":
		bits.append(DB.ships[r.ship].name)
	if r.special != "":
		bits.append({"delay": "armada delayed", "reveal": "capital revealed", "shipyard": "new shipyard", "tech_delay": "enemy research delayed",
			"dock": "new Dock", "largedock": "new Large Dock"}.get(r.special, str(r.special)))
	if int(r.get("rp", 0)) > 0:
		bits.append("+%d RP" % int(r.rp))
	var l := UI.label(" · ".join(bits), 12, UI.MUTED, UI.mono)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	row.add_child(v)
	for b in btns:
		row.add_child(b)
	sheet_rows.add_child(row)

func _build_missions() -> void:
	var here: int = camp.player.node
	sheet_title.text = "Missions"
	sheet_note.text = "%d/%d active" % [camp.missions.size(), Missions.MAX_ACTIVE]
	if not camp.missions.is_empty():
		_head("ACTIVE")
		for m in camp.missions:
			_mission_row(m, [], true)
	var offers: Array = Missions.offers_at(camp, here)
	if not offers.is_empty():
		_head("BOARD · " + str(camp.nodes[here].name).to_upper())
		for i in offers.size():
			var idx := i
			var take := func():
				var msg := Missions.accept(camp, here, idx)
				if msg != "":
					show_toast(msg)
					Audio.ui("error")
				else:
					Audio.ui("build")
					_launch_live(camp.missions[-1])
					open_sheet("missions")
			var b := UI.button("Accept", take, 40)
			b.disabled = camp.missions.size() >= Missions.MAX_ACTIVE
			_mission_row(offers[i], [b], false)
	elif camp.missions.is_empty():
		sheet_note.text = "No mission board here. Allied bases post missions."

func _in_combat() -> bool:
	if sim.units.any(func(u): return u.alive and u.team == "red"):
		return true
	return sim.captain != null and sim.captain.alive and sim.t - sim.captain.last_hit < 6.0

## Your ship drawn big with its hardpoints as buttons: tap a cargo module, then a hardpoint, to fit it there.
class HardpointView extends Control:
	var hud
	const K := 5.0
	const CENTER := Vector2(170, 170)
	func setup(h) -> void:
		hud = h
		custom_minimum_size = Vector2(340, 340)
		mouse_filter = Control.MOUSE_FILTER_PASS
		var e: Dictionary = hud.camp.eng
		var selected_id: String = "" if hud.fit_pick < 0 or hud.fit_pick >= e.cargo.size() else e.cargo[hud.fit_pick]
		var pick: String = "" if selected_id == "" else Engineering.MODULES[selected_id].kind
		var selected_tier: int = 1 if selected_id == "" else int(Engineering.MODULES[selected_id].get("tier", 1))
		for kind in ["w", "u"]:
			var pts: Array = Engineering.W_POINTS if kind == "w" else Engineering.U_POINTS
			var list: Array = e[kind]
			for k in list.size():
				var id: String = list[k]
				var b := Button.new()
				b.custom_minimum_size = Vector2(56, 56)
				b.size = b.custom_minimum_size
				var target_center: Vector2 = CENTER + pts[k] * K
				if kind == "w":
					target_center += Vector2(-10.5 if k == 0 else (10.5 if k == 1 else 0.0), -6.0 if k < 2 else 0.0)
				else:
					target_center += Vector2(-4.0 if k == 0 else (4.0 if k == 1 else 0.0), 30.0 if k < 2 else -8.0)
				b.position = target_center - Vector2(28, 28)
				var col: Color = Color("#ffc861") if kind == "w" else UI.SHIELD
				var lit: bool = pick == kind and selected_tier <= int(e.tier)
				var tier_locked: bool = pick == kind and selected_tier > int(e.tier)
				var kind_locked: bool = pick != "" and pick != kind
				var border: Color = Color(UI.RED, 0.9) if tier_locked else Color(UI.MUTED, 0.55) if kind_locked else Color(col, 1.0 if lit else 0.55)
				var background := Color(0.03, 0.05, 0.08, 0.96)
				if kind_locked:
					background.a = 0.72
					b.modulate.a = 0.55
				b.add_theme_stylebox_override("normal", UI.box(background, border, 21, 2 if lit or tier_locked else 1))
				b.add_theme_stylebox_override("hover", UI.box(Color(0.1, 0.14, 0.2, 0.98), Color(UI.MUTED, 0.8) if kind_locked else col, 21, 2))
				b.add_theme_stylebox_override("pressed", UI.box(col, col, 21, 2))
				b.set_meta("compatible", lit)
				b.tooltip_text = ("%s hardpoint: empty" % ("Weapon" if kind == "w" else "Utility")) if id == "" else "%s: %s\n%s\nTap to unload to cargo" % ["Weapon" if kind == "w" else "Utility", Engineering.MODULES[id].name, Engineering.MODULES[id].desc]
				if kind_locked:
					b.tooltip_text = "%s\nSelected module requires a %s hardpoint" % [b.tooltip_text, "weapon" if pick == "w" else "utility"]
				elif tier_locked:
					b.tooltip_text = "%s\nNeeds Mk %d hull" % [b.tooltip_text, selected_tier]
				if id == "":
					b.text = "+"
					b.add_theme_color_override("font_color", col)
				else:
					b.add_child(hud._tur_icon(hud._mod_tur(id), 4.2))
				b.focus_mode = Control.FOCUS_ALL
				var kd: String = kind
				var kk: int = k
				b.pressed.connect(func(): hud._hardpoint(kd, kk))
				add_child(b)
	func _draw() -> void:
		draw_circle(CENTER, 160.0, Color(0.05, 0.08, 0.12, 0.72))
		draw_arc(CENTER, 158.0, 0.0, TAU, 72, Color(0.35, 0.55, 0.68, 0.26), 1.0, true)
		draw_arc(CENTER, 112.0, 0.0, TAU, 72, Color(0.35, 0.55, 0.68, 0.13), 1.0, true)
		draw_line(CENTER + Vector2(-145, 0), CENTER + Vector2(145, 0), Color(0.35, 0.55, 0.68, 0.12), 1.0)
		draw_line(CENTER + Vector2(0, -145), CENTER + Vector2(0, 145), Color(0.35, 0.55, 0.68, 0.12), 1.0)
		draw_set_transform(CENTER, 0.0)
		Art.draw(self, "ship:falchion:blue", 1.28)
		draw_set_transform(Vector2.ZERO)

## Fleet formation: drag wingmen around your ship; use Reinforce buttons to add ships.
class FormationView extends Control:
	var hud
	var drag := -1
	var drag_pos := Vector2.ZERO
	const K := 1.35
	func setup(h) -> void:
		hud = h
		custom_minimum_size = Vector2(380, 300)
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _off(u) -> Vector2:
		return u.woff if u.woff != Vector2.INF else Sim.WING_SLOTS[maxi(0, u.wslot) % Sim.WING_SLOTS.size()]
	func to_panel(off: Vector2) -> Vector2:
		return size / 2.0 + Vector2(-off.y, off.x) * K   # your ship faces right, like on the battlefield
	func to_off(q: Vector2) -> Vector2:
		var d: Vector2 = (q - size / 2.0) / K
		return Vector2(d.y, -d.x)
	func _wings() -> Array:
		return hud.sim.units.filter(func(u): return u.alive and u.wing)
	func _start_drag(pos: Vector2) -> void:
		for unit in _wings():
			if to_panel(_off(unit)).distance_to(pos) < 24.0:
				drag = unit.id
				drag_pos = pos
				accept_event()
				return
	func _finish_drag(pos: Vector2) -> void:
		if drag < 0:
			return
		for unit in _wings():
			if unit.id == drag:
				var offset := to_off(pos)
				if offset.length() < 40.0:
					offset = offset.normalized() * 40.0
				unit.woff = offset.limit_length(170.0)
		drag = -1
		Audio.ui("tap")
		queue_redraw()
		accept_event()
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_start_drag(ev.position)
			else:
				_finish_drag(ev.position)
		elif ev is InputEventMouseMotion and drag >= 0:
			drag_pos = ev.position
			queue_redraw()
			accept_event()
		elif ev is InputEventScreenTouch:
			if ev.pressed:
				_start_drag(ev.position)
			else:
				_finish_drag(ev.position)
		elif ev is InputEventScreenDrag and drag >= 0:
			drag_pos = ev.position
			queue_redraw()
			accept_event()
	func _process(_dt: float) -> void:
		if drag >= 0:
			queue_redraw()
	func _draw() -> void:
		var c := size / 2.0
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.08, 0.8))
		for r in [60.0, 120.0, 170.0]:
			draw_arc(c, r * K, 0, TAU, 48, Color(0.3, 0.5, 0.6, 0.15), 1.0, true)
		draw_line(c, c + Vector2(80, 0), Color(1, 0.8, 0.4, 0.3), 1.0)
		draw_set_transform(c, PI / 2.0)
		Art.draw(self, "ship:falchion:blue", 1.2)
		draw_set_transform(Vector2.ZERO)
		for u in _wings():
			var q: Vector2 = drag_pos if u.id == drag else to_panel(_off(u))
			draw_circle(q, 20.0, Color(0.31, 0.7, 1.0, 0.12))
			draw_set_transform(q, PI / 2.0)
			Art.draw(self, "ship:%s:blue" % u.ship, 0.75)
			draw_set_transform(Vector2.ZERO)

var fit_pick := -1                 # Refit: cargo module waiting for a hardpoint
var inspect_ent = null             # long-press details target
var _eng_wide_layout := true

func _hardpoint(kind: String, k: int) -> void:
	var e: Dictionary = camp.eng
	if fit_pick >= 0 and fit_pick < e.cargo.size():
		var id: String = e.cargo[fit_pick]
		var name: String = str(Engineering.MODULES[id].name)
		var target_name: String = "weapon" if kind == "w" else "utility"
		var replaced: String = str(e[kind][k])
		var msg := Engineering.fit_at(e, fit_pick, kind, k)
		if msg == "":
			fit_pick = -1
		var confirmation := "Installed %s in %s hardpoint." % [name, target_name]
		if replaced != "":
			confirmation += " %s moved to cargo." % str(Engineering.MODULES[replaced].name)
		_eng_changed(msg, confirmation)
	elif e[kind][k] != "":
		var id: String = str(e[kind][k])
		var name: String = str(Engineering.MODULES[id].name)
		_eng_changed(Engineering.unfit(e, kind, k), "%s moved to cargo." % name)
	else:
		show_toast("Pick a module from your cargo first")

func on_long(p: Vector2) -> void:
	if sim == null:
		return
	var best = null
	var bd := 1e9
	for u in sim.units:
		var d: float = u.pos.distance_to(p)
		if u.alive and d < maxf(18.0, u.rad + 8.0) and d < bd:
			bd = d
			best = u
	if best == null:
		for st in sim.stations:
			if st.alive and st.pos.distance_to(p) < sim.footprint(st.sid):
				best = st
	if best == null:
		return
	inspect_ent = best
	Audio.ui("tap")
	open_sheet("inspect")

func _build_inspect() -> void:
	var e = inspect_ent
	if e == null or not e.alive:
		close_sheet()
		return
	var side_name: String = {"blue": "Allied", "red": "Enemy", "pirate": "Rust Clan", "old": "Old One", "civ": "Civilian"}.get(e.team, e.team)
	sheet_title.text = side_name
	sheet_note.text = ""
	if e is Ent.Unit:
		var tag: String = "Hull %d%% · Shields %d%%%s" % [roundi(100.0 * e.hp / maxf(1.0, e.maxhp)), roundi(100.0 * e.sh / maxf(1.0, e.maxsh)) if e.maxsh > 0 else 0,
			("  ·  " + e.ace) if e.ace != "" else ""]
		_ship_card(e.ship, "Close", close_sheet, true, tag)
	else:
		var d: Dictionary = DB.stations.get(e.sid, {})
		_row("st:%s:%s" % [e.sid, "blue" if e.team == "blue" else ("red" if e.team == "red" else e.team)], str(Campaign.CAMP_NAMES.get(e.sid, d.get("name", e.sid))),
			"%s\nHull %d%%" % [str(d.get("desc", "")), roundi(100.0 * e.hp / maxf(1.0, e.maxhp))], [])

## A turret drawn large (barrels up) for UI tiles and chips.
class TurIcon extends Control:
	var type := ""
	var sc := 9.0
	func _draw() -> void:
		draw_set_transform(size / 2.0 + Vector2(0, sc * 1.0), -PI / 2.0)
		Art.draw(self, "tur:%s:barrels:blue" % type, sc)
		Art.draw(self, "tur:%s:top:blue" % type, sc)
		draw_set_transform(Vector2.ZERO)

static func _tur_icon(type: String, sc: float) -> Control:
	var t := TurIcon.new()
	t.type = type
	t.sc = sc
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	return t

class ShipIcon extends Control:
	var ship_id := ""
	var icon_size := 58.0
	func setup(id: String, size_px := 58.0) -> void:
		ship_id = id
		icon_size = size_px
		custom_minimum_size = Vector2(icon_size, icon_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if not DB.ships.has(ship_id) or not Art.is_ready:
			return
		var d: Dictionary = DB.ships[ship_id]
		var b: Dictionary = d.get("bounds", {"hw": 16.0, "top": -20.0, "bot": 20.0})
		var hull_h: float = float(b.bot) - float(b.top)
		var scale_factor: float = minf(0.62, 38.0 / maxf(float(b.hw) * 2.0, hull_h))
		var center := size * 0.5
		draw_set_transform(center)
		Art.draw(self, "ship:%s:blue" % ship_id, scale_factor)
		for turret in d.get("turrets", []):
			var p := Vector2(float(turret.get("x", 0.0)), float(turret.get("y", 0.0))) * scale_factor
			var turret_scale: float = scale_factor * float(turret.get("r", 2.8))
			draw_set_transform(center + p, -PI / 2.0)
			Art.draw(self, "tur:%s:barrels:blue" % str(turret.type), turret_scale)
			Art.draw(self, "tur:%s:top:blue" % str(turret.type), turret_scale)
		draw_set_transform(Vector2.ZERO)

static func _mod_tur(id: String) -> String:
	var m: Dictionary = Engineering.MODULES[id]
	return m.tur if m.tur != "" else str(m.get("icon", "tur:pod")).split(":")[1]

## A square icon button with a tiny caption under it. With no texture, `glyph` is shown on the button.
func _tile(tex: Texture2D, caption: String, tip: String, cb: Callable, col := UI.FG, dim := false, glyph := "", tur := "", ship_id := "") -> Control:
	var v := UI.vbox(2)
	var b := Button.new()
	b.custom_minimum_size = Vector2(58, 58)
	b.icon = tex
	b.expand_icon = true
	b.text = glyph
	b.tooltip_text = tip
	b.add_theme_color_override("font_color", col)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_stylebox_override("normal", UI.box(Color(0.06, 0.09, 0.13, 0.95), Color(col, 0.55 if not dim else 0.2), 8))
	b.add_theme_stylebox_override("hover", UI.box(Color(0.1, 0.14, 0.2, 0.95), Color(col, 0.9), 8))
	b.modulate = Color(1, 1, 1, 0.45 if dim else 1.0)
	b.pressed.connect(cb)
	if ship_id != "":
		var icon := ShipIcon.new()
		icon.setup(ship_id)
		b.add_child(icon)
	elif tur != "":
		b.add_child(_tur_icon(tur, 9.0))
	v.add_child(b)
	if caption != "":
		var l := UI.label(caption, 11, col, UI.mono)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	return v

func _stat(tex, txt: String, col: Color, tip: String) -> Control:
	var h := UI.hbox(3)
	h.tooltip_text = tip
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	if tex is String:
		var ic := _tur_icon(tex, 4.2)
		ic.set_anchors_preset(Control.PRESET_TOP_LEFT)
		ic.custom_minimum_size = Vector2(22, 22)
		h.add_child(ic)
	else:
		var sw := ColorRect.new()
		sw.color = col
		sw.custom_minimum_size = Vector2(8, 8)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(sw)
	var l := UI.label(txt, 13, col, UI.mono)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	return h

func _head(txt: String) -> void:
	sheet_rows.add_child(UI.label(txt, 11, UI.MUTED, UI.mono))

func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	sheet_rows.add_child(f)
	return f

func _eng_changed(msg := "", confirmation := "") -> void:
	if msg != "":
		show_toast(msg)
		Audio.ui("error")
		return
	sim.refit_captain(camp.eng)
	open_sheet("eng")
	Audio.ui("build")
	if confirmation != "":
		show_toast(confirmation)

func _build_eng() -> void:
	var e: Dictionary = camp.eng
	sheet_title.text = "SHIP REFIT  /  FALCHION"
	sheet_note.text = "Scroll to see the full loadout. Select cargo to preview it, then choose a matching hardpoint; replaced modules return to cargo."
	var cp = sim.captain
	var d: Dictionary = cp.def if cp != null else sim._captain_def()

	# Compact ship status and hull progression across the top of the workstation.
	var overview := PanelContainer.new()
	overview.add_theme_stylebox_override("panel", UI.box(Color(0.045, 0.065, 0.095, 0.96), UI.LINE, 10))
	var ov := UI.vbox(6)
	var top_line := UI.hbox(10)
	var hull_title := UI.label("FALCHION HULL  ·  MK %d / %d" % [e.tier, Engineering.MAX_TIER], 15, UI.BLUE_L, UI.display_bold)
	hull_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(hull_title)
	var cost := Engineering.next_cost(e)
	if cost >= 0:
		var extra := ""
		if e.tier + 1 == 3:
			extra = " · unlocks weapon mount"
		elif e.tier + 1 == 5:
			extra = " · unlocks utility mount"
		var upgrade := UI.accent_button("UPGRADE  ·  %d TECH" % cost, func():
			if sim.tech < cost:
				show_toast("Need %d tech" % cost)
				Audio.ui("error")
				return
			sim.tech -= cost
			camp.tech = sim.tech
			Engineering.upgrade(camp.eng)
			_eng_changed(), 56)
		upgrade.disabled = sim.tech < cost
		upgrade.tooltip_text = "+12%% hull and shield%s" % extra
		upgrade.custom_minimum_size.x = 190
		top_line.add_child(upgrade)
	else:
		top_line.add_child(UI.label("MAXIMUM FRAME", 12, UI.HEAL, UI.mono))
	ov.add_child(top_line)
	ov.add_child(UI.label("RESULTING SHIP STATS", 10, UI.MUTED, UI.mono))
	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 14)
	stats.add_theme_constant_override("v_separation", 6)
	stats.add_child(_stat(null, "%d HULL" % roundi(d.hp), UI.HEAL, "Current hull capacity"))
	stats.add_child(_stat(null, "%d SHIELD" % roundi(d.sh), UI.SHIELD, "Current shield capacity"))
	stats.add_child(_stat(null, "%d ARMOR" % (int(DB.ships.falchion.get("ar", 0)) + int(d.get("ar_add", 0))), UI.MUTED, "Armor reduction per hit"))
	stats.add_child(_stat(null, "%d RANGE" % roundi(d.rng), UI.ACCENT, "Weapon engagement range"))
	var dps := Engineering.dps(d)
	for k in dps.keys():
		stats.add_child(_stat(str(DT_ICON.get(k, "tur:battery:top:blue")).split(":")[1], "%.1f DPS" % dps[k], DT_COL.get(k, UI.FG), "%s damage per second" % str(k).capitalize()))
	ov.add_child(stats)
	overview.add_child(ov)
	sheet_rows.add_child(overview)

	# Keep the hardpoints beside the inventory on wide screens; stack them on compact phone layouts.
	var wide_layout: bool = _refit_wide_layout()
	_eng_wide_layout = wide_layout
	var work: BoxContainer = UI.hbox(12) if wide_layout else UI.vbox(12)
	work.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var ship_panel := PanelContainer.new()
	ship_panel.custom_minimum_size.x = 380.0 if wide_layout else 0.0
	ship_panel.add_theme_stylebox_override("panel", UI.box(Color(0.035, 0.052, 0.078, 0.92), UI.LINE, 10))
	var ship_col := UI.vbox(5)
	ship_col.add_child(UI.label("INSTALLED EQUIPMENT  ·  HARDPOINTS", 12, UI.MUTED, UI.mono))
	var hv := HardpointView.new()
	hv.setup(self)
	var ship_center := CenterContainer.new()
	ship_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_center.add_child(hv)
	ship_col.add_child(ship_center)
	var weapon_count: int = e.w.size()
	var utility_count: int = e.u.size()
	ship_col.add_child(UI.label("%d WEAPON MOUNTS  ·  %d UTILITY MOUNTS" % [weapon_count, utility_count], 10, UI.MUTED, UI.mono))
	var installed := HFlowContainer.new()
	installed.add_theme_constant_override("h_separation", 8)
	installed.add_theme_constant_override("v_separation", 4)
	var installed_count := 0
	for kind in ["w", "u"]:
		var prefix: String = "W" if kind == "w" else "U"
		var col: Color = UI.ACCENT if kind == "w" else UI.SHIELD
		for slot in e[kind].size():
			var id: String = str(e[kind][slot])
			if id == "":
				continue
			installed.add_child(UI.label("%s%d  %s" % [prefix, slot + 1, str(Engineering.MODULES[id].name)], 11, col))
			installed_count += 1
	if installed_count == 0:
		installed.add_child(UI.label("No modules installed", 11, UI.MUTED))
	ship_col.add_child(installed)
	var hint := UI.label("Tap an installed mount to unload it. Select cargo to fit or swap a module.", 11, UI.BLUE_L)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.max_lines_visible = 3
	ship_col.add_child(hint)
	ship_panel.add_child(ship_col)
	work.add_child(ship_panel)

	var inventory_panel := PanelContainer.new()
	inventory_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_panel.add_theme_stylebox_override("panel", UI.box(Color(0.035, 0.052, 0.078, 0.92), UI.LINE, 10))
	var inv := UI.vbox(7)
	var inv_head := UI.hbox(8)
	inv_head.add_child(UI.label("AVAILABLE EQUIPMENT  ·  CARGO", 12, UI.MUTED, UI.mono))
	var cargo_count := UI.label("%d / %d" % [e.cargo.size(), Engineering.cargo_cap(e)], 12, UI.ORE, UI.mono)
	cargo_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cargo_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inv_head.add_child(cargo_count)
	inv.add_child(inv_head)
	if fit_pick >= 0 and fit_pick < e.cargo.size():
		var selected: String = e.cargo[fit_pick]
		var selected_mod: Dictionary = Engineering.MODULES[selected]
		var detail := PanelContainer.new()
		detail.add_theme_stylebox_override("panel", UI.box(Color(UI.ACCENT, 0.10), Color(UI.ACCENT, 0.65), 8))
		var dv := UI.vbox(3)
		dv.add_child(UI.label("SELECTED MODULE  ·  %s" % str(selected_mod.name).to_upper(), 13, UI.ACCENT, UI.display_bold))
		var dd := UI.label("%s\n%s" % [Engineering.preview(selected), selected_mod.desc], 11, UI.FG)
		dd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dd.max_lines_visible = 4
		dv.add_child(dd)
		detail.add_child(dv)
		inv.add_child(detail)
	else:
		inv.add_child(UI.label("Select a module to compare its effect and highlight compatible hardpoints.", 11, UI.MUTED))
	var cargo_list := UI.vbox(6)
	cargo_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in e.cargo.size():
		var id: String = e.cargo[i]
		var m: Dictionary = Engineering.MODULES[id]
		var ii: int = i
		var selected_now: bool = fit_pick == ii
		var row := UI.hbox(5)
		var choose := Button.new()
		choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choose.custom_minimum_size.y = 72
		choose.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choose.text = "%s  ·  %s%s\n%s\n%s" % [str(m.name), "WEAPON" if m.kind == "w" else "UTILITY", "  /  MK %d+" % int(m.get("tier", 1)), Engineering.preview(id), str(m.desc)]
		choose.tooltip_text = "%s\n%s\n%s" % [m.name, m.desc, Engineering.preview(id)]
		choose.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choose.add_theme_font_size_override("font_size", 12)
		choose.add_theme_stylebox_override("normal", UI.box(Color(UI.ACCENT, 0.14) if selected_now else Color(0.06, 0.085, 0.12, 0.94), UI.ACCENT if selected_now else UI.LINE, 8, 1))
		choose.add_theme_stylebox_override("hover", UI.box(Color(0.10, 0.15, 0.20, 0.98), UI.ACCENT, 8, 1))
		choose.add_theme_stylebox_override("focus", UI.box(Color(0.10, 0.15, 0.20, 0.98), UI.ACCENT, 8, 2))
		choose.pressed.connect(func():
			fit_pick = ii
			Audio.ui("tap")
			open_sheet("eng"))
		row.add_child(choose)
		var half: int = int(m.price / 2)
		var sell := UI.button("SELL\n%d" % half, func():
			camp.eng.cargo.remove_at(ii)
			if fit_pick == ii:
				fit_pick = -1
			elif fit_pick > ii:
				fit_pick -= 1
			sim.salvage += half
			camp.salvage = sim.salvage
			_eng_changed(), 56)
		sell.add_theme_color_override("font_color", UI.ORE)
		sell.custom_minimum_size.x = 68
		row.add_child(sell)
		cargo_list.add_child(row)
	if e.cargo.is_empty():
		cargo_list.add_child(UI.label("Cargo hold empty. Recover modules from salvage or visit an allied station shop.", 12, UI.MUTED))
	inv.add_child(cargo_list)
	inventory_panel.add_child(inv)
	work.add_child(inventory_panel)
	sheet_rows.add_child(work)

	# Keep per-weapon research accessible, but separate it from the fitting workflow.
	if e.w.any(func(id): return id != ""):
		_head("WEAPON SYSTEM UPGRADES  ·  PURCHASED WITH TECH")
		_build_weapon_upgrades(e)

## Per-weapon upgrades (tech): multishot, reload, range, hull damage, shield damage. Every fitted weapon takes them.
func _build_weapon_upgrades(e: Dictionary) -> void:
	var seen := {}
	for id in e.get("w", []):
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		var m: Dictionary = Engineering.MODULES[id]
		_head("UPGRADE · %s" % str(m.name).to_upper())
		var f := _flow()
		for tr in Engineering.UPG.keys():
			var ug: Dictionary = Engineering.UPG[tr]
			var lv: int = Engineering.up_level(e, id, tr)
			var c: int = Engineering.up_cost(e, id, tr)
			var wid: String = id
			var trk: String = tr
			var buy := func():
				var cc: int = Engineering.up_cost(camp.eng, wid, trk)
				if cc < 0:
					return
				if sim.tech < cc:
					_eng_changed("Need %d tech" % cc)
					return
				sim.tech -= cc
				camp.tech = sim.tech
				Engineering.upgrade_weapon(camp.eng, wid, trk)
				_eng_changed()
			var cap: String = ("%d/%d" % [lv, int(ug.max)]) if c < 0 else ("%d/%d · %dt" % [lv, int(ug.max), c])
			var tip: String = "%s (%s): %s. Level %d of %d%s" % [ug.name, m.name, ug.desc, lv, int(ug.max), "" if c < 0 else ", next costs %d tech" % c]
			f.add_child(_tile(null, cap, tip, buy, UI.HEAL if lv > 0 else UI.FG, c < 0 or sim.tech < c, str(ug.glyph)))

## Station hub (click an allied Citadel or your HQ): missions, the module shop and research, as tabs.
var hub_tab := "missions"
func _build_station() -> void:
	var tabs := UI.hbox(6)
	for t in [["missions", "Missions"], ["fleets", "Fleets"], ["shop", "Shop"], ["reserves", "Reserves"], ["research", "Research"], ["defense", "Defenses"]]:
		var tk: String = t[0]
		var b := UI.button(t[1], func():
			hub_tab = tk
			open_sheet("station"), 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("normal", UI.box(Color(UI.ACCENT, 0.18) if hub_tab == tk else Color(1, 1, 1, 0.03), UI.ACCENT if hub_tab == tk else UI.LINE, 6))
		tabs.add_child(b)
	sheet_rows.add_child(tabs)
	match hub_tab:
		"missions": _build_missions()
		"shop": _build_shop()
		"reserves": _build_reserves()
		"defense": _build_defenses()
		"fleets": _build_requests()
		_: _build_tech()
	sheet_title.text = "Station · " + str(camp.nodes[camp.player.node].name)

## Request a strike fleet (hunts an enemy fleet) or a siege fleet (breaks an enemy base) from this station, paid in salvage.
func _build_requests() -> void:
	var here: int = camp.player.node
	var cd: int = camp.request_cooldown(here)
	sheet_note.text = "Send allied fleets from this station, paid in salvage (%d). One fleet every 4 turns per station.%s" % [sim.salvage, "" if cd == 0 else " Ready in %d turn%s." % [cd, "" if cd == 1 else "s"]]
	for kind in ["attack", "siege"]:
		var rq: Dictionary = Campaign.REQUESTS[kind]
		_head("%s · %d SALVAGE" % [str(rq.name).to_upper(), int(rq.cost)])
		var ships := _flow()
		for sid in rq.ships:
			var ic := TextureRect.new()
			ic.texture = Art.icon("ship:%s:blue" % sid)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(34, 34)
			ic.tooltip_text = DB.ships[sid].name
			ships.add_child(ic)
		sheet_rows.add_child(ships)
		var targets: Array = camp.request_targets(here, kind)
		if targets.is_empty():
			sheet_rows.add_child(UI.label("No known %s in reach." % ("enemy bases" if kind == "siege" else "enemy fleets"), 12, UI.MUTED))
		for tid in targets:
			var tn: Dictionary = camp.nodes[tid]
			var k2: String = kind
			var t2: int = tid
			var go := func():
				if sim.salvage < int(Campaign.REQUESTS[k2].cost):
					show_toast("Not enough salvage (%d)" % int(Campaign.REQUESTS[k2].cost))
					Audio.ui("error")
					return
				sim.salvage -= int(Campaign.REQUESTS[k2].cost)
				camp.salvage = sim.salvage
				camp.request_fleet(here, k2, t2)
				banner("%s LAUNCHED: %s" % [str(Campaign.REQUESTS[k2].name).to_upper(), str(camp.nodes[t2].name).to_upper()], Color("#5be08a"))
				Audio.ui("build")
				open_sheet("station")
			var b := UI.button("%s %s · %d jump%s" % ["Besiege" if kind == "siege" else "Attack", tn.name, camp._path(here, tid).size(), "" if camp._path(here, tid).size() == 1 else "s"], go, 40)
			b.disabled = cd > 0 or sim.salvage < int(rq.cost)
			sheet_rows.add_child(b)

func _build_reserves() -> void:
	CampaignBridge.write_back(camp, sim)
	sheet_note.text = "Buy one reserve squadron with credits. It arrives independently at the marker you choose on the starmap."
	if not camp.has_shipyard(camp.player.node):
			sheet_rows.add_child(UI.label("Reserve squadrons are available only at an allied shipyard in this sector.", 12, UI.MUTED))
			return
	if not camp.reserve_squad.is_empty():
			_head("RESERVE READY · " + str(camp.reserve_squad.name).to_upper())
			var staged: Array = []
			for ship in camp.reserve_squad.ships:
				staged.append(DB.ships[str(ship)].name)
			sheet_rows.add_child(UI.label("%s · %d credits remaining" % [", ".join(staged), camp.credits], 12, UI.FG))
			sheet_rows.add_child(UI.label("Open the starmap and set the green reserve arrival marker before jumping.", 11, UI.MUTED))
			return
	sheet_note.text += " Current credits: %d." % int(sim.credits)
	for i in Campaign.RESERVE_SQUADRONS.size():
			var spec: Dictionary = Campaign.RESERVE_SQUADRONS[i]
			_head("%s · %d CREDITS" % [str(spec.name).to_upper(), int(spec.cost)])
			var row := UI.hbox(6)
			for ship in spec.ships:
				var icon := TextureRect.new()
				icon.texture = Art.icon("ship:%s:blue" % str(ship))
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.custom_minimum_size = Vector2(38, 38)
				icon.tooltip_text = DB.ships[str(ship)].name
				row.add_child(icon)
			sheet_rows.add_child(row)
			var index := i
			var buy := UI.button("Purchase reserve squadron", func():
				CampaignBridge.write_back(camp, sim)
				var message: String = camp.buy_reserve_squad(index)
				if message != "":
					show_toast(message)
					Audio.ui("error")
					return
				sim.credits = float(camp.credits)
				Audio.ui("build")
				open_sheet("station"), 42)
			buy.disabled = sim.credits < int(spec.cost)
			sheet_rows.add_child(buy)

## Warp-in support for the sector you're in: a free distress call, or paid squads that drop in right now.
func _build_warpin() -> void:
	sheet_title.text = "Warp-in support"
	sheet_note.text = "Call ships into this sector. Paid squads drop in now and stay as an allied fleet (salvage %d)." % sim.salvage
	var dis := UI.button("Distress call · free, once per turn", func():
		close_sheet()
		distress_pressed.emit(), 40)
	dis.disabled = camp.distress_turn == camp.turn
	sheet_rows.add_child(dis)
	var cd: float = maxf(0.0, support_ready_t - sim.t)
	if cd > 0.0:
		sheet_rows.add_child(UI.label("Next squad can jump in %d s." % int(ceilf(cd)), 12, UI.MUTED))
	for i in Campaign.SUPPORT.size():
		var sp: Dictionary = Campaign.SUPPORT[i]
		_head("%s · %d SALVAGE" % [str(sp.name).to_upper(), int(sp.cost)])
		var row := _flow()
		for sid in sp.ships:
			var ic := TextureRect.new()
			ic.texture = Art.icon("ship:%s:blue" % sid)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(34, 34)
			ic.tooltip_text = DB.ships[sid].name
			row.add_child(ic)
		sheet_rows.add_child(row)
		var ii := i
		var b := UI.button("Warp in " + str(sp.name), func():
			var c: int = int(Campaign.SUPPORT[ii].cost)
			if sim.salvage < c:
				show_toast("Not enough salvage (%d)" % c)
				Audio.ui("error")
				return
			sim.salvage -= c
			camp.salvage = sim.salvage
			var f: Dictionary = camp.request_support(ii)
			sim.warp_group("blue", f.ships, "", f.id)
			support_ready_t = sim.t + 45.0
			comms_box.say("ally_warp", "blue", f.ships[0].id)
			close_sheet(), 40)
		b.disabled = cd > 0.0 or sim.salvage < int(sp.cost)
		sheet_rows.add_child(b)

## Defenses you order from a station (minerals): placed automatically around the station.
func _build_defenses() -> void:
	sheet_note.text = "Order defenses for this sector, paid in minerals (%d). Engineers place them around the station." % int(sim.credits)
	var anchor := Vector2.INF
	for st in sim.stations:
		if st.alive and st.team == "blue" and st.sid == "citadel":
			anchor = st.pos
	if anchor == Vector2.INF and sim.flag.blue.alive:
		anchor = sim.flag.blue.pos
	for sid in ["defense", "artillery", "torpedo", "plasmabat", "silo", "raytower"]:
		var d: Dictionary = DB.stations[sid]
		var cost: int = int(DB.COST.get(sid, 200))
		var ssid: String = sid
		var order := func():
			if sim.credits < cost:
				show_toast("Not enough minerals (%d)" % cost)
				Audio.ui("error")
				return
			if anchor == Vector2.INF:
				return
			var n_here: int = sim.stations.filter(func(x): return x.alive and x.team == "blue" and x.sid == ssid).size()
			if n_here >= 4:
				show_toast("This sector already has %d of those" % n_here)
				return
			var p: Vector2 = sim.find_spot("blue", ssid, anchor + Vector2(randf_range(-80, 80), -120.0))
			if sim.can_place("blue", ssid, p) != "":
				show_toast("No room near the station")
				return
			sim.credits -= cost
			camp.credits = int(sim.credits)
			sim.add_station("blue", "d%d" % sim.stations.size(), ssid, "", 0.0, p)
			Audio.ui("build")
			banner("%s UNDER CONSTRUCTION" % str(d.name).to_upper(), UI.BLUE_L)
		var b := UI.button("Build\n%d" % cost, order, 48)
		b.custom_minimum_size.x = 96
		b.add_theme_font_size_override("font_size", 12)
		b.disabled = sim.credits < cost
		_row("st:%s:blue" % sid, str(d.name), str(d.get("desc", "")), [b])

func _build_shop() -> void:
	sheet_note.text = "Special modules for your ship, paid in salvage (%d). Bought modules go to your cargo hold: fit them from Refit." % sim.salvage
	if camp.shop_here():
		var shop_list := UI.vbox(8)
		for id in Engineering.MODULES.keys():
			var m: Dictionary = Engineering.MODULES[id]
			var price: int = m.price
			var mid: String = id
			var module_name: String = str(m.name)
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UI.box(Color(0.045, 0.065, 0.095, 0.96), UI.LINE, 8))
			var row := UI.hbox(10)
			var icon := _tur_icon(_mod_tur(mid), 7.0)
			icon.custom_minimum_size = Vector2(48, 48)
			row.add_child(icon)
			var details := UI.vbox(2)
			details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			details.add_child(UI.label(module_name, 14, UI.FG, UI.display))
			var category: String = "WEAPON" if m.kind == "w" else "UTILITY"
			var tier_note: String = " · MK %d+" % int(m.get("tier", 1)) if int(m.get("tier", 1)) > 1 else ""
			var effect := UI.label("%s%s · %s" % [category, tier_note, Engineering.preview(mid)], 11, UI.MUTED)
			effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			effect.max_lines_visible = 2
			details.add_child(effect)
			var description := UI.label(str(m.desc), 11, UI.MUTED)
			description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			description.max_lines_visible = 2
			details.add_child(description)
			row.add_child(details)
			var do_buy := func():
				if sim.salvage < price:
					_eng_changed("Not enough salvage")
					return
				if camp.eng.cargo.size() >= Engineering.cargo_cap(camp.eng):
					_eng_changed("Cargo hold full")
					return
				sim.salvage -= price
				camp.salvage = sim.salvage
				camp.eng.cargo.append(mid)
				Audio.ui("build")
				show_toast("%s in your hold. Open Refit to fit it." % module_name)
				open_sheet("station")
			var buy := UI.accent_button("BUY\n%d" % price, do_buy, 56)
			buy.custom_minimum_size.x = 84
			buy.add_theme_font_size_override("font_size", 13)
			buy.modulate.a = 0.55 if sim.salvage < price else 1.0
			buy.tooltip_text = "%s · %d salvage" % [module_name, price]
			row.add_child(buy)
			card.add_child(row)
			shop_list.add_child(card)
		sheet_rows.add_child(shop_list)
	else:
		sheet_rows.add_child(UI.label("No allied station sells modules in this sector.", 12, UI.MUTED))

func vs_w() -> float:
	return get_viewport_rect().size.x

func _warp_text(o: Dictionary) -> String:
	var role: String = DB.ships[o.id].get("role", "")
	return role if role != "" else str(o.txt)

func _row_button(text: String, cb: Callable) -> Button:
	var b = UI.button(text, cb, 48)
	b.add_theme_font_size_override("font_size", 12)
	b.custom_minimum_size.x = 96
	return b

func _row(icon_key: String, title: String, sub: String, btns: Array, state_key := "") -> void:
	var row = UI.hbox(10)
	var ic = TextureRect.new()
	ic.texture = Art.icon(icon_key)
	ic.custom_minimum_size = Vector2(52, 52)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var v = UI.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t = UI.label(title, 15, UI.FG, UI.display)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	if sub != "":
		var s = UI.label(sub, 12, UI.MUTED)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(s)
	var flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for b in btns:
		flow.add_child(b)
	v.add_child(flow)
	if state_key != "":
		var st = UI.label("", 11, UI.ACCENT, UI.mono)
		st.name = state_key.replace(":", "_")
		v.add_child(st)
	row.add_child(v)
	sheet_rows.add_child(row)
	sheet_rows.add_child(HSeparator.new())

func _refresh_sheet() -> void:
	if not sheet.visible or sim == null:
		return
	for row in sheet_rows.get_children():
		for b in row.find_children("*", "Button", true, false):
			if b.has_meta("station"):
				var id: String = b.get_meta("station")
				var lim = false
				if Sim.LIMIT.has(id):
					lim = sim.stations.filter(func(s): return s.team == "blue" and s.sid == id).size() >= Sim.LIMIT[id]
				b.disabled = lim or sim.credits < b.get_meta("cost")
			elif b.has_meta("research"):
				var id: String = b.get_meta("research")
				b.disabled = not sim.can_research("blue", id) or sim.credits < DB.upg[id].cost
				b.modulate.a = 0.4 if b.disabled else 1.0
			elif b.has_meta("warp"):
				var o = DB.warp_of(b.get_meta("warp"))
				b.disabled = sim.warp_state("blue", o) != "" or sim.credits < o.cost
		for l in row.find_children("rstate_*", "Label", true, false):
			var id: String = l.name.substr(7)
			var u: Dictionary = DB.upg[id]
			var r = null
			for x in sim.research:
				if x.team == "blue" and x.id == id:
					r = x
			var txt = "%d" % u.cost
			if sim.ups.blue.has(id): txt = "done"
			elif r != null: txt = "%d%%" % int(r.t / r.dur * 100)
			elif sim.labs("blue") == 0: txt = "no lab"
			elif sim.researching("blue").size() >= sim.labs("blue"): txt = "busy"
			l.text = txt
		for l in row.find_children("wstate_*", "Label", true, false):
			var o = DB.warp_of(l.name.substr(7))
			var st = sim.warp_state("blue", o)
			var short := "%d" % o.cost
			if st.begins_with("Build"): short = "no relay"
			elif st.begins_with("Recharging"): short = st.substr(11)
			elif st == "Fleet full": short = "full"
			l.text = short

# ------------------------------------------------------------------ placement
func begin_place(id: String, ship: String, cost: int) -> void:
	close_sheet()
	var c = world.cam.position
	var f: Ent.Flag = sim.flag.blue
	var start = c if sim.in_field("blue", c, 40) else (f.pos + Vector2(0, -150) if f.alive else Vector2(DB.CX, DB.by(1450.0)))
	var p = sim.find_spot("blue", id, start)
	sim.place = {"id": id, "ship": ship, "cost": cost, "pos": p, "msg": sim.can_place("blue", id, p)}
	world.focus(p)
	Audio.ui("tap")

func cancel_place() -> void:
	sim.place = {}

func confirm_place() -> void:
	if sim.place.is_empty():
		return
	var P: Dictionary = sim.place
	var msg = sim.try_build(P.id, P.ship, P.cost, P.pos)
	if msg != "":
		show_toast("Can't build here: " + msg.trim_prefix("No space: ") if msg != "Not enough credits" else msg)
		Audio.ui("error")
		return
	sim.place = {}
	Audio.ui("build")

func _short(list: Dictionary) -> String:
	var parts: Array = []
	for id in list.keys():
		parts.append(("%d× " % list[id] if list[id] > 1 else "") + DB.ships[id].name)
	return ", ".join(parts) if not parts.is_empty() else "nothing"

func _update_plan() -> void:
	var on: bool = Settings.plan_beat and sim.planning() and sim.over == ""
	plan_card.visible = on
	if not on:
		return
	plan_title.text = "Round %d launches in %d s" % [sim.wave + 1, ceili(sim.wave_t)]
	var foe: Dictionary = sim.next_wave("red")
	var mine: Dictionary = sim.next_wave("blue")
	var lines: Array = ["Enemy launches:  " + _short(foe)]
	var n := 0
	for id in foe.keys():
		if n >= 3:
			break
		lines.append("   %s (%s)" % [DB.ships[id].name, DB.class_name_of(id)])
		n += 1
	lines.append("You launch:  " + _short(mine))
	lines.append("Retool a dock, research or switch stance now.")
	plan_body.text = "\n".join(lines)

func use_overdrive() -> void:
	if sim != null and sim.overdrive():
		Audio.ui("build")
	else:
		Audio.ui("error")

func _update_hover() -> void:
	world.hover = {}
	if not desktop or sim == null or not sim.place.is_empty() or sim.over != "":
		return
	var mp := get_viewport().get_mouse_position()
	if get_viewport().gui_get_hovered_control() != null and get_viewport().gui_get_hovered_control() != self:
		return
	var it := interact_at(world.screen_to_world(mp))
	if not it.is_empty():
		world.hover = {"pos": it.ent.pos, "r": it.r, "col": it.col, "txt": it.txt}

## World tap: place (PC click), open research at a lab, or retool a dock.
func on_tap(p: Vector2) -> void:
	if sim == null or sim.over != "":
		return
	if not sim.place.is_empty():
		sim.place.pos = p
		sim.place.msg = sim.can_place("blue", sim.place.id, p)
		if desktop:
			confirm_place()
		return
	var it := interact_at(p)
	if sheet.visible and (it.is_empty() or not ["station", "eng", "colony", "recruit"].has(it.act)):
		close_sheet()
		Audio.ui("tap")
		return
	if not it.is_empty():
		if it.act == "attack":
			close_sheet()
			sim.order_attack(it.ent)
		elif it.act == "bribe":
			_bribe_card(it.ent)
		elif it.act == "derelict":
			_derelict_card(it.ent)
		elif it.act == "colony":
			_colony_card()
		elif it.act == "talk":
			_hail(it.ent)
		elif it.act == "deploy":
			var why: String = sim.can_deploy()
			if why != "":
				show_toast(why)
				Audio.ui("error")
			else:
				sim.deploy_mcv(it.ent)
				CampaignBridge.live_update(camp, sim)
		elif it.act == "fleet":
			open_sheet("fleet")
		elif it.act == "retool":
			retool_dock = it.ent
			open_sheet("recruit" if camp != null else "retool")
		else:
			open_sheet(it.act)
		Audio.ui("tap")
		return
	close_sheet()
	sim.order_move(p)

## What clicking at world point p does (Battlevoid style: interact by clicking things, not buttons).
## {act, ent, pos, r, txt, col} or {} for "move here".
func interact_at(p: Vector2) -> Dictionary:
	var cp = sim.captain
	if camp != null and cp != null and cp.alive and cp.pos.distance_to(p) < cp.rad + 8.0:
		return {"act": "eng", "ent": cp, "pos": cp.pos, "r": cp.rad + 14.0, "txt": "Refit", "col": UI.HEAL}
	for s in sim.stations:
		if s.team != "blue" or s.build < 1 or not s.alive:
			continue
		var r: float = sim.footprint(s.sid)
		if s.pos.distance_to(p) > r:
			continue
		if s.sid == "citadel" and camp != null:
			return {"act": "station", "ent": s, "pos": s.pos, "r": r + 6.0, "txt": "Station", "col": UI.SHIELD}
		if s.sid == "lab" and camp == null:
			return {"act": "research", "ent": s, "pos": s.pos, "r": r + 6.0, "txt": "Research", "col": UI.SHIELD}
		if ["lightdock", "heavydock", "capyard"].has(s.sid):
			if camp != null:
				continue   # in the campaign only stations are interactive
			return {"act": "retool", "ent": s, "pos": s.pos, "r": r + 6.0, "txt": "Retool", "col": Color("#ffc861")}
		if camp != null:
			continue
	var fb: Ent.Flag = sim.flag.blue
	if camp != null and fb.alive and fb.pos.distance_to(p) < 60.0:
		return {"act": "station", "ent": fb, "pos": fb.pos, "r": 70.0, "txt": "Station", "col": UI.SHIELD}
	if camp != null:
		for u in sim.units:
			if u.alive and u.team == "blue" and u.fleet_tag >= 0 and u.pos.distance_to(p) < maxf(16.0, u.rad + 6.0):
				return {"act": "talk", "ent": u, "pos": u.pos, "r": u.rad + 10.0, "txt": "Hail", "col": Color("#5be08a")}
		for st in sim.stations:
			if st.alive and st.team == "civ" and st.pos.distance_to(p) < sim.footprint(st.sid):
				return {"act": "colony", "ent": st, "pos": st.pos, "r": sim.footprint(st.sid) + 6.0, "txt": "Colony", "col": DB.TEAMS.civ.t}
		for u in sim.units:
			if u.alive and u.wing and u.ship == "concordia" and u.pos.distance_to(p) < u.rad + 8.0:
				return {"act": "deploy", "ent": u, "pos": u.pos, "r": u.rad + 12.0, "txt": "Deploy", "col": Color("#1fd4c8")}
	if camp != null and cp != null and cp.alive and not sim.pirates_hired:
		for u in sim.units:
			if u.alive and u.team == "pirate" and u.pos.distance_to(p) < maxf(16.0, u.rad + 6.0):
				return {"act": "bribe", "ent": u, "pos": u.pos, "r": u.rad + 10.0, "txt": "Bribe", "col": DB.TEAMS.pirate.t}
	if camp != null:
		for wreck in sim.wrecks:
			if wreck.get("derelict", false) and not wreck.get("investigated", false) and wreck.pos.distance_to(p) < 48.0:
				return {"act": "derelict", "ent": wreck, "pos": wreck.pos, "r": 52.0, "txt": "Investigate", "col": Color("#d2a66b")}
	var e = sim.enemy_at(p)
	if e != null and cp != null and cp.alive:
		var er: float = (e.rad + 8.0) if e is Ent.Unit else (60.0 if e is Ent.Flag else sim.footprint(e.sid) + 6.0)
		return {"act": "attack", "ent": e, "pos": e.pos, "r": er, "txt": "Attack", "col": UI.RED}
	return {}

# ------------------------------------------------------------------ per-frame
func _process(dt: float) -> void:
	if sim == null:
		return
	if _toast_t > 0:
		_toast_t -= dt
		toast_l.modulate.a = clampf(_toast_t * 3.0, 0, 1)
		if _toast_t <= 0:
			toast_l.visible = false
	var mh: float = clampf(mm_w * DB.W / DB.H, 48.0, minf(200.0, size.y * 0.24))
	minimap.visible = Settings.minimap_on
	map_b.modulate = Color.WHITE if Settings.minimap_on else Color(1, 1, 1, 0.45)
	if absf(minimap.size.y - mh) > 1.0:
		minimap.size = Vector2(mm_w, mh)
	side.position.y = (minimap.position.y + mh + 8.0) if Settings.minimap_on else minimap.position.y
	if sheet.visible:
		# wide content must never push the sheet off the right edge (or under the side buttons)
		var max_x: float = size.x - 44.0 - 26.0 - sheet.size.x
		if sheet.position.x > max_x:
			sheet.position.x = maxf(8.0, max_x)
	if banner_p.visible:
		_banner_t -= dt
		banner_p.modulate.a = clampf(_banner_t / 0.35, 0.0, 1.0)
		if _banner_t <= 0.0:
			banner_p.visible = false
	var placing = not sim.place.is_empty()
	placebar.visible = placing
	bottom.visible = not placing
	build_b.visible = not placing and camp == null
	if placing:
		var msg: String = sim.place.msg
		place_l.text = (("Click to build · right-click to cancel" if desktop else "Ready to build") if msg == "" else msg)
		place_l.add_theme_color_override("font_color", UI.HEAL if msg == "" else UI.RED)
	_tick -= dt
	if _tick > 0:
		return
	_tick = 0.1
	credits_l.text = UI.fmt(sim.credits)
	income_l.text = "+%d/s" % int(sim.income)
	fleet_l.text = "%d/%d" % [sim.fleet_count("blue"), sim.cap_of("blue")]
	relay_l.text = "%d/%d" % [sim.relays_held("blue"), sim.relays.size()]
	relay_l.get_parent().get_parent().visible = camp == null
	tech_chip.visible = camp != null
	tech_l.text = str(sim.tech)
	salv_l.text = str(sim.salvage)
	salv_chip.visible = camp != null
	income_l.visible = camp == null
	var cp: Ent.Unit = sim.captain
	if cp != null and cp.alive:
		ship_l.text = "%d%%" % roundi(cp.hp / cp.maxhp * 100.0)
		ship_l.add_theme_color_override("font_color", UI.FG if cp.hp > cp.maxhp * 0.35 else UI.RED)
	else:
		ship_l.text = "warping in" if sim.campaign and sim.over == "" else "destroyed"
		ship_l.add_theme_color_override("font_color", UI.RED)
	od_b.disabled = sim.od_cd > 0.0 or cp == null or not cp.alive
	_cap(od_b, ("%ds" % ceili(sim.od_cd)) if sim.od_cd > 0.0 else ("Q" if desktop else ""))
	_cap(front_b, "F" if desktop else "")
	_cap(starmap_b, "Tab" if desktop else "")
	starmap_b.visible = camp != null
	distress_b.visible = camp != null
	fleet_b.visible = camp != null
	eng_b.visible = camp != null
	_cap(fleet_b, "%d/%d" % [sim.units.filter(func(x): return x.alive and x.wing).size(), Sim.WING_MAX])
	front_b.visible = camp == null
	warp_b.visible = camp == null
	research_b.visible = camp == null
	for k in stance_b:
		stance_b[k].visible = camp == null
	_update_hover()
	_cap(eng_b, "K" if desktop else "")
	if camp != null:
		_cap(distress_b, "E" if desktop else "")
	tier_l.text = ""
	tier_l.visible = false
	lab_l.get_parent().get_parent().get_parent().visible = camp == null
	var mine = sim.researching("blue")
	if mine.size() > 0:
		var r: Dictionary = mine[0]
		lab_l.text = "%s %d%%" % [DB.upg[r.id].name.split(" ")[0], int(r.t / r.dur * 100)]
		lab_bar.value = r.t / r.dur
	else:
		lab_l.text = "Lab idle" if sim.labs("blue") > 0 else "No lab"
		lab_bar.value = 0
	var line = sim.intel_line()
	intel_l.text = line
	intel_l.add_theme_color_override("font_color", UI.ACCENT if sim.t - sim.intel_note.t < 8 else UI.MUTED)
	var ready_w = 0
	for o in DB.WARP:
		if sim.warp_state("blue", o) == "" and sim.credits >= o.cost:
			ready_w += 1
	var hints: bool = desktop
	_cap(warp_b, ("%d ready" % ready_w) if ready_w > 0 else ("G" if hints else ""))
	_cap(research_b, ("%d/%d" % [mine.size(), sim.labs("blue")]) if mine.size() > 0 else ("R" if hints else ""))
	_cap(build_b, "B" if hints else "")
	build_b.visible = camp == null and sim.place.is_empty()
	_refresh_sheet()
