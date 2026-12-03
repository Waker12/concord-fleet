extends Node
## Bakes every hull, station, turret and asteroid into texture atlas pages once at startup, so
## each ship draws as one textured quad per frame (plus its turrets). Port of render.js `bake`.

signal baked
signal bake_progress(stage: String, completed: int, total: int)

# Desktop keeps the high-detail bake. Web/mobile use smaller atlases.
var k_hull := 5.0
var k_tur := 14.0
var k_rock := 3.0
var page_size := 4096
var low_memory_target := false
var atlas_page_count := 0
var atlas_estimated_bytes := 0
var nebula_size := Vector2i.ZERO
const PAD_UNITS := 4.0

## key -> {tex, rect (atlas px), off (top-left in units), k}
var regions: Dictionary = {}
var dot: Texture2D            # soft radial glow, white
var nebula: Texture2D
var is_ready := false

func _ready() -> void:
	low_memory_target = OS.has_feature("web") or OS.has_feature("mobile")
	if low_memory_target:
		# Lower bake density cuts total atlas pixels substantially on Web/mobile.
		# Keep hulls sharper than the nebula; ships are the main gameplay read.
		k_hull = 1.8
		k_tur = 5.0
		k_rock = 1.2
		page_size = 2048
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	dot = gt

func headless() -> bool:
	return DisplayServer.get_name() == "headless"

## Bake everything. Awaitable. In headless runs (tests) no rendering exists, so regions get
## placeholder sizes and textures stay null; the game logic still runs.
func bake_all(benchmark_ship_ids: Array = []) -> void:
	var bake_started_usec := Time.get_ticks_usec()
	var jobs: Array = []
	var benchmark_mode: bool = not benchmark_ship_ids.is_empty()
	var teams: Array = ["blue", "red"] if benchmark_mode else ["blue", "red", "pirate", "old", "civ", "green"]
	for team in teams:
		if benchmark_mode:
			for ship_id_value in benchmark_ship_ids:
				var ship_id: String = str(ship_id_value)
				if DB.ships.has(ship_id):
					jobs.append(_hull_job("ship:" + ship_id + ":" + team, DB.ships[ship_id], team))
			# The benchmark's default simulation still draws the flagship and turret mounts.
			jobs.append(_hull_job("st:flagship:" + team, DB.stations.flagship, team))
			for turret_type in DB.TL.keys():
				for layer in ["barrels", "top"]:
					jobs.append({"key": "tur:%s:%s:%s" % [turret_type, layer, team], "kind": layer, "type": turret_type, "team": team, "k": k_tur,
						"w": 4.9 * k_tur, "h": 2.8 * k_tur, "o": Vector2(1.4, 1.4) * k_tur, "off": Vector2(-1.4, -1.4)})
			continue
		if team == "green":
			for id in DB.TASK_SHIPS:
				jobs.append(_hull_job("ship:" + id + ":green", DB.ships[id], "green"))
			continue
		for id in DB.ships.keys():
			var oldone: bool = ["kraken", "brood"].has(id)
			if (team == "old") != oldone:
				continue
			if team == "civ":
				if id == "mender":
					jobs.append(_hull_job("ship:" + id + ":" + team, DB.ships[id], team))
				continue
			var pir: bool = ["gnat", "jackal", "magpie", "torch", "scrapmother", "maw"].has(id)
			if (team == "pirate") != pir and not (team == "pirate" and ["paladin", "bastion", "fighter", "bombercraft"].has(id)):
				continue
			jobs.append(_hull_job("ship:" + id + ":" + team, DB.ships[id], team))
		for id in DB.stations.keys():
			if team == "pirate" or (team == "old") != (id == "rift") or (team == "civ" and not ["outpost", "miningdock"].has(id)):
				continue
			jobs.append(_hull_job("st:" + id + ":" + team, DB.stations[id], team))
		for t in DB.TL.keys():
			for layer in ["barrels", "top"]:
				jobs.append({"key": "tur:%s:%s:%s" % [t, layer, team], "kind": layer, "type": t, "team": team, "k": k_tur,
					"w": 4.9 * k_tur, "h": 2.8 * k_tur, "o": Vector2(1.4, 1.4) * k_tur, "off": Vector2(-1.4, -1.4)})
	for f in DB.FIELDS:
		for r in f.rocks:
			var sz: float = r.r * 2.8 * k_rock
			jobs.append({"key": "rock:%d" % int(r.seed), "kind": "rock", "seed": int(r.seed), "r": r.r, "ore": r.ore, "k": k_rock,
				"w": sz, "h": sz, "o": Vector2(sz, sz) / 2.0, "off": -Vector2(r.r, r.r) * 1.4})
	# shelf-pack into pages
	jobs.sort_custom(func(a, b): return a.h > b.h)
	var pages: Array = [[]]
	var x := 0.0
	var y := 0.0
	var shelf := 0.0
	for j in jobs:
		var w := ceilf(j.w) + 2.0
		var h := ceilf(j.h) + 2.0
		if x + w > page_size:
			x = 0.0
			y += shelf
			shelf = 0.0
		if y + h > page_size:
			pages.append([])
			x = 0.0
			y = 0.0
			shelf = 0.0
		j.pos = Vector2(x + 1, y + 1)
		j.page = pages.size() - 1
		pages[-1].append(j)
		x += w
		shelf = maxf(shelf, h)
	var page_tex: Array = []
	atlas_page_count = pages.size()
	atlas_estimated_bytes = 0
	var bake_steps: int = pages.size() + 1
	bake_progress.emit("Preparing atlas pages", 0, bake_steps)
	for pi in pages.size():
		var used := Vector2.ZERO
		for j in pages[pi]:
			used = used.max(j.pos + Vector2(j.w, j.h) + Vector2(2, 2))
		var page_dimensions := Vector2i(ceili(used.x), ceili(used.y))
		atlas_estimated_bytes += page_dimensions.x * page_dimensions.y * 4
		bake_progress.emit("Baking atlas page %d/%d" % [pi + 1, pages.size()], pi, bake_steps)
		page_tex.append(await _render_page(pages[pi], page_dimensions))
		bake_progress.emit("Atlas pages complete", pi + 1, bake_steps)
	for j in jobs:
		regions[j.key] = {"tex": page_tex[j.page], "rect": Rect2(j.pos, Vector2(j.w, j.h)), "off": j.off, "k": j.k}
	bake_progress.emit("Baking nebula", pages.size(), bake_steps)
	nebula = await _render_nebula()
	bake_progress.emit("Complete", bake_steps, bake_steps)
	var bake_ms := float(Time.get_ticks_usec() - bake_started_usec) / 1000.0
	print("[CF_ART] low_memory=%s atlas_pages=%d atlas_estimated_mb=%.1f nebula=%s bake_ms=%.1f" % [low_memory_target, atlas_page_count, atlas_estimated_bytes / 1048576.0, str(nebula_size), bake_ms])
	is_ready = true
	baked.emit()

