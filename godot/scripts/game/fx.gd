class_name FX
extends RefCounted
## Effects engine, ported from art/fx.js. Short, readable effects: lines and dots with additive
## glow, no bloom. Everything lives in plain arrays (pooled by reuse of Dictionaries) and is drawn
## by World's layers: draw_under (normal blend), draw_over (additive), draw_top (normal blend).

var t = 0.0
var q: Array = []          # scheduled callbacks [{at, fn}]
var bolts: Array = []
var beams: Array = []
var parts: Array = []
var flashes: Array = []
var missiles: Array = []
var charges: Array = []
var chunks: Array = []
var waves: Array = []
var specials: Array = []
var novas: Array = []
var shake = 0.0
var shake_enabled = true
var view = Rect2(-1e6, -1e6, 2e6, 2e6)   # world rect on screen, for culling and sound
var font: Font
var spark_segments_last_draw := 0
var spark_batches_last_draw := 0
var _spark_points := PackedVector2Array()
var _spark_colors := PackedColorArray()

static func rnd(a: float, b: float) -> float:
	return randf_range(a, b)

static func V(v: Variant) -> Variant:
	return v.call() if v is Callable else v

func visible(p: Vector2, m := 60.0) -> bool:
	return view.grow(m).has_point(p)

func at(dt: float, fn: Callable) -> void:
	q.append({"at": t + dt, "fn": fn})

func snd(name: String, pos: Variant = null, vol := 0.0) -> void:
	if pos != null and not view.grow(420.0).has_point(pos):
		return
	Audio.play(name, pos, vol)

func kick(v: float) -> void:
	if shake_enabled:
		shake = maxf(shake, v)

func clear() -> void:
	for a in [q, bolts, beams, parts, flashes, missiles, charges, chunks, waves, specials, novas]:
		a.clear()

# ------------------------------------------------------------------ primitives
func spark(p: Vector2, n: int, col: Color, sp := 180.0, life := 0.32) -> void:
	if not visible(p):
		return
	n = BattlePerf.consume_fx("particles", n)
	for i in n:
		var a = rnd(0, TAU)
		var v = rnd(sp * 0.3, sp)
		parts.append({"k": "spark", "p": p, "v": Vector2(cos(a), sin(a)) * v, "life": rnd(life * 0.5, life), "max": life, "col": col})

func smoke(p: Vector2, n: int, r := 5.0, life := 0.8) -> void:
	if not visible(p):
		return
	n = BattlePerf.consume_fx("particles", n)
	for i in n:
		parts.append({"k": "smoke", "p": p + Vector2(rnd(-r, r), rnd(-r, r)), "v": Vector2(rnd(-14, 14), rnd(-14, 14)), "life": rnd(life * 0.6, life), "max": life, "r": rnd(r * 0.6, r)})

func flash(p: Vector2, r: float, col: Color, life := 0.08) -> void:
	if visible(p, r + 20.0) and BattlePerf.consume_fx("flashes") > 0:
		flashes.append({"k": "dot", "p": p, "r": r, "col": col, "life": life, "max": life})

func ring(p: Vector2, r0: float, r1: float, col: Color, life := 0.4, w := 1.6) -> void:
	if visible(p, r1 + 10.0) and BattlePerf.consume_fx("rings") > 0:
		flashes.append({"k": "ring", "p": p, "r0": r0, "r1": r1, "col": col, "life": life, "max": life, "w": w})

func shield_hit(e: Callable, a: float, cal := "m") -> void:
	var C: Array = {"s": [0.35, 1.2, 0.22], "m": [0.52, 1.8, 0.24], "l": [0.62, 2.4, 0.32]}.get(cal, [0.52, 1.8, 0.24])
	flashes.append({"k": "shield", "e": e, "a": a, "span": C[0], "lw": C[1], "life": C[2], "max": C[2], "big": cal == "l"})
	# A quick expanding ripple makes shield hits read as energy absorption, not hull damage.
	var q0: Dictionary = e.call()
	var hit_pos: Vector2 = q0.c + Vector2(cos(a) * q0.rx, sin(a) * q0.ry)
	flash(hit_pos, 4.0 if cal == "s" else (7.0 if cal == "m" else 12.0), Color("#a9eaff"), 0.12 if cal != "l" else 0.18)
	ring(hit_pos, 2.0, 8.0 if cal == "s" else (14.0 if cal == "m" else 23.0), Color("#74cfff"), 0.2 if cal != "l" else 0.3, 1.2 if cal != "l" else 2.0)
	if cal == "l":
		kick(1.4)

## Directional hull impacts: spark showers follow the incoming shot, making hits
## readable in crowded battles without adding expensive screen-wide effects.
func impact(p: Vector2, cal := "m", from := Vector2.INF, weapon_type := "kinetic") -> void:
	if not visible(p):
		return
	var incoming := (p - from).normalized() if from != Vector2.INF and p.distance_squared_to(from) > 0.01 else Vector2.RIGHT
	var side := Vector2(-incoming.y, incoming.x)
	var col := Color("#ffc078")
	match weapon_type:
		"laser", "ion", "beam", "wave":
			col = Color("#8feaff")
		"plasma", "photon":
			col = Color("#aaa0ff")
		"ap":
			col = Color("#fff0c2")
	if cal == "s":
		flash(p, 3.5, Color("#e9f5ff"), 0.07)
		for i in 3:
			var a := incoming.angle() + rnd(-0.9, 0.9)
			var v := rnd(70, 135)
			parts.append({"k": "spark", "p": p, "v": Vector2(cos(a), sin(a)) * v, "life": rnd(0.12, 0.24), "max": 0.24, "col": Color("#eaf2fa")})
		return
	if cal == "m":
		_impact_trace(p, incoming, col, 11.0, 1.2)
		flash(p, 7.0, col, 0.11)
		flash(p, 2.6, Color.WHITE, 0.045)
		ring(p, 1.5, 9.0, col, 0.18, 0.9)
		for i in 6:
			var a := incoming.angle() + rnd(-1.15, 1.15)
			var v := rnd(95, 175)
			parts.append({"k": "spark", "p": p, "v": Vector2(cos(a), sin(a)) * v + side * rnd(-24, 24), "life": rnd(0.16, 0.34), "max": 0.34, "col": col})
		snd("hit_m", p)
		return
	_impact_trace(p, incoming, col, 16.0, 1.6)
	flash(p, 14.0, col, 0.18)
	flash(p, 4.5, Color.WHITE, 0.065)
	ring(p, 2.0, 20.0, col, 0.29, 1.45)
	ring(p, 1.0, 11.0, Color("#fff1d6"), 0.2, 0.85)
	for i in 11:
		var a := incoming.angle() + rnd(-1.35, 1.35)
		var v := rnd(115, 235)
		parts.append({"k": "spark", "p": p, "v": Vector2(cos(a), sin(a)) * v + side * rnd(-30, 30), "life": rnd(0.2, 0.48), "max": 0.48, "col": col if i % 3 != 0 else Color.WHITE})
	smoke(p, 2, 4.5, 0.85)
	kick(2.0)
	snd("hit_l", p)
	for i in 3:
		var a := incoming.angle() + rnd(-1.5, 1.5)
		var v := rnd(35, 95)
		chunks.append({"k": "bit", "p": p, "v": Vector2(cos(a), sin(a)) * v, "r": rnd(0, 6), "vr": rnd(-8, 8), "sz": rnd(1.2, 2.8), "life": rnd(0.5, 0.9), "max": 0.9})

func _impact_trace(p: Vector2, incoming: Vector2, col: Color, length: float, width: float) -> void:
	beams.append({
		"k": "rail",
		"f": p - incoming * length,
		"t": p,
		"life": 0.085,
		"max": 0.085,
		"col": col,
		"w": width,
		"core": Color("#fff5e8")
	})

func bridge_hit(p: Vector2, from: Vector2) -> void:
	if not visible(p):
		return
	var incoming: Vector2 = (p - from).normalized() if from != Vector2.INF and p.distance_squared_to(from) > 0.01 else Vector2.RIGHT
	var side := Vector2(-incoming.y, incoming.x)
	var cyan := Color("#8feaff")
	_impact_trace(p, incoming, cyan, 20.0, 2.0)
	flash(p, 22.0, cyan, 0.18)
	flash(p, 7.0, Color("#f4fdff"), 0.065)
	ring(p, 2.0, 30.0, Color("#63dcff"), 0.34, 1.8)
	ring(p, 1.0, 15.0, Color("#e5fbff"), 0.21, 1.0)
	for i in 8:
		var a: float = incoming.angle() + rnd(-0.9, 0.9)
		var v: float = rnd(125.0, 210.0)
		parts.append({"k": "spark", "p": p, "v": Vector2(cos(a), sin(a)) * v + side * rnd(-12.0, 12.0), "life": rnd(0.18, 0.34), "max": 0.34, "col": cyan if i % 3 != 0 else Color("#eafcff")})
	for i in 3:
		var a: float = incoming.angle() + rnd(-0.75, 0.75)
		var v: float = rnd(85.0, 145.0)
		parts.append({"k": "spark", "p": p, "v": Vector2(cos(a), sin(a)) * v, "life": rnd(0.16, 0.28), "max": 0.28, "col": Color("#ffb36b")})
	for i in 2:
		var a: float = incoming.angle() + rnd(-0.8, 0.8)
		var v: float = rnd(28.0, 62.0)
		chunks.append({"k": "bit", "p": p, "v": Vector2(cos(a), sin(a)) * v, "r": rnd(0.0, 6.0), "vr": rnd(-6.0, 6.0), "sz": rnd(1.4, 2.2), "life": rnd(0.3, 0.45), "max": 0.45})

