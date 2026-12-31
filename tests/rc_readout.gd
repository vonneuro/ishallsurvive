extends SceneTree
const Readout = preload("res://scripts/rc_readout.gd")
const Config = preload("res://scripts/enemy_config.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)

func reply(volts: float) -> Dictionary:
	return {"ok": true, "execution": "hardware", "profile": "led_rc",
		"postprocess_input_unit": "V", "result": {"kind": "scalar", "value": volts}}

func _initialize() -> void:
	Readout.rc_calibration_file = ProjectSettings.globalize_path("res://../.local-tools/rc_readout_unit_test.json")
	Readout.clear_rc_calibration()
	var readout := Readout.new(false)
	var config := Config.new()
	check(readout.stimulus(-10, config) == -1 and readout.stimulus(10, config) == 1, "Stimulus follows Francis before training")
	for i in range(48):
		readout.accept(reply(3), -1, i * .15)
	check(not readout.fitted and readout.features.size() == 32, "One side alone cannot train a direction readout")
	for i in range(32):
		readout.accept(reply(.5), 1, 10 + i * .15)
	check(readout.fitted and not readout.ready, "Both Francis labels fit measured voltages before validation")
	var frozen_weight: float = readout.weight
	for target in [-1.0, 1.0]:
		for i in range(16):
			readout.accept(reply(3 if target < 0 else .5), target, 20 + i * .15)
	check(readout.ready and readout.correct == 32 and readout.weight == frozen_weight, "Later balanced measurements validate frozen coefficients")
	readout.accept(reply(.5), 1, 30)
	check(readout.memory_v == .5 and readout.command(100, config, 30.1) > .99, "RC voltage is used directly without host memory")
	readout.accept(reply(3), -1, 30.2)
	check(readout.command(-100, config, 30.3) < -.99, "High RC voltage learns left")
	check(readout.command(-100, config, 32) == 0, "Stale physical measurement cannot steer")
	var restored := Readout.new()
	check(restored.ready and not restored.healthy and restored.command(100, config, 0) == 0, "RC calibration persists but requires a fresh measurement")
	var noise := Readout.new(false)
	for target in [-1.0, 1.0]:
		for i in range(32):
			noise.accept(reply(.001), target, i)
	check(not noise.fitted and not noise.error.is_empty(), "Unresolved physical voltage cannot train")
	var invalid := Readout.new(false)
	for target in [-1.0, 1.0]:
		for i in range(32):
			invalid.accept(reply(3 if target < 0 else .5), target, i)
	for i in range(24):
		invalid.accept(reply(3), -1, i)
	check(not invalid.ready and invalid.checked == 16, "One-sided validation cannot qualify an RC readout")
	var accepted := true
	for i in range(16):
		accepted = invalid.accept(reply(3), 1, i)
	check(not accepted and not invalid.ready, "Validation rejects a measured response that predicts the wrong direction")
	var motor := Readout.new(false)
	motor.weight = -1.0
	motor.bias = 1.5
	motor.fitted = true
	motor.ready = true
	motor.accept(reply(1.0), 1, 40)
	check(is_equal_approx(motor.command(100, config, 40.1), .5), "A half-scale learned response requests half the enemy speed")
	motor.accept(reply(2.0), -1, 40.2)
	check(is_equal_approx(motor.command(-100, config, 40.3), -.5), "Physical response magnitude also controls leftward speed")
	check(motor.command(100, config, 40.3) == motor.command(-100, config, 40.3), "Francis's current side does not bypass the measured motor readout")
	motor.accept(reply(1.5), 1, 40.4)
	check(motor.command(100, config, 40.5) == 0, "Response at the learned threshold stops motion before reversing")
	motor.accept(reply(0), 1, 40.6)
	check(motor.command(100, config, 40.7) == 1, "Large readout values stay bounded by configured maximum speed")
	check(motor.command(0, config, 40.7) == 0 and motor.command(2000, config, 40.7) == 0, "Stopping distance and detection bounds still override the throttle")
	check(motor.command(100, config, 42) == 0, "Expired physical throttle cannot keep moving")
	Readout.clear_rc_calibration()
	quit(1 if failures else 0)
