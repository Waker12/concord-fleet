class_name Glyph
extends Control
## Small vector icons for the HUD (drawn, so they stay crisp at any UI scale).
## Names: front, boost, warp, refit, distress, recruit, starmap, research, build, push, hold, retreat,
## scrap, tech, fleet, ship, relay.

var icon := ""
var col := Color.WHITE

static func make(glyph: String, c: Color, px := 22.0) -> Glyph:
	var g := Glyph.new()
	g.icon = glyph
	g.col = c
	g.custom_minimum_size = Vector2(px, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

## Hull type silhouettes (nose up). Weight 1 = outline, 2 = solid, 3 = solid with side armor and a gold edge.
func _hull_icon(name_: String, c: Vector2, s: float, w: float, P: Callable) -> void:
	var parts := name_.split("_")
	var kind: String = parts[1]
	var tier: int = int(parts[2])
	var polys: Array = []
	var extra: Array = []
	match kind:
		"frigate":
			polys.append([[0, -0.42], [0.26, 0.3], [0, 0.16], [-0.26, 0.3]])
			extra.append([[0.2, 0.05], [0.36, 0.22], [0.27, 0.32]])
			extra.append([[-0.2, 0.05], [-0.36, 0.22], [-0.27, 0.32]])
		"destroyer":
			polys.append([[0, -0.46], [0.12, -0.12], [0.15, 0.38], [-0.15, 0.38], [-0.12, -0.12]])
			extra.append([[0.15, 0.0], [0.28, 0.2], [0.15, 0.3]])
			extra.append([[-0.15, 0.0], [-0.28, 0.2], [-0.15, 0.3]])
		"support":
			polys.append([[0, -0.36], [0.24, -0.18], [0.24, 0.3], [-0.24, 0.3], [-0.24, -0.18]])
		"siege":
			polys.append([[0.18, -0.1], [0.22, 0.38], [-0.22, 0.38], [-0.18, -0.1]])
			polys.append([[0.05, -0.46], [0.05, -0.1], [-0.05, -0.1], [-0.05, -0.46]])
			extra.append([[0.22, 0.05], [0.34, 0.12], [0.34, 0.36], [0.22, 0.36]])
			extra.append([[-0.22, 0.05], [-0.34, 0.12], [-0.34, 0.36], [-0.22, 0.36]])
		"cruiser":
			polys.append([[0, -0.44], [0.24, -0.22], [0.3, 0.28], [0, 0.42], [-0.3, 0.28], [-0.24, -0.22]])
			extra.append([[0.3, -0.05], [0.4, 0.05], [0.38, 0.3], [0.3, 0.28]])
			extra.append([[-0.3, -0.05], [-0.4, 0.05], [-0.38, 0.3], [-0.3, 0.28]])
		"battleship":
			polys.append([[0, -0.46], [0.22, -0.3], [0.3, 0.4], [-0.3, 0.4], [-0.22, -0.3]])
			extra.append([[0.3, -0.1], [0.42, -0.02], [0.42, 0.34], [0.3, 0.4]])
			extra.append([[-0.3, -0.1], [-0.42, -0.02], [-0.42, 0.34], [-0.3, 0.4]])
		"carrier":
			polys.append([[0.14, -0.44], [0.32, -0.3], [0.32, 0.42], [-0.32, 0.42], [-0.32, -0.3], [-0.14, -0.44]])
			extra.append([[0.32, -0.1], [0.42, -0.1], [0.42, 0.3], [0.32, 0.3]])
			extra.append([[-0.32, -0.1], [-0.42, -0.1], [-0.42, 0.3], [-0.32, 0.3]])
		"dreadnought":
			polys.append([[0, -0.48], [0.3, -0.24], [0.4, 0.3], [0.2, 0.44], [-0.2, 0.44], [-0.4, 0.3], [-0.3, -0.24]])
		_:
			var hx: Array = []
			for k in 6:
				var a := PI / 6.0 + k * PI / 3.0
				hx.append([cos(a) * 0.4, sin(a) * 0.4])
			polys.append(hx)
	var to := func(arr: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in arr:
			out.append(P.call(q[0], q[1]))
		return out
	if tier >= 3:
		for e in extra:
			draw_colored_polygon(to.call(e), Color(col, 0.85))
	for poly in polys:
		var pts: PackedVector2Array = to.call(poly)
		if tier >= 2:
			draw_colored_polygon(pts, col)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color("#ffd27a") if tier >= 3 else col, w * (0.9 if tier >= 3 else 1.1), true)
	# type marks drawn over the hull
	var dark := Color(0.04, 0.05, 0.08, 0.9) if tier >= 2 else col
	match kind:
		"support":
			draw_line(P.call(0, -0.12), P.call(0, 0.22), dark, w * 1.2)
			draw_line(P.call(-0.12, 0.05), P.call(0.12, 0.05), dark, w * 1.2)
		"battleship":
			draw_circle(P.call(0, -0.12), s * 0.07, dark)
			draw_circle(P.call(0, 0.16), s * 0.07, dark)
		"carrier":
			draw_line(P.call(-0.16, 0.32), P.call(0.16, -0.32), dark, w)
		"dreadnought":
			var st := PackedVector2Array()
			for k in 10:
				var a := -PI / 2.0 + k * PI / 5.0
				st.append(c + Vector2(cos(a), sin(a)) * s * (0.16 if k % 2 == 0 else 0.07) + Vector2(0, s * 0.04))
			draw_colored_polygon(st, dark)

func _draw() -> void:
	var s: float = minf(size.x, size.y)
	var c := size / 2.0
	var w: float = maxf(1.5, s * 0.09)
	var P := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * s
	match icon:
		"front":
			draw_arc(c, s * 0.3, 0, TAU, 28, col, w, true)
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				draw_line(c + d * s * 0.18, c + d * s * 0.46, col, w, true)
			draw_circle(c, s * 0.06, col)
		"boost":
			draw_colored_polygon(PackedVector2Array([P.call(0.08, -0.46), P.call(-0.26, 0.06), P.call(-0.02, 0.06), P.call(-0.1, 0.46), P.call(0.26, -0.08), P.call(0.02, -0.08)]), col)
		"warp":
			for i in 3:
				var x := -0.28 + i * 0.2
				draw_polyline(PackedVector2Array([P.call(x, -0.3), P.call(x + 0.18, 0.0), P.call(x, 0.3)]), Color(col, 0.4 + 0.3 * i), w, true)
		"refit":
			var pts := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0
				var r := 0.42 if i % 2 == 0 else 0.3
				pts.append(c + Vector2(cos(a), sin(a)) * s * r)
			draw_colored_polygon(pts, col)
			draw_circle(c, s * 0.13, Color(0.04, 0.06, 0.09))
		"distress":
			draw_circle(c, s * 0.08, col)
			for k in 2:
				var r := s * (0.22 + k * 0.16)
				draw_arc(c, r, -0.7, 0.7, 12, Color(col, 1.0 - k * 0.35), w, true)
				draw_arc(c, r, PI - 0.7, PI + 0.7, 12, Color(col, 1.0 - k * 0.35), w, true)
		"recruit":
			draw_colored_polygon(PackedVector2Array([P.call(0.3, 0.06), P.call(-0.3, -0.22), P.call(-0.18, 0.06), P.call(-0.3, 0.34)]), col)
			draw_line(P.call(0.2, -0.42), P.call(0.2, -0.14), col, w)
			draw_line(P.call(0.06, -0.28), P.call(0.34, -0.28), col, w)
		"starmap":
			draw_circle(c, s * 0.24, col)
			draw_set_transform(c, -0.35, Vector2(1.0, 0.32))
			draw_arc(Vector2.ZERO, s * 0.44, PI * 0.05, PI * 0.95, 20, col, w, true)
			draw_set_transform(Vector2.ZERO)
		"research":
			for a in [0.0, PI / 3.0, -PI / 3.0]:
				draw_set_transform(c, a, Vector2(1.0, 0.36))
				draw_arc(Vector2.ZERO, s * 0.42, 0, TAU, 28, col, w * 0.8, true)
			draw_set_transform(Vector2.ZERO)
			draw_circle(c, s * 0.09, col)
		"build":
			var hx := PackedVector2Array()
			for i in 7:
				var a := PI / 6.0 + i * PI / 3.0
				hx.append(c + Vector2(cos(a), sin(a)) * s * 0.42)
			draw_polyline(hx, col, w, true)
			draw_line(P.call(0, -0.2), P.call(0, 0.2), col, w)
			draw_line(P.call(-0.2, 0), P.call(0.2, 0), col, w)
		"push", "retreat":
			var dx := 1.0 if icon == "push" else -1.0
			for i in 2:
				var x := (-0.2 + i * 0.24) * dx
				draw_polyline(PackedVector2Array([P.call(x - 0.12 * dx, -0.28), P.call(x + 0.12 * dx, 0.0), P.call(x - 0.12 * dx, 0.28)]), col, w * 1.2, true)
		"hold":
			draw_colored_polygon(PackedVector2Array([P.call(0, -0.4), P.call(0.32, -0.26), P.call(0.28, 0.12), P.call(0, 0.42), P.call(-0.28, 0.12), P.call(-0.32, -0.26)]), col)
		"scrap":
			draw_colored_polygon(PackedVector2Array([P.call(0, -0.38), P.call(0.36, -0.18), P.call(0.36, 0.22), P.call(0, 0.42), P.call(-0.36, 0.22), P.call(-0.36, -0.18)]), col)
			draw_line(P.call(-0.36, -0.18), P.call(0, 0.02), Color(0, 0, 0, 0.4), w * 0.7)
			draw_line(P.call(0.36, -0.18), P.call(0, 0.02), Color(0, 0, 0, 0.4), w * 0.7)
			draw_line(P.call(0, 0.02), P.call(0, 0.42), Color(0, 0, 0, 0.4), w * 0.7)
		"ore":
			draw_colored_polygon(PackedVector2Array([P.call(0, -0.42), P.call(0.28, -0.1), P.call(0.18, 0.38), P.call(-0.2, 0.38), P.call(-0.3, -0.08)]), col)
			draw_line(P.call(0, -0.42), P.call(0, 0.38), Color(1, 1, 1, 0.35), w * 0.6)
			draw_line(P.call(-0.3, -0.08), P.call(0.28, -0.1), Color(0, 0, 0, 0.3), w * 0.6)
		"tech":
			draw_rect(Rect2(P.call(-0.24, -0.24), Vector2(0.48, 0.48) * s), col)
			for i in 3:
				var o := -0.16 + i * 0.16
				draw_line(P.call(o, -0.4), P.call(o, -0.24), col, w * 0.7)
				draw_line(P.call(o, 0.24), P.call(o, 0.4), col, w * 0.7)
				draw_line(P.call(-0.4, o), P.call(-0.24, o), col, w * 0.7)
				draw_line(P.call(0.24, o), P.call(0.4, o), col, w * 0.7)
			draw_rect(Rect2(P.call(-0.1, -0.1), Vector2(0.2, 0.2) * s), Color(0, 0, 0, 0.45))
		"fleet":
			for o in [Vector2(0.18, -0.02), Vector2(-0.2, -0.24), Vector2(-0.2, 0.22)]:
				draw_colored_polygon(PackedVector2Array([P.call(o.x + 0.2, o.y), P.call(o.x - 0.14, o.y - 0.13), P.call(o.x - 0.14, o.y + 0.13)]), col)
		"ship":
			draw_colored_polygon(PackedVector2Array([P.call(0.36, 0), P.call(-0.3, -0.26), P.call(-0.16, 0), P.call(-0.3, 0.26)]), col)
			draw_arc(c, s * 0.46, 0, TAU, 28, Color(col, 0.5), w * 0.6, true)
		"pirate":
			draw_circle(P.call(0, -0.08), s * 0.32, col)
			draw_rect(Rect2(P.call(-0.2, 0.12), Vector2(0.4, 0.26) * s), col)
			draw_circle(P.call(-0.12, -0.1), s * 0.08, Color(0, 0, 0, 0.75))
			draw_circle(P.call(0.12, -0.1), s * 0.08, Color(0, 0, 0, 0.75))
			for i in 3:
				draw_line(P.call(-0.12 + i * 0.12, 0.18), P.call(-0.12 + i * 0.12, 0.38), Color(0, 0, 0, 0.6), w * 0.6)
		_ when icon.begins_with("hull_"):
			_hull_icon(icon, c, s, w, P)
		"rank_light", "rank_medium", "rank_large", "rank_capital":
			# class insignia: one, two, three chevrons; capitals get a star over a wreath bar
			var n: int = {"rank_light": 1, "rank_medium": 2, "rank_large": 3, "rank_capital": 0}[icon]
			draw_circle(c, s * 0.48, Color(0.05, 0.06, 0.09, 0.85))
			draw_arc(c, s * 0.48, 0, TAU, 24, col, w * 0.7, true)
			if n == 0:
				var st := PackedVector2Array()
				for k in 10:
					var a := -PI / 2.0 + k * PI / 5.0
					st.append(c + Vector2(cos(a), sin(a)) * s * (0.3 if k % 2 == 0 else 0.13) + Vector2(0, -s * 0.05))
				draw_colored_polygon(st, col)
				draw_line(P.call(-0.26, 0.28), P.call(0.26, 0.28), col, w * 0.9)
			else:
				var top: float = 0.18 * (n - 1) / 2.0
				for k in n:
					var y0: float = -top + k * 0.18 - 0.05
					draw_polyline(PackedVector2Array([P.call(-0.24, y0), P.call(0, y0 + 0.16), P.call(0.24, y0)]), col, w * 1.1, true)
		"relay":
			draw_colored_polygon(PackedVector2Array([P.call(0, -0.42), P.call(0.3, 0), P.call(0, 0.42), P.call(-0.3, 0)]), col)
			draw_circle(c, s * 0.08, Color(0, 0, 0, 0.5))
