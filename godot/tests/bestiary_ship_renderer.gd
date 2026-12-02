extends Node2D
## Uses the same baked Art atlas and turret layers as World._draw_body.
## The output is a static bestiary pose; live weapon/engine effects remain gameplay effects.

var ship_id := ""
var team := "blue"
var draw_scale := 3.0
var draw_origin := Vector2.ZERO

func configure(id: String, faction: String, scale_value: float, origin: Vector2) -> void:
	ship_id = id
	team = faction
	draw_scale = scale_value
	draw_origin = origin

func _draw() -> void:
	if not DB.ships.has(ship_id):
		return
	var d: Dictionary = DB.ships[ship_id]
	draw_set_transform(draw_origin)

	# The Kraken's tentacles are drawn by World before its baked mantle hull.
	if ship_id == "kraken":
		_draw_kraken_tentacles()

	Art.draw(self, "ship:%s:%s" % [ship_id, team], draw_scale)

	# Match World._draw_body: each hardpoint uses the game's own barrel and
	# turret-top atlases, in the same default forward-facing pose.
	for turret in d.get("turrets", []):
		var p := draw_origin + Vector2(turret.x, turret.y) * draw_scale
		draw_set_transform(p, -PI / 2.0)
		Art.draw_offset(self, "tur:%s:barrels:%s" % [turret.type, team], turret.r * draw_scale, Vector2.ZERO)
		Art.draw(self, "tur:%s:top:%s" % [turret.type, team], turret.r * draw_scale)

	draw_set_transform(Vector2.ZERO)

func _draw_kraken_tentacles() -> void:
	# Static phase of the same eight-limb travelling wave used by World._tentacles.
	var flesh := Color(0.24, 0.13, 0.3)
	var edge := Color(0.5, 0.3, 0.6)
	var phase := float(abs(ship_id.hash()) % 100) / 100.0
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

	# Pulsing eye lights in the game are dynamic; use their bright/resting phase.
	for ex in [-14.0, 14.0]:
		draw_circle(Vector2(ex, -26.0) * draw_scale, 6.0 * draw_scale, Color(1.0, 0.35, 0.95, 0.25))
		draw_circle(Vector2(ex, -26.0) * draw_scale, 2.6 * draw_scale, Color(1.0, 0.75, 1.0))
