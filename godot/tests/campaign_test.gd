extends Node
## Headless campaign test: many seeded runs with a simple scripted captain. Fails on script errors,
## disconnected maps, wrong build times or runs that never finish.
func _ready() -> void:
	var fails := 0
	# Save/load must preserve the generated map, strategic state and exact RNG stream.
	var save_probe := Campaign.new(9912)
	save_probe.rng.randi()
	save_probe.turn = 9
	save_probe.credits = 1234
	save_probe.player.hp = 1777.0
	save_probe.player.wing.append({"id": "vanguard", "dmg": 42.0, "slot": 2})
	var restored_probe := Campaign.from_save_data(save_probe.to_save_data())
	if restored_probe.nodes != save_probe.nodes or restored_probe.fleets != save_probe.fleets or restored_probe.player != save_probe.player:
		printerr("campaign save round-trip lost map, fleet or player state")
		fails += 1
	if restored_probe.turn != save_probe.turn or restored_probe.credits != save_probe.credits or restored_probe.eng != save_probe.eng:
		printerr("campaign save round-trip lost progression or refit state")
		fails += 1
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.state = save_probe.rng.state
	if restored_probe.rng.randi() != expected_rng.randi():
		printerr("campaign save round-trip did not preserve RNG continuation")
		fails += 1
	if not SaveManager.save_campaign(save_probe, "campaign_test_slot", "Automated test"):
		printerr("save manager could not write a test save")
		fails += 1
	else:
		var disk_probe: Campaign = SaveManager.load_campaign("campaign_test_slot")
		if disk_probe == null or disk_probe.nodes != save_probe.nodes or disk_probe.player != save_probe.player:
			printerr("disk save/load round-trip failed")
			fails += 1
		SaveManager.delete_slot("campaign_test_slot")
	# Live sensor coverage is one node around the player and allied-held bases/fleets,
	# regardless of historical discovery or distant enemy muster routes.
	var visibility_probe := Campaign.new(9913)
	visibility_probe.fleets.clear()
	for node in visibility_probe.nodes:
		node.owner = "neutral"
		node.structs.clear()
	var player_node: int = visibility_probe.player.node
	var one_hop := -1
	var far_node := -1
	for node in visibility_probe.nodes:
		var distance: int = visibility_probe._path(player_node, node.id).size()
		if distance == 1 and one_hop < 0:
			one_hop = node.id
		if distance >= 3 and far_node < 0:
			far_node = node.id
	if one_hop < 0 or far_node < 0:
		printerr("visibility test could not find one-hop and distant nodes")
		fails += 1
	else:
		if not visibility_probe.is_visible(player_node) or not visibility_probe.is_visible(one_hop):
			printerr("the player should reveal their node and exactly one connected hop")
			fails += 1
		visibility_probe.known[far_node] = true
		if visibility_probe.is_visible(far_node):
			printerr("historically visited nodes must not stay visible outside current sensor range")
			fails += 1
		visibility_probe._add_fleet(Campaign.TEAM_ALLY, far_node, ["lancer"], true)
		if not visibility_probe.is_visible(far_node):
			printerr("an allied fleet must reveal its own node")
			fails += 1
		for neighbour in visibility_probe.nodes[far_node].links:
			if not visibility_probe.is_visible(neighbour):
				printerr("an allied fleet must reveal every directly connected node")
				fails += 1
			for second_hop in visibility_probe.nodes[neighbour].links:
				if second_hop != far_node and not visibility_probe.nodes[far_node].links.has(second_hop) and second_hop != player_node and not visibility_probe.nodes[player_node].links.has(second_hop):
					if visibility_probe.is_visible(second_hop):
						printerr("sensor coverage must not chain beyond one hop from an allied fleet")
						fails += 1
						break
	# Reserve purchase, save persistence and conversion into a destination fleet.
	var reserve_probe := Campaign.new(9914)
	reserve_probe.credits = 1000
	reserve_probe.nodes[reserve_probe.home].owner = "neutral"
	reserve_probe.nodes[reserve_probe.home].structs.clear()
	if reserve_probe.buy_reserve_squad(0) == "":
		printerr("reserve squadrons must not be purchasable without an allied shipyard")
		fails += 1
	reserve_probe.nodes[reserve_probe.home].owner = Campaign.TEAM_ALLY
	reserve_probe.nodes[reserve_probe.home].structs.append({"id": "lightdock", "hp": float(Campaign.S_HP.lightdock), "team": Campaign.TEAM_ALLY})
	var starting_credits: int = reserve_probe.credits
	if reserve_probe.buy_reserve_squad(0) != "" or reserve_probe.reserve_squad.is_empty():
		printerr("allied shipyard should sell a staged reserve squadron")
		fails += 1
	else:
		if reserve_probe.credits != starting_credits - int(Campaign.RESERVE_SQUADRONS[0].cost):
			printerr("reserve purchase should deduct its listed credit cost")
			fails += 1
		if reserve_probe.buy_reserve_squad(1) == "":
			printerr("only one reserve squadron should be staged at a time")
			fails += 1
		var reserve_saved := Campaign.from_save_data(reserve_probe.to_save_data())
		if reserve_saved.reserve_squad != reserve_probe.reserve_squad:
			printerr("campaign save/load lost the staged reserve squadron")
			fails += 1
		var target_node: int = reserve_probe.nodes[reserve_probe.home].links[0]
		var drop_point := Vector2(360.0, 420.0)
		reserve_probe.deploy_reserve_squad(target_node, drop_point)
		var deployed := reserve_probe.ships_at(Campaign.TEAM_ALLY, target_node).filter(func(f): return f.get("reserve_deploy", false))
		if not reserve_probe.reserve_squad.is_empty() or deployed.is_empty() or deployed[0].get("reserve_drop_at", Vector2.INF) != drop_point:
			printerr("staged reserve squadron did not become a fleet at its selected drop point")
			fails += 1
	# Weapon refits must carry multishot into the live captain definition.
	var refit_probe := Engineering.fresh()
	refit_probe.w[0] = "kinetic"
	Engineering.upgrade_weapon(refit_probe, "kinetic", "ms")
	var refit_stats: Dictionary = DB.U.falchion.duplicate(true)
	var refit_hull: Dictionary = DB.ships.falchion.duplicate(true)
	Engineering.apply(refit_stats, refit_hull, refit_probe)
	var multishot_weapons: Array = refit_stats.w.filter(func(w): return w.get("mod", "") == "kinetic")
	if multishot_weapons.is_empty() or int(multishot_weapons[0].get("ms", 0)) != 1:
		printerr("multishot upgrade was not applied to the fitted weapon")
		fails += 1
	# build times scale with ship class
	var bt := [Campaign.build_turns("wasp"), Campaign.build_turns("prism"), Campaign.build_turns("paladin"), Campaign.build_turns("tyrant")]
	print("build turns light/medium/large/capital: ", bt)
	if bt != [1, 2, 3, 6]:
		fails += 1
	# Strategic-war rules: wingmen hold formation by default; an enemy armada is
	# visible while mustering, then advances exactly one connected node per turn.
	var strategy := Campaign.new(9001)
	if strategy.wing_free:
		printerr("wingmen should default to holding formation")
		fails += 1
	# Doctrine templates must land inside their named point bands and never detach
	# a capital or large hull from its minimum escort complement.
	var doctrine := Campaign.new(9020)
	if doctrine.fleet_points(["wasp", "vanguard", "paladin", "dominion"]) != 28:
		printerr("ship point weights should be 1 / 3 / 9 / 15")
		fails += 1
	var patrol_force: Array = []
	var small_fleet: Array = []
	for i in 14: patrol_force.append("wasp")
	small_fleet.append("minotaur")
	if doctrine.engagement_type(patrol_force, small_fleet) != "skirmish":
		printerr("a patrol below 15 FP must remain a skirmish, not a major clash")
		fails += 1
	if doctrine.engagement_type(small_fleet, small_fleet) != "clash":
		printerr("two opposing forces at 15 FP must trigger a major clash")
		fails += 1
	if doctrine.engagement_type(small_fleet, patrol_force) != "skirmish":
		printerr("a major clash requires both sides to reach 15 FP")
		fails += 1
	if doctrine.engagement_type([], small_fleet) != "none":
		printerr("one-sided forces must not be classified as a clash")
		fails += 1
	for boundary in [[1, "Light Patrol"], [6, "Light Patrol"], [7, "Patrol Squad"], [14, "Patrol Squad"],
		[15, "Small Fleet"], [29, "Small Fleet"], [30, "Medium Fleet"], [49, "Medium Fleet"],
		[50, "Large Fleet"], [79, "Large Fleet"], [80, "Extremely Large Fleet"]]:
		var sample_lights: Array = []
		for i in int(boundary[0]): sample_lights.append("wasp")
		if doctrine.fleet_classification(sample_lights) != boundary[1]:
			printerr("fleet point boundary %d should classify as %s" % [boundary[0], boundary[1]])
			fails += 1
	for tier in Campaign.FLEET_TIERS.keys():
		for sample in 12:
			doctrine.rng.seed = 9020 + sample * 97 + str(tier).length()
			var ships: Array = doctrine.generate_doctrine_fleet(str(tier))
			var points: int = doctrine.fleet_points(ships)
			if doctrine.fleet_classification(ships) != tier:
				printerr("doctrine tier mismatch: %s generated %d FP (%s)" % [tier, points, doctrine.fleet_classification(ships)])
				fails += 1
			var capitals := 0
			var larges := 0
			var escorts := 0
			for sid in ships:
				match DB.ship_class(str(sid)):
					"capital": capitals += 1
					"large": larges += 1
					_: escorts += 1
			if escorts < capitals * 2 + larges:
				printerr("doctrine left a heavy hull under-escorted: %s (%d capitals, %d large, %d escorts)" % [tier, capitals, larges, escorts])
				fails += 1
	if doctrine.garrison_core_size(["dominion", "paladin", "vanguard", "wasp", "wasp"]) != 3:
		printerr("capital garrison split must retain the capital and two escorts")
		fails += 1
	if doctrine.garrison_core_size(["paladin", "vanguard", "wasp"]) != 2:
		printerr("large-ship garrison split must retain the large hull and one escort")
		fails += 1
	strategy.turn = Campaign.ARMADA_EVERY
	strategy._ai_orders()
	var muster: Dictionary = {}
	for fleet in strategy.fleets:
		if fleet.team == Campaign.TEAM_ENEMY and fleet.has("muster_until"):
			muster = fleet
			break
	if muster.is_empty():
		printerr("enemy armada did not enter a visible mustering state")
		fails += 1
	else:
		var muster_node: int = muster.node
		if not strategy.is_known(muster_node) or muster.path.is_empty():
			printerr("mustering armada should reveal its plotted route before departure")
		else:
			var previous: int = muster_node
			for route_node in muster.path:
				if not strategy.nodes[previous].links.has(route_node) or not strategy.is_known(route_node):
					printerr("mustering route should reveal only connected, known nodes")
					fails += 1
				previous = route_node
		strategy._move_fleets()
		if muster.node != muster_node:
			printerr("mustering armada moved before its departure turn")
			fails += 1
		strategy.turn += 1
		strategy._move_fleets()
		if muster.has("muster_until"):
			printerr("departing armada should leave muster state")
			fails += 1
		if muster.node == muster_node or not strategy.nodes[muster_node].links.has(muster.node):
			printerr("armada did not advance exactly one connected node: start=%d now=%d goal=%d path=%s turn=%d muster_until=%s" % [muster_node, muster.node, muster.goal, str(muster.path), strategy.turn, str(muster.get("muster_until", "cleared"))])
			fails += 1
	var wins := 0
	var losses := 0
	var unfinished := 0
	var turns: Array = []
	for seed_i in range(1, 31):
		var c := Campaign.new(seed_i)
		if c._path(c.home, c.capital).is_empty():
			printerr("seed %d: home and capital not connected" % seed_i)
			fails += 1
			continue
		while c.over == "" and c.turn < 80:
			var n: Dictionary = c.nodes[c.player.node]
			# a player keeps the expansion going: take the Concordia mission whenever the home station posts it
			if c.expand_ready and c.missions.size() < Missions.MAX_ACTIVE:
				var board: Array = Missions.offers_at(c, c.home)
				for i in board.size():
					if board[i].kind == "deploy":
						Missions.accept(c, c.home, i)
						break
			# scripted captain: recruit when possible, repair when hurt, otherwise follow the nearest allied push
			if n.owner == "ally":
				var b: Array = c.dock_builds(n)
				if not b.is_empty() and c.credits > 400:
					c.recruit(b[0])
			if c.player.hp < Campaign.CAPTAIN_HP * 0.55:
				if n.owner == "ally" and n.siege == 0:
					c.wait()
				else:
					var back: Array = c._path(c.player.node, c._nearest(c.player.node, "ally"))
					if back.is_empty():
						c.wait()
					else:
						c.jump(back[0])
				continue
			var ally_fleets: Array = c.fleets.filter(func(f): return f.team == "ally" and not f.garrison and f.goal >= 0)
			var target: int = ally_fleets[0].goal if not ally_fleets.is_empty() else c.capital
			var path: Array = c._path(c.player.node, target)
			if c.player.wing.size() < 2 or path.is_empty():
				c.wait()
			else:
				c.jump(path[0])
		turns.append(c.turn)
		if c.over == "win": wins += 1
		elif c.over == "lose":
			losses += 1
			if seed_i <= 6:
				print("seed %d lost by %s at turn %d; last log: %s" % [seed_i, c.lost_by, c.turn, c.log_lines.slice(-4)])
		else:
			unfinished += 1
			if unfinished <= 4:
				var own := {"ally": 0, "enemy": 0, "neutral": 0}
				for nn in c.nodes: own[nn.owner] += 1
				var ap := 0.0
				var ep := 0.0
				for f in c.fleets:
					if f.team == "ally": ap += c.fleet_power(f)
					else: ep += c.fleet_power(f)
				print("seed %d @80: nodes %s, capital structs %d, fleet power ally %.0f enemy %.0f, fleets %d, wing %d, hp %.0f" % [seed_i, own, c.nodes[c.capital].structs.size(), ap, ep, c.fleets.size(), c.player.wing.size(), c.player.hp])
	print("30 runs: wins=%d losses=%d unfinished(80 turns)=%d  avg turns=%.1f" % [wins, losses, unfinished, turns.reduce(func(a, b): return a + b, 0) / float(maxi(1, turns.size()))])
	if unfinished > 10:
		fails += 1
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
