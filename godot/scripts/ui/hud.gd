class_name Hud
extends Control
## The battle HUD, landscape on every platform: stance and actions along the bottom, sheets open
## as a right-hand panel, the minimap runs horizontally like the rotated lane. Hotkey hints show
## on PC only.

signal pause_pressed
signal starmap_pressed
signal cancel_jump
signal distress_pressed

var sim: Sim
var camp: Campaign = null
var starmap_b: Button
var recruit_b: Button
var distress_b: Button
var eng_b: Button
var tech_chip: PanelContainer
var tech_l: Label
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
var wave_l: Label
var timer_l: Label
var wave_bar: ProgressBar
var tier_l: Label
var lab_l: Label
var lab_bar: ProgressBar
var intel_l: Label
var minimap: Minimap
var side: VBoxContainer
var sound_b: Button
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

func _build() -> void:
	# top bar
	top = UI.hbox(6)
	add_child(top)
	var c1 = _chip()
	var h1 = UI.hbox(6)
	var dot = ColorRect.new()
	dot.color = UI.ORE
	dot.custom_minimum_size = Vector2(9, 9)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h1.add_child(dot)
	credits_l = UI.label("1,240", 17, UI.FG, UI.mono)
	h1.add_child(credits_l)
	income_l = UI.label("+8/s", 11, UI.MUTED, UI.mono)
	income_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h1.add_child(income_l)
	c1.add_child(h1)
	top.add_child(c1)
	tech_chip = _chip()
	var ht = UI.hbox(6)
	var tdot = ColorRect.new()
	tdot.color = Color("#6dff9e")
	tdot.custom_minimum_size = Vector2(9, 9)
	tdot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ht.add_child(tdot)
	tech_l = UI.label("0", 17, UI.FG, UI.mono)
	ht.add_child(tech_l)
	ht.add_child(UI.label("tech", 11, UI.MUTED))
	tech_chip.add_child(ht)
	tech_chip.tooltip_text = "Tech points from salvage crates (for Engineering upgrades)"
	top.add_child(tech_chip)
	var c2 = _chip()
	var h2 = UI.hbox(6)
	h2.add_child(UI.label("Fleet", 11, UI.MUTED))
	fleet_l = UI.label("0/8", 15, UI.FG, UI.mono)
	h2.add_child(fleet_l)
	c2.add_child(h2)
	c2.tooltip_text = "Ships in your fleet / fleet cap"
	top.add_child(c2)
	var c5 = _chip()
	var h5 = UI.hbox(6)
	h5.add_child(UI.label("Your ship", 11, UI.MUTED))
	ship_l = UI.label("100%", 15, UI.FG, UI.mono)
	h5.add_child(ship_l)
	c5.add_child(h5)
	c5.tooltip_text = "Your ship's hull. Click / tap empty space to move it; it fires on its own."
	top.add_child(c5)
	var c4 = _chip()
	var h4 = UI.hbox(6)
	h4.add_child(UI.label("Relays", 11, UI.MUTED))
	relay_l = UI.label("0/3", 15, UI.FG, UI.mono)
	h4.add_child(relay_l)
	c4.add_child(h4)
	c4.tooltip_text = "Derelict Relays you hold: each gives +1 fleet cap and +3 credits/s"
	top.add_child(c4)
	var sp = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	var wv = UI.vbox(0)
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wave_l = UI.label("Wave 1", 16, UI.FG, UI.display)
	wave_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_l = UI.label("0:06", 12, UI.ACCENT, UI.mono)
	timer_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_bar = _bar(UI.ACCENT)
	wave_bar.custom_minimum_size.x = 80
	wv.add_child(wave_l)
	wv.add_child(timer_l)
	wv.add_child(wave_bar)
	top.add_child(wv)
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
	for spec in [["+", func(): world.zoom_step(1.3), "Zoom in (+ / wheel)"], ["−", func(): world.zoom_step(1 / 1.3), "Zoom out (− / wheel)"], ["II", func(): pause_pressed.emit(), "Pause (Esc / P)"]]:
		var b = UI.button(spec[0], spec[1], 36)
		b.custom_minimum_size.x = 44
		b.tooltip_text = spec[2]
		b.add_theme_font_size_override("font_size", 18)
		side.add_child(b)
	sound_b = UI.button("♪", _toggle_sound, 36)
	sound_b.custom_minimum_size.x = 44
	sound_b.tooltip_text = "Sound on / off (M)"
	side.add_child(sound_b)
	# bottom bar
	bottom = UI.hbox(6)
	add_child(bottom)
	var stance_box = UI.hbox(0)
	for s in ["push", "hold", "retreat"]:
		var b = UI.button(s.capitalize(), _set_stance.bind(s), 44)
		b.toggle_mode = true
		b.custom_minimum_size.x = 58
		b.add_theme_stylebox_override("normal", UI.box(UI.PANEL, UI.LINE, 0))
		b.add_theme_stylebox_override("pressed", UI.box(UI.BLUE, UI.BLUE, 0))
		b.add_theme_stylebox_override("hover_pressed", UI.box(UI.BLUE, UI.BLUE, 0))
		b.add_theme_color_override("font_color", UI.MUTED)
		b.add_theme_color_override("font_pressed_color", Color("#04121f"))
		b.add_theme_color_override("font_hover_pressed_color", Color("#04121f"))
		stance_b[s] = b
		stance_box.add_child(b)
	bottom.add_child(stance_box)
	var sp3 = Control.new()
	sp3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(sp3)
	var front_b = UI.button("Front", func(): world.focus_front(); Audio.ui("tap"), 44)
	front_b.tooltip_text = "Jump the camera to the fighting (F)"
	front_b.add_theme_color_override("font_color", UI.ACCENT)
	bottom.add_child(front_b)
	od_b = UI.button("Overdrive", func(): use_overdrive(), 44)
	od_b.tooltip_text = "Your ship fires 70% faster and surges its shields for 6 s (Q)"
	od_b.add_theme_color_override("font_color", Color("#ffc861"))
	bottom.add_child(od_b)
	warp_b = UI.button("Warp", func(): open_sheet("warp"), 44)
	warp_b.tooltip_text = "Warp in reinforcements (G)"
	warp_b.add_theme_color_override("font_color", Color("#8fb8ff"))
	bottom.add_child(warp_b)
	eng_b = UI.button("Refit", func(): toggle_sheet("eng"), 44)
	eng_b.tooltip_text = "Engineering: hull tier, hardpoints, cargo, shop (K)"
	eng_b.add_theme_color_override("font_color", UI.HEAL)
	bottom.add_child(eng_b)
	distress_b = UI.button("Distress", func(): distress_pressed.emit(), 44)
	distress_b.tooltip_text = "Call allied fleets from neighbouring sectors (E). Nearby enemies may hear it too. Once per turn."
	distress_b.add_theme_color_override("font_color", Color("#ff8a5c"))
	bottom.add_child(distress_b)
	recruit_b = UI.button("Recruit", func(): open_sheet("recruit"), 44)
	recruit_b.tooltip_text = "Recruit wingmen at this node's allied shipyards (built over turns)"
	recruit_b.add_theme_color_override("font_color", Color("#ffc861"))
	bottom.add_child(recruit_b)
	starmap_b = UI.button("Starmap Tab", func(): starmap_pressed.emit(), 44)
	starmap_b.tooltip_text = "Open the starmap (pauses the battle). Warp or wait = 1 turn."
	starmap_b.add_theme_color_override("font_color", Color("#1fd4c8"))
	bottom.add_child(starmap_b)
	research_b = UI.button("Research", func(): open_sheet("research"), 44)
	research_b.tooltip_text = "Research upgrades (R)"
	research_b.add_theme_color_override("font_color", UI.SHIELD)
	bottom.add_child(research_b)
	build_b = UI.button("+ Build", func(): open_sheet("build"), 40)
	build_b.tooltip_text = "Build a station (B)"
	build_b.add_theme_color_override("font_color", UI.BLUE_L)
	build_b.add_theme_stylebox_override("normal", UI.box(UI.PANEL, Color(UI.BLUE, 0.45), 10))
	add_child(build_b)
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
	head.add_child(UI.button("Close", close_sheet, 36))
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
	var m = 10.0
	top.position = Vector2(m, m)
	top.size = Vector2(vs.x - m * 2, 0)
	intel_l.position = Vector2(m, 62)
	intel_l.size = Vector2(vs.x * 0.5, 18)
	minimap.position = Vector2(vs.x - 300 - m, 60)
	minimap.size = Vector2(300, 64)
	minimap.landscape = true
	side.position = Vector2(vs.x - 44 - m, 132)
	bottom.position = Vector2(m, vs.y - 44 - m)
	bottom.size = Vector2(vs.x - m * 2, 44)
	build_b.position = Vector2(m, vs.y - 44 - m - 50)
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
	var w = minf(440.0, vs.x * 0.42)
	sheet.position = Vector2(vs.x - w - m, 132)
	sheet.size = Vector2(w - 54, vs.y - 132 - 64)
	for s in stance_b:
		var label: String = s.capitalize()
		if desktop:
			label += " " + {"push": "1", "hold": "2", "retreat": "3"}[s]
		stance_b[s].text = label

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

