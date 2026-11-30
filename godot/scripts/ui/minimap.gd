class_name Minimap
extends Control
## Whole-lane overview, horizontal like the rotated lane (you on the left).
## Click or drag to move the camera.

var sim: Sim
var world: World
var landscape = true
var _down = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Minimap: click or drag to move the camera"

func m(p: Vector2) -> Vector2:
	if landscape:
		return Vector2((1.0 - p.y / DB.H) * size.x, p.x / DB.W * size.y)
	return Vector2(p.x / DB.W * size.x, p.y / DB.H * size.y)

func inv(q: Vector2) -> Vector2:
	if landscape:
		return Vector2(q.y / size.y * DB.W, (1.0 - q.x / size.x) * DB.H)
	return Vector2(q.x / size.x * DB.W, q.y / size.y * DB.H)

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	draw_style_box(UI.box(Color(0.016, 0.027, 0.047, 0.85), UI.LINE, 6), Rect2(Vector2.ZERO, size))
	if sim == null:
		return
	for f in sim.fields:
		draw_rect(Rect2(m(f.pos) - Vector2.ONE, Vector2(2, 2)), Color(1, 0.7, 0.28, 0.6))
	for rl in sim.relays:
		var oc: Color = DB.TEAMS[rl.owner].t if rl.owner != "" else Color(0.8, 0.82, 0.86)
		draw_circle(m(rl.pos), 3.0, Color(0, 0, 0, 0.6))
		draw_arc(m(rl.pos), 3.0, 0, TAU, 12, oc, 1.2)
	var a = m(Vector2(0, sim.front))
	var b = m(Vector2(DB.W, sim.front))
	draw_line(a, b, Color(0.94, 0.71, 0.3, 0.7), 1.0)
	for team in ["blue", "red"]:
		var c: Color = DB.TEAMS[team].t
		var f: Ent.Flag = sim.flag[team]
		if f.alive:
			draw_rect(Rect2(m(f.pos) - Vector2(4, 3), Vector2(8, 6)), c)
		for s in sim.stations:
			if s.team == team:
				draw_rect(Rect2(m(s.pos) - Vector2.ONE, Vector2(2, 2)), c)
		for u in sim.units:
			if u.team != team:
				continue
			if team == "red" and u.cl > 0.5 and not sim.detected("blue", u):
				continue
			if u.def.get("cap", 0):
				draw_rect(Rect2(m(u.pos) - Vector2(2.5, 2.5), Vector2(5, 5)), c)
			else:
				draw_rect(Rect2(m(u.pos) - Vector2.ONE, Vector2(2, 2)), c)
	if world != null:
		var r = world.view
		var pts = PackedVector2Array([m(r.position), m(Vector2(r.end.x, r.position.y)), m(r.end), m(Vector2(r.position.x, r.end.y)), m(r.position)])
		draw_polyline(pts, Color(1, 1, 1, 0.75), 1.0)

func _gui_input(ev: InputEvent) -> void:
	if world == null:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_down = ev.pressed
		if ev.pressed:
			_jump(ev.position)
		accept_event()
	elif ev is InputEventMouseMotion and _down:
		_jump(ev.position)
		accept_event()
	elif ev is InputEventScreenTouch:
		_down = ev.pressed
		if ev.pressed:
			_jump(ev.position)
		accept_event()
	elif ev is InputEventScreenDrag:
		_jump(ev.position)
		accept_event()

func _jump(q: Vector2) -> void:
	world.cam_goal = Vector2.INF
	world.cam_vel = Vector2.ZERO
	world.cam.position = inv(q)
	world.manual_t = 3.5
	world._clamp()
