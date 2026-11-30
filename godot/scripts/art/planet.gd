class_name PlanetPainter
extends RefCounted
## Procedural solar-system bodies for sector backdrops and the starmap: lit disc with a terminator
## (night side), atmosphere rim, gas-giant bands and storms, rings, continents, ice caps and craters.

## Look of each body: base, dark, accent colours; style; rings; atmosphere colour (a = 0: none).
const LOOKS := {
	"Earth": {"base": "#2c62b8", "dark": "#173a73", "acc": "#4f8a3c", "style": "earth", "atmo": "#7cc4ff"},
	"Luna": {"base": "#9a9a98", "dark": "#5b5b5a", "acc": "#bdbdba", "style": "rock"},
	"Mars": {"base": "#b5532d", "dark": "#7a3018", "acc": "#d8885e", "style": "mars", "atmo": "#e0906a"},
	"Phobos": {"base": "#7d6e62", "dark": "#4c4139", "acc": "#9c8c7e", "style": "rock"},
	"Deimos": {"base": "#8c7c6c", "dark": "#544a40", "acc": "#a89886", "style": "rock"},
	"Ceres": {"base": "#77736e", "dark": "#47443f", "acc": "#d9d6cf", "style": "rock"},
	"Vesta": {"base": "#8b8378", "dark": "#544e46", "acc": "#aaa197", "style": "rock"},
	"Pallas": {"base": "#6e6a66", "dark": "#43403d", "acc": "#8e8a85", "style": "rock"},
	"Hygiea": {"base": "#5d5a57", "dark": "#383634", "acc": "#7a7672", "style": "rock"},
	"Psyche": {"base": "#9a9590", "dark": "#5c5854", "acc": "#c8c2b8", "style": "rock"},
	"Jupiter": {"base": "#c9a27a", "dark": "#8a6243", "acc": "#e9d7bd", "style": "jupiter", "atmo": "#f0d2a8"},
	"Io": {"base": "#d9c552", "dark": "#9a7b25", "acc": "#a8432a", "style": "io"},
	"Europa": {"base": "#d8cbb4", "dark": "#9c8c74", "acc": "#a5643e", "style": "europa"},
	"Ganymede": {"base": "#8f8478", "dark": "#574e45", "acc": "#c2b8aa", "style": "rock"},
	"Callisto": {"base": "#5d5246", "dark": "#372f27", "acc": "#a89a86", "style": "rock"},
	"Saturn": {"base": "#d8c08a", "dark": "#9c8456", "acc": "#efe2bc", "style": "saturn", "rings": "#d9c89c", "atmo": "#f2e2b8"},
	"Titan": {"base": "#c98a3a", "dark": "#8a5a22", "acc": "#e0a85a", "style": "haze", "atmo": "#e8a24a"},
	"Enceladus": {"base": "#e9eef2", "dark": "#a8b4c0", "acc": "#ffffff", "style": "ice"},
	"Rhea": {"base": "#b4b0aa", "dark": "#74706a", "acc": "#d2cec8", "style": "rock"},
	"Iapetus": {"base": "#b5aa98", "dark": "#3b2f25", "acc": "#d8cfc0", "style": "rock"},
	"Mimas": {"base": "#aaa8a4", "dark": "#6c6a66", "acc": "#c8c6c2", "style": "rock"},
	"Uranus": {"base": "#9ad8dc", "dark": "#5a9ea4", "acc": "#c4eef0", "style": "icegiant", "rings": "#6f8e96", "atmo": "#bff2f4"},
	"Titania": {"base": "#a39a92", "dark": "#625b55", "acc": "#c2b9b0", "style": "rock"},
	"Oberon": {"base": "#8e837a", "dark": "#544c45", "acc": "#a8998c", "style": "rock"},
	"Miranda": {"base": "#b0aca8", "dark": "#6a6662", "acc": "#d0ccc8", "style": "rock"},
	"Neptune": {"base": "#3b62c9", "dark": "#1f3a85", "acc": "#7fa3ee", "style": "icegiant", "atmo": "#8fb4ff"},
	"Triton": {"base": "#d6c2ba", "dark": "#94807a", "acc": "#f0e0d8", "style": "ice"},
	"Pluto": {"base": "#c9a888", "dark": "#7d5f48", "acc": "#efe2d2", "style": "pluto"},
	"Eris": {"base": "#d9d6d2", "dark": "#8f8b86", "acc": "#f4f2ee", "style": "ice"},
	"Sedna": {"base": "#a0442e", "dark": "#5e2418", "acc": "#c87058", "style": "rock"},
	"Makemake": {"base": "#c47f5c", "dark": "#7a4b33", "acc": "#e0a888", "style": "rock"},
}

