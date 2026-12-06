class_name StrategicAI
extends RefCounted
## Strategic Fleet Controller: every non-player fleet's campaign orders, for both factions and the
## neutral threats, from one planner that runs once per campaign turn.
##
## Principles
##  - Symmetric: the hostile side and your allies share the same doctrine code. Only their core node,
##    cadence and composition table differ (data in FACTION below).
##  - Slow and legible: fleets are STAGED (announced, assembling) and depart a turn later, then move
##    one hop per turn along the campaign graph. Nothing is placed on a node it did not travel to.
##  - Deterministic: every roll uses the campaign's seeded RNG, in a fixed iteration order, so the
##    same seed and the same player actions replay identically.
##  - No forced encounters: this controller only issues movement orders. Whether a contact becomes a
##    battle is decided by the campaign's turn resolution, never by a spawn here.
##
## Stateless on purpose: all state lives in the campaign (fleets, nodes, rng), so there is no
## controller object to serialise and save compatibility is untouched.

const ASSEMBLY_ORDER := [Campaign.TEAM_ENEMY, Campaign.TEAM_ALLY]
const THREAT_NODE_REACH := 2          # hops: hostile fleets this near count towards a node's threat
const HUNT_REACH := 3                 # hops: idle fleets pursue visible hostile fleets within this
const HUNT_MIN_RATIO := 0.9           # take a fight only at roughly even odds or better
const RETREAT_RATIO := 0.4            # a fleet outgunned worse than this falls back instead of fighting on
const MIN_TASK_FORCE := 2

## Per-faction doctrine data. `core` resolves at run time (it moves if the core falls).
const FACTION := {
	Campaign.TEAM_ENEMY: {"offset": Campaign.ARMADA_EVERY - 1, "doctrine": "invasion"},
	Campaign.TEAM_ALLY: {"offset": 3, "doctrine": "offensive"},
}

static func foe_of(team: String) -> String:
	return Campaign.TEAM_ALLY if team == Campaign.TEAM_ENEMY else Campaign.TEAM_ENEMY

static func core_of(c, team: String) -> int:
	return c.capital if team == Campaign.TEAM_ENEMY else c.home

## One call per turn, before movement and battles.
static func plan(c) -> void:
	for team in ASSEMBLY_ORDER:
		_assemble_offensive(c, team)
	for team in ASSEMBLY_ORDER:
		_detach_task_forces(c, team)
	c._launch_ready_fleets()
	_nemesis_hunter(c)
	_old_ones(c)
	_pirates(c)
	_posture(c)
	for team in ASSEMBLY_ORDER:
		_defend(c, team)

# ------------------------------------------------------------------ queries

static func active_doctrine(c, team: String, doctrine: String) -> bool:
	for f in c.fleets:
		if f.team == team and f.get("doctrine", "") == doctrine and not f.ships.is_empty() \
				and ["assembling", "travelling", "engaged"].has(f.get("status", "")):
			return true
	return false

## Hostile fleet strength heading for, or sitting within reach of, a node.
static func threat_to(c, node_id: int, team: String) -> float:
	var foe := foe_of(team)
	var t := 0.0
	for f in c.fleets:
		if f.team != foe or f.ships.is_empty():
			continue
		var toward: bool = f.get("goal", -1) == node_id or (not f.path.is_empty() and f.path[0] == node_id)
		if toward:
			t += c.fleet_power(f) * 2.0
		elif f.node == node_id:
			t += c.fleet_power(f)
		elif f.node != node_id and c.nodes[f.node].links.has(node_id) and f.get("status", "") == "travelling":
			t += c.fleet_power(f) * 0.5
	return t

static func defence_at(c, node_id: int, team: String) -> float:
	var p := 0.0
	for f in c.ships_at(team, node_id):
		p += c.fleet_power(f)
	for s in c.nodes[node_id].structs:
		p += float(Campaign.S_FIRE.get(s.id, 100)) * 0.4
	return p