func text(p: Vector2, s: String, col: Color) -> void:
	parts.append({"k": "text", "p": p, "v": Vector2(0, -16), "life": 1.3, "max": 1.3, "str": s, "col": col})

# ------------------------------------------------------------------ weapons
func _mk(f: Vector2, to: Vector2, sp: float) -> Dictionary:
	var d = to - f
	var L = maxf(d.length(), 0.001)
	return {"p": f, "v": d / L * sp, "life": L / sp, "to": to}

func bolt(f: Vector2, to: Vector2, o := {}) -> void:
	var b = _mk(f, to, o.get("sp", 300.0))
	b.merge({"kind": "bolt", "col": o.get("col", DB.WC.laser), "len": o.get("len", 10.0), "w": o.get("w", 1.8), "ball": o.get("ball", false), "on_hit": o.get("on_hit")})
	bolts.append(b)
	if o.get("muzzle", true):
		flash(f, o.get("mr", 3.5) * 0.7, b.col, 0.05)

func slug(f: Vector2, to: Vector2, o := {}) -> void:
	var b = _mk(f, to, o.get("sp", 220.0))
	var col: Color = o.get("col", DB.WC.kinetic)
	b.merge({"kind": "bolt", "col": col, "len": o.get("len", 14.0), "w": o.get("w", 2.4), "head": true, "on_hit": o.get("on_hit")})
	bolts.append(b)
	flash(f, o.get("mr", 4.5) * 0.7, col, 0.07)
	spark(f, 2, col, 50, 0.2)

func siege_slug(f: Vector2, to: Vector2, o := {}) -> void:
	var b = _mk(f, to, o.get("sp", 145.0))
	var col: Color = o.get("col", DB.WC.hammer)
	b.merge({"kind": "siege_slug", "col": col, "len": o.get("len", 28.0), "w": o.get("w", 6.0), "on_hit": o.get("on_hit")})
	bolts.append(b)
	flash(f, o.get("mr", 12.0), Color("#ffe1ab"), 0.16)
	ring(f, 5.0, 30.0, col, 0.42, 2.0)
	spark(f, 9, Color("#ffd18a"), 150.0, 0.34)

func plasma(f: Vector2, to: Vector2, o := {}) -> void:
	var b = _mk(f, to, o.get("sp", 230.0))
	var col: Color = o.get("col", DB.WC.laser)
	b.merge({"kind": "plasma", "col": col, "w": o.get("w", 2.6), "on_hit": o.get("on_hit"), "hist": [], "ph": rnd(0, 6)})
	bolts.append(b)
	flash(f, 5, col, 0.08)

func zap(f: Vector2, to: Vector2, col: Color, w := 1.4) -> void:
	beams.append({"k": "rail", "f": f, "t": to, "life": 0.13, "max": 0.13, "col": col, "w": w, "core": Color.WHITE})
	flash(f, 3, col, 0.06)

func stream(f: Callable, to: Callable, n: int, col: Color, on_each: Callable) -> void:
	for i in n:
		at(i * 0.055, func():
			var ff: Vector2 = f.call()
			var tt: Vector2 = to.call()
			bolt(ff, tt + Vector2(rnd(-5, 5), rnd(-5, 5)), {"col": col, "sp": 420.0, "len": 5.0, "w": 0.9, "muzzle": i == 0, "mr": 2.6,
				"on_hit": func(p: Vector2):
					spark(p, 1, Color("#ffd9a0"), 80, 0.2)
					on_each.call(p)}))

func flak(f: Vector2, to: Vector2, on_hit: Callable) -> void:
	var p = to + Vector2(rnd(-18, 18), rnd(-12, 14))
	bolt(f, p, {"col": Color("#ffe2b0"), "sp": 180.0, "ball": true, "mr": 5.0, "on_hit": func(qq: Vector2):
		puff(qq)
		on_hit.call(qq)})
	snd("flak_fire", f)

func puff(p: Vector2) -> void:
	if visible(p):
		flashes.append({"k": "puff", "p": p, "r": 15.0, "life": 0.7, "max": 0.7})
	spark(p, 4, Color("#ffd28a"), 100, 0.4)
	snd("flak_burst", p)

func missile(f: Vector2, vel: Vector2, goal: Callable, o := {}) -> void:
	missiles.append({"team": o.get("team", ""), "p": f, "v": vel, "goal": goal, "sp": o.get("sp", 110.0), "turn": o.get("turn", 2.4),
		"life": o.get("life", 4.0), "trail": 0.0, "pts": [], "col": o.get("col", DB.WC.missile), "photon": o.get("photon", false), "tough": o.get("tough", false), "sz": o.get("sz", 1.0), "on_hit": o.get("on_hit"), "hit_r": o.get("hit_r", 12.0), "dead": false})
	flash(f, 5, DB.WC.missile, 0.08)
	snd("launch", f)

func beam(from: Callable, to: Callable, dur: float, o := {}) -> void:
	var kind: String = o.get("kind", "beam")
	beams.append({"k": kind, "fget": from, "tget": to, "life": dur, "max": dur, "col": o.get("col", DB.WC.beam), "w": o.get("w", 2.6), "tick": 0.0, "on_tick": o.get("on_tick")})
	var p: Vector2 = from.call()
	if kind == "heal":
		snd("heal", p)
	elif kind == "mine":
		snd("mine", p, -4.0)
	else:
		snd("beam", p)

func lance(fget: Callable, aget: Callable, length: float, dur: float, o := {}) -> void:
	var style: String = str(o.get("style", ""))
	var beam := {"k": "lance", "fget": fget, "aget": aget, "len": length, "life": dur, "max": dur, "w": o.get("w", 9.0), "col": o.get("col", Color("#8fb0ff")), "tick": 0.0, "style": style, "fx_ticks": 0, "on_tick": o.get("on_tick")}
	if o.get("alive") is Callable:
		beam["alive"] = o.get("alive")
	beams.append(beam)
	if style == "positron":
		var muzzle: Vector2 = fget.call()
		flash(muzzle, 28.0, Color("#a9cfff"), 0.16)
		flash(muzzle, 11.0, Color.WHITE, 0.08)
		ring(muzzle, 7.0, 38.0, Color("#8dbbff"), 0.28, 2.2)
		spark(muzzle, 7, Color("#cde5ff"), 230.0, 0.28)
		kick(4.8)
		snd("wave_fire", muzzle, 2.0)
		snd("beam_long", muzzle, 1.4)
	else:
		kick(3.0)
		snd("beam_long", fget.call(), 2.0)

## A bounded, pooled-looking impact signature for the positron beam. The main damage
## path handles shield/hull impacts; this adds one readable energy disruption pulse.
func positron_impact(p: Vector2, from: Vector2) -> void:
	if not visible(p):
		return
	var incoming: Vector2 = (p - from).normalized()
	var col := Color("#a9d7ff")
	_impact_trace(p, incoming, col, 24.0, 2.2)
	flash(p, 15.0, col, 0.14)
	flash(p, 4.5, Color.WHITE, 0.055)
	ring(p, 3.0, 28.0, col, 0.24, 1.8)
	ring(p, 1.5, 15.0, Color("#eaf6ff"), 0.16, 1.1)
	spark(p, 4, col, 125.0, 0.22)

func rail_shot(f: Vector2, to: Vector2, o := {}) -> void:
	var a = (to - f).angle()
	var over: float = o.get("over", 26.0)
	beams.append({"k": "rail", "f": f, "t": to + Vector2(cos(a), sin(a)) * over, "life": 0.34, "max": 0.34, "col": DB.WC.kinetic, "core": Color("#ffd2a8"), "w": o.get("w", 3.2)})
	flash(f, 10, Color("#ffc08a"), 0.1)
	spark(f, 4, Color("#ffb070"), 90, 0.25)
	kick(o.get("kick", 2.0))
	snd("battery_fire_heavy", f)

