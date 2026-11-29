extends Node2D
## Renders a lineup of baked hulls and turrets to tests/out/art_test.png (run under a display).
var ok := false
func _ready() -> void:
	await Art.bake_all()
	ok = true
	queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	get_viewport().get_texture().get_image().save_png("res://tests/out/art_test.png")
	print("pages: ", _pages(), " regions: ", Art.regions.size())
	get_tree().quit()
func _pages() -> int:
	var s := {}
	for r in Art.regions.values(): s[r.tex] = 1
	return s.size()
func _draw() -> void:
	if not ok: return
	draw_rect(Rect2(0, 0, 1800, 700), Color("#04060b"))
	var x := 60.0
	for id in ["heimdall", "minotaur", "dominion", "leviathan", "paladin", "bastion", "hive", "tyrant", "halo"]:
		var d: Dictionary = DB.ships[id]
		var s := 2.0
		draw_set_transform(Vector2(x + d.bounds.hw * s, 360), 0.0, Vector2.ONE)
		Art.draw(self, "ship:%s:blue" % id, s)
		for t in d.turrets:
			draw_set_transform(Vector2(x + d.bounds.hw * s, 360) + Vector2(t.x, t.y) * s, -PI / 2, Vector2.ONE)
			Art.draw(self, "tur:%s:barrels:blue" % t.type, t.r * s)
			Art.draw(self, "tur:%s:top:blue" % t.type, t.r * s)
		x += d.bounds.hw * 2 * s + 30
	x = 60
	for id in ["wasp", "lancer", "aegis", "hornet", "prism", "mender", "arc", "sower", "warden", "vanguard", "herald", "wraith", "prospector", "builder"]:
		var d: Dictionary = DB.ships[id]
		var s := 3.0
		draw_set_transform(Vector2(x + d.bounds.hw * s, 640), 0.0, Vector2.ONE)
		Art.draw(self, "ship:%s:red" % id, s)
		for t in d.turrets:
			draw_set_transform(Vector2(x + d.bounds.hw * s, 640) + Vector2(t.x, t.y) * s, -PI / 2, Vector2.ONE)
			Art.draw(self, "tur:%s:barrels:red" % t.type, t.r * s)
			Art.draw(self, "tur:%s:top:red" % t.type, t.r * s)
		x += d.bounds.hw * 2 * s + 24
	draw_set_transform(Vector2.ZERO)
