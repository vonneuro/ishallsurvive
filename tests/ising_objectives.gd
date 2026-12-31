extends SceneTree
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
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--endpoint="):
			client.endpoint = argument.trim_prefix("--endpoint=")
	root.add_child(client)
	var reply: Dictionary = await client.process_data("ising_pair", {"offset_a": 1, "offset_b": -0.5, "alignment": 0.25})
	var objective: Dictionary = reply.get("result", {})
	check(reply.get("ok", false) and reply.get("execution") == "software" and objective.get("kind") == "ising", "Godot receives an objective without remote execution")
	# Godot JSON numbers arrive as floats; compare numeric values, not dictionary variant types.
	var variables: Array = objective.get("variables", [])
	var linear: Array = objective.get("linear", [])
	var quadratic: Array = objective.get("quadratic", [])
	check(variables.size() == 2 and variables[0] == 0 and variables[1] == 1 and linear.size() == 2 and linear[0].variable == 0 and linear[0].bias == -1 and linear[1].variable == 1 and linear[1].bias == 0.5, "Objective preserves spin IDs and input-dependent fields")
	check(quadratic.size() == 1 and quadratic[0].u == 0 and quadratic[0].v == 1 and quadratic[0].bias == -0.25, "Objective preserves coupling coefficients")
	var scalar: Dictionary = await client.process_data("offset_features", {"player_offset": 100, "detection_range": 200})
	check(scalar.get("result", {}).get("value") == 0.5, "Existing scalar processing remains available")
	print("Ising objective checks: %d failures" % failures)
	quit(1 if failures else 0)
