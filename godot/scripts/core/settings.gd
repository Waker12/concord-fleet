extends Node
## Player settings, saved to user://settings.cfg. Applied on load and whenever changed.

signal changed

const PATH := "user://settings.cfg"
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]

var master := 0.8
var sfx := 0.9
var ambience := 0.7
var ui := 0.8
var fullscreen := false
var vsync := true
var resolution := 0           # index into RESOLUTIONS (windowed only)
var screen_shake := true
var edge_pan := true
var ui_scale := 1.0           # 0.8 .. 1.4
var show_fps := false
var plan_beat := true          # slow-mo planning beat before each round
var cam_pans := true           # the camera pans to big moments (capital warp-ins, Old Ones, the Nemesis)
var chatter := true            # pilot battle chatter in the comms box
var comms_on := true           # comms dialogue box at all
var difficulty := "normal"

func _ready() -> void:
	if not is_desktop():
		ui_scale = 1.2   # phones: larger touch targets in landscape
	load_settings()
	apply()

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	for k in ["master", "sfx", "ambience", "ui", "fullscreen", "vsync", "resolution", "screen_shake", "edge_pan", "ui_scale", "show_fps", "plan_beat", "difficulty", "cam_pans", "chatter", "comms_on"]:
		if c.has_section_key("settings", k):
			set(k, c.get_value("settings", k))

func save() -> void:
	var c := ConfigFile.new()
	for k in ["master", "sfx", "ambience", "ui", "fullscreen", "vsync", "resolution", "screen_shake", "edge_pan", "ui_scale", "show_fps", "plan_beat", "difficulty", "cam_pans", "chatter", "comms_on"]:
		c.set_value("settings", k, get(k))
	c.save(PATH)

func is_desktop() -> bool:
	return not OS.has_feature("mobile") and not OS.has_feature("web_android") and not OS.has_feature("web_ios")

func apply() -> void:
	_bus("Master", master)
	_bus("SFX", sfx)
	_bus("Ambience", ambience)
	_bus("UI", ui)
	if is_desktop() and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
		if fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var size: Vector2i = RESOLUTIONS[clampi(resolution, 0, RESOLUTIONS.size() - 1)]
			var screen := DisplayServer.screen_get_usable_rect()
			if size.x <= screen.size.x and size.y <= screen.size.y and DisplayServer.window_get_size() != size:
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(screen.position + Vector2i(Vector2(screen.size - size) / 2.0))
	changed.emit()

func _bus(bus_name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)
