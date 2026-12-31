extends SceneTree
var failures := 0
var replies: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func measure(client: Node, state: Dictionary = {}) -> Dictionary:
	return await client.execute_pipeline(
		{"program": "spiking_stimulus", "inputs": {"input_sign": .7, "duration_s": .1}},
		{"platform": "spiking", "execution": "emulated", "model": "lif_reservoir", "seed": 42},
		{"program": "spiking_readout", "inputs": {}}, 100, state)

func collect(client: Node) -> void:
	replies.append(await measure(client))

func same_state(a: Dictionary, b: Dictionary) -> bool:
	if a.get("signature") != b.get("signature"):
		return false
	# Godot's JSON writer rounds floating-point values in the request.
	for field in ["membrane", "synaptic", "trace", "refractory_s"]:
		if a[field].size() != b[field].size():
			return false
		for i in range(a[field].size()):
			if not is_equal_approx(float(a[field][i]), float(b[field][i])):
				return false
	return true

func run() -> void:
	var manager := root.get_node("LocalEmulator")
	var first := preload("res://scripts/volt_client.gd").new()
	var second := preload("res://scripts/volt_client.gd").new()
	root.add_child(first)
	root.add_child(second)
	check(manager.child_pid == -1, "Simulator is lazy: ordinary game startup creates no process")
	collect(first)
	collect(second)
	var deadline := Time.get_ticks_msec() + 20000
	while replies.size() < 2 and Time.get_ticks_msec() < deadline:
		await create_timer(.05).timeout
	var successful := replies.size() == 2 and replies.all(func(reply): return reply.get("ok", false))
	check(successful, "Concurrent clients start Python automatically and receive SNN measurements")
	if not successful:
		print(replies)
		print(manager.error)
		quit(1)
		return
	var child: int = manager.child_pid
	check(child > 0 and OS.is_process_running(child) and manager.endpoint != first.endpoint, "One owned emulator uses an OS-assigned port instead of a possibly stale manual service")
	var next := await measure(second, replies[0].next_state)
	check(next.ok and manager.child_pid == child and same_state(next.initial_state, replies[0].next_state), "Clients share one process while preserving explicit reservoir state")
	var old_ready_file: String = manager.ready_file
	manager.stop_owned_process()
	await create_timer(.1).timeout
	check(not OS.is_process_running(child) and not FileAccess.file_exists(old_ready_file), "Owned process and readiness file are cleaned up")
	var restarted := await measure(first, next.next_state)
	check(restarted.ok and manager.child_pid != child and same_state(restarted.initial_state, next.next_state), "Simulator restarts and resumes caller-owned neural state")
	second.endpoint = "http://127.0.0.1:1/process"
	var explicit := await second.prepare_emulator()
	check(explicit.endpoint == second.endpoint, "Explicit endpoints remain under caller control")
	var defense_client := preload("res://scripts/volt_client.gd").new()
	defense_client.emulator_role = "defense"
	root.add_child(defense_client)
	var defense_reply := await measure(defense_client)
	var pursuit_pid: int = manager.child_pid
	var defense_pid: int = manager.defense_worker.child_pid
	check(defense_reply.ok and pursuit_pid != defense_pid, "Defense starts its own Python process")
	manager.defense_worker.stop_owned_process()
	var pursuit_reply := await measure(first, restarted.next_state)
	check(pursuit_reply.ok and manager.child_pid == pursuit_pid and OS.is_process_running(pursuit_pid), "Stopping the defense worker leaves pursuit running")
	var defense_restart := await measure(defense_client, defense_reply.next_state)
	check(defense_restart.ok and manager.defense_worker.child_pid != defense_pid and same_state(defense_restart.initial_state, defense_reply.next_state), "Defense independently restarts and resumes its own neural state")
	manager.defense_worker.stop_owned_process()
	defense_client.queue_free()
	manager.stop_owned_process()
	if OS.get_name() in ["macOS", "Linux"]:
		var configured := OS.get_environment("VOLT_PYTHON")
		var had_override := OS.has_environment("VOLT_PYTHON")
		OS.set_environment("VOLT_PYTHON", "/usr/bin/false")
		var failed: Dictionary = await manager.ensure_ready()
		check(not failed.ok and str(failed.error).contains("Python") and manager.child_pid == -1, "Interpreter failure reports a software setup error without pretending hardware is missing")
		if had_override:
			OS.set_environment("VOLT_PYTHON", configured)
		else:
			OS.unset_environment("VOLT_PYTHON")
	first.queue_free()
	second.queue_free()
	await process_frame
	print("Local emulator checks: %d failures" % failures)
	quit(1 if failures else 0)
