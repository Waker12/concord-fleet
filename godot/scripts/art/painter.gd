class_name Painter
extends Node2D
## Paints hulls, stations, turrets and rocks into a SubViewport once at startup (see ArtBaker).
## Port of art/render.js `bake` and `drawTurret`: lit gradient fills from a top-left key light,
## a dark silhouette border, inner shadow + rim light, mirrored surface decals and panel seams.

const LIGHT := Vector2(-0.42, -0.9)
const OUTLINE := Color("#05070a")
const SHADOW_LEN := 1.1     # how far a raised part's shadow falls (hull units)
const BEVEL := 0.55         # width of the lit / shaded edge bands

var jobs: Array = []   # [{kind, def/type, team, origin(px), k(px per unit)}]

func _draw() -> void:
	for j in jobs:
		match j.kind:
			"hull": _hull(j.def, j.team, j.origin, j.k)
			"barrels": _turret(j.type, j.team, j.origin, j.k, 0)
			"top": _turret(j.type, j.team, j.origin, j.k, 1)
			"rock": _rock(j.seed, j.r, j.ore, j.origin, j.k)
	draw_set_transform(Vector2.ZERO)

# ------------------------------------------------------------------ helpers
static func light_dir() -> Vector2:
	return LIGHT.normalized()

static func part_poly(p: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if p.has("p"):
		for q in p.p:
			out.append(Vector2(q[0], q[1]))
	elif p.has("circ"):
		var c: Array = p.circ
		var n := clampi(int(c[2] * 6.0), 10, 40)
		for i in n:
			var a := TAU * i / n
			out.append(Vector2(c[0] + cos(a) * c[2], c[1] + sin(a) * c[2]))
	return out

static func box_of(pts: PackedVector2Array) -> Rect2:
	var r := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		r = r.expand(q)
	return r

static func grad_color(cols: Array, v: Vector2, box: Rect2) -> Color:
	var c := box.get_center()
	var e := maxf(box.size.x, box.size.y) / 2.0 + 0.5
	var u := clampf(0.5 - (v - c).dot(light_dir()) / (2.0 * e), 0.0, 1.0)
	if u < 0.45:
		return (cols[0] as Color).lerp(cols[1], u / 0.45)
	return (cols[1] as Color).lerp(cols[2], (u - 0.45) / 0.55)

func _lit_poly(pts: PackedVector2Array, cols: Array, box: Rect2, dim := 1.0) -> void:
	if pts.size() < 3:
		return
	var cs := PackedColorArray()
	for q in pts:
		var c := grad_color(cols, q, box)
		cs.append(Color(c.r * dim, c.g * dim, c.b * dim, 1.0))
	if Geometry2D.triangulate_polygon(pts).is_empty():
		draw_colored_polygon(pts, cs[0])
	else:
		draw_polygon(pts, cs)

func _fill(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
		draw_colored_polygon(pts, col)

func _ring(r: Array, col: Color) -> void:
	# [cx, cy, r1, r2, a0, a1]: full ring when a0 is missing
	var cx: float = r[0]; var cy: float = r[1]; var r1: float = r[2]; var r2: float = r[3]
	var w := r1 - r2
	if r.size() < 5 or r[4] == null:
		if r2 <= 0.0:
			draw_circle(Vector2(cx, cy), r1, col)
		else:
			draw_arc(Vector2(cx, cy), (r1 + r2) / 2.0, 0.0, TAU, 48, col, w)
	else:
		draw_arc(Vector2(cx, cy), (r1 + r2) / 2.0, r[4], r[5], 24, col, w)

# ------------------------------------------------------------------ hulls
func _hull(d: Dictionary, team: String, origin: Vector2, k: float) -> void:
	draw_set_transform(origin, 0.0, Vector2(k, k))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d.get("base", d.id))
	var b: Dictionary = d.bounds
	var L: float = b.bot - b.top
	var ow := maxf(0.35, 1.5 / k)
	var parts: Array = d.parts
	var nozzles: Array = []
	for e in d.get("engines", []):
		# engine bell: flared housing that sticks out past the hull edge
		nozzles.append({"c": "D", "p": [[e[0] - e[2] * 1.3, e[1] - 2.8], [e[0] + e[2] * 1.3, e[1] - 2.8], [e[0] + e[2] * 1.22, e[1] + 1.3], [e[0] - e[2] * 1.22, e[1] + 1.3]]})
	var all: Array = nozzles + parts
	var sil := _silhouette(all)
	var shadow_dir := -light_dir() * SHADOW_LEN
	# pass 1: dark silhouette border
	for p in all:
		if DB.GLOWC.has(p.c):
			continue
		if p.has("ring"):
			var rr: Array = p.ring.duplicate()
			rr[2] = rr[2] + ow
			rr[3] = maxf(0.0, rr[3] - ow)
			_ring(rr, OUTLINE)
			continue
		var pts := part_poly(p)
		if pts.size() < 3:
			continue
		_fill(pts, OUTLINE)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, OUTLINE, ow * 2.0, true)
	# pass 2: lit fills and detail
	for idx in all.size():
		var p: Dictionary = all[idx]
		if DB.GLOWC.has(p.c):
			var gc: Color = DB.GLOWC[p.c]
			if p.has("ring"):
				_ring(p.ring, gc)
			else:
				_fill(part_poly(p), gc)
				if p.has("circ"):
					var c: Array = p.circ
					draw_circle(Vector2(c[0], c[1]), c[2] * 1.9, Color(gc, 0.18))
			continue
		var cols: Array = []
		if p.c == "T":
			var t: Dictionary = DB.TEAMS[team]
			cols = [t.l, t.t, t.d]
		else:
			cols = (DB.SHADE_PIRATE if team == "pirate" else (DB.SHADE_OLD if team == "old" else DB.SHADE)).get(p.c, DB.SHADE.D)
		if p.has("ring"):
			_ring(p.ring, cols[1])
			continue
		var pts := part_poly(p)
		if pts.size() < 3:
			continue
		var box := box_of(pts)
		var area := box.size.x * box.size.y
		# raised parts cast a short shadow down-right onto the decks below (clipped to the hull)
		if idx > nozzles.size() and p.c != "V":
			var shadow_offset := shadow_dir * clampf(sqrt(area) / 10.0, 0.45, 1.0)
			_cast_shadow(pts, shadow_offset, sil)
			_cast_shadow(pts, shadow_offset * 0.52, sil)
		# inner shadow: darker fill, then the lit fill inset a little
		var inset: Array = Geometry2D.offset_polygon(pts, -minf(0.9, minf(box.size.x, box.size.y) * 0.18))
		if inset.is_empty():
			_lit_poly(pts, cols, box)
		else:
			_lit_poly(pts, cols, box, 0.66)
			for ip in inset:
				_lit_poly(ip, cols, box)
		if (p.c == "H" or p.c == "P") and area > 40.0 and team != "old":
			_plating(pts, box, rng)
			_details(p, pts, box, rng, idx < nozzles.size() + 3 and L > 60.0 and p.c == "H", L)
		if p.c == "V":
			_radiator_bay(pts, box)
		if p.get("truss", false):
			_exposed_truss(pts, box)
		if p.c == "H" and box.size.x > 6.0 and absf(box.position.x + box.end.x) < 0.6:
			_centerline_ridge(pts, box)
		if (p.c == "H" or p.c == "P") and area > 34.0:
			_micro_grain(pts, box, rng)
		# rim light on edges facing the key light
		var rim_src: PackedVector2Array = inset[0] if not inset.is_empty() else pts
		var rim_a := 0.26 if p.c != "V" else 0.1
		for i in rim_src.size():
			var a2: Vector2 = rim_src[i]
			var b2: Vector2 = rim_src[(i + 1) % rim_src.size()]
			var edge := b2 - a2
			if edge.length() < 0.2:
				continue
			var nrm := Vector2(edge.y, -edge.x).normalized()
			var face := -nrm.dot(light_dir())
			if Geometry2D.is_polygon_clockwise(rim_src):
				face = -face
			if face > 0.15:
				draw_line(a2, b2, Color(1, 1, 1, rim_a * face), BEVEL)
			elif face < -0.15 and p.c != "V":
				draw_line(a2, b2, Color(0, 0, 0, 0.32 * -face), BEVEL)
	# exhaust grime: soot darkening the plating just ahead of each engine
	for e in d.get("engines", []):
		var w: float = e[2]
		var fan := PackedVector2Array([Vector2(e[0] - w * 1.3, e[1] - 1.0), Vector2(e[0] + w * 1.3, e[1] - 1.0), Vector2(e[0] + w * 0.5, e[1] - w * 5.0), Vector2(e[0] - w * 0.5, e[1] - w * 5.0)])
		for piece in sil:
			for q in Geometry2D.intersect_polygons(fan, piece):
				var cs := PackedColorArray()
				for v in q:
					cs.append(Color(0.02, 0.02, 0.03, 0.22 * clampf(1.0 - (e[1] - v.y) / (w * 5.0), 0.0, 1.0)))
				draw_polygon(q, cs)
	# Flush, faceted hardpoints for primary weapons. PD, flak and utility mounts sit directly on deck.
	for t in d.get("turrets", []):
		if ["pd", "flak", "dish", "heal"].has(str(t.get("type", ""))):
			continue
		var r: float = t.r * 1.06
		if r < 2.0:
			continue
		var c := Vector2(t.x, t.y)
		var socket := PackedVector2Array()
		for i in 8:
			socket.append(c + Vector2(cos(TAU * (i + 0.5) / 8.0), sin(TAU * (i + 0.5) / 8.0)) * r)
		for piece in sil:
			for q in Geometry2D.intersect_polygons(socket, piece):
				_fill(q, Color("#252f3c", 0.72))
		var seam := socket.duplicate()
		seam.append(seam[0])
		draw_polyline(seam, Color("#0a0f18", 0.64), 0.62, true)
		draw_polyline(seam, Color("#d6e0eb", 0.12), 0.28, true)
	# nozzle throats glow in the team's engine color even when idle
	var ec: Color = DB.TEAMS[team].e
	for e in d.get("engines", []):
		var w: float = e[2]
		draw_rect(Rect2(e[0] - w * 1.0, e[1] - 1.2, w * 2.0, 2.4), Color("#0b0f15"))
		draw_rect(Rect2(e[0] - w * 0.85, e[1] - 0.3, w * 1.7, 1.5), ec)
		draw_rect(Rect2(e[0] - w * 0.5, e[1] + 0.2, w * 1.0, 0.9), Color(1, 1, 1, 0.9))

