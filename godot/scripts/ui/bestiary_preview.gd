extends Node2D
## Draws a bestiary hull using the same runtime-baked hull and turret atlases as World.

var ship_id := ""
var team := "blue"
var draw_scale := 1.0
var _clock := 0.0
var _redraw_accum := 0.0
const PREVIEW_FPS := 24.0

func _process(delta: float) -> void:
	_clock += delta
	_redraw_accum += delta
	if _redraw_accum >= 1.0 / PREVIEW_FPS:
		_redraw_accum = fmod(_redraw_accum, 1.0 / PREVIEW_FPS)
		queue_redraw()

func configure(id: String, faction: String, scale_value: float) -> void:
	ship_id = id
	team = faction
	draw_scale = scale_value
	queue_redraw()

func _draw() -> void:
	if ship_id == "" or not DB.ships.has(ship_id) or not Art.is_ready:
		return
	var d: Dictionary = DB.ships[ship_id]
	if ship_id == "kraken":
		_draw_kraken_tentacles()
	Art.draw(self, "ship:%s:%s" % [ship_id, team], draw_scale)
	var turret_index := 0
	for turret in d.get("turrets", []):
		var p := Vector2(float(turret.get("x", 0.0)), float(turret.get("y", 0.0))) * draw_scale
		# Slow, continuous idle tracking makes the preview feel alive without a
		# frame-sequenced GIF or the uneven cadence of the old web loops.
		var scan := sin(_clock * 0.72 + turret_index * 1.83) * 0.24
		draw_set_transform(p, -PI / 2.0 + scan)
		Art.draw_offset(self, "tur:%s:barrels:%s" % [str(turret.type), team], float(turret.r) * draw_scale, Vector2.ZERO)
		Art.draw(self, "tur:%s:top:%s" % [str(turret.type), team], float(turret.r) * draw_scale)
		turret_index += 1
	draw_set_transform(Vector2.ZERO)

func _draw_kraken_tentacles() -> void:
	var flesh := Color(0.24, 0.13, 0.3)
	var edge := Color(0.5, 0.3, 0.6)
	var phase := _clock * 0.38 + float(abs(ship_id.hash()) % 100) / 100.0
	for i in 8:
		var bx := -28.0 + i * 8.0
		var p := Vector2(bx, 22.0)
		var dir := Vector2(bx / 70.0, 1.0).normalized()
		var width := 13.0
		for k in 9:
			var sway := sin(i * 1.3 + k * 0.55 + phase) * (0.1 + k * 0.035)
			dir = dir.rotated(sway * 0.5)
			var q := p + dir * 13.0
			draw_line(p * draw_scale, q * draw_scale, flesh, width * draw_scale, true)
			draw_line(p * draw_scale, q * draw_scale, edge, width * 0.35 * draw_scale, true)
			p = q
			width *= 0.86
		draw_circle(p * draw_scale, 2.2 * draw_scale, Color(0.85, 0.35, 1.0, 0.75))
	for ex in [-14.0, 14.0]:
		draw_circle(Vector2(ex, -26.0) * draw_scale, 6.0 * draw_scale, Color(1.0, 0.35, 0.95, 0.25))
		draw_circle(Vector2(ex, -26.0) * draw_scale, 2.6 * draw_scale, Color(1.0, 0.75, 1.0))
