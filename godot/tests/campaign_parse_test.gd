extends SceneTree

func _initialize() -> void:
	print("Loading Campaign script directly for parser diagnostics...")
	var campaign_script = load("res://scripts/campaign/campaign.gd")
	if campaign_script == null:
		push_error("Campaign script failed to load; see the parser diagnostic above.")
		quit(1)
		return
	print("Campaign script loaded successfully: ", campaign_script)
	quit(0)
