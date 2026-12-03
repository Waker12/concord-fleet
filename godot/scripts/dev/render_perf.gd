extends Node
## Visible renderer benchmark. Run in a foreground browser on the target device.
## Godot frame intervals and browser requestAnimationFrame cadence are measured separately.
const WARMUP_SECONDS := 2.0
const SAMPLE_SECONDS := 8.0
const PROFILES := [
	{"name": "light", "ships_per_side": 6},
	{"name": "medium", "ships_per_side": 16},
	{"name": "heavy", "ships_per_side": 24}
]
const ROSTER := ["heimdall", "paladin", "falchion", "condor", "warden", "bombard", "vanguard", "wasp", "anvil", "breacher", "auger"]
const RAF_BOOTSTRAP := """(function() {
  if (window.__cfRafProbe) return true;
  const samples = [];
  let previous = 0;
  let total = 0;
  let active = true;
  function tick(now) {
    if (!active) return;
    if (previous > 0) {
      samples.push(now - previous);
      if (samples.length > 900) samples.shift();
      total++;
    }
    previous = now;
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
  function percentile(sorted, p) {
    if (!sorted.length) return 0;
    return sorted[Math.min(sorted.length - 1, Math.max(0, Math.ceil(sorted.length * p) - 1))];
  }
  window.__cfRafProbe = {
    reset: function() { samples.length = 0; total = 0; previous = 0; },
    read: function() {
      const sorted = samples.slice().sort((a,b) => a-b);
      const avg = sorted.length ? sorted.reduce((a,b) => a+b, 0) / sorted.length : 0;
      return {
        samples: sorted.length, total: total, avg_ms: avg,
        p50_ms: percentile(sorted, .50), p95_ms: percentile(sorted, .95),
        p99_ms: percentile(sorted, .99), max_ms: sorted.length ? sorted[sorted.length-1] : 0,
        visibility: document.visibilityState, focused: document.hasFocus(),
        dpr: window.devicePixelRatio || 1,
        viewport_width: window.innerWidth, viewport_height: window.innerHeight,
        screen_width: screen.width, screen_height: screen.height,
        screen_refresh_hz: screen.frameRate || null,
        user_agent: navigator.userAgent
      };
    },
    stop: function() { active = false; }
  };
  return true;
})();"""

var world: World
var sim: Sim
var overlay: Label
var download_button: Button
var report_json := ""
var profile_index := 0
var elapsed := 0.0
var effect_timer := 0.0
var effect_cursor := 0
var ships_at_start := 0
var benchmark_failed := false
var frame_samples: Array[float] = []
var draw_samples: Array[float] = []
var object_samples: Array[float] = []
var texture_memory_samples: Array[float] = []
var video_memory_samples: Array[float] = []
var render_cpu_samples: Array[float] = []
var render_gpu_samples: Array[float] = []
var sim_update_cpu_samples: Array[float] = []
var last_raf: Dictionary = {}
var raf_sampling_started := false
var fx_count_samples: Array[float] = []
var spark_segment_samples: Array[float] = []
var spark_batch_samples: Array[float] = []
var reports: Array[Dictionary] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay = Label.new()
	overlay.position = Vector2(18, 16)
	overlay.add_theme_color_override("font_color", Color("#d9e8f5"))
	overlay.add_theme_font_size_override("font_size", 15)
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	layer.add_child(overlay)
	download_button = Button.new()
	download_button.text = "DOWNLOAD JSON REPORT"
	download_button.position = Vector2(18, 250)
	download_button.visible = false
	download_button.pressed.connect(_download_report)
	layer.add_child(download_button)
	world = World.new()
	add_child(world)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if OS.has_feature("web"):
		JavaScriptBridge.eval(RAF_BOOTSTRAP, true)
		JavaScriptBridge.eval("window.__cfRenderBenchmarkComplete = false", true)
	overlay.text = "CONCORD FLEET · DIAGNOSTIC BENCHMARK\nPreparing benchmark ship artwork…"
	Art.bake_progress.connect(_on_bake_progress)
	await Art.bake_all(ROSTER)
	Art.bake_progress.disconnect(_on_bake_progress)
	var missing_art: Array[String] = []
	for ship_id_value in ROSTER:
		var ship_id: String = str(ship_id_value)
		for team in ["blue", "red"]:
			if not Art.has("ship:%s:%s" % [ship_id, team]):
				missing_art.append("ship:%s:%s" % [ship_id, team])
	for team in ["blue", "red"]:
		if not Art.has("st:citadel:%s" % team):
			missing_art.append("st:citadel:%s" % team)
	if not missing_art.is_empty():
		push_error("Diagnostic benchmark atlas is missing required art: " + ", ".join(missing_art))
		get_tree().quit(1)
		return
	_start_profile(0)

