class_name Engineering
extends RefCounted
## Your ship's refit: hardpoints, modules, hull tiers (paid in tech) and the cargo hold.
## State is a plain Dictionary kept by the Campaign: {tier, w: [module ids], u: [module ids], cargo: [module ids]}.
## Modules come from salvage crates and allied-base shops. Weapon modules add a real turret (or launch tube)
## at their hardpoint, so the refit shows on the sprite; utility modules change stats (some add a small mount).

const MODULES := {
	"kinetic": {"name": "Kinetic battery", "kind": "w", "price": 160, "tur": "battery", "r": 3.8, "dt": "kinetic",
		"desc": "Orange slugs. Ignores most armor.", "w": {"t": "gun", "cd": 5.0, "dmg": 36, "ch": 0.4}},
	"beam": {"name": "Beam laser", "kind": "w", "price": 200, "tur": "laser", "r": 2.8, "dt": "laser",
		"desc": "Holds a cyan beam on target. Strong vs shields.", "w": {"t": "lasbeam", "cd": 3.4, "dps": 14, "dur": 1.4, "ch": 0.3}},
	"photon": {"name": "Photon launcher", "kind": "w", "price": 240, "tur": "", "icon": "tur:ion:top:blue", "dt": "photon",
		"desc": "Slow homing torpedo. Point defense can't stop it.", "w": {"t": "photon", "cd": 12.0, "dmg": 130}},
	"flak": {"name": "Flak turret", "kind": "w", "price": 120, "tur": "flak", "r": 3.6, "dt": "flak",
		"desc": "Bursts that shred fighters, drones and bombers.", "w": {"t": "flak", "cd": 3.6, "dmg": 16}},
	"missile": {"name": "Missile pod", "kind": "w", "price": 180, "tur": "pod", "r": 3.2, "dt": "missile",
		"desc": "Three missiles per salvo. Hard on hulls.", "w": {"t": "missiles", "cd": 11.0, "dmg": 24, "n": 3}},
	# heavier families: each needs a bigger hull frame (Mk)
	"photon_m": {"name": "Medium photon torpedo", "kind": "w", "price": 320, "tier": 2, "tur": "ion", "r": 3.4, "dt": "photon",
		"desc": "Bigger homing torpedo with a wider splash.", "w": {"t": "photon", "cd": 12.0, "dmg": 210, "aoe": 36.0, "sz": 1.3}},
	"photon_h": {"name": "Heavy photon torpedo", "kind": "w", "price": 460, "tier": 3, "tur": "ion", "r": 4.2, "dt": "photon",
		"desc": "Slow, huge torpedo. Wrecks whole formations.", "w": {"t": "photon", "cd": 15.0, "dmg": 340, "aoe": 50.0, "sz": 1.7, "sp": 80.0}},
	"plasma": {"name": "Plasma cannon", "kind": "w", "price": 220, "tur": "cannon", "r": 3.6, "dt": "plasma",
		"desc": "Charged violet bolt. Strong against armor.", "w": {"t": "megaplasma", "cd": 7.0, "dmg": 95, "ch": 0.9, "bw": 5.0}},
	"plasma_h": {"name": "Heavy plasma cannon", "kind": "w", "price": 380, "tier": 3, "tur": "cannon", "r": 4.6, "dt": "plasma",
		"desc": "Bigger bolt that splashes on impact.", "w": {"t": "megaplasma", "cd": 8.5, "dmg": 180, "ch": 1.3, "bw": 8.0, "aoe": 22.0}},
	"plasma_mega": {"name": "Mega plasma cannon", "kind": "w", "price": 620, "tier": 4, "tur": "cannon", "r": 5.6, "dt": "plasma",
		"desc": "A sun in a barrel. Long charge, enormous splash.", "w": {"t": "megaplasma", "cd": 12.0, "dmg": 360, "ch": 2.0, "bw": 12.0, "aoe": 40.0}},
	"rail": {"name": "Rail slug launcher", "kind": "w", "price": 200, "tur": "rail", "r": 3.4, "dt": "kinetic",
		"desc": "Fast orange slug at long range.", "w": {"t": "cannon", "cd": 5.5, "dmg": 70, "ch": 0.6}},
	"rail_h": {"name": "Heavy rail slug launcher", "kind": "w", "price": 420, "tier": 3, "tur": "rail", "r": 4.6, "dt": "kinetic",
		"desc": "Every slug punches through the whole line.", "w": {"t": "cannon", "cd": 7.5, "dmg": 150, "ch": 0.9, "pierce": 1}},
	"missile_h": {"name": "Heavy missile rack", "kind": "w", "price": 300, "tier": 2, "tur": "pod", "r": 3.8, "dt": "missile",
		"desc": "Five-missile ripple salvo.", "w": {"t": "missiles", "cd": 12.0, "dmg": 30, "n": 5}},
	"warhead": {"name": "Warhead missile", "kind": "w", "price": 650, "tier": 4, "tur": "pod", "r": 4.8, "dt": "missile",
		"desc": "One slow nuclear warhead. Point defense can stop it; if it lands, everything nearby burns.", "w": {"t": "nuke", "cd": 30.0, "dmg": 420, "aoe": 95.0}},
	"deathray": {"name": "Death ray", "kind": "w", "price": 800, "tier": 5, "tur": "lance", "r": 5.0, "dt": "beam",
		"desc": "Charges, then holds a thick magenta beam that melts shields and hulls.", "w": {"t": "deathray", "cd": 13.0, "dps": 75, "dur": 2.2, "ch": 1.6, "bw": 5.0}},
	"shield": {"name": "Shield booster", "kind": "u", "price": 180, "tur": "dish", "r": 2.6, "desc": "+40% shield capacity."},
	"armor": {"name": "Armor plating", "kind": "u", "price": 150, "tur": "", "icon": "tur:quad:top:blue",
		"desc": "+20% hull and +3 armor per hit."},
	"repair": {"name": "Repair drones", "kind": "u", "price": 200, "tur": "heal", "r": 2.4,
		"desc": "Repairs 1% hull per second after 4 s out of fire."},
	"pd": {"name": "Point defense", "kind": "u", "price": 110, "tur": "pd", "r": 2.2, "desc": "Shoots down missiles near you."},
	"jump": {"name": "Jump capacitor", "kind": "u", "price": 140, "tur": "", "icon": "tur:prism:top:blue",
		"desc": "Combat jump charge 8 s -> 4.5 s."},
}
## Weapon upgrade tracks, bought per weapon module with tech. Every weapon takes every track.
const UPG := {
	"ms": {"name": "Multishot", "max": 2, "cost": [3, 5], "glyph": "x2", "desc": "+1 extra shot per volley"},
	"rl": {"name": "Fast reload", "max": 3, "cost": [1, 2, 3], "glyph": "RL", "desc": "-12% reload time"},
	"rg": {"name": "Long range", "max": 3, "cost": [1, 2, 3], "glyph": "RG", "desc": "+10% engagement range"},
	"hl": {"name": "Hull damage", "max": 3, "cost": [1, 2, 3], "glyph": "HL", "desc": "+20% damage to hulls"},
	"sl": {"name": "Shield damage", "max": 3, "cost": [1, 2, 3], "glyph": "SH", "desc": "+20% damage to shields"},
}

