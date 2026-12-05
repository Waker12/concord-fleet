class_name FleetGeometry
extends RefCounted
## Pure geometry shared by the battle fleet controller and the deployment controller:
## hull envelopes, class clearances and the packing of ships into formation lanes.
##
## Fleet frame: x is lateral (right of the heading is +x), y is distance BEHIND the anchor
## (the anchor is the front-centre of the formation). `to_world` / `to_lane` convert.

## Minimum clear gap kept between two hull envelopes of this class. Capitals need far more room.
const CLASS_GAP := {"light": 30.0, "medium": 42.0, "large": 70.0, "capital": 120.0}
## Row ordering: screens first, then the main line, then support and siege behind.
const ROLE_ROW := {"front": 0, "mid": 1, "back": 2}
const ROW_WIDTH_CAP := 820.0

static func gap_of(cls: String) -> float:
	return float(CLASS_GAP.get(cls, 42.0))

## Half-extent of a hull along an arbitrary world direction, given its heading (ellipse radius).
static func reach(rad: float, length: float, rot: float, dir: Vector2) -> float:
	var ra: float = maxf(rad, length * 0.5)       # along the hull
	var rb: float = rad                            # across the hull
	var axis := Vector2(sin(rot), -cos(rot))
	var c: float = dir.dot(axis)
	var s2: float = 1.0 - c * c
	return ra * rb / sqrt(rb * rb * c * c + ra * ra * s2 + 0.0001)

static func to_world(anchor: Vector2, heading: Vector2, lane: Vector2) -> Vector2:
	var right := Vector2(-heading.y, heading.x)
	return anchor + right * lane.x - heading * lane.y

static func to_lane(anchor: Vector2, heading: Vector2, p: Vector2) -> Vector2:
	var right := Vector2(-heading.y, heading.x)
	var d: Vector2 = p - anchor
	return Vector2(d.dot(right), -d.dot(heading))

## Footprint record for a ship id (no Unit needed: used for arrivals that have not spawned yet).
static func footprint_of(sid: String, sc_override := -1.0) -> Dictionary:
	var hull: Dictionary = DB.ships[sid]
	var sc: float = float(DB.U[sid].sc) if sc_override < 0.0 else sc_override
	var rad: float = float(hull.bounds.hw) * sc
	var length: float = float(hull.bounds.bot - hull.bounds.top) * sc
	var cls: String = DB.ship_class(sid)
	var role: String = str(DB.U[sid].get("role", "mid"))
	var siege: bool = int(DB.U[sid].get("siege", 0)) > 0
	return {"id": sid, "rad": rad, "length": length, "cls": cls, "role": role, "siege": siege,
		"sc": sc, "clear": rad + gap_of(cls) * 0.5, "size": float(DB.U[sid].get("hp", 100))}

static func footprint_of_unit(u) -> Dictionary:
	var cls: String = DB.ship_class(u.ship)
	return {"id": u.ship, "rad": u.rad, "length": u.length, "cls": cls, "role": u.role,
		"siege": u.def.has("siege_weapon") or int(u.def.get("siege", 0)) > 0, "sc": u.s,
		"clear": u.rad + gap_of(cls) * 0.5, "size": float(u.maxhp)}

static func _row_of(fp: Dictionary) -> int:
	if bool(fp.siege):
		return 3
	return int(ROLE_ROW.get(str(fp.role), 1))

## Pack footprints into lanes. Returns an Array of Vector2 lane offsets, index-aligned with `items`.
## `start_depth` lets reinforcements be packed behind rows that already exist.
## Rows are ordered by role; inside a row the largest hull takes the centre and the rest
## alternate outwards, so the geometry is stable for a given set of ships.
static func pack(items: Array, start_depth := 0.0, width_cap := ROW_WIDTH_CAP) -> Array:
	var order: Array = []
	for i in items.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var fa: Dictionary = items[a]
		var fb: Dictionary = items[b]
		var ra: int = _row_of(fa)
		var rb: int = _row_of(fb)
		if ra != rb:
			return ra < rb
		if absf(float(fa.size) - float(fb.size)) > 0.5:
			return float(fa.size) > float(fb.size)
		return a < b)
	var out: Array = []
	out.resize(items.size())
	var depth := start_depth
	var prev_half := 0.0
	var idx := 0
	var first_row := true
	while idx < order.size():
		var row_kind: int = _row_of(items[order[idx]])
		var row: Array = []
		var width := 0.0
		while idx < order.size() and _row_of(items[order[idx]]) == row_kind:
			var fp: Dictionary = items[order[idx]]
			var w: float = float(fp.rad) * 2.0 + gap_of(str(fp.cls))
			if not row.is_empty() and width + w > width_cap:
				break
			row.append(order[idx])
			width += w
			idx += 1
		var row_half := 0.0
		var row_gap := 0.0
		for i in row:
			row_half = maxf(row_half, float(items[i].length) * 0.5)
			row_gap = maxf(row_gap, gap_of(str(items[i].cls)))
		if not first_row or start_depth > 0.0:
			depth += prev_half + row_half + row_gap
		first_row = false
		prev_half = row_half
		# centre-out ordering inside the row
		var placed: Array = []
		for k in row.size():
			var i2: int = row[k]
			if k % 2 == 0:
				placed.push_back(i2)
			else:
				placed.push_front(i2)
		var half := width * 0.5
		var cursor := -half
		for i3 in placed:
			var wi: float = float(items[i3].rad) * 2.0 + gap_of(str(items[i3].cls))
			out[i3] = Vector2(cursor + wi * 0.5, depth)
			cursor += wi
	return out

## Depth (distance behind the anchor) just past the last occupied row of a set of lanes.
static func depth_of(items: Array, lanes: Array) -> float:
	var deepest := 0.0
	for i in lanes.size():
		deepest = maxf(deepest, float(lanes[i].y) + float(items[i].length) * 0.5 + gap_of(str(items[i].cls)))
	return deepest
