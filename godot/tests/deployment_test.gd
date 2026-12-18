extends FleetTestBase
## Deployment / transit controller regression: reservations, simultaneous arrivals, bounds and
## structures, interruption, idempotent reconciliation, identity / damage and warp-out.

const MIXED := ["wasp", "wasp", "vanguard", "falchion", "prism", "paladin", "bastion", "leviathan", "heimdall"]

func _ready() -> void:
	_reservations()
	_simultaneous()
	_bounds_and_structures()
	_interruption()
	_reconcile_idempotent()
	_identity_and_damage()
	_warp_out()
	_entry_direction()
	finish("deployment_test")

func _ledger(ids: Array) -> Array:
	return ids.map(func(i): return {"id": i, "dmg": 0.0})

func _pairwise_clear(units: Array, frac := 0.8) -> bool:
	for i in units.size():
		for j in range(i + 1, units.size()):
			if units[i].pos.distance_to(units[j].pos) < (units[i].rad + units[j].rad) * frac:
				return false
	return true

func _reservations() -> void:
	var sim := bare({"width": 1800.0})
	var r: Dictionary = sim.deploy.arrive("blue", _ledger(MIXED), {"at": Vector2(DB.CX, DB.H * 0.8), "tag": 21})
	var reserved: Array = sim.deploy.arrivals.filter(func(a): return a.tag == 21)
	check("reservation: every hull has a position before any effect starts",
		reserved.size() == MIXED.size() and reserved.all(func(a): return a.pos != Vector2.INF), "%d reserved" % reserved.size())
	var clear := true
	for i in reserved.size():
		for j in range(i + 1, reserved.size()):
			if reserved[i].pos.distance_to(reserved[j].pos) < reserved[i].rad + reserved[j].rad:
				clear = false
	check("reservation: reserved hulls do not overlap (mixed classes)", clear)
	check("reservation: nothing exists in the sim until its arrival time", live(sim, "blue").is_empty())
	var times: Array = reserved.map(func(a): return a.t)
	times.sort()
	var distinct := {}
	for t in times:
		distinct[snappedf(t, 0.05)] = true
	check("reservation: arrivals are staggered", distinct.size() >= MIXED.size() / 2, "%d distinct" % distinct.size())
	run(sim, 20.0)
	var us: Array = live(sim, "blue")
	check("reservation: all hulls arrive exactly once", us.size() == MIXED.size(), "%d" % us.size())
	check("reservation: arrived hulls are collision-free", _pairwise_clear(us))
	check("reservation: the arrival ledger is empty afterwards", sim.deploy.arrivals.is_empty() and sim.deploy.failed.is_empty())
	var cap: Ent.Unit = us.filter(func(u): return u.ship == "heimdall")[0]
	var light: Ent.Unit = us.filter(func(u): return u.ship == "wasp")[0]
	check("reservation: capitals take longer to arrive than lights", Deployment.ARRIVE_T.capital > Deployment.ARRIVE_T.light and cap.rad > light.rad)

