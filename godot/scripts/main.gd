extends Node
## Entry point: bakes the art, shows the menu (with a live battle behind it), runs the fixed-step
## simulation and routes hotkeys. Landscape on every platform.

var world: World
var camp: Campaign = null          # set while a campaign run is active
var starmap: StarmapView
var transit: TransitView
var jump_to := -1                  # sector the jump drive is charging for (-1 = none)
var jump_at := Vector2.INF         # captain and wing drop-out position
var jump_reserve_at := Vector2.INF # separate reserve squadron drop-out position
var jump_t := 0.0
var live_t := 1.0
var reinf_t := 40.0               # live battle: every so often a fleet next door may jump in
const JUMP_CHARGE := 8.0           # seconds of charge, fighting on, before the jump
var had_hostiles := false
var cleared_shown := false
var hud: Hud
var menus: Menus
var sim: Sim
var fps: Label
var playing := false
var paused := false
var tac_pause := false   # tactical pause: the battle freezes, the camera and taps still work (tap ships for details)
var _last_pan := 0
var relief_t := 15.0
var _web_diag_elapsed := 0.0
var _autosave_elapsed := 0.0
var web_diag_enabled := false

func time_since_pan() -> float:
	return (Time.get_ticks_msec() - _last_pan) / 1000.0

func toggle_tac_pause() -> void:
	if not playing or sim == null or sim.over != "":
		return
	tac_pause = not tac_pause
	Audio.ui("tap")
	if tac_pause:
		Audio.stop_all()
		hud.banner("PAUSED · TAP A SHIP FOR DETAILS", Color("#4fb3ff"), 99999.0)
	else:
		hud.banner_p.visible = false
		hud.close_sheet()

## A side that won't retreat called for help: nearby fleets answer, or nobody does.
func _fleet_signature(ships: Array) -> String:
	# Report the overall formation size, not just its largest escort.
	var rank := 0
	if ships.size() >= 8:
		rank = 2
	elif ships.size() >= 4:
		rank = 1
	for ship in ships:
		var sid := str(ship.get("id", ""))
		var cls := DB.ship_class(sid)
		var hull_rank: int = int({"light": 0, "medium": 1, "large": 2, "capital": 3}.get(cls, 0))
		rank = maxi(rank, hull_rank)
	var signature: String = ["SMALL", "MEDIUM", "LARGE", "CAPITAL-SCALE"][rank]
	if camp != null:
		return "%s · %s · %d FP" % [signature, camp.fleet_classification(ships).to_upper(), camp.fleet_points(ships)]
	return signature

## A side that won't retreat called for help: nearby fleets answer, with an explicit sensor warning.
func _assist(team: String) -> void:
	if camp == null or sim == null or sim.over != "":
		return
	var ships: Array = camp.pull_neighbor(Campaign.TEAM_ALLY if team == "blue" else Campaign.TEAM_ENEMY)
	if ships.is_empty():
		if team == "blue":
			hud.comms_box.say("assist_none", "command", "")
		return
	var mode := sim.warp_group(team, ships)
	var signature := _fleet_signature(ships)
	var suffix: String = " " + str(DROP_TXT[mode]) if str(DROP_TXT[mode]) != "" else ""
	if team == "blue":
		hud.comms_box.say("assist_come_ally", "blue", ships[0].id, {"pilot": true})
		hud.banner("FRIENDLY WARP SIGNATURE: %s REINFORCEMENTS INBOUND%s" % [signature, suffix], Color("#1fd4c8"))
	else:
		hud.comms_box.say("assist_come_enemy", "red", ships[0].id, {})
		Audio.play("klaxon")
		hud.banner("WARP SIGNATURES DETECTED: %s HOSTILE FLEET INBOUND%s" % [signature, suffix], Color("#d8323c"))

