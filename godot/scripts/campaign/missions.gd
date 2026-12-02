class_name Missions
extends RefCounted
## Missions: allied bases post offers (two per base, refreshed every few turns); you can hold three at once.
## Each has a target sector, a turn limit and a reward. Progress comes from the campaign (turns, ownership,
## visits) and from live battles (aces destroyed, black boxes, convoy ships, the Maw).
## Mission dict: {id, kind, title, target, turns, need, got, reward: {scrap, tech, module, ship, special}, ...}

const MAX_ACTIVE := 3
const KINDS := {
	"escort": {"name": "Escort convoy", "glyph": "fleet"},
	"hold": {"name": "Hold the line", "glyph": "hold"},
	"bounty": {"name": "Bounty", "glyph": "front"},
	"sabotage": {"name": "Sabotage", "glyph": "boost"},
	"rescue": {"name": "Rescue", "glyph": "distress"},
	"recon": {"name": "Recon", "glyph": "starmap"},
	"clanwar": {"name": "Clan war", "glyph": "pirate"},
	"salvage": {"name": "Salvage op", "glyph": "scrap"},
	"deploy": {"name": "Escort the Concordia", "glyph": "build"},
	"lab": {"name": "Raid research lab", "glyph": "research"},
	"rift": {"name": "Close the terror rift", "glyph": "distress"},
	"construct": {"name": "Guard construction", "glyph": "build"},
}
const BUILD_OPTS := ["heavydock", "defense", "lab", "miningdock", "artillery", "torpedo", "plasmabat", "silo", "raytower"]

## Offers posted at an allied base (regenerated every 6 turns).
static func offers_at(camp, node_id: int) -> Array:
	var n: Dictionary = camp.nodes[node_id]
	if camp.side_structs(n, Campaign.TEAM_ALLY).is_empty():
		return []
	var stamp: int = camp.offer_turn.get(node_id, -99)
	if camp.turn - stamp >= 6 or not camp.offers.has(node_id):
		camp.offer_turn[node_id] = camp.turn
		var list: Array = []
		var kinds: Array = KINDS.keys().filter(func(k): return k != "deploy" and k != "rift" and k != "construct")
		kinds = _shuffle_with_campaign_rng(camp, kinds)
		for k in kinds:
			if list.size() >= 2:
				break
			var m := make(camp, k, node_id)
			if not m.is_empty():
				list.append(m)
		# new battle stations ask for help building up their sector
		if n.kind != "home" and camp.side_structs(n, Campaign.TEAM_ALLY).size() < 5 and not camp.missions.any(func(x): return x.kind == "construct" and x.target == node_id):
			var c := make(camp, "construct", node_id)
			if not c.is_empty():
				list.push_front(c)
		camp.offers[node_id] = list
	# the home station always posts the next expansion when a Concordia is ready
	var cur: Array = camp.offers[node_id]
	if node_id == camp.home and camp.expand_ready and not cur.any(func(x): return x.kind == "deploy") and not camp.missions.any(func(x): return x.kind == "deploy"):
		var d := make(camp, "deploy", node_id)
		if not d.is_empty():
			d.title = "Expansion: escort the Concordia"
			cur.push_front(d)
	return cur

## Fisher-Yates shuffle driven only by the campaign seed. Mission boards must replay identically.
static func _shuffle_with_campaign_rng(camp, values: Array) -> Array:
	var shuffled := values.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j: int = camp.rng.randi_range(0, i)
		var swap = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = swap
	return shuffled

static func _within(camp, from: int, lo: int, hi: int, filt: Callable) -> Array:
	var out: Array = []
	for n in camp.nodes:
		if n.id == from or n.id == camp.player.node:
			continue
		var d: int = camp._path(from, n.id).size()
		if d >= lo and d <= hi and filt.call(n):
			out.append(n.id)
	return out

