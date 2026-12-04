class_name CampaignBridge
extends RefCounted
## Moves state between the Campaign (starmap, turns) and the live battle Sim of the node you are in.
## make_sim: build the node's battle (its structures, flagships, fleets, your captain and wingmen).
## write_back: what survived goes back into the campaign (ships, damage, structures, ownership, credits).
## sync: after a Wait turn, warp in arrivals / finished ships and add new structures without a reload.

static func make_cfg(camp: Campaign, peaceful_opening := false) -> Dictionary:
	var n: Dictionary = camp.nodes[camp.player.node]
	var blue: Array = []
	var red: Array = []
	var red_flag := false
	var red_flag_hp := 1.0
	for s in n.structs:
		var side: String = s.get("team", n.owner)
		var frac: float = s.hp / float(Campaign.S_HP.get(s.id, 400))
		if s.id == "flagship":
			red_flag = n.owner == Campaign.TEAM_ENEMY
			red_flag_hp = frac
			continue
		if not DB.stations.has(s.id):
			continue
		if side == Campaign.TEAM_ENEMY:
			red.append({"id": s.id, "frac": frac})
		else:
			blue.append({"id": s.id, "frac": frac})
	return {"blue": blue, "red": red, "blue_flag": n.kind == "home" and n.owner == Campaign.TEAM_ALLY, "red_flag": red_flag,
		"red_flag_hp": red_flag_hp, "cap_hp": camp.player.hp / Campaign.CAPTAIN_HP, "node": n.id, "lane": camp.lane(n.id), "eng": camp.eng, "hazard": n.get("hazard", ""),
		"hideout": n.get("hideout", false) and not n.get("hideout_initialized", false), "colony_state": n.get("colony_state", {}).duplicate(true), "phase": camp.phase(), "rift": n.get("rift", false), "width": camp.lane_w(n.id), "colony": n.get("colony", false), "blackboxes": Missions.boxes_for(camp, n.id),
		# Keep the director active after the tutorial, but delay its first event.
		"director_delay": 105.0 if peaceful_opening else 30.0, "strategic_campaign": true}

## Stable tactical drop zones for persistent campaign fleets; seed by sector and fleet ID so reloads preserve placement.
static func _fleet_drop_point(sim: Sim, node_id: int, fleet: Dictionary, team: String, reserved_arrival := Vector2.INF) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = (node_id + 1) * 65537 + int(fleet.get("id", 0)) * 8191 + (173 if team == "blue" else 379)
	var best := Vector2(DB.CX, DB.H * 0.5)
	var best_score := -INF
	for attempt in 36:
		var p := Vector2(rng.randf_range(DB.W * 0.16, DB.W * 0.84), rng.randf_range(DB.H * 0.16, DB.H * 0.84))
		var score := INF
		for st in sim.stations:
			if st.alive:
				score = minf(score, p.distance_to(st.pos) - sim.footprint(st.sid) - 180.0)
		for side in ["blue", "red"]:
			var flag: Ent.Flag = sim.flag[side]
			if flag.alive:
				score = minf(score, p.distance_to(flag.pos) - flag.rad - 180.0)
		for u in sim.units:
			if u.alive:
				score = minf(score, p.distance_to(u.pos) - 260.0)
		if reserved_arrival != Vector2.INF:
			score = minf(score, p.distance_to(reserved_arrival) - 360.0)
		if score > best_score:
			best = p
			best_score = score
		if score >= 0.0:
			return p
	return best

