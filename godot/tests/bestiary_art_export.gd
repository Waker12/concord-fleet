extends Node2D
## Builds bestiary presentation assets from the same Godot runtime used by the game.
## Hull art is read from Art's Painter-baked atlas. Attack loops and combat states are
## captured from a live Sim + World instance, not recreated in JavaScript.

const OUTPUT_DIR := "res://bestiary-art"
const FRAME_DIR := "res://bestiary-motion"
const RENDERER_SCRIPT := preload("res://tests/bestiary_ship_renderer.gd")
const FRAME_RATE := 15
const CLIP_SECONDS := 5
const FRAMES := FRAME_RATE * CLIP_SECONDS
const SIM_STEPS_PER_FRAME := 2 # Sample every second 30 Hz simulation tick for smooth 15 fps playback.
const SIM_DT := 1.0 / 30.0

var preview_world: World

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FRAME_DIR))
	await Art.bake_all()
	var hull_count := await _export_all_hulls()
	print("[BESTIARY_ART] baked_hulls=%d" % hull_count)

	preview_world = World.new()
	preview_world.name = "BestiaryRuntimePreview"
	add_child(preview_world)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var scenarios := _combat_scenarios()
	var clips := 0
	var state_images := 0
	for scenario in scenarios:
		var result: Dictionary = await _capture_scenario(scenario)
		if result.get("clip", false):
			clips += 1
		state_images += int(result.get("states", 0))
		print("[BESTIARY_CAPTURE] %s faction=%s clip=%s states=%d" % [
			scenario.id, scenario.team, str(result.get("clip", false)), int(result.get("states", 0))
		])

	print("[BESTIARY_ART] combat_clips=%d combat_state_images=%d scenarios=%d" % [
		clips, state_images, scenarios.size()
	])
	if hull_count < 80 or clips < 30 or state_images < 50:
		push_error("Bestiary artwork export incomplete. Hulls=%d, clips=%d, states=%d" % [
			hull_count, clips, state_images
		])
		get_tree().quit(1)
		return
	get_tree().quit(0)

func _file_id(id: String) -> String:
	return id.replace("+", "__")

func _base_id(id: String) -> String:
	return id.split("+")[0]

func _art_factions(id: String) -> Array[String]:
	var base := _base_id(id)
	if ["kraken", "brood"].has(base):
		return ["old"]
	if ["gnat", "jackal", "magpie", "torch", "scrapmother", "maw"].has(base):
		return ["pirate"]
	if ["fighter", "bombercraft"].has(base):
		return ["blue", "red", "pirate"]
	return ["blue", "red"]

func _export_all_hulls() -> int:
	var exported := 0
	var missing: Array[String] = []
	for id_variant in DB.ships.keys():
		var id := str(id_variant)
		for faction in _art_factions(id):
			var key := "ship:%s:%s" % [id, faction]
			if not Art.has(key):
				missing.append(key)
				continue
			if await _export_hull(id, faction):
				exported += 1
	print("[BESTIARY_ART] missing_hull_regions=%s" % ", ".join(missing))
	return exported

func _export_hull(id: String, faction: String) -> bool:
	var key := "ship:%s:%s" % [id, faction]
	var region: Dictionary = Art.regions[key]
	var scale_value: float = float(region.k)
	var hull: Dictionary = DB.ships[id]
	var b: Dictionary = hull.bounds
	# Leave room for freely rotating barrel layers and for the Kraken's independently
	# animated tentacles, which extend well beyond the mantle hull's own atlas bounds.
	var min_x: float = -float(b.hw) - 18.0
	var max_x: float = float(b.hw) + 18.0
	var min_y: float = float(b.top) - 18.0
	var max_y: float = float(b.bot) + 18.0
	for turret in hull.get("turrets", []):
		var reach: float = float(turret.r) * (DB.tl_len(str(turret.type)) + 1.0) + 4.0
		min_x = minf(min_x, float(turret.x) - reach)
		max_x = maxf(max_x, float(turret.x) + reach)
		min_y = minf(min_y, float(turret.y) - reach)
		max_y = maxf(max_y, float(turret.y) + reach)
	if id == "kraken":
		min_x = minf(min_x, -64.0)
		max_x = maxf(max_x, 64.0)
		max_y = maxf(max_y, 145.0)
	var size := Vector2i(ceili((max_x - min_x) * scale_value), ceili((max_y - min_y) * scale_value))
	var origin := Vector2(-min_x * scale_value, -min_y * scale_value)

	var vp := SubViewport.new()
	vp.name = "Bestiary_" + _file_id(id) + "_" + faction
	vp.size = size
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)

	var renderer := Node2D.new()
	renderer.set_script(RENDERER_SCRIPT)
	renderer.call("configure", id, faction, scale_value, origin)
	vp.add_child(renderer)
	renderer.queue_redraw()

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = vp.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Could not render " + key)
		vp.queue_free()
		await get_tree().process_frame
		return false

	var path := "%s/%s-%s.png" % [OUTPUT_DIR, _file_id(id), faction]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	vp.queue_free()
	await get_tree().process_frame
	if error != OK:
		push_error("Could not save %s (error %d)" % [path, error])
		return false
	return true

