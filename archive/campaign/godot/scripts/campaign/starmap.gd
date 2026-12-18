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
var arrive := Vector2(0.5, 0.81)   # chosen drop-out point as fractions of the sector's width and length
var reserve_arrive := Vector2(0.5, 0.62)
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
	func _draw() -> void:
		var c = view.camp
		draw_rect(Rect2(Vector2.ZERO, size), Color("#061214"))
		for i in 9:
			var x := size.x * i / 8.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.12, 0.83, 0.78, 0.08), 1.0)
		for i in 9:
			var y := size.y * i / 8.0
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.12, 0.83, 0.78, 0.08), 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.83, 0.78, 0.6), false, 1.0)
		var font: Font = UI.mono
		draw_string(font, Vector2(4, size.y - 4), "your side", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.31, 0.7, 1, 0.8))
		draw_string(font, Vector2(size.x - 60, size.y - 4), "enemy side", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 0.3, 0.35, 0.8))
		if c == null:
			return
		var n: Dictionary = c.nodes[view.sel]
		if c.is_known(view.sel):
			var ks := {"blue": 0, "red": 0}
			for st in n.structs:
				var side: String = "red" if st.get("team", n.owner) == "enemy" else "blue"
				var wp: Vector2
				if st.id == "flagship":
					wp = Vector2(DB.CX, 88.0)
				else:
					var sl: Array = Sim.SLOTS[Sim.CAMP_SLOTS[ks[side] % Sim.CAMP_SLOTS.size()]]
					var yb: float = L() - (DB.H0 - float(sl[1]))
					wp = Vector2(float(sl[0]) / DB.W0 * Wd(), yb if side == "blue" else L() - yb)
					ks[side] += 1
				draw_rect(Rect2(m(wp) - Vector2(3, 3), Vector2(6, 6)), Color("#ffe27a") if st.id == "flagship" else (Color("#ff4d5a") if side == "red" else Color("#4fb3ff")))
			if n.kind == "home":
				draw_rect(Rect2(m(Vector2(Wd() / 2.0, L() - 88.0)) - Vector2(5, 4), Vector2(10, 8)), Color("#4fb3ff"))
			for team2 in ["ally", "enemy"]:
				var cnt := 0
				for f in c.ships_at(team2, view.sel):
					cnt += f.ships.size()
				for j in mini(cnt, 8):
					var wp2 := Vector2(Wd() / 2.0 + (j - mini(cnt, 8) / 2.0) * 50.0, L() * (0.72 if team2 == "ally" else 0.29))
					var q := m(wp2)
					var fc := Color("#4fb3ff") if team2 == "ally" else Color("#ff4d5a")
					var d := 1.0 if team2 == "ally" else -1.0
					draw_colored_polygon(PackedVector2Array([q + Vector2(4 * d, 0), q + Vector2(-3 * d, -3), q + Vector2(-3 * d, 3)]), fc)
		elif c.is_visible(view.sel):
			var contacts: Dictionary = c.sensor_contacts(view.sel)
			for spec in [[contacts.ally, Color("#4fb3ff"), 0.72], [contacts.enemy, Color("#ff4d5a"), 0.28]]:
				for i in mini(int(spec[0]), 8):
					var wp := m(Vector2(Wd() * 0.5 + float(i - int(spec[0]) / 2) * 46.0, L() * float(spec[2])))
					draw_colored_polygon(PackedVector2Array([wp + Vector2(0, -4), wp + Vector2(4, 3), wp + Vector2(-4, 3)]), spec[1])
		else:
			draw_string(font, Vector2(0, size.y * 0.5), "unexplored", HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Color(0.6, 0.7, 0.72))
		if c.can_jump(view.sel):
			var a := m(view.arrive_world())
			draw_arc(a, 9.0, 0, TAU, 20, Color("#ffe27a"), 1.4, true)
			draw_colored_polygon(PackedVector2Array([a + Vector2(0, -5), a + Vector2(4, 0), a + Vector2(0, 5), a + Vector2(-4, 0)]), Color("#ffe27a"))
			draw_string(font, a + Vector2(-30, -12), "ARRIVAL", HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color("#ffe27a"))
			if not c.reserve_squad.is_empty():
				var reserve_pos := m(view.reserve_arrive_world())
				draw_arc(reserve_pos, 8.0, 0, TAU, 20, Color("#5be08a"), 1.6, true)
				draw_colored_polygon(PackedVector2Array([reserve_pos + Vector2(0, -4), reserve_pos + Vector2(4, 0), reserve_pos + Vector2(0, 4), reserve_pos + Vector2(-4, 0)]), Color("#5be08a"))
				draw_string(font, reserve_pos + Vector2(-34, 15), "RESERVE", HORIZONTAL_ALIGNMENT_CENTER, 68, 8, Color("#5be08a"))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))

