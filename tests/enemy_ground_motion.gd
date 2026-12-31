extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func run() -> void:
	for scene in ["res://main.tscn", "res://levels/level2.tscn"]:
		var game = load(scene).instantiate()
		root.add_child(game)
		current_scene = game
		game.select_ai_mode(2)
		game.player.set_physics_process(false)
		game.player.invulnerable = 1000
		var enemy = get_nodes_in_group("enemies")[0]
		for other in get_nodes_in_group("enemies"):
			if other != enemy:
				other.queue_free()
		var old_left: float = enemy.left
		game.player.position = Vector2(old_left - 160, 529)
		var wall_contacts := 0
		for i in range(150):
			await physics_frame
			if enemy.is_on_wall():
				wall_contacts += 1
		print("Ground pursuit: level=", game.level_id(), " x=", enemy.position.x, " old patrol left=", old_left, " walls=", wall_contacts, " status=", enemy.decisions.status)
		check(enemy.position.x < old_left - 80, "Enemy follows Francis along connected ground beneath raised platforms in " + scene)
		check(wall_contacts == 0, "Raised platforms do not block horizontal ground movement")
		var bounds: Vector2 = enemy.movement_bounds()
		enemy.position = Vector2(bounds.y - .5, 524)
		enemy.velocity = Vector2.ZERO
		game.player.position = Vector2(bounds.y + 120, 529)
		for i in range(10):
			await physics_frame
		var stopped_x: float = enemy.position.x
		var stable := true
		for i in range(40):
			await physics_frame
			stable = stable and absf(enemy.position.x - stopped_x) < .1 and enemy.velocity.x == 0
		check(stable and enemy.is_on_floor() and enemy.decisions.status.contains("LEDGE"), "Pursuit stops steadily at the real gap without shaking or falling")
		game.player.position = Vector2(enemy.position.x - 140, 529)
		for i in range(45):
			await physics_frame
		check(enemy.position.x < stopped_x - 40, "Enemy leaves the ledge when Francis returns to reachable ground")
		for mode in [0, 4]:
			enemy.set_ai_mode(mode)
			check(enemy.movement_bounds() == Vector2(enemy.left, enemy.right), "Patrol mode %d retains its original route" % mode)
		game.queue_free()
		await process_frame
	print("Enemy ground motion checks: %d failures" % failures)
	quit(1 if failures else 0)