static func make(camp, kind: String, base: int) -> Dictionary:
	var m := {"id": camp.rng.randi(), "kind": kind, "title": KINDS[kind].name, "target": -1, "turns": 5, "need": 1, "got": 0,
		"reward": {"scrap": 0, "tech": 0, "module": "", "ship": "", "special": "", "rp": 0}, "base": base}
	var pick := func(arr: Array) -> int: return -1 if arr.is_empty() else arr[camp.rng.randi() % arr.size()]
	match kind:
		"escort":
			m.target = pick.call(_within(camp, base, 1, 2, func(n): return n.owner != Campaign.TEAM_ENEMY))
			m.need = 2
			m.turns = 4
			m.reward.scrap = 160
			m.reward.special = "dock"
			m.reward.module = _rand_module(camp)
		"hold":
			m.target = pick.call(_within(camp, base, 0, 2, func(n): return n.owner == Campaign.TEAM_ALLY and n.kind != "home"))
			m.turns = 3
			m.reward.rp = 1
			m.reward.special = "largedock"
		"bounty":
			m.target = pick.call(_within(camp, base, 2, 4, func(n): return n.id != camp.capital))
			m.ace = Sim.ACE_NAMES[camp.rng.randi() % Sim.ACE_NAMES.size()]
			m.title = "Bounty: " + str(m.ace)
			m.turns = 7
			m.reward.tech = 2
			m.reward.ship = "vanguard"
		"sabotage":
			m.target = pick.call(_within(camp, base, 1, 5, func(n): return n.owner == Campaign.TEAM_ENEMY and n.id != camp.capital and n.structs.any(func(s): return Campaign.DOCKS.has(s.id))))
			m.turns = 6
			m.reward.scrap = 120
			m.reward.special = "delay"
		"rescue":
			m.target = pick.call(_within(camp, base, 1, 3, func(n): return n.owner == "neutral"))
			m.turns = 4
			m.reward.ship = "paladin"
		"recon":
			var fog: Array = camp.nodes.filter(func(n): return not camp.is_known(n.id) and n.id != camp.capital).map(func(n): return n.id)
			if fog.size() < 3:
				return {}
			fog = _shuffle_with_campaign_rng(camp, fog)
			m.nodes = fog.slice(0, 3)
			m.target = m.nodes[0]
			m.need = 3
			m.turns = 9
			m.reward.rp = 2
			m.reward.special = "reveal"
		"clanwar":
			m.target = pick.call(camp.nodes.filter(func(n): return n.get("hideout", false)).map(func(n): return n.id))
			m.turns = 10
			m.reward.tech = 2
			m.reward.rp = 2
			m.reward.module = _rand_module(camp)
		"rift":
			m.target = base
			m.turns = 14
			m.reward.tech = 3
			m.reward.rp = 2
			m.reward.scrap = 250
		"lab":
			m.target = pick.call(_within(camp, base, 1, 6, func(n): return n.owner == Campaign.TEAM_ENEMY and camp.side_structs(n, Campaign.TEAM_ENEMY).any(func(s): return s.id == "lab")))
			m.turns = 7
			m.reward.rp = 1
			m.reward.special = "tech_delay"
		"deploy":
			m.target = camp._open_sector(base)
			m.turns = 10
			m.need = 1
			m.base_count = camp.nodes.filter(func(n): return n.id != camp.home and camp.side_structs(n, Campaign.TEAM_ALLY).any(func(s): return s.id == "citadel")).size()
			m.reward.scrap = 120
			m.reward.tech = 2
		"construct":
			var n0: Dictionary = camp.nodes[base]
			var have: Array = camp.side_structs(n0, Campaign.TEAM_ALLY).map(func(s): return s.id)
			var opts: Array = BUILD_OPTS.filter(func(id): return not have.has(id) or id == "defense")
			if opts.is_empty():
				return {}
			m.target = base
			m.build = opts[camp.rng.randi() % opts.size()]
			m.title = "Build %s" % str(Campaign.CAMP_NAMES.get(m.build, DB.stations[m.build].name if DB.stations.has(m.build) else m.build))
			m.need = 2
			m.turns = 6
			m.reward.scrap = 60
			m.reward.special = "build"
		"salvage":
			m.target = pick.call(_within(camp, base, 1, 3, func(n): return n.owner == "neutral"))
			m.need = 3
			m.turns = 5
			m.reward.rp = 1
			m.reward.scrap = 80
	m.brief = _brief_for(kind)
	if m.target < 0:
		return {}
	return m

static func _brief_for(kind: String) -> String:
	return {
		"escort": "Keep the convoy alive until it completes its route. Losses count against the objective.",
		"hold": "Defend the allied sector until the operation timer expires. Losing the node fails the contract.",
		"bounty": "Find and destroy the named ace. The target fleet is expected to move toward the marked sector.",
		"sabotage": "Capture the sector or destroy its enemy dock structure to disrupt hostile fleet production.",
		"rescue": "Reach the stranded pilot and keep the rescue ship alive until it can join your fleet.",
		"recon": "Visit all three marked unknown sectors to complete the survey.",
		"clanwar": "Locate and destroy the Rust Clan hideout. Expect pirate raiders defending their salvage territory.",
		"salvage": "Recover the required black boxes from the marked sector before the contract expires.",
		"deploy": "Escort the Concordia task group to the target and keep the sector clear while it establishes a new allied base.",
		"lab": "Capture the research sector or destroy its enemy laboratory to interrupt hostile technology development.",
		"rift": "Travel to the marked rift and destroy its anchor structure to seal the breach.",
		"construct": "Remain in the allied sector and keep enemy ships out while construction progresses."
	}.get(kind, "Complete the assigned operation at the marked sector.")


