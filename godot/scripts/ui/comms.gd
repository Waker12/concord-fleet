class_name Comms
extends PanelContainer
## Comms dialogue box: a portrait (the speaker's ship), a name and a line, typed out, then it fades.
## Lines are picked at random per situation. {ace}, {ship} and {name} are filled in.

const LINES := {
	"ace": ["{ace} here. I've been hunting you since Mars.", "They say you're good. Let's find out.",
		"Your wingmen are mine, captain. Then you.", "Remember the name {ace}. It's the last one you'll hear."],
	"ally_ace": ["{ace} on station. Good to fly with you, captain.", "This is {ace}. Form on me and keep the line tight!",
		"{ace} here. Let's give them a fight they'll remember.", "{ace} reporting. Point me at something and I'll break it."],
	"big_arrive_ally": ["{name} on station. Relax, captain, the grown-ups are here.", "This is the {ship}. Point me at their best ship and stand back.",
		"{ship} arriving. I've been looking forward to this.", "The {ship} has arrived. Anything that moves over there is already dead."],
	"big_arrive_enemy": ["You hear that hum? That's the {ship}. Your little fleet ends here.", "{name} commanding the {ship}. Kneel, or burn.",
		"I brought the {ship}. I was told you'd be a challenge.", "The {ship} is here. This was never a fair fight."],
}
const SPEAKER := {"red": "Enemy commander", "blue": "Concord command"}
const COL := {"red": Color("#ff5d4d"), "blue": Color("#4fb3ff")}

signal speaker_pos(p: Vector2)
var portrait: TextureRect
var name_l: Label
var text_l: Label
var full := ""
var shown := 0.0
var life := 0.0
var queue: Array = []

func _ready() -> void:
	# Dialogue keeps typing while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ZERO
	clip_contents = true
	var h := UI.hbox(10)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(58, 58) if Settings.is_desktop() else Vector2(46, 46)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	h.add_child(portrait)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	name_l = UI.label("", 14 if Settings.is_desktop() else 12, UI.FG, UI.mono)
	v.add_child(name_l)
	text_l = UI.label("", 14 if Settings.is_desktop() else 12, UI.FG)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.custom_minimum_size = Vector2(0, 48 if Settings.is_desktop() else 30)
	text_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text_l.max_lines_visible = 4 if Settings.is_desktop() else 3
	text_l.clip_text = true
	v.add_child(text_l)
	h.add_child(v)
	add_child(h)
	visible = false

## kind: a LINES key; side: red / blue; ship: hull id for the portrait; data: {ace, ship, name, pos}.
func say(kind: String, side: String, ship: String, data := {}) -> void:
	if not LINES.has(kind) or not Settings.comms_on:
		return
	var pool: Array = LINES[kind]
	var line: String = pool[randi() % pool.size()]
	for k in data.keys():
		line = line.replace("{%s}" % k, str(data[k]))
	var who: String = str(data.get("ace", "")) if data.has("ace") else SPEAKER.get(side, "Comms")
	queue.append({"who": who, "line": line, "side": side, "ship": ship, "kind": kind, "pos": data.get("pos", Vector2.INF)})
	if queue.size() > 3:
		queue.pop_front()
	if not visible:
		_next()

func _next() -> void:
	if queue.is_empty():
		visible = false
		return
	var m: Dictionary = queue.pop_front()
	var col: Color = COL.get(m.side, UI.FG)
	portrait.texture = Portrait.face(str(m.who), m.side)
	if m.pos != Vector2.INF:
		speaker_pos.emit(m.pos)   # the camera glances at whoever is talking
	name_l.text = str(m.who).to_upper()
	name_l.add_theme_color_override("font_color", col)
	full = m.line
	shown = 0.0
	text_l.text = ""
	life = 4.5
	add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.94), Color(col, 0.7), 10))
	modulate.a = 1.0
	visible = true
	Audio.play("comms")

func _process(dt: float) -> void:
	if not visible:
		return
	shown = minf(float(full.length()), shown + dt * 34.0)
	text_l.text = full.substr(0, int(shown))
	# Give the line time to finish typing before its display lifetime starts.
	if shown < float(full.length()) or get_tree().paused:
		return
	life -= dt
	if life < 0.4:
		modulate.a = clampf(life / 0.4, 0.0, 1.0)
	if life <= 0.0:
		_next()