## Draw `name` at `c`, radius `r`; light comes from direction `ld` (unit vector toward the sun).
static func draw(g: CanvasItem, name: String, c: Vector2, r: float, ld := Vector2(-1, 0), detail := 1.0) -> void:
	var L: Dictionary = LOOKS.get(name, LOOKS.Luna)
	var base := Color(L.base)
	var dark := Color(L.dark)
	var acc := Color(L.acc)
	var seg := clampi(int(r * 0.9), 20, 96)
	var disc := _circle(c, r, seg)
	if L.has("rings"):
		_rings(g, c, r, Color(L.rings), true)
	if L.has("atmo"):
		for i in 4:
			g.draw_circle(c, r * (1.02 + i * 0.03), Color(Color(L.atmo), 0.06 - i * 0.012))
	g.draw_colored_polygon(disc, base)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	match String(L.style):
		"jupiter", "saturn", "icegiant":
			var n := 9 if L.style == "jupiter" else (7 if L.style == "saturn" else 5)
			for i in n:
				var y := -r + (i + 0.5) * 2.0 * r / n + rng.randf_range(-r * 0.05, r * 0.05)
				var h := r * rng.randf_range(0.06, 0.16) * (1.0 if L.style != "icegiant" else 0.6)
				var col: Color = (dark if i % 2 else acc)
				col.a = 0.55 if L.style == "jupiter" else 0.35
				_clip(g, PackedVector2Array([c + Vector2(-r, y - h), c + Vector2(r, y - h), c + Vector2(r, y + h), c + Vector2(-r, y + h)]), disc, col)
			if L.style == "jupiter":
				var sp := c + Vector2(r * 0.25, r * 0.32)
				_clip(g, _ellipse(sp, r * 0.17, r * 0.09, 20), disc, Color("#b5562f"))
				_clip(g, _ellipse(sp, r * 0.11, r * 0.05, 16), disc, Color("#d0784a"))
			if name == "Neptune":
				_clip(g, _ellipse(c + Vector2(-r * 0.2, -r * 0.25), r * 0.12, r * 0.06, 16), disc, Color("#1a2c6a"))
		"earth":
			for i in int(7 * detail) + 2:
				var p := c + Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7)) * r
				_clip(g, _blob(p, r * rng.randf_range(0.14, 0.3), rng), disc, acc)
			for i in int(6 * detail) + 2:
				var p := c + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8)) * r
				_clip(g, _ellipse(p, r * rng.randf_range(0.18, 0.4), r * rng.randf_range(0.04, 0.08), 16), disc, Color(1, 1, 1, 0.55))
			_clip(g, _ellipse(c + Vector2(0, -r * 0.92), r * 0.45, r * 0.12, 20), disc, Color(1, 1, 1, 0.8))
		"mars":
			for i in int(6 * detail) + 2:
				var p := c + Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.6, 0.7)) * r
				_clip(g, _blob(p, r * rng.randf_range(0.1, 0.25), rng), disc, Color(dark, 0.6))
			_clip(g, _ellipse(c + Vector2(0, -r * 0.9), r * 0.3, r * 0.12, 20), disc, Color(1, 1, 1, 0.85))
		"io":
			for i in int(10 * detail) + 3:
				var p := c + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8)) * r
				_clip(g, _circle(p, r * rng.randf_range(0.04, 0.1), 12), disc, acc if i % 3 else Color("#f2ead0"))
		"europa":
			for i in int(8 * detail) + 3:
				var a := rng.randf() * PI
				var p := c + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)) * r
				var d := Vector2(cos(a), sin(a)) * r * rng.randf_range(0.4, 0.9)
				var nn := Vector2(-d.y, d.x).normalized() * maxf(0.6, r * 0.012)
				_clip(g, PackedVector2Array([p - d - nn, p + d - nn, p + d + nn, p - d + nn]), disc, Color(acc, 0.6))
		"haze":
			for i in 4:
				_clip(g, PackedVector2Array([c + Vector2(-r, -r + i * r * 0.5), c + Vector2(r, -r + i * r * 0.5), c + Vector2(r, -r + i * r * 0.5 + r * 0.2), c + Vector2(-r, -r + i * r * 0.5 + r * 0.2)]), disc, Color(acc, 0.25))
		"pluto":
			_clip(g, _blob(c + Vector2(r * 0.15, r * 0.2), r * 0.35, rng), disc, acc)
			_clip(g, _blob(c + Vector2(-r * 0.45, r * 0.1), r * 0.25, rng), disc, Color(dark, 0.7))
		_:
			pass
	if L.style == "rock" or L.style == "ice" or L.style == "pluto":
		for i in int(14 * detail) + 3:
			var p := c + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8)) * r
			var cr := r * rng.randf_range(0.04, 0.13)
			if p.distance_to(c) + cr < r:
				g.draw_circle(p, cr, Color(dark, 0.45))
				g.draw_arc(p, cr, 0, TAU, 12, Color(acc, 0.35), maxf(0.8, cr * 0.18), true)
	# night side: a lune from the limb to the terminator
	g.draw_colored_polygon(_night(c, r, ld, seg), Color(0.0, 0.01, 0.03, 0.78))
	g.draw_arc(c, r, ld.angle() - 1.1, ld.angle() + 1.1, seg, Color(1, 1, 1, 0.18), maxf(1.0, r * 0.02), true)
	if L.has("rings"):
		_rings(g, c, r, Color(L.rings), false)