static func make_sim(camp: Campaign, diff: String, arrive := Vector2.INF, peaceful_opening := false) -> Sim:
	camp.live = true
	var n: Dictionary = camp.nodes[camp.player.node]
	var cfg := make_cfg(camp, peaceful_opening)
	if arrive != Vector2.INF:
		cfg["arrive"] = arrive
	cfg["convoy"] = Missions.convoy_for(camp, camp.player.node)
	var sim := Sim.new(diff, true, cfg)
	if n.kind == "derelict" and not n.get("derelict_cleared", false):
		sim.wrecks.append({"pos": Vector2(DB.CX, DB.H * 0.5), "key": "ship:paladin:blue",
			"s": 1.05, "rot": PI, "t": 9999.0, "size": "l", "derelict": true, "investigated": false})
	# Keep the director alive for normal campaign systems, but postpone its first
	# surprise during the tutorial handoff so Earth has a genuinely quiet opening.
	if sim.director != null:
		sim.director.next_t = float(cfg.get("director_delay", sim.director.next_t))
	sim.credits = camp.credits
	sim.wing_free = camp.wing_free
	sim.salvage = camp.salvage
	sim.tech = camp.tech
	sim.ups.blue = camp.ups.duplicate()
	# Fleet Logistics is a campaign-wide unlock. Reapply its fleet-cap bonus
	# whenever a new sector battle is created, not just in the battle where it was researched.
	if camp.ups.has("logistics"):
		sim.cap.blue += 3
	sim.ups.red = camp.enemy_ups.duplicate()
	if arrive != Vector2.INF:
		sim.warp_fleet_in(arrive, camp.player.wing)   # you jumped in: drop out of hyperspace at the chosen point
	else:
		sim.spawn_group("blue", camp.player.wing, 0.0, true, true)
	for f in camp.ships_at(Campaign.TEAM_ALLY, camp.player.node):
		if f.get("status", "") == "assembling":
			continue
		var us: Array
		if f.get("reserve_deploy", false):
			var drop: Vector2 = f.get("reserve_drop_at", Vector2(DB.CX, DB.H * 0.45))
			us = sim.warp_group_at("blue", f.ships, drop, int(f.id))
		else:
			var blue_drop := _fleet_drop_point(sim, n.id, f, "blue", arrive)
			us = sim.warp_group_at("blue", f.ships, blue_drop, int(f.id))
		for u in us:
			u.fleet_tag = f.id
			if (f.get("mcv", false) or f.get("support", false) or f.has("req")) and Art.has("ship:%s:green" % u.ship):
				u.key = "ship:%s:green" % u.ship
		if f.get("mcv", false) and f.path.is_empty() and sim.director != null:
			sim.director.mcv_here = true
	# Enemy units are present only when their strategic fleet reaches this node.
	if not peaceful_opening:
		for f in camp.ships_at(Campaign.TEAM_ENEMY, camp.player.node):
			if f.get("status", "") == "assembling":
				continue
			var red_drop := _fleet_drop_point(sim, n.id, f, "red", arrive)
			var us: Array = sim.warp_group_at("red", f.ships, red_drop, int(f.id))
			for u in us:
				u.fleet_tag = f.id
	if sim.director != null:
		for f in camp.ships_at(Campaign.TEAM_PIRATE, camp.player.node):
			if f.get("status", "") != "assembling":
				sim.director.spawn_pirate_fleet(f.ships, f.id)
		for f in camp.ships_at(Campaign.TEAM_OLD, camp.player.node):
			if f.get("status", "") != "assembling":
				sim.director.spawn_old(f.ships, f.id)
	var has_enemy_force: bool = sim.units.any(func(u): return u.alive and sim.hostile("blue", u.team)) or sim.structures_left("red") > 0
	var has_blue_force: bool = sim.captain != null or sim.stations.any(func(st): return st.alive and st.team == "blue")
	if has_enemy_force and has_blue_force:
		for f in camp.fleets:
			if f.node == camp.player.node and [Campaign.TEAM_ALLY, Campaign.TEAM_ENEMY].has(f.team):
				f.status = "engaged"
	for u in sim.units:
		if u.team == "red" and u.ace != "" and u.ace == camp.nemesis:
			sim.comms.emit("nemesis", "red", u.ship, {"ace": u.ace})
			Audio.play("klaxon")
	var blue_force: Array = camp.player.wing.duplicate(true)
	if sim.captain != null:
		blue_force.append({"id": sim.captain.ship})
	elif sim.use_captain:
		blue_force.append({"id": "falchion"})
	for f in camp.ships_at(Campaign.TEAM_ALLY, camp.player.node):
		blue_force.append_array(f.ships)
	var red_force: Array = []
	for f in camp.ships_at(Campaign.TEAM_ENEMY, camp.player.node):
		red_force.append_array(f.ships)
	sim.campaign_blue_points = camp.fleet_points(blue_force)
	sim.campaign_red_points = camp.fleet_points(red_force)
	sim.campaign_engagement = camp.engagement_type(blue_force, red_force)
	sim.stance = "push"
	return sim

static func _unit_dmg(u: Ent.Unit) -> float:
	return Campaign.ship_hp(u.ship) * (1.0 - u.hp / maxf(1.0, u.maxhp))

