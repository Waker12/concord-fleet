extends Node
## Sound playback. Every sound has several pre-rendered takes (tools/gen_sfx.py) played through
## an AudioStreamRandomizer with slight pitch drift, so repeated fire never sounds identical.
## Pooled voices are bounded globally, by bus/category and by sound. Repeated local events
## are coalesced so a dense impact burst cannot turn into one continuous wall of noise.

const POOL := 28
const GAP := 0.09
const EVENT_CELL_SIZE := 48.0
const EVENT_COALESCE_WINDOW := 0.045
const EVENT_CACHE_LIFETIME := 2.0
## Category limits are [desktop, mobile]; global limits remain the final shared ceiling.
const CATEGORY_VOICE_LIMITS := {
	"Weapons": [10, 5],
	"SFX": [7, 4],
	"UI": [4, 3],
	"Ambience": [3, 2]
}
## Hull/shield impacts get a longer per-cell cooldown than ordinary repeated fire.
const IMPACT_COOLDOWNS := {
	"hit_l": 0.08, "hit_m": 0.10, "hit_hull": 0.12,
	"shield_break": 0.18, "pop": 0.055, "clunk": 0.075,
	"boom": 0.14, "death_s": 0.12, "death_m": 0.16,
	"death_l": 0.20, "warp_boom": 0.18
}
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
var _clock := 0.0
var _event_cache_elapsed := 0.0
var _event_coalesced := 0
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
	# Sound variants load on first use so boot does not decode the full SFX library.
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

func _process(dt: float) -> void:
	_clock += dt
	_mobile_low_audio_tokens = minf(MOBILE_LOW_AUDIO_BURST, _mobile_low_audio_tokens + dt * MOBILE_LOW_AUDIO_REFILL_PER_SECOND)
	_event_cache_elapsed += dt
	if _event_cache_elapsed >= 1.0:
		_event_cache_elapsed = 0.0
		_prune_event_cache()

func _add_master_compressor() -> void:
	if _compressor_added:
		return
	var effect := AudioEffectCompressor.new()
	effect.threshold = -16.0
	effect.ratio = 6.0
	AudioServer.add_bus_effect(0, effect)
	_compressor_added = true

## Play a sound in the world. Voice limits are enforced in this order: per-sound,
## category, then the shared global pool. Higher-priority sounds may steal lower-priority
## voices; equal priorities replace the oldest voice only when a relevant cap is full.
func _stream_for(snd: String) -> AudioStreamRandomizer:
	if _streams.has(snd):
		return _streams[snd]
	if not MIX.has(snd):
		return null
	var randomizer := AudioStreamRandomizer.new()
	randomizer.random_pitch = false
	randomizer.random_volume_offset_db = 1.5
	var k := 0
	while ResourceLoader.exists("res://assets/sfx/%s_%d.wav" % [snd, k]):
		var take := load("res://assets/sfx/%s_%d.wav" % [snd, k]) as AudioStream
		if take != null:
			randomizer.add_stream(-1, take)
		k += 1
	if k == 0:
		return null
	_streams[snd] = randomizer
	return randomizer

func play(snd: String, pos: Variant = null, vol_db := 0.0, gap := GAP) -> Node:
	if not enabled:
		return null
	var sound_stream := _stream_for(snd)
	if sound_stream == null:
		return null
	var mobile := _mobile_runtime_cached
	var priority := int(PRIORITY.get(snd, 1))
	var category := str(MIX[snd][0])
	var event_key := _event_key(snd, pos)
	var cooldown := maxf(float(gap), float(IMPACT_COOLDOWNS.get(snd, 0.0)))
	cooldown = maxf(cooldown, EVENT_COALESCE_WINDOW)
	if _clock - float(_last.get(event_key, -9.0)) < cooldown:
		_event_coalesced += 1
		return null
	if mobile and priority <= 1:
		# A shared token and active-voice budget prevent alternating weapon names
		# from bypassing mobile chatter limits. Tokens are spent only on accepted playback.
		if _mobile_low_audio_tokens < 1.0 or _count_mobile_low_voices() >= MOBILE_LOW_ACTIVE_LIMIT:
			_mobile_audio_dropped += 1
			return null
	var per_sound_limit := MAX_VOICES_PER_SOUND_MOBILE if mobile else MAX_VOICES_PER_SOUND
	if _count_sound_voices(snd) >= per_sound_limit:
		if mobile and priority <= 1:
			_mobile_audio_dropped += 1
		return null
	if not _reserve_category_voice(category, pos != null, priority):
		if mobile and priority <= 1:
			_mobile_audio_dropped += 1
		return null
	var player: Node = _acquire_voice(pos != null, priority)
	if player == null:
		if mobile and priority <= 1:
			_mobile_audio_dropped += 1
		return null
	_last[event_key] = _clock
	if mobile:
		_mobile_audio_played += 1
		if priority <= 1:
			_mobile_low_audio_tokens = maxf(0.0, _mobile_low_audio_tokens - 1.0)
	var m: Array = MIX[snd]
	if pos == null:
		var f := player as AudioStreamPlayer
		f.stream = sound_stream
		f.bus = m[0]
		f.volume_db = m[1] + vol_db
		f.pitch_scale = randf_range(0.92, 1.08)
		f.play()
		_track_voice(f, snd, priority, category)
		return f
	var p := player as AudioStreamPlayer2D
	p.stream = sound_stream
	p.bus = m[0]
	p.volume_db = m[1] + vol_db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.global_position = pos
	p.play()
	_track_voice(p, snd, priority, category)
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


