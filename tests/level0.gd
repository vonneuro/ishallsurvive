extends SceneTree
var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in range(count): await physics_frame

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://menu.tscn")
	for i in range(6): await process_frame
	current_scene.launch_after_intro = true
	current_scene.cinema.show()
	current_scene.finish_intro()
	for i in range(6): await process_frame
	await frames(5)
	var game = current_scene
	check(game != null and game.level_id() == 0, "Start game enters level 0 after the intro")
	if game == null or not is_instance_valid(game.scientist):
		quit(1)
		return
	check(game.total == 2 and get_nodes_in_group("enemies").size() == 2, "One escaped scientist and one RC manager")
	check(game.pins == [6, 14] and not game.feedback_on and game.token.is_empty() and not game.pending, "Pins 6-14 selected; no physical requests on entry")
	check(game.pin_identity_matches(JSON.parse_string("[6,14]"), [6, 14]), "JSON float pins match the configured integer terminals")
	check(not game.pin_identity_matches([6.5, 14], [6, 14]) and not game.pin_identity_matches([5, 13], [6, 14]) and not game.pin_identity_matches([true, 14], [6, 14]), "Fractional, wrong and boolean pin identities are rejected")
	check(game.player.position.x < 200 and game.level_gaps().is_empty(), "Francis enters from the left on continuous ground")
	check(game.dialogue.text.contains("good memories"), "Francis's opening line appears")
	check(game.scientist.speech.text.contains("Overhead is so high..") and game.scientist.speech.text.contains("so high so high."), "Scientist repeats overhead complaint")
	game.player.set_physics_process(false)
	var scientist_start: float = game.scientist.position.x
	var manager_start: float = game.manager.position.x
	await frames(90)
	check(game.scientist.position.x < scientist_start - 40 and game.manager.position.x < manager_start - 30, "Both followers pursue Francis left")
	game.player.position.x = 1800
	await frames(10)
	check(game.scientist.velocity.x > 0 and game.manager.velocity.x > 0, "Both followers reverse to pursue Francis right")
	check(game.player.health == 5 and game.scientist.contact_damage == 0 and game.manager.contact_damage == 0, "Movement test causes no contact damage")
	game.player.position.x = game.scientist.position.x
	await frames(2)
	check(game.met_scientist and (game.dialogue_queue.has(game.SCIENTIST_LINE) or game.dialogue.text.contains(game.SCIENTIST_LINE)), "Scientist first encounter has its own Francis line")
	game.player.position.x = game.manager.position.x
	await frames(2)
	check(game.met_manager and (game.dialogue_queue.has(game.MANAGER_LINE) or game.dialogue.text.contains(game.MANAGER_LINE)), "Manager first encounter triggers the leeches line")
	game.scientist.feedback_enabled = true
	game.scientist.feedback_fresh = false
	game.player.position.x = 2000
	await frames(2)
	check(game.scientist.velocity.x == 0, "Physical mode waits when feedback is stale")
	game.scientist.feedback_fresh = true
	game.scientist.feedback_level = .5
	await frames(2)
	check(absf(game.scientist.velocity.x - game.scientist.behavior.speed * .675) < .1, "Measured level changes speed while host supplies direction")
	game.stop_test()
	check(not game.scientist.feedback_enabled and not game.manager.feedback_enabled, "Stopping restores explicitly labeled software following")
	game.scientist.take_hit(100)
	check(not game.scientist.dead and game.kills == 0, "Scientist persists for repeated movement tests")
	var nano := root.get_node("NanoSource")
	nano.set_process(false)
	nano.enabled = true
	nano.spins = [-1, 1]
	nano.sampled_at = Time.get_ticks_msec() / 1000.0
	nano.message = "NANO MOCK"
	game.set_nano_characters(true)
	await frames(2)
	check(game.scientist.behavior.nano_spin_index == 0 and game.manager.behavior.nano_spin_index == 1, "Level 0 assigns separate Nano spin indices")
	check(game.scientist.velocity.x < 0 and game.manager.velocity.x > 0, "Shared Nano vector steers level 0 characters independently")
	nano.sampled_at -= 4
	await frames(2)
	check(game.scientist.velocity.x == 0 and game.manager.velocity.x == 0, "Level 0 stops both characters when Nano sample expires")
	game.set_nano_characters(false)
	nano.enabled = false
	nano.set_process(true)
	game.toggle_pause()
	check(paused and not game.ai_scroll.visible, "Pause hides legacy single-channel AI controls")
	game.toggle_pause()
	if "--capture" in OS.get_cmdline_user_args():
		game.player.position.x = 85
		game.scientist.position.x = 690
		game.manager.position.x = 1040
		game.dialogue.text = "FRANCIS: “" + game.INTRO + "”"
		for child in game.player.get_children():
			if child is Camera2D:
				child.reset_smoothing()
				child.force_update_scroll()
		await frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../.local-tools/level0-preview.png")
	game.player.position.x = game.level_exit_x() + 1
	await frames(2)
	check(game.ended and game.next_level_button.visible, "The road at the far right opens Continue without a combat requirement")
	game.go_to_next_level()
	for i in range(6): await process_frame
	check(current_scene.level_id() == 1, "Level 0 continues into the existing level 1")
	print("Level 0 failures: ", failures)
	quit(1 if failures else 0)
