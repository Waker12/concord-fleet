extends Node
## Game data: hulls, stations, upgrades and rules, exported from the HTML prototype by
## tools/export_data.js. Also holds the shared palettes and turret constants.

const W0 := 520.0         # reference width used by authored positions and field data
var W := 1800.0           # standard tactical arena width; battles are square
const H0 := 1800.0        # standard tactical arena length
var H := 1800.0           # this battle's square arena length (campaign: 1440 or 1050)
const WAVE := 20.0        # seconds per round: every dock launches together at the start of a round
const OT_ROUND := 8        # overtime: from this round on, structures and flagships take more damage
const OT_STEP := 0.2       # +20% per round past OT_ROUND
const PLAN := 5.0         # seconds before each launch that the planning card is shown (time keeps running)
const FORT := 0.5         # building armor: non-siege damage to structures and flagships
var CX := 900.0
const CAP_BUILD := 54.0
const ZMIN := 0.5
const ZMAX := 2.4

var ships: Dictionary = {}      # id -> hull dict (parts, turrets, engines, bounds, ...)
var stations: Dictionary = {}
var upgrades: Array = []
var upg: Dictionary = {}        # id -> upgrade
var upg_of_ship: Dictionary = {}  # ship id -> upgrade id
var U: Dictionary = {}          # unit stats
var COST: Dictionary = {}
var WARP: Array = []
var STHP: Dictionary = {}
var STS: Dictionary = {}
var LAYOUT: Dictionary = {}
var LINES: Dictionary = {}
var FIELDS: Array = []
var LINES0: Dictionary = {}
var FIELDS0: Array = []

## Set this battle's lane length: fleet lines and asteroid fields scale with it; bases keep their distance
## from their own end (use `by()` for positions measured from the blue end).
## Ship classes (replace the old T1/T2/T3 tiers): light, medium, large, capital (the experimentals).
const CLASS := {
	"wasp": "light", "lancer": "light", "aegis": "light", "warden": "light", "wraith": "light",
	"tempest": "medium", "cinder": "medium", "pike": "medium", "harrier": "medium",
	"hornet": "medium", "prism": "medium", "mender": "medium", "falchion": "medium", "vanguard": "medium",
	"herald": "medium", "auger": "medium", "bombard": "medium", "breacher": "medium",
	"bastion": "large", "hive": "large", "leviathan": "large", "paladin": "large", "anvil": "large", "condor": "large",
	"gnat": "light", "jackal": "light", "magpie": "medium", "torch": "medium", "scrapmother": "large", "maw": "capital",
	"concordia": "large", "kraken": "capital", "brood": "light",
	"heimdall": "capital", "minotaur": "capital", "dominion": "capital", "tyrant": "capital", "halo": "capital",
}
const CLASS_NAME := {"light": "Light", "medium": "Medium", "large": "Large", "capital": "Capital"}
## Hull type and weight (1 light, 2 standard, 3 heavy) for the type icons.
const HULL := {
	"wasp": ["frigate", 1], "lancer": ["frigate", 2], "aegis": ["frigate", 2], "warden": ["frigate", 2], "wraith": ["frigate", 2],
	"vanguard": ["frigate", 3], "herald": ["frigate", 3],
	"hornet": ["destroyer", 1], "prism": ["destroyer", 1], "falchion": ["destroyer", 2],
	"tempest": ["destroyer", 2], "pike": ["destroyer", 3], "cinder": ["frigate", 3], "harrier": ["destroyer", 3],
	"mender": ["support", 2],
	"auger": ["siege", 1], "bombard": ["siege", 2], "breacher": ["siege", 3], "anvil": ["siege", 3],
	"bastion": ["cruiser", 3], "paladin": ["battleship", 2], "leviathan": ["battleship", 3],
	"hive": ["carrier", 2], "condor": ["carrier", 3],
	"heimdall": ["dreadnought", 3], "minotaur": ["dreadnought", 3], "dominion": ["dreadnought", 3], "tyrant": ["dreadnought", 3], "halo": ["dreadnought", 3],
	"concordia": ["command", 3],
	"gnat": ["frigate", 1], "jackal": ["frigate", 2], "magpie": ["support", 2], "torch": ["destroyer", 2], "scrapmother": ["carrier", 2], "maw": ["dreadnought", 3],
	"kraken": ["dreadnought", 3],
}
const WEIGHT_NAME := ["", "Light", "", "Heavy"]
## Hulls that can fly in an allied task group (baked with green accents).
const TASK_SHIPS := ["concordia", "aegis", "lancer", "vanguard", "wasp", "hornet", "falchion", "prism", "paladin", "bastion", "bombard", "breacher", "tempest", "cinder", "pike", "harrier"]

