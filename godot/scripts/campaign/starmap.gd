class_name StarmapView
extends Control
## The starmap overlay (opened from the battle with M or the Starmap button; the battle pauses).
## Battlevoid-style sector map: teal hex grid, dotted lanes, glowing node pads, fleets with their next move.
## Select a neighbour and Warp (1 turn) to fight there; Wait spends a turn where you are.

signal warp(to: int, at: Vector2, reserve_at: Vector2)
signal wait_turn
signal closed

const ALLY := Color("#4fb3ff")
const ENEMY := Color("#ff4d5a")
const NEUTRAL := Color("#e8b54a")
const GOLD := Color("#ffe27a")
const TEAL := Color("#1fd4c8")
const MAP := Rect2(24, 24, 900, 672)

var camp: Campaign
var sel := -1
var t := 0.0
var _box := Rect2()
var _lbl_seen := {}   # intent labels already drawn per lane (so stacked fleets don't overprint)
var title_l: Label
var info_l: Label
var log_l: Label
var warp_b: Button
var wait_b: Button
var legend_l: Label
var picker: SectorPick
var arrive := Vector2(0.5, 0.81)   # captain's drop-out point, normalized to the sector
var reserve_arrive := Vector2(0.5, 0.62) # reserve squadron's independent drop-out point
var reserve_mode := false
var reserve_b: Button

func arrive_world() -> Vector2:
	return Vector2(arrive.x * camp.lane_w(sel), arrive.y * camp.lane(sel))

func reserve_arrive_world() -> Vector2:
	if camp == null or camp.reserve_squad.is_empty():
		return Vector2.INF
	return Vector2(reserve_arrive.x * camp.lane_w(sel), reserve_arrive.y * camp.lane(sel))