func _toggle_sound() -> void:
	Audio.enabled = not Audio.enabled
	if not Audio.enabled:
		Audio.stop_all()
	sound_b.modulate = Color.WHITE if Audio.enabled else Color(1, 1, 1, 0.4)

func banner(text: String, col: Color, dur := 2.8) -> void:
	banner_l.text = text
	banner_p.add_theme_stylebox_override("panel", UI.box(Color(col, 0.85), col.lightened(0.2), 4))
	banner_p.visible = true
	_banner_t = dur

## Jump drive countdown (t < 0 hides it). Click to cancel.
func set_jump(t: float, dest: String) -> void:
	jump_b.visible = t >= 0.0
	if t >= 0.0:
		jump_b.text = "Jump to %s in %.1f s · cancel" % [dest, maxf(0.0, t)]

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
			sheet_title.text = "Build station"
			sheet_note.text = "Place it anywhere inside your field of control. Outposts are built by a Constructor ship and grow your field."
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
				var btns: Array = []
				for o in opts:
					var cost: int = DB.COST.get(o[2] if o[2] != "" else o[1], 0)
					var b = _row_button("%s\n%d" % [o[0], cost], begin_place.bind(o[1], o[2], cost))
					b.set_meta("cost", cost)
					b.set_meta("station", o[1])
					btns.append(b)
				var sub = ""
				if id == "outpost":
					sub = "Built by a Constructor · expands your field of control"
				elif Sim.LIMIT.has(id):
					sub = "Max %d" % Sim.LIMIT[id]
				_row("st:%s:blue" % id, d.name, sub, btns)
		"research":
			sheet_title.text = "Research"
			sheet_note.text = "Each finished project refits every ship of that class on the spot, new parts included."
			for u in DB.upgrades:
				var key = "st:capyard:blue"
				if u.ship != null:
					key = "ship:%s+%s:blue" % [u.ship, u.id]
				elif u.id == "logistics":
					key = "st:miningdock:blue"
				var b = _row_button("Research\n%d · %ds" % [u.cost, u.time], func(): if sim.buy_research(u.id): Audio.ui("build"); _refresh_sheet())
				b.set_meta("research", u.id)
				var title: String = u.name + ("  ·  " + DB.ships[u.ship].name if u.ship != null else "")
				_row(key, title, u.desc, [b], "rstate:" + u.id)
		"warp":
			sheet_title.text = "Warp in reinforcements"
			sheet_note.text = "Needs a Warp Relay. Ships drop out of hyperspace just behind your formation."
			for o in DB.WARP:
				var b = _row_button("Warp in\n%d · %ds" % [o.cost, o.cd], func():
					var p = sim.buy_warp(o.id)
					if p != Vector2.INF:
						close_sheet()
						world.focus(p))
				b.set_meta("warp", o.id)
				var nm: String = DB.ships[o.id].name + (" ×%d" % o.n if o.n > 1 else "")
				_row("ship:%s:blue" % o.id, nm + "  ·  " + DB.ships[o.id].get("cls", ""), _warp_text(o), [b], "wstate:" + o.id)
		"recruit":
			var n: Dictionary = camp.nodes[camp.player.node]
			sheet_title.text = "Recruit at " + n.name
			var q: Array = n.queue.filter(func(x): return x.for == "player")
			sheet_note.text = ("Building for you: %s, %d turn%s left. " % [DB.ships[q[0].ship].name, q[0].left, "" if q[0].left == 1 else "s"] if not q.is_empty() else "") + "Ships join your private fleet when finished. Stronger ships take more turns (each warp or wait is a turn)."
			var builds: Array = camp.dock_builds(n) if n.owner == "ally" else []
			if builds.is_empty():
				sheet_note.text = "No allied shipyard here. Build a Light or Heavy Dock, or recruit at another allied node."
			for sid in builds:
				var cost: int = DB.COST.get(sid, 150)
				var turns: int = Campaign.build_turns(sid)
				var b = _row_button("Recruit\n%d · %dt" % [cost, turns], func():
					camp.credits = int(sim.credits)
					var msg: String = camp.recruit(sid)
					sim.credits = camp.credits
					if msg != "":
						show_toast(msg)
						Audio.ui("error")
					else:
						Audio.ui("build")
						open_sheet("recruit"))
				b.disabled = not q.is_empty() or sim.credits < cost
				_row("ship:%s:blue" % sid, DB.ships[sid].name + "  ·  " + DB.ships[sid].get("cls", ""), DB.ships[sid].get("role", ""), [b])
		"eng":
			_build_eng()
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
				_row("ship:%s:blue" % sim.hull_for("blue", sid).id, DB.ships[sid].name + "  ·  " + DB.ships[sid].get("cls", ""), DB.ships[sid].get("role", ""), [b])
	sheet.visible = true
	_refresh_sheet()