static func _rand_module(camp) -> String:
	var ids: Array = Engineering.MODULES.keys()
	return ids[camp.rng.randi() % ids.size()]

## Take an offer. Sets up whatever the mission needs in the campaign (a bounty fleet, a stranded ship, ...).
static func accept(camp, base: int, idx: int) -> String:
	if camp.missions.size() >= MAX_ACTIVE:
		return "You already hold %d missions" % MAX_ACTIVE
	var list: Array = camp.offers.get(base, [])
	if idx < 0 or idx >= list.size():
		return "Offer gone"
	var m: Dictionary = list[idx]
	list.remove_at(idx)
	match m.kind:
		"bounty":
			var f: Dictionary = camp._add_fleet(Campaign.TEAM_ENEMY, m.target, ["lancer", "aegis"], true)
			f.ships.push_front({"id": "vanguard", "dmg": 0.0, "ace": m.ace})
		"hold":
			var src: int = camp._nearest(m.target, Campaign.TEAM_ENEMY)
			if src >= 0:
				var a: Dictionary = camp._add_fleet(Campaign.TEAM_ENEMY, src, ["vanguard", "lancer", "hornet", "wasp"])
				camp._send(a, m.target)
		"rescue":
			var r: Dictionary = camp._add_fleet(Campaign.TEAM_ALLY, m.target, [], true)
			r.ships = [{"id": "paladin", "dmg": Campaign.ship_hp("paladin") * 0.6}]
			r["rescue"] = m.id
			m.fleet = r.id
			camp._add_fleet(Campaign.TEAM_ENEMY, m.target, ["wasp", "lancer"], true)
		"deploy":
			var tg: Dictionary = camp.launch_concordia(m.target)
			m.fleet = tg.id
		"construct":
			# the enemy hears about the build and may send a raid
			var src2: int = camp._nearest(m.target, Campaign.TEAM_ENEMY)
			if src2 >= 0 and camp.rng.randf() < 0.6:
				var a2: Dictionary = camp._add_fleet(Campaign.TEAM_ENEMY, src2, ["wasp", "lancer", "aegis"])
				camp._send(a2, m.target)
	camp.known[m.target] = true
	camp.missions.append(m)
	camp._log("Mission accepted: %s (%s, %d turns)." % [m.title, camp.nodes[m.target].name, m.turns])
	return ""

## Black boxes still to find in a sector (salvage missions).
static func boxes_for(camp, node_id: int) -> int:
	var c := 0
	for m in camp.missions:
		if m.kind == "salvage" and m.target == node_id:
			c += m.need - m.got
	return c

static func add_boxes(camp, node_id: int, n: int) -> void:
	for m in camp.missions:
		if m.kind == "salvage" and m.target == node_id:
			m.got = mini(m.need, m.got + n)

## Escort: is a convoy due to run in this sector?
static func convoy_for(camp, node_id: int) -> bool:
	return camp.missions.any(func(m): return m.kind == "escort" and m.target == node_id)

static func convoy_result(camp, node_id: int, arrived: int, lost: int) -> void:
	for m in camp.missions:
		if m.kind == "escort" and m.target == node_id:
			m.got += arrived
			m["lost"] = int(m.get("lost", 0)) + lost

## One turn passes.
static func tick(camp) -> void:
	for m in camp.missions:
		m.turns -= 1
		# construction advances each turn you guard the sector with no enemy ships in it
		if m.kind == "construct" and camp.player.node == m.target and camp.ships_at(Campaign.TEAM_ENEMY, m.target).is_empty():
			m.got += 1
	check(camp)

