extends SceneTree

func _initialize() -> void:
	var failed := false
	for path in [
		"res://scripts/game/sim.gd",
		"res://scripts/ui/hud.gd",
		"res://scripts/campaign/prologue.gd",
		"res://scripts/main.gd"
	]:
		var resource = load(path)
		if resource == null:
			push_error("SCRIPT_PARSE_SMOKE failed to load: " + path)
			failed = true
	if failed:
		quit(1)
	else:
		print("SCRIPT_PARSE_SMOKE PASS")
		quit(0)
