extends Node
## Bakes every hull, station, turret and asteroid into texture atlas pages once at startup, so
## each ship draws as one textured quad per frame (plus its turrets). Port of render.js `bake`.

signal baked

const K_HULL := 3.0     # atlas px per world unit for hulls (mipmapped for zoom-out)
const K_TUR := 14.0     # atlas px per turret radius
const K_ROCK := 3.0
const PAGE := 4096
const PAD_UNITS := 4.0

## key -> {tex, rect (atlas px), off (top-left in units), k}
var regions: Dictionary = {}
var dot: Texture2D            # soft radial glow, white
var nebula: Texture2D
var is_ready := false

func _ready() -> void:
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
func bake_all() -> void:
	var jobs: Array = []
	for team in ["blue", "red", "pirate", "old", "civ", "green"]:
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
				jobs.append({"key": "tur:%s:%s:%s" % [t, layer, team], "kind": layer, "type": t, "team": team, "k": K_TUR,
					"w": 4.9 * K_TUR, "h": 2.8 * K_TUR, "o": Vector2(1.4, 1.4) * K_TUR, "off": Vector2(-1.4, -1.4)})
	for f in DB.FIELDS:
		for r in f.rocks:
			var sz: float = r.r * 2.8 * K_ROCK
			jobs.append({"key": "rock:%d" % int(r.seed), "kind": "rock", "seed": int(r.seed), "r": r.r, "ore": r.ore, "k": K_ROCK,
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
		if x + w > PAGE:
			x = 0.0
			y += shelf
			shelf = 0.0
		if y + h > PAGE:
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
	for pi in pages.size():
		var used := Vector2.ZERO
		for j in pages[pi]:
			used = used.max(j.pos + Vector2(j.w, j.h) + Vector2(2, 2))
		page_tex.append(await _render_page(pages[pi], Vector2i(ceili(used.x), ceili(used.y))))
	for j in jobs:
		regions[j.key] = {"tex": page_tex[j.page], "rect": Rect2(j.pos, Vector2(j.w, j.h)), "off": j.off, "k": j.k}
	nebula = await _render_nebula()
	is_ready = true
	baked.emit()

func _hull_job(key: String, d: Dictionary, team: String) -> Dictionary:
	var b: Dictionary = d.bounds
	var w: float = (b.hw * 2.0 + PAD_UNITS * 2.0) * K_HULL
	var h: float = (b.bot - b.top + PAD_UNITS * 2.0) * K_HULL
	return {"key": key, "kind": "hull", "def": d, "team": team, "k": K_HULL, "w": w, "h": h,
		"o": Vector2(b.hw + PAD_UNITS, -b.top + PAD_UNITS) * K_HULL, "off": Vector2(-b.hw - PAD_UNITS, b.top - PAD_UNITS)}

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
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _render_nebula() -> Texture2D:
	if headless():
		return null
	var vp := SubViewport.new()
	var k := 1.0
	vp.size = Vector2i(int(DB.W * k), int(DB.H * k))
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
