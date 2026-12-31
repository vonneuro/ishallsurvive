extends SceneTree
## RC factory coprocessors: emulator parity with vn_hal.rc_accel, per-channel timing, fallbacks.
## Fixture: tests/rc_factory_model.json (regenerate with tests/make_rc_factory_fixture.py).
var failures := 0
const RCFactory = preload("res://scripts/rc_factory_readout.gd")
const Config = preload("res://scripts/enemy_config.gd")

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
	else: print("PASS: ", message)

func provider(channel: int) -> RefCounted:
	var config := Config.new()
	config.mode = Config.Mode.RC_FACTORY
	config.nano_spin_index = channel
	return preload("res://scripts/decision_provider.gd").new(config)

## Runs one provider for a duration with Francis at a fixed offset; returns the motor command each frame.
func drive(decision: RefCounted, offset_x: float, seconds: float) -> Array[float]:
	var commands: Array[float] = []
	for frame in range(roundi(seconds * 60)):
		commands.append(decision.decide(1.0 / 60, Vector2.ZERO, Vector2(offset_x, 0), -1000, 1000))
	return commands

func run() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://tests/rc_factory_model.json"))
	RCFactory.use_model(data)

	var reference: Dictionary = data.reference
	var readout := RCFactory.new(5)
	check(readout.ready, "Qualified channel 5 loads its emulator and readout")
	var worst := 0.0
	for expected in reference.steps:
		var features := readout.step(float(expected.feature))
		for index in range(24):
			worst = maxf(worst, absf(features[index] - float(expected.features_v[index])))
		worst = maxf(worst, absf(readout.vc - float(expected.vc_end)))
	check(worst < 1e-9, "GDScript emulator matches vn_hal.rc_accel to 1e-9 V (worst %s V)" % str(worst))

	var fast := provider(5)
	var right := drive(fast, 200, 1.0)
	check(right[right.size() - 1] > .3, "Channel 5 chases Francis to the right (%.2f)" % right[right.size() - 1])
	var left := drive(fast, -200, 1.0)
	check(left[left.size() - 1] < -.3, "Channel 5 turns to chase Francis to the left (%.2f)" % left[left.size() - 1])

	var slow := provider(3)
	var slow_commands := drive(slow, 200, 1.9)
	check(slow_commands.max() == 0.0, "Channel 3 (2 s window) has not decided yet after 1.9 s")
	slow_commands = drive(slow, 200, 2.2)
	check(slow_commands[slow_commands.size() - 1] > .3, "Channel 3 chases after its own 2 s windows")
	var changes := 0
	for index in range(1, right.size()):
		if right[index] != right[index - 1]:
			changes += 1
	check(changes <= 10, "Channel 5 updates once per 100 ms window, not every frame (%d changes in 1 s)" % changes)

	var dead := provider(8)
	dead.decide(1.0 / 60, Vector2.ZERO, Vector2(200, 0), -1000, 1000)
	check(dead.status.ends_with("/ FOLLOW") and "UNQUALIFIED" in dead.status, "Unqualified channel 8 falls back to the tracker: " + dead.status)
	check(dead.decide(1.0 / 60, Vector2.ZERO, Vector2(200, 0), -1000, 1000) == 1.0, "Fallback tracker still chases")

	var missing := provider(12)
	missing.decide(1.0 / 60, Vector2.ZERO, Vector2(200, 0), -1000, 1000)
	check(missing.status.ends_with("/ FOLLOW"), "Channel missing from the model falls back: " + missing.status)

	RCFactory.hardware_health = {5: {"healthy": false, "agreement_rmse": .4}}
	var drifted := provider(5)
	drifted.decide(1.0 / 60, Vector2.ZERO, Vector2(200, 0), -1000, 1000)
	check(drifted.status == "RC05 HW DRIFT / FOLLOW", "Hardware check drift moves channel 5 to the tracker: " + drifted.status)
	RCFactory.hardware_health = {5: {"healthy": true}}
	drive(drifted, 200, .2)
	check("/ EMU /" in drifted.status, "Without board measurements the emulator steers: " + drifted.status)
	RCFactory.hardware_health = {}

	# Live: a real measurement steers while fresh; the emulator takes the gaps.
	var live := provider(5)
	drive(live, 200, .3)
	var reference_readout := RCFactory.new(5)
	var measured := reference_readout.step(-.8)  # Stand-in for board features: Francis far left.
	check(live.rc_factory.accept_live(measured, 1), "Live measurement accepted")
	check(live.rc_factory.source == "LIVE" and live.rc_factory.motor < -.3, "Live features steer the enemy left (%.2f)" % live.rc_factory.motor)
	check(not live.rc_factory.accept_live(measured, 1), "A repeated measurement is ignored")
	var held := drive(live, 200, 1.0)
	check(held[held.size() - 1] < -.3 and "/ LIVE /" in live.status, "Emulator does not override a fresh live measurement: " + live.status)
	var after := drive(live, 200, 1.0)
	check(after[after.size() - 1] > .3 and "/ EMU /" in live.status, "Emulator takes over once the measurement is stale: " + live.status)

	var index_config := Config.new()
	index_config.mode = Config.Mode.RC_FACTORY
	index_config.nano_spin_index = 21
	var wrapped := preload("res://scripts/decision_provider.gd").new(index_config)
	wrapped.decide(1.0 / 60, Vector2.ZERO, Vector2(200, 0), -1000, 1000)
	check(wrapped.rc_factory.channel == 5, "Enemy index 21 maps to mux channel 5")

	# In a level: readout above enemies, its toggle, and the retrain button.
	var game: Node2D = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for frame in range(10):
		await physics_frame
	game.select_ai_mode(10)
	for frame in range(90):
		await physics_frame
	var enemies := get_nodes_in_group("enemies").filter(func(e): return e.get("rc_label") != null)
	check(not enemies.is_empty(), "Level has enemies with an RC readout")
	if not enemies.is_empty():
		var enemy = enemies[0]
		check(enemy.rc_label.visible and enemy.rc_label.text.begins_with("RC"), "RC readout shows above the enemy: " + enemy.rc_label.text)
		check(enemy.rc_label.position.y < enemy.sprite_offset_y - enemy.visual_height / 2, "RC readout sits above the head")
		enemy.set_rc_readout(false)
		await physics_frame
		check(not enemy.rc_label.visible, "RC readout toggle hides it")
		enemy.set_rc_readout(true)
	check(game.reservoir_train_button.visible and game.reservoir_train_button.text.begins_with("RETRAIN RC"), "Retrain button is offered in RC factory mode: " + game.reservoir_train_button.text)
	game.select_ai_mode(0)

	print("FAILURES: ", failures)
	quit(failures)