func hull_of(id: String) -> Array:
	return HULL.get(id, ["frigate", 2])

## "Heavy frigate", "Destroyer", "Light siege ship"...
func hull_name(id: String) -> String:
	var h: Array = hull_of(id)
	var t: String = {"siege": "siege ship", "support": "support ship", "command": "command ship"}.get(h[0], h[0])
	var w: String = WEIGHT_NAME[h[1]]
	return (w + " " + t) if w != "" else t.capitalize()

func hull_icon(id: String) -> String:
	var h: Array = hull_of(id)
	return "hull_%s_%d" % [h[0], h[1]]

func ship_class(id: String) -> String:
	return CLASS.get(id, "medium")

func class_name_of(id: String) -> String:
	return CLASS_NAME[ship_class(id)]

func set_lane(h: float, w := H0) -> void:
	H = h
	W = w
	CX = w / 2.0
	var k := h / H0
	LINES = LINES0.duplicate(true)
	for team in LINES.keys():
		for key in LINES[team].keys():
			LINES[team][key] = float(LINES0[team][key]) * k
	FIELDS = FIELDS0.duplicate(true)
	for f in FIELDS:
		f.y = float(f.y) * k
		f.x = CX + (float(f.x) - W0 / 2.0) * w / W0
		for r in f.rocks:
			r.x = CX + (float(r.x) - W0 / 2.0) * w / W0
		for r in f.rocks:
			r.y = float(r.y) * k

## A y measured on the full lane from the blue end, moved onto this lane.
func by(y: float) -> float:
	return y + (H - H0)
var SITES: Array = []
var MULT: Dictionary = {}

const TEAMS := {
	"blue": {"t": Color("#4fb3ff"), "l": Color("#b5e2ff"), "d": Color("#17558c"), "e": Color("#7cc8ff")},
	"red": {"t": Color("#ff5d4d"), "l": Color("#ffbcb2"), "d": Color("#8a1f17"), "e": Color("#ffa06a")},
	"pirate": {"t": Color("#c6d84a"), "l": Color("#eef7b0"), "d": Color("#4d5a12"), "e": Color("#d8ff6a")},
	"green": {"t": Color("#5be08a"), "l": Color("#c4ffd6"), "d": Color("#1d6b3a"), "e": Color("#8fffb0")},
	"civ": {"t": Color("#e8dcb0"), "l": Color("#fff8e0"), "d": Color("#6a6044"), "e": Color("#ffe8a0")},
	"old": {"t": Color("#b040ff"), "l": Color("#e6b3ff"), "d": Color("#3a1050"), "e": Color("#d070ff")},
}
## Rust Clan hulls: grimy gunmetal and rust brown instead of clean grey.
const SHADE_PIRATE := {
	"H": [Color("#9a8f80"), Color("#655b4f"), Color("#2e2822")],
	"D": [Color("#5a5048"), Color("#3a332d"), Color("#1a1612")],
	"P": [Color("#a2724a"), Color("#6e4a2c"), Color("#382414")],
	"V": [Color("#080b10"), Color("#030508"), Color("#010203")],
}
## Old Ones: dark violet flesh and bone instead of metal.
const SHADE_OLD := {
	"H": [Color("#6a4a7a"), Color("#3e2a4c"), Color("#1a1024")],
	"D": [Color("#3a2644"), Color("#24162c"), Color("#100a14")],
	"P": [Color("#8a6a7a"), Color("#5a4050"), Color("#2a1a24")],
	"V": [Color("#0a0410"), Color("#05020a"), Color("#020104")],
}
const SHADE := {
	"H": [Color("#e6e4dc"), Color("#8f9eb2"), Color("#2b3749")],
	"D": [Color("#657080"), Color("#374252"), Color("#151b26")],
	"P": [Color("#c2c9d2"), Color("#6f7e92"), Color("#273244")],
	"V": [Color("#0e1520"), Color("#080d14"), Color("#04070c")],
}
const GLOWC := {"ion": Color("#6f9cff"), "mine": Color("#ff7050"), "hammer": Color("#ffb04a"), "wave": Color("#c4d4ff"),
	"plasma": Color("#b38cff"), "warp": Color("#8fb8ff"), "glass": Color("#7fc4ef"), "mtip": Color("#ff9a3c"), "W": Color("#e6f5ff"),
	"crystal": Color("#ff5ad1"), "heal": Color("#6dff9e"), "rail": Color("#ffb070"), "spinal": Color("#ffe08a"), "ore": Color("#ffb347"),
	"shield": Color("#7fe3ff"), "lanceC": Color("#8ff0ff"), "photon": Color("#ff7a4a")}
