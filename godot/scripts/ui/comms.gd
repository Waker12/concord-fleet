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
	"derelict_contact": ["We're reading a dormant capital hulk. Reactor is cold; awaiting your decision, captain.", "Unpowered battleship in the debris field. No active weapons detected."],
	"derelict_activated": ["Reactor lit! Hostile capital is online—break off or destroy it!", "The hulk's drive just came alive. Weapons are tracking us!"],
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
	# --- scripted opening campaign dialogue ---
	"opening_emergency_allies": ["Earth Station has lost three structures. Emergency battle group, jump in now!"],
	"opening_bastion_arrival": ["{ace} here. The Resolute and her escorts are taking position. Keep your ships behind our guns."],
	"opening_heimdall_taunt": ["{bastion}, you brought a battlecruiser to a siege? I am {ace}. Watch me turn your precious reinforcements into wreckage."],
	"opening_station": ["Welcome home, Captain. Your refit bay is ready and the station is operating within normal parameters.", "Command has your ship cleared for departure. Nothing unusual on the scopes today."],
	"opening_refit": ["Engineering here. Swap a module or repair your hull before you head out. No rush.", "Your refit is logged, Captain. The yard crew says she is flight-ready."],
	"opening_mission": ["One simple assignment: inspect the derelict relay at {node}, recover its navigation core, and return. Follow the cyan waypoint.", "We've marked a nearby salvage beacon at {node}. Click open space to plot a course, then follow the waypoint."],
	"opening_objective": ["Relay is secure. Follow the gold waypoint back to Earth Station and click open space to plot your return course.", "Navigation core recovered. Return to Earth Station; your gold waypoint marks the route home."],
	"opening_return": ["Good work. Core received. I'll have the technicians look it over. Welcome back.", "Mission complete and no damage worth mentioning. You picked a quiet day for your first run."],
	"opening_contact": ["Command, we're detecting a warp signature beyond the lunar perimeter. Small profile. Probably a patrol.", "Unidentified contacts dropping out of warp. Weapons hot, but this looks manageable."],
	"opening_patrol": ["Hostile patrol confirmed. Concord escort is warping in now. Let's clear them out.", "Just a handful of raiders. Stay with the patrol and take them apart."],
	"opening_false_alarm": ["All hostiles destroyed. False alarm, then? Stand down and return to formation.", "That was almost embarrassing. Earth Control, the patrol is clear. We're coming home."],
	"opening_anomaly": ["Wait. That signature didn't disappear. It was masking something behind it.", "No... those aren't echoes. Multiple capital-class signatures. They're coming through together!"],
	"opening_nemesis": ["I am Admiral Kessa Vorn. You have mistaken this system's silence for safety. I have come to take your home apart.", "Concord command. Remember this voice, Captain. I am the one who will leave you nothing to return to."],
	"opening_siege": ["Earth Station's core is gone! The siege fleet has destroyed our base. All surviving ships, evacuate!", "The station has fallen. Repeat, Earth Station is lost. Get every surviving crew member off the platform!"],
	"opening_wave_two": ["More hostile signatures! A second siege group is entering the battlespace. Keep the station batteries focused on the Anvil.", "Command, another wave just translated in. They are screening the siege ships—do not let them reach the station unopposed."],
	"opening_station_critical": ["Earth Station is below half structural integrity! Evacuation crews, prepare to launch. All ships, keep those siege batteries off the core!", "Station integrity is failing. We are losing shield sections and outer docks. Captain, this is no longer a holding action—prepare to evacuate."],
	"opening_charge": ["Their spinal weapons are charging. Impact forecast in seconds. All batteries, concentrate fire!", "Station shields are collapsing under those siege lances. We need to break their firing cycle!"],
	"opening_station_fall": ["Earth Station is breaking apart! Structural integrity is gone—evacuate the docks!", "Command is lost. Repeat, Earth Station has been breached. All surviving ships, fall back!"],
	"opening_evac": ["Captain, this is Commander Solenne. I have a clear jump corridor. Get your ship to my marker—we are leaving now.", "We can't save the station. We can still save the people aboard. Follow my ship, Captain. Jump on my mark."],
	"opening_last_words": ["You survived, Captain. That is all we have left. Vorn has taken Earth, and she knows your name.", "Earth is gone. The fleet is scattered. But Vorn made one mistake: she left us alive."],
	# --- dynamic war chatter (the director picks these from what actually happens) ---
	"loss_ship": ["We lost the {ship}! Close up the line!", "{ship} is gone. No beacons.", "Lost contact with the {ship}.",
		"The {ship} just went up. Keep firing!"],
	"loss_big": ["The {ship} is down! All ships, cover the gap she left!", "We just lost a {ship}. Gods, that's a lot of crew.",
		"{ship} breaking apart! Lifeboats away, hold the line!"],
	"loss_ace": ["{name} is gone. Somebody make them pay for that.", "We lost {name}. Fleet, you have your orders: avenge her.",
		"{name}'s ship just vanished off my board..."],
	"loss_wing": ["Captain, your {ship} is down. We couldn't get to them in time.", "Your wingman's gone, captain. The {ship} is lost."],
	"loss_squad": ["Squadron's gone. All of them. Fleet Command, we need more ships here!", "That whole squadron just got wiped. Regroup on the captain!",
		"We're bleeding ships out here! Three down in seconds!"],
	"kill_big": ["Enemy {ship} destroyed! Did you see that burn?", "Their {ship} is breaking up! Push, push!", "Scratch one {ship}!"],
	"kill_ace": ["{name} is down! Their ace is dead!", "That was {name}. Not anymore.", "Splash {name}! Their pilots will feel that one."],
	"kill_squad": ["Enemy squadron broken! Press the attack!", "Their line is collapsing! Everyone forward!", "They're running out of ships. Keep it up!"],
	"captain_hurt": ["Captain, your hull is buckling. Pull back behind the line!", "Your ship's on fire, captain! Disengage if you can!",
		"Captain, shields gone and hull critical. Get out of there!"],
	"taunt_ally": ["{name}, your fleet is scrap. I'll hang your hull over my bridge.", "Is that all Concord has? {name}? I expected better.",
		"Run, {name}. It'll only take longer.", "{name}! I remember you. This time there's nobody to save you."],
	"retort_ally": ["Talk is cheap. Come and get it.", "Keep talking. My gunners need the range.", "I've buried better than you."],
	"big_arrive_ally": ["{name} on station. Relax, captain, the grown-ups are here.", "This is the {ship}. Point me at their best ship and stand back.",
		"{ship} arriving. I've been looking forward to this.", "The {ship} has arrived. Anything that moves over there is already dead."],
	"big_arrive_enemy": ["You hear that hum? That's the {ship}. Your little fleet ends here.", "{name} commanding the {ship}. Kneel, or burn.",
		"I brought the {ship}. I was told you'd be a challenge.", "The {ship} is here. This was never a fair fight."],
	"assist_call_ally": ["All Concord units near {node}, this is {name}. We need help, now!", "Mayday, mayday! Any ships in range, we're being overrun!",
		"Fleet Command, requesting immediate reinforcement. We're not retreating."],
	"assist_call_enemy": ["All units, converge on my position! Crush them!", "This is {name}. I want every ship in the sector here, now!",
		"Requesting support! They won't break, so we bring more guns."],
	"assist_none": ["Nobody's answering. We're on our own.", "No ships in range. Hold what you can."],
	"assist_come_ally": ["Hang on, we're jumping in!", "Reinforcements inbound. Hold on!"],
	"assist_come_enemy": ["Enemy reinforcements answering the call!", "More of them, warping in!"],
	"reinforce_out": ["{node} is under siege. We're jumping out to hold it. Good hunting, captain.",
		"Station at {node} is calling for help. Our squadron is going. Stay safe."],
	"warzone": ["Captain! Glad you could make it. We've been holding this line for hours.", "Welcome to the war, captain. Pick a target, any target.",
		"About time! The whole sector's on fire. Get in there!"],
}
const PILOT_NAMES := ["Rhee", "Okonkwo", "Varga", "Lindqvist", "Ito", "Sandoval", "Mbeki", "Petrov", "Achterberg", "Nakamura",
	"Quinlan", "Haddad", "Ferreira", "Kowalski", "Osei", "Brandt", "Castillo", "Duarte", "Yilmaz", "Novak"]
