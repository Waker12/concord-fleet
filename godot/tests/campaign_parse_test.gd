extends SceneTree

func _initialize() -> void:
	print("Compiling Campaign source directly for parser diagnostics...")
	var source: String = FileAccess.get_file_as_string("res://scripts/campaign/campaign.gd")
	if source.is_empty():
		push_error("Campaign source file could not be read.")
		quit(1)
		return
	var parsed := GDScript.new()
	parsed.source_code = source
	var result: Error = parsed.reload()
	if result != OK:
		push_error("Campaign GDScript compile failed with error code %d." % result)
		quit(1)
		return
	print("Campaign GDScript compiled successfully.")
	quit(0)
