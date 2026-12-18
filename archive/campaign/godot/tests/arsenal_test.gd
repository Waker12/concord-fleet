extends Node
## Weapons check: the new medium hulls and weapon stations fire their tiered weapons (photon torpedoes,
## plasma, piercing rail, missile racks, warheads, death rays) and the captain's weapon upgrades apply.
## Run: godot --headless --path . tests/arsenal_test.tscn
func _ready() -> void:
	var fails := 0
	var camp := Campaign.new(4)
	camp.player.wing = []
	var sim: Sim = CampaignBridge.make_sim(camp, "normal")
	var mid: Vector2 = sim.captain.pos + Vector2(0, -200)
	var blue: Array = []
	var i := 0
	for sid in ["tempest", "cinder", "pike", "harrier"]:
		blue.append_array(sim.spawn("blue", sid, mid + Vector2(-90 + i * 60, 150), 0.0))
		i += 1
	var red: Array = []
	for k in 6:
		red.append_array(sim.spawn("red", "vanguard", mid + Vector2(-120 + k * 48, -120), PI))
	var sts: Array = []
	for sid in ["torpedo", "plasmabat", "silo", "raytower"]:
		var st: Ent.Station = sim.add_station("red", "t_" + sid, sid, "", 1.0, mid + Vector2(-150 + sts.size() * 100, -330))
		st.build = 1.0
		sts.append(st)
	var hp0 := 0.0
	for u in red:
		hp0 += u.hp + u.sh
	var bhp0 := 0.0
	for u in blue:
		bhp0 += u.hp + u.sh
	for f in 30 * 45:
		sim.update(1.0 / 30.0)
	var hp1 := 0.0
	for u in red:
		hp1 += maxf(0.0, u.hp) + maxf(0.0, u.sh) if u.alive else 0.0
	var bhp1 := 0.0
	for u in blue:
		bhp1 += maxf(0.0, u.hp) + maxf(0.0, u.sh) if u.alive else 0.0
	print("medium hulls dealt %d, weapon stations + vanguards dealt %d, shots %s" % [int(hp0 - hp1), int(bhp0 - bhp1), sim.shots_by])
	for wt in ["photon", "megaplasma", "cannon", "missiles", "nuke", "deathray"]:
		if int(sim.shots_by.get(wt, 0)) == 0:
			printerr("never fired: " + wt)
			fails += 1
	# captain refit: heavy modules need a bigger frame; upgrades change the fitted weapon
	var e := Engineering.fresh()
	e.cargo = ["deathray", "warhead"]
	var refused := Engineering.fit_at(e, 0, "w", 0)
	e.tier = 5
	Engineering._sync_slots(e)
	var ok_fit := Engineering.fit_at(e, 0, "w", 0) == "" and Engineering.fit_at(e, 0, "w", 1) == ""
	Engineering.upgrade_weapon(e, "deathray", "ms")
	Engineering.upgrade_weapon(e, "deathray", "rl")
	Engineering.upgrade_weapon(e, "warhead", "hl")
	Engineering.upgrade_weapon(e, "warhead", "rg")
	var d := {"hp": 1000.0, "sh": 500.0, "rng": 300.0, "w": []}
	var hull := {"turrets": []}
	Engineering.apply(d, hull, e)
	var dr: Dictionary = d.w.filter(func(w): return w.mod == "deathray")[0]
	var wh: Dictionary = d.w.filter(func(w): return w.mod == "warhead")[0]
	var up_ok: bool = dr.ms == 1 and dr.cd < 13.0 and wh.hk > 1.0 and d.rng > 300.0
	print("refit: Mk1 refused='%s', Mk5 fit=%s, upgrades applied=%s (ray cd %.1f, warhead hull x%.1f, range %d)" % [refused, ok_fit, up_ok, dr.cd, wh.hk, int(d.rng)])
	if refused == "" or not ok_fit or not up_ok:
		fails += 1
	# the captain actually fires the refit weapons in a battle
	var camp2 := Campaign.new(4)
	camp2.player.wing = []
	var cs: Sim = CampaignBridge.make_sim(camp2, "normal")
	var cap = cs.captain
	if cap != null:
		cs.refit_captain(e)
		for k in 3:
			cs.spawn("red", "bastion", cap.pos + Vector2(-80 + k * 80, -260), PI)
		var rhp0 := 0.0
		for u in cs.units:
			if u.team == "red":
				rhp0 += u.hp + u.sh
		for f in 30 * 30:
			cs.update(1.0 / 30.0)
		var rhp1 := 0.0
		for u in cs.units:
			if u.team == "red" and u.alive:
				rhp1 += u.hp + u.sh
		print("captain with death ray + warhead dealt %d, shots %s" % [int(rhp0 - rhp1), cs.shots_by])
		if int(cs.shots_by.get("deathray", 0)) == 0 or int(cs.shots_by.get("nuke", 0)) == 0:
			fails += 1
	print("RESULT ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(1 if fails else 0)