## When it's quiet here and an allied station nearby is under siege, the local allied squadron jumps out to help.
func _relief(dt: float) -> void:
	relief_t -= dt
	if relief_t > 0.0:
		return
	relief_t = 15.0
	if in_combat():
		return
	var here: int = camp.player.node
	for n in camp.nodes:
		if n.owner != Campaign.TEAM_ALLY or n.siege <= 0 or n.id == here or n.get("relief_turn", -1) == camp.turn:
			continue
		var d: int = camp._path(here, n.id).size()
		if d < 1 or d > 2:
			continue
		var local: Array = sim.units.filter(func(u): return u.alive and u.team == "blue" and not u.wing and not u.captain and u.fleet_tag < 0 and u.leave_t < 0.0 and not ["capital", "large"].has(DB.ship_class(u.ship)))
		if local.size() < 2:
			return
		n["relief_turn"] = camp.turn
		var go: Array = local.slice(0, maxi(2, int(ceil(local.size() * 0.6))))
		var ids: Array = []
		for u in go:
			ids.append(u.ship)
			sim.warp_out(u)
		camp._add_fleet(Campaign.TEAM_ALLY, n.id, ids)
		camp._log("%d allied ships jumped from %s to relieve the siege at %s." % [ids.size(), camp.nodes[here].name, n.name])
		hud.comms_box.say("reinforce_out", "command", ids[0], {"node": n.name})
		hud.banner("ALLIES JUMP OUT TO RELIEVE %s" % str(n.name).to_upper(), Color("#1fd4c8"))
		return

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	world = World.new()
	add_child(world)
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	hud = Hud.new()
	hud.visible = false
	ui.add_child(hud)
	menus = Menus.new()
	ui.add_child(menus)
	fps = UI.label("", 11, UI.MUTED, UI.mono)
	fps.position = Vector2(10, 84)
	ui.add_child(fps)
	if OS.has_feature("web"):
		web_diag_enabled = str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('debug') || ''", true)) == "1"
	hud.pause_pressed.connect(toggle_tac_pause)
	hud.menu_pressed.connect(func(): set_paused(true))
	menus.start_game.connect(_on_start)
	menus.start_campaign.connect(_start_campaign)
	menus.continue_campaign.connect(func(): _load_campaign("autosave"))
	menus.save_slot.connect(_save_slot)
	menus.load_slot.connect(_load_campaign)
	menus.save_checkpoint.connect(func(): _checkpoint("Manual checkpoint"); menus.show_pause("Campaign checkpoint saved", true))
	menus.load_checkpoint.connect(_load_checkpoint)
	starmap = StarmapView.new()
	starmap.visible = false
	ui.add_child(starmap)
	starmap.warp.connect(_warp_to)
	starmap.wait_turn.connect(_wait_turn)
	starmap.closed.connect(func(): show_starmap(false))
	hud.starmap_pressed.connect(func(): show_starmap(true))
	hud.cancel_jump.connect(_cancel_jump)
	hud.distress_pressed.connect(_distress)
	transit = TransitView.new()
	transit.visible = false
	ui.add_child(transit)
	menus.resume.connect(func(): set_paused(false))
	menus.restart.connect(_restart)
	menus.to_menu.connect(_to_menu)
	world.tapped.connect(func(p):
		if playing and not paused:
			if tac_pause:
				hud.on_long(p)   # paused: tap a ship to see its details
			else:
				hud.on_tap(p))
	hud.comms_box.speaker_pos.connect(func(p):
		if playing and not tac_pause and time_since_pan() > 12.0:
			_last_pan = Time.get_ticks_msec()
			world.cine(p, 1.6))
	get_window().size_changed.connect(_fit)
	Settings.changed.connect(_fit)
	_fit()
	_fit.call_deferred()
	menus.show_loading()
	await get_tree().process_frame
	var qa_campaign_start := false
	if OS.has_feature("web"):
		qa_campaign_start = str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('qa') || ''", true)) == "campaign"
	await Art.bake_all()
	if qa_campaign_start:
		# Deterministic browser QA entrypoint: bypass the scripted prologue and
		# enter a generated campaign without changing normal player startup.
		_start_qa_campaign()
	else:
		_attract()
		menus.show_start()

## UI units: 1280×720 (expanded to the screen's aspect), scaled by the UI-size setting.
func _fit() -> void:
	var win := get_window()
	if win.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED:
		return
	var k: float = Settings.ui_scale * Settings.auto_scale()
	win.content_scale_size = Vector2i(int(1280 / k), int(720 / k))

## A quiet AI-vs-AI battle runs behind the start menu.
func _attract() -> void:
	sim = Sim.new("normal", false)
	sim.stance = "push"
	world.start(sim)
	world.focus(Vector2(DB.CX, 900))
	Audio.enabled = false
	playing = false
	hud.visible = false


