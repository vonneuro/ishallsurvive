extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func sample_defense(defense: Node) -> void:
	if defense.device == Config.DefenseDevice.SPIKING:
		while defense.readout.fitting:
			defense.readout.advance_training()
	defense.clock += .1 if defense.device == Config.DefenseDevice.SPIKING else .2
	await defense.request_sample()

func run() -> void:
	change_scene_to_file("res://levels/level6.tscn")
	for i in range(5):
		await process_frame
	await frames(4)
	var game = current_scene
	var player = game.player
	player.set_physics_process(false)
	player.invulnerable = 1000
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	var enemy = get_nodes_in_group("enemies")[0]
	var defense = enemy.defense
	check(defense.device == Config.DefenseDevice.OFF, "Defense is opt-in; existing enemies preserve their behavior")
	game.select_ai_mode(7)
	game.select_defense_mode(3)
	check(enemy.volt_client != defense.client and defense.readout != enemy.decisions.spiking, "Pursuit and defense own separate clients and readouts")
	check(enemy.decisions.spiking.network_seed == 42 and defense.settings.spiking_seed == 43, "The two roles have independently configurable seeds")
	var ready := true
	for i in range(120):
		while enemy.decisions.spiking.fitting:
			enemy.decisions.spiking.advance_training()
		enemy.decisions.clock += .1
		await enemy.request_spiking()
		if i < 72:
			await sample_defense(defense)
		if not enemy.volt_error.is_empty() or not defense.error.is_empty():
			push_error(enemy.volt_error + " / " + defense.error)
			ready = false
			break
	check(ready and enemy.decisions.spiking.ready and defense.readout.ready and not defense.blocked, "SNN pursuit and memristor defense independently train and validate via VOLT")
	if not ready:
		quit(1)
		return
	check(defense.readout.validation_correct >= 20 and defense.readout.features.size() == 48, "Defense regression passes held-out threat classification")
	var emulator = root.get_node("LocalEmulator")
	check(emulator.child_pid > 0 and emulator.defense_worker.child_pid > 0 and emulator.child_pid != emulator.defense_worker.child_pid and emulator.endpoint != emulator.defense_worker.endpoint, "Pursuit and defense run in separate owned Python workers and ports")
	check(enemy.telemetry.history.size() == 96 and defense.telemetry.history.size() == 72, "Role histories are independent and bounded")
	enemy.position = Vector2(490, 512)
	player.position = Vector2(380, 529)
	player.facing = 1
	check(defense.sense(enemy) > 0, "A nearby player facing the enemy with a ready weapon is a threat")
	player.facing = -1
	check(defense.sense(enemy) < 0, "Facing away encodes a safe example")
	player.facing = 1
	player.position.y = 300
	check(defense.sense(enemy) < 0, "A player on a high platform is not treated as a same-height threat")
	player.position.y = 529
	defense.threat = defense.sense(enemy)
	for i in range(4):
		await sample_defense(defense)
	check(defense.fresh() and defense.readout.prediction > .25, "Live memristor measurements predict the defend class")
	var bounds := Vector2(24, 976)
	check(defense.tick(0, enemy, -1, bounds) == 1 and defense.guarding(), "Learned defense overrides pursuit with retreat away from Francis")
	enemy.position.x = 976
	player.position.x = 866
	check(defense.tick(0, enemy, -1, bounds) == 0, "Defensive retreat cannot cross the ground edge")
	enemy.health = 5
	enemy.hit_invulnerability = 0
	enemy.take_hit(3)
	check(enemy.health == 3, "Guard reduces a heavy shotgun hit by one HP")
	enemy.hit_invulnerability = 0
	enemy.take_hit()
	check(enemy.health == 2, "Guard cannot make enemies immune to melee or stomps")
	defense.next_request = INF
	check(defense.tick(.36, enemy, -1, bounds) == -1 and not defense.guarding() and defense.recovery > 0, "Guard expires and pursuit resumes during defense cooldown")
	defense.clock += .6
	check(not defense.fresh(), "Old defense measurements cannot trigger a new guard")
	defense.readout.fail("Test unavailable device")
	check(defense.tick(0, enemy, -.75, bounds) == -.75, "Defense failure preserves the independent pursuit command")
	var pursuit_samples: int = enemy.decisions.spiking.samples
	var pursuit_state: Dictionary = enemy.decisions.spiking.state.duplicate(true)
	game.select_defense_mode(2)
	check(enemy.decisions.spiking.samples == pursuit_samples and enemy.decisions.spiking.state == pursuit_state, "Switching the defense device leaves pursuit training and state intact")
	for i in range(120):
		await sample_defense(defense)
		if not defense.error.is_empty():
			push_error(defense.error)
			ready = false
			break
	check(ready and defense.readout.ready and defense.readout.validation_correct >= 32 and defense.readout.optimizer.loss < defense.readout.optimizer.initial_loss, "A second SNN device learns the defense readout using Quickprop")
	if not ready:
		quit(1)
		return
	defense.threat = 1
	for i in range(4):
		await sample_defense(defense)
	check(defense.readout.prediction > .25 and defense.fresh(), "SNN defense recognizes a positive live threat")
	defense.threat = -1
	for i in range(4):
		await sample_defense(defense)
	check(defense.readout.prediction < -.25, "SNN defense recognizes the safe class after settling")
	var panel = game.emulation_inspector
	panel.toggle()
	panel.role_selector.select(1)
	panel.refresh()
	check(panel.state_plot.values == defense.telemetry.latest().state.membrane and panel.metrics.text.contains("Threat"), "F3 inspects the separate defense device's measured neurons and decision")
	for i in range(6):
		await process_frame
	# Dummy headless text layout differs from the rendered game's font metrics.
	if DisplayServer.get_name() != "headless":
		check(panel.position.y + panel.size.y <= root.get_visible_rect().size.y, "Defense inspector fits within the rendered viewport")
	var defense_samples: int = defense.readout.samples
	enemy.set_ai_mode(Config.Mode.FOLLOW)
	check(defense.readout.samples == defense_samples, "Changing pursuit mode preserves defense training")
	game.toggle_pause()
	for i in range(6):
		await process_frame
	if DisplayServer.get_name() != "headless":
		check(game.ai_scroll.get_global_rect().end.y <= root.get_visible_rect().size.y, "Scrollable device settings fit in the rendered pause menu")
	if "--capture" in OS.get_cmdline_user_args():
		game.ai_scroll.ensure_control_visible(game.defense_selector)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-defense.png")
	game.toggle_pause()
	# Switch while a real HTTP request is outstanding; its reply must be discarded.
	defense.request_sample()
	enemy.set_defense_mode(Config.DefenseDevice.OFF)
	for i in range(90):
		if not defense.pending:
			break
		await physics_frame
	check(not defense.pending and defense.readout.samples == 0 and defense.telemetry.history.is_empty(), "A late reply cannot contaminate a newly selected device")
	var routed: Resource = enemy.behavior.duplicate()
	routed.defense_endpoint = "http://127.0.0.1:8766/process"
	defense.configure(routed, Config.DefenseDevice.SPIKING)
	check(defense.client.endpoint == routed.defense_endpoint and enemy.volt_client.endpoint != defense.client.endpoint, "Each role can route to a different VOLT service address")
	enemy.set_defense_mode(Config.DefenseDevice.OFF)
	game.restart()
	for i in range(5):
		await process_frame
	await frames(4)
	check(current_scene.defense_selector.selected == 2 and get_nodes_in_group("enemies")[0].defense.device == Config.DefenseDevice.SPIKING, "The selected defense device survives a level restart")
	print("Independent defense checks: %d failures" % failures)
	quit(1 if failures else 0)