static func write_back(camp: Campaign, sim: Sim) -> void:
	var n: Dictionary = camp.nodes[camp.player.node]
	if n.get("hideout", false):
		n["hideout_initialized"] = true
	camp.credits = int(sim.credits)
	camp.salvage = sim.salvage
	camp.tech = sim.tech
	camp.ups = sim.ups.blue.duplicate()
	for mid in sim.found:   # salvaged modules go to the cargo hold (sold for scrap when it is full)
		if camp.eng.cargo.size() < Engineering.cargo_cap(camp.eng):
			camp.eng.cargo.append(mid)
			camp._log("Salvaged a %s." % Engineering.MODULES[mid].name)
		else:
			sim.salvage += int(Engineering.MODULES[mid].price / 2)
			camp.salvage = sim.salvage
	sim.found = []
	# routed ships regroup in a neighbouring sector (their own side's if possible)
	for fe in sim.fled:
		if fe.team == "pirate":
			continue
		var side: String = Campaign.TEAM_ALLY if fe.team == "blue" else Campaign.TEAM_ENEMY
		var dest: int = n.links[0]
		for l in n.links:
			if camp.nodes[l].owner == side:
				dest = l
				break
		var ff := camp._add_fleet(side, n.id, [])
		var se := {"id": fe.id, "dmg": fe.dmg}
		if str(fe.get("vessel_name", "")) != "":
			se["vessel_name"] = fe.vessel_name
		if fe.ace != "":
			se["ace"] = fe.ace
		ff.ships = [se]
		camp._stage_fleet(ff, dest, "retreat")
		camp._log("%s retreats from %s toward %s." % [DB.ships[fe.id].name, n.name, camp.nodes[dest].name])
	sim.fled = []
	live_update(camp, sim)
	if sim.captain != null and sim.captain.alive:
		camp.player.hp = Campaign.CAPTAIN_HP * sim.captain.hp / maxf(1.0, sim.captain.maxhp)
	camp.player.wing = []
	var ally: Array = []
	var enemy: Array = []
	var tagged := {}
	var raid: Array = []
	var oldf: Array = []
	for u in sim.units:
		if not u.alive or u.leave_t >= 0.0 or u.captain or u.convoy  or u.ship == "brood" or u.team == "civ":
			continue
		var e := {"id": u.ship, "dmg": _unit_dmg(u)}
		if u.vessel_name != "":
			e["vessel_name"] = u.vessel_name
		if u.ace != "" and u.ace != "Derelict":
			e["ace"] = u.ace
		if u.wing:
			e["slot"] = u.wslot
			if u.woff != Vector2.INF:
				e["off"] = [u.woff.x, u.woff.y]
		if u.wing:
			camp.player.wing.append(e)
		elif u.fleet_tag >= 0:
			if not tagged.has(u.fleet_tag):
				tagged[u.fleet_tag] = []
			tagged[u.fleet_tag].append(e)
		elif u.team == "old":
			oldf.append(e)
		elif u.team == "pirate":
			raid.append(e)
		elif u.team == "blue":
			ally.append(e)
		else:
			enemy.append(e)
	for w in sim.pending_warps:
		var we := {"id": w.ship.id, "dmg": float(w.ship.get("dmg", 0.0))}
		if str(w.ship.get("vessel_name", "")) != "":
			we["vessel_name"] = w.ship.vessel_name
		var tag: int = int(w.get("tag", -1))
		if tag >= 0:
			if not tagged.has(tag):
				tagged[tag] = []
			tagged[tag].append(we)
		elif w.team == "blue":
			ally.append(we)
		elif w.team == "red":
			enemy.append(we)
	# Update the original fleet records in place. This preserves their objectives,
	# routes, doctrines and intelligence while carrying actual battle losses forward.
	var retained: Array = []
	for f in camp.fleets:
		if f.node != n.id or f.get("status", "") == "assembling":
			retained.append(f)
			continue
		f.ships = tagged.get(f.id, [])
		if f.get("mcv", false) and not f.ships.any(func(x): return x.id == "concordia"):
			f.erase("mcv")
			f.garrison = true
			f.status = "holding"
			f.doctrine = "garrison"
		if not f.ships.is_empty():
			retained.append(f)
	camp.fleets = retained
	# Truly untagged ships (e.g. a scripted local unit) remain supported as fallback fleets.
	for pair in [[Campaign.TEAM_ALLY, ally], [Campaign.TEAM_ENEMY, enemy], [Campaign.TEAM_PIRATE, raid], [Campaign.TEAM_OLD, oldf]]:
		if pair[1].is_empty():
			continue
		var fallback := camp._add_fleet(pair[0], n.id, [])
		fallback.ships = pair[1]
		fallback.status = "engaged"
	# Persist colony civilians and structures as tactical state; they are not campaign fleets.
	if n.get("colony", false):
		var colony_state := {"persisted": true, "units": [], "stations": [], "threat": false, "saved": sim.colony_saved}
		if sim.director != null:
			colony_state.threat = sim.director.colony_threat
		for u in sim.units:
			if u.team == "civ" and u.alive:
				colony_state.units.append({"id": u.ship, "pos": u.pos, "rot": u.rot,
					"hp": u.hp / maxf(1.0, u.maxhp), "sh": u.sh / maxf(1.0, u.maxsh)})
		for st in sim.stations:
			if st.team == "civ" and st.alive:
				colony_state.stations.append({"slot": st.slot_id, "sid": st.sid, "pos": st.pos,
					"hp": st.hp / maxf(1.0, st.maxhp)})
		n["colony_state"] = colony_state
	# structures and ownership
	var blue_s: Array = []
	var red_s: Array = []
	for st in sim.stations:
		if not st.alive:
			continue
		var e2 := {"id": st.sid, "hp": float(Campaign.S_HP.get(st.sid, 400)) * st.hp / maxf(1.0, st.maxhp)}
		if st.team == "blue":
			blue_s.append(e2)
		else:
			red_s.append(e2)
	if sim.flag.red.alive:
		red_s.push_front({"id": "flagship", "hp": float(Campaign.S_HP.flagship) * sim.flag.red.hp / sim.flag.red.maxhp})
	for e3 in red_s:
		e3["team"] = Campaign.TEAM_ENEMY
	for e3 in blue_s:
		e3["team"] = Campaign.TEAM_ALLY
	if not red_s.is_empty():
		# the enemy still holds it; structures you built here stand as a forward base
		n.owner = Campaign.TEAM_ENEMY
		n.structs = red_s + blue_s
	elif not blue_s.is_empty() or sim.flag.blue.alive:
		n.owner = Campaign.TEAM_ALLY
		n.structs = blue_s
	else:
		if n.owner != "neutral":
			camp._log("%s lies in ruins." % n.name)
		n.owner = "neutral"
		n.structs = []
	if n.kind == "home" and not sim.flag.blue.alive and blue_s.is_empty():
		n.owner = Campaign.TEAM_ENEMY if not enemy.is_empty() else "neutral"