func _combat_scenarios() -> Array:
	var out: Array = []
	for id in DB.U.keys():
		var ship_id := str(id)
		var def: Dictionary = DB.U[ship_id]
		if def.get("w", []).is_empty():
			continue
		var team := _combat_team(ship_id)
		out.append({"id": ship_id, "team": team, "upgrade": ""})
	for upgrade in DB.upgrades:
		var ship_id := str(upgrade.get("ship", ""))
		var upgrade_id := str(upgrade.get("id", ""))
		if ship_id == "" or not DB.U.has(ship_id) or not DB.ships.has(ship_id + "+" + upgrade_id):
			continue
		if DB.U[ship_id].get("w", []).is_empty():
			continue
		out.append({"id": ship_id, "team": _combat_team(ship_id), "upgrade": upgrade_id})
	return out

func _combat_team(ship_id: String) -> String:
	if ["kraken"].has(ship_id):
		return "old"
	if ["gnat", "jackal", "magpie", "torch", "scrapmother", "maw"].has(ship_id):
		return "pirate"
	return "blue"

func _capture_scenario(scenario: Dictionary) -> Dictionary:
	var ship_id: String = scenario.id
	var team: String = scenario.team
	var upgrade_id: String = scenario.upgrade
	var preview_id := ship_id + ("+" + upgrade_id if upgrade_id != "" else "")
	var filename_id := _file_id(preview_id)
	var opponent := "red" if team == "blue" else "blue"
	var previous_upgrade: Variant = DB.upg_of_ship.get(ship_id, null)
	if upgrade_id != "":
		DB.upg_of_ship[ship_id] = upgrade_id

	var config := {
		"lane": 1050.0,
		"width": 520.0,
		"blue": [],
		"red": [],
		"blue_flag": false,
		"red_flag": false
	}
	var sim := Sim.new("normal", false, config)
	if upgrade_id != "":
		sim.ups[team][upgrade_id] = true

	preview_world.start(sim)
	preview_world.follow_on = false
	preview_world.cam_goal = Vector2.INF
	preview_world.cam_vel = Vector2.ZERO
	# Keep World._on_resize's actual in-game landscape rotation (-90 degrees).
	preview_world.zoom_k = 1.9
	preview_world._apply_zoom()

	var unit_def: Dictionary = sim.def_for(team, ship_id)
	var range_value: float = float(unit_def.get("rng", 180.0))
	var min_range: float = float(unit_def.get("minr", 0.0))
	var distance := clampf(range_value * 0.48, 70.0, 220.0)
	distance = maxf(distance, min_range + 26.0)
	if ship_id == "auger":
		distance = 36.0
	var ship_pos := Vector2(DB.CX, 620.0)
	var target_pos := ship_pos + Vector2(0.0, -distance)
	var attacker: Ent.Unit = sim.spawn(team, ship_id, ship_pos, 0.0)[0]
	attacker.has_slot = true
	attacker.slot = ship_pos
	attacker.hold_t = 999.0
	attacker.hold_p = ship_pos
	for i in attacker.cds.size():
		attacker.cds[i] = 0.16 + float(i) * 0.04

	var target: Ent.Unit = sim.spawn(opponent, "vanguard", target_pos, PI)[0]
	target.def = target.def.duplicate(true)
	target.def["sp"] = 0.0
	target.def["rng"] = 0.0
	target.def["w"] = [{"t": "gun", "tur": 0, "cd": 999.0, "dmg": 0.0}]
	target.cds = [999.0]
	target.vel = Vector2.ZERO
	target.has_slot = true
	target.slot = target_pos
	target.hold_t = 999.0
	target.hold_p = target_pos
	target.hp = 100000.0
	target.maxhp = 100000.0
	# Keep the target's real Vanguard shield capacity so leech, magnet and
	# shield-stripping effects can play out in the capture.

	# Siege hulls ignore enemy ships by design, so give them a real flagship target.
	if attacker.def.get("siege", 0):
		var flag: Ent.Flag = sim.flag[opponent]
		flag.alive = true
		flag.pos = target_pos
		flag.rot = PI
		flag.hp = 100000.0
		flag.maxhp = 100000.0
		flag.sh = 0.0
		flag.maxsh = 0.0
		flag.cds = [999.0, 999.0]

	# Menders require a damaged friendly hull to demonstrate their actual repair beam.
	var support_target: Ent.Unit = null
	var shield_recipient: Ent.Unit = null
	if ship_id == "mender":
		support_target = sim.spawn(team, "lancer", ship_pos + Vector2(52, 28), 0.0)[0]
		support_target.has_slot = true
		support_target.slot = support_target.pos
		support_target.hold_t = 999.0
		support_target.hold_p = support_target.pos
		support_target.hp = support_target.maxhp * 0.38
		support_target.sh = 0.0
	if upgrade_id == "aegis_bulwark":
		shield_recipient = sim.spawn(team, "lancer", ship_pos + Vector2(54, 24), 0.0)[0]
		shield_recipient.has_slot = true
		shield_recipient.slot = shield_recipient.pos
		shield_recipient.hold_t = 999.0
		shield_recipient.hold_p = shield_recipient.pos
		shield_recipient.hp = shield_recipient.maxhp * 0.42
		shield_recipient.sh = shield_recipient.maxsh * 0.2

	preview_world.cam.position = (ship_pos + target_pos) * 0.5
	preview_world.view = preview_world.view_rect()
	sim.fx.view = preview_world.view

	# Run a little before recording so turret traverse and AI target acquisition are visible.
	for warm in 18:
		sim.update(SIM_DT)
		await get_tree().process_frame
	preview_world.view = preview_world.view_rect()
	sim.fx.view = preview_world.view

	var frames_dir := "%s/%s-%s" % [FRAME_DIR, filename_id, team]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(frames_dir))
	for frame in FRAMES:
		for step in SIM_STEPS_PER_FRAME:
			sim.update(SIM_DT)
		preview_world.view = preview_world.view_rect()
		sim.fx.view = preview_world.view
		preview_world.time = sim.t
		for layer in preview_world.layers:
			layer.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.resize(640, 400, Image.INTERPOLATE_LANCZOS)
		var frame_path := "%s/frame-%03d.png" % [frames_dir, frame]
		var err := image.save_png(ProjectSettings.globalize_path(frame_path))
		if err != OK:
			push_error("Could not save combat frame " + frame_path)
			if previous_upgrade != null:
				DB.upg_of_ship[ship_id] = str(previous_upgrade)
			else:
				DB.upg_of_ship.erase(ship_id)
			return {"clip": false, "states": 0}

	var clip_path := "%s/%s-%s-attack.gif" % [OUTPUT_DIR, filename_id, team]
	# The workflow assembles the captured PNG frames into an animated GIF after Godot exits.
	var clip_marker := "%s/%s-%s-attack.pending" % [OUTPUT_DIR, filename_id, team]
	var marker_file := FileAccess.open(clip_marker, FileAccess.WRITE)
	if marker_file != null:
		marker_file.store_string(ProjectSettings.globalize_path(frames_dir) + "\n")
		marker_file.close()

	var states := await _export_states(sim, attacker, target, filename_id, team, upgrade_id, shield_recipient)
	if previous_upgrade != null:
		DB.upg_of_ship[ship_id] = str(previous_upgrade)
	else:
		DB.upg_of_ship.erase(ship_id)
	return {"clip": true, "states": states}