func _draw_clipped_line(a: Vector2, b: Vector2, polygon: PackedVector2Array, color: Color, width: float) -> void:
	# Split a segment at every polygon edge intersection; draw only intervals whose midpoint
	# lies inside the polygon. This keeps radiator slats and trusses clipped without shaders.
	var direction := b - a
	var length_sq := direction.length_squared()
	if length_sq <= 0.0001 or polygon.size() < 3:
		return
	var cuts: Array[float] = [0.0, 1.0]
	for i in polygon.size():
		var c: Vector2 = polygon[i]
		var d: Vector2 = polygon[(i + 1) % polygon.size()]
		var edge := d - c
		var denom := direction.cross(edge)
		if absf(denom) < 0.00001:
			continue
		var t := (c - a).cross(edge) / denom
		var u := (c - a).cross(direction) / denom
		if t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0:
			cuts.append(t)
	cuts.sort()
	for i in range(cuts.size() - 1):
		var t0: float = cuts[i]
		var t1: float = cuts[i + 1]
		if t1 - t0 < 0.0001:
			continue
		var mid := a + direction * ((t0 + t1) * 0.5)
		if Geometry2D.is_point_in_polygon(mid, polygon):
			draw_line(a + direction * t0, a + direction * t1, color, width, true)

func _radiator_bay(pts: PackedVector2Array, box: Rect2) -> void:
	var step := 1.35 if box.size.y > 4.0 else 0.95
	var y := box.position.y + 0.6
	while y < box.end.y - 0.3:
		var slat := PackedVector2Array([Vector2(box.position.x - 1.0, y), Vector2(box.end.x + 1.0, y)])
		_draw_clipped_line(slat[0], slat[1], pts, Color("#253142", 0.9), step * 0.46)
		_draw_clipped_line(slat[0] + Vector2(0, -0.18), slat[1] + Vector2(0, -0.18), pts, Color(0.53, 0.63, 0.75, 0.28), 0.22)
		y += step
	var top_edge := PackedVector2Array([Vector2(box.position.x - 0.5, box.position.y + 0.35), Vector2(box.end.x + 0.5, box.position.y + 0.35)])
	_draw_clipped_line(top_edge[0], top_edge[1], pts, Color(0.01, 0.02, 0.04, 0.8), 0.72)

