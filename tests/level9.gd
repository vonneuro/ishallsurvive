extends SceneTree
var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func settle() -> void:
	for i in range(6):
		await process_frame

func capture(path: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await frames(40)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(path)

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	# Every completed level presents Continue first and focuses it.
	for level in range(1, 9):
		change_scene_to_file("res://main.tscn" if level == 1 else "res://levels/level%d.tscn" % level)
		await settle()
		current_scene.finish(true)
		var visible: Array = []
		for child in current_scene.overlay.get_children():
			if child is Button and child.visible:
				visible.append(child)
		check(visible[0] == current_scene.next_level_button and current_scene.next_level_button.has_focus(), "Level %d puts Continue first with focus" % level)
	current_scene.next_level_button.pressed.emit()
	await settle()
	var game = current_scene
	var player = game.player
	check(game.level_id() == 9 and game.total == 12 and game.aiming_models == null, "Level 8 Continue enters a lab with twelve scientists and no ballistic training")
	check(game.intro_panel.get_child(0).text.contains("Poor scientists"), "Francis's opening line appears")
	var scientists := get_nodes_in_group("scientists")
	var outfits := {}
	for scientist in scientists:
		outfits[scientist.outfit] = outfits.get(scientist.outfit, 0) + 1
	check(outfits == {0: 4, 1: 4, 2: 4}, "Four lab coats, four shirts and glasses, and four MAGA caps")
	var posters := {}
	for child in game.get_children():
		if child.name.begins_with("LabPoster_"):
			posters[child.texture.resource_path.get_file()] = true
	check(posters.has("lab-poster-deal-graph.png") and posters.has("lab-poster-deal-bomb.png"), "Both supplied posters are mounted in the lab")
	check(game.city_background.PERIODS.size() == 9 and game.city_background.PERIODS[6].ends_with("Og"), "The laboratory includes a full periodic-table layout")
	check(game.has_node("ParkedCybertruck") and game.get_node("ParkedCybertruck").position.x > 4650, "A parked Cybertruck sits beyond the lab in the loading bay")
	check(game.level_gaps().is_empty(), "The harmless lab has a continuous floor")
	player.set_physics_process(false)
	var target = scientists[0]
	player.position = target.position
	player.velocity = Vector2.ZERO
	player.invulnerable = 0
	for index in range(1, 9):
		game.select_ai_mode(index)
		game.select_defense_mode(3)
		game.set_volt_preprocessing(true)
		player.position = target.position
		await frames(4)
	check(player.health == 5 and target.contact_damage == 0 and target.behavior.mode == 0 and not target.volt_pending and not target.live_pending and target.ranged_attack == null, "Even saved hardware and defense choices cannot make scientists attack or request hardware")
	game.select_ai_mode(0)
	game.select_defense_mode(1)
	game.set_volt_preprocessing(false)
	player.position = Vector2(100, 529)
	var start_x: float = target.position.x
	var seen := {}
	for i in range(150):
		await physics_frame
		seen[target.sprite.frame] = true
	check(seen.size() == 4 and absf(target.position.x - start_x) > 10, "Scientists wander through four walk poses")
	check(game.money_dropped > 0 and game.money_collected == 0 and not get_nodes_in_group("lab_cash").is_empty(), "Scientists drop visible cash, held for the exit")
	var cash = get_nodes_in_group("lab_cash")[0]
	player.position = cash.position
	await frames(3)
	check(game.money_collected == 0 and is_instance_valid(cash), "Walking over cash does not bank it before the exit")
	var before_pause: int = game.money_dropped
	var timer: float = target.drop_timer
	game.toggle_pause()
	await settle()
	check(game.money_dropped == before_pause and target.drop_timer == timer, "Pause freezes cash drops")
	game.toggle_pause()
	player.position = Vector2(game.level_exit_x() + 20, 529)
	await frames(3)
	check(not game.ended and game.money_collected == 0, "The exit waits until the lab is cleared")
	player.position = Vector2(100, 529)
	for scientist in scientists:
		scientist.set_physics_process(false)
	# Verify actual melee and shotgun paths, including drop-on-defeat.
	target.position = Vector2(175, 521)
	player.facing = 1
	player.set_physics_process(true)
	await frames(12) # Let the pause menu's input guard expire before attacking.
	Input.action_press("attack")
	await frames(4)
	Input.action_release("attack")
	check(game.kills == 1 and not is_instance_valid(target) and player.health == 5, "Melee defeats a scientist without return damage")
	await frames(12) # Let the punch finish while player physics still runs.
	player.set_physics_process(false)
	var gun_target = scientists[1]
	gun_target.position = Vector2(220, 521)
	await frames(2)
	player.shotgun.cooldown = 0
	player.shotgun.fire()
	await frames(2)
	check(game.kills == 2 and not is_instance_valid(gun_target), "The shotgun works on scientists and increments the objective once")
	# A living scientist has a finite cash budget, independent of attack timing.
	var saver = scientists[2]
	for i in range(12):
		saver.drop_cash(10)
	var exhausted_total: int = game.money_dropped
	saver.drop_cash(40)
	check(saver.cash_remaining == 0 and game.money_dropped == exhausted_total, "A scientist cannot drop more than the forty-dollar budget")
	player.position = Vector2(460, 529)
	await capture("/tmp/survive-level9-lab.png")
	for scientist in get_nodes_in_group("scientists"):
		scientist.defeat()
	await frames(3)
	check(game.kills == 12 and game.money_dropped == 480 and not game.ended, "Defeating the remaining scientists releases their unspent cash exactly once")
	await frames(45) # Let the cleared lab gate finish opening.
	check(game.exit_is_open() and game.exit_door_collider.disabled, "The lab exit gate opens after clearing the scientists")
	player.position = Vector2(game.level_exit_x() + 15, 529)
	await frames(3)
	check(game.ended and game.money_collected == 480 and game.payout_done and game.message.text.contains("$480"), "Reaching the Cybertruck banks all dropped cash and shows the total")
	game.finish(true)
	await frames(2)
	check(game.money_collected == 480 and get_nodes_in_group("lab_cash").is_empty(), "Repeated finish calls cannot duplicate the payout")
	check(game.next_level_button.text == "CONTINUE — LEVEL 10" and game.next_level_button.has_focus(), "The lab victory focuses Continue to level 10")
	await capture("/tmp/survive-level9-exit.png")
	game.restart()
	await settle()
	game = current_scene
	check(game.money_dropped == 0 and game.money_collected == 0 and not game.payout_done and game.total == 12, "Restart resets cash and the scientist roster")
	game.finish(false)
	check(not game.next_level_button.visible and game.restart_button.has_focus(), "Death screens still focus Restart")
	game.restart()
	await settle()
	current_scene.finish(true)
	current_scene.next_level_button.pressed.emit()
	await settle()
	check(current_scene.scene_file_path == "res://levels/level10.tscn", "Continue from the lab drives Francis home to level 10")
	print("Level 9 / victory menu checks: %d failures" % failures)
	quit(1 if failures else 0)
