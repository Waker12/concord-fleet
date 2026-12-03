extends Node
## Headless simulation test: fast-forwards full battles and fails loudly on script errors or a
## stalled game. Run: godot --headless --path . tests/sim_test.tscn
func _ready() -> void:
	var fails := 0
	var fx_probe := FX.new()
	fx_probe.view = Rect2(10000, 10000, 10, 10)
	fx_probe.waves = [
		{"life": 0.05, "max": 0.5, "ph": 0.0, "p": Vector2.ZERO, "v": Vector2.ZERO, "hist": [], "n": 18, "on_tick": null, "c1": Color.WHITE, "c2": Color.WHITE, "w": 1.0},
		{"life": 0.5, "max": 0.5, "ph": 0.0, "p": Vector2.ONE, "v": Vector2.ZERO, "hist": [], "n": 18, "on_tick": null, "c1": Color.WHITE, "c2": Color.WHITE, "w": 1.0}
	]
	var fx_end_calls := [0]
	fx_probe.specials = [
		{"k": "storm", "life": 0.05, "max": 0.5, "p": Vector2.ZERO, "v": Vector2.ZERO, "on_tick": null,
			"on_end": func(_s: Dictionary): fx_end_calls[0] += 1},
		{"k": "storm", "life": 0.5, "max": 0.5, "p": Vector2.ONE, "v": Vector2.ZERO, "on_tick": null}
	]
	var nova_callbacks := [0]
	var on_nova_ring := func(_n: Dictionary): nova_callbacks[0] += 1
	fx_probe.novas = [
		{"life": 0.05, "max": 0.5, "r": 4.0, "R": 90.0, "on_ring": on_nova_ring},
		{"life": 0.5, "max": 0.5, "r": 4.0, "R": 90.0, "on_ring": on_nova_ring}
	]
	fx_probe.update(0.1)
	var fx_lifecycle_ok: bool = (
		fx_probe.waves.size() == 1 and fx_probe.waves[0].p == Vector2.ONE
		and fx_probe.specials.size() == 1 and fx_probe.specials[0].p == Vector2.ONE
		and fx_end_calls[0] == 1
		and fx_probe.novas.size() == 1 and nova_callbacks[0] == 2
	)
	print("FX lifecycle check: in-place expiry preserves active effects and callbacks=%s" % fx_lifecycle_ok)
	if not fx_lifecycle_ok:
		fails += 1
	# Every game script must compile (the headless sims never load the UI scripts on their own).
	for path in ["res://scripts/main.gd", "res://scripts/ui/hud.gd", "res://scripts/ui/menus.gd", "res://scripts/ui/ui.gd", "res://scripts/game/world.gd", "res://scripts/game/fx.gd", "res://scripts/game/sim.gd", "res://scripts/art/painter.gd", "res://scripts/art/art.gd", "res://scripts/campaign/campaign.gd", "res://scripts/campaign/starmap.gd", "res://scripts/campaign/bridge.gd", "res://scripts/campaign/transit.gd", "res://scripts/campaign/engineering.gd", "res://scripts/campaign/missions.gd", "res://scripts/game/director.gd", "res://scripts/ui/glyph.gd", "res://scripts/ui/comms.gd"]:
		var sc = load(path)
		if sc == null or not sc.can_instantiate():
			printerr("script failed to compile: " + path)
			fails += 1
	# A parse error in an autoload doesn't stop the run, so check every autoload actually loaded.
	for a in ["DB", "Settings", "Audio", "Art", "BattlePerf"]:
		var n := get_node_or_null("/root/" + a)
		if n == null or n.get_script() == null:
			printerr("autoload %s failed to load" % a)
			fails += 1
	# Weapon engagement ranges scale with hull class, with dedicated artillery/siege exceptions.
	var range_probe := Sim.new("normal")
	var range_hierarchy_ok: bool = (
		DB.U.gnat.rng < DB.U.vanguard.rng
		and DB.U.vanguard.rng < DB.U.paladin.rng
		and DB.U.paladin.rng < DB.U.leviathan.rng
	)
	var siege_ranges_ok: bool = (
		is_equal_approx(range_probe.def_for("blue", "bombard").rng, 500.0)
		and is_equal_approx(range_probe.def_for("blue", "breacher").rng, 600.0)
		and is_equal_approx(range_probe.def_for("blue", "anvil").rng, 550.0)
	)
	print("ship range hierarchy: small < medium < capital < artillery=%s; siege standoff ranges=%s" % [range_hierarchy_ok, siege_ranges_ok])
	if not range_hierarchy_ok or not siege_ranges_ok:
		fails += 1
	# Both factions hold when available force falls below 70% of hostile force.
	# A side already holding needs 80% strength to resume, preventing threshold flicker.
	var ratio_rules_ok: bool = (
		Sim.should_hold_for_reinforcements(69.0, 100.0, false)
		and not Sim.should_hold_for_reinforcements(70.0, 100.0, false)
		and Sim.should_hold_for_reinforcements(75.0, 100.0, true)
		and not Sim.should_hold_for_reinforcements(80.0, 100.0, true)
		and not Sim.should_hold_for_reinforcements(0.0, 0.0, true)
	)
	print("outgunned hold doctrine: 70 percent trigger / 80 percent resume / no-enemy release=%s" % ratio_rules_ok)
	if not ratio_rules_ok:
		fails += 1
	# Campaign attackers must use the same doctrine; no home base is not a reason to charge
	# an overwhelmingly stronger force. Arriving reinforcements restore their willingness to advance.
	var doctrine_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var doctrine_blue: Ent.Unit = doctrine_probe.spawn("blue", "vanguard", Vector2(DB.CX, DB.H * 0.72), 0.0)[0]
	var doctrine_red: Ent.Unit = doctrine_probe.spawn("red", "vanguard", Vector2(DB.CX, DB.H * 0.28), PI)[0]
	doctrine_blue.hp = 100.0
	doctrine_blue.sh = 0.0
	doctrine_red.hp = 69.0
	doctrine_red.sh = 0.0
	doctrine_probe.formation("red", 0.0)
	var red_holds_in_campaign: bool = doctrine_probe.F.red.out
	doctrine_red.hp = 75.0
	doctrine_probe.formation("red", 0.0)
	var red_waits_for_more_support: bool = doctrine_probe.F.red.out
	doctrine_red.hp = 80.0
	doctrine_probe.formation("red", 0.0)
	var red_rejoins_when_reinforced: bool = not doctrine_probe.F.red.out
	doctrine_red.hp = 100.0
	doctrine_blue.hp = 69.0
	doctrine_probe.formation("blue", 0.0)
	var blue_holds_symmetrically: bool = doctrine_probe.F.blue.out
	print("symmetric battle doctrine: red attacker holds=%s, waits below resume margin=%s, resumes with reinforcements=%s, blue holds=%s" % [
		red_holds_in_campaign, red_waits_for_more_support, red_rejoins_when_reinforced, blue_holds_symmetrically])
	if not red_holds_in_campaign or not red_waits_for_more_support or not red_rejoins_when_reinforced or not blue_holds_symmetrically:
		fails += 1
	# Adaptive presentation limits must never discard callback-driven weapon effects.
	var saved_tier: int = BattlePerf.tier
	BattlePerf.tier = BattlePerf.Tier.CRITICAL
	var callback_probe := FX.new()
	callback_probe.view = Rect2(10000, 10000, 10, 10)
	var wave_ticks := [0]
	var special_ticks := [0]
	var nova_ticks := [0]
	for i in 12:
		callback_probe.waves.append({"life": 1.0, "max": 1.0, "ph": 0.0, "p": Vector2.ZERO, "v": Vector2.ZERO, "hist": [], "n": 2, "on_tick": func(_w: Dictionary): wave_ticks[0] += 1, "c1": Color.WHITE, "c2": Color.WHITE, "w": 1.0})
		callback_probe.specials.append({"k": "storm", "life": 1.0, "max": 1.0, "p": Vector2.ZERO, "v": Vector2.ZERO, "on_tick": func(_s: Dictionary, _dt: float): special_ticks[0] += 1})
		callback_probe.novas.append({"life": 1.0, "max": 1.0, "r": 4.0, "R": 90.0, "on_ring": func(_n: Dictionary): nova_ticks[0] += 1})
	callback_probe.update(0.01)
	var gameplay_fx_ok: bool = wave_ticks[0] == 12 and special_ticks[0] == 12 and nova_ticks[0] == 12
	print("BattlePerf safety: callback-driven waves/specials/novas preserved at CRITICAL tier=%s" % gameplay_fx_ok)
	if not gameplay_fx_ok:
		fails += 1
	BattlePerf.tier = saved_tier
	# Named vessel hull identity and commander identity are independent, with explicit stat bonuses.
	var named_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var named_hull: Ent.Unit = named_probe.spawn("blue", "paladin", Vector2(DB.CX, DB.H * 0.5), 0.0)[0]
	var named_hp: float = named_hull.maxhp
	var named_sh: float = named_hull.maxsh
	var named_weapon_dmg: float = float(named_hull.def.w[0].get("dmg", 0.0))
	named_probe.make_named_vessel(named_hull, "Spirit of Fire")
	named_probe.make_ace(named_hull, "Commander Vale")
	var named_identity_ok: bool = named_hull.vessel_name == "Spirit of Fire" and named_hull.ace == "Commander Vale"
	var named_stats_ok: bool = named_hull.maxhp >= named_hp * 1.34 and named_hull.maxsh >= named_sh * 1.24
	var named_weapon_ok: bool = is_equal_approx(float(named_hull.def.w[0].dmg), named_weapon_dmg * 1.2)
	print("named vessel check: separate identities=%s, hull/shield bonuses=%s, weapon bonus=%s" % [named_identity_ok, named_stats_ok, named_weapon_ok])
	if not named_identity_ok or not named_stats_ok or not named_weapon_ok:
		fails += 1
	for diff in ["normal"]:
		var sim := Sim.new(diff)
		var square_default := is_equal_approx(DB.W, DB.H)
		print("default tactical arena: %.0f x %.0f square=%s" % [DB.W, DB.H, square_default])
		if not square_default:
			fails += 1
		var over := [""]
		sim.game_over.connect(func(w): over[0] = w)
		var peak := 0
		var types := {}
		var dt := 1.0 / 30.0 * 1.5
		var steps := 0
		while steps < 20 * 600 and over[0] == "":
			sim.update(dt)
			steps += 1
			peak = maxi(peak, sim.units.size())
			for u in sim.units: types[u.ship] = true
			# a scripted player: research, build a lab + outpost, warp a capital, switch stance
			if steps == 20 * 5: sim.buy_research("lancer_cap")
			if steps == 20 * 20:
				var p := sim.find_spot("blue", "lab", sim.flag.blue.pos + Vector2(0, -150))
				if sim.try_build("lab", "", 250, p) != "": push_warning("lab placement failed")
			if steps == 20 * 30:
				var p := sim.find_spot("blue", "outpost", sim.flag.blue.pos + Vector2(0, -330))
				sim.try_build("outpost", "", 250, p)
			if steps == 20 * 110:
				sim.credits += 3000
				sim.buy_warp("wraith")
				var gp := sim.find_spot("blue", "gantry", sim.flag.blue.pos + Vector2(0, -200))
				var gm := sim.try_build("gantry", "minotaur", 2000, gp)
				if gm != "": push_warning("gantry placement failed: " + gm)
			if steps == 20 * 150:
				for s2 in sim.stations:
					if s2.team == "blue" and s2.sid == "heavydock":
						sim.credits += 60
						sim.retool(s2, "bombard")
						break
			if steps == 20 * 200: sim.stance = "hold"
			if steps == 20 * 260: sim.stance = "push"
		for i in 20 * 4: sim.update(dt)
		print("%-6s t=%5.0fs wave=%2d winner=%-4s units now=%d peak=%d fx(bolts=%d parts=%d) kills=%d lost=%d structs blue=%d red=%d flags=%s/%s ships=%s" % [diff, sim.t, sim.wave, sim.over if sim.over != "" else "-", sim.units.size(), peak, sim.fx.bolts.size(), sim.fx.parts.size(), sim.stats.kills, sim.stats.lost, sim.structures_left("blue"), sim.structures_left("red"), sim.flag.blue.alive, sim.flag.red.alive, ",".join(types.keys())])
		if peak < 8: fails += 1
	# win condition: killing the flagship alone must not end the match; levelling every structure must
	var ws := Sim.new("normal")
	var res := [""]
	ws.game_over.connect(func(w): res[0] = w)
	ws.update(1.0 / 30.0 * 1.5)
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
	# siege bonus: structure fire remains stronger, but nearby hostile ships can be engaged
	var ss := Sim.new("normal")
	var b: Ent.Unit = ss.spawn("blue", "bombard", Vector2(260, 900), 0.0)[0]
	var st0: Ent.Station = ss.stations.filter(func(s): return s.team == "red" and s.sid == "lightdock")[0]
	st0.sh = 0.0
	var h0: float = st0.hp
	var bombard_cannon: Dictionary = b.def.get("siege_weapon", {})
	ss.damage_w(bombard_cannon, st0, 100.0, "kinetic", st0.pos, "m", b, true)
	if not is_equal_approx(float(bombard_cannon.get("mult", 0.0)), 3.0):
		printerr("siege check: Bombard's dedicated cannon does not carry its 3x structure multiplier")
		fails += 1
	var e: Ent.Unit = ss.spawn("red", "vanguard", Vector2(260, 700), PI)[0]
	e.sh = 0.0
	var h1: float = e.hp
	ss.damage(e, 100.0, "kinetic", e.pos, "m", b)
	print("siege check: 100 dmg -> station %.0f, ship %.0f" % [h0 - st0.hp, h1 - e.hp])
	if h0 - st0.hp <= (h1 - e.hp) * 2.0:
		fails += 1
	# The Anvil cannon is an independent hardpoint, charges, and fires its own heavy slug.
	var cannon_probe := Sim.new("normal")
	var cannon_ship: Ent.Unit = cannon_probe.spawn("blue", "anvil", Vector2(DB.CX, 1100), 0.0)[0]
	var cannon_target: Ent.Station = cannon_probe.stations.filter(func(s): return s.team == "red" and s.sid == "lightdock")[0]
	cannon_ship.pos = cannon_target.pos + Vector2(0, 320.0)
	cannon_ship.vel = Vector2.ZERO
	cannon_ship.siege_cd = 0.0
	var cannon_weapon: Dictionary = cannon_ship.def.get("siege_weapon", {})
	var cannon_slot_ok: bool = not cannon_weapon.is_empty() and int(cannon_weapon.get("source_turret", -1)) == 0 and not cannon_ship.def.w.any(func(w): return w.get("t") == "cannon" and w.get("tur", -1) == 0)
	cannon_probe._update_siege_slot(cannon_ship, cannon_target, 0.1)
	var charge_started: bool = cannon_ship.siege_busy
	for tick in 40:
		cannon_probe._update_siege_slot(cannon_ship, cannon_target, 0.1)
	var cannon_charge_ok: bool = charge_started and not cannon_ship.siege_busy and cannon_probe.shots_by.get("siege_cannon", 0) == 1
	var cannon_mount_ok: bool = Sim.SIEGE_SLOT_PROFILES.has("anvil") and Sim.SIEGE_SLOT_PROFILES.anvil.get("length", 0) > 0
	print("siege slot check: dedicated mount=%s charge/fire=%s shots=%d" % [cannon_mount_ok, cannon_charge_ok, int(cannon_probe.shots_by.get("siege_cannon", 0))])
	if not cannon_slot_ok or not cannon_charge_ok or not cannon_mount_ok:
		fails += 1
	# A dedicated siege cannon and ordinary mounts must be able to engage different targets simultaneously.
	var split_probe := Sim.new("normal")
	var split_bombard: Ent.Unit = split_probe.spawn("blue", "bombard", Vector2(DB.CX, 900.0), 0.0)[0]
	var split_station: Ent.Station = split_probe.stations.filter(func(s): return s.team == "red" and s.sid == "lightdock")[0]
	split_station.pos = Vector2(DB.CX, 800.0)
	var split_ship: Ent.Unit = split_probe.spawn("red", "vanguard", Vector2(DB.CX + 80.0, 900.0), PI)[0]
	split_ship.cl = 0.0
	var split_targets: Dictionary = split_probe._siege_weapon_targets(split_bombard)
	var split_ok: bool = split_targets.weapons == split_ship and split_targets.cannon == split_station
	split_station.alive = false
	var ship_fallback: Dictionary = split_probe._siege_weapon_targets(split_bombard)
	var fallback_ok: bool = ship_fallback.weapons == split_ship and ship_fallback.cannon == split_ship
	print("independent siege targeting: ordinary ship target=%s, cannon structure target=%s, ship fallback=%s" % [
		split_targets.weapons == split_ship, split_targets.cannon == split_station, fallback_ok])
	if not split_ok or not fallback_ok:
		fails += 1
	# relays: a lone blue ship captures the middle relay; a red ship then reverts it to neutral
	var rs := Sim.new("normal")
	var mid: Dictionary = rs.relays[0]
	var bu: Ent.Unit = rs.spawn("blue", "vanguard", mid.pos, 0.0)[0]
	for i in 20 * 18:
		bu.pos = mid.pos
		rs._update_relays(1.0 / 30.0 * 1.5)
	var cap_ok: bool = mid.owner == "blue" and rs.cap_of("blue") == rs.cap.blue + 1
	bu.alive = false
	rs.units.erase(bu)
	var ru: Ent.Unit = rs.spawn("red", "vanguard", mid.pos, PI)[0]
	for i in 20 * 11:
		ru.pos = mid.pos
		rs._update_relays(1.0 / 30.0 * 1.5)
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
		for i in 20 * 12:
			atk.pos = Vector2(260, 1000)
			atk.vel = Vector2.ZERO
			tgt.pos = Vector2(260, 840)
			for k in tgt.cds.size():
				tgt.cds[k] = 99.0
			tgt.vel = Vector2.ZERO
			ws2.update(1.0 / 30.0 * 1.5)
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
		su.pos = st2.pos + Vector2(0, su.def.rng * 0.8)
		decoy.pos = su.pos + Vector2(0, -su.def.rng * 0.9)
		var structure_priority: Ent.Body = ss2._siege_combat_target(su)
		decoy.pos = su.pos + Vector2(0, -minf(80.0, su.def.rng * 0.35))
		var close_target: Ent.Body = ss2._siege_combat_target(su)
		var near_ship_ok: bool = close_target == st2 if sid == "auger" else close_target == decoy
		var target_rules_ok: bool = structure_priority == st2 and near_ship_ok
		print("siege target check: %s structure-priority=%s close-defense=%s" % [sid, structure_priority == st2, near_ship_ok])
		if not target_rules_ok:
			fails += 1
	# captain: follows a move order, Overdrive works, respawns after being destroyed
	var cs := Sim.new("normal")
	var c0: Ent.Unit = cs.captain
	var start: Vector2 = c0.pos
	cs.order_move(start + Vector2(-120, -260))
	for i in 20 * 12:
		cs.update(1.0 / 30.0 * 1.5)
	var moved: float = c0.pos.distance_to(start + Vector2(-120, -260))
	var od_ok: bool = cs.overdrive() and c0.od_t > 0.0 and not cs.overdrive()
	c0.sh = 0.0
	cs.damage(c0, 1e9, "kinetic", c0.pos)
	cs.update(1.0 / 30.0 * 1.5)
	var dead_ends: bool = cs.over == "red" and cs.lost_by == "captain"
	print("captain check: %.0f px from its order after 12 s, overdrive=%s, death ends the run=%s" % [moved, od_ok, dead_ends])
	if moved > 40.0 or not od_ok or not dead_ends:
		fails += 1
	# A hull changing course through a full half-turn must keep way-on instead of stopping.
	var turn_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false, "blue": [], "red": [],
		"lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var turn_units: Array = turn_probe.spawn_group("blue", [{"id": "vanguard"}], DB.H * 0.45, false, false)
	var turn_ship: Ent.Unit = turn_units[0]
	turn_ship.pos = Vector2(DB.CX, DB.H * 0.45)
	turn_ship.slot = turn_ship.pos + Vector2(0, 500)
	turn_ship.has_slot = true
	turn_ship.vel = Vector2(0, -turn_ship.def.sp)
	var turn_start_speed: float = turn_ship.vel.length()
	var turn_min_speed: float = turn_start_speed
	for tick in 60:
		turn_probe.steer_ship(turn_ship, 1.0 / 30.0, null)
		turn_min_speed = minf(turn_min_speed, turn_ship.vel.length())
	var turn_ok: bool = turn_min_speed > turn_start_speed * 0.62 and absf(wrapf(turn_ship.rot, -PI, PI)) > 0.8
	print("turn check: kept %.0f%% speed through a half-turn=%s" % [turn_min_speed / maxf(1.0, turn_start_speed) * 100.0, turn_ok])
	if not turn_ok:
		fails += 1
	# Target-aware combat steering must advance ships out of their formation slot
	# toward a stable firing lane instead of merely turning turrets from formation (20 s approach window).
	var attack_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false, "blue": [], "red": [],
		"lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var attacker: Ent.Unit = attack_probe.spawn("blue", "vanguard", Vector2(DB.CX, DB.H * 0.68), 0.0)[0]
	var attack_target: Ent.Unit = attack_probe.spawn("red", "paladin", Vector2(DB.CX, DB.H * 0.36), PI)[0]
	attacker.slot = attacker.pos
	attacker.has_slot = true
	attacker.vel = Vector2.ZERO
	var attack_start_distance: float = attacker.pos.distance_to(attack_target.pos)
	for tick in 600:
		attack_probe.t += 1.0 / 30.0
		attack_probe.steer_ship(attacker, 1.0 / 30.0, attack_target)
	var attack_end_distance: float = attacker.pos.distance_to(attack_target.pos)
	var attack_advanced: bool = attack_end_distance < attack_start_distance - 120.0
	var attack_lane_safe: bool = attack_end_distance > attacker.rad + attack_target.rad + 20.0
	var attack_in_weapon_range: bool = attack_end_distance <= attacker.def.rng + attack_target.rad
	var expected_firing_range: float = clampf(attacker.def.rng * 0.72,
		attack_target.rad + attacker.rad + 28.0, maxf(attack_target.rad + attacker.rad + 28.0, attacker.def.rng - 12.0))
	var expected_lane_distance: float = sqrt(expected_firing_range * expected_firing_range + pow(minf(36.0, attacker.def.rng * 0.10), 2.0))
	var lane_error: float = absf(attack_end_distance - expected_lane_distance)
	var attack_lane_reached: bool = lane_error < 45.0
	print("combat approach: distance %.0f -> %.0f, advanced=%s, hull clearance=%s, weapon range=%s, lane error=%.1f" % [
		attack_start_distance, attack_end_distance, attack_advanced, attack_lane_safe, attack_in_weapon_range, lane_error])
	if not attack_advanced or not attack_lane_safe or not attack_in_weapon_range or not attack_lane_reached:
		fails += 1
	var attack_strafe_start: Vector2 = attacker.pos
	var attack_range_start: float = attacker.pos.distance_to(attack_target.pos)
	for tick in 600:
		attack_probe.t += 1.0 / 30.0
		attack_probe.steer_ship(attacker, 1.0 / 30.0, attack_target)
	var attack_strafe_distance: float = attacker.pos.distance_to(attack_strafe_start)
	var attack_range_end: float = attacker.pos.distance_to(attack_target.pos)
	var attack_strafe_ok: bool = attack_strafe_distance > 35.0 and absf(attack_range_end - attack_range_start) < 75.0
	print("combat strafe: moved %.1f px while holding firing distance (range %.1f -> %.1f), controlled=%s" % [
		attack_strafe_distance, attack_range_start, attack_range_end, attack_strafe_ok])
	if not attack_strafe_ok:
		fails += 1
	var approach_guard_ok: bool = attack_probe._uses_combat_approach(attacker, attack_target)
	attacker.line = 0
	approach_guard_ok = approach_guard_ok and not attack_probe._uses_combat_approach(attacker, attack_target)
	attacker.line = -1
	attacker.hold_t = 1.0
	approach_guard_ok = approach_guard_ok and not attack_probe._uses_combat_approach(attacker, attack_target)
	attacker.hold_t = 0.0
	attacker.fall = true
	approach_guard_ok = approach_guard_ok and not attack_probe._uses_combat_approach(attacker, attack_target)
	attacker.fall = false
	attacker.wing = true
	attack_probe.wing_free = false
	approach_guard_ok = approach_guard_ok and not attack_probe._uses_combat_approach(attacker, attack_target)
	attack_probe.wing_free = true
	approach_guard_ok = approach_guard_ok and attack_probe._uses_combat_approach(attacker, attack_target)
	attacker.wing = false
	attacker.captain = true
	approach_guard_ok = approach_guard_ok and not attack_probe._uses_combat_approach(attacker, attack_target)
	attacker.captain = false
	attack_probe.stance = "retreat"
	approach_guard_ok = approach_guard_ok and not attack_probe._uses_combat_approach(attacker, attack_target)
	attack_probe.stance = "push"
	print("combat approach respects line/hold/fall/wing/captain/retreat orders=%s" % approach_guard_ok)
	if not approach_guard_ok:
		fails += 1
	# Crossing hulls predict traffic conflicts and yield before contact; overlap recovery is inelastic.
	var traffic_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var cross_a: Ent.Unit = traffic_probe.spawn("blue", "vanguard", Vector2(DB.CX - 180.0, DB.H * 0.5), PI / 2.0)[0]
	var cross_b: Ent.Unit = traffic_probe.spawn("blue", "vanguard", Vector2(DB.CX + 180.0, DB.H * 0.5), -PI / 2.0)[0]
	cross_a.slot = cross_b.pos
	cross_b.slot = cross_a.pos
	cross_a.has_slot = true
	cross_b.has_slot = true
	cross_a.vel = Vector2.RIGHT * cross_a.def.sp * 0.8
	cross_b.vel = Vector2.LEFT * cross_b.def.sp * 0.8
	var traffic_gap: float = maxf(cross_a.rad, cross_a.length * 0.25) + maxf(cross_b.rad, cross_b.length * 0.25) + 20.0
	var min_traffic_gap: float = INF
	var overlap_frames := 0
	for tick in 300:
		traffic_probe._prepare_avoidance()
		traffic_probe.steer_ship(cross_a, 1.0 / 30.0, null)
		traffic_probe.steer_ship(cross_b, 1.0 / 30.0, null)
		var live_gap: float = cross_a.pos.distance_to(cross_b.pos)
		min_traffic_gap = minf(min_traffic_gap, live_gap)
		if live_gap < traffic_gap - 0.1:
			overlap_frames += 1
		traffic_probe._separate_overlapping_hulls()
	var traffic_ok: bool = overlap_frames == 0 and min_traffic_gap >= traffic_gap - 0.1
	print("crossing allied traffic: min gap %.1f / required %.1f, overlap frames=%d, safe=%s" % [
		min_traffic_gap, traffic_gap, overlap_frames, traffic_ok])
	if not traffic_ok:
		fails += 1
	var collision_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var hull_a: Ent.Unit = collision_probe.spawn("blue", "vanguard", Vector2(DB.CX, DB.H * 0.5), 0.0)[0]
	var hull_b: Ent.Unit = collision_probe.spawn("blue", "paladin", Vector2(DB.CX + 8.0, DB.H * 0.5), 0.0)[0]
	hull_a.pos = Vector2(DB.CX, DB.H * 0.5)
	hull_b.pos = Vector2(DB.CX + 8.0, DB.H * 0.5)
	hull_a.vel = Vector2(24.0, 0.0)
	hull_b.vel = Vector2(-24.0, 0.0)
	var required_gap: float = maxf(hull_a.rad, hull_a.length * 0.25) + maxf(hull_b.rad, hull_b.length * 0.25) + 30.0
	collision_probe._separate_overlapping_hulls()
	var resolved_gap: float = hull_a.pos.distance_to(hull_b.pos)
	var closing_after: float = (hull_a.vel - hull_b.vel).dot((hull_a.pos - hull_b.pos).normalized())
	var collision_ok: bool = resolved_gap >= required_gap - 0.1 and closing_after >= -0.01
	print("inelastic hull recovery: required %.1f, actual %.1f, inward velocity %.3f, safe=%s" % [
		required_gap, resolved_gap, closing_after, collision_ok])
	if not collision_ok:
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
