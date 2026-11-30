extends Node2D
## Starmap view (milestone B prototype): draws the Campaign graph, fleets with their next move, sieges and
## your ship; click a node to inspect it, jump to an adjacent node (= end turn), recruit wingmen at allied
## shipyards, build structures at allied nodes.

const ALLY := Color("#4fb3ff")
const ENEMY := Color("#ff5d4d")
const NEUTRAL := Color("#8a94a3")
const GOLD := Color("#ffc861")
const MAP := Rect2(36, 86, 870, 600)

var camp: Campaign
var sel := -1
var t := 0.0
var stars: Array = []
var ui: CanvasLayer
var top_l: Label
var title_l: Label
var info_l: Label
var acts: VBoxContainer
var log_l: Label
var toast_l: Label
var over_panel: PanelContainer
var over_l: Label
var _toast_t := 0.0
var _box := Rect2()

func _ready() -> void:
	UI.init()
	new_run()
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 160:
		stars.append([Vector2(r.randf() * 1400, r.randf() * 800), r.randf_range(0.5, 1.6), r.randf_range(0.15, 0.6)])
	_build_ui()
	_refresh()

func new_run() -> void:
	camp = Campaign.new()
	sel = camp.player.node
	_fit_box()
	if over_panel != null:
		over_panel.visible = false
		_refresh()

func _fit_box() -> void:
	var r := Rect2(camp.nodes[0].pos, Vector2.ZERO)
	for n in camp.nodes:
		r = r.expand(n.pos)
	_box = r

func P(id: int) -> Vector2:
	var p: Vector2 = camp.nodes[id].pos
	var u := (p - _box.position) / Vector2(maxf(_box.size.x, 1.0), maxf(_box.size.y, 1.0))
	return MAP.position + Vector2(40, 40) + u * (MAP.size - Vector2(80, 80))

# ------------------------------------------------------------------ UI
func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.theme = UI.theme
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	var topbar := PanelContainer.new()
	topbar.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.9), UI.LINE, 10))
	topbar.position = Vector2(12, 12)
	topbar.size = Vector2(894, 56)
	var th := UI.hbox(12)
	top_l = UI.label("", 15, UI.FG, UI.mono)
	top_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(top_l)
	var menu_b := UI.button("Menu", func(): get_tree().change_scene_to_file("res://scenes/main.tscn"), 40)
	th.add_child(menu_b)
	topbar.add_child(th)
	root.add_child(topbar)
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.94), UI.LINE, 12))
	side.position = Vector2(918, 12)
	side.size = Vector2(350, 696)
	var sv := UI.vbox(8)
	title_l = UI.label("", 20, UI.FG, UI.display_bold)
	sv.add_child(title_l)
	info_l = UI.label("", 12, UI.MUTED)
	info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(info_l)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 250)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	acts = UI.vbox(6)
	acts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(acts)
	sv.add_child(sc)
	sv.add_child(UI.label("LOG", 11, UI.ACCENT, UI.mono))
	log_l = UI.label("", 11, UI.FG)
	log_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(log_l)
	side.add_child(sv)
	root.add_child(side)
	toast_l = UI.label("", 15, UI.FG, UI.display_bold)
	toast_l.position = Vector2(40, 690)
	root.add_child(toast_l)
	over_panel = PanelContainer.new()
	over_panel.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.97), UI.ACCENT, 16))
	over_panel.position = Vector2(270, 250)
	over_panel.size = Vector2(380, 200)
	var ov := UI.vbox(12)
	over_l = UI.label("", 22, UI.FG, UI.display_bold)
	over_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov.add_child(over_l)
	ov.add_child(UI.accent_button("New run", func(): new_run()))
	ov.add_child(UI.button("Main menu", func(): get_tree().change_scene_to_file("res://scenes/main.tscn")))
	over_panel.add_child(ov)
	over_panel.visible = false
	root.add_child(over_panel)

func _toast(s: String) -> void:
	toast_l.text = s
	_toast_t = 3.0

func _act(text: String, cb: Callable, enabled := true) -> void:
	var b := UI.button(text, cb, 38)
	b.disabled = not enabled
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acts.add_child(b)