func setup(c: Campaign) -> void:
	camp = c
	sel = camp.player.node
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
	picker.custom_minimum_size = Vector2(168, 168)
	picker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picker.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(picker)
	reserve_b = UI.button("Move reserve arrival", func():
		reserve_mode = not reserve_mode
		refresh(), 36)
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
	legend_l = UI.label("Blue: allied · Red: enemy · Gold: unclaimed · Dark ?: outside sensor range\nOne-hop sensors show fleet contacts only in unexplored sectors\nSquares: structures (gold = flagship)\nArrows: fleet routes and next movement\nPulsing ring: under siege\nWhite ring: you are here; teal rings: one jump away\nEach jump or wait is one turn: shipyards build, fleets move, other battles resolve.", 11, UI.FG)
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
		var target_name: String = camp.nodes[m.target].name if camp.is_known(int(m.target)) else "Uncharted sector"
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
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	for st in n.structs:
		var side: String = "red" if st.get("team", n.owner) == Campaign.TEAM_ENEMY else "blue"
		if st.id == "flagship":
			flow.add_child(_ic("st:citadel:%s" % side, 34, "Command station"))
		elif DB.stations.has(st.id):
			flow.add_child(_ic("st:%s:%s" % [st.id, side], 30, Campaign.CAMP_NAMES.get(st.id, DB.stations[st.id].name)))
	if flow.get_child_count() > 0:
		info_box.add_child(flow)
	var labels := {
		Campaign.TEAM_ALLY: ["Allied", ALLY, "blue"],
		Campaign.TEAM_ENEMY: ["Enemy", ENEMY, "red"],
		Campaign.TEAM_PIRATE: ["Pirate", DB.TEAMS.pirate.t, "red"],
		Campaign.TEAM_OLD: ["Old One", DB.TEAMS.old.t, "red"]
	}
	for team in [Campaign.TEAM_ALLY, Campaign.TEAM_ENEMY, Campaign.TEAM_PIRATE, Campaign.TEAM_OLD]:
		for f in camp.ships_at(team, sel):
			var meta: Array = labels[team]
			var h := UI.hbox(4)
			h.add_child(_gl("fleet", meta[1], "%d" % f.ships.size(), "%s fleet" % meta[0]))
			var seen := {}
			for sh in f.ships:
				if not seen.has(sh.id) and seen.size() < 4 and DB.ships.has(sh.id):
					seen[sh.id] = true
					h.add_child(_ic("ship:%s:%s" % [sh.id, meta[2]], 22, DB.ships[sh.id].name))
			info_box.add_child(h)
			var detail := UI.label(camp.intent_text(f), 10, Color(meta[1], 0.9), UI.mono)
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info_box.add_child(detail)
	if not n.queue.is_empty():
		var q: Dictionary = n.queue[0]
		var hq := UI.hbox(4)
		hq.add_child(_ic("ship:%s:blue" % q.ship, 24, "In the shipyard: " + DB.ships[q.ship].name + (" (yours)" if q.for == "player" else "")))
		hq.add_child(UI.label("%dt" % q.left, 12, Color("#ffc861") if q.for == "player" else UI.MUTED, UI.mono))
		info_box.add_child(hq)
	if n.siege > 0:
		info_box.add_child(UI.label("UNDER SIEGE", 12, Color(1, 0.55, 0.2), UI.mono))
	var res := UI.hbox(10)
	res.add_child(UI.label("T%d" % camp.turn, 13, TEAL, UI.mono))
	res.add_child(_gl("scrap", UI.ORE, "%d" % camp.credits, "Scrap"))
	res.add_child(_gl("tech", Color("#6dff9e"), "%d" % camp.tech, "Tech"))
	res.add_child(_gl("fleet", UI.BLUE_L, "%d" % camp.player.wing.size(), "Your wingmen"))
	info_box.add_child(res)

