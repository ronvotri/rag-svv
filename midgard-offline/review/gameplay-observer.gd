extends Node
## Local-only instrumentation: observes rendered gameplay, never changes it.
var frames: Array[float] = []
var cpu: Array[float] = []
var elapsed := 0.0
var bucket := ""
var output := ""
var sequence := 0
var previous_us := 0
var focused_frames := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	output = OS.get_environment("SVV_PLAYTEST_OUTPUT")
	if output.is_empty() or not OS.get_cmdline_user_args().has("--offline-test"):
		set_process(false)

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var wall_ms: float = float(now - previous_us) / 1000.0 if previous_us > 0 else 0.0
	previous_us = now
	var w: World = SVVAssistant._world()
	if not is_instance_valid(w):
		return
	var state := "menu"
	if w.running:
		state = "adventure"
		if is_instance_valid(w.festival) and w.festival_mode:
			state = "emp_" + str(w.festival.state)
		if w.raid.active():
			state = "raid_" + str(w.raid.mvp) + "_" + str(w.raid.state)
	elif is_instance_valid(w.town):
		state = "town"
	if state != bucket:
		flush(w)
		bucket = state
		capture.call_deferred(state)
	if wall_ms <= 0.0:
		return
	frames.append(wall_ms)
	if get_window().has_focus():
		focused_frames += 1
	cpu.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	elapsed += wall_ms / 1000.0
	if elapsed >= 10.0:
		flush(w)

func flush(w: World) -> void:
	if frames.is_empty():
		return
	frames.sort()
	cpu.sort()
	var total := 0.0
	var hitches := 0
	for ms in frames:
		total += ms
		if ms > 50.0:
			hitches += 1
	var row := {"case": bucket, "samples": frames.size(), "seconds": elapsed,
		"fps_mean": 1000.0 * frames.size() / maxf(total, 0.01),
		"frame_p50_ms": frames[int((frames.size() - 1) * 0.50)],
		"frame_p95_ms": frames[int((frames.size() - 1) * 0.95)],
		"frame_max_ms": frames.back(), "hitches_over_50_ms": hitches,
		"cpu_p95_ms": cpu[int((cpu.size() - 1) * 0.95)],
		"enemies": w.enemies.size(), "heroes": w.heroes.size(),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"memory_bytes": OS.get_static_memory_usage(), "time_scale": Engine.time_scale,
		"focused_frames": focused_frames, "timing": "wall_clock_usec"}
	var path := output.path_join("performance.jsonl")
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file != null:
		file.seek_end()
		file.store_line(JSON.stringify(row))
	print("LOCAL_GAMEPLAY_METRIC ", JSON.stringify(row))
	frames.clear()
	cpu.clear()
	elapsed = 0.0
	focused_frames = 0

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	sequence += 1
	get_viewport().get_texture().get_image().save_png(output.path_join("%03d-%s.png" % [sequence, label]))
