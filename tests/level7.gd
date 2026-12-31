extends SceneTree
const Projectile = preload("res://scripts/enemy_projectile.gd")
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
	for i in range(6):
		await process_frame

func freeze_enemies() -> void:
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
		if enemy.ranged_attack:
			enemy.ranged_attack.set_physics_process(false)

func projectile(game: Node, kind: String, start: Vector2, velocity: Vector2) -> Node2D:
	var shot := Projectile.new()
	shot.kind = kind
	shot.player = game.player
	shot.position = start
	shot.velocity = velocity
	game.add_child(shot)
	return shot

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level6.tscn")
	await settle()
	check(current_scene.player.shotgun_shells == -1 and get_nodes_in_group("pickups").is_empty(), "Level 6 retains unlimited ammo and its existing route")
	current_scene.select_ai_mode(2)
	current_scene.finish(true)
	check(current_scene.next_level_button.visible, "Level 6 exposes the Level 7 button")
	current_scene.next_level_button.pressed.emit()
	await settle()
	var game = current_scene
	var player = game.player
	check(game.level_id() == 7 and player.shotgun_shells == 8 and player.has_shotgun and game.ai_selector.selected == 2, "Level 7 loads with eight shells and the selected AI mode")
	freeze_enemies()
	player.invulnerable = 1000
	var roster := {}
	for enemy in get_nodes_in_group("enemies"):
		roster[enemy.ranged_attack_kind] = roster.get(enemy.ranged_attack_kind, 0) + 1
	check(roster == {"paper": 8, "spit": 4}, "Eight managers throw paper and four DeerMen spit")
	check(get_nodes_in_group("pickups").size() == 20, "Supplies populate ground and both platform tiers")
	var grounded := true
	for pickup in get_nodes_in_group("pickups"):
		var supported := false
		for surface in game.level_surfaces():
			if absf(pickup.position.y + 24 - surface.position.y) < .1 and pickup.position.x > surface.position.x + 17 and pickup.position.x < surface.end.x - 17:
				supported = true
		grounded = grounded and supported
	check(grounded, "Every pickup sits above a solid landing surface, away from gaps")
	player.position = Vector2(210, 529)
	await frames(5)
	check(player.boost_remaining > 7 and get_nodes_in_group("pickups").size() == 19, "Touching a ground neuromorph collects it once")
	Input.action_press("right")
	await frames(18)
	Input.action_release("right")
	check(absf(player.velocity.x - 285 * 1.12 * 1.35) < 1, "The boost increases actual running speed by 35 percent")
	player.boost_remaining = .04
	await frames(5)
	check(player.boost_remaining == 0 and is_equal_approx(player.current_speed(), 285 * 1.12), "Speed returns to the permanent upgrade after boost expiry")
	player.position = Vector2(290, 529)
	player.velocity = Vector2.ZERO
	await frames(5)
	check(player.shotgun_shells == 14, "Ground ammo adds six shells exactly once")
	player.position = Vector2(390, 529)
	player.velocity = Vector2.ZERO
	await frames(5)
	Input.action_press("jump")
	await frames(65)
	Input.action_release("jump")
	check(player.is_on_floor() and absf(player.position.y - 399) < 1 and player.shotgun_shells == 20, "Jumping through the first ledge collects its ammo and lands safely")
	player.position = Vector2(455, 399)
	player.velocity = Vector2.ZERO
	await frames(5)
	Input.action_press("right")
	Input.action_press("jump")
	await frames(40)
	Input.action_release("right")
	await frames(30)
	Input.action_release("jump")
	check(player.is_on_floor() and absf(player.position.y - 299) < 1 and player.boost_remaining > 0, "The upper neuromorph is reachable from the first ledge")
	var boost: float = player.boost_remaining
	game.toggle_pause()
	await settle()
	check(player.boost_remaining == boost and not player.shotgun.fire() and not player.collect_pickup("shells"), "Pause freezes boost and blocks shooting and collection")
	game.toggle_pause()
	player.set_physics_process(false)
	player.position = Vector2(885, 529)
	player.shotgun_shells = 36
	await frames(5)
	var full_count := get_nodes_in_group("pickups").size()
	player.shotgun.cooldown = 0
	check(player.shotgun.fire() and player.shotgun_shells == 35, "One blast consumes one shell, rather than one per pellet")
	await frames(5)
	check(player.shotgun_shells == 36 and get_nodes_in_group("pickups").size() == full_count - 1, "A pack remains at full capacity and can refill Francis while he still overlaps it")
	player.shotgun_shells = 1
	player.shotgun.cooldown = 0
	check(player.shotgun.fire() and player.shotgun_shells == 0 and not player.shotgun.fire(), "Last shell fires once; recovery cannot consume another shell")
	player.shotgun.cooldown = 0
	check(not player.shotgun.fire() and player.shotgun.cooldown == 0, "Empty shotgun rejects firing without starting recovery")
	await frames(2)
	game.hud.refresh()
	check(game.hud.ammo_note.text.contains("EMPTY") and game.hud.ammo_value.text.contains("0 / 36") and game.hud.ammo_bar.value == 0, "HUD explains empty ammo and the available melee attack")
	# Isolate live projectiles from contact damage and automatic attacks.
	player.position = Vector2(200, 529)
	player.health = 5
	player.invulnerable = 0
	projectile(game, "paper", Vector2(300, 520), Vector2(-600, 0))
	await frames(16)
	check(player.health == 4, "A paper projectile applies one HP damage")
	projectile(game, "spit", Vector2(300, 520), Vector2(-600, 0))
	await frames(16)
	check(player.health == 4, "Existing invulnerability prevents stacked projectile damage")
	player.invulnerable = 0
	projectile(game, "spit", Vector2(300, 520), Vector2(-600, 0))
	await frames(16)
	check(player.health == 3, "A spit projectile applies one HP without hidden damage over time")
	var wall := StaticBody2D.new()
	wall.position = Vector2(245, 510)
	var collider := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(6, 600)
	collider.shape = rectangle
	wall.add_child(collider)
	game.add_child(wall)
	await frames(2)
	player.invulnerable = 0
	projectile(game, "paper", Vector2(300, 520), Vector2(-12000, 0))
	await frames(15)
	check(player.health == 3, "Swept collision stops even a fast shot at a thin wall")
	var manager = get_nodes_in_group("enemies")[0]
	player.velocity = Vector2.ZERO
	manager.position = Vector2(500, 524)
	var attack = manager.ranged_attack
	attack.cooldown = 0
	attack.set_physics_process(true)
	await frames(4)
	check(attack.windup == 0, "Terrain blocks the enemy's line of sight")
	wall.queue_free()
	await frames(20)
	check(attack.windup > 0 and attack.cue.visible and get_nodes_in_group("enemy_projectiles").is_empty(), "An unobstructed enemy warns before releasing a projectile")
	var windup: float = attack.windup
	paused = true
	await settle()
	check(attack.windup == windup, "Pause freezes the enemy's warning timer")
	paused = false
	manager.hit_invulnerability = .24
	await frames(3)
	check(attack.windup == 0 and not attack.cue.visible, "Hitting a manager interrupts its wind-up")
	manager.hit_invulnerability = 0
	attack.cooldown = 0
	await frames(3)
	player.position.y = 300
	await frames(45)
	check(get_nodes_in_group("enemy_projectiles").size() == 1 and attack.cooldown > 2, "A throw uses the warned aim and then enters recovery")
	await frames(60)
	check(player.health == 3, "Moving away from the warned aim dodges the shot")
	attack.set_physics_process(false)
	for shot in get_nodes_in_group("enemy_projectiles"):
		shot.queue_free()
	var expiring := projectile(game, "spit", Vector2(100, 200), Vector2(1, 0))
	expiring.age = 2.99
	await frames(4)
	check(not is_instance_valid(expiring), "Missed projectiles expire instead of accumulating")
	player.active = false
	var stopped := projectile(game, "paper", Vector2(100, 200), Vector2(1, 0))
	await frames(3)
	check(not is_instance_valid(stopped) and not player.collect_pickup("neuromorph"), "Death or victory clears projectiles and prevents collection")
	player.active = true
	player.invulnerable = 1000
	player.set_physics_process(true)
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
		check(player.position.x > gap.y and player.position.y < 570 and not game.ended, "Gap %d is traversable without a temporary boost" % gap.x)
	player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(3)
	check(not game.ended, "The depot exit stays locked while enemies remain")
	for enemy in get_nodes_in_group("enemies"):
		enemy.defeat()
	await frames(45)
	player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(3)
	check(game.ended and game.next_level_button.visible and game.message.text.contains("FALLOUT DEPOT"), "Clearing the depot unlocks level 8")
	game.restart()
	await settle()
	game = current_scene
	freeze_enemies()
	check(game.player.shotgun_shells == 8 and game.player.boost_remaining == 0 and get_nodes_in_group("pickups").size() == 20 and get_nodes_in_group("enemy_projectiles").is_empty(), "Restart restores supplies and clears temporary combat state")
	if "--capture" in OS.get_cmdline_user_args():
		game.player.position = Vector2(130, 529)
		game.player.invulnerable = 1000
		var preview_manager = get_nodes_in_group("enemies")[0]
		preview_manager.ranged_attack.windup = .25
		preview_manager.ranged_attack.target_point = game.player.position
		preview_manager.ranged_attack.cue.show()
		preview_manager.ranged_attack.queue_redraw()
		var paper := projectile(game, "paper", Vector2(450, 510), Vector2(-310, 0))
		paper.set_physics_process(false)
		var spit := projectile(game, "spit", Vector2(810, 495), Vector2(-250, 0))
		spit.set_physics_process(false)
		await frames(30)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-level7.png")
	print("Level 7 / pickups / ranged combat checks: %d failures" % failures)
	quit(1 if failures else 0)