static func _circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)
	return pts

static func _ellipse(c: Vector2, rx: float, ry: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2(cos(TAU * i / n) * rx, sin(TAU * i / n) * ry))
	return pts

static func _blob(c: Vector2, r: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		pts.append(c + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.6, 1.2))
	return pts

static func _clip(g: CanvasItem, poly: PackedVector2Array, disc: PackedVector2Array, col: Color) -> void:
	for q in Geometry2D.intersect_polygons(poly, disc):
		if q.size() >= 3:
			g.draw_colored_polygon(q, col)

## Night side: the dark half-disc away from the light plus a half-ellipse toward it (a lit crescent).
static func _night(c: Vector2, r: float, ld: Vector2, n: int) -> PackedVector2Array:
	var u := ld.normalized()
	var v := Vector2(-u.y, u.x)
	var pts := PackedVector2Array()
	var half: int = int(n / 2.0)
	for i in half + 1:   # limb on the dark side, from +v through -u to -v
		var t := PI / 2.0 + PI * i / half
		pts.append(c + (u * cos(t) + v * sin(t)) * r)
	var k := -0.28       # terminator bulges slightly into the dark side: a gibbous, mostly lit face
	for i in range(1, half):
		var t := -PI / 2.0 + PI * i / half
		pts.append(c + (u * cos(t) * k + v * sin(t)) * r)
	return pts

static func _rings(g: CanvasItem, c: Vector2, r: float, col: Color, back: bool) -> void:
	for i in 3:
		var rx := r * (1.45 + i * 0.22)
		var ry := rx * 0.22
		var pts := PackedVector2Array()
		for j in 49:
			var a := PI * j / 48.0 + (PI if back else 0.0)
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(-0.35))
		g.draw_polyline(pts, Color(col, 0.55 - i * 0.12), maxf(1.0, r * 0.05), true)
