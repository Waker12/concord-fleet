extends Node2D
## Exports transparent PNGs from the game's own baked hull and turret atlases.
## Run with a real rendering context (the CI workflow uses xvfb, not --headless).

const OUTPUT_DIR := "res://bestiary-art"
const RENDERER_SCRIPT := preload("res://tests/bestiary_ship_renderer.gd")

func _ready() -> void:
	await Art.bake_all()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var exported := 0
	var missing: Array[String] = []
	for id in DB.ships.keys():
		if str(id).contains("+"):
			continue # refit variants keep the same base visual identity in the bestiary
		for faction in _art_factions(str(id)):
			var key := "ship:%s:%s" % [id, faction]
			if not Art.has(key):
				missing.append(key)
				continue
			if await _export_one(str(id), faction):
				exported += 1
	print("[BESTIARY_ART] exported=%d missing=%s" % [exported, ", ".join(missing)])
	if exported < 70:
		push_error("Expected at least 70 faction hull renders; only exported %d" % exported)
		get_tree().quit(1)
		return
	get_tree().quit(0)

func _art_factions(id: String) -> Array[String]:
	if ["kraken", "brood"].has(id):
		return ["old"]
	if ["gnat", "jackal", "magpie", "torch", "scrapmother", "maw", "fighter", "bombercraft"].has(id):
		return ["pirate"]
	return ["blue", "red"]

func _export_one(id: String, faction: String) -> bool:
	var key := "ship:%s:%s" % [id, faction]
	var region: Dictionary = Art.regions[key]
	var scale_value: float = float(region.k)
	var size := Vector2i(ceili(region.rect.size.x), ceili(region.rect.size.y))
	var origin: Vector2 = -region.off * scale_value

	var vp := SubViewport.new()
	vp.name = "Bestiary_" + id + "_" + faction
	vp.size = size
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)

	var renderer := Node2D.new()
	renderer.set_script(RENDERER_SCRIPT)
	renderer.call("configure", id, faction, scale_value, origin)
	vp.add_child(renderer)
	renderer.queue_redraw()

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = vp.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Could not render " + key)
		vp.queue_free()
		await get_tree().process_frame
		return false

	var path := "%s/%s-%s.png" % [OUTPUT_DIR, id, faction]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		push_error("Could not save %s (error %d)" % [path, error])
		vp.queue_free()
		await get_tree().process_frame
		return false
	vp.queue_free()
	await get_tree().process_frame
	return true
