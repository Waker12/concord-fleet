extends Node
## Sound playback. Every sound has several pre-rendered takes (tools/gen_sfx.py) played through
## an AudioStreamRandomizer with slight pitch drift, so repeated fire never sounds identical.
## Positional voices come from a fixed pool (oldest voice is stolen); a per-sound gap stops
## a 40-gun volley from stacking into noise.

const POOL := 28
const GAP := 0.09
const MAX_VOICES_PER_SOUND := 4
const MAX_VOICES_PER_SOUND_MOBILE := 2
const MAX_GLOBAL_VOICES := 20
const MAX_GLOBAL_VOICES_MOBILE := 10
## Shared mobile budget prevents different weapon names bypassing per-sound throttles.
const MOBILE_LOW_AUDIO_BURST := 3.0
const MOBILE_LOW_AUDIO_REFILL_PER_SECOND := 14.0
const MOBILE_LOW_ACTIVE_LIMIT := 5
## Important events can displace routine fire; low-priority weapon chatter is dropped first.
const PRIORITY := {
	"pew": 0, "laser": 0, "pd": 0, "drone": 0, "zap": 0,
	"battery_charge": 1, "battery_charge_laser": 1, "battery_fire": 1, "battery_fire_laser": 1,
	"flak_fire": 1, "flak_burst": 1, "launch": 1, "plasma": 1, "ion": 1, "beam": 1,
	"hit_l": 1, "pop": 1, "clunk": 1,
	"hit_m": 2, "hit_hull": 2, "shield_break": 2, "heal": 2, "mine": 2,
	"battery_fire_heavy": 2, "wave_charge": 2, "wave_fire": 2, "hammer_charge": 2,
	"battery_fire_huge": 3, "hammer_fire": 3, "beam_long": 3, "boom": 3,
	"death_s": 2, "death_m": 3, "death_l": 4, "warp_in": 3, "warp_boom": 4,
	"horn_foe": 3, "horn_ally": 3, "raid_horn": 3, "warp_heavy": 4, "old_roar": 4,
	"build": 2, "refit": 2, "launch_ship": 2, "deploy": 2, "klaxon": 4,
	"comms": 3, "mission_ok": 4, "mission_fail": 4, "alert": 3, "tap": 2, "error": 3,
	"cloak": 2, "decloak": 2, "dome": 2
}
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
var _voice_meta: Dictionary = {}
var _mobile_low_audio_tokens := MOBILE_LOW_AUDIO_BURST
var _mobile_audio_dropped := 0
var _mobile_audio_played := 0
var _mobile_runtime_cached := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mobile_runtime_cached = _is_mobile_runtime()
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
	_mobile_low_audio_tokens = minf(MOBILE_LOW_AUDIO_BURST, _mobile_low_audio_tokens + dt * MOBILE_LOW_AUDIO_REFILL_PER_SECOND)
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
	var mobile := _mobile_runtime_cached
	var priority := int(PRIORITY.get(snd, 1))
	if mobile and priority <= 1:
		# One shared budget across all routine SFX; alternating weapon names cannot evade it.
		if _mobile_low_audio_tokens < 1.0 or _count_mobile_low_voices() >= MOBILE_LOW_ACTIVE_LIMIT:
			_mobile_audio_dropped += 1
			return null
		_mobile_low_audio_tokens -= 1.0
	var per_sound_limit := MAX_VOICES_PER_SOUND_MOBILE if mobile else MAX_VOICES_PER_SOUND
	var active := _count_sound_voices(snd)
	if active >= per_sound_limit:
		if mobile and priority <= 1:
			_mobile_audio_dropped += 1
		return null
	var player: Node = _acquire_voice(pos != null, priority)
	if player == null:
		if mobile and priority <= 1:
			_mobile_audio_dropped += 1
		return null
	_last[snd] = _clock
	if mobile:
		_mobile_audio_played += 1
	var m: Array = MIX[snd]
	if pos == null:
		var f := player as AudioStreamPlayer
		f.stream = _streams[snd]
		f.bus = m[0]
		f.volume_db = m[1] + vol_db
		f.pitch_scale = randf_range(0.92, 1.08)
		f.play()
		_track_voice(f, snd, priority)
		return f
	var p := player as AudioStreamPlayer2D
	p.stream = _streams[snd]
	p.bus = m[0]
	p.volume_db = m[1] + vol_db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.global_position = pos
	p.play()
	_track_voice(p, snd, priority)
	return p

