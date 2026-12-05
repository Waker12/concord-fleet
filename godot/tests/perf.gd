extends Node
## Reproducible headless simulation benchmark.
## Measures Sim.update() CPU time only; it does not measure rendering, GPU or device frame rate.
const DT := 1.0 / 60.0
const WARMUP_STEPS := 180
const SAMPLE_STEPS := 900
const SIXTY_FPS_BUDGET_MS := 1000.0 / 60.0
const THIRTY_FPS_BUDGET_MS := 1000.0 / 30.0
const ROSTER := ["heimdall", "paladin", "falchion", "condor", "warden", "bombard", "vanguard", "wasp", "anvil", "breacher", "auger"]
const PROFILES := [
	{"name": "skirmish", "ships_per_side": 6},
	{"name": "fleet_clash", "ships_per_side": 16},
	{"name": "heavy_engagement", "ships_per_side": 24},
	{"name": "large_engagement", "ships_per_side": 32}
]

func _ready() -> void:
	var reports: Array[Dictionary] = []
	var failed := false
	var enforce_p95 := OS.get_environment("PERF_ENFORCE_P95_MS")
	var enforced_budget := float(enforce_p95) if enforce_p95.is_valid_float() else 0.0
	for profile in PROFILES:
		var report := _run_profile(profile)
		reports.append(report)
		print("PERF %s: ships %d -> %d, p50 %.3f ms, p95 %.3f ms, p99 %.3f ms, max %.3f ms, >16.67ms %d/%d, peak FX %d" % [
			report.name, report.start_units, report.end_units, report.p50_ms, report.p95_ms,
			report.p99_ms, report.max_ms, report.over_60fps, SAMPLE_STEPS, report.peak_fx
		])
		if enforced_budget > 0.0 and float(report.p95_ms) > enforced_budget:
			failed = true
			printerr("PERF BUDGET FAIL: %s p95 %.3f ms exceeds configured %.3f ms" % [report.name, report.p95_ms, enforced_budget])
	var ai_report := _run_ai_profile()
	reports.append(ai_report)
	print("PERF %s: ships %d -> %d, p50 %.3f ms, p95 %.3f ms, p99 %.3f ms, max %.3f ms, >16.67ms %d/%d, peak FX %d" % [
		ai_report.name, ai_report.start_units, ai_report.end_units, ai_report.p50_ms, ai_report.p95_ms,
		ai_report.p99_ms, ai_report.max_ms, ai_report.over_60fps, SAMPLE_STEPS, ai_report.peak_fx
	])
	if enforced_budget > 0.0 and float(ai_report.p95_ms) > enforced_budget:
		failed = true
		printerr("PERF BUDGET FAIL: %s p95 %.3f ms exceeds configured %.3f ms" % [ai_report.name, ai_report.p95_ms, enforced_budget])
	var result := {
		"benchmark": "concord_fleet_simulation",
		"version": 1,
		"engine": Engine.get_version_info().get("string", "unknown"),
		"os": OS.get_name(),
		"processor": OS.get_processor_name(),
		"processor_count": OS.get_processor_count(),
		"dt_ms": DT * 1000.0,
		"sixty_fps_budget_ms": SIXTY_FPS_BUDGET_MS,
		"thirty_fps_budget_ms": THIRTY_FPS_BUDGET_MS,
		"warmup_steps": WARMUP_STEPS,
		"sample_steps": SAMPLE_STEPS,
		"enforced_p95_ms": enforced_budget,
		"profiles": reports,
		"result": "FAIL" if failed else "PASS"
	}
	_write_report(result)
	print("PERFORMANCE BENCHMARK ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)

## Separate full-skirmish pass: campaign-only combat profiles intentionally skip strategic AI.
## Force one deterministic decision cycle during warmup, then sample normal per-tick AI overhead.
func _run_ai_profile() -> Dictionary:
	seed(20261204)
	var sim := Sim.new("normal", false, {"campaign": false, "disable_director": true, "profile_hotloops": true})
	for side_value in ["blue", "red"]:
		var side: String = str(side_value)
		for i in range(24):
			var ship: String = ROSTER[i % ROSTER.size()]
			var x := 58.0 + float(i % 7) * 70.0
			var row := int(i / 7)
			var y := (875.0 + float(row) * 42.0) if side == "blue" else (785.0 - float(row) * 42.0)
			sim.spawn(side, ship, Vector2(x, y), 0.0 if side == "blue" else PI)
	# Exercise scheduled research, retool, expansion and base-growth branches once.
	sim.base_ai.research_t = 0.01
	sim.base_ai.expand_t = 0.01
	sim.base_ai.build_t = 0.01
	sim.base_ai.retool_t = {"red": 0.01, "blue": 0.01}
	var samples: Array[float] = []
	samples.resize(SAMPLE_STEPS)
	var total := 0.0
	var peak_units := sim.units.size()
	var peak_fx := _fx_count(sim.fx)
	var over_60 := 0
	var over_30 := 0
	for i in range(WARMUP_STEPS + SAMPLE_STEPS):
		var start_usec := Time.get_ticks_usec()
		sim.update(DT)
		var elapsed_ms := float(Time.get_ticks_usec() - start_usec) / 1000.0
		if i >= WARMUP_STEPS:
			samples[i - WARMUP_STEPS] = elapsed_ms
			total += elapsed_ms
			if elapsed_ms > SIXTY_FPS_BUDGET_MS:
				over_60 += 1
			if elapsed_ms > THIRTY_FPS_BUDGET_MS:
				over_30 += 1
		peak_units = maxi(peak_units, sim.units.size())
		peak_fx = maxi(peak_fx, _fx_count(sim.fx))
	samples.sort()
	var report := {
		"name": "ai_full_skirmish", "ships_per_side": 24,
		"start_units": 48, "end_units": sim.units.size(),
		"peak_units": peak_units, "peak_fx": peak_fx,
		"avg_ms": total / SAMPLE_STEPS,
		"p50_ms": _percentile(samples, 0.50),
		"p95_ms": _percentile(samples, 0.95),
		"p99_ms": _percentile(samples, 0.99),
		"max_ms": samples.back(),
		"over_60fps": over_60, "over_30fps": over_30,
		"sample_count": SAMPLE_STEPS,
		"hotloop_profile": _profile_report(sim.hotloop_profile)
	}
	sim.dispose()   # release the battle (RefCounted cycles) so shutdown reports no leaked objects
	return report

func _run_profile(profile: Dictionary) -> Dictionary:
	var ships_per_side := int(profile.ships_per_side)
	seed(20261202 + ships_per_side)
	# Disable unrelated base-building AI/director while retaining ship movement, targeting, weapons and FX.
	var sim := Sim.new("normal", false, {"disable_director": true, "profile_hotloops": true, "blue": [], "red": []})
	for side_value in ["blue", "red"]:
		var side: String = str(side_value)
		for i in range(ships_per_side):
			var ship: String = ROSTER[i % ROSTER.size()]
			var x := 58.0 + float(i % 7) * 70.0
			var row := int(i / 7)
			var y := (875.0 + float(row) * 42.0) if side == "blue" else (785.0 - float(row) * 42.0)
			var angle := 0.0 if side == "blue" else PI
			sim.spawn(side, ship, Vector2(x, y), angle)
	var start_units := sim.units.size()
	for _i in range(WARMUP_STEPS):
		sim.update(DT)
	sim.hotloop_profile.clear() # exclude JIT/cache and cold-start effects from the profile window
	var samples: Array[float] = []
	samples.resize(SAMPLE_STEPS)
	var total := 0.0
	var peak_units := sim.units.size()
	var peak_fx := _fx_count(sim.fx)
	var over_60 := 0
	var over_30 := 0
	for i in range(SAMPLE_STEPS):
		var start_usec := Time.get_ticks_usec()
		sim.update(DT)
		var elapsed_ms := float(Time.get_ticks_usec() - start_usec) / 1000.0
		samples[i] = elapsed_ms
		total += elapsed_ms
		peak_units = maxi(peak_units, sim.units.size())
		peak_fx = maxi(peak_fx, _fx_count(sim.fx))
		if elapsed_ms > SIXTY_FPS_BUDGET_MS:
			over_60 += 1
		if elapsed_ms > THIRTY_FPS_BUDGET_MS:
			over_30 += 1
	samples.sort()
	var report := {
		"name": str(profile.name), "ships_per_side": ships_per_side,
		"start_units": start_units, "end_units": sim.units.size(),
		"peak_units": peak_units, "peak_fx": peak_fx,
		"avg_ms": total / SAMPLE_STEPS,
		"p50_ms": _percentile(samples, 0.50),
		"p95_ms": _percentile(samples, 0.95),
		"p99_ms": _percentile(samples, 0.99),
		"max_ms": samples.back(),
		"over_60fps": over_60, "over_30fps": over_30,
		"sample_count": SAMPLE_STEPS,
		"hotloop_profile": _profile_report(sim.hotloop_profile)
	}
	sim.dispose()   # release the battle (RefCounted cycles) so shutdown reports no leaked objects
	return report

func _profile_report(raw: Dictionary) -> Dictionary:
	var out := {}
	for key in raw.keys():
		var row: Dictionary = raw[key]
		var calls: int = int(row.get("calls", 0))
		var total_usec: int = int(row.get("total_usec", 0))
		out[str(key)] = {
			"calls": calls,
			"total_ms": float(total_usec) / 1000.0,
			"average_us": float(total_usec) / maxf(1.0, float(calls)),
			"max_us": int(row.get("max_usec", 0))
		}
	return out

func _percentile(sorted_samples: Array[float], percentile: float) -> float:
	var index := clampi(int(ceil(float(sorted_samples.size()) * percentile)) - 1, 0, sorted_samples.size() - 1)
	return sorted_samples[index]

func _fx_count(fx: FX) -> int:
	return (fx.q.size() + fx.bolts.size() + fx.beams.size() + fx.parts.size()
		+ fx.flashes.size() + fx.missiles.size() + fx.charges.size() + fx.chunks.size()
		+ fx.waves.size() + fx.specials.size() + fx.novas.size())

func _write_report(report: Dictionary) -> void:
	var path := OS.get_environment("PERF_REPORT_PATH")
	if path.is_empty():
		path = "user://concord-fleet-perf.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Could not write performance report to %s (error %s)" % [path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("PERFORMANCE REPORT: ", path)