# ------------------------------------------------------------------ engineering (icons first, text in tooltips)
const DT_ICON := {"kinetic": "tur:battery:top:blue", "laser": "tur:laser:top:blue", "photon": "tur:ion:top:blue",
	"flak": "tur:flak:top:blue", "missile": "tur:pod:top:blue", "beam": "tur:prism:top:blue"}
const DT_COL := {"kinetic": Color("#ff7a2e"), "laser": Color("#6ee7ff"), "photon": Color("#ff6a3d"), "flak": Color("#b9c0ca"),
	"missile": Color("#ff9a3c"), "beam": Color("#ff5ad1")}

func _in_combat() -> bool:
	if sim.units.any(func(u): return u.alive and u.team == "red"):
		return true
	return sim.captain != null and sim.captain.alive and sim.t - sim.captain.last_hit < 6.0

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

static func _mod_tur(id: String) -> String:
	var m: Dictionary = Engineering.MODULES[id]
	return m.tur if m.tur != "" else str(m.get("icon", "tur:pod")).split(":")[1]

## A square icon button with a tiny caption under it. With no texture, `glyph` is shown on the button.
func _tile(tex: Texture2D, caption: String, tip: String, cb: Callable, col := UI.FG, dim := false, glyph := "", tur := "") -> Control:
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
	if tur != "":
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

