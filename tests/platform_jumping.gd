extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func jump_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	for scene in ["res://main.tscn", "res://levels/level2.tscn"]:
		var game = load(scene).instantiate()
		root.add_child(game)
		current_scene = game
		for enemy in get_nodes_in_group("enemies"):
			enemy.queue_free() # Isolate platform movement from contact damage.
		var player = game.player
		var ledge: Rect2 = game.level_surfaces()[4 if game.level_id() == 1 else 5]
		for key in [KEY_SPACE, KEY_W, KEY_UP]:
			player.position = Vector2(ledge.get_center().x, 529)
			player.velocity = Vector2.ZERO
			await frames(5)
			jump_key(key, true)
			await frames(4)
			check(player.velocity.y < 0 and not player.is_on_floor(), "%s: %s initiates a jump" % [scene, OS.get_keycode_string(key)])
			await frames(70)
			jump_key(key, false)
			check(player.is_on_floor() and absf(player.position.y + 21 - ledge.position.y) < 1, "%s: jump from below lands on raised platform using %s" % [scene, OS.get_keycode_string(key)])
			await frames(3)
		if game.level_id() == 1:
			# Jump across from the first ledge to the next, higher ledge.
			player.position = Vector2(445, ledge.position.y - 21)
			player.velocity = Vector2.ZERO
			await frames(5)
			Input.action_press("right")
			jump_key(KEY_SPACE, true)
			await frames(42)
			Input.action_release("right")
			await frames(25)
			jump_key(KEY_SPACE, false)
			check(player.is_on_floor() and absf(player.position.y + 21 - 345) < 1, "Francis can jump from the first ledge to the higher ledge")
		game.queue_free()
		await process_frame
	print("Platform jumping checks: %d failures" % failures)
	quit(1 if failures else 0)
