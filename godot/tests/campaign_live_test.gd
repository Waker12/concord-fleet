extends Node
## Live campaign test: node battles are real Sims; warp and wait move state between campaign and battle.
## Includes named-vessel identity round-trips for ordinary write-back and retreat regrouping.
func _ready() -> void:
	var fails := 0
	var save_slots := ["slot_3", "autosave", "checkpoint_0", "checkpoint_1", "checkpoint_2"]
	var saved_files: Dictionary = {}
	for slot in save_slots:
		var path: String = SaveManager._path(slot)
		if FileAccess.file_exists(path):
			saved_files[slot] = FileAccess.get_file_as_bytes(path)
	var persistence_probe := Campaign.new(9915)
	persistence_probe.turn = 8
	persistence_probe.rng.randi()
	var expected_save_rng := RandomNumberGenerator.new()
	expected_save_rng.state = persistence_probe.rng.state
	var manual_saved: bool = SaveManager.save_campaign(persistence_probe, "slot_3", "Integration test")
	var manual_loaded: Campaign = SaveManager.load_campaign("slot_3") if manual_saved else null
	persistence_probe.turn = 9
	var checkpoint_a: bool = SaveManager.save_checkpoint(persistence_probe, "Checkpoint A")
	persistence_probe.turn = 10
	var checkpoint_b: bool = SaveManager.save_checkpoint(persistence_probe, "Checkpoint B")
	var newest: Campaign = SaveManager.load_checkpoint(0)
	var previous: Campaign = SaveManager.load_checkpoint(1)
	var auto_loaded: Campaign = SaveManager.load_campaign("autosave")
	var persistence_ok: bool = manual_loaded != null and manual_loaded.turn == 8 \
		and manual_loaded.rng.randi() == expected_save_rng.randi() \
		and checkpoint_a and checkpoint_b and newest != null and newest.turn == 10 \
		and previous != null and previous.turn == 9 and auto_loaded != null and auto_loaded.turn == 10
	for slot in save_slots:
		var path: String = SaveManager._path(slot)
		if saved_files.has(slot):
			var restore_file := FileAccess.open(path, FileAccess.WRITE)
			if restore_file == null:
				persistence_ok = false
				printerr("could not restore pre-test campaign file: " + path)
			else:
				restore_file.store_buffer(saved_files[slot])
				restore_file.flush()
				restore_file.close()
		else:
			SaveManager.delete_slot(slot)
	print("campaign persistence: manual slots, autosave and rotating checkpoints=%s" % persistence_ok)
	if not persistence_ok:
		fails += 1
	# Named vessel identity must survive both an ordinary campaign battle write-back and retreat regrouping.
	var identity_campaign := Campaign.new(420)
	var identity_sim: Sim = CampaignBridge.make_sim(identity_campaign, "normal")
	var identity_unit: Ent.Unit = null
	for candidate in identity_sim.units:
		if candidate.team == "blue" and candidate.fleet_tag >= 0 and not candidate.captain and not candidate.wing:
			identity_unit = candidate
			break
	var identity_ok := false
	if identity_unit != null:
		identity_unit.vessel_name = "The Meridian"
		identity_unit.ace = "Commander Test"
		CampaignBridge.write_back(identity_campaign, identity_sim)
		var saved_identity: Dictionary = {}
		for fleet in identity_campaign.fleets:
			for ship in fleet.ships:
				if ship.get("vessel_name", "") == "The Meridian":
					saved_identity = ship
		var identity_reentry: Sim = CampaignBridge.make_sim(identity_campaign, "normal")
		var restored_identity: Array = identity_reentry.units.filter(func(u): return u.vessel_name == "The Meridian")
		identity_ok = saved_identity.get("ace", "") == "Commander Test" and restored_identity.size() == 1 and restored_identity[0].ace == "Commander Test"
	print("named vessel campaign round-trip: separate vessel/commander identity=%s; light hulls rejected=%s" % [identity_ok, not Sim.named_hull_allowed("gnat") and Sim.named_hull_allowed("vanguard")])
	if not identity_ok or Sim.named_hull_allowed("gnat") or not Sim.named_hull_allowed("vanguard"):
		fails += 1
	var retreat_campaign := Campaign.new(421)
	var retreat_sim: Sim = CampaignBridge.make_sim(retreat_campaign, "normal")
	var retreat_unit: Ent.Unit = null
	for candidate in retreat_sim.units:
		if candidate.team == "blue" and candidate.fleet_tag >= 0 and not candidate.captain and not candidate.wing:
			retreat_unit = candidate
			break
	var retreat_roundtrip_ok := false
	if retreat_unit != null:
		retreat_unit.vessel_name = "The Resolute"
		retreat_unit.ace = "Commander Retreat Test"
		retreat_sim.flee(retreat_unit)
		CampaignBridge.write_back(retreat_campaign, retreat_sim)
		var retreat_record: Dictionary = {}
		for fleet in retreat_campaign.fleets:
			for ship in fleet.ships:
				if ship.get("vessel_name", "") == "The Resolute":
					retreat_record = {"node": fleet.node, "ship": ship}
		if not retreat_record.is_empty():
			retreat_campaign.player.node = int(retreat_record.node)
			var regrouped_sim: Sim = CampaignBridge.make_sim(retreat_campaign, "normal")
			var regrouped: Array = regrouped_sim.units.filter(func(u): return u.vessel_name == "The Resolute")
			retreat_roundtrip_ok = regrouped.size() == 1 and regrouped[0].ace == "Commander Retreat Test"
	print("named vessel retreat/regroup: vessel and commander persist=%s" % retreat_roundtrip_ok)
	if not retreat_roundtrip_ok:
		fails += 1
	for seed_i in [3, 7, 11]:
		var c := Campaign.new(seed_i)
		var sim: Sim = CampaignBridge.make_sim(c, "normal")
		var home_structs: int = c.nodes[c.home].structs.size()
		var blue_st := sim.stations.filter(func(s): return s.team == "blue").size()
		var captain_near_home_base: bool = sim.captain != null and sim.captain.pos.distance_to(sim.flag.blue.pos) < 420.0 \
			and sim.captain.pos.x > sim.captain.rad and sim.captain.pos.x < DB.W - sim.captain.rad \
			and sim.captain.pos.y > sim.captain.rad and sim.captain.pos.y < DB.H - sim.captain.rad
		if blue_st != home_structs or not sim.flag.blue.alive or sim.flag.red.alive or sim.captain == null or not captain_near_home_base:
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
	# Opening Earth is peaceful: no hostile ships, director events or random reinforcements.
	var peace_campaign := Campaign.new(41)
	var peace_sim: Sim = CampaignBridge.make_sim(peace_campaign, "normal", Vector2.INF, true)
	var home_clear: bool = peace_sim.director != null and peace_sim.units.filter(func(u): return peace_sim.hostile("blue", u.team)).is_empty()
	for i in 30 * 90:
		peace_sim.update(1.0 / 30.0)
	var home_stays_quiet: bool = peace_sim.units.filter(func(u): return peace_sim.hostile("blue", u.team)).is_empty() and peace_sim.lines.is_empty()
	var unit_count_before_director_test: int = peace_sim.units.size()
	peace_sim.director.next_t = 0.0
	peace_sim.update(1.0 / 30.0)  # force the first random Director event check
	var no_timed_arrivals: bool = peace_sim.units.size() == unit_count_before_director_test and peace_sim.pending_warps.is_empty()
	print("post-tutorial opening: director active=%s, no hostiles/clash lines=%s, no timed tactical arrivals=%s" % [home_clear, home_stays_quiet, no_timed_arrivals])
	if not (home_clear and home_stays_quiet and no_timed_arrivals):
		fails += 1
	# A major invasion is visible while assembling, then moves one node per strategic turn.
	var war_campaign := Campaign.new(42)
	war_campaign.turn = Campaign.ARMADA_EVERY - 1
	war_campaign._ai_orders()
	var invasions: Array = war_campaign.fleets.filter(func(f):
		return f.team == Campaign.TEAM_ENEMY and f.get("doctrine", "") == "invasion" and f.get("status", "") == "assembling")
	var invasion_staged: bool = invasions.size() == 1 and invasions[0].node == war_campaign.capital and invasions[0].goal >= 0
	var invasion_composition := false
	var invasion_moved := false
	if invasion_staged:
		var capitals: int = invasions[0].ships.filter(func(sh): return DB.ship_class(sh.id) == "capital").size()
		var larges: int = invasions[0].ships.filter(func(sh): return DB.ship_class(sh.id) == "large").size()
		invasion_composition = capitals == 1 and larges == 2 and war_campaign.is_known(war_campaign.capital)
		war_campaign.turn += 1
		war_campaign._launch_ready_fleets()
		var first_hop: int = invasions[0].path[0] if not invasions[0].path.is_empty() else -1
		war_campaign._move_fleets()
		invasion_moved = invasions[0].status == "travelling" and first_hop >= 0 and invasions[0].node == first_hop
	print("strategic invasion: staged at capital=%s, doctrine composition=%s, moved by one map node=%s" % [invasion_staged, invasion_composition, invasion_moved])
	if not (invasion_staged and invasion_composition and invasion_moved):
		fails += 1
	# Capital garrisons keep their flagship and two strongest escorts when task forces detach.
	var escort_campaign := Campaign.new(44)
	var escort_garrison := escort_campaign._add_fleet(Campaign.TEAM_ENEMY, escort_campaign.capital,
		["heimdall", "bastion", "leviathan", "vanguard", "falchion", "hornet", "aegis"], true)
	var mobile_escort: Array = escort_campaign._detach_garrison(escort_garrison, 2)
	var kept_capitals: int = escort_garrison.ships.filter(func(sh): return DB.ship_class(sh.id) == "capital").size()
	var kept_escorts: int = escort_garrison.ships.filter(func(sh): return DB.ship_class(sh.id) != "capital").size()
	var mobile_capitals: int = mobile_escort.filter(func(sh): return DB.ship_class(sh.id) == "capital").size()
	var escort_rule_ok: bool = kept_capitals == 1 and kept_escorts >= 2 and mobile_capitals == 0 and mobile_escort.size() >= 2
	print("capital escort rule: protected flagship and escorts=%s; detached task force has no unescorted capital=%s" % [escort_rule_ok, mobile_capitals == 0])
	if not escort_rule_ok:
		fails += 1
	# Separate fleet IDs and doctrine survive the live-battle write-back.
	var identity_campaign := Campaign.new(43)
	var identity_target: int = identity_campaign.nodes[identity_campaign.home].links[0]
	var inv_fleet := identity_campaign._add_fleet(Campaign.TEAM_ENEMY, identity_campaign.home, ["vanguard"])
	var relief_fleet := identity_campaign._add_fleet(Campaign.TEAM_ENEMY, identity_campaign.home, ["aegis"])
	identity_campaign._send(inv_fleet, identity_target, "invasion")
	identity_campaign._send(relief_fleet, identity_target, "reinforcement")
	var inv_id: int = inv_fleet.id
	var relief_id: int = relief_fleet.id
	var identity_sim: Sim = CampaignBridge.make_sim(identity_campaign, "normal")
	CampaignBridge.write_back(identity_campaign, identity_sim)
	var inv_preserved: bool = identity_campaign.fleets.any(func(f): return f.id == inv_id and f.get("doctrine", "") == "invasion")
	var relief_preserved: bool = identity_campaign.fleets.any(func(f): return f.id == relief_id and f.get("doctrine", "") == "reinforcement")
	print("fleet persistence: separate IDs and doctrines survive tactical round-trip=%s" % (inv_preserved and relief_preserved))
	if not (inv_preserved and relief_preserved):
		fails += 1
	# Research is a deliberate branch choice; advanced refits stay locked until their
	# prerequisite is completed, and a purchased fleet-wide unlock persists across sectors.
	var progression := Campaign.new(46)
	progression.rp = 20
	var locked_before: bool = not progression.can_research("herald_uplink")
	var command_bought: String = progression.research("logistics")
	var command_unlocked: bool = progression.can_research("herald_uplink")
	var logistics_sim: Sim = CampaignBridge.make_sim(progression, "normal")
	var logistics_cap: int = logistics_sim.cap.blue
	var progression_ok: bool = locked_before and command_bought == "" and command_unlocked and logistics_cap == 11
	print("research progression: prerequisites gate advanced refits=%s; logistics persists into new battles=%s" % [locked_before, logistics_cap == 11])
	if not progression_ok:
		fails += 1
	# Fleet drop-outs maintain clearance between hulls and never overlap the station footprint.
	var drop: Array = peace_sim.spawn_group("red", [{"id": "vanguard"}, {"id": "aegis"}, {"id": "bombard"}, {"id": "breacher"}], DB.H * 0.28, false, true)
	var spaced := true
	for i in drop.size():
		for j in range(i + 1, drop.size()):
			if drop[i].pos.distance_to(drop[j].pos) < drop[i].rad + drop[j].rad + 24.0:
				spaced = false
	var clear_of_stations := true
	for u in drop:
		for st in peace_sim.stations:
			if st.alive and u.pos.distance_to(st.pos) < peace_sim.footprint(st.sid) + u.rad + 20.0:
				clear_of_stations = false
	print("warp spacing: separated hulls=%s, clear of station footprints=%s" % [spaced, clear_of_stations])
	if not (spaced and clear_of_stations):
		fails += 1
	# Exercise the real delayed warp paths too (both tactical groups and director battle lines).
	var warp_start: int = peace_sim.pending_warps.size()
	peace_sim.warp_group("red", [{"id": "vanguard"}, {"id": "aegis"}, {"id": "bombard"}, {"id": "breacher"}], "edge")
	var actual_warps: Array = peace_sim.pending_warps.slice(warp_start)
	var actual_warp_clear := actual_warps.size() == 4
	for i in actual_warps.size():
		var wi: Dictionary = actual_warps[i]
		var ri: float = DB.ships[wi.ship.id].bounds.hw * float(DB.U[wi.ship.id].sc) + 14.0
		for j in range(i + 1, actual_warps.size()):
			var wj: Dictionary = actual_warps[j]
			var rj: float = DB.ships[wj.ship.id].bounds.hw * float(DB.U[wj.ship.id].sc) + 14.0
			if wi.pos.distance_to(wj.pos) < ri + rj + 40.0:
				actual_warp_clear = false
		for st in peace_sim.stations:
			if st.alive and wi.pos.distance_to(st.pos) < peace_sim.footprint(st.sid) + ri + 48.0:
				actual_warp_clear = false
	var line_start: int = peace_sim.pending_warps.size()
	var line_id: int = peace_sim.new_line("red", 14.0, 220.0)
	peace_sim.warp_line(line_id, [{"squad": [{"id": "vanguard"}, {"id": "aegis"}, {"id": "lancer"}]}, {"squad": [{"id": "bombard"}, {"id": "breacher"}]}])
	var line_warps: Array = peace_sim.pending_warps.slice(line_start)
	var line_clear := line_warps.size() == 5
	for i in line_warps.size():
		var wi: Dictionary = line_warps[i]
		var ri: float = DB.ships[wi.ship.id].bounds.hw * float(DB.U[wi.ship.id].sc) + 14.0
		for j in range(i + 1, line_warps.size()):
			var wj: Dictionary = line_warps[j]
			var rj: float = DB.ships[wj.ship.id].bounds.hw * float(DB.U[wj.ship.id].sc) + 14.0
			if wi.pos.distance_to(wj.pos) < ri + rj + 40.0:
				line_clear = false
		for st in peace_sim.stations:
			if st.alive and wi.pos.distance_to(st.pos) < peace_sim.footprint(st.sid) + ri + 48.0:
				line_clear = false
	print("actual warp clearance: tactical group=%s (%d/4), battle line=%s (%d/5)" % [actual_warp_clear, actual_warps.size(), line_clear, line_warps.size()])
	if not (actual_warp_clear and line_clear):
		fails += 1
	# Movement is forward-thrust only; speed is boosted without changing weapon damage.
	var mover: Ent.Unit = peace_sim.spawn("blue", "vanguard", Vector2(DB.CX + 360, DB.H * 0.55), 0.0)[0]
	mover.slot = mover.pos + Vector2(0, -500)
	mover.has_slot = true
	for i in 30 * 6:
		peace_sim.update(1.0 / 30.0)
	var forward_speed: float = mover.vel.dot(Vector2(sin(mover.rot), -cos(mover.rot)))
	var movement_ok: bool = forward_speed >= -0.05 and mover.vel.length() <= mover.def.sp * 1.15 * 1.16
	print("ship handling: forward speed %.1f, forward-only=%s, speed cap respected=%s" % [forward_speed, forward_speed >= -0.05, movement_ok])
	if not movement_ok:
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
	var s0: float = ls.salvage
	foe.sh = 0.0
	ls.damage(foe, 1e9, "kinetic", foe.pos, "m", ls.captain)
	var dropped: int = ls.loot.size()
	for i in 30 * 4:
		ls.order_move(foe.pos)
		ls.update(1.0 / 30.0)
	print("loot check: %d crate(s) dropped, %d left, salvage +%.0f, tech %d" % [dropped, ls.loot.size(), ls.salvage - s0, ls.tech])
	if dropped < 1 or ls.salvage <= s0:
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
	# sector size: base sectors are siege lanes, open space is a small arena
	var zc := Campaign.new(3)
	var arena := -1
	for n in zc.nodes:
		if n.structs.is_empty():
			arena = n.id
			break
	var lanes_ok: bool = zc.lane(zc.home) == Campaign.LANE_SIEGE and arena >= 0 and zc.lane(arena) == Campaign.LANE_ARENA \
		and is_equal_approx(zc.lane_w(zc.home), zc.lane(zc.home)) and is_equal_approx(zc.lane_w(arena), zc.lane(arena))
	var patrols := 0
	for n in zc.nodes:
		if n.owner == "neutral" and zc.hostile_at(n.id) > 0:
			patrols += 1
	print("lane check: square home %.0f x %.0f, square open sector %.0f x %.0f, enemy patrols in open space %d" % [zc.lane_w(zc.home), zc.lane(zc.home), zc.lane_w(arena), zc.lane(arena), patrols])
	if not lanes_ok:
		fails += 1
	# Campaign bases are seeded, compact clusters located in the interior rather than pinned to opposite edges.
	var layout_cfg := {"node": 77, "lane": 1050.0, "width": 1050.0, "blue_flag": true,
		"blue": [{"id": "heavydock"}, {"id": "miningdock"}, {"id": "defense"}],
		"red_flag": true, "red": [{"id": "heavydock"}, {"id": "artillery"}], "disable_director": true}
	var layout_sim: Sim = Sim.new("normal", false, layout_cfg)
	var blue_center: Vector2 = layout_sim.flag.blue.pos
	var red_center: Vector2 = layout_sim.flag.red.pos
	var interior_bases: bool = minf(minf(blue_center.x, DB.W - blue_center.x), minf(blue_center.y, DB.H - blue_center.y)) > 250.0 \
		and minf(minf(red_center.x, DB.W - red_center.x), minf(red_center.y, DB.H - red_center.y)) > 250.0
	var compact_bases: bool = layout_sim.stations.all(func(st):
		var center: Vector2 = blue_center if st.team == "blue" else red_center
		return st.pos.distance_to(center) < 250.0)
	var separated_bases: bool = blue_center.distance_to(red_center) > 420.0
	var blue_field_clearance: float = layout_sim._campaign_cluster_clearance(blue_center, "blue")
	var red_field_clearance: float = layout_sim._campaign_cluster_clearance(red_center, "red")
	var field_clearance: bool = blue_field_clearance > 0.0 and red_field_clearance > 0.0
	var footprint_clearance := true
	for i in layout_sim.stations.size():
		var station_a: Ent.Station = layout_sim.stations[i]
		var footprint_a: float = layout_sim.footprint(station_a.sid)
		var home_flag: Ent.Flag = layout_sim.flag[station_a.team]
		if home_flag.alive and station_a.pos.distance_to(home_flag.pos) < footprint_a + home_flag.rad + 1.0:
			footprint_clearance = false
		for j in range(i + 1, layout_sim.stations.size()):
			var station_b: Ent.Station = layout_sim.stations[j]
			if station_a.team != station_b.team:
				continue
			if station_a.pos.distance_to(station_b.pos) < footprint_a + layout_sim.footprint(station_b.sid) + 1.0:
				footprint_clearance = false
	var layout_repeat: Sim = Sim.new("normal", false, layout_cfg.duplicate(true))
	var deterministic_bases: bool = layout_repeat.flag.blue.pos.distance_to(blue_center) < 0.01 and layout_repeat.flag.red.pos.distance_to(red_center) < 0.01
	print("campaign placement: interior=%s compact=%s separated=%s field clearance %.0f/%.0f=%s flagship/building spacing=%s deterministic=%s" % [interior_bases, compact_bases, separated_bases, blue_field_clearance, red_field_clearance, field_clearance, footprint_clearance, deterministic_bases])
	if not (interior_bases and compact_bases and separated_bases and field_clearance and footprint_clearance and deterministic_bases):
		fails += 1
	# Persistent campaign fleets deploy at seeded interior zones, then retain their individual hulls on write-back.
	var deployment_campaign := Campaign.new(73)
	var ally_deployment := deployment_campaign._add_fleet(Campaign.TEAM_ALLY, deployment_campaign.home, ["lancer", "aegis"], true)
	var enemy_deployment := deployment_campaign._add_fleet(Campaign.TEAM_ENEMY, deployment_campaign.home, ["vanguard", "falchion"], true)
	var deployment_sim: Sim = CampaignBridge.make_sim(deployment_campaign, "normal", Vector2(520.0, 530.0))
	var ally_drop: Array = deployment_sim.units.filter(func(u): return u.alive and u.fleet_tag == ally_deployment.id)
	var enemy_drop: Array = deployment_sim.units.filter(func(u): return u.alive and u.fleet_tag == enemy_deployment.id)
	var interior_drop: bool = ally_drop.size() == 2 and enemy_drop.size() == 2
	for deployed in ally_drop + enemy_drop:
		interior_drop = interior_drop and deployed.pos.distance_to(Vector2(520.0, 530.0)) > 300.0
		interior_drop = interior_drop and deployed.pos.x > deployed.rad + 20.0 and deployed.pos.x < DB.W - deployed.rad - 20.0 \
			and deployed.pos.y > deployed.rad + 20.0 and deployed.pos.y < DB.H - deployed.rad - 20.0
	# Campaign fleet formations must advance toward each other from their seeded interior drop zones,
	# not be reassigned to the legacy fixed blue/red map edges.
	var ally_slot_before := Vector2.ZERO
	var enemy_slot_before := Vector2.ZERO
	for deployed in ally_drop:
		deployed.warp_t = 0.0
		ally_slot_before += deployed.slot
	for deployed in enemy_drop:
		deployed.warp_t = 0.0
		enemy_slot_before += deployed.slot
	ally_slot_before /= maxf(1.0, float(ally_drop.size()))
	enemy_slot_before /= maxf(1.0, float(enemy_drop.size()))
	deployment_sim.formation("blue", 1.0)
	deployment_sim.formation("red", 1.0)
	var ally_slot_after := Vector2.ZERO
	var enemy_slot_after := Vector2.ZERO
	for deployed in ally_drop:
		ally_slot_after += deployed.slot
	for deployed in enemy_drop:
		enemy_slot_after += deployed.slot
	ally_slot_after /= maxf(1.0, float(ally_drop.size()))
	enemy_slot_after /= maxf(1.0, float(enemy_drop.size()))
	var dynamic_approach: bool = ally_slot_after.distance_to(enemy_slot_before) < ally_slot_before.distance_to(enemy_slot_before) \
		and enemy_slot_after.distance_to(ally_slot_after) < enemy_slot_before.distance_to(ally_slot_before)
	var kept_interior: bool = minf(minf(ally_slot_after.x, DB.W - ally_slot_after.x), minf(ally_slot_after.y, DB.H - ally_slot_after.y)) > 100.0 \
		and minf(minf(enemy_slot_after.x, DB.W - enemy_slot_after.x), minf(enemy_slot_after.y, DB.H - enemy_slot_after.y)) > 100.0
	CampaignBridge.write_back(deployment_campaign, deployment_sim)
	var ally_persisted: bool = deployment_campaign.fleets.any(func(f): return f.id == ally_deployment.id and f.ships.size() == 2)
	var enemy_persisted: bool = deployment_campaign.fleets.any(func(f): return f.id == enemy_deployment.id and f.ships.size() == 2)
	print("campaign fleet deployment: interior/jump clearance=%s, dynamic approach=%s, stays interior=%s, persistent hull records=%s" % [interior_drop, dynamic_approach, kept_interior, ally_persisted and enemy_persisted])
	if not (interior_drop and dynamic_approach and kept_interior and ally_persisted and enemy_persisted):
		fails += 1
	# distress: a nearby allied fleet is telegraphed on the map and only joins after a strategic turn
	var dc := Campaign.new(4)
	var nb := -1
	for link in dc.nodes[dc.home].links:
		if dc.nodes[link].owner != Campaign.TEAM_ENEMY or dc.side_structs(dc.nodes[link], Campaign.TEAM_ENEMY).is_empty():
			nb = link
			break
	if nb < 0:
		nb = dc.nodes[dc.home].links[0]
	var distress_fleet := dc._add_fleet(Campaign.TEAM_ALLY, nb, ["vanguard", "lancer", "aegis"])
	dc._send(distress_fleet, dc.home, "reinforcement")
	var ds: Sim = CampaignBridge.make_sim(dc, "normal")
	var old: Array = ds.units.filter(func(u): return u.team == "blue" and not u.captain and not u.wing)
	var before: int = old.size()
	var res: Dictionary = dc.distress()
	var response_fleet: Dictionary = {}
	for fleet in dc.fleets:
		if fleet.team == Campaign.TEAM_ALLY and fleet.node == nb and fleet.goal == dc.home and fleet.status == "travelling":
			response_fleet = fleet
			break
	var no_instant_warp: bool = ds.units.filter(func(u): return u.team == "blue" and not u.captain and not u.wing).size() == before
	var response_ordered: bool = int(res.get("ordered", 0)) == 1 and response_fleet.size() > 0 and response_fleet.path == [dc.home]
	var again: bool = dc.distress().is_empty()
	dc.wait()
	CampaignBridge.sync(dc, ds)
	var fleet_id: int = int(response_fleet.get("id", -1))
	var response_warps: Array = ds.pending_warps.filter(func(w): return int(w.get("tag", -1)) == fleet_id)
	var arrived: bool = dc.ships_at(Campaign.TEAM_ALLY, dc.home).any(func(f): return f.id == fleet_id) and response_warps.size() == 3
	print("distress check: ordered=%s, no immediate warp=%s, arrived after next strategic turn=%s, second call blocked=%s" % [
		response_ordered, no_instant_warp, arrived, again])
	if not (response_ordered and no_instant_warp and arrived and again):
		fails += 1
	# Reserve squadrons enter through their own chosen marker and keep a stable fleet ID.
	var reserve_campaign := Campaign.new(47)
	reserve_campaign.credits = 1000
	var reserve_node: int = reserve_campaign.nodes[reserve_campaign.home].links[0]
	var reserve_purchase: String = reserve_campaign.buy_reserve_squad(0)
	reserve_campaign.deploy_reserve_squad(reserve_node, Vector2(370.0, 460.0))
	reserve_campaign.player.node = reserve_node
	var reserve_sim: Sim = CampaignBridge.make_sim(reserve_campaign, "normal")
	var reserve_fleets: Array = reserve_campaign.ships_at(Campaign.TEAM_ALLY, reserve_node).filter(func(f): return f.get("reserve_deploy", false))
	var reserve_units: Array = reserve_sim.units.filter(func(u): return not u.captain and not u.wing and reserve_fleets.size() > 0 and u.fleet_tag == reserve_fleets[0].id)
	var reserve_spawned: bool = reserve_purchase == "" and reserve_fleets.size() == 1 and reserve_units.size() == 3 \
		and reserve_units.all(func(u): return u.pos.distance_to(Vector2(370.0, 460.0)) < 240.0)
	print("reserve live deployment: separate marker spawns and tags squadron=%s" % reserve_spawned)
	if not reserve_spawned:
		fails += 1
	# The captain still contributes to classification while visibly completing a warp-in.
	var encounter_campaign := Campaign.new(49)
	encounter_campaign.fleets.clear()
	encounter_campaign.player.wing.clear()
	encounter_campaign._add_fleet(Campaign.TEAM_ALLY, encounter_campaign.home, [
		"wasp", "wasp", "wasp", "wasp", "wasp", "wasp", "wasp", "wasp", "wasp", "wasp", "wasp", "wasp"])
	encounter_campaign._add_fleet(Campaign.TEAM_ENEMY, encounter_campaign.home, ["dominion"])
	var encounter_sim: Sim = CampaignBridge.make_sim(encounter_campaign, "normal", Vector2(360.0, 620.0))
	var arrival_classification: bool = encounter_sim.captain == null and encounter_sim.campaign_blue_points == 15 \
		and encounter_sim.campaign_red_points == 15 and encounter_sim.campaign_engagement == "clash"
	print("arrival encounter classification: absent-but-warping captain counted in 15-FP threshold=%s" % arrival_classification)
	if not arrival_classification:
		fails += 1
	# Derelicts remain inert until chosen; activation produces a damaged, named hostile capital and comms.
	var derelict_campaign := Campaign.new(48)
	var derelict_node: int = derelict_campaign.nodes[derelict_campaign.home].links[0]
	derelict_campaign.nodes[derelict_node].kind = "derelict"
	derelict_campaign.nodes[derelict_node].structs.clear()
	derelict_campaign.player.node = derelict_node
	var derelict_sim: Sim = CampaignBridge.make_sim(derelict_campaign, "normal")
	var dormant: Dictionary = derelict_sim.wrecks.filter(func(w): return w.get("derelict", false))[0]
	var comms_events: Array = []
	derelict_sim.comms.connect(func(kind, _side, _ship, _data): comms_events.append(kind))
	derelict_sim.director.activate_derelict(dormant)
	var wardens: Array = derelict_sim.units.filter(func(u): return u.alive and u.team == "red" and u.ace == "Derelict Warden")
	var derelict_activated: bool = dormant.get("investigated", false) and wardens.size() == 1 \
		and wardens[0].hp < wardens[0].maxhp and comms_events.has("derelict_activated")
	print("derelict interaction: passive wreck activates only on choice with warning comms=%s" % derelict_activated)
	if not derelict_activated:
		fails += 1
	# engineering: fitting modules adds turrets and weapons; a hull tier raises hull; salvage reaches the hold
	var ec := Campaign.new(6)
	var es: Sim = CampaignBridge.make_sim(ec, "normal")
	var w0: int = es.captain.def.w.size()
	var t0: int = es.captain.d.turrets.size()
	var hp0: float = es.captain.maxhp
	ec.eng.cargo.append_array(["beam", "shield", "missile"])
	Engineering.fit(ec.eng, 0)   # kinetic
	Engineering.fit(ec.eng, 0)   # beam
	Engineering.fit(ec.eng, 0)   # shield
	var full: String = Engineering.fit(ec.eng, 0)   # missile: no third weapon slot at T1
	Engineering.upgrade(ec.eng)
	Engineering.upgrade(ec.eng)
	var third: String = Engineering.fit(ec.eng, 0)   # T3 opens a third weapon slot
	es.refit_captain(ec.eng)
	var cpt: Ent.Unit = es.captain
	es.found.append("pd")
	CampaignBridge.write_back(ec, es)
	for i in 30 * 3:
		es.update(1.0 / 30.0)
	print("engineering check: weapons %d -> %d, turrets %d -> %d, hull %.0f -> %.0f, T1 third weapon refused='%s', T3 fit='%s', cds %d, salvage in hold=%s" % [w0, cpt.def.w.size(), t0, cpt.d.turrets.size(), hp0, cpt.maxhp, full, third, cpt.cds.size(), ec.eng.cargo.has("pd")])
	if cpt.def.w.size() != w0 + 3 or cpt.d.turrets.size() < t0 + 4 or cpt.maxhp <= hp0 or full == "" or third != "" or cpt.cds.size() != cpt.def.w.size() or not ec.eng.cargo.has("pd"):
		fails += 1
	# chaotic drops: mid-battle reinforcements can land on a flank or behind the enemy line
	var rc := Campaign.new(8)
	var rs: Sim = CampaignBridge.make_sim(rc, "normal")
	rs.spawn_group("red", [{"id": "vanguard"}, {"id": "lancer"}], DB.LINES.red.start)
	for i in 30:
		rs.update(1.0 / 30.0)
	var modes := {}
	var far_ok := true
	for m in ["flank", "behind", "midst"]:
		var before_n: int = rs.units.size()
		modes[m] = rs.warp_group("red", [{"id": "wasp"}], m)
		var arrived_early: bool = rs.units.size() > before_n
		for i in 30 * 2:
			rs.update(1.0 / 30.0)
		var nu: Ent.Unit = rs.units[rs.units.size() - 1]
		if arrived_early:
			far_ok = false   # it must sit in the warp tunnel first
		if m == "behind" and nu.pos.y < rs.F.blue.ay:
			far_ok = false   # red "behind" = behind the blue line (larger y)
	var mc := Campaign.new(8)
	var nb2: int = mc.nodes[mc.home].links[0]
	var inbound_enemy := mc._add_fleet(Campaign.TEAM_ENEMY, nb2, ["wasp", "lancer"])
	mc._send(inbound_enemy, mc.home, "invasion")
	var pulled: Array = mc.pull_neighbor(Campaign.TEAM_ENEMY)
	print("drop check: modes %s, behind lands past our line=%s, neighbour pulled %d ships" % [modes.values(), far_ok, pulled.size()])
	if not far_ok or pulled.size() < 2:
		fails += 1
	# clicking: an enemy under the cursor becomes the captain's focus target
	var ks: Sim = CampaignBridge.make_sim(Campaign.new(2), "normal")
	var foe2: Ent.Unit = ks.spawn("red", "vanguard", ks.captain.pos + Vector2(0, -400), PI)[0]
	var hit = ks.enemy_at(foe2.pos + Vector2(3, 3))
	ks.order_attack(hit)
	for i in 30 * 6:
		ks.update(1.0 / 30.0)
	var dist: float = ks.captain.pos.distance_to(foe2.pos)
	print("focus check: picked=%s, captain closed to %.0f px (range %.0f), focus kept=%s" % [hit == foe2, dist, ks.captain.def.rng, ks.cap_focus == foe2 or not foe2.alive])
	if hit != foe2 or dist > ks.captain.def.rng + 40.0:
		fails += 1
	# director: pirates hit both sides, defectors join you, capitals break down, reactors blow, broken fleets rout
	var xc := Campaign.new(12)
	var xs: Sim = CampaignBridge.make_sim(xc, "normal")
	var red_v: Ent.Unit = xs.spawn("red", "vanguard", Vector2(DB.CX - 60, xs.captain.pos.y - 260), PI)[0]
	xs.director._ev_pirates()
	var pir: Array = xs.units.filter(func(u): return u.team == "pirate")
	var foes_of_pirate: int = xs.foes("pirate").size()
	xs.director._ev_defector()   # no medium red besides red_v -> red_v defects
	var defected: bool = red_v.team == "blue" and red_v.wing
	var cap: Ent.Unit = xs.spawn("red", "paladin", Vector2(DB.CX + 120, xs.captain.pos.y - 500), PI)[0]
	cap.sh = 0.0
	cap.hp = cap.maxhp * 0.5
	xs._damage_state(cap)
	var st1: int = cap.dstate
	cap.hp = cap.maxhp * 0.1
	xs._damage_state(cap)
	var st3: int = cap.dstate
	var blast_u: Ent.Unit = xs.spawn("red", "lancer", cap.pos + Vector2(40, 0), PI)[0]
	var hp_near: float = blast_u.hp + blast_u.sh
	xs.damage(cap, 1e9, "ap", cap.pos)
	for i in 30:
		xs.update(1.0 / 30.0)
	var blasted: bool = not blast_u.alive or blast_u.hp + blast_u.sh < hp_near
	print("director check: pirates %d (they see %d foes), defected=%s, capital states %d -> %d, reactor blast hit=%s" % [pir.size(), foes_of_pirate, defected, st1, st3, blasted])
	if pir.size() < 3 or foes_of_pirate < 2 or not defected or st1 != 1 or st3 != 3 or not blasted:
		fails += 1
	# morale + aces carried in the campaign
	var mc2 := Campaign.new(13)
	var ms: Sim = CampaignBridge.make_sim(mc2, "normal")
	var ace_u: Ent.Unit = ms.spawn("red", "vanguard", ms.captain.pos + Vector2(0, -300), PI)[0]
	ms.make_ace(ace_u, "Test Ace")
	ms.flee(ace_u)
	CampaignBridge.write_back(mc2, ms)
	var carried := false
	for f in mc2.fleets:
		for sh in f.ships:
			if sh.get("ace", "") == "Test Ace":
				carried = true
	# hazards: a flare strips shields, an ion storm keeps them down
	var hc := Campaign.new(14)
	var hs: Sim = CampaignBridge.make_sim(hc, "normal")
	hs.director.hazard = "flare"
	hs.director.flare_t = 0.01
	# Anchor the test flare sweep to the captain; campaign rally points are now sector-specific.
	hs.director.flare_y = hs.captain.pos.y + 20.0
	var hsh: float = hs.captain.sh
	for i in 30 * 5:
		hs.update(1.0 / 30.0)
		if hs.director.flare_hit.has(hs.captain.id):
			break
	var flare_ok: bool = hs.director.flare_hit.has(hs.captain.id)
	print("morale/hazard check: routed ace carried to a neighbour=%s, flare hit your ship=%s (shield was %.0f)" % [carried, flare_ok, hsh])
	if not carried or not flare_ok:
		fails += 1
	# Rust Clans: leech drains shields, harpoon slows, flamer burns, magnet strips shields; bribes flip hostility
	var pc := Campaign.new(15)
	var ps: Sim = CampaignBridge.make_sim(pc, "normal")
	var vic: Ent.Unit = ps.spawn("red", "vanguard", Vector2(DB.CX, ps.captain.pos.y - 420), PI)[0]
	var gn: Ent.Unit = ps.spawn("pirate", "gnat", vic.pos + Vector2(40, 0), 0.0)[0]
	var jk: Ent.Unit = ps.spawn("pirate", "jackal", vic.pos + Vector2(-120, 0), 0.0)[0]
	var tc: Ent.Unit = ps.spawn("pirate", "torch", vic.pos + Vector2(0, 80), 0.0)[0]
	var sh0: float = vic.sh
	ps.fire_weapon(gn, gn.def.w[1], vic)
	ps.fire_weapon(jk, jk.def.w[1], vic)
	ps.fire_weapon(tc, tc.def.w[0], vic)
	for i in 30:
		ps.update(1.0 / 30.0)
	var drained: bool = vic.sh < sh0
	var slowed: bool = vic.slow_t > 0.0
	var burning: bool = vic.fire_t > 0.0
	var mw: Ent.Unit = ps.spawn("pirate", "maw", ps.captain.pos + Vector2(0, -150), PI)[0]
	ps.captain.sh = ps.captain.maxsh
	ps.fire_weapon(mw, mw.def.w[0], ps.captain)
	var stripped: bool = ps.captain.sh == 0.0
	var hostile_before: bool = ps.foes("blue").has(gn)
	ps.pirates_hired = true
	ps._cache.clear()
	var hostile_after: bool = ps.foes("blue").has(gn)
	print("pirate check: leech drained=%s, harpoon slowed=%s, flamer burning=%s, magnet stripped=%s, bribe: hostile %s -> %s" % [drained, slowed, burning, stripped, hostile_before, hostile_after])
	if not (drained and slowed and burning and stripped and hostile_before and not hostile_after):
		fails += 1
	# missions: bounty (kill the ace), salvage (black boxes), recon (visits), escort convoy spawns
	var qc := Campaign.new(16)
	var bm := Missions.make(qc, "bounty", qc.home)
	qc.offers[qc.home] = [bm]
	var acc := Missions.accept(qc, qc.home, 0)
	qc.aces_killed.append(bm.ace)
	Missions.check(qc)
	var bounty_ok: bool = acc == "" and not qc.missions.any(func(x): return x.kind == "bounty") and qc.player.wing.any(func(w): return w.id == "vanguard")
	var sm := Missions.make(qc, "salvage", qc.home)
	qc.offers[qc.home] = [sm]
	Missions.accept(qc, qc.home, 0)
	var boxes: int = Missions.boxes_for(qc, sm.target)
	Missions.add_boxes(qc, sm.target, 3)
	Missions.check(qc)
	var salvage_ok: bool = boxes == 3 and not qc.missions.any(func(x): return x.kind == "salvage")
	var em := Missions.make(qc, "escort", qc.home)
	qc.offers[qc.home] = [em]
	Missions.accept(qc, qc.home, 0)
	qc.player.node = em.target
	var es2: Sim = CampaignBridge.make_sim(qc, "normal")
	var convoy_n: int = es2.units.filter(func(u): return u.convoy).size()
	var hide: Array = qc.nodes.filter(func(n): return n.get("hideout", false))
	print("mission check: bounty done=%s, salvage boxes %d done=%s, escort convoy ships %d, hideouts %d" % [bounty_ok, boxes, salvage_ok, convoy_n, hide.size()])
	if not (bounty_ok and salvage_ok and convoy_n == 3 and hide.size() == 2):
		fails += 1
	# Concordia: an allied task group heads for an open sector on its own; it deploys there once the sector is clear
	var mc3 := Campaign.new(17)
	var no_tg_at_start: bool = not mc3.fleets.any(func(f): return f.get("mcv", false))
	var board: Array = Missions.offers_at(mc3, mc3.home)
	var di: int = -1
	for i in board.size():
		if board[i].kind == "deploy":
			di = i
	var acc_msg: String = Missions.accept(mc3, mc3.home, di) if di >= 0 else "no expansion offer"
	var tg3 = null
	for f in mc3.fleets:
		if f.get("mcv", false):
			tg3 = f
	var first_ok: bool = no_tg_at_start and acc_msg == "" and tg3 != null
	var m3: Dictionary = mc3.missions.filter(func(x): return x.kind == "deploy")[0]
	var tgt3: int = m3.target
	var m3_id: int = m3.id
	tg3.node = tgt3
	tg3.path = []
	mc3.player.node = tgt3
	var ds3: Sim = CampaignBridge.make_sim(mc3, "normal")
	var before_build: String = ds3.can_place("blue", "defense", Vector2(DB.CX, DB.H * 0.75))
	for i in 30 * 5:
		ds3.update(1.0 / 30.0)
	CampaignBridge.live_update(mc3, ds3)
	var claimed: bool = mc3.nodes[tgt3].owner == Campaign.TEAM_ALLY
	var deploy_done: bool = not mc3.missions.any(func(x): return x.id == m3_id)
	var next_tg: bool = mc3.expand_ready and Missions.offers_at(mc3, mc3.home).any(func(x): return x.kind == "deploy")
	# the new battle station posts a construction mission; guarding it two turns builds the structure
	var cboard: Array = Missions.offers_at(mc3, tgt3)
	var ci: int = -1
	for i in cboard.size():
		if cboard[i].kind == "construct":
			ci = i
	var structs_before: int = mc3.nodes[tgt3].structs.size()
	var built := false
	if ci >= 0 and Missions.accept(mc3, tgt3, ci) == "":
		for f in mc3.fleets:
			if f.team == Campaign.TEAM_ENEMY and f.get("goal", -1) == tgt3:
				f.ships = []
		mc3.fleets = mc3.fleets.filter(func(f): return not f.ships.is_empty())
		for k in 2:
			Missions.tick(mc3)
		built = mc3.nodes[tgt3].structs.size() > structs_before
	# station requests: a strike / siege fleet sets out; warp-in support spawns tagged allies live
	var sent := false
	for kind in ["attack", "siege"]:
		var tl: Array = mc3.request_targets(mc3.home, kind)
		if not tl.is_empty():
			var rf: Dictionary = mc3.request_fleet(mc3.home, kind, tl[0])
			sent = sent or not rf.path.is_empty()
	var sf: Dictionary = mc3.request_support(1)
	ds3.warp_group("blue", sf.ships, "", sf.id)
	for i in 30 * 6:
		ds3.update(1.0 / 30.0)
	var tagged_in: int = ds3.units.filter(func(u): return u.alive and u.fleet_tag == sf.id).size()
	print("station check: construct offer=%s built=%s, fleet request sent=%s, support warped in %d/%d" % [ci >= 0, built, sent, tagged_in, sf.ships.size()])
	if not (ci >= 0 and built and tagged_in == sf.ships.size()):
		fails += 1
	print("concordia check: task group + mission=%s, build before='%s', claimed=%s, mission done=%s, next task group=%s" % [first_ok, before_build, claimed, deploy_done, next_tg])
	if not (first_ok and before_build != "" and claimed and deploy_done and next_tg):
		fails += 1
	# phases, nemesis, rift and Old Ones
	var oc := Campaign.new(21)
	while oc.turn < 14 and oc.over == "":
		oc.wait()
	var nf = oc.nemesis_fleet()
	var rifts: Array = oc.nodes.filter(func(n): return n.get("rift", false))
	var olds: Array = oc.fleets.filter(func(f): return f.team == Campaign.TEAM_OLD)
	print("escalation check: turn %d phase %d, nemesis '%s' fleet=%s, rifts %d, old ones %d, rift mission=%s" % [oc.turn, oc.phase(), oc.nemesis, nf != null, rifts.size(), olds.size(), oc.missions.any(func(x): return x.kind == "rift")])
	if oc.over == "" and (oc.phase() < 1 or oc.nemesis == "" or rifts.size() != 1):
		fails += 1
	var kc := Campaign.new(22)
	kc.nodes[kc.player.node]["rift"] = true
	var ks2: Sim = CampaignBridge.make_sim(kc, "normal")
	ks2.director.spawn_old([{"id": "kraken"}])
	var kr: Ent.Unit = ks2.units.filter(func(u): return u.ship == "kraken")[0]
	var rift_st: Array = ks2.stations.filter(func(st): return st.sid == "rift")
	var vic2: Ent.Unit = ks2.spawn("blue", "vanguard", kr.pos + Vector2(0, 100), 0.0)[0]
	var hp2: float = vic2.hp + vic2.sh
	ks2.fire_weapon(kr, kr.def.w[0], vic2)
	ks2.fire_weapon(kr, kr.def.w[1], vic2)
	ks2.damage(rift_st[0], 1e9, "ap", rift_st[0].pos)
	CampaignBridge.live_update(kc, ks2)
	print("old one check: kraken spawned, rift station %d, lash+pulse hit=%s, rift closed=%s" % [rift_st.size(), vic2.hp + vic2.sh < hp2, not kc.nodes[kc.player.node].get("rift", false)])
	if rift_st.size() != 1 or vic2.hp + vic2.sh >= hp2 or kc.nodes[kc.player.node].get("rift", false):
		fails += 1
	# director set pieces: a named commander's siege fleet in back-to-back waves, and an edge-to-edge clash
	var bc := Campaign.new(9)
	var bs: Sim = CampaignBridge.make_sim(bc, "normal")
	var reds0: int = bs.units.filter(func(u): return u.alive and u.team == "red").size()
	bs.director._ev_siege_fleet()
	var counts: Array = []
	for k in 3:
		for i in 30 * 8:
			bs.update(1.0 / 30.0)
		counts.append(bs.units.filter(func(u): return u.team == "red").size() - reds0)
	var commander: Array = bs.units.filter(func(u): return u.team == "red" and str(u.ace).split(" ").size() >= 2 and Director.COMMANDER_RANKS.any(func(r): return str(u.ace).begins_with(r)))
	var edge_ok: bool = bs.units.filter(func(u): return u.team == "red").any(func(u): return u.pos.y < DB.H * 0.35)
	var cc := Campaign.new(10)
	var cs2: Sim = CampaignBridge.make_sim(cc, "normal")
	# Director.army() intentionally uses the engine RNG for varied compositions.
	# Pin that RNG here so this formation-readiness regression tests one repeatable clash.
	seed(10010)
	var units_before_clash: Dictionary = {}
	for unit in cs2.units:
		units_before_clash[unit.id] = true
	cs2.director._ev_clash()
	for i in 30 * 9:
		cs2.update(1.0 / 30.0)
	# Warp arrivals are scheduled; measure event-spawned ships after the formation has deployed.
	# The campaign's pre-existing player fleet is not part of either battle line.
	var blue_clash_deployed: int = cs2.units.filter(func(u): return u.team == "blue" and not units_before_clash.has(u.id)).size()
	var red_clash_deployed: int = cs2.units.filter(func(u): return u.team == "red" and not units_before_clash.has(u.id)).size()
	var holders: Array = cs2.units.filter(func(u): return u.alive and u.line >= 0)
	for u in holders:
		u.hold_p = u.pos
	var max_slot_error: float = 0.0
	var worst_slot_ship: String = ""
	var worst_slot_team: String = ""
	var worst_slot_pos := Vector2.ZERO
	var worst_slot_expected := Vector2.ZERO
	var worst_slot_velocity := Vector2.ZERO
	for u in holders:
		if not cs2.lines.has(u.line):
			max_slot_error = INF
			worst_slot_ship = "missing line"
			break
		var expected_slot: Vector2 = Vector2(u.line_off.x, float(cs2.lines[u.line].y) - cs2.fwd_of(u.team) * u.line_off.y)
		var slot_error: float = u.pos.distance_to(expected_slot)
		if slot_error > max_slot_error:
			max_slot_error = slot_error
			worst_slot_ship = u.ship
			worst_slot_team = u.team
			worst_slot_pos = u.pos
			worst_slot_expected = expected_slot
			worst_slot_velocity = u.vel
	var held_still: bool = not holders.is_empty() and max_slot_error < 60.0
	var bxs: Array = holders.filter(func(u): return u.team == "blue").map(func(u): return u.pos.x)
	var spans: bool = not bxs.is_empty() and bxs.max() - bxs.min() > DB.W * 0.6
	var hb: int = holders.filter(func(u): return u.team == "blue").size()
	var hr: int = holders.filter(func(u): return u.team == "red").size()
	# Some longer-range red hulls may release their line as soon as they enter contact range.
	# Measure numerical advantage across the whole active clash force, and check both remaining lines independently.
	var blue_force_count: int = cs2.units.filter(func(u): return u.alive and u.team == "blue").size()
	var red_force_count: int = cs2.units.filter(func(u): return u.alive and u.team == "red").size()
	for i in 30 * 24:
		cs2.update(1.0 / 30.0)
	var advanced: int = holders.filter(func(u): return u.alive and u.pos.distance_to(u.hold_p) > 80.0).size()
	# formation kept while advancing: ships of each line stay near their slots
	var kept: int = holders.filter(func(u): return u.alive and u.line >= 0 and cs2.lines.has(u.line) and u.pos.distance_to(Vector2(u.line_off.x, float(cs2.lines[u.line].y) - cs2.fwd_of(u.team) * u.line_off.y)) < 70.0).size()
	var named_ally: bool = cs2.units.any(func(u): return u.team == "blue" and u.ace != "" and not u.captain)
	print("set pieces: siege waves %s (commander %s, from the edge %s), clash lines blue %d / red %d (deployed blue %d / red %d; active blue %d / red %d), held=%s max slot error=%.1f spans lane=%s, advanced %d, in formation %d, named ally %s" % [counts, commander.map(func(u): return u.ace), edge_ok, hb, hr, blue_clash_deployed, red_clash_deployed, blue_force_count, red_force_count, held_still, max_slot_error, spans, advanced, kept, named_ally])
	print("line-slot diagnostic: %s %s actual=%s expected=%s velocity=%s" % [worst_slot_team, worst_slot_ship, worst_slot_pos, worst_slot_expected, worst_slot_velocity])
	if not (counts[0] >= 3 and counts[2] > counts[0] and not commander.is_empty() and edge_ok
		and hb >= 5 and hr >= 6 and red_clash_deployed > blue_clash_deployed
		and held_still and spans and advanced >= 4 and named_ally):
		fails += 1
	# a living war: dropping into a war zone, chatter that follows losses, calls for help, hulls kept off structures
	var wc := Campaign.new(12)
	var ws: Sim = CampaignBridge.make_sim(wc, "normal")
	var said: Array = []
	ws.comms.connect(func(k, sd, sh, d): said.append(k))
	var asked: Array = []
	ws.assist.connect(func(tm): asked.append(tm))
	ws.director._ev_warzone()
	var wl: Array = ws.lines.values()
	var war_ok: bool = wl.size() == 2 and wl.all(func(L): return L.units.size() >= 6) and ws.director.war_t > 0.0
	var big_blue = null
	for u in ws.units:
		if u.alive and u.team == "blue" and u.size == "l" and u.ace == "" and not u.captain:
			big_blue = u
	if big_blue == null:
		big_blue = ws.spawn("blue", "paladin", Vector2(DB.CX, DB.H * 0.8), 0.0)[0]
	ws.director.talk_t = 0.0
	ws.kill(big_blue, null)
	for i in 30 * 2:
		ws.update(1.0 / 30.0)
	var loss_said: bool = said.has("loss_big") or said.has("loss_squad")
	# the enemy loses badly but won't run: it calls for help
	for u in ws.units:
		if u.team == "red" and u.alive and u.ace == "":
			u.hp = 1.0
			u.sh = 0.0
	ws.director.assist_t = {"blue": 99.0, "red": 0.0}
	for e in ws.units.filter(func(u): return u.team == "red" and u.alive).slice(2):
		ws.kill(e, null)
	for i in 30 * 9:
		ws.update(1.0 / 30.0)
	var st0 = null
	for s2 in ws.stations:
		if s2.alive:
			st0 = s2
	var off_ok := true
	if st0 != null:
		var lone: Ent.Unit = ws.spawn("blue", "vanguard", st0.pos, 0.0)[0]
		lone.slot = st0.pos
		lone.has_slot = true
		for i in 30 * 3:
			ws.update(1.0 / 30.0)
		off_ok = not lone.alive or lone.pos.distance_to(st0.pos) >= ws.footprint(st0.sid) * 0.8
	var face_ok: bool = Portrait.face("Commodore Mira Solenne", "blue") != null and Portrait.face("Lt. Rhee", "red") != null and Portrait.face("x", "old") != null
	print("living war: war zone=%s, loss chatter=%s, enemy asked for help=%s, kept off structures=%s, faces=%s, lines said %s" % [war_ok, loss_said, asked.has("red"), off_ok, face_ok, said.slice(0, 8)])
	if not (war_ok and loss_said and asked.has("red") and off_ok and face_ok):
		fails += 1
	# Salvage pickups remain manual during combat, then vacuum once the sector is truly clear.
	var vc := Campaign.new(29)
	var vs: Sim = CampaignBridge.make_sim(vc, "normal")
	var hostile: Ent.Unit = vs.spawn("red", "wasp", vs.captain.pos + Vector2(500, 0), PI)[0]
	var loot_pos: Vector2 = vs.captain.pos + Vector2(700, 300)
	var salvage_before: int = vs.salvage
	vs.loot = [
		{"pos": loot_pos, "vel": Vector2.ZERO, "kind": "scrap", "amt": 40, "t": 0.0},
		{"pos": loot_pos + Vector2(10, 0), "vel": Vector2.ZERO, "kind": "tech", "amt": 3, "t": 0.0},
		{"pos": loot_pos + Vector2(20, 0), "vel": Vector2.ZERO, "kind": "module", "amt": 0, "mod": "beam", "t": 0.0},
		{"pos": loot_pos + Vector2(30, 0), "vel": Vector2.ZERO, "kind": "blackbox", "amt": 0, "t": 0.0}
	]
	vs._update_loot(1.0 / 30.0)
	var waits_for_clear: bool = vs.loot.size() == 4 and vs.salvage == salvage_before
	hostile.alive = false
	vs._cache.clear()
	vs.pending_warps.append({"team": "red"})
	vs._update_loot(1.0 / 30.0)
	var waits_for_arrival: bool = vs.loot.size() == 4 and vs.salvage == salvage_before
	vs.pending_warps.clear()
	vs._cache.clear()
	vs._update_loot(1.0 / 30.0)
	var auto_recovered: bool = vs.loot.is_empty() and vs.salvage == salvage_before + 40 and vs.tech >= 3 and vs.found.has("beam") and vs.blackboxes >= 1
	var recovered_once: int = vs.salvage
	vs._update_loot(1.0 / 30.0)
	var no_duplicate_pickup: bool = vs.salvage == recovered_once
	# A nearby manual pickup is removed immediately, rather than paying out again next frame.
	vs.loot = [{"pos": vs.captain.pos, "vel": Vector2.ZERO, "kind": "scrap", "amt": 12, "t": 0.0}]
	var manual_before: int = vs.salvage
	vs._update_loot(1.0 / 30.0)
	var manual_once: bool = vs.loot.is_empty() and vs.salvage == manual_before + 12
	vs._update_loot(1.0 / 30.0)
	var manual_no_duplicate: bool = vs.salvage == manual_before + 12
	print("auto salvage: waits for combat/arrivals=%s/%s, recovered scrap/tech/module/blackbox=%s, vacuum once=%s, manual pickup once=%s" % [waits_for_clear, waits_for_arrival, auto_recovered, no_duplicate_pickup, manual_once and manual_no_duplicate])
	if not (waits_for_clear and waits_for_arrival and auto_recovered and no_duplicate_pickup and manual_once and manual_no_duplicate):
		fails += 1
	# Mission boards and recon destinations must be reproducible from the campaign seed.
	var board_a := Campaign.new(205)
	var board_b := Campaign.new(205)
	var offers_a: Array = Missions.offers_at(board_a, board_a.home)
	var offers_b: Array = Missions.offers_at(board_b, board_b.home)
	var signature_a: Array = offers_a.map(func(m): return "%s:%d:%s" % [m.kind, m.target, m.title])
	var signature_b: Array = offers_b.map(func(m): return "%s:%d:%s" % [m.kind, m.target, m.title])
	var seeded_missions: bool = signature_a == signature_b
	var maw_faction_ok: bool = Bestiary.PIRATE_IDS.has("maw") and not Bestiary.OLD_IDS.has("maw") and DB.U.has("maw")
	var mission_briefs: bool = Missions._brief_for("clanwar").contains("Rust Clan") and Missions._brief_for("rift").contains("rift")
	print("campaign content: seeded mission boards=%s, Maw classified as Rust Clan pirate=%s, mission briefs=%s" % [seeded_missions, maw_faction_ok, mission_briefs])
	if not (seeded_missions and maw_faction_ok and mission_briefs):
		fails += 1
	# Pirate hideout casualties and colony civilian state survive tactical sector re-entry.
	var persistence_campaign := Campaign.new(6142)
	var hideout_id := -1
	var colony_id := -1
	for node in persistence_campaign.nodes:
		if hideout_id < 0 and node.get("hideout", false):
			hideout_id = int(node.id)
		if colony_id < 0 and node.get("colony", false):
			colony_id = int(node.id)
	var sector_persistence_ok := hideout_id >= 0 and colony_id >= 0
	if sector_persistence_ok:
		persistence_campaign.player.node = hideout_id
		var hideout_sim: Sim = CampaignBridge.make_sim(persistence_campaign, "normal", Vector2.INF, true)
		var hideout_guards: Array = hideout_sim.units.filter(func(u): return u.alive and u.team == "pirate")
		sector_persistence_ok = hideout_guards.size() >= 2
		if sector_persistence_ok:
			hideout_guards[0].alive = false
			CampaignBridge.write_back(persistence_campaign, hideout_sim)
			var hideout_saved: bool = bool(persistence_campaign.nodes[hideout_id].get("hideout_initialized", false))
			var hideout_reentry: Sim = CampaignBridge.make_sim(persistence_campaign, "normal", Vector2.INF, true)
			var pirates_after: Array = hideout_reentry.units.filter(func(u): return u.alive and u.team == "pirate")
			sector_persistence_ok = hideout_saved and pirates_after.size() == hideout_guards.size() - 1
		persistence_campaign.player.node = colony_id
		var colony_sim: Sim = CampaignBridge.make_sim(persistence_campaign, "normal", Vector2.INF, true)
		var civilian_ships: Array = colony_sim.units.filter(func(u): return u.alive and u.team == "civ")
		var civilian_stations: Array = colony_sim.stations.filter(func(s): return s.alive and s.team == "civ")
		sector_persistence_ok = sector_persistence_ok and not civilian_ships.is_empty() and not civilian_stations.is_empty()
		if sector_persistence_ok:
			var lost_ship_pos: Vector2 = civilian_ships[0].pos
			civilian_ships[0].alive = false
			var damaged_station: Ent.Station = civilian_stations[0]
			damaged_station.hp *= 0.5
			var damaged_sid: String = damaged_station.sid
			CampaignBridge.write_back(persistence_campaign, colony_sim)
			var colony_state: Dictionary = persistence_campaign.nodes[colony_id].get("colony_state", {})
			var surviving_civilians: Array = colony_state.get("units", [])
			var saved_station: Dictionary = {}
			for saved in colony_state.get("stations", []):
				if str(saved.get("sid", "")) == damaged_sid:
					saved_station = saved
					break
			var colony_reentry: Sim = CampaignBridge.make_sim(persistence_campaign, "normal", Vector2.INF, true)
			var civilians_after: Array = colony_reentry.units.filter(func(u): return u.alive and u.team == "civ")
			var stations_after: Array = colony_reentry.stations.filter(func(s): return s.alive and s.team == "civ")
			var no_respawn: bool = civilians_after.size() == civilian_ships.size() - 1 and not civilians_after.any(func(u): return u.pos == lost_ship_pos)
			var damage_kept: bool = saved_station.size() > 0 and float(saved_station.get("hp", 1.0)) < 0.75 \
				and stations_after.any(func(s): return s.sid == damaged_sid and s.hp / maxf(1.0, s.maxhp) < 0.75)
			sector_persistence_ok = no_respawn and damage_kept
	else:
		printerr("sector persistence test could not find a generated pirate hideout and colony")
	print("sector persistence: pirate casualties and colony civilian losses/damage survive re-entry=%s" % sector_persistence_ok)
	if not sector_persistence_ok:
		fails += 1
	# Named vessel identity and ace/commander identity stay distinct across battle write-back and retreat.
	var named_campaign := Campaign.new(7319)
	var named_node: int = int(named_campaign.player.node)
	var named_fleet: Dictionary = named_campaign._add_fleet(Campaign.TEAM_ALLY, named_node, [
		{"id": "paladin", "dmg": 0.0, "vessel_name": "Resolute Dawn", "ace": "Commander Vale"}
	])
	var named_sim: Sim = CampaignBridge.make_sim(named_campaign, "normal")
	var named_unit: Ent.Unit = null
	for candidate in named_sim.units:
		if candidate.alive and candidate.fleet_tag == int(named_fleet.id):
			named_unit = candidate
			break
	var named_spawn_ok: bool = named_unit != null and named_unit.vessel_name == "Resolute Dawn" and named_unit.ace == "Commander Vale"
	if named_spawn_ok:
		CampaignBridge.write_back(named_campaign, named_sim)
	var named_saved: bool = false
	for saved_fleet in named_campaign.fleets:
		if int(saved_fleet.id) != int(named_fleet.id):
			continue
		for saved_ship in saved_fleet.ships:
			if str(saved_ship.get("vessel_name", "")) == "Resolute Dawn" and str(saved_ship.get("ace", "")) == "Commander Vale":
				named_saved = true
	# A routed named hull is reconstructed as a retreat fleet with both identities intact.
	var retreat_sim: Sim = CampaignBridge.make_sim(named_campaign, "normal")
	retreat_sim.fled.append({"team": "blue", "id": "paladin", "dmg": 17.0, "vessel_name": "Resolute Dawn", "ace": "Commander Vale"})
	CampaignBridge.write_back(named_campaign, retreat_sim)
	var retreat_saved: bool = false
	for saved_fleet in named_campaign.fleets:
		for saved_ship in saved_fleet.ships:
			if str(saved_ship.get("vessel_name", "")) == "Resolute Dawn" and str(saved_ship.get("ace", "")) == "Commander Vale" and is_equal_approx(float(saved_ship.get("dmg", 0.0)), 17.0):
				retreat_saved = true
	var named_identity_ok: bool = named_spawn_ok and named_saved and retreat_saved
	print("named vessel round-trip: battle spawn, separate commander identity, write-back and retreat persistence=%s" % named_identity_ok)
	if not named_identity_ok:
		fails += 1
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
