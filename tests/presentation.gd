extends SceneTree
var failures := 0
var capture := false

func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func screenshot(name: String) -> void:
	if capture:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-" + name + ".png")

func settle() -> void:
	for i in range(5):
		await process_frame

func run() -> void:
	change_scene_to_file("res://menu.tscn")
	await settle()
	var menu = current_scene
	check(menu.menu.visible and not menu.cinema.visible, "Title menu appears on launch")
	await screenshot("menu")
	menu.show_intro(false)
	await create_timer(1.0).timeout
	check(menu.video.is_playing() and menu.cinema.visible, "Archived OGV plays in intro view")
	var texture: Texture2D = menu.video.get_video_texture()
	print("Video dimensions: ", texture.get_size())
	await screenshot("intro")
	menu.video.finished.emit()
	check(menu.menu.visible and not menu.cinema.visible, "Watching intro returns to menu on completion")
	menu.show_intro(true)
	var skip := InputEventKey.new()
	skip.keycode = KEY_ENTER
	skip.pressed = true
	Input.parse_input_event(skip)
	Input.flush_buffered_events()
	await settle()
	var game = current_scene
	check(game.has_method("toggle_pause"), "Skipping start intro launches gameplay")
	await create_timer(0.5).timeout
	check(game.player.sprite.texture.resource_path.ends_with("francis-survivor.png"), "Upgraded Francis sprite is active")
	await screenshot("game")
	game.toggle_pause()
	check(paused and game.overlay.visible, "Pause displays interactive menu")
	var enemies := get_nodes_in_group("enemies")
	var original_modes: Array[int] = []
	for enemy in enemies:
		original_modes.append(enemy.behavior.mode)
	for index in range(1, 5):
		game.ai_selector.select(index)
		game.ai_selector.item_selected.emit(index)
		var applied := paused
		for enemy in enemies:
			applied = applied and enemy.behavior.mode == index - 1 and enemy.decisions.config == enemy.behavior
		check(applied, "Pause selector applies mode %d to every living manager" % index)
	check(enemies[0].behavior_label.text.contains("OFFLINE"), "Hardware selection visibly reports offline fallback")
	game.ai_selector.select(5)
	game.ai_selector.item_selected.emit(5)
	var pbit_applied := paused
	for enemy in enemies:
		pbit_applied = pbit_applied and enemy.behavior.mode == 4 and enemy.decisions.pbit_command == 0
	check(pbit_applied and game.ai_description.text.contains("+1 right"), "Pause selector applies p-bit mode with its movement rule")
	game.ai_selector.select(6)
	game.ai_selector.item_selected.emit(6)
	check(enemies[0].behavior.mode == 5 and game.reservoir_train_button.visible and not game.volt_toggle.visible, "Pause menu exposes reservoir mode and retraining")
	game.reservoir_train_button.pressed.emit()
	check(not enemies[0].decisions.reservoir.ready, "Retrain button starts a fresh calibration")
	var adapter = enemies[0].decisions.adapter
	enemies[0].decisions.pending = 99
	enemies[0].decisions.result_time = 0
	game.ai_selector.select(2)
	game.ai_selector.item_selected.emit(2)
	check(enemies[0].decisions.pending == -1 and enemies[0].decisions.result_time == -INF and enemies[0].decisions.adapter == adapter, "Switch clears hardware work and preserves adapter")
	game.ai_selector.select(0)
	game.ai_selector.item_selected.emit(0)
	var restored := true
	for i in range(enemies.size()):
		restored = restored and enemies[i].behavior.mode == original_modes[i] and enemies[i].default_behavior.mode == original_modes[i]
	check(restored, "Level defaults restores original presets without modifying them")
	game.ai_selector.select(2)
	game.ai_selector.item_selected.emit(2)
	await screenshot("pause")
	game.return_to_menu()
	await settle()
	check(not paused and current_scene.has_method("show_intro"), "Return to menu clears pause state")
	current_scene.show_intro(true)
	current_scene.video.finished.emit()
	await settle()
	check(current_scene.has_method("toggle_pause"), "Natural intro completion also launches gameplay")
	var persisted: bool = current_scene.ai_selector.selected == 2
	for enemy in get_nodes_in_group("enemies"):
		persisted = persisted and enemy.behavior.mode == 1
	check(persisted, "AI selection survives returning to menu and starting again")
	current_scene.restart()
	await settle()
	check(current_scene.ai_selector.selected == 2 and get_nodes_in_group("enemies")[0].behavior.mode == 1, "AI selection survives restart")
	current_scene.select_ai_mode(0)
	var level_two = load("res://levels/level2.tscn").instantiate()
	root.add_child(level_two)
	current_scene.queue_free()
	current_scene = level_two
	await settle()
	var poster_count := 0
	for child in level_two.get_children():
		if child is Sprite2D and child.name.begins_with("FacadePoster_") and child.texture != null:
			poster_count += 1
	check(poster_count >= 6, "Level 2 loads reused poster artwork on building facades")
	await screenshot("level2")
	print("Presentation checks complete: %d failures" % failures)
	quit(1 if failures else 0)
