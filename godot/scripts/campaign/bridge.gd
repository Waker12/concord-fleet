class_name CampaignBridge
extends RefCounted
## Moves state between the Campaign (starmap, turns) and the live battle Sim of the node you are in.
## make_sim: build the node's battle (its structures, flagships, fleets, your captain and wingmen).
## write_back: what survived goes back into the campaign (ships, damage, structures, ownership, credits).
## sync: after a Wait turn, warp in arrivals / finished ships and add new structures without a reload.

static func make_cfg(camp: Campaign) -> Dictionary:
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
		"hideout": n.get("hideout", false), "phase": camp.phase(), "rift": n.get("rift", false), "width": camp.lane_w(n.id), "colony": n.get("colony", false), "blackboxes": Missions.boxes_for(camp, n.id)}

static func make_sim(camp: Campaign, diff: String, arrive := Vector2.INF) -> Sim:
	var n: Dictionary = camp.nodes[camp.player.node]
	camp.live = true
	var cfg := make_cfg(camp)
	if arrive != Vector2.INF:
		cfg["arrive"] = arrive
	cfg["convoy"] = Missions.convoy_for(camp, camp.player.node)
	var sim := Sim.new(diff, true, cfg)
	if n.kind == "derelict" and not n.get("derelict_cleared", false):
		sim.wrecks.append({"pos": Vector2(DB.CX, DB.H * 0.5), "key": "ship:paladin:blue",
			"s": 1.05, "rot": PI, "t": 9999.0, "size": "l", "derelict": true, "investigated": false})
	sim.credits = camp.credits
	sim.wing_free = camp.wing_free
	sim.salvage = camp.salvage
	sim.tech = camp.tech
	sim.ups.blue = camp.ups.duplicate()
	sim.ups.red = camp.enemy_ups.duplicate()
	if arrive != Vector2.INF:
		sim.warp_fleet_in(arrive, camp.player.wing)   # you jumped in: drop out of hyperspace at the chosen point
	else:
		sim.spawn_group("blue", camp.player.wing, 0.0, true, true)
	var allies: Array = []
	for f in camp.ships_at(Campaign.TEAM_ALLY, camp.player.node):
		if f.get("reserve_deploy", false):
			# This squadron has its own arrival marker, separate from the captain's fleet.
			sim.warp_group_at("blue", f.ships, f.get("reserve_drop_at", Vector2(DB.CX, DB.H * 0.45)))
			continue
		if f.get("mcv", false) or f.get("support", false) or f.has("req"):
			# a Concordia task group keeps its identity in battle (and deploys if this is where it was going)
			var us: Array = sim.spawn_group("blue", f.ships, DB.LINES.blue.start)
			for u in us:
				u.fleet_tag = f.id
				if Art.has("ship:%s:green" % u.ship):
					u.key = "ship:%s:green" % u.ship   # green accents: a computer-controlled task group
			if f.get("mcv", false) and f.path.is_empty() and sim.director != null:
				sim.director.mcv_here = true
			continue
		allies.append_array(f.ships)
	var foes: Array = []
	for f in camp.ships_at(Campaign.TEAM_ENEMY, camp.player.node):
		foes.append_array(f.ships)
	sim.spawn_group("blue", allies, DB.LINES.blue.start)
	sim.spawn_group("red", foes, DB.LINES.red.start)
	var raiders: Array = []
	for f in camp.ships_at(Campaign.TEAM_PIRATE, camp.player.node):
		raiders.append_array(f.ships)
	if not raiders.is_empty() and sim.director != null:
		sim.director.spawn_pirate_fleet(raiders)
	var olds: Array = []
	for f in camp.ships_at(Campaign.TEAM_OLD, camp.player.node):
		olds.append_array(f.ships)
	if not olds.is_empty() and sim.director != null:
		sim.director.spawn_old(olds)
	for u in sim.units:
		if u.team == "red" and u.ace != "" and u.ace == camp.nemesis:
			sim.comms.emit("nemesis", "red", u.ship, {"ace": u.ace})
			Audio.play("klaxon")
	# Classify the encounter from forces that actually exist in this strategic node.
	# The player ship and wing count as allied strength; stations/structures do not.
	var blue_force: Array = camp.player.wing.duplicate()
	if sim.captain != null:
		blue_force.append({"id": sim.captain.ship})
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
		var ff := camp._add_fleet(side, dest, [])
		var se := {"id": fe.id, "dmg": fe.dmg}
		if fe.ace != "":
			se["ace"] = fe.ace
		ff.ships = [se]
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
		if not u.alive or u.leave_t >= 0.0 or u.captain or u.convoy or (u.team == "pirate" and DB.ships.get(u.ship, {}).get("tier", "") != "P") or u.ship == "brood" or u.team == "civ":
			continue
		var e := {"id": u.ship, "dmg": _unit_dmg(u)}
		if u.ace != "" and u.ace != "Derelict":
			e["ace"] = u.ace
		if u.wing:
			e["slot"] = u.wslot
			if u.woff != Vector2.INF:
				e["off"] = [u.woff.x, u.woff.y]
		if u.team == "old":
			oldf.append(e)
		elif u.team == "pirate":
			raid.append(e)
		elif u.wing:
			camp.player.wing.append(e)
		elif u.fleet_tag >= 0:
			if not tagged.has(u.fleet_tag):
				tagged[u.fleet_tag] = []
			tagged[u.fleet_tag].append(e)
		elif u.team == "blue":
			ally.append(e)
		else:
			enemy.append(e)
	for w in sim.pending_warps:
		var we := {"id": w.ship.id, "dmg": float(w.ship.get("dmg", 0.0))}
		if w.team == "blue":
			ally.append(we)
		elif w.team == "red":
			enemy.append(we)
	# replace the node's fleets with what is actually there now, keeping where they were headed
	var keep := {}
	for f in camp.fleets:
		if f.node == n.id and not keep.has(f.team):
			keep[f.team] = {"goal": f.goal, "path": f.path.duplicate(), "garrison": f.garrison, "nemesis": f.get("nemesis", false)}
	for f in camp.fleets:
		if f.node == n.id and f.get("mcv", false):
			f.ships = tagged.get(f.id, [])
			if not f.ships.any(func(x): return x.id == "concordia"):
				f.erase("mcv")
				f.garrison = true
				f["keep"] = true
	camp.fleets = camp.fleets.filter(func(f): return f.node != n.id or f.get("mcv", false) or f.get("keep", false))
	for f in camp.fleets:
		f.erase("keep")
	for pair in [[Campaign.TEAM_ALLY, ally], [Campaign.TEAM_ENEMY, enemy], [Campaign.TEAM_PIRATE, raid], [Campaign.TEAM_OLD, oldf]]:
		if pair[1].is_empty():
			continue
		var f := camp._add_fleet(pair[0], n.id, [])
		f.ships = pair[1]
		var k: Dictionary = keep.get(pair[0], {})
		f.goal = k.get("goal", -1)
		f.path = k.get("path", [])
		f.garrison = k.get("garrison", true)
		if k.get("nemesis", false) or pair[1].any(func(x): return str(x.get("ace", "")) == camp.nemesis and camp.nemesis != ""):
			f["nemesis"] = true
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
	var want_wing := _count(camp.player.wing)
	var want_ally := {}
	var want_enemy := {}
	for f in camp.ships_at(Campaign.TEAM_ALLY, n.id):
		for k in _count(f.ships).keys():
			want_ally[k] = want_ally.get(k, 0) + _count(f.ships)[k]
	for f in camp.ships_at(Campaign.TEAM_ENEMY, n.id):
		for k in _count(f.ships).keys():
			want_enemy[k] = want_enemy.get(k, 0) + _count(f.ships)[k]
	for spec in [[want_wing, "blue", true, 0.0], [want_ally, "blue", false, DB.LINES.blue.start], [want_enemy, "red", false, DB.LINES.red.start]]:
		var want: Dictionary = spec[0]
		var have := {}
		var by_id := {}
		for u in sim.units:
			if u.alive and not u.captain and u.team == spec[1] and u.wing == spec[2]:
				have[u.ship] = have.get(u.ship, 0) + 1
				if not by_id.has(u.ship):
					by_id[u.ship] = []
				by_id[u.ship].append(u)
		var add: Array = []
		for k in want.keys():
			for i in maxi(0, want[k] - have.get(k, 0)):
				add.append({"id": k, "dmg": 0.0})
		if not add.is_empty():
			if spec[2]:
				sim.spawn_group(spec[1], add, spec[3], spec[2], true)
			else:
				sim.warp_group(spec[1], add)
		for k in have.keys():
			var extra: int = have[k] - want.get(k, 0)
			for i in maxi(0, extra):
				var u: Ent.Unit = by_id[k][i]
				sim.warp_out(u)   # jumped away this turn
	var have_p := sim.units.filter(func(u): return u.alive and u.team == "pirate").size()
	var want_p: Array = []
	for f in camp.ships_at(Campaign.TEAM_PIRATE, n.id):
		want_p.append_array(f.ships)
	if want_p.size() > have_p and sim.director != null:
		sim.director.spawn_pirate_fleet(want_p.slice(have_p))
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