## Live battle -> campaign, safe to call every second: hideout boss, black boxes, aces, convoy, missions.
static func live_update(camp: Campaign, sim: Sim) -> void:
	var n: Dictionary = camp.nodes[camp.player.node]
	if sim.colony_saved and not n.get("saved_turn", -1) == camp.turn:
		n["saved_turn"] = camp.turn
		camp.salvage += 150
		sim.salvage += 150
		camp.rp += 1
		camp._log("The colony at %s thanks you: +150 salvage, +1 research point." % n.name)
	if sim.rift_closed and n.get("rift", false):
		n.rift = false
		n.kind = "empty"
		camp._log("The terror rift at %s is closed." % n.name)
	if sim.stations.any(func(s): return s.alive and s.team == "blue" and s.sid == "citadel") and not camp.side_structs(n, Campaign.TEAM_ALLY).any(func(s): return s.id == "citadel"):
		n.owner = Campaign.TEAM_ALLY
		n.structs.append({"id": "citadel", "hp": float(Campaign.S_HP.citadel), "team": Campaign.TEAM_ALLY})
		camp._log("Citadel deployed at %s: the sector is ours." % n.name)
		camp.expansion_done()
	if sim.maw_killed and n.get("hideout", false):
		n.hideout = false
		camp._log("The clan hideout at %s is broken." % n.name)
	if sim.blackboxes > 0:
		Missions.add_boxes(camp, n.id, sim.blackboxes)
		sim.blackboxes = 0
	for a in sim.aces_down:
		if not camp.aces_killed.has(a):
			camp.aces_killed.append(a)
	sim.aces_down = []
	if sim.convoy_in > 0 or sim.convoy_lost > 0:
		Missions.convoy_result(camp, n.id, sim.convoy_in, sim.convoy_lost)
		sim.convoy_in = 0
		sim.convoy_lost = 0
	Missions.check(camp, sim)

static func _count(list: Array) -> Dictionary:
	var c := {}
	for e in list:
		c[e.id] = c.get(e.id, 0) + 1
	return c

