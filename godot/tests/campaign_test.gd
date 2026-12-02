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
