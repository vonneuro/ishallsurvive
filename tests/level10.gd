extends SceneTree
## Level 10 — Home: collect two family Neuromorphs, clear the street, then restore each family member.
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

func settle() -> void:
	for i in range(6):
		await process_frame

func capture(path: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await frames(20)
		await RenderingServer.frame_post_draw
		# Saved next to the checkout (a /tmp path does not exist on Windows).
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.local-tools/" + path.get_file()))

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level9.tscn")
	await settle()
	current_scene.finish(true)
	check(current_scene.next_level_button.text == "CONTINUE — LEVEL 10", "The lab now continues to level 10")
	current_scene.next_level_button.pressed.emit()
	await settle()
	var game = current_scene
	var player = game.player
	check(game.level_id() == 10 and game.total == 15, "Level 10 opens with fifteen enemies")
	var kinds := {}
	for enemy in get_nodes_in_group("enemies"):
		kinds[enemy.enemy_name] = kinds.get(enemy.enemy_name, 0) + 1
	check(kinds == {"Manager": 3, "Senior manager": 3, "DeerMan": 3, "Lab guard": 3, "Radioactive deer": 3},
		"Every kind of manager is on the street: %s" % str(kinds))
	var throwers := get_nodes_in_group("enemies").filter(func(e): return not e.ranged_attack_kind.is_empty())
	check(throwers.size() == 6, "Managers throw paper and DeerMen spit; the others fight hand to hand")
	check(game.francis_panel != null and game.francis_panel.get_child(0).text.contains("Neuromorph"), "Francis's opening lines explain the two Neuromorph rescue plan")
	var family := get_nodes_in_group("family")
	check(family.size() == 2 and family.all(func(m): return not m.is_in_group("enemies")), "His wife and son are in the house, and not targets")
	var family_chips := get_nodes_in_group("pickups").filter(func(p): return p.kind == "family_neuromorph")
	check(family_chips.size() == 2 and game.family_neuromorphs == 0, "Two family Neuromorphs wait on the street")
	await capture("/tmp/survive-level10-street.png")

	# Clearing the street is not enough: the house waits for both family Neuromorphs.
	player.set_physics_process(false)
	for enemy in get_nodes_in_group("enemies"):
		enemy.defeat()
	await frames(90)
	check(game.kills == 15 and game.door_open_amount == 0.0 and not game.exit_is_open(), "With the street clear but no Neuromorphs, the front door stays shut")
	check(game.hud_objective() == "0/2 NEUROMORPHS", "The HUD says what is missing")
	player.set_physics_process(true)
	for chip in family_chips:
		player.position = chip.position
		player.velocity = Vector2.ZERO
		await frames(3)
	check(game.family_neuromorphs == 2 and get_nodes_in_group("pickups").filter(func(p): return p.kind == "family_neuromorph").is_empty(), "Francis secures both family Neuromorphs")
	await frames(150)
	check(game.exit_is_open() and game.door_collider.disabled, "With both Neuromorphs and the street clear, the house opens")

	# Inside: Francis is horrified; they attack, and he cannot hurt them.
	player.position = Vector2(game.HOUSE_START + 120, 529)
	player.velocity = Vector2.ZERO
	await frames(3)
	check(game.arena_started and family.all(func(m): return m.state == m.State.HUNTING) and game.speech_label.text.contains("Oh God"), "Entering the house horrifies Francis and wakes them")
	await capture("/tmp/survive-level10-family.png")
	var wife = family[0]
	player.position = Vector2(wife.position.x - 60, 529)
	player.facing = 1
	player.shotgun.cooldown = 0
	game.family_neuromorphs = 0             # first try fighting, without a Neuromorph in hand
	player.shotgun.fire()
	await frames(2)
	Input.action_press("attack")
	await frames(4)
	Input.action_release("attack")
	await frames(10)
	check(is_instance_valid(wife) and wife.corruption == 1.0 and game.kills == 15, "Neither shotgun nor fists harm his family")
	await capture("/tmp/survive-level10-monsters.png")
	player.health = 5
	player.invulnerable = 0
	wife.position.x = player.position.x + 10
	await frames(4)
	check(player.health < 5, "Changed as they are, they still hurt him on contact")

	# Give one Neuromorph to each of them.
	player.health = 5
	game.family_neuromorphs = 2
	Engine.time_scale = 4.0
	Input.action_press("rescue")
	await frames(3)
	Input.action_release("rescue")
	check(game.cure_started and game.family_neuromorphs_given == 1, "Close enough, Francis gives the first Neuromorph")
	for i in range(240):
		if player.active:
			break
		await physics_frame
	check(player.active, "He finishes the first rescue and can reach the other child")
	await create_timer(0.8).timeout
	await capture("/tmp/survive-level10-cure.png")
	check(family.filter(func(m): return m.corruption < 0.05).size() == 1, "The first Neuromorph brings one of them back")
	var other = family.filter(func(m): return m.state == m.State.HUNTING)[0]
	player.position = Vector2(other.position.x - 60, 529)
	player.velocity = Vector2.ZERO
	Input.action_press("rescue")
	await frames(3)
	Input.action_release("rescue")
	check(game.family_neuromorphs_given == 2, "Francis gives the second Neuromorph to the remaining family member")
	for i in range(240):
		if family.all(func(m): return m.corruption < 0.05):
			break
		await physics_frame
	check(family.all(func(m): return m.corruption < 0.05), "The two Neuromorphs bring them both back to normal")
	for i in range(120):
		if game.speech_panel.visible and game.speech_label.text.contains("You came back"):
			break
		await physics_frame
	check(game.speech_panel.visible and game.speech_label.text.contains("You came back"), "His wife speaks first")
	await capture("/tmp/survive-level10-reunion.png")
	for i in range(200):
		if game.ended:
			break
		await create_timer(0.5).timeout
	Engine.time_scale = 1.0
	check(family.all(func(m): return m.state == m.State.GONE), "They leave together through the back door")
	check(game.ended and game.message.text.contains("THE END"), "The game ends: %s" % game.message.text.replace("\n", " / "))
	check(game.next_level_button.text == "CONTINUE — MAIN MENU" and game.next_level_button.has_focus(), "The final Continue goes to the title menu")
	await capture("/tmp/survive-level10-end.png")
	game.next_level_button.pressed.emit()
	await settle()
	check(current_scene.scene_file_path == "res://menu.tscn", "Continue returns to the title menu")
	print("Level 10 checks: %d failures" % failures)
	quit(1 if failures else 0)
