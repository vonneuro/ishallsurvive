extends SceneTree
# Start: cd Hardware && python -m vn_hal.volt_service
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func run() -> void:
	var client := preload("res://scripts/volt_client.gd").new()
	root.add_child(client)
	var pre: Dictionary = await client.process_data("offset_features", {"player_offset": 225, "detection_range": 450})
	check(pre.get("ok", false) and pre.get("result", {}).get("value") == 0.5, "Godot calls VOLT input preprocessing")
	var encoded: Dictionary = await client.process_data("encode_pulses", {"feature": -0.5})
	var steps: Array = encoded.get("result", {}).get("steps", [])
	check(encoded.get("ok", false) and steps.size() == 3 and is_equal_approx(steps[1].voltage_v, -0.1), "Godot receives pulse descriptions without driving hardware")
	var post: Dictionary = await client.process_data("decode_scope", {"samples": [0.1, 0.2, 0.3], "baseline_v": 0.1, "scale_v": 0.5})
	check(post.get("ok", false) and is_equal_approx(post.get("result", {}).get("value", -999), 0.2), "Godot calls VOLT sample postprocessing")
	var invalid: Dictionary = await client.process_data("missing", {})
	check(not invalid.get("ok", true) and not str(invalid.get("error", "")).is_empty(), "Processing failures return an explicit error")
	for platform in ["analog", "pbit"]:
		var backend := {"platform": platform, "execution": "emulated", "model": "first_order" if platform == "analog" else "independent_bits", "seed": 42}
		var simulated: Dictionary = await client.execute_pipeline(
			{"program": "encode_pulses", "inputs": {"feature": 0.5}}, backend,
			{"program": "decode_scope", "inputs": {"baseline_v": 0, "scale_v": 1}})
		check(simulated.get("ok", false) and simulated.get("simulated", false) and simulated.get("observation", {}).get("samples_v", []).size() == 256 and simulated.get("result", {}).get("kind") == "scalar", "VOLT pipeline returns simulated " + platform + " data")
		backend["execution"] = "hardware"
		var unavailable: Dictionary = await client.execute_pipeline({"program": "encode_pulses", "inputs": {"feature": 0.5}}, backend)
		check(not unavailable.get("ok", true) and str(unavailable.get("error", "")).contains("hardware is not implemented"), "Hardware request does not silently emulate " + platform)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.select_ai_mode(2)
	game.set_volt_preprocessing(true)
	await create_timer(1.0).timeout
	var enemy = get_nodes_in_group("enemies")[0]
	check(enemy.decisions.processed_at > -INF and enemy.decisions.status.contains("VOLT DATA"), "Tracker uses VOLT features while Godot owns movement")
	game.set_volt_preprocessing(false)
	check(enemy.decisions.processed_at == -INF, "Disabling processing discards cached data")
	game.select_ai_mode(5)
	await create_timer(0.3).timeout
	check(enemy.behavior.mode == 4 and absf(enemy.decisions.pbit_command) == 1 and enemy.decisions.status.contains("P-BIT EMULATED"), "Pause selection wires actual emulator p-bits to enemy movement")
	var calls: int = enemy.volt_client.next_id
	await create_timer(0.2).timeout
	check(enemy.volt_client.next_id == calls, "Enemy holds its sampled direction without requesting every frame")
	enemy.set_physics_process(false)
	enemy.volt_client.endpoint = "http://127.0.0.1:1/process"
	await enemy.request_pbit()
	check(enemy.decisions.pbit_command == 0 and enemy.decisions.pbit_status == "P-BIT UNAVAILABLE", "Offline emulator stops the p-bit enemy")
	client.endpoint = "http://127.0.0.1:1/process"
	var offline: Dictionary = await client.process_data("offset_features", {"player_offset": 1, "detection_range": 2})
	check(not offline.get("ok", true), "Offline service returns without blocking gameplay")
	print("VOLT integration checks: %d failures" % failures)
	quit(1 if failures else 0)