func _exposed_truss(pts: PackedVector2Array, box: Rect2) -> void:
	var x := box.position.x
	while x < box.end.x:
		var a := PackedVector2Array([Vector2(x, box.position.y - 1.0), Vector2(x + 3.5, box.end.y + 1.0)])
		var b := PackedVector2Array([Vector2(x + 3.5, box.position.y - 1.0), Vector2(x, box.end.y + 1.0)])
		_draw_clipped_line(a[0], a[1], pts, Color("#0c1118", 0.82), 0.72)
		_draw_clipped_line(a[0] + Vector2(-0.18, -0.18), a[1] + Vector2(-0.18, -0.18), pts, Color(0.72, 0.79, 0.88, 0.18), 0.24)
		_draw_clipped_line(b[0], b[1], pts, Color("#0c1118", 0.82), 0.72)
		_draw_clipped_line(b[0] + Vector2(0.18, -0.18), b[1] + Vector2(0.18, -0.18), pts, Color(0.72, 0.79, 0.88, 0.18), 0.24)
		x += 3.5

func _centerline_ridge(pts: PackedVector2Array, box: Rect2) -> void:
	var left := PackedVector2Array([Vector2(box.position.x - 1.0, box.position.y - 1.0), Vector2(0, box.position.y - 1.0), Vector2(0, box.end.y + 1.0), Vector2(box.position.x - 1.0, box.end.y + 1.0)])
	var right := PackedVector2Array([Vector2(0, box.position.y - 1.0), Vector2(box.end.x + 1.0, box.position.y - 1.0), Vector2(box.end.x + 1.0, box.end.y + 1.0), Vector2(0, box.end.y + 1.0)])
	for q in Geometry2D.intersect_polygons(pts, left):
		_fill(q, Color(1.0, 0.985, 0.94, 0.075))
	for q in Geometry2D.intersect_polygons(pts, right):
		_fill(q, Color(0.03, 0.055, 0.095, 0.22))

func _micro_grain(pts: PackedVector2Array, box: Rect2, rng: RandomNumberGenerator) -> void:
	var n := mini(18, int(box.size.x * box.size.y / 90.0))
	for i in n:
		var q := Vector2(box.position.x + rng.randf() * box.size.x, box.position.y + rng.randf() * box.size.y)
		if not Geometry2D.is_point_in_polygon(q, pts):
			continue
		var w := 0.3 + rng.randf() * 0.7
		var col := Color(1, 1, 1, 0.055) if rng.randf() < 0.52 else Color(0, 0, 0, 0.075)
		draw_line(q, q + Vector2(w, rng.randf() * 0.16), col, 0.22, true)

# Top-down plating: an armor seam that follows the deck's own outline a little inside its edge, and a
## few panels tinted lighter / darker so a deck reads as assembled plates, not one flat fill.
func _plating(pts: PackedVector2Array, box: Rect2, rng: RandomNumberGenerator) -> void:
	var size := minf(box.size.x, box.size.y)
	if size < 7.0:
		return
	var symm := absf(box.position.x + box.end.x) < 0.6
	var inset: Array = Geometry2D.offset_polygon(pts, -clampf(size * 0.14, 1.4, 3.2))
	for ring in inset:
		var c: PackedVector2Array = ring.duplicate()
		c.append(ring[0])
		draw_polyline(c, Color(0, 0, 0, 0.22), 0.4, true)
		var lit := PackedVector2Array()
		for q in c:
			lit.append(q + Vector2(0.35, 0.35))
		draw_polyline(lit, Color(1, 1, 1, 0.06), 0.3, true)
	# tinted panels, mirrored on symmetric decks, clipped to the part
	var n := mini(6, int(box.size.x * box.size.y / 160.0))
	for i in n:
		var w := 3.0 + rng.randf() * 5.0
		var h := 3.0 + rng.randf() * 6.0
		var x := box.position.x + rng.randf() * maxf(0.1, box.size.x - w)
		var y := box.position.y + rng.randf() * maxf(0.1, box.size.y - h)
		if symm:
			x = absf(x) + 0.6
		var tint := Color(1, 1, 1, 0.045) if rng.randf() < 0.5 else Color(0, 0, 0, 0.07)
		for xx in ([x, -x - w] if symm else [x]):
			var r := PackedVector2Array([Vector2(xx, y), Vector2(xx + w, y), Vector2(xx + w, y + h), Vector2(xx, y + h)])
			for q in Geometry2D.intersect_polygons(r, pts):
				_fill(q, tint)