func _save_runtime_state(name: String, ship: Ent.Unit, art_team: String, enemy: Ent.Unit, ally: Ent.Unit = null) -> bool:
	var previous_team := ship.team
	var previous_key := ship.key
	var previous_enemy_team := enemy.team
	var previous_enemy_key := enemy.key
	var previous_ally_team := ally.team if ally != null else ""
	var previous_ally_key := ally.key if ally != null else ""
	var enemy_team := "red" if art_team == "blue" else "blue"
	ship.team = art_team
	ship.key = "ship:%s:%s" % [ship.d.id, art_team]
	enemy.team = enemy_team
	enemy.key = "ship:%s:%s" % [enemy.d.id, enemy_team]
	if ally != null:
		ally.team = art_team
		ally.key = "ship:%s:%s" % [ally.d.id, art_team]
	for layer in preview_world.layers:
		layer.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.resize(640, 400, Image.INTERPOLATE_LANCZOS)
	var path := "%s/%s-%s.png" % [OUTPUT_DIR, name, art_team]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	ship.team = previous_team
	ship.key = previous_key
	enemy.team = previous_enemy_team
	enemy.key = previous_enemy_key
	if ally != null:
		ally.team = previous_ally_team
		ally.key = previous_ally_key
	if error != OK:
		push_error("Could not save runtime state " + path)
		return false
	return true