static func fleet_hops(c, from: int, to: int) -> int:
	if from == to:
		return 0
	var p: Array = c._path(from, to)
	return p.size() if not p.is_empty() else 999

## Where an offensive should go. After the final-push turn it is the hostile core; before that it is the
## hostile node with the best value-for-effort: structures to take, minus distance and defence.
static func pick_objective(c, team: String, from: int) -> int:
	var foe := foe_of(team)
	if c.turn >= Campaign.FINAL_PUSH:
		var core := core_of(c, foe)
		if c.nodes[core].owner == foe:
			return core
	var best := -1
	var best_score := -INF
	for n in c.nodes:
		if n.owner != foe or n.id == from:
			continue
		var hops := fleet_hops(c, from, n.id)
		if hops >= 999:
			continue
		var score: float = float(n.structs.size()) * 2.0 - float(hops) * 3.0 - defence_at(c, n.id, foe) / 400.0
		if n.id == core_of(c, foe):
			score -= 2.0     # the core is last unless it is the only thing left
		if score > best_score:
			best_score = score
			best = n.id
	return best if best >= 0 else c._nearest(from, foe)

static func invasion_composition(c) -> Array:
	# One capital, two large hulls and an escort screen that grows with the war's phase.
	var capitals := ["heimdall", "minotaur", "dominion", "tyrant", "halo"]
	var larges := ["bastion", "hive", "leviathan", "paladin", "anvil", "condor"]
	var escorts := ["vanguard", "falchion", "hornet", "prism", "aegis", "lancer", "wasp", "pike", "tempest", "cinder", "harrier"]
	var ships: Array = [capitals[c.rng.randi_range(0, capitals.size() - 1)]]
	for i in 2:
		var pick: int = c.rng.randi_range(0, larges.size() - 1)
		ships.append(larges[pick])
		larges.remove_at(pick)
	for i in 4 + c.phase() * 2:
		ships.append(escorts[c.rng.randi_range(0, escorts.size() - 1)])
	return ships

# ------------------------------------------------------------------ assembly and task forces

static func _assemble_offensive(c, team: String) -> void:
	var spec: Dictionary = FACTION[team]
	var core := core_of(c, team)
	if c.turn % Campaign.ARMADA_EVERY != int(spec.offset) or c.nodes[core].owner != team:
		return
	if team == Campaign.TEAM_ENEMY and c.armada_skip > 0:
		c.armada_skip -= 1
		c._log("Sabotage disrupts the enemy invasion assembly at the capital.")
		return
	if active_doctrine(c, team, spec.doctrine):
		return
	var target := pick_objective(c, team, core)
	if target < 0:
		return
	if team == Campaign.TEAM_ENEMY:
		var invasion: Dictionary = c._add_fleet(team, core, invasion_composition(c))
		c._stage_fleet(invasion, target, spec.doctrine, true)
		c.known[core] = true
		c.news.append(["HOSTILE INVASION FORCE ASSEMBLING AT %s" % c.nodes[core].name.to_upper(), Color("#d8323c")])
		c._log("Sensors detect an enemy invasion fleet assembling at %s. Destination: %s. Departure in one turn." % [c.nodes[core].name, c.nodes[target].name])
	else:
		var tier := "Patrol Squad" if c.turn < 8 else ("Small Fleet" if c.turn < 14 else ("Medium Fleet" if c.turn < 22 else "Large Fleet"))
		var ships: Array = c.generate_doctrine_fleet(tier)
		var offensive: Dictionary = c._add_fleet(team, core, ships)
		c._stage_fleet(offensive, target, spec.doctrine)
		c._log("An allied %s (%d ships / %d FP) assembles at %s for an advance on %s." % [
			tier.to_lower(), ships.size(), c.fleet_points(ships), c.nodes[core].name, c.nodes[target].name])