func _event_key(snd: String, pos: Variant) -> String:
	if pos is Vector2:
		var point: Vector2 = pos
		return "%s:%d:%d" % [snd, floori(point.x / EVENT_CELL_SIZE), floori(point.y / EVENT_CELL_SIZE)]
	return "%s:flat" % snd

func _prune_event_cache() -> void:
	for key in _last.keys():
		if _clock - float(_last[key]) > EVENT_CACHE_LIFETIME:
			_last.erase(key)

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

func _count_category_voices(category: String) -> int:
	var count := 0
	for player in _all_players():
		if not player.playing:
			continue
		var meta: Dictionary = _voice_meta.get(player.get_instance_id(), {})
		if str(meta.get("category", player.bus)) == category:
			count += 1
	return count

func _count_active_voices() -> int:
	var count := 0
	for player in _all_players():
		if player.playing:
			count += 1
	return count

func _category_voice_limit(category: String) -> int:
	var limits: Array = CATEGORY_VOICE_LIMITS.get(category, [MAX_VOICES_PER_SOUND, MAX_VOICES_PER_SOUND_MOBILE])
	return int(limits[1] if _mobile_runtime_cached else limits[0])

## Make room within the bus/category before acquiring a global pooled player.
## If no free player of the requested type exists, the victim must be that type too.
func _reserve_category_voice(category: String, positional: bool, priority: int) -> bool:
	if _count_category_voices(category) < _category_voice_limit(category):
		return true
	var free_target := false
	var target_pool: Array = _pool if positional else _flat
	for player in target_pool:
		if not player.playing:
			free_target = true
			break
	var victim: Node = null
	var victim_priority := 999
	var victim_started := INF
	var target_victim_priority := 999
	var target_victim_started := INF
	var target_victim: Node = null
	for player in _all_players():
		if not player.playing:
			continue
		var is_target: bool = (positional and player is AudioStreamPlayer2D) or (not positional and player is AudioStreamPlayer)
		var meta: Dictionary = _voice_meta.get(player.get_instance_id(), {})
		var voice_priority := int(meta.get("priority", 1))
		var started := float(meta.get("started", 0.0))
		if is_target and (voice_priority < target_victim_priority or (voice_priority == target_victim_priority and started < target_victim_started)):
			target_victim = player
			target_victim_priority = voice_priority
			target_victim_started = started
		if not free_target and not is_target:
			continue
		if str(meta.get("category", player.bus)) != category:
			continue
		if priority < voice_priority:
			continue
		if voice_priority < victim_priority or (voice_priority == victim_priority and started < victim_started):
			victim = player
			victim_priority = voice_priority
			victim_started = started
	if victim == null:
		return false
	var victim_is_target: bool = (positional and victim is AudioStreamPlayer2D) or (not positional and victim is AudioStreamPlayer)
	# Preflight the target pool before evicting a category voice. Otherwise a flat
	# request can silence a positional UI cue and still fail because all flat voices
	# are more important; the category reservation and player acquisition must be atomic.
	if not free_target and not victim_is_target and (target_victim == null or priority < target_victim_priority):
		return false
	victim.stop()
	_voice_meta.erase(victim.get_instance_id())
	return true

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
		"coalesced": _event_coalesced, "active_low_priority": _count_mobile_low_voices(),
		"tokens": _mobile_low_audio_tokens}

func _track_voice(player: Node, snd: String, priority: int, category: String) -> void:
	_voice_meta[player.get_instance_id()] = {
		"priority": priority,
		"started": _clock,
		"snd": snd,
		"category": category
	}

func _acquire_voice(positional: bool, priority: int) -> Node:
	var mobile := _mobile_runtime_cached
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

## Capital-ship presence ambience is disabled; combat and event sounds remain active.
func presence(_level: float) -> void:
	pass

func stop_all() -> void:
	for p in _all_players():
		p.stop()
	_voice_meta.clear()
 