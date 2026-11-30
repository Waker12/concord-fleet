extends Node2D
## Renders every solar-system body to tests/out/planets.png (needs a window).
var ok := false
func _ready() -> void:
	UI.init()
	ok = true
	queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/out/planets.png")
	get_tree().quit()
func _draw() -> void:
	draw_rect(Rect2(0, 0, 1800, 1000), Color("#04060b"))
	var names: Array = PlanetPainter.LOOKS.keys()
	for i in names.size():
		var c := Vector2(110 + (i % 8) * 220, 120 + int(i / 8) * 240)
		var big: bool = ["Jupiter", "Saturn", "Uranus", "Neptune", "Earth"].has(names[i])
		PlanetPainter.draw(self, names[i], c, 70.0 if big else 50.0, Vector2(-0.8, -0.6))
		draw_string(UI.mono, c + Vector2(-60, 115), names[i], HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(0.8, 0.85, 0.9))
