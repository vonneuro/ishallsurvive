extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func run() -> void:
	change_scene_to_file("res://levels/level6.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	game.player.set_physics_process(false)
	game.player.position = Vector2(100, 200)
	game.player.invulnerable = 1000
	game.select_ai_mode(7)
	game.select_defense_mode(2)
	var enemies := get_nodes_in_group("enemies")
	var trained := 0
	for i in range(600):
		await create_timer(.1).timeout
		trained = 0
		for enemy in enemies:
			if enemy.decisions.spiking.ready and enemy.defense.readout.ready:
				trained += 1
		if trained == enemies.size():
			break
		if i % 100 == 99:
			print("LIVE TRAINING: %d/%d enemies have both devices ready" % [trained, enemies.size()])
	check(trained == 18, "All eighteen Level 6 enemies train both SNN devices in live gameplay")
	var enemy = enemies[0]
	game.select_ai_mode(2)
	enemy.position = Vector2(500, 512)
	game.player.position = Vector2(370, 529)
	game.player.facing = 1
	var guarded := false
	var retreated := false
	for i in range(100):
		await physics_frame
		guarded = guarded or enemy.defense.guarding()
		retreated = retreated or (enemy.defense.guarding() and enemy.get_real_velocity().x > 0)
	check(guarded and retreated, "A trained enemy visibly guards and walks away from a ready weapon")
	var clock_before: float = enemy.defense.clock
	paused = true
	await create_timer(.25, true).timeout
	check(enemy.defense.clock == clock_before, "Pausing freezes defense timing")
	paused = false
	for item in enemies:
		item.set_physics_process(false)
	await create_timer(.6).timeout
	print("Live dual-device checks: %d failures" % failures)
	quit(1 if failures else 0)
