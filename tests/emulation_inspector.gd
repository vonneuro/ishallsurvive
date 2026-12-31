extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func press_f3() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F3
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	event = InputEventKey.new()
	event.physical_keycode = KEY_F3
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.player.set_physics_process(false)
	game.player.invulnerable = 1000
	var enemies := get_nodes_in_group("enemies")
	for manager in enemies:
		manager.set_physics_process(false)
	var enemy = enemies[0]
	game.player.position = enemy.position + Vector2(250, 0)
	var panel = game.emulation_inspector
	check(not panel.visible, "Inspector starts hidden")
	press_f3()
	await process_frame
	check(panel.visible and not paused and panel.selector.item_count == enemies.size() and enemy.inspected, "F3 opens the live inspector without pausing and highlights its selected enemy")
	enemy.set_ai_mode(Config.Mode.SPIKING)
	for i in range(120):
		while enemy.decisions.spiking.fitting:
			enemy.decisions.spiking.advance_training()
		enemy.decisions.clock += .1
		await enemy.request_spiking()
		if not enemy.volt_error.is_empty():
			push_error(enemy.volt_error)
			quit(1)
			return
	for i in range(4):
		enemy.decisions.clock += .1
		await enemy.request_spiking()
	enemy.decisions.decide(0, enemy.position, game.player.position, 0, 760)
	enemy.behavior_label.text = enemy.decisions.status
	panel.refresh()
	var snapshot: Dictionary = enemy.telemetry.latest()
	check(panel.state_plot.values == snapshot.state.membrane and panel.history_plot.rows.size() == 96, "SNN membrane bars and bounded spike history come from accepted Python measurements")
	check(panel.metrics.text.contains("loss") and panel.metrics.text.contains("40/40"), "Readout training loss and validation appear alongside live state")
	panel.field_selector.select(1)
	panel.field_selector.item_selected.emit(1)
	check(panel.state_plot.values == snapshot.state.synaptic, "Field selector exposes synaptic state")
	panel.state_plot.neuron_selected.emit(15)
	check(panel.detail.text.contains("Neuron 16:"), "Selecting a neuron exposes its exact value and spike count")
	panel.field_selector.select(0)
	panel.refresh()
	var requests_before: int = enemy.volt_client.next_id
	var state_before: Dictionary = enemy.decisions.spiking.state.duplicate(true)
	var fit_before: int = enemy.decisions.spiking.optimizer.epoch
	for i in range(20):
		panel.refresh()
	check(enemy.volt_client.next_id == requests_before and enemy.decisions.spiking.state == state_before and enemy.decisions.spiking.optimizer.epoch == fit_before, "Inspecting sends no requests and changes no neural state or optimizer steps")
	for i in range(5):
		await process_frame
	check(panel.position.x + panel.size.x <= root.get_visible_rect().size.x and panel.position.y + panel.size.y <= root.get_visible_rect().size.y, "Inspector fits inside the game viewport with both plots visible")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-emulation-inspector.png")
	game.toggle_pause()
	panel.refresh()
	check(panel.status_label.text.begins_with("PAUSED"), "Paused game labels the measurement as paused")
	press_f3()
	check(not panel.visible and not enemy.inspected, "F3 closes the inspector while paused and removes highlighting")
	game.toggle_pause()
	press_f3()
	enemy.set_ai_mode(Config.Mode.RESERVOIR)
	await enemy.request_reservoir()
	panel.refresh()
	check(enemy.telemetry.history.size() == 1 and panel.metrics.text.contains("kΩ") and panel.state_plot.values[0] == enemy.telemetry.latest().state.x, "Mode change clears old history and shows measured memristor x and resistance")
	enemy.set_ai_mode(Config.Mode.PBIT)
	await enemy.request_pbit()
	panel.refresh()
	check(panel.history_plot.kind == "steps" and absf(panel.history_plot.values[0]) == 1 and panel.state_title.text.contains("no persistent"), "P-bit view shows actual samples without inventing hidden state")
	check(panel.detail.text.contains("73.1%") and panel.detail.text.contains("/1 ("), "P-bit inspector shows emulator probabilities and empirical outcomes")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-pbit-inspector.png")
	var count: int = enemy.telemetry.serial
	enemy.volt_client.endpoint = "http://127.0.0.1:1/process"
	await enemy.request_pbit()
	panel.refresh()
	check(enemy.telemetry.serial == count and panel.status_label.text.contains("ERROR"), "Failed requests retain the last valid sample and display an error")
	enemy.set_ai_mode(Config.Mode.NEUROMORPHIC)
	enemy.decisions.decide(.1, enemy.position, game.player.position, 0, 760)
	panel.refresh()
	check(panel.state_plot.values.size() == 2 and panel.metrics.text.contains("two-neuron"), "Original Neural Sim exposes its two local membrane states")
	panel.selector.select(1)
	panel.selector.item_selected.emit(1)
	check(panel.enemy == enemies[1] and not enemy.inspected and enemies[1].inspected, "Enemy selection moves the highlight and isolates its state")
	enemies[1].defeat()
	await process_frame
	panel.refresh()
	check(is_instance_valid(panel.enemy) and panel.selector.item_count == enemies.size() - 1, "Defeated enemies are removed safely from the inspector")
	for manager in get_nodes_in_group("enemies"):
		manager.defeat()
	await process_frame
	panel.refresh()
	check(panel.status_label.text == "No living enemies", "Empty level clears stale plots")
	game.queue_free()
	await process_frame
	print("Emulation inspector checks: %d failures" % failures)
	quit(1 if failures else 0)
