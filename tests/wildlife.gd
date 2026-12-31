extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func settle() -> void:
	for i in range(5):
		await process_frame

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-" + name + ".png")

func run() -> void:
	change_scene_to_file("res://levels/level3.tscn")
	await settle()
	current_scene.select_ai_mode(2)
	current_scene.finish(true)
	current_scene.next_level_button.pressed.emit()
	await settle()
	check(current_scene.level_id() == 4 and current_scene.total == 8 and current_scene.player.powered_up, "Level 3 leads to eight radioactive deer in Level 4")
	for number in [4, 5]:
		var game = current_scene
		game.player.set_physics_process(false)
		var enemies := get_nodes_in_group("enemies")
		for enemy in enemies:
			enemy.set_physics_process(false)
		check(game.ai_selector.selected == 2, "Level %d retains the selected enemy AI" % number)
		var types := {}
		for enemy in enemies:
			types[enemy.enemy_name] = types.get(enemy.enemy_name, 0) + 1
		if number == 4:
			check(types == {"Radioactive deer": 8}, "Level 4 contains only radioactive deer")
		else:
			check(types == {"Deer": 4, "DeerMan": 4, "Manager": 4}, "Level 5 mixes four of each enemy type")
		var tested := {}
		for enemy in enemies:
			if tested.has(enemy.enemy_name):
				continue
			tested[enemy.enemy_name] = true
			var expected: int = {"Radioactive deer": 2, "Deer": 1, "DeerMan": 3, "Manager": 1}[enemy.enemy_name]
			check(enemy.contact_damage == expected and enemy.combat_label.text.contains("HIT %d HP" % expected), "%s label states its actual contact damage" % enemy.enemy_name)
			# Exercise the real collision handler, not just Player.hurt().
			enemy.position = Vector2(550, 550 - enemy.body_size.y / 2)
			enemy.behavior.speed = 0
			game.player.position = enemy.position + Vector2(-8, 0)
			game.player.velocity = Vector2.ZERO
			game.player.health = 5
			game.player.invulnerable = 0
			game.player.active = true
			enemy._physics_process(.016)
			check(game.player.health == 5 - expected and game.player.velocity.x == -enemy.contact_knockback, "%s applies %d damage and its own knockback" % [enemy.enemy_name, expected])
			enemy._physics_process(.016)
			check(game.player.health == 5 - expected, "Invulnerability prevents repeated %s damage" % enemy.enemy_name)
			var remaining: int = enemy.health
			game.player.position = enemy.position + Vector2(0, -enemy.body_size.y / 2 - 16)
			game.player.velocity = Vector2(0, 350)
			enemy._physics_process(.016)
			check(enemy.health == remaining - 1 and game.player.velocity.y == -380 and game.player.health == 5 - expected, "Stomping %s damages the enemy and bounces Francis without contact damage" % enemy.enemy_name)
		# Capture an untouched roster, then test all the new route gaps.
		game.restart()
		await settle()
		game = current_scene
		game.player.invulnerable = 1000
		await frames(30)
		for enemy in get_nodes_in_group("enemies"):
			enemy.set_physics_process(false)
		if number == 5:
			var roster := get_nodes_in_group("enemies")
			for i in range(3):
				roster[i].position = Vector2(390 + i * 240, 550 - roster[i].body_size.y / 2)
		game.player.invulnerable = 0
		await capture("level%d" % number)
		game.player.invulnerable = 1000
		for gap in game.level_gaps():
			game.player.position = Vector2(gap.x - 110, 529)
			game.player.velocity = Vector2.ZERO
			await frames(4)
			Input.action_press("right")
			await frames(8)
			Input.action_press("jump")
			await frames(44)
			Input.action_release("jump")
			Input.action_release("right")
			check(game.player.position.x > gap.y and game.player.position.y < 570 and not game.ended, "Level %d gap %d is traversable" % [number, gap.x])
		game.player.position = Vector2(game.level_exit_x() + 30, 529)
		await frames(2)
		check(not game.ended, "Level %d gate requires clearing every enemy type" % number)
		for enemy in get_nodes_in_group("enemies"):
			enemy.defeat()
		await frames(3)
		check(game.ended and game.kills == game.total, "Level %d counts all defeated enemies" % number)
		if number == 4:
			check(game.next_level_button.visible and game.next_level_button.text == "CONTINUE — LEVEL 5", "Level 4 unlocks Level 5")
			game.next_level_button.pressed.emit()
			await settle()
		else:
			check(game.next_level_button.visible and game.next_level_button.text == "CONTINUE — LEVEL 6", "Level 5 unlocks Level 6")
	# Lethal heavy damage must never show negative health or emit death twice.
	var player = load("res://scripts/player.gd").new()
	root.add_child(player)
	player.set_physics_process(false)
	player.health = 2
	player.hurt(20, 3, 420)
	check(player.health == 0 and not player.active, "Heavy contact damage clamps lethal health to zero")
	player.queue_free()
	print("Wildlife checks: %d failures" % failures)
	quit(1 if failures else 0)