## Resolve finished and failed missions. `sim` is the live battle when there is one.
static func check(camp, sim = null) -> void:
	for m in camp.missions.duplicate():
		var done := false
		var failed := false
		match m.kind:
			"escort":
				done = m.got >= m.need
				failed = int(m.get("lost", 0)) >= 2
			"hold":
				failed = camp.nodes[m.target].owner != Campaign.TEAM_ALLY
				done = not failed and m.turns <= 0
			"bounty":
				done = camp.aces_killed.has(m.ace)
			"sabotage":
				var n: Dictionary = camp.nodes[m.target]
				done = n.owner != Campaign.TEAM_ENEMY or not camp.side_structs(n, Campaign.TEAM_ENEMY).any(func(s): return Campaign.DOCKS.has(s.id))
			"rescue":
				var alive: bool = camp.fleets.any(func(f): return f.get("rescue", -1) == m.id and not f.ships.is_empty())
				if sim != null and camp.player.node == m.target:
					alive = alive or sim.units.any(func(u): return u.alive and u.team == "blue" and u.ship == "paladin" and not u.wing)
				done = alive and camp.player.node == m.target
				failed = not alive
			"recon":
				m.got = m.nodes.filter(func(id): return camp.visited.has(id)).size()
				done = m.got >= m.need
			"clanwar":
				done = not camp.nodes[m.target].get("hideout", false)
			"salvage":
				done = m.got >= m.need
			"construct":
				failed = camp.nodes[m.target].owner != Campaign.TEAM_ALLY
				done = not failed and m.got >= m.need
			"rift":
				done = not camp.nodes[m.target].get("rift", false)
			"lab":
				var ln: Dictionary = camp.nodes[m.target]
				done = not camp.side_structs(ln, Campaign.TEAM_ENEMY).any(func(s): return s.id == "lab")
			"deploy":
				failed = m.has("fleet") and not camp.fleets.any(func(f): return f.id == m.fleet and f.get("mcv", false) and not f.ships.is_empty())
				done = camp.nodes.filter(func(n): return n.id != camp.home and camp.side_structs(n, Campaign.TEAM_ALLY).any(func(s): return s.id == "citadel")).size() > int(m.get("base_count", 0))
		if done:
			_reward(camp, m, sim)
			camp.missions.erase(m)
			camp.news.append(["MISSION COMPLETE: " + str(m.title).to_upper(), Color("#2fa86a")])
			camp._log("Mission complete: %s." % m.title)
		elif failed or m.turns <= 0:
			camp.missions.erase(m)
			if m.kind == "deploy":
				# the Concordia was lost (or never arrived): the yards at home ready another one
				camp.expand_ready = true
				camp.offers.erase(camp.home)
			camp.news.append(["MISSION FAILED: " + str(m.title).to_upper(), Color("#8a94a3")])
			camp._log("Mission failed: %s." % m.title)

static func _reward(camp, m: Dictionary, sim) -> void:
	var r: Dictionary = m.reward
	if sim != null:
		sim.salvage += r.scrap
		sim.tech += r.tech
		camp.salvage = sim.salvage
		camp.tech = sim.tech
	else:
		camp.salvage += r.scrap
		camp.tech += r.tech
	if r.module != "":
		if camp.eng.cargo.size() < Engineering.cargo_cap(camp.eng):
			camp.eng.cargo.append(r.module)
		else:
			camp.salvage += int(Engineering.MODULES[r.module].price / 2)
	if r.ship != "":
		if m.kind == "rescue" and sim != null:
			for u in sim.units:
				if u.alive and u.team == "blue" and u.ship == "paladin" and not u.wing:
					u.wing = true   # the rescued battleship joins your private fleet
					break
		elif m.kind == "rescue":
			for f in camp.fleets:
				if f.get("rescue", -1) == m.id:
					f.ships = []
			camp.player.wing.append({"id": r.ship, "dmg": 0.0})
		else:
			camp.player.wing.append({"id": r.ship, "dmg": 0.0})
			if sim != null:
				sim.spawn_group("blue", [{"id": r.ship, "dmg": 0.0}], sim.captain.pos.y if sim.captain != null else DB.H * 0.7, true, true)
		camp.fleets = camp.fleets.filter(func(f): return not f.ships.is_empty())
	camp.rp += int(r.get("rp", 0))
	match r.special:
		"delay":
			camp.armada_skip += 1
		"tech_delay":
			camp.enemy_tech_t += 5
		"dock", "largedock":
			var bn: Dictionary = camp.nodes[m.base]
			if bn.owner == Campaign.TEAM_ALLY:
				var sid: String = "heavydock" if r.special == "dock" else "capyard"
				bn.structs.append({"id": sid, "hp": float(Campaign.S_HP[sid])})
				camp.news.append(["%s BUILT AT %s" % [Campaign.CAMP_NAMES[sid].to_upper(), bn.name.to_upper()], Color("#1fd4c8")])
		"build":
			var cn: Dictionary = camp.nodes[m.target]
			if cn.owner == Campaign.TEAM_ALLY:
				cn.structs.append({"id": m.build, "hp": float(Campaign.S_HP.get(m.build, 400))})
				camp.news.append(["%s BUILT AT %s" % [str(Campaign.CAMP_NAMES.get(m.build, m.build)).to_upper(), cn.name.to_upper()], Color("#1fd4c8")])
		"reveal":
			camp.known[camp.capital] = true
			for l in camp.nodes[camp.capital].links:
				camp.known[l] = true
		"shipyard":
			var n: Dictionary = camp.nodes[m.target]
			if n.owner == Campaign.TEAM_ALLY and not n.structs.any(func(s): return Campaign.DOCKS.has(s.id)):
				n.structs.append({"id": "heavydock", "hp": float(Campaign.S_HP.heavydock)})