func _hull_job(key: String, d: Dictionary, team: String) -> Dictionary:
	var b: Dictionary = d.bounds
	var w: float = (b.hw * 2.0 + PAD_UNITS * 2.0) * k_hull
	var h: float = (b.bot - b.top + PAD_UNITS * 2.0) * k_hull
	return {"key": key, "kind": "hull", "def": d, "team": team, "k": k_hull, "w": w, "h": h,
		"o": Vector2(b.hw + PAD_UNITS, -b.top + PAD_UNITS) * k_hull, "off": Vector2(-b.hw - PAD_UNITS, b.top - PAD_UNITS)}

func _render_page(jobs: Array, size: Vector2i) -> Texture2D:
	if headless():
		return null
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	var p := Painter.new()
	for j in jobs:
		var job: Dictionary = j.duplicate()
		job.origin = j.pos + j.o
		p.jobs.append(job)
	vp.add_child(p)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.fix_alpha_edges()
	if not low_memory_target:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _render_nebula() -> Texture2D:
	if headless():
		return null
	var vp := SubViewport.new()
	# Nebula detail is low-frequency; half-resolution is visually adequate on phones.
	var k := 0.5 if low_memory_target else 1.0
	nebula_size = Vector2i(int(DB.W * k), int(DB.H * k))
	vp.size = nebula_size
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	var n := NebulaPainter.new()
	n.k = k
	vp.add_child(n)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if not low_memory_target:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Draw a baked region on canvas `ci` centred on the item's origin, at `s` world px per unit.
func draw(ci: CanvasItem, key: String, s: float, mod := Color.WHITE) -> void:
	var r = regions.get(key)
	if r == null or r.tex == null:
		return
	var k: float = r.k
	ci.draw_texture_rect_region(r.tex, Rect2(r.off * s, r.rect.size / k * s), r.rect, mod)

func draw_offset(ci: CanvasItem, key: String, s: float, off_px: Vector2, mod := Color.WHITE) -> void:
	var r = regions.get(key)
	if r == null or r.tex == null:
		return
	var k: float = r.k
	ci.draw_texture_rect_region(r.tex, Rect2(r.off * s + off_px, r.rect.size / k * s), r.rect, mod)

## An AtlasTexture of a baked item, for UI icons.
func icon(key: String) -> Texture2D:
	var r = regions.get(key)
	if r == null or r.tex == null:
		return null
	var a := AtlasTexture.new()
	a.atlas = r.tex
	a.region = r.rect
	return a

func has(key: String) -> bool:
	return regions.has(key)

## Lightweight diagnostics for mobile/WebGPU-memory investigations.
func get_stats() -> Dictionary:
	return {"low_memory": low_memory_target, "atlas_pages": atlas_page_count,
		"atlas_estimated_bytes": atlas_estimated_bytes, "nebula_size": nebula_size,
		"region_count": regions.size()}
