extends SceneTree
## Script Francis positions while the real learned follower moves in the game.
var game: Node
var records: Array[Dictionary] = []
var rc_mode := false

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i in range(count): await physics_frame

func run() -> void:
	root.get_node("MessengerConnection").live_via_messenger = false
	root.get_node("BackgroundMusic").set_music_enabled(false)
	game = load("res://levels/level0.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	rc_mode = "--rc" in OS.get_cmdline_user_args()
	if rc_mode: game.select_fixture(1)
	var follower = game.manager if rc_mode else game.scientist
	game.set_physics_process(false)
	game.player.set_physics_process(false)
	game.player.position.x = 1000
	follower.position.x = 1000
	await frames(30)
	await game.start_test()
	if not game.feedback_on or (not rc_mode and game.rc_enabled) or not game.use_reservoir:
		push_error("Requires the selected isolated learned fixture bench")
		quit(1)
		return
	var started := Time.get_ticks_msec()
	for index in range(48):
		var offset := 500.0 * sin(float(index) * TAU / 20.0) + 110.0 * sin(float(index) * TAU / 7.0)
		game.player.position.x = clampf(1300.0 + offset, 650, 1950)
		var target: float = clampf((game.player.position.x - follower.position.x)/600, -1, 1)
		var before: float = follower.position.x
		await game.request_step()
		if game.last_sample == -INF:
			await game.stop_test()
			push_error("Physical capture failed during scripted game trajectory")
			quit(1)
			return
		follower.feedback_fresh = true
		await frames(9) # Match the game's ~150 ms interval after each capture.
		var model = game.rc_readout if rc_mode else game.physical_readout
		records.append({"time_s": (Time.get_ticks_msec()-started)/1000.0, "target_motor": target,
			"predicted_motor": model.prediction, "command_motor": model.motor,
			"francis_x": game.player.position.x, "enemy_x": follower.position.x,
			"enemy_x_before_capture": before, "velocity_x": follower.velocity.x})
		if (index+1) % 12 == 0: print("Actual game trajectory: ", index+1, "/48")
	await game.stop_test()
	var square_error := 0.0
	var correct := 0
	var direction_count := 0
	for record in records:
		square_error += pow(clampf(record.predicted_motor, -1, 1)-record.target_motor, 2)
		if absf(record.target_motor) > .1:
			direction_count += 1
			if record.predicted_motor * record.target_motor > 0: correct += 1
	var result := {"records": records, "rmse": sqrt(square_error/records.size()),
		"direction_correct": correct, "direction_count": direction_count,
		"elapsed_s": (Time.get_ticks_msec()-started)/1000.0, "w1_disabled": not rc_mode, "w2_disabled": rc_mode}
	var output_path := "res://../Hardware/rc/led_parallel_rc/2026-10-13/game_trajectory.json" if rc_mode else "res://../Hardware/burnandlearn/23/reservoir_2026-10-13_scope2/game_trajectory.json"
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	print("Actual game RMSE %.4f, directions %d/%d, elapsed %.1f s" % [result.rmse, correct, direction_count, result.elapsed_s])
	quit(0)