func _is_mobile_runtime() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		var ua: Variant = JavaScriptBridge.eval("navigator.userAgent || ''", true)
		var agent := str(ua).to_lower()
		return agent.contains("android") or agent.contains("iphone") or agent.contains("ipad") or agent.contains("ipod")
	return false

func _all_players() -> Array:
	var players: Array = []
	players.append_array(_pool)
	players.append_array(_flat)
	return players


func _count_sound_voices(snd: String) -> int:
	var stream: AudioStream = _streams[snd]
	var count := 0
	for player in _pool:
		if player.playing and player.stream == stream:
			count += 1
	for player in _flat:
		if player.playing and player.stream == stream:
			count += 1
	return count

## Count routine voices only; important cues remain outside the mobile chatter budget.
func _count_mobile_low_voices() -> int:
	var count := 0
	for player in _pool:
		if player.playing:
			var meta: Dictionary = _voice_meta.get(player.get_instance_id(), {})
			if int(meta.get("priority", 1)) <= 1:
				count += 1
	for player in _flat:
		if player.playing:
			var meta: Dictionary = _voice_meta.get(player.get_instance_id(), {})
			if int(meta.get("priority", 1)) <= 1:
				count += 1
	return count

## Counters are exposed for the real-device audio stress report.
func mobile_audio_stats() -> Dictionary:
	return {"played": _mobile_audio_played, "dropped": _mobile_audio_dropped,
		"active_low_priority": _count_mobile_low_voices(), "tokens": _mobile_low_audio_tokens}

func _track_voice(player: Node, snd: String, priority: int) -> void:
	_voice_meta[player.get_instance_id()] = {
		"priority": priority,
		"started": _clock,
		"snd": snd
	}

func _acquire_voice(positional: bool, priority: int) -> Node:
	var mobile := _is_mobile_runtime()
	var limit := MAX_GLOBAL_VOICES_MOBILE if mobile else MAX_GLOBAL_VOICES
	var all := _all_players()
	var active: Array = []
	var candidate: Node = null
	var weakest: Node = null
	var weakest_priority := 999
	var weakest_started := INF
	var weakest_target: Node = null
	var weakest_target_priority := 999
	var weakest_target_started := INF

	for player in all:
		var is_target: bool = (positional and player is AudioStreamPlayer2D) or (not positional and player is AudioStreamPlayer)
		if not player.playing:
			if is_target and candidate == null:
				candidate = player
			continue
		active.append(player)
		var id: int = int(player.get_instance_id())
		if not _voice_meta.has(id):
			_voice_meta[id] = {"priority": 1, "started": 0.0, "snd": ""}
		var meta: Dictionary = _voice_meta[id]
		var voice_priority := int(meta.get("priority", 1))
		var started := float(meta.get("started", 0.0))
		if voice_priority < weakest_priority or (voice_priority == weakest_priority and started < weakest_started):
			weakest = player
			weakest_priority = voice_priority
			weakest_started = started
		if is_target and (voice_priority < weakest_target_priority or (voice_priority == weakest_target_priority and started < weakest_target_started)):
			weakest_target = player
			weakest_target_priority = voice_priority
			weakest_target_started = started

	if active.size() >= limit:
		# Preflight every required eviction before stopping any voice. When the target
		# player pool is exhausted, a global-cap victim and a type-compatible victim
		# may be different players; never cut one unless all required victims qualify.
		if weakest == null or priority < weakest_priority:
			return null
		if candidate == null:
			if weakest_target == null or priority < weakest_target_priority:
				return null
			if weakest != weakest_target:
				weakest.stop()
				_voice_meta.erase(weakest.get_instance_id())
			candidate = weakest_target
			candidate.stop()
			_voice_meta.erase(candidate.get_instance_id())
			return candidate
		weakest.stop()
		_voice_meta.erase(weakest.get_instance_id())
	elif candidate == null:
		if weakest_target == null or priority < weakest_target_priority:
			return null
		candidate = weakest_target
		candidate.stop()
		_voice_meta.erase(candidate.get_instance_id())

	return candidate

func ui(snd: String) -> void:
	play(snd, null, 0.0, 0.0)

## Capital ships on screen raise a low hum (0 = none, 1.5 = several capitals).
func presence(level: float) -> void:
	_presence_target = clampf(level, 0.0, 1.5) * 0.5

func stop_all() -> void:
	for p in _all_players():
		p.stop()
	_voice_meta.clear()
	_presence_target = 0.0
