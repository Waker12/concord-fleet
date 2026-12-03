class_name World
extends Node2D
## Draws the battle and owns the camera and battlefield input.
## Landscape on every platform: the camera is rotated so the lane runs left (you) to right
## (enemy) and you see far more of it. All drawing happens in a handful of layers, each one _draw pass per frame.

signal tapped(world_pos: Vector2)
signal place_moved
signal long_pressed(world_pos: Vector2)

class Layer extends Node2D:
	var fn: Callable
	var last_draw_ms := 0.0
	var peak_draw_ms := 0.0
	func _draw() -> void:
		var started := Time.get_ticks_usec()
		fn.call(self)
		last_draw_ms = float(Time.get_ticks_usec() - started) / 1000.0
		peak_draw_ms = maxf(peak_draw_ms, last_draw_ms)

var sim: Sim
var cam: Camera2D
var zoom_k = 1.0                  # player zoom multiplier (DB.ZMIN..DB.ZMAX)
var base_zoom = 1.0
var cam_goal = Vector2.INF
var hover := {}                    # interactable under the mouse: {pos, r, col, txt}
var backdrop := {"planet": "Neptune", "tint": Color(0.2, 0.3, 0.7), "sun": 0.35}
var follow_on := true          # camera follows the player's ship
var manual_t := 0.0            # seconds left before following resumes after the player pans
var cam_vel = Vector2.ZERO
var layers: Array[Layer] = []
var view = Rect2()
var time = 0.0
var font: Font
var _sorted_cache: Array = []
var _sort_refresh_t := 0.0

# input state
var _touches = {}
var _pinch_d = 0.0
var _pinch_c = Vector2.ZERO
var _drag = {}
var _mouse_pan = false
var _hover = Vector2.ZERO

func _ready() -> void:
	cam = Camera2D.new()
	cam.ignore_rotation = false
	add_child(cam)
	cam.make_current()
	var add = CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for spec in [["bg", null], ["ground", null], ["under", null], ["engines", add], ["ships", null], ["turrets", null], ["glow", add], ["over", add], ["top", null]]:
		var l = Layer.new()
		l.name = spec[0]
		l.fn = Callable(self, "_draw_" + spec[0])
		if spec[1] != null:
			l.material = spec[1]
		if spec[0] == "turrets":
			l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(l)
		layers.append(l)
	font = load("res://assets/fonts/IBMPlexMono-Medium.ttf")
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()

## Sector look by name (real solar-system body): planet, nebula tint, how strong the sun is out here.
func set_backdrop(body: String) -> void:
	var zone := 0
	var zones := [["Earth", "Luna", "Mars", "Phobos", "Deimos"], ["Ceres", "Vesta", "Pallas", "Hygiea", "Psyche"],
		["Jupiter", "Io", "Europa", "Ganymede", "Callisto"], ["Saturn", "Titan", "Enceladus", "Rhea", "Iapetus", "Mimas"],
		["Uranus", "Titania", "Oberon", "Miranda", "Neptune", "Triton"], ["Pluto", "Eris", "Sedna", "Makemake"]]
	for i in zones.size():
		if zones[i].has(body):
			zone = i
	var tints := [Color(0.2, 0.45, 0.8), Color(0.55, 0.45, 0.25), Color(0.7, 0.42, 0.2), Color(0.65, 0.55, 0.3), Color(0.2, 0.6, 0.7), Color(0.4, 0.2, 0.6)]
	var suns := [1.0, 0.75, 0.55, 0.42, 0.3, 0.18]
	backdrop = {"planet": body if PlanetPainter.LOOKS.has(body) else "Neptune", "tint": tints[zone], "sun": suns[zone]}

## CPU time spent in each actual battle render layer, in milliseconds.
func draw_timing_snapshot() -> Dictionary:
	var result: Dictionary = {}
	for layer in layers:
		result[layer.name] = {"last_ms": layer.last_draw_ms, "peak_ms": layer.peak_draw_ms}
	return result

func start(s: Sim) -> void:
	sim = s
	sim.fx.font = font
	zoom_k = 1.0
	_on_resize()
	tutorial_waypoint.clear()
	cam.position = Vector2(DB.CX, DB.H - _half_view().y)
	cam_goal = Vector2.INF
	_clamp()

# ------------------------------------------------------------------ camera
func _on_resize() -> void:
	var vs = get_viewport_rect().size
	cam.rotation = -PI / 2
	# The camera is quarter-turned: world X maps to screen height, world Y to width.
	base_zoom = maxf(vs.y / maxf(600.0, DB.W), vs.x / maxf(600.0, DB.H))
	zoom_k = maxf(zoom_k, DB.ZMIN)
	_apply_zoom()

func _apply_zoom() -> void:
	cam.zoom = Vector2.ONE * base_zoom * zoom_k
	if sim != null:
		_clamp()

## Half of the visible world area along world axes (x = across the lane, y = along it).
func _half_view() -> Vector2:
	var vs = get_viewport_rect().size / (base_zoom * zoom_k)
	return Vector2(vs.y, vs.x) / 2.0

func _clamp() -> void:
	var h = _half_view()
	# Keep the complete visible camera rectangle inside the playable map.
	# If the viewport exceeds an axis, centre it instead of allowing overscroll.
	if h.x * 2.0 >= DB.W:
		cam.position.x = DB.CX
	else:
		cam.position.x = clampf(cam.position.x, h.x, DB.W - h.x)
	if h.y * 2.0 >= DB.H:
		cam.position.y = DB.H / 2.0
	else:
		cam.position.y = clampf(cam.position.y, h.y, DB.H - h.y)

func zoom_at(f: float, screen_p: Vector2) -> void:
	var before = screen_to_world(screen_p)
	zoom_k = clampf(zoom_k * f, DB.ZMIN, DB.ZMAX)
	_apply_zoom()
	var after = screen_to_world(screen_p)
	cam.position += before - after
	cam_goal = Vector2.INF
	_clamp()

func zoom_step(f: float) -> void:
	zoom_at(f, get_viewport_rect().size / 2.0)

