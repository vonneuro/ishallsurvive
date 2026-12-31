extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
const Readout = preload("res://scripts/live_readout.gd")
const Decisions = preload("res://scripts/decision_provider.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)

func reply(volts: float) -> Dictionary:
	return {"ok": true, "execution": "hardware", "postprocess_input_unit": "V",
		"result": {"kind": "scalar", "value": volts}}

func _initialize() -> void:
	Readout.calibration_file = ProjectSettings.globalize_path("res://../.local-tools/live_readout_unit_test.json")
	DirAccess.make_dir_recursive_absolute(Readout.calibration_file.get_base_dir())
	Readout.clear_calibration()
	var config := Config.new()
	config.mode = Config.Mode.LIVE_RESERVOIR
	config.random_seed = 1
	var readout := Readout.new()
	for i in range(48):
		var target: float = readout.stimulus(100, config)
		readout.accept(reply(2.0 + target), target, float(i) * .15)
	check(readout.ready and readout.correct >= 12, "Measured voltage readout passes separate direction validation")
	readout.accept(reply(3.0), 1, 8.0)
	check(readout.command(100, config, 8.1) == 1, "Fresh measured response steers right")
	readout.accept(reply(1.0), -1, 8.2)
	check(readout.command(-100, config, 8.3) == -1, "Fresh measured response steers left")
	check(readout.command(-100, config, 9.0) == 0, "Stale measurement cannot steer")
	check(readout.command(0, config, 8.3) == 0, "Tracking obeys stopping distance")
	var restored := Readout.new()
	check(restored.ready and is_equal_approx(restored.weight, readout.weight) and is_equal_approx(restored.bias, readout.bias), "New readout restores validated calibration from disk")
	check(not restored.healthy and restored.command(100, config, 0) == 0, "Saved weights require a fresh circuit reading before steering")
	check(restored.features.is_empty() and restored.stimulus(100, config) > 0, "Restored model uses tracking input without training pulses")
	restored.accept(reply(3.0), 1, 0)
	check(restored.command(100, config, .1) == 1, "Restored weights work with a fresh scope reading")
	var noise := Readout.new(false)
	var noise_accepted := true
	for i in range(32):
		noise_accepted = noise.accept(reply(.001), noise.stimulus(100, config), float(i))
	check(not noise_accepted and not noise.ready and not noise.error.is_empty(), "Unresolved scope response fails training")
	var decisions := Decisions.new(config)
	decisions.wander_clock = 10.0
	decisions.wander_command = -1.0
	decisions.live_status = "W1/CH1 OCCUPIED / WANDER"
	check(decisions.decide(.1, Vector2(200, 0), Vector2(300, 0), 0, 1000) == -1, "Enemy wanders while the channel is occupied")
	decisions.live_owned = true
	decisions.live_readout = readout
	decisions.clock = 8.2
	check(decisions.decide(.1, Vector2(200, 0), Vector2(100, 0), 0, 1000) == -1, "Channel owner uses live tracking")
	decisions.set_config(config)
	check(decisions.live_readout == readout and readout.ready, "Configuration changes preserve the trained readout")
	var partial := Readout.new(false)
	for i in range(12):
		var target: float = partial.stimulus(100, config)
		partial.accept(reply(2 + target), target, float(i))
	var next_target: float = partial.stimulus(100, config)
	partial.fail("Temporary timeout")
	check(partial.features.size() == 12 and partial.stimulus(100, config) == next_target, "Timeout preserves samples and the next calibration label")
	partial.accept(reply(2 + next_target), next_target, 13)
	check(partial.features.size() == 13 and partial.error.is_empty(), "Successful retry resumes calibration from its previous sample")
	var file := FileAccess.open(Readout.calibration_file, FileAccess.WRITE)
	file.store_string('{"version":1,"weight":1,"bias":0,"correct":2}')
	file.close()
	check(not Readout.new().ready, "Unvalidated saved weights are rejected")
	file = FileAccess.open(Readout.calibration_file, FileAccess.WRITE)
	file.store_string("broken calibration")
	file.close()
	check(not Readout.new().ready, "Corrupt saved calibration is rejected")
	Readout.clear_calibration()
	check(not FileAccess.file_exists(Readout.calibration_file), "Explicit reset removes persistent calibration")
	print("Live readout checks: %d failures" % failures)
	quit(1 if failures else 0)
