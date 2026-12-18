extends Node
## Entry point: bakes the art, shows the menu (with a live battle behind it), runs the fixed-step
## skirmish simulation and routes hotkeys. Landscape on every platform.
## The old solar campaign (galaxy map, strategic war, prologue) lives in archive/campaign/.

var world: World
var hud: Hud
var menus: Menus
var bestiary: Bestiary
var sim: Sim
var fps: Label
var playing := false
var paused := false
var tac_pause := false   # tactical pause: the battle freezes, the camera and taps still work (tap ships for details)
var battle_speed := 1.0
var _last_pan := 0
var _web_diag_elapsed := 0.0
var web_diag_enabled := false
var _diag_sim_update_ms := 0.0

func toggle_battle_speed() -> void:
	if not playing or sim == null or paused or tac_pause or sim.over != "":
		return
	battle_speed = 1.5 if is_equal_approx(battle_speed, 1.0) else 1.0
	hud.set_speed_label(battle_speed)
	Audio.ui("tap")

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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# A URL flag launches the real rendered stress test in the exported Web build.
	if OS.has_feature("web") and str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('renderbench') || ''", true)) == "1":
		var render_benchmark := Node.new()
		render_benchmark.set_script(load("res://scripts/dev/render_perf.gd"))
		add_child(render_benchmark)
		return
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
	hud.speed_pressed.connect(toggle_battle_speed)
	hud.menu_pressed.connect(func(): set_paused(true))
	menus.start_game.connect(_on_start)
	bestiary = Bestiary.new()
	bestiary.visible = false
	ui.add_child(bestiary)
	menus.open_bestiary.connect(func(): bestiary.open())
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
	await Art.bake_all()
	_attract()
	menus.show_start()

## UI units: 1280×720 (expanded to the screen's aspect), scaled by the UI-size setting.
func _fit() -> void:
	var win := get_window()
	if win.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED:
		return
	var k: float = Settings.ui_scale * Settings.auto_scale()
	win.content_scale_size = Vector2i(int(1280 / k), int(720 / k))

## Free the previous battle before a new one replaces it (breaks its RefCounted cycles; see Sim.dispose).
func _release_sim() -> void:
	if sim != null:
		sim.dispose()
		sim = null

## A quiet AI-vs-AI battle runs behind the start menu.
func _attract() -> void:
	battle_speed = 1.0
	Engine.time_scale = 1.0
	_release_sim()
	hud.sim = null   # the HUD must stop polling the disposed battle
	sim = Sim.new("normal", false)
	sim.stance = "push"
	world.start(sim)
	world.focus(Vector2(DB.CX, 900))
	Audio.enabled = false
	playing = false
	hud.visible = false

func _restart() -> void:
	_on_start(Settings.difficulty)

## A capital ship died on screen: a short slow-motion beat.
func _slowmo() -> void:
	if Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.35
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func _on_start(diff: String) -> void:
	battle_speed = 1.0
	Engine.time_scale = 1.0
	Audio.stop_all()
	Audio.enabled = true
	_release_sim()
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
	battle_speed = 1.0
	Engine.time_scale = 1.0
	paused = false
	get_tree().paused = false
	_attract()
	menus.show_start()

func _on_over(winner: String) -> void:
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
		menus.show_pause("%s · round %d · %d:%02d" % [Settings.difficulty.capitalize(), sim.wave + 1, int(sim.t / 60), int(fmod(sim.t, 60))])
	else:
		menus.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if playing and not paused and not Settings.is_desktop():
			set_paused(true)

func _physics_process(dt: float) -> void:
	if sim == null or not Art.is_ready:
		return
	if (bestiary != null and bestiary.visible) or paused or tac_pause or get_tree().paused:
		return
	var battle_dt: float = dt * battle_speed
	var sim_started_usec := Time.get_ticks_usec()
	sim.update(battle_dt)
	_diag_sim_update_ms = float(Time.get_ticks_usec() - sim_started_usec) / 1000.0
	if web_diag_enabled:
		_web_diag_elapsed += dt
		if _web_diag_elapsed >= 15.0:
			_web_diag_elapsed = 0.0
			var art_stats: Dictionary = Art.get_stats()
			print("[CF_DIAG] fps=%d ships=%d bolts=%d particles=%d flashes=%d texture_mem_mb=%.1f art=%s" % [Engine.get_frames_per_second(), sim.units.size(), sim.fx.bolts.size(), sim.fx.parts.size(), sim.fx.flashes.size(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, str(art_stats)])
	if web_diag_enabled:
		var art_stats: Dictionary = Art.get_stats()
		var texture_mb: float = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
		var perf: Dictionary = BattlePerf.snapshot()
		var draw_stats: Dictionary = world.draw_timing_snapshot()
		var draw_lines: Array[String] = []
		for layer_name in ["ground", "ships", "glow", "under", "engines", "over", "top", "bg"]:
			var timing: Dictionary = draw_stats.get(layer_name, {})
			if not timing.is_empty():
				draw_lines.append("%s %.1f/%.1f" % [str(layer_name), float(timing.last_ms), float(timing.peak_ms)])
		var audio_stats: Dictionary = Audio.mobile_audio_stats() if Audio.has_method("mobile_audio_stats") else {}
		fps.text = "CF DIAGNOSTICS\n%d FPS · %d ships · Sim %.1f ms\n%d bolts · %d particles · %d flashes\nDraw ms last/peak: %s\nAudio played/dropped: %s/%s\nPerf: %s · %.1f ms\nFX caps: %d parts / %d flashes\nTexture memory: %.1f MB\nAtlas: %.1f MB · %d pages\nURL: ?debug=0 to hide" % [Engine.get_frames_per_second(), sim.units.size(), _diag_sim_update_ms, sim.fx.bolts.size(), sim.fx.parts.size(), sim.fx.flashes.size(), " | ".join(draw_lines), str(audio_stats.get("played", "-")), str(audio_stats.get("dropped", "-")), perf.tier, perf.frame_ms, perf.fx_caps.parts, perf.fx_caps.flashes, texture_mb, art_stats.atlas_estimated_bytes / 1048576.0, art_stats.atlas_pages]
	elif Settings.show_fps:
		fps.text = "%d fps · %d ships · %d fx" % [Engine.get_frames_per_second(), sim.units.size(), sim.fx.bolts.size() + sim.fx.parts.size()]
	else:
		fps.text = ""


func _unhandled_input(ev: InputEvent) -> void:
	if not ev.is_pressed() or ev.is_echo():
		return
	if bestiary != null and bestiary.visible and ev.is_action("pause"):
		bestiary.close()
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
	elif ev is InputEventKey and ev.physical_keycode == KEY_T: toggle_battle_speed()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_SPACE and playing:
		toggle_tac_pause()
	elif ev is InputEventKey and ev.physical_keycode == KEY_SPACE:
		world.manual_t = 0.0
		world.cam_goal = Vector2.INF
	else:
		return
	get_viewport().set_input_as_handled()