func screen_to_world(p: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * p

func world_to_screen(p: Vector2) -> Vector2:
	return get_canvas_transform() * p

## Screen-space drag delta to world delta.
func screen_delta_to_world(d: Vector2) -> Vector2:
	return (d / (base_zoom * zoom_k)).rotated(cam.rotation)

func focus(p: Vector2) -> void:
	cam_goal = p
	cam_vel = Vector2.ZERO

func focus_brief(p: Vector2, hold := 4.0) -> void:
	cam_goal = p
	cam_vel = Vector2.ZERO
	manual_t = maxf(manual_t, hold)

func set_tutorial_waypoint(p: Vector2, label: String, kind := "relay") -> void:
	tutorial_waypoint = {"pos": p, "label": label, "kind": kind}
	focus_brief(p, 4.0)

func clear_tutorial_waypoint() -> void:
	tutorial_waypoint.clear()

var _last_cine := -99.0
var tutorial_waypoint: Dictionary = {}
## Big moment somewhere on the map: pan there for a few seconds, then go back to following your ship.
func cine(p: Vector2, hold := 2.6) -> void:
	if not Settings.cam_pans or time - _last_cine < 8.0:
		return
	_last_cine = time
	cam_goal = p
	manual_t = hold

func focus_front() -> void:
	var gap: float = sim.F.red.ay - sim.F.blue.ay
	var y: float = sim.front if absf(gap) < 480 else sim.F.blue.ay - 120.0
	focus(Vector2(DB.CX, y))

func view_rect() -> Rect2:
	var vs = get_viewport_rect().size
	var inv = get_canvas_transform().affine_inverse()
	var r = Rect2(inv * Vector2.ZERO, Vector2.ZERO)
	for c in [Vector2(vs.x, 0), vs, Vector2(0, vs.y)]:
		r = r.expand(inv * c)
	return r

func _process(dt: float) -> void:
	time += dt
	_sort_refresh_t -= dt
	if sim == null:
		return
	manual_t = maxf(0.0, manual_t - dt)
	if follow_on and manual_t <= 0.0 and cam_goal == Vector2.INF and sim.captain != null and sim.captain.alive:
		var lead: Vector2 = sim.captain.vel * 0.6 + Vector2(0, -60)
		cam.position += (sim.captain.pos + lead - cam.position) * minf(1.0, dt * 2.2)
		_clamp()
	if cam_goal != Vector2.INF:
		cam.position += (cam_goal - cam.position) * minf(1.0, dt * 3.5)
		if cam.position.distance_to(cam_goal) < 1.0:
			cam_goal = Vector2.INF
		_clamp()
	elif _drag.is_empty() and not _mouse_pan:
		cam.position += cam_vel * dt
		cam_vel *= pow(0.03, dt)
		_keyboard_and_edge_pan(dt)
		_clamp()
	cam.offset = sim.fx.shake_offset() if Settings.screen_shake else Vector2.ZERO
	view = view_rect()
	sim.fx.view = view
	sim.fx.shake_enabled = Settings.screen_shake
	for l in layers:
		l.queue_redraw()

func _keyboard_and_edge_pan(dt: float) -> void:
	var dir = Vector2.ZERO
	if Input.is_action_pressed("pan_left"): dir.x -= 1
	if Input.is_action_pressed("pan_right"): dir.x += 1
	if Input.is_action_pressed("pan_up"): dir.y -= 1
	if Input.is_action_pressed("pan_down"): dir.y += 1
	if Settings.edge_pan and Settings.is_desktop() and get_window().has_focus() and not get_tree().paused:
		var m = get_viewport().get_mouse_position()
		var vs = get_viewport_rect().size
		var e = 6.0
		if m.x >= 0 and m.y >= 0 and m.x <= vs.x and m.y <= vs.y:
			if m.x < e: dir.x -= 1
			elif m.x > vs.x - e: dir.x += 1
			if m.y < e: dir.y -= 1
			elif m.y > vs.y - e: dir.y += 1
	if dir != Vector2.ZERO:
		cam_goal = Vector2.INF
		manual_t = 3.5
		cam.position += screen_delta_to_world(dir.normalized() * 900.0 * dt)

# ------------------------------------------------------------------ input
func _unhandled_input(ev: InputEvent) -> void:
	if sim == null:
		return
	if ev is InputEventScreenTouch:
		_touch(ev)
	elif ev is InputEventScreenDrag:
		_touch_drag(ev)
	elif ev is InputEventMouseButton:
		_mouse_button(ev)
	elif ev is InputEventMouseMotion:
		_mouse_motion(ev)
	elif ev is InputEventMagnifyGesture:
		zoom_at(ev.factor, ev.position)
	elif ev is InputEventPanGesture:
		cam.position += screen_delta_to_world(ev.delta * 12.0)
		_clamp()

func _touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		_touches[ev.index] = ev.position
		cam_goal = Vector2.INF
		cam_vel = Vector2.ZERO
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch_d = (ps[0] as Vector2).distance_to(ps[1])
			_pinch_c = (ps[0] + ps[1]) / 2.0
			_drag = {}
			return
		_begin_drag(ev.position)
	else:
		_touches.erase(ev.index)
		if _touches.size() < 2:
			_pinch_d = 0.0
		_end_drag(ev.position)

func _touch_drag(ev: InputEventScreenDrag) -> void:
	_touches[ev.index] = ev.position
	if _touches.size() == 2 and _pinch_d > 0:
		var ps: Array = _touches.values()
		var d = (ps[0] as Vector2).distance_to(ps[1])
		var c: Vector2 = (ps[0] + ps[1]) / 2.0
		zoom_at(d / _pinch_d, c)
		cam.position -= screen_delta_to_world(c - _pinch_c)
		_clamp()
		_pinch_d = d
		_pinch_c = c
		return
	_move_drag(ev.position, ev.velocity)

func _begin_drag(p: Vector2) -> void:
	var wp = screen_to_world(p)
	if not sim.place.is_empty() and wp.distance_to(sim.place.pos) < sim.footprint(sim.place.id) + 14:
		_drag = {"ghost": true, "off": sim.place.pos - wp, "moved": false}
		return
	_drag = {"start": p, "cam": cam.position, "moved": false, "last": p, "t": Time.get_ticks_msec()}

func _move_drag(p: Vector2, velocity := Vector2.ZERO) -> void:
	if _drag.is_empty():
		return
	if _drag.get("ghost", false):
		_drag.moved = true
		_set_ghost(screen_to_world(p) + _drag.off)
		return
	var d: Vector2 = p - _drag.start
	if d.length() > 6:
		_drag.moved = true
		manual_t = 3.5
	cam.position = _drag.cam - screen_delta_to_world(d)
	_clamp()
	if velocity != Vector2.ZERO:
		cam_vel = -screen_delta_to_world(velocity)
	_drag.last = p

func _end_drag(p: Vector2) -> void:
	if _drag.is_empty():
		return
	var was = _drag
	_drag = {}
	if was.get("ghost", false):
		return
	if not was.moved:
		cam_vel = Vector2.ZERO
		if Time.get_ticks_msec() - int(was.get("t", Time.get_ticks_msec())) > 450:
			long_pressed.emit(screen_to_world(p))   # press and hold: details
		else:
			tapped.emit(screen_to_world(p))

func _mouse_button(ev: InputEventMouseButton) -> void:
	match ev.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if ev.pressed: zoom_at(1.12, ev.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if ev.pressed: zoom_at(1.0 / 1.12, ev.position)
		MOUSE_BUTTON_LEFT:
			if ev.pressed:
				cam_goal = Vector2.INF
				cam_vel = Vector2.ZERO
				if not sim.place.is_empty():
					_set_ghost(screen_to_world(ev.position))
					_drag = {"ghost": true, "off": Vector2.ZERO, "moved": false, "click": true}
					return
				_begin_drag(ev.position)
			else:
				if _drag.get("click", false):
					_drag = {}
					tapped.emit(screen_to_world(ev.position))
					return
				_end_drag(ev.position)
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed and not sim.place.is_empty():
				sim.place = {}
				place_moved.emit()
				return
			_mouse_pan = ev.pressed
			if ev.pressed:
				cam_goal = Vector2.INF
				cam_vel = Vector2.ZERO

func _mouse_motion(ev: InputEventMouseMotion) -> void:
	_hover = ev.position
	if _mouse_pan:
		manual_t = 3.5
		cam.position -= screen_delta_to_world(ev.relative)
		_clamp()
		return
	if not _drag.is_empty():
		_move_drag(ev.position)
		return
	# PC: the placement ghost follows the mouse
	if not sim.place.is_empty() and Settings.is_desktop():
		_set_ghost(screen_to_world(ev.position))

func _set_ghost(p: Vector2) -> void:
	sim.place.pos = Vector2(clampf(p.x, 0, DB.W), clampf(p.y, 0, DB.H))
	sim.place.msg = sim.can_place("blue", sim.place.id, sim.place.pos)
	place_moved.emit()

# ------------------------------------------------------------------ drawing helpers
func _vis(p: Vector2, m := 60.0) -> bool:
	return view.grow(m).has_point(p)

## Rotation that makes world-space text and icons upright on screen (the canvas applies the
## inverse camera rotation, so an item drawn at cam.rotation ends up at 0).
func _screen_rot() -> float:
	return cam.rotation

func _draw_body(g: CanvasItem, e, s: float, alpha := 1.0) -> void:
	var bank_scale := 1.0
	if e.kind == Ent.UNIT:
		bank_scale = 1.0 - absf(e.bank) * 0.12
	g.draw_set_transform(e.pos, e.rot, Vector2(bank_scale, 1.0))
	var creature: bool = e.kind == Ent.UNIT and e.ship == "kraken"
	if creature:
		_tentacles(g, e, s, alpha)
	# Hull and every turret share the same subtle banking transform.
	Art.draw(g, e.key, s, Color(1, 1, 1, alpha))
	if e.kind == Ent.UNIT:
		_draw_hull_damage(g, e, s, alpha)
	if creature:
		var pulse: float = 0.6 + 0.4 * sin(time * 2.3 + e.id)
		for ex in [-14.0, 14.0]:
			g.draw_circle(Vector2(ex, -26.0) * s, 6.0 * s, Color(1.0, 0.35, 0.95, 0.25 * pulse * alpha))
			g.draw_circle(Vector2(ex, -26.0) * s, 2.6 * s, Color(1.0, 0.75, 1.0, pulse * alpha))
	elif e.kind == Ent.STATION:
		_station_life(g, e.sid, e.team, s, alpha, e.d)
	elif e.kind == Ent.FLAG:
		_station_life(g, "citadel", e.team, s, alpha, e.d)
		g.draw_set_transform(e.pos, e.rot, Vector2(bank_scale, 1.0))
	g.draw_set_transform(Vector2.ZERO)

## Turret atlas art is rendered separately at native pixel scale so it stays crisp beside hulls.
func _draw_turret_mounts(g: CanvasItem, e, s: float, alpha := 1.0) -> void:
	var bank_scale := 1.0 - absf(e.bank) * 0.12 if e.kind == Ent.UNIT else 1.0
	var mounts: Array = e.d.get("turrets", [])
	for i in mounts.size():
		# The original primary turret is replaced by the independent siege hardpoint.
		if e.kind == Ent.UNIT and e.def.has("siege_weapon") and i == int(e.def.siege_weapon.get("source_turret", -1)):
			continue
		var tt: Dictionary = mounts[i]
		var p: Vector2 = e.pos + Vector2(tt.x * bank_scale, tt.y).rotated(e.rot) * s
		var a: float = e.angs[i] if i < e.angs.size() else e.rot - PI / 2.0
		var st = e.ts[i] if i < e.ts.size() else null
		var rec: float = (st.r if st != null else 0.0) * tt.r * s * 0.4
		g.draw_set_transform(p, a, Vector2(bank_scale, 1.0))
		Art.draw_offset(g, "tur:%s:barrels:%s" % [tt.type, e.team], tt.r * s, Vector2(-rec, 0), Color(1, 1, 1, alpha))
		Art.draw(g, "tur:%s:top:%s" % [tt.type, e.team], tt.r * s, Color(1, 1, 1, alpha))
	g.draw_set_transform(Vector2.ZERO)

func _draw_siege_mount(g: CanvasItem, u: Ent.Unit, s: float, alpha := 1.0) -> void:
	var profile: Dictionary = Sim.SIEGE_SLOT_PROFILES.get(u.ship, {})
	if profile.is_empty():
		return
	var charge: float = clampf(u.siege_charge, 0.0, 1.0)
	var pulse: float = 0.7 + 0.3 * sin(time * 15.0 + u.id)
	var width: float = float(profile.width) * s
	var length: float = float(profile.length) * s
	var mount := Vector2(float(profile.mount_x), float(profile.mount_y))
	var p: Vector2 = u.pos + mount.rotated(u.rot) * s
	var recoil: float = u.siege_recoil * 2.2 * s
	g.draw_set_transform(p, u.rot)
	g.draw_colored_polygon(PackedVector2Array([
		Vector2(-width * 0.72, 4.0 * s), Vector2(width * 0.72, 4.0 * s),
		Vector2(width * 0.60, -length * 0.55), Vector2(width * 0.36, -length),
		Vector2(-width * 0.36, -length), Vector2(-width * 0.60, -length * 0.55)
	]), Color("#182432", alpha))
	g.draw_rect(Rect2(-width * 0.52, -length + recoil, width * 1.04, length * 0.78), Color("#354452", alpha))
	g.draw_rect(Rect2(-width * 0.30, -length + recoil, width * 0.60, length * 0.76), Color("#101a25", alpha))
	g.draw_line(Vector2(-width * 0.42, -length * 0.88 + recoil), Vector2(-width * 0.42, -length * 0.12 + recoil), Color("#718091", alpha * 0.9), maxf(1.1, width * 0.14), true)
	g.draw_line(Vector2(width * 0.42, -length * 0.88 + recoil), Vector2(width * 0.42, -length * 0.12 + recoil), Color("#718091", alpha * 0.9), maxf(1.1, width * 0.14), true)
	g.draw_line(Vector2(0, -length * 0.08 + recoil), Vector2(0, -length * (0.12 + charge * 0.78) + recoil), Color(1.0, 0.53, 0.18, alpha * (0.3 + charge * 0.7)), maxf(1.4, width * (0.18 + charge * 0.24)), true)
	g.draw_circle(Vector2(0, -length + recoil), width * (0.24 + charge * 0.26), Color("#ffac58", alpha * (0.5 + charge * 0.5) * pulse))
	if charge > 0.01:
		g.draw_circle(Vector2(0, -length + recoil), width * (0.55 + charge * 0.52), Color(1.0, 0.55, 0.18, alpha * (0.22 + charge * 0.28) * pulse))
		g.draw_arc(Vector2(0, -length * 0.48), length * 0.50, -PI * 0.5, -PI * 0.5 + TAU * charge, 32, Color("#ffd28c", alpha * (0.55 + charge * 0.4)), maxf(1.2, width * 0.13), true)
	g.draw_set_transform(Vector2.ZERO)

func _draw_turrets(g: CanvasItem) -> void:
	if sim == null:
		return
	for u in _sorted_units():
		if u.alive and u.warp_t <= 0.0 and _vis(u.pos, u.length):
			_draw_turret_mounts(g, u, u.s, _cloak_alpha(u))
			_draw_siege_mount(g, u, u.s, _cloak_alpha(u))
	for station in sim.stations:
		if station.alive and _vis(station.pos, station.length):
			_draw_turret_mounts(g, station, station.s)
	for side in sim.flag.values():
		if side.alive and _vis(side.pos, side.length):
			_draw_turret_mounts(g, side, side.s)
	g.draw_set_transform(Vector2.ZERO)

func _draw_hull_damage(g: CanvasItem, e: Ent.Unit, s: float, alpha: float) -> void:
	var hp_pct := clampf(e.hp / maxf(1.0, e.maxhp), 0.0, 1.0)
	if hp_pct >= 0.75:
		return
	if e.damage_pts.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:%d" % [e.ship, e.id])
		for part in e.d.parts:
			if e.damage_pts.size() >= 5:
				break
			if not part.has("p") or not ["H", "P", "D"].has(str(part.get("c", ""))):
				continue
			var poly := PackedVector2Array()
			for xy in part.p:
				poly.append(Vector2(xy[0], xy[1]))
			if poly.size() < 3:
				continue
			var box := Painter.box_of(poly)
			for attempt in 12:
				var q := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
				if Geometry2D.is_point_in_polygon(q, poly):
					e.damage_pts.append(q)
					break
	if e.damage_pts.is_empty():
		return
	var breach_count := 2 if hp_pct >= 0.45 else (3 if hp_pct >= 0.20 else 5)
	for i in mini(breach_count, e.damage_pts.size()):
		var q: Vector2 = e.damage_pts[i] * s
		var pulse := 0.65 + 0.35 * sin(time * 4.0 + float(i) * 2.1)
		var radius := (1.05 + float(i % 2) * 0.35) * s
		# Turn the scorch point into a torn-out hull section. The opening grows
		# with damage severity and uses a deterministic jagged outline per ship.
		var breach_radius: float = radius * (1.0 if hp_pct >= 0.45 else (1.42 if hp_pct >= 0.20 else 1.9))
		var torn_edge := PackedVector2Array()
		for edge in 9:
			var edge_angle: float = TAU * float(edge) / 9.0 + float(i) * 1.71 + float(e.id) * 0.13
			var edge_noise: float = 0.78 + 0.22 * sin(float(edge) * 8.17 + float(i) * 2.3 + float(e.id))
			torn_edge.append(q + Vector2(cos(edge_angle), sin(edge_angle)) * breach_radius * edge_noise)
		var closed_edge := torn_edge.duplicate()
		closed_edge.append(torn_edge[0])
		g.draw_colored_polygon(torn_edge, Color(0.36, 0.105, 0.045, 0.72 * alpha))
		g.draw_colored_polygon(PackedVector2Array([
			q + Vector2(-0.62, -0.42) * breach_radius,
			q + Vector2(0.48, -0.56) * breach_radius,
			q + Vector2(0.68, 0.28) * breach_radius,
			q + Vector2(-0.28, 0.64) * breach_radius
		]), Color(0.012, 0.018, 0.025, 0.98 * alpha))
		g.draw_polyline(closed_edge, Color(0.74, 0.32, 0.12, 0.92 * alpha), 0.62 * s, true)
		g.draw_arc(q, breach_radius * 0.72, 0.0, TAU, 16, Color(1.0, 0.36, 0.08, (0.38 + pulse * 0.35) * alpha), 0.42 * s, true)
		g.draw_circle(q, breach_radius * 0.3, Color(1.0, 0.22, 0.035, (0.32 + pulse * 0.42) * alpha))
		g.draw_circle(q, breach_radius * 0.12, Color(1.0, 0.82, 0.48, (0.42 + pulse * 0.48) * alpha))
		if hp_pct < 0.45:
			# Exposed structural ribs crossing the breach.
			g.draw_line(q + Vector2(-breach_radius * 0.85, -breach_radius * 0.25), q + Vector2(breach_radius * 0.55, breach_radius * 0.42), Color(0.48, 0.56, 0.59, 0.88 * alpha), 0.58 * s, true)
			g.draw_line(q + Vector2(-breach_radius * 0.22, -breach_radius * 0.82), q + Vector2(breach_radius * 0.18, breach_radius * 0.78), Color(0.31, 0.39, 0.43, 0.82 * alpha), 0.46 * s, true)
		if hp_pct < 0.20:
			# Detached armour petals sit just outside the breach, as if peeled away.
			for shard in 2:
				var shard_angle: float = float(shard) * PI + float(i) * 1.9 + float(e.id) * 0.07
				var shard_dir := Vector2(cos(shard_angle), sin(shard_angle))
				var shard_pos := q + shard_dir * breach_radius * 1.45
				var shard_side := shard_dir.rotated(PI / 2.0) * breach_radius * 0.22
				g.draw_colored_polygon(PackedVector2Array([
					shard_pos - shard_dir * breach_radius * 0.3 - shard_side,
					shard_pos + shard_dir * breach_radius * 0.42,
					shard_pos - shard_dir * breach_radius * 0.3 + shard_side
				]), Color(0.16, 0.19, 0.21, 0.96 * alpha))
				g.draw_line(shard_pos - shard_dir * breach_radius * 0.3 - shard_side, shard_pos + shard_dir * breach_radius * 0.42, Color(0.72, 0.36, 0.17, 0.82 * alpha), 0.48 * s, true)
		if hp_pct < 0.45:
			var flame := Vector2(0, -radius * (1.8 + pulse * 0.7)).rotated(sin(time * 6.0 + i) * 0.22)
			g.draw_line(q, q + flame, Color(1.0, 0.38, 0.08, 0.7 * pulse * alpha), 0.9 * s, true)
			g.draw_line(q + flame * 0.35, q + flame * 1.15, Color(1.0, 0.78, 0.34, 0.7 * pulse * alpha), 0.34 * s, true)
			var arc := PackedVector2Array([q + Vector2(-radius * 2.0, -radius * 0.6), q + Vector2(-radius * 0.8, -radius * 0.9), q + Vector2(radius * 0.1, -radius * 0.2), q + Vector2(radius * 1.3, -radius * 0.5)])
			g.draw_polyline(arc, Color(0.58, 0.92, 1.0, 0.48 * alpha), 0.34 * s, true)
		if hp_pct < 0.20:
			g.draw_circle(q, radius * (1.8 + pulse * 0.25), Color(1.0, 0.16, 0.025, 0.12 * alpha))
			g.draw_circle(q, radius * 0.3, Color(1.0, 0.75, 0.26, 0.82 * pulse * alpha))
	# A bridge hit is a distinct critical subsystem failure. Keep its emergency
	# beacon visible after the impact burst so players can read the disabled bridge.
	if e.dstate >= 3:
		var bridge_local := Vector2(0.0, e.d.bounds.top + 8.0)
		match e.ship:
			"heimdall": bridge_local = Vector2(0.0, -87.0)
			"tyrant": bridge_local = Vector2(0.0, -74.0)
			"minotaur": bridge_local = Vector2(0.0, -59.0)
			"leviathan": bridge_local = Vector2(0.0, -58.2)
		var bridge := bridge_local * s
		var pulse := 0.72 + 0.28 * sin(time * 3.2 + float(e.id) * 0.7)
		var strobe := 0.76 + 0.24 * sin(time * 4.2 + float(e.id) * 2.3)
		# Broad cyan spill, hot centre and a crisp emergency halo.
		g.draw_circle(bridge, 13.0 * s, Color(0.08, 0.62, 0.95, 0.10 * pulse * alpha))
		g.draw_circle(bridge, 7.0 * s, Color(0.18, 0.82, 1.0, 0.18 * pulse * alpha))
		g.draw_circle(bridge, 3.0 * s, Color(0.72, 0.96, 1.0, (0.35 + 0.28 * strobe) * alpha))
		g.draw_circle(bridge, 1.15 * s, Color(1.0, 0.98, 0.88, (0.78 + 0.2 * strobe) * alpha))
		g.draw_arc(bridge, (6.0 + 1.2 * pulse) * s, 0.0, TAU, 28, Color(0.42, 0.88, 1.0, 0.78 * pulse * alpha), 0.8 * s, true)
		g.draw_arc(bridge, 10.0 * s, time * 1.8, time * 1.8 + PI * 1.35, 20, Color(0.76, 0.96, 1.0, 0.5 * strobe * alpha), 0.55 * s, true)
		# Short electrical filaments flicker from the bridge housing onto nearby plating.
		for j in 4:
			var a: float = time * (4.0 + float(j) * 0.3) + float(j) * TAU / 4.0 + float(e.id)
			var reach := (5.0 + 2.0 * sin(time * 9.0 + float(j) * 3.1)) * s
			var tip := bridge + Vector2(cos(a), sin(a)) * reach
			var mid := bridge.lerp(tip, 0.55) + Vector2(sin(a * 3.0 + time * 7.0), cos(a * 2.0 - time * 8.0)) * 1.4 * s
			g.draw_line(bridge, mid, Color(0.35, 0.86, 1.0, 0.72 * strobe * alpha), 0.9 * s, true)
			g.draw_line(mid, tip, Color(0.88, 0.98, 1.0, 0.92 * strobe * alpha), 0.55 * s, true)
		# Red-orange warning lamps contrast with the cold electrical arc.
		for side in [-1.0, 1.0]:
			var lamp := bridge + Vector2(side * 4.2, 1.8) * s
			g.draw_circle(lamp, 1.25 * s, Color(1.0, 0.18, 0.055, (0.35 + 0.6 * strobe) * alpha))
		# The bridge housing is visibly breached: a dark fractured viewport,
		# jagged missing-glass edges, exposed hot interior and short fracture lines.
		var frame := PackedVector2Array([
			bridge + Vector2(-5.2, -4.0) * s,
			bridge + Vector2(5.2, -4.0) * s,
			bridge + Vector2(5.2, 4.0) * s,
			bridge + Vector2(-5.2, 4.0) * s
		])
		g.draw_colored_polygon(frame, Color(0.012, 0.025, 0.04, 0.94 * alpha))
		g.draw_polyline(PackedVector2Array([
			bridge + Vector2(-5.2, -4.0) * s,
			bridge + Vector2(5.2, -4.0) * s,
			bridge + Vector2(5.2, 4.0) * s,
			bridge + Vector2(-5.2, 4.0) * s,
			bridge + Vector2(-5.2, -4.0) * s
		]), Color(0.42, 0.72, 0.82, 0.92 * alpha), 0.85 * s, true)
		var crack := PackedVector2Array([
			bridge + Vector2(-4.5, -2.8) * s,
			bridge + Vector2(-1.0, -0.6) * s,
			bridge + Vector2(-2.0, 1.7) * s,
			bridge + Vector2(0.4, 0.3) * s,
			bridge + Vector2(3.8, 2.8) * s
		])
		g.draw_polyline(crack, Color(0.7, 0.9, 1.0, 0.9 * alpha), 0.65 * s, true)
		g.draw_line(bridge + Vector2(0.2, 0.2) * s, bridge + Vector2(3.4, -3.2) * s, Color(0.55, 0.82, 0.9, 0.82 * alpha), 0.55 * s, true)
		# Exposed interior pulses through the damaged viewport; irregular sparks
		# flicker around the frame so the breach reads as physical destruction.
		g.draw_circle(bridge + Vector2(0.0, 0.8) * s, 2.5 * s, Color(1.0, 0.26, 0.055, (0.42 + 0.38 * pulse) * alpha))
		g.draw_circle(bridge + Vector2(0.0, 0.8) * s, 1.05 * s, Color(1.0, 0.88, 0.58, (0.55 + 0.4 * strobe) * alpha))
		for shard in 3:
			var shard_x: float = (-1.0 if shard % 2 == 0 else 1.0) * (4.8 + float(shard) * 0.5)
			var shard_y: float = -3.0 + float(shard) * 2.7
			g.draw_line(bridge + Vector2(shard_x, shard_y) * s, bridge + Vector2(shard_x * 1.25, shard_y - 1.4) * s, Color(0.8, 0.94, 1.0, 0.72 * strobe * alpha), 0.7 * s, true)



## Old One tentacles: eight limbs trailing from the mantle, each swaying in a slow travelling wave.
func _tentacles(g: CanvasItem, e, s: float, alpha: float) -> void:
	var flesh := Color(0.24, 0.13, 0.3, alpha)
	var edge_c := Color(0.5, 0.3, 0.6, alpha)
	for i in 8:
		var bx: float = -28.0 + i * 8.0
		var p := Vector2(bx, 22.0)
		var dir := Vector2(bx / 70.0, 1.0).normalized()
		var w := 13.0
		for k in 9:
			var sway: float = sin(time * 1.5 + i * 1.3 + k * 0.55 + e.id) * (0.1 + k * 0.035)
			dir = dir.rotated(sway * 0.5)
			var q: Vector2 = p + dir * 13.0
			g.draw_line(p * s, q * s, flesh, w * s, true)
			g.draw_line(p * s, q * s, edge_c, w * 0.35 * s, true)
			p = q
			w *= 0.86
		g.draw_circle(p * s, 2.2 * s, Color(0.85, 0.35, 1.0, (0.5 + 0.5 * sin(time * 3.0 + i)) * alpha))

## Structures feel alive: rotating rings, pulsing cores, a swirling rift, shipyard bays and blinking lights.
func _station_life(g: CanvasItem, sid: String, team: String, s: float, alpha: float, d: Dictionary) -> void:
	var tc: Dictionary = DB.TEAMS.get(team, DB.TEAMS.blue)
	var chase: Dictionary = d.get("chase", {})
	var chase_xs: Array = chase.get("xs", [])
	var chase_ys: Array = chase.get("ys", [])
	if not chase_xs.is_empty() and not chase_ys.is_empty():
		var active_idx := int(floor(time * 5.2)) % chase_ys.size()
		for idx in chase_ys.size():
			var distance := (idx - active_idx + chase_ys.size()) % chase_ys.size()
			var glow_alpha := 0.95 if distance == 0 else (0.35 if distance == chase_ys.size() - 1 else 0.1)
			for x in chase_xs:
				var point := Vector2(float(x), float(chase_ys[idx])) * s
				g.draw_circle(point, 2.6 * s, Color(tc.e, glow_alpha * 0.45 * alpha))
				g.draw_circle(point, 0.85 * s, Color(1.0, 1.0, 1.0, glow_alpha * alpha))
	match sid:
		"citadel":
			for k in 6:
				var a0: float = time * 0.35 + k * TAU / 6.0
				g.draw_arc(Vector2.ZERO, 46.0 * s, a0, a0 + 0.55, 8, Color(tc.e, 0.45 * alpha), 2.0 * s, true)
			g.draw_circle(Vector2.ZERO, (5.0 + 2.0 * sin(time * 2.6)) * s, Color(tc.l, 0.35 * alpha))
		"rift":
			for k in 3:
				var a1: float = time * (1.2 + k * 0.5) + k * 2.0
				g.draw_arc(Vector2.ZERO, (18.0 + k * 13.0) * s, a1, a1 + 2.4, 18, Color(0.75, 0.3, 1.0, 0.5 * alpha), 2.6 * s, true)
			g.draw_circle(Vector2.ZERO, 44.0 * s, Color(0.7, 0.2, 1.0, (0.08 + 0.06 * sin(time * 4.0)) * alpha))
		"lightdock", "heavydock", "capyard":
			g.draw_circle(Vector2(0, -6) * s, 6.0 * s, Color(tc.e, (0.18 + 0.15 * sin(time * 2.2)) * alpha))
		"outpost":
			g.draw_circle(Vector2.ZERO, 4.0 * s, Color(tc.e, (0.2 + 0.2 * sin(time * 1.7)) * alpha))
			var radar_phase := fposmod(time * 0.55, 1.0)
			g.draw_arc(Vector2(4.2, -4.2) * s, (2.0 + radar_phase * 18.0) * s, 0.0, TAU, 40, Color(0.5, 0.89, 1.0, (1.0 - radar_phase) * 0.5 * alpha), 0.8 * s, true)
		"miningdock":
			g.draw_circle(Vector2.ZERO, 4.0 * s, Color(tc.e, (0.2 + 0.2 * sin(time * 1.7)) * alpha))
			var silo_pulse := 0.55 + sin(time * 3.2) * 0.45
			for silo in [Vector2(-6.0, 2.0), Vector2(6.0, 2.0)]:
				g.draw_circle(silo * s, 6.0 * s, Color(1.0, 0.76, 0.37, 0.13 * silo_pulse * alpha))
				g.draw_circle(silo * s, 2.0 * s, Color(1.0, 0.88, 0.62, 0.32 * silo_pulse * alpha))
	var li := 0
	for l in d.get("lights", []):
		if fposmod(time * 1.1 + li * 0.37, 1.8) < 0.22:
			g.draw_circle(Vector2(float(l[0]), float(l[1])) * s, 1.8 * s, Color(1.0, 0.35, 0.3, alpha) if li % 2 == 0 else Color(tc.e, alpha))
		li += 1

func _shadow(g: CanvasItem, e, s: float, off: Vector2, alpha := 1.0) -> void:
	g.draw_set_transform(e.pos + off.rotated(cam.rotation * 0.0), e.rot)
	Art.draw(g, e.key, s, Color(0, 0, 0, 0.42 * alpha))

func _flames(g: CanvasItem, e, s: float, thrust: float, alpha := 1.0) -> void:
	thrust = maxf(thrust, 0.45)  # engines idle-glow even while coasting
	var engines: Array = e.d.get("engines", [])
	if engines.is_empty():
		return
	var te: Color = DB.TEAMS[e.team].e
	g.draw_set_transform(e.pos, e.rot)
	for i in engines.size():
		var en: Array = engines[i]
		var ex: float = en[0] * s
		var ey: float = en[1] * s
		var ew: float = en[2] * s
		var flick := 1.0 + sin(time * 31.0 + i * 1.7) * 0.12 + sin(time * 13.0 + i) * 0.07
		var hp_pct: float = e.hp / maxf(1.0, e.maxhp)
		var misfire := 0.12 if hp_pct < 0.20 and sin(time * 43.0 + i * 3.1) > 0.15 else 1.0
		var lf: float = ew * 7.5 * flick * thrust * misfire
		var screen_scale: float = cam.zoom.x if cam != null else zoom_k
		var screen_width: float = ew * screen_scale
		if screen_width < 0.85:
			# Distant nozzles collapse to one team-colored streak: no per-engine polygon arrays.
			g.draw_line(Vector2(ex, ey), Vector2(ex, ey + lf * 1.7), Color(te, (0.62 + 0.18 * thrust) * alpha * misfire), clampf(1.0 / maxf(0.15, screen_scale), 1.0, 5.0), true)
			continue
		if screen_width < 1.75:
			# Mid-distance LOD keeps a readable halo and plume but skips the extra trail/core geometry.
			g.draw_texture_rect(Art.dot, Rect2(Vector2(ex, ey + ew) - Vector2(ew, ew) * 2.8, Vector2(ew, ew) * 5.6), false, Color(te, (0.4 + 0.35 * thrust) * alpha))
			g.draw_line(Vector2(ex, ey), Vector2(ex, ey + lf), Color(te, 0.88 * alpha * misfire), clampf(1.2 / maxf(0.15, screen_scale), 1.0, 6.0), true)
			continue
		# Full close-up plume: halo, long trail, team-colored body and white-hot core.
		g.draw_texture_rect(Art.dot, Rect2(Vector2(ex, ey + ew * 1.2) - Vector2(ew, ew) * 4.6, Vector2(ew, ew) * 9.2), false, Color(te, (0.4 + 0.35 * thrust) * alpha))
		# faint long trail
		g.draw_polygon(PackedVector2Array([Vector2(ex - ew * 0.9, ey), Vector2(ex + ew * 0.9, ey), Vector2(ex + ew * 0.15, ey + lf * 2.2), Vector2(ex - ew * 0.15, ey + lf * 2.2)]),
			PackedColorArray([Color(te, 0.35 * alpha), Color(te, 0.35 * alpha), Color(te, 0.0), Color(te, 0.0)]))
		# team-colored plume
		g.draw_polygon(PackedVector2Array([Vector2(ex - ew * 1.05, ey), Vector2(ex + ew * 1.05, ey), Vector2(ex + ew * 0.3, ey + lf), Vector2(ex - ew * 0.3, ey + lf)]),
			PackedColorArray([Color(te, 0.95 * alpha), Color(te, 0.95 * alpha), Color(te, 0.0), Color(te, 0.0)]))
		# white-hot core
		g.draw_polygon(PackedVector2Array([Vector2(ex - ew * 0.6, ey), Vector2(ex + ew * 0.6, ey), Vector2(ex + ew * 0.12, ey + lf * 0.45), Vector2(ex - ew * 0.12, ey + lf * 0.45)]),
			PackedColorArray([Color(1, 1, 1, 0.95 * alpha), Color(1, 1, 1, 0.95 * alpha), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	g.draw_set_transform(Vector2.ZERO)

func _turret_glows(g: CanvasItem, e, s: float) -> void:
	var tl: Array = e.d.get("turrets", [])
	for i in mini(tl.size(), e.ts.size()):
		var st = e.ts[i]
		if st.c <= 0.01 and st.f <= 0.01:
			continue
		var tt: Dictionary = tl[i]
		var col: Color
		if tt.type == "ion" or tt.get("wt", "") == "ion":
			col = DB.GLOWC.ion
		elif tt.get("wt", "") == "laser" or tt.type == "laser":
			col = DB.WC.laser
		elif tt.type == "prism":
			col = DB.WC.beam
		else:
			col = Color("#ffb27a")
		var p: Vector2 = e.pos + Vector2(tt.x, tt.y).rotated(e.rot) * s
		var a: float = e.angs[i]
		var r: float = tt.r * s
		var mz = p + Vector2(cos(a), sin(a)) * DB.tl_len(tt.type) * r
		var k: float = st.c * 0.7 + st.f * 0.7
		g.draw_texture_rect(Art.dot, Rect2(mz - Vector2(r, r) * (0.5 + st.c * 0.6), Vector2(r, r) * (1.0 + st.c * 1.2)), false, Color(col, minf(1.0, k)))
		if st.c > 0:
			g.draw_line(p + Vector2(cos(a), sin(a)) * r * 1.1, mz, Color(col, st.c * 0.35), r * 0.18, true)

func _nav(g: CanvasItem, e, s: float, alpha := 1.0) -> void:
	var lights: Array = e.d.get("lights", [])
	var pts: Array = []
	if lights.is_empty():
		var best = Vector2(-1, 0)
		for p in e.d.parts:
			if p.has("p") and (p.c == "H" or p.c == "T"):
				for q in p.p:
					if q[0] > best.x:
						best = Vector2(q[0], q[1])
		if best.x <= 0:
			return
		pts = [[-best.x + 0.8, best.y, Color("#ff4b4b")], [best.x - 0.8, best.y, Color("#45ff8a")]]
	else:
		for i in lights.size():
			pts.append([lights[i][0], lights[i][1], Color("#45ff8a") if i % 2 else Color("#ff4b4b")])
	var ph = fposmod(time * 0.75 + float(hash(e.d.id) % 100) / 100.0, 1.0)
	if ph >= 0.1:
		return
	var a = (1.0 - ph / 0.1) * alpha
	for n in pts:
		var p: Vector2 = e.pos + Vector2(n[0], n[1]).rotated(e.rot) * s
		var r = maxf(2.2, s * 1.8)
		g.draw_texture_rect(Art.dot, Rect2(p - Vector2(r, r) * 2.2, Vector2(r, r) * 4.4), false, Color(n[2], a))
		g.draw_circle(p, r * 0.3, Color(1, 1, 1, a))

func _rays(g: CanvasItem, e, s: float) -> void:
	var rays: Array = e.d.get("rays", [])
	if rays.is_empty():
		return
	g.draw_set_transform(e.pos, e.rot, Vector2(s, s))
	for i in rays.size():
		var r: Array = rays[i]
		var x1: float = r[0]; var y1: float = r[1]; var x2: float = r[2]; var y2: float = r[3]
		var fl = 0.5 + sin(time * 7.0 + i * 2) * 0.15 + sin(time * 23.0 + i) * 0.08
		var rect = Rect2(x1, y1, x2 - x1, y2 - y1)
		g.draw_rect(rect, Color(0.5, 0.89, 1, 0.26 * fl))
		g.draw_rect(rect, Color(0.67, 0.94, 1, 0.55 * fl), false, 0.35)
		var k = fposmod(time * 0.8 + i * 0.37, 1.0)
		if (y2 - y1) > (x2 - x1):
			g.draw_rect(Rect2(x1 - 0.3, y1 + (y2 - y1) * k, x2 - x1 + 0.6, 0.5), Color(0.92, 1, 1, 0.75))
		else:
			g.draw_rect(Rect2(x1 + (x2 - x1) * k, y1 - 0.3, 0.5, y2 - y1 + 0.6), Color(0.92, 1, 1, 0.75))
	g.draw_set_transform(Vector2.ZERO)

func _hp_bar(g: CanvasItem, e, p: Vector2, w: float) -> void:
	var dmg: bool = e.hp < e.maxhp - 1 or e.sh < e.maxsh - 1
	var age: float = sim.t - e.last_hit
	if not dmg or age > 4:
		return
	var a = minf(1.0, 4.0 - age)
	g.draw_set_transform(p, _screen_rot())
	g.draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 3), Color(0, 0, 0, 0.55 * a))
	g.draw_rect(Rect2(-w / 2, 0, w * maxf(0, e.hp / e.maxhp), 1.1), Color(0.78, 0.82, 0.87, a))
	if e.maxsh > 0:
		g.draw_rect(Rect2(-w / 2, 1.1, w * maxf(0, e.sh) / e.maxsh, 0.9), Color(DB.WC.shield, a))
	g.draw_set_transform(Vector2.ZERO)

func _bar_offset(e, extra: float) -> Vector2:
	# below the hull on screen
	var down = Vector2(0, 1).rotated(cam.rotation)
	return e.pos + down * (e.length / 2.0 + extra)

# ------------------------------------------------------------------ layers
func _draw_bg(g: CanvasItem) -> void:
	# the nebula is stretched well past the lane so its edge never shows on screen
	g.draw_rect(Rect2(-1200, -1200, DB.W + 2400, DB.H + 2400), Color("#04060b"))
	if Art.nebula != null:
		g.draw_texture_rect(Art.nebula, Rect2(-700, -500, DB.W + 1400, DB.H + 1000), false)
	# sector mood: a soft tint, the sun's glow, and the sector's own planet or moon at the lane edge
	var tint: Color = backdrop.tint
	for i in 3:
		var bp := Vector2(DB.W * (0.2 + i * 0.35), DB.H * (0.25 + i * 0.25)) + cam.position * 0.15
		g.draw_texture_rect(Art.dot, Rect2(bp - Vector2(520, 520), Vector2(1040, 1040)), false, Color(tint, 0.16))
	var sp := Vector2(-260.0, DB.H + 200.0) + cam.position * 0.25
	var sun_k: float = backdrop.sun
	g.draw_texture_rect(Art.dot, Rect2(sp - Vector2(900, 900), Vector2(1800, 1800)), false, Color(1.0, 0.86, 0.6, 0.18 * sun_k))
	g.draw_texture_rect(Art.dot, Rect2(sp - Vector2(260, 260), Vector2(520, 520)), false, Color(1.0, 0.95, 0.8, 0.5 * sun_k))
	var arena_mid_y: float = DB.H * 0.5
	var pc := Vector2(DB.W + 210.0, arena_mid_y) + (cam.position - Vector2(DB.CX, arena_mid_y)) * 0.55
	# draw the planet upright on screen (the camera is rotated a quarter turn)
	var rot := _screen_rot()
	g.draw_set_transform(pc, rot)
	PlanetPainter.draw(g, backdrop.planet, Vector2.ZERO, 300.0, (sp - pc).normalized().rotated(-rot), 1.0)
	g.draw_set_transform(Vector2.ZERO)
	# a faint parallax star layer for depth
	var off = cam.position * 0.35
	for i in 70:
		var p = Vector2(fposmod(i * 137.7 - off.x, DB.W + 200) - 100, fposmod(i * 263.3 - off.y, DB.H + 200) - 100)
		if _vis(p, 4):
			g.draw_rect(Rect2(p, Vector2(1, 1)), Color(0.82, 0.88, 1, 0.45))
func _draw_ground(g: CanvasItem) -> void:
	if sim == null:
		return
	# front line glow
	if not sim.campaign:
		g.draw_line(Vector2(40, sim.front), Vector2(DB.W - 40, sim.front), Color(0.94, 0.71, 0.3, 0.14), 1.0)
	if not sim.place.is_empty():
		_draw_field(g, "red", 0.05)
		_draw_field(g, "blue", 0.12, [sim.place.pos, Sim.CTRL_OUTPOST] if sim.place.id == "outpost" else [])
	for rl in sim.relays:
		if not _vis(rl.pos, 170):
			continue
		var oc: Color = DB.TEAMS[rl.owner].t if rl.owner != "" else Color(0.75, 0.78, 0.82)
		g.draw_arc(rl.pos, Sim.RELAY_R, 0, TAU, 72, Color(oc, 0.10 if rl.owner != "" else 0.06), 1.2, true)
		g.draw_set_transform(rl.pos, time * 0.05)
		Art.draw(g, "st:derelict:blue", 1.0)
		g.draw_set_transform(Vector2.ZERO)
		var pc: Color = DB.TEAMS.blue.t if rl.prog > 0 else DB.TEAMS.red.t
		g.draw_arc(rl.pos, 32, -PI / 2, -PI / 2 + absf(rl.prog) * TAU, 48, Color(0, 0, 0, 0.5), 4.0, true)
		g.draw_arc(rl.pos, 32, -PI / 2, -PI / 2 + absf(rl.prog) * TAU, 48, Color(pc, 0.9 if not rl.contested else 0.45), 2.4, true)
		if rl.contested:
			g.draw_arc(rl.pos, 36, 0, TAU, 48, Color(1, 0.78, 0.35, 0.35 + 0.25 * sin(time * 6.0)), 1.2, true)
		g.draw_circle(rl.pos, 3.2, oc)
	for f in sim.fields:
		for r in f.rocks:
			if _vis(r.pos):
				g.draw_set_transform(r.pos, r.rot)
				Art.draw(g, "rock:%d" % r.seed, 1.0)
	g.draw_set_transform(Vector2.ZERO)
	for m in sim.mines:
		if not _vis(m.pos):
			continue
		var own: bool = m.team == "blue"
		var seen = own
		if not seen:
			for o in sim.units:
				if o.team == "blue" and o.pos.distance_to(m.pos) < 120:
					seen = true
					break
		if not seen:
			continue
		g.draw_circle(m.pos, 3, Color("#2a313b"))
		for i in 4:
			var a = i * 1.571 + 0.4
			g.draw_line(m.pos + Vector2(cos(a), sin(a)) * 3, m.pos + Vector2(cos(a), sin(a)) * 4.6, Color("#6a7482"), 0.8)
		if m.arm <= 0 and sin(m.ph) > 0.6:
			g.draw_circle(m.pos, 1.2, DB.TEAMS.blue.e if own else Color("#ff7050"))
	# stations
	for st in sim.stations:
		if not _vis(st.pos, 90):
			continue
		if st.build < 1:
			_assembly(g, st.key, st.d, st.team, st.pos, st.s, st.rot, st.build, 0.0)
			continue
		var so = Vector2(8, 12) if st.sid == "capyard" else Vector2(2 + st.s * 3, 3.5 + st.s * 5)
		_shadow(g, st, st.s, so)
		_draw_body(g, st, st.s)
	for team in ["blue", "red"]:
		var f: Ent.Flag = sim.flag[team]
		if f.alive and _vis(f.pos, 110):
			_shadow(g, f, f.s, Vector2(9, 14))
			_draw_body(g, f, f.s)
	for m in sim.miners:
		if m.alive and _vis(m.pos):
			_shadow(g, m, 0.7, Vector2(3, 5))
			_draw_body(g, m, 0.7)
	for b in sim.builders:
		if _vis(b.pos):
			_shadow(g, b, b.s, Vector2(3, 5))
			_draw_body(g, b, b.s)

## a ship or station being built: a translucent hologram with a scan line and corner brackets
func _assembly(g: CanvasItem, key: String, d: Dictionary, team: String, p: Vector2, s: float, rot: float, k: float, phase: float) -> void:
	k = clampf(k, 0, 1)
	g.draw_set_transform(p, rot)
	Art.draw(g, key, s, Color(1, 1, 1, 0.1 + k * 0.45))
	var b: Dictionary = d.bounds
	var top: float = b.top * s
	var bot: float = b.bot * s
	var hw: float = b.hw * s
	var te: Color = DB.TEAMS[team].e
	var sy = bot - (bot - top) * fposmod((time + phase) * 0.45, 1.0)
	g.draw_rect(Rect2(-hw, sy - 0.5, hw * 2, 1), Color(te, 0.55))
	g.draw_rect(Rect2(-hw, sy, hw * 2, 6), Color(te, 0.12))
	var c = minf(8.0, hw * 0.4)
	for corner in [[-hw, top, 1, 1], [hw, top, -1, 1], [-hw, bot, 1, -1], [hw, bot, -1, -1]]:
		g.draw_polyline(PackedVector2Array([Vector2(corner[0] + corner[2] * c, corner[1]), Vector2(corner[0], corner[1]), Vector2(corner[0], corner[1] + corner[3] * c)]), Color(te, 0.5), 1.0)
	g.draw_rect(Rect2(-hw, bot + 4, hw * 2 * k, 1.4), Color(te, 0.8))
	g.draw_rect(Rect2(-hw, bot + 4, hw * 2, 1.4), Color(te, 0.2))
	g.draw_set_transform(Vector2.ZERO)

func _draw_field(g: CanvasItem, team: String, a: float, extra: Array = []) -> void:
	var cs = sim.field_circles(team, extra)
	var c: Color = DB.TEAMS[team].t
	for k in cs:
		g.draw_circle(k[0], k[1], Color(c, a * 0.35))
	for ci in cs.size():
		var k: Array = cs[ci]
		var n = maxi(40, int(k[1] * 0.6))
		for i in n:
			var an = float(i) / n * TAU
			var p: Vector2 = k[0] + Vector2(cos(an), sin(an)) * k[1]
			var inside = false
			for oi in cs.size():
				if oi != ci and p.distance_to(cs[oi][0]) < cs[oi][1] - 1:
					inside = true
					break
			if not inside:
				g.draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(c, minf(1.0, a * 4)))
	if not extra.is_empty():
		g.draw_arc(extra[0], extra[1], 0, TAU, 64, Color(DB.WC.heal, 0.6), 1.0)

func _draw_under(g: CanvasItem) -> void:
	if sim == null:
		return
	# wrecks: dark, slowly fading hulks (pirates salvage them)
	for w in sim.wrecks:
		if not _vis(w.pos, 80):
			continue
		var fa: float = clampf(w.t / 6.0, 0.0, 1.0)
		g.draw_set_transform(w.pos, w.rot)
		if w.get("derelict", false):
			var pulse: float = 0.55 + 0.25 * sin(time * 2.2)
			g.draw_circle(Vector2.ZERO, 44.0, Color(0.82, 0.57, 0.28, 0.07 * pulse))
			g.draw_arc(Vector2.ZERO, 34.0, 0.0, TAU, 48, Color(0.9, 0.68, 0.38, 0.7 * pulse), 1.6)
			Art.draw(g, w.key, w.s * 0.92, Color(0.42, 0.34, 0.25, 0.92))
		else:
			Art.draw(g, w.key, w.s * 0.92, Color(0.32, 0.28, 0.26, 0.85 * fa))
		g.draw_set_transform(Vector2.ZERO)
	# assembly holograms of ships in dock bays
	for st in sim.stations:
		if st.build < 1 or st.ship == "" or not DB.U.has(st.ship) or not st.d.has("bay") or not _vis(st.pos, 90):
			continue
		var def: Dictionary = DB.U[st.ship]
		if def.get("cap", 0) and sim.cap_alive(st.team, st.ship):
			continue
		var hd = sim.hull_for(st.team, st.ship)
		var p = sim.l2w(st, st.d.bay[0], st.d.bay[1])
		var n: int = def.get("n", 1)
		var rot: float = (0.0 if st.team == "blue" else PI) if st.sid == "gantry" else st.rot
		for i in n:
			var ox = (i - (n - 1) / 2.0) * 9.0
			_assembly(g, "ship:%s:%s" % [hd.id, st.team], hd, st.team, p + Vector2(cos(st.rot), sin(st.rot)) * ox, def.sc, rot, st.prog, i)
	sim.fx.draw_under(g)

func _cloak_alpha(u) -> float:
	if u.cl <= 0.02:
		return 1.0
	var base: float
	if u.team == "blue":
		base = 1.0 - 0.6 * u.cl
	else:
		base = (1.0 - 0.5 * u.cl) if sim.detected("blue", u) else (1.0 - 0.93 * u.cl)
	return base * (0.9 + sin(sim.t * 23.0 + u.jitter) * 0.1)

func _sorted_units() -> Array:
	# Sorting the full fleet every rendered frame is wasteful on phones. Hull sizes
	# rarely change; refresh periodically and immediately when the roster changes.
	if _sort_refresh_t <= 0.0 or _sorted_cache.size() != sim.units.size():
		_sorted_cache = sim.units.duplicate()
		_sorted_cache.sort_custom(func(a, b): return Sim.SIZE_ORDER[a.size] < Sim.SIZE_ORDER[b.size])
		_sort_refresh_t = 0.35 if not Settings.is_desktop() else 0.12
	return _sorted_cache

func _draw_engines(g: CanvasItem) -> void:
	if sim == null:
		return
	for u in sim.units:
		if u.warp_t <= 0.0 and _vis(u.pos, u.length):
			_flames(g, u, u.s, u.th, _cloak_alpha(u))
	for m in sim.miners:
		if m.alive and _vis(m.pos):
			_flames(g, m, 0.7, 1.0)
	for b in sim.builders:
		if _vis(b.pos):
			_flames(g, b, b.s, 0.2 if b.st == "build" else 1.0)

func _draw_ships(g: CanvasItem) -> void:
	if sim == null:
		return
	var list = _sorted_units()
	for u in list:
		if u.alive and u.warp_t <= 0.0 and _vis(u.pos, u.length):
			var ca = _cloak_alpha(u)
			if ca > 0.5:
				_shadow(g, u, u.s, Vector2(12, 20) if u.def.get("cap", 0) else Vector2(2 + u.s * 3, 3.5 + u.s * 5), ca)
	for u in list:
		if not u.alive or u.warp_t > 0.0 or not _vis(u.pos, u.length):
			continue
		var ca = _cloak_alpha(u)
		if u.arrive > 0:
			for k in range(4, 0, -1):
				var o: float = u.arrive * u.length * 0.55 * k
				var ghost = u.pos - Vector2(sin(u.rot), -cos(u.rot)) * o
				g.draw_set_transform(ghost, u.rot)
				Art.draw(g, u.key, u.s, Color(1, 1, 1, 0.18 * (1.0 - k / 5.0) * u.arrive))
			g.draw_set_transform(Vector2.ZERO)
		_draw_body(g, u, u.s, ca)
	# drones
	for d in sim.drones:
		if not _vis(d.pos):
			continue
		g.draw_set_transform(d.pos, d.vel.angle() + PI / 2)
		# small craft have real hulls now; a short engine trail sells the speed
		var ec: Color = DB.TEAMS[d.team].e
		g.draw_line(Vector2(0, 5), Vector2(0, 12), Color(ec, 0.35), 1.4)
		if d.bomber:
			Art.draw(g, "ship:bombercraft:%s" % d.team, 0.8)
			if d.st == "out":
				g.draw_circle(Vector2(0, 1.6), 1.2, DB.WC.missile)
		else:
			Art.draw(g, ("ship:brood:old" if d.team == "old" else "ship:fighter:%s" % d.team), 0.75)
	g.draw_set_transform(Vector2.ZERO)

func _draw_entity_glow(g: CanvasItem, e) -> void:
	var alpha: float = _cloak_alpha(e) if e is Ent.Unit else 1.0
	if e.flash > 0:
		g.draw_set_transform(e.pos, e.rot)
		Art.draw(g, e.key, e.s, Color(1, 1, 1, minf(1.0, e.flash) * 0.5 * alpha))
		g.draw_set_transform(Vector2.ZERO)
	_turret_glows(g, e, e.s)
	_nav(g, e, e.s, alpha)
	_rays(g, e, e.s)

func _draw_glow(g: CanvasItem) -> void:
	if sim == null:
		return
	# Draw directly from the simulation arrays. Avoid allocating a combined body list
	# every frame on mobile when fleets and stations are constantly changing.
	for u in sim.units:
		if _vis(u.pos, u.length):
			_draw_entity_glow(g, u)
	for st in sim.stations:
		if st.build >= 1 and _vis(st.pos, 90):
			_draw_entity_glow(g, st)
	for team in ["blue", "red"]:
		if sim.flag[team].alive and _vis(sim.flag[team].pos, 110):
			_draw_entity_glow(g, sim.flag[team])
	for m in sim.miners:
		if m.alive and m.flash > 0 and _vis(m.pos):
			g.draw_set_transform(m.pos, m.rot)
			Art.draw(g, m.key, 0.7, Color(1, 1, 1, m.flash * 0.5))
	g.draw_set_transform(Vector2.ZERO)
	for b in sim.builders:
		if b.st == "build" and b.stn != null and _vis(b.pos):
			var q = sim.l2w(b, 0, -10)
			var to: Vector2 = b.stn.pos + Vector2(randf_range(-6, 6), randf_range(-6, 6))
			g.draw_line(q, to, Color(1, 0.82, 0.54, 0.6), 1.0, true)
	for u in sim.units:
		if not _vis(u.pos, 120):
			continue
		var def: Dictionary = u.def
		if def.get("aura", 0):
			g.draw_arc(u.pos, def.aura, 0, TAU, 64, Color(DB.TEAMS[u.team].e, 0.06), 1.0)
		var barrier_nearby: bool = u.bar_fl > 0.05
		# The proximity arc is cosmetic. Avoid the per-ship O(ships²) scan on mobile;
		# shield impact flashes remain visible and desktop keeps the full effect.
		if not barrier_nearby and Settings.is_desktop():
			for enemy in sim.units:
				if enemy.team != u.team and enemy.alive and enemy.pos.distance_to(u.pos) < 320.0:
					barrier_nearby = true
					break
		if def.get("barrier", 0) and u.bar > 0 and barrier_nearby:
			var R: float = 46.0 * u.s
			var a0: float = u.rot - PI / 2
			var k: float = u.bar / def.barrier
			g.draw_arc(u.pos, R, a0 - 0.62, a0 + 0.62, 24, Color(DB.WC.shield, 0.18 + k * 0.22 + u.bar_fl * 0.3), 2.2, true)
			g.draw_arc(u.pos, R, a0 - 0.62, a0 + 0.62, 24, Color(DB.WC.shield, 0.07 + k * 0.06), 7.0, true)
			for i in range(-3, 4):
				var a = a0 + i * 0.18
				g.draw_line(u.pos + Vector2(cos(a), sin(a)) * (R - 3), u.pos + Vector2(cos(a), sin(a)) * (R + 3), Color(DB.WC.shield, 0.25 * k), 0.8)
		if def.get("dome", 0):
			var r: float = def.dome * u.s
			g.draw_circle(u.pos, r, Color(DB.WC.shield, 0.03))
			g.draw_arc(u.pos, r, 0, TAU, 64, Color(DB.WC.shield, 0.14), 1.0, true)
		if u.stun_t > 0:
			for i in 3:
				var a1 = randf_range(0, TAU)
				var a2 = a1 + randf_range(0.6, 1.6)
				var p1: Vector2 = u.pos + Vector2(cos(a1) * u.rad, sin(a1) * u.length * 0.4)
				var p2: Vector2 = u.pos + Vector2(cos(a2) * u.rad, sin(a2) * u.length * 0.4)
				var pts = PackedVector2Array([p1])
				for n in range(1, 6):
					pts.append(p1.lerp(p2, n / 6.0) + Vector2(randf_range(-3, 3), randf_range(-3, 3)))
				pts.append(p2)
				g.draw_polyline(pts, DB.WC.ion, 1.1, true)
	# lab research ring, relay rings
	for st in sim.stations:
		if st.build < 1 or not _vis(st.pos, 60):
			continue
		if st.sid == "relay":
			for i in 3:
				var a = sim.t * (1.5 + i * 0.6) + i * 2
				g.draw_arc(st.pos, st.s * (5 + i * 2.4), a, a + 2.2, 16, Color(DB.WC.warp, 0.5), 1.2, true)
		elif st.sid == "lab":
			for r in sim.research:
				if r.team == st.team:
					g.draw_arc(st.pos, 33, -PI / 2, -PI / 2 + r.t / r.dur * TAU, 48, DB.WC.shield, 2.0, true)
					break

func _draw_over(g: CanvasItem) -> void:
	if sim != null:
		sim.fx.draw_over(g)

## Director visuals: sector hazards, burning capitals, ace tags, arrows to off-screen arrivals.
func _draw_chaos(g: CanvasItem) -> void:
	var dr: Director = sim.director
	var vr := view_rect()
	if dr != null:
		match dr.hazard:
			"nebula":
				for i in 7:
					var hp := Vector2(fposmod(i * 211.0 + time * 6.0, DB.W + 300.0) - 150.0, DB.H * (0.1 + i * 0.13))
					g.draw_texture_rect(Art.dot, Rect2(hp - Vector2(220, 220), Vector2(440, 440)), false, Color(0.55, 0.35, 0.9, 0.1))
			"gravity":
				for i in 10:
					var gy: float = fposmod(i * 190.0 - time * 30.0, DB.H)
					var gx: float = DB.W - 18.0 + sin(time * 2.0 + i) * 3.0
					g.draw_polyline(PackedVector2Array([Vector2(gx - 8, gy - 9), Vector2(gx, gy), Vector2(gx - 8, gy + 9)]), Color(0.75, 0.6, 1.0, 0.25), 1.5)
		if dr.flare_y >= 0.0:
			var fy: float = dr.flare_y
			g.draw_rect(Rect2(-300, fy - 40, DB.W + 600, 80), Color(1.0, 0.62, 0.25, 0.12))
			g.draw_rect(Rect2(-300, fy - 10, DB.W + 600, 20), Color(1.0, 0.8, 0.45, 0.22))
			g.draw_line(Vector2(-300, fy), Vector2(DB.W + 300, fy), Color(1.0, 0.92, 0.7, 0.55), 2.0)
		if dr.ion_on > 0.0:
			g.draw_rect(vr, Color(0.45, 0.5, 1.0, 0.05 + 0.03 * sin(time * 9.0)))
			for k in 3:
				if randf() < 0.5:
					var a := vr.position + Vector2(randf() * vr.size.x, randf() * vr.size.y)
					var pts := PackedVector2Array([a])
					for j in 5:
						a += Vector2(randf_range(-30, 30), randf_range(-30, 30))
						pts.append(a)
					g.draw_polyline(pts, Color(0.65, 0.7, 1.0, 0.55), 1.2)
		for r in dr.rocks:
			if _vis(r.pos):
				g.draw_set_transform(r.pos, r.rot)
				Art.draw(g, "rock:%d" % r.seed, 1.0)
				g.draw_set_transform(Vector2.ZERO)
	# jumping out: motion-blur ghosts stretch ahead of the hull as it spools up
	for u in sim.units:
		if u.leave_t < 0.0 or not _vis(u.pos, u.length * 3.0):
			continue
		var fv2 := Vector2(sin(u.rot), -cos(u.rot))
		var k2: float = clampf(u.leave_t / 0.7, 0.0, 1.0)
		var col2: Color = DB.TEAMS.get(u.team, DB.TEAMS.blue).e
		for j in 5:
			var gp: Vector2 = u.pos - fv2 * (j + 1) * (6.0 + 22.0 * k2) * u.s
			g.draw_set_transform(gp, u.rot)
			Art.draw(g, u.key, u.s, Color(col2.r, col2.g, col2.b, 0.22 * (1.0 - j / 5.0) * k2))
		g.draw_set_transform(Vector2.ZERO)
		g.draw_line(u.pos, u.pos + fv2 * (40.0 + 160.0 * k2), Color(1, 1, 1, 0.5 * k2), 1.5 + 2.0 * k2, true)
	# battle damage: scorch marks below 66% hull, breaches below 33%, fires on burning or broken capitals
	for u in sim.units:
		if not _vis(u.pos, u.length):
			continue
		var hf: float = u.hp / maxf(1.0, u.maxhp)
		if hf < 0.66:
			var bd: Dictionary = u.d.bounds
			var n_sc := 2 if hf >= 0.33 else 4
			for k in n_sc:
				var sx: float = sin(u.id * 3.1 + k * 12.7) * bd.hw * 0.55
				var sy: float = bd.top + (bd.bot - bd.top) * (0.18 + fposmod(u.id * 0.21 + k * 0.37, 0.64))
				var sp: Vector2 = sim.l2w(u, sx, sy)
				var sr: float = (2.2 + fposmod(k * 1.7, 1.6)) * u.s * (1.4 if u.size == "l" else 1.0)
				g.draw_circle(sp, sr, Color(0.05, 0.04, 0.03, 0.55))
				if hf < 0.33 and k % 2 == 0:
					var fire_phase: float = 0.5 + 0.5 * sin(time * 13.0 + k + u.id)
					g.draw_circle(sp, sr * 0.45, Color(1.0, 0.55, 0.2, 0.5 + 0.3 * fire_phase))
					if u.size == "l":
						# Capital breaches vent a short, directional spray of hot fragments.
						var vent_dir := Vector2(sin(time * 5.0 + k), -0.7).normalized()
						var vent_end: Vector2 = sp + vent_dir * sr * (2.2 + fire_phase)
						g.draw_line(sp, vent_end, Color("#ff9a43", 0.55 * fire_phase), maxf(1.0, sr * 0.22), true)
						g.draw_circle(vent_end, sr * 0.34, Color("#ffd18a", 0.45 * fire_phase))
						g.draw_circle(sp - vent_dir * sr * 0.7, sr * (0.65 + fire_phase * 0.25), Color(0.16, 0.13, 0.12, 0.16))
		if (u.dstate <= 0 and u.fire_t <= 0.0):
			continue
		var b: Dictionary = u.d.bounds
		for k in maxi(u.dstate, 1) + 1:
			var hx: float = sin(u.id * 12.9898 + k * 78.233) * b.hw * 0.6
			var hy: float = b.top + (b.bot - b.top) * (0.2 + fposmod(u.id * 0.37 + k * 0.29, 0.6))
			var fp: Vector2 = sim.l2w(u, hx, hy)
			var fl: float = 0.6 + 0.4 * sin(time * 17.0 + k * 2.1 + u.id)
			g.draw_circle(fp, 3.2 * fl * u.s, Color(1.0, 0.55, 0.15, 0.55))
			g.draw_circle(fp, 1.6 * fl * u.s, Color(1.0, 0.9, 0.55, 0.9))
	# arrows to off-screen arrivals
	var inner := vr.grow(-40.0 / cam.zoom.x)
	for c in sim.callouts:
		if inner.has_point(c.pos):
			continue
		var cc: Vector2 = vr.get_center()
		var q := Vector2(clampf(c.pos.x, inner.position.x, inner.end.x), clampf(c.pos.y, inner.position.y, inner.end.y))
		var dir: Vector2 = (c.pos - cc).normalized()
		var sz: float = 12.0 / cam.zoom.x
		var nrm := Vector2(-dir.y, dir.x)
		var al: float = clampf(c.t, 0.0, 1.0) * (0.7 + 0.3 * sin(time * 8.0))
		g.draw_colored_polygon(PackedVector2Array([q + dir * sz, q - dir * sz * 0.6 + nrm * sz * 0.8, q - dir * sz * 0.6 - nrm * sz * 0.8]), Color(c.col, al))


## Draw a few contextual labels for named vessels only.  All geometry is screen-sized
## through inverse camera scaling, while the anchor follows the ship in world space.
static func vessel_nameplate_mode(vessel_name: String, selected: bool, distance_to_player: float, zoom_level: float, tutorial_force_visible := false) -> int:
	if vessel_name.is_empty():
		return 0
	if selected:
		return 2
	# Scripted tutorial heroes must be identifiable even while the camera is staging the siege.
	if tutorial_force_visible:
		return 1
	if zoom_level < 0.82 or distance_to_player > 460.0:
		return 0
	return 1

func _draw_vessel_nameplates(g: CanvasItem) -> void:
	if sim == null:
		return
	var drawn := 0
	var scale := 1.0 / maxf(0.01, cam.zoom.x)
	# Selected named ships take priority over contextual nearby labels.
	for pass_index in 2:
		for u in sim.units:
			if not u.alive or u.warp_t > 0.0 or u.vessel_name.is_empty():
				continue
			var selected: bool = u == sim.captain or u == sim.cap_focus
			if (pass_index == 0 and not selected) or (pass_index == 1 and selected):
				continue
			var distance_to_player := sim.captain.pos.distance_to(u.pos) if sim.captain != null and sim.captain.alive else 99999.0
			var tutorial_force_visible: bool = bool(sim.cfg.get("tutorial_aggressive", false))
			var mode := vessel_nameplate_mode(u.vessel_name, selected, distance_to_player, zoom_k, tutorial_force_visible)
			if mode == 0 or not _vis(u.pos, u.length + 70.0):
				continue
			if drawn >= 4:
				return
			var label_pos: Vector2 = u.pos + Vector2(0.0, -u.length * 0.5 - 25.0 * scale)
			var box_h := 38.0 if mode == 2 else 23.0
			var box_top := -box_h * 0.5
			var box := Rect2(-91.0, box_top, 182.0, box_h)
			var gold := Color("#ffc861")
			var line_end := label_pos + Vector2(0.0, box_h * 0.5 * scale)
			g.draw_line(u.pos + Vector2(0.0, -u.length * 0.5), line_end, Color(gold, 0.58 if mode == 2 else 0.32), 1.0 * scale, true)
			g.draw_set_transform(label_pos, _screen_rot(), Vector2.ONE * scale)
			# Nameplates are text-only: no filled panel or enclosing border over the battlefield.
			# A restrained dark text outline keeps names readable over bright effects and nebulae.
			var name_pos := Vector2(-88.0, 4.0 if mode == 1 else -5.0)
			var vessel_text: String = u.vessel_name.to_upper()
			g.draw_string_outline(UI.display_bold, name_pos, vessel_text, HORIZONTAL_ALIGNMENT_LEFT, 176.0, 11, 2, Color("#050a10", 0.92))
			g.draw_string(UI.display_bold, name_pos, vessel_text, HORIZONTAL_ALIGNMENT_LEFT, 176.0, 11, gold)
			if mode == 2 and not u.ace.is_empty():
				var commander_text: String = "CMD " + u.ace.to_upper()
				var commander_pos := Vector2(-88.0, 13.0)
				g.draw_string_outline(UI.mono, commander_pos, commander_text, HORIZONTAL_ALIGNMENT_LEFT, 176.0, 8, 2, Color("#050a10", 0.92))
				g.draw_string(UI.mono, commander_pos, commander_text, HORIZONTAL_ALIGNMENT_LEFT, 176.0, 8, Color("#c7d2df", 0.96))
			g.draw_set_transform(Vector2.ZERO)
			drawn += 1

func _draw_top(g: CanvasItem) -> void:
	if sim == null:
		return
	for l in sim.loot:
		if not _vis(l.pos):
			continue
		var fade: float = clampf((45.0 - l.t) / 6.0, 0.0, 1.0)
		g.draw_set_transform(l.pos, time * 0.8 + l.amt)
		if l.kind == "scrap":
			g.draw_rect(Rect2(-3.6, -3.6, 7.2, 7.2), Color(0.55, 0.6, 0.66, fade))
			g.draw_rect(Rect2(-3.6, -0.9, 7.2, 1.8), Color(1.0, 0.6, 0.25, fade))
			g.draw_rect(Rect2(-3.6, -3.6, 7.2, 7.2), Color(0.05, 0.06, 0.08, fade), false, 0.8)
		else:
			g.draw_circle(Vector2.ZERO, 7.0, Color(0.43, 1.0, 0.62, 0.15 * fade))
			g.draw_colored_polygon(PackedVector2Array([Vector2(0, -5), Vector2(4, 0), Vector2(0, 5), Vector2(-4, 0)]), Color(0.43, 1.0, 0.62, fade))
		g.draw_set_transform(Vector2.ZERO)
	_draw_chaos(g)
	var cp: Ent.Unit = sim.captain
	if cp != null and cp.alive:
		var gold := Color("#ffc861")
		if cp.od_t > 0.0:
			g.draw_arc(cp.pos, cp.rad + 10.0, 0, TAU, 40, Color(gold, 0.25 + 0.2 * sin(time * 12.0)), 1.5, true)
		if sim.cap_goal != Vector2.INF and cp.pos.distance_to(sim.cap_goal) > 24.0:
			g.draw_dashed_line(cp.pos, sim.cap_goal, Color(gold, 0.45), 1.0, 5.0)
			g.draw_arc(sim.cap_goal, 7.0, 0, TAU, 20, Color(gold, 0.8), 1.2, true)
			g.draw_circle(sim.cap_goal, 1.6, gold)
	if sim.cap_focus != null and sim.cap_focus.alive:
		var fr: float = maxf(16.0, sim.cap_focus.rad + 8.0) if sim.cap_focus is Ent.Unit else 46.0
		for k in 4:
			var a0: float = time * 1.5 + k * PI / 2.0
			g.draw_arc(sim.cap_focus.pos, fr, a0, a0 + 0.9, 8, Color("#ff5d4d"), 1.6, true)
	if hover.has("pos"):
		if hover.txt == "Attack":
			# a quiet target bracket: four corners that tighten on the ship, no label
			var hr: float = hover.r * (1.0 + 0.06 * sin(time * 6.0))
			for k in 4:
				var a0: float = PI / 4.0 + k * PI / 2.0
				g.draw_arc(hover.pos, hr, a0 - 0.22, a0 + 0.22, 6, Color(hover.col, 0.75), 1.3, true)
		else:
			g.draw_arc(hover.pos, hover.r, 0, TAU, 40, Color(hover.col, 0.6), 1.0, true)
			g.draw_set_transform(hover.pos + Vector2(0, -hover.r - 10).rotated(cam.rotation), _screen_rot())
			g.draw_string(UI.mono, Vector2(-40, 0), hover.txt, HORIZONTAL_ALIGNMENT_CENTER, 80, 11, Color(hover.col, 0.85))
			g.draw_set_transform(Vector2.ZERO)
	if not tutorial_waypoint.is_empty():
		var wp: Vector2 = tutorial_waypoint.pos
		var pulse: float = 0.72 + 0.28 * sin(time * 3.2)
		var relay_mark: bool = tutorial_waypoint.kind == "relay"
		var beacon_col := Color("#1fd4c8") if relay_mark else Color("#ffc861")
		if sim.captain != null and sim.captain.alive:
			g.draw_dashed_line(sim.captain.pos, wp, Color(beacon_col, 0.24), 1.6, 13.0)
		# When the destination is outside the camera, keep a compass chevron pinned
		# just inside the screen edge so the objective never disappears from view.
		var viewport_size := get_viewport_rect().size
		var screen_target := world_to_screen(wp)
		var margin := 52.0
		var inner := Rect2(Vector2(margin, margin), viewport_size - Vector2(margin * 2.0, margin * 2.0))
		if not inner.has_point(screen_target):
			var direction := (screen_target - viewport_size * 0.5).normalized()
			var edge_t := minf((viewport_size.x * 0.5 - margin) / maxf(0.001, absf(direction.x)), (viewport_size.y * 0.5 - margin) / maxf(0.001, absf(direction.y)))
			var edge_world := screen_to_world(viewport_size * 0.5 + direction * edge_t)
			g.draw_set_transform(edge_world, direction.angle() + cam.rotation + PI / 2.0)
			g.draw_colored_polygon(PackedVector2Array([Vector2(0, -13), Vector2(-9, 9), Vector2(0, 5), Vector2(9, 9)]), Color(beacon_col, 0.95))
			g.draw_set_transform(Vector2.ZERO)
		if relay_mark and Art.has("st:relay:blue"):
			g.draw_circle(wp, 58.0 + 8.0 * pulse, Color(beacon_col, 0.10))
			g.draw_set_transform(wp, time * 0.12)
			Art.draw(g, "st:relay:blue", 1.65, Color(1, 1, 1, 0.95))
			g.draw_set_transform(Vector2.ZERO)
		else:
			g.draw_circle(wp, 22.0, Color(beacon_col, 0.16))
		g.draw_arc(wp, 54.0 + 8.0 * pulse, 0.0, TAU, 64, Color(beacon_col, 0.65 * pulse), 2.0, true)
		g.draw_arc(wp, 70.0 + 12.0 * pulse, time * 0.7, time * 0.7 + PI * 1.55, 48, Color(beacon_col, 0.7), 1.8, true)
		g.draw_set_transform(wp + Vector2(0, -158).rotated(cam.rotation), _screen_rot())
		g.draw_string(UI.display_bold, Vector2.ZERO, str(tutorial_waypoint.label), HORIZONTAL_ALIGNMENT_CENTER, 300, 15, Color(beacon_col, 0.98))
		g.draw_set_transform(Vector2.ZERO)
	sim.fx.draw_top(g, _screen_rot())
	for u in sim.units:
		if u.warp_t > 0.0 or not _vis(u.pos, u.length):
			continue
		_hp_bar(g, u, _bar_offset(u, 6), maxf(12.0, u.rad * 2.0))
	for st in sim.stations:
		if _vis(st.pos, 90):
			_hp_bar(g, st, _bar_offset(st, 6), maxf(20.0, st.d.bounds.hw * st.s * 1.4))
	for team in ["blue", "red"]:
		var f: Ent.Flag = sim.flag[team]
		if f.alive and _vis(f.pos, 110):
			_hp_bar(g, f, _bar_offset(f, 2) , 70)
	for m in sim.miners:
		if m.alive and _vis(m.pos):
			_hp_bar(g, m, _bar_offset(m, 4), 14)
	for b in sim.builders:
		if _vis(b.pos):
			_hp_bar(g, b, _bar_offset(b, 4), 16)
	_draw_vessel_nameplates(g)
	# placement ghost
	if not sim.place.is_empty():
		var P: Dictionary = sim.place
		var fp = sim.footprint(P.id)
		var ok: bool = P.msg == ""
		var col = Color(0.43, 1, 0.62) if ok else Color(1, 0.36, 0.3)
		g.draw_set_transform(P.pos, 0)
		Art.draw(g, "st:%s:blue" % P.id, DB.STS.get(P.id, 1.0), Color(1, 1, 1, 0.5))
		g.draw_set_transform(Vector2.ZERO)
		g.draw_circle(P.pos, fp, Color(col, 0.08))
		g.draw_dashed_line(P.pos + Vector2(fp, 0), P.pos + Vector2(fp, 0), col, 1.0)
		g.draw_arc(P.pos, fp, 0, TAU, 48, Color(col, 0.9), 1.4, true)
		if P.ship != "":
			var hd = sim.hull_for("blue", P.ship)
			g.draw_set_transform(P.pos - Vector2(0, fp + 12), 0)
			Art.draw(g, "ship:%s:blue" % hd.id, 0.5, Color(1, 1, 1, 0.4))
			g.draw_set_transform(Vector2.ZERO)
