class_name Targeting
extends RefCounted
## Role-, range- and objective-aware target selection. One owner of `Unit.tgt` (what the hull's
## weapons engage) and `Unit.obj` (the structure a siege hull is driving at).
##
## Stability: a ship keeps its target until it dies, leaves reach, or the re-evaluation timer fires
## and a clearly better candidate exists (hysteresis). Timers are staggered by ship id so a whole
## fleet never re-scores in the same tick.

const KEEP_BONUS := 0.22          # score advantage the current target enjoys
const RETARGET_S := 0.6
const SCREEN_RANGE_CAP := 240.0   # ordinary hulls defend themselves against ships this close
const SIEGE_SCREEN_CAP := 260.0

var sim

func _init(s) -> void:
	sim = s

## Returns the ship/structure the hull's weapons should engage. Also refreshes `u.obj`.
func select(u: Ent.Unit, dt: float) -> Ent.Body:
	u.tgt_t -= dt
	var def: Dictionary = u.def
	var siege_cannon: bool = def.has("siege_weapon")
	var siege_class: bool = int(def.get("siege", 0)) > 0
	var reach: float = float(def.rng) * sim.range_k
	# the structural objective is cheap and independent of the re-score timer
	if siege_cannon or siege_class or sim.has_structures_hostile(u.team):
		if u.obj == null or not u.obj.alive or u.tgt_t <= 0.0:
			u.obj = _objective_structure(u)
	else:
		u.obj = null
	var keep: Ent.Body = u.tgt
	if keep != null and (not keep.alive or u.pos.distance_squared_to(keep.pos) > pow(reach * 1.08 + 20.0, 2.0)):
		keep = null
	if keep != null and u.tgt_t > 0.0:
		return keep
	u.tgt_t = RETARGET_S + float(u.id % 5) * 0.07
	var ship := _best_ship(u, reach, keep)
	var tg: Ent.Body = _choose(u, ship, reach)
	if tg == null:
		tg = sim.nearest(u, sim.softs(u.team), reach)
	if tg == null:
		tg = _structure_in_reach(u, reach + 20.0)
	if tg != u.tgt:
		u.run_side = 0.0
	u.tgt = tg
	return tg

## Weapon target vs spinal-cannon objective for hulls that carry a dedicated siege weapon.
func cannon_target(u: Ent.Unit) -> Ent.Body:
	if u.obj != null and u.obj.alive:
		return u.obj
	return u.tgt

func _choose(u: Ent.Unit, ship: Ent.Body, reach: float) -> Ent.Body:
	var def: Dictionary = u.def
	var siege_cannon: bool = def.has("siege_weapon")
	var siege_class: bool = int(def.get("siege", 0)) > 0
	var structure: Ent.Body = _structure_in_reach(u, reach + 20.0)
	if siege_cannon:
		# ordinary mounts screen ships; the spinal weapon is steered separately by cannon_target()
		return ship if ship != null else structure
	if siege_class:
		if u.ship == "auger":
			return structure       # a contact-range breaching drill: structures only
		if ship == null:
			return structure
		if structure == null:
			return ship
		var ship_d: float = u.pos.distance_to(ship.pos)
		var struct_d: float = u.pos.distance_to(structure.pos)
		var screen: float = minf(SIEGE_SCREEN_CAP, float(def.rng) * 0.62)
		return ship if ship_d <= screen or ship_d < struct_d * 0.78 else structure
	if structure == null:
		return ship
	if ship == null:
		return structure
	# ordinary hulls: defend against close ships, otherwise take the base when it is comparably near
	var sd: float = u.pos.distance_to(ship.pos)
	var td: float = u.pos.distance_to(structure.pos)
	var screen2: float = minf(SCREEN_RANGE_CAP, reach * 0.55)
	if sd <= screen2:
		return ship
	return structure if td <= sd * 1.25 else ship

func _best_ship(u: Ent.Unit, reach: float, keep: Ent.Body) -> Ent.Body:
	var best: Ent.Body = null
	var best_score := INF
	var def: Dictionary = u.def
	var pref_cap: bool = int(def.get("prefCap", 0)) > 0
	var light: bool = u.size == "s"
	for e in sim.foes(u.team):
		var d2: float = u.pos.distance_squared_to(e.pos)
		if d2 >= reach * reach:
			continue
		var d: float = sqrt(d2)
		var score: float = d / reach * 0.6 + (e.hp + e.sh) / maxf(1.0, e.maxhp + e.maxsh) * 0.35
		# immediate threats: whoever is shooting at this hull, or at a hull right beside it
		if e.tgt == u:
			score -= 0.28
		elif e.tgt != null and e.tgt is Ent.Unit and e.tgt.team == u.team and e.tgt.pos.distance_squared_to(u.pos) < 40000.0:
			score -= 0.12
		if pref_cap and e.def.get("cap", 0):
			score -= 0.5
		if light and e.size == "s":
			score -= 0.08
		if e == keep:
			score -= KEEP_BONUS
		if score < best_score:
			best_score = score
			best = e
	return best

## Nearest hostile structure regardless of range (defence platforms first): the siege objective.
func _objective_structure(u: Ent.Unit) -> Ent.Body:
	var best: Ent.Body = null
	var best_d := INF
	for s in sim.stations:
		if not s.alive or not sim.hostile(u.team, s.team) or s.team == "civ":
			continue
		var d: float = u.pos.distance_squared_to(s.pos)
		if d < best_d:
			best_d = d
			best = s
	if best != null:
		return best
	var ef: Ent.Flag = sim.flag[sim.other(u.team)]
	return ef if ef.alive and sim.hostile(u.team, ef.team) else null

## A hostile structure inside weapon reach (defence platforms first, then nearest).
func _structure_in_reach(u: Ent.Unit, reach: float) -> Ent.Body:
	var best: Ent.Body = null
	var best_score := INF
	var minr: float = float(u.def.get("minr", 0.0))
	for s in sim.stations:
		if not s.alive or not sim.hostile(u.team, s.team) or s.team == "civ":
			continue
		var d: float = u.pos.distance_to(s.pos)
		if d >= reach or d < minr:
			continue
		var score: float = d - (200.0 if s.sid == "defense" else 0.0)
		if score < best_score:
			best_score = score
			best = s
	if best == null:
		var ef: Ent.Flag = sim.flag[sim.other(u.team)]
		if ef.alive and sim.hostile(u.team, ef.team) and u.pos.distance_to(ef.pos) < reach + 30.0 and u.pos.distance_to(ef.pos) >= minr:
			best = ef
	return best