static func up_level(e: Dictionary, id: String, track: String) -> int:
	return int(e.get("up", {}).get(id, {}).get(track, 0))

## Tech cost of the next level of `track` on weapon `id` (-1 when maxed).
static func up_cost(e: Dictionary, id: String, track: String) -> int:
	var lv := up_level(e, id, track)
	return -1 if lv >= int(UPG[track].max) else int(UPG[track].cost[lv])

static func upgrade_weapon(e: Dictionary, id: String, track: String) -> void:
	if not e.has("up"):
		e["up"] = {}
	if not e.up.has(id):
		e.up[id] = {}
	e.up[id][track] = up_level(e, id, track) + 1

## hardpoints in hull space (nose -y): weapon mounts on the side sponsons and the spine, utility mounts aft
const W_POINTS := [Vector2(-9.5, -1.0), Vector2(9.5, -1.0), Vector2(0.0, 15.0)]
const U_POINTS := [Vector2(-6.0, 21.0), Vector2(6.0, 21.0), Vector2(0.0, 4.0)]
const TIER_COST := [0, 0, 2, 4, 6, 9]   # tech to reach tier i
const MAX_TIER := 5
const TIER_GAIN := 0.12                 # hull and shield per tier above 1

static func fresh() -> Dictionary:
	return {"tier": 1, "w": ["", ""], "u": ["", ""], "cargo": ["kinetic"], "up": {}}

static func slot_counts(tier: int) -> Vector2i:
	return Vector2i(2 if tier < 3 else 3, 2 if tier < 5 else 3)

static func cargo_cap(e: Dictionary) -> int:
	return 3 + int(e.get("tier", 1))

static func has(e: Dictionary, id: String) -> bool:
	return e.get("w", []).has(id) or e.get("u", []).has(id)

static func _sync_slots(e: Dictionary) -> void:
	var c := slot_counts(e.tier)
	while e.w.size() < c.x:
		e.w.append("")
	while e.u.size() < c.y:
		e.u.append("")

## Fit cargo item `i` into the first free slot of its kind.
static func fit(e: Dictionary, i: int) -> String:
	var id: String = e.cargo[i]
	if int(MODULES[id].get("tier", 1)) > int(e.get("tier", 1)):
		return "%s needs a Mk %d hull" % [MODULES[id].name, int(MODULES[id].tier)]
	var list: Array = e.w if MODULES[id].kind == "w" else e.u
	var k := list.find("")
	if k < 0:
		return "No free %s slot (unfit one first)" % ("weapon" if MODULES[id].kind == "w" else "utility")
	list[k] = id
	e.cargo.remove_at(i)
	return ""