func _checkpoint(reason: String, sync_live := true) -> void:
	if camp == null:
		return
	if sync_live and sim != null:
		CampaignBridge.write_back(camp, sim)
	SaveManager.save_checkpoint(camp, reason)

func _save_slot(slot: String) -> void:
	if camp == null:
		return
	CampaignBridge.write_back(camp, sim)
	if SaveManager.save_campaign(camp, slot, "Manual save"):
		menus.show_pause("Saved to %s" % slot.replace("_", " ").to_upper(), true)
	else:
		menus.show_pause("Save failed · check available storage", true)

func _load_campaign(slot: String) -> void:
	var loaded: Campaign = SaveManager.load_campaign(slot)
	if loaded == null:
		menus.show_start()
		return
	camp = loaded
	jump_to = -1
	tac_pause = false
	_enter_node()
	show_starmap(false)

func _load_checkpoint(index: int) -> void:
	var loaded: Campaign = SaveManager.load_checkpoint(index)
	if loaded == null:
		menus.show_checkpoint_load()
		return
	camp = loaded
	jump_to = -1
	tac_pause = false
	_enter_node()
	show_starmap(false)

func _restart() -> void:
	if camp != null:
		_start_campaign()
	else:
		_on_start(Settings.difficulty)

# ------------------------------------------------------------------ campaign
func _start_qa_campaign() -> void:
	# Newer campaign lifecycle has an explicit tutorial bypass. Older branches
	# already start a generated campaign directly from _start_campaign().
	if has_method("_begin_campaign"):
		call("_begin_campaign", true)
	else:
		_start_campaign()

func _start_campaign() -> void:
	jump_to = -1
	camp = Campaign.new()
	_enter_node()
	show_starmap(false)

## Build and play the battle of the node the player is in.
func _enter_node(arrive := Vector2.INF) -> void:
	Audio.stop_all()
	Audio.enabled = true
	reinf_t = 40.0
	sim = CampaignBridge.make_sim(camp, Settings.difficulty, arrive)
	sim.game_over.connect(_on_over)
	sim.announce.connect(func(t, c): hud.banner(t, c))
	sim.slowmo.connect(_slowmo)
	sim.comms.connect(func(k, sd, sh, d): hud.comms_box.say(k, sd, sh, d))
	sim.assist.connect(_assist)
	sim.cinematic.connect(func(p): world.cine(p))
	world.set_backdrop(camp.nodes[camp.player.node].name)
	world.start(sim)
	hud.camp = camp
	hud.setup(sim, world)
	hud.visible = true
	menus.visible = false
	playing = true
	set_paused(false)
	_autosave_elapsed = 0.0
	_checkpoint("Sector arrival", false)
	if arrive != Vector2.INF:
		world.cam.position = arrive + Vector2(0, -40)
		world.manual_t = 2.4   # hold the camera on the arrival point while the fleet drops in
	var n: Dictionary = camp.nodes[camp.player.node]
	var reds: int = sim.units.filter(func(u): return u.team == "red").size()
	had_hostiles = reds > 0 or sim.structures_left("red") > 0 or sim.flag.red.alive
	cleared_shown = false
	if reds > 0:
		var red_u: Array = sim.units.filter(func(u): return u.team == "red")
		hud.banner("HOSTILE SENSOR CONTACT: %s FLEET PRESENT" % _fleet_signature(red_u.map(func(u): return {"id": u.ship})), Color("#d8323c"))
		if randf() < 0.6:
			hud.comms_box.say("enemy_taunt", "red", red_u[0].ship)
	elif had_hostiles:
		hud.banner("ENEMY STRUCTURES IN SECTOR", Color("#d8323c"))
	else:
		hud.banner("ARRIVED: %s" % n.name.to_upper(), Color("#1fd4c8"))
	if sim.campaign_engagement != "none" and sim.director != null:
		sim.director.announce_campaign_engagement(sim.campaign_engagement, sim.campaign_blue_points, sim.campaign_red_points)
	_ally_calls()
	if n.get("hazard", "") != "":
		var hz: String = Director.HAZARD_NAMES[n.hazard]
		sim.fx.at(3.0, func(): hud.banner("HAZARD: " + hz.to_upper(), Color("#ff9a3c")))
	# Campaign arrivals never invent a battle or warp in an untracked fleet. Any clash here
	# must come from fleets already present in the strategic node state. Quiet arrivals may
	# still offer a non-combat event; a trap only occurs if the player chooses to investigate.
	if arrive != Vector2.INF and reds == 0 and n.kind != "derelict" and sim.director != null and randf() < 0.30:
		var s0 := sim
		sim.fx.at(2.5, func(): if sim == s0 and sim.over == "": _sector_event())

