extends Node
## Diagnostic: HUD sizes at the current window size.
func _ready() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 40:
		await get_tree().process_frame
	while not Art.is_ready:
		await get_tree().process_frame
	main.menus.start_game.emit("normal")
	for i in 30:
		await get_tree().process_frame
	var h: Hud = main.hud
	print("window=", DisplayServer.window_get_size(), " viewport=", get_viewport().get_visible_rect().size, " content_scale=", get_window().content_scale_size)
	print("hud size=", h.size, " pos=", h.position, " top size=", h.top.size, " top min=", h.top.get_combined_minimum_size())
	for c in h.top.get_children():
		print("  ", c.get_class(), " min=", c.get_combined_minimum_size())
	get_tree().quit()