## Sector minimap: what is known about the selected sector, and where you will drop out of hyperspace.
class SectorPick extends Control:
	var view
	func m(p: Vector2) -> Vector2:
		return Vector2((1.0 - p.y / L()) * size.x, p.x / Wd() * size.y)
	func L() -> float:
		return view.camp.lane(view.sel) if view.camp != null else DB.H0
	func Wd() -> float:
		return view.camp.lane_w(view.sel) if view.camp != null else DB.W0
	func inv(q: Vector2) -> Vector2:
		return Vector2(q.y / size.y * Wd(), (1.0 - q.x / size.x) * L())
	func _gui_input(ev: InputEvent) -> void:
		var q := Vector2.INF
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			q = ev.position
		elif ev is InputEventScreenTouch and ev.pressed:
			q = ev.position
		if q == Vector2.INF or view.camp == null or not view.camp.can_jump(view.sel):
			return
		var w := inv(q)
		var point := Vector2(clampf(w.x, 60.0, Wd() - 60.0) / Wd(), clampf(w.y, 160.0, L() - 140.0) / L())
		if view.reserve_mode and not view.camp.reserve_squad.is_empty():
			view.reserve_arrive = point
			view.reserve_mode = false
		else:
			view.arrive = point
		Audio.ui("tap")
		accept_event()
		view.refresh()
	func _feature_marker(center: Vector2, kind: String, phase: float) -> void:
		var radius := 6.0
		var col := Color("#b9c4ce")
		var glyph := "W"
		match kind:
			"hideout":
				col = DB.TEAMS.pirate.t
				glyph = "P"
			"rift":
				col = DB.TEAMS.old.t
				glyph = "R"
			"colony":
				col = DB.TEAMS.civ.t
				glyph = "C"
			"resource":
				col = Color("#e8b54a")
				glyph = "$"
			"nebula":
				col = Color("#b58cff")
				glyph = "N"
			"corrupted":
				col = DB.TEAMS.old.t
				glyph = "X"
		draw_circle(center, radius + 1.5 + sin(phase * 3.0), Color(0.015, 0.025, 0.04, 0.96))
		draw_arc(center, radius + 1.5 + sin(phase * 3.0), 0, TAU, 20, Color(col, 0.75 + 0.2 * sin(phase * 4.0)), 1.2, true)
		if kind == "derelict":
			draw_arc(center, radius * 0.55, 0.35, 2.5, 10, col, 1.6)
			draw_line(center + Vector2(-3, -3), center + Vector2(3, 3), col, 1.4)
		elif kind == "hideout":
			draw_line(center + Vector2(-3, -2), center + Vector2(3, 2), col, 1.5)
			draw_line(center + Vector2(3, -2), center + Vector2(-3, 2), col, 1.5)
		elif kind == "rift":
			draw_arc(center, radius * 0.55, phase, phase + PI * 1.4, 14, col, 1.5, true)
			draw_circle(center, 1.2, col)
		else:
			draw_string(UI.mono, center + Vector2(-4, 3), glyph, HORIZONTAL_ALIGNMENT_CENTER, 10, 8, col)

	func _fleet_marker(center: Vector2, team: String, ships: Array, phase: float) -> void:
		if ships.is_empty():
			return
		var tier_names := ["Light Patrol", "Patrol Squad", "Small Fleet", "Medium Fleet", "Large Fleet", "Extremely Large Fleet"]
		var tier_codes := ["LP", "PS", "SF", "MF", "LF", "XL"]
		var tier := maxi(0, tier_names.find(view.camp.fleet_classification(ships)))
		var col: Color = Color("#4fb3ff") if team == "ally" else Color("#ff4d5a") if team == "enemy" else DB.TEAMS.pirate.t if team == "pirate" else DB.TEAMS.old.t
		var radius := 5.0 + tier * 0.8
		draw_circle(center, radius + 1.5, Color(0.01, 0.02, 0.035, 0.96))
		draw_arc(center, radius + sin(phase * 4.0), 0, TAU, 20, Color(col, 0.75 + 0.2 * sin(phase * 3.0)), 1.2, true)
		for i in tier + 1:
			var yy := (float(i) - float(tier) * 0.5) * 2.2
			var pts := PackedVector2Array([center + Vector2(-2.5, yy + 1.3), center + Vector2(0, yy - 1.6), center + Vector2(2.5, yy + 1.3)])
			draw_polyline(pts, col.lightened(0.18), 1.0, true)
		draw_string(UI.mono, center + Vector2(radius + 2, 2.5), tier_codes[tier], HORIZONTAL_ALIGNMENT_LEFT, 16, 7, col)

	func _draw() -> void:
		var c = view.camp
		draw_rect(Rect2(Vector2.ZERO, size), Color("#061214"))
		for i in 9:
			var x := size.x * i / 8.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.12, 0.83, 0.78, 0.08), 1.0)
		for i in 4:
			var y := size.y * i / 3.0
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.12, 0.83, 0.78, 0.08), 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.83, 0.78, 0.6), false, 1.0)
		var font: Font = UI.mono
		draw_string(font, Vector2(4, size.y - 4), "your side", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.31, 0.7, 1, 0.8))
		draw_string(font, Vector2(size.x - 60, size.y - 4), "enemy side", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 0.3, 0.35, 0.8))
		if c == null:
			return
		var n: Dictionary = c.nodes[view.sel]
		if c.is_visible(view.sel):
			# Structures remain individual markers, but their exact identities are hidden in the preview.
			var ks := {"blue": 0, "red": 0}
			for st in n.structs:
				var side: String = "red" if st.get("team", n.owner) == "enemy" else "blue"
				var sl: Array = Sim.SLOTS[Sim.CAMP_SLOTS[ks[side] % Sim.CAMP_SLOTS.size()]]
				var yb: float = L() - (DB.H0 - float(sl[1]))
				var wp := Vector2(float(sl[0]) / DB.W0 * Wd(), yb if side == "blue" else L() - yb)
				var q := m(wp)
				var sc := Color("#ff4d5a") if side == "red" else Color("#4fb3ff")
				draw_colored_polygon(PackedVector2Array([q + Vector2(0, -4), q + Vector2(4, 0), q + Vector2(0, 4), q + Vector2(-4, 0)]), sc)
				ks[side] += 1
			if n.kind == "home":
				draw_rect(Rect2(m(Vector2(Wd() / 2.0, L() - 88.0)) - Vector2(5, 4), Vector2(10, 8)), Color("#4fb3ff"))
			var features: Array[String] = []
			if n.kind == "derelict": features.append("derelict")
			if n.get("hideout", false) or n.kind == "hideout": features.append("hideout")
			if n.get("rift", false) or n.kind == "rift": features.append("rift")
			if n.get("colony", false): features.append("colony")
			if n.kind == "resource": features.append("resource")
			if n.kind == "nebula": features.append("nebula")
			if n.kind == "corrupted": features.append("corrupted")
			for fi in features.size():
				_feature_marker(Vector2(size.x - 18, 16.0 + fi * 15.0), features[fi], view.t)
			# One size-coded symbol per fleet group; no hull list or ship count is exposed.
			var row_y := {"ally": 0.72, "enemy": 0.28, "pirate": 0.55, "old": 0.43}
			var row_x := {"ally": 0, "enemy": 0, "pirate": 0, "old": 0}
			for team2 in ["ally", "enemy", "pirate", "old"]:
				for f in c.ships_at(team2, view.sel):
					var idx: int = int(row_x[team2])
					var wp2 := Vector2(Wd() * (0.5 + (idx - 1.0) * 0.12), L() * float(row_y[team2]))
					_fleet_marker(m(wp2), team2, f.ships, view.t)
					row_x[team2] = idx + 1
			# The player and their attached wing are distinct from strategic allied task groups.
			if view.sel == c.player.node:
				var player_pos := m(Vector2(Wd() * 0.5, L() * 0.88))
				draw_colored_polygon(PackedVector2Array([player_pos + Vector2(0, -6), player_pos + Vector2(5, 4), player_pos + Vector2(-5, 4)]), Color("#ffe27a"))
				for wi in mini(c.player.wing.size(), 4):
					var wing_pos := player_pos + Vector2((wi - 1.5) * 8.0, 8.0)
					draw_circle(wing_pos, 2.2, Color("#4fb3ff"))
			if not n.queue.is_empty():
				draw_rect(Rect2(Vector2(size.x - 18, size.y - 18), Vector2(8, 8)), Color("#ffc861"))
		else:
			draw_string(font, Vector2(0, size.y * 0.5 - 8), "OUTSIDE SENSOR RANGE", HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, Color(0.6, 0.7, 0.72))
			draw_string(font, Vector2(0, size.y * 0.5 + 10), "No entity positions available", HORIZONTAL_ALIGNMENT_CENTER, size.x, 9, Color(0.45, 0.56, 0.59))
		if c.can_jump(view.sel):
			var a := m(view.arrive_world())
			draw_arc(a, 9.0, 0, TAU, 20, Color("#ffe27a"), 1.4, true)
			draw_colored_polygon(PackedVector2Array([a + Vector2(0, -5), a + Vector2(4, 0), a + Vector2(0, 5), a + Vector2(-4, 0)]), Color("#ffe27a"))
			draw_string(font, a + Vector2(-30, -12), "FLEET", HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color("#ffe27a"))
			if not c.reserve_squad.is_empty():
				var rp := m(view.reserve_arrive_world())
				draw_arc(rp, 10.0 + 1.5 * sin(view.t * 4.0), 0, TAU, 24, Color("#5be08a"), 1.8, true)
				draw_colored_polygon(PackedVector2Array([rp + Vector2(0, -6), rp + Vector2(5, 4), rp + Vector2(-5, 4)]), Color("#5be08a"))
				draw_string(font, rp + Vector2(-34, 18), "RESERVE", HORIZONTAL_ALIGNMENT_CENTER, 68, 9, Color("#5be08a"))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))

