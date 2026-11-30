class_name Comms
extends PanelContainer
## Comms dialogue box: a portrait (the speaker's ship), a name and a line, typed out, then it fades.
## Lines are picked at random per situation. {ace}, {ship} and {node} are filled in.

const LINES := {
	"enemy_taunt": ["Your little fleet ends here, Concord.", "We have your heading. Turn back while you can.",
		"Every jump you make, we're already waiting.", "Run, captain. It won't help."],
	"ace": ["{ace} here. I've been hunting you since Mars.", "They say you're good. Let's find out.",
		"Your wingmen are mine, captain. Then you.", "Remember the name {ace}. It's the last one you'll hear."],
	"ambush": ["Drop out now! Box them in!", "Surprise, captain. Nowhere left to run.", "Hit their rear. Leave nothing."],
	"enemy_capital": ["Capital ship on station. Burn them down.", "All batteries, fire at will.", "Bring the big guns forward."],
	"enemy_reinforce": ["More ships inbound. Keep the pressure on.", "Reinforcements on your position, commander."],
	"ally_warp": ["Concord squadron dropping in! Where do you want us?", "Hold on, captain, we're right behind you!",
		"Friendlies on your flank. Let's push them back."],
	"ally_capital": ["This is the {ship}. Clearing a path for you.", "{ship} on station. Get behind our guns.",
		"Big guns online, captain. Let's end this."],
	"ally_help": ["Mayday! {node} is under attack, we need you!", "Captain, {node} won't hold without you.",
		"{node} here. Enemy fleet on top of us, requesting support!"],
	"pirate": ["Nice salvage you're flying. We'll take it.", "Rust Clans don't pay. We collect.",
		"Everything that floats is ours, captain."],
	"pirate_paid": ["Pleasure doing business. Who do we shoot?", "Scrap's good. Point us at them."],
	"maw": ["THE MAW HUNGERS. FEED IT YOUR WRECKS.", "Come closer, little ship. The Maw is waiting."],
	"routed": ["Fall back! All ships, fall back!", "We can't hold! Jump out, jump out!"],
	"defector": ["Don't shoot! I'm switching sides, captain.", "I'm done with them. Take me in."],
	"deploy": ["Concordia deploying. Give us cover while we unfold.", "Citadel online. This sector is ours."],
	"convoy": ["Convoy here. Keep them off us and we'll make it across.", "Freighters moving. Don't let them through."],
	"mcv": ["A new Concordia is ready, captain. It needs an escort."],
	"ally_ace": ["{ace} on station. Good to fly with you, captain.", "This is {ace}. Form on me and keep the line tight!",
		"{ace} here. Let's give them a fight they'll remember.", "{ace} reporting. Point me at something and I'll break it."],
	"chatter_ally": ["Taking fire, shields holding!", "Splash one! Next target.", "Cover me, I'm going in.", "Keep it tight, push them back!",
		"Reloading, give me five seconds!", "Hull breach, still in the fight!", "Big one on the left, watch it!"],
	"chatter_enemy": ["Break their line!", "Focus their escorts!", "They're faltering, push!", "Reinforcements inbound, hold!",
		"Target the big one!", "Don't let them regroup!"],
	"nemesis": ["{ace} here. I've hunted you across the system, captain. It ends today.", "You can't outrun me, Concord. Nobody does.",
		"Every sector you run to, {ace} will be waiting."],
	"old_one": ["... unknown signal ... something vast is moving in the dark ...", "Sensors are screaming. Whatever that is, it's alive.",
		"It's tearing the structures apart. Friend, foe, it doesn't care."],
	"rift": ["Captain, a terror rift has opened at {node}. Something is coming through."],
}
const SPEAKER := {"red": "Enemy commander", "blue": "Concord command", "pirate": "Rust Clan", "home": "Earth Command", "old": "Unknown signal",
	"ally_pilot": "Allied pilot", "enemy_pilot": "Enemy pilot"}
const COL := {"red": Color("#ff5d4d"), "blue": Color("#4fb3ff"), "pirate": Color("#c6d84a"), "home": Color("#1fd4c8"), "old": Color("#d070ff")}

var portrait: TextureRect
var name_l: Label
var text_l: Label
var full := ""
var shown := 0.0
var life := 0.0
var queue: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(360, 0)
	var h := UI.hbox(10)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(56, 56)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(portrait)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l = UI.label("", 12, UI.FG, UI.mono)
	v.add_child(name_l)
	text_l = UI.label("", 14, UI.FG)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.custom_minimum_size = Vector2(270, 0)
	v.add_child(text_l)
	h.add_child(v)
	add_child(h)
	visible = false

## kind: a LINES key; side: red / blue / pirate / home; ship: hull id for the portrait; data: {ace, ship, node}.
func say(kind: String, side: String, ship: String, data := {}) -> void:
	if not LINES.has(kind) or not Settings.comms_on or (kind.begins_with("chatter") and not Settings.chatter):
		return
	if kind.begins_with("chatter") and (visible or not queue.is_empty()):
		return   # battle chatter never crowds out a real message
	var pool: Array = LINES[kind]
	var line: String = pool[randi() % pool.size()]
	for k in data.keys():
		line = line.replace("{%s}" % k, str(data[k]))
	var who: String = str(data.get("ace", "")) if data.has("ace") else SPEAKER.get(side, "Comms")
	if kind.begins_with("chatter"):
		who = SPEAKER.ally_pilot if side == "blue" else SPEAKER.enemy_pilot
	if kind == "ally_capital" and data.has("ship"):
		who = "%s, %s" % [str(data.ship), SPEAKER.blue]
	queue.append({"who": who, "line": line, "side": side, "ship": ship, "kind": kind})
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
	var team: String = "blue" if m.side == "home" else m.side
	portrait.texture = Art.icon("ship:%s:%s" % [m.ship, team]) if m.ship != "" else Art.icon("st:citadel:blue")
	name_l.text = str(m.who).to_upper()
	name_l.add_theme_color_override("font_color", col)
	full = m.line
	shown = 0.0
	text_l.text = ""
	life = 4.5
	add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.045, 0.07, 0.94), Color(col, 0.7), 10))
	modulate.a = 1.0
	visible = true
	Audio.play("alert" if m.get("kind", "") == "ally_help" else "comms")

func _process(dt: float) -> void:
	if not visible:
		return
	shown += dt * 45.0
	text_l.text = full.substr(0, int(shown))
	life -= dt
	if life < 0.4:
		modulate.a = clampf(life / 0.4, 0.0, 1.0)
	if life <= 0.0:
		_next()