## weapon colors are fixed by damage type, never by team
const WC := {"hammer": Color("#ffb04a"), "wave": Color("#c4d4ff"), "plasma": Color("#b38cff"), "ion": Color("#5c8cff"), "warp": Color("#8fb8ff"),
	"laser": Color("#6ee7ff"), "pulse": Color("#6ee7ff"), "kinetic": Color("#ff7a2e"), "flak": Color("#b9c0ca"), "pd": Color("#ffc861"),
	"missile": Color("#ff9a3c"), "beam": Color("#ff5ad1"), "heal": Color("#6dff9e"), "ore": Color("#ffb347"), "spinal": Color("#ffe08a"),
	"lance": Color("#8ff0ff"), "shield": Color("#7fe3ff"), "tracer": Color("#ffb35c"), "photon": Color("#ff6a3d")}
## turret barrel length (in turret radii) and traverse rate (rad/s)
const TL := {"quad": [2.9, 0.9], "pod": [1.2, 1.6], "ion": [2.2, 1.2], "artillery": [3.3, 0.6], "cannon": [2.9, 1.7], "battery": [3.0, 1.1],
	"lance": [2.8, 1.8], "prism": [2.0, 2.2], "dish": [1.0, 1.0], "rail": [2.3, 2.4], "laser": [2.0, 4.5], "flak": [1.5, 3.2], "pd": [1.9, 10.0], "heal": [0.2, 3.0], "tether": [1.9, 2.0]}

func _ready() -> void:
	ships = _load("res://data/ships.json")
	stations = _load("res://data/stations.json")
	upgrades = _load("res://data/upgrades.json")
	var g: Dictionary = _load("res://data/game.json")
	U = g.U; COST = g.COST; WARP = g.WARP; STHP = g.STHP; STS = g.STS; LAYOUT = g.LAYOUT
	LINES = g.LINES; FIELDS = g.FIELDS; SITES = g.SITES; MULT = g.MULT
	LINES0 = LINES.duplicate(true)
	FIELDS0 = FIELDS.duplicate(true)
	for u in upgrades:
		upg[u.id] = u
		if u.ship != null:
			upg_of_ship[u.ship] = u.id

func _load(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("missing data file " + path)
		return {}
	return JSON.parse_string(f.get_as_text())

## The hull a team currently fields for a ship id (base, or the refitted variant once researched).
func hull_for(ship_id: String, ups: Dictionary) -> Dictionary:
	var u = upg_of_ship.get(ship_id)
	if u != null and ups.has(u):
		var key: String = ship_id + "+" + u
		if ships.has(key):
			return ships[key]
	return ships[ship_id]

func def_of(id: String) -> Dictionary:
	if ships.has(id):
		return ships[id]
	return stations.get(id, {})

func tl_len(t: String) -> float:
	return TL.get(t, [1.0, 2.0])[0]

func tl_rate(t: String) -> float:
	return TL.get(t, [1.0, 2.0])[1]

func warp_of(id: String) -> Dictionary:
	for o in WARP:
		if o.id == id:
			return o
	return {}