const SPEAKER := {"red": "Enemy commander", "blue": "Concord command", "pirate": "Rust Clan", "home": "Earth Command", "old": "Unknown signal",
	"command": "Fleet Command · Adm. Okafor",
	"ally_pilot": "Allied pilot", "enemy_pilot": "Enemy pilot"}
const COL := {"command": Color("#1fd4c8"), "red": Color("#ff5d4d"), "blue": Color("#4fb3ff"), "pirate": Color("#c6d84a"), "home": Color("#1fd4c8"), "old": Color("#d070ff")}

signal speaker_pos(p: Vector2)
var portrait: TextureRect
var name_l: Label
var text_l: Label
var full := ""
var shown := 0.0
var life := 0.0
var queue: Array = []

func _ready() -> void:
	# Dialogue must keep typing while tutorial choice cards pause the simulation.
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
	if kind.begins_with("chatter") or (data.has("pilot") and not data.has("ace")):
		# named pilots: a fresh voice each time
		who = "%s %s" % [["Lt.", "Ens.", "Sgt."][randi() % 3], PILOT_NAMES[randi() % PILOT_NAMES.size()]]
	if kind == "ally_capital" and data.has("ship"):
		who = "%s, %s" % [str(data.ship), SPEAKER.blue]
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
	var team: String = "blue" if m.side == "home" else m.side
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
	Audio.play("alert" if m.get("kind", "") == "ally_help" else "comms")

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
