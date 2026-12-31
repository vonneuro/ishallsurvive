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

func freeze_enemies() -> void:
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
		if enemy.ranged_attack:
			enemy.ranged_attack.set_physics_process(false)

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level7.tscn")
	await settle()
	current_scene.select_ai_mode(2)
	current_scene.finish(true)
	check(current_scene.next_level_button.visible and current_scene.next_level_button.text == "CONTINUE — LEVEL 8", "Depot victory offers level 8")
	current_scene.next_level_button.pressed.emit()
	await settle()
	var game = current_scene
	var player = game.player
	check(game.level_id() == 8 and game.ai_selector.selected == 2, "Level 8 loads through progression and preserves the AI choice")
	freeze_enemies()
	player.invulnerable = 1000
	check(player.has_shotgun and player.powered_up and player.shotgun_shells == 8, "Francis keeps his upgrades and begins with eight shells")
	var guards: Array = []
	var ranged := 0
	for enemy in get_nodes_in_group("enemies"):
		if enemy.enemy_name == "Lab guard":
			guards.append(enemy)
		if enemy.ranged_attack:
			ranged += 1
	check(guards.size() == 6 and ranged == 3 and game.total == 9, "Three city mutants give way to six baton guards")
	var guard = guards[0]
	check(guard.max_health == 3 and guard.contact_damage == 2 and guard.ranged_attack == null and guard.combat_label.text.contains("2 HP"), "Guards clearly show their two-HP contact damage and have three HP")
	check(guard.sprite.hframes == 2 and guard.sprite.vframes == 2 and guard.sprite.texture.resource_path.ends_with("lab-guard-walk.png"), "Guards use the new four-frame sheet")
	var supported := true
	for pickup in get_nodes_in_group("pickups"):
		var found := false
		for surface in game.level_surfaces():
			if absf(pickup.position.y + 24 - surface.position.y) < .1 and pickup.position.x > surface.position.x + 17 and pickup.position.x < surface.end.x - 17:
				found = true
		supported = supported and found
	check(supported and get_nodes_in_group("pickups").size() == 13, "All thirteen supplies sit on solid ground or ledges")
	var start: float = guard.position.x
	player.position = Vector2(start - 120, 529)
	guard.set_physics_process(true)
	var seen: Dictionary = {}
	for i in range(42):
		await physics_frame
		seen[guard.sprite.frame] = true
	check(guard.position.x < start - 45 and seen.size() == 4, "Live pursuit travels and animates all four walk frames")
	var aligned := true
	for frame in range(4):
		guard.sprite.frame = frame
		guard.align_sprite_frame()
		var sole: float = guard.sprite.position.y + (guard.sprite_frame_anchors[frame].y - 313.5) * guard.sprite.scale.y
		aligned = aligned and absf(sole - guard.body_size.y / 2) < .01
	check(aligned, "All guard poses plant their feet at the collision floor")
	player.set_physics_process(false)
	player.position = guard.position
	player.velocity = Vector2.ZERO
	player.invulnerable = 0
	await frames(3)
	check(player.health == 3, "Actual guard contact removes exactly two of Francis's five HP")
	player.invulnerable = 1000
	player.position = guard.position - Vector2(0, 44)
	player.velocity = Vector2(0, 180)
	await frames(2)
	check(guard.health == 2 and player.velocity.y < 0, "A guard can be stomped and bounces Francis")
	freeze_enemies()
	player.position = Vector2(100, 529)
	player.velocity = Vector2.ZERO
	player.set_physics_process(true)
	var shells_before_ledge: int = player.shotgun_shells
	player.position = Vector2(390, 529)
	await frames(5)
	Input.action_press("jump")
	await frames(65)
	Input.action_release("jump")
	check(player.is_on_floor() and absf(player.position.y - 399) < 1 and player.shotgun_shells == shells_before_ledge + 6, "The first supply ledge is reachable and awards six shells")
	player.position = Vector2(455, 399)
	player.velocity = Vector2.ZERO
	await frames(5)
	Input.action_press("right")
	Input.action_press("jump")
	await frames(40)
	Input.action_release("right")
	await frames(30)
	Input.action_release("jump")
	check(player.is_on_floor() and absf(player.position.y - 299) < 1 and player.boost_remaining > 0, "The upper ledge and Neuromorph are reachable")
	player.boost_remaining = 0
	for gap in game.level_gaps():
		player.position = Vector2(gap.x - 110, 529)
		player.velocity = Vector2.ZERO
		await frames(4)
		Input.action_press("right")
		await frames(8)
		Input.action_press("jump")
		await frames(44)
		Input.action_release("jump")
		Input.action_release("right")
		check(player.position.x > gap.y and player.position.y < 570 and not game.ended, "Gap %d can be crossed without a boost" % gap.x)
	if "--capture" in OS.get_cmdline_user_args():
		player.position = Vector2(4080, 529)
		player.velocity = Vector2.ZERO
		await frames(60)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-level8-gate.png")
	player.position = Vector2(game.level_exit_x() - 110, 529)
	player.velocity = Vector2.ZERO
	await frames(4)
	Input.action_press("right")
	await frames(40)
	Input.action_release("right")
	check(player.position.x < game.level_exit_x() - 40 and not game.ended and not game.gate_collider.disabled, "The sealed lab door physically stops Francis while hostiles remain")
	for enemy in get_nodes_in_group("enemies"):
		enemy.defeat()
	await frames(20)
	check(game.gate_open_amount > 0 and game.gate_open_amount < 1 and not game.ended, "Clearing enemies begins a visible door-opening sequence")
	game.toggle_pause()
	var opening: float = game.gate_open_amount
	await settle()
	check(game.gate_open_amount == opening, "Pause freezes the opening sequence")
	game.toggle_pause()
	await frames(90)
	check(game.gate_collider.disabled and not game.ended, "The open door is passable but waits for Francis to enter")
	Input.action_press("right")
	await frames(35)
	Input.action_release("right")
	check(game.ended and not game.player.active and game.next_level_button.visible and game.message.text.contains("Level 9"), "Entering the lab unlocks the playable level 9")
	await settle()
	check(game.message.position.y + game.message.size.y < game.overlay.position.y, "Chapter text stays above the restart and menu buttons")
	if "--capture" in OS.get_cmdline_user_args():
		await frames(30)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-level8-ending.png")
	game.next_level_button.pressed.emit()
	await settle()
	check(current_scene.level_id() == 9 and current_scene.city_background.get_script().resource_path == "res://scripts/lab_interior.gd", "Continue through the lab entrance loads the furnished interior")
	var lab_player = current_scene.player
	await frames(5)
	var entrance_x: float = lab_player.position.x
	Input.action_press("right")
	await frames(30)
	Input.action_release("right")
	check(lab_player.position.x > entrance_x + 80 and not current_scene.ended, "Francis can walk into the lab without a blocking entrance collider")
	change_scene_to_file("res://levels/level8.tscn")
	await settle()
	game = current_scene
	game.restart()
	await settle()
	check(current_scene.level_id() == 8 and current_scene.kills == 0 and current_scene.gate_open_amount == 0 and not current_scene.gate_collider.disabled and current_scene.player.health == 5, "Restart restores the guard roster, health and locked door")
	print("Level 8 checks: %d failures" % failures)
	quit(1 if failures else 0)
