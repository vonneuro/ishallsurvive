extends SceneTree
# Requires the local VOLT service. Verify displacement, not only returned commands.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func run() -> void:
	for scene in ["res://main.tscn", "res://levels/level2.tscn"]:
		var game = load(scene).instantiate()
		root.add_child(game)
		current_scene = game
		game.select_ai_mode(5)
		var enemies := get_nodes_in_group("enemies")
		var ranges := []
		for enemy in enemies:
			enemy.behavior.random_seed = 42
			enemy.decisions.set_config(enemy.behavior)
			ranges.append(Vector2(enemy.position.x, enemy.position.x))
		for frame in range(300):
			await physics_frame
			for i in range(enemies.size()):
				ranges[i].x = minf(ranges[i].x, enemies[i].position.x)
				ranges[i].y = maxf(ranges[i].y, enemies[i].position.x)
		for i in range(enemies.size()):
			check(enemies[i].decisions.pbit_samples >= 3 and ranges[i].y - ranges[i].x > 50,
				"%s enemy %d receives fresh samples and physically moves >50 px" % [scene, i])
			check(enemies[i].behavior_label.text.contains("px/s"), "Label reports measured movement")
		game.queue_free()
		await process_frame
	print("P-bit motion checks: %d failures" % failures)
	quit(1 if failures else 0)
