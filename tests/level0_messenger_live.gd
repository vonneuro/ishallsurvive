extends SceneTree
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok: failures += 1

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func run() -> void:
	var directory := OS.get_environment("MESSENGER_TEST_DIR")
	if directory.is_empty() or OS.get_environment("MESSENGER_CHECK_PASSWORD").is_empty():
		print("Set MESSENGER_TEST_DIR and MESSENGER_CHECK_PASSWORD; this test drives the wired circuits.")
		quit(1)
		return
	root.get_node("BackgroundMusic").set_music_enabled(false)
	var connection = root.get_node("MessengerConnection")
	connection.settings_path = directory + "/live-test.cfg"
	connection.open_settings()
	connection.url_field.text = "http://127.0.0.1:8765"
	connection.user_field.text = "demo"
	connection.password_field.text = OS.get_environment("MESSENGER_CHECK_PASSWORD")
	await connection.sign_in()
	check(connection.connected, "Game signs in to Messenger")
	if not connection.connected:
		print(connection.status_label.text)
		quit(1)
		return
	connection.live_via_messenger = true
	connection.node_selector.select(0)
	connection.dialog.hide()
	var game = load("res://levels/level0.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.select_fixture(2)
	for node in [game, game.player, game.scientist, game.manager]: node.set_physics_process(false)
	await game.start_test()
	check(game.feedback_on and game.session_via_messenger, "Both fixtures claimed through authenticated Messenger")
	if game.feedback_on:
		game.player.position.x = 900
		var fast_before_rc := 0
		var fast_seen: Dictionary = {}
		var first_fast_ms := -1
		var first_rc_ms := -1
		var began := Time.get_ticks_msec()
		for attempt in range(150):
			await game.request_step()
			if not game.feedback_on:
				print("STREAM STOPPED: ",game.bench_status.text)
				break
			if game.mem_frame_id > 0 and first_fast_ms < 0: first_fast_ms = Time.get_ticks_msec()-began
			if game.rc_frame_id < 0 and game.mem_frame_id > 0:
				fast_seen[game.mem_frame_id] = true
				fast_before_rc = fast_seen.size()
			if game.rc_frame_id > 0:
				first_rc_ms = Time.get_ticks_msec()-began
				break
			await create_timer(.02).timeout
		check(first_fast_ms >= 0 and first_rc_ms > first_fast_ms, "Fast response arrives before the RC window completes")
		check(fast_before_rc >= 2, "Multiple memristor responses arrive while first RC window is still pending")
		print("First mem response ms: ",first_fast_ms,"; first RC response ms: ",first_rc_ms,"; fast frames before RC: ",fast_before_rc)
		check(not game.response_plot.shared_rc_trace.is_empty() and not game.response_plot.mem_i.is_empty(), "Both measured response plots remain visible")
		check(game.response_label.text.contains("60 ms") and game.response_label.text.contains("1 s"), "Display identifies independent windows and usage")
		game.rc_channel_toggle.button_pressed = false
		var previous_mem: int = game.mem_frame_id
		var previous_rc: int = game.rc_frame_id
		for attempt in range(20):
			await game.request_step()
			if game.mem_frame_id >= previous_mem+2: break
			await create_timer(.02).timeout
		check(game.mem_frame_id >= previous_mem+2 and game.rc_frame_id == previous_rc, "Memristor continues updating with RC channel disabled")
		await game.stop_test()
		check(game.token.is_empty(), "Messenger releases the hardware lease")
	else: print(game.bench_status.text)
	connection.sign_out()
	DirAccess.remove_absolute(connection.settings_path)
	quit(1 if failures else 0)
