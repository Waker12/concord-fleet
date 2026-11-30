class_name TransitView
extends Control
## Hyperspace transit between sectors: streaking stars and a destination caption.

var t := 0.0
var dest := ""
var streaks: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 140:
		streaks.append([r.randf(), r.randf_range(-1.0, 1.0), r.randf_range(0.4, 1.6), r.randf_range(0.2, 0.9)])

func start(to_name: String) -> void:
	dest = to_name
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
	for s in streaks:
		var a: float = s[0] * TAU
		var d: float = fposmod(s[2] * t * 900.0 + s[0] * 600.0, vs.x * 0.7)
		var dir: Vector2 = Vector2(cos(a), sin(a))
		var p0: Vector2 = c + dir * d
		var p1: Vector2 = c + dir * (d + 30.0 + 160.0 * k * s[2])
		draw_line(p0, p1, Color(0.6, 0.85, 1.0, s[3] * k), 1.0 + s[2], true)
	draw_circle(c, 40.0 + 20.0 * sin(t * 8.0), Color(0.5, 0.8, 1.0, 0.12))
	var font: Font = UI.display_bold
	draw_string(font, Vector2(0, vs.y * 0.82), "JUMPING TO SECTOR: " + dest.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 26, Color(0.75, 0.95, 1.0, k))
