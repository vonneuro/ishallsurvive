extends SceneTree
var failures := 0
func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.get_node("MessengerConnection").live_via_messenger = false
	root.get_node("BackgroundMusic").set_music_enabled(false)
	var game = load("res://levels/level0.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.select_fixture(2)
	for node in [game, game.player, game.scientist, game.manager]: node.set_physics_process(false)
	await game.start_test()
	check(game.feedback_on and game.scientist.reservoir_enabled and game.manager.reservoir_enabled, "Both measured reservoir controllers connected")
	if not game.feedback_on:
		print(game.bench_status.text)
		quit(1)
		return
	for side in [-1.0, 1.0]:
		game.scientist.position.x = 1000
		game.manager.position.x = 1000
		game.player.position.x = 1000 + 450*side
		await game.request_step()
		game.pending = true
		game._physics_process(.001)
		for follower in [game.scientist, game.manager]: follower._physics_process(.016)
		check(game.scientist.velocity.x*side > 0, "CH2 memristor moves scientist toward Francis")
		check(game.manager.velocity.x*side > 0, "CH1 RC moves manager toward Francis")
		check(game.response_label.text.contains("both measured"), "Display identifies both physical readouts")
		game.pending = false
	game.last_sample = -INF
	game.pending = true
	game._physics_process(.001)
	for follower in [game.scientist, game.manager]: follower._physics_process(.016)
	check(game.scientist.velocity.x == 0 and game.manager.velocity.x == 0, "Both followers stop on stale feedback")
	await game.stop_test()
	check(game.token.is_empty(), "Shared hardware session released")
	quit(1 if failures else 0)