func _eng_changed(msg := "") -> void:
	if msg != "":
		show_toast(msg)
		Audio.ui("error")
		return
	sim.refit_captain(camp.eng)
	Audio.ui("build")
	open_sheet("eng")

func _build_eng() -> void:
	var e: Dictionary = camp.eng
	var locked := _in_combat()
	sheet_title.text = "Engineering"
	sheet_note.text = "In combat: refit locked" if locked else ""
	var cp = sim.captain
	var d: Dictionary = cp.def if cp != null else sim._captain_def()
	var st := _flow()
	st.add_child(_stat(null, "%d" % roundi(d.hp), UI.HEAL, "Hull"))
	st.add_child(_stat(null, "%d" % roundi(d.sh), UI.SHIELD, "Shield"))
	st.add_child(_stat(null, "%d" % (int(DB.ships.falchion.get("ar", 0)) + int(d.get("ar_add", 0))), UI.MUTED, "Armor per hit"))
	st.add_child(_stat(null, "%d" % roundi(d.rng), UI.ACCENT, "Range"))
	var dp := Engineering.dps(d)
	for k in dp.keys():
		st.add_child(_stat(str(DT_ICON.get(k, "tur:battery:top:blue")).split(":")[1], "%.1f" % dp[k], DT_COL.get(k, UI.FG), "%s damage per second" % str(k).capitalize()))
	_head("HULL  T%d/%d" % [e.tier, Engineering.MAX_TIER])
	var tf := _flow()
	var cost := Engineering.next_cost(e)
	tf.add_child(_tile(Art.icon("ship:falchion:blue"), "T%d" % e.tier, "Hull tier %d" % e.tier, func(): pass, UI.BLUE_L))
	if cost >= 0:
		var do_up := func():
			if sim.tech < cost:
				_eng_changed("Need %d tech" % cost)
				return
			sim.tech -= cost
			camp.tech = sim.tech
			Engineering.upgrade(camp.eng)
			_eng_changed()
		var extra := ""
		if e.tier + 1 == 3:
			extra = ", +1 weapon slot"
		elif e.tier + 1 == 5:
			extra = ", +1 utility slot"
		tf.add_child(_tile(null, "%d tech" % cost, "Upgrade to T%d: +12%% hull and shield, bigger frame%s" % [e.tier + 1, extra], do_up, UI.HEAL, sim.tech < cost, "▲"))
	for kind in ["w", "u"]:
		_head("WEAPONS" if kind == "w" else "UTILITY")
		var f := _flow()
		var list: Array = e[kind]
		for k in list.size():
			var id: String = list[k]
			if id == "":
				f.add_child(_tile(null, "", "Empty slot", func(): pass, UI.MUTED, true, "+"))
				continue
			var m: Dictionary = Engineering.MODULES[id]
			var kk: int = k
			var kd: String = kind
			var do_unfit := func():
				if _in_combat():
					_eng_changed("Refit locked in combat")
					return
				_eng_changed(Engineering.unfit(camp.eng, kd, kk))
			f.add_child(_tile(null, "", "%s: %s (click to unfit)" % [m.name, m.desc], do_unfit, DT_COL.get(m.get("dt", ""), UI.HEAL), false, "", _mod_tur(id)))
	_head("CARGO  %d/%d" % [e.cargo.size(), Engineering.cargo_cap(e)])
	var cf := _flow()
	for i in e.cargo.size():
		var id: String = e.cargo[i]
		var m: Dictionary = Engineering.MODULES[id]
		var ii: int = i
		var half: int = int(m.price / 2)
		var do_fit := func():
			if _in_combat():
				_eng_changed("Refit locked in combat")
				return
			_eng_changed(Engineering.fit(camp.eng, ii))
		var do_sell := func():
			camp.eng.cargo.remove_at(ii)
			sim.credits += half
			camp.credits = int(sim.credits)
			_eng_changed()
		var pair := UI.hbox(2)
		pair.add_child(_tile(null, "", "%s: %s (click to fit)" % [m.name, Engineering.preview(id)], do_fit, DT_COL.get(m.get("dt", ""), UI.HEAL), locked, "", _mod_tur(id)))
		var sell := _tile(null, "%d" % half, "Sell %s for %d scrap" % [m.name, half], do_sell, UI.ORE, false, "$")
		sell.get_child(0).custom_minimum_size = Vector2(30, 58)
		pair.add_child(sell)
		cf.add_child(pair)
	if camp.shop_here():
		_head("SHOP")
		var sf := _flow()
		for id in Engineering.MODULES.keys():
			var m: Dictionary = Engineering.MODULES[id]
			var price: int = m.price
			var mid: String = id
			var do_buy := func():
				if sim.credits < price:
					_eng_changed("Not enough scrap")
					return
				if camp.eng.cargo.size() >= Engineering.cargo_cap(camp.eng):
					_eng_changed("Cargo hold full")
					return
				sim.credits -= price
				camp.credits = int(sim.credits)
				camp.eng.cargo.append(mid)
				_eng_changed()
			sf.add_child(_tile(null, "%d" % price, "%s: %s" % [m.name, Engineering.preview(id)], do_buy, UI.ORE, sim.credits < price, "", _mod_tur(id)))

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
				b.visible = not sim.ups.blue.has(id)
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
			var txt = ""
			if sim.ups.blue.has(id): txt = "Installed"
			elif r != null: txt = "Researching %d%%" % int(r.t / r.dur * 100)
			elif u.tier and sim.tier.blue < u.tier: txt = "Needs Tier 3"
			elif sim.labs("blue") == 0: txt = "Build a Research Lab"
			elif sim.researching("blue").size() >= sim.labs("blue"): txt = "All labs busy"
			l.text = txt
		for l in row.find_children("wstate_*", "Label", true, false):
			var o = DB.warp_of(l.name.substr(7))
			var st = sim.warp_state("blue", o)
			l.text = st if st != "" else ("Not enough credits" if sim.credits < o.cost else "Ready")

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
		var loses: String = DB.ships[id].get("loses", "")
		if loses != "":
			lines.append("   %s loses to %s" % [DB.ships[id].name, loses])
			n += 1
	lines.append("You launch:  " + _short(mine))
	lines.append("Retool a dock, research or switch stance now.")
	plan_body.text = "\n".join(lines)

