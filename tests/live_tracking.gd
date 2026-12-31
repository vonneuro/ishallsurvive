extends SceneTree
## Integration check: requires the explicitly started real bench service on 8766.
var failures := 0
const Readout = preload("res://scripts/live_readout.gd")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Exercise persistence without replacing the user's circuit calibration.
	Readout.calibration_file = ProjectSettings.globalize_path("res://../.local-tools/live_readout_integration_test.json")
	DirAccess.make_dir_recursive_absolute(Readout.calibration_file.get_base_dir())
	Readout.clear_calibration()
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.player.set_physics_process(false)
	var enemies := get_nodes_in_group("enemies")
	var enemy = enemies[0]
	enemy.position = Vector2(600, 520)
	game.player.position = enemy.position + Vector2(150, -100)
	game.select_ai_mode(8)
	for manager in enemies:
		manager.behavior.speed = 0
	await create_timer(.5).timeout
	var original_readout = enemy.decisions.live_readout
	var saved_count: int = original_readout.features.size()
	game.toggle_pause()
	await create_timer(.25).timeout
	check(original_readout.features.size() == saved_count, "Pause retains partial training without collecting paused samples")
	game.toggle_pause()
	await create_timer(.4).timeout
	check(enemy.decisions.live_readout == original_readout and original_readout.features.size() > saved_count, "Reclaiming after pause resumes the same training")
	game.player.position = Vector2(5000, -100)
	saved_count = original_readout.features.size()
	await create_timer(.6).timeout
	check(enemy.decisions.live_owned and original_readout.features.size() > saved_count, "Calibration retains ownership when Francis leaves tracking range")
	game.player.position = enemy.position + Vector2(150, -100)
	var client := preload("res://scripts/volt_client.gd").new()
	root.add_child(client)
	var claim: Dictionary = await client.live_request("claim", "integration-competing-enemy")
	check(not claim.get("ok", false), "Another enemy cannot claim the active hardware channel")
	if claim.get("ok", false):
		await client.live_request("release", "integration-competing-enemy", str(claim["token"]))
	for i in range(150):
		await create_timer(.1).timeout
		if enemy.decisions.live_readout.ready or enemy.live_blocked:
			break
	var readout = enemy.decisions.live_readout
	check(readout.ready and readout.correct >= 12, "Owner trains and validates from real circuit readings")
	var panel = game.emulation_inspector
	panel.toggle()
	panel.refresh()
	var snapshot: Dictionary = enemy.live_telemetry.latest()
	check(panel.visible and panel.enemy == enemy and panel.state_plot.values == snapshot.capture.channels_v["1"], "F3 shows the hardware owner's actual captured waveform")
	check(panel.metrics.text.contains("V mean") and not panel.metrics.text.contains("Current:"), "Live voltage is displayed without inventing current or resistance")
	var requests_before: int = enemy.volt_client.next_id
	for i in range(10):
		panel.refresh()
	check(enemy.volt_client.next_id == requests_before, "Inspecting hardware neither drives extra pulses nor restarts training")
	panel.toggle()
	var restored := Readout.new()
	check(restored.ready and is_equal_approx(restored.weight, readout.weight) and not restored.healthy, "Real circuit calibration survives readout recreation and waits for fresh input")
	check(not enemies[1].decisions.live_owned and enemies[1].decisions.live_using_fallback, "Other enemies use the chosen fallback while hardware is occupied")
	if readout.ready:
		enemy.behavior.speed = 85
		var initial_x: float = enemy.position.x
		await create_timer(.6).timeout
		check(enemy.position.x > initial_x + 10, "Live measured readout moves the enemy toward Francis on right")
		game.player.position = enemy.position + Vector2(-150, -100)
		await create_timer(.6).timeout
		check(enemy.velocity.x < 0, "Live measured readout reverses toward Francis on left")
	game.toggle_pause()
	check(enemy.live_token.is_empty() and not enemy.decisions.live_owned and not readout.healthy, "Pause releases ownership and requires a fresh tracking measurement")
	game.toggle_pause()
	check(enemy.decisions.live_readout == readout and readout.ready, "Pause and resume preserve validated weights")
	game.select_ai_mode(1)
	await create_timer(.4).timeout
	claim = await client.live_request("claim", "integration-after-mode-change")
	check(claim.get("ok", false), "Mode change makes the channel available again")
	if claim.get("ok", false):
		await client.live_request("release", "integration-after-mode-change", str(claim["token"]))
	game.select_ai_mode(8)
	check(enemy.decisions.live_readout == readout and readout.ready, "Switching back to live mode reuses calibration")
	enemy.retrain_reservoir()
	check(enemy.decisions.live_readout != readout and enemy.decisions.live_readout.features.is_empty(), "Explicit Retrain starts a new calibration")
	check(not FileAccess.file_exists(Readout.calibration_file), "Explicit Retrain clears saved circuit calibration")
	game.select_ai_mode(1)
	await create_timer(.6).timeout
	print("Real live tracking checks: %d failures" % failures)
	quit(1 if failures else 0)
