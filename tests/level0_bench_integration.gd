extends SceneTree
## Explicit real-bench test; --physical required. Finite signals, then release.
func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func run() -> void:
	root.get_node("MessengerConnection").live_via_messenger = false
	if not "--physical" in OS.get_cmdline_user_args():
		print("Pass --physical only with RC on W1/CH1 and device 23 pins 6-14 on W2/CH2.")
		quit(1)
		return
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level0.tscn")
	for i in range(6): await process_frame
	var game = current_scene
	game.player.set_physics_process(false)
	game.scientist.behavior.speed = 0
	game.manager.behavior.speed = 0
	game.player.position.x = 1000
	game.scientist.position.x = 450
	game.manager.position.x = 1300
	var status: Dictionary = await game.send({}, "/status", HTTPClient.METHOD_GET)
	print("IDENTITY: ", JSON.stringify(status))
	print("PIN MATCH: ", game.pin_identity_matches(status.get("pins"), game.pins))
	await game.start_test()
	print("START: feedback_on=", game.feedback_on, " status=", game.bench_status.text)
	if not game.feedback_on:
		quit(1)
		return
	await create_timer(1.8).timeout
	print("RESPONSE: ", game.response_label.text)
	print("STATUS: ", game.bench_status.text)
	var accepted: bool = is_finite(game.last_sample)
	await game.stop_test()
	print("STOP: ", game.bench_status.text)
	quit(0 if accepted else 1)
