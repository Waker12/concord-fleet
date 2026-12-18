extends SceneTree

func _initialize() -> void:
	var failed := false
	for path in [
		"res://scripts/game/sim.gd",
		"res://scripts/core/battle_performance.gd",
		"res://scripts/ui/hud.gd",
		"res://scripts/ui/menus.gd",
		"res://scripts/game/world.gd",
		"res://scripts/main.gd",
		"res://tests/render_perf.gd",
		"res://tests/audio_voice_test.gd"
	]:
		var resource = load(path)
		if resource == null or not resource.can_instantiate():
			push_error("SCRIPT_PARSE_SMOKE failed to compile: " + path)
			failed = true
	if failed:
		quit(1)
	else:
		print("SCRIPT_PARSE_SMOKE PASS")
		quit(0)