## Strong garrisons detach escorts into independent task forces (the capital core stays home).
static func _detach_task_forces(c, team: String) -> void:
	if c.turn < 3:
		return
	for f in c.fleets.duplicate():
		if f.team != team or not f.garrison or f.ships.size() < 4 or f.get("mcv", false):
			continue
		var target: int = pick_objective(c, team, f.node)
		if target < 0:
			continue
		var detached: Array = c._detach_garrison(f, MIN_TASK_FORCE)
		if detached.is_empty():
			continue
		var go: Dictionary = c._add_fleet(team, f.node, [])
		go.ships = detached
		c._stage_fleet(go, target, FACTION[team].doctrine)
		c._log("%s fleet (%d ships) assembles at %s for %s." % [
			"Enemy" if team == Campaign.TEAM_ENEMY else "Allied", go.ships.size(), c.nodes[f.node].name, c.nodes[target].name])

# ------------------------------------------------------------------ nemesis, Old Ones, pirates

## Mid game: an enemy commander on a capital ship starts hunting you, sector by sector.
static func _nemesis_hunter(c) -> void:
	if c.nemesis == "" and c.turn >= 10 and c.nodes[c.capital].owner == Campaign.TEAM_ENEMY:
		c.nemesis = Campaign.NEMESIS_NAMES[c.rng.randi() % Campaign.NEMESIS_NAMES.size()]
		var f: Dictionary = c._add_fleet(Campaign.TEAM_ENEMY, c.capital, ["vanguard", "falchion", "aegis"])
		f.ships.push_front({"id": "dominion", "dmg": 0.0, "ace": c.nemesis})
		f["nemesis"] = true
		c._stage_fleet(f, c.player.node, "hunt", true)
		c.news.append(["NEMESIS: %s ASSEMBLING AT THE CAPITAL" % c.nemesis.to_upper(), Color("#d8323c")])
		c._log("Sensors track %s assembling a hunter group at the capital. It is preparing to hunt you." % c.nemesis)
	if c.nemesis != "" and not c.nemesis_dead and c.aces_killed.has(c.nemesis):
		c.nemesis_dead = true
		c.salvage += 300
		c.tech += 3
		c.news.append(["NEMESIS DESTROYED: %s" % c.nemesis.to_upper(), Color("#2fa86a")])
	for f in c.fleets:
		if f.get("nemesis", false) and f.node != c.player.node and not ["assembling", "engaged"].has(f.get("status", "")) and f.goal != c.player.node:
			c._stage_fleet(f, c.player.node, "hunt", true)

