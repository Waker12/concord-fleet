extends Node
## Central presentation-performance governor. Simulation outcomes are never degraded:
## only cosmetic effects and audio concurrency respond to device headroom.

signal quality_changed(level: int, reason: String)

const LEVEL_LOW := 0
const LEVEL_BALANCED := 1
const LEVEL_HIGH := 2
const MOBILE_FX_CAPS := {
	0: {"parts": 180, "flashes": 90, "chunks": 32},
	1: {"parts": 280, "flashes": 120, "chunks": 50},
	2: {"parts": 420, "flashes": 180, "chunks": 90}
}
const DESKTOP_FX_CAPS := {
	0: {"parts": 450, "flashes": 240, "chunks": 90},
	1: {"parts": 700, "flashes": 300, "chunks": 130},
	2: {"parts": 900, "flashes": 360, "chunks": 180}
}
const MOBILE_AUDIO_VOICES := 10
const DESKTOP_AUDIO_VOICES := 20

var is_mobile_runtime := false
var quality_level := LEVEL_HIGH
var frame_time_avg_ms := 0.0
var frame_time_p95_ms := 0.0
var sim_update_avg_ms := 0.0
var sim_update_peak_ms := 0.0
var fx_counts := {"parts": 0, "flashes": 0, "chunks": 0, "bolts": 0, "missiles": 0, "beams": 0}
var _frame_window: Array[float] = []
var _window_elapsed := 0.0
var _slow_windows := 0
var _fast_windows := 0
var _stable_elapsed := 0.0
var _last_reason := "startup"

func _ready() -> void:
	is_mobile_runtime = _detect_mobile_runtime()
	quality_level = LEVEL_BALANCED if is_mobile_runtime else LEVEL_HIGH
	set_process(true)

func _detect_mobile_runtime() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		var result = JavaScriptBridge.eval("(/Android|iPhone|iPad|iPod/i).test(navigator.userAgent)", true)
		return bool(result)
	return false

func _process(dt: float) -> void:
	if dt <= 0.0:
		return
	_frame_window.append(dt * 1000.0)
	_window_elapsed += dt
	_stable_elapsed += dt
	if _window_elapsed < 2.0:
		return
	_window_elapsed = 0.0
	if _frame_window.is_empty():
		return
	var sorted := _frame_window.duplicate()
	sorted.sort()
	var total := 0.0
	for value in sorted:
		total += value
	frame_time_avg_ms = total / sorted.size()
	var p95_index := clampi(int(ceil(sorted.size() * 0.95)) - 1, 0, sorted.size() - 1)
	frame_time_p95_ms = sorted[p95_index]
	_frame_window.clear()
	if frame_time_avg_ms > 38.0 or frame_time_p95_ms > 65.0:
		_slow_windows += 1
		_fast_windows = 0
		_stable_elapsed = 0.0
		if _slow_windows >= 2 and quality_level > LEVEL_LOW:
			_set_quality(quality_level - 1, "sustained frame time above mobile/desktop budget")
			_slow_windows = 0
	elif frame_time_avg_ms < 25.0 and frame_time_p95_ms < 40.0:
		_fast_windows += 1
		_slow_windows = 0
		if _fast_windows >= 5 and _stable_elapsed >= 10.0 and quality_level < LEVEL_HIGH:
			_set_quality(quality_level + 1, "sustained frame-time headroom")
			_fast_windows = 0
	else:
		_slow_windows = 0
		_fast_windows = 0

func _set_quality(level: int, reason: String) -> void:
	var next := clampi(level, LEVEL_LOW, LEVEL_HIGH)
	if next == quality_level:
		return
	quality_level = next
	_last_reason = reason
	quality_changed.emit(quality_level, reason)

func fx_caps() -> Dictionary:
	return MOBILE_FX_CAPS[quality_level] if is_mobile_runtime else DESKTOP_FX_CAPS[quality_level]

func trim_visual_effects(fx: RefCounted) -> void:
	var caps := fx_caps()
	var parts: Array = fx.get("parts")
	var flashes: Array = fx.get("flashes")
	var chunks: Array = fx.get("chunks")
	if parts.size() > int(caps.parts):
		fx.set("parts", parts.slice(parts.size() - int(caps.parts)))
	if flashes.size() > int(caps.flashes):
		fx.set("flashes", flashes.slice(flashes.size() - int(caps.flashes)))
	if chunks.size() > int(caps.chunks):
		fx.set("chunks", chunks.slice(chunks.size() - int(caps.chunks)))
	report_fx(fx)

func report_fx(fx: RefCounted) -> void:
	fx_counts = {
		"parts": fx.get("parts").size(), "flashes": fx.get("flashes").size(), "chunks": fx.get("chunks").size(),
		"bolts": fx.get("bolts").size(), "missiles": fx.get("missiles").size(), "beams": fx.get("beams").size()
	}

func record_simulation_usec(elapsed_usec: int) -> void:
	var elapsed_ms := float(elapsed_usec) / 1000.0
	sim_update_avg_ms = lerpf(sim_update_avg_ms, elapsed_ms, 0.12)
	sim_update_peak_ms = maxf(sim_update_peak_ms * 0.96, elapsed_ms)

func audio_voice_limit() -> int:
	return MOBILE_AUDIO_VOICES if is_mobile_runtime else DESKTOP_AUDIO_VOICES

func diagnostics() -> Dictionary:
	return {
		"mobile_runtime": is_mobile_runtime,
		"quality_level": quality_level,
		"quality_name": ["LOW", "BALANCED", "HIGH"][quality_level],
		"frame_avg_ms": snappedf(frame_time_avg_ms, 0.1),
		"frame_p95_ms": snappedf(frame_time_p95_ms, 0.1),
		"sim_update_avg_ms": snappedf(sim_update_avg_ms, 0.1),
		"sim_update_peak_ms": snappedf(sim_update_peak_ms, 0.1),
		"fx_counts": fx_counts.duplicate(true),
		"audio_voice_limit": audio_voice_limit(),
		"last_quality_reason": _last_reason
	}