func show_starmap(on: bool) -> void:
	if camp == null or (on and not playing):
		return
	if on:
		CampaignBridge.write_back(camp, sim)
		starmap.setup(camp)
	starmap.visible = on
	paused = on
	get_tree().paused = on

## Warp chosen on the starmap: the jump drive charges while the battle goes on, then you jump.
func _warp_to(to: int, at := Vector2.INF, reserve_at := Vector2.INF) -> void:
	if not camp.can_jump(to):
		return
	jump_to = to
	jump_at = at if at != Vector2.INF else Vector2(camp.lane_w(to) * 0.5, camp.lane(to) * 0.81)
	jump_reserve_at = reserve_at
	show_starmap(false)
	if in_combat():
		jump_t = 4.5 if Engineering.has(camp.eng, "jump") else JUMP_CHARGE
		hud.banner("JUMP DRIVE CHARGING: %s" % camp.nodes[to].name.to_upper(), Color("#1fd4c8"))
	else:
		jump_t = 0.0   # out of combat the jump is instant
		_do_jump()

## Distress signal: nearby allied fleets receive an order to travel here on the next campaign turn.
func _distress() -> void:
	if camp == null or not playing or sim == null or sim.over != "":
		return
	var res := camp.distress()
	if res.is_empty():
		hud.banner("DISTRESS ALREADY SENT THIS TURN", Color("#8a94a3"))
		return
	for ships in res.ally:
		sim.warp_group("blue", ships)
	if not res.ally.is_empty():
		hud.comms_box.say("ally_warp", "blue", res.ally[0][0].id)
	for ships in res.enemy:
		sim.warp_group("red", ships)
	if not res.enemy.is_empty():
		had_hostiles = true
		cleared_shown = false
	Audio.ui("tap")
	var na: int = res.ally.size()
	var ne: int = res.enemy.size()
	var ordered: int = int(res.get("ordered", 0))
	var hostile_ordered: int = int(res.get("ordered_enemy", 0))
	if camp != null:
		if ordered > 0:
			hud.banner("ALLIED DISTRESS ACKNOWLEDGED: %d FLEET%s EN ROUTE" % [ordered, "" if ordered == 1 else "S"], Color("#1fd4c8"))
		else:
			hud.banner("DISTRESS SENT: NO ALLIED FLEETS IN RANGE", Color("#8a94a3"))
		if hostile_ordered > 0:
			Audio.play("klaxon")
			hud.comms_box.say("enemy_reinforce", "red", "", {"pilot": true})
			hud.banner("HOSTILE DISTRESS RESPONSE: %d ENEMY FLEET%s DETECTED EN ROUTE" % [hostile_ordered, "" if hostile_ordered == 1 else "S"], Color("#d8323c"))
	elif na == 0 and ne == 0:
		hud.banner("DISTRESS SENT: NO FLEETS IN RANGE", Color("#8a94a3"))
	else:
		hud.banner("DISTRESS: %d ALLIED FLEET%s INBOUND%s" % [na, "" if na == 1 else "S", " · %d ENEMY!" % ne if ne > 0 else ""],
			Color("#d8323c") if ne > 0 else Color("#1fd4c8"))

const DROP_TXT := {"midst": "INTO THE FIGHT", "flank": "ON THE FLANK", "behind": "BEHIND THE LINES", "line": ""}

