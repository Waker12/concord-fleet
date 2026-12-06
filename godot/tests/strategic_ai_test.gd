extends FleetTestBase
## Strategic Fleet Controller regression: objective selection, defence, assembly and departure,
## route progression (one hop per turn, no teleporting), faction symmetry and determinism.

func _ready() -> void:
	_objectives()
	_assembly_and_route()
	_symmetry()
	_defence()
	_retreat()
	_graph_travel_and_determinism()
	finish("strategic_ai_test")

func _snapshot(c: Campaign) -> String:
	var parts: Array = []
	for f in c.fleets:
		parts.append("%d:%s:%d:%d:%s:%d" % [f.id, f.team, f.node, f.get("goal", -1), f.get("status", ""), f.ships.size()])
	return "|".join(parts) + "#%d,%d" % [c.turn, c.credits]

func _objectives() -> void:
	var c := Campaign.new(42)
	var t: int = StrategicAI.pick_objective(c, Campaign.TEAM_ENEMY, c.capital)
	check("objective: the enemy picks a node the alliance owns", t >= 0 and c.nodes[t].owner == Campaign.TEAM_ALLY, str(t))
	var a: int = StrategicAI.pick_objective(c, Campaign.TEAM_ALLY, c.home)
	check("objective: the alliance picks an enemy-owned node", a >= 0 and c.nodes[a].owner == Campaign.TEAM_ENEMY, str(a))
	c.turn = Campaign.FINAL_PUSH
	check("objective: after the final-push turn both sides go for the core",
		StrategicAI.pick_objective(c, Campaign.TEAM_ENEMY, c.capital) == c.home and StrategicAI.pick_objective(c, Campaign.TEAM_ALLY, c.home) == c.capital)

func _assembly_and_route() -> void:
	var c := Campaign.new(42)
	c.turn = Campaign.ARMADA_EVERY - 1
	StrategicAI.plan(c)
	var inv: Array = c.fleets.filter(func(f): return f.team == Campaign.TEAM_ENEMY and f.get("doctrine", "") == "invasion" and f.get("status", "") == "assembling")
	check("assembly: the invasion force is staged at the capital and announced", inv.size() == 1 and inv[0].node == c.capital and inv[0].goal >= 0)
	if inv.is_empty():
		return
	var f: Dictionary = inv[0]
	var path0: Array = f.path.duplicate()
	var left_early := false
	StrategicAI.plan(c)        # same turn: still assembling
	if f.node != c.capital:
		left_early = true
	c.turn += 1
	c._launch_ready_fleets()
	check("assembly: it departs a turn later, not immediately", not left_early and f.status == "travelling")
	var visited: Array = [f.node]
	var hops := 0
	while not f.path.is_empty() and hops < 12:
		c._move_fleets()
		visited.append(f.node)
		hops += 1
		if f.get("status", "") == "engaged":
			break
	var adjacent := true
	for i in range(1, visited.size()):
		if visited[i] != visited[i - 1] and not c.nodes[visited[i - 1]].links.has(visited[i]):
			adjacent = false
	check("route: it travels the graph one linked node per turn (no teleporting)", adjacent and visited.size() >= 2, str(visited))
	check("route: it follows the staged path in order", path0.is_empty() or visited.slice(1, mini(visited.size(), path0.size() + 1)) == path0.slice(0, mini(visited.size() - 1, path0.size())))

func _symmetry() -> void:
	var c := Campaign.new(42)
	c.turn = 3
	StrategicAI.plan(c)
	var ally: Array = c.fleets.filter(func(f): return f.team == Campaign.TEAM_ALLY and f.get("doctrine", "") == "offensive")
	check("symmetry: the alliance stages an offensive on its own cadence", ally.size() >= 1 and c.nodes[ally[0].goal].owner == Campaign.TEAM_ENEMY)
	var c2 := Campaign.new(42)
	c2.turn = Campaign.ARMADA_EVERY - 1
	StrategicAI.plan(c2)
	var inv: Array = c2.fleets.filter(func(f): return f.team == Campaign.TEAM_ENEMY and f.get("doctrine", "") == "invasion")
	check("symmetry: both factions assemble before departing and target the foe's nodes",
		inv.size() >= 1 and inv[0].status == "assembling" and c2.nodes[inv[0].goal].owner == Campaign.TEAM_ALLY and ally[0].status == "assembling")
	var same_rules := StrategicAI.FACTION[Campaign.TEAM_ALLY].doctrine != StrategicAI.FACTION[Campaign.TEAM_ENEMY].doctrine and StrategicAI.foe_of(Campaign.TEAM_ALLY) == Campaign.TEAM_ENEMY
	check("symmetry: foe lookup and doctrine table are mirrored", same_rules and StrategicAI.foe_of(Campaign.TEAM_ENEMY) == Campaign.TEAM_ALLY)