func _on_bake_progress(stage: String, completed: int, total: int) -> void:
	var percent: int = roundi(float(completed) / maxf(1.0, float(total)) * 100.0)
	overlay.text = "CONCORD FLEET · DIAGNOSTIC BENCHMARK\n%s · %d%% (%d/%d)" % [stage, percent, completed, total]

func _reset_browser_probe() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__cfRafProbe && window.__cfRafProbe.reset()", true)

func _read_browser_probe() -> Dictionary:
	if not OS.has_feature("web"):
		return {"available": false, "reason": "Not running in a browser"}
	var raw: Variant = JavaScriptBridge.eval("JSON.stringify(window.__cfRafProbe ? window.__cfRafProbe.read() : {})", true)
	var parsed: Variant = JSON.parse_string(str(raw))
	if parsed is Dictionary:
		return parsed
	return {"available": false, "reason": "Browser timing probe unavailable"}

func _start_profile(index: int) -> void:
	profile_index = index
	elapsed = 0.0
	effect_timer = 0.0
	effect_cursor = 0
	frame_samples.clear()
	draw_samples.clear()
	object_samples.clear()
	texture_memory_samples.clear()
	video_memory_samples.clear()
	render_cpu_samples.clear()
	render_gpu_samples.clear()
	sim_update_cpu_samples.clear()
	last_raf = {}
	raf_sampling_started = false
	_reset_browser_probe()
	fx_count_samples.clear()
	spark_segment_samples.clear()
	spark_batch_samples.clear()
	var profile: Dictionary = PROFILES[index]
	sim = Sim.new("normal", false, {"disable_director": true, "blue": [], "red": []})
	sim.fx.shake_enabled = false
	for side_value in ["blue", "red"]:
		var side := str(side_value)
		for i in range(int(profile.ships_per_side)):
			var ship: String = ROSTER[i % ROSTER.size()]
			var x := 58.0 + float(i % 7) * 70.0
			var row := int(i / 7)
			var y := (875.0 + float(row) * 42.0) if side == "blue" else (785.0 - float(row) * 42.0)
			sim.spawn(side, ship, Vector2(x, y), 0.0 if side == "blue" else PI)
	ships_at_start = sim.units.size()
	world.set_backdrop("Jupiter")
	world.start(sim)
	world.follow_on = false
	world.cam_goal = Vector2.INF
	world.cam.position = Vector2(DB.CX, 830.0)
	overlay.text = "CONCORD FLEET · DIAGNOSTIC BENCHMARK\nProfile %d/3: %s · %d ships\nWarming up…" % [
		index + 1, str(profile.name).to_upper(), sim.units.size()
	]

func _physics_process(dt: float) -> void:
	if sim == null:
		return
	var started := Time.get_ticks_usec()
	sim.update(dt)
	sim_update_cpu_samples.append(float(Time.get_ticks_usec() - started) / 1000.0)
	effect_timer -= dt
	if effect_timer <= 0.0 and not sim.units.is_empty():
		effect_timer = 0.14
		for _i in 3:
			var unit = sim.units[effect_cursor % sim.units.size()]
			effect_cursor += 1
			if unit.alive:
				sim.fx.impact(unit.pos + Vector2(0.0, -8.0), "m", unit.pos + Vector2(-28.0, 16.0))