func setup(c: Campaign) -> void:
	camp = c
	sel = camp.player.node
	reserve_mode = false
	reserve_arrive = Vector2(0.5, 0.62)
	var r := Rect2(camp.nodes[0].pos, Vector2.ZERO)
	for n in camp.nodes:
		r = r.expand(n.pos)
	_box = r
	refresh()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", UI.box(Color(0.02, 0.07, 0.08, 0.96), TEAL, 6))
	side.position = Vector2(940, 24)
	side.size = Vector2(320, 672)
	var v := UI.vbox(8)
	var hdr := UI.label("STARMAP", 12, TEAL, UI.mono)
	v.add_child(hdr)
	title_l = UI.label("", 20, UI.FG, UI.display_bold)
	v.add_child(title_l)
	info_l = UI.label("", 12, UI.MUTED)
	info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info_l)
	info_box = UI.vbox(6)
	v.add_child(info_box)
	v.add_child(UI.label("ARRIVAL", 10, TEAL, UI.mono))
	picker = SectorPick.new()
	picker.view = self
	picker.custom_minimum_size = Vector2(296, 104)
	picker.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(picker)
	reserve_b = UI.button("Move reserve marker", func():
		reserve_mode = not reserve_mode
		reserve_b.text = "Tap map to place reserve" if reserve_mode else "Move reserve marker"
		refresh(), 34)
	v.add_child(reserve_b)
	warp_b = UI.accent_button("Warp here (1 turn)", func(): warp.emit(sel, arrive_world(), reserve_arrive_world()))
	v.add_child(warp_b)
	wait_b = UI.button("Wait 1 turn", func(): wait_turn.emit(), 40)
	v.add_child(wait_b)
	var row := UI.hbox(8)
	var leg := UI.button("Legend", func(): legend_l.visible = not legend_l.visible, 36)
	leg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(leg)
	var cl := UI.button("Close (Tab)", func(): closed.emit(), 36)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cl)
	v.add_child(row)
	legend_l = UI.label("Sensors reveal only your node and one jump around you or allied bases/fleets.\nBlue: allied · Red: enemy · Gold: neutral · Dark ?: outside sensor range\nW: derelict · P: pirate nest · R: terror rift\nFleet symbols scale from light patrol to extremely large.\nGold marker: your arrival · Green marker: reserve squadron arrival.\nTap Move reserve marker, then tap the preview to reposition it.", 11, UI.FG)
	legend_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend_l.visible = false
	v.add_child(legend_l)
	missions_box = UI.vbox(4)
	v.add_child(missions_box)
	v.add_child(UI.label("LOG", 11, TEAL, UI.mono))
	log_l = UI.label("", 11, UI.FG)
	log_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(log_l)
	side.add_child(v)
	add_child(side)

var info_box: VBoxContainer
var missions_box: VBoxContainer

func _missions_list() -> void:
	for ch in missions_box.get_children():
		ch.queue_free()
	if camp.missions.is_empty():
		return
	missions_box.add_child(UI.label("MISSIONS", 11, TEAL, UI.mono))
	for m in camp.missions:
		var h := UI.hbox(6)
		h.add_child(Glyph.make(Missions.KINDS[m.kind].glyph, Color("#ffe27a"), 18))
		var target_name := camp.nodes[m.target].name if camp.is_visible(int(m.target)) else "Uncharted sector"
		h.add_child(UI.label("%s · %s · %dt" % [m.title, target_name, m.turns], 12, UI.FG, UI.mono))
		missions_box.add_child(h)