func _defence() -> void:
	var c := Campaign.new(42)
	var target: int = StrategicAI.pick_objective(c, Campaign.TEAM_ENEMY, c.capital)
	# an enemy fleet on its way to an allied node: the allies see a threat there
	var raiders: Dictionary = c._add_fleet(Campaign.TEAM_ENEMY, c.capital, ["vanguard", "vanguard", "falchion", "prism"])
	c._stage_fleet(raiders, target, "invasion")
	var th: float = StrategicAI.threat_to(c, target, Campaign.TEAM_ALLY)
	check("defence: an inbound enemy fleet registers as a threat on its goal", th > 0.0, "%.0f" % th)
	check("defence: an unrelated node reads no threat", StrategicAI.threat_to(c, c.home, Campaign.TEAM_ALLY) == 0.0 or c.home == target or c.nodes[c.home].links.has(target))
	var before: int = c.nodes[target].structs.size()
	c.turn = 3
	var garrison: Dictionary = c._add_fleet(Campaign.TEAM_ALLY, c.home, ["vanguard", "vanguard", "falchion", "falchion", "prism", "aegis"], true)
	StrategicAI.plan(c)
	var sent: Array = c.fleets.filter(func(f): return f.team == Campaign.TEAM_ALLY and f.get("doctrine", "") == "reinforcement")
	check("defence: the threatened node is fortified or reinforced", c.nodes[target].structs.size() > before or not sent.is_empty() or garrison.ships.size() < 6)

func _retreat() -> void:
	var c := Campaign.new(42)
	var mine: Dictionary = c._add_fleet(Campaign.TEAM_ENEMY, c.capital, ["wasp", "wasp"])
	var node: int = StrategicAI.pick_objective(c, Campaign.TEAM_ENEMY, c.capital)
	var start: int = c.path_first_step(c.capital, node) if c.has_method("path_first_step") else (c._path(c.capital, node)[0] if not c._path(c.capital, node).is_empty() else c.capital)
	mine.node = start
	mine.garrison = false
	mine.path = []
	var giant: Dictionary = c._add_fleet(Campaign.TEAM_ALLY, start, ["heimdall", "bastion", "paladin", "vanguard", "vanguard", "falchion"])
	StrategicAI.plan(c)
	check("retreat: a fleet outgunned worse than 2.5:1 falls back instead of fighting on", mine.get("doctrine", "") == "retreat" and mine.goal != start,
		"%s -> %d" % [mine.get("doctrine", ""), mine.goal])
	check("retreat: it falls back to a friendly node", mine.goal >= 0 and c.nodes[mine.goal].owner == Campaign.TEAM_ENEMY)

func _graph_travel_and_determinism() -> void:
	var seeds_ok := true
	var a := Campaign.new(77)
	var b := Campaign.new(77)
	var d := Campaign.new(78)
	var last_nodes := {}
	var adjacent := true
	var teleports := 0
	var forced := 0
	for turn in 40:
		if a.over != "" or b.over != "" or d.over != "":
			break
		var before := {}
		for f in a.fleets:
			before[f.id] = f.node
		a.end_turn()
		b.end_turn()
		d.end_turn()
		for f in a.fleets:
			if before.has(f.id) and before[f.id] != f.node and not a.nodes[before[f.id]].links.has(f.node):
				teleports += 1
		if _snapshot(a) != _snapshot(b):
			seeds_ok = false
	check("travel: across 40 strategic turns no fleet ever jumps between unlinked nodes", teleports == 0, str(teleports))
	check("determinism: the same seed replays the same strategic war", seeds_ok)
	check("determinism: a different seed produces a different war", _snapshot(a) != _snapshot(d))
	# the controller only issues orders: it never starts a tactical battle by itself
	var c := Campaign.new(79)
	for i in 10:
		c.end_turn()
	check("no forced battles: the planner never flips the campaign into live play", not c.live)