## After a Wait turn the player stays: warp in what arrived or finished, remove what left, add new structures.
static func sync(camp: Campaign, sim: Sim) -> void:
	var n: Dictionary = camp.nodes[camp.player.node]
	sim.credits = camp.credits
	sim.salvage = camp.salvage
	sim.tech = camp.tech
	if sim.captain != null and sim.captain.alive:
		sim.captain.hp = maxf(sim.captain.hp, sim.captain.maxhp * camp.player.hp / Campaign.CAPTAIN_HP)

	# Reconcile player wingmen separately from independent strategic fleets.
	var want_wing := _count(camp.player.wing)
	var have_wing := {}
	var wing_by_id := {}
	for u in sim.units:
		if u.alive and not u.captain and u.team == "blue" and u.wing:
			have_wing[u.ship] = have_wing.get(u.ship, 0) + 1
			if not wing_by_id.has(u.ship):
				wing_by_id[u.ship] = []
			wing_by_id[u.ship].append(u)
	var add_wing: Array = []
	for sid in want_wing.keys():
		for i in maxi(0, want_wing[sid] - have_wing.get(sid, 0)):
			add_wing.append({"id": sid, "dmg": 0.0})
	if not add_wing.is_empty():
		sim.spawn_group("blue", add_wing, 0.0, true, true)
	for sid in have_wing.keys():
		for i in maxi(0, have_wing[sid] - want_wing.get(sid, 0)):
			sim.warp_out(wing_by_id[sid][i])

	# Any fleet that moved off this node is withdrawn from the live tactical sector.
	var local_ids: Array = []
	for f in camp.fleets:
		if f.node == n.id:
			local_ids.append(f.id)
	for u in sim.units:
		if u.alive and not u.wing and u.fleet_tag >= 0 and not local_ids.has(u.fleet_tag):
			sim.warp_out(u)
	# A fleet may already have a pending warp animation when a strategic turn completes.
	# Keep it if its fleet is still here, and count it below to avoid double-spawning it.
	sim.pending_warps = sim.pending_warps.filter(func(w):
		var tag: int = int(w.get("tag", -1))
		return tag < 0 or local_ids.has(tag))

	# Match every fleet by its stable campaign ID; never merge armies just because
	# they share a faction or happen to contain the same hull types.
	for f in camp.fleets:
		if f.node != n.id or f.get("status", "") == "assembling":
			continue
		var want := _count(f.ships)
		var have := {}
		var by_ship := {}
		var side := "blue" if f.team == Campaign.TEAM_ALLY else ("red" if f.team == Campaign.TEAM_ENEMY else "")
		if side != "":
			for u in sim.units:
				if u.alive and not u.captain and not u.wing and u.team == side and u.fleet_tag == f.id:
					have[u.ship] = have.get(u.ship, 0) + 1
					if not by_ship.has(u.ship):
						by_ship[u.ship] = []
					by_ship[u.ship].append(u)
		elif f.team == Campaign.TEAM_PIRATE:
			for u in sim.units:
				if u.alive and u.team == "pirate" and u.fleet_tag == f.id:
					have[u.ship] = have.get(u.ship, 0) + 1
					if not by_ship.has(u.ship):
						by_ship[u.ship] = []
					by_ship[u.ship].append(u)
		elif f.team == Campaign.TEAM_OLD:
			for u in sim.units:
				if u.alive and u.team == "old" and u.fleet_tag == f.id:
					have[u.ship] = have.get(u.ship, 0) + 1
					if not by_ship.has(u.ship):
						by_ship[u.ship] = []
					by_ship[u.ship].append(u)
		for w in sim.pending_warps:
			if int(w.get("tag", -1)) == f.id:
				var pending_id: String = w.ship.id
				have[pending_id] = have.get(pending_id, 0) + 1
		var additions: Array = []
		for sid in want.keys():
			for i in maxi(0, want[sid] - have.get(sid, 0)):
				additions.append({"id": sid, "dmg": 0.0})
		if not additions.is_empty():
			if side != "":
				sim.warp_group(side, additions, "", f.id)
			elif f.team == Campaign.TEAM_PIRATE and sim.director != null:
				sim.director.spawn_pirate_fleet(additions, f.id)
			elif f.team == Campaign.TEAM_OLD and sim.director != null:
				sim.director.spawn_old(additions, f.id)
		for sid in have.keys():
			for i in maxi(0, have[sid] - want.get(sid, 0)):
				sim.warp_out(by_ship[sid][i])

	# structures the campaign added here (e.g. allied fortification)
	var team := "blue" if n.owner == Campaign.TEAM_ALLY else "red"
	var have_s := 0
	for st in sim.stations:
		if st.team == team and st.alive:
			have_s += 1
	var want_s: Array = camp.side_structs(n, n.owner).filter(func(s): return s.id != "flagship" and DB.stations.has(s.id))
	for i in range(have_s, mini(want_s.size(), Sim.CAMP_SLOTS.size())):
		sim.add_station(team, "c%d" % i, want_s[i].id, sim._default_ship(want_s[i].id), 0.0, sim.slot_pos(team, Sim.CAMP_SLOTS[i]))
	sim.units = sim.units.filter(func(u): return u.alive)
	sim._cache.clear()
