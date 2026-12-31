extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.player.set_physics_process(false)
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	var enemy = get_nodes_in_group("enemies")[0]
	enemy.set_ai_mode(Config.Mode.LIVE_RESERVOIR)
	var capture := {"channels_v": {"1": [0.0, 3.0, 3.0, 0.0], "2": [0.0, 2.0, 2.0, 0.0]}}
	var reply := {"execution": "hardware", "capture": capture, "result": {"kind": "scalar", "value": 1.5}}
	enemy.live_telemetry.record(reply, 1, 0)
	var panel = game.emulation_inspector
	panel.toggle()
	var values: Dictionary = panel.electrical_values(enemy.live_telemetry.latest())
	check(values.voltage == 1.5 and values.peak == 3, "F3 displays measured scope voltage and peak")
	check(not panel.metrics.text.contains("Current:") and not panel.metrics.text.contains("R(V/I)"), "Live inspector is voltage only")
	check(panel.metrics.text.contains("Last capture retained"), "Inactive channel marks displayed voltage as retained")
	check(panel.electrical_values({"execution": "emulated", "capture": capture}).voltage == null, "Emulator samples cannot appear as physical voltage")
	enemy.telemetry.record({"execution": "emulated", "result": {"value": 7000}}, 1, 1)
	panel.refresh()
	check(panel.metrics.text.contains("1.500 V") and panel.state_plot.values == capture.channels_v["1"], "Fallback telemetry does not overwrite physical voltage")
	for i in range(5):
		await process_frame
	check(panel.position.y + panel.size.y <= root.get_visible_rect().size.y, "Live measurement panel fits the viewport")
	game.queue_free()
	await process_frame
	print("Live inspector checks: %d failures" % failures)
	quit(1 if failures else 0)
