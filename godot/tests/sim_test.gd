extends Node
## Headless simulation test: fast-forwards full battles and fails loudly on script errors or a
## stalled game. Run: godot --headless --path . tests/sim_test.tscn
func _ready() -> void:
	var fails := 0
	# Team membership caches must invalidate on spawn and preserve original unit order.
	var membership_probe := Sim.new("normal", false)
	var membership_first: Ent.Unit = membership_probe.spawn("blue", "vanguard", Vector2(300, 700), 0.0)[0]
	var membership_initial: Array = membership_probe.team_units_of("blue")
	var membership_second: Ent.Unit = membership_probe.spawn("blue", "wasp", Vector2(340, 700), 0.0)[0]
	var membership_updated: Array = membership_probe.team_units_of("blue")
	var membership_cache_ok: bool = membership_initial.size() == 1 and membership_updated.size() == 2 \
		and membership_updated[0] == membership_first and membership_updated[1] == membership_second
	print("team membership cache: spawn invalidation and stable ordering=%s" % membership_cache_ok)
	if not membership_cache_ok:
		fails += 1
	# Ordinary line ships should attack a base structure when it is in range, but
	# switch back to a close hostile ship when their defensive screen is threatened.
	var structure_ai_probe := Sim.new("normal", false)
	var regular_attacker: Ent.Unit = structure_ai_probe.spawn("blue", "vanguard", Vector2(DB.CX, 1000.0), 0.0)[0]
	var enemy_structure: Ent.Station = structure_ai_probe.stations.filter(func(st): return st.team == "red" and st.sid == "lightdock")[0]
	for other_structure in structure_ai_probe.stations:
		if other_structure.team == "red" and other_structure != enemy_structure:
			other_structure.pos = regular_attacker.pos + Vector2(1800.0, 1800.0)
	structure_ai_probe.flag.red.alive = false
	enemy_structure.pos = regular_attacker.pos + Vector2(0.0, -180.0)
	var screening_ship: Ent.Unit = structure_ai_probe.spawn("red", "vanguard", regular_attacker.pos + Vector2(180.0, 0.0), PI)[0]
	regular_attacker.tgt_t = 0.0
	var structure_assault_target: Ent.Body = structure_ai_probe.targeting.select(regular_attacker, 0.1)
	screening_ship.pos = regular_attacker.pos + Vector2(0.0, -80.0)
	regular_attacker.tgt_t = 0.0
	regular_attacker.tgt = null
	var close_defense_target: Ent.Body = structure_ai_probe.targeting.select(regular_attacker, 0.1)
	var regular_structure_ai_ok: bool = structure_assault_target == enemy_structure and close_defense_target == screening_ship
	print("regular ship structure targeting: base assault=%s, close-range self-defence=%s" % [structure_assault_target == enemy_structure, close_defense_target == screening_ship])
	if not regular_structure_ai_ok:
		fails += 1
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
	var bombard_range: float = float(range_probe.def_for("blue", "bombard").rng)
	var breacher_range: float = float(range_probe.def_for("blue", "breacher").rng)
	var anvil_range: float = float(range_probe.def_for("blue", "anvil").rng)
	var siege_ranges_ok: bool = (
		is_equal_approx(bombard_range, float(DB.U.bombard.rng) * 1.25)
		and is_equal_approx(breacher_range, float(DB.U.breacher.rng) * 1.25)
		and is_equal_approx(anvil_range, 420.0)
	)
	print("ship range hierarchy: small < medium < capital < artillery=%s; siege ranges bombard=%.0f / breacher=%.0f / anvil=%.0f (correct profile=%s)" % [
		range_hierarchy_ok, bombard_range, breacher_range, anvil_range, siege_ranges_ok])
	if not range_hierarchy_ok or not siege_ranges_ok:
		fails += 1
	# Vessel name and commander identity remain independent; per-hull bonuses do not mutate DB data.
	var vessel_probe: Ent.Unit = range_probe.spawn("blue", "paladin", Vector2(DB.CX, DB.H * 0.5), 0.0)[0]
	var vessel_base_hp: float = vessel_probe.maxhp
	var vessel_base_sh: float = vessel_probe.maxsh
	var vessel_base_dmg: float = float(vessel_probe.def.w[0].dmg)
	range_probe.make_named_vessel(vessel_probe, "Spirit of Fire")
	vessel_probe.ace = "Admiral Mira Solenne"
	var named_vessel_ok: bool = vessel_probe.vessel_name == "Spirit of Fire" and vessel_probe.ace == "Admiral Mira Solenne" \
		and vessel_probe.maxhp > vessel_base_hp and vessel_probe.maxsh > vessel_base_sh \
		and is_equal_approx(float(vessel_probe.def.w[0].dmg), vessel_base_dmg * 1.2)
	var defense_battery_ok: bool = Sim.DEFENSE_BATTERY_DAMAGE == 150.0 and Sim.DEFENSE_BATTERY_COOLDOWN == 7.2 and Sim.DEFENSE_BATTERY_SPLASH == 18.0
	var siege_profile: Dictionary = range_probe.def_for("blue", "bombard")
	var siege_slot_ok: bool = siege_profile.has("siege_weapon") and siege_profile.siege_weapon.get("t", "") == "siege_cannon" \
		and float(siege_profile.siege_weapon.get("mult", 0.0)) > 1.0
	print("named vessel=%s, defense battery=%s, independent siege hardpoint=%s" % [named_vessel_ok, defense_battery_ok, siege_slot_ok])
	if not named_vessel_ok or not defense_battery_ok or not siege_slot_ok:
		fails += 1
	# Both factions hold when available force falls below 70% of hostile force.
	# A side already holding needs 80% strength to resume, preventing threshold flicker.
	var ratio_rules_ok: bool = (
		BattleFleets.should_hold(69.0, 100.0, false)
		and not BattleFleets.should_hold(70.0, 100.0, false)
		and BattleFleets.should_hold(75.0, 100.0, true)
		and not BattleFleets.should_hold(80.0, 100.0, true)
		and not BattleFleets.should_hold(0.0, 0.0, true)
	)
	print("outgunned hold doctrine: 70 percent trigger / 80 percent resume / no-enemy release=%s" % ratio_rules_ok)
	if not ratio_rules_ok:
		fails += 1
	# Campaign attackers use the same doctrine: a side that is outgunned holds, and arriving
	# reinforcements restore its willingness to advance (with hysteresis, both factions alike).
	var doctrine_probe := Sim.new("normal", false, {"blue_flag": false, "red_flag": false,
		"blue": [], "red": [], "lane": DB.H0, "width": DB.W0, "disable_director": true, "eng": {}})
	var doctrine_blue: Ent.Unit = doctrine_probe.spawn("blue", "vanguard", Vector2(DB.CX, DB.H * 0.72), 0.0)[0]
	var doctrine_red: Ent.Unit = doctrine_probe.spawn("red", "vanguard", Vector2(DB.CX, DB.H * 0.28), PI)[0]
	doctrine_blue.hp = 100.0
	doctrine_blue.sh = 0.0
	doctrine_red.hp = 69.0
	doctrine_red.sh = 0.0
	doctrine_probe.fleets._refresh_hold()
	var red_holds_in_campaign: bool = doctrine_probe.fleets.is_holding("red")
	doctrine_red.hp = 75.0
	doctrine_probe.fleets._refresh_hold()
	var red_waits_for_more_support: bool = doctrine_probe.fleets.is_holding("red")
	doctrine_red.hp = 80.0
	doctrine_probe.fleets._refresh_hold()
	var red_rejoins_when_reinforced: bool = not doctrine_probe.fleets.is_holding("red")
	doctrine_red.hp = 100.0
	doctrine_blue.hp = 69.0
	doctrine_probe.fleets._refresh_hold()
	var blue_holds_symmetrically: bool = doctrine_probe.fleets.is_holding("blue")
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
	# A dedicated cannon must retain a structural target while ordinary mounts engage a nearby ship.
	var split_probe := Sim.new("normal")
	var split_bombard: Ent.Unit = split_probe.spawn("blue", "bombard", Vector2(DB.CX, 900.0), 0.0)[0]
	var split_station: Ent.Station = split_probe.stations.filter(func(s): return s.team == "red" and s.sid == "lightdock")[0]
	split_station.pos = Vector2(DB.CX, 800.0)
	var split_ship: Ent.Unit = split_probe.spawn("red", "vanguard", Vector2(DB.CX + 80.0, 900.0), PI)[0]
	split_ship.cl = 0.0
	split_bombard.tgt_t = 0.0
	var split_targets := {"weapons": split_probe.targeting.select(split_bombard, 0.1), "cannon": null}
	split_targets.cannon = split_probe.targeting.cannon_target(split_bombard)
	var split_ok: bool = split_targets.weapons == split_ship and split_targets.cannon == split_station
	# A live hostile structure or flagship remains a valid structural objective;
	# only fall back to ship-targeting after the entire hostile base is gone.
	for structure in split_probe.stations:
		if structure.team == "red":
			structure.alive = false
	split_probe.flag.red.alive = false
	split_bombard.tgt_t = 0.0
	split_bombard.tgt = null
	var ship_fallback := {"weapons": split_probe.targeting.select(split_bombard, 0.1), "cannon": null}
	ship_fallback.cannon = split_probe.targeting.cannon_target(split_bombard)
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
		su.tgt_t = 0.0
		var far_pick: Ent.Body = ss2.targeting.select(su, 0.1)
		var structure_priority: Ent.Body = ss2.targeting.cannon_target(su) if su.def.has("siege_weapon") else far_pick
		decoy.pos = su.pos + Vector2(0, -minf(80.0, su.def.rng * 0.35))
		su.tgt_t = 0.0
		su.tgt = null
		var close_target: Ent.Body = ss2.targeting.select(su, 0.1)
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
	# Hull impacts follow the incoming direction; bridge damage is a bounded one-shot event.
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
		if particle.get("k") == "spark": bridge_sparks += 1
	var bridge_debris: int = bridge_sim.fx.chunks.size()
	var bridge_parts: int = bridge_sim.fx.parts.size()
	var bridge_position: Vector2 = bridge_cap.pos
	bridge_sim._damage_state(bridge_cap, bridge_from)
	var bridge_once: bool = bridge_sim.fx.parts.size() == bridge_parts and bridge_sim.fx.chunks.size() == bridge_debris
	var bridge_ok: bool = bridge_cap.dstate == 3 and bridge_cap.stun_t >= 2.5 and bridge_cap.pos == bridge_position \
		and bridge_trace_found and bridge_sparks >= 11 and bridge_debris == 2 and bridge_once
	print("hit feedback: directional=%s, bridge trace=%s sparks=%d debris=%d one-shot=%s" % [directional_impact, bridge_trace_found, bridge_sparks, bridge_debris, bridge_once])
	if not directional_impact or not bridge_ok:
		fails += 1
	# Exercise the benchmark-only atlas path in headless CI; normal game startup still calls bake_all() with no roster.
	var benchmark_roster: Array = ["heimdall", "paladin", "falchion", "condor", "warden", "bombard", "vanguard", "wasp", "anvil", "breacher", "auger"]
	await Art.bake_all(benchmark_roster)
	var benchmark_art_ok := true
	for ship_id_value in benchmark_roster:
		var ship_id: String = str(ship_id_value)
		for team in ["blue", "red"]:
			if not Art.has("ship:%s:%s" % [ship_id, team]):
				benchmark_art_ok = false
	for team in ["blue", "red"]:
		if not Art.has("st:citadel:%s" % team):
			benchmark_art_ok = false
	for turret_type in DB.TL.keys():
		for team in ["blue", "red"]:
			if not Art.has("tur:%s:barrels:%s" % [turret_type, team]) or not Art.has("tur:%s:top:%s" % [turret_type, team]):
				benchmark_art_ok = false
	for field in DB.FIELDS:
		for rock in field.rocks:
			if not Art.has("rock:%d" % int(rock.seed)):
				benchmark_art_ok = false
	print("benchmark selective atlas bake: complete roster, flagship, turrets and field rocks=%s" % benchmark_art_ok)
	if not benchmark_art_ok:
		fails += 1
	# Memory: a finished battle must release everything once disposed. A campaign battle (director, queued FX
	# callbacks, ships targeting ships, signals) used to strand 40-60 objects per battle through RefCounted cycles.
	# A warm-up battle first: lazily built static caches (lookup tables, portraits) are allocated once, not leaked.
	var warm_camp := Campaign.new(4)
	var warm_sim: Sim = CampaignBridge.make_sim(warm_camp, "normal")
	for i in 30 * 20:
		warm_sim.update(1.0 / 30.0)
	warm_sim.dispose()
	warm_sim = null
	warm_camp = null
	var leak_base := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	for leak_round in 2:
		var leak_camp := Campaign.new(5 + leak_round)
		var leak_sim: Sim = CampaignBridge.make_sim(leak_camp, "normal")
		for i in 30 * 20:
			leak_sim.update(1.0 / 30.0)
		leak_sim.dispose()
	var leak_left := int(Performance.get_monitor(Performance.OBJECT_COUNT)) - leak_base
	print("battle disposal: %d objects left after two disposed campaign battles" % leak_left)
	if leak_left > 0:
		printerr("disposed battles leaked %d objects" % leak_left)
		fails += 1
	# Heimdall's positron cannon: verify data balance, actual capital damage, sweep coverage,
	# clustered multi-target damage, and cleanup when charge/fire is interrupted.
	var positron_def: Dictionary = DB.U["heimdall"]["w"][0]
	var positron_config_ok: bool = (
		str(positron_def.get("t", "")) == "positron"
		and int(positron_def.get("cd", 0)) == 24
		and int(positron_def.get("dmg", 0)) == 1800
		and is_equal_approx(float(positron_def.get("ch", 0.0)), 2.6)
		and is_equal_approx(float(positron_def.get("dur", 0.0)), 2.4)
		and float(positron_def.get("bw", 0.0)) >= 18.0
		and float(positron_def.get("hitw", 0.0)) >= 12.0
		and float(positron_def.get("length", 0.0)) >= 440.0
		and str(positron_def.get("dtype", "")) == "wave"
	)
	print("Heimdall positron tuning: 1800 base, 24s cooldown, 2.6s charge, 2.4s beam, 18px width=%s" % positron_config_ok)
	if not positron_config_ok:
		fails += 1

	var positron_single := Sim.new("normal", false, {"campaign": true, "blue_flag": false, "red_flag": false})
	var positron_single_ship: Ent.Unit = positron_single.spawn("blue", "heimdall", Vector2(DB.CX, 1100.0), 0.0)[0]
	var positron_capital: Ent.Unit = positron_single.spawn("red", "dominion", Vector2(DB.CX, 700.0), PI)[0]
	positron_single_ship.vel = Vector2.ZERO
	positron_capital.vel = Vector2.ZERO
	positron_single.fx.view = Rect2(0.0, 0.0, DB.W, DB.H)
	var capital_total_before: float = positron_capital.hp + positron_capital.sh
	positron_single.fire_weapon(positron_single_ship, positron_single_ship.def.w[0], positron_capital)
	for tick in 87:
		positron_single.fx.update(0.03)
	for tick in 80:
		positron_single.fx.update(0.03)
	var capital_damage: float = capital_total_before - positron_capital.hp - positron_capital.sh
	var capital_positron_ok: bool = capital_damage > 900.0 and positron_capital.sh <= 0.0 and positron_capital.hp < positron_capital.maxhp
	print("Heimdall positron vs Dominion: total health+shield damage=%.1f, shield broken=%s, pass=%s" % [capital_damage, positron_capital.sh <= 0.0, capital_positron_ok])
	if not capital_positron_ok:
		fails += 1
	positron_single.dispose()

	var positron_sweep := Sim.new("normal", false, {"campaign": true, "blue_flag": false, "red_flag": false})
	var positron_sweep_ship: Ent.Unit = positron_sweep.spawn("blue", "heimdall", Vector2(DB.CX, 1100.0), -0.14)[0]
	positron_sweep_ship.vel = Vector2.ZERO
	var sweep_targets: Array = []
	for x_offset in [-42.0, 0.0, 42.0]:
		var large_target: Ent.Unit = positron_sweep.spawn("red", "bastion", Vector2(DB.CX + x_offset, 700.0), PI)[0]
		large_target.vel = Vector2.ZERO
		sweep_targets.append(large_target)
	positron_sweep.fx.view = Rect2(0.0, 0.0, DB.W, DB.H)
	var sweep_before: Array = sweep_targets.map(func(e): return float(e.hp) + float(e.sh))
	positron_sweep.fire_weapon(positron_sweep_ship, positron_sweep_ship.def.w[0], sweep_targets[1])
	for tick in 87:
		positron_sweep.fx.update(0.03)
	for tick in 80:
		positron_sweep_ship.rot = lerpf(-0.14, 0.14, float(tick) / 79.0)
		positron_sweep.fx.update(0.03)
	var sweep_hit_count := 0
	var sweep_damage_total := 0.0
	for target_index in sweep_targets.size():
		var dealt: float = sweep_before[target_index] - float(sweep_targets[target_index].hp) - float(sweep_targets[target_index].sh)
		if dealt > 20.0:
			sweep_hit_count += 1
		sweep_damage_total += dealt
	var multi_large_positron_ok: bool = sweep_hit_count == 3 and sweep_damage_total > 300.0
	print("Heimdall sweeping positron vs 3 large ships: hit=%d/3, total damage=%.1f, pass=%s" % [sweep_hit_count, sweep_damage_total, multi_large_positron_ok])
	if not multi_large_positron_ok:
		fails += 1
	positron_sweep.dispose()

	var positron_cluster := Sim.new("normal", false, {"campaign": true, "blue_flag": false, "red_flag": false})
	var positron_cluster_ship: Ent.Unit = positron_cluster.spawn("blue", "heimdall", Vector2(DB.CX, 1100.0), 0.0)[0]
	positron_cluster_ship.vel = Vector2.ZERO
	var clustered_targets: Array = []
	for x_offset in [-20.0, 0.0, 20.0]:
		var clustered: Ent.Unit = positron_cluster.spawn("red", "bastion", Vector2(DB.CX + x_offset, 700.0), PI)[0]
		clustered.vel = Vector2.ZERO
		clustered_targets.append(clustered)
	positron_cluster.fx.view = Rect2(0.0, 0.0, DB.W, DB.H)
	var cluster_before: Array = clustered_targets.map(func(e): return float(e.hp) + float(e.sh))
	positron_cluster.fire_weapon(positron_cluster_ship, positron_cluster_ship.def.w[0], clustered_targets[1])
	for tick in 87:
		positron_cluster.fx.update(0.03)
	for tick in 80:
		positron_cluster.fx.update(0.03)
	var cluster_hit_count := 0
	for target_index in clustered_targets.size():
		var dealt: float = cluster_before[target_index] - float(clustered_targets[target_index].hp) - float(clustered_targets[target_index].sh)
		if dealt > 100.0:
			cluster_hit_count += 1
	var cluster_positron_ok: bool = cluster_hit_count == 3
	print("Heimdall positron vs tight formation: hit=%d/3, pass=%s" % [cluster_hit_count, cluster_positron_ok])
	if not cluster_positron_ok:
		fails += 1
	positron_cluster.dispose()

	var positron_abort := Sim.new("normal", false, {"campaign": true, "blue_flag": false, "red_flag": false})
	var abort_ship: Ent.Unit = positron_abort.spawn("blue", "heimdall", Vector2(DB.CX, 1100.0), 0.0)[0]
	var abort_target: Ent.Unit = positron_abort.spawn("red", "dominion", Vector2(DB.CX, 700.0), PI)[0]
	positron_abort.fire_weapon(abort_ship, abort_ship.def.w[0], abort_target)
	abort_target.alive = false
	for tick in 90:
		positron_abort.fx.update(0.03)
	var target_loss_cleanup_ok: bool = positron_abort.fx.charges.is_empty() and positron_abort.fx.beams.is_empty()
	print("Heimdall positron target-loss cancellation: charge and beam cleaned=%s" % target_loss_cleanup_ok)
	if not target_loss_cleanup_ok:
		fails += 1
	positron_abort.dispose()

	var positron_interrupt := Sim.new("normal", false, {"campaign": true, "blue_flag": false, "red_flag": false})
	var interrupt_ship: Ent.Unit = positron_interrupt.spawn("blue", "heimdall", Vector2(DB.CX, 1100.0), 0.0)[0]
	var interrupt_target: Ent.Unit = positron_interrupt.spawn("red", "dominion", Vector2(DB.CX, 700.0), PI)[0]
	positron_interrupt.fire_weapon(interrupt_ship, interrupt_ship.def.w[0], interrupt_target)
	for tick in 90:
		positron_interrupt.fx.update(0.03)
	var positron_lance_started := false
	for active_beam in positron_interrupt.fx.beams:
		if active_beam.get("k", "") == "lance" and active_beam.get("style", "") == "positron":
			positron_lance_started = true
	interrupt_ship.alive = false
	positron_interrupt.fx.update(0.03)
	var positron_lance_remaining := false
	for active_beam in positron_interrupt.fx.beams:
		if active_beam.get("k", "") == "lance" and active_beam.get("style", "") == "positron":
			positron_lance_remaining = true
	var beam_interrupt_cleanup_ok: bool = positron_lance_started and not positron_lance_remaining
	print("Heimdall positron owner interruption: active beam removed immediately=%s" % beam_interrupt_cleanup_ok)
	if not beam_interrupt_cleanup_ok:
		fails += 1
	positron_interrupt.dispose()
	
	print("RESULT ", "FAIL" if fails else "PASS")
	get_tree().quit(1 if fails else 0)