func _simultaneous() -> void:
	var sim := bare({"width": 1800.0})
	sim.deploy.arrive("blue", _ledger(MIXED.slice(0, 5)), {"at": Vector2(DB.CX, DB.H * 0.8), "tag": 31})
	sim.deploy.arrive("blue", _ledger(MIXED.slice(3, 8)), {"at": Vector2(DB.CX + 60.0, DB.H * 0.8), "tag": 32})
	sim.deploy.arrive("red", _ledger(MIXED.slice(0, 5)), {"at": Vector2(DB.CX, DB.H * 0.25), "tag": 33})
	run(sim, 25.0)
	var us: Array = sim.units.filter(func(u): return u.alive and u.warp_t <= 0.0)
	check("simultaneous: three overlapping groups all arrive", us.size() == 15, "%d" % us.size())
	var overlap := 0
	for i in us.size():
		for j in range(i + 1, us.size()):
			if us[i].pos.distance_to(us[j].pos) < (us[i].rad + us[j].rad) * 0.5:
				overlap += 1
	check("simultaneous: no hull lands inside another", overlap == 0, str(overlap))
	var close_a: Array = ships(sim, "blue", ["vanguard", "aegis"], Vector2(DB.CX - 500.0, DB.H * 0.6), 34)
	var close_b: Array = ships(sim, "blue", ["lancer", "wasp"], Vector2(DB.CX - 500.0, DB.H * 0.6) + Vector2(140.0, 0.0), 35)
	check("simultaneous: tagged fleets landing within 260 px of each other keep separate identities",
		sim.fleets.fleet_for_tag("blue", 34) != null and sim.fleets.fleet_for_tag("blue", 35) != null
		and close_a.all(func(u): return u.fleet_id == sim.fleets.fleet_for_tag("blue", 34).id)
		and close_b.all(func(u): return u.fleet_id == sim.fleets.fleet_for_tag("blue", 35).id))
	check("simultaneous: separate campaign ids stay separate fleets", sim.fleets.fleet_for_tag("blue", 31) != sim.fleets.fleet_for_tag("blue", 32))

func _bounds_and_structures() -> void:
	var sim := bare({"width": 1800.0, "blue_flag": true, "red_flag": true})
	var edge := Vector2(40.0, DB.H - 30.0)
	sim.deploy.arrive("blue", _ledger(MIXED.slice(0, 6)), {"at": edge, "tag": 41, "instant": true})
	var st: Ent.Station = sim.stations.filter(func(s): return s.team == "blue")[0] if not sim.stations.filter(func(s): return s.team == "blue").is_empty() else null
	var blocked: Array = []
	if st != null:
		blocked = sim.deploy.arrive("blue", _ledger(["paladin", "vanguard"]), {"at": st.pos, "tag": 42, "instant": true}).units
	run(sim, 4.0)
	var us: Array = live(sim, "blue")
	var inside: bool = us.all(func(u): return u.pos.x >= u.rad * 0.5 and u.pos.x <= DB.W - u.rad * 0.5 and u.pos.y >= u.rad * 0.5 and u.pos.y <= DB.H - u.rad * 0.5)
	check("bounds: hulls are placed inside the arena even for edge arrivals", inside)
	if st != null:
		var clear := true
		for u in blocked:
			if u.alive and u.pos.distance_to(st.pos) < st.rad + u.rad * 0.5:
				clear = false
		check("structures: arrivals aimed at a structure are placed clear of it", clear)

func _interruption() -> void:
	var sim := bare()
	sim.deploy.arrive("blue", _ledger(MIXED.slice(0, 5)), {"at": Vector2(DB.CX, DB.H * 0.8), "tag": 51})
	run(sim, 0.5)
	sim.deploy.cancel_tag(51)
	run(sim, 15.0)
	check("interrupt: a cancelled arrival never materialises or leaks a pending hull",
		live(sim, "blue").size() <= 1 and sim.deploy.pending_for_tag(51).is_empty())
	var sim2 := bare()
	sim2.deploy.arrive("blue", _ledger(MIXED.slice(0, 5)), {"at": Vector2(DB.CX, DB.H * 0.8), "tag": 52})
	run(sim2, 0.3)
	sim2.deploy.cancel_unless_local([99])
	run(sim2, 10.0)
	check("interrupt: leaving the sector cancels non-local arrivals", sim2.deploy.pending_for_tag(52).is_empty() and live(sim2, "blue").size() <= 1)
	var sim3 := bare()
	sim3.deploy.arrive("blue", _ledger(MIXED.slice(0, 5)), {"at": Vector2(DB.CX, DB.H * 0.8), "tag": 53, "stagger": 3.0})
	run(sim3, 2.0)
	var mid: int = live(sim3, "blue").size()
	var pend: int = sim3.deploy.pending_for_tag(53).size()
	check("delayed: staggered arrivals trickle in while the rest are still pending", mid < 5 and mid + pend == 5, "%d live + %d pending" % [mid, pend])