## While you fight, neighbouring fleets may join: enemies 35% and allies 20% every ~40 s of combat.
func _live_reinforcements(dt: float) -> void:
	# Campaign fleets only enter a sector by advancing along the starmap on a turn.
	if camp != null:
		return
	if sim.over != "" or not in_combat():
		return
	if sim.director != null and sim.director.quiet_for() < 15.0:
		return   # the director just threw something in: don't stack
	reinf_t -= dt
	if reinf_t > 0.0:
		return
	reinf_t = randf_range(28.0, 42.0)
	if randf() < 0.35:
		var ships: Array = camp.pull_neighbor(Campaign.TEAM_ENEMY)
		if not ships.is_empty():
			var mode := sim.warp_group("red", ships)
			hud.comms_box.say("ambush" if mode == "behind" else "enemy_reinforce", "red", ships[0].id)
			Audio.play("klaxon")
			hud.banner("ENEMY REINFORCEMENTS" + (" " + DROP_TXT[mode] if DROP_TXT[mode] != "" else "") + "!", Color("#d8323c"))
			return
	if randf() < 0.4:
		var aships: Array = camp.pull_neighbor(Campaign.TEAM_ALLY)
		if not aships.is_empty():
			var amode := sim.warp_group("blue", aships)
			hud.comms_box.say("ally_warp", "blue", aships[0].id)
			hud.banner("ALLIES ARRIVE" + (" " + DROP_TXT[amode] if DROP_TXT[amode] != "" else ""), Color("#1fd4c8"))

## Allied sectors under siege call you for help (one call per arrival or turn).
func _ally_calls() -> void:
	for n in camp.nodes:
		if n.owner == Campaign.TEAM_ALLY and n.siege > 0 and n.id != camp.player.node:
			hud.comms_box.say("ally_help", "home", "", {"node": n.name})
			return

## A capital ship died on screen: a short slow-motion beat.
func _slowmo() -> void:
	if Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.35
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

## Starmap event cards (FTL-style): a choice on arrival in a quiet sector.
func _sector_event() -> void:
	match randi() % 4:
		0:
			var investigate := func():
				if randf() < 0.55:
					_gift_wingman(["lancer", "aegis", "vanguard", "hornet"][randi() % 4], "RESCUED")
				else:
					hud.banner("IT'S A TRAP!", Color("#d8323c"))
					sim.director.schedule_ambush(1.0)
			hud.show_event("Distress beacon", "A faint distress call from a disabled ship drifting nearby.", [["Investigate", investigate], ["Ignore", func(): pass]])
		1:
			var mid: String = Engineering.MODULES.keys()[randi() % Engineering.MODULES.size()]
			var m: Dictionary = Engineering.MODULES[mid]
			var price: int = int(m.price * 0.7)
			var buy := func():
				if sim.salvage < price or camp.eng.cargo.size() >= Engineering.cargo_cap(camp.eng):
					hud.show_toast("Not enough salvage or no cargo room")
					return
				sim.salvage -= price
				camp.salvage = sim.salvage
				camp.eng.cargo.append(mid)
				hud.show_toast("Bought " + str(m.name))
			var trade := func():
				if sim.salvage < 60:
					hud.show_toast("Not enough salvage")
					return
				sim.salvage -= 60
				camp.salvage = sim.salvage
				sim.tech += 1
				camp.tech = sim.tech
			hud.show_event("Free trader", "A trader offers a %s for %d salvage, or tech for salvage." % [m.name, price],
				[["Buy %s (%d)" % [m.name, price], buy], ["1 tech for 60 salvage", trade], ["Leave", func(): pass]])
		2:
			var scan := func():
				if randf() < 0.6:
					sim.tech += 2
					camp.tech = sim.tech
					hud.banner("SCAN COMPLETE: +2 TECH", Color("#2fa86a"))
				elif sim.captain != null:
					sim.captain.hp = maxf(1.0, sim.captain.hp - sim.captain.maxhp * 0.15)
					sim.fx.flash(sim.captain.pos, 14, Color("#b38cff"), 0.4)
					hud.banner("ENERGY DISCHARGE: HULL DAMAGED", Color("#d8323c"))
			hud.show_event("Anomaly", "Strange readings from a drifting object. Scanning it could teach us something, or hurt.", [["Scan it", scan], ["Leave it", func(): pass]])
		_:
			var dsid: String = ["vanguard", "falchion", "hornet", "warden"][randi() % 4]
			var accept := func():
				if randf() < 0.75:
					_gift_wingman(dsid, "DEFECTOR")
				elif sim.captain != null:
					sim.fx.boom(sim.captain.pos + Vector2(30, -20), "l")
					sim.captain.hp = maxf(1.0, sim.captain.hp - sim.captain.maxhp * 0.2)
					hud.banner("SABOTEUR! IT DETONATED", Color("#d8323c"))
			hud.show_event("Defector", "An enemy %s pilot hails you, asking to defect with the ship." % DB.ships[dsid].name, [["Accept", accept], ["Refuse", func(): pass]])