func _refresh() -> void:
	var wing: Array = []
	for w in camp.player.wing:
		wing.append(DB.ships[w.id].name)
	top_l.text = "Turn %d   Credits %d   Hull %d%%   Wingmen %d%s" % [camp.turn, camp.credits, roundi(camp.player.hp / Campaign.CAPTAIN_HP * 100.0),
		wing.size(), (": " + ", ".join(wing)) if wing.size() > 0 and wing.size() <= 4 else ""]
	var n: Dictionary = camp.nodes[sel]
	title_l.text = n.name
	var lines: Array = []
	lines.append("%s · %s" % [Campaign.KIND_NAMES.get(n.kind, n.kind), {"ally": "Allied", "enemy": "Enemy", "neutral": "Unclaimed"}[n.owner]])
	if not n.structs.is_empty():
		var st: Array = []
		for s in n.structs:
			st.append(("Flagship" if s.id == "flagship" else DB.stations[s.id].name))
		lines.append("Structures: " + ", ".join(st))
	for team in ["ally", "enemy"]:
		for f in camp.ships_at(team, sel):
			var names: Array = []
			for s in f.ships:
				names.append(DB.ships[s.id].name)
			var where := ""
			if not f.path.is_empty():
				where = " → %s" % camp.node_name(f.path[0]) + (" (goal %s)" % camp.node_name(f.goal) if f.goal >= 0 and f.goal != f.path[0] else "")
			lines.append("%s %s: %s%s" % ["Allied" if team == "ally" else "Enemy", "garrison" if f.garrison else "fleet", ", ".join(names), where])
	if not n.queue.is_empty():
		var q: Dictionary = n.queue[0]
		lines.append("Building: %s, %d turn%s left%s" % [DB.ships[q.ship].name, q.left, "" if q.left == 1 else "s", " (yours)" if q.for == "player" else ""])
	if n.siege > 0:
		lines.append("UNDER SIEGE")
	info_l.text = "\n".join(lines)
	for c in acts.get_children():
		c.queue_free()
	if camp.over == "":
		var here: bool = sel == camp.player.node
		if not here:
			_act("Jump here (ends turn)", func(): _do(func(): camp.jump(sel)), camp.can_jump(sel))
		else:
			_act("Hold position (ends turn)", func(): _do(func(): camp.wait()))
			if n.owner == "ally":
				for sid in camp.dock_builds(n):
					_act("Recruit %s · %d cr · %d turn%s" % [DB.ships[sid].name, DB.COST.get(sid, 150), Campaign.build_turns(sid), "" if Campaign.build_turns(sid) == 1 else "s"],
						func(): _try(camp.recruit(sid)), camp.credits >= DB.COST.get(sid, 150))
				for sid in ["lightdock", "heavydock", "defense", "artillery", "miningdock"]:
					var cost: int = DB.COST.get(sid, 250) if typeof(DB.COST.get(sid, 250)) != TYPE_STRING else 250
					_act("Build %s · %d cr" % [DB.stations[sid].name, cost], func(): _try(camp.build(sid)), camp.credits >= cost)
	var ll: Array = camp.log_lines.slice(maxi(0, camp.log_lines.size() - 9))
	log_l.text = "\n".join(ll)
	if camp.over != "":
		over_l.text = ("Victory! The enemy capital is broken in %d turns." % camp.turn) if camp.over == "win" else ("Your ship was destroyed. Run over." if camp.lost_by == "captain" else "Your home has fallen. Run over.")
		over_panel.visible = true
	queue_redraw()

func _do(fn: Callable) -> void:
	fn.call()
	_refresh()

func _try(msg: String) -> void:
	if msg != "":
		_toast(msg)
		Audio.ui("error")
	else:
		Audio.ui("build")
	_refresh()

# ------------------------------------------------------------------ input
func _unhandled_input(ev: InputEvent) -> void:
	var p := Vector2.INF
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		p = ev.position
	elif ev is InputEventScreenTouch and ev.pressed:
		p = ev.position
	if p == Vector2.INF:
		return
	p = get_viewport().get_canvas_transform().affine_inverse() * p
	for n in camp.nodes:
		if P(n.id).distance_to(p) < 26.0:
			if sel == n.id and camp.can_jump(n.id):
				camp.jump(n.id)    # double-tap a neighbour to jump
			sel = n.id
			Audio.ui("tap")
			_refresh()
			return