## Union of every solid part: the hull's outline, used to clip shadows and grime.
func _silhouette(all: Array) -> Array:
	var out: Array = []
	for p in all:
		if DB.GLOWC.has(p.c) or p.has("ring"):
			continue
		var pts := part_poly(p)
		if pts.size() < 3 or Geometry2D.triangulate_polygon(pts).is_empty():
			continue
		var merged := false
		for i in out.size():
			var m: Array = Geometry2D.merge_polygons(out[i], pts)
			if m.size() == 1 or (m.size() > 0 and not Geometry2D.is_polygon_clockwise(m[0]) and m.filter(func(x): return not Geometry2D.is_polygon_clockwise(x)).size() == 1):
				out[i] = m[0] if m.size() == 1 else m.filter(func(x): return not Geometry2D.is_polygon_clockwise(x))[0]
				merged = true
				break
		if not merged:
			out.append(pts)
	return out

func _cast_shadow(pts: PackedVector2Array, off: Vector2, sil: Array) -> void:
	var sh := PackedVector2Array()
	for q in pts:
		sh.append(q + off)
	for piece in sil:
		for q in Geometry2D.intersect_polygons(sh, piece):
			if not Geometry2D.is_polygon_clockwise(q) or true:
				_fill(q, Color(0, 0, 0, 0.36))

func _inside(pts: PackedVector2Array, q: Vector2, m := 0.0) -> bool:
	if not Geometry2D.is_point_in_polygon(q, pts):
		return false
	if m <= 0.0:
		return true
	for o in [Vector2(m, m), Vector2(-m, m), Vector2(m, -m), Vector2(-m, -m)]:
		if not Geometry2D.is_point_in_polygon(q + o, pts):
			return false
	return true

func _details(p: Dictionary, pts: PackedVector2Array, box: Rect2, rng: RandomNumberGenerator, windows: bool, L: float) -> void:
	var area := box.size.x * box.size.y
	var symm := absf(box.position.x + box.end.x) < 0.6
	var n := mini(10, int(area / (120.0 if p.c == "H" else 170.0)))
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 6:
		tries += 1
		var x := box.position.x + rng.randf() * box.size.x
		var y := box.position.y + rng.randf() * box.size.y
		if symm:
			x = absf(x) + 0.8
		if not _inside(pts, Vector2(x, y), 1.6) or (symm and not _inside(pts, Vector2(-x, y), 1.6)):
			continue
		var r := rng.randf()
		var kind := 0 if r < 0.3 else (1 if r < 0.5 else (2 if r < 0.8 else (3 if r < 0.94 else 4)))
		var pw := 2.4 + rng.randf() * 2.2
		var ph := 2.0 + rng.randf() * 2.6
		_decal(kind, Vector2(x, y), pw, ph)
		if symm:
			_decal(kind, Vector2(-x, y), pw, ph)
		placed += 1
	# grime / highlights
	for i in mini(10, int(area / 110.0)):
		var q := Vector2(box.position.x + rng.randf() * box.size.x, box.position.y + rng.randf() * box.size.y)
		if _inside(pts, q, 1.0):
			draw_rect(Rect2(q, Vector2(0.6 + rng.randf() * 1.6, 0.6 + rng.randf() * 1.6)), Color(0, 0, 0, 0.14) if rng.randf() < 0.55 else Color(1, 1, 1, 0.09))
	# panel seams, clipped to the part
	if box.size.y > 14.0:
		var y := box.position.y + 4.0 + rng.randf() * 4.0
		while y < box.end.y:
			for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(box.position.x - 1, y), Vector2(box.end.x + 1, y)]), pts):
				draw_line(seg[0], seg[1], Color(0, 0, 0, 0.24), 0.45)
				draw_line(seg[0] + Vector2(0, 0.42), seg[1] + Vector2(0, 0.42), Color(1, 1, 1, 0.08), 0.35)
			y += 5.0 + rng.randf() * 5.0
	if symm and box.size.y > 12.0:
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(0, box.position.y), Vector2(0, box.end.y)]), pts):
			draw_line(seg[0], seg[1], Color(0, 0, 0, 0.16), 0.44)
	# lit windows give capitals their scale
	# lit portholes in short, evenly spaced rows give capitals their scale (scattered dots read as noise)
	if windows:
		for row in mini(4, int(L / 30.0) + 1):
			var y := box.position.y + 3.0 + rng.randf() * (box.size.y - 6.0)
			var x := box.position.x + 2.0 + rng.randf() * 3.0
			var run := 0
			var warm := rng.randf() < 0.7
			while x < box.end.x - 2.0 and run < 7:
				var q := Vector2(x, y)
				if _inside(pts, q, 1.0) and (not symm or x > 0.6):
					var col := Color(1, 0.925, 0.745, 0.7) if warm else Color(0.667, 0.863, 1, 0.65)
					draw_rect(Rect2(q, Vector2(0.75, 0.5)), col)
					if symm:
						draw_rect(Rect2(Vector2(-x - 0.75, y), Vector2(0.75, 0.5)), col)
					run += 1
				x += 1.7

