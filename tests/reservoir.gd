extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
const Readout = preload("res://scripts/reservoir_readout.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func measure(client: Node, readout: RefCounted, input_sign: float) -> Dictionary:
	return await client.execute_pipeline(
		{"program": "memristor_stimulus", "inputs": {"input_sign": input_sign, "duration_s": 0.1}},
		{"platform": "memristor", "execution": "emulated", "model": "leaky_current", "seed": 42},
		{"program": "memristor_readout", "inputs": {}}, 16, readout.state)

func run() -> void:
	var settings := Config.new()
	var readout := Readout.new(settings)
	var client := preload("res://scripts/volt_client.gd").new()
	root.add_child(client)
	var succeeded := true
	for i in range(72):
		var input_sign := readout.stimulus(100, settings)
		var reply := await measure(client, readout, input_sign)
		if not readout.accept(reply, input_sign):
			succeeded = false
			push_error(readout.error)
			break
	check(succeeded and readout.ready and readout.features.size() == 48 and readout.validation_count == 24, "Godot trains on 48 measured resistances and validates on 24 separate samples")
	check(readout.validation_correct >= 18, "Held-out direction accuracy at least 75 percent")
	check(readout.weight > 0 and readout.bias < 0, "Regression learns low resistance left, high resistance right")
	for i in range(12):
		readout.accept(await measure(client, readout, 1), 1)
	check(readout.command(-100, settings) == -1, "Positive-current reservoir drives left after settling")
	for i in range(12):
		readout.accept(await measure(client, readout, -1), -1)
	check(readout.command(100, settings) == 1, "Negative-current reservoir drives right after settling")
	check(readout.command(0, settings) == 0 and readout.command(2000, settings) == 0, "Godot enforces stopping and detection distance")
	settings.reservoir_use_weights = true
	settings.reservoir_weight = readout.weight
	settings.reservoir_bias = readout.bias
	var restored := Readout.new(settings)
	check(restored.ready and restored.features.is_empty() and not restored.healthy, "Supplied coefficients skip fitting but still require a live read")
	var preset = load("res://config/reservoir_trained.tres")
	check(absf(preset.reservoir_weight - readout.weight) < 0.00001 and absf(preset.reservoir_bias - readout.bias) < 0.00001, "Reusable preset matches coefficients fitted from actual emulator measurements")
	readout.fail("offline")
	check(readout.command(100, settings) == 0, "Failed measurement stops steering")
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.select_ai_mode(6)
	var enemy = get_nodes_in_group("enemies")[0]
	enemy.position.x = 600 # Leave room to reverse without reaching a patrol boundary.
	# Use independently trained coefficients for the actual movement check.
	enemy.behavior.reservoir_use_weights = true
	enemy.behavior.reservoir_weight = settings.reservoir_weight
	enemy.behavior.reservoir_bias = settings.reservoir_bias
	enemy.decisions.set_config(enemy.behavior)
	game.player.set_physics_process(false)
	game.player.position = enemy.position + Vector2(150, -100)
	var start_x: float = enemy.position.x
	await create_timer(.6).timeout
	check(enemy.position.x > start_x + 15 and enemy.decisions.reservoir.samples >= 2, "Game repeatedly reads resistance and physically moves toward Francis on right")
	game.player.position = enemy.position + Vector2(-150, -100)
	await create_timer(1.2).timeout
	check(enemy.velocity.x < 0, "Game reverses after Francis crosses to left")
	enemy.retrain_reservoir()
	check(not enemy.decisions.reservoir.ready and enemy.decisions.reservoir.features.is_empty(), "Retrain clears old coefficients and calibration state")
	game.player.position = Vector2(100, 480)
	var all_ready := false
	for i in range(150):
		await create_timer(.1).timeout
		all_ready = true
		for manager in get_nodes_in_group("enemies"):
			all_ready = all_ready and manager.decisions.reservoir.ready
		if all_ready:
			break
	check(all_ready, "All enemies independently finish automatic calibration through the game loop")
	game.select_ai_mode(0)
	check(enemy.decisions.reservoir.state.is_empty(), "Mode change clears reservoir state")
	await create_timer(.6).timeout # Drain outstanding HTTP callbacks before teardown.
	print("Reservoir checks: %d failures" % failures)
	quit(1 if failures else 0)