func hammer_shot(f: Vector2, to: Vector2, on_hit: Callable) -> void:
	var b = _mk(f, to, 150.0)
	b.merge({"kind": "hammer", "col": DB.WC.hammer, "len": 34.0, "w": 6.0, "on_hit": on_hit})
	bolts.append(b)
	flash(f, 18, Color("#ffd08a"), 0.22)
	ring(f, 6, 40, Color(1, 0.78, 0.47), 0.5, 2)
	spark(f, 10, Color("#ffc070"), 160, 0.5)

func shell(f: Vector2, to: Vector2, on_hit: Callable) -> void:
	var b = _mk(f, to, 150.0)
	b.merge({"kind": "shell", "col": Color("#ffb070"), "on_hit": on_hit, "h": minf(60.0, f.distance_to(to) * 0.22)})
	b.max = b.life
	bolts.append(b)
	flash(f, 9, Color("#ffd08a"), 0.16)
	smoke(f, 2, 3, 0.8)

func lightning(pts: Array, col: Color, life := 0.35) -> void:
	flashes.append({"k": "lightning", "pts": pts, "col": col, "life": life, "max": life})
	for p in pts:
		flash(p, 5, col, 0.15)

## Turret charge cycle: glow builds on the barrels, then fire, then recoil.
func charge(e, i: int, dur: float, fire: Callable) -> bool:
	var st = e.ts[i]
	if st.busy:
		return false
	st.busy = true
	var t0 = t
	var step = func(self_ref: Callable):
		if not e.alive:
			st.c = 0.0
			st.busy = false
			return
		st.c = minf(1.0, (t - t0) / dur)
		if st.c < 1.0:
			at(0.0, func(): self_ref.call(self_ref))
		else:
			st.c = 0.0
			st.busy = false
			st.r = 1.0
			st.f = 1.0
			fire.call()
	step.call(step)
	return true

# ------------------------------------------------------------------ explosions & deaths
func boom(p: Vector2, size := "s") -> void:
	var S: Array = {"s": [8.0, 5, 0.4, 0.0], "m": [16.0, 11, 0.65, 4.0], "l": [26.0, 18, 0.8, 8.0]}[size]
	if visible(p, 80):
		flashes.append({"k": "boom", "p": p, "r": S[0], "life": S[2], "max": S[2]})
	ring(p, S[0] * 0.4, S[0] * 2.2, Color(1, 0.78, 0.55), S[2] * 1.1)
	spark(p, S[1], Color("#ffb060"), S[0] * 11.0, 0.45)
	smoke(p, 1 if size == "s" else 4, S[0] * 0.4, 0.9)
	if visible(p, 100):
		kick(S[3])
	if size != "s":
		for i in (10 if size == "l" else 5):
			var a = rnd(0, TAU)
			chunks.append({"k": "bit", "p": p, "v": Vector2(cos(a), sin(a)) * rnd(30, 110), "r": rnd(0, 6), "vr": rnd(-8, 8), "sz": rnd(1.5, 3.5), "life": rnd(0.6, 1.2), "max": 1.2})
	snd({"s": "death_s", "m": "death_m", "l": "boom"}[size], p)

## A hull cut into wedges that tumble apart, burning. key = atlas key of the hull.
func fragment(key: String, d: Dictionary, p: Vector2, s: float, rot: float, vel := Vector2.ZERO, o := {}) -> Array:
	var b: Dictionary = d.bounds
	var n: int = o.get("n", 3)
	var a0 = rnd(0, TAU)
	var hw: float = b.hw * s
	var hh: float = (b.bot - b.top) / 2.0 * s
	var cy0: float = (b.top + b.bot) / 2.0 * s
	var R = maxf(hw, hh) * 2.4
	var spd: float = o.get("speed", 40.0)
	var out: Array = []
	for i in n:
		var s0 = a0 + i * TAU / n + rnd(-0.25, 0.25)
		var s1 = a0 + (i + 1) * TAU / n + rnd(-0.25, 0.25)
		var m = (s0 + s1) / 2.0
		var poly = [Vector2(0, cy0), Vector2(cos(s0), sin(s0)) * R + Vector2(0, cy0), Vector2(cos(m), sin(m)) * R * 1.3 + Vector2(0, cy0), Vector2(cos(s1), sin(s1)) * R + Vector2(0, cy0)]
		var pv = Vector2(cos(m) * hw * 0.45, cy0 + sin(m) * hh * 0.45)
		var dir = Vector2(cos(m), sin(m)).rotated(rot)
		var ch = {"k": "frag", "key": key, "s": s, "poly": poly, "pv": pv, "cy0": cy0, "p": p + pv.rotated(rot), "v": vel * 0.6 + dir * rnd(spd * 0.6, spd),
			"r": rot, "vr": rnd(-1, 1) * o.get("spin", 1.6), "life": o.get("life", rnd(1.6, 2.4)), "max": o.get("life", 2.4), "emit": o.get("emit", 1.0), "glow": minf(hw, hh) * 0.9}
		chunks.append(ch)
		out.append(ch)
	return out

func death_small(key: String, d: Dictionary, p: Vector2, s: float, rot: float, vel := Vector2.ZERO) -> void:
	var spin = {"k": "frag", "key": key, "s": s, "whole": true, "poly": null, "pv": Vector2.ZERO, "cy0": 0.0, "p": p, "v": vel * 0.8, "r": rot,
		"vr": rnd(7, 11) * (1 if randf() < 0.5 else -1), "life": 0.45, "max": 0.45, "emit": 2.0, "glow": d.bounds.hw * s}
	chunks.append(spin)
	flash(p, 5, Color("#ffd7a0"), 0.12)
	spark(p, 5, Color("#ffb060"), 120, 0.4)
	snd("hit_hull", p)
	at(0.42, func():
		var px: Vector2 = spin.p
		flash(px, 10, Color("#fff0c8"), 0.22)
		if visible(px):
			flashes.append({"k": "boom", "p": px, "r": 9.0, "life": 0.45, "max": 0.45})
		ring(px, 3, 22, Color(1, 0.82, 0.59), 0.4, 1.2)
		fragment(key, d, px, s, spin.r, spin.v, {"n": 2, "speed": 55.0, "spin": 5.0, "life": 0.9, "emit": 0.5})
		spark(px, 9, Color("#ffc070"), 150, 0.5)
		smoke(px, 2, 3, 0.9)
		kick(1.5)
		snd("death_s", px))

func death_medium(key: String, d: Dictionary, p: Vector2, s: float, rot: float, vel := Vector2.ZERO) -> void:
	flash(p, 14, Color("#fff4dc"), 0.25)
	if visible(p, 60):
		flashes.append({"k": "boom", "p": p, "r": 14.0, "life": 0.6, "max": 0.6})
	ring(p, 6, 46, Color(1, 0.82, 0.59), 0.6, 1.8)
	ring(p, 4, 30, Color(0.55, 0.86, 1), 0.45, 1)
	var fr = fragment(key, d, p, s, rot, vel, {"n": 3, "speed": 34.0, "spin": 1.8})
	spark(p, 12, Color("#ffb060"), 170, 0.55)
	smoke(p, 3, 6, 1.1)
	if visible(p, 80):
		kick(4)
	snd("death_m", p)
	for i in 2:
		var c: Dictionary = fr[i]
		at(rnd(0.3, 0.7) + i * 0.2, func():
			if c.life > 0:
				flash(c.p, 7, Color("#ffd7a0"), 0.2)
				spark(c.p, 6, Color("#ffb060"), 120, 0.4)
				snd("pop", c.p))
	for i in 4:
		var a = rnd(0, TAU)
		chunks.append({"k": "bit", "p": p, "v": Vector2(cos(a), sin(a)) * rnd(30, 90), "r": rnd(0, 6), "vr": rnd(-8, 8), "sz": rnd(1.5, 3), "life": rnd(0.7, 1.3), "max": 1.3})