func _process(delta: float) -> void:
	if sim == null:
		return
	elapsed += delta
	var measuring := elapsed >= WARMUP_SECONDS
	if measuring and not raf_sampling_started:
		# Align browser RAF and simulation CPU samples with the post-warmup window.
		sim_update_cpu_samples.clear()
		_reset_browser_probe()
		raf_sampling_started = true
	if measuring:
		frame_samples.append(delta * 1000.0)
		draw_samples.append(float(_canvas_render_info(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)))
		object_samples.append(float(_canvas_render_info(RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)))
		texture_memory_samples.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0)
		video_memory_samples.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0)
		render_cpu_samples.append(RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()))
		render_gpu_samples.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
		fx_count_samples.append(float(_fx_count()))
		spark_segment_samples.append(float(sim.fx.spark_segments_last_draw))
		spark_batch_samples.append(float(sim.fx.spark_batches_last_draw))
		last_raf = _read_browser_probe()
	var profile: Dictionary = PROFILES[profile_index]
	var remaining := maxf(0.0, WARMUP_SECONDS + SAMPLE_SECONDS - elapsed)
	var raf_line := "Browser RAF: n/a"
	if not last_raf.is_empty() and bool(last_raf.get("available", true)):
		raf_line = "Browser RAF p50/p95: %.1f / %.1f ms" % [float(last_raf.get("p50_ms", 0.0)), float(last_raf.get("p95_ms", 0.0))]
	overlay.text = "CONCORD FLEET · DIAGNOSTIC BENCHMARK\n%s · %d ships · %d FX objects\nGodot: %d FPS · %.1f ms/frame\n%s\nDraw calls: %d · Objects: %d\nSim update CPU: %.2f ms avg\nTexture: %.1f MB · Video: %.1f MB\n%s" % [
		str(profile.name).to_upper(), sim.units.size(), _fx_count(),
		Engine.get_frames_per_second(), delta * 1000.0, raf_line,
		int(_canvas_render_info(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)),
		int(_canvas_render_info(RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)),
		_average(sim_update_cpu_samples),
		float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0,
		float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0,
		"Sampling… %.1f s remaining" % remaining if measuring else "Warming up…"
	]
	if elapsed >= WARMUP_SECONDS + SAMPLE_SECONDS:
		reports.append(_finish_profile(profile))
		if profile_index + 1 < PROFILES.size():
			_start_profile(profile_index + 1)
		else:
			_write_report()
			overlay.text = "DIAGNOSTIC BENCHMARK COMPLETE\nDownload the JSON report below."
			print("RENDER PERFORMANCE BENCHMARK ", "FAIL" if benchmark_failed else "PASS")
			if OS.has_feature("web"):
				download_button.visible = true
				JavaScriptBridge.eval("window.__cfRenderBenchmarkComplete = true", true)
			else:
				get_tree().quit(1 if benchmark_failed else 0)

func _finish_profile(profile: Dictionary) -> Dictionary:
	var sorted_frames := frame_samples.duplicate()
	sorted_frames.sort()
	var raf := _read_browser_probe()
	var report := {
		"name": str(profile.name),
		"ships": sim.units.size(),
		"ships_start": ships_at_start,
		"ships_end": sim.units.size(),
		"sample_frames": frame_samples.size(),
		"sim_update_cpu_ms_avg": _average(sim_update_cpu_samples),
		"sim_update_cpu_ms_p95": _percentile(_sorted(sim_update_cpu_samples), 0.95),
		"browser_raf": raf,
		"frame_ms_avg": _average(frame_samples),
		"frame_ms_p50": _percentile(sorted_frames, 0.50),
		"frame_ms_p95": _percentile(sorted_frames, 0.95),
		"frame_ms_p99": _percentile(sorted_frames, 0.99),
		"frame_ms_max": sorted_frames.back() if not sorted_frames.is_empty() else 0.0,
		"fps_avg": 1000.0 / maxf(0.001, _average(frame_samples)),
		"draw_calls_avg": _average(draw_samples),
		"draw_calls_max": _maximum(draw_samples),
		"render_objects_avg": _average(object_samples),
		"render_objects_max": _maximum(object_samples),
		"texture_memory_peak_mb": _maximum(texture_memory_samples),
		"video_memory_peak_mb": _maximum(video_memory_samples),
		"render_cpu_ms_avg": _average(render_cpu_samples),
		"render_cpu_ms_max": _maximum(render_cpu_samples),
		"render_gpu_ms_avg": _average(render_gpu_samples),
		"render_gpu_ms_max": _maximum(render_gpu_samples),
		"fx_objects_peak": _maximum(fx_count_samples),
		"spark_segments_avg": _average(spark_segment_samples),
		"spark_batches_avg": _average(spark_batch_samples),
		"fx_objects_at_end": _fx_count()
	}
	print("RENDER PERF %s: %d ships (%d→%d) · frame p50 %.2f ms · p95 %.2f ms · p99 %.2f ms · max %.2f ms · avg draw calls %.1f · spark lines %.1f in %.1f batches · peak FX %d · peak texture %.1f MB · peak video %.1f MB" % [
		report.name, report.ships, report.ships_start, report.ships_end, report.frame_ms_p50,
		report.frame_ms_p95, report.frame_ms_p99, report.frame_ms_max, report.draw_calls_avg,
		report.spark_segments_avg, report.spark_batches_avg, int(report.fx_objects_peak),
		report.texture_memory_peak_mb, report.video_memory_peak_mb
	])
	if report.spark_segments_avg <= report.spark_batches_avg:
		benchmark_failed = true
		printerr("RENDER BENCHMARK REGRESSION: spark segments were not batched in profile ", report.name)
	return report