func P(id: int) -> Vector2:
	var p: Vector2 = camp.nodes[id].pos
	var u := (p - _box.position) / Vector2(maxf(_box.size.x, 1.0), maxf(_box.size.y, 1.0))
	return MAP.position + Vector2(60, 60) + u * (MAP.size - Vector2(120, 120))

func refresh() -> void:
	if camp == null or title_l == null:
		return
	var n: Dictionary = camp.nodes[sel]
	var known: bool = camp.is_known(sel)
	var visible_to_sensors: bool = camp.is_visible(sel)
	title_l.text = n.name + ("  (you are here)" if sel == camp.player.node else "") if known else ("Sensor contact" if visible_to_sensors else "Uncharted sector")
	reserve_b.visible = not camp.reserve_squad.is_empty()
	reserve_b.disabled = not camp.can_jump(sel)
	reserve_b.text = "Move reserve arrival" if not reserve_mode else "Tap sector preview to set reserve drop"
	if not known:
		if visible_to_sensors:
			var contacts: Dictionary = camp.sensor_contacts(sel)
			info_l.text = "One-hop sensor contacts · %d allied / %d hostile ships" % [int(contacts.ally), int(contacts.enemy)]
		else:
			info_l.text = "Unexplored" + (" · enemy capital" if sel == camp.capital else "")
		for ch in info_box.get_children():
			ch.queue_free()
		_missions_list()
		warp_b.disabled = not camp.can_jump(sel)
		warp_b.text = "Warp into unknown sector" if camp.can_jump(sel) else "Out of range"
		log_l.text = "\n".join(camp.log_lines.slice(maxi(0, camp.log_lines.size() - 4)))
		picker.queue_redraw()
		queue_redraw()
		return
	var patrol: bool = n.owner == "neutral" and camp.hostile_at(n.id) > 0
	info_l.text = "%s · %s" % [Campaign.KIND_NAMES.get(n.kind, n.kind), "Patrol" if patrol else {"ally": "Allied", "enemy": "Hostile", "neutral": "Open"}[n.owner]]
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
				reserve_arrive = Vector2(0.5, 0.62)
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
		reserve_arrive = Vector2(0.5, 0.62)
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

## Draw one compact, persistent hull marker per ship in a strategic fleet.
## Unknown hostile compositions remain generic until sensors/intelligence identify them.
func _draw_fleet_token(f: Dictionary, anchor: Vector2, col: Color, show_composition: bool) -> void:
	var count: int = f.ships.size()
	if count <= 0:
		return
	var columns: int = mini(5, count)
	var rows: int = ceili(float(count) / float(columns))
	var cell := 10.0
	var panel_size := Vector2(columns * cell + 4.0, rows * cell + 4.0)
	var panel := Rect2(anchor - panel_size * 0.5, panel_size)
	draw_rect(panel, Color(0.012, 0.022, 0.035, 0.94))
	draw_rect(panel, Color(col, 0.92), false, 1.0)
	var facing := PI if f.team == Campaign.TEAM_ENEMY else 0.0
	if not f.path.is_empty():
		var travel := P(f.path[0]) - P(f.node)
		if travel.length_squared() > 0.01:
			facing = travel.angle() + PI / 2.0
	var sprite_team := "red" if f.team == Campaign.TEAM_ENEMY else ("pirate" if f.team == Campaign.TEAM_PIRATE else ("old" if f.team == Campaign.TEAM_OLD else "blue"))
	for i in count:
		var unit_pos := panel.position + Vector2(2.0 + (i % columns + 0.5) * cell, 2.0 + (int(i / columns) + 0.5) * cell)
		var sid: String = str(f.ships[i].get("id", ""))
		var key := "ship:%s:%s" % [sid, sprite_team]
		if show_composition and Art.has(key):
			draw_set_transform(unit_pos, facing)
			Art.draw(self, key, 0.105, Color(1, 1, 1, 0.98))
			draw_set_transform(Vector2.ZERO)
		else:
			var mark := PackedVector2Array([unit_pos + Vector2(0, -3.7), unit_pos + Vector2(3.0, 2.6), unit_pos + Vector2(-3.0, 2.6)])
			draw_colored_polygon(mark, col)

