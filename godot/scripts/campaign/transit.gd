class_name TransitView
extends Control
## Hyperspace transit between sectors: streaking stars and a destination caption.

var t := 0.0
var dest := ""
var streaks: Array = []
var ships: Array = []    # hull ids of your fleet: your ship first
var turns := 1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 140:
		streaks.append([r.randf(), r.randf_range(-1.0, 1.0), r.randf_range(0.4, 1.6), r.randf_range(0.2, 0.9)])

func start(to_name: String, fleet: Array = [], n_turns := 1) -> void:
	dest = to_name
	ships = fleet
	turns = n_turns
	t = 0.0
	visible = true

func _process(dt: float) -> void:
	if visible:
		t += dt
		queue_redraw()

func _draw() -> void:
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color("#02060a"))
	var c := vs / 2.0
	var k := minf(1.0, t / 0.6)
	# hyperspace tunnel: blue bands above and below, star streaks rushing past right to left
	for band in [-1.0, 1.0]:
		for i in 6:
			var y: float = c.y + band * (vs.y * 0.32 + i * 10.0 + sin(t * 3.0 + i) * 6.0)
			draw_line(Vector2(0, y), Vector2(vs.x, y), Color(0.3, 0.6, 1.0, 0.05 + 0.03 * i), 6.0 - i * 0.6)
	for s in streaks:
		var x: float = vs.x - fposmod(s[2] * t * 1400.0 + s[0] * vs.x * 3.0, vs.x * 1.4)
		var y2: float = c.y + s[1] * vs.y * 0.42
		var ln: float = 40.0 + 220.0 * k * s[2]
		draw_line(Vector2(x, y2), Vector2(x + ln, y2), Color(0.6, 0.85, 1.0, s[3] * k), 1.0 + s[2], true)
	# your fleet, in formation, facing the direction of travel (right)
	var slots := [Vector2(-52, -62), Vector2(0, -80), Vector2(52, -62), Vector2(-74, 0), Vector2(74, 0), Vector2(-52, 60), Vector2(0, 78), Vector2(52, 60)]
	var scl := 1.6
	for i in ships.size():
		var off: Vector2 = Vector2.ZERO if i == 0 else slots[(i - 1) % 8] * 1.3
		var local := Vector2(-off.y, off.x)   # rotate the formation to face right
		var p: Vector2 = c + local * scl + Vector2(sin(t * 2.0 + i) * 4.0, cos(t * 1.7 + i) * 3.0)
		var key: String = "ship:%s:blue" % ships[i]
		draw_line(p - Vector2(30.0 * scl, 0), p - Vector2((70.0 + 25.0 * sin(t * 20.0 + i)) * scl, 0), Color(0.55, 0.8, 1.0, 0.45), 4.0, true)
		draw_set_transform(p, PI / 2.0)
		Art.draw(self, key, scl * (1.3 if i == 0 else 1.0))
		draw_set_transform(Vector2.ZERO)
	var dur: float = 1.8 + (turns - 1) * 1.4
	if t > dur - 0.35:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.85, 0.95, 1.0, clampf((t - (dur - 0.35)) / 0.35, 0.0, 1.0)))
	var font: Font = UI.display_bold
	var line: String = "IN HYPERSPACE: " + dest.to_upper() + ("  ·  2 TURNS" if turns == 2 else "")
	draw_string(font, Vector2(0, vs.y * 0.88), line, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 26, Color(0.75, 0.95, 1.0, k))
