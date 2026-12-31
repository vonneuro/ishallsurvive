extends SceneTree
var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func frames(count: int = 6) -> void:
	for i in range(6):
		await process_frame
	for i in range(count):
		await physics_frame

func capture(path: String, viewport: Viewport = root) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		viewport.get_texture().get_image().save_png(path)

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level6_story.tscn")
	await frames()
	var story = current_scene
	story.autoplay.button_pressed = false
	story.elapsed = 2
	await frames()
	check(story.actor.texture == story.PlayerArt.WALK and story.actor.frame < 6, "Francis walks toward the supply cache")
	await capture("/tmp/survive-cache-discovery.png")
	story.show_page(1)
	await frames()
	await capture("/tmp/survive-cache-shotgun.png")
	story.show_page(2)
	await frames()
	check(story.caption.text.contains("implant is already alive"), "The new Neuromorph supply preserves the earlier implant story")
	await capture("/tmp/survive-cache-neuromorphs.png")
	story.finish_story()
	await frames()
	check(current_scene.level_id() == 6 and current_scene.player.has_shotgun, "Skip/finish enters level 6 with the shotgun")
	var levels := [] if "--art-only" in OS.get_cmdline_user_args() else range(1, 10)
	for level in levels:
		change_scene_to_file("res://main.tscn" if level == 1 else "res://levels/level%d.tscn" % level)
		await frames()
		var game = current_scene
		if level <= 7:
			var background = game.city_background
			var wall: Rect2 = background.facades[background.exit_facade]
			check(is_equal_approx(wall.position.x + 177, game.level_exit_x()) and wall.end.y == 550, "Level %d exit is aligned with its building entrance and floor" % level)
		game.player.set_physics_process(false)
		for enemy in get_nodes_in_group("enemies"):
			enemy.set_physics_process(false)
		check(not game.exit_is_open(), "Level %d starts with a closed gate" % level)
		game.player.position = Vector2(game.level_exit_x() - 40, 529)
		await capture("/tmp/survive-gate-%d-closed.png" % level)
		for enemy in get_nodes_in_group("enemies"):
			enemy.defeat()
		await frames(100 if level == 8 else 45)
		check(game.exit_is_open() and not game.ended, "Level %d gate opens and waits for Francis" % level)
		await capture("/tmp/survive-gate-%d-open.png" % level)
		game.player.position = Vector2(game.level_exit_x() + 25, 529)
		await frames()
		check(game.ended and game.next_level_button.visible, "Level %d completes when Francis enters the open gate" % level)
	change_scene_to_file("res://levels/level6.tscn")
	await frames()
	var player = current_scene.player
	player.set_physics_process(false)
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	player.position = Vector2(240, 529)
	player.has_shotgun = false
	player.last_step_distance = 4
	player.velocity.x = 200
	await frames()
	player.update_animation(.016)
	check(player.sprite.texture == player.WALK, "Ground travel uses the new six-frame walking artwork")
	var poses := {}
	for direction in [1.0, -1.0]:
		player.facing = direction
		for i in range(36):
			player.last_step_distance = 4
			player.update_animation(.016)
			poses[player.sprite.frame] = true
			var sole: float = player.sprite.position.y + (player.WALK_FEET[player.sprite.frame] - 256) * player.sprite.scale.y
			if absf(sole - 21) > .01:
				failures += 1
	check(poses.size() == 6, "Both facing directions animate all six walk poses with planted boot baselines")
	player.facing = 1
	var stride: float = player.stride_distance
	player.last_step_distance = 0
	player.update_animation(.016)
	check(player.animation_state == "idle" and player.stride_distance == stride, "Francis stops stepping when there is no ground travel")
	player.has_shotgun = true
	player.update_animation(.016)
	check(player.using_armed_art() and player.muzzle_local().x > 0, "Shotgun ready pose uses two-handed artwork with its muzzle aligned")
	await capture("/tmp/survive-shotgun-hold.png")
	player.attack_time = .14
	player.update_animation(.016)
	await frames(3)
	check(player.shotgun.melee_stow > .9 and player.shotgun.z_index < 0, "Shotgun pulls behind the punching arm")
	await capture("/tmp/survive-shotgun-punch.png")
	var connection = root.get_node("MessengerConnection")
	connection.open_settings()
	await frames()
	check(connection.password_field.secret and connection.dialog.visible, "vonNeuro Messenger configuration opens with a masked password field")
	check(connection.valid_url("https://example.org") and connection.valid_url("http://127.0.0.1:8765") and not connection.valid_url("http://remote.example.org") and not connection.valid_url("https://user:pass@example.org"), "Remote credentials require HTTPS and are excluded from URLs")
	await capture("/tmp/survive-messenger-settings.png", connection.dialog)
	connection.dialog.hide()
	print("Presentation checks: %d failures" % failures)
	quit(1 if failures else 0)
