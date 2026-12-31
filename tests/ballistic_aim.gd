extends SceneTree
const Aim = preload("res://scripts/ballistic_aim.gd")
const Projectile = preload("res://scripts/enemy_projectile.gd")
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

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level7.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	var player = game.player
	player.set_physics_process(false)
	player.position = Vector2(200, 529)
	player.velocity = Vector2.ZERO
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
		enemy.ranged_attack.set_physics_process(false)
	var model = game.aiming_models
	check(not model.trained and model.candidates(Vector2(300, 0), Vector2.ZERO, 4).is_empty(), "Untrained units cannot fire")
	await frames(210)
	check(model.trained, "Bounded frame updates complete Quickprop calibration")
	for i in range(4):
		var unit: Dictionary = model.units[i]
		print("Unit %d: RMS %.3f -> %.3f px" % [i + 1, unit.initial_rms, unit.rms])
		check(unit.rms < 12 and unit.rms < unit.initial_rms * .05 and unit.x.loss < unit.x.initial_loss and unit.y.loss < unit.y.initial_loss, "Unit %d learns both outputs and generalizes to unseen trajectories" % (i + 1))
	var choices: Array = model.candidates(Vector2(300, -40), Vector2(90, -30), 4)
	check(choices.size() == 4, "Four units expose four independently learned flight times")
	for plan in choices:
		var target: Vector2 = Vector2(300, -40) + Vector2(90, -30) * plan.time
		var landing: Vector2 = plan.velocity * plan.time + Vector2(0, .5 * Aim.GRAVITY * plan.time * plan.time)
		check(landing.distance_to(target) < 8 and Vector2.from_angle(plan.angle).distance_to(plan.velocity.normalized()) < .001 and absf(plan.speed - plan.velocity.length()) < .001, "Unit %d returns consistent angle/speed for a moving elevated target" % plan.unit)
	var mirrored: Array = model.candidates(Vector2(-300, -40), Vector2(-90, -30), 4)
	check(is_equal_approx(mirrored[0].velocity.x, -choices[0].velocity.x) and is_equal_approx(mirrored[0].velocity.y, choices[0].velocity.y), "Aiming mirrors correctly when Francis is on the left")
	check(model.candidates(Vector2(INF, 0), Vector2.ZERO, 4).is_empty() and model.candidates(Vector2(800, 0), Vector2.ZERO, 4).is_empty(), "Invalid and out-of-domain inputs cannot create projectiles")
	# A low wall blocks the short arc, while an additional unit can throw over it.
	var wall := StaticBody2D.new()
	wall.position = Vector2(350, 185)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(12, 130)
	shape.shape = rectangle
	wall.add_child(shape)
	game.add_child(wall)
	await frames(3)
	var origin := Vector2(200, 200)
	var space = game.get_world_2d().direct_space_state
	var one_clear := 0
	var four_clear := 0
	for plan in model.candidates(Vector2(300, 0), Vector2.ZERO, 4):
		if Aim.arc_clear(space, origin, plan.velocity, plan.time):
			four_clear += 1
			if plan.unit == 1:
				one_clear += 1
	check(one_clear == 0 and four_clear > 0, "Extra units find a high arc over cover when one unit has no clear shot")
	wall.queue_free()
	# Compare actual projectile integration at two tick sizes against a parabola.
	for dt in [1.0 / 30, 1.0 / 120]:
		var shot := Projectile.new()
		shot.player = player
		shot.position = Vector2(100, 100)
		shot.velocity = Vector2(200, -100)
		game.add_child(shot)
		shot.set_physics_process(false)
		for i in range(roundi(.5 / dt)):
			shot._physics_process(dt)
		check(shot.position.distance_to(Vector2(200, 131.25)) < .01 and absf(shot.velocity.y - 225) < .01, "Projectile gravity matches training physics at %.0f Hz" % (1 / dt))
		shot.queue_free()
	var enemy = get_nodes_in_group("enemies")[0]
	enemy.position = Vector2(500, 524)
	var attack = enemy.ranged_attack
	game.select_aiming_units(1)
	attack.cooldown = 0
	attack.set_physics_process(true)
	await frames(4)
	check(attack.windup > 0 and not attack.plan.is_empty(), "A real enemy prepares a learned ballistic launch")
	var aim_epoch: int = model.generation
	var first_velocity: Vector2 = attack.plan.velocity
	game.toggle_pause()
	var warning: float = attack.windup
	await process_frame
	await process_frame
	check(attack.windup == warning and attack.plan.velocity == first_velocity, "Pause preserves the locked aim")
	game.toggle_pause()
	await frames(85)
	check(player.health == 4 and attack.last_launch.unit == 1, "A learned gravity-affected shot actually hits stationary Francis")
	game.select_aiming_units(3)
	check(attack.unit_count == 4 and attack.windup == 0, "Pause-menu selection assigns four units and cancels old plans")
	game.emulation_inspector.toggle()
	game.emulation_inspector.role_selector.select(2)
	game.emulation_inspector.refresh()
	check(game.emulation_inspector.metrics.text.contains("4 software units") and game.emulation_inspector.metrics.text.contains("angle") and game.emulation_inspector.state_plot.values.size() == 4, "F3 reports unit validation and the measured launch settings")
	model.retrain()
	await frames(3)
	check(model.generation == aim_epoch + 1 and attack.plan.is_empty() and attack.windup == 0 and not model.trained, "Retraining cancels pending launches until calibration completes")
	if "--capture" in OS.get_cmdline_user_args():
		await frames(210)
		attack.set_physics_process(false)
		game.emulation_inspector.refresh()
		for i in range(6):
			await process_frame
		check(game.emulation_inspector.get_global_rect().end.y <= root.get_visible_rect().size.y, "Aiming inspector fits the rendered viewport")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-ballistic-aim.png")
	print("Ballistic aiming checks: %d failures" % failures)
	quit(1 if failures else 0)
