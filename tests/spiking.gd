extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
const Readout = preload("res://scripts/spiking_readout.gd")
const Provider = preload("res://scripts/decision_provider.gd")
var failures := 0
var endpoint := "http://127.0.0.1:8766/process"

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--endpoint="):
			endpoint = argument.trim_prefix("--endpoint=")
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func measure(client: Node, readout: RefCounted, drive: float) -> Dictionary:
	return await client.execute_pipeline(
		{"program": "spiking_stimulus", "inputs": {"input_sign": drive, "duration_s": .1}},
		{"platform": "spiking", "execution": "emulated", "model": "lif_reservoir", "seed": 42},
		{"program": "spiking_readout", "inputs": {}}, 100, readout.state)

func run() -> void:
	var settings := Config.new()
	settings.mode = Config.Mode.SPIKING
	var readout := Readout.new(settings)
	var client := preload("res://scripts/volt_client.gd").new()
	client.endpoint = endpoint
	root.add_child(client)
	var succeeded := true
	var monotonic := true
	for i in range(Readout.TRAIN_COUNT + Readout.VALIDATE_COUNT):
		while readout.fitting:
			var previous_loss: float = readout.optimizer.loss
			readout.advance_training()
			monotonic = monotonic and readout.optimizer.loss <= previous_loss
		var drive: float = readout.stimulus(100, settings)
		if not readout.accept(await measure(client, readout, drive), drive):
			succeeded = false
			push_error(readout.error)
			break
	check(succeeded and readout.ready and readout.features.size() == 80 and readout.validation_count == 40, "VOLT measurements train the readout and a separate trajectory validates it")
	if not succeeded:
		quit(1)
		return
	check(monotonic and readout.optimizer.loss < readout.optimizer.initial_loss * .25, "Safeguarded Quickprop reduces training loss without uphill steps")
	check(readout.validation_correct >= 34, "Held-out tracking direction accuracy is at least 85 percent")
	check(not readout.healthy and readout.state.is_empty(), "Validation clears calibration state and requires a fresh live measurement")
	for drive in [0.35, 1.0, -0.35, -1.0]:
		for i in range(3):
			readout.accept(await measure(client, readout, drive), drive)
		check(readout.command(-100 * signf(drive), settings) == -signf(drive), "Learned readout tracks drive %.2f after settling" % drive)
	check(readout.command(0, settings) == 0 and readout.command(2000, settings) == 0, "Stopping and detection distances stay in Godot")
	var good_reply := await measure(client, readout, .5)
	var malformed := good_reply.duplicate(true)
	malformed.result.values[0] = NAN
	var old_state := readout.state.duplicate(true)
	check(not readout.accept(malformed, .5) and readout.state == old_state and readout.command(-100, settings) == 0, "Bad measurements stop steering without corrupting reservoir state")
	settings.spiking_use_weights = true
	settings.spiking_weights.assign(Array(readout.optimizer.weights).slice(0, 24))
	settings.spiking_bias = readout.optimizer.weights[-1]
	var restored := Readout.new(settings)
	check(restored.ready and restored.features.is_empty() and not restored.healthy, "Saved readout skips calibration but requires live neural data")
	var provider := Provider.new(settings)
	provider.spiking.accept(good_reply, .5)
	provider.spiking_measured_at = 0
	check(provider.decide(.6, Vector2.ZERO, Vector2(-100, 0), -500, 500) == 0, "Stale neural measurements cannot keep an enemy moving")
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.select_ai_mode(7)
	var enemy = get_nodes_in_group("enemies")[0]
	for manager in get_nodes_in_group("enemies"):
		manager.volt_client.endpoint = endpoint
	game.player.set_physics_process(false)
	game.player.position = Vector2(100, 200)
	var all_ready := false
	for i in range(250):
		await create_timer(.1).timeout
		all_ready = true
		for manager in get_nodes_in_group("enemies"):
			all_ready = all_ready and manager.decisions.spiking.ready
		if all_ready:
			break
	check(all_ready, "All game enemies complete collection, incremental training and validation")
	check(game.reservoir_train_button.visible and game.reservoir_train_button.text.contains("SPIKING"), "Pause menu exposes spiking readout retraining")
	enemy.position.x = 600
	game.player.position = enemy.position + Vector2(150, -100)
	var start_x: float = enemy.position.x
	await create_timer(.6).timeout
	check(enemy.position.x > start_x + 15, "Enemy physically moves toward Francis on the right")
	game.player.position = enemy.position + Vector2(-150, -100)
	await create_timer(.6).timeout
	check(enemy.velocity.x < 0, "Enemy reverses when Francis crosses to the left")
	# Regression: the trained readout must not jitter at the old wander boundary.
	enemy.position = Vector2(enemy.left + 10, 524)
	enemy.velocity = Vector2.ZERO
	game.player.invulnerable = 1000
	game.player.position = Vector2(enemy.left - 140, 529)
	await create_timer(1.4).timeout
	check(enemy.position.x < enemy.left - 60, "Trained SNN pursues Francis underneath platforms beyond its old patrol boundary")
	enemy.retrain_reservoir()
	check(not enemy.decisions.spiking.ready and enemy.decisions.spiking.state.is_empty(), "Retraining clears fitted coefficients and neural state")
	enemy.request_spiking()
	game.select_ai_mode(2)
	await create_timer(.2).timeout
	check(enemy.behavior.mode == Config.Mode.FOLLOW and enemy.decisions.spiking.samples == 0, "Late SNN response after mode change is ignored")
	await create_timer(.6).timeout
	client.queue_free()
	game.queue_free()
	await process_frame
	print("Spiking checks: %d failures" % failures)
	quit(1 if failures else 0)
