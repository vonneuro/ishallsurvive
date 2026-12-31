extends Node
## Browser game: the enemy policy the player writes in Python on the Play page.
## About ten times a second, every enemy in "Your policy" mode is described by an observation
## (offset to Francis, distance, health, patrol bounds...). The page's policy worker answers with a
## move in [-1, 1] per enemy, one step later; decision_provider.gd uses it while it is fresh and tracks
## Francis otherwise. The policy runs in the page's sandboxed worker, never in the game itself.
const Config = preload("res://scripts/enemy_config.gd")
const PERIOD_S := 0.1
const POLICY_ITEM := 12          # game.gd ai_selector index of "Your policy"
var timer := 0.0
var applied_scene := 0           # the level the running policy was last applied to

func _ready() -> void:
	# The Play page can start the browser game at any level (index.html?level=N), e.g. to try a policy.
	if not OS.has_feature("web"):
		return
	var asked = JavaScriptBridge.eval("new URLSearchParams(location.search).get('level') || ''", true)
	if asked is String and asked.is_valid_int() and int(asked) >= 0 and int(asked) <= 10:
		var level := int(asked)
		var path := "res://main.tscn" if level == 1 else "res://levels/level%d.tscn" % level
		get_tree().change_scene_to_file.call_deferred(path)

func _physics_process(delta: float) -> void:
	timer -= delta
	if timer > 0:
		return
	timer = PERIOD_S
	if OS.has_feature("web"):
		# While a policy runs on the Play page, each level that starts switches its enemies to it once
		# (no menu needed); choosing another mode in the menu holds until the next level or restart.
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("select_ai_mode") and not scene.get("ended"):
			# The bridge returns a JavaScript boolean as 1/0 here, so test truthiness, not "== true".
			var running = JavaScriptBridge.eval("(window.parent && window.parent.vonneuroPolicyActive) ? 1 : 0", true)
			if not running:
				applied_scene = 0
			elif applied_scene != scene.get_instance_id():
				applied_scene = scene.get_instance_id()
				scene.select_ai_mode(POLICY_ITEM)
	var enemies := get_tree().get_nodes_in_group("enemies").filter(
		func(enemy): return not enemy.dead and enemy.behavior.mode == Config.Mode.CUSTOM_POLICY and is_instance_valid(enemy.player))
	if enemies.is_empty():
		return
	if not OS.has_feature("web"):
		for enemy in enemies:
			enemy.decisions.policy_status = "POLICY: BROWSER GAME ONLY"
		return
	var observations: Array = []
	for enemy in enemies:
		observations.append(observe(enemy))
	var call := "(window.parent && window.parent.vonneuroPolicyStep) ? window.parent.vonneuroPolicyStep(%s) : ''" \
		% JSON.stringify(JSON.stringify(observations))
	var reply = JavaScriptBridge.eval(call, true)
	var data = JSON.parse_string(reply) if reply is String and not reply.is_empty() else null
	if not data is Dictionary:
		for enemy in enemies:
			enemy.decisions.policy_status = "POLICY: WRITE ONE ON THE PLAY PAGE"
		return
	var actions = data.get("actions", {})
	var status := str(data.get("status", "WAIT"))
	for enemy in enemies:
		var key := str(enemy.debug_id)
		if actions is Dictionary and actions.has(key) and (actions[key] is float or actions[key] is int):
			enemy.decisions.policy_command = clampf(float(actions[key]), -1.0, 1.0)
			enemy.decisions.policy_at = enemy.decisions.clock
		enemy.decisions.policy_status = "POLICY " + status

## What a policy sees about one enemy. Positions in px, y grows downwards; Francis's facing is +1 right.
func observe(enemy: Node) -> Dictionary:
	var player: Node2D = enemy.player
	return {"id": enemy.debug_id, "kind": enemy.enemy_name, "x": enemy.position.x, "y": enemy.position.y,
		"dx": player.position.x - enemy.position.x, "dy": player.position.y - enemy.position.y,
		"distance": enemy.position.distance_to(player.position), "health": enemy.health,
		"max_health": enemy.max_health, "player_health": player.health, "player_facing": player.facing,
		"left": enemy.left, "right": enemy.right, "time": Time.get_ticks_msec() / 1000.0}
