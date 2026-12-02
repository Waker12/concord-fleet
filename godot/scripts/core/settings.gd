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
var minimap_on := true         # the battle minimap (toggle with the map button or N)
var plan_beat := true          # slow-mo planning beat before each round
var cam_pans := true           # the camera pans to big moments (capital warp-ins, Old Ones, the Nemesis)
var chatter := true            # pilot battle chatter in the comms box
var comms_on := true           # comms dialogue box at all
var difficulty := "normal"

var _mobile_runtime_cached := false

func _ready() -> void:
	_mobile_runtime_cached = _detect_mobile_runtime()
	load_settings()
	apply()

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	for k in ["master", "sfx", "ambience", "ui", "fullscreen", "vsync", "resolution", "screen_shake", "edge_pan", "ui_scale", "show_fps", "plan_beat", "difficulty", "cam_pans", "chatter", "comms_on", "minimap_on"]:
		if c.has_section_key("settings", k):
			set(k, c.get_value("settings", k))

func save() -> void:
	var c := ConfigFile.new()
	for k in ["master", "sfx", "ambience", "ui", "fullscreen", "vsync", "resolution", "screen_shake", "edge_pan", "ui_scale", "show_fps", "plan_beat", "difficulty", "cam_pans", "chatter", "comms_on", "minimap_on"]:
		c.set_value("settings", k, get(k))
	c.save(PATH)

## Screen-fit factor on top of the UI-size slider. Laptops and monitors (1080p and up) get 1.0: the
## 1280x720 layout scales up crisply. Phones get a smaller virtual screen so buttons stay ~36+ pt tall:
## iPhone 15 landscape (393 pt high) and vivo V27 (~393 dp) both land near 1.45.
func auto_scale() -> float:
	if OS.has_environment("CF_UI_AUTO"):   # tests: emulate a phone screen on the desktop
		return float(OS.get_environment("CF_UI_AUTO"))
	if is_desktop():
		return 1.0
	var short := 0.0
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("Math.min(window.innerWidth, window.innerHeight)", true)
		short = float(v) if v != null else 0.0
	else:
		var px := DisplayServer.screen_get_size()
		var dpi := float(DisplayServer.screen_get_dpi())
		short = minf(px.x, px.y) / maxf(1.0, dpi / 160.0)
	if short <= 0.0:
		return 1.35
	return clampf(720.0 / (short * 1.25), 1.0, 1.6)

## Notch / camera cut-out margins in UI units (native phones; the web page is kept inside the safe area by the browser).
func safe_insets(vp: Vector2) -> Rect2:
	if OS.has_feature("web"):
		# the hosting page reports the phone's notch insets in CSS px (window.cfSafe)
		var j = JavaScriptBridge.eval("window.cfSafe ? JSON.stringify(window.cfSafe()) : ''", true)
		if j == null or str(j) == "":
			return Rect2()
		var d = JSON.parse_string(str(j))
		if typeof(d) != TYPE_DICTIONARY or float(d.get("w", 0)) <= 0.0:
			return Rect2()
		var kw: float = vp.x / float(d.w)
		return Rect2(float(d.l) * kw, float(d.t) * kw, float(d.r) * kw, float(d.b) * kw)
	if is_desktop():
		return Rect2()
	var full := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if full.x <= 0 or safe.size.x <= 0:
		return Rect2()
	var k := vp.x / float(full.x)
	return Rect2(safe.position.x * k, safe.position.y * k, (full.x - safe.end.x) * k, (full.y - safe.end.y) * k)

## Cache browser/platform detection once; this is queried inside per-entity render loops.
func is_mobile_runtime() -> bool:
	return _mobile_runtime_cached

func _detect_mobile_runtime() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		var ua: Variant = JavaScriptBridge.eval("navigator.userAgent || ''", true)
		var agent := str(ua).to_lower()
		return agent.contains("android") or agent.contains("iphone") or agent.contains("ipad") or agent.contains("ipod")
	return false

func is_desktop() -> bool:
	return not is_mobile_runtime()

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
