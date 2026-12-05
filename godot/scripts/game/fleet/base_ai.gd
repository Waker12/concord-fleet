class_name BaseAI
extends RefCounted
## Base automation for standalone skirmishes (no strategic campaign). It never moves a ship: it
## only decides what a side's bases build, research, retool and warp in. Ship behaviour belongs to
## BattleFleets / ShipControl, arrivals to Deployment.
##
## Roles (unchanged by the rewrite): the hostile side researches, retools, expands, grows its base and
## calls relay reinforcements; your ally only retools its docks to counter what the enemy fields.
## Every roll uses the sim's seeded RNG, so a skirmish with the same seed replays identically.

const BUILD_PLAN := [["heavydock", "prism"], ["heavydock", "falchion"], ["relay", ""], ["capyard", "leviathan"],
	["heavydock", "vanguard"], ["defense", ""], ["lightdock", "wasp"], ["capyard", "paladin"]]
const SIEGE_DOCKS := ["bombard", "breacher", "auger"]

var sim
var research_t := 25.0
var expand_t := 45.0
var build_t := 50.0
var retool_t := {"red": 30.0, "blue": 25.0}
var relay_queue: Array = []       # [[time, ship id]] scheduled relay reinforcements
var relay_next := 260.0

func _init(s) -> void:
	sim = s
	relay_queue.append([125.0 * sim.diff.warp, "wraith"])
	relay_next = 260.0 * sim.diff.warp

func update(dt: float) -> void:
	_relay_reinforcements()
	_research(dt)
	_retool("red", dt, 32.0, 40.0)
	_retool("blue", dt, 32.0, 40.0)
	_expand(dt)
	_grow(dt)
	_fixed_structures()

func _roll(a: float, b: float) -> float:
	return sim.rng.randf_range(a, b)

func _relay_reinforcements() -> void:
	if not relay_queue.is_empty() and sim.t >= float(relay_queue[0][0]):
		var id: String = relay_queue[0][1]
		if DB.U[id].get("exp", 0) and sim.exp_alive("red"):
			relay_queue[0][0] += 20.0
		else:
			relay_queue.pop_front()
			if sim.warp_state("red", DB.warp_of(id)) == "":
				sim.deploy.relay_warp("red", id)
				sim.intel_text("Hyperspace signature: enemy %s inbound" % DB.ships[id].name)
	if sim.t > relay_next:
		relay_next = sim.t + _roll(60.0, 80.0) * sim.diff.warp
		if sim.warp_state("red", DB.warp_of("wraith")) == "":
			sim.deploy.relay_warp("red", "wraith")

func _research(dt: float) -> void:
	research_t -= dt
	if research_t > 0.0:
		return
	research_t = _roll(30.0, 42.0) * sim.diff.res
	var opts: Array = []
	for u in DB.upgrades:
		if not sim.can_research("red", u.id):
			continue
		if u.ship != null and not sim.stations.any(func(s): return s.team == "red" and s.ship == u.ship):
			continue
		opts.append(u.id)
	if not opts.is_empty():
		sim.start_research("red", opts[sim.rng.randi() % opts.size()])

## What a side's docks should build to counter the enemy fleet it can see (adaptive retooling).
func counter_pick(team: String) -> String:
	var foe: String = sim.other(team)
	var counts := {}
	var any_cap := false
	for u in sim.team_units_of(foe):
		counts[u.ship] = int(counts.get(u.ship, 0)) + 1
		if u.def.get("cap", 0):
			any_cap = true
	var n := func(k: String) -> int: return int(counts.get(k, 0))
	var siege_docks: int = sim.stations.filter(func(s): return s.team == team and SIEGE_DOCKS.has(s.ship)).size()
	if sim.t > 140.0 and siege_docks < 2:
		return ["bombard", "auger"][siege_docks]
	if n.call("wasp") >= 3:
		return "aegis"
	if any_cap or n.call("aegis") >= 2:
		return "lancer"
	if n.call("lancer") >= 3:
		return "prism"
	if n.call("hornet") >= 2:
		return "wasp"
	return ""

