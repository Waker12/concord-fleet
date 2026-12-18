class_name Hud
extends Control
## The battle HUD, landscape on every platform: stance and actions along the bottom, sheets open
## as a right-hand panel. Hotkey hints show
## on PC only.

signal pause_pressed
signal speed_pressed
signal menu_pressed

var sim: Sim
var comms_box: Comms
var front_b: Button
var banner_p: PanelContainer
var banner_l: Label
var _banner_t := 0.0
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
var side: VBoxContainer
var sound_b: Button
var speed_b: Button
var bottom: HBoxContainer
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
	sim.toast.connect(show_toast)
	close_sheet()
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
	# big status banner (Battlevoid style): HOSTILE FLEET PRESENT!
	banner_p = PanelContainer.new()
	banner_l = UI.label("", 20, Color.WHITE, UI.display_bold)
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_p.add_child(banner_l)
	banner_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_p.visible = false
	add_child(banner_p)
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
	sound_b = UI.button("♪", _toggle_sound, 36)
	sound_b.custom_minimum_size.x = 44
	sound_b.tooltip_text = "Sound on / off (M)"
	side.add_child(sound_b)
	# bottom bar
	bottom = UI.hbox(6)
	add_child(bottom)
	# Stance controls remain available through keyboard/game logic; tactical icons are intentionally hidden.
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
	research_b = _icon_btn("research", UI.SHIELD, "Research (R)", func(): open_sheet("research"))
	bottom.add_child(research_b)
	build_b = _icon_btn("build", UI.BLUE_L, "Build a station (B)", func(): open_sheet("build"))
	# Build remains available through its command path; hide the redundant corner icon.
	build_b.visible = false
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
	side.position = Vector2(vs.x - 44 - m, 60)
	bottom.position = Vector2(m, vs.y - 44 - m)
	bottom.size = Vector2(vs.x - m * 2, 44)
	var comms_h: float = 112.0 if Settings.is_desktop() else 94.0
	var comms_w := minf(680.0 if Settings.is_desktop() else 560.0, maxf(220.0, vs.x - m * 2.0))
	comms_box.position = Vector2((vs.x - comms_w) * 0.5, vs.y - 44.0 - m - 8.0 - comms_h)
	comms_box.custom_minimum_size = Vector2(comms_w, comms_h)
	comms_box.size = Vector2(comms_w, comms_h)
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
	toast_l.position = Vector2(vs.x * 0.15, vs.y * 0.42)
	toast_l.size = Vector2(vs.x * 0.7, 0)
	var w = minf(440.0, maxf(vs.x * 0.42, 400.0))
	var sy: float = 132.0 if vs.y >= 640.0 else 62.0
	sheet.position = Vector2(vs.x - w - m, sy)
	sheet.size = Vector2(w - 54, vs.y - sy - 64)

func _set_stance(s: String) -> void:
	if sim == null:
		return
	sim.stance = s
	Audio.ui("tap")

func set_stance(s: String) -> void:
	_set_stance(s)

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
	var displayed_range: String = "420" if sid == "anvil" else str(d.get("rng", u.get("rng", "")))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	for st in [["HULL", str(int(u.get("hp", d.get("hu", 0)))), UI.HEAL], ["SHIELDS", str(int(u.get("sh", d.get("sh", 0)))), UI.SHIELD],
			["ARMOR", str(int(d.get("ar", 0))), UI.MUTED], ["SPEED", str(d.get("spd", "")), UI.FG], ["RANGE", displayed_range, UI.ACCENT]]:
		var c := UI.vbox(0)
		c.add_child(UI.label(st[0], 10, UI.MUTED, UI.mono))
		c.add_child(UI.label(st[1], 14, st[2], UI.mono))
		grid.add_child(c)
	v.add_child(grid)
	if Sim.SIEGE_SLOT_PROFILES.has(sid):
		v.add_child(UI.label("DEDICATED SIEGE CANNON  ·  %.1f× STRUCTURE DAMAGE" % float(u.get("siege", 1.0)), 11, UI.ORE, UI.mono))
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
var inspect_ent = null             # long-press details target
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
	sheet_title.text = e.vessel_name if e is Ent.Unit and e.vessel_name != "" else side_name
	sheet_note.text = (side_name + " · " + DB.ships[e.ship].name) if e is Ent.Unit and e.vessel_name != "" else ""
	if e is Ent.Unit:
		var commander: String = ("  ·  Commander " + e.ace) if e.ace != "" else ""
		var tag: String = "Hull %d%% · Shields %d%%%s%s" % [roundi(100.0 * e.hp / maxf(1.0, e.maxhp)), roundi(100.0 * e.sh / maxf(1.0, e.maxsh)) if e.maxsh > 0 else 0,
			commander, ("  ·  NAMED VESSEL" if e.vessel_name != "" else "")]
		_ship_card(e.ship, "Close", close_sheet, true, tag)
	else:
		var d: Dictionary = DB.stations.get(e.sid, {})
		_row("st:%s:%s" % [e.sid, "blue" if e.team == "blue" else ("red" if e.team == "red" else e.team)], str(d.get("name", e.sid)),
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
	if sheet.visible:
		close_sheet()
		Audio.ui("tap")
		return
	if not it.is_empty():
		if it.act == "attack":
			close_sheet()
			sim.order_attack(it.ent)
		elif it.act == "retool":
			retool_dock = it.ent
			open_sheet("retool")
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
	for s in sim.stations:
		if s.team != "blue" or s.build < 1 or not s.alive:
			continue
		var r: float = sim.footprint(s.sid)
		if s.pos.distance_to(p) > r:
			continue
		if s.sid == "lab":
			return {"act": "research", "ent": s, "pos": s.pos, "r": r + 6.0, "txt": "Research", "col": UI.SHIELD}
		if ["lightdock", "heavydock", "capyard"].has(s.sid):
			return {"act": "retool", "ent": s, "pos": s.pos, "r": r + 6.0, "txt": "Retool", "col": Color("#ffc861")}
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
	build_b.visible = false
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
	var cp: Ent.Unit = sim.captain
	if cp != null and cp.alive:
		ship_l.text = "%d%%" % roundi(cp.hp / cp.maxhp * 100.0)
		ship_l.add_theme_color_override("font_color", UI.FG if cp.hp > cp.maxhp * 0.35 else UI.RED)
	else:
		ship_l.text = "destroyed"
		ship_l.add_theme_color_override("font_color", UI.RED)
	od_b.disabled = sim.od_cd > 0.0 or cp == null or not cp.alive
	_cap(od_b, ("%ds" % ceili(sim.od_cd)) if sim.od_cd > 0.0 else ("Q" if desktop else ""))
	_cap(front_b, "F" if desktop else "")
	_update_hover()
	tier_l.text = ""
	tier_l.visible = false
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
	build_b.visible = false
	_refresh_sheet()
