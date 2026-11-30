extends Node
## Live campaign test: node battles are real Sims; warp and wait move state between campaign and battle.
func _ready() -> void:
	var fails := 0
	for seed_i in [3, 7, 11]:
		var c := Campaign.new(seed_i)
		var sim: Sim = CampaignBridge.make_sim(c, "normal")
		var home_structs: int = c.nodes[c.home].structs.size()
		var blue_st := sim.stations.filter(func(s): return s.team == "blue").size()
		if blue_st != home_structs or not sim.flag.blue.alive or sim.flag.red.alive or sim.captain == null:
			printerr("seed %d: home node built wrong (structs %d vs %d)" % [seed_i, blue_st, home_structs])
			fails += 1
		# recruit a wingman at home and wait for it
		sim.credits += 500
		c.credits = int(sim.credits)
		var b: Array = c.dock_builds(c.nodes[c.home])
		var msg: String = c.recruit(b[0])
		sim.credits = c.credits
		for i in 30 * 10:
			sim.update(1.0 / 30.0)
		CampaignBridge.write_back(c, sim)
		c.wait()
		CampaignBridge.sync(c, sim)
		var wing := sim.units.filter(func(u): return u.wing and u.alive).size()
		# warp along the path toward the capital for a few turns, fighting each node live for 40 s
		var visited: Array = []
		for hop in 4:
			var path: Array = c._path(c.player.node, c.capital)
			if path.is_empty() or c.over != "":
				break
			CampaignBridge.write_back(c, sim)
			c.jump(path[0])
			if c.over != "":
				break
			sim = CampaignBridge.make_sim(c, "normal")
			var n: Dictionary = c.nodes[c.player.node]
			var red_here := sim.units.filter(func(u): return u.team == "red").size()
			for i in 30 * 40:
				sim.update(1.0 / 30.0)
				if sim.over != "":
					break
			visited.append("%s(%s, red ships %d)" % [n.name, n.owner, red_here])
			if sim.over != "":
				break
		CampaignBridge.write_back(c, sim)
		print("seed %d: recruit '%s' -> wing %d after wait; visited %s; turn %d, hull %.0f, wing %d, over '%s'" % [seed_i, msg, wing, visited, c.turn, c.player.hp, c.player.wing.size(), c.over])
		if msg != "" or wing < 1:
			fails += 1
	# fog of war: at the start you know home, its neighbours and allied ground, not the far side
	var fc := Campaign.new(5)
	var hidden: int = fc.nodes.filter(func(n): return not fc.is_known(n.id)).size()
	var capital_hidden: bool = not fc.is_known(fc.capital)
	print("fog check: %d of %d sectors hidden at start, capital hidden=%s" % [hidden, fc.nodes.size(), capital_hidden])
	if hidden < 3 or not capital_hidden:
		fails += 1
	# loot: a destroyed enemy drops salvage; the captain collects it by flying over
	var lc := Campaign.new(5)
	var ls: Sim = CampaignBridge.make_sim(lc, "normal")
	var foe: Ent.Unit = ls.spawn("red", "vanguard", ls.captain.pos + Vector2(0, -60), PI)[0]
	var s0: float = ls.credits
	foe.sh = 0.0
	ls.damage(foe, 1e9, "kinetic", foe.pos, "m", ls.captain)
	var dropped: int = ls.loot.size()
	for i in 30 * 4:
		ls.order_move(foe.pos)
		ls.update(1.0 / 30.0)
	print("loot check: %d crate(s) dropped, %d left, scrap +%.0f, tech %d" % [dropped, ls.loot.size(), ls.credits - s0, ls.tech])
	if dropped < 1 or ls.credits <= s0:
		fails += 1
	# arrival: you warp in at the point you chose, captain first, then each wingman
	var ac := Campaign.new(9)
	ac.player.wing = [{"id": "lancer", "dmg": 0.0}, {"id": "aegis", "dmg": 0.0}]
	var at := Vector2(300, 700)
	var as_: Sim = CampaignBridge.make_sim(ac, "normal", at)
	var none_yet: bool = as_.captain == null
	for i in 30 * 4:
		as_.update(1.0 / 30.0)
	var wing_in: int = as_.units.filter(func(u): return u.wing and u.alive).size()
	var near: float = as_.captain.pos.distance_to(at) if as_.captain != null else 9999.0
	print("arrival check: captain absent before drop-out=%s, %.0f px from the chosen point after 4 s, wingmen in %d/2" % [none_yet, near, wing_in])
	if not none_yet or near > 120.0 or wing_in != 2:
		fails += 1
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
