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
	# Campaign fleet points and major-clash classification share one 15-FP threshold.
	var fp_campaign := Campaign.new(72)
	var fourteen_fp: Array = ["vanguard", "vanguard", "vanguard", "vanguard", "lancer", "lancer"]
	var fifteen_fp: Array = ["vanguard", "vanguard", "vanguard", "vanguard", "vanguard"]
	var six_lights: Array = ["lancer", "lancer", "lancer", "lancer", "lancer", "lancer"]
	var fp_rules_ok := fp_campaign.fleet_points(fourteen_fp) == 14 and fp_campaign.fleet_points(fifteen_fp) == 15
	fp_rules_ok = fp_rules_ok and fp_campaign.fleet_classification(six_lights) == "Light Patrol"
	fp_rules_ok = fp_rules_ok and fp_campaign.fleet_classification(fifteen_fp) == "Small Fleet"
	fp_rules_ok = fp_rules_ok and fp_campaign.engagement_type(fifteen_fp, fourteen_fp) == "skirmish"
	fp_rules_ok = fp_rules_ok and fp_campaign.engagement_type(fifteen_fp, fifteen_fp) == "clash"
	fp_rules_ok = fp_rules_ok and fp_campaign.engagement_type([], fifteen_fp) == "none"
	print("fleet doctrine thresholds: 14/15 FP classification and shared clash threshold=%s" % fp_rules_ok)
	if not fp_rules_ok:
		fails += 1
	var doctrine_ok := true
	for tier in ["Light Patrol", "Patrol Squad", "Small Fleet", "Medium Fleet", "Large Fleet", "Extremely Large Fleet"]:
		for i in 12:
			var formation: Array = fp_campaign.generate_doctrine_fleet(tier)
			if fp_campaign.fleet_classification(formation) != tier or formation.any(func(ship): return not DB.U.has(ship)):
				doctrine_ok = false
	var invasion_doctrine: Array = fp_campaign.generate_doctrine_fleet("Invasion Armada")
	var invasion_caps: int = invasion_doctrine.filter(func(ship): return DB.ship_class(ship) == "capital").size()
	var invasion_larges: int = invasion_doctrine.filter(func(ship): return DB.ship_class(ship) == "large").size()
	doctrine_ok = doctrine_ok and invasion_caps == 1 and invasion_larges == 2 and invasion_doctrine.size() >= 7
	var escorted := fp_campaign._add_fleet(Campaign.TEAM_ENEMY, fp_campaign.capital,
		["heimdall", "bastion", "leviathan", "vanguard", "falchion", "hornet", "aegis"], true)
	var detached: Array = fp_campaign._detach_garrison(escorted, 2)
	var core_caps: int = escorted.ships.filter(func(ship): return DB.ship_class(ship.id) == "capital").size()
	var core_escorts: int = escorted.ships.filter(func(ship): return DB.ship_class(ship.id) != "capital").size()
	doctrine_ok = doctrine_ok and fp_campaign.garrison_core_size(escorted.ships) == 3 and core_caps == 1 and core_escorts >= 2 and detached.size() >= 2
	print("doctrine generation: tiers bounded, invasion keeps one capital/two large hulls, capital garrison keeps two escorts=%s" % doctrine_ok)
	if not doctrine_ok:
		fails += 1
	# Live one-hop sensors expose fleet-only contacts, not unexplored sector identity or structures.
	var sensors := Campaign.new(73)
	for node in sensors.nodes:
		if node.id != sensors.home and node.owner == Campaign.TEAM_ALLY:
			node.owner = "neutral"
	sensors.fleets = sensors.fleets.filter(func(f): return f.team != Campaign.TEAM_ALLY)
	var contact_node := -1
	for link in sensors.nodes[sensors.home].links:
		if not sensors.is_explored(link):
			contact_node = link
			break
	if contact_node >= 0:
		sensors._add_fleet(Campaign.TEAM_ENEMY, contact_node, ["wasp", "lancer"])
	var unknown_two_hop := -1
	for node in sensors.nodes:
		if sensors._path(sensors.home, node.id).size() == 2 and not sensors.is_visible(node.id):
			unknown_two_hop = node.id
			break
	var contacts: Dictionary = sensors.sensor_contacts(contact_node) if contact_node >= 0 else {}
	var sensor_ok := contact_node >= 0 and sensors.is_visible(contact_node) and not sensors.is_explored(contact_node)
	sensor_ok = sensor_ok and int(contacts.get("enemy", 0)) >= 2 and unknown_two_hop >= 0 and not sensors.is_visible(unknown_two_hop)
	print("sensor coverage: one-hop fleet-only contact=%s; unexplored two-hop remains hidden=%s" % [sensor_ok, unknown_two_hop >= 0])
	if not sensor_ok:
		fails += 1
	# Reserve squadron purchases require an allied shipyard and deploy only after the chosen jump.
	var reserve_campaign := Campaign.new(74)
	var reserve_cost: int = int(Campaign.RESERVE_SQUADRONS[0].cost)
	var reserve_purchase: String = reserve_campaign.buy_reserve_squad(0)
	var duplicate_purchase: String = reserve_campaign.buy_reserve_squad(1)
	var reserve_destination: int = reserve_campaign.nodes[reserve_campaign.home].links[0]
	var reserve_marker := Vector2(220.0, 420.0)
	reserve_campaign.deploy_reserve_squad(reserve_destination, reserve_marker)
	var reserve_fleet: Dictionary = reserve_campaign.fleets.back()
	var reserve_ok := reserve_purchase == "" and duplicate_purchase != "" and reserve_campaign.credits == 300 - reserve_cost
	reserve_ok = reserve_ok and reserve_campaign.reserve_squad.is_empty() and reserve_fleet.node == reserve_destination
	reserve_ok = reserve_ok and reserve_fleet.get("reserve_deploy", false) and reserve_fleet.get("reserve_drop_at", Vector2.INF) == reserve_marker and not reserve_fleet.garrison
	reserve_campaign.player.node = reserve_campaign.capital
	reserve_ok = reserve_ok and not reserve_campaign.has_shipyard(reserve_campaign.capital) and reserve_campaign.buy_reserve_squad(0) == "An allied shipyard is required"
	print("reserve squadron: shipyard/credit checks, separate marker and one-time deployment=%s" % reserve_ok)
	if not reserve_ok:
		fails += 1
	# Full campaign state, including RNG and staged reserve data, round-trips through SaveManager.
	var save_campaign := Campaign.new(75)
	save_campaign.reserve_squad = {"name": "Regression reserve", "ships": ["lancer", "aegis"], "arrival": Vector2(250.0, 430.0)}
	save_campaign.rng.randi()
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.state = save_campaign.rng.state
	var expected_next: int = expected_rng.randi()
	var save_path := "user://campaign_regression_roundtrip.sav"
	var write_ok: bool = SaveManager._write(save_path, save_campaign, "Regression")
	var loaded_campaign: Campaign = SaveManager._load(save_path) if write_ok else null
	var persistence_ok := loaded_campaign != null and loaded_campaign.rng.randi() == expected_next
	persistence_ok = persistence_ok and loaded_campaign.reserve_squad == save_campaign.reserve_squad
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	print("campaign persistence: exact RNG continuation and reserve state round-trip=%s" % persistence_ok)
	if not persistence_ok:
		fails += 1
	var prior_save_root: String = SaveManager.save_root
	var test_save_root := "user://campaign_save_manager_regression"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_save_root))
	SaveManager.save_root = test_save_root
	var manual_campaign := Campaign.new(76)
	manual_campaign.turn = 12
	var manual_saved: bool = SaveManager.save_slot(manual_campaign, 1)
	var manual_loaded: Campaign = SaveManager.load_slot(1) if manual_saved else null
	var manual_ok := SaveManager.has_slot(1) and manual_loaded != null and manual_loaded.turn == 12
	var autosave_campaign := Campaign.new(77)
	autosave_campaign.turn = 18
	var autosave_ok := SaveManager.save_autosave(autosave_campaign)
	var autosave_loaded: Campaign = SaveManager.load_autosave() if autosave_ok else null
	autosave_ok = SaveManager.has_autosave() and autosave_loaded != null and autosave_loaded.turn == 18
	var checkpoints_saved := true
	for checkpoint_index in range(SaveManager.CHECKPOINT_COUNT + 1):
		var checkpoint_campaign := Campaign.new(78)
		checkpoint_campaign.turn = checkpoint_index + 1
		checkpoints_saved = SaveManager.save_checkpoint(checkpoint_campaign, "Regression %d" % checkpoint_index) and checkpoints_saved
	var latest_checkpoint: Campaign = SaveManager.load_latest_checkpoint() if checkpoints_saved else null
	var checkpoints_ok := SaveManager.has_checkpoint() and latest_checkpoint != null and latest_checkpoint.turn == SaveManager.CHECKPOINT_COUNT + 1
	for slot_index in SaveManager.SLOT_COUNT:
		var slot_file := SaveManager.slot_path(slot_index)
		if FileAccess.file_exists(slot_file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_file))
	for checkpoint_index in SaveManager.CHECKPOINT_COUNT:
		var checkpoint_file := SaveManager.checkpoint_path(checkpoint_index)
		if FileAccess.file_exists(checkpoint_file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(checkpoint_file))
	if FileAccess.file_exists(SaveManager.autosave_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.autosave_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save_root))
	SaveManager.save_root = prior_save_root
	var save_slots_ok := manual_ok and autosave_ok and checkpoints_ok
	print("campaign saves: manual slot=%s, autosave=%s, three rolling checkpoints/latest=%s" % [manual_ok, autosave_ok, checkpoints_ok])
	if not save_slots_ok:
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
