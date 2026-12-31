extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.player.set_physics_process(false)
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	var enemy = get_nodes_in_group("enemies")[0]
	enemy.set_ai_mode(Config.Mode.LIVE_RESERVOIR)
	var readout = enemy.decisions.live_readout
	var player_target: Vector2 = enemy.position + Vector2(150, 0)
	game.player.position = player_target
	for mode in [Config.Mode.RESERVOIR, Config.Mode.SPIKING]:
		enemy.set_live_fallback(mode)
		for i in range(125):
			enemy.decisions.decide(.1, enemy.position, player_target, 0, 10000)
			if mode == Config.Mode.RESERVOIR:
				await enemy.request_reservoir()
			else:
				while enemy.decisions.spiking.fitting:
					enemy.decisions.spiking.advance_training()
				await enemy.request_spiking()
			var model = enemy.decisions.reservoir if mode == Config.Mode.RESERVOIR else enemy.decisions.spiking
			if not model.error.is_empty():
				push_error(model.error)
				break
			if model.ready:
				# A validated model still needs a new inference measurement.
				if mode == Config.Mode.RESERVOIR:
					await enemy.request_reservoir()
				else:
					await enemy.request_spiking()
				break
		# Let the emulator's post-calibration history settle on tracking input.
		for i in range(4):
			enemy.decisions.decide(.1, enemy.position, player_target, 0, 10000)
			if mode == Config.Mode.RESERVOIR:
				await enemy.request_reservoir()
			else:
				await enemy.request_spiking()
		var command: float = enemy.decisions.decide(0, enemy.position, player_target, 0, 10000)
		check(command > 0 and enemy.decisions.status.contains("FALLBACK"), "Chosen %s emulator trains and supplies tracking while hardware is absent" % mode)
		check(enemy.decisions.live_readout == readout and enemy.live_token.is_empty(), "Fallback preserves physical calibration and sends no hardware requests")
	enemy.volt_client.auto_start_emulator = false
	enemy.volt_client.endpoint = "http://127.0.0.1:1/process"
	await enemy.request_spiking()
	enemy.decisions.decide(.6, enemy.position, player_target, 0, 10000)
	check(enemy.decisions.status.contains("WANDER") and not enemy.decisions.spiking.error.is_empty(), "Unavailable emulator falls through to wander with its error retained")
	game.queue_free()
	await process_frame
	print("Live fallback integration: %d failures" % failures)
	quit(1 if failures else 0)
