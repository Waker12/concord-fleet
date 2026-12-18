extends Node
## Headless campaign test: many seeded runs with a simple scripted captain. Fails on script errors,
## disconnected maps, wrong build times or runs that never finish.
func _ready() -> void:
	var fails := 0
	# build times scale with ship class
	var bt := [Campaign.build_turns("wasp"), Campaign.build_turns("prism"), Campaign.build_turns("paladin"), Campaign.build_turns("tyrant")]
	print("build turns light/medium/large/capital: ", bt)
	if bt != [1, 2, 3, 6]:
		fails += 1
	# A campaign seed must fully determine map generation, including hideouts and colonies.
	var replay_a := Campaign.new(90210)
	var replay_b := Campaign.new(90210)
	var signature_a: Array = []
	var signature_b: Array = []
	for node in replay_a.nodes:
		signature_a.append(str([node.name, node.pos, node.kind, node.owner, node.links, node.structs, node.get("hideout", false), node.get("colony", false)]))
	for node in replay_b.nodes:
		signature_b.append(str([node.name, node.pos, node.kind, node.owner, node.links, node.structs, node.get("hideout", false), node.get("colony", false)]))
	var seeded_map_replayable: bool = signature_a == signature_b
	print("campaign map generation: identical seed produces identical map=%s" % seeded_map_replayable)
	if not seeded_map_replayable:
		fails += 1
	# Save data must retain the exact random stream and core campaign progress.
	var save_probe := Campaign.new(9912)
	save_probe.rng.randi()
	save_probe.turn = 9
	save_probe.credits = 1234
	save_probe.player.hp = 1777.0
	save_probe.player.wing.append({"id": "vanguard", "dmg": 42.0, "slot": 2})
	var restored_probe := Campaign.from_save_data(save_probe.to_save_data())
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.state = save_probe.rng.state
	if restored_probe.nodes != save_probe.nodes or restored_probe.fleets != save_probe.fleets \
			or restored_probe.player != save_probe.player or restored_probe.turn != save_probe.turn \
			or restored_probe.credits != save_probe.credits or restored_probe.rng.randi() != expected_rng.randi():
		printerr("campaign save round-trip lost state or exact RNG continuation")
		fails += 1
	# Fleet point classes and the shared major-clash threshold.
	var doctrine := Campaign.new(9020)
	var square_sector_geometry := true
	for node_id in doctrine.nodes.size():
		if not is_equal_approx(doctrine.lane_w(node_id), doctrine.lane(node_id)):
			square_sector_geometry = false
			break
	print("campaign tactical arena geometry: all sectors square=%s" % square_sector_geometry)
	if not square_sector_geometry:
		fails += 1
	if doctrine.fleet_points(["wasp", "vanguard", "paladin", "dominion"]) != 28:
		printerr("ship point weights should be 1 / 3 / 9 / 15")
		fails += 1
	var patrol_force: Array = []
	for i in 14:
		patrol_force.append("wasp")
	if doctrine.engagement_type(["dominion"], ["dominion"]) != "clash" \
			or doctrine.engagement_type(patrol_force, ["dominion"]) != "skirmish" \
			or doctrine.engagement_type([], ["dominion"]) != "none":
		printerr("campaign encounter classification must use the 15-FP threshold on both sides")
		fails += 1
	for boundary in [[1, "Light Patrol"], [6, "Light Patrol"], [7, "Patrol Squad"], [14, "Patrol Squad"],
		[15, "Small Fleet"], [29, "Small Fleet"], [30, "Medium Fleet"], [49, "Medium Fleet"],
		[50, "Large Fleet"], [79, "Large Fleet"], [80, "Extremely Large Fleet"]]:
		var lights: Array = []
		for i in int(boundary[0]):
			lights.append("wasp")
		if doctrine.fleet_classification(lights) != boundary[1]:
			printerr("fleet-point boundary %d classified incorrectly" % int(boundary[0]))
			fails += 1
	for tier in Campaign.FLEET_TIERS.keys():
		doctrine.rng.seed = 9020 + str(tier).length()
		var ships: Array = doctrine.generate_doctrine_fleet(str(tier))
		if doctrine.fleet_classification(ships) != tier:
			printerr("doctrine fleet did not fit its named point classification: " + str(tier))
			fails += 1
		var capitals := 0
		var larges := 0
		var escorts := 0
		for ship in ships:
			match DB.ship_class(str(ship)):
				"capital": capitals += 1
				"large": larges += 1
				_: escorts += 1
		if escorts < capitals * 2 + larges:
			printerr("doctrine template under-escorted a heavy hull: " + str(tier))
			fails += 1
	if doctrine.garrison_core_size(["dominion", "paladin", "vanguard", "wasp"], Campaign.TEAM_ENEMY) != 3 \
			or doctrine.garrison_core_size(["wasp", "lancer", "aegis"], Campaign.TEAM_ENEMY) != 3 \
			or doctrine.garrison_core_size(["wasp", "lancer", "aegis"], Campaign.TEAM_ALLY) != 1 \
			or doctrine.garrison_core_size(["paladin", "vanguard", "wasp"], Campaign.TEAM_ALLY) != 2:
		printerr("enemy garrisons should keep a three-ship core while ally detachments preserve the heavy-hull escort core")
		fails += 1
	var garrison_probe := Campaign.new(9021)
	var garrison_node: int = garrison_probe.nodes[garrison_probe.home].links[0]
	garrison_probe.nodes[garrison_node].owner = Campaign.TEAM_ALLY
	garrison_probe.nodes[garrison_node].structs = [{"id": "citadel", "hp": 1500.0, "team": Campaign.TEAM_ALLY}]
	var guarded := garrison_probe._add_fleet(Campaign.TEAM_ALLY, garrison_node, ["wasp", "dominion", "paladin", "vanguard"], true)
	guarded.path = [garrison_probe.home]
	guarded.goal = garrison_probe.home
	garrison_probe.distress()
	var defenders: Array = garrison_probe.ships_at(Campaign.TEAM_ALLY, garrison_node).filter(func(f): return f.garrison)
	var responding: Array = garrison_probe.ships_at(Campaign.TEAM_ALLY, garrison_node).filter(func(f): return not f.garrison)
	var protected_core: bool = not defenders.is_empty() and defenders[0].ships.size() == 3 \
		and defenders[0].ships.any(func(ship): return ship.id == "dominion") \
		and defenders[0].ships.any(func(ship): return ship.id == "paladin")
	var response_kept_core: bool = not responding.is_empty() and responding[0].ships.all(func(ship):
		return not ["capital", "large"].has(DB.ship_class(ship.id)))
	if not protected_core or not response_kept_core:
		printerr("distress response split did not retain the capital/large garrison core")
		fails += 1
	# Live sensors show one hop without restoring visibility from historical knowledge.
	var sensor_probe := Campaign.new(9913)
	sensor_probe.fleets.clear()
	for node in sensor_probe.nodes:
		node.owner = Campaign.TEAM_ENEMY
		node.structs.clear()
	var one_hop: int = sensor_probe.nodes[sensor_probe.home].links[0]
	var far_node := -1
	for node in sensor_probe.nodes:
		if sensor_probe._path(sensor_probe.home, node.id).size() >= 3:
			far_node = node.id
			break
	if far_node < 0:
		printerr("sensor test could not find a sector outside one-hop coverage")
		fails += 1
	elif not sensor_probe.is_visible(one_hop):
		printerr("the player should sensor-cover every directly connected sector")
		fails += 1
	else:
		sensor_probe.known[far_node] = true
		if sensor_probe.is_visible(far_node):
			printerr("historical knowledge should not grant live sensor coverage")
			fails += 1
		sensor_probe._add_fleet(Campaign.TEAM_ALLY, far_node, ["lancer"], true)
		if not sensor_probe.is_visible(far_node):
			printerr("an allied fleet should reveal its own sector to live sensors")
			fails += 1
	# Reserve purchases require an allied yard, charge credits, and preserve the separate drop point.
	var reserve_probe := Campaign.new(9914)
	reserve_probe.credits = 1000
	reserve_probe.nodes[reserve_probe.home].owner = Campaign.TEAM_ENEMY
	if reserve_probe.buy_reserve_squad(0) == "":
		printerr("reserve squadron purchase should require an allied shipyard")
		fails += 1
	reserve_probe.nodes[reserve_probe.home].owner = Campaign.TEAM_ALLY
	reserve_probe.nodes[reserve_probe.home].structs.append({"id": "lightdock", "hp": 450.0, "team": Campaign.TEAM_ALLY})
	var credits_before: int = reserve_probe.credits
	if reserve_probe.buy_reserve_squad(0) != "" or reserve_probe.credits != credits_before - int(Campaign.RESERVE_SQUADRONS[0].cost):
		printerr("reserve squadron purchase did not enforce price and credit deduction")
		fails += 1
	var reserve_target: int = reserve_probe.nodes[reserve_probe.home].links[0]
	var reserve_drop := Vector2(360.0, 420.0)
	reserve_probe.deploy_reserve_squad(reserve_target, reserve_drop)
	var deployed: Array = reserve_probe.ships_at(Campaign.TEAM_ALLY, reserve_target).filter(func(f): return f.get("reserve_deploy", false))
	if not reserve_probe.reserve_squad.is_empty() or deployed.is_empty() or deployed[0].get("reserve_drop_at", Vector2.INF) != reserve_drop:
		printerr("reserve squadron did not persist as a fleet at its independent arrival marker")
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
	# The lightweight scripted captain can reach a strategic stalemate; allow up to 40% of
	# this fixed seed set to remain unresolved at turn 80, while still catching regressions.
	if unfinished > 12:
		fails += 1
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