func _gift_wingman(sid: String, why: String) -> void:
	camp.player.wing.append({"id": sid, "dmg": 0.0})
	if sim.captain != null:
		sim.spawn_group("blue", [{"id": sid, "dmg": 0.0}], sim.captain.pos.y, true, true)
	hud.banner("%s: %s JOINS YOUR FLEET" % [why, DB.ships[sid].name.to_upper()], Color("#1fd4c8"))

## In combat = enemy ships in the sector, or your ship took fire in the last few seconds.
func in_combat() -> bool:
	if sim.units.any(func(u): return u.alive and u.team == "red"):
		return true
	return sim.captain != null and sim.captain.alive and sim.t - sim.captain.last_hit < 6.0

func _cancel_jump() -> void:
	if jump_to >= 0:
		jump_to = -1
		jump_reserve_at = Vector2.INF
		hud.banner("JUMP CANCELLED", Color("#8a94a3"))

func _do_jump() -> void:
	var to := jump_to
	var reserve_at := jump_reserve_at
	jump_to = -1
	jump_reserve_at = Vector2.INF
	CampaignBridge.write_back(camp, sim)
	var hops: int = camp.jump_turns(to)
	var fleet_ids: Array = ["falchion"]
	for w in camp.player.wing:
		fleet_ids.append(w.id)
	camp.jump(to)
	if reserve_at != Vector2.INF:
		camp.deploy_reserve_squad(to, reserve_at)
	_checkpoint("Strategic jump", false)
	if _campaign_over():
		return
	# hyperspace transit, then drop into the new sector
	transit.start(camp.nodes[to].name, fleet_ids, hops)
	Audio.play("warp_in")
	paused = true
	get_tree().paused = true
	await get_tree().create_timer(1.8 + (hops - 1) * 1.4, true).timeout
	transit.visible = false
	_enter_node(jump_at)

func _wait_turn() -> void:
	CampaignBridge.write_back(camp, sim)
	camp.wait()
	CampaignBridge.sync(camp, sim)
	_checkpoint("Turn %d" % camp.turn, false)
	starmap.refresh()
	_ally_calls()
	_campaign_over()

func _campaign_over() -> bool:
	if camp.over == "":
		return false
	starmap.visible = false
	playing = false
	paused = false
	get_tree().paused = false
	var win := camp.over == "win"
	var why := "The enemy capital is broken." if win else ("Your ship was destroyed." if camp.lost_by == "captain" else "Your home has fallen.")
	menus.show_over(win, "%s\nTurn %d · wingmen %d · credits %d" % [why, camp.turn, camp.player.wing.size(), camp.credits])
	return true

func _on_start(diff: String) -> void:
	camp = null
	hud.camp = null
	Audio.stop_all()
	Audio.enabled = true
	sim = Sim.new(diff)
	sim.game_over.connect(_on_over)
	world.set_backdrop(["Jupiter", "Saturn", "Neptune", "Uranus", "Mars"].pick_random())
	world.start(sim)
	hud.setup(sim, world)
	hud.visible = true
	menus.visible = false
	playing = true
	set_paused(false)

func _to_menu() -> void:
	if camp != null:
		_checkpoint("Return to main menu")
	camp = null
	hud.camp = null
	starmap.visible = false
	paused = false
	get_tree().paused = false
	_attract()
	menus.show_start()

func _on_over(winner: String) -> void:
	if camp != null:
		if sim.lost_by == "captain":
			camp.over = "lose"
			camp.lost_by = "captain"
		_campaign_over()
		return
	var win := winner == "blue"
	var mins := int(sim.t / 60.0)
	var secs := int(fmod(sim.t, 60.0))
	var info := "%s after %d min %d s, round %d.\nShips built %d · kills %d · losses %d" % [
		"The enemy flagship and every enemy structure are destroyed" if win else ("Your ship was destroyed: the run is over" if sim.lost_by == "captain" else "Your flagship and every structure are lost"), mins, secs, sim.wave + 1, sim.stats.built, sim.stats.kills, sim.stats.lost]
	playing = false
	hud.close_sheet()
	menus.show_over(win, info)