## Capital death: chain blasts run along the intact hull, then it breaks into four burning sections.
func break_ship(key: String, d: Dictionary, p: Vector2, s: float, rot: float) -> void:
	var b: Dictionary = d.bounds
	var L: float = (b.bot - b.top) * s
	for i in 4:
		at([0.0, 0.16, 0.3, 0.46][i], func():
			var off = rnd(-0.35, 0.35) * L
			var px = p + Vector2(rnd(-b.hw * s * 0.6, b.hw * s * 0.6), off).rotated(rot)
			flash(px, 9, Color("#ffd7a0"), 0.25)
			spark(px, 10, Color("#ffb060"), 200)
			smoke(px, 2, 4)
			if visible(px, 100):
				kick(2.5))
	snd("death_l", p)
	chunks.append({"k": "frag", "key": key, "s": s, "whole": true, "keep": true, "poly": null, "pv": Vector2.ZERO, "cy0": 0.0, "p": p, "v": Vector2.ZERO,
		"r": rot, "vr": rnd(-0.04, 0.04), "life": 0.72, "max": 0.72, "emit": 2.0, "glow": 1.0})
	at(0.7, func():
		if visible(p, L):
			flashes.append({"k": "boom", "p": p, "r": L * 0.42, "life": 0.8, "max": 0.8})
		ring(p, L * 0.15, L * 1.1, Color(1, 0.86, 0.67), 0.8, 2.4)
		ring(p, L * 0.1, L * 0.7, Color(0.55, 0.86, 1), 0.55, 1.4)
		var fr = fragment(key, d, p, s, rot, Vector2.ZERO, {"n": 4, "speed": 18.0, "spin": 0.35, "life": 3.0})
		spark(p, 22, Color("#ffc070"), 300, 0.6)
		smoke(p, 6, L * 0.12, 1.5)
		if visible(p, L):
			kick(10)
		for c in fr:
			at(rnd(0.4, 1.2), func():
				if c.life > 0:
					flash(c.p, 10, Color("#ffd7a0"), 0.25)
					spark(c.p, 8, Color("#ffb060"), 140, 0.45)
					snd("pop", c.p))
		for i in 12:
			var a = rnd(0, TAU)
			chunks.append({"k": "bit", "p": p, "v": Vector2(cos(a), sin(a)) * rnd(30, 120), "r": rnd(0, 6), "vr": rnd(-8, 8), "sz": rnd(2, 5), "life": rnd(0.9, 1.8), "max": 1.8}))

func shield_break(e: Callable) -> void:
	var q0: Dictionary = e.call()
	for i in 24:
		var a: float = i / 24.0 * TAU + rnd(-0.08, 0.08)
		var p: Vector2 = q0.c + Vector2(cos(a) * q0.rx, sin(a) * q0.ry)
		parts.append({"k": "shard", "p": p, "v": Vector2(cos(a), sin(a)) * rnd(75, 165), "a": a + PI / 2, "life": rnd(0.4, 0.72), "max": 0.72, "len": rnd(5, 10)})
	# The shield implodes for a beat, then throws a bright expanding fracture wave.
	flashes.append({"k": "shieldpop", "e": e, "life": 0.48, "max": 0.48})
	flash(q0.c, maxf(q0.rx, q0.ry) * 0.22, Color("#bceeff"), 0.16)
	ring(q0.c, maxf(q0.rx, q0.ry) * 0.72, maxf(q0.rx, q0.ry) * 1.32, Color("#75d9ff"), 0.42, 2.2)
	kick(2.4 if maxf(q0.rx, q0.ry) > 35.0 else 1.2)
	snd("shield_break", q0.c)

func launch(p: Vector2, team: String) -> void:
	var te: Color = DB.TEAMS[team].e
	flash(p, 9, te, 0.18)
	ring(p, 3, 18, te, 0.3, 1.2)
	spark(p, 6, DB.TEAMS[team].l, 120)
	snd("launch_ship", p)

func refit(p: Vector2, r: float) -> void:
	ring(p, r * 0.4, r * 1.6, DB.WC.shield, 0.7, 1.6)
	if visible(p):
		flashes.append({"k": "scan", "p": p, "r": r, "life": 0.8, "max": 0.8})
		for i in 10:
			parts.append({"k": "spark", "p": p + Vector2(rnd(-r, r), rnd(-r, r)), "v": Vector2(0, -rnd(20, 50)), "life": 0.7, "max": 0.7, "col": Color("#9ff0ff")})
	snd("refit", p)

func bubble(e: Callable, dur: float) -> void:
	flashes.append({"k": "bubble", "e": e, "life": dur, "max": dur})
	snd("dome", e.call().c)

## Hyperspace arrival: streaks converge from behind, a tunnel flare, then the flash.
func warp_in(p: Vector2, rot: float, length: float, col: Color, dur := 2.0) -> void:
	var back = Vector2(-sin(rot), cos(rot))
	var side = Vector2(-back.y, back.x)
	var n = clampi(int(round(14 + length / 4.0)), 16, 48)
	var flare: float = clampf(length / 70.0, 0.85, 2.0)
	for i in n:
		var o = rnd(-length * 0.48, length * 0.48)
		var d0 = rnd(260, 560)
		var st = rnd(0, dur * 0.45)
		at(st, func(): flashes.append({"k": "streak", "s": p + back * d0 + side * o, "e": p + side * o * 0.3, "life": dur - st, "max": dur - st, "col": col, "w": 1.4 + flare}))
	flashes.append({"k": "rift", "p": p, "rot": rot, "len": length, "flare": flare, "life": dur + 0.25, "max": dur + 0.25, "col": col})
	flashes.append({"k": "tunnel", "p": p, "rot": rot, "len": length, "flare": flare, "life": dur, "max": dur, "col": col})
	snd("warp_in", p)
	at(dur, func():
		flash(p, length * 0.35 + 8.0, Color.WHITE, 0.18)
		flash(p, length * 0.6 + 12.0, col, 0.4)
		ring(p, length * 0.25, length * 1.65 + 36.0, col, 0.85, 2.4)
		ring(p, length * 0.12, length * 0.95, Color.WHITE, 0.45, 1.2)
		kick(minf(6.0, length / 20.0))
		snd("warp_boom", p))

## Helical wave (Tempest / Helix specials).
func wave(f: Vector2, ang: float, o := {}) -> void:
	waves.append({"p": f, "v": Vector2(cos(ang), sin(ang)) * o.get("sp", 220.0), "life": o.get("life", 1.6), "max": o.get("life", 1.6), "ph": 0.0, "w": o.get("w", 7.0),
		"on_tick": o.get("on_tick"), "hist": [], "c1": o.get("c1", Color8(170, 190, 255)), "c2": o.get("c2", Color8(230, 238, 255)), "n": o.get("trail", 18)})
	flash(f, 12.0 + o.get("w", 7.0), o.get("c1", Color8(170, 190, 255)), 0.22)
	kick(o.get("kick", 1.0))
	snd("wave_fire", f)

## Tyrant mass driver: a dense white-gold slug that leaves shock rings along its path.
func driver(f: Vector2, ang: float, on_tick: Callable, sp := 280.0, life := 1.8) -> void:
	specials.append({"k": "driver", "p": f, "v": Vector2(cos(ang), sin(ang)) * sp, "life": life, "max": life, "dist": 0.0, "on_tick": on_tick, "hist": []})
	flash(f, 22, Color("#ffe6b0"), 0.25)
	ring(f, 6, 60, Color(1, 0.86, 0.59), 0.6, 2.4)
	kick(4)
	snd("hammer_fire", f)

## Dominion ion storm: a slow ball of lightning that arcs to nearby targets, then bursts.
func storm(f: Vector2, ang: float, on_tick: Callable, on_end: Callable, sp := 85.0, life := 3.6) -> void:
	specials.append({"k": "storm", "p": f, "v": Vector2(cos(ang), sin(ang)) * sp, "life": life, "max": life, "zap": 0.0, "on_tick": on_tick, "on_end": on_end})
	flash(f, 20, Color("#8fb0ff"), 0.3)
	kick(2)
	snd("ion", f)

## Halo nova: an expanding double-helix ring.
func nova(p: Vector2, R: float, c1: Color, life: float, on_ring: Callable) -> void:
	novas.append({"p": p, "R": R, "r": 4.0, "life": life, "max": life, "c1": c1, "hit": {}, "on_ring": on_ring})
	flash(p, 24, c1, 0.3)
	kick(2)
	snd("wave_fire", p)