func _retool(team: String, dt: float, lo: float, hi: float) -> void:
	retool_t[team] -= dt
	if retool_t[team] > 0.0:
		return
	retool_t[team] = _roll(lo, hi)
	var want := counter_pick(team)
	if want == "" or sim.stations.any(func(s): return s.team == team and s.ship == want):
		return
	var dock_t: String = "heavydock" if ["prism", "bombard", "breacher", "auger"].has(want) else "lightdock"
	for s in sim.stations:
		if s.team == team and s.sid == dock_t and s.ship != want and not SIEGE_DOCKS.has(s.ship):
			# the hostile side keeps some of its anti-ship docks; your ally always retools
			if team == "red" and ["aegis", "lancer"].has(s.ship) and sim.rng.randf() >= 0.4:
				continue
			s.ship = want
			s.prog = 0
			if sim.vis(s.pos):
				sim.fx.refit(s.pos, 26)
			if team == "red":
				sim.intel_text("Enemy retooled a dock to " + DB.ships[want].name)
			else:
				sim.toast.emit("Ally command retooled a dock to " + DB.ships[want].name)
			return
	if team == "red" and sim.flag.red.alive and not sim.stations.any(func(s): return s.team == "red" and s.slot_id == "8"):
		sim.add_station("red", "8", dock_t, want, 0.0, sim.slot_pos("red", 8))
		sim.intel_text("Enemy built a %s dock" % DB.ships[want].name)

func _expand(dt: float) -> void:
	expand_t -= dt
	if expand_t > 0.0 or not sim.flag.red.alive:
		return
	expand_t = _roll(40.0, 55.0)
	var circles: Array = sim.field_circles("red")
	for k in 20:
		var c: Array = circles[sim.rng.randi() % circles.size()]
		var a: float = PI / 2.0 + _roll(-1.0, 1.0)
		var p: Vector2 = c[0] + Vector2(cos(a), sin(a)) * c[1] * 0.85
		if p.y < DB.H * 0.5 and sim.can_place("red", "outpost", p) == "":
			sim.send_builder("red", p)
			break

func _grow(dt: float) -> void:
	build_t -= dt
	if build_t > 0.0 or not sim.flag.red.alive:
		return
	build_t = _roll(48.0, 62.0) * sim.diff.res
	var built: int = sim.stations.filter(func(s): return s.team == "red" and s.slot_id.begins_with("g")).size()
	if built >= BUILD_PLAN.size():
		return
	var pl: Array = BUILD_PLAN[built]
	for si in Sim.SLOTS.size():
		if si == Sim.XPAD:
			continue
		var sp: Vector2 = sim.slot_pos("red", si)
		if not sim.stations.any(func(s): return s.team == "red" and s.pos.distance_to(sp) < 30.0):
			sim.add_station("red", "g%d" % built, pl[0], pl[1], 0.0, sp)
			sim.intel_text("Enemy is building a " + DB.stations[pl[0]].name)
			break

## Fixed-time structures of the hostile build order (artillery platform, experimental gantry).
func _fixed_structures() -> void:
	if not sim.flag.red.alive:
		return
	if sim.t > 200.0 and not sim.stations.any(func(s): return s.team == "red" and s.sid == "artillery"):
		var ap: Vector2 = sim.find_spot("red", "artillery", sim.flag.red.pos + Vector2(0, 190))
		if sim.can_place("red", "artillery", ap) == "":
			sim.add_station("red", "art", "artillery", "", 0.0, ap)
			sim.intel_text("Enemy is building an Artillery Platform")
	if sim.t > 150.0 and not sim.stations.any(func(s): return s.team == "red" and s.sid == "gantry"):
		var builds: Array = DB.stations.gantry.builds
		sim.add_station("red", str(Sim.XPAD), "gantry", builds[sim.rng.randi() % builds.size()], 0.0, sim.slot_pos("red", Sim.XPAD))