static func _ic(key: String, px: float, tip: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = Art.icon(key)
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.tooltip_text = tip
	return rect

static func _gl(glyph: String, c: Color, txt: String, tip: String) -> HBoxContainer:
	var h := UI.hbox(4)
	h.tooltip_text = tip
	h.add_child(Glyph.make(glyph, c, 18))
	h.add_child(UI.label(txt, 13, c, UI.mono))
	return h

func _info_icons(n: Dictionary) -> void:
	for ch in info_box.get_children():
		ch.queue_free()
	# Strategic features are represented by symbols, not narrative text.
	var features := HFlowContainer.new()
	features.add_theme_constant_override("h_separation", 8)
	features.add_theme_constant_override("v_separation", 5)
	if n.kind == "derelict":
		features.add_child(_gl("ship", Color("#b9c4ce"), "DERELICT", "Derelict vessel"))
	if n.get("hideout", false) or n.kind == "hideout":
		features.add_child(_gl("distress", DB.TEAMS.pirate.t, "PIRATE NEST", "Rust Clan hideout"))
	if n.get("rift", false) or n.kind == "rift":
		features.add_child(_gl("research", DB.TEAMS.old.t, "TERROR RIFT", "Old One rift"))
	if n.get("colony", false):
		features.add_child(_gl("recruit", DB.TEAMS.civ.t, "COLONY", "Civilian colony"))
	if n.kind == "resource":
		features.add_child(_gl("scrap", NEUTRAL, "RESOURCE", "Resource field"))
	if n.kind == "nebula":
		features.add_child(_gl("warp", Color("#b58cff"), "NEBULA", "Nebula"))
	if n.get("corrupted", false) or n.kind == "corrupted":
		features.add_child(_gl("refit", DB.TEAMS.old.t, "CORRUPTED", "Corrupted sector"))
	if features.get_child_count() > 0:
		info_box.add_child(features)
	# Every structure gets a generic marker. The preview deliberately does not reveal exact ship or station rosters.
	if not n.structs.is_empty():
		var structures := UI.hbox(4)
		structures.tooltip_text = "Station and defence structures"
		for st in n.structs:
			var side := str(st.get("team", n.owner))
			var sc: Color = ENEMY if side == "enemy" else ALLY if side == "ally" else NEUTRAL
			structures.add_child(Glyph.make("build", sc, 18))
		structures.add_child(UI.label("STRUCTURES", 10, UI.MUTED, UI.mono))
		info_box.add_child(structures)
	# Show one abstract fleet marker per task group. No individual hull names or compositions.
	for team in ["ally", "enemy", "pirate", "old"]:
		for f in camp.ships_at(team, sel):
			var h := UI.hbox(5)
			var fc: Color = ALLY if team == "ally" else ENEMY if team == "enemy" else DB.TEAMS.pirate.t if team == "pirate" else DB.TEAMS.old.t
			h.add_child(Glyph.make("fleet", fc, 20))
			h.add_child(UI.label(camp.fleet_classification(f.ships).to_upper(), 11, fc, UI.mono))
			if f.get("nemesis", false):
				h.add_child(UI.label("HOSTILE COMMAND", 9, fc, UI.mono))
			if f.get("muster_until", -1) >= camp.turn and camp.is_visible(int(f.goal)):
				h.add_child(UI.label("MUSTER → " + camp.node_name(f.goal), 10, Color(fc, 0.95), UI.mono))
			elif not f.path.is_empty() and camp.is_visible(int(f.path[0])):
				h.add_child(UI.label("→ " + camp.node_name(f.path[0]), 10, Color(fc, 0.8), UI.mono))
			info_box.add_child(h)
	if not n.queue.is_empty():
		var q: Dictionary = n.queue[0]
		var hq := UI.hbox(4)
		hq.add_child(Glyph.make("build", Color("#ffc861"), 18))
		hq.add_child(UI.label("SHIPYARD · %dt" % q.left, 11, Color("#ffc861"), UI.mono))
		info_box.add_child(hq)
	if n.siege > 0:
		info_box.add_child(UI.label("UNDER SIEGE", 12, Color(1, 0.55, 0.2), UI.mono))
	var res := UI.hbox(10)
	res.add_child(UI.label("T%d" % camp.turn, 13, TEAL, UI.mono))
	res.add_child(_gl("scrap", UI.ORE, "%d" % camp.credits, "Scrap"))
	res.add_child(_gl("tech", Color("#6dff9e"), "%d" % camp.tech, "Tech"))
	res.add_child(_gl("fleet", UI.BLUE_L, "%d" % camp.player.wing.size(), "Your wingmen"))
	info_box.add_child(res)

## Animated, compact strategic symbols shared by the map and selected-node preview.
func _draw_feature_marker(center: Vector2, kind: String, phase: float, compact := false) -> void:
	var s := 0.72 if compact else 1.0
	var radius := 8.0 * s
	var col := Color("#b9c4ce")
	var glyph := "W"
	match kind:
		"hideout":
			col = DB.TEAMS.pirate.t
			glyph = "P"
		"rift":
			col = DB.TEAMS.old.t
			glyph = "R"
		"colony":
			col = DB.TEAMS.civ.t
			glyph = "C"
		"resource":
			col = NEUTRAL
			glyph = "$"
		"nebula":
			col = Color("#b58cff")
			glyph = "N"
		"corrupted":
			col = DB.TEAMS.old.t
			glyph = "X"
	draw_circle(center, radius + 2.0 + sin(phase * 3.0) * 1.2, Color(0.015, 0.025, 0.04, 0.96))
	draw_arc(center, radius + 2.0 + sin(phase * 3.0) * 1.2, 0, TAU, 24, Color(col, 0.75 + 0.2 * sin(phase * 4.0)), 1.5 * s, true)
	if kind == "derelict":
		draw_arc(center, radius * 0.58, 0.35, 2.5, 12, col, 2.0 * s)
		draw_line(center + Vector2(-4, -4) * s, center + Vector2(4, 4) * s, col, 1.8 * s)
	elif kind == "hideout":
		draw_line(center + Vector2(-4, -3) * s, center + Vector2(4, 3) * s, col, 2.0 * s)
		draw_line(center + Vector2(4, -3) * s, center + Vector2(-4, 3) * s, col, 2.0 * s)
	elif kind == "rift":
		draw_arc(center, radius * 0.65, phase, phase + PI * 1.45, 18, col, 2.0 * s, true)
		draw_circle(center, 1.7 * s, col)
	else:
		draw_string(UI.mono, center + Vector2(-5.5, 4.5) * s, glyph, HORIZONTAL_ALIGNMENT_CENTER, int(11.0 * s), int(10.0 * s), col)

func _draw_fleet_marker(center: Vector2, team: String, ships: Array, phase: float, compact := false) -> void:
	if ships.is_empty():
		return
	var tier_names := ["Light Patrol", "Patrol Squad", "Small Fleet", "Medium Fleet", "Large Fleet", "Extremely Large Fleet"]
	var tier_codes := ["LP", "PS", "SF", "MF", "LF", "XL"]
	var tier := tier_names.find(camp.fleet_classification(ships))
	tier = maxi(0, tier)
	var col: Color = ALLY if team == "ally" else ENEMY if team == "enemy" else DB.TEAMS.pirate.t if team == "pirate" else DB.TEAMS.old.t
	var s := 0.68 if compact else 1.0
	var radius := (7.0 + tier * 1.15) * s
	draw_circle(center, radius + 2.0, Color(0.01, 0.02, 0.035, 0.94))
	draw_arc(center, radius + 1.0 + sin(phase * 4.0) * 1.1 * s, 0, TAU, 24, Color(col, 0.75 + 0.2 * sin(phase * 3.0)), 1.6 * s, true)
	# The number of chevrons and marker size both increase with fleet strength.
	for i in range(tier + 1):
		var yy := (i - tier * 0.5) * 3.0 * s
		var pts := PackedVector2Array([center + Vector2(-3.2, yy + 1.8) * s, center + Vector2(0, yy - 2.0) * s, center + Vector2(3.2, yy + 1.8) * s])
		draw_polyline(pts, col.lightened(0.18), 1.25 * s, true)
	if not compact:
		draw_string(UI.mono, center + Vector2(radius + 5.0, 3.5), tier_codes[tier], HORIZONTAL_ALIGNMENT_LEFT, 22, 9, col)

func P(id: int) -> Vector2:
	var p: Vector2 = camp.nodes[id].pos
	var u := (p - _box.position) / Vector2(maxf(_box.size.x, 1.0), maxf(_box.size.y, 1.0))
	return MAP.position + Vector2(60, 60) + u * (MAP.size - Vector2(120, 120))

func refresh() -> void:
	if camp == null or title_l == null:
		return
	var n: Dictionary = camp.nodes[sel]
	var visible_node := camp.is_visible(sel)
	title_l.text = (n.name if visible_node else "Unknown sector") + ("  (you are here)" if sel == camp.player.node else "")
	reserve_b.visible = not camp.reserve_squad.is_empty()
	reserve_b.disabled = not camp.can_jump(sel)
	reserve_b.text = "Tap map to place reserve" if reserve_mode else "Move reserve marker"
	if not visible_node:
		info_l.text = "Outside current sensor range"
		for ch in info_box.get_children():
			ch.queue_free()
		if camp.can_jump(sel):
			info_box.add_child(UI.label("No tactical details beyond one-jump sensor range", 11, UI.MUTED, UI.mono))
		warp_b.disabled = not camp.can_jump(sel)
		warp_b.text = "Jump to %s (%d turn%s)" % [camp.nodes[sel].name if visible_node else "Unknown sector", camp.jump_turns(sel), "" if camp.jump_turns(sel) == 1 else "s"] if camp.can_jump(sel) else "Out of range"
		log_l.text = "\n".join(camp.log_lines.slice(maxi(0, camp.log_lines.size() - 4)))
		picker.queue_redraw()
		queue_redraw()
		return
	var patrol: bool = n.owner == "neutral" and camp.hostile_at(n.id) > 0
	info_l.text = "%s · %s" % [Campaign.KIND_NAMES.get(n.kind, n.kind), "Patrol" if patrol else {"ally": "Allied", "enemy": "Hostile", "neutral": "Open"}[n.owner]]
	if n.get("hazard", "") != "":
		info_l.text += "\n⚠ " + str(Director.HAZARD_NAMES[n.hazard])
	_info_icons(n)
	_missions_list()
	warp_b.disabled = not camp.can_jump(sel)
	warp_b.text = ("Jump to %s (%d turn%s)" % [n.name, camp.jump_turns(sel), "" if camp.jump_turns(sel) == 1 else "s"]) if camp.can_jump(sel) else "Out of range"
	wait_b.disabled = camp.over != ""
	log_l.text = "\n".join(camp.log_lines.slice(maxi(0, camp.log_lines.size() - 4)))
	picker.queue_redraw()
	queue_redraw()

func _gui_input(ev: InputEvent) -> void:
	var p := Vector2.INF
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		p = ev.position
	elif ev is InputEventScreenTouch and ev.pressed:
		p = ev.position
	if p == Vector2.INF or camp == null:
		return
	for n in camp.nodes:
		if P(n.id).distance_to(p) < 26.0:
			if sel == n.id and camp.can_jump(n.id) and ev is InputEventMouseButton and ev.double_click:
				warp.emit(n.id, arrive_world(), reserve_arrive_world())
				return
			if sel != n.id:
				arrive = Vector2(0.5, 0.81)
				reserve_arrive = Vector2(0.5, 0.43)
				reserve_mode = false
			sel = n.id
			Audio.ui("tap")
			refresh()
			accept_event()
			return

## N cycles through the sectors you can jump to; Enter charges the jump.
func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or camp == null or not ev.is_pressed():
		return
	if ev is InputEventKey and ev.physical_keycode == KEY_N:
		var opts: Array = camp.nodes[camp.player.node].links.duplicate()
		opts.sort()
		var i := opts.find(sel)
		sel = opts[(i + 1) % opts.size()]
		arrive = Vector2(0.5, 0.81)
		refresh()
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and (ev.physical_keycode == KEY_ENTER or ev.physical_keycode == KEY_KP_ENTER) and camp.can_jump(sel):
		warp.emit(sel, arrive_world(), reserve_arrive_world())
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	t += dt
	if visible:
		_fit()
		queue_redraw()

func _hex(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 7:
		var a := PI / 6.0 + i * PI / 3.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_polyline(pts, col, 1.0)

func _dotted(a: Vector2, b: Vector2, col: Color) -> void:
	var d := a.distance_to(b)
	var dir := (b - a) / maxf(d, 0.001)
	var s := 0.0
	while s < d:
		draw_line(a + dir * s, a + dir * minf(d, s + 6.0), col, 2.0)
		s += 12.0

## The map is laid out for 1280x720 UI units; short phone screens shrink it to fit (input follows the scale).
func _fit() -> void:
	var vs := get_viewport_rect().size
	var k := minf(1.0, minf(vs.x / 1280.0, vs.y / 720.0))
	if k >= 0.999:
		if scale != Vector2.ONE:
			scale = Vector2.ONE
			set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280, 720)
	scale = Vector2(k, k)
	position = ((vs - Vector2(1280, 720) * k) / 2.0).floor()

func _draw() -> void:
	if camp == null:
		return
	draw_rect(Rect2(-position / scale.x, get_viewport_rect().size / scale.x), Color(0, 0, 0, 0.9))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.82))
	draw_rect(MAP, Color("#05090f"))
	# the Sun off the left edge, orbit arcs through each column, and the asteroid belt
	var sun := Vector2(MAP.position.x - 420.0, MAP.get_center().y)
	draw_texture_rect(Art.dot, Rect2(sun - Vector2(760, 760), Vector2(1520, 1520)), false, Color(1.0, 0.82, 0.5, 0.22))
	draw_texture_rect(Art.dot, Rect2(sun - Vector2(470, 470), Vector2(940, 940)), false, Color(1.0, 0.92, 0.75, 0.35))
	var cols := {}
	for n in camp.nodes:
		if not cols.has(n.col):
			cols[n.col] = []
		cols[n.col].append(P(n.id).x)
	for ck in cols.keys():
		var xs: Array = cols[ck]
		var mx: float = xs.reduce(func(a, b): return a + b, 0.0) / xs.size()
		var rr: float = mx - sun.x
		var span := asin(clampf((MAP.size.y * 0.5) / rr, 0.0, 1.0))
		if ck == 2:
			var rb := RandomNumberGenerator.new()
			rb.seed = 21
			for i in 260:
				var a := rb.randf_range(-span, span)
				var q := sun + Vector2(cos(a), sin(a)) * (rr + rb.randf_range(-26.0, 26.0))
				if MAP.has_point(q):
					draw_circle(q, rb.randf_range(0.6, 1.6), Color(0.75, 0.68, 0.55, rb.randf_range(0.15, 0.5)))
		draw_arc(sun, rr, -span, span, 96, Color(0.5, 0.7, 0.8, 0.13), 1.0, true)
	var sr := RandomNumberGenerator.new()
	sr.seed = 4
	for i in 220:
		var q := MAP.position + Vector2(sr.randf() * MAP.size.x, sr.randf() * MAP.size.y)
		draw_circle(q, sr.randf_range(0.4, 1.2), Color(0.85, 0.9, 1.0, sr.randf_range(0.1, 0.55)))
	# teal hex grid
	var hr := 26.0
	var w := hr * sqrt(3.0)
	var row := 0
	var y := MAP.position.y
	while y < MAP.end.y + hr:
		var x := MAP.position.x + (w / 2.0 if row % 2 else 0.0)
		while x < MAP.end.x + w:
			_hex(Vector2(x, y), hr, Color(TEAL, 0.035))
			x += w
		y += hr * 1.5
		row += 1
	draw_rect(MAP, Color(TEAL, 0.5), false, 1.5)
	# lanes
	for n in camp.nodes:
		for l in n.links:
			if l > n.id and (camp.is_visible(n.id) or camp.is_visible(l)):
				var both: bool = camp.is_visible(n.id) and camp.is_visible(l)
				_dotted(P(n.id), P(l), Color(0.6, 0.75, 0.78, 0.45 if both else 0.15))
	var font: Font = UI.mono
	# nodes
	for n in camp.nodes:
		var p := P(n.id)
		if not camp.is_visible(n.id):
			# All nodes outside active sensor range are indistinguishable, including the enemy core.
			draw_circle(p, 11.0, Color(0.12, 0.16, 0.18, 0.9))
			draw_arc(p, 11.0, 0, TAU, 24, Color(0.4, 0.5, 0.52, 0.5), 1.4, true)
			draw_string(font, p + Vector2(-40, 5), "?", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(0.6, 0.7, 0.72))
			if n.id == sel:
				draw_arc(p, 24.0, 0, TAU, 36, Color(1, 1, 1, 0.9), 1.4, true)
			continue
		var patrol: bool = n.owner == "neutral" and camp.hostile_at(n.id) > 0
		var col: Color = ALLY if n.owner == "ally" else (ENEMY if n.owner == "enemy" or patrol else NEUTRAL)
		var big: bool = n.kind == "capital" or n.kind == "home"
		var r := 20.0 if big else 14.0
		# pad (ellipse under the orb)
		draw_set_transform(p + Vector2(0, 8), 0.0, Vector2(1.0, 0.42))
		draw_circle(Vector2.ZERO, r + 8.0, Color(col.darkened(0.6), 0.85))
		draw_arc(Vector2.ZERO, r + 8.0, 0, TAU, 32, Color(col, 0.8), 2.0, true)
		draw_set_transform(Vector2.ZERO)
		if n.siege > 0:
			draw_arc(p, r + 10.0, 0, TAU, 36, Color(1, 0.55, 0.2, 0.45 + 0.35 * sin(t * 6.0)), 3.0, true)
		var giant: bool = ["Jupiter", "Saturn", "Uranus", "Neptune"].has(n.name)
		PlanetPainter.draw(self, n.name, p, r * (1.15 if giant else 0.85), (sun - p).normalized(), 0.35)
		draw_arc(p, r + 3.0, 0, TAU, 32, Color(col, 0.9), 2.0, true)
		if n.kind == "resource":
			for k in 4:
				draw_circle(p + Vector2(cos(k * 1.7) * r * 0.6, -r - 6 + sin(k * 1.7) * 3.0), 3.2, NEUTRAL.lightened(0.2))
		elif n.kind == "derelict":
			draw_arc(p, r * 0.55, 0.4, 2.6, 12, Color(0.1, 0.1, 0.1, 0.8), 2.4)
		elif n.kind == "nebula":
			draw_circle(p, r * 0.6, Color(0.55, 0.35, 0.9, 0.55))
		# High-contrast, animated strategic feature badges sit outside the planet silhouette.
		var feature_kind := ""
		if n.kind == "derelict": feature_kind = "derelict"
		elif n.get("hideout", false) or n.kind == "hideout": feature_kind = "hideout"
		elif n.get("rift", false) or n.kind == "rift": feature_kind = "rift"
		elif n.get("colony", false): feature_kind = "colony"
		elif n.kind == "resource": feature_kind = "resource"
		elif n.kind == "nebula": feature_kind = "nebula"
		elif n.kind == "corrupted": feature_kind = "corrupted"
		if feature_kind != "":
			var fp := p + Vector2(r + 8.0, -r - 5.0)
			_draw_feature_marker(fp, feature_kind, t)
			var feature_label := {"derelict": "WRECK", "hideout": "PIRATE NEST", "rift": "TERROR RIFT", "colony": "COLONY", "resource": "RESOURCE", "nebula": "NEBULA", "corrupted": "CORRUPTED"}.get(feature_kind, "")
			draw_string(font, fp + Vector2(12, 3), feature_label, HORIZONTAL_ALIGNMENT_LEFT, 100, 8, Color(0.88, 0.93, 0.96, 0.9))
		for k in n.structs.size():
			var sid: String = n.structs[k].id
			var q := p + Vector2((k - (n.structs.size() - 1) / 2.0) * 8.0, r + 14.0)
			var scol: Color = (ENEMY if n.structs[k].get("team", n.owner) == "enemy" else ALLY) if n.owner != "neutral" else col
			draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), GOLD if sid == "flagship" else scol.lightened(0.3))
		if patrol:
			draw_string(font, p + Vector2(-40, r + 22), "PATROL", HORIZONTAL_ALIGNMENT_CENTER, 80, 9, Color(ENEMY, 0.9))
		if n.get("colony", false):
			draw_string(font, p + Vector2(-40, r + 32), "COLONY", HORIZONTAL_ALIGNMENT_CENTER, 80, 9, DB.TEAMS.civ.t)
		if n.get("hideout", false):
			draw_arc(p, r + 9.0, 0, TAU, 32, Color(DB.TEAMS.pirate.t, 0.9), 2.0, true)
			draw_string(font, p + Vector2(-40, r + 32), "HIDEOUT", HORIZONTAL_ALIGNMENT_CENTER, 80, 9, DB.TEAMS.pirate.t)
		if not n.queue.is_empty():
			var qq: Dictionary = n.queue[0]
			draw_arc(p, r - 4.0, -PI / 2, -PI / 2 + TAU * (1.0 - qq.left / float(Campaign.build_turns(qq.ship))), 24, Color(1, 1, 1, 0.7), 2.0, true)
		var label: String = n.name + (" · HOME" if n.kind == "home" else (" · CAPITAL" if n.kind == "capital" else ""))
		draw_string(font, p + Vector2(-70, -r - 10), label, HORIZONTAL_ALIGNMENT_CENTER, 140, 11, Color(0.82, 0.92, 0.92))
		if not camp.nodes[camp.player.node].links.has(n.id) and camp.can_jump(n.id):
			for k in 8:
				var a2: float = t * 0.5 + k * TAU / 8.0
				draw_arc(p, r + 6.0, a2, a2 + 0.35, 6, Color(TEAL, 0.45), 1.2, true)
		if camp.nodes[camp.player.node].links.has(n.id):
			draw_arc(p, r + 6.0, t, t + TAU * 0.8, 32, Color(TEAL, 0.85), 1.6, true)
		if n.id == sel:
			draw_arc(p, r + 13.0, 0, TAU, 36, Color(1, 1, 1, 0.9), 1.4, true)
	# mission targets: a gold diamond
	for m in camp.missions:
		var ids: Array = m.get("nodes", [m.target])
		for id in ids:
			if not camp.is_visible(int(id)):
				continue
			if m.kind == "recon" and camp.visited.has(id):
				continue
			var q := P(id) + Vector2(0, -36)
			var gold := Color("#ffe27a")
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7), q + Vector2(6, 0), q + Vector2(0, 7), q + Vector2(-6, 0)]), Color(gold, 0.6 + 0.4 * sin(t * 4.0)))
	# fleets and their next move
	# threats you always see: the Nemesis, Old Ones and terror rifts
	for n in camp.nodes:
		if camp.is_visible(n.id) and n.get("rift", false):
			var rp := P(n.id)
			var rc := DB.TEAMS.old.t
			draw_arc(rp, 26.0 + 3.0 * sin(t * 3.0), 0, TAU, 32, Color(rc, 0.9), 2.4, true)
			draw_string(font, rp + Vector2(-50, 44), "TERROR RIFT", HORIZONTAL_ALIGNMENT_CENTER, 100, 10, rc)
	for f in camp.fleets:
		if camp.is_visible(f.node) and (f.get("nemesis", false) or f.team == "old"):
			var hp := P(f.node) + Vector2(0, 30)
			var hc: Color = ENEMY if f.team != "old" else DB.TEAMS.old.t
			draw_circle(hp, 10.0, Color(0, 0, 0, 0.7))
			draw_arc(hp, 10.0 + 2.0 * sin(t * 5.0), 0, TAU, 24, hc, 2.0, true)
			draw_string(font, hp + Vector2(-50, 24), "NEMESIS" if f.team != "old" else "OLD ONE", HORIZONTAL_ALIGNMENT_CENTER, 100, 10, hc)
			_draw_fleet_marker(hp + Vector2(0, -18), f.team, f.ships, t)
			if not f.path.is_empty() and camp.is_visible(int(f.path[0])):
				_dotted(P(f.node), P(f.path[0]), Color(hc, 0.8))
	_lbl_seen.clear()
	for f in camp.fleets:
		if not camp.is_visible(f.node) or f.get("nemesis", false) or f.team == "old":
			continue
		var same_team_index := 0
		for prior in camp.fleets:
			if prior == f:
				break
			if prior.node == f.node and prior.team == f.team:
				same_team_index += 1
		var side_offset := Vector2(-28, -18) if f.team == "ally" else Vector2(28, -18) if f.team == "enemy" else Vector2(0, 24)
		var p0 := P(f.node) + side_offset + Vector2(0, same_team_index * 13.0)
		_draw_fleet_marker(p0, f.team, f.ships, t)
		var col: Color = ALLY if f.team == "ally" else (DB.TEAMS.pirate.t if f.team == "pirate" else ENEMY)
		if f.team == "ally":
			var it: String = camp.intent(f)
			if it != "hold":
				var lbl: String = {"deploy": "DEPLOYING", "escort": "CONCORDIA", "siege": "SIEGE", "attack": "ATTACK", "reinforce": "REINFORCE", "move": "MOVING"}.get(it, "")
				var lp: Vector2 = (P(f.node) + P(f.path[0])) / 2.0 + Vector2(0, -8) if not f.path.is_empty() else P(f.node) + Vector2(0, 64)
				var lk := "%d>%d" % [f.node, f.path[0] if not f.path.is_empty() else -1]
				lp.y -= 11.0 * int(_lbl_seen.get(lk, 0))
				_lbl_seen[lk] = int(_lbl_seen.get(lk, 0)) + 1
				draw_string(font, lp + Vector2(-60, 0), lbl, HORIZONTAL_ALIGNMENT_CENTER, 120, 9, Color("#5be08a") if f.get("mcv", false) else ALLY)
		if f.get("muster_until", -1) >= camp.turn and not f.path.is_empty():
			# Only render the part of a route that remains inside current sensor coverage.
			var route_start: int = f.node
			for route_node in f.path:
				if not camp.is_visible(int(route_node)):
					break
				_dotted(P(route_start), P(route_node), Color(ENEMY, 0.75))
				route_start = route_node
		if not f.path.is_empty() and camp.is_visible(int(f.path[0])):
			var a := P(f.node)
			var b := P(f.path[0])
			var dir := (b - a).normalized()
			var m := a + (b - a) * 0.55
			var nrm := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([m + dir * 8.0, m - dir * 4.0 + nrm * 6.0, m - dir * 4.0 - nrm * 6.0]), col)
	# you
	var pp := P(camp.player.node)
	draw_arc(pp, 30.0, 0, TAU, 40, Color(1, 1, 1, 0.9), 2.0, true)
	draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -44), pp + Vector2(7, -34), pp + Vector2(-7, -34)]), GOLD)