## Old Ones: a terror rift opens in mid game; every 8 turns an Old One crawls out (one at a time) and
## drifts to the nearest sector with structures, friend or foe, to tear it apart.
static func _old_ones(c) -> void:
	var maxc := 0
	for n in c.nodes:
		maxc = maxi(maxc, n.col)
	if not c.rift_opened and c.rift_plan < 0 and c.turn >= 10:
		var cands: Array = c.nodes.filter(func(n): return n.owner == "neutral" and not n.get("hideout", false) and not n.get("colony", false) and n.id != c.home and n.id != c.capital and n.col >= 2 and n.col <= maxc - 2)
		if cands.is_empty():
			cands = c.nodes.filter(func(n): return n.owner == "neutral" and n.id != c.home and n.id != c.capital)
		if not cands.is_empty():
			c.rift_plan = cands[c.rng.randi() % cands.size()].id
			c.known[c.rift_plan] = true
			c.news.append(["TERROR RIFT FORMING AT %s: OPENS IN 2 TURNS" % c.nodes[c.rift_plan].name.to_upper(), Color("#d070ff")])
			c._log("Sensors detect a terror rift forming at %s." % c.nodes[c.rift_plan].name)
	if not c.rift_opened and c.rift_plan >= 0 and c.turn >= 12:
		var rn: Dictionary = c.nodes[c.rift_plan]
		c.rift_opened = true
		rn["rift"] = true
		rn.kind = "rift"
		c.known[rn.id] = true
		c.news.append(["TERROR RIFT OPENED AT %s" % rn.name.to_upper(), Color("#d070ff")])
		c._log("A terror rift tears open at %s." % rn.name)
		var m: Dictionary = Missions.make(c, "rift", rn.id)
		if not m.is_empty():
			c.missions.append(m)
	var rift := -1
	for n in c.nodes:
		if n.get("rift", false):
			rift = n.id
	if rift >= 0 and c.ships_at(Campaign.TEAM_OLD, -1).is_empty() and c.fleets.filter(func(f): return f.team == Campaign.TEAM_OLD).is_empty() and c.turn - c.old_spawn_turn >= 8:
		c.old_spawn_turn = c.turn
		c._add_fleet(Campaign.TEAM_OLD, rift, ["kraken"])
		c.news.append(["AN OLD ONE EMERGES FROM THE RIFT", Color("#d070ff")])
		c._log("An Old One crawls out of the rift at %s." % c.nodes[rift].name)
	for f in c.fleets:
		if f.team != Campaign.TEAM_OLD or f.ships.is_empty():
			continue
		var here: Dictionary = c.nodes[f.node]
		if not here.structs.is_empty() and not here.get("rift", false):
			f.path = []
			f.status = "engaged"
			continue
		if f.path.is_empty():
			var best := -1
			var best_hops := 99
			for n in c.nodes:
				if n.structs.is_empty() or n.get("rift", false) or n.id == c.home or n.id == c.capital:
					continue
				var hops := fleet_hops(c, f.node, n.id)
				if hops > 0 and hops < best_hops:
					best_hops = hops
					best = n.id
			if best >= 0:
				c._stage_fleet(f, best, "old_one")
				if f.get("warned", -1) != best:
					f["warned"] = best
					c.news.append(["OLD ONE WILL STRIKE %s IN %d TURN%s" % [c.nodes[best].name.to_upper(), f.path.size(), "" if f.path.size() == 1 else "S"], Color("#d070ff")])
					c._log("The Old One turns toward %s; it arrives in %d turns." % [c.nodes[best].name, f.path.size()])

## Rust Clans: every few turns each hideout sends a raid that travels the map; raiders that found
## nothing head back home.
static func _pirates(c) -> void:
	for n in c.nodes:
		if not n.get("hideout", false) or (c.turn % 5) != 2:
			continue
		var cands: Array = []
		for m in c.nodes:
			var hops := fleet_hops(c, n.id, m.id)
			if hops >= 1 and hops <= 3 and m.id != c.capital and m.id != c.home:
				cands.append(m.id)
		if cands.is_empty():
			continue
		var ships: Array = ["gnat", "gnat", "jackal", ["magpie", "torch"][c.rng.randi() % 2]]
		if c.rng.randf() < 0.3:
			ships.append("scrapmother")
		var f: Dictionary = c._add_fleet(Campaign.TEAM_PIRATE, n.id, ships)
		var tgt: int = cands[c.rng.randi() % cands.size()]
		c._stage_fleet(f, tgt, "raid")
		c._log("A Rust Clan raid assembles at %s for %s." % [n.name, c.nodes[tgt].name])
	for f in c.fleets:
		if f.team != Campaign.TEAM_PIRATE or not f.path.is_empty() or c.nodes[f.node].get("hideout", false):
			continue
		f["wait"] = int(f.get("wait", 0)) + 1
		if f.wait >= 2:
			var back := -1
			var best_hops := 99
			for n in c.nodes:
				if n.get("hideout", false):
					var hops := fleet_hops(c, f.node, n.id)
					if hops > 0 and hops < best_hops:
						best_hops = hops
						back = n.id
			if back >= 0:
				c._send(f, back)
				f.wait = 0

# ------------------------------------------------------------------ posture: hunt, hold, retreat

static func _mobile(f: Dictionary) -> bool:
	return not (f.ships.is_empty() or f.team == Campaign.TEAM_PIRATE or f.team == Campaign.TEAM_OLD \
		or f.has("rescue") or f.has("nemesis") or f.get("mcv", false) or f.has("req") or f.get("support", false))

