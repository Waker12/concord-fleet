extends Node
## Layout check per device: boots the real game into the campaign and saves battle / fleet / station / starmap shots.
##   CF_UI_AUTO=1.47 godot --path . --resolution 852x393 tests/device_shot.tscn -- iphone15
func _ready() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "device"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	while not Art.is_ready:
		await get_tree().process_frame
	await _frames(20)
	await _save(prefix + "_menu")
	main.menus.start_campaign.emit()
	await _frames(10)
	for i in 30 * 8:
		main.sim.update(1.0 / 30.0)
	await _frames(30)
	await _save(prefix + "_battle")
	main.hud.open_sheet("fleet")
	await _frames(10)
	await _save(prefix + "_fleet")
	main.hud.close_sheet()
	main.hud.open_sheet("station")
	await _frames(10)
	await _save(prefix + "_station")
	main.hud.close_sheet()
	main.hud.hub_tab = "fleets"
	main.hud.open_sheet("station")
	await _frames(10)
	await _save(prefix + "_requests")
	main.hud.close_sheet()
	main.sim.salvage = 300
	main.hud.open_sheet("warpin")
	await _frames(10)
	await _save(prefix + "_warpin")
	main.hud.close_sheet()
	Engineering.fit(main.camp.eng, 0)
	main.sim.tech = 6
	main.hud.open_sheet("eng")
	await _frames(10)
	await _save(prefix + "_eng")
	main.hud.close_sheet()
	main.show_starmap(true)
	await _frames(15)
	await _save(prefix + "_map")
	get_tree().quit()
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/out/%s.png" % n)
	print("saved ", n, " ", get_viewport().get_visible_rect().size)
