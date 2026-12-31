extends SceneTree
var failures := 0
const PAD := 15

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func settle() -> void:
	for i in range(6):
		await process_frame

func button(index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func axis(index: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = index
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	# macOS enumerates USB controllers asynchronously after the window opens.
	# An empty list in _ready is not evidence that no physical pad is attached.
	await create_timer(5.0).timeout
	print("Connected controllers after discovery: ", Input.get_connected_joypads())
	for device in Input.get_connected_joypads():
		print("Controller ", device, ": ", Input.get_joy_name(device))
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://menu.tscn")
	await settle()
	button(JOY_BUTTON_A, true)
	await frames(2)
	button(JOY_BUTTON_A, false)
	await frames(2)
	check(current_scene.cinema.visible, "Xbox A starts the focused title-menu option")
	button(JOY_BUTTON_A, true)
	await settle()
	button(JOY_BUTTON_A, false)
	check(current_scene.has_method("level_id"), "Xbox A skips the intro into gameplay")
	change_scene_to_file("res://levels/level7.tscn")
	await settle()
	var game = current_scene
	var player = game.player
	player.invulnerable = 1000
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
		enemy.ranged_attack.set_physics_process(false)
	await frames(20)
	axis(JOY_AXIS_LEFT_X, .10)
	await frames(10)
	check(absf(player.velocity.x) < 1, "Stick noise inside the deadzone does not move Francis")
	axis(JOY_AXIS_LEFT_X, .6)
	await frames(15)
	check(player.velocity.x > 30 and player.velocity.x < player.current_speed() and player.facing == 1, "Partial stick input gives analog speed with a full right-facing pose")
	axis(JOY_AXIS_LEFT_X, -1)
	await frames(25)
	check(player.velocity.x < -200 and player.facing == -1, "Left stick turns and runs left")
	axis(JOY_AXIS_LEFT_X, 0)
	button(JOY_BUTTON_DPAD_RIGHT, true)
	await frames(20)
	check(player.velocity.x > 200, "D-pad gives full-speed movement")
	button(JOY_BUTTON_DPAD_RIGHT, false)
	await frames(15)
	button(JOY_BUTTON_A, true)
	await frames(4)
	check(player.velocity.y < 0 and not player.is_on_floor(), "Xbox A jumps")
	button(JOY_BUTTON_A, false)
	await frames(2)
	check(player.velocity.y >= -220, "Releasing A shortens the jump")
	await frames(60)
	player.position = Vector2(200, 529)
	player.velocity = Vector2.ZERO
	var target = get_nodes_in_group("enemies")[0]
	target.position = Vector2(250, 524)
	target.health = 20
	target.max_health = 20
	player.facing = 1
	await frames(3)
	button(JOY_BUTTON_X, true)
	await frames(3)
	button(JOY_BUTTON_X, false)
	check(target.health == 19 and player.attack_time > 0, "Xbox X delivers a melee hit")
	await frames(25)
	target.position.x = 310
	target.hit_invulnerability = 0
	axis(JOY_AXIS_TRIGGER_RIGHT, .1)
	await frames(2)
	check(player.shotgun_shells == 8, "Trigger noise does not fire")
	axis(JOY_AXIS_TRIGGER_RIGHT, 1)
	await frames(3)
	check(player.shotgun_shells == 7 and target.health == 16, "Right trigger fires one full shotgun blast")
	await frames(55)
	check(player.shotgun_shells == 7, "Holding the trigger does not repeatedly fire")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0)
	await frames(3)
	button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await frames(3)
	button(JOY_BUTTON_RIGHT_SHOULDER, false)
	check(player.shotgun_shells == 6, "RB provides an alternative fire button")
	button(JOY_BUTTON_START, true)
	await settle()
	button(JOY_BUTTON_START, false)
	check(paused and game.overlay.visible and game.resume_button.has_focus(), "Menu pauses and focuses Resume")
	button(JOY_BUTTON_A, true)
	await settle()
	button(JOY_BUTTON_A, false)
	await frames(3)
	check(not paused and player.is_on_floor(), "A resumes without accidentally jumping")
	button(JOY_BUTTON_START, true)
	await settle()
	button(JOY_BUTTON_START, false)
	button(JOY_BUTTON_B, true)
	await settle()
	button(JOY_BUTTON_B, false)
	check(not paused, "B backs out of the pause menu")
	button(JOY_BUTTON_BACK, true)
	await frames(3)
	button(JOY_BUTTON_BACK, false)
	check(game.emulation_inspector.visible, "View toggles the device inspector")
	game.hud.refresh()
	check(game.hud.controls_hint.text.contains("VIEW") and root.get_node("GameControls").using_controller, "HUD switches to controller prompts")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await frames(18)
	check(player.velocity.x > 200 and not root.get_node("GameControls").using_controller, "Keyboard still works and restores keyboard prompts")
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	root.get_node("GameControls").active_device = PAD
	root.get_node("GameControls").connection_changed(PAD, false)
	check(paused, "Disconnecting the active controller pauses gameplay")
	paused = false
	change_scene_to_file("res://levels/level2_story.tscn")
	await settle()
	current_scene.autoplay.button_pressed = false
	button(JOY_BUTTON_A, true)
	await frames(2)
	button(JOY_BUTTON_A, false)
	check(current_scene.page == 1, "A advances exactly one story page")
	button(JOY_BUTTON_LEFT_SHOULDER, true)
	await frames(2)
	button(JOY_BUTTON_LEFT_SHOULDER, false)
	check(current_scene.page == 0, "LB returns to the previous story page")
	button(JOY_BUTTON_B, true)
	await frames(35)
	button(JOY_BUTTON_B, false)
	check(current_scene.has_method("level_id") and current_scene.level_id() == 2, "B skips the story into level 2")
	print("Controller checks: %d failures" % failures)
	quit(1 if failures else 0)