func _decal(kind: int, c: Vector2, pw: float, ph: float) -> void:
	match kind:
		0:  # vent slats
			for i in 3:
				draw_rect(Rect2(c.x - 1.2, c.y + i * 0.85, 2.4, 0.38), Color(0, 0, 0, 0.42))
				draw_rect(Rect2(c.x - 1.2, c.y + i * 0.85 + 0.38, 2.4, 0.22), Color(1, 1, 1, 0.12))
		1:  # hatch
			draw_circle(c, 0.95, Color(0, 0, 0, 0.26))
			draw_arc(c + Vector2(0.15, 0.15), 0.95, PI * 1.1, PI * 1.9, 8, Color(1, 1, 1, 0.2), 0.25)
			draw_rect(Rect2(c - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), Color(1, 1, 1, 0.18))
		2:  # armor plate
			var r := Rect2(c.x - pw / 2.0, c.y - ph / 2.0, pw, ph)
			draw_rect(r, Color(1, 1, 1, 0.05))
			draw_rect(r, Color(0, 0, 0, 0.34), false, 0.3)
			draw_rect(Rect2(r.position, Vector2(pw, 0.22)), Color(1, 1, 1, 0.14))
		3:  # rivets
			for i in 4:
				draw_circle(Vector2(c.x - 1.35 + i * 0.9, c.y), 0.2, Color(0, 0, 0, 0.4))
		4:  # hazard stripe
			draw_rect(Rect2(c.x - 1.4, c.y - 0.45, 2.8, 0.9), Color(0.12, 0.12, 0.12, 0.5))
			for i in range(-1, 2):
				draw_colored_polygon(PackedVector2Array([Vector2(c.x + i * 0.9 - 0.3, c.y + 0.45), Vector2(c.x + i * 0.9 + 0.15, c.y - 0.45), Vector2(c.x + i * 0.9 + 0.55, c.y - 0.45), Vector2(c.x + i * 0.9 + 0.1, c.y + 0.45)]), Color(0.92, 0.67, 0.24, 0.7))

# ------------------------------------------------------------------ turrets
# Turrets are painted pointing +x with radius 1 (scaled by k). Layer 0 = barrels (they recoil),
# layer 1 = ring + housing (drawn on top). Charge and muzzle glows are drawn live.
static func metal(t: float) -> Color:
	return Color("#c9d2dc").lerp(Color("#8b97a6"), clampf(t * 2.0, 0, 1)) if t < 0.5 else Color("#8b97a6").lerp(Color("#4c5767"), (t - 0.5) * 2.0)

func _bar(oy: float, length: float, w: float, x0 := 0.0) -> void:
	_metal_rect(Rect2(x0, oy - w / 2.0, length, w))
	draw_rect(Rect2(x0 + length - w * 0.55, oy - w * 0.28, w * 0.55, w * 0.56), Color("#0d1117"))

func _metal_rect(r: Rect2) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	draw_polygon(pts, PackedColorArray([metal(0), metal(0), metal(1), metal(1)]))
	draw_rect(r, Color(0.03, 0.04, 0.06, 0.55), false, 0.06)

func _metal_poly(pts: PackedVector2Array) -> void:
	var box := box_of(pts)
	var cs := PackedColorArray()
	for q in pts:
		cs.append(metal((q.y - box.position.y) / maxf(box.size.y, 0.01)))
	draw_polygon(pts, cs)
	var c := pts.duplicate()
	c.append(pts[0])
	draw_polyline(c, Color(0.03, 0.04, 0.06, 0.55), 0.06)

func _base_disc(r: float, col := Color("#2a323d")) -> void:
	draw_circle(Vector2.ZERO, r, col)
	draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color(0.03, 0.04, 0.06, 0.55), 0.06)

## Turret shading assumes light from overhead: flat roofs are lit, sloped armor and the far side of a
## barrel fall off evenly. That stays correct at every heading (turrets spin freely; a baked
## top-left highlight would face the wrong way half the time).
const T_OUT := Color("#0a0d12")
const T_SLOPE := Color("#566170")
const T_ROOF := Color("#9ba6b4")
const T_ROOF_HI := Color("#c3ccd7")
const T_BARREL := Color("#76818f")
const T_BARREL_HI := Color("#c2cbd6")
const T_BAND := Color("#3f4855")
const T_BORE := Color("#06080b")

func _tpoly(pts: PackedVector2Array, col: Color, outline := 0.12) -> void:
	if outline > 0.0:
		var c := pts.duplicate()
		c.append(pts[0])
		draw_polyline(c, T_OUT, outline * 2.0, true)
	_fill(pts, col)

## Armored housing: dark rim, sloped sides, a lit flat roof inset from the edge.
func _housing(outer: PackedVector2Array, inset := 0.17, roof := T_ROOF) -> void:
	_tpoly(outer, T_SLOPE)
	var inner: Array = Geometry2D.offset_polygon(outer, -inset)
	if not inner.is_empty():
		_fill(inner[0], roof)
		var c: PackedVector2Array = inner[0].duplicate()
		c.append(inner[0][0])
		draw_polyline(c, Color(0, 0, 0, 0.28), 0.04, true)

func _rect_pts(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])

## Gun barrel along +x: outline, body, a centered cylinder highlight, cooling bands, muzzle brake, bore.
func _barrel(y: float, x0: float, x1: float, w: float, bands: Array = [], brake := 0.0, bulge := 0.0) -> void:
	_tpoly(_rect_pts(x0, y - w / 2.0, x1, y + w / 2.0), T_BARREL, 0.06)
	if bulge > 0.0:  # fume extractor
		_tpoly(_rect_pts(bulge, y - w * 0.68, bulge + w * 1.6, y + w * 0.68), T_BARREL, 0.05)
		draw_rect(Rect2(bulge, y - w * 0.16, w * 1.6, w * 0.32), T_BARREL_HI)
	draw_rect(Rect2(x0, y - w * 0.15, x1 - x0, w * 0.3), T_BARREL_HI)
	for b in bands:
		draw_rect(Rect2(b, y - w / 2.0, w * 0.35, w), T_BAND)
	if brake > 0.0:
		_tpoly(_rect_pts(x1 - brake, y - w * 0.7, x1, y + w * 0.7), T_BARREL, 0.05)
		draw_rect(Rect2(x1 - brake, y - w * 0.16, brake, w * 0.32), T_BARREL_HI)
		for i in 2:
			draw_rect(Rect2(x1 - brake + brake * (0.22 + i * 0.4), y - w * 0.7, brake * 0.16, w * 1.4), T_BAND)
	draw_rect(Rect2(x1 - w * 0.22, y - w * 0.24, w * 0.22, w * 0.48), T_BORE)

