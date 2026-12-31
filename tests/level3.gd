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
	change_scene_to_file("res://levels/level2.tscn")
	await settle()
	current_scene.select_ai_mode(2)
	current_scene.finish(true)
	check(current_scene.next_level_button.visible and current_scene.next_level_button.text == "CONTINUE — LEVEL 3", "Level 2 victory exposes Level 3")
	current_scene.next_level_button.pressed.emit()
	await settle()
	var game = current_scene
	game.player.invulnerable = 1000
	await frames(30)
	check(game.level_id() == 3 and game.total == 10 and game.player.powered_up, "Level 3 loads ten managers and keeps the Neuromorph upgrade")
	check(game.ai_selector.selected == 2, "AI selection survives the Level 2 transition")
	var enemies := get_nodes_in_group("enemies")
	for enemy in enemies:
		enemy.set_physics_process(false)
	var senior = enemies[0]
	check(senior.body_size == Vector2(42, 78) and senior.visual_height == 90 and senior.sprite.texture.resource_path.ends_with("senior-manager-walk-v3.tres"), "Senior managers use corrected artwork with the same collision body")
	check(senior.health == 2 and senior.behavior.speed == 112 and senior.behavior.detection_range == 700, "Senior managers are tougher, faster, and detect Francis farther away")
	var assets: Array[String] = []
	for child in game.get_children():
		if child is Sprite2D and child.name.begins_with("FacadePoster_"):
			assets.append(child.texture.resource_path.get_file())
	check(assets.has("poster1.png") and assets.has("poster2.png") and assets.has("poster3.png"), "All three new posters appear on Level 3 walls")
	for mode in range(1, 8):
		game.select_ai_mode(mode)
		check(senior.behavior.mode == mode - 1 and senior.behavior.speed == 112 and senior.health == 2, "AI mode %d preserves the senior manager's difficulty" % (mode - 1))
	game.select_ai_mode(0)
	check(senior.behavior.mode == 1, "Level defaults restores the aggressive tracker preset")
	# Keep the target in reach but leave physics running so hit recovery elapses.
	senior.behavior.speed = 0
	senior.set_physics_process(true)
	game.player.position = Vector2(senior.position.x - 75, 529)
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	Input.action_press("attack")
	await frames(9)
	Input.action_release("attack")
	check(senior.health == 1 and not senior.dead and game.kills == 0, "One whole attack swing damages a senior only once")
	await frames(14)
	Input.action_press("attack")
	await frames(3)
	Input.action_release("attack")
	check(game.kills == 1, "A second separate strike defeats the senior and increments the score once")
	# Stomp on open ground, away from raised ledges.
	var stomp_target = enemies[1]
	stomp_target.position = Vector2(1010, 511)
	game.player.attack_time = 0
	game.player.position = stomp_target.position + Vector2(0, -62)
	game.player.velocity = Vector2(0, 350)
	stomp_target.set_physics_process(true)
	await frames(4)
	check(stomp_target.health == 1 and not stomp_target.dead and game.player.velocity.y < 0, "Stomping the tall manager damages it and safely bounces Francis")
	stomp_target.set_physics_process(false)
	# The new body must still walk below a low ledge.
	var walker = enemies[2]
	walker.set_ai_mode(1)
	walker.position = Vector2(1100, 511)
	game.player.position = Vector2(1340, 529)
	game.player.set_physics_process(false)
	walker.set_physics_process(true)
	var seen := {}
	for i in range(95):
		await physics_frame
		seen[walker.sprite.frame] = true
	check(walker.position.x > 1260 and walker.is_on_floor(), "Tall manager follows Francis beneath the 120 px ledge without sticking")
	check(seen.size() == 6, "The senior manager cycles through all six poses during actual movement")
	walker.behavior.speed = 0
	await frames(2)
	var stopped_frame: int = walker.sprite.frame
	var stopped_distance: float = walker.walk_distance
	await frames(10)
	check(walker.sprite.frame == stopped_frame and walker.walk_distance == stopped_distance, "Stopping holds the current pose without sliding or snapping to frame zero")
	var aligned := true
	for flip in [false, true]:
		walker.sprite.flip_h = flip
		for pose in range(6):
			walker.sprite.frame = pose
			walker.align_sprite_frame()
			var sole: float = walker.sprite.position.y + (walker.sprite_frame_anchors[pose].y - 256) * walker.sprite.scale.y
			var hip: float = walker.sprite.position.x + (walker.sprite_frame_anchors[pose].x - 256) * walker.sprite.scale.x * (-1 if flip else 1)
			aligned = aligned and absf(sole - walker.body_size.y / 2) < .01 and absf(hip) < .01
	check(aligned, "All six poses keep feet on the floor and hips centered in both directions")
	walker.position = Vector2(1100, 220)
	walker.velocity = Vector2.ZERO
	walker.behavior.speed = 112
	await frames(2)
	var airborne_phase: float = walker.walk_distance
	await frames(4)
	check(not walker.is_on_floor() and walker.walk_distance == airborne_phase, "Airborne managers do not pedal through the ground walk cycle")
	walker.set_physics_process(false)
	game.player.set_physics_process(true)
	# Every gap is traversable by the powered-up player's normal jump.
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
		check(game.player.position.x > gap.y and game.player.position.y < 570 and not game.ended, "Francis clears gap %d–%d" % [gap.x, gap.y])
	game.player.position = Vector2(100, 529)
	game.player.velocity = Vector2.ZERO
	if "--capture" in OS.get_cmdline_user_args():
		game.player.invulnerable = 0
		# Bring an undamaged senior into view for the screenshot.
		var visible_enemy = enemies[3]
		visible_enemy.position = Vector2(420, 511)
		await frames(40)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-level3.png")
	game.player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(2)
	check(not game.ended, "Level 3 gate stays locked while senior managers remain")
	for enemy in get_nodes_in_group("enemies"):
		enemy.defeat()
	await frames(45)
	game.player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(3)
	check(game.ended and game.kills == 10 and game.next_level_button.visible and game.next_level_button.text == "CONTINUE — LEVEL 4" and game.message.text.begins_with("BOARDROOM CLEARED"), "Clearing Level 3 unlocks Level 4")
	game.restart()
	await settle()
	check(current_scene.level_id() == 3 and current_scene.kills == 0 and get_nodes_in_group("enemies")[0].health == 2, "Restart restores Level 3 and senior health")
	print("Level 3 checks: %d failures" % failures)
	quit(1 if failures else 0)
