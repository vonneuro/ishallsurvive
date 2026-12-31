extends "res://scripts/live_readout.gd"
## Physical memory only: CH1 across the parallel RC branch is the sole feature.
const PER_SIDE_TRAIN := 32
const PER_SIDE_CHECK := 16
static var rc_calibration_file := "user://led_rc_readout_calibration.json"
var train_sides := [0, 0]
var check_sides := [0, 0]
var correct_sides := [0, 0]

func _init(use_saved_calibration: bool = true) -> void:
	super(false)
	status = "RC TRAIN: MOVE FRANCIS LEFT AND RIGHT"
	if use_saved_calibration:
		load_calibration()

func stimulus(offset: float, _settings: Resource) -> float:
	return -1.0 if offset < 0 else 1.0

func load_calibration() -> bool:
	if not FileAccess.file_exists(rc_calibration_file):
		return false
	var saved = JSON.parse_string(FileAccess.get_file_as_string(rc_calibration_file))
	if not saved is Dictionary or saved.get("profile") != "led_rc" or saved.get("version") != 1:
		return false
	for key in ["weight", "bias", "left_correct", "right_correct"]:
		var value = saved.get(key)
		if not (value is float or value is int) or not is_finite(value):
			return false
	for key in ["left_correct", "right_correct"]:
		if saved[key] < 12 or saved[key] > PER_SIDE_CHECK or saved[key] != floor(saved[key]):
			return false
	if absf(saved.weight) <= .000001:
		return false
	weight = saved.weight
	bias = saved.bias
	correct_sides = [int(saved.left_correct), int(saved.right_correct)]
	check_sides = [PER_SIDE_CHECK, PER_SIDE_CHECK]
	correct = correct_sides[0] + correct_sides[1]
	checked = 2 * PER_SIDE_CHECK
	fitted = true
	ready = true
	healthy = false
	measured_at = -INF
	status = "RC SAVED / WAIT FOR CH1"
	return true

func save_calibration() -> Error:
	if not ready:
		return ERR_UNCONFIGURED
	var file := FileAccess.open(rc_calibration_file, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"profile": "led_rc", "version": 1,
		"weight": weight, "bias": bias, "left_correct": correct_sides[0],
		"right_correct": correct_sides[1]}))
	file.flush()
	return file.get_error()

static func clear_rc_calibration() -> void:
	if FileAccess.file_exists(rc_calibration_file):
		var result := DirAccess.remove_absolute(rc_calibration_file)
		if result != OK:
			push_warning("Could not clear RC calibration: %s" % error_string(result))

func accept(reply: Dictionary, target: float, now: float) -> bool:
	var result = reply.get("result", {})
	var value = result.get("value") if result is Dictionary else null
	if not reply.get("ok", false) or reply.get("execution") != "hardware" or reply.get("profile") != "led_rc" or reply.get("postprocess_input_unit") != "V" or not result is Dictionary or result.get("kind") != "scalar" or not (value is float or value is int) or not is_finite(value) or absf(target) != 1.0:
		fail("Invalid physical RC scope response")
		return false
	voltage_v = float(value)
	memory_v = voltage_v # No synthetic state, delay taps, or software smoothing.
	measured_at = now
	healthy = true
	error = ""
	var side := 0 if target < 0 else 1
	if not fitted:
		if train_sides[side] < PER_SIDE_TRAIN:
			features.append(voltage_v)
			targets.append(target)
			train_sides[side] += 1
		status = "RC TRAIN L:%d/32 R:%d/32 / MOVE FRANCIS" % train_sides
		if train_sides[0] == PER_SIDE_TRAIN and train_sides[1] == PER_SIDE_TRAIN:
			fit()
			if fitted:
				status = "RC CHECK L:0/16 R:0/16 / MOVE FRANCIS"
		return error.is_empty()
	prediction = weight * voltage_v + bias
	if not ready:
		# Validation uses later measurements and never updates fitted weights.
		if check_sides[side] < PER_SIDE_CHECK:
			check_sides[side] += 1
			checked += 1
			if signf(prediction) == target:
				correct_sides[side] += 1
				correct += 1
		status = "RC CHECK L:%d/16 R:%d/16 / MOVE FRANCIS" % check_sides
		if checked == 2 * PER_SIDE_CHECK:
			if correct_sides[0] < 12 or correct_sides[1] < 12:
				fail("RC check failed: L %d/16 R %d/16; retrain with sustained periods on both sides" % correct_sides)
				return false
			ready = true
			healthy = false
			status = "RC READY / WAIT FOR CH1"
			var save_error := save_calibration()
			if save_error != OK:
				push_warning("RC readout works but could not save: %s" % error_string(save_error))
	else:
		status = "RC CH1 %.3f V / motor=%+.0f%%" % [voltage_v, 100.0 * motor_fraction()]
	return true

func motor_fraction() -> float:
	# The learned output is a signed throttle. Physical charging/discharging
	# changes it between measurements; no software acceleration state is added.
	return clampf(prediction, -1.0, 1.0) if absf(prediction) > .1 else 0.0

func command(offset: float, settings: Resource, now: float) -> float:
	if not ready or not healthy or now - measured_at >= settings.hardware_timeout:
		return 0.0
	if absf(offset) <= settings.stopping_distance or absf(offset) > settings.detection_range:
		return 0.0
	return motor_fraction()