## Short vent slats across a turret roof (axis-aligned along the barrel, so they rotate with it).
func _vents(c: Vector2, n: int) -> void:
	for i in n:
		draw_rect(Rect2(c.x + i * 0.13, c.y - 0.2, 0.06, 0.4), Color(0, 0, 0, 0.45))

func _hatch(c: Vector2, r: float) -> void:
	draw_circle(c, r, T_OUT)
	draw_circle(c, r * 0.8, T_SLOPE)
	draw_circle(c, r * 0.55, T_ROOF_HI)

func _turret(type: String, team: String, origin: Vector2, k: float, layer: int) -> void:
	draw_set_transform(origin, 0.0, Vector2(k, k))
	var tc: Color = DB.TEAMS[team].t
	match type:
		"battery":  # twin heavy guns: wedge mantlet, rear ammo bustle
			if layer == 0:
				for sd in [-1.0, 1.0]:
					_barrel(sd * 0.38, 0.7, 3.0, 0.27, [1.35, 2.0], 0.36)
			else:
				_housing(_rect_pts(-1.34, -0.46, -0.8, 0.46), 0.1)
				_housing(PackedVector2Array([Vector2(-1.0, -0.64), Vector2(-0.76, -0.88), Vector2(0.42, -0.88), Vector2(0.95, -0.52), Vector2(0.95, 0.52), Vector2(0.42, 0.88), Vector2(-0.76, 0.88), Vector2(-1.0, 0.64)]))
				_housing(_rect_pts(0.62, -0.66, 1.08, 0.66), 0.1, T_SLOPE.lightened(0.12))
				_hatch(Vector2(-0.42, -0.4), 0.2)
				draw_rect(Rect2(-0.6, 0.28, 0.4, 0.2), T_OUT)
				_vents(Vector2(-0.18, -0.1), 3)
				draw_rect(Rect2(-1.3, -0.12, 0.14, 0.24), tc)
		"quad":  # four guns in a broad turret with side cheeks
			if layer == 0:
				for yy in [-0.56, -0.19, 0.19, 0.56]:
					_barrel(yy, 0.8, 2.9, 0.17, [1.6], 0.0)
			else:
				_housing(_rect_pts(-1.3, -0.5, -0.86, 0.5), 0.1)
				_housing(PackedVector2Array([Vector2(-1.0, -0.72), Vector2(-0.7, -1.0), Vector2(0.6, -1.0), Vector2(0.96, -0.68), Vector2(0.96, 0.68), Vector2(0.6, 1.0), Vector2(-0.7, 1.0), Vector2(-1.0, 0.72)]))
				_housing(_rect_pts(0.66, -0.66, 1.06, 0.66), 0.08, T_SLOPE.lightened(0.12))
				_hatch(Vector2(-0.45, -0.45), 0.2)
				_vents(Vector2(-0.3, 0.2), 4)
				draw_rect(Rect2(-1.26, -0.12, 0.14, 0.24), tc)
		"artillery":  # three long guns with fume extractors, long armored casemate
			if layer == 0:
				for yy in [-0.42, 0.0, 0.42]:
					_barrel(yy, 0.85, 3.3, 0.26, [1.2], 0.3, 1.75)
			else:
				_housing(_rect_pts(-1.42, -0.5, -1.0, 0.5), 0.1)
				_housing(PackedVector2Array([Vector2(-1.2, -0.56), Vector2(-0.94, -0.94), Vector2(0.5, -0.96), Vector2(1.0, -0.62), Vector2(1.0, 0.62), Vector2(0.5, 0.96), Vector2(-0.94, 0.94), Vector2(-1.2, 0.56)]), 0.2)
				_housing(_rect_pts(0.7, -0.72, 1.12, 0.72), 0.1, T_SLOPE.lightened(0.12))
				_hatch(Vector2(-0.5, -0.5), 0.2)
				_hatch(Vector2(-0.5, 0.5), 0.16)
				_vents(Vector2(-0.05, -0.2), 4)
				draw_rect(Rect2(-1.38, -0.14, 0.14, 0.28), tc)
		"pod":  # missile box: hatch grid, rotation-proof flat shading
			if layer == 1:
				_housing(_rect_pts(-0.86, -0.88, 0.96, 0.88), 0.14)
				for i in 3:
					for j in 2:
						var q := Vector2(0.16 + j * 0.44, -0.56 + i * 0.56)
						draw_circle(q, 0.19, T_OUT)
						draw_circle(q, 0.1, Color("#ff9a3c"))
				draw_rect(Rect2(-0.74, -0.7, 0.16, 1.4), tc)
		"ion":
			if layer == 0:
				_barrel(0.0, 0.5, 2.2, 0.5, [], 0.0)
				for x in [0.9, 1.3, 1.7]:
					draw_rect(Rect2(x, -0.3, 0.14, 0.6), Color(0.435, 0.612, 1, 0.75))
			else:
				var oct := PackedVector2Array()
				for i in 8:
					oct.append(Vector2(cos(TAU * (i + 0.5) / 8.0), sin(TAU * (i + 0.5) / 8.0)) * 0.98)
				_housing(oct, 0.18)
				for kk in [0.62, 0.42]:
					draw_arc(Vector2.ZERO, kk, 0, TAU, 32, Color(0.435, 0.612, 1, 0.7), 0.1)
				draw_circle(Vector2.ZERO, 0.24, Color("#d8e6ff"))
		"dish":
			if layer == 1:
				_hatch(Vector2.ZERO, 0.62)
				var pts := PackedVector2Array()
				for i in 9:
					var t := -1.0 + i / 4.0
					pts.append(Vector2(0.2 + (1.0 - t * t) * 1.1, t * 1.25))
				for i in 9:
					var t := 1.0 - i / 4.0
					pts.append(Vector2(-0.2 + (1.0 - t * t) * 0.8, t * 1.05))
				_tpoly(pts, T_ROOF)
				draw_rect(Rect2(0.2, -0.05, 1.1, 0.1), T_ROOF_HI)
		"heal":
			if layer == 1:
				_hatch(Vector2.ZERO, 1.0)
				draw_circle(Vector2.ZERO, 0.52, DB.WC.heal)
				draw_circle(Vector2.ZERO, 0.22, Color(1, 1, 1, 0.85))
		"cannon":  # one heavy gun, angled single-gun turret
			if layer == 0:
				_barrel(0.0, 0.75, 2.9, 0.44, [1.45], 0.5)
			else:
				_housing(_rect_pts(-1.22, -0.42, -0.8, 0.42), 0.09)
				_housing(PackedVector2Array([Vector2(-0.96, -0.62), Vector2(-0.62, -0.9), Vector2(0.36, -0.84), Vector2(1.0, -0.36), Vector2(1.0, 0.36), Vector2(0.36, 0.84), Vector2(-0.62, 0.9), Vector2(-0.96, 0.62)]))
				_hatch(Vector2(-0.38, -0.38), 0.19)
				draw_rect(Rect2(-1.18, -0.1, 0.13, 0.2), tc)
		"rail":  # twin flat rails with a glowing gap
			if layer == 0:
				for sd in [-1.0, 1.0]:
					_tpoly(_rect_pts(0.6, sd * 0.32 - 0.13, 2.3, sd * 0.32 + 0.13), T_BARREL, 0.06)
					draw_rect(Rect2(0.6, sd * 0.32 - 0.04, 1.7, 0.08), T_BARREL_HI)
				draw_rect(Rect2(0.8, -0.07, 1.45, 0.14), Color(DB.GLOWC.rail, 0.7))
				for x in [1.1, 1.6, 2.05]:
					draw_rect(Rect2(x, -0.48, 0.1, 0.96), T_BAND)
			else:
				_housing(PackedVector2Array([Vector2(-1.1, 0.0), Vector2(-0.88, -0.58), Vector2(0.9, -0.64), Vector2(1.04, -0.42), Vector2(1.04, 0.42), Vector2(0.9, 0.64), Vector2(-0.88, 0.58)]))
				_hatch(Vector2(-0.4, 0.0), 0.18)
				draw_rect(Rect2(-0.86, -0.1, 0.13, 0.2), tc)
		"lance":  # heavy beam emitter with focusing rings on a hex housing
			if layer == 0:
				_barrel(0.0, 0.6, 2.8, 0.46, [], 0.0)
				draw_rect(Rect2(0.7, -0.06, 2.0, 0.12), Color(DB.WC.lance, 0.75))
				for x in [1.2, 1.7, 2.2]:
					_tpoly(_rect_pts(x, -0.33, x + 0.16, 0.33), T_ROOF, 0.04)
				_tpoly(_rect_pts(2.55, -0.34, 2.8, 0.34), T_SLOPE, 0.05)
			else:
				var hex := PackedVector2Array()
				for i in 6:
					hex.append(Vector2(cos(TAU * i / 6.0), sin(TAU * i / 6.0)) * 0.98)
				_housing(hex, 0.18)
				draw_circle(Vector2(-0.1, 0), 0.26, T_OUT)
				draw_circle(Vector2(-0.1, 0), 0.16, Color(DB.WC.lance, 0.9))
				draw_rect(Rect2(-0.9, -0.1, 0.13, 0.2), tc)
		"laser":  # compact dome with a lensed emitter
			if layer == 0:
				_barrel(0.0, 0.5, 2.0, 0.36, [1.2], 0.0)
				draw_rect(Rect2(1.78, -0.2, 0.22, 0.4), DB.WC.laser)
			else:
				var oct := PackedVector2Array()
				for i in 8:
					oct.append(Vector2(cos(TAU * (i + 0.5) / 8.0), sin(TAU * (i + 0.5) / 8.0)) * 0.88)
				_housing(oct, 0.2)
				_housing(_rect_pts(0.42, -0.34, 0.92, 0.34), 0.06, T_SLOPE.lightened(0.12))
				draw_circle(Vector2(-0.22, 0), 0.16, Color(DB.WC.laser, 0.85))
				draw_rect(Rect2(-0.8, -0.08, 0.12, 0.16), tc)
		"flak":  # low-profile welded octagonal casemate, no circular bullseye drums
			if layer == 0:
				for sd in [-1.0, 1.0]:
					_barrel(sd * 0.28, 0.7, 1.5, 0.24, [], 0.22)
			else:
				for sd in [-1.0, 1.0]:
					var mag := PackedVector2Array([
						Vector2(-0.38, sd * 0.48), Vector2(-0.18, sd * 0.72), Vector2(0.12, sd * 0.72),
						Vector2(0.32, sd * 0.48), Vector2(0.22, sd * 0.30), Vector2(-0.28, sd * 0.30)
					])
					_housing(mag, 0.12, T_SLOPE)
				_housing(PackedVector2Array([Vector2(-0.92, -0.46), Vector2(-0.62, -0.78), Vector2(0.46, -0.78), Vector2(0.86, -0.46), Vector2(0.86, 0.46), Vector2(0.46, 0.78), Vector2(-0.62, 0.78), Vector2(-0.92, 0.46)]), 0.16)
				_housing(_rect_pts(0.58, -0.52, 1.08, 0.52), 0.1, T_SLOPE.lightened(0.08))
				_vents(Vector2(-0.12, -0.12), 3)
				draw_rect(Rect2(-0.88, -0.1, 0.12, 0.2), tc)
		"pd":  # rotary close-in gun: barrel cluster with a clamp, small radar box behind
			if layer == 0:
				_tpoly(_rect_pts(0.45, -0.24, 1.9, 0.24), T_BARREL, 0.06)
				for yy in [-0.13, 0.0, 0.13]:
					draw_rect(Rect2(0.45, yy - 0.035, 1.45, 0.07), T_BARREL_HI if yy == 0.0 else T_BAND)
				_tpoly(_rect_pts(1.15, -0.28, 1.32, 0.28), T_SLOPE, 0.04)
				draw_rect(Rect2(1.78, -0.12, 0.12, 0.24), T_BORE)
			else:
				var oct := PackedVector2Array()
				for i in 8:
					oct.append(Vector2(cos(TAU * (i + 0.5) / 8.0), sin(TAU * (i + 0.5) / 8.0)) * 0.72)
				_housing(oct, 0.16)
				_housing(_rect_pts(-0.95, -0.3, -0.55, 0.3), 0.06, T_SLOPE.lightened(0.1))
				draw_circle(Vector2(0.05, 0), 0.14, T_OUT)
		"tether":  # forked claw emitter that throws a latching beam
			if layer == 0:
				for sd in [-1.0, 1.0]:
					_tpoly(PackedVector2Array([Vector2(0.5, sd * 0.2), Vector2(1.5, sd * 0.5), Vector2(1.9, sd * 0.3), Vector2(1.7, sd * 0.16), Vector2(1.3, sd * 0.3), Vector2(0.5, sd * 0.06)]), T_BARREL, 0.05)
				draw_circle(Vector2(1.45, 0), 0.17, DB.WC.warp)
			else:
				var hx := PackedVector2Array()
				for i in 6:
					hx.append(Vector2(cos(TAU * i / 6.0), sin(TAU * i / 6.0)) * 0.85)
				_housing(hx, 0.18)
				draw_circle(Vector2.ZERO, 0.28, T_OUT)
				draw_circle(Vector2.ZERO, 0.19, DB.WC.warp)
		"prism":  # crystal focus on an octagonal pedestal
			if layer == 0:
				draw_colored_polygon(PackedVector2Array([Vector2(0.1, 0), Vector2(0.9, -0.5), Vector2(2, 0), Vector2(0.9, 0.5)]), Color(DB.WC.beam, 0.85))
				draw_colored_polygon(PackedVector2Array([Vector2(0.5, -0.03), Vector2(0.95, -0.32), Vector2(1.5, -0.03)]), Color(1, 1, 1, 0.55))
			else:
				var oct := PackedVector2Array()
				for i in 8:
					oct.append(Vector2(cos(TAU * (i + 0.5) / 8.0), sin(TAU * (i + 0.5) / 8.0)) * 0.9)
				_housing(oct, 0.2)
				draw_circle(Vector2.ZERO, 0.3, Color(DB.WC.beam, 0.9))
				draw_circle(Vector2.ZERO, 0.12, Color(1, 1, 1, 0.8))
		_:
			if layer == 1:
				_hatch(Vector2.ZERO, 0.9)

