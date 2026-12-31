extends SceneTree
## Level 0's physical test runs on the MUX-RC board (live board service, as the other levels use),
## not on the services of the previous wiring.
var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level0.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	var Config = load("res://scripts/enemy_config.gd")
	check(game.fixture == "board" and game.fixture_selector.selected == game.BOARD_FIXTURE, "The board is the default fixture")
	var channels: Array = game.board_channels()
	check(not channels.is_empty(), "The trained RC-factory model has qualified channels: %s" % str(channels))
	game.start_test()
	check(game.board_on and game.test_button.text == "STOP PHYSICAL TEST", "START PHYSICAL TEST switches to the board")
	check(game.manager.behavior.mode == Config.Mode.RC_FACTORY and game.manager.behavior.nano_spin_index == channels[0],
		"The manager is steered by RC%02d" % channels[0])
	check(game.scientist.behavior.mode == Config.Mode.RC_FACTORY, "The scientist is steered by an RC coprocessor too")
	game.player.set_physics_process(false)
	game.player.position = game.manager.position + Vector2(400, 0)
	await frames(30)
	var status: String = game.manager.response_text
	check(status.begins_with("RC%02d" % channels[0]), "The manager shows its channel and readout: %s" % status)
	check(game.bench_status.text.begins_with("MUX-RC board"), "The panel reports the board: %s" % game.bench_status.text)
	game.stop_test()
	check(not game.board_on and game.manager.behavior.mode == Config.Mode.FOLLOW and game.test_button.text == "START PHYSICAL TEST",
		"STOP returns both followers to software follow")
	print("Level 0 board checks: %d failures" % failures)
	quit(1 if failures else 0)
