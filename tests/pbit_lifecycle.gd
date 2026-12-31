extends SceneTree
var failures := 0

class DelayedClient extends Node:
	signal reply_ready(reply: Dictionary)
	var pre: Dictionary
	var backend: Dictionary
	func prepare_emulator() -> Dictionary:
		return {"ok": true}
	func execute_pipeline(request_pre: Dictionary, request_backend: Dictionary, _post: Dictionary, _count: int) -> Dictionary:
		pre = request_pre
		backend = request_backend
		return await reply_ready

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var enemy = get_nodes_in_group("enemies")[0]
	enemy.set_physics_process(false)
	enemy.volt_client.queue_free()
	var client := DelayedClient.new()
	enemy.add_child(client)
	enemy.volt_client = client
	enemy.set_ai_mode(4)
	enemy.request_pbit()
	check(enemy.volt_pending, "P-bit request yields while awaiting emulator")
	enemy.set_ai_mode(1)
	client.reply_ready.emit({"ok": true, "execution": "emulated", "result": {"kind": "scalar", "value": 1}})
	check(enemy.decisions.pbit_command == 0 and not enemy.volt_pending, "Reply from previous mode cannot steer the new mode")
	enemy.set_ai_mode(4)
	enemy.request_pbit()
	enemy.decisions.clock += enemy.behavior.hardware_timeout + .1
	client.reply_ready.emit({"ok": true, "execution": "emulated", "result": {"kind": "scalar", "value": -1}})
	check(enemy.decisions.pbit_command == 0 and enemy.volt_error.contains("expired"), "Expired p-bit response is rejected")
	enemy.request_pbit()
	client.reply_ready.emit({"ok": true, "execution": "emulated", "result": {"kind": "scalar", "value": 0}})
	check(enemy.decisions.pbit_command == 0 and enemy.decisions.pbit_status == "P-BIT UNAVAILABLE", "Non-bit response fails visibly")
	game.select_ai_mode(5)
	game.pbit_field_control.value = -.5
	game.pbit_beta_control.value = 2
	game.pbit_interval_control.value = .4
	enemy.request_pbit()
	check(client.pre.inputs == {"h": -.5, "beta": 2.0} and client.backend.parameters.gain_per_v == 5.0, "Pause controls wire the external field and inverse temperature into VOLT")
	check(is_equal_approx(enemy.volt_next_request - enemy.decisions.clock, .4), "Sampling uses the selected period")
	game.pbit_field_control.value = .75
	client.reply_ready.emit({"ok": true, "execution": "emulated", "result": {"kind": "scalar", "value": -1}})
	check(enemy.decisions.pbit_samples == 0 and enemy.telemetry.history.is_empty(), "Changing the distribution rejects pending draws from the old field")
	enemy.request_pbit()
	client.reply_ready.emit({"ok": true, "execution": "emulated", "result": {"kind": "scalar", "value": 1}})
	check(enemy.decisions.decide(0, Vector2(100, 0), Vector2.ZERO, 0, 500) == 1, "A sampled +1 drives the manager right")
	game.select_ai_mode(1)
	game.select_ai_mode(5)
	check(enemy.behavior.pbit_field == .75 and enemy.behavior.pbit_beta == 2 and is_equal_approx(enemy.behavior.pbit_interval, .4), "P-bit tuning survives switching away and back")
	game.toggle_pause()
	for i in range(3):
		await process_frame
	check(game.pbit_controls.get_global_rect().end.y <= root.get_visible_rect().size.y, "P-bit pause controls fit inside the viewport")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-pbit-controls.png")
	game.toggle_pause()
	print("P-bit lifecycle checks: %d failures" % failures)
	quit(1 if failures else 0)