## Idle fleets pursue a visible hostile fleet they can beat; fleets facing worse odds than
## RETREAT_RATIO fall back to the nearest friendly node instead of marching into it.
static func _posture(c) -> void:
	for f in c.fleets:
		if not _mobile(f) or f.get("status", "") == "assembling":
			continue
		var foe := foe_of(f.team)
		var here: Dictionary = c.nodes[f.node]
		var mine: float = c.fleet_power(f)
		# retreat: a stronger hostile fleet is here or on the next hop of our route
		var worst := 0.0
		for e in c.fleets:
			if e.team != foe or e.ships.is_empty():
				continue
			var near: bool = e.node == f.node or (not f.path.is_empty() and e.node == f.path[0])
			if near:
				worst = maxf(worst, c.fleet_power(e))
		var holding_base: bool = f.garrison and here.owner == f.team and not c.side_structs(here, f.team).is_empty()
		if not holding_base and worst > 0.0 and mine < worst * RETREAT_RATIO and f.get("doctrine", "") != "retreat":
			var safe: int = _safe_node(c, f)
			if safe >= 0 and safe != f.node:
				c._stage_fleet(f, safe, "retreat")
				f.status = "travelling"
				f.launch_turn = c.turn
				continue
		if not f.path.is_empty():
			continue
		if f.garrison and here.owner == f.team and not c.side_structs(here, f.team).is_empty():
			continue   # base garrisons stay home
		var best := -1
		var best_hops := HUNT_REACH
		for n in c.nodes:
			var seen: bool = not c.ships_at(foe, n.id).is_empty() or (f.team == Campaign.TEAM_ENEMY and c.player.node == n.id)
			if not seen or n.id == f.node:
				continue
			var hops := fleet_hops(c, f.node, n.id)
			if hops <= 0 or hops >= best_hops:
				continue
			var enemy_power := 0.0
			for e in c.ships_at(foe, n.id):
				enemy_power += c.fleet_power(e)
			if mine >= enemy_power * HUNT_MIN_RATIO:
				best_hops = hops
				best = n.id
		if best >= 0:
			c._stage_fleet(f, best, "intercept")

## Nearest friendly node that no stronger hostile fleet is sitting on.
static func _safe_node(c, f: Dictionary) -> int:
	var foe := foe_of(f.team)
	var best := -1
	var best_hops := 999
	for n in c.nodes:
		if n.owner != f.team or n.id == f.node:
			continue
		if not c.ships_at(foe, n.id).is_empty():
			continue
		var hops := fleet_hops(c, f.node, n.id)
		if hops > 0 and hops < best_hops:
			best_hops = hops
			best = n.id
	return best

# ------------------------------------------------------------------ defence

## Each side finds its most threatened node, fortifies it with a defence platform every third turn and
## sends spare garrison ships from safe nodes.
static func _defend(c, team: String) -> void:
	var foe := foe_of(team)
	var best := -1
	var worst := 0.0
	for n in c.nodes:
		if n.owner != team:
			continue
		var t := threat_to(c, n.id, team)
		if t > worst:
			worst = t
			best = n.id
	if best < 0:
		return
	var b: Dictionary = c.nodes[best]
	if c.turn % 3 == 0 and b.structs.size() < 4:
		b.structs.append({"id": "defense", "hp": float(Campaign.S_HP.defense)})
		if team == Campaign.TEAM_ALLY:
			c._log("Allies fortify %s with a defense platform." % b.name)
	for f in c.fleets:
		if f.team != team or not f.garrison or f.node == best or f.ships.size() < 4 or f.get("mcv", false):
			continue
		var safe := true
		for l in c.nodes[f.node].links:
			if c.nodes[l].owner == foe:
				safe = false
		if not safe:
			continue
		var detached: Array = c._detach_garrison(f, MIN_TASK_FORCE)
		if detached.is_empty():
			continue
		var go: Dictionary = c._add_fleet(team, f.node, [])
		go.ships = detached
		c._stage_fleet(go, best, "reinforcement")
		if team == Campaign.TEAM_ALLY:
			c._log("Allied reinforcements (%d ships) head for %s." % [go.ships.size(), b.name])
		break
