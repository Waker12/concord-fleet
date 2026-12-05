extends Node
## Headless regression for audio voice budgets, priority stealing and event coalescing.

var failures := 0

func _ready() -> void:
	await get_tree().process_frame
	Audio.enabled = true
	_test_desktop_category_caps()
	_test_priority_stealing()
	_test_mobile_category_caps()
	_test_mixed_global_caps()
	_test_mobile_low_priority_budget()
	_test_event_coalescing_and_impact_cooldowns()
	Audio.stop_all()
	if failures == 0:
		print("[AUDIO_VOICE] PASS: category caps, global cap, priority stealing, mobile budget, coalescing and impact cooldowns.")
		get_tree().quit(0)
	else:
		push_error("[AUDIO_VOICE] FAIL: %d assertion(s)." % failures)
		get_tree().quit(1)

func _reset_audio(mobile: bool) -> void:
	Audio.stop_all()
	Audio._last.clear()
	Audio._clock += 2.0
	Audio._mobile_runtime_cached = mobile
	Audio._mobile_low_audio_tokens = Audio.MOBILE_LOW_AUDIO_BURST
	Audio._mobile_audio_dropped = 0
	Audio._mobile_audio_played = 0
	Audio._event_coalesced = 0

func _burst(sounds: Array, count: int, category: String, flat: bool = false) -> void:
	for i in count:
		var snd: String = str(sounds[i % sounds.size()])
		var pos: Variant = null
		if not flat:
			pos = Vector2(1200.0 + float(i) * 96.0, 900.0)
		Audio.play(snd, pos, 0.0, 0.0)
	_check(Audio._count_category_voices(category) <= Audio._category_voice_limit(category),
		"%s burst exceeded its category cap (%d > %d)." % [category, Audio._count_category_voices(category), Audio._category_voice_limit(category)])
	_check(Audio._count_active_voices() <= (Audio.MAX_GLOBAL_VOICES_MOBILE if Audio._mobile_runtime_cached else Audio.MAX_GLOBAL_VOICES),
		"%s burst exceeded the shared global voice cap." % category)
	var per_sound_limit: int = Audio.MAX_VOICES_PER_SOUND_MOBILE if Audio._mobile_runtime_cached else Audio.MAX_VOICES_PER_SOUND
	for sound_name in sounds:
		_check(Audio._count_sound_voices(str(sound_name)) <= per_sound_limit,
			"%s exceeded its individual sound ceiling." % str(sound_name))

func _test_desktop_category_caps() -> void:
	_reset_audio(false)
	_burst(["pew", "laser", "pd", "drone", "battery_charge", "battery_fire", "battery_fire_heavy", "flak_fire", "ion", "beam_long", "hammer_fire"], 24, "Weapons")
	_check(Audio._count_category_voices("Weapons") == Audio._category_voice_limit("Weapons"), "Desktop Weapons category did not fill exactly to its configured cap.")
	_reset_audio(false)
	_burst(["hit_l", "hit_m", "hit_hull", "pop", "boom", "death_s", "death_m", "death_l", "shield_break", "clunk", "warp_boom", "warp_in", "heal"], 28, "SFX")
	_check(Audio._count_category_voices("SFX") == Audio._category_voice_limit("SFX"), "Desktop SFX category did not fill exactly to its configured cap.")
	_reset_audio(false)
	_burst(["tap", "error", "klaxon", "comms", "mission_ok", "mission_fail", "alert", "build"], 8, "UI", true)
	_check(Audio._count_category_voices("UI") == Audio._category_voice_limit("UI"), "Desktop UI category did not fill exactly to its configured cap.")
	_reset_audio(false)
	_burst(["horn_foe", "horn_ally", "raid_horn", "old_roar"], 4, "Ambience", true)
	_check(Audio._count_category_voices("Ambience") == Audio._category_voice_limit("Ambience"), "Desktop Ambience category did not fill exactly to its configured cap.")

func _test_priority_stealing() -> void:
	_reset_audio(false)
	var low_names: Array[String] = ["pew", "laser", "pd", "drone"]
	var index := 0
	for snd in low_names:
		for i in 3:
			Audio.play(snd, Vector2(2000.0 + float(index) * 96.0, 1500.0), 0.0, 0.0)
			index += 1
	_check(Audio._count_category_voices("Weapons") == Audio._category_voice_limit("Weapons"),
		"Priority-steal fixture did not fill the Weapons category.")
	var important := Audio.play("battery_fire_huge", Vector2(5000.0, 1500.0), 0.0, 0.0)
	_check(important != null, "A priority-3 heavy weapon cue could not displace routine priority-0 weapon chatter.")
	if important != null:
		var meta: Dictionary = Audio._voice_meta.get(important.get_instance_id(), {})
		_check(int(meta.get("priority", -1)) == 3, "The accepted heavy cue did not retain its priority metadata.")
	_check(Audio._count_category_voices("Weapons") == Audio._category_voice_limit("Weapons"),
		"Priority stealing broke the Weapons category ceiling.")

	_reset_audio(false)
	var high_names: Array[String] = ["battery_fire_huge", "hammer_fire", "beam_long"]
	index = 0
	for snd in high_names:
		for i in 4:
			Audio.play(snd, Vector2(6000.0 + float(index) * 96.0, 1600.0), 0.0, 0.0)
			index += 1
	_check(Audio._count_category_voices("Weapons") == Audio._category_voice_limit("Weapons"),
		"High-priority fixture did not fill the Weapons category.")
	var routine := Audio.play("pew", Vector2(10000.0, 1600.0), 0.0, 0.0)
	_check(routine == null, "Routine priority-0 weapon chatter stole a higher-priority category voice.")
	_check(Audio._count_category_voices("Weapons") == Audio._category_voice_limit("Weapons"),
		"Rejected routine chatter changed the category voice count.")

