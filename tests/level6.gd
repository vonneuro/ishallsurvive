extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func settle() -> void:
	for i in range(5):
		await process_frame

func run() -> void:
	change_scene_to_file("res://levels/level5.tscn")
	await settle()
	check(not current_scene.player.has_shotgun, "Earlier levels keep melee-only combat")
	var earlier_deerman = get_nodes_in_group("enemies")[1]
	check(earlier_deerman.sprite.hframes == 2 and earlier_deerman.sprite.vframes == 2 and earlier_deerman.sprite.texture.resource_path.ends_with("deerman-animated.png"), "Level 5 also uses the upgraded four-frame DeerMan")
	current_scene.select_ai_mode(2)
	current_scene.finish(true)
	current_scene.next_level_button.pressed.emit()
	await settle()
	check(current_scene.scene_file_path == "res://levels/level6_story.tscn", "Level 5 opens the supply-cache story")
	current_scene.finish_story()
	await settle()
	var game = current_scene
	var player = game.player
	check(game.level_id() == 6 and player.has_shotgun and player.powered_up and game.ai_selector.selected == 2, "Level 5 leads to Level 6 with shotgun, upgrade and AI preference")
	check(player.shotgun_shells == 36, "The newly discovered shotgun starts level 6 with 36 finite shells")
	player.shotgun_shells = 35
	check(player.collect_pickup("shells") and player.shotgun_shells == 36, "Shell pickups cap level 6 ammunition at 36")
	check(not player.collect_pickup("shells"), "A full level 6 shotgun cannot take another shell pack")
	player.shotgun_shells = 0
	check(not player.shotgun.fire() and player.shotgun_shells == 0, "An empty level 6 shotgun cannot fire")
	player.shotgun_shells = 36
	var enemies := get_nodes_in_group("enemies")
	var types := {}
	for enemy in enemies:
		types[enemy.enemy_name] = types.get(enemy.enemy_name, 0) + 1
		enemy.set_physics_process(false)
	check(types == {"DeerMan": 12, "Deer": 6}, "Level 6 contains twelve DeerMen and six ordinary deer")
	player.set_physics_process(false)
	player.invulnerable = 1000
	player.position = Vector2(600, 529)
	var target = enemies[0]
	target.position = Vector2(250, 512)
	target.set_physics_process(true)
	var seen := {}
	for i in range(100):
		await physics_frame
		seen[target.sprite.frame] = true
	check(seen.size() == 4 and target.position.x > 390 and target.is_on_floor(), "DeerMan walks through all four poses underneath the low platform")
	check(target.sprite.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "Detailed DeerMan art uses smooth filtering")
	player.position.x = 150
	await frames(10)
	check(target.sprite.flip_h, "DeerMan turns its animated artwork toward Francis")
	target.behavior.speed = 0
	await frames(4)
	check(target.sprite.frame == 0, "A stationary DeerMan stops stepping")
	target.behavior.speed = 95
	for mode in range(1, 8):
		game.select_ai_mode(mode)
		check(target.contact_damage == 3 and target.health == 3 and target.sprite.hframes == 2, "AI option %d preserves DeerMan combat and art" % mode)
	game.select_ai_mode(2)
	for enemy in enemies:
		enemy.set_physics_process(false)
		enemy.position.y = -2000
	player.position = Vector2(200, 529)
	player.facing = 1
	var gun = player.shotgun
	var shells_before: int = player.shotgun_shells
	target.max_health = 20
	# Nearest surface distances: 91, 181, 301 and 401 pixels.
	for sample in [Vector2(310, 3), Vector2(400, 2), Vector2(520, 1), Vector2(620, 0), Vector2(100, 0)]:
		target.position = Vector2(sample.x, 512)
		target.health = 20
		target.hit_invulnerability = 0
		gun.cooldown = 0
		await frames(2)
		check(gun.fire() and target.health == 20 - int(sample.y), "Shotgun at target X=%d applies %d damage (range / facing)" % [sample.x, sample.y])
		check(not gun.fire(), "Shotgun cannot fire twice during recovery")
	player.position.x = 600
	check(player.shotgun_shells == shells_before - 5, "Each successful level 6 blast consumes one shell")
	player.facing = -1
	target.position = Vector2(490, 512)
	target.health = 20
	target.hit_invulnerability = 0
	gun.cooldown = 0
	await frames(2)
	check(gun.fire() and target.health == 17, "Shotgun fires left and aggregates pellets into one damage event")
	player.position.x = 200
	player.facing = 1
	target.position = Vector2(310, 512)
	target.health = 20
	target.hit_invulnerability = 0
	gun.cooldown = 0
	var wall := StaticBody2D.new()
	wall.position = Vector2(224, 490)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(10, 180)
	shape.shape = rectangle
	wall.add_child(shape)
	game.add_child(wall)
	await frames(2)
	check(gun.fire() and target.health == 20, "A wall inside the barrel length blocks every pellet")
	wall.queue_free()
	var shield = enemies[1]
	shield.position = Vector2(310, 512)
	shield.health = 20
	shield.max_health = 20
	target.position.x = 420
	gun.cooldown = 0
	await frames(2)
	check(gun.fire() and shield.health == 17 and target.health == 20, "Pellets stop at the first enemy and do not hit through it")
	shield.position.y = -2000
	target.position = Vector2(310, 512)
	target.health = 20
	target.hit_invulnerability = 0
	gun.cooldown = 0
	player.set_physics_process(true)
	Input.action_press("shoot")
	await frames(3)
	Input.action_release("shoot")
	check(target.health == 17, "The shoot input fires the equipped shotgun")
	await frames(55)
	check(target.health == 17 and gun.cooldown == 0, "One press fires once and recovery expires normally")
	target.position.x = 250
	target.hit_invulnerability = 0
	Input.action_press("attack")
	await frames(4)
	Input.action_release("attack")
	check(target.health == 16, "Melee remains available alongside the shotgun")
	check(not gun.fire() and gun.melee_stow > .8 and gun.z_index < 0, "Melee pulls the shotgun back behind Francis and blocks firing during the punch")
	await frames(12)
	player.set_physics_process(false)
	gun.cooldown = .5
	paused = true
	await settle()
	check(gun.cooldown == .5 and not gun.fire(), "Pause freezes recovery and blocks shooting")
	paused = false
	gun.cooldown = 0
	player.active = false
	check(not gun.fire(), "Francis cannot shoot after death or victory")
	player.active = true
	# A close full blast defeats a normal DeerMan and counts it exactly once.
	target.position.x = 310
	target.health = 3
	target.hit_invulnerability = 0
	await frames(2)
	gun.fire()
	check(target.dead and game.kills == 1 and not gun.fire(), "Close shotgun blast defeats a three-health DeerMan once")
	await frames(2)
	player.set_physics_process(true)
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
		check(player.position.x > gap.y and player.position.y < 570 and not game.ended, "Level 6 gap %d is traversable" % gap.x)
	player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(2)
	check(not game.ended, "Level 6 exit requires defeating the whole herd")
	for enemy in get_nodes_in_group("enemies"):
		enemy.defeat()
	await frames(45)
	player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(3)
	check(game.ended and game.kills == 18 and game.next_level_button.visible and game.message.text.begins_with("THE HERD IS SILENT"), "Clearing Level 6 opens the Fallout Depot")
	game.restart()
	await settle()
	game = current_scene
	check(game.level_id() == 6 and game.player.has_shotgun and game.player.shotgun.cooldown == 0 and game.kills == 0, "Restart restores the shotgun and the full Level 6 roster")
	check(game.player.shotgun_shells == 36, "Restart restores level 6's finite 36-shell supply")
	if "--capture" in OS.get_cmdline_user_args():
		game.player.invulnerable = 0
		game.player.position = Vector2(240, 529)
		game.player.facing = 1
		for enemy in get_nodes_in_group("enemies"):
			enemy.set_physics_process(false)
		await frames(30)
		game.player.shotgun.fire()
		game.player.shotgun.set_physics_process(false)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-level6.png")
	print("Level 6 / shotgun checks: %d failures" % failures)
	quit(1 if failures else 0)
