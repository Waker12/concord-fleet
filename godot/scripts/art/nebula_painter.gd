class_name NebulaPainter
extends Node2D
## The battlefield backdrop: soft nebula blobs, dust filaments, stars, a distant planet and a
## vignette. Port of render.js `bakeNebula`. Painted once into a texture.

var k := 1.0

func _draw() -> void:
	var w := DB.W
	var h := DB.H
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	draw_rect(Rect2(0, 0, w, h), Color("#04060b"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var blobs := [Color8(48, 24, 110), Color8(14, 64, 92), Color8(92, 26, 84), Color8(30, 40, 120), Color8(10, 80, 90)]
	var alphas := [0.5, 0.45, 0.3, 0.35, 0.25]
	for i in 9:
		var c: Color = blobs[i % 5]
		var p := Vector2(rng.randf() * w, rng.randf() * h)
		var r := maxf(w, h) * (0.18 + rng.randf() * 0.32)
		var a: float = alphas[i % 5]
		draw_texture_rect(Art.dot, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(c, a * 0.55))
	for i in 5:
		var x := rng.randf() * w
		var y := rng.randf() * h
		var a := rng.randf() * TAU
		var col := Color8(120, 90, 200, 10) if rng.randf() < 0.5 else Color8(70, 160, 190, 10)
		for j in 30:
			var wd := 6.0 + rng.randf() * 18.0
			a += (rng.randf() - 0.5) * 0.6
			var nx := x + cos(a) * 14.0
			var ny := y + sin(a) * 14.0
			draw_line(Vector2(x, y), Vector2(nx, ny), col, wd)
			x = nx
			y = ny
	var count := int(w * h / 260.0)
	for i in count:
		var b := rng.randf()
		var col := Color8(255, 220, 190) if b < 0.15 else (Color8(180, 210, 255) if b > 0.85 else Color8(230, 235, 255))
		col.a = 0.08 + rng.randf() * 0.4
		var s := 0.7 if rng.randf() < 0.97 else 1.3
		draw_rect(Rect2(rng.randf() * w, rng.randf() * h, s, s), col)
	for i in int(w * h / 22000.0):
		var p := Vector2(rng.randf() * w, rng.randf() * h)
		var r := 1.2 + rng.randf() * 1.4
		draw_texture_rect(Art.dot, Rect2(p - Vector2(r, r) * 4.0, Vector2(r, r) * 8.0), false, Color(0.75, 0.83, 1, 0.5))
		draw_rect(Rect2(p.x - r * 3.0, p.y - 0.25, r * 6.0, 0.5), Color(0.78, 0.86, 1, 0.25))
		draw_rect(Rect2(p.x - 0.25, p.y - r * 3.0, 0.5, r * 6.0), Color(0.78, 0.86, 1, 0.25))
	# distant planet off the right edge
	var pc := Vector2(w * 1.13, h * 0.27)
	var pr := minf(w, h) * 0.3
	draw_circle(pc, pr, Color("#141c2e"))
	draw_circle(pc - Vector2(pr * 0.25, pr * 0.15), pr * 0.8, Color(0.17, 0.23, 0.35, 0.6))
	draw_arc(pc, pr + 1.0, PI * 0.62, PI * 1.38, 48, Color(0.47, 0.67, 1, 0.16), 1.5)
	# vignette along the long edges
	for i in 12:
		var t := i / 12.0
		draw_rect(Rect2(0, 0, w * 0.12 * (1.0 - t), h), Color(0, 0, 0, 0.04))
		draw_rect(Rect2(w - w * 0.12 * (1.0 - t), 0, w * 0.12 * (1.0 - t), h), Color(0, 0, 0, 0.04))
