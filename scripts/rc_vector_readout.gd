extends "res://scripts/device23_readout.gd"
const RC_FEATURE_KIND := "scope1_window_mean24_v1"
const RC_MODEL_PATH := "res://../Hardware/rc/led_parallel_rc/model.json"

func _init(path: String = RC_MODEL_PATH) -> void:
	super("")
	status = "No qualified CH1 reservoir model"
	path = Bundle.resolve(path)
	if not FileAccess.file_exists(path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("qualified", false) or data.get("version") != 1 or data.get("fixture_id") != "led_parallel_rc" or data.get("feature_kind") != RC_FEATURE_KIND or data.get("input_encoding") != "signed_duty_v1" or data.get("window_s") != 1 or data.get("peak_v") != 4: return
	var coefficients = data.get("weights")
	if not coefficients is Array or coefficients.size() != 24 or not numeric(data.get("bias")): return
	for value in coefficients:
		if not numeric(value): return
		weights.append(float(value))
	var validation = data.get("validation", {})
	if not validation is Dictionary or not numeric(validation.get("rmse")) or not numeric(validation.get("direction_count")) or not numeric(validation.get("direction_correct")): return
	if validation.rmse >= .25 or validation.direction_count < 20 or float(validation.direction_correct)/validation.direction_count < .85: return
	bias = data.bias
	validation_rmse = validation.rmse
	ready = true
	status = "24 CH1 features / held-out RMSE %.3f" % validation_rmse

func accept(reply: Dictionary) -> bool:
	var values = reply.get("features_v")
	var valid_routing: bool = reply.get("w2_enabled") == false or (reply.get("acquisition_mode") in ["simultaneous", "asynchronous_stream"] and reply.get("active_drive_channels") == ["W1", "W2"])
	if not ready or reply.get("execution") != "hardware" or reply.get("profile") != "rc_reservoir" or reply.get("feature_kind") != RC_FEATURE_KIND or reply.get("input_encoding") != "signed_duty_v1" or reply.get("readout_channel") != 1 or not valid_routing or reply.get("window_s") != 1 or reply.get("peak_v") != 4 or not values is Array or values.size() != 24:
		motor = 0
		return false
	var result := bias
	for index in range(24):
		if not numeric(values[index]):
			motor = 0
			return false
		result += weights[index]*float(values[index])
	if not is_finite(result):
		motor = 0
		return false
	prediction = result
	motor = clampf(result,-1,1) if absf(result) > .05 else 0.0
	status = "CH1 learned motor %+.0f%%" % (motor*100)
	return true