func _reconcile_idempotent() -> void:
	var sim := bare()
	var roster: Array = _ledger(MIXED.slice(0, 5))
	var counts: Array = []
	for i in 4:
		sim.deploy.reconcile("blue", 61, roster, {"mode": "line"})
		run(sim, 6.0 if i > 0 else 0.0)
		counts.append(live(sim, "blue").size() + sim.deploy.pending_for_tag(61).size())
	run(sim, 20.0)
	check("reconcile: repeated syncs never duplicate a ship", counts.all(func(c): return c == 5) and live(sim, "blue").size() == 5, str(counts))
	var shrunk: Array = roster.slice(0, 3)
	sim.deploy.reconcile("blue", 61, shrunk, {"mode": "line"})
	run(sim, 20.0)
	check("reconcile: a smaller roster withdraws the surplus", live(sim, "blue").size() == 3, "%d" % live(sim, "blue").size())

func _identity_and_damage() -> void:
	var sim := bare()
	var ships: Array = [{"id": "wasp", "dmg": 20.0}, {"id": "vanguard", "dmg": 0.0, "vessel_name": "Test Resolve"}, {"id": "falchion", "dmg": 0.0, "ace": "Ace Tester"}]
	var us: Array = sim.deploy.arrive("blue", ships, {"at": Vector2(DB.CX, DB.H * 0.8), "tag": 71, "instant": true}).units
	var w: Ent.Unit = us.filter(func(u): return u.ship == "wasp")[0]
	var vg: Ent.Unit = us.filter(func(u): return u.ship == "vanguard")[0]
	var fc: Ent.Unit = us.filter(func(u): return u.ship == "falchion")[0]
	check("identity: every arrival carries its campaign fleet tag", us.all(func(u): return u.fleet_tag == 71))
	check("identity: campaign damage is applied on arrival", absf((w.maxhp - w.hp) - 20.0) < 1.0, "%.0f/%.0f" % [w.hp, w.maxhp])
	check("identity: named vessel and commander persist", vg.vessel_name == "Test Resolve" and fc.ace == "Ace Tester")

func _warp_out() -> void:
	var sim := bare()
	var us: Array = ships(sim, "blue", ["vanguard", "falchion", "paladin"], Vector2(DB.CX, DB.H * 0.8), 81)
	var hurt: Ent.Unit = us[0]
	hurt.hp = hurt.maxhp * 0.5
	sim.deploy.withdraw(hurt, "retreat")
	sim.deploy.withdraw(hurt, "retreat")   # a second order must not ledger it twice
	run(sim, 12.0)
	check("warp-out: the hull leaves the arena", not hurt.alive or hurt.leave_t >= 0.0 or not sim.units.has(hurt))
	var mine: Array = sim.deploy.departed.filter(func(d): return int(d.get("fleet_tag", -1)) == 81)
	check("warp-out: it is ledgered exactly once with damage and fleet id", mine.size() == 1 and mine[0].id == "vanguard" and absf(float(mine[0].dmg) - (float(DB.U.vanguard.get("hp", 300)) + float(DB.U.vanguard.get("sh", 0))) * (1.0 - hurt.hp / hurt.maxhp)) < 2.0,
		str(mine))
	var f: BattleFleets.Fleet = sim.fleets.fleet_for_tag("blue", 81)
	check("warp-out: the fleet no longer references the departed hull", f != null and not f.members.has(hurt))

func _entry_direction() -> void:
	var sim := bare({"width": 1800.0})
	var eb: Vector2 = sim.deploy.entry_point("blue", "line")
	var er: Vector2 = sim.deploy.entry_point("red", "line")
	check("entry: each side enters from its own half, facing the fight", eb.y > DB.H * 0.5 and er.y < DB.H * 0.5, "%s %s" % [str(eb.round()), str(er.round())])
	var h: Vector2 = sim.deploy.entry_heading("blue", eb)
	check("entry: heading points toward the hostile objective", h.y < 0.0)