# ------------------------------------------------------------------ simulation
func update(dt: float) -> void:
	_trim_cosmetic_arrays()
	t += dt
	var i = q.size() - 1
	while i >= 0:
		if i < q.size() and q[i].at <= t:
			var fn: Callable = q[i].fn
			q.remove_at(i)
			fn.call()
		i -= 1
	i = bolts.size() - 1
	while i >= 0:
		var b: Dictionary = bolts[i]
		b.p += b.v * dt
		b.life -= dt
		if b.kind == "plasma":
			b.ph += dt * 22.0
			b.hist.push_front(b.p)
			if b.hist.size() > 7:
				b.hist.pop_back()
		elif (b.kind == "hammer" or b.kind == "siege_slug") and visible(b.p):
			var dir: Vector2 = b.v.normalized()
			for e in (5 if b.kind == "siege_slug" else 2):
				parts.append({"k": "spark", "p": b.p - dir * rnd(4, 20) + Vector2(rnd(-5, 5), rnd(-5, 5)), "v": -b.v * 0.18 + Vector2(rnd(-55, 55), rnd(-55, 55)),
					"life": rnd(0.2, 0.48), "max": 0.48, "col": b.col if b.kind == "siege_slug" else (Color("#ffb04a") if randf() < 0.5 else Color("#ffe2b0"))})
		if b.life <= 0:
			bolts.remove_at(i)
			if b.on_hit != null:
				if b.on_hit.get_argument_count() > 0:
					b.on_hit.call(b.to)
				else:
					b.on_hit.call()
		i -= 1
	i = missiles.size() - 1
	while i >= 0:
		var m: Dictionary = missiles[i]
		m.life -= dt
		if m.dead:
			missiles.remove_at(i)
			i -= 1
			continue
		var g: Vector2 = m.goal.call()
		var d: Vector2 = g - m.p
		var L = maxf(d.length(), 0.001)
		var k = minf(1.0, m.turn * dt)
		m.v += (d / L * m.sp - m.v) * k
		m.p += m.v * dt
		m.trail -= dt
		if m.trail <= 0:
			m.trail = 0.03
			m.pts.append(m.p)
			if m.pts.size() > 14:
				m.pts.pop_front()
		if L < m.hit_r or m.life <= 0:
			missiles.remove_at(i)
			if m.on_hit != null:
				m.on_hit.call(m.p)
			else:
				boom(m.p, "s")
		i -= 1
	i = beams.size() - 1
	while i >= 0:
		var b: Dictionary = beams[i]
		b.life -= dt
		if b.has("alive") and not b.alive.call():
			beams.remove_at(i)
			i -= 1
			continue
		if b.life <= 0:
			beams.remove_at(i)
			i -= 1
			continue
		if b.k == "lance":
			b.tick -= dt
			# Keep beam damage on a fixed 60ms clock and catch up a few missed slices
			# after a slow frame instead of silently losing damage at low frame rates.
			var lance_ticks: int = 0
			while b.tick <= 0.0 and lance_ticks < 4:
				b.tick += 0.06
				var f: Vector2 = b.fget.call()
				var a: float = b.aget.call()
				if b.get("style", "") == "positron":
					b.fx_ticks = int(b.get("fx_ticks", 0)) + 1
					if int(b.fx_ticks) % 3 == 0:
						var spark_pos: Vector2 = f + Vector2(cos(a), sin(a)) * rnd(24.0, b.len * 0.92)
						spark(spark_pos, 1, Color("#cfe7ff"), 82.0, 0.2)
				else:
					for n in 3:
						spark(f + Vector2(cos(a), sin(a)) * rnd(20, b.len), 1, Color("#cfe0ff"), 90, 0.3)
				if b.on_tick != null:
					b.on_tick.call(f, a)
				lance_ticks += 1
		elif b.has("fget"):
			b.tick -= dt
			if b.tick <= 0:
				b.tick = 0.06
				var f: Vector2 = b.fget.call()
				var to: Vector2 = b.tget.call()
				if b.k == "beam":
					spark(to, 2, b.col, 140)
				elif b.k == "heal" and visible(to):
					parts.append({"k": "plus", "p": to + Vector2(rnd(-10, 10), rnd(-8, 8)), "v": Vector2(0, -28), "life": 0.6, "max": 0.6})
				elif b.k == "mine" and visible(to):
					var a = rnd(0, TAU)
					parts.append({"k": "chunk", "p": to + Vector2(cos(a) * 10, sin(a) * 8), "to": f, "v": Vector2.ZERO, "life": 0.55, "max": 0.55})
				if b.on_tick != null:
					b.on_tick.call()
		i -= 1
	i = parts.size() - 1
	while i >= 0:
		var p: Dictionary = parts[i]
		p.life -= dt
		if p.life <= 0:
			parts.remove_at(i)
		elif p.k == "chunk":
			var kk: float = 1.0 - p.life / p.max
			p.c = p.p + (p.to - p.p) * kk * kk
		else:
			p.p += p.v * dt
			if p.k == "spark" or p.k == "shard":
				p.v *= pow(0.05, dt)
		i -= 1
	i = chunks.size() - 1
	while i >= 0:
		var c: Dictionary = chunks[i]
		c.life -= dt
		if c.life <= 0:
			chunks.remove_at(i)
			i -= 1
			continue
		c.p += c.v * dt
		c.r += c.vr * dt
		if c.k == "bit":
			c.v *= pow(0.3, dt)
		elif c.k == "frag":
			if c.emit > 0 and randf() < dt * 10.0 * c.emit and visible(c.p):
				if randf() < 0.6:
					parts.append({"k": "smoke", "p": c.p, "v": Vector2(rnd(-6, 6), rnd(-6, 6)), "life": 0.8, "max": 0.8, "r": rnd(1.5, 3) * (1.0 if c.get("whole", false) else 1.4)})
				if c.life / c.max > 0.3:
					spark(c.p, 1, Color("#ff9a50"), 40, 0.35)
			c.v *= pow(0.6, dt)
			c.vr *= pow(0.8, dt)
		i -= 1
	i = flashes.size() - 1
	while i >= 0:
		flashes[i].life -= dt
		if flashes[i].life <= 0:
			flashes.remove_at(i)
		i -= 1
	i = charges.size() - 1
	while i >= 0:
		var ch: Dictionary = charges[i]
		if ch.has("alive") and not ch.alive.call():
			charges.remove_at(i)
			i -= 1
			continue
		ch.life -= dt
		var charge_spark_chance: float = 0.24 if ch.get("style", "") == "positron" else 0.7
		if ch.get("grow", false) and randf() < charge_spark_chance:
			var p: Vector2 = ch.get_pos.call()
			if visible(p):
				var a = rnd(0, TAU)
				var r: float = ch.r * 3.0
				parts.append({"k": "spark", "p": p + Vector2(cos(a), sin(a)) * r, "v": -Vector2(cos(a), sin(a)) * r * 4.0, "life": 0.2, "max": 0.2, "col": ch.col})
		if ch.life <= 0:
			charges.remove_at(i)
		i -= 1
	i = 0
	var wave_write := 0
	while i < waves.size():
		var w: Dictionary = waves[i]
		w.life -= dt
		w.ph += dt * 16.0
		w.p += w.v * dt
		w.hist.push_front(w.p)
		if w.hist.size() > w.n:
			w.hist.pop_back()
		if w.on_tick != null:
			w.on_tick.call(w)
		if randf() < 0.5:
			spark(w.p, 1, w.c1, 60, 0.3)
		if w.life > 0.0:
			waves[wave_write] = w
			wave_write += 1
		i += 1
	waves.resize(wave_write)
	i = 0
	var special_write := 0
	while i < specials.size():
		var s: Dictionary = specials[i]
		s.life -= dt
		var op: Vector2 = s.p
		s.p += s.v * dt
		if s.k == "driver":
			s.dist += op.distance_to(s.p)
			if s.dist > 34:
				s.dist = 0.0
				ring(s.p, 3, 22, Color(1, 0.84, 0.59), 0.45, 1.3)
			s.hist.push_front(s.p)
			if s.hist.size() > 10:
				s.hist.pop_back()
			if randf() < 0.8:
				spark(s.p, 1, Color("#ffd890"), 90, 0.35)
		elif s.k == "storm" and randf() < 0.4:
			spark(s.p + Vector2(rnd(-8, 8), rnd(-8, 8)), 1, Color("#9fbcff"), 70, 0.3)
		if s.on_tick != null:
			s.on_tick.call(s, dt)
		if s.life <= 0 and s.has("on_end") and s.on_end != null:
			s.on_end.call(s)
		if s.life > 0.0:
			specials[special_write] = s
			special_write += 1
		i += 1
	specials.resize(special_write)
	i = 0
	var nova_write := 0
	while i < novas.size():
		var n: Dictionary = novas[i]
		n.life -= dt
		var kk: float = 1.0 - n.life / n.max
		n.r = 4.0 + (n.R - 4.0) * (1.0 - (1.0 - kk) * (1.0 - kk))
		n.on_ring.call(n)
		if n.life > 0.0:
			novas[nova_write] = n
			nova_write += 1
		i += 1
	novas.resize(nova_write)
	shake *= pow(0.0009, dt)

	_trim_cosmetic_arrays()

func shake_offset() -> Vector2:
	return Vector2(rnd(-shake, shake), rnd(-shake, shake)) if shake > 0.1 else Vector2.ZERO

# ------------------------------------------------------------------ drawing
func _glow_line(g: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float, alpha: float, core := Color.WHITE) -> void:
	w *= 0.72
	g.draw_line(a, b, Color(col, alpha * 0.16), w * 2.4, true)
	g.draw_line(a, b, Color(col, alpha * 0.85), w, true)
	g.draw_line(a, b, Color(core, alpha * 0.7), maxf(0.6, w * 0.3), true)

