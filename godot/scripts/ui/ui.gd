class_name UI
extends RefCounted
## Shared look: dark glass panels, mono numerals, one amber accent for things you can act on.

const BG := Color("#080b11")
const PANEL := Color(0.031, 0.047, 0.07, 0.88)
const LINE := Color(1, 1, 1, 0.14)
const FG := Color("#d9e1eb")
const MUTED := Color("#8393a8")
const ACCENT := Color("#f0b44c")
const BLUE := Color("#4fb3ff")
const BLUE_L := Color("#7cc8ff")
const RED := Color("#ff5d4d")
const SHIELD := Color("#7fe3ff")
const ORE := Color("#ffb347")
const HEAL := Color("#6dff9e")

static var display: Font
static var display_bold: Font
static var body: Font
static var mono: Font
static var theme: Theme

static func init() -> void:
	if theme != null:
		return
	display = load("res://assets/fonts/ChakraPetch-SemiBold.ttf")
	display_bold = load("res://assets/fonts/ChakraPetch-Bold.ttf")
	body = load("res://assets/fonts/IBMPlexSans.ttf")
	mono = load("res://assets/fonts/IBMPlexMono-Medium.ttf")
	theme = Theme.new()
	theme.default_font = body
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", FG)
	theme.set_color("font_color", "Button", FG)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color("#04121f"))
	theme.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_font("font", "Button", display)
	theme.set_font_size("font_size", "Button", 14)
	theme.set_stylebox("normal", "Button", box(PANEL, LINE, 10))
	theme.set_stylebox("hover", "Button", box(Color(0.07, 0.1, 0.15, 0.95), Color(1, 1, 1, 0.3), 10))
	theme.set_stylebox("pressed", "Button", box(BLUE, BLUE, 10))
	theme.set_stylebox("disabled", "Button", box(Color(0.03, 0.04, 0.06, 0.7), Color(1, 1, 1, 0.06), 10))
	theme.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), ACCENT, 10, 2))
	theme.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 12))
	theme.set_stylebox("panel", "Panel", box(PANEL, LINE, 12))
	theme.set_color("font_color", "CheckButton", FG)
	theme.set_font("font", "CheckButton", body)
	theme.set_stylebox("slider", "HSlider", box(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), 3))
	theme.set_stylebox("grabber_area", "HSlider", box(ACCENT, Color(0, 0, 0, 0), 3))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, Color(0, 0, 0, 0), 3))
	theme.set_color("font_color", "OptionButton", FG)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	theme.set_stylebox("panel", "ScrollContainer", sb)

static func box(bg: Color, border: Color, radius := 10, bw := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	s.anti_aliasing = true
	return s

static func label(text: String, size := 14, color := FG, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	return l

static func button(text: String, cb: Callable, min_h := 44.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = min_h
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	return b

static func accent_button(text: String, cb: Callable, min_h := 52.0) -> Button:
	var b := button(text, cb, min_h)
	b.add_theme_stylebox_override("normal", box(ACCENT, ACCENT, 12))
	b.add_theme_stylebox_override("hover", box(ACCENT.lightened(0.15), ACCENT, 12))
	b.add_theme_stylebox_override("pressed", box(ACCENT.darkened(0.2), ACCENT, 12))
	b.add_theme_color_override("font_color", Color("#1a1205"))
	b.add_theme_color_override("font_hover_color", Color("#1a1205"))
	b.add_theme_font_override("font", display_bold)
	b.add_theme_font_size_override("font_size", 18)
	return b

static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func fmt(n: float) -> String:
	var s := str(int(floor(n)))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out