func set_paused(on: bool) -> void:
	if not playing and on:
		return
	paused = on
	get_tree().paused = on
	if on:
		Audio.stop_all()
		menus.show_pause("%s · round %d · %d:%02d" % [Settings.difficulty.capitalize(), sim.wave + 1, int(sim.t / 60), int(fmod(sim.t, 60))], camp != null)
	else:
		menus.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if playing and camp != null:
			_checkpoint("Application backgrounded")
		if playing and not paused and not Settings.is_desktop():
			set_paused(true)

func _physics_process(dt: float) -> void:
	if sim == null or not Art.is_ready:
		return
	if paused or tac_pause:
		return
	sim.update(dt)
	if camp != null and playing and sim.over == "":
		_relief(dt)
		_autosave_elapsed += dt
		if _autosave_elapsed >= 30.0:
			_autosave_elapsed = 0.0
			CampaignBridge.write_back(camp, sim)
			SaveManager.save_campaign(camp, "autosave", "Battle autosave")
	if camp != null and playing:
		if jump_to >= 0:
			jump_t -= dt
			hud.set_jump(jump_t, camp.nodes[jump_to].name)
			if jump_t <= 0.0:
				hud.set_jump(-1.0, "")
				_do_jump()
				return
		else:
			hud.set_jump(-1.0, "")
		_live_reinforcements(dt)
		live_t -= dt
		if live_t <= 0.0:
			live_t = 1.0
			CampaignBridge.live_update(camp, sim)
		while not camp.news.is_empty():
			var nw: Array = camp.news.pop_front()
			hud.banner(nw[0], nw[1])
			if str(nw[0]).begins_with("MISSION COMPLETE"):
				Audio.play("mission_ok")
			elif str(nw[0]).begins_with("MISSION FAILED"):
				Audio.play("mission_fail")
			var nt: String = str(nw[0])
			if nt.begins_with("NEMESIS:"):
				hud.comms_box.say("nemesis", "red", "dominion", {"ace": camp.nemesis})
				Audio.play("klaxon")
			elif nt.begins_with("TERROR RIFT"):
				var rnode := ""
				for rn in camp.nodes:
					if rn.get("rift", false):
						rnode = rn.name
				hud.comms_box.say("rift", "home", "", {"node": rnode})
				Audio.play("old_roar")
			elif nt.begins_with("AN OLD ONE") or nt.find("CORRUPTED") >= 0:
				hud.comms_box.say("old_one", "old", "kraken")
				Audio.play("old_roar")
			elif nt.begins_with("THE WAR") or nt.begins_with("ALL-OUT"):
				Audio.play("warp_heavy")
			if str(nw[0]).begins_with("NEW CONCORDIA"):
				hud.comms_box.say("mcv", "home", "concordia")
		if had_hostiles and not cleared_shown and sim.units.filter(func(u): return u.team == "red" and u.alive).is_empty() and sim.structures_left("red") == 0 and not sim.flag.red.alive:
			cleared_shown = true
			hud.banner("SECTOR CLEARED!", Color("#2fa86a"))
	# campaign: levelling the enemy capital live wins the run
	if camp != null and camp.player.node == camp.capital and sim.over == "" and not sim.flag.red.alive and sim.structures_left("red") == 0:
		CampaignBridge.write_back(camp, sim)
		camp._check_end()
		_campaign_over()
	if web_diag_enabled:
		_web_diag_elapsed += dt
		if _web_diag_elapsed >= 15.0:
			_web_diag_elapsed = 0.0
			var art_stats: Dictionary = Art.get_stats()
			print("[CF_DIAG] fps=%d ships=%d bolts=%d particles=%d flashes=%d texture_mem_mb=%.1f art=%s" % [Engine.get_frames_per_second(), sim.units.size(), sim.fx.bolts.size(), sim.fx.parts.size(), sim.fx.flashes.size(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, str(art_stats)])
	if web_diag_enabled:
		var art_stats: Dictionary = Art.get_stats()
		var texture_mb: float = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
		fps.text = "CF DIAGNOSTICS\n%d FPS · %d ships\n%d bolts · %d particles · %d flashes\nTexture memory: %.1f MB\nAtlas: %.1f MB · %d pages\nURL: ?debug=0 to hide" % [Engine.get_frames_per_second(), sim.units.size(), sim.fx.bolts.size(), sim.fx.parts.size(), sim.fx.flashes.size(), texture_mb, art_stats.atlas_estimated_bytes / 1048576.0, art_stats.atlas_pages]
	elif Settings.show_fps:
		fps.text = "%d fps · %d ships · %d fx" % [Engine.get_frames_per_second(), sim.units.size(), sim.fx.bolts.size() + sim.fx.parts.size()]
	else:
		fps.text = ""

func _unhandled_input(ev: InputEvent) -> void:
	if not ev.is_pressed() or ev.is_echo():
		return
	if camp != null and starmap.visible and ev is InputEventKey and (ev.physical_keycode == KEY_TAB or ev.physical_keycode == KEY_ESCAPE):
		show_starmap(false)
		get_viewport().set_input_as_handled()
		return
	if camp != null and playing and not paused and ev is InputEventKey and ev.physical_keycode == KEY_TAB:
		show_starmap(true)
		get_viewport().set_input_as_handled()
		return
	if ev.is_action("pause"):
		if menus.screen() == "settings":
			return
		if playing and not paused:
			if not sim.place.is_empty():
				sim.place = {}
			elif hud.sheet.visible:
				hud.close_sheet()
			else:
				set_paused(true)
		elif paused:
			set_paused(false)
		get_viewport().set_input_as_handled()
		return
	if not playing or paused:
		return
	if ev.is_action("stance_push"): hud.set_stance("push")
	elif ev.is_action("stance_hold"): hud.set_stance("hold")
	elif ev.is_action("stance_retreat"): hud.set_stance("retreat")
	elif ev.is_action("open_build"): hud.toggle_sheet("build")
	elif ev.is_action("open_research"): hud.toggle_sheet("research")
	elif ev.is_action("open_warp"): hud.toggle_sheet("warp")
	elif ev.is_action("focus_front"): world.focus_front()
	elif ev.is_action("focus_base"): world.focus(sim.flag.blue.pos - Vector2(0, 200))
	elif ev.is_action("zoom_in"): world.zoom_step(1.25)
	elif ev.is_action("zoom_out"): world.zoom_step(0.8)
	elif ev.is_action("toggle_mute"): hud._toggle_sound()
	elif ev.is_action("confirm_place"): hud.confirm_place()
	elif ev is InputEventKey and ev.physical_keycode == KEY_Q: hud.use_overdrive()
	elif ev is InputEventKey and ev.physical_keycode == KEY_E and camp != null: _distress()
	elif ev is InputEventKey and ev.physical_keycode == KEY_K and camp != null: hud.toggle_sheet("eng")
	elif ev is InputEventKey and ev.physical_keycode == KEY_V and camp != null:
		hud.pick_slot = -1
		hud.toggle_sheet("fleet")
	elif ev is InputEventKey and ev.physical_keycode == KEY_F9 and OS.is_debug_build() and sim.director != null:
		sim.t = maxf(sim.t, 16.0)   # debug: the director acts now
		sim.director._event()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_SPACE and playing:
		toggle_tac_pause()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_N and playing:
		hud.toggle_minimap()
	elif ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_F7 and OS.is_debug_build() and sim.director != null:
		sim.director._ev_siege_fleet()   # debug: a named commander's siege fleet
	elif ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_F8 and OS.is_debug_build() and sim.director != null:
		sim.director._ev_clash()   # debug: two armies clash edge to edge
	elif ev is InputEventKey and ev.physical_keycode == KEY_F6 and OS.is_debug_build() and sim.director != null:
		sim.director.spawn_old([{"id": "kraken"}])   # debug: an Old One appears
	elif ev is InputEventKey and ev.physical_keycode == KEY_F4 and OS.is_debug_build() and sim.director != null:
		var hz: Array = ["", "flare", "rocks", "gravity", "ion", "nebula"]
		sim.director.hazard = hz[(hz.find(sim.director.hazard) + 1) % hz.size()]
		sim.director.flare_t = 1.0
		sim.director.ion_t = 1.0
		sim.range_k = 0.82 if sim.director.hazard == "nebula" else 1.0
		hud.show_toast("Hazard: " + (sim.director.hazard if sim.director.hazard != "" else "none"))
	elif ev is InputEventKey and ev.physical_keycode == KEY_TAB: show_starmap(true)
	elif ev is InputEventKey and ev.physical_keycode == KEY_SPACE:
		world.manual_t = 0.0
		world.cam_goal = Vector2.INF
	else:
		return
	get_viewport().set_input_as_handled()