func use_overdrive() -> void:
	if sim != null and sim.overdrive():
		Audio.ui("build")
	else:
		Audio.ui("error")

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
	for s in sim.stations:
		if s.team != "blue" or s.build < 1:
			continue
		if s.sid == "lab" and s.pos.distance_to(p) < 34:
			open_sheet("research")
			return
		if ["lightdock", "heavydock", "capyard"].has(s.sid) and s.pos.distance_to(p) < (60.0 if s.sid == "capyard" else 34.0):
			retool_dock = s
			open_sheet("recruit" if camp != null else "retool")
			return
	close_sheet()
	sim.order_move(p)

# ------------------------------------------------------------------ per-frame
func _process(dt: float) -> void:
	if sim == null:
		return
	if _toast_t > 0:
		_toast_t -= dt
		toast_l.modulate.a = clampf(_toast_t * 3.0, 0, 1)
		if _toast_t <= 0:
			toast_l.visible = false
	var placing = not sim.place.is_empty()
	placebar.visible = placing
	bottom.visible = not placing
	build_b.visible = not placing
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
	_banner_t -= dt
	if _banner_t <= 0.0:
		banner_p.visible = false
	income_l.visible = camp == null
	var cp: Ent.Unit = sim.captain
	if cp != null and cp.alive:
		ship_l.text = "%d%%" % roundi(cp.hp / cp.maxhp * 100.0)
		ship_l.add_theme_color_override("font_color", UI.FG if cp.hp > cp.maxhp * 0.35 else UI.RED)
	else:
		ship_l.text = "warping in" if sim.campaign and sim.over == "" else "destroyed"
		ship_l.add_theme_color_override("font_color", UI.RED)
	od_b.disabled = sim.od_cd > 0.0 or cp == null or not cp.alive
	od_b.text = ("Overdrive" if sim.od_cd <= 0.0 else "Overdrive %ds" % ceili(sim.od_cd)) + (" Q" if desktop else "")
	if camp != null:
		var cn: Dictionary = camp.nodes[camp.player.node]
		wave_l.text = "Turn %d · %s" % [camp.turn, cn.name]
	else:
		wave_l.text = "Round %d" % (sim.wave + 1) + ("  ·  Overtime +%d%%" % roundi((sim.overtime() - 1.0) * 100) if sim.overtime() > 1.0 else "")
	starmap_b.visible = camp != null
	recruit_b.visible = camp != null
	distress_b.visible = camp != null
	eng_b.visible = camp != null
	eng_b.text = "Refit" + (" K" if desktop else "")
	if camp != null:
		distress_b.disabled = camp.distress_turn == camp.turn
		distress_b.text = ("Distress" if not distress_b.disabled else "Signal sent") + (" E" if desktop else "")
	timer_l.visible = camp == null
	wave_bar.visible = camp == null
	timer_l.text = "0:%02d" % ceili(sim.wave_t)
	wave_bar.value = 1.0 - sim.wave_t / DB.WAVE
	tier_l.text = "T%d" % sim.tier.blue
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
	warp_b.text = ("Warp" if ready_w == 0 else "Warp •%d" % ready_w) + (" G" if hints else "")
	research_b.text = "Research" + (" %d/%d" % [mine.size(), sim.labs("blue")] if mine.size() > 0 else "") + (" R" if hints else "")
	build_b.text = "+ Build" + (" B" if hints else "")
	_refresh_sheet()