func _draw_route_arrow(a: Vector2, b: Vector2, col: Color) -> void:
	var direction := (b - a).normalized()
	if direction.length_squared() < 0.01:
		return
	var center := a.lerp(b, 0.72)
	var normal := Vector2(-direction.y, direction.x)
	draw_colored_polygon(PackedVector2Array([
		center + direction * 5.0,
		center - direction * 4.0 + normal * 3.5,
		center - direction * 4.0 - normal * 3.5
	]), Color(col, 0.95))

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
			if l > n.id and (camp.is_known(n.id) or camp.is_known(l) or camp.is_visible(n.id) or camp.is_visible(l)):
				var both: bool = (camp.is_known(n.id) or camp.is_visible(n.id)) and (camp.is_known(l) or camp.is_visible(l))
				_dotted(P(n.id), P(l), Color(0.6, 0.75, 0.78, 0.45 if both else 0.15))
	var font: Font = UI.mono
	# nodes
	for n in camp.nodes:
		var p := P(n.id)
		if not camp.is_known(n.id):
			# fog of war: a dark marker, nothing else (the capital's position is known from intelligence)
			var cap: bool = n.id == camp.capital
			draw_circle(p, 20.0 if cap else 11.0, Color(0.12, 0.16, 0.18, 0.9))
			draw_arc(p, 20.0 if cap else 11.0, 0, TAU, 24, Color(ENEMY, 0.6) if cap else Color(0.4, 0.5, 0.52, 0.5), 1.4, true)
			draw_string(font, p + Vector2(-40, 5), "?", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(0.6, 0.7, 0.72))
			if camp.is_visible(n.id):
				var contacts: Dictionary = camp.sensor_contacts(n.id)
				var ally_count: int = int(contacts.ally)
				var enemy_count: int = int(contacts.enemy)
				if ally_count + enemy_count > 0:
					if ally_count > 0:
						draw_circle(p + Vector2(-5, 0), 3.2, ALLY)
					if enemy_count > 0:
						draw_circle(p + Vector2(5, 0), 3.2, ENEMY)
					draw_string(font, p + Vector2(-30, 23), "%d / %d ships" % [ally_count, enemy_count],
						HORIZONTAL_ALIGNMENT_CENTER, 60, 8, Color("#dbe9ea"))
			if cap:
				draw_string(font, p + Vector2(-70, -30), "ENEMY CAPITAL", HORIZONTAL_ALIGNMENT_CENTER, 140, 11, Color(ENEMY, 0.8))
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
			if m.kind == "recon" and camp.visited.has(id):
				continue
			var q := P(id) + Vector2(0, -36)
			var gold := Color("#ffe27a")
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7), q + Vector2(6, 0), q + Vector2(0, 7), q + Vector2(-6, 0)]), Color(gold, 0.6 + 0.4 * sin(t * 4.0)))
	# fleets and their next move
	# threats you always see: the Nemesis, Old Ones and terror rifts
	for n in camp.nodes:
		if n.get("rift", false):
			var rp := P(n.id)
			var rc := DB.TEAMS.old.t
			draw_arc(rp, 26.0 + 3.0 * sin(t * 3.0), 0, TAU, 32, Color(rc, 0.9), 2.4, true)
			draw_string(font, rp + Vector2(-50, 44), "TERROR RIFT", HORIZONTAL_ALIGNMENT_CENTER, 100, 10, rc)
	for f in camp.fleets:
		if f.get("nemesis", false) or f.team == "old":
			var hp := P(f.node) + Vector2(0, 30)
			var hc: Color = ENEMY if f.team != "old" else DB.TEAMS.old.t
			draw_circle(hp, 10.0, Color(0, 0, 0, 0.7))
			draw_arc(hp, 10.0 + 2.0 * sin(t * 5.0), 0, TAU, 24, hc, 2.0, true)
			draw_string(font, hp + Vector2(-50, 24), "NEMESIS" if f.team != "old" else "OLD ONE", HORIZONTAL_ALIGNMENT_CENTER, 100, 10, hc)
			if not f.path.is_empty():
				_dotted(P(f.node), P(f.path[0]), Color(hc, 0.8))
	_lbl_seen.clear()
	var fleet_stack := {}
	for f in camp.fleets:
		var intel: bool = f.get("strategic_intel", false)
		var disclosed: bool = f.team == Campaign.TEAM_ALLY or camp.is_known(f.node) or camp.is_visible(f.node) or intel
		if not disclosed or f.get("nemesis", false) or f.team == "old":
			continue
		var col: Color = ALLY if f.team == Campaign.TEAM_ALLY else (DB.TEAMS.pirate.t if f.team == Campaign.TEAM_PIRATE else ENEMY)
		var node_pos := P(f.node)
		var stack_key := "%d:%s" % [f.node, f.team]
		var stack_i: int = int(fleet_stack.get(stack_key, 0))
		fleet_stack[stack_key] = stack_i + 1
		# Keep allied and hostile hull strips on opposite sides of the sector marker;
		# subsequent fleets get their own row/column instead of overlapping the previous marker.
		var side_x: float = -1.0 if f.team == Campaign.TEAM_ALLY else 1.0
		var stack_row: int = stack_i % 3
		var stack_col: int = int(stack_i / 3)
		var p0 := node_pos + Vector2(side_x * (60.0 + float(stack_col) * 58.0), -18.0 + float(stack_row) * 38.0)
		var composition_known: bool = f.team == Campaign.TEAM_ALLY or intel or camp.is_visible(f.node)
		_draw_fleet_token(f, p0, col, composition_known)
		draw_string(font, p0 + Vector2(0, 31), str(f.ships.size()), HORIZONTAL_ALIGNMENT_CENTER, 30, 9, col)
		# Allied plans and detected enemy operations expose their full route. Other
		# hostile fleets reveal only their next hop when the destination is known.
		var full_route: bool = f.team == Campaign.TEAM_ALLY or intel
		var route: Array = [f.node]
		route.append_array(f.path)
		var draw_steps: int = 0
		if full_route:
			draw_steps = route.size() - 1
		elif route.size() > 1 and camp.is_known(route[1]):
			draw_steps = 1
		for step in draw_steps:
			var route_start := P(route[step])
			var route_end := P(route[step + 1])
			_dotted(route_start, route_end, Color(col, 0.82 if step == 0 else 0.32))
			if step == 0:
				_draw_route_arrow(route_start, route_end, col)
		if draw_steps > 0:
			var target_pos := P(route[draw_steps])
			draw_arc(target_pos, 5.0, 0, TAU, 20, Color(col, 0.88), 1.2, true)
		if f.get("status", "") == "assembling":
			draw_arc(node_pos, 29.0 + 3.0 * sin(t * 4.0), 0, TAU, 40, Color(col, 0.95), 2.4, true)
		var intent_detail: bool = f.team == Campaign.TEAM_ALLY or intel
		var intent_key: String = camp.intent(f) if intent_detail else (
			"assemble" if f.get("status", "") == "assembling" else (
			"engaged" if f.get("status", "") == "engaged" else ("move" if not f.path.is_empty() else "hold")))
		var intent_name: String = {"assemble": "ASSEMBLING", "engaged": "IN CONTACT", "deploy": "DEPLOYING", "escort": "ESCORTING", "siege": "SIEGING", "attack": "ATTACKING", "reinforce": "REINFORCING", "retreat": "RETREATING", "move": "ADVANCING", "hunt": "HUNTING", "hold": "HOLDING"}.get(intent_key, "MOVING")
		var prefix: String = "ALLY" if f.team == Campaign.TEAM_ALLY else ("PIRATE" if f.team == Campaign.TEAM_PIRATE else "HOSTILE")
		var intent_label := "%s · %s" % [prefix, intent_name]
		var lp: Vector2 = (P(f.node) + P(f.path[0])) / 2.0 + Vector2(0, -10) if not f.path.is_empty() else node_pos + Vector2(0, 68)
		var lk := "%d>%d" % [f.node, f.path[0] if not f.path.is_empty() else -1]
		lp.y -= 17.0 * int(_lbl_seen.get(lk, 0))
		_lbl_seen[lk] = int(_lbl_seen.get(lk, 0)) + 1
		var badge_col: Color = Color("#5be08a") if f.team == Campaign.TEAM_ALLY else col
		var badge := Rect2(lp + Vector2(-55, -11), Vector2(110, 15))
		draw_rect(badge, Color("#061018", 0.92))
		draw_rect(badge, Color(badge_col, 0.8), false, 1.0)
		draw_string(font, lp + Vector2(-53, 0), intent_label, HORIZONTAL_ALIGNMENT_CENTER, 106, 8, badge_col)
	# you
	var pp := P(camp.player.node)
	draw_arc(pp, 30.0, 0, TAU, 40, Color(1, 1, 1, 0.9), 2.0, true)
	draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -44), pp + Vector2(7, -34), pp + Vector2(-7, -34)]), GOLD)
