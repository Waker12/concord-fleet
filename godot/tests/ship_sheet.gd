extends Node2D
## Renders chosen hulls big (detail) and small (in-game size, readability check) to
## tests/out/ship_sheet_<name>.png. Needs a window:
##   godot --path . --resolution 1800x900 tests/ship_sheet.tscn -- <name> id1 id2 ...
var ok := false
var ids: Array = []
var big := 3.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var name_ := "sheet"
	if args.size() > 0:
		name_ = args[0]
		ids = args.slice(1)
	if ids.is_empty():
		ids = ["bastion", "minotaur", "heimdall"]
	elif ids.size() == 1 and ids[0] == "@allships":
		ids = ["heimdall", "paladin", "falchion", "condor", "warden", "bombard", "vanguard", "wasp", "anvil", "breacher", "auger", "aegis", "lancer", "hornet", "maw", "kraken"]
	await Art.bake_all()
	# fit the big row into the window width
	var w := 0.0
	for id in ([] if ids[0].begins_with("@") else ids):
		w += DB.ships[id].bounds.hw * 2.0 + 16.0
	var hmax := 1.0
	for id in ([] if ids[0].begins_with("@") else ids):
		hmax = maxf(hmax, DB.ships[id].bounds.bot - DB.ships[id].bounds.top)
	var vs := get_viewport_rect().size
	big = clampf(minf((vs.x - 80.0) / w, (vs.y - 330.0) / hmax), 1.0, 4.5)
	ok = true
	queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	get_viewport().get_texture().get_image().save_png("res://tests/out/ship_sheet_%s.png" % name_)
	print("saved ship_sheet_", name_)
	get_tree().quit()

func _ship(id: String, at: Vector2, s: float, team: String) -> void:
	var d: Dictionary = DB.ships[id]
	draw_set_transform(at, 0.0, Vector2.ONE)
	Art.draw(self, "ship:%s:%s" % [id, team], s)
	for t in d.turrets:
		draw_set_transform(at + Vector2(t.x, t.y) * s, -PI / 2, Vector2.ONE)
		Art.draw(self, "tur:%s:barrels:%s" % [t.type, team], t.r * s)
		Art.draw(self, "tur:%s:top:%s" % [t.type, team], t.r * s)

