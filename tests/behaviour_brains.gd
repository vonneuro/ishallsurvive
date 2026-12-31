extends SceneTree
## The SNN Nano and AKD1500 behaviour brains: their models, the decisions, the menu entries and the enemies.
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
	var Brain = load("res://scripts/behaviour_brain.gd")
	var Config = load("res://scripts/enemy_config.gd")
	var snn = Brain.new("snn")
	var akd = Brain.new("akd")
	check(snn.ready and akd.ready, "Both trained models load")
	var akd_ok := true
	var snn_ok := true
	var hw_ok := true
	for s in range(16):
		var want: int = Brain.BEHAVIOURS.find(str(akd.model.table[s].behaviour))
		akd_ok = akd_ok and akd.choose(s) == want and akd.source == "EMU"
		snn_ok = snn_ok and snn.choose(s) == want and snn.source == "REF"
		hw_ok = hw_ok and Brain.decide_counts(snn.model.table[s].hardware_counts) == want
	check(akd_ok, "The AKD1500 integer network gives the policy on all 16 states")
	check(snn_ok, "Without the Nano, the SNN brain follows its reference table")
	check(hw_ok, "The Nano's recorded spike counts decode to the policy on all 16 states")
	var params: Dictionary = Brain.live_params(0b1010)
	check(params.drive_mv.size() == 8 and params.drive_mv[0] == 40.0 and params.drive_mv[1] == 0.0 and params.drive_mv[2] == 40.0, "A sense state becomes the drive of the four sense neurons")
	Brain.live[0b1000] = {"behaviour": Brain.HOLD, "at": Time.get_ticks_msec()}
	check(snn.choose(0b1000) == Brain.HOLD and snn.source == "LIVE", "A fresh Nano answer overrides the reference")
	Brain.live.clear()
	var config = Config.new()
	akd.behaviour = Brain.RETREAT
	akd.decide_clock = 10
	check(akd.command(Vector2(100, 0), true, config, .016) < 0, "Retreat moves away from the player")
	akd.behaviour = Brain.HOLD
	check(akd.command(Vector2(100, 0), false, config, .016) == 0, "Hold stands still")

	root.get_node("BackgroundMusic").set_music_enabled(false)
	change_scene_to_file("res://levels/level2.tscn")
	for i in range(6):
		await process_frame
	var game = current_scene
	check(game.ai_selector.get_item_text(13) == "SNN Nano brain (spiking hardware)", "The AI menu offers the SNN Nano brain")
	check(game.ai_selector.get_item_text(14) == "AKD1500 brain (Akida, emulated)", "The AI menu offers the AKD1500 brain")
	for item in [[13, Config.Mode.SNN_NANO_BRAIN, "SNN NANO"], [14, Config.Mode.AKD1500_BRAIN, "AKD1500"]]:
		game.select_ai_mode(item[0])
		var enemy = game.get_tree().get_nodes_in_group("enemies")[0]
		game.player.set_physics_process(false)
		game.player.position = enemy.position + Vector2(120, 0)
		await frames(40)
		check(enemy.behavior.mode == item[1] and enemy.decisions.status.begins_with(item[2]), "%s enemies decide with the brain (%s)" % [item[2], enemy.decisions.status])
		check(game.ai_description.text.contains("four"), "The description explains the %s brain" % item[2])
	print("behaviour brains: %d failure(s)" % failures)
	quit(1 if failures else 0)
