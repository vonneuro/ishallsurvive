extends SceneTree
## Explicit W2/CH2 integration check; requires --memristor-only service.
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
	game.set_physics_process(false)
	game.player.set_physics_process(false)
	game.scientist.set_physics_process(false)
	game.manager.set_physics_process(false)
	check(game.use_reservoir and game.physical_readout.ready, "Level 0 selects the qualified physical readout")
	await game.start_test()
	check(game.feedback_on and not game.rc_enabled, "Real bench connects with W1 disabled")
	if not game.feedback_on:
		print(game.bench_status.text)
		quit(1)
		return
	for side in [-1.0, 1.0]:
		game.scientist.position.x = 1000
		game.player.position.x = 1000 + 450 * side
		await game.request_step()
		game.pending = true
		game._physics_process(.001)
		game.scientist._physics_process(.016)
		check(game.scientist.velocity.x * side > 0, "Measured vector drives actual follower velocity toward the scripted Francis side")
		check(game.response_label.text.contains("24 measured nodes") and game.response_plot.nodes.size() == 24 and not game.response_plot.rc_active, "Display shows learned motor, measured CH2 nodes and no active RC trace")
		game.pending = false
	game.last_sample = -INF
	game.pending = true
	game._physics_process(.001)
	game.scientist._physics_process(.016)
	check(game.scientist.velocity.x == 0, "Stale physical reservoir samples stop the actual follower")
	await game.stop_test()
	check(game.token.is_empty() and not game.scientist.reservoir_enabled, "Stop releases hardware and disables physical control")
	quit(1 if failures else 0)