func _test_mobile_category_caps() -> void:
	_reset_audio(true)
	_burst(["battery_fire_heavy", "battery_fire_huge", "hammer_charge", "hammer_fire", "beam_long", "wave_fire"], 16, "Weapons")
	_check(Audio._count_category_voices("Weapons") == Audio._category_voice_limit("Weapons"), "Mobile Weapons category did not fill exactly to its configured cap.")
	_reset_audio(true)
	_burst(["hit_m", "hit_hull", "shield_break", "death_m", "death_l", "warp_boom", "boom"], 14, "SFX")
	_check(Audio._count_category_voices("SFX") == Audio._category_voice_limit("SFX"), "Mobile SFX category did not fill exactly to its configured cap.")
	_reset_audio(true)
	_burst(["error", "alert", "comms", "mission_ok", "mission_fail", "klaxon"], 6, "UI", true)
	_check(Audio._count_category_voices("UI") == Audio._category_voice_limit("UI"), "Mobile UI category did not fill exactly to its configured cap.")
	_reset_audio(true)
	_burst(["horn_foe", "horn_ally", "raid_horn", "old_roar"], 4, "Ambience", true)
	_check(Audio._count_category_voices("Ambience") == Audio._category_voice_limit("Ambience"), "Mobile Ambience category did not fill exactly to its configured cap.")


func _test_mixed_global_caps() -> void:
	_reset_audio(false)
	_burst(["pew", "laser", "pd", "drone", "battery_charge", "battery_fire", "battery_fire_heavy", "flak_fire", "ion", "beam_long", "hammer_fire"], 24, "Weapons")
	_burst(["hit_l", "hit_m", "hit_hull", "pop", "boom", "death_s", "death_m", "death_l", "shield_break", "clunk", "warp_boom", "warp_in", "heal"], 28, "SFX")
	_burst(["tap", "error", "klaxon", "comms", "mission_ok", "mission_fail", "alert", "build"], 8, "UI", true)
	_burst(["horn_foe", "horn_ally", "raid_horn", "old_roar"], 4, "Ambience", true)
	_check(Audio._count_active_voices() <= Audio.MAX_GLOBAL_VOICES, "Mixed desktop event burst exceeded the global voice ceiling.")

	_reset_audio(true)
	_burst(["battery_fire_heavy", "battery_fire_huge", "hammer_charge", "hammer_fire", "beam_long", "wave_fire"], 16, "Weapons")
	_burst(["hit_m", "hit_hull", "shield_break", "death_m", "death_l", "warp_boom", "boom"], 14, "SFX")
	_burst(["error", "alert", "comms", "mission_ok", "mission_fail", "klaxon"], 6, "UI", true)
	_burst(["horn_foe", "horn_ally", "raid_horn", "old_roar"], 4, "Ambience", true)
	_check(Audio._count_active_voices() <= Audio.MAX_GLOBAL_VOICES_MOBILE, "Mixed mobile event burst exceeded the global voice ceiling.")


func _test_mobile_low_priority_budget() -> void:
	_reset_audio(true)
	var sounds: Array[String] = ["pew", "laser", "pd", "drone"]
	for i in 8:
		Audio.play(sounds[i % sounds.size()], Vector2(15000.0 + float(i) * 96.0, 1800.0), 0.0, 0.0)
	_check(Audio._count_mobile_low_voices() <= Audio.MOBILE_LOW_ACTIVE_LIMIT, "Mobile routine voice active limit was exceeded.")
	_check(Audio._mobile_audio_played == int(Audio.MOBILE_LOW_AUDIO_BURST), "Mobile low-priority token burst did not cap accepted routine voices.")
	_check(Audio._mobile_low_audio_tokens >= 0.0, "Mobile low-priority audio token count became negative.")

func _test_event_coalescing_and_impact_cooldowns() -> void:
	_reset_audio(false)
	var first := Audio.play("pew", Vector2(100.0, 100.0), 0.0, 0.0)
	var duplicate := Audio.play("pew", Vector2(110.0, 110.0), 0.0, 0.0)
	var remote := Audio.play("pew", Vector2(800.0, 800.0), 0.0, 0.0)
	_check(first != null, "Initial routine weapon event did not play.")
	_check(duplicate == null, "Identical nearby event was not coalesced.")
	_check(remote != null, "Spatially separate event was incorrectly coalesced.")
	_check(Audio._event_coalesced >= 1, "Coalescing counter did not record the duplicate event.")

	_reset_audio(false)
	var impact := Audio.play("hit_l", Vector2(300.0, 300.0), 0.0, 0.0)
	Audio._clock += 0.05
	var cooled := Audio.play("hit_l", Vector2(310.0, 310.0), 0.0, 0.0)
	Audio._clock += 0.06
	var recovered := Audio.play("hit_l", Vector2(310.0, 310.0), 0.0, 0.0)
	_check(impact != null, "Initial hull-impact sound did not play.")
	_check(cooled == null, "Repeated hull impact bypassed its impact cooldown.")
	_check(recovered != null, "Hull impact remained muted after its cooldown elapsed.")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("[AUDIO_VOICE] " + message)
