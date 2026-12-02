extends Node
## Sound playback. Every sound has several pre-rendered takes (tools/gen_sfx.py) played through
## an AudioStreamRandomizer with slight pitch drift, so repeated fire never sounds identical.
## Positional voices come from a fixed pool (oldest voice is stolen); a per-sound gap stops
## a 40-gun volley from stacking into noise.

const POOL := 28
const GAP := 0.09
const MAX_VOICES_PER_SOUND := 6
## name -> [bus, volume dB, pitch randomness]
const MIX := {
	"pew": ["Weapons", -6.0, 1.06], "laser": ["Weapons", -3.0, 1.05], "pd": ["Weapons", -8.0, 1.1], "drone": ["Weapons", -6.0, 1.08],
	"battery_charge": ["Weapons", -4.0, 1.04], "battery_charge_laser": ["Weapons", -4.0, 1.04],
	"battery_fire": ["Weapons", 0.0, 1.04], "battery_fire_heavy": ["Weapons", 1.0, 1.03], "battery_fire_huge": ["Weapons", 2.0, 1.02],
	"battery_fire_laser": ["Weapons", -1.0, 1.05], "flak_fire": ["Weapons", -3.0, 1.06], "flak_burst": ["Weapons", -2.0, 1.06],
	"launch": ["Weapons", -4.0, 1.05], "plasma": ["Weapons", -2.0, 1.05], "ion": ["Weapons", -3.0, 1.05], "zap": ["Weapons", -6.0, 1.08],
	"beam": ["Weapons", -2.0, 1.02], "beam_long": ["Weapons", 0.0, 1.0], "heal": ["SFX", -6.0, 1.0], "mine": ["SFX", -6.0, 1.0],
	"hammer_charge": ["Weapons", 0.0, 1.0], "hammer_fire": ["Weapons", 2.0, 1.0], "wave_charge": ["Weapons", -2.0, 1.0], "wave_fire": ["Weapons", 0.0, 1.0],
	"hit_hull": ["SFX", -4.0, 1.06], "hit_m": ["SFX", -3.0, 1.06], "hit_l": ["SFX", 0.0, 1.04], "pop": ["SFX", -5.0, 1.08],
	"boom": ["SFX", 0.0, 1.04], "death_s": ["SFX", -1.0, 1.05], "death_m": ["SFX", 0.0, 1.04], "death_l": ["SFX", 2.0, 1.0],
	"shield_break": ["SFX", -3.0, 1.04], "clunk": ["SFX", -6.0, 1.05], "launch_ship": ["SFX", -3.0, 1.04], "build": ["UI", -6.0, 1.0],
	"refit": ["SFX", -4.0, 1.0], "warp_in": ["SFX", 0.0, 1.0], "warp_boom": ["SFX", 1.0, 1.0], "cloak": ["SFX", -4.0, 1.0],
	"decloak": ["SFX", -4.0, 1.0], "dome": ["SFX", -4.0, 1.0], "horn_foe": ["Ambience", 2.0, 1.0], "horn_ally": ["Ambience", 0.0, 1.0],
	"tap": ["UI", -4.0, 1.0], "error": ["UI", -4.0, 1.0],
	"klaxon": ["UI", 0.0, 1.0], "raid_horn": ["Ambience", 2.0, 1.02], "warp_heavy": ["SFX", 3.0, 1.0], "comms": ["UI", -2.0, 1.04],
	"deploy": ["SFX", 0.0, 1.0], "mission_ok": ["UI", 0.0, 1.0], "mission_fail": ["UI", 0.0, 1.0], "alert": ["UI", -1.0, 1.0], "old_roar": ["Ambience", 3.0, 1.0],
}

var enabled := true
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer2D] = []
var _flat: Array[AudioStreamPlayer] = []
var _last: Dictionary = {}
var _next := 0
var _next_flat := 0
var _presence: AudioStreamPlayer
var _presence_target := 0.0
var _clock := 0.0
var _compressor_added := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add_master_compressor()
	for snd in MIX.keys():
		var r := AudioStreamRandomizer.new()
		r.random_pitch = false
		r.random_volume_offset_db = 1.5
		var k := 0
		while ResourceLoader.exists("res://assets/sfx/%s_%d.wav" % [snd, k]):
			r.add_stream(-1, load("res://assets/sfx/%s_%d.wav" % [snd, k]))
			k += 1
		if k > 0:
			_streams[snd] = r
	for i in POOL:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 2200.0
		p.attenuation = 0.6
		p.panning_strength = 0.6
		add_child(p)
		_pool.append(p)
	for i in 8:
		var f := AudioStreamPlayer.new()
		add_child(f)
		_flat.append(f)
	_presence = AudioStreamPlayer.new()
	_presence.bus = "Ambience"
	if ResourceLoader.exists("res://assets/sfx/presence_0.wav"):
		var s: AudioStreamWAV = load("res://assets/sfx/presence_0.wav")
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		_presence.stream = s
	_presence.volume_db = -80.0
	add_child(_presence)

func _process(dt: float) -> void:
	_clock += dt
	if _presence.stream == null:
		return
	var target_db := linear_to_db(maxf(_presence_target, 0.0001))
	_presence.volume_db = lerpf(_presence.volume_db, target_db, minf(1.0, dt * 1.5))
	if _presence_target > 0.01 and not _presence.playing:
		_presence.play()
	elif _presence_target <= 0.01 and _presence.playing and _presence.volume_db < -50.0:
		_presence.stop()

func _add_master_compressor() -> void:
	if _compressor_added:
		return
	var effect := AudioEffectCompressor.new()
	effect.threshold = -16.0
	effect.ratio = 6.0
	AudioServer.add_bus_effect(0, effect)
	_compressor_added = true

## Play a positional sound in the world. A per-sound cap prevents a single weapon volley
## from consuming the whole shared pool; the global pool still steals the oldest voice.
func play(snd: String, pos: Variant = null, vol_db := 0.0, gap := GAP) -> Node:
	if not enabled or not _streams.has(snd):
		return null
	if gap > 0.0 and _clock - float(_last.get(snd, -9.0)) < gap:
		return null
	var active := 0
	for player in _pool:
		if player.playing and player.stream == _streams[snd]:
			active += 1
	for player in _flat:
		if player.playing and player.stream == _streams[snd]:
			active += 1
	if active >= MAX_VOICES_PER_SOUND:
		return null
	_last[snd] = _clock
	var m: Array = MIX[snd]
	if pos == null:
		var f := _flat[_next_flat]
		_next_flat = (_next_flat + 1) % _flat.size()
		f.stream = _streams[snd]
		f.bus = m[0]
		f.volume_db = m[1] + vol_db
		f.pitch_scale = randf_range(0.92, 1.08)
		f.play()
		return f
	var p := _pool[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[snd]
	p.bus = m[0]
	p.volume_db = m[1] + vol_db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.global_position = pos
	p.play()
	return p

func ui(snd: String) -> void:
	play(snd, null, 0.0, 0.0)

## Capital ships on screen raise a low hum (0 = none, 1.5 = several capitals).
func presence(level: float) -> void:
	_presence_target = clampf(level, 0.0, 1.5) * 0.5

func stop_all() -> void:
	for p in _pool:
		p.stop()
	_presence_target = 0.0
