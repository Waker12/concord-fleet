extends Node
## Central governor for presentation cost during live battles.
## Simulation and combat outcomes are never dropped; only cosmetic presentation is budgeted.

enum Tier { FULL, REDUCED, LOW, CRITICAL }

const FRAME_HIGH_MS := 28.0
const FRAME_CRITICAL_MS := 48.0
const RECOVER_MS := 23.0
const DEGRADE_HOLD := 1.25
const RECOVER_HOLD := 6.0

var tier: int = Tier.FULL
var frame_ms: float = 16.67
var _high_time := 0.0
var _critical_time := 0.0
var _recover_time := 0.0
var _budget: Dictionary = {}
var _last_report := {}

func _process(dt: float) -> void:
	if dt <= 0.0:
		return
	var sample := dt * 1000.0
	frame_ms = lerpf(frame_ms, sample, 1.0 - exp(-dt * 2.5))
	if frame_ms >= FRAME_CRITICAL_MS:
		_critical_time += dt
	else:
		_critical_time = maxf(0.0, _critical_time - dt * 1.5)
	if frame_ms >= FRAME_HIGH_MS:
		_high_time += dt
	else:
		_high_time = maxf(0.0, _high_time - dt * 1.5)
	if frame_ms <= RECOVER_MS:
		_recover_time += dt
	else:
		_recover_time = 0.0
	_update_tier()

func _update_tier() -> void:
	var next := tier
	if _critical_time >= 0.7:
		next = Tier.CRITICAL
	elif _high_time >= DEGRADE_HOLD:
		next = Tier.LOW if frame_ms >= 40.0 else Tier.REDUCED
	elif _recover_time >= RECOVER_HOLD:
		next = Tier.FULL
	if next != tier:
		tier = next
		print("[BATTLE_PERF] tier=%s frame_ms=%.1f" % [tier_name(), frame_ms])

func begin_step(_dt: float) -> void:
	var mobile := Settings.is_mobile_runtime()
	var scale: float = [1.0, 0.68, 0.38, 0.18][tier]
	var mobile_scale := 0.72 if mobile else 1.0
	_budget = {
		"particles": int(150.0 * scale * mobile_scale),
		"flashes": int(72.0 * scale * mobile_scale),
		"debris": int(24.0 * scale * mobile_scale),
		"rings": int(28.0 * scale * mobile_scale)
	}

func consume_fx(kind: String, requested: int = 1) -> int:
	if requested <= 0:
		return 0
	if _budget.is_empty():
		begin_step(0.0)
	var remaining := int(_budget.get(kind, 0))
	var granted := mini(requested, remaining)
	_budget[kind] = remaining - granted
	return granted

func effect_cap(kind: String) -> int:
	var mobile := Settings.is_mobile_runtime()
	var scale: float = [1.0, 0.68, 0.38, 0.18][tier]
	var base: int = int({
		"parts": 360 if mobile else 900,
		"flashes": 180 if mobile else 420,
		"chunks": 72 if mobile else 180,
		"waves": 18 if mobile else 36,
		"specials": 8 if mobile else 16,
		"novas": 4 if mobile else 8
	}.get(kind, 0))
	return maxi(4, int(float(base) * scale))

func tier_name() -> String:
	return ["FULL", "REDUCED", "LOW", "CRITICAL"][clampi(tier, 0, 3)]

func snapshot() -> Dictionary:
	return {
		"tier": tier_name(),
		"frame_ms": snappedf(frame_ms, 0.1),
		"fx_caps": {
			"parts": effect_cap("parts"),
			"flashes": effect_cap("flashes"),
			"chunks": effect_cap("chunks")
		}
	}