func _sorted(values: Array[float]) -> Array[float]:
	var result := values.duplicate()
	result.sort()
	return result

func _canvas_render_info(info: int) -> int:
	return RenderingServer.viewport_get_render_info(
		get_viewport().get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
		info
	)

func _fx_count() -> int:
	return sim.fx.q.size() + sim.fx.bolts.size() + sim.fx.beams.size() + sim.fx.parts.size() + sim.fx.flashes.size() + sim.fx.missiles.size() + sim.fx.charges.size() + sim.fx.chunks.size() + sim.fx.waves.size() + sim.fx.specials.size() + sim.fx.novas.size()

func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())

func _maximum(values: Array[float]) -> float:
	var result := 0.0
	for value in values:
		result = maxf(result, value)
	return result

func _percentile(sorted_values: Array[float], percentile: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var index := clampi(int(ceil(float(sorted_values.size()) * percentile)) - 1, 0, sorted_values.size() - 1)
	return sorted_values[index]

func _write_report() -> void:
	var browser := _read_browser_probe()
	var report := {
		"benchmark": "concord_fleet_rendered",
		"version": 2,
		"engine": Engine.get_version_info().get("string", "unknown"),
		"os": OS.get_name(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown"),
		"warmup_seconds": WARMUP_SECONDS,
		"sample_seconds_per_profile": SAMPLE_SECONDS,
		"browser_environment": browser,
		"profiles": reports,
		"interpretation": [
			"Godot frame intervals are measured inside the engine; browser RAF intervals are measured independently by requestAnimationFrame.",
			"Similar slow Godot and RAF intervals suggest browser/display scheduling or device-wide load; fast RAF with slow Godot frames points toward the game/engine workload.",
			"RAF measures callback cadence, not physical display presentation. It cannot prove the panel's actual scanout FPS.",
			"Run in a visible foreground tab, keep the screen awake, and disable battery saver for comparable device results.",
			"Sim update CPU timing measures Sim.update only; it excludes rendering, browser compositing, and GPU execution.",
			"GPU/render timing and video memory may be unsupported or zero on some WebGL drivers."
		]
	}
	var path := OS.get_environment("PERF_RENDER_REPORT_PATH")
	if path.is_empty():
		path = "user://concord-fleet-render-perf.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Could not write rendered performance report: ", path)
		return
	report_json = JSON.stringify(report, "\t") + "\n"
	file.store_string(report_json)
	file.close()
	print("RENDER PERFORMANCE REPORT: ", path)

func _download_report() -> void:
	if OS.has_feature("web") and not report_json.is_empty():
		JavaScriptBridge.download_buffer(report_json.to_utf8_buffer(), "concord-fleet-render-perf.json", "application/json")
