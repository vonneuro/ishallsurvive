extends SceneTree

var game: Node2D
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
	else:
		print("PASS: ", description)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(40)
	check(game.player.is_on_floor() and game.player.sprite.frame in [0, 1], "Player lands and uses idle animation")
	var start_x: float = game.player.position.x
	Input.action_press("right")
	await frames(20)
	Input.action_release("right")
	check(game.player.position.x > start_x + 50 and game.player.animation_state == "walk" and game.player.sprite.texture == game.player.WALK, "Keyboard movement advances player with the new walk animation")
	Input.action_press("jump")
	await frames(5)
	Input.action_release("jump")
	check(game.player.velocity.y < 0 and not game.player.is_on_floor() and game.player.sprite.frame == 6, "Jump lifts player with airborne pose")
	await frames(60)
	var enemy = get_nodes_in_group("enemies")[0]
	game.player.position = enemy.position + Vector2(-60, -6)
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	Input.action_press("attack")
	await frames(3)
	Input.action_release("attack")
	check(game.kills == 1 and game.player.sprite.frame in [7, 8], "Melee attack animates, defeats an enemy, and updates score")
	game.player.hurt(game.player.position.x + 20)
	var health: int = game.player.health
	game.player.hurt(game.player.position.x + 20)
	check(health == 4 and game.player.health == 4, "Damage and invulnerability prevent repeated hits")
	# Use the last manager, away from overhead platforms that stop the bounce.
	var manager = get_nodes_in_group("enemies")[-1]
	game.player.attack_time = 0
	game.player.position = manager.position + Vector2(0, -48)
	game.player.velocity = Vector2(0, 350)
	await frames(4)
	check(game.kills == 2 and game.player.velocity.y < 0, "Stomping the taller manager defeats it and bounces Francis")
	game.player.position = Vector2(3480, 520)
	await frames(3)
	check(not game.ended, "Exit stays locked while enemies remain")
	for remaining in get_nodes_in_group("enemies"):
		remaining.defeat()
	await frames(45)
	game.player.position = Vector2(game.level_exit_x() + 30, 529)
	await frames(3)
	check(game.ended and game.message.text.begins_with("SECTOR CLEARED"), "Clearing enemies unlocks victory at gate")
	check(game.next_level_button.visible, "Level 1 victory exposes the Level 2 transition")
	game.go_to_next_level()
	await process_frame
	await frames(3)
	check(current_scene.has_method("finish_story") and get_nodes_in_group("enemies").is_empty(), "Level 1 leads into the story with no active combat")
	current_scene.finish_story()
	await create_timer(.6).timeout
	game = current_scene
	check(game.level_id() == 2 and game.total == 8, "Level transition loads the distinct eight-manager Level 2")
	check(game.player.powered_up and game.player.position.x == 100, "Level 2 starts Francis powered up at its own spawn")
	check(game.level_width() > 4000 and game.poster_points().size() >= 6, "Level 2 uses its extended route and facade poster placements")
	game.queue_free()
	await process_frame
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(3)
	game.player.position.y = 850
	await frames(3)
	check(game.ended and game.player.health == 0 and game.message.text == game.DEATH_QUOTE, "Falling into a gap ends the run with Francis's farewell")
	check(game.overlay.visible and not game.resume_button.visible, "Restart and menu remain available during the farewell")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-death-quote.png")
	await create_timer(game.DEATH_QUOTE_SECONDS + .2).timeout
	check(game.message.text.begins_with("SIGNAL LOST") and game.message.modulate.a == 1.0, "Farewell fades after five seconds and restores the restart message")
	var restart := InputEventAction.new()
	restart.action = "restart"
	restart.pressed = true
	Input.parse_input_event(restart)
	Input.flush_buffered_events()
	await frames(5)
	game = current_scene
	check(not game.ended and game.player.health == 5 and game.kills == 0, "Restart restores level and health")
	var pause_event := InputEventAction.new()
	pause_event.action = "pause"
	pause_event.pressed = true
	Input.parse_input_event(pause_event.duplicate())
	Input.flush_buffered_events()
	await process_frame
	check(paused, "Pause shortcut pauses world")
	Input.parse_input_event(pause_event.duplicate())
	Input.flush_buffered_events()
	await process_frame
	check(not paused, "Pause shortcut resumes while world is paused")
	print("Gameplay checks complete: %d failures" % failures)
	quit(1 if failures else 0)
