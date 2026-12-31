extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
const Decisions = preload("res://scripts/decision_provider.gd")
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

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-hud-" + name + ".png")

func run() -> void:
	for mode in [Config.Mode.SPIKING, Config.Mode.RESERVOIR]:
		var config := Config.new()
		config.mode = mode
		config.random_seed = 17
		var decisions := Decisions.new(config)
		var moving := true
		for i in range(90):
			moving = moving and absf(decisions.decide(.016, Vector2(300, 0), Vector2(500, 0), 100, 700)) == 1
		check(moving and decisions.status.contains("WANDER") and decisions.config.mode == mode, "Training mode %d keeps patrolling without changing the selected AI" % mode)
		decisions.wander_clock = 10
		decisions.wander_command = -1
		check(decisions.decide(.016, Vector2(100, 0), Vector2(500, 0), 100, 700) == 1, "Training patrol turns away from the left ground edge")
		decisions.wander_command = 1
		check(decisions.decide(.016, Vector2(700, 0), Vector2(500, 0), 100, 700) == -1, "Training patrol turns away from the right ground edge")
		if mode == Config.Mode.SPIKING:
			decisions.spiking.ready = true
			decisions.spiking.healthy = true
			decisions.spiking.prediction = -1
			decisions.spiking_measured_at = decisions.clock
		else:
			decisions.reservoir.ready = true
			decisions.reservoir.healthy = true
			decisions.reservoir.prediction = -1
		check(decisions.decide(.016, Vector2(300, 0), Vector2(500, 0), 100, 700) == -1 and not decisions.status.contains("WANDER"), "Validated model %d resumes its learned movement" % mode)
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level7.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	var player = game.player
	player.invulnerable = 1000
	var enemy = get_nodes_in_group("enemies")[0]
	var start: float = enemy.position.x
	await frames(35)
	check(not game.aiming_models.trained and absf(enemy.position.x - start) > 10 and enemy.decisions.status.contains("AIM TRAINING"), "Aiming calibration keeps the actual enemy moving")
	for item in get_nodes_in_group("enemies"):
		item.set_physics_process(false)
		item.ranged_attack.set_physics_process(false)
	player.set_physics_process(false)
	player.position = Vector2(130, 529)
	player.velocity = Vector2.ZERO
	var hud = game.hud
	for hp in range(5, -1, -1):
		player.health = hp
		player.boost_remaining = 8.0 * hp / 5
		player.update_implant_eye()
		hud.refresh()
		check(hud.health_bar.value == hp and hud.face_index == 5 - hp and is_equal_approx(hud.neuro_bar.value, player.boost_remaining), "Health %d selects its portrait and updates both meters" % hp)
		check(is_equal_approx(hud.eye_charge, player.neuromorph_charge()) and hud.eye.visible == (hp > 0) and player.implant_eye.visible == (hp > 0), "HUD and character eyes share charge and switch off at death")
		if hp in [5, 2, 0]:
			await capture(str(hp))
	player.health = 5
	player.boost_remaining = 0
	player.update_implant_eye()
	hud.refresh()
	check(hud.neuro_bar.value == 0 and hud.eye.visible and player.implant_eye.scale == Vector2.ONE and hud.sector.text == "LEVEL 07", "Empty boost retains the base implant and visible level number")
	player.shotgun_shells = 0
	hud.refresh()
	var gun = player.shotgun
	check(not gun.fire() and gun.dry_time > 0 and hud.ammo_bar.value == 0 and hud.ammo_note.text.contains("EMPTY"), "Empty ammo shows an empty bar and produces a dry trigger without shooting")
	player.shotgun_shells = 8
	check(gun.fire() and player.shotgun_shells == 7 and gun.shake > 0 and not gun.pump_played, "Firing starts feedback and spends exactly one shell")
	await frames(15)
	hud.refresh()
	check(gun.pump_played and gun.casings.size() == 1 and hud.recovery_bar.value > 0 and hud.recovery_bar.value < 1, "Pump ejects one shell and the HUD shows weapon recovery")
	paused = true
	var recovery: float = gun.cooldown
	await process_frame
	await process_frame
	check(gun.cooldown == recovery and not gun.fire(), "Pause freezes shotgun recovery")
	paused = false
	await frames(50)
	check(gun.casings.is_empty() and gun.shake == 0 and player.get_viewport().get_camera_2d().offset == Vector2.ZERO, "Casing and camera feedback clean up after the shot")
	player.shotgun_shells = -1
	hud.refresh()
	check(hud.ammo_bar.value == 36 and hud.ammo_value.text == "∞", "Unlimited ammunition is shown as a full meter with infinity")
	player.has_shotgun = false
	hud.refresh()
	check(hud.ammo_bar.value == 0 and hud.ammo_value.text == "—", "Unequipped shotgun is shown honestly")
	player.has_shotgun = true
	player.shotgun_shells = 8
	player.boost_remaining = 6
	hud.refresh()
	await frames(4)
	await capture("final")
	if DisplayServer.get_name() != "headless":
		check(hud.objective.get_global_rect().end.x < 1140 and hud.neuro_note.get_global_rect().end.x < 808, "Combat HUD labels fit their columns")
	print("Combat HUD / training patrol checks: %d failures" % failures)
	quit(1 if failures else 0)
