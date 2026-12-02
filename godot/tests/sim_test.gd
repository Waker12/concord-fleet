extends Node
## Headless simulation test: fast-forwards full battles and fails loudly on script errors or a
## stalled game. Run: godot --headless --path . tests/sim_test.tscn
func _ready() -> void:
	var fails := 0
	# Every game script must compile (the headless sims never load the UI scripts on their own).
	for path in ["res://scripts/main.gd", "res://scripts/ui/hud.gd", "res://scripts/ui/menus.gd", "res://scripts/ui/minimap.gd", "res://scripts/ui/ui.gd", "res://scripts/game/world.gd", "res://scripts/game/fx.gd", "res://scripts/game/sim.gd", "res://scripts/art/painter.gd", "res://scripts/art/art.gd", "res://scripts/campaign/campaign.gd", "res://scripts/campaign/starmap.gd", "res://scripts/campaign/bridge.gd", "res://scripts/campaign/transit.gd", "res://scripts/campaign/engineering.gd", "res://scripts/campaign/missions.gd", "res://scripts/game/director.gd", "res://scripts/ui/glyph.gd", "res://scripts/ui/comms.gd"]:
		var sc = load(path)
		if sc == null or not sc.can_instantiate():
			printerr("script failed to compile: " + path)
			fails += 1
	# A parse error in an autoload doesn't stop the run, so check every autoload actually loaded.
	for a in ["DB", "Settings", "Audio", "Art"]:
		var n := get_node_or_null("/root/" + a)
		if n == null or n.get_script() == null:
			printerr("autoload %s failed to load" % a)
			fails += 1
	for diff in ["easy", "normal", "hard"]:
		var sim := Sim.new(diff)
		var over := [""]
		sim.game_over.connect(func(w): over[0] = w)
		var peak := 0
		var types := {}
		var dt := 1.0 / 30.0
		var steps := 0
		while steps < 30 * 600 and over[0] == "":
			sim.update(dt)
			steps += 1
			peak = maxi(peak, sim.units.size())
			for u in sim.units: types[u.ship] = true
			# a scripted player: research, build a lab + outpost, warp a capital, switch stance
			if steps == 30 * 5: sim.buy_research("lancer_cap")
			if steps == 30 * 20:
				var p := sim.find_spot("blue", "lab", sim.flag.blue.pos + Vector2(0, -150))
				if sim.try_build("lab", "", 250, p) != "": push_warning("lab placement failed")
			if steps == 30 * 30:
				var p := sim.find_spot("blue", "outpost", sim.flag.blue.pos + Vector2(0, -330))
				sim.try_build("outpost", "", 250, p)
			if steps == 30 * 110:
				sim.credits += 3000
				sim.buy_warp("wraith")
				var gp := sim.find_spot("blue", "gantry", sim.flag.blue.pos + Vector2(0, -200))
				var gm := sim.try_build("gantry", "minotaur", 2000, gp)
				if gm != "": push_warning("gantry placement failed: " + gm)
			if steps == 30 * 150:
				for s2 in sim.stations:
					if s2.team == "blue" and s2.sid == "heavydock":
						sim.credits += 60
						sim.retool(s2, "bombard")
						break
			if steps == 30 * 200: sim.stance = "hold"
			if steps == 30 * 260: sim.stance = "push"
		for i in 30 * 4: sim.update(dt)
		print("%-6s t=%5.0fs wave=%2d winner=%-4s units now=%d peak=%d fx(bolts=%d parts=%d) kills=%d lost=%d structs blue=%d red=%d flags=%s/%s ships=%s" % [diff, sim.t, sim.wave, sim.over if sim.over != "" else "-", sim.units.size(), peak, sim.fx.bolts.size(), sim.fx.parts.size(), sim.stats.kills, sim.stats.lost, sim.structures_left("blue"), sim.structures_left("red"), sim.flag.blue.alive, sim.flag.red.alive, ",".join(types.keys())])
		if peak < 8: fails += 1
	# win condition: killing the flagship alone must not end the match; levelling every structure must
	var ws := Sim.new("normal")
	var res := [""]
	ws.game_over.connect(func(w): res[0] = w)
	ws.update(1.0 / 30.0)
	ws.flag.red.sh = 0.0
	ws.damage(ws.flag.red, 1e9, "kinetic", ws.flag.red.pos)
	if ws.flag.red.alive:
		printerr("win check: flagship did not die")
		fails += 1
	if ws.over != "":
		printerr("win check: match ended with enemy structures still standing")
		fails += 1
	for st in ws.stations.filter(func(s): return s.team == "red"):
		st.sh = 0.0
		ws.damage(st, 1e9, "kinetic", st.pos)
	if ws.over != "blue":
		printerr("win check: levelling every structure did not win (over=%s)" % ws.over)
		fails += 1
	else:
		print("win check: flagship + all structures -> blue wins")
	# siege bonus: a Bombard hits a station harder than a ship
	var ss := Sim.new("normal")
	var b: Ent.Unit = ss.spawn("blue", "bombard", Vector2(260, 900), 0.0)[0]
	var st0: Ent.Station = ss.stations.filter(func(s): return s.team == "red" and s.sid == "lightdock")[0]
	st0.sh = 0.0
	var h0: float = st0.hp
	ss.damage(st0, 100.0, "kinetic", st0.pos, "m", b)
	var e: Ent.Unit = ss.spawn("red", "vanguard", Vector2(260, 700), PI)[0]
	e.sh = 0.0
	var h1: float = e.hp
	ss.damage(e, 100.0, "kinetic", e.pos, "m", b)
	print("siege check: 100 dmg -> station %.0f, ship %.0f" % [h0 - st0.hp, h1 - e.hp])
	if h0 - st0.hp <= (h1 - e.hp) * 2.0:
		fails += 1
	# relays: a lone blue ship captures the middle relay; a red ship then reverts it to neutral
	var rs := Sim.new("normal")
	var mid: Dictionary = rs.relays[0]
	var bu: Ent.Unit = rs.spawn("blue", "vanguard", mid.pos, 0.0)[0]
	for i in 30 * 18:
		bu.pos = mid.pos
		rs._update_relays(1.0 / 30.0)
	var cap_ok: bool = mid.owner == "blue" and rs.cap_of("blue") == rs.cap.blue + 1
	bu.alive = false
	rs.units.erase(bu)
	var ru: Ent.Unit = rs.spawn("red", "vanguard", mid.pos, PI)[0]
	for i in 30 * 11:
		ru.pos = mid.pos
		rs._update_relays(1.0 / 30.0)
	print("relay check: captured=%s, reverted owner='%s' prog=%.2f" % [cap_ok, mid.owner, mid.prog])
	if not cap_ok or mid.owner != "":
		fails += 1
	# new attacks: each attacker vs a lone Paladin, 12 s, report damage dealt
	for spec in [["falchion", "photon torpedo + battery"], ["condor", "bombers + flak"], ["warden", "beam laser"]]:
		var ws2 := Sim.new("normal")
		var atk: Ent.Unit = ws2.spawn("blue", spec[0], Vector2(260, 1000), 0.0)[0]
		var tgt: Ent.Unit = ws2.spawn("red", "paladin", Vector2(260, 840), PI)[0]
		for k in atk.cds.size():
			atk.cds[k] = 0.5 + k * 0.3
		var h_0: float = tgt.hp + tgt.sh
		for i in 30 * 12:
			atk.pos = Vector2(260, 1000)
			atk.vel = Vector2.ZERO
			tgt.pos = Vector2(260, 840)
			for k in tgt.cds.size():
				tgt.cds[k] = 99.0
			tgt.vel = Vector2.ZERO
			ws2.update(1.0 / 30.0)
			if not tgt.alive:
				break
		var dealt: float = h_0 - (tgt.hp + tgt.sh if tgt.alive else 0.0)
		print("weapon check: %s (%s) dealt %.0f to a Paladin in 12 s, attacker alive=%s" % [spec[0], spec[1], dealt, atk.alive])
		if dealt < 60.0:
			fails += 1
	# research mods: Paladin Reactive Armor gives +30% hull to new ships
	var rs2 := Sim.new("normal")
	rs2.ups.blue["paladin_armor"] = true
	var pa: Ent.Unit = rs2.spawn("blue", "paladin", Vector2(260, 1200), 0.0)[0]
	print("research check: armored Paladin hull %.0f (base %.0f)" % [pa.maxhp, DB.U.paladin.hp])
	if absf(pa.maxhp - DB.U.paladin.hp * 1.3) > 1.0:
		fails += 1
	for sid in ["auger", "bombard", "breacher", "anvil"]:
		var ss2 := Sim.new("normal")
		var su: Ent.Unit = ss2.spawn("blue", sid, Vector2(260, 1100), 0.0)[0]
		var decoy: Ent.Unit = ss2.spawn("red", "vanguard", Vector2(230, 1000), PI)[0]
		var st2: Ent.Station = ss2.stations.filter(func(s): return s.team == "red" and s.sid == "lightdock")[0]
		if sid == "auger":
			# The Auger is a point-blank breaching-drill platform. Keep it inside both
			# its short acquisition radius and the drill contact envelope during this test.
			su.pos = st2.pos + Vector2(0, su.rad + st2.rad + 8.0)
			ss2.F.blue.ay = st2.pos.y + 120.0  # front line has reached the base
		var s0: float = st2.hp + st2.sh
		var d0: float = decoy.hp + decoy.sh
		for i in 30 * 25:
			decoy.pos = Vector2(230, 1000)
			decoy.vel = Vector2.ZERO
			for k in decoy.cds.size():
				decoy.cds[k] = 99.0
			if sid != "auger":
				su.pos = st2.pos + Vector2(0, su.def.rng * 0.8)
			su.vel = Vector2.ZERO if sid != "auger" else su.vel
			ss2.units = ss2.units.filter(func(x): return x == su or x == decoy)
			ss2.drones.clear()
			if sid == "auger":
				ss2.F.blue.ay = st2.pos.y + 120.0
			ss2.update(1.0 / 30.0)
		var sd: float = s0 - (st2.hp + st2.sh if st2.alive else 0.0)
		var dd: float = d0 - (decoy.hp + decoy.sh)
		print("siege type check: %s structure dmg %.0f, ship dmg %.0f" % [sid, sd, dd])
		if sd < 150.0 or dd > 0.0:
			fails += 1
	# captain: follows a move order, Overdrive works, respawns after being destroyed
	var cs := Sim.new("normal")
	var c0: Ent.Unit = cs.captain
	var start: Vector2 = c0.pos
	cs.order_move(start + Vector2(-120, -260))
	for i in 30 * 12:
		cs.update(1.0 / 30.0)
	var moved: float = c0.pos.distance_to(start + Vector2(-120, -260))
	var od_ok: bool = cs.overdrive() and c0.od_t > 0.0 and not cs.overdrive()
	c0.sh = 0.0
	cs.damage(c0, 1e9, "kinetic", c0.pos)
	cs.update(1.0 / 30.0)
	var dead_ends: bool = cs.over == "red" and cs.lost_by == "captain"
	print("captain check: %.0f px from its order after 12 s, overdrive=%s, death ends the run=%s" % [moved, od_ok, dead_ends])
	if moved > 40.0 or not od_ok or not dead_ends:
		fails += 1
	# Hull impacts keep their shot direction, and a capital bridge failure is a one-shot visual event.
	var impact_fx := FX.new()
	var impact_from := Vector2(12.0, 18.0)
	var impact_pos := Vector2(64.0, 43.0)
	impact_fx.impact(impact_pos, "m", impact_from)
	var impact_trace: Dictionary = impact_fx.beams[0] if not impact_fx.beams.is_empty() else {}
	var impact_dir: Vector2 = (impact_pos - impact_from).normalized()
	var trace_dir: Vector2 = (impact_trace.t - impact_trace.f).normalized() if not impact_trace.is_empty() else Vector2.ZERO
	var directional_impact: bool = not impact_trace.is_empty() and impact_trace.t == impact_pos and trace_dir.dot(impact_dir) > 0.99 and impact_trace.life <= 0.1
	var bridge_sim := Sim.new("normal", false)
	var bridge_cap: Ent.Unit = bridge_sim.spawn("red", "paladin", Vector2(260.0, 700.0), PI)[0]
	bridge_sim.fx.clear()
	bridge_cap.sh = 0.0
	bridge_cap.hp = bridge_cap.maxhp * 0.21
	bridge_cap.dstate = 2
	var bridge_from := bridge_cap.pos + Vector2(-80.0, -120.0)
	var bridge_local := Vector2(0.0, bridge_cap.d.bounds.top + 8.0)
	var bridge_pos: Vector2 = bridge_sim.l2w(bridge_cap, bridge_local.x, bridge_local.y)
	bridge_sim.damage(bridge_cap, bridge_cap.maxhp * 0.02, "kinetic", bridge_from, "m")
	var bridge_trace_found := false
	for trace in bridge_sim.fx.beams:
		if trace.get("k") != "rail" or trace.t.distance_to(bridge_pos) > 0.01:
			continue
		var bridge_trace_dir: Vector2 = (trace.t - trace.f).normalized()
		bridge_trace_found = bridge_trace_dir.dot((bridge_pos - bridge_from).normalized()) > 0.99
	var bridge_sparks := 0
	for particle in bridge_sim.fx.parts:
		if particle.get("k") == "spark":
			bridge_sparks += 1
	var bridge_debris: int = bridge_sim.fx.chunks.size()
	var bridge_parts: int = bridge_sim.fx.parts.size()
	var bridge_position: Vector2 = bridge_cap.pos
	bridge_sim._damage_state(bridge_cap, bridge_from)
	var bridge_once: bool = bridge_sim.fx.parts.size() == bridge_parts and bridge_sim.fx.chunks.size() == bridge_debris
	var bridge_ok: bool = bridge_cap.dstate == 3 and bridge_cap.stun_t >= 2.5 and bridge_cap.pos == bridge_position and bridge_trace_found and bridge_sparks >= 11 and bridge_debris == 2 and bridge_once
	print("hit feedback check: directional impact=%s, bridge state=%d, bridge trace=%s sparks=%d debris=%d one-shot=%s" % [directional_impact, bridge_cap.dstate, bridge_trace_found, bridge_sparks, bridge_debris, bridge_once])
	if not directional_impact or not bridge_ok:
		fails += 1
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
