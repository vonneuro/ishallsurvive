extends SceneTree
## The local hardware bridge: with tools/bridge_server.py running and ISHALLSURVIVE_BRIDGE set,
## "Hardware (coprocessor)" enemies are steered by the server's answers.
##   python tools/bridge_server.py --port 8795
##   ISHALLSURVIVE_BRIDGE=http://127.0.0.1:8795/decide godot --headless --path . --script res://tests/http_bridge.gd
const HARDWARE_ITEM := 4    # game.gd ai_selector index of "Hardware (coprocessor)"
var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func run() -> void:
	var bridge = root.get_node("HttpBridge")
	check(not bridge.url.is_empty(), "The bridge URL is set (%s)" % bridge.url)
	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://main.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	game.select_ai_mode(HARDWARE_ITEM)
	var enemy = get_nodes_in_group("enemies")[0]
	game.player.set_physics_process(false)
	game.player.position = enemy.position + Vector2(200, 0)
	var start_x: float = enemy.position.x
	var live := false
	for i in range(180):
		await physics_frame
		live = live or enemy.decisions.status == "HW LIVE"
	check(live, "The enemy runs on the bridge's answers (%s)" % enemy.decisions.status)
	check(enemy.decisions.hardware_command > 0, "The default bridge sends it toward Francis (command %.2f)" % enemy.decisions.hardware_command)
	check(enemy.position.x > start_x, "It moves right, toward Francis")
	print("http bridge: %d failure(s)" % failures)
	quit(1 if failures else 0)