# ------------------------------------------------------------------ asteroids
func _rock(rseed: int, r: float, ore: bool, origin: Vector2, k: float) -> void:
	draw_set_transform(origin, 0.0, Vector2(k, k))
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed * 7919 + 3
	var n := 9 + rng.randi() % 5
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var rr := r * (0.72 + rng.randf() * 0.34)
		pts.append(Vector2(cos(a) * rr, sin(a) * rr * (0.8 + rng.randf() * 0.2)))
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_colored_polygon(pts, Color("#07090c"))
	draw_polyline(closed, Color("#07090c"), 1.4)
	var cols := [Color("#9a8d7c"), Color("#5d544a"), Color("#221e1a")] if ore else [Color("#8f8a84"), Color("#55504b"), Color("#1e1c1a")]
	_lit_poly(pts, cols, Rect2(-r, -r, r * 2, r * 2))
	for i in int(4 + r / 3.0):
		var c := Vector2((rng.randf() - 0.5) * r * 1.4, (rng.randf() - 0.5) * r * 1.2)
		var cr := r * (0.1 + rng.randf() * 0.18)
		if Geometry2D.is_point_in_polygon(c, pts):
			draw_circle(c, cr, Color(0, 0, 0, 0.28))
			draw_arc(c + Vector2(0.4, 0.4), cr, PI * 0.1, PI * 0.9, 10, Color(1, 0.94, 0.86, 0.16), 0.7)
	if ore:
		for i in int(3 + r / 4.0):
			var c := Vector2((rng.randf() - 0.5) * r * 1.3, (rng.randf() - 0.5) * r * 1.1)
			var ln := r * (0.2 + rng.randf() * 0.35)
			var a := rng.randf() * PI
			if Geometry2D.is_point_in_polygon(c, pts):
				draw_line(c, c + Vector2(cos(a), sin(a)) * ln, Color(1, 0.7, 0.28, 0.85), 0.9 + rng.randf())
				draw_circle(c, 0.9 + rng.randf() * 0.9, Color(1, 0.78, 0.47, 0.9))
	draw_polyline(closed, Color(0, 0, 0, 0.35), 1.6)
