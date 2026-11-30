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
	# sector size: base sectors are siege lanes, open space is a small arena
	var zc := Campaign.new(3)
	var arena := -1
	for n in zc.nodes:
		if n.structs.is_empty():
			arena = n.id
			break
	var lanes_ok: bool = zc.lane(zc.home) == Campaign.LANE_SIEGE and arena >= 0 and zc.lane(arena) == Campaign.LANE_ARENA
	var patrols := 0
	for n in zc.nodes:
		if n.owner == "neutral" and zc.hostile_at(n.id) > 0:
			patrols += 1
	print("lane check: home %.0f, open sector %.0f, enemy patrols in open space %d" % [zc.lane(zc.home), zc.lane(arena), patrols])
	if not lanes_ok:
		fails += 1
	# distress: an allied fleet next door warps straight into formation; one call per turn
	var dc := Campaign.new(4)
	var nb: int = dc.nodes[dc.home].links[0]
	dc._add_fleet(Campaign.TEAM_ALLY, nb, ["vanguard", "lancer", "aegis"])
	var ds: Sim = CampaignBridge.make_sim(dc, "normal")
	var old: Array = ds.units.filter(func(u): return u.team == "blue" and not u.captain and not u.wing)
	var before: int = old.size()
	var res: Dictionary = dc.distress()
	for ships in res.ally:
		ds.spawn_group("blue", ships, DB.LINES.blue.start, false, true)
	var fresh: Array = ds.units.filter(func(u): return u.team == "blue" and not u.captain and not u.wing)
	var off := 0.0
	for u in fresh:
		if old.has(u):
			continue
		off = maxf(off, u.pos.distance_to(u.slot))
	var again: bool = dc.distress().is_empty()
	print("distress check: allied ships %d -> %d, worst offset from formation slot %.0f px, second call blocked=%s" % [before, fresh.size(), off, again])
	if fresh.size() < before + 3 or off > 1.0 or not again:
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
		var nu: Ent.Unit = rs.units[before_n]
		if m == "behind" and nu.pos.y < rs.F.blue.ay:
			far_ok = false   # red "behind" = behind the blue line (larger y)
	var mc := Campaign.new(8)
	var nb2: int = mc.nodes[mc.home].links[0]
	mc._add_fleet(Campaign.TEAM_ENEMY, nb2, ["wasp", "lancer"])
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
	var hsh: float = hs.captain.sh
	for i in 30 * 5:
		hs.update(1.0 / 30.0)
	var flare_ok: bool = hs.director.flare_hit.has(hs.captain.id)
	print("morale/hazard check: routed ace carried to a neighbour=%s, flare hit your ship=%s (shield was %.0f)" % [carried, flare_ok, hsh])
	if not carried or not flare_ok:
		fails += 1
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