func _save_state_for_teams(name: String, ship: Ent.Unit, teams: Array[String], enemy: Ent.Unit, ally: Ent.Unit = null) -> int:
	var count := 0
	for art_team in teams:
		if await _save_runtime_state(name, ship, art_team, enemy, ally):
			count += 1
	return count

func _export_states(sim: Sim, u: Ent.Unit, target: Ent.Unit, filename_id: String, team: String, upgrade_id: String, shield_recipient: Ent.Unit) -> int:
	var exported := 0
	var state_teams: Array[String] = []
	if team == "blue" or team == "red":
		state_teams.append("blue")
		state_teams.append("red")
	else:
		state_teams.append(team)
	var name := "%s" % filename_id

	u.sh = 0.0
	u.hp = u.maxhp * 0.52
	u.dstate = 0
	u.fire_t = 0.0
	u.wdis.clear()
	u.last_hit = sim.t
	if u.size == "l":
		sim._damage_state(u)
	exported += await _save_state_for_teams(name + "-damaged", u, state_teams, target)

	u.hp = u.maxhp * 0.18
	u.sh = 0.0
	u.dstate = 0
	u.fire_t = 3.0
	u.wdis.clear()
	if u.size == "l":
		sim._damage_state(u)
	exported += await _save_state_for_teams(name + "-critical", u, state_teams, target)

	if u.maxsh > 0.0:
		u.hp = u.maxhp
		u.sh = u.maxsh
		u.dstate = 0
		u.fire_t = 0.0
		u.last_hit = sim.t
		sim.fx.clear()
		var hit_from := u.pos + Vector2(-u.rad - 18.0, -u.length * 0.25)
		sim.damage(u, minf(24.0, u.maxsh * 0.2), "kinetic", hit_from, "m")
		exported += await _save_state_for_teams(name + "-shieldhit", u, state_teams, target)

	if u.def.get("barrier", 0) > 0:
		u.bar = float(u.def.barrier)
		u.bar_down = 0.0
		u.hp = u.maxhp
		u.sh = u.maxsh
		exported += await _save_state_for_teams(name + "-barrier", u, state_teams, target)

	if u.def.get("dome", 0) > 0:
		u.hp = u.maxhp
		u.sh = u.maxsh
		exported += await _save_state_for_teams(name + "-dome", u, state_teams, target)

	if upgrade_id == "aegis_bulwark" and shield_recipient != null:
		shield_recipient.bubble = 120.0
		shield_recipient.bubble_t = 6.0
		sim.fx.clear()
		var protected := shield_recipient
		sim.fx.bubble(func(): return {
			"c": protected.pos,
			"rx": protected.rad,
			"ry": protected.length * 0.4,
			"alive": protected.alive
		}, 6.0)
		# FX bubble normally fades in over time; capture a visible active phase.
		sim.fx.flashes[-1].life = 5.4
		exported += await _save_state_for_teams(name + "-shieldbubble", u, state_teams, target, shield_recipient)

	return exported
