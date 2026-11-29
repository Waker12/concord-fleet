extends Node
## Visual check: boots the real game, starts a match, fast-forwards and saves screenshots.
## Run under a display: godot --path . --resolution WxH tests/shot.tscn -- <prefix>
func _ready() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "shot"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	while not Art.is_ready:
		await get_tree().process_frame
	await _frames(20)
	await _save(prefix + "_menu")
	main.menus.start_game.emit("normal")
	await _frames(10)
	var sim: Sim = main.sim
	sim.credits = 9000
	for i in 30 * 70:
		sim.update(1.0 / 30.0)
	sim.spawn("blue", "heimdall", sim.flag.blue.pos + Vector2(0, -320), 0.0)  # experimentals come from the Gantry now
	main.world.focus_front()
	for i in 30 * 30:
		sim.update(1.0 / 30.0)
	main.world.focus_front()
	await _frames(40)
	await _save(prefix + "_battle")
	main.world.zoom_step(2.0)
	await _frames(25)
	await _save(prefix + "_zoom")
	main.world.zoom_step(0.5)
	main.hud.open_sheet("build")
	await _frames(10)
	await _save(prefix + "_build")
	main.hud.close_sheet()
	main.hud.begin_place("defense", "", 175)
	await _frames(30)
	await _save(prefix + "_place")
	sim.place = {}
	main.set_paused(true)
	await _frames(5)
	await _save(prefix + "_pause")
	get_tree().quit()
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/out/%s.png" % n)
	print("saved ", n)