func _process(dt: float) -> void:
	t += dt
	_toast_t -= dt
	if _toast_t <= 0.0:
		toast_l.text = ""
	queue_redraw()

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	draw_rect(Rect2(-100, -100, 1600, 1000), Color("#04060b"))
	for s in stars:
		draw_circle(s[0], s[1], Color(0.8, 0.85, 1.0, s[2]))
	var font: Font = UI.mono
	# lanes
	for n in camp.nodes:
		for l in n.links:
			if l > n.id:
				draw_line(P(n.id), P(l), Color(0.55, 0.62, 0.72, 0.28), 2.0, true)
	# reachable from your ship
	for l in camp.nodes[camp.player.node].links:
		draw_arc(P(l), 27.0, t * 0.6, t * 0.6 + TAU * 0.85, 40, Color(GOLD, 0.45), 1.4, true)
	# intent arrows
	for f in camp.fleets:
		if f.path.is_empty():
			continue
		var col: Color = ALLY if f.team == "ally" else ENEMY
		var a := P(f.node)
		var b := P(f.path[0])
		var dir := (b - a).normalized()
		var s := a + dir * 26.0
		var e := b - dir * 30.0
		draw_line(s, e, Color(col, 0.85), 2.6, true)
		var nrm := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([e + dir * 9.0, e - nrm * 6.0, e + nrm * 6.0]), Color(col, 0.9))
	# nodes
	for n in camp.nodes:
		var p := P(n.id)
		var col: Color = ALLY if n.owner == "ally" else (ENEMY if n.owner == "enemy" else NEUTRAL)
		var r := 30.0 if n.kind == "capital" or n.kind == "home" else 21.0
		if n.siege > 0:
			draw_arc(p, r + 9.0, 0, TAU, 40, Color(1, 0.6, 0.25, 0.45 + 0.35 * sin(t * 6.0)), 3.0, true)
		draw_circle(p, r, Color(col.darkened(0.7), 0.95))
		draw_arc(p, r, 0, TAU, 40, col, 2.2, true)
		if n.kind == "nebula":
			draw_circle(p, r * 0.7, Color(0.6, 0.4, 0.9, 0.35))
		elif n.kind == "resource":
			for k in 3:
				draw_circle(p + Vector2(cos(k * 2.1) * 7, sin(k * 2.1) * 7), 3.2, Color("#ffb347"))
		elif n.kind == "derelict":
			draw_arc(p, r * 0.5, 0.4, 2.6, 12, Color(0.8, 0.82, 0.86), 2.0)
			draw_arc(p, r * 0.5, 3.4, 5.6, 12, Color(0.8, 0.82, 0.86), 2.0)
		# structure pips
		for k in n.structs.size():
			var sid: String = n.structs[k].id
			var q := p + Vector2((k - (n.structs.size() - 1) / 2.0) * 9.0, r + 9.0)
			var pc: Color = col.lightened(0.3) if sid != "flagship" else GOLD
			draw_rect(Rect2(q - Vector2(3.5, 3.5), Vector2(7, 7)), pc)
		if not n.queue.is_empty():
			var qq: Dictionary = n.queue[0]
			var total := float(Campaign.build_turns(qq.ship))
			draw_arc(p, r - 5.0, -PI / 2, -PI / 2 + TAU * (1.0 - qq.left / total), 30, Color(1, 1, 1, 0.55), 2.0, true)
		var label: String = n.name + ("  HOME" if n.kind == "home" else ("  CAPITAL" if n.kind == "capital" else ""))
		draw_string(font, p + Vector2(-60, -r - 10), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(0.85, 0.88, 0.93))
		if n.id == sel:
			draw_arc(p, r + 4.0, 0, TAU, 40, Color(1, 1, 1, 0.9), 1.6, true)
	# fleets: chevrons with ship counts (allied upper-left, enemy upper-right)
	for f in camp.fleets:
		var col: Color = ALLY if f.team == "ally" else ENEMY
		var p := P(f.node) + (Vector2(-34, -6) if f.team == "ally" else Vector2(34, -6))
		var same: Array = camp.fleets.filter(func(g): return g.team == f.team and g.node == f.node)
		p.y += same.find(f) * 16.0
		var fwd := 1.0 if f.team == "ally" else -1.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(8 * fwd, 0), p + Vector2(-6 * fwd, -6), p + Vector2(-3 * fwd, 0), p + Vector2(-6 * fwd, 6)]), col)
		draw_string(font, p + Vector2(-8 if f.team == "ally" else 10, 18), str(f.ships.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	# your ship
	var pp := P(camp.player.node) + Vector2(0, -2)
	var dia := PackedVector2Array([pp + Vector2(0, -10), pp + Vector2(8, 0), pp + Vector2(0, 10), pp + Vector2(-8, 0)])
	draw_colored_polygon(dia, GOLD)
	draw_arc(pp, 14.0, 0, TAU, 24, Color(GOLD, 0.6), 1.4, true)
	# legend
	draw_string(font, Vector2(MAP.position.x, MAP.end.y + 4), "Click a node to inspect · click a gold-ringed neighbour twice (or Jump) to move · arrows = next move", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.65, 0.72))
