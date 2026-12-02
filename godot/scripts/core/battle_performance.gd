extends Node
## Runtime governor for presentation costs. Gameplay simulation is never throttled by this manager.
## Frame-time pressure lowers visual-only effect budgets; recovery is deliberately slower to avoid oscillation.

const SAMPLE_INTERVAL := 0.5
const EMA_ALPHA := 0.08
const MOBILE_PART_CAPS := [90, 180, 300]
const MOBILE_FLASH_CAPS := [50, 100, 160]
const MOBILE_CHUNK_CAPS := [20, 40, 70]
const DESKTOP_PART_CAPS := [300, 600, 900]
const DESKTOP_FLASH_CAPS := [120, 240, 360]
const DESKTOP_CHUNK_CAPS := [60, 120, 180]

var frame_time_ema := 1.0 / 60.0
var quality_tier := 2 # 0 = conservative, 1 = balanced, 2 = full
var _sample_clock := 0.0
var _pressure_clock := 0.0
var _recovery_clock := 0.0
var _last_frame_time := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_frame_time = 1.0 / 60.0

func _process(dt: float) -> void:
	var sample := clampf(dt, 0.001, 0.25)
	frame_time_ema = lerpf(frame_time_ema, sample, EMA_ALPHA)
	_sample_clock += dt
	if _sample_clock < SAMPLE_INTERVAL:
		return
	_sample_clock = 0.0
	_update_quality()

func _update_quality() -> void:
	var mobile := Settings.is_mobile_runtime()
	var tier1_down := 0.033 if mobile else 0.026
	var tier0_down := 0.045 if mobile else 0.036
	var tier1_up := 0.024 if mobile else 0.020
	var tier2_up := 0.018 if mobile else 0.016
	if frame_time_ema >= tier0_down:
		_pressure_clock += SAMPLE_INTERVAL
		_recovery_clock = 0.0
		if _pressure_clock >= 0.5:
			quality_tier = 0
	elif frame_time_ema >= tier1_down:
		_pressure_clock += SAMPLE_INTERVAL
		_recovery_clock = 0.0
		if _pressure_clock >= 1.0:
			quality_tier = mini(quality_tier, 1)
	else:
		_pressure_clock = 0.0
		if frame_time_ema <= tier2_up:
			_recovery_clock += SAMPLE_INTERVAL
		elif frame_time_ema <= tier1_up:
			_recovery_clock += SAMPLE_INTERVAL
		else:
			_recovery_clock = 0.0
		if _recovery_clock >= 3.0:
			quality_tier = mini(2, quality_tier + 1)
			_recovery_clock = 0.0

func part_cap() -> int:
	return _cap(MOBILE_PART_CAPS, DESKTOP_PART_CAPS)

func flash_cap() -> int:
	return _cap(MOBILE_FLASH_CAPS, DESKTOP_FLASH_CAPS)

func chunk_cap() -> int:
	return _cap(MOBILE_CHUNK_CAPS, DESKTOP_CHUNK_CAPS)

func _cap(mobile_caps: Array, desktop_caps: Array) -> int:
	var caps: Array = mobile_caps if Settings.is_mobile_runtime() else desktop_caps
	return int(caps[clampi(quality_tier, 0, 2)])

func diagnostics() -> Dictionary:
	return {
		"frame_time_ms": frame_time_ema * 1000.0,
		"quality_tier": quality_tier,
		"mobile_runtime": Settings.is_mobile_runtime(),
		"part_cap": part_cap(),
		"flash_cap": flash_cap(),
		"chunk_cap": chunk_cap()
	}
