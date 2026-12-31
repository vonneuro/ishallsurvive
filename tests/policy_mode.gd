extends SceneTree
## "Your policy" AI mode: the menu entry, the fallback to tracking, and fresh moves from the policy bridge.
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
	change_scene_to_file("res://levels/level2.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	var Config = load("res://scripts/enemy_config.gd")
	check(game.ai_selector.get_item_text(12) == "Your policy (Python, Play page)", "The AI menu offers 'Your policy'")
	game.select_ai_mode(12)
	var enemy = game.get_tree().get_nodes_in_group("enemies")[0]
	check(enemy.behavior.mode == Config.Mode.CUSTOM_POLICY and game.ai_description.text.contains("policy(obs)"), "Selecting it puts the enemies in policy mode and explains it")
	game.player.set_physics_process(false)
	game.player.position = enemy.position + Vector2(300, 0)
	await frames(12)
	check(enemy.decisions.status.begins_with("POLICY: BROWSER GAME ONLY") and enemy.decisions.status.ends_with("FOLLOW"), "On the desktop it says so and tracks Francis: %s" % enemy.decisions.status)
	var command: float = enemy.decisions.decide(0.016, enemy.position, game.player.position, -10000, 10000)
	check(command > 0, "Tracking moves toward Francis while no policy runs")
	# A fresh move from the bridge (as the browser would deliver) overrides tracking.
	enemy.decisions.policy_command = -0.4
	enemy.decisions.policy_at = enemy.decisions.clock
	command = enemy.decisions.decide(0.016, enemy.position, game.player.position, -10000, 10000)
	check(absf(command + 0.4) < 1e-6 and enemy.decisions.status == "POLICY -40%", "A fresh policy move is followed, even away from Francis")
	enemy.decisions.policy_at = enemy.decisions.clock - 1.0
	command = enemy.decisions.decide(0.016, enemy.position, game.player.position, -10000, 10000)
	check(command > 0, "A stale policy move falls back to tracking")
	var observation: Dictionary = root.get_node("PolicyBridge").observe(enemy)
	var keys := ["id", "kind", "dx", "dy", "distance", "health", "max_health", "player_health", "player_facing", "left", "right", "time"]
	check(keys.all(func(k): return observation.has(k)) and observation.dx > 0 and absf(observation.dx - (game.player.position.x - enemy.position.x)) < 1e-3,
		"The observation carries offset (Francis to the right: dx %.0f), facing, health and bounds" % observation.dx)
	game.select_ai_mode(0)
	check(enemy.behavior.mode != Config.Mode.CUSTOM_POLICY, "Level defaults restore the original behavior")
	print("Policy mode checks: %d failures" % failures)
	quit(1 if failures else 0)