func _draw() -> void:
	if not ok:
		return
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color("#04060b"))
	var font := ThemeDB.fallback_font
	if ids[0] == "@combatfx":
		seed(20261203)
		var fx := FX.new()
		fx.view = Rect2(Vector2.ZERO, vs)
		fx.font = font
		fx.shake_enabled = false
		fx.slug(Vector2(250, 170), Vector2(520, 170), {"col": DB.WC.kinetic, "sp": 220.0, "len": 22.0, "w": 2.8})
		fx.plasma(Vector2(700, 170), Vector2(980, 170), {"col": DB.WC.laser, "sp": 230.0, "w": 4.0})
		fx.siege_slug(Vector2(1190, 170), Vector2(1530, 170), {"col": DB.WC.hammer, "sp": 145.0, "len": 34.0, "w": 7.0})
		fx.rail_shot(Vector2(230, 470), Vector2(570, 470), {"w": 4.0, "over": 30.0})
		# Target hulls make the impact scale legible against real ship silhouettes.
		draw_set_transform(Vector2(820, 470), 0.0, Vector2.ONE)
		Art.draw(self, "ship:vanguard:blue", 1.25)
		draw_set_transform(Vector2(1190, 470), 0.0, Vector2.ONE)
		Art.draw(self, "ship:vanguard:red", 1.25)
		draw_set_transform(Vector2(1570, 470), 0.0, Vector2.ONE)
		Art.draw(self, "ship:paladin:blue", 1.45)
		draw_set_transform(Vector2(1570, 690), 0.0, Vector2.ONE)
		Art.draw(self, "ship:heimdall:red", 1.0)
		draw_set_transform(Vector2.ZERO)
		fx.impact(Vector2(820, 470), "m", Vector2(740, 410), "ap")
		fx.bridge_hit(Vector2(1190, 470), Vector2(1100, 400))
		fx.impact(Vector2(1570, 470), "l", Vector2(1460, 400), "plasma")
		fx.boom(Vector2(1570, 690), "l")
		# Heimdall's new spinal weapon: show the active beam, a late-stage charge
		# aperture and the distinctive positron disruption on a real hull silhouette.
		draw_set_transform(Vector2(1120, 635), 0.0, Vector2.ONE)
		Art.draw(self, "ship:heimdall:blue", 0.82)
		draw_set_transform(Vector2.ZERO)
		var positron_muzzle := Vector2(1120, 563)
		fx.charges.append({
			"get_pos": func(): return positron_muzzle,
			"dir_get": func(): return Vector2.UP,
			"life": 0.5, "max": 2.6, "col": Color("#a9cfff"),
			"r": 12.0, "grow": true, "style": "positron"
		})
		fx.lance(
			func(): return Vector2(230, 655),
			func(): return -0.13,
			520.0, 1.5,
			{"style": "positron", "w": 18.0, "col": Color("#a9cfff")}
		)
		fx.positron_impact(Vector2(820, 470), Vector2(560, 470))
		fx.update(0.06)
		fx.draw_under(self)
		fx.draw_over(self)
		fx.draw_top(self)
		draw_set_transform(Vector2.ZERO)
		draw_string(font, Vector2(60, 72), "KINETIC BOLT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(650, 72), "PLASMA", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(1150, 72), "STRUCTURAL SIEGE SLUG", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(210, 385), "RAIL IMPACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(720, 385), "DIRECTIONAL / POSITRON IMPACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(1100, 385), "BRIDGE HIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(1490, 385), "HEAVY PLASMA IMPACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(1490, 650), "CAPITAL DESTRUCTION", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(190, 710), "POSITRON DISCHARGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		draw_string(font, Vector2(1050, 710), "CHARGING MUZZLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#c7d0dc"))
		return
	if ids[0] == "@stations":
		var sx := 60.0
		var sy := 130.0
		for sid in (ids.slice(1) if ids.size() > 1 else ["lightdock", "heavydock", "capyard", "gantry", "miningdock", "defense", "lab", "relay", "outpost", "artillery"]):
			var d: Dictionary = DB.stations[sid]
			var s: float = DB.STS.get(sid, 1.0) * 1.7
			var hw: float = maxf(d.bounds.hw, (d.bounds.bot - d.bounds.top) / 2.0) * s
			if sx + hw * 2.0 > vs.x - 20.0:
				sx = 60.0
				sy += 290.0
			var at := Vector2(sx + hw, sy + 20.0 - (d.bounds.top + d.bounds.bot) / 2.0 * s + hw * 0.0)
			draw_set_transform(Vector2.ZERO)
			draw_string(font, Vector2(sx, sy - hw - 8.0), sid, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.75, 0.8))
			draw_set_transform(at, 0.0, Vector2.ONE)
			Art.draw(self, "st:%s:blue" % sid, s)
			for t in d.get("turrets", []):
				draw_set_transform(at + Vector2(t.x, t.y) * s, -PI / 2, Vector2.ONE)
				Art.draw(self, "tur:%s:barrels:blue" % t.type, t.r * s)
				Art.draw(self, "tur:%s:top:blue" % t.type, t.r * s)
			sx += hw * 2.0 + 30.0
		draw_set_transform(Vector2.ZERO)
		return
	if ids[0] == "@turrets":
		# every turret type, big, at three headings (turrets rotate in game, so lighting must hold up)
		var types := ["battery", "quad", "artillery", "cannon", "rail", "lance", "laser", "flak", "pd", "ion", "pod", "prism", "dish", "heal"]
		for i in types.size():
			var cx := 80.0 + (i % 7) * 178.0
			var cy := 120.0 + int(i / 7) * 330.0
			draw_set_transform(Vector2.ZERO)
			draw_string(font, Vector2(cx - 50, cy - 70), types[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.7, 0.75, 0.8))
			for j in 3:
				var a: float = [-PI / 2, 0.0, PI * 0.75][j]
				var at := Vector2(cx - 40.0 + j * 40.0, cy - 20.0 + j * 90.0)
				draw_set_transform(at, 0.0, Vector2.ONE)
				draw_circle(Vector2.ZERO, 21.0, Color("#3a4350"))
				draw_set_transform(at, a, Vector2.ONE)
				Art.draw(self, "tur:%s:barrels:blue" % types[i], 16.0)
				Art.draw(self, "tur:%s:top:blue" % types[i], 16.0)
		draw_set_transform(Vector2.ZERO)
		return
	var x := 40.0
	var top := 40.0
	var tallest := 0.0
	for id in ids:
		var b: Dictionary = DB.ships[id].bounds
		tallest = maxf(tallest, (b.bot - b.top) * big)
	for id in ids:
		var b: Dictionary = DB.ships[id].bounds
		var cx: float = x + b.hw * big
		_ship(id, Vector2(cx, top + 20.0 - b.top * big), big, ("old" if Art.has("ship:%s:old" % id) else ("pirate" if Art.has("ship:%s:pirate" % id) and not Art.has("ship:%s:blue" % id) else "blue")))
		draw_set_transform(Vector2.ZERO)
		var cell_w: float = b.hw * 2.0 * big + 16.0 * big
		var label_w: float = font.get_string_size(id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font, Vector2(x + (cell_w - label_w) * 0.5, top + 14.0), id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 0.75, 0.8))
		x += cell_w
	# in-game size row (zoom ~1.2): what the player actually sees
	x = 40.0
	var y2 := top + tallest + 60.0
	for id in ids:
		var b: Dictionary = DB.ships[id].bounds
		var s := 1.2 * float(DB.U[id].get("sc", 1.0)) if DB.U.has(id) else 1.2
		_ship(id, Vector2(x + b.hw * s, y2 - b.top * s), s, ("old" if Art.has("ship:%s:old" % id) else ("pirate" if Art.has("ship:%s:pirate" % id) and not Art.has("ship:%s:red" % id) else "red")))
		draw_set_transform(Vector2.ZERO)
		var cell_w: float = b.hw * 2.0 * s + 40.0
		var label_y: float = y2 + (b.bot - b.top) * s + 14.0
		var label_w: float = font.get_string_size(id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font, Vector2(x + (cell_w - label_w) * 0.5, label_y), id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 0.75, 0.8))
		x += cell_w
	draw_set_transform(Vector2.ZERO)
	draw_string(font, Vector2(40, y2 - 10.0), "in-game size", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.5, 0.55, 0.6))