func _dot(g: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	g.draw_texture_rect(Art.dot, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

func _flush_spark_batch(g: CanvasItem) -> void:
	if _spark_points.is_empty():
		return
	g.draw_multiline_colors(_spark_points, _spark_colors, 1.3, true)
	spark_segments_last_draw += _spark_points.size() / 2
	spark_batches_last_draw += 1
	_spark_points.clear()
	_spark_colors.clear()

func _ellipse_arc(g: CanvasItem, c: Vector2, rx: float, ry: float, a0: float, a1: float, col: Color, w: float, n := 16) -> void:
	var pts = PackedVector2Array()
	for i in n + 1:
		var a = lerpf(a0, a1, float(i) / n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	g.draw_polyline(pts, col, w, true)

## Layer under ships (normal blend): smoke, burning fragments, debris.
func draw_under(g: CanvasItem) -> void:
	for p in parts:
		if p.k != "smoke" and p.k != "trail":
			continue
		var k: float = p.life / p.max
		var radius: float = p.r * (1.0 + (1.0 - k) * 1.2)
		if p.k == "trail":
			g.draw_circle(p.p, radius, Color(0.75, 0.78, 0.82, k * 0.32))
		else:
			# Pale slate outer smoke plus a visible orange back-lit core.
			g.draw_circle(p.p, radius, Color(0.48, 0.52, 0.58, k * 0.42))
			if k > 0.38:
				var heat := (k - 0.38) / 0.62
				g.draw_circle(p.p, radius * 0.46, Color(1.0, 0.34, 0.10, heat * 0.25))
				g.draw_circle(p.p + Vector2(-radius * 0.08, -radius * 0.08), radius * 0.19, Color(1.0, 0.72, 0.36, heat * 0.24))
	for c in chunks:
		if c.k == "frag":
			_draw_frag(g, c)
	for c in chunks:
		if c.k != "bit":
			continue
		var k: float = c.life / c.max
		g.draw_set_transform(c.p, c.r)
		g.draw_rect(Rect2(-c.sz / 2.0, -c.sz / 3.0, c.sz, c.sz * 0.66), Color(0.43, 0.47, 0.53, minf(1, k * 2)))
		g.draw_rect(Rect2(-c.sz / 2.0, -c.sz / 3.0, c.sz * 0.35, c.sz * 0.66), Color(1, 0.55, 0.24, k))
	g.draw_set_transform(Vector2.ZERO)

func _draw_frag(g: CanvasItem, c: Dictionary) -> void:
	var r = Art.regions.get(c.key)
	if r == null or r.tex == null:
		return
	var k: float = c.life / c.max
	var alpha: float = 1.0 if c.get("keep", false) else minf(1.0, k * 2.2)
	var s: float = c.s
	var kk: float = r.k
	g.draw_set_transform(c.p, c.r)
	var tex: Texture2D = r.tex
	var tsz = tex.get_size()
	var rect: Rect2 = r.rect
	var img_rect = Rect2(r.off * s, rect.size / kk * s)
	var core = Color(1 - (1 - k) * 0.55, 1 - (1 - k) * 0.6, 1 - (1 - k) * 0.65, alpha)
	if c.poly == null:
		g.draw_texture_rect_region(tex, Rect2(img_rect.position - c.pv, img_rect.size), rect, core)
	else:
		var clipped = Geometry2D.intersect_polygons(PackedVector2Array(c.poly), PackedVector2Array([img_rect.position, Vector2(img_rect.end.x, img_rect.position.y), img_rect.end, Vector2(img_rect.position.x, img_rect.end.y)]))
		for poly in clipped:
			var pts = PackedVector2Array()
			var uvs = PackedVector2Array()
			for q2 in poly:
				pts.append(q2 - c.pv)
				var u: Vector2 = (q2 - img_rect.position) / img_rect.size
				uvs.append((rect.position + u * rect.size) / tsz)
			if Geometry2D.triangulate_polygon(pts).size() > 0:
				g.draw_polygon(pts, PackedColorArray([core]), uvs, tex)
	g.draw_set_transform(Vector2.ZERO)


## Hard ceilings prevent long-lived fragments and overlapping impacts from growing without bound.
## Keep newest effects so the current combat moment remains visually legible.
func _trim_cosmetic_arrays() -> void:
	# Only presentation-only collections may be discarded. Waves and novas can own
	# on_tick/on_ring callbacks that apply weapon damage; specials may also own gameplay
	# callbacks. Never cap those collections, even under critical frame-time pressure.
	for pair in [[parts, "parts"], [flashes, "flashes"], [chunks, "chunks"]]:
		var items: Array = pair[0]
		var cap: int = BattlePerf.effect_cap(str(pair[1]))
		while items.size() > cap:
			items.pop_front()

## Glow pass over the fragments (additive), drawn in draw_over.
func _frag_glow(g: CanvasItem) -> void:
	for c in chunks:
		if c.k != "frag":
			continue
		var k: float = c.life / c.max
		var a: float = minf(1.0, k * 1.5) * (0.5 if c.get("whole", false) else 0.85)
		var gp: Vector2 = c.p + Vector2(0, c.cy0 - c.pv.y).rotated(c.r) if c.poly != null else c.p
		_dot(g, gp, maxf(c.glow, 3.0) * 1.2, Color(1, 0.55, 0.2, a * 0.8))

## Additive layer over ships: everything bright.
func draw_over(g: CanvasItem) -> void:
	spark_segments_last_draw = 0
	spark_batches_last_draw = 0
	_frag_glow(g)
	for m in missiles:
		if m.photon:  # glowing energy torpedo: pulsing orb, short red-orange wake
			var pp: Array = m.pts
			for j in range(maxi(1, pp.size() - 6), pp.size()):
				var kk = float(j - pp.size() + 7) / 7.0
				g.draw_line(pp[j - 1], pp[j], Color(DB.WC.photon, kk * 0.4), 1.2 + kk * 1.6, true)
			_dot(g, m.p, (6.5 + sin(t * 22.0) * 0.8) * m.sz, Color(DB.WC.photon, 0.55))
			_dot(g, m.p, 3.2 * m.sz, Color(1, 0.86, 0.7, 0.95))
			continue
		var c = Color(1, 0.59, 0.27)
		var pts: Array = m.pts
		var n = pts.size()
		for j in range(maxi(1, n - 8), n):
			var k = float(j - n + 9) / 9.0
			g.draw_line(pts[j - 1], pts[j], Color(c, k * 0.32), 0.5 + k * 0.6, true)
		if n > 0:
			g.draw_line(pts[n - 1], m.p, Color(c, 0.45), 1.0, true)
		_dot(g, m.p - m.v.normalized() * 4.8, 2.6 * m.sz, Color(DB.WC.missile, 0.55))
		if m.sz > 1.5:  # warhead: a hot, pulsing nose cone
			_dot(g, m.p, 3.4 + sin(t * 14.0) * 0.6, Color("#ffd9a0", 0.85))
	for b in bolts:
		var sp: float = maxf(b.v.length(), 0.001)
		var dir: Vector2 = b.v / sp
		match b.kind:
			"plasma":
				var nrm = Vector2(-dir.y, dir.x)
				var h: Array = b.hist
				for j in h.size():
					var f = 1.0 - float(j) / h.size()
					var o = sin(b.ph - j * 0.9) * 2.2 * f
					g.draw_circle(h[j] + nrm * o, b.w * f * 0.9, Color(b.col, 0.45 * f))
				_dot(g, b.p, b.w * 2.4, b.col)
				g.draw_circle(b.p, b.w * 0.6, Color(1, 1, 1, 0.9))
			"shell":
				var qq: float = 1.0 - b.life / b.max
				var lift = sin(qq * PI) * b.h
				var sz = 2.2 + sin(qq * PI) * 1.6
				_dot(g, b.p - Vector2(0, lift), sz * 2.4, Color(1, 0.67, 0.35, 0.9))
				g.draw_circle(b.p - Vector2(0, lift), sz * 0.5, Color(1, 0.94, 0.82))
			"siege_slug":
				var pr = 1.0 + sin(t * 24.0) * 0.08
				_glow_line(g, b.p - dir * b.len, b.p, b.col, b.w * 1.15, 1.0, Color("#fff2d8"))
				_dot(g, b.p, b.w * 1.4 * pr, Color(b.col, 0.72))
				_dot(g, b.p, b.w * 0.58, Color.WHITE)
				_ellipse_arc(g, b.p - dir * b.len * 0.72, b.w * 1.15, b.w * 1.15, 0, TAU, Color(b.col, 0.55), 1.6, 16)
			"hammer":
				var pr = 1.0 + sin(t * 38.0) * 0.12
				_glow_line(g, b.p - dir * b.len, b.p, b.col, b.w * 0.8, 0.8, Color("#ffe6c0"))
				var R = 10.0 * pr
				_dot(g, b.p, R * 1.8, Color(1, 0.6, 0.2, 0.7))
				_dot(g, b.p, R * 0.9, Color(1, 1, 0.94, 0.9))
				for ph in [0.0, 2.1, 4.2]:
					_ellipse_arc(g, b.p - dir * 2.0, 4.0, R * absf(sin(t * 14.0 + ph)) + 1.0, 0, TAU, Color(1, 0.75, 0.43, 0.6), 1.3, 14)
			_:
				if b.get("ball", false):
					g.draw_circle(b.p, 1.6, b.col)
					g.draw_circle(b.p, 3.6, Color(b.col, 0.18))
				else:
					_glow_line(g, b.p - dir * b.len, b.p, b.col, b.w, 1.0)
					if b.get("head", false):
						_dot(g, b.p, b.w * 1.6, b.col)
						g.draw_circle(b.p, b.w * 0.35, Color(1, 0.84, 0.67, 0.95))
	for b in beams:
		var k: float = b.life / b.max
		match b.k:
			"rail":
				_glow_line(g, b.f, b.t, b.col, b.w * k + 0.5, k, b.get("core", Color.WHITE))
			"lance":
				var f: Vector2 = b.fget.call()
				var a: float = b.aget.call()
				var e: Vector2 = f + Vector2(cos(a), sin(a)) * b.len
				var fade: float = minf(1.0, minf(b.life * 4.0, (b.max - b.life) * 8.0))
				var W: float = float(b.w) * (0.96 + sin(t * 34.0) * 0.045)
				if b.get("style", "") == "positron":
					var normal := Vector2(-sin(a), cos(a))
					# Wide but restrained energy envelope, bright sheath and a narrow white core.
					g.draw_line(f, e, Color(b.col, 0.13 * fade), W * 3.2, true)
					g.draw_line(f, e, Color(0.42, 0.62, 1.0, 0.34 * fade), W * 2.1, true)
					g.draw_line(f, e, Color(b.col, 0.88 * fade), W * 1.1, true)
					g.draw_line(f, e, Color(0.9, 0.96, 1.0, 0.96 * fade), W * 0.42, true)
					g.draw_line(f, e, Color.WHITE, maxf(1.0, W * 0.12) * fade, true)
					# Three travelling contained filaments add energy texture without particles.
					for filament in 3:
						var along0: float = 0.18 + float(filament) * 0.25
						var along1: float = along0 + 0.11
						var phase: float = t * 18.0 + float(filament) * 1.8
						var p0: Vector2 = f.lerp(e, along0) + normal * sin(phase) * W * 0.28
						var p1: Vector2 = f.lerp(e, along1) + normal * sin(phase + 1.1) * W * 0.28
						g.draw_line(p0, p1, Color(0.9, 0.97, 1.0, 0.62 * fade), 1.6, true)
					_dot(g, f, W * 2.8, Color(0.78, 0.88, 1.0, 0.72 * fade))
					_dot(g, f, W * 1.0, Color(1, 1, 1, fade))
					g.draw_arc(f, W * 1.35, t * 2.2, t * 2.2 + TAU * 0.72, 28, Color(b.col, 0.52 * fade), 1.7, true)
				else:
					g.draw_line(f, e, Color(b.col, 0.16 * fade), W * 2.6, true)
					g.draw_line(f, e, Color(b.col, 0.75 * fade), W, true)
					g.draw_line(f, e, Color(0.96, 0.97, 1, 0.95 * fade), W * 0.38, true)
					_dot(g, f, W * 2.4, Color(1, 1, 1, fade))
			_:
				var f: Vector2 = b.fget.call()
				var t0: Vector2 = b.tget.call()
				var j = 0.0 if b.k == "heal" else 1.6
				var to = t0 + Vector2(rnd(-j, j), rnd(-j, j))
				var fade = minf(1.0, minf(b.life * 6.0, (b.max - b.life) * 12.0))
				_glow_line(g, f, to, b.col, b.w * (0.85 + sin(t * 60.0) * 0.15), fade)
				g.draw_circle(to, 3.5 + randf() * 3.0, Color(b.col, 0.5 * fade))
	for ch in charges:
		var p: Vector2 = ch.get_pos.call()
		var k: float = 1.0 - ch.life / ch.max
		var r: float = ch.r * (0.3 + k * 0.9 if ch.get("grow", false) else 1.0 - k * 0.3)
		if ch.get("style", "") == "positron":
			var energy: float = clampf(k, 0.0, 1.0)
			var phase: float = t * (2.0 + energy * 4.0)
			var fwd: Vector2 = ch.dir_get.call() if ch.has("dir_get") else Vector2.UP
			_dot(g, p, r * (3.2 + energy * 0.9), Color(ch.col, 0.10 + energy * 0.13))
			_dot(g, p - fwd * 15.0, r * 1.8, Color(ch.col, 0.06 + energy * 0.08))
			# Restrained reflected energy runs back along the bow plating; the charge
			# itself remains localized to the recessed muzzle.
			var hull_light_start: Vector2 = p - fwd * 12.0
			var hull_light_end: Vector2 = p - fwd * 72.0
			g.draw_line(hull_light_start, hull_light_end, Color(ch.col, 0.045 + energy * 0.085), maxf(2.0, r * 0.44), true)
			g.draw_line(hull_light_start, hull_light_end, Color(0.9, 0.97, 1.0, 0.12 + energy * 0.12), maxf(1.0, r * 0.11), true)
			g.draw_arc(p, r * (1.25 + energy * 0.3), phase, phase + TAU * 0.84, 36, Color(ch.col, 0.34 + energy * 0.48), 1.3 + energy * 0.9, true)
			g.draw_arc(p, r * 0.82, -phase * 0.72, -phase * 0.72 + TAU * 0.66, 30, Color(0.92, 0.97, 1.0, 0.30 + energy * 0.52), 1.0 + energy * 0.8, true)
			for arc_index in 4:
				var arc_start: float = phase + float(arc_index) * PI * 0.5
				g.draw_arc(p, r * (1.72 + energy * 0.12), arc_start, arc_start + 0.42 + energy * 0.16, 10, Color(ch.col, 0.34 + energy * 0.44), 1.5, true)
			_dot(g, p, r * (0.55 + energy * 0.58), Color(1.0, 1.0, 1.0, 0.62 + energy * 0.32))
		else:
			_dot(g, p, r * 2.0, ch.col)
			_dot(g, p, r * 0.8, Color.WHITE)
	for f in flashes:
		var k: float = f.life / f.max
		match f.k:
			"dot":
				_dot(g, f.p, f.r * (0.6 + k * 0.4) * 1.6, Color(f.col, k))
			"ring":
				g.draw_arc(f.p, f.r1 - (f.r1 - f.r0) * k, 0, TAU, 40, Color(f.col, k * 0.7), f.w, true)
			"shield":
				var e: Dictionary = f.e.call()
				var sp = minf(minf(f.span, 0.52), 18.0 / maxf(10.0, e.rx))
				_ellipse_arc(g, e.c, e.rx, e.ry, f.a - sp, f.a + sp, Color(DB.WC.shield, k * 0.55), f.lw)
				_ellipse_arc(g, e.c, e.rx, e.ry, f.a - sp, f.a + sp, Color(DB.WC.shield, k * 0.12), f.lw * 2.6)
				if f.big:
					_ellipse_arc(g, e.c, e.rx, e.ry, 0, TAU, Color(DB.WC.shield, k * 0.05), 1.0, 40)
			"streak":
				var qq = 1.0 - k
				var hp: Vector2 = f.s.lerp(f.e, minf(1.0, qq * qq * 1.6))
				var dir: Vector2 = (f.e - f.s).normalized()
				_glow_line(g, hp - dir * (60.0 * k + 10.0), hp, f.col, float(f.get("w", 1.2)), minf(1.0, k * 2.0))
			"tunnel":
				var qq = 1.0 - k
				var a = sin(minf(1.0, qq / 0.75) * PI)
				var L: float = f.len * (0.6 + qq * 0.8)
				var Wd: float = f.len * (0.20 + float(f.get("flare", 1.0)) * 0.025) * a + 2.0
				g.draw_set_transform(f.p, f.rot, Vector2(Wd / L, 1.0))
				_dot(g, Vector2.ZERO, L, Color(0.75, 0.85, 1, a * 0.5))
				g.draw_set_transform(Vector2.ZERO)
			"lightning":
				var pts: Array = f.pts
				for j in range(1, pts.size()):
					var a: Vector2 = pts[j - 1]
					var b2: Vector2 = pts[j]
					var zig = PackedVector2Array([a])
					for n in range(1, 8):
						zig.append(a.lerp(b2, n / 8.0) + Vector2(rnd(-5, 5), rnd(-5, 5)))
					zig.append(b2)
					g.draw_polyline(zig, Color(f.col, minf(1.0, k * 2.0)), 2.4, true)
					g.draw_polyline(zig, Color(0.91, 0.94, 1, minf(1.0, k * 2.0)), 1.0, true)
			"rift":
				var qq = 1.0 - k
				var open = minf(1.0, qq * 1.6)
				var a = minf(1.0, k * 5.0) * open
				var L: float = f.len * (0.4 + open * 0.9)
				var flare: float = float(f.get("flare", 1.0))
				g.draw_set_transform(f.p, f.rot)
				g.draw_rect(Rect2(-0.6 - open * 1.5 * flare, -L / 2.0, 1.2 + open * 3.0 * flare, L), Color(f.col, a * 0.85))
				g.draw_rect(Rect2(-0.4 - open * 0.35, -L / 2.0 * 0.9, 0.8 + open * 0.7, L * 0.9), Color(1, 1, 1, a))
				for n in 5:
					g.draw_rect(Rect2(-open * rnd(3, 10), (randf() - 0.5) * L, open * rnd(6, 20), 0.6), Color(1, 1, 1, a * 0.6))
				g.draw_set_transform(Vector2.ZERO)
			"scan":
				var yy: float = f.p.y + f.r - (1.0 - k) * f.r * 2.0
				g.draw_rect(Rect2(f.p.x - f.r, yy - 0.75, f.r * 2.0, 1.5), Color(0.5, 0.89, 1, k * 0.8))
				g.draw_rect(Rect2(f.p.x - f.r, yy, f.r * 2.0, f.r * 0.6), Color(0.5, 0.89, 1, k * 0.12))
			"bubble":
				var e: Dictionary = f.e.call()
				if not e.alive:
					continue
				var a = minf(1.0, minf(f.life * 2.0, (f.max - f.life) * 5.0))
				_ellipse_arc(g, e.c, e.rx + 3.0, e.ry + 3.0, 0, TAU, Color(DB.WC.shield, a * (0.45 + sin(t * 9.0) * 0.1)), 1.4, 40)
				for j in 6:
					var an = j * 1.047 + t * 0.6
					g.draw_line(e.c + Vector2(cos(an) * (e.rx + 3.0), sin(an) * (e.ry + 3.0)), e.c + Vector2(cos(an + 1.047) * (e.rx + 3.0), sin(an + 1.047) * (e.ry + 3.0)), Color(DB.WC.shield, a * 0.25), 1.0)
			"shieldpop":
				var e: Dictionary = f.e.call()
				var collapse: float = 1.0 - k
				var radius: float = 1.0 + collapse * 0.34
				var fracture_col := Color("#a9eaff")
				_ellipse_arc(g, e.c, e.rx * radius, e.ry * radius, 0, TAU, Color(DB.WC.shield, k * 0.8), 3.2 * k + 0.5, 48)
				_ellipse_arc(g, e.c, e.rx * (0.72 + collapse * 0.52), e.ry * (0.72 + collapse * 0.52), 0, TAU, Color(fracture_col, k * 0.55), 1.3 * k, 40)
				for j in range(0, 8, 2):
					var a0: float = j * TAU / 8.0 + collapse * 0.28
					var a1: float = a0 + 0.42
					var p0: Vector2 = e.c + Vector2(cos(a0) * e.rx * 0.9, sin(a0) * e.ry * 0.9)
					var p1: Vector2 = e.c + Vector2(cos(a1) * e.rx * 1.18, sin(a1) * e.ry * 1.18)
					g.draw_line(p0, p1, Color(fracture_col, k * 0.72), 1.8 * k + 0.4, true)
			"boom":
				var r: float = f.r * (1.15 - k * 0.6)
				_dot(g, f.p, r * 1.6, Color(1, (160.0 + k * 80.0) / 255.0, 0.35, k * 0.85))
				_dot(g, f.p, r * 0.7, Color(1, 1, 0.9, maxf(0.0, k - 0.5) * 2.0))
	for p in parts:
		var k: float = p.life / p.max
		if p.k == "spark":
			var col: Color = Color(p.col, k)
			_spark_points.append(p.p)
			_spark_points.append(p.p - p.v * 0.035)
			_spark_colors.append(col)
			continue
		if p.k != "shard" and p.k != "plus" and p.k != "chunk":
			continue
		_flush_spark_batch(g)
		match p.k:
			"shard":
				var d = Vector2(cos(p.a), sin(p.a)) * p.len / 2.0
				g.draw_line(p.p - d, p.p + d, Color(DB.WC.shield, k), 1.4, true)
			"plus":
				g.draw_rect(Rect2(p.p.x - 3, p.p.y - 0.8, 6, 1.6), Color(DB.WC.heal, k))
				g.draw_rect(Rect2(p.p.x - 0.8, p.p.y - 3, 1.6, 6), Color(DB.WC.heal, k))
			"chunk":
				g.draw_rect(Rect2(p.c - Vector2(1.4, 1.4), Vector2(2.8, 2.8)), Color(DB.WC.ore, k))
	_flush_spark_batch(g)
	for w in waves:
		var k = minf(1.0, w.life / w.max * 3.0)
		var dir: Vector2 = w.v.normalized()
		var nrm = Vector2(-dir.y, dir.x)
		var h: Array = w.hist
		for j in range(1, h.size()):
			var f = 1.0 - float(j) / h.size()
			for sg in [1, -1]:
				var o1: float = sin(w.ph - (j - 1) * 0.7) * w.w * f * sg
				var o2: float = sin(w.ph - j * 0.7) * w.w * f * sg
				g.draw_line(h[j - 1] + nrm * o1, h[j] + nrm * o2, Color(w.c1, f * 0.7 * k), 1.6 * f + 0.4, true)
			g.draw_line(h[j - 1], h[j], Color(w.c2, f * 0.5 * k), 3.0 * f, true)
		_dot(g, w.p, w.w * 2.0, Color(w.c1, 0.7 * k))
		_dot(g, w.p, w.w * 0.8, Color(1, 1, 1, k))
	for s in specials:
		var k = minf(1.0, s.life * 3.0)
		if s.k == "driver":
			var h: Array = s.hist
			for j in range(1, h.size()):
				var f = 1.0 - float(j) / h.size()
				g.draw_line(h[j - 1], h[j], Color(1, 0.78, 0.47, f * 0.6 * k), 5.0 * f + 1.0, true)
			g.draw_set_transform(s.p, s.v.angle(), Vector2(1.0, 0.56))
			_dot(g, Vector2.ZERO, 16, Color(1, 0.78, 0.43, 0.8 * k))
			g.draw_set_transform(s.p, s.v.angle(), Vector2(1.0, 0.4))
			g.draw_circle(Vector2.ZERO, 6, Color(1, 1, 0.96, k))
			g.draw_set_transform(Vector2.ZERO)
		elif s.k == "storm":
			var R = 12.0 * (1.0 + sin(t * 30.0) * 0.15)
			_dot(g, s.p, R * 2.2, Color(0.47, 0.63, 1, 0.75 * k))
			_dot(g, s.p, R * 0.7, Color(0.92, 0.95, 1, k))
			for n in 5:
				var a = rnd(0, TAU)
				var pts = PackedVector2Array([s.p + Vector2(cos(a), sin(a)) * 4.0])
				for j in range(1, 5):
					var aa = a + rnd(-0.4, 0.4)
					pts.append(s.p + Vector2(cos(aa), sin(aa)) * R * j * 0.45)
				g.draw_polyline(pts, Color(0.75, 0.82, 1, 0.8 * k), 1.0, true)
	for n in novas:
		var k: float = n.life / n.max
		for sg in [1, -1]:
			var pts = PackedVector2Array()
			for j in 65:
				var a = j / 64.0 * TAU
				var rr: float = n.r + sin(a * 9.0 + t * 14.0 * sg) * 5.0 * k
				pts.append(n.p + Vector2(cos(a), sin(a)) * rr)
			g.draw_polyline(pts, Color(n.c1, 0.6 * k), 1.6, true)
		g.draw_arc(n.p, n.r, 0, TAU, 64, Color(1, 1, 1, 0.5 * k), 3.0 * k, true)

## Normal-blend layer on top: flak puffs, missile bodies, floating text.
func draw_top(g: CanvasItem, text_rot := 0.0) -> void:
	for f in flashes:
		if f.k != "puff":
			continue
		var k: float = f.life / f.max
		g.draw_circle(f.p, f.r * (1.1 - k * 0.6), Color(0.65, 0.67, 0.71, k * 0.5))
	for m in missiles:
		if m.photon:
			continue
		g.draw_set_transform(m.p, m.v.angle(), Vector2(m.sz, m.sz))
		g.draw_rect(Rect2(-4, -0.9, 6, 1.8), Color("#c9d2dc"))
		g.draw_rect(Rect2(1.6, -0.9, 1.4, 1.8), DB.WC.missile)
	g.draw_set_transform(Vector2.ZERO)
	if font == null:
		return
	for p in parts:
		if p.k != "text":
			continue
		var k: float = p.life / p.max
		var a = minf(1.0, k * 2.0)
		g.draw_set_transform(p.p, text_rot)
		g.draw_string(font, Vector2(-29.4, 0.6), p.str, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color(0, 0, 0, 0.6 * a))
		g.draw_string(font, Vector2(-30, 0), p.str, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color(p.col, a))
	g.draw_set_transform(Vector2.ZERO)