static func fit_at(e: Dictionary, i: int, kind: String, k: int) -> String:
	var id: String = e.cargo[i]
	if int(MODULES[id].get("tier", 1)) > int(e.get("tier", 1)):
		return "%s needs a Mk %d hull" % [MODULES[id].name, int(MODULES[id].tier)]
	if MODULES[id].kind != kind:
		return "That module needs a %s hardpoint" % ("weapon" if MODULES[id].kind == "w" else "utility")
	var list: Array = e.w if kind == "w" else e.u
	var old: String = list[k]
	list[k] = id
	e.cargo.remove_at(i)
	if old != "":
		e.cargo.append(old)
	return ""

static func unfit(e: Dictionary, kind: String, k: int) -> String:
	var list: Array = e.w if kind == "w" else e.u
	if list[k] == "":
		return ""
	if e.cargo.size() >= cargo_cap(e):
		return "Cargo hold full"
	e.cargo.append(list[k])
	list[k] = ""
	return ""

## Tech cost of the next hull tier (-1 at max).
static func next_cost(e: Dictionary) -> int:
	return -1 if e.tier >= MAX_TIER else TIER_COST[e.tier + 1]

static func upgrade(e: Dictionary) -> void:
	e.tier = mini(MAX_TIER, e.tier + 1)
	_sync_slots(e)

## Apply the refit to the captain's stats `d` and a copy of its hull `hull` (turrets, launch points).
static func apply(d: Dictionary, hull: Dictionary, e: Dictionary) -> void:
	var tier: int = e.get("tier", 1)
	var g := 1.0 + TIER_GAIN * (tier - 1)
	d.hp *= g
	d.sh *= g
	d["tier"] = tier
	var turrets: Array = hull.get("turrets", []).duplicate(true)
	var ws: Array = e.get("w", [])
	var best_rg := 0
	for k in ws.size():
		var id: String = ws[k]
		if id == "" or not MODULES.has(id):
			continue
		var m: Dictionary = MODULES[id]
		var hp: Vector2 = W_POINTS[k]
		var w: Dictionary = m.w.duplicate(true)
		w["mod"] = id
		# upgrade tracks
		w["ms"] = up_level(e, id, "ms")
		w.cd = float(w.cd) * pow(0.88, up_level(e, id, "rl"))
		w["hk"] = 1.0 + 0.2 * up_level(e, id, "hl")
		w["sk"] = 1.0 + 0.2 * up_level(e, id, "sl")
		best_rg = maxi(best_rg, up_level(e, id, "rg"))
		if m.tur != "":
			turrets.append({"type": m.tur, "x": hp.x, "y": hp.y, "r": m.r})
			w["tur"] = turrets.size() - 1
		if w.t == "photon" or w.t == "nuke":
			w["at"] = [hp.x, hp.y - 4.0]
		if w.t == "missiles":
			hull["salvo"] = [{"t": "missiles", "pts": [[hp.x - 2.5, hp.y - 2.0], [hp.x + 2.5, hp.y - 2.0], [hp.x, hp.y + 2.0]], "gap": 0.2}]
		d.w.append(w)
	if best_rg > 0:
		d.rng = float(d.rng) * (1.0 + 0.1 * best_rg)
	var us: Array = e.get("u", [])
	for k in us.size():
		var id: String = us[k]
		if id == "" or not MODULES.has(id):
			continue
		var m: Dictionary = MODULES[id]
		if m.tur != "":
			turrets.append({"type": m.tur, "x": U_POINTS[k].x, "y": U_POINTS[k].y, "r": m.r})
		match id:
			"shield": d.sh *= 1.4
			"armor":
				d.hp *= 1.2
				d["ar_add"] = int(d.get("ar_add", 0)) + 3
			"repair": d["rep"] = float(d.get("rep", 0.0)) + 0.01
			"pd": d["pd"] = 1
	hull["turrets"] = turrets

## Sustained damage per second by damage type, from a stats table `d`.
static func dps(d: Dictionary) -> Dictionary:
	var out := {}
	for w in d.get("w", []):
		var t: String = w.t
		var dt: String = {"gun": "kinetic", "cannon": "kinetic", "broadside": "kinetic", "lasbeam": "laser", "pulse": "laser",
			"beam": "beam", "photon": "photon", "flak": "flak", "missiles": "missile", "torp": "missile",
			"megaplasma": "plasma", "nuke": "missile", "deathray": "beam"}.get(t, t)
		var v := 0.0
		if w.has("dps"):
			v = float(w.dps) * float(w.get("dur", 1.0)) / float(w.cd)
		elif w.has("dmg"):
			v = float(w.dmg) * float(w.get("n", 1)) / float(w.cd)
		v *= 1.0 + float(w.get("ms", 0))
		out[dt] = float(out.get(dt, 0.0)) + v
	return out

## What fitting a module changes, as a short preview line.
static func preview(id: String) -> String:
	var m: Dictionary = MODULES[id]
	if m.kind == "w":
		var d := dps({"w": [m.w]})
		var parts: Array = []
		for k in d.keys():
			parts.append("+%.1f %s DPS" % [d[k], k])
		return "Weapon · " + ", ".join(parts) + ("" if int(m.get("tier", 1)) <= 1 else " · needs Mk %d hull" % int(m.tier))
	return "Utility · " + str(m.desc)
